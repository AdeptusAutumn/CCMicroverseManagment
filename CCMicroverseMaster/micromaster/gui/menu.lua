--[[
    Microverse Master v1.0
    Module: micromaster.gui.menu

    Draw functions and key handlers for the main menu, settings screen and
    slave list. The main event loop owns the state machine.

    Target: Lua 5.1 (CC:Tweaked 1.20.1)
]]

local configModule = require("micromaster.config")
local ui = require("micromaster.gui.common")

local config = configModule.config

local MAIN_MENU = { "Live Monitor", "Settings", "Exit" }

local SETTINGS_ITEMS = {
    { id = "useMonitor", label = "External Monitor" },
    { id = "monitorScale", label = "Monitor Scale" },
    { id = "startupEnabled", label = "Auto-start on boot" },
    { id = "checkForUpdates", label = "Check for Updates" },
    { id = "inventorySide", label = "Token Inventory Side" },
    { id = "tokenPollSeconds", label = "Token Poll Interval" },
    { id = "slaves", label = "Slaves" },
}

local INVENTORY_SIDES = { "None", "north", "south", "east", "west", "top", "bottom" }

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
        elseif item.id == "inventorySide" then
            value = config.inventorySide or "None"
        elseif item.id == "tokenPollSeconds" then
            value = tostring(config.tokenPollSeconds) .. "s"
        elseif item.id == "slaves" then
            value = tostring(#config.slaves) .. " slave(s)"
        end

        if i == selected then
            print("[" .. item.label .. ": " .. value .. "]")
        else
            print(" " .. item.label .. ": " .. value .. " ")
        end
    end
end

local function drawSlaveList(selected)
    ui.header("SLAVES")
    print("Up/Down: select   Enter: add   Del: remove   Q/Esc: back")
    print()

    if #config.slaves == 0 then
        print("No slaves configured.")
        print("Press Enter to add one.")
        return
    end

    local _, offset, _, visible = ui.clampWindow(selected, 0, #config.slaves, ui.getMenuPageSize())

    for i = offset + 1, offset + visible do
        local slave = config.slaves[i]
        if i == selected then
            print("[" .. slave.name .. " (" .. tostring(slave.address) .. ")]")
        else
            print(" " .. slave.name .. " (" .. tostring(slave.address) .. ") ")
        end
    end
end

local function handleMainMenuKey(key, selected)
    if key == keys.up then
        return { action = "move", selected = math.max(1, selected - 1) }
    end

    if key == keys.down then
        return { action = "move", selected = math.min(#MAIN_MENU, selected + 1) }
    end

    if key == keys.enter then
        if selected == 1 then
            return { action = "monitor" }
        elseif selected == 2 then
            return { action = "settings" }
        elseif selected == 3 then
            return { action = "exit" }
        end
    end

    if key == keys.q or key == keys.escape then
        return { action = "exit" }
    end

    return nil
end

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

    if key == keys.enter then
        if item.id == "slaves" then
            return { action = "slaves" }
        end
    end

    if key == keys.left or key == keys.right then
        local direction = (key == keys.left) and -1 or 1

        if item.id == "useMonitor" then
            config.useMonitor = not config.useMonitor
            return { action = "changed" }
        elseif item.id == "startupEnabled" then
            config.startupEnabled = not config.startupEnabled
            return { action = "changed" }
        elseif item.id == "checkForUpdates" then
            config.checkForUpdates = not config.checkForUpdates
            return { action = "changed" }
        elseif item.id == "monitorScale" then
            config.monitorScale = configModule.cycleMonitorScale(config.monitorScale, direction)
            return { action = "changed" }
        elseif item.id == "inventorySide" then
            local index = 1
            for i, side in ipairs(INVENTORY_SIDES) do
                if (side == "None" and config.inventorySide == nil)
                    or side == config.inventorySide then
                    index = i
                    break
                end
            end
            index = index + direction
            if index < 1 then
                index = #INVENTORY_SIDES
            elseif index > #INVENTORY_SIDES then
                index = 1
            end
            config.inventorySide = INVENTORY_SIDES[index] == "None" and nil
                or INVENTORY_SIDES[index]
            return { action = "changed" }
        elseif item.id == "tokenPollSeconds" then
            config.tokenPollSeconds = math.max(1, config.tokenPollSeconds + direction)
            return { action = "changed" }
        end
    end

    if key == keys.q or key == keys.escape then
        return { action = "back" }
    end

    return nil
end

-- Handles a key on the slave list. "add" / "remove" / "back" / "move".
local function handleSlaveKey(key, selected)
    if key == keys.up then
        return { action = "move", selected = math.max(1, selected - 1) }
    end

    if key == keys.down then
        return { action = "move", selected = math.min(math.max(1, #config.slaves), selected + 1) }
    end

    if key == keys.enter then
        return { action = "add" }
    end

    if key == keys.delete and config.slaves[selected] then
        return { action = "remove", index = selected }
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
    drawSettings = drawSettings,
    drawSlaveList = drawSlaveList,
    handleMainMenuKey = handleMainMenuKey,
    handleSettingsKey = handleSettingsKey,
    handleSlaveKey = handleSlaveKey
}
