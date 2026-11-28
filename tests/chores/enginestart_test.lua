-- Mock test for EmpireLoot.lua (29 Nov 2026): the auto engine start only starts what vanilla would let him start.
-- Gate mocked from vanilla 42.22.2 ISVehicleMenu (radial "Start engine": isEngineWorking, VehicleEasyUse, haveThisKeyId,
-- isKeysInIgnition, isHotwired) and ISStartVehicleEngine:complete (tryStartEngine(haveKey)).
-- Run: node tests/chores/runner.js EmpireLoot/42/media/lua/client/EmpireLoot.lua tests/chores/enginestart_test.lua
local handlers = {}
Events = setmetatable({}, {__index = function(t, name)
  local e = {Add = function(f) handlers[name] = handlers[name] or {}; table.insert(handlers[name], f) end,
             Remove = function(f) for i, h in ipairs(handlers[name] or {}) do if h == f then table.remove(handlers[name], i); return end end end}
  rawset(t, name, e); return e end})
local function fire(name, ...) for _, h in ipairs({table.unpack(handlers[name] or {})}) do h(...) end end
local function count(name) return #(handlers[name] or {}) end
SandboxVars = {VehicleEasyUse = false}
local halos, starts = {}, 0
HaloTextHelper = {addTextWithArrow = function(_, m) halos[#halos + 1] = m end, getColorWhite = function() end}
ISVehicleMenu = {onStartEngine = function() starts = starts + 1 end}

local car = {working = true, charge = 0.8, hot = false, ign = false, key = 7, running = false}
function car:isDriver(p) return true end
function car:isEngineRunning() return self.running end
function car:isEngineStarted() return false end
function car:isEngineWorking() return self.working end
function car:getBatteryCharge() return self.charge end
function car:isHotwired() return self.hot end
function car:isKeysInIgnition() return self.ign end
function car:getKeyId() return self.key end
local P = {keys = {}}
function P:getPlayerNum() return 0 end
function P:getVehicle() return car end
function P:getInventory() local k = self.keys; return {haveThisKeyId = function(_, id) return k[id] == true end} end

assert(load(SRC, "EmpireLoot"))()
local n, fails = 0, 0
local function expect(name, c) n = n + 1; if c then print("PASS " .. name) else fails = fails + 1; print("FAIL " .. name) end end
local function enter() starts, halos = 0, {}; fire("OnEnterVehicle", P); fire("OnTick") end

enter()
expect("no key, not hotwired: no start and no 'Engine on' halo", starts == 0 and #halos == 0)
expect("the one-tick handler removed itself", count("OnTick") == 0)
P.keys[7] = true
enter()
expect("his key on him: it starts and says so", starts == 1 and halos[1] == "Starting engine")
car.charge = 0
enter()
expect("dead battery: no start", starts == 0 and #halos == 0)
car.charge = 0.8; car.working = false
enter()
expect("broken engine: no start", starts == 0)
car.working = true; P.keys = {}; car.hot = true
enter()
expect("hotwired: starts without a key", starts == 1)
car.hot = false; car.ign = true
enter()
expect("key left in the ignition: starts", starts == 1)
car.ign = false; SandboxVars.VehicleEasyUse = true
enter()
expect("easy use on: starts without a key", starts == 1)
car.running = true
enter()
expect("already running: nothing", starts == 0)

print(string.format("%d checks, %d failed", n, fails))
if fails > 0 then error(fails .. " checks failed") end
