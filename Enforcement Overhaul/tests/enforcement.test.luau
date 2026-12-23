local T = require("vise_test")
local Enforcement = require("enforcement")

local function handle(n: number): string
    local b = buffer.create(16)
    buffer.writeu32(b, 0, n)
    return buffer.tostring(b)
end

local PLAYER, COP, SHOOTER, BYSTANDER = handle(1), handle(2), handle(3), handle(4)
local ARRAY = 0x10000

-- A fake world: which peds are near the player and what each is doing.
local function world(flags)
    local peds = { COP, SHOOTER, BYSTANDER }
    local tasks, logs = {}, {}
    local api = {
        log = function(message)
            table.insert(logs, message)
        end,
        read = function(address, size)
            local b = buffer.create(size)
            if address == ARRAY then
                buffer.writeu32(b, 0x08, #peds)
                buffer.writeu32(b, 0x10, 16)
            else
                for i, ped in peds do
                    buffer.writestring(b, (i - 1) * 16, ped)
                end
            end
            return b
        end,
        call = function(native, _, a, b)
            if native == "PLAYER::PLAYER_PED_ID" then
                return PLAYER
            elseif native == "PED::GET_PED_NEARBY_PEDS" then
                buffer.writeu32(b, 0, ARRAY)
            elseif native == "ENTITY::DOES_ENTITY_EXIST" then
                return true
            elseif native == "ENTITY::IS_ENTITY_DEAD" then
                return flags.dead == a
            elseif native == "ENTITY::IS_ENTITY_A_MISSION_ENTITY" then
                return flags.mission == a
            elseif native == "PED::_IS_PED_A_COP" then
                return a == COP
            elseif native == "PED::IS_PED_SHOOTING" then
                return flags.shooting == a
            elseif native == "PED::IS_PED_IN_COMBAT" then
                return flags.cop_fighting_player == true
            elseif native == "ENTITY::GET_ENTITY_COORDS" then
                return 0, 0, 0
            elseif native == "TASK::TASK_COMBAT_PED" then
                table.insert(tasks, { a, b })
            end
            return false
        end,
    }
    return api, tasks
end

T.test("cop engages a shooting NPC once", function()
    local api, tasks = world({ shooting = SHOOTER })
    local police = Enforcement.new(api)
    police.tick(1)
    police.tick(1)
    T.equal(#tasks, 1)
    T.equal(tasks[1][1], COP)
    T.equal(tasks[1][2], SHOOTER)
end)

T.test("mission peds are skipped", function()
    local api, tasks = world({ shooting = SHOOTER, mission = SHOOTER })
    Enforcement.new(api).tick(1)
    T.equal(#tasks, 0)
end)

T.test("peaceful peds are left alone", function()
    local api, tasks = world({})
    local police = Enforcement.new(api)
    police.tick(1)
    T.equal(#tasks, 0)
end)

T.test("cop fighting the player is not retasked", function()
    local api, tasks = world({ shooting = SHOOTER, cop_fighting_player = true })
    local police = Enforcement.new(api)
    police.tick(1)
    T.equal(#tasks, 0)
end)

T.test("suspect is forgotten after the memory window", function()
    local flags = { shooting = SHOOTER }
    local api = world(flags)
    local police = Enforcement.new(api)
    police.tick(1)
    T.truthy(police.suspects[SHOOTER])
    flags.shooting = nil
    police.tick(11)
    T.equal(police.suspects[SHOOTER], nil)
end)
