-- Mock test for 82_CrewWoodYard.lua (1 Dec 2026): the logs cut in a crew base's Clear trees areas end up tied (4 logs,
-- 2 ropes) and stacked in that base's wood yard by NPC Crew's own forester, and nothing is planted.
-- King: "i defined a log zone but the workers arent bringing the logs there and packing it nicely"
--       "i just want one to chop down all the wood of the near lake place so we can build farm"
-- NPC Crew is a stand-in that walks the control flow of forestMainInner (ForestJob.lua 3.14.93.1), one action per pass:
--   F.ClearZone -> clearFell (wild trees only; FZ.FinishClear when none is left; never picks anything up)
--   F.Zone -> none: "nozone" (idle)
--   0 a bundle in the bag -> the first yard with F.FreeYardTile, else the collection crate (intake)
--   3 a planted tree in the zone with F.IsFullGrown -> felled
--   4 a spot from F.Spots(zone), a sapling and a spade -> F.Plant
--   4b a bundle lying in the zone -> into the bag
--   5 4+ loose logs -> tie with 2 ropes from the bag, else fetch rope from NPC Crew's own store (up to 16)
--   6 ground loot by F.PolicyIn: "drop" deletes, others go to the intake; logs: under 4 in all go to the intake, with 4+
--     and no rope (FJ.holdLogs) one heap of 4 stays and the rest goes to the intake (FJ.logKeep)
--   8 nothing: idle (forestIdleN counts up)
-- 69's rope run is tested in crewtools_test.lua (SC.rope); 76's Hands off cards here with 76 loaded (SRC2).
-- Each scenario is a function; the mutations at the end break one rule each in 82 and must make a scenario fail.
-- Run: NODE_PATH=$HOME/node_modules node tests/chores/runner.js EmpireQoL/42/media/lua/client/82_CrewWoodYard.lua \
--          tests/chores/woodyard_test.lua EmpireQoL/42/media/lua/client/76_CrewEconomy.lua
local lines = {}
local realprint = print
function print(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end; lines[#lines + 1] = table.concat(t, " ") end
local function lastLine(pat) for i = #lines, 1, -1 do if lines[i]:find(pat, 1, true) then return lines[i] end end return nil end
local function linesWith(pat) local k = 0; for i = 1, #lines do if lines[i]:find(pat, 1, true) then k = k + 1 end end return k end
local n, fails = 0, 0
local MUTE = false
local function expect(name, c, info)
  n = n + 1
  if c then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name .. (info and (" -- " .. tostring(info)) or "")) end
end
local function chk(name, c, info) c = c and true or false; if not MUTE then expect(name, c, info) end return c end
local function noShe() for i = 1, #lines do local l = " " .. lines[i]:lower() .. " "
  if l:find("[^%a]she[^%a]") or l:find("[^%a]her[^%a]") then return false end end return true end

-- ---- the game ----
local mp = false
function isClient() return mp end
local ms, gmin = 0, 0
function getTimestampMs() return ms end
function getGameTime() return {getWorldAgeHours = function() return gmin / 60 end} end
local md = {}
ModData = {getOrCreate = function(k) md[k] = md[k] or {}; return md[k] end}
Events = {OnGameStart = {Add = function() end}, EveryHours = {Add = function() end}, OnTick = {Add = function() end}}
local function list(t) return {size = function() return #t end, get = function(_, i) return t[i + 1] end} end
local function item(ft) local it = {ft = ft}; function it:getFullType() return self.ft end; return it end

-- the ground: items per tile, trees, tiles not loaded; for the yard's room: a standing tree or a wall on a tile, a tile
-- too heavy for a bundle (F.YARD_WEIGHT), an upper floor that has a floor there
local ground, trees, unloaded, sqCalls = {}, {}, {}, 0
local standing, walls, heavy, upper = {}, {}, {}, {}
local function k2(x, y) return x .. "," .. y end
local function drop(x, y, ft, k) ground[k2(x, y)] = ground[k2(x, y)] or {}; for _ = 1, (k or 1) do table.insert(ground[k2(x, y)], item(ft)) end end
local function cellSq(x, y, z)
  local sq = {x = x, y = y, z = z or 0}
  function sq:TreatAsSolidFloor() return true end
  function sq:isSolid() return walls[k2(self.x, self.y)] == true end
  function sq:isSolidTrans() return false end
  function sq:getTree() return standing[k2(self.x, self.y)] and {} or nil end
  function sq:getWorldObjects()
    local out = {}
    for _, it in ipairs(ground[k2(self.x, self.y)] or {}) do out[#out + 1] = {getItem = function() return it end} end
    return list(out)
  end
  return sq
end
function getCell() return {getGridSquare = function(_, x, y, z) sqCalls = sqCalls + 1
  if unloaded[k2(x, y)] then return nil end
  if (z or 0) > 0 and not upper[k2(x, y)] then return nil end              -- an upper floor exists only where built
  return cellSq(x, y, z) end} end
local function countIn(r, ft)
  local c = 0
  for y = r.y1, r.y2 do for x = r.x1, r.x2 do
    for _, it in ipairs(ground[k2(x, y)] or {}) do if it.ft == ft then c = c + 1 end end
  end end
  return c
end

-- ---- NPC Crew stand-in ----
local SK = "100,100,0"
local zones = {}       -- zones[sk][kind] = { {fid, name, x1, y1, x2, y2, z, kind} }
local intake = {}      -- the collection crate's items
local ncStore = {ropes = 0}
local acts = {}
local YARD_CAP = 1     -- bundles per yard tile in the stand-in
local POLICY = {["Base.Twigs"] = "take", ["Base.TreeBranch2"] = "drop", ["Base.Log"] = "take", ["Base.LogStacks4"] = "take"}
local function inRect(r, x, y) return x >= r.x1 and x <= r.x2 and y >= r.y1 and y <= r.y2 end
local function zone(kind, fid, name, x1, y1, x2, y2)
  zones[SK] = zones[SK] or {}
  zones[SK][kind] = zones[SK][kind] or {}
  local zn = {fid = fid, name = name, x1 = x1, y1 = y1, x2 = x2, y2 = y2, z = 0, kind = kind}
  table.insert(zones[SK][kind], zn)
  return zn
end
local function bagN(z, ft) local c = 0; for _, it in ipairs(z.bag) do if it.ft == ft then c = c + 1 end end return c end
local function bagTake(z, ft, k)
  local got = 0
  for i = #z.bag, 1, -1 do if got >= k then break end if z.bag[i].ft == ft then table.remove(z.bag, i); got = got + 1 end end
  return got
end
local function bagPut(z, ft, k) for _ = 1, (k or 1) do z.bag[#z.bag + 1] = item(ft) end end
local function intakeN(ft) local c = 0; for _, it in ipairs(intake) do if it.ft == ft then c = c + 1 end end return c end

local NC = {}          -- the originals, rebuilt for every load (a reload is a fresh session)
local function buildNC()
  local FZ = {KIND_PLANT = "forest", KIND_CLEAR = "fclear", KIND_YARD = "fyard"}
  function FZ.ZonesOf(sk, kind) return (zones[sk] or {})[kind] or {} end
  function FZ.ZoneById(sk, fid, kind) for _, zn in ipairs(FZ.ZonesOf(sk, kind)) do if zn.fid == fid then return zn end end return nil end
  function FZ.Rect(zn) return {x1 = zn.x1, y1 = zn.y1, x2 = zn.x2, y2 = zn.y2, z = zn.z, kind = zn.kind, fid = zn.fid} end
  function FZ.Name(zn) return zn.name end
  function FZ.FinishClear(bandit, brain, sk, fid)                   -- ForestZones.lua:2028
    local l = FZ.ZonesOf(sk, FZ.KIND_CLEAR)
    for i = #l, 1, -1 do if l[i].fid == fid then table.remove(l, i) end end
    brain.forester.c = false
  end
  local F = {}
  function F.Zone(b) local fo = b.forester; if fo and fo.f then local zn = FZ.ZoneById(fo.s, fo.f, "forest"); return zn and FZ.Rect(zn) end return nil end
  function F.ClearZone(b) local fo = b.forester; if fo and fo.c then local zn = FZ.ZoneById(fo.s, fo.c, "fclear"); return zn and FZ.Rect(zn) end return nil end
  function F.Yards(b) local out = {}; for _, zn in ipairs(FZ.ZonesOf(b.forester.s, "fyard")) do out[#out + 1] = FZ.Rect(zn) end return out end
  local function inYard(yards, x, y) for _, r in ipairs(yards) do if inRect(r, x, y) then return true end end return false end
  F.inYard = inYard
  function F.Spots(zn)
    local out = {}
    for y = zn.y1, zn.y2 do for x = zn.x1, zn.x2 do
      if not trees[k2(x, y)] and #(ground[k2(x, y)] or {}) == 0 then out[#out + 1] = {x = x, y = y} end
    end end
    return out
  end
  function F.IsFullGrown(t) return t.planted == true and t.grown == true end
  F.YARD_PER_TILE = YARD_CAP
  function F.FreeYardTile(r)                                           -- Forestry.lua:1688: loaded, floor, no wall/tree, room
    for y = r.y1, r.y2 do for x = r.x1, r.x2 do
      local k = k2(x, y)
      if not (unloaded[k] or ((r.z or 0) > 0 and not upper[k]) or standing[k] or walls[k] or heavy[k]) then
        local c = 0
        for _, it in ipairs(ground[k2(x, y)] or {}) do if it.ft == "Base.LogStacks4" then c = c + 1 end end
        if c < YARD_CAP then return {x = x, y = y} end
      end
    end end
    return nil
  end
  function F.PickHandle(b, zn) return {b = b} end
  function F.PolicyIn(h, ft) return POLICY[ft] or "leave" end
  function F.Plant(z, spot) trees[k2(spot.x, spot.y)] = {planted = true, grown = false}; bagTake(z, "Base.TreeSapling", 1) end
  NC.F, NC.FZ = F, FZ
  BanditsNPC = {Forestry = F, ForestZones = FZ, IsRope = function(it) return it ~= nil and it.ft == "Base.Rope" end}
  ZombiePrograms = {NPCForest = {}}
  local function act(z, kind) acts[#acts + 1] = {who = z.brain.fullname, kind = kind,
    spell = EmpireWoodYard and EmpireWoodYard._state and EmpireWoodYard._state.spells[z.brain.npcUid] ~= nil} end
  local function looseIn(zn, yards)
    local out = {}
    for y = zn.y1, zn.y2 do for x = zn.x1, zn.x2 do
      if not inYard(yards, x, y) and not unloaded[k2(x, y)] then      -- NPC Crew sees no square that isn't loaded
        for i, it in ipairs(ground[k2(x, y)] or {}) do out[#out + 1] = {x = x, y = y, i = i, it = it} end
      end
    end end
    return out
  end
  local function take(e) table.remove(ground[k2(e.x, e.y)], e.i) end
  local function clearFell(z, b, cz)
    if bagN(z, "Base.Axe") == 0 then act(z, "noaxe"); return false end
    for y = cz.y1, cz.y2 do for x = cz.x1, cz.x2 do
      local t = trees[k2(x, y)]
      if t and not t.planted then
        trees[k2(x, y)] = nil
        drop(x, y, "Base.Log", 2); drop(x, y, "Base.Twigs"); drop(x, y, "Base.TreeBranch2")
        act(z, "fell")
        return true
      end
    end end
    BanditsNPC.ForestZones.FinishClear(z, b, b.forester.s, cz.fid)
    act(z, "finish")
    return true
  end
  local function inner(z, b)
    local Fo = BanditsNPC.Forestry
    local cz = Fo.ClearZone(b)
    if cz then return clearFell(z, b, cz) end
    local zn = Fo.Zone(b)
    if not zn then act(z, "nozone"); return false end
    local yards = Fo.Yards(b)
    -- 0. a bundle in the bag: the first yard with a free tile, else the collection crate
    if bagN(z, "Base.LogStacks4") > 0 then
      bagTake(z, "Base.LogStacks4", 1)
      for _, r in ipairs(yards) do
        local t = Fo.FreeYardTile(r)
        if t then drop(t.x, t.y, "Base.LogStacks4"); act(z, "stack"); return true end
      end
      intake[#intake + 1] = item("Base.LogStacks4"); act(z, "bundleToIntake")
      return true
    end
    -- 3. a ripe planted tree (F.All + F.IsFullGrown)
    for y = zn.y1, zn.y2 do for x = zn.x1, zn.x2 do
      local t = trees[k2(x, y)]
      if t and t.planted and Fo.IsFullGrown(t) and bagN(z, "Base.Axe") > 0 then
        trees[k2(x, y)] = nil; drop(x, y, "Base.Log", 2); act(z, "fellPlanted"); return true
      end
    end end
    -- 4. plant (the job's only F.Plant call, inside `if spot then`; spot from F.Spots(zone) only)
    local spot = (Fo.Spots(zn) or {})[1]
    if spot and bagN(z, "Base.TreeSapling") > 0 and bagN(z, "Base.Shovel") > 0 then Fo.Plant(z, spot); act(z, "plant"); return true end
    local loose = looseIn(zn, yards)
    -- 4b. a bundle lying in the zone
    for _, e in ipairs(loose) do
      if e.it.ft == "Base.LogStacks4" then take(e); bagPut(z, "Base.LogStacks4"); act(z, "pickBundle"); return true end
    end
    -- 5. tie
    local logs = 0
    for _, e in ipairs(loose) do if e.it.ft == "Base.Log" then logs = logs + 1 end end
    if logs >= 4 then
      if bagN(z, "Base.Rope") >= 2 then
        local got = 0
        for i = #loose, 1, -1 do
          local e = loose[i]
          if got < 4 and e.it.ft == "Base.Log" then take(e); got = got + 1 end
        end
        bagTake(z, "Base.Rope", 2); bagPut(z, "Base.LogStacks4"); act(z, "tie")
        return true
      end
      if ncStore.ropes >= 2 then
        local k = math.min(16, ncStore.ropes); ncStore.ropes = ncStore.ropes - k; bagPut(z, "Base.Rope", k); act(z, "ropeFetch")
        return true
      end
    end
    -- 6. ground loot by the pick-up rules
    local hold = logs >= 4
    local h = Fo.PickHandle(b, zn)
    for _, e in ipairs(loose) do
      local pol = Fo.PolicyIn(h, e.it.ft)
      if pol ~= "leave" then
        if e.it.ft == "Base.Log" then
          if not hold or logs > 4 then take(e); intake[#intake + 1] = e.it; act(z, "logToIntake"); return true end
        else
          take(e)
          if pol == "drop" then act(z, "dropped") else intake[#intake + 1] = e.it; act(z, "handIn") end
          return true
        end
      end
    end
    act(z, "idle")
    return false
  end
  ZombiePrograms.NPCForest.Main = function(z)
    if z.quiet then return end                                         -- NPC Crew's quiet window: it looks at nothing
    local b = BanditBrain.Get(z)
    if inner(z, b) then b.forestIdleN = 0 else b.forestIdleN = (b.forestIdleN or 0) + 1 end
  end
end
BanditBrain = {Get = function(z) return z and z.brain end}
EmpireCrewRestock = {forestRopes = function(z) return math.min(ncStore.ropes, 2) end}

local crew = {}
local function npc(name, o)
  o = o or {}
  local b = {fullname = name, npcUid = "uid-" .. name, forester = {s = SK, f = o.f or false, c = o.c or false}}
  local z = {brain = b, bag = {}, quiet = false}
  function z:getInventory() local me = self; return {getItems = function() return list(me.bag) end} end
  if o.axe ~= false then bagPut(z, "Base.Axe") end
  bagPut(z, "Base.Rope", o.ropes or 0)
  if o.sapling then bagPut(z, "Base.TreeSapling", o.sapling); bagPut(z, "Base.Shovel") end
  crew[#crew + 1] = z
  return z, b
end
local function tick(k, untilFn)
  for _ = 1, k do
    for _, z in ipairs(crew) do
      ms, gmin = ms + 10001, gmin + 1
      ZombiePrograms.NPCForest.Main(z)
    end
    if untilFn and untilFn() then return true end
  end
  return untilFn == nil
end
local function patch(fid, name, x1, y1, x2, y2)
  md.EmpireWoodYard = md.EmpireWoodYard or {}
  md.EmpireWoodYard.patches = md.EmpireWoodYard.patches or {}
  table.insert(md.EmpireWoodYard.patches, {sk = SK, fid = fid, name = name, x1 = x1, y1 = y1, x2 = x2, y2 = y2, z = 0, at = gmin})
  return {x1 = x1, y1 = y1, x2 = x2, y2 = y2}
end
local function actsOf(kind, who) local c = 0; for _, a in ipairs(acts) do if a.kind == kind and (not who or a.who == who) then c = c + 1 end end return c end

-- ---- the file ----
local CUR = SRC
local M
local function load82()
  buildNC()
  EmpireWoodYard = nil
  assert(load(CUR, "82_CrewWoodYard"))()
  M = EmpireWoodYard
end
local function reset()
  lines, ground, trees, unloaded, zones, intake, acts, crew = {}, {}, {}, {}, {}, {}, {}, {}
  standing, walls, heavy, upper = {}, {}, {}, {}
  EmpireCrewNear = nil
  ncStore.ropes, md, mp, YARD_CAP, sqCalls = 0, {}, false, 1, 0
  EmpireCrewJobs = nil
  load82()
end
local function patchesLeft() return #M.patchesOf(SK) end

local SC = {}

-- 1. King's case: a Clear trees area by the lake, a wood yard at the base. One forester (an axe, 6 ropes, a sapling and
--    a spade in the bag; 20 more ropes in a crew bin) fells every wild tree, and every log ends up tied in the yard.
function SC.lake()
  reset()
  local Y = zone("fyard", "Y1", "Wood yard 1", 90, 90, 94, 94)
  local C = zone("fclear", "C1", "Lakeside", 120, 100, 129, 105)
  for i = 0, 19 do trees[k2(120 + (i % 10), 100 + 2 * math.floor(i / 10) + 1)] = {} end      -- 20 wild trees, 2 logs each
  trees[k2(125, 104)] = {planted = true, grown = true}                                     -- one the crew planted
  drop(128, 105, "Base.Stone")                                                             -- left by the pick-up rules
  ncStore.ropes = 20
  local z, b = npc("Hal", {c = "C1", ropes = 6, sapling = 2})
  local firstTie, fellsBefore = nil, 0
  tick(1500, function()
    if not firstTie then for i, a in ipairs(acts) do if a.kind == "tie" then firstTie = i; break end end end
    return C.done == nil and #zones[SK].fclear == 0 and patchesLeft() == 0
  end)
  for i = 1, (firstTie or 0) do if acts[i].kind == "fell" then fellsBefore = fellsBefore + 1 end end
  local R = {x1 = 120, y1 = 100, x2 = 129, y2 = 105}
  local ok = true
  local wild = 0
  for k, t in pairs(trees) do if not t.planted then wild = wild + 1 end end
  ok = chk("lake: every wild tree is felled, the planted one still stands", wild == 0 and trees[k2(125, 104)] ~= nil
    and actsOf("fellPlanted") == 0) and ok
  ok = chk("lake: the clear area is gone (NPC Crew's own FinishClear)", #zones[SK].fclear == 0 and actsOf("finish") == 1) and ok
  ok = chk("lake: 10 bundles (40 logs) stacked in the wood yard, no log or bundle left at the lake",
    countIn(Y, "Base.LogStacks4") == 10 and countIn(R, "Base.Log") == 0 and countIn(R, "Base.LogStacks4") == 0
      and bagN(z, "Base.LogStacks4") == 0, countIn(Y, "Base.LogStacks4") .. " in the yard, " .. countIn(R, "Base.Log") .. " logs left")
  ok = chk("lake: no log or bundle went to the collection crate", intakeN("Base.Log") == 0 and intakeN("Base.LogStacks4") == 0) and ok
  ok = chk("lake: twigs handed in, branches dropped (NPC Crew's pick-up rules), the stone stays",
    countIn(R, "Base.Twigs") == 0 and countIn(R, "Base.TreeBranch2") == 0 and intakeN("Base.Twigs") == 20
      and countIn(R, "Base.Stone") == 1) and ok
  ok = chk("lake: nothing planted (sapling and spade still in the bag)", actsOf("plant") == 0
    and bagN(z, "Base.TreeSapling") == 2) and ok
  ok = chk("lake: rope came from NPC Crew's own store when the bag ran out", actsOf("ropeFetch") >= 1) and ok
  local fellInSpell, tieInSpell = 0, 0
  for _, a in ipairs(acts) do
    if a.kind == "fell" and a.spell then fellInSpell = fellInSpell + 1 end
    if a.kind == "tie" and a.spell then tieInSpell = tieInSpell + 1 end
  end
  ok = chk("lake: carrying started before the area was clear (a spell), and no tree was felled during a spell",
    tieInSpell >= 1 and fellInSpell == 0, "ties in spells " .. tieInSpell .. ", fells in spells " .. fellInSpell) and ok
  ok = chk("lake: the first spell began at 16 loose logs (8 trees)", firstTie ~= nil and fellsBefore == 8, fellsBefore) and ok
  ok = chk("lake: console lines (on, the spell, back to felling, the area remembered, done), all tagged",
    linesWith("[EmpireWoodYard] on:") == 1 and lastLine("[EmpireWoodYard] Hal: carrying the logs of Lakeside to the wood yard") ~= nil
      and lastLine("[EmpireWoodYard] Hal: back to felling in Lakeside") ~= nil
      and lastLine("[EmpireWoodYard] Lakeside is clear:") ~= nil
      and lastLine("[EmpireWoodYard] Lakeside: every log is in the wood yard; done.") ~= nil) and ok
  ok = chk("lake: progress lines say what was stacked", lastLine("-> wood yard:") ~= nil
    and lastLine("bundles (") ~= nil) and ok
  ok = chk("lake: no she/her, no error in the console", noShe() and linesWith("error") == 0) and ok
  ok = chk("lake: nothing left to note but how full the yard is", M.kindNote(SK, "clear") == nil
    and M.kindNote(SK, "yard") == "Wood yard: 10 of 25 spots used." and #M.kingNeeds() == 0, M.kindNote(SK, "yard")) and ok
  return ok
end

-- 2. no wood yard: the logs stay where they fell, the area is remembered; a yard drawn later starts the carrying
function SC.noyard()
  reset()
  zone("fclear", "C1", "Clearing 1", 120, 100, 125, 101)
  for i = 0, 5 do trees[k2(120 + i, 100)] = {} end
  local z = npc("Hal", {c = "C1", ropes = 10})
  tick(60)
  local R = {x1 = 120, y1 = 100, x2 = 125, y2 = 101}
  local ok = true
  ok = chk("no yard: all felled, the 12 logs lie where they fell, nothing tied or handed in", countIn(R, "Base.Log") == 12
    and actsOf("tie") == 0 and intakeN("Base.Log") == 0 and patchesLeft() == 1) and ok
  ok = chk("no yard: the console says it waits for a yard", lastLine("[EmpireWoodYard] Clearing 1 is clear: 12 logs to carry to the"
    .. " wood yard once one is drawn (no wood yard yet).") ~= nil) and ok
  ok = chk("no yard: the Clear trees note says so", M.kindNote(SK, "clear") == "No wood yard: the cut logs stay where they fall."
    .. " Draw a wood yard and the foresters carry them there.", M.kindNote(SK, "clear")) and ok
  ok = chk("no yard: no rope asked for", M.ropeWant(z, z.brain) == 0) and ok
  local Y = zone("fyard", "Y1", "Wood yard 1", 90, 90, 92, 92)
  ok = chk("yard drawn: the note counts the area waiting", M.kindNote(SK, "clear") == "1 cleared area still has logs to carry to"
    .. " the wood yard.", M.kindNote(SK, "clear")) and ok
  tick(200, function() return patchesLeft() == 0 end)
  ok = chk("yard drawn: 3 bundles in the yard, the area done", countIn(Y, "Base.LogStacks4") == 3 and countIn(R, "Base.Log") == 0
    and patchesLeft() == 0) and ok
  return ok
end

-- 3. no rope anywhere: nothing is carried (and no log goes to the collection crate), the crew window and the console
--    say it once; rope in the bag (69's run) and the carrying goes on
function SC.norope()
  reset()
  local Y = zone("fyard", "Y1", "Wood yard 1", 90, 90, 94, 94)
  local R = patch("C9", "Clearing 9", 120, 100, 123, 102)
  drop(120, 100, "Base.Log", 5); drop(122, 101, "Base.Log", 7)
  local z, b = npc("Hal", {ropes = 0})
  tick(40)
  local ok = true
  ok = chk("no rope: the 12 logs stay in the field, none in the collection crate", countIn(R, "Base.Log") == 12
    and intakeN("Base.Log") == 0 and actsOf("tie") == 0) and ok
  ok = chk("no rope: one console line", linesWith("[EmpireWoodYard] Hal: 12 logs wait to be tied but there is no rope (2 ropes per 4 logs).") == 1) and ok
  ok = chk("no rope: the Wood yard note", M.kindNote(SK, "yard") == "Wood yard: 0 of 25 spots used. The wood yard needs rope to"
    .. " tie logs: 2 ropes per 4 logs (12 logs waiting).", M.kindNote(SK, "yard")) and ok
  ok = chk("no rope: 6 ropes asked of 69", M.ropeWant(z, b) == 6) and ok
  ok = chk("no rope, Crew auto jobs on: no card yet (69 looks on the hour)", #M.kingNeeds() == 0) and ok
  EmpireCrewJobs = {isAuto = function() return false end}
  local offNote, offCards = M.kindNote(SK, "yard") or "", M.kingNeeds()
  EmpireCrewJobs = nil
  ok = chk("no rope, Crew auto jobs off: the note and a card say the crew won't fetch it",
    offNote:find("Crew auto jobs is off, so the crew don't take rope from Empire storage", 1, true) ~= nil and #offCards == 1
      and offCards[1].text:find("No rope for the wood yard (2 ropes tie 4 logs, 12 logs waiting). Crew auto jobs is off", 1, true) ~= nil,
    offNote) and ok
  lines = {}
  M.ropeResult(SK, b, 0, "no rope in Empire storage")
  M.ropeResult(SK, b, 0, "no rope in Empire storage")
  ok = chk("no rope in Empire storage: said once", #lines == 1 and lines[1] == "[EmpireWoodYard] Hal: no rope in Empire storage."
    .. " The wood yard needs rope to tie logs: 2 ropes per 4 logs (12 logs waiting).", lines[1]) and ok
  ok = chk("no rope in Empire storage: the note asks for it", M.kindNote(SK, "yard") == "Wood yard: 0 of 25 spots used. The wood"
    .. " yard needs rope to tie logs: 2 ropes per 4 logs (12 logs waiting). There is none in Empire storage: put some there and"
    .. " the crew take it on the hour.") and ok
  local kn = M.kingNeeds()
  ok = chk("no rope in Empire storage: one Needs you card", #kn == 1 and kn[1].text == "No rope for the wood yard: put rope in"
    .. " Empire storage (2 ropes tie 4 logs, 12 logs waiting).", kn[1] and kn[1].text) and ok
  local E = nil
  if SRC2 and SRC2 ~= "" then
    local okL = pcall(function() EmpireCrewEconomy = nil; assert(load(SRC2, "76_CrewEconomy"))() end)
    E = okL and EmpireCrewEconomy or nil
  end
  if E and E.handsOff then
    local v = E.handsOff(nil)
    local found = false
    for _, nd in ipairs(v.needs or {}) do if nd.text == kn[1].text then found = true end end
    ok = chk("no rope in Empire storage: the Hands off tab shows the card", found) and ok
  end
  lines = {}
  M.ropeResult(SK, b, 0, "no room for rope in the bag")
  M.ropeResult(SK, b, 0, "no room for rope in the bag")
  ok = chk("a full bag: one line, not a card", #lines == 1 and #M.kingNeeds() == 1) and ok
  bagPut(z, "Base.Rope", 6)
  M.ropeResult(SK, b, 6, nil)
  tick(60, function() return patchesLeft() == 0 end)
  ok = chk("rope in the bag: 3 bundles in the yard, the area done", countIn(Y, "Base.LogStacks4") == 3 and patchesLeft() == 0
    and intakeN("Base.Log") == 0) and ok
  ok = chk("rope in the bag: the rope note and the card are gone", M.kindNote(SK, "yard") == "Wood yard: 3 of 25 spots used."
    and #M.kingNeeds() == 0, M.kindNote(SK, "yard")) and ok
  ok = chk("no rope: no she/her in the console", noShe()) and ok
  return ok
end

-- 4. the yard is full: the bundles that fit are stacked, the rest of the logs wait in the field (not in the collection
--    crate); the crew window says so; a second yard and the carrying goes on
function SC.full()
  reset()
  local Y = zone("fyard", "Y1", "Wood yard 1", 90, 90, 91, 90)     -- 2 tiles
  local R = patch("C9", "Clearing 9", 120, 100, 123, 102)
  drop(121, 101, "Base.Log", 16)
  local z, b = npc("Hal", {ropes = 8})
  tick(80)
  local ok = true
  ok = chk("full: 2 bundles stacked, 8 logs wait in the field, nothing in the collection crate",
    countIn(Y, "Base.LogStacks4") == 2 and countIn(R, "Base.Log") == 8 and #intake == 0 and bagN(z, "Base.LogStacks4") == 0,
    countIn(Y, "Base.LogStacks4") .. "/" .. countIn(R, "Base.Log") .. "/" .. #intake) and ok
  ok = chk("full: one console line, with the count", linesWith("[EmpireWoodYard] Hal: the wood yard is full (2 of 2 spots used);") == 1) and ok
  ok = chk("full: the Wood yard note and a Needs you card", M.kindNote(SK, "yard") == "Wood yard: 2 of 2 spots used. It is full: the"
    .. " logs wait where they were cut. Draw a bigger yard or another one."
    and #M.kingNeeds() == 1 and M.kingNeeds()[1].text == "The wood yard is full (2 of 2 spots used): draw a bigger wood yard or"
    .. " another one.", M.kindNote(SK, "yard")) and ok
  ok = chk("full: Best jobs is told nothing is ready to carry (no second hand for a full yard)", M.pending(SK).readyAreas == 0
    and M.pending(SK).workers == 0) and ok
  local Y2 = zone("fyard", "Y2", "Wood yard 2", 95, 90, 96, 90)
  tick(80, function() return patchesLeft() == 0 end)
  ok = chk("a second yard: the other 2 bundles go there, the area done, the card gone", countIn(Y2, "Base.LogStacks4") == 2
    and countIn(R, "Base.Log") == 0 and patchesLeft() == 0 and #M.kingNeeds() == 0) and ok
  return ok
end

-- 5. two foresters of the base carry the same area: every log ends up in the yard once, one "done" line
function SC.two()
  reset()
  local Y = zone("fyard", "Y1", "Wood yard 1", 90, 90, 94, 94)
  local R = patch("C9", "Clearing 9", 120, 100, 127, 103)
  for x = 120, 127 do drop(x, 101, "Base.Log", 5) end           -- 40 logs
  local hz = npc("Hal", {ropes = 10})
  local iz = npc("Ivy", {ropes = 10})
  tick(200, function() return patchesLeft() == 0 end)
  local ok = true
  ok = chk("two: 10 bundles in the yard, no log left, both tied", countIn(Y, "Base.LogStacks4") == 10 and countIn(R, "Base.Log") == 0
    and actsOf("tie", "Hal") > 0 and actsOf("tie", "Ivy") > 0 and #intake == 0) and ok
  ok = chk("two: one done line, no error", linesWith("every log is in the wood yard; done.") == 1 and linesWith("error") == 0) and ok
  return ok
end

-- 6. part of a finished area is not loaded: the loaded logs are carried, the area is kept until the rest loads
function SC.unloaded()
  reset()
  local Y = zone("fyard", "Y1", "Wood yard 1", 90, 90, 94, 94)
  local R = patch("C9", "Clearing 9", 120, 100, 129, 104)
  drop(120, 100, "Base.Log", 8); drop(129, 104, "Base.Log", 4)
  for y = 103, 104 do for x = 126, 129 do unloaded[k2(x, y)] = true end end
  local z = npc("Hal", {ropes = 10})
  tick(120)
  local ok = true
  ok = chk("unloaded: the loaded 8 logs are in the yard, the area is kept", countIn(Y, "Base.LogStacks4") == 2 and patchesLeft() == 1
    and linesWith("done.") == 0) and ok
  unloaded = {}
  tick(80, function() return patchesLeft() == 0 end)
  ok = chk("loaded: the last 4 logs follow, then done", countIn(Y, "Base.LogStacks4") == 3 and patchesLeft() == 0) and ok
  return ok
end

-- 7. a save and reload mid-haul (a bundle in her bag): the area is kept in ModData, the session starts afresh, the bundle
--    still goes to the yard and the rest follows
function SC.reload()
  reset()
  local Y = zone("fyard", "Y1", "Wood yard 1", 90, 90, 94, 94)
  local R = patch("C9", "Clearing 9", 120, 100, 125, 102)
  drop(121, 101, "Base.Log", 24)
  local z = npc("Hal", {ropes = 12})
  local mid = tick(100, function() return countIn(Y, "Base.LogStacks4") >= 2 and bagN(z, "Base.LogStacks4") == 1 end)
  load82()                                                     -- the reload: a new session; ModData, the bag and the ground stay
  local ok = chk("reload: a bundle was in the bag when the game was saved", mid)
  tick(200, function() return patchesLeft() == 0 end)
  ok = chk("reload: all 6 bundles in the yard, none to the collection crate, the area done", countIn(Y, "Base.LogStacks4") == 6
    and #intake == 0 and countIn(R, "Base.Log") == 0 and patchesLeft() == 0) and ok
  return ok
end

-- 8. King deletes a Clear trees area mid-felling: nothing is remembered, the logs stay
function SC.deleted()
  reset()
  zone("fyard", "Y1", "Wood yard 1", 90, 90, 94, 94)
  zone("fclear", "C1", "Clearing 1", 120, 100, 129, 100)
  for i = 0, 9 do trees[k2(120 + i, 100)] = {} end
  local z = npc("Hal", {c = "C1", ropes = 10})
  tick(4)
  zones[SK].fclear = {}
  tick(60)
  local R = {x1 = 120, y1 = 100, x2 = 129, y2 = 100}
  return chk("deleted: no area remembered, the 8 logs stay, nothing tied", patchesLeft() == 0 and countIn(R, "Base.Log") == 8
    and actsOf("tie") == 0 and linesWith("is clear") == 0)
end

-- 9. a forester with a planting area: she carries the finished area first (nothing planted in it), then plants her own
--    area as NPC Crew would; a carry area with exactly her planting area's rectangle is never used
function SC.planter()
  reset()
  local Y = zone("fyard", "Y1", "Wood yard 1", 90, 90, 94, 94)
  local P = zone("forest", "F1", "Orchard", 60, 60, 61, 61)
  local R = patch("C9", "Clearing 9", 120, 100, 123, 101)
  drop(120, 100, "Base.Log", 8)
  local z, b = npc("Hal", {f = "F1", ropes = 4, sapling = 2})
  tick(40, function() return patchesLeft() == 0 end)
  local lastStack, firstPlant = 0, nil
  for i, a in ipairs(acts) do
    if a.kind == "stack" then lastStack = i end
    if a.kind == "plant" and not firstPlant then firstPlant = i end
  end
  local ok = true
  ok = chk("planter: the area carried first, no planting until it is done", countIn(Y, "Base.LogStacks4") == 2 and patchesLeft() == 0
    and (firstPlant == nil or firstPlant > lastStack)) and ok
  tick(10)
  local inP, outP = 0, 0
  for k, t in pairs(trees) do
    if t.planted then
      local x, y = k:match("^(%-?%d+),(%-?%d+)$")
      if inRect(P, tonumber(x), tonumber(y)) then inP = inP + 1 else outP = outP + 1 end
    end
  end
  ok = chk("planter: then she plants her own area, never elsewhere", inP == 2 and outP == 0) and ok
  bagPut(z, "Base.Rope", 4)
  patch("F1x", "Same as the orchard", 60, 60, 61, 61)
  drop(60, 60, "Base.Log", 4)
  ok = chk("planter: a carry area with the planting area's rectangle is never used", M._planFor(z, b) == nil) and ok
  patch("C8", "Clearing 8", 80, 80, 81, 81)
  drop(80, 80, "Base.Log", 4)
  local p8 = M._planFor(z, b)
  ok = chk("planter: (another area with 4 logs is)", p8 ~= nil and p8.H.x1 == 80) and ok
  md.EmpireWoodYard.patches = {}
  drop(70, 70, "Base.Log", 4)
  ok = chk("planter: (a finished area at the grove's place, before the grove is drawn, is used)",
    (function() patch("F2x", "Same as the grove", 70, 70, 72, 72); local p = M._planFor(z, b); return p ~= nil and p.H.x1 == 70 end)()) and ok
  zone("forest", "F2", "Grove", 70, 70, 72, 72)
  ok = chk("planter: nor one with another planting area's rectangle (NPC Crew's memo is keyed by the rectangle)",
    M._planFor(z, b) == nil) and ok
  return ok
end

-- 10. no axe: carrying needs none
function SC.noaxe()
  reset()
  local Y = zone("fyard", "Y1", "Wood yard 1", 90, 90, 94, 94)
  patch("C9", "Clearing 9", 120, 100, 123, 101)
  drop(120, 100, "Base.Log", 8)
  npc("Hal", {axe = false, ropes = 4})
  tick(40, function() return patchesLeft() == 0 end)
  return chk("no axe: the logs are carried all the same", countIn(Y, "Base.LogStacks4") == 2 and patchesLeft() == 0)
end

-- 11. rope runs out mid-spell: the spell ends, felling goes on; no log goes to the collection crate
function SC.spellrope()
  reset()
  zone("fyard", "Y1", "Wood yard 1", 90, 90, 94, 94)
  zone("fclear", "C1", "Clearing 1", 120, 100, 129, 101)
  for i = 0, 19 do trees[k2(120 + (i % 10), 100 + math.floor(i / 10))] = {} end
  local z = npc("Hal", {c = "C1", ropes = 4})
  tick(300, function() return #zones[SK].fclear == 0 end)
  local ok = true
  ok = chk("spell rope: 2 bundles tied, then back to felling with the reason", actsOf("tie") == 2
    and lastLine("[EmpireWoodYard] Hal: back to felling in Clearing 1 (no rope left to tie the logs;") ~= nil) and ok
  ok = chk("spell rope: every tree felled, no log in the collection crate", #zones[SK].fclear == 0 and intakeN("Base.Log") == 0) and ok
  ok = chk("spell rope: the area waits with its logs, the rope note is up", patchesLeft() == 1
    and (M.kindNote(SK, "yard") or ""):find("needs rope", 1, true) ~= nil) and ok
  return ok
end

-- 12. multiplayer: every wrap passes straight through, nothing is noted
function SC.mp()
  reset()
  zone("fyard", "Y1", "Wood yard 1", 90, 90, 94, 94)
  local R = patch("C9", "Clearing 9", 120, 100, 123, 101)
  drop(120, 100, "Base.Log", 8)
  local z, b = npc("Hal", {ropes = 4})
  mp = true
  tick(30)
  return chk("mp: NPC Crew alone (no zone, nothing carried), nothing noted", countIn(R, "Base.Log") == 8 and actsOf("tie") == 0
    and actsOf("nozone") == 30 and M.kindNote(SK, "clear") == nil and #M.kingNeeds() == 0 and M.ropeWant(z, b) == 0)
end

-- 13. cost: NPC Crew's quiet passes look at nothing; an area is looked at once per 10 s
function SC.cost()
  reset()
  zone("fyard", "Y1", "Wood yard 1", 90, 90, 94, 94)
  patch("C9", "Clearing 9", 120, 100, 129, 109)
  drop(120, 100, "Base.Log", 8)
  local z, b = npc("Hal", {ropes = 4})
  z.quiet = true
  tick(20)
  local ok = chk("cost: quiet passes read no tile", sqCalls == 0)
  z.quiet = false
  M._planFor(z, b)
  local c1 = sqCalls
  M._planFor(z, b)
  ok = chk("cost: a second look within 10 s reads no tile", c1 > 0 and sqCalls == c1) and ok
  gmin = gmin + 2
  M._planFor(z, b)
  ok = chk("cost: 2 game minutes later (fast-forward) it looks again", sqCalls > c1) and ok
  return ok
end

-- 14. Lucy's case (2 Dec 2026, f:38472): King walks away from the base, the wood yard's tiles stop loading, and a
--     forester with logs to carry read "the wood yard is full" (NPC Crew's F.FreeYardTile finds no room on a tile that
--     isn't loaded). Now: no full line, note or card (an old full mark is dropped), one "out of sight" line; the yard
--     loads again and the carrying goes on
function SC.sight()
  reset()
  local Y = zone("fyard", "Y1", "Wood yard 1", 90, 90, 94, 94)
  local R = patch("C9", "Clearing 9", 120, 100, 123, 102)
  drop(120, 100, "Base.Log", 6); drop(122, 101, "Base.Log", 6)
  for y = 90, 94 do for x = 90, 94 do unloaded[k2(x, y)] = true end end
  local z, b = npc("Hal", {ropes = 10})
  tick(40)
  local ok = true
  ok = chk("sight: no 'full' line, one 'out of sight' line", linesWith("the wood yard is full") == 0
    and linesWith("[EmpireWoodYard] Hal: the wood yard is out of sight (25 tiles not loaded: you are too far from it); the"
      .. " carrying waits until it is in sight. Not a full yard.") == 1, lastLine("Hal:")) and ok
  ok = chk("sight: the 12 logs wait in the field, nothing to the collection crate", countIn(R, "Base.Log") == 12 and #intake == 0) and ok
  ok = chk("sight: the Wood yard note says it can't be counted from here", M.kindNote(SK, "yard") == "Wood yard: too far from"
    .. " you to count. Go near it to see how full it is.", M.kindNote(SK, "yard")) and ok
  M._state.full[SK] = {at = 0}                                   -- a full mark from before (the old rule, or a reload)
  ok = chk("sight: no Needs you card, the old full mark dropped", #M.kingNeeds() == 0 and M._state.full[SK] == nil) and ok
  for y = 90, 94 do for x = 90, 91 do unloaded[k2(x, y)] = nil; drop(x, y, "Base.LogStacks4") end end
  gmin = gmin + 5
  ok = chk("sight, half loaded and that half taken: the note counts what it sees", M.kindNote(SK, "yard") == "Wood yard: 10 of"
    .. " 10 spots used. 15 tiles are too far from you to count.", M.kindNote(SK, "yard")) and ok
  tick(20)
  ok = chk("sight, half loaded: still no full line or card", linesWith("the wood yard is full") == 0 and #M.kingNeeds() == 0) and ok
  unloaded = {}
  tick(120, function() return patchesLeft() == 0 end)
  ok = chk("in sight: 3 more bundles stacked, the area done, never a full line", countIn(Y, "Base.LogStacks4") == 13
    and patchesLeft() == 0 and #intake == 0 and linesWith("the wood yard is full") == 0, countIn(Y, "Base.LogStacks4")) and ok
  ok = chk("sight: no she/her", noShe()) and ok
  return ok
end

-- 15. what a drawn yard really holds (King, 2 Dec: "it says wood yard is full even when i had a decent sized area
--     drawn"): every tile is counted, and the note says plainly what keeps a tile from taking a bundle
function SC.census()
  reset()
  YARD_CAP = 2; NC.F.YARD_PER_TILE = 2                                      -- NPC Crew's real 2 bundles a tile
  local Y = zone("fyard", "Y1", "Wood yard 1", 90, 90, 93, 91)              -- 8 tiles
  standing[k2(90, 90)] = true; walls[k2(91, 90)] = true                     -- a tree, a wall
  heavy[k2(92, 90)] = true                                                  -- too much lies there (F.YARD_WEIGHT)
  unloaded[k2(93, 91)] = true                                               -- not loaded
  drop(90, 91, "Base.LogStacks4"); drop(91, 91, "Base.LogStacks4", 2)
  local c = M.census({NC.FZ.Rect(Y)})
  local ok = true
  ok = chk("census: 8 tiles, 10 spots, 3 used, 5 free, 2 blocked, 1 covered, 1 unseen", c.tiles == 8 and c.spots == 10
    and c.used == 3 and c.free == 5 and c.blocked == 2 and c.covered == 1 and c.unseen == 1 and c.air == 0 and c.bundles == 3,
    c.tiles .. "/" .. c.spots .. "/" .. c.used .. "/" .. c.free .. "/" .. c.blocked .. "/" .. c.covered .. "/" .. c.unseen) and ok
  ok = chk("census: the note says each", M.kindNote(SK, "yard") == "Wood yard: 3 of 10 spots used. 1 tile is too far from you"
    .. " to count. 2 tiles have a tree, a wall or no floor. 1 tile is covered (logs or other things lie there): clear it to"
    .. " make room.", M.kindNote(SK, "yard")) and ok

  -- a yard drawn while standing upstairs: its tiles are on floor 1, where nothing was built
  reset()
  local U = zone("fyard", "Y1", "Wood yard 1", 90, 90, 93, 90)
  U.z = 1
  local R = patch("C9", "Clearing 9", 120, 100, 123, 102)
  drop(120, 100, "Base.Log", 8)
  local z = npc("Hal", {ropes = 4})
  tick(30)
  ok = chk("upstairs: the note says why and what to do", M.kindNote(SK, "yard") == "Wood yard: no tile in it can take a"
    .. " bundle. 4 tiles are drawn upstairs where there is no floor: draw the yard again while standing on the ground floor.",
    M.kindNote(SK, "yard")) and ok
  ok = chk("upstairs: one console line, the logs wait", linesWith("[EmpireWoodYard] Hal: the wood yard has no tile a bundle can"
    .. " stand on; bundles go to the collection crate until it has room.") == 1 and countIn(R, "Base.Log") == 8 and #intake == 0,
    lastLine("Hal:")) and ok
  local kn = M.kingNeeds()
  ok = chk("upstairs: the card", #kn == 1 and kn[1].text == "The wood yard has no tile a bundle can stand on: draw it again while"
    .. " standing on the ground floor.", kn[1] and kn[1].text) and ok
  U.z = 0                                                                   -- King draws it again on the ground
  tick(60, function() return patchesLeft() == 0 end)
  ok = chk("upstairs, drawn again on the ground: 2 bundles stacked, the card gone", countIn(U, "Base.LogStacks4") == 2
    and patchesLeft() == 0 and #M.kingNeeds() == 0) and ok

  -- a yard with things lying on every tile: room, but covered
  reset()
  local V = zone("fyard", "Y1", "Wood yard 1", 90, 90, 91, 90)
  heavy[k2(90, 90)] = true; heavy[k2(91, 90)] = true
  patch("C9", "Clearing 9", 120, 100, 123, 102)
  drop(120, 100, "Base.Log", 8)
  npc("Hal", {ropes = 4})
  tick(30)
  ok = chk("covered: the console line says why", linesWith("[EmpireWoodYard] Hal: the wood yard has no free spot (0 of 2 spots"
    .. " used, 2 tiles covered by things lying there); bundles go to the collection crate until it has room.") == 1,
    lastLine("Hal:")) and ok
  ok = chk("covered: the note", M.kindNote(SK, "yard") == "Wood yard: 0 of 2 spots used. 2 tiles are covered (logs or other"
    .. " things lie there): clear them to make room.", M.kindNote(SK, "yard")) and ok
  kn = M.kingNeeds()
  ok = chk("covered: the card", #kn == 1 and kn[1].text == "The wood yard has no free spot (0 of 2 spots used, 2 tiles covered by"
    .. " things lying there): clear what lies there, or draw a bigger wood yard.", kn[1] and kn[1].text) and ok
  heavy = {}
  tick(60, function() return patchesLeft() == 0 end)
  ok = chk("covered, cleared: 2 bundles stacked, the card gone", countIn(V, "Base.LogStacks4") == 2 and patchesLeft() == 0
    and #M.kingNeeds() == 0) and ok
  return ok
end

-- 16. Charles's case (2 Dec 2026): a cleared area far out from the base is no reason to walk out there. With 85's rule
--     (EmpireCrewNear) it is forgotten with one line, its logs stay, no rope is asked for it, a near one is still carried
function SC.farpatch()
  reset()
  EmpireCrewNear = {rectNear = function(r) if r.x1 >= 300 then return false, 180 end return true, 0 end}
  local Y = zone("fyard", "Y1", "Wood yard 1", 90, 90, 94, 94)
  local FR = patch("C7", "Clearing 1", 300, 100, 303, 102)
  drop(300, 100, "Base.Log", 12)
  patch("C9", "Clearing 9", 120, 100, 123, 102)
  drop(120, 100, "Base.Log", 8)
  local z, b = npc("Hal", {ropes = 0})
  local ok = true
  ok = chk("far patch: rope asked only for the near area's 8 logs", M.ropeWant(z, b) == 4, M.ropeWant(z, b)) and ok
  ok = chk("far patch: Best jobs counts only the near area", M.pending(SK).readyAreas == 1, M.pending(SK).readyAreas) and ok
  bagPut(z, "Base.Rope", 4)
  tick(80, function() return patchesLeft() == 0 end)
  ok = chk("far patch: forgotten with one line", linesWith("[EmpireWoodYard] Clearing 1 lies 180 tiles past the base, too far"
    .. " for the foresters: forgotten, its logs stay where they lie.") == 1, lastLine("Clearing 1")) and ok
  ok = chk("far patch: its 12 logs stay, never carried; the near area's 2 bundles stacked", countIn(FR, "Base.Log") == 12
    and linesWith("carrying the logs of Clearing 1") == 0 and countIn(Y, "Base.LogStacks4") == 2 and patchesLeft() == 0) and ok
  return ok
end

-- 17. (3 Dec 2026) 80's Best jobs asks how much felled wood waits in the base's finished clearings (M.pending), so a big
--     queue after a clearing finishes gets a second forester. It reads what is remembered (the count at the finish, then
--     each forester pass's look), never a tile of its own. No wood yard: nothing ready. 24 logs or more: two hands; under
--     that one; none once the area is done.
function SC.pending()
  reset()
  local ok = true
  local TWO = M.CFG.TWO_HANDS
  zone("fclear", "C1", "Clearing 1", 120, 100, 129, 101)
  for i = 0, 14 do trees[k2(120 + (i % 10), 100 + math.floor(i / 10))] = {} end     -- 15 trees, 30 logs
  ncStore.ropes = 20
  npc("Hal", {c = "C1", ropes = 16})
  tick(400, function() return patchesLeft() == 1 end)
  local q = M.pending(SK)
  ok = chk("pending: no wood yard, the finished area is remembered but nothing is ready to carry", patchesLeft() == 1
    and q.readyAreas == 0 and q.workers == 0, q.readyAreas .. "/" .. q.workers) and ok
  zone("fyard", "Y1", "Wood yard 1", 90, 90, 94, 94)
  sqCalls = 0
  q = M.pending(SK)
  ok = chk("pending: yard drawn, the 30 logs counted at the finish are two hands' work, no tile read", q.readyAreas == 1
    and q.work == 30 and q.workers == 2 and sqCalls == 0, q.readyAreas .. "/" .. q.work .. "/" .. q.workers .. " reads " .. sqCalls) and ok
  tick(400, function() return M.pending(SK).work < TWO end)
  q = M.pending(SK)
  ok = chk("pending: carried down under " .. TWO .. " logs (the passes' own looks), one hand", q.readyAreas == 1 and q.work > 0
    and q.work < TWO and q.workers == 1, q.readyAreas .. "/" .. q.work .. "/" .. q.workers) and ok
  tick(400, function() return patchesLeft() == 0 end)
  q = M.pending(SK)
  ok = chk("pending: every log in the yard, nothing left", patchesLeft() == 0 and q.readyAreas == 0 and q.work == 0
    and q.workers == 0) and ok
  return ok
end

local ORDER = {"lake", "noyard", "norope", "full", "two", "unloaded", "reload", "deleted", "planter", "noaxe", "spellrope", "mp",
  "cost", "sight", "census", "farpatch", "pending"}
for _, k in ipairs(ORDER) do
  local okS, e = pcall(SC[k])
  if not okS then expect("scenario " .. k .. " runs", false, e) end
end

-- ===================== mutations: each rule, broken, is caught =====================
local function probe(src, scen)
  MUTE = true
  CUR = src
  local okL, res = pcall(SC[scen])
  MUTE = false
  CUR = SRC
  return okL and res == true
end
local allOk = true
for _, k in ipairs(ORDER) do if not probe(SRC, k) then allOk = false end end
expect("M every scenario passes on the real source", allOk)
local MUTANTS = {
  {"planting in the carry area", "lake", {{"if type(zone) == \"table\" and zone.empireHaul then return {} end", ""}}},
  {"felling during a carry spell", "lake", {{"if c and c.H then return nil end", ""}}},
  {"a planted tree felled in the carry area", "lake", {{"if c and c.planned and c.H then return false end", ""}}},
  {"a finished area forgotten", "lake", {{"md.patches[#md.patches + 1] = rec", ""}}},
  {"rope asked with no wood yard", "noyard", {{"if #yards == 0 then return 0 end", ""}}},
  {"carried with no rope", "norope", {{"(ropeOk or s.logs < CFG.LOGS)", "true"}}},
  {"no rope said every hour", "norope", {{"    if r.empty then return end\n", ""}}},
  {"an unloaded part dropped", "unloaded", {{"if not logsLeft and s.unloaded == 0 and", "if not logsLeft and"}}},
  {"no MP pass-through", "mp", {{"if mp() then return orig(bandit, ...) end", ""}}},
  {"a full yard not noted", "full", {{"if logsLeft and not free and not sight then anyFull = true end", ""}}},
  {"another planting area's rectangle used", "planter", {{"if sameRect(Z.Rect(zn), r) then same = true end", ""}}},
  {"no scan reuse", "cost", {{"    if not c or now < c.at or (now - c.at) >= CFG.SCAN_MS then return false end",
    "    if true then return false end"}}},
  {"a scan kept through fast-forward", "cost", {{"(gm - (c.gm or 0)) < CFG.SCAN_GAME_MIN", "true"}}},
  {"a yard out of sight read as full", "sight", {{"local sight = (not free) and (yl.unseen or 0) > 0", "local sight = false"}}},
  {"an old full card kept while the yard is out of sight", "sight", {{"if not c or c.free > 0 or c.unseen > 0 then", "if not c then"}}},
  {"a tile not loaded counted as room", "sight", {{"if ground then res.air = res.air + 1 else res.unseen = res.unseen + 1 end",
    "if ground then res.air = res.air + 1 else res.free = res.free + 1 end"}}},
  {"a yard drawn upstairs read as out of sight", "census", {{"if ground then res.air = res.air + 1 else res.unseen = res.unseen + 1 end",
    "res.unseen = res.unseen + 1"}}},
  {"a covered tile counted as room", "census", {{"if room then res.free = res.free + (per - n) else res.covered = res.covered + 1 end",
    "res.free = res.free + (per - n)"}}},
  {"a tree or wall counted as room", "census", {{"elseif not floorOk or solid then", "elseif not floorOk then"}}},
  {"room words: no tile and covered said as full", "census", {{"    if c and (c.spots or 0) == 0 then\n", "    if false then\n"}}},
  {"a far finished area carried", "farpatch", {{"        if not near then\n", "        if false then\n"}}},
  {"rope asked for a far area", "farpatch", {{"if patchNear(p, fo.s) then logs", "if true then logs"}}},
  -- M.pending (3 Dec 2026, 80's second forester for a finished clearing's queue)
  {"a far finished area counted for Best jobs", "farpatch",
    {{"        if patchNear(p, sk) then\n            local A = S.areas", "        if true then\n            local A = S.areas"}}},
  {"a queue with no wood yard read as ready", "pending", {{"S.full[sk] ~= nil or yardCount(sk) == 0", "S.full[sk] ~= nil"}}},
  {"a full yard read as ready", "full", {{"S.full[sk] ~= nil or yardCount(sk) == 0", "yardCount(sk) == 0"}}},
  {"the count at the finish not kept", "pending", {{"rec.logs, rec.bundles = s.logs, s.bundles", "local _ = s"}}},
  {"the passes' looks not used", "pending", {{"tonumber(A and A.logs or p.logs)", "tonumber(p.logs)"}}},
  {"one hand for any queue", "pending", {{"(out.work >= CFG.TWO_HANDS) and 2 or 1", "1"}}},
}
for _, mu in ipairs(MUTANTS) do
  local src, applied = SRC, true
  for _, fr in ipairs(mu[3]) do
    local a, b2 = src:find(fr[1], 1, true)
    if not a then applied = false; break end
    src = src:sub(1, a - 1) .. fr[2] .. src:sub(b2 + 1)
  end
  if not applied then expect("M mutation '" .. mu[1] .. "' applies", false)
  else expect("M mutation '" .. mu[1] .. "' is caught", probe(src, mu[2]) == false) end
end

realprint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then os.exit(1) end
