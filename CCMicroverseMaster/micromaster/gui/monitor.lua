--[[
    Microverse Master v1.0
    Module: micromaster.gui.monitor

    Terminal and external-monitor displays: slave states with progress bars
    and [Working /] spinners, red errors, mission list, token queue.
    Touch hit-testing for the Advanced (colour) monitor.

    Target: Lua 5.1 (CC:Tweaked 1.20.1)
]]

local configModule = require("micromaster.config")
local peripheralModule = require("micromaster.peripheral")
local updateModule = require("micromaster.update")
local net = require("micromaster.net")
local ui = require("micromaster.gui.common")

local SPINNER = { "/", "-", "\\", "|" }

-- Hit-test rows rebuilt on every monitor draw.
local rows = {}

local function spinnerChar()
    local index = math.floor(os.clock() * 3) % #SPINNER + 1
    return SPINNER[index]
end

local function progressBar(progress, maxProgress, width)
    if type(progress) ~= "number" or type(maxProgress) ~= "number"
        or maxProgress <= 0 then
        return string.rep("-", width)
    end

    local filled = math.floor(math.min(1, progress / maxProgress) * width)

    return string.rep("#", filled) .. string.rep("-", width - filled)
end

local function errorColour()
    if math.floor(os.clock() * 2) % 2 == 0 then
        return colors.red
    end
    return colors.white
end

local function slaveLine(slave, entry)
    if not entry or not entry.online then
        return slave.name .. ": OFFLINE"
    end

    local status = entry.status

    if status.workingEnabled == false then
        return slave.name .. ": ERROR - Working disabled!"
    end

    if status.isActive then
        return slave.name .. ": [Working " .. spinnerChar() .. "] "
            .. progressBar(status.progress, status.maxProgress, 20)
            .. " " .. tostring(status.mission or "")
    end

    return slave.name .. ": " .. tostring(status.state or "idle")
        .. (status.mission and " - " .. status.mission or "")
end

local function drawTerminalMonitor(states, pending)
    ui.clear()

    print("========================================")
    print("      MICROVERSE MASTER v" .. configModule.VERSION)
    print("========================================")
    print("Q: back   R: refresh")
    print()

    print("SLAVES")
    for _, slave in ipairs(states.slaves) do
        local entry = states.results[slave.address]
        local line = slaveLine(slave, entry)

        if entry and entry.online and entry.status
            and entry.status.workingEnabled == false then
            term.setTextColor(errorColour())
            print(line)
            term.setTextColor(colors.white)
        else
            print(line)
        end
    end

    print()
    print("MISSIONS (tap on monitor to start)")
    local missions = net.missionUnion(states)

    if #missions == 0 then
        print("(no missions reported)")
    else
        for _, mission in ipairs(missions) do
            print("  " .. mission.name)
        end
    end

    print()
    print("TOKENS")
    local anyPending = false
    for name, count in pairs(pending or {}) do
        if count > 0 then
            anyPending = true
            print("  " .. name .. ": " .. count .. " in flight")
        end
    end

    if not anyPending then
        print("(none in flight)")
    end

    if updateModule.isUpdateAvailable() then
        print()
        print("Update available: v" .. tostring(updateModule.getLatestVersion()))
    end
end

-- Draws on the external monitor and records touch rows.
local function drawMonitor(states, pending)
    local monitor = peripheralModule.getMonitor()

    if not monitor then
        return nil, nil
    end

    local ok, mw, mh = pcall(monitor.getSize)

    if not ok or not mw then
        return nil, nil
    end

    rows = {}

    -- Monitors do not interpret "\n" in monitor.write, so every line is
    -- placed explicitly and padded to the full width to erase stale text.
    local row = 1

    local function write(text, colour)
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

    pcall(monitor.setCursorPos, 1, 1)

    local y = 1

    write("MM MASTER v" .. configModule.VERSION, colors.white)
    y = y + 1

    write("SLAVES (tap to stop)", colors.white)
    y = y + 1

    for _, slave in ipairs(states.slaves) do
        local entry = states.results[slave.address]
        local line = slaveLine(slave, entry)
        local colour = colors.white

        if entry and entry.online and entry.status
            and entry.status.workingEnabled == false then
            colour = errorColour()
        elseif entry and entry.online and entry.status and entry.status.isActive then
            colour = colors.blue
        end

        write(line, colour)
        rows[#rows + 1] = { y = y, kind = "slave", address = slave.address }
        y = y + 1
    end

    write("MISSIONS (tap to start)", colors.white)
    y = y + 1

    for _, mission in ipairs(net.missionUnion(states)) do
        write("  " .. mission.name, colors.white)
        rows[#rows + 1] = { y = y, kind = "mission", name = mission.name }
        y = y + 1
    end

    write("TOKENS", colors.white)
    y = y + 1

    for name, count in pairs(pending or {}) do
        if count > 0 then
            write("  " .. name .. ": " .. count .. " in flight", colors.yellow)
            y = y + 1
        end
    end

    pcall(monitor.setCursorPos, 1, 1)

    return mw, mh
end

-- Returns { kind = "mission", name } or { kind = "slave", address } or nil.
local function hitTest(x, y)
    for _, row in ipairs(rows) do
        if row.y == y then
            return row
        end
    end

    return nil
end

return {
    spinnerChar = spinnerChar,
    progressBar = progressBar,
    drawTerminalMonitor = drawTerminalMonitor,
    drawMonitor = drawMonitor,
    hitTest = hitTest
}
