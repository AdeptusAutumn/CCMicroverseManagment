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
--
-- Monitors do NOT interpret "\n" in monitor.write (Terminal.write copies the
-- text into a single line buffer), so every line is placed explicitly with
-- setCursorPos. Each line is padded to the full width so stale text is erased
-- when the content gets shorter.
local function drawMonitorStatus(status)
    local monitor = peripheralModule.getMonitor()

    if not monitor then
        return nil, nil
    end

    local ok, mw, mh = pcall(monitor.getSize)

    if not ok or not mw or not mh then
        return nil, nil
    end

    pcall(monitor.setCursorPos, 1, 1)

    local row = 1

    local function line(text, colour)
        if row > mh then
            return
        end

        text = tostring(text or "")

        if #text > mw then
            text = text:sub(1, mw)
        else
            text = text .. string.rep(" ", mw - #text)
        end

        pcall(monitor.setCursorPos, 1, row)
        pcall(monitor.setTextColor, colour or colors.white)
        pcall(monitor.write, text)

        row = row + 1
    end

    line("MM v" .. configModule.VERSION, colors.white)
    line("State: " .. tostring(status.state or "idle"), colors.white)

    if status.workingEnabled == false then
        local colour, text = errorLine()
        line(text, colour)
    end

    if status.mission then
        line("Mission: " .. tostring(status.mission), colors.white)
    end

    if status.isActive then
        local width = math.max(4, math.min(30, mw - 16))
        local bar = progressBar(status.progress, status.maxProgress, width)

        line("[Working " .. spinnerChar() .. "] " .. bar, colors.blue)

        if status.progress and status.maxProgress and status.maxProgress > 0 then
            local pct = math.floor(100 * math.min(1, status.progress / status.maxProgress))
            line("Progress: " .. status.progress .. "/" .. status.maxProgress
                .. " (" .. pct .. "%)", colors.white)
        end
    end

    if status.lastResult then
        line("Last: " .. tostring(status.lastResult), colors.white)
    end

    if peripheralModule.isTouchCapable() then
        local footer = "[Auto-repeat]"

        if #footer <= mw then
            pcall(monitor.setCursorPos, 1, mh)
            pcall(monitor.setTextColor, colors.yellow)
            pcall(monitor.write, footer .. string.rep(" ", mw - #footer))
        end
    end

    pcall(monitor.setCursorPos, 1, 1)

    return mw, mh
end

return {
    spinnerChar = spinnerChar,
    progressBar = progressBar,
    drawTerminalStatus = drawTerminalStatus,
    drawMonitorStatus = drawMonitorStatus
}
