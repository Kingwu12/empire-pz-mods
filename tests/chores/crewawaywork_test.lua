-- Mock test for 84_CrewAwayWork.lua (2 Dec 2026): a forester's felling while King was away is settled when she is back
-- at work. King: "also teh crew away thing is kinda fucked beacuse they stop logging when im away... like do they still do
-- the jbo? didnt we say we can fake it by sure we dont render it but it all calculates after them rendering in?"
-- Covers the rate (a tree's blows at 70 frames, the walk, the log and bundle trips at NPC Crew's action times), the
-- work hours (6:00-22:00, the 7-day cap, a night-only absence), never twice (two looks, two stream-ins, a reload in the
-- middle, King sleeping at the base), rope from her bag then from base storage, the yard full / no yard / no rope, a
-- partly loaded area, no trees left (stumps), asleep on the night plan, downed, rebuilt by presence, the job changed,
-- two bases, an axe that breaks (with and without a spare), the 24-hour wait, a multiplayer client, the books (the real
-- 76) on the right days, one tree a tick, the words for King. Silent felling: no ChopBlow, WeaponHit, WeaponHitEffects or
-- sounding setCondition is ever called and the source names no sound call; trees fall by toppleTree() with no character;
-- the axe wears by the expected value of vanilla's per-blow dice (condition, head, sharpness, the carry between trees,
-- a dulled axe needing more blows, NoGearWear). Mutation probes at the end.
-- Stand-ins follow NPC Crew 3.14.93.1: Squad.Collect entries {brain, zombie, away}, Forestry (ClearZone, WildTrees,
-- BumpTrees, FindStump, RemoveStump, Yards, FreeYardTile, YARD_OFF, YARD_ROT, SetRopeItems), Skills.WearHeldWeapon (sync
-- puts the stored condition, head and sharpness on the axe in hand; store keeps them and at 0 runs the break path: a
-- spare from the bag or no axe), NoGearWear, Persistence.Consumed, IsRope, Usable, Haul.MaxCarry; 75's base read
-- (whenRead, _cu.siteOf / takeItem); 81_CrewSleep's dayProg. The game jar's IsoTree.toppleTree() (the tree off its
-- square, its drop on its own tile, a Jumbo stump), getHealth/setHealth, and the axe's getTreeDamage (TreeDamage x
-- (sharpness + 1) / 2, at least 1), damage-check inputs and silent setConditionNoSound.
-- Run: NODE_PATH=$HOME/node_modules node tests/chores/runner.js EmpireQoL/42/media/lua/client/84_CrewAwayWork.lua \
--          tests/chores/crewawaywork_test.lua EmpireQoL/42/media/lua/client/76_CrewEconomy.lua
assert(type(SRC2) == "string" and SRC2:find("EmpireCrewEconomy", 1, true), "76_CrewEconomy.lua as the 3rd argument")
local SRC84, SRC76 = SRC, SRC2
local lines = {}
local realprint = print
function print(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end; lines[#lines + 1] = table.concat(t, " ") end
local n, fails = 0, 0
local function expect(name, c, detail)
  n = n + 1
  if c then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name .. (detail ~= nil and (" -- " .. tostring(detail)) or "")) end
end
local function near(a, b, tol) return type(a) == "number" and type(b) == "number" and math.abs(a - b) < (tol or 1e-6) end
local function jlist(t) return {size = function() return #t end, get = function(_, i) return t[i + 1] end} end
local function countLines(pat) local c = 0; for _, l in ipairs(lines) do if l:find(pat, 1, true) then c = c + 1 end end; return c end
local function lastLine(pat) for i = #lines, 1, -1 do if lines[i]:find(pat, 1, true) then return lines[i] end end return nil end
local function plainReplace(s, a, b)
  local i, j = s:find(a, 1, true)
  assert(i, "mutation anchor not found: " .. a)
  return s:sub(1, i - 1) .. b .. s:sub(j + 1)
end

-- ---------- the world, made fresh for each scenario ----------
local START = 7                  -- the world began at 7:00 (world hour 0)
local W, MS, MPD = 0, 1000, 60   -- world hours, real ms, minutes a game day
local function at(day, hour) W = (day - 1) * 24 + hour - START end
local mp = false
local SQ, LOADED_X, NILGET, WEAR, CONSUMED, BUMPS = {}, nil, 0, 0, {}, 0
local TOPPLES, LOUD, SOUNDCOND, NOWEAR = 0, 0, 0, false
local EV, MD, HALOS, BOOKED, READS, STORE_ROPES, CREW, YARDS = {}, {}, {}, {}, {}, 0, {}, {}
local SITE = {x = 120, y = 120, z = 0}

local function key(x, y) return x .. "," .. y end
local function loaded(x, y) return LOADED_X == nil or x < LOADED_X end
local function newItem(ft)
  local it = {ft = ft, md = {}}
  function it.getFullType() return it.ft end
  function it.getModData() return it.md end
  function it.setWorldZRotation(_, r) it.rot = r end
  return it
end
local function square(x, y)
  local k = key(x, y)
  local sq = SQ[k]
  if sq then return sq end
  sq = {x = x, y = y, objs = {}}
  function sq.getTree() return sq.tree end
  function sq.getWorldObjects() return jlist(sq.objs) end
  function sq.AddWorldInventoryItem(_, ft, ox, oy, oz)
    local it = newItem(ft)
    it.ox, it.oy = ox, oy
    local w = {item = it}
    function w.getItem() return it end
    function w.setIgnoreRemoveSandbox(_, v) w.ignore = v end
    function w.transmitCompleteItemToClients() w.sent = true end
    function it.getWorldItem() return w end
    sq.objs[#sq.objs + 1] = w
    return it
  end
  function sq.transmitRemoveItemFromSquare(_, w)
    for i = #sq.objs, 1, -1 do if sq.objs[i] == w then table.remove(sq.objs, i) end end
  end
  SQ[k] = sq
  return sq
end
local function drop(sq, ft) sq:AddWorldInventoryItem(ft, 0.5, 0.5, 0) end
local function countOn(x, y, ft)
  local sq = SQ[key(x, y)]
  local c = 0
  if sq then for _, w in ipairs(sq.objs) do if w.item.ft == ft then c = c + 1 end end end
  return c
end
local function countAll(ft) local c = 0; for _, sq in pairs(SQ) do for _, w in ipairs(sq.objs) do if w.item.ft == ft then c = c + 1 end end end; return c end
local function allItems(ft) local t = {}; for _, sq in pairs(SQ) do for _, w in ipairs(sq.objs) do if w.item.ft == ft then t[#t + 1] = {it = w.item, w = w, sq = sq} end end end; return t end
local function plant(x, y, hp, logs, jumbo)
  local sq = square(x, y)
  local t = {health = hp or 560, logs = logs or 4, jumbo = jumbo}
  function t.getHealth() return t.health end
  function t.setHealth(_, v) t.health = math.max(0, v) end
  -- the game jar's toppleTree(): toppleTree(null) -- with a character it would play FallingTree through them
  function t.toppleTree(self, chr)
    assert(self == t and chr == nil, "toppleTree with a character")
    TOPPLES = TOPPLES + 1
    sq.tree = nil
    for _ = 1, t.logs do drop(sq, "Base.Log") end
    drop(sq, "Base.TreeBranch2"); drop(sq, "Base.Twigs"); drop(sq, "Base.Splinters")
    if t.jumbo then sq.stump = true end
  end
  function t.WeaponHit() LOUD = LOUD + 1 end
  function t.WeaponHitEffects() LOUD = LOUD + 1 end
  sq.tree = t
  return t
end
local function treesLeft(z) local c = 0; for _, sq in pairs(SQ) do if sq.tree then c = c + 1 end end; return c end

-- o: clc (ConditionLowerChance, 50), mm (maintenance mod), sharp + inc (sharpness), head + hclc (head condition)
local function axe(td, cond, o)
  o = o or {}
  local a = newItem(o.ft or "Base.Axe")
  a.td, a.cond, a.clc, a.mm = td or 35, cond or 1000, o.clc or 50, o.mm or 0
  a.sharp, a.inc, a.head, a.hclc = o.sharp, o.inc or 0, o.head, o.hclc or 50
  function a.getTreeDamage()
    if a.sharp then return math.max(1, math.floor(a.td * (a.sharp + 1) / 2)) end
    return a.td
  end
  function a.hasTag(_, tag) return tag == "CHOP_TREE" end
  function a.getCondition() return a.cond end
  function a.setConditionNoSound(_, v) a.cond = math.max(0, v) end
  -- the sounding one: a lower condition plays the item's damage or break sound in the game
  function a.setCondition(_, v) if v < a.cond then SOUNDCOND = SOUNDCOND + 1 end; a.cond = math.max(0, v) end
  function a.getConditionLowerChance() return a.clc end
  function a.getMaintenanceMod(_, eq, chr) assert(eq == true and chr, "getMaintenanceMod(true, her)"); return a.mm end
  function a.hasSharpness() return a.sharp ~= nil end
  function a.getSharpness() return a.sharp end
  function a.setSharpness(_, v) assert(a.sharp ~= nil, "setSharpness on an axe without"); a.sharp = math.max(0, v) end
  function a.getSharpnessIncrement() return a.inc end
  function a.hasHeadCondition() return a.head ~= nil end
  function a.getHeadCondition() return a.head end
  function a.getHeadConditionLowerChance() return a.hclc end
  function a.setHeadCondition(_, v) a.head = math.max(0, v); if a.head <= 0 then a:setCondition(0) end end
  function a.isOfWeaponCategory(_, c) return c == "AXE" end
  return a
end
local function member(uid, name, x, y, zone)
  local z = {x = x, y = y, inv = {}, id = 9000 + #CREW}
  local b = {npcUid = uid, fullname = name, program = {name = "NPCForest"}, cz = zone}
  z.brain = b
  z.primary = axe()
  z.spares, z.wl, z.store = {}, 0, {}
  function z.getWeaponLevel(_, ax) assert(ax, "getWeaponLevel(nil)"); return z.wl end
  function z.hasTrait(_, tr) return z.trait == tr end
  function z.getX() return z.x + 0.5 end
  function z.getY() return z.y + 0.5 end
  function z.getPrimaryHandItem() return z.primary end
  function z.getInventory()
    local inv = {}
    function inv.getItems() return jlist(z.inv) end
    function inv.Remove(_, it) for i = #z.inv, 1, -1 do if z.inv[i] == it then table.remove(z.inv, i) end end end
    function inv.contains(_, it) for _, x in ipairs(z.inv) do if x == it then return true end end return false end
    function inv.getMaxWeight() return 20 end
    return inv
  end
  local m = {z = z, b = b, loaded = true}
  CREW[#CREW + 1] = m
  return m
end
local function ropes(m, k) for _ = 1, k do m.z.inv[#m.z.inv + 1] = newItem("Base.Rope") end end
local function rect(x1, y1, x2, y2) return {x1 = x1, y1 = y1, x2 = x2, y2 = y2, z = 0, fid = 1, sk = "k"} end
local function rowOfTrees(x1, x2, y, hp, logs) for x = x1, x2 do plant(x, y, hp, logs) end end

local function fresh(src)
  W, MS, MPD, mp = 0, 1000, 60, false
  SQ, LOADED_X, NILGET, WEAR, CONSUMED, BUMPS = {}, nil, 0, 0, {}, 0
  TOPPLES, LOUD, SOUNDCOND, NOWEAR = 0, 0, 0, false
  CharacterTrait, WeaponCategory = nil, nil
  EV, MD, HALOS, BOOKED, READS, STORE_ROPES, CREW, YARDS = {}, {}, {}, {}, {}, 0, {}, {}
  lines = {}
  function isClient() return mp end
  function getTimestampMs() return MS end
  function getGameTime()
    return {getWorldAgeHours = function() return W end, getTimeOfDay = function() return (W + START) % 24 end,
            getMinutesPerDay = function() return MPD end}
  end
  function getSpecificPlayer() return {} end
  function getCell() return {getGridSquare = function(_, x, y, z) if not loaded(x, y) then return nil end return square(x, y) end} end
  function getScriptManager() return {FindItem = function(_, ft) return {getActualWeight = function() return 5 end} end} end
  HaloTextHelper = {addTextWithArrow = function(_, m) HALOS[#HALOS + 1] = m end, getColorGreen = function() return "g" end}
  ItemTag = {CHOP_TREE = "CHOP_TREE"}
  ModData = {getOrCreate = function(k) MD[k] = MD[k] or {}; return MD[k] end, exists = function(k) return MD[k] ~= nil end,
             get = function(k) return MD[k] end}
  Events = setmetatable({}, {__index = function(t, name)
    local list = {}
    EV[name] = list
    local e = {Add = function(f) list[#list + 1] = f end,
               Remove = function(f) for i = #list, 1, -1 do if list[i] == f then table.remove(list, i) end end end}
    rawset(t, name, e)
    return e
  end})
  BanditBrain = {Get = function(z) if z == nil then NILGET = NILGET + 1; error("BanditBrain.Get(nil)") end return z.brain end}
  BanditUtils = {GetZombieID = function(z) return z.id end}
  local F = {CLEAR_STUMPS = true, YARD_OFF = {{0.5, 0.3}, {0.5, 0.7}, {0.3, 0.5}, {0.7, 0.5}}, YARD_ROT = 0}
  function F.ClearZone(b) return b.cz end
  function F.WildTrees(zone)
    local list, unl = {}, false
    for y = zone.y1, zone.y2 do for x = zone.x1, zone.x2 do
      if not loaded(x, y) then unl = true
      else local sq = SQ[key(x, y)]; if sq and sq.tree then list[#list + 1] = {x = x, y = y, z = 0} end end
    end end
    return list, unl, 0
  end
  function F.BumpTrees() BUMPS = BUMPS + 1 end
  function F.FindStump(zone, skip)
    for y = zone.y1, zone.y2 do for x = zone.x1, zone.x2 do
      local sq = loaded(x, y) and SQ[key(x, y)]
      if sq and sq.stump and not (skip and skip(x, y, 0)) then return {x = x, y = y, z = 0} end
    end end
    return nil
  end
  function F.RemoveStump(x, y, z, uid, zid)
    local sq = SQ[key(x, y)]
    if not (sq and sq.stump) then return false end
    sq.stump = false
    drop(sq, "Base.UnusableWood")
    return true
  end
  function F.StumpRefused() return false end
  function F.Yards(b) return YARDS end
  function F.FreeYardTile(zone)
    for y = zone.y1, zone.y2 do for x = zone.x1, zone.x2 do
      if loaded(x, y) then
        local have = countOn(x, y, "Base.LogStacks4")
        if have < 2 then return {x = x, y = y, z = 0, n = have} end
      end
    end end
    return nil
  end
  function F.SetRopeItems(it, types) it.md.ropeItems = {}; for i, t in ipairs(types) do it.md.ropeItems[i] = t end; return #types end
  BanditsNPC = {Forestry = F}
  BanditsNPC.Squad = {Collect = function()
    local out = {}
    for _, m in ipairs(CREW) do
      if m.loaded then out[#out + 1] = {brain = m.b, zombie = m.z, away = false, name = m.b.fullname}
      else out[#out + 1] = {brain = m.b, zombie = nil, away = true, name = m.b.fullname} end
    end
    return out
  end}
  function BanditsNPC.ChopBlow() LOUD = LOUD + 1; return true end      -- the loud live blow: never called by the settle
  function BanditsNPC.NoGearWear() return NOWEAR end
  -- NPC Crew's wearHeldWeapon: the stored values per weapon; sync puts them on the axe in hand, store keeps lower ones
  -- (not under NoGearWear) and at condition 0 runs the break path (a spare from her bag into her hand, or none)
  BanditsNPC.Skills = {WearHeldWeapon = function(z, mode)
    WEAR = WEAR + 1
    local w = z.primary
    if not w then return end
    local st = z.store[w]
    if mode == "sync" then
      if st then w.cond, w.head, w.sharp = st.c, st.h, st.s end
      return
    end
    if mode ~= "store" or NOWEAR then return end
    z.store[w] = {c = w.cond, h = w.head, s = w.sharp}
    if w.cond <= 0 then z.inv[#z.inv + 1] = w; z.primary = table.remove(z.spares) end
  end}
  BanditsNPC.Persistence = {Consumed = function(z, types, why) CONSUMED[#CONSUMED + 1] = {n = #types, t1 = types[1], why = why} end}
  function BanditsNPC.IsRope(it) return it.ft == "Base.Rope" or it.ft == "Base.SheetRope" end
  function BanditsNPC.Usable(it) return it.cond == nil or it.cond > 0 end
  BanditsNPC.Haul = {MaxCarry = function() return 20 end}
  EmpireCrewSleep = {dayProg = function(b) return b.dayProg end}
  -- 75's base read: the callback comes on a later tick, as a sliced read's does
  EmpireCrewWork = {_reads = {}, whenRead = function(site, p, cb, sliced) READS[#READS + 1] = {cb = cb, sliced = sliced} end}
  EmpireCrewWork._cu = {
    siteOf = function(z) return SITE end,
    takeItem = function(bc, ft)
      local e = bc.byType[ft]
      if not (e and e.n > 0) then return nil end
      e.n = e.n - 1
      STORE_ROPES = STORE_ROPES - 1
      return newItem(ft)
    end}
  EmpireCrewEconomy = nil
  local f76 = assert(load(SRC76, "76_CrewEconomy"))
  f76()
  local orig = EmpireCrewEconomy.noteGathered
  EmpireCrewEconomy.noteGathered = function(b, job, ft, k, day)
    local ok = orig(b, job, ft, k, day)
    BOOKED[#BOOKED + 1] = {job = job, ft = ft, n = k, day = day, ok = ok, uid = b.npcUid}
    return ok
  end
  EmpireCrewAwayWork = nil
  local f = assert(load(src or SRC84, "84_CrewAwayWork"))
  f()
  return EmpireCrewAwayWork
end
local function flushReads()
  local r = READS
  READS = {}
  for _, x in ipairs(r) do x.cb({byType = {["Base.Rope"] = {n = STORE_ROPES}}}) end
end
local function ticks(max)
  local k = 0
  for _ = 1, (max or 20000) do
    local h = EV.OnTick or {}
    if #h == 0 then return k end
    MS = MS + 400
    flushReads()
    local copy = {}
    for i, f in ipairs(h) do copy[i] = f end
    for _, f in ipairs(copy) do f() end
    k = k + 1
  end
  return k
end
local function look() EmpireCrewAwayWork.watch() end
-- the clock walks to day/hour with a look every ten game minutes (members still loaded are stamped on the way)
local function upTo(day, hour)
  local target = (day - 1) * 24 + hour - START
  while W + 1 / 6 < target - 1e-9 do W = W + 1 / 6; look() end
  W = target
end
local function rec(uid) return MD.EmpireCrewAwayWork and MD.EmpireCrewAwayWork.m[uid] end
local function felled(name) local l = lastLine(name .. " (forester):"); return l and tonumber(l:match("felled (%d+) trees")) end
local function booked(uid)
  local logs, days = 0, {}
  for _, e in ipairs(BOOKED) do
    if e.uid == uid and e.ft == "Base.Log" and e.ok then logs = logs + e.n; days[e.day] = (days[e.day] or 0) + e.n end
  end
  return logs, days
end
local TREE_S = 16 * 70 / 60                 -- a 560-health tree, Base.Axe (35): 16 blows of 70 frames
local SPH = MPD * 60 / 24                   -- 150 real seconds a game hour at a 60-minute day

-- ===== 1. away 1 hour by day, no rope: the felling rate alone =====
local function sNoRope(src)
  local M = fresh(src)
  rowOfTrees(100, 119, 100)
  local ana = member("u1", "Ana Lopez", 100, 100, rect(100, 100, 119, 100))
  YARDS = {rect(130, 100, 131, 100)}
  at(1, 8); look()
  ana.loaded = false
  at(1, 9); look()
  ana.loaded = true
  look()
  local k = ticks()
  return {M = M, trees = 20 - treesLeft(), logs = countAll("Base.Log"), k = k, ana = ana}
end
local r1 = sNoRope()
-- 1 work hour = 150 s: the first tree 18.67 s (she stands at it), each next one 18.67 + 0.5 s walking (1 tile at 2.0)
local want1 = 1 + math.floor((SPH - TREE_S) / (TREE_S + 0.5))
expect("1h no rope: the trees of one work hour are felled (" .. want1 .. ")", r1.trees == want1, r1.trees)
expect("1h no rope: about 7 trees a game hour, as the docs say", want1 == 7, want1)
expect("1h no rope: every log lies on its tree's own tile", r1.logs == 4 * r1.trees and countOn(100, 100, "Base.Log") == 4, r1.logs)
expect("1h no rope: the plan said 1.0 work hours", lastLine("Ana Lopez (forester): 1 h away, 1.0 work hours to settle") ~= nil, lastLine("work hours to settle"))
expect("1h no rope: done, the time used up", lastLine("done: the time away is used up") ~= nil, lastLine("Ana Lopez (forester):"))
expect("1h no rope: halo line", HALOS[1] == "While you were away: Ana felled 7 trees (28 logs; 28 logs where they fell: no rope)", HALOS[1])
expect("1h no rope: no she/her in any line", (function()
  for _, l in ipairs(lines) do if l:find("%f[%a]she%f[%A]") or l:find("%f[%a]her%f[%A]") then return false end end
  for _, l in ipairs(HALOS) do if l:find("%f[%a]she%f[%A]") or l:find("%f[%a]her%f[%A]") then return false end end
  return true end)())
local lg, dy = booked("u1")
expect("1h no rope: the logs go into 76's books on day 1 under forest", lg == 28 and dy[1] == 28, lg)
expect("1h no rope: 76 holds them", MD.EmpireCrewEconomy and MD.EmpireCrewEconomy.days["1"]
  and MD.EmpireCrewEconomy.days["1"].got.forest and MD.EmpireCrewEconomy.days["1"].got.forest["Base.Log"] == 28)
expect("1h no rope: one tree a tick, then the tick handler is off", r1.k >= 7 and #(EV.OnTick or {}) == 0 and not r1.M.ticking(), r1.k)
expect("1h no rope: 16 blows a tree counted, wear synced and stored once a tree (the 8th synced, then too long)", WEAR == 2 * 7 + 1
  and lastLine("felled 7 trees (16.0 blows a tree)") ~= nil, WEAR .. " " .. tostring(lastLine("blows a tree")))
expect("1h no rope: silent: every tree by toppleTree() with no character; no ChopBlow, WeaponHit or WeaponHitEffects",
  TOPPLES == 7 and LOUD == 0, TOPPLES .. "/" .. LOUD)
expect("1h no rope: the axe worn without its damage sound (setConditionNoSound), by the expected 1 in 100 a blow",
  SOUNDCOND == 0 and r1.ana.z.primary.cond == 1000 - 1 and near(rec("u1").wear.c, 0.12, 1e-9),
  r1.ana.z.primary.cond .. " " .. tostring(rec("u1").wear and rec("u1").wear.c))
expect("1h no rope: the forest scan is told after each tree", BUMPS >= 7, BUMPS)
expect("1h no rope: the settle is over (no pend left)", rec("u1") and rec("u1").pend == nil)
expect("1h no rope: BanditBrain.Get never with nil", NILGET == 0, NILGET)
look(); ticks()
expect("1h no rope: a second look settles nothing more", 20 - treesLeft() == 7, treesLeft())

-- ===== 2. one tree, rope in her bag, a yard: the exact cost of a tree and its bundle =====
local function sOneBundle(src)
  local M = fresh(src)
  plant(100, 100)
  local ana = member("u1", "Ana Lopez", 100, 100, rect(100, 100, 103, 100))
  ropes(ana, 2)
  YARDS = {rect(130, 100, 131, 100)}
  at(1, 8); look(); ana.loaded = false
  at(1, 12); ana.loaded = true; look()
  ticks()
  return {M = M, ana = ana}
end
local r2 = sOneBundle()
local p2 = rec("u1") and rec("u1").pend
-- the heap is the middle of the area (101,100); 3 logs a trip (75 % of 20 / 5); one bundle a trip (75 % of 20 / 12)
local logsS = 4 * ((130 + 130) / 60 + 2 * 1 / 2.0 / 3)
local bundleS = (160 + 130 + 130) / 60 + 2 * 29 / 2.0 / 1
expect("bundle: the log is tied and stacked in the yard", countOn(130, 100, "Base.LogStacks4") == 1 and countAll("Base.Log") == 0, countAll("Base.Log"))
expect("bundle: the time charged is the tree + 4 log trips + the tie and the yard trip",
  p2 and near((p2.cur - p2.from) * SPH, TREE_S + logsS + bundleS, 1e-6), p2 and (p2.cur - p2.from) * SPH)
local st = allItems("Base.LogStacks4")[1]
expect("bundle: NPC Crew's slot offset, rotation, kept from the sandbox remover, sent",
  st and st.it.ox == 0.5 and st.it.oy == 0.3 and st.it.rot == 0 and st.w.ignore == true and st.w.sent == true)
expect("bundle: the ropes are written into the bundle", st and st.it.md.ropeItems and #st.it.md.ropeItems == 2 and st.it.md.ropeItems[1] == "Base.Rope")
expect("bundle: two ropes out of the bag, booked with NPC Crew's Consumed", #r2.ana.z.inv == 0 and CONSUMED[1]
  and CONSUMED[1].n == 2 and CONSUMED[1].why == "buendel", #r2.ana.z.inv)
expect("bundle: no base read needed with rope in the bag", #READS == 0)
expect("bundle: branches and twigs stay where they fell", countOn(100, 100, "Base.TreeBranch2") == 1 and countOn(100, 100, "Base.Twigs") == 1)
expect("bundle: the area is bare: waiting for the live job to finish it", lastLine("nothing left to fell") ~= nil, lastLine("Ana Lopez (forester):"))
expect("bundle: halo", HALOS[1] == "While you were away: Ana felled 1 tree (4 logs; 1 bundle tied and stacked in the wood yard)", HALOS[1])
-- next look: nothing printed again, nothing felled
local before2 = #lines
at(1, 12 + 1 / 6); look(); ticks()
expect("bundle: the same wait is not printed again at the next look", #lines == before2, lines[#lines])

-- ===== 3. rope from base storage, through 75's base read =====
local function sStoreRope(src, storeN)
  local M = fresh(src)
  rowOfTrees(100, 104, 100)
  local ana = member("u1", "Ana Lopez", 100, 100, rect(100, 100, 104, 100))
  YARDS = {rect(130, 100, 133, 100)}
  STORE_ROPES = storeN
  at(1, 8); look(); ana.loaded = false
  at(1, 18); ana.loaded = true; look()
  ticks()
  return {M = M}
end
sStoreRope(nil, 6)
expect("storage rope: 5 trees, 20 logs, 5 bundles wanted, 3 tied with the 6 ropes in storage",
  countAll("Base.LogStacks4") == 3 and STORE_ROPES == 0 and countAll("Base.Log") == 8, countAll("Base.LogStacks4") .. " " .. STORE_ROPES)
expect("storage rope: the rest lie where they fell: no rope", lastLine("8 logs where they fell (no rope)") ~= nil, lastLine("Ana Lopez (forester):"))
expect("storage rope: no Consumed for storage rope (it never was in the bag)", #CONSUMED == 0)
expect("storage rope: halo", HALOS[1] == "While you were away: Ana felled 5 trees (20 logs; 3 bundles tied and stacked in the wood yard, 8 logs where they fell: no rope)", HALOS[1])

-- ===== 4. the yard full, no yard =====
local function sYard(src, yards)
  local M = fresh(src)
  rowOfTrees(100, 104, 100)
  local ana = member("u1", "Ana Lopez", 100, 100, rect(100, 100, 104, 100))
  ropes(ana, 10)
  YARDS = yards
  at(1, 8); look(); ana.loaded = false
  at(1, 18); ana.loaded = true; look()
  ticks()
  return {M = M}
end
sYard(nil, {rect(130, 100, 130, 100)})
expect("yard full: two bundles fit the one tile, the rest wait", countAll("Base.LogStacks4") == 2 and countAll("Base.Log") == 12, countAll("Base.LogStacks4"))
expect("yard full: said", lastLine("12 logs where they fell (the wood yard is full)") ~= nil, lastLine("Ana Lopez (forester):"))
sYard(nil, {})
expect("no yard: all 20 logs where they fell", countAll("Base.LogStacks4") == 0 and countAll("Base.Log") == 20)
expect("no yard: said", lastLine("(no wood yard)") ~= nil, lastLine("Ana Lopez (forester):"))
expect("no yard: halo", HALOS[1] == "While you were away: Ana felled 5 trees (20 logs; 20 logs where they fell: no wood yard)", HALOS[1])

-- ===== 5. the 7-day cap, a night-only absence, days in the books =====
local function sLong(src, days)
  local M = fresh(src)
  for y = 100, 139 do rowOfTrees(100, 139, y) end   -- 1600 trees: more than a week can fell
  local ana = member("u1", "Ana Lopez", 100, 100, rect(100, 100, 139, 139))
  YARDS = {}
  at(1, 8); look(); ana.loaded = false
  at(1 + days, 8); ana.loaded = true; look()
  local k = ticks(40000)
  return {M = M, k = k}
end
local r5 = sLong(nil, 10)
expect("10 days away: 7 days of work hours (112) are settled", lastLine("240 h away, 112.0 work hours to settle (6:00-22:00, the last 7 days)") ~= nil,
  lastLine("work hours to settle"))
local lg5, dy5 = booked("u1")
expect("10 days away: logs booked on days 4-11 only (76 keeps 8 days)", dy5[3] == nil and (dy5[4] or 0) > 0 and (dy5[10] or 0) > 0 and dy5[11] ~= nil, lg5)
expect("10 days away: every tree's logs booked", lg5 == countAll("Base.Log"), lg5 .. "/" .. countAll("Base.Log"))
local t5 = 1600 - treesLeft()
expect("10 days away: about 7 trees a work hour x 112", t5 > 7 * 112 * 0.9 and t5 < 8 * 112, t5)
expect("10 days away: one tree a tick (no frame does a week)", r5.k >= t5, r5.k)
local function sNight(src)
  local M = fresh(src)
  rowOfTrees(100, 119, 100)
  local ana = member("u1", "Ana Lopez", 100, 100, rect(100, 100, 119, 100))
  at(1, 22); look(); ana.loaded = false
  at(2, 5); ana.loaded = true; look(); ticks()
  return {trees = 20 - treesLeft()}
end
local r5n = sNight()
expect("away 22:00-5:00: all of it at night, nothing settled", r5n.trees == 0 and lastLine("all of it at night") ~= nil, r5n.trees)
-- days: away from day 1 20:00 to day 3 8:00 = 2 + 16 + 2 work hours
local function sDays(src)
  local M = fresh(src)
  for y = 100, 119 do rowOfTrees(100, 119, y) end
  local ana = member("u1", "Ana Lopez", 100, 100, rect(100, 100, 119, 119))
  YARDS = {}
  at(1, 20); look(); ana.loaded = false
  at(3, 8); ana.loaded = true; look(); ticks()
  return {}
end
sDays()
local _, dy6 = booked("u1")
expect("days: 20 work hours (2 + 16 + 2)", lastLine("36 h away, 20.0 work hours to settle") ~= nil, lastLine("work hours to settle"))
expect("days: day 1 gets about 2 hours of logs, day 2 about 16, day 3 about 2",
  (dy6[1] or 0) > 0 and (dy6[1] or 0) < (dy6[2] or 0) and (dy6[3] or 0) > 0 and (dy6[3] or 0) < (dy6[2] or 0)
  and (dy6[2] or 0) > 6 * (dy6[1] or 0), (dy6[1] or 0) .. "/" .. (dy6[2] or 0) .. "/" .. (dy6[3] or 0))

-- ===== 6. never twice: King sleeping at the base, two stream-ins, a reload in the middle =====
local function sSleep(src)
  local M = fresh(src)
  rowOfTrees(100, 119, 100)
  local ana = member("u1", "Ana Lopez", 100, 100, rect(100, 100, 119, 100))
  at(1, 21)
  for i = 0, 6 * 10 do W = (1 - 1) * 24 + 21 - START + i / 6; look() end   -- ten hours of ten-minute looks, all loaded
  ticks()
  return {trees = 20 - treesLeft()}
end
expect("King sleeping or fast-forwarding at the base: no gap, nothing settled", sSleep().trees == 0)
local function sTwice(src)
  local M = fresh(src)
  rowOfTrees(100, 139, 100)
  local ana = member("u1", "Ana Lopez", 100, 100, rect(100, 100, 139, 100))
  at(1, 8); look(); ana.loaded = false
  at(1, 9); ana.loaded = true; look(); look(); ticks()
  local a = 40 - treesLeft()
  ana.loaded = false
  at(1, 11); ana.loaded = true; look(); look(); ticks()
  return {a = a, b = 40 - treesLeft()}
end
local r6 = sTwice()
expect("two stream-ins: the first settles 1 work hour", r6.a == 7, r6.a)
expect("two stream-ins: the second only its own 2 hours (two looks each)", r6.b - r6.a >= 13 and r6.b - r6.a <= 15, r6.b - r6.a)
local function sReload(src, cut)
  local M = fresh(src)
  rowOfTrees(100, 139, 100)
  local ana = member("u1", "Ana Lopez", 100, 100, rect(100, 100, 139, 100))
  at(1, 8); look(); ana.loaded = false
  at(1, 11); ana.loaded = true; look()
  if cut then
    ticks(4)                                    -- a few trees, then the game is saved and loaded again
    EV = {}
    local keep = MD
    Events = setmetatable({}, getmetatable(Events))
    EmpireCrewAwayWork = nil
    assert(load(src or SRC84, "84_CrewAwayWork"))()
    MD = keep
    for _, f in ipairs(EV.OnGameStart or {}) do f() end
    W = W + 1 / 6; look()
  end
  ticks()
  return {trees = 40 - treesLeft()}
end
local whole = sReload(nil, false).trees
local cut = sReload(nil, true).trees
expect("reload in the middle: the same trees as without (" .. whole .. ")", cut == whole and whole > 0, cut .. " vs " .. whole)

-- ===== 7. partly loaded, no trees left, stumps =====
local function sPartly(src)
  local M = fresh(src)
  rowOfTrees(100, 119, 100)
  local ana = member("u1", "Ana Lopez", 100, 100, rect(100, 100, 119, 100))
  LOADED_X = 104                                 -- 100-103 loaded, the rest beyond the loaded edge
  at(1, 8); look(); ana.loaded = false
  at(1, 18); ana.loaded = true; look(); ticks()
  local a = 20 - treesLeft()
  local waiting = lastLine("part of the area is not loaded") ~= nil
  LOADED_X = nil
  W = W + 1 / 6; look(); ticks()
  return {a = a, waiting = waiting, b = 20 - treesLeft()}
end
local r7 = sPartly()
expect("partly loaded: only the loaded 4 trees, then a wait", r7.a == 4 and r7.waiting, r7.a)
expect("partly loaded: the rest once loaded (same plan)", r7.b == 20, r7.b)
local function sStumps(src)
  local M = fresh(src)
  plant(100, 100, 560, 4, true); plant(101, 100, 560, 4, true); plant(102, 100)
  local ana = member("u1", "Ana Lopez", 100, 100, rect(100, 100, 103, 100))
  at(1, 8); look(); ana.loaded = false
  at(1, 18); ana.loaded = true; look(); ticks()
  return {}
end
sStumps()
expect("stumps: the 2 Jumbo stumps cleared after the trees, one UnusableWood each",
  countAll("Base.UnusableWood") == 2 and not SQ[key(100, 100)].stump and not SQ[key(101, 100)].stump)
expect("stumps: said", HALOS[1] == "While you were away: Ana felled 3 trees (12 logs; 12 logs where they fell: no wood yard), cleared 2 stumps", HALOS[1])
local function sNoTrees(src)
  local M = fresh(src)
  local ana = member("u1", "Ana Lopez", 100, 100, rect(100, 100, 103, 100))
  at(1, 8); look(); ana.loaded = false
  at(1, 18); ana.loaded = true; look(); ticks()
  return {}
end
sNoTrees()
expect("no trees left: nothing felled, no halo, a wait for the live job", #HALOS == 0 and lastLine("nothing left to fell") ~= nil)

-- ===== 8. asleep on the night plan, downed, rebuilt by presence, the job changed, an axe that breaks =====
local function sAsleep(src)
  local M = fresh(src)
  rowOfTrees(100, 139, 100)
  local ana = member("u1", "Ana Lopez", 100, 100, rect(100, 100, 139, 100))
  at(1, 8); look(); ana.loaded = false
  at(1, 23); ana.loaded = true
  ana.b.program = {name = "NPCRoutine"}; ana.b.dayProg = "NPCForest"     -- in bed on 81_CrewSleep's night plan
  look(); ticks()
  local night = 40 - treesLeft()
  local said = countLines("not at the trees right now")
  for i = 1, 6 * 6 do W = W + 1 / 6; look(); ticks() end                  -- the night goes on
  local saidAgain = countLines("not at the trees right now")
  at(2, 6); ana.b.program = {name = "NPCForest"}; ana.b.dayProg = nil
  look(); ticks()
  return {night = night, said = said, saidAgain = saidAgain, day = 40 - treesLeft()}
end
local r8 = sAsleep()
expect("asleep: nothing felled in bed", r8.night == 0, r8.night)
expect("asleep: the wait is said once, not every ten minutes", r8.said == 1 and r8.saidAgain == 1, r8.saidAgain)
expect("asleep: in the morning the 14 work hours (8:00-22:00) are settled", r8.day == 40, r8.day)
local function sDowned(src)
  local M = fresh(src)
  rowOfTrees(100, 119, 100)
  local ana = member("u1", "Ana Lopez", 100, 100, rect(100, 100, 119, 100))
  at(1, 8); look(); ana.loaded = false
  at(1, 9); ana.loaded = true; ana.b.downed = true
  look(); ticks()
  local a = 20 - treesLeft()
  ana.b.downed = nil
  W = W + 1 / 6; look(); ticks()
  return {a = a, b = 20 - treesLeft()}
end
local r8d = sDowned()
expect("downed: nothing felled while down, then the hour once up", r8d.a == 0 and r8d.b == 7, r8d.a .. "/" .. r8d.b)
local function sRebuilt(src)
  local M = fresh(src)
  rowOfTrees(100, 139, 100)
  local ana = member("u1", "Ana Lopez", 100, 100, rect(100, 100, 139, 100))
  at(1, 8); look(); ana.loaded = false
  at(1, 11); ana.loaded = true; look()
  ticks(3)
  -- 82_CrewPresence rebuilds her body: a new body and brain table, the same uid
  local z2 = {}
  for k, v in pairs(ana.z) do z2[k] = v end
  local b2 = {}
  for k, v in pairs(ana.b) do b2[k] = v end
  z2.brain = b2
  ana.z, ana.b = z2, b2
  ticks()
  local mid = 40 - treesLeft()
  W = W + 1 / 6; look(); ticks()
  return {mid = mid, after = 40 - treesLeft()}
end
local r8r = sRebuilt()
expect("rebuilt by presence: the old job stops, the new body carries on, the total as one settle",
  r8r.mid < whole and r8r.after == whole and lastLine("out of range again") ~= nil, r8r.mid .. "/" .. r8r.after .. "/" .. whole)
local function sJob(src)
  local M = fresh(src)
  rowOfTrees(100, 119, 100)
  local ana = member("u1", "Ana Lopez", 100, 100, rect(100, 100, 119, 100))
  at(1, 8); look(); ana.loaded = false
  at(1, 12); ana.loaded = true; ana.b.program = {name = "NPCFish"}
  look(); ticks()
  return {trees = 20 - treesLeft(), said = lastLine("nothing settled: the job changed to NPCFish") ~= nil}
end
local r8j = sJob()
local function sJobIn(src)
  local M = fresh(src)
  rowOfTrees(100, 119, 100)
  local ana = member("u1", "Ana Lopez", 100, 100, rect(100, 100, 119, 100))
  ana.b.program = {name = "NPCFish"}
  at(1, 8); look(); ana.loaded = false
  at(1, 12); ana.loaded = true; ana.b.program = {name = "NPCForest"}
  look(); ticks()
  return {trees = 20 - treesLeft()}
end
expect("made a forester while away (a fisher when last seen): nothing felled for the time away", sJobIn().trees == 0)
expect("job changed while away: nothing settled, said", r8j.trees == 0 and r8j.said, r8j.trees)
local function sAxe(src)
  local M = fresh(src)
  rowOfTrees(100, 119, 100)
  local ana = member("u1", "Ana Lopez", 100, 100, rect(100, 100, 119, 100))
  ana.z.primary = axe(35, 40, {clc = 0})         -- 1 in 0: every blow takes 1; 40 blows left: 2 trees and half of the third
  at(1, 8); look(); ana.loaded = false
  at(1, 12); ana.loaded = true; look(); ticks()
  return {trees = 20 - treesLeft(), hp = SQ[key(102, 100)].tree and SQ[key(102, 100)].tree.health}
end
local r8a = sAxe()
expect("axe breaks: 2 trees, the half-chopped third left standing, a wait for an axe",
  r8a.trees == 2 and r8a.hp == 560 - 8 * 35 and lastLine("no axe in hand") ~= nil, r8a.trees .. " " .. tostring(r8a.hp))

-- ===== the axe: vanilla's per-blow wear as expected values =====
-- one work hour (7 trees of 16 blows with a sharp-less Base.Axe stand-in); setup(ana) runs after fresh()
local function sWear(src, setup)
  local M = fresh(src)
  rowOfTrees(100, 119, 100)
  local ana = member("u1", "Ana Lopez", 100, 100, rect(100, 100, 119, 100))
  if setup then setup(ana) end
  at(1, 8); look(); ana.loaded = false
  at(1, 9); ana.loaded = true; look(); ticks()
  return {trees = 20 - treesLeft(), ana = ana, ax = ana.z.primary}
end
-- level 3 + maintenance 1 = 4, ConditionLowerChance 3: 1 in int(3 x 2 + 4) = 10 a blow, 1.6 a tree, 11.2 for 7 trees
local function carrySetup(ana) ana.z.primary = axe(35, 100, {clc = 3, mm = 1}); ana.z.wl = 3 end
local rw = sWear(nil, carrySetup)
expect("wear: 7 trees take the expected 11.2 condition off 100: 89 kept by NPC Crew's store, 0.2 carried on her record",
  rw.trees == 7 and rw.ax.cond == 89 and rw.ana.z.store[rw.ax] and rw.ana.z.store[rw.ax].c == 89
  and near(rec("u1").wear.c, 0.2, 1e-9) and rec("u1").wear.ft == "Base.Axe",
  rw.trees .. " " .. rw.ax.cond .. " " .. tostring(rec("u1").wear and rec("u1").wear.c))
expect("wear: no sound (setConditionNoSound) and no world sound", SOUNDCOND == 0 and LOUD == 0, SOUNDCOND .. "/" .. LOUD)
-- sharpness: 1 in 2 x int(1 + 0) = 2 a blow takes 0.2, so 0.1 a blow; TreeDamage 41 x (sharpness + 1) / 2:
-- 38, 36, 34, 32 -> a 110-health tree falls on the 4th blow (3 with a sharp axe's 41); condition 1 in 2: 2 of 1000
local function sSharp(src)
  local M = fresh(src)
  plant(100, 100, 110)
  local ana = member("u1", "Ana Lopez", 100, 100, rect(100, 100, 103, 100))
  ana.z.primary = axe(41, 1000, {clc = 1, sharp = 1, inc = 0.2})
  at(1, 8); look(); ana.loaded = false
  at(1, 9); ana.loaded = true; look(); ticks()
  return {trees = 1 - treesLeft(), ax = ana.z.primary}
end
local rs = sSharp()
expect("sharpness: the dulling axe needs 4 blows, not 3, and keeps 0.6 sharpness and 998 condition",
  rs.trees == 1 and lastLine("felled 1 trees (4.0 blows a tree)") ~= nil and near(rs.ax.sharp, 0.6, 1e-9) and rs.ax.cond == 998,
  tostring(lastLine("blows a tree")) .. " " .. tostring(rs.ax.sharp) .. " " .. rs.ax.cond)
-- head condition 5, 1 in int(1 x 2 + 0) = 2 a blow: gone on the 10th blow, which breaks the axe (condition 0)
local rh = sWear(nil, function(ana) ana.z.primary = axe(35, 1000, {head = 5, hclc = 1, clc = 1000}) end)
local hx = rh.ana.z.inv[#rh.ana.z.inv]
expect("head: the axe breaks on the 10th blow; the first tree keeps 560 - 10 x 35 = 210 health; a wait for an axe",
  rh.trees == 0 and SQ[key(100, 100)].tree and SQ[key(100, 100)].tree.health == 210 and rh.ana.z.primary == nil
  and hx and hx.cond == 0 and hx.head == 0 and lastLine("no axe in hand") ~= nil and lastLine("1 axe worn out") ~= nil,
  rh.trees .. " " .. tostring(SQ[key(100, 100)].tree and SQ[key(100, 100)].tree.health))
expect("head: broken without a sound (the condition is 0 before the head reaches 0)", SOUNDCOND == 0, SOUNDCOND)
expect("head: no wear carried past a broken axe", rec("u1").wear == nil)
-- a spare in her bag: the break path hands it over and it finishes the half-felled tree (8 more blows, not 16)
local function sSpare(src)
  local M = fresh(src)
  rowOfTrees(100, 119, 100)
  local ana = member("u1", "Ana Lopez", 100, 100, rect(100, 100, 119, 100))
  local first = axe(35, 40, {clc = 0})
  ana.z.primary = first
  ana.z.spares = {axe(35, 1000)}
  at(1, 8); look(); ana.loaded = false
  at(1, 12); ana.loaded = true; look(); ticks()
  return {trees = 20 - treesLeft(), ana = ana, first = first}
end
local rp = sSpare()
expect("spare axe: the third tree is finished by the spare; all 20 trees in 4 work hours at 16.0 blows a tree",
  rp.trees == 20 and lastLine("felled 20 trees (16.0 blows a tree)") ~= nil and rp.ana.z.primary ~= rp.first
  and rp.first.cond == 0 and lastLine("1 axe worn out") ~= nil, rp.trees .. " " .. tostring(lastLine("blows a tree")))
-- NPC Crew's sandbox NoGearWear: no wear at all, as live
local rn = sWear(nil, function(ana) NOWEAR = true; ana.z.primary = axe(35, 40, {clc = 0}) end)
expect("NoGearWear: the 40-condition axe that would break after 40 blows fells all 7 trees and keeps 40",
  rn.trees == 7 and rn.ax.cond == 40 and rn.ana.z.store[rn.ax] == nil, rn.trees .. " " .. rn.ax.cond)
-- Axeman, as WeaponHit: TreeDamage x 1.5 = 52.5, health truncated each blow: 560 -> 507 -> ... -> 30 -> -22: 11 blows
local ra = sWear(nil, function(ana)
  CharacterTrait, WeaponCategory = {AXEMAN = "AXEMAN"}, {AXE = "AXE"}
  ana.z.trait = "AXEMAN"
end)
expect("Axeman: 11 blows a tree", lastLine("(11.0 blows a tree)") ~= nil, lastLine("blows a tree"))
-- the source itself: nothing that sounds
do
  local code = SRC84:gsub("%-%-[^\n]*", "")
  local bad = {}
  for _, w in ipairs({"addSound", "WorldSoundManager", "playSound", "PlaySound", "PlayWorldSound", "getEmitter", "ChopBlow",
                      "WeaponHit", ":setCondition(", "doBreakSound", "doDamagedSound"}) do
    if code:find(w, 1, true) then bad[#bad + 1] = w end
  end
  local _, all = code:gsub("toppleTree%(", "")
  local _, bare = code:gsub("toppleTree%(%)", "")
  expect("silent by its source: no sound, world sound, loud blow or sounding setCondition in the code; toppleTree() bare",
    #bad == 0 and all == 1 and bare == 1, table.concat(bad, " ") .. " " .. all .. "/" .. bare)
end

local function sExpire(src)
  local M = fresh(src)
  rowOfTrees(100, 119, 100)
  local ana = member("u1", "Ana Lopez", 100, 100, rect(100, 100, 119, 100))
  at(1, 8); look(); ana.loaded = false
  at(1, 12); ana.loaded = true; ana.z.primary = nil; look(); ticks()
  at(2, 12 + 1 / 6); look(); ticks()
  local gone = rec("u1").pend == nil
  ana.z.primary = axe()
  W = W + 1 / 6; look(); ticks()
  return {gone = gone, trees = 20 - treesLeft()}
end
local r8e = sExpire()
expect("no axe for a whole day: the rest is dropped after 24 h, nothing felled later", r8e.gone and r8e.trees == 0
  and lastLine("the rest of the away time is dropped 24 h after the return") ~= nil, tostring(r8e.gone) .. " " .. r8e.trees)

-- ===== 9. two bases, a tree felled live by another forester, a member away, multiplayer =====
local function sTwo(src)
  local M = fresh(src)
  rowOfTrees(100, 119, 100)
  rowOfTrees(500, 519, 500)
  local ana = member("u1", "Ana Lopez", 100, 100, rect(100, 100, 119, 100))
  local ben = member("u2", "Ben Ito", 500, 500, rect(500, 500, 519, 500))
  local cy = member("u3", "Cy Park", 101, 101, rect(100, 100, 119, 100))
  cy.b.clearAt = {x = 101, y = 100}               -- Cy is felling 101,100 live
  local dee = member("u4", "Dee Moss", 900, 900, rect(900, 900, 901, 900))
  dee.loaded = false                               -- Dee is out of range the whole time
  at(1, 8); look(); ana.loaded = false; ben.loaded = false
  upTo(1, 9); ana.loaded = true; ben.loaded = true; look(); ticks()
  return {}
end
sTwo()
expect("two bases: each forester fells in their own area", treesLeft() == 40 - 14 and SQ[key(500, 500)].tree == nil and SQ[key(100, 100)].tree == nil)
expect("a tree felled live by another forester is left to them", SQ[key(101, 100)].tree ~= nil)
expect("two bases: one halo line each (Cy stayed in range, Dee is still away)", #HALOS == 2 and HALOS[1]:find("Ana felled 7", 1, true) and HALOS[2]:find("Ben felled 7", 1, true), table.concat(HALOS, " | "))
expect("Cy, never away, settles nothing", rec("u3") and rec("u3").pend == nil and lastLine("Cy Park") == nil)
expect("an away entry (no body) never reaches BanditBrain.Get", NILGET == 0, NILGET)
local function sMP(src)
  local M = fresh(src)
  mp = true
  rowOfTrees(100, 119, 100)
  local ana = member("u1", "Ana Lopez", 100, 100, rect(100, 100, 119, 100))
  at(1, 8); look(); ana.loaded = false
  at(1, 12); ana.loaded = true; look(); ticks()
  return {trees = 20 - treesLeft()}
end
expect("multiplayer client: nothing", sMP().trees == 0 and MD.EmpireCrewAwayWork == nil)

-- ===== 10. logs taken meanwhile =====
local function sTaken(src)
  local M = fresh(src)
  rowOfTrees(100, 103, 100)
  local ana = member("u1", "Ana Lopez", 100, 100, rect(100, 100, 109, 100))
  YARDS = {rect(130, 100, 133, 100)}
  LOADED_X = 102
  at(1, 8); look(); ana.loaded = false
  at(1, 12); ana.loaded = true; look(); ticks()      -- 2 trees, no rope: 8 logs where they fell
  local sq = SQ[key(100, 100)]
  for i = #sq.objs, 1, -1 do if sq.objs[i].item.ft == "Base.Log" then table.remove(sq.objs, i) end end   -- King took 4
  ropes(ana, 8); LOADED_X = nil
  W = W + 1 / 6; look(); ticks()
  return {}
end
sTaken()
expect("logs King took meanwhile are not bundled again: 2 + 2 trees, 16 logs, 4 taken, 3 bundles, 2 ropes left",
  countAll("Base.LogStacks4") == 3 and countAll("Base.Log") == 0 and #CREW[1].z.inv == 2, countAll("Base.LogStacks4") .. " " .. countAll("Base.Log"))

-- ===== 11. registration =====
fresh()
expect("registered on the ten-minute look and the game start", #(EV.EveryTenMinutes or {}) >= 1 and #(EV.OnGameStart or {}) >= 1)
expect("startup line", lastLine("[EmpireQoL] Crew away work:") ~= nil)

-- ===== mutation probes: each break of the code must fail a check above =====
local function mutant(name, from, to, probe)
  local ok, caught = pcall(function() return not probe(plainReplace(SRC84, from, to)) end)
  expect("mutant caught: " .. name, ok and caught, ok and "the checks still passed" or caught)
end
mutant("no stamp before the plan (a second look plans again)", "                rec.h = nowH ", "                local _ = nowH ",
  function(s) sTwice(s); local t = 40 - treesLeft(); return t >= 21 and t <= 22 end)
mutant("nights counted as work", "        if isWork(c) then total = total + (e - h) end", "        total = total + (e - h)",
  function(s) return sNight(s).trees == 0 end)
mutant("no 7-day cap", "CAP_H = 168,", "CAP_H = 100000,",
  function(s) sLong(s, 10); return lastLine("112.0 work hours to settle") ~= nil end)
mutant("downed not checked", "if b.downed then return pause(job, \"downed\") end", "",
  function(s) return sDowned(s).a == 0 end)
mutant("the brain of an away entry asked for", "local b = entries[i].zombie and liveBrain(entries[i]) or nil",
  "local b = BanditBrain.Get(entries[i].zombie)",
  function(s) sTwo(s); return NILGET == 0 end)
mutant("bundles cost no time", "    charge(job, sec)\n    m.bundles = m.bundles + 1", "    m.bundles = m.bundles + 1",
  function(s) sOneBundle(s); local p = rec("u1").pend; return p and near((p.cur - p.from) * SPH, TREE_S + logsS + bundleS, 1e-6) end)
mutant("bundles tied without rope", "if #inBag + storeRopes(bc) < CFG.ROPES then return \"norope\" end", "",
  function(s) sStoreRope(s, 6); return countAll("Base.LogStacks4") == 3 end)
mutant("no 24-hour limit", "if nowH - (tonumber(p.born) or nowH) > CFG.PEND_H + EPS then", "if false then",
  function(s) local r = sExpire(s); return r.gone and r.trees == 0 end)
mutant("the job held when last seen not checked", "    if was ~= \"NPCForest\" then return end", "",
  function(s) return sJobIn(s).trees == 0 end)
mutant("the walk not charged", "charge(job, walk + blows * CFG.CHOP / CFG.FRAMES)", "charge(job, blows * CFG.CHOP / CFG.FRAMES)",
  function(s) return sNoRope(s).trees == 7 end)
mutant("the logs counted from the drop, not the tile", "local logs = math.max(0, (after[\"Base.Log\"] or 0) - (before[\"Base.Log\"] or 0))",
  "local logs = 4 + (after[\"Base.Log\"] or 0)", function(s) sNoRope(s); local lg = booked("u1"); return lg == 28 end)
mutant("loose logs not recounted", "    p.loose = keep\n    return looseTotal(p)", "    return looseTotal(p)",
  function(s) sTaken(s); return countAll("Base.LogStacks4") == 3 and countAll("Base.Log") == 0 end)
mutant("the wear fraction not carried from tree to tree", "local cw = type(rec.wear) == \"table\" and rec.wear.ft == ft and rec.wear or nil",
  "local cw = nil", function(s) return sWear(s, carrySetup).ax.cond == 89 end)
mutant("maintenance left out of the wear dice", "lvl = lvl + (num(function() return axe:getMaintenanceMod(true, z) end) or 0)", "",
  function(s) return sWear(s, carrySetup).ax.cond == 89 end)
mutant("a dull axe hits as hard as a sharp one", "                pcall(function() axe:setSharpness(st.s) end)\n", "",
  function(s) sSharp(s); return lastLine("(4.0 blows a tree)") ~= nil end)
mutant("a broken axe swings on", "        if hp <= 0 or broke then break end", "        if hp <= 0 then break end",
  function(s) local r = sWear(s, function(ana) ana.z.primary = axe(35, 1000, {head = 5, hclc = 1, clc = 1000}) end)
    return r.trees == 0 and SQ[key(100, 100)].tree and SQ[key(100, 100)].tree.health == 210 end)
mutant("the half-felled tree heals", "        pcall(function() tree:setHealth(left) end)", "",
  function(s) local r = sAxe(s); return r.hp == 560 - 8 * 35 end)
mutant("the fall played through her", "pcall(function() tree:toppleTree() end)", "pcall(function() tree:toppleTree(z) end)",
  function(s) return sNoRope(s).trees == 7 end)
mutant("the wear with the item's damage sound", "pcall(function() axe:setConditionNoSound(cInt) end)",
  "pcall(function() axe:setCondition(cInt) end)", function(s) sWear(s, carrySetup); return SOUNDCOND == 0 end)
mutant("NoGearWear ignored", "    local nw = noWear()", "    local nw = false",
  function(s) return sWear(s, function(ana) NOWEAR = true; ana.z.primary = axe(35, 40, {clc = 0}) end).ax.cond == 40 end)
mutant("the live forester's tree not skipped", "if not skip[k] and not busy[k] then", "if not skip[k] then",
  function(s) sTwo(s); return SQ[key(101, 100)].tree ~= nil end)

realprint(n .. " checks, " .. fails .. " failed")
if fails > 0 then error(fails .. " checks failed") end
