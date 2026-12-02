-- Mock test for 63_CrewAutoJobs.lua's work areas and next steps (1 Dec 2026). King: "like can you not mix the empire
-- our own code wiht the original crew npc UIs? ... and of course we need zone define inside the fucking UI....".
-- Every work area is drawn, seen, given a worker and deleted from the Crew economy window's Work areas tab (78), and a
-- base job refused for want of an area comes back from assignOne with a button that opens that tab (never a drag tool
-- of its own). This test runs 63's side of it on the NPC Crew stand-in (tests/chores/npccrew_standin.lua, the installed
-- mod's signatures); crewui_test section L clicks through the window itself.
--   A  the refusals and their buttons (the Work areas tab on the right kind; crate, boxes and crop as before)
--   B  workAreas: the kinds in order, each area's name, size, where and who works it; bases; no coordinates
--   C  areaWorkers: best fit first (on it, then doing that job, then skill), only crew of that base
--   D  areaDraw: each kind's NPC Crew tool and kind; the extra pickers; the windows for pens and water
--   E  Finish and Esc: the window opens again on the new area with its worker pick (out of range: said, no pick)
--   F  areaAssign: NPC Crew's doors in its windows' order (assign, then start); its question when they are busy
--   G  areaDelete; the base step with nobody loaded
-- Mutations at the end.
-- Run: NODE_PATH=$HOME/node_modules node tests/chores/runner.js EmpireQoL/42/media/lua/client/63_CrewAutoJobs.lua \
--          tests/chores/crewsetup_test.lua tests/chores/npccrew_standin.lua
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
-- the game tick (a drag tool's Cancel waits one before it opens the window again)
local ticks = {}
Events = {EveryHours = {Add = function() end},
  OnTick = {Add = function(fn) ticks[#ticks + 1] = fn end,
            Remove = function(fn) for i, f in ipairs(ticks) do if f == fn then table.remove(ticks, i); break end end end}}
local function tick() local now = {}; for i, f in ipairs(ticks) do now[i] = f end; for _, f in ipairs(now) do f() end end
local P = {getPlayerNum = function() return 0 end}
function getSpecificPlayer() return P end
local dialogs = {}
ISModalDialog = {}
function ISModalDialog.new(cls, x, y, w, h, text)
  local o = {text = text}
  function o:destroy() self.destroyed = true end
  dialogs[#dialogs + 1] = o
  return o
end
assert(SRC2 and SRC2 ~= "", "pass tests/chores/npccrew_standin.lua as the third argument")
local W = assert(load(SRC2, "npccrew_standin"))()
local tk = W.tk

-- the Crew economy window's door (78): what 63 asks it to show
local shows = {}
local function lastShow() return shows[#shows] or {} end

local function has(list, v) for _, x in ipairs(list or {}) do if x == v then return true end end return false end
local function kindOf(view, key) for _, k in ipairs(view.kinds or {}) do if k.key == key then return k end end return nil end

-- the whole check, on any 63 source (the mutations run it again)
local function suite(src, expect)
  W.reset()
  shows, dialogs, ticks, lines, md = {}, {}, {}, {}, {}
  NOW = 1000000
  EmpireCrewEconomy = {showAreas = function(pl, o) shows[#shows + 1] = o; return true end}
  EmpireCrewJobs, EmpireCrewNear = nil, nil
  assert(load(src, "63_CrewAutoJobs"))()
  local M = EmpireCrewJobs
  local answers = {}
  local function done(ok, msg, again) answers[#answers + 1] = {ok = ok, msg = msg, again = again} end

  -- ===== A. the refusals: each button opens the Work areas tab on its kind, that member first =====
  local S, SK = W.site(100, 100)
  local mia, miaZ = W.npc("Mia", S)
  local ok, msg, act = M.assignOne(P, miaZ, "forest")
  expect("A forester with no area: refused, the reason, its next step", ok == false and msg == "Mia: mark trees to clear"
    and type(act) == "table" and act.key == "forest", tostring(msg))
  expect("A the forester's button: Draw where to clear trees (never planting), with a tip", act and act.label == "Draw where to clear trees"
    and act.areas == "clear" and type(act.tip) == "string" and #act.tip > 10 and type(act.run) == "function")
  local r1, r2, r3 = false, nil, nil
  if act then r1, r2, r3 = act.run(P, miaZ, done) end
  local sh = lastShow()
  expect("A it opens Work areas on Clear trees for that base, Mia first; no drag tool of its own",
    r1 == true and r3 == "areas" and sh.kind == "clear" and sh.sk == SK and sh.prefer == "u-Mia" and #W.begins == 0, tostring(r2))
  expect("A it says what to press", type(r2) == "string" and r2:find("Draw trees to clear", 1, true) ~= nil, r2)
  local want = {fish = {"Draw a fishing spot", "fish"}, farm = {"Draw a farm field", "farm"},
    livestock = {"Show the animal pens", "pen"}, water = {"Show the water runs", "water"}}
  for _, job in ipairs({"fish", "farm", "livestock", "water"}) do
    local _, mj, aj = M.assignOne(P, miaZ, job)
    local n0 = #shows
    local o1, _, o3 = false, nil, nil
    if aj then o1, _, o3 = aj.run(P, miaZ, done) end
    expect("A " .. job .. ": " .. want[job][1] .. " opens Work areas on that kind", aj and aj.label == want[job][1] and aj.areas == want[job][2]
      and o1 == true and o3 == "areas" and #shows == n0 + 1 and lastShow().kind == want[job][2], tostring(mj))
  end
  expect("A a farm field is drawn in our tab: NPC Crew's crop window never opens", #W.opened == 0 and #W.begins == 0, table.concat(W.opened, ","))
  -- a field with no crop: NPC Crew's crop window for it (67 picks crops on its own; this is the button when it hasn't)
  W.zone(S, "farm", 90, 90, 95, 95, {fid = "F7"})
  local _, m5, act5 = M.assignOne(P, miaZ, "farm")
  local k1, k2 = false, ""
  if act5 then k1, k2 = act5.run(P, miaZ, done) end
  expect("A a field with no crop: Pick a crop opens NPC Crew's crop window for it", act5 and act5.label == "Pick a crop" and k1 == true
    and W.opened[#W.opened] == "crop " .. SK .. " F7" and tostring(k2):find("Assign again", 1, true) ~= nil, m5)
  -- the collection crate and the labelled boxes, as before
  local _, mc, ac = M.assignOne(P, miaZ, "haul")
  local cr1, cr2 = false, ""
  if ac then cr1, cr2 = ac.run(P, miaZ, done) end
  expect("A no collection crate: the Storage tab, with Set intake crate named", ac and ac.label == "Set a collection crate" and cr1 == true
    and W.opened[#W.opened] == "beacon " .. SK .. " storage" and cr2:find("Set intake crate", 1, true) ~= nil, mc)
  S.storage = {intake = "bin:1"}
  local _, mb, ab = M.assignOne(P, miaZ, "haul")
  local bx1 = ab and ab.run(P, miaZ, done)
  expect("A no labelled boxes: Label storage boxes opens the Storage tab", ab and ab.label == "Label storage boxes" and bx1 == true
    and W.opened[#W.opened] == "beacon " .. SK .. " storage", mb)
  -- every "X first" refusal has a button; the step without a member (a planner row); the window missing
  local S6 = W.site(1100, 100)
  local _, leoZ = W.npc("Leo", S6)
  local none = {}
  for _, key in ipairs({"forest", "fish", "farm", "livestock", "water", "haul"}) do
    local okj, mj, aj = M.assignOne(P, leoZ, key)
    if okj or not (type(aj) == "table" and type(aj.run) == "function" and type(aj.label) == "string") then none[#none + 1] = key .. " " .. tostring(mj) end
  end
  expect("A every \"X first\" refusal comes with a button", #none == 0, table.concat(none, "; "))
  local _, _, af = M.assignOne(P, leoZ, "forest")
  local n0 = #shows
  af.run(P, nil, done)
  expect("A without a member (a planner row): Work areas for that base, nobody first", #shows == n0 + 1 and lastShow().sk == tk(1100, 100)
    and lastShow().kind == "clear" and lastShow().prefer == nil)
  local keepE = EmpireCrewEconomy
  EmpireCrewEconomy = nil
  local x1, x2 = af.run(P, leoZ, done)
  expect("A the window not loaded: said plainly, nothing else", x1 == false and x2 == "The Crew economy window isn't loaded." and #W.begins == 0, x2)
  EmpireCrewEconomy = keepE
  local word = nil
  for _, j in ipairs(M.JOBS or {}) do if j.key == "forest" then word = j.word end end
  expect("A the job is called forester", word == "forester", word)

  -- ===== B. workAreas: one base, every kind =====
  W.reset()
  shows = {}
  local B, BK = W.site(500, 500)
  local hal, halZ = W.npc("Hal", B, {prog = "NPCForest", skills = {farming = 1}})
  local zoe, zoeZ = W.npc("Zoe", B, {skills = {farming = 6}})
  local ivy, ivyZ = W.npc("Ivy", B, {prog = "NPCFish", skills = {farming = 2}})
  local clear1 = W.zone(B, "fclear", 540, 440, 579, 469)            -- 40 x 30, about 75 tiles north-east
  local plant1 = W.zone(B, "forest", 495, 495, 504, 504, {name = "Orchard"})
  local yard1 = W.zone(B, "fyard", 470, 500, 474, 509)
  local fish1 = W.zone(B, "fish", 500, 560, 520, 570)
  local field1 = W.zone(B, "farm", 480, 480, 489, 489)
  local mow1 = W.zone(B, "mow", 530, 500, 549, 519)
  -- a pen is a group of the game's animal zones, led by a zone key; one with no name of its own is named by that key
  B.animals = {{lead = "520_480_0", name = "Goat pen", dist = 31}, {lead = "505_505_0", name = "505_505_0", dist = 4}}
  B.wlists = {w1 = {no = 1, d = {{x = 1}, {x = 2}, {x = 3}}}}
  hal.forester = {s = BK, c = clear1.fid}
  ivy.fishSite = BK
  zoe.farm = {s = BK, z = {[field1.fid] = true}}
  zoe.livestock = {s = BK, all = true}
  local v = M.workAreas(P)
  local keys = {}
  for _, k in ipairs(v.kinds or {}) do keys[#keys + 1] = k.key end
  expect("B the kinds in order: clear, plant, yard, fish, farm, pen, mow, water",
    table.concat(keys, ",") == "clear,plant,yard,fish,farm,pen,mow,water",
    table.concat(keys, ","))
  expect("B the base with the crew, named", v.sk == BK and #v.bases == 1 and v.bases[1].name == "Base 1" and v.bases[1].n == 3 and v.why == nil)
  local kc, kp, ky, kf, kfa, kpen, kmow, kw = kindOf(v, "clear"), kindOf(v, "plant"), kindOf(v, "yard"), kindOf(v, "fish"),
    kindOf(v, "farm"), kindOf(v, "pen"), kindOf(v, "mow"), kindOf(v, "water")
  expect("B titles and draw buttons", kc.title == "Clear trees" and kc.draw.label == "Draw trees to clear" and kp.title == "Plant trees"
    and kp.draw.label == "Draw where to plant" and ky.title == "Wood yard" and kf.draw.label == "Draw a fishing spot"
    and kfa.draw.label == "Draw a farm field" and kpen.draw.label == "Animals tab (NPC Crew)"
    and kmow.draw.label == "Draw a mow area" and kw.draw.label == "Water window (NPC Crew)")
  expect("B Plant trees says it grows trees and does not clear them", kp.line:find("grows new trees", 1, true) ~= nil
    and kp.line:find("does not cut down", 1, true) ~= nil, kp.line)
  expect("B Wood yard says the logs stay there, nothing fetches them, and where logs go without one",
    ky.shared == true and ky.line:find("logs stay there", 1, true) ~= nil and ky.line:find("nothing brings them", 1, true) ~= nil
      and ky.line:find("drop crate", 1, true) ~= nil and ky.line:find("Empire storage", 1, true) ~= nil, ky.line)
  expect("B Clear trees says it fells wild trees, not planted ones", kc.line:find("Fells the wild trees", 1, true) ~= nil, kc.line)
  local a1 = kc.areas[1] or {}
  expect("B a clear area: its name, size, where (no coordinates) and who works it", a1.id == clear1.fid and a1.name == "Clearing 1"
    and a1.size == "40 x 30 tiles" and a1.where == "75 tiles north-east of the base" and has(a1.workers, "Hal") and #a1.workers == 1,
    tostring(a1.name) .. " | " .. tostring(a1.size) .. " | " .. tostring(a1.where))
  expect("B a plant area keeps its own name; nobody works it", kp.areas[1] and kp.areas[1].name == "Orchard"
    and kp.areas[1].where == "At the base" and #kp.areas[1].workers == 0)
  expect("B the wood yard: its foresters (logs from)", ky.areas[1] and ky.areas[1].name == "Wood yard 1" and has(ky.areas[1].workers, "Hal")
    and ky.areas[1].where == "28 tiles west of the base", tostring(ky.areas[1] and ky.areas[1].where))
  expect("B the fishing spot: its fisher, south; the crate note", kf.areas[1] and kf.areas[1].name == "Fishing spot 1"
    and kf.areas[1].where == "66 tiles south of the base" and has(kf.areas[1].workers, "Ivy") and kf.note == "No fish crate set yet."
    and kf.extra[1] and kf.extra[1].key == "crate", tostring(kf.areas[1] and kf.areas[1].where))
  expect("B the field: its farmer", kfa.areas[1] and kfa.areas[1].name == "Field 1" and kfa.areas[1].size == "10 x 10 tiles"
    and has(kfa.areas[1].workers, "Zoe"))
  expect("B pens: the game's name or Pen n, how far, the keeper; no Delete", kpen.noDelete == true and kpen.areas[1].name == "Goat pen"
    and kpen.areas[1].where == "31 tiles from the base" and has(kpen.areas[1].workers, "Zoe") and kpen.areas[2].name == "Pen 2"
    and kpen.areas[2].where == "At the base")
  expect("B mow area: one shared renewable-feed area, with size and no worker picker", kmow.shared == true and kmow.areas[1]
    and kmow.areas[1].id == "mow" and kmow.areas[1].size == "20 x 20 tiles" and #kmow.areas[1].workers == 0
    and kmow.line:find("Renewable animal feed", 1, true) == 1)
  expect("B water runs: the places to fill; the boil spot button", kw.areas[1] and kw.areas[1].name == "Water list 1"
    and kw.areas[1].size == "3 places to fill" and #kw.areas[1].workers == 0 and kw.extra[1] and kw.extra[1].key == "boil")
  local coords = false
  for _, k in ipairs(v.kinds) do
    for _, ar in ipairs(k.areas) do
      for _, s in ipairs({ar.name, ar.size or "", ar.where or ""}) do if s:find("%d%d%d,") or s:find("540") or s:find("500,") then coords = true end end
    end
  end
  expect("B no coordinates anywhere", not coords)
  B.fishCrate = "bin:1"
  expect("B the fish crate set: said", kindOf(M.workAreas(P), "fish").note == "The fish crate is set.")
  -- two bases: the one with most crew first; a base asked for by key
  local B2, BK2 = W.site(900, 900)
  W.npc("Ned", B2)
  local v2 = M.workAreas(P)
  expect("B two bases: most crew first", #v2.bases == 2 and v2.bases[1].sk == BK and v2.bases[2].sk == BK2 and v2.sk == BK)
  local v3 = M.workAreas(P, BK2)
  expect("B a base asked for: its areas", v3.sk == BK2 and #kindOf(v3, "clear").areas == 0)
  -- nobody at a base
  local keepCrew = W.crew
  W.crew = {}
  local v4 = M.workAreas(P)
  expect("B nobody at a base: said, every kind still listed", v4.sk == nil and type(v4.why) == "string"
    and v4.why:find("No crew base yet", 1, true) == 1 and #v4.kinds == 8)
  W.crew = keepCrew

  -- ===== C. areaWorkers: best fit first =====
  local bob, bobZ = W.npc("Bob", B, {prog = "NPCForest", skills = {farming = 0}})
  local list = M.areaWorkers(P, BK, "clear", clear1.fid)
  local names = {}
  for _, c in ipairs(list) do names[#names + 1] = c.name end
  expect("C clear: on it first, then the foresters, then by skill; only crew of that base", table.concat(names, ",") == "Hal,Bob,Zoe,Ivy",
    table.concat(names, ","))
  expect("C clear: why in plain words", list[1].why == "Works it now" and list[1].works == true and list[2].why == "Already a forester"
    and list[3].why:find("Skill", 1, true) == 1)
  local fl = M.areaWorkers(P, BK, "farm", field1.fid)
  expect("C farm: the farmer first, then by farming skill", fl[1].name == "Zoe" and fl[1].works == true and fl[2].name == "Ivy", fl[2] and fl[2].name)
  expect("C the wood yard has no worker pick", #M.areaWorkers(P, BK, "yard", yard1.fid) == 0)
  W.MIDJOB.Bob = true
  local bl = M.areaWorkers(P, BK, "clear", clear1.fid)
  expect("C a busy member says so", bl[2].name == "Bob" and bl[2].busy == "in the middle of something", bl[2].busy)
  W.MIDJOB = {}
  bob.foreign = true
  local nl = M.areaWorkers(P, BK, "clear", clear1.fid)
  local hasBob = false
  for _, c in ipairs(nl) do if c.name == "Bob" then hasBob = true end end
  expect("C a member not yours to command is not offered", not hasBob)
  bob.foreign = nil

  -- ===== D. areaDraw: NPC Crew's own tool for each kind =====
  local function draw(kind, prefer)
    W.begins, W.opened = {}, {}
    W.tool = nil
    return M.areaDraw(P, BK, kind, prefer)
  end
  local d1, d2, d3 = draw("clear")
  local bg = W.begins[1] or {}
  expect("D clear: NPC Crew's forest tool, kind clear, that base, a forester holds it", d1 == true and d3 == "tool" and bg.tool == "forest"
    and bg.kind == "clear" and bg.pl == P and type(bg.opts) == "table" and bg.opts.sk == BK and (bg.z == halZ or bg.z == bobZ), tostring(d2))
  expect("D it says drag, then Finish", type(d2) == "string" and d2:find("Finish", 1, true) ~= nil, d2)
  draw("plant")
  expect("D plant: the forest tool, kind forest", (W.begins[1] or {}).kind == "forest")
  draw("yard")
  expect("D yard: the forest tool, kind yard", (W.begins[1] or {}).kind == "yard")
  draw("clear", "u-Zoe")
  expect("D the member King came from holds the tool", (W.begins[1] or {}).z == zoeZ)
  local f1, _, f3 = draw("fish")
  local bf = W.begins[1] or {}
  expect("D fish: NPC Crew's area tool for fishing at that base", f1 == true and f3 == "tool" and bf.tool == "zone" and bf.site == B
    and bf.kind == "fish" and type(bf.onDone) == "function")
  draw("farm")
  expect("D farm: the area tool for a field; no crop window", (W.begins[1] or {}).kind == "farm" and #W.opened == 0)
  draw("mow")
  expect("D mow: NPC Crew's shared area tool at that base", (W.begins[1] or {}).kind == "mow"
    and (W.begins[1] or {}).site == B)
  local p1, p2, p3 = draw("pen")
  expect("D pen: NPC Crew's Animals tab, no tool, says the game's tool draws it", p1 == true and p3 == nil and #W.begins == 0
    and W.opened[1] == "beacon " .. BK .. " animals" and tostring(p2):find("animal zone tool", 1, true) ~= nil, p2)
  local w1, _, w3 = draw("water")
  expect("D water: NPC Crew's water window for a member there, no tool", w1 == true and w3 == nil and #W.begins == 0
    and (W.opened[1] or ""):find("water ", 1, true) == 1)
  W.opened = {}
  local e1 = M.areaExtra(P, BK, "fish", "crate")
  local e2 = M.areaExtra(P, BK, "water", "boil")
  expect("D the fish crate: NPC Crew's Fishing tab; the boil spot: its boil window", e1 == true and e2 == true
    and W.opened[1] == "beacon " .. BK .. " fishing" and (W.opened[2] or ""):find("boil ", 1, true) == 1)
  local savedWw = BanditsNPCWaterWindow
  BanditsNPCWaterWindow = nil
  local m1, m2 = draw("water")
  expect("D NPC Crew's window missing: said plainly", m1 == false and m2 == "NPC Crew's water window isn't there.", m2)
  BanditsNPCWaterWindow = savedWw
  local u1 = draw("nonsense")
  local o1, o2 = M.areaDraw(P, tk(1, 1), "clear")
  expect("D an unknown kind or a base not loaded: said, no tool", u1 == false and o1 == false
    and tostring(o2):find("isn't loaded", 1, true) ~= nil and #W.begins == 0)
  W.tool = nil
  M._flow = nil

  -- ===== E. Finish and Esc: the window opens again =====
  shows, dialogs = {}, {}
  draw("clear")
  NOW = NOW + 60000
  local c1, c2 = W.finishForest(550, 420, 559, 429)
  sh = lastShow()
  expect("E Finish: NPC Crew's own commit (clear kind) answers as before", W.called("Hal:Commit fclear") or W.called("Bob:Commit fclear"))
  expect("E Finish: the window opens on Clear trees, the new area picked, its worker pick open", c1 == true and #shows == 1
    and sh.kind == "clear" and sh.sk == BK and sh.id == c2 and sh.pick == true and sh.ok == true
    and sh.msg == "Clear trees drawn. Pick who works it.", tostring(sh.msg))
  expect("E NPC Crew's \"start now?\" question is closed (King picks the worker in our tab)", dialogs[1] and dialogs[1].destroyed == true)
  tick()
  expect("E the tool's own close after Finish is not a cancel", #shows == 1 and M._flow == nil)
  draw("plant")
  W.finishForest(600, 600, 605, 605)
  expect("E plant: the window on Plant trees with the pick open", lastShow().kind == "plant" and lastShow().pick == true)
  draw("yard")
  W.finishForest(470, 520, 474, 524)
  expect("E yard: no worker pick (every forester stacks there), said", lastShow().kind == "yard" and lastShow().pick == false
    and tostring(lastShow().msg):find("Every forester", 1, true) ~= nil)
  -- out of the work range: said in plain words, no pick
  draw("clear")
  W.RANGE = {worst = 112, bad = {"far"}}
  W.finishForest(620, 500, 640, 520)
  sh = lastShow()
  expect("E outside the work range: how far, the limit, no pick", sh.ok == false and sh.pick == false and type(sh.msg) == "string"
    and sh.msg:find("112 tiles", 1, true) ~= nil and sh.msg:find("the limit is 75", 1, true) ~= nil, tostring(sh.msg))
  W.RANGE = {}
  -- NPC Crew's "too far" keeps its tool open (no answer yet); its refusal is said
  draw("clear")
  local before = #shows
  W.COMMIT.code = "far"
  W.finishForest(600, 500, 605, 505)
  expect("E NPC Crew's tool stays open after its own \"too far\": the window waits", #shows == before)
  W.COMMIT.code = "denied"
  W.tool = W.begins[1]
  W.finishForest(500, 500, 505, 505)
  expect("E NPC Crew refuses the area: the window opens, the reason in plain words", #shows == before + 1
    and lastShow().ok == false and tostring(lastShow().msg):find("not yours to command", 1, true) ~= nil, lastShow().msg)
  W.COMMIT.code = nil
  tick()
  -- Esc: the window opens again on the next tick, saying nothing was drawn
  draw("clear")
  before = #shows
  W.escape()
  expect("E Esc: nothing until the tick (the tool's Finish also cancels first)", #shows == before)
  tick()
  expect("E Esc: the window opens again, Nothing drawn", #shows == before + 1 and lastShow().msg == "Nothing drawn."
    and lastShow().kind == "clear" and M._flow == nil)
  -- a draw that is not ours (no button, or long ago) goes through untouched
  before = #shows
  local nd = #dialogs
  W.tool = {tool = "forest", z = halZ, kind = "clear", opts = {sk = BK}}
  W.finishForest(700, 700, 705, 705)
  expect("E a draw from NPC Crew's own window: its commit only, nothing of ours", #shows == before and dialogs[nd + 1]
    and not dialogs[nd + 1].destroyed)
  draw("clear")
  NOW = NOW + 3600000
  W.finishForest(710, 710, 715, 715)
  tick()
  expect("E a draw an hour after the button: not ours", #shows == before)
  M._flow = nil
  -- the area tool: Finish saves, cancels, then answers
  draw("fish")
  local fz = W.finishZone(500, 580, 510, 590)
  tick()
  sh = lastShow()
  expect("E fish Finish: the window on Fishing spot, the new spot picked, the pick open; no Nothing drawn", sh.kind == "fish" and sh.pick == true
    and sh.id ~= nil and sh.id == ("z" .. fz.parts[1].x1 .. "_" .. fz.parts[1].y1 .. "_0") and sh.msg == "Fishing spot drawn. Pick who works it."
    and #shows == before + 1, tostring(sh.msg))
  draw("farm")
  local fa = W.finishZone(470, 470, 479, 479)
  tick()
  expect("E farm Finish: the window on Farm field with the new field", lastShow().kind == "farm" and lastShow().id == fa.fid and lastShow().pick == true
    and #W.opened == 0)
  draw("mow")
  local oldMowParts = #mow1.parts
  local mz = W.finishZone(550, 500, 559, 509)
  tick()
  expect("E mow Finish: an existing shared area extends, with no worker pick", mz == mow1 and #mow1.parts == oldMowParts + 1
    and lastShow().kind == "mow" and lastShow().id == "mow" and lastShow().pick == false
    and lastShow().msg == "Mow area drawn. Animal keepers at this base share it.")
  draw("farm")
  W.escape()
  tick()
  expect("E farm Esc: Nothing drawn", lastShow().msg == "Nothing drawn." and lastShow().kind == "farm")
  -- an area tool answer with nothing new saved
  draw("fish")
  local t = W.tool
  BanditsNPCZoneCursor.Cancel()
  t.onDone(B, "fish")
  tick()
  expect("E the area tool saved nothing: said, no pick", lastShow().pick == false and tostring(lastShow().msg):find("Nothing new", 1, true) == 1)

  -- ===== F. areaAssign: assign, then start, in NPC Crew's order =====
  W.calls = {}
  local g1, g2 = M.areaAssign(P, BK, "clear", clear1.fid, "u-Zoe", done)
  expect("F clear: ForestAssign c, then RequestOrder, then ApplyOrder", g1 == true and W.at("Zoe:ForestAssign c " .. clear1.fid) > 0
    and W.at("Zoe:ForestAssign c " .. clear1.fid) < W.at("Zoe:RequestOrder NPCForest")
    and W.at("Zoe:RequestOrder NPCForest") < W.at("Zoe:ApplyOrder NPCForest") and W.prog(zoeZ) == "NPCForest", table.concat(W.calls, ","))
  expect("F clear: the answer", g2 == "Zoe clears trees there now.", g2)
  expect("F clear: saved (Persistence)", W.called("Zoe:Record empirejobs"))
  local pl1 = kindOf(M.workAreas(P), "plant").areas[1]
  W.calls = {}
  M.areaAssign(P, BK, "plant", pl1.id, "u-Ivy", done)
  expect("F plant: ForestAssign f", W.called("Ivy:ForestAssign f " .. pl1.id) and W.prog(ivyZ) == "NPCForest")
  -- busy: NPC Crew asks first; the answer comes later
  W.MIDJOB.Hal = true
  W.calls, answers = {}, {}
  local h1, h2 = M.areaAssign(P, BK, "clear", clear1.fid, "u-Hal", done)
  expect("F busy: they have it, NPC Crew asks first (nothing started yet)", h1 == true and h2:find("NPC Crew asks", 1, true) ~= nil
    and not W.called("Hal:ApplyOrder NPCForest") and #answers == 0, h2)
  W.answerYes()
  expect("F busy, answered yes: the later answer", #answers == 1 and answers[1].ok == true
    and answers[1].msg:find("once they finish", 1, true) ~= nil, answers[1] and answers[1].msg)
  W.MIDJOB = {}
  -- NPC Crew refuses the area
  W.COMMIT.assign = "notyourbase"
  W.calls = {}
  local q1, q2 = M.areaAssign(P, BK, "clear", clear1.fid, "u-Bob", done)
  expect("F refused: the reason, nothing started", q1 == false and q2:find("not your base", 1, true) ~= nil
    and not W.called("Bob:RequestOrder NPCForest"), q2)
  W.COMMIT.assign = nil
  W.calls = {}
  local s1, s2 = M.areaAssign(P, BK, "fish", "z500_560_0", "u-Bob", done)
  expect("F fish: OrderFish (a fisher works every spot of the base)", s1 == true and W.called("Bob:OrderFish") and W.prog(bobZ) == "NPCFish"
    and s2 == "Bob fishes at this base now.", s2)
  W.calls = {}
  local fr1, fr2 = M.areaAssign(P, BK, "farm", field1.fid, "u-Ivy", done)
  expect("F farm: RequestFarm for that field, started", fr1 == true and W.called("Ivy:RequestFarm " .. field1.fid)
    and W.at("Ivy:RequestFarm " .. field1.fid) < W.at("Ivy:ApplyOrder NPCFarm") and ivy.farm.z[field1.fid] == true
    and fr2 == "Ivy farms there now.", fr2)
  W.calls = {}
  local lv1 = M.areaAssign(P, BK, "pen", "520_480_0", "u-Hal", done)
  expect("F pen: RequestLivestock for that pen", lv1 == true and W.called("Hal:RequestLivestock 520_480_0") and W.prog(halZ) == "NPCLivestock")
  W.MIDJOB.Ivy = true
  answers = {}
  local fb1, fb2 = M.areaAssign(P, BK, "farm", field1.fid, "u-Ivy", done)
  W.answerYes()
  expect("F farm busy: asks first, then the answer", fb1 == true and fb2:find("NPC Crew asks", 1, true) ~= nil and #answers == 1
    and answers[1].ok == true, fb2)
  W.MIDJOB = {}
  W.calls = {}
  local wa1 = M.areaAssign(P, BK, "water", "w1", "u-Zoe", done)
  expect("F water: WaterAssign, then OrderWater", wa1 == true and W.at("Zoe:WaterAssign w1") > 0
    and W.at("Zoe:WaterAssign w1") < W.at("Zoe:OrderWater"))
  local y1 = M.areaAssign(P, BK, "yard", yard1.fid, "u-Zoe", done)
  local f9, f10 = M.areaAssign(P, BK, "clear", clear1.fid, "u-Nobody", done)
  expect("F the yard takes nobody; a member not nearby is said", y1 == false and f9 == false and f10:find("isn't nearby", 1, true) ~= nil)
  -- 85_CrewNearBase's rule (2 Dec 2026, Charles out at 5905,5300): a far clearing is not handed out, and the Work areas
  -- tab says so under it; without 85 nothing changes
  EmpireCrewNear = {areaNear = function(site, zn) return zn.fid ~= clear1.fid end,
    farWord = function(site, zn) if zn.fid == clear1.fid then return "too far out, the foresters skip it" end return nil end}
  W.calls = {}
  local n1, n2 = M.areaAssign(P, BK, "clear", clear1.fid, "u-Zoe", done)
  local farAr = nil
  for _, ar in ipairs(kindOf(M.workAreas(P), "clear").areas) do if ar.id == clear1.fid then farAr = ar end end
  EmpireCrewNear = nil
  expect("F a far clearing: not handed out, said plainly", n1 == false and n2 == "That area is too far from the base: foresters"
    .. " work only near it. Draw one nearer." and not W.called("Zoe:ForestAssign c " .. clear1.fid), n2)
  expect("F a far clearing: the Work areas tab says it is skipped", farAr ~= nil
    and tostring(farAr.where):find(": too far out, the foresters skip it", 1, true) ~= nil, farAr and farAr.where)

  -- ===== G. areaDelete =====
  W.calls = {}
  local x1d, x2d = M.areaDelete(P, BK, "clear", clear1.fid)
  expect("G clear: NPC Crew's forest delete, said", x1d == true and W.called("ForestZoneDelete " .. clear1.fid) and x2d == "Clearing 1 deleted.", x2d)
  local still = false
  for _, ar in ipairs(kindOf(M.workAreas(P), "clear").areas) do if ar.id == clear1.fid then still = true end end
  expect("G ... and it is gone from the list", not still)
  local fishId = kindOf(M.workAreas(P), "fish").areas[1].id
  local fd = M.areaDelete(P, BK, "fish", fishId)
  expect("G fish: Zones.Remove of that spot", fd == true and W.called("Zones.Remove fish " .. tostring(fish1.fid)))
  local fdd = M.areaDelete(P, BK, "farm", field1.fid)
  expect("G farm: Zones.Remove of that field (SiteRules.FarmZoneById)", fdd == true and W.called("Zones.Remove farm " .. field1.fid))
  local md = M.areaDelete(P, BK, "mow", "mow")
  expect("G mow: Zones.Remove of the shared renewable-feed area", md == true and W.called("Zones.Remove mow " .. mow1.fid))
  local wd = M.areaDelete(P, BK, "water", "w1")
  expect("G water: WaterListDelete", wd == true and W.called("WaterListDelete w1"))
  local pd1, pd2 = M.areaDelete(P, BK, "pen", "520_480_0")
  expect("G pen: not here (the game's own tool)", pd1 == false and pd2:find("animal zone tool", 1, true) ~= nil)
  local gd1, gd2 = M.areaDelete(P, BK, "clear", "nope")
  expect("G an area already gone: said", gd1 == false and gd2 == "That area is gone already.")
  -- the base's next step with no member in hand: nobody loaded, nothing (an entry out of range keeps its body in
  -- NPC Crew's list; it is still not standing in the base)
  local col = BanditsNPC.Squad.Collect
  BanditsNPC.Squad.Collect = function() return {{brain = hal, zombie = halZ, away = true}} end
  expect("G nobody loaded at a base (out of range, even with a body): no step", M.baseStep(P, nil, "animals") == nil)
  BanditsNPC.Squad.Collect = col
  W.crew = {}
  expect("G nobody loaded at a base: no step", M.baseStep(P, nil, "animals") == nil)
  expect("G one console line per area deleted", lastLine("work area deleted: Clear trees Clearing 1") ~= nil)
end

suite(SRC, realExpect)

-- ===================== mutations =====================
local function probe(src)
  local bad = 0
  local okR, err = pcall(suite, src, function(nm, c) if not c then bad = bad + 1 end end)
  return okR and bad == 0, err
end
realExpect("M the probe passes on the real source", probe(SRC) == true)
local MUTANTS = {
  {"the forest refusal loses its button", 'return false, "mark trees to clear", act("forest", a, ctx)', 'return false, "mark trees to clear"'},
  {"the forester's button draws planting", 'SETUP.forest = route("clear", "Draw where to clear trees",', 'SETUP.forest = route("plant", "Draw where to clear trees",'},
  {"a refusal button draws a field itself", 'SETUP.field = route("farm", "Draw a farm field",', 'SETUP.field = route("crop", "Draw a farm field",'},
  {"jobOpen drops the step", "act = ok and nxt or nil }", "act = nil }"},
  {"assignOne drops the step", 'tostring(r and r.why or "no reason given"), r and r.act or nil', 'tostring(r and r.why or "no reason given")'},
  {"clear drawn as planting", '{ key = "clear", title = "Clear trees", tool = "forest", cursor = "clear",', '{ key = "clear", title = "Clear trees", tool = "forest", cursor = "forest",'},
  {"a clear area given in the plant slot", 'cursor = "clear", fz = "fclear", slot = "c",', 'cursor = "clear", fz = "fclear", slot = "f",'},
  {"the tool opens without the base", "C.Begin(player, z, K.cursor, { sk = sk })", "C.Begin(player, z, K.cursor, {})"},
  {"Finish doesn't open the window again", "local okD, err = pcall(forestDrawn, a2, fl, zombie, r2, asked)", "local okD, err = true, nil"},
  {"the start-now question left open", "for i = 1, #asked do", "for i = 1, 0 do"},
  {"every forest draw counts as ours", "if not (fl and fl.uid and not extend and uidOf(b) == fl.uid and nowMs() - fl.t <= CFG.FLOW_MS) then",
   "if not fl then"},
  {"a far area opens its pick", "        good = false\n", "\n"},
  {"the yard gets a worker pick", "pick = good and not K.shared", "pick = good"},
  {"Esc doesn't open the window", "        if fl then\n            later(function()", "        if false then\n            later(function()"},
  {"Finish read as Esc", "                if M._flow ~= fl then return end\n", ""},
  {"the area tool's answer never opens the window", "            showAreas(player, { sk = sk, kind = K.key, id = id, pick = id ~= nil and not K.shared,",
   "            local _ = ({ sk = sk, kind = K.key, id = id, pick = id ~= nil and not K.shared,"},
  {"assign doesn't start the job", "            pcall(I.ApplyOrder, z, K.prog)\n", "\n"},
  {"assign skips NPC Crew's question", "        I.RequestOrder(z, K.prog, function()", "        (function(_, _, f) f() end)(z, K.prog, function()"},
  {"fishing never sent", "pcall(function() ok = I.OrderFish(z, sk) and true or false end)", "ok = true"},
  {"the water run never started", "        pcall(I.OrderWater, z)\n", "\n"},
  {"delete does nothing", "pcall(function() ok, code = I.ForestZoneDelete(sk, hit.id) end)", "ok = true"},
  {"the workers not best fit first", "        if x.works ~= y.works then return x.works end\n        if x.doing ~= y.doing then return x.doing end\n        return x.lv > y.lv",
   "        return false"},
  {"another base's crew offered", "        if home == sk and mine then", "        if mine then"},
  {"the job called forestry again", 'word = "forester"', 'word = "forestry"'},
  {"the crate step opens the Animals tab", 'if not beaconTab(c, "storage") then return false, "NPC Crew\'s Storage tab didn\'t open" end\n        return true, "NPC Crew\'s Storage tab is open: press Set intake',
   'if not beaconTab(c, "animals") then return false, "NPC Crew\'s Storage tab didn\'t open" end\n        return true, "NPC Crew\'s Storage tab is open: press Set intake'},
  {"a far clearing handed out", "            if zn and not areaIsNear(site, zn) then", "            if false then"},
  {"a far clearing not marked in Work areas", "if fw then ar.where = (ar.where and (ar.where .. \": \") or \"\") .. fw end", ""},
  {"the base step takes a member out of range", "if z and not entries[i].away then site, sk = baseOf(a, z) end", "if z then site, sk = baseOf(a, z) end"},
}
for _, mu in ipairs(MUTANTS) do
  local a, b = SRC:find(mu[2], 1, true)
  if not a then realExpect("M mutation '" .. mu[1] .. "' applies", false)
  else realExpect("M mutation '" .. mu[1] .. "' is caught", probe(SRC:sub(1, a - 1) .. mu[3] .. SRC:sub(b + 1)) == false) end
end

realprint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then os.exit(1) end
