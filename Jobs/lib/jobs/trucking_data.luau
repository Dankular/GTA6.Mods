--!nonstrict
-- Trucking content. Edit freely.
--
-- Coordinates: VISE plugins/vise-menu/src/world_poi_catalog.hpp (POI label
-- points). Model hashes: VISE plugins/vise-menu/src/vehicle_catalog.hpp.
-- Not checked in game: whether a point is clear open ground, and whether each
-- trailer carries what its cargo title says.

local D = {}

D.TRUCKS = {
    packer = "0xD9DFB2A33DCC6CD0", -- vise-validate: model-hash
    hauler = "0xA2D98D0BFF75BABB", -- vise-validate: model-hash
    phantom3 = "0xEFA16C1FC306C197", -- vise-validate: model-hash
    mule = "0x2E5F37F8732E594F", -- vise-validate: model-hash
    benson = "0xB1AABBE379E6C06B", -- vise-validate: model-hash
}

-- truck: spawned if you are not already driving a suitable one.
-- accepts: trucks you may bring yourself. trailer: optional.
local SEMIS = { "packer", "hauler", "phantom3" }
D.CARGO = {
    { id = "parcels", title = "Parcels (box truck)", truck = "benson", accepts = { "benson", "mule" }, rate = 1.0 },
    { id = "lumber", title = "Lumber", truck = "packer", accepts = SEMIS, trailer = "0xFE29572E616C25AD", rate = 1.4 }, -- vise-validate: model-hash (trailers)
    { id = "food", title = "Food", truck = "hauler", accepts = SEMIS, trailer = "0xC7D11853C8F8DDBD", rate = 1.5 }, -- vise-validate: model-hash (trailerfood)
    { id = "livestock", title = "Livestock", truck = "phantom3", accepts = SEMIS, trailer = "0x590D9A862B150F3B", rate = 1.7 }, -- vise-validate: model-hash (trailerlivestock)
    { id = "fuel", title = "Fuel", truck = "phantom3", accepts = SEMIS, trailer = "0x4B07DB8965F39AB4", rate = 2.0 }, -- vise-validate: model-hash (trailerfuel)
}

D.HUBS = {
    { id = "stone_hills", name = "Stone Hills Sawmill", x = -4049.7, y = 6901.4, z = 98.9, cargo = { "lumber", "parcels" } },
    { id = "timbers", name = "Domestic Timbers", x = -1818.0, y = 439.0, z = 3.6, cargo = { "lumber", "parcels" } },
    { id = "franks", name = "Frank's Freight", x = -1586.5, y = 637.0, z = 4.4, cargo = { "parcels", "food", "livestock" } },
    { id = "port", name = "Port VC Terminal", x = 236.5, y = -348.0, z = 5.0, cargo = { "parcels", "food", "fuel" } },
}

D.DESTINATIONS = {
    { name = "Domestic Timbers", x = -1818.0, y = 439.0, z = 3.6 },
    { name = "Port VC Terminal", x = 236.5, y = -348.0, z = 5.0 },
    { name = "Leonida Truck Stop", x = -3271.6, y = -2961.4, z = 8.8 },
    { name = "Orlov Logistics", x = -1918.9, y = 398.2, z = 3.5 },
    { name = "Tucker's Citrus Farms", x = -3756.3, y = 2947.2, z = 30.2 },
    { name = "A. C. Warehouse", x = -2892.5, y = 3722.2, z = 18.0 },
    { name = "Port Gellhorn Warehouse", x = -6482.0, y = 3104.4, z = 4.0 },
    { name = "Xero Draper Refinery", x = -7501.5, y = 5389.5, z = 6.3 },
}

D.PAY_BASE = 250
D.PAY_PER_KM = 180
D.MAX_DAMAGE_DEDUCTION = 0.5 -- share of the pay a wrecked load costs

-- Straight-line distance, so the fee shown in the menu never changes.
function D.pay(cargo, hub, destination)
    local km = math.sqrt((destination.x - hub.x) ^ 2 + (destination.y - hub.y) ^ 2) / 1000
    return math.floor((D.PAY_BASE + D.PAY_PER_KM * km) * cargo.rate / 10 + 0.5) * 10
end

return D
