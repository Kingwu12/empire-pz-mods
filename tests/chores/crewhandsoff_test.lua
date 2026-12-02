-- Mock test for 79_CrewHandsOff.lua (1 Dec 2026) with EmpireSortAll_Config.lua section 5 (SRC2): the crew's drop crates
-- are the crew's alone and get filed into the Empire store by the base sorter's rules (what a crew job needs stays),
-- crew bases get a collection crate and a manure crate, animal zones get keepers, trough roles and manure raking, a
-- choice made by hand always wins, and NPC Crew's hauler and the sorter never move an item back and forth.
-- NPC Crew is a stand-in with the signatures of the installed mod (3.14.93.1): Storage.SetIntake / SetFishCrate /
-- SetDungCrate(site, key)
-- -> true | false, why / BinKey "x:y:z:idx" / ParseKey / AddressOf / ResolveBin -> c, "ok" | nil, "gone" | nil, "nosquare"
-- / FreeWeight / YieldCrateReach(site, x, y, range) / ClaimedBins / ParkedSupply / ImplicitSupplyKey; Livestock.ZonesOfSite
-- -> groups { lead, keys, zones, name, loaded } / KeepersOf / HasAssignment / TroughsOf -> { t, key, x, y, z } / TroughFill
-- -> { content } / TroughRole / Rule / ZoneRec / SiteRec / SetRule(sk, lead, field, value, key) -> ok, code / Barrel ->
-- obj, state, info / ZoneDist / FeedInfo / FeedAllowed; Interact.AssignLivestock(zombie, sk, zk, all) -> ok, code;
-- KeeperEnabled; Squad.Collect; Farm.CropList / SeedTypesOf / PacketTypesOf / Fields / Rule; BeaconRegistry; the crew's
-- tool tests Livestock.TOOL_RANK / IsToolType / ButcherLive / MilkBucketType / IsCleanerType, Water.IsCarrier,
-- Farm.IsDigTool / IsCutTool / IsFellTool / CareKind.
-- EmpireSortAll.run is a stand-in sorter that files like smartSort's deposit: it never files into an excluded box, and
-- it invalidates the base index unless opts.keepCache (as EmpireSortAll_Client run does).
-- Run: NODE_PATH=$HOME/node_modules node tests/chores/runner.js EmpireQoL/42/media/lua/client/79_CrewHandsOff.lua \
--          tests/chores/crewhandsoff_test.lua EmpireSortAll/42/media/lua/client/EmpireSortAll_Config.lua
local handlers = {}
Events = setmetatable({}, {__index = function(t, name)
  local e = {Add = function(f) handlers[name] = handlers[name] or {}; table.insert(handlers[name], f) end,
    Remove = function(f) local h = handlers[name] or {}; for i = #h, 1, -1 do if h[i] == f then table.remove(h, i) end end end}
  rawset(t, name, e); return e end})
local function fire(name, ...) local h = {}; for i, f in ipairs(handlers[name] or {}) do h[i] = f end; for _, f in ipairs(h) do f(...) end end
local function nh(name) return #(handlers[name] or {}) end
local lines = {}
local realprint = print
function print(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end; lines[#lines + 1] = table.concat(t, " ") end
local function said(pat) for i = #lines, 1, -1 do if lines[i]:find(pat, 1, true) then return lines[i] end end return nil end
local function saidN(pat) local k = 0; for _, l in ipairs(lines) do if l:find(pat, 1, true) then k = k + 1 end end return k end
local n, fails = 0, 0
local function expect(name, c) n = n + 1; if c then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name) end end

local mp = false
function isClient() return mp end
local NOW = 0
function getTimestampMs() return NOW end
local md = {}
ModData = {getOrCreate = function(k) md[k] = md[k] or {}; return md[k] end}
local halos = {}
HaloTextHelper = {addTextWithArrow = function(_, t) halos[#halos + 1] = t end,
  getColorGreen = function() return "g" end, getColorRed = function() return "r" end}
function getTextOrNull(k) local t = {IGUI_ContainerTitle_fridge = "Fridge", IGUI_ContainerTitle_freezer = "Freezer",
  IGUI_ContainerTitle_crate = "Crate"}; return t[k] end
function instanceof(o, cls) return cls == "Food" and type(o) == "table" and o.food == true end
local P = {}
function getSpecificPlayer() return P end
BanditZombie = {CacheLightB = {}}

-- ---- items and boxes ----
local L = {}; L.__index = L
function L:size() return #self.t end
function L:get(i) return self.t[i + 1] end
local nextId = 0
local function item(ft, o) o = o or {}; o.ft = ft; nextId = nextId + 1; o.id = nextId
  function o:getFullType() return self.ft end
  function o:getID() return self.id end
  function o:isFavorite() return self.fav == true end
  function o:isRotten() return self.rot == true end
  function o:getDisplayName() return self.name or (self.ft:gsub("^.-%.", "")) end
  function o:getContainer() return self.cont end
  return o end
local function bk(x, y, z, i) return string.format("%d:%d:%d:%d", x, y, z or 0, i or 1) end
local function tk(x, y, z) return x .. "," .. y .. "," .. (z or 0) end
local boxes, rowsOrder, notLoaded = {}, {}, {}
local function put(c, it) if it.cont then local t = it.cont.t; for i = #t, 1, -1 do if t[i] == it then table.remove(t, i) end end end
  it.cont = c; c.t[#c.t + 1] = it end
local function box(x, y, o)
  o = o or {}
  local ctype = o.ctype or (o.kind == "fridge" and "fridge") or (o.kind == "freezer" and "freezer") or (o.kind == "compost" and "composter") or "crate"
  local sq = {getX = function() return x end, getY = function() return y end, getZ = function() return 0 end}
  local obj = {getSquare = function() return sq end, getModData = function() return {} end}
  local c = {addr = {x = x, y = y, z = 0, idx = 1}, t = {}, cap = o.cap or 50, used = o.used or 0, ctype = ctype,
    kind = o.kind or (o.tags and "tagged") or "general", tags = o.tags, title = o.title or "Crate", home = o.home}
  function c:getItems() return setmetatable({t = self.t}, L) end
  function c:getType() return self.ctype end
  function c:getParent() return obj end
  function c:getAcceptItemFunction() return nil end
  c.key = bk(x, y, 0, 1)
  local mk = x .. "|" .. y .. "|0|" .. ctype   -- EmpireSortAll containerKey
  if o.tags then for tg in pairs(o.tags) do ModData.getOrCreate("EmpireStorageTags")[mk] = tostring(tg); break end end
  if o.primary then c.primary = true; ModData.getOrCreate("EmpireStoragePrimary")[mk] = true end
  for _, it in ipairs(o.items or {}) do put(c, it) end
  boxes[c.key] = c
  if o.row ~= false then rowsOrder[#rowsOrder + 1] = c end
  return c
end
local listCalls = 0

-- ---- the stand-in sorter: files like smartSort's deposit (carriedOnly), never into an excluded box ----
local runs, inval = {}, 0
EmpireBaseCache = {invalidate = function() inval = inval + 1 end}
local function homeFor(it)
  local want = it.home or (it.food and (it.raw and "freezer" or "fridge")) or "general"
  for _, c in ipairs(rowsOrder) do
    if boxes[c.key] == c and not EmpireSortConfig.isExcludedContainer(c) and c.kind == want and c.used < c.cap then return c end
  end
  return nil
end
EmpireSortAll = {
  storage = {list = function() listCalls = listCalls + 1; local out = {}
    for _, c in ipairs(rowsOrder) do if boxes[c.key] == c and not EmpireSortConfig.isExcludedContainer(c) then
      out[#out + 1] = {st = {}, c = c, x = c.addr.x, y = c.addr.y, z = 0, title = c.title, kind = c.kind, tags = c.tags,
        used = c.used, cap = c.cap, canTag = true, items = #c.t, primary = c.primary} end end
    return out end},
  run = function(p, opts)
    runs[#runs + 1] = opts
    for _, src in ipairs(opts.sources or {}) do
      local list = {}
      for _, it in ipairs(src.t) do list[#list + 1] = it end
      for _, it in ipairs(list) do
        local okF = (not opts.itemFilter) or opts.itemFilter(it) == true
        if okF and not it.fav and not (opts.carriedOnly and it.rot) then
          local h = homeFor(it)
          if h and h ~= src then put(h, it) end
        end
      end
    end
    if not opts.keepCache then inval = inval + 1 end
    return true
  end,
}
local base = {x1 = 80, y1 = 80, x2 = 160, y2 = 160}
local inBase, busyP, asleepP = true, false, false
EmpireBases = {activeBase = function() if inBase then return base end return nil end}
-- 13's busy(p, sleepOk): asleep counts only without sleepOk (chores_test checks the real one)
EmpireAutoChores = {busy = function(_, sleepOk) if asleepP and sleepOk ~= true then return true end return busyP end}

-- ---- crew bases ----
local sitesByKey = {}
local function site(x, y) local s = {x = x, y = y, z = 0, storage = {manual = {}}}; sitesByKey[tk(x, y)] = s; return s end

-- ---- NPC Crew stand-in ----
local keeperOn = true
local intakeCalls, fishCalls, dungCalls, refuseIntake, refuseFish, refuseDung, claims, parked = {}, {}, {}, {}, {}, {}, {}, {}
local St = {
  BinKey = function(x, y, z, i) return bk(x, y, z, i) end,
  ParseKey = function(key) local x, y, z, i = tostring(key):match("^(%-?%d+):(%-?%d+):(%-?%d+):(%d+)$"); if not x then return nil end
    return {x = tonumber(x), y = tonumber(y), z = tonumber(z), idx = tonumber(i)} end,
  AddressOf = function(c) return c.addr end,
  ResolveBin = function(pk) local k = bk(pk.x, pk.y, pk.z, pk.idx); if notLoaded[k] then return nil, "nosquare" end
    if boxes[k] then return boxes[k], "ok" end return nil, "gone" end,
  FreeWeight = function(c) return c.cap - c.used end,
  YieldCrateReach = function(s, x, y, r) local dx, dy = x - s.x, y - s.y; local d2 = dx * dx + dy * dy; r = r or 45
    return math.sqrt(d2), d2 > r * r end,
  ClaimedBins = function() return claims, nil end,
  ParkedSupply = function(key) return parked[key] == true end,
  ImplicitSupplyKey = function() return nil end,
  SetIntake = function(s, key) intakeCalls[#intakeCalls + 1] = key
    if refuseIntake[key] then return false, refuseIntake[key] end
    if boxes[key] and boxes[key].ctype:find("trough") then return false, "trough" end
    s.storage.manual[key] = nil; s.storage.intake = key; return true end,
  SetFishCrate = function(s, key) fishCalls[#fishCalls + 1] = key
    if refuseFish[key] then return false, refuseFish[key] end
    local why = claims[key]
    if why and why ~= "bin" then return false, why end
    if s.storage.intake == key then return false, "intake" end
    s.storage.manual[key] = nil; s.storage.fishCrate = key; return true end,
  SetDungCrate = function(s, key) dungCalls[#dungCalls + 1] = key
    if not keeperOn then return false, "off" end
    if refuseDung[key] then return false, refuseDung[key] end
    s.storage.dungCrate = key; return true end,
}
-- livestock: zones per base, rules per base, crew brains
local groupsBy, lvRules, ruleCalls, assignCalls, crew, refuseRule = {}, {}, {}, {}, {}, nil
local DEF = {manure = false, kill = false}
local function lvSite(sk) lvRules[sk] = lvRules[sk] or {zones = {}}; return lvRules[sk] end
local function zrec(sk, lead) local s = lvSite(sk); s.zones[tostring(lead)] = s.zones[tostring(lead)] or {}; return s.zones[tostring(lead)] end
local function keepersOf(sk, lead)
  local out = {}
  for _, e in ipairs(crew) do local lv = e.brain.livestock
    if type(lv) == "table" and lv.s == sk then
      if lv.all == true then if not (lv.x and lv.x[tostring(lead)]) then out[#out + 1] = e end
      elseif type(lv.z) == "table" and lv.z[tostring(lead)] then out[#out + 1] = e end
    end end
  return out end
local Lv = {
  ZonesOfSite = function(s) return groupsBy[tk(s.x, s.y)] or {} end,
  SiteKey = function(s) if type(s) == "table" then return tk(s.x, s.y) end return s end,
  KeepersOf = function(s, lead) return keepersOf(type(s) == "table" and tk(s.x, s.y) or s, lead) end,
  HasAssignment = function(b) local lv = b.livestock; if type(lv) ~= "table" then return false end
    if lv.all then return true end; for _, v in pairs(lv.z or {}) do if v then return true end end; return false end,
  TroughsOf = function(g) return g.troughs or {}, nil end,
  TroughFill = function(obj) return {content = obj and obj.content or "?"} end,   -- takes the trough object (TroughsOf row .t)
  TroughRole = function(sk, lead, key) local r = zrec(sk, lead).troughs; r = r and r[key]; if r == "w" or r == "f" then return r end return nil end,
  Rule = function(sk, lead, field) local z = zrec(sk, lead); if z[field] ~= nil then return z[field] end
    local d = lvSite(sk).def; if field ~= "kill" and d and d[field] ~= nil then return d[field] end return DEF[field] end,
  ZoneRec = function(sk, lead) return lvSite(sk).zones[tostring(lead)] end,
  SiteRec = function(sk) return lvRules[sk] end,
  SetRule = function(sk, lead, field, value, key)
    ruleCalls[#ruleCalls + 1] = {sk = sk, lead = tostring(lead), field = field, value = value, key = key}
    if not keeperOn then return false, "off" end
    if refuseRule then return false, refuseRule end
    local z = zrec(sk, lead)
    if field == "troughs" then z.troughs = z.troughs or {}; z.troughs[key] = value else z[field] = value end
    return true, "ok" end,
  Barrel = function(sk, lead) for _, g in ipairs(groupsBy[sk] or {}) do if tostring(g.lead) == tostring(lead) and g.barrel then
      return {}, "ok", {key = tk(g.barrel.x, g.barrel.y), x = g.barrel.x, y = g.barrel.y} end end
    return nil, "unset", {} end,
  ZoneDist = function(zk, zone, x, y) local dx = math.max(zone.x1 - x, 0, x - zone.x2); local dy = math.max(zone.y1 - y, 0, y - zone.y2)
    return math.sqrt(dx * dx + dy * dy) end,
  FeedInfo = function(it) if it.feedGroup then return {ft = it.ft, group = it.feedGroup} end if it.food then return {ft = it.ft, group = "other"} end return nil end,
  FeedAllowed = function(sk, lead, it, info) local ok = {feed = true, grass = true, sheaf = true}; return ok[info.group] == true end,
  TOOL_RANK = {rake = {["Base.Rake"] = 1, ["Base.LeafRake"] = 2}, shear = {["Base.SheepShears"] = 1}, knife = {["Base.KitchenKnife"] = 1}},
  MilkBucketType = function(ft) if ft == "Base.Bucket" then return ft end return nil end,
  IsCleanerType = function(ft) return ft == "Base.Mop" end,
}
local butcherLive = false
Lv.IsToolType = function(ft, kind) local l = Lv.TOOL_RANK[kind]; return l ~= nil and l[ft] ~= nil end
Lv.ButcherLive = function() return butcherLive end
local function zoneGroup(sk, lead, rect, o)
  o = o or {}
  local g = {lead = lead, keys = {lead}, zones = {rect}, name = o.name or ("Pen " .. lead), loaded = o.loaded ~= false,
    troughs = o.troughs, barrel = o.barrel}
  groupsBy[sk] = groupsBy[sk] or {}
  table.insert(groupsBy[sk], g)
  return g
end
local function trough(x, y, content) return {t = {content = content}, key = tk(x, y), x = x, y = y, z = 0} end
local function keeper(name, lv, o) o = o or {}
  local e = {brain = {fullname = name, npcUid = name, livestock = lv, recruited = true}, zombie = (o.away and nil or {name = name}), name = name, away = o.away == true}
  crew[#crew + 1] = e; return e end
-- farming: crops, seeds, fields with the vegSeed rule
local farmFields, farmRules = {}, {}
local Fm = {
  CropList = function() return {{key = "Carrots"}, {key = "Potatoes"}} end,
  SeedTypesOf = function(crop, veg) local t = {"Base." .. crop .. "Seed"}; if veg then t[2] = "Base." .. crop end; return t end,
  PacketTypesOf = function(crop) return {"Base." .. crop .. "BagSeed"} end,
  Fields = function(s) return farmFields[tk(s.x, s.y)] or {} end,
  Rule = function(sk, fid, key) local r = farmRules[sk .. "|" .. fid]; if r then return r[key] end return nil end,
  IsDigTool = function(it) return it.ft == "Base.Shovel" end,
  IsCutTool = function(it) return it.ft == "Base.Scissors" end,
  IsFellTool = function(it) return it.ft == "Base.Axe" end,
  CareKind = function(it) if it.ft == "Base.Fertilizer" then return "fert" end return nil end,
}
-- production: standing orders on the brain (prodPlan { name, target }), recipes per station
local RECIPES = {carpentry = {{name = "Planks", output = "Base.Plank"}, {name = "Nails", output = "Base.Nails"}}}
local Prod = {
  Plan = function(b) b.prodPlan = b.prodPlan or {}; return b.prodPlan end,
  GetStationType = function(b) return b.station end,
  RecipeByName = function(st, name) for _, r in ipairs(RECIPES[st] or {}) do if r.name == name then return r end end return nil end,
}
BanditsNPC = {
  Storage = St, Livestock = Lv, Farm = Fm, Production = Prod,
  SiteRules = {FishZone = function(s) if s and s.fishZone then return {kind = "fish"} end return nil end},
  Water = {IsCarrier = function(it) return it.ft == "Base.WaterBottle" or it.ft == "Base.Bucket" end},
  KeeperEnabled = function() return keeperOn end,
  Interact = {AssignLivestock = function(z, sk, zk, all)
    assignCalls[#assignCalls + 1] = {who = z.name, sk = sk, zk = tostring(zk), all = all}
    for _, e in ipairs(crew) do if e.zombie == z then
      local lv = e.brain.livestock; lv.z = lv.z or {}; lv.z[tostring(zk)] = true end end
    return true, "ok" end},
  BeaconRegistry = {Sites = function() return sitesByKey end, KeyFor = function(x, y, z) return tk(x, y, z) end,
    MySites = function() local out = {}; for _, s in pairs(sitesByKey) do out[#out + 1] = s end; return out end},
  Squad = {Collect = function(filter) local out = {}
    for _, e in ipairs(crew) do if not filter or filter(e.brain) then out[#out + 1] = e end end; return out end},
}

assert(load(SRC2, "EmpireSortAll_Config"))()
assert(load(SRC, "79_CrewHandsOff"))()
local M = EmpireCrewHandsOff
local C = EmpireSortConfig
local SK = "100,100,0"

local function reset()
  sitesByKey, boxes, rowsOrder, notLoaded = {}, {}, {}, {}
  intakeCalls, fishCalls, dungCalls, refuseIntake, refuseFish, refuseDung, claims, parked = {}, {}, {}, {}, {}, {}, {}, {}
  groupsBy, lvRules, ruleCalls, assignCalls, crew, refuseRule = {}, {}, {}, {}, {}, nil
  farmFields, farmRules = {}, {}
  runs, lines, halos, listCalls, md, mp, keeperOn, inBase, busyP = {}, {}, {}, 0, {}, false, true, true, false
  inval, butcherLive = 0, false
  M.cfg.ENABLED = true
  M.resetSession()
  C.crewClaimsChanged()
end
local function data() return md.EmpireCrewHandsOff or {} end
local function where(it) return it.cont end
local function rulesFor(field) local out = {}; for _, r in ipairs(ruleCalls) do if r.field == field then out[#out + 1] = r end end; return out end
local function haloN(pat) local k = 0; for _, h in ipairs(halos) do if h:find(pat, 1, true) then k = k + 1 end end return k end
local NOBOX = "No free box for the crew's collection crate within 45 tiles of the beacon. Place an empty crate there."

-- 0. load
expect("loads: module, toggle global, ready with NPC Crew, automatic and filing by default", type(M) == "table"
  and type(EmpireQoL_CrewHandsOffToggle) == "function" and M.ready() == true and M.isAuto() == true and M.filing() == true)
expect("registers OnGameStart and EveryTenMinutes only, nothing per frame", nh("OnGameStart") == 1 and nh("EveryTenMinutes") == 1
  and nh("OnTick") == 0 and nh("OnPlayerUpdate") == 0 and nh("OnRenderTick") == 0)

-- 1. ONE OWNER PER BOX: the crew's drop crates are the crew's alone while filing is on
reset()
local S = site(100, 100)
local intake = box(102, 100); local extra = box(103, 100); local yieldC = box(104, 100); local fishC = box(105, 100)
local dungC = box(106, 100); local crewBin = box(107, 100); local plainB = box(108, 100)
S.storage.intake = intake.key; S.storage.intakes = {[extra.key] = true}; S.storage.yieldCrate = yieldC.key
S.storage.fishCrate = fishC.key; S.storage.dungCrate = dungC.key; S.storage.manual[crewBin.key] = "food"
C.crewClaimsChanged()
expect("filing on: collection, extra intake, produce and fish crates are the crew's (role drop, skipped by the sorter)",
  C.crewRoleOf(intake) == "drop" and C.crewRoleOf(extra) == "drop" and C.crewRoleOf(yieldC) == "drop" and C.crewRoleOf(fishC) == "drop"
  and C.isExcludedContainer(intake) and C.isExcludedContainer(yieldC))
expect("the manure crate stays role dung; a labelled crew bin and a plain box stay normal storage",
  C.crewRoleOf(dungC) == "dung" and C.isExcludedContainer(crewBin) == false and C.isExcludedContainer(plainB) == false)
expect("one summary line counts the crew drops", said("left alone: 5 (order 0, supply 0, manure 1, never touch 0, crew drops 4)") ~= nil)
M.setAuto(false)
expect("auto off: the drop crates are plain storage again at once", M.filing() == false and C.crewRoleOf(intake) == nil
  and C.isExcludedContainer(yieldC) == false and C.crewRoleOf(dungC) == "dung")
M.setAuto(true)
M.cfg.ENABLED = false
C.crewClaimsChanged()
expect("CFG.ENABLED false: no filing, drop crates plain, a pass does nothing", M.filing() == false and C.crewRoleOf(intake) == nil
  and M.auto() == 0 and #intakeCalls == 0 and #runs == 0)
M.cfg.ENABLED = true
C.crewClaimsChanged()

-- 1c. a crate King set BY HAND on a fridge, a tagged, PRIMARY or affinity box keeps that box's Empire job: no drop or
-- dung role, it stays in Sort all and the base index, and 79 never files from it (its food isn't stranded)
reset()
S = site(100, 100)
local kFridge = box(102, 100, {kind = "fridge", title = "Fridge"})
local kTagged = box(103, 100, {tags = {Ammo = true}, title = "Ammo box"})
local kPrimary = box(104, 100, {primary = true})
local kWard = box(105, 100, {ctype = "wardrobe", kind = "affinity", title = "Wardrobe"})
local kDung = box(106, 100, {tags = {Farming = true}})
local gen0 = box(114, 100)
S.storage.intake = kFridge.key; S.storage.yieldCrate = kTagged.key; S.storage.fishCrate = kPrimary.key
S.storage.intakes = {[kWard.key] = true}; S.storage.dungCrate = kDung.key
C.crewClaimsChanged()
expect("isPlainBox: a fridge, a tagged, a PRIMARY and an affinity box are not plain; an untagged crate is",
  not M.isPlainBox(kFridge) and not M.isPlainBox(kTagged) and not M.isPlainBox(kPrimary) and not M.isPlainBox(kWard)
  and M.isPlainBox(gen0))
expect("King's crates on a fridge, tagged, PRIMARY or affinity box get no drop role: still in Sort all and the base index",
  C.crewRoleOf(kFridge) == nil and C.crewRoleOf(kTagged) == nil and C.crewRoleOf(kPrimary) == nil and C.crewRoleOf(kWard) == nil
  and C.isExcludedContainer(kFridge) == false and C.isExcludedContainer(kTagged) == false)
expect("King's manure crate on a tagged box keeps its tag too (no dung role)", C.crewRoleOf(kDung) == nil
  and M.isDropBox(kDung.key) == false and M.isDropBox(gen0.key) == true)
local kMilk = item("Base.Milk", {food = true}); put(kFridge, kMilk)
local kRope = item("Base.Rope"); put(kTagged, kRope)
local kBolt = item("Base.Wool"); put(kPrimary, kBolt)
M.auto()
expect("79 never files from them: the milk stays cold in King's fridge, the rest stays for Sort all", where(kMilk) == kFridge
  and where(kRope) == kTagged and where(kBolt) == kPrimary and #runs == 0)

-- 1d. FISH COLD CHAIN: no warm staging box. An unassigned fisher drops directly into an Empire freezer, while a fish
-- crate King chose himself remains his choice. Dedicated claims are never stolen; a generic crew-bin label may become
-- the fish target through NPC Crew's official newest-choice-wins setter.
reset()
S = site(100, 100)
intake = box(102, 100); S.storage.intake = intake.key
fishFreezer = box(106, 100, {kind = "freezer", title = "Freezer"})
M.auto()
expect("a base with no fishing zone or assigned fisher does not reserve a freezer", S.storage.fishCrate == nil and #fishCalls == 0)

reset()
S = site(100, 100)
S.fishZone = true
intake = box(102, 100); S.storage.intake = intake.key
fishFreezer = box(106, 100, {kind = "freezer", title = "Fish freezer"})
C.crewClaimsChanged()
M.auto()
st = M.status(P); b1 = st.bases[1]
expect("no fish crate: the nearest Empire freezer becomes the fisher's direct cold drop",
  S.storage.fishCrate == fishFreezer.key and fishCalls[1] == fishFreezer.key and data().fish[SK] == fishFreezer.key)
expect("the auto fish freezer remains normal Empire storage and status says auto",
  C.crewRoleOf(fishFreezer) == nil and C.isExcludedContainer(fishFreezer) == false and b1 and b1.fish
  and b1.fish.key == fishFreezer.key and b1.fish.by == "auto")
M.auto()
expect("a healthy fish freezer is stable: it is not reassigned every pass", #fishCalls == 1)

reset()
S = site(100, 100)
S.fishZone = true
intake = box(102, 100); S.storage.intake = intake.key
fishFreezer = box(106, 100, {kind = "freezer", title = "King's freezer"}); S.storage.fishCrate = fishFreezer.key
C.crewClaimsChanged()
M.auto()
st = M.status(P); b1 = st.bases[1]
expect("a fish crate set by hand is preserved and remembered as King's choice",
  #fishCalls == 0 and data().fishHand[SK] == true and b1 and b1.fish and b1.fish.by == "you")

reset()
S = site(100, 100)
S.fishZone = true
intake = box(102, 100); S.storage.intake = intake.key
claimedFreezer = box(104, 100, {kind = "freezer", title = "Ingredient freezer"})
binFreezer = box(108, 100, {kind = "freezer", title = "Food freezer"})
claims[claimedFreezer.key] = "supply"
claims[binFreezer.key] = "bin"; S.storage.manual[binFreezer.key] = "food"
C.crewClaimsChanged()
M.auto()
expect("fish auto never steals a dedicated job crate; a generic crew-bin freezer can become the cold drop",
  S.storage.fishCrate == binFreezer.key and fishCalls[1] == binFreezer.key and S.storage.manual[binFreezer.key] == nil)

spareFreezer = box(110, 100, {kind = "freezer", title = "Spare freezer"})
binFreezer.used = binFreezer.cap - 1
M.auto()
expect("an auto fish freezer that is full moves to the next freezer with room",
  S.storage.fishCrate == spareFreezer.key and fishCalls[#fishCalls] == spareFreezer.key)

-- 1b. the hauler and the sorter never move one item back and forth (many rounds of both, every item's path checked)
reset()
S = site(100, 100)
intake = box(102, 100); yieldC = box(104, 100); crewBin = box(107, 100)
local fridge = box(110, 100, {kind = "fridge", title = "Fridge"}); local gen = box(111, 100)
S.storage.intake = intake.key; S.storage.yieldCrate = yieldC.key; S.storage.manual[crewBin.key] = "food"
C.crewClaimsChanged()
local stuff = {}
for i = 1, 6 do stuff[#stuff + 1] = item("Base.Carrot", {food = true}) end
for i = 1, 3 do stuff[#stuff + 1] = item("Base.Wool") end
for i, it in ipairs(stuff) do put((i % 2 == 0) and intake or yieldC, it) end
local path = {}
for _, it in ipairs(stuff) do path[it] = {it.cont} end
local function note() for _, it in ipairs(stuff) do local p = path[it]; if p[#p] ~= it.cont then p[#p + 1] = it.cont end end end
-- NPC Crew's hauler (SORT): from a drop crate (intake / fish / yield) into a crew bin; never out of a bin (no TIDY)
local function hauler() for _, src in ipairs({intake, yieldC}) do local l = {}; for _, it in ipairs(src.t) do l[#l + 1] = it end
  for i = 1, math.min(2, #l) do put(crewBin, l[i]) end end end
-- the sorter's own tidy (crew bins are ordinary storage to it): every item in a box it may touch goes to its home by
-- the sorter's rules, the first box of the right kind that it may touch
local function sorterPass()
  for _, c in ipairs(rowsOrder) do if not C.isExcludedContainer(c) then local l = {}
    for _, it in ipairs(c.t) do l[#l + 1] = it end
    for _, it in ipairs(l) do local h = homeFor(it); if h and h ~= it.cont then put(h, it) end end end end end
for _ = 1, 4 do hauler(); note(); M.auto(); note(); sorterPass(); note() end
local cycled, intoDrop = false, false
for _, it in ipairs(stuff) do local seen = {}
  for i, c in ipairs(path[it]) do if seen[c] then cycled = true end; seen[c] = true
    if i > 1 and (c == intake or c == yieldC) then intoDrop = true end end end
expect("one owner per box: no item ever comes back to a box it left (hauler, filing and sorter, 4 rounds)", cycled == false)
expect("nothing is ever put INTO a drop crate", intoDrop == false and #intake.t == 0 and #yieldC.t == 0)
local filedAll = true
for _, it in ipairs(stuff) do if it.cont == intake or it.cont == yieldC then filedAll = false end end
expect("every item ends outside the drop crates", filedAll)

-- 2. filing: the base sorter's rules, what a crew job needs stays
reset()
S = site(100, 100)
yieldC = box(104, 100); intake = box(102, 100); dungC = box(106, 100)
fridge = box(110, 100, {kind = "fridge", title = "Fridge"}); local freezer = box(112, 100, {kind = "freezer", title = "Freezer", ctype = "freezer"})
gen = box(114, 100)
S.storage.yieldCrate = yieldC.key; S.storage.intake = intake.key; S.storage.dungCrate = dungC.key
C.crewClaimsChanged()
local carrot = item("Base.Carrot", {food = true, name = "Carrot"}); local carrot2 = item("Base.Carrot", {food = true, name = "Carrot"})
local meat = item("Base.Steak", {food = true, raw = true, name = "Steak"}); local wool = item("Base.Wool", {name = "Wool"})
local seed = item("Base.CarrotsSeed"); local packet = item("Base.PotatoesBagSeed"); local fav = item("Base.Hammer", {fav = true})
local rot = item("Base.Carrot", {food = true, rot = true})
local manure = item("Base.Dung_Cow"); put(dungC, manure)
for _, it in ipairs({carrot, carrot2, meat, wool, seed, packet, fav, rot}) do put(yieldC, it) end
local hay = item("Base.Hay", {food = true, feedGroup = "feed", name = "Hay"}); put(intake, hay)
local nails = item("Base.Nails", {name = "Nails"}); put(intake, nails)
M.auto()
expect("fresh food to the fridge, raw meat to the freezer, the rest to a general box",
  where(carrot) == fridge and where(carrot2) == fridge and where(meat) == freezer and where(wool) == gen and where(nails) == gen)
expect("seeds and seed packets stay in the produce crate (the farmer's seed count reads them there)",
  where(seed) == yieldC and where(packet) == yieldC)
expect("favourites and rotten food stay", where(fav) == yieldC and where(rot) == yieldC)
expect("no animal zone: hay in the collection crate is filed like the rest", where(hay) ~= intake)
expect("the manure crate is never a source; its manure stays", where(manure) == dungC)
local r1 = runs[1]
local srcOk = r1 and r1.carriedOnly == true and r1.noCarried == true and r1.quiet == true
local hasDung = false
for _, c in ipairs(r1 and r1.sources or {}) do if c == dungC then hasDung = true end end
expect("one deposit-only sorter run, the drop crates as sources, never the player's own pack", #runs == 1 and srcOk and not hasDung
  and #r1.sources == 2)
expect("the run keeps the base index (keepCache); 79 invalidates it once because something moved", r1.keepCache == true and inval == 1)
expect("one console line names what went where", said("[EmpireCrewHandsOff] beacon 100,100,0: filed 6 items from the crew's crates: 1 Hay (collection crate -> Fridge at 110,100)") ~= nil
  and said("2 Carrot (produce crate -> Fridge at 110,100)") ~= nil
  and said("1 Steak (produce crate -> Freezer at 112,100)") ~= nil and said("1 Nails (collection crate -> Crate at 114,100)") ~= nil)
local st = M.status(P)
local b1 = st.bases[1]
local fc = nil
for _, e in ipairs(b1 and b1.filed or {}) do if e.name == "Carrot" then fc = e end end
expect("status: the last items filed and where they went, newest first", st.on == true and b1 and #b1.filed == 5
  and b1.filed[1].name == "Wool" and b1.filed[5].name == "Hay" and fc and fc.n == 2 and fc.to == "Fridge at 110,100"
  and fc.from == "produce crate")
M.auto()
expect("next pass: nothing left to file, no sorter run", #runs == 1)

-- 2b. animal feed stays in the collection crate of a base with an animal zone; it is filed from the produce crate
reset()
S = site(100, 100)
intake = box(102, 100); yieldC = box(104, 100); gen = box(114, 100)
fridge = box(110, 100, {kind = "fridge", title = "Fridge"})
S.storage.intake = intake.key; S.storage.yieldCrate = yieldC.key
zoneGroup(SK, "7", {x1 = 120, y1 = 120, x2 = 125, y2 = 125})
keeper("Kim", {s = SK, all = true})
S.storage.dungCrate = box(130, 130, {kind = "compost"}).key
C.crewClaimsChanged()
hay = item("Base.Hay", {food = true, feedGroup = "feed"}); put(intake, hay)
local hay2 = item("Base.Hay", {food = true, feedGroup = "feed"}); put(yieldC, hay2)
local apple = item("Base.Apple", {food = true}); put(intake, apple)
M.auto()
expect("animal feed stays in the collection crate (the keeper's feed source); food is filed", where(hay) == intake and where(apple) == fridge)
expect("feed in the produce crate (not a feed source) is filed", where(hay2) ~= yieldC)

-- 2c. a collection crate on a fridge is not filed from; vegetables a field sows from stay up to KEEP_VEG_SEED
reset()
S = site(100, 100)
local coldIn = box(102, 100, {kind = "fridge", title = "Fridge"}); yieldC = box(104, 100); gen = box(114, 100)
fridge = box(110, 100, {kind = "fridge", title = "Fridge"})
S.storage.intake = coldIn.key; S.storage.yieldCrate = yieldC.key
C.crewClaimsChanged()
local milk = item("Base.Milk", {food = true}); put(coldIn, milk)
local rope = item("Base.Rope"); put(coldIn, rope)
farmFields[SK] = {{fid = "F1"}}; farmRules[SK .. "|F1"] = {vegSeed = true, crop = "Potatoes"}
local pots = {}
for i = 1, M.cfg.KEEP_VEG_SEED + 3 do pots[i] = item("Base.Potatoes", {food = true}); put(yieldC, pots[i]) end
local carrotV = item("Base.Carrots", {food = true}); put(yieldC, carrotV)
M.auto()
local keptP = 0
for _, it in ipairs(pots) do if it.cont == yieldC then keptP = keptP + 1 end end
expect("a collection crate King set on a fridge is not a drop crate: milk and rope stay for Sort all", where(milk) == coldIn
  and where(rope) == coldIn and C.crewRoleOf(coldIn) == nil)
expect("a field sowing from vegetables keeps KEEP_VEG_SEED of them; the rest and other vegetables are filed",
  keptP == M.cfg.KEEP_VEG_SEED and where(carrotV) ~= yieldC and where(carrotV).kind == "fridge")

-- 2c2. what a crew standing order with a target makes stays where NPC Crew counts it
reset()
S = site(100, 100)
intake = box(102, 100); gen = box(114, 100)
S.storage.intake = intake.key
C.crewClaimsChanged()
local sam = keeper("Sam", nil); sam.brain.station = "carpentry"; sam.brain.prodPlan = {{name = "Planks", target = 40}}
local plank = item("Base.Plank"); put(intake, plank)
nails = item("Base.Nails"); put(intake, nails)
M.auto()
expect("a standing order's output stays in the drop crate (NPC Crew counts its stock only there); the rest is filed",
  where(plank) == intake and where(nails) == gen)
sam.brain.prodPlan = {}
M.auto()
expect("order removed: filed on the next pass", where(plank) == gen)
sam.brain.prodPlan = {{name = "Planks", target = 2}}
local planks = {}
for i = 1, 5 do planks[i] = item("Base.Plank"); put(intake, planks[i]) end
M.auto()
local keptPl = 0
for _, it in ipairs(planks) do if it.cont == intake then keptPl = keptPl + 1 end end
expect("an order's output stays only up to its target (2 of 5); the excess is filed", keptPl == 2 and #gen.t >= 4)

-- 2d. filing only in the base and when not busy; never with filing off
reset()
S = site(100, 100)
yieldC = box(104, 100); fridge = box(110, 100, {kind = "fridge", title = "Fridge"})
S.storage.yieldCrate = yieldC.key
C.crewClaimsChanged()
carrot = item("Base.Carrot", {food = true}); put(yieldC, carrot)
inBase = false
M.auto()
expect("outside the Empire base: nothing is filed (the sorter files into the base you stand in)", #runs == 0 and where(carrot) == yieldC)
inBase = true; busyP = true
M.auto()
expect("busy (zombies around, a timed action, in a vehicle): nothing is filed", #runs == 0)
busyP = false
M.setAuto(false)
M.auto()
expect("auto off: nothing is filed", #runs == 0 and where(carrot) == yieldC)
M.setAuto(true)
expect("auto back on: the pass files at once", #runs == 1 and where(carrot) == fridge)
notLoaded[yieldC.key] = true
put(yieldC, item("Base.Carrot", {food = true}))
M.auto()
expect("a drop crate that isn't loaded is left alone", #runs == 1)
notLoaded = {}
local far = site(300, 300)
local farY = box(301, 300); far.storage.yieldCrate = farY.key
C.crewClaimsChanged()
local farItem = item("Base.Carrot", {food = true}); put(farY, farItem)
M.auto()
expect("a crew base outside the base you stand in is not filed", where(farItem) == farY)

-- 2e. the crew's tools and vessels stay in the collection crate (NPC Crew looks for them only in crew bins and there)
reset()
S = site(100, 100)
intake = box(102, 100); yieldC = box(104, 100); fishC = box(105, 100); gen = box(114, 100, {cap = 500})
S.storage.intake = intake.key; S.storage.yieldCrate = yieldC.key; S.storage.fishCrate = fishC.key
C.crewClaimsChanged()
local function inBox(c, ft) local k = 0; for _, it in ipairs(c.t) do if it.ft == ft then k = k + 1 end end return k end
for i = 1, 5 do put(intake, item("Base.Rake")) end
put(intake, item("Base.LeafRake")); put(intake, item("Base.SheepShears")); put(intake, item("Base.Mop"))
for i = 1, 8 do put(intake, item("Base.Bucket")) end
put(intake, item("Base.WaterBottle")); put(intake, item("Base.Shovel")); put(intake, item("Base.Scissors"))
put(intake, item("Base.Axe")); put(intake, item("Base.KitchenKnife"))
for i = 1, 8 do put(intake, item("Base.Fertilizer")) end
for i = 1, 4 do put(yieldC, item("Base.Fertilizer")) end
put(yieldC, item("Base.Rake"))
put(fishC, item("Base.Fertilizer"))
M.auto()
expect("rakes stay up to KEEP_TOOLS per kind (rake and leaf rake are one kind); the rest is filed",
  inBox(intake, "Base.Rake") + inBox(intake, "Base.LeafRake") == M.cfg.KEEP_TOOLS
  and inBox(gen, "Base.Rake") + inBox(gen, "Base.LeafRake") == 3 + 1)
expect("shears, a cleaning tool, a dig, cut and felling tool stay", inBox(intake, "Base.SheepShears") == 1 and inBox(intake, "Base.Mop") == 1
  and inBox(intake, "Base.Shovel") == 1 and inBox(intake, "Base.Scissors") == 1 and inBox(intake, "Base.Axe") == 1)
expect("buckets and water carriers stay up to KEEP_CARRIERS each kind", inBox(intake, "Base.Bucket") == M.cfg.KEEP_CARRIERS
  and inBox(intake, "Base.WaterBottle") == 1)
expect("a butchering knife is filed while butchering isn't live", inBox(intake, "Base.KitchenKnife") == 0)
expect("plant care stays up to KEEP_CARE per base across the collection and produce crate; the fish crate's is filed",
  inBox(intake, "Base.Fertilizer") == 8 and inBox(yieldC, "Base.Fertilizer") == M.cfg.KEEP_CARE - 8 and inBox(fishC, "Base.Fertilizer") == 0)
expect("a tool in the produce crate (not where the crew look) is filed", inBox(yieldC, "Base.Rake") == 0)
butcherLive = true
put(intake, item("Base.KitchenKnife"))
M.auto()
expect("butchering live: a knife stays", inBox(intake, "Base.KitchenKnife") == 1)

-- 2f. one sorter run per pass for the Empire base, whatever number of crew bases share it; a run that moves nothing
-- backs off up to MAX_BACKOFF passes and leaves the base index alone
reset()
S = site(100, 100)
S2 = site(130, 100)
intake = box(102, 100); local intake2 = box(132, 100); gen = box(114, 100)
S.storage.intake = intake.key; S2.storage.intake = intake2.key
C.crewClaimsChanged()
put(intake, item("Base.Wool")); put(intake2, item("Base.Wool"))
M.auto()
expect("two crew bases in one Empire base: one sorter run with both crates as sources", #runs == 1 and #runs[1].sources == 2
  and #gen.t == 2 and said("beacon 100,100,0: filed 1 item") ~= nil and said("beacon 130,100,0: filed 1 item") ~= nil)
local stuck = item("Base.Stone", {home = "nowhere"}); put(intake, stuck)
inval = 0
local ran = {}
for pass = 1, 30 do local r0 = #runs; M.auto(); if #runs > r0 then ran[#ran + 1] = pass end end
expect("nothing can move: runs on passes 1, 3, 7, 15, 27 (waits 2, 4, 8, then 12 passes: 2 game hours)",
  table.concat(ran, ",") == "1,3,7,15,27")
expect("a run that moved nothing never touches the base index", inval == 0 and runs[#runs].keepCache == true)
expect("one line for it, not one per run", saidN("1 item(s) in the crew's crates have no Empire home with room yet") == 1)
local function stBase(st, key) for _, b in ipairs(st.bases) do if b.key == key then return b end end return nil end
local stA = M.status(P)
expect("status: the base whose crate has nothing that can move says how many (stuck); the other base says nothing",
  stBase(stA, "100,100,0") and stBase(stA, "100,100,0").stuck == 1 and stBase(stA, "130,100,0") and stBase(stA, "130,100,0").stuck == nil)
put(intake2, item("Base.Wool"))
local r0 = #runs
M.auto()
expect("something new in a crate: the next pass runs at once, the base index is invalidated once", #runs == r0 + 1 and inval == 1
  and #gen.t == 3)
r0 = #runs
M.auto()
expect("... and the wait starts over", #runs == r0 + 1)
stA = M.status(P)
expect("status: stuck stays on the base still stuck, clears on the one that moved", stBase(stA, "100,100,0").stuck == 1
  and stBase(stA, "130,100,0").stuck == nil)
put(gen, stuck); put(intake, item("Base.Wool"))
M.auto()
expect("status: once something from that crate moves, stuck clears", stBase(M.status(P), "100,100,0").stuck == nil)

-- 3. the collection crate: the nearest EMPTY PLAIN box with room, never a fridge, compost bin, tagged, PRIMARY, affinity,
-- busy, kept-out box or one with things in it
reset()
S = site(100, 100)
box(101, 100, {kind = "fridge"}); box(101, 101, {kind = "compost"})
local labelled = box(102, 100); S.storage.manual[labelled.key] = "tools"
local keptOut = box(102, 101); S.storage.manual[keptOut.key] = false
local order = box(102, 102); S.storage.orders = {[order.key] = true}
local supply = box(103, 103); claims[supply.key] = "supply"
local parkedB = box(103, 101); parked[parkedB.key] = true
local fullB = box(103, 102, {used = 48})
local tagged = box(104, 104, {tags = {Tools = true}})
local nonEmpty = box(105, 100, {items = {item("Base.Nails")}})
local primaryB = box(106, 100, {primary = true})
local wardB = box(106, 101, {ctype = "wardrobe", kind = "affinity"})
local plainEmpty = box(109, 100)
box(160, 100)   -- beyond 45 tiles
M.auto()
expect("collection crate: the nearest empty plain box with room", S.storage.intake == plainEmpty.key and intakeCalls[1] == plainEmpty.key
  and #intakeCalls == 1)
expect("remembered as ours, one line", data().intake[SK] == plainEmpty.key
  and said("beacon 100,100,0: collection crate set to Crate at 109,100 (empty plain box, 9 tiles from the beacon)") ~= nil)
expect("labelled crew bins keep their label (never taken)", S.storage.manual[labelled.key] == "tools" and S.storage.manual[keptOut.key] == false)
M.auto()
expect("next pass: crate fine, no new write", #intakeCalls == 1)
plainEmpty.used = 49
box(110, 100)   -- another empty plain box
M.resetSession()
M.auto()
expect("our crate full of what the crew keep there: it stays, never moved to the next box, one line",
  S.storage.intake == plainEmpty.key and #intakeCalls == 1 and said("collection crate is full; it stays where it is") ~= nil)
boxes[plainEmpty.key] = nil
M.resetSession()
M.auto()
expect("our crate gone: moved on to an empty plain box", S.storage.intake == bk(110, 100) and said("collection crate was gone, moved to Crate at 110,100") ~= nil)
boxes[bk(110, 100)] = nil
M.resetSession()
M.auto()
expect("gone again with no empty plain box left: nothing set, never the tagged, PRIMARY, affinity or non-empty box",
  S.storage.intake == bk(110, 100) and #intakeCalls == 2 and data().intake[SK] == bk(110, 100))
expect("... one halo and console line asks for an empty crate", haloN(NOBOX) == 1
  and said("beacon 100,100,0: The collection crate is gone. " .. NOBOX) ~= nil)

-- 3b. refusals, hand choices
reset()
S = site(100, 100)
local a1 = box(101, 100); local a2 = box(104, 100)
refuseIntake[a1.key] = "supply"
M.auto()
expect("NPC Crew refuses a box: the next one is tried", S.storage.intake == a2.key and intakeCalls[1] == a1.key and intakeCalls[2] == a2.key)
reset()
S = site(100, 100)
a1 = box(101, 100)
S.storage.intake = "99:99:0:1"
M.auto()
expect("a collection crate King set is his: never replaced, one line", S.storage.intake == "99:99:0:1" and #intakeCalls == 0
  and data().intakeHand[SK] == true and said("collection crate set by hand") ~= nil)
reset()
S = site(100, 100)
a1 = box(101, 100); a2 = box(104, 100)
M.auto()
S.storage.intake = a2.key
M.auto()
expect("King moves our crate: it is his now", data().intakeHand[SK] == true and said("collection crate changed by hand") ~= nil)
boxes[a2.key] = nil
M.auto()
expect("... and stays his even when his box is gone", #intakeCalls == 1)
reset()
S = site(100, 100)
a1 = box(101, 100); a2 = box(104, 100)
M.auto()
S.storage.intake = nil
M.auto()
expect("King clears our crate (the box still there): no new one", S.storage.intake == nil and #intakeCalls == 1
  and said("collection crate cleared by hand") ~= nil)
M.resetSession()
M.auto(); M.auto()
expect("... and none on later passes either (his choice is remembered)", S.storage.intake == nil and #intakeCalls == 1)
reset()
S = site(100, 100)
box(101, 100, {kind = "fridge"}); box(101, 101, {ctype = "freezer", kind = "general"}); box(102, 100, {kind = "compost"})
box(110, 100, {tags = {Ammo = true}, title = "Ammo box"}); box(111, 100, {primary = true})
box(112, 100, {ctype = "wardrobe", kind = "affinity"}); box(113, 100, {items = {item("Base.Nails")}})
M.auto()
expect("only boxes the player uses (fridge, freezer, compost, tagged, PRIMARY, wardrobe, one with things in it): no crate",
  S.storage.intake == nil and #intakeCalls == 0)
expect("... the halo and the console line say it once", haloN(NOBOX) == 1 and said("beacon 100,100,0: " .. NOBOX) ~= nil)
for _ = 1, 2 * M.cfg.IDLE_PASSES + 2 do M.auto() end
expect("... and never again while nothing changes", haloN(NOBOX) == 1 and saidN(NOBOX) == 1 and #intakeCalls == 0)
reset()
S = site(100, 100)
box(160, 160)
M.auto()
expect("no box with room within 45 tiles: no crate, one line, waits an hour", S.storage.intake == nil and said(NOBOX) ~= nil)
local lc = listCalls
M.auto()
expect("waiting: no storage scan on the next pass", listCalls == lc)

-- 4. the manure crate: the empty plain box nearest the pens (never a compost bin: it keeps its compost job), only for a
-- base with an animal zone of its own
reset()
S = site(100, 100)
S.storage.intake = box(99, 99).key
local nearPen = box(119, 119); local comp = box(140, 90, {kind = "compost", title = "Composter"})
M.auto()
expect("no animal zone: no manure crate", S.storage.dungCrate == nil and #dungCalls == 0)
zoneGroup(SK, "7", {x1 = 120, y1 = 120, x2 = 125, y2 = 125})
M.auto()
expect("animal zone: the empty plain box nearest the pen, never the compost bin", S.storage.dungCrate == nearPen.key
  and data().dung[SK] == nearPen.key and said("manure crate set to Crate at 119,119 (empty plain box") ~= nil and #comp.t == 0)
reset()
S = site(100, 100)
S.storage.intake = box(99, 99).key
local farBox = box(101, 100); nearPen = box(119, 119)
box(121, 121, {kind = "fridge"})
zoneGroup(SK, "7", {x1 = 120, y1 = 120, x2 = 125, y2 = 125})
M.auto()
expect("the plain box nearest the pen, never a fridge even nearer", S.storage.dungCrate == nearPen.key
  and said("manure crate set to Crate at 119,119 (empty plain box") ~= nil)
reset()
S = site(100, 100)
S.storage.intake = box(99, 99).key
box(121, 121, {kind = "compost"}); box(119, 119, {tags = {Farming = true}})
zoneGroup(SK, "7", {x1 = 120, y1 = 120, x2 = 125, y2 = 125})
M.auto()
expect("no empty plain box: no manure crate, one halo", S.storage.dungCrate == nil and #dungCalls == 0
  and haloN("No free box for the crew's manure crate within 45 tiles of the beacon. Place an empty crate there.") == 1)
reset()
S = site(100, 100)
S.storage.intake = box(99, 99).key
box(119, 119)
S.storage.dungCrate = "98:98:0:1"
zoneGroup(SK, "7", {x1 = 120, y1 = 120, x2 = 125, y2 = 125})
M.auto()
expect("King's manure crate is his: never replaced", S.storage.dungCrate == "98:98:0:1" and #dungCalls == 0 and data().dungHand[SK] == true)
expect("the manure crate is never a drop crate", #M.dropCrates({storage = {intake = "1:1:0:1", dungCrate = "1:1:0:1"}}) == 0)

-- 5. animals: keepers
reset()
S = site(100, 100)
S.storage.intake = box(99, 99).key; S.storage.dungCrate = box(98, 98).key
local g7 = zoneGroup(SK, "7", {x1 = 120, y1 = 120, x2 = 125, y2 = 125}, {name = "Cow pen"})
local g9 = zoneGroup(SK, "9", {x1 = 130, y1 = 120, x2 = 135, y2 = 125}, {name = "Sheep pen"})
local kim = keeper("Kim", {s = SK, z = {["7"] = true}})
local lee = keeper("Lee", {s = SK, z = {["7"] = true}})
keeper("Max", {s = "300,300,0", z = {["1"] = true}})
M.auto()
expect("a zone with no keeper goes to this base's keepers (Interact.AssignLivestock, no \"all\")", #assignCalls == 2
  and assignCalls[1].zk == "9" and assignCalls[1].sk == SK and assignCalls[1].all == nil and assignCalls[2].zk == "9")
expect("a keeper of another base is not used; the zone that has a keeper is left alone", assignCalls[1].who ~= "Max"
  and assignCalls[2].who ~= "Max")
expect("remembered as ours with the keepers' uids, one line", type(data().keeper[SK]["9"]) == "table"
  and data().keeper[SK]["9"].Kim == true and data().keeper[SK]["9"].Lee == true and said("zone Sheep pen: now tended by Kim, Lee") ~= nil)
M.auto()
expect("next pass: tended, no new assignment", #assignCalls == 2)
kim.brain.livestock.z["9"] = nil; lee.brain.livestock.z["9"] = nil
M.auto()
expect("King takes our zone off its keepers: it is his now, never re-added", #assignCalls == 2 and data().keeperHand[SK]["9"] == true
  and said("taken off its keeper by hand") ~= nil)
M.resetSession()
M.auto(); M.auto()
expect("... and no keeper is added on later passes", #assignCalls == 2)
reset()
S = site(100, 100)
S.storage.intake = box(99, 99).key; S.storage.dungCrate = box(98, 98).key
zoneGroup(SK, "7", {x1 = 120, y1 = 120, x2 = 125, y2 = 125})
keeper("Kim", {s = SK, all = true, x = {["7"] = true}})
M.auto()
expect("a zone left out of a keeper's \"all zones\" by hand stays out", #assignCalls == 0 and data().keeperHand[SK]["7"] == true)
reset()
S = site(100, 100)
S.storage.intake = box(99, 99).key; S.storage.dungCrate = box(98, 98).key
zoneGroup(SK, "7", {x1 = 120, y1 = 120, x2 = 125, y2 = 125})
M.auto()
expect("no keeper at the base: nothing assigned, one line", #assignCalls == 0 and said("no animal keeper at this base yet") ~= nil)
keeper("Kim", {s = SK, z = {["3"] = true}}, {away = true})
M.resetSession()
M.auto()
expect("the base's keeper is away: waits", #assignCalls == 0 and said("keepers are away") ~= nil)

-- 5b. a keeper who dies, leaves or goes to another base is replaced by the next; only a living keeper of this base who
-- had the zone taken off makes it King's
reset()
S = site(100, 100)
S.storage.intake = box(99, 99).key; S.storage.dungCrate = box(98, 98).key
zoneGroup(SK, "7", {x1 = 120, y1 = 120, x2 = 125, y2 = 125}, {name = "Cow pen"})
local kimK = keeper("Kim", {s = SK, z = {["3"] = true}})
M.auto()
expect("the zone goes to Kim", #assignCalls == 1 and assignCalls[1].who == "Kim" and data().keeper[SK]["7"].Kim == true)
table.remove(crew, 1)   -- Kim dies
local leeK = keeper("Lee", {s = SK, z = {["3"] = true}})
M.auto()
expect("Kim died: not taken by hand, the next keeper (Lee) takes the zone", #assignCalls == 2 and assignCalls[2].who == "Lee"
  and data().keeperHand[SK] ~= nil and data().keeperHand[SK]["7"] == nil and data().keeper[SK]["7"].Lee == true
  and said("its keeper died, left or stopped keeping animals here; the next keeper takes it") ~= nil)
leeK.brain.livestock = {s = "300,300,0", z = {["1"] = true}}   -- Lee now keeps animals at another base
local maxK = keeper("Max", {s = SK, z = {["3"] = true}})
M.auto()
expect("Lee went to another base: Max takes the zone", #assignCalls == 3 and assignCalls[3].who == "Max"
  and data().keeper[SK]["7"].Max == true and data().keeperHand[SK]["7"] == nil)
local annK = keeper("Ann", {s = SK, z = {["7"] = true, ["3"] = true}})   -- King adds Ann to the pen by hand
M.auto()
expect("a keeper King adds by hand is remembered too", data().keeper[SK]["7"].Max == true and data().keeper[SK]["7"].Ann == true
  and #assignCalls == 3)
table.remove(crew, 2)   -- Max dies (crew: Lee, Ann)
annK.brain.livestock.z["7"] = nil   -- King takes the pen off Ann, who still keeps zone 3
M.auto()
expect("Max died but Ann, alive and still a keeper here, had the pen taken off by hand: King's, nobody added",
  #assignCalls == 3 and data().keeperHand[SK]["7"] == true and said("taken off its keeper by hand") ~= nil)
reset()
S = site(100, 100)
S.storage.intake = box(99, 99).key; S.storage.dungCrate = box(98, 98).key
zoneGroup(SK, "7", {x1 = 120, y1 = 120, x2 = 125, y2 = 125})
kimK = keeper("Kim", {s = SK, z = {["3"] = true}})
M.auto()
kimK.brain.livestock = false   -- Kim no longer keeps animals
M.auto()
expect("the only keeper stops keeping animals: not King's, waits for the next keeper", data().keeperHand[SK]["7"] == nil
  and data().keeper[SK]["7"] == nil and said("no animal keeper at this base yet") ~= nil)
keeper("Lee", {s = SK, z = {["3"] = true}})
M.auto()
expect("... and the next keeper gets it", assignCalls[#assignCalls].who == "Lee" and #assignCalls == 2)

-- 5c. a pen another of King's crew bases counts too (NPC Crew gives a zone to every beacon within 75 tiles) is left to him
reset()
S = site(100, 100)
local S2 = site(160, 100)
local SK2 = "160,100,0"
S.storage.intake = box(99, 99).key; S2.storage.intake = box(161, 100).key
box(119, 119); box(131, 119); box(141, 121)
local shTr = trough(141, 121, "water")
local gShared = zoneGroup(SK, "7", {x1 = 140, y1 = 120, x2 = 145, y2 = 125}, {name = "Shared pen", troughs = {shTr}})
groupsBy[SK2] = {gShared}
zoneGroup(SK, "9", {x1 = 120, y1 = 120, x2 = 125, y2 = 125}, {name = "Own pen", troughs = {trough(121, 121, "water")}})
keeper("Kim", {s = SK, z = {["3"] = true}}); keeper("Pat", {s = SK2, z = {["3"] = true}})
M.auto()
local touched7 = false
for _, c in ipairs(assignCalls) do if c.zk == "7" then touched7 = true end end
for _, r in ipairs(ruleCalls) do if r.lead == "7" then touched7 = true end end
expect("the shared pen gets no keeper, trough role or raking from either base", touched7 == false
  and Lv.TroughRole(SK, "7", shTr.key) == nil and Lv.Rule(SK, "7", "manure") == false)
expect("the pen this base alone owns is set up", Lv.Rule(SK, "9", "manure") == true and #assignCalls == 1 and assignCalls[1].zk == "9")
expect("one line says the shared pen is left to King", said("zone Shared pen: also counts for another of your crew bases") ~= nil)
expect("a manure crate only for the base that owns a pen: none for the base with only the shared pen", S.storage.dungCrate ~= nil
  and S2.storage.dungCrate == nil and #dungCalls == 1)
local stz = {}
for _, b in ipairs(M.status(P).bases) do for _, z in ipairs(b.zones) do stz[b.key .. "|" .. tostring(z.lead)] = z.shared end end
expect("status marks the shared pen", stz[SK .. "|7"] == true and stz[SK2 .. "|7"] == true and stz[SK .. "|9"] == false)

-- 6. animals: trough roles
reset()
S = site(100, 100)
S.storage.intake = box(99, 99).key; S.storage.dungCrate = box(98, 98).key
local tw = trough(121, 121, "water"); local tf = trough(122, 121, "feed")
local te1 = trough(124, 124, "empty"); local te2 = trough(120, 120, "empty"); local tq = trough(123, 123, "?")
local tk1 = trough(125, 125, "empty")
g7 = zoneGroup(SK, "7", {x1 = 120, y1 = 120, x2 = 125, y2 = 125}, {troughs = {tw, tf, te1, te2, tq, tk1}, barrel = {x = 119, y = 119}})
keeper("Kim", {s = SK, all = true})
zrec(SK, "7").troughs = {[tk1.key] = "f"}   -- King's
M.auto()
local function role(t) return Lv.TroughRole(SK, "7", t.key) end
expect("a trough holding water is a water trough, one holding feed a feed trough", role(tw) == "w" and role(tf) == "f")
expect("empty troughs even out water and feed (1 water + King's feed + 1 feed: both empty ones water)", role(te2) == "w" and role(te1) == "w")
expect("an unreadable trough is left for later; King's trough is untouched", role(tq) == nil and role(tk1) == "f")
local tw2 = false
for _, r in ipairs(rulesFor("troughs")) do if r.key == tw.key and r.value == "f" then tw2 = true end end
expect("never a feed role on a trough holding water", tw2 == false)
expect("written through Livestock.SetRule(sk, lead, \"troughs\", role, key), one line each", #rulesFor("troughs") == 4
  and said("trough at 121,121,0 is now a water trough (holds water)") ~= nil)
zrec(SK, "7").troughs[te1.key] = "f"
M.auto()
expect("King changes a trough we set: it is his now, never reset", role(te1) == "f" and data().troughHand[SK][te1.key] == true
  and #rulesFor("troughs") == 4)
reset()
S = site(100, 100)
S.storage.intake = box(99, 99).key; S.storage.dungCrate = box(98, 98).key
te1 = trough(124, 124, "empty"); te2 = trough(121, 121, "empty"); local te3 = trough(125, 120, "empty")
zoneGroup(SK, "7", {x1 = 120, y1 = 120, x2 = 125, y2 = 125}, {troughs = {te1, te2, te3}, barrel = {x = 119, y = 119}})
M.auto()
expect("all troughs empty: the one nearest the water barrel is water, the next feed",
  role(te2) == "w" and role(te3) == "f" and role(te1) == "w" and said("is now a water trough (nearest the water barrel)") ~= nil)
reset()
S = site(100, 100)
S.storage.intake = box(99, 99).key; S.storage.dungCrate = box(98, 98).key
te1 = trough(124, 124, "empty"); te2 = trough(120, 120, "empty")
zoneGroup(SK, "7", {x1 = 120, y1 = 120, x2 = 125, y2 = 125}, {troughs = {te1, te2}})
M.auto()
expect("two empty troughs, no barrel: at least one water and one feed", ((role(te1) == "w" and role(te2) == "f") or (role(te1) == "f" and role(te2) == "w")))
reset()
S = site(100, 100)
S.storage.intake = box(99, 99).key; S.storage.dungCrate = box(98, 98).key
wet = {}
for i = 1, 6 do wet[i] = trough(120 + i, 120, "water") end
zoneGroup(SK, "7", {x1 = 120, y1 = 120, x2 = 130, y2 = 130}, {troughs = wet})
M.auto()
nw, nf = 0, 0
for _, t in ipairs(wet) do local r = role(t); if r == "w" then nw = nw + 1 elseif r == "f" then nf = nf + 1 end end
expect("six pre-filled water troughs are balanced into three water and three feed roles", nw == 3 and nf == 3
  and said("balances the pen: it had no room for feed") ~= nil)
balancedWrites = #rulesFor("troughs")
M.auto()
expect("the repaired trough balance is stable on later passes", #rulesFor("troughs") == balancedWrites)
reset()
S = site(100, 100)
S.storage.intake = box(99, 99).key; S.storage.dungCrate = box(98, 98).key
te1 = trough(124, 124, "empty")
zoneGroup(SK, "7", {x1 = 120, y1 = 120, x2 = 125, y2 = 125}, {troughs = {te1}, loaded = false})
M.auto()
expect("a zone not fully loaded: troughs left for later", #rulesFor("troughs") == 0)

-- 7. animals: manure raking on, slaughter never touched
reset()
S = site(100, 100)
S.storage.intake = box(99, 99).key; S.storage.dungCrate = box(98, 98).key
zoneGroup(SK, "7", {x1 = 120, y1 = 120, x2 = 125, y2 = 125}, {name = "Cow pen"})
zoneGroup(SK, "8", {x1 = 110, y1 = 120, x2 = 115, y2 = 125})
zoneGroup(SK, "9", {x1 = 130, y1 = 120, x2 = 135, y2 = 125})
zrec(SK, "8").manure = false   -- King switched it off for this zone
M.auto()
expect("manure raking on where nobody set it (Livestock.SetRule \"manure\" true)", Lv.Rule(SK, "7", "manure") == true
  and Lv.Rule(SK, "9", "manure") == true and data().manure[SK]["7"] == true and said("zone Cow pen: manure raking on") ~= nil)
expect("a zone where King set raking stays as he set it", Lv.Rule(SK, "8", "manure") == false and data().manureHand[SK]["8"] == true)
expect("slaughter is never written", #rulesFor("kill") == 0 and Lv.Rule(SK, "7", "kill") == false)
zrec(SK, "7").manure = false
M.auto()
expect("King switches our raking off: it is his now, never switched back on", Lv.Rule(SK, "7", "manure") == false
  and data().manureHand[SK]["7"] == true and said("manure raking switched off by hand") ~= nil)
reset()
S = site(100, 100)
S.storage.intake = box(99, 99).key; S.storage.dungCrate = box(98, 98).key
zoneGroup(SK, "7", {x1 = 120, y1 = 120, x2 = 125, y2 = 125})
lvSite(SK).def = {manure = false}
M.auto()
expect("raking set as the base default by hand: left alone", #rulesFor("manure") == 0)
reset()
S = site(100, 100)
S.storage.intake = box(99, 99).key
box(119, 119)
zoneGroup(SK, "7", {x1 = 120, y1 = 120, x2 = 125, y2 = 125}, {troughs = {trough(121, 121, "water")}})
keeper("Kim", {s = SK, z = {["3"] = true}})
keeperOn = false
M.auto()
expect("NPC Crew's animal keeping off: no manure crate, no keeper, no rule, one line", #dungCalls == 0 and #assignCalls == 0
  and #ruleCalls == 0 and said("animal keeping is switched off") ~= nil)

-- 8. status and the timer
reset()
S = site(100, 100)
local ib = box(101, 100)
zoneGroup(SK, "7", {x1 = 120, y1 = 120, x2 = 125, y2 = 125}, {name = "Cow pen", troughs = {trough(121, 121, "water")}})
keeper("Kim", {s = SK, all = true})
local comp2 = box(130, 130, {kind = "compost"}); box(119, 119)
md.EmpireCrewFarmAuto = {crate = {}}
S.storage.yieldCrate = box(140, 100).key
fire("OnGameStart")
expect("game start: a countdown, no pass yet", nh("OnTick") == 1 and #intakeCalls == 0)
fire("EveryTenMinutes")
expect("the 10-minute timer waits for the countdown", #intakeCalls == 0)
for _ = 1, M.cfg.START_DELAY - 1 do fire("OnTick") end
expect("nothing during the countdown", #intakeCalls == 0 and nh("OnTick") == 1)
fire("OnTick")
expect("one pass after START_DELAY ticks; the tick handler removes itself", #intakeCalls == 1 and nh("OnTick") == 0)
st = M.status(P)
b1 = st.bases[1]
local z1 = b1 and b1.zones[1]
expect("status: crates with where and by whom", b1 and b1.key == SK and b1.collection.where == "101,100,0" and b1.collection.by == "auto"
  and b1.produce.by == "you" and b1.dung.where == "119,119,0" and b1.dung.by == "auto" and b1.fish == nil and #comp2.t == 0)
expect("status: each zone's keepers, raking, slaughter and trough roles", z1 and z1.name == "Cow pen" and z1.keepers[1] == "Kim"
  and z1.raking == true and z1.slaughter == false and z1.troughs[1].role == "w" and z1.troughs[1].by == "auto")
expect("status: the crate's box name for the window, the zone loaded, range, in base, keeping on", b1.collection.box ~= nil
  and b1.collection.box:find("101,100", 1, true) ~= nil and z1.loaded == true and st.range == M.cfg.RANGE and st.inBase == true
  and st.keeperOff == false, b1.collection.box)
inBase, keeperOn = false, false
st = M.status(P)
expect("status: away from the Empire base says so; NPC Crew's animal keeping off says so", st.inBase == false and st.keeperOff == true)
inBase, keeperOn = true, true
local before = #intakeCalls + #ruleCalls
fire("EveryTenMinutes")
expect("every 10 game minutes: a pass (nothing new to do)", #intakeCalls + #ruleCalls == before)
mp = true
local fresh = site(200, 100)
box(201, 100)
expect("multiplayer: a pass does nothing, filing is off", M.auto() == 0 and M.filing() == false and fresh.storage.intake == nil)
fire("OnGameStart")
expect("multiplayer: no countdown either", nh("OnTick") == 0)
mp = false

-- 9. toggle and NPC Crew missing
reset()
S = site(100, 100)
box(101, 100)
M.setAuto(false)
M.auto()
expect("auto off: nothing", #intakeCalls == 0 and M.isAuto() == false)
local on = EmpireQoL_CrewHandsOffToggle(P)
expect("the toggle turns it on, runs a pass at once and shows a halo", on == true and #intakeCalls == 1 and halos[#halos] == "Crew hands off: ON")
local saved = BanditsNPC
BanditsNPC = nil
expect("without NPC Crew: not ready, not filing, nothing done, one line", M.ready() == false and M.filing() == false and M.auto() == 0
  and said("nothing done: NPC Crew isn't running") ~= nil)
BanditsNPC = saved

-- 10. words: no she/her/he/his in anything the player reads
local bad = nil
for _, l in ipairs(lines) do
  local low = " " .. l:lower():gsub("[^%a]", " ") .. " "
  for _, w in ipairs({"she", "her", "he", "his", "him", "hers"}) do if low:find(" " .. w .. " ", 1, true) then bad = l end end
end
expect("console lines use neutral words", bad == nil)

-- 11. never an appliance (King's log, 1 Dec 2026: the collection crate was set to a Barbecue). A barbecue, stove, oven,
-- microwave, fireplace, campfire, grill, furnace, forge, kiln, generator and the like is never a collection or manure
-- crate; one this file set on such a thing (an older save) moves to an empty plain box with one console line; with no
-- such box it stays and that is said once. 54's EmpireCrewQoL.NOT_STORAGE adds its words when it is loaded.
local APPL = {"barbecue", "barbecuepropane", "stove", "woodstove", "microwave", "toaster", "coffeemaker", "fireplace",
  "campfire", "grill", "furnace", "forge", "kiln", "generator"}
local PLAINCT = {"crate", "smallbox", "counter", "shelves", "militarycrate", "cardboardbox", "toolcabinet", "filingcabinet",
  "overhead", "sidetable", "garagestorage", "logs"}
local function scAppliance()
  local r = {}
  -- the check itself
  reset()
  local all = true
  for i, ct in ipairs(APPL) do
    local c = box(100 + i, 90, {ctype = ct})
    if M.isPlainBox(c) or M.applianceOf(c) == nil or M.autoBoxOk({c = c, kind = "general", items = 0}) then all = false end
  end
  local none = true
  for i, ct in ipairs(PLAINCT) do
    local c = box(100 + i, 80, {ctype = ct})
    if M.applianceOf(c) ~= nil or not M.isPlainBox(c) then none = false end
  end
  r.words = all and none
  -- the pick: appliances nearer the beacon and the pens than any box, all empty and untagged
  reset()
  S = site(100, 100)
  local appl = {}
  for i, ct in ipairs(APPL) do appl[box(100 + i, 101, {ctype = ct, title = ct}).key] = true end
  local p1, p2 = box(130, 100), box(131, 100)
  zoneGroup(SK, "7", {x1 = 102, y1 = 103, x2 = 106, y2 = 106})
  M.auto()
  local ic, dc = S.storage.intake, S.storage.dungCrate
  r.pick = ic ~= nil and dc ~= nil and not appl[ic] and not appl[dc] and (ic == p1.key or ic == p2.key) and (dc == p1.key or dc == p2.key)
  r.pickWhy = tostring(ic) .. " " .. tostring(dc)
  -- a save where this file had set the collection crate on a barbecue: it moves, one line
  reset()
  S = site(100, 100)
  local bbq = box(101, 100, {ctype = "barbecue", title = "Barbecue"})
  local plain = box(109, 100)
  S.storage.intake = bbq.key
  md.EmpireCrewHandsOff = {intake = {[SK] = bbq.key}}
  M.auto()
  r.move = S.storage.intake == plain.key and data().intake[SK] == plain.key and #intakeCalls == 1
    and said("beacon 100,100,0: collection crate was on a barbecue, moved to Crate at 109,100 (empty plain box, 9 tiles from the beacon)") ~= nil
  M.auto()
  r.move = r.move and #intakeCalls == 1   -- next pass: the crate is fine
  -- no empty plain box: it stays on the barbecue, said once (one halo); a box placed later: it moves then
  reset()
  S = site(100, 100)
  bbq = box(101, 100, {ctype = "barbecue", title = "Barbecue"})
  box(102, 100, {ctype = "stove"}); box(103, 100, {items = {item("Base.Nails")}})
  S.storage.intake = bbq.key
  md.EmpireCrewHandsOff = {intake = {[SK] = bbq.key}}
  for _ = 1, 12 do M.auto() end
  local stayMsg = "The collection crate is on a barbecue; it stays there until a box is free. " .. NOBOX
  r.stay = S.storage.intake == bbq.key and #intakeCalls == 0 and saidN(stayMsg) == 1 and haloN(stayMsg) == 1
  plain = box(109, 100)
  for _ = 1, 12 do M.auto() end
  r.later = S.storage.intake == plain.key and said("collection crate was on a barbecue, moved to Crate at 109,100") ~= nil
  -- the manure crate on a wood stove: it moves to the empty plain box nearest the pens
  reset()
  S = site(100, 100)
  S.storage.intake = box(99, 99).key
  local ws = box(121, 121, {ctype = "woodstove", title = "Wood Stove"})
  local nearPen = box(119, 119)
  zoneGroup(SK, "7", {x1 = 120, y1 = 120, x2 = 125, y2 = 125})
  S.storage.dungCrate = ws.key
  md.EmpireCrewHandsOff = {dung = {[SK] = ws.key}}
  M.auto()
  r.dung = S.storage.dungCrate == nearPen.key and data().dung[SK] == nearPen.key
    and said("manure crate was on a woodstove, moved to Crate at 119,119") ~= nil
  -- King's own crate on a barbecue (set by hand) is never moved
  reset()
  S = site(100, 100)
  bbq = box(101, 100, {ctype = "barbecue"})
  box(109, 100)
  S.storage.intake = bbq.key
  M.auto(); M.auto()
  r.hand = S.storage.intake == bbq.key and #intakeCalls == 0
  -- 54's NOT_STORAGE words count when 54 is loaded (its trough, compost and corpse are not appliances: a composter
  -- manure crate of NPC Crew's own is never moved off)
  reset()
  local heater, compB = box(101, 70, {ctype = "spaceheater"}), box(102, 70, {kind = "compost"})
  local before = M.applianceOf(heater)
  EmpireCrewQoL = {NOT_STORAGE = {"spaceheater", "compost", "trough", "corpse"}}
  r.q54 = before == nil and M.applianceOf(heater) == "spaceheater" and not M.isPlainBox(heater) and M.applianceOf(compB) == nil
  EmpireCrewQoL = nil
  return r
end
local ap = scAppliance()
expect("an appliance (barbecue, stove, wood stove, microwave, toaster, coffee maker, fireplace, campfire, grill, furnace,"
  .. " forge, kiln, generator) is never a plain box; crates, shelves, counters and cabinets still are", ap.words)
expect("empty untagged appliances nearer the beacon and the pens: the collection and manure crates go on real boxes",
  ap.pick, ap.pickWhy)
expect("a save with our collection crate on a barbecue: it moves to the empty plain box, one console line", ap.move)
expect("no empty plain box: it stays on the barbecue, said once (one console line, one halo)", ap.stay)
expect("a box placed later: the crate moves then", ap.later)
expect("our manure crate on a wood stove moves to the empty plain box nearest the pens", ap.dung)
expect("a crate set by hand on a barbecue is King's: never moved", ap.hand)
expect("54's NOT_STORAGE words count when it is loaded (never its trough, compost or corpse)", ap.q54)

-- mutations: each check catches its fix undone
local function mutate(from, to)
  local i = SRC:find(from, 1, true)
  assert(i, "mutation anchor missing: " .. from)
  return SRC:sub(1, i - 1) .. to .. SRC:sub(i + #from)
end
local function mutant(src)
  assert(load(src, "79_CrewHandsOff"))()
  M = EmpireCrewHandsOff
  local ok, r = pcall(scAppliance)
  assert(load(SRC, "79_CrewHandsOff"))()
  M = EmpireCrewHandsOff
  return ok and r or {}
end
expect("mutation: appliances plain again -> the words and pick checks fail", (function()
  local r = mutant(mutate("if hasWord(ct, NOT_PLAIN) or M.applianceOf(c) then return false end",
    "if hasWord(ct, NOT_PLAIN) then return false end"))
  return not r.words and not r.pick end)())
expect("mutation: a crate on an appliance left there -> the move checks fail", (function()
  local r = mutant(mutate("            on = M.applianceOf(c)\n", "            on = nil\n"))
  return not r.move and not r.dung and not r.later end)())
expect("mutation: 54's words ignored -> the 54 check fails", (function()
  local r = mutant(mutate('if type(Q) == "table" and type(Q.NOT_STORAGE) == "table" then lists[2] = Q.NOT_STORAGE end', ""))
  return not r.q54 end)())
expect("mutation: 54's trough and compost taken as appliances -> the 54 check fails", (function()
  local r = mutant(mutate("and not NOT_APPLIANCE[w] and", "and"))
  return not r.q54 end)())

-- 2 Dec 2026: asleep is not busy for filing (79 asks 13's busy(p, true)), so the crew's crates are filed while King
-- sleeps; before, sleep counted as busy and nothing was filed all night
local function scSleep()
  reset()
  local s = site(100, 100)
  local y, fr = box(104, 100), box(110, 100, {kind = "fridge", title = "Fridge"})
  s.storage.yieldCrate = y.key
  C.crewClaimsChanged()
  local c = item("Base.Carrot", {food = true}); put(y, c)
  asleepP = true
  M.auto()
  local r = {filed = #runs == 1 and where(c) == fr}
  asleepP = false
  return r
end
expect("asleep: the crew's crates are still filed (sleep is not busy for filing)", scSleep().filed)
expect("mutation: 79 asks busy(p) again -> asleep, nothing is filed", (function()
  assert(load(mutate("EmpireAutoChores.busy(p, true)", "EmpireAutoChores.busy(p)"), "79_CrewHandsOff"))()
  M = EmpireCrewHandsOff
  local ok, r = pcall(scSleep)
  assert(load(SRC, "79_CrewHandsOff"))()
  M = EmpireCrewHandsOff
  return ok and not r.filed end)())

realprint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then os.exit(1) end
