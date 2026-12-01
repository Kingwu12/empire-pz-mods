-- Mock test for EmpireCrewRestock.tools (69_CrewRestock.lua) and its call sites in 63_CrewAutoJobs.lua (1 Dec 2026):
-- crew on a base job (forester, fisher, farmer) whose own search finds no tool for it get one carried from base storage
-- into their bag. King: "the entire empire storage is open for crew for appropriate things" (Charles Davis, a forester,
-- said he had no axe while axes sat in the Empire boxes).
-- NPC Crew is a stand-in with the signatures of the installed mod (3.14.93.1): BanditsNPC.Usable(it) (not broken,
-- condition above 0); Storage.MoveItem(from, to, it) -> ok, RoomFor(c, chr, it), AddressOf, BinKey, ParseKey, ResolveBin,
-- BinsFor(site) -> { {key} }, Data(site), ClaimedBins; Base.Zone, Base.SiteFor(z); Haul.MaxCarry(z); Forestry.Zone(brain)
-- (planting area) / ClearZone(brain); Fishing.IsRod (the rod tag), RodCondition (modData fishing_RodCondition, 1.0 when
-- unset), FindRod(z) (bag) -> rod | nil, "norod", RodInStore(z) (fish crate, crew bins, collection crate) -> cont, bin,
-- item; Farm.StatusOf(brain) -> key, text, IsDigTool / IsCutTool (tags), FellToolOk, DigToolIn / CutToolIn / FellToolIn;
-- Water.IsCarrier / Carriers; Livestock.JobKit.storeCarrierOk, Livestock.MilkMarked; Persistence.Reconciled(z) /
-- RestoreOpen(uid); BeaconRegistry.KeyFor / Sites(); Interact.ForestAssign / SetOrder / OrderFish; ForestZones.ZonesOf;
-- BanditCompatibility.InstanceItem(type). Empire's storage list (EmpireSortAll.storage.list) returns rows {c, kind, title}.
-- Each scenario is a function; the mutations at the end break one rule each in 69 or 63 and must make a scenario fail.
-- Run: NODE_PATH=$HOME/node_modules node tests/chores/runner.js EmpireQoL/42/media/lua/client/69_CrewRestock.lua \
--          tests/chores/crewtools_test.lua EmpireQoL/42/media/lua/client/63_CrewAutoJobs.lua
local lines = {}
local realprint = print
function print(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end; lines[#lines + 1] = table.concat(t, " ") end
local function lastLine(pat) for i = #lines, 1, -1 do if lines[i]:find(pat, 1, true) then return lines[i] end end return nil end
local function linesWith(pat) local k = 0; for i = 1, #lines do if lines[i]:find(pat, 1, true) then k = k + 1 end end return k end
local n, fails = 0, 0
local MUTE = false
local function expect(name, c) n = n + 1; if c then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name) end end
-- a check inside a scenario: counted in the main run, silent when a mutation probe runs the scenario
local function chk(name, c) c = c and true or false; if not MUTE then expect(name, c) end return c end

local halos = {}
HaloTextHelper = {addTextWithArrow = function(_, m, _, _, col) halos[#halos + 1] = {msg = m, col = col} end,
  getColorRed = function() return "red" end, getColorGreen = function() return "green" end}
function instanceof(o, cls) return type(o) == "table" and (o.cls == cls or (o.isa ~= nil and o.isa[cls] == true)) end
local mp = false
function isClient() return mp end
local md = {}
ModData = {getOrCreate = function(k) md[k] = md[k] or {}; return md[k] end}
local hourFns = {}
Events = {EveryHours = {Add = function(fn) hourFns[#hourFns + 1] = fn end}}
local function fireHour() for _, fn in ipairs(hourFns) do fn() end end
local PL = {cls = "IsoPlayer", isa = {IsoGameCharacter = true}}
function PL:getPlayerNum() return 0 end
function PL:getPrimaryHandItem() return nil end
function PL:getSecondaryHandItem() return nil end
function getSpecificPlayer() return PL end
function getPlayerHotbar() return {attachedItems = {}} end
function getScriptManager() return {FindItem = function() return nil end} end
ItemTag = {CHOP_TREE = "choptree", DIG_PLOW = "digplow", FISHING_ROD = "fishingrod", CUT_PLANT = "cutplant"}

-- ---- items and containers ----
local function list(t) return {size = function() return #t end, get = function(_, i) return t[i + 1] end} end
local function key(x, y, z, idx) return string.format("%d:%d:%d:%d", x, y, z or 0, idx or 1) end
local world = {}
local function item(ft, o)
  o = o or {}
  local it = {ft = ft, name = o.name or (ft:gsub("^.-%.", "")), tags = {}, cond = o.cond or 10, broken = o.broken == true,
    fav = o.fav == true, w = o.w or 1, md = {}, fluid = o.fluid, milk = o.milk == true}
  for _, t in ipairs(o.tags or {}) do it.tags[t] = true end
  if o.rodCond then it.md.fishing_RodCondition = o.rodCond end
  function it:getFullType() return self.ft end
  function it:getDisplayName() return self.name end
  function it:hasTag(t) return self.tags[t] == true end
  function it:isBroken() return self.broken end
  function it:getCondition() return self.cond end
  function it:setCondition(c) self.cond = c end
  function it:isFavorite() return self.fav end
  function it:getUnequippedWeight() return self.w end
  function it:getModData() return self.md end
  return it
end
local function axe(o) o = o or {}; o.tags = {"choptree"}; o.name = o.name or "Axe"; o.w = o.w or 3; return item("Base.Axe", o) end
local function spade(o) o = o or {}; o.tags = {"digplow"}; o.name = o.name or "Shovel"; return item("Base.Shovel", o) end
local function rod(o) o = o or {}; o.tags = {"fishingrod"}; o.name = o.name or "Fishing Rod"; return item("Base.FishingRod", o) end
local function stub() return item("Base.FishingRodBreak", {name = "Broken Fishing Rod"}) end   -- no rod tag
local function bucket(o) o = o or {}; o.name = o.name or "Bucket"; o.fluid = o.fluid or {amt = 0}; return item("Base.BucketEmpty", o) end
local function knife(o) o = o or {}; o.tags = {"cutplant"}; o.name = o.name or "Kitchen Knife"; return item("Base.KitchenKnife", o) end
BanditCompatibility = {InstanceItem = function(ft) if ft == "Base.Axe" then return axe() end return item(ft) end}

local function cont(ctype, x, y, o)
  o = o or {}
  local c = {ctype = ctype, x = x, y = y, z = 0, items = {}, cap = o.cap or 50, maxW = o.maxW or 0,
    parent = o.parent or {cls = "IsoObject"}, bag = o.bag}
  function c:getItems() return list(self.items) end
  function c:getType() return self.ctype end
  function c:getParent() return self.parent end
  function c:getContainingItem() return self.bag end
  function c:contains(it) for _, v in ipairs(self.items) do if v == it then return true end end return false end
  function c:getCapacityWeight() local w = 0; for _, v in ipairs(self.items) do w = w + v.w end return w end
  function c:getMaxWeight() return self.maxW end
  if x then world[key(x, y, 0, 1)] = c end
  return c
end
local function put(c, ...) for _, it in ipairs({...}) do c.items[#c.items + 1] = it end return c end
local function has(c, it) return c:contains(it) end
local function count(c, ft) local k = 0; for _, it in ipairs(c.items) do if it.ft == ft then k = k + 1 end end return k end

-- ---- Empire's storage list ----
local rows = {}
EmpireSortAll = {storage = {list = function(player) return rows end}}
local function row(c, kind, title) rows[#rows + 1] = {c = c, kind = kind or "general", title = title}; return c end

-- ---- crew bases ----
local theSite
local sitesByKey = {}
local function site(x, y, o)
  local s = {x = x, y = y, z = 0, zone = {parts = {{x1 = x - 10, y1 = y - 10, x2 = x + 10, y2 = y + 10}}, z = 0}, storage = {}, bins = {}}
  for k, v in pairs(o or {}) do s[k] = v end
  theSite = s
  sitesByKey[x .. "," .. y .. ",0"] = s
  return s
end

-- ---- crew ----
local crew = {}
local restoreOpen = {}
local function npc(name, o)
  o = o or {}
  local S = o.site or theSite
  local sk = S and (S.x .. "," .. S.y .. ",0") or nil
  local b = {fullname = name, npcUid = "uid-" .. name, program = {name = o.prog or "NPCRelax"}, skills = {},
    weapons = {melee = o.melee}, prodCrate = o.crate, tradeSlots = o.slots, notMine = o.notMine}
  if o.prog == "NPCForest" then
    b.forester = {s = sk}
    if o.plant ~= false then b.plantZone = {fid = "F1"} end
    if o.clear then b.clearZone = {fid = "C1"} end
  elseif o.prog == "NPCFish" then b.fishSite = sk
  elseif o.prog == "NPCFarm" then b.farm = {s = sk}; b.farmStatus = o.status end
  local z = {cls = "IsoZombie", isa = {IsoGameCharacter = true}, brain = b, site = S, atBase = o.atBase ~= false,
    x = o.x or 100, y = o.y or 100, hand = o.hand, vehicle = o.vehicle, maxCarry = o.maxCarry}
  z.inv = cont("none", nil, nil, {parent = z, cap = o.bagCap or 50})
  function z:getX() return self.x end
  function z:getY() return self.y end
  function z:getZ() return 0 end
  function z:getVehicle() return self.vehicle end
  function z:getInventory() return self.inv end
  function z:getPrimaryHandItem() return self.hand end
  crew[#crew + 1] = {brain = b, zombie = z, away = o.away == true}
  return b, z
end
local function prog(b) return b.program and b.program.name end

-- ---- NPC Crew stand-in ----
local moveMode, moves = nil, 0
local function usableIt(it) return it ~= nil and not it.broken and (it.cond or 0) > 0 end
local St = {
  MoveItem = function(from, to, it)
    moves = moves + 1
    if moveMode == "refuse" then return false end
    if moveMode == "error" then error("move broke") end
    for i, v in ipairs(from.items) do if v == it then table.remove(from.items, i); to.items[#to.items + 1] = it; return true end end
    return false end,
  RoomFor = function(c, chr, it) return #c.items < c.cap end,
  AddressOf = function(c) if not c.x then return nil end return {x = c.x, y = c.y, z = c.z or 0, idx = 1} end,
  BinKey = key,
  ParseKey = function(k) local x, y, z, i = tostring(k):match("^(%-?%d+):(%-?%d+):(%-?%d+):(%d+)$")
    if not x then return nil end return {x = tonumber(x), y = tonumber(y), z = tonumber(z), idx = tonumber(i)} end,
  ResolveBin = function(pk) local c = world[key(pk.x, pk.y, pk.z, pk.idx)]; if c then return c, "ok" end return nil, "gone" end,
  BinsFor = function(s) return s.bins or {} end,
  Data = function(s) return s.storage or {} end,
  ClaimedBins = function(x, y, z)
    local s, claims = theSite, {}
    local d = s.storage or {}
    if d.intake then claims[d.intake] = "intake" end
    for k in pairs(d.manual or {}) do claims[k] = "bin" end
    for k in pairs(d.orders or {}) do claims[k] = "order" end
    for _, b in ipairs(s.bins or {}) do claims[b.key] = claims[b.key] or "bin" end
    if d.fishCrate then claims[d.fishCrate] = "fish" end
    if d.dungCrate then claims[d.dungCrate] = "dung" end
    if s.benchCrate then claims[s.benchCrate] = "supply" end
    for _, e in ipairs(crew) do if not e.away and type(e.brain.prodCrate) == "string" then claims[e.brain.prodCrate] = "supply" end end
    return claims, s end,
  IsHeatContainer = function(ct) return ct == "stove" or ct == "campfire" end,
  IsTroughObject = function(o) return type(o) == "table" and o.trough == true end,
}
local Fi = {}
function Fi.IsRod(it) return it ~= nil and it.tags.fishingrod == true end
function Fi.RodCondition(it) return it.md.fishing_RodCondition or 1.0 end
local function rodOk(it) return Fi.IsRod(it) and usableIt(it) and Fi.RodCondition(it) > 0 end
function Fi.FindRod(z) for _, it in ipairs(z.inv.items) do if rodOk(it) then return it end end return nil, "norod" end
function Fi.RodInStore(z)
  local s = z.site
  if not s then return nil end
  local d, keys = s.storage or {}, {}
  if d.fishCrate then keys[#keys + 1] = d.fishCrate end
  for _, b in ipairs(s.bins or {}) do keys[#keys + 1] = b.key end
  if d.intake then keys[#keys + 1] = d.intake end
  for _, k in ipairs(keys) do
    local c = world[k]
    if c then for _, it in ipairs(c.items) do if rodOk(it) then return c, k, it end end end
  end
  return nil
end
function Fi.ZoneOf(s) return s.fishZone end
local Fm = {}
function Fm.StatusOf(b) return b.farmStatus or "idle", "status text" end
function Fm.IsDigTool(it) return it.tags.digplow == true end
function Fm.IsCutTool(it) return it.tags.cutplant == true end
function Fm.FellToolOk(it) return it.tags.choptree == true and usableIt(it) and not it.fav and it.cond >= 3 end
local function bagFind(z, f) for _, it in ipairs(z.inv.items) do if f(it) then return it end end return nil end
function Fm.DigToolIn(z) return bagFind(z, function(it) return Fm.IsDigTool(it) and usableIt(it) end) end
function Fm.CutToolIn(z) return bagFind(z, function(it) return Fm.IsCutTool(it) and usableIt(it) and not it.fav end) end
function Fm.FellToolIn(z) return bagFind(z, Fm.FellToolOk) end
local W = {IsCarrier = function(it) return it.fluid ~= nil end,
  Carriers = function(z) local out = {}; for _, it in ipairs(z.inv.items) do if it.fluid and not it.milk then out[#out + 1] = it end end return out end}
local Lv = {JobKit = {storeCarrierOk = function(it) return it.fluid.amt <= 0 or it.fluid.kind == "TaintedWater" end},
  MilkMarked = function(it) return it.milk == true end}
local I = {
  SetOrder = function(z, p) z.brain.program = {name = p} end,
  OrderFish = function(z, sk) z.brain.fishSite = sk; z.brain.program = {name = "NPCFish"}; return true end,
  ForestAssign = function(z, sk, slot, fid)
    local b = z.brain
    b.forester = b.forester or {}
    b.forester.s = sk
    if slot == "f" then b.plantZone = {fid = fid} else b.clearZone = {fid = fid} end
    return true end,
}
BanditsNPC = {
  TRANSIENT_PROGRAMS = {NPCRoutine = true, NPCDowned = true},
  Usable = usableIt,
  IsRope = function(it) return it ~= nil and (it.ft == "Base.Rope" or it.ft == "Base.SheetRope") end,
  MayCommand = function(z) return z.brain.notMine ~= true end,
  AtBase = function(z) return z.site, (z.site ~= nil and z.atBase) end,
  ResolvedProgram = function(b) return b.program and b.program.name end,
  HoldsPost = function(b) return false, BanditsNPC.ResolvedProgram(b) end,
  Base = {Zone = function(s) return s.zone end, SiteFor = function(z) return z.site end},
  Zones = {ZLevels = function() return {0} end, Contains = function(zone, x, y, z)
    if (z or 0) ~= (zone.z or 0) then return false end
    for _, p in ipairs(zone.parts) do if x >= p.x1 and x < p.x2 + 1 and y >= p.y1 and y < p.y2 + 1 then return true end end
    return false end},
  BeaconRegistry = {KeyFor = function(x, y, z) return x .. "," .. y .. "," .. (z or 0) end, Sites = function() return sitesByKey end},
  Squad = {Collect = function() local out = {}
    for _, e in ipairs(crew) do out[#out + 1] = {brain = e.brain, zombie = (not e.away) and e.zombie or nil, away = e.away, name = e.brain.fullname} end
    return out end},
  Schedule = {IsOn = function() return false end},
  Routine = {MidJob = function(b) return false end},
  Interact = I, Storage = St,
  Haul = {FindSite = function(z, r) return z.site end, MaxCarry = function(z) return z.maxCarry or 0 end},
  Skills = {Level = function(b, k) return 0 end},
  Persistence = {RecordSoon = function() end, Reconciled = function(z) return z.unmatched ~= true end,
    RestoreOpen = function(uid) return restoreOpen[uid] == true end},
  Forestry = {Zone = function(b) return b.plantZone end, ClearZone = function(b) return b.clearZone end},
  ForestZones = {KIND_PLANT = "forest", KIND_CLEAR = "fclear",
    ZonesOf = function(s, kind) return (s.forestZones or {})[kind] or {} end},
  Fishing = Fi, Farm = Fm, Water = W, Livestock = Lv,
}
BanditBrain = {Get = function(z) return z and z.brain end}

-- 82_CrewWoodYard's side, a stand-in: how many ropes a forester should have, and what the rope run found
local ropeWantN, ropeResults = 0, {}
local function reset()
  crew, rows, world, halos, lines, sitesByKey, restoreOpen = {}, {}, {}, {}, {}, {}, {}
  theSite, moveMode, moves, mp = nil, nil, 0, false
  md.EmpireCrewJobs = {}
  EmpireWoodYard, ropeWantN, ropeResults = nil, 0, {}
end
local function woodYard(n)
  ropeWantN = n
  EmpireWoodYard = {ropeWant = function(z, b) return ropeWantN end,
    ropeResult = function(sk, b, k, why) ropeResults[#ropeResults + 1] = {sk = sk, name = b.fullname, k = k, why = why} end}
end
local function rope(o) o = o or {}; o.name = o.name or "Rope"; o.w = o.w or 1; return item("Base.Rope", o) end
local function toolLines() return linesWith("[EmpireCrewTools]") end
local function noShe() for i = 1, #lines do local l = " " .. lines[i]:lower() .. " "
  if l:find("[^%a]she[^%a]") or l:find("[^%a]her[^%a]") then return false end end return true end

-- ---- the files ----
local R, J
local function load69(src) EmpireCrewRestock = nil; assert(load(src, "69_CrewRestock"))(); R = EmpireCrewRestock end
local function load63(src) EmpireCrewJobs = nil; hourFns = {}; assert(load(src, "63_CrewAutoJobs"))(); J = EmpireCrewJobs end
load69(SRC)
load63(SRC2)
expect("loads: tools() is there, crew jobs registers one hourly pass", type(R.tools) == "function" and #hourFns == 1)

local SC = {}

-- 1. the live save: Charles Davis, a forester with a planting area, no axe anywhere NPC Crew looks, axes in the Empire
--    boxes. The far box is read first, the nearer one is used.
function SC.forester()
  reset()
  site(100, 100, {bins = {{key = key(108, 100, 0, 1)}}, storage = {intake = key(90, 100, 0, 1)}})
  put(cont("crate", 108, 100), item("Base.Plank"))                       -- a labelled crew bin: no axe
  cont("crate", 90, 100)                                                 -- the collection crate: empty
  local far = row(cont("crate", 109, 105), "general", "Wooden Crate")
  local box = row(cont("crate", 104, 100), "general", "Crate")
  local broken, worn, fav, good, good2 = axe({cond = 0}), axe({broken = true}), axe({fav = true}), axe(), axe()
  local axe3, shovel = axe(), spade()
  put(box, broken, worn, fav, good, good2)
  put(far, axe3, shovel)
  local cb, cz = npc("Charles Davis", {prog = "NPCForest"})
  fireHour()
  local ok = true
  ok = chk("forester: the nearest usable axe is in his bag", has(cz.inv, good) and not has(box, good)) and ok
  ok = chk("forester: one axe only, the second and the far one stay", count(cz.inv, "Base.Axe") == 1 and has(box, good2)
    and has(far, axe3)) and ok
  ok = chk("forester: never the broken, the worn-out or the favourite axe", has(box, broken) and has(box, worn) and has(box, fav)) and ok
  ok = chk("forester with a planting area: a spade too", has(cz.inv, shovel) and #cz.inv.items == 2) and ok
  ok = chk("console: one line per tool, naming the box and where",
    lastLine("[EmpireCrewTools] Charles Davis: Axe from Crate at 104,100") ~= nil
    and lastLine("[EmpireCrewTools] Charles Davis: Shovel from Wooden Crate at 109,105") ~= nil and toolLines() == 2) and ok
  ok = chk("no halo, no error, no she/her in the console", #halos == 0 and linesWith("error") == 0 and noShe()) and ok
  lines = {}
  fireHour()
  ok = chk("next hour: he has them, nothing more moves", toolLines() == 0 and #cz.inv.items == 2 and #box.items == 4) and ok
  return ok
end

-- 2. never from the NEVER list of 69 (the same base storage read as the restock)
function SC.never()
  reset()
  site(100, 100, {storage = {dungCrate = key(91, 100, 0, 1), manual = {[key(92, 100, 0, 1)] = false},
    orders = {[key(93, 100, 0, 1)] = true}}, benchCrate = key(94, 100, 0, 1)})
  local forb = {
    row(cont("crate", 110, 100)),                                         -- Ivy's ingredient crate
    row(cont("crate", 107, 103)),                                         -- a parked trade's crate of someone away
    row(cont("crate", 91, 100)),                                          -- the dung crate
    row(cont("crate", 92, 100)),                                          -- a box the player took out of crew storage
    row(cont("crate", 93, 100)),                                          -- a sorter order crate
    row(cont("crate", 94, 100)),                                          -- a bench's own container
    row(cont("compostbin", 95, 100), "compost"),                          -- a compost bin
    row(cont("stove", 96, 100)),                                          -- a stove
    row(cont("trough", 97, 100, {parent = {trough = true}})),             -- a feeding trough
    row(cont("none", nil, nil, {parent = PL})),                           -- the player's inventory
    row(cont("bag", 98, 101, {bag = {}})),                                -- a bag in a box
    row(cont("crate", 150, 100)),                                         -- outside the crew base area
  }
  for _, c in ipairs(forb) do put(c, axe()) end
  local hb, hz = npc("Hal", {prog = "NPCGuard", x = 102, y = 102})      -- another crew member, an axe in his bag
  hz.inv.x, hz.inv.y = 102, 102
  put(hz.inv, axe())
  row(hz.inv)
  forb[#forb + 1] = hz.inv
  npc("Ivy", {prog = "NPCWork", crate = key(110, 100, 0, 1), x = 110})
  npc("Ada", {away = true, slots = {cooking = {prodCrate = key(107, 103, 0, 1)}}})
  local favBox = row(put(cont("crate", 99, 100), axe({fav = true})))
  local cb, cz = npc("Charles Davis", {prog = "NPCForest", plant = false, clear = true})
  fireHour()
  local untouched = true
  for _, c in ipairs(forb) do if count(c, "Base.Axe") ~= 1 then untouched = false end end
  local ok = true
  ok = chk("never: every excluded place keeps its axe, the favourite too, nothing comes", untouched
    and count(favBox, "Base.Axe") == 1 and #cz.inv.items == 0 and toolLines() == 0) and ok
  local plain = row(put(cont("crate", 104, 104), axe()))
  fireHour()
  ok = chk("never: an axe in a plain box in the base comes", count(cz.inv, "Base.Axe") == 1 and #plain.items == 0) and ok
  return ok
end

-- 3. broken or worn-out tools never count and never come
function SC.broken()
  reset()
  site(100, 100)
  local box = row(put(cont("crate", 104, 100), axe({cond = 0}), axe({broken = true})))
  local cb, cz = npc("Charles Davis", {prog = "NPCForest", plant = false, clear = true})
  fireHour()
  local ok = chk("broken: an axe at condition 0 and a worn-out one stay in the box", #cz.inv.items == 0 and #box.items == 2)
  put(cz.inv, axe({cond = 0}))
  put(box, axe())
  fireHour()
  ok = chk("broken: a broken axe in the bag counts as none, a usable one comes", count(cz.inv, "Base.Axe") == 2
    and #box.items == 2) and ok
  return ok
end

-- 4. leave it alone when the forester already has one: a crew bin, the collection crate, the bag, the hand, the melee slot
function SC.has()
  reset()
  site(100, 100, {bins = {{key = key(108, 100, 0, 1)}}, storage = {intake = key(90, 100, 0, 1)}})
  local bin = put(cont("crate", 108, 100), axe())
  local intake = cont("crate", 90, 100)
  local box = row(put(cont("crate", 104, 100), axe(), axe()))
  local cb, cz = npc("Charles Davis", {prog = "NPCForest", plant = false, clear = true})
  local ok = true
  fireHour()
  ok = chk("has: an axe in a crew bin (NPC Crew fetches it), nothing from the Empire box", #cz.inv.items == 0 and #box.items == 2
    and #bin.items == 1) and ok
  bin.items = {}
  put(intake, axe())
  fireHour()
  ok = chk("has: an axe in the collection crate, nothing comes", #cz.inv.items == 0 and #box.items == 2) and ok
  intake.items = {}
  local own = axe()
  put(cz.inv, own)
  fireHour()
  ok = chk("has: an axe in the bag, nothing comes", #cz.inv.items == 1 and #box.items == 2) and ok
  cz.inv.items = {}
  cz.hand = axe()
  fireHour()
  ok = chk("has: an axe in the hand, nothing comes", #cz.inv.items == 0 and #box.items == 2) and ok
  cz.hand = nil
  cb.weapons.melee, cb.npcMeleeState = "Base.Axe", {c = 8}
  fireHour()
  ok = chk("has: an axe on the melee slot (NPC Crew's brain), nothing comes", #cz.inv.items == 0 and #box.items == 2) and ok
  cb.npcMeleeState.c = 0
  fireHour()
  ok = chk("has: the melee slot's axe at condition 0 counts as none, one comes", count(cz.inv, "Base.Axe") == 1
    and #box.items == 1 and toolLines() == 1) and ok
  return ok
end

-- 5. the spade only for a planting area; no area, no tool
function SC.spade()
  reset()
  site(100, 100)
  local box = row(put(cont("crate", 104, 100), axe(), axe(), spade(), spade()))
  local ab, az = npc("Abe", {prog = "NPCForest", plant = false, clear = true})
  local bb, bz = npc("Bo", {prog = "NPCForest", plant = false, x = 101})
  fireHour()
  local ok = chk("spade: a clear-fell forester gets an axe and no spade", count(az.inv, "Base.Axe") == 1 and #az.inv.items == 1)
  ok = chk("spade: a forester with no area gets nothing", #bz.inv.items == 0 and #box.items == 3) and ok
  return ok
end

-- 6. the fisher's rod: NPC Crew's rod test, never the broken stub
function SC.fisher()
  reset()
  site(100, 100, {fishZone = {}, storage = {fishCrate = key(101, 100, 0, 1)}})
  local fc = cont("crate", 101, 100)                                     -- the fish crate: empty
  local zero, cond0, fav, good = rod({rodCond = 0}), rod({cond = 0}), rod({fav = true}), rod()
  local st = stub()
  local shelf = row(put(cont("shelves", 104, 102), st, zero, cond0, fav, good), "general", "Shelves")
  local fb, fz = npc("Fay", {prog = "NPCFish"})
  fireHour()
  local ok = true
  ok = chk("fisher: the good rod is in the bag", has(fz.inv, good) and #fz.inv.items == 1) and ok
  ok = chk("fisher: never the broken stub, a worn-out rod (rod condition 0 or condition 0) or the favourite",
    has(shelf, st) and has(shelf, zero) and has(shelf, cond0) and has(shelf, fav)) and ok
  ok = chk("fisher: one console line", lastLine("[EmpireCrewTools] Fay: Fishing Rod from Shelves at 104,102") ~= nil
    and toolLines() == 1) and ok
  -- a rod in the fish crate: NPC Crew's fisher fetches that one herself
  put(shelf, rod())
  put(fc, rod())
  local gb, gz = npc("Gus", {prog = "NPCFish", x = 101})
  lines = {}
  fireHour()
  ok = chk("fisher: a rod in the fish crate, nothing from the shelves", #gz.inv.items == 0 and #shelf.items == 5 and toolLines() == 0) and ok
  return ok
end

-- 7. the farmer: only what NPC Crew's farmer status says she waits for
function SC.farmer()
  reset()
  site(100, 100)
  local water, milk, empty, favKnife, kn = bucket({fluid = {amt = 5, kind = "Water"}}), bucket({milk = true}), bucket(),
    knife({fav = true}), knife()
  local box = row(put(cont("crate", 104, 100), water, milk, empty, favKnife, kn))
  local box2 = row(put(cont("crate", 109, 105), bucket()))
  local mb, mz = npc("Mo", {prog = "NPCFarm", status = "nocan"})
  local pb, pz = npc("Pia", {prog = "NPCFarm", status = "nocuttool", x = 101})
  local rb, rz = npc("Ron", {prog = "NPCFarm", status = "idle", x = 102})
  fireHour()
  local ok = true
  ok = chk("farmer 'no bucket': the empty bucket, not the drinking water or the milk bucket", has(mz.inv, empty)
    and #mz.inv.items == 1 and has(box, water) and has(box, milk)) and ok
  ok = chk("farmer 'no cutting tool': the knife, not the favourite", has(pz.inv, kn) and #pz.inv.items == 1 and has(box, favKnife)) and ok
  ok = chk("farmer with nothing to wait for: nothing", #rz.inv.items == 0 and #box2.items == 1) and ok
  return ok
end

-- 8. multiplayer: nothing, neither the hourly pass nor tools() itself
function SC.mp()
  reset()
  local S = site(100, 100)
  local box = row(put(cont("crate", 104, 100), axe()))
  local cb, cz = npc("Charles Davis", {prog = "NPCForest", plant = false, clear = true})
  mp = true
  fireHour()
  local ok = chk("MP: the hourly pass moves nothing", #cz.inv.items == 0 and #box.items == 1 and moves == 0)
  local n0, _, why = R.tools(R.newPass(PL, {}), cz, cb, "NPCForest", S, "100,100,0")
  ok = chk("MP: tools() itself does nothing", n0 == 0 and why == "single player only" and #cz.inv.items == 0 and moves == 0) and ok
  mp = false
  return ok
end

-- 9. NPC Crew's bag gate: nothing before Persistence has matched the bag to its save
function SC.gate()
  reset()
  site(100, 100)
  local box = row(put(cont("crate", 104, 100), axe()))
  local cb, cz = npc("Charles Davis", {prog = "NPCForest", plant = false, clear = true})
  cz.unmatched = true
  fireHour()
  local ok = chk("gate: bag not matched yet, nothing moves", #cz.inv.items == 0 and moves == 0)
  cz.unmatched = nil
  restoreOpen["uid-Charles Davis"] = true
  fireHour()
  ok = chk("gate: a restore still open, nothing moves", #cz.inv.items == 0 and moves == 0) and ok
  restoreOpen = {}
  fireHour()
  ok = chk("gate: matched, the axe comes", count(cz.inv, "Base.Axe") == 1) and ok
  return ok
end

-- 10. room in the bag, the way NPC Crew's forester asks it (RoomFor, or within Haul.MaxCarry)
function SC.room()
  reset()
  site(100, 100)
  local box = row(put(cont("crate", 104, 100), axe()))
  local cb, cz = npc("Charles Davis", {prog = "NPCForest", plant = false, clear = true, bagCap = 0, maxCarry = 2})
  fireHour()
  local ok = chk("room: a full bag and an axe heavier than the carry limit, nothing moves", #cz.inv.items == 0 and moves == 0)
  cz.maxCarry = 10
  fireHour()
  ok = chk("room: within the carry limit, the axe comes", count(cz.inv, "Base.Axe") == 1) and ok
  return ok
end

-- 11. one axe, two foresters; NPC Crew's move refusing or throwing
function SC.two()
  reset()
  site(100, 100)
  local box = row(put(cont("crate", 104, 100), axe()))
  local cb, cz = npc("Charles Davis", {prog = "NPCForest", plant = false, clear = true})
  local db, dz = npc("Dora", {prog = "NPCForest", plant = false, clear = true, x = 103})
  fireHour()
  local ok = chk("two foresters, one axe: one of them has it, never both, the box is empty",
    #cz.inv.items + #dz.inv.items == 1 and #box.items == 0 and toolLines() == 1)
  reset()
  site(100, 100)
  box = row(put(cont("crate", 104, 100), axe()))
  cb, cz = npc("Charles Davis", {prog = "NPCForest", plant = false, clear = true})
  moveMode = "refuse"
  fireHour()
  ok = chk("NPC Crew's move declines: nothing lost, nothing duplicated, no line", #cz.inv.items == 0 and #box.items == 1
    and toolLines() == 0) and ok
  moveMode = "error"
  lines = {}
  fireHour()
  ok = chk("NPC Crew's move throws: caught, said once", #cz.inv.items == 0 and #box.items == 1
    and linesWith("Charles Davis: move error") == 1) and ok
  moveMode = nil
  return ok
end

-- 12. right after a job is given: 63's assignOne (the Crew economy window and the Best jobs planner's apply)
function SC.assign()
  reset()
  site(100, 100, {fishZone = {}, forestZones = {forest = {{fid = "F1"}}, fclear = {}}})
  local box = row(put(cont("crate", 104, 100), axe(), spade(), rod()))
  local eb, ez = npc("Eli", {prog = "NPCRelax"})
  local okA = J.assignOne(PL, ez, "forest")
  local ok = chk("assign: Eli is a forester", okA == true and prog(eb) == "NPCForest")
  ok = chk("assign: his axe and spade come right away", count(ez.inv, "Base.Axe") == 1 and count(ez.inv, "Base.Shovel") == 1
    and lastLine("[EmpireCrewTools] Eli: Axe from Crate at 104,100") ~= nil) and ok
  local fb, fz = npc("Fay", {prog = "NPCRelax", x = 101})
  J.assignOne(PL, fz, "fish")
  ok = chk("assign: a new fisher gets the rod right away", prog(fb) == "NPCFish" and count(fz.inv, "Base.FishingRod") == 1
    and #box.items == 0) and ok
  return ok
end

-- 13. not ours to command, in a car, away: left alone
function SC.skip()
  reset()
  site(100, 100)
  local box = row(put(cont("crate", 104, 100), axe(), axe(), axe()))
  local ab, az = npc("Abe", {prog = "NPCForest", plant = false, clear = true, away = true})
  local bb, bz = npc("Bo", {prog = "NPCForest", plant = false, clear = true, notMine = true})
  local cb, cz = npc("Cy", {prog = "NPCForest", plant = false, clear = true, vehicle = {}})
  fireHour()
  return chk("skip: away, not yours to command, in a car: nothing moves", #az.inv.items + #bz.inv.items + #cz.inv.items == 0
    and #box.items == 3 and moves == 0)
end

-- 14. a forester working a clearing outside the base area still gets the axe from her job's base
function SC.outside()
  reset()
  site(100, 100)
  local box = row(put(cont("crate", 104, 100), axe()))
  local cb, cz = npc("Charles Davis", {prog = "NPCForest", plant = false, clear = true, x = 130, atBase = false})
  fireHour()
  return chk("outside the base area: the axe still comes from the job's base", count(cz.inv, "Base.Axe") == 1 and #box.items == 0)
end

-- 15. rope for the wood yard (82_CrewWoodYard): as many as 82 asks for, nearest box first, under 3/4 of her carry limit;
--     none when NPC Crew's own store can tie a bundle; none anywhere is told to 82 (it says so once in the crew window)
function SC.rope()
  reset()
  site(100, 100, {bins = {{key = key(108, 100, 0, 1)}}, storage = {intake = key(90, 100, 0, 1)}})
  local bin = cont("crate", 108, 100)
  cont("crate", 90, 100)
  local far = row(put(cont("crate", 109, 106), rope(), rope(), rope()), "general", "Wooden Crate")
  local near = row(put(cont("crate", 103, 100), rope(), rope(), rope(), rope(), rope(), rope()), "general", "Crate")
  local cb, cz = npc("Charles Davis", {prog = "NPCForest", plant = false, clear = true, maxCarry = 20})
  put(cz.inv, axe())
  woodYard(8)
  fireHour()
  local ok = true
  ok = chk("rope: 8 ropes for 16 logs, the near box emptied first", count(cz.inv, "Base.Rope") == 8 and #near.items == 0
    and #far.items == 1) and ok
  ok = chk("rope: one console line with the tag, both boxes named",
    lastLine("[EmpireWoodYard] Charles Davis: 8 ropes from Crate at 103,100 and Wooden Crate at 109,106 for the wood yard"
      .. " (2 ropes tie 4 logs)") ~= nil and linesWith("[EmpireWoodYard]") == 1 and toolLines() == 0) and ok
  ok = chk("rope: 82 is told 8 came, for her base", #ropeResults == 1 and ropeResults[1].k == 8 and ropeResults[1].sk == "100,100,0")
    and ok
  lines, ropeResults = {}, {}
  fireHour()
  ok = chk("rope: next hour she has them, nothing more moves", count(cz.inv, "Base.Rope") == 8 and #far.items == 1
    and linesWith("[EmpireWoodYard]") == 0 and #ropeResults == 0) and ok
  -- NPC Crew's own store (a crew bin) can tie a bundle: her own rope trip fetches it, nothing from Empire storage
  cz.inv.items = {}
  put(bin, rope(), rope())
  fireHour()
  ok = chk("rope: 2 in a crew bin, nothing from the Empire box", #cz.inv.items == 0 and #far.items == 1) and ok
  -- none anywhere: 82 is told why
  bin.items, far.items = {}, {}
  fireHour()
  ok = chk("rope: none in storage, 82 told 'no rope in Empire storage'", #ropeResults == 1 and ropeResults[1].k == 0
    and ropeResults[1].why == "no rope in Empire storage" and #cz.inv.items == 0) and ok
  -- her carry limit: 20, the axe 3: ropes stop at 15 (3/4)
  ropeResults = {}
  put(far, rope(), rope(), rope(), rope(), rope(), rope(), rope(), rope(), rope(), rope(), rope(), rope(), rope(), rope())
  put(cz.inv, axe())
  woodYard(16)
  fireHour()
  ok = chk("rope: never past 3/4 of her carry limit (axe 3 + 12 ropes = 15 of 20)", count(cz.inv, "Base.Rope") == 12
    and #far.items == 2) and ok
  -- 82 asks for none (no wood yard, or under 4 logs): nothing
  cz.inv.items = {}
  woodYard(0)
  fireHour()
  ok = chk("rope: none asked, none moved", #cz.inv.items == 0 and #far.items == 2) and ok
  ok = chk("rope: no she/her in the console", noShe()) and ok
  return ok
end

local ORDER = {"forester", "never", "broken", "has", "spade", "fisher", "farmer", "mp", "gate", "room", "two", "assign", "skip", "outside",
  "rope"}
for _, k in ipairs(ORDER) do SC[k]() end

-- the restock still loads its own way: no NPC Crew -> tools() says so
local savedB = BanditsNPC
BanditsNPC = nil
local n1, _, why1 = R.tools(R.newPass(PL, {}), {}, {}, "NPCForest", {}, "k")
expect("without NPC Crew: tools() says it isn't ready", n1 == 0 and why1 == "NPC Crew isn't ready")
BanditsNPC = savedB

-- ===================== mutations: each rule, broken, is caught =====================
local function probe(s69, s63, scen)
  MUTE = true
  local okL, res = pcall(function() load69(s69); load63(s63); return SC[scen]() end)
  MUTE = false
  load69(SRC)
  load63(SRC2)
  return okL and res == true
end
local allOk = true
for _, k in ipairs(ORDER) do if not probe(SRC, SRC2, k) then allOk = false end end
expect("M every scenario passes on the real source", allOk)
local MUTANTS = {
  {"no MP guard in tools()", "69", "mp", {{"    if mp then return 0, nil, \"single player only\" end\n", ""}}},
  {"a broken axe counts", "69", "broken", {{"fits = function(a, it) return usable(a, it) and hasTag(it, \"CHOP_TREE\") end",
    "fits = function(a, it) return hasTag(it, \"CHOP_TREE\") end"}}},
  {"her own tool ignored", "69", "has", {{"if not n.has and not n.store and KINDS", "if not n.store and KINDS"}}},
  {"NPC Crew's own store ignored", "69", "has", {{"if not n.has and not n.store and KINDS", "if not n.has and KINDS"}}},
  {"the hand ignored", "69", "has", {{"    if held and fits(a, held) then return true end\n", ""}}},
  {"the melee slot ignored", "69", "has", {{"            if fits(a, probe) then return true end\n", ""}}},
  {"the melee slot's condition ignored", "69", "has", {{"if c ~= nil then probe:setCondition(c) end", ""}}},
  {"the collection crate ignored", "69", "has",
    {{"if type(d) == \"table\" and type(d.intake) == \"string\" then keys[#keys + 1] = d.intake end", ""}}},
  {"a rod at rod condition 0 counts", "69", "fisher", {{" and (tonumber(Fi.RodCondition(it)) or 0) > 0 end)", " end)"}}},
  {"the broken stub counts", "69", "fisher", {{"yes = Fi.IsRod(it) == true and usable(a, it)", "yes = usable(a, it)"}}},
  {"NPC Crew's rod store ignored", "69", "fisher", {{"store = asks(Fi and Fi.RodInStore, z) == true", "store = false"}}},
  {"taken from a bag", "69", "never", {{"if not c or carried(c) then return end", "if not c then return end"}}},
  {"taken from an ingredient crate", "69", "never", {{"        if rp.crates[key] then return end", ""}}},
  {"favourites taken", "69", "never", {{"if ft and not favourite(it) then", "if ft then"}}},
  {"no bag gate", "69", "gate", {{"    if not bagReady(a, z, b) then return 0, nil, \"the bag isn't matched to its save yet\" end\n", ""}}},
  {"more than one tool of a kind", "69", "forester",
    {{"print(TLOG .. name .. \": \" .. label(e.it) .. \" from \" .. placeOf(e.s))\n                        break",
      "print(TLOG .. name .. \": \" .. label(e.it) .. \" from \" .. placeOf(e.s))"}}},
  {"not the nearest box", "69", "forester", {{"if dp ~= dq then return dp < dq end", ""}}},
  {"a spade without a planting area", "69", "spade", {{"if plant then want[#want + 1] = \"spade\" end", "want[#want + 1] = \"spade\""}}},
  {"an axe with no area", "69", "spade", {{"if plant or clear then want[#want + 1] = \"axe\" end", "want[#want + 1] = \"axe\""}}},
  {"a bucket of drinking water taken", "69", "farmer",
    {{"and a.B.Livestock.JobKit.storeCarrierOk(it) == true and usable(a, it)", "and usable(a, it)"}}},
  {"a milk bucket taken", "69", "farmer", {{"yes = a.B.Water.IsCarrier(it) == true and not milkMarked(a, it)",
    "yes = a.B.Water.IsCarrier(it) == true"}}},
  {"the farmer's status ignored", "69", "farmer", {{"local kind = FARM_WAIT[key or \"\"]", "local kind = \"bucket\""}}},
  {"no room check", "69", "room", {{"if not bagRoom(a, z, inv, e.it) then", "if false then"}}},
  {"carry limit not asked", "69", "room", {{"if isFn(a.H, \"MaxCarry\") then pcall(function() mw = tonumber(a.H.MaxCarry(z)) or 0 end) end", ""}}},
  {"no tools on the hourly pass", "63", "forester", {{"local okTl, errTl = pcall(toolPass, a, pass)", "local okTl, errTl = true, nil"}}},
  {"no tools right after a job is given", "63", "assign", {{"if m.done then toolsFor(a, pass, z, b, job.prog) end", ""}}},
  {"someone else's crew served", "63", "skip", {{"if mine and not inCar then toolsFor", "if not inCar then toolsFor"}}},
  {"crew in a car served", "63", "skip", {{"if mine and not inCar then toolsFor", "if mine then toolsFor"}}},
  {"the job's base not looked up", "63", "outside", {{"pcall(function() site = a.R.Sites()[sk] end)", ""}}},
  {"rope past the 3/4 carry mark", "69", "rope", {{"return (cw + w) <= mw * ROPE_FULL_AT", "return true"}}},
  {"rope not nearest first", "69", "rope", {{"return fp < fq or (fp == fq and p.i < q.i)", "return p.i < q.i"}}},
  {"rope taken while NPC Crew's own store has it", "69", "rope", {{"store = storeN >= ROPES_PER_BUNDLE", "store = false"}}},
  {"rope topped past what 82 asks", "69", "rope", {{"        if n >= want then break end\n", ""}}},
  {"82 not told there is no rope", "69", "rope", {{"if isFn(WY, \"ropeResult\") then pcall(WY.ropeResult, sk, b, k, rwhy) end", ""}}},
}
for _, mu in ipairs(MUTANTS) do
  local src, applied = (mu[2] == "69") and SRC or SRC2, true
  for _, fr in ipairs(mu[4]) do
    local a, b2 = src:find(fr[1], 1, true)
    if not a then applied = false; break end
    src = src:sub(1, a - 1) .. fr[2] .. src:sub(b2 + 1)
  end
  if not applied then expect("M mutation '" .. mu[1] .. "' applies", false)
  else
    local passed
    if mu[2] == "69" then passed = probe(src, SRC2, mu[3]) else passed = probe(SRC, src, mu[3]) end
    expect("M mutation '" .. mu[1] .. "' is caught", passed == false)
  end
end

realprint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then os.exit(1) end
