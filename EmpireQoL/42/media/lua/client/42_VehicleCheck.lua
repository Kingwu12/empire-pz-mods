-- Empire QoL :: 42_VehicleCheck.lua  (28 Nov 2026, B42.22)
-- King: "the car moves super slow forward but fine backwards" (Tatra 815, spawned with Numpad 6).
--
-- WHY THIS EXISTS. The 42.22.2 jar (CarController.control_ForwardNew / control_Reverse, read from bytecode):
--   forward force = enginePower * (0.3 + rpm/30000) * (1 - speed/200), x1.5 in first gear
--   reverse force = enginePower * (0.75 + rpm/24000)          (no speed falloff)
-- so reverse always pulls about twice as hard as forward. A light car hides that. A heavy truck does not:
-- total mass = script mass + the weight of everything in every container + every installed part, so a truck
-- full of loot can weigh several tonnes while its engine power stays at the figure it was given when it
-- was SPAWNED (Vehicles.Create.Engine stores it in the save; editing the script later never changes a truck
-- that already exists). Result: crawls forward, reverses fine.
--
-- WHAT IT DOES (nothing per frame unless you are driving):
--   (A trailer hitched behind counts: the engine has to pull it, so its mass is added to the vehicle's own.)
--   1. Every time you sit in the DRIVER seat it writes one line to the console with the vehicle's real numbers:
--        [EmpireVehicle] sheet Tatra815 id=248: mass=3120 (empty 1000) power=8100 (script 8500) 2.6/kg ...
--      and, if the engine is too weak for the weight (power below 2.6 per kg of mass, a crawl; vanilla cars
--      sit at 3.2 to 4.5 per kg), raises the engine power to 3.8 per kg. It only ever raises, never lowers,
--      and it re-checks each time you get in, so a truck you loaded since last time gets topped up.
--   2. While you drive it logs speed, rpm and gear every 2 seconds, 40 times at most per drive, so the next
--      session can see what the truck really does (grep the console for "[EmpireVehicle]").
--   3. Right-click > "Empire: Check vehicle" (also a button in the Empire menu) does the same check on the
--      vehicle you are in or standing next to and says the result out loud.
--
-- The second-from-front wheels that do not turn on the Tatra are NOT this: the Tatra815 script defines only
-- four physics wheels (two front, two on the centreline at the back); the other wheels are painted on the body
-- model. Nothing in Lua can make a painted wheel turn.

EmpireVehicleCheck = EmpireVehicleCheck or {}
local V = EmpireVehicleCheck
local TAG = "[EmpireVehicle] "

local MIN_RATIO = 2.6        -- engine power per kg of total mass below which a vehicle crawls
local GOAL_RATIO = 3.8       -- what a weak engine is raised to
local POWER_CAP = 40000      -- never go beyond this (a tank, not a car)
local LOUD_SCALE = 0.37037036   -- VehicleEngine.setFeatures stores loudness * this, so undo it before setting again
local SAMPLE_TICKS = 120     -- about 2 s between drive samples
local MAX_SAMPLES = 40       -- per drive

V.MIN_RATIO, V.GOAL_RATIO = MIN_RATIO, GOAL_RATIO

local TIRES = { "TireFrontLeft", "TireFrontRight", "TireRearLeft", "TireRearRight" }

local function try(f, default)
    local ok, r = pcall(f)
    if ok and r ~= nil then return r end
    return default
end

local function player0()
    local p = getSpecificPlayer and getSpecificPlayer(0)
    if p and not p:isDead() then return p end
    return nil
end

local function vname(veh) return try(function() return veh:getScript():getName() end, "vehicle") end

-- ---------- the numbers ----------

-- what the engine really has to move: the vehicle itself plus a trailer hitched behind it
local function pulledMass(veh)
    local towed = try(function() return veh:getVehicleTowing() end, nil)
    if not towed then return 0 end
    return try(function() return towed:getMass() end, 0)
end

function V.sheet(veh)
    local s = { name = vname(veh) }
    s.id = try(function() return veh:getId() end, -1)
    s.ownMass = try(function() return veh:getMass() end, 0)
    s.towedMass = pulledMass(veh)
    s.mass = s.ownMass + s.towedMass
    -- empty weight = the script's mass (Vehicles.lua reads it this way); getInitialMass is no vanilla Lua call,
    -- and a missing method in a pcall still logs a Java stack on 42.22
    s.baseMass = try(function() return veh:getScript():getMass() end, 0)
    s.power = try(function() return veh:getEnginePower() end, 0)
    s.scriptForce = try(function() return veh:getScript():getEngineForce() end, 0)
    s.quality = try(function() return veh:getEngineQuality() end, 0)
    s.loudness = try(function() return veh:getEngineLoudness() end, 0)
    s.maxSpeed = try(function() return veh:getMaxSpeed() end, 0)
    s.wheels = try(function() return veh:getScript():getWheelCount() end, 0)
    s.wheelIds = {}
    for i = 0, s.wheels - 1 do
        s.wheelIds[#s.wheelIds + 1] = try(function() return veh:getScript():getWheel(i):getId() end, "?")
    end
    s.tires = {}
    for _, id in ipairs(TIRES) do
        local part = try(function() return veh:getPartById(id) end, nil)
        if part then
            local item = try(function() return part:getInventoryItem() end, nil)
            local cond = try(function() return part:getCondition() end, -1)
            s.tires[#s.tires + 1] = id:gsub("^Tire", "") .. (item and (" " .. tostring(cond)) or " MISSING")
        end
    end
    local eng = try(function() return veh:getPartById("Engine") end, nil)
    s.engineCondition = eng and try(function() return eng:getCondition() end, -1) or -1
    s.ratio = (s.mass > 0) and (s.power / s.mass) or 0
    return s
end

local function fmt(n) return string.format("%d", math.floor((n or 0) + 0.5)) end

function V.describe(s)
    return string.format("sheet %s id=%s: mass=%s (empty %s%s) power=%s (script %s) %.1f/kg quality=%s engineCond=%s maxSpeed=%s wheels=%d [%s] tires: %s",
        s.name, tostring(s.id), fmt(s.mass), fmt(s.baseMass), s.towedMass > 0 and (", incl. trailer " .. fmt(s.towedMass)) or "",
        fmt(s.power), fmt(s.scriptForce), s.ratio,
        tostring(s.quality), tostring(s.engineCondition), fmt(s.maxSpeed), s.wheels, table.concat(s.wheelIds, ","),
        table.concat(s.tires, ", "))
end

-- ---------- the fix ----------
-- returns raised(bool), powerBefore, powerAfter
function V.boostIfWeak(veh)
    local mass = try(function() return veh:getMass() end, 0)
    if mass > 0 then mass = mass + pulledMass(veh) end
    local power = try(function() return veh:getEnginePower() end, 0)
    if mass <= 0 or power <= 0 then return false, power, power end   -- no engine installed: nothing to scale
    if power >= MIN_RATIO * mass then return false, power, power end
    local want = math.min(POWER_CAP, math.ceil(GOAL_RATIO * mass))
    if want <= power then return false, power, power end
    local quality = try(function() return veh:getEngineQuality() end, 100)
    local stored = try(function() return veh:getEngineLoudness() end, 0)
    local loud = math.floor(stored / LOUD_SCALE + 0.5)
    local ok = pcall(function() veh:setEngineFeature(quality, loud, want) end)
    if not ok then return false, power, power end
    return true, power, want
end

-- ---------- on getting in ----------

local S = { logged = {}, tick = 0, samples = 0, sampling = false }
V.state = S

local function drive_sample()
    S.tick = S.tick + 1
    if S.tick < SAMPLE_TICKS then return end
    S.tick = 0
    local p = player0()
    local veh = p and try(function() return p:getVehicle() end, nil)
    if not veh or try(function() return veh:getDriver() end, nil) ~= p or S.samples >= MAX_SAMPLES then
        V.stopSampling()
        return
    end
    S.samples = S.samples + 1
    print(string.format("%sdrive %s id=%s: speed=%.1f km/h rpm=%s gear=%s", TAG, vname(veh),
        tostring(try(function() return veh:getId() end, -1)),
        try(function() return veh:getCurrentSpeedKmHour() end, 0),
        fmt(try(function() return veh:getEngineSpeed() end, 0)),
        tostring(try(function() return veh:getTransmissionNumberLetter() end, "?"))))
end

function V.startSampling()
    S.tick, S.samples = 0, 0
    if S.sampling then return end
    S.sampling = true
    Events.OnTick.Add(drive_sample)
end

function V.stopSampling()
    if not S.sampling then return end
    S.sampling = false
    Events.OnTick.Remove(drive_sample)
end

-- the whole check on one vehicle; speak = say the result out loud
function V.check(player, veh, speak)
    if not veh then return nil end
    local s = V.sheet(veh)
    local key = tostring(s.id)
    local raised, before, after = V.boostIfWeak(veh)
    if not S.logged[key] or speak or raised then
        S.logged[key] = true
        print(TAG .. V.describe(s))
        if raised then print(string.format("%sboost %s id=%s: engine power %s -> %s (was %.1f/kg, now %.1f/kg)", TAG, s.name, key,
            fmt(before), fmt(after), s.ratio, s.mass > 0 and after / s.mass or 0)) end
    end
    if speak and player then
        local msg
        if raised then
            msg = string.format("%s: %s kg, engine was weak (%.1f per kg). Raised it to %.1f per kg.", s.name, fmt(s.mass), s.ratio, after / s.mass)
        elseif s.power <= 0 then
            msg = string.format("%s: no engine installed.", s.name)
        else
            msg = string.format("%s: %s kg, engine power %s (%.1f per kg) is fine.", s.name, fmt(s.mass), fmt(s.power), s.ratio)
        end
        pcall(function() player:Say(msg) end)
    end
    return s, raised
end

-- getting in, moving seats (OnSwitchVehicleSeat, ISSwitchVehicleSeat:complete) and the waypoint re-seat all
-- come here: in the driver's seat the vehicle is checked and the drive log starts; any other seat stops it.
function V.onSeat(character)
    local p = player0()
    if not p or character ~= p then return end
    local veh = try(function() return p:getVehicle() end, nil)
    if not veh then return end
    if try(function() return veh:getDriver() end, nil) ~= p then V.stopSampling(); return end
    V.check(p, veh, false)
    V.startSampling()
end

local function onExitVehicle(character)
    if character == player0() then V.stopSampling() end
end

-- the vehicle you are in, or the nearest one you could interact with
function V.nearestVehicle(player)
    local veh = try(function() return player:getVehicle() end, nil)
    if veh then return veh end
    return try(function() return ISVehicleMenu.getVehicleToInteractWith(player) end, nil)
end

function V.checkNearest(player)
    player = player or player0()
    if not player then return false end
    local veh = V.nearestVehicle(player)
    if not veh then
        pcall(function() player:Say("No vehicle here to check.") end)
        return false
    end
    V.check(player, veh, true)
    return true
end

Events.OnEnterVehicle.Add(V.onSeat)
Events.OnSwitchVehicleSeat.Add(V.onSeat)
Events.OnExitVehicle.Add(onExitVehicle)

Events.OnFillWorldObjectContextMenu.Add(function(playerNum, context, worldobjects, test)
    if test then return end
    local p = getSpecificPlayer(playerNum)
    if not p or p:isDead() then return end
    if not V.nearestVehicle(p) then return end
    context:addOption("Empire: Check vehicle (weight, engine power)", p, V.checkNearest)
end)

print("[EmpireQoL] Vehicle check loaded: logs a vehicle's real numbers when you drive it and lifts a too-weak engine")
