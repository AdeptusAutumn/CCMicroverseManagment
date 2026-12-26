--[[
    Microverse Manager v1.2
    Module: micromanager.gui.menu

    Draw functions and key handlers for the main menu, mission picker and
    settings screen. The main event loop owns the state machine.

    Target: Lua 5.1 (CC:Tweaked 1.20.1)
]]

local configModule = require("micromanager.config")
local ui = require("micromanager.gui.common")

local config = configModule.config

local MAIN_MENU = { "Start Mission", "Status", "Settings", "Exit" }

local SETTINGS_ITEMS = {
    { id = "useMonitor", label = "External Monitor" },
    { id = "monitorScale", label = "Monitor Scale" },
    { id = "startupEnabled", label = "Auto-start on boot" },
    { id = "checkForUpdates", label = "Check for Updates" },
    { id = "controllerSide", label = "Controller Side" },
    { id = "diskSource", label = "Mission config source" },
    { id = "copyMissionsToDisk", label = "Copy missions to disk" },
    { id = "copyMissionsFromDisk", label = "Copy missions from disk" },
    { id = "copySettingsToDisk", label = "Copy settings to disk" },
    { id = "copySettingsFromDisk", label = "Copy settings from disk" },
}

local CONTROLLER_SIDES = { "back", "front", "left", "right", "top", "bottom" }

local function drawMainMenu(selected)
    ui.header("MAIN MENU")
    print("Up/Down: select   Enter: confirm   Q/Esc: exit")
    print()

    local _, offset, _, visible = ui.clampWindow(selected, 0, #MAIN_MENU, ui.getMenuPageSize())

    for i = offset + 1, offset + visible do
        if i == selected then
            print("[" .. MAIN_MENU[i] .. "]")
        else
            print(" " .. MAIN_MENU[i] .. " ")
        end
    end
end

local function drawMissionList(selected, missions)
    ui.header("START MISSION")
    print("Up/Down: select   Enter: start   T: toggle auto-repeat")
    print("Q/Esc: back")
    print()

    local _, offset, _, visible = ui.clampWindow(selected, 0, #missions, ui.getMenuPageSize())

    for i = offset + 1, offset + visible do
        local mission = missions[i]
        local mark = config.autoRepeat[mission.name] and "[Auto]" or "[    ]"
        if i == selected then
            print("[" .. mark .. " " .. mission.name .. "]")
        else
            print(" " .. mark .. " " .. mission.name .. " ")
        end
    end
end

local function drawSettings(selected)
    ui.header("SETTINGS")
    print("Up/Down: select   Enter/Left/Right: change   Q/Esc: back")
    print()

    local _, offset, _, visible = ui.clampWindow(selected, 0, #SETTINGS_ITEMS, ui.getMenuPageSize())

    for i = offset + 1, offset + visible do
        local item = SETTINGS_ITEMS[i]
        local value

        if item.id == "useMonitor" then
            value = config.useMonitor and "On" or "Off"
        elseif item.id == "monitorScale" then
            value = tostring(config.monitorScale) .. "x"
        elseif item.id == "startupEnabled" then
            value = config.startupEnabled and "On" or "Off"
        elseif item.id == "checkForUpdates" then
            value = config.checkForUpdates and "On" or "Off"
        elseif item.id == "controllerSide" then
            value = config.controllerSide or "back"
        elseif item.id == "diskSource" then
            value = config.diskSource == "disk" and "Disk (/disk)" or "Local file"
        elseif item.id == "copyMissionsToDisk" or item.id == "copyMissionsFromDisk"
            or item.id == "copySettingsToDisk" or item.id == "copySettingsFromDisk" then
            value = "Press Enter"
        end

        if i == selected then
            print("[" .. item.label .. ": " .. value .. "]")
        else
            print(" " .. item.label .. ": " .. value .. " ")
        end
    end
end

-- Handles a key on the main menu. Returns { action = ... } or nil.
local function handleMainMenuKey(key, selected)
    if key == keys.up then
        return { action = "move", selected = math.max(1, selected - 1) }
    end

    if key == keys.down then
        return { action = "move", selected = math.min(#MAIN_MENU, selected + 1) }
    end

    if key == keys.enter then
        if selected == 1 then
            return { action = "missions" }
        elseif selected == 2 then
            return { action = "status" }
        elseif selected == 3 then
            return { action = "settings" }
        elseif selected == 4 then
            return { action = "exit" }
        end
    end

    if key == keys.q or key == keys.escape then
        return { action = "exit" }
    end

    return nil
end

-- Handles a key on the mission picker. Returns an action table.
local function handleMissionKey(key, selected, missions)
    if key == keys.up then
        return { action = "move", selected = math.max(1, selected - 1) }
    end

    if key == keys.down then
        return { action = "move", selected = math.min(#missions, selected + 1) }
    end

    if key == keys.enter and missions[selected] then
        return { action = "start", mission = missions[selected] }
    end

    if key == keys.t and missions[selected] then
        return { action = "toggleAutoRepeat", mission = missions[selected] }
    end

    if key == keys.q or key == keys.escape then
        return { action = "back" }
    end

    return nil
end

-- Handles a key on settings. Returns { action = "change" } after mutating.
local function handleSettingsKey(key, selected)
    local item = SETTINGS_ITEMS[selected]

    if not item then
        return nil
    end

    if key == keys.up then
        return { action = "move", selected = math.max(1, selected - 1) }
    end

    if key == keys.down then
        return { action = "move", selected = math.min(#SETTINGS_ITEMS, selected + 1) }
    end

    if key == keys.enter and (item.id == "copyMissionsToDisk"
        or item.id == "copyMissionsFromDisk"
        or item.id == "copySettingsToDisk" or item.id == "copySettingsFromDisk") then
        return { action = "copy", kind = item.id }
    end

    if key == keys.enter or key == keys.left or key == keys.right then
        if item.id == "useMonitor" then
            config.useMonitor = not config.useMonitor
        elseif item.id == "startupEnabled" then
            config.startupEnabled = not config.startupEnabled
        elseif item.id == "checkForUpdates" then
            config.checkForUpdates = not config.checkForUpdates
        elseif item.id == "monitorScale" then
            local direction = (key == keys.left) and -1 or 1
            config.monitorScale = configModule.cycleMonitorScale(config.monitorScale, direction)
        elseif item.id == "controllerSide" then
            local index = 1
            for i, side in ipairs(CONTROLLER_SIDES) do
                if side == config.controllerSide then
                    index = i
                    break
                end
            end
            local direction = (key == keys.left) and -1 or 1
            index = index + direction
            if index < 1 then
                index = #CONTROLLER_SIDES
            elseif index > #CONTROLLER_SIDES then
                index = 1
            end
            config.controllerSide = CONTROLLER_SIDES[index]
        end

        return { action = "changed" }
    end

    if key == keys.q or key == keys.escape then
        return { action = "back" }
    end

    return nil
end

return {
    MAIN_MENU = MAIN_MENU,
    SETTINGS_ITEMS = SETTINGS_ITEMS,
    drawMainMenu = drawMainMenu,
    drawMissionList = drawMissionList,
    drawSettings = drawSettings,
    handleMainMenuKey = handleMainMenuKey,
    handleMissionKey = handleMissionKey,
    handleSettingsKey = handleSettingsKey
}
