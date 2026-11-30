-- Mock test for 18_Waypoints.lua (28 Nov 2026). Logic only: the real engine behaviour (does the truck really
-- come along) is settled by the [EmpireWaypoints] lines in console.txt on the first trip.
-- Run: node tests/chores/runner.js EmpireQoL/42/media/lua/client/18_Waypoints.lua tests/chores/waypoints_test.lua
local handlers = {}
Events = setmetatable({}, {__index = function(t, name)
  local e = {
    Add = function(f) handlers[name] = handlers[name] or {}; table.insert(handlers[name], f) end,
    Remove = function(f)
      for i, h in ipairs(handlers[name] or {}) do if h == f then table.remove(handlers[name], i); return end end
    end}
  rawset(t, name, e); return e end})
local function fire(name, ...) for _, h in ipairs({table.unpack(handlers[name] or {})}) do h(...) end end
local function count(name) return #(handlers[name] or {}) end
local printed = {}
local rawprint = print
print = function(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end
  printed[#printed + 1] = table.concat(t, " "); rawprint(...) end
local function logged(pat) for _, l in ipairs(printed) do if l:find(pat, 1, true) then return true end end return false end

Keyboard = {KEY_NUMPAD1 = 79}
local halos = {}
HaloTextHelper = {
  addTextWithArrow = function(p, msg) halos[#halos + 1] = msg end,
  getColorGreen = function() return 1 end, getColorWhite = function() return 2 end, getColorRed = function() return 3 end}
local function lastHalo() return halos[#halos] or "" end
local mdStore = {}
ModData = {getOrCreate = function(k) mdStore[k] = mdStore[k] or {}; return mdStore[k] end}
ISTimedActionQueue = {clear = function() end}
IsoFlagType = {water = "water"}
-- context menu mock
local lastMenu
ISContextMenu = {getNew = function(_, parent) local m = {opts = {}, subs = {}}
  m.addOption = function(self, name, target, fn, ...) local o = {name = name, target = target, fn = fn, args = {...}}; self.opts[#self.opts + 1] = o; return o end
  m.addSubMenu = function(self, opt, sub) opt.sub = sub end
  return m end}

-- world map mock (vanilla ISWorldMap.onRightMouseUp is debug-only; the mod wraps it)
local mapState = {debug = false, symbols = false, invalid = false, origCalls = 0, ctx = nil}
ISContextMenu.get = function(pn, x, y) mapState.ctx = ISContextMenu:getNew(nil); return mapState.ctx end
ISWorldMap = {onRightMouseUp = function(self, x, y) mapState.origCalls = mapState.origCalls + 1; return mapState.symbols end}
function getDebug() return mapState.debug end
function getWorld() return {getMetaGrid = function() return {isValidChunk = function() return not mapState.invalid end} end} end

-- physics offsets: the transform origin is (worldX - OFFX, height, worldY - OFFY)
local OFFX, OFFY = 1000, 2000
local function vec(x, y, z) local v = {X = x, Y = y, Z = z}
  function v:x() return self.X end function v:y() return self.Y end function v:z() return self.Z end
  function v:set(a, b, c) self.X, self.Y, self.Z = a, b, c; return self end
  return v end
Transform = {new = function() local t = {origin = vec(0, 0, 0)}; function t:getOrigin() return self.origin end; return t end}

local world = {loaded = true, vehicles = {}, blocked = {}}
local function sqFor(x, y, z)
  if not world.loaded then return nil end
  local key = math.floor(x) .. "," .. math.floor(y)
  local solid = world.allSolid or (world.solid and world.solid[key]) or false
  return {isFree = function() return not world.blocked[key] end, hasFloor = function() return true end,
          HasTree = function() return false end, hasWater = function() return world.water and world.water[key] or false end,
          isSolid = function() return solid end, isSolidTrans = function() return false end,
          has = function(_, flag) return world.edges and world.edges[key .. ":" .. tostring(flag)] or false end,
          getProperties = function() return {has = function() return false end} end}
end
function getCell() return {
  -- 42.22: java.util.Set, iterator only (no get(i): calling it throws)
  getVehicles = function() return {size = function() return #world.vehicles end,
    iterator = function() local i = 0; return {hasNext = function() return i < #world.vehicles end,
      next = function() i = i + 1; return world.vehicles[i] end} end} end,
  getGridSquare = function(_, x, y, z) return sqFor(x, y, z) end} end

-- call order across vehicles and the player (detach, move <id>, attach, teleport)
local calls = {}
local function callIndex(what) for i, c in ipairs(calls) do if c == what then return i end end return nil end
Vector3f = {new = function() return vec(0, 0, 0) end}
local HITCH = 2.5   -- the tow hitch sits 2.5 tiles behind the truck's centre and 2.5 in front of the trailer's: hitched = 5 apart

local function newVehicle(id, name, x, y)
  local v = {id = id, sqlId = id + 1000, name = name, x = x, y = y, z = 0, moves = {}, entered = nil, towing = nil, towedBy = nil}
  function v:getId() return self.id end
  function v:getSqlId() return self.sqlId end
  function v:getScriptName() return "Base." .. self.name end
  -- once the physics body has been written (setWorldTransform) the engine owns the position: world = origin + the
  -- CURRENT physics offset, and plain setX/setY writes no longer matter (as in the real game)
  function v:getX() if self.phys then return self.phys.x + OFFX end return self.x end
  function v:getY() if self.phys then return self.phys.y + OFFY end return self.y end
  function v:getZ() return self.z end
  function v:setX(a) self.x = a end function v:setY(a) self.y = a end function v:setZ(a) self.z = a end
  function v:getWorldTransform(t) t.origin:set(self:getX() - OFFX, self.z, self:getY() - OFFY); return t end
  function v:setWorldTransform(t) local o = t.origin
    if not (world.stubborn and #self.moves >= 1) then self.phys = {x = o:x(), y = o:z()}; self.z = o:y() end
    self.moves[#self.moves + 1] = {x = o:x() + OFFX, y = o:z() + OFFY, z = o:y()}; calls[#calls + 1] = "move " .. self.id end
  function v:setPhysicsActive() end
  function v:getVehicleTowing() return self.towing end
  function v:getVehicleTowedBy() return self.towedBy end
  function v:getTowAttachmentSelf() return self.attSelf end
  function v:getTowAttachmentOther() return self.attOther end
  function v:getSquare() return sqFor(self:getX(), self:getY(), 0) end
  -- vanilla VehicleCommands.detachTrailer: vehicle:breakConstraint(player, true, false)
  function v:breakConstraint(ch, forget, remote) calls[#calls + 1] = "detach"; self.breakArgs = {ch = ch, forget = forget, remote = remote}
    if self.stuckHitch then return end
    if self.towing then self.towing.towedBy = nil; self.towing = nil end
    if self.towedBy then self.towedBy.towing = nil; self.towedBy = nil end end
  -- vanilla VehicleCommands.attachTrailer: vehicleA:addPointConstraint(player, vehicleB, attachmentA, attachmentB)
  function v:addPointConstraint(ch, other, a, b) calls[#calls + 1] = "attach"; self.attachArgs = {ch = ch, other = other, a = a, b = b}
    self.towing, other.towedBy, self.attSelf, self.attOther = other, self, a, b end
  function v:getTowingWorldPos(a, out) return out:set(self:getX(), self:getY() + HITCH, 0) end
  function v:getTowedByWorldPos(b, out) return out:set(self:getX(), self:getY() - HITCH, 0) end
  -- the jar's check: both have physics, neither hitched, hitch points under 1 tile apart
  function v:canAttachTrailer(other, a, b) self.canAsked = (self.canAsked or 0) + 1
    if self.noPhysics or other.noPhysics or self.towing or other.towedBy then return false end
    local dx, dy = self:getX() - other:getX(), (self:getY() + HITCH) - (other:getY() - HITCH)
    return dx * dx + dy * dy < 1 end
  function v:enter(seat, ch) self.entered = {seat = seat, ch = ch}; return true end
  -- the outline: tiles within halfW (x) / halfL (y) of the centre tile (0/0 = just the centre)
  function v:isIntersectingSquare(x, y, z) local cx, cy = math.floor(self:getX()), math.floor(self:getY())
    return math.abs(x - cx) <= (self.halfW or 0) and math.abs(y - cy) <= (self.halfL or 0) end
  function v:getSeat() return 0 end
  function v:setCharacterPosition(ch, seat, where) self.pos = where; calls[#calls + 1] = "pos " .. where end
  function v:playPassengerAnim(seat, a) self.seatAnim = a end
  function v:updateHasExtendOffsetForExitEnd() self.extEnd = true end
  function v:getSpeed2D() return 0 end
  function v:isEngineRunning() return true end
  -- the long trip's engine calls (42.22.2 jar): exit(nil) = the database write in single player (returns false);
  -- exit(player) = out of the seat; removeFromWorld = out of the cell's vehicle list
  function v:exit(ch)
    if ch == nil then
      if self.failWrite then error("exit(nil) threw") end
      self.db = {x = self.x, y = self.y, z = self.z, squareNil = self.squareNil}; calls[#calls + 1] = "dbwrite " .. self.id
      return false
    end
    ch.vehicle = nil; calls[#calls + 1] = "exitseat"; return true
  end
  function v:setSquare(sq) self.squareNil = (sq == nil); calls[#calls + 1] = (sq == nil and "square nil " or "square back ") .. self.id end
  function v:removeFromWorld()
    for i, c in ipairs(world.vehicles) do if c == self then table.remove(world.vehicles, i); break end end
    self.removed = true; calls[#calls + 1] = "remove " .. self.id end
  function v:removeFromSquare() end
  world.vehicles[#world.vehicles + 1] = v
  return v
end

local P = {x = 100, y = 100, z = 0, chased = 0, vehicle = nil, tp = {}}
function P:isDead() return false end
function P:getX() return self.x end function P:getY() return self.y end function P:getZ() return self.z end
function P:getVehicle() return self.vehicle end
function P:PlayAnim(a) self.anim = a end
function P:getPlayerNum() return 0 end
function P:getStats() local s = self; return {getNumChasingZombies = function() return s.chased end, getNumVeryCloseZombies = function() return 0 end} end
function P:teleportTo(x, y, z) self.tp[#self.tp + 1] = {x = x, y = y, z = z}; self.x, self.y, self.z = x, y, z; self.vehicle = nil
  calls[#calls + 1] = "teleport"
  -- the real engine re-centres its physics frame when the player jumps: every physics body then reads shifted
  if world.recenter and #self.tp == 1 then OFFX = OFFX + world.recenter[1]; OFFY = OFFY + world.recenter[2] end end
function getSpecificPlayer() return P end

local events = {}
function triggerEvent(name, a) events[#events + 1] = {name = name, a = a} end
-- the destination area loads: a vehicle written to the database comes back where its row says, under a new runtime id
local function streamIn(v, newId)
  v.phys = nil; v.x, v.y, v.z = v.db.x, v.db.y, v.db.z; v.removed = nil
  if newId then v.id = newId end
  world.vehicles[#world.vehicles + 1] = v
end
local armed = {}
EmpireAutoChores = {armUnload = function(v) armed[#armed + 1] = v end}

local f = assert(load(SRC, "waypoints")); f()
local W = EmpireWaypoints
local n, fails = 0, 0
local function expect(name, c) n = n + 1; if c then print("PASS " .. name) else fails = fails + 1; print("FAIL " .. name) end end
local function near(a, b) return math.abs(a - b) < 1e-6 end
local function ticks(k) for _ = 1, k do fire("OnTick") end end
local function reset()
  world.vehicles = {}; world.loaded = true; world.blocked = {}; P.tp = {}; P.vehicle = nil; P.chased = 0
  world.recenter = nil; world.stubborn = nil; world.solid = nil; world.allSolid = nil; world.edges = nil; OFFX, OFFY = 1000, 2000
  P.anim = nil
  P.x, P.y, P.z = 100, 100, 0; armed = {}; halos = {}; calls = {}; events = {}
  mdStore.EmpireWaypoints = nil; handlers.OnTick = {}; handlers.EveryOneMinute = {}
end
-- hitch a trailer behind a truck the way the game leaves them: 5 tiles behind, hitch points together
local function hitch(truck, trailer, a, b)
  trailer.x, trailer.y = truck.x, truck.y + 2 * HITCH
  truck.towing, trailer.towedBy, truck.attSelf, truck.attOther = trailer, truck, a or "trailer", b or "trailer"
end
-- a trailer's load: the engine code must never touch it
local function cargo(trailer)
  local c = {items = {"Base.Plank", "Base.Nails", "Base.Hammer"}, touched = 0}
  function c:getItems() self.touched = self.touched + 1; return self.items end
  function c:Remove() self.touched = self.touched + 1 end
  function c:AddItem() self.touched = self.touched + 1 end
  trailer.container = c
  return c
end
local function cargoIntact(c) return c.touched == 0 and #c.items == 3 and c.items[1] == "Base.Plank" and c.items[3] == "Base.Hammer" end

-- 1. no built-in Base any more (King, 30 Nov: "having a wrong place is fucked"); home = the painted Empire base
local zones, zver = {}, 1
EmpireZones = {all = function() return zones end, parseKey = function(k)
  local x, y, z = k:match("(-?%d+),(-?%d+),(-?%d+)"); return tonumber(x), tonumber(y), tonumber(z) end}
EmpireZones.version = zver
local painted = nil
EmpireBases = {getEmpireZoneBase = function() return painted end}
local function paint(x1, y1, x2, y2)
  local t = {}
  for x = x1, x2 do for y = y1, y2 do t[x .. "," .. y .. ",0"] = true end end
  zones = {["1"] = {type = "base", tiles = t}}; EmpireZones.version = EmpireZones.version + 1
  painted = {x1 = x1, y1 = y1, x2 = x2, y2 = y2, z = 0, zmin = 0, zmax = 0}
end
local function unpaint() zones = {}; painted = nil; EmpireZones.version = EmpireZones.version + 1 end
local function saveBase() local d0 = W.store(); d0.list[#d0.list + 1] = {name = "Base", x = 6032, y = 5238, z = 0, hasV = false} end
local function start() reset(); fire("OnGameStart"); saveBase() end

reset(); fire("OnGameStart")
local d = W.store()
expect("a new game has no built-in places", #d.list == 0 and W.home() == nil)
expect("OnGameStart leaves no tick handler", count("OnTick") == 0)
-- King's save: the untouched built-in Base plus his own River Patrol inside his painted base
reset()
mdStore.EmpireWaypoints = {seeded = true, list = {{name = "Base", x = 6032, y = 5238, z = 0, hasV = false},
  {name = "River Patrol", x = 6101, y = 5256, z = 0, hasV = false, typed = true}}}
calls = {}
fire("OnGameStart")
d = W.store()
expect("the built-in Base is removed from his save", #d.list == 1 and d.list[1].name == "River Patrol")
expect("console says so", logged("removed the built-in Base waypoint (Riverside station 6032,5238)"))
paint(6073, 5214, 6140, 5266)
local home, hb = W.home()
expect("home = River Patrol, the place he saved inside his painted base", home == d.list[1] and hb ~= nil)
saveBase(); fire("OnGameStart")
expect("removed once only: a Base he saves there later stays", #W.store().list == 2)
expect("a Base outside the painted base doesn't take over home", W.home() == W.store().list[1])
W.store().list[3] = {name = "base", x = 6120, y = 5220, z = 0, hasV = false}
expect("a place called Base inside the painted base is home first", W.home() == W.store().list[3])
-- a Base he moved is his, never removed
reset()
mdStore.EmpireWaypoints = {seeded = true, list = {{name = "Base", x = 6100, y = 5250, z = 0, hasV = false}}}
fire("OnGameStart")
expect("a Base he moved is kept", #W.store().list == 1 and W.store().list[1].x == 6100)
-- nothing saved inside the painted base: home is its middle tile
reset(); fire("OnGameStart")
paint(6073, 5214, 6140, 5266)
home = W.home()
expect("no place saved there: home is the painted base's middle", home and home.painted and home.name == "Empire base"
  and math.floor(home.x) == 6106 and math.floor(home.y) == 5240 and home.z == 0)
P.x, P.y = 3600, 10925
fire("OnKeyPressed", 79)
expect("Numpad 1 goes to the middle of the painted base", #P.tp == 1 and near(P.tp[1].x, 6106.5) and near(P.tp[1].y, 5240.5))
ticks(20)
P.x, P.y = 6145, 5216   -- the base's corner, 46 tiles from its middle
fire("OnKeyPressed", 79)
expect("anywhere in the painted base counts as home: Numpad 1 goes back", #P.tp == 2 and near(P.tp[2].x, 3600))
ticks(20)
unpaint(); reset(); fire("OnGameStart"); halos = {}
P.x, P.y = 3600, 10925
fire("OnKeyPressed", 79)
expect("no painted base, no Base place: Numpad 1 says how to get a home", #P.tp == 0 and lastHalo():find("paint your base"))

-- 2. save: on foot, then with a truck beside you; same name updates in place
start()
expect("save on foot", W.saveHere(P, "Echo Creek") and W.store().list[2].name == "Echo Creek" and W.store().list[2].hasV == false)
local truck = newVehicle(7, "Tatra815", 103, 100)
P.x = 106; P.y = 100
expect("save with truck near saves its spot", W.saveHere(P, "echo creek") and #W.store().list == 2
  and W.store().list[2].hasV and W.store().list[2].vx == 103 and W.store().list[2].x == 106)
for i = 1, 20 do W.saveHere(P, "wp" .. i) end
expect("list capped at MAX_WAYPOINTS", #W.store().list == W.CFG.MAX_WAYPOINTS)
expect("blank name refused", W.saveHere(P, "   ") == false)

-- 3. guards
start(); P.chased = 2
expect("chased: travel refused", W.travelTo(P, "Base", false) == false and #P.tp == 0 and lastHalo():find("Zombies"))
P.chased = 0

-- 4. travel on foot
expect("on foot travel teleports the player", W.travelTo(P, "Base", false) and #P.tp == 1 and P.tp[1].x == 6032 and P.tp[1].y == 5238)
expect("travel arms the arrival tick", count("OnTick") == 1)
expect("second trip blocked while arriving", W.travelTo(P, "Base", false) == false)
ticks(20)
expect("on foot arrival message and tick removed", lastHalo():find("Arrived at Base") and count("OnTick") == 0)
expect("back remembers the departure spot", W.store().back and W.store().back.x == 100 and W.store().back.hasV == false)

-- 5. travel with the truck you sit in: relative layout (waypoint has no truck spot). The destination is not loaded:
--    a LONG trip (King, 30 Nov 2026: "the vehicle with teleport lags behidn"). The truck goes through the database
--    first (row written, out of the world), you jump STASH_TICKS later, and it loads at the destination from its row.
start()
truck = newVehicle(7, "Tatra815", 100, 100); P.vehicle = truck
world.loaded = false
expect("seated travel starts", W.travelTo(P, "Base", true))
local mv = truck.moves[1]
expect("truck physics-teleported by the world delta (offsets respected)", mv and near(mv.x, 6032) and near(mv.y, 5238) and near(mv.z, 0))
expect("truck fields also written", near(truck.x, 6032) and near(truck.y, 5238))
expect("long trip: out of the seat first (vanilla's exit + OnExitVehicle), then moved, square cleared, row written, out of the world",
  callIndex("exitseat") and callIndex("exitseat") < callIndex("move 7") and callIndex("move 7") < callIndex("square nil 7")
  and callIndex("square nil 7") < callIndex("dbwrite 7") and callIndex("dbwrite 7") < callIndex("remove 7")
  and events[1] and events[1].name == "OnExitVehicle" and events[1].a == P)
expect("long trip: the row says the destination, written with no square (no clamp to the old one)",
  truck.db and near(truck.db.x, 6032) and near(truck.db.y, 5238) and truck.db.squareNil == true and truck.removed and #world.vehicles == 0)
expect("long trip: you have not jumped yet, the halo says the truck is sent ahead", #P.tp == 0 and lastHalo():find("Sending the Tatra815 ahead"))
ticks(W.CFG.STASH_TICKS - 1)
expect("long trip: still standing still one tick before the jump", #P.tp == 0)
ticks(1)
expect("player teleported to the truck spot after the database write", #P.tp == 1 and P.tp[1].x == 6032 and P.tp[1].y == 5238)
ticks(60)
expect("destination not loaded: still waiting, nothing entered", count("OnTick") == 1 and truck.entered == nil)
world.loaded = true
streamIn(truck, 99)
local decoy7 = newVehicle(7, "Wreck", 6034, 5238); decoy7.sqlId = 5555   -- another vehicle now has the old runtime id
ticks(20)
expect("loaded from its row under a new runtime id: found by database id, driver put back in seat 0",
  truck.entered and truck.entered.seat == 0 and truck.entered.ch == P and decoy7.entered == nil)
expect("arrival says it came with the truck", lastHalo():find("with the Tatra815"))
expect("unload armed on the truck", armed[1] == truck)
expect("tick removed when done", count("OnTick") == 0)
expect("Numpad 1 knows it under its new runtime id", W.store().mine == 99)

-- 5a. long trip with a trailer: unhitched, both rows written at their spots (trailer behind), both out of the world;
--     both load from the database and are hitched again
start()
truck = newVehicle(30, "Tatra815", 100, 100); P.vehicle = truck
local trailer = newVehicle(60, "TrailerCover", 0, 0); hitch(truck, trailer)
local load = cargo(trailer)
world.loaded = false
expect("long trip with a trailer starts", W.travelTo(P, "Base", true))
expect("long trip: unhitched, then both rows written, then both out of the world",
  callIndex("detach") < callIndex("dbwrite 30") and callIndex("dbwrite 30") < callIndex("dbwrite 60")
  and callIndex("dbwrite 60") < callIndex("remove 30") and trailer.removed and #world.vehicles == 0
  and near(trailer.db.x, 6032) and near(trailer.db.y, 5243))
ticks(W.CFG.STASH_TICKS)
world.loaded = true
streamIn(truck, 101); streamIn(trailer, 102)
ticks(20)
expect("long trip: both loaded from the database, seated and hitched again, contents untouched",
  truck.entered and truck.towing == trailer and trailer.towedBy == truck and lastHalo():find("and its trailer") and cargoIntact(load)
  and count("OnTick") == 0)

-- 5b. a vehicle with no database id yet (getSqlId -1): it could not be found after a reload, so it moves in the world
start()
truck = newVehicle(31, "Tatra815", 100, 100); truck.sqlId = -1; P.vehicle = truck
world.loaded = false
W.travelTo(P, "Base", true)
expect("no database id: in-world move and jump at once, nothing written or removed",
  #P.tp == 1 and callIndex("dbwrite 31") == nil and callIndex("remove 31") == nil and #truck.moves == 1)

-- 5c. the write call fails: nothing leaves the world, the square is put back, the trip carries on in the world
start()
truck = newVehicle(32, "Tatra815", 100, 100); P.vehicle = truck; truck.failWrite = true
function truck:getSquare() return {old = true} end   -- the square it stands on (the departure area is loaded)
world.loaded = false
W.travelTo(P, "Base", true)
expect("write fails: square put back, not removed, jump at once", callIndex("square back 32") and callIndex("remove 32") == nil
  and not truck.removed and #P.tp == 1 and world.vehicles[1] == truck)

-- 5d. heights: the physics origin's Y is metres, a level is 2.44949 m (it used to add levels as metres)
start()
W.store().list[#W.store().list + 1] = {name = "Roof", x = 300, y = 300, z = 1, hasV = true, vx = 304, vy = 300, vz = 1}
truck = newVehicle(33, "Tatra815", 104, 100)
W.travelTo(P, "Roof", true)
expect("one level up = 2.44949 m up in the physics frame", truck.moves[1] and math.abs(truck.moves[1].z - 2.44949) < 1e-6)

-- 6. saved truck spot + player on foot beside it: keeps the same side
start()
W.store().list[#W.store().list + 1] = {name = "Yard", x = 500, y = 500, z = 0, hasV = true, vx = 505, vy = 502, vz = 0}
truck = newVehicle(9, "Defender", 104, 100)   -- 4 east of the player
expect("on-foot with truck", W.travelTo(P, "Yard", true))
mv = truck.moves[1]
expect("truck lands on the saved spot", mv and near(mv.x, 505) and near(mv.y, 502))
expect("you land beside it, same side", near(P.tp[1].x, 501) and near(P.tp[1].y, 502))
ticks(20)
expect("not seated: not put in the seat", truck.entered == nil and lastHalo():find("Arrived at Yard with"))

-- 7. the truck does not make it across
start()
truck = newVehicle(11, "Tatra815", 100, 100); P.vehicle = truck
W.travelTo(P, "Base", true)
for i = #world.vehicles, 1, -1 do table.remove(world.vehicles, i) end   -- not streamed in yet
ticks(20 * 4)
expect("a truck that has not loaded uses no looks: still waiting after 80 ticks (28 Nov: gave up here)",
  count("OnTick") == 1 and not lastHalo():find("not loaded"))
ticks(W.CFG.VERIFY_TICKS)
expect("after VERIFY_TICKS: says where it should appear, trip ends, late watch starts",
  lastHalo():find("has not loaded yet: it should appear near 6032,5238") and count("OnTick") == 0 and count("EveryOneMinute") == 1)
fire("EveryOneMinute")
expect("late watch: still not loaded, keeps watching", count("EveryOneMinute") == 1 and #truck.moves == 1)
truck.phys = {x = 6053 - OFFX, y = 5238 - OFFY}; world.vehicles[1] = truck     -- streams in 21 tiles off
fire("EveryOneMinute")
expect("late watch: streamed in 21 tiles off, shifted onto the target once", #truck.moves == 2 and near(truck:getX(), 6032))
fire("EveryOneMinute")
expect("late watch: on target, says it arrived, arms the unload, stops", lastHalo():find("has arrived") and armed[1] == truck
  and count("EveryOneMinute") == 0)

-- 7a. a truck that never streams in: the late watch stops after LATE_MINUTES
reset(); handlers.EveryOneMinute = {}; fire("OnGameStart"); saveBase()
truck = newVehicle(13, "Tatra815", 100, 100); P.vehicle = truck
W.travelTo(P, "Base", true)
world.vehicles = {}
ticks(W.CFG.VERIFY_TICKS)
for _ = 1, W.CFG.LATE_MINUTES do fire("EveryOneMinute") end
expect("late watch gives up after LATE_MINUTES", count("EveryOneMinute") == 0)

-- 7b. the real engine re-centres its physics frame on the player's jump: the truck lands ~69 tiles off
--     (28 Nov 2026 first trip). The arrival check measures the error and shifts it onto the target.
start()
truck = newVehicle(40, "Tatra815", 100, 100); P.vehicle = truck
world.recenter = {49, 49}
W.travelTo(P, "Base", true)
expect("first move lands off target after the re-centre", math.abs(truck:getX() - 6032) > 40 and math.abs(truck:getY() - 5238) > 40)
ticks(20)
expect("first look finds it off and shifts it again", #truck.moves == 2 and count("OnTick") == 1 and truck.entered == nil)
ticks(20)
expect("second look: truck on target, driver seated, trip done",
  near(truck:getX(), 6032) and near(truck:getY(), 5238) and truck.entered and truck.entered.seat == 0
  and lastHalo():find("with the Tatra815") and count("OnTick") == 0)

-- 7c. a truck that will not move: after VEHICLE_FIXES corrections it is reported with where it is, not "left behind"
start()
truck = newVehicle(41, "Tatra815", 100, 100); P.vehicle = truck
world.recenter = {49, 49}; world.stubborn = true
W.travelTo(P, "Base", true)
ticks(20 * 12)
expect("stubborn truck: exactly VEHICLE_FIXES corrections tried", #truck.moves == 1 + W.CFG.VEHICLE_FIXES)
expect("stubborn truck: message says how far it is", lastHalo():find("ended up %d+ tiles away") and count("OnTick") == 0 and truck.entered == nil)

-- 8. the trailer comes too (King, 29 Nov 2026). Until then a towing truck was refused here.
start()
truck = newVehicle(12, "Tatra815", 100, 100); P.vehicle = truck
trailer = newVehicle(50, "TrailerCover", 0, 0); hitch(truck, trailer)
load = cargo(trailer)
local pv, pwhy, ptr = W.pickVehicle(P, true)
expect("towing truck: now offered, with its trailer", pv == truck and pwhy == nil and ptr == trailer)
P.vehicle = nil; P.x, P.y = 101, 106     -- standing beside the trailer: it is the nearest vehicle
pv, pwhy, ptr = W.pickVehicle(P, true)
expect("standing by the trailer: the truck pulling it is the one that comes", pv == truck and ptr == trailer)
P.x, P.y = 100, 100; P.vehicle = truck
local tmenu = ISContextMenu:getNew(nil)
fire("OnFillWorldObjectContextMenu", 0, tmenu, {}, false)
local trow = nil
for _, o in ipairs(tmenu.opts[1].sub.opts) do if o.name:find("Go to Base with") then trow = o.name end end
expect("menu row names the trailer", trow == "Go to Base with the Tatra815 and its trailer")
expect("towing truck: the trip starts", W.travelTo(P, "Base", true) == true)
local iD, iT, iR, iP = callIndex("detach"), callIndex("move 12"), callIndex("move 50"), callIndex("teleport")
expect("unhitched first (vanilla's breakConstraint(player, true, false)), then truck and trailer moved, then the jump",
  iD and iT and iR and iP and iD < iT and iT < iR and iR < iP
  and truck.breakArgs.ch == P and truck.breakArgs.forget == true and truck.breakArgs.remote == false)
expect("not hitched during the jump", truck.towing == nil and trailer.towedBy == nil)
expect("truck to the base, trailer to its spot behind it (same layout)",
  near(truck.moves[1].x, 6032) and near(truck.moves[1].y, 5238) and near(trailer.moves[1].x, 6032) and near(trailer.moves[1].y, 5243))
ticks(20)
expect("arrival: driver back in the seat", truck.entered and truck.entered.seat == 0 and truck.entered.ch == P)
expect("arrival: hitched again with vanilla's addPointConstraint and the rig's own attachment names",
  truck.towing == trailer and trailer.towedBy == truck and truck.attachArgs.ch == P and truck.attachArgs.other == trailer
  and truck.attachArgs.a == "trailer" and truck.attachArgs.b == "trailer")
expect("hitched at the tow hitch: trailer centre 5 tiles behind the truck, no extra shift",
  near(trailer:getX(), truck:getX()) and near(trailer:getY(), truck:getY() + 5) and #trailer.moves == 1)
expect("halo: arrived with the truck and its trailer", lastHalo() == "Arrived at Base with the Tatra815 and its trailer")
expect("trailer contents untouched (no container call, same three items)", cargoIntact(load))
expect("auto-unload armed for the truck only", #armed == 1 and armed[1] == truck)
expect("trip done, tick removed", count("OnTick") == 0)

-- 8a. a car towed by rope ("trailer" -> "trailerfront"): the names it was hitched with are the ones used again
start()
truck = newVehicle(14, "Tatra815", 100, 100); P.vehicle = truck
trailer = newVehicle(51, "CarNormal", 0, 0); hitch(truck, trailer, "trailer", "trailerfront")
W.travelTo(P, "Base", true); ticks(20)
expect("rope tow: re-hitched trailer -> trailerfront", truck.towing == trailer and truck.attachArgs.a == "trailer" and truck.attachArgs.b == "trailerfront")

-- 8b. the physics frame re-centres on the jump (28 Nov): truck and trailer both land ~69 tiles off. The truck is
--     shifted onto its target first, then the trailer onto its spot behind where the truck really is, then hitched.
start()
truck = newVehicle(15, "Tatra815", 100, 100); P.vehicle = truck
trailer = newVehicle(52, "TrailerCover", 0, 0); hitch(truck, trailer)
world.recenter = {49, 49}
W.travelTo(P, "Base", true)
ticks(20)
expect("re-centre: truck shifted first, trailer not hitched yet", #truck.moves == 2 and #trailer.moves == 1 and truck.towing == nil)
ticks(20)
expect("re-centre: then the trailer is shifted behind the truck", #trailer.moves == 2 and near(trailer:getY(), truck:getY() + 5)
  and near(trailer:getX(), truck:getX()) and count("OnTick") == 1)
ticks(20)
expect("re-centre: then hitched, halo names the trailer", truck.towing == trailer and lastHalo():find("and its trailer") and count("OnTick") == 0)

-- 8c. not ready (no physics yet): left parked right behind the truck, never hitched while not ready, halo says so
start()
truck = newVehicle(16, "Tatra815", 100, 100); P.vehicle = truck
trailer = newVehicle(53, "TrailerCover", 0, 0); hitch(truck, trailer); trailer.noPhysics = true
load = cargo(trailer)
W.travelTo(P, "Base", true)
ticks(20 * 5)
expect("not ready: still waiting for it, driver already seated", count("OnTick") == 1 and truck.entered and truck.towing == nil)
ticks(20 * W.CFG.TRAILER_LOOKS)
expect("not ready: left parked, not hitched, no attach attempted", truck.towing == nil and callIndex("attach") == nil and truck.canAsked > 1)
expect("not ready: it is right behind the truck, still in the world", near(trailer:getY(), truck:getY() + 5)
  and near(trailer:getX(), truck:getX()) and world.vehicles[2] == trailer)
expect("not ready: halo says it is parked behind the truck and how to hitch it",
  lastHalo():find("with the Tatra815%. The trailer is parked right behind the Tatra815, not hitched") and lastHalo():find("vehicle menu"))
expect("not ready: contents untouched, trip done", cargoIntact(load) and count("OnTick") == 0)

-- 8d. physics comes up a few looks later: hitched then
start()
truck = newVehicle(17, "Tatra815", 100, 100); P.vehicle = truck
trailer = newVehicle(54, "TrailerCover", 0, 0); hitch(truck, trailer); trailer.noPhysics = true
W.travelTo(P, "Base", true)
ticks(20 * 3)
trailer.noPhysics = nil
ticks(20)
expect("ready a moment later: hitched on the next look", truck.towing == trailer and lastHalo():find("and its trailer") and count("OnTick") == 0)

-- 8e. the trailer has not streamed in: the late watch takes it over. It comes back under a new runtime id (another
--     vehicle took its old one) and is found by its database id, put behind the truck and hitched.
start()
truck = newVehicle(18, "Tatra815", 100, 100); P.vehicle = truck
trailer = newVehicle(55, "TrailerCover", 0, 0); hitch(truck, trailer)
W.travelTo(P, "Base", true)
table.remove(world.vehicles, 2)                -- not loaded
ticks(20 * W.CFG.TRAILER_LOOKS)
expect("trailer not loaded: trip ends, says where it should appear, late watch on",
  lastHalo():find("The trailer has not loaded yet: it should appear behind the Tatra815 near 6032,5243") and count("OnTick") == 0
  and count("EveryOneMinute") == 1 and truck.entered)
local decoy = newVehicle(55, "Wreck", 6040, 5260); decoy.sqlId = 4242   -- another vehicle now has the old runtime id
fire("EveryOneMinute")
expect("late: still not loaded, the decoy with its old runtime id is left alone", #decoy.moves == 0 and count("EveryOneMinute") == 1)
trailer.id = 77; trailer.phys = {x = 6040 - OFFX, y = 5243 - OFFY}; world.vehicles[#world.vehicles + 1] = trailer
fire("EveryOneMinute")
expect("late: found by its database id 8 tiles off, shifted behind the truck", #trailer.moves == 2 and near(trailer:getX(), 6032)
  and near(trailer:getY(), 5243) and #decoy.moves == 0)
fire("EveryOneMinute")
expect("late: hitched, halo, watch stops", truck.towing == trailer and lastHalo():find("hitched to the Tatra815 again")
  and count("EveryOneMinute") == 0)

-- 8h. truck AND trailer stream in late (28 Nov: the truck turned up ~21 tiles off): the late watch shifts the truck,
--     then puts the trailer behind it and hitches it; contents untouched
start()
truck = newVehicle(21, "Tatra815", 100, 100); P.vehicle = truck
trailer = newVehicle(59, "TrailerCover", 0, 0); hitch(truck, trailer)
load = cargo(trailer)
W.travelTo(P, "Base", true)
world.vehicles = {}
ticks(W.CFG.VERIFY_TICKS)
expect("both late: the halo says the truck (and its trailer) should appear, watch on",
  lastHalo():find("has not loaded yet: it should appear near 6032,5238 %(its trailer right behind it%)") and count("EveryOneMinute") == 1)
truck.phys = {x = 6053 - OFFX, y = 5238 - OFFY}; trailer.phys = {x = 6053 - OFFX, y = 5243 - OFFY}
world.vehicles = {truck, trailer}
fire("EveryOneMinute")
expect("both late: truck shifted onto its target first", #truck.moves == 2 and near(truck:getX(), 6032) and #trailer.moves == 1)
fire("EveryOneMinute")
expect("both late: truck reported, trailer shifted behind it", lastHalo():find("has arrived") and #trailer.moves == 2
  and near(trailer:getX(), 6032) and near(trailer:getY(), 5243) and count("EveryOneMinute") == 1)
fire("EveryOneMinute")
expect("both late: trailer hitched, contents untouched, watch stops", truck.towing == trailer and lastHalo():find("hitched to the Tatra815 again")
  and cargoIntact(load) and count("EveryOneMinute") == 0 and #armed == 1 and armed[1] == truck)

-- 8f. the hitch will not let go: nothing moves, no jump
start()
truck = newVehicle(19, "Tatra815", 100, 100); P.vehicle = truck
trailer = newVehicle(56, "TrailerCover", 0, 0); hitch(truck, trailer); truck.stuckHitch = true
expect("stuck hitch: trip refused", W.travelTo(P, "Base", true) == false and #P.tp == 0 and #truck.moves == 0 and #trailer.moves == 0
  and lastHalo():find("would not unhitch") and W.store().back == nil)
expect("stuck hitch: on foot still works", W.travelTo(P, "Base", false) == true)

-- 8g. three hitched in a row is refused
start()
truck = newVehicle(20, "Tatra815", 100, 100); P.vehicle = truck
trailer = newVehicle(57, "CarNormal", 0, 0); hitch(truck, trailer)
local third = newVehicle(58, "TrailerCover", 0, 0); hitch(trailer, third)
expect("chain: not offered", select(2, W.pickVehicle(P, true)) == "chain")
expect("chain: travel with it refused, nothing unhitched", W.travelTo(P, "Base", true) == false and #P.tp == 0
  and callIndex("detach") == nil and lastHalo():find("hitched in a row"))

-- 9. which vehicle comes
start()
local wreck = newVehicle(20, "Wreck", 105, 100)
expect("random nearby vehicle is not picked by default", W.pickVehicle(P, false) == nil)
expect("menu pick finds the nearest within reach", W.pickVehicle(P, true) == wreck)
fire("OnEnterVehicle", P)   -- not seated: nothing remembered
local mine = newVehicle(21, "Tatra815", 110, 100); P.vehicle = mine
fire("OnEnterVehicle", P); P.vehicle = nil
expect("last vehicle you got into becomes yours", W.store().mine == 21)
expect("your vehicle within reach is picked without the menu", W.pickVehicle(P, false) == mine)
mine.x = 400
expect("your vehicle out of reach is not", W.pickVehicle(P, false) == nil)

-- 10. Numpad 1
start()
P.x, P.y = 3600, 10925
fire("OnKeyPressed", 79)
expect("Numpad 1 away from home goes home", #P.tp == 1 and P.tp[1].x == 6032)
ticks(20)
fire("OnKeyPressed", 79)
expect("Numpad 1 at home goes back to the departure spot", #P.tp == 2 and near(P.tp[2].x, 3600) and near(P.tp[2].y, 10925))
ticks(20)
W.store().back = nil
P.x, P.y = 6040, 5240; local before = #P.tp
fire("OnKeyPressed", 79)
expect("Numpad 1 at home with nowhere to go back to does nothing", #P.tp == before and lastHalo():find("home"))
fire("OnKeyPressed", 12)
expect("other keys ignored", #P.tp == before)

-- 11. blocked arrival square (a wall, or water) moves you to the nearest free tile
start()
world.water = {["6032,5238"] = true}
W.travelTo(P, "Base", false)
ticks(20)
local last = P.tp[#P.tp]
expect("blocked arrival: moved to a free neighbour", #P.tp == 2 and (math.floor(last.x) ~= 6032 or math.floor(last.y) ~= 5238))

-- 11b. a square he stood on himself is not second-guessed (28 Nov console: his own Back square read as blocked)
start()
P.x, P.y = 300, 300; W.saveHere(P, "Porch"); P.x, P.y = 100, 100
world.water = {["300,300"] = true}
W.travelTo(P, "Porch", false)
ticks(20)
expect("saved spot: no safe-landing shuffle", #P.tp == 1 and near(P.tp[1].x, 300) and near(P.tp[1].y, 300))
world.water = {["100,100"] = true}
W.back(P, false); ticks(20)
expect("Back: lands on the departure square", #P.tp == 2 and near(P.tp[2].x, 100) and near(P.tp[2].y, 100))
world.water = nil

-- 12. right-click menu
start()
W.saveHere(P, "Mall")
local menu = ISContextMenu:getNew(nil)
fire("OnFillWorldObjectContextMenu", 0, menu, {}, false)
local top = menu.opts[1]
expect("menu has Empire: Travel with a submenu", top and top.name == "Empire: Travel" and top.sub)
local names = {}
for _, o in ipairs(top.sub.opts) do names[#names + 1] = o.name end
local joined = table.concat(names, "|")
expect("menu lists waypoints, save and delete", joined:find("Go to Base") and joined:find("Go to Mall") and joined:find("Save a waypoint here") and joined:find("Delete a waypoint"))
fire("OnFillWorldObjectContextMenu", 0, menu, {}, true)
expect("menu skipped on the test pass", #menu.opts == 1)
W.delete(P, "Mall")
expect("delete removes it", #W.store().list == 1)


-- 13. world map right-click (outside debug)
start()
local mapObj = {mapAPI = {uiToWorldX = function(_, x, y) return 3000 + x end, uiToWorldY = function(_, x, y) return 4000 + y end},
  getAbsoluteX = function() return 0 end, getAbsoluteY = function() return 0 end}
fire("OnGameStart")   -- wrapping is idempotent
mapState.origCalls = 0; mapState.ctx = nil
local handled = ISWorldMap.onRightMouseUp(mapObj, 10, 20)
local mnames = {}
for _, o in ipairs(mapState.ctx and mapState.ctx.opts or {}) do mnames[#mnames + 1] = o.name end
local mj = table.concat(mnames, "|")
expect("map click: vanilla handler still runs once", mapState.origCalls == 1)
expect("map click outside debug shows Travel here + Save", handled == true and mj:find("Travel here") and mj:find("Save a waypoint here") and not mj:find("with the"))
local mtruck = newVehicle(30, "Tatra815", 105, 100); P.vehicle = mtruck
ISWorldMap.onRightMouseUp(mapObj, 10, 20)
mnames = {}
for _, o in ipairs(mapState.ctx.opts) do mnames[#mnames + 1] = o.name end
expect("map click with your truck near offers 'with the Tatra815'", table.concat(mnames, "|"):find("Travel here with the Tatra815"))
P.vehicle = nil
expect("travelXY goes to the map point at ground level", W.travelXY(P, 3010, 4020, false) and P.tp[#P.tp].x == 3010 and P.tp[#P.tp].y == 4020 and P.tp[#P.tp].z == 0)
ticks(20)
expect("saveAt stores a map point with no truck spot", W.saveAt(P, "Far farm", 7000, 8000) and W.store().list[#W.store().list].fromMap == true and W.store().list[#W.store().list].hasV == false)
mapState.ctx = nil; mapState.debug = true
local r = ISWorldMap.onRightMouseUp(mapObj, 10, 20)
expect("debug mode keeps the vanilla menu (no Empire entries)", mapState.ctx == nil and r == false)
mapState.debug = false; mapState.symbols = true
expect("a click the map symbols UI used is left alone", ISWorldMap.onRightMouseUp(mapObj, 10, 20) == true and mapState.ctx == nil)
mapState.symbols = false; mapState.invalid = true
ISWorldMap.onRightMouseUp(mapObj, 10, 20)
expect("a point outside the map shows nothing", mapState.ctx == nil)


-- 30 Nov 2026 (King: "i think the can't enter vehicle bug comes after tping"). Back in the seat the game's way, and the
-- truck is moved clear when its outline lands across a wall, a fence or another vehicle.
local function hasEvent(name) for _, e in ipairs(events) do if e.name == name then return true end end return false end
-- S1. short trip, seated, a wall across the landing spot (row y = 5236, under the truck's back end)
start()
local tat = newVehicle(20, "Tatra815", 100, 100); tat.halfW, tat.halfL = 1, 3; P.vehicle = tat
world.solid = {["6031,5236"] = true, ["6032,5236"] = true, ["6033,5236"] = true}
expect("S1 trip starts", W.travelTo(P, "Base", true))
expect("S1 out of the seat the vanilla way before the move: exit, outside position, Idle anim, OnExitVehicle",
  callIndex("exitseat") and callIndex("pos outside") and callIndex("exitseat") < callIndex("move 20")
  and P.anim == "Idle" and hasEvent("OnExitVehicle") and tat.extEnd == true)
ticks(20)
local lastMv = tat.moves[#tat.moves]
expect("S1 first look: the wall is under it, moved to the nearest clear spot (2 tiles south) before seating",
  #tat.moves == 2 and near(lastMv.x, 6032) and near(lastMv.y, 5240) and tat.entered == nil
  and logged("landing spot blocked by a wall at 6031,5236"))
ticks(20)
expect("S1 then seated the game's way: enter, inside position, idle seat anim, OnEnterVehicle",
  tat.entered and tat.entered.seat == 0 and tat.pos == "inside" and tat.seatAnim == "idle" and hasEvent("OnEnterVehicle"))
expect("S1 the halo says it was parked clear of the wall", lastHalo():find("parked clear of a wall") ~= nil)
expect("S1 at rest line in the console", logged("Tatra815 at rest check: speed 0.00 m/s, engine running"))
expect("S1 done", count("OnTick") == 0)

-- S2. another vehicle parked on the landing spot: the truck goes beside it, the parked one is not touched
start()
tat = newVehicle(21, "Tatra815", 100, 100); tat.halfW, tat.halfL = 1, 3; P.vehicle = tat
local wreck = newVehicle(22, "Wreck", 6032, 5239)
expect("S2 trip starts", W.travelTo(P, "Base", true))
ticks(20)
lastMv = tat.moves[#tat.moves]
expect("S2 moved 2 tiles sideways off the parked car", #tat.moves == 2 and near(lastMv.x, 6030) and near(lastMv.y, 5238)
  and #wreck.moves == 0 and logged("landing spot blocked by the Wreck"))
ticks(20)
expect("S2 seated after", tat.entered and tat.pos == "inside" and lastHalo():find("parked clear of the Wreck") ~= nil)

-- S3. walls everywhere in reach: it stays, you are still seated, the halo points at Unstick
start()
tat = newVehicle(23, "Tatra815", 100, 100); tat.halfW, tat.halfL = 1, 3; P.vehicle = tat
world.allSolid = true
expect("S3 trip starts", W.travelTo(P, "Base", true))
ticks(20)
expect("S3 no clear spot: not moved again, seated, halo says Unstick", #tat.moves == 1 and tat.entered and tat.pos == "inside"
  and lastHalo():find("Unstick") ~= nil and logged("no clear spot within 8 tiles"))

-- S4. a fence on a tile's west edge with the truck on both sides of it blocks; one at its outer edge does not
start()
tat = newVehicle(24, "Tatra815", 100, 100); tat.halfW, tat.halfL = 1, 3; P.vehicle = tat
IsoFlagType.collideW = "collideW"
world.edges = {["6033,5238:collideW"] = true}      -- between x 6032 and 6033: inside the outline (6031..6033)
expect("S4 trip starts", W.travelTo(P, "Base", true))
ticks(20)
lastMv = tat.moves[#tat.moves]
expect("S4 a fence through the middle: moved 1 tile west, so the fence runs along its east side",
  #tat.moves == 2 and logged("landing spot blocked by a wall at 6033,5238") and near(lastMv.x, 6031) and near(lastMv.y, 5238))
start()
tat = newVehicle(25, "Tatra815", 100, 100); tat.halfW, tat.halfL = 1, 3; P.vehicle = tat
world.edges = {["6031,5238:collideW"] = true}      -- the west edge of the outline's westmost tile: touching, not across
expect("S4b trip starts", W.travelTo(P, "Base", true))
ticks(20)
expect("S4b a fence along its side: not moved, seated", #tat.moves == 1 and tat.entered and tat.pos == "inside")
IsoFlagType.collideW = nil

-- S5. long trip (database): the vanilla exit before the stash, the game's seat on arrival
start()
tat = newVehicle(26, "Tatra815", 100, 100); P.vehicle = tat
world.loaded = false
expect("S5 trip starts", W.travelTo(P, "Base", true))
expect("S5 vanilla exit before the database write", callIndex("pos outside") and callIndex("pos outside") < callIndex("dbwrite 26") and P.anim == "Idle")
ticks(W.CFG.STASH_TICKS)
world.loaded = true
streamIn(tat, 77)
ticks(20)
expect("S5 seated the game's way after it loads", tat.entered and tat.pos == "inside" and tat.seatAnim == "idle" and hasEvent("OnEnterVehicle"))

print(n .. " checks, " .. fails .. " failed"); if fails > 0 then error("failures") end
