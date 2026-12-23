--!strict
-- Enforcement Overhaul (prototype): police engage hostile NPCs, not only the player.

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

vise.on_tick(function(dt)
    police.tick(dt)
end)
