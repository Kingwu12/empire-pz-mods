-- Mock test for 51_BanditCarParts.lua (29 Nov 2026): NPC gunfire no longer damages or deletes car parts.
-- The mock ManageLineOfFire copies the shape of Bandits' car branch: it reads BanditUtils.VehicleParts on every call
-- and only touches the car behind `if vp[partRandom]`.
-- Run: node tests/chores/runner.js EmpireQoL/42/media/lua/client/51_BanditCarParts.lua tests/chores/banditcars_test.lua
local handlers = {}
Events = setmetatable({}, {__index = function(t, name)
  local e = {Add = function(f) handlers[name] = handlers[name] or {}; table.insert(handlers[name], f) end}
  rawset(t, name, e); return e end})
local function fire(name, ...) for _, h in ipairs(handlers[name] or {}) do h(...) end end
local lines = {}
local realprint = print
function print(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end; lines[#lines + 1] = table.concat(t, " ") end
local n, fails = 0, 0
local function isEmpty(t) for _ in pairs(t) do return false end return true end   -- the game has no next()
local function expect(name, c) n = n + 1; if c then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name) end end

-- a car whose rear door is at 5%: one Bandits hit (dmg 10) would delete it
local door = { cond = 5, item = "Base.RearCarDoor1" }
local car = { getPartById = function(_, id) if id == "DoorRearLeft" then return door end; return nil end }
local function shotThroughCar()
  local vp = BanditUtils.VehicleParts
  local partRandom = 16
  if vp[partRandom] then
    local part = car:getPartById(vp[partRandom].name)
    if part and part.item then
      part.cond = part.cond - vp[partRandom].dmg
      if part.cond <= 0 then part.item = nil end
      return false   -- the car stopped the bullet
    end
  end
  return true
end

-- 1. Bandits not installed: nothing happens, no error ---------------------------------------------
BanditUtils = nil
assert(load(SRC, "banditcars"))()
expect("no Bandits: loads quietly", #lines == 0)

-- 2. Bandits loaded before us (shared loads before client) -----------------------------------------
BanditUtils = { VehicleParts = {} }
for i = 0, 20 do BanditUtils.VehicleParts[i] = { name = "Part" .. i, dmg = 10 } end
BanditUtils.VehicleParts[16] = { name = "DoorRearLeft", dmg = 10 }
lines = {}
assert(load(SRC, "banditcars"))()
expect("the part table is emptied at load", isEmpty(BanditUtils.VehicleParts))
expect("one line names it", #lines == 1 and lines[1]:find("21 part kinds off", 1, true) ~= nil)
local passed = shotThroughCar()
expect("an NPC shot through the car leaves the door on and its condition alone", door.item ~= nil and door.cond == 5)
expect("the bullet passes the car", passed == true)

-- 3. OnGameStart again: already empty, quiet -------------------------------------------------------
lines = {}
fire("OnGameStart")
expect("game start with the table already empty prints nothing", #lines == 0)

-- 4. NPC Crew's per-shot wrapper puts back what it found: ours stays empty --------------------------
local saved = BanditUtils.VehicleParts
BanditUtils.VehicleParts = {}
shotThroughCar()
BanditUtils.VehicleParts = saved
expect("after NPC Crew's swap the table is still empty", isEmpty(BanditUtils.VehicleParts))

-- 5. something refills the table later (a Bandits reload): game start empties it again --------------
BanditUtils.VehicleParts = { [16] = { name = "DoorRearLeft", dmg = 10 } }
fire("OnGameStart")
expect("a refilled table is emptied again at game start", isEmpty(BanditUtils.VehicleParts))

-- 6. tyre theft off: Bandits' vehicle sabotage switch is turned off and saved, once -------------------
local setCalls = {}
local opt = { setValue = function(_, v) setCalls[#setCalls + 1] = "setValue:" .. tostring(v) end }
function getSandboxOptions()
  return { getOptionByName = function(_, name) setCalls[#setCalls + 1] = name; return opt end,
           set = function(_, name, v) setCalls[#setCalls + 1] = "set:" .. name .. "=" .. tostring(v) end,
           toLua = function() setCalls[#setCalls + 1] = "toLua" end }
end
SandboxVars = { Bandits = { General_SabotageVehicles = true } }
lines = {}
fire("OnGameStart")
expect("tyre theft switch turned off", SandboxVars.Bandits.General_SabotageVehicles == false)
expect("saved the way the sandbox panel saves it", table.concat(setCalls, ",") ==
  "Bandits.General_SabotageVehicles,setValue:false,set:Bandits.General_SabotageVehicles=false,toLua")
expect("one line says so", #lines == 1 and lines[1]:find("tyre theft", 1, true) ~= nil)
setCalls, lines = {}, {}
fire("OnGameStart")
expect("next game start: already off, nothing touched", #setCalls == 0 and #lines == 0)
SandboxVars = {}
fire("OnGameStart")
expect("no Bandits sandbox: nothing happens", #setCalls == 0)

realprint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then os.exit(1) end
