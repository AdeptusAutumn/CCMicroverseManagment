--[[
    Microverse Master v1.0
    Module: micromaster.tokens

    Token queue: items renamed (anvil) to a mission's display name, placed in
    the adjacent inventory, dispatch one mission per count. On success the
    token is reinserted into the AE network via the ME Bridge; on failure it
    stays in the inventory.

    Target: Lua 5.1 (CC:Tweaked 1.20.1, Advanced Peripherals 0.8)
]]

local configModule = require("micromaster.config")
local bridge = require("micromaster.bridge")
local net = require("micromaster.net")

local config = configModule.config

-- Dispatched-but-not-yet-reinserted token counts, per mission name.
local pending = {}

-- Last processed completion key per slave address, so a persistent
-- lastResult is only acted on once.
local processed = {}

local function readInventory(side)
    if not side then
        return nil
    end

    local ok, handle = pcall(peripheral.wrap, side)

    if not ok or not handle or type(handle.getItems) ~= "function" then
        return nil
    end

    local ok2, items = pcall(handle.getItems)

    if not ok2 or type(items) ~= "table" then
        return nil
    end

    return items
end

-- Reinsert one token of `displayName` into AE, targeting its slot.
local function reinsertToken(displayName)
    local items = readInventory(config.inventorySide)

    if not items then
        return false
    end

    for _, item in ipairs(items) do
        if item.displayName == displayName and (item.count or 0) >= 1 then
            local moved = bridge.importItem(config.inventorySide,
                item.name, 1, item.slot)

            if moved == 1 then
                return true
            end

            return false
        end
    end

    return false
end

-- Acts on newly reported mission results: success -> reinsert one token;
-- failure -> release the pending count so the token can dispatch again.
local function processResults(states)
    for _, slave in ipairs(states.slaves) do
        local entry = states.results[slave.address]

        if entry and entry.online and entry.status then
            local status = entry.status

            if status.lastResult then
                local key = slave.address .. "|" .. tostring(status.lastResult)
                    .. "|" .. tostring(status.runsCompleted or 0)
                    .. "|" .. tostring(status.mission or "")

                if processed[key] then
                    -- Already acted on this completion.
                else
                    processed[key] = true

                    -- The mission name is gone from status once idle; use the
                    -- mission that was running for this completion via the
                    -- stored lastMission below. Fall back to any pending.
                    local missionName = status.lastMission

                    if status.lastResult == "success" and missionName then
                        if (pending[missionName] or 0) > 0 then
                            if reinsertToken(missionName) then
                                pending[missionName] = pending[missionName] - 1
                            end
                        end
                    elseif status.lastResult == "failure" and missionName then
                        if (pending[missionName] or 0) > 0 then
                            pending[missionName] = pending[missionName] - 1
                        end
                    end
                end
            end
        end
    end
end

-- Dispatches tokens: one mission per available token count, first idle slave,
-- throttled to one dispatch per second. Returns the number dispatched.
local function dispatchTokens(states, lastDispatch)
    if not config.inventorySide or not bridge.getBridge() then
        return 0, lastDispatch
    end

    local items = readInventory(config.inventorySide)

    if not items then
        return 0, lastDispatch
    end

    local missionNames = {}

    for _, mission in ipairs(net.missionUnion(states)) do
        missionNames[mission.name] = true
    end

    local dispatched = 0

    for _, item in ipairs(items) do
        local name = item.displayName

        if name and missionNames[name] then
            local available = (item.count or 0) - (pending[name] or 0)

            while available > 0 do
                if os.clock() - lastDispatch < configModule.DISPATCH_THROTTLE then
                    return dispatched, lastDispatch
                end

                local slave = net.findIdleSlave(states, name)

                if not slave then
                    -- No idle slave: tokens wait for the next poll.
                    return dispatched, lastDispatch
                end

                local result = net.startMission(slave.address, name)

                if result == "accepted" then
                    pending[name] = (pending[name] or 0) + 1
                    available = available - 1
                    dispatched = dispatched + 1
                    lastDispatch = os.clock()
                else
                    return dispatched, lastDispatch
                end
            end
        end
    end

    return dispatched, lastDispatch
end

local function getPending()
    return pending
end

return {
    readInventory = readInventory,
    reinsertToken = reinsertToken,
    processResults = processResults,
    dispatchTokens = dispatchTokens,
    getPending = getPending
}
