--[[
    Microverse Manager v1.0
    Module: micromanager.logic

    Mission state machine: pre-flight (working enabled), prepare (autocraft
    consumables, wait for a free miner), feed (barrel / fluid handler), wait
    (controller isActive / progress), collect (outputs back into AE), repeat.

    Runs synchronously. While it waits it pumps the event queue (see
    `pump`), so the display keeps redrawing and the Master keeps getting
    answers without needing a coroutine scheduler.

    Target: Lua 5.1 (CC:Tweaked 1.20.1, Advanced Peripherals 0.8)
]]

local configModule = require("micromanager.config")
local bridge = require("micromanager.bridge")
local peripheralModule = require("micromanager.peripheral")
local transfer = require("micromanager.transfer")
local util = require("micromanager.util")

local config = configModule.config

-- Shared status, read by the display and reported to the Master.
local status = {
    state = "idle",       -- idle | preparing | feeding | waiting | collecting | error
    mission = nil,
    startedAt = nil,
    durationSeconds = nil,
    progress = nil,
    maxProgress = nil,
    isActive = false,
    workingEnabled = nil,
    lastResult = nil,     -- "success" | "failure" | nil
    lastMission = nil,    -- name of the last finished mission
    lastMessage = nil,
    runsCompleted = 0,
    runsRequested = nil,
}

-- Set by the main loop / net module to abort the current mission.
local stopRequested = false

-- Callbacks installed by the main loop while a mission runs:
--   tick()                     redraw terminal + monitor
--   event(name, p1, p2, p3)    handle keys / rednet / monitor touches
local hooks = {}

local function setHooks(newHooks)
    hooks = newHooks or {}
end

-- Waits up to `timeout` seconds, forwarding every event to hooks.event.
-- Returns nil on timeout, otherwise the event name and its parameters.
local function pump(timeout)
    local event, p1, p2, p3 = util.pullEventTimeout(timeout or configModule.STATUS_POLL)

    if not event then
        return nil
    end

    if hooks.event then
        hooks.event(event, p1, p2, p3)
    end

    return event, p1, p2, p3
end

local function tick()
    if hooks.tick then
        hooks.tick()
    end
end

local function setStopRequested(value)
    stopRequested = value == true
end

local function isStopRequested()
    return stopRequested
end

local function getStatus()
    return status
end

local function setState(state, message)
    status.state = state
    if message then
        status.lastMessage = message
    end
end

-- Reads the controller once (best-effort; nil on failure).
-- When every read fails the handle has probably been invalidated (projector
-- broken, replaced or moved), so it is re-discovered once and read again.
local function readController()
    local handle = peripheralModule.getController()

    if not handle then
        handle = peripheralModule.refreshController()
    end

    if not handle then
        return nil
    end

    local function readFrom(h)
        local ok, active = pcall(h.isActive)
        local ok2, progress = pcall(h.getProgress)
        local ok3, maxProgress = pcall(h.getMaxProgress)
        local ok4, enabled = pcall(h.isWorkingEnabled)

        return ok, active, ok2, progress, ok3, maxProgress, ok4, enabled
    end

    local ok, active, ok2, progress, ok3, maxProgress, ok4, enabled = readFrom(handle)

    if not (ok or ok2 or ok3 or ok4) then
        handle = peripheralModule.refreshController()

        if handle then
            ok, active, ok2, progress, ok3, maxProgress, ok4, enabled = readFrom(handle)
        end
    end

    if ok then
        status.isActive = active == true
    end
    if ok2 and type(progress) == "number" then
        status.progress = progress
    end
    if ok3 and type(maxProgress) == "number" then
        status.maxProgress = maxProgress
    end
    if ok4 then
        status.workingEnabled = enabled == true
    end

    return handle
end

-- Polls until `seconds` elapse, keeping the event queue drained.
-- Returns true if stopped.
local function waitSeconds(seconds)
    local deadline = os.clock() + seconds

    while os.clock() < deadline do
        pump(0.25)
        tick()

        if stopRequested then
            return true
        end
    end

    return stopRequested
end

-- Waits for a crafting job object to reach a terminal state.
local function waitForJob(job, timeout)
    local deadline = os.clock() + (timeout or configModule.CRAFT_JOB_TIMEOUT)

    while os.clock() < deadline do
        local state = bridge.probeCraftJob(job)

        if state == "done" or state == "canceled" or state == "error" then
            return state
        end

        pump(configModule.CRAFT_JOB_POLL_INTERVAL)

        if stopRequested then
            return "stopped"
        end
    end

    return "pending"
end

-- Requests a craft and waits for it. Returns true when stock is now enough.
local function requestCraftItem(item, needed, count)
    local ok, job, err = bridge.craftItem(item, count)

    if not ok then
        return false, tostring(job)
    end

    if type(job) == "table" then
        waitForJob(job, configModule.CRAFT_JOB_TIMEOUT)
    elseif type(job) == "boolean" and job == false then
        return false, tostring(err or "craft refused")
    end

    local info = bridge.getItemInfo(item)
    return info ~= nil and (info.amount or 0) >= needed
end

local function requestCraftFluid(fluid, needed, amount)
    local ok, job, err = bridge.craftFluid(fluid, amount)

    if not ok then
        return false, tostring(job)
    end

    if type(job) == "table" then
        waitForJob(job, configModule.CRAFT_JOB_TIMEOUT)
    elseif type(job) == "boolean" and job == false then
        return false, tostring(err or "craft refused")
    end

    local info = bridge.getFluidInfo(fluid)
    return info ~= nil and (info.amount or 0) >= needed
end

-- Ensures stock for one consumable / fluid, autocrafting as needed with
-- backoff. Returns true when stock is enough, false when it cannot be met.
local function ensureStockItem(item, count)
    local info = bridge.getItemInfo(item)

    if info and (info.amount or 0) >= count then
        return true
    end

    if bridge.isCraftable(item) ~= true then
        return false, "not craftable: " .. item.name
    end

    local delay = configModule.CRAFT_RETRY_BASE
    local attempts = 0

    while attempts < 5 and not stopRequested do
        attempts = attempts + 1

        if not bridge.hasAvailableCraftingCPU() then
            waitSeconds(5)
        else
            local ok, err = requestCraftItem(item, count, count)

            if ok then
                return true
            end

            if not err then
                -- Stock still short; wait and retry with backoff.
                waitSeconds(delay)
                delay = math.min(delay * 2, configModule.CRAFT_RETRY_CAP)
            else
                return false, err
            end
        end
    end

    return false, "still missing: " .. item.name
end

local function ensureStockFluid(fluid, amount)
    local info = bridge.getFluidInfo(fluid)

    if info and (info.amount or 0) >= amount then
        return true
    end

    if bridge.isCraftableFluid(fluid) ~= true then
        return false, "not craftable: " .. fluid.name
    end

    local delay = configModule.CRAFT_RETRY_BASE
    local attempts = 0

    while attempts < 5 and not stopRequested do
        attempts = attempts + 1

        if not bridge.hasAvailableCraftingCPU() then
            waitSeconds(5)
        else
            local ok, err = requestCraftFluid(fluid, amount, amount)

            if ok then
                return true
            end

            if not err then
                waitSeconds(delay)
                delay = math.min(delay * 2, configModule.CRAFT_RETRY_CAP)
            else
                return false, err
            end
        end
    end

    return false, "still missing: " .. fluid.name
end

-- Waits until one free miner is in AE stock. Never crafts a miner.
local function waitForMiner(miner)
    while not stopRequested do
        local info = bridge.getItemInfo({ name = miner })

        if info and (info.amount or 0) >= 1 then
            return true
        end

        setState("waiting", "Waiting for a free " .. miner)
        tick()
        waitSeconds(configModule.CHECK_INTERVAL)
    end

    return false
end

-- Waits for the recipe: isActive true, then isActive false with progress at
-- max. Returns "done", "timeout", or "stopped".
local function waitForRecipe(mission, pipeMargin)
    local deadline = os.clock() + mission.durationSeconds + pipeMargin
    local started = false

    while os.clock() < deadline do
        readController()
        tick()

        if status.isActive then
            started = true
        end

        if started and not status.isActive
            and status.progress ~= nil and status.maxProgress ~= nil
            and status.progress >= status.maxProgress
        then
            return "done"
        end

        if stopRequested then
            return "stopped"
        end

        pump(configModule.STATUS_POLL)
    end

    return "timeout"
end

-- Runs one mission run (one feed/wait/collect cycle).
-- Returns "success" or "failure" (+ message).
local function runOnce(mission, barrelSide, fluidSide, pipeMargin)
    readController()

    if status.workingEnabled == false then
        setState("error", "Working is disabled!")
        return "failure", "Working is disabled!"
    end

    setState("preparing", "Checking consumables")
    tick()

    for _, item in ipairs(mission.consumables or {}) do
        local ok, err = ensureStockItem(item, item.count)

        if not ok then
            setState("error", err)
            return "failure", err
        end

        if stopRequested then
            return "failure", "Stopped"
        end
    end

    for _, fluid in ipairs(mission.fluids or {}) do
        local ok, err = ensureStockFluid(fluid, fluid.amount)

        if not ok then
            setState("error", err)
            return "failure", err
        end

        if stopRequested then
            return "failure", "Stopped"
        end
    end

    if not waitForMiner(mission.miner) then
        setState("error", "Stopped")
        return "failure", "Stopped"
    end

    setState("feeding", "Feeding barrel")
    tick()

    local ok, err = transfer.feedMission(mission, barrelSide, fluidSide)

    if not ok then
        setState("error", err)
        transfer.recoverBarrel(mission, barrelSide, fluidSide)
        return "failure", err
    end

    setState("waiting", "Waiting for recipe")
    tick()

    local result = waitForRecipe(mission, pipeMargin)

    if result ~= "done" then
        setState("error", "Recipe timed out / stopped")
        transfer.recoverBarrel(mission, barrelSide, fluidSide)
        return "failure", "Recipe timed out"
    end

    setState("collecting", "Collecting outputs")
    tick()

    local collected = transfer.collectOutputs(mission, barrelSide)

    local minerName = mission.minerReturnsDamaged
        and (mission.miner .. "_damaged") or mission.miner

    if (collected[minerName] or 0) < 1 then
        setState("error", "Miner not returned!")
        return "failure", "Miner not returned"
    end

    status.runsCompleted = status.runsCompleted + 1

    return "success"
end

-- Runs a mission `repeats` times (infinite when autoRepeat), until stopped.
-- Sets status.lastResult / lastMessage on the final outcome.
local function runMission(mission, barrelSide, fluidSide, pipeMargin, repeats, autoRepeat)
    status.mission = mission.name
    status.lastMission = mission.name
    status.durationSeconds = mission.durationSeconds
    status.startedAt = os.clock()
    status.runsCompleted = 0
    status.runsRequested = autoRepeat and "infinite" or repeats
    status.lastResult = nil
    stopRequested = false

    local infinite = autoRepeat == true

    tick()

    while not stopRequested do
        local result, err = runOnce(mission, barrelSide, fluidSide, pipeMargin)

        status.lastResult = result == "success" and "success" or "failure"
        status.lastMessage = err

        if result ~= "success" then
            break
        end

        if not infinite and status.runsCompleted >= repeats then
            break
        end
    end

    status.state = "idle"
    status.mission = nil
    status.progress = nil
    status.maxProgress = nil
    status.isActive = false
    status.startedAt = nil
    status.durationSeconds = nil

    tick()

    return status.lastResult
end

-- Validates the loaded missions table. Returns true, or false + message.
local function validateMissions(data)
    if type(data) ~= "table" then
        return false, "missions.lua did not return a table"
    end

    if type(data.missions) ~= "table" or #data.missions == 0 then
        return false, "No missions defined"
    end

    local seen = {}

    for _, mission in ipairs(data.missions) do
        if type(mission) ~= "table" or type(mission.name) ~= "string"
            or mission.name == "" then
            return false, "Mission missing a name"
        end

        if seen[mission.name] then
            return false, "Duplicate mission name: " .. mission.name
        end

        seen[mission.name] = true

        if type(mission.miner) ~= "string" or mission.miner == "" then
            return false, mission.name .. ": no miner"
        end

        if type(mission.durationSeconds) ~= "number"
            or mission.durationSeconds <= 0 then
            return false, mission.name .. ": bad durationSeconds"
        end

        if type(mission.consumables) ~= "table"
            or type(mission.outputs) ~= "table" then
            return false, mission.name .. ": missing consumables/outputs"
        end
    end

    return true
end

local function findMission(data, name)
    for _, mission in ipairs(data.missions or {}) do
        if mission.name == name then
            return mission
        end
    end

    return nil
end

return {
    status = status,
    setHooks = setHooks,
    setStopRequested = setStopRequested,
    isStopRequested = isStopRequested,
    getStatus = getStatus,
    readController = readController,
    runMission = runMission,
    validateMissions = validateMissions,
    findMission = findMission
}
