-- Mock test for 84_CrewLedger.lua (2 Dec 2026): the Economy tab's data. NPC Crew's delivery calls (stand-ins with the
-- installed mod's signatures, 3.14.93.1): Storage.MoveItem(from, to, item, skip) (shared/BanditsNPCStorage.lua:557),
-- Storage.AddressOf / BinKey, Production.CrateRole(zombie, key) (BanditsNPCProduction.lua:6068), Fishing.Deposit(zombie,
-- item, brain) (BanditsNPCFishing.lua:2181), Persistence.Consumed(zombie, types, why, prints)
-- (client/BanditsNPCPersistence.lua:2981), Water.PourInto(zombie, obj, only, meta, cap) (BanditsNPCWater.lua:1821),
-- Livestock.NestCollect(d, srv, chr) (BanditsNPCLivestockEggs.lua:918). 76_CrewEconomy is the real file; 75's crew base
-- read and its scavenging lines are stubs with their real names.
-- Covers: each delivery booked once (and a second wrap books nothing twice), the noteJob decorator, the rows (states, the
-- bar's parts, days left only for a good something uses), the fold, the stock snapshot and "You / other", a good's
-- detail, and the lifecycle cases. Then mutation probes: each must be caught.
-- Run: NODE_PATH=$HOME/node_modules node tests/chores/runner.js EmpireQoL/42/media/lua/client/84_CrewLedger.lua \
--          tests/chores/crewledger_test.lua EmpireQoL/42/media/lua/client/76_CrewEconomy.lua
local realprint = print
local lines = {}
function print(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end; lines[#lines + 1] = table.concat(t, " ") end
local n, fails = 0, 0
local function expect(name, c, detail)
  n = n + 1
  if c then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name .. (detail ~= nil and (" -- " .. tostring(detail)) or "")) end
end
local function near(a, b) return type(a) == "number" and math.abs(a - b) < 1e-6 end
assert(type(SRC2) == "string" and SRC2:find("EmpireCrewEconomy", 1, true), "pass 76_CrewEconomy.lua after the test")

-- ---------- the world ----------
local md, DAY, HOURS, mp = {}, 10, 10 * 24, false
function isClient() return mp end
ModData = {getOrCreate = function(k) md[k] = md[k] or {}; return md[k] end, get = function(k) return md[k] end}
function getTimestampMs() return 1000 end
function getGameTime() return {getWorldAgeHours = function() return HOURS end, getTimeOfDay = function() return HOURS % 24 end} end
function instanceof(o, cls) return type(o) == "table" and (o.class == cls or (o.is and o.is[cls]) == true) end
local NAMES = {["Base.Bass"] = "Bass", ["Base.Log"] = "Log", ["Base.Plank"] = "Plank", ["Base.Lollipop"] = "Lollipop",
  ["Base.Nails"] = "Nails", ["Base.Egg"] = "Egg", ["Base.EggDuck"] = "Duck Egg", ["Base.LogStacks4"] = "Log Stack (4)",
  ["Base.Carrots"] = "Carrots", ["Base.ScrapMetal"] = "Scrap Metal"}
local FOODS = {["Base.Bass"] = true, ["Base.Lollipop"] = true, ["Base.Egg"] = true, ["Base.EggDuck"] = true, ["Base.Carrots"] = true}
ItemType = {FOOD = {"ItemType.FOOD"}, NORMAL = {"ItemType.NORMAL"}}
function getScriptManager()
  return {FindItem = function(_, ft)
    if not NAMES[ft] and not ft:find("^Base%.Good") then return nil end
    return {getDisplayName = function() return NAMES[ft] or ft:gsub("^Base%.", "") end,
            isItemType = function(_, t) return t ~= nil and t == ItemType.FOOD and FOODS[ft] == true end}   -- 42.22: no getTypeString
  end}
end
function getText(s) return s end

local function brain(uid, name, prog, st) return {npcUid = uid, fullname = name, recruited = true, program = {name = prog}, st = st} end
local function zombie(b) return {class = "IsoZombie", brain = b} end
BanditBrain = {Get = function(z) return type(z) == "table" and z.brain or nil end}
local function inv(z) return {getParent = function() return z end} end
local function item(ft, cls, fluid) return {class = cls or "InventoryItem", getFullType = function() return ft end,
  getFluidContainer = function() return fluid end} end
local function crate(role, key) return {role = role, key = key} end

local function newNPC()
  local B = {}
  B.Storage = {
    MoveItem = function(from, to, it)
      if not (from and to and it) then return false, "noargs" end
      B.moves = (B.moves or 0) + 1
      return to.refuse ~= true
    end,
    AddressOf = function(c) return {x = 1, y = 2, z = 0, idx = c.key} end,
    BinKey = function(x, y, z, idx) return x .. "," .. y .. "," .. z .. "#" .. tostring(idx) end,
  }
  B.Production = {CrateRole = function(z, key)
    B.roleAsks = (B.roleAsks or 0) + 1
    for _, c in pairs(B.crates or {}) do if ("1,2,0#" .. tostring(c.key)) == key then return c.role end end
    return "none"
  end}
  B.Fishing = {Deposit = function(z, it, b) return B.depositOk ~= false end}
  B.Persistence = {Consumed = function(z, types, why) return 0 end}
  B.Water = {PourInto = function(z, obj, only, meta, cap)
    local add = obj.pour or 0
    obj.amount = obj.amount + add
    return add
  end}
  B.Livestock = {NestCollect = function(d, srv, chr) return true, "done", d.moved, d.dropped, d.byType, {nb = d.nb or 0} end}
  B.HoldsPost = function(b) return false, nil, b.program and b.program.name end
  return B
end

local SCAV = {["Forage Sweets"] = true, ["Salvage Scrap Metal"] = true}
local BC
local function newWork()
  BC = {zone = true, list = {1, 2, 3}, byType = {}}
  return {today = function() return DAY end, SCAV = SCAV, TRADE = {carpentry = "Carpentry", cooking = "Cooking",
    salvage = "Salvage"}, _bc = {base1 = BC}}
end

local L, E
local function reset(src, src2)
  md, DAY, HOURS, mp = {}, 10, 10 * 24, false
  BanditsNPC = newNPC()
  EmpireCrewWork, EmpireCrewJobs, EmpireBaseCache = newWork(), nil, nil
  EmpireCrewEconomy, EmpireCrewLedger = nil, nil
  assert(load(src2 or SRC2, "76_CrewEconomy"))()
  assert(load(src or SRC, "84_CrewLedger"))()
  L, E = EmpireCrewLedger, EmpireCrewEconomy
end
local function got(day, job, ft)
  local r = E.state().days[tostring(day)]
  return r and r.got and r.got[job] and r.got[job][ft] or 0
end

local ana, ben, carl, dee, eve = brain("u-ana", "Ana Ruiz", "NPCFish"), brain("u-ben", "Ben Hall", "NPCForest"),
  brain("u-carl", "Carl Moss", "NPCWork", "carpentry"), brain("u-dee", "Dee Park", "NPCHaul"), brain("u-eve", "Eve Lund", "NPCLivestock")
local fran = brain("u-fran", "Fran Wolfe", "NPCWater")
local gus = brain("u-gus", "Gus Bell", "NPCWork", "salvage")
local hal = brain("u-hal", "Hal Ford", "NPCFarm")

-- ===================== A. install =====================
reset()
expect("A the wraps: 5 NPC Crew deliveries and 76's noteJob", L._w.move and L._w.deposit and L._w.consumed and L._w.pour
  and L._w.nest and L._w.noteJob and BanditsNPC.Storage.MoveItem == L._w.move and E.noteJob == L._w.noteJob)
local mv = BanditsNPC.Storage.MoveItem
L.install()
expect("A installing again wraps nothing again", BanditsNPC.Storage.MoveItem == mv)
local said = 0
for _, l in ipairs(lines) do if l:find("5 of 5 NPC Crew deliveries booked", 1, true) then said = said + 1 end end
expect("A one console line", said == 1, said)

-- ===================== B. MoveItem: a gatherer putting a good into the base's crates =====================
local fishCrate, bin, intake = crate("fish", 1), crate("bin", 2), crate("intake", 3)
BanditsNPC.crates = {fishCrate, bin, intake}
local za, zb, zd, zh = zombie(ana), zombie(ben), zombie(dee), zombie(hal)
BanditsNPC.Storage.MoveItem(inv(za), fishCrate, item("Base.Bass", "Food"))
expect("B a fisher's catch into the fish crate: 1 bass for fishing", got(10, "fish", "Base.Bass") == 1)
expect("B ... and on the fisher's own count (76's who)", E.state().who["u-ana"]["10"]["Base.Bass"] == 1)
BanditsNPC.Storage.MoveItem(inv(zd), intake, item("Base.Bass", "Food"))
expect("B a hauler sorting is not gathering", got(10, "fish", "Base.Bass") == 1 and got(10, "haul", "Base.Bass") == 0)
BanditsNPC.Storage.MoveItem(inv(za), bin, item("Base.Bass", "Food"))
expect("B into a crew bin (not a delivery crate): nothing", got(10, "fish", "Base.Bass") == 1)
BanditsNPC.Storage.MoveItem(inv(zh), intake, item("Base.CarrotSeed"))
BanditsNPC.Storage.MoveItem(inv(zh), intake, item("Base.HandShovel", "HandWeapon"))
BanditsNPC.Storage.MoveItem(inv(zh), intake, item("Base.Bucket", nil, {}))
expect("B seeds, tools and vessels are not gathered", got(10, "farm", "Base.CarrotSeed") == 0 and got(10, "farm", "Base.HandShovel") == 0
  and got(10, "farm", "Base.Bucket") == 0)
BanditsNPC.Storage.MoveItem(inv(zh), intake, item("Base.Carrots", "Food"))
expect("B a harvest into the intake: farming", got(10, "farm", "Base.Carrots") == 1)
local refuse = crate("fish", 1); refuse.refuse = true
BanditsNPC.Storage.MoveItem(inv(za), refuse, item("Base.Bass", "Food"))
expect("B a move that fails books nothing", got(10, "fish", "Base.Bass") == 1)
local asks = BanditsNPC.roleAsks
for _ = 1, 5 do BanditsNPC.Storage.MoveItem(inv(za), fishCrate, item("Base.Bass", "Food")) end
expect("B a crate's role is asked once, not per item", BanditsNPC.roleAsks == asks and got(10, "fish", "Base.Bass") == 6, BanditsNPC.roleAsks - asks)
-- the catch in a bag the fisher carries: the bag's owner is the worker
local bag = {getParent = function() return nil end, getContainingItem = function() return {getContainer = function() return inv(za) end} end}
BanditsNPC.Storage.MoveItem(bag, fishCrate, item("Base.Bass", "Food"))
expect("B from a bag on the fisher: still the fisher's", got(10, "fish", "Base.Bass") == 7)
-- every good goes through 76's own noteGathered (76 owns its day records)
local realNG = E.noteGathered
expect("B 76 has noteGathered (the books are 76's)", type(realNG) == "function")
local calls = {}
E.noteGathered = function(b, job, ft, k, day) calls[#calls + 1] = {b.npcUid, job, ft, k, day}; return true end
BanditsNPC.Storage.MoveItem(inv(za), fishCrate, item("Base.Bass", "Food"))
expect("B booked through 76's noteGathered: who, job, good, count", #calls == 1 and calls[1][1] == "u-ana" and calls[1][2] == "fish"
  and calls[1][3] == "Base.Bass" and calls[1][4] == 1 and got(10, "fish", "Base.Bass") == 7)
E.noteGathered = nil
local okN = pcall(BanditsNPC.Storage.MoveItem, inv(za), fishCrate, item("Base.Bass", "Food"))
expect("B an older 76 without noteGathered: nothing booked, no record of ours in 76's days, no error",
  okN and got(10, "fish", "Base.Bass") == 7)
E.noteGathered = realNG
mp = true
BanditsNPC.Storage.MoveItem(inv(za), fishCrate, item("Base.Bass", "Food"))
expect("B multiplayer: passes straight through", got(10, "fish", "Base.Bass") == 7)
mp = false
local ok, err = pcall(BanditsNPC.Storage.MoveItem, inv(za), nil, nil)
expect("B NPC Crew's own answer passes back unchanged", ok and err == false)

-- ===================== C. the other deliveries =====================
BanditsNPC.Fishing.Deposit(za, item("Base.Bass", "Food"), ana)
expect("C a catch-up catch straight into the crate", got(10, "fish", "Base.Bass") == 8)
BanditsNPC.depositOk = false
BanditsNPC.Fishing.Deposit(za, item("Base.Bass", "Food"), ana)
expect("C ... and one left in the bag books nothing (booked when it is put in the crate)", got(10, "fish", "Base.Bass") == 8)
BanditsNPC.Persistence.Consumed(zb, {"Base.LogStacks4"}, "holzplatz")
BanditsNPC.Persistence.Consumed(zb, {"Base.Log"}, "forst")
expect("C a bundle stacked in the wood yard: logging", got(10, "forest", "Base.LogStacks4") == 1 and got(10, "forest", "Base.Log") == 0)
local barrel = {amount = 10, pour = 6}
barrel.getFluidContainer = function() return {getAmount = function() return barrel.amount end} end
local zf = zombie(fran)
BanditsNPC.Water.PourInto(zf, barrel, nil, nil, 40)
expect("C the water carrier fills a barrel: 6 l is 5 of NPC Crew's drinks", near(got(10, "water", "water"), 5), got(10, "water", "water"))
BanditsNPC.Water.PourInto(zf, barrel, nil, {site = "s"})
BanditsNPC.Water.PourInto(zf, barrel, "clean")
expect("C a trough and the cook's pot are not gathering", near(got(10, "water", "water"), 5))
barrel.pour = 3
BanditsNPC.Water.PourInto(zombie(eve), barrel, "milk", {items = {}})
expect("C milk into the milk barrel: litres for animal keeping", near(got(10, "livestock", "milk"), 3))
barrel.pour = 0
BanditsNPC.Water.PourInto(zf, barrel, nil, nil)
expect("C a pour where nothing flowed: nothing", near(got(10, "water", "water"), 5))
BanditsNPC.Livestock.NestCollect({moved = 3, dropped = 1, nb = 2, byType = {["Base.Egg"] = 5, ["Base.EggDuck"] = 1}}, nil, zombie(eve))
expect("C eggs in the crate and at its door, split by kind, the total exact (the 2 bagged ones wait for the crate)",
  got(10, "livestock", "Base.Egg") == 3 and got(10, "livestock", "Base.EggDuck") == 1,
  got(10, "livestock", "Base.Egg") .. "/" .. got(10, "livestock", "Base.EggDuck"))

-- ===================== D. a delivery is booked once =====================
local function doubleWrapCase()
  reset()
  BanditsNPC.crates = {crate("fish", 1)}
  -- another mod wraps over ours, then ours installs again on top (OnGameStart)
  local under = BanditsNPC.Storage.MoveItem
  BanditsNPC.Storage.MoveItem = function(...) return under(...) end
  L.install()
  BanditsNPC.Storage.MoveItem(inv(zombie(ana)), BanditsNPC.crates[1], item("Base.Bass", "Food"))
  return got(10, "fish", "Base.Bass")
end
expect("D two wraps of ours in the chain: one delivery, booked once", doubleWrapCase() == 1)

-- ===================== E. the noteJob decorator =====================
reset()
local zc = zombie(carl)
E.noteJob(carl, {name = "Planks", output = "Base.Plank", count = 8, inputs = {["Base.Log"] = 4}}, "carpentry", zc)
E.noteJob(gus, {name = "Salvage Scrap Metal", output = "Base.ScrapMetal", count = 3, inputs = {}}, "salvage", zombie(gus))
E.noteJob(gus, {name = "Daily Work", output = "Base.Nails", count = 2, inputs = {}}, "salvage", zombie(gus))
local r76 = E.state().days["10"]
local mine = L.state().days["10"]
expect("E 76's noteJob still books made and used", r76.made.carpentry["Base.Plank"] == 8 and r76.used["Base.Log"] == 4
  and r76.made.salvage["Base.ScrapMetal"] == 3)
expect("E a bench batch: which trade used what, for what", mine.bench.carpentry["Base.Plank"].n == 8
  and mine.bench.carpentry["Base.Plank"].i["Base.Log"] == 4)
expect("E a scavenging line's batch is scavenged for free", mine.free.salvage["Base.ScrapMetal"] == 3)
expect("E a work-point batch that is no scavenging line is neither", mine.free.salvage["Base.Nails"] == nil and mine.bench.salvage == nil)
E.noteJob(carl, {name = "Planks", output = "Base.Plank", count = 2, inputs = {["Base.Log"] = 1}}, "carpentry", zc, 8)
expect("E a batch for an earlier day (the catch-up) goes to that day", L.state().days["8"] and L.state().days["8"].bench.carpentry["Base.Plank"].n == 2)
E.noteJob(carl, {name = "Planks", output = "Base.Plank", count = 2, inputs = {["Base.Log"] = 1}}, "carpentry", zc, 1)
expect("E ... and one older than the books keep goes nowhere", L.state().days["1"] == nil)

-- ===================== F. the rows =====================
-- a week of books: Ana fishes 4 bass a day and the crew eat 3 of them; Ben logs 6 a day and Carl saws 4 into 8 planks;
-- Gus scavenges 1 lollipop a day and the crew eat 2; nails come 1 a day and Carl's bench takes 5; Fran carries 12
-- drinks of water a day (kept in NPC Crew's 1.2 l drinks: 14.4 l) and the crew drink 10 of 0.84 l (84_CrewThirst measures
-- each drink in litres)
local function week(from, to, opts)
  opts = opts or {}
  for k = from, to do
    DAY = k
    for _ = 1, 4 do L.gathered(ana, "fish", "Base.Bass", 1) end
    for _ = 1, 3 do E.noteAte(ana, "Base.Bass") end
    if not opts.noLogs then L.gathered(ben, "forest", "Base.Log", opts.logs or 6) end
    E.noteJob(carl, {name = "Planks", output = "Base.Plank", count = 8, inputs = {["Base.Log"] = 4}}, "carpentry", zc)
    E.noteJob(gus, {name = "Forage Sweets", output = "Base.Lollipop", count = 1, inputs = {}}, "salvage", zombie(gus))
    E.noteAte(gus, "Base.Lollipop"); E.noteAte(gus, "Base.Lollipop")
    E.noteJob(gus, {name = "Salvage Scrap Metal", output = "Base.Nails", count = 1, inputs = {}}, "salvage", zombie(gus))
    E.noteJob(carl, {name = "Crate", output = "Base.Crate", count = 1, inputs = {["Base.Nails"] = 5}}, "carpentry", zc)
    if not opts.dry then L.gathered(fran, "water", "water", 12) end
    for _ = 1, 10 do E.noteDrank(fran, nil, 0.84) end
    local r = E.state().days[tostring(k)]
    r.hrs, r.crewH, r.nearH = 24, 24 * 12, 24 * 4
  end
end
reset()
week(3, 10)
DAY = 10
BC.byType = {["Base.Bass"] = {n = 9}, ["Base.Log"] = {n = 20}, ["Base.Plank"] = {n = 30}, ["Base.Lollipop"] = {n = 10},
  ["Base.Nails"] = {n = 4}, ["Base.Crate"] = {n = 2}}
local ROWS = {{uid = "u-ana", name = "Ana Ruiz", jobKey = "fish"}, {uid = "u-ben", name = "Ben Hall", jobKey = "forest"},
  {uid = "u-carl", name = "Carl Moss", st = "carpentry", jobKey = "carpentry", bench = true},
  {uid = "u-gus", name = "Gus Bell", st = "salvage", jobKey = "salvage", bench = true},
  {uid = "u-fran", name = "Fran Wolfe", jobKey = "water"}}
local function data(extra)
  local d = {today = DAY, econ = {food = {avg = 5, today = 5, stock = 40}}, totals = {crew = 12}, rows = ROWS, chainRows = {}, mode = "on"}
  for k, v in pairs(extra or {}) do d[k] = v end
  return d
end
local mdl = L.model(data())
local by = mdl.byKey
expect("F 7 whole days on the books", mdl.nd == 7, mdl.nd)
expect("F who was here: 4 on average, all week", near(mdl.hereAvg, 4) and mdl.hereDays == 8)
expect("F food first: all kinds, meals from 76's count, its stock", mdl.free[1] and mdl.free[1].key == "food"
  and mdl.free[1].label == "Food (all kinds)" and near(mdl.free[1].parts[1].v, 5) and mdl.free[1].stock == 40)
local order = {}
for _, r in ipairs(mdl.free) do order[#order + 1] = r.key end
expect("F the order: food, then the food goods, fuel, the rest; water is its own row, not one that comes in free",
  table.concat(order, ",") == "food,Base.Bass,Base.Lollipop,Base.Log,Base.Nails" and mdl.water == by["water"], table.concat(order, ","))
local bass = by["Base.Bass"]
expect("F bass: 4 in, 3 eaten, 1 banked; building up (never red)", near(bass.inD, 4) and near(bass.outD, 3)
  and bass.parts[1].key == "eaten" and near(bass.parts[1].v, 3) and bass.parts[#bass.parts].key == "banked"
  and near(bass.parts[#bass.parts].v, 1) and bass.state == "up" and bass.tone == "ok")
expect("F the bar of a good is scaled to its own flow, never the largest good's", near(bass.scale, 4) and near(by["Base.Log"].scale, 6)
  and near(by["Base.Lollipop"].scale, 2), bass.scale)
local logs = by["Base.Log"]
expect("F logs: 6 in, the carpentry bench takes 4 (its trade word), 2 banked", near(logs.inD, 6) and logs.parts[1].label == "carpentry"
  and near(logs.parts[1].v, 4) and logs.parts[2].key == "banked" and logs.state == "up")
local lolly = by["Base.Lollipop"]
expect("F a scavenged sweet eaten faster than found: drawing down, no countdown, not alarming", lolly.state == "down"
  and lolly.days == nil and lolly.alarm == false and lolly.src[1].label == "Scavenged (salvage)", tostring(lolly.days))
local nails = by["Base.Nails"]
expect("F nails: a bench takes 5, 1 comes in, 4 in stock: short, 1 day left, red", nails.state == "short" and near(nails.days, 1)
  and nails.tone == "bad" and nails.alarm)
local water = by["water"]
expect("F water in litres: carried 14.4 l (12 drinks of 1.2 l), 8.4 l drunk; no state (taps, wells and rain are free)",
  near(water.inD, 14.4) and near(water.outD, 8.4) and water.state == nil
  and water.parts[1].key == "drunk" and near(water.parts[1].v, 8.4) and water.label == "Water (litres)",
  tostring(water.inD) .. " " .. tostring(water.outD))
-- the one water figure (2 Dec 2026): 76's economy().water perDay is the row's a day, its today the litres drunk today
local function wrow(w) return L.model(data({econ = {food = {avg = 5, today = 5, stock = 40}, water = w}})).water end
local w1 = wrow({perDay = 24, today = 7.5, realistic = true, crew = 12, read = true, stockL = 60, daysLeft = 2.5})
expect("F water: a day is 76's one figure (24 l, not the books' 8.4), today the litres drunk today, bar drunk the same",
  w1 and near(w1.dayL, 24) and near(w1.outD, 24) and near(w1.todayL, 7.5) and near(w1.parts[1].v, 24) and near(w1.scale, 24)
  and near(w1.inD, 14.4) and w1.src[1].label == "Carrying water", w1 and tostring(w1.dayL))
expect("F water: 60 l stored, 2.5 days: amber (the Hands off card's 5 days), days kept", w1.state == "down" and w1.tone == "warn"
  and w1.alarm and near(w1.days, 2.5) and near(w1.stock, 60))
local w2 = wrow({perDay = 24, today = 7.5, realistic = true, crew = 12, read = true, stockL = 36, daysLeft = 1.5})
expect("F water: 1.5 days: red (the Hands off card's 2 days)", w2.state == "short" and w2.tone == "bad")
local w3 = wrow({perDay = 24, today = 7.5, realistic = true, crew = 12, read = true, stockL = 480, daysLeft = 20})
expect("F water: 20 days: no alarm", w3.state == nil and not w3.alarm and near(w3.days, 20))
local w4 = wrow({perDay = 24, today = 7.5, realistic = true, crew = 12, read = true, endless = true, endlessWhat = "taps",
  stockL = 60, daysLeft = nil})
expect("F water: running taps: no stock, no days, no alarm, endless", w4.endless and w4.stock == nil and w4.days == nil
  and w4.state == nil and not w4.alarm and w4.tone == "ok")
expect("F a bench good: Planks, Logs 4 -> 8, its stock", (function()
  for _, b in ipairs(mdl.bench) do
    if b.key == "Base.Plank" then return near(b.madeD, 8) and b.inputs[1].label == "Log" and near(b.inputs[1].v, 4) and b.stock == 30 end
  end
  return false end)())
expect("F a bench good whose material runs short: the material named in red, the good's own state kept", (function()
  for _, b in ipairs(mdl.bench) do
    if b.key == "Base.Crate" then
      return b.worst and b.worst.label == "Nails" and b.worst.state == "short" and b.alarm and b.alarmTone == "bad"
        and b.state ~= "short" and b.tone ~= "bad", tostring(b.state) .. "/" .. tostring(b.tone)
    end
  end
  return false end)())
expect("F the alarming bench good first", mdl.bench[1] and mdl.bench[1].key == "Base.Crate")
local w1, w2 = L.stateWords("down", 12)
local w3 = L.stateWords("up")
expect("F the state words", w1 == "drawing down, 12 days" and w2 == "12 days left" and w3 == "building up"
  and L.stateWords("short", 0.5) == "short, under a day left" and L.stateWords("steady") == "steady")
expect("F steady within 5% of the flow", L.stateOf(100, 104, 50, true) == "steady" and L.stateOf(100, 94, 50, true) == "up")
-- a stopped chain from 76's chain rows
local m2 = L.model(data({chainRows = {{key = "c1", label = "Planks", nodes = {{label = "Logs"}, {label = "Saw"}}, slow = 2,
  why = "No saw in the base", fix = {label = "Best jobs"}}, {key = "c2", label = "Ammo", nodes = {{label = "Brass"}}}}}))
expect("F a stopped chain: its step, reason and button", #m2.stopped == 1 and m2.stopped[1].step == "Saw"
  and m2.stopped[1].why == "No saw in the base" and m2.stopped[1].fix.label == "Best jobs")

-- ===================== F2. realistic hunger (84_CrewHunger): the food row by calories =====================
-- 76's economy() food under realistic hunger: 8 crew eat 17,600 kcal a day (8,800 today) in 30 pieces; 24,640 kcal in
-- storage last them 1.4 days (76's foodDays). 76's own meal count is left stale at 15 to show the row reads the calories.
local function realFood(extra)
  local f = {model = {realistic = true}, avg = 15, today = 8, items = 12, itemsAvg = 30, stock = 40, kcalAvg = 17600,
    kcalToday = 8800, stockKcal = 24640, needKcal = 17600, crew = 8, daysLeft = 1.4}
  for k, v in pairs(extra or {}) do f[k] = v end
  return f
end
do
  local keepH = EmpireCrewHunger
  EmpireCrewHunger = {meals = function(k) return k / 1100 end}   -- a stand-in of 84_CrewHunger's: 1,100 kcal a meal
  local fr = L.model(data({econ = {food = realFood()}})).byKey.food
  expect("F2 meals a day from the calories (17,600 kcal: 16 meals; 8,800 today: 8)", fr and near(fr.meals.avg, 16)
    and near(fr.meals.today, 8) and fr.kcal and near(fr.kcal.kcalAvg, 17600), fr and fr.meals and fr.meals.avg)
  expect("F2 the row in pieces, as what comes in: 5 in (bass, lollipops), 30 eaten, its name says pieces", fr and near(fr.inD, 5)
    and fr.parts[1].key == "eaten" and fr.parts[1].label == "eaten" and near(fr.parts[1].v, 30) and fr.label == "All food (pieces)"
    and near(fr.kcal.meal, 1100), fr and fr.label)
  expect("F2 days left from 76's foodDays: 1.4 days, short, red", fr and fr.state == "short" and near(fr.days, 1.4)
    and fr.tone == "bad" and fr.alarm, fr and (tostring(fr.state) .. " " .. tostring(fr.days)))
  fr = L.model(data({econ = {food = realFood({daysLeft = 12})}})).byKey.food
  expect("F2 12 days of food, eating more than comes in: drawing down, 12 days, amber", fr.state == "down" and near(fr.days, 12)
    and fr.tone == "warn")
  fr = L.model(data({econ = {food = realFood({itemsAvg = 2, items = 2})}})).byKey.food
  expect("F2 more pieces coming in than eaten: building up, never red (1.4 days in storage or not)", fr.state == "up"
    and fr.tone == "ok" and not fr.alarm)
  local unread = realFood()
  unread.daysLeft, unread.stockKcal = nil, nil
  fr = L.model(data({econ = {food = unread}})).byKey.food
  expect("F2 storage not read yet: drawing down, no days", fr.state == "down" and fr.days == nil and not fr.alarm)
  EmpireCrewHunger = nil
  fr = L.model(data({econ = {food = realFood()}})).byKey.food
  expect("F2 without 84_CrewHunger: 76's meals, no error", fr and near(fr.meals.avg, 15))
  EmpireCrewHunger = keepH
  local plain = L.model(data()).byKey.food
  expect("F2 the crew not on calories: as before (76's meals eaten, no calories)", plain.kcal == nil
    and plain.parts[1].label == "eaten" and near(plain.parts[1].v, 5) and plain.label == "Food (all kinds)")
end

-- ===================== G. the fold =====================
local many = {}
for i = 1, 12 do many[i] = {key = "g" .. i, label = "Good " .. i, state = "up", alarm = false} end
many[11].state, many[11].alarm = "short", true
local shown, more = L.fold(many)
local has11 = false
for _, r in ipairs(shown) do if r.key == "g11" then has11 = true end end
expect("G 12 goods: 8 lines (7 goods and the fold), the short one always among them", #shown == 7 and has11)
expect("G ... the rest in one line", more and more.n == 5 and more.words == "and 5 more, all building up", more and more.words)
local all = L.fold(many, true)
expect("G Show: all of them", #all == 12)
many[12].state = "steady"
local _, more2 = L.fold(many)
expect("G a mix of building up and steady", more2.words == "and 5 more, all building up or steady")
-- the room goes to the biggest flows: a sweet scavenged once (high in the list, as food) folds before the logs; the
-- list keeps its order, food as a whole always first
local sweet = {{key = "food", kind = "foodall", label = "Food (all kinds)", state = "up", inD = 1, outD = 1}}
for i = 1, 8 do sweet[#sweet + 1] = {key = "f" .. i, label = "Food " .. i, state = "up", inD = 1 + i, outD = 0} end
sweet[3].inD = 0.3
sweet[#sweet + 1] = {key = "Base.Log", label = "Log", state = "up", inD = 8, outD = 4}
local sh3, more3 = L.fold(sweet)
local order = {}
for _, r in ipairs(sh3) do order[#order + 1] = r.key end
expect("G a sweet scavenged once folds before the logs, the order kept", table.concat(order, " ") == "food f4 f5 f6 f7 f8 Base.Log"
  and more3 and more3.n == 3 and more3.rows[2].key == "f2", table.concat(order, " "))

-- ===================== H. the snapshot and You / other =====================
reset()
week(3, 9)
DAY, HOURS = 10, 10 * 24
BC.byType = {["Base.Log"] = {n = 20}, ["Base.Plank"] = {n = 30}, ["Base.Bass"] = {n = 9}}
expect("H no snapshot yet: You / other not counted", L.other("Base.Log", 20) == nil)
local realModel, snapshotModelCalls = L.model, 0
L.model = function(...) snapshotModelCalls = snapshotModelCalls + 1; return realModel(...) end
L.snapshot(10)
L.model = realModel
expect("H right after the count: not counted yet (under half a day)", L.other("Base.Log", 20) == nil)
local snap = L.state().snap["10"]
expect("H the day's first hour: a count of each good the books name", snap and snap.n["Base.Log"] == 20 and snap.src == "bc"
  and snap.n["water"] == nil)
expect("H the hourly snapshot classifies its flow directly, without rebuilding the whole Economy window model", snapshotModelCalls == 0,
  snapshotModelCalls)
L.snapshot(10)
expect("H once a day", L.state().snap["10"] == snap)
-- King hauls 50 logs in by hand; a day later the crew logged 6 and sawed 4 into planks: 20 + 50 + 6 - 4 = 72
HOURS = 11 * 24
DAY = 11
L.gathered(ben, "forest", "Base.Log", 6)
E.noteJob(carl, {name = "Planks", output = "Base.Plank", count = 8, inputs = {["Base.Log"] = 4}}, "carpentry", zc)
BC.byType["Base.Log"].n = 72
local o, span = L.other("Base.Log", 72)
expect("H King hauls 50 logs in: You / other +50 a day over the day", near(o, 50) and near(span, 1), o)
-- spoilage: 3 bass rot in the crate (nothing booked for bass since the count): -3 over 2.5 days
DAY, HOURS = 12, 12 * 24 + 12
BC.byType["Base.Bass"].n = 6
expect("H spoilage: 3 bass gone that nobody booked: -1.2 a day over 2.5 days", near(L.other("Base.Bass", 6), -1.2), L.other("Base.Bass", 6))
expect("H a good counted at 0 that King then brings in: +", near(L.other("Base.Plank", 30 + 8 + 5), 5 / 2.5), L.other("Base.Plank", 43))

-- ===================== I. a good's detail =====================
reset()
week(3, 10)
DAY = 10
BC.byType = {["Base.Log"] = {n = 9}, ["Base.Plank"] = {n = 30}, ["Base.Nails"] = {n = 4}}
local m3 = L.model(data())
local keeps = function(uid)
  if uid ~= "u-carl" then return {} end
  return {{index = 1, name = "Planks", out = "Base.Plank", target = 30, have = 30, inputs = {["Base.Log"] = true}},
          {index = 2, name = "Crate", out = "Base.Crate", target = 5, have = 2, inputs = {["Base.Nails"] = true}}}
end
local det = L.detail(m3, "Base.Log", data(), keeps)
expect("I logs come in: logging, with who", det.ins[1].label == "Logging" and det.ins[1].names[1] == "Ben" and near(det.ins[1].v, 6))
expect("I ... go out: carpentry, what it made, and who", det.outs[1].label == "Carpentry -> plank" and det.outs[1].names[1] == "Carl"
  and near(det.outs[1].v, 4), det.outs[1] and det.outs[1].label)
expect("I the keep that pauses the bench", det.keeps[1] and det.keeps[1].text == "Plank keep: 30, have 30 -> carpentry pauses; it uses log"
  and det.keeps[1].uid == "u-carl" and det.keeps[1].index == 1, det.keeps[1] and det.keeps[1].text)
local dn = L.detail(m3, "Base.Nails", data(), keeps)
expect("I nails: the crate line's keep (a good made from it)", dn.keeps[1] and dn.keeps[1].text == "Crate keep: 5, have 2; it uses nails", dn.keeps[1] and dn.keeps[1].text)
expect("I a scavenged good running short: no job to add (scavenging is a trade)", dn.short == nil)
reset()
week(3, 10, {logs = 3})
DAY = 10
BC.byType = {["Base.Log"] = {n = 20}}
local m4 = L.model(data())
local dl = L.detail(m4, "Base.Log", data(), keeps)
expect("I logs drawn down (3 in, 4 to the bench, 20 in stock): 20 days, amber, add a forester", m4.byKey["Base.Log"].state == "down"
  and near(m4.byKey["Base.Log"].days, 20) and m4.byKey["Base.Log"].tone == "warn" and dl.short == "Short of log? Add a forester.", dl.short)
local dw = L.detail(m3, "water", data(), keeps)
expect("I water: carried by Fran, drunk", dw.ins[1].label == "Carrying water" and dw.ins[1].names[1] == "Fran" and dw.outs[1].label == "Drunk"
  and dw.stock == nil)
expect("I an unknown good: no detail", L.detail(m3, "Base.Nope", data()) == nil)

-- ===================== J. the lifecycle =====================
-- first day: nothing on the books but today
reset()
DAY = 1
L.gathered(ana, "fish", "Base.Bass", 2)
local m5 = L.model(data({today = 1}))
expect("J first day: today's numbers, no average yet", m5.nd == 0 and near(m5.byKey["Base.Bass"].inD, 2))
-- no crew, no books
reset()
local m6 = L.model({today = 10})
expect("J no crew, no books: an empty model, no error", #m6.free == 0 and #m6.bench == 0 and #m6.stopped == 0)
expect("J no 76 at all: an empty model", (function() local keep = EmpireCrewEconomy; EmpireCrewEconomy = nil
  local m = L.model({today = 10}); EmpireCrewEconomy = keep; return #m.free == 0 end)())
-- King away 3 days: no records for days 6-8
reset()
week(3, 5); week(9, 10)
DAY = 10
local m7 = L.model(data())
expect("J King away 3 days (no books then): the average is over the days on the books", m7.nd == 4 and near(m7.byKey["Base.Bass"].inD, 4))
-- reload: the books are in ModData, the wraps go on again
local keepMd = md
EmpireCrewLedger = nil
BanditsNPC = newNPC()
assert(load(SRC, "84_CrewLedger"))()
L = EmpireCrewLedger
md = keepMd
expect("J reload: the books are still there, the wraps on again", L.state().days["10"] ~= nil and BanditsNPC.Storage.MoveItem == L._w.move)
-- a good seen for the first time today, a good that stopped coming in
reset()
week(3, 9)
DAY = 10
L.gathered(eve, "livestock", "Base.Egg", 3)
local m8 = L.model(data())
expect("J a good first seen today: its row, from today's count (no average to call it by yet: 0 a day, today 3)",
  m8.byKey["Base.Egg"] and near(m8.byKey["Base.Egg"].inT, 3))
reset()
week(3, 6)
week(7, 9, {noLogs = true})
DAY = 10
BC.byType = {["Base.Log"] = {n = 5}}
local m9 = L.model(data())
expect("J logging stopped 3 days ago: in falls, the bench still takes 4, stock 5: drawing down (2.9 days in all is short)",
  m9.byKey["Base.Log"] and (m9.byKey["Base.Log"].state == "short" or m9.byKey["Base.Log"].state == "down"), m9.byKey["Base.Log"] and m9.byKey["Base.Log"].state)
-- water off on day 120: the carrier brings nothing, the crew still drink (from wells, lakes, rain)
reset()
DAY = 113
week(113, 119, {dry = true})
DAY = 120
local m10 = L.model(data({today = 120}))
expect("J water off: no water row comes in free, the crew still drink (8.4 l a day), and nothing red about it", (function()
  for _, r in ipairs(m10.free) do if r.key == "water" then return false end end
  local w = m10.water
  return w ~= nil and near(w.dayL, 8.4) and near(w.inD, 0) and w.state == nil and not w.alarm and #w.src == 0
end)())
-- 20 crew, 400 goods in the base: the snapshot keeps to the busiest 60
reset()
for k = 3, 9 do
  DAY = k
  for i = 1, 420 do L.gathered(ana, "fish", "Base.Good" .. i, i % 7 + 1) end
end
DAY = 10
for i = 1, 420 do BC.byType["Base.Good" .. i] = {n = i} end
L.snapshot(10)
local cnt = 0
for _ in pairs(L.state().snap["10"].n) do cnt = cnt + 1 end
local m11 = L.model(data({totals = {crew = 20}}))
local shown11, more11 = L.fold(m11.free)
expect("J 400+ goods: the snapshot keeps 60, the list folds to 8 lines", cnt == 60 and #shown11 == 7 and more11 and more11.n > 400, cnt)
-- multiplayer: no snapshot, wraps pass straight through
mp = true
expect("J multiplayer: no snapshot", L.snapshot(11) == false)
mp = false

do
  -- King's log 2 Dec 2026: 84:477 "tried to call nil" on si:getTypeString(), which 42.22's script Item lacks
  reset()
  week(3, 10)
  DAY = 10
  L.gathered(ben, "farm", "Base.Carrots", 3)
  local mc = L.model(data())
  local row = mc.byKey["Base.Carrots"]
  expect("F a harvest never eaten is still food, read from the game's item type (isItemType(ItemType.FOOD))",
    mc.isFood["Base.Carrots"] == true and row and row.group == "food", row and row.group)
  expect("F a non-food harvest is not food", mc.isFood["Base.Log"] ~= true)
end

-- ===================== K. mutation probes: each must be caught =====================
local function probe(src)
  local ok2, res = pcall(function()
    reset(src)
    -- (d) twice wrapped, one delivery
    BanditsNPC.crates = {crate("fish", 1)}
    local f = BanditsNPC.Storage.MoveItem
    L.install()
    if BanditsNPC.Storage.MoveItem ~= f then return false end
    local under = BanditsNPC.Storage.MoveItem
    BanditsNPC.Storage.MoveItem = function(...) return under(...) end
    L.install()
    BanditsNPC.Storage.MoveItem(inv(zombie(ana)), BanditsNPC.crates[1], item("Base.Bass", "Food"))
    if got(10, "fish", "Base.Bass") ~= 1 then return false end
    reset(src)
    week(3, 10)
    DAY = 10
    BC.byType = {["Base.Bass"] = {n = 9}, ["Base.Log"] = {n = 20}, ["Base.Lollipop"] = {n = 10}, ["Base.Nails"] = {n = 4}}
    local m = L.model(data())
    local b, lo, lg = m.byKey["Base.Bass"], m.byKey["Base.Lollipop"], m.byKey["Base.Log"]
    -- (a) each bar its own scale
    if not (near(b.scale, 4) and near(lg.scale, 6) and near(lo.scale, 2)) then return false end
    -- (b) a surplus is never red
    if b.tone == "bad" or lg.tone == "bad" then return false end
    -- (c) no countdown for a good only snacked on
    if lo.days ~= nil then return false end
    -- (e) realistic hunger: meals by calories, days from 76's foodDays
    local keepH = EmpireCrewHunger
    EmpireCrewHunger = {meals = function(k) return k / 1100 end}
    local fr = L.model(data({econ = {food = realFood()}})).byKey.food
    EmpireCrewHunger = keepH
    if not (fr and near(fr.meals.avg, 16) and fr.state == "short" and near(fr.days, 1.4)) then return false end
    -- (g) a food never eaten (a harvest) is food by the game's own item type (42.22: isItemType, no getTypeString)
    L.gathered(ben, "farm", "Base.Carrots", 3)
    local mc = L.model(data())
    if not (mc.isFood["Base.Carrots"] == true and mc.byKey["Base.Carrots"] and mc.byKey["Base.Carrots"].group == "food") then
      return false
    end
    -- (f) water: 76's one figure is the row's a day, today the litres drunk, and never a row that comes in free
    local mw = L.model(data({econ = {food = {avg = 5, today = 5, stock = 40}, water = {perDay = 24, today = 7.5,
      realistic = true, crew = 12, read = true, stockL = 60, daysLeft = 2.5}}}))
    local w = mw.water
    if not (w and near(w.dayL, 24) and near(w.todayL, 7.5) and near(w.parts[1].v, 24)) then return false end
    for _, r in ipairs(mw.free) do if r.key == "water" then return false end end
    return true
  end)
  return ok2 and res == true
end
expect("K the probe passes on the real source", probe(SRC) == true)
local MUTANTS = {
  {"(g) a food kind read with 42.22's missing getTypeString (King's log 2 Dec 2026: 'tried to call nil')",
   "f = ItemType ~= nil and ItemType.FOOD ~= nil and si:isItemType(ItemType.FOOD) == true",
   "local ts = nil; pcall(function() ts = si:getTypeString() end); f = ts == \"Food\""},
  {"(a) a bar scaled to the largest good", "    row.scale = math.max(row.inD, row.outD)\n",
   "    row.scale = math.max(row.inD, row.outD)\n    L._big = math.max(L._big or 0, row.scale)\n    row.scale = L._big\n"},
  {"(b) a surplus shown red", 'L.TONE = { up = "ok",', 'L.TONE = { up = "bad",'},
  {"(c) days left on a good only snacked on", "    if not uses then days = nil end\n", ""},
  {"(d) a delivery booked twice", "        if (DEPTH[key] or 0) == 0 and not mp() then", "        if not mp() then"},
  {"(d2) a second install wraps again", "    if w and tbl[field] == w then return true end", ""},
  {"(e) realistic hunger: the food's days from the pieces, not 76's foodDays", "local days = real.days", "local days = row.days"},
  {"(e2) realistic hunger: 76's meal count, not the calories", "meals = { avg = meals(f.kcalAvg) or num(f.avg)",
   "meals = { avg = num(f.avg)"},
  {"(f) the water row's a day from the books, not 76's one figure", "local dayL = num(w.perDay) or per(", "local dayL = nil or per("},
  {"(f2) the water row's today what was carried, not drunk", "local todayL = num(w.today) or", "local todayL = (xt and freeOf(xt)) or"},
  {"(f3) water back under what comes in free", 'if ft ~= "?" and ft ~= "water" and', 'if ft ~= "?" and'},
}
for _, mu in ipairs(MUTANTS) do
  local a, b2 = SRC:find(mu[2], 1, true)
  if not a then expect("K mutation '" .. mu[1] .. "' applies", false)
  else
    local m = SRC:sub(1, a - 1) .. mu[3] .. SRC:sub(b2 + 1)
    expect("K mutation '" .. mu[1] .. "' is caught", probe(m) == false)
  end
end

realprint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then os.exit(1) end
