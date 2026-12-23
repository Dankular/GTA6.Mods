--!strict
-- Enforcement Overhaul (prototype): police engage hostile NPCs, not only the player.
--   F6  : toggle observe (default) / enforce
--   F11 : experiment, give the oldest-listed suspect 1 wanted star and log the result

local Enforcement = require("enforcement")

if not vise.native.available() then
    vise.log("enforcement: natives unavailable")
    return
end

local police = Enforcement.new({
    call = vise.native.call,
    read = vise.memory.read,
    log = function(message: string)
        vise.log("enforcement: " .. message)
    end,
})

local function wanted_experiment()
    local ped = next(police.suspects)
    if not ped then
        vise.log("enforcement: experiment needs a suspect")
        return
    end
    local function level()
        return vise.native.call("PLAYER::GET_PLAYER_WANTED_LEVEL", "h->i32", ped)
    end
    local before = level()
    vise.native.call("PLAYER::SET_PLAYER_WANTED_LEVEL", "h,i32->", ped, 1)
    vise.log(string.format("enforcement: NPC wanted level %d -> %d", before, level()))
end

vise.on_tick(function(dt)
    if vise.input.just_pressed("F6") then
        police.set_enforce(not police.enforce)
        vise.log("enforcement: " .. (if police.enforce then "enforcing" else "observing"))
    end
    police.tick(dt)
    if vise.input.just_pressed("F11") then
        wanted_experiment()
    end
end)
