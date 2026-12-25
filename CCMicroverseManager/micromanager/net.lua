--[[
    Microverse Manager v1.0
    Module: micromanager.net

    Wireless rednet link to the Master: status polls, start/stop requests.
    The Master throttles starts to one per second; this module only answers.

    Target: Lua 5.1 (CC:Tweaked 1.20.1)
]]

local logic = require("micromanager.logic")

local function openRednet()
    local ok = pcall(rednet.open, "wireless")

    if not ok then
        return false
    end

    return rednet.isOpen()
end

local function buildStatus(missionsData)
    local status = logic.getStatus()

    local missions = {}

    for _, mission in ipairs(missionsData.missions or {}) do
        missions[#missions + 1] = {
            name = mission.name,
            miner = mission.miner,
            requiredMicroverse = mission.requiredMicroverse,
            durationSeconds = mission.durationSeconds,
        }
    end

    return {
        type = "status",
        state = status.state,
        mission = status.mission,
        startedAt = status.startedAt,
        durationSeconds = status.durationSeconds,
        progress = status.progress,
        maxProgress = status.maxProgress,
        isActive = status.isActive,
        workingEnabled = status.workingEnabled,
        lastResult = status.lastResult,
        lastMission = status.lastMission,
        lastMessage = status.lastMessage,
        runsCompleted = status.runsCompleted,
        runsRequested = status.runsRequested,
        missions = missions,
    }
end

-- Handles one rednet_message. `ctx` supplies the running check and launch
-- callback (the main loop owns the mission coroutine).
-- Returns a reply table to send back, or nil.
local function handleMessage(msg, from, ctx)
    if type(msg) ~= "table" then
        return nil
    end

    if msg.type == "poll" then
        return buildStatus(ctx.missionsData)
    end

    if msg.type == "start" then
        if ctx.isRunning() then
            return { type = "reply", result = "busy" }
        end

        local mission = logic.findMission(ctx.missionsData, msg.mission)

        if not mission then
            return { type = "reply", result = "unknown_mission" }
        end

        local result = ctx.launch(mission, 1)

        return { type = "reply", result = result }
    end

    if msg.type == "stop" then
        if ctx.isRunning() then
            logic.setStopRequested(true)
            return { type = "reply", result = "stopping" }
        end

        return { type = "reply", result = "idle" }
    end

    return nil
end

local function sendReply(from, reply)
    if from and reply then
        pcall(rednet.send, reply, from)
    end
end

return {
    openRednet = openRednet,
    buildStatus = buildStatus,
    handleMessage = handleMessage,
    sendReply = sendReply
}
