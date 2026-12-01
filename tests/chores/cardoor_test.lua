-- Mock test for 04_CarDoor.lua (SRC): the walk to a car door that never ends (King, 1 Dec 2026).
-- Run: node tests/chores/runner.js EmpireQoL/42/media/lua/client/04_CarDoor.lua tests/chores/cardoor_test.lua
-- The whole suite is one function, so the mutations at the end can run it again on a broken copy of the source.
local realPrint = print
local SRCDOOR = SRC

local function suite(src, expect)
  local clock, lines, handlers, halos
  local function setup()
    clock, lines, handlers, halos = 1000, {}, {}, {}
    EmpireCarDoor = nil
    print = function(s) lines[#lines + 1] = tostring(s) end
    function getTimestampMs() return clock end
    function instanceof(o, cls) return type(o) == "table" and o.cls == cls end
    Events = { OnPlayerUpdate = { Add = function(f) handlers[#handlers + 1] = f end } }
    HaloTextHelper = { addTextWithArrow = function(p, msg) halos[#halos + 1] = msg end, getColorRed = function() return "red" end }
    Vector3f = { new = function()
      local v = { X = 0, Y = 0 }
      function v:x() return self.X end
      function v:y() return self.Y end
      return v
    end }
    ISTimedActionQueue = { queues = {} }
  end

  -- the door spot is at (10.5, 10.5); the crew member at the door is on square (10, 10)
  local crewAtDoor = { cls = "IsoZombie" }
  local crate = { isSolid = function() return true end, isSolidTrans = function() return false end,
                  getSprite = function() return { getName = function() return "crate_01" end } end }
  local function list(t) return { size = function() return #t end, get = function(_, i) return t[i + 1] end } end
  local function mkCell(blocked)
    return { getGridSquare = function(_, x, y, z)
      local here = (x == 10 and y == 10)
      return {
        getMovingObjects = function() return list((here and blocked) and { crewAtDoor } or {}) end,
        getObjects = function() return list((here and blocked) and { crate } or {}) end,
        getVehicleContainer = function() return nil end,
      }
    end }
  end

  local vehicle = { getScriptName = function() return "Base.TruckBox" end }
  function vehicle:getPassengerPosition(seat, which)
    if which ~= "outside" then return nil end
    return { getOffset = function() return "off" .. seat end }
  end
  function vehicle:getWorldPos(off, out) out.X, out.Y = 10.5, 10.5 end

  local player = { x = 14.5, y = 10.5, z = 0 }
  function player:getX() return self.x end
  function player:getY() return self.y end
  function player:getZ() return self.z end

  local function mkWalk(kind, seat)
    local a = { Type = "ISPathFindAction", goal = { kind or "VehicleSeat", vehicle, seat or 0 }, completed = 0, stopped = 0 }
    function a:forceComplete() self.completed = self.completed + 1 end
    function a:forceStop() self.stopped = self.stopped + 1 end
    return a
  end
  local function queue(a) ISTimedActionQueue.queues[player] = { queue = { a } } end
  local function tick(ms, n)  -- n updates, ms apart
    for _ = 1, n or 1 do
      clock = clock + ms
      for _, h in ipairs(handlers) do h(player) end
    end
  end
  local function lineWith(s) for _, l in ipairs(lines) do if l:find(s, 1, true) then return l end end return nil end

  local function boot(blocked)
    setup()
    getCell = function() return mkCell(blocked) end
    local chunk = assert(_G.load(src))
    chunk()
  end

  -- A: walking normally to the door, 0.1 tiles a tick, never stuck
  boot(true)
  expect("A registers one OnPlayerUpdate handler", #handlers == 1)
  local w = mkWalk(); queue(w)
  player.x, player.y = 14.5, 10.5
  for _ = 1, 30 do tick(100); player.x = player.x - 0.1 end
  expect("A a walk that gets closer is left alone", w.completed == 0 and w.stopped == 0)

  -- B: stuck on the spot right next to the door (1.0 tiles): let in after STUCK_MS, once
  boot(true)
  w = mkWalk(); queue(w)
  player.x, player.y = 11.5, 10.5
  tick(100)                 -- first sight
  tick(100, 9)              -- 900 ms still
  expect("B not yet at 900 ms", w.completed == 0)
  tick(100, 2)              -- 1100 ms still
  expect("B stuck 1 s next to the door: the walk is finished so the door opens", w.completed == 1 and w.stopped == 0)
  tick(100, 30)
  expect("B finished once, not every tick", w.completed == 1)
  local l = lineWith("[EmpireCarDoor]")
  expect("B one console line names the car, seat and distance", l ~= nil and l:find("TruckBox", 1, true) ~= nil
    and l:find("seat 0", 1, true) ~= nil and l:find("1.0 tiles", 1, true) ~= nil and l:find("let you in", 1, true) ~= nil)
  expect("B the line says what stands at the door", l ~= nil and l:find("NPC or zombie (on the spot)", 1, true) ~= nil
    and l:find("crate_01 (on the spot)", 1, true) ~= nil)
  expect("B no red line when it lets you in", #halos == 0)

  -- C: walking in place, creeping a hair closer each tick, still counts as stuck
  boot(false)
  w = mkWalk(); queue(w)
  player.x, player.y = 11.2, 10.5
  tick(100)
  for i = 1, 12 do player.x = 11.2 - 0.005 * i; tick(100) end
  expect("C walking in place (creeping a hair at a time) is stuck", w.completed == 1)
  l = lineWith("[EmpireCarDoor]")
  expect("C nothing at the door is said plainly", l ~= nil and l:find("nothing seen", 1, true) ~= nil)

  -- D: stuck 3 tiles away: not let in from there; after GIVEUP_MS the walk stops with a red line
  boot(true)
  w = mkWalk(); queue(w)
  player.x, player.y = 13.5, 10.5
  tick(100)
  tick(100, 20)             -- 2 s
  expect("D stuck far away is never let in", w.completed == 0)
  expect("D not given up at 2 s", w.stopped == 0)
  tick(100, 25)             -- 4.5 s
  expect("D given up after 4 s: the walk is stopped", w.stopped == 1 and w.completed == 0)
  expect("D a red line says the way is blocked", #halos == 1 and halos[1]:find("something is in the way", 1, true) ~= nil)
  expect("D the console says stopped", (lineWith("stopped") or ""):find("3.0 tiles", 1, true) ~= nil)

  -- E: other actions and other walks are never touched
  boot(false)
  local other = mkWalk("LocationF"); queue(other)
  player.x, player.y = 11.0, 10.5
  tick(100, 60)
  expect("E a walk somewhere else is left alone", other.completed == 0 and other.stopped == 0)
  local enter = { Type = "ISEnterVehicle", goal = { "VehicleSeat", vehicle, 0 }, completed = 0,
                  forceComplete = function(self) self.completed = self.completed + 1 end }
  queue(enter)
  tick(100, 60)
  expect("E the climb-in itself is left alone", enter.completed == 0)
  ISTimedActionQueue.queues[player] = nil
  tick(100, 5)
  expect("E no queue: nothing happens and no error", #lines == 0)

  -- F: a pause (no updates for 5 s) is not being stuck
  boot(false)
  w = mkWalk(); queue(w)
  player.x, player.y = 11.5, 10.5
  tick(100, 5)              -- 400 ms still
  tick(5000)                -- paused
  tick(100, 5)              -- 500 ms after the pause
  expect("F a pause does not count as stuck", w.completed == 0)
  tick(100, 7)
  expect("F stuck again after the pause: let in", w.completed == 1)

  -- G: a second E press makes a new walk, which is watched afresh
  boot(false)
  w = mkWalk(); queue(w)
  player.x, player.y = 11.5, 10.5
  tick(100, 5)
  local w2 = mkWalk(); queue(w2)
  tick(100, 8)
  expect("G a new walk restarts the clock", w2.completed == 0 and w.completed == 0)
  tick(100, 4)
  expect("G the new walk is let in when it is stuck", w2.completed == 1 and w.completed == 0)

  -- H: a car with no door spot, or one that throws, never breaks your update
  boot(false)
  local odd = { getPassengerPosition = function() error("no seat") end }
  local wo = { Type = "ISPathFindAction", goal = { "VehicleSeat", odd, 3 }, completed = 0, stopped = 0,
               forceComplete = function(self) self.completed = 1 end, forceStop = function(self) self.stopped = 1 end }
  queue(wo)
  player.x, player.y = 11.0, 10.5
  local okH = pcall(tick, 100, 60)
  expect("H a car with no door spot: no error and nothing forced", okH and wo.completed == 0 and wo.stopped == 0)
  expect("H no error line", lineWith("error") == nil)

  -- I: switched off
  boot(false)
  EmpireCarDoor.cfg.ENABLED = false
  w = mkWalk(); queue(w)
  player.x, player.y = 11.5, 10.5
  tick(100, 30)
  expect("I off: nothing is forced", w.completed == 0)
end

-- ===== the real run =====
local n, fails = 0, 0
local function expect(name, cond)
  n = n + 1
  if cond then realPrint("PASS " .. name) else fails = fails + 1; realPrint("FAIL " .. name) end
end
local okRun, errRun = pcall(suite, SRCDOOR, expect)
print = realPrint
expect("the suite ran to the end" .. (okRun and "" or (": " .. tostring(errRun))), okRun)

-- ===== mutations: each must make the suite fail =====
local function probe(src)
  local bad = 0
  local ok = pcall(suite, src, function(_, cond) if not cond then bad = bad + 1 end end)
  print = realPrint
  return ok and bad == 0
end
expect("M the probe passes on the real source", probe(SRCDOOR) == true)
local MUTANTS = {
  { "lets you in from any distance", "if d <= M.cfg.REACH and still >= M.cfg.STUCK_MS then", "if still >= M.cfg.STUCK_MS then" },
  { "no wait before letting in", "if d <= M.cfg.REACH and still >= M.cfg.STUCK_MS then", "if d <= M.cfg.REACH then" },
  { "settles every tick", "if s.done then s.lastSeen = t; return end", "if false then end" },
  { "a pause counts as stuck", "if (t - s.lastSeen) >= M.cfg.PAUSE_MS then", "if false then" },
  { "any walk is watched", "if type(g) ~= \"table\" or g[1] ~= \"VehicleSeat\" or g[2] == nil then return nil end", "if type(g) ~= \"table\" then return nil end" },
  { "jitter counts as progress", "if d < s.best - M.cfg.STEP then", "if d < s.best then" },
  { "never gives up far away", "elseif d > M.cfg.REACH and still >= M.cfg.GIVEUP_MS then", "elseif false then" },
}
for _, mu in ipairs(MUTANTS) do
  local a, b = SRCDOOR:find(mu[2], 1, true)
  if not a then expect("M mutation '" .. mu[1] .. "' applies", false)
  else expect("M mutation '" .. mu[1] .. "' is caught", probe(SRCDOOR:sub(1, a - 1) .. mu[3] .. SRCDOOR:sub(b + 1)) == false) end
end

realPrint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then os.exit(1) end
