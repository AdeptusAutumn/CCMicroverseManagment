--[[
    Microverse Manager v1.0
    Module: micromanager.bridge

    ME Bridge detection (Advanced Peripherals 0.8 only) and every direct
    bridge query: stock, craftability, crafting jobs, and AE <-> adjacent
    inventory/fluid transfers (exportItem/importItem/exportFluid/importFluid).

    Target: Lua 5.1 (CC:Tweaked 1.20.1, Advanced Peripherals 0.8)
]]

local util = require("micromanager.util")

local safeCall = util.safeCall

local bridge = nil

local function findBridge()
    bridge = nil

    local found = peripheral.find("me_bridge")

    if found then
        if found.peripheralDisabled then
            term.clear()
            term.setCursorPos(1, 1)

            print("ERROR")
            print()
            print("The ME Bridge is disabled in the")
            print("Advanced Peripherals configuration.")
            print()
            print("Enable it in the mod config and")
            print("restart the computer.")
            print()
            print("Press any key to exit.")

            os.pullEvent("key")

            return nil
        end

        bridge = found
        return bridge
    end

    term.clear()
    term.setCursorPos(1, 1)

    print("ERROR")
    print()
    print("No ME Bridge found.")
    print()
    print("Make sure:")
    print("  1. The Advanced Peripherals")
    print("     ME Bridge is connected.")
    print("  2. The bridge is connected")
    print("     to your AE2 network.")
    print("  3. The computer can see it.")
    print()
    print("Expected peripheral: me_bridge")
    print()
    print("Press any key to exit.")

    os.pullEvent("key")

    return nil
end

local function getBridge()
    return bridge
end

-- 0.8 stacks carry their size in `count`; mirror onto `amount` for callers.
local function normalizeStack(item)
    if type(item) ~= "table" then
        return item
    end

    if item.amount == nil and item.count ~= nil then
        item.amount = item.count
    elseif item.count == nil and item.amount ~= nil then
        item.count = item.amount
    end

    return item
end

-- 0.8 filters: { name, count } (nbtHash only when a hash string is known).
local function makeItemFilter(item, count)
    local filter = {}

    if item.name then
        filter.name = item.name
    end

    if type(item.nbt) == "string" then
        filter.nbtHash = item.nbt
    end

    if count then
        filter.count = count
    end

    return filter
end

local function makeFluidFilter(name, amount)
    return { name = name, count = amount }
end

local function getItemInfo(item)
    local ok, result, err = safeCall(bridge.getItem, makeItemFilter(item))

    if not ok then
        return nil, tostring(result)
    end

    if type(result) ~= "table" then
        return nil, tostring(err or result or "Item not found.")
    end

    return normalizeStack(result)
end

local function getFluidInfo(fluid)
    local ok, result, err = safeCall(bridge.getFluid, makeFluidFilter(fluid.name, 1))

    if not ok then
        return nil, tostring(result)
    end

    if type(result) ~= "table" then
        return nil, tostring(err or result or "Fluid not found.")
    end

    return result
end

local function getCraftableItems()
    local ok, result, err = safeCall(bridge.getCraftableItems, {})

    if not ok then
        return nil, tostring(result)
    end

    if type(result) ~= "table" then
        return nil, tostring(err or result or "Unknown ME Bridge error.")
    end

    for _, item in ipairs(result) do
        normalizeStack(item)
    end

    return result
end

local function getCraftableFluids()
    local ok, result, err = safeCall(bridge.getCraftableFluids, {})

    if not ok then
        return nil, tostring(result)
    end

    if type(result) ~= "table" then
        return nil, tostring(err or result or "Unknown ME Bridge error.")
    end

    return result
end

-- True/false when the bridge answered, nil when it could not.
local function isCraftable(item)
    local ok, result = safeCall(bridge.isCraftable, makeItemFilter(item))

    if not ok then
        return nil, tostring(result)
    end

    return result == true
end

local function isCraftableFluid(fluid)
    local ok, result = safeCall(bridge.isCraftable, makeFluidFilter(fluid.name, 1))

    if not ok then
        return nil, tostring(result)
    end

    return result == true
end

local function isCrafting(item)
    local ok, result = safeCall(bridge.isCrafting, makeItemFilter(item))

    if not ok then
        return nil, tostring(result)
    end

    return result == true
end

local function isCraftingFluid(fluid)
    local ok, result = safeCall(bridge.isCrafting, makeFluidFilter(fluid.name, 1))

    if not ok then
        return nil, tostring(result)
    end

    return result == true
end

-- Returns ok, rawReturn (job object or boolean), err.
local function craftItem(item, count)
    local ok, result, err = safeCall(bridge.craftItem, makeItemFilter(item, count))

    if not ok then
        return false, tostring(result)
    end

    return true, result, err
end

local function craftFluid(fluid, amount)
    local ok, result, err = safeCall(bridge.craftFluid, makeFluidFilter(fluid.name, amount))

    if not ok then
        return false, tostring(result)
    end

    return true, result, err
end

-- Reads a 0.8 crafting job object. Returns state, debugMessage, missingItems.
-- state: "started", "done", "canceled", "error", "pending".
local function probeCraftJob(job)
    local function call(name)
        local method = job[name]

        if type(method) ~= "function" then
            return nil
        end

        local ok, value = pcall(method)

        if not ok then
            return nil
        end

        return value
    end

    local debugMessage = call("getDebugMessage")

    if call("isCanceled") == true then
        return "canceled", debugMessage
    end

    if call("hasErrorOccurred") == true
        or call("isCalculationNotSuccessful") == true
    then
        return "error", debugMessage, call("getMissingItems")
    end

    -- Done before started: isCraftingStarted stays true after completion.
    if call("isDone") == true then
        return "done", debugMessage
    end

    if call("isCraftingStarted") == true then
        return "started", debugMessage
    end

    return "pending", debugMessage
end

local function hasAvailableCraftingCPU()
    local ok, cpus = safeCall(bridge.getCraftingCPUs)

    if not ok or type(cpus) ~= "table" then
        return true, true
    end

    if #cpus == 0 then
        return false, false
    end

    for _, cpu in ipairs(cpus) do
        if cpu.isBusy == false or cpu.isBusy == nil then
            return true, true
        end
    end

    return false, true
end

-- AE -> adjacent inventory/fluid handler. Returns moved amount (0 + status
-- string on failure), or nil + message when the call itself threw.
local function exportItem(side, name, count)
    local ok, moved, err = safeCall(bridge.exportItem, side, { name = name, count = count })

    if not ok then
        return nil, tostring(moved)
    end

    if type(moved) ~= "number" then
        return nil, tostring(err or moved or "exportItem failed.")
    end

    return moved
end

-- Adjacent inventory/fluid handler -> AE. `fromSlot` targets a specific slot
-- (used by the Master token reinsertion; unused by the Manager).
local function importItem(side, name, count, fromSlot)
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

local function exportFluid(side, name, amount)
    local ok, moved, err = safeCall(bridge.exportFluid, side, { name = name, count = amount })

    if not ok then
        return nil, tostring(moved)
    end

    if type(moved) ~= "number" then
        return nil, tostring(err or moved or "exportFluid failed.")
    end

    return moved
end

local function importFluid(side, name, amount)
    local ok, moved, err = safeCall(bridge.importFluid, side, { name = name, count = amount })

    if not ok then
        return nil, tostring(moved)
    end

    if type(moved) ~= "number" then
        return nil, tostring(err or moved or "importFluid failed.")
    end

    return moved
end

return {
    findBridge = findBridge,
    getBridge = getBridge,
    getItemInfo = getItemInfo,
    getFluidInfo = getFluidInfo,
    getCraftableItems = getCraftableItems,
    getCraftableFluids = getCraftableFluids,
    isCraftable = isCraftable,
    isCraftableFluid = isCraftableFluid,
    isCrafting = isCrafting,
    isCraftingFluid = isCraftingFluid,
    craftItem = craftItem,
    craftFluid = craftFluid,
    probeCraftJob = probeCraftJob,
    hasAvailableCraftingCPU = hasAvailableCraftingCPU,
    exportItem = exportItem,
    importItem = importItem,
    exportFluid = exportFluid,
    importFluid = importFluid
}
