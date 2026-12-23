local T = require("vise_test")
local Enforcement = require("enforcement")
local PoliceUnit = require("police_unit")

local function handle(n: number): string
    local b = buffer.create(16)
    buffer.writeu32(b, 0, n)
    return buffer.tostring(b)
end

local PLAYER, CAR, OFFICER_A, OFFICER_B = handle(1), handle(2), handle(3), handle(4)

-- A fake world where the car and officers appear once VISE is asked for them.
local function world()
    local peds, vehicles, calls, arrays, models = {}, {}, {}, {}, {}
    local next_address = 0x10000
    local car_model, officer_model
    local api = {
        log = function() end,
        read = function(address, size)
            local b = buffer.create(size)
            local list = arrays[address]
            if list then
                buffer.writeu32(b, 0x08, #list)
                buffer.writeu32(b, 0x10, 16)
            else
                for i, entity in arrays[address - 0x28] do
                    buffer.writestring(b, (i - 1) * 16, entity)
                end
            end
            return b
        end,
        call = function(native, _, a, b, c)
            calls[native] = (calls[native] or 0) + 1
            if native == "PLAYER::PLAYER_PED_ID" then
                return PLAYER
            elseif native == "PED::GET_PED_NEARBY_PEDS" or native == "PED::GET_PED_NEARBY_VEHICLES" then
                next_address += 0x1000
                arrays[next_address] = table.clone(if native == "PED::GET_PED_NEARBY_PEDS" then peds else vehicles)
                buffer.writeu32(b, 0, next_address)
            elseif native == "VISE::_CREATE_VEHICLE" then
                car_model = a
                vehicles = { CAR }
                models[CAR] = car_model
                return 1
            elseif native == "VISE::_CREATE_PED" then
                officer_model = a
                local officer = if #peds == 0 then OFFICER_A else OFFICER_B
                table.insert(peds, officer)
                models[officer] = officer_model
                return 1
            elseif native == "ENTITY::GET_ENTITY_MODEL" then
                return models[a]
            elseif native == "ENTITY::GET_ENTITY_COORDS" then
                return 0, 0, 0
            elseif native == "ENTITY::GET_ENTITY_FORWARD_VECTOR" then
                return 0, 1, 0
            elseif native == "ENTITY::IS_ENTITY_DEAD" then
                return false
            elseif native == "ENTITY::DOES_ENTITY_EXIST" or native == "STREAMING::HAS_MODEL_LOADED"
                or native == "PED::IS_PED_IN_ANY_VEHICLE" then
                return true
            end
            return false
        end,
    }
    return api, calls
end

local function run(unit, seconds)
    for _ = 1, seconds * 10 do
        unit.tick(0.1)
    end
end

T.test("a call sends one car with two officers on patrol", function()
    local api, calls = world()
    local police = Enforcement.new(api)
    local unit = PoliceUnit.new(api, police)
    unit.dispatch()
    run(unit, 4)
    T.equal(unit.phase, "patrol")
    T.equal(calls["VISE::_CREATE_VEHICLE"], 1)
    T.equal(calls["VISE::_CREATE_PED"], 2)
    T.equal(calls["PED::SET_PED_INTO_VEHICLE"], 2)
    T.equal(calls["TASK::TASK_VEHICLE_DRIVE_WANDER"], 1)
    T.truthy(police.officers[OFFICER_A] and police.officers[OFFICER_B])
    unit.dispatch()
    T.equal(unit.phase, "patrol")
end)

T.test("the unit is released when the patrol ends", function()
    local api = world()
    local police = Enforcement.new(api)
    local unit = PoliceUnit.new(api, police)
    unit.dispatch()
    run(unit, 310)
    T.equal(unit.phase, "idle")
    T.equal(next(police.officers), nil)
end)
