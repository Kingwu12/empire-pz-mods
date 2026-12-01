-- Mock test for 67_CrewAutoFarm.lua (30 Nov 2026): empty crew fields get the in-season crop with the most seeds, every
-- crew base gets a produce crate (the Empire food box nearest its fields), and a choice made by hand always wins.
-- NPC Crew is a stand-in with the signatures of the installed mod (3.14.93.1): Farm.Fields / Rule (defaults crop false,
-- vegSeed false) / SetRule(sk, fid, field, value) -> ok, code / CropList {key, name} / SeedScan(site, crop, withVeg) ->
-- {total, packs, avail = total + 5 x packs} / SeedsIn(zombie, crop, withVeg, uid) -> items / SowMonthOk -> true |
-- false, "season" / SeedTypesOf / PacketTypesOf / GoodSeed / TileList / PlantAt -> plant, "srv" (nil, nil unread);
-- Storage.YieldCrateOf / SetYieldCrate(site, key) -> true | false, why / BinKey "x:y:z:idx" / ParseKey / AddressOf /
-- ResolveBin -> c, "ok" | nil, "gone" | nil, "nosquare" / FreeWeight / YieldCrateReach (45) / ClaimedBins / ParkedSupply;
-- Livestock.FeedSources; BeaconRegistry Sites / KeyFor / MySites; Squad.Collect. EmpireSortAll.storage.list rows have
-- the fields EmpireSortAll_Client builds (c, x, y, z, title, kind, tags, used, cap, canTag).
-- Run: NODE_PATH=$HOME/node_modules node tests/chores/runner.js EmpireQoL/42/media/lua/client/67_CrewAutoFarm.lua \
--          tests/chores/crewautofarm_test.lua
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
local md = {}
ModData = {getOrCreate = function(k) md[k] = md[k] or {}; return md[k] end}
local halos = {}
HaloTextHelper = {addTextWithArrow = function(_, t) halos[#halos + 1] = t end,
  getColorGreen = function() return "g" end, getColorRed = function() return "r" end}
local P = {}
function getSpecificPlayer() return P end
local MONTH = 5
function getGameTime() return {getMonth = function() return MONTH - 1 end} end
farming_vegetableconf = {props = {}}

-- ---- items and Empire boxes ----
local L = {}; L.__index = L
function L:size() return #self.t end
function L:get(i) return self.t[i + 1] end
local function item(ft, o) o = o or {}; o.ft = ft
  function o:getFullType() return self.ft end
  function o:isFavorite() return self.fav == true end
  return o end
local function many(ft, k) local t = {}; for i = 1, k do t[i] = item(ft) end; return t end
local function tk(x, y, z) return x .. "," .. y .. "," .. (z or 0) end
local function bk(x, y, z, i) return string.format("%d:%d:%d:%d", x, y, z or 0, i or 1) end
local boxes, rowsOrder, notLoaded = {}, {}, {}
local function box(x, y, o)
  o = o or {}
  local c = {addr = {x = x, y = y, z = 0, idx = 1}, t = o.items or {}, cap = o.cap or 50, used = o.used or 0,
    kind = o.kind or (o.tags and "tagged") or "general", tags = o.tags, title = o.title or "Crate", appliance = o.appliance}
  function c:getItems() return setmetatable({t = self.t}, L) end
  c.key = bk(x, y, 0, 1)
  boxes[c.key] = c
  rowsOrder[#rowsOrder + 1] = c
  return c
end
local listCalls = 0
EmpireSortAll = {storage = {list = function() listCalls = listCalls + 1; local out = {}
  for _, c in ipairs(rowsOrder) do if boxes[c.key] == c then
    out[#out + 1] = {st = {}, c = c, x = c.addr.x, y = c.addr.y, z = 0, title = c.title, kind = c.kind, tags = c.tags,
      used = c.used, cap = c.cap, canTag = true, items = #c.t} end end
  return out end}}

-- ---- crew bases and fields ----
local sitesByKey = {}
local function site(x, y) local s = {x = x, y = y, z = 0, storage = {}, fields = {}, crewBins = {}}; sitesByKey[tk(x, y)] = s; return s end
local function field(s, fid, no, x1, y1, x2, y2)
  local f = {fid = fid, no = no, z = 0, parts = {{x1 = x1, y1 = y1, x2 = x2, y2 = y2}}}
  table.insert(s.fields, f); return f end

-- ---- NPC Crew stand-in ----
local CROPS = {{key = "Cabbages", name = "Cabbage"}, {key = "Carrots", name = "Carrots"}, {key = "Potatoes", name = "Potato"},
  {key = "Tomato", name = "Tomato"}}
local season, crewSeeds, rules, setCalls, scans, scanVeg, refuseRule, scanAvail = {}, {}, {}, {}, 0, nil, nil, true
local plants, plantsUnreadable, fieldsCalls = {}, false, 0
local DEF = {crop = false, vegSeed = false, seedAuto = true}
local Fm = {
  PACKET_SEEDS = 5,
  Fields = function(s) fieldsCalls = fieldsCalls + 1; return s.fields end,
  Rule = function(sk, fid, key) local r = rules[sk .. "|" .. fid]; if r and r[key] ~= nil then return r[key] end return DEF[key] end,
  SetRule = function(sk, fid, fname, value) setCalls[#setCalls + 1] = sk .. "|" .. fid .. "|" .. fname .. "=" .. tostring(value)
    if refuseRule then return false, refuseRule end
    local k = sk .. "|" .. fid; rules[k] = rules[k] or {}; rules[k][fname] = value; return true, "done" end,
  CropList = function() return CROPS end,
  SowMonthOk = function(c) if season[c] then return true end return false, "season" end,
  SeedScan = function(s, crop, withVeg) scans = scans + 1; scanVeg = withVeg
    local e = (crewSeeds[tk(s.x, s.y)] or {})[crop] or {}
    local sd, pk = e.seeds or 0, e.packs or 0
    local r = {total = sd, packs = pk, list = {}, plist = {}, unsure = false}
    if scanAvail then r.avail = sd + 5 * pk end
    return r end,
  SeedTypesOf = function(crop, veg) local t = {"Base." .. crop .. "Seed"}; if veg then t[2] = "Base." .. crop end; return t end,
  PacketTypesOf = function(crop) return {"Base." .. crop .. "BagSeed"} end,
  GoodSeed = function(it) return it.rotten ~= true end,
  SeedsIn = function(z, crop) local t = {}; for i = 1, ((z.carry or {})[crop] or 0) do t[i] = item("Base." .. crop .. "Seed") end; return t end,
  TileList = function(zone) local out = {}
    for _, p in ipairs(zone.parts) do for y = p.y1, p.y2 do for x = p.x1, p.x2 do out[#out + 1] = {x = x, y = y, role = "bed"} end end end
    return out, #out end,
  PlantAt = function(x, y, z) if plantsUnreadable then return nil, nil end return plants[tk(x, y, z)], "srv" end,
}
local yieldCalls, refuseCrate, claims, parked, crew = {}, {}, {}, {}, {}
local St = {
  BinKey = function(x, y, z, i) return bk(x, y, z, i) end,
  ParseKey = function(key) local x, y, z, i = key:match("^(%-?%d+):(%-?%d+):(%-?%d+):(%d+)$"); if not x then return nil end
    return {x = tonumber(x), y = tonumber(y), z = tonumber(z), idx = tonumber(i)} end,
  AddressOf = function(c) return c.addr end,
  ResolveBin = function(pk) local k = bk(pk.x, pk.y, pk.z, pk.idx); if notLoaded[k] then return nil, "nosquare" end
    if boxes[k] then return boxes[k], "ok" end return nil, "gone" end,
  FreeWeight = function(c) return c.cap - c.used end,
  YieldCrateReach = function(s, x, y) local dx, dy = x - s.x, y - s.y; local d2 = dx * dx + dy * dy; return math.sqrt(d2), d2 > 45 * 45 end,
  YieldCrateOf = function(s) local k = s.storage and s.storage.yieldCrate; if type(k) == "string" and k ~= "" then return k end return nil end,
  SetYieldCrate = function(s, key) yieldCalls[#yieldCalls + 1] = key
    if refuseCrate[key] then return false, refuseCrate[key] end
    if type(s.storage.manual) == "table" then s.storage.manual[key] = nil end   -- NPC Crew: newest act wins
    s.storage.yieldCrate = key; return true end,
  ClaimedBins = function() return claims, nil end,
  ParkedSupply = function(key) return parked[key] == true end,
}
BanditsNPC = {
  Farm = Fm, Storage = St,
  Livestock = {FeedSources = function(s) return s.crewBins end},
  BeaconRegistry = {Sites = function() return sitesByKey end, KeyFor = function(x, y, z) return tk(x, y, z) end,
    MySites = function() local out = {}; for _, s in pairs(sitesByKey) do out[#out + 1] = s end; return out end},
  Squad = {Collect = function(filter) local out = {}
    for _, e in ipairs(crew) do if not filter or filter(e.brain) then out[#out + 1] = e end end; return out end},
}

assert(load(SRC, "67_CrewAutoFarm"))()
local M = EmpireCrewFarmAuto
local SK = "100,100,0"

local function reset()
  sitesByKey, boxes, rowsOrder, notLoaded = {}, {}, {}, {}
  season = {Cabbages = true, Carrots = true, Potatoes = true, Tomato = false}
  crewSeeds, rules, setCalls, scans, scanVeg, refuseRule, scanAvail = {}, {}, {}, 0, nil, nil, true
  plants, plantsUnreadable, fieldsCalls = {}, false, 0
  yieldCalls, refuseCrate, claims, parked, crew = {}, {}, {}, {}, {}
  lines, halos, listCalls, md, mp = {}, {}, 0, {}, false
  farming_vegetableconf.props = {Cabbages = {}, Carrots = {}, Potatoes = {}, Tomato = {}}
  M.resetSession()
end
local function crop(s, fid) local r = rules[tk(s.x, s.y) .. "|" .. fid]; return (r and r.crop) or false end
local function seeds(s, c, sd, pk) local k = tk(s.x, s.y); crewSeeds[k] = crewSeeds[k] or {}; crewSeeds[k][c] = {seeds = sd, packs = pk or 0} end
local function sets(fid) local k = 0; for _, c in ipairs(setCalls) do if c:find("|" .. fid .. "|crop=", 1, true) then k = k + 1 end end; return k end
local function data() return md.EmpireCrewFarmAuto or {} end

-- 0. load
expect("loads: module, toggle global, ready with NPC Crew, automatic by default", type(M) == "table"
  and type(EmpireQoL_CrewAutoFarmToggle) == "function" and M.ready() == true and M.isAuto() == true)
expect("registers OnGameStart and EveryTenMinutes only, nothing per frame", nh("OnGameStart") == 1 and nh("EveryTenMinutes") == 1
  and nh("OnTick") == 0 and nh("OnPlayerUpdate") == 0 and nh("OnRenderTick") == 0 and nh("EveryOneMinute") == 0)
expect("does not take 65_CrewFarm's global", EmpireCrewFarm == nil)

-- 1. the timer is not per frame
reset()
local S = site(100, 100)
field(S, "F1", 1, 120, 100, 125, 105)
seeds(S, "Carrots", 10)
fire("OnGameStart")
expect("game start: a countdown, no pass yet", nh("OnTick") == 1 and #setCalls == 0)
fire("EveryTenMinutes")
expect("the 10-minute timer waits for the countdown", #setCalls == 0 and fieldsCalls == 0)
for _ = 1, M.cfg.START_DELAY - 1 do fire("OnTick") end
expect("nothing during the countdown", #setCalls == 0 and fieldsCalls == 0 and nh("OnTick") == 1)
fire("OnTick")
expect("one pass after START_DELAY ticks; the tick handler removes itself", #setCalls == 1 and nh("OnTick") == 0)
local fc = fieldsCalls
for _ = 1, 50 do fire("OnTick") end
expect("no work on later ticks", fieldsCalls == fc)
fire("EveryTenMinutes")
expect("every 10 game minutes: one pass", fieldsCalls == fc + 1)
expect("saved under its own key, not 65_CrewFarm's EmpireCrewAutoFarm", md.EmpireCrewFarmAuto ~= nil and md.EmpireCrewAutoFarm == nil)

-- 2. picks the most-seeded in-season crop
reset()
S = site(100, 100)
field(S, "F1", 1, 120, 100, 125, 105)
seeds(S, "Carrots", 10); seeds(S, "Cabbages", 3, 2); seeds(S, "Tomato", 50)
local changes = M.auto()
expect("picks the in-season crop with the most seeds (3 seeds + 2 packets = 13 beat 10)", crop(S, "F1") == "Cabbages" and changes == 1)
expect("written through Farm.SetRule(sk, fid, \"crop\", key)", setCalls[1] == SK .. "|F1|crop=Cabbages" and #setCalls == 1)
expect("out-of-season Tomato (50 seeds) is ignored", crop(S, "F1") ~= "Tomato")
expect("remembered as ours in the save", data().ours[SK].F1 == "Cabbages")
expect("one console line", said("[EmpireCrewCrop] beacon 100,100,0 field 1: crop set to Cabbage (13 seeds") ~= nil)
M.auto()
expect("next pass: no change, no new line", #setCalls == 1 and saidN("crop set to") == 1)

-- 3. nothing in season with seeds
reset()
S = site(100, 100)
field(S, "F1", 1, 120, 100, 125, 105)
seeds(S, "Tomato", 50)
M.auto()
expect("only out-of-season seeds: the field is left alone", #setCalls == 0 and crop(S, "F1") == false)
expect("one line says so", said("field 1: no seeds of anything that can be sown this month, left empty") ~= nil)
local sc = scans
for _ = 1, M.cfg.IDLE_PASSES do M.auto() end
expect("then it waits a game hour: no seed counts, no repeated line", scans == sc and saidN("no seeds of anything") == 1)
seeds(S, "Carrots", 4)
M.auto()
expect("after the hour it looks again and picks", crop(S, "F1") == "Carrots")

-- 4. tie-breaks
reset()
S = site(100, 100)
field(S, "F1", 1, 120, 100, 125, 105)
seeds(S, "Carrots", 5); seeds(S, "Cabbages", 5)
farming_vegetableconf.props.Carrots.bestMonth = {4, MONTH, 6}
farming_vegetableconf.props.Cabbages.bestMonth = {9, 10}
M.auto()
expect("tie: the crop whose best month is now wins", crop(S, "F1") == "Carrots")
reset()
S = site(100, 100)
field(S, "F1", 1, 120, 100, 125, 105)
seeds(S, "Carrots", 5); seeds(S, "Cabbages", 5)
M.auto()
expect("tie with no best month: alphabetical key", crop(S, "F1") == "Cabbages")

-- 5. packets
reset()
S = site(100, 100)
field(S, "F1", 1, 120, 100, 125, 105)
seeds(S, "Carrots", 6); seeds(S, "Potatoes", 0, 2)
M.auto()
expect("counts packets: 2 packets (10 seeds) beat 6 loose seeds", crop(S, "F1") == "Potatoes")
reset()
scanAvail = false
S = site(100, 100)
field(S, "F1", 1, 120, 100, 125, 105)
seeds(S, "Carrots", 6); seeds(S, "Potatoes", 0, 2)
M.auto()
expect("counts packets when NPC Crew gives no avail (seeds + 5 x packets)", crop(S, "F1") == "Potatoes")

-- 6. Empire boxes
reset()
S = site(100, 100)
field(S, "F1", 1, 120, 100, 125, 105)
box(110, 100, {items = {item("Base.CarrotsBagSeed"), item("Base.CarrotsSeed"), item("Base.CarrotsSeed"), item("Base.CarrotsSeed"),
  item("Base.CarrotsSeed"), item("Base.CabbagesSeed"), item("Base.CabbagesSeed"), item("Base.CabbagesSeed"),
  item("Base.CabbagesSeed"), item("Base.CabbagesSeed"), item("Base.CabbagesSeed")}})
M.auto()
expect("seeds in Empire boxes count, packets too (1 packet + 4 = 9 beat 6)", crop(S, "F1") == "Carrots")
expect("the line says to label the boxes for the crew", said("Label my boxes for the crew") ~= nil)
reset()
S = site(100, 100)
field(S, "F1", 1, 120, 100, 125, 105)
box(110, 100, {items = {item("Base.CarrotsBagSeed"), item("Base.CarrotsSeed", {rotten = true}), item("Base.CarrotsSeed", {fav = true}),
  item("Base.CabbagesSeed"), item("Base.CabbagesSeed"), item("Base.CabbagesSeed"), item("Base.CabbagesSeed"),
  item("Base.CabbagesSeed")}})
M.auto()
expect("rotten and favourite seeds don't count (carrots 5 = cabbages 5, tie to the key)", crop(S, "F1") == "Cabbages")
reset()
S = site(100, 100)
field(S, "F1", 1, 120, 100, 125, 105)
local cb = box(105, 100, {items = many("Base.CarrotsSeed", 2)})
S.crewBins = {{key = cb.key, x = 105, y = 100, z = 0, idx = 1}}
seeds(S, "Carrots", 2)     -- NPC Crew's own count already has the 2 in its bin
seeds(S, "Cabbages", 3)
M.auto()
expect("a crew bin is not counted twice", crop(S, "F1") == "Cabbages")
reset()
S = site(100, 100)
field(S, "F1", 1, 120, 100, 125, 105)
box(160, 100, {items = many("Base.CabbagesSeed", 9)})
seeds(S, "Carrots", 1)
M.auto()
expect("a box more than 45 tiles from the beacon is not counted", crop(S, "F1") == "Carrots")
reset()
S = site(100, 100)
field(S, "F1", 1, 120, 100, 125, 105)
box(110, 100, {items = many("Base.CabbagesSeed", 20)})
seeds(S, "Carrots", 2)
M.auto()
expect("seeds the farmer can reach beat a bigger pile she can't", crop(S, "F1") == "Carrots")

-- 7. never overrides a hand-picked crop
reset()
S = site(100, 100)
field(S, "F1", 1, 120, 100, 125, 105)
field(S, "F2", 2, 130, 100, 135, 105)
rules[SK .. "|F1"] = {crop = "Potatoes"}
season.Potatoes = false
seeds(S, "Carrots", 9)
M.auto(); M.auto()
expect("King's crop is never changed, even out of season with no seeds", crop(S, "F1") == "Potatoes" and sets("F1") == 0)
expect("his field is marked his in the save", data().hand[SK].F1 == true)
expect("the empty field next to it is picked", crop(S, "F2") == "Carrots")
rules[SK .. "|F2"].crop = "Cabbages"
M.auto()
expect("a crop King changes on our field makes it his", data().hand[SK].F2 == true and data().ours[SK].F2 == nil
  and said("field 2: crop changed to Cabbages by hand") ~= nil)
season.Cabbages = false
for _ = 1, 8 do M.auto() end
expect("... and it is never re-picked after that", crop(S, "F2") == "Cabbages" and sets("F2") == 1)
reset()
S = site(100, 100)
field(S, "F1", 1, 120, 100, 125, 105)
seeds(S, "Carrots", 9)
M.auto()
rules[SK .. "|F1"].crop = false
for _ = 1, 8 do M.auto() end
expect("a crop King clears stays cleared", crop(S, "F1") == false and sets("F1") == 1 and said("crop cleared by hand") ~= nil)

-- 8. re-picks only our own fields, and not while plants grow
reset()
S = site(100, 100)
field(S, "F1", 1, 120, 100, 121, 101)
field(S, "F2", 2, 130, 100, 131, 101)
rules[SK .. "|F2"] = {crop = "Carrots"}
seeds(S, "Carrots", 9); seeds(S, "Cabbages", 4)
M.auto()
expect("setup: F1 ours with Carrots, F2 King's", crop(S, "F1") == "Carrots" and data().hand[SK].F2 == true)
plants[tk(120, 100, 0)] = {state = "seeded", typeOfSeed = "Carrots"}
plants[tk(121, 101, 0)] = {state = "seeded", typeOfSeed = "Tomato"}
season.Carrots = false
M.auto()
expect("out of season but carrots still growing: no re-pick", crop(S, "F1") == "Carrots" and sets("F1") == 1)
expect("the line says it waits", said("field 1: Carrots can't be sown this month; waiting for the plants that are growing") ~= nil)
plants[tk(120, 100, 0)] = {state = "harvested", typeOfSeed = "Carrots"}
for _ = 1, M.cfg.IDLE_PASSES do M.auto() end
expect("it waits a game hour before looking again", sets("F1") == 1)
M.auto()
expect("harvested: our field is re-picked to an in-season crop", crop(S, "F1") == "Cabbages" and sets("F1") == 2)
expect("one line for the switch", said("field 1: Carrots can't be sown this month, switched to Cabbage") ~= nil)
expect("King's field with the same out-of-season crop is never re-picked", crop(S, "F2") == "Carrots" and sets("F2") == 0)
reset()
S = site(100, 100)
field(S, "F1", 1, 120, 100, 121, 101)
seeds(S, "Carrots", 9)
M.auto()
season.Carrots = false
seeds(S, "Cabbages", 4)
plantsUnreadable = true
M.auto()
expect("plants that can't be read count as maybe growing: no re-pick", crop(S, "F1") == "Carrots"
  and said("its plants couldn't be read") ~= nil)
reset()
S = site(100, 100)
field(S, "F1", 1, 120, 100, 121, 101)
seeds(S, "Cabbages", 4)
M.auto()
seeds(S, "Cabbages", 0); seeds(S, "Carrots", 3)
crew = {{brain = {npcUid = "Fay", recruited = true, farm = {v = 1, s = SK}}, zombie = {carry = {Cabbages = 2}}, name = "Fay"}}
M.auto()
expect("out of cabbage seeds in storage but the farmer carries 2: no re-pick", crop(S, "F1") == "Cabbages")
crew[1].zombie.carry.Cabbages = 0
M.auto()
expect("no cabbage seeds anywhere and nothing growing: re-picked", crop(S, "F1") == "Carrots"
  and said("field 1: Cabbage has no seeds left, switched to Carrots") ~= nil)
reset()
S = site(100, 100)
field(S, "F1", 1, 120, 100, 121, 101)
rules[SK .. "|F1"] = {vegSeed = true}
seeds(S, "Carrots", 3)
M.auto()
expect("the field's vegSeed rule goes to NPC Crew's seed count", scanVeg == true and crop(S, "F1") == "Carrots")
reset()
S = site(100, 100)
field(S, "F1", 1, 120, 100, 121, 101)
seeds(S, "Carrots", 3)
refuseRule = "nocrop"
M.auto()
expect("an NPC Crew refusal is reported and not remembered as ours", (data().ours[SK] or {}).F1 == nil
  and said("NPC Crew refused the crop Carrots (nocrop)") ~= nil)

-- 9. deleted fields are forgotten
reset()
S = site(100, 100)
field(S, "F1", 1, 120, 100, 121, 101)
field(S, "F2", 2, 130, 100, 131, 101)
seeds(S, "Carrots", 3)
M.auto()
table.remove(S.fields, 1)
M.auto()
expect("a deleted field is forgotten, the other kept", data().ours[SK].F1 == nil and data().ours[SK].F2 == "Carrots")

-- 10. produce crate: the food box nearest the field, within 45
reset()
S = site(100, 100)
field(S, "F1", 1, 120, 100, 125, 105)
seeds(S, "Carrots", 3)
box(121, 108, {title = "Crate"})                                                         -- not food, 3 from the field
local fridge = box(110, 100, {kind = "fridge", title = "Fridge"})                       -- food, 10 from the field
local shelf = box(127, 103, {tags = {Perishable = true}, title = "Shelf"})              -- food, 2 from the field
box(146, 100, {tags = {DryFood = true}})                                                 -- food, 46 from the beacon
box(124, 107, {tags = {Perishable = true}, used = 47})                                   -- food, 2 from the field, 3 kg free
local tools = box(126, 104, {tags = {Tools = true}, title = "Toolbox"})                 -- not food, 1 from the field
M.auto()
expect("crate set to the food box nearest the field, within 45 tiles, with room", S.storage.yieldCrate == shelf.key
  and #yieldCalls == 1 and yieldCalls[1] == shelf.key)
expect("remembered as ours", data().crate[SK] == shelf.key)
expect("one line", said("beacon 100,100,0: produce crate set to Shelf at 127,103 (food box, 2 tiles from the fields)") ~= nil)
expect("one Empire storage scan for the whole pass", listCalls == 1)
M.auto()
expect("next pass: crate fine, no storage scan, no write", listCalls == 1 and #yieldCalls == 1)
shelf.used = 49
M.auto()
expect("our crate full: moved to the next best food box", S.storage.yieldCrate == fridge.key
  and said("produce crate was full, moved to Fridge at 110,100 (food box, 10 tiles from the fields)") ~= nil)
expect("the new crate is remembered", data().crate[SK] == fridge.key)
boxes[fridge.key] = nil
M.auto()
expect("our crate gone: moved again (no food box left with room: the nearest box)", S.storage.yieldCrate == tools.key
  and said("produce crate was gone, moved to Toolbox at 126,104 (no food box with room, nearest box, 1 tile") ~= nil)

-- 11. fallback and nothing in reach
reset()
S = site(100, 100)
box(108, 100, {title = "Crate"})
local near = box(103, 100, {title = "Box"})
M.auto()
expect("no food box: the nearest Empire box with room; no fields: nearest the beacon", S.storage.yieldCrate == near.key
  and said("(no food box with room, nearest box, 3 tiles from the beacon)") ~= nil)
reset()
S = site(100, 100)
box(150, 100, {kind = "fridge"})
M.auto()
expect("nothing within 45 tiles: nothing set, one line", S.storage.yieldCrate == nil and #yieldCalls == 0
  and said("no produce crate yet: no Empire box within 45 tiles") ~= nil)
M.auto()
expect("... and no new storage scan until the hour is up", listCalls == 1)

-- 12. never overrides King's crate
reset()
S = site(100, 100)
box(103, 100, {kind = "fridge"})
S.storage.yieldCrate = "99:99:0:1"
M.auto()
expect("never replaces a crate King set; no storage scan", S.storage.yieldCrate == "99:99:0:1" and #yieldCalls == 0 and listCalls == 0)
expect("marked his, one line", data().crateHand[SK] == true and said("produce crate set by hand") ~= nil)
reset()
S = site(100, 100)
local b1 = box(103, 100, {kind = "fridge"})
local b2 = box(108, 100, {kind = "fridge"})
M.auto()
S.storage.yieldCrate = b2.key
M.auto()
expect("King moves our crate: it is his now", data().crateHand[SK] == true and said("produce crate changed by hand") ~= nil)
b2.used = 50
for _ = 1, 8 do M.auto() end
expect("... and is never moved, even when full", S.storage.yieldCrate == b2.key and #yieldCalls == 1)
reset()
S = site(100, 100)
b1 = box(103, 100, {kind = "fridge"})
M.auto()
S.storage.yieldCrate = nil
for _ = 1, 8 do M.auto() end
expect("King clears our crate (the box is still there): no new one", S.storage.yieldCrate == nil and #yieldCalls == 1
  and said("produce crate cleared by hand") ~= nil)
reset()
S = site(100, 100)
b1 = box(103, 100, {kind = "fridge"})
b2 = box(108, 100, {kind = "fridge"})
M.auto()
boxes[b1.key] = nil
S.storage.yieldCrate = nil   -- NPC Crew's "Remove gone crates"
M.auto()
expect("our crate removed as gone: a new one is set", S.storage.yieldCrate == b2.key)
reset()
S = site(100, 100)
b1 = box(103, 100, {kind = "fridge"})
b2 = box(108, 100, {kind = "fridge"})
M.auto()
b1.used = 50
notLoaded[b1.key] = true
M.auto()
expect("our crate's tile not loaded: left as it is", S.storage.yieldCrate == b1.key and #yieldCalls == 1)

-- 13. boxes with another crew job are never taken
reset()
S = site(100, 100)
local i1 = box(101, 100, {kind = "fridge"}); S.storage.intake = i1.key
local o1 = box(102, 100, {kind = "fridge"}); S.storage.orders = {[o1.key] = true}
local x1 = box(103, 100, {kind = "fridge"}); S.storage.manual = {[x1.key] = false}
local s1 = box(104, 100, {kind = "fridge"}); claims[s1.key] = "supply"
local p1 = box(105, 100, {kind = "fridge"}); parked[p1.key] = true
local r1 = box(106, 100, {kind = "fridge"}); refuseCrate[r1.key] = "otherbin"
local l1 = box(107, 100, {kind = "fridge"}); S.storage.manual[l1.key] = "fresh"
M.auto()
expect("skips collection, delivery, kept-out, ingredient and parked boxes; after a refusal takes a labelled crew bin",
  S.storage.yieldCrate == l1.key and #yieldCalls == 2 and yieldCalls[1] == r1.key)

-- 14. multiplayer: nothing
reset()
S = site(100, 100)
field(S, "F1", 1, 120, 100, 125, 105)
seeds(S, "Carrots", 5)
box(103, 100, {kind = "fridge"})
mp = true
expect("multiplayer: a pass does nothing at all", M.auto() == 0 and #setCalls == 0 and #yieldCalls == 0 and listCalls == 0
  and fieldsCalls == 0)
fire("OnGameStart")
expect("multiplayer: no countdown either", nh("OnTick") == 0)
mp = false

-- 15. automatic mode off and the toggle
reset()
S = site(100, 100)
field(S, "F1", 1, 120, 100, 125, 105)
seeds(S, "Carrots", 5)
M.setAuto(false)
M.auto()
expect("auto off: nothing", #setCalls == 0 and M.isAuto() == false)
local on = EmpireQoL_CrewAutoFarmToggle(P)
expect("the toggle turns it on, runs a pass at once and shows a halo", on == true and M.isAuto() and crop(S, "F1") == "Carrots"
  and halos[#halos] == "Crew farm: auto ON")

-- 16. NPC Crew missing
reset()
local saved = BanditsNPC
BanditsNPC = nil
expect("without NPC Crew: not ready, nothing done, one line", M.ready() == false and M.auto() == 0
  and said("nothing done: NPC Crew isn't running") ~= nil)
BanditsNPC = saved

-- 17. with 79 Crew hands off filing: only an EMPTY PLAIN box (79's autoBoxOk), our crate leaves a food box, King's stays
local plainOn = true
local NOBOX67 = "No free box for the crew's produce crate within 45 tiles of the beacon. Place an empty crate there."
EmpireCrewHandsOff = {plainDrops = function() return plainOn end, isPlainBox = function(c) return c.kind == "general" end,
  autoBoxOk = function(row) return row.kind == "general" and (row.items or 0) == 0 end,
  noBoxText = function(name) return "No free box for the crew's " .. name .. " within 45 tiles of the beacon. Place an empty crate there." end}
reset()
S = site(100, 100)
field(S, "F1", 1, 120, 100, 125, 105)
seeds(S, "Carrots", 5)
local fr = box(121, 101, {kind = "fridge", title = "Fridge"})          -- food box, right at the field
local plainB = box(110, 100, {title = "Crate"})                          -- plain, 10 from the field
box(126, 104, {kind = "tagged", tags = {Tools = true}, title = "Toolbox"})   -- tagged, not plain
box(119, 100, {items = {item("Base.Nails")}})                            -- plain but holds King's things
M.auto()
expect("hands-off filing: the empty plain box beats the nearer food box and a nearer box with things in it",
  S.storage.yieldCrate == plainB.key and #yieldCalls == 1
  and said("produce crate set to Crate at 110,100 (empty plain box, the harvest is filed into the fridge from there") ~= nil)
plainB.used = 49
M.resetSession()
M.auto()
expect("filing on: our full produce crate stays (79 empties it), one line", S.storage.yieldCrate == plainB.key and #yieldCalls == 1
  and said("produce crate is full; it stays where it is") ~= nil)
reset()
S = site(100, 100)
field(S, "F1", 1, 120, 100, 125, 105)
box(121, 101, {kind = "fridge", title = "Fridge"}); box(126, 104, {kind = "tagged", tags = {Tools = true}})
box(119, 100, {items = {item("Base.Nails")}})
M.auto()
for _ = 1, 8 do M.auto() end
expect("filing on, no empty plain box: no produce crate, one halo and console line asking for an empty crate",
  S.storage.yieldCrate == nil and #yieldCalls == 0 and #halos == 1 and halos[1] == NOBOX67 and said(NOBOX67) ~= nil)
reset()
S = site(100, 100)
field(S, "F1", 1, 120, 100, 125, 105)
seeds(S, "Carrots", 5)
fr = box(121, 101, {kind = "fridge", title = "Fridge"})
plainOn = false
M.auto()
expect("filing off: the food box first, as before", S.storage.yieldCrate == fr.key)
plainB = box(110, 100, {title = "Crate"})
plainOn = true
M.resetSession()
M.auto()
expect("filing on: our crate on a food box moves to a plain box with room", S.storage.yieldCrate == plainB.key
  and data().crate[SK] == plainB.key and said("produce crate moved off the food box to Crate at 110,100") ~= nil)
local nCalls = #yieldCalls
M.auto()
expect("next pass: the plain crate is fine, no write", #yieldCalls == nCalls)
reset()
S = site(100, 100)
field(S, "F1", 1, 120, 100, 125, 105)
fr = box(121, 101, {kind = "fridge", title = "Fridge"})
plainOn = false
M.auto()
plainOn = true
M.resetSession()
M.auto()
expect("filing on, no plain box with room: our crate stays on the food box, one line", S.storage.yieldCrate == fr.key
  and #yieldCalls == 1 and said("produce crate stays on a food box: no empty plain Empire box") ~= nil)
reset()
S = site(100, 100)
fr = box(121, 101, {kind = "fridge", title = "Fridge"})
box(110, 100, {title = "Crate"})
S.storage.yieldCrate = fr.key
M.auto()
expect("filing on: King's produce crate on a fridge is never moved", S.storage.yieldCrate == fr.key and #yieldCalls == 0)

-- 18. never an appliance (King's log, 1 Dec 2026: the collection crate was set to a Barbecue): 79's applianceOf
EmpireCrewHandsOff.applianceOf = function(c) return c.appliance end
plainOn = false
reset()
S = site(100, 100)
field(S, "F1", 1, 120, 100, 125, 105)
local bbq = box(121, 101, {title = "Barbecue", appliance = "barbecue"})   -- untagged, empty, right at the field
plainB = box(110, 100, {title = "Crate"})
M.auto()
expect("an empty untagged barbecue at the field is never the produce crate: the crate further off", S.storage.yieldCrate == plainB.key
  and #yieldCalls == 1)
reset()
S = site(100, 100)
field(S, "F1", 1, 120, 100, 125, 105)
bbq = box(121, 101, {title = "Barbecue", appliance = "barbecue"})
plainB = box(110, 100, {title = "Crate"})
S.storage.yieldCrate = bbq.key; md.EmpireCrewFarmAuto = md.EmpireCrewFarmAuto or {}; md.EmpireCrewFarmAuto.crate = {[SK] = bbq.key}   -- a save where this file had set it on the barbecue
M.auto()
expect("our produce crate on a barbecue moves to a box, one line", S.storage.yieldCrate == plainB.key and data().crate[SK] == plainB.key
  and said("produce crate was on a barbecue, moved to Crate at 110,100") ~= nil)
reset()
S = site(100, 100)
field(S, "F1", 1, 120, 100, 125, 105)
bbq = box(121, 101, {title = "Barbecue", appliance = "barbecue"})
S.storage.yieldCrate = bbq.key; md.EmpireCrewFarmAuto = md.EmpireCrewFarmAuto or {}; md.EmpireCrewFarmAuto.crate = {[SK] = bbq.key}
for _ = 1, 9 do M.auto() end
expect("no other box: it stays on the barbecue, said once", S.storage.yieldCrate == bbq.key and #yieldCalls == 0
  and saidN("produce crate stays on a barbecue: no Empire box") == 1)
EmpireCrewHandsOff = nil

realprint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then os.exit(1) end
