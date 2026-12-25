--[[
    Microverse Manager v1.0
    Module: micromanager.transfer

    Feeds a mission into the barrel / fluid handler and collects its outputs
    back into the AE network, through the ME Bridge. The barrel is the only
    item interface the Manager has (pipes move items to/from the hatches).

    Target: Lua 5.1 (CC:Tweaked 1.20.1, Advanced Peripherals 0.8)
]]

local bridge = require("micromanager.bridge")

-- Moves `count` of `name` into the barrel, looping until everything moved
-- or the bridge reports 0. Returns moved total, or nil + message.
local function moveItemToBarrel(side, name, count)
    local movedTotal = 0

    while movedTotal < count do
        local moved, err = bridge.exportItem(side, name, count - movedTotal)

        if moved == nil then
            return movedTotal, tostring(err)
        end

        if moved <= 0 then
            break
        end

        movedTotal = movedTotal + moved
    end

    return movedTotal
end

-- Moves up to `count` of `name` from the barrel into AE. Returns moved total.
local function moveItemFromBarrel(side, name, count)
    local movedTotal = 0

    while movedTotal < count do
        local moved, err = bridge.importItem(side, name, count - movedTotal)

        if moved == nil then
            return movedTotal, tostring(err)
        end

        if moved <= 0 then
            break
        end

        movedTotal = movedTotal + moved
    end

    return movedTotal
end

local function moveFluidToHandler(side, name, amount)
    local movedTotal = 0

    while movedTotal < amount do
        local moved, err = bridge.exportFluid(side, name, amount - movedTotal)

        if moved == nil then
            return movedTotal, tostring(err)
        end

        if moved <= 0 then
            break
        end

        movedTotal = movedTotal + moved
    end

    return movedTotal
end

local function moveFluidFromHandler(side, name, amount)
    local movedTotal = 0

    while movedTotal < amount do
        local moved, err = bridge.importFluid(side, name, amount - movedTotal)

        if moved == nil then
            return movedTotal, tostring(err)
        end

        if moved <= 0 then
            break
        end

        movedTotal = movedTotal + moved
    end

    return movedTotal
end

-- Feeds one mission: miner first, then consumables, then fluids.
-- Returns true, or false + message when anything did not fully move.
local function feedMission(mission, barrelSide, fluidSide)
    local moved, err = moveItemToBarrel(barrelSide, mission.miner, 1)

    if moved ~= 1 then
        return false, "Miner did not move (" .. tostring(moved or 0) .. "/1)"
            .. (err and ": " .. err or "")
    end

    for _, item in ipairs(mission.consumables or {}) do
        local moved, err = moveItemToBarrel(barrelSide, item.name, item.count)

        if moved ~= item.count then
            return false, "Consumable " .. item.name .. " moved "
                .. tostring(moved or 0) .. "/" .. item.count
                .. (err and ": " .. err or "")
        end
    end

    for _, fluid in ipairs(mission.fluids or {}) do
        if fluidSide then
            local moved, err = moveFluidToHandler(fluidSide, fluid.name, fluid.amount)

            if moved ~= fluid.amount then
                return false, "Fluid " .. fluid.name .. " moved "
                    .. tostring(moved or 0) .. "/" .. fluid.amount
                    .. (err and ": " .. err or "")
            end
        end
    end

    return true
end

-- Collects the expected outputs (and the returned miner) from the barrel.
-- Returns a table { [name] = collectedCount } plus ok (all expected counts met).
local function collectOutputs(mission, barrelSide)
    local collected = {}

    local minerName = mission.minerReturnsDamaged
        and (mission.miner .. "_damaged") or mission.miner

    local moved = moveItemFromBarrel(barrelSide, minerName, 1)
    collected[minerName] = moved

    for _, output in ipairs(mission.outputs or {}) do
        local moved = moveItemFromBarrel(barrelSide, output.name, output.count)
        collected[output.name] = (collected[output.name] or 0) + moved
    end

    return collected
end

-- Best-effort recovery: pull back the miner, consumables and outputs still
-- in the barrel, and fluids still in the handler. Items already piped into
-- the input bus cannot be reached from here (accepted limitation).
local function recoverBarrel(mission, barrelSide, fluidSide)
    moveItemFromBarrel(barrelSide, mission.miner, 1)
    moveItemFromBarrel(barrelSide, mission.miner .. "_damaged", 1)

    for _, item in ipairs(mission.consumables or {}) do
        moveItemFromBarrel(barrelSide, item.name, item.count)
    end

    for _, output in ipairs(mission.outputs or {}) do
        moveItemFromBarrel(barrelSide, output.name, output.count)
    end

    for _, fluid in ipairs(mission.fluids or {}) do
        if fluidSide then
            moveFluidFromHandler(fluidSide, fluid.name, fluid.amount)
        end
    end
end

return {
    moveItemToBarrel = moveItemToBarrel,
    moveItemFromBarrel = moveItemFromBarrel,
    moveFluidToHandler = moveFluidToHandler,
    moveFluidFromHandler = moveFluidFromHandler,
    feedMission = feedMission,
    collectOutputs = collectOutputs,
    recoverBarrel = recoverBarrel
}
