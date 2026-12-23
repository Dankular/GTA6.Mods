local T = require("vise_test")

local PLAYER, CAB, FARE = 1, 2, 3

local function world(is_cab)
    T.fake("PLAYER::PLAYER_PED_ID", "h", PLAYER)
    T.fake("ENTITY::GET_ENTITY_COORDS", "v3", -1100, 900, 6)
    T.fake("ENTITY::DOES_ENTITY_EXIST", "b", true)
    T.fake("PED::GET_VEHICLE_PED_IS_USING", "h", CAB)
    T.fake("VEHICLE::GET_PED_IN_VEHICLE_SEAT", "h", PLAYER)
    T.fake("VEHICLE::IS_VEHICLE_MODEL", "b", is_cab)
    T.fake("VEHICLE::GET_VEHICLE_BODY_HEALTH", "f32", 1.0)
    T.fake("VISE::_ADD_CASH", "i64", 100)
end

T.test("will not start outside a cab", function()
    world(false)
    T.press("J")
    T.wait(200)
    T.equal(T.log_count("jobs: starting taxi"), 0)
end)

T.test("J in a cab starts a shift and K ends it", function()
    world(true)
    T.press("J")
    T.wait(200)
    T.logged("jobs: starting taxi")
    T.press("K")
    T.wait(200)
    T.logged("Taxi ended: cancelled")
end)

T.test("picks up a pedestrian, drives them and gets paid", function()
    T.reset()
    world(true)
    T.fake("PED::GET_CLOSEST_PED", "b", true)
    T.fake("ENTITY::GET_ENTITY_SPEED", "f32", 10) -- still rolling: hold at pickup
    T.fake_out_buf("PED::GET_CLOSEST_PED", 6, "u64", FARE) -- 1-based cell; v3 takes two
    vise.events.emit("jobs:start", { job = "taxi" })
    T.wait(5000) -- search delay, then the pedestrian at the same spot is picked up
    T.assert_called("TASK::TASK_STAND_STILL", 1)
    T.assert_not_called("TASK::TASK_ENTER_VEHICLE")
    -- Stop: the driver seat reads as the player, then rear seat 1 as empty.
    T.fake_seq("VEHICLE::GET_PED_IN_VEHICLE_SEAT", "h", { PLAYER, 0, PLAYER })
    T.fake("ENTITY::GET_ENTITY_SPEED", "f32", 0)
    T.wait(300)
    T.assert_called("TASK::TASK_ENTER_VEHICLE", 1)
    T.equal(T.calls("TASK::TASK_ENTER_VEHICLE", "h,h,i32,i32,f32,i32")[1][4], 1) -- rear seat

    -- Every seat reads as the fare from here on, the driver's too, so the
    -- player ped is faked to match.
    T.fake("PLAYER::PLAYER_PED_ID", "h", FARE)
    T.fake("VEHICLE::GET_PED_IN_VEHICLE_SEAT", "h", FARE)
    T.wait(500)
    T.equal(T.log_count(", please."), 1)

    -- Drive to the drop-off the mod marked, and stop.
    local blips = T.calls("MAP::BLIP_ADD_FOR_COORDS", "u32,v3")
    local drop = blips[#blips][2]
    T.fake("ENTITY::GET_ENTITY_COORDS", "v3", drop.x, drop.y, drop.z)
    T.wait(500)
    T.assert_called("VISE::_ADD_CASH", 1)
    T.truthy(T.calls("VISE::_ADD_CASH", "u32,i64")[1][2] > 40)
    T.assert_called("TASK::TASK_LEAVE_ANY_VEHICLE", 1)
    T.logged("Fare paid: $")
end)
