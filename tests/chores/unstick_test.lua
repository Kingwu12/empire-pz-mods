-- Mock test for 41_VehicleUnstick.lua v3 (30 Nov 2026): nearest body (a long trailer's bed counts), the whole rig with
-- its trailer (unhitch, level and lift both, hitch again once settled), a vehicle sunk below the floor, refusals.
-- The physics height follows the 42.22 jar: getDebugZ = origin.y / 2.44949, and
-- setDebugZ(z): origin.y = (fastfloor(origin.y / 2.44949) + clamp(z, 0, 0.99)) * 3 * 0.8164967.
-- Run: node tests/chores/runner.js EmpireQoL/42/media/lua/client/41_VehicleUnstick.lua tests/chores/unstick_test.lua
local handlers = {}
Events = setmetatable({}, {__index = function(t, name)
  local e = {Add = function(f) handlers[name] = handlers[name] or {}; table.insert(handlers[name], f) end,
             Remove = function(f) for i, h in ipairs(handlers[name] or {}) do if h == f then table.remove(handlers[name], i); return end end end}
  rawset(t, name, e); return e end})
local function fire(name, ...) for _, h in ipairs({table.unpack(handlers[name] or {})}) do h(...) end end
local function count(name) return #(handlers[name] or {}) end
local function ticks(n) for _ = 1, n do fire("OnTick") end end

local lines = {}
local realprint = print
function print(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end; lines[#lines + 1] = table.concat(t, " ") end
local function logged(pat) local n = 0; for _, l in ipairs(lines) do if l:find(pat, 1, true) then n = n + 1 end end; return n end

local halos = {}
HaloTextHelper = {
  addTextWithArrow = function(_, msg) halos[#halos + 1] = msg end,
  getColorGreen = function() return "green" end, getColorRed = function() return "red" end,
}
local function haloed(pat) for _, h in ipairs(halos) do if h:find(pat, 1, true) then return true end end; return false end

local function vec(x, y, z)
  local v = {_x = x or 0, _y = y or 0, _z = z or 0}
  function v:x() return self._x end
  function v:y() return self._y end
  function v:z() return self._z end
  function v:set(a, b, c) self._x, self._y, self._z = a, b, c; return self end
  return v
end
Vector3f = {new = function() return vec() end}
Transform = {new = function() local t = {origin = vec()}; function t:getOrigin() return self.origin end; return t end}

local LEVEL = 3 * 0.8164967
local vehicles = {}
function getCell()
  return {getVehicles = function()
    -- a java.util.Set, as in 42.22: iterator and size, no get(i)
    return {size = function() return #vehicles end,
            iterator = function() local i = 0; return {hasNext = function() return i < #vehicles end,
              next = function() i = i + 1; return vehicles[i] end} end}
  end}
end

local said = {}
local P = {x = 0, y = 0, z = 0}
function P:getX() return self.x end
function P:getY() return self.y end
function P:getZ() return self.z end
function P:getVehicle() return self.veh end
function P:Say(m) said[#said + 1] = m end
function P:isDead() return false end
function getSpecificPlayer() return P end

-- o: name, id, x, y, physY (origin height, metres), yaw (degrees, 0 = facing +y), w, len, shapes = {{ox, oz, ex, ez}}
local function mkVeh(o)
  local v = {o = o, calls = {}, physics = true}
  o.physY = o.physY or 0.6
  o.yaw = o.yaw or 0
  local function call(k) v.calls[k] = (v.calls[k] or 0) + 1 end
  function v:getX() return o.x end
  function v:getY() return o.y end
  function v:getZ() return o.physY / LEVEL end
  function v:getId() return o.id end
  function v:getScriptName() return "Base." .. o.name end
  function v:getDriver() return o.driver end
  function v:getAngleY() return o.yaw end
  function v:setAngles(x, y, z) call("setAngles"); v.angles = {x, y, z} end
  function v:setPhysicsActive(b) call(b and "physOn" or "physOff"); v.physics = b end
  function v:getDebugZ() return o.physY / LEVEL end
  function v:setDebugZ(z)
    call("setDebugZ")
    z = math.max(0, math.min(0.99, z))
    o.physY = (math.floor(o.physY / LEVEL) + z) * 3 * 0.8164967
  end
  function v:getWorldTransform(t) t.origin:set(o.x + 60000, o.physY, o.y + 60000); return t end
  function v:setWorldTransform(t) call("setWorldTransform"); o.physY = t.origin:y() end
  function v:getLocalPos(px, py, _, out)
    local r = math.rad(o.yaw)
    local dx, dy = px - o.x, py - o.y
    -- facing +y at yaw 0: local z along the heading, local x across it
    return out:set(dx * math.cos(r) - dy * math.sin(r), 0, dx * math.sin(r) + dy * math.cos(r))
  end
  function v:getScript()
    return {
      getExtents = function() return vec(o.w or 2, 1.5, o.len or 4.5) end,
      getCenterOfMassOffset = function() return vec(0, 1.3, 0) end,
      getPhysicsShapeCount = function() return #(o.shapes or {}) end,
      getPhysicsShape = function(_, i)
        local s = o.shapes[i + 1]
        return {getOffset = function() return vec(s[1], 1.9, s[2]) end, getExtents = function() return vec(s[3], 1.4, s[4]) end}
      end,
    }
  end
  function v:getVehicleTowing() return o.towing end
  function v:getVehicleTowedBy() return o.towedBy end
  function v:getTowAttachmentSelf() return "trailer" end
  function v:getTowAttachmentOther() return "trailerfront" end
  function v:breakConstraint(_, _, _)
    call("breakConstraint")
    if o.towing then o.towing.o.towedBy = nil; o.towing = nil end
    if o.towedBy then o.towedBy.o.towing = nil; o.towedBy = nil end
  end
  function v:canAttachTrailer(tr, a, b) call("canAttach"); v.canArgs = {a, b}; return o.canAttach ~= false and o.towing == nil end
  function v:addPointConstraint(_, tr, a, b) call("addPoint"); v.addArgs = {a, b}; o.towing = tr; tr.o.towedBy = v end
  return v
end

local function hitch(truck, trailer) truck.o.towing = trailer; trailer.o.towedBy = truck end

-- v2 used vanilla's pick: IsoGameCharacter.getNearVehicle = the first vehicle whose CENTRE is within 4 tiles, same floor
ISVehicleMenu = {getVehicleToInteractWith = function(p)
  if p.veh then return p.veh end
  for _, c in ipairs(vehicles) do
    local dx, dy = c:getX() - p.x, c:getY() - p.y
    if math.floor(c:getZ()) == math.floor(p.z) and dx * dx + dy * dy < 16 then return c end
  end
  return nil
end}

assert(load(SRC, "unstick"))()
local M = EmpireUnstick
local n, fails = 0, 0
local function expect(name, c) n = n + 1; if c then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name) end end
local function reset() lines, halos, said = {}, {}, {}; P.veh = nil; P.x, P.y, P.z = 0, 0, 0 end

-- the rig from King's console: the Oshkosh tractor and the M127 stake trailer behind it. The trailer's chassis is 4.2
-- long, its bed box 8.1 long and reaching about 6.2 ahead of its centre.
local function oshkosh() return mkVeh({name = "82oshkoshM911B", id = 247, x = 100, y = 100, w = 2.1, len = 7.9, physY = 0.6}) end
local function m127(physY)
  return mkVeh({name = "TrailerM127stake", id = 248, x = 100, y = 91, w = 2.7, len = 4.2, physY = physY or 1.5,
                shapes = {{0, 2.14, 2.46, 8.14}}})
end

-- 1. a lone long trailer: you stand at its bed, 5.8 tiles from its centre
reset()
local tr = m127(); vehicles = {tr}
P.x, P.y = 101.8, 96.5
expect("body distance to the bed is under a tile", M.bodyDist(tr, P.x, P.y) < 1)
expect("the trailer is picked though its centre is 5.8 tiles away", M.pick(P, nil) == tr)
expect("Empire menu frees it", EmpireQoL_Unstick(P) == true and (tr.calls.setDebugZ or 0) == 1)
expect("lone trailer: no unhitch and no re-hitch timer", (tr.calls.breakConstraint or 0) == 0 and count("OnTick") == 0)
expect("halo says uprighted", haloed("Vehicle uprighted + re-settled"))

-- 2. the hitched rig, picked from the trailer side: both are freed, the trailer is hitched again once settled
reset()
local truck, trl = oshkosh(), m127(0.2)
hitch(truck, trl); vehicles = {truck, trl}
P.x, P.y = 101.8, 90
expect("from the trailer's back the trailer is the nearest body", M.pick(P, nil) == trl)
expect("rig of the trailer = truck then trailer", (function() local r = M.rig(trl); return #r == 2 and r[1] == truck and r[2] == trl end)())
expect("Empire menu runs", EmpireQoL_Unstick(P) == true)
expect("unhitched once", (truck.calls.breakConstraint or 0) == 1 and truck.o.towing == nil)
expect("both levelled", (truck.calls.setAngles or 0) == 1 and (trl.calls.setAngles or 0) == 1)
expect("both lifted, physics back on", (truck.calls.setDebugZ or 0) == 1 and (trl.calls.setDebugZ or 0) == 1 and truck.physics and trl.physics)
expect("trailer lifted from 0.2 m to about 1.1 m", trl.o.physY > 1.0 and trl.o.physY < 1.2)
expect("halo names truck and trailer", haloed("Truck and trailer lifted + re-settled"))
expect("re-hitch waits for the settle", count("OnTick") == 1)
ticks(M.REHITCH_WAIT - 1)
expect("not hitched before the wait", (truck.calls.addPoint or 0) == 0)
ticks(1)
expect("hitched again with the truck's own attachment names", (truck.calls.addPoint or 0) == 1 and truck.o.towing == trl
  and truck.addArgs[1] == "trailer" and truck.addArgs[2] == "trailerfront")
expect("halo: trailer hitched again", haloed("Trailer hitched again"))
expect("timer gone after the hitch", count("OnTick") == 0 and M.pending == nil)
expect("console has the heights", logged("[EmpireUnstick] TrailerM127stake: height 0.08 ->") == 1)

-- 3. picked from the truck's cab side: the same rig is freed
reset()
truck, trl = oshkosh(), m127(); hitch(truck, trl); vehicles = {truck, trl}
P.x, P.y = 98, 103
expect("truck picked from its cab", M.pick(P, nil) == truck)
EmpireQoL_Unstick(P)
expect("trailer freed too when you pick the truck", (trl.calls.setDebugZ or 0) == 1 and (truck.calls.breakConstraint or 0) == 1)
ticks(M.REHITCH_WAIT)
expect("and hitched again", truck.o.towing == trl)

-- 4. sunk below the ground plane: raised onto your floor first, then lifted (v2's setDebugZ sent it a floor down)
reset()
tr = m127(-0.9); vehicles = {tr}
P.x, P.y = 101.8, 91
EmpireQoL_Unstick(P)
expect("raised with a world transform", (tr.calls.setWorldTransform or 0) == 1)
expect("ends on your floor about 1.1 m up", tr.o.physY > 1.0 and tr.o.physY < 1.2)
expect("console says it was below the floor", logged("was below the floor: raised onto it first") == 1)

-- 5. a tall trailer is never lowered: lift = where it sits + 0.1 of a floor
reset()
tr = m127(1.6); vehicles = {tr}
P.x, P.y = 101.8, 91
local before = tr.o.physY
EmpireQoL_Unstick(P)
expect("tall trailer lifted, not lowered", tr.o.physY > before)

-- 6. refusals: you are in a vehicle, someone drives the rig, nothing near
reset()
truck, trl = oshkosh(), m127(); hitch(truck, trl); vehicles = {truck, trl}
P.veh = truck; P.x, P.y = 100, 100
expect("in a vehicle: refused", EmpireQoL_Unstick(P) == false and haloed("Get out of the vehicle first") and (truck.calls.setDebugZ or 0) == 0)
reset()
truck.o.driver = {}
P.x, P.y = 101.8, 90
expect("someone drives the truck: refused, trailer untouched", M.unstickRig(P, trl) == false and (trl.calls.setDebugZ or 0) == 0
  and truck.o.towing == trl)
truck.o.driver = nil
reset()
P.x, P.y = 130, 130
expect("nothing near: asks you to stand next to it", EmpireQoL_Unstick(P) == false and said[1] == "Stand next to the stuck vehicle first.")

-- 7. the re-hitch cannot attach: after the looks it says so and the timer stops
reset()
truck, trl = oshkosh(), m127(); hitch(truck, trl); vehicles = {truck, trl}
truck.o.canAttach = false
P.x, P.y = 101.8, 90
EmpireQoL_Unstick(P)
ticks(M.REHITCH_WAIT + M.REHITCH_EVERY * (M.REHITCH_LOOKS - 1))
expect("no hitch forced", (truck.calls.addPoint or 0) == 0 and (truck.calls.canAttach or 0) == M.REHITCH_LOOKS)
expect("halo points to the vehicle menu", haloed("hitch it again from the vehicle menu (V)"))
expect("timer gone", count("OnTick") == 0)
expect("console says not hitched", logged("freed but NOT hitched again") == 1)

-- 8. a second unstick while a re-hitch is pending keeps one timer
reset()
truck, trl = oshkosh(), m127(); hitch(truck, trl); vehicles = {truck, trl}
P.x, P.y = 101.8, 90
EmpireQoL_Unstick(P)
ticks(5)
hitch(truck, trl)
EmpireQoL_Unstick(P)
expect("one re-hitch timer", count("OnTick") == 1)
ticks(M.REHITCH_WAIT)
expect("hitched after the second run", truck.o.towing == trl and count("OnTick") == 0)

-- 9. a plain car: v2's lift (0.45 of a floor), no hitch work
reset()
local car = mkVeh({name = "CarNormal", id = 9, x = 50, y = 50, physY = 0.5}); vehicles = {car}
P.x, P.y = 51.5, 50
EmpireQoL_Unstick(P)
expect("car lifted to 0.45 of a floor", math.abs(car.o.physY - 0.45 * LEVEL) < 0.01 and (car.calls.breakConstraint or 0) == 0)
expect("car levelled keeping its heading", car.angles and car.angles[1] == 0 and car.angles[2] == 0 and car.angles[3] == 0)

-- 10. right-click: the vehicle on the clicked tile; no row when you are far from its body
reset()
truck, trl = oshkosh(), m127(); hitch(truck, trl); vehicles = {truck, trl}
P.x, P.y = 101.8, 95
local opts = {}
local ctx = {addOption = function(_, name, a, fn, b) opts[#opts + 1] = {name = name, a = a, fn = fn, b = b} end}
local sq = {getVehicleContainer = function() return trl end}
fire("OnFillWorldObjectContextMenu", 0, ctx, {{getSquare = function() return sq end}}, false)
expect("right-click row added", #opts == 1 and opts[1].name == "Empire: Unstick vehicle (lift + upright)" and opts[1].b == trl)
opts[1].fn(opts[1].a, opts[1].b)
expect("the row frees the rig", (truck.calls.setDebugZ or 0) == 1 and (trl.calls.setDebugZ or 0) == 1)
opts = {}
P.x, P.y = 130, 130
fire("OnFillWorldObjectContextMenu", 0, ctx, {{getSquare = function() return sq end}}, false)
expect("no row when far away", #opts == 0)

realprint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then os.exit(1) end
