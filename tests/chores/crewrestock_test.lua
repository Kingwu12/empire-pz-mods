-- Mock test for 69_CrewRestock.lua and the trade-worker step of 63_CrewAutoJobs.lua (30 Nov 2026, night): workers on a
-- standing order get their crate restocked from base storage, take a base job when their trade has nothing to do, and
-- go back to their bench when it has work again.
-- NPC Crew is a stand-in with the signatures of the installed mod (3.14.93.1): Production.CrateOf(brain) -> container,
-- Plan, GetStationType, RecipeByName(st, name), StockOf(site, fullType, z) -> have, unsure, BatchOf(r, q), InputMode(r,
-- key), KeyTypes(key), ToolFor(body, crate, key), StationTier, BodyOf, IsBoilLine, MILK_KEY, PickNext(z, brain) -> r | nil,
-- reason, SetAuto(z, on) -> ok, msg; Storage.PieceOK(it, mode), UsableTool, MoveItem(from, to, it) -> ok, RoomFor(c, chr,
-- it), AddressOf(c) -> {x, y, z, idx}, BinKey, ParseKey, ResolveBin, BinsFor(site) -> {key}, ClaimedBins(x, y, z) -> roles,
-- Data(site), IsHeatContainer(ctype), IsTroughObject(o); Haul.FindSite(z, 60); Interact.OrderFish(z, sk).
-- Empire's storage list (EmpireSortAll.storage.list) is a stand-in returning rows {c, kind}.
-- Run: NODE_PATH=$HOME/node_modules node tests/chores/runner.js EmpireQoL/42/media/lua/client/69_CrewRestock.lua \
--          tests/chores/crewrestock_test.lua EmpireQoL/42/media/lua/client/63_CrewAutoJobs.lua
local lines = {}
local realprint = print
function print(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end; lines[#lines + 1] = table.concat(t, " ") end
local function lastLine(pat) for i = #lines, 1, -1 do if lines[i]:find(pat, 1, true) then return lines[i] end end return nil end
local function linesWith(pat) local k = 0; for i = 1, #lines do if lines[i]:find(pat, 1, true) then k = k + 1 end end return k end
local n, fails = 0, 0
local function expect(name, c) n = n + 1; if c then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name) end end
local halos = {}
HaloTextHelper = {addTextWithArrow = function(_, m, _, _, col) halos[#halos + 1] = {msg = m, col = col} end,
  getColorRed = function() return "red" end, getColorGreen = function() return "green" end}
local function lastHalo() return halos[#halos] or {msg = "", col = nil} end
function instanceof(o, cls) return type(o) == "table" and (o.cls == cls or (o.isa ~= nil and o.isa[cls] == true)) end
function isClient() return false end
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

-- ---- items and containers ----
local function list(t) return {size = function() return #t end, get = function(_, i) return t[i + 1] end} end
local function key(x, y, z, idx) return string.format("%d:%d:%d:%d", x, y, z or 0, idx or 1) end
local world = {}
local function item(ft, o) o = o or {}
  local it = {ft = ft, fresh = o.fresh ~= false, whole = o.whole ~= false, fav = o.fav == true, usable = o.usable ~= false}
  function it:getFullType() return self.ft end
  function it:isFavorite() return self.fav end
  return it end
local function cont(ctype, x, y, o) o = o or {}
  local c = {ctype = ctype, x = x, y = y, z = 0, items = {}, cap = o.cap or 50, parent = o.parent or {cls = "IsoObject"}, bag = o.bag}
  function c:getItems() return list(self.items) end
  function c:getType() return self.ctype end
  function c:getParent() return self.parent end
  function c:getContainingItem() return self.bag end
  function c:contains(it) for _, v in ipairs(self.items) do if v == it then return true end end return false end
  if x then world[key(x, y, 0, 1)] = c end
  return c end
local function fill(c, ft, k, o) for _ = 1, k do c.items[#c.items + 1] = item(ft, o) end return c end
local function count(c, ft) local k = 0; for _, it in ipairs(c.items) do if it.ft == ft then k = k + 1 end end return k end

-- ---- Empire's storage list ----
local rows = {}
EmpireSortAll = {storage = {list = function(player) return rows end}}
local function row(c, kind) rows[#rows + 1] = {c = c, kind = kind or "general"}; return c end

-- ---- crew bases ----
local theSite
local function site(x, y, o)
  local s = {x = x, y = y, z = 0, zone = {parts = {{x1 = x - 10, y1 = y - 10, x2 = x + 10, y2 = y + 10}}, z = 0}, storage = {}, bins = {}}
  for k, v in pairs(o or {}) do s[k] = v end
  theSite = s
  return s
end

-- ---- crew ----
local crew = {}
local function npc(name, o)
  o = o or {}
  local b = {fullname = name, npcUid = "uid-" .. name, program = {name = o.prog or "NPCWork"}, st = o.st, skills = o.skills or {},
    prodAuto = o.auto ~= false, prodCrate = o.crate, prodPlan = o.plan or {}, workstation = {x = 101, y = 100, z = 0},
    jobBack = o.jobBack and {name = o.jobBack} or nil, tradeSlots = o.slots}
  local z = {brain = b, site = o.site, atBase = o.atBase ~= false, inv = cont("none", nil, nil, {parent = {cls = "IsoZombie"}})}
  function z:getX() return 100 end function z:getY() return 100 end function z:getZ() return 0 end
  function z:getVehicle() return o.vehicle end
  crew[#crew + 1] = {brain = b, zombie = z, away = o.away == true}
  return b, z
end

-- ---- NPC Crew stand-in ----
local calls, stock, refuse = {}, {}, {}
local function call(z, what) calls[#calls + 1] = z.brain.fullname .. ":" .. what end
local function called(what) for _, c in ipairs(calls) do if c == what then return true end end return false end
local function setProg(z, name) z.brain.program = {name = name} end
local TOOLS = {["@hammer"] = {"Base.Hammer", "Base.BallPeenHammer"}}
local Prod = {MILK_KEY = "@milk", Recipes = {
  hunting = {
    {name = "Smoked Jerky", output = "Base.BeefJerky", outCount = 3, inputs = {["Base.Steak"] = 2, ["Base.Salt"] = 1}},
    {name = "Smash Bones", output = "Base.SmallAnimalBone", outCount = 2, inputs = {["Base.AnimalBone;Base.LargeAnimalBone"] = 1},
     tools = {"@hammer"}},
    {name = "Milk Cure", output = "Base.Cheese", outCount = 1, inputs = {["@milk"] = 1}},
  },
  science = {
    {name = "Painkillers", output = "Base.Pills", outCount = 2, inputs = {["Base.Disinfectant"] = 2}},
    {name = "Antibiotics", output = "Base.Antibiotics", outCount = 1, inputs = {["Base.Disinfectant"] = 1}},
    {name = "Gunpowder Batch", output = "Base.GunPowder", outCount = 2, inputs = {["Base.Charcoal"] = 1}},
  },
}}
local St
function Prod.GetStationType(b) return b.st end
function Prod.Plan(b) if type(b.prodPlan) ~= "table" then b.prodPlan = {} end return b.prodPlan end
function Prod.RecipeByName(st, name) for _, r in ipairs(Prod.Recipes[st] or {}) do if r.name == name then return r end end return nil end
function Prod.CrateOf(b) if b.crateGone then return nil, "gone" end local c = world[b.prodCrate or ""]; if c then return c, "ok" end return nil, "none" end
function Prod.StockOf(s, ft, z) return stock[ft] or 0, false end
function Prod.BatchOf(r, q) return math.max(1, math.ceil((r.outCount or 1) * (q or 1))) end
function Prod.InputMode(r, k) return "whole" end
function Prod.KeyTypes(k) if TOOLS[k] then return TOOLS[k] end local t = {}; for p in k:gmatch("[^;]+") do t[#t + 1] = p end return t end
function Prod.StationTier(b) return 1 end
function Prod.BodyOf(b) return nil end
function Prod.IsBoilLine(nm) return nm == "__boil" end
function Prod.ToolFor(body, crate, k)
  local ok = {}; for _, t in ipairs(Prod.KeyTypes(k)) do ok[t] = true end
  for _, c in ipairs({crate, body and body.inv}) do
    for _, it in ipairs(c and c.items or {}) do if ok[it.ft] and St.UsableTool(it) then return it end end
  end
  return nil end
local function canMake(crate, r, z)
  for k, need in pairs(r.inputs) do
    if k == "@milk" then return false end
    local have, set = 0, {}
    for _, t in ipairs(Prod.KeyTypes(k)) do set[t] = true end
    for _, it in ipairs(crate.items) do if set[it.ft] and St.PieceOK(it, "whole") then have = have + 1 end end
    if have < need then return false end
  end
  for _, k in ipairs(r.tools or {}) do if not Prod.ToolFor(z, crate, k) then return false end end
  return true
end
local pickCalls = 0
function Prod.PickNext(z, b)
  pickCalls = pickCalls + 1
  if b.workPause then return nil, b.workPause end      -- 75_CrewWork's gate (wrapPick): "workdone", "workhungry" ...
  local plan = Prod.Plan(b)
  if #plan == 0 then return nil, "noplan" end
  local crate, outstanding = Prod.CrateOf(b), false
  for _, e in ipairs(plan) do
    local r = Prod.RecipeByName(b.st, e.name)
    if r and (stock[r.output] or 0) < e.target then
      outstanding = true
      if crate and canMake(crate, r, z) then return r, e, stock[r.output] or 0, e.target end
    end
  end
  if outstanding then return nil, "nomats" end
  return nil, "done"
end
local refuseAuto = nil
function Prod.SetAuto(z, on) call(z, "SetAuto")
  if refuseAuto then return false, refuseAuto end
  z.brain.prodAuto = true; setProg(z, "NPCWork"); return true, "On it" end
function Prod.OutputMintable(ft) return true end

local moveMode = nil
St = {
  PieceOK = function(it, mode) if mode == "whole" then return it.fresh and it.whole end return it.fresh end,
  UsableTool = function(it) return it.usable and not it.fav end,
  MoveItem = function(from, to, it)
    if moveMode == "refuse" then return false, "declined" end
    if moveMode == "error" then error("move broke") end
    for i, v in ipairs(from.items) do if v == it then table.remove(from.items, i); to.items[#to.items + 1] = it; return true, "counted" end end
    return false, "declined" end,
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
    for k, v in pairs(d.manual or {}) do claims[k] = "bin" end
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
local I = {
  SetOrder = function(z, p) call(z, "SetOrder " .. p); setProg(z, p) end,
  OrderFish = function(z, sk) call(z, "OrderFish"); if refuse.fish then return false end z.brain.fishSite = sk; setProg(z, "NPCFish"); return true end,
}
BanditsNPC = {
  TRANSIENT_PROGRAMS = {NPCRoutine = true, NPCDowned = true},
  MayCommand = function(z) return z.brain.notMine ~= true end,
  AtBase = function(z) return z.site, (z.site ~= nil and z.atBase) end,
  ResolvedProgram = function(b) local nm = b.program and b.program.name
    if nm and BanditsNPC.TRANSIENT_PROGRAMS[nm] then return (b.jobBack and b.jobBack.name) or nm end return nm end,
  HoldsPost = function(b) return false, BanditsNPC.ResolvedProgram(b) end,
  Base = {Zone = function(s) return s.zone end},
  Zones = {ZLevels = function() return {0} end, Contains = function(zone, x, y, z)
    if (z or 0) ~= (zone.z or 0) then return false end
    for _, p in ipairs(zone.parts) do if x >= p.x1 and x < p.x2 + 1 and y >= p.y1 and y < p.y2 + 1 then return true end end
    return false end},
  BeaconRegistry = {KeyFor = function(x, y, z) return x .. "," .. y .. "," .. (z or 0) end,
    Sites = function() local t = {}; if theSite then t[theSite.x .. "," .. theSite.y .. ",0"] = theSite end; return t end},
  Squad = {Collect = function() local out = {}
    for _, e in ipairs(crew) do out[#out + 1] = {brain = e.brain, zombie = (not e.away) and e.zombie or nil, away = e.away, name = e.brain.fullname} end
    return out end},
  Schedule = {IsOn = function() return false end},
  Routine = {MidJob = function(b) return b.midJob == true end},
  Interact = I, Production = Prod, Storage = St,
  Haul = {FindSite = function(z, r) return z.site end},
  Skills = {Level = function(b, k) return b.skills[k] or 0 end},
  Persistence = {RecordSoon = function() end},
  Fishing = {ZoneOf = function(s) return s.fishZone end},
}
BanditBrain = {Get = function(z) return z and z.brain end}

-- (2 Dec 2026, King: "jobs stay put") 63 moves a bench worker to a base job only while the base is short of what that
-- job makes: food by 76's food days (stand-in below). Sections run with food for 2 days unless they set FOOD_DAYS.
local FOOD_DAYS = 2
EmpireCrewEconomy = {economy = function() return {food = {daysLeft = FOOD_DAYS}} end}
local function reset()
  FOOD_DAYS = 2
  crew, calls, stock, refuse, rows, world, halos, lines = {}, {}, {}, {}, {}, {}, {}, {}
  refuseAuto, moveMode, pickCalls = nil, nil, 0
  md.EmpireCrewJobs = {}
end
local function prog(b) return b.program and b.program.name end
local HUNTER_PLAN = {{name = "Smoked Jerky", target = 12}, {name = "Smash Bones", target = 8}}

assert(load(SRC, "69_CrewRestock"))()
assert(load(SRC2, "63_CrewAutoJobs"))()
local R, J = EmpireCrewRestock, EmpireCrewJobs
expect("loads: restock ready with NPC Crew, crew jobs still registers one hourly pass", R.ready() == true and #hourFns == 1)

-- 1. the live save's hunter: nomats, empty crate, steaks in the kitchen fridge -> restocked, she keeps working
reset()
local S = site(100, 100, {fishZone = {kind = "fish"}, bins = {{key = key(108, 100, 0, 1)}}})
local crate = cont("crate", 103, 100)
local fridge = row(cont("fridge", 105, 100), "fridge")
fill(fridge, "Base.Steak", 7); fill(fridge, "Base.Steak", 1, {fresh = false}); fill(fridge, "Base.Steak", 1, {whole = false})
fill(fridge, "Base.AnimalBone", 4)
local bin = fill(cont("crate", 108, 100), "Base.Salt", 5)          -- a labelled crew bin, not in Empire's list
fill(bin, "Base.Hammer", 1, {fav = true}); fill(bin, "Base.BallPeenHammer", 1)
local hana, hanaZ = npc("Hana", {st = "hunting", crate = key(103, 100, 0, 1), site = S, skills = {fishing = 9},
  plan = {HUNTER_PLAN[1], HUNTER_PLAN[2], {name = "Milk Cure", target = 2}}})
expect("before: the hunter is on 'no materials'", select(2, Prod.PickNext(hanaZ, hana)) == "nomats")
fireHour()
expect("restock: 3 batches of jerky = 6 fresh whole steaks, the spoiled and the half-eaten stay in the fridge",
  count(crate, "Base.Steak") == 6 and count(fridge, "Base.Steak") == 3)
expect("restock: 3 salt from the crew bin (NPC Crew's bin list), 2 left", count(crate, "Base.Salt") == 3 and count(bin, "Base.Salt") == 2)
expect("restock: bones for 3 of the 4 batches still needed (target 8, 2 a batch, capped at 3)", count(crate, "Base.AnimalBone") == 3)
expect("restock: one usable hammer, never the favourite", count(crate, "Base.BallPeenHammer") == 1 and count(crate, "Base.Hammer") == 0)
expect("restock: the milk line (from an animal) is skipped", #crate.items == 13)
expect("she has work again: stays at her bench, no base job", prog(hana) == "NPCWork" and not called("Hana:OrderFish"))
expect("one console line for her, naming what came", linesWith("Hana") == 1
  and lastLine("Crew jobs: Hana: restocked the crate: 3 Salt, 6 Steak, 3 AnimalBone, 1 BallPeenHammer") ~= nil)
expect("hourly restock is quiet: no halo", #halos == 0)
lines = {}
fireHour()
expect("next hour: the crate already holds 3 batches, nothing more is taken", #crate.items == 13 and count(fridge, "Base.Steak") == 3
  and linesWith("Hana") == 0)
stock["Base.BeefJerky"] = 12; stock["Base.SmallAnimalBone"] = 8; stock["Base.Cheese"] = 2
crate.items = {}
fireHour()
expect("lines met: nothing restocked (inputs only for lines below target)", #crate.items == 0)

-- 2. nothing is ever taken from crates, compost, the player, bags, stoves, troughs, favourites, outside the base
reset()
S = site(100, 100, {fishZone = {kind = "fish"}, storage = {intake = key(90, 100, 0, 1), dungCrate = key(91, 100, 0, 1),
  manual = {[key(92, 100, 0, 1)] = false}, orders = {[key(93, 100, 0, 1)] = true}}, benchCrate = key(94, 100, 0, 1)})
crate = cont("crate", 103, 100)
local forbidden = {
  row(cont("crate", 110, 100)),                                         -- Ivy's ingredient crate
  row(cont("crate", 107, 103)),                                         -- a parked trade's crate of someone away
  row(cont("crate", 90, 100)),                                          -- the collection crate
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
for _, c in ipairs(forbidden) do fill(c, "Base.Steak", 4); fill(c, "Base.Salt", 2) end
local favBox = row(fill(fill(cont("crate", 99, 100), "Base.Steak", 4, {fav = true}), "Base.Salt", 2, {fav = true}))
local hunt2, hunt2Z = npc("Hana", {st = "hunting", crate = key(103, 100, 0, 1), plan = {{name = "Smoked Jerky", target = 12}}, site = S})
npc("Ivy", {st = "science", crate = key(110, 100, 0, 1), plan = {{name = "Painkillers", target = 8}}, site = S, prog = "NPCGuard"})
npc("Ada", {st = "cooking", site = S, away = true, prog = "NPCCompanion", slots = {cooking = {prodCrate = key(107, 103, 0, 1)}}})
fireHour()
local untouched = true
for _, c in ipairs(forbidden) do if count(c, "Base.Steak") ~= 4 or count(c, "Base.Salt") ~= 2 then untouched = false end end
expect("forbidden places: every one keeps its steaks and salt, her crate stays empty", untouched and #crate.items == 0
  and count(favBox, "Base.Steak") == 4)
expect("nomats with nothing to restock: she takes a base job (fishing), her bench stays hers",
  prog(hunt2) == "NPCFish" and hunt2.prodCrate == key(103, 100, 0, 1) and hunt2.workstation ~= nil and #hunt2.prodPlan == 1)
expect("the move is saved as ours", type(md.EmpireCrewJobs.moved) == "table" and md.EmpireCrewJobs.moved["uid-Hana"] ~= nil
  and md.EmpireCrewJobs.moved["uid-Hana"].prog == "NPCFish")
expect("console: why she moved and when she comes back", lastLine("Hana -> fishing (trade: no materials for the standing order"
  .. " in base storage, back to the bench when they come)") ~= nil)
-- steaks and salt arrive in a plain box: restocked, back to her bench in the same pass, one line
local box = row(fill(fill(cont("crate", 104, 104), "Base.Steak", 10), "Base.Salt", 5))
lines = {}
fireHour()
expect("inputs arrive: restocked from the plain box only", count(crate, "Base.Steak") == 6 and count(box, "Base.Steak") == 4
  and count(forbidden[1], "Base.Steak") == 4)
expect("inputs arrive: back to her bench through SetAuto, our record dropped", prog(hunt2) == "NPCWork" and called("Hana:SetAuto")
  and md.EmpireCrewJobs.moved["uid-Hana"] == nil)
expect("one console line: back + what came", linesWith("Hana") == 1
  and lastLine("Hana -> back to hunting (Smoked Jerky is below its target); restocked the crate: 3 Salt, 6 Steak") ~= nil)
expect("halo names her", lastHalo().msg == "Crew auto jobs: Hana back to hunting")

-- 3. capped by the crate's room
reset()
S = site(100, 100)
crate = cont("crate", 103, 100, {cap = 4})
fridge = row(fill(fill(cont("fridge", 105, 100), "Base.Steak", 10), "Base.Salt", 5), "fridge")
npc("Hana", {st = "hunting", crate = key(103, 100, 0, 1), plan = {{name = "Smoked Jerky", target = 12}}, site = S})
fireHour()
expect("crate room: never past it (4 of 9 wanted)", #crate.items == 4 and count(fridge, "Base.Steak") + count(fridge, "Base.Salt") == 11)
expect("crate room: whole batches first (2 salt + 2 steak, not 3 salt + 1 steak), said in her line",
  lastLine("Hana: restocked the crate: 2 Salt, 2 Steak (crate full)") ~= nil)

-- 4. the live save's scientist: target met -> fishing; back when the stock drops (inputs fetched on the way)
reset()
S = site(100, 100, {fishZone = {kind = "fish"}})
crate = cont("crate", 103, 100)
fridge = row(fill(cont("fridge", 105, 100), "Base.Disinfectant", 6), "fridge")
stock["Base.Pills"] = 8
local sia, siaZ = npc("Sia", {st = "science", crate = key(103, 100, 0, 1), plan = {{name = "Painkillers", target = 8}}, site = S})
fireHour()
expect("done: nothing restocked for a met line", #crate.items == 0 and count(fridge, "Base.Disinfectant") == 6)
expect("done: she fishes, bench, crate, lines and Auto kept", prog(sia) == "NPCFish" and sia.prodAuto == true
  and sia.prodCrate == key(103, 100, 0, 1) and sia.prodPlan[1].target == 8)
expect("done: console says why", lastLine("Sia -> fishing (trade: standing order met, back to the bench when stock drops)") ~= nil)
calls = {}
fireHour()
expect("still met next hour: she keeps fishing, no calls", prog(sia) == "NPCFish" and #calls == 0)
stock["Base.Pills"] = 5
siaZ.brain.program = {name = "NPCRoutine"}; sia.jobBack = {name = "NPCFish"}          -- eating when the stock drops
fireHour()
expect("eating: not moved back yet", prog(sia) == "NPCRoutine" and not called("Sia:SetAuto"))
sia.program = {name = "NPCFish"}
fireHour()
expect("stock dropped: 2 batches of inputs fetched (8 - 5 = 3 pills, 2 a batch)", count(crate, "Base.Disinfectant") == 4)
expect("stock dropped: back at her bench, record gone", prog(sia) == "NPCWork" and md.EmpireCrewJobs.moved["uid-Sia"] == nil)

-- 5. someone the player put on a job by hand is never moved back; nor someone we moved whose job he changed
reset()
S = site(100, 100, {fishZone = {kind = "fish"}})
local hcrate = fill(cont("crate", 103, 100), "Base.Disinfectant", 4)
fridge = row(fill(cont("fridge", 105, 100), "Base.Disinfectant", 6), "fridge")
local hal = npc("Hal", {st = "science", crate = key(103, 100, 0, 1), plan = {{name = "Painkillers", target = 8}}, site = S, prog = "NPCFarm"})
local mo, moZ = npc("Mo", {st = "science", crate = key(104, 100, 0, 1), plan = {{name = "Antibiotics", target = 4}}, site = S, prog = "NPCFarm"})
fill(cont("crate", 104, 100), "Base.Disinfectant", 2)
md.EmpireCrewJobs.moved = {["uid-Mo"] = {prog = "NPCFish", sk = "100,100,0"}}   -- we sent Mo fishing; he put her on the farm
fireHour()
expect("hand-assigned: her trade has work, she stays on the farm, untouched", prog(hal) == "NPCFarm" and not called("Hal:SetAuto")
  and count(hcrate, "Base.Disinfectant") == 4 and count(fridge, "Base.Disinfectant") == 6)
expect("job changed by the player: our record dropped, not moved back", prog(mo) == "NPCFarm" and not called("Mo:SetAuto")
  and md.EmpireCrewJobs.moved["uid-Mo"] == nil)
local gone = md.EmpireCrewJobs
gone.moved["uid-Nobody"] = {prog = "NPCFish"}
fireHour()
expect("a record of someone no longer in the crew is dropped", gone.moved["uid-Nobody"] == nil)

-- 6. guards: mid-batch, delivering, in a car, not hers to command -> never moved; no base job free -> stays at the bench
reset()
S = site(100, 100, {fishZone = {kind = "fish"}})
stock["Base.Pills"] = 8
local function sci(name, x, o) o = o or {}; cont("crate", x, 100)
  o.st, o.crate, o.plan, o.site = "science", key(x, 100, 0, 1), {{name = "Painkillers", target = 8}}, S
  return npc(name, o) end
local b1 = sci("Bea", 103); b1.prodJob = {name = "Painkillers"}
local b2 = sci("Cat", 104); b2.prodDrop = "Base.Pills"
local b3 = sci("Dot", 105, {vehicle = {}})
local b4 = sci("Eve", 106); b4.notMine = true
local b5 = sci("Fen", 107); b5.midJob = true
fireHour()
expect("guards: mid-batch, delivering, in a car, not ours, mid-errand all stay at work",
  prog(b1) == "NPCWork" and prog(b2) == "NPCWork" and prog(b3) == "NPCWork" and prog(b4) == "NPCWork" and prog(b5) == "NPCWork"
  and #calls == 0)
reset()
S = site(100, 100)
cont("crate", 103, 100)
stock["Base.Pills"] = 8
local gil = npc("Gil", {st = "science", crate = key(103, 100, 0, 1), plan = {{name = "Painkillers", target = 8}}, site = S})
J.run(PL, false)
expect("no base job free: she stays at her bench and the console says why", prog(gil) == "NPCWork"
  and lastLine("Gil: stays at the bench, the standing order is met; draw a fishing zone") ~= nil)

-- 7. failure paths
reset()
S = site(100, 100, {fishZone = {kind = "fish"}})
cont("crate", 103, 100)
stock["Base.Pills"] = 8
local kit = npc("Kit", {st = "science", crate = key(103, 100, 0, 1), plan = {{name = "Painkillers", target = 8}}, site = S})
refuse.fish = true
fireHour()
expect("NPC Crew refuses the base job: she stays at her bench, nothing saved", prog(kit) == "NPCWork"
  and (md.EmpireCrewJobs.moved or {})["uid-Kit"] == nil and lastLine("Kit: NPC Crew refused fishing") ~= nil and linesWith("Kit") == 1)
refuse.fish = nil
fireHour()
expect("refusal gone next hour: she fishes", prog(kit) == "NPCFish")
stock["Base.Pills"] = 0
fill(world[key(103, 100, 0, 1)], "Base.Disinfectant", 2)
refuseAuto = "Pick their workstation first (Job tab, Select)."
fireHour()
expect("NPC Crew refuses to send her back: she keeps fishing, our claim ends, said why", prog(kit) == "NPCFish"
  and md.EmpireCrewJobs.moved["uid-Kit"] == nil
  and lastLine("Kit: NPC Crew didn't send the worker back to the bench (Pick their workstation first (Job tab, Select).)") ~= nil)
refuseAuto = nil

reset()
S = site(100, 100, {fishZone = {kind = "fish"}})
crate = cont("crate", 103, 100)
fridge = row(fill(fill(cont("fridge", 105, 100), "Base.Steak", 6), "Base.Salt", 3), "fridge")
local lee = npc("Lee", {st = "hunting", crate = key(103, 100, 0, 1), plan = {{name = "Smoked Jerky", target = 12}}, site = S})
moveMode = "refuse"
fireHour()
expect("NPC Crew's move declines: nothing lost, nothing duplicated", #crate.items == 0 and #fridge.items == 9)
moveMode = "error"
lines = {}
J.run(PL, false)
expect("NPC Crew's move throws: caught, said once", #crate.items == 0 and linesWith("move error") == 1)
moveMode = nil
lee.crateGone = true
J.run(PL, false)
expect("her crate isn't loaded: nothing moved", #crate.items == 0)
lee.crateGone = nil
local savedMove = St.MoveItem
St.MoveItem = nil
expect("without NPC Crew's item move: restock not ready", R.ready() == false)
local okRun = pcall(J.run, PL, false)
expect("without it: the jobs pass still runs, nothing moved", okRun and #crate.items == 0)
St.MoveItem = savedMove
local savedPick = Prod.PickNext
Prod.PickNext = nil
crate.items = {}
calls = {}
lee.program = {name = "NPCWork"}
md.EmpireCrewJobs.moved = {}
fireHour()
expect("without PickNext: restock still works, nobody is moved off a bench", #crate.items == 9 and prog(lee) == "NPCWork" and #calls == 0)
Prod.PickNext = savedPick
local savedR = EmpireCrewRestock
EmpireCrewRestock = nil
crate.items = {}
okRun = pcall(J.run, PL, false)
expect("without 69 loaded: the jobs pass runs, no restock", okRun and #crate.items == 0)
EmpireCrewRestock = savedR
local savedB = BanditsNPC
BanditsNPC = nil
expect("without NPC Crew: restock not ready, fill says so", R.ready() == false and select(3, R.fill(R.newPass(PL, {}), {}, {}, {}, "k"))
  == "NPC Crew isn't ready")
BanditsNPC = savedB

-- 8. food and medicine lines are stocked deeper than other goods
local lines8 = J.defaultLines({P = Prod}, {pass = {}}, "science", 1)
local got8 = {}
for _, l in ipairs(lines8) do got8[#got8 + 1] = l.name .. "=" .. l.target end
expect("targets: painkillers 8 batches (16), antibiotics 8 (8), gunpowder 4 (8)",
  table.concat(got8, ",") == "Painkillers=16,Antibiotics=8,Gunpowder Batch=8")

-- 9. (1 Dec 2026) crew work days: a work line (no inputs) is never restocked; too hungry -> she stays at her bench (NPC
--    Crew's routine feeds her). (2 Dec 2026, King: "i dont like how jobs keeps switching") points spent or work days off
--    -> she stays at her bench too (a rest, she works again tomorrow), never a base job; short of materials -> a base
--    job only while the base is short of what it makes
reset()
S = site(100, 100, {fishZone = {kind = "fish"}})
crate = cont("crate", 103, 100)
fridge = row(fill(cont("fridge", 105, 100), "Base.Disinfectant", 6), "fridge")
Prod.Recipes.science[#Prod.Recipes.science + 1] = {name = "Painkillers (work)", output = "Base.Pills", outCount = 2, inputs = {}}
local wen, wenZ = npc("Wen", {st = "science", crate = key(103, 100, 0, 1), plan = {{name = "Painkillers (work)", target = 20}}, site = S})
wen.workPause = "workhungry"
fireHour()
expect("work line: nothing carried to her crate for a line with no inputs", #crate.items == 0 and count(fridge, "Base.Disinfectant") == 6)
expect("too hungry: she stays at her bench", prog(wen) == "NPCWork" and not called("Wen:OrderFish"))
wen.workPause = "workdone"
fireHour()
expect("points spent, food short: she stays at her bench, not moved, nothing saved; bench, crate and lines kept",
  prog(wen) == "NPCWork" and not called("Wen:OrderFish") and (md.EmpireCrewJobs.moved or {})["uid-Wen"] == nil
  and wen.prodAuto == true and wen.prodCrate == key(103, 100, 0, 1) and wen.prodPlan[1].target == 20)
expect("points spent: console says why",
  lastLine("Wen: stays at the bench, work points for today are spent, back to work tomorrow") ~= nil)
wen.workPause = "workoff"
fireHour()
expect("work days off: she stays at her bench too, and the console says why", prog(wen) == "NPCWork"
  and not called("Wen:OrderFish") and lastLine("Wen: stays at the bench, crew work days are off, back to work when they are on") ~= nil)
wen.workPause = nil
fireHour()
expect("next day, points back: at her bench", prog(wen) == "NPCWork")
-- crew pipelines: base storage short of what her lines take and no fallback left -> a base job until materials come
wen.workPause = "workshort"
fireHour()
expect("short of materials: she takes a base job, and the console says why", prog(wen) == "NPCFish"
  and lastLine("Wen -> fishing (trade: short of materials for the trade, back to the bench when they come)") ~= nil)
wen.workPause = nil
fireHour()
expect("materials back: back at her bench", prog(wen) == "NPCWork")
FOOD_DAYS = 41
wen.workPause = "workshort"
fireHour()
expect("short of materials, food for 41 days: she stays at her bench, and the console says why", prog(wen) == "NPCWork"
  and lastLine("Wen: stays at the bench, short of materials for the trade; no job here needs more hands (food lasts 41 days)") ~= nil)
wen.workPause = nil
table.remove(Prod.Recipes.science)

-- 10. (2 Dec 2026) King's log: base storage was read three times a game hour, each in one frame; this file's read (the
--     sorter's list, a fresh sweep of the base, then every item) ran inside 63's hourly pass. Now it takes 75_CrewWork's
--     read of the crew base (stand-in: storeOf returns a read built from the boxes; taken(bc, type) is how 75 hears a
--     type was taken out) and never calls the sorter's list. Same restock as section 1.
local function readOf(s, conts)
  local bc = {key = "100,100,0", list = {}, byType = {}, zone = s.zone, reads = 0, refs = 0}
  for _, c in ipairs(conts) do
    local src = {c = c, key = key(c.x, c.y, 0, 1), x = c.x, y = c.y, z = 0}
    bc.list[#bc.list + 1] = src
    for _, it in ipairs(c.items) do
      bc.reads, bc.refs = bc.reads + 1, bc.refs + 1
      local e = bc.byType[it.ft] or {n = 0, items = 0, refs = {}}
      bc.byType[it.ft] = e
      e.n, e.items = e.n + 1, e.items + 1
      e.refs[#e.refs + 1] = {s = src, it = it}
    end
  end
  return bc
end
local function sharedScene()
  reset()
  local s = site(100, 100, {fishZone = {kind = "fish"}, bins = {{key = key(108, 100, 0, 1)}}})
  local cr = cont("crate", 103, 100)
  local fr = cont("fridge", 105, 100)
  fill(fr, "Base.Steak", 7); fill(fr, "Base.Steak", 1, {fresh = false}); fill(fr, "Base.Steak", 1, {whole = false})
  fill(fr, "Base.AnimalBone", 4)
  local bn = fill(cont("crate", 108, 100), "Base.Salt", 5)
  fill(bn, "Base.Hammer", 1, {fav = true}); fill(bn, "Base.BallPeenHammer", 1)
  local far = fill(cont("fridge", 140, 100), "Base.Steak", 9)            -- outside the base zone: never taken from
  local listCalls, took, asked, r = 0, {}, 0, {}
  local bc = readOf(s, {fr, bn, far, cr})                                  -- her own crate is in 75's list too
  local savedList = EmpireSortAll.storage.list
  EmpireSortAll.storage.list = function(pl) listCalls = listCalls + 1; return rows end
  EmpireCrewWork = {storeOf = function(st) asked = asked + 1; if r.noRead then return nil end return bc end,
    taken = function(b, ft) took[ft] = (took[ft] or 0) + 1 end}
  local hn = npc("Hana", {st = "hunting", crate = key(103, 100, 0, 1), site = s, skills = {fishing = 9},
    plan = {HUNTER_PLAN[1], HUNTER_PLAN[2], {name = "Milk Cure", target = 2}}})
  fireHour()
  r.same = count(cr, "Base.Steak") == 6 and count(fr, "Base.Steak") == 3 and count(cr, "Base.Salt") == 3
    and count(cr, "Base.AnimalBone") == 3 and count(cr, "Base.BallPeenHammer") == 1 and count(cr, "Base.Hammer") == 0
    and #cr.items == 13 and count(far, "Base.Steak") == 9
  r.line = lastLine("Crew jobs: Hana: restocked the crate: 3 Salt, 6 Steak, 3 AnimalBone, 1 BallPeenHammer") ~= nil
  r.noList = listCalls == 0
  r.took = took["Base.Steak"] == 1 and took["Base.Salt"] == 1 and took["Base.AnimalBone"] == 1
    and took["Base.BallPeenHammer"] == 1
  r.info = "items " .. #cr.items .. " list " .. listCalls .. " took " .. tostring(took["Base.Steak"])
  -- the base's steaks used up, her crate emptied: the 9 in the fridge outside the base zone stay where they are
  for i = #fr.items, 1, -1 do if fr.items[i].ft == "Base.Steak" then table.remove(fr.items, i) end end
  cr.items = {}
  bc = readOf(s, {fr, bn, far, cr})
  fireHour()
  r.zone = count(far, "Base.Steak") == 9 and asked >= 2
  -- no read of the base since loading: this file's own read, as before (the sorter's list, once)
  r.noRead, listCalls = true, 0
  fill(fr, "Base.Steak", 6)
  cr.items, md.EmpireCrewJobs, hn.program = {}, {}, {name = "NPCWork"}   -- back at her bench, short again
  fireHour()
  r.fallback = listCalls == 1
  EmpireSortAll.storage.list = savedList
  EmpireCrewWork = nil
  return r
end
local sh = sharedScene()

expect("75's read: the same restock as from the sorter's list (6 steak, 3 salt, 3 bones, the plain hammer)", sh.same)
expect("75's read: the same console line", sh.line)
expect("75's read: the sorter's list never called (no second read of the base)", sh.noList)
expect("75's read: each type taken out told to 75 once (it checks those against the boxes)", sh.took)
expect("75's read: a box outside the base zone in 75's list is never taken from", sh.zone)
expect("75's read: no read of the base since loading, its own read as before", sh.fallback)
local function reload(src69)
  EmpireCrewRestock = nil
  assert(load(src69, "69_CrewRestock"))()
  R = EmpireCrewRestock
end
local SMU = {
  {"69 reads storage itself again", "    bs = sharedStore(rp, site)\n    if bs then", "    bs = nil\n    if bs then",
    function(x) return x.noList end},
  {"75 not told what was taken", "            for ft in pairs(bs.took) do pcall(W.taken, bs.bc, ft) end\n", "",
    function(x) return x.took end},
  {"boxes outside the base zone taken from", "            if inside and listed then", "            if listed then",
    function(x) return x.zone end},
}
for _, mu in ipairs(SMU) do
  local a, b = SRC:find(mu[2], 1, true)
  local ok = a ~= nil and SRC:find(mu[2], b + 1, true) == nil
  expect("mutation '" .. mu[1] .. "' applies", ok)
  if ok then
    reload(SRC:sub(1, a - 1) .. mu[3] .. SRC:sub(b + 1))
    local okR, x = pcall(sharedScene)
    expect("mutation '" .. mu[1] .. "' caught", not (okR and mu[4](x)))
  end
end
reload(SRC)

-- 11. (2 Dec 2026, King: "fisher had so many people go into it... even with 50 days of food left") jobs stay put
local function sci2(name, x, o)
  o = o or {}
  cont("crate", x, 100)
  o.st, o.crate, o.site = "science", key(x, 100, 0, 1), o.site or theSite
  o.plan = o.plan or {{name = "Painkillers", target = 8}}
  return npc(name, o)
end
-- standing order met (done) and no materials (nomats), food for 41 days: both stay at the bench, one line each
local function stayScene()
  reset()
  FOOD_DAYS = 41
  site(100, 100, {fishZone = {kind = "fish"}})
  stock["Base.Pills"] = 8
  local una = sci2("Una", 103)
  local vi = sci2("Vi", 104, {plan = {{name = "Antibiotics", target = 4}}})
  J.run(PL, false)
  return {
    stay = prog(una) == "NPCWork" and prog(vi) == "NPCWork" and not called("Una:OrderFish") and not called("Vi:OrderFish")
      and (function() for _ in pairs(md.EmpireCrewJobs.moved or {}) do return false end return true end)(),
    line = lastLine("Una: stays at the bench, the standing order is met; no job here needs more hands (food lasts 41 days)") ~= nil
      and lastLine("Vi: stays at the bench, no materials for the standing order in base storage; no job here needs more hands (food lasts 41 days)") ~= nil,
  }
end
-- borrowed at 2 days of food (standing order met), food rises to 10 days (no bounce), then 41: back at her bench
local function backScene(outside)
  reset()
  site(100, 100, {fishZone = {kind = "fish"}})
  stock["Base.Pills"] = 8
  local nm = outside and "Xyla" or "Yara"
  local w, wZ = sci2(nm, 103)
  fireHour()
  local r = {fished = prog(w) == "NPCFish" and (md.EmpireCrewJobs.moved or {})["uid-" .. nm] ~= nil}
  if outside then wZ.atBase = false end          -- at a fishing spot past the base area's edge
  FOOD_DAYS = 10
  calls = {}
  fireHour()
  r.band = prog(w) == "NPCFish" and #calls == 0
  FOOD_DAYS = 41
  fireHour()
  r.back = prog(w) == "NPCWork" and called(nm .. ":SetAuto") and (md.EmpireCrewJobs.moved or {})["uid-" .. nm] == nil
  r.line = lastLine(nm .. " -> back to science (food lasts 41 days, nobody more is needed on food)") ~= nil
  return r
end
-- moved by the old rule on spent work points (King's save: Savannah, Wyatt), food for 41 days: back at her bench
local function oldScene()
  reset()
  FOOD_DAYS = 41
  site(100, 100, {fishZone = {kind = "fish"}})
  local sav = sci2("Sav", 103, {prog = "NPCFish"})
  sav.fishSite, sav.workPause = "100,100,0", "workdone"
  md.EmpireCrewJobs.moved = {["uid-Sav"] = {prog = "NPCFish", sk = "100,100,0"}}
  fireHour()
  return {back = prog(sav) == "NPCWork" and md.EmpireCrewJobs.moved["uid-Sav"] == nil}
end
-- points spent with food short: never moved (King's console: Wyatt "-> forester", then "-> fishing", the same day)
local function restScene()
  reset()
  site(100, 100, {fishZone = {kind = "fish"}})
  local zed = sci2("Zed", 103)
  zed.workPause = "workdone"
  fireHour()
  fireHour()
  return {stay = prog(zed) == "NPCWork" and not called("Zed:OrderFish") and (md.EmpireCrewJobs.moved or {})["uid-Zed"] == nil}
end
local st = stayScene()
expect("food for 41 days: standing order met or no materials, she stays at her bench, nothing saved", st.stay)
expect("food for 41 days: one plain line each says why", st.line)
local bk = backScene(false)
expect("food for 2 days, standing order met: she helps on food (fishing), her move saved", bk.fished)
expect("food back up to 10 days: she keeps fishing (no bouncing back and forth)", bk.band)
expect("food for 41 days: back at her bench through SetAuto, our record gone", bk.back)
expect("food for 41 days: the console says why she went back", bk.line)
local bo = backScene(true)
expect("outside the base area (a fishing spot past its edge): checked at her record's base, back at her bench",
  bo.fished and bo.band and bo.back)
local od = oldScene()
expect("moved by the old rule on spent points: back at her bench once food is plenty", od.back)
local rs = restScene()
expect("points spent, food short: never moved over two passes", rs.stay)
local function load63(src)
  for i = #hourFns, 1, -1 do hourFns[i] = nil end
  EmpireCrewJobs = nil
  assert(load(src, "63_CrewAutoJobs"))()
  J = EmpireCrewJobs
end
local JMU = {
  {"points spent moves her again (the old rule)",
    "    workdone = { keep = true, stay = \"work points for today are spent, back to work tomorrow\" },",
    "    workdone = { move = \"done for today (work points spent), back to the bench tomorrow\", stay = \"work points for today are spent\" },",
    restScene, function(x) return x.stay end},
  {"a bench worker goes fishing with food plenty", "            cap = (d ~= nil and d < foodLine(\"FOOD_WARN\")) and max or 0",
    "            cap = max", stayScene, function(x) return x.stay end},
  {"a borrowed worker stays on the base job while her bench has nothing to make",
    "                if not (r or boilWanted(a, b)) then why = noNeed(pass, rec.prog) end\n", "",
    function() return backScene(false) end, function(x) return x.back end},
  {"the old workdone record never comes back",
    "                if not (r or boilWanted(a, b)) then why = noNeed(pass, rec.prog) end\n", "",
    oldScene, function(x) return x.back end},
  {"back at FOOD_WARN days (bouncing)", "        if d ~= nil and d < foodLine(\"FOOD_PLENTY\") then return nil end",
    "        if d ~= nil and d < foodLine(\"FOOD_WARN\") then return nil end", function() return backScene(false) end,
    function(x) return x.band end},
  {"outside the base area: never checked", "        if not site and type(rec) == \"table\" and prog == rec.prog",
    "        if false and not site and type(rec) == \"table\" and prog == rec.prog", function() return backScene(true) end,
    function(x) return x.back end},
}
for _, mu in ipairs(JMU) do
  local a, b = SRC2:find(mu[2], 1, true)
  local ok = a ~= nil and SRC2:find(mu[2], b + 1, true) == nil
  expect("mutation '" .. mu[1] .. "' applies", ok)
  if ok then
    load63(SRC2:sub(1, a - 1) .. mu[3] .. SRC2:sub(b + 1))
    local okR, x = pcall(mu[4])
    expect("mutation '" .. mu[1] .. "' caught", not (okR and mu[5](x)))
  end
end
load63(SRC2)

realprint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then os.exit(1) end
