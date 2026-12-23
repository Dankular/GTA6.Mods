--!nonstrict
-- Taxi: in a cab, start a shift. Pedestrians nearby hail you, get in, and pay
-- when you drop them off.

local Env = require("jobs/env")
local Config = require("jobs/config")
local Data = require("jobs/taxi_data")
local MissionFlow = require("mission_flow")
local WorldNav = require("world_nav")

local SEARCH_DELAY_S = 4
local PROBE_EVERY_S = 0.5
local PROBE_MIN_M, PROBE_MAX_M, PROBE_RADIUS_M = 25, 80, 20
local PICKUP_M = 9
local PICKUP_TIMEOUT_S = 120
local BOARD_WARP_S = 12
local ARRIVE_M = 30
local EXIT_WAIT_S = 8
local LEFT_CAB_S = 30
local REAR_SEATS = { 1, 2, 0 } -- rear first, then front passenger

local Taxi = { id = "taxi", title = "Taxi", first_state = "search" }

local hud_lines = {}
local in_cab = false

local function cab_being_driven()
    local vehicle = Env.driven_vehicle()
    if vehicle ~= nil and Env.model_in(vehicle, Data.CABS) then
        return vehicle
    end
    return nil
end

function Taxi.idle(start)
    in_cab = cab_being_driven() ~= nil
    if in_cab and vise.input.just_pressed(Data.TOGGLE_KEY) then
        start({})
    end
end

function Taxi.idle_hud()
    return if in_cab then string.format("[%s] start taxi shift", Data.TOGGLE_KEY) else nil
end

function Taxi.hud()
    return hud_lines
end

function Taxi.prepare()
    local cab = cab_being_driven()
    if cab == nil then
        return nil, "Get in the driver's seat of a cab first"
    end
    return { cab = cab, fares = 0, earned = 0, used = {} }
end

local function clear_route(data)
    if data.blip ~= nil then
        Env.blips:remove_blip(data.blip)
        data.blip = nil
    end
    Env.blips:stop_gps_route(Config.GPS_SLOT)
end

-- Lets the passenger go back to being a pedestrian.
local function release_passenger(data)
    clear_route(data)
    local ped = data.passenger
    data.passenger = nil
    if ped == nil or not Env.exists(ped) or Env.dead(ped) then
        return
    end
    local cab = data.cab
    if Env.exists(cab) and Env.get("PED::IS_PED_IN_VEHICLE", "h,h,b,b,b->b", ped, cab, false, false, false) == true then
        Env.run("TASK::CLEAR_PED_TASKS_IMMEDIATELY", "h,b,b->", ped, false, false)
    end
    Env.run("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", ped, false)
    Env.run("TASK::TASK_WANDER_STANDARD", "h,f32,i32->", ped, 10.0, 0)
    Env.release(ped)
end

-- The closest pedestrian to a point, if usable as a fare.
local function pedestrian_near(data, x, y, z)
    local out = buffer.create(16)
    local found = Env.get("PED::GET_CLOSEST_PED", "v3,f32,b,b,buf,b,b,b,b->b",
        x, y, z, PROBE_RADIUS_M, true, true, out, false, false, false, false)
    if found ~= true then
        return nil
    end
    local ped = buffer.readstring(out, 0, 16)
    if not Env.valid(ped) or ped == Env.player() or data.used[ped] then
        return nil
    end
    if Env.dead(ped) or Env.in_vehicle(ped) then
        return nil
    end
    return ped
end

local function pick_destination(x, y)
    local fits = {}
    for _, d in Data.DESTINATIONS do
        local dist = Env.dist(x, y, d.x, d.y)
        if dist >= Data.MIN_FARE_M and dist <= Data.MAX_FARE_M then
            table.insert(fits, { place = d, dist = dist })
        end
    end
    if #fits == 0 then
        -- Out in the country: take the closest place that is far enough.
        for _, d in Data.DESTINATIONS do
            local dist = Env.dist(x, y, d.x, d.y)
            if dist >= Data.MIN_FARE_M and (fits[1] == nil or dist < fits[1].dist) then
                fits[1] = { place = d, dist = dist }
            end
        end
    end
    local choice = fits[math.random(1, #fits)]
    return choice.place, choice.dist
end

-- Shared by every state: ends the shift or pauses the state when the player is
-- not driving the cab. Returns false while the state should not run.
local function driving_cab(ctx, dt)
    local data = ctx.data
    if not Env.exists(data.cab) or Env.dead(data.cab) then
        ctx:fail("The cab was destroyed")
        return false
    end
    if Env.driven_vehicle() == data.cab then
        data.away = 0
        return true
    end
    data.away = (data.away or 0) + dt
    hud_lines = { string.format("Get back in the cab (%ds)", math.ceil(LEFT_CAB_S - data.away)) }
    if data.away > LEFT_CAB_S then
        ctx:abort(string.format("shift over, %d fares, $%d", data.fares, data.earned))
    end
    return false
end

-- The fare is gone or given up: drop it and look for another.
local function lose_fare(ctx, why)
    Env.toast(why)
    release_passenger(ctx.data)
    ctx:transition("search")
end

local function passenger_ok(ctx)
    local ped = ctx.data.passenger
    if Env.exists(ped) and not Env.dead(ped) then
        return true
    end
    lose_fare(ctx, "Your fare is gone")
    return false
end

function Taxi.build(callbacks)
    local flow = MissionFlow.new("taxi", callbacks)

    flow:state("search", {
        on_enter = function(ctx)
            if not ctx.data.guarded then
                ctx.data.guarded = true
                ctx:guard_player_death(true, "You didn't make it")
                ctx:track_cleanup(function()
                    release_passenger(ctx.data)
                    hud_lines = {}
                end)
            end
            ctx.data.next_probe = SEARCH_DELAY_S
        end,
        on_tick = function(ctx, dt_ms)
            local data, dt = ctx.data, dt_ms / 1000
            if not driving_cab(ctx, dt) then
                return
            end
            hud_lines = { "Waiting for a fare...", string.format("%d fares  |  $%d", data.fares, data.earned) }
            data.next_probe -= dt
            if data.next_probe > 0 then
                return
            end
            data.next_probe = PROBE_EVERY_S
            local x, y, z = Env.coords(data.cab)
            if x == nil then
                return
            end
            local angle = math.random() * math.pi * 2
            local reach = math.random(PROBE_MIN_M, PROBE_MAX_M)
            local ped = pedestrian_near(data, x + math.cos(angle) * reach, y + math.sin(angle) * reach, z)
            if ped == nil then
                return
            end
            data.used[ped] = true
            data.passenger = ped
            ctx:transition("pickup")
        end,
    })

    flow:state("pickup", {
        on_enter = function(ctx)
            local ped = ctx.data.passenger
            Env.run("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", ped, true, true)
            Env.run("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", ped, true)
            Env.run("TASK::TASK_STAND_STILL", "h,i32->", ped, -1)
            ctx.data.blip = Env.blips:add_entity_blip(ped, { color = WorldNav.COLORS.YELLOW })
            Env.toast("Someone is hailing you")
        end,
        on_tick = function(ctx, dt_ms)
            if not driving_cab(ctx, dt_ms / 1000) or not passenger_ok(ctx) then
                return
            end
            local cx, cy = Env.coords(ctx.data.cab)
            local px, py = Env.coords(ctx.data.passenger)
            if cx == nil or px == nil then
                return
            end
            local dist = Env.dist(cx, cy, px, py)
            hud_lines = { string.format("Pick up your fare: %.0f m", dist) }
            if dist <= PICKUP_M and Env.speed(ctx.data.cab) < 1.0 then
                ctx:transition("boarding")
            elseif ctx:elapsed_ms() > PICKUP_TIMEOUT_S * 1000 then
                lose_fare(ctx, "The fare stopped waiting")
            end
        end,
    })

    flow:state("boarding", {
        on_enter = function(ctx)
            local data = ctx.data
            data.seat = nil
            for _, seat in REAR_SEATS do
                if Env.seat_ped(data.cab, seat) == nil then
                    data.seat = seat
                    break
                end
            end
            if data.seat == nil then
                lose_fare(ctx, "No free seat in the cab")
                return
            end
            data.warped = false
            clear_route(data)
            -- (ped, vehicle, timeout ms, seat, move speed, flags)
            Env.run("TASK::TASK_ENTER_VEHICLE", "h,h,i32,i32,f32,i32->",
                data.passenger, data.cab, BOARD_WARP_S * 1000, data.seat, 1.0, 0)
            hud_lines = { "Your fare is getting in..." }
        end,
        on_tick = function(ctx, dt_ms)
            local data = ctx.data
            if not driving_cab(ctx, dt_ms / 1000) or not passenger_ok(ctx) then
                return
            end
            if Env.seat_ped(data.cab, data.seat) == data.passenger then
                ctx:transition("ride")
            elseif not data.warped and ctx:elapsed_ms() > BOARD_WARP_S * 1000 then
                data.warped = true
                Env.run("PED::SET_PED_INTO_VEHICLE", "h,h,i32->", data.passenger, data.cab, data.seat)
            elseif ctx:elapsed_ms() > (BOARD_WARP_S + 5) * 1000 then
                lose_fare(ctx, "The fare couldn't get in")
            end
        end,
    })

    flow:state("ride", {
        on_enter = function(ctx)
            local data = ctx.data
            local x, y = Env.coords(data.cab)
            local place, dist = pick_destination(x, y)
            data.destination, data.dist = place, dist
            data.ride_started = ctx:total_elapsed_ms()
            data.fare = math.floor(Data.FARE_BASE + Data.FARE_PER_KM * dist / 1000)
            data.health = Env.body_health(data.cab)
            data.blip = Env.blips:add_coord_blip(place.x, place.y, place.z, {
                color = WorldNav.COLORS.YELLOW,
                gps_slot = Config.GPS_SLOT,
            })
            Env.toast("\"" .. place.name .. ", please.\"")
        end,
        on_tick = function(ctx, dt_ms)
            local data = ctx.data
            if not driving_cab(ctx, dt_ms / 1000) or not passenger_ok(ctx) then
                return
            end
            if Env.seat_ped(data.cab, data.seat) ~= data.passenger then
                lose_fare(ctx, "Your fare bailed without paying")
                return
            end
            local x, y = Env.coords(data.cab)
            if x == nil then
                return
            end
            local dist = Env.dist(x, y, data.destination.x, data.destination.y)
            hud_lines = {
                data.destination.name,
                string.format("%.1f km  |  fare $%d", dist / 1000, data.fare),
            }
            if dist <= ARRIVE_M and Env.speed(data.cab) < 1.0 then
                ctx:transition("dropoff")
            end
        end,
    })

    flow:state("dropoff", {
        on_enter = function(ctx)
            local data = ctx.data
            local quick = data.dist / Data.TIP_SPEED_MPS
            local took = (ctx:total_elapsed_ms() - data.ride_started) / 1000
            local tip = data.fare * Data.MAX_TIP_SHARE * math.clamp(1 - (took - quick) / quick, 0, 1)
            local health = Env.body_health(data.cab)
            if health ~= nil and data.health ~= nil and health < data.health then
                tip = 0
            end
            local amount = data.fare + math.floor(tip)
            data.fares += 1
            data.earned += amount
            Env.pay(amount, "taxi")
            Env.toast(string.format("Fare paid: $%d (tip $%d)", amount, math.floor(tip)))
            Env.run("TASK::TASK_LEAVE_ANY_VEHICLE", "h,i32,i32->", data.passenger, 0, 0)
            hud_lines = { "Dropping off..." }
        end,
        on_tick = function(ctx)
            local data = ctx.data
            if not Env.exists(data.passenger) or not Env.in_vehicle(data.passenger)
                or ctx:elapsed_ms() > EXIT_WAIT_S * 1000
            then
                release_passenger(data)
                ctx:transition("search")
            end
        end,
    })

    return flow
end

return Taxi
