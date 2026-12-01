-- Mock test for the crew's "stuck" statuses, tool to-dos and help-up (1 Dec 2026): 76_CrewEconomy.lua statusOf /
-- toolTodos, 83_CrewHelpUp.lua, and 80_CrewPlanner.lua's tool to-do lines.
-- King: the crew window said "working" for members who were stuck; a downed member was never helped up; worn-out tools
-- went unnoticed. "i want to be as hands off as possible", "dont make up shit".
-- NPC Crew is a stand-in with the installed mod's signatures (3.14.93.1): Squad.Collect -> {brain, zombie, away, name}
-- (shared/BanditsNPCSquad.lua:56), Production.MissingTool / KeyName / KeyTypes / CrateOf / BodyOf / RecipeByName /
-- StockOf / LineIssue and the _dropNoSpot / _dropUnreach marks (shared/BanditsNPCProduction.lua), Haul.FindSite,
-- Fishing / Farm / Livestock.StatusOf (key, text), brain.forestSaid, Combat.HelpUp (client/BanditsNPCCombat.lua:161:
-- needs brain.downed, clears it), Persistence.DyingWait / RestoreOpen / Reconciled / Unstuck (client/
-- BanditsNPCPersistence.lua), MayCommand, AutoUnstuck.IsOn, HudPaint.isSquad. The cell's zombie list is a Java-like list.
-- Run: NODE_PATH=$HOME/node_modules node tests/chores/runner.js EmpireQoL/42/media/lua/client/76_CrewEconomy.lua \
--        tests/chores/crewstuck_test.lua EmpireQoL/42/media/lua/client/83_CrewHelpUp.lua \
--        EmpireQoL/42/media/lua/client/80_CrewPlanner.lua
local SRC76, SRC83, SRC80 = SRC, SRC2, SRC3
local realprint = print
local lines = {}
function print(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end; lines[#lines + 1] = table.concat(t, " ") end
local function logCount(s) local c = 0; for _, l in ipairs(lines) do if l:find(s, 1, true) then c = c + 1 end end return c end
local function logLast(s) for i = #lines, 1, -1 do if lines[i]:find(s, 1, true) then return lines[i] end end return nil end
local n, fails = 0, 0
local MUTE = false
local function expect(name, c, detail)
  n = n + 1
  if c then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name .. (detail ~= nil and (" -- " .. tostring(detail)) or "")) end
end
local function chk(name, c, detail)
  c = c and true or false
  if not MUTE then expect(name, c, detail) end
  return c
end

-- ---- engine stand-ins ----
function isClient() return false end
local NOW = 100000
function getTimestampMs() return NOW end
function getGameTime() return {getWorldAgeHours = function() return 100 end, getTimeOfDay = function() return 10 end} end
function getScriptManager() return {FindItem = function() return nil end} end
local md = {}
ModData = {getOrCreate = function(k) md[k] = md[k] or {}; return md[k] end, get = function(k) return md[k] end,
  exists = function(k) return md[k] ~= nil end}
Events = setmetatable({}, {__index = function(t, k) local ev = {Add = function() end}; rawset(t, k, ev); return ev end})
local function jlist(t) return {size = function() return #t end, get = function(_, i) return t[i + 1] end} end

local PL = {x = 0, y = 0, asleep = false, car = nil}
local PLAYER = {getX = function() return PL.x end, getY = function() return PL.y end, isAsleep = function() return PL.asleep end,
  getVehicle = function() return PL.car end, isDead = function() return false end, getPlayerNum = function() return 0 end}
function getSpecificPlayer() return PLAYER end
local ZOMBIES = {}
function getCell() return {getZombieList = function() return jlist(ZOMBIES) end} end
local function zed(x, y, brain, bandit)
  return {x = x, y = y, brain = brain, getX = function(s) return s.x end, getY = function(s) return s.y end,
    isAlive = function() return true end, getVariableBoolean = function(_, k) return k == "Bandit" and bandit == true end}
end
BanditBrain = {Get = function(o) return type(o) == "table" and o.brain or nil end, Update = function() end}

-- ---- NPC Crew stand-in ----
local CREW, HELPED, UNSTUCK, STOCK, RECIPES, SITE, AU_ON
local NAMES = {["Base.Saw"] = "Saw", ["Base.Hammer;Base.BallPeenHammer"] = "Hammer", ["Base.Axe"] = "Axe",
  ["Base.Tongs"] = "Tongs"}
local TYPES = {["Base.Saw"] = {"Base.Saw"}, ["Base.Hammer;Base.BallPeenHammer"] = {"Base.Hammer", "Base.BallPeenHammer"},
  ["Base.Tongs"] = {"Base.Tongs"}}
local P = {_dropNoSpot = {}, _dropUnreach = {}}
function P.GetStationType(b) return b.st end
function P.CrateOf(b) return b.crate, b.crate and "ok" or "none" end
function P.BodyOf(b) return b.body end
-- Production.lua:4121: the first of the recipe's tools that ToolFor finds neither on the body nor in the crate
function P.MissingTool(body, crate, recipe)
  if not (recipe and type(recipe.tools) == "table") then return nil end
  for _, key in ipairs(recipe.tools) do
    local has = (body and body.tools and body.tools[key]) or (crate and crate.tools and crate.tools[key])
    if not has then return key end
  end
  return nil
end
function P.KeyName(key) return NAMES[key] or key end
function P.KeyTypes(key) return TYPES[key] or {key} end
function P.RecipeByName(st, name) for _, r in ipairs(RECIPES[st] or {}) do if r.name == name then return r end end return nil end
function P.StockOf(site, ft) return STOCK[ft] or 0, false end
-- Production.lua:7996: tier, then notool, then nomats
function P.LineIssue(b, r)
  if P.MissingTool(P.BodyOf(b), P.CrateOf(b), r) then return "notool" end
  return nil
end
local FISH, FARM, HERD = {}, {}, {}
BanditsNPC = {
  Production = P,
  -- Storage.lua:6233: pieces of one type in a box that Storage.UsableTool (:5881) passes (not broken, not favourite)
  Storage = {CountUsableTypeIn = function(c, ft)
    local k = 0
    for _, it in ipairs(c.items or {}) do if it.ft == ft and not it.broken then k = k + 1 end end
    return k end},
  Haul = {FindSite = function() return SITE end},
  Squad = {Collect = function()
    local out = {}
    for _, c in ipairs(CREW) do out[#out + 1] = {brain = c.b, zombie = c.z, away = c.z == nil, name = c.b.fullname} end
    return out end},
  Fishing = {StatusOf = function(b) return FISH[b.npcUid] or "cast", "" end},
  Farm = {StatusOf = function(b) return FARM[b.npcUid] or "water", "" end},
  Livestock = {StatusOf = function(b) return HERD[b.npcUid] or "walk", "" end},
  Combat = {HelpUp = function(zz)
    local b = zz.brain
    if not (b and b.downed) then return false end
    b.downed = false
    HELPED[#HELPED + 1] = b.npcUid
    return true end},
  Persistence = {DyingWait = function() return false end, RestoreOpen = function(uid) return uid == "busy" end,
    Reconciled = function(zz) return zz.brain.bagOk ~= false end,
    Unstuck = function(uid) UNSTUCK[#UNSTUCK + 1] = uid; return true, "downed" end},
  MayCommand = function() return true end,
  AutoUnstuck = {IsOn = function() return AU_ON end},
  HudPaint = {isSquad = function(b) return b.squad == true end},
  AtBase = function() return false end,
  BeaconRegistry = {KeyFor = function() return nil end},
}
local HORDE, IN_BASE, IDX, AUTO = nil, true, nil, true
EmpireHordeNight = {state = function() return {active = HORDE} end}
EmpireBases = {inBase = function() return IN_BASE end}
EmpireBaseCache = {peek = function() return IDX end}
EmpireCrewJobs = {isAuto = function() return AUTO end, assignOne = function() return true end,
  pickBench = function() return nil end, OPEN = {}}
EmpireCrewRestock = {TOOL_KINDS = {rod = {ok = function() return true end, fits = function(a, it) return it.rod == true end}}}
local W = {PAUSE = {workoff = {word = "work days off"}}, NPC_WORD = {}}

local function member(uid, name, fields, at)
  local b = {npcUid = uid, fullname = name, recruited = true}
  for k, v in pairs(fields or {}) do b[k] = v end
  local zz = (at ~= false) and zed((at or {})[1] or 50, (at or {})[2] or 50, b, true) or nil
  return {b = b, z = zz}
end

local function reset()
  CREW, HELPED, UNSTUCK, ZOMBIES, lines = {}, {}, {}, {}, {}
  STOCK, SITE, AU_ON = {}, {x = 1, y = 1, z = 0}, false
  HORDE, IN_BASE, AUTO = nil, true, true
  IDX = {byType = {}, containers = {}, builtMs = 1}
  FISH, FARM, HERD = {}, {}, {}
  P._dropNoSpot, P._dropUnreach = {}, {}
  PL.x, PL.y, PL.asleep, PL.car = 0, 0, false, nil
  RECIPES = {carpentry = {
    {name = "Plank", output = "Base.Plank", inputs = {["Base.Log"] = 1}, tools = {"Base.Saw"}},
    {name = "Nails", output = "Base.Nails", inputs = {["Base.ScrapMetal"] = 1}, tools = {"Base.Hammer;Base.BallPeenHammer"}},
  }}
end

local E, H, PLN
local function load(s76, s83, s80)
  EmpireCrewEconomy, EmpireCrewHelpUp, EmpireCrewPlanner = nil, nil, nil
  local f, err = load and _G.load(s76, "76") ; if not f then error(err) end; f()
  E = EmpireCrewEconomy
  f, err = _G.load(s83, "83"); if not f then error(err) end; f()
  H = EmpireCrewHelpUp
  f, err = _G.load(s80, "80"); if not f then error(err) end; f()
  PLN = EmpireCrewPlanner
end

local function st(c, prog, raw, stn)
  local row = {uid = c.b.npcUid, name = c.b.fullname, job = "the job", bench = true}
  E.statusOf(row, c.b, c.z, prog, raw or prog, stn, nil, false, W)
  return row
end

-- ---------- scenarios (each returns true when all its checks pass) ----------
local S = {}

-- every NPC Crew pause code has our words; an unknown one never reads "working"
function S.pauseCodes()
  reset()
  local ok = true
  local want = {sunk = "needs", nopower = "needs", tier = "needs", nostation = "needs", cratefgn = "needs", unknown = "needs",
    recipes = "needs", busy = "working", nomats = "needs", noplan = "needs", cratego = "needs", unreach = "needs",
    unsure = "needs", nosite = "needs", norecipe = "needs", done = "done", workdone = "done"}
  for code, kind in pairs(want) do
    local c = member("p" .. code, "Pat", {prodPause = code, st = "carpentry"})
    local r = st(c, "NPCWork", nil, "carpentry")
    ok = chk("pause " .. code .. " -> " .. kind, r.kind == kind and (code == "busy" or not r.status:find("^working: at the bench")), r.status) and ok
  end
  local c = member("odd", "Odd", {prodPause = "zzfuture", st = "carpentry"})
  local r = st(c, "NPCWork", nil, "carpentry")
  ok = chk("unknown code: paused: <code>, needs you", r.status == "paused: zzfuture" and r.kind == "needs", r.status) and ok
  c = member("ns", "Nora", {prodPause = "nostation", st = "carpentry"})
  r = st(c, "NPCWork", nil, "carpentry")
  ok = chk("bench gone: Find a bench button", r.fix and r.fix.key == "bench", r.fix and r.fix.key) and ok
  return ok
end

-- a tool: the batch in hand waits for one, or "no materials" hides it; storage decides who acts
function S.tools()
  reset()
  local ok = true
  -- the batch in hand (no finishHour) misses the saw, storage has none
  local c = member("t1", "Ann Lee", {program = {name = "NPCWork"}, st = "carpentry", crate = {tools = {}}, body = {tools = {}},
    prodJob = {name = "Plank", inputs = {["Base.Log"] = 1}, tools = {"Base.Saw"}}})
  CREW = {c}
  local r = st(c, "NPCWork", nil, "carpentry")
  ok = chk("batch without its tool: needs you: no saw", r.status == "needs you: no saw" and r.kind == "needs", r.status) and ok
  local todos = E.toolTodos()
  ok = chk("to-do: Craft or find a saw for Ann Lee", #todos == 1 and todos[1].text == "Craft or find a saw for Ann Lee",
    todos[1] and todos[1].text) and ok
  -- a batch under way (finishHour) is working, whatever its tools
  c.b.prodJob.finishHour = 12
  r = st(c, "NPCWork", nil, "carpentry")
  ok = chk("batch under way: working", r.kind == "working" and r.status == "working: Plank", r.status) and ok
  c.b.prodJob.finishHour = nil
  -- only a broken saw in storage: 69 won't move it (UsableTool), so it is still "no saw" and a to-do
  local box = {items = {{ft = "Base.Saw", broken = true}}}
  IDX.byType["Base.Saw"] = {count = 1, containers = {box}}
  r = st(c, "NPCWork", nil, "carpentry")
  ok = chk("only a broken saw in storage: needs you: no saw", r.status == "needs you: no saw", r.status) and ok
  todos = E.toolTodos()
  ok = chk("broken saw in storage: craft-or-find to-do", todos[1] and todos[1].text == "Craft or find a saw for Ann Lee",
    todos[1] and todos[1].text) and ok
  -- a good saw in storage and auto jobs are on: 69's hourly pass brings it, no to-do
  box.items[2] = {ft = "Base.Saw"}
  IDX.byType["Base.Saw"].count = 2
  r = st(c, "NPCWork", nil, "carpentry")
  ok = chk("saw in storage, auto on: waiting for the hourly restock", r.kind == "working"
    and r.status == "waiting: the hourly restock brings a saw from storage", r.status) and ok
  ok = chk("saw in storage, auto on: no to-do", #E.toolTodos() == 0) and ok
  AUTO = false
  r = st(c, "NPCWork", nil, "carpentry")
  ok = chk("saw in storage, auto off: needs you, one is in base storage", r.kind == "needs"
    and r.status:find("one is in base storage", 1, true) ~= nil, r.status) and ok
  todos = E.toolTodos()
  ok = chk("auto off: to-do says give them the one in storage", todos[1] and todos[1].text == "Give Ann Lee a saw from base storage",
    todos[1] and todos[1].text) and ok
  AUTO = true
  -- standing order on "no materials": an outstanding line misses its hammer (LineIssue notool)
  reset()
  local c2 = member("t2", "Bo", {program = {name = "NPCWork"}, st = "carpentry", prodPause = "nomats", crate = {tools = {["Base.Saw"] = true}}, body = {tools = {}},
    prodPlan = {{name = "Plank", target = 5}, {name = "Nails", target = 50}}})
  CREW = {c2}
  STOCK["Base.Plank"] = 9          -- planks met: their saw is there anyway
  r = st(c2, "NPCWork", nil, "carpentry")
  ok = chk("nomats with a line missing its hammer: needs you: no hammer", r.status == "needs you: no hammer", r.status) and ok
  STOCK["Base.Nails"] = 60         -- nails met too: the line isn't outstanding, so the pause is the materials
  r = st(c2, "NPCWork", nil, "carpentry")
  ok = chk("met line's tool is not the reason: no materials", r.status == "needs you: no materials", r.status) and ok
  -- a base job's tool: the fisher without a rod; 69's tool kind looks in the boxes
  reset()
  local f = member("f1", "Cy", {program = {name = "NPCFish"}})
  CREW = {f}
  FISH.f1 = "norod"
  r = st(f, "NPCFish")
  ok = chk("fisher with no rod: needs you: no fishing rod", r.status == "needs you: no fishing rod" and r.kind == "needs", r.status) and ok
  todos = E.toolTodos()
  ok = chk("to-do: Craft or find a fishing rod for Cy", todos[1] and todos[1].text == "Craft or find a fishing rod for Cy",
    todos[1] and todos[1].text) and ok
  IDX.containers = {{getItems = function() return jlist({{rod = true}}) end}}
  IDX.builtMs = 2
  r = st(f, "NPCFish")
  ok = chk("rod in a base box, auto on: the hourly pass brings it", r.kind == "working", r.status) and ok
  ok = chk("rod in a base box: no to-do", #E.toolTodos() == 0) and ok
  -- article: tongs, an axe
  ok = chk("aTool: tongs, an axe", E.aTool("Tongs") == "tongs" and E.aTool("Axe") == "an axe" and E.aTool("Glass") == "a glass") and ok
  return ok
end

-- base jobs: NPC Crew's wait keys become "needs you"; their work keys stay "working"
function S.baseJobs()
  reset()
  local ok = true
  local f = member("f", "Fay", {})
  FISH.f = "cratefull"
  local r = st(f, "NPCFish")
  ok = chk("fish crate full: needs you", r.status == "needs you: the fish crate is full" and r.kind == "needs", r.status) and ok
  FISH.f = "cast"
  r = st(f, "NPCFish")
  ok = chk("fishing: working", r.kind == "working", r.status) and ok
  local g = member("g", "Gus", {})
  FARM.g = "cratefull"
  r = st(g, "NPCFarm")
  ok = chk("produce crate full: needs you", r.status == "needs you: the produce crate is full", r.status) and ok
  FARM.g = "harvest"
  r = st(g, "NPCFarm")
  ok = chk("harvesting: working", r.kind == "working", r.status) and ok
  local h = member("h", "Hal", {})
  HERD.h = "doorclosed"
  r = st(h, "NPCLivestock")
  ok = chk("closed coop: needs you", r.kind == "needs" and r.status:find("coop", 1, true) ~= nil, r.status) and ok
  local fo = member("fo", "Ivy", {forestSaid = "noaxe"})
  r = st(fo, "NPCForest")
  ok = chk("forester said noaxe: needs you: no axe", r.status == "needs you: no axe", r.status) and ok
  fo.b.forestSaid = "nozone|noassign"
  r = st(fo, "NPCForest")
  ok = chk("forester nozone|why: no forest area", r.status == "needs you: no forest area", r.status) and ok
  fo.b.forestSaid = nil
  r = st(fo, "NPCForest")
  ok = chk("forester at work: working", r.kind == "working", r.status) and ok
  -- a finished batch with nowhere to go
  local d = member("d", "Dee", {st = "carpentry", prodDrop = "Base.Plank", prodDropStuck = true})
  P._dropNoSpot.d = NOW + 1000
  r = st(d, "NPCWork", nil, "carpentry")
  ok = chk("nowhere to hand in: needs you", r.kind == "needs" and r.status:find("nowhere to put", 1, true) ~= nil, r.status) and ok
  P._dropNoSpot.d = NOW - 1
  r = st(d, "NPCWork", nil, "carpentry")
  ok = chk("mark expired: carrying goods", r.status == "working: carrying goods to storage", r.status) and ok
  return ok
end

-- help-up: when it's safe, through NPC Crew's own Help up; never with zombies near; the button
function S.helpUp()
  reset()
  local ok = true
  local a = member("a", "Ann", {downed = true}, {50, 50})
  local b = member("b", "Bo", {downed = true}, {80, 80})
  CREW = {a, b}
  ZOMBIES = {zed(55, 52, nil, false)}                         -- one zombie 5 tiles from Ann
  local done = H.pass()
  ok = chk("zombie near Ann: only Bo helped up", done == 1 and #HELPED == 1 and HELPED[1] == "b", table.concat(HELPED, ",")) and ok
  ok = chk("Ann still down, and the row says why", a.b.downed == true
    and H.waitWord("a") == "helped up once no zombies are near them", H.waitWord("a")) and ok
  local r = st(a, "NPCWork")
  ok = chk("downed row: status and Help up button", r.status == "unwell: downed, helped up once no zombies are near them"
    and r.fix and r.fix.label == "Help up" and r.fix.anyRange == true, r.status) and ok
  ok = chk("one console line per help-up", logCount("[EmpireCrewHelpUp] Bo helped up at 80,80") == 1, logLast("[EmpireCrewHelpUp]")) and ok
  -- crew and friendly bandits don't count as a threat
  ZOMBIES = {zed(51, 51, {recruited = true}, true), zed(52, 50, {hostile = false}, true)}
  done = H.pass()
  ok = chk("own crew and a friendly bandit near: Ann helped up", done == 1 and HELPED[2] == "a") and ok
  -- a horde night under way: nobody is helped up until it ends
  reset()
  local c = member("c", "Cy", {downed = true})
  CREW = {c}
  HORDE = {dir = "north"}
  done = H.pass()
  ok = chk("horde on: waits", done == 0 and H.waitWord("c") == "helped up after the horde", H.waitWord("c")) and ok
  HORDE = nil
  done = H.pass()
  ok = chk("horde over: helped up", done == 1 and HELPED[1] == "c") and ok
  -- moved off while down (NPC Crew brings them to you): only at a base and awake
  reset()
  local e = member("e", "Eve", {downed = true, tcExiled = true})
  CREW = {e}
  IN_BASE = false
  done = H.pass()
  ok = chk("moved off while down, you're away: waits for you at a base", done == 0
    and H.waitWord("e") == "helped up when you're back at a base", H.waitWord("e")) and ok
  IN_BASE, PL.asleep = true, true
  done = H.pass()
  ok = chk("you're asleep: waits", done == 0 and H.waitWord("e") == "helped up when you wake") and ok
  PL.asleep = false
  ZOMBIES = {zed(3, 3, nil, false)}
  done = H.pass()
  ok = chk("zombie near you: waits", done == 0 and H.waitWord("e") == "helped up once no zombies are near you") and ok
  ZOMBIES = {}
  done = H.pass()
  ok = chk("at a base, awake, clear: helped up", done == 1 and HELPED[1] == "e") and ok
  -- not loaded: NPC Crew's Unstuck brings them (still downed), then the next pass helps them up
  reset()
  local u = member("u", "Uma", {downed = true}, false)
  CREW = {u}
  done = H.pass()
  ok = chk("not loaded: Unstuck once, not helped up yet", done == 1 and #UNSTUCK == 1 and #HELPED == 0) and ok
  local r2 = st(u, "NPCWork")
  ok = chk("out-of-range downed row: Help up button", r2.status == "unwell: downed, out of range" and r2.fix
    and r2.fix.key == "helpup", r2.status) and ok
  -- the HUD squad is NPC Crew's own Auto-unstuck's when that is on
  reset()
  local s = member("s", "Sam", {downed = true, squad = true})
  CREW = {s}
  AU_ON = true
  done = H.pass()
  ok = chk("squad member with Auto-unstuck on: left to NPC Crew", done == 0 and #HELPED == 0) and ok
  AU_ON = false
  done = H.pass()
  ok = chk("Auto-unstuck off: helped up here", done == 1) and ok
  -- the button: no zombie wait (King asked), a warning instead; through the crew window's runSetup
  reset()
  local k = member("k", "Kit", {downed = true})
  CREW = {k}
  ZOMBIES = {zed(51, 50, nil, false)}
  local okB, msg = E.runSetup(PLAYER, "k", (st(k, "NPCWork")).fix)
  ok = chk("button: helped up at once, with a warning", okB == true and #HELPED == 1
    and tostring(msg):find("Zombies are near them", 1, true) ~= nil, msg) and ok
  okB, msg = H.helpUp("k", PLAYER)
  ok = chk("button again: isn't down any more", okB == false and tostring(msg):find("isn't down", 1, true) ~= nil, msg) and ok
  -- NPC Crew's restore still open: never helped up
  reset()
  local busy = member("busy", "Bea", {downed = true})
  CREW = {busy}
  done = H.pass()
  ok = chk("restore open: waits", done == 0 and #HELPED == 0) and ok
  return ok
end

-- 80: the tool lines go into Best jobs' to-do list, after water and food, before the rest
function S.planner()
  reset()
  local ok = true
  local saved = E.toolTodos
  E.toolTodos = function() return {{text = "Craft or find a saw for Ann Lee"}, {text = "Craft or find a fishing rod for Cy"}} end
  local plan = PLN.plan(PLAYER)
  E.toolTodos = saved
  local texts = {}
  for _, t in ipairs(plan.todo or {}) do texts[#texts + 1] = t.text end
  ok = chk("planner to-do has both tool lines", plan.ok and texts[1] == "Craft or find a saw for Ann Lee"
    and texts[2] == "Craft or find a fishing rod for Cy", table.concat(texts, " | ") .. " " .. tostring(plan.why)) and ok
  return ok
end

-- no she / her in what a player reads (our new strings)
function S.words()
  local bad = {}
  for _, src in ipairs({SRC83}) do
    for q in src:gmatch('"([^"\n]*)"') do
      if q:find("%f[%a][Ss]he%f[%A]") or q:find("%f[%a][Hh]er%f[%A]") then bad[#bad + 1] = q end
    end
  end
  local a, b = SRC76:find("local BASE_READ", 1, true), SRC76:find("function M.toolTodos", 1, true)
  local part = (a and b) and SRC76:sub(a, b) or ""
  for q in part:gmatch('"([^"\n]*)"') do
    if q:find("%f[%a][Ss]he%f[%A]") or q:find("%f[%a][Hh]er%f[%A]") then bad[#bad + 1] = q end
  end
  return chk("no she/her in player text", #bad == 0 and #part > 0, table.concat(bad, " | "))
end

load(SRC76, SRC83, SRC80)
for _, name in ipairs({"pauseCodes", "tools", "baseJobs", "helpUp", "planner", "words"}) do
  local okS, err = pcall(S[name])
  if not okS then expect(name .. " ran", false, err) end
end

-- ---------- mutation probes: each key rule broken on purpose must be caught ----------
local function swap(src, from, to)
  local a, b = src:find(from, 1, true)
  if not a then return nil end
  return src:sub(1, a - 1) .. to .. src:sub(b + 1)
end
local MUTANTS = {
  {"unknown pause code reads working", 76, 'if not ps then ps, pk = "paused: " .. tostring(pause), "needs" end', "", "pauseCodes"},
  {"help-up ignores zombies near", 83, 'if not manual and near > 0 then return false', "if false then return false", "helpUp"},
  {"help-up during the horde", 83, "if not manual and hordeOn() then", "if false then", "helpUp"},
  {"moved-off member helped up away from base", 83, "if not manual and not inBase(player) then", "if false then", "helpUp"},
  {"to-do although storage has the tool", 76, "if t and t.store ~= true then text", "if t then text", "tools"},
  {"tool of a met line blamed", 76, "if not unsure and (tonumber(have) or 0) < (tonumber(e.target) or 0) then",
    "if true then", "tools"},
  {"base-job waits read working", 76, "if not s then s, k = \"working: \" .. tostring(row.job or \"on the job\"), \"working\" end",
    "s, k = \"working: \" .. tostring(row.job or \"on the job\"), \"working\"", "baseJobs"},
  {"a broken tool in storage counts as a spare", 76, "if ok and (tonumber(n) or 0) > 0 then return true end",
    "if true then return true end", "tools"},
  {"planner drops the tool lines", 80, "    toolTodos(todo)\n", "\n", "planner"},
}
for _, mu in ipairs(MUTANTS) do
  local s76, s83, s80 = SRC76, SRC83, SRC80
  local which = mu[2]
  local m = swap(which == 76 and s76 or which == 83 and s83 or s80, mu[3], mu[4])
  if not m then
    expect("mutation applies: " .. mu[1], false, "pattern not found")
  else
    if which == 76 then s76 = m elseif which == 83 then s83 = m else s80 = m end
    MUTE = true
    local okL = pcall(load, s76, s83, s80)
    local okS, res = false, true
    if okL then okS, res = pcall(S[mu[5]]) end
    MUTE = false
    expect("mutation caught: " .. mu[1], (not okL) or (not okS) or res == false)
  end
end
load(SRC76, SRC83, SRC80)

realprint(n .. " checks, " .. fails .. " failed")
if fails > 0 then error(fails .. " failed") end
