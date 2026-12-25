--[[
    Microverse Manager v1.0
    Module: micromanager.peripheral

    Projector controller discovery (getProgress / getMaxProgress / isActive /
    isWorkingEnabled) and external monitor initialisation.

    Target: Lua 5.1 (CC:Tweaked 1.20.1)
]]

local configModule = require("micromanager.config")
local config = configModule.config
local saveConfig = configModule.saveConfig

-- The wrapped controller handle, or nil.
local controller = nil

-- The live monitor handle, or nil.
local extMonitor = nil

-- Tries a side (or every side) for a handle exposing the controller methods.
-- The controller type name is not relied on; method presence is the test.
local function tryControllerSide(side)
    local ok, handle = pcall(peripheral.wrap, side)

    if not ok or not handle then
        return nil
    end

    if type(handle.getProgress) == "function"
        and type(handle.isActive) == "function"
        and type(handle.isWorkingEnabled) == "function"
    then
        return handle
    end

    return nil
end

local function findController()
    controller = tryControllerSide(config.controllerSide)

    if controller then
        return controller
    end

    for _, side in ipairs({ "back", "front", "left", "right", "top", "bottom" }) do
        if side ~= config.controllerSide then
            local handle = tryControllerSide(side)

            if handle then
                controller = handle
                return controller
            end
        end
    end

    return nil
end

local function getController()
    return controller
end

local function refreshController()
    return findController()
end

local function findExternalMonitor()
    if config.monitorName and peripheral.isPresent(config.monitorName) then
        if peripheral.getType(config.monitorName) == "monitor" then
            local m = peripheral.wrap(config.monitorName)
            if m then
                return m
            end
        end
    end

    local m = peripheral.find("monitor")
    if m then
        config.monitorName = peripheral.getName(m)
        saveConfig()
        return m
    end

    return nil
end

local function initMonitor()
    if config.useMonitor then
        extMonitor = findExternalMonitor()
        if extMonitor then
            pcall(extMonitor.setTextScale,
                configModule.normalizeMonitorScale(config.monitorScale))
            pcall(extMonitor.clear)
            pcall(extMonitor.setCursorPos, 1, 1)
        end
    else
        if extMonitor then
            pcall(extMonitor.clear)
        end
        extMonitor = nil
    end
end

local function getMonitor()
    return extMonitor
end

local function setMonitor(m)
    extMonitor = m
end

-- True when the current monitor supports colour (Advanced Monitor).
local function isTouchCapable(m)
    m = m or extMonitor
    if not m then
        return false
    end
    local ok, colour = pcall(m.isColor)
    return ok and colour == true
end

local function applyMonitorScale()
    if not extMonitor then
        return false
    end
    local scale = configModule.normalizeMonitorScale(config.monitorScale)
    return pcall(extMonitor.setTextScale, scale)
end

return {
    findController = findController,
    getController = getController,
    refreshController = refreshController,
    findExternalMonitor = findExternalMonitor,
    initMonitor = initMonitor,
    getMonitor = getMonitor,
    setMonitor = setMonitor,
    isTouchCapable = isTouchCapable,
    applyMonitorScale = applyMonitorScale
}
