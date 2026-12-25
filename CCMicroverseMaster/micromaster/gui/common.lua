--[[
    Microverse Master v1.0
    Module: micromaster.gui.common

    Terminal setup, shared drawing helpers, and the pager.

    Target: Lua 5.1 (CC:Tweaked 1.20.1)
]]

local configModule = require("micromaster.config")
local util = require("micromaster.util")

local w, h = term.getSize()

local MENU_ITEMS_PER_PAGE = math.max(5, h - 10)

local function getWidth()
    return w
end

local function getHeight()
    return h
end

local function getMenuPageSize()
    return MENU_ITEMS_PER_PAGE
end

local function flushCharEvents()
    local timer = os.startTimer(0.05)
    while true do
        local event, p1 = os.pullEvent()
        if event == "timer" and p1 == timer then
            break
        end
    end
end

local function clear()
    w, h = term.getSize()
    MENU_ITEMS_PER_PAGE = math.max(5, h - 10)
    term.clear()
    term.setCursorPos(1, 1)
end

local function header(title)
    clear()

    print("========================================")
    print("      MICROVERSE MASTER v" .. configModule.VERSION)
    print("========================================")
    print(title or "")
    print("----------------------------------------")
end

local function pause(message)
    print()
    print(message or "Press any key to continue...")
    os.pullEvent("key")
    flushCharEvents()
end

local function askNumber(prompt, default)
    flushCharEvents()
    term.setCursorBlink(true)

    while true do
        term.write(prompt)

        if default ~= nil then
            term.write(" [" .. tostring(default) .. "]")
        end

        term.write(": ")

        local input = read()

        if input == "" and default ~= nil then
            term.setCursorBlink(false)
            return tonumber(default)
        end

        local number = tonumber(input)

        if number and number >= 0 and number == math.floor(number) then
            term.setCursorBlink(false)
            return number
        end

        print("Please enter a whole number (0 or higher).")
    end
end

local function askConfirm(question, defaultYes)
    local choice = defaultYes and 1 or 2
    local labels = { "Yes", "No" }

    flushCharEvents()

    while true do
        term.write(question .. " ")

        for i, label in ipairs(labels) do
            if i == choice then
                term.write("[" .. label .. "]")
            else
                term.write(" " .. label .. " ")
            end

            if i < #labels then
                term.write("  ")
            end
        end

        local event, p1 = os.pullEvent()

        if event == "key" then
            if p1 == keys.left then
                choice = math.max(1, choice - 1)
            elseif p1 == keys.right then
                choice = math.min(#labels, choice + 1)
            elseif p1 == keys.enter then
                print()
                return choice == 1
            elseif p1 == keys.q or p1 == keys.escape then
                print()
                return false
            end
        end

        local _, y = term.getCursorPos()
        term.setCursorPos(1, y)
        term.clearLine()
    end
end

local function promptText(prompt)
    flushCharEvents()
    term.setCursorBlink(true)
    term.write(prompt .. ": ")
    local input = read()
    term.setCursorBlink(false)
    return input or ""
end

local function clampWindow(selected, offset, total, pageSize)
    pageSize = math.max(1, pageSize or MENU_ITEMS_PER_PAGE)

    if total <= 0 then
        return 1, 0, 0, 0
    end

    if selected > total then
        selected = total
    elseif selected < 1 then
        selected = 1
    end

    if selected <= offset then
        offset = selected - 1
    elseif selected > offset + pageSize then
        offset = selected - pageSize
    end

    local maxOffset = math.max(0, total - pageSize)

    if offset > maxOffset then
        offset = maxOffset
    elseif offset < 0 then
        offset = 0
    end

    local visibleCount = math.min(pageSize, total - offset)

    return selected, offset, maxOffset, visibleCount
end

local function stepPage(selected, offset, total, pageSize, delta)
    pageSize = math.max(1, pageSize or MENU_ITEMS_PER_PAGE)

    local _, _, maxOffset = clampWindow(selected, offset, total, pageSize)

    if delta < 0 then
        selected = math.max(1, selected - pageSize)
        offset = math.max(0, offset - pageSize)
    else
        selected = math.min(total, selected + pageSize)
        offset = math.min(maxOffset, offset + pageSize)
    end

    return selected, offset
end

return {
    getWidth = getWidth,
    getHeight = getHeight,
    getMenuPageSize = getMenuPageSize,
    clear = clear,
    header = header,
    pause = pause,
    flushCharEvents = flushCharEvents,
    askNumber = askNumber,
    askConfirm = askConfirm,
    promptText = promptText,
    clampWindow = clampWindow,
    stepPage = stepPage,
    formatNumber = util.formatNumber,
    truncate = util.truncate,
    padRight = util.padRight
}
