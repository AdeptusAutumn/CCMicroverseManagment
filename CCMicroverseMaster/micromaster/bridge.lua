--[[
    Microverse Master v1.0
    Module: micromaster.bridge

    Optional ME Bridge (Advanced Peripherals 0.8) used only for token
    reinsertion: moving one renamed token from the adjacent inventory into
    the AE network. Not fatal when missing — the Master works without it.

    Target: Lua 5.1 (CC:Tweaked 1.20.1, Advanced Peripherals 0.8)
]]

local util = require("micromaster.util")

local safeCall = util.safeCall

local bridge = nil

-- Returns the bridge handle, or nil (no fatal screen — tokens are optional).
local function findBridge()
    bridge = nil

    local found = peripheral.find("me_bridge")

    if found and not found.peripheralDisabled then
        bridge = found
        return bridge
    end

    return nil
end

local function getBridge()
    return bridge
end

-- Imports `count` of `name` from the adjacent inventory into AE.
-- `fromSlot` targets a specific slot (the token's slot).
local function importItem(side, name, count, fromSlot)
    if not bridge then
        return nil, "No ME Bridge"
    end

    local filter = { name = name, count = count }

    if fromSlot then
        filter.fromSlot = fromSlot
    end

    local ok, moved, err = safeCall(bridge.importItem, side, filter)

    if not ok then
        return nil, tostring(moved)
    end

    if type(moved) ~= "number" then
        return nil, tostring(err or moved or "importItem failed.")
    end

    return moved
end

return {
    findBridge = findBridge,
    getBridge = getBridge,
    importItem = importItem
}
