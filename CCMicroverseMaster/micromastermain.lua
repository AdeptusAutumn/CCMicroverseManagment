--[[
    Microverse Master v1.3.1
    For CC:Tweaked + Advanced Peripherals 0.8
    Minecraft 1.20.1

    Entry point: terminal setup, update check, then one event loop driving
    the menu, live monitor (terminal + Advanced monitor with touch), and
    wireless rednet polling of the Managers.

    Requires:
        - ComputerCraft / CC:Tweaked
        - A wireless modem (rednet to the Managers)
        - Optionally an Advanced (colour) monitor for touch
        - Optionally an ME Bridge + adjacent inventory for the token queue

    Controls:
        Main menu    Up/Down select, Enter confirm, Q/Esc back
        Monitor      Q back, R refresh; on touch: tap a mission to start,
                     tap a slave to stop
        Settings     Up/Down select, Left/Right change, Enter for Slaves
        Slaves       Enter add, Del remove, Q/Esc back

    Configuration is saved to:
        micromaster.cfg

    Disclaimer: This program was primarily written by AI.

    Changelog: see /CHANGELOG.md
]]

local configModule = require("micromaster.config")
local peripheralModule = require("micromaster.peripheral")
local updateModule = require("micromaster.update")
local net = require("micromaster.net")
local bridgeModule = require("micromaster.bridge")
local tokens = require("micromaster.tokens")
local ui = require("micromaster.gui.common")
local menuGui = require("micromaster.gui.menu")
local monitorGui = require("micromaster.gui.monitor")

local config = configModule.config

term.setCursorBlink(false)

peripheralModule.initMonitor()

-- Best-effort update check (bounded, silent on failure).
local updateAvailable, latestVersion = updateModule.check()

-- Wireless rednet to the Managers (best-effort).
net.openRednet()

-- Optional ME Bridge for token reinsertion (not fatal when missing).
bridgeModule.findBridge()

local function applyStartup()
    if config.startupEnabled then
        local file = fs.open(configModule.STARTUP_FILE, "w")
        if file then
            file.write('shell.run("/micromastermain")')
            file.close()
        end
    elseif fs.exists(configModule.STARTUP_FILE) then
        fs.delete(configModule.STARTUP_FILE)
    end
end

applyStartup()

local states = { slaves = config.slaves, results = {} }
local lastDispatch = 0
local nextPoll = 0
local nextTokenPoll = 0

local dispatchMission

local function handleTouch(side, x, y)
    if not (config.useMonitor and peripheralModule.isTouchCapable()) then
        return
    end

    if side ~= config.monitorName then
        return
    end

    local hit = monitorGui.hitTest(x, y)

    if not hit then
        return
    end

    if hit.kind == "mission" then
        dispatchMission(hit.name)
    elseif hit.kind == "slave" then
        net.stopSlave(hit.address)
    end
end

-- Forwarded by the rednet poller so touches are not swallowed mid-poll.
local handlePollEvent

local function refresh()
    states.results = net.pollSlaves(config.slaves, 2, handlePollEvent)
    tokens.processResults(states)
    local dispatched, newLast = tokens.dispatchTokens(states, lastDispatch)
    lastDispatch = newLast
    return dispatched
end

dispatchMission = function(name)
    if os.clock() - lastDispatch < configModule.DISPATCH_THROTTLE then
        return false
    end
    local slave = net.findIdleSlave(states, name)

    if not slave then
        return false
    end

    local result = net.startMission(slave.address, name)

    if result == "accepted" then
        lastDispatch = os.clock()
        return true
    end

    return false
end

local state = "menu"
local selected = 1

local function draw(state)
    if state == "menu" then
        menuGui.drawMainMenu(selected)
    elseif state == "monitor" then
        monitorGui.drawTerminalMonitor(states, tokens.getPending())
        monitorGui.drawMonitor(states, tokens.getPending())
    elseif state == "settings" then
        menuGui.drawSettings(selected)
    elseif state == "slaves" then
        menuGui.drawSlaveList(selected)
    end
end

handlePollEvent = function(event, p1, p2, p3)
    if event == "monitor_touch" then
        handleTouch(p1, p2, p3)
    end
end

refresh()
draw(state)

while true do
    local timer = os.startTimer(1)

    local event, p1, p2, p3 = os.pullEvent()

    if event == "timer" and p1 == timer then
        if os.clock() >= nextPoll then
            refresh()
            nextPoll = os.clock() + configModule.CHECK_INTERVAL
        end

        if config.inventorySide and os.clock() >= nextTokenPoll then
            refresh()
            nextTokenPoll = os.clock() + config.tokenPollSeconds
        end

        draw(state)

    elseif event == "monitor_touch" then
        handleTouch(p1, p2, p3)
        draw(state)

    elseif event == "key" then
        if state == "menu" then
            local action = menuGui.handleMainMenuKey(p1, selected)

            if action then
                if action.action == "move" then
                    selected = action.selected
                elseif action.action == "monitor" then
                    state = "monitor"
                    refresh()
                elseif action.action == "settings" then
                    state = "settings"
                    selected = 1
                elseif action.action == "exit" then
                    return
                end
            end

        elseif state == "monitor" then
            if p1 == keys.q or p1 == keys.escape then
                state = "menu"
                selected = 1
            elseif p1 == keys.r then
                refresh()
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
                elseif action.action == "slaves" then
                    state = "slaves"
                    selected = 1
                elseif action.action == "back" then
                    state = "menu"
                    selected = 1
                end
            end

        elseif state == "slaves" then
            local action = menuGui.handleSlaveKey(p1, selected)

            if action then
                if action.action == "move" then
                    selected = action.selected
                elseif action.action == "add" then
                    ui.header("ADD SLAVE")
                    local name = ui.promptText("Name")
                    local addressText = ui.promptText("Rednet address")

                    local address = tonumber(addressText)

                    if name ~= "" and address then
                        table.insert(config.slaves, { name = name, address = address })
                        configModule.saveConfig()
                        states.slaves = config.slaves
                    end

                    selected = 1
                elseif action.action == "remove" then
                    table.remove(config.slaves, action.index)
                    configModule.saveConfig()
                    states.slaves = config.slaves
                    selected = 1
                elseif action.action == "back" then
                    state = "settings"
                    selected = 1
                end
            end
        end

        draw(state)
    end
end
