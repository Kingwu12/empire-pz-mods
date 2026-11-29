-- Mock test for 40_RoofPlumbing.lua (29 Nov 2026): which roof tanks a sink sees, what a pump beat moves, what it costs.
-- Engine calls mocked with the shapes vanilla 42.22.2 uses: props:has("IsWaterCollector") (ISMoveableSpriteProps:98),
-- obj:hasModData() (ISUnbarricadeAction), isoObject:getFluidAmount / addFluid(FluidType, n) / emptyFluid / isTaintedWater
-- (SRainBarrelSystem, ISEmptyRainBarrelAction, ISWorldObjectContextMenu).
-- Run: node tests/chores/runner.js EmpireQoL/42/media/lua/client/40_RoofPlumbing.lua tests/chores/roofplumbing_test.lua
local handlers = {}
Events = setmetatable({}, {__index = function(t, name)
  local e = {Add = function(f) handlers[name] = handlers[name] or {}; table.insert(handlers[name], f) end, Remove = function() end}
  rawset(t, name, e); return e end})
local function fire(name, ...) for _, h in ipairs(handlers[name] or {}) do h(...) end end
FluidType = {Water = "Water", TaintedWater = "TaintedWater"}
IsoFlagType = {waterPiped = "waterPiped"}
ItemTag = {PIPE_WRENCH = "PIPE_WRENCH"}
local store = {}
ModData = {getOrCreate = function(k) store[k] = store[k] or {}; return store[k] end}
ISBaseTimedAction = {derive = function(self, name) return {} end, new = function(cls, ch) return setmetatable({}, {__index = cls}) end}
local P = {}
function P:getInventory() return {containsTypeRecurse = function() return true end, getFirstTypeRecurse = function() return {} end} end
function getSpecificPlayer() return P end

local squares, gridCalls, mdMade = {}, 0, 0
local function key(x, y, z) return x .. "," .. y .. "," .. z end
function getCell() return {getGridSquare = function(_, x, y, z) gridCalls = gridCalls + 1; return squares[key(x, y, z)] end} end
local function sq(x, y, z)
  local k = key(x, y, z)
  if not squares[k] then
    local s = {x = x, y = y, z = z, objs = {}}
    function s:getX() return self.x end function s:getY() return self.y end function s:getZ() return self.z end
    function s:getBuilding() return nil end
    function s:getObjects() local o = self.objs; return {size = function() return #o end, get = function(_, i) return o[i + 1] end} end
    squares[k] = s
  end
  return squares[k]
end
local function object(x, y, z, flags, fluid)
  local o = {flags = flags or {}, sq = sq(x, y, z), amount = fluid and fluid.amount or 0, cap = fluid and fluid.cap or 0,
             kind = fluid and fluid.kind or nil, md = nil, adds = {}}
  function o:getSquare() return self.sq end
  function o:getProperties() local f = self.flags; return {has = function(_, k) return f[k] == true end} end
  function o:hasModData() return self.md ~= nil end
  function o:getModData() if not self.md then self.md = {}; mdMade = mdMade + 1 end return self.md end
  function o:transmitModData() end
  function o:getFluidAmount() return self.amount end
  function o:isTaintedWater() return self.kind == "TaintedWater" end
  function o:emptyFluid() self.amount = 0; self.kind = nil end
  function o:addFluid(kind, n)
    local room = self.cap - self.amount; local add = math.min(room, n)
    if add > 0 then self.amount = self.amount + add; self.kind = (self.kind == "TaintedWater" or kind == "TaintedWater") and "TaintedWater" or kind end
    self.adds[#self.adds + 1] = kind
  end
  table.insert(o.sq.objs, o)
  return o
end

assert(load(SRC, "40_RoofPlumbing"))()
local n, fails = 0, 0
local function expect(name, c) n = n + 1; if c then print("PASS " .. name) else fails = fails + 1; print("FAIL " .. name) end end
local function rightClick(objs)
  local ctx = {opts = {}}
  function ctx:addOption(label) self.opts[#self.opts + 1] = label end
  fire("OnFillWorldObjectContextMenu", 0, ctx, objs, false)
  return ctx.opts
end

-- a kitchen sink on the ground floor, clutter around it, a 42.22 rain collector two floors up (tile property, no modData)
local sink = object(5, 5, 0, {waterPiped = true}, {amount = 0, cap = 20})
for i = 1, 6 do object(4 + i, 7, 0) end
local tank = object(6, 6, 2, {IsWaterCollector = true}, {amount = 100, cap = 400, kind = "Water"})
mdMade = 0
local opts = rightClick({sink})
expect("a 42.22 rain collector (IsWaterCollector tile, no modData) upstairs offers the connect option",
  opts[1] == "Empire: Connect to roof tanks")
expect("the right-click gives no other object a modData table", mdMade == 0)

-- connect it, then a pump beat
ISEmpireRoofConnect.complete({sink = sink})
fire("EveryTenMinutes")
expect("a beat fills the sink to its buffer", sink.amount == 20)
expect("the tank drains by exactly what landed", tank.amount == 80)
expect("a clean tank stays clean after it is drained (it was re-filled as tainted water)", tank.kind == "Water")
expect("clean tanks give the sink clean water", sink.adds[1] == "Water")

-- rain fell: the tank is tainted now, the sink is used
tank.kind = "TaintedWater"
sink.amount = 5
gridCalls = 0
fire("EveryTenMinutes")
expect("rain water reaches the sink tainted", sink.adds[2] == "TaintedWater" and tank.kind == "TaintedWater")
expect("the next beats reuse the tanks found (only the sink square, no walk of the upper floors)", gridCalls == 1)
local beats = 0
repeat sink.amount = 0; gridCalls = 0; fire("EveryTenMinutes"); beats = beats + 1 until gridCalls > 1 or beats > 10
expect("the upper floors are walked again within a game hour", beats <= 6 and gridCalls > 1)

-- the tank is picked up: the next beat looks again instead of draining a tank that is gone
tank.sq.objs = {}; tank.sq = nil
local tank2 = object(7, 6, 1, {IsWaterCollector = true}, {amount = 50, cap = 400, kind = "TaintedWater"})
sink.amount = 0
fire("EveryTenMinutes")
expect("a tank that was picked up is dropped at once and the new one is used", tank2.amount == 30 and sink.amount == 20)

-- the sink is removed: it leaves the registry
sink.sq.objs = {}
fire("EveryTenMinutes")
local left = 0; for _ in pairs(store.EmpireRoofSinks) do left = left + 1 end
expect("a removed sink leaves the registry", left == 0)

print(string.format("%d checks, %d failed", n, fails))
if fails > 0 then error(fails .. " checks failed") end
