-- Mock test for 31_BaseCache.lua (29 Nov 2026): what the base index counts, when it rebuilds, which transfers mark it stale.
-- Engine calls mocked with the shapes vanilla uses: IsoObject:getContainerCount/getContainerByIndex (ISMoveableSpriteProps),
-- ISInventoryTransferAction self.srcContainer / self.destContainer (client/TimedActions/ISInventoryTransferAction.lua).
-- Run: node tests/chores/runner.js EmpireQoL/42/media/lua/client/31_BaseCache.lua tests/chores/basecache_test.lua
local handlers = {}
Events = setmetatable({}, {__index = function(t, name)
  local e = {Add = function(f) handlers[name] = handlers[name] or {}; table.insert(handlers[name], f) end, Remove = function() end}
  rawset(t, name, e); return e end})
local function fire(name, ...) for _, h in ipairs(handlers[name] or {}) do h(...) end end
local NOW = 100000
function getTimestampMs() return NOW end
HaloTextHelper = {addTextWithArrow = function() end, getColorWhite = function() end, getColorGreen = function() end}
function instanceof(o, cls) return type(o) == "table" and o.kind == cls end

local P = {kind = "IsoGameCharacter", x = 10, y = 10, z = 0}
function P:getCurrentSquare() return {getX = function() return P.x end, getY = function() return P.y end, getZ = function() return P.z end} end
function P:getSquare() return self:getCurrentSquare() end
function P:isDead() return false end
function getSpecificPlayer() return P end

local BASE = {name = "Main", x1 = 0, x2 = 20, y1 = 0, y2 = 20, zmin = 0, zmax = 0}
local inBase = true
EmpireBases = {
  FLOOR_SPREAD = 2, BASEMENT_REACH = 6,
  activeBase = function() return inBase and BASE or nil end,
  -- the sorter's sweep box: the painted base, 6 floors down, 2 up
  scanBounds = function() if not inBase then return nil end return 0, 20, 0, 20, -6, 2, BASE end,
}

-- world
local squares, gridCalls = {}, 0
local function key(x, y, z) return x .. "," .. y .. "," .. z end
local function sq(x, y, z)
  local k = key(x, y, z)
  if not squares[k] then
    local s = {x = x, y = y, z = z, objs = {}}
    function s:getX() return self.x end function s:getY() return self.y end function s:getZ() return self.z end
    function s:getObjects() local o = self.objs; return {size = function() return #o end, get = function(_, i) return o[i + 1] end} end
    squares[k] = s
  end
  return squares[k]
end
function getCell() return {getGridSquare = function(_, x, y, z) gridCalls = gridCalls + 1; return squares[key(x, y, z)] end} end

local function item(ft) return {getFullType = function() return ft end, getType = function() return ft end} end
local function container(name, parent)
  local c = {name = name, list = {}, parent = parent}
  function c:getItems() local l = self.list; return {size = function() return #l end, get = function(_, i) return l[i + 1] end} end
  function c:getParent() return self.parent end
  function c:add(ft, n) for _ = 1, n or 1 do self.list[#self.list + 1] = item(ft) end return self end
  return c
end
-- a world object holding one or more containers (a fridge: fridge + freezer)
local function object(x, y, z, names)
  local o = {kind = "IsoObject", conts = {}, square = sq(x, y, z)}
  function o:getSquare() return self.square end
  function o:getContainerCount() return #self.conts end
  function o:getContainerByIndex(i) return self.conts[i + 1] end
  function o:getContainer() return self.conts[1] end
  for _, nm in ipairs(names) do o.conts[#o.conts + 1] = container(nm, o) end
  table.insert(o.square.objs, o)
  return o
end

local transferred = 0
ISInventoryTransferAction = {perform = function(self) transferred = transferred + 1 end}

assert(load(SRC, "31_BaseCache"))()
fire("OnGameStart")
local C = EmpireBaseCache
C.DEBUG = false
local n, fails = 0, 0
local function expect(name, c) n = n + 1; if c then print("PASS " .. name) else fails = fails + 1; print("FAIL " .. name) end end
local function transfer(src, dest, ft) ISInventoryTransferAction.perform({srcContainer = src, destContainer = dest, item = item(ft or "Base.Nails")}) end

-- 1. what a build counts
local fridge = object(5, 5, 0, {"fridge", "freezer"})
fridge.conts[1]:add("Base.Milk", 2); fridge.conts[2]:add("Base.Peas", 1)
local crate = object(6, 5, 0, {"crate"}); crate.conts[1]:add("Base.Nails", 3)
local cellar = object(7, 7, -1, {"crate"}); cellar.conts[1]:add("Base.Bolts", 1)
local outside = object(40, 40, 0, {"crate"}); outside.conts[1]:add("Base.Nails", 9)
expect("a fridge's freezer counts (every container of an object)", C.count("Base.Milk") == 2 and C.count("Base.Peas") == 1)
expect("a basement box within BASEMENT_REACH counts, like the sorter sees it", C.count("Base.Bolts") == 1)
expect("a box outside the base does not", C.count("Base.Nails") == 3)

-- 2. transfers that do not touch the base leave the index alone
local builds = C._rebuilds
local inv = container("inventory", P)
NOW = NOW + 5000
transfer(outside.conts[1], inv)
C.get()
expect("looting a box outside the base: no rebuild", C._rebuilds == builds)
local bag = container("bag", P)
transfer(inv, bag); C.get()
expect("bag-to-bag inside his own inventory: no rebuild", C._rebuilds == builds)
local truck = container("trunk", {kind = "BaseVehicle", getSquare = function() return sq(5, 6, 0) end})
transfer(truck, inv); C.get()
expect("a truck parked inside the base is not a base box: no rebuild", C._rebuilds == builds)

-- 3. transfers that do touch it mark it stale (once), debounced
transfer(inv, crate.conts[1]); C.get()
expect("putting something in a base box: one rebuild on the next read", C._rebuilds == builds + 1)
transfer(inv, crate.conts[1]); C.get()
expect("a second move inside the debounce window: no second rebuild yet", C._rebuilds == builds + 1)
NOW = NOW + 3000; C.get()
expect("after the debounce: rebuilt", C._rebuilds == builds + 2)
local newCrate = object(8, 8, 0, {"crate"})
NOW = NOW + 3000
transfer(inv, newCrate.conts[1]); C.get()
expect("a crate built since the last sweep (inside the box) counts as base", C._rebuilds == builds + 3)
NOW = NOW + 3000
transfer(inv, crate.conts[1], "Base.Bullets9mm"); C.get()
expect("ammo moves still never invalidate", C._rebuilds == builds + 3)
expect("the original transfer always runs", transferred == 7)

-- 4. an empty base is retried, but not on every read
for k in pairs(squares) do squares[k].objs = {} end
C.invalidate(); NOW = NOW + 3000; C.get()
local b0, g0 = C._rebuilds, gridCalls
for _ = 1, 5 do C.get() end
expect("no boxes in the base: five reads in a row do not re-sweep five times", C._rebuilds == b0 and gridCalls == g0)
NOW = NOW + 3000; C.get()
expect("an empty index is retried after the debounce", C._rebuilds == b0 + 1)

-- 5. REACH (30 Nov 2026, King building outer walls): within EmpireBases.REACH outside the base, getNear() hands the
-- base's boxes that are still loaded; inside it is get(); an index built from outside is rebuilt once read from inside.
for k in pairs(squares) do squares[k] = nil end
local f2 = object(5, 5, 0, {"fridge"}); f2.conts[1]:add("Base.Milk", 1)
local c2 = object(18, 18, 0, {"crate"}); c2.conts[1]:add("Base.Plank", 40)
local cel2 = object(7, 7, -1, {"crate"}); cel2.conts[1]:add("Base.Bolts", 1)
local near = false
EmpireBases.nearBase = function() if inBase then return BASE, false end if near then return BASE, true end return nil end
inBase = true; NOW = NOW + 400000
local gi = C.getNear(true)
expect("inside the base getNear is get (no outside flag)", gi and gi.outside == nil and #gi.containers == 3)
inBase = false; near = true; P.x, P.y = 50, 10; NOW = NOW + 400000
local go = C.getNear(true)
expect("within the reach outside: the base's boxes, the basement too (same floors as from inside)",
  go and go.outside == true and #go.containers == 3)
local rb = C._rebuilds
squares[key(18, 18, 0)] = nil   -- the far crate's chunk unloads
NOW = NOW + 3001
local go2 = C.getNear()
local hasFar = false
for _, c in ipairs(go2.containers) do if c == c2.conts[1] then hasFar = true end end
expect("a box whose square the game unloaded is left out", #go2.containers == 2 and not hasFar and C._rebuilds == rb)
expect("live(): loaded box yes, unloaded no", C.live(f2.conts[1]) == true and C.live(c2.conts[1]) == false)
local pk = C.peekNear()
expect("peekNear: the last index, live boxes only, no rebuild", pk and #pk.containers == 2 and C._rebuilds == rb)
NOW = NOW + 30001; C.getNear()
expect("an index built from outside is refreshed after 30 s when read from outside", C._rebuilds == rb + 1)
inBase = true; near = false; P.x, P.y = 10, 10
C.get()
expect("read from inside after an outside build: rebuilt at once (the far side may not have been loaded)", C._rebuilds == rb + 2)
C.get()
expect("then read normally", C._rebuilds == rb + 2)
inBase = false; P.x, P.y = 200, 10
expect("past the reach: nothing", C.getNear() == nil)
inBase = true; P.x, P.y = 10, 10

print(string.format("%d checks, %d failed", n, fails))
if fails > 0 then error(fails .. " checks failed") end
