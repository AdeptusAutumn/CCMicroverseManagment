--[[
    Microverse Master v1.0
    Module: micromaster.peripheral

    External monitor discovery and initialisation. The Master needs no
    other peripherals (token inventory is read directly by tokens.lua).

    Target: Lua 5.1 (CC:Tweaked 1.20.1)
]]

local configModule = require("micromaster.config")
local config = configModule.config
local saveConfig = configModule.saveConfig

local extMonitor = nil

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
    findExternalMonitor = findExternalMonitor,
    initMonitor = initMonitor,
    getMonitor = getMonitor,
    setMonitor = setMonitor,
    isTouchCapable = isTouchCapable,
    applyMonitorScale = applyMonitorScale
}
