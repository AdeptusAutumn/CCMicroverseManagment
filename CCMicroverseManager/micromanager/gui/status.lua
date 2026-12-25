--[[
    Microverse Manager v1.0
    Module: micromanager.gui.status

    Terminal and external-monitor status display: progress bar, blue
    [Working /] spinner, blinking red error when working is disabled.

    Target: Lua 5.1 (CC:Tweaked 1.20.1)
]]

local configModule = require("micromanager.config")
local peripheralModule = require("micromanager.peripheral")
local updateModule = require("micromanager.update")
local ui = require("micromanager.gui.common")

local SPINNER = { "/", "-", "\\", "|" }

local function spinnerChar()
    local index = math.floor(os.clock() * 3) % #SPINNER + 1
    return SPINNER[index]
end

-- Progress bar of `width` characters: filled '#' then '-'.
local function progressBar(progress, maxProgress, width)
    if type(progress) ~= "number" or type(maxProgress) ~= "number"
        or maxProgress <= 0 then
        return string.rep("-", width)
    end

    local filled = math.floor(math.min(1, progress / maxProgress) * width)

    return string.rep("#", filled) .. string.rep("-", width - filled)
end

-- Blinking red error text: red on even half-seconds, white on odd.
local function errorLine()
    if math.floor(os.clock() * 2) % 2 == 0 then
        return colors.red, "ERROR: Working is disabled!"
    end
    return colors.white, "ERROR: Working is disabled!"
end

local function drawTerminalStatus(status)
    ui.clear()

    print("========================================")
    print("      MICROVERSE MANAGER v" .. configModule.VERSION)
    print("========================================")

    if status.workingEnabled == false then
        local colour, text = errorLine()
        term.setTextColor(colour)
        print(text)
        term.setTextColor(colors.white)
    end

    print("State: " .. tostring(status.state or "idle"))

    if status.mission then
        print("Mission: " .. status.mission)
        if status.durationSeconds then
            print("Duration: " .. status.durationSeconds .. "s")
        end
        if status.runsRequested then
            print("Runs: " .. tostring(status.runsCompleted or 0)
                .. " / " .. tostring(status.runsRequested))
        end
    end

    if status.isActive then
        local bar = progressBar(status.progress, status.maxProgress, 30)
        term.setTextColor(colors.blue)
        print("[Working " .. spinnerChar() .. "] " .. bar)
        term.setTextColor(colors.white)
        if status.progress and status.maxProgress and status.maxProgress > 0 then
            local pct = math.floor(100 * math.min(1, status.progress / status.maxProgress))
            print("Progress: " .. status.progress .. "/" .. status.maxProgress
                .. " (" .. pct .. "%)")
        end
    elseif status.state ~= "idle" then
        print("Status: " .. tostring(status.lastMessage or "..."))
    end

    if status.lastResult then
        print()
        print("Last result: " .. status.lastResult)
        if status.lastMessage then
            print("Detail: " .. status.lastMessage)
        end
    end

    if updateModule.isUpdateAvailable() then
        print()
        print("Update available: v" .. tostring(updateModule.getLatestVersion()))
    end

    print()
    print("Q: Stop mission   R: Refresh")
end

-- Draws the status on the external monitor. Returns (width, height).
local function drawMonitorStatus(status)
    local monitor = peripheralModule.getMonitor()

    if not monitor then
        return nil, nil
    end

    local ok, mw, mh = pcall(monitor.getSize)

    if not ok or not mw then
        return nil, nil
    end

    pcall(monitor.clear)
    pcall(monitor.setCursorPos, 1, 1)

    local function write(text, colour)
        if colour then
            pcall(monitor.setTextColor, colour)
        end
        pcall(monitor.write, text)
    end

    write("MICROVERSE MANAGER v" .. configModule.VERSION, colors.white)
    pcall(monitor.write, "\n")

    if status.workingEnabled == false then
        local colour, text = errorLine()
        write(text, colour)
        pcall(monitor.write, "\n")
    end

    write("State: " .. tostring(status.state or "idle"), colors.white)
    pcall(monitor.write, "\n")

    if status.mission then
        write("Mission: " .. status.mission, colors.white)
        pcall(monitor.write, "\n")
    end

    if status.isActive then
        local width = math.min(30, mw - 16)
        local bar = progressBar(status.progress, status.maxProgress, width)
        write("[Working " .. spinnerChar() .. "] " .. bar, colors.blue)
        pcall(monitor.write, "\n")
        if status.progress and status.maxProgress and status.maxProgress > 0 then
            local pct = math.floor(100 * math.min(1, status.progress / status.maxProgress))
            write("Progress: " .. status.progress .. "/" .. status.maxProgress
                .. " (" .. pct .. "%)", colors.white)
            pcall(monitor.write, "\n")
        end
    end

    if status.lastResult then
        write("Last: " .. status.lastResult, colors.white)
        pcall(monitor.write, "\n")
    end

    if peripheralModule.isTouchCapable() then
        pcall(monitor.setCursorPos, 1, mh)
        write("[Auto-repeat]", colors.yellow)
    end

    return mw, mh
end

return {
    spinnerChar = spinnerChar,
    progressBar = progressBar,
    drawTerminalStatus = drawTerminalStatus,
    drawMonitorStatus = drawMonitorStatus
}
