-- Mock test for 62_CrewReloader.lua (30 Nov 2026): the crew reloader's Guns of Marz lines and the ammo-box stock count.
-- NPC Crew is a stand-in built from the installed mod's own code (3.14.93.1): Production.Recipes.reloading is its eight
-- vanilla lines verbatim, PlanMax / PlanRowsMax (memo) / InvalidatePlanRows / RecipeByName / IsOptionalOutput /
-- OptionalOff are copies of shared/BanditsNPCProduction.lua, Editor.BuiltinRecipes snapshots the catalogue once like
-- shared/BanditsNPCEditorData.lua and its OnGameBoot handler (registered BEFORE this file loads, as the shared file is)
-- installs a copy of that snapshot, the way LoadRecipes + InstallRecipes do. StockOf is a stand-in that counts a fake
-- store (exact type only, like St.CountStock) plus the asking crew member's bag, with an "unsure" flag per type.
-- AMMO_BOXES / AMMO_CARTONS are NPC Crew's vanilla rows plus Guns of Marz rows (what 60_CrewAmmo adds at load).
-- Run: NODE_PATH=$HOME/node_modules node tests/chores/runner.js EmpireQoL/42/media/lua/client/62_CrewReloader.lua \
--          tests/chores/crewreloader_test.lua
local lines = {}
local realprint = print
function print(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end; lines[#lines + 1] = table.concat(t, " ") end
local function lastLine(pat) for i = #lines, 1, -1 do if lines[i]:find(pat, 1, true) then return lines[i] end end return nil end
local function countLines(pat) local k = 0; for i = 1, #lines do if lines[i]:find(pat, 1, true) then k = k + 1 end end return k end
local n, fails = 0, 0
local function expect(name, c) n = n + 1; if c then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name) end end
local mp = false
function isClient() return mp end

-- ---- events ----
local handlers = {}
Events = setmetatable({}, {__index = function(t, k)
  local ev = {Add = function(f) handlers[k] = handlers[k] or {}; handlers[k][#handlers[k] + 1] = f end}
  rawset(t, k, ev); return ev end})
local function fire(ev) for _, f in ipairs(handlers[ev] or {}) do f() end end

-- ---- item scripts: every Guns of Marz standard round except 9x39 and .45-70 (not in this game) ----
local SCRIPTS = {}
for _, ft in ipairs({"SWMG.9x19_Bullet", "SWMG.38_Bullet", "SWMG.45_Bullet", "SWMG.44_Bullet", "SWMG.357_Bullet",
  "SWMG.50_Bullet", "SWMG.12Gauge_Shell_Buckshot", "SWMG.12Gauge_Shell_Slug", "SWMG.556x45_Bullet", "SWMG.223_Bullet",
  "SWMG.762x39_Bullet", "SWMG.545x39_Bullet", "SWMG.3030_Bullet", "SWMG.762x51_Bullet", "SWMG.308_Bullet",
  "SWMG.3006_Bullet", "SWMG.762x54_Bullet", "Base.Bullets9mm", "Base.GunPowder", "Base.ScrapMetal", "Base.SmallSheetMetal"}) do
  SCRIPTS[ft] = true
end
local findThrows = false
function getScriptManager() return {FindItem = function(_, ft) if findThrows then error("boom") end return SCRIPTS[ft] and {ft = ft} or nil end} end

-- ---- NPC Crew stand-in ----
local function rcopy(v) if type(v) ~= "table" then return v end local c = {}; for k, x in pairs(v) do c[k] = rcopy(x) end; return c end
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
local STORE, BAG, UNSURE = {}, {}, {}
local stockCalls = 0
local function rawStockOf(site, ft, zombie)   -- exact type only, like St.CountStock + CarriedFree
  stockCalls = stockCalls + 1
  if ft == "THROW" then error("count failed") end
  local have = STORE[ft] or 0
  if zombie then have = have + (BAG[ft] or 0) end
  local u = UNSURE[ft] and true or false
  return have, u, u and ("unloaded:" .. ft) or nil
end
local function newCrew()
  local cooking = {}
  for i = 1, 19 do cooking[i] = {name = "Cook " .. i, inputs = {}, output = "Base.StewBowl", outCount = 1, time = 1} end
  local Pr = {Recipes = {reloading = vanillaReloading(), cooking = cooking}, PLAN_MAX = 6, BOIL = "__boil",
    _optOn = {["NPCCrew.BearPacks"] = false, ["SWMG.38_Bullet"] = "npccrew-own"}, StockOf = rawStockOf}
  local planRowsMax
  function Pr.PlanMax(st)
    local k = #(Pr.Recipes[st] or {})
    if st == "cooking" and Pr.BOIL then k = k + 1 end
    return (k > Pr.PLAN_MAX) and k or Pr.PLAN_MAX
  end
  function Pr.PlanRowsMax()
    if planRowsMax then return planRowsMax end
    local m = Pr.PLAN_MAX
    for st in pairs(Pr.Recipes or {}) do local k = Pr.PlanMax(st); if k > m then m = k end end
    planRowsMax = m; return m
  end
  function Pr.InvalidatePlanRows() planRowsMax = nil end
  function Pr.RecipeByName(st, name)
    if not (st and name) then return nil end
    for _, r in ipairs(Pr.Recipes[st] or {}) do if r.name == name then return r end end
    return nil
  end
  function Pr.IsOptionalOutput(ft) return type(ft) == "string" and Pr._optOn[ft] ~= nil end
  function Pr.OptionalOff(st, name, output) if type(output) == "string" and Pr._optOn[output] == false then return true end return false end
  local E = {}
  function E.BuiltinRecipes()
    if E._builtin == nil and type(Pr.Recipes) == "table" then E._builtin = rcopy(Pr.Recipes) end
    return E._builtin or {}
  end
  function E.InstallRecipes(recipes) Pr.Recipes = recipes; if Pr.InvalidatePlanRows then Pr.InvalidatePlanRows() end; return true end
  BanditsNPC = {Production = Pr, Editor = E,
    AMMO_BOXES = {["Base.Bullets9mmBox"] = {round = "Base.Bullets9mm", count = 50}, ["Base.ShotgunShellsBox"] = {round = "Base.ShotgunShells", count = 25},
      ["MarzGuns.9x19_Box"] = {round = "SWMG.9x19_Bullet", count = 50}, ["MarzGuns.556x45_Box"] = {round = "SWMG.556x45_Bullet", count = 20},
      ["MarzGuns.556x45_Box_HollowPoint"] = {round = "SWMG.556x45_Bullet_HollowPoint", count = 20}},
    AMMO_CARTONS = {["Base.Bullets9mmCarton"] = "Base.Bullets9mmBox", ["MarzGuns.9x19_Carton"] = "MarzGuns.9x19_Box",
      ["MarzGuns.556x45_Carton"] = "MarzGuns.556x45_Box"}}
  -- EditorData is a shared file: its OnGameBoot handler is registered before any client file loads
  Events.OnGameBoot.Add(function() local b = E.BuiltinRecipes(); E.InstallRecipes(rcopy(b)) end)
  return Pr, E
end
local function fresh() handlers = {}; EmpireCrewReloader = nil; STORE, BAG, UNSURE = {}, {}, {}; return newCrew() end

local function names(list) local t = {}; for i, r in ipairs(list) do t[i] = r.name end; return t end
local function byName(list, nm) for _, r in ipairs(list) do if r.name == nm then return r end end return nil end
local function sameRecipe(a, b)
  if not (a and b) then return false end
  if a.outCount ~= b.outCount or a.time ~= b.time or (a.minTier or 1) ~= (b.minTier or 1) then return false end
  for k, v in pairs(a.inputs) do if b.inputs[k] ~= v then return false end end
  for k, v in pairs(b.inputs) do if a.inputs[k] ~= v then return false end end
  return true
end

-- =========================== A. the lines ===========================
local Pr, E = fresh()
local site = {x = 100, y = 100}
local brain = {prodPlan = {{name = "9x19mm (Marz)", target = 300}, {name = ".45 ACP", target = 40}, {name = "9x39mm (Marz)", target = 100}}}
local savedPlan = brain.prodPlan
local savedLine = brain.prodPlan[1]
expect("A before: a saved Guns of Marz plan line resolves to nothing", Pr.RecipeByName("reloading", "9x19mm (Marz)") == nil)
local vanillaObjs = {}
for i, r in ipairs(Pr.Recipes.reloading) do vanillaObjs[i] = r end
expect("A PlanRowsMax primed before load (memo of 20: cooking 19 + boil)", Pr.PlanRowsMax() == 20)

assert(load(SRC, "62_CrewReloader"))()
local list = Pr.Recipes.reloading
expect("A 17 lines added (19 calibres, 9x39 and .45-70 not in this game)", EmpireCrewReloader.added == 17 and #list == 25)
expect("A one quiet load line", countLines("[EmpireQoL] Crew reloader: ") == 1
  and lastLine("[EmpireQoL] Crew reloader: added 17 Guns of Marz lines to the reloader (2 not in this game, 0 already there); ammo boxes, cartons and crates count toward standing orders") ~= nil)
local vanillaKept = true
for i = 1, 8 do if list[i] ~= vanillaObjs[i] then vanillaKept = false end end
expect("A the 8 vanilla lines stay first, the same tables", vanillaKept and list[1].name == "9mm Rounds" and list[8].name == "Bulk Shotgun")
local okOut, okLen, seen, dup = true, true, {}, false
for i = 9, #list do
  local r = list[i]
  if not SCRIPTS[r.output] or r.output:sub(1, 5) ~= "SWMG." then okOut = false end
  if #r.name > 30 then okLen = false end
end
for _, r in ipairs(list) do if seen[r.name] then dup = true end; seen[r.name] = true end
expect("A every added line makes a round that exists, from SWMG", okOut)
expect("A names 30 characters or fewer, all distinct (vanilla included)", okLen and not dup)
expect("A the missing rounds have no line", byName(list, "9x39mm (Marz)") == nil and byName(list, ".45-70 Government (Marz)") == nil)
local van = vanillaReloading()
expect("A same-calibre lines cost and tier exactly like vanilla",
  sameRecipe(byName(list, "9x19mm (Marz)"), van[1]) and sameRecipe(byName(list, ".38 Special (Marz)"), van[2])
  and sameRecipe(byName(list, ".45 ACP (Marz)"), van[3]) and sameRecipe(byName(list, ".44 Magnum (Marz)"), van[4])
  and sameRecipe(byName(list, "12ga Buckshot (Marz)"), van[5]) and sameRecipe(byName(list, ".357 Magnum (Marz)"), van[6]))
local r556, r308, r50 = byName(list, "5.56x45mm (Marz)"), byName(list, ".308 Winchester (Marz)"), byName(list, ".50 AE (Marz)")
expect("A rifle rounds tier 2 (powder 2 + scrap), big rifle tier 3 (powder 3 + sheet)",
  r556.minTier == 2 and r556.inputs["Base.GunPowder"] == 2 and r556.inputs["Base.ScrapMetal"] == 1 and r556.output == "SWMG.556x45_Bullet"
  and r308.minTier == 3 and r308.inputs["Base.GunPowder"] == 3 and r308.inputs["Base.SmallSheetMetal"] == 1 and r308.time == 1.5)
expect("A .50 AE is a tier-2 pistol line", r50.minTier == 2 and r50.output == "SWMG.50_Bullet" and r50.outCount == 5)
local onlyKnown = true
for i = 9, #list do for k in pairs(list[i].inputs) do
  if k ~= "Base.GunPowder" and k ~= "Base.ScrapMetal" and k ~= "Base.SmallSheetMetal" then onlyKnown = false end end end
expect("A inputs are only gunpowder and scrap / sheet metal", onlyKnown)
expect("A recipe tables are fresh copies (editing one leaves the template alone)", (function()
  local r = byName(list, "9x19mm (Marz)"); r.outCount = 99
  local ok = EmpireCrewReloader.LINES[1].n == 10; r.outCount = 10; return ok end)())

-- caches and indexes
expect("A PlanMax counts the new lines (25) and PlanRowsMax's memo was cleared (25, not 20)",
  Pr.PlanMax("reloading") == 25 and Pr.PlanRowsMax() == 25)
expect("A RecipeByName finds the new lines", Pr.RecipeByName("reloading", "7.62x51mm (Marz)") ~= nil
  and Pr.RecipeByName("reloading", "7.62x51mm (Marz)").output == "SWMG.762x51_Bullet")
expect("A NPC Crew's optional-output answer: on for present rounds, off for missing, its own rows left alone",
  Pr.IsOptionalOutput("SWMG.9x19_Bullet") and Pr._optOn["SWMG.9x19_Bullet"] == true and Pr._optOn["SWMG.9x39_Bullet"] == false
  and Pr.OptionalOff("reloading", nil, "SWMG.4570_Bullet") == true and Pr.OptionalOff("reloading", nil, "SWMG.9x19_Bullet") == false
  and Pr._optOn["NPCCrew.BearPacks"] == false and Pr._optOn["SWMG.38_Bullet"] == "npccrew-own")
expect("A a saved plan line now resolves; the plan itself is untouched", Pr.RecipeByName("reloading", savedLine.name).output == "SWMG.9x19_Bullet"
  and brain.prodPlan == savedPlan and #brain.prodPlan == 3 and brain.prodPlan[1] == savedLine and savedLine.target == 300
  and brain.prodPlan[3].name == "9x39mm (Marz)")
expect("A a saved line for a round not in this game stays in the plan, dormant", Pr.RecipeByName("reloading", "9x39mm (Marz)") == nil
  and brain.prodPlan[3].target == 100)

-- second load: nothing doubles
local stock1 = nil
STORE = {["SWMG.9x19_Bullet"] = 30, ["MarzGuns.9x19_Box"] = 3, ["MarzGuns.9x19_Carton"] = 1}
stock1 = Pr.StockOf(site, "SWMG.9x19_Bullet")
local wrap1 = Pr.StockOf
assert(load(SRC, "62_CrewReloader"))()
expect("B a second load keeps the same StockOf (no extra layer)", Pr.StockOf == wrap1)
expect("B a second load adds nothing (25 lines, no duplicate names)", #Pr.Recipes.reloading == 25 and EmpireCrewReloader.added == 0
  and lastLine("added 0 Guns of Marz lines to the reloader (2 not in this game, 17 already there)") ~= nil)
expect("B a second load does not wrap StockOf twice (boxes counted once)", Pr.StockOf(site, "SWMG.9x19_Bullet") == stock1 and stock1 == 780)
expect("B one game-start hook only", #(handlers.OnGameStart or {}) == 1)

-- the editor's snapshot at game boot holds the lines, and the installed copy too
fire("OnGameBoot")
local snap = E._builtin.reloading
expect("B the recipe editor's built-in snapshot (OnGameBoot) holds the 17 lines", #snap == 25 and byName(snap, ".30-06 Springfield (Marz)") ~= nil)
expect("B the installed catalogue (a copy) has them; plan lines resolve; PlanRowsMax right",
  Pr.Recipes.reloading ~= list and #Pr.Recipes.reloading == 25 and Pr.RecipeByName("reloading", savedLine.name) ~= nil and Pr.PlanRowsMax() == 25)
fire("OnGameStart")
expect("B game start: all lines present, nothing said", countLines("not in the reloader's list") == 0)
local live = Pr.Recipes.reloading
for i = #live, 1, -1 do if live[i].name == "12ga Slugs (Marz)" then table.remove(live, i) end end
fire("OnGameStart")
expect("B game start: a line removed in the recipe editor is said once", lastLine("1 of 17 Guns of Marz lines are not in the reloader's list") ~= nil)

-- =========================== C. stock: boxes and cartons count as rounds ===========================
STORE = {["SWMG.9x19_Bullet"] = 30, ["MarzGuns.9x19_Box"] = 3, ["MarzGuns.9x19_Carton"] = 1,
  ["Base.Bullets9mm"] = 5, ["Base.Bullets9mmBox"] = 2, ["Base.Bandage"] = 7, ["MarzGuns.556x45_Box_HollowPoint"] = 4}
local h, u, k = Pr.StockOf(site, "SWMG.9x19_Bullet")
expect("C 30 loose + 3 boxes x 50 + 1 carton x 12 x 50 = 780", h == 780 and u == false and k == nil)
expect("C vanilla 9mm boxes count too (5 + 2 x 50)", Pr.StockOf(site, "Base.Bullets9mm") == 105)
local c0 = stockCalls
expect("C a type with no box goes straight through, one count", Pr.StockOf(site, "Base.Bandage") == 7 and stockCalls - c0 == 1)
expect("C a box of a different load (hollow point) does not count for standard 5.56", Pr.StockOf(site, "SWMG.556x45_Bullet") == 0)
BAG = {["MarzGuns.9x19_Box"] = 1}
expect("C a box in the asking crafter's bag counts (zombie passed through)", Pr.StockOf(site, "SWMG.9x19_Bullet", {}) == 830)
BAG = {}
UNSURE = {["MarzGuns.9x19_Carton"] = true}
local h2, u2, k2 = Pr.StockOf(site, "SWMG.9x19_Bullet")
expect("C an unloaded crate while counting cartons makes the answer unsure, with its key", h2 == 780 and u2 == true and k2 == "unloaded:MarzGuns.9x19_Carton")
UNSURE = {["SWMG.9x19_Bullet"] = true, ["MarzGuns.9x19_Box"] = true}
local _, u3, k3 = Pr.StockOf(site, "SWMG.9x19_Bullet")
expect("C the round's own unsure key wins", u3 == true and k3 == "unloaded:SWMG.9x19_Bullet")
UNSURE = {}
-- 1 Dec 2026: Pack ammo packs cartons into crates (X_Carton -> X_Crate, 4 cartons); a crate counts as 4 x 12 boxes
SCRIPTS["MarzGuns.9x19_Crate"] = true
EmpireCrewReloader.refresh()
STORE["MarzGuns.9x19_Crate"] = 2
expect("C a crate counts as 4 cartons: 780 + 2 x 4 x 12 x 50 = 5580", Pr.StockOf(site, "SWMG.9x19_Bullet") == 5580)
STORE["Base.Bullets9mmCrate"] = 3
expect("C no crate type for a carton not named _Carton (vanilla 9mm unchanged)", Pr.StockOf(site, "Base.Bullets9mm") == 105)
SCRIPTS["MarzGuns.9x19_Crate"] = nil
EmpireCrewReloader.refresh()
expect("C a crate type this game doesn't have is never counted", Pr.StockOf(site, "SWMG.9x19_Bullet") == 780)
STORE["MarzGuns.9x19_Crate"], STORE["Base.Bullets9mmCrate"] = nil, nil
-- the standing order: PickNext crafts while have < target
local function wouldCraft(stockFn, target) local have = stockFn(site, "SWMG.9x19_Bullet"); return have < target end
expect("C standing order 'keep 500': full shelves of boxes stop the reloader (NPC Crew alone saw 30 and crafted)",
  wouldCraft(Pr.StockOf, 500) == false and wouldCraft(rawStockOf, 500) == true)
expect("C 'keep 1000' with 780 boxed still crafts", wouldCraft(Pr.StockOf, 1000) == true)
-- a count that throws: same as NPC Crew (the caller's pcall sees it), and the guard is reset
local okT = pcall(Pr.StockOf, site, "THROW")
expect("C NPC Crew's own error passes through for a type with no box", okT == false)
-- a pack count that fails is skipped, the rest still adds up
BanditsNPC.AMMO_BOXES["THROW"] = {round = "SWMG.9x19_Bullet", count = 1}
EmpireCrewReloader.refresh()
expect("C a box count that throws is skipped; the in-pack guard is reset", Pr.StockOf(site, "SWMG.9x19_Bullet") == 780
  and EmpireCrewReloader._inPack == false)
BanditsNPC.AMMO_BOXES["THROW"] = nil
EmpireCrewReloader.refresh()
-- box lookups are worked out once and forgotten at game start
BanditsNPC.AMMO_BOXES["MarzGuns.3006_Box"] = {round = "SWMG.3006_Bullet", count = 20}
STORE["MarzGuns.3006_Box"] = 2
expect("C box lookups are kept until the next game start, then read again", (function()
  local before = Pr.StockOf(site, "SWMG.3006_Bullet")   -- memo already empty: refresh above
  BanditsNPC.AMMO_BOXES["MarzGuns.3006_Box"] = nil
  local cached = Pr.StockOf(site, "SWMG.3006_Bullet")   -- still the memo
  fire("OnGameStart")
  local after = Pr.StockOf(site, "SWMG.3006_Bullet")
  return before == 40 and cached == 40 and after == 0 end)())
BanditsNPC.AMMO_BOXES = {["MarzGuns.3006_Box"] = {round = "SWMG.3006_Bullet", count = 20}}
expect("C replaced box tables are read afresh", Pr.StockOf(site, "SWMG.3006_Bullet") == 40)
expect("C the round lookup is memoised", (function() local a = EmpireCrewReloader.packsOf("SWMG.3006_Bullet")
  return a == EmpireCrewReloader.packsOf("SWMG.3006_Bullet") and EmpireCrewReloader.packsOf("Base.Bandage") == nil end)())
-- another mod wraps StockOf on top, then this file loads again: still one count per box
BanditsNPC.AMMO_BOXES = {["MarzGuns.9x19_Box"] = {round = "SWMG.9x19_Bullet", count = 50}}
BanditsNPC.AMMO_CARTONS = {["MarzGuns.9x19_Carton"] = "MarzGuns.9x19_Box"}
local ours = Pr.StockOf
Pr.StockOf = function(s, ft, z) return ours(s, ft, z) end
assert(load(SRC, "62_CrewReloader"))()
expect("C reloaded under another mod's wrapper: boxes still counted once", Pr.StockOf(site, "SWMG.9x19_Bullet") == 780)

-- =========================== D. other situations ===========================
-- multiplayer client: no lines (the server's list rules), the read-only stock count still helps
mp = true
Pr = fresh()
assert(load(SRC, "62_CrewReloader"))()
expect("D multiplayer: no lines added, said once", #Pr.Recipes.reloading == 8 and EmpireCrewReloader.added == nil
  and lastLine("[EmpireQoL] Crew reloader: multiplayer: the server's recipe list rules, no lines added") ~= nil
  and Pr._optOn["SWMG.9x19_Bullet"] == nil)
STORE = {["SWMG.9x19_Bullet"] = 30, ["MarzGuns.9x19_Box"] = 3}
expect("D multiplayer: boxes still count toward a standing order", Pr.StockOf(site, "SWMG.9x19_Bullet") == 180)
mp = false
-- the editor already took its snapshot: add nothing (a line added now would be saved as an own recipe and come back twice)
Pr, E = fresh()
E.BuiltinRecipes()
assert(load(SRC, "62_CrewReloader"))()
expect("D snapshot already taken: no lines, said why", #Pr.Recipes.reloading == 8
  and lastLine("recipe catalogue was already taken") ~= nil)
-- without Guns of Marz: nothing added, a saved plan line stays dormant, vanilla untouched
Pr = fresh()
local keep = SCRIPTS; SCRIPTS = {["Base.Bullets9mm"] = true}
local plan2 = {{name = "5.56x45mm (Marz)", target = 200}}
assert(load(SRC, "62_CrewReloader"))()
expect("D without Guns of Marz: no lines, all 19 off, plan line kept as it was", #Pr.Recipes.reloading == 8 and EmpireCrewReloader.added == 0
  and Pr._optOn["SWMG.556x45_Bullet"] == false and Pr.OptionalOff("reloading", nil, "SWMG.556x45_Bullet") == true
  and plan2[1].name == "5.56x45mm (Marz)" and plan2[1].target == 200 and Pr.RecipeByName("reloading", "5.56x45mm (Marz)") == nil
  and lastLine("added 0 Guns of Marz lines to the reloader (19 not in this game, 0 already there)") ~= nil)
SCRIPTS = keep
-- FindItem throws: fail closed (no line)
Pr = fresh()
findThrows = true
assert(load(SRC, "62_CrewReloader"))()
expect("D FindItem throwing adds no line and does not stop the load", #Pr.Recipes.reloading == 8 and EmpireCrewReloader.added == 0)
findThrows = false
-- NPC Crew missing
handlers = {}; EmpireCrewReloader = nil; BanditsNPC = nil
local okLoad = pcall(function() assert(load(SRC, "62_CrewReloader"))() end)
expect("D without NPC Crew: loads quietly", okLoad and lastLine("[EmpireQoL] Crew reloader: NPC Crew isn't running") ~= nil)
-- a crew mod without a reloader list or without StockOf
Pr = fresh(); Pr.Recipes.reloading = nil; Pr.StockOf = nil
local okLoad2 = pcall(function() assert(load(SRC, "62_CrewReloader"))() end)
expect("D no reloader list and no StockOf: loads, changes nothing", okLoad2 and Pr.Recipes.reloading == nil and Pr.StockOf == nil
  and lastLine("NPC Crew has no reloader recipe list") ~= nil)
expect("D no table.sort, no next() in the file", not SRC:find("table.sort", 1, true) and not SRC:find("next(", 1, true))

realprint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then os.exit(1) end
