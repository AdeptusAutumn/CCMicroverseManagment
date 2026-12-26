--[[
    Microverse Manager v1.3.1
    For CC:Tweaked + Advanced Peripherals 0.8
    Minecraft 1.20.1

    Entry point: terminal setup, ME Bridge + controller check, update check,
    then one event loop driving the menu, live status display and wireless
    rednet link to the Master.

    Requires:
        - ComputerCraft / CC:Tweaked
        - Advanced Peripherals 0.8 (ME Bridge)
        - AE2 + AE network
        - A projector controller adjacent (side "back" by default)
        - A barrel next to the ME Bridge (pipes feed the hatches)

    Controls:
        Main menu    Up/Down select, Enter confirm, Q/Esc back
        Mission list Up/Down select, Enter start, T toggle auto-repeat
        Live status  Q stops the mission (when running), R refresh
        Monitor      Footer [Auto-repeat] touch toggles auto-repeat

    Configuration is saved to:
        micromanager.cfg

    Mission definitions live in:
        micromanager/missions.lua

    Disclaimer: This program was primarily written by AI.

    Changelog: see /CHANGELOG.md
]]

local configModule = require("micromanager.config")
local bridgeModule = require("micromanager.bridge")
local peripheralModule = require("micromanager.peripheral")
local updateModule = require("micromanager.update")
local logic = require("micromanager.logic")
local disk = require("micromanager.disk")
local net = require("micromanager.net")
local ui = require("micromanager.gui.common")
local menuGui = require("micromanager.gui.menu")
local statusGui = require("micromanager.gui.status")

local config = configModule.config

term.setCursorBlink(false)

-- The ME Bridge is mandatory. findBridge() draws the fatal screen itself.
if not bridgeModule.findBridge() then
    return
end

-- Load the mission configuration. A valid /disk/missions.lua takes
-- priority over the local micromanager/missions.lua.
local function loadMissions()
    local diskData = disk.loadDiskMissions()

    if diskData then
        return diskData, "disk"
    end

    local ok, data = pcall(require, "micromanager.missions")

    if ok and logic.validateMissions(data) then
        return data, "local"
    end

    return nil, nil
end

local missionsData, missionsSource = loadMissions()

if not missionsData then
    ui.clear()
    print("ERROR: no valid mission configuration found")
    print()
    print("Checked /disk/missions.lua first, then")
    print("micromanager/missions.lua. Fix one of them and")
    print("restart the program.")
    print()
    print("Press any key to exit.")
    os.pullEvent("key")
    return
end

config.diskSource = missionsSource

local barrelSide = missionsData.barrelSide or "north"
local fluidSide = missionsData.fluidSide
local pipeMargin = missionsData.pipeMarginSeconds or 60

if config.controllerSide ~= missionsData.controllerSide
    and missionsData.controllerSide then
    config.controllerSide = missionsData.controllerSide
end

peripheralModule.initMonitor()

if not peripheralModule.findController() then
    ui.clear()
    print("ERROR")
    print()
    print("No projector controller peripheral found.")
    print("Expected it on side '" .. config.controllerSide .. "'")
    print("(or any side). Check the computer is adjacent to the")
    print("projector's main block.")
    print()
    print("Press any key to exit.")
    os.pullEvent("key")
    return
end

-- Best-effort update check (bounded, silent on failure).
local updateAvailable, latestVersion = updateModule.check()

-- Wireless rednet to the Master (best-effort; local use works offline).
net.openRednet()

-- Startup script sync.
local function applyStartup()
    if config.startupEnabled then
        local file = fs.open(configModule.STARTUP_FILE, "w")
        if file then
            file.write('shell.run("/micromanagermain")')
            file.close()
        end
    elseif fs.exists(configModule.STARTUP_FILE) then
        fs.delete(configModule.STARTUP_FILE)
    end
end

applyStartup()

-- True while a mission is running. logic.runMission is synchronous but
-- pumps the event queue, so the flag is maintained around the call.
local missionRunning = false

local pendingMission = nil

local function isRunning()
    return missionRunning
end

local function launch(mission, repeats)
    if isRunning() or pendingMission then
        return "busy"
    end

    -- Queue it: the caller must answer the Master first, then call runPending().
    pendingMission = { mission = mission, repeats = repeats }

    return "accepted"
end

local ctx = {
    missionsData = missionsData,
    isRunning = isRunning,
    launch = function(mission, repeats)
        return launch(mission, repeats)
    end,
}

local state, selected = "menu", 1

local drawStatus

local function draw()
    if state == "menu" then
        menuGui.drawMainMenu(selected)
    elseif state == "missions" then
        menuGui.drawMissionList(selected, missionsData.missions)
    elseif state == "settings" then
        menuGui.drawSettings(selected)
    elseif state == "live" then
        drawStatus()
    end
end

local function handleRednet(from, msg)
    local reply = net.handleMessage(msg, from, ctx)

    if reply then
        net.sendReply(from, reply)
    end
end

drawStatus = function()
    logic.readController()
    statusGui.drawTerminalStatus(logic.getStatus())
    statusGui.drawMonitorStatus(logic.getStatus())
end

-- The external monitor always shows live status, whatever the terminal
-- state is (menu, missions, settings or live). Refreshes the controller
-- every tick so a disabled-working error appears without a manual refresh.
local function drawMonitor()
    logic.readController()
    statusGui.drawMonitorStatus(logic.getStatus())
end

local function toggleAutoRepeatFor(missionName)
    if missionName then
        config.autoRepeat[missionName] = not config.autoRepeat[missionName]
        configModule.saveConfig()
    end
end

-- Hooks installed while a mission runs: logic.runMission pumps the event
-- queue, so keys, rednet messages and monitor touches still reach us.
local function onMissionTick()
    logic.readController()
    statusGui.drawTerminalStatus(logic.getStatus())
    statusGui.drawMonitorStatus(logic.getStatus())
end

local function onMissionEvent(event, p1, p2, p3)
    if event == "key" then
        if p1 == keys.q or p1 == keys.escape then
            logic.setStopRequested(true)
        end
    elseif event == "rednet_message" then
        handleRednet(p1, p2)
    elseif event == "monitor_touch" then
        if config.useMonitor and peripheralModule.isTouchCapable() then
            local ok, _, mh = pcall(peripheralModule.getMonitor().getSize)

            if ok and mh and p3 == mh then
                local status = logic.getStatus()
                if status.mission then
                    toggleAutoRepeatFor(status.mission)
                end
            end
        end
    end
end

-- Runs a queued mission. Called after the Master has been answered.
local function runPending()
    if not pendingMission or missionRunning then
        return
    end

    local job = pendingMission
    pendingMission = nil

    local autoRepeat = config.autoRepeat[job.mission.name] == true

    missionRunning = true
    state = "live"

    logic.setHooks({ tick = onMissionTick, event = onMissionEvent })
    logic.runMission(job.mission, barrelSide, fluidSide, pipeMargin,
        job.repeats, autoRepeat)
    logic.setHooks(nil)

    missionRunning = false

    draw()
    drawMonitor()
end

draw()
drawMonitor()

while true do
    local timer = os.startTimer(configModule.STATUS_POLL)

    local event, p1, p2, p3 = os.pullEvent()

    if event == "rednet_message" then
        handleRednet(p1, p2)
        -- A start request queued a mission; answer first, then run it.
        if pendingMission then
            runPending()
        end

    elseif event == "monitor_touch" then
        -- p1 = side name, p2/p3 = x/y.
        if config.useMonitor and peripheralModule.isTouchCapable() then
            local ok, _, mh = pcall(peripheralModule.getMonitor().getSize)

            if ok and mh and p3 == mh then
                local status = logic.getStatus()
                if status.mission then
                    toggleAutoRepeatFor(status.mission)
                elseif state == "missions" and missionsData.missions[selected] then
                    toggleAutoRepeatFor(missionsData.missions[selected].name)
                end
            end
        end

    elseif event == "timer" and p1 == timer then
        if isRunning() then
            if state ~= "live" then
                state = "live"
            end
        elseif state == "live" then
            state = "menu"
            selected = 1
        end

        draw()
        drawMonitor()

    elseif event == "key" then
        if state == "menu" then
            local action = menuGui.handleMainMenuKey(p1, selected)

            if action then
                if action.action == "move" then
                    selected = action.selected
                elseif action.action == "missions" then
                    state = "missions"
                    selected = 1
                elseif action.action == "settings" then
                    state = "settings"
                    selected = 1
                elseif action.action == "status" then
                    state = "live"
                elseif action.action == "exit" then
                    return
                end
            end

        elseif state == "missions" then
            local action = menuGui.handleMissionKey(p1, selected, missionsData.missions)

            if action then
                if action.action == "move" then
                    selected = action.selected
                elseif action.action == "toggleAutoRepeat" then
                    toggleAutoRepeatFor(action.mission.name)
                elseif action.action == "start" then
                    local repeats = ui.askNumber("Number of runs", 1)
                    launch(action.mission, repeats)
                    state = "live"
                    draw()
                    drawMonitor()
                    runPending()
                elseif action.action == "back" then
                    state = "menu"
                    selected = 1
                end
            end

        elseif state == "settings" then
            local action = menuGui.handleSettingsKey(p1, selected)

            if action then
                if action.action == "move" then
                    selected = action.selected
                elseif action.action == "changed" then
                    configModule.saveConfig()
                    applyStartup()
                    peripheralModule.initMonitor()
                elseif action.action == "copy" then
                    local ok, err

                    if action.kind == "copyMissionsToDisk" then
                        ok, err = disk.copyMissionsToDisk()
                    elseif action.kind == "copyMissionsFromDisk" then
                        ok, err = disk.copyMissionsFromDisk()
                    elseif action.kind == "copySettingsToDisk" then
                        ok, err = disk.copySettingsToDisk()
                    elseif action.kind == "copySettingsFromDisk" then
                        ok, err = disk.copySettingsFromDisk()
                    end

                    if ok then
                        ui.pause("Copied.")
                    else
                        ui.pause("Failed: " .. tostring(err or "unknown error"))
                    end

                    -- Reload from disk copies when idle.
                    if ok and not isRunning() then
                        if action.kind == "copyMissionsFromDisk" then
                            local data, source = loadMissions()
                            if data then
                                missionsData = data
                                ctx.missionsData = data
                                config.diskSource = source
                                barrelSide = data.barrelSide or "north"
                                fluidSide = data.fluidSide
                                pipeMargin = data.pipeMarginSeconds or 60
                            end
                        elseif action.kind == "copySettingsFromDisk" then
                            configModule.loadConfig()
                        end
                    end
                elseif action.action == "back" then
                    state = "menu"
                    selected = 1
                end
            end

        elseif state == "live" then
            if p1 == keys.q or p1 == keys.escape then
                if isRunning() then
                    logic.setStopRequested(true)
                else
                    state = "menu"
                    selected = 1
                end
            elseif p1 == keys.r then
                -- Refresh handled by the next timer tick.
            end
        end

        draw()
    end
end
