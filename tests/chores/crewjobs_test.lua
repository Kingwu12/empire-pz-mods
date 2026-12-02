-- Mock test for 63_CrewAutoJobs.lua (30 Nov 2026): "Give the crew jobs" and the hourly automatic pass.
-- NPC Crew is a stand-in with the signatures of the installed mod (3.14.93.1): Squad.Collect -> {brain, zombie, away},
-- AtBase(z) -> site, ok, HoldsPost/ResolvedProgram, MayCommand, Schedule.IsOn, Routine.MidJob, Interact.HandoverBusy,
-- Interact.OrderHaul(z) -> true | nil, OrderFarm/OrderLivestock(z, sk, nil, true) -> ok, code, OrderFish(z, sk) -> bool,
-- ForestAssign(z, sk, slot, fid) -> ok, code + SetOrder(z, "NPCForest"), WaterAssign(z, sk, lid) -> ok, code + OrderWater,
-- Production.GetStationType / StationAtSpot / AssignStationAt(player, z, brain, st, p) (starts the crate cursor when she
-- has no crate, like NPC Crew's NeedsCrate) / EnsureCrate / Plan / SetPlanTarget / SetAuto(z, true) -> ok, msg /
-- Recipes / OutputMintable / StationTier / BenchOwner / IsValidStationObject, Skills.Level, Persistence.RecordSoon;
-- (1 Dec 2026) Production.SwitchTrade(z, Bandit.Expertise[name]) -> true | false, why (Production.lua:6855) for assignOne,
-- and a stand-in EmpireCrewWork (75_CrewWork: isOn, isWorkLine, preferred, keepOf) for the work-line defaults.
-- Run: NODE_PATH=$HOME/node_modules node tests/chores/runner.js EmpireQoL/42/media/lua/client/63_CrewAutoJobs.lua \
--          tests/chores/crewjobs_test.lua
local lines = {}
local realprint = print
function print(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end; lines[#lines + 1] = table.concat(t, " ") end
local function lastLine(pat) for i = #lines, 1, -1 do if lines[i]:find(pat, 1, true) then return lines[i] end end return nil end
local n, fails = 0, 0
local function expect(name, c, detail) n = n + 1; if c then realprint("PASS " .. name) else fails = fails + 1
  realprint("FAIL " .. name .. (detail ~= nil and (" -- " .. tostring(detail)) or "")) end end
local halos = {}
HaloTextHelper = {addTextWithArrow = function(_, m, _, _, col) halos[#halos + 1] = {msg = m, col = col} end,
  getColorRed = function() return "red" end, getColorGreen = function() return "green" end}
local function lastHalo() return halos[#halos] or {msg = "", col = nil} end
function instanceof(o, cls) return type(o) == "table" and o.cls == cls end
local mp = false
function isClient() return mp end

-- ---- save data, events ----
local md = {}
ModData = {getOrCreate = function(k) md[k] = md[k] or {}; return md[k] end}
local hourFns = {}
Events = {EveryHours = {Add = function(fn) hourFns[#hourFns + 1] = fn end}}
local function fireHour() for _, fn in ipairs(hourFns) do fn() end end

-- ---- the player, item scripts, the base index ----
local P = {}
function P:getPlayerNum() return 0 end
function P:getPrimaryHandItem() return nil end
function P:getSecondaryHandItem() return nil end
function getSpecificPlayer() return P end
function getPlayerHotbar() return {attachedItems = {}} end
local SCRIPTS = {["Base.Pistol"] = {ranged = true, round = "Base.Bullets9mm"}, ["Base.Plank"] = {ranged = false}}
function getScriptManager() return {FindItem = function(_, ft) local s = SCRIPTS[ft]; if not s then return nil end
  return {isRanged = function() return s.ranged == true end, getAmmoType = function() return s.round end} end} end
EmpireBaseCache = {get = function() return {byType = {["Base.Pistol"] = {count = 1}, ["Base.Plank"] = {count = 9}}} end}

-- ---- the world: squares and their objects ----
local function list(t) return {size = function() return #t end, get = function(_, i) return t[i + 1] end} end
local squares = {}
local function tk(x, y, z) return x .. "," .. y .. "," .. (z or 0) end
local function obj(o) o = o or {}
  function o:hasModData() return self.md ~= nil end
  function o:getModData() self.md = self.md or {}; return self.md end
  return o end
local function put(x, y, z, o) local k = tk(x, y, z); squares[k] = squares[k] or {}; table.insert(squares[k], o); return o end
local scanned = 0
function getCell() return {getGridSquare = function(_, x, y, z) scanned = scanned + 1; local l = squares[tk(x, y, z)]
  if not l then return nil end return {getObjects = function() return list(l) end} end} end

-- ---- crew bases ----
local sitesByKey = {}
local function site(x, y, o)
  local s = {x = x, y = y, z = 0, zone = {parts = {{x1 = x - 10, y1 = y - 10, x2 = x + 10, y2 = y + 10}}, z = 0, kind = "base"}}
  for k, v in pairs(o or {}) do s[k] = v end
  sitesByKey[tk(x, y, 0)] = s
  return s
end
local FULL = {storage = {intake = "bin:100,90,0"}, bins = {{key = "b1"}}, fields = {{fid = "F1", no = 1}}, crops = {F1 = "carrots"},
  animals = {{lead = 1}}, fishZone = {kind = "fish"}, forest = {forest = {{fid = "T1"}}}, wlists = {{lid = "W1", d = {{x = 1}}}}}
local function only(keys) local o = {}; for _, k in ipairs(keys) do o[k] = FULL[k] end; return o end

-- ---- crew ----
local crew = {}
local function npc(name, o)
  o = o or {}
  local b = {fullname = name, npcUid = name, recruited = true, program = {name = o.prog or "NPCCompanion"},
    skills = o.skills or {}, trade = o.trade, weapons = o.weapons, workstation = o.ws, fishSite = o.fishSite,
    jobBack = o.jobBack and {name = o.jobBack} or nil, schedule = o.sched and {enabled = true} or nil, tradeSlots = o.slots}
  local z = {brain = b, site = o.site, atBase = o.atBase ~= false}
  function z:getX() return 100 end function z:getY() return 100 end function z:getZ() return 0 end
  function z:getVehicle() return o.vehicle end
  crew[#crew + 1] = {brain = b, zombie = z, away = o.away == true}
  return b, z
end

-- ---- NPC Crew stand-in ----
local calls, recorded, refuse, cursorCalls, crates = {}, {}, {}, 0, {}
local function setProg(z, name) z.brain.program = {name = name} end
local function call(z, what) calls[#calls + 1] = z.brain.fullname .. ":" .. what end
local function refused(z, job)
  local r = refuse[z.brain.fullname .. "|" .. job] or refuse["*|" .. job]
  if r == "error" then error("boom") end
  return r
end
local I = {
  SetOrder = function(z, prog) call(z, "SetOrder " .. prog); z.brain.schedule = nil; setProg(z, prog) end,
  OrderHaul = function(z) call(z, "OrderHaul"); if refused(z, "haul") then return nil end
    z.brain.haulSiteKey = tk(z.site.x, z.site.y, 0); setProg(z, "NPCHaul"); return true end,
  OrderFarm = function(z, sk, fid, all) call(z, "OrderFarm"); local r = refused(z, "farm"); if r then return false, r end
    z.brain.farm = {v = 1, s = sk, all = all == true, z = {}}; setProg(z, "NPCFarm"); return true, "ok" end,
  OrderLivestock = function(z, sk, zk, all) call(z, "OrderLivestock"); local r = refused(z, "livestock"); if r then return false, r end
    z.brain.livestock = {v = 1, s = sk, all = all == true, z = {}}; setProg(z, "NPCLivestock"); return true, "ok" end,
  OrderFish = function(z, sk) call(z, "OrderFish"); if refused(z, "fish") then return false end
    z.brain.fishSite = sk; setProg(z, "NPCFish"); return true end,
  ForestAssign = function(z, sk, slot, fid) call(z, "ForestAssign " .. slot .. " " .. tostring(fid))
    z.brain.forester = z.brain.forester or {v = 1, s = sk, f = false, c = false}; z.brain.forester[slot] = fid; return true, "ok" end,
  WaterAssign = function(z, sk, lid) call(z, "WaterAssign " .. tostring(lid)); z.brain.wcarrier = {v = 1, s = sk, l = lid}; return true, "ok" end,
  OrderWater = function(z) call(z, "OrderWater"); setProg(z, "NPCWater"); return true end,
  HandoverBusy = function(z, b) return b.handover == true end,
  RoundNameFor = function(spec) return type(spec) == "table" and spec.round or nil end,
}
local TRADE_ST = {Reloader = "reloading", Cook = "cooking"}
local function stationObjAt(p, st)
  for _, o in ipairs(squares[tk(p.x, p.y, p.z)] or {}) do
    if (o.md and o.md.npcWorkstation == st) or (st == "cooking" and o.cls == "IsoStove") then return o end
  end
  return nil
end
local Prod = {Recipes = {
  reloading = {
    {name = "9mm Rounds", output = "Base.Bullets9mm", outCount = 10, minTier = 1},
    {name = ".38 Special", output = "Base.Bullets38", outCount = 8, minTier = 1},
    {name = "Shotgun Shells", output = "Base.ShotgunShells", outCount = 6, minTier = 2},
    {name = "Bulk 9mm", output = "Base.Bullets9mm", outCount = 30, minTier = 3},
    {name = "5.56 NATO", output = "SWMG.556", outCount = 6, minTier = 2},
    {name = ".308 Winchester", output = "SWMG.308", outCount = 6, minTier = 3},
  },
  cooking = {
    {name = "Missing Dish", output = "Base.Missing", outCount = 2, minTier = 1},
    {name = "Vegetable Stew", output = "Base.StewBowl", outCount = 1, minTier = 1},
    {name = "Big Cookout", output = "Base.StewBowl", outCount = 3, minTier = 2},
    {name = "Canned Veg", output = "Base.CannedCarrots", outCount = 1, minTier = 2},
    {name = "Fried Fish", output = "Base.FishFried", outCount = 2, minTier = 1},
    {name = "Boiled Eggs", output = "Base.EggBoiled", outCount = 3, minTier = 1},
    {name = "Roast Chicken", output = "Base.Chicken", outCount = 4, minTier = 1},
  },
}}
function Prod.GetStationType(b) return TRADE_ST[b.trade or ""] end
function Prod.IsValidStationObject(o, st) return (o.md ~= nil and o.md.npcWorkstation == st) or (st == "cooking" and o.cls == "IsoStove") end
function Prod.StationAtSpot(b, st) if type(b.workstation) ~= "table" then return nil end return stationObjAt(b.workstation, st) end
function Prod.StationTier(b) local st = Prod.GetStationType(b); local o = st and Prod.StationAtSpot(b, st); if not o then return nil end
  return (o.md and o.md.npcWorkstationTier) or 1 end
function Prod.BeginPlaceSupplyCrate() cursorCalls = cursorCalls + 1 end
function Prod.AssignStationAt(player, z, b, st, p)
  if not (player and b and p) then return false end
  call(z, "AssignStationAt " .. tk(p.x, p.y, p.z))
  local o = stationObjAt(p, st); if o then o:getModData().npcWorkstation = st end
  b.workstation = {x = p.x, y = p.y, z = p.z}
  if type(b.prodCrate) ~= "string" then Prod.BeginPlaceSupplyCrate(z) end   -- NPC Crew: NeedsCrate -> the placing cursor
  return true
end
function Prod.EnsureCrate(z, b) if type(b.prodCrate) == "string" then return b.prodCrate end
  local k = b.workstation and crates[tk(b.workstation.x, b.workstation.y, b.workstation.z)]; if k then b.prodCrate = k end; return k end
function Prod.Plan(b) if type(b.prodPlan) ~= "table" then b.prodPlan = {} end return b.prodPlan end
function Prod.SetPlanTarget(z, name, target) local plan = Prod.Plan(z.brain); if #plan >= 6 then return false end
  plan[#plan + 1] = {name = name, target = target}; return true end
function Prod.SetAuto(z, on) local b = z.brain; call(z, "SetAuto")
  if #Prod.Plan(b) == 0 then return false, "Add a recipe with a target first." end
  Prod.EnsureCrate(z, b); if type(b.prodCrate) ~= "string" then return false, "Assign an ingredient crate first" end
  b.prodAuto = true; setProg(z, "NPCWork"); return true, "On it" end
function Prod.OutputMintable(ft) return ft ~= "Base.Missing" end
local function sameWs(ws, x, y, zz) return type(ws) == "table" and ws.x == x and ws.y == y and (ws.z or 0) == (zz or 0) end
function Prod.BenchOwner(z, x, y, zz) for _, e in ipairs(crew) do
  if e.zombie ~= z then
    if sameWs(e.brain.workstation, x, y, zz) then return e.brain.fullname end
    for _, sl in pairs(e.brain.tradeSlots or {}) do if sameWs(sl.workstation, x, y, zz) then return e.brain.fullname end end
  end end return nil end
local released = {}
function Prod.ReleaseBench(x, y, zz, keepId)   -- NPC Crew 5857: everybody but keepId lets go, live field and parked slots
  released[#released + 1] = tk(x, y, zz) .. " keep " .. tostring(keepId)
  for _, e in ipairs(crew) do if e.brain.npcUid ~= keepId then
    if sameWs(e.brain.workstation, x, y, zz) then e.brain.workstation = nil; e.brain.prodCrate = nil; e.brain.prodAuto = false end
    for _, sl in pairs(e.brain.tradeSlots or {}) do
      if sameWs(sl.workstation, x, y, zz) then sl.workstation = nil; sl.prodCrate = nil; sl.prodAuto = false end end
  end end
  return 1
end
BanditUtils = {GetCharacterID = function(z) return z.brain.npcUid end}
local origCursor = Prod.BeginPlaceSupplyCrate

local haulOn = true
BanditsNPC = {
  TRANSIENT_PROGRAMS = {NPCRoutine = true, NPCDowned = true, NPCAnimPlay = true},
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
  BeaconRegistry = {KeyFor = function(x, y, z) return tk(x, y, z) end},
  Squad = {Collect = function(filter) local out = {}
    for _, e in ipairs(crew) do if not filter or filter(e.brain) then
      out[#out + 1] = {brain = e.brain, zombie = (not e.away) and e.zombie or nil, away = e.away, name = e.brain.fullname} end end
    return out end},
  Schedule = {IsOn = function(z) return z.brain.schedule ~= nil and z.brain.schedule.enabled == true end},
  Routine = {MidJob = function(b) return b.midJob == true end},
  Interact = I, Production = Prod,
  Skills = {Level = function(b, k) return b.skills[k] or 0 end},
  Persistence = {RecordSoon = function(z, why) recorded[#recorded + 1] = z.brain.fullname .. ":" .. why end},
  Haul = {Enabled = function() return haulOn end},
  Storage = {Data = function(s) return s.storage or {} end, BinsFor = function(s) return s.bins or {} end},
  FarmerEnabled = function() return true end, KeeperEnabled = function() return true end,
  Farm = {Fields = function(s) return s.fields or {} end,
    Rule = function(sk, fid, key) local s = sitesByKey[sk]; return (key == "crop" and s and s.crops and s.crops[fid]) or false end},
  Livestock = {ZonesOfSite = function(s) return s.animals or {} end},
  Fishing = {ZoneOf = function(s) return s.fishZone end},
  ForestZones = {KIND_PLANT = "forest", KIND_CLEAR = "fclear", Known = function() return true end,
    ZonesOf = function(s, kind) return (s.forest or {})[kind] or {} end},
  WaterLists = {Known = function() return true end, Lists = function(s) return s.wlists or {} end},
}
BanditBrain = {Get = function(z) return z and z.brain end}

local function reset()
  crew, squares, sitesByKey, calls, recorded, refuse, crates = {}, {}, {}, {}, {}, {}, {}
  halos, lines, cursorCalls, scanned = {}, {}, 0, 0
end
local function prog(b) return b.program and b.program.name end
local function planNames(b) local t = {}; for _, l in ipairs(b.prodPlan or {}) do t[#t + 1] = l.name .. "=" .. l.target end; return table.concat(t, ",") end
local function called(what) for _, c in ipairs(calls) do if c == what then return true end end return false end
local function idxOf(what) for i, c in ipairs(calls) do if c == what then return i end end return 0 end

assert(load(SRC, "63_CrewAutoJobs"))()
local M = EmpireCrewJobs
expect("loads: menu global, hourly pass registered, ready with NPC Crew", type(EmpireQoL_CrewAutoJobs) == "function"
  and #hourFns == 1 and M.ready() == true)
expect("automatic mode is on by default", M.isAuto() == true)
-- (1 Dec 2026) King: "why do we need sorter? ... we dont need sorter beacuse of our empire sort". The shipped default is
-- no sorter (section 13). Sections 1-11 run with one sorter allowed, so the sorter door stays tested if it is turned on.
local SHIPPED_SORTERS = M.cfg.MAX_SORTERS
M.cfg.MAX_SORTERS = 1
-- (2 Dec 2026, King: "jobs stay put") a second one on a food job only while food runs short (76's food days). Sections
-- 1-16 run with food for 2 days, so doubling up stays tested; section 17 runs food plenty and food days not known.
local FOOD_DAYS = 2
EmpireCrewEconomy = {economy = function() return {food = {daysLeft = FOOD_DAYS}} end}

-- 1. her own trade: free bench in the base -> bench, crate, standing order, Auto, in that order
reset()
local S = site(100, 100)
put(103, 100, 0, obj({md = {npcWorkstation = "reloading", npcWorkstationTier = 2, npcWorkstationGroup = "g1"}}))
put(104, 100, 0, obj({md = {npcWorkstation = "reloading", npcWorkstationTier = 2, npcWorkstationGroup = "g1", npcWorkstationPrimary = true}}))
crates[tk(104, 100, 0)] = "bin:105,100,0"
local sam, samZ = npc("Sam", {trade = "Reloader", site = S, skills = {fishing = 9}})
local ben = npc("Ben", {prog = "NPCGuard", site = S, weapons = {primary = {round = "SWMG.556"}}})
S.fishZone = {kind = "fish"}
local out = EmpireQoL_CrewAutoJobs(P)
expect("trade: one bench per built bench, assigned at its primary piece", sam.workstation ~= nil and sam.workstation.x == 104
  and called("Sam:AssignStationAt 104,100,0") and not called("Sam:AssignStationAt 103,100,0"))
expect("trade: crate found in the base", sam.prodCrate == "bin:105,100,0")
expect("trade: NPC Crew's crate cursor held back and put back", cursorCalls == 0 and Prod.BeginPlaceSupplyCrate == origCursor)
expect("reloader: only calibres guns around fire (crew 5.56, base pistol 9mm), tier 2, one line per round",
  planNames(sam) == "9mm Rounds=40,5.56 NATO=24")
expect("trade: Auto switched on last, she works", sam.prodAuto == true and prog(sam) == "NPCWork"
  and idxOf("Sam:SetAuto") > idxOf("Sam:AssignStationAt 104,100,0"))
expect("trade first: the best fisher works her bench, not the fishing zone", not called("Sam:OrderFish"))
expect("a crew member on a job (guard) is not touched", prog(ben) == "NPCGuard" and #calls == 2)
expect("summary halo names who got what", lastHalo().msg == "Crew jobs: Sam reloading" and lastHalo().col == "green")
expect("console line for her", lastLine("Crew jobs: Sam -> reloading (reloading bench at 104,100,0, 2 standing-order lines)") ~= nil)
expect("her save record is refreshed", recorded[1] == "Sam:empirejobs")
expect("result lists her", out and #out.given == 1 and out.given[1].name == "Sam")
local planBefore = planNames(sam)
calls = {}
EmpireQoL_CrewAutoJobs(P)
expect("second click changes nothing (she is on a job now)", #calls == 0 and planNames(sam) == planBefore
  and lastHalo().msg == "No free crew in a crew base area")

-- 2. a cook takes a stove; her lines are tier 1, one per product, makeable items only
reset()
S = site(100, 100)
local stove = put(98, 100, 0, obj({cls = "IsoStove"}))
crates[tk(98, 100, 0)] = "stove:98,100,0"
local cara = npc("Cara", {trade = "Cook", site = S, prog = "NPCRelax"})
EmpireQoL_CrewAutoJobs(P)
expect("cook: the stove becomes her cooking station", cara.workstation and cara.workstation.x == 98 and prog(cara) == "NPCWork"
  and stove.md and stove.md.npcWorkstation == "cooking")
expect("cook: three tier-1 lines, one per product, no unmakeable item, food stocked 8 batches deep",
  planNames(cara) == "Vegetable Stew=8,Fried Fish=16,Boiled Eggs=24")

-- 2b. (30 Nov 2026) her own stove lies outside the crew area: say where and how to fix it, never "another base"
reset()
S = site(100, 100)
put(300, 300, 0, obj({cls = "IsoStove"}))
local lucy = npc("Lucy", {trade = "Cook", site = S, prog = "NPCRelax", ws = {x = 300, y = 300, z = 0}})
EmpireQoL_CrewAutoJobs(P)
local why = lastLine("Lucy") or ""
expect("cook: her stove outside the crew area is named with its tile and the fix, then she takes reserve", prog(lucy) == "NPCGuard"
  and why:find("the cooking station at 300,300,0 is outside the crew's base area", 1, true) ~= nil
  and why:find("Base > Add this area to the base", 1, true) ~= nil and why:find("another base", 1, true) == nil)

-- 3. base jobs go to the best skill for each
reset()
S = site(100, 100, only({"storage", "bins", "fields", "crops", "animals", "fishZone"}))
local ann = npc("Ann", {site = S, skills = {hauling = 5}})
local bob = npc("Bob", {site = S, skills = {farming = 6}, prog = "NPCRelax"})
local cid = npc("Cid", {site = S, skills = {animalcare = 4}, prog = "NPCStay"})
local dee = npc("Dee", {site = S, skills = {fishing = 7}})
out = EmpireQoL_CrewAutoJobs(P)
expect("sorter: best hauler", prog(ann) == "NPCHaul" and ann.haulSiteKey == "100,100,0")
expect("farmer: best farmer, all fields of this base", prog(bob) == "NPCFarm" and bob.farm.all == true and bob.farm.s == "100,100,0")
expect("animal keeper: best at animal care, all zones", prog(cid) == "NPCLivestock" and cid.livestock.all == true)
expect("fisher: best fisher, this base", prog(dee) == "NPCFish" and dee.fishSite == "100,100,0")
expect("halo: three names then +1 more", lastHalo().msg:find("+1 more", 1, true) ~= nil and #out.given == 4)

-- 4. every job gets one worker before any gets a second
reset()
S = site(100, 100, only({"fields", "crops", "fishZone"}))
local xan = npc("Xan", {site = S, skills = {fishing = 9}})
local yul = npc("Yul", {site = S, skills = {fishing = 8}})
local zed = npc("Zed", {site = S, skills = {fishing = 7}})
EmpireQoL_CrewAutoJobs(P)
expect("one per job first: best fisher fishes, next one farms, third doubles up on fishing",
  prog(xan) == "NPCFish" and prog(yul) == "NPCFarm" and prog(zed) == "NPCFish")
reset()
S = site(100, 100, only({"storage", "bins"}))
local h1 = npc("Hal", {site = S, skills = {hauling = 3}})
local h2 = npc("Hob", {site = S, skills = {hauling = 2}})
EmpireQoL_CrewAutoJobs(P)
expect("one sorter per base; the other member takes reserve", prog(h1) == "NPCHaul" and prog(h2) == "NPCGuard"
  and lastLine("Hob -> base reserve (standing watch; every job at this base has its crew)") ~= nil)
reset()
S = site(100, 100, only({"fishZone"}))
local f1, f2, f3 = npc("Fia", {site = S}), npc("Fin", {site = S}), npc("Flo", {site = S})
EmpireQoL_CrewAutoJobs(P)
expect("at most two per job; the third takes reserve", prog(f1) == "NPCFish" and prog(f2) == "NPCFish" and prog(f3) == "NPCGuard")

-- 5. crew already on a job are left alone and count as holders
reset()
S = site(100, 100, only({"fields", "crops", "fishZone"}))
local wes = npc("Wes", {site = S, prog = "NPCFish", fishSite = "100,100,0"})
local wil = npc("Wil", {site = S, prog = "NPCWork", trade = "Reloader"})
local val = npc("Val", {site = S, skills = {fishing = 9}})
EmpireQoL_CrewAutoJobs(P)
expect("on a job: the fisher and the worker are untouched", prog(wes) == "NPCFish" and prog(wil) == "NPCWork"
  and not called("Wes:OrderFish") and not called("Wil:SetAuto"))
expect("their job counts: the free one fills the empty job first", prog(val) == "NPCFarm")

-- 6. shift plans, meals, cars, hand-overs: untouched, said why
reset()
S = site(100, 100, only({"fishZone"}))
local sia = npc("Sia", {site = S, prog = "NPCRelax", sched = true})
local eli = npc("Eli", {site = S, prog = "NPCRoutine", jobBack = "NPCRelax"})
local car = npc("Cal", {site = S, vehicle = {}})
local han = npc("Han", {site = S}); han.handover = true
EmpireQoL_CrewAutoJobs(P)
expect("shift plan: untouched", prog(sia) == "NPCRelax" and sia.schedule ~= nil and lastLine("Sia: left alone, on a shift plan") ~= nil)
expect("eating: untouched", prog(eli) == "NPCRoutine" and lastLine("Eli: left alone, busy") ~= nil)
expect("in a car / mid hand-over: untouched", prog(car) == "NPCCompanion" and prog(han) == "NPCCompanion" and #calls == 0)
expect("halo says nobody was free and why", lastHalo().msg == "No free crew: Sia is on a shift plan" and lastHalo().col == "red")

-- 7. nothing possible: they take Base reserve, while the console still says what would give them production work
reset()
S = site(100, 100)
local sam2 = npc("Sam", {trade = "Reloader", site = S})
local kim = npc("Kim", {site = S})
EmpireQoL_CrewAutoJobs(P)
expect("no bench: reserve, still told to build one", prog(sam2) == "NPCGuard"
  and lastLine("Sam -> base reserve (standing watch; build a reloading bench)") ~= nil)
expect("no base jobs: reserve, still says what to set up", prog(kim) == "NPCGuard"
  and lastLine("Kim -> base reserve (standing watch; set a collection crate or draw a farm field)") ~= nil)
expect("halo: both are visibly on reserve", lastHalo().msg:find("Sam base reserve", 1, true) ~= nil
  and lastHalo().msg:find("Kim base reserve", 1, true) ~= nil and lastHalo().col == "green")
reset()
S = site(100, 100, only({"fishZone"}))
put(104, 100, 0, obj({md = {npcWorkstation = "reloading", npcWorkstationTier = 1}}))
local sam3 = npc("Sam", {trade = "Reloader", site = S})
EmpireQoL_CrewAutoJobs(P)
expect("no crate by the bench: no cursor, she takes a base job instead", cursorCalls == 0 and prog(sam3) == "NPCFish"
  and lastLine("Sam -> fishing (trade: put a storage box next to the reloading bench)") ~= nil)
reset()
S = site(100, 100)
put(103, 100, 0, obj({md = {npcWorkstation = "reloading", npcWorkstationGroup = "g1"}}))
put(104, 100, 0, obj({md = {npcWorkstation = "reloading", npcWorkstationGroup = "g1", npcWorkstationPrimary = true}}))
crates[tk(104, 100, 0)] = "bin:105,100,0"
npc("Ada", {trade = "Reloader", site = S, prog = "NPCGuard", ws = {x = 103, y = 100, z = 0}})
local sam4 = npc("Sam", {trade = "Reloader", site = S})
EmpireQoL_CrewAutoJobs(P)
expect("a bench someone has (any tile of it) is not handed out again", sam4.workstation == nil
  and prog(sam4) == "NPCGuard"
  and lastLine("Sam -> base reserve (standing watch; every reloading bench here is taken, build another)") ~= nil)

-- 7b. 1 Dec 2026 (King: "it says no bench found but i literally have all the job stations"): a bench held only by
--     someone's PARKED trade (Lucy the cook still had the mechanic's bench in tradeSlots) is taken over; a live one never
reset()
S = site(100, 100)
put(104, 100, 0, obj({md = {npcWorkstation = "reloading", npcWorkstationTier = 2}}))
crates[tk(104, 100, 0)] = "bin:105,100,0"
local lucy = npc("Lucy", {trade = "Cook", site = S, prog = "NPCGuard", slots = {reloading = {workstation = {x = 104, y = 100, z = 0},
  prodCrate = "bin:105,100,0", prodAuto = false}}})
local sam5 = npc("Sam", {trade = "Reloader", site = S})
released = {}
EmpireQoL_CrewAutoJobs(P)
expect("parked claim: NPC Crew's takeover keeps only her", released[1] == "104,100,0 keep Sam")
expect("parked claim: the bench is hers, Lucy's old slot let go", sam5.workstation ~= nil and sam5.workstation.x == 104
  and lucy.tradeSlots.reloading.workstation == nil and called("Sam:AssignStationAt 104,100,0"))
expect("parked claim: the console says whose it was", lastLine("Sam -> reloading (reloading bench at 104,100,0, taken over from Lucy's old reloading trade") ~= nil)
reset()
S = site(100, 100)
put(104, 100, 0, obj({md = {npcWorkstation = "reloading", npcWorkstationTier = 1}}))
put(110, 100, 0, obj({md = {npcWorkstation = "reloading", npcWorkstationTier = 2}}))
crates[tk(110, 100, 0)] = "bin:111,100,0"
npc("Lucy", {trade = "Cook", site = S, prog = "NPCGuard", slots = {reloading = {workstation = {x = 110, y = 100, z = 0}}}})
local sam6 = npc("Sam", {trade = "Reloader", site = S})
released = {}
EmpireQoL_CrewAutoJobs(P)
expect("a free bench beats a parked one, even of a lower tier: nothing taken over", #released == 0
  and sam6.workstation ~= nil and sam6.workstation.x == 104)
reset()
S = site(100, 100)
put(104, 100, 0, obj({md = {npcWorkstation = "reloading", npcWorkstationTier = 2}}))
npc("Ada", {trade = "Reloader", site = S, prog = "NPCGuard", ws = {x = 104, y = 100, z = 0},
  slots = {cooking = {workstation = {x = 104, y = 100, z = 0}}}})
local sam7 = npc("Sam", {trade = "Reloader", site = S})
released = {}
EmpireQoL_CrewAutoJobs(P)
expect("a bench someone works now is never taken over, even when also parked", #released == 0 and sam7.workstation == nil
  and prog(sam7) == "NPCGuard"
  and lastLine("Sam -> base reserve (standing watch; every reloading bench here is taken, build another)") ~= nil)
reset()
S = site(100, 100)
put(104, 100, 0, obj({md = {npcWorkstation = "reloading", npcWorkstationTier = 2}}))
npc("Lucy", {trade = "Cook", site = S, prog = "NPCGuard", slots = {reloading = {workstation = {x = 104, y = 100, z = 0}}}})
local sam8 = npc("Sam", {trade = "Reloader", site = S})
local savedRel = Prod.ReleaseBench
Prod.ReleaseBench = function() return 0 end   -- NPC Crew lets nobody go
EmpireQoL_CrewAutoJobs(P)
Prod.ReleaseBench = savedRel
local refusedLine = lastLine("Sam -> base reserve") or ""
expect("takeover refused: she gets no bench and the line says who holds it", sam8.workstation == nil
  and prog(sam8) == "NPCGuard"
  and refusedLine:find("the reloading bench at 104,100,0 is still held by Lucy", 1, true) ~= nil
  and refusedLine:find("an old trade", 1, true) ~= nil, refusedLine)

-- 8. hourly: every idle body at a base (relaxing or staying); Follow remains an explicit duty
reset()
S = site(100, 100, FULL)
local fay = npc("Fay", {site = S, prog = "NPCCompanion"})
local stu = npc("Stu", {site = S, prog = "NPCStay"})
local ray = npc("Ray", {site = S, prog = "NPCRelax", skills = {hauling = 4}})
local oli = npc("Oli", {site = S, prog = "NPCRelax", atBase = false})
local fox = npc("Fox", {site = S, prog = "NPCCompanion", atBase = false})
fireHour()
expect("hourly: the one relaxing at base gets a job", prog(ray) == "NPCHaul")
expect("hourly: staying gets a real job; following and away crew are untouched", prog(fay) == "NPCCompanion" and prog(stu) ~= "NPCStay"
  and prog(oli) == "NPCRelax" and prog(fox) == "NPCCompanion")
expect("hourly: quiet halo names both idle workers", lastHalo().msg:find("Stu", 1, true) ~= nil
  and lastHalo().msg:find("Ray", 1, true) ~= nil)
halos = {}
fireHour()
expect("hourly: nothing new, no halo", #halos == 0)
EmpireQoL_CrewAutoJobs(P)
expect("click: followers and staying crew at base get jobs, the follower outside the base does not",
  prog(fay) ~= "NPCCompanion" and prog(stu) ~= "NPCStay" and prog(fox) == "NPCCompanion")

-- 9. automatic mode off: the hourly pass does nothing
reset()
S = site(100, 100, only({"fishZone"}))
local rio = npc("Rio", {site = S, prog = "NPCRelax"})
M.setAuto(false)
fireHour()
expect("auto off: nothing happens", prog(rio) == "NPCRelax" and #calls == 0 and M.isAuto() == false and md.EmpireCrewJobs.auto == false)
M.toggleAuto(P)
expect("toggle: back on with a halo", M.isAuto() == true and lastHalo().msg == "Crew auto jobs: on")
fireHour()
expect("auto on again: the hourly pass works", prog(rio) == "NPCFish")

-- 10. multiplayer: refused with a halo, the hourly pass silent
reset()
S = site(100, 100, only({"fishZone"}))
local mia = npc("Mia", {site = S, prog = "NPCRelax"})
mp = true
local res = EmpireQoL_CrewAutoJobs(P)
expect("MP: click refused with a halo", res == nil and lastHalo().msg == "Crew jobs work in single player only" and prog(mia) == "NPCRelax")
halos = {}
fireHour()
expect("MP: hourly does nothing, says nothing", prog(mia) == "NPCRelax" and #halos == 0)
mp = false

-- 11. NPC Crew refuses (or breaks): reported, the others still get jobs
reset()
S = site(100, 100, only({"storage", "bins", "fields", "crops", "fishZone"}))
local xen = npc("Xen", {site = S, skills = {fishing = 9}})
local yan = npc("Yan", {site = S, skills = {hauling = 5}})
refuse["Xen|fish"] = true
EmpireQoL_CrewAutoJobs(P)
expect("refusal reported", lastLine("Xen: NPC Crew refused fishing (no reason given)") ~= nil)
expect("refusal does not stop others: sorter set, the refused one farms", prog(yan) == "NPCHaul" and prog(xen) == "NPCFarm")
reset()
S = site(100, 100, only({"fields", "crops", "fishZone"}))
local e1, e2 = npc("Ike", {site = S, skills = {fishing = 9}}), npc("Ivy", {site = S, skills = {fishing = 8}})
local e3 = npc("Ian", {site = S, skills = {fishing = 7}})
refuse["*|fish"] = "error"
EmpireQoL_CrewAutoJobs(P)
expect("an NPC Crew error is caught and reported, farming still filled",
  lastLine("Ivy: NPC Crew refused fishing (error") ~= nil and prog(e1) == "NPCFarm" and prog(e2) == "NPCFarm")
expect("after two refusals the job is not offered again this pass", called("Ivy:OrderFish") and not called("Ian:OrderFish"))
reset()
S = site(100, 100, only({"wlists"}))
local wat = npc("Wat", {site = S})
EmpireQoL_CrewAutoJobs(P)
expect("water carrier: list assigned, then sent", called("Wat:WaterAssign W1") and idxOf("Wat:OrderWater") > idxOf("Wat:WaterAssign W1")
  and prog(wat) == "NPCWater")
reset()
S = site(100, 100, only({"forest"}))
local fos = npc("Fos", {site = S})
EmpireQoL_CrewAutoJobs(P)
expect("forester: plant zone assigned, then SetOrder NPCForest", called("Fos:ForestAssign f T1")
  and idxOf("Fos:SetOrder NPCForest") > idxOf("Fos:ForestAssign f T1") and prog(fos) == "NPCForest")

-- 13. (1 Dec 2026) one worker, one job: the Crew economy window's Assign (assignOne) uses the same doors as the pass
reset()
S = site(100, 100, only({"storage", "bins", "fishZone"}))
put(104, 100, 0, obj({md = {npcWorkstation = "reloading", npcWorkstationTier = 2, npcWorkstationGroup = "g1", npcWorkstationPrimary = true}}))
crates[tk(104, 100, 0)] = "bin:105,100,0"
Bandit = {Expertise = {Cook = 1, Reloader = 21, Hunter = 23}}
local switched, switchReply = {}, nil
Prod.SwitchTrade = function(z, id)   -- Production.lua:6855: true, or false + why (the survivor window's profession list)
  switched[#switched + 1] = id
  if switchReply then return false, switchReply end
  for nm, v in pairs(Bandit.Expertise) do if v == id then z.brain.trade = nm end end
  return true
end
local lena, lenaZ = npc("Lena", {trade = "Cook", site = S, prog = "NPCRelax"})
local okA, msgA = M.assignOne(P, lenaZ, "reloading")
expect("assign: a new trade goes through NPC Crew's profession switch first", switched[1] == 21 and lena.trade == "Reloader")
expect("assign: then the bench chain of Give the crew jobs (bench, crate, lines, Auto)", lena.workstation and lena.workstation.x == 104
  and lena.prodCrate == "bin:105,100,0" and lena.prodAuto == true and prog(lena) == "NPCWork" and planNames(lena) == "9mm Rounds=40")
expect("assign: her answer, the console lines and the halo of the pass", okA == true
  and msgA == "Lena -> reloading (reloading bench at 104,100,0, 1 standing-order lines)"
  and lastLine("Crew jobs: Lena: trade changed to reloading (Crew economy window)") ~= nil
  and lastLine("Crew jobs: Lena -> reloading (reloading bench at 104,100,0") ~= nil and lastHalo().msg == "Crew jobs: Lena reloading", msgA)
local kit, kitZ = npc("Kit", {trade = "Cook", site = S})
switchReply = "They are in the middle of a craft -- let them finish first."
calls = {}
okA, msgA = M.assignOne(P, kitZ, "reloading")
expect("assign: NPC Crew's refusal comes back word for word, nothing else touched", okA == false
  and msgA == "Kit: NPC Crew didn't change the trade (They are in the middle of a craft -- let them finish first.)"
  and kit.trade == "Cook" and #calls == 0)
switchReply = nil
okA, msgA = M.assignOne(P, kitZ, "haul")
expect("assign: a base job through the pass's order (sorting)", okA == true and prog(kit) == "NPCHaul" and called("Kit:OrderHaul")
  and msgA:find("Kit -> sorting", 1, true) == 1)
local rex, rexZ = npc("Rex", {trade = "Reloader", site = S})
local nSwitch = #switched
okA, msgA = M.assignOne(P, rexZ, "reloading")
expect("assign: her own trade needs no switch; no free bench is said, not an error", okA == false and #switched == nSwitch
  and msgA:find("Rex: ", 1, true) == 1 and rex.workstation == nil)
local hux, huxZ = npc("Hux", {site = S}); hux.handover = true
okA, msgA = M.assignOne(P, huxZ, "haul")
expect("assign: busy (mid hand-over) is said", okA == false and msgA:find("Hux is ", 1, true) == 1)
local far, farZ = npc("Far", {})
okA, msgA = M.assignOne(P, farZ, "haul")
expect("assign: outside a crew base is said", okA == false and msgA == "Far isn't in a crew base area")
okA, msgA = M.assignOne(P, kitZ, "juggling")
expect("assign: an unknown job is said", okA == false and msgA == "no such job: juggling")
okA, msgA = M.assignOne(P, {brain = nil}, "haul")
expect("assign: an unloaded body is said", okA == false and msgA == "not loaded (too far away)")
Prod.SwitchTrade = nil
okA, msgA = M.assignOne(P, kitZ, "hunting")
expect("assign: no profession switch in NPC Crew: said", okA == false and msgA == "NPC Crew can't change the trade here")
mp = true
okA, msgA = M.assignOne(P, kitZ, "haul")
expect("assign: multiplayer refused", okA == false and msgA == "Crew jobs work in single player only")
mp = false
expect("assign: the window's trade list and words", #M.TRADES == 11 and M.TRADE_WORD.chemistry == "medicine" and M.BENCH_LABEL.reloading ~= nil)
Bandit = nil

-- 14. (1 Dec 2026) crew work days on: work lines first, the preferred calibres (5.56, 7.62x51) first with their keep
--     targets; off: the old lines
local savedRel = Prod.Recipes.reloading
Prod.Recipes.reloading = {}
for _, r in ipairs(savedRel) do Prod.Recipes.reloading[#Prod.Recipes.reloading + 1] = r end
for _, r in ipairs({{name = "9x19mm (Marz)", output = "SWMG.9x19", outCount = 15, minTier = 1},
    {name = "7.62x51mm (Marz)", output = "SWMG.762x51", outCount = 5, minTier = 3},
    {name = "5.56x45mm (Marz)", output = "SWMG.556x45", outCount = 10, minTier = 1}}) do
  Prod.Recipes.reloading[#Prod.Recipes.reloading + 1] = r end
local workOn = true
EmpireCrewWork = {isOn = function() return workOn end, isWorkLine = function(st, name) return name:find("(Marz)", 1, true) ~= nil end,
  preferred = function(st) if st == "reloading" then return {"5.56x45mm (Marz)", "7.62x51mm (Marz)"} end return nil end,
  keepOf = function(st, name) return ({["5.56x45mm (Marz)"] = 200, ["7.62x51mm (Marz)"] = 100})[name] end}
local function benchSetup(tier)
  reset()
  S = site(100, 100)
  put(104, 100, 0, obj({md = {npcWorkstation = "reloading", npcWorkstationTier = tier, npcWorkstationGroup = "g1", npcWorkstationPrimary = true}}))
  crates[tk(104, 100, 0)] = "bin:105,100,0"
end
benchSetup(3)
local pia = npc("Pia", {trade = "Reloader", site = S})
EmpireQoL_CrewAutoJobs(P)
expect("work days on, tier 3: 5.56 then 7.62x51 with their keep targets, then another work line",
  planNames(pia) == "5.56x45mm (Marz)=200,7.62x51mm (Marz)=100,9x19mm (Marz)=60", planNames(pia))
benchSetup(1)
local pim = npc("Pim", {trade = "Reloader", site = S})
EmpireQoL_CrewAutoJobs(P)
expect("work days on, tier 1: no 7.62x51 (it needs the powered press)", planNames(pim) == "5.56x45mm (Marz)=200,9x19mm (Marz)=60", planNames(pim))
workOn = false
benchSetup(3)
local pio = npc("Pio", {trade = "Reloader", site = S})
EmpireQoL_CrewAutoJobs(P)
expect("work days off: the old lines (calibres in use, materials)", planNames(pio) == "9mm Rounds=40", planNames(pio))
EmpireCrewWork = nil
Prod.Recipes.reloading = savedRel

-- 12. NPC Crew missing
local saved = BanditsNPC
BanditsNPC = nil
expect("without NPC Crew: not ready", M.ready() == false)
EmpireQoL_CrewAutoJobs(P)
expect("without NPC Crew: says so", lastHalo().msg == "Crew jobs: NPC Crew isn't running")
BanditsNPC = saved

-- 13. the shipped default: no sorter. Empire Sort keeps the base storage and hands off files the crew's crates into it
M.cfg.MAX_SORTERS = SHIPPED_SORTERS
expect("shipped: no sorters at all", SHIPPED_SORTERS == 0)
reset()
S = site(100, 100, only({"storage", "bins", "fields", "crops"}))
local an2 = npc("Ann", {site = S, skills = {hauling = 9, farming = 1}})
EmpireQoL_CrewAutoJobs(P)
expect("shipped: the best hauler is not made a sorter, she farms", prog(an2) == "NPCFarm" and #(function()
  local c = {}; for _, x in ipairs(calls) do if x == "Ann|OrderHaul" or tostring(x):find("OrderHaul", 1, true) then c[#c + 1] = x end end
  return c end)() == 0)
reset()
S = site(100, 100, FULL)
local ra2 = npc("Ray", {site = S, prog = "NPCRelax", skills = {hauling = 4}})
fireHour()
expect("shipped: hourly gives the relaxing one a real job, never sorting", prog(ra2) ~= "NPCHaul" and prog(ra2) ~= "NPCRelax"
  and not tostring(lastHalo().msg):find("sorting", 1, true), prog(ra2))
reset()
S = site(100, 100, only({"storage", "bins"}))
local h3 = npc("Hal", {site = S, skills = {hauling = 3}})
EmpireQoL_CrewAutoJobs(P)
expect("shipped: a base with only storage gives no sorting job", prog(h3) ~= "NPCHaul")

-- 15. (1 Dec 2026) a forester with nowhere to work: the refusal names trees to clear, and its button opens the Crew
--     economy window's Work areas tab on Clear trees (that member first in its worker pick), never a planting draw
reset()
S = site(100, 100, only({"storage", "bins"}))
local fay, fayZ = npc("Fay", {site = S})
local okF, msgF, actF = M.assignOne(P, fayZ, "forest")
expect("forester refusal: trees to clear, with the Work areas button", okF == false and msgF == "Fay: mark trees to clear"
  and type(actF) == "table" and actF.label == "Draw where to clear trees" and actF.areas == "clear", msgF)
local shownA = {}
local savedEcon = EmpireCrewEconomy
EmpireCrewEconomy = {showAreas = function(pl, o) shownA[#shownA + 1] = o; return true end}
calls = {}
local r1, r2, r3 = actF.run(P, fayZ, nil)
expect("forester refusal: the button opens Work areas on Clear trees, Fay first, nothing drawn or assigned",
  r1 == true and r3 == "areas" and shownA[1] and shownA[1].kind == "clear" and shownA[1].sk == "100,100,0"
    and shownA[1].prefer == "Fay" and #calls == 0 and tostring(r2):find("Clear trees", 1, true) ~= nil, tostring(r2))
EmpireCrewEconomy = nil
local e1, e2 = actF.run(P, fayZ, nil)
expect("forester refusal: without the window, said plainly", e1 == false and e2 == "The Crew economy window isn't loaded.", e2)
EmpireCrewEconomy = savedEcon

-- 16. (2 Dec 2026) King's log: the hourly pass took 424 ms in one frame. Now a step at a time: about SLICE_MS of steps a
--     tick, the same result as all at once, its report through EmpireCrewJobs.run (80_CrewPlanner wraps it); while
--     King sleeps or runs the game fast, the pass every SLEEP_EVERY game hours, nothing lost
local tickFns, WH, SLEEPY = {}, 100, false
Events.OnTick = {Add = function(fn) tickFns[#tickFns + 1] = fn end,
  Remove = function(fn) for i = #tickFns, 1, -1 do if tickFns[i] == fn then table.remove(tickFns, i) end end end}
function getGameTime() return {getWorldAgeHours = function() return WH + 0.0 end} end
local function load63(src)
  EmpireCrewJobs, hourFns = nil, {}
  assert(load(src, "63_CrewAutoJobs"))()
  return EmpireCrewJobs
end
local function sig(bs)
  local t = {}
  for _, b in ipairs(bs) do t[#t + 1] = b.fullname .. "=" .. tostring(prog(b)) end
  return table.concat(t, " ") .. " | " .. tostring(lastHalo().msg) .. " | " .. table.concat(calls, ";")
end
-- five relaxing members at two bases; stepMs: the clock moves that much each time it is read (nil: a stopped clock)
local function hourScene(stepMs)
  local J = EmpireCrewJobs
  J._lastRun(false)
  reset()
  local S1 = site(100, 100, FULL)
  local S2 = site(200, 200, only({"storage", "bins", "fields", "crops", "fishZone"}))
  local bs = {}
  bs[1] = npc("Ada", {site = S1, prog = "NPCRelax", skills = {farming = 5}})
  bs[2] = npc("Bo", {site = S1, prog = "NPCRelax", skills = {fishing = 6}})
  bs[3] = npc("Cy", {site = S1, prog = "NPCRelax"})
  bs[4] = npc("Di", {site = S2, prog = "NPCRelax", skills = {farming = 2}})
  bs[5] = npc("Ed", {site = S2, prog = "NPCRelax", skills = {fishing = 1}})
  local clock, seen = 0, {}
  getTimestampMs = stepMs and function() clock = clock + stepMs; return clock end or nil
  local orig = J.run
  J.run = function(...) local out = orig(...); seen[#seen + 1] = out; return out end   -- as 80_CrewPlanner wraps it
  tickFns, WH = {}, WH + 1
  fireHour()
  local r = {inHour = #tickFns == 0 and prog(bs[5]) ~= "NPCRelax", ticks = 0, midway = false}
  while #tickFns > 0 and r.ticks < 200 do
    r.ticks = r.ticks + 1
    if r.ticks == 1 then for _, b in ipairs(bs) do if prog(b) == "NPCRelax" then r.midway = true end end end
    local fns = {}
    for i = 1, #tickFns do fns[i] = tickFns[i] end
    for _, fn in ipairs(fns) do fn() end
  end
  J.run = orig
  getTimestampMs = nil
  r.sig, r.given = sig(bs), 0
  r.wrapped = #seen == 1 and type(seen[1]) == "table" and type(seen[1].given) == "table"
  if r.wrapped then r.given = #seen[1].given end
  r.left = J._job == nil and #tickFns == 0
  return r
end
-- asleep: a pass at 500, rests at 501 and 502, runs at 503; awake again: every hour
local function sleepScene()
  local J = EmpireCrewJobs
  J._lastRun(false)
  reset()
  getTimestampMs = nil
  EmpireCrewWork = {sleepy = function() return SLEEPY end}
  local S1 = site(100, 100, only({"storage", "bins", "fields", "crops", "fishZone"}))
  local r = {}
  SLEEPY, WH = true, 500
  local a = npc("Ann", {site = S1, prog = "NPCRelax", skills = {farming = 5}})
  fireHour()
  r.first = prog(a) ~= "NPCRelax"
  local b = npc("Ben", {site = S1, prog = "NPCRelax", skills = {fishing = 5}})
  WH = 501; fireHour()
  local rest1 = prog(b) == "NPCRelax"
  WH = 502; fireHour()
  r.rested = rest1 and prog(b) == "NPCRelax"
  WH = 503; fireHour()
  r.caught = prog(b) ~= "NPCRelax"
  SLEEPY = false
  local c = npc("Cal", {site = S1, prog = "NPCRelax", skills = {fishing = 2}})
  WH = 504; fireHour()
  local d = npc("Dot", {site = S1, prog = "NPCRelax", skills = {farming = 1}})
  WH = 505; fireHour()
  r.awake = prog(c) ~= "NPCRelax" and prog(d) ~= "NPCRelax"
  r.info = sig({a, b, c, d})
  EmpireCrewWork = nil
  return r
end

local one = hourScene(nil)
local sl = hourScene(3)
expect("a step at a time: with a stopped clock the whole pass runs in the hour's handler", one.inHour and one.ticks == 0
  and one.given >= 4, one.sig)
expect("a step at a time: with a moving clock it goes on over ticks, crew still relaxing after the hour's handler",
  not sl.inHour and sl.midway and sl.ticks >= 3, sl.ticks)
expect("a step at a time: the same jobs, halo and NPC Crew calls as all at once", sl.sig == one.sig, sl.sig .. " VS " .. one.sig)
expect("a step at a time: the report goes out through EmpireCrewJobs.run once (80 sees who got a job), nothing left on",
  one.wrapped and sl.wrapped and sl.given == one.given and sl.left and one.left)
local sp = sleepScene()
expect("asleep: the first hour's pass runs", sp.first, sp.info)
expect("asleep: the next two game hours rest", sp.rested, sp.info)
expect("asleep: the third hour's pass gives the job that waited (nothing lost)", sp.caught, sp.info)
expect("awake: every hour", sp.awake, sp.info)
-- the hourly pass waits for 75_CrewWork's read of each crew base (the read 69's restock takes from), then goes on
local function readScene()
  local J = EmpireCrewJobs
  J._lastRun(false)
  reset()
  getTimestampMs, tickFns, WH = nil, {}, WH + 1
  local asked, cbs = {}, {}
  EmpireCrewWork = {afterReads = function(sites, pl, cb)
    for _, s in ipairs(sites) do asked[#asked + 1] = tk(s.x, s.y, s.z) end
    cbs[#cbs + 1] = cb end}
  local S1 = site(100, 100, only({"storage", "bins", "fields", "crops", "fishZone"}))
  local a = npc("Ann", {site = S1, prog = "NPCRelax", skills = {farming = 5}})
  fireHour()
  local r = {before = prog(a) == "NPCRelax" and #cbs == 1 and asked[1] == "100,100,0"}
  if cbs[1] then cbs[1]({}) end
  r.waitTick = prog(a) == "NPCRelax" and #tickFns == 1
  for _ = 1, 5 do local fns = {}; for i = 1, #tickFns do fns[i] = tickFns[i] end; for _, fn in ipairs(fns) do fn() end end
  r.after = prog(a) ~= "NPCRelax" and #tickFns == 0 and J._job == nil
  EmpireCrewWork = nil
  return r
end
local rd = readScene()
expect("base read first: nothing given until 75's read of the member's base is in", rd.before)
expect("base read first: the read's tick has spent its share, the pass starts on the next tick", rd.waitTick)
expect("base read first: then the pass runs and gives the job", rd.after)

-- 17. (2 Dec 2026, King: "fisher had so many people go into it... even with 50 days of food left") jobs stay put: with
--     food for FOOD_WARN days or more nobody relaxing is put on a food job (click and hourly pass alike; Best jobs sizes
--     food from there); food days not known: one per food job, no doubling; food short: doubling as before
local function foodScene(days, viaHour)
  local J = EmpireCrewJobs
  J._lastRun(false)
  reset()
  getTimestampMs, tickFns, WH = nil, {}, WH + 1
  local saved = FOOD_DAYS
  FOOD_DAYS = days
  local S1 = site(100, 100, only({"fields", "crops", "fishZone"}))
  local bs = {npc("Pia", {site = S1, prog = "NPCRelax", skills = {fishing = 9}}),
    npc("Quin", {site = S1, prog = "NPCRelax", skills = {fishing = 8}}),
    (npc("Rue", {site = S1, prog = "NPCRelax", skills = {farming = 7}}))}
  if viaHour then fireHour() else EmpireQoL_CrewAutoJobs(P) end
  FOOD_DAYS = saved
  local r = {food = 0, fish = 0, info = sig(bs) .. " || " .. table.concat(lines, " / ")}
  for _, b in ipairs(bs) do
    if prog(b) == "NPCFish" or prog(b) == "NPCFarm" then r.food = r.food + 1 end
    if prog(b) == "NPCFish" then r.fish = r.fish + 1 end
  end
  return r
end
local f41 = foodScene(41)
expect("food for 41 days, a click: nobody relaxing is put on fishing or farming", f41.food == 0, f41.info)
expect("food for 41 days: surplus crew take reserve and the console says why",
  lastLine("Pia -> base reserve (standing watch; no job here needs more hands (food lasts 41 days))") ~= nil, f41.info)
local h41 = foodScene(41, true)
expect("food for 41 days, the hourly pass: nobody relaxing is put on food", h41.food == 0, h41.info)
local fNil = foodScene(nil)
expect("food days not known: the first fisher and farmer only, nobody doubles up", fNil.fish == 1 and fNil.food == 2
  and lastLine("Quin -> base reserve (standing watch; no job here needs more hands (food days not known yet))") ~= nil, fNil.info)
local f2 = foodScene(2, true)
expect("food for 2 days: food jobs get extra crew (a second fisher)", f2.fish == 2 and f2.food == 3, f2.info)

-- 17b. Base reserve is real temporary work: it is borrowable when demand opens; a hand-posted guard is not.
reset()
local savedFood = FOOD_DAYS
FOOD_DAYS = 41
S = site(100, 100, only({"fields", "crops"}))
local rex = npc("Rex", {site = S, prog = "NPCRelax", skills = {farming = 6}})
EmpireQoL_CrewAutoJobs(P)
local tookReserve = prog(rex) == "NPCGuard" and EmpireCrewJobs.isReserve("Rex", "NPCGuard")
FOOD_DAYS = 2
EmpireQoL_CrewAutoJobs(P)
expect("reserve: surplus crew stand watch, then take a real job as soon as demand opens",
  tookReserve and prog(rex) == "NPCFarm" and not EmpireCrewJobs.isReserve("Rex", "NPCFarm"))
reset()
FOOD_DAYS = 41
S = site(100, 100, only({"fields", "crops"}))
local max = npc("Max", {site = S, prog = "NPCRelax", skills = {farming = 9}})
EmpireQoL_CrewAutoJobs(P)
EmpireCrewJobs.handOrder("Max", "NPCGuard")
FOOD_DAYS = 2
EmpireQoL_CrewAutoJobs(P)
expect("reserve: a guard posted by hand stops being borrowable", prog(max) == "NPCGuard"
  and not EmpireCrewJobs.isReserve("Max", "NPCGuard"))
FOOD_DAYS = savedFood

-- 18. (2 Dec 2026) Charles, the forester found far from the base: a forester is given only areas near the base
--     (85_CrewNearBase's EmpireCrewNear.areaNear). The first near area of each kind, never a far one; a base whose
--     forest areas all lie far out refuses with plain words and the Work areas button; without 85, as before
local function nearScene()
  local J = EmpireCrewJobs
  local r = {}
  reset()
  EmpireCrewNear = {areaNear = function(site, zn) return zn.far ~= true end}
  local S1 = site(100, 100, {storage = FULL.storage, bins = FULL.bins,
    forest = {forest = {{fid = "T9", far = true}}, fclear = {{fid = "C9", far = true}, {fid = "C2"}}}})
  local ned, nedZ = npc("Ned", {site = S1})
  local ok1 = J.assignOne(P, nedZ, "forest")
  r.near = ok1 == true and called("Ned:ForestAssign c C2") and not called("Ned:ForestAssign f T9")
    and not called("Ned:ForestAssign c C9") and prog(ned) == "NPCForest"
  reset()
  local S2 = site(100, 100, {storage = FULL.storage, bins = FULL.bins,
    forest = {forest = {{fid = "T9", far = true}}, fclear = {{fid = "C9", far = true}}}})
  local fay2, fay2Z = npc("Fay", {site = S2})
  local ok2, msg2, act2 = J.assignOne(P, fay2Z, "forest")
  r.msg = msg2
  r.refuse = ok2 == false and msg2 == "Fay: no clearing near the base: draw one in Work areas" and type(act2) == "table"
    and act2.areas == "clear" and #calls == 0
  EmpireCrewNear = nil
  reset()
  local S3 = site(100, 100, {storage = FULL.storage, bins = FULL.bins,
    forest = {forest = {{fid = "T9", far = true}}, fclear = {{fid = "C9", far = true}}}})
  local gus, gusZ = npc("Gus", {site = S3})
  local ok3 = J.assignOne(P, gusZ, "forest")
  r.open = ok3 == true and called("Gus:ForestAssign f T9") and called("Gus:ForestAssign c C9")
  EmpireCrewNear = {areaNear = function() error("boom") end}
  reset()
  local S4 = site(100, 100, {storage = FULL.storage, bins = FULL.bins, forest = {fclear = {{fid = "C9"}}}})
  local hal4, hal4Z = npc("Hal", {site = S4})
  r.err = J.assignOne(P, hal4Z, "forest") == true and called("Hal:ForestAssign c C9")
  EmpireCrewNear = nil
  return r
end
local ns = nearScene()
expect("near only: the near clearing given, never the far planting area or the far first clearing", ns.near)
expect("near only: every forest area far out: the refusal says so, with the Work areas button, nothing given", ns.refuse, ns.msg)
expect("near only: without 85 every area counts (as before)", ns.open)
expect("near only: an error in 85's rule counts the area as near", ns.err)

-- 19. (2 Dec 2026, jobs stay put, the forest) relaxing crew: a first forester always, a second only while logs run
--     short (75's chain status read through 80's logsShort); logs not short or not known: one forester, and the
--     console says why for the one left relaxing
local function forestScene(short, viaHour)
  local J = EmpireCrewJobs
  J._lastRun(false)
  reset()
  getTimestampMs, tickFns, WH = nil, {}, WH + 1
  local savedW, savedP = EmpireCrewWork, EmpireCrewPlanner
  if short ~= nil then
    EmpireCrewWork = {chainStatus = function() return {logs = short and "short" or "plenty"} end}
    EmpireCrewPlanner = {logsShort = function(ch) return ch.logs == "short" end}
  end
  local S1 = site(100, 100, only({"forest"}))
  local bs = {npc("Ash", {site = S1, prog = "NPCRelax", skills = {strength = 9}}),
    (npc("Bo", {site = S1, prog = "NPCRelax", skills = {strength = 8}}))}
  if viaHour then fireHour() else EmpireQoL_CrewAutoJobs(P) end
  EmpireCrewWork, EmpireCrewPlanner = savedW, savedP
  local r = {forest = 0, info = sig(bs) .. " || " .. table.concat(lines, " / ")}
  for _, b in ipairs(bs) do if prog(b) == "NPCForest" then r.forest = r.forest + 1 end end
  r.first = prog(bs[1]) == "NPCForest"
  return r
end
local fp = forestScene(false, true)
expect("logs plentiful, the hourly pass: one forester, not a second (the best one)", fp.forest == 1 and fp.first, fp.info)
expect("logs plentiful: the other takes reserve and the console says why",
  lastLine("Bo -> base reserve (standing watch; no job here needs more hands (logs are not short))") ~= nil, fp.info)
local fc = forestScene(false)
expect("logs plentiful, a click: one forester", fc.forest == 1 and fc.first, fc.info)
local fu = forestScene(nil, true)
expect("logs not known: one forester", fu.forest == 1, fu.info)
local fs = forestScene(true, true)
expect("logs short: a second forester", fs.forest == 2, fs.info)

-- mutants: each must make a check above fail
local function mutate(old, new)
  local a, b = SRC:find(old, 1, true)
  if not a or SRC:find(old, b + 1, true) then return nil end
  return SRC:sub(1, a - 1) .. new .. SRC:sub(b + 1)
end
local function withSrc(src, fn) load63(src); local ok, r = pcall(fn); load63(SRC); return ok and r or {} end
local MU = {
  {"no budget: the whole pass in the hour's handler", "        if job.phase ~= \"report\" and nowMs() - t0 >= CFG.SLICE_MS then return false end\n", "",
    function(r) return not r.inHour and r.ticks >= 3 end, 3},
  {"no next tick: the pass stops after its first slice", "        pcall(function() Events.OnTick.Add(onJobTick) end)", "",
    function(r) return r.sig == one.sig end, 3},
  {"the report not through EmpireCrewJobs.run", "    M.run(job.player, true, job)", "    M.jobStep(job)",
    function(r) return r.wrapped end, 3},
  {"never rests while asleep", "    return sleepy\nend", "    return false\nend", function(r) return r.rested end},
  {"rests every hour while asleep (loses the job)",
    "    if lastRun == nil or now < lastRun or now - lastRun >= CFG.SLEEP_EVERY then return false end\n", "",
    function(r) return r.first and r.caught end},
  {"a far forest area given", "    local p, c = nearForest(ctx.site, plant), nearForest(ctx.site, clear)",
    "    local p, c = plant[1], clear[1]", function(r) return r.near end, nil, nearScene},
  {"all far: the old 'mark trees' words", "    if plant[1] or clear[1] then return false, NO_NEAR_FOREST, act(\"forest\", a, ctx) end\n", "",
    function(r) return r.refuse end, nil, nearScene},
  {"without 85 nothing is near", "    if not isFn(N, \"areaNear\") then return true end", "    if not isFn(N, \"areaNear\") then return false end",
    function(r) return r.open end, nil, nearScene},
  {"relaxing crew: a second forester with logs plentiful",
    "    elseif job.key == \"forest\" and not logsShortNow(ctx.pass) then\n        cap = math.min(1, max)",
    "    elseif job.key == \"forest\" and not logsShortNow(ctx.pass) then\n        cap = max",
    function(r) return r.forest == 1 end, nil, function() return forestScene(false, true) end},
  {"relaxing crew: no forester at all with logs plentiful",
    "    elseif job.key == \"forest\" and not logsShortNow(ctx.pass) then\n        cap = math.min(1, max)",
    "    elseif job.key == \"forest\" and not logsShortNow(ctx.pass) then\n        cap = 0",
    function(r) return r.forest == 1 end, nil, function() return forestScene(false, true) end},
  {"logs short: still one forester", "                nd.logs = ok2 and short == true",
    "                nd.logs = false", function(r) return r.forest == 2 end, nil, function() return forestScene(true, true) end},
  {"the pass does not wait for the base read", "    if not isFn(W, \"afterReads\") then jobRun(job, true); return end",
    "    if true then jobRun(job, true); return end", function(r) return r.before end, nil, readScene},
  -- (2 Dec 2026, King: "jobs stay put")
  {"relaxing crew put on food with 41 days of food", "        elseif d >= foodLine(\"FOOD_WARN\") then cap = 0 end\n", "        end\n",
    function(r) return r.food == 0 end, nil, function() return foodScene(41, true) end},
  {"food days not known: a second fisher anyway", "        if d == nil then cap = math.min(1, max)",
    "        if d == nil then cap = max", function(r) return r.fish == 1 end, nil, function() return foodScene(nil) end},
  {"food short: no second one on food", "    elseif food then\n        local d = needOf(ctx.pass).days\n",
    "    elseif food then\n        local d = 99\n", function(r) return r.fish == 2 end, nil, function() return foodScene(2, true) end},
}
for _, mu in ipairs(MU) do
  local src = mutate(mu[2], mu[3])
  expect("mutation '" .. mu[1] .. "' applies", src ~= nil)
  if src then
    local r = withSrc(src, function() if mu[6] then return mu[6]() end if mu[5] then return hourScene(mu[5]) end
      return sleepScene() end)
    expect("mutation '" .. mu[1] .. "' caught", not mu[4](r))
  end
end
M = EmpireCrewJobs

-- whereOf (2 Dec 2026, King's log: "__concat not defined" at 63:1147 from the Work areas tab): which way an area lies,
-- in all 8 directions, negative dx/dy too, under Kahlua's math (no math.atan2, a one-argument math.atan). y grows south.
do
  local function whereWith(src)
    local keepA2, keepA = math.atan2, math.atan
    local one = keepA
    math.atan2, math.atan = nil, function(y) return one(y) end
    local ok = pcall(function() assert(load(src, "63_CrewAutoJobs"))() end)
    local w = ok and EmpireCrewJobs._whereOf or nil
    local site = {x = 100, y = 100}
    local function at(dx, dy)
      local r = nil
      pcall(function() r = w(site, {{x1 = 100 + dx - 2, x2 = 100 + dx + 2, y1 = 100 + dy - 2, y2 = 100 + dy + 2}}) end)
      return r
    end
    local out = {
      at(50, 0), at(40, 40), at(0, 50), at(-40, 40), at(-50, 0), at(-40, -40), at(0, -50), at(40, -40),
      at(50, 15), at(50, 25), at(-15, -50), at(3, 4),
    }
    math.atan2, math.atan = keepA2, keepA
    load63(SRC)
    return out
  end
  local WANT = {"50 tiles east of the base", "57 tiles south-east of the base", "50 tiles south of the base",
    "57 tiles south-west of the base", "50 tiles west of the base", "57 tiles north-west of the base",
    "50 tiles north of the base", "57 tiles north-east of the base", "52 tiles east of the base",
    "56 tiles south-east of the base", "52 tiles north of the base", "At the base"}
  local function allRight(out)
    for i, w in ipairs(WANT) do if out[i] ~= w then return false, i .. ": " .. tostring(out[i]) end end
    return true
  end
  local ok, bad = allRight(whereWith(SRC))
  expect("whereOf: 8 directions and near-axis cases, negative dx/dy, Kahlua's math (no atan2)", ok, bad)
  local old = SRC:gsub("return d %.%. \" tiles \" %.%. dirOf%(dx, dy%) %.%. \" of the base\"",
    "local i = math.floor((math.atan2 or math.atan)(dy, dx) / (2 * math.pi) * 8 + 0.5) %% 8\n"
    .. "    local DIRS = { \"east\", \"south-east\", \"south\", \"south-west\", \"west\", \"north-west\", \"north\", \"north-east\" }\n"
    .. "    return d .. \" tiles \" .. DIRS[i + 1] .. \" of the base\"")
  expect("whereOf mutation 'the old atan index' applies", old ~= SRC)
  expect("whereOf mutation 'the old atan index' caught", not allRight(whereWith(old)))
  local wide = SRC:gsub("local TAN22 = 0%.41421356", "local TAN22 = 1")
  expect("whereOf mutation 'diagonals never chosen (tan 45)' caught", wide ~= SRC and not allRight(whereWith(wide)))
  local flip = SRC:gsub('local ns = %(dy >= 0%) and "south" or "north"', 'local ns = (dy >= 0) and "north" or "south"')
  expect("whereOf mutation 'north and south swapped' caught", flip ~= SRC and not allRight(whereWith(flip)))
end

realprint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then os.exit(1) end
