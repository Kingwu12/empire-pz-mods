-- Mock test for 43_FurnitureClear.lua (28 Nov 2026): right-click pick up / remove furniture, clear a room.
-- Run: node tests/chores/runner.js EmpireQoL/42/media/lua/client/43_FurnitureClear.lua tests/chores/furniture_test.lua
local handlers = {}
Events = setmetatable({}, {__index = function(t, name)
  local e = {Add = function(f) handlers[name] = handlers[name] or {}; table.insert(handlers[name], f) end}
  rawset(t, name, e); return e end})
local function fire(name, ...) for _, h in ipairs({table.unpack(handlers[name] or {})}) do h(...) end end

local lines = {}
local realprint = print
function print(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end; lines[#lines + 1] = table.concat(t, " ") end

-- ---------- game mocks ----------
local halos = {}
HaloTextHelper = {addTextWithArrow = function(p, msg) halos[#halos + 1] = msg end,
  getColorGreen = function() return "g" end, getColorRed = function() return "r" end}
local events = {}
function triggerEvent(name, obj) events[#events + 1] = name end
function instanceof(o, cls) return type(o) == "table" and o.classes ~= nil and o.classes[cls] == true end
IsoObjectType = {wall = "T_wall", doorW = "T_doorW", normal = "T_normal"}
IsoFlagType = {WallN = "F_WallN", solidfloor = "F_floor", collideN = "F_collideN", collideW = "F_collideW",
  HoppableN = "F_HoppableN", solid = "F_solid", FloorOverlay = "F_FloorOverlay"}
function getCore() return {getScreenWidth = function() return 1920 end, getScreenHeight = function() return 1080 end} end

local modals = {}
ISModalDialog = {new = function(_, x, y, w, h, text, yesno, target, cb)
  local m = {text = text, target = target, cb = cb}
  function m:initialise() end
  function m:addToUIManager() modals[#modals + 1] = self end
  return m end}

local function mkList(t)
  return {size = function() return #t end, get = function(_, i) return t[i + 1] end, _t = t}
end

local function mkSquare(x, y, z, room)
  local sq = {x = x, y = y, z = z, objs = {}, room = room, dropped = {}, stubborn = {}, slow = {}}
  function sq:getX() return x end
  function sq:getY() return y end
  function sq:getZ() return z end
  function sq:getRoom() return sq.room end
  function sq:getFloor() return sq.floor end
  function sq:getObjects() return mkList(sq.objs) end
  local function drop(obj) for i, o in ipairs(sq.objs) do if o == obj then table.remove(sq.objs, i); return end end end
  function sq:transmitRemoveItemFromSquare(obj) if not sq.stubborn[obj] and not sq.slow[obj] then drop(obj) end end
  function sq:RemoveTileObject(obj) if not sq.stubborn[obj] then drop(obj) end end
  function sq:AddWorldInventoryItem(it) sq.dropped[#sq.dropped + 1] = it end
  return sq
end

local function mkObj(sq, o)
  o.classes = o.classes or {}
  local obj = {sq = sq}
  function obj:getSquare() return sq end
  function obj:getType() return o.otype or "T_normal" end
  function obj:getName() return o.name end
  function obj:getSprite()
    return {getName = function() return o.sprite end,
            getProperties = function() return {has = function(_, f) return o.flags ~= nil and o.flags[f] == true end} end}
  end
  obj.classes = o.classes
  local conts = {}
  for _, items in ipairs(o.containers or {}) do
    local c = {items = items}
    function c:getItems() return mkList(c.items) end
    function c:Remove(it) for i, x in ipairs(c.items) do if x == it then table.remove(c.items, i); return end end end
    conts[#conts + 1] = c
  end
  function obj:getContainerCount() return #conts end
  function obj:getContainerByIndex(i) return conts[i + 1] end
  function obj:getContainer() return conts[1] end
  function obj:removeFromWorld() end
  function obj:removeFromSquare() for i, x in ipairs(sq.objs) do if x == obj then table.remove(sq.objs, i); return end end end
  obj._o = o
  if o.move then
    obj.moveProps = {isMoveable = true, type = o.move.type or "Object", name = o.move.name or "Moveable object",
      picked = 0}
    function obj.moveProps:pickUpMoveable(player, s, create, force)
      self.picked = self.picked + 1; self.args = {player, s, create, force}
      for i, x in ipairs(s.objs) do if x == obj then table.remove(s.objs, i); break end end
      player.inv[#player.inv + 1] = o.sprite
      return {}
    end
  end
  sq.objs[#sq.objs + 1] = obj
  return obj
end

ISMoveableSpriteProps = {fromObject = function(obj)
  if obj.moveProps then return obj.moveProps end
  return {isMoveable = false}
end}

local P = {inv = {}}
function P:isDead() return false end
function getSpecificPlayer() return P end

local cells = {}
function getCell() return {getGridSquare = function(_, x, y, z) return cells[x .. "," .. y .. "," .. z] end} end

ISContextMenu = {getNew = function() local m = {opts = {}}
  function m:addOption(label, target, fn, ...) local o = {label = label, target = target, fn = fn, args = {...}}; self.opts[#self.opts + 1] = o; return o end
  function m:addSubMenu(opt, sub) opt.sub = sub end
  return m end}

assert(load(SRC, "furniture"))()
local F = EmpireFurniture
lines = {}
local n, fails = 0, 0
local function expect(name, c) n = n + 1; if c then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name) end end
local function menuFor(worldobjects, test)
  local ctx = ISContextMenu:getNew()
  fire("OnFillWorldObjectContextMenu", 0, ctx, worldobjects, test or false)
  return ctx
end
local function labels(sub) local t = {}; for _, o in ipairs(sub and sub.opts or {}) do t[#t + 1] = o.label end; return table.concat(t, " | ") end
local function has(sub, label) for _, o in ipairs(sub and sub.opts or {}) do if o.label == label then return o end end end

-- ================= 1. the room with the black office chair =================
local room = {sqs = {}}
function room:getSquares() return mkList(room.sqs) end
local s1 = mkSquare(100, 200, 0, room)
local floor = mkObj(s1, {sprite = "floors_interior_01_1", flags = {F_floor = true}}); s1.floor = floor
local wall = mkObj(s1, {sprite = "walls_01_1", otype = "T_wall"})
local win = mkObj(s1, {sprite = "fixtures_windows_01_8", classes = {IsoWindow = true}})
local door = mkObj(s1, {sprite = "walls_door_01", classes = {IsoDoor = true}})
local shelf = mkObj(s1, {sprite = "furniture_shelving_01_2", containers = {{"Base.Pistol", "Base.Bullets9mm"}},
  move = {name = "Wooden Shelf"}})
local chair = mkObj(s1, {sprite = "furniture_seating_indoor_02_3"})        -- black office chair: no pick-up flag
room.sqs = {s1}

local ctx = menuFor({floor, chair})
local top = has(ctx, "Empire: Furniture")
expect("right-click in a room: one 'Empire: Furniture' entry with a submenu", top and top.sub ~= nil and #ctx.opts == 1)
local sub = top.sub
expect("shelf (movable): Pick up and Remove both offered", has(sub, "Pick up Wooden Shelf") and has(sub, "Remove Wooden Shelf"))
expect("office chair (no pick-up flag, indoors): Remove only, named by its sprite",
  has(sub, "Remove furniture_seating_indoor_02_3") and not has(sub, "Pick up furniture_seating_indoor_02_3"))
expect("floor, wall, window and door are never offered", not labels(sub):find("floors_interior", 1, true) and not labels(sub):find("walls_", 1, true)
  and not labels(sub):find("fixtures_windows", 1, true))
expect("more than one entry: a 'remove everything listed' option", has(sub, "Remove everything listed here (2)"))
expect("the room option is the last entry", sub.opts[#sub.opts].label == "Clear this room of furniture...")
expect("test pass adds nothing", #menuFor({floor, chair}, true).opts == 0)

-- ================= 2. remove the chair =================
halos = {}
local s2 = mkSquare(101, 200, 0, room)
local chair2 = mkObj(s2, {sprite = "furniture_seating_indoor_02_3"})
local ctx2 = menuFor({chair2})
local rm2 = has(ctx2.opts[1].sub, "Remove furniture_seating_indoor_02_3")
rm2.fn(rm2.target, table.unpack(rm2.args))
expect("Remove takes the chair off the square", #s2.objs == 0)
expect("Remove says what it removed", halos[#halos] == "Removed furniture_seating_indoor_02_3")
expect("the removal tells the game first (OnObjectAboutToBeRemoved)", events[#events] == "OnObjectAboutToBeRemoved")

-- ================= 3. pick up a shelf: vanilla pick-up with every check off, contents spilled =================
local s3 = mkSquare(102, 200, 0, room)
local shelf3 = mkObj(s3, {sprite = "furniture_shelving_01_2", containers = {{"Base.Pistol", "Base.Bullets9mm", "Base.Hammer"}},
  move = {name = "Wooden Shelf"}})
local ctx3 = menuFor({shelf3})
local pu = has(ctx3.opts[1].sub, "Pick up Wooden Shelf")
halos = {}; P.inv = {}
pu.fn(pu.target, table.unpack(pu.args))
expect("Pick up calls vanilla pickUpMoveable(player, square, createItem=true, forceAllow=true)",
  shelf3.moveProps.picked == 1 and shelf3.moveProps.args[1] == P and shelf3.moveProps.args[2] == s3
  and shelf3.moveProps.args[3] == true and shelf3.moveProps.args[4] == true)
expect("pick up: the three items inside dropped on the floor, container empty", #s3.dropped == 3 and #shelf3:getContainer():getItems()._t == 0)
expect("pick up: the shelf is in the bag, off the square", #P.inv == 1 and #s3.objs == 0)
expect("pick up says so", halos[#halos] == "Picked up Wooden Shelf")

-- pick up that the game refuses (object stays): says to use Remove
local s3b = mkSquare(103, 200, 0, room)
local stuck = mkObj(s3b, {sprite = "furniture_x_01_1", move = {name = "Stuck Thing"}})
stuck.moveProps.pickUpMoveable = function() return nil end
local ctx3b = menuFor({stuck})
local pu2 = has(ctx3b.opts[1].sub, "Pick up Stuck Thing")
halos = {}
pu2.fn(pu2.target, table.unpack(pu2.args))
expect("pick up that leaves the object in place says to try Remove", halos[#halos] == "Couldn't pick that up - try Remove" and #s3b.objs == 1)

-- ================= 4. stubborn objects: fall back through the removal ladder =================
local s4 = mkSquare(104, 200, 0, room)
local slow = mkObj(s4, {sprite = "furniture_slow_01_1", move = {name = "Slow Thing"}})
s4.slow[slow] = true                                   -- transmitRemove ignores it, RemoveTileObject works
expect("transmit refuses, RemoveTileObject finishes the job", F.removeOne(s4, slow) == true and #s4.objs == 0)
local s4b = mkSquare(105, 200, 0, room)
local rock = mkObj(s4b, {sprite = "furniture_rock_01_1", move = {name = "Rock"}})
s4b.stubborn[rock] = true                              -- only removeFromSquare works
expect("last-ditch removeFromSquare path", F.removeOne(s4b, rock) == true and #s4b.objs == 0)

-- ================= 5. outdoors =================
local o1 = mkSquare(300, 300, 0, nil)
local o0 = mkSquare(299, 300, 0, nil)
local grass = mkObj(o0, {sprite = "blends_natural_01_16"})
local bench = mkObj(o1, {sprite = "furniture_bench_01_1", move = {name = "Park Bench"}})
local octx = menuFor({grass})
expect("outdoors: a plain object is NOT offered, and a bare tile gets no menu at all", #octx.opts == 0)
local octx2 = menuFor({bench})
local osub = octx2.opts[1].sub
expect("outdoors: movable furniture is offered", has(osub, "Pick up Park Bench") and has(osub, "Remove Park Bench"))
expect("outdoors the area option says 'around here'", osub.opts[#osub.opts].label == "Clear furniture around here...")
expect("no street clutter near the bench: no clutter-clear option", not has(osub, "Clear small clutter around here..."))

-- ================= 6. clear the room =================
local rr = {sqs = {}}
function rr:getSquares() return mkList(rr.sqs) end
local c1, c2, c3 = mkSquare(10, 10, 0, rr), mkSquare(11, 10, 0, rr), mkSquare(12, 10, 0, rr)
rr.sqs = {c1, c2, c3}
for _, s in ipairs(rr.sqs) do s.floor = mkObj(s, {sprite = "floors_x", flags = {F_floor = true}}) end
mkObj(c1, {sprite = "walls_a", otype = "T_wall"})
mkObj(c1, {sprite = "furniture_desk_01", move = {name = "Desk"}, containers = {{"Base.Pen"}}})
mkObj(c1, {sprite = "furniture_chair_01", move = {name = "Chair"}})
mkObj(c2, {sprite = "furniture_locker_01", move = {name = "Locker"}, containers = {{"Base.Rifle", "Base.Ammo"}}})
mkObj(c2, {sprite = "decor_poster_01", move = {name = "Poster", type = "WallOverlay"}})
mkObj(c3, {sprite = "furniture_crate_01", containers = {{}}})                      -- a container with no pick-up flag
local black = mkObj(c3, {sprite = "furniture_seating_indoor_02_3"})                 -- the "other" object: not cleared by a room clear
mkObj(c3, {sprite = "fixtures_windows_01", classes = {IsoWindow = true}})
mkObj(c3, {sprite = "gen_01", classes = {IsoGenerator = true}, containers = {{}}})  -- never touched

local list, scope = F.clearList(c2)
expect("room clear finds the 4 furniture pieces (movable or container), in the whole room", #list == 4 and scope == "room")
modals = {}; halos = {}
local rctx = menuFor({c2.floor})
local clr = has(rctx.opts[1].sub, "Clear this room of furniture...")
clr.fn(clr.target, table.unpack(clr.args))
expect("clearing asks first, naming the count", #modals == 1 and modals[1].text:find("Remove 4 pieces of furniture from this room", 1, true))
expect("the confirm warns that contents drop and it cannot be undone", modals[1].text:find("dropped on the floor", 1, true) and modals[1].text:find("cannot be undone", 1, true))
modals[1].cb(modals[1].target, {internal = "NO"})
expect("No: nothing removed", #c1.objs == 4 and #c2.objs == 3 and #c3.objs == 5)
modals[1].cb(modals[1].target, {internal = "YES"})
local function countObjs(s, sprite) local k = 0; for _, o in ipairs(s.objs) do if o._o.sprite == sprite then k = k + 1 end end; return k end
expect("Yes: desk, chair, locker and crate are gone", countObjs(c1, "furniture_desk_01") == 0 and countObjs(c1, "furniture_chair_01") == 0
  and countObjs(c2, "furniture_locker_01") == 0 and countObjs(c3, "furniture_crate_01") == 0)
expect("floor, wall, window, generator, poster and the plain office chair are left alone",
  #c1.objs == 2 and #c2.objs == 2 and countObjs(c3, "furniture_seating_indoor_02_3") == 1
  and countObjs(c3, "fixtures_windows_01") == 1 and countObjs(c3, "gen_01") == 1 and countObjs(c2, "decor_poster_01") == 1)
expect("everything that was inside dropped on its tile", #c1.dropped == 1 and #c2.dropped == 2)
expect("the result is announced", halos[#halos] == "Removed 4 objects")
-- and the leftover chair is reachable one at a time from its own right-click
local lctx = menuFor({black})
expect("the leftover office chair still has its own Remove entry", has(lctx.opts[1].sub, "Remove furniture_seating_indoor_02_3") ~= nil)

-- a room with nothing to clear
modals = {}; halos = {}
F.askClear(P, c1)
expect("nothing left to clear: says so, no dialog", #modals == 0 and halos[#halos] == "No furniture to clear here")

-- ================= 7. outdoors area, cap =================
cells = {}
for dx = -4, 4 do for dy = -4, 4 do cells[(300 + dx) .. "," .. (300 + dy) .. ",0"] = mkSquare(300 + dx, 300 + dy, 0, nil) end end
mkObj(cells["300,300,0"], {sprite = "furniture_bench_a", move = {name = "Bench"}})
mkObj(cells["304,296,0"], {sprite = "furniture_bench_b", move = {name = "Bench"}})
mkObj(mkSquare(305, 300, 0, nil), {sprite = "furniture_far", move = {name = "Far"}})   -- outside the radius: not in the cell lookup
local alist, ascope = F.clearList(cells["300,300,0"])
expect("outdoors clear covers the 9x9 patch around the click, not beyond", #alist == 2 and ascope == "area")

local bigroom = {sqs = {}}
function bigroom:getSquares() return mkList(bigroom.sqs) end
for i = 1, 650 do local s = mkSquare(i, 0, 0, bigroom); bigroom.sqs[i] = s; mkObj(s, {sprite = "furniture_b" .. i, move = {name = "Box"}}) end
modals = {}
F.askClear(P, bigroom.sqs[1])
expect("a huge room is capped at 600 and says so", modals[1] and modals[1].text:find("Remove 600 pieces", 1, true) and modals[1].text:find("first 600", 1, true))

-- ================= 8. broken objects never throw =================
local bad = {getSquare = function() error("boom") end}
expect("a clicked object that errors on every getter is skipped", pcall(function() menuFor({bad}) end))
local badsq = mkSquare(1, 1, 0, room)
local badobj = {getSprite = function() error("boom") end, getType = function() error("boom") end,
  getContainerCount = function() error("boom") end, getContainer = function() error("boom") end,
  getSquare = function() return badsq end, classes = {}}
badsq.objs[1] = badobj
expect("an object that errors on every call does not break the menu", pcall(function() menuFor({badobj}) end))
expect("removeOne on a nil square or object is false, not an error", F.removeOne(nil, nil) == false)

-- ================= 9. stairs built the wrong way (1 Dec 2026) =================
IsoObjectType.stairsTN, IsoObjectType.stairsMN, IsoObjectType.stairsBN = "T_sTN", "T_sMN", "T_sBN"
IsoObjectType.stairsTW, IsoObjectType.stairsMW, IsoObjectType.stairsBW = "T_sTW", "T_sMW", "T_sBW"
local function stairObj(s, ot) local o = mkObj(s, {sprite = "carpentry_02_88", otype = ot})
  function o:getX() return s.x end function o:getY() return s.y end function o:getZ() return s.z end
  function o:isStairsObject() return true end
  return o end
cells = {}
local st = {}
for i = 0, 2 do local s = mkSquare(500, 600 + i, 0, nil); cells["500," .. (600 + i) .. ",0"] = s; st[i] = s end
local tN, mN, bN = stairObj(st[0], "T_sTN"), stairObj(st[1], "T_sMN"), stairObj(st[2], "T_sBN")
local grassUnder = mkObj(st[1], {sprite = "blends_natural_01_16"})
local sctx = menuFor({mN})
local rs = sctx.opts[1] and has(sctx.opts[1].sub, "Remove these stairs (no tool needed)")
expect("stairs outdoors: right-click a step offers Remove these stairs", rs ~= nil and sctx.opts[1].sub.opts[1] == rs)
expect("a room clear still never lists stairs", not labels(sctx.opts[1].sub):find("carpentry_02_88", 1, true))
halos = {}
rs.fn(rs.target, table.unpack(rs.args))
expect("no buildUtil: all three steps of the flight go, by the game's layout (top at the north end)",
  countObjs(st[0], "carpentry_02_88") == 0 and countObjs(st[1], "carpentry_02_88") == 0 and countObjs(st[2], "carpentry_02_88") == 0)
expect("what else is on the step squares stays", countObjs(st[1], "blends_natural_01_16") == 1)
expect("the stairs removal is announced", halos[#halos] == "Removed the stairs (3 pieces)")
-- west-facing flight, clicked on the bottom step, with a neighbouring flight that must stay
for i = 0, 3 do local s = mkSquare(700 + i, 50, 1, nil); cells[(700 + i) .. ",50,1"] = s; st[i] = s end
stairObj(st[0], "T_sTW"); stairObj(st[1], "T_sMW"); local bW = stairObj(st[2], "T_sBW"); stairObj(st[3], "T_sTW")
F.removeStairs(P, bW)
expect("west flight from the bottom step: its three steps go, the next flight's top step stays",
  #st[0].objs == 0 and #st[1].objs == 0 and #st[2].objs == 0 and #st[3].objs == 1)
-- the game's own grouping wins when it is there (it adds the lone floor tile at the top)
local topFloorSq = mkSquare(800, 9, 1, nil)
local topFloor = mkObj(topFloorSq, {sprite = "carpentry_02_57", flags = {F_floor = true}})
for i = 0, 2 do local s = mkSquare(800, 10 + i, 0, nil); cells["800," .. (10 + i) .. ",0"] = s; st[i] = s end
local g0, g1, g2 = stairObj(st[0], "T_sTN"), stairObj(st[1], "T_sMN"), stairObj(st[2], "T_sBN")
local asked
buildUtil = {getStairObjects = function(o) asked = o; return {g0, g1, g2, topFloor} end}
halos = {}
F.removeStairs(P, g2)
expect("with buildUtil: the game's list is used, the top floor tile goes too", asked == g2 and #topFloorSq.objs == 0
  and #st[0].objs == 0 and #st[2].objs == 0 and halos[#halos] == "Removed the stairs (4 pieces)")
buildUtil = {getStairObjects = function() error("game bug") end}
local h0 = mkSquare(900, 0, 0, nil); local h1 = mkSquare(900, 1, 0, nil); local h2 = mkSquare(900, 2, 0, nil)
cells["900,0,0"], cells["900,1,0"], cells["900,2,0"] = h0, h1, h2
local q0 = stairObj(h0, "T_sTN"); stairObj(h1, "T_sMN"); stairObj(h2, "T_sBN")
expect("a failing buildUtil falls back to our own layout", pcall(F.removeStairs, P, q0) and #h0.objs == 0 and #h1.objs == 0 and #h2.objs == 0)
buildUtil = nil
expect("a plain object is not a stair", F.isStair(mkObj(mkSquare(1, 2, 0, nil), {sprite = "furniture_x"})) == false)

-- ================= 10. street clutter outdoors (1 Dec 2026): the run-over cone =================
-- In B42.22 a car hitting a cone swaps the SAME IsoObject's sprite to damaged_objects_01_26/27: no pick-up flag,
-- no container, no room outdoors. Before this, nothing listed it.
cells = {}
local function street(x, y, room)
  local s = mkSquare(x, y, 0, room); cells[x .. "," .. y .. ",0"] = s
  s.floor = mkObj(s, {sprite = "floors_exterior_street_01_16", flags = {F_floor = true}})
  return s
end
for dx = -8, 8 do for dy = -8, 8 do street(1000 + dx, 1000 + dy) end end
local road = cells["1000,1000,0"]
local cone = mkObj(road, {sprite = "damaged_objects_01_26", flags = {F_FloorOverlay = true, CanScrap = true}})
local cctx = menuFor({road.floor})
local csub = cctx.opts[1] and cctx.opts[1].sub
expect("outdoors: right-click the road under a run-over cone offers 'Remove knocked-over cone'",
  csub ~= nil and has(csub, "Remove knocked-over cone") ~= nil)
expect("the fallen cone has no pick-up flag, so no Pick up entry", not has(csub, "Pick up knocked-over cone"))
expect("a clutter-clear option is offered next to the cone", has(csub, "Clear small clutter around here...") ~= nil)
expect("the furniture area clear stays the last entry", csub ~= nil and csub.opts[#csub.opts].label == "Clear furniture around here...")
halos = {}
local rc = has(csub, "Remove knocked-over cone")
if rc then rc.fn(rc.target, table.unpack(rc.args)) end
expect("Remove takes the cone off the road, the road tile stays", #road.objs == 1 and road.objs[1] == road.floor)
expect("the cone removal is announced in plain words", halos[#halos] == "Removed knocked-over cone")
expect("the furniture area clear never lists a fallen cone", (function()
  local c2 = mkObj(road, {sprite = "damaged_objects_01_27"})
  local l = F.clearList(road)
  for i = #road.objs, 1, -1 do if road.objs[i] == c2 then table.remove(road.objs, i) end end
  return #l == 0 end)())

-- plain names for the other leftovers and litter
local function nameOf(sprite, flags, move)
  local s = mkSquare(5000, 5000, 0, nil)
  local o = mkObj(s, {sprite = sprite, flags = flags, move = move})
  local kind, p, junk = F.classify(o, s)
  return junk, kind
end
expect("knocked-down stop sign", nameOf("damaged_objects_01_0") == "knocked-down stop sign")
expect("knocked-over parking meter", nameOf("damaged_objects_01_5") == "knocked-over parking meter")
expect("smashed mailbox (both kinds)", nameOf("damaged_objects_01_9") == "smashed mailbox" and nameOf("damaged_objects_01_20") == "smashed mailbox")
expect("knocked-over wheelie bin", nameOf("damaged_objects_01_13") == "knocked-over wheelie bin")
expect("knocked-down street sign", nameOf("damaged_objects_01_22") == "knocked-down street sign")
expect("broken barrier", nameOf("damaged_objects_01_57") == "broken barrier")
expect("an unknown leftover still gets a plain name", nameOf("damaged_objects_01_99") == "wrecked street object")
expect("loose junk decal (no tile properties at all)", nameOf("trash&junk_01_3") == "junk")
local tj, tk = nameOf("trash_01_5", nil, {name = "Trash", type = "FloorRug"})
expect("litter that can be picked up keeps its Pick up, named 'trash'", tj == "trash" and tk == "furniture")
expect("broken glass", nameOf("brokenglass_1_2", nil, {name = "Broken Glass", type = "FloorRug"}) == "broken glass")
expect("a mod map's rubble sheet gets a readable name", nameOf("rubble_pile_02_1") == "rubble pile")

-- ================= 11. never touched outdoors =================
local keep = street(1200, 1200)
mkObj(keep, {sprite = "fencing_01_8", flags = {F_collideN = true, F_HoppableN = true}})
mkObj(keep, {sprite = "lighting_outdoor_01_8", flags = {streetlight = true, lightswitch = true}})
mkObj(keep, {sprite = "electricity_pylon_12", flags = {PhysicsShape = true}})
mkObj(keep, {sprite = "street_trafficlines_01_3", flags = {F_FloorOverlay = true}})
mkObj(keep, {sprite = "walls_exterior_house_01_0", otype = "T_wall"})
mkObj(keep, {sprite = "vegetation_trees_01_8", classes = {IsoTree = true}})
mkObj(keep, {sprite = "Item_Cone", classes = {IsoWorldInventoryObject = true}})
mkObj(keep, {sprite = "blends_natural_01_16"})
expect("outdoors: a fence, lamp post, utility pole, road, road paint, wall, tree and a dropped item get no menu at all",
  #menuFor({keep.floor}).opts == 0)
-- the guard: a sheet name that looks like clutter is still kept when the tile is really structure
local g = street(1300, 1300)
mkObj(g, {sprite = "debris_01_5", flags = {F_collideN = true}})               -- a fence piece in a debris sheet
mkObj(g, {sprite = "rubble_walls_01_3"})                                      -- a wall sheet
mkObj(g, {sprite = "litter_01_6", flags = {PhysicsShape = true}})              -- a pole
mkObj(g, {sprite = "damaged_objects_01_41", flags = {F_solid = true}})         -- blocks the way: not small
mkObj(g, {sprite = "damaged_objects_01_42", flags = {streetlight = true}})     -- a street lamp
expect("guard: clutter-looking fence, wall, pole, solid block and lamp are never offered", #menuFor({g.floor}).opts == 0)
expect("guard: the clutter clear skips them too", #F.clutterList(g) == 0)

-- ================= 12. the 8 tiles around the click =================
local mid = cells["1000,1000,0"]
local nextCone = mkObj(cells["1001,999,0"], {sprite = "damaged_objects_01_27"})
mkObj(cells["1002,1000,0"], {sprite = "damaged_objects_01_26"})                -- two tiles away: not in the menu
mkObj(cells["999,1000,0"], {sprite = "furniture_bench_c", move = {name = "Bench"}})   -- furniture next door: not pulled in
local shop = {sqs = {}}
function shop:getSquares() return mkList(shop.sqs) end
local shopSq = mkSquare(999, 1001, 0, shop); cells["999,1001,0"] = shopSq; shop.sqs = {shopSq}
mkObj(shopSq, {sprite = "damaged_objects_01_22"})                              -- indoors next door: not pulled in
local nctx = menuFor({mid.floor})
local nsub = nctx.opts[1] and nctx.opts[1].sub
expect("a cone on the next tile is listed, marked '(next tile)'", nsub ~= nil and has(nsub, "Remove knocked-over cone (next tile)") ~= nil)
expect("only one cone listed: the one two tiles away is not", (function() local k = 0
  for _, o in ipairs(nsub and nsub.opts or {}) do if o.label:find("knocked-over cone", 1, true) then k = k + 1 end end; return k == 1 end)())
expect("furniture on a neighbouring tile is not pulled in", not labels(nsub):find("Bench", 1, true))
expect("an indoor tile next to the click is not looked at", not labels(nsub):find("street sign", 1, true))
local rn = has(nsub, "Remove knocked-over cone (next tile)")
if rn then rn.fn(rn.target, table.unpack(rn.args)) end
expect("removing it takes the cone off its own tile", #cells["1001,999,0"].objs == 1)

-- ================= 13. indoors is unchanged =================
local hall = {sqs = {}}
function hall:getSquares() return mkList(hall.sqs) end
local in1 = mkSquare(2000, 2000, 0, hall); cells["2000,2000,0"] = in1
local in2 = mkSquare(2001, 2000, 0, hall); cells["2001,2000,0"] = in2
hall.sqs = {in1, in2}
in1.floor = mkObj(in1, {sprite = "floors_interior_01_1", flags = {F_floor = true}})
mkObj(in1, {sprite = "damaged_objects_01_26"})
mkObj(in2, {sprite = "damaged_objects_01_27"})
mkObj(in1, {sprite = "trash_01_5", move = {name = "Trash", type = "FloorRug"}})
local ictx = menuFor({in1.floor})
local isub = ictx.opts[1].sub
expect("indoors: the same object is listed the old way, by its sprite name", has(isub, "Remove damaged_objects_01_26") ~= nil
  and not has(isub, "Remove knocked-over cone"))
expect("indoors: litter keeps its old name too (Pick up Trash / Remove Trash)", has(isub, "Pick up Trash") ~= nil
  and has(isub, "Remove Trash") ~= nil and not has(isub, "Remove trash"))
expect("indoors: no look at the next tile and no clutter-clear option",
  not labels(isub):find("damaged_objects_01_27", 1, true) and not has(isub, "Clear small clutter around here...")
  and isub.opts[#isub.opts].label == "Clear this room of furniture...")

-- ================= 14. clear small clutter around here =================
cells = {}
for dx = -8, 8 do for dy = -8, 8 do street(3000 + dx, 3000 + dy) end end
local yard = {sqs = {}}
function yard:getSquares() return mkList(yard.sqs) end
local roomSq = mkSquare(3002, 3002, 0, yard); cells["3002,3002,0"] = roomSq; yard.sqs = {roomSq}
local here = cells["3000,3000,0"]
mkObj(here, {sprite = "damaged_objects_01_26"})
mkObj(cells["3003,2998,0"], {sprite = "damaged_objects_01_0"})
mkObj(cells["2995,3005,0"], {sprite = "trash&junk_01_2"})                              -- 5 tiles away: inside
mkObj(cells["3001,3001,0"], {sprite = "trash_01_7", move = {name = "Trash", type = "FloorRug"}})
local far = mkObj(cells["3006,3000,0"], {sprite = "damaged_objects_01_27"})          -- 6 tiles away: outside
local indoorCone = mkObj(roomSq, {sprite = "damaged_objects_01_27"})                  -- indoors: never in the outdoor clear
local bench2 = mkObj(cells["2999,3000,0"], {sprite = "furniture_bench_d", move = {name = "Bench"}})
local fence2 = mkObj(cells["3000,3001,0"], {sprite = "fencing_01_9", flags = {F_collideW = true}})
local cl, ccap = F.clutterList(here)
expect("the clutter clear finds the 4 pieces within 5 tiles outdoors", #cl == 4 and ccap == false)
modals = {}; halos = {}
local cctx2 = menuFor({here.floor})
local cc = has(cctx2.opts[1].sub, "Clear small clutter around here...")
cc.fn(cc.target, table.unpack(cc.args))
expect("it asks once, naming the count and the radius", #modals == 1 and modals[1].text:find("Remove 4 pieces of street clutter within 5 tiles", 1, true))
expect("the confirm says what stays and that it cannot be undone", modals[1].text:find("Furniture, fences, lamps, cars and items on the ground stay", 1, true)
  and modals[1].text:find("cannot be undone", 1, true))
modals[1].cb(modals[1].target, {internal = "NO"})
expect("No: nothing removed", #F.clutterList(here) == 4)
modals[1].cb(modals[1].target, {internal = "YES"})
expect("Yes: the 4 pieces are gone", #F.clutterList(here) == 0 and halos[#halos] == "Removed 4 objects")
local function onSq(s, o) for _, x in ipairs(s.objs) do if x == o then return true end end return false end
expect("the cone 6 tiles away, the indoor one, the bench, the fence and every road tile stay",
  onSq(cells["3006,3000,0"], far) and onSq(roomSq, indoorCone) and onSq(cells["2999,3000,0"], bench2)
  and onSq(cells["3000,3001,0"], fence2) and onSq(here, here.floor))
modals = {}; halos = {}
F.askClutter(P, here)
expect("nothing left: says so, no dialog", #modals == 0 and halos[#halos] == "No street clutter around here")
-- cap
for dx = -5, 5 do for dy = -5, 5 do
  local s = cells[(3000 + dx) .. "," .. (3000 + dy) .. ",0"]
  if s.room == nil then mkObj(s, {sprite = "damaged_objects_01_26"}); mkObj(s, {sprite = "damaged_objects_01_27"}) end
end end
modals = {}
F.askClutter(P, here)
expect("a street full of cones is capped at 150 and says so", modals[1] and modals[1].text:find("Remove 150 pieces", 1, true)
  and modals[1].text:find("first 150", 1, true))

realprint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then os.exit(1) end
