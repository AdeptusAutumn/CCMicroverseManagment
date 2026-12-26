--[[
    Microverse Manager v1.0
    Module: micromanager.util

    Pure, side-effect-free helpers shared by every layer.

    Target: Lua 5.1 (CC:Tweaked 1.20.1)
]]

local util = {}

function util.safeCall(func, ...)
    local args = { ... }

    local ok, a, b, c, d = pcall(function()
        return func(unpack(args))
    end)

    if not ok then
        return false, a
    end

    return true, a, b, c, d
end

function util.formatNumber(n)
    n = tonumber(n) or 0

    local str = tostring(math.floor(n))

    while true do
        local newStr, count = str:gsub("^(-?%d+)(%d%d%d)", "%1,%2")

        str = newStr

        if count == 0 then
            break
        end
    end

    return str
end

function util.truncate(text, length)
    text = tostring(text or "")

    if length <= 0 then
        return ""
    end

    if #text <= length then
        return text
    end

    if length <= 3 then
        return text:sub(1, length)
    end

    return text:sub(1, length - 3) .. "..."
end

function util.padRight(text, length)
    text = tostring(text or "")
    if #text >= length then
        return text:sub(1, length)
    end
    return text .. string.rep(" ", length - #text)
end

-- Waits `seconds` while yielding to the event queue, so rednet messages and
-- timers keep arriving instead of being swallowed by sleep().
function util.wait(seconds)
    local timer = os.startTimer(seconds)

    while true do
        local event, p1 = os.pullEvent()
        if event == "timer" and p1 == timer then
            return
        end
    end
end

-- Waits up to `timeout` seconds for an event. Returns the event tuple,
-- or nil when the timeout elapses. CC:Tweaked has no os.pullEventTimeout,
-- so this is the standard startTimer + pullEvent replacement.
function util.pullEventTimeout(timeout)
    local timer = os.startTimer(timeout or 1)

    while true do
        local event, p1, p2, p3 = os.pullEvent()

        if event == "timer" and p1 == timer then
            return nil
        end

        return event, p1, p2, p3
    end
end

return util
