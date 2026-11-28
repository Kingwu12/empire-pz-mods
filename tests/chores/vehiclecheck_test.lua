-- Mock test for 42_VehicleCheck.lua (28 Nov 2026): vehicle numbers log, weak-engine boost, drive samples.
-- Run: node tests/chores/runner.js EmpireQoL/42/media/lua/client/42_VehicleCheck.lua tests/chores/vehiclecheck_test.lua
local handlers = {}
Events = setmetatable({}, {__index = function(t, name)
  local e = {Add = function(f) handlers[name] = handlers[name] or {}; table.insert(handlers[name], f) end,
             Remove = function(f) for i, h in ipairs(handlers[name] or {}) do if h == f then table.remove(handlers[name], i); return end end end}
  rawset(t, name, e); return e end})
local function fire(name, ...) for _, h in ipairs({table.unpack(handlers[name] or {})}) do h(...) end end
local function count(name) return #(handlers[name] or {}) end

local lines = {}
local realprint = print
function print(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end; lines[#lines + 1] = table.concat(t, " ") end
local function logged(pat) local n = 0; for _, l in ipairs(lines) do if l:find(pat, 1, true) then n = n + 1 end end; return n end

local said = {}
local P = {}
function P:isDead() return false end
function P:Say(m) said[#said + 1] = m end
function P:getVehicle() return P.veh end
function getSpecificPlayer() return P end

local function mkVeh(o)
  local v = {features = nil}
  local parts = {Engine = {cond = o.engCond or 80}, TireFrontLeft = {cond = 90, item = true}, TireFrontRight = {cond = 70, item = true},
                 TireRearLeft = {cond = 60, item = true}, TireRearRight = {cond = 0, item = false}}
  function v:getMass() return o.mass end
  function v:getVehicleTowing() return o.towing end
  function v:getEnginePower() return o.power end
  function v:getEngineQuality() return o.quality or 70 end
  function v:getEngineLoudness() return o.loud or 42 end
  function v:getMaxSpeed() return 55 end
  function v:getId() return o.id or 248 end
  function v:getDriver() return o.driver end
  function v:getCurrentSpeedKmHour() return o.speed or 12.5 end
  function v:getEngineSpeed() return 3200 end
  function v:getTransmissionNumberLetter() return "2" end
  function v:getScript()
    return {getName = function() return "Tatra815" end, getMass = function() return 1000 end, getEngineForce = function() return 8500 end, getWheelCount = function() return 4 end,
            getWheel = function(_, i) return {getId = function() return ({"FrontLeft", "FrontRight", "RearLeft", "RearRight"})[i + 1] end} end}
  end
  function v:getPartById(id)
    local p = parts[id]; if not p then return nil end
    return {getCondition = function() return p.cond end, getInventoryItem = function() return p.item ~= false and {} or nil end}
  end
  function v:setEngineFeature(q, l, p) o.power = p; v.features = {q, l, p} end
  return v
end

assert(load(SRC, "vehiclecheck"))()
local V = EmpireVehicleCheck
lines = {}
local n, fails = 0, 0
local function expect(name, c) n = n + 1; if c then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name) end end

-- 1. a heavy truck with an engine sized for 1000 kg: logged once, boosted
local o3 = {mass = 3200, power = 8500, driver = P}
local truck = mkVeh(o3); P.veh = truck
fire("OnEnterVehicle", P)
expect("sheet line logged on entering as driver", logged("[EmpireVehicle] sheet Tatra815 id=248") == 1)
expect("sheet names the mass, the power and the four wheels", lines[1]:find("mass=3200", 1, true) and lines[1]:find("power=8500", 1, true)
  and lines[1]:find("wheels=4 [FrontLeft,FrontRight,RearLeft,RearRight]", 1, true))
expect("sheet flags a missing tire", lines[1]:find("RearRight MISSING", 1, true) and lines[1]:find("FrontLeft 90", 1, true))
expect("8500 on 3200 kg is 2.7 per kg: not weak, not touched", truck.features == nil)

-- 2. truly weak: 8500 on 4200 kg is 2.0 per kg
local o4 = {mass = 4200, power = 8500, driver = P, id = 301, loud = 43, quality = 66}
local weak = mkVeh(o4); P.veh = weak
lines = {}
fire("OnEnterVehicle", P)
expect("weak engine raised to 3.8 per kg", weak.features and weak.features[3] == math.ceil(3.8 * 4200))
expect("quality kept, loudness un-scaled so the game's own 0.37 factor lands back on the same value",
  weak.features and weak.features[1] == 66 and weak.features[2] == math.floor(43 / 0.37037036 + 0.5))
expect("boost line logged", logged("[EmpireVehicle] boost Tatra815 id=301: engine power 8500 -> 15960") == 1)

-- 3. never lowers, and a second boost does not repeat once strong enough
lines = {}
fire("OnExitVehicle", P); fire("OnEnterVehicle", P)
expect("second entry: no second boost", weak.features[3] == 15960 and logged("boost") == 0)
expect("second entry: sheet not logged twice", logged("sheet") == 0)
o4.mass = 7000; lines = {}
fire("OnEnterVehicle", P)
expect("loaded up to 7000 kg (2.3 per kg now): boosted again", weak.features[3] == math.ceil(3.8 * 7000) and logged("boost") == 1)
o4.mass = 2000; o4.power = 30000
local before = weak.features[3]
fire("OnEnterVehicle", P)
expect("lighter again: power is never lowered", weak.features[3] == before)

-- 4. a strong car is left alone; a passenger or another character is ignored
local o5 = {mass = 800, power = 3700, driver = P, id = 9}
local van = mkVeh(o5); P.veh = van
fire("OnEnterVehicle", P)
expect("vanilla van (4.6 per kg) is not touched", van.features == nil)
local o6 = {mass = 5000, power = 3000, driver = {}, id = 10}
local pass = mkVeh(o6); P.veh = pass
fire("OnEnterVehicle", P)
expect("passenger seat: nothing happens", pass.features == nil)
fire("OnEnterVehicle", {})
expect("another character getting in is ignored", pass.features == nil)

-- 5. drive samples: 2 s apart, capped, removed on exit
local o7 = {mass = 3000, power = 12000, driver = P, id = 77, speed = 31.4}
local car = mkVeh(o7); P.veh = car
lines = {}
fire("OnEnterVehicle", P)
expect("driving: sampler attached to OnTick", count("OnTick") == 1)
for _ = 1, 120 * 3 do fire("OnTick") end
expect("three samples after 6 seconds", logged("[EmpireVehicle] drive Tatra815 id=77: speed=31.4 km/h rpm=3200 gear=2") == 3)
for _ = 1, 120 * 60 do fire("OnTick") end
expect("never more than 40 samples per drive", logged("] drive ") == 40)
expect("sampler removes itself after the cap", count("OnTick") == 0)
fire("OnEnterVehicle", P); expect("getting in again starts a fresh drive", count("OnTick") == 1)
fire("OnExitVehicle", P)
expect("leaving the vehicle removes the sampler", count("OnTick") == 0)
fire("OnEnterVehicle", P); P.veh = nil
for _ = 1, 120 do fire("OnTick") end
expect("sampler stops when the player is no longer in a vehicle", count("OnTick") == 0)

-- 5b. a trailer hitched behind counts toward the load
local o9 = {mass = 1000, power = 8000, driver = P, id = 88, towing = {getMass = function() return 3500 end}}
local semi = mkVeh(o9); P.veh = semi
lines = {}
fire("OnEnterVehicle", P)
expect("tractor alone is 8.0/kg but with a 3500 kg trailer it is 1.8/kg: boosted for the whole load", semi.features and semi.features[3] == math.ceil(3.8 * 4500))
expect("sheet says the trailer is included", lines[1] and lines[1]:find("incl. trailer 3500", 1, true))
local o10 = {mass = 1000, power = 8000, driver = P, id = 89, towing = {getMass = function() return 500 end}}
local semi2 = mkVeh(o10); P.veh = semi2
fire("OnEnterVehicle", P)
expect("light trailer: 8000 on 1500 kg is fine, not touched", semi2.features == nil)
fire("OnExitVehicle", P)

-- 6. right-click and the button entry
ISVehicleMenu = {getVehicleToInteractWith = function() return nil end}
local ctx = {opts = {}}
function ctx:addOption(label, target, fn) self.opts[#self.opts + 1] = {label = label, target = target, fn = fn} end
P.veh = nil
fire("OnFillWorldObjectContextMenu", 0, ctx, {}, false)
expect("no vehicle near: no right-click entry", #ctx.opts == 0)
local o8 = {mass = 4200, power = 8500, driver = nil, id = 55}
local parked = mkVeh(o8)
ISVehicleMenu.getVehicleToInteractWith = function() return parked end
fire("OnFillWorldObjectContextMenu", 0, ctx, {}, false)
expect("vehicle near: right-click entry present", #ctx.opts == 1 and ctx.opts[1].label:find("Check vehicle", 1, true))
said = {}
ctx.opts[1].fn(ctx.opts[1].target)
expect("check says it out loud and boosts a weak parked vehicle", #said == 1 and said[1]:find("Raised it to", 1, true) and parked.features ~= nil)
said = {}
V.checkNearest(P)
expect("second check says it is fine", said[1] and said[1]:find("is fine", 1, true))
ISVehicleMenu.getVehicleToInteractWith = function() return nil end
said = {}
V.checkNearest(P)
expect("no vehicle: says so", said[1] == "No vehicle here to check.")

-- 8. moving seats (29 Nov 2026): OnSwitchVehicleSeat, fired by ISSwitchVehicleSeat:complete
local o11 = {mass = 4000, power = 8000, driver = nil, id = 91}
local swap = mkVeh(o11); P.veh = swap
lines = {}
fire("OnEnterVehicle", P)
expect("getting in as a passenger checks nothing", #lines == 0 and count("OnTick") == 0)
o11.driver = P
fire("OnSwitchVehicleSeat", P)
expect("moving into the driver's seat runs the check and starts the drive log", swap.features ~= nil and count("OnTick") == 1)
expect("the empty weight comes from the vehicle script (getInitialMass is no vanilla Lua call)", lines[1] and lines[1]:find("(empty 1000", 1, true))
o11.driver = nil
fire("OnSwitchVehicleSeat", P)
expect("moving out of the driver's seat stops the drive log", count("OnTick") == 0)
o11.driver = P
V.onSeat(P)
expect("the waypoint re-seat entry point checks too", count("OnTick") == 1)
fire("OnExitVehicle", P)

-- 7. a vehicle with broken getters never throws
local bad = {getId = function() error("boom") end, getScript = function() error("boom") end}
local ok = pcall(function() return V.check(P, bad, true) end)
expect("a vehicle that errors on every getter does not throw", ok)

realprint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then os.exit(1) end
