--!nonstrict
-- Creates one vehicle and finds its handle, a tick at a time.
-- VISE::_CREATE_VEHICLE gives no handle, so look for a vehicle of the model at
-- the spot that was not there before.

local Env = require("jobs/env")

local LOAD_TIMEOUT_S = 8
local FIND_TIMEOUT_S = 6
local FIND_RADIUS_M = 8.0
-- Last argument of GET_CLOSEST_VEHICLE: 70 is the GTA V "any vehicle" flag set.
-- Its meaning on this build is not verified.
local SEARCH_FLAGS = 70

local Spawn = {}
Spawn.__index = Spawn

function Spawn.new(model, x, y, z, heading)
    return setmetatable(
        { model = model, x = x, y = y, z = z, heading = heading, phase = "load", waited = 0 },
        Spawn
    )
end

function Spawn:closest()
    local vehicle = Env.get("VEHICLE::GET_CLOSEST_VEHICLE", "v3,f32,u64,i32->h",
        self.x, self.y, self.z, FIND_RADIUS_M, self.model, SEARCH_FLAGS)
    return if Env.valid(vehicle) then vehicle else nil
end

function Spawn:release_model()
    Env.run("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED", "u64->", self.model)
end

function Spawn:fail(why)
    self:release_model()
    return "failed", why
end

-- Returns "pending", or "done" and the handle, or "failed" and why.
function Spawn:tick(dt)
    self.waited += dt
    if self.phase == "load" then
        Env.run("STREAMING::REQUEST_MODEL", "u64->", self.model)
        if Env.get("STREAMING::HAS_MODEL_LOADED", "u64->b", self.model) ~= true then
            if self.waited > LOAD_TIMEOUT_S then
                return self:fail("vehicle model did not load")
            end
            return "pending"
        end
        self.before = self:closest()
        local taken = Env.get("VISE::_CREATE_VEHICLE", "u64,v3,f32->i32",
            self.model, self.x, self.y, self.z, self.heading)
        if taken == 1 then
            self.phase, self.waited = "find", 0
        elseif taken == 0 and self.waited <= LOAD_TIMEOUT_S then
            return "pending" -- queue busy
        else
            return self:fail("the game refused to create the vehicle")
        end
        return "pending"
    end

    local vehicle = self:closest()
    if vehicle ~= nil and vehicle ~= self.before then
        Env.run("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", vehicle, true, true)
        self:release_model()
        return "done", vehicle
    end
    if self.waited > FIND_TIMEOUT_S then
        return self:fail("could not find the new vehicle")
    end
    return "pending"
end

return Spawn
