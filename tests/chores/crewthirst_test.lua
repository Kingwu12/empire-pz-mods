-- Mock test for 84_CrewThirst.lua (2 Dec 2026): the crew drink 2 l of water a day, a drink by its litres.
-- King: "yes make water realistic", done the way realistic hunger was. With 76_CrewEconomy.lua loaded before it (the
-- game's order): the books in litres, the Hands off water card.
-- NPC Crew is a stand-in with the installed mod's signatures (3.14.93.1): Needs.Update reads Needs.Rate.thirst at call
-- time and multiplies NeedsRateMult (OptStore) and Affinity.NeedsFactor (shared/BanditsNPCNeeds.lua:419-481, every need
-- held at 0 at NeedsRateMult 0); Routine.DrinkInInventory picks the least full clean bottle above DRINK_FLOOR and
-- DrinkFromInventory takes DRINK_SIP from it, down to DRINK_FLOOR, read at call time (shared/BanditsNPCRoutine.lua:1517,
-- :1522, :1702-1743); Routine.DrinkAt draws 1.2 l x thirst / 100 (to 0.01 l, 0.1 at least) from the square's first water
-- object (:1832-1880): a vessel gives what it holds, a well (IsEndless) gives without going down, a tap or a sink goes
-- through useFluid (drainNonVessel, :1785: a running tap gives without going down, a sink's reserve or the barrel it is
-- plumbed to goes down, nothing = "empty"). Base.P.water: an empty barrel is no water object (Routine.lua:1925-1931).
-- drinkSelf() / drinkSpot() below play NPC Crew's thirst branch (shared/BanditsNPCPrograms.lua:4559, :5145-5275): a pass
-- while thirst is above 5; the bag: Reduce(what and 100 or 0); a spot: on arrival a spot that isn't clean water any more
-- is marked dead and the routine ends; DrinkAt "empty" marks it dead and ends with no Reduce; else Reduce(100).
-- Run: NODE_PATH=$HOME/node_modules node tests/chores/runner.js EmpireQoL/42/media/lua/client/84_CrewThirst.lua \
--          tests/chores/crewthirst_test.lua EmpireQoL/42/media/lua/client/76_CrewEconomy.lua
local lines = {}
local realprint = print
function print(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end; lines[#lines + 1] = table.concat(t, " ") end
local function lastLine(pat) for i = #lines, 1, -1 do if lines[i]:find(pat, 1, true) then return lines[i] end end return nil end
local function countLines(pat) local k = 0; for _, l in ipairs(lines) do if l:find(pat, 1, true) then k = k + 1 end end return k end
local n, fails = 0, 0
local function expect(name, c, detail)
  n = n + 1
  if c then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name .. (detail ~= nil and (" -- " .. tostring(detail)) or "")) end
end
local function near(a, b, eps) return type(a) == "number" and math.abs(a - b) < (eps or 1e-6) end
local mp = false
function isClient() return mp end
local NOW = 100000
function getTimestampMs() return NOW end
function instanceof(o, cls) return type(o) == "table" and o.class == cls end
local PLAYER = {getPlayerNum = function() return 0 end, getX = function() return 0 end, getY = function() return 0 end}
function getSpecificPlayer() return PLAYER end
local DAY = 10
function getScriptManager() return {FindItem = function() return nil end} end
IsoFlagType = {waterPiped = "waterPiped"}

-- ---- Java-ish lists ----
ArrayList = {new = function()
  local l = {t = {}}
  function l.add(self, x) self.t[#self.t + 1] = x end
  function l.size(self) return #self.t end
  function l.get(self, i) return self.t[i + 1] end
  return l
end}
local function jlist(t) local l = ArrayList.new(); for _, x in ipairs(t) do l:add(x) end; return l end

-- ---- fluids: bottles in a bag, water objects on squares ----
local FC = {}; FC.__index = FC
function FC:getAmount() return self.a end
function FC:adjustAmount(v) self.a = v end   -- vanilla: SETS the amount (Routine.lua:1515)
function FC:getPrimaryFluid() local t = self.t; return {getFluidTypeString = function() return t end} end
local function fc(a, t, o) local c = setmetatable({a = a, t = t or "Water"}, FC); for k, v in pairs(o or {}) do c[k] = v end; return c end
local IT = {}; IT.__index = IT
function IT:getFullType() return self.ft end
function IT:getName() return self.name end
function IT:getFluidContainer() return self.fc end
local function bottle(a, o)
  o = o or {}
  return setmetatable({ft = o.ft or "Base.WaterBottle", name = o.name or "Water Bottle", fc = fc(a, o.t, {dirty = o.dirty})}, IT)
end
local WO = {}; WO.__index = WO
function WO:getFluidContainer() return self.fc end
function WO:getFluidAmount()
  if self.running then return 10000 end      -- a tap on running water (Water.lua:2242)
  if self.feed then return self.feed.fc.a end -- a sink plumbed to a barrel reports the barrel's level (Water.lua:2239-2240)
  if self.fc then return self.fc.a end
  return self.res
end
function WO:useFluid(l)
  if self.running then return l end
  local function take(t, k) local m = math.min(l, t[k]); t[k] = t[k] - m; return m end
  if self.feed then return take(self.feed.fc, "a") end
  if self.fc then return take(self.fc, "a") end
  return take(self, "res")
end
function WO:getProperties() local s = self; return {has = function(_, f) return f == IsoFlagType.waterPiped and s.piped == true end} end
local function wobj(t) t.water = true; t.res = t.res or 0; return setmetatable(t, WO) end
local function barrel(l, o) local b = wobj({vessel = true, fc = fc(l, "Water")}); for k, v in pairs(o or {}) do b.fc[k] = v end; return b end
local function wellObj() return wobj({vessel = true, well = true, fc = fc(100, "Water")}) end
local function tap() return wobj({piped = true, running = true}) end
local function sink(res) return wobj({piped = true, res = res or 0}) end
local function plumbed(b) return wobj({piped = true, feed = b}) end
local SQUARES
local function key(s) return s.x .. "," .. s.y .. "," .. (s.z or 0) end
local function place(x, y, o)   -- a floor first, then the water object (DrinkAt takes the first water object)
  local sq = {x = x, y = y, objs = {{floor = true}, o}}
  function sq.getX(s) return s.x end
  function sq.getY(s) return s.y end
  function sq.getZ() return 0 end
  function sq.getObjects(s) return jlist(s.objs) end
  SQUARES[key(sq)] = sq
  return sq, {x = x, y = y, z = 0}
end
function getCell() return {getGridSquare = function(_, x, y, z) return SQUARES[x .. "," .. y .. "," .. (z or 0)] end} end

-- ---- save data, events ----
local md, handlers
ModData = {getOrCreate = function(k) md[k] = md[k] or {}; return md[k] end, get = function(k) return md[k] end,
  exists = function(k) return md[k] ~= nil end}
Events = setmetatable({}, {__index = function(t, k)
  local ev = {Add = function(f) handlers[k] = handlers[k] or {}; handlers[k][#handlers[k] + 1] = f end}
  rawset(t, k, ev); return ev end})
local function fire(ev) for _, f in ipairs(handlers[ev] or {}) do f() end end

-- ---- the crew ----
local GETBAD = false
BanditBrain = {Get = function(z) if GETBAD then error("Get failed") end; return z and z.brain end}
local CREW
local function npc(name, o)
  local b = {npcUid = "uid-" .. name, fullname = name, recruited = true, master = "King", needs = {hunger = 0, thirst = 0}}
  for k, v in pairs(o or {}) do b[k] = v end
  local z = {brain = b, items = {}}
  function z.getInventory(self) local zz = self; return {getItems = function() return jlist(zz.items) end} end
  CREW[#CREW + 1] = {b = b, z = z}
  return b, z
end

-- ---- NPC Crew stand-in ----
local MULT = 1
local REDUCED, DEAD, SIPS, SPOTS, STORES
local function newNPC()
  local B = {}
  B.OptStore = function() return {NeedsRateMult = MULT} end
  B.Needs = {Rate = {hunger = 1.2, thirst = 2.0}, Critical = 70}
  function B.Needs.GetCritical() return 70 end
  function B.Needs.Get(b) return b.needs end
  function B.Needs.Update(z, dtH)   -- companions only (brain.master); the rate read at call time
    local b = BanditBrain.Get(z)
    if not (b and b.master) then return end
    if MULT == 0 then b.needs.hunger, b.needs.thirst = 0, 0; return end
    if z.boom then error("update failed") end
    local m = MULT * B.Affinity.NeedsFactor(b)
    local R = B.Needs.Rate
    b.needs.hunger = math.min(100, b.needs.hunger + R.hunger * (dtH or 1) * m)
    b.needs.thirst = math.min(100, b.needs.thirst + R.thirst * (dtH or 1) * m)
  end
  function B.Needs.Reduce(z, k, amount)
    local b = BanditBrain.Get(z)
    REDUCED[#REDUCED + 1] = {key = k, amount = amount}
    b.needs[k] = math.max(0, (b.needs[k] or 0) - amount)
  end
  B.Affinity = {NeedsFactor = function(b) return b.aff or 1 end}
  B.Squad = {Collect = function()
    local out = {}
    for _, e in ipairs(CREW) do out[#out + 1] = {brain = e.b, zombie = e.z, name = e.b.fullname} end
    return out
  end}
  B.Water = {}
  function B.Water.IsVessel(o) return o.vessel == true end
  function B.Water.IsEndless(o) return o.well == true end
  function B.Water.HasFluid(o) return (tonumber(o:getFluidAmount()) or 0) > 0 end
  B.Base = {P = {}}
  function B.Base.P.water(o)   -- an empty barrel is no water object (hasWater asks hasFluid first)
    if not (type(o) == "table" and o.water == true) then return false end
    if o.vessel and not o.well and o.fc.a <= 0 then return false end
    return true
  end
  function B.Base.SpotsCached(site) return SPOTS[site] and {bathroom = SPOTS[site]} or nil end
  local R = {DRINK_SIP = 0.5, DRINK_FLOOR = 0.05}
  B.Routine = R
  function R.FluidClean(c) return c.dirty ~= true end
  local function waterAmount(it)
    local c = it.getFluidContainer and it:getFluidContainer()
    if not c or (c.t ~= "Water" and c.t ~= "CarbonatedWater") or c.dirty then return 0 end
    return c.a
  end
  function R.DrinkInInventory(z)   -- the least full clean bottle above the floor
    local best, bestAmt
    for _, it in ipairs(z.items) do
      local amt = waterAmount(it)
      if amt > R.DRINK_FLOOR and (not bestAmt or amt < bestAmt) then best, bestAmt = it, amt end
    end
    return best
  end
  function R.DrinkFromInventory(z)
    local item = BanditsNPC.Routine.DrinkInInventory(z)
    if not item then return nil end
    if z.boomDrink then error("drink failed") end
    SIPS[#SIPS + 1] = BanditsNPC.Routine.DRINK_SIP
    local c = item:getFluidContainer()
    local amount = c:getAmount() - BanditsNPC.Routine.DRINK_SIP
    if amount < BanditsNPC.Routine.DRINK_FLOOR then amount = BanditsNPC.Routine.DRINK_FLOOR end
    c:adjustAmount(amount)
    return item:getName() or "?"
  end
  local function srcAt(sq) for _, o in ipairs(sq.objs) do if B.Base.P.water(o) then return o end end return nil end
  function R.DrinkAt(z, sq, thirst)
    if not (z and sq) then return false, "nosource" end
    local src = srcAt(sq)
    if not src then return false, "nosource" end
    local W = B.Water
    local liters = 1.2 * (math.max(0, math.min(100, tonumber(thirst) or 100)) / 100)
    liters = math.floor(liters * 100 + 0.5) / 100
    if liters < 0.1 then liters = 0.1 end
    if not W.IsVessel(src) then
      if not (src.piped or src.fc) then return true end   -- a lake tile: endless
      if not W.HasFluid(src) then return false, "empty" end
      local used = tonumber(src:useFluid(liters)) or 0
      if used <= 0 then return false, "empty" end
      return true
    end
    if W.IsEndless(src) then
      if not W.HasFluid(src) then return false, "empty" end
      return true
    end
    if not W.HasFluid(src) then return false, "empty" end
    local move = math.min(liters, src.fc.a)
    if move > 0 then src.fc.a = src.fc.a - move end
    return true
  end
  function R.CleanWaterAt(s)
    local sq = SQUARES[key(s)]
    local src = sq and srcAt(sq)
    if not src then return false end
    if (src.fc and src.fc.dirty) or (src.feed and src.feed.fc.dirty) then return false end
    return B.Water.HasFluid(src)
  end
  function R.MarkDeadWater(s) DEAD[key(s)] = NOW + 120000 end
  function R.IsDeadWater(s) local t = DEAD[key(s)]; return t ~= nil and NOW < t end
  return B
end

-- NPC Crew's thirst branch of NPCRoutine, from the bag ("self")
local function drinkSelf(z, max)
  local B, b = BanditsNPC, z.brain
  local passes = 0
  for _ = 1, (max or 20) do
    if b.needs.thirst <= 5 then return passes, "done" end
    passes = passes + 1
    local what = B.Routine.DrinkFromInventory(z)
    B.Needs.Reduce(z, "thirst", what and 100 or 0)
    if not what then return passes, "dry" end
    NOW = NOW + 4000
  end
  return passes, "max"
end
-- ... and at a water spot
local function drinkSpot(z, spot, max)
  local B, b = BanditsNPC, z.brain
  local sq = SQUARES[key(spot)]
  local passes = 0
  for _ = 1, (max or 20) do
    if b.needs.thirst <= 5 then return passes, "done" end
    if B.Routine.IsDeadWater(spot) or not B.Routine.CleanWaterAt(spot) then B.Routine.MarkDeadWater(spot); return passes, "dead" end
    passes = passes + 1
    local drank, why = B.Routine.DrinkAt(z, sq, b.needs.thirst)
    if drank == false and (why == "empty" or why == "notwater") then B.Routine.MarkDeadWater(spot); return passes, "empty" end
    B.Needs.Reduce(z, "thirst", 100)
    NOW = NOW + 4000
  end
  return passes, "max"
end

-- ---- Empire's own pieces ----
local Th, E
-- the loaded files: 76 then 84 (the game's order). o.src: a mutated 84; o.src76: a mutated 76; o.noDrinkAt: NPC Crew
-- without Routine.DrinkAt; o.mp: a multiplayer client
local function boot(o)
  o = o or {}
  md, handlers, lines = {}, {}, {}
  CREW, REDUCED, DEAD, SIPS, SQUARES, SPOTS, STORES = {}, {}, {}, {}, {}, {}, {}
  MULT = o.mult or 1
  mp = o.mp == true
  GETBAD = false
  NOW = NOW + 100000
  BanditsNPC = newNPC()
  if o.noDrinkAt then BanditsNPC.Routine.DrinkAt = nil end
  EmpireCrewWork = {today = function() return DAY end, storeList = function() return STORES end}
  EmpireBaseCache = {peek = function() return {byType = {}} end, getNear = function() return {byType = {}} end}
  EmpireCrewPlanner = {open = function() end}
  EmpireCrewEconomy, EmpireCrewThirst, EmpireCrewHunger, EmpireCrewHandsOff = nil, nil, nil, nil
  assert(load(o.src76 or SRC2, "76_CrewEconomy"))()
  local f, err = load(o.src or SRC, "84_CrewThirst")
  if not f then error(err) end
  f()
  Th, E = EmpireCrewThirst, EmpireCrewEconomy
  return Th
end
local function setMult(v) MULT = v; Th._multAt = nil end
local function reduced(k)   -- the last Reduce's amount for a need
  for i = #REDUCED, 1, -1 do if REDUCED[i].key == (k or "thirst") then return REDUCED[i].amount end end
  return nil
end
local function book() local d = md.EmpireCrewEconomy; return d and d.days and d.days[tostring(DAY)] end

-- =========================== 0. the numbers ===========================
boot()
expect("0 the constant: 2 l a day, NPC Crew's 0.012 l a thirst point: 166.7 points a day, 6.94 a game hour",
  Th.DAY_LITRES == 2.0 and Th.L_PT == 0.012 and near(Th.DAY_PTS, 2.0 / 0.012) and near(Th.HOUR, 2.0 / 0.012 / 24)
  and near(Th.DAY_PTS * Th.L_PT, 2.0), Th.DAY_PTS)
expect("0 NPC Crew's drink at a source: 0.84 l at 70, 0.48 at 40, 1.2 at 100, 0.1 at least (Routine.lua:1847-1849)",
  near(Th.askL(70), 0.84) and near(Th.askL(40), 0.48) and near(Th.askL(100), 1.2) and near(Th.askL(3), 0.1))
expect("0 0.84 l is 70 points (drink point to 0); 2 l a day is 2.4 drinks at 70", near(Th.points(0.84), 70)
  and near(Th.DAY_LITRES / Th.askL(70), 2.0 / 0.84))
expect("0 the model: realistic, 2 l a day, drink point 70", Th.model().realistic == true and Th.model().litresDay == 2.0
  and Th.model().crit == 70 and near(Th.model().rate, Th.HOUR) and near(Th.model().perDrink, 0.84))
fire("OnGameStart"); fire("OnGameStart")
expect("0 console, once a session: realistic, 2 l a day, 6.94 a game hour, NeedsRateMult 1",
  countLines("[EmpireCrewThirst]") == 1
  and lastLine("[EmpireCrewThirst]") == "[EmpireCrewThirst] realistic: 2 l a day, 6.94 a game hour, NeedsRateMult 1",
  lastLine("[EmpireCrewThirst]"))
boot({mult = 0}); fire("OnGameStart")
expect("0 console at NeedsRateMult 0: the needs are off", lastLine("[EmpireCrewThirst]") ==
  "[EmpireCrewThirst] realistic: 2 l a day, NeedsRateMult 0: NPC Crew's needs are off, the crew never get thirsty",
  lastLine("[EmpireCrewThirst]"))
expect("0 NeedsRateMult 0: a day's rise and litres are 0", Th.dayRise() == 0 and Th.dayLitres() == 0)
boot({noDrinkAt = true}); fire("OnGameStart")
expect("0 console names an NPC Crew call it could not find", (lastLine("[EmpireCrewThirst]") or ""):find("not found: Routine.DrinkAt", 1, true) ~= nil,
  lastLine("[EmpireCrewThirst]"))
boot()
expect("0 the four calls wrapped once each", BanditsNPC.Needs.Update == Th._w["Needs.Update"]
  and BanditsNPC.Needs.Reduce == Th._w["Needs.Reduce"] and BanditsNPC.Routine.DrinkFromInventory == Th._w["Routine.DrinkFromInventory"]
  and BanditsNPC.Routine.DrinkAt == Th._w["Routine.DrinkAt"])
local wBag = BanditsNPC.Routine.DrinkFromInventory
Th.installHooks()
expect("0 loaded twice: still one wrapper", BanditsNPC.Routine.DrinkFromInventory == wBag and wBag == Th._w["Routine.DrinkFromInventory"])
do
  boot({mp = true})
  local h = Th.installHooks()
  expect("0 multiplayer: nothing installed (the server moves the water)", #h == 0 and Th._w == nil)
  mp = false
end

-- =========================== 1. the rise ===========================
local function rise(o)
  boot({mult = o.mult or 1})
  local b, z = npc("Ann", {aff = o.aff})
  if o.recruited == false then b.recruited = nil end
  for _ = 1, o.hours or 12 do BanditsNPC.Needs.Update(z, 1) end
  return b, z
end
local r1 = rise({})
expect("1 12 game hours: thirst 83.3 (6.94 an hour), 1 l of water", near(r1.needs.thirst, Th.HOUR * 12), r1.needs.thirst)
expect("1 NPC Crew's Rate.thirst put back after each call (2.0)", BanditsNPC.Needs.Rate.thirst == 2.0)
expect("1 hunger unchanged: 1.2 an hour (14.4 in 12 hours)", near(r1.needs.hunger, 14.4), r1.needs.hunger)
local r2 = rise({mult = 2.5})
expect("1 NeedsRateMult 2.5: still 83.3 in 12 hours (divided out)", near(r2.needs.thirst, Th.HOUR * 12), r2.needs.thirst)
local r3 = rise({aff = 0.6})
expect("1 a happy member (NeedsFactor 0.6): still 83.3 in 12 hours", near(r3.needs.thirst, Th.HOUR * 12), r3.needs.thirst)
local r4 = rise({mult = 0})
expect("1 NeedsRateMult 0: needs off, thirst held at 0", r4.needs.thirst == 0)
local r5 = rise({recruited = false})
expect("1 a follower who isn't recruited: NPC Crew's own 2.0 an hour (24 in 12 hours)", near(r5.needs.thirst, 24), r5.needs.thirst)
local r6 = rise({hours = 10})
expect("1 10 hours from 0: 69.4, the drink point (70) comes about every 10 hours", near(r6.needs.thirst, Th.HOUR * 10)
  and r6.needs.thirst < 70 and r6.needs.thirst + Th.HOUR > 70)
do
  boot()
  local _, z = npc("Bo"); z.boom = true
  local ok = pcall(BanditsNPC.Needs.Update, z, 1)
  expect("1 NPC Crew's Update throws: the error goes on, Rate.thirst put back", not ok and BanditsNPC.Needs.Rate.thirst == 2.0)
end

-- =========================== 2. a drink from the bag ===========================
local function bag(o)
  boot({mult = o.mult})
  local b, z = npc("Cy")
  if o.recruited == false then b.recruited = nil end
  b.needs.thirst = o.thirst or 70
  for _, a in ipairs(o.bottles or {}) do z.items[#z.items + 1] = bottle(a) end
  return b, z
end
do
  local b, z = bag({bottles = {1.0, 0.3}})
  local p, why = drinkSelf(z)
  local small, big = z.items[2].fc.a, z.items[1].fc.a
  expect("2 thirst 70 = 0.84 l: the least full bottle first (0.3 to NPC Crew's floor, 0.05), then 0.59 from the next",
    near(small, 0.05) and near(big, 0.41) and #SIPS == 2 and near(SIPS[1], 0.84) and near(SIPS[2], 0.59), small .. " " .. big)
  expect("2 one drink, thirst paid in full: 0 (NPC Crew's -100 became 70)", p == 1 and why == "done" and b.needs.thirst == 0
    and near(reduced(), 70), reduced())
  expect("2 NPC Crew's DRINK_SIP put back (0.5)", BanditsNPC.Routine.DRINK_SIP == 0.5)
  local bk = book()
  expect("2 the books: one drink, 0.84 l (76's own count held back: not two)", bk and bk.drank == 1 and bk.wn == 1
    and near(bk.water, 0.84), bk and bk.drank)
  expect("2 nothing left busy after the drink", Th._busy == nil)
end
do
  local b, z = bag({bottles = {0.3}})
  local p, why = drinkSelf(z)
  expect("2 a bag with 0.3 l: 0.25 drunk (the floor stays), 20.8 points, thirst 49.2; next pass the bag is dry",
    p == 2 and why == "dry" and near(b.needs.thirst, 70 - 0.25 / 0.012, 1e-6) and near(z.items[1].fc.a, 0.05), b.needs.thirst)
  local bk = book()
  expect("2 the books: one drink, 0.25 l", bk and bk.drank == 1 and near(bk.water, 0.25), bk and bk.water)
end
do
  local b, z = bag({thirst = 40, bottles = {1.0}})
  drinkSelf(z)
  expect("2 relaxing, thirst 40: 0.48 l, thirst 0", near(z.items[1].fc.a, 0.52) and b.needs.thirst == 0, z.items[1].fc.a)
end
do
  local b, z = bag({recruited = false, bottles = {1.0}})
  drinkSelf(z)
  local bk = book()
  expect("2 a follower who isn't recruited: NPC Crew's own sip (0.5 l) and -100; booked 0.5 l",
    near(z.items[1].fc.a, 0.5) and b.needs.thirst == 0 and reduced() == 100 and bk and near(bk.water, 0.5), z.items[1].fc.a)
end
do
  local b, z = bag({bottles = {1.0}})
  BanditsNPC.Routine.DrinkFromInventory(z)
  NOW = NOW + 2000
  BanditsNPC.Needs.Reduce(z, "thirst", 100)
  expect("2 the drink's points wait 1 s for NPC Crew's Reduce, no longer", reduced() == 100 and b.needs.thirst == 0)
  b.needs.thirst = 70
  BanditsNPC.Routine.DrinkFromInventory(z)
  BanditsNPC.Needs.Reduce(z, "hunger", 100)
  expect("2 another need's Reduce is NPC Crew's own", reduced("hunger") == 100)
end
do
  local b, z = bag({bottles = {1.0}}); z.boomDrink = true
  local ok = pcall(BanditsNPC.Routine.DrinkFromInventory, z)
  expect("2 NPC Crew's drink throws: the error goes on, DRINK_SIP put back, nothing booked or busy", not ok
    and BanditsNPC.Routine.DRINK_SIP == 0.5 and book() == nil and Th._busy == nil and b.needs.thirst == 70)
end
do
  local b, z = bag({bottles = {}})
  local p, why = drinkSelf(z)
  expect("2 an empty bag: NPC Crew's own: nothing, -0, the routine ends", p == 1 and why == "dry" and b.needs.thirst == 70
    and reduced() == 0 and book() == nil)
end

-- =========================== 3. a drink at a water spot ===========================
local function atSpot(o)
  boot({mult = o.mult})
  local b, z = npc("Di")
  if o.recruited == false then b.recruited = nil end
  b.needs.thirst = o.thirst or 70
  local src = o.src
  local sq, spot = place(5, 5, src)
  return b, z, src, spot, sq
end
do
  local b, z, br, spot = atSpot({src = barrel(100)})
  local p, why = drinkSpot(z, spot)
  local bk = book()
  expect("3 a full barrel: 0.84 l out (99.16 left), thirst 0, booked 0.84 l once", near(br.fc.a, 99.16) and b.needs.thirst == 0
    and p == 1 and why == "done" and bk and bk.drank == 1 and near(bk.water, 0.84), br.fc.a)
end
do
  local b, z, br, spot = atSpot({src = barrel(0.3)})
  local p, why = drinkSpot(z, spot)
  local bk = book()
  expect("3 a barrel with 0.3 l: all of it, 25 points, thirst 45; the next pass finds it empty, marks it, ends (no loop)",
    near(br.fc.a, 0) and near(b.needs.thirst, 45, 1e-6) and p == 1 and why == "dead"
    and BanditsNPC.Routine.IsDeadWater(spot) and near(reduced(), 25, 1e-6), b.needs.thirst)
  expect("3 the books: one drink, 0.3 l", bk and bk.drank == 1 and near(bk.water, 0.3), bk and bk.water)
end
do
  local b, z, t, spot = atSpot({src = tap()})
  drinkSpot(z, spot)
  local bk = book()
  expect("3 a tap on running water (doesn't go down): the 0.84 l asked counts, thirst 0", b.needs.thirst == 0
    and t:getFluidAmount() == 10000 and bk and near(bk.water, 0.84), bk and bk.water)
end
do
  local b, z, _, spot = atSpot({src = tap(), thirst = 40})
  drinkSpot(z, spot)
  expect("3 relaxing at the tap, thirst 40: 0.48 l, thirst 0", b.needs.thirst == 0 and near(book().water, 0.48), book().water)
end
do
  local b, z, _, spot = atSpot({src = wellObj()})
  drinkSpot(z, spot)
  expect("3 a well: the 0.84 l asked, thirst 0", b.needs.thirst == 0 and near(book().water, 0.84))
end
do
  local feed = barrel(0.5)
  local b, z, _, spot = atSpot({src = plumbed(feed)})
  drinkSpot(z, spot)
  expect("3 a sink plumbed to a barrel with 0.5 l: the barrel goes to 0, 0.5 l booked, thirst 28.3",
    near(feed.fc.a, 0) and near(book().water, 0.5) and near(b.needs.thirst, 70 - 0.5 / 0.012, 1e-6), b.needs.thirst)
end
do
  local b, z, s, spot = atSpot({src = sink(20)})
  drinkSpot(z, spot)
  expect("3 a sink's reserve after the water is shut off (20 l): 0.84 l out, thirst 0", near(s.res, 19.16)
    and near(b.needs.thirst, 0, 1e-6) and near(book().water, 0.84), b.needs.thirst)
end
do
  local b, z, _, spot, sq = atSpot({src = sink(0)})
  local r1, r2 = BanditsNPC.Routine.DrinkAt(z, sq, 70)
  BanditsNPC.Needs.Reduce(z, "thirst", 100)
  expect("3 a dry sink: NPC Crew's \"empty\"; nothing booked, no points kept for the next -100", r1 == false and r2 == "empty"
    and book() == nil and reduced() == 100)
  b.needs.thirst = 70
  local p, why = drinkSpot(z, spot)
  expect("3 ... and NPC Crew's routine doesn't walk there: not clean water, marked, ends", p == 0 and why == "dead"
    and b.needs.thirst == 70)
end
do
  local b, z, br, spot = atSpot({src = barrel(100), recruited = false})
  drinkSpot(z, spot)
  expect("3 a follower who isn't recruited: NPC Crew's -100; the 0.84 l booked", b.needs.thirst == 0 and reduced() == 100
    and near(book().water, 0.84) and near(br.fc.a, 99.16))
end
do
  local _, z, _, _, sq = atSpot({src = barrel(100)})
  GETBAD = true
  local ok = pcall(BanditsNPC.Routine.DrinkAt, z, sq, 70)
  local ok2 = pcall(BanditsNPC.Routine.DrinkFromInventory, z)
  local ok3 = pcall(BanditsNPC.Routine.DrinkAt, nil, sq, 70)
  GETBAD = false
  expect("3 BanditBrain.Get throws, or no body: the wrappers don't", ok and ok2 and ok3)
end
do
  boot()
  local b = npc("Ed")
  E.noteDrank(b, nil, nil)
  E.noteDrank(b, nil, 0.84)
  expect("3 a drink whose litres couldn't be read: counted as NPC Crew's 1.2 l (76 litresOf)", near(E.litresOf(book()), 2.04))
end

-- =========================== 4. the water the base holds ===========================
local function base(o)
  boot({mult = o.mult})
  for i = 1, o.crew or 3 do npc("M" .. i) end
  local spots = {}
  for i, src in ipairs(o.spots or {}) do local _, s = place(20 + i, 20, src); spots[#spots + 1] = s end
  SPOTS.home = spots
  if o.read ~= false then
    STORES[1] = {site = "home", water = true, byType = o.byType or {["Base.WaterBottle"] = {water = 9.5}, ["Base.Nails"] = {count = 5}}}
  else
    STORES[1] = {site = "home", byType = {}}
  end
  return Th.stock(true), Th.days(true)
end
do
  local fb = barrel(150)
  local st, wd = base({spots = {fb, sink(20), plumbed(fb), barrel(100, {dirty = true}), barrel(0)}})
  expect("4 stored: a clean barrel (150 l) + water bottles in storage (9.5 l, 75's read); a sink, the sink plumbed to the barrel,"
    .. " a dirty barrel and an empty one left out", near(st.spotsL, 150) and near(st.bottlesL, 9.5) and near(st.litres, 159.5)
    and st.endless == false and st.read == true, st.spotsL .. " " .. st.bottlesL)
  expect("4 the crew of 3 drink 6 l a day: water for 26.6 days", wd.crew == 3 and near(wd.needL, 6) and near(wd.days, 159.5 / 6),
    wd.days)
end
do
  local st, wd = base({spots = {barrel(150), tap()}})
  expect("4 a tap on running water: free and endless (taps), no days", st.endless == true and st.endlessWhat == "taps"
    and wd.days == nil and wd.endless == true)
  local st2 = base({spots = {wellObj()}})
  expect("4 a well: free and endless (well)", st2.endless == true and st2.endlessWhat == "well")
  local st3 = base({spots = {wellObj(), tap()}})
  expect("4 a well and running taps: said as the taps", st3.endlessWhat == "taps")
end
do
  local st, wd = base({spots = {barrel(50)}, read = false})
  expect("4 storage not read yet: no days", st.read == false and wd.days == nil)
  local _, wd2 = base({spots = {barrel(50)}, mult = 0})
  expect("4 NPC Crew's needs off: nobody drinks, no days", wd2.needL == 0 and wd2.days == nil)
  local _, wd3 = base({spots = {}, byType = {}})
  expect("4 a new base with no water: 0 l, 0 days", near(wd3.litres, 0) and near(wd3.days, 0))
end
do
  local b0 = barrel(40)
  local st = base({spots = {b0}})
  b0.fc.a = 10
  local again = Th.stock(false)
  NOW = NOW + 6000
  local later = Th.stock(false)
  expect("4 counted again at most every 5 s (no heavy pass): the same count, then the new level",
    near(st.spotsL, 40) and near(again.spotsL, 40) and near(later.spotsL, 10), later.spotsL)
end

-- =========================== 5. the Hands off water card, the economy ===========================
local function card(o)
  base(o)
  if o.food then E.foodCard = function() return o.food end end
  local v = E.handsOff(PLAYER)
  return v
end
local function waterSec(v) for _, s in ipairs(v.sections or {}) do if s.title == "Water" then return s end end return nil end
local function waterNeed(v) for _, x in ipairs(v.needs or {}) do if x.key == "water" then return x end end return nil end
do
  local v = card({spots = {barrel(150)}})
  local s = waterSec(v)
  expect("5 26.6 days: no card, a Water line", waterNeed(v) == nil and s and s.lines[1].value
    == "for 26.6 days (160 l stored, the crew of 3 drink 6 l a day)", s and s.lines[1].value)
  local v2 = card({spots = {barrel(20)}, byType = {}})
  local c2 = waterNeed(v2)
  expect("5 3.3 days: a card that needs you, amber (not red), no button", c2 and c2.tone == nil and c2.fix == nil
    and c2.text == "Water for 3.3 days: 20 l stored, the crew of 3 drink 6 l a day.", c2 and c2.text)
  expect("5 the card's tip: 2 l a day, what is counted, what to do", c2 and c2.tip:find("Each crew member drinks 2 l a day.", 1, true) == 1
    and c2.tip:find("Fill rain barrels or bring water.", 1, true) ~= nil, c2 and c2.tip)
  local c3 = waterNeed(card({spots = {barrel(6)}, byType = {}}))
  expect("5 1 day: red", c3 and c3.tone == "bad" and c3.text == "Water for 1 day: 6 l stored, the crew of 3 drink 6 l a day.",
    c3 and c3.text)
  local c4 = waterNeed(card({spots = {}, byType = {}}))
  expect("5 no water at all: red, \"No water for the crew\"", c4 and c4.tone == "bad"
    and c4.text == "No water for the crew: none stored, no running tap or well; the crew of 3 drink 6 l a day.", c4 and c4.text)
  local s5 = waterSec(card({spots = {tap()}}))
  expect("5 taps on running water: one line, free and endless", s5 and s5.lines[1].value == "the taps run: free and endless")
  local s6 = waterSec(card({spots = {wellObj()}}))
  expect("5 a well: one line, free and endless", s6 and s6.lines[1].value == "a well: free and endless")
  local s7 = waterSec(card({spots = {barrel(5)}, mult = 0}))
  expect("5 NPC Crew's needs off: a line saying so", s7 and s7.lines[1].value == "NPC Crew's needs are off: the crew don't drink")
  local s8 = waterSec(card({spots = {barrel(5)}, read = false}))
  expect("5 storage not read yet: a line saying so", s8 and s8.lines[1].value == "storage not read yet")
end
do
  local v = card({spots = {barrel(150)}, food = {line = {label = "Food", value = "for 9 days"}}})
  expect("5 the Water line right after the Food line", v.sections[1].title == "Food" and v.sections[2].title == "Water")
  local v2 = card({spots = {barrel(6)}, byType = {}, food = {need = {text = "Food for 1 day", key = "food"}}})
  expect("5 the water card right after the food card", v2.needs[1].key == "food" and v2.needs[2].key == "water")
  local v3 = card({spots = {barrel(6)}, byType = {}, food = {line = {label = "Food", value = "for 9 days"}}})
  expect("5 food fine, water short: the water card first", v3.needs[1].key == "water" and v3.sections[1].title == "Food")
end
do
  base({spots = {barrel(20)}, byType = {}})
  local b = CREW[1].b
  E.noteDrank(b, nil, 0.84); E.noteDrank(b, nil, 0.5)
  local w = E.economy(7, true).water
  expect("5 the economy's water: 1.34 l today, 2 drinks, 20 l stored, 3.3 days, realistic",
    near(w.today, 1.34) and w.drinks == 2 and near(w.stockL, 20) and near(w.daysLeft, 20 / 6) and w.realistic == true
    and near(w.needL, 6), w.today)
  expect("5 the one water figure: perDay is the model's 6 l (3 crew x 2 l), not the books' 1.34 l", near(w.perDay, 6), w.perDay)
  -- the window hands its economy() to Hands off: the card says the window's figure, never one of its own
  local v = E.handsOff(PLAYER, {water = {realistic = true, crew = 3, perDay = 6, today = 1.34, read = true, stockL = 9,
    daysLeft = 1.5}})
  local c = waterNeed(v)
  expect("5 the card from the window's water (9 l, 1.5 days), not a read of its own (20 l)", c and c.text
    == "Water for 1.5 days: 9 l stored, the crew of 3 drink 6 l a day.", c and c.text)
  local hl = select(3, E.headerLines({crew = 3, water = w}))
  expect("5 the header line: today and the one figure", hl:find("Water: 1.3 l today, 6 l a day", 1, true) ~= nil, hl)
end
do
  -- NPC Crew's needs off: perDay 0 (nobody drinks), not the books' last average
  base({spots = {barrel(20)}, byType = {}, mult = 0})
  local b = CREW[1].b
  E.noteDrank(b, nil, 0.84)
  local w = E.economy(7, true).water
  expect("5 needs off: the one figure is 0 l a day", w.perDay == 0, w.perDay)
end

-- =========================== L. mutations (the checks catch a broken file) ===========================
local function mutate(from, to, src)
  src = src or SRC
  local i = src:find(from, 1, true)
  assert(i, "mutation anchor missing: " .. from)
  return src:sub(1, i - 1) .. to .. src:sub(i + #from)
end
local function riseWith(src, o)
  o = o or {}
  boot({src = src, mult = o.mult})
  local b, z = npc("Ann", {aff = o.aff})
  if o.recruited == false then b.recruited = nil end
  for _ = 1, 12 do BanditsNPC.Needs.Update(z, 1) end
  return b.needs.thirst
end
expect("L the rise probes pass unmutated", near(riseWith(nil, {mult = 2.5}), Th.HOUR * 12) and near(riseWith(nil, {aff = 0.6}), Th.HOUR * 12)
  and near(riseWith(nil, {recruited = false}), 24))
expect("L mutation: NeedsRateMult not divided out -> the 2.5 check fails",
  not near(riseWith(mutate("R.thirst = M.HOUR / (M.needsMult() * affinity(b))", "R.thirst = M.HOUR / affinity(b)"), {mult = 2.5}), Th.HOUR * 12))
expect("L mutation: the affinity factor not divided out -> the 0.6 check fails",
  not near(riseWith(mutate("R.thirst = M.HOUR / (M.needsMult() * affinity(b))", "R.thirst = M.HOUR / M.needsMult()"), {aff = 0.6}), Th.HOUR * 12))
expect("L mutation: every follower at 2 l a day -> the recruited-only check fails",
  not near(riseWith(mutate("local function mine(b) return type(b) == \"table\" and b.recruited and", "local function mine(b) return type(b) == \"table\" and"),
    {recruited = false}), 24))
do
  riseWith(mutate("        R.thirst = was\n", ""))
  expect("L mutation: Rate.thirst not put back -> the 2.0 check fails", BanditsNPC.Needs.Rate.thirst ~= 2.0)
end
local function bagWith(src, src76)
  boot({src = src, src76 = src76})
  local b, z = npc("Cy"); b.needs.thirst = 70
  z.items = {bottle(1.0), bottle(0.3)}
  drinkSelf(z)
  local bk = book()
  return {big = z.items[1].fc.a, thirst = b.needs.thirst, drank = bk and bk.drank, water = bk and bk.water,
          sip = BanditsNPC.Routine.DRINK_SIP}
end
do local s = bagWith(); expect("L the bag probe passes unmutated", near(s.big, 0.41) and s.thirst == 0 and s.drank == 1
  and near(s.water, 0.84) and s.sip == 0.5) end
expect("L mutation: NPC Crew's sip (0.5) kept -> the 0.84 l check fails",
  not near(bagWith(mutate("if own then R.DRINK_SIP = math.max(need - got, 0.01) end", "")).water, 0.84))
expect("L mutation: one bottle a drink -> the one-drink 0.84 l check fails", (function()
  local s = bagWith(mutate("if not own or got >= need - CFG.TINY then break end", "break"))
  return not (s.drank == 1 and near(s.water, 0.84))
end)())
expect("L mutation: DRINK_SIP not put back -> the 0.5 check fails", (function()
  local m1 = mutate("                R.DRINK_SIP = was\n", "")
  return bagWith(mutate("        R.DRINK_SIP = was\n        if not ok", "        if not ok", m1)).sip ~= 0.5
end)())
local function partWith(src)
  boot({src = src})
  local b, z = npc("Cy"); b.needs.thirst = 70
  z.items = {bottle(0.3)}
  drinkSelf(z)
  return b.needs.thirst
end
expect("L the part-bag probe passes unmutated", near(partWith(), 70 - 0.25 / 0.012, 1e-6))
expect("L mutation: the bag's points not set (NPC Crew's -100 kept) -> the 0.3 l bag check fails",
  not near(partWith(mutate("if own and known then setCredit(b, M.points(got)) end", "")), 70 - 0.25 / 0.012, 1e-6))
expect("L mutation: 76 books the drink too (no quiet) -> the one-drink check fails",
  bagWith(mutate("local nm = quiet(orig, zombie, x1, x2)", "local nm = orig(zombie, x1, x2)")).drank ~= 1)
expect("L mutation: 76 doesn't hold its count back -> the one-drink check fails",
  bagWith(nil, mutate("if drank(r1) and not (type(Th) == \"table\" and Th._busy) then", "if drank(r1) then", SRC2)).drank ~= 1)
do
  boot({src = mutate("if age >= 0 and age <= CFG.CREDIT_MS then amount = c.pts end", "amount = c.pts")})
  local b, z = npc("Kay"); b.needs.thirst = 70
  z.items = {bottle(1.0)}
  BanditsNPC.Routine.DrinkFromInventory(z); NOW = NOW + 2000; BanditsNPC.Needs.Reduce(z, "thirst", 100)
  expect("L mutation: the drink's points never expire -> the 1 s check fails", reduced() ~= 100)
end
local function spotWith(src, s)
  boot({src = src})
  local b, z = npc("Di"); b.needs.thirst = 70
  local _, spot = place(5, 5, s)
  drinkSpot(z, spot)
  return b.needs.thirst, book()
end
do
  local t1 = spotWith(nil, barrel(0.3))
  local t2 = spotWith(nil, tap())
  expect("L the spot probes pass unmutated", near(t1, 45, 1e-6) and t2 == 0)
end
expect("L mutation: the litres that left the barrel ignored (the asked 0.84 counts) -> the 0.3 l check fails",
  not near(spotWith(mutate("local l = (d and d > CFG.TINY) and math.min(d, ask) or ask", "local l = ask"), barrel(0.3)), 45, 1e-6))
expect("L mutation: a source that doesn't go down gives nothing -> the tap check fails",
  spotWith(mutate("local l = (d and d > CFG.TINY) and math.min(d, ask) or ask", "local l = d or 0"), tap()) ~= 0)
expect("L mutation: an \"empty\" source booked as a drink -> the dry-sink check fails", (function()
  boot({src = mutate("        if r1 ~= false then\n", "        if true then\n")})
  local _, z = npc("Di")
  local sq = place(5, 5, sink(0))
  BanditsNPC.Routine.DrinkAt(z, sq, 70)
  return book() ~= nil
end)())
local function stockWith(src, spots)
  boot({src = src})
  for i = 1, 3 do npc("M" .. i) end
  local list = {}
  for i, s in ipairs(spots) do local _, sp = place(20 + i, 20, s); list[#list + 1] = sp end
  SPOTS.home = list
  STORES[1] = {site = "home", water = true, byType = {["Base.WaterBottle"] = {water = 9.5}}}
  return Th.stock(true)
end
do
  local fb = barrel(150)
  local st = stockWith(nil, {fb, sink(20), plumbed(fb), barrel(100, {dirty = true})})
  local st2 = stockWith(nil, {tap()})
  expect("L the stock probes pass unmutated", near(st.litres, 159.5) and st2.endless == true)
end
expect("L mutation: a running tap counted as stored water -> the taps check fails",
  stockWith(mutate("if a and a >= CFG.ENDLESS then return \"endless\", nil, \"taps\" end", ""), {tap()}).endless ~= true)
expect("L mutation: plumbed fixtures counted -> the 159.5 l check fails", (function()
  local fb = barrel(150)
  return not near(stockWith(mutate("    if piped then return nil end\n", ""), {fb, sink(20), plumbed(fb)}).litres, 159.5)
end)())
expect("L mutation: water spots not checked for clean -> the dirty-barrel check fails",
  not near(stockWith(mutate("        if not clean then return nil end\n", ""), {barrel(150), barrel(100, {dirty = true})}).litres, 159.5))
expect("L mutation: the stock counted fresh every call -> the 5 s check fails", (function()
  boot({src = mutate("if not fresh and M._st and M._stAt and now >= M._stAt and now - M._stAt < CFG.STOCK_MS then return M._st end", "")})
  local b0 = barrel(40)
  local _, sp = place(21, 20, b0); SPOTS.home = {sp}
  STORES[1] = {site = "home", water = true, byType = {}}
  Th.stock(true); b0.fc.a = 10
  return not near(Th.stock(false).spotsL, 40)
end)())
local function cardWith(src76, litres)
  boot({src76 = src76})
  for i = 1, 3 do npc("M" .. i) end
  local _, sp = place(21, 20, barrel(litres)); SPOTS.home = {sp}
  STORES[1] = {site = "home", water = true, byType = {}}
  return E.handsOff(PLAYER)
end
expect("L the card probes pass unmutated", waterNeed(cardWith(nil, 150)) == nil and waterNeed(cardWith(nil, 6)).tone == "bad")
expect("L mutation: the water card shown at any days -> the 25-days check fails",
  waterNeed(cardWith(mutate("if d < CFG.FOOD_CARD_DAYS then\n        local tip = \"Each crew member drinks",
    "if true then\n        local tip = \"Each crew member drinks", SRC2), 150)) ~= nil)
expect("L mutation: the water card never red -> the 1-day check fails", (function()
  local c = waterNeed(cardWith(mutate('tone = (d < CFG.FOOD_RED_DAYS) and "bad" or nil, key = "water"', 'tone = nil, key = "water"', SRC2), 6))
  return not (c and c.tone == "bad")
end)())
expect("L mutation: the water card put first -> the after-the-food check fails", (function()
  boot({src76 = mutate("table.insert(v.needs, nAt, cw.need)", "table.insert(v.needs, 1, cw.need)", SRC2)})
  for i = 1, 3 do npc("M" .. i) end
  local _, sp = place(21, 20, barrel(6)); SPOTS.home = {sp}
  STORES[1] = {site = "home", water = true, byType = {}}
  E.foodCard = function() return {need = {text = "Food for 1 day", key = "food"}} end
  local v = E.handsOff(PLAYER)
  return v.needs[1].key ~= "food"
end)())
expect("L mutation: the one water figure from the books, not the model -> the 6 l check fails", (function()
  boot({src76 = mutate("if w.realistic and tonumber(w.crew) then w.perDay", "if false then w.perDay", SRC2)})
  for i = 1, 3 do npc("M" .. i) end
  local _, sp = place(21, 20, barrel(20)); SPOTS.home = {sp}
  STORES[1] = {site = "home", water = true, byType = {}}
  E.noteDrank(CREW[1].b, nil, 0.84)
  return not near(E.economy(7, true).water.perDay, 6)
end)())
expect("L mutation: the water card reads its own water, not the window's -> the 9 l check fails", (function()
  boot({src76 = mutate("if not (type(w) == \"table\" and w.realistic) then", "if true then", SRC2)})
  for i = 1, 3 do npc("M" .. i) end
  local _, sp = place(21, 20, barrel(20)); SPOTS.home = {sp}
  STORES[1] = {site = "home", water = true, byType = {}}
  local c = waterNeed(E.handsOff(PLAYER, {water = {realistic = true, crew = 3, perDay = 6, read = true, stockL = 9, daysLeft = 1.5}}))
  return not (c and c.text:find("9 l stored", 1, true))
end)())
expect("L mutation: the console line every game start -> the once check fails", (function()
  boot({src = mutate("        if M._said then return end\n", "")})
  fire("OnGameStart"); fire("OnGameStart")
  return countLines("[EmpireCrewThirst]") ~= 1
end)())

realprint(n .. " checks, " .. fails .. " failed")
if fails > 0 then os.exit(1) end
