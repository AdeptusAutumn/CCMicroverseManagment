--[[
    Microverse Manager v1.0
    Module: micromanager.config

    Constants, in-memory configuration defaults, and config persistence.
    Owns the single shared `config` table that every other module reads.

    Target: Lua 5.1 (CC:Tweaked 1.20.1)
]]

local CONFIG_FILE = "micromanager.cfg"
local STARTUP_FILE = "startup.lua"

-- Seconds between full status polls.
local CHECK_INTERVAL = 5

-- How often the live display is refreshed while a mission runs.
local STATUS_POLL = 0.5

-- Seconds to wait before verifying that a craft job actually started.
local CRAFT_VERIFY_DELAY = 0.6

-- Advanced Peripherals 0.8 hands back a job object and keeps calculating in
-- the background. How long to watch that object, and how often to look.
local CRAFT_JOB_TIMEOUT = 3
local CRAFT_JOB_POLL_INTERVAL = 0.1

-- Backoff before re-requesting an item whose craft finished without bringing
-- stock up. Doubles per attempt, capped.
local CRAFT_RETRY_BASE = 30
local CRAFT_RETRY_CAP = 600

-- Legal values for Monitor.setTextScale() in CC:Tweaked.
local MONITOR_SCALES = { 0.5, 1.0, 1.5, 2.0, 2.5, 3.0, 3.5, 4.0, 4.5, 5.0 }
local DEFAULT_MONITOR_SCALE = 0.5

local VERSION = "1.3.1"

local VERSION_URL =
    "https://raw.githubusercontent.com/AdeptusAutumn/CCMicroverseManagment/main/CCMicroverseManager/version.txt"

local config = {
    useMonitor = false,
    monitorName = nil,
    monitorScale = DEFAULT_MONITOR_SCALE,
    slideshowEnabled = true,
    startupEnabled = false,
    checkForUpdates = true,
    -- Side the projector controller peripheral sits on (verified: "back").
    controllerSide = "back",
    -- Rednet address of the Master, if linked (informational only).
    masterAddress = nil,
    -- Per-mission infinite auto-repeat toggles: { [missionName] = true }.
    autoRepeat = {},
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

    if type(config.autoRepeat) ~= "table" then
        config.autoRepeat = {}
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
    STATUS_POLL = STATUS_POLL,
    CRAFT_VERIFY_DELAY = CRAFT_VERIFY_DELAY,
    CRAFT_JOB_TIMEOUT = CRAFT_JOB_TIMEOUT,
    CRAFT_JOB_POLL_INTERVAL = CRAFT_JOB_POLL_INTERVAL,
    CRAFT_RETRY_BASE = CRAFT_RETRY_BASE,
    CRAFT_RETRY_CAP = CRAFT_RETRY_CAP,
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
