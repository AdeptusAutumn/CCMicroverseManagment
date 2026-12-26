--[[
    Microverse Master v1.0
    Module: micromaster.net

    Wireless rednet link to the Managers: status polls, start/stop requests.
    Dispatches are throttled to one per second by the caller.

    Target: Lua 5.1 (CC:Tweaked 1.20.1)
]]

local util = require("micromaster.util")

local function openRednet()
    local ok = pcall(rednet.open, "wireless")

    if not ok then
        return false
    end

    return rednet.isOpen()
end

-- Sends a poll to every slave and collects replies for up to `window` seconds.
-- Returns a table keyed by rednet address: { status = ..., online = bool }.
-- Any event that is not a status reply is handed to `onEvent`, so touches and
-- key presses are not lost while polling.
local function pollSlaves(slaves, window, onEvent)
    local results = {}

    for _, slave in ipairs(slaves) do
        results[slave.address] = { online = false }
    end

    for _, slave in ipairs(slaves) do
        pcall(rednet.send, { type = "poll" }, slave.address)
    end

    local deadline = os.clock() + (window or 2)

    while os.clock() < deadline do
        local event, p1, p2, p3 = util.pullEventTimeout(0.5)

        if event == "rednet_message" and type(p2) == "table"
            and p2.type == "status" and results[p1] then
            results[p1] = { online = true, status = p2 }
        elseif event and onEvent then
            onEvent(event, p1, p2, p3)
        end
    end

    return results
end

-- Sends a start request and waits for the reply. Returns the result string
-- ("accepted" / "busy" / "unknown_mission") or nil on timeout.
local function startMission(address, missionName)
    pcall(rednet.send, { type = "start", mission = missionName }, address)

    local deadline = os.clock() + 3

    while os.clock() < deadline do
        local event, from, msg = util.pullEventTimeout(0.5)

        if event == "rednet_message" and from == address
            and type(msg) == "table" and msg.type == "reply" then
            return msg.result
        end
    end

    return nil
end

-- Sends a stop request; returns the reply result or nil on timeout.
local function stopSlave(address)
    pcall(rednet.send, { type = "stop" }, address)

    local deadline = os.clock() + 3

    while os.clock() < deadline do
        local event, from, msg = util.pullEventTimeout(0.5)

        if event == "rednet_message" and from == address
            and type(msg) == "table" and msg.type == "reply" then
            return msg.result
        end
    end

    return nil
end

-- Finds the first online, idle slave (config order) that has `missionName`.
-- Returns the slave table, or nil.
local function findIdleSlave(states, missionName)
    for _, slave in ipairs(states.slaves) do
        local entry = states.results[slave.address]

        if entry and entry.online and entry.status
            and entry.status.state == "idle"
            and entry.status.workingEnabled ~= false then
            for _, mission in ipairs(entry.status.missions or {}) do
                if mission.name == missionName then
                    return slave
                end
            end
        end
    end

    return nil
end

-- Union of mission names across online slaves, in first-seen order.
local function missionUnion(states)
    local seen = {}
    local list = {}

    for _, slave in ipairs(states.slaves) do
        local entry = states.results[slave.address]

        if entry and entry.online and entry.status then
            for _, mission in ipairs(entry.status.missions or {}) do
                if not seen[mission.name] then
                    seen[mission.name] = true
                    list[#list + 1] = mission
                end
            end
        end
    end

    return list
end

return {
    openRednet = openRednet,
    pollSlaves = pollSlaves,
    startMission = startMission,
    stopSlave = stopSlave,
    findIdleSlave = findIdleSlave,
    missionUnion = missionUnion
}
