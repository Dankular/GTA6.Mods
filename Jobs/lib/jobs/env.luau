--!nonstrict
-- What every job needs from the game: guarded natives, the player, vehicles,
-- blips, on-screen messages and pay.

local WorldNav = require("world_nav")
local Config = require("jobs/config")

local Env = {}

Env.blips = WorldNav.BlipTracker.new()
Env.toast_text = nil

local toast_left = 0.0
local pay_retry = 0.0

-- Returns the native's first result, or nil if the call raised.
function Env.get(name, signature, ...)
    local ok, result = pcall(vise.native.call, name, signature, ...)
    if not ok then
        return nil
    end
    return result
end

-- For natives with no result. Logs a failure.
function Env.run(name, signature, ...)
    local ok, err = pcall(vise.native.call, name, signature, ...)
    if not ok then
        vise.log("jobs: " .. name .. " failed: " .. tostring(err))
    end
    return ok
end

function Env.valid(handle)
    return type(handle) == "string" and vise.native.handle_valid(handle)
end

function Env.exists(entity)
    return Env.valid(entity) and Env.get("ENTITY::DOES_ENTITY_EXIST", "h->b", entity) == true
end

function Env.dead(entity)
    return Env.get("ENTITY::IS_ENTITY_DEAD", "h->b", entity) == true
end

function Env.player()
    local ped = Env.get("PLAYER::PLAYER_PED_ID", "->h")
    return if Env.valid(ped) then ped else nil
end

function Env.coords(entity)
    local ok, x, y, z = pcall(vise.native.call, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", entity, true)
    if ok and type(x) == "number" then
        return x, y, z
    end
    return nil
end

-- Radians: 0 faces +y.
function Env.heading(entity)
    return Env.get("ENTITY::GET_ENTITY_HEADING", "h->f32", entity) or 0.0
end

function Env.speed(entity)
    return Env.get("ENTITY::GET_ENTITY_SPEED", "h->f32", entity) or 0.0
end

function Env.body_health(vehicle)
    return Env.get("VEHICLE::GET_VEHICLE_BODY_HEALTH", "h->f32", vehicle)
end

function Env.in_vehicle(ped)
    return Env.get("PED::IS_PED_IN_ANY_VEHICLE", "h,b->b", ped, false) == true
end

-- -1 is the driver.
function Env.seat_ped(vehicle, seat)
    local ped = Env.get("VEHICLE::GET_PED_IN_VEHICLE_SEAT", "h,i32->h", vehicle, seat)
    return if Env.valid(ped) then ped else nil
end

-- The vehicle the player is driving, or nil.
function Env.driven_vehicle()
    local ped = Env.player()
    if ped == nil then
        return nil
    end
    local vehicle = Env.get("PED::GET_VEHICLE_PED_IS_USING", "h,b->h", ped, false)
    if not Env.valid(vehicle) or Env.seat_ped(vehicle, -1) ~= ped then
        return nil
    end
    return vehicle
end

-- True when the vehicle's model is one of the 64-bit hashes in `set`.
function Env.model_in(vehicle, set)
    for _, hash in set do
        if Env.get("VEHICLE::IS_VEHICLE_MODEL", "h,u64->b", vehicle, hash) == true then
            return true
        end
    end
    return false
end

function Env.dist(ax, ay, bx, by)
    return WorldNav.dist2d(ax, ay, bx, by)
end

local function handle_buffer(handle)
    local b = buffer.create(16)
    buffer.writestring(b, 0, handle, 16)
    return b
end

-- Hands an entity back to the game.
function Env.release(entity)
    if Env.exists(entity) then
        Env.run("ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED", "buf->", handle_buffer(entity))
    end
end

-- Only for vehicles this mod made: VISE's notes say DELETE_VEHICLE crashes the
-- game on world vehicles.
function Env.delete_own_vehicle(vehicle)
    if Env.exists(vehicle) then
        Env.run("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", vehicle, true, true)
        Env.run("VEHICLE::DELETE_VEHICLE", "buf->", handle_buffer(vehicle))
    end
end

function Env.toast(text, seconds)
    Env.toast_text = text
    toast_left = seconds or 4
    vise.log("jobs: " .. text)
end

local function pending_pay()
    local v = vise.storage.get("pending_pay")
    return if type(v) == "number" then v else 0
end

local function flush_pay()
    local amount = pending_pay()
    if amount <= 0 then
        return
    end
    local balance = Env.get("VISE::_ADD_CASH", "u32,i64->i64", Config.WALLET, amount)
    -- -1 means not booked (for example, inventory still loading): keep it.
    if type(balance) == "number" and balance >= 0 then
        vise.storage.set("pending_pay", 0)
        vise.log(string.format("jobs: paid $%d, wallet $%d", amount, balance))
    end
end

-- Owes the player `amount`. Booked now, or retried until the game takes it.
function Env.pay(amount, job_id)
    amount = math.floor(amount)
    vise.storage.set("pending_pay", pending_pay() + amount)
    vise.events.emit("jobs:paid", { job = job_id, amount = amount })
    flush_pay()
end

function Env.tick(dt)
    Env.blips:tick()
    if toast_left > 0 then
        toast_left -= dt
        if toast_left <= 0 then
            Env.toast_text = nil
        end
    end
    pay_retry += dt
    if pay_retry >= 5 then
        pay_retry = 0
        flush_pay()
    end
end

return Env
