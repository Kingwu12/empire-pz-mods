-- Mock test for the crew pipelines in 75_CrewWork.lua (1 Dec 2026): makers take their inputs from base storage, the
-- fallback line when short, scavengers (car salvage run, rare finds, junk broken down as a bonus), protections, paper and
-- skill books, bird feeders and nitre beds, workstations (furnace, forges, charcoal kiln), the nitre sources (dung, seeds
-- and insects, fertilizer, the gunpowder trickle), NPC Crew's manure raking (read only), the Empire menu switch (ON and
-- OFF), the window contract, and a 14-day balance run of a five-person chain.
-- Stand-ins: NPC Crew as in crewwork_test.lua (PickNext / AutoStart / TakeInputs / Update / Start / StatusText), plus base
-- storage made of real-looking containers (getItems / Remove / AddItem / contains / getType / getParent) and items
-- (getFullType, isFavorite, getDisplayCategory, get/setCurrentUses, hasTag, getMetalValue, getActualWeight, getCondition,
-- getTeachedRecipes, isCustomName) on the base area's squares (getCell). Ammo Maker's bird feeders,
-- nitre beds and Electrolysis Setup are containers on squares listed in its ModData lists; amHour() plays Ammo Maker
-- (a feeder turns a seed or an insect into droppings by weight between 5:00 and 21:00, a bed turns dung into nitre after
-- 7 days). The base area has a furnace, an Advanced Forge and a charcoal pit (objects with a sprite name) unless a check
-- clears them.
-- Run: NODE_PATH=$HOME/node_modules node tests/chores/runner.js EmpireQoL/42/media/lua/client/75_CrewWork.lua \
--          tests/chores/crewpipes_test.lua EmpireQoL/42/media/lua/client/62_CrewReloader.lua \
--          EmpireQoL/42/media/lua/client/76_CrewEconomy.lua EmpireQoL/42/media/lua/client/84_CrewThirst.lua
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

-- the loaded files: 62 then 75 (src replaces 75 for a mutation)
local function boot(src, o)
  o = o or {}
  md, handlers, halos, lines = {}, {}, {}, {}
  md.EmpireCrewWork = {mig = {todo = {}}}   -- the one-time switch is done (its own test is crewwork_test.lua)
  if o.pipes == false then md.EmpireCrewWork.pipes = false end
  EmpireCrewReloader, EmpireCrewWork, EmpireCrewEconomy = nil, nil, nil
  EmpireSortAll = {storage = {}}   -- the sorter without its homeFor: the crew's own chooser (o.homeFor plays the sorter's)
  if o.homeFor then EmpireSortAll.storage.homeFor = o.homeFor end
  MS_STEP = 0
  SandboxVars = {ammomakerOptions = {Primers = o.primers == true, BrassDoorknobs = false}}
  ammoMakerAmmoData, ammoMakerAmmoParts = o.amData, nil
  KNOWN = {}
  setScripts(o.noAM)
  newCrew(); newBase()
  assert(load(SRC2, "62_CrewReloader"))()
  local f, err = load(src or SRC, "75_CrewWork")
  if not f then error(err) end
  f()
  M = EmpireCrewWork
  return M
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
local PTS = 10 * 0.66 * 1.15   -- skill 1, wellbeing 1.15 (fed, rested, own bed, affinity 50), tier-1 bench

-- =========================== A. load, the lines, the switch ===========================
boot()
local PR = Prod.Recipes
local orphan = cont("crate", 6090, 5230)
orphan.parent = nil
local realPcall, caught = pcall, 0
pcall = function(fn, ...)
  local ok, a, b, c, d = realPcall(fn, ...)
  if not ok then caught = caught + 1 end
  return ok, a, b, c, d
end
local orphanKey = M.contKey(orphan)
pcall = realPcall
expect("A an unloaded container with no parent is skipped without throwing a caught Lua exception", orphanKey == nil and caught == 0,
  "key " .. tostring(orphanKey) .. ", caught " .. caught)
-- Ammo Maker's saved workstation registry legitimately outlives loaded squares. A missing square must be skipped,
-- not caught as an exception on every crew scan (the real game prints an expensive stack trace for each throw).
md.ammoMakerBirdFeeder = {"6099,5299,0"}
local unloadedStation = npc("Unloaded Station Tester", {st = "smithing", plan = {}})
caught = 0
pcall = function(fn, ...)
  local ok, a, b, c, d = realPcall(fn, ...)
  if not ok then caught = caught + 1 end
  return ok, a, b, c, d
end
settle(unloadedStation)
pcall = realPcall
expect("A an unloaded Ammo Maker station is skipped without a caught exception", caught == 0, "caught " .. caught)
local cut = byName(PR.smithing, "Cut Small Sheets")
expect("A load: console line for the pipeline lines", lastLine("Crew pipelines: added") ~= nil and lastLine("Crew pipelines: added"):find("switch: Empire menu", 1, true) ~= nil, lastLine("Crew pipelines"))
expect("A pipelines ON by default", M.pipelinesOn() == true)
expect("A Cut Small Sheets: a smith line, 4 small sheets a batch, no NPC Crew inputs, tier 1", cut ~= nil and cut.output == "Base.SmallSheetMetal"
  and cut.outCount == 4 and cut.minTier == 1 and (function() for _ in pairs(cut.inputs) do return false end return true end)())
expect("A chemist and science get Make Nitre, smith Burn Charcoal, reloader Make Primers (S), carpenter Cut Planks",
  byName(PR.chemistry, "Make Nitre") and byName(PR.science, "Make Nitre") and byName(PR.smithing, "Burn Charcoal")
  and byName(PR.reloading, "Make Primers (S)") and byName(PR.carpentry, "Cut Planks"))
expect("A Cut Small Sheets: a work line that takes inputs, keep 20", M.isWorkLine("smithing", "Cut Small Sheets")
  and M.REG.smithing["Cut Small Sheets"].pipe == true and M.keepOf("smithing", "Cut Small Sheets") == 20)
local li = M.lineInputs("Cut Small Sheets")
expect("A lineInputs(Cut Small Sheets) = 1 sheet metal", #li == 1 and li[1].item == "Base.SheetMetal" and li[1].n == 1 and li[1].label == "sheet metal")
expect("A lineInputs of a from-nothing line is {}", #M.lineInputs("Salvage Scrap Metal") == 0 and #M.lineInputs("Hunt Venison") == 0)
local l556 = M.lineInputs("5.56x45mm (Marz)")
expect("A 5.56 batch of 10: 500 grains, 10 heads, 10 casings, no primer while Primers is off", #l556 == 3
  and l556[1].item == AMP .. "GunPowderGrains" and l556[1].n == 500 and l556[1].label == "gunpowder"
  and l556[2].item == AMP .. "BulletRifleS" and l556[2].n == 10 and l556[3].item == AMP .. "CasingBottleneckS" and l556[3].n == 10)
local lg, ln, lp = M.lineInputs("Scavenge Gunpowder"), M.lineInputs("Make Nitre"), M.lineInputs("Make Primers (S)")
expect("A a can of gunpowder: 38 nitre, 8 charcoal powder, 5 sulfur", #lg == 3 and lg[1].label == "nitre" and lg[1].n == 38
  and lg[2].label == "charcoal powder" and lg[2].n == 8 and lg[3].label == "sulfur" and lg[3].n == 5)
expect("A Make Nitre: 100 droppings, 2 filter paper, 2 ripped sheets", #ln == 3 and ln[1].item == AMP .. "BirdExcrement"
  and ln[1].n == 100 and ln[2].item == AMP .. "FilterPaper" and ln[2].n == 2 and ln[3].item == "Base.RippedSheets" and ln[3].n == 2)
expect("A Make Primers (S): 100 small cup uses, 100 compound uses", #lp == 2 and lp[1].label == "small primer cups" and lp[1].n == 100
  and lp[2].label == "primer compound" and lp[2].n == 100)
expect("A smith lines: Burn Charcoal 2 logs, Cast Rifle Heads (S) 1 scrap + 1 charcoal, Form Casings 2 brass + 2 charcoal, Cut Planks 2 logs",
  M.lineInputs("Burn Charcoal")[1].label == "logs" and M.lineInputs("Burn Charcoal")[1].n == 2
  and M.lineInputs("Cast Rifle Heads (S)")[1].label == "scrap metal" and M.lineInputs("Cast Rifle Heads (S)")[2].label == "charcoal"
  and M.lineInputs("Form Casings (BottleneckS)")[1].n == 2 and M.lineInputs("Form Casings (BottleneckS)")[1].label == "brass"
  and M.lineInputs("Cut Planks")[1].n == 2)
expect("A ammo lines keep their own pace while they take parts (5.56: 40 per 10 points, as from nothing)", M.REG.reloading["5.56x45mm (Marz)"].rate == 40
  and M.REG.reloading["5.56x45mm (Marz)"].pipe == true)
expect("A a can of gunpowder costs the chemist 5 points (rate 2); the trickle 6 points for 300 grains", M.REG.chemistry["Scavenge Gunpowder"].rate == 2
  and M.REG.chemistry["Scrounge Gunpowder"].rate == 5 and byName(PR.chemistry, "Scrounge Gunpowder").outCount == 3
  and byName(PR.chemistry, "Scrounge Gunpowder").output == AMP .. "GunPowderGrains")
expect("A fertilizer line: 8 uses (a bag) and 1 filter paper make 2 nitre", (function()
  local lf = M.lineInputs("Nitre from Fertilizer")
  return #lf == 2 and lf[1].item == "Base.Fertilizer" and lf[1].n == 8 and lf[2].label == "filter paper"
    and byName(PR.chemistry, "Nitre from Fertilizer").outCount == 2 end)())
expect("A the mechanic salvages screws (5 a batch); the wire line needs an electronics bench (none here)",
  byName(PR.mechanical, "Salvage Screws") and byName(PR.mechanical, "Salvage Screws").output == "Base.Screws"
  and byName(PR.mechanical, "Salvage Screws").outCount == 5 and M.SCAV["Salvage Screws"] and M.SCAV["Salvage Electric Wire"]
  and PR.electronics == nil)
expect("A Ammo Maker's own grains: ammoMakerAmmoData is read first", (function()
  boot(nil, {amData = {["556x45NATO"] = {grainsAmount = 40}}})
  return M.lineInputs("5.56x45mm (Marz)")[1].n == 400 and M.ammoOf("5.56x45mm (Marz)").grains == 40 end)())
boot()
M.setPipelines(false)
expect("A OFF: saved in the save, console line", md.EmpireCrewWork.pipes == false and lastLine("crew pipelines off") ~= nil)
expect("A OFF: pipeline lines are not work lines; lineInputs {}, chainStatus nil, wanted {}",
  not M.isWorkLine("smithing", "Cut Small Sheets") and #M.lineInputs("Cut Small Sheets") == 0 and #M.lineInputs("5.56x45mm (Marz)") == 0
  and M.chainStatus(nil) == nil and #M.wanted(nil) == 0)
expect("A OFF: 5.56 back at its rate from nothing (40), no inputs", M.REG.reloading["5.56x45mm (Marz)"].rate == 40
  and not M.REG.reloading["5.56x45mm (Marz)"].pipe and M.REG.chemistry["Scavenge Gunpowder"].rate == 3)
M.togglePipelines(PLAYER)
expect("A toggle: ON again, green halo, pipeline rate back", M.pipelinesOn() and halos[#halos].msg == "Crew pipelines: on"
  and halos[#halos].col == "green" and M.REG.reloading["5.56x45mm (Marz)"].pipe == true and M.REG.chemistry["Scavenge Gunpowder"].rate == 2)
expect("A the contract functions are there", type(M.pipelinesOn) == "function" and type(M.chainStatus) == "function"
  and type(M.lineInputs) == "function" and type(M.wanted) == "function" and type(M.recentFinds) == "function")
do
  local realChain, calls = M.chainStatus, 0
  M.chainStatus = function(...) calls = calls + 1; return realChain(...) end
  M.wanted(nil)
  M.chainStatus = realChain
  expect("A wanted computes the chain view once, not twice", calls == 1, calls)
end

-- without Ammo Maker: its lines are left out, everything else runs as before
boot(nil, {noAM = true})
expect("B no Ammo Maker: no nitre line, Cut Small Sheets and Cut Planks still there", byName(Prod.Recipes.chemistry, "Make Nitre") == nil
  and byName(Prod.Recipes.smithing, "Cut Small Sheets") ~= nil and byName(Prod.Recipes.carpentry, "Cut Planks") ~= nil
  and lastLine("not in this game") ~= nil)
expect("B no Ammo Maker: 5.56 and Scavenge Gunpowder make their goods from nothing at the old rates",
  M.isWorkLine("reloading", "5.56x45mm (Marz)") and not M.REG.reloading["5.56x45mm (Marz)"].pipe and M.REG.reloading["5.56x45mm (Marz)"].rate == 40
  and M.isWorkLine("chemistry", "Scavenge Gunpowder") and not M.REG.chemistry["Scavenge Gunpowder"].pipe)
do
  local b, z = npc("Rex Reload", {st = "reloading", plan = {{name = "5.56x45mm (Marz)", target = 100}}})
  at(3, 9)
  local made = workRun(z)
  expect("B no Ammo Maker: the reloader still makes 5.56 from nothing", #made == 3 and stock["SWMG.556x45_Bullet"] == 30, joined(made))
  local cl = M.classify(item("Base.Notebook", {cat = "Literature", w = 0.5}), "Base.Notebook", {})
  expect("B no Ammo Maker: paper pulps into vanilla sheets of paper", cl and cl.out[1][1] == "Base.SheetPaper2" and cl.out[1][2] == 10)
end

-- multiplayer client: nothing installed
mp = true
boot()
expect("B multiplayer client: no pipeline lines, no context options", byName(Prod.Recipes.chemistry, "Make Nitre") == nil
  and (function() local opts = {}; M.onFillPipes(0, {addOption = function(_, t) opts[#opts + 1] = t end}, {BOX.obj}, false); return #opts == 0 end)())
mp = false

-- =========================== C. OFF = as before; ON takes the inputs ===========================
local function scOff(src, on)
  local o = {}
  if not on then o.pipes = false end
  boot(src, o)
  put(BOX, "Base.SheetMetal", 2); put(BOX, "Base.ScrapMetal", 10)
  local b, z = npc("Sam Smith", {st = "smithing", plan = {{name = "Cut Small Sheets", target = 20}, {name = "Smith Nails", target = 500}}})
  at(3, 9)
  local made, why = workRun(z)
  local r = {made = made, why = why, sheet = cnt("Base.SheetMetal"), scrap = cnt("Base.ScrapMetal"), nails = cnt("Base.Nails"),
    small = cnt("Base.SmallSheetMetal")}
  b.prodJob = nil
  r.ok, r.msg = P().Start(z, "smithing", byName(Prod.Recipes.smithing, "Cut Small Sheets"), 1)
  return r
end
local off = scOff()
local function offOk(r) return joined(r.made) == "Smith Nails,Smith Nails,Smith Nails" and r.sheet == 2 and r.scrap == 10 and r.nails == 30 and r.small == 0 end
expect("C OFF: Cut Small Sheets never runs; Smith Nails from nothing as before (3 batches, 30 nails)", offOk(off), joined(off.made) .. " " .. off.nails)
expect("C OFF: nothing taken from base storage (2 sheet metal, 10 scrap left)", off.sheet == 2 and off.scrap == 10)
expect("C OFF: starting a pipeline line by hand is refused", off.ok == false and off.msg == "Crew pipelines are off -- turn them on in the Empire menu first.", off.msg)
local on = scOff(nil, true)
expect("C ON: 2 sheet metal cut into 8 small sheets, 2 nail batches take 6 scrap", on.small == 8 and on.sheet == 0 and on.nails == 20 and on.scrap == 4,
  joined(on.made) .. " small " .. on.small .. " scrap " .. on.scrap)

-- =========================== D. a short maker runs her fallback line ===========================
local function scCut(src)
  boot(src)
  local booked = {}
  EmpireCrewEconomy = {noteJob = function(_, job) booked[#booked + 1] = job end}
  put(BOX, "Base.SheetMetal", 2)
  local b, z = npc("Sam Smith", {st = "smithing", plan = {{name = "Cut Small Sheets", target = 20}}})
  at(3, 9)
  local made1 = workRun(z, 2)
  settle(z); local r = P().PickNext(z, b)
  local res = {made1 = joined(made1), fb = r and r.name, booked = booked, b = b}
  if r then P().AutoStart(z, b, r); P().TakeInputs(z, b) end
  res.status = P().StatusText(b)
  P().Update(z)
  res.made2, res.why = workRun(z)
  res.small, res.sheet, res.scrap = cnt("Base.SmallSheetMetal"), cnt("Base.SheetMetal"), cnt("Base.ScrapMetal")
  res.m = M.pipeMember(b)
  return res
end
local cs = scCut()
expect("D smith: 2 batches of Cut Small Sheets use the 2 sheet metal (8 small sheets)", cs.made1 == "Cut Small Sheets,Cut Small Sheets" and cs.small == 8 and cs.sheet == 0, cs.made1)
expect("D 76 books the batch with the item it took from storage", cs.booked[1] and type(cs.booked[1].inputs) == "table" and cs.booked[1].inputs["Base.SheetMetal"] == 1)
expect("D short of sheet metal: she runs her fallback, Smith Scrap Salvage (5 scrap)", cs.fb == "Smith Scrap Salvage" and cs.scrap == 5, cs.fb)
expect("D her status says what is short and what she does instead", cs.status == "Short of sheet metal (needs 1, base has 0) -- scrap metal instead", cs.status)
expect("D then her points are spent: done for today", cs.why == "workdone" and #cs.made2 == 0, cs.why)
expect("D her record keeps the short for the window", cs.m.short == "short of sheet metal (needs 1, base has 0)" and cs.m.shortKey == "sheetmetal" and cs.m.fb == "Smith Scrap Salvage")

do  -- fallback stocked up: "short of materials", and 63 reads the code
  boot()
  put(BOX, "Base.ScrapMetal", 200)
  local b, z = npc("Sam Smith", {st = "smithing", plan = {{name = "Cut Small Sheets", target = 20}}})
  at(3, 9)
  local made, why = workRun(z)
  expect("D fallback at its target too: workshort, nothing made", why == "workshort" and #made == 0, why)
  expect("D workshort status names the short", P().StatusText(b) == "Short of materials -- short of sheet metal (needs 1, base has 0).", P().StatusText(b))
  expect("D workshort is a pause code with a word", M.PAUSE.workshort and M.PAUSE.workshort.word == "short of materials")
end

local function scTrickle(src)
  boot(src)
  put(BOX, AMP .. "Nitre", 4)
  local b, z = npc("Cora Chem", {st = "chemistry", plan = {{name = "Scavenge Gunpowder", target = 5}}})
  at(3, 9)
  settle(z); local r = P().PickNext(z, b)
  return r and r.name
end
do  -- the chemist short of nitre: the gunpowder trickle instead, then the can once the nitre is in
  boot()
  put(BOX, AMP .. "Nitre", 4); put(BOX, AMP .. "CharcoalPowder", 8); put(BOX, AMP .. "Sulfur", 5)
  local b, z = npc("Cora Chem", {st = "chemistry", plan = {{name = "Scavenge Gunpowder", target = 5}}})
  at(3, 9)
  settle(z); local r = P().PickNext(z, b)
  expect("D chemist short of nitre picks the trickle, Scrounge Gunpowder", r and r.name == "Scrounge Gunpowder", r and r.name)
  if r then P().AutoStart(z, b, r); P().TakeInputs(z, b) end
  local st = P().StatusText(b)
  expect("D status: \"Short of nitre (needs 38, base has 4) -- gunpowder instead\"", st == "Short of nitre (needs 38, base has 4) -- gunpowder instead", st)
  P().Update(z)
  expect("D the trickle: 3 bags of grains (300 grains, 6 rounds of 5.56) for 6 of her points", cnt(AMP .. "GunPowderGrains") == 3
    and near(M.pipeMember(b).bal, PTS - 6), M.pipeMember(b).bal)
  put(BOX, AMP .. "Nitre", 34)
  at(4, 9); readIn(z)
  local made = workRun(z)
  local can = BOX.items[#BOX.items]
  expect("D next day: one can of gunpowder (38 nitre, 8 powder, 5 sulfur gone, 5 points), then her points are spent", made[1] == "Scavenge Gunpowder"
    and cnt("Base.GunPowder") == 1 and cnt(AMP .. "Nitre") == 0 and cnt(AMP .. "CharcoalPowder") == 0 and cnt(AMP .. "Sulfur") == 0
    and #made == 1, joined(made))
  local canUses = nil
  for _, x in ipairs(BOX.items) do if x.ft == "Base.GunPowder" then canUses = x.uses end end
  local led4 = M.pipeData().led[4] or {}
  expect("D the can is full (10 uses) and the ledger books 7000 grains", canUses == 10 and led4.grains and led4.grains.m == 7000,
    tostring(canUses) .. " " .. tostring(led4.grains and led4.grains.m))
end
do  -- without Ammo Maker the chemist's fallback is painkillers (the trickle's grains are not in this game)
  boot(nil, {noAM = true})
  expect("D no Ammo Maker: the chemist's fallback is Scavenge Painkillers", M.fallbackOf("chemistry") == "Scavenge Painkillers"
    and M.fallbackOf("science") == "Scavenge Painkillers")
  boot()
  expect("D with Ammo Maker: the trickle first", M.fallbackOf("chemistry") == "Scrounge Gunpowder")
end

-- =========================== E. the reloader: grains, partial cans, fired casings, primers ===========================
local function scReload(o)
  boot(nil, o)
  put(BOX, AMP .. "GunPowderGrains", 1, {uses = 50})
  put(BOX, "Base.GunPowder", 1, {uses = 3})
  put(BOX, AMP .. "BulletRifleS", 30)
  put(BOX, AMP .. "CasingBottleneckS", 5)
  put(BOX2, AMP .. "CasingBottleneckSOld", 15)
  if o and o.primers then put(BOX, AMP .. "PrimerS", 10) end
  local b, z = npc("Rex Reload", {st = "reloading", plan = {{name = "5.56x45mm (Marz)", target = 1000}}})
  at(3, 9)
  local bc = freshBase(z)
  M.member(b, z).bal = 8.5   -- two batches of 5.56 (2.5 points each) and one of spent brass (3.3)
  local r = {before = M.haveOf(bc, "grains"), casingsBefore = M.haveOf(bc, AMP .. "CasingBottleneckS")}
  r.made, r.why = workRun(z)
  r.rounds = stock["SWMG.556x45_Bullet"] or 0
  for _, x in ipairs(BOX.items) do if x.ft == "Base.GunPowder" then r.canUses = x.uses end end
  r.credit = M.pipeData().credit[M._pipe.siteKey(SITE)].grains
  r.after = M.haveOf(freshBase(z), "grains")
  r.m, r.b, r.z = M.pipeMember(b), b, z
  return r
end
local rl = scReload()
expect("E grains in storage: 50 loose + a can with 3 uses (2100) = 2150; fired casings count (5 + 15)", rl.before == 2150 and rl.casingsBefore == 20, rl.before)
expect("E two batches of 20 rounds, then short of casings: Pick Up Spent Brass", joined(rl.made) == "5.56x45mm (Marz),5.56x45mm (Marz),Pick Up Spent Brass"
  and rl.rounds == 20 and cnt(AMP .. "RecBrass") == 2, joined(rl.made))
expect("E grains: the loose 50 first, then one use of the can at a time; the rest is credit (450)", rl.canUses == 1 and near(rl.credit, 450)
  and cnt(AMP .. "GunPowderGrains") == 0 and rl.after == 1150, tostring(rl.canUses) .. " " .. tostring(rl.credit))
expect("E heads and casings taken (10 heads left, no casings)", cnt(AMP .. "BulletRifleS") == 10 and cnt(AMP .. "CasingBottleneckS") == 0
  and cnt(AMP .. "CasingBottleneckSOld") == 0)
expect("E her short says the calibre's casings", rl.m.short == "short of casings (BottleneckS) (needs 10, base has 0)", rl.m.short)
local rp = scReload({primers = true})
expect("E Primers on: a round takes a primer (10 primers: one batch)", rp.rounds == 10 and cnt(AMP .. "PrimerS") == 0, rp.rounds)
expect("E Primers on: lineInputs adds the primer", #M.lineInputs("5.56x45mm (Marz)") == 4 and M.lineInputs("5.56x45mm (Marz)")[4].item == AMP .. "PrimerS")
expect("E Primers on: the next batch is short of primers", (function()
  local ok, why = M.canMake(freshBase(rp.z), "5.56x45mm (Marz)", 10)
  return ok == false and why == "short of primers (S) (needs 10, base has 0)" end)())
expect("E Primers on: her chain lines come in (Make Primers (S) at its keep 300)", (function()
  for _, e in ipairs(M.autoLines(freshBase(rp.z), "reloading", rp.b.prodPlan)) do if e.name == "Make Primers (S)" and e.target == 300 then return true end end
  return false end)())
local manual = {}
expect("E the window's starting a batch by hand: as many as storage has parts for", (function()
  boot()
  put(BOX, AMP .. "GunPowderGrains", 10, {uses = 100}); put(BOX, AMP .. "BulletRifleS", 100); put(BOX, AMP .. "CasingBottleneckS", 25)
  local b, z = npc("Rex Reload", {st = "reloading", plan = {{name = "5.56x45mm (Marz)", target = 1000}}})
  at(3, 9)
  settle(z)
  local ok = P().Start(z, "reloading", byName(Prod.Recipes.reloading, "5.56x45mm (Marz)"), 5)
  local q = b.prodJob and b.prodJob.qty
  b.prodJob = nil
  put(BOX, AMP .. "CasingBottleneckS", 0)
  for i = #BOX.items, 1, -1 do if BOX.items[i].ft == AMP .. "CasingBottleneckS" then BOX:Remove(BOX.items[i]) end end
  local ok2, msg = P().Start(z, "reloading", byName(Prod.Recipes.reloading, "5.56x45mm (Marz)"), 5)
  manual = {tostring(ok), tostring(q), tostring(ok2), tostring(msg)}
  return ok and q == 2 and ok2 == false and msg == "Rex can't start it: short of casings (BottleneckS) (needs 10, base has 0). Base storage is counted on the hour."
end)(), joined(manual))

-- =========================== F. scavengers: car salvage run, rare finds ===========================
boot()
do
  local b, z = npc("Max Mech", {st = "mechanical", plan = {{name = "Salvage Scrap Metal", target = 100000}}})
  at(4, 9)
  local m = M.member(b, z)
  M._rand = seq({0.5, 0.1, 0.5, 0.1, 0.1, 0.5, 0.1, 0.25, 0.0, 0.7})
  settle(z)
  local got = M.carRun(z, m, 20, 4)
  expect("F car run: 20 points bring 3 parts (1-2 per 10 points), weighted: 2 tyres and a heavy-duty battery",
    got == 3 and cnt("Base.NormalTire1") == 2 and cnt("Base.CarBattery2") == 1, got)
  m.scavDay = 4
  local txt = M.scavText("mechanical", m, M.REG.mechanical["Salvage Scrap Metal"])
  expect("F status: \"Out on a car salvage run (back with tyres, a car battery, scrap metal)\"", txt == "Out on a car salvage run (back with tyres, a car battery, scrap metal)", txt)
  M._rand = function() return 0.1 end
  M._exists["Base.OldTire1"] = false
  m.carCarry = 0
  expect("F a part that is not in this game is skipped", M.carRun(z, m, 10, 4) == 0 and cnt("Base.OldTire1") == 0)
  M._exists["Base.OldTire1"] = nil
  M._rand = function() return 0.5 end
  m.bal, m.carCarry = 20, 0
  local made = workRun(z)
  expect("F through her work: 4 batches of scrap (40) and 3 parts on top", #made == 4 and cnt("Base.ScrapMetal") == 40
    and cnt("Base.NormalSuspension1") == 3, joined(made))
  m.bal = 5
  settle(z); local r = P().PickNext(z, b)
  if r then P().AutoStart(z, b, r); P().TakeInputs(z, b) end
  local st = P().StatusText(b)
  expect("F the status while out", st == "Out on a car salvage run (back with tyres, a car battery, suspension, scrap metal)", st)
  P().Update(z)
  expect("F car parts count in the Salvage chain", (function()
    for _, c in ipairs(M.chainStatus(nil)) do
      if c.key == "salvage" then for _, s in ipairs(c.stages) do if s.key == "carparts" then return s.stock == 6 and s.workers[1] == "Max" end end end
    end return false end)())
  -- rare finds
  at(4, 20)
  M._rand = seq({0.01, 0.0, 0.0})
  hourly()
  expect("F rare find at 20:00: console line, halo, the items in storage",
    lastLine("rare find: Max Mech came back with heavy-duty tyre set (4) (mechanic, day 4)") ~= nil
    and (function() for _, h in ipairs(halos) do if h.msg == "Max found: Heavy-duty tyre set" then return true end end return false end)()
    and cnt("Base.NormalTire2") == 4, lastLine("rare find"))
  local rf = M.recentFinds(nil)
  expect("F recentFinds: { worker, label, day, trade }", #rf == 1 and rf[1].worker == "Max" and rf[1].label == "Heavy-duty tyre set"
    and rf[1].day == 4 and rf[1].trade == "mechanic")
  at(4, 21); M._rand = function() return 0.0 end; hourly()
  expect("F one roll a day", #M.recentFinds(nil) == 1)
  at(5, 20); hourly()
  expect("F no roll on a day she did not go out", #M.recentFinds(nil) == 1)
  at(6, 9); M._rand = function() return 0.5 end; workRun(z)
  at(6, 20); M._rand = function() return 0.2 end; hourly()
  expect("F a roll over her chance finds nothing", #M.recentFinds(nil) == 1)
  for d = 7, 17 do
    at(d, 9); M._rand = function() return 0.5 end; workRun(z)
    at(d, 20); M._rand = function() return 0.0 end; hourly()
  end
  rf = M.recentFinds(nil)
  local ds = {}; for _, f in ipairs(rf) do ds[#ds + 1] = f.day end
  expect("F recentFinds keeps the last 10, newest first", #rf == 10 and rf[1].day == 17 and rf[10].day == 8, joined(ds))
  expect("F chance: 5% + 1% a level, at most 15%", near(M.rareChance(1), 0.06) and near(M.rareChance(5), 0.10)
    and near(M.rareChance(10), 0.15) and near(M.rareChance(14), 0.15))
  M._rand = nil
end

-- =========================== G. junk: protections, keep counts, salvage bins ===========================
-- the review's list (vanilla 42.22.2 display categories): none of it is junk outside a salvage bin
local KIT_LIST = {
  {"Base.Jacket_Leather", {cat = "Clothing", tags = {["base:ripclothingleather"] = true}, bite = 20, scratch = 40}},
  {"Base.Jacket_Padded", {cat = "Clothing", bite = 10, scratch = 20, cls = {Clothing = true}, fabric = "Cotton"}},
  {"Base.Jacket_ArmyCamoGreen", {cat = "Clothing", tags = {["base:ripclothingcotton"] = true}, bite = 30, scratch = 50}},
  {"Base.Hat_BaseballCap", {cat = "Accessory", tags = {["base:ripclothingcotton"] = true}}},
  {"Base.HamRadio1", {cat = "Communications", cls = {Radio = true}, w = 15}},
  {"Base.RadioRed", {cat = "Communications", cls = {Radio = true}, w = 1.5}},
  {"Base.WalkieTalkie1", {cat = "Communications", cls = {Radio = true}, w = 1}},
  {"Base.CDplayer", {cat = "Electronics", cls = {Radio = true}, w = 0.8}},
  {"Base.Torch", {cat = "LightSource", mv = 10, tags = {["base:flashlight"] = true}}},
  {"Base.Lantern_Propane", {cat = "LightSource", mv = 20}},
  {"Base.KitchenKnife", {cat = "CookingWeapon", cls = {HandWeapon = true}, mv = 10}},
  {"Base.Spoon", {cat = "CookingWeapon", cls = {HandWeapon = true}, mv = 5}},
  {"Base.Hammer", {cat = "ToolWeapon", cls = {HandWeapon = true}, mv = 30, tags = {["base:hammer"] = true}}},
  {"Base.BrassNameplate", {cat = "JunkWeapon", cls = {HandWeapon = true}, tags = {["base:hasmetal"] = true}}},
  {"Base.Bag_BigHikingBag", {cat = "Bag", cls = {InventoryContainer = true}, tags = {["base:isfirefuel"] = true}}},
  {"Base.Medal_Gold", {cat = "Memento", tags = {["base:hasmetal"] = true}}},
  {"Base.UmbrellaBlack", {cat = "Household", mv = 9}},
  {"Base.JarLid", {cat = "Cooking", mv = 10}},
  {"Base.Extinguisher", {cat = "Household", mv = 25}},
  {"Base.Money", {cat = "Junk", tags = {["base:isfirefuel"] = true}}},
  {"Base.MyModPot", {cat = "Cooking", mv = 40}},
  {"Base.CarBatteryCharger", {cat = "Electronics", tags = {["base:miscelectronic"] = true}}},
}
local function leaksOf()
  local leaked = {}
  for _, k in ipairs(KIT_LIST) do if M.classify(item(k[1], k[2]), k[1], {}) ~= nil then leaked[#leaked + 1] = k[1] end end
  return leaked
end
local function scJunk(src)
  boot(src)
  local BIN = storeBox("crate", 6081, 5228)
  local KEEPBOX = storeBox("crate", 6082, 5228)
  local PINV = cont("none", 6079, 5229, {parent = PLAYER}); ROWS[#ROWS + 1] = PINV
  M.setMark(BIN, "bin"); M.setMark(KEEPBOX, "keep")
  put(BOX, "Base.Pot", 3, {cat = "Cooking", mv = 40})
  put(BOX, "Base.Pot", 1, {cat = "Cooking", mv = 40, fav = true})
  put(BOX, "Base.PopEmpty", 6, {cat = "Junk", mv = 10})
  put(BOX, "Base.Pistol", 1, {cat = "Weapon", cls = {HandWeapon = true}, ranged = true, mv = 60})
  put(BOX, "Base.NormalTire1", 1, {cat = "VehicleMaintenance", cond = 0, w = 10})
  put(BOX, "Base.NormalTire1", 1, {cat = "VehicleMaintenance", cond = 60, w = 10})
  put(BOX, "Base.BrassScrap", 1, {cat = "Material", w = 0.5})
  -- kit (vanilla 42.22.2 categories): melee weapons, a light, a memento, a rare find -- never broken down
  put(BOX, "Base.KitchenKnife", 3, {cat = "CookingWeapon", cls = {HandWeapon = true}, mv = 10, tags = {["base:hasmetal"] = true}})
  put(BOX, "Base.Pan", 3, {cat = "CookingWeapon", cls = {HandWeapon = true}, mv = 20})
  put(BOX, "Base.Torch", 2, {cat = "LightSource", mv = 10, tags = {["base:flashlight"] = true}})
  put(BOX, "Base.TrophyGold", 1, {cat = "Memento"})
  put(BOX, "Base.Kettle", 3, {cat = "Cooking", mv = 30, md = {empireRare = true}})
  put(BIN, "Base.Pan", 1, {cat = "CookingWeapon", cls = {HandWeapon = true}, mv = 30})
  put(BIN, "Base.TrophyGold", 1, {cat = "Memento"})
  put(BIN, "Base.Machete", 1, {cat = "Weapon", cls = {HandWeapon = true}, mv = 60})
  put(BIN, "Base.TinnedBeans", 1, {cat = "Food", cls = {Food = true}})
  put(KEEPBOX, "Base.Kettle", 2, {cat = "Cooking", mv = 30})
  put(PINV, "Base.Pot", 1, {cat = "Cooking", mv = 60})
  local b, z = npc("Max Mech", {st = "mechanical", plan = {{name = "Salvage Scrap Metal", target = 200}}})
  at(4, 9)
  hourly()
  local m = M.pipeMember(b)
  local r = {pots = cntIn(BOX, "Base.Pot"), cans = cntIn(BOX, "Base.PopEmpty"), pistol = cntIn(BOX, "Base.Pistol"),
    tyres = cntIn(BOX, "Base.NormalTire1"), trophy = cntIn(BOX, "Base.TrophyGold"), brass = cntIn(BOX, AMP .. "RecBrass"),
    binBrass = cntIn(BIN, AMP .. "RecBrass"), binTrophy = cntIn(BIN, "Base.TrophyGold"),
    kit = cntIn(BOX, "Base.KitchenKnife") + cntIn(BOX, "Base.Pan") + cntIn(BOX, "Base.Torch") + cntIn(BOX, "Base.Kettle"),
    boxScrap = cntIn(BOX, "Base.ScrapMetal"), pans = cntIn(BIN, "Base.Pan"), machete = cntIn(BIN, "Base.Machete"),
    beans = cntIn(BIN, "Base.TinnedBeans"), binScrap = cntIn(BIN, "Base.ScrapMetal"), kettles = cntIn(KEEPBOX, "Base.Kettle"),
    carried = cntIn(PINV, "Base.Pot"), broken = m and m.made["junk broken down"], bal = m and m.bal, m = m, z = z, b = b}
  for _, x in ipairs(BOX.items) do if x.ft == "Base.NormalTire1" then r.tyreCond = x.cond end end
  at(4, 10); hourly()
  r.broken2 = m and m.made["junk broken down"]
  r.made = workRun(z)
  r.scrapAfter = cnt("Base.ScrapMetal")
  return r
end
local jk = scJunk()
local function keepOk(r) return r.pots == 3 and r.cans == 4 end
local function neverOk(r) return r.pistol == 1 and r.machete == 1 and r.beans == 1 and r.carried == 1 and r.kettles == 2 end
local function kitOk(r) return r.kit == 11 and r.trophy == 1 end
expect("G keep counts: 2 pots kept (plus the favourite), 4 empty pop cans kept", keepOk(jk), jk.pots .. " " .. jk.cans)
expect("G never touched: guns, a machete and food in a salvage bin, a never-salvage box, the player's inventory", neverOk(jk))
expect("G kit stays: kitchen knives and frying pans (melee weapons), torches, a gold trophy (a memento), rare-find kettles",
  kitOk(jk), jk.kit .. " " .. jk.trophy)
expect("G a salvage bin is broken down whole (a frying pan -> 1 scrap, a gold trophy -> 30 brass in the bin)", jk.pans == 0
  and jk.binScrap == 1 and jk.binTrophy == 0 and jk.binBrass == 30)
expect("G broken car part (condition 0) -> scrap; the working one is kept", jk.tyres == 1 and jk.tyreCond == 60)
expect("G brass junk -> brass (brass scrap: 5)", jk.brass == 5)
expect("G 7 items broken down in one pass: up to half her day's points' worth, as a bonus (her points untouched)",
  jk.broken == 7 and near(jk.bal, PTS) and jk.boxScrap == 3, tostring(jk.broken) .. " bal " .. tostring(jk.bal) .. " scrap " .. jk.boxScrap)
expect("G the bonus is spent: nothing more that day", jk.broken2 == 7)
expect("G she still goes out at the full rate (1 batch of 10 scrap on her 7.6 points)", #jk.made == 1 and jk.scrapAfter == 14, #jk.made .. " " .. jk.scrapAfter)
do
  local c = function(o, ft) return M.classify(item(ft or "Base.X", o), ft or "Base.X", {}) end
  local bin = function(o, ft) return M.classify(item(ft or "Base.X", o), ft or "Base.X", {bin = true}) end
  expect("G never-list: favourite, weapon, ammo, gun part, food, seeds, key, map, medicine (even in a salvage bin)",
    bin({cat = "Cooking", mv = 30, fav = true}) == nil and bin({cat = "Weapon", mv = 60}) == nil and bin({cat = "Ammo"}) == nil
    and bin({cat = "WeaponPart", cls = {WeaponPart = true}}) == nil and bin({cat = "Food", cls = {Food = true}}) == nil
    and bin({cat = "Gardening"}) == nil and bin({cls = {Key = true}}) == nil and bin({cls = {MapItem = true}}) == nil
    and bin({cat = "FirstAid"}) == nil and bin({}, "Base.ScrapMetal") == nil)
  expect("G a never-salvage box: nothing in it is junk", M.classify(item("Base.Pot", {cat = "Cooking", mv = 60}), "Base.Pot", {keep = true}) == nil)
  expect("G a salvage bin ignores keep counts and categories (a tool, a doll by weight)", bin({cat = "Household", mv = 30, tags = {["base:hammer"] = true}}).keep == nil
    and bin({cat = "Toy", w = 1}).out[1][1] == "Base.ScrapMetal")
  expect("G a working car part is not junk; a broken door gives sheet metal and scrap", c({cat = "VehicleMaintenance", cond = 40}, "Base.FrontCarDoor1") == nil
    and c({cat = "VehicleMaintenance", cond = 0, w = 30}, "Base.FrontCarDoor1").out[1][1] == "Base.SheetMetal"
    and near(c({cat = "VehicleMaintenance", cond = 0, w = 30}, "Base.FrontCarDoor1").out[1][2], 3))
  expect("G plain cotton clothing -> ripped sheets by covered parts, 2 of each kept; a radio only in a salvage bin",
    c({cat = "Clothing", tags = {["base:ripclothingcotton"] = true}, parts = 3}).out[1][2] == 3
    and c({cat = "Clothing", tags = {["base:ripclothingcotton"] = true}}).keep == 2
    and c({cat = "Communications", cls = {Radio = true}, w = 1}) == nil
    and bin({cat = "Communications", cls = {Radio = true}, w = 1}).out[1][1] == "Base.ElectronicsScrap")
  local leaked = leaksOf()
  expect("G kept outside salvage bins: leather and protective clothing, accessories, radios, walkie-talkies, lights, melee weapons,"
    .. " bags, mementos, anything not on the junk list", #leaked == 0, joined(leaked))
  expect("G plain junk on the list: a pot, a can, headphones, a T-shirt, jeans, a wooden spoon", c({cat = "Cooking", mv = 40}, "Base.Pot") ~= nil
    and c({cat = "Junk", mv = 10}, "Base.PopEmpty").keep == 4
    and c({cat = "Electronics", tags = {["base:miscelectronic"] = true}}, "Base.Headphones").out[1][1] == "Base.ElectronicsScrap"
    and c({cat = "Clothing", tags = {["base:ripclothingcotton"] = true}}, "Base.Tshirt_DefaultTEXTURE_TINT") ~= nil
    and c({cat = "Clothing", tags = {["base:ripclothingdenim"] = true}, bite = 10, scratch = 20}, "Base.Trousers_Denim").out[1][1] == "Base.DenimStrips"
    and c({cat = "Cooking", tags = {["base:isfirefuel"] = true}, w = 0.1}, "Base.WoodenSpoon").cls == "wood")
  expect("G a rare find (marked when found) stays even when it is plain junk", c({cat = "Cooking", mv = 40, md = {empireRare = true}}, "Base.Pot") == nil)
end

-- =========================== H. paper and skill books ===========================
do
  boot()
  put(BOX, "Base.Notebook", 1, {cat = "Literature", w = 0.5})
  put(BOX, "Base.Notebook", 1, {cat = "Literature", w = 0.5, custom = true})
  put(BOX, "Base.Journal", 1, {cat = "Literature", w = 1})
  put(BOX, "Base.Notepad", 1, {cat = "Literature", w = 0.2})
  put(BOX, "Base.BookCarpentry1", 2, {cat = "SkillBook", w = 0.5})
  put(BOX, "Base.MagazineA", 1, {cat = "RecipeResource", w = 0.2, teach = {"Make A"}})
  put(BOX, "Base.MagazineB", 1, {cat = "RecipeResource", w = 0.2, teach = {"Make B"}})
  put(BOX, "Base.MagazineC", 1, {cat = "RecipeResource", w = 0.2, teach = "boom"})
  KNOWN = {"Make A"}
  local bc_, zc = npc("Cora Chem", {st = "chemistry", plan = {{name = "Scavenge Painkillers", target = 10}}})
  local bk, zk = npc("Cal Carpenter", {st = "carpentry", plan = {{name = "Salvage Planks", target = 100}}})
  at(4, 9)
  hourly()
  expect("H paper -> filter paper: notebook 10, journal 20, notepad 2, a skill book 5, a known magazine 2 = 39", cnt(AMP .. "FilterPaper") == 39, cnt(AMP .. "FilterPaper"))
  expect("H kept: a notebook someone wrote in, a magazine with a recipe King lacks, one the check fails on",
    cntIn(BOX, "Base.Notebook") == 1 and cntIn(BOX, "Base.MagazineB") == 1 and cntIn(BOX, "Base.MagazineC") == 1 and cntIn(BOX, "Base.MagazineA") == 0)
  expect("H skill books: one library copy stays, the spare is read and pulped", cntIn(BOX, "Base.BookCarpentry1") == 1
    and lastLine("Cal Carpenter read BookCarpentry1 before it was pulped: carpentry +1 (at most +5)") ~= nil)
  local mk = M.pipeMember(bk)
  expect("H the carpenter's study bonus: +1 level", M.studyOf(mk, "carpentry") == 1)
  mk.study.carpentry.n = 9
  expect("H study bonus at most +5", M.studyOf(mk, "carpentry") == 5)
  at(5, 9); M.member(bk, zk)
  expect("H her points count the studied levels (skill 1 + 5)", near(mk.pts, 10 * M.skillFactor(mk.lv + 5) * mk.wb), mk.pts)
  M.setPipelines(false)
  at(6, 9); M.member(bk, zk)
  expect("H pipelines off: no study bonus", near(mk.pts, 10 * M.skillFactor(mk.lv) * mk.wb), mk.pts)
  local mag = function(teach, bin) return M.classify(item("Base.Mag", {cat = "RecipeResource", w = 0.2, teach = teach}), "Base.Mag", {bin = bin}) end
  KNOWN = {"Make A"}
  expect("H magazines: pulped only when King knows every recipe (a salvage bin takes any)", mag({"Make A"}) ~= nil and mag({"Make A", "Make B"}) == nil
    and mag("boom") == nil and mag(nil) == nil and mag({"Make B"}, true) ~= nil)
end

-- =========================== I. bird feeders and nitre beds ===========================
local function scBirds(keeper, src)
  boot(src)
  local F1 = amPlace("ammomaker_BirdFeeder", "ammoMakerBirdFeeder", 6083, 5230)
  local F2 = amPlace("ammomaker_BirdFeeder", "ammoMakerBirdFeeder", 6085, 5230)
  local BED = amPlace("ammomaker_NitreBed", "ammoMakerNitreBeds", 6087, 5230)
  put(BOX, "Base.CarrotSeed", 30); put(BOX, "Base.CarrotBagSeed2", 2); put(BOX, "Base.TomatoSeed", 15)
  put(BOX, "Base.Dung_Cow", 25)
  if keeper then npc("Sue Sorter", keeper) end
  npc("Cora Chem", {st = "chemistry", plan = {{name = "Scavenge Painkillers", target = 10}}})
  at(5, 8)
  hourly()
  return F1, F2, BED
end
do
  local F1, F2, BED = scBirds({prog = "NPCHaul"})
  expect("I sorter on duty: 6 spare carrot seeds into each feeder (packets stay, tomatoes under 20 stay)",
    #F1.items == 6 and #F2.items == 6 and cntIn(BOX, "Base.CarrotSeed") == 18 and cntIn(BOX, "Base.CarrotBagSeed2") == 2
    and cntIn(BOX, "Base.TomatoSeed") == 15, #F1.items .. " " .. #F2.items)
  expect("I nitre bed: 20 dung in (it holds 20)", cntIn(BED, "Base.Dung_Cow") == 20 and cntIn(BOX, "Base.Dung_Cow") == 5)
  for i = #F1.items, 1, -1 do table.remove(F1.items, i) end
  for _ = 1, 6 do F1:AddItem(AMP .. "BirdExcrement") end
  for _ = 1, 3 do BED:AddItem(AMP .. "Nitre") end
  for _ = 1, 4 do for i = #BOX.items, 1, -1 do if BOX.items[i].ft == "Base.CarrotSeed" then BOX:Remove(BOX.items[i]); break end end end
  at(5, 9)
  hourly()
  expect("I droppings and nitre come back to storage", cnt(AMP .. "BirdExcrement") == 6 and cnt(AMP .. "Nitre") == 3
    and cntIn(F1, AMP .. "BirdExcrement") == 0 and cntIn(BED, AMP .. "Nitre") == 0)
  expect("I each crop keeps 20 for sowing (a packet counts 5): 14 loose + 2 packets leave 4 to spare", #F1.items == 4
    and cntIn(BOX, "Base.CarrotSeed") == 10, #F1.items .. " " .. cntIn(BOX, "Base.CarrotSeed"))
end
do
  local F1 = scBirds(nil)
  expect("I nobody on sorter or farmer duty: no feeding", #F1.items == 0 and cntIn(BOX, "Base.CarrotSeed") == 30)
  F1 = scBirds({prog = "NPCHaul", away = true})
  expect("I the sorter away from the base: no feeding", #F1.items == 0)
  F1 = scBirds({prog = "NPCFarm"})
  expect("I a farmer on duty feeds them too", #F1.items == 6)
  F1 = scBirds({prog = "NPCLivestock"})
  expect("I the animal keeper on duty feeds them too", #F1.items == 6)
end
do  -- a day's feeding is capped
  local F1 = scBirds({prog = "NPCHaul"})
  put(BOX, "Base.CarrotSeed", 100)
  for h = 9, 16 do
    for i = #F1.items, 1, -1 do table.remove(F1.items, i) end
    at(5, h); hourly()
  end
  expect("I at most 10 droppings' worth a feeder a day (10 seeds)", M.pipeData().feed["6083,5230,0"].n == 10, M.pipeData().feed["6083,5230,0"].n)
end
local function scInsects(crickets, src)
  boot(src)
  local F1 = amPlace("ammomaker_BirdFeeder", "ammoMakerBirdFeeder", 6083, 5230)
  local KEEPBOX = storeBox("crate", 6082, 5228)
  M.setMark(KEEPBOX, "keep")
  put(BOX, "Base.TomatoSeed", 15)                  -- under the 20 kept for sowing: none to spare
  put(BOX, "Base.Cricket", crickets)
  put(KEEPBOX, "Base.Cricket", 30)                -- a "never salvage" box: never fed
  put(BOX, "Base.CarrotBagSeed2", 10)             -- packets: never opened
  npc("Sue Sorter", {prog = "NPCHaul"})
  at(5, 8); hourly()
  return F1, KEEPBOX
end
do  -- insects when no seeds are spare: over the 10 kept, a 0.1 kg cricket is 5 droppings' worth
  local F1, KB = scInsects(14)
  expect("I no spare seeds: 2 crickets (10 droppings' worth) into the feeder, 10 kept back, the keep box untouched",
    cntIn(F1, "Base.Cricket") == 2 and cntIn(BOX, "Base.Cricket") == 12 and cntIn(KB, "Base.Cricket") == 30
    and cntIn(F1, "Base.TomatoSeed") == 0 and cntIn(BOX, "Base.CarrotBagSeed2") == 10, cntIn(F1, "Base.Cricket") .. " " .. cntIn(BOX, "Base.Cricket"))
  local amHourDrop = AMOUT.drop
  at(5, 9); amHour(9)
  expect("I Ammo Maker turns a cricket into 5 droppings", AMOUT.drop - amHourDrop == 10 and cntIn(F1, AMP .. "BirdExcrement") == 10)
  expect("I the window's seeds stage counts spare insects", (function()
    for _, c in ipairs(M.chainStatus(nil)) do for _, s in ipairs(c.stages) do
      if c.key == "nitre" and s.key == "seeds" then return s.stock == 2 end
    end end return false end)())
  F1 = scInsects(11)
  expect("I 11 crickets: one goes, 10 stay kept", cntIn(F1, "Base.Cricket") == 1 and cntIn(BOX, "Base.Cricket") == 10, cntIn(F1, "Base.Cricket"))
end

-- =========================== J. electrolysis, the window contract ===========================
boot(nil, {primers = true})
do
  put(BOX, AMP .. "Salt", 3); put(BOX, AMP .. "Potash", 5)
  local b, z = npc("Cora Chem", {st = "chemistry", plan = {{name = "Make Potassium Chlorate", target = 4}}})
  at(4, 9)
  local ok, why, key = M.canMake(freshBase(z), "Make Potassium Chlorate", 2)
  expect("J no Electrolysis Setup: \"build an Electrolysis Setup (needs power)\"", ok == false and why == "build an Electrolysis Setup (needs power)" and key == "electro", why)
  local cs0 = M.chainStatus(nil)
  local prim = nil
  for _, c in ipairs(cs0) do if c.key == "primers" then prim = c end end
  expect("J the Primers chain says it too", prim and prim.bottleneck == "electro" and prim.advice == "Build an Electrolysis Setup in the base and give it power.", prim and prim.bottleneck)
  local EL = amPlace("ammomaker_ElectrolysisSetup", "ammoMakerElectrolysisSetups", 6089, 5230)
  ok, why = M.canMake(freshBase(z), "Make Potassium Chlorate", 2)
  expect("J a setup without power: \"the Electrolysis Setup has no power\"", ok == false and why == "the Electrolysis Setup has no power", why)
  EL.sq.power = true
  ok = M.canMake(freshBase(z), "Make Potassium Chlorate", 2)
  local made = workRun(z, 1)
  expect("J powered: potassium chlorate made from 3 salt and 5 potash", ok == true and made[1] == "Make Potassium Chlorate"
    and cnt(AMP .. "PotassiumChlorate") == 2 and cnt(AMP .. "Salt") == 0 and cnt(AMP .. "Potash") == 0)
end

-- context menu: the two marks
boot()
do
  local opts = {}
  local ctx = {addOption = function(_, t, target, fn) opts[#opts + 1] = {t = t, target = target, fn = fn} end}
  M.onFillPipes(0, ctx, {BOX.obj}, false)
  expect("J context menu on a box: never salvage, salvage bin", #opts == 2 and opts[1].t == "Crew: never salvage from here" and opts[2].t == "Crew: use as salvage bin")
  opts[1].fn(opts[1].target)
  expect("J the mark is saved in our mod data", M.markOf(BOX) == "keep" and lastLine("the crew never salvages from it") ~= nil)
  opts = {}; M.onFillPipes(0, ctx, {BOX.obj}, false)
  expect("J and can be taken back", opts[1].t == "Crew: may salvage from here again")
  local F = amPlace("ammomaker_BirdFeeder", "ammoMakerBirdFeeder", 6083, 5230)
  opts = {}; M.onFillPipes(0, ctx, {F.obj}, false); M.onFillPipes(0, ctx, {BOX.obj}, true)
  expect("J no options on Ammo Maker's own places, none on the test pass", #opts == 0)
end

local KINDS = {good = true, work = true, station = true, loot = true}
local function chainsOk(cs)
  if type(cs) ~= "table" or #cs == 0 then return false, "no chains" end
  for _, c in ipairs(cs) do
    if type(c.key) ~= "string" or type(c.label) ~= "string" or type(c.stages) ~= "table" then return false, "chain fields" end
    if (c.bottleneck ~= nil and type(c.bottleneck) ~= "string") or (c.advice ~= nil and type(c.advice) ~= "string") then return false, "bottleneck" end
    local keys = {}
    for _, s in ipairs(c.stages) do
      keys[s.key] = true
      if type(s.key) ~= "string" or type(s.label) ~= "string" or not KINDS[s.kind] then return false, "stage " .. tostring(s.key) end
      if s.stock ~= nil and type(s.stock) ~= "number" then return false, "stock " .. s.key end
      if type(s.madePerDay) ~= "number" or type(s.usedPerDay) ~= "number" then return false, "perDay " .. s.key end
      if type(s.workers) ~= "table" then return false, "workers " .. s.key end
      for _, w in ipairs(s.workers) do if type(w) ~= "string" then return false, "worker " .. s.key end end
      if s.stations ~= nil and (type(s.stations.label) ~= "string" or type(s.stations.count) ~= "number") then return false, "stations " .. s.key end
      if s.stations ~= nil and s.kind ~= "station" then return false, "stations on a " .. s.kind end
      if s.short ~= nil and type(s.short) ~= "string" then return false, "short " .. s.key end
    end
    if c.bottleneck and not keys[c.bottleneck] then return false, "bottleneck " .. c.bottleneck .. " is not a stage" end
    if #c.stages > 12 then return false, c.key .. " has " .. #c.stages .. " stages (the window shows 12)" end
  end
  return true
end
local function labels(cs) local t = {}; for _, c in ipairs(cs or {}) do t[#t + 1] = c.label end; return joined(t) end
local function wantedOk(w)
  if type(w) ~= "table" or #w > 8 then return false end
  for i, e in ipairs(w) do
    if type(e.label) ~= "string" or type(e.examples) ~= "string" or type(e.feeds) ~= "string" or type(e.urgency) ~= "number"
       or e.urgency < 0 or e.urgency > 1 or (i > 1 and e.urgency > w[i - 1].urgency) then return false end
  end
  return true
end

-- =========================== S. workstations: furnace, forges, charcoal kiln ===========================
local FURN, PFORGE, FORGE, AFORGE, KILN = "crafted_01_112", "crafted_01_62", "crafted_01_42", "crafted_02_25", "crafted_01_126"
local SMITH_LINES = {"Cast Rifle Heads (S)", "Form Casings (BottleneckS)", "Form Casings (StraightS)", "Punch Primer Cups (S)", "Burn Charcoal"}
local function scStation(sprites, src)
  boot(src)
  clearStations()
  for i, sp in ipairs(sprites) do station(sp, 6071 + i, 5224) end
  put(BOX, "Base.ScrapMetal", 20); put(BOX, "Base.CharcoalCrafted", 40); put(BOX, AMP .. "RecBrass", 40); put(BOX, "Base.Log", 10)
  local b, z = npc("Sam Smith", {st = "smithing", plan = {{name = "Cast Rifle Heads (S)", target = 500}}})
  npc("Rex Reload", {st = "reloading", plan = {{name = "5.56x45mm (Marz)", target = 1000}}})
  at(4, 9)
  local res = {b = b, z = z, bc = freshBase(z)}
  for _, nm in ipairs(SMITH_LINES) do
    local ok, why, key = M.canMake(res.bc, nm, byName(Prod.Recipes.smithing, nm).outCount)
    res[nm] = ok and "ok" or (tostring(why) .. "|" .. tostring(key))
  end
  return res
end
local function stnOk(r) return r["Cast Rifle Heads (S)"] == "needs a furnace in the base|furnace" end
local s0 = scStation({})
expect("S no furnace: bullet heads are blocked (\"needs a furnace in the base\")", stnOk(s0), s0["Cast Rifle Heads (S)"])
expect("S no stations: rifle casings need an Advanced Forge, straight casings a Forge, primer cups a forge, charcoal a kiln",
  s0["Form Casings (BottleneckS)"] == "needs an Advanced Forge in the base|aforge" and s0["Form Casings (StraightS)"] == "needs a Forge in the base|forge"
  and s0["Punch Primer Cups (S)"] == "needs a forge in the base|pforge" and s0["Burn Charcoal"] == "needs a charcoal pit or kiln in the base|kiln",
  s0["Form Casings (StraightS)"] .. " / " .. s0["Punch Primer Cups (S)"] .. " / " .. s0["Burn Charcoal"])
-- every station short the smith hit stays for the window, also after a later pick he could only afford part of
local function smithShortsOk(r, made)
  local m = M.pipeMember(r.b)
  return made[1] == "Smith Scrap Salvage" and m.shortAll and m.shortAll.furnace and m.shortAll.furnace.why == "needs a furnace in the base"
    and m.shortAll.aforge and M.shortsByGroup().furnace == "needs a furnace in the base"
end
do
  local made = workRun(s0.z)
  local m = M.pipeMember(s0.b)
  expect("S the smith without a furnace runs his fallback; the window keeps the station shorts", smithShortsOk(s0, made),
    joined(made) .. " " .. tostring(m.short))
  local cs = M.chainStatus(nil)
  local ammo, gp = nil, nil
  for _, c in ipairs(cs) do if c.key == "ammo" then ammo = c elseif c.key == "gunpowder" then gp = c end end
  local fst, gst = nil, nil
  for _, st in ipairs(ammo.stages) do if st.key == "furnace" then fst = st elseif st.key == "forge" then gst = st end end
  expect("S chainStatus: the missing furnace is the ammunition bottleneck, with the advice to build one", ammo.bottleneck == "furnace"
    and ammo.advice == "Build a furnace in the base (a primitive one will do): the smith casts bullet heads in it."
    and fst.short == "needs a furnace in the base" and fst.stations.count == 0, tostring(ammo.bottleneck))
  expect("S the Forge stage names the Advanced Forge (5.56 takes bottleneck casings)", gst.short == "needs an Advanced Forge in the base", gst.short)
  expect("S the gunpowder chain's charcoal kiln is its bottleneck", gp.bottleneck == "kiln" and gp.advice:find("charcoal pit", 1, true) ~= nil, gp.bottleneck)
  local w = M.wanted(nil)
  local byLabel = {}
  for _, e in ipairs(w) do byLabel[e.label] = e end
  expect("S wanted lists the stations to build, the bottlenecks first", wantedOk(w) and byLabel.Furnace and byLabel.Furnace.urgency == 1
    and byLabel.Furnace.examples == "build a furnace (a primitive one will do) in the base" and byLabel["Charcoal kiln"]
    and byLabel["Advanced Forge"] and byLabel["Advanced Forge"].urgency == 0.85, (function() local t = {}; for _, e in ipairs(w) do t[#t + 1] = e.label .. " " .. e.urgency end; return joined(t) end)())
end
local sp = scStation({FURN, PFORGE, KILN})
expect("S a primitive furnace casts heads, a primitive forge punches primer cups, a charcoal pit burns charcoal",
  sp["Cast Rifle Heads (S)"] == "ok" and sp["Punch Primer Cups (S)"] == "ok" and sp["Burn Charcoal"] == "ok")
expect("S a primitive forge forms no casings", sp["Form Casings (StraightS)"] == "needs a Forge in the base|forge"
  and sp["Form Casings (BottleneckS)"] == "needs an Advanced Forge in the base|aforge")
local sf = scStation({FORGE})
expect("S a Forge: straight casings and primer cups, not rifle casings", sf["Form Casings (StraightS)"] == "ok" and sf["Punch Primer Cups (S)"] == "ok"
  and sf["Form Casings (BottleneckS)"] == "needs an Advanced Forge in the base|aforge")
local sa = scStation({AFORGE})
expect("S an Advanced Forge does every forge job", sa["Form Casings (BottleneckS)"] == "ok" and sa["Form Casings (StraightS)"] == "ok"
  and sa["Punch Primer Cups (S)"] == "ok")
expect("S vanilla's furnaces and kilns are known by their tiles; the primitive forge's anvil tile is not a forge",
  M.STATION_SPRITE["crafted_01_16"].furnace and M.STATION_SPRITE["crafted_02_11"].furnace and M.STATION_SPRITE["crafted_01_81"].kiln
  and M.STATION_SPRITE["crafted_02_50"].kiln and M.STATION_SPRITE["crafted_01_54"].forge and M.STATION_SPRITE["crafted_01_21"] == nil)
local function scStnHour(src)
  local s = scStation({FURN}, src)
  for _, st in ipairs(STNS) do for i = #st.sq.objs, 1, -1 do if st.sq.objs[i] == st.obj then table.remove(st.sq.objs, i) end end end
  drain()
  local scans = M._scans
  local same = M.canMake(M.baseFor(s.z), "Cast Rifle Heads (S)", 100)
  local again = M.canMake(M.baseFor(s.z), "Cast Rifle Heads (S)", 100)
  local scans1 = M._scans
  at(4, 10)
  local mid = M.canMake(M.baseFor(s.z), "Cast Rifle Heads (S)", 100)   -- the hour's read runs: the last complete one serves
  local ticks = drain()
  local nextHour = M.canMake(M.baseFor(s.z), "Cast Rifle Heads (S)", 100)
  M.baseFor(s.z)
  return same == true and again == true and scans1 == scans and mid == true and ticks > 0 and nextHour == false
    and M._scans == scans + 1, s
end
local hourOk, sh = scStnHour()
expect("S the base area is read once a game hour (one read, however often it is asked): a furnace torn down counts until the next hour's read is in", hourOk)
M._pipe.PC.STATION_SQUARES = 1
freshBase(sh.z)
expect("S a base area over the scan limit is said once on the console",
  lastLine("the base area has more than 1 squares with something on them: stations and storage are looked for in the first 1") ~= nil)

-- =========================== N. the nitre sources: fertilizer, the manure crate, raking (read only) ===========================
local function scFert(bags, kept, src)
  boot(src)
  local KEEPBOX = storeBox("crate", 6082, 5228)
  M.setMark(KEEPBOX, "keep")
  for _, u in ipairs(bags) do put(BOX, "Base.Fertilizer", 1, {uses = u}) end
  for _, u in ipairs(kept or {}) do put(KEEPBOX, "Base.Fertilizer", 1, {uses = u}) end
  put(BOX, AMP .. "FilterPaper", 10)
  local b, z = npc("Cora Chem", {st = "chemistry", plan = {{name = "Nitre from Fertilizer", target = 60}}})
  at(4, 9)
  local made = workRun(z)
  local r = {made = made, uses = 0, kept = 0, nitre = cnt(AMP .. "Nitre"), m = M.pipeMember(b), n = 0}
  for _, x in ipairs(BOX.items) do if x.ft == "Base.Fertilizer" then r.uses = r.uses + x.uses end end
  for _, x in ipairs(KEEPBOX.items) do if x.ft == "Base.Fertilizer" then r.kept = r.kept + x.uses end end
  for _, nm in ipairs(made) do if nm == "Nitre from Fertilizer" then r.n = r.n + 1 end end
  return r
end
local function fertOk(r) return r.n == 1 and r.nitre == 2 and r.uses == 16 end
local f3 = scFert({8, 8, 8})
expect("N fertilizer: 3 bags (24 uses), 16 kept for the farm: one batch, 2 nitre", fertOk(f3), f3.n .. " " .. f3.nitre .. " " .. f3.uses)
expect("N then short, and says how much is kept", f3.m.short == "short of fertilizer (needs 8, base has 0 over the 16 kept)" and f3.made[2] == "Scrounge Gunpowder",
  tostring(f3.m.short))
local fp = scFert({5, 5, 8, 8, 3})
expect("N partial bags count by their uses (29: one batch of 8, 21 left)", fp.n == 1 and fp.uses == 21 and fp.nitre == 2, fp.n .. " " .. fp.uses)
local function guardOk(r) return r.n == 0 and r.kept == 16 and r.uses == 16 end
local fk = scFert({8, 8}, {8, 8})
expect("N fertilizer in a never-salvage box is not counted or taken", guardOk(fk), fk.n .. " " .. fk.kept)

local function scDungCrate(src)
  boot(src)
  local BED = amPlace("ammomaker_NitreBed", "ammoMakerNitreBeds", 6087, 5230)
  local COMP = cont("composter", 6110, 5250)   -- outside the base area, set as NPC Crew's manure crate
  put(COMP, "Base.Dung_Cow", 6); put(COMP, "Base.TomatoRotten", 3, {cat = "Food", cls = {Food = true}})
  local key = M.contKey(COMP)
  BanditsNPC.Storage = {Data = function() return {dungCrate = key} end, BinsFor = function() return {} end,
    ParseKey = function(k) return k end, ResolveBin = function(k) return k == key and COMP or nil end}
  local _, z = npc("Kim Keeper", {prog = "NPCLivestock"})
  npc("Cora Chem", {st = "chemistry", plan = {{name = "Scavenge Painkillers", target = 10}}})
  at(5, 8); hourly()
  return {bed = cntIn(BED, "Base.Dung_Cow"), left = cntIn(COMP, "Base.Dung_Cow"), rotten = M.haveOf(freshBase(z), "Base.TomatoRotten"),
    food = cntIn(COMP, "Base.TomatoRotten")}
end
local function crateOk(r) return r.bed == 6 and r.left == 0 end
local dc = scDungCrate()
expect("N a composter set as the manure crate, outside the base area: the animal keeper moves its 6 cow dung to the nitre bed", crateOk(dc), dc.bed)
local function dungOnlyOk(r) return r.rotten == 0 and r.food == 3 end
expect("N only the composter's dung is read (the rotten food stays and is not counted)", dungOnlyOk(dc), dc.rotten)

local function livestock(o)
  local calls = 0
  BanditsNPC.Livestock = {
    Rule = function(sk, lead, field)
      if field ~= "manure" then return nil end
      if lead == "def" then return o.def == true end
      if o.zone ~= nil then return o.zone end
      return o.def == true
    end,
    ZonesOfSite = function() return o.zone ~= nil and {{lead = "z1"}} or {} end,
    SetRule = function() calls = calls + 1; return true end}
  return function() return calls end
end
local function scManure(o, src)
  boot(src)
  amPlace("ammomaker_NitreBed", "ammoMakerNitreBeds", 6087, 5230)
  local setCalls = livestock(o)
  if o.crate then
    local C = cont("crate", 6100, 5250)
    local key = M.contKey(C)
    BanditsNPC.Storage = {Data = function() return {dungCrate = key} end, BinsFor = function() return {} end,
      ParseKey = function(k) return k end, ResolveBin = function(k) return k == key and C or nil end}
  end
  put(BOX, AMP .. "Nitre", 4)
  local _, zc = npc("Cora Chem", {st = "chemistry", plan = {{name = "Scavenge Gunpowder", target = 5}}})
  npc("Rex Reload", {st = "reloading", plan = {{name = "5.56x45mm (Marz)", target = 1000}}})
  npc("Kim Keeper", {prog = "NPCLivestock"})
  at(4, 9)
  workRun(zc)
  hourly()
  local r = {sets = setCalls()}
  for _, c in ipairs(M.chainStatus(nil)) do
    if c.key == "gunpowder" then r.neck, r.advice = c.bottleneck, c.advice end
    if c.key == "nitre" then for _, st in ipairs(c.stages) do if st.key == "dung" then r.short = st.short end end end
  end
  r.wanted = M.wanted(nil)
  for _, e in ipairs(r.wanted) do if e.label == "Manure crate" or e.label == "Manure raking" then r.want = e end end
  return r
end
local mn0 = scManure({})
local CRATE = "place a manure crate (a composter works) and set it in the beacon's Animals tab"
local function manureOk(r) return r.short == CRATE and r.want and r.want.label == "Manure crate" end
expect("N no manure crate: the dung stage says to place one", manureOk(mn0), tostring(mn0.short))
expect("N ... the nitre advice says it too, and wanted lists it while nitre is the bottleneck", mn0.neck == "nitre"
  and mn0.advice == "Nitre is the limit: the nitre beds need animal dung -- " .. CRATE .. "." and mn0.want.examples == CRATE
  and mn0.want.urgency == 0.95 and wantedOk(mn0.wanted), tostring(mn0.advice))
local mn1 = scManure({crate = true})
expect("N a crate but raking off (NPC Crew's default): \"turn on manure raking in NPC Crew's Animals tab\"",
  mn1.short == "turn on manure raking in NPC Crew's Animals tab" and mn1.want and mn1.want.label == "Manure raking", tostring(mn1.short))
local mn2 = scManure({crate = true, def = true})
expect("N crate set and raking on: nothing to say", mn2.short == nil and mn2.want == nil, tostring(mn2.short))
local mn3 = scManure({crate = true, def = true, zone = false})
expect("N raking on as the base default but off in the base's animal zone: off", mn3.short == "turn on manure raking in NPC Crew's Animals tab", tostring(mn3.short))
expect("N 75 only reads NPC Crew's livestock settings (79 sets them)", mn0.sets == 0 and mn1.sets == 0 and mn2.sets == 0 and mn3.sets == 0)
-- the chemist checks the can line once (09:00) and is out of points for the day; the nitre chain at 09:00 and 22:00
local function scNoBed(src)
  boot(src)
  put(BOX, AMP .. "Nitre", 4)
  local _, zc = npc("Cora Chem", {st = "chemistry", plan = {{name = "Scavenge Gunpowder", target = 5}}})
  npc("Rex Reload", {st = "reloading", plan = {{name = "5.56x45mm (Marz)", target = 1000}}})
  at(4, 9); workRun(zc)
  local function nitre() for _, c in ipairs(M.chainStatus(nil)) do if c.key == "nitre" then return c end end end
  local gp = nitre()
  at(4, 22)
  return gp, nitre()
end
local function lateOk(gpLate) return gpLate.bottleneck == "nitre" end
do
  local gp, gpLate = scNoBed()
  local dung = nil
  for _, st in ipairs(gp.stages) do if st.key == "dung" then dung = st end end
  expect("N no nitre bed: the advice says to build one and keep animals; no animal keeper module: no manure words",
    gp.advice and gp.advice:find("Nitre is the limit: build a nitre bed and keep animals", 1, true) == 1 and dung.short == nil, tostring(gp.advice))
  expect("N a short said at 09:00 still names the bottleneck at 22:00 (a maker checks a line when she can afford it, often once a day)",
    lateOk(gpLate), tostring(gpLate.bottleneck))
end

-- =========================== K. the 14-day balance run ===========================
-- five crew: sorter, farmer, chemist, smith, reloader. A new crew: skill 1, wellbeing 1 (fed, rested, no bed of their own,
-- affinity 0), tier-1 benches: 6.6 points a day each. A skilled crew (o.skilled): own beds, affinity 50, tier-2 benches
-- and five trade books read (skill 1 + 5): 13.8 points a day. The farm brings 50 seeds a day; o.dung cow dung a day
-- reaches base storage (the manure crate), o.fert fertilizer bags a day (the farm's two bags stay). Workers act every
-- 4 hours from 8:00, the keepers every 2 hours. The base has a furnace, an Advanced Forge and a charcoal pit.
local function sim(o)
  boot(nil, {primers = o.primers})
  M.CFG.SKILL_MAX = 1
  for i = 1, (o.feeders or 0) do amPlace("ammomaker_BirdFeeder", "ammoMakerBirdFeeder", 6081 + 2 * i, 5230) end
  for i = 1, (o.beds or 0) do amPlace("ammomaker_NitreBed", "ammoMakerNitreBeds", 6081 + 2 * i, 5232) end
  if o.primers then
    local EL = amPlace("ammomaker_ElectrolysisSetup", "ammoMakerElectrolysisSetups", 6089, 5234)
    EL.sq.power = true
    put(BOX, AMP .. "Salt", 12); put(BOX, "Base.TinCanEmpty", 4)
  end
  put(BOX, AMP .. "RecBrass", 100); put(BOX, "Base.ScrapMetal", 30); put(BOX, "Base.Log", 40)
  put(BOX, AMP .. "FilterPaper", 30); put(BOX, "Base.RippedSheets", 30); put(BOX2, "Base.CarrotSeed", 60)
  if o.fert then put(BOX2, "Base.Fertilizer", 2) end
  local function role(name, st, plan, prog)
    return npc(name, {st = st, plan = plan, prog = prog, bed = o.skilled and "home" or "none", aff = o.skilled and 50 or 0,
      tier = o.skilled and 2 or 1})
  end
  role("Sue Sorter", nil, nil, "NPCHaul"); role("Fay Farmer", nil, nil, "NPCFarm")
  local _, zc = role("Cora Chem", "chemistry", {{name = "Scavenge Gunpowder", target = 2}})
  local _, zs = role("Sam Smith", "smithing", {{name = "Cast Rifle Heads (S)", target = 50}, {name = "Form Casings (BottleneckS)", target = 50},
    {name = "Burn Charcoal", target = 20}})
  local rplan = {{name = "5.56x45mm (Marz)", target = 100000}}
  if o.primers then rplan[2] = {name = "Make Primers (S)", target = 100} end
  local _, zr = role("Rex Reload", "reloading", rplan)
  local workers = {zc, zs, zr}
  if o.skilled then
    at(1, 0)
    for _, z in ipairs(workers) do M.member(z.brain, z).study = {[z.brain.st] = {n = 5}} end
  end
  local out = {days = {}, nit = {}, trick = {}, pts = 0}
  local cs, wanted
  for day = 1, o.days or 14 do
    local r0, d0, b0, t0 = stock["SWMG.556x45_Bullet"] or 0, AMOUT.drop, AMOUT.bed, 0
    for h = 0, 23 do
      at(day, h)
      if h == 6 then
        put(BOX2, "Base.CarrotSeed", 10 * (o.feeders or 0) + 5)   -- a little more than the feeders take (keeps the scan small)
        if o.dung then put(BOX2, "Base.Dung_Cow", o.dung) end
        if o.fert then put(BOX2, "Base.Fertilizer", o.fert) end
      end
      amHour(h)
      if h % 2 == 0 then hourly() end   -- the keepers every 2 hours (a feeder holds 3 hours of seed)
      if h % 4 == 0 and h >= 8 then
        for _, z in ipairs(workers) do
          for _, nm in ipairs(workRun(z, 60)) do if nm == "Scrounge Gunpowder" then t0 = t0 + 1 end end
        end
      end
      if day == (o.days or 14) and h == 22 then cs, wanted = M.chainStatus(nil), M.wanted(nil) end
    end
    out.days[day] = (stock["SWMG.556x45_Bullet"] or 0) - r0
    -- nitre the day's droppings, beds and fertilizer give (a bag of fertilizer: 2)
    out.nit[day] = (AMOUT.drop - d0) * 20 / 100 + (AMOUT.bed - b0) + (o.fert or 0) * 2
    out.trick[day] = t0 * 300 / 50   -- rounds of 5.56 the trickle's grains load
  end
  out.pts = M.pipeMember(zr.brain).pts
  local function avg(t, a, b) local s = 0; for d = a, b do s = s + t[d] end return s / (b - a + 1) end
  out.all, out.late = avg(out.days, 1, #out.days), avg(out.days, 8, #out.days)
  out.nitreLate, out.trickLate = avg(out.nit, 8, #out.days), avg(out.trick, 8, #out.days)
  out.supports = out.nitreLate * 7000 / 38 / 50   -- rounds of 5.56 a day that much nitre makes gunpowder for
  out.cs, out.wanted = cs, wanted
  for _, c in ipairs(cs or {}) do if c.key == "gunpowder" then out.neck, out.advice = c.bottleneck, c.advice end end
  return out
end
local function line(nm, r) return string.format("%s: %.1f rounds of 5.56 a day (days 8-14: %.1f); nitre %.1f a day (gunpowder for %.1f rounds), trickle %.1f rounds; reloader %.1f points; gunpowder bottleneck %s",
  nm, r.all, r.late, r.nitreLate, r.supports, r.trickLate, r.pts, tostring(r.neck)) end
local trick = sim({})
realprint("BALANCE " .. line("nothing built (the trickle only)", trick))
expect("K nothing built: the trickle alone loads a few rounds a day (3-10)", trick.late >= 3 and trick.late <= 10, trick.late)
local base = sim({feeders = 2})
realprint("BALANCE " .. line("starter: 2 bird feeders", base))
realprint("BALANCE days: " .. joined(base.days))
realprint("BALANCE wanted: " .. (function() local t = {}; for _, w in ipairs(base.wanted or {}) do t[#t + 1] = w.label .. " " .. w.urgency end; return joined(t) end)())
expect("K starter: 2 feeders give about 4 nitre a day, gunpowder for 12-18 rounds a day", base.supports >= 12 and base.supports <= 18, base.supports)
expect("K starter: 10-25 rounds a day (days 8-14), slow on purpose", base.late >= 10 and base.late <= 25, base.late)
expect("K nitre is the bottleneck, and the advice says to build a nitre bed and keep animals", base.neck == "nitre"
  and base.advice and base.advice:find("Nitre is the limit: build a nitre bed and keep animals", 1, true) == 1, tostring(base.neck))
local cok, cwhy = chainsOk(base.cs)
expect("K chainStatus: contract shape", cok, cwhy)
expect("K chainStatus: 8 chains while Primers is off", labels(base.cs) == "Nitre,Gunpowder,Ammunition,Salvage,Paper,Building materials,Metal,Medicine", labels(base.cs))
expect("K chainStatus: Metal has Small sheet metal (the smith), Nitre counts the 2 feeders", (function()
  local okM, okF = false, false
  for _, c in ipairs(base.cs) do for _, s in ipairs(c.stages) do
    if c.key == "metal" and s.key == "smallsheet" and s.label == "Small sheet metal" and s.workers[1] == "Sam" then okM = true end
    if c.key == "nitre" and s.key == "feeders" and s.stations.count == 2 and s.stations.label == "Bird feeder" then okF = true end
  end end
  return okM and okF end)())
expect("K wanted: at most 8, most urgent first, with labels, examples, feeds", wantedOk(base.wanted) and #base.wanted > 0)
expect("K wanted: animal dung is most wanted while nitre is short", base.wanted[1] and base.wanted[1].label == "Animal dung", base.wanted[1] and base.wanted[1].label)
local farm = sim({feeders = 2, beds = 4, dung = 12, fert = 1, skilled = true})
realprint("BALANCE " .. line("well run: 4 nitre beds fed 12 cow dung a day, 2 feeders, a bag of fertilizer a day, a skilled crew", farm))
realprint("BALANCE days: " .. joined(farm.days))
expect("K well run: about 15 nitre a day (12-18) once the beds turn (day 8 on)", farm.nitreLate >= 12 and farm.nitreLate <= 18, farm.nitreLate)
expect("K well run: about one gunpowder batch's worth of rounds a day (45-70 of 5.56, days 8-14)", farm.late >= 45 and farm.late <= 70, farm.late)
local farmNew = sim({feeders = 2, beds = 4, dung = 12, fert = 1})
realprint("BALANCE " .. line("the same with a new crew", farmNew))
expect("K a new crew on the same farm: the reloader's points are the limit (20-35 a day)", farmNew.late >= 20 and farmNew.late <= 35, farmNew.late)
local prim = sim({feeders = 2, beds = 4, dung = 12, fert = 1, skilled = true, primers = true})
realprint("BALANCE " .. line("well run, Primers on", prim))
expect("K Primers on: the primer chain runs and rounds keep coming (days 8-14 at least 30 a day)", prim.late >= 30, prim.late)
expect("K Primers on: 9 chains", labels(prim.cs) == "Nitre,Gunpowder,Ammunition,Primers,Salvage,Paper,Building materials,Metal,Medicine", labels(prim.cs))
local pok, pwhy = chainsOk(prim.cs)
expect("K Primers on: contract shape, at most 12 stages a chain", pok, pwhy)
-- the Crew economy window's own reader (76_CrewEconomy, the 4th argument) keeps every chain, stage and bottleneck
do
  local f = type(SRC3) == "string" and SRC3 ~= "" and load(SRC3, "76_CrewEconomy") or nil
  local okL = f and pcall(f)
  local E = EmpireCrewEconomy
  local good, why = okL and type(E) == "table" and type(E.cleanChains) == "function", "76 not loaded (4th argument)"
  for _, cs in ipairs(good and {base.cs, prim.cs} or {}) do
    local clean = E.cleanChains(cs)
    if good and #clean ~= #cs then good, why = false, #clean .. " of " .. #cs .. " chains" end
    for i, c in ipairs(cs) do
      local cc = clean[i]
      if good and not (cc and #cc.stages == #c.stages) then good, why = false, c.key .. ": " .. (cc and #cc.stages or 0) .. " of " .. #c.stages .. " stages" end
      if good and c.bottleneck and not (cc.bottleneck and cc.bottleneck.key == c.bottleneck) then good, why = false, c.key .. ": bottleneck lost" end
    end
  end
  expect("K the Crew economy window (76) keeps every chain, stage and bottleneck of 75's", good, why)
end

-- the mechanic over 14 days: 0 or 30 junk a day (pots and pop cans: plain junk), rare finds a week
local function simMech(junk, seed)
  boot()
  M.CFG.SKILL_MAX = 1
  M._rand = lcg(seed)
  local _, z = npc("Max Mech", {st = "mechanical", plan = {{name = "Salvage Scrap Metal", target = 100000}}, bed = "none", aff = 0})
  for day = 1, 14 do
    at(day, 7)
    if junk > 0 then put(BOX2, "Base.Pot", junk / 2, {cat = "Cooking", mv = 40}); put(BOX2, "Base.PopEmpty", junk / 2, {cat = "Junk", mv = 10}) end
    at(day, 8); hourly()    -- breaking junk down (her bonus)
    at(day, 9); workRun(z, 60)        -- her runs
    at(day, 20); hourly()   -- the rare-find roll
  end
  local carp = 0
  for ft, k in pairs(CNT) do if ft:find("%d$") and ft ~= "Base.ScrapMetal" then carp = carp + k end end
  M._rand = nil
  return {scrap = cnt("Base.ScrapMetal") / 14, parts = carp / 14, finds = #M.pipeData().finds,
    broken = (junk * 14 - cnt("Base.Pot") - cnt("Base.PopEmpty")) / 14}
end
local mech0, mech30 = simMech(0, 7), simMech(30, 7)
realprint(string.format("BALANCE mechanic, no junk: %.1f scrap a day, %.1f car parts a day, %d rare finds in 2 weeks", mech0.scrap, mech0.parts, mech0.finds))
realprint(string.format("BALANCE mechanic, 30 junk a day: %.1f scrap a day, %.1f car parts a day, %.1f junk broken down a day, %d rare finds in 2 weeks",
  mech30.scrap, mech30.parts, mech30.broken, mech30.finds))
expect("K junk raises the mechanic's scrap (a bonus on top of her runs)", mech30.scrap > mech0.scrap + 3, mech30.scrap)
expect("K her runs are the same with or without junk (car parts)", near(mech30.parts, mech0.parts, 0.01))
local finds = 0
for s = 1, 20 do finds = finds + simMech(0, s * 7919).finds end
realprint(string.format("BALANCE rare finds at skill 1: %.2f a week (20 runs of 2 weeks; 0.42 expected)", finds / 40))
expect("K rare finds at skill 1: about 0.4 a week", finds / 40 > 0.15 and finds / 40 < 0.8, finds / 40)

-- =========================== T. the batch gate, the chain lines, filing, one read an hour (review of 1 Dec) ===========================
local function removeN(c, ft, k) for i = #c.items, 1, -1 do if k > 0 and c.items[i].ft == ft then c:Remove(c.items[i]); k = k - 1 end end end
-- two chemists pick on the same 40 nitre (the hour's count says yes to both): the first takes 38 at TakeInputs, the
-- second must not get 7000 grains from the 2 left
local function scTwoChem(src)
  boot(src)
  put(BOX, AMP .. "Nitre", 40); put(BOX, AMP .. "CharcoalPowder", 16); put(BOX, AMP .. "Sulfur", 10)
  local b1, z1 = npc("Cora Chem", {st = "chemistry", plan = {{name = "Scavenge Gunpowder", target = 5}}})
  local b2, z2 = npc("Cleo Chem", {st = "chemistry", plan = {{name = "Scavenge Gunpowder", target = 5}}})
  at(3, 9)
  settle(z1); settle(z2); local r1, r2 = P().PickNext(z1, b1), P().PickNext(z2, b2)
  local res = {pick1 = r1 and r1.name, pick2 = r2 and r2.name}
  if not (r1 and r2) then return res end
  P().AutoStart(z1, b1, r1); P().AutoStart(z2, b2, r2)
  res.took1 = P().TakeInputs(z1, b1); P().Update(z1)
  res.took2, res.wait2 = P().TakeInputs(z2, b2)
  P().Update(z2)
  res.cans, res.nitre, res.powder, res.sulfur = cnt("Base.GunPowder"), cnt(AMP .. "Nitre"), cnt(AMP .. "CharcoalPowder"), cnt(AMP .. "Sulfur")
  res.m2 = M.pipeMember(b2)
  return res
end
local function gateOk(r)
  return r.pick2 == "Scavenge Gunpowder" and r.took1 == true and r.took2 == false and r.cans == 1 and r.nitre == 2
    and r.powder == 8 and r.sulfur == 5 and near(r.m2.bal, PTS) and (r.m2.made or {})["Scavenge Gunpowder"] == nil
end
local tc = scTwoChem()
expect("T two chemists on 40 nitre: one can; the second takes nothing, makes nothing and keeps her points", gateOk(tc),
  tostring(tc.pick2) .. " " .. tostring(tc.took2) .. " cans " .. tostring(tc.cans) .. " nitre " .. tostring(tc.nitre))
expect("T the second's line is marked short (for her window and her next pick), and said once on the console",
  tc.m2 and tc.m2.short == "short of nitre (needs 38, base has 2)" and tc.m2.shortLine == "Scavenge Gunpowder"
  and tc.m2.shortAll[tc.m2.shortKey] ~= nil and tc.wait2 == nil
  and lastLine("Cleo: Scavenge Gunpowder did not start, short of nitre (needs 38, base has 2) (taken since the hour's count)") ~= nil,
  tc.m2 and tc.m2.short)
do  -- King takes nitre out within the hour, after she picked: the auto job is dropped, a hand-placed one waits
  boot()
  put(BOX, AMP .. "Nitre", 40); put(BOX, AMP .. "CharcoalPowder", 8); put(BOX, AMP .. "Sulfur", 5)
  local b, z = npc("Cora Chem", {st = "chemistry", plan = {{name = "Scavenge Gunpowder", target = 5}}})
  at(3, 9)
  settle(z); local r = P().PickNext(z, b)
  P().AutoStart(z, b, r)
  removeN(BOX, AMP .. "Nitre", 10)
  local took = P().TakeInputs(z, b)
  local m = M.pipeMember(b)
  expect("T King took 10 nitre after she picked: nothing taken, nothing made, no points charged", r and r.name == "Scavenge Gunpowder"
    and took == false and cnt(AMP .. "Nitre") == 30 and cnt(AMP .. "CharcoalPowder") == 8 and near(m.bal, PTS)
    and m.short == "short of nitre (needs 38, base has 30)", tostring(took) .. " " .. tostring(m.short))
  b.prodJob = nil
  put(BOX, AMP .. "Nitre", 8)
  at(3, 10); readIn(z)
  local ok = P().Start(z, "chemistry", byName(Prod.Recipes.chemistry, "Scavenge Gunpowder"), 1)
  removeN(BOX, AMP .. "Nitre", 1)
  took = P().TakeInputs(z, b)
  expect("T a batch King started by hand, then a nitre taken: it waits, nothing taken", ok == true and took == false
    and b.prodJob ~= nil and cnt(AMP .. "Nitre") == 37 and cnt("Base.GunPowder") == 0, tostring(ok) .. " " .. tostring(took))
end
do  -- a job picked while pipelines were off (made from nothing), then pipelines switched on before its inputs
  boot()
  put(BOX, AMP .. "Nitre", 10); put(BOX, AMP .. "CharcoalPowder", 8); put(BOX, AMP .. "Sulfur", 5)
  local b, z = npc("Cora Chem", {st = "chemistry", plan = {{name = "Scavenge Gunpowder", target = 5}}})
  at(3, 9)
  M.setPipelines(false)
  settle(z); local r = P().PickNext(z, b)
  if r then P().AutoStart(z, b, r) end
  M.setPipelines(true)
  local took = P().TakeInputs(z, b)
  P().Update(z)
  expect("T a job frozen while pipelines were off, switched on: it needs its inputs now (10 nitre: nothing made)",
    r and r.name == "Scavenge Gunpowder" and took == false and cnt("Base.GunPowder") == 0 and cnt(AMP .. "Nitre") == 10, tostring(took))
end

-- the powder chain hands-off: a chemist whose standing order makes nitre (it fills to 60 and stops) and a reloader at
-- the base. Nobody seeds Scavenge Gunpowder: the chain lines offer it.
local function scChain(src)
  boot(src)
  put(BOX, AMP .. "Nitre", 38); put(BOX, AMP .. "CharcoalPowder", 8); put(BOX, AMP .. "Sulfur", 5)
  local b, z = npc("Cora Chem", {st = "chemistry", plan = {{name = "Make Nitre", target = 60}}})
  npc("Rex Reload", {st = "reloading", plan = {{name = "5.56x45mm (Marz)", target = 1000}}})
  at(3, 9)
  local auto = {}
  for _, e in ipairs(M.autoLines((settle(z) or M.baseFor(z)), "chemistry", b.prodPlan)) do auto[#auto + 1] = e.name end
  local made = workRun(z)
  return {auto = joined(auto), made = made, cans = cnt("Base.GunPowder")}
end
local function chainOk(r)
  for _, nm in ipairs(r.made) do if nm == "Scavenge Gunpowder" then return r.cans == 1 end end
  return false
end
local ch = scChain()
expect("T hands-off powder chain: every link from nitre to the can is offered (nitre, charcoal powder, sulfur, gunpowder)",
  ch.auto:find("Grind Charcoal", 1, true) and ch.auto:find("Extract Sulfur", 1, true) and ch.auto:find("Scavenge Gunpowder", 1, true)
  and ch.auto:find("Nitre from Fertilizer", 1, true), ch.auto)
expect("T hands-off: the chemist turns 38 nitre into a can of gunpowder with no line seeded by hand", chainOk(ch), joined(ch.made))
do
  boot()
  put(BOX, AMP .. "Nitre", 38); put(BOX, AMP .. "CharcoalPowder", 8); put(BOX, AMP .. "Sulfur", 5)
  local b, z = npc("Cora Chem", {st = "chemistry", plan = {{name = "Make Nitre", target = 60}}})
  at(3, 9)
  local auto = M.autoLines((settle(z) or M.baseFor(z)), "chemistry", b.prodPlan)
  local any = false
  for _, e in ipairs(auto) do if e.name == "Scavenge Gunpowder" then any = true end end
  expect("T no reloader in the crew: no powder chain lines offered", not any)
end

-- filing what the crew makes: never into a fridge listed first, never past a box's capacity; the sorter's home when it
-- has one; rare finds marked
do
  boot()
  local FRIDGE = storeBox("fridge", 6071, 5221)
  BOX.cap = 0.05
  local b, z = npc("Max Mech", {st = "mechanical", plan = {{name = "Salvage Scrap Metal", target = 100}}})
  at(3, 9)
  local bc = (settle(z) or M.baseFor(z))
  local got = M.fileNew(bc, "Base.ScrapMetal", 2)
  expect("T new things skip a fridge listed first and a full box: 2 scrap into the shelves, counted at once", got == 2
    and #FRIDGE.items == 0 and cntIn(BOX, "Base.ScrapMetal") == 0 and cntIn(BOX2, "Base.ScrapMetal") == 2
    and M.haveOf(bc, "Base.ScrapMetal") == 2, got)
  got = M.fileNew(bc, "Base.HamRadio1", 1, true)
  local radio = BOX2.items[#BOX2.items]
  expect("T a rare find is marked and never broken down", got == 1 and radio.ft == "Base.HamRadio1" and radio.md.empireRare == true
    and M.classify(radio, "Base.HamRadio1", {}) == nil)
  BOX2.cap = 0.05
  got = M.fileNew(bc, "Base.ScrapMetal", 1)
  expect("T no room anywhere: nothing added, said once", got == 0 and #FRIDGE.items == 0
    and lastLine("base storage has no room for ScrapMetal: the crew left it behind (make room, or tag a box for it in the sorter)") ~= nil)
  local asked = nil
  boot(nil, {homeFor = function(it, conts) asked = #conts; return conts[2] end})
  local FR2 = storeBox("freezer", 6071, 5221)
  local _, z2 = npc("Max Mech", {st = "mechanical", plan = {{name = "Salvage Scrap Metal", target = 100}}})
  at(3, 9)
  got = M.fileNew((settle(z2) or M.baseFor(z2)), "Base.ScrapMetal", 1)
  expect("T with the sorter: its home for the item (asked without the freezer)", got == 1 and asked == 2 and cntIn(BOX2, "Base.ScrapMetal") == 1
    and #FR2.items == 0, tostring(asked))
  boot(nil, {homeFor = function() return nil end})
  local _, z3 = npc("Max Mech", {st = "mechanical", plan = {{name = "Salvage Scrap Metal", target = 100}}})
  at(3, 9)
  got = M.fileNew((settle(z3) or M.baseFor(z3)), "Base.ScrapMetal", 1)
  expect("T the sorter finds no room: nothing added", got == 0 and cnt("Base.ScrapMetal") == 0)
end

-- one read of the base a game hour, whatever asks; slow reads said on the console; never the sorter's King-following list
do
  boot()
  local listed = 0
  EmpireSortAll.storage.list = function() listed = listed + 1; return {} end
  put(BOX, "Base.SheetMetal", 3)
  local b, z = npc("Sam Smith", {st = "smithing", plan = {{name = "Cut Small Sheets", target = 20}}})
  at(3, 9)
  local s0 = M._scans or 0
  MS_STEP = 25
  local none = M.baseFor(z); M.baseFor(z)   -- the base's first read: a slice per tick too (2 Dec 2026), nil until in
  drain()
  local first = lastLine("[EmpireCrewWork] base read took ")
  MS_STEP = 0
  local made = workRun(z, 3)
  P().Start(z, "smithing", byName(Prod.Recipes.smithing, "Cut Small Sheets"), 1)
  local s1 = M._scans
  b.prodJob = nil
  at(3, 10)
  MS_STEP = 25
  M.baseFor(z); M.baseFor(z)
  drain()
  expect("T one read of the base a game hour: picks, batch starts, hand starts and filing within it read it once",
    s1 == s0 + 1 and M._scans == s0 + 2 and #made == 3, tostring(s0) .. " " .. tostring(s1) .. " " .. tostring(M._scans))
  local sliced = lastLine("[EmpireCrewWork] base read took ")
  expect("T the base's first read runs a slice per tick too: nothing is served until it is in (King's log, 2 Dec 2026)",
    none == nil and first ~= nil and first:find(" ticks, worst tick ", 1, true) ~= nil, tostring(first))
  MS_STEP = 25
  M.scanBase(M.baseFor(z).site, nil)
  local oneGo = lastLine("[EmpireCrewWork] base read took ")
  MS_STEP = 0
  expect("T a slow read is said on the console: in one go (M.scanBase) by its time, a slice per tick by its worst tick",
    oneGo ~= nil and oneGo:find(" ms in one go (", 1, true) ~= nil and sliced ~= nil and sliced ~= first
    and sliced:find(" ticks, worst tick ", 1, true) ~= nil, tostring(oneGo) .. " | " .. tostring(sliced))
  MS_STEP = 1
  local said = #lines
  at(3, 11); M.baseFor(z); local spread = drain()
  MS_STEP = 0
  local quiet = true
  for i = said + 1, #lines do if lines[i]:find("base read took", 1, true) then quiet = false end end
  expect("T a read spread thin is not (every tick under SLOW_MS, however long it all took)", quiet and spread > 1, spread)
  expect("T the sorter's list (it follows King and clears its cache) is never read", listed == 0, listed)
end

-- =========================== R. the base read: once a game hour, a slice per tick ===========================
-- King's log, 1 Dec 2026: "scan took" 220-360 ms in one frame, twice most game hours (a pick read the base, then the
-- hourly pass read it again in the same frame). Now one read an hour, whoever asks first, a few ms a tick; readers keep
-- the last complete read until the new one is in.
-- (in a function of its own: the main chunk is near Lua's 200-locals limit)
local R = (function()
local OID, oidN = {}, 0
local function oid(x) if x == nil then return "-" end if not OID[x] then oidN = oidN + 1; OID[x] = oidN end return OID[x] end
local function firstDiff(a, b)
  local la, lb = {}, {}
  for l in (a .. "\n"):gmatch("(.-)\n") do la[#la + 1] = l end
  for l in (b .. "\n"):gmatch("(.-)\n") do lb[#lb + 1] = l end
  for i = 1, math.max(#la, #lb) do if la[i] ~= lb[i] then return "line " .. i .. ": " .. tostring(la[i]) .. " | " .. tostring(lb[i]) end end
  return "same"
end
-- a base of 42 boxes holding 30 things each (1260, 4 or 5 a box of each of 7 types, gunpowder cans by the use)
local RFT = {"Base.ScrapMetal", "Base.Nails", "Base.Plank", "Base.Battery", "Base.GunPowder", "Base.Thread", "Base.SheetMetal"}
local function bigStore(src)
  boot(src)
  local boxes = {BOX, BOX2}
  for i = 1, 40 do
    boxes[#boxes + 1] = storeBox(i % 3 == 0 and "shelves" or "crate", 6070 + (i - 1) % 20, 5236 + math.floor((i - 1) / 20))
  end
  for _, c in ipairs(boxes) do for j = 1, 30 do put(c, RFT[j % #RFT + 1]) end end
  local b, z = npc("Sam Smith", {st = "smithing", plan = {{name = "Cut Small Sheets", target = 100000}}})
  at(3, 9)
  local bc = settle(z) or M.baseFor(z)   -- the base's first read (a slice per tick)
  return {b = b, z = z, bc = bc, key = bc.key, site = bc.site, boxes = boxes}
end
-- the boxes in the walk's order (x, then y, as the read before slicing walked them)
local function walkOrder(boxes)
  local s = {}
  for i, c in ipairs(boxes) do s[i] = c end
  table.sort(s, function(a, b) if a.sq.x ~= b.sq.x then return a.sq.x < b.sq.x end return a.sq.y < b.sq.y end)
  return s
end
-- an index as text: its boxes in order, then each type's units, items and references (item@box) in order (anyOrder:
-- the references of a type sorted, for an index the crew added to: those go at the end of their type's list)
local function snap(bc, anyOrder)
  local t = {}
  for _, s in ipairs(bc.list) do t[#t + 1] = "c" .. oid(s.c) end
  local fts = {}
  for ft, e in pairs(bc.byType) do if e.items > 0 then fts[#fts + 1] = ft end end
  table.sort(fts)
  for _, ft in ipairs(fts) do
    local e, r = bc.byType[ft], {}
    for _, x in ipairs(e.refs) do r[#r + 1] = oid(x.it) .. "@" .. oid(x.s.c) end
    if anyOrder then table.sort(r) end
    t[#t + 1] = ft .. " " .. e.n .. "/" .. e.items .. " " .. table.concat(r, ",")
  end
  return table.concat(t, "\n")
end
-- what the boxes hold, as text in the same form (the oracle: built from the boxes, not from the read)
local function oracle(boxes, anyOrder)
  local t, by, fts = {}, {}, {}
  for _, c in ipairs(walkOrder(boxes)) do
    t[#t + 1] = "c" .. oid(c)
    for _, it in ipairs(c.items) do
      local e = by[it.ft]
      if not e then e = {n = 0, refs = {}}; by[it.ft] = e; fts[#fts + 1] = it.ft end
      e.n = e.n + (it.ft == "Base.GunPowder" and it.uses or 1)
      e.refs[#e.refs + 1] = oid(it) .. "@" .. oid(c)
    end
  end
  table.sort(fts)
  for _, ft in ipairs(fts) do
    if anyOrder then table.sort(by[ft].refs) end
    t[#t + 1] = ft .. " " .. by[ft].n .. "/" .. #by[ft].refs .. " " .. table.concat(by[ft].refs, ",")
  end
  return table.concat(t, "\n")
end
-- the rest of an index: junk, insects, stations, items read, Ammo Maker places
local function full(bc)
  local t = {snap(bc)}
  for _, j in ipairs(bc.junk) do t[#t + 1] = "j" .. oid(j.it) .. " " .. j.ft end
  for _, j in ipairs(bc.insects) do t[#t + 1] = "i" .. oid(j.it) end
  local st = {}
  for k, v in pairs(bc.st or {}) do st[#st + 1] = tostring(k) .. "=" .. tostring(v) end
  table.sort(st)
  t[#t + 1] = "st " .. table.concat(st, ",") .. " reads " .. bc.reads .. " feeders " .. #bc.feeders .. " beds " .. #bc.beds
  return table.concat(t, "\n")
end

-- one read a game hour: a pick starts it, the hourly pass waits for the same one
local function scOneRead(src)
  local w = bigStore(src)
  local s0, idle = M._scans, onTicks()
  at(3, 10)
  local pick = P().PickNext(w.z, w.b)
  local served = M._bc[w.key] == w.bc and reading() and onTicks() == idle + 1
  fire("EveryHours")
  local scansMid = M._scans
  local ticks = drain()
  P().PickNext(w.z, w.b); M.baseFor(w.z)
  return {ok = pick ~= nil and served and scansMid == s0 + 1 and M._scans == s0 + 1 and ticks > 1
    and M._bc[w.key] ~= w.bc and onTicks() == idle, s0 = s0, mid = scansMid, scans = M._scans, ticks = ticks}
end
local o1 = scOneRead()
expect("R one read a game hour: a pick, then the hourly pass in the same hour read the base once (King's log: twice in a frame)",
  o1.ok, o1.s0 .. " " .. o1.mid .. " " .. o1.scans .. " ticks " .. o1.ticks)

-- the read spread over ticks: a frozen clock (the work cap stops each slice) and a moving one (1 ms a look at it)
local function scSlices(src, step)
  local w = bigStore(src)
  MS_STEP = step
  at(3, 10)
  M.baseFor(w.z)
  local r = M._reads[w.key]
  local most, prev, ticks = 0, 0, 0
  while reading() and ticks < 100000 do
    fire("OnTick"); ticks = ticks + 1
    if r.bc.reads - prev > most then most = r.bc.reads - prev end
    prev = r.bc.reads
  end
  MS_STEP = 0
  return {ticks = ticks, most = most, worst = r and r.worst or -1, reads = r and r.bc.reads or -1, swapped = M._bc[w.key] == (r and r.bc)}
end
local fz = scSlices(nil, 0)
expect("R a frozen clock: the read is spread over ticks by its work cap, no tick reading more than 200 of the 1260 items",
  fz.ticks >= 8 and fz.most <= 200 and fz.reads == 1260 and fz.swapped, fz.ticks .. " ticks, most " .. fz.most .. ", read " .. fz.reads)
local mv = scSlices(nil, 1)
expect("R a moving clock: slices of about SLICE_MS (4 ms), no tick over 7 ms", mv.ticks >= 8 and mv.worst <= M._pipe.PC.SLICE_MS + 3
  and mv.reads == 1260 and mv.swapped, mv.ticks .. " ticks, worst " .. mv.worst .. " ms")

-- mid-read every reader has the last complete read: picks, batch checks, haveOf, the window's chain and wanted lists
local function scMid(src)
  local w = bigStore(src)
  put(BOX, "Base.SheetMetal", 6)   -- in storage after the hour's read: the next read counts them
  local old = M.haveOf(w.bc, "sheetmetal")
  at(3, 10)
  M.baseFor(w.z)
  for _ = 1, 3 do fire("OnTick") end
  local r = M._reads[w.key]
  local m = {old = old}
  m.still = reading() and r ~= nil and r.bc.reads > 0 and r.bc.reads < 1260
  m.served = M.baseFor(w.z) == w.bc and M._bc[w.key] == w.bc
  m.have = M.haveOf(M.baseFor(w.z), "sheetmetal")
  m.can = M.canMake(M.baseFor(w.z), "Cut Small Sheets", 1)
  m.pick = P().PickNext(w.z, w.b)
  m.views = pcall(M.chainStatus, nil) and pcall(M.wanted, nil)
  drain()
  m.after = M.haveOf(M.baseFor(w.z), "sheetmetal")
  m.ok = m.still and m.served and m.have == old and m.can == true and m.pick ~= nil and m.views
  return m
end
local mr = scMid()
expect("R mid-read: every reader gets the last complete read (picks, batch checks, the window's chain and wanted lists)",
  mr.ok, tostring(mr.still) .. " " .. tostring(mr.served) .. " " .. tostring(mr.have) .. "/" .. tostring(mr.old) .. " " .. tostring(mr.can))
expect("R once the read is in: the new count (6 sheet metal put in after the last read)", mr.after == mr.old + 6, tostring(mr.after))

-- the same index as a read in one go: every box and item in the walk's order, the same junk, stations and cap
local function scSame(src)
  local w = bigStore(src)
  local one, oneFull = snap(w.bc), full(w.bc)
  at(3, 10); M.baseFor(w.z)
  local ticks = drain()
  local sl = M._bc[w.key]
  return {want = oracle(w.boxes), one = one, sliced = snap(sl), oneFull = oneFull, slFull = full(sl), ticks = ticks}
end
local sm = scSame()
expect("R the read lists every box and item in the walk's order (x, then y): in one go and a slice per tick",
  sm.one == sm.want and sm.sliced == sm.want and sm.ticks > 1, firstDiff(sm.want, sm.sliced) .. " / " .. firstDiff(sm.want, sm.one))
expect("R a slice per tick: the same index as in one go (junk, insects, stations, items read)", sm.slFull == sm.oneFull,
  firstDiff(sm.oneFull, sm.slFull))
do  -- references kept for the first REFS_EACH of a type (3 here), the rest counted without one: the same either way
  local w = bigStore()
  M._pipe.PC.REFS_EACH = 3
  at(3, 10); local one = full(M.scanBase(w.site, nil))
  at(3, 11); M.baseFor(w.z); drain()
  local sl = M._bc[w.key]
  M._pipe.PC.REFS_EACH = 500
  local e = sl.byType["Base.Nails"]
  expect("R every item counted, references for the first REFS_EACH of a type: a sliced read the same as one in one go",
    sl.reads == 1260 and full(sl) == one and #e.refs == 3 and e.items == 210 and e.cutI == 207 and e.n == 210
    and sl.refs == 21, firstDiff(one, full(sl)) .. " reads " .. sl.reads .. " refs " .. sl.refs)
end
-- past the old 6000 cap (King's base, 2 Dec 2026: 6000-23000 items): every box, every item counted
local function scPast(src)
  boot(src)
  local boxes = {BOX, BOX2}
  for i = 1, 68 do boxes[#boxes + 1] = storeBox("crate", 6070 + (i - 1) % 20, 5236 + math.floor((i - 1) / 20)) end
  for _, c in ipairs(boxes) do put(c, "Base.Nails", 100) end
  put(boxes[#boxes], "Base.ScrapMetal", 3); put(boxes[#boxes], "Base.SheetMetal", 2)   -- in the box read last
  local _, z = npc("Sam Smith", {st = "smithing", plan = {{name = "Cut Small Sheets", target = 100}}})
  at(3, 9)
  local bc = settle(z) or M.baseFor(z)
  local e = bc.byType["Base.Nails"]
  local r = {info = tostring(bc.reads) .. " " .. #bc.list .. " " .. tostring(e.n)}
  r.all = bc.reads == 7005 and #bc.list == 70 and e.n == 7000 and e.items == 7000 and M.haveOf(bc, "scrap") == 3
    and M.haveOf(bc, "sheetmetal") == 2
  r.refs = #e.refs == 500 and e.cutN == 6500 and bc.refs == 505 and lastLine("base storage holds more than") == nil
  local made = workRun(z, 1)
  r.made, r.madeInfo = #made == 1 and cnt("Base.SheetMetal") == 1, joined(made)
  local c1, gone = e.refs[1].s.c, {e.refs[1].it, e.refs[2].it, e.refs[3].it}
  for _, it in ipairs(gone) do c1:Remove(it) end   -- King takes 3 nails from the box read first (referenced ones)
  M.taken(bc, "Base.Nails")
  r.relive = e.n == 6997 and e.items == 6997 and #e.refs == 497
  return r
end
local ps = scPast()
expect("R past 6000 items: all 7005 counted (7000 nails in 70 boxes), the last box's scrap and sheet metal too", ps.all, ps.info)
expect("R past 6000 items: references for the first 500 nails, the rest counted without one; the console quiet", ps.refs)
expect("R past 6000 items: the smith cuts the sheet metal from the box read last", ps.made, ps.madeInfo)
expect("R past 6000 items: a type checked again keeps what it counted without references (3 taken: 6997)", ps.relive)

-- nothing lost: what the crew files or takes while the read runs is in the new read once
local function scLost(src)
  local w = bigStore(src)
  local order = walkOrder(w.boxes)
  local first, last = order[1], order[#order]
  for _, c in ipairs(w.boxes) do   -- sheet metal only in the first box the read walks
    if c ~= first then for k = #c.items, 1, -1 do if c.items[k].ft == "Base.SheetMetal" then c:Remove(c.items[k]) end end end
  end
  at(3, 10)
  M.baseFor(w.z)
  local r = M._reads[w.key]
  local t = 0
  while reading() and not (r.phase == "conts" and r.ci > 6) and t < 1000 do fire("OnTick"); t = t + 1 end
  local mid = reading() and r.phase == "conts" and r.ci <= #r.w.conts - 2 and r.w.conts[1] == first
  EmpireSortAll.storage.homeFor = function() return first end
  local a = M.fileNew(w.bc, "Base.Nails", 2)    -- into a box the read has passed
  EmpireSortAll.storage.homeFor = function() return last end
  local b = M.fileNew(w.bc, "Base.Plank", 3)    -- into one it has still to read
  local used = M.pipeTake(w.z, "Cut Small Sheets", 1) or {}   -- a sheet metal from the box it has passed
  drain()
  return {mid = mid, filed = a + b, took = used["Base.SheetMetal"], want = oracle(w.boxes, true), got = snap(M._bc[w.key], true)}
end
local lo = scLost()
expect("R nothing lost: things filed into boxes the read has passed and has still to read, and a sheet metal taken, each count once",
  lo.mid and lo.filed == 5 and lo.took == 1 and lo.got == lo.want, tostring(lo.mid) .. " filed " .. lo.filed .. " took "
  .. tostring(lo.took) .. " " .. firstDiff(lo.want, lo.got))

do  -- the day's report waits for the pass, which waits for the hour's read
  local w = bigStore()
  at(3, 20)
  fire("EveryHours")
  local today = M.today()
  local before = md.EmpireCrewWork.reported
  local mid = reading()
  drain()
  expect("R at the report hour the day's report comes after the pass on the hour's read", mid and before ~= today
    and md.EmpireCrewWork.reported == today and M._bc[w.key] ~= w.bc, tostring(before) .. " " .. tostring(md.EmpireCrewWork.reported))
end
do  -- a read that stops on an error: the last complete read stays for the hour
  local w = bigStore()
  local idle = onTicks()
  at(3, 10)
  fire("EveryHours")
  M._pipe.PC.REFS_EACH = {}   -- a broken value: the next slice throws
  drain()
  M._pipe.PC.REFS_EACH = 500
  local s1 = M._scans
  M.baseFor(w.z)
  expect("R a read that stops on an error: the last complete read stays for the rest of the hour, said once, the handler off",
    M._bc[w.key] == w.bc and not reading() and M._scans == s1 and onTicks() == idle
    and lastLine("the base read stopped (") ~= nil and lastLine("hourly pass error") == nil, lastLine("the base read stopped"))
end
do  -- the pipelines switched off mid-read: no read left running
  local w = bigStore()
  local idle = onTicks()
  at(3, 10); M.baseFor(w.z); fire("OnTick")
  local mid = reading()
  M.setPipelines(false)
  expect("R pipelines off mid-read: the read is dropped and the handler is off", mid and not reading() and onTicks() == idle)
  M.setPipelines(true)
end

-- =========================== B. a count that is not a number (King's log, 1 Dec 2026) ===========================
-- "crew pipelines hourly pass error: __mul not defined for operands in haveOf", ~40 times: the hourly pass (breakDown ->
-- mayBreak -> haveOf) and, in pairs, the window (chainStatus and wanted: the Economy tab and Best jobs).
local function scBad(src, bad, badPer)
  boot(src)
  put(BOX, "Base.ScrapMetal", 5); put(BOX, "Base.SheetMetal", 2)
  local _, z = npc("Max Mech", {st = "mechanical", plan = {{name = "Salvage Scrap Metal", target = 100}}})
  at(3, 9)
  local bc = (settle(z) or M.baseFor(z))
  if bad ~= nil then bc.byType["Base.ScrapMetal"].n = bad end
  if badPer ~= nil then M.GOODS.scrap[1].per = badPer end
  local r = {}
  r.okHave, r.have = pcall(M.haveOf, bc, "scrap")
  r.okChain = pcall(M.chainStatus, nil)
  r.okWanted = pcall(M.wanted, nil)
  fire("EveryHours")   -- the same hour: the pass runs on this read
  drain()
  r.passErr = lastLine("hourly pass error")
  r.ok = r.okHave and r.okChain and r.okWanted and r.passErr == nil
  return r
end
local bt = scBad(nil, {})
expect("B a count that is not a number (a table): haveOf, the window's lists and the hourly pass go on, the count taken from its items",
  bt.ok and bt.have == 5 and lastLine("the base index held a count that is not a number for Base.ScrapMetal (table, n = table") ~= nil,
  tostring(bt.have) .. " " .. tostring(bt.passErr))
local bw = scBad(nil, "five")
expect("B a word for a count: the same", bw.ok and bw.have == 5, tostring(bw.have))
local bn = scBad(nil, 0 / 0)
expect("B NaN for a count: the same", bn.ok and bn.have == 5, tostring(bn.have))
local bp = scBad(nil, nil, "x")
expect("B a good's per that is not a number: counted as 1, said once", bp.ok and bp.have == 5
  and lastLine("the good scrap has a per that is not a number (string x): counted as 1") ~= nil, tostring(bp.have))
-- (2 Dec 2026) 84_CrewHunger's food card asked 76's foodKcal, which walked every food box of the base index every 5
-- seconds while the window was open and once a game hour for Best jobs. Now 75's read sums each food type's calories
-- by 76's rule (kcalIfEaten) as it reads (every piece, past the references kept), and foodKcal adds those up.
local function scFood(src, src76)
  boot(src)
  local f76 = type(SRC3) == "string" and SRC3 ~= "" and load(src76 or SRC3, "76_CrewEconomy") or nil
  local r = {loaded = f76 ~= nil and pcall(f76) and type(EmpireCrewEconomy) == "table"}
  if not r.loaded then return r end
  local E = EmpireCrewEconomy
  local savedIdx = EmpireBaseCache
  local walked = 0
  local fallback = {
    getFirstTypeRecurse = function() return item("Base.CannedBeans", {cls = {Food = true}, cat = "Food"}) end,
    getItems = function() walked = walked + 1; return jlist({}) end,
  }
  EmpireBaseCache = {peek = function() return {byType = { ["Base.CannedBeans"] = {containers = {fallback}} }} end}
  r.waitNoWalk = E.foodKcal(true) == nil and walked == 0
  EmpireBaseCache = nil   -- the base index's walk can't answer: only 75's read can
  local food = {cls = {Food = true}, cat = "Food"}
  local function piece(c, ft, kcal, k, rotten)
    for _ = 1, k do
      local it = item(ft, food)
      it.kcal, it.rot = kcal, rotten == true
      it.getCalories = function(self) return self.kcal end
      it.isRotten = function(self) return self.rot end
      c:AddItem(it)
    end
  end
  piece(BOX, "Base.CannedBeans", 560, 600)        -- past the 500 references kept for a type
  piece(BOX2, "Base.Stew", 2000, 2)
  piece(BOX2, "Base.Stew", 900, 1, true)          -- rotten: not eaten, not counted
  put(BOX2, "Base.Nails", 50)                     -- not food
  local _, z = npc("Sam Smith", {st = "smithing", plan = {{name = "Cut Small Sheets", target = 100}}})
  at(3, 9)
  local bc = settle(z) or M.baseFor(z)
  local beans, stew = bc.byType["Base.CannedBeans"], bc.byType["Base.Stew"]
  r.read = bc.kcal == true and beans.food == true and beans.kcal == 600 * 560 and #beans.refs == 500
    and stew.food == true and stew.kcal == 4000 and bc.byType["Base.Nails"].food == nil
  r.total = E.foodKcal(true)
  r.sum = r.total == 600 * 560 + 4000
  r.info = tostring(beans.kcal) .. " " .. tostring(stew.kcal) .. " " .. tostring(r.total)
  EmpireBaseCache = savedIdx
  return r
end

-- (2 Dec 2026) 84_CrewThirst's water card: the same read sums each type's clean drinking water in litres (e.water,
-- EmpireCrewThirst.itemLitres), every piece; 84's stock adds those up. No second pass over the boxes.
local function scWater(src, src84)
  boot(src)
  EmpireCrewThirst = nil
  local f84 = type(SRC4) == "string" and SRC4 ~= "" and load(src84 or SRC4, "84_CrewThirst") or nil
  local okL, errL = false, "not loaded"
  if f84 then okL, errL = pcall(f84) end
  local r = {loaded = okL and type(EmpireCrewThirst) == "table", info = tostring(errL)}
  if not r.loaded then return r end
  local function bottle(c, ft, litres, fluid, k)
    for _ = 1, k do
      put(c, ft, 1, {cat = "Water", fl = {a = litres, t = fluid},
        getFluidContainer = function(self)
          local fl = self.fl
          return {getAmount = function() return fl.a end,
                  getPrimaryFluid = function() return {getFluidTypeString = function() return fl.t end} end}
        end})
    end
  end
  bottle(BOX, "Base.WaterBottle", 0.8, "Water", 600)          -- past the 500 references kept for a type
  bottle(BOX2, "Base.WaterBottle", 0.5, "Water", 1)
  bottle(BOX2, "Base.PopBottle", 1.0, "CarbonatedWater", 1)
  bottle(BOX2, "Base.BleachBottle", 1.5, "Bleach", 2)         -- not water: not counted
  bottle(BOX2, "Base.WaterPot", 0, "Water", 1)                -- empty: nothing
  put(BOX2, "Base.Nails", 50)                                 -- holds no fluid
  local _, z = npc("Sam Smith", {st = "smithing", plan = {{name = "Cut Small Sheets", target = 100}}})
  at(3, 9)
  local bc = settle(z) or M.baseFor(z)
  local wb, pop = bc.byType["Base.WaterBottle"], bc.byType["Base.PopBottle"]
  r.read = bc.water == true and wb and near(wb.water, 600 * 0.8 + 0.5, 1e-6) and pop and near(pop.water, 1.0)
    and bc.byType["Base.BleachBottle"].water == nil and bc.byType["Base.WaterPot"].water == nil
    and bc.byType["Base.Nails"].water == nil
  local st = EmpireCrewThirst.stock(true)
  r.sum = st.read == true and near(st.bottlesL, 481.5, 1e-6) and near(st.litres, 481.5, 1e-6) and st.endless == false
  r.info = tostring(wb and wb.water) .. " " .. tostring(pop and pop.water) .. " " .. tostring(st.bottlesL)
  EmpireCrewThirst = nil
  return r
end

return {oneRead = scOneRead, slices = scSlices, mid = scMid, same = scSame, lost = scLost, bad = scBad, past = scPast,
  food = scFood, water = scWater}
end)()
local fdr = R.food()
expect("R food: 76 loads beside 75 (4th argument)", fdr.loaded)
expect("R food: before the first sliced crew-base read, 76 waits instead of walking every box synchronously", fdr.waitNoWalk)
expect("R food: the read sums each food type's calories by 76's rule, every piece (600 cans past 500 references), the rotten stew left out",
  fdr.read, fdr.info)
expect("R food: 76's foodKcal adds up the reads' calories, no box walked (no base index at all)", fdr.sum, fdr.info)

-- stations on a big base with several floors: only squares with something on them spend the budget
local function scBigBase(src)
  boot(src)
  clearStations()
  ZONE.parts = {{x1 = 6000, y1 = 5100, x2 = 6149, y2 = 5249}}   -- 150 x 150 = 22500 squares a floor
  BanditsNPC.Zones.ZLevels = function() return {0, 1, 2, -1} end
  station(FURN, 6148, 5248)                                     -- the far corner of floor 0
  local _, z = npc("Sam Smith", {st = "smithing", plan = {{name = "Cast Rifle Heads (S)", target = 500}}})
  put(BOX, "Base.ScrapMetal", 20); put(BOX, "Base.CharcoalCrafted", 40)
  at(4, 9)
  local ok, why = M.canMake((settle(z) or M.baseFor(z)), "Cast Rifle Heads (S)", 100)
  return ok == true, why
end
local bigOk, bigWhy = scBigBase()
expect("T a 150 x 150 base on 4 floors: the furnace in its far corner is found (empty squares cost no budget)", bigOk, bigWhy)

-- the window's shorts clear once the part arrives (group keys: heads, casings...) or the station is powered
do
  local r = scReload()
  local before = M.shortsByGroup().casings
  put(BOX, AMP .. "CasingBottleneckS", 20)
  at(3, 10); readIn(r.z)
  expect("T a casings short clears once the casings are in base storage", before ~= nil and M.shortsByGroup().casings == nil, tostring(before))
  boot(nil, {primers = true})
  put(BOX, AMP .. "Salt", 6); put(BOX, AMP .. "Potash", 10)
  local _, z = npc("Cora Chem", {st = "chemistry", plan = {{name = "Make Potassium Chlorate", target = 4}}})
  at(4, 9)
  workRun(z, 1)
  local short = M.shortsByGroup().electro
  local EL = amPlace("ammomaker_ElectrolysisSetup", "ammoMakerElectrolysisSetups", 6089, 5230)
  EL.sq.power = true
  at(4, 10); readIn(z)
  expect("T an Electrolysis Setup short clears once one is built with power", short ~= nil and M.shortsByGroup().electro == nil, tostring(short))
end

-- seeds and herbs: a never-salvage box is never fed to the birds or the beds; 10 nettles and 10 comfrey stay for King
do
  boot()
  local F1 = amPlace("ammomaker_BirdFeeder", "ammoMakerBirdFeeder", 6083, 5230)
  local BED = amPlace("ammomaker_NitreBed", "ammoMakerNitreBeds", 6087, 5230)
  local KEEPBOX = storeBox("crate", 6082, 5228)
  M.setMark(KEEPBOX, "keep")
  put(KEEPBOX, "Base.CarrotSeed", 40)
  put(BOX, "Base.Nettles", 15); put(KEEPBOX, "Base.Nettles", 5); put(BOX, "Base.Comfrey", 8); put(KEEPBOX, "Base.Dung_Cow", 3)
  npc("Sue Sorter", {prog = "NPCHaul"})
  at(5, 8); hourly()
  expect("T seeds in a never-salvage box are not fed to the birds", #F1.items == 0 and cntIn(KEEPBOX, "Base.CarrotSeed") == 40, #F1.items)
  expect("T herbs: 10 nettles stay (5 of 15 to the bed), 8 comfrey stay; nothing from the never-salvage box",
    cntIn(BED, "Base.Nettles") == 5 and cntIn(BOX, "Base.Nettles") == 10 and cntIn(KEEPBOX, "Base.Nettles") == 5
    and cntIn(BOX, "Base.Comfrey") == 8 and cntIn(KEEPBOX, "Base.Dung_Cow") == 3, cntIn(BED, "Base.Nettles") .. " " .. cntIn(BOX, "Base.Nettles"))
end

-- Ammo Maker's Primers option: King's own choice, read once a game (as Ammo Maker reads it)
do
  boot(nil, {primers = true})
  local a = M.primersOn()
  SandboxVars.ammomakerOptions.Primers = false
  local b = M.primersOn()
  fire("OnInitGlobalModData")
  expect("T Primers read once a game: the option changed mid-game counts from the next load", a == true and b == true and M.primersOn() == false)
  boot()
  local _, z = npc("Rex Reload", {st = "reloading", plan = {{name = "5.56x45mm (Marz)", target = 1000}}})
  at(3, 9)
  local any = false
  for _, e in ipairs(M.autoLines((settle(z) or M.baseFor(z)), "reloading", z.brain.prodPlan)) do if e.name:find("Primer", 1, true) then any = true end end
  expect("T Primers off: no primer or primer cup lines offered", not any)
end

-- =========================== L. mutations (the checks catch a broken file) ===========================
local function mutate(from, to, src)
  src = src or SRC
  local i = src:find(from, 1, true)
  assert(i, "mutation anchor missing: " .. from)
  return src:sub(1, i - 1) .. to .. src:sub(i + #from)
end
local mut = scOff(mutate("return not (d and d.pipes == false)", "return true"))
expect("L mutation: switch ignored -> the OFF check fails", not offOk(mut))
local cm = scCut(mutate("used = M.pipeTake(zombie, job.name, count)", "used = nil"))
expect("L mutation: inputs not taken -> the sheet metal check fails", not (cm.sheet == 0 and cm.small == 8 and cm.fb == "Smith Scrap Salvage"))
cm = scCut(mutate("local fbName, fl, fr = fallbackOf(st)", "local fbName, fl, fr = nil, nil, nil"))
expect("L mutation: no fallback -> the fallback check fails", cm.fb ~= "Smith Scrap Salvage")
expect("L mutation: the chemist's fallback is painkillers again -> the trickle check fails",
  scTrickle(mutate('chemistry = { "Scrounge Gunpowder", "Scavenge Painkillers" }', 'chemistry = "Scavenge Painkillers"')) ~= "Scrounge Gunpowder")
expect("L mutation: stations ignored -> the furnace check fails",
  not stnOk(scStation({}, mutate('elseif need and need ~= "electro" and M.STATION[need] and ((bc.st or {})[need] or 0) < 1 then', "elseif false then"))))
expect("L mutation: the base area read every time -> the hourly check fails", not scStnHour(mutate("if not bc or bc.hour ~= hourNow() then whenRead(site, player0()) end", "whenRead(site, player0())")))
expect("L mutation: each pick forgets the shorts before it -> the smith's station-shorts check fails", (function()
  local r = scStation({}, mutate('local all, gone, any = type(m.shortAll) == "table" and m.shortAll or {}, {}, false', "local all, gone, any = {}, {}, false"))
  return not smithShortsOk(r, workRun(r.z)) end)())
local function forgeShort(src)
  scStation({}, src)
  for _, c in ipairs(M.chainStatus(nil)) do if c.key == "ammo" then for _, st in ipairs(c.stages) do if st.key == "forge" then return st.short end end end end
end
expect("L mutation: the Advanced Forge not asked for -> the forge-stage check fails",
  forgeShort(mutate('if want.aforge then kinds[#kinds + 1] = "aforge" end', "")) ~= "needs an Advanced Forge in the base")
expect("L mutation: the fertilizer reserve ignored (at the pick and at the batch's start) -> the fertilizer check fails",
  not fertOk(scFert({8, 8, 8}, nil, mutate("local live = liveHave(bc, key) - (g.keep or 0)", "local live = liveHave(bc, key)",
    mutate("local h = haveOf(bc, key) - (g.keep or 0)", "local h = haveOf(bc, key)")))))
expect("L mutation: fertilizer guard dropped -> the never-salvage check fails",
  not guardOk(scFert({8, 8}, {8, 8}, mutate("and not (src.keep and GUARD[ft])", ""))))
expect("L mutation: shorts kept 12 hours, not a day -> the 22:00 bottleneck check fails",
  not lateOk(select(2, scNoBed(mutate("(tonumber(x.hour) or tonumber(m.shortHour) or -99) >= now - 24 then", "(tonumber(x.hour) or tonumber(m.shortHour) or -99) >= now - 12 then")))))
expect("L mutation: a composter manure crate skipped -> the manure crate check fails",
  not crateOk(scDungCrate(mutate("local dungOnly = compost and key == data.dungCrate", "local dungOnly = false"))))
expect("L mutation: all of the composter read -> the dung-only check fails",
  not dungOnlyOk(scDungCrate(mutate('and not (src.dungOnly and not ft:find("^Base%.Dung_"))', ""))))
expect("L mutation: insects from a never-salvage box -> the insect check fails", (function()
  local _, KB = scInsects(14, mutate("if INSECT[ft] and not src.keep then", "if INSECT[ft] then"))
  return cntIn(KB, "Base.Cricket") < 30 end)())
expect("L mutation: the insect reserve ignored -> the 11-cricket check fails", (function()
  local F1 = scInsects(11, mutate("elseif #bc.insects > PC.INSECT_KEEP then", "elseif #bc.insects > 0 then"))
  return cntIn(F1, "Base.Cricket") ~= 1 end)())
expect("L mutation: feeding counted by item, not weight -> the cricket cap check fails", (function()
  local F1 = scInsects(14, mutate("rec.n = rec.n + math.max(1, floor(weightOf(r.it) / PC.SEED_KG + 0.5))", "rec.n = rec.n + 1"))
  return cntIn(F1, "Base.Cricket") ~= 2 end)())
expect("L mutation: the animal keeper not a keeper -> her feeder check fails",
  #scBirds({prog = "NPCLivestock"}, mutate("NPCLivestock = true }", "NPCLivestockX = true }")).items ~= 6)
expect("L mutation: no manure crate words -> the manure crate check fails",
  not manureOk(scManure({}, mutate('if not mn.crate then return "place a manure crate', 'if false then return "place a manure crate'))))
local jm = scJunk(mutate("if j.cls.keep and e and e.items <= j.cls.keep then return false end", ""))
expect("L mutation: keep counts ignored -> the keep-count check fails", not keepOk(jm), jm.pots)
jm = scJunk(mutate("if favourite(it) or HARD_CAT[cat] or NOT_JUNK[ft] then return true end", "if NOT_JUNK[ft] then return true end"))
expect("L mutation: never-list dropped -> the never-touched check fails", not neverOk(jm))
-- the review of 1 Dec 2026: each fix caught when undone
expect("L mutation: the live gate never says short -> the two-chemist check fails",
  not gateOk(scTwoChem(mutate("        if live + EPS < n then", "        if false then"))))
expect("L mutation: Scavenge Gunpowder not offered -> the hands-off chain check fails",
  not chainOk(scChain(mutate("for _, list in ipairs({ M.PIPE_LINES, M.CHAIN_EXTRA }) do", "for _, list in ipairs({ M.PIPE_LINES }) do"))))
expect("L mutation: metal junk by category again -> the kit check fails", (function()
  boot(mutate("if (bin or (kind and JUNK_CAT[cat])) and", 'if (bin or JUNK_CAT[cat] or cat == "CookingWeapon") and'))
  return #leaksOf() > 0 end)())
expect("L mutation: no kit check -> the kit check fails", (function()
  boot(mutate("    if not bin and kit(it, ft, cat) then return nil end\n", ""))
  return #leaksOf() > 0 end)())
expect("L mutation: protective clothing not kept -> the kit check fails", (function()
  boot(mutate('if cat ~= "Clothing" or fabric == "Base.LeatherStrips" or bite > 10 or scratch > 20 then return nil end', ""))
  return #leaksOf() > 0 end)())
expect("L mutation: empty squares spend the station budget -> the big-base check fails",
  not scBigBase(mutate("                    if no > 0 then\n                        r.left = r.left - 1", "                    r.left = r.left - 1\n                    if no > 0 then")))

expect("L mutation: the hourly pass reads the base again (in one go) -> the one-read check fails",
  not R.oneRead(mutate("\n        local bc = BC[k]\n        if bc and bc.hour == hourNow() and not READS[k] then",
    "\n        local bc = BC[k]\n        bc = M.scanBase(g.site, player or player0()); if bc then")).ok)
local wtr = R.water()
expect("R water: 84_CrewThirst loads beside 75 (5th argument)", wtr.loaded, wtr.info)
expect("R water: the read sums each type's clean water in litres, every piece (600 bottles past 500 references); bleach, an empty pot and nails count nothing",
  wtr.read, wtr.info)
expect("R water: 84's stock adds up the reads' litres", wtr.sum, wtr.info)
expect("L mutation: the read sums no water -> the water read check fails",
  not R.water(mutate("                if l and l > 0 then e.water = (num(e.water) or 0) + l end\n", "")).read)
expect("L mutation: water counted whatever the fluid -> the bleach check fails",
  not R.water(nil, mutate('if t ~= "Water" and t ~= "CarbonatedWater" then return end', "", SRC4)).read)
expect("L mutation: 84's stock leaves the reads' bottles out -> the stock check fails",
  not R.water(nil, mutate("st.bottlesL = st.bottlesL + (tonumber(e.water) or 0)", "st.bottlesL = st.bottlesL", SRC4)).sum)
expect("L mutation: the 6000-item cap back -> the past-6000 count check fails",
  not R.past(mutate("    local function readItem(src, it)\n", "    local function readItem(src, it)\n        if bc.reads >= 6000 then return end\n")).all)
expect("L mutation: references for every item (no REFS_EACH) -> the references check fails",
  not R.past(mutate("if #e.refs < PC.REFS_EACH and bc.refs < PC.MAX_REFS then", "if true then")).refs)
expect("L mutation: a type checked again forgets what it counted without references -> the 6997 check fails",
  not R.past(mutate("e.n, e.items = sum + (num(e.cutN) or 0), #refs + (num(e.cutI) or 0)", "e.n, e.items = sum, #refs")).relive)
expect("L mutation: the read sums no calories -> the food read check fails",
  not R.food(mutate("e.food, e.kcal = true, (num(e.kcal) or 0) + k", "e.food = true")).read)
expect("L mutation: calories only for the items with a reference -> the 600-can check fails",
  not R.food(mutate("            if kcalOf then\n", "            if kcalOf and #e.refs < PC.REFS_EACH then\n")).read)
expect("L mutation: 76's foodKcal walks the base index again (not the reads) -> the foodKcal check fails",
  not R.food(nil, mutate('    if fromReads ~= nil then KCAL.at, KCAL.v = now, fromReads; return fromReads end\n'
    .. '    if type(EmpireCrewWork) == "table" and isFn(EmpireCrewWork, "storeList") then return KCAL.v end\n', "", SRC3)).sum)
expect("L mutation: no work cap -> the frozen-clock check fails", (function()
  local r = R.slices(mutate("    if r.work >= PC.SLICE_WORK then\n        r.out = true\n    elseif", "    if false then\n        r.out = true\n    elseif"), 0)
  return not (r.ticks >= 8 and r.most <= 200) end)())
expect("L mutation: the clock budget ignored -> the moving-clock check fails", (function()
  local r = R.slices(mutate("if msNow() - r.tick0 >= PC.SLICE_MS then", "if msNow() - r.tick0 >= PC.SLICE_MS * 1000 then"), 1)
  return not (r.worst <= M._pipe.PC.SLICE_MS + 3) end)())
expect("L mutation: the new read swapped in at its start -> the mid-read check fails",
  not R.mid(mutate("    READS[key] = r\n    readQ[#readQ + 1] = key", "    READS[key] = r; BC[key] = r.bc\n    readQ[#readQ + 1] = key")).ok)
expect("L mutation: the walk by rows (y, then x) -> the walk-order check fails", (function()
  local r = R.same(mutate("local x, y = x1 + floor(r.si / h), y1 + r.si % h",
    "local wd = floor(x2 - x1) + 1; local x, y = x1 + r.si % wd, y1 + floor(r.si / wd)"))
  return not (r.one == r.want and r.sliced == r.want) end)())
expect("L mutation: no replay at the swap -> the nothing-lost check fails", (function()
  local r = R.lost(mutate("if not r.sync and replay then replay(r) end", "if false then replay(r) end"))
  return r.got ~= r.want end)())
expect("L mutation: a filed item counted again at the swap -> the nothing-lost check fails", (function()
  local r = R.lost(mutate("if not have[it] and stillIn(s.c, it) then", "if stillIn(s.c, it) then"))
  return r.got ~= r.want end)())
expect("L mutation: haveOf as it was (e.n * a.per) -> the bad-count check fails",
  not R.bad(mutate('if type(a) == "table" then n = n + unitsOf(bc, a.ft) * perOf(key, a) end',
    "local e = bc.byType[a.ft]; if e then n = n + e.n * a.per end"), {}).ok)
expect("L mutation: a good's per used as it is -> the bad-per check fails",
  not R.bad(mutate("local function perOf(key, a)\n", "local function perOf(key, a)\n    do return a.per end\n"), nil, "x").ok)
expect("no brain lookup for a crew member away from the map (King's 1 Dec log)", NIL_BRAIN_CALLS == 0)

-- (2 Dec 2026) King's log: sleeping or running fast stuttered on every game hour. While he sleeps or the game runs
-- fast the pipelines pass rests: it runs every PC.SLEEP_EVERY (3) game hours; the first hour of a day and the report
-- hour (today's report not out) always run; awake at normal speed, every hour.
local function restProbe(src)
  local ok, r = pcall(function()
    local Mw = boot(src)
    local savedGT, savedAsleep, savedHN = getGameTime, PLAYER.isAsleep, Mw._pipe.hourNow
    local H, mult, asleep = 100, 1, false
    getGameTime = function() local g = savedGT(); g.getTrueMultiplier = function() return mult end; return g end
    PLAYER.isAsleep = function() return asleep end
    Mw._pipe.hourNow = function() return H end
    local r = {}
    r.awake = Mw.sleepy(nil) == false
    asleep = true; r.asleep = Mw.sleepy(nil) == true; asleep = false
    mult = 3; r.fast = Mw.sleepy(nil) == true
    local d = {pipeAt = 100, pipeDay = 4}
    H = 101; r.rest1 = Mw.restHour(d, 4, 10) == true
    H = 102; r.rest2 = Mw.restHour(d, 4, 11) == true
    H = 103; r.run3 = Mw.restHour(d, 4, 12) == false
    H = 101; r.newDay = Mw.restHour(d, 5, 0) == false
    r.report = Mw.restHour(d, 4, 20) == false
    d.reported = 4; r.reportOut = Mw.restHour(d, 4, 20) == true
    mult = 1; r.awakeRuns = Mw.restHour(d, 4, 10) == false
    getGameTime, PLAYER.isAsleep, Mw._pipe.hourNow = savedGT, savedAsleep, savedHN
    r.ok = r.awake and r.asleep and r.fast and r.rest1 and r.rest2 and r.run3 and r.newDay and r.report and r.reportOut
      and r.awakeRuns
    return r
  end)
  if not ok then return {ok = false, err = tostring(r)} end
  return r
end
local rp = restProbe()
expect("S asleep or fast: the pipelines pass rests 2 game hours and runs the 3rd; a new day and the report hour always run; awake, every hour",
  rp.ok, rp.err)
expect("S mutation: never rests -> the rest check fails",
  not restProbe(mutate("    return M._pipe.hourNow() - last < M._pipe.PC.SLEEP_EVERY\n", "    return false\n")).ok)
expect("S mutation: a new day not run at once -> the rest check fails",
  not restProbe(mutate("if not last or d.pipeDay ~= today then return false end", "if not last then return false end")).ok)
expect("S mutation: the report hour rests -> the rest check fails",
  not restProbe(mutate("    if hour and hour + EPS >= CFG.REPORT_HOUR and d.reported ~= today then return false end\n    return M._pipe", "    return M._pipe")).ok)
expect("S mutation: running fast not counted -> the rest check fails",
  not restProbe(mutate("> 1.01 end)", "> 99 end)")).ok)
realprint(n .. " checks, " .. fails .. " failed")
