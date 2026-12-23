--!nonstrict
-- Taxi content. Edit freely.
-- Coordinates and model hashes come from VISE's menu catalogs (POI label
-- points; not checked in game for road access).

local D = {}

D.TOGGLE_KEY = "J"

-- Models that count as a cab. VISE lists taxi presets for these two, but the
-- mod can't read a vehicle's preset, so civilian ones count too.
D.CABS = {
    "0xBF0A70C52349C98F", -- vise-validate: model-hash (stanierg2)
    "0xAFB9906D03F76A66", -- vise-validate: model-hash (minivan)
}

D.DESTINATIONS = {
    { name = "VCIA Central Terminal", x = -2337.4, y = -763.5, z = 10.1 },
    { name = "Vice City Hospital", x = -1100.2, y = 947.0, z = 6.6 },
    { name = "Albany Hotel", x = 1928.7, y = 1820.9, z = 7.5 },
    { name = "Annabelle Hotel", x = 1772.4, y = -201.4, z = 8.7 },
    { name = "Hotel Sapphire", x = 1673.0, y = 1812.0, z = 6.5 },
    { name = "Banner Hotel & Spa", x = -734.6, y = -461.9, z = 3.7 },
    { name = "Boardwalk Hotel", x = 1915.8, y = 574.8, z = 3.5 },
    { name = "Shady Grove Mall", x = -791.7, y = -253.3, z = 3.0 },
    { name = "Port VC Terminal", x = 236.5, y = -348.0, z = 5.0 },
    { name = "Manatees Stadium", x = -1545.3, y = -209.5, z = 21.9 },
    { name = "Leonida Truck Stop", x = -3271.6, y = -2961.4, z = 8.8 },
}

D.MIN_FARE_M = 300
D.MAX_FARE_M = 4000
D.FARE_BASE = 40
D.FARE_PER_KM = 90
D.MAX_TIP_SHARE = 0.4 -- for a quick, undamaged ride
D.TIP_SPEED_MPS = 15 -- average speed that still earns the whole tip

return D
