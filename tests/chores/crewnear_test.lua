-- Mock test for 85_CrewNearBase.lua (2 Dec 2026): a forester works only areas inside or next to the crew base, one
-- with none goes home and the crew window says so, a member found far out is brought back while King is in the base.
-- King: "like i just had charles davis crew like so far away from the base wtf? i never sent hm out? he is the forester
--        wtf?" (post 5905,5300; the base area 6040-6127 x 5190-5262, the beacon at 6080,5240).
-- NPC Crew is a stand-in: ForestZones.Work answers as ForestZones.lua:430 does (the block's area, else the assignment
-- brain.forester f/c at its site, else the old legacy rectangles; why noassign/gone when nothing), Interact.SendHome
-- (Interact.lua:5911) sets NPCRelax, Persistence.Unstuck (:10012) puts the post next to King.
-- Each scenario is a function; the mutations at the end break one rule each in 85 and must make a scenario fail.
-- Run: NODE_PATH=$HOME/node_modules node tests/chores/runner.js EmpireQoL/42/media/lua/client/85_CrewNearBase.lua \
--          tests/chores/crewnear_test.lua
local lines = {}
local realprint = print
function print(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end; lines[#lines + 1] = table.concat(t, " ") end
local function lastLine(pat) for i = #lines, 1, -1 do if lines[i]:find(pat, 1, true) then return lines[i] end end return nil end
local function linesWith(pat) local k = 0; for i = 1, #lines do if lines[i]:find(pat, 1, true) then k = k + 1 end end return k end
local n, fails = 0, 0
local MUTE = false
local function expect(name, c, info)
  n = n + 1
  if c then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name .. (info and (" -- " .. tostring(info)) or "")) end
end
local function chk(name, c, info) c = c and true or false; if not MUTE then expect(name, c, info) end return c end
local function noShe() for i = 1, #lines do local l = " " .. lines[i]:lower() .. " "
  if l:find("[^%a]she[^%a]") or l:find("[^%a]her[^%a]") then return false end end return true end

-- ---- the game ----
local mp = false
function isClient() return mp end
function isServer() return false end
local ms, gmin = 0, 0
function getTimestampMs() return ms end
function getGameTime() return {getWorldAgeHours = function() return gmin / 60 end} end
local md = {}
ModData = {exists = function(k) return md[k] ~= nil end, get = function(k) return md[k] end,
  getOrCreate = function(k) md[k] = md[k] or {}; return md[k] end}
Events = {OnGameStart = {Add = function() end}, EveryOneMinute = {Add = function() end}}

-- King
local king = {}
local player = {}
function player:getX() return king.x end
function player:getY() return king.y end
function player:isAsleep() return king.asleep == true end
function player:getVehicle() return king.car end
function getSpecificPlayer() return player end
local inBase = true
EmpireBases = {activeBase = function() return inBase and {x1 = 6040, y1 = 5190, x2 = 6127, y2 = 5262} or nil end}

-- ---- NPC Crew stand-in ----
local SK = "6080,5240,0"
local SITE, sites, siteList
local sendCalls, unstuckCalls, unstuckResult, cool, warm
local bodies = {}
local FZ, NC = nil, {}
local function buildNC()
  SITE = {x = 6080, y = 5240, z = 0, zones = {}, base = {{x1 = 6040, y1 = 5190, x2 = 6127, y2 = 5262}}}
  sites = {[SK] = SITE}
  siteList = {SITE}
  sendCalls, unstuckCalls, unstuckResult, cool, warm = {}, {}, nil, {}, false
  FZ = {KIND_PLANT = "forest", KIND_CLEAR = "fclear", KIND_YARD = "fyard"}
  function FZ.Site(sk) return sites[sk] end
  local function siteOf(s) if type(s) == "string" then return sites[s] end return s end
  function FZ.ZonesOf(s, kind)
    local out = {}
    s = siteOf(s)
    for _, zn in ipairs((s and s.zones) or {}) do if kind == nil or zn.kind == kind then out[#out + 1] = zn end end
    return out
  end
  function FZ.ZoneById(s, fid, kind) for _, zn in ipairs(FZ.ZonesOf(s, kind)) do if zn.fid == fid then return zn end end return nil end
  function FZ.Rect(zn) local p = zn.parts[1]; return {x1 = p.x1, y1 = p.y1, x2 = p.x2, y2 = p.y2, z = 0, kind = zn.kind, fid = zn.fid} end
  function FZ.Name(zn) return zn.name end
  function FZ.WhyText(why) return ({noassign = "No area assigned.", gone = "The area is gone."})[why] or ("why " .. tostring(why)) end
  function FZ.Work(brain, blk)                                       -- ForestZones.lua:430, its order
    local out = {}
    if type(brain) ~= "table" then out.why = "noassign"; return out end
    local fo = brain.forester
    if type(fo) ~= "table" or type(fo.s) ~= "string" then fo = nil end
    local sk = fo and fo.s or nil
    out.sk = sk
    local site = sk and sites[sk] or nil
    out.site = site
    local gone = false
    if fo and type(fo.f) == "string" and site then
      local zn = FZ.ZoneById(site, fo.f, "forest")
      if zn then out.plant = FZ.Rect(zn); out.plantId = zn.fid else gone = true end
    elseif brain.legacy and brain.legacy.plant then
      out.plant = brain.legacy.plant; out.plantLegacy = true
    end
    if fo and type(fo.c) == "string" and site then
      local zn = FZ.ZoneById(site, fo.c, "fclear")
      if zn then out.clear = FZ.Rect(zn); out.clearId = zn.fid else gone = true end
    elseif brain.legacy and brain.legacy.clear then
      out.clear = brain.legacy.clear; out.clearLegacy = true
    end
    if out.plant or out.clear then return out end
    out.why = gone and "gone" or "noassign"
    return out
  end
  NC.Work, NC.WhyText = FZ.Work, FZ.WhyText
  local Base = {}
  function Base.Zone(site) return site and site.base and {kind = "base", parts = site.base} or nil end
  function Base.SiteUsable() return true end
  function Base.SiteFor() return SITE end
  local R = {AllSites = function() return siteList end}
  local P = {pending = {}, awaiting = {}}
  function P.LoadedOf(set) local out = {}; for uid in pairs(set) do if bodies[uid] then out[uid] = {bodies[uid]} end end return out end
  function P.UnstuckCooldownLeft(uid) return cool[uid] or 0 end
  function P.InWarmup() return warm end
  function P.Unstuck(uid)                                            -- Persistence.lua:10012, the no-body path
    unstuckCalls[#unstuckCalls + 1] = uid
    if unstuckResult then return unstuckResult[1], unstuckResult[2] end
    local e = md.TrueCompanionsRoster[uid]
    e.post = {x = king.x + 1, y = king.y, z = 0}
    return true, "respawned"
  end
  local I = {}
  function I.SendHome(z, site, say)                                  -- Interact.lua:5911
    sendCalls[#sendCalls + 1] = {uid = z.brain.npcUid, site = site, say = say}
    local r = z.sendResult
    if r then return r[1], r[2] end
    z.brain.program = {name = "NPCRelax"}
    return true
  end
  BanditsNPC = {ForestZones = FZ, Base = Base, BeaconRegistry = R, Persistence = P, Interact = I,
    IsMine = function(b) return b.mine ~= false end,
    ResolvedProgram = function(b) return b.program and b.program.name or nil end}
end
BanditBrain = {Get = function(z) return z and z.brain end}

local function area(kind, fid, name, x1, y1, x2, y2)
  local zn = {kind = kind, fid = fid, name = name, parts = {{x1 = x1, y1 = y1, x2 = x2, y2 = y2}}}
  table.insert(SITE.zones, zn)
  return zn
end
local function member(name, o)
  o = o or {}
  local uid = "uid-" .. name
  local b = {fullname = name, npcUid = uid, program = {name = o.prog or "NPCForest"}, recruited = true}
  if o.f or o.c then b.forester = {s = SK, f = o.f or false, c = o.c or false} end
  b.legacy = o.legacy
  md.TrueCompanionsRoster = md.TrueCompanionsRoster or {}
  md.TrueCompanionsRoster[uid] = {brain = b, post = o.post}
  if o.at then
    local z = {brain = b, x = o.at[1], y = o.at[2]}
    function z:getX() return self.x end
    function z:getY() return self.y end
    function z:getZ() return 0 end
    bodies[uid] = z
  end
  return b, uid
end

-- ---- the file ----
local CUR = SRC
local M
local function load85()
  EmpireCrewNear = nil
  assert(load(CUR, "85_CrewNearBase"))()
  M = EmpireCrewNear
end
local function reset()
  lines, md, bodies, mp, inBase = {}, {}, {}, false, true
  king.x, king.y, king.asleep, king.car = 6097, 5259, false, nil
  ms, gmin = 100000, 600
  EmpireWoodYard = nil
  EmpireCrewWork = {}
  buildNC()
  load85()
end
local function pass(sec) ms = ms + (sec or 10) * 1000; gmin = gmin + (sec or 10) / 6; M.pass() end
local function work(b) return FZ.Work(b) end

local SC = {}

-- 1. Charles: a forester whose only clearing lies ~150 tiles west of the base, his post out there, no body
function SC.charles()
  reset()
  area("fclear", "C1", "Clearing 1", 5890, 5290, 5920, 5310)
  local b, uid = member("Charles Davis", {c = "C1", post = {x = 5905, y = 5300, z = 0}})
  local ok = true
  local w = work(b)
  ok = chk("charles: the far clearing is dropped from NPC Crew's answer, why = far", w.clear == nil and w.clearId == nil
    and w.why == "far", tostring(w.why)) and ok
  ok = chk("charles: NPC Crew's own stop words say it plainly", FZ.WhyText("far") == "No clearing near the base: draw one in"
    .. " Work areas." and FZ.WhyText("gone") == "The area is gone.") and ok
  work(b); work(b)
  ok = chk("charles: one console line for the dropped area (name, where, how far)", linesWith("[EmpireCrewNear] Charles Davis:"
    .. " Clearing 1 (5890,5290 to 5920,5310) lies 150 tiles past the base (60 at most): skipped, foresters work only near the"
    .. " base.") == 1, lastLine("Charles")) and ok
  ok = chk("charles: the Work areas tab says the clearing is too far out", M.farWord(SITE, SITE.zones[1]) == "too far out, the"
    .. " foresters skip it") and ok
  lines = {}
  M.far = {}                                                        -- the pass finds why on its own
  pass(10)
  ok = chk("charles: the far line (name, post, how far, job, why)", linesWith("[EmpireCrewNear] Charles Davis is far from the"
    .. " base: post 5905,5300,0, 135 tiles past the base, 196 from you (not in the world); job: forestry; why: their area"
    .. " Clearing 1 lies out there (skipped now).") == 1, lastLine("far from")) and ok
  pass(10); pass(10); pass(10)
  ok = chk("charles: said once, nothing moved before a minute", linesWith("is far from the base") == 1 and #unstuckCalls == 0) and ok
  pass(40)
  ok = chk("charles: after a minute, brought back once through NPC Crew's Bring here", #unstuckCalls == 1
    and lastLine("[EmpireCrewNear] Charles Davis: brought back next to you (NPC Crew's Bring here) from 5905,5300,0; job kept:"
      .. " forestry.") ~= nil, lastLine("Charles")) and ok
  pass(70)
  ok = chk("charles: next to King now, no second move or far line", #unstuckCalls == 1 and linesWith("is far from the base") == 1) and ok
  -- NPC Crew rebuilds him next to King: a forester with nothing near goes to relax at the base
  local post = md.TrueCompanionsRoster[uid].post
  member("Charles Davis", {c = "C1", post = post, at = {post.x, post.y}})
  b = md.TrueCompanionsRoster[uid].brain
  M.far = {}
  local t0, k0 = EmpireCrewWork.statusOf(b, bodies[uid])
  ok = chk("charles: rebuilt as a forester, the row says why he stands still", t0 == "needs you: no clearing near the base:"
    .. " draw one in Work areas" and k0 == "needs", t0) and ok
  pass(10)
  ok = chk("charles: sent to relax at the base through NPC Crew's Send home, with one line", #sendCalls == 1
    and sendCalls[1].site == SITE and sendCalls[1].say == false and b.program.name == "NPCRelax"
    and lastLine("[EmpireCrewNear] Charles Davis (forester): no clearing or planting area near the base (Clearing 1 lies 150"
      .. " tiles past the base): sent to relax at the base. Draw one near the base in Work areas.") ~= nil, lastLine("Charles")) and ok
  local t1, k1 = EmpireCrewWork.statusOf(b, bodies[uid])
  ok = chk("charles: the crew window row says what King must do", t1 == "needs you: no clearing near the base: draw one in Work"
    .. " areas" and k1 == "needs", t1) and ok
  -- King draws a clearing just past the base's west edge (near by the edge rule, 89 tiles from the beacon) and assigns it
  area("fclear", "C2", "Clearing 2", 6000, 5200, 6020, 5220)
  ok = chk("charles: a clearing 40 tiles past the edge counts as near", M.farWord(SITE, SITE.zones[2]) == nil) and ok
  b.forester.c = "C2"
  local w2 = work(b)
  ok = chk("charles: assigned the near one, NPC Crew's answer keeps it", w2.clear ~= nil and w2.clearId == "C2" and w2.why == nil) and ok
  local t2 = EmpireCrewWork.statusOf(b, bodies[uid])
  ok = chk("charles: the needs-you note goes once a near area exists", t2 == nil and M.sent[uid] == nil, t2) and ok
  ok = chk("charles: no she/her, no error", noShe() and linesWith("error") == 0) and ok
  return ok
end

-- 2. a forester with a near planting area and a far clearing keeps the planting area; a far old legacy rectangle
--    (no site) is dropped as "their old planting area"; nothing far and nothing to say for a near one
function SC.mixed()
  reset()
  area("forest", "F1", "Grove", 6050, 5200, 6060, 5210)
  area("fclear", "C1", "Clearing 1", 5890, 5290, 5920, 5310)
  local b = member("Lucy Hart", {f = "F1", c = "C1", at = {6070, 5230}})
  local w = work(b)
  local ok = true
  ok = chk("mixed: the near planting area kept, the far clearing dropped, no why", w.plant ~= nil and w.plantId == "F1"
    and w.clear == nil and w.why == nil) and ok
  ok = chk("mixed: one line for the clearing", linesWith("Lucy Hart: Clearing 1 (") == 1) and ok
  pass(10)
  ok = chk("mixed: not sent home (she has work near the base)", #sendCalls == 0 and EmpireCrewWork.statusOf(b, bodies[b.npcUid]) == nil) and ok
  local lb = member("Old Tom", {legacy = {plant = {x1 = 5000, y1 = 5000, x2 = 5010, y2 = 5010}}, at = {6070, 5231}})
  local lw = work(lb)
  ok = chk("mixed: a far legacy rectangle dropped, why = far", lw.plant == nil and lw.plantLegacy == nil and lw.why == "far"
    and linesWith("Old Tom: their old planting area (5000,5000 to 5010,5010) lies") == 1, lastLine("Old Tom")) and ok
  local nb = member("Near Ned", {c = "C9"})
  area("fclear", "C9", "Clearing 9", 6100, 5200, 6110, 5205)
  local nw = work(nb)
  ok = chk("mixed: a near clearing passes untouched, no line", nw.clearId == "C9" and linesWith("Near Ned") == 0) and ok
  return ok
end

-- 3. the walk of a day: night (NPCRoutine), the clearing finished or deleted, the wood yard carrying, a deferred Send
--    home mid-batch, a refused one; at most once an hour each
function SC.lifecycle()
  reset()
  area("fclear", "C1", "Clearing 1", 5890, 5290, 5920, 5310)
  local b, uid = member("Charles Davis", {c = "C1", at = {6070, 5230}})
  local z = bodies[uid]
  EmpireWoodYard = {carrying = function(u) return u == uid end}
  pass(10)
  local ok = chk("life: carrying logs for the wood yard (82), not sent home", #sendCalls == 0)
  EmpireWoodYard = nil
  z.sendResult = {true, "deferred"}
  pass(10)
  ok = chk("life: mid-batch: NPC Crew sends him after the batch, one line", #sendCalls == 1
    and lastLine("Charles Davis (forester): no clearing or planting area near the base (Clearing 1 lies 150 tiles past the"
      .. " base): goes to relax at the base after this batch.") ~= nil) and ok
  pass(10); pass(10)
  ok = chk("life: not sent again within the hour", #sendCalls == 1) and ok
  z.sendResult = {false, "down"}
  pass(3600)
  ok = chk("life: an hour later he is asked again; a refusal is said plainly", #sendCalls == 2
    and lastLine("Charles Davis (forester): no area near the base (Clearing 1 lies 150 tiles past the base), and NPC Crew's"
      .. " Send home said down.") ~= nil, lastLine("Charles")) and ok
  z.sendResult = nil
  pass(3600)
  ok = chk("life: sent home", #sendCalls == 3 and b.program.name == "NPCRelax") and ok
  b.program = {name = "NPCRoutine"}                                  -- night: NPC Crew's routine
  pass(3600)
  ok = chk("life: night (NPCRoutine): not sent again, the note kept", #sendCalls == 3 and M.sent[uid] ~= nil) and ok
  b.program = {name = "NPCForest"}
  SITE.zones = {}                                                   -- King deletes the far clearing
  M.far = {}
  pass(3600)
  ok = chk("life: clearing deleted: NPC Crew's own 'gone' answer, no Send home from us", work(b).why == "gone" and #sendCalls == 3) and ok
  b.program = {name = "NPCWork"}
  pass(10)
  ok = chk("life: another job: the sent note is dropped", M.sent[uid] == nil) and ok
  -- a reload: a fresh session wraps NPC Crew's fresh tables once
  buildNC()
  area("fclear", "C1", "Clearing 1", 5890, 5290, 5920, 5310)
  lines = {}
  load85()
  M.install(); M.install()
  b.forester.c = "C1"
  ok = chk("life: reload: wrapped once, one 'on' line, the rule still holds", M._orig.Work == NC.Work and linesWith("on:") == 1
    and work(b).why == "far") and ok
  return ok
end

-- 4. when a far member is moved, and when not: King away, asleep, in a car, in NPC Crew's warmup; one in the world;
--    King close by; a loot run; a follower; refusals (two tries, a minute apart)
function SC.bring()
  reset()
  area("fclear", "C1", "Clearing 1", 5890, 5290, 5920, 5310)
  local b, uid = member("Charles Davis", {c = "C1", post = {x = 5905, y = 5300, z = 0}})
  inBase = false
  pass(10); pass(70)
  local ok = chk("bring: King away from the base: nothing said, nothing moved", linesWith("far from the base") == 0 and #unstuckCalls == 0)
  inBase = true
  king.asleep = true
  pass(10); pass(70)
  ok = chk("bring: King asleep: said, not moved", linesWith("far from the base") == 1 and #unstuckCalls == 0) and ok
  king.asleep = false; king.car = {}
  pass(70)
  ok = chk("bring: King in a car: not moved", #unstuckCalls == 0) and ok
  king.car = nil; warm = true
  pass(70)
  ok = chk("bring: NPC Crew still warming up after a load: not moved", #unstuckCalls == 0) and ok
  warm = false; cool[uid] = 5
  pass(70)
  ok = chk("bring: NPC Crew's Bring here cooling down: not moved", #unstuckCalls == 0) and ok
  cool[uid] = nil
  king.x, king.y = 5910, 5300                                       -- King walks out to him (NPC Crew's own sweep)
  pass(70)
  ok = chk("bring: King within 25 tiles: left to NPC Crew", #unstuckCalls == 0) and ok
  king.x, king.y = 6097, 5259
  unstuckResult = {false, "dying"}
  pass(70)
  ok = chk("bring: refused: said with the reason, try 1 of 2", #unstuckCalls == 1 and lastLine("Charles Davis: not brought back"
    .. " from 5905,5300,0, NPC Crew said dying (try 1 of 2).") ~= nil, lastLine("Charles")) and ok
  pass(10); pass(10)
  ok = chk("bring: the next try waits a full minute", #unstuckCalls == 1) and ok
  pass(70)
  ok = chk("bring: two tries, then no more this session", #unstuckCalls == 2 and lastLine("Charles Davis: no more tries this"
    .. " session; the roster card's Bring here still works.") ~= nil) and ok
  unstuckResult = nil
  pass(70); pass(70)
  ok = chk("bring: given up: not tried again", #unstuckCalls == 2) and ok
  -- one in the world far out: said, never moved by us
  local wb, wuid = member("Will Field", {c = "C1", at = {5900, 5300}})
  pass(10); pass(70); pass(70)
  ok = chk("bring: one in the world far out: said ('at'), not moved", lastLine("Will Field is far from the base: at"
    .. " 5900,5300,0") ~= nil and #unstuckCalls == 2) and ok
  -- a loot run far out: said with why, not moved; a follower: not far at all
  member("Lou Tran", {prog = "NPCLoot", post = {x = 4000, y = 4000, z = 0}})
  member("Fay Cole", {prog = "NPCCompanion", post = {x = 4000, y = 4001, z = 0}})
  pass(10); pass(70); pass(70)
  ok = chk("bring: a loot run is said with why and never moved", lastLine("Lou Tran is far from the base: post 4000,4000,0")
    ~= nil and (lastLine("Lou Tran is far") or ""):find("job: a loot run; why: sent on a loot run.", 1, true) ~= nil
    and #unstuckCalls == 2) and ok
  ok = chk("bring: a follower is never far", linesWith("Fay Cole") == 0) and ok
  ok = chk("bring: no she/her", noShe()) and ok
  return ok
end

-- 5. the near rule's edges: a small base where only the beacon's 75 tiles reach an area; no base at all (nothing
--    changes); multiplayer (everything passes straight through)
function SC.edges()
  reset()
  local S2 = {x = 7000, y = 7000, z = 0, zones = {}, base = {{x1 = 6995, y1 = 6995, x2 = 7005, y2 = 7005}}}
  sites["7000,7000,0"] = S2
  siteList[#siteList + 1] = S2
  local zn = {kind = "fclear", fid = "C5", name = "Clearing 5", parts = {{x1 = 7070, y1 = 7000, x2 = 7072, y2 = 7002}}}
  local ok = chk("edges: 67 tiles past a small base's edge but 72 from its beacon: near", M.areaNear(S2, zn) == true)
  local zf = {kind = "fclear", fid = "C6", name = "Clearing 6", parts = {{x1 = 7080, y1 = 7000, x2 = 7082, y2 = 7002}}}
  ok = chk("edges: 77 past the edge and 80 from the beacon: far", M.areaNear(S2, zf) == false) and ok
  -- no base known: everything is near
  area("fclear", "C1", "Clearing 1", 5890, 5290, 5920, 5310)
  local b = member("Charles Davis", {c = "C1", post = {x = 5905, y = 5300, z = 0}})
  siteList = {}
  SITE.base = nil
  M.resetCache()
  local w = work(b)
  ok = chk("edges: no base area anywhere: nothing dropped", w.clearId == "C1" and w.why == nil) and ok
  pass(70); pass(70)
  ok = chk("edges: no base area: no far line, nothing moved", linesWith("far from the base") == 0 and #unstuckCalls == 0) and ok
  -- multiplayer
  reset()
  area("fclear", "C1", "Clearing 1", 5890, 5290, 5920, 5310)
  local mb, muid = member("Charles Davis", {c = "C1", post = {x = 5905, y = 5300, z = 0}, at = {6070, 5230}})
  mp = true
  local mw = work(mb)
  pass(70); pass(70)
  ok = chk("edges: multiplayer: NPC Crew's answer untouched, nothing sent, nothing said", mw.clearId == "C1" and mw.why == nil
    and #sendCalls == 0 and #unstuckCalls == 0 and EmpireCrewWork.statusOf(mb, bodies[muid]) == nil
    and linesWith("[EmpireCrewNear] Charles") == 0) and ok
  return ok
end

-- 6. the crew window hook chains: our words first, 76's own (an earlier statusOf) for everyone else
function SC.chain()
  lines, md, bodies, mp, inBase = {}, {}, {}, false, true
  king.x, king.y = 6097, 5259
  EmpireCrewWork = {statusOf = function(b) return "earlier words", "working" end}
  buildNC()
  load85()
  area("fclear", "C1", "Clearing 1", 5890, 5290, 5920, 5310)
  local b, uid = member("Charles Davis", {c = "C1", at = {6070, 5230}})
  local nb, nuid = member("Ned Near", {prog = "NPCWork", at = {6070, 5231}})
  local t1 = EmpireCrewWork.statusOf(b, bodies[uid])
  local t2, k2 = EmpireCrewWork.statusOf(nb, bodies[nuid])
  M.install()
  local t3 = EmpireCrewWork.statusOf(nb, bodies[nuid])
  return chk("chain: ours for the far forester, the earlier hook's for the rest, once after a re-install",
    t1 == "needs you: no clearing near the base: draw one in Work areas" and t2 == "earlier words" and k2 == "working"
      and t3 == "earlier words", tostring(t1) .. " / " .. tostring(t2))
end

local ORDER = {"charles", "mixed", "lifecycle", "bring", "edges", "chain"}
for _, k in ipairs(ORDER) do
  local okS, e = pcall(SC[k])
  if not okS then expect("scenario " .. k .. " runs", false, e) end
end

-- ===================== mutations: each rule, broken, is caught =====================
local function probe(src, scen)
  MUTE = true
  CUR = src
  local okL, res = pcall(SC[scen])
  MUTE = false
  CUR = SRC
  return okL and res == true
end
local allOk = true
for _, k in ipairs(ORDER) do if not probe(SRC, k) then allOk = false end end
expect("M every scenario passes on the real source", allOk)
local MUTANTS = {
  {"a far area kept", "charles", {{"            if not ok then\n                local id = out[kind .. \"Id\"]",
    "            if false then\n                local id = out[kind .. \"Id\"]"}}},
  {"no 'far' why", "charles", {{"if dropped and not (out.plant or out.clear) then out.why = \"far\" end", ""}}},
  {"NPC Crew's stop words not told", "charles", {{"if why == \"far\" then return WHY_TEXT end", ""}}},
  {"the edge rule gone (beacon only)", "charles", {{"if g <= CFG.EDGE then return true, g end", ""}}},
  {"the beacon rule gone (edge only)", "edges", {{"return d <= CFG.RANGE, g", "return false, g"}}},
  {"both kinds dropped for one far area", "mixed", {{"out[kind], out[kind .. \"Id\"], out[kind .. \"Legacy\"] = nil, nil, nil",
    "out.plant, out.clear, out.plantId, out.clearId = nil, nil, nil, nil"}}},
  {"the dropped-area line every time", "charles", {{"if not M.said[k] then", "if true then"}}},
  {"no Send home", "charles", {{"local okC, e = pcall(function() ok, why = a.I.SendHome(z, homeOf(a, z, b), false) end)",
    "local okC, e = true, nil"}}},
  {"Send home every pass", "lifecycle", {{"if s and s.at and t >= s.at and t - s.at < CFG.HOME_MIN then return end", ""}}},
  {"a forester carrying logs sent home", "lifecycle", {{"        if busy then return end\n", ""}}},
  {"the sent note kept on another job", "lifecycle", {{"M.sent[uid] = nil                                  -- another job now", ""}}},
  {"the sent note dropped at night", "lifecycle", {{"rawProg(b) ~= \"NPCRelax\" and rawProg(b) ~= \"NPCRoutine\"", "rawProg(b) ~= \"NPCRelax\""}}},
  {"wrapped twice on a re-install", "lifecycle", {{"if W[k] ~= nil and t[k] == W[k] then return true end", ""}}},
  {"no crew window words", "charles", {{"if w and w.why == \"far\" then return \"needs you: \" .. M.NO_AREA, \"needs\" end", ""}}},
  {"the needs-you note kept after a near area", "charles", {{"if type(fo) == \"table\" and nearAreaAt(fo.s) then", "if false then"}}},
  {"the far line every pass", "charles", {{"            if not m.said then\n", "            if true then\n"}}},
  {"why not looked up for one with no body", "charles", {{"if not M.far[uid] then workOf(b) end", ""}}},
  {"brought back before a minute", "charles", {{"(now - m.since) >= CFG.FAR_MS", "true"}}},
  {"brought back with King away", "bring", {{"    if activeBase(player) then\n", "    if true then\n"}}},
  {"brought back while King sleeps", "bring", {{"and not asleep and not inCar and not warm", "and not inCar and not warm"}}},
  {"brought back with King in a car", "bring", {{"and not asleep and not inCar and not warm", "and not asleep and not warm"}}},
  {"brought back in NPC Crew's warmup", "bring", {{"and not asleep and not inCar and not warm", "and not asleep and not inCar"}}},
  {"brought back on cooldown", "bring", {{"if cool <= 0 then", "if true then"}}},
  {"brought back with King close by", "bring", {{"and dK > CFG.NEAR", ""}}},
  {"one in the world moved", "bring", {{"if not z and BRING[prog or \"\"]", "if BRING[prog or \"\"]"}}},
  {"a loot run moved", "bring", {{"local BRING = { NPCForest = true,", "local BRING = { NPCLoot = true, NPCForest = true,"}}},
  {"a follower read as far", "bring", {{"and not (prog == \"NPCCompanion\" or prog == \"NPCCorpse\")", ""}}},
  {"no try limit", "bring", {{"if m.tries >= CFG.TRIES then", "if false then"}}},
  {"a failed try retried at once", "bring", {{"m.since = now                                -- the next try", "local _ = now -- "}}},
  {"no base: everything far", "edges", {{"local bs = basesFor(site)\n    if #bs == 0 then return true, 0 end",
    "local bs = basesFor(site)\n    if #bs == 0 then return false, 0 end"}}},
  {"no MP pass-through", "edges", {{"if type(out) ~= \"table\" or type(brain) ~= \"table\" or mp() then return out end",
    "if type(out) ~= \"table\" or type(brain) ~= \"table\" then return out end"}}},
  {"the window hook not chained", "chain", {{"if type(prev) == \"function\" then return prev(b, z, ...) end", ""}}},
  {"the window hook missing when 75 has none", "charles", {{"(Wk.statusOf == nil or Wk.statusOf ~= M._status)",
    "Wk.statusOf ~= M._status"}}},
}
for _, mu in ipairs(MUTANTS) do
  local src, applied = SRC, true
  for _, fr in ipairs(mu[3]) do
    local a, b2 = src:find(fr[1], 1, true)
    if not a then applied = false; break end
    src = src:sub(1, a - 1) .. fr[2] .. src:sub(b2 + 1)
  end
  if not applied then expect("M mutation '" .. mu[1] .. "' applies", false)
  else expect("M mutation '" .. mu[1] .. "' is caught", probe(src, mu[2]) == false) end
end

realprint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then os.exit(1) end
