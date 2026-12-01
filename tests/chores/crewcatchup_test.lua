-- Mock test for 81_CrewCatchUp.lua (1 Dec 2026): a crew member's missed work days are settled when the member's body
-- is back at the base. King: "also teh crew away thing is kinda fucked beacuse they stop logging when im away... like do
-- they still do the jbo? didnt we say we can fake it by sure we dont render it but it all calculates after them
-- rendering in?"
-- Covers: the days settled after N hours away (equal to the same days worked live), pipeline inputs running out (the
-- fallback line, "short of"), food and water charged from base storage at NPC Crew's needs rate (a meal, a drink, none:
-- starving / parched, a barrel drawn down), the daily batch limit, the 7-day cap, never paying twice (two stream-ins,
-- a reload after the settle, a reload and a lost body in the middle of one, a day granted meanwhile, 75's hourly pass
-- running first on the day of the return), fishing skipped, an away member (no body) and a member with no body while
-- King is in the base, the keep target, fresh meat, the sorter's box, horde nights, the books (76) on the settled days,
-- the slicing over ticks, the words for King. Mutation probes at the end.
-- Stand-ins: NPC Crew and base storage as in crewpipes_test.lua, plus food items (Food: getHungChange, getOffAgeMax,
-- isRotten), NPC Crew's water spots (Base.SpotsCached, Base.P.water, Water.IsVessel / HasFluid / IsEndless; a lake, a
-- barrel), OptStore's NeedsRateMult, 74's horde count, and a recording stand-in for 76 (or the real 76).
-- 2 Dec 2026: with 84_CrewHunger (the 6th argument) a day away is two meals of 1,100 kcal, paid by calories (H below).
-- Run: NODE_PATH=$HOME/node_modules node tests/chores/runner.js EmpireQoL/42/media/lua/client/81_CrewCatchUp.lua \
--          tests/chores/crewcatchup_test.lua EmpireQoL/42/media/lua/client/75_CrewWork.lua \
--          EmpireQoL/42/media/lua/client/62_CrewReloader.lua EmpireQoL/42/media/lua/client/76_CrewEconomy.lua \
--          EmpireQoL/42/media/lua/client/84_CrewHunger.lua EmpireQoL/42/media/lua/client/84_CrewThirst.lua
-- 2 Dec 2026: with 84_CrewThirst (the 7th argument) a day away is 2 l of water, each drink paid by its litres (W below).
assert(type(SRC2) == "string" and SRC2:find("EmpireCrewWork", 1, true), "75_CrewWork.lua as the 3rd argument")
assert(type(SRC3) == "string" and SRC3:find("EmpireCrewReloader", 1, true), "62_CrewReloader.lua as the 4th argument")
assert(type(SRC4) == "string" and SRC4:find("EmpireCrewEconomy", 1, true), "76_CrewEconomy.lua as the 5th argument")
assert(type(SRC5) == "string" and SRC5:find("EmpireCrewHunger", 1, true), "84_CrewHunger.lua as the 6th argument")
assert(type(SRC6) == "string" and SRC6:find("EmpireCrewThirst", 1, true), "84_CrewThirst.lua as the 7th argument")
local lines = {}
local realprint = print
function print(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end; lines[#lines + 1] = table.concat(t, " ") end
local function lastLine(pat) for i = #lines, 1, -1 do if lines[i]:find(pat, 1, true) then return lines[i] end end return nil end
local n, fails = 0, 0
local function expect(name, c, detail)
  n = n + 1
  if c then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name .. (detail ~= nil and (" -- " .. tostring(detail)) or "")) end
end
local function near(a, b, tol) return type(a) == "number" and math.abs(a - b) < (tol or 1e-6) end
local function joined(t) return table.concat(t, ",") end
local mp = false
function isClient() return mp end
local halos = {}
HaloTextHelper = {addTextWithArrow = function(_, m, _, _, col) halos[#halos + 1] = {msg = m, col = col} end,
  getColorRed = function() return "red" end, getColorGreen = function() return "green" end}
local function jlist(t) return {size = function() return #t end, get = function(_, i) return t[i + 1] end,
  contains = function(_, v) for _, x in ipairs(t) do if x == v then return true end end return false end} end
local KNOWN = {}
local PLAYER = {cls = {IsoGameCharacter = true, IsoPlayer = true}}
function PLAYER.getPlayerNum() return 0 end
function PLAYER.getKnownRecipes() return jlist(KNOWN) end
function getSpecificPlayer() return PLAYER end
function instanceof(o, cls) return type(o) == "table" and type(o.cls) == "table" and o.cls[cls] == true end
ResourceLocation = {of = function(s) return s end}
ItemTag = {get = function(s) return s end}

-- ---- clock ----
local W = 0
local function at(day, hour) W = (day - 1) * 24 + hour end
function getGameTime() return {getWorldAgeHours = function() return W end, getTimeOfDay = function() return W % 24 end} end

-- ---- item scripts ----
local AMP = "ammomaker.ammomaker_"
local SCRIPTS = {}
local VANILLA = {"SWMG.9x19_Bullet", "SWMG.38_Bullet", "SWMG.45_Bullet", "SWMG.44_Bullet", "SWMG.357_Bullet",
  "SWMG.50_Bullet", "SWMG.12Gauge_Shell_Buckshot", "SWMG.12Gauge_Shell_Slug", "SWMG.556x45_Bullet", "SWMG.223_Bullet",
  "SWMG.762x39_Bullet", "SWMG.545x39_Bullet", "SWMG.3030_Bullet", "SWMG.762x51_Bullet", "SWMG.308_Bullet",
  "SWMG.3006_Bullet", "SWMG.762x54_Bullet",
  "Base.Venison", "Base.Beef", "Base.Rabbitmeat", "Base.DeerLeather_Fur", "Base.AnimalBone", "Base.ScrapMetal",
  "Base.SmallSheetMetal", "Base.SheetMetal", "Base.Plank", "Base.Nails", "Base.Bandage", "Base.Pills", "Base.Antibiotics",
  "Base.GunPowder", "Base.Battery", "Base.ElectronicsScrap", "Base.ElectricWire", "Base.Thread", "Base.LeatherStrips",
  "Base.DenimStrips", "Base.RippedSheets", "Base.MetalBar", "Base.MetalPipe", "Base.Log", "Base.CharcoalCrafted",
  "Base.Charcoal", "Base.Stone2", "Base.Nettles", "Base.Comfrey", "Base.Clay", "Base.TinCanEmpty", "Base.Salt",
  "Base.Dung_Cow", "Base.Dung_Chicken", "Base.SheetPaper2", "Base.CarrotSeed", "Base.CarrotBagSeed2", "Base.TomatoSeed",
  "Base.LightBulb", "Base.BlowTorch", "Base.PropaneTank", "Base.BookFirstAid1", "Base.BookCarpentry1", "Base.Toolbox",
  "Base.HamRadio1", "Base.RadioRed", "Base.CarBatteryCharger", "Base.BookElectrician1", "Base.Bag_BigHikingBag",
  "Base.Jacket_Leather", "Base.MechanicMag1", "Base.MechanicMag2", "Base.MechanicMag3", "Base.Screws",
  "Base.Fertilizer", "Base.Cricket", "Base.Dung_Pig"}
for i = 1, 5 do VANILLA[#VANILLA + 1] = "Base.BookMechanic" .. i; VANILLA[#VANILLA + 1] = "Base.BookMetalWelding" .. i end
for _, p in ipairs({"OldTire", "NormalTire", "ModernTire", "CarBattery", "OldBrake", "NormalBrake", "ModernBrake",
  "NormalSuspension", "ModernSuspension", "OldCarMuffler", "NormalCarMuffler", "ModernCarMuffler", "SmallGasTank",
  "NormalGasTank", "BigGasTank", "FrontWindow", "RearWindow", "Windshield", "RearWindshield", "FrontCarDoor",
  "RearCarDoor", "RearCarDoorDouble", "EngineDoor", "TrunkDoor"}) do
  for t = 1, 3 do VANILLA[#VANILLA + 1] = "Base." .. p .. t end
end
local AMMOMAKER = {"Nitre", "CharcoalPowder", "Sulfur", "Potash", "PotassiumChlorate", "PrimerCompound", "Stibnite",
  "BirdExcrement", "BirdFeather", "FilterPaper", "WoodAsh", "Salt", "RecBrass", "RecPlastic", "GunPowderGrains",
  "PrimerCupsS", "PrimerCupsM", "PrimerCupsL", "PrimerS", "PrimerM", "PrimerL", "BulletRifleS", "BulletRifleM",
  "BulletHandgunS", "BulletHandgunM", "BulletHandgunL", "Balls00", "Slug12", "HullShotgunS", "HullFiredShotgunS"}
for _, c in ipairs({"BottleneckS", "BottleneckM", "BottleneckMRim", "StraightS", "StraightM", "StraightL", "StraightMRim", "StraightLRim"}) do
  AMMOMAKER[#AMMOMAKER + 1] = "Casing" .. c; AMMOMAKER[#AMMOMAKER + 1] = "Casing" .. c .. "Old"
end
local function setScripts(noAM)
  SCRIPTS = {}
  for _, ft in ipairs(VANILLA) do SCRIPTS[ft] = true end
  if not noAM then for _, t in ipairs(AMMOMAKER) do SCRIPTS[AMP .. t] = true end end
end
function getScriptManager() return {FindItem = function(_, ft) return SCRIPTS[ft] and {ft = ft} or nil end} end

-- ---- items and containers ----
local DEF_USES = {[AMP .. "GunPowderGrains"] = 100, ["Base.GunPowder"] = 10, [AMP .. "PrimerCompound"] = 1000,
  [AMP .. "PrimerCupsS"] = 1000, [AMP .. "PrimerCupsM"] = 1000, [AMP .. "PrimerCupsL"] = 1000, ["Base.Fertilizer"] = 8}
local CAT = {["Base.CarrotSeed"] = "Gardening", ["Base.CarrotBagSeed2"] = "Gardening", ["Base.TomatoSeed"] = "Gardening"}
local WEIGHT = {["Base.CarrotSeed"] = 0.02, ["Base.TomatoSeed"] = 0.02, ["Base.Cricket"] = 0.1}   -- vanilla Weight
local IT = {}; IT.__index = IT
function IT:getFullType() return self.ft end
function IT:isFavorite() return self.fav == true end
function IT:getDisplayCategory() return self.cat end
function IT:getCurrentUses() return self.uses end
function IT:setCurrentUses(k) self.uses = k end
function IT:getUseDelta() return 1 / (DEF_USES[self.ft] or 1) end
function IT:hasTag(t) return self.tags[t] == true end
function IT:getMetalValue() return self.mv or 0 end
function IT:getActualWeight() return self.w or 0.1 end
function IT:getCondition() return self.cond or 100 end
function IT:isEquipped() return false end
function IT:isRanged() return self.ranged == true end
function IT:getTeachedRecipes() if self.teach == "boom" then error("no recipe list") end return self.teach and jlist(self.teach) or nil end
function IT:isCustomName() return self.custom == true end
function IT:getCustomPages() return nil end
function IT:getNbrOfCoveredParts() return self.parts or 2 end
function IT:getBiteDefense() return self.bite or 0 end
function IT:getScratchDefense() return self.scratch or 0 end
function IT:getModData() self.md = self.md or {}; return self.md end
local function item(ft, o)
  o = o or {}
  local it = setmetatable({ft = ft, cat = o.cat or CAT[ft] or "Material", tags = o.tags or {}, cls = o.cls or {}}, IT)
  for k, v in pairs(o) do if rawget(it, k) == nil then it[k] = v end end
  if it.uses == nil and DEF_USES[ft] then it.uses = DEF_USES[ft] end
  if it.w == nil then it.w = WEIGHT[ft] end
  return it
end

local SQ, CNT, BOX, BOX2, ROWS, ZONE, FEEDERS, BEDS, STNS
local SQM = {}; SQM.__index = SQM
function SQM:getX() return self.x end
function SQM:getY() return self.y end
function SQM:getZ() return 0 end
function SQM:getObjects() return jlist(self.objs) end
function SQM:haveElectricity() return self.power == true end
function SQM:hasGridPower() return false end
function SQM:isInARoom() return true end
local function square(x, y)
  local k = x .. "," .. y .. ",0"
  if not SQ[k] then SQ[k] = setmetatable({x = x, y = y, objs = {}}, SQM) end
  return SQ[k]
end
function getCell() return {getGridSquare = function(_, x, y, z) return SQ[x .. "," .. y .. "," .. (z or 0)] end} end
local CT = {}; CT.__index = CT
function CT:getItems() return jlist(self.items) end
function CT:getType() return self.ctype end
function CT:getParent() return self.parent end
function CT:getContainingItem() return nil end
function CT:getCapacity() return self.cap or 1000 end
function CT:getCapacityWeight() local w = 0; for _, x in ipairs(self.items) do w = w + (x.w or 0.1) end return w end
function CT:contains(it) for _, x in ipairs(self.items) do if x == it then return true end end return false end
function CT:Remove(it)
  for i, x in ipairs(self.items) do
    if x == it then table.remove(self.items, i); if self.store then CNT[x.ft] = CNT[x.ft] - 1 end return end
  end
end
function CT:AddItem(x)
  local it = x
  if type(x) == "string" then if not SCRIPTS[x] then return nil end it = item(x) end
  it.born = W
  self.items[#self.items + 1] = it
  if self.store then CNT[it.ft] = (CNT[it.ft] or 0) + 1 end
  return it
end
local function cont(ctype, x, y, o)
  o = o or {}
  local sq = square(x, y)
  local c = setmetatable({ctype = ctype, items = {}, store = o.store, sq = sq}, CT)
  local obj = {getSquare = function() return sq end, getContainer = function() return c end, getSprite = function() return nil end}
  c.obj = obj
  c.parent = o.parent or obj
  sq.objs[#sq.objs + 1] = obj
  return c
end
local function storeBox(ctype, x, y) local c = cont(ctype, x, y, {store = true}); ROWS[#ROWS + 1] = c; return c end
local function put(c, ft, k, o) local it; for _ = 1, k or 1 do it = item(ft, o); c:AddItem(it) end return it end
local function cntIn(c, ft) local k = 0; for _, x in ipairs(c.items) do if x.ft == ft then k = k + 1 end end return k end
local function cnt(ft) return CNT[ft] or 0 end
-- a built workstation: an object whose sprite has a name (vanilla's entity tiles)
local function station(sprite, x, y)
  local sq = square(x, y)
  local obj = {getSprite = function() return {getName = function() return sprite end} end}
  sq.objs[#sq.objs + 1] = obj
  STNS[#STNS + 1] = {sq = sq, obj = obj}
  return obj
end
local M
local function clearStations()
  for _, s in ipairs(STNS) do for i = #s.sq.objs, 1, -1 do if s.sq.objs[i] == s.obj then table.remove(s.sq.objs, i) end end end
  STNS = {}
  if M and M._stn then for k in pairs(M._stn) do M._stn[k] = nil end end
end
local function newBase()
  SQ, CNT, ROWS, FEEDERS, BEDS, STNS = {}, {}, {}, {}, {}, {}
  BOX = storeBox("crate", 6079, 5228)
  BOX2 = storeBox("shelves", 6080, 5228)
  ZONE = {name = "base", z = 0, parts = {{x1 = 6070, y1 = 5220, x2 = 6095, y2 = 5240}}}
  station("crafted_01_112", 6072, 5222)   -- a primitive furnace
  station("crafted_02_25", 6073, 5222)    -- an Advanced Forge
  station("crafted_01_126", 6074, 5222)   -- a charcoal pit
end
function instanceItem(ft) if not SCRIPTS[ft] then return nil end return item(ft) end
local MS, MS_STEP = 0, 0   -- getTimestampMs: MS_STEP ms pass per call (a slow read)
function getTimestampMs() MS = MS + MS_STEP; return MS end

-- ---- save data, events ----
local md, handlers
ModData = {getOrCreate = function(k) md[k] = md[k] or {}; return md[k] end, get = function(k) return md[k] end}
Events = setmetatable({}, {__index = function(t, k)
  local ev = {Add = function(f) handlers[k] = handlers[k] or {}; handlers[k][#handlers[k] + 1] = f end,
    Remove = function(f) local l = handlers[k] or {}; for i = #l, 1, -1 do if l[i] == f then table.remove(l, i) end end end}
  rawset(t, k, ev); return ev end})
local function fire(ev, ...) local l = {}; for i, f in ipairs(handlers[ev] or {}) do l[i] = f end; for _, f in ipairs(l) do f(...) end end
local function onTicks() return #(handlers.OnTick or {}) end

-- Ammo Maker's places (a container on a square, listed in its ModData list)
local function amPlace(ctype, list, x, y)
  local c = cont(ctype, x, y)
  md[list] = md[list] or {}
  md[list][#md[list] + 1] = x .. "," .. y .. ",0"
  if ctype == "ammomaker_BirdFeeder" then FEEDERS[#FEEDERS + 1] = c elseif ctype == "ammomaker_NitreBed" then BEDS[#BEDS + 1] = c end
  return c
end
-- Ammo Maker for one game hour: a feeder turns up to 2 seeds or insects into droppings, one per 20 g (5:00-21:00); a bed
-- turns each dung or plant
-- into nitre 7 days after it went in (cow 0.8, pig 0.7, sheep 0.5, rabbit 0.3, nettles and comfrey 0.1)
local BED_VALUE = {["Base.Dung_Cow"] = 0.8, ["Base.Dung_Pig"] = 0.7, ["Base.Dung_Sheep"] = 0.5, ["Base.Dung_Rabbit"] = 0.3,
  ["Base.Nettles"] = 0.1, ["Base.Comfrey"] = 0.1}
local AMOUT = {drop = 0, bed = 0}   -- what the feeders and beds made (the 14-day run's nitre supply)
local function amHour(h)
  if h >= 5 and h < 21 then
    for _, f in ipairs(FEEDERS) do
      local k = 0
      for i = #f.items, 1, -1 do
        local it = f.items[i]
        if k < 2 and (it.ft:find("Seed", 1, true) or it.ft == "Base.Cricket") then
          table.remove(f.items, i); k = k + 1
          for _ = 1, math.max(1, math.floor((it.w or 0.02) / 0.02 + 0.5)) do f:AddItem(AMP .. "BirdExcrement"); AMOUT.drop = AMOUT.drop + 1 end
        end
      end
    end
  end
  for _, b in ipairs(BEDS) do
    for i = #b.items, 1, -1 do
      local it = b.items[i]
      if BED_VALUE[it.ft] and W - it.born >= 168 then
        table.remove(b.items, i)
        b.credit = (b.credit or 0) + BED_VALUE[it.ft]
      end
    end
    while (b.credit or 0) >= 1 - 1e-9 do b.credit = b.credit - 1; b:AddItem(AMP .. "Nitre"); AMOUT.bed = AMOUT.bed + 1 end
  end
end

-- ---- NPC Crew stand-in (as crewwork_test.lua; finished goods land in base storage, rounds on a counter) ----
local function rcopy(v) if type(v) ~= "table" then return v end local c = {}; for k, x in pairs(v) do c[k] = rcopy(x) end; return c end
local stock, crew
local SITE = {x = 6079, y = 5228, z = 0}
local Prod, E
local function crateHas(b, inputs)
  for k, need in pairs(inputs or {}) do if ((b.crate or {})[k] or 0) < need then return false end end
  return true
end
local function newCrew()
  stock, crew = {}, {}
  Prod = {PLAN_MAX = 6, OutputMult = 1, TimeMult = 1 / 3, Recipes = {
    reloading = {{ name = "9mm Rounds", inputs = {["Base.GunPowder"] = 1, ["Base.ScrapMetal"] = 1}, output = "Base.Bullets9mm", outCount = 10, time = 1, minTier = 1 }},
    hunting = {{ name = "Smoked Jerky", inputs = {["Base.Steak"] = 2, ["Base.Salt"] = 1}, output = "Base.BeefJerky", outCount = 3, time = 3, minTier = 1 }},
    science = {{ name = "Painkillers", inputs = {["Base.Disinfectant"] = 2}, output = "Base.Pills", outCount = 2, time = 1, minTier = 1 }},
    chemistry = {{ name = "Alcohol Bandages", inputs = {["Base.Bandage"] = 1, ["Base.Disinfectant"] = 1}, output = "Base.AlcoholBandage", outCount = 1, time = 1, minTier = 2 }},
    mechanical = {{ name = "Metal Pipe", inputs = {["Base.ScrapMetal"] = 4}, output = "Base.MetalPipe", outCount = 1, time = 1, minTier = 2 }},
    carpentry = {{ name = "Planks", inputs = {["Base.Log"] = 1}, output = "Base.Plank", outCount = 3, time = 1, minTier = 1 }},
    tailoring = {{ name = "Twine", inputs = {["Base.RippedSheets"] = 2}, output = "Base.Twine", outCount = 2, time = 1, minTier = 1 }},
    smithing = {{ name = "Nails", inputs = {["Base.ScrapMetal"] = 1}, output = "Base.Nails", outCount = 5, time = 1, minTier = 1 }},
  }}
  function Prod.PlanMax(st) local k = #(Prod.Recipes[st] or {}); return (k > Prod.PLAN_MAX) and k or Prod.PLAN_MAX end
  function Prod.InvalidatePlanRows() end
  function Prod.RecipeByName(st, name)
    for _, r in ipairs(Prod.Recipes[st] or {}) do if r.name == name then return r end end
    return nil
  end
  function Prod.BatchOf(r, qty) return math.max(1, math.ceil((r.outCount or 1) * (qty or 1) * (Prod.OutputMult or 1))) end
  function Prod.GetStationType(b) return b.st end
  function Prod.StationTier(b) if not b.st then return nil end return b.tier or 1 end
  function Prod.Plan(b) if type(b.prodPlan) ~= "table" then b.prodPlan = {} end return b.prodPlan end
  function Prod.SetPlanTarget() return true end
  function Prod.MovePlanItem() return true end
  function Prod.StockOf(site, ft, z) if stock[ft] ~= nil then return stock[ft], false end return cnt(ft), false end
  function Prod.LineIssue(b, r)
    if (r.minTier or 1) > (b.tier or 1) then return "tier" end
    if not crateHas(b, r.inputs) then return "nomats" end
    return nil
  end
  function Prod.PickNext(z, b)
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
    local totals = {}
    for t, c in pairs(r.inputs) do totals[t] = c end
    b.prodJob = {output = r.output, count = Prod.BatchOf(r, 1), name = r.name, qty = 1, inputs = totals, auto = true}
    return true
  end
  function Prod.TakeInputs(z, b)
    local job = b.prodJob
    if type(job) ~= "table" then return false end
    if job.finishHour then return true end
    if not crateHas(b, job.inputs) then return false, nil, true end
    job.finishHour = W + 1
    return true
  end
  function Prod.Update(z)
    local b = BanditBrain.Get(z)
    local job = b.prodJob
    if type(job) ~= "table" or not job.finishHour then return false end
    if job.output:find("^SWMG%.") then stock[job.output] = (stock[job.output] or 0) + job.count
    else for _ = 1, job.count do BOX:AddItem(job.output) end end
    b.prodJob = nil
    return true
  end
  function Prod.Start(z, st, r, qty)
    local b = BanditBrain.Get(z)
    b.prodJob = {output = r.output, count = Prod.BatchOf(r, qty), name = r.name, qty = qty, inputs = {}}
    return true, "On it"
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
    Base = {HandState = function(b, key) if key == "bed" then return b.bed end return nil end, Zone = function() return ZONE end},
    Zones = {Contains = function(_, x) return x < 7000 end},
    Haul = {FindSite = function(z) return z and z.site or nil end},
    AtBase = function(z) return z.site, z.site ~= nil end,
    BeaconRegistry = {KeyFor = function(x, y, zz) return x .. "," .. y .. "," .. (zz or 0) end},
    Persistence = {RecordSoon = function() end},
    RosterStore = {Store = function() return {} end},
    MayCommand = function() return true end,
  }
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
    occupationName = "office worker", bed = o.bed or "home", prodPlan = o.plan, prodAuto = true,
    prodCrate = "crate", program = {name = o.prog or "NPCWork"}, crate = {}, health = 2, hp = 2}
  local z = {brain = b, site = SITE}
  function z.getHealth() return b.hp end
  crew[#crew + 1] = {brain = b, zombie = z, away = o.away == true}
  return b, z
end


-- ---- food (vanilla-like: a tin keeps, venison spoils in days) ----
local FOOD = {
  ["Base.TinnedBeans"] = {cls = {Food = true}, hc = -20, off = 1e9, kcal = 560},
  ["Base.Crisps"] = {cls = {Food = true}, hc = -10, off = 1e9, kcal = 150},
  ["Base.Venison"] = {cls = {Food = true}, hc = -30, off = 2, kcal = 400},
  ["Base.Stew"] = {cls = {Food = true}, hc = -100, off = 1e9, kcal = 5000},   -- a big pot
}
function IT:getHungChange() return self.hc or 0 end
function IT:getCalories() return self.kcal or 0 end
function IT:multiplyFoodValues(f) self.hc, self.kcal = (self.hc or 0) * f, (self.kcal or 0) * f end   -- vanilla Food
function IT:getOffAgeMax() return self.off or 1e9 end
function IT:isRotten() return self.rotten == true end
local function food(ft, extra) local o = rcopy(FOOD[ft]); for k, v in pairs(extra or {}) do o[k] = v end; return o end
function instanceItem(ft) if not SCRIPTS[ft] then return nil end return item(ft, FOOD[ft] and rcopy(FOOD[ft]) or nil) end

-- ---- NPC Crew's water spots: a lake (endless), a barrel (a vessel holding litres) ----
local SPOTS = {}
local function waterAt(x, y, o)
  o = o or {}
  o.water = true
  local sq = square(x, y)
  sq.objs[#sq.objs + 1] = o
  SPOTS[#SPOTS + 1] = {x = x, y = y, z = 0}
  return o
end
local function barrel(x, y, litres)
  local o = {vessel = true, amt = litres, drawn = {}}
  function o.getFluidContainer(self) return {getAmount = function() return self.amt end} end
  function o.moveFluidToTemporaryContainer(self, l) self.amt = self.amt - l; self.drawn[#self.drawn + 1] = l; return {tmp = l} end
  return waterAt(x, y, o)
end
FluidContainer = {DisposeContainer = function() end}

-- ---- 76 stand-in: what was booked, on which day ----
local BOOK
local function econMock()
  BOOK = {job = {}, ate = {}, drank = {}}
  EmpireCrewEconomy = {
    noteJob = function(b, job, st, z, day) BOOK.job[#BOOK.job + 1] = {b = b, out = job.output, n = job.count, st = st, day = day} end,
    noteAte = function(b, ft, away, day) BOOK.ate[#BOOK.ate + 1] = {b = b, ft = ft, away = away, day = day} end,
    noteDrank = function(b, day, l) BOOK.drank[#BOOK.drank + 1] = {b = b, day = day, l = l} end,
  }
end
local function booked(kind, day) local k = 0; for _, x in ipairs(BOOK[kind]) do if x.day == day then k = k + 1 end end return k end

local function crewEntry(b) for _, e in ipairs(crew) do if e.brain == b then return e end end return nil end
local NEEDS_MULT, HN = 0, 0
local C
-- the loaded files: 62, 75, (76), 81. o.keep: a saved game loaded again (ModData as saved; the world and the crew kept)
local function boot(o)
  o = o or {}
  local keepCrew, keepStock = crew, stock
  handlers, halos, lines = {}, {}, {}
  if o.keep then
    md = o.keep
  else
    md = {}
    md.EmpireCrewWork = {mig = {todo = {}}}   -- the one-time switch is done (crewwork_test.lua)
    if o.pipes == false then md.EmpireCrewWork.pipes = false end
  end
  EmpireCrewReloader, EmpireCrewWork, EmpireCrewEconomy, EmpireCrewCatchUp, EmpireCrewHunger = nil, nil, nil, nil, nil
  EmpireCrewThirst = nil
  EmpireSortAll = {storage = {}}   -- the sorter without its homeFor (o.homeFor plays the sorter's)
  if o.homeFor then EmpireSortAll.storage.homeFor = o.homeFor end
  MS_STEP = 0
  NIL_BRAIN_CALLS = 0
  SandboxVars = {ammomakerOptions = {Primers = false, BrassDoorknobs = false}}
  ammoMakerAmmoData, ammoMakerAmmoParts = nil, nil
  KNOWN = {}
  setScripts()
  for ft in pairs(FOOD) do SCRIPTS[ft] = true end
  newCrew()
  if o.keep then
    crew, stock = keepCrew, keepStock
  else
    newBase()
    SPOTS = {}
    if o.water == "barrel" then barrel(6086, 5230, o.litres or 2)
    elseif o.water ~= "none" then waterAt(6086, 5230) end   -- a lake by the base
    HN = 0
  end
  NEEDS_MULT = o.needs or 0
  -- NPC Crew's needs table as 3.14.93.1 has it (shared/BanditsNPCNeeds.lua:34 Rate, GetCritical 70); o.rate / o.crit
  -- change it (the catch-up must read these, not numbers of its own); o.noNeeds: not readable
  if not o.noNeeds then
    local crit = o.crit or 70
    BanditsNPC.Needs = {Rate = {hunger = o.rate or 1.2, thirst = 2.0}, Critical = crit, GetCritical = function() return crit end}
  end
  BanditsNPC.OptStore = function() return {NeedsRateMult = NEEDS_MULT} end
  BanditsNPC.Base.SpotsCached = function() return {bathroom = SPOTS} end   -- NPC Crew's list: "bathroom" (Base.lua:46)
  BanditsNPC.Base.P = {water = function(x) return type(x) == "table" and x.water == true end}
  -- o.clean == false: NPC Crew's CleanWaterAt calls every spot not clean (a lake: tainted)
  BanditsNPC.Routine = (o.clean == false) and {CleanWaterAt = function() return false end} or nil
  BanditsNPC.Water = {IsVessel = function(x) return x.vessel == true end, IsEndless = function(x) return x.endless == true end,
    HasFluid = function(x) if x.vessel then return (x.amt or 0) > 0 end return true end}
  BanditsNPC.FoodRules = o.fr
  -- Collect: an away member has no body; a missing one (NPC Crew's RESTORE_NEAR: King in the base, the post too far
  -- to rebuild) has no body either, without the away flag
  BanditsNPC.Squad.Collect = function()
    local out = {}
    for _, e in ipairs(crew) do
      out[#out + 1] = {brain = e.brain, zombie = (not e.away and not e.missing) and e.zombie or nil, away = e.away, name = e.brain.fullname}
    end
    return out
  end
  EmpireHordeNight = {state = function() return {count = HN} end}
  assert(load(SRC3, "62_CrewReloader"))()
  local f, err = load(o.src75 or SRC2, "75_CrewWork")
  if not f then error(err) end
  f()
  M = EmpireCrewWork
  if o.econ then assert(load(SRC4, "76_CrewEconomy"))() else econMock() end
  if o.hunger then assert(load(o.src84 or SRC5, "84_CrewHunger"))() end
  if o.thirst then assert(load(o.src84t or SRC6, "84_CrewThirst"))() end
  local g, err2 = load(o.src or SRC, "81_CrewCatchUp")
  if not g then error(err2) end
  g()
  C = EmpireCrewCatchUp
  return C
end
local function P() return BanditsNPC.Production end
local function byName(list, nm) for _, r in ipairs(list or {}) do if r.name == nm then return r end end return nil end

-- NPCWork's loop: pick, start, take, finish -- until PickNext says why not. TakeInputs false without a wait: the auto
-- job is dropped and she picks again (NPC Crew's NPCWork)
-- the base's read in first (a slice per tick since 2 Dec 2026: a worker picking before it is in gets no chain lines and
-- picks again a moment later)
local function settle(z)
  M.baseFor(z)
  for _ = 1, 100000 do
    local any = false
    for _ in pairs(M._reads) do any = true end
    if not any then break end
    fire("OnTick")
  end
end
local function workRun(z, max)
  settle(z)
  local b = z.brain
  local made = {}
  for _ = 1, (max or 40) do
    local r, why = P().PickNext(z, b)
    if not r then b.prodPause = why; return made, why end
    local ok, reason = P().AutoStart(z, b, r)
    if not ok then b.prodPause = reason; return made, reason end
    local took, _, twait = P().TakeInputs(z, b)
    if took then
      P().Update(z)
      made[#made + 1] = r.name
    elseif not twait and b.prodJob and b.prodJob.auto then
      b.prodJob = nil
    end
  end
  return made, "max"
end
-- the base read anew (what the next game hour would read), for a test that changed storage by hand within the hour
local function freshBase(z) for k in pairs(M._bc) do M._bc[k] = nil end; settle(z); return M.baseFor(z) end
-- the base read a slice per tick: ticks until no read is in progress (how many it took)
local function reading() for _ in pairs(M._reads) do return true end return false end
local function drain(max)
  local t = 0
  while reading() and t < (max or 100000) do fire("OnTick"); t = t + 1 end
  return t
end
-- a game hour turns (the hourly pass waits for the hour's read, which runs a slice per tick)
local function hourly() fire("EveryHours"); return drain() end
-- the hour's read in: the first ask starts it, its slices run (what a worker coming back a moment later reads)
local function readIn(z) M.baseFor(z); return drain() end
local function seq(t) local i = 0; return function() i = i % #t + 1; return t[i] end end
local function lcg(seed) local s = seed; return function() s = (s * 1103515245 + 12345) % 2147483648; return s / 2147483648 end end

-- ---- the catch-up's own helpers ----
local TAG = "[EmpireCrewCatchUp] "
local SMITH = {{name = "Smith Nails", target = 500}}
local function away(b, on) crewEntry(b).away = on end
local function look() fire("EveryTenMinutes") end
-- the settle's ticks: until no settle and no base read runs (how many ticks it took)
local function settle(max)
  local t = 0
  while (C.ticking() or reading()) and t < (max or 100000) do fire("OnTick"); t = t + 1 end
  return t
end
local function memberOf(b) return M.state().members[b.npcUid] end
local function gdHas(m, day) local k = 0; for _, g in ipairs(m.gd or {}) do if g == day then k = k + 1 end end return k end
local function cuLines() local out = {}; for _, l in ipairs(lines) do if l:find(TAG, 1, true) then out[#out + 1] = l end end return out end
local function haloText() local t = {}; for _, h in ipairs(halos) do t[#t + 1] = h.msg end; return table.concat(t, " | ") end

-- the smith: day 1 worked live (from 9:00), away from then on, back on day `back` at 9:00. o.needs: NeedsRateMult
local function scA(o)
  o = o or {}
  boot({src = o.src, src75 = o.src75, pipes = o.pipes or false, needs = o.needs, homeFor = o.homeFor, water = o.water,
    litres = o.litres, fr = o.fr, econ = o.econ, rate = o.rate, crit = o.crit, noNeeds = o.noNeeds, hunger = o.hunger, src84 = o.src84,
    thirst = o.thirst, src84t = o.src84t, clean = o.clean})
  for k, v in pairs(o.cfg or {}) do C.CFG[k] = v end
  for _, x in ipairs(o.food or {}) do put(x.box or BOX2, x.ft, x.n, food(x.ft, x.o)) end
  local b, z = npc(o.name or "Sam Smith", {st = o.st or "smithing", plan = rcopy(o.plan or SMITH), prog = o.prog})
  at(1, 9)
  if not o.noWork then workRun(z) end
  fire("EveryHours"); look()
  local m = memberOf(b)
  local r = {b = b, z = z, m = m, day1 = cnt("Base.Nails"), bal1 = m and m.bal}
  away(b, true)
  local back = o.back or 5
  for d = 2, back - 1 do
    at(d, 9); look(); fire("EveryHours")             -- the game runs on without the body
    if o.meanwhile then o.meanwhile(d, b, z, m) end
  end
  at(back, 9)
  if o.before then o.before(b, z, m) end
  away(b, false)
  if o.hourFirst then fire("EveryHours") end         -- 75's hourly pass before this look (the order is the engine's)
  r.onTicks0 = onTicks()
  look()
  r.stamped = m and type(m.cu) == "table" and m.cu.day
  r.pend = m and type(m.cu) == "table" and m.cu.pend ~= nil
  r.ticking = C.ticking()
  if o.during then o.during(r) else r.ticks = settle() end
  r.nails, r.bal = cnt("Base.Nails"), m and m.bal
  r.console = lastLine(TAG .. (o.name or "Sam Smith"))
  r.halo = haloText()
  r.last = m and C.lastOf(m)
  r.onTicks = onTicks()
  return r
end

-- the same smith working days 2-4 live (NPC Crew's NPCWork loop), for the comparison
local function scLive()
  boot({pipes = false})
  local b, z = npc("Sam Smith", {st = "smithing", plan = rcopy(SMITH)})
  at(1, 9); workRun(z); fire("EveryHours")
  for d = 2, 4 do at(d, 9); readIn(z); workRun(z) end
  local m = memberOf(b)
  local r = {nails = cnt("Base.Nails"), bal = m.bal}
  at(5, 9); M.member(b, z)
  r.lv, r.d = m.sk.smithing.lv, m.sk.smithing.d
  return r
end

-- =========================== A. three days away: settled at live rates ===========================
local live = scLive()
local a = scA()
local function aOk(r) return r.nails == 150 and r.day1 == 30 and near(r.bal, 1.74, 1e-6) end
expect("A live: day 1 30 nails, days 2-4 120 more (skill 2 from day 3), 1.74 points carried", live.nails == 150 and near(live.bal, 1.74), live.nails .. " " .. tostring(live.bal))
expect("A away days 2-4: 120 nails settled on day 5, 1.74 points carried -- the same as live", aOk(a) and a.nails == live.nails
  and near(a.bal, live.bal), a.nails .. " " .. tostring(a.bal))
at(5, 9); M.member(a.b, a.z)
expect("A her skill after the day-5 grant is what live gives (level 2, 2 days toward 3)", a.m.sk.smithing.lv == live.lv
  and a.m.sk.smithing.d == live.d, a.m.sk.smithing.lv .. "/" .. a.m.sk.smithing.d .. " vs " .. live.lv .. "/" .. live.d)
expect("A console: one line, hours away, the days, what was made, meals, short of nothing",
  a.console == TAG .. "Sam Smith: 96 h away, days 2-4 settled, made 120 nails, ate 0, drank 0; short of: nothing", a.console)
expect("A one console line for the settle", #cuLines() == 1, #cuLines())
expect("A King's note: \"While you were away: Sam made 120 nails\"", a.halo == "While you were away: Sam made 120 nails", a.halo)
expect("A stamped to today at the look, before a batch ran", a.stamped == 5 and a.pend == true and a.ticking == true)
expect("A the window: days 2-4 (96 h away): 120 nails", a.last and C.text(a.last) == "days 2-4 (96 h away): 120 nails", a.last and C.text(a.last))
expect("A paid once: days 2, 3 and 4 each once in her granted days", gdHas(a.m, 2) == 1 and gdHas(a.m, 3) == 1 and gdHas(a.m, 4) == 1
  and gdHas(a.m, 1) == 1, joined(a.m.gd))
expect("A the books: 12 batches of 10 nails, on days 2 (3), 3 (4), 4 (5)", booked("job", 2) == 3 and booked("job", 3) == 4
  and booked("job", 4) == 5 and BOOK.job[#BOOK.job].out == "Base.Nails" and BOOK.job[#BOOK.job].n == 10)
expect("A OnTick: off before, on while the settle runs, off after", a.onTicks0 == 0 and a.onTicks == 0 and a.ticks >= 2, a.ticks)
expect("A no brain asked for a member with no body", NIL_BRAIN_CALLS == 0, NIL_BRAIN_CALLS)

do  -- two stream-ins the same day, a reload after the settle: nothing more
  local n0, b0 = cnt("Base.Nails"), a.m.bal
  away(a.b, true); look(); at(5, 15); away(a.b, false); look(); settle()
  expect("A a second stream-in the same day pays nothing", cnt("Base.Nails") == n0 and near(a.m.bal, b0) and #cuLines() == 1)
  boot({keep = rcopy(md)})
  at(5, 16); look(); settle()
  local m = memberOf(a.b)
  expect("A a reload after the settle pays nothing", cnt("Base.Nails") == n0 and near(m.bal, b0) and #cuLines() == 0, #cuLines())
  at(6, 9); look(); settle()
  expect("A the next day (she stayed): nothing to settle", cnt("Base.Nails") == n0 and #cuLines() == 0)
end

do  -- 75's hourly pass runs before this file's look on the day of the return
  local r = scA({hourFirst = true})
  expect("A 75's hourly pass first on the return day: days 2-4 still settled", r.nails == 150 and r.console ~= nil
    and r.console:find("days 2-4 settled", 1, true) ~= nil, r.console)
  -- a save from before this file: no stamp of its own, 75's hourly pass saw her on day 1
  local r2 = scA({hourFirst = true, before = function(_, _, m) m.cu = nil end})
  expect("A a save from before this file (no stamp of its own): 75's records stand in", r2.nails == 150
    and r2.console and r2.console:find("days 2-4 settled", 1, true) ~= nil, r2.console)
end

-- =========================== B. pipelines: the inputs run out ===========================
local function scB(o)
  o = o or {}
  return scA({src = o.src, pipes = true, noWork = true, plan = {{name = "Cut Small Sheets", target = 100}},
    meanwhile = o.meanwhile, before = function()
      M.CFG.SKILL_MAX = 1
      if o.sheets then put(BOX, "Base.SheetMetal", o.sheets) end
    end})
end
local bb = scB({sheets = 5})
expect("B 5 sheet metal cut into 20 small sheets, then the fallback: 15 scrap", cnt("Base.SmallSheetMetal") == 20
  and cnt("Base.SheetMetal") == 0 and cnt("Base.ScrapMetal") == 15, cnt("Base.SmallSheetMetal") .. " " .. cnt("Base.ScrapMetal"))
expect("B console: short of sheet metal", bb.console and bb.console:find("; short of: sheet metal", 1, true) ~= nil, bb.console)
expect("B King's note names the short", bb.halo:find("(short of sheet metal)", 1, true) ~= nil, bb.halo)
expect("B rest 2.77 joins the 7.59 of day 1", near(bb.bal, 7.59 + 2.77, 1e-6), bb.bal)

-- =========================== N. needs: food and water from the base ===========================
local function needsRun(o)
  o.needs = 1
  return scA(o)
end
local nn = needsRun({food = {{ft = "Base.TinnedBeans", n = 2}}})
expect("N NPC Crew's rate: 28.8 hunger and 48 thirst a day at NeedsRateMult 1, eats at 70",
  near(C.needRates().hunger, 28.8) and near(C.needRates().thirst, 48) and C.needRates().at == 70)
expect("N three days away: one meal (day 4) and one drink (day 3)", nn.console and nn.console:find("ate 1, drank 1", 1, true) ~= nil, nn.console)
expect("N the meal came out of base storage", cnt("Base.TinnedBeans") == 1, cnt("Base.TinnedBeans"))
expect("N the books: the meal on day 4 (an away meal), the drink on day 3", booked("ate", 4) == 1 and booked("drank", 3) == 1
  and #BOOK.ate == 1 and #BOOK.drank == 1 and BOOK.ate[1].ft == "Base.TinnedBeans" and BOOK.ate[1].away == true)
do  -- the bill is read from NPC Crew's own tables, not numbers of the catch-up's own
  local fast = needsRun({back = 7, rate = 2.4, food = {{ft = "Base.TinnedBeans", n = 5}}})
  local slow = needsRun({back = 7, food = {{ft = "Base.TinnedBeans", n = 5}}})
  expect("N NPC Crew's Rate.hunger read: 2.4 an hour, two meals over days 2-6 (1.2: one)", fast.console and slow.console
    and fast.console:find("ate 2,", 1, true) ~= nil and slow.console:find("ate 1,", 1, true) ~= nil, fast.console)
  local relax = needsRun({back = 7, crit = 40, food = {{ft = "Base.TinnedBeans", n = 5}}})
  expect("N NPC Crew's GetCritical read: eating at 40, two meals over days 2-6", relax.console
    and relax.console:find("ate 2,", 1, true) ~= nil, relax.console)
  local none = needsRun({noNeeds = true, water = "none"})
  expect("N NPC Crew's needs not readable: nothing charged, no short, said once", none.console
    and none.console:find("ate 0, drank 0;", 1, true) ~= nil and none.console:find("short of: nothing", 1, true) ~= nil
    and none.nails == 150 and lastLine("could not be read: no food or water charged") ~= nil, none.console)
end
do
  local nf = needsRun({back = 7})
  expect("N no food: short of food, starving days 5-6 earn nothing", nf.console and nf.console:find("short of: food", 1, true) ~= nil
    and nf.console:find("no work: starving 2 days", 1, true) ~= nil, nf.console)
  local fed = needsRun({back = 7, food = {{ft = "Base.TinnedBeans", n = 5}}})
  expect("N fed, the same 5 days make more", fed.nails > nf.nails, fed.nails .. " vs " .. nf.nails)
  local nw = needsRun({water = "none", food = {{ft = "Base.TinnedBeans", n = 2}}})
  expect("N no water spot: short of water, parched on day 3 and 4", nw.console and nw.console:find("short of: water", 1, true) ~= nil
    and nw.console:find("no work: parched 2 days", 1, true) ~= nil, nw.console)
  local bar
  local nb = needsRun({back = 7, water = "barrel", litres = 2, food = {{ft = "Base.TinnedBeans", n = 5}}, before = function()
    bar = nil
    for _, s in pairs(SQ) do for _, x in ipairs(s.objs) do if x.vessel then bar = x end end end
  end})
  expect("N a barrel: two drinks of 1.15 l and 0.85 l (NPC Crew's 1.2 l x thirst / 100), then empty", bar and #bar.drawn == 2
    and near(bar.drawn[1], 1.15) and near(bar.drawn[2], 0.85) and near(bar.amt, 0), bar and joined(bar.drawn))
  expect("N a barrel: drank 2 over days 2-6", nb.console and nb.console:find("drank 2", 1, true) ~= nil, nb.console)
  -- NPC Crew's FoodRules: crisps not allowed for this member; the tin that spoils first is eaten first
  local fr = {MayEat = function(it) return it.ft ~= "Base.Crisps" end, LeftDays = function(it) return it.left or 99 end,
    EatRank = function() return 1 end, EatsBefore = function(x, y) return x.left < y.left end}
  needsRun({fr = fr, food = {{ft = "Base.Crisps", n = 3}, {ft = "Base.TinnedBeans", n = 1, o = {left = 30}},
    {ft = "Base.TinnedBeans", n = 1, o = {left = 2}}}})
  local leftOf = nil
  for _, x in ipairs(BOX2.items) do if x.ft == "Base.TinnedBeans" then leftOf = x.left end end
  expect("N FoodRules: crisps not eaten, the tin with 2 days left eaten first", cnt("Base.Crisps") == 3 and cnt("Base.TinnedBeans") == 1
    and leftOf == 30, tostring(leftOf))
  needsRun({econ = true, food = {{ft = "Base.TinnedBeans", n = 2}}})
  local E = EmpireCrewEconomy
  local d2, d3, d4 = E.state().days["2"], E.state().days["3"], E.state().days["4"]
  expect("N the real books (76): batches, the meal (an away meal) and the drink on the days they were for", d2 and d3 and d4
    and d2.made.smithing["Base.Nails"] ~= nil and d3.drank == 1 and d4.ate["Base.TinnedBeans"] == 1 and d4.ateAway == 1
    and E.state().who["uid-Sam"]["2"]["Base.Nails"] == d2.made.smithing["Base.Nails"], d2 and tostring(d2.made.smithing))
end

-- =========================== D. the daily limit, the cap ===========================
local dl = scA({cfg = {DAY_BATCHES = 2}})
expect("D at most DAY_BATCHES (2) a day: 3 days, 60 nails", dl.nails - dl.day1 == 60, dl.nails - dl.day1)
local cap = scA({back = 14})
expect("D away 13 days: only the last 7 settled (days 7-13)", cap.console and cap.console:find("days 7-13 settled", 1, true) ~= nil, cap.console)
expect("D days 2-6 never paid", gdHas(cap.m, 2) == 0 and gdHas(cap.m, 6) == 0 and gdHas(cap.m, 7) == 1 and gdHas(cap.m, 13) == 1, joined(cap.m.gd))
local kp = scA({plan = {{name = "Smith Nails", target = 60}}})
expect("D the keep target: nails up to 60 and no more", kp.nails == 60, kp.nails)

-- =========================== P. never twice ===========================
do  -- a day granted meanwhile (a body for a moment, King's window): left out
  local r = scA({meanwhile = function(d, b, z) if d == 3 then M.member(b, z) end end})
  expect("P a day granted meanwhile is left out: days 2, 4", r.console and r.console:find("days 2, 4 settled", 1, true) ~= nil, r.console)
  expect("P day 3 granted once", gdHas(r.m, 3) == 1, joined(r.m.gd))
end
do  -- 75's crew-window row for a member with no body: peek, no grant
  local r = scA({meanwhile = function(d, b) if d == 3 then M.member(b, nil, true, true) end end})
  expect("P the window's peek grants nothing: days 2-4 settled", r.console and r.console:find("days 2-4 settled", 1, true) ~= nil, r.console)
end
do  -- saved in the middle of the settle and loaded again: it carries on, the same totals
  local snap
  local r = scA({cfg = {SLICE_STEPS = 1}, during = function(r)
    for _ = 1, 6 do fire("OnTick") end
    r.mid = cnt("Base.Nails")
    snap = rcopy(md)
  end})
  local mid = r.mid
  -- the save is the world at that moment: the world and the crew kept, ModData as saved, the files loaded again
  boot({keep = snap})
  C.CFG.SLICE_STEPS = 1
  look(); settle()
  local m = memberOf(r.b)
  expect("P a reload in the middle carries on: 150 nails, 1.74 carried (as one settle)", mid > 30 and mid < 150
    and cnt("Base.Nails") == 150 and near(m.bal, 1.74), mid .. " " .. cnt("Base.Nails") .. " " .. tostring(m.bal))
  expect("P ... and says so once", #cuLines() == 1, #cuLines())
end
do  -- the body is gone again in the middle: the job drops, the rest waits for the next return
  local r = scA({cfg = {SLICE_STEPS = 1}, during = function(r)
    for _ = 1, 6 do fire("OnTick") end
    away(r.b, true); fire("OnTick")
    r.dropped = not C.ticking() and type(r.m.cu.pend) == "table"
    r.mid = cnt("Base.Nails")
    at(5, 12); away(r.b, false); look(); settle()
  end})
  expect("P body gone mid-settle: dropped, progress kept", r.dropped == true and r.mid < 150, r.mid)
  expect("P ... back again: the rest settled, 150 nails, 1.74 carried", r.nails == 150 and near(r.bal, 1.74), r.nails .. " " .. tostring(r.bal))
end
do  -- missing in the base: no body while King is there (too far to rebuild), then the body comes back
  local r = scA({before = function(b) crewEntry(b).missing = true end, during = function(r)
    r.t1 = settle()
    r.n1 = cnt("Base.Nails")
    r.s1 = type(r.m.cu) == "table" and r.m.cu.day
    at(5, 11); crewEntry(r.b).missing = false; look(); settle()
  end})
  expect("P no body in the base: nothing settled, nothing stamped, no brain asked for nil", r.n1 == 30 and r.s1 == 1 and NIL_BRAIN_CALLS == 0, tostring(r.n1) .. " " .. tostring(r.s1))
  expect("P ... the body back: days 2-4 settled", r.nails == 150 and r.console and r.console:find("days 2-4", 1, true) ~= nil, r.console)
end
do  -- away the whole time: the looks pass her by
  boot({pipes = false})
  local b, z = npc("Sam Smith", {st = "smithing", plan = rcopy(SMITH)})
  at(1, 9); workRun(z); fire("EveryHours"); look()
  away(b, true)
  for d = 2, 6 do at(d, 9); look(); fire("EveryHours") end
  expect("P away (no body): no settle, no OnTick, stamp unchanged, no brain asked for nil", cnt("Base.Nails") == 30 and onTicks() == 0
    and memberOf(b).cu.day == 1 and NIL_BRAIN_CALLS == 0 and #cuLines() == 0)
end

-- =========================== F. not settled: fishing, fresh meat ===========================
do
  local r = scA({name = "Finn Fisher", prog = "NPCFish", noWork = true})
  expect("F a fisher: nothing settled, NPC Crew settles the casts", r.nails == 0 and r.console
    and r.console:find("nothing settled: fishing", 1, true) ~= nil, r.console)
  local h = scA({name = "Hal Hunter", st = "hunting", plan = {{name = "Hunt Venison", target = 20}}, noWork = true})
  expect("F the hunter: no fresh meat minted days late, said so", cnt("Base.Venison") == 0 and h.console
    and h.console:find("not made: venison (fresh: hunted only live)", 1, true) ~= nil, h.console)
end

-- =========================== Z. back at night: asleep on 81_CrewSleep's night plan ===========================
-- NPC Crew's shift plan puts them in NPCRoutine (in bed) until 6:00; 81_CrewSleep.dayProg names the job they hold by day
local function asleepRun(src, withSleep)
  local r = scA({src = src, before = function(b)
    b.program = {name = "NPCRoutine"}
    if withSleep then EmpireCrewSleep = {dayProg = function(bb) return bb == b and "NPCWork" or nil end} end
  end})
  EmpireCrewSleep = nil
  return r
end
do
  local r = asleepRun(nil, true)
  expect("Z back at night, asleep on the night plan: the days missed are settled", r.console ~= nil
    and r.console:find("days 2-4 settled", 1, true) ~= nil and r.nails > 0, r.console)
  local n = asleepRun(nil, false)
  expect("Z the same without 81_CrewSleep: NPCRoutine is not a bench, nothing settled", n.console ~= nil
    and n.console:find("nothing settled: not at a bench (NPCRoutine)", 1, true) ~= nil, n.console)
end

-- =========================== S. the sorter, hordes, the words ===========================
do
  local r = scA({homeFor = function(_, conts) return conts[2] end})
  expect("S goods filed by the sorter's rules: nails into the shelves", cntIn(BOX2, "Base.Nails") == 120 and cntIn(BOX, "Base.Nails") == 30,
    cntIn(BOX2, "Base.Nails"))
  local hz = scA({meanwhile = function(d) if d == 3 then HN = HN + 2 end end})
  expect("S horde nights meanwhile: on the console and in King's note", hz.console and hz.console:find(", 2 horde nights meanwhile;", 1, true)
    and hz.halo:find("While you were away: 2 horde nights came to the base", 1, true) ~= nil, hz.console .. " / " .. hz.halo)
  local all = {}
  for _, l in ipairs(lines) do if l:find(TAG, 1, true) then all[#all + 1] = l end end
  for _, h in ipairs(halos) do all[#all + 1] = h.msg end
  local bad = nil
  for _, l in ipairs(all) do local s = " " .. l:lower() .. " "; if s:find("%Wshe%W") or s:find("%Wher%W") then bad = l end end
  expect("S no she / her in what King reads", bad == nil, bad)
end

-- =========================== T. ticks ===========================
do
  local one = scA({cfg = {SLICE_STEPS = 1}})
  local many = scA()
  expect("T a step a tick: more ticks, the same result", one.ticks > many.ticks + 10 and one.nails == many.nails
    and near(one.bal, many.bal), one.ticks .. " vs " .. many.ticks)
  MS_STEP = 0
  local slow = scA({during = function(r) MS_STEP = 25; r.ticks = settle(); MS_STEP = 0 end})
  expect("T a slow clock: a step a tick, a slow tick said on the console", slow.nails == 150
    and lastLine("a settle tick took") ~= nil, lastLine("a settle tick took"))
end

-- =========================== H. realistic hunger (84_CrewHunger): two meals a day by calories ===========================
do
  needsRun({hunger = true, water = "none"})
  expect("H 84 loaded: a day's hunger is 140 (two meals from 70), NeedsRateMult 1", near(C.needRates().hunger, 140)
    and C.needRates().at == 70 and near(C.needRates().thirst, 48))
  scA({hunger = true, needs = 3, water = "none"})
  expect("H NeedsRateMult 3: still 140 (divided out); thirst stays NPC Crew's (144)", near(C.needRates().hunger, 140)
    and near(C.needRates().thirst, 144))
  local pot = needsRun({hunger = true, econ = true, food = {{ft = "Base.Stew", n = 1}}})
  expect("H three days away on one 5,000 kcal pot: 2 meals a day eaten from it in part, the last 600 kcal on day 4, then short",
    pot.console and pot.console:find("ate 5, drank 1", 1, true) ~= nil and pot.console:find("short of: food", 1, true) ~= nil
    and cnt("Base.Stew") == 0, pot.console)
  local E = EmpireCrewEconomy
  local d2, d4 = E.state().days["2"], E.state().days["4"]
  expect("H the books: day 2 two parts (2,200 kcal away, no item), day 4 the pot's last 600 kcal (one item)", d2 and d4
    and near(d2.kcal, 2200) and near(d2.kcalAway, 2200) and d2.ate["Base.Stew"] == nil and (d2.ateAway or 0) == 0
    and d4.ate["Base.Stew"] == 1 and d4.ateAway == 1 and near(d4.kcal, 600) and near(d4.kcalAway, 600), d2 and d2.kcal)
  local beans = needsRun({hunger = true, food = {{ft = "Base.TinnedBeans", n = 12}}})
  local left = 0
  for _, x in ipairs(BOX2.items) do if x.ft == "Base.TinnedBeans" then left = left + x.kcal end end
  expect("H enough tins (12 x 560 kcal): 6 meals over 3 days, 6,600 kcal eaten, 120 kcal left in one tin, short of nothing",
    beans.console and beans.console:find("ate 6, drank 1", 1, true) ~= nil and beans.console:find("short of: nothing", 1, true) ~= nil
    and cnt("Base.TinnedBeans") == 1 and near(left, 120), beans.console .. " left " .. left)
  local off = scA({hunger = true, needs = 0, food = {{ft = "Base.TinnedBeans", n = 4}}})
  expect("H NeedsRateMult 0: needs off, nothing eaten", off.console and off.console:find("ate 0,", 1, true) ~= nil
    and cnt("Base.TinnedBeans") == 4, off.console)
end

-- =========================== W. realistic water (84_CrewThirst): 2 l a day, a drink paid by its litres ===========================
local function cHas(r, x) return r.console ~= nil and r.console:find(x, 1, true) ~= nil end
local function drawnOf()
  for _, sq in pairs(SQ) do for _, x in ipairs(sq.objs) do if x.vessel then return x end end end
  return nil
end
local function bookedL(day)
  local l = 0
  for _, x in ipairs(BOOK.drank) do if day == nil or x.day == day then l = l + (tonumber(x.l) or 0) end end
  return l
end
local function lakeRun(o) o = o or {}; o.thirst = true; o.food = o.food or {{ft = "Base.TinnedBeans", n = 2}}; return needsRun(o) end
local function barrelRun(o)
  o = o or {}
  o.thirst, o.back, o.water, o.litres = true, 7, "barrel", 2
  o.food = {{ft = "Base.TinnedBeans", n = 5}}
  return needsRun(o)
end
do
  needsRun({thirst = true, water = "none"})
  expect("W 84 loaded: a day's thirst is 166.7 (2 l at NPC Crew's 0.012 l a point), drink at 70", near(C.needRates().thirst, 2.0 / 0.012, 1e-6)
    and C.needRates().at == 70 and near(C.needRates().hunger, 28.8))
  scA({thirst = true, needs = 3, water = "none"})
  expect("W NeedsRateMult 3: still 166.7 (divided out)", near(C.needRates().thirst, 2.0 / 0.012, 1e-6))
  local lk = lakeRun()
  expect("W three days by the lake: 7 drinks of 0.84 l (2 + 2 + 3), 5.88 l, thirst 10 left (0.12 l): 2 l a day",
    cHas(lk, "drank 7;") and #BOOK.drank == 7 and near(bookedL(), 5.88, 1e-6)
    and booked("drank", 2) == 2 and booked("drank", 3) == 2 and booked("drank", 4) == 3, lk.console)
  expect("W the lake (endless) is never short", cHas(lk, "short of: nothing"), lk.console)
  local br = barrelRun()
  local bar = drawnOf()
  expect("W a 2 l barrel: 0.84, 0.84, then the last 0.32 l (a part, paid as 26.7 points), then empty: short of water",
    bar and #bar.drawn == 3 and near(bar.drawn[1], 0.84) and near(bar.drawn[2], 0.84) and near(bar.drawn[3], 0.32)
    and near(bar.amt, 0) and cHas(br, "drank 3,") and cHas(br, "short of: water"), bar and joined(bar.drawn))
  expect("W the books: 2 l in litres (0.84 + 0.84 on day 2, 0.32 on day 3)", near(bookedL(), 2.0, 1e-6) and near(bookedL(2), 1.68, 1e-6)
    and near(bookedL(3), 0.32, 1e-6), bookedL())
  -- a 1 l barrel first, a lake after it: the barrel's last 0.16 l pays 13.3 points, so the member drinks again the same hour
  local function mixRun(o)
    o = o or {}
    o.thirst, o.water, o.litres = true, "barrel", 1
    o.food = {{ft = "Base.TinnedBeans", n = 2}}
    o.before = function() waterAt(6090, 5230) end
    return needsRun(o)
  end
  local mx = mixRun()
  local mb = drawnOf()
  expect("W a 1 l barrel, then the lake: day 2 drinks 0.84 + 0.16 (the barrel's last, a part) + 0.84 (lake); days 3 and 4 two each",
    mb and #mb.drawn == 2 and near(mb.drawn[2], 0.16) and booked("drank", 2) == 3 and booked("drank", 3) == 2
    and booked("drank", 4) == 2 and near(bookedL(2), 1.84, 1e-6) and cHas(mx, "short of: nothing"), mx.console)
  local dirty = lakeRun({clean = false})
  expect("W a lake that isn't clean (NPC Crew's CleanWaterAt): nothing drunk, short of water", cHas(dirty, "drank 0")
    and cHas(dirty, "short of: water"), dirty.console)
  local off = scA({thirst = true, needs = 0, water = "barrel", litres = 2})
  local offBar = drawnOf()
  expect("W NeedsRateMult 0: needs off, nothing drunk, the barrel untouched", cHas(off, "drank 0") and offBar and #offBar.drawn == 0,
    off.console)
  lakeRun({econ = true})
  local E = EmpireCrewEconomy
  local d2, d4 = E.state().days["2"], E.state().days["4"]
  expect("W the real books (76): day 2 two drinks, 1.68 l; day 4 three, 2.52 l", d2 and d4 and d2.drank == 2 and d2.wn == 2
    and near(d2.water, 1.68, 1e-6) and d4.drank == 3 and near(d4.water, 2.52, 1e-6), d2 and d2.water)
end

-- =========================== L. mutations (the checks catch a broken file) ===========================
local function mutate(from, to, src)
  src = src or SRC
  local i = src:find(from, 1, true)
  assert(i, "mutation anchor missing: " .. from)
  return src:sub(1, i - 1) .. to .. src:sub(i + #from)
end
local function consoleHas(r, s) return r.console ~= nil and r.console:find(s, 1, true) ~= nil end
local function stampOk(r) return r.stamped == 5 and r.pend == true and r.ticking == true end
local function paidOnce(r) return gdHas(r.m, 2) == 1 and gdHas(r.m, 3) == 1 and gdHas(r.m, 4) == 1 end
local function goneRun(src)
  return scA({src = src, cfg = {SLICE_STEPS = 1}, during = function(r)
    for _ = 1, 6 do fire("OnTick") end
    away(r.b, true); fire("OnTick")
    r.mid = cnt("Base.Nails"); settle(); r.after = cnt("Base.Nails")
  end})
end
local function grantedRun(src) return scA({src = src, meanwhile = function(d, b, z) if d == 3 then M.member(b, z) end end}) end
local function peekRun(src75) return scA({src75 = src75, meanwhile = function(d, b) if d == 3 then M.member(b, nil, true, true) end end}) end
local g0 = goneRun()
expect("L the probes' own runs pass unmutated", consoleHas(grantedRun(), "days 2, 4 settled") and g0.after == g0.mid
  and consoleHas(peekRun(), "days 2-4 settled"))
expect("L mutation: a day granted meanwhile settled too -> the days 2, 4 check fails",
  not consoleHas(grantedRun(mutate("if not granted(m, day) then days[#days + 1] = day end", "days[#days + 1] = day")), "days 2, 4 settled"))
expect("L mutation: no 7-day cap -> the days 7-13 check fails",
  not consoleHas(scA({src = mutate("today - CFG.CAP_DAYS", "today - 1000"), back = 14}), "days 7-13 settled"))
expect("L mutation: batches not held to the day's points -> the same-as-live check fails",
  not aOk(scA({src = mutate("elseif cost > p.bal + EPS then", "elseif false then")})))
expect("L mutation: not stamped before the settle -> the stamp check fails",
  not stampOk(scA({src = mutate("c.day, c.h, c.hc = today, nowH, hn        -- stamped first", "-- stamped first")})))
expect("L mutation: settled days not marked paid -> the paid-once check fails",
  not paidOnce(scA({src = mutate('if isFn(cu, "noteGranted") and not granted(m, p.d) then cu.noteGranted(m, p.d) end', "")})))
expect("L mutation: no meal taken -> the meal check fails",
  not consoleHas(needsRun({src = mutate("local ft = eatOne(job, bc)", "local ft = nil"), food = {{ft = "Base.TinnedBeans", n = 2}}}), "ate 1, drank 1"))
expect("L mutation: 75's stamp of the return day counts as her last day -> the hourly-first check fails",
  not consoleHas(scA({hourFirst = true, src = mutate("if a then return a end", "if a then return math.max(a, tonumber(m.seen) or a) end")}), "days 2-4 settled"))
expect("L mutation: the needs rate hard-coded, not read from NPC Crew -> the Rate.hunger check fails",
  not consoleHas(needsRun({back = 7, rate = 2.4, food = {{ft = "Base.TinnedBeans", n = 5}},
    src = mutate("local h, t = tonumber(N.Rate.hunger), tonumber(N.Rate.thirst)", "local h, t = 1.2, 2.0")}), "ate 2,"))
local gm = goneRun(mutate("if not stillHere(job, here) then", "if false then"))
expect("L mutation: the body not checked each tick -> the body-gone check fails", gm.after ~= gm.mid, gm.after .. " " .. gm.mid)
expect("L mutation: the night plan's day job not read -> the back-at-night check fails",
  not consoleHas(asleepRun(mutate('if isFn(EmpireCrewSleep, "dayProg") then', "if false then"), true), "days 2-4 settled"))
expect("L mutation: 75's window row grants a member with no body -> the peek check fails",
  not consoleHas(peekRun(mutate("if today and m.day ~= today and not peek then", "if today and m.day ~= today then", SRC2)), "days 2-4 settled"))

expect("L mutation: the realistic day not used -> the pot check fails",
  not consoleHas(needsRun({hunger = true, food = {{ft = "Base.Stew", n = 1}}, src = mutate("        h = hungerDay(job, bc, r)\n",
    "        h = h\n")}), "ate 5, drank 1"))
expect("L mutation: 84's day of hunger not read -> the pot check fails",
  not consoleHas(needsRun({hunger = true, food = {{ft = "Base.Stew", n = 1}}, src = mutate(
    'if isFn(H, "dayRise") then pcall(function() hDay = tonumber(H.dayRise()) or hDay end) end', "")}), "ate 5, drank 1"))
expect("L mutation: no part eaten in place -> the tins check fails",
  not consoleHas(needsRun({hunger = true, food = {{ft = "Base.TinnedBeans", n = 12}}, src = mutate(
    "local part = kc and H.eatPart(it, need - ate, kc) or nil", "local part = nil")}), "ate 6, drank 1, short of: nothing"))

expect("L mutation: the water spots read from a 'water' list (NPC Crew has none) -> the lake check fails",
  not consoleHas(lakeRun({src = mutate('type(spots.bathroom) == "table") and spots.bathroom', 'type(spots.water) == "table") and spots.water')}),
    "drank 7;"))
expect("L mutation: the realistic water day not used -> the lake check fails",
  not consoleHas(lakeRun({src = mutate("        t = thirstDay(job, r)\n", "        t = t\n")}), "drank 7;"))
expect("L mutation: 84's day of thirst not read -> the lake check fails",
  not consoleHas(lakeRun({src = mutate('if isFn(Th, "dayRise") then pcall(function() tDay = tonumber(Th.dayRise()) or tDay end) end', "")}),
    "drank 7;"))
expect("L mutation: a drink pays 100 whatever its litres -> the barrel-then-lake check fails", (function()
  needsRun({thirst = true, water = "barrel", litres = 1, food = {{ft = "Base.TinnedBeans", n = 2}},
    before = function() waterAt(6090, 5230) end,
    src = mutate("t = math.max(0, t - (tonumber(Th.points(l)) or 0))", "t = math.max(0, t - 100)")})
  return booked("drank", 2) ~= 3
end)())
expect("L mutation: a part of a barrel counted as the whole drink -> the books check fails", (function()
  barrelRun({src = mutate("            got = move\n", "            got = liters\n")})
  return not near(bookedL(), 2.0, 1e-6)
end)())
expect("L mutation: spots not checked for clean water -> the dirty-lake check fails",
  not consoleHas(lakeRun({clean = false, src = mutate('if isFn(R, "CleanWaterAt") then pcall(function() clean = R.CleanWaterAt(s) == true end) end', "")}),
    "drank 0"))

realprint(n .. " checks, " .. fails .. " failed")
if fails > 0 then os.exit(1) end
