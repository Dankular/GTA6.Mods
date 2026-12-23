local T = require("vise_test")

local PLAYER, TRUCK = 1, 2

local function world()
    T.fake("PLAYER::PLAYER_PED_ID", "h", PLAYER)
    T.fake("ENTITY::GET_ENTITY_COORDS", "v3", -1818, 439, 3.6) -- Domestic Timbers
    T.fake("ENTITY::DOES_ENTITY_EXIST", "b", true)
    T.fake("PED::GET_VEHICLE_PED_IS_USING", "h", TRUCK)
    T.fake("VEHICLE::GET_PED_IN_VEHICLE_SEAT", "h", PLAYER)
    T.fake("VEHICLE::IS_VEHICLE_MODEL", "b", true)
    T.fake("VEHICLE::GET_VEHICLE_BODY_HEALTH", "f32", 1.0)
    T.fake("VISE::_ADD_CASH", "i64", 5000)
end

T.test("delivers parcels and pays the quoted fee", function()
    world()
    vise.events.emit("jobs:start", { job = "trucking", hub = "timbers", cargo = "parcels", destination = "Port VC Terminal" })
    T.wait(500)
    T.assert_not_called("VISE::_CREATE_VEHICLE") -- already driving a suitable truck
    T.fake("ENTITY::GET_ENTITY_COORDS", "v3", 236.5, -348, 5)
    T.wait(4000)
    T.assert_called("VISE::_ADD_CASH", 1)
    local paid = T.calls("VISE::_ADD_CASH", "u32,i64")[1]
    -- hypot(2054.5, 787) = 2200.1 m: (250 + 180 * 2.2001) * 1.0, rounded to 10
    T.equal(paid[2], 650)
    T.logged("Delivered to Port VC Terminal: +$650")
end)

T.test("damage comes out of the pay", function()
    T.reset()
    world()
    vise.events.emit("jobs:start", { job = "trucking", hub = "timbers", cargo = "parcels", destination = "Port VC Terminal" })
    T.wait(500)
    T.fake("VEHICLE::GET_VEHICLE_BODY_HEALTH", "f32", 0.5)
    T.fake("ENTITY::GET_ENTITY_COORDS", "v3", 236.5, -348, 5)
    T.wait(4000)
    T.equal(T.calls("VISE::_ADD_CASH", "u32,i64")[1][2], 488) -- 650 - floor(650 * 0.5 * 0.5)
end)

T.test("fails cleanly when the truck cannot be created", function()
    T.reset()
    world()
    T.fake("PED::GET_VEHICLE_PED_IS_USING", "h", 0) -- on foot
    T.fake("STREAMING::HAS_MODEL_LOADED", "b", true)
    T.fake("VISE::_CREATE_VEHICLE", "i32", -1)
    vise.events.emit("jobs:start", { job = "trucking", hub = "timbers", cargo = "lumber", destination = "Port VC Terminal" })
    T.wait(500)
    T.logged("Trucking failed: the game refused to create the vehicle")
    T.assert_not_called("VISE::_ADD_CASH")
end)

T.test("brings a truck and trailer, delivers, then removes the trailer", function()
    T.reset()
    world()
    T.fake("PED::GET_VEHICLE_PED_IS_USING", "h", 0) -- on foot
    T.fake("STREAMING::HAS_MODEL_LOADED", "b", true)
    T.fake("VISE::_CREATE_VEHICLE", "i32", 1)
    -- nothing there, the new truck, nothing there, the new trailer
    T.fake_seq("VEHICLE::GET_CLOSEST_VEHICLE", "h", { 0, 10, 0, 20 })
    vise.events.emit("jobs:start", { job = "trucking", hub = "timbers", cargo = "lumber", destination = "Port VC Terminal" })
    T.wait(500)
    T.assert_called("VISE::_CREATE_VEHICLE", 2)
    T.assert_called("VEHICLE::ATTACH_VEHICLE_TO_TRAILER", 1)
    T.fake("PED::GET_VEHICLE_PED_IS_USING", "h", 10)
    T.wait(200)
    T.fake("ENTITY::GET_ENTITY_COORDS", "v3", 236.5, -348, 5)
    T.wait(4000)
    T.assert_called("VISE::_ADD_CASH", 1)
    T.equal(T.calls("VISE::_ADD_CASH", "u32,i64")[1][2], 900) -- 646.02 * 1.4, rounded to 10
    T.assert_called("VEHICLE::DELETE_VEHICLE", 1)
end)

T.test("keeps the pay until the game takes it", function()
    T.reset()
    world()
    T.fake("VISE::_ADD_CASH", "i64", -1)
    vise.events.emit("jobs:start", { job = "trucking", hub = "timbers", cargo = "parcels", destination = "Port VC Terminal" })
    T.wait(500)
    T.fake("ENTITY::GET_ENTITY_COORDS", "v3", 236.5, -348, 5)
    T.wait(4000)
    T.equal((T.storage_read("jobs")).pending_pay, 650)
    T.fake("VISE::_ADD_CASH", "i64", 650)
    T.wait(6000)
    T.equal((T.storage_read("jobs")).pending_pay, 0)
end)

T.test("walking up to a hub shows the prompt and the menus start a job", function()
    T.reset()
    world()
    T.fake("PLAYER::_REGISTER_STANDALONE_INTERACTION", "i32", 7)
    T.fake("PLAYER::_GET_HAS_INTERACTION_BEEN_COMPLETED", "b", true)
    T.fake("VISE::_SET_TEXT_LABEL", "b", true)
    T.fake("HUD::_CREATE_LOCALIZED_TEXT", "u64", 1)
    T.wait(300)
    T.assert_called("PLAYER::_REGISTER_STANDALONE_INTERACTION", 1)
    T.assert_called("HUD::_OPEN_LIST_MENU_AT_COORDS")
    local function press_accept()
        T.fake("PAD::IS_CONTROL_PRESSED", "b", false)
        T.wait(100)
        T.fake("PAD::IS_CONTROL_PRESSED", "b", true)
        T.wait(20)
    end
    -- The fake pad reads every button at once; A wins over B in the menu.
    local before = T.log_count("jobs: starting trucking")
    press_accept() -- cargo
    press_accept() -- route
    T.fake("PAD::IS_CONTROL_PRESSED", "b", false)
    T.wait(100)
    T.equal(T.log_count("jobs: starting trucking"), before + 1)
end)
