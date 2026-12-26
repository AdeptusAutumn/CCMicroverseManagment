--[[
    Microverse Master v1.0
    Module: micromaster.config

    Constants, in-memory configuration defaults, and config persistence.
    Owns the single shared `config` table that every other module reads.

    Target: Lua 5.1 (CC:Tweaked 1.20.1)
]]

local CONFIG_FILE = "micromaster.cfg"
local STARTUP_FILE = "startup.lua"

-- Seconds between full slave status polls.
local CHECK_INTERVAL = 5

-- Seconds between token inventory polls (when an inventory is configured).
local TOKEN_POLL = 5

-- Minimum seconds between two mission dispatches (touch or token).
local DISPATCH_THROTTLE = 1

local MONITOR_SCALES = { 0.5, 1.0, 1.5, 2.0, 2.5, 3.0, 3.5, 4.0, 4.5, 5.0 }
local DEFAULT_MONITOR_SCALE = 0.5

local VERSION = "1.3.1"

local VERSION_URL =
    "https://raw.githubusercontent.com/AdeptusAutumn/CCMicroverseManagment/main/CCMicroverseMaster/version.txt"

local config = {
    useMonitor = false,
    monitorName = nil,
    monitorScale = DEFAULT_MONITOR_SCALE,
    slideshowEnabled = true,
    startupEnabled = false,
    checkForUpdates = true,
    -- Adjacent inventory for the token queue (nil disables tokens).
    inventorySide = nil,
    tokenPollSeconds = TOKEN_POLL,
    -- Slaves: { { name = ..., address = <rednet id> }, ... }
    slaves = {},
    version = VERSION
}

local function saveConfig()
    local file = fs.open(CONFIG_FILE, "w")

    if not file then
        return false, "Could not open config file."
    end

    file.write(textutils.serialize(config))
    file.close()

    return true
end

local previousVersion = nil

local function getLoadedVersion()
    return previousVersion
end

local function loadConfig()
    if not fs.exists(CONFIG_FILE) then
        return
    end

    local file = fs.open(CONFIG_FILE, "r")

    if not file then
        return
    end

    local contents = file.readAll()
    file.close()

    local ok, data = pcall(textutils.unserialize, contents)

    local loadedOk = false

    if ok and type(data) == "table" then
        config = data
        loadedOk = true

        if type(data.version) == "string" then
            previousVersion = data.version
        end
    end

    if config.useMonitor == nil then
        config.useMonitor = false
    end

    if config.monitorScale == nil then
        config.monitorScale = DEFAULT_MONITOR_SCALE
    end

    if config.startupEnabled == nil then
        config.startupEnabled = false
    end

    if config.slideshowEnabled == nil then
        config.slideshowEnabled = true
    end

    if config.checkForUpdates == nil then
        config.checkForUpdates = true
    end

    if type(config.slaves) ~= "table" then
        config.slaves = {}
    end

    if type(config.tokenPollSeconds) ~= "number" or config.tokenPollSeconds <= 0 then
        config.tokenPollSeconds = TOKEN_POLL
    end

    config.version = VERSION

    if loadedOk and previousVersion ~= VERSION then
        saveConfig()
    end
end

local function normalizeMonitorScale(scale)
    scale = tonumber(scale)

    if scale == nil then
        return DEFAULT_MONITOR_SCALE
    end

    local best = MONITOR_SCALES[1]
    local bestDelta = math.abs(scale - best)

    for _, candidate in ipairs(MONITOR_SCALES) do
        local delta = math.abs(scale - candidate)
        if delta < bestDelta then
            best = candidate
            bestDelta = delta
        end
    end

    return best
end

local function cycleMonitorScale(scale, direction)
    scale = normalizeMonitorScale(scale)
    direction = (tonumber(direction) or 1) < 0 and -1 or 1

    local index = 1

    for i, candidate in ipairs(MONITOR_SCALES) do
        if candidate == scale then
            index = i
            break
        end
    end

    index = index + direction

    if index < 1 then
        index = #MONITOR_SCALES
    elseif index > #MONITOR_SCALES then
        index = 1
    end

    return MONITOR_SCALES[index]
end

loadConfig()

return {
    CONFIG_FILE = CONFIG_FILE,
    STARTUP_FILE = STARTUP_FILE,
    CHECK_INTERVAL = CHECK_INTERVAL,
    TOKEN_POLL = TOKEN_POLL,
    DISPATCH_THROTTLE = DISPATCH_THROTTLE,
    VERSION = VERSION,
    VERSION_URL = VERSION_URL,
    MONITOR_SCALES = MONITOR_SCALES,
    DEFAULT_MONITOR_SCALE = DEFAULT_MONITOR_SCALE,
    config = config,
    saveConfig = saveConfig,
    loadConfig = loadConfig,
    normalizeMonitorScale = normalizeMonitorScale,
    cycleMonitorScale = cycleMonitorScale,
    getLoadedVersion = getLoadedVersion
}
