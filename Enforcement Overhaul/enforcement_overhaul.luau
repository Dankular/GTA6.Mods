--!strict
-- Enforcement Overhaul (prototype): police engage hostile NPCs, not only the player.
-- Call "Police" from the phone to have a unit patrol the area.

local Enforcement = require("enforcement")
local PoliceUnit = require("police_unit")
local PhoneComms = require("phone_comms") -- ships with VISE in scripts/lib

if not vise.native.available() then
    vise.log("enforcement: natives unavailable")
    return
end

local api = {
    call = vise.native.call,
    read = vise.memory.read,
    log = function(message: string)
        vise.log("enforcement: " .. message)
    end,
}
local police = Enforcement.new(api)
local unit = PoliceUnit.new(api, police)

PhoneComms.contact({
    id = "police",
    name = "Police",
    textable = false,
    on_call = function(contact)
        contact:start_call()
        unit.dispatch()
    end,
})

vise.on_tick(function(dt)
    police.tick(dt)
    unit.tick(dt)
end)
