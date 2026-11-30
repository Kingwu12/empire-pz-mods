-- Mock test for 66_KingsBed.lua (30 Nov 2026): the bed King sleeps in or marks is his, and the crew keeps off it.
-- The crew mod below copies what 66 depends on in NPC Crew v3.14.93 (Workshop 3800132623): Base.P.bed (a chair is not a
-- bed), Base.Classify (r.bed, bedGrid, bedOrigin), the scan filing beds through Base.Classify, Base.Resolve (the hand-set
-- bed first unless skipped, then the scanned beds not skipped), Base.Forget, Interact.ClearSpot and BeaconRegistry.Sites.
-- Run: node tests/chores/runner.js EmpireQoL/42/media/lua/client/66_KingsBed.lua tests/chores/kingsbed_test.lua
local handlers = {}
Events = setmetatable({}, {__index = function(t, name)
  local e = {Add = function(f) handlers[name] = handlers[name] or {}; table.insert(handlers[name], f) end}
  rawset(t, name, e); return e end})
local function fire(name, ...) for _, h in ipairs({table.unpack(handlers[name] or {})}) do h(...) end end

local lines = {}
local realprint = print
function print(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end; lines[#lines + 1] = table.concat(t, " ") end
local function logged(pat) local n = 0; for _, l in ipairs(lines) do if l:find(pat, 1, true) then n = n + 1 end end; return n end
local md = {}
ModData = {getOrCreate = function(k) md[k] = md[k] or {}; return md[k] end}
local halos = {}
HaloTextHelper = {getColorGreen = function() return "green" end, addTextWithArrow = function(_, msg) halos[#halos + 1] = msg end}
IsoFlagType = {bed = "bed"}
ArrayList = {new = function() local l = {items = {}}
  function l:add(o) self.items[#self.items + 1] = o end
  function l:size() return #self.items end
  function l:get(i) return self.items[i + 1] end
  return l end}

-- ---------- the world ----------
local squares = {}
local function sqAt(x, y, z)
  local k = x .. "," .. y .. "," .. (z or 0)
  if not squares[k] then
    local objs = ArrayList.new()
    squares[k] = {getObjects = function() return objs end, getX = function() return x end, getY = function() return y end,
                  getZ = function() return z or 0 end, objs = objs}
  end
  return squares[k]
end
local cellOk = true
function getCell() if not cellOk then error("no cell") end; return {getGridSquare = function(_, x, y, z) return squares[x .. "," .. y .. "," .. z] end} end
local transmits = 0
local function object(x, y, z, bedFlag, chair)
  local o = {x = x, y = y, z = z or 0, md = nil, parts = nil, chair = chair}
  function o:getSprite() return {} end
  function o:getProperties() return {has = function(_, f) return bedFlag and f == "bed" end} end
  function o:hasModData() return self.md ~= nil end
  function o:getModData() self.md = self.md or {}; return self.md end
  function o:transmitModData() transmits = transmits + 1 end
  function o:getX() return self.x end function o:getY() return self.y end function o:getZ() return self.z end
  function o:getSquare() return sqAt(self.x, self.y, self.z) end
  function o:getSpriteGridObjectsIncludingSelf(l) for _, p in ipairs(self.parts or {self}) do l:add(p) end; return l end
  sqAt(x, y, z).objs:add(o)
  return o
end
local function bed(x, y)   -- a single bed: two tiles, one piece of furniture
  local a, b = object(x, y, 0, true), object(x + 1, y, 0, true)
  a.parts = {a, b}; b.parts = {a, b}; a.origin = true
  return a, b
end
local function mark(o) return o.md and o.md.EmpireBed end

local P = {asleep = false, bed = nil}
function P:isAsleep() return self.asleep end
function P:getBed() return self.bed end
function getSpecificPlayer() return P end

-- ---------- NPC Crew (copy) ----------
local forgets = 0
BanditsNPC = {Base = {P = {}}, Interact = {}, BeaconRegistry = {}}
local B = BanditsNPC.Base
function B.P.bed(o) return o:getSprite() ~= nil and o:getProperties():has(IsoFlagType.bed) and not o.chair end
function B.Classify(square)
  if not square then return nil end
  local r = {bed = false, sleepable = false}
  local objs = square:getObjects()
  for i = 0, objs:size() - 1 do
    local o = objs:get(i)
    if not r.bed and B.P.bed(o) then r.bed = true; r.bedGrid = {0, 0}; r.bedOrigin = o.origin and true or nil end
  end
  return r
end
local baseTiles = {}   -- the squares the base scan walks
function B.Spots()     -- the scan: one spot per bed origin, filed through Base.Classify (looked up at call time)
  local out = {bed = {}}
  for _, t in ipairs(baseTiles) do
    local c = B.Classify(getCell():getGridSquare(t[1], t[2], 0))
    if c and c.bed and c.bedOrigin then out.bed[#out.bed + 1] = {x = t[1], y = t[2], z = 0} end
  end
  return out
end
function B.Resolve(brain, key, bandit, filter, dry, noShare, skip)
  local function skipped(s) if not skip then return false end; local r = false; pcall(function() r = skip(s) and true or false end); return r end
  if brain and brain.spots and brain.spots[key] then
    local s = brain.spots[key]
    if (not filter or filter(s)) and not skipped(s) then return s end
  end
  local spots = B.Spots()
  for _, s in ipairs(spots[key] or {}) do if (not filter or filter(s)) and not skipped(s) then return s end end
  return nil
end
function B.Forget() forgets = forgets + 1 end
local cleared = 0
function BanditsNPC.Interact.ClearSpot(zombie, key) cleared = cleared + 1; zombie.brain.spots[key] = nil end
function BanditsNPC.BeaconRegistry.Sites() return {["6091,5226,0"] = {x = 6091, y = 5226, z = 0}} end

assert(load(SRC, "kingsbed"))()
local M = EmpireKingsBed
local n, fails = 0, 0
local function expect(name, c) n = n + 1; if c then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name) end end
fire("OnGameStart")

local A1, A2 = bed(10, 10)
local B1, B2 = bed(10, 14)
local chair = object(14, 10, 0, true, true)
baseTiles = {{10, 10}, {11, 10}, {10, 14}, {11, 14}, {14, 10}}
local function rightClick(o)
  local ctx = {opts = {}}
  function ctx:addOption(name, target, fn) self.opts[#self.opts + 1] = {name = name, target = target, fn = fn} end
  fire("OnFillWorldObjectContextMenu", 0, ctx, {o}, false)
  return ctx
end
local function minute() fire("EveryOneMinute") end

-- ===== 1. installed once, through the crew mod's own table =====
expect("Classify and Resolve wrapped once", B.Classify == M._classify and B.Resolve == M._resolve and logged("Base.Classify, Base.Resolve") == 1)
expect("installing again changes nothing", M.install() == 0)

-- ===== 2. the bed King sleeps in is his =====
local crew = {fullname = "Cara", spots = {}}
expect("before: the crew takes bed A", B.Resolve(crew, "bed", {brain = crew}).y == 10)
minute()
P.asleep, P.bed = true, A2       -- the foot tile is the one he clicked
local f0 = forgets
minute()
expect("asleep in bed A: both tiles are his", mark(A1) == "auto:1" and mark(A2) == "auto:1" and transmits == 2)
expect("said once, scans dropped", logged("the bed you sleep in at 11,10,0 is yours now") == 1 and halos[#halos] == "This bed is yours now: the crew keeps off it"
  and forgets == f0 + 1)
minute(); minute()
expect("a long sleep marks it once", logged("is yours now") == 1 and transmits == 2)
expect("NPC Crew's scan no longer lists bed A", not B.Classify(sqAt(10, 10, 0)).bed and B.Classify(sqAt(10, 10, 0)).bedOrigin == nil
  and B.Classify(sqAt(10, 14, 0)).bed)
local got = B.Resolve(crew, "bed", {brain = crew})
expect("the crew takes bed B instead", got and got.y == 14)
P.asleep = false; minute()

-- ===== 3. a crew member given bed A by hand loses it =====
local dan = {fullname = "Dan", spots = {bed = {x = 11, y = 10, z = 0}}}
got = B.Resolve(dan, "bed", {brain = dan}, nil, true)
expect("hand-set on King's bed: cleared through ClearSpot, a free bed instead", got and got.y == 14 and dan.spots.bed == nil and cleared == 1)
expect("said once", logged("Dan had your bed at 11,10,0 as their bed (set by hand); it is yours, so they take a free bed") == 1)
local eve = {fullname = "Eve", spots = {bed = {x = 10, y = 14, z = 0}}}
expect("a hand-set bed that is not his is kept", B.Resolve(eve, "bed", {brain = eve}).y == 14 and eve.spots.bed ~= nil and cleared == 1)
local seen = {}
local function callerSkip(s) seen[#seen + 1] = s.y; return s.y == 14 end
expect("the caller's own skip still works", B.Resolve(crew, "bed", {brain = crew}, nil, true, nil, callerSkip) == nil and #seen >= 1)
expect("other spots are untouched", B.Resolve({spots = {chair = {x = 10, y = 10, z = 0}}}, "chair", {}).x == 10)

-- ===== 4. sleeping in another bed moves it =====
P.asleep, P.bed = true, B1
minute()
expect("asleep in bed B: B is his, A is free again", mark(B1) == "auto:2" and M.isKings(B1) and not M.isKings(A1)
  and B.Classify(sqAt(10, 10, 0)).bed and not B.Classify(sqAt(10, 14, 0)).bed)
P.asleep = false; minute()

-- ===== 5. right-click =====
local ctx = rightClick(A1)
expect("a bed that is not his: My bed (crew keep off)", #ctx.opts == 1 and ctx.opts[1].name == "Empire: My bed (crew keep off)")
ctx.opts[1].fn(ctx.opts[1].target)
expect("marked by hand on every tile", mark(A1) == "mine" and mark(A2) == "mine" and M.isKings(A2) and not B.Classify(sqAt(11, 10, 0)).bed)
ctx = rightClick(B2)
expect("his bed: Let the crew use this bed", ctx.opts[1].name == "Empire: Let the crew use this bed")
ctx.opts[1].fn(ctx.opts[1].target)
expect("shared again", mark(B1) == "crew" and mark(B2) == "crew" and B.Classify(sqAt(10, 14, 0)).bed)
P.asleep, P.bed = true, B1
minute()
expect("sleeping in a bed he shared does not take it back", mark(B1) == "crew" and not M.isKings(B1))
P.asleep = false; minute()
P.asleep, P.bed = true, A1
minute()
expect("a bed marked by hand stays 'mine' when he sleeps in it", mark(A1) == "mine")
P.asleep = false; minute()
expect("a chair with the bed flag is not a bed", #rightClick(chair).opts == 0)
P.asleep, P.bed = true, chair
minute()
expect("sleeping in a chair marks nothing", mark(chair) == nil)
P.asleep = false; minute()
local ctxT = {opts = {}}
function ctxT:addOption(name) self.opts[#self.opts + 1] = name end
fire("OnFillWorldObjectContextMenu", 0, ctxT, {A1}, true)
expect("nothing on the test pass", #ctxT.opts == 0)
local floorTile = object(10, 11, 0, false)
local ctxF = rightClick(floorTile)
expect("right-click beside a bed on its square finds it; a bare floor shows nothing", #ctxF.opts == 0 and #rightClick(object(10, 10, 0, false)).opts == 1)

-- ===== 6. broken or missing parts never throw =====
cellOk = false
lines = {}
local okR, r6 = pcall(B.Resolve, {fullname = "Fay", spots = {bed = {x = 10, y = 10, z = 0}}}, "bed", {}, nil, true)
expect("no cell: the original answer (the hand bed), no throw", okR and r6 and r6.x == 10)
cellOk = true
local keepI = BanditsNPC.Interact; BanditsNPC.Interact = nil
local gus = {fullname = "Gus", spots = {bed = {x = 10, y = 10, z = 0}}}
got = B.Resolve(gus, "bed", {brain = gus})
expect("no ClearSpot: King's bed is still skipped, said so", got == nil or got.y ~= 10)
expect("... with its own line", logged("Gus has your bed at 10,10,0 as their bed (set by hand); they skip it") == 1)
BanditsNPC.Interact = keepI
local keepB = BanditsNPC; BanditsNPC = nil
expect("no crew mod: install does nothing", M.install() == 0)
local C1 = bed(20, 20)
P.asleep, P.bed = true, C1
expect("no crew mod: the bed flag still marks the bed he sleeps in", pcall(minute) and mark(C1) == "auto:3")
P.asleep = false; minute()
BanditsNPC = keepB
local newClassify = function() return {bed = true} end
B.Classify = newClassify
expect("a crew mod that replaced Classify later is wrapped again", M.install() == 1 and B.Classify ~= newClassify)
P.bed = nil; P.asleep = true
expect("asleep on the floor (no bed): nothing", pcall(minute))

realprint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then error("failures") end
