--[[
    Microverse Manager v1.0
    Module: micromanager.update

    Version comparison and the once-per-boot "is a newer version published?"
    check. Never throws, never blocks long; every failure means "no update
    known".

    Target: Lua 5.1 (CC:Tweaked 1.20.1)
]]

local configModule = require("micromanager.config")

local latestVersion = nil

local function parseVersion(text)
    if type(text) ~= "string" then
        return nil
    end

    text = text:gsub("%s+", "")

    if text == "" then
        return nil
    end

    if text:sub(1, 1) == "." or text:sub(-1) == "."
        or text:find("..", 1, true) then
        return nil
    end

    local parts = {}

    for piece in text:gmatch("[^.]+") do
        local n = tonumber(piece)

        if n == nil or n < 0 or n ~= math.floor(n) or not piece:match("^%d+$") then
            return nil
        end

        parts[#parts + 1] = n
    end

    if #parts == 0 then
        return nil
    end

    return parts
end

local function compareParsed(a, b)
    if not a or not b then
        return nil
    end

    local count = math.max(#a, #b)

    for i = 1, count do
        local left = a[i] or 0
        local right = b[i] or 0

        if left < right then
            return -1
        elseif left > right then
            return 1
        end
    end

    return 0
end

local function compareVersions(a, b)
    return compareParsed(parseVersion(a), parseVersion(b))
end

local function isNewer(candidate, current)
    return compareVersions(candidate, current) == 1
end

local REQUEST_TIMEOUT = 3

local function fetchText(url)
    if not http or type(http.request) ~= "function" then
        return nil
    end

    local ok, requestId = pcall(http.request, url)

    if not ok or not requestId then
        return nil
    end

    local timerId = os.startTimer(REQUEST_TIMEOUT)

    while true do
        local event, eventUrl, response = os.pullEvent()

        if event == "http_success" and eventUrl == url then
            local readOk, body = pcall(response.readAll)

            pcall(response.close)

            if readOk and type(body) == "string" then
                return body
            end

            return nil

        elseif event == "http_failure" and eventUrl == url then
            return nil

        elseif event == "timer" and eventUrl == timerId then
            return nil
        end
    end
end

local function fetchLatestVersion(versionURL)
    local body = fetchText(versionURL or configModule.VERSION_URL)

    if not body then
        return nil
    end

    local parsed = parseVersion(body)

    if not parsed then
        return nil
    end

    latestVersion = body:gsub("%s+", "")

    return latestVersion
end

local function check()
    if not configModule.config.checkForUpdates then
        return false, nil
    end

    local latest = fetchLatestVersion()

    if not latest then
        return false, nil
    end

    return isNewer(latest, configModule.VERSION), latest
end

local function currentVersion()
    return configModule.VERSION
end

local function getLatestVersion()
    return latestVersion
end

local function isUpdateAvailable()
    return isNewer(latestVersion, configModule.VERSION)
end

return {
    VERSION_URL = configModule.VERSION_URL,
    parseVersion = parseVersion,
    compareVersions = compareVersions,
    isNewer = isNewer,
    fetchLatestVersion = fetchLatestVersion,
    check = check,
    currentVersion = currentVersion,
    getLatestVersion = getLatestVersion,
    isUpdateAvailable = isUpdateAvailable
}
