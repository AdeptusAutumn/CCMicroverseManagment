--[[
    Disk drive support for the Microverse Manager.

    If a disk drive with a mounted disk is attached, a valid
    /disk/missions.lua takes priority over the local micromanager/missions.lua.
    Settings also offer copying the mission file and the settings file
    (micromanager.cfg) to and from the disk.

    The disk mount point is /disk (CC:Tweaked's default for disk drives).
]]

local logic = require("micromanager.logic")

local DISK_ROOT = "/disk"
local DISK_MISSIONS = DISK_ROOT .. "/missions.lua"
local DISK_SETTINGS = DISK_ROOT .. "/micromanager.cfg"
local LOCAL_MISSIONS = "micromanager/missions.lua"
local LOCAL_SETTINGS = "micromanager.cfg"

local function hasDisk()
    local ok, list = pcall(fs.list, DISK_ROOT)

    if not ok or type(list) ~= "table" then
        return false
    end

    return true
end

local function readText(path)
    local file = fs.open(path, "r")

    if not file then
        return nil
    end

    local body = file.readAll()
    file.close()

    if type(body) ~= "string" or body == "" then
        return nil
    end

    return body
end

local function writeText(path, body)
    local file = fs.open(path, "w")

    if not file then
        return false
    end

    file.write(body)
    file.close()

    return true
end

-- Loads and validates /disk/missions.lua. Returns the data table, or nil.
local function loadDiskMissions()
    if not hasDisk() or not fs.exists(DISK_MISSIONS) then
        return nil
    end

    local chunk = loadfile(DISK_MISSIONS)

    if not chunk then
        return nil
    end

    local ok, data = pcall(chunk)

    if not ok or type(data) ~= "table" then
        return nil
    end

    if not logic.validateMissions(data) then
        return nil
    end

    return data
end

-- Copies the local mission file to the disk (verbatim).
local function copyMissionsToDisk()
    if not hasDisk() then
        return false, "no disk mounted"
    end

    local body = readText(LOCAL_MISSIONS)

    if not body then
        return false, "local missions.lua not found"
    end

    if not writeText(DISK_MISSIONS, body) then
        return false, "could not write /disk/missions.lua"
    end

    return true
end

-- Copies a valid /disk/missions.lua to the local file. Validates first.
local function copyMissionsFromDisk()
    local data = loadDiskMissions()

    if not data then
        return false, "no valid missions.lua on the disk"
    end

    local body = readText(DISK_MISSIONS)

    if not body then
        return false, "could not read /disk/missions.lua"
    end

    if not writeText(LOCAL_MISSIONS, body) then
        return false, "could not write micromanager/missions.lua"
    end

    return true
end

-- Copies the local settings file to the disk (verbatim).
local function copySettingsToDisk()
    if not hasDisk() then
        return false, "no disk mounted"
    end

    local body = readText(LOCAL_SETTINGS)

    if not body then
        return false, "micromanager.cfg not found"
    end

    if not writeText(DISK_SETTINGS, body) then
        return false, "could not write /disk/micromanager.cfg"
    end

    return true
end

-- Copies /disk/micromanager.cfg to the local file and reloads settings.
local function copySettingsFromDisk()
    if not hasDisk() or not fs.exists(DISK_SETTINGS) then
        return false, "no micromanager.cfg on the disk"
    end

    local body = readText(DISK_SETTINGS)

    if not body then
        return false, "could not read /disk/micromanager.cfg"
    end

    if not writeText(LOCAL_SETTINGS, body) then
        return false, "could not write micromanager.cfg"
    end

    return true
end

return {
    hasDisk = hasDisk,
    loadDiskMissions = loadDiskMissions,
    copyMissionsToDisk = copyMissionsToDisk,
    copyMissionsFromDisk = copyMissionsFromDisk,
    copySettingsToDisk = copySettingsToDisk,
    copySettingsFromDisk = copySettingsFromDisk,
}
