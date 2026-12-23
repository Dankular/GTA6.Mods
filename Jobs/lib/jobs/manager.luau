--!nonstrict
-- Runs the registered jobs: idle hooks while nothing is active, one
-- mission_flow while a job is.

local Env = require("jobs/env")
local Config = require("jobs/config")

local Manager = {}
Manager.__index = Manager

function Manager.new(jobs)
    local self = setmetatable({ jobs = jobs, by_id = {}, active = nil, flow = nil }, Manager)
    for _, job in jobs do
        assert(self.by_id[job.id] == nil, "jobs: duplicate job id " .. job.id)
        self.by_id[job.id] = job
    end
    return self
end

function Manager:start(id, params)
    local job = self.by_id[id]
    if job == nil then
        vise.log("jobs: unknown job " .. tostring(id))
        return false
    end
    if self.active ~= nil then
        Env.toast("Finish or cancel your current job first")
        return false
    end
    local data, why = job.prepare(params or {})
    if data == nil then
        Env.toast(why or "Can't start that job")
        return false
    end
    for _, other in self.jobs do
        if other.leave_idle ~= nil then
            other.leave_idle()
        end
    end

    local function finish(outcome, detail)
        self.active = nil
        vise.events.emit("jobs:ended", { job = id, outcome = outcome, detail = detail })
    end
    local flow = job.build({
        on_complete = function(summary)
            finish("completed", summary)
        end,
        on_fail = function(reason)
            Env.toast(job.title .. " failed: " .. reason, 6)
            finish("failed", reason)
        end,
        on_abort = function(reason)
            Env.toast(job.title .. " ended: " .. reason)
            finish("aborted", reason)
        end,
    })
    self.active = job
    self.flow = flow
    vise.log("jobs: starting " .. id)
    flow:start(job.first_state, data)
    return true
end

function Manager:cancel(reason)
    if self.active ~= nil then
        self.flow:abort(reason)
    end
end

function Manager:tick(dt)
    Env.tick(dt)
    if self.active == nil then
        for _, job in self.jobs do
            if job.idle ~= nil then
                job.idle(function(params)
                    return self:start(job.id, params)
                end)
            end
            if self.active ~= nil then
                break
            end
        end
    elseif vise.input.just_pressed(Config.CANCEL_KEY) then
        self:cancel("cancelled")
    end
    -- Ticked even when idle: the flow retries blip removals.
    if self.flow ~= nil then
        self.flow:tick(dt)
    end
end

-- Called from the HUD callback: cached values only, no natives.
function Manager:hud()
    local lines = {}
    if self.active ~= nil then
        table.insert(lines, string.upper(self.active.title))
        for _, line in self.active.hud() do
            table.insert(lines, line)
        end
        table.insert(lines, string.format("[%s] cancel", Config.CANCEL_KEY))
    else
        for _, job in self.jobs do
            if job.idle_hud ~= nil then
                local line = job.idle_hud()
                if line ~= nil then
                    table.insert(lines, line)
                end
            end
        end
    end
    return lines
end

return Manager
