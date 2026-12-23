--!strict
-- Police response to hostile NPCs. Game access goes through `api` so the rules can run offline.
--   api.call(native, signature, ...) -> native results
--   api.read(address, size) -> buffer?
--   api.log(message)

local Enforcement = {}

Enforcement.defaults = {
    scan_interval = 0.25, -- seconds between scans
    hostile_memory = 10, -- seconds a ped stays a suspect after its last violent act
    skip_mission_peds = true,
}

-- Script array layout from VISE docs/re-deep/entity-lifecycle-1.0.2.1.md section 5:
-- u32 count at +0x08, u32 element size at +0x10, 16-byte handles from +0x28.
local COUNT_AT, STRIDE_AT, ITEMS_AT, HANDLE_SIZE, MAX_PEDS = 0x08, 0x10, 0x28, 16, 32

function Enforcement.nearby_peds(api: any, around: string): { string }
    local out = buffer.create(16)
    api.call("PED::GET_PED_NEARBY_PEDS", "h,buf,i32->", around, out, -1)
    local address = buffer.readu32(out, 4) * 4294967296 + buffer.readu32(out, 0)
    if address == 0 then
        return {}
    end
    local header = api.read(address, ITEMS_AT)
    if header == nil or buffer.readu32(header, STRIDE_AT) ~= HANDLE_SIZE then
        return {}
    end
    local count = math.min(buffer.readu32(header, COUNT_AT), MAX_PEDS)
    if count == 0 then
        return {}
    end
    -- Copied in the same tick: the array is reclaimed at the next wait.
    local items = api.read(address + ITEMS_AT, count * HANDLE_SIZE)
    if items == nil then
        return {}
    end
    local peds = {}
    for i = 0, count - 1 do
        local handle = buffer.readstring(items, i * HANDLE_SIZE, HANDLE_SIZE)
        if handle ~= string.rep("\0", HANDLE_SIZE) then
            table.insert(peds, handle)
        end
    end
    return peds
end

function Enforcement.new(api: any, config: any?)
    local cfg = table.clone(Enforcement.defaults)
    for k, v in (config or {}) :: any do
        (cfg :: any)[k] = v
    end

    local self = {
        enforce = false, -- false: log what would happen, order nothing
        suspects = {} :: { [string]: number }, -- ped -> expiry time
        orders = {} :: { [string]: string }, -- cop -> suspect
    }
    local now, next_scan = 0, 0

    local function is(native: string, ped: string): boolean
        return api.call(native, "h->b", ped) == true
    end

    local function alive(ped: string): boolean
        return is("ENTITY::DOES_ENTITY_EXIST", ped) and not is("ENTITY::IS_ENTITY_DEAD", ped)
    end

    local function distance_sq(a: string, b: string): number
        local ax, ay, az = api.call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", a, true)
        local bx, by, bz = api.call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", b, true)
        return (ax - bx) ^ 2 + (ay - by) ^ 2 + (az - bz) ^ 2
    end

    local function scan(player: string)
        local cops = {}
        for _, ped in Enforcement.nearby_peds(api, player) do
            if ped == player or not alive(ped) then
                continue
            end
            if is("PED::_IS_PED_A_COP", ped) then
                table.insert(cops, ped)
            elseif is("PED::IS_PED_SHOOTING", ped) or is("PED::IS_PED_IN_MELEE_COMBAT", ped) then
                if cfg.skip_mission_peds and is("ENTITY::IS_ENTITY_A_MISSION_ENTITY", ped) then
                    continue
                end
                if self.suspects[ped] == nil then
                    api.log("suspect spotted")
                end
                self.suspects[ped] = now + cfg.hostile_memory
            end
        end

        for suspect, expiry in self.suspects do
            if expiry <= now or not alive(suspect) then
                self.suspects[suspect] = nil
            end
        end
        for cop, suspect in self.orders do
            if self.suspects[suspect] == nil or not alive(cop) then
                self.orders[cop] = nil
            end
        end

        for _, cop in cops do
            -- A cop already on a suspect keeps it; a cop fighting the player is left alone.
            if self.orders[cop] or api.call("PED::IS_PED_IN_COMBAT", "h,h->b", cop, player) == true then
                continue
            end
            local best: string? = nil
            local best_d = math.huge
            for suspect in self.suspects do
                local d = distance_sq(cop, suspect)
                if d < best_d then
                    best, best_d = suspect, d
                end
            end
            if best then
                self.orders[cop] = best
                if self.enforce then
                    -- Same argument values as VISE scripts/lib/npc_director.luau set_combat_target.
                    api.call("TASK::TASK_COMBAT_PED", "h,h,u32,i32,i32,i32->", cop, best, 0, 16, 0, 0)
                    api.log("cop ordered to engage suspect")
                else
                    api.log("observe: a cop would engage a suspect")
                end
            end
        end
    end

    function self.set_enforce(on: boolean)
        self.enforce = on
        table.clear(self.orders)
    end

    function self.tick(dt: number)
        now += dt
        if now < next_scan then
            return
        end
        next_scan = now + cfg.scan_interval
        local player = api.call("PLAYER::PLAYER_PED_ID", "->h")
        if vise.native.handle_valid(player) then
            scan(player)
        end
    end

    return self
end

return Enforcement
