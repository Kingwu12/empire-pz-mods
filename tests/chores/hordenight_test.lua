-- Mock test for 74_HordeNight.lua (1 Dec 2026): horde nights made only of zombies already on the map, drawn to the base
-- by a moving world sound (addSound with radius 50 or more). Mocks: getGameTime (world age 0 = 07:00 on day 1),
-- ModData, ZombRand (scripted queue, or math.random), addSound (recorded), getSpecificPlayer / Say / HaloTextHelper
-- (recorded), getCell():getZombieList(), EmpireBases.getEmpireZoneBase (King's base box x 6063..6150, y 5204..5276),
-- NPC Crew's BanditZombie.CacheLightB for the crew left out of the counts.
-- Run: NODE_PATH=$HOME/node_modules node tests/chores/runner.js EmpireQoL/42/media/lua/client/74_HordeNight.lua \
--          tests/chores/hordenight_test.lua
local handlers = {}
Events = setmetatable({}, {__index = function(t, name)
  local e = {Add = function(f) handlers[name] = handlers[name] or {}; table.insert(handlers[name], f) end,
    Remove = function(f) local h = handlers[name] or {}; for i = #h, 1, -1 do if h[i] == f then table.remove(h, i) end end end}
  rawset(t, name, e); return e end})
local function fire(name, ...) local h = {}; for i, f in ipairs(handlers[name] or {}) do h[i] = f end; for _, f in ipairs(h) do f(...) end end
local function nh(name) return #(handlers[name] or {}) end
local lines = {}
local realprint = print
function print(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end; lines[#lines + 1] = table.concat(t, " ") end
local function saidN(pat) local k = 0; for _, l in ipairs(lines) do if l:find(pat, 1, true) then k = k + 1 end end return k end
local function line(pat) for _, l in ipairs(lines) do if l:find(pat, 1, true) then return l end end return nil end
local function last() return lines[#lines] end
local n, fails = 0, 0
local function expect(name, c, info) n = n + 1; if c then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name .. (info and ("  -- " .. tostring(info)) or "")) end end
local function approx(a, b) return type(a) == "number" and math.abs(a - b) < 1e-6 end

-- ---------- mocks ----------
local mins = 0                                   -- world-age minutes; world age 0 = 07:00 on day 1
local function at(day, hh, mm) return ((day - 1) * 24 - 7 + hh) * 60 + (mm or 0) end
local function H(day, hh, mm) return at(day, hh, mm) / 60 end
function getGameTime() return { getWorldAgeHours = function() return mins / 60 end,
  getTimeOfDay = function() return (mins / 60 + 7) % 24 end } end

local mp = false
function isClient() return mp end

local md, mdCalls = {}, 0
ModData = { getOrCreate = function(k) mdCalls = mdCalls + 1; md[k] = md[k] or {}; return md[k] end }
local function S() return md.EmpireHordeNight end

local randQ, randLog, randMode = {}, {}, "queue"
function ZombRand(a) randLog[#randLog + 1] = a
  if #randQ > 0 then return table.remove(randQ, 1) end
  if randMode == "random" then return math.random(0, a - 1) end
  return 0 end

local sounds = {}
local function recSound(src, x, y, z, r, v) sounds[#sounds + 1] = { src = src, x = x, y = y, z = z, r = r, v = v, t = mins } end

local said, halos = {}, {}
local playerPresent, playerDead = true, false
local P = { isDead = function() return playerDead end, Say = function(self, s) said[#said + 1] = { text = s, t = mins } end,
  getX = function() return 1000 end, getY = function() return 1000 end }
function getSpecificPlayer(i) if playerPresent then return P end return nil end
HaloTextHelper = { addTextWithArrow = function(p, text, sep, arrow, col) halos[#halos + 1] = { p = p, text = text, col = col, t = mins } end,
  getColorRed = function() return "red" end, getColorGreen = function() return "green" end }

local zombies = {}
local function zed(x, y, dead, id) return { getX = function() return x end, getY = function() return y end,
  isDead = function() return dead or false end, id = id } end
local cellThrows = false
function getCell() if cellThrows then error("no cell") end
  return { getZombieList = function() return { size = function() return #zombies end, get = function(_, i) return zombies[i + 1] end } end } end
BanditZombie = { CacheLightB = { [77] = { brain = {} } } }
BanditUtils = { GetZombieID = function(z) return z.id end }

local BASE = { x1 = 6063, x2 = 6150, y1 = 5204, y2 = 5276, z = 0 }
local haveBase = true
EmpireBases = { getEmpireZoneBase = function() if not haveBase then return nil end
  local c = {}; for k, v in pairs(BASE) do c[k] = v end; return c end, list = function() return {} end }

local function load_(src)
  handlers = {}; EmpireHordeNight = nil
  assert(load(src or SRC, "hordenight"))()
  return EmpireHordeNight
end
local function fresh(src)
  md = {}; lines = {}; sounds = {}; said = {}; halos = {}; randQ = {}; randLog = {}; zombies = {}; randMode = "queue"
  mp = false; playerPresent = true; playerDead = false; haveBase = true; cellThrows = false; addSound = recSound
  EmpireBases.list = function() return {} end
  return load_(src)
end
local function tick() fire("EveryTenMinutes") end
local function runTo(target) while mins < target do mins = mins + 10; tick() end end
local function soundsBetween(t1, t2) local out = {}; for _, s in ipairs(sounds) do if s.t >= t1 and s.t <= t2 then out[#out + 1] = s end end return out end
local function soundAt(t) for _, s in ipairs(sounds) do if s.t == t then return s end end return nil end
local function saidAt(text) for _, s in ipairs(said) do if s.text == text then return s.t end end return nil end
local function saidCount(text) local k = 0; for _, s in ipairs(said) do if s.text == text then k = k + 1 end end return k end
local function dist(s, x, y) return math.sqrt((s.x - x) ^ 2 + (s.y - y) ^ 2) end
-- a new save: the first tick at day 1 09:00 schedules the first horde for day 5 (ZombRand 0 = 4 days)
local function newSave(src) local M = fresh(src); mins = at(1, 9); randQ = { 0 }; tick(); return M end

-- 0. hooks
local M = fresh()
expect("hooks EveryTenMinutes once", nh("EveryTenMinutes") == 1)
expect("nothing per frame", nh("OnTick") == 0 and nh("OnPlayerUpdate") == 0 and nh("OnRenderTick") == 0)

-- 1. SCHEDULE: 4-6 days, first horde not tonight
M = newSave()
expect("first run schedules the first horde 4 days out at 16:00 (ZombRand 0)", approx(S().nextStart, H(5, 16)), S().nextStart)
expect("ZombRand picks among 3 (4, 5 or 6 days)", randLog[1] == 3)
expect("first horde is not tonight", S().nextStart > H(1, 23, 59))
expect("one console line with the day", saidN("[EmpireHordeNight] horde nights on: first horde on day 5 at 16:00 (in 4 days)") == 1, last())
expect("enabled by default, no horde yet", M.isEnabled() and S().count == 0 and S().active == nil)
expect("menu label shows the next day", M.menuLabel() == "Horde nights: ON (next: day 5, in 4 days)", M.menuLabel())
fresh(); mins = at(1, 15); randQ = { 2 }; tick()
expect("ZombRand 2: 6 days out (day 7 16:00), even when it runs at 15:00", approx(S().nextStart, H(7, 16)))
do
  local seen, bad = {}, 0
  for i = 1, 200 do
    fresh(); randMode = "random"; mins = at(1 + (i % 5), (i * 7) % 24, (i % 6) * 10); tick()
    local today = (mins / 60) - ((mins / 60 + 7) % 24)
    local days = (S().nextStart - 16 - today) / 24
    if not (approx(days, 4) or approx(days, 5) or approx(days, 6)) then bad = bad + 1 end
    seen[math.floor(days + 0.5)] = true
  end
  expect("200 first runs at any hour: always 4, 5 or 6 days later at 16:00, all three seen", bad == 0 and seen[4] and seen[5] and seen[6], bad)
end

-- 2. SET OFF at 16:00
M = newSave()
randQ = { 0 }                                    -- direction: the first of 8 (north)
runTo(at(5, 15, 50))
expect("nothing before 16:00 (no sound, no horde)", #sounds == 0 and S().active == nil and #halos == 0)
runTo(at(5, 16))
local GATHER_N = "A horde is gathering to the north. It should reach the base around midnight."
expect("set off at 16:00: horde 1 running, counted", S().active ~= nil and S().active.n == 1 and S().count == 1)
expect("console set-off line", line("[EmpireHordeNight] set off: horde 1 from north, lure at 6106,4984 radius 80") ~= nil, line("set off"))
expect("set-off line gives the stop point and the times", line("radius 80 (reaches 6106,5192 about 23:00, holds there until 02:00)") ~= nil, line("set off"))
expect("red halo to the player with the warning", #halos == 1 and halos[1].text == GATHER_N and halos[1].col == "red" and halos[1].p == P, halos[1] and halos[1].text)
expect("the player says it too", saidCount(GATHER_N) == 1)
local s1 = sounds[1]
expect("first lure at once: 220 tiles north of the base edge, radius 80, volume 80, no source, z 0",
  #sounds == 1 and s1.t == at(5, 16) and s1.x == 6106 and s1.y == 4984 and s1.r == 80 and s1.v == 80 and s1.src == nil and s1.z == 0,
  s1 and (s1.x .. "," .. s1.y .. " r" .. s1.r))
expect("menu: horde under way, tonight not offered", M.menuLabel() == "Horde nights: ON (horde under way)" and M.canTonight() == false and M.tonight(P) == false)

-- 3. WALK IN, close warning, arrival counts
zombies = { zed(6100, 5164), zed(6190, 5250), zed(6100, 5163), zed(6191, 5250), zed(6100, 5240),
            zed(6110, 5190, true), zed(6106, 5192, false, 77), zed(6105, 5191) }
runTo(at(5, 23))
local walk = soundsBetween(at(5, 16), at(5, 22, 50))
local okR, okX, okStep, minStep, maxStep = true, true, true, 99, 0
for i, s in ipairs(walk) do
  if s.r ~= 80 or s.v ~= 80 then okR = false end
  if s.x ~= 6106 then okX = false end
  if i > 1 then local d = s.y - walk[i - 1].y; minStep = math.min(minStep, d); maxStep = math.max(maxStep, d); if d < 4 or d > 6 then okStep = false end end
end
expect("42 walking sounds 16:00..22:50, every 10 minutes, all radius 80", #walk == 42 and okR, #walk)
expect("the lure walks straight south toward the base, 4-6 tiles every tick (evenly)", okX and okStep, minStep .. ".." .. maxStep)
local arr = soundAt(at(5, 23))
expect("22:50: one step from the stop point", 5192 - walk[#walk].y >= 4 and 5192 - walk[#walk].y <= 6, walk[#walk].y)
expect("23:00: the lure stands 12 tiles outside the north edge, radius 60", arr and arr.x == 6106 and arr.y == 5192 and BASE.y1 - arr.y == 12
  and arr.r == 60 and arr.v == 60, arr and (arr.x .. "," .. arr.y .. " r" .. arr.r))
expect("one 'close' warning, an hour out (22:00)", saidCount("The horde is close: north side.") == 1 and saidAt("The horde is close: north side.") == at(5, 22))
expect("a walking line each game hour for tuning (17:00..22:00)", saidN("[EmpireHordeNight] walking: horde 1 lure at 6106,") == 6)
expect("the 22:00 walking line counts the loaded zombies around the lure (crew, dead and far ones left out)",
  line("walking: horde 1 lure at 6106,5162, 41 tiles from the base edge, 4 loaded zombies within 80 tiles of it") ~= nil, line("5162"))
expect("arrival count: live zombies within 40 tiles of the base (dead, crew and 41 out left out)",
  line("[EmpireHordeNight] arrived: 4 zombies near the base (horde 1 from the north, holding at 6106,5192 until 02:00)") ~= nil, line("arrived"))
zombies[#zombies + 1] = zed(6100, 5200); zombies[#zombies + 1] = zed(6101, 5200); zombies[#zombies + 1] = zed(6102, 5200)
runTo(at(6, 0))
expect("an hour later: counted again", line("[EmpireHordeNight] an hour later: 7") ~= nil and saidN("an hour later") == 1, line("an hour later"))

-- 4. AT THE WALLS until 02:00, then stop and schedule
randQ = { 1 }                                    -- next horde: 5 days
runTo(at(6, 4))
local hold = soundsBetween(at(5, 23), at(6, 4))
local okHold = true
for _, s in ipairs(hold) do if s.x ~= 6106 or s.y ~= 5192 or s.r ~= 60 then okHold = false end end
expect("holds at the wall 23:00..01:50 (18 sounds, same spot, radius 60)", #hold == 18 and okHold and hold[#hold].t == at(6, 1, 50), #hold)
expect("nothing after 02:00", soundAt(at(6, 2)) == nil and #sounds == 60)
expect("horde over: next one 5 days after the horde night (day 10 16:00)", S().active == nil and approx(S().nextStart, H(10, 16)))
expect("console: over line with the next date", line("[EmpireHordeNight] horde 1 over: the lure stopped at 02:00. Next horde on day 10 at 16:00 (5 days after this one)") ~= nil, line("over"))
expect("state remembers the count and the direction", S().count == 1 and S().lastDir == "N")
expect("arrival lines said once each", saidN("arrived:") == 1 and saidN("an hour later") == 1)

-- 5. horde 2: never the same direction, radius grows, diagonal geometry
randQ = { 0 }                                    -- the first of the 7 left: north-east
runTo(at(10, 16))
expect("horde 2 from the north-east (north excluded), radius 95",
  line("[EmpireHordeNight] set off: horde 2 from north-east, lure at 6305,5048 radius 95") ~= nil, line("horde 2"))
expect("NE warning", halos[#halos].text == "A horde is gathering to the north-east. It should reach the base around midnight.")
runTo(at(10, 23))
local a2 = S().active
expect("NE: at 23:00 the lure is 12 tiles out from the north-east corner", a2 and a2.arrivedAt and approx(math.sqrt((a2.lx - 6150) ^ 2 + (a2.ly - 5204) ^ 2), 12)
  and soundAt(at(10, 23)).x == 6158 and soundAt(at(10, 23)).y == 5195)
expect("NE close warning", saidCount("The horde is close: north-east side.") == 1)
do
  randMode = "random"; math.randomseed(7)
  local lastKey, repeats, seen, k = nil, 0, {}, 0
  for _ = 1, 500 do local dd = M.pickDir(lastKey); if dd.key == lastKey then repeats = repeats + 1 end; seen[dd.key] = true; lastKey = dd.key end
  for _ in pairs(seen) do k = k + 1 end
  expect("500 picks: never the same direction twice in a row, all 8 used", repeats == 0 and k == 8, repeats .. " repeats, " .. k .. " dirs")
  -- mutation: a pick that ignores the last direction repeats it
  local mut, reps = SRC:gsub("if dd%.key ~= last then pool", "if true then pool")
  if reps == 1 then
    local MM = load_(mut); lastKey, repeats = nil, 0
    for _ = 1, 500 do local dd = MM.pickDir(lastKey); if dd.key == lastKey then repeats = repeats + 1 end; lastKey = dd.key end
    expect("mutation: ignoring the last direction repeats it (the check above bites)", repeats > 0, repeats)
  else realprint("SKIP direction mutation (line not found)") end
  load_()
end

-- 6. radius growth and cap
M = fresh()
expect("radius 80, 95, 110 ... capped at 200", M.radiusFor(1) == 80 and M.radiusFor(2) == 95 and M.radiusFor(3) == 110
  and M.radiusFor(8) == 185 and M.radiusFor(9) == 200 and M.radiusFor(10) == 200 and M.radiusFor(40) == 200)
M = newSave(); S().count = 8; S().lastDir = "N"; randQ = { 3 }   -- the 4th of the 7 left (S)
runTo(at(5, 16))
expect("horde 9 sets off at radius 200 (the cap)", line("set off: horde 9 from south, lure at 6106,5496 radius 200") ~= nil and sounds[1].r == 200, line("set off"))

-- 7. a late load: saved mid-horde at 19:00, loaded again, and the game skips the ticks to 21:00; still arrives at 23:00
local function lateRun(src)
  newSave(src); randQ = { 4 }                    -- south
  runTo(at(5, 19))
  local before = soundAt(at(5, 19))
  load_(src)                                     -- a reload: fresh Lua, the save's ModData kept
  local resumed = S().active ~= nil and S().active.dir == "S"
  mins = at(5, 21); tick()                       -- no tick between 19:00 and 21:00
  runTo(at(5, 23))
  return before, resumed, soundAt(at(5, 21)), soundAt(at(5, 22, 50)), soundAt(at(5, 23))
end
do
  local before, resumed, s21, s2250, s23 = lateRun()
  expect("late load: the horde is still running after the reload", resumed)
  expect("late load: it carries on from where it was (not the start point)", s21 and before and s21.y < before.y and s21.y < 5496 and s21.x == 6106,
    s21 and s21.y)
  expect("late load: 22:50 within one (bigger) step of the stop point", s2250 and s2250.y - 5288 <= 10 and s2250.y - 5288 > 0, s2250 and s2250.y)
  expect("late load: 23:00 at the wall, 12 tiles south of the base", s23 and s23.y == 5288 and s23.y - BASE.y2 == 12 and s23.r == 60)
  -- mutation: a fixed step (the total ticks at set-off, not the ticks left) is far out at 22:50
  local mut, reps = SRC:gsub("local left = math%.max%(1, floor%(%(a%.arriveAt %- now%) %* 6 %+ 0%.5%)%)", "local left = 42")
  if reps == 1 then
    local _, _, _, m2250 = lateRun(mut)
    expect("mutation: a fixed step does not arrive on time (the check above bites)", m2250 and m2250.y - 5288 > 10, m2250 and m2250.y)
  else realprint("SKIP fixed-step mutation (line not found)") end
end

-- mutation: a lure that does not move
do
  local mut, reps = SRC:gsub("a%.lx, a%.ly = a%.lx %+ %(a%.ax %- a%.lx%) / left, a%.ly %+ %(a%.ay %- a%.ly%) / left", "a.lx, a.ly = a.lx, a.ly")
  if reps == 1 then
    newSave(mut); randQ = { 0 }; runTo(at(5, 23))
    local w = soundsBetween(at(5, 16), at(5, 22, 50))
    local moved = #w == 42 and w[42].y > w[1].y
    expect("mutation: a lure that does not move fails the walk checks", not moved and 5192 - w[#w].y > 6, w[#w].y)
  else realprint("SKIP no-move mutation (line not found)") end
end

-- 8. no base: skipped with one line and rescheduled; the registered Main base when nothing is painted
M = newSave(); haveBase = false; randQ = { 1 }
runTo(at(5, 23))
expect("no base: no sound, no horde, not counted", #sounds == 0 and S().active == nil and S().count == 0 and #halos == 0)
expect("no base: one console line", saidN("no Empire base found: horde skipped") == 1, last())
expect("no base: rescheduled 5 days later (day 10 16:00)", approx(S().nextStart, H(10, 16)) and line("next one on day 10 at 16:00 (5 days later)") ~= nil)
EmpireBases.list = function() return { { name = "Other", x1 = 1, x2 = 2, y1 = 1, y2 = 2 }, { name = "Main", x1 = 6150, x2 = 6063, y1 = 5276, y2 = 5204, z = 0 } } end
local fb = M.findBase()
expect("no painted base: the registered Main base, corners in order", fb and fb.x1 == 6063 and fb.x2 == 6150 and fb.y1 == 5204 and fb.y2 == 5276)
EmpireBases.list = function() return {} end

-- 9. player away, dead or missing: the lure still runs, no warnings
M = newSave(); playerPresent = false; randQ = { 0 }
runTo(at(5, 23))
expect("no player: the lure still runs from the base (43 sounds to 23:00, same spots)", #sounds == 43 and sounds[1].x == 6106 and sounds[1].y == 4984
  and soundAt(at(5, 23)).y == 5192)
expect("no player: no warnings, no errors", #halos == 0 and #said == 0 and saidN("failed") == 0)
M = newSave(); playerDead = true; randQ = { 0 }
runTo(at(5, 23))
expect("dead player: lure runs, no warnings", #sounds == 43 and #halos == 0 and #said == 0)
M = newSave(); randQ = { 0 }                     -- the player stands 5000 tiles away (P:getX() = 1000)
runTo(at(5, 16))
expect("player far away: the lure is placed from the base, not the player", sounds[1].x == 6106 and sounds[1].y == 4984 and #halos == 1)

-- 10. OFF stops at once; ON again schedules 4-6 days out; the menu toggle
M = newSave(); randQ = { 0 }
runTo(at(5, 18))
local k = #sounds
M.setEnabled(false)
expect("OFF mid-horde: console line, horde cleared", line("[EmpireHordeNight] horde nights off: horde 1 called off, the lure stopped") ~= nil
  and S().active == nil and S().enabled == false)
runTo(at(6, 3))
expect("OFF: not one more sound", #sounds == k, #sounds - k)
expect("OFF: label and tonight greyed", M.menuLabel() == "Horde nights: OFF" and M.canTonight() == false and M.tonight(P) == false)
randQ = { 0 }
M.setEnabled(true)
expect("ON again (day 6 03:00): the next horde 4 days from today, not at once", approx(S().nextStart, H(10, 16)) and S().active == nil, S().nextStart)
local r = M.toggle(P)
expect("menu toggle: OFF, red halo with the new label", r == false and halos[#halos].text == "Horde nights: OFF" and halos[#halos].col == "red")
r = M.toggle(P)
expect("menu toggle: ON keeps the date, green halo", r == true and approx(S().nextStart, H(10, 16)) and halos[#halos].col == "green"
  and halos[#halos].text == "Horde nights: ON (next: day 10, in 4 days)", halos[#halos].text)

-- 11. "Horde night: tonight"
M = newSave(); mins = at(1, 10)
expect("tonight offered when ON and nothing running", M.canTonight())
r = M.tonight(P)
expect("tonight at 10:00: the next horde at 16:00 today, nothing yet", r == "16:00" and approx(S().nextStart, H(1, 16)) and #sounds == 0 and S().active == nil)
expect("tonight at 10:00: says so", halos[#halos].text == "Horde night: tonight. It sets off at 16:00." and M.menuLabel() == "Horde nights: ON (next: day 1, tonight)", M.menuLabel())
randQ = { 0 }
runTo(at(1, 16))
expect("tonight at 10:00: sets off at 16:00", S().active ~= nil and sounds[1] and sounds[1].t == at(1, 16))

M = newSave(); mins = at(1, 18); randQ = { 2 }  -- east
r = M.tonight(P)
expect("tonight at 18:00: sets off at once, first sound now", r == "now" and #sounds == 1 and sounds[1].t == at(1, 18) and sounds[1].x == 6370 and sounds[1].y == 5240)
expect("tonight at 18:00: warning", halos[#halos].text == "A horde is gathering to the east. It should reach the base around midnight.")
runTo(at(1, 23))
local e2250, e23 = soundAt(at(1, 22, 50)), soundAt(at(1, 23))
expect("tonight at 18:00: compressed walk, 22:50 one step out", e2250 and e2250.x - 6162 > 0 and e2250.x - 6162 <= 8 and e2250.r == 80, e2250 and e2250.x)
expect("tonight at 18:00: 23:00 at the wall, 12 tiles east", e23 and e23.x == 6162 and e23.y == 5240 and e23.r == 60)

M = newSave(); mins = at(1, 22); randQ = { 6 }  -- west
r = M.tonight(P)
expect("tonight at 22:00: sets off at once, arrives within 2 hours", r == "now" and approx(S().active.arriveAt, H(2, 0)))
expect("tonight at 22:00: the warning says about 2 hours", halos[#halos].text == "A horde is gathering to the west. It should reach the base in about 2 hours.", halos[#halos].text)
randQ = { 0 }
runTo(at(2, 4))
local w2350, w00 = soundAt(at(1, 23, 50)), soundAt(at(2, 0))
expect("tonight at 22:00: 23:50 one step out, 00:00 at the wall 12 tiles west", w2350 and 6051 - w2350.x > 0 and 6051 - w2350.x <= 18
  and w00 and w00.x == 6051 and w00.r == 60, w2350 and w2350.x)
expect("tonight at 22:00: close warning at 23:00", saidAt("The horde is close: west side.") == at(1, 23))
expect("tonight at 22:00: holds until 02:00, then over", soundAt(at(2, 1, 50)) ~= nil and soundAt(at(2, 2)) == nil and S().active == nil
  and approx(S().nextStart, H(5, 16)))

-- 12. multiplayer client: nothing at all
M = fresh(); mp = true; mdCalls = 0; mins = at(1, 9)
runTo(at(9, 0))
expect("MP client: no ModData, no sound, nothing printed by the ticks", mdCalls == 0 and md.EmpireHordeNight == nil and #sounds == 0 and saidN("[EmpireHordeNight]") == 0)
expect("MP client: the menu buttons are off", M.ready() == false and M.canTonight() == false and M.tonight(P) == false
  and M.setEnabled(true) == false and M.isEnabled() == false and mdCalls == 0)

-- 13. a throwing addSound (and a throwing cell) never reaches the game's event loop
M = newSave(); randQ = { 0 }
addSound = function() error("engine says no") end
cellThrows = true
local ok, err = pcall(runTo, at(6, 3))
expect("throwing addSound: no error out of the tick", ok, err)
expect("throwing addSound: logged once", saidN("[EmpireHordeNight] addSound failed") == 1, saidN("addSound failed"))
expect("throwing addSound: the horde still runs its course", line("arrived: ? zombies near the base") ~= nil and line("horde 1 over") ~= nil
  and S().active == nil and S().nextStart ~= nil)
M = newSave(); randQ = { 0 }
addSound = nil
ok = pcall(runTo, at(5, 17))
expect("no addSound in the game at all: caught too", ok and saidN("addSound failed") == 1)
addSound = recSound
getGameTime = (function(real) return function() error("no clock") end end)(getGameTime)
M = fresh(); mins = at(1, 9)
ok = pcall(tick)
expect("throwing clock: no error, logged once", ok and saidN("clock failed") == 1)
getGameTime = function() return { getWorldAgeHours = function() return mins / 60 end, getTimeOfDay = function() return (mins / 60 + 7) % 24 end } end

-- 14. it never makes a zombie and never touches the sandbox (respawn stays off)
for _, w in ipairs({ "createHordeFromTo", "spawnHorde", "addZombiesInOutfit", "createZombie", "addZombie" }) do
  expect("source never calls " .. w, SRC:find(w, 1, true) == nil)
end
expect("source never touches sandbox options", SRC:find("SandboxVars", 1, true) == nil and SRC:find("getSandboxOptions", 1, true) == nil)
expect("the only world call is addSound with a nil source", select(2, SRC:gsub("addSound%(nil,", "")) == 1)

realprint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then os.exit(1) end
