--!nonstrict
-- Trucking: take a prompt at a hub, choose cargo and route, haul it for pay.

local Env = require("jobs/env")
local Config = require("jobs/config")
local Data = require("jobs/trucking_data")
local Spawn = require("jobs/vehicle_spawn")
local MissionFlow = require("mission_flow")
local ListMenu = require("list_menu_helpers")
local Prompt = require("prompt_helpers")
local WorldNav = require("world_nav")

local PROMPT_RANGE_M = 60
local MENU_RANGE_M = 12
local ARRIVE_M = 20
local TRAILER_RANGE_M = 30
local UNLOAD_S = 3
local BOARD_TIMEOUT_MS = 180000
local AWAY_TIMEOUT_S = 180

local Trucking = { id = "trucking", title = "Trucking", first_state = "spawn_truck" }

local hud_lines = {}
local hub_blips = {}
local prompt_id, prompt_hub = nil, nil
local menu = nil -- { hub, stage = "cargo" | "route", cargo, choices }

local function by_id(list, id)
    for _, item in list do
        if item.id == id then
            return item
        end
    end
    return nil
end

local function by_name(list, name)
    for _, item in list do
        if item.name == name then
            return item
        end
    end
    return nil
end

local function routes_from(hub)
    local routes = {}
    for _, destination in Data.DESTINATIONS do
        if destination.name ~= hub.name then
            table.insert(routes, destination)
        end
    end
    return routes
end

local function truck_hashes(cargo)
    local hashes = {}
    for _, name in cargo.accepts do
        table.insert(hashes, Data.TRUCKS[name])
    end
    return hashes
end

local function close_menu()
    ListMenu.close()
    menu = nil
end

local function open_cargo_menu(hub)
    local rows, choices = {}, {}
    for _, id in hub.cargo do
        local cargo = by_id(Data.CARGO, id)
        table.insert(rows, cargo.title)
        table.insert(choices, cargo)
    end
    local ok, why = ListMenu.open(rows)
    if ok then
        menu = { hub = hub, stage = "cargo", choices = choices }
    else
        Env.toast("Menu unavailable: " .. tostring(why))
    end
end

local function open_route_menu(hub, cargo)
    local rows, choices = {}, routes_from(hub)
    for _, destination in choices do
        table.insert(rows, string.format("%s - $%d", destination.name, Data.pay(cargo, hub, destination)))
    end
    local ok, why = ListMenu.open(rows)
    if ok then
        menu = { hub = hub, stage = "route", cargo = cargo, choices = choices }
    else
        menu = nil
        Env.toast("Menu unavailable: " .. tostring(why))
    end
end

local function saved_spawn(hub)
    local v = vise.storage.get("spawn_" .. hub.id)
    if type(v) == "table" and type(v.x) == "number" then
        return v
    end
    return nil
end

local function update_hub_blips()
    for _, hub in Data.HUBS do
        if hub_blips[hub.id] == nil then
            hub_blips[hub.id] = Env.blips:add_coord_blip(hub.x, hub.y, hub.z, { color = WorldNav.COLORS.WHITE })
        end
    end
end

local function drop_prompt()
    if prompt_id ~= nil then
        Prompt.remove(prompt_id)
        prompt_id, prompt_hub = nil, nil
    end
end

function Trucking.leave_idle()
    close_menu()
    drop_prompt()
end

function Trucking.idle(start)
    update_hub_blips()
    local ped = Env.player()
    if ped == nil then
        return
    end
    local px, py, pz = Env.coords(ped)
    if px == nil then
        return
    end

    local near, near_d = nil, PROMPT_RANGE_M
    for _, hub in Data.HUBS do
        local d = Env.dist(px, py, hub.x, hub.y)
        if d < near_d then
            near, near_d = hub, d
        end
    end

    if near == nil then
        close_menu()
        drop_prompt()
        ListMenu.update()
        return
    end

    if vise.input.just_pressed(Config.SET_SPAWN_KEY) then
        vise.storage.set("spawn_" .. near.id, { x = px, y = py, z = pz, heading = Env.heading(ped) })
        Env.toast("Trucks at " .. near.name .. " will now spawn here")
    end

    local event, row = ListMenu.update()
    if menu ~= nil then
        if near_d > MENU_RANGE_M then
            close_menu()
        elseif event == "back" then
            menu = nil
        elseif event == "picked" then
            local choice = menu.choices[row]
            if menu.stage == "cargo" then
                open_route_menu(menu.hub, choice)
            else
                local params = { hub = menu.hub.id, cargo = menu.cargo.id, destination = choice.name }
                menu = nil
                start(params)
            end
        end
        return
    end

    if prompt_hub ~= near then
        drop_prompt()
        local id = Prompt.at(near.x, near.y, near.z, "TRUCKING JOBS")
        if id ~= nil then
            prompt_id, prompt_hub = id, near
        end
    end
    if prompt_id ~= nil and Prompt.pressed(prompt_id) and near_d <= MENU_RANGE_M then
        open_cargo_menu(near)
    end
end

function Trucking.idle_hud()
    return nil
end

function Trucking.hud()
    return hud_lines
end

-- params: { hub = id, cargo = id, destination = name }
function Trucking.prepare(params)
    local hub = by_id(Data.HUBS, params.hub)
    local cargo = by_id(Data.CARGO, params.cargo)
    local destination = by_name(Data.DESTINATIONS, params.destination)
    if hub == nil or cargo == nil or destination == nil or destination.name == hub.name then
        return nil, "Unknown trucking route"
    end
    return { hub = hub, cargo = cargo, destination = destination, pay = Data.pay(cargo, hub, destination) }
end

-- Where to put the truck: the saved spot, else 18 m ahead of the player, which
-- leaves room for a trailer behind it.
local function spawn_point(hub)
    local saved = saved_spawn(hub)
    if saved ~= nil then
        return saved.x, saved.y, saved.z + 0.5, saved.heading or 0.0
    end
    local ped = Env.player()
    local px, py, pz = Env.coords(ped)
    local heading = Env.heading(ped)
    local x, y = WorldNav.offset_from_heading(px, py, pz, heading, 18, 0, 0)
    return x, y, pz + 0.5, heading
end

local function set_route(ctx, x, y, z)
    if ctx.data.blip ~= nil then
        Env.blips:remove_blip(ctx.data.blip)
        Env.blips:stop_gps_route(Config.GPS_SLOT)
    end
    ctx.data.blip = Env.blips:add_coord_blip(x, y, z, {
        color = WorldNav.COLORS.YELLOW,
        gps_slot = Config.GPS_SLOT,
    })
end

function Trucking.build(callbacks)
    local flow = MissionFlow.new("trucking", callbacks)

    flow:state("spawn_truck", {
        on_enter = function(ctx)
            ctx:guard_player_death(true, "You didn't make it")
            ctx:track_cleanup(function()
                hud_lines = {}
                if ctx.data.blip ~= nil then
                    Env.blips:remove_blip(ctx.data.blip)
                    Env.blips:stop_gps_route(Config.GPS_SLOT)
                end
                if ctx.data.trailer ~= nil then
                    Env.delete_own_vehicle(ctx.data.trailer)
                end
                if ctx.data.spawned_truck ~= nil then
                    Env.release(ctx.data.spawned_truck)
                end
            end)

            local cargo = ctx.data.cargo
            local driving = Env.driven_vehicle()
            if driving ~= nil and Env.model_in(driving, truck_hashes(cargo)) then
                ctx.data.truck = driving
                ctx:transition("spawn_trailer")
                return
            end
            local x, y, z, heading = spawn_point(ctx.data.hub)
            ctx.data.spot = { x = x, y = y, z = z, heading = heading }
            ctx.data.spawn = Spawn.new(Data.TRUCKS[cargo.truck], x, y, z, heading)
            hud_lines = { "Bringing your truck round..." }
        end,
        on_tick = function(ctx, dt_ms)
            local state, result = ctx.data.spawn:tick(dt_ms / 1000)
            if state == "failed" then
                ctx:fail(result)
            elseif state == "done" then
                ctx.data.truck = result
                ctx.data.spawned_truck = result
                ctx:transition("spawn_trailer")
            end
        end,
    })

    flow:state("spawn_trailer", {
        on_enter = function(ctx)
            local cargo = ctx.data.cargo
            if cargo.trailer == nil then
                ctx:transition("board")
                return
            end
            local tx, ty, tz = Env.coords(ctx.data.truck)
            local heading = Env.heading(ctx.data.truck)
            local x, y = WorldNav.offset_from_heading(tx, ty, tz, heading, -11, 0, 0)
            ctx.data.spawn = Spawn.new(cargo.trailer, x, y, tz + 0.5, heading)
            hud_lines = { "Loading the trailer..." }
        end,
        on_tick = function(ctx, dt_ms)
            local state, result = ctx.data.spawn:tick(dt_ms / 1000)
            if state == "failed" then
                ctx:fail(result)
            elseif state == "done" then
                ctx.data.trailer = result
                -- Third argument (a radius in GTA V) is inferred on this build.
                -- If it does not couple, reverse onto the trailer yourself.
                Env.run("VEHICLE::ATTACH_VEHICLE_TO_TRAILER", "h,h,f32->", ctx.data.truck, result, 10.0)
                ctx:transition("board")
            end
        end,
    })

    flow:state("board", {
        on_enter = function(ctx)
            ctx:timeout(BOARD_TIMEOUT_MS, "You never got in the truck")
            hud_lines = { "Get in the truck" }
        end,
        on_tick = function(ctx)
            if Env.driven_vehicle() == ctx.data.truck then
                ctx.data.health = Env.body_health(ctx.data.truck)
                ctx:transition("haul")
            end
        end,
    })

    flow:state("haul", {
        on_enter = function(ctx)
            local d = ctx.data.destination
            set_route(ctx, d.x, d.y, d.z)
            ctx.data.away = 0
            ctx.data.stopped = 0
        end,
        on_tick = function(ctx, dt_ms)
            local data, dt = ctx.data, dt_ms / 1000
            local truck, d = data.truck, data.destination
            if not Env.exists(truck) or Env.dead(truck) then
                ctx:fail("The truck was destroyed")
                return
            end
            if Env.driven_vehicle() ~= truck then
                data.away += dt
                hud_lines = { string.format("Get back in the truck (%ds)", math.ceil(AWAY_TIMEOUT_S - data.away)) }
                if data.away > AWAY_TIMEOUT_S then
                    ctx:fail("You abandoned the load")
                end
                return
            end
            data.away = 0

            local x, y = Env.coords(truck)
            if x == nil then
                return
            end
            local dist = Env.dist(x, y, d.x, d.y)
            hud_lines = {
                string.format("%s to %s", data.cargo.title, d.name),
                string.format("%.1f km  |  $%d", dist / 1000, data.pay),
            }
            if dist > ARRIVE_M then
                data.stopped = 0
                return
            end
            if data.trailer ~= nil then
                local tx, ty = Env.coords(data.trailer)
                if tx == nil or Env.dist(tx, ty, d.x, d.y) > TRAILER_RANGE_M then
                    hud_lines = { "Bring the trailer to the drop-off" }
                    data.stopped = 0
                    return
                end
            end
            if Env.speed(truck) > 0.8 then
                hud_lines = { "Stop to unload" }
                data.stopped = 0
                return
            end
            data.stopped += dt
            hud_lines = { "Unloading..." }
            if data.stopped >= UNLOAD_S then
                local amount = data.pay
                local health = Env.body_health(truck)
                if health ~= nil and data.health ~= nil and data.health > 0 then
                    local lost = math.clamp(1 - health / data.health, 0, 1)
                    amount -= math.floor(amount * Data.MAX_DAMAGE_DEDUCTION * lost)
                end
                Env.pay(amount, "trucking")
                Env.toast(string.format("Delivered to %s: +$%d", d.name, amount), 6)
                ctx:complete({ pay = amount })
            end
        end,
    })

    return flow
end

return Trucking
