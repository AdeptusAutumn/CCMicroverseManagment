--[[
    Microverse Manager v1.3.1
    Installer / launcher.

    Copy this one file to the ComputerCraft computer and run it:

        micromanager            install from main (latest)
        micromanager 1.0       install from branch v1.0 (exact release)

    Save it under a name that is NOT "micromanagermain": the program installs
    its own "micromanager" folder, and a file of that name would be in the way.

    If the program is already installed (and no version argument was given) it
    checks version.txt and offers an update if a newer version is published;
    otherwise (or if you decline) it hands off to micromanagermain.

    This program deliberately uses only CC builtins (fs, http, shell, term,
    colors, os) and requires none of the program's modules, because they do not
    exist yet on a fresh computer.

    Disclaimer: This program was primarily written by AI.
]]

------------------------------------------------------------
-- FILE LIST
------------------------------------------------------------

-- Release branches are named v<version> (e.g. v1.0). With no argument the
-- installer uses main; with a version argument it uses that branch.
local args = { ... }

local requestedVersion = args[1]

local BRANCH = (requestedVersion and requestedVersion ~= "monitor")
    and ("v" .. requestedVersion) or "main"

local BASE_URL = "https://raw.githubusercontent.com/AdeptusAutumn/CCMicroverseManagment/"
    .. BRANCH .. "/CCMicroverseManager/"

local FILES = {
    "micromanagermain.lua",
    "micromanager/config.lua",
    "micromanager/missions.lua",
    "micromanager/util.lua",
    "micromanager/peripheral.lua",
    "micromanager/bridge.lua",
    "micromanager/update.lua",
    "micromanager/transfer.lua",
    "micromanager/logic.lua",
    "micromanager/net.lua",
    "micromanager/disk.lua",
    "micromanager/gui/common.lua",
    "micromanager/gui/status.lua",
    "micromanager/gui/menu.lua",
    "CHANGELOG.md"
}

local REQUIRED = {
    "micromanagermain.lua",
    "micromanager/config.lua",
    "micromanager/missions.lua",
    "micromanager/util.lua",
    "micromanager/peripheral.lua",
    "micromanager/bridge.lua",
    "micromanager/update.lua",
    "micromanager/transfer.lua",
    "micromanager/logic.lua",
    "micromanager/net.lua",
    "micromanager/disk.lua",
    "micromanager/gui/common.lua",
    "micromanager/gui/status.lua",
    "micromanager/gui/menu.lua"
}

local INSTALLER_VERSION = "1.3.1"

local VERSION_FILE = "version.txt"

local MAIN = "micromanagermain"
local CHANGELOG = "CHANGELOG.md"
local CONFIG_FILE = "micromanager.cfg"

------------------------------------------------------------
-- HELPERS
------------------------------------------------------------

local function isInstalled()
    for _, path in ipairs(REQUIRED) do
        if not fs.exists(path) then
            return false, path
        end
    end

    return true
end

local function dirOf(path)
    return path:match("^(.*)/[^/]*$") or ""
end

local function ensureDir(path)
    if path == "" then
        return true
    end

    if fs.exists(path) then
        if fs.isDir(path) then
            return true
        end

        return false, "a file named '" .. path ..
            "' is in the way; delete or rename it, then run the installer again"
    end

    local parent = dirOf(path)

    if parent ~= "" then
        local ok, err = ensureDir(parent)

        if not ok then
            return false, err
        end
    end

    local ok, err = pcall(fs.makeDir, path)

    if not ok then
        return false, tostring(err)
    end

    return true
end

local function downloadAll()
    local failures = {}

    for _, path in ipairs(FILES) do
        local url = BASE_URL .. path
        local tmp = path .. ".tmp"

        if fs.exists(tmp) then
            fs.delete(tmp)
        end

        local ok, err

        if type(BASE_URL) ~= "string" or BASE_URL == ""
            or BASE_URL:find("XXXXXX", 1, true) then
            ok, err = false, "download base URL not configured"
        else
            local dirOk, dirErr = ensureDir(dirOf(path))

            if not dirOk then
                ok, err = false, dirErr
            else
                local response = http.get(url)

                if not response then
                    ok, err = false, "could not connect"
                else
                    local body = response.readAll()
                    response.close()

                    if not body or #body == 0 then
                        ok, err = false, "empty response"
                    else
                        local file = fs.open(tmp, "w")

                        if not file then
                            ok, err = false, "could not write " .. tmp
                        else
                            file.write(body)
                            file.close()
                            ok = true
                        end
                    end
                end
            end
        end

        if not ok then
            failures[#failures + 1] = { path = path, reason = err }
        end
    end

    if #failures > 0 then
        for _, path in ipairs(FILES) do
            local tmp = path .. ".tmp"
            if fs.exists(tmp) then
                fs.delete(tmp)
            end
        end

        return false, failures
    end

    for _, path in ipairs(FILES) do
        if fs.exists(path) then
            fs.delete(path)
        end
        fs.move(path .. ".tmp", path)
    end

    return true
end

local function handOff()
    shell.run("/" .. MAIN)
end

local function readInstalledVersion()
    if not fs.exists(CONFIG_FILE) then
        return nil
    end

    local file = fs.open(CONFIG_FILE, "r")

    if not file then
        return nil
    end

    local contents = file.readAll()
    file.close()

    local ok, data = pcall(textutils.unserialize, contents)

    if not ok or type(data) ~= "table" then
        return nil
    end

    local version = data.version

    if type(version) == "number" then
        return tostring(version)
    end

    if type(version) == "string" then
        return version
    end

    return nil
end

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
        if not piece:match("^%d+$") then
            return nil
        end

        parts[#parts + 1] = tonumber(piece)
    end

    if #parts == 0 then
        return nil
    end

    return parts
end

local function compareVersions(a, b)
    local left, right = parseVersion(a), parseVersion(b)

    if not left or not right then
        return nil
    end

    for i = 1, math.max(#left, #right) do
        local l = left[i] or 0
        local r = right[i] or 0

        if l < r then
            return -1
        elseif l > r then
            return 1
        end
    end

    return 0
end

-- Fetches the published version string from main (the latest release).
local function fetchLatestVersion()
    local mainUrl = "https://raw.githubusercontent.com/AdeptusAutumn/CCMicroverseManagment/main/CCMicroverseManager/" .. VERSION_FILE

    local ok, response = pcall(http.get, mainUrl)

    if not ok or not response then
        return nil
    end

    local body = response.readAll()
    response.close()

    if type(body) ~= "string" then
        return nil
    end

    body = body:gsub("%s+", "")

    if not parseVersion(body) then
        return nil
    end

    return body
end

local function askConfirm(question, default)
    local choice = default or 2
    local labels = { "Yes", "No" }

    while true do
        term.write(question .. "  ")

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
                return choice == 1
            elseif p1 == keys.q or p1 == keys.escape then
                return false
            end
        end

        local _, y = term.getCursorPos()
        term.setCursorPos(1, y)
        term.clearLine()
    end
end

local function findBlockedDir()
    local checked = {}

    for _, path in ipairs(FILES) do
        local dir = dirOf(path)

        while dir ~= "" and not checked[dir] do
            checked[dir] = true

            if fs.exists(dir) and not fs.isDir(dir) then
                return dir
            end

            local parent = dirOf(dir)

            if parent == dir then
                break
            end

            dir = parent
        end
    end

    return nil
end

------------------------------------------------------------
-- MAIN
------------------------------------------------------------

term.clear()
term.setCursorPos(1, 1)

local installed, missing = isInstalled()

-- A version argument always installs from that branch, never prompts.
if requestedVersion and requestedVersion ~= "monitor" then
    print("Microverse Manager - installing v" .. requestedVersion
        .. " (branch " .. BRANCH .. ")")
    print()

    if not http then
        print("HTTP API is disabled on this computer.")
        print("Enable it in ComputerCraft's server config,")
        print("then run this installer again.")
        print()
        print("Press any key to exit.")
        os.pullEvent("key")
        return
    end

    print("Downloading...")

    local ok, failures = downloadAll()

    if not ok then
        term.clear()
        term.setCursorPos(1, 1)
        print("INSTALL FAILED - nothing was changed.")
        print()
        print("Could not download:")
        for _, failure in ipairs(failures) do
            print("  " .. failure.path)
            print("    " .. tostring(failure.reason))
        end
        print()
        print("Check the branch exists and your internet access,")
        print("then run the installer again.")
        print()
        print("Press any key to exit.")
        os.pullEvent("key")
        return
    end

    term.clear()
    term.setCursorPos(1, 1)
    print("Installed v" .. requestedVersion .. ".")
    print()
    print("Starting...")
    sleep(0.5)

    handOff()
    return
end

if installed then
    if not fs.exists(CHANGELOG) then
        print("Note: " .. CHANGELOG .. " is missing.")
        print()
    end

    local current = readInstalledVersion()
    local latest = nil
    local updatable = false

    if http then
        latest = fetchLatestVersion()

        if latest and current then
            updatable = compareVersions(latest, current) == 1
        end
    end

    if updatable then
        print("Microverse Manager")
        print()
        print("Installed: v" .. current)
        print("Available: v" .. latest)
        print()

        if not askConfirm("Update now?", 1) then
            print()
            print("Skipping update.")
            print()
            sleep(0.7)
            handOff()
            return
        end

        print()
        print("Downloading...")

        local ok, failures = downloadAll()

        if not ok then
            term.clear()
            term.setCursorPos(1, 1)
            print("UPDATE FAILED - nothing was changed.")
            print()
            print("Could not download:")
            for _, failure in ipairs(failures) do
                print("  " .. failure.path)
                print("    " .. tostring(failure.reason))
            end
            print()
            print("Press any key to exit.")
            os.pullEvent("key")
            return
        end

        term.clear()
        term.setCursorPos(1, 1)
        print("Updated to v" .. latest .. ".")
        print()
        print("Starting...")
        sleep(0.5)

        handOff()
        return
    end

    handOff()
    return
end

print("Microverse Manager v" .. INSTALLER_VERSION .. " - installer")
print()

local blocked = findBlockedDir()

if blocked then
    print("Cannot install: a file is using a name")
    print("this program needs for a folder.")
    print()
    print("  " .. blocked)
    print()
    print("Rename or delete that file, then run this")
    print("installer again.")
    print()
    print("Press any key to exit.")
    os.pullEvent("key")
    return
end

if not http then
    print("HTTP API is disabled on this computer.")
    print("Enable it in ComputerCraft's server config,")
    print("then run this installer again.")
    print()
    print("Press any key to exit.")
    os.pullEvent("key")
    return
end

print("The program is not installed yet")
print("(missing " .. tostring(missing) .. ").")
print()

if not askConfirm("Download " .. #FILES .. " files?", 2) then
    term.clear()
    term.setCursorPos(1, 1)
    print("Cancelled. Nothing was installed.")
    return
end

print()
print("Downloading...")

local ok, failures = downloadAll()

if not ok then
    term.clear()
    term.setCursorPos(1, 1)
    print("INSTALL FAILED - nothing was installed.")
    print()
    print("Could not download:")
    for _, failure in ipairs(failures) do
        print("  " .. failure.path)
        print("    " .. tostring(failure.reason))
    end
    print()
    print("Press the installer again once your internet")
    print("is reachable.")
    print()
    print("Press any key to exit.")
    os.pullEvent("key")
    return
end

term.clear()
term.setCursorPos(1, 1)
print("Installed " .. #FILES .. " files.")
print()
print("Starting...")
sleep(0.5)

handOff()
