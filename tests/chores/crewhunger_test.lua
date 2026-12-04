-- Mock test for 84_CrewHunger.lua (2 Dec 2026): the crew eat two meals a day, about 2,200 kcal, a meal by its calories.
-- King: "Realistic, 2 a day". With 76_CrewEconomy.lua loaded before it (the game's order): the books in calories, the
-- food line, the Hands off food card.
-- NPC Crew is a stand-in with the installed mod's signatures (3.14.93.1): Needs.Update reads Needs.Rate.hunger at call
-- time and multiplies NeedsRateMult (OptStore) and Affinity.NeedsFactor (shared/BanditsNPCNeeds.lua:419-481, holding
-- every need at 0 at NeedsRateMult 0); Needs.Reduce floors at 0; Routine.EatFromInventory takes FoodInInventory's piece
-- out and calls Storage.TellServerRemoved (shared/BanditsNPCRoutine.lua:2298); Routine.EatFromContainer gathers every
-- container's food (getAllEvalRecurse), keeps what FoodRules.MayEat allows, takes the first by FoodRules.EatsBefore
-- (ties in container order) and returns true, or false when there is nothing (:2422); MarkDeadFood / IsDeadFood (two
-- minutes) and FoodHere; Base.FoodAt -> fOk, fBlk, fAny. routine() below plays NPC Crew's hunger branch of NPCRoutine
-- (shared/BanditsNPCPrograms.lua:4559 and :5046-5130): a pass while hunger is above 5, -100 for a meal, the old free 40
-- for a crate that gave nothing, "refused" ends it with no credit.
-- Food items are vanilla-like: getCalories, getHungChange (negative fills), multiplyFoodValues(f) scales both.
-- Run: NODE_PATH=$HOME/node_modules node tests/chores/runner.js EmpireQoL/42/media/lua/client/84_CrewHunger.lua \
--          tests/chores/crewhunger_test.lua EmpireQoL/42/media/lua/client/76_CrewEconomy.lua
local lines = {}
local realprint = print
function print(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end; lines[#lines + 1] = table.concat(t, " ") end
local function lastLine(pat) for i = #lines, 1, -1 do if lines[i]:find(pat, 1, true) then return lines[i] end end return nil end
local function countLines(pat) local k = 0; for _, l in ipairs(lines) do if l:find(pat, 1, true) then k = k + 1 end end return k end
local n, fails = 0, 0
local function expect(name, c, detail)
  n = n + 1
  if c then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name .. (detail ~= nil and (" -- " .. tostring(detail)) or "")) end
end
local function near(a, b, eps) return type(a) == "number" and math.abs(a - b) < (eps or 1e-6) end
local mp = false
function isClient() return mp end
local NOW = 100000
function getTimestampMs() return NOW end
function instanceof(o, cls) return type(o) == "table" and o.class == cls end
local PLAYER = {getPlayerNum = function() return 0 end, getX = function() return 0 end, getY = function() return 0 end}
function getSpecificPlayer() return PLAYER end
local DAY = 10
local NAMES = {["Base.CannedBeans"] = "Beans", ["Base.Stew"] = "Stew", ["Base.Crisps"] = "Crisps", ["Base.Gum"] = "Gum",
  ["Base.Soup"] = "Soup", ["Base.Venison"] = "Venison"}
function getScriptManager() return {FindItem = function(_, ft)
  if not NAMES[ft] then return nil end
  return {getDisplayName = function() return NAMES[ft] end, getOpeningRecipe = function() return OPENREC[ft] end} end} end
-- sealed food (2 Dec 2026): NPC Crew's FoodRules lock a sealed can or jar by default ("sealed"); MARKS = King's own list
-- (true locked, false allowed); OPENREC = the script's OpeningRecipe; jars are FoodRules.SEALED_EXTRA -> Base.EmptyJar
SEALED_T, MARKS, OPENREC = {}, {}, {}
NAMES["Base.TinnedBeans"], NAMES["Base.CannedSardines"], NAMES["Base.CannedCarrots"] = "Tinned Beans", "Sardines", "Jar of Carrots"

-- ---- Java-ish lists ----
ArrayList = {new = function()
  local l = {t = {}}
  function l.add(self, x) self.t[#self.t + 1] = x end
  function l.size(self) return #self.t end
  function l.get(self, i) return self.t[i + 1] end
  return l
end}
local function jlist(t) local l = ArrayList.new(); for _, x in ipairs(t) do l:add(x) end; return l end

-- ---- food items, containers, squares ----
local MULTS
local FI = {}; FI.__index = FI
function FI:getFullType() return self.ft end
function FI:getName() return self.name end
function FI:getCalories() return self.kcal end
function FI:getHungChange() return self.hc end
function FI:getHungerChange() return self.hc end
function FI:multiplyFoodValues(f)   -- vanilla Food: hunger, calories, carbohydrates, proteins, lipids scaled
  MULTS[#MULTS + 1] = f
  if self.stuck then return end     -- an engine where the call does nothing
  self.hc, self.kcal = self.hc * f, self.kcal * f
end
function FI:getContainer() return self.cont end
function FI:isRotten() return self.rotten == true end
function FI:isCooked() return self.cooked ~= false end
function FI:IsFood() return true end
local function food(ft, kcal, hc, o)
  local it = setmetatable({class = "Food", ft = ft, name = NAMES[ft] or ft, kcal = kcal, hc = hc}, FI)
  for k, v in pairs(o or {}) do it[k] = v end
  return it
end
local CO = {}; CO.__index = CO
function CO:AddItem(it) self.items[#self.items + 1] = it; it.cont = self; return it end
function CO:Remove(it) for i, x in ipairs(self.items) do if x == it then table.remove(self.items, i); it.cont = nil; return end end end
function CO:getItems() return jlist(self.items) end
function CO:getAllEvalRecurse(fn, list) for _, x in ipairs(self.items) do if fn(x) then list:add(x) end end return list end
function CO:getFirstTypeRecurse(ft) for _, x in ipairs(self.items) do if x.ft == ft then return x end end return nil end
function CO:getFirstTagRecurse(t) for _, x in ipairs(self.items) do if x.tags and x.tags[t] then return x end end return nil end
local function box(items) local c = setmetatable({items = {}}, CO); for _, it in ipairs(items or {}) do c:AddItem(it) end; return c end
local SQUARES = {}
local function square(x, y, c)
  local sq = {x = x, y = y, objs = {{cont = c}}}
  function sq.getX(s) return s.x end
  function sq.getY(s) return s.y end
  function sq.getZ() return 0 end
  function sq.getObjects(s) return jlist(s.objs) end
  SQUARES[x .. "," .. y .. ",0"] = sq
  return sq, {x = x, y = y, z = 0}
end
local function kcalIn(c, ft) local k = 0; for _, x in ipairs(c.items) do if x.ft == ft then k = k + x.kcal end end return k end
local function countIn(c, ft) local k = 0; for _, x in ipairs(c.items) do if x.ft == ft then k = k + 1 end end return k end

-- ---- save data, events ----
local md, handlers
ModData = {getOrCreate = function(k) md[k] = md[k] or {}; return md[k] end, get = function(k) return md[k] end,
  exists = function(k) return md[k] ~= nil end}
Events = setmetatable({}, {__index = function(t, k)
  local ev = {Add = function(f) handlers[k] = handlers[k] or {}; handlers[k][#handlers[k] + 1] = f end}
  rawset(t, k, ev); return ev end})
local function fire(ev) for _, f in ipairs(handlers[ev] or {}) do f() end end

-- ---- the crew ----
BanditBrain = {Get = function(z) return z and z.brain end}
local CREW
local function npc(name, o)
  local b = {npcUid = "uid-" .. name, fullname = name, recruited = true, master = "King", needs = {hunger = 0, thirst = 0}}
  for k, v in pairs(o or {}) do b[k] = v end
  local z = {brain = b, inv = box()}
  function z.getInventory(self) return self.inv end
  function z.getX() return 10 end
  function z.getY() return 11 end
  function z.getZ() return 0 end
  CREW[#CREW + 1] = {b = b, z = z}
  return b, z
end

-- ---- NPC Crew stand-in ----
local MULT = 1
local REMOVED, CONSUMED, RECORDS, REDUCED, DEAD
local function foodAt(sq)   -- Base.FoodAt: food she may eat, food she may not (marked, spoiled), anything else
  local ok, blk = false, false
  for _, o in ipairs(sq.objs) do
    for _, it in ipairs(o.cont and o.cont.items or {}) do
      local y, why = BanditsNPC.FoodRules.MayEat(it)
      if y then ok = true elseif why == "marked" or why == "spoiled" or why == "sealed" then blk = true end
    end
  end
  return ok, blk, false
end
local function newNPC()
  local B = {}
  B.OptStore = function() return {NeedsRateMult = MULT} end
  B.Needs = {Rate = {hunger = 1.2, thirst = 2.0}, Critical = 70}
  function B.Needs.GetCritical() return 70 end
  function B.Needs.Get(b) return b.needs end
  function B.Needs.Update(z, dtH)   -- companions only (brain.master); the rate read at call time
    local b = BanditBrain.Get(z)
    if not (b and b.master) then return end
    if MULT == 0 then b.needs.hunger, b.needs.thirst = 0, 0; return end
    if z.boom then error("update failed") end
    local m = MULT * B.Affinity.NeedsFactor(b)
    local R = B.Needs.Rate
    b.needs.hunger = math.min(100, b.needs.hunger + R.hunger * (dtH or 1) * m)
    b.needs.thirst = math.min(100, b.needs.thirst + R.thirst * (dtH or 1) * m)
  end
  function B.Needs.Reduce(z, key, amount)
    local b = BanditBrain.Get(z)
    REDUCED[#REDUCED + 1] = {key = key, amount = amount}
    b.needs[key] = math.max(0, (b.needs[key] or 0) - amount)
  end
  B.Affinity = {NeedsFactor = function(b) return b.aff or 1 end}
  B.FoodRules = {
    MayEat = function(it)
      if it.rotten then return false, "spoiled" end
      if it.blocked then return false, "marked" end
      if MARKS[it.ft] == true then return false, "marked" end
      if SEALED_T[it.ft] and MARKS[it.ft] == nil then return false, "sealed" end
      return true, "ok"
    end,
    IsSealed = function(ft) return SEALED_T[ft] == true end,
    SEALED_EXTRA = {["Base.CannedCarrots"] = "Base.EmptyJar"},
    OwnerKey = function() return "_sp" end,
    IsMarked = function(_, ft) if MARKS[ft] ~= nil then return MARKS[ft] end; return SEALED_T[ft] == true end,
    MarkedByDefault = function(_, ft) return MARKS[ft] == nil and SEALED_T[ft] == true end,
    EatRank = function(it) return it.rank or 1 end,
    LeftDays = function(it) return it.left or 99 end,
    EatsBefore = function(x, y) if x.left ~= y.left then return x.left < y.left end; return x.val < y.val end,
  }
  B.Storage = {TellServerRemoved = function(c, it) REMOVED[#REMOVED + 1] = it end}
  B.Production = {SCAN_MS = 12000, PickNext = function(z, b) return {name = "Soup"} end}
  B.MainContainer = function(o) return o.cont end
  B.ExtraContainers = function() end
  B.Base = {FoodAt = foodAt}
  B.ItemPrint = function(it) return "print:" .. tostring(it.ft) end
  B.Persistence = {
    ConsumedUse = function(z, ft, pr, h, why, field) CONSUMED[#CONSUMED + 1] = {z = z, ft = ft, pr = pr, h = h, field = field}; return true end,
    RecordSoon = function() RECORDS = RECORDS + 1 end,
  }
  B.Squad = {Collect = function()
    local out = {}
    for _, e in ipairs(CREW) do out[#out + 1] = {brain = e.b, zombie = (not e.away) and e.z or nil, away = e.away, name = e.b.fullname} end
    return out
  end}
  local R = {}
  B.Routine = R
  R.NeedSpots = {{need = "fatigue"}, {need = "hunger"}, {need = "thirst"}}
  function R.MaybeStart(z)
    local b = BanditBrain.Get(z)
    if b.program and b.program.name == "NPCRoutine" then return false end
    if b.routineTask then return false end
    for _, e in ipairs(R.NeedSpots) do
      if (b.needs[e.need] or 0) >= B.Needs.GetCritical() then
        b.routineTask = {need = e.need, spotKey = (e.need == "hunger") and "food" or e.need,
          spot = {x = 20, y = 20, z = 0}}
        b.program = {name = "NPCRoutine", stage = "Prepare"}
        return true
      end
    end
    return false
  end
  ZombiePrograms = {NPCRoutine = {}}
  function ZombiePrograms.NPCRoutine.Main(z)
    local b = BanditBrain.Get(z)
    return b.routineTask and b.routineTask.need or "none"
  end
  function R.FoodInInventory(z)
    for _, it in ipairs(z.inv.items) do if it.class == "Food" and B.FoodRules.MayEat(it) then return it end end
    return nil
  end
  function R.EatFromInventory(z)
    local item = B.Routine.FoodInInventory(z)
    if not item then return nil end
    local name = item:getName()
    local c = item:getContainer()
    c:Remove(item)
    B.Storage.TellServerRemoved(c, item)
    return name
  end
  function R.EatFromContainer(sq, z)
    local cands = {}
    for _, o in ipairs(sq.objs) do
      local c = B.MainContainer(o)
      if c then
        local list = c:getAllEvalRecurse(function(x) return x.IsFood and x:IsFood() end, ArrayList.new())
        for i = 0, list:size() - 1 do
          local it = list:get(i)
          if B.FoodRules.MayEat(it) then
            cands[#cands + 1] = {item = it, cont = c, left = B.FoodRules.LeftDays(it), val = -it:getHungerChange(), ord = #cands + 1}
          end
        end
      end
    end
    if #cands == 0 then return false end
    local best = cands[1]
    for i = 2, #cands do if B.FoodRules.EatsBefore(cands[i], best) then best = cands[i] end end
    best.cont:Remove(best.item)
    B.Storage.TellServerRemoved(best.cont, best.item)
    return true
  end
  local function key(s) return s.x .. "," .. s.y .. "," .. (s.z or 0) end
  function R.MarkDeadFood(spot) DEAD[key(spot)] = NOW + 120000 end
  function R.IsDeadFood(spot) local t = DEAD[key(spot)]; return t ~= nil and NOW < t end
  function R.FoodHere(spot) local sq = SQUARES[key(spot)]; if not sq then return true, false, false end; return foodAt(sq) end
  return B
end

-- NPC Crew's hunger branch of NPCRoutine: passes while hunger is above 5; the bag ("self") or a crate square
local function routine(z, sq, spot, max)
  local B, b = BanditsNPC, z.brain
  local passes, said = 0, {}
  for _ = 1, (max or 20) do
    if b.needs.hunger <= 5 then return passes, "fed", said end
    passes = passes + 1
    if not sq then
      local what = B.Routine.EatFromInventory(z)
      B.Needs.Reduce(z, "hunger", what and 100 or 0)
      if not what then return passes, "finish", said end
      said[#said + 1] = what
    else
      local ate, why = B.Routine.EatFromContainer(sq, z)
      if (not ate) and (why == "refused" or why == "gone") then
        if why == "refused" then B.Routine.MarkDeadFood(spot) end
        return passes, why, said
      end
      if not ate then
        local fOk, fBlk, fAny = B.Base.FoodAt(sq)
        if (not fOk) and (fBlk or fAny) then B.Routine.MarkDeadFood(spot); return passes, "blocked", said end
      end
      B.Needs.Reduce(z, "hunger", ate and 100 or 40)
    end
    NOW = NOW + 4000   -- the eat animation, then the next pass
  end
  return passes, "max", said
end

-- ---- Empire's own pieces ----
local BASE = {}
local function baseIndex()
  local idx = {byType = {}}
  for _, c in ipairs(BASE) do
    for _, it in ipairs(c.items) do
      local rec = idx.byType[it.ft]
      if not rec then rec = {count = 0, containers = {}, seenC = {}}; idx.byType[it.ft] = rec end
      rec.count = rec.count + 1
      if not rec.seenC[c] then rec.seenC[c] = 1; rec.containers[#rec.containers + 1] = c end
    end
  end
  return idx
end
local PLANNER = 0

local H, E
-- the loaded files: 76 then 84 (the game's order). o.src: a mutated 84; o.src76: a mutated 76; o.noUpdate: NPC Crew
-- without Needs.Update
local function boot(o)
  o = o or {}
  md, handlers, lines = {}, {}, {}
  CREW, REMOVED, CONSUMED, RECORDS, REDUCED, DEAD, MULTS, BASE, SQUARES = {}, {}, {}, 0, {}, {}, {}, {}, {}
  MULT = o.mult or 1
  NOW = NOW + 100000
  BanditsNPC = newNPC()
  if o.noUpdate then BanditsNPC.Needs.Update = nil end
  EmpireCrewWork = {today = function() return DAY end}
  EmpireBaseCache = {peek = function() return baseIndex() end, getNear = function() return baseIndex() end}
  EmpireCrewPlanner = {open = function() PLANNER = PLANNER + 1 end}
  EmpireCrewEconomy, EmpireCrewHunger, EmpireCrewHandsOff = nil, nil, nil
  assert(load(o.src76 or SRC2, "76_CrewEconomy"))()
  local f, err = load(o.src or SRC, "84_CrewHunger")
  if not f then error(err) end
  f()
  H, E = EmpireCrewHunger, EmpireCrewEconomy
  return H
end
local function setMult(v) MULT = v; H._multAt = nil end
local function hungerReduced()   -- the last hunger Reduce's amount
  for i = #REDUCED, 1, -1 do if REDUCED[i].key == "hunger" then return REDUCED[i].amount end end
  return nil
end
local function book() local d = md.EmpireCrewEconomy; return d and d.days and d.days[tostring(DAY)] end

-- =========================== the numbers ===========================
boot()
expect("0 the constant: 2,200 kcal a day in 2 meals of 1,100; 140 hunger points a day; 5.83 a game hour",
  H.DAY_KCAL == 2200 and H.MEALS == 2 and H.MEAL_KCAL == 1100 and H.DAY_PTS == 140 and near(H.HOUR, 140 / 24)
  and near(H.KCAL_PT, 2200 / 140))
expect("0 a meal of 1,100 kcal is 70 points (eat point 70 to 0); 2,200 kcal is 2 meals", near(H.points(1100), 70)
  and near(H.meals(2200), 2))
fire("OnGameStart"); fire("OnGameStart")
expect("0 console, once a session: realistic, 2 meals a day (2200 kcal), 5.83 a game hour, NeedsRateMult 1",
  countLines("[EmpireCrewHunger]") == 1
  and lastLine("[EmpireCrewHunger]") == "[EmpireCrewHunger] realistic: 2 meals a day (2200 kcal), 5.83 a game hour, NeedsRateMult 1",
  lastLine("[EmpireCrewHunger]"))
boot({mult = 0}); fire("OnGameStart")
expect("0 console at NeedsRateMult 0: the needs are off", lastLine("[EmpireCrewHunger]") ==
  "[EmpireCrewHunger] realistic: 2 meals a day (2200 kcal), NeedsRateMult 0: NPC Crew's needs are off, the crew never get hungry",
  lastLine("[EmpireCrewHunger]"))
boot({noUpdate = true}); fire("OnGameStart")
expect("0 console names an NPC Crew call it could not find", (lastLine("[EmpireCrewHunger]") or ""):find("not found: Needs.Update", 1, true) ~= nil,
  lastLine("[EmpireCrewHunger]"))
boot()
local wUpd = BanditsNPC.Needs.Update
boot({src76 = SRC2})
expect("0 one wrapper a call (76 and 84 each wrap once)", BanditsNPC.Needs.Update == H._w["Needs.Update"])
H.installHooks()
expect("0 loaded twice: still one wrapper", BanditsNPC.Needs.Update == H._w["Needs.Update"] and wUpd ~= nil)

-- =========================== 1. the rise ===========================
local function rise(o)
  boot({mult = o.mult or 1})
  local b, z = npc("Ann", {aff = o.aff, recruited = o.recruited})
  if o.recruited == false then b.recruited = nil end
  for _ = 1, o.hours or 12 do BanditsNPC.Needs.Update(z, 1) end
  return b, z
end
local r1 = rise({})
expect("1 12 game hours: hunger 70 (5.83 an hour), one meal's worth", near(r1.needs.hunger, 70), r1.needs.hunger)
expect("1 NPC Crew's Rate.hunger put back after each call (1.2)", BanditsNPC.Needs.Rate.hunger == 1.2)
expect("1 thirst unchanged: 2.0 an hour (24 points in 12 hours)", near(r1.needs.thirst, 24), r1.needs.thirst)
local r2 = rise({mult = 2.5})
expect("1 NeedsRateMult 2.5: still 70 in 12 hours (divided out)", near(r2.needs.hunger, 70), r2.needs.hunger)
local r3 = rise({aff = 0.6})
expect("1 a happy member (NeedsFactor 0.6): still 70 in 12 hours", near(r3.needs.hunger, 70), r3.needs.hunger)
local r4 = rise({mult = 0})
expect("1 NeedsRateMult 0: needs off, hunger held at 0", r4.needs.hunger == 0)
local r5 = rise({recruited = false})
expect("1 a follower King didn't recruit: NPC Crew's own 1.2 an hour (14.4 in 12 hours)", near(r5.needs.hunger, 14.4), r5.needs.hunger)
local r6 = rise({hours = 24})
expect("1 a game day: 140 points, capped at 100 by NPC Crew", r6.needs.hunger == 100)
do
  boot()
  local _, z = npc("Bo")
  z.boom = true
  local ok = pcall(BanditsNPC.Needs.Update, z, 1)
  expect("1 an error inside NPC Crew's Update: passed on, Rate.hunger put back", not ok and BanditsNPC.Needs.Rate.hunger == 1.2)
end

-- NPC Crew checks fatigue first; Empire changes that only at the starvation guardrail.
boot()
local bPr, zPr = npc("Priority", {needs = {hunger = 84, fatigue = 90, thirst = 0}})
BanditsNPC.Routine.MaybeStart(zPr)
expect("1 below the guardrail: NPC Crew's ordinary fatigue-first order stays", bPr.routineTask.need == "fatigue")
boot()
bPr, zPr = npc("Priority", {needs = {hunger = 85, fatigue = 90, thirst = 0}})
BanditsNPC.Routine.MaybeStart(zPr)
expect("1 at the guardrail: hunger is tried before fatigue", bPr.routineTask.need == "hunger"
  and BanditsNPC.Routine.NeedSpots[1].need == "fatigue")
boot()
bPr, zPr = npc("Priority", {needs = {hunger = 95, fatigue = 95, thirst = 0},
  routineTask = {need = "fatigue", spotKey = "bed"}, program = {name = "NPCRoutine", stage = "Walk"}})
zPr.inv:AddItem(food("Base.CannedBeans", 560, -0.25))
local took = BanditsNPC.Routine.MaybeStart(zPr)
expect("1 already going to bed while starving: carried food replaces the fatigue routine", took == true
  and bPr.routineTask.need == "hunger" and bPr.routineTask.spotKey == "self" and bPr.program.stage == "Prepare")
boot()
bPr, zPr = npc("Priority", {needs = {hunger = 95, fatigue = 95, thirst = 0},
  routineTask = {need = "fatigue", spotKey = "bed"}, program = {name = "NPCRoutine", stage = "Walk"}})
took = BanditsNPC.Routine.MaybeStart(zPr)
expect("1 no food available: the current fatigue routine is not destroyed", took == false and bPr.routineTask.need == "fatigue")
boot()
bPr, zPr = npc("Priority", {needs = {hunger = 95, fatigue = 95, thirst = 0},
  routineTask = {need = "fatigue", spotKey = "bed"}, program = {name = "NPCRoutine", stage = "Walk"}})
zPr.inv:AddItem(food("Base.CannedBeans", 560, -0.25))
local ranNeed = ZombiePrograms.NPCRoutine.Main(zPr)
expect("1 a saved fatigue routine already in progress: routine entry heals it to hunger", ranNeed == "hunger"
  and bPr.routineTask.need == "hunger")

-- =========================== 2. a meal from the bag ===========================
boot()
local bB, zB = npc("Cal")
bB.needs.hunger = 70
local beans = zB.inv:AddItem(food("Base.CannedBeans", 560, -0.25))
local stew = zB.inv:AddItem(food("Base.Stew", 2000, -0.8))
local passes, why, said = routine(zB)
expect("2 hunger 70 = 1,100 kcal: the beans (560) whole, then 540 kcal of the stew; fed in one pass", passes == 1 and why == "fed"
  and near(bB.needs.hunger, 0, 1e-6) and beans.cont == nil, passes .. " " .. why .. " " .. bB.needs.hunger)
expect("2 the stew stays in the bag with 1,460 kcal, its hunger scaled the same (vanilla multiplyFoodValues)",
  stew.cont == zB.inv and near(stew.kcal, 1460) and near(stew.hc, -0.8 * 1460 / 2000) and #MULTS == 1, stew.kcal)
expect("2 NPC Crew's -100 became the meal's 70 points", near(hungerReduced(), 70), hungerReduced())
expect("2 it says what it ate first (NPC Crew's bark)", said[1] == "Beans")
expect("2 the part written to the saved bag: Persistence.ConsumedUse field h, the stew's new hunger", #CONSUMED == 1
  and CONSUMED[1].ft == "Base.Stew" and CONSUMED[1].field == "h" and CONSUMED[1].pr == "print:Base.Stew" and near(CONSUMED[1].h, stew.hc))
local bk = book()
expect("2 the books: 1,100 kcal today, one item (the beans); the stew's part counts calories only", bk and near(bk.kcal, 1100)
  and bk.ate["Base.CannedBeans"] == 1 and bk.ate["Base.Stew"] == nil, bk and bk.kcal)

boot()
local bC, zC = npc("Dee")
bC.needs.hunger = 35
local pot = zC.inv:AddItem(food("Base.Stew", 2000, -0.8))
routine(zC)
expect("2 hunger 35 = 550 kcal: 550 of the pot, 1,450 left, fed", near(pot.kcal, 1450) and pot.cont == zC.inv and bC.needs.hunger <= 5
  and near(hungerReduced(), 35), pot.kcal)
expect("2 the next meal eats on from the same pot", (function()
  bC.needs.hunger = 70; routine(zC); return near(pot.kcal, 350) and bC.needs.hunger <= 5 end)(), pot.kcal)

boot()
local bD, zD = npc("Eve")
bD.needs.hunger = 70
local almost = zD.inv:AddItem(food("Base.Stew", 1105, -0.5))
routine(zD)
expect("2 vanilla's crumb rule: what would be left is worth under 0.01 hunger, so the whole piece is eaten", almost.cont == nil
  and #MULTS == 0 and bD.needs.hunger <= 5, tostring(almost.cont))

boot()
local bS, zS = npc("Fay")
bS.needs.hunger = 70
local stuck = zS.inv:AddItem(food("Base.Stew", 2000, -0.8, {stuck = true}))
routine(zS)
expect("2 an engine where multiplyFoodValues does nothing: the piece is eaten whole (never food forever)", stuck.cont == nil
  and bS.needs.hunger <= 5)

boot()
local bE, zE = npc("Gus")
bE.needs.hunger = 70
local gum = zE.inv:AddItem(food("Base.Gum", 0, -0.05))
local beansE = zE.inv:AddItem(food("Base.CannedBeans", 560, -0.25))
routine(zE)
expect("2 food with no calories: NPC Crew's own full meal (-100), the meal ends with it", gum.cont == nil and beansE.cont == zE.inv
  and hungerReduced() == 100 and bE.needs.hunger == 0)

boot()
local bF, zF = npc("Hal")
bF.needs.hunger = 70
for _ = 1, 50 do zF.inv:AddItem(food("Base.Crisps", 10, -0.02)) end
local pF, whyF = routine(zF)
expect("2 only tiny food (50 crisps of 10 kcal): 40 a pass at most, the bag empties, the routine ends in 3 passes",
  pF == 3 and whyF == "finish" and #zF.inv.items == 0 and #REMOVED == 50, pF .. " " .. whyF .. " " .. #zF.inv.items)
expect("2 ... and the member is still hungry (500 kcal of 1,100): 38 points", near(bF.needs.hunger, 70 - 500 / (2200 / 140)), bF.needs.hunger)

boot()
local bN, zN = npc("Ivy")
bN.recruited = nil
bN.needs.hunger = 70
local beansN = zN.inv:AddItem(food("Base.CannedBeans", 560, -0.25))
local stewN = zN.inv:AddItem(food("Base.Stew", 2000, -0.8))
routine(zN)
expect("2 a follower King didn't recruit: NPC Crew's own meal, one piece for -100", beansN.cont == nil and stewN.cont == zN.inv
  and near(stewN.kcal, 2000) and hungerReduced() == 100)
boot({mult = 0})
local bO, zO = npc("Jon")
bO.needs.hunger = 70
local beansO = zO.inv:AddItem(food("Base.CannedBeans", 560, -0.25))
BanditsNPC.Routine.EatFromInventory(zO); BanditsNPC.Needs.Reduce(zO, "hunger", 100)
expect("2 NPC Crew's needs off: its own meal, untouched", beansO.cont == nil and hungerReduced() == 100)

-- the meal's points wait a second at most for NPC Crew's Reduce
boot()
local bR, zR = npc("Kay")
bR.needs.hunger = 35
zR.inv:AddItem(food("Base.Stew", 2000, -0.8))
BanditsNPC.Routine.EatFromInventory(zR)
BanditsNPC.Needs.Reduce(zR, "thirst", 100)
NOW = NOW + 2000
BanditsNPC.Needs.Reduce(zR, "hunger", 100)
expect("2 a Reduce for thirst leaves the meal's points alone; a hunger Reduce 2 s later is NPC Crew's own 100", hungerReduced() == 100
  and REDUCED[1].key == "thirst" and REDUCED[1].amount == 100)
bR.needs.hunger = 35
BanditsNPC.Routine.EatFromInventory(zR)
BanditsNPC.Needs.Reduce(zR, "hunger", 40)
expect("2 another amount (the old 40) is NPC Crew's own", hungerReduced() == 40)

-- =========================== 3. a meal at a crate ===========================
boot()
local bG, zG = npc("Lee")
bG.needs.hunger = 70
local crate = box()
local beansG = crate:AddItem(food("Base.CannedBeans", 560, -0.25, {left = 5}))
local stewG = crate:AddItem(food("Base.Stew", 2000, -0.8, {left = 1}))
local sqG, spotG = square(10, 10, crate)
local pG, whyG = routine(zG, sqG, spotG)
expect("3 a crate: the stew spoils first (FoodRules.EatsBefore), 1,100 of its 2,000 kcal eaten, 900 left in the crate",
  pG == 1 and whyG == "fed" and stewG.cont == crate and near(stewG.kcal, 900) and beansG.cont == crate, stewG.kcal)
expect("3 the crate meal booked: 1,100 kcal, no item", book() and near(book().kcal, 1100) and book().ate["Base.Stew"] == nil)

boot()
local bG2, zG2 = npc("Max")
bG2.needs.hunger = 70
local crate2 = box()
local soup = crate2:AddItem(food("Base.Soup", 300, -0.15, {left = 1}))
local crisps = crate2:AddItem(food("Base.Crisps", 200, -0.1, {left = 3}))
local beans2 = crate2:AddItem(food("Base.CannedBeans", 560, -0.25, {left = 5}))
local sq2, spot2 = square(11, 10, crate2)
routine(zG2, sq2, spot2)
expect("3 small pieces: soup, crisps, beans whole in NPC Crew's order (1,060 kcal), hunger 2.5", #crate2.items == 0
  and REMOVED[1] == soup and REMOVED[2] == crisps and REMOVED[3] == beans2 and near(bG2.needs.hunger, 70 - 1060 / (2200 / 140)),
  bG2.needs.hunger)
expect("3 the books count the three items and their 1,060 kcal", book() and near(book().kcal, 1060) and book().ate["Base.Soup"] == 1
  and book().ate["Base.Crisps"] == 1 and book().ate["Base.CannedBeans"] == 1)

-- an empty crate: no free 40, and no walk to it every two minutes
boot()
local bH, zH = npc("Ned")
bH.needs.hunger = 70
local empty = box()
local sqH, spotH = square(12, 10, empty)
local pH, whyH = routine(zH, sqH, spotH)
expect("3 an empty crate: nothing eaten, no free 40 (NPC Crew's \"refused\": no credit, the routine ends)", pH == 1 and whyH == "refused"
  and bH.needs.hunger == 70 and hungerReduced() == nil, whyH)
expect("3 the empty spot is a dead food spot (NPC Crew's two minutes)", BanditsNPC.Routine.IsDeadFood(spotH) == true)
NOW = NOW + 130000
expect("3 after NPC Crew's two minutes: still empty, still skipped", BanditsNPC.Routine.IsDeadFood(spotH) == true)
empty:AddItem(food("Base.Stew", 2000, -0.8))
NOW = NOW + 1000
expect("3 food put in: looked at again within 5 s at most (still skipped 1 s later)", BanditsNPC.Routine.IsDeadFood(spotH) == true)
NOW = NOW + 5000
expect("3 ... then the spot is used again", BanditsNPC.Routine.IsDeadFood(spotH) == false and H._empty()["12,10,0"] == nil)
bH.needs.hunger = 35
routine(zH, sqH, spotH)
expect("3 ... and the member eats there (550 of the stew's 2,000 kcal)", empty.items[1] and near(empty.items[1].kcal, 1450)
  and bH.needs.hunger <= 5)
expect("3 another spot that was never empty is not touched", BanditsNPC.Routine.IsDeadFood({x = 99, y = 99, z = 0}) == false)

boot()
local bI, zI = npc("Oli")
bI.needs.hunger = 70
local rotten = box({food("Base.Stew", 2000, -0.8, {rotten = true})})
local sqI, spotI = square(13, 10, rotten)
local pI, whyI = routine(zI, sqI, spotI)
expect("3 only spoiled food: NPC Crew's own path (no credit, the spot marked), not ours", whyI == "blocked" and bI.needs.hunger == 70
  and H._empty()["13,10,0"] == nil, whyI)

-- =========================== 4. the books, the food line, the Hands off card ===========================
local function econScene(o)
  boot({mult = o.mult})
  local b = npc("Pam")
  npc("Quin")
  E.noteAte(b, "Base.Stew", nil, DAY - 1, 1100, true)
  E.noteAte(b, "Base.CannedBeans", nil, DAY - 1, 2200)
  local old = md.EmpireCrewEconomy.days
  old[tostring(DAY - 2)] = {ate = {["Base.CannedBeans"] = 3}, drank = 0, used = {}, made = {}, got = {}}   -- a day from before calories
  E.noteAte(b, "Base.Soup", nil, DAY, 550)
  for _, c in ipairs(o.base or {}) do BASE[#BASE + 1] = c end
  return E.economy(7, true)
end
local stockBox = function() return box({food("Base.Stew", 5000, -1.5), food("Base.CannedBeans", 560, -0.25),
  food("Base.CannedBeans", 560, -0.25), food("Base.Stew", 900, -0.3, {rotten = true}), food("Base.Soup", 400, -0.2, {blocked = true})}) end
local ec = econScene({base = {stockBox()}})
local fd = ec.food
expect("4 meals a day from calories: 3,300 kcal on the one day with calories = 3 meals (the day from before is left out)",
  near(fd.avg, 3) and near(fd.kcalAvg, 3300) and near(fd.today, 0.5) and near(fd.kcalToday, 550), tostring(fd.avg))
expect("4 the pieces stay beside: 4 a day (2 whole days), 1 today", near(fd.itemsAvg, 2) and fd.items == 1, tostring(fd.itemsAvg))
expect("4 food in storage by calories: 6,120 kcal (the rotten and the marked left out)", near(fd.stockKcal, 6120), fd.stockKcal)
expect("4 the crew of 2 eat 4,400 kcal a day: food for 1.39 days", fd.crew == 2 and near(fd.needKcal, 4400)
  and near(fd.daysLeft, 6120 / 4400), tostring(fd.daysLeft))
local _, foodLine = E.headerLines({crew = 2, working = 2, food = fd, top = {}, water = {}})
expect("4 the food line: Food: 3 meals a day (7-day), food for about 1.4 days (6,120 kcal in storage)",
  foodLine == "Food: 3 meals a day (7-day),  food for about 1.4 days (6,120 kcal in storage)", foodLine)
local words = E.foodWords(fd, 2)
expect("4 the hover: 2 meals a day (2,200 kcal, 1,100 kcal a meal), eaten this week, the crew's 4,400 kcal a day",
  words:find("Each crew member eats 2 meals a day (2,200 kcal, 1,100 kcal a meal)", 1, true) ~= nil
  and words:find("Eaten: 3,300 kcal a day this week, 550 kcal today", 1, true) ~= nil
  and words:find("All 2 eat 4,400 kcal a day; the food in the base (6,120 kcal) lasts about 1.4 days", 1, true) ~= nil, words)
expect("4 the model says realistic, 2 meals a day", E.hungerModel().realistic == true and E.hungerModel().perDay == 2)
fire("EveryHours")
expect("4 76's hourly NPC Crew hunger line is not printed (84 prints its own)", lastLine("NPC Crew hunger:") == nil)
local fl = E.flow(nil, ec)
expect("4 the Economy tab's food line carries the calories", near(fl.food.perDay, 3) and near(fl.food.stockKcal, 6120)
  and near(fl.food.kcalAvg, 3300) and fl.food.crew == 2)
expect("4 kcal words: 23,400 kcal / 950 kcal / 1,234,567 kcal", E.kcalText(23400) == "23,400 kcal" and E.kcalText(950) == "950 kcal"
  and E.kcalText(1234567) == "1,234,567 kcal")

local function card(base, mult)
  econScene({base = base, mult = mult})
  local v = E.handsOff(PLAYER)
  return v, v.needs[1], v.sections[1]
end
local v1, c1 = card({stockBox()})
expect("4 Hands off, 1.4 days: a red card first, \"Food for 1.4 days\", with the Best jobs button", c1 and c1.tone == "bad"
  and c1.text == "Food for 1.4 days: 6,120 kcal in storage, the crew of 2 eat 4,400 kcal a day." and c1.fix
  and c1.fix.label == "Best jobs" and c1.key == "food", c1 and c1.text)
expect("4 the card's tip says what is counted", c1 and c1.tip:find("2 meals a day (2,200 kcal)", 1, true) ~= nil)
local okFix = c1 and c1.fix and c1.fix.run(PLAYER)
expect("4 its button opens Best jobs", okFix == true and PLANNER == 1)
local _, c2 = card({box({food("Base.Stew", 15000, -3)})})
expect("4 3.4 days: still a card that needs you, amber (not red), Best jobs", c2 and c2.tone == nil
  and c2.text:find("Food for 3.4 days", 1, true) == 1 and c2.fix and c2.fix.label == "Best jobs", c2 and c2.text)
local v3, c3, s3 = card({box({food("Base.Stew", 26400, -3)})})
expect("4 6 days: no card, a Food line on top", c3 == nil and s3 and s3.title == "Food" and s3.lines[1].value
  == "for 6 days (26,400 kcal in storage, the crew of 2 eat 4,400 kcal a day)", s3 and s3.lines[1].value)
local _, c4 = card({box()})
expect("4 no food in storage: a red card \"No food for the crew in storage\"", c4 and c4.tone == "bad"
  and c4.text == "No food for the crew in storage: the crew of 2 eat 4,400 kcal a day.", c4 and c4.text)
local _, c5, s5 = card({stockBox()}, 0)
expect("4 NPC Crew's needs off: no card, a line saying so", c5 == nil and s5 and s5.lines[1].value:find("needs are off", 1, true) ~= nil)
do
  local v = E.handsOffView(nil, PLAYER)
  expect("4 the card comes through handsOff only (the view itself is unchanged)", #v.needs == 0)
end

-- =========================== 5. sealed food, what is counted, the console (2 Dec 2026) ===========================
-- King's base: the Economy tab showed weeks of food while members stayed hungry. NPC Crew locks every sealed can and jar
-- by default; King: "they should be able to open cans with tools". The tools are vanilla 42.22's: a can opener (tag
-- base:canopener) or a sharp knife that isn't dull (base:sharpknife); jars and pull-tab cans open by hand.
ItemTag = {CAN_OPENER = "tag:canopener", SHARP_KNIFE = "tag:sharpknife"}
local TI = {}; TI.__index = TI
function TI:getFullType() return self.ft end
function TI:getName() return self.ft end
function TI:hasTag(t) return self.tags[t] == true end
function TI:isBroken() return self.broken == true end
function TI:isDull() return self.dull == true end
local function tool(ft, tag, o)
  local it = setmetatable({class = "InventoryItem", ft = ft, tags = {[tag] = true}}, TI)
  for k, v in pairs(o or {}) do it[k] = v end
  return it
end
local GAMEHOURS = 1000
getGameTime = function() return {getWorldAgeHours = function() return GAMEHOURS end} end
-- 75_CrewWork's read of the crew base, as it sums food (e.food, e.kcal by 76's kcalIfEaten) and keeps piece references
local function readsOf(boxes)
  local bc = {kcal = true, byType = {}}
  for _, c in ipairs(boxes) do
    for _, it in ipairs(c.items) do
      local e = bc.byType[it.ft]
      if not e then e = {n = 0, items = 0, refs = {}}; bc.byType[it.ft] = e end
      e.n, e.items = e.n + 1, e.items + 1
      e.refs[#e.refs + 1] = {it = it, s = {c = c}}
      if it.class == "Food" then e.food, e.kcal = true, (e.kcal or 0) + E.kcalIfEaten(it) end
    end
  end
  return {bc}
end
-- o.opener: "base" | "bag" | "dull" | "broken" | "knife" | nil; o.src/o.src76 mutated files. A member at hunger 75 and a
-- crate holding only sealed food: 3 tins of beans (OpenCannedFood, 400 kcal each), by default also a jar and a sardine tin
local function cans(o)
  o = o or {}
  boot({src = o.src, src76 = o.src76})
  SEALED_T = {["Base.TinnedBeans"] = true, ["Base.CannedSardines"] = true, ["Base.CannedCarrots"] = true}
  MARKS, OPENREC = o.marks or {}, {["Base.TinnedBeans"] = "OpenCannedFood", ["Base.CannedSardines"] = "OpenCannedFood2"}
  H._forgetOpener()
  local b, z = npc("Luca"); b.needs.hunger = o.hunger or 75
  npc("Savannah")
  local items = o.items or {food("Base.TinnedBeans", 400, -0.2), food("Base.TinnedBeans", 400, -0.2), food("Base.TinnedBeans", 400, -0.2)}
  local crate = box(items)
  local shelf = box()
  BASE[1], BASE[2] = crate, shelf
  local kind = o.opener
  if kind == "base" then shelf:AddItem(tool("Base.TinOpener", "tag:canopener"))
  elseif kind == "dull" then shelf:AddItem(tool("Base.KitchenKnife", "tag:sharpknife", {dull = true}))
  elseif kind == "broken" then shelf:AddItem(tool("Base.TinOpener", "tag:canopener", {broken = true}))
  elseif kind == "knife" then shelf:AddItem(tool("Base.HuntingKnife", "tag:sharpknife"))
  elseif kind == "bag" then z.inv:AddItem(tool("Base.TinOpener", "tag:canopener")) end
  EmpireCrewWork.storeList = function() return readsOf({crate, shelf}) end
  local sq, spot = square(5, 5, crate)
  local p, why = routine(z, sq, spot)
  E._forgetFoodDays()
  return {b = b, z = z, crate = crate, why = why, passes = p, fd = E.foodDays(true)}
end
local w0 = cans()
expect("5 no opener: a hungry member eats none of the 3 sealed tins (NPC Crew's default lock stands)",
  w0.b.needs.hunger == 75 and countIn(w0.crate, "Base.TinnedBeans") == 3 and w0.why == "blocked", w0.why)
expect("5 no opener: the refusal says why, once: \"no meal: Luca at 5,5,0: only food it may not eat there (... a can with no can opener)\"",
  (lastLine("no meal: Luca at 5,5,0") or ""):find("a can with no can opener", 1, true) ~= nil, lastLine("no meal"))
expect("5 no opener: food days count none of the tins (0 kcal); next to a figure: \"3 sealed cans not counted: no can opener\"",
  w0.fd and w0.fd.stockKcal == 0 and w0.fd.cansShut == 3 and E.cansWords(w0.fd.cansShut) == "3 sealed cans not counted: no can opener"
  and E.cansWords(1) == "1 sealed can not counted: no can opener" and E.foodWhy({cansShut = 3}) == nil,
  w0.fd and tostring(w0.fd.stockKcal) .. "/" .. tostring(w0.fd.cansShut))
local CANS_TODO = "3 cans the crew can't open: put a can opener or a sharp knife in a crew box. They aren't counted as food until then."
local function cansTodo(v) for i, nd in ipairs(v.needs or {}) do if nd.key == "cans" then return nd, i end end return nil end
do
  -- the frame check (2 Dec 2026): "3 cans: needs a can opener." read as a status; the to-do says what to do and why
  expect("5 no water card (84_CrewThirst not loaded): E.waterCard is nil", E.waterCard(PLAYER) == nil)
  local v = E.handsOff(PLAYER)
  local hit = cansTodo(v)
  expect("5 no opener, no water card: Hands off still has the to-do \"" .. CANS_TODO .. "\"", hit and hit.text == CANS_TODO, hit and hit.text)
  expect("5 the to-do's tip: a can opener or a sharp knife, in a crew box or their bag; jars and pull-tab cans by hand",
    hit and hit.tip:find("can opener or a sharp knife in a crew base box or in their own bag", 1, true) ~= nil)
  expect("5 one can: \"1 can the crew can't open: ... It isn't counted as food until then.\"",
    E.cansTodo(1) == "1 can the crew can't open: put a can opener or a sharp knife in a crew box. It isn't counted as food until then.")
  expect("5 no opener: 76's crewEats leaves the tins out of the piece count", E.foodStock(true) == 0, E.foodStock(true))
  -- with a water card the to-do comes right after the food card, before the water
  local keepW = E.waterCard
  E.waterCard = function() return {need = {text = "Water for 1 day: 4 l stored, the crew of 2 drink 4 l a day.", key = "water"}} end
  local v2 = E.handsOff(PLAYER)
  local hit2, at2 = cansTodo(v2)
  local water = nil
  for i, nd in ipairs(v2.needs or {}) do if nd.key == "water" then water = i end end
  expect("5 with a water card: the to-do right after the food card, then the water", hit2 and at2 == 2 and water == 3
    and v2.needs[1].key == "food", tostring(at2) .. "/" .. tostring(water))
  -- the food card failing never takes the Hands off tab down (the merge of food and water read a nil food card)
  local keep = E.foodCard
  E.foodCard = function() error("food card broke") end
  local okV, v3 = pcall(E.handsOff, PLAYER)
  E.foodCard = keep
  expect("5 the food card throwing: Hands off still comes up, with its water card", okV and type(v3) == "table"
    and v3.needs[1] and v3.needs[1].key == "water", tostring(v3))
  E.waterCard = keepW
end
do
  -- the Hands off food line names the cans left out
  local w = cans({items = {food("Base.TinnedBeans", 400, -0.2), food("Base.TinnedBeans", 400, -0.2), food("Base.TinnedBeans", 400, -0.2),
    food("Base.Stew", 26400, -3)}, hunger = 0})
  local c = E.foodCard(PLAYER)
  expect("5 the Hands off food line: \"for 6 days (26,400 kcal in storage, the crew of 2 eat 4,400 kcal a day; 3 sealed cans not counted: no can opener)\"",
    c and c.line and c.line.value == "for 6 days (26,400 kcal in storage, the crew of 2 eat 4,400 kcal a day; 3 sealed cans not counted: no can opener)",
    c and c.line and c.line.value)
  local _, hf = E.headerLines({crew = 2, working = 2, food = {model = {realistic = true}, today = 0, stockKcal = w.fd.stockKcal,
    daysLeft = w.fd.days, cansShut = w.fd.cansShut}, top = {}, water = {}})
  expect("5 the header's storage figure: \"(26,400 kcal in storage; 3 sealed cans not counted: no can opener)\"",
    hf:find("(26,400 kcal in storage; 3 sealed cans not counted: no can opener)", 1, true) ~= nil, hf)
  local words = E.kcalWords({cansShut = 3}, {perDay = 2, kcalDay = 2200, mealKcal = 1100}, 2)
  expect("5 the hover: the same sentence", words:find(CANS_TODO .. " Jars and pull-tab cans open by hand.", 1, true) ~= nil, words)
end
local w1 = cans({opener = "base"})
expect("5 a can opener in base storage: the member eats the tins, 3 x 400 kcal, hunger 75 -> about 0",
  countIn(w1.crate, "Base.TinnedBeans") == 0 and w1.b.needs.hunger <= 5, w1.b.needs.hunger)
expect("5 the meal line: name, what, kcal, where from", lastLine("meal: Luca") == "[EmpireCrewHunger] meal: Luca ate Tinned Beans + 2 more (1200 kcal) from the box at 5,5,0"
  or (lastLine("meal: Luca") or ""):find("meal: Luca ate Tinned Beans + 2 more (1200 kcal) from the ", 1, true) ~= nil, lastLine("meal: Luca"))
local w1b = cans({opener = "base", hunger = 0, items = {food("Base.TinnedBeans", 400, -0.2)}})
expect("5 with the opener the tin counts as food (400 kcal) and no can line", w1b.fd.stockKcal == 400 and w1b.fd.cansShut == nil
  and E.crewEats("Base.TinnedBeans", {}) == true, tostring(w1b.fd.stockKcal))
local w2 = cans({opener = "bag"})
expect("5 an opener in the member's own bag opens the crate's tins too", countIn(w2.crate, "Base.TinnedBeans") == 0)
local w3 = cans({opener = "dull"})
expect("5 a dull knife opens nothing", countIn(w3.crate, "Base.TinnedBeans") == 3 and w3.fd.cansShut == 3)
local w4 = cans({opener = "broken"})
expect("5 a broken can opener opens nothing", countIn(w4.crate, "Base.TinnedBeans") == 3)
local w5 = cans({opener = "knife"})
expect("5 a sharp knife opens tins (vanilla's OpenCannedFoodWithKnifeOrSharpStoneFlake)", countIn(w5.crate, "Base.TinnedBeans") == 0)
local w6 = cans({items = {food("Base.CannedCarrots", 300, -0.15), food("Base.CannedSardines", 300, -0.15)}})
expect("5 no tool needed: a jar and a pull-tab tin are eaten by hand", countIn(w6.crate, "Base.CannedCarrots") == 0
  and countIn(w6.crate, "Base.CannedSardines") == 0 and w6.fd.stockKcal == 0 and w6.fd.cansShut == nil)
local w7 = cans({opener = "base", marks = {["Base.TinnedBeans"] = true}})
expect("5 a kind King locked in NPC Crew's food list stays locked, opener or not", countIn(w7.crate, "Base.TinnedBeans") == 3
  and w7.b.needs.hunger == 75)
local w8 = cans({opener = "base", items = {food("Base.TinnedBeans", 1500, -0.8)}})
expect("5 a sealed tin bigger than the meal is eaten whole (opened, not cut in place)", countIn(w8.crate, "Base.TinnedBeans") == 0
  and #MULTS == 0, #MULTS)
do
  -- the console: at most one line a member and kind a game hour; the hungry line says what the routine is doing
  cans({opener = "base"})
  local before = countLines("meal: Luca")
  local b, z = CREW[1].b, CREW[1].z
  b.needs.hunger = 75
  local c2 = box({food("Base.Stew", 1200, -0.6)})
  local sq2, spot2 = square(6, 5, c2)
  routine(z, sq2, spot2)
  expect("5 a second meal in the same game hour: no second meal line", countLines("meal: Luca") == before, countLines("meal: Luca"))
  GAMEHOURS = GAMEHOURS + 1
  b.needs.hunger = 75; c2:AddItem(food("Base.Stew", 1200, -0.6))
  routine(z, sq2, spot2)
  expect("5 the next game hour: the meal line again", countLines("meal: Luca") == before + 1)
  BanditsNPC.Routine.MidJob = function(br) return br.prodBusy == true end
  b.needs.hunger, b.prodBusy, b.program = 84, true, {name = "NPCWork"}
  BanditsNPC.Needs.Update(z, 0)
  expect("5 hungry 10 past the eat point, no routine, mid-batch: \"hungry: Luca hunger 84 (eats at 70), last meal 0 h ago: no eat routine: mid-job (NPCWork)...\"",
    (lastLine("hungry: Luca") or ""):find("hungry: Luca hunger 84 (eats at 70), last meal 0 h ago: no eat routine: mid-job (NPCWork)", 1, true) ~= nil,
    lastLine("hungry: Luca"))
  BanditsNPC.Needs.Update(z, 0)
  expect("5 the hungry line once a game hour", countLines("hungry: Luca") == 1)
  GAMEHOURS = GAMEHOURS + 1
  b.routineTask, b.routinePhase = {need = "hunger", spotKey = "food", spot = {x = 6, y = 5, z = 0}}, "go"
  BanditsNPC.Needs.Update(z, 0)
  expect("5 an hour on, the routine walking: \"... on the way to food at 6,5,0\"",
    (lastLine("hungry: Luca") or ""):find(": on the way to food at 6,5,0", 1, true) ~= nil and countLines("hungry: Luca") == 2, lastLine("hungry: Luca"))
  b.needs.hunger = 72; GAMEHOURS = GAMEHOURS + 1
  BanditsNPC.Needs.Update(z, 0)
  expect("5 under 80: no hungry line (a member about to eat is normal)", countLines("hungry: Luca") == 2)
end
SEALED_T, MARKS, OPENREC = {}, {}, {}

-- =========================== 6. a meal before the next batch (2 Dec 2026) ===========================
-- King: "npc are starving apparantly"; Luca sat at a bench all day, hungry. A person finishes the batch in hand, then
-- eats. NPC Crew's bench loop as the installed mod runs it (NPCWork.Main, shared/BanditsNPCPrograms.lua:3166-3893): at
-- the top of each tick Routine.MaybeStart (:3177) sends a member at or past the eat point to eat, unless Routine.MidJob
-- (a batch in hand, Routine.lua:523); a batch ends after its time (its goods handed in: the tick ends, :3335-3375); with no
-- batch Production.PickNext is asked (:3862) and its line started at once (AutoStart :3889), else its reason goes to
-- prodPause (:3893) and the member waits at the bench. o.reach(): MaybeStart finds the food this tick (a food spot whose
-- tile isn't loaded yet, Routine.lua unloadedSkip: false). Food: their bag, or o.sq (a crate in the crew's storage).
local EVENTS
local function workTick(z, o)
  local B, b = BanditsNPC, z.brain
  local crit = B.Needs.GetCritical()
  local mid = type(b.prodJob) == "table"
  if not mid and b.needs.hunger >= crit then
    local food = B.Routine.FoodInInventory(z) ~= nil or (o.sq ~= nil and (foodAt(o.sq)))
    if food and (not o.reach or o.reach()) then
      routine(z, B.Routine.FoodInInventory(z) == nil and o.sq or nil, o.spot)
      EVENTS[#EVENTS + 1] = "ate"
      return
    end
  end
  if mid then
    b.prodJob.left = b.prodJob.left - 1
    if b.prodJob.left <= 0 then b.prodJob = false; EVENTS[#EVENTS + 1] = "made" end
    return
  end
  local r, why = B.Production.PickNext(z, b)
  if r then b.prodJob, b.prodPause = {name = r.name, finishHour = 1, left = 2}, nil; EVENTS[#EVENTS + 1] = "start"; return end
  b.prodPause = why
  EVENTS[#EVENTS + 1] = "wait:" .. tostring(why)
end
-- Luca on a standing order at a bench, a batch in hand, chained batches (PickNext always has a line). o.hunger (75);
-- o.food: "crate" (a crate of stew in the crew's storage, default), "bag", "none"; o.miss: MaybeStart misses the food this
-- many times first; o.ticks (9); o.src / o.src76 mutated files
local function bench(o)
  o = o or {}
  boot({src = o.src, src76 = o.src76})
  EVENTS = {}
  local b, z = npc("Luca", {program = {name = "NPCWork"}, prodAuto = true})
  npc("Savannah")
  b.needs.hunger = o.hunger or 75
  b.prodJob = {name = "Soup", finishHour = 1, left = 2}
  local opts = {}
  local kind = o.food or "crate"
  if kind == "crate" then
    local c = box({food("Base.Stew", 3000, -1.2)})
    BASE[1] = c
    opts.sq, opts.spot = square(5, 5, c)
  elseif kind == "bag" then z.inv:AddItem(food("Base.Stew", 3000, -1.2)) end
  local misses = o.miss or 0
  opts.reach = function() if misses > 0 then misses = misses - 1; return false end return true end
  for _ = 1, (o.ticks or 9) do workTick(z, opts) end
  return b, z, table.concat(EVENTS, " ")
end
do
  local b, _, ev = bench()
  expect("6 hunger 75, a batch in hand: the batch is finished first, then a meal, then the next batch (\"made ate start\")",
    ev:find("^made ate start") ~= nil and b.needs.hunger <= 5, ev)
  local b2, _, ev2 = bench({miss = 1})
  expect("6 MaybeStart misses the food once (its tile not loaded yet): no new batch, \"workeat\", then the meal, then the batch",
    ev2:find("^made wait:workeat ate start") ~= nil and b2.needs.hunger <= 5, ev2)
  expect("6 the console says it, once: \"hold: Luca hunger 75 (eats at 70): eats before the next batch\"",
    lastLine("hold: Luca") == "[EmpireCrewHunger] hold: Luca hunger 75 (eats at 70): eats before the next batch", lastLine("hold: Luca"))
  expect("6 the bench status while waiting: \"resting: eating before the next batch\" (76)",
    E.pauseStatus("workeat") == "resting: eating before the next batch" and select(2, E.pauseStatus("workeat")) == "resting"
    and E.pauseStatus("workdrink") == "resting: drinking before the next batch")
  local b3, _, ev3 = bench({food = "bag", miss = 1})
  expect("6 food in the bag: the same, eats from the bag before the next batch", ev3:find("^made wait:workeat ate start") ~= nil
    and b3.needs.hunger <= 5, ev3)
  local b4, _, ev4 = bench({hunger = 40, miss = 1})
  expect("6 hunger 40 (under the eat point): keeps working, no hold, no meal", ev4 == "made start made start made start",
    ev4)
  local b5, _, ev5 = bench({food = "none", miss = 1})
  expect("6 no food anywhere (bag empty, storage empty): the next batch starts at once, no deadlock",
    ev5 == "made start made start made start" and b5.prodPause == nil, ev5)
  local v = E.handsOff(PLAYER)
  expect("6 ... and Hands off says it: \"No food for the crew in storage\" first",
    v.needs[1] and v.needs[1].text:find("No food for the crew in storage", 1, true) == 1, v.needs[1] and v.needs[1].text)
  local b6, z6, ev6 = bench({miss = 99, ticks = 6})
  expect("6 food out of reach: 3 waits at most, then the batch starts (\"made wait wait wait start\")",
    ev6 == "made wait:workeat wait:workeat wait:workeat start", ev6)
  expect("6 ... and the console says why", (lastLine("hold: Luca") or ""):find("no meal came of the wait (out of reach?), starts the next batch", 1, true) ~= nil,
    lastLine("hold: Luca"))
  b6.prodJob = false
  local again = BanditsNPC.Production.PickNext(z6, b6)
  expect("6 ... and in that game hour no new wait", again ~= nil)
  GAMEHOURS = GAMEHOURS + 1
  local r7, w7 = BanditsNPC.Production.PickNext(z6, b6)
  expect("6 ... a game hour on: waits for a meal again", r7 == nil and w7 == "workeat", tostring(w7))
  -- never mid-batch, never another job (63_CrewAutoJobs asks PickNext for members it moved), never a stranger
  local b8, z8 = bench({ticks = 0})
  expect("6 a batch in hand: never held (PickNext asked mid-batch gives the line)", BanditsNPC.Production.PickNext(z8, b8) ~= nil)
  b8.prodJob = false; b8.program = {name = "NPCFish"}
  expect("6 on another job (fishing): never held", BanditsNPC.Production.PickNext(z8, b8) ~= nil)
  b8.program = {name = "NPCWork"}; b8.recruited = nil
  expect("6 not King's recruited crew: never held", BanditsNPC.Production.PickNext(z8, b8) ~= nil)
  b8.recruited = true
  local r9, w9 = BanditsNPC.Production.PickNext(z8, b8)
  expect("6 the same member, recruited, at the bench, no batch: held", r9 == nil and w9 == "workeat")
  -- thirst: NPC Crew's drink point (84_CrewThirst's model().crit), water in storage (its stock)
  local b10, z10 = bench({ticks = 0, hunger = 0})
  b10.prodJob, b10.needs.thirst = false, 75
  EmpireCrewThirst = {model = function() return {crit = 70} end,
    stock = function() return {litres = 12, read = true, endless = false} end}
  local r10, w10 = BanditsNPC.Production.PickNext(z10, b10)
  expect("6 thirst 75, water in storage: \"workdrink\", a drink before the next batch", r10 == nil and w10 == "workdrink", tostring(w10))
  H._hold()[b10.npcUid] = nil
  EmpireCrewThirst.stock = function() return {litres = 0, read = true, endless = false} end
  expect("6 thirst 75, no water at all: the batch starts", BanditsNPC.Production.PickNext(z10, b10) ~= nil)
  EmpireCrewThirst.stock = function() return {litres = 0, read = true, endless = true, endlessWhat = "taps"} end
  local r11, w11 = BanditsNPC.Production.PickNext(z10, b10)
  expect("6 thirst 75, the taps run: \"workdrink\"", r11 == nil and w11 == "workdrink")
  b10.needs.thirst = 60
  expect("6 thirst 60: the batch starts", BanditsNPC.Production.PickNext(z10, b10) ~= nil)
  EmpireCrewThirst = nil
end

-- =========================== L. mutations (the checks catch a broken file) ===========================
local function mutate(from, to, src)
  src = src or SRC
  local i = src:find(from, 1, true)
  assert(i, "mutation anchor missing: " .. from)
  return src:sub(1, i - 1) .. to .. src:sub(i + #from)
end
local function riseWith(src, mult)
  boot({src = src, mult = mult})
  local b, z = npc("Ann")
  for _ = 1, 12 do BanditsNPC.Needs.Update(z, 1) end
  return b.needs.hunger
end
expect("L the probes pass unmutated", near(riseWith(nil, 2.5), 70))
expect("L mutation: NeedsRateMult not divided out -> the 2.5 check fails",
  not near(riseWith(mutate("R.hunger = M.HOUR / (M.needsMult() * affinity(b))", "R.hunger = M.HOUR / affinity(b)"), 2.5), 70))
local function priorityWith(src, saved)
  boot({src = src})
  local b, z = npc("Priority", {needs = {hunger = 95, fatigue = 95, thirst = 0}})
  if saved then
    b.routineTask, b.program = {need = "fatigue", spotKey = "bed"}, {name = "NPCRoutine", stage = "Walk"}
    z.inv:AddItem(food("Base.CannedBeans", 560, -0.25))
    ZombiePrograms.NPCRoutine.Main(z)
  else BanditsNPC.Routine.MaybeStart(z) end
  return b.routineTask and b.routineTask.need
end
expect("L the starvation-priority probes pass unmutated", priorityWith(nil, false) == "hunger" and priorityWith(nil, true) == "hunger")
expect("L mutation: the starvation guardrail never opens -> fatigue wins",
  priorityWith(mutate("STARVE_FIRST = 85", "STARVE_FIRST = 101"), false) == "fatigue")
expect("L mutation: saved routines are not healed at entry -> fatigue remains",
  priorityWith(mutate("\"Main\", M.wrapRoutineMain)", "\"Main\", function(orig) return orig end)"), true) == "fatigue")
local function bagWith(src)
  boot({src = src})
  local b, z = npc("Cal")
  b.needs.hunger = 70
  z.inv:AddItem(food("Base.CannedBeans", 560, -0.25))
  local s = z.inv:AddItem(food("Base.Stew", 2000, -0.8))
  routine(z)
  return s, b
end
do local s = bagWith(); expect("L the bag probe passes unmutated", s.cont ~= nil and near(s.kcal, 1460)) end
do
  local s = bagWith(mutate("if kc then k.kcal = k.kcal + kc else k.none = true end", "k.none = true"))
  expect("L mutation: the eaten piece's calories not read -> the part check fails", not (s.cont ~= nil and near(s.kcal, 1460)))
end
do
  local s = bagWith(mutate("        local part = kc and partInBag(zombie, b, it, need - ate, kc) or nil", "        local part = nil"))
  expect("L mutation: no part eaten from the bag -> the stew-stays check fails", not (s.cont ~= nil and near(s.kcal, 1460)))
end
do
  boot({src = mutate("if h * (1 - p) > -CFG.CRUMB then return nil end", "")})
  local b, z = npc("Eve"); b.needs.hunger = 70
  local it = z.inv:AddItem(food("Base.Stew", 1105, -0.5))
  routine(z)
  expect("L mutation: no crumb rule -> the crumb check fails", it.cont ~= nil)
end
do
  boot({src = mutate("if not (h2 and h2 > h + 1e-6) then return nil end", "")})
  local b, z = npc("Fay"); b.needs.hunger = 70
  local it = z.inv:AddItem(food("Base.Stew", 2000, -0.8, {stuck = true}))
  routine(z)
  expect("L mutation: the shrink not checked -> the stuck-engine check fails", it.cont ~= nil)
end
do
  boot({src = mutate("if age >= 0 and age <= CFG.CREDIT_MS then amount = c.pts end", "amount = c.pts")})
  local b, z = npc("Kay"); b.needs.hunger = 35
  z.inv:AddItem(food("Base.Stew", 2000, -0.8))
  BanditsNPC.Routine.EatFromInventory(z); NOW = NOW + 2000; BanditsNPC.Needs.Reduce(z, "hunger", 100)
  expect("L mutation: the meal's points never expire -> the 2 s check fails", hungerReduced() ~= 100)
end
do
  boot({src = mutate("local function mine(b) return type(b) == \"table\" and b.recruited and", "local function mine(b) return type(b) == \"table\" and")})
  local b, z = npc("Ivy"); b.recruited = nil; b.needs.hunger = 70
  z.inv:AddItem(food("Base.CannedBeans", 560, -0.25))
  local s = z.inv:AddItem(food("Base.Stew", 2000, -0.8))
  routine(z)
  expect("L mutation: every follower fed by calories -> the recruited-only check fails", not near(s.kcal, 2000))
end
local function crateWith(src)
  boot({src = src})
  local b, z = npc("Lee"); b.needs.hunger = 70
  local c = box()
  c:AddItem(food("Base.CannedBeans", 560, -0.25, {left = 5}))
  local s = c:AddItem(food("Base.Stew", 2000, -0.8, {left = 1}))
  local sq, spot = square(10, 10, c)
  routine(z, sq, spot)
  return s, c
end
do local s, c = crateWith(); expect("L the crate probe passes unmutated", s.cont == c and near(s.kcal, 900)) end
do
  local s, c = crateWith(mutate("first = FR.EatsBefore(d, bestD) == true", "first = false"))
  expect("L mutation: the crate's next piece not in NPC Crew's order -> the stew check fails", not (s.cont == c and near(s.kcal, 900)))
end
local function emptyWith(src)
  boot({src = src})
  local b, z = npc("Ned"); b.needs.hunger = 70
  local sq, spot = square(12, 10, box())
  routine(z, sq, spot)
  return b
end
expect("L the empty-crate probe passes unmutated", emptyWith().needs.hunger == 70)
expect("L mutation: the empty crate's free 40 kept -> the no-credit check fails",
  emptyWith(mutate("if r1 == false and r2 == nil and noFoodAt(square) then", "if false then")).needs.hunger ~= 70)
do
  boot({src = mutate("if e.food then EMPTY[k] = nil; emptyN = math.max(0, emptyN - 1); return false end", "")})
  local b, z = npc("Ned"); b.needs.hunger = 70
  local c = box()
  local sq, spot = square(12, 10, c)
  routine(z, sq, spot)
  c:AddItem(food("Base.CannedBeans", 560, -0.25))
  NOW = NOW + 200000
  expect("L mutation: an empty spot never forgotten -> the food-put-in check fails", BanditsNPC.Routine.IsDeadFood(spot) == true)
end
local SRC76 = SRC2
do
  local function partBook(src76)
    boot({src76 = src76})
    local b, z = npc("Dee"); b.needs.hunger = 35
    z.inv:AddItem(food("Base.Stew", 2000, -0.8))
    routine(z)
    local bk2 = book()
    return bk2 and bk2.ate["Base.Stew"] == nil and near(bk2.kcal, 550)
  end
  expect("L the books probe passes unmutated", partBook() == true)
  expect("L mutation: a part booked as a whole item -> the books check fails",
    partBook(mutate("    if not noItem then\n", "    if true then\n", SRC76)) == false)
  expect("L mutation: calories not booked -> the books check fails",
    partBook(mutate("r.kcal = (tonumber(r.kcal) or 0) + kcal", "r.kcal = r.kcal", SRC76)) == false)
end
do
  local function avgWith(src76)
    boot({src76 = src76})
    local b = npc("Pam")
    E.noteAte(b, "Base.CannedBeans", nil, DAY - 1, 3300)
    md.EmpireCrewEconomy.days[tostring(DAY - 2)] = {ate = {["Base.CannedBeans"] = 3}, drank = 0, used = {}, made = {}, got = {}}
    return E.economy(7, true).food.avg
  end
  expect("L mutation: a day from before calories counted as 0 kcal -> the 3-meals check fails",
    not near(avgWith(mutate("if r.kcal ~= nil or sumOf(r.ate) == 0 then", "if true then", SRC76)), 3))
  local function cardWith(src76, kc)
    boot({src76 = src76})
    npc("Pam"); npc("Quin")
    BASE[1] = box({food("Base.Stew", kc, -3)})
    return E.handsOff(PLAYER).needs[1]
  end
  expect("L mutation: the card shown at any days -> the 6-days check fails",
    cardWith(mutate("if d < CFG.FOOD_CARD_DAYS then", "if true then", SRC76), 26400) ~= nil)
  local c = cardWith(mutate('tone = (d < CFG.FOOD_RED_DAYS) and "bad" or nil', "tone = nil", SRC76), 6120)
  expect("L mutation: never red -> the 1.4-days check fails", not (c and c.tone == "bad"))
end

-- 5's checks catch a broken 84 / 76 (sealed food, the counts, the console)
do
  local function left(o) local w = cans(o); return countIn(w.crate, "Base.TinnedBeans"), w end
  expect("L the sealed-food probes pass unmutated", left({opener = "base"}) == 0 and left({opener = "dull"}) == 3)
  expect("L mutation: the sealed no never turned yes -> the opener check fails",
    left({opener = "base", src = mutate('if M.canOpen(ftOf(item)) then return true, "ok" end', "")}) ~= 0)
  local jar = cans({items = {food("Base.CannedCarrots", 300, -0.15)}, src = mutate('if need == "hands" then return true end', "")})
  expect("L mutation: a jar needs a tool too -> the by-hand check fails", countIn(jar.crate, "Base.CannedCarrots") ~= 0)
  expect("L mutation: a dull knife counts -> the dull check fails", left({opener = "dull", src = mutate("return not dull", "return true")}) ~= 3)
  expect("L mutation: a broken opener counts -> the broken check fails",
    left({opener = "broken", src = mutate("if broken then return false end", "")}) ~= 3)
  expect("L mutation: the member's bag not asked -> the bag check fails",
    left({opener = "bag", src = mutate("if zombie and M.bagOpener(zombie) then return true end", "")}) ~= 0)
  cans({opener = "base", items = {food("Base.TinnedBeans", 1500, -0.8)}, src = mutate("if M.openNeeds(ftOf(it)) then return nil end", "")})
  expect("L mutation: a sealed tin cut in place -> the whole-tin check fails", #MULTS ~= 0)
  local _, w = left({opener = "base", hunger = 0, items = {food("Base.TinnedBeans", 400, -0.2)},
    src = mutate("if M.baseOpener() then return nil end", "")})
  expect("L mutation: tins counted shut with an opener there -> the no-can-line check fails", w.fd.cansShut ~= nil)
  cans({src76 = mutate("if not opens then yes = false; return end", "if false then yes = false; return end", SRC76)})
  expect("L mutation: 76 counts the sealed kinds with no opener -> the piece-count check fails", E.foodStock(true) ~= 0)
  local function todoWith(src76)
    cans({src76 = src76})
    local hit = cansTodo(E.handsOff(PLAYER))
    return hit and hit.text == CANS_TODO
  end
  expect("L the cans to-do probe passes unmutated", todoWith() == true)
  expect("L mutation: the to-do back to a status (\"3 cans: needs a can opener.\") -> the to-do check fails",
    not todoWith(mutate('local cans = cn and { text = M.cansTodo(cn), key = "cans",',
      'local cans = cn and { text = cn .. " cans: needs a can opener.", key = "cans",', SRC76)))
  expect("L mutation: the to-do inside the water block again -> the no-water-card check fails",
    not todoWith(mutate('if type(c.cans) == "table" then table.insert(v.needs, nAt, c.cans); nAt = nAt + 1 end', "", SRC76)
      :gsub('(if cw.need then table.insert%(v.needs, nAt, cw.need%))',
        'if type(c.cans) == "table" then table.insert(v.needs, nAt, c.cans) end\n            %1', 1)))
  local function lineWith(src76)
    cans({src76 = src76, hunger = 0, items = {food("Base.TinnedBeans", 400, -0.2), food("Base.Stew", 26400, -3)}})
    local c = E.foodCard(PLAYER)
    return c and c.line and c.line.value:find("1 sealed can not counted: no can opener)", 1, true) ~= nil
  end
  expect("L the food-line probe passes unmutated", lineWith() == true)
  expect("L mutation: the food line without the cans left out -> the food-line check fails",
    not lineWith(mutate('.. eat .. (cn and ("; " .. M.cansWords(cn)) or "") .. ")", tone = "text" }', '.. eat .. ")", tone = "text" }', SRC76)))
  local function twoMeals(src)
    cans({opener = "base", src = src})
    local b, z = CREW[1].b, CREW[1].z
    b.needs.hunger = 75
    local sq2, spot2 = square(6, 5, box({food("Base.Stew", 1200, -0.6)}))
    routine(z, sq2, spot2)
    return countLines("meal: Luca")
  end
  expect("L the one-line-an-hour probe passes unmutated", twoMeals() == 1)
  expect("L mutation: no hourly limit -> the one-meal-line check fails",
    twoMeals(mutate("if h ~= nil and SAID[k] == h then return false end", "")) ~= 1)
  local function midLine(src)
    cans({opener = "base", src = src})
    local b, z = CREW[1].b, CREW[1].z
    BanditsNPC.Routine.MidJob = function() return true end
    b.needs.hunger, b.program = 84, {name = "NPCWork"}
    GAMEHOURS = GAMEHOURS + 1
    BanditsNPC.Needs.Update(z, 0)
    return (lastLine("hungry: Luca") or ""):find("mid-job", 1, true) ~= nil
  end
  expect("L the hungry-line probe passes unmutated", midLine())
  expect("L mutation: the hungry line doesn't ask NPC Crew's MidJob -> the mid-batch check fails",
    not midLine(mutate("doing = mid and (", "doing = false and (")))
  SEALED_T, MARKS, OPENREC = {}, {}, {}
end

-- 6's checks catch a broken hold
do
  local function ev(o) local _, _, e = bench(o); return e end
  expect("L the hold probes pass unmutated", ev({miss = 1}):find("^made wait:workeat ate start") ~= nil
    and ev({food = "none"}) == "made start made start made start" and ev({hunger = 40}) == "made start made start made start"
    and ev({miss = 99, ticks = 6}) == "made wait:workeat wait:workeat wait:workeat start")
  expect("L mutation: no hold (PickNext unwrapped in effect) -> the missed-meal check fails",
    ev({miss = 1, src = mutate("if ok and hold then return nil, why end", "")}):find("^made wait:workeat ate start") == nil)
  expect("L mutation: held with no food to eat -> the no-deadlock check fails",
    ev({food = "none", src = mutate("if hungerOf(b) >= at and M.foodFor(zombie) then", "if hungerOf(b) >= at then")})
      ~= "made start made start made start")
  expect("L mutation: held from hunger 40 -> the keeps-working check fails",
    ev({hunger = 40, miss = 1, src = mutate("if hungerOf(b) >= at and", "if hungerOf(b) >= 40 and")}) ~= "made start made start made start")
  expect("L mutation: the wait never ends -> the 3-waits check fails",
    ev({miss = 99, ticks = 6, src = mutate("if hold.n >= CFG.HOLD_PICKS then", "if false then")})
      ~= "made wait:workeat wait:workeat wait:workeat start")
  local function cooled(src)
    local b, z = bench({miss = 99, ticks = 6, src = src})
    b.prodJob = false
    return BanditsNPC.Production.PickNext(z, b) ~= nil
  end
  expect("L the cool-down probe passes unmutated", cooled() == true)
  expect("L mutation: no cool-down -> the same-hour check fails",
    cooled(mutate("if hr and hr >= hold.cool - CFG.COOL_H and hr < hold.cool then return false end", "")) == false)
  local function other(src)
    local b, z = bench({ticks = 0, src = src})
    b.prodJob, b.program = false, {name = "NPCFish"}
    local fish = BanditsNPC.Production.PickNext(z, b) ~= nil
    b.program, b.prodJob = {name = "NPCWork"}, {name = "Soup", finishHour = 1, left = 1}
    return fish and BanditsNPC.Production.PickNext(z, b) ~= nil
  end
  expect("L the other-job and mid-batch probe passes unmutated", other() == true)
  expect("L mutation: held on any job -> the fishing check fails",
    other(mutate('type(b.program) == "table" and b.program.name == "NPCWork") then return false end',
      'type(b.program) == "table") then return false end')) == false)
  expect("L mutation: held mid-batch -> the batch-in-hand check fails",
    other(mutate('if b.routineTask or (b.prodJob and b.prodJob ~= false) or type(b.prodDrop) == "string" then return false end', "")) == false)
end

realprint(n .. " checks, " .. fails .. " failed")
if fails > 0 then os.exit(1) end
