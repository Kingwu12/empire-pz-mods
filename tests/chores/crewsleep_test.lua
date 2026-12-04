-- Mock test for 81_CrewSleep.lua (1 Dec 2026): the crew go to bed at night on NPC Crew's own shift plan, each takes a crew
-- bed of their own (crew quarters first, never King's), and the crew window's Beds line and card line. Also its hooks in
-- 63_CrewAutoJobs.lua: busyWhy (bedtime wins over the "done for today" move), jobName (a sleeper keeps their day job),
-- tradePass (a sleeper is left as they are) and the Work areas kind (crew quarters: draw, list, delete, who sleeps there).
-- NPC Crew is a stand-in with the signatures of the installed mod (3.14.93): Schedule.Ensure / SetType / SetEnabled / IsOn /
-- Apply / BlockForHour (Schedule.lua:159-2243: SetEnabled(true) snapshots the order, looking through NPCWork to the post
-- under it; the sleep block clears prodAuto and puts them in NPCRoutine on their bed with mode "shift"; SetEnabled(false)
-- restores the order), the shift wake (Programs.lua:5304), Squad.Collect, MayCommand, AtBase, HoldsPost / ResolvedProgram,
-- Base.Spots / Zone / BedOrigin, Zones.Set / KindName / Contains / OfKind, Interact.ClearSpot / OrderFish / SetOrder,
-- Production.SetAuto / PickNext, BanditsNPCZoneCursor.Begin. 66_KingsBed is the real file (King's beds by their mark).
-- Run: NODE_PATH=$HOME/node_modules node tests/chores/runner.js EmpireQoL/42/media/lua/client/81_CrewSleep.lua \
--        tests/chores/crewsleep_test.lua EmpireQoL/42/media/lua/client/63_CrewAutoJobs.lua \
--        EmpireQoL/42/media/lua/client/66_KingsBed.lua
local lines = {}
local realprint = print
function print(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end; lines[#lines + 1] = table.concat(t, " ") end
local function logHas(s) for _, l in ipairs(lines) do if l:find(s, 1, true) then return l end end return nil end
local function logCount(s) local c = 0; for _, l in ipairs(lines) do if l:find(s, 1, true) then c = c + 1 end end return c end
local n, fails, MUTE = 0, 0, false
local function expect(name, c, detail)
  n = n + 1
  if c then realprint("PASS " .. name)
  else fails = fails + 1; realprint("FAIL " .. name .. (detail ~= nil and ("  [" .. tostring(detail) .. "]") or "")) end
end
local function chk(name, c, detail) if not MUTE then expect(name, c, detail) end return c and true or false end

-- ---- the engine ----
local function list(t) return {size = function() return #t end, get = function(_, i) return t[i + 1] end} end
function isClient() return false end
local NOW = 5000000
function getTimestampMs() return NOW end
local HOUR, DAY = 12, 10
function getGameTime() return {getHour = function() return HOUR end, getWorldAgeHours = function() return DAY * 24 + HOUR end,
  getTimeOfDay = function() return HOUR end} end
local md = {}
ModData = {getOrCreate = function(k) md[k] = md[k] or {}; return md[k] end}
HaloTextHelper = {addTextWithArrow = function() end, getColorGreen = function() return "green" end, getColorRed = function() return "red" end}
IsoFlagType = {bed = "bed"}
ArrayList = {new = function() local l = {items = {}}
  function l:add(o) self.items[#self.items + 1] = o end
  function l:size() return #self.items end
  function l:get(i) return self.items[i + 1] end
  return l
end}
SeatingManager = {getInstance = function() return {getFacingDirection = function(_, o) return o.facing end} end}
function instanceof() return false end
function getPlayerHotbar() return {attachedItems = {}} end
function getScriptManager() return {FindItem = function() return nil end} end
local said = {}
local PL = {}
function PL:getPlayerNum() return 0 end
function PL:isAsleep() return false end
function PL:Say(s) said[#said + 1] = s end
function PL:getPrimaryHandItem() return nil end
function PL:getSecondaryHandItem() return nil end
function getSpecificPlayer() return PL end
function getPlayer() return PL end
local function newEvents()
  return setmetatable({}, {__index = function(t, k)
    local e = {fns = {}}
    e.Add = function(fn) e.fns[#e.fns + 1] = fn end
    e.Remove = function() end
    rawset(t, k, e)
    return e
  end})
end
local function fire(name) local e = rawget(Events, name); if e then for _, fn in ipairs(e.fns) do fn() end end end

-- ---- the world: squares, beds (a bed object carries its quality and 66's mark in its ModData) ----
local squares, unloaded = {}, {}
local function k3(x, y, z) return x .. "," .. y .. "," .. (z or 0) end
local function square(x, y)
  local k = k3(x, y, 0)
  local s = squares[k]
  if not s then
    s = {objs = {}, movers = {}}
    function s:getObjects() return list(self.objs) end
    function s:getMovingObjects() return list(self.movers) end
    function s:getX() return x end function s:getY() return y end function s:getZ() return 0 end
    squares[k] = s
  end
  return s
end
function getCell() return {getGridSquare = function(_, x, y, z) local k = k3(x, y, z); if unloaded[k] then return nil end return squares[k] end} end
local sites = {}
local function site(x, y, o)
  local s = {x = x, y = y, z = 0, zone = {parts = {{x1 = x - 20, y1 = y - 20, x2 = x + 20, y2 = y + 20}}, z = 0}, beds = {},
    fishZone = {kind = "fish"}, nczones = {}}
  for k, v in pairs(o or {}) do s[k] = v end
  s.nczones.fish = {{parts = {{x1 = x + 5, y1 = y + 5, x2 = x + 8, y2 = y + 8}}, z = 0}}
  sites[#sites + 1] = s
  return s
end
local function bedObject(S, x, y, bt, grid, facing)
  local o = {bt = bt, md = {}, grid = grid, facing = facing, parts = nil}
  function o:getSprite() return {} end
  function o:getProperties() local me = self
    return {has = function(_, f) return f == "bed" end, get = function(_, k)
      if k == "BedType" then return me.bt elseif k == "SpriteGridPos" then return me.grid elseif k == "Facing" then return me.facing end
      return nil
    end} end
  function o:hasModData() return true end
  function o:getModData() return self.md end
  function o:transmitModData() end
  function o:getX() return x end function o:getY() return y end function o:getZ() return 0 end
  function o:getSquare() return square(x, y) end
  function o:getSpriteGridObjectsIncludingSelf(a) for _, p in ipairs(self.parts or {self}) do a:add(p) end return a end
  table.insert(square(x, y).objs, o)
  return o
end
local function bed(S, x, y, bt)
  local o = bedObject(S, x, y, bt)
  S.beds[#S.beds + 1] = {x = x, y = y, z = 0}        -- NPC Crew's scan (Base.Spots): it stays as it was until a rescan
  return o
end
local function doubleBed(S, x, y, facing, bt)
  local parts = {
    bedObject(S, x, y, bt, "0,0", facing), bedObject(S, x + 1, y, bt, "1,0", facing),
    bedObject(S, x, y + 1, bt, "0,1", facing), bedObject(S, x + 1, y + 1, bt, "1,1", facing),
  }
  for _, o in ipairs(parts) do o.parts = parts end
  S.beds[#S.beds + 1] = {x = x, y = y, z = 0}        -- NPC Crew still files only the furniture origin
  return parts
end
local crew
local function physicalRoot(s)
  local sq = s and square(s.x, s.y) or nil
  local o = sq and sq.objs[1] or nil
  if not o then return s and k3(s.x, s.y, s.z) or "none" end
  local minX, minY = o:getX(), o:getY()
  for _, p in ipairs(o.parts or {o}) do minX, minY = math.min(minX, p:getX()), math.min(minY, p:getY()) end
  return k3(minX, minY, s.z)
end
local function otherInPhysicalBed(brain, spot)
  local root = physicalRoot(spot)
  for _, e in ipairs(crew) do
    local b, rt = e.brain, e.brain.routineTask
    if b ~= brain and rt and rt.spotKey == "bed" and rt.spot and physicalRoot(rt.spot) == root then return true end
  end
  return false
end
local function pickUp(x, y)
  local s = square(x, y)
  s.objs = {}
end
local function bedAt(b) local s = b.spots and b.spots.bed; return s and k3(s.x, s.y, s.z) or "none" end

-- ---- crew ----
crew = {}
local function npc(name, o)
  o = o or {}
  local b = {fullname = name, npcUid = "uid-" .. name, id = "id-" .. name, master = "King", program = {name = o.prog or "NPCFish"},
    spots = {}, st = o.st, prodAuto = o.auto, prodCrate = o.crate, prodPlan = o.plan or {}, skills = o.skills or {}, notMine = o.notMine}
  if o.site and (o.prog or "NPCFish") == "NPCFish" then b.fishSite = k3(o.site.x, o.site.y, 0) end
  if o.bed then b.spots.bed = o.bed end
  local z = {brain = b, site = o.site, atBase = o.atBase ~= false}
  function z:getX() return 100 end function z:getY() return 100 end function z:getZ() return 0 end
  function z:getVehicle() return nil end
  crew[#crew + 1] = {brain = b, zombie = z, away = o.away == true}
  return b, z
end
local function drop(b) for i, e in ipairs(crew) do if e.brain == b then table.remove(crew, i); return end end end
local function prog(b) return b.program and b.program.name end
local function sig(b)
  local s = b.schedule
  if not s then return "none" end
  return s.blocks[1].type .. "|" .. s.blocks[2].type .. "|" .. s.blocks[3].type
end

-- ---- NPC Crew stand-in ----
local calls, applied, shown, cursor = {}, {}, nil, nil
local SPOT_CALLS, CACHE_MISS = 0, false
local function call(z, what) calls[#calls + 1] = z.brain.fullname .. ":" .. what end
local function called(what) for _, c in ipairs(calls) do if c == what then return true end end return false end
local function countCalls(what) local c = 0; for _, v in ipairs(calls) do if v:find(what, 1, true) then c = c + 1 end end return c end
local function blockFor(h) if h >= 6 and h < 14 then return 1 elseif h >= 14 and h < 22 then return 2 end return 3 end
local BLOCK_PROG = {fish = "NPCFish", craft = "NPCWork", relax = "NPCRelax", fields = "NPCFarm", forest = "NPCForest",
  guard = "NPCGuard", follow = "NPCCompanion"}

local function makeNC()
  local Sch = {}
  BanditsNPC = {}
  local B = BanditsNPC
  B.TRANSIENT_PROGRAMS = {NPCRoutine = true, NPCDowned = true, NPCAnimPlay = true}
  B.MayCommand = function(z) return z.brain.notMine ~= true end
  B.AtBase = function(z) return z.site, (z.site ~= nil and z.atBase) end
  B.ResolvedProgram = function(b)
    local nm = b.program and b.program.name
    if nm and B.TRANSIENT_PROGRAMS[nm] then return (b.jobBack and b.jobBack.name) or nm end
    return nm
  end
  B.HoldsPost = function(b) return false, B.ResolvedProgram(b) end
  function Sch.BlockForHour(h) return blockFor(h) end
  function Sch.Ensure(b)
    if not b.schedule then b.schedule = {enabled = false, blocks = {{type = "follow"}, {type = "follow"}, {type = "follow"}}} end
    return b.schedule
  end
  function Sch.SetType(z, idx, t)
    if not B.MayCommand(z) then return end
    call(z, "SetType")
    Sch.Ensure(z.brain).blocks[idx].type = t
    z.brain.scheduleBlock = nil
  end
  function Sch.SetEnabled(z, on)
    if not B.MayCommand(z) then return end
    local b = z.brain
    local s = Sch.Ensure(b)
    call(z, "SetEnabled " .. tostring(on))
    if on and not s.enabled then
      local p = prog(b)
      if p == "NPCWork" or p == "NPCRoutine" then p = (b.prevProgram and b.prevProgram.name) or "NPCStay" end   -- looks through NPCWork
      s.pre = {program = p}
      s.enabled = true
    elseif not on and s.enabled then
      s.enabled = false
      b.program = {name = (s.pre and s.pre.program) or "NPCStay", stage = "Prepare"}
      b.routineTask = nil
      s.pre = nil
    end
    b.scheduleBlock = nil
  end
  function Sch.IsOn(z) local s = z.brain.schedule; return s ~= nil and s.enabled == true end
  function Sch.Apply(z)            -- the original: a new block starts that block's program
    local b = z.brain
    local s = b.schedule
    if not (s and s.enabled) or not b.master then return false end
    if prog(b) == "NPCRoutine" then return false end
    local idx = blockFor(HOUR)
    if b.scheduleBlock == idx then return false end
    b.scheduleBlock = idx
    local t = s.blocks[idx].type
    applied[#applied + 1] = b.fullname .. ":" .. t
    if t ~= "craft" then b.prodAuto = false end                     -- clearJobState (Schedule.lua:557)
    if t == "sleep" then
      local spot = B.Base.Resolve(b, "bed", z)
      if spot then
        b.prevProgram = {name = "NPCStay"}
        b.program = {name = "NPCRoutine"}
        b.routineTask = {need = "fatigue", spotKey = "bed", spot = spot, mode = "shift", block = idx}
      else
        b.program = {name = "NPCStay"}                                -- "No bed assigned..."
      end
    else
      b.program = {name = BLOCK_PROG[t] or "NPCStay"}
    end
    return true
  end
  B.Schedule = Sch
  B.Routine = {MidJob = function(b) return b.midJob == true end}
  B.Squad = {Collect = function()
    local out = {}
    for _, e in ipairs(crew) do
      out[#out + 1] = {brain = e.brain, zombie = (not e.away) and e.zombie or nil, away = e.away, name = e.brain.fullname}
    end
    return out
  end}
  B.BeaconRegistry = {KeyFor = function(x, y, z) return k3(x, y, z) end, Sites = function() return sites end}
  B.Base = {Zone = function(s) return s.zone end, Spots = function(s) SPOT_CALLS = SPOT_CALLS + 1; return {bed = s.beds} end,
    SpotsCached = function(s) if CACHE_MISS then return nil, 0 end return {bed = s.beds}, 0 end,
    Resolve = function(brain, key, bandit)
      local s = brain.spots and brain.spots[key]
      if key == "bed" and s and otherInPhysicalBed(brain, s) then return nil end
      return s
    end,
    SeatFree = function(spot, bandit, key)
      return key ~= "bed" or not otherInPhysicalBed(bandit and bandit.brain, spot)
    end,
    BedOrigin = function(x, y, z) if x == 98 and y == 95 then return 97, 95 end return x, y end}   -- 97,95 is a two-tile bed
  B.Zones = {
    Contains = function(zone, x, y, z)
      if (z or 0) ~= (zone.z or 0) then return false end
      for _, p in ipairs(zone.parts) do if x >= p.x1 and x < p.x2 + 1 and y >= p.y1 and y < p.y2 + 1 then return true end end
      return false
    end,
    Base = function(s) return s.zone end,
    ZLevels = function() return {0} end,
    Set = function(s, kind, parts, z, up) s.nczones[kind] = s.nczones[kind] or {}; table.insert(s.nczones[kind], {parts = parts, z = z}); return true end,
    KindName = function(kind) if kind == "fish" then return "Fishing zone" end return "Base area" end,
    OfKind = function(s, kind) return s.nczones[kind] or {} end,
    Remove = function() return true end,
  }
  B.Fishing = {ZoneOf = function(s) return s.fishZone end}
  B.Interact = {
    SetOrder = function(z, p) call(z, "SetOrder " .. p); z.brain.program = {name = p} end,
    OrderFish = function(z, sk) call(z, "OrderFish"); z.brain.fishSite = sk; z.brain.program = {name = "NPCFish"}; return true end,
    ClearSpot = function(z, key) if not B.MayCommand(z) then return end call(z, "ClearSpot " .. key); z.brain.spots[key] = nil end,
  }
  B.Production = {
    GetStationType = function(b) return b.st end,
    Plan = function(b) return b.prodPlan end,
    RecipeByName = function() return nil end,
    StationTier = function() return 1 end,
    CrateOf = function() return nil, "none" end,
    PickNext = function(z, b) if b.hasWork then return {name = "Painkillers", output = "Base.Pills"}, {} end return nil, "done" end,
    SetAuto = function(z, on)
      call(z, "SetAuto")
      local b = z.brain
      if not (type(b.prodCrate) == "string" and #b.prodPlan > 0) then return false, "no crate" end
      b.prodAuto = on == true
      if on and prog(b) ~= "NPCWork" then b.prevProgram = b.program; b.program = {name = "NPCWork"} end
      return true, "On it"
    end,
  }
  B.Storage = {}
  B.Haul = {FindSite = function(z) return z.site end}
  B.Skills = {Level = function(b, k) return b.skills[k] or 0 end}
  B.Persistence = {RecordSoon = function() end}
  BanditBrain = {Get = function(z) return z and z.brain end, Update = function(z, b) z.brain = b end}
  Bandit = {ForceSyncPart = function(z, t) call(z, "Sync") end}
  BanditsNPCZoneCursor = {Begin = function(player, s, kind, onDone, opts) cursor = {site = s, kind = kind, onDone = onDone, opts = opts} end,
    Cancel = function() end}
  EmpireCrewEconomy = {showAreas = function(player, o) shown = o; return true end}
end

-- the drag tool's Finish (ZoneCursor.lua:916-1035): Zones.Set, "<kind> set.", then onDone
local function finishCursor(parts)
  local c = cursor
  cursor = nil
  if not c then return false end
  local Zc = BanditsNPC.Zones
  if not Zc.Set(c.site, c.kind, parts, 0, 0, c.opts) then return false end
  PL:Say(Zc.KindName(c.kind) .. " set.")
  if c.onDone then pcall(c.onDone, c.site, c.kind) end
  return true
end

-- NPC Crew's program loop: the shift wake (Programs.lua:5304-5306), then the program asks Schedule.Apply (looked up each time)
local function npcTick(z)
  local b = z.brain
  local rt = b.routineTask
  if prog(b) == "NPCRoutine" and type(rt) == "table" and rt.mode == "shift" and blockFor(HOUR) ~= rt.block then
    b.program = b.prevProgram or {name = "NPCStay"}
    b.routineTask, b.prevProgram = nil, nil
  end
  if prog(b) ~= "NPCRoutine" then return BanditsNPC.Schedule.Apply(z) end
  return false
end
local function tickAll() for _, e in ipairs(crew) do if not e.away then npcTick(e.zombie) end end end
local function at(h, d) HOUR = h; if d then DAY = d end end
local function tenMin() fire("EveryTenMinutes") end
local function hourly() fire("EveryHours") end

local CUR81, CUR63, CUR66 = SRC, SRC2, SRC3
local J, CS
local function fresh()
  Events = newEvents()
  EmpireCrewSleep, EmpireCrewJobs, EmpireKingsBed = nil, nil, nil
  for k in pairs(md) do md[k] = nil end
  crew, squares, unloaded, sites, lines, said, calls, applied, shown, cursor = {}, {}, {}, {}, {}, {}, {}, {}, nil, nil
  HOUR, DAY = 12, 10
  SPOT_CALLS, CACHE_MISS = 0, false
  NOW = NOW + 100000
  makeNC()
  assert(load(CUR63, "63_CrewAutoJobs"))()
  assert(load(CUR66, "66_KingsBed"))()
  assert(load(CUR81, "81_CrewSleep"))()
  J, CS = EmpireCrewJobs, EmpireCrewSleep
  fire("OnGameStart")
end
local function rec(b) return ((md.EmpireCrewSleep or {}).m or {})["uid-" .. b.fullname] end
local function needsText() NOW = NOW + 20000; local t = {}; for _, nd in ipairs(CS.needs()) do t[#t + 1] = nd.text end return table.concat(t, " / ") end

local SC = {}

function SC.cache()
  local ok = true
  fresh()
  local S = site(100, 100)
  bed(S, 90, 90, "goodBed")
  local fen = npc("Fen", {site = S})
  hourly()
  ok = chk("P cached bed pass assigns normally", bedAt(fen) == "90,90,0") and ok
  CACHE_MISS, SPOT_CALLS = true, 0
  hourly()
  ok = chk("P hourly bed pass never starts an uncached whole-base scan and preserves the bed",
    SPOT_CALLS == 0 and bedAt(fen) == "90,90,0", tostring(SPOT_CALLS) .. "/" .. bedAt(fen)) and ok
  CACHE_MISS = false
  return ok
end

-- 1. the fisher: plan on at 22:00, NPC Crew takes them to their bed, up at 6:00 and back to fishing
function SC.night()
  local ok = true
  fresh()
  local S = site(100, 100)
  bed(S, 90, 90, "goodBed")
  local fen, fenZ = npc("Fen", {site = S})
  hourly()
  ok = chk("1 Fen takes the free crew bed as their own", bedAt(fen) == "90,90,0" and logHas("Fen takes the bed at 90,90,0 as their own"),
    bedAt(fen)) and ok
  at(21); tenMin(); tickAll()
  ok = chk("1 21:00: no night plan yet, still fishing", fen.schedule == nil and prog(fen) == "NPCFish") and ok
  at(22); tenMin()
  ok = chk("1 22:00: NPC Crew's own shift plan is on: fish, fish, sleep", fen.schedule.enabled == true and sig(fen) == "fish|fish|sleep"
    and rec(fen).on == true and rec(fen).prog == "NPCFish", sig(fen)) and ok
  ok = chk("1 one console line for it", logCount("[EmpireCrewSleep] Fen: night plan on, sleeps until 6:00 and goes back to fishing") == 1)
    and ok
  tickAll()
  ok = chk("1 NPC Crew's sleep block takes them to their own bed", prog(fen) == "NPCRoutine" and fen.routineTask.spot.x == 90) and ok
  ok = chk("1 asleep: 63 and the planner still read them as the fisher", CS.dayProg(fen) == "NPCFish" and CS.onPlan(fen) == true) and ok
  at(23); tenMin(); tickAll(); at(2, 11); tenMin(); tickAll()
  ok = chk("1 still asleep at 2:00, no second plan line", prog(fen) == "NPCRoutine" and logCount("Fen: night plan on") == 1) and ok
  at(6); tickAll()
  ok = chk("1 6:00: up, the plan off, back to fishing", prog(fen) == "NPCFish" and fen.schedule.enabled == false
    and logHas("Fen: up for the day, back to fishing (night plan off until 22:00)") ~= nil, prog(fen)) and ok
  local dayBlock = false
  for _, a in ipairs(applied) do if a == "Fen:fish" then dayBlock = true end end
  ok = chk("1 the morning block never ran: the plan is off before it starts", not dayBlock, table.concat(applied, ",")) and ok
  at(7); tenMin(); tickAll()
  ok = chk("1 7:00: nothing more", prog(fen) == "NPCFish" and logCount("Fen: up for the day") == 1 and CS.dayProg(fen) == nil) and ok
  local before = countCalls("Fen:SetType")
  at(22, 11); tenMin()
  ok = chk("1 the next night: on again, the blocks already set", fen.schedule.enabled == true and logCount("Fen: night plan on") == 2
    and countCalls("Fen:SetType") == before) and ok
  -- a late load: the plan still on at 9:00 (saved mid-night), program not asking Apply: the ten-minute look switches it off
  at(9, 12); tenMin()
  ok = chk("1 saved at night, loaded by day: the ten-minute look switches the plan off", fen.schedule.enabled == false
    and logCount("Fen: up for the day") == 2) and ok
  return ok
end

-- 2. a bench worker on a standing order: NPC Crew's sleep block turns Auto off; it comes back on in the morning
function SC.bench()
  local ok = true
  fresh()
  local S = site(100, 100)
  bed(S, 90, 90, "averageBed")
  local ada = npc("Ada", {site = S, prog = "NPCWork", st = "science", auto = true, crate = "1:1:0:1",
    plan = {{name = "Painkillers", target = 8}}})
  ada.hasWork = true
  ada.prevProgram = {name = "NPCStay"}
  hourly()
  at(22); tenMin()
  ok = chk("2 the bench worker's plan: craft, craft, sleep", sig(ada) == "craft|craft|sleep" and rec(ada).auto == true, sig(ada)) and ok
  tickAll()
  ok = chk("2 NPC Crew's sleep block turned Auto off and put them to bed", ada.prodAuto == false and prog(ada) == "NPCRoutine") and ok
  at(6, 11); tickAll()
  ok = chk("2 6:00: Auto back on, back at the bench", ada.prodAuto == true and prog(ada) == "NPCWork" and called("Ada:SetAuto")
    and logHas("Ada: up for the day, back to the bench") ~= nil, prog(ada)) and ok
  return ok
end

-- 3. never touched: King's own shift plans, guards, followers, staying put, not his to command; off by hand stays off
function SC.kings()
  local ok = true
  fresh()
  local S = site(100, 100)
  bed(S, 90, 90); bed(S, 92, 90); bed(S, 94, 90)
  local gus, gusZ = npc("Gus", {site = S})
  BanditsNPC.Schedule.SetType(gusZ, 2, "guard"); BanditsNPC.Schedule.SetType(gusZ, 3, "sleep"); BanditsNPC.Schedule.SetEnabled(gusZ, true)
  local kai, kaiZ = npc("Kai", {site = S})
  BanditsNPC.Schedule.SetEnabled(kaiZ, true)                               -- King's plan, blocks left as they come
  local ivy, ivyZ = npc("Ivy", {site = S})
  BanditsNPC.Schedule.SetType(ivyZ, 2, "relax")                           -- set up by King, switched off
  local hal = npc("Hal", {site = S, prog = "NPCGuard"})
  local kim = npc("Kim", {site = S, prog = "NPCCompanion"})
  local sam = npc("Sam", {site = S, prog = "NPCStay"})
  local oli = npc("Oli", {site = S, notMine = true})
  local fen, fenZ = npc("Fen", {site = S})
  calls = {}
  at(22); tenMin()
  ok = chk("3 King's own plan (on) is left as it is", sig(gus) == "follow|guard|sleep" and not called("Gus:SetEnabled true")
    and not called("Gus:SetType") and rec(gus) == nil, sig(gus)) and ok
  ok = chk("3 King's plan with the blocks as they come is left as it is too", sig(kai) == "follow|follow|follow"
    and not called("Kai:SetType") and rec(kai) == nil, sig(kai)) and ok
  ok = chk("3 a plan King set up and switched off is left off", ivy.schedule.enabled == false and sig(ivy) == "follow|relax|follow"
    and rec(ivy) == nil) and ok
  ok = chk("3 guards, followers, staying put and crew not his to command: no plan", hal.schedule == nil and kim.schedule == nil
    and sam.schedule == nil and oli.schedule == nil) and ok
  ok = chk("3 Fen gets the plan", fen.schedule.enabled == true) and ok
  ok = chk("3 63 is told why it leaves them alone", CS.bedtime(fenZ, fen) == "asleep for the night (up at 6:00)"
    and CS.bedtime(gusZ, gus) == nil) and ok
  BanditsNPC.Schedule.SetEnabled(fenZ, false)                              -- King switches it off in the Orders tab
  at(23); tenMin()
  ok = chk("3 off by hand: said once, left as they are tonight", fen.schedule.enabled == false
    and logHas("Fen: the night plan was switched off by hand, so they are left as they are tonight") ~= nil) and ok
  at(1, 11); tenMin()
  ok = chk("3 not switched on again that night", fen.schedule.enabled == false and logCount("Fen: night plan on") == 1
    and CS.bedtime(fenZ, fen) == nil) and ok
  at(22, 11); tenMin()
  ok = chk("3 the next night it is on again", fen.schedule.enabled == true and logCount("Fen: night plan on") == 2) and ok
  BanditsNPC.Schedule.SetType(fenZ, 1, "guard")                            -- King changes a block of it
  at(23); tenMin()
  ok = chk("3 a block changed by hand: the plan is King's from then on", rec(fen) == nil
    and logHas("Fen: their shift plan was changed by hand, so it is yours now") ~= nil) and ok
  at(9, 12); tenMin(); at(22, 12); tenMin()
  ok = chk("3 King's changed plan: never switched off or on again", fen.schedule.enabled == true and sig(fen) == "guard|fish|sleep"
    and logCount("Fen: up for the day") == 0, sig(fen)) and ok
  return ok
end

-- 4. 63's "standing order met" move (sweep item 12) and the night plan: bedtime wins from 22:00, the move still works by
--    day, and someone 63 moved keeps that record through the night. (2 Dec 2026, jobs stay put: 63 moves a worker off her
--    idle bench only to a job the base is short of, so Tia's base has 2 days of food here.)
function SC.move()
  local ok = true
  fresh()
  local S = site(100, 100)
  bed(S, 90, 90); bed(S, 92, 90)
  local PLAN = {{name = "Painkillers", target = 8}}
  local sia = npc("Sia", {site = S, prog = "NPCWork", st = "science", auto = true, crate = "1:1:0:1", plan = PLAN})
  EmpireCrewEconomy.economy = function() return {food = {daysLeft = 2}} end
  at(22); hourly()                                        -- 63's hourly pass comes before the ten-minute look
  ok = chk("4 22:00: 63's hourly pass leaves Sia at the bench (bedtime wins over the move)", prog(sia) == "NPCWork"
    and not called("Sia:OrderFish"), table.concat(calls, ",")) and ok
  tenMin()
  ok = chk("4 then the night plan goes on", sig(sia) == "craft|craft|sleep" and sia.schedule.enabled == true) and ok
  fresh()
  S = site(100, 100)
  bed(S, 90, 90)
  local tia = npc("Tia", {site = S, prog = "NPCWork", st = "science", auto = true, crate = "1:1:0:1", plan = PLAN})
  tia.prevProgram = {name = "NPCStay"}
  EmpireCrewEconomy.economy = function() return {food = {daysLeft = 2}} end
  at(21); hourly()
  local moved = ((md.EmpireCrewJobs or {}).moved or {})["uid-Tia"]
  ok = chk("4 21:00: standing order met and food short, 63 still moves them to fishing", prog(tia) == "NPCFish" and type(moved) == "table", prog(tia)) and ok
  at(22); tenMin(); tickAll()
  ok = chk("4 22:00: night plan on the job they hold now (fish), Auto remembered", sig(tia) == "fish|fish|sleep" and rec(tia).auto == true
    and prog(tia) == "NPCRoutine" and tia.prodAuto == false) and ok
  at(23); hourly()
  moved = ((md.EmpireCrewJobs or {}).moved or {})["uid-Tia"]
  ok = chk("4 23:00: 63's pass leaves the sleeper alone and keeps its record", type(moved) == "table" and prog(tia) == "NPCRoutine"
    and not called("Tia:SetAuto"), tostring(moved)) and ok
  local view = J.workAreas(PL)
  local fishers = ""
  for _, k in ipairs(view.kinds or {}) do if k.key == "fish" then for _, a in ipairs(k.areas) do fishers = table.concat(a.workers, ",") end end end
  ok = chk("4 asleep, still shown as the fisher in Work areas", fishers == "Tia", fishers) and ok
  at(6, 11); tickAll()
  ok = chk("4 6:00: Auto back on, so 63 can sort them again", tia.prodAuto == true and prog(tia) == "NPCWork") and ok
  return ok
end

-- 5. beds: one each, never two in one, never King's; quarters first; the Beds line and the card
function SC.beds()
  local ok = true
  fresh()
  local S = site(100, 100)
  local sk = k3(100, 100, 0)
  bed(S, 95, 95, "averageBed")
  bed(S, 110, 110, "goodBed")
  bed(S, 112, 110, "badBed")
  local kb = bed(S, 105, 105, "goodBed"); kb.md.EmpireBed = "mine"            -- King's bed (66's mark)
  local ada = npc("Ada", {site = S}); local bo = npc("Bo", {site = S}); local cy = npc("Cy", {site = S, prog = "NPCRelax"})
  local di = npc("Di", {site = S, prog = "NPCFarm"}); di.farm = {s = sk}
  hourly()
  local got, seen, dup, kings = 0, {}, false, false
  for _, b in ipairs({ada, bo, cy, di}) do
    local k = bedAt(b)
    if k ~= "none" then got = got + 1; if seen[k] then dup = true end seen[k] = true end
    if k == "105,105,0" then kings = true end
  end
  ok = chk("5 four crew, three crew beds: three take one each", got == 3 and not dup, got) and ok
  ok = chk("5 King's bed is never given", not kings) and ok
  ok = chk("5 one console line per bed taken", logCount("takes the bed at") == 3) and ok
  ok = chk("5 the Beds line", needsText() == "Beds: 3 of 4 crew have a sleeping place. Add 1 more sleeping place (a double bed counts as 2).", needsText()) and ok
  local nd = CS.needs()[1]
  ok = chk("5 its button opens Work areas on Crew quarters", nd.fix.label == "Crew quarters" and (function()
    local o1, m1, h1 = nd.fix.run(PL)
    return o1 == true and m1 == "Work areas: Crew quarters. Press Draw crew quarters." and h1 == "areas" and shown.kind == "quarters"
      and shown.sk == sk
  end)()) and ok
  lines = {}
  hourly()
  ok = chk("5 the next hour: no change, no line", logCount("[EmpireCrewSleep]") == 0) and ok
  ok = chk("5 card: quality and where", CS.cardLine(ada) == "average bed, in the base" and CS.cardLine(bo) == "good bed, in the base",
    tostring(CS.cardLine(ada)) .. " / " .. tostring(CS.cardLine(bo))) and ok
  local cyText, cyOk = CS.cardLine(cy, crew[3].zombie)
  local diText, diOk = CS.cardLine(di, crew[4].zombie)
  ok = chk("5 card: the one without a bed", (cyText == "no bed of their own yet" and cyOk == false)
    or (diText == "no bed of their own yet" and diOk == false), tostring(cyText) .. "/" .. tostring(diText)) and ok
  -- crew quarters, drawn through Work areas with NPC Crew's drag tool
  local o1, m1, h1 = J.areaDraw(PL, sk, "quarters")
  ok = chk("5 Draw crew quarters starts NPC Crew's drag tool on our kind", o1 == true and h1 == "tool" and cursor ~= nil
    and cursor.kind == "empire_quarters", tostring(m1)) and ok
  bed(S, 96, 95, "goodBed")                                                  -- a fourth bed, inside the quarters drawn next
  finishCursor({{x1 = 97, y1 = 97, x2 = 93, y2 = 93}})
  local q = (((md.EmpireCrewSleep or {}).q or {})[sk] or {})[1]
  ok = chk("5 the quarters are kept by us, not in NPC Crew's zones", q ~= nil and q.id == "q1" and q.parts[1].x1 == 93
    and S.nczones.empire_quarters == nil) and ok
  ok = chk("5 the tool says 'Crew quarters set.' and the window opens on it", said[#said] == "Crew quarters set." and shown.id == "q1"
    and shown.msg == "Crew quarters drawn. Sleeping places in it are given out first.", tostring(shown and shown.msg)) and ok
  ok = chk("5 the fourth bed (in the quarters) goes to the one without", got == 3 and needsText() == "" and logCount("(crew quarters)") == 1,
    needsText()) and ok
  local view = J.workAreas(PL, sk)
  local qk = nil
  for _, k in ipairs(view.kinds or {}) do if k.key == "quarters" then qk = k end end
  ok = chk("5 Work areas lists the quarters with its beds and who sleeps there", qk ~= nil and qk.shared == true
    and qk.areas[1].name == "Crew quarters 1: 2 sleeping places" and #qk.areas[1].workers == 2 and qk.nobody == "Nobody sleeps here yet"
    and qk.whoPre == "Sleeps here: ", qk and qk.areas[1] and (qk.areas[1].name .. " " .. table.concat(qk.areas[1].workers, ","))) and ok
  -- by day, a bed coming free in the quarters: someone sleeping elsewhere in the base moves in
  bed(S, 94, 96, "badBed")
  lines = {}
  hourly()
  local inQ = 0
  for _, b in ipairs({ada, bo, cy, di}) do
    local s = b.spots.bed
    if s and s.x >= 93 and s.x <= 97 and s.y >= 93 and s.y <= 97 then inQ = inQ + 1 end
  end
  ok = chk("5 by day a free bed in the quarters: one more moves in", inQ == 3 and logCount("takes the bed at 94,96,0") == 1, inQ) and ok
  ok = chk("5 card: in the quarters", CS.cardLine(ada) == "average bed, crew quarters", tostring(CS.cardLine(ada))) and ok
  -- delete the quarters in Work areas
  local o2, m2 = J.areaDelete(PL, sk, "quarters", "q1")
  ok = chk("5 delete the quarters", o2 == true and #(md.EmpireCrewSleep.q[sk]) == 0, tostring(m2)) and ok
  return ok
end

-- 5b. a physical 2x2 double bed is two parallel sleeping sides, faced along the mattress (not across it)
function SC.double()
  local ok = true
  fresh()
  local S = site(100, 100)
  doubleBed(S, 90, 90, "N", "goodBed")
  local ada = npc("Ada", {site = S})
  local bo, boZ = npc("Bo", {site = S})
  local cy = npc("Cy", {site = S})
  hourly()
  ok = chk("5b one double bed gives two different sides, not four beds", bedAt(ada) == "90,91,0"
    and bedAt(bo) == "91,91,0" and bedAt(cy) == "none", bedAt(ada) .. " / " .. bedAt(bo) .. " / " .. bedAt(cy)) and ok
  ok = chk("5b both sides use Project Zomboid's head-to-foot facing", ada.spots.bed.dir == "N" and bo.spots.bed.dir == "N") and ok
  ok = chk("5b shortage counts sleeping places and explains doubles",
    needsText() == "Beds: 2 of 3 crew have a sleeping place. Add 1 more sleeping place (a double bed counts as 2).", needsText()) and ok
  at(22); tenMin(); tickAll()
  ok = chk("5b NPC Crew's whole-bed exclusivity is narrowed to the two owned sides", prog(ada) == "NPCRoutine"
    and prog(bo) == "NPCRoutine" and ada.routineTask.spot.x ~= bo.routineTask.spot.x, prog(ada) .. "/" .. prog(bo)) and ok
  ok = chk("5b arrival on the second side stays valid while the first side is occupied",
    BanditsNPC.Base.SeatFree(bo.spots.bed, boZ, "bed") == true) and ok
  -- (3 Dec 2026) NPC Crew may ask on every pass of a sleeper's routine: the look for another member set on the same
  -- side walks the crew at most once per CFG.SIDE_MS (real time), and answers the same in between
  local realCollect, nCollect = BanditsNPC.Squad.Collect, 0
  BanditsNPC.Squad.Collect = function(...) nCollect = nCollect + 1; return realCollect(...) end
  NOW = NOW + CS.CFG.SIDE_MS
  local r1 = BanditsNPC.Base.Resolve(bo, "bed", boZ)
  local r2 = BanditsNPC.Base.Resolve(bo, "bed", boZ)
  local n2 = nCollect
  NOW = NOW + CS.CFG.SIDE_MS
  local r3 = BanditsNPC.Base.Resolve(bo, "bed", boZ)
  BanditsNPC.Squad.Collect = realCollect
  ok = chk("5b the owned side resolves on every ask, the crew walked once per 2 s", r1 == bo.spots.bed and r2 == bo.spots.bed
    and r3 == bo.spots.bed and n2 == 1 and nCollect == 2, tostring(n2) .. "/" .. tostring(nCollect)) and ok
  ok = chk("5b the card says this is one side of a double bed", CS.cardLine(ada) == "one side of a double bed, in the base",
    tostring(CS.cardLine(ada))) and ok
  return ok
end

-- 6. beds picked up, taken by King, deaths, joins, away, unloaded, two bases, set by hand
function SC.changes()
  local ok = true
  fresh()
  local S = site(100, 100)
  local T = site(300, 300)
  bed(S, 95, 95, "goodBed"); bed(S, 96, 95, "badBed"); local b3 = bed(S, 97, 95)
  local ada = npc("Ada", {site = S}); local bo, boZ = npc("Bo", {site = S})
  hourly()
  ok = chk("6 Ada and Bo take a bed each", bedAt(ada) == "95,95,0" and bedAt(bo) == "96,95,0", bedAt(ada) .. " " .. bedAt(bo)) and ok
  pickUp(95, 95)                                                            -- picked up; NPC Crew's scan still lists it
  hourly()
  ok = chk("6 a bed picked up: given up through NPC Crew's ClearSpot, another taken, the gone one never given",
    bedAt(ada) == "97,95,0" and called("Ada:ClearSpot bed") and logHas("Ada gave up their bed at 95,95,0: the bed is gone") ~= nil,
    bedAt(ada)) and ok
  ModData.getOrCreate("EmpireKingBed").auto = 1
  square(96, 95).objs[1].md.EmpireBed = "auto:1"                           -- King slept in Bo's bed: 66 marks it his
  hourly()
  ok = chk("6 King sleeps in a crew bed: that member gives it up", bedAt(bo) == "none"
    and logHas("Bo gave up their bed at 96,95,0: it is your bed now") ~= nil) and ok
  ok = chk("6 the Beds line counts it", needsText() == "Beds: 1 of 2 crew have a sleeping place. Add 1 more sleeping place (a double bed counts as 2).", needsText()) and ok
  drop(ada)                                                                 -- Ada dies
  hourly()
  ok = chk("6 a member dies: their bed is free for the next", bedAt(bo) == "97,95,0" and md.EmpireCrewSleep.b["uid-Ada"] == nil) and ok
  local cy = npc("Cy", {site = S})
  hourly()
  ok = chk("6 a member joins: no free bed, the line says so", bedAt(cy) == "none"
    and needsText() == "Beds: 1 of 2 crew have a sleeping place. Add 1 more sleeping place (a double bed counts as 2).", needsText()) and ok
  local di = npc("Di", {site = S, away = true, bed = {x = 99, y = 95, z = 0}})
  bed(S, 99, 95)
  hourly()
  ok = chk("6 a member out of range keeps their bed and is not counted", bedAt(cy) == "none" and bedAt(di) == "99,95,0"
    and needsText() == "Beds: 1 of 2 crew have a sleeping place. Add 1 more sleeping place (a double bed counts as 2).", needsText()) and ok
  local rt = npc("Rae", {site = S})
  rt.routineTask = {spotKey = "bed", spot = {x = 98, y = 95, z = 0}}       -- lying in the second tile of a two-tile bed
  bed(S, 101, 95)
  hourly()
  ok = chk("6 a bed someone lies in now is not given away", bedAt(cy) == "101,95,0" or bedAt(rt) == "101,95,0") and ok
  drop(rt)
  unloaded["97,95,0"] = true                                                -- Bo's bed in a part of the base not loaded
  hourly()
  ok = chk("6 a bed in an unloaded part of the base is kept", bedAt(bo) == "97,95,0" and CS.cardLine(bo) == "a bed, in the base",
    tostring(CS.cardLine(bo))) and ok
  unloaded["97,95,0"] = nil
  bed(T, 290, 290, "goodBed")
  boZ.site = T                                                              -- Bo now lives at the second base
  hourly()
  ok = chk("6 two bases: a bed in the other base is given up for one where they live", bedAt(bo) == "290,290,0"
    and logHas("Bo gave up their bed at 97,95,0: it is in another base") ~= nil, bedAt(bo)) and ok
  cy.spots.bed = {x = 97, y = 95, z = 0}                                    -- King gives Cy a bed by hand (Orders tab)
  md.EmpireCrewSleep.b["uid-Cy"] = nil
  hourly()
  ok = chk("6 a bed set by hand is kept and marked so", bedAt(cy) == "97,95,0" and md.EmpireCrewSleep.b["uid-Cy"] == nil
    and CS.cardLine(cy) == "average bed, in the base (given by hand)", tostring(CS.cardLine(cy))) and ok
  local zed = npc("Zed", {site = T}); local yan = npc("Yan", {site = T})
  hourly()
  local t = needsText()
  ok = chk("6 two bases, one short of beds: its line names it (most crew first, as Work areas does)",
    t == "Base 1: Beds: 1 of 3 crew have a sleeping place. Add 2 more sleeping places (a double bed counts as 2).", t) and ok
  return ok
end

-- 7. the crew window bits: a follower and a guard have no bed line; the console never says she or her
function SC.window()
  local ok = true
  fresh()
  local S = site(100, 100)
  local kim, kimZ = npc("Kim", {site = S, prog = "NPCCompanion"})
  local hal, halZ = npc("Hal", {site = S, prog = "NPCGuard"})
  local fen, fenZ = npc("Fen", {site = S})
  hourly()
  ok = chk("7 no beds at all: the line, followers and guards on watch not counted",
    needsText() == "Beds: 0 of 1 crew have a sleeping place. Add 1 more sleeping place (a double bed counts as 2).", needsText()) and ok
  ok = chk("7 no card line for a follower or a guard on watch, and none for someone away with no bed",
    CS.cardLine(kim, kimZ) == nil and CS.cardLine(hal, halZ) == nil and CS.cardLine(fen, nil) == nil) and ok
  return ok
end

-- 8. Base reserve guards are temporary workers: unlike a hand-posted guard, they own a bed and sleep at night.
function SC.reserve()
  local ok = true
  fresh()
  local S = site(100, 100)
  S.fishZone, S.nczones.fish = nil, {}
  bed(S, 90, 90, "goodBed")
  local rex = npc("Rex", {site = S, prog = "NPCGuard"})
  md.EmpireCrewJobs = {reserve = {["uid-Rex"] = {sk = k3(100, 100, 0), name = "Rex"}}}
  hourly()
  ok = chk("8 reserve guard owns a bed like every other worker", bedAt(rex) == "90,90,0") and ok
  at(22); tenMin()
  ok = chk("8 reserve guard gets guard, guard, sleep rather than an all-night watch",
    rex.schedule and rex.schedule.enabled == true and sig(rex) == "guard|guard|sleep"
    and rec(rex).prog == "NPCGuard", sig(rex) .. " prog=" .. tostring(prog(rex))
      .. " reserve=" .. tostring(EmpireCrewJobs.isReserve("uid-Rex", "NPCGuard"))
      .. " rec=" .. tostring(rec(rex) and rec(rex).prog)) and ok
  tickAll()
  ok = chk("8 reserve guard sleeps in their bed", prog(rex) == "NPCRoutine" and rex.routineTask.spot.x == 90) and ok
  at(6); tickAll()
  ok = chk("8 morning restores reserve watch", prog(rex) == "NPCGuard" and rex.schedule.enabled == false) and ok
  return ok
end

-- ---------- run ----------
fresh()
expect("loads: the wraps and the Work areas kind, one console line",
  logHas("[EmpireCrewSleep] the crew go to bed at night; double beds have two correctly faced sides: Schedule.Apply, Zones.Set, Zones.KindName,"
    .. " Base.SeatFree, Work areas: Crew quarters") ~= nil, lines[1])
expect("installs never twice (game start again)", CS.install() == 0 and #J.AREA_KINDS == 9)
expect("Crew quarters is a kind NPC Crew's tool can name", BanditsNPC.Zones.KindName("empire_quarters") == "Crew quarters"
  and BanditsNPC.Zones.KindName("fish") == "Fishing zone")
for _, k in ipairs({"cache", "night", "bench", "kings", "move", "beds", "double", "changes", "window", "reserve"}) do
  local okR, err = pcall(SC[k])
  if not okR then expect("scenario " .. k .. " ran", false, err) end
end
local allLines = {}
for _, k in ipairs({"night", "bench", "kings", "move", "beds", "double", "changes"}) do
  pcall(SC[k])
  for _, l in ipairs(lines) do allLines[#allLines + 1] = l end
end
local badLog = 0
for _, l in ipairs(allLines) do
  local low = " " .. l:lower() .. " "
  if l:find("[EmpireCrewSleep]", 1, true) and (low:find("[^%a]she[^%a]") or low:find("[^%a]her[^%a]")) then badLog = badLog + 1 end
end
expect("no console line says she or her", badLog == 0)
local bad = {}
for _, s in SRC:gmatch("([\"'])(.-)%1") do
  local low = " " .. s:lower() .. " "
  if low:find("[^%a]she[^%a]") or low:find("[^%a]her[^%a]") or low:find("[^%a]herself[^%a]") then bad[#bad + 1] = s end
end
expect("nothing a player reads says she or her", #bad == 0, table.concat(bad, " | "))
expect("multiplayer: nothing runs", (function()
  fresh()
  local S = site(100, 100); bed(S, 90, 90)
  local fen = npc("Fen", {site = S})
  isClient = function() return true end
  at(22); tenMin(); hourly()
  isClient = function() return false end
  return fen.schedule == nil and bedAt(fen) == "none"
end)())

-- ---------- mutations: each key rule, broken, is caught ----------
local function probe(src81, src63, scen, src66)
  MUTE = true
  CUR81, CUR63, CUR66 = src81, src63, src66 or SRC3
  local okL, res = pcall(SC[scen])
  CUR81, CUR63, CUR66 = SRC, SRC2, SRC3
  MUTE = false
  return okL and res == true
end
local MUTANTS = {
  {"63 gives a 'standing order met' worker a base job at bedtime", "63", "move",
    {{"        if isFn(EmpireCrewSleep, \"bedtime\") then why = EmpireCrewSleep.bedtime(z, brain); if why then return end end\n", ""}}},
  {"63 forgets the move record of a sleeper", "63", "move",
    {{"if prog and isFn(EmpireCrewSleep, \"onPlan\") and EmpireCrewSleep.onPlan(b) then prog = nil end", ""}}},
  {"two crew in one bed", "81", "beds", {{"if not taken[bd.key] and not inUse[bd.key] and", "if not inUse[bd.key] and"}}},
  {"King's bed given to the crew", "81", "beds", {{"if not kings and not (sq and not bedObject(sq)) then", "if not (sq and not bedObject(sq)) then"}}},
  {"a bed picked up is given out from the old scan", "81", "changes",
    {{"if not kings and not (sq and not bedObject(sq)) then", "if not kings then"}}},
  {"the morning block runs instead of the switch-off", "81", "night", {{"return release(a, bandit, b, rec)", "return false"}}},
  {"King's own plan taken over", "81", "kings", {{"if sch.enabled == true and not (rec and rec.on) then return true end", ""}}},
  {"no Auto back in the morning", "81", "bench", {{"if rec.auto and isFn(a.P, \"SetAuto\") then", "if false then"}}},
  -- (3 Dec 2026) the second side of a double bed: 66's one Base.Resolve wrapper asks 81 first
  {"66 never asks 81, so NPC Crew's whole-bed hold keeps the second side out", "66", "double",
    {{"if okS and mine == true and s then return s end", ""}}},
  {"81 walks the crew on every ask for an owned side", "81", "double",
    {{"if memo and t >= memo.at and t - memo.at < CFG.SIDE_MS then clash = memo.clash end", ""}}},
  {"81 never answers for an owned side", "81", "double",
    {{"    if clash then return nil, false end\n    return s, true", "    if clash then return nil, false end\n    return nil, false"}}},
}
expect("M the probes pass on the real sources", probe(SRC, SRC2, "move") and probe(SRC, SRC2, "beds") and probe(SRC, SRC2, "night")
  and probe(SRC, SRC2, "double"))
for _, mu in ipairs(MUTANTS) do
  local src = (mu[2] == "63") and SRC2 or (mu[2] == "66") and SRC3 or SRC
  local applied = true
  for _, fr in ipairs(mu[4]) do
    local a, b2 = src:find(fr[1], 1, true)
    if not a then applied = false; break end
    src = src:sub(1, a - 1) .. fr[2] .. src:sub(b2 + 1)
  end
  if not applied then expect("M mutation '" .. mu[1] .. "' applies", false)
  elseif mu[2] == "63" then expect("M mutation '" .. mu[1] .. "' is caught", probe(SRC, src, mu[3]) == false)
  elseif mu[2] == "66" then expect("M mutation '" .. mu[1] .. "' is caught", probe(SRC, SRC2, mu[3], src) == false)
  else expect("M mutation '" .. mu[1] .. "' is caught", probe(src, SRC2, mu[3]) == false) end
end

realprint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then os.exit(1) end
