-- Mock test for 75_CrewWork.lua (1 Dec 2026): crew work days on top of 62_CrewReloader's Guns of Marz lines.
-- NPC Crew is a stand-in with the installed mod's signatures (3.14.93.1): Production.Recipes (vanilla reloader lines verbatim,
-- one material line per other station), PlanMax / SetPlanTarget / MovePlanItem (copies of shared/BanditsNPCProduction.lua
-- :6292 / :6677 / :6703), BatchOf (:82, with OutputMult), StationTier, RecipeByName, StockOf (a fake base store),
-- LineIssue (tier, and materials in her crate), PickNext (first plan line under target that LineIssue lets through, else
-- "nomats" / "done" / "noplan", like :7063), AutoStart (a one-batch job, frozen inputs, :8022), TakeInputs (takes the
-- frozen inputs from her crate, sets finishHour like prodChargeStart :4450), Update (mints the batch), Start (a qty job,
-- :4288), StatusText (says the pause code). Squad.Collect -> {brain, zombie, away}, Base.HandState(brain, "bed"),
-- Haul.FindSite, AtBase, BeaconRegistry.KeyFor, Persistence.RecordSoon, RosterStore.Store, Editor.BuiltinRecipes on OnGameBoot.
-- NPCWork's loop is replayed by workRun(): PickNext -> AutoStart -> TakeInputs -> Update until PickNext says why not.
-- Run: NODE_PATH=$HOME/node_modules node tests/chores/runner.js EmpireQoL/42/media/lua/client/75_CrewWork.lua \
--          tests/chores/crewwork_test.lua EmpireQoL/42/media/lua/client/62_CrewReloader.lua
local lines = {}
local realprint = print
function print(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end; lines[#lines + 1] = table.concat(t, " ") end
local function lastLine(pat) for i = #lines, 1, -1 do if lines[i]:find(pat, 1, true) then return lines[i] end end return nil end
local function countLines(pat) local k = 0; for i = 1, #lines do if lines[i]:find(pat, 1, true) then k = k + 1 end end return k end
local n, fails = 0, 0
local function expect(name, c, detail)
  n = n + 1
  if c then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name .. (detail ~= nil and (" -- " .. tostring(detail)) or "")) end
end
local function near(a, b) return type(a) == "number" and math.abs(a - b) < 1e-6 end
local mp = false
function isClient() return mp end
local halos = {}
HaloTextHelper = {addTextWithArrow = function(_, m, _, _, col) halos[#halos + 1] = {msg = m, col = col} end,
  getColorRed = function() return "red" end, getColorGreen = function() return "green" end}
function getSpecificPlayer() return {getPlayerNum = function() return 0 end} end

-- ---- clock: world-age hours ----
local W = 0
local function at(day, hour) W = (day - 1) * 24 + hour end
function getGameTime() return {getWorldAgeHours = function() return W end, getTimeOfDay = function() return W % 24 end} end

-- ---- item scripts ----
local SCRIPTS = {}
for _, ft in ipairs({"SWMG.9x19_Bullet", "SWMG.38_Bullet", "SWMG.45_Bullet", "SWMG.44_Bullet", "SWMG.357_Bullet",
  "SWMG.50_Bullet", "SWMG.12Gauge_Shell_Buckshot", "SWMG.12Gauge_Shell_Slug", "SWMG.556x45_Bullet", "SWMG.223_Bullet",
  "SWMG.762x39_Bullet", "SWMG.545x39_Bullet", "SWMG.3030_Bullet", "SWMG.762x51_Bullet", "SWMG.308_Bullet",
  "SWMG.3006_Bullet", "SWMG.762x54_Bullet",
  "Base.Venison", "Base.Beef", "Base.Rabbitmeat", "Base.DeerLeather_Fur", "Base.AnimalBone", "Base.ScrapMetal",
  "Base.SmallSheetMetal", "Base.Plank", "Base.Nails", "Base.Bandage", "Base.Pills", "Base.Antibiotics", "Base.GunPowder",
  "Base.Battery", "Base.ElectronicsScrap", "Base.Screws", "Base.ElectricWire", "Base.Thread", "Base.LeatherStrips", "Base.RippedSheets", "Base.MetalBar",
  "Base.MetalPipe"}) do SCRIPTS[ft] = true end    -- no Base.EngineParts, no 9x39 / .45-70: "not in this game"
function getScriptManager() return {FindItem = function(_, ft) return SCRIPTS[ft] and {ft = ft} or nil end} end

-- ---- save data, events ----
local md, handlers
ModData = {getOrCreate = function(k) md[k] = md[k] or {}; return md[k] end}
Events = setmetatable({}, {__index = function(t, k)
  local ev = {Add = function(f) handlers[k] = handlers[k] or {}; handlers[k][#handlers[k] + 1] = f end}
  rawset(t, k, ev); return ev end})
local function fire(ev) for _, f in ipairs(handlers[ev] or {}) do f() end end

-- ---- NPC Crew stand-in ----
local function rcopy(v) if type(v) ~= "table" then return v end local c = {}; for k, x in pairs(v) do c[k] = rcopy(x) end; return c end
local stock, crew, recorded, roster, invalidated, pickCalls
local SITE = {x = 6079, y = 5228, z = 0}
local function vanillaReloading()   -- verbatim from shared/BanditsNPCProduction.lua (reloading)
  return {
    { name = "9mm Rounds",       inputs = {["Base.GunPowder"]=1, ["Base.ScrapMetal"]=1},      output = "Base.Bullets9mm",    outCount = 10, time = 1,   minTier = 1 },
    { name = ".38 Special",      inputs = {["Base.GunPowder"]=1, ["Base.ScrapMetal"]=1},      output = "Base.Bullets38",     outCount = 8,  time = 1,   minTier = 1 },
    { name = ".45 ACP",          inputs = {["Base.GunPowder"]=2, ["Base.ScrapMetal"]=1},      output = "Base.Bullets45",     outCount = 8,  time = 1,   minTier = 2 },
    { name = ".44 Magnum",       inputs = {["Base.GunPowder"]=2, ["Base.ScrapMetal"]=1},      output = "Base.Bullets44",     outCount = 6,  time = 1,   minTier = 2 },
    { name = "Shotgun Shells",   inputs = {["Base.GunPowder"]=2, ["Base.ScrapMetal"]=1},      output = "Base.ShotgunShells", outCount = 6,  time = 1,   minTier = 2 },
    { name = ".357 Magnum",      inputs = {["Base.GunPowder"]=2, ["Base.SmallSheetMetal"]=1}, output = "Base.Bullets357",    outCount = 6,  time = 1.5, minTier = 3 },
    { name = "Bulk 9mm",         inputs = {["Base.GunPowder"]=3, ["Base.SmallSheetMetal"]=1}, output = "Base.Bullets9mm",    outCount = 30, time = 1.5, minTier = 3 },
    { name = "Bulk Shotgun",     inputs = {["Base.GunPowder"]=4, ["Base.SmallSheetMetal"]=1}, output = "Base.ShotgunShells", outCount = 18, time = 1.5, minTier = 3 },
  }
end
local Prod, E

local function crateHas(b, inputs)
  for k, need in pairs(inputs or {}) do if ((b.crate or {})[k] or 0) < need then return false end end
  return true
end

local function newCrew()
  stock, crew, recorded, roster, invalidated, pickCalls = {}, {}, {}, {}, 0, 0
  Prod = {PLAN_MAX = 6, OutputMult = 1, TimeMult = 1 / 3, Recipes = {
    reloading = vanillaReloading(),
    hunting = {{ name = "Smoked Jerky", inputs = {["Base.Steak"]=2, ["Base.Salt"]=1}, output = "Base.BeefJerky", outCount = 3, time = 3, minTier = 1 }},
    science = {{ name = "Painkillers", inputs = {["Base.Disinfectant"]=2}, output = "Base.Pills", outCount = 2, time = 1, minTier = 1 }},
    chemistry = {{ name = "Alcohol Bandages", inputs = {["Base.Bandage"]=1, ["Base.Disinfectant"]=1}, output = "Base.AlcoholBandage", outCount = 1, time = 1, minTier = 2 }},
    mechanical = {{ name = "Metal Pipe", inputs = {["Base.ScrapMetal"]=4}, output = "Base.MetalPipe", outCount = 1, time = 1, minTier = 2 }},
    carpentry = {{ name = "Planks", inputs = {["Base.Log"]=1}, output = "Base.Plank", outCount = 3, time = 1, minTier = 1 }},
    tailoring = {{ name = "Twine", inputs = {["Base.RippedSheets"]=2}, output = "Base.Twine", outCount = 2, time = 1, minTier = 1 }},
    smithing = {{ name = "Nails", inputs = {["Base.ScrapMetal"]=1}, output = "Base.Nails", outCount = 5, time = 1, minTier = 1 }},
    cooking = {{ name = "Vegetable Stew", inputs = {["Base.Carrots"]=2}, output = "Base.StewBowl", outCount = 1, time = 1, minTier = 1 }},
    -- no electronics station in this game: its lines count as "not in this game"
  }}
  function Prod.PlanMax(st) local k = #(Prod.Recipes[st] or {}); return (k > Prod.PLAN_MAX) and k or Prod.PLAN_MAX end
  function Prod.InvalidatePlanRows() invalidated = invalidated + 1 end
  function Prod.RecipeByName(st, name)
    for _, r in ipairs(Prod.Recipes[st] or {}) do if r.name == name then return r end end
    return nil
  end
  function Prod.BatchOf(r, qty) return math.max(1, math.ceil((r.outCount or 1) * (qty or 1) * (Prod.OutputMult or 1))) end
  function Prod.GetStationType(b) return b.st end
  function Prod.StationTier(b) if not b.st then return nil end return b.tier or 1 end
  function Prod.Plan(b) if type(b.prodPlan) ~= "table" then b.prodPlan = {} end return b.prodPlan end
  function Prod.SetPlanTarget(z, name, target)
    local b = BanditBrain.Get(z)
    local plan = Prod.Plan(b)
    target = math.floor(tonumber(target) or 0)
    for i = 1, #plan do
      if plan[i] and plan[i].name == name then
        if target <= 0 then table.remove(plan, i) else plan[i].target = target end
        return true
      end
    end
    if target <= 0 then return false end
    if #plan >= Prod.PlanMax(Prod.GetStationType(b)) then return false end
    plan[#plan + 1] = {name = name, target = target}
    return true
  end
  function Prod.MovePlanItem(z, index, delta)
    local plan = Prod.Plan(BanditBrain.Get(z))
    local j = index + delta
    if not (plan[index] and plan[j]) then return false end
    plan[index], plan[j] = plan[j], plan[index]
    return true
  end
  function Prod.StockOf(site, ft, z) return stock[ft] or 0, false end
  function Prod.LineIssue(b, r)
    if (r.minTier or 1) > (b.tier or 1) then return "tier" end
    if not crateHas(b, r.inputs) then return "nomats" end
    return nil
  end
  function Prod.PickNext(z, b)
    pickCalls = pickCalls + 1
    if b.pickThrows then error("pick broke") end
    local plan = Prod.Plan(b)
    if #plan == 0 then return nil, "noplan" end
    local st = Prod.GetStationType(b)
    if not st then return nil, "noplan" end
    local site = BanditsNPC.Haul.FindSite(z, 60)
    if not site then return nil, "nosite" end
    local outstanding = false
    for i = 1, #plan do
      local e = plan[i]
      local r = Prod.RecipeByName(st, e.name)
      if r then
        local have = Prod.StockOf(site, r.output, z)
        if have < (tonumber(e.target) or 0) then
          outstanding = true
          if not Prod.LineIssue(b, r) then return r, e, have, e.target end
        end
      end
    end
    if outstanding then return nil, "nomats" end
    return nil, "done"
  end
  function Prod.AutoStart(z, b, r)
    if b.prodJob then return false, "busy" end
    if (r.minTier or 1) > (b.tier or 1) then return false, "tier" end
    local totals = {}
    for t, c in pairs(r.inputs) do totals[t] = c end
    b.prodJob = {output = r.output, count = Prod.BatchOf(r, 1), name = r.name, qty = 1, inputs = totals, auto = true,
      hours = (r.time or 1) * Prod.TimeMult}
    return true
  end
  function Prod.TakeInputs(z, b)
    local job = b.prodJob
    if type(job) ~= "table" then return false end
    if job.finishHour then return true end
    if not crateHas(b, job.inputs) then return false, nil, true end
    for k, c in pairs(job.inputs) do b.crate[k] = b.crate[k] - c end
    job.finishHour = W + (job.hours or 1)
    return true
  end
  function Prod.Update(z)
    local b = BanditBrain.Get(z)
    local job = b.prodJob
    if type(job) ~= "table" or not job.finishHour then return false end
    stock[job.output] = (stock[job.output] or 0) + job.count
    b.prodJob = nil
    return true
  end
  function Prod.Start(z, st, r, qty)
    local b = BanditBrain.Get(z)
    qty = math.max(1, qty or 1)
    local totals = {}
    for t, c in pairs(r.inputs) do totals[t] = c * qty end
    b.prodJob = {output = r.output, count = Prod.BatchOf(r, qty), name = r.name, qty = qty, inputs = totals}
    return true, "On it -- fetching the materials from their crate."
  end
  function Prod.StatusText(b) return "npc:" .. tostring(b.prodPause) end
  E = {}
  function E.BuiltinRecipes()
    if E._builtin == nil and type(Prod.Recipes) == "table" then E._builtin = rcopy(Prod.Recipes) end
    return E._builtin or {}
  end
  BanditsNPC = {Production = Prod, Editor = E,
    Squad = {Collect = function()
      local out = {}
      for _, e in ipairs(crew) do out[#out + 1] = {brain = e.brain, zombie = (not e.away) and e.zombie or nil, away = e.away, name = e.brain.fullname} end
      return out end},
    Base = {HandState = function(b, key) if key == "bed" then return b.bed end return nil end},
    Haul = {FindSite = function(z) return z and z.site or nil end},
    AtBase = function(z) return z.site, z.site ~= nil end,
    BeaconRegistry = {KeyFor = function(x, y, zz) return x .. "," .. y .. "," .. (zz or 0) end},
    Persistence = {RecordSoon = function(z, why) recorded[#recorded + 1] = z.brain.fullname .. ":" .. tostring(why) end},
    RosterStore = {Store = function() return roster end},
    MayCommand = function() return true end,
  }
  Events.OnGameBoot.Add(function() local b = E.BuiltinRecipes(); E._installed = rcopy(b) end)
end
-- like the real one (BanditBrain.lua:4 indexes z:getModData()): a member away from the map has no body, and asking for its
-- brain throws. King's 1 Dec log: 78 of these, caught but printed, every game hour while he slept.
NIL_BRAIN_CALLS = 0
BanditBrain = {Get = function(z) if z == nil then NIL_BRAIN_CALLS = NIL_BRAIN_CALLS + 1
  error("attempted index: getModData of non-table: null") end return z.brain end}

local function npc(name, o)
  o = o or {}
  local b = {fullname = name, npcUid = "uid-" .. name:match("^(%S+)"), st = o.st, tier = o.tier or 1, recruited = true,
    needs = {hunger = 0, thirst = 0, fatigue = 0, boredom = 0, hygiene = 0}, affinity = o.aff or 50,
    occupationName = o.occ or "office worker", bed = (o.bed == nil) and "home" or o.bed, prodPlan = o.plan,
    prodAuto = o.auto ~= false, prodCrate = "crate", program = {name = o.prog or "NPCWork"}, crate = o.crate or {},
    health = 2, hp = 2}
  local z = {brain = b, site = (o.site == nil) and SITE or o.site}
  function z:getHealth() return b.hp end
  crew[#crew + 1] = {brain = b, zombie = z, away = o.away == true}
  return b, z
end

-- the loaded files: 62 then 75 (src replaces 75 for a mutation)
local M
local function boot(src)
  md, handlers, halos, lines = {}, {}, {}, {}
  md["EmpireCrewWork"] = {pipes = false}   -- crew pipelines off: every scenario here is the work days as before them
  EmpireCrewReloader, EmpireCrewWork = nil, nil
  newCrew()
  assert(load(SRC2, "62_CrewReloader"))()
  assert(load(src or SRC, "75_CrewWork"))()
  M = EmpireCrewWork
  return M
end

-- NPCWork's loop: pick, start, take, finish -- until PickNext says why not. Returns the line names made and the reason.
local function workRun(z, max)
  local b = z.brain
  local made = {}
  for _ = 1, (max or 40) do
    local P = BanditsNPC.Production
    local r, why = P.PickNext(z, b)
    if not r then b.prodPause = why; return made, why end
    local ok, reason = P.AutoStart(z, b, r)
    if not ok then b.prodPause = reason; return made, reason end
    P.TakeInputs(z, b)
    P.Update(z)
    made[#made + 1] = r.name
  end
  return made, "max"
end
local function joined(t) return table.concat(t, ",") end
local function planNames(b) local t = {}; for i, e in ipairs(b.prodPlan or {}) do t[i] = e.name .. "=" .. e.target end; return joined(t) end
local function hour(fn) fire("EveryHours") end

-- =========================== A. load: the lines ===========================
local origPick
do
  md, handlers, halos, lines = {}, {}, {}, {}
  EmpireCrewReloader, EmpireCrewWork = nil, nil
  newCrew()
  origPick = Prod.PickNext
  assert(load(SRC2, "62_CrewReloader"))()
  assert(load(SRC, "75_CrewWork"))()
  M = EmpireCrewWork
end
local rel = Prod.Recipes.reloading
local function byName(list, nm) for _, r in ipairs(list) do if r.name == nm then return r end end return nil end
expect("A 62: 17 Guns of Marz lines after the 8 vanilla ones", #rel == 25 and rel[1].name == "9mm Rounds" and rel[9].name == "9x19mm (Marz)")
local noInputs, tiersOk = true, true
for i = 9, #rel do for _ in pairs(rel[i].inputs) do noInputs = false end end
for _, nm in ipairs({"9x19mm (Marz)", ".38 Special (Marz)", ".45 ACP (Marz)", ".357 Magnum (Marz)", "12ga Buckshot (Marz)",
  "5.56x45mm (Marz)", "7.62x39mm (Marz)", ".30-30 (Marz)"}) do if byName(rel, nm).minTier ~= 1 then tiersOk = false end end
for _, nm in ipairs({"7.62x51mm (Marz)", ".308 Winchester (Marz)", ".30-06 Springfield (Marz)", "7.62x54mmR (Marz)"}) do
  if byName(rel, nm).minTier ~= 3 then tiersOk = false end end
expect("A every Guns of Marz line takes no materials (no gunpowder)", noInputs)
expect("A tiers: pistol, shotgun, intermediate 1; full-power rifle 3", tiersOk)
expect("A the vanilla reloader lines still take gunpowder", rel[1].inputs["Base.GunPowder"] == 1 and rel[8].inputs["Base.GunPowder"] == 4)
local hunt = Prod.Recipes.hunting
expect("A hunter: 5 work lines after Smoked Jerky, no inputs, tier 1", #hunt == 6 and hunt[1].name == "Smoked Jerky"
  and hunt[2].name == "Hunt Venison" and hunt[2].output == "Base.Venison" and hunt[6].name == "Hunt Bones"
  and (function() for i = 2, 6 do for _ in pairs(hunt[i].inputs) do return false end if hunt[i].minTier ~= 1 then return false end end return true end)())
expect("A mechanic: engine parts not in this game, the other three added (screws too)",
  #Prod.Recipes.mechanical == 4 and byName(Prod.Recipes.mechanical, "Salvage Engine Parts") == nil
  and byName(Prod.Recipes.mechanical, "Salvage Screws").output == "Base.Screws")
expect("A medicine and science both get the four scavenge lines", #Prod.Recipes.science == 5 and #Prod.Recipes.chemistry == 5
  and byName(Prod.Recipes.science, "Scavenge Gunpowder").output == "Base.GunPowder")
expect("A cooking untouched, no electronics station: nothing made up", #Prod.Recipes.cooking == 1 and Prod.Recipes.electronics == nil)
local allExist, allRated, allShort = true, true, true
for st, list in pairs(Prod.Recipes) do
  for _, r in ipairs(list) do
    if M.isWorkLine(st, r.name) then
      if not SCRIPTS[r.output] then allExist = false end
      if #r.name > 30 then allShort = false end
    end
  end
end
for st, reg in pairs(M.REG) do for nm, l in pairs(reg) do if not (l.rate > 0) then allRated = false end end end
expect("A every work line makes a good that exists, has a rate, a name of 30 characters or fewer", allExist and allRated and allShort)
expect("A one load line", countLines("[EmpireQoL] Crew work days: ") == 1
  and lastLine("[EmpireQoL] Crew work days: added 24 work lines (4 not in this game, 0 already there); 47 work lines on daily work points") ~= nil, lastLine("Crew work days"))
expect("A PlanRowsMax memo cleared once", invalidated >= 1)
expect("A gate in: PickNext, TakeInputs, Start and StatusText wrapped, ready", Prod.PickNext ~= origPick and M.ready() == true
  and M._w.TakeInputs == Prod.TakeInputs and M._w.Start == Prod.Start and M._w.StatusText == Prod.StatusText)
expect("A on by default", M.isOn() == true)
fire("OnGameBoot")
expect("A NPC Crew's recipe editor snapshot holds the work lines", byName(E._builtin.hunting, "Hunt Venison") ~= nil
  and #E._builtin.reloading == 25)
-- second load: nothing doubles
local pick1 = Prod.PickNext
E._builtin = nil
assert(load(SRC, "75_CrewWork"))()
expect("A a second load adds nothing and wraps nothing twice", Prod.PickNext == pick1 and #Prod.Recipes.hunting == 6
  and lastLine("added 0 work lines (4 not in this game, 24 already there)") ~= nil)
expect("A one hourly hook", #(handlers.EveryHours or {}) == 1)

-- =========================== B. work points ===========================
boot()
at(52, 8)
local mia, miaZ = npc("Mia Ramos", {st = "reloading", occ = "ex-soldier", plan = {{name = "9x19mm (Marz)", target = 40}, {name = ".38 Special (Marz)", target = 32}},
  crate = {["Base.GunPowder"] = 5, ["Base.ScrapMetal"] = 5}})
local m = M.member(mia, miaZ)
-- 10 x (0.6 + 0.06 x 3) x (0.3 + 0.7 x 1 + 0.1 bed + 0.05 affinity) x 1.0
expect("B Mia (ex-soldier fits reloading): skill 3, wellbeing 1.15, 8.97 points", m.lv == 3 and near(m.wb, 1.15) and near(m.pts, 8.97)
  and near(m.bal, 8.97), tostring(m.lv) .. " " .. tostring(m.wb) .. " " .. tostring(m.pts))
expect("B skill factor 0.66 at 1, 0.9 at 5, 1.2 at 10", near(M.skillFactor(1), 0.66) and near(M.skillFactor(5), 0.9) and near(M.skillFactor(10), 1.2))
local tb, tz = npc("Tara Two", {st = "reloading", tier = 2, occ = "truck driver", bed = false, aff = 0})
local t3, t3z = npc("Theo Three", {st = "reloading", tier = 3, occ = "truck driver", bed = false, aff = 0})
local mt, m3 = M.member(tb, tz), M.member(t3, t3z)
expect("B a truck driver starts at skill 1; no bed: wellbeing 1.0; bench x1.25 and x1.5",
  mt.lv == 1 and near(mt.wb, 1.0) and near(mt.pts, 10 * 0.66 * 1.25) and near(m3.pts, 10 * 0.66 * 1.5), mt.pts)
expect("B the same day: no second grant", M.member(mia, miaZ).bal == m.bal and near(m.bal, 8.97))
local noah, noahZ = npc("Noah Nelson", {st = "science", occ = "med student"})
noah.needs.hunger = 95
local mn = M.member(noah, noahZ)
expect("B starving: 0 points today, she says why", mn.pts == 0 and mn.off == "starving" and mn.bal == 0 and mn.why:find("starving", 1, true))
local hurtB, hurtZ = npc("Hal Hurt", {st = "hunting", occ = "hunter"})
hurtB.hp = 1
local mh = M.member(hurtB, hurtZ)
expect("B hurt (health under 70%): wellbeing -0.2, said", near(mh.wb, 0.95) and mh.why:find("hurt", 1, true))
local tired, tiredZ = npc("Tia Tired", {st = "hunting"})
tired.needs.fatigue = 92
expect("B exhausted: 0 points", M.member(tired, tiredZ).off == "exhausted" and M.member(tired, tiredZ).pts == 0)

-- =========================== C. the gate: budget, taking turns, stop ===========================
local booked = {}
EmpireCrewEconomy = {noteJob = function(brain, job, st, zz) booked[#booked + 1] = {b = brain, ft = job.output, n = job.count, st = st, z = zz} end}
local made, why = workRun(miaZ)
EmpireCrewEconomy = nil
expect("C every batch that starts goes to the crew economy's books (76), with her trade",
  #booked == 3 and booked[1].b == mia and booked[1].ft == "SWMG.9x19_Bullet" and booked[1].n == 15 and booked[1].st == "reloading"
  and booked[2].ft == "SWMG.38_Bullet" and booked[1].z == miaZ, #booked)
expect("C Mia makes 3 batches with 8.97 points (2.5 each), taking turns 9x19 / .38", joined(made) == "9x19mm (Marz),.38 Special (Marz),9x19mm (Marz)",
  joined(made) .. " " .. tostring(why))
expect("C 30 x 9x19 and 15 x .38 in base stock; 1.47 points left", stock["SWMG.9x19_Bullet"] == 30 and stock["SWMG.38_Bullet"] == 15
  and near(M.member(mia, miaZ).bal, 1.47))
expect("C then she stops: done for today", why == "workdone" and mia.prodPause == "workdone")
expect("C her crate's gunpowder and scrap untouched", mia.crate["Base.GunPowder"] == 5 and mia.crate["Base.ScrapMetal"] == 5)
expect("C the plan she holds is her own table, in her order", mia.prodPlan[1].name == "9x19mm (Marz)" and mia.prodPlan[2].name == ".38 Special (Marz)" and #mia.prodPlan == 2)
expect("C NPC Crew's status: Done for today", Prod.StatusText(mia) == M.PAUSE.workdone.text)
mia.prodDrop = "SWMG.9x19_Bullet"
expect("C carrying a batch: NPC Crew's own status", Prod.StatusText(mia) == "npc:workdone")
mia.prodDrop = nil
-- next day: carry + new points; stock met stops her with points kept
at(53, 8)
made, why = workRun(miaZ)
expect("C day 53: 1.47 carried + 8.97; .38 first (her turn), then 9x19 to 45, .38 to 45, then all met",
  joined(made) == ".38 Special (Marz),9x19mm (Marz),.38 Special (Marz)" and why == "done", joined(made) .. " " .. tostring(why))
expect("C stock met keeps the points (2.94 left) and says done, not done for today", near(M.member(mia, miaZ).bal, 2.94)
  and Prod.StatusText(mia) == "npc:done")
-- carry is capped
at(54, 8)
mia.prodPlan = {{name = "9x19mm (Marz)", target = 1}}
M.member(mia, miaZ)
expect("C day 54 with nothing to make: 2.94 + 8.97", near(M.member(mia, miaZ).bal, 11.91))
at(55, 8)
expect("C carry capped at 10: 10 + 8.97", near(M.member(mia, miaZ).bal, 18.97))
-- live hunger gate
mia.prodPlan = {{name = "9x19mm (Marz)", target = 1000}}
mia.needs.hunger = 93
local r0, w0 = Prod.PickNext(miaZ, mia)
expect("C too hungry right now: no work line, 'too hungry to work'", r0 == nil and w0 == "workhungry")
mia.prodPause = w0
expect("C status: too hungry to work", Prod.StatusText(mia) == M.PAUSE.workhungry.text)
-- 84_CrewThirst (2 Dec 2026): thirst has its own words, not "too hungry"
mia.needs.hunger = 0; mia.needs.thirst = 92
local r1, w1 = Prod.PickNext(miaZ, mia)
expect("C too thirsty right now: no work line, 'too thirsty to work'", r1 == nil and w1 == "workthirsty", w1)
mia.prodPause = w1
expect("C status: too thirsty to work -- needs water first", Prod.StatusText(mia) == M.PAUSE.workthirsty.text
  and M.PAUSE.workthirsty.text == "Too thirsty to work -- needs water first.")
mia.needs.thirst = 0
mia.needs.hunger = 0; mia.needs.fatigue = 95
expect("C too tired right now: 'too tired to work'", select(2, Prod.PickNext(miaZ, mia)) == "worktired")
mia.needs.fatigue = 0
-- a material line still works while the work lines wait
mia.prodPlan = {{name = "9x19mm (Marz)", target = 1000}, {name = "9mm Rounds", target = 50}}
M.member(mia, miaZ).bal = 0.5
local r1 = Prod.PickNext(miaZ, mia)
expect("C out of points: her material line (vanilla 9mm, gunpowder in her crate) still runs", r1 and r1.name == "9mm Rounds")
mia.crate = {}
expect("C no materials and no points: done for today, not 'no materials'", select(2, Prod.PickNext(miaZ, mia)) == "workdone")
-- the plan is put back even when NPC Crew's PickNext throws
mia.pickThrows = true
local planT = mia.prodPlan
local okT = pcall(Prod.PickNext, miaZ, mia)
mia.pickThrows = nil
M.member(mia, miaZ).bal = 5
mia.pickThrows = true
okT = pcall(Prod.PickNext, miaZ, mia)
mia.pickThrows = nil
expect("C PickNext throwing: the error passes on, her plan table is back", okT == false and mia.prodPlan == planT and M._inPick == false)

-- 5.56 and 7.62x51 take turns on a powered press; a tier-1 bench makes 5.56 only
at(56, 8)
local ruby, rubyZ = npc("Ruby Press", {st = "reloading", tier = 3, occ = "ex-soldier",
  plan = {{name = "5.56x45mm (Marz)", target = 2000}, {name = "7.62x51mm (Marz)", target = 1000}}})
made = workRun(rubyZ)
-- 10 x 0.78 x 1.15 x 1.5 = 13.455: 5.56 costs 2.5 (10 rounds), 7.62x51 costs 2.0 (5 rounds)
expect("C tier 3: 5.56 and 7.62x51 take turns (13.46 points: 3 x 5.56 at 2.5 + 2 x 7.62x51 at 2.0)",
  joined(made) == "5.56x45mm (Marz),7.62x51mm (Marz),5.56x45mm (Marz),7.62x51mm (Marz),5.56x45mm (Marz)"
  and stock["SWMG.556x45_Bullet"] == 30 and stock["SWMG.762x51_Bullet"] == 10 and near(M.member(ruby, rubyZ).bal, 1.955), joined(made))
local tina, tinaZ = npc("Tina Wood", {st = "reloading", tier = 1, occ = "ex-soldier",
  plan = {{name = "5.56x45mm (Marz)", target = 2000}, {name = "7.62x51mm (Marz)", target = 1000}}})
stock = {}
made, why = workRun(tinaZ)
expect("C tier-1 bench: 5.56 only (7.62x51 needs the powered press), 3 batches", joined(made) == "5.56x45mm (Marz),5.56x45mm (Marz),5.56x45mm (Marz)"
  and stock["SWMG.762x51_Bullet"] == nil and why == "workdone", joined(made))

-- manual Produce (Job tab): capped to what she can pay, refused at 0
at(57, 8)
local bal0 = M.member(tina, tinaZ).bal
local okS, msgS = Prod.Start(tinaZ, "reloading", byName(rel, "5.56x45mm (Marz)"), 10)
expect("C Produce x10 with 10.44 points: a batch of 4 (40 rounds)", okS == true and tina.prodJob.qty == 4 and tina.prodJob.count == 40, tina.prodJob and tina.prodJob.qty)
Prod.TakeInputs(tinaZ, tina); Prod.Update(tinaZ)
expect("C charged 10 when the batch started", near(bal0, 10.44) and near(M.member(tina, tinaZ).bal, bal0 - 10))
local okS2, msgS2 = Prod.Start(tinaZ, "reloading", byName(rel, "5.56x45mm (Marz)"), 1)
expect("C Produce with 0.44 points: refused, says why", okS2 == false and msgS2 == "Tina has no work points left today (0.4 of 2.5 needed). More tomorrow.", msgS2)
local okS3 = Prod.Start(tinaZ, "reloading", byName(rel, "9mm Rounds"), 4)
expect("C Produce of a material line: untouched", okS3 == true and tina.prodJob.qty == 4)
tina.prodJob = nil
-- a job frozen with materials (before this update) is not charged; a waiting one is charged only when it starts
tina.prodJob = {name = "5.56x45mm (Marz)", output = "SWMG.556x45_Bullet", count = 6, qty = 1, inputs = {["Base.GunPowder"] = 2}}
tina.crate = {["Base.GunPowder"] = 2}
local balF = M.member(tina, tinaZ).bal
Prod.TakeInputs(tinaZ, tina)
expect("C an old job with gunpowder frozen in: not charged", near(M.member(tina, tinaZ).bal, balF))
tina.prodJob = {name = "5.56x45mm (Marz)", output = "SWMG.556x45_Bullet", count = 10, qty = 1, inputs = {}, finishHour = W + 1}
Prod.TakeInputs(tinaZ, tina)
expect("C a batch already running is not charged again", near(M.member(tina, tinaZ).bal, balF))
tina.prodJob = nil
-- NPC Crew's output multiplier: twice the goods, twice the cost
at(58, 8)
Prod.OutputMult = 2
stock = {}
made = workRun(tinaZ)
expect("C output x2: a 5.56 batch is 20 rounds for 5 points; 9.41 points make one, then done for today",
  joined(made) == "5.56x45mm (Marz)" and stock["SWMG.556x45_Bullet"] == 20 and near(M.member(tina, tinaZ).bal, 4.41), joined(made))
Prod.OutputMult = 1

-- =========================== D. on / off ===========================
M.setOn(false)
expect("D off: saved in ModData, one console line", md.EmpireCrewWork.on == false and M.isOn() == false
  and lastLine("[EmpireCrewWork] crew work days off (work lines hidden: no free goods)") ~= nil)
tina.prodPlan = {{name = "5.56x45mm (Marz)", target = 2000}}
M.member(tina, tinaZ).bal = 9
local rOff, wOff = Prod.PickNext(tinaZ, tina)
expect("D off: no work line is picked, 'work days off'", rOff == nil and wOff == "workoff")
tina.prodPause = wOff
expect("D off: her status says so", Prod.StatusText(tina) == M.PAUSE.workoff.text)
local okOff, msgOff = Prod.Start(tinaZ, "reloading", byName(rel, "5.56x45mm (Marz)"), 1)
expect("D off: Produce of a work line refused with the reason", okOff == false and msgOff:find("Crew work days are off", 1, true) ~= nil)
tina.prodPlan = {{name = "9mm Rounds", target = 50}}
tina.crate = {["Base.GunPowder"] = 1, ["Base.ScrapMetal"] = 1}
expect("D off: material lines still run", (Prod.PickNext(tinaZ, tina) or {}).name == "9mm Rounds")
M.toggle(nil)
expect("D toggle: back on, green halo", M.isOn() == true and halos[#halos].msg == "Crew work days: on" and halos[#halos].col == "green")

-- =========================== E. skill grows with days worked; wellbeing is the day's average ===========================
boot()
local sam, samZ = npc("Sam Skill", {st = "hunting", occ = "truck driver", plan = {{name = "Hunt Rabbit", target = 1000}}})
at(10, 8)
workRun(samZ)
expect("E skill 1 (old job doesn't fit): 7.59 points, rabbit 2.5 each, 3 rabbits", stock["Base.Rabbitmeat"] == 3 and near(M.member(sam, samZ).pts, 7.59))
at(11, 8)
workRun(samZ)
local ms = M.member(sam, samZ)
expect("E one day worked counts toward level 2 (1 of 2)", ms.sk.hunting.lv == 1 and ms.sk.hunting.d == 1)
at(12, 8)
M.member(sam, samZ)
expect("E second day worked: level 2, one console line, more points", ms.sk.hunting.lv == 2 and ms.sk.hunting.d == 0
  and lastLine("[EmpireCrewWork] Sam Skill's hunting rose to level 2") ~= nil and near(ms.pts, 10 * 0.72 * 1.15))
at(14, 8)
M.member(sam, samZ)
expect("E a day she didn't work doesn't count", ms.sk.hunting.d == 0)
-- hourly samples
M.state().mig = {todo = {}}
at(20, 1); fire("EveryHours")
for h = 2, 4 do at(20, h); fire("EveryHours") end
sam.needs.hunger = 100
for h = 5, 8 do at(20, h); fire("EveryHours") end
sam.needs.hunger = 0
expect("E eight hourly samples today", ms.smp.day == 20 and ms.smp.n == 8)
at(21, 1); fire("EveryHours")
-- half the day at 1.15, half at 0.94 (hunger 100 costs 0.3 x 0.7)
expect("E next day's wellbeing is yesterday's average (1.045), not this moment's (1.15)", near(ms.wb, 1.045), ms.wb)
expect("E reasons in words, as of the grant", ms.why == "fed, rested" and ms.whyLong == "fed, rested, own bed")
expect("E nothing per frame: no OnTick / OnPlayerUpdate / OnRenderTick hook", handlers.OnTick == nil and handlers.OnPlayerUpdate == nil
  and handlers.OnRenderTick == nil)

-- =========================== E2. "hungry" / "thirsty" start where NPC Crew eats (2 Dec 2026) ===========================
-- King: what the windows say must match what the crew do. NPC Crew sends a member to eat or drink at Needs.GetCritical()
-- (70; 40 while relaxing, shared/BanditsNPCRoutine.lua:685-695); from 50 a fed member read "hungry" 3 hours in 10.
local function wordsAt(src, hunger, thirst, prog, crit)
  boot(src)
  if crit then BanditsNPC.Needs = {GetCritical = function() return crit end} end
  local b, z = npc("Wes Hall", {prog = prog})
  b.needs.hunger, b.needs.thirst = hunger, thirst or 0
  local _, w = M.wellbeing(b, z)
  return w or ""
end
local function firstWord(w) return (w or ""):match("^([^,]+)") end
expect("E2 hunger 69, NPC Crew eats at 70: \"fed\"", firstWord(wordsAt(nil, 69)) == "fed", wordsAt(nil, 69))
expect("E2 hunger 50: \"fed\" (it said \"hungry\" from 50)", firstWord(wordsAt(nil, 50)) == "fed")
expect("E2 hunger 70, the eat point: \"hungry\"", firstWord(wordsAt(nil, 70)) == "hungry")
expect("E2 hunger 90: \"starving\" (no work points)", firstWord(wordsAt(nil, 90)) == "starving")
expect("E2 thirst 69: no thirst word; 70: \"thirsty\"; 90: \"parched\"", not wordsAt(nil, 0, 69):find("thirsty", 1, true)
  and wordsAt(nil, 0, 70):find("thirsty", 1, true) ~= nil and wordsAt(nil, 0, 90):find("parched", 1, true) ~= nil)
expect("E2 NPC Crew's own eat point is read (GetCritical 80): hunger 75 \"fed\", 80 \"hungry\"",
  firstWord(wordsAt(nil, 75, 0, nil, 80)) == "fed" and firstWord(wordsAt(nil, 80, 0, nil, 80)) == "hungry")
expect("E2 relaxing, NPC Crew eats from 40: hunger 45 \"hungry\", thirst 45 \"thirsty\"",
  firstWord(wordsAt(nil, 45, 0, "NPCRelax")) == "hungry" and wordsAt(nil, 0, 45, "NPCRelax"):find("thirsty", 1, true) ~= nil)
do
  -- the day's grant words (the crew card and the 20:00 report) use the same point
  boot()
  at(30, 8)
  local b, z = npc("Vera Hall", {st = "reloading", plan = {{name = "9x19mm (Marz)", target = 40}}})
  M.member(b, z)
  b.needs.hunger = 60
  at(31, 1); fire("EveryHours")
  local m = M.member(b, z)
  expect("E2 the grant's words at hunger 60: \"fed\"", firstWord(m.why) == "fed", m.why)
end

-- =========================== F. the one-time switch, the 20:00 report ===========================
boot()
at(52, 8)
local fMia, fMiaZ = npc("Mia Ramos", {st = "reloading", occ = "ex-soldier", plan = {{name = "9x19mm (Marz)", target = 40}, {name = ".38 Special (Marz)", target = 32}}})
local fCh, fChZ = npc("Charles Mitchell", {st = "hunting", occ = "hunter", plan = {{name = "Smoked Jerky", target = 10}}})
local fNo, fNoZ = npc("Noah Nelson", {st = "science", occ = "scientist"})
fNo.needs.hunger = 95
local fLu, fLuZ = npc("Lucy Price", {st = "cooking", occ = "line cook", plan = {{name = "Vegetable Stew", target = 5}}})
local fLi, fLiZ = npc("Lincoln Gray", {st = "tailoring", occ = "office worker", away = true, plan = {{name = "Twine", target = 10}}})
local fRu, fRuZ = npc("Ruth Full", {st = "hunting", occ = "hunter",
  plan = {{name = "A", target = 1}, {name = "B", target = 1}, {name = "C", target = 1}, {name = "D", target = 1}, {name = "E", target = 1}, {name = "F", target = 1}}})
local fRo, fRoZ = npc("Rosa Low", {st = "reloading", tier = 3, occ = "police officer",
  plan = {{name = "9x19mm (Marz)", target = 40}, {name = "5.56x45mm (Marz)", target = 100}}})
fire("EveryHours")
expect("F switch: Mia's standing order is 5.56 keep 2000, 7.62x51 keep 1000, then her own lines",
  planNames(fMia) == "5.56x45mm (Marz)=2000,7.62x51mm (Marz)=1000,9x19mm (Marz)=40,.38 Special (Marz)=32", planNames(fMia))
expect("F switch: one console line for Mia", lastLine("one-time switch: Mia Ramos (reloading): work lines first in the standing order: 5.56x45mm (Marz) keep 2000, 7.62x51mm (Marz) keep 1000") ~= nil)
expect("F switch: Charles gets venison and beef in front of his jerky", planNames(fCh) == "Hunt Venison=20,Hunt Beef=20,Smoked Jerky=10", planNames(fCh))
expect("F switch: Noah (science) gets bandages and painkillers", planNames(fNo) == "Scavenge Bandages=50,Scavenge Painkillers=10")
expect("F switch: Lucy the cook is left alone", planNames(fLu) == "Vegetable Stew=5" and lastLine("Lucy Price") == nil)
expect("F switch: a full standing order is said, not forced", planNames(fRu) == "A=1,B=1,C=1,D=1,E=1,F=1"
  and lastLine("Ruth Full (hunting): no work line added (Hunt Venison: the standing order is full or NPC Crew refused; Hunt Beef: the standing order is full or NPC Crew refused)") ~= nil)
expect("F switch: a low 5.56 target is raised and moved up", planNames(fRo) == "5.56x45mm (Marz)=2000,7.62x51mm (Marz)=1000,9x19mm (Marz)=40", planNames(fRo))
expect("F switch: save records refreshed for the changed ones", joined(recorded) == "Mia Ramos:empirecrewwork,Charles Mitchell:empirecrewwork,Noah Nelson:empirecrewwork,Rosa Low:empirecrewwork", joined(recorded))
expect("F switch: Lincoln (away) waits", planNames(fLi) == "Twine=10" and M.state().mig.todo["uid-Lincoln"] == true)
crew[5].away = false
at(52, 9); fire("EveryHours")
expect("F switch: Lincoln switched once he is loaded", planNames(fLi) == "Scavenge Thread=50,Scavenge Leather Strips=50,Twine=10"
  and M.state().mig.todo["uid-Lincoln"] == nil, planNames(fLi))
fMia.prodPlan = {{name = "9x19mm (Marz)", target = 40}}
local nSwitch = countLines("one-time switch")
local fNew, fNewZ = npc("Nina New", {st = "hunting", occ = "hunter", plan = {{name = "Smoked Jerky", target = 10}}})
at(52, 10); fire("EveryHours")
expect("F switch: once only -- King's later changes and later recruits are not touched", planNames(fMia) == "9x19mm (Marz)=40"
  and planNames(fNew) == "Smoked Jerky=10" and countLines("one-time switch") == nSwitch)
fMia.prodPlan = {{name = "5.56x45mm (Marz)", target = 2000}, {name = "7.62x51mm (Marz)", target = 1000}, {name = "9x19mm (Marz)", target = 40}, {name = ".38 Special (Marz)", target = 32}}
-- the day's work
local mMade = workRun(fMiaZ)
expect("F Mia (tier 1) takes turns over 5.56 / 9x19 / .38 (7.62x51 needs the powered press)",
  joined(mMade) == "5.56x45mm (Marz),9x19mm (Marz),.38 Special (Marz)", joined(mMade))
local cMade, cWhy = workRun(fChZ)
expect("F Charles: one venison (3.33) and one beef (5), then done for today (no jerky materials)",
  joined(cMade) == "Hunt Venison,Hunt Beef" and cWhy == "workdone", joined(cMade) .. " " .. tostring(cWhy))
local nMade, nWhy = workRun(fNoZ)
expect("F Noah starving: nothing, too hungry to work", #nMade == 0 and nWhy == "workhungry")
crew[6].away, crew[7].away, crew[8].away, crew[5].away = true, true, true, true
at(52, 19); fire("EveryHours")
expect("F no report before 20:00", countLines("Crew day 52") == 0)
at(52, 20); fire("EveryHours")
local want = "[EmpireCrewWork] Crew day 52: Charles 1 beef, 1 venison (skill 3, fed, rested); Lincoln 0 (no batch started); "
  .. "Mia 15 x .38 Special, 10 x 5.56x45mm, 15 x 9x19mm (skill 3, fed, rested); Nina 0 (no batch started); Noah 0 (starving); "
  .. "Rosa 0 (no batch started); Ruth 0 (no batch started)"
expect("F 20:00: one line for the base, by name, made goods and why", lastLine("Crew day 52") == want, lastLine("Crew day 52"))
expect("F 20:00: one halo with the short line", halos[#halos].msg:find("Crew day 52: Charles 1 beef, 1 venison; ", 1, true) == 1
  and halos[#halos].msg:find("Noah 0 (starving)", 1, true) ~= nil, halos[#halos] and halos[#halos].msg)
local beforeRepeat = countLines("Crew day 52")
local repeatReport = M.report(nil)
expect("F the report write door is idempotent when two deferred hourly passes settle together",
  #repeatReport == 0 and countLines("Crew day 52") == beforeRepeat)
at(52, 21); fire("EveryHours")
expect("F one report a day", countLines("Crew day 52") == 1)
-- rows (the window's console fallback)
local rows = M.rows()
local rMia = nil
for _, r in ipairs(rows) do if r.name == "Mia Ramos" then rMia = r end end
expect("F rows: by name, one per worker with a record", rows[1].name == "Charles Mitchell" and rMia ~= nil)
expect("F rows: Mia's trade, skill, points, wellbeing, made, status", rMia.trade == "Reloading" and rMia.skill == 3 and rMia.skillNeed == 6
  and near(rMia.points, 8.97) and near(rMia.left, 1.47) and near(rMia.wellbeing, 1.15) and rMia.why == "fed, rested, own bed"
  and rMia.made == "15 x .38 Special, 10 x 5.56x45mm, 15 x 9x19mm" and rMia.status == "points spent", rMia.made .. "|" .. rMia.status)
local rNoah = nil
for _, r in ipairs(rows) do if r.name == "Noah Nelson" then rNoah = r end end
expect("F rows: Noah has no work today, and why", rNoah.status == "no work today (starving)" and rNoah.points == 0)
local nPrinted = #lines
expect("F openReport without the economy window: rows to the console, false", M.openReport(nil) == false
  and lastLine("[EmpireCrewWork] Mia Ramos: Reloading, skill 3, 9 points (1.5 left), wellbeing 115% (fed, rested, own bed), points spent") ~= nil
  and #lines > nPrinted)
EmpireCrewEconomy = {open = function() return true end}
expect("F openReport with the economy window: it opens", M.openReport(nil) == true)
EmpireCrewEconomy = {open = function() error("no screen") end}
expect("F openReport: a broken window says so and falls back", M.openReport(nil) == false
  and lastLine("could not open the Crew economy window") ~= nil)
EmpireCrewEconomy = nil

-- =========================== G. crew deaths ===========================
boot()
at(60, 8)
M.state().mig = {todo = {}}
local gHal, gHalZ = npc("Hal Hurt", {st = "hunting", occ = "hunter"})
local gDan, gDanZ = npc("Dan Gone", {st = "hunting", occ = "hunter"})
local gEve, gEveZ = npc("Eve Ok", {st = "hunting", occ = "hunter"})
local gMo, gMoZ = npc("Mo Grave", {st = "hunting", occ = "hunter"})
gHal.hp = 1
fire("EveryHours")
expect("G known: four, Hal hurt at the last look", M.state().known["uid-Hal"].hurt == true and M.state().known["uid-Dan"].hurt == false)
table.remove(crew, 1); table.remove(crew, 1); table.remove(crew, 2)
roster["uid-Hal"] = {dismissed = true, hour = W}
roster["uid-Dan"] = {dismissed = true, hour = W}
roster["uid-Mo"] = {dismissed = true, died = true, hour = W}
at(60, 9); fire("EveryHours")
expect("G hurt and gone to a brainless stone: a crew death, one line", M.state().loss ~= nil and countLines("crew death: ") == 2
  and lastLine("crew death: Hal Hurt -- the crew's wellbeing is lower for 7 days") ~= nil)
expect("G healthy and dismissed: no death; their records dropped", lastLine("crew death: Dan Gone") == nil
  and M.state().members["uid-Dan"] == nil and M.state().known["uid-Hal"] == nil)
expect("G a stone that says died counts too", lastLine("crew death: Mo Grave") ~= nil)
at(61, 8)
local me = M.member(gEve, gEveZ)
expect("G the next day: wellbeing -0.15 and 'lost a crew mate'", near(me.wb, 1.0) and me.whyLong:find("lost a crew mate", 1, true) ~= nil, me.wb)
at(67, 8)
expect("G a week later: back to 1.15", near(M.member(gEve, gEveZ).wb, 1.15))

-- =========================== H. refusals: MP, late load, no gate ===========================
mp = true
boot()
expect("H multiplayer: no lines, no wraps, says why", #Prod.Recipes.hunting == 1 and M.ready() == false
  and lastLine("[EmpireQoL] Crew work days: multiplayer: the server's recipe list rules, no work lines added") ~= nil)
mp = false
md, handlers, halos, lines = {}, {}, {}, {}
EmpireCrewReloader, EmpireCrewWork = nil, nil
newCrew()
assert(load(SRC2, "62_CrewReloader"))()
E._builtin = {}
assert(load(SRC, "75_CrewWork"))()
M = EmpireCrewWork
expect("H after NPC Crew's recipe snapshot: no lines added, says why", #Prod.Recipes.hunting == 1
  and lastLine("recipe catalogue was already taken") ~= nil)
md, handlers, halos, lines = {}, {}, {}, {}
EmpireCrewReloader, EmpireCrewWork = nil, nil
newCrew()
Prod.TakeInputs = nil
assert(load(SRC2, "62_CrewReloader"))()
assert(load(SRC, "75_CrewWork"))()
M = EmpireCrewWork
expect("H no TakeInputs to wrap: every work line put out of reach (tier 99), vanilla lines untouched",
  byName(Prod.Recipes.reloading, "5.56x45mm (Marz)").minTier == 99 and byName(Prod.Recipes.hunting, "Hunt Venison").minTier == 99
  and Prod.Recipes.reloading[1].minTier == 1 and Prod.Recipes.hunting[1].minTier == 1 and M.ready() == false)
-- 40 work lines + 3 pipeline lines whose goods exist here (Smith Scrap Salvage, Cut Small Sheets, Cut Planks)
expect("H ... and says so", lastLine("no work-point gate (NPC Crew has no PickNext / TakeInputs): 44 work lines blocked") ~= nil
  and lastLine("-- NOT gated: NPC Crew has no PickNext / TakeInputs") ~= nil, lastLine("work lines blocked"))

-- =========================== I. the source ===========================
expect("I no next() (Kahlua has none) and no table.sort", not SRC:find("%f[%w_]next%s*%(") and not SRC:find("table.sort", 1, true))
-- the one per-tick hook is the base read's (1 Dec 2026: a slice per tick while a read runs, added when it starts and
-- removed when it ends; crewpipes_test.lua checks it is off when idle)
local onTicks = 0
for _ in SRC:gmatch("OnTick") do onTicks = onTicks + 1 end
expect("I nothing per frame but the base read's slices", onTicks == 2 and SRC:find("Events.OnTick.Add(onTick)", 1, true)
  and SRC:find("Events.OnTick.Remove(onTick)", 1, true) and not SRC:find("OnPlayerUpdate", 1, true)
  and not SRC:find("OnRenderTick", 1, true), onTicks)
expect("I header: who asked, what NPC Crew did, design refs, performance, not verified",
  SRC:find("King:", 1, true) and SRC:find("WHAT NPC CREW DID", 1, true) and SRC:find("DESIGN", 1, true)
  and SRC:find("PERFORMANCE", 1, true) and SRC:find("NOT VERIFIED", 1, true))

-- =========================== J. mutations: each one must break a check above ===========================
local function mutated(find, repl)
  local a, b = SRC:find(find, 1, true)
  if not a then return nil end
  return SRC:sub(1, a - 1) .. repl .. SRC:sub(b + 1)
end
local function miaDay2(src)
  local ok, res = pcall(function()
    boot(src)
    at(52, 8)
    local b, z = npc("Mia Ramos", {st = "reloading", occ = "ex-soldier", plan = {{name = "9x19mm (Marz)", target = 40}, {name = ".38 Special (Marz)", target = 32}}})
    local planT = b.prodPlan
    local mm, why = workRun(z, 12)
    if not (joined(mm) == "9x19mm (Marz),.38 Special (Marz),9x19mm (Marz)" and why == "workdone" and b.prodPlan == planT) then
      return false end
    Prod.Start(z, "reloading", byName(Prod.Recipes.reloading, "9x19mm (Marz)"), 10)
    if not (b.prodJob == nil or b.prodJob.qty == 0) then return false end
    b.needs.hunger = 95
    b.prodPlan = {{name = "9x19mm (Marz)", target = 1000}}
    M.member(b, z).bal = 9
    if Prod.PickNext(z, b) ~= nil then return false end
    b.needs.hunger, b.needs.thirst = 0, 95
    if Prod.PickNext(z, b) ~= nil then return false end
    b.needs.thirst = 0
    local okS = Prod.Start(z, "reloading", byName(Prod.Recipes.reloading, "9x19mm (Marz)"), 10)
    if not (okS and b.prodJob.qty == 3) then return false end
    b.prodJob.finishHour = W + 1
    local before = M.member(b, z).bal
    Prod.TakeInputs(z, b)
    if not near(M.member(b, z).bal, before) then return false end
    return true
  end)
  return ok and res
end
expect("J the mutation scenario passes on the real source", miaDay2(SRC) == true)
local MUT = {
  {"no points taken for a batch", "m.bal = (tonumber(m.bal) or 0) - cost", "m.bal = (tonumber(m.bal) or 0)"},
  {"no taking turns", "for k = 1, #work do if work[k].name == last then start = k + 1 end end", ""},
  {"no hunger gate", "if nd.hunger >= CFG.STARVING then return \"workhungry\" end", ""},
  {"no thirst gate", "if nd.thirst >= CFG.STARVING then return \"workthirsty\" end", ""},
  {"her plan not put back", "            brain.prodPlan = plan\n            M._inPick = false", "            M._inPick = false"},
  {"Produce not capped", "qty = math.min(math.max(1, floor(tonumber(qty) or 1)), can)", ""},
  {"a running batch charged again", "if waiting and job.finishHour ~= nil then", "if job and job.finishHour ~= nil then"},
}
for _, mu in ipairs(MUT) do
  local src = mutated(mu[2], mu[3])
  if not src then expect("J mutation '" .. mu[1] .. "': its code was not found", false)
  else expect("J mutation '" .. mu[1] .. "' is caught", miaDay2(src) == false) end
end

-- E2's checks catch words from another point
expect("J the words probe passes unmutated", firstWord(wordsAt(nil, 50)) == "fed" and not wordsAt(nil, 0, 69):find("thirsty", 1, true)
  and firstWord(wordsAt(nil, 45, 0, "NPCRelax")) == "hungry")
expect("J mutation: \"hungry\" from 50 again -> the hunger-50 check fails",
  firstWord(wordsAt(mutated('(nd.hunger >= at and "hungry")', '(nd.hunger >= 50 and "hungry")'), 50)) ~= "fed")
expect("J mutation: \"thirsty\" from 50 again -> the thirst-69 check fails",
  wordsAt(mutated("elseif nd.thirst >= at then", "elseif nd.thirst >= 50 then"), 0, 69):find("thirsty", 1, true) ~= nil)
expect("J mutation: relaxing not read -> the relax check fails",
  firstWord(wordsAt(mutated('if type(b) == "table" and type(b.program) == "table" and b.program.name == "NPCRelax" then at = math.min(at, 40) end', ""),
    45, 0, "NPCRelax")) ~= "hungry")
expect("J mutation: the grant's words from the default point -> the grant check fails",
  (function()
    boot(mutated("    m.why = wordsOf(nd, hurt, bed, loss, true, needPoint(b))", "    m.why = wordsOf(nd, hurt, bed, loss, true, 50)"))
    at(30, 8)
    local b, z = npc("Vera Hall", {st = "reloading", plan = {{name = "9x19mm (Marz)", target = 40}}})
    M.member(b, z)
    b.needs.hunger = 60
    at(31, 1); fire("EveryHours")
    return firstWord(M.member(b, z).why) ~= "fed"
  end)())

expect("no brain lookup for a crew member away from the map (King's 1 Dec log)", NIL_BRAIN_CALLS == 0)
realprint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then os.exit(1) end
