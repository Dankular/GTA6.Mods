--!strict
-- One police car with two officers that patrols around the spot where it was called.
--   api.call / api.log as in enforcement.luau; `police` is the Enforcement instance.

local Enforcement = require("enforcement")

local PoliceUnit = {}

-- Declasse Granger plus its "Police Granger" factory preset (VISE vehicle_catalog.hpp).
local CAR_MODEL = "0x1226EFAFEE3CCE80" -- vise-validate: model-hash
local CAR_PRESET = 0xF6263CCA
-- s_m_x_vb_policeambient_00 (VISE ped_catalog_data.hpp).
local OFFICER_MODEL = "0x0BAF7D0D002F6FFE" -- vise-validate: model-hash
local LOADOUT, LOADOUT_REASON = 0xADBC0C67, 0x066532DD -- lo_police_officer, LoadOut

local SPAWN_BEHIND = 30 -- metres
local SPAWN_TIMEOUT = 10 -- seconds
local PATROL_SECONDS = 300
local PATROL_RADIUS = 50 -- metres from the call before the car is sent back
local LEAVE_DISTANCE = 200 -- metres the player can go before the unit is released
local SPEED = 10 -- m/s
local DRIVE_FLAGS = 0x104083 -- the game's default wander mask

function PoliceUnit.new(api: any, police: any)
    local self = { phase = "idle" }
    local car: string? = nil
    local officers: { string } = {}
    local center = { 0, 0, 0 }
    local old: { [string]: boolean } = {}
    local age, step, mode = 0, 0, ""

    local function player(): string
        return api.call("PLAYER::PLAYER_PED_ID", "->h")
    end

    local function coords(entity: string): (number, number, number)
        return api.call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", entity, true)
    end

    local function distance(entity: string): number
        local x, y, z = coords(entity)
        return math.sqrt((x - center[1]) ^ 2 + (y - center[2]) ^ 2 + (z - center[3]) ^ 2)
    end

    local function alive(entity: string): boolean
        return api.call("ENTITY::DOES_ENTITY_EXIST", "h->b", entity) == true
            and api.call("ENTITY::IS_ENTITY_DEAD", "h->b", entity) ~= true
    end

    local function nearby_of(model: string, vehicles: boolean): { string }
        local found = if vehicles
            then Enforcement.nearby(api, "PED::GET_PED_NEARBY_VEHICLES", "h,buf->", player())
            else Enforcement.nearby(api, "PED::GET_PED_NEARBY_PEDS", "h,buf,i32->", player(), -1)
        local out = {}
        for _, entity in found do
            if api.call("ENTITY::GET_ENTITY_MODEL", "h->u64", entity) == model then
                table.insert(out, entity)
            end
        end
        return out
    end

    local function release_models()
        api.call("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED", "u64->", CAR_MODEL)
        api.call("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED", "u64->", OFFICER_MODEL)
    end

    local function release(reason: string)
        local entities = table.clone(officers)
        if car then
            table.insert(entities, car)
        end
        for _, entity in entities do
            if api.call("ENTITY::DOES_ENTITY_EXIST", "h->b", entity) == true then
                local b = buffer.create(16)
                buffer.writestring(b, 0, entity)
                api.call("ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED", "buf->", b)
            end
        end
        release_models()
        table.clear(police.officers)
        car, officers, self.phase = nil, {}, "idle"
        api.log("unit released: " .. reason)
    end

    local function spawn(native: string, model: string, behind: number): boolean
        local me = player()
        local x, y, z = coords(me)
        local fx, fy = api.call("ENTITY::GET_ENTITY_FORWARD_VECTOR", "h->v3", me)
        return api.call(native, "u64,v3,f32->i32", model, x - fx * behind, y - fy * behind, z + 0.5,
            math.atan2(-fx, fy)) == 1
    end

    local function remember(vehicles: boolean, model: string)
        table.clear(old)
        for _, entity in nearby_of(model, vehicles) do
            old[entity] = true
        end
    end

    function self.dispatch()
        if self.phase ~= "idle" then
            api.log("a unit is already out")
            return
        end
        center = { coords(player()) }
        api.call("STREAMING::REQUEST_MODEL", "u64->", CAR_MODEL)
        api.call("STREAMING::REQUEST_MODEL", "u64->", OFFICER_MODEL)
        age, self.phase = 0, "load"
    end

    local function setup_officer(ped: string, seat: number)
        api.call("ENTITY::SET_ENTITY_VISIBLE", "h,b->", ped, true)
        api.call("ENTITY::SET_ENTITY_ALPHA", "h,i32,b->", ped, 255, false)
        api.call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", ped, true, true)
        api.call("WEAPON::_GIVE_WEAPON_COLLECTION_TO_PED", "h,u32,u32->", ped, LOADOUT, LOADOUT_REASON)
        api.call("PED::SET_PED_INTO_VEHICLE", "h,h,i32->", ped, car, seat)
        police.officers[ped] = true
    end

    local function patrol()
        local vehicle = car :: string
        local living = {}
        for _, ped in officers do
            if alive(ped) then
                table.insert(living, ped)
            end
        end
        if api.call("ENTITY::DOES_ENTITY_EXIST", "h->b", vehicle) ~= true or #living == 0 then
            release("car or officers gone")
        elseif age > PATROL_SECONDS then
            release("patrol over")
        elseif distance(player()) > LEAVE_DISTANCE then
            release("player left the area")
        elseif next(police.suspects) then
            mode = "engage" -- enforcement.luau orders the officers
        else
            local seated = true
            for i, ped in living do
                if api.call("PED::IS_PED_IN_ANY_VEHICLE", "h,b->b", ped, false) ~= true then
                    seated = false
                    if mode ~= "board" then
                        api.call("TASK::TASK_ENTER_VEHICLE", "h,h,i32,i32,f32,i32->", ped, vehicle, -1, i - 2, 2.0, 0)
                    end
                end
            end
            if not seated then
                mode = "board"
            elseif distance(vehicle) > PATROL_RADIUS then
                if mode ~= "return" then
                    mode = "return"
                    api.call("TASK::TASK_VEHICLE_DRIVE_TO_COORD", "h,h,v3,f32,i32,u64,i32,f32,f32->",
                        living[1], vehicle, center[1], center[2], center[3], SPEED, 0, "0x0", DRIVE_FLAGS, 10.0, -1.0)
                end
            elseif mode ~= "wander" then
                mode = "wander"
                api.call("TASK::TASK_VEHICLE_DRIVE_WANDER", "h,h,f32,u32,b->", living[1], vehicle, SPEED, DRIVE_FLAGS, false)
            end
        end
    end

    function self.tick(dt: number)
        if self.phase == "idle" then
            return
        end
        age += dt
        step += dt
        if self.phase == "patrol" then
            if step >= 1 then
                step = 0
                patrol()
            end
            return
        end
        if age > SPAWN_TIMEOUT then
            release("spawn timed out")
        elseif self.phase == "load" then
            if api.call("STREAMING::HAS_MODEL_LOADED", "u64->b", CAR_MODEL) == true
                and api.call("STREAMING::HAS_MODEL_LOADED", "u64->b", OFFICER_MODEL) == true
            then
                remember(true, CAR_MODEL)
                self.phase = "order_car"
            end
        elseif self.phase == "order_car" then
            if spawn("VISE::_CREATE_VEHICLE", CAR_MODEL, SPAWN_BEHIND) then
                self.phase = "wait_car"
            end
        elseif self.phase == "wait_car" then
            for _, vehicle in nearby_of(CAR_MODEL, true) do
                if not old[vehicle] then
                    car, step, self.phase = vehicle, 0, "preset"
                    api.call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", vehicle, true, true)
                    break
                end
            end
        elseif self.phase == "preset" then
            -- VISE's trainer waits for the car's default parts before applying a preset.
            if step >= 0.5 then
                api.call("0x6641A3E95C5A9BCF", "h,u32->", car, CAR_PRESET) -- apply vehicle preset by hash
                remember(false, OFFICER_MODEL)
                spawn("VISE::_CREATE_PED", OFFICER_MODEL, SPAWN_BEHIND - 4)
                spawn("VISE::_CREATE_PED", OFFICER_MODEL, SPAWN_BEHIND - 6)
                self.phase = "wait_officers"
            end
        else
            local arrived = {}
            for _, ped in nearby_of(OFFICER_MODEL, false) do
                if not old[ped] then
                    table.insert(arrived, ped)
                end
            end
            if #arrived >= 2 then
                officers = { arrived[1], arrived[2] }
                setup_officer(officers[1], -1)
                setup_officer(officers[2], 0)
                release_models()
                age, step, mode, self.phase = 0, 1, "", "patrol"
                api.log("unit on patrol")
            end
        end
    end

    return self
end

return PoliceUnit
