--!nonstrict
-- Jobs: side jobs for offline single-player GTA VI 1.0.2.1, built on VISE.
-- Entry script. Jobs live in lib/jobs/; add new ones in lib/jobs/registry.luau.

local Env = require("jobs/env")
local Manager = require("jobs/manager")
local Registry = require("jobs/registry")

local manager = Manager.new(Registry)

-- Other scripts (menus, tests) can drive jobs through these events. They only
-- queue the request: natives may be called from on_tick alone.
local requests = {}
vise.events.on("jobs:start", function(payload)
    table.insert(requests, { kind = "start", payload = payload })
end)
vise.events.on("jobs:cancel", function()
    table.insert(requests, { kind = "cancel" })
end)

vise.on_tick(function(dt)
    if not vise.native.available() then
        return
    end
    for _, request in requests do
        if request.kind == "cancel" then
            manager:cancel("cancelled")
        elseif type(request.payload) == "table" then
            manager:start(request.payload.job, request.payload)
        end
    end
    table.clear(requests)
    manager:tick(dt)
end)

vise.ui.on_hud(function()
    local lines = manager:hud()
    if Env.toast_text ~= nil then
        table.insert(lines, Env.toast_text)
    end
    if #lines == 0 then
        return
    end
    local x, y, w = 24, 140, 400
    vise.ui.draw_rect(x, y, w, 12 + #lines * 20, 0.06, 0.07, 0.11, 0.84, 8.0)
    for i, line in lines do
        vise.ui.draw_text(x + 12, y + 6 + (i - 1) * 20, line, 0.95, 0.96, 1.0, 1.0)
    end
end)

vise.log("jobs: loaded")
