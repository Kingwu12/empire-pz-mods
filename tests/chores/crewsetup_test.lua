-- Mock test for 63_CrewAutoJobs.lua's next steps (1 Dec 2026). King: "i can't even assign him the job beacuse it says to
-- draw zones first.... the whole system is fucked". A base job refused for want of an area, a list or a crate comes
-- back from assignOne with an action { key, label, tip, run(player, z, done) } that opens NPC Crew's own tool or window:
-- the forest drag tool (and on its Finish the member gets the area and starts), the area tool for fishing and fields,
-- the crop and water windows, the beacon window's Animals and Storage tabs.
-- NPC Crew stand-in with the installed mod's signatures (3.14.93.1): BanditsNPCForestCursor.Begin(player, z, kind,
-- opts), Interact.CommitForestZone(z, x1, y1, x2, y2, z, extend, opts) -> true, fid | false, code (it asks "start
-- now?" with an ISModalDialog), ForestZones.ZoneById / Rect / Site, Forestry.RangeCheck(z, rect, site) -> ok, worst,
-- bad, Interact.ForestAssign(z, sk, slot, fid) -> ok, code, BanditsNPCZoneCursor.Begin(player, site, kind, onDone,
-- opts), BanditsNPCFarmCropWindow.Open(sk, fid), BanditsNPCWaterWindow.OpenFor(z), BanditsNPCBeaconWindow.OpenForSite
-- (sk, tab). Mutations at the end.
-- Run: NODE_PATH=$HOME/node_modules node tests/chores/runner.js EmpireQoL/42/media/lua/client/63_CrewAutoJobs.lua \
--          tests/chores/crewsetup_test.lua
local realprint = print
local lines = {}
function print(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end; lines[#lines + 1] = table.concat(t, " ") end
local function lastLine(pat) for i = #lines, 1, -1 do if lines[i]:find(pat, 1, true) then return lines[i] end end return nil end
local n, fails = 0, 0
local function realExpect(name, c, detail) n = n + 1; if c then realprint("PASS " .. name) else fails = fails + 1
  realprint("FAIL " .. name .. (detail ~= nil and (" -- " .. tostring(detail)) or "")) end end
HaloTextHelper = {addTextWithArrow = function() end, getColorRed = function() return "red" end, getColorGreen = function() return "green" end}
function isClient() return false end
local NOW = 1000000
function getTimestampMs() return NOW end
local md = {}
ModData = {getOrCreate = function(k) md[k] = md[k] or {}; return md[k] end}
Events = {EveryHours = {Add = function() end}}
local P = {getPlayerNum = function() return 0 end}
function getSpecificPlayer() return P end

-- ---- the world ----
local function tk(x, y, z) return x .. "," .. y .. "," .. (z or 0) end
local sitesByKey, crew, calls, opened, begins, dialogs = {}, {}, {}, {}, {}, {}
local RANGE, COMMIT = {}, {}
local function site(x, y, o)
  local s = {x = x, y = y, z = 0, zone = {parts = {{x1 = x - 10, y1 = y - 10, x2 = x + 10, y2 = y + 10}}, z = 0}}
  for k, v in pairs(o or {}) do s[k] = v end
  sitesByKey[tk(x, y, 0)] = s
  return s
end
local function npc(name, s, o)
  o = o or {}
  local b = {fullname = name, npcUid = name, recruited = true, program = {name = "NPCCompanion"}, skills = {}}
  local z = {brain = b, site = s}
  function z:getX() return s.x end function z:getY() return s.y end function z:getZ() return 0 end
  function z:getVehicle() return nil end
  crew[#crew + 1] = {brain = b, zombie = z, away = o.away == true}
  return b, z
end
local function call(z, what) calls[#calls + 1] = z.brain.fullname .. ":" .. what end
local function called(what) for _, c in ipairs(calls) do if c == what then return true end end return false end
local function prog(z) return z.brain.program and z.brain.program.name end

ISModalDialog = {}
function ISModalDialog.new(cls, x, y, w, h, text)
  local o = {text = text}
  function o:destroy() self.destroyed = true end
  dialogs[#dialogs + 1] = o
  return o
end
local I = {
  SetOrder = function(z, p) call(z, "SetOrder " .. p); z.brain.program = {name = p} end,
  OrderHaul = function(z) call(z, "OrderHaul"); z.brain.haulSiteKey = tk(z.site.x, z.site.y); z.brain.program = {name = "NPCHaul"}; return true end,
  OrderFarm = function(z, sk) call(z, "OrderFarm"); z.brain.farm = {s = sk}; z.brain.program = {name = "NPCFarm"}; return true, "ok" end,
  OrderLivestock = function(z, sk) call(z, "OrderLivestock"); z.brain.livestock = {s = sk}; z.brain.program = {name = "NPCLivestock"}; return true, "ok" end,
  OrderFish = function(z, sk) call(z, "OrderFish"); z.brain.fishSite = sk; z.brain.program = {name = "NPCFish"}; return true end,
  ForestAssign = function(z, sk, slot, fid) call(z, "ForestAssign " .. slot .. " " .. tostring(fid))
    if COMMIT.assign then return false, COMMIT.assign end
    z.brain.forester = z.brain.forester or {s = sk}; z.brain.forester[slot] = fid; return true, "ok" end,
  WaterAssign = function(z, sk, lid) call(z, "WaterAssign " .. lid); z.brain.wcarrier = {s = sk, l = lid}; return true, "ok" end,
  OrderWater = function(z) call(z, "OrderWater"); z.brain.program = {name = "NPCWater"}; return true end,
}
-- NPC Crew's commit: saves the area into the base, then asks "start now?" (askStartWorking)
local function commitOrig(zombie, x1, y1, x2, y2, zz, extend, opts)
  call(zombie, "Commit")
  if COMMIT.code then return false, COMMIT.code end
  local s = sitesByKey[opts.sk]
  s.forest = s.forest or {forest = {}}
  local fid = "T" .. (#s.forest.forest + 1)
  s.forest.forest[#s.forest.forest + 1] = {fid = fid, x1 = x1, y1 = y1, x2 = x2, y2 = y2}
  ISModalDialog:new(0, 0, 300, 150, "Area marked out. " .. zombie.brain.fullname .. " is not working the forest yet -- start now?")
  return true, fid
end
BanditsNPC = {
  TRANSIENT_PROGRAMS = {}, MayCommand = function() return true end,
  AtBase = function(z) return z.site, z.site ~= nil end,
  ResolvedProgram = function(b) return b.program and b.program.name end,
  Base = {Zone = function(s) return s.zone end},
  Zones = {Contains = function(zone, x, y) local p = zone.parts[1]; return x >= p.x1 and x <= p.x2 + 1 and y >= p.y1 and y <= p.y2 + 1 end},
  BeaconRegistry = {KeyFor = function(x, y, z) return tk(x, y, z) end},
  Squad = {Collect = function() local out = {}
    for _, e in ipairs(crew) do out[#out + 1] = {brain = e.brain, zombie = (not e.away) and e.zombie or nil, away = e.away} end
    return out end},
  Schedule = {IsOn = function() return false end, HOME_RANGE = 75},
  Interact = I,
  Persistence = {RecordSoon = function(z, why) call(z, "Record " .. why) end},
  Haul = {Enabled = function() return true end},
  Storage = {Data = function(s) return s.storage or {} end, BinsFor = function(s) return s.bins or {} end},
  Farm = {Fields = function(s) return s.fields or {} end,
    Rule = function(sk, fid, key) local s = sitesByKey[sk]; return (key == "crop" and s and s.crops and s.crops[fid]) or false end},
  Livestock = {ZonesOfSite = function(s) return s.animals or {} end},
  Fishing = {ZoneOf = function(s) return s.fishZone end},
  ForestZones = {KIND_PLANT = "forest", KIND_CLEAR = "fclear", Known = function() return true end,
    ZonesOf = function(s, kind) return (s.forest or {})[kind] or {} end,
    ZoneById = function(sk, fid) for _, zn in ipairs(((sitesByKey[sk] or {}).forest or {}).forest or {}) do
      if zn.fid == fid then return zn end end return nil end,
    Rect = function(zn) return {x1 = zn.x1, y1 = zn.y1, x2 = zn.x2, y2 = zn.y2} end,
    Site = function(sk) return sitesByKey[sk] end},
  Forestry = {RangeCheck = function() if RANGE.bad then return false, RANGE.worst, RANGE.bad end return true end},
  WaterLists = {Known = function() return true end, Lists = function(s) return s.wlists or {} end},
}
BanditBrain = {Get = function(z) return z and z.brain end}
BanditsNPCForestCursor = {Begin = function(pl, z, kind, opts) begins[#begins + 1] = {tool = "forest", pl = pl, z = z, kind = kind, opts = opts} end}
BanditsNPCZoneCursor = {Begin = function(pl, s, kind, onDone, opts) begins[#begins + 1] = {tool = "zone", pl = pl, site = s, kind = kind, onDone = onDone, opts = opts} end}
BanditsNPCFarmCropWindow = {Open = function(sk, fid) opened[#opened + 1] = "crop " .. sk .. " " .. tostring(fid) end}
BanditsNPCWaterWindow = {OpenFor = function(z) opened[#opened + 1] = "water " .. z.brain.fullname end}
BanditsNPCBeaconWindow = {OpenForSite = function(sk, tab) opened[#opened + 1] = "beacon " .. sk .. " " .. tab; return {} end}

local function reset()
  for k in pairs(sitesByKey) do sitesByKey[k] = nil end
  crew, calls, opened, begins, dialogs, lines = {}, {}, {}, {}, {}, {}
  RANGE, COMMIT = {}, {}
  md = {}
  I.CommitForestZone = commitOrig
  NOW = 1000000
end

-- the whole check, on any 63 source (the mutations run it again)
local function suite(src, expect)
  reset()
  EmpireCrewJobs = nil
  assert(load(src, "63_CrewAutoJobs"))()
  local M = EmpireCrewJobs
  local answers = {}
  local function done(ok, msg, again) answers[#answers + 1] = {ok = ok, msg = msg, again = again} end

  -- ===== A. forester: the refusal has a "Draw a forest area" button, Finish gives the area and starts the job =====
  local S = site(100, 100)
  local SK = tk(100, 100)
  local mia, miaZ = npc("Mia", S)
  local ok, msg, act = M.assignOne(P, miaZ, "forest")
  expect("A forester with no forest area: refused, the reason, and its next step",
    ok == false and msg == "Mia: draw a forest zone" and type(act) == "table" and act.key == "forest", tostring(msg))
  expect("A the step is a button: Draw a forest area, with a tip", act and act.label == "Draw a forest area"
    and type(act.tip) == "string" and #act.tip > 10 and type(act.run) == "function")
  local r1, r2, r3 = false, nil, nil
  if act then r1, r2, r3 = act.run(P, miaZ, done) end
  local bg = begins[1] or {}
  expect("A the button opens NPC Crew's own forest tool for that member and base",
    r1 == true and r3 == "tool" and bg.tool == "forest" and bg.pl == P and bg.z == miaZ and bg.kind == "forest"
      and type(bg.opts) == "table" and bg.opts.sk == SK, tostring(r2))
  expect("A it says what to do: drag, then Finish", type(r2) == "string" and r2:find("Finish", 1, true) ~= nil, r2)
  -- King presses Finish: NPC Crew saves the area through its commit
  NOW = NOW + 60000
  local c1, c2 = BanditsNPC.Interact.CommitForestZone(miaZ, 95, 95, 105, 105, 0, false, {kind = "forest", sk = SK})
  expect("A Finish: NPC Crew's own commit runs and answers as before", called("Mia:Commit") and c1 == true and c2 == "T1")
  expect("A Finish: the new area is theirs (ForestAssign with its id)", called("Mia:ForestAssign f T1"))
  expect("A Finish: the job starts (forester)", called("Mia:SetOrder NPCForest") and prog(miaZ) == "NPCForest")
  local a1 = answers[1] or {}
  expect("A the answer: Mia -> forester, works the new forest area",
    #answers == 1 and a1.ok == true and a1.msg == "Mia -> forester: works the new forest area", tostring(a1.msg))
  expect("A NPC Crew's \"start now?\" question is closed (the job already runs)", dialogs[1] and dialogs[1].destroyed == true)
  expect("A one console line", lastLine("Mia -> forester") ~= nil)
  -- a later draw that is not ours (extend, or nobody asked) goes through untouched
  local before = #calls
  BanditsNPC.Interact.CommitForestZone(miaZ, 80, 80, 90, 90, 0, false, {kind = "forest", sk = SK})
  expect("A a later draw nobody asked for: NPC Crew's commit only, nothing assigned",
    #answers == 1 and not called("Mia:ForestAssign f T2") and #calls == before + 1)

  -- ===== B. the area is outside their work range: said in plain words, the button again, no job =====
  local S2 = site(300, 100)
  local SK2 = tk(300, 100)
  local ruby, rubyZ = npc("Ruby", S2)
  local _, m2, act2 = M.assignOne(P, rubyZ, "forest")
  act2.run(P, rubyZ, done)
  RANGE = {worst = 112, bad = {"far"}}
  BanditsNPC.Interact.CommitForestZone(rubyZ, 380, 100, 410, 120, 0, false, {kind = "forest", sk = SK2})
  local a2 = answers[2] or {}
  expect("B outside the work range: the plain reason (how far, the limit)", a2.ok == false and type(a2.msg) == "string"
    and a2.msg:find("Ruby: that forest area is outside the work range", 1, true) ~= nil and a2.msg:find("112 tiles", 1, true) ~= nil
    and a2.msg:find("the limit is 75", 1, true) ~= nil, tostring(a2.msg))
  expect("B ... with the button to draw again", type(a2.again) == "table" and a2.again.label == "Draw a forest area")
  expect("B ... and no job given", not called("Ruby:ForestAssign f T1") and not called("Ruby:SetOrder NPCForest"))
  RANGE = {}
  -- NPC Crew refuses the area (not yours): said, flow over; a "too far" refusal keeps the tool open (no answer yet)
  act2.run(P, rubyZ, done)
  COMMIT.code = "far"
  BanditsNPC.Interact.CommitForestZone(rubyZ, 380, 100, 410, 120, 0, false, {kind = "forest", sk = SK2})
  expect("B NPC Crew's tool stays open after its own \"too far\": no answer yet", #answers == 2)
  COMMIT.code = "denied"
  BanditsNPC.Interact.CommitForestZone(rubyZ, 300, 100, 305, 105, 0, false, {kind = "forest", sk = SK2})
  local a3 = answers[3] or {}
  expect("B NPC Crew refuses the area: the reason in plain words", a3.ok == false and type(a3.msg) == "string"
    and a3.msg:find("not yours to command", 1, true) ~= nil, tostring(a3.msg))
  COMMIT.code = nil
  -- an old draw (the button pressed long ago) is not ours any more
  act2.run(P, rubyZ, done)
  NOW = NOW + 3600000
  BanditsNPC.Interact.CommitForestZone(rubyZ, 300, 100, 305, 105, 0, false, {kind = "forest", sk = SK2})
  expect("B a draw an hour after the button: not ours, nothing assigned", #answers == 3 and not called("Ruby:SetOrder NPCForest"))

  -- ===== C. fishing: the area tool, and on Finish the job =====
  local S3 = site(500, 100)
  local SK3 = tk(500, 100)
  local hal, halZ = npc("Hal", S3)
  local _, m3, act3 = M.assignOne(P, halZ, "fish")
  expect("C fishing with no area: Draw a fishing area", m3 == "Hal: draw a fishing zone" and act3 and act3.label == "Draw a fishing area", m3)
  begins = {}
  local f1, _, f3 = act3.run(P, halZ, done)
  local bf = begins[1] or {}
  expect("C the button opens NPC Crew's area tool for fishing at that base",
    f1 == true and f3 == "tool" and bf.tool == "zone" and bf.site == S3 and bf.kind == "fish" and type(bf.onDone) == "function")
  S3.fishZone = {kind = "fish"}
  if bf.onDone then bf.onDone(S3, "fish") end
  local a4 = answers[#answers] or {}
  expect("C Finish: the job is given", called("Hal:OrderFish") and prog(halZ) == "NPCFish" and a4.ok == true, tostring(a4.msg))

  -- ===== D. a farm field, then its crop =====
  local S4 = site(700, 100)
  local SK4 = tk(700, 100)
  local zoe, zoeZ = npc("Zoe", S4)
  local _, m4, act4 = M.assignOne(P, zoeZ, "farm")
  expect("D farming with no field: Draw a farm field", act4 and act4.label == "Draw a farm field", m4)
  begins = {}
  act4.run(P, zoeZ, done)
  local bd = begins[1] or {}
  expect("D the area tool for a field", bd.tool == "zone" and bd.kind == "farm" and bd.site == S4)
  S4.fields = {{fid = "F7", no = 1}}
  if bd.onDone then bd.onDone(S4, "farm") end
  expect("D Finish: NPC Crew's crop window for the new field", opened[#opened] == "crop " .. SK4 .. " F7", opened[#opened])
  local _, m5, act5 = M.assignOne(P, zoeZ, "farm")
  expect("D a field with no crop: Pick a crop", act5 and act5.label == "Pick a crop", m5)
  local k1, k2 = act5.run(P, zoeZ, done)
  expect("D the crop window opens for that field, and says press Assign again",
    k1 == true and opened[#opened] == "crop " .. SK4 .. " F7" and k2:find("Assign again", 1, true) ~= nil, k2)

  -- ===== E. water, animals, the collection crate, labelled boxes =====
  local S5 = site(900, 100)
  local SK5 = tk(900, 100)
  local nora, noraZ = npc("Nora", S5)
  local _, mw, aw = M.assignOne(P, noraZ, "water")
  local w1 = aw and aw.run(P, noraZ, done)
  expect("E water: Make a water list opens NPC Crew's water window for that member",
    aw and aw.label == "Make a water list" and w1 == true and opened[#opened] == "water Nora", mw)
  local _, ma, aa = M.assignOne(P, noraZ, "livestock")
  local an1, an2 = false, ""
  if aa then an1, an2 = aa.run(P, noraZ, done) end
  expect("E animals: the Animals tab, and the text names the game's own animal zone tool",
    aa and aa.label == "Open the Animals tab" and an1 == true and opened[#opened] == "beacon " .. SK5 .. " animals"
      and an2:find("animal zone tool", 1, true) ~= nil, ma)
  local _, mc, ac = M.assignOne(P, noraZ, "haul")
  local cr1, cr2 = false, ""
  if ac then cr1, cr2 = ac.run(P, noraZ, done) end
  expect("E no collection crate: the Storage tab, with Set intake crate named",
    ac and ac.label == "Set a collection crate" and cr1 == true and opened[#opened] == "beacon " .. SK5 .. " storage"
      and cr2:find("Set intake crate", 1, true) ~= nil, mc)
  S5.storage = {intake = "bin:1"}
  local _, mb, ab = M.assignOne(P, noraZ, "haul")
  local bx1 = ab and ab.run(P, noraZ, done)
  expect("E no labelled boxes: Label storage boxes opens the Storage tab",
    ab and ab.label == "Label storage boxes" and bx1 == true and opened[#opened] == "beacon " .. SK5 .. " storage", mb)

  -- ===== F. no refusal without a next step; the step without a member; a missing tool =====
  local S6 = site(1100, 100)
  local leo, leoZ = npc("Leo", S6)
  local none = {}
  for _, key in ipairs({"forest", "fish", "farm", "livestock", "water", "haul"}) do
    local okj, mj, aj = M.assignOne(P, leoZ, key)
    if okj or not (type(aj) == "table" and type(aj.run) == "function" and type(aj.label) == "string") then none[#none + 1] = key .. " " .. tostring(mj) end
  end
  expect("F every \"X first\" refusal comes with a button", #none == 0, table.concat(none, "; "))
  -- the step without a member (a planner): the forest tool for a loaded member of that base
  local _, _, af = M.assignOne(P, leoZ, "forest")
  begins = {}
  af.run(P, nil, done)
  expect("F without a member: the forest tool for one standing in that base", begins[1] and begins[1].z == leoZ)
  local S7 = site(1300, 100)
  do
    local saved = crew
    local _, ghZ = npc("Gus", S7)
    local _, _, ag = M.assignOne(P, ghZ, "forest")
    crew = {}
    local e1, e2 = ag.run(P, nil, done)
    expect("F nobody in that base: said, no tool", e1 == false and type(e2) == "string" and e2:find("No crew member", 1, true) ~= nil, e2)
    crew = saved
  end
  local savedW = BanditsNPCWaterWindow
  BanditsNPCWaterWindow = nil
  local _, _, aw2 = M.assignOne(P, leoZ, "water")
  local x1, x2 = aw2.run(P, leoZ, done)
  expect("F NPC Crew's window missing: said plainly, no error", x1 == false and type(x2) == "string" and x2:find("isn't there", 1, true) ~= nil, x2)
  BanditsNPCWaterWindow = savedW
  -- the job table says Forester
  local word = nil
  for _, j in ipairs(M.JOBS or {}) do if j.key == "forest" then word = j.word end end
  expect("F the job is called forester", word == "forester", word)

  -- ===== G. the base's next step with no member in hand (the Economy tab's chain rows) =====
  crew = {}
  local S8 = site(1500, 100)
  local _, kimZ = npc("Kim", S8)
  local SK8 = tk(1500, 100)
  local gf, gwhy = M.baseStep(P, "forest")
  expect("G a base with no forest area: the forest step, with the reason",
    type(gf) == "table" and gf.label == "Draw a forest area" and gwhy == "draw a forest zone" and gf.sk == SK8, gwhy)
  S8.forest = {forest = {{fid = "T1", x1 = 0, y1 = 0, x2 = 1, y2 = 1}}}
  expect("G ... none once the base has one", M.baseStep(P, "forest") == nil)
  opened = {}
  local ga = M.baseStep(P, nil, "animals")
  local ga1 = ga and ga.run(P, nil, done)
  expect("G a tab step: the Animals tab of that base", ga and ga.label == "Open the Animals tab" and ga1 == true
    and opened[#opened] == "beacon " .. SK8 .. " animals")
  expect("G an unknown job: nothing", M.baseStep(P, "nosuchjob") == nil)
  local col = BanditsNPC.Squad.Collect
  BanditsNPC.Squad.Collect = function() return {{brain = kimZ.brain, zombie = kimZ, away = true}} end
  expect("G nobody loaded at a base (out of range, even with a body): nothing", M.baseStep(P, nil, "animals") == nil)
  BanditsNPC.Squad.Collect = col
end

suite(SRC, realExpect)

-- ===================== mutations =====================
local function probe(src)
  local bad = 0
  local okR, err = pcall(suite, src, function(_, c) if not c then bad = bad + 1 end end)
  return okR and bad == 0, err
end
realExpect("M the probe passes on the real source", probe(SRC) == true)
local MUTANTS = {
  {"the forest refusal loses its button", 'return false, "draw a forest zone", act("forest", a, ctx)', 'return false, "draw a forest zone"'},
  {"jobOpen drops the step", "act = ok and nxt or nil }", "act = nil }"},
  {"assignOne drops the step", 'tostring(r and r.why or "no reason given"), r and r.act or nil', 'tostring(r and r.why or "no reason given")'},
  {"the tool opens without the base", 'C.Begin(player, z, "forest", { sk = c.sk })', 'C.Begin(player, z, "forest", {})'},
  {"Finish doesn't give the area", 'pcall(function() okA, code = a.I.ForestAssign(z, fl.sk, "f", fid) end)', "okA = true"},
  {"Finish doesn't start the job", 'pcall(a.I.SetOrder, z, "NPCForest")\n', "\n"},
  {"a far area given anyway", "    if not okR then\n", "    if false then\n"},
  {"the start-now question left open", "for i = 1, #asked do", "for i = 1, 0 do"},
  {"every forest draw counts as ours", "if not (fl and not extend and uidOf(b) == fl.uid and nowMs() - fl.t <= CFG.FLOW_MS) then",
   "if not fl then"},
  {"fishing: Finish doesn't give the job", 'local ok, ok2, msg, nxt = pcall(M.assignOne, player, z, "fish")',
   'local ok, ok2, msg, nxt = true, true, "x"'},
  {"the crate step opens the Animals tab", 'if not beaconTab(c, "storage") then return false, "NPC Crew\'s Storage tab didn\'t open" end\n        return true, "NPC Crew\'s Storage tab is open: press Set intake',
   'if not beaconTab(c, "animals") then return false, "NPC Crew\'s Storage tab didn\'t open" end\n        return true, "NPC Crew\'s Storage tab is open: press Set intake'},
  {"the job called forestry again", 'word = "forester"', 'word = "forestry"'},
  {"the base step skips the job's check", "            if not job then return act(setup, a, ctx) end\n            if not OPEN[job] then return nil end\n            local ok, yes, why, nxt = pcall(OPEN[job], a, ctx)",
   "            if not job then return act(setup, a, ctx) end\n            if not OPEN[job] then return nil end\n            local ok, yes, why, nxt = true, false, \"x\", act(job, a, ctx)"},
  {"the base step takes a member out of range", "if z and not entries[i].away then site, sk = baseOf(a, z) end", "if z then site, sk = baseOf(a, z) end"},
}
for _, mu in ipairs(MUTANTS) do
  local a, b = SRC:find(mu[2], 1, true)
  if not a then realExpect("M mutation '" .. mu[1] .. "' applies", false)
  else realExpect("M mutation '" .. mu[1] .. "' is caught", probe(SRC:sub(1, a - 1) .. mu[3] .. SRC:sub(b + 1)) == false) end
end

realprint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then os.exit(1) end
