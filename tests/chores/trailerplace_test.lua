-- Mock test for 33_TrailerPlace.lua (1 Dec 2026): the outline at four headings, what makes a tile red (wall, furniture,
-- tree, a fence through the outline, another vehicle, no floor, you), the trailer's own tiles free, the half-tile margin,
-- the 20-tile range, the refusals (hitched, zombies, multiplayer, seated), the vanilla build-ghost flow (frames, R,
-- left-click, Esc, right-click), the teleport to the snapped centre at the checked heading, the settle, the clean exit,
-- no per-tick work outside the mode, and mutations of the source that the checks must catch.
-- The vehicle mock follows 41's frame: x across, z along; heading 0 = facing +y. `flip` runs the yaw the other way.
-- Run: node tests/chores/runner.js EmpireQoL/42/media/lua/client/33_TrailerPlace.lua tests/chores/trailerplace_test.lua \
--        EmpireQoL/42/media/lua/client/18_Waypoints.lua EmpireQoL/42/media/lua/client/41_VehicleUnstick.lua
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
local function lastLine(pat) for i = #lines, 1, -1 do if lines[i]:find(pat, 1, true) then return lines[i] end end; return "" end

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
ModData = {getOrCreate = function() return {} end}
IsoFlagType = {collideW = "collideW", collideN = "collideN", water = "water"}
Keyboard = {KEY_R = 19, KEY_NUMPAD1 = 79}
KeybindId = {ROTATE_BUILDING = "ROTATE_BUILDING"}

local clock = 1000000
function getTimestampMs() return clock end
local mp = false
function isClient() return mp end

-- ---------- the world: squares, vehicles, the build ghost ----------
local squares = {}
local function mkSq(x, y, z, o)
  local s = {o = o or {}, x = x, y = y, z = z}
  function s:getFloor() if self.o.floor == false then return nil end return {floor = true} end
  function s:isSolid() return self.o.solid == true end
  function s:isSolidTrans() return self.o.solidTrans == true end
  function s:HasTree() return self.o.tree == true end
  function s:hasWater() return self.o.water == true end
  function s:has(flag) return self.o[flag] == true end
  function s:getVehicleContainer() return self.o.veh end
  squares[x .. "," .. y .. "," .. z] = s
  return s
end
-- free floor everywhere from 60 to 150 on the ground floor; floor 1 exists too (empty air with a floor)
local function sq(x, y, z)
  local k = x .. "," .. y .. "," .. z
  if squares[k] == nil and (z == 0 or z == 1) and x >= 60 and x <= 150 and y >= 60 and y <= 150 then mkSq(x, y, z) end
  return squares[k]
end

local LEVEL = 3 * 0.8164967
local function rad(d) return d * math.pi / 180 end
-- o: name, id, x, y, yaw (degrees), w (across), len (along), comZ, physY, flip
local function mkVeh(o)
  local v = {o = o, calls = {}, angles = {}, moves = {}}
  o.physY = o.physY or 0.6; o.yaw = o.yaw or 0; o.w = o.w or 2.4; o.len = o.len or 4; o.comZ = o.comZ or 0.5
  local function call(k) v.calls[k] = (v.calls[k] or 0) + 1; v.calls[#v.calls + 1] = k end
  local function head()
    local s, c = math.sin(rad(o.yaw)), math.cos(rad(o.yaw))
    if o.flip then s = -s end
    return s, c
  end
  local function toW(lx, lz) local hx, hy = head(); return o.x + lz * hx + lx * hy, o.y + lz * hy - lx * hx end
  function v:getX() return o.x end
  function v:getY() return o.y end
  function v:getZ() return o.physY / LEVEL end
  function v:getId() return o.id end
  function v:getScriptName() return "Base." .. o.name end
  function v:getScript()
    return {getExtents = function() return vec(o.w, 1.5, o.len) end,
            getCenterOfMassOffset = function() return vec(0, 1, o.comZ) end,
            getPhysicsShapeCount = function() return 0 end}
  end
  function v:getWorldPos(l, out) local wx, wy = toW(l:x(), l:z()); return out:set(wx, wy, 0) end
  function v:getLocalPos(px, py, _, out)
    local hx, hy = head()
    local dx, dy = px - o.x, py - o.y
    return out:set(dx * hy - dy * hx, 0, dx * hx + dy * hy)
  end
  function v:getTowedByWorldPos(name, out)
    if name ~= "trailerfront" then return nil end
    local wx, wy = toW(0, o.len / 2 + o.comZ + 0.3)
    return out:set(wx, wy, 0)
  end
  function v:setAngles(x, y, z) call("setAngles"); v.angles[#v.angles + 1] = {x, y, z}; o.yaw = y end
  function v:getAngleY() return o.yaw end
  function v:setPhysicsActive(b) call(b and "physOn" or "physOff") end
  function v:getDebugZ() return o.physY / LEVEL end
  function v:setDebugZ(z)
    call("setDebugZ")
    z = math.max(0, math.min(0.99, z))
    o.physY = (math.floor(o.physY / LEVEL) + z) * LEVEL
  end
  function v:getWorldTransform(t) t.origin:set(o.x + 60000, o.physY, o.y + 60000); return t end
  function v:setWorldTransform(t)
    call("setWorldTransform")
    local g = t.origin
    v.moves[#v.moves + 1] = {x = g:x() - 60000, y = g:z() - 60000, h = g:y()}
    o.x, o.y, o.physY = g:x() - 60000, g:z() - 60000, g:y()
  end
  function v:setX(x) v.fx = x end
  function v:setY(y) v.fy = y end
  function v:setZ(z) v.fz = z end
  function v:isIntersectingSquare(x, y, z)
    if z ~= math.floor(o.physY / LEVEL) then return false end
    local hw = o.w / 2
    local x0, x1, y0, y1 = 1e9, -1e9, 1e9, -1e9
    for _, c in ipairs({{-hw, o.comZ - o.len / 2}, {hw, o.comZ - o.len / 2}, {-hw, o.comZ + o.len / 2}, {hw, o.comZ + o.len / 2}}) do
      local wx, wy = toW(c[1], c[2])
      x0, x1, y0, y1 = math.min(x0, wx), math.max(x1, wx), math.min(y0, wy), math.max(y1, wy)
    end
    return x + 1 > x0 + 1e-6 and x < x1 - 1e-6 and y + 1 > y0 + 1e-6 and y < y1 - 1e-6
  end
  function v:getVehicleTowing() return o.towing end
  function v:getVehicleTowedBy() return o.towedBy end
  return v
end

local vehicles = {}
local drags = {}
local CELL = {
  getVehicles = function()
    return {size = function() return #vehicles end,
            iterator = function() local i = 0; return {hasNext = function() return i < #vehicles end,
              next = function() i = i + 1; return vehicles[i] end} end}
  end,
  getGridSquare = function(_, x, y, z) return sq(x, y, z) end,
  -- the engine's IsoCell.setDrag: the old drag's deactivate is looked up raw on the table, then the new one is kept
  setDrag = function(_, obj, pn)
    pn = pn or 0
    local old = drags[pn]
    drags[pn] = obj
    if old and old ~= obj then local f = rawget(old, "deactivate"); if f then f(old) end end
  end,
  getDrag = function(_, pn) return drags[pn or 0] end,
}
function getCell() return CELL end

local ghost = {}
local SPRITE = {RenderGhostTileColor = function(_, x, y, z, r, g, b, a) ghost[#ghost + 1] = {x = x, y = y, z = z, r = r, g = g, b = b, a = a} end}
ISBuildingObject = {Type = "ISBuildingObject"}
ISBuildingObject.__index = ISBuildingObject
function ISBuildingObject:derive(t) local o = {}; setmetatable(o, self); self.__index = self; o.Type = t; return o end
function ISBuildingObject:init() self.inited = true end
function ISBuildingObject:getFloorCursorSprite() return SPRITE end

local function colour(r, g, b) return {getR = function() return r end, getG = function() return g end, getB = function() return b end} end
local CORE = {
  getGoodHighlitedColor = function() return colour(0, 1, 0) end,
  getBadHighlitedColor = function() return colour(1, 0, 0) end,
  isKey = function(_, id, key) return id == KeybindId.ROTATE_BUILDING and key == Keyboard.KEY_R end,
}
function getCore() return CORE end

local ui = {}
ISToolTip = {}
function ISToolTip:new()
  local t = {visible = false}
  function t:initialise() end
  function t:setVisible(b) self.visible = b end
  function t:addToUIManager() ui[self] = true end
  function t:removeFromUIManager() ui[self] = nil end
  function t:setName(n) self.name = n end
  return t
end
local function uiCount() local n = 0; for _ in pairs(ui) do n = n + 1 end; return n end
local function theTip() for t in pairs(ui) do return t end end
ISWorldObjectContextMenu = {addToolTip = function() return {pooled = true} end}

local P = {x = 100.5, y = 96.5, z = 0, chased = 0, close = 0}
function P:getX() return self.x end
function P:getY() return self.y end
function P:getZ() return self.z end
function P:isDead() return false end
function P:getVehicle() return self.veh end
function P:getPlayerNum() return 0 end
function P:getStats() local s = self; return {getNumChasingZombies = function() return s.chased end, getNumVeryCloseZombies = function() return s.close end} end
function getSpecificPlayer() return P end

-- ---------- load: 18, then 33, then 41 (the game's file order) ----------
assert(load(SRC2, "waypoints"))()
local before = {}
for k, v in pairs(handlers) do before[k] = #v end
assert(load(SRC, "trailerplace"))()
local added = {}
for k, v in pairs(handlers) do if #v ~= (before[k] or 0) then added[#added + 1] = k .. "+" .. (#v - (before[k] or 0)) end end
local fill33 = handlers.OnFillWorldObjectContextMenu[#handlers.OnFillWorldObjectContextMenu]   -- 33's own right-click handler
assert(load(SRC3, "unstick"))()
local T = EmpireTrailerPlace

local n, fails = 0, 0
local function expect(name, c, info)
  n = n + 1
  if c then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name .. (info and ("  [" .. tostring(info) .. "]") or "")) end
end

-- settle spy: records what 33 hands 41
local settles = {}
local realSettle = EmpireUnstick.settle
EmpireUnstick.settle = function(v, floor, yaw) settles[#settles + 1] = {v = v, floor = floor, yaw = yaw}; return realSettle(v, floor, yaw) end

local trailer, van
local function reset(o)
  o = o or {}
  squares, ghost, halos, lines, settles = {}, {}, {}, {}, {}
  mp = false
  P.x, P.y, P.z, P.chased, P.close, P.veh = 100.5, 96.5, 0, 0, 0, nil
  trailer = mkVeh({name = "TrailerCover", id = 50, x = 100.5, y = 100.5, yaw = o.yaw or 0, flip = o.flip})
  vehicles = {trailer}
  for pn in pairs(drags) do drags[pn] = nil end
  clock = clock + 10000
end
local function engineFrame(x, y, z) local d = drags[0]; if d then d:isValid(sq(x, y, z)); d:render(x, y, z, sq(x, y, z)) end end
local function engineClick(x, y, z) local d = drags[0]; if d and d:isValid(sq(x, y, z)) then d:create(x, y, z, d.north, nil) end end
local function engineKey(key) local d = drags[0]; if d then d:rotateKey(key) end end
local function rect(x0, x1, y0, y1) local s, c = {}, 0; for x = x0, x1 do for y = y0, y1 do s[x .. "," .. y] = true; c = c + 1 end end; return s, c end
local function sameTiles(list, set, c)
  if #list ~= c then return false end
  for _, t in ipairs(list) do if not set[t.x .. "," .. t.y] then return false end end
  return true
end
local function tileWhy(st, x, y) for _, t in ipairs(st.tiles) do if t.x == x and t.y == y then return t.why end end; return "missing" end
local function ctxMenu()
  local m = {opts = {}}
  function m:addOption(name, target, fn, arg) local o = {name = name, target = target, fn = fn, arg = arg}; self.opts[#self.opts + 1] = o; return o end
  function m:hideAndChildren() self.hidden = true end
  return m
end
local function rightClick(objs) local m = ctxMenu(); fill33(0, m, objs or {}, false); return m end
local function optNamed(m, name) for _, o in ipairs(m.opts) do if o.name == name then return o end end end
local function onSquare(x, y) local s = sq(x, y, 0); s.o.veh = trailer; return {{getSquare = function() return s end}} end

-- start the mode on the trailer and hand back the cursor (nil if it did not start)
local function startMode(M)
  M = M or T
  local ok = M.start(P, trailer)
  return ok and M.active or nil, ok
end
local function stopMode(M) M = M or T; if M.active then M.cancel(M.active, nil) end end

-- ---------- reusable checks (also run against the mutated sources below) ----------
local function checkMargin(M)
  reset()
  local cur = startMode(M); if not cur then return false end
  mkSq(102, 110, 0, {solid = true})   -- half a tile past the body's side (the bare body ends at 101.7)
  local st = M.evaluate(cur, 100, 110, 0, 0)
  stopMode(M)
  return st.ok == false and st.why == "a wall" and tileWhy(st, 102, 110) == "a wall"
end
local function checkOwn(M)
  reset()
  local cur = startMode(M); if not cur then return false end
  local st = M.evaluate(cur, 100, 101, 0, 1)   -- turned across its own spot: half the outline is the trailer itself
  stopMode(M)
  return st.ok == true
end
local function checkRange(M)
  reset()
  local cur = startMode(M); if not cur then return false end
  local at20 = M.evaluate(cur, 120, 100, 0, 0)   -- centre 120.5,100.5: exactly 20 tiles
  local at21 = M.evaluate(cur, 121, 100, 0, 0)
  stopMode(M)
  return at20.ok == true and at21.ok == false and at21.why == "too far"
end
local function checkCache(M)
  reset()
  local cur = startMode(M); if not cur then return false end
  local e0 = M.stats.evals
  for _ = 1, 10 do engineFrame(100, 110, 0) end
  local same = M.stats.evals - e0
  engineFrame(101, 110, 0)
  local moved = M.stats.evals - e0
  engineKey(Keyboard.KEY_R); engineFrame(101, 110, 0); engineFrame(101, 110, 0)
  local turned = M.stats.evals - e0
  stopMode(M)
  return same == 1 and moved == 2 and turned == 3
end
local function checkTurn(M)
  reset({flip = true})   -- the engine's yaw runs the other way
  local cur = startMode(M); if not cur then return false end
  engineKey(Keyboard.KEY_R)   -- rot 1: front to +x
  clock = clock + 1000
  engineClick(100, 110, 0)
  local f = M.heading(trailer)
  ticks(70)
  return f ~= nil and f[1] > 0.99 and math.abs(trailer.o.yaw - 270) < 1e-9
end
local function checkHitched(M)
  reset()
  local truck = mkVeh({name = "Tatra815", id = 7, x = 100.5, y = 106.5}); vehicles[#vehicles + 1] = truck
  trailer.o.towedBy = truck; truck.o.towing = trailer
  local why = M.whyNot(P, trailer)
  local started = M.start(P, trailer)
  return why == "Unhitch it first" and started == false and drags[0] == nil
end

-- 1. loading: only a right-click handler, nothing per tick
expect("load: 33 adds only the right-click handler", #added == 1 and added[1] == "OnFillWorldObjectContextMenu+1", table.concat(added, " "))
reset()
ticks(200)
expect("load: no per-tick work outside the mode (no OnTick, nothing evaluated or drawn)",
  count("OnTick") == 0 and T.stats.evals == 0 and T.stats.frames == 0 and #ghost == 0 and T.active == nil)

-- 2. the outline: 41's body box (extents x across, z along, around the centre of mass) plus half a tile, both sides equal
local box = T.boxOf(trailer)
expect("box: extents x across, z along, +0.5 margin, the same width both sides",
  math.abs(box.x0 + 1.7) < 1e-9 and math.abs(box.x1 - 1.7) < 1e-9 and math.abs(box.z0 + 2) < 1e-9 and math.abs(box.z1 - 3) < 1e-9,
  string.format("%.2f %.2f %.2f %.2f", box.x0, box.x1, box.z0, box.z1))
do
  local want = {
    [0] = {rect(98, 102, 108, 113)},   -- front to +y: 5 across, 6 along, the long end ahead
    [1] = {rect(98, 103, 108, 112)},   -- front to +x
    [2] = {rect(98, 102, 107, 112)},   -- front to -y: the long end behind
    [3] = {rect(97, 102, 108, 112)},   -- front to -x
  }
  for rot = 0, 3 do
    local list = T.tilesFor(box, 100.5, 110.5, rot)
    expect("footprint at " .. (rot * 90) .. " degrees covers exactly its tiles", sameTiles(list, want[rot][1], want[rot][2]), #list)
  end
  local a = T.tilesFor(box, 100.5, 110.5, 0)
  expect("footprint: 0 and 180 degrees differ (the centre of mass sits off the middle)", not sameTiles(a, (rect(98, 102, 107, 112))))
  -- the outline in the trailer's own frame turns with it: its front edge is ahead at every heading
  local fx, fy = T.toWorld(1, 0, 3)
  expect("toWorld: the front at 90 degrees is +x", fx == 3 and fy == 0)
  expect("footprint: a box edge on a tile edge does not take the next tile",
    #T.tilesFor({x0 = -1, x1 = 1, z0 = -1, z1 = 1}, 100, 100, 0) == 4)
end

-- 3. what makes a tile red
reset()
do
  local cur = startMode()
  expect("start: the mode is on, with a cursor in the engine's drag slot", cur ~= nil and drags[0] == cur and T.active == cur)
  local function at(sx, sy, rot) cur.key = nil; return T.evaluate(cur, sx, sy, 0, rot or 0) end
  local st = at(100, 110)
  expect("free: open floor is green", st.ok == true and #st.tiles == 30 and tileWhy(st, 100, 110) == nil)
  mkSq(100, 111, 0, {solid = true})
  st = at(100, 110)
  expect("wall: a solid tile is red", st.ok == false and tileWhy(st, 100, 111) == "a wall" and tileWhy(st, 100, 110) == nil
    and T.reasonText(st.why) == "Wall or furniture in the way")
  squares = {}
  mkSq(99, 112, 0, {solidTrans = true})
  st = at(100, 110)
  expect("solid: furniture (solid but see-through) is red", st.ok == false and tileWhy(st, 99, 112) == "a wall")
  squares = {}
  mkSq(101, 109, 0, {tree = true})
  st = at(100, 110)
  expect("solid: a tree is red", st.ok == false and tileWhy(st, 101, 109) == "a tree" and T.reasonText(st.why) == "Tree in the way")
  squares = {}
  mkSq(101, 111, 0, {collideW = true})
  st = at(100, 110)
  expect("wall: a wall or fence between two outline tiles is red", st.ok == false and tileWhy(st, 101, 111) == "a wall")
  squares = {}
  mkSq(98, 111, 0, {collideW = true})
  st = at(100, 110)
  expect("wall: a fence on the outline's outer edge is fine", st.ok == true)
  squares = {}
  mkSq(99, 109, 0, {floor = false})
  st = at(100, 110)
  expect("no floor: a tile without floor is red", st.ok == false and tileWhy(st, 99, 109) == "no floor" and T.reasonText(st.why) == "No floor")
  squares = {}
  van = mkVeh({name = "Van", id = 9, x = 100.5, y = 114.5}); vehicles[#vehicles + 1] = van   -- its rear reaches y 113
  st = at(100, 110)
  expect("other vehicle: a parked van's tiles are red", st.ok == false and tileWhy(st, 100, 113) == "the Van"
    and T.reasonText(st.why) == "Another vehicle (the Van)" and tileWhy(st, 100, 112) == nil)
  vehicles = {trailer}
  P.x, P.y = 100.5, 110.5
  st = at(100, 110)
  expect("you: the tile you stand on is red", st.ok == false and tileWhy(st, 100, 110) == "you")
  P.x, P.y = 100.5, 96.5
  st = T.evaluate(cur, 100, 110, 1, 0)
  expect("floor: an outline on another floor is refused", st.ok == false and st.why == "other floor" and T.reasonText(st.why) == "Not on your floor")
  stopMode()
end
expect("own tiles: the trailer's own tiles count as free", checkOwn(T))
expect("margin: a wall half a tile past the body is red", checkMargin(T))
expect("range: 20 tiles is fine, 21 is too far", checkRange(T))
reset()
do
  local cur = startMode()
  local st = T.evaluate(cur, 100, 101, 0, 1)
  local mine = 0
  for _, t in ipairs(st.tiles) do if trailer:isIntersectingSquare(t.x, t.y, 0) then mine = mine + 1 end end
  expect("own tiles: that outline really covers the trailer's own tiles", mine >= 10, mine)
  expect("range: the reason reads plainly", T.reasonText("too far") == "Too far (20 tiles max)")
  stopMode()
end

-- 4. refusals: greyed with the reason, and the mode does not start
local function refusedWith(setup, reason)
  reset(); setup()
  local m = rightClick(onSquare(100, 100))
  local o = optNamed(m, "Empire: Place trailer")
  local greyed = o ~= nil and o.notAvailable == true and o.toolTip and o.toolTip.description == reason
  local started = T.start(P, trailer)
  return greyed and started == false and drags[0] == nil and T.active == nil and haloed(reason) and count("OnTick") == 0,
    o and o.toolTip and o.toolTip.description
end
expect("refused: a hitched trailer (greyed: Unhitch it first)", checkHitched(T))
expect("refused: hitched, from the right-click row", refusedWith(function()
  local truck = mkVeh({name = "Tatra815", id = 7, x = 100.5, y = 106.5}); vehicles[#vehicles + 1] = truck
  trailer.o.towedBy = truck; truck.o.towing = trailer end, "Unhitch it first"))
expect("refused: a zombie chasing you", refusedWith(function() P.chased = 1 end, "Zombies are close: lose them first"))
expect("refused: a zombie very close", refusedWith(function() P.close = 2 end, "Zombies are close: lose them first"))
expect("refused: multiplayer", refusedWith(function() mp = true end, "Single player only"))
expect("refused: sitting in a vehicle", refusedWith(function() P.veh = trailer end, "Get out of the vehicle first"))
reset()
expect("right-click: no row when no trailer is near", (function() P.x, P.y = 130.5, 130.5; return #rightClick({}).opts == 0 end)())
reset()
expect("right-click: a van is not a trailer", (function()
  vehicles = {mkVeh({name = "Van", id = 9, x = 100.5, y = 100.5})}; return #rightClick({}).opts == 0 end)())

-- 5. the whole flow: right-click, frames, a refused click, R, a good click, the settle check
reset()
do
  local m = rightClick(onSquare(100, 100))
  local o = optNamed(m, "Empire: Place trailer")
  expect("right-click: the row is there and lit for an unhitched trailer", o ~= nil and not o.notAvailable)
  o.fn(o.target, o.arg)
  local cur = T.active
  expect("start: the row opens the mode and says how", cur ~= nil and drags[0] == cur and haloed("Placing the TrailerCover"))
  expect("start: deactivate sits on the cursor itself (the engine may look it up raw)", rawget(cur, "deactivate") ~= nil)
  expect("start: placing keeps the trailer's heading (rot 0)", cur.rot == 0)
  expect("start: no per-tick handler while placing (the engine draws the ghost)", count("OnTick") == 0)

  engineFrame(100, 110, 0)
  local drawn = #ghost
  local greens, white = 0, 0
  for _, g in ipairs(ghost) do
    if g.r == 0 and g.g == 1 and g.b == 0 then greens = greens + 1 end
    if g.r == 1 and g.g == 1 and g.b == 1 then white = white + 1 end
  end
  expect("ghost: every outline tile drawn green, the hitch tile white", drawn == 30 and greens == 29 and white == 1, drawn .. "/" .. greens .. "/" .. white)
  expect("ghost: the white tile is at the front (the hitch end)", (function()
    for _, g in ipairs(ghost) do if g.r == 1 and g.g == 1 and g.b == 1 then return g.x == 100 and g.y == 113 end end end)())
  expect("tip: one tip by the mouse, says free", uiCount() == 1 and theTip().description:find("Free", 1, true) ~= nil)

  mkSq(100, 112, 0, {solid = true})
  ghost = {}
  engineFrame(100, 111, 0)
  local reds = 0
  for _, g in ipairs(ghost) do if g.r == 1 and g.g == 0 and g.b == 0 then reds = reds + 1 end end
  expect("ghost: a blocked tile is drawn red", reds == 1 and #ghost == 30, reds)
  expect("tip: says why it is red", theTip().description:find("Wall or furniture in the way", 1, true) ~= nil)

  engineClick(100, 111, 0)
  expect("click: the click that opened the mode is ignored", trailer.calls.setWorldTransform == nil and drags[0] == cur)
  clock = clock + 1000
  engineClick(100, 111, 0)
  expect("click: on red it refuses with the reason and the mode stays on", trailer.calls.setWorldTransform == nil and drags[0] == cur
    and haloed("Can't place it there: Wall or furniture in the way") and logged("[EmpireTrailerPlace] refused TrailerCover at 100,111 rot 0") == 1)

  engineKey(30)
  expect("keys: another key does not turn it", cur.rot == 0)
  engineKey(Keyboard.KEY_R)
  expect("keys: R turns it 90 degrees", cur.rot == 1)
  engineKey(Keyboard.KEY_R); engineKey(Keyboard.KEY_R); engineKey(Keyboard.KEY_R)
  expect("keys: four turns come back round", cur.rot == 0)
  engineKey(Keyboard.KEY_R)

  local x0, y0, h0 = trailer.o.x, trailer.o.y, trailer.o.physY
  engineClick(100, 108, 0)
  local mv = trailer.moves[1]
  expect("place: the transform gets the snapped centre (tile middle), height kept", mv and mv.x == 100.5 and mv.y == 108.5 and math.abs(mv.h - h0) < 1e-9,
    mv and string.format("%.2f %.2f %.2f", mv.x, mv.y, mv.h))
  expect("place: the fields are written too", trailer.fx == 100.5 and trailer.fy == 108.5)
  expect("place: turned to 90 degrees first, checked against the engine's heading", trailer.angles[1][2] == 90
    and lastLine("] placed "):find("heading checked", 1, true) ~= nil)
  expect("place: the front now points +x", (function() local f = T.heading(trailer); return f and f[1] > 0.99 end)())
  expect("place: 41's settle ran at that heading on your floor", #settles == 1 and settles[1].v == trailer and settles[1].yaw == 90 and settles[1].floor == 0
    and trailer.calls.setDebugZ == 1 and trailer.angles[#trailer.angles][2] == 90)
  local order = table.concat(trailer.calls, " ")
  expect("place: physics off, turn, teleport, settle, physics on", order:find("physOff setAngles setWorldTransform physOff setAngles setDebugZ physOn", 1, true) ~= nil, order)
  expect("place: the console line", logged("[EmpireTrailerPlace] placed TrailerCover at 100,108 rot 90") == 1, lastLine("] placed "))
  expect("place: halo", haloed("Trailer placed"))
  expect("place: the same vehicle moved (its cargo stays inside)", #vehicles == 1 and vehicles[1] == trailer and (trailer.o.x ~= x0 or trailer.o.y ~= y0))
  expect("place: the mode ends, the tip is gone, no cancel message", drags[0] == nil and T.active == nil and uiCount() == 0
    and not haloed("Placing cancelled") and logged("cancelled") == 0)
  expect("settle check: one OnTick while it waits", count("OnTick") == 1)
  ticks(59)
  expect("settle check: nothing logged before 60 ticks", logged("settled") == 0)
  ticks(1)
  expect("settle check: logs the result once, then its OnTick is gone", logged("settled TrailerCover") == 1 and count("OnTick") == 0
    and lastLine("settled"):find("heading as placed", 1, true) ~= nil and lastLine("settled"):find(", 0 outside the green ones", 1, true) ~= nil,
    lastLine("settled"))
  ghost = {}
  engineFrame(100, 108, 0); ticks(50)
  expect("after: nothing drawn or checked once placed", #ghost == 0 and count("OnTick") == 0)
end

-- 6. the yaw convention cannot turn it the wrong way
expect("turn: a reversed yaw is caught by the heading check and corrected", checkTurn(T) and lastLine("] placed "):find("heading corrected", 1, true) ~= nil
  and settles[#settles].yaw == 270, lastLine("] placed "))
reset({yaw = 90})
do
  local cur = startMode()
  expect("start: a trailer facing +x starts at rot 1", cur and cur.rot == 1)
  stopMode()
end

-- 7. cancelling leaves nothing behind
reset()
do
  local cur = startMode()
  engineFrame(100, 110, 0)
  getCell():setDrag(nil, 0)   -- Esc (vanilla drops the drag)
  ghost = {}
  engineFrame(100, 110, 0); ticks(30)
  expect("Esc: the tip is gone, nothing is drawn, no handler, the trailer not moved", uiCount() == 0 and T.active == nil and #ghost == 0
    and count("OnTick") == 0 and trailer.calls.setWorldTransform == nil and cur.done == true)
  expect("Esc: says so", haloed("Placing cancelled") and logged("cancelled: TrailerCover not moved") == 1)
  clock = clock + 2000
  local m = rightClick(onSquare(100, 100))
  expect("Esc: a later right-click shows the normal menu", not m.hidden and optNamed(m, "Empire: Place trailer") ~= nil)
end
reset()
do
  startMode()
  engineFrame(100, 110, 0)
  getCell():setDrag(nil, 0)                   -- vanilla's right-click drops the ghost before it fills the menu
  local m = rightClick(onSquare(100, 100))
  expect("right-click cancel: the menu that click opens is hidden", m.hidden == true and #m.opts == 0 and uiCount() == 0 and T.active == nil)
  clock = clock + 1000
  m = rightClick(onSquare(100, 100))
  expect("right-click cancel: the next right-click is normal", not m.hidden and optNamed(m, "Empire: Place trailer") ~= nil)
end
reset()
do
  startMode()
  engineFrame(100, 110, 0)
  drags[0] = nil                              -- the engine dropped the ghost without telling the cursor
  local m = rightClick(onSquare(100, 100))
  expect("right-click cancel: closed even when the engine did not call deactivate", m.hidden == true and uiCount() == 0 and T.active == nil)
end
reset()
do
  local cur = startMode()
  engineFrame(100, 110, 0)
  local truck = mkVeh({name = "Tatra815", id = 7, x = 100.5, y = 106.5}); vehicles[#vehicles + 1] = truck
  trailer.o.towedBy = truck
  engineFrame(100, 110, 0)
  expect("hitched while placing: the mode stops and cleans up", drags[0] == nil and T.active == nil and uiCount() == 0
    and haloed("The trailer got hitched") and cur.done == true)
end
reset()
do
  startMode()
  clock = clock + 1000
  P.chased = 1
  engineClick(100, 110, 0)
  expect("zombies at the click: refused, not moved, mode closed", trailer.calls.setWorldTransform == nil and drags[0] == nil and uiCount() == 0
    and logged("refused TrailerCover at 100,110 rot 0: Zombies are close") == 1)
end
reset()
do
  startMode()
  clock = clock + 1000
  vehicles = {}                               -- the trailer streamed out
  engineClick(100, 110, 0)
  expect("gone at the click: refused, mode closed", trailer.calls.setWorldTransform == nil and drags[0] == nil and logged("not in the loaded world") == 1)
end
reset()
do
  local first = startMode()
  engineFrame(100, 110, 0)
  local second = startMode()
  local gone = uiCount() == 0
  engineFrame(100, 110, 0)
  expect("start twice: the first cursor and its tip are closed, one tip", first.done == true and gone and T.active == second
    and drags[0] == second and uiCount() == 1)
  stopMode()
  expect("own stop: no cancel halo", not haloed("Placing cancelled") and uiCount() == 0)
end

-- 8. per-frame cost
expect("frames: re-checked only when the square or the heading changes", checkCache(T))

-- 9. the Empire menu helpers
reset()
expect("menu: a trailer within 8 tiles can be placed", T.menuWhy(P) == nil)
P.x, P.y = 100.5, 90.5   -- 8.5 tiles from its rear edge
expect("menu: none within 8 tiles says so", T.menuWhy(P) == "No trailer within 8 tiles")
P.x, P.y = 100.5, 96.5
expect("menu: startNearest starts on it", T.startNearest(P) == true and T.active ~= nil and T.active.trailer == trailer)
stopMode()
mp = true
expect("menu: multiplayer greys it", T.menuWhy(P) == "Single player only" and T.startNearest(P) == false)
mp = false

-- 10. mutations: each broken copy of the source must fail its check
local REAL = T
local function esc(s) return (s:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")) end
local function mutant(name, from, to, check)
  local src, k = SRC:gsub(esc(from), (to:gsub("%%", "%%%%")), 1)
  if k ~= 1 then expect("mutation applies: " .. name, false, "pattern not found"); return end
  local h = handlers.OnFillWorldObjectContextMenu
  local keep = #h
  EmpireTrailerPlace = nil
  local okLoad = pcall(function() assert(load(src, "trailerplace-" .. name))() end)
  local M = EmpireTrailerPlace
  EmpireTrailerPlace = REAL
  while #h > keep do table.remove(h) end
  local okRun, good = pcall(check, M)
  pcall(stopMode, M)
  for pn in pairs(drags) do drags[pn] = nil end
  handlers.OnTick = {}
  expect("mutation caught: " .. name, okLoad and (not okRun or not good))
end
mutant("no margin", "MARGIN      = 0.5", "MARGIN      = 0", checkMargin)
mutant("the trailer counted as an obstacle", "if o == cur.trailer then return end", "", checkOwn)
mutant("no range limit", "> CFG.RANGE then whole", "> CFG.RANGE * 100 then whole", checkRange)
mutant("no per-square cache", "if cur.key ~= key or not cur.state then", "if true then", checkCache)
mutant("heading not read back", "if along(f, rot) > 0.9 then", "if true then", checkTurn)
mutant("hitched not refused", 'if hitched(tr) then return "Unhitch it first" end', "", checkHitched)
-- the real source still passes every check the mutants failed
expect("mutations: the real source passes the same checks", checkMargin(T) and checkOwn(T) and checkRange(T) and checkCache(T) and checkTurn(T) and checkHitched(T))

realprint(n .. " checks, " .. fails .. " failed"); if fails > 0 then error("failures") end
