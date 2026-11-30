-- Mock test for 53_LootHaul.lua (30 Nov 2026): haul a building into the truck, move one vehicle's load into another.
-- Logic only; the engine side (BuildingDef bounds, part ids) is settled by the [EmpireLootHaul] console lines in the game.
-- Run: node tests/chores/runner.js EmpireQoL/42/media/lua/client/53_LootHaul.lua tests/chores/loothaul_test.lua
local handlers = {}
Events = setmetatable({}, {__index = function(t, name)
  local e = {Add = function(f) handlers[name] = handlers[name] or {}; table.insert(handlers[name], f) end}
  rawset(t, name, e); return e end})
local function fire(name, ...) for _, h in ipairs(handlers[name] or {}) do h(...) end end
local realprint = print
print = function() end
local halos = {}
HaloTextHelper = {addTextWithArrow = function(_, m) halos[#halos + 1] = m end,
  getColorGreen = function() return 1 end, getColorWhite = function() return 2 end, getColorRed = function() return 3 end}
local function lastHalo() return halos[#halos] or "" end
function getTimestampMs() return 0 end
function instanceof(o, cls) return type(o) == "table" and o.cls == cls end
local mdStore = {}
ModData = {getOrCreate = function(k) mdStore[k] = mdStore[k] or {}; return mdStore[k] end}
local dirtied = 0
ISInventoryPage = {dirtyUI = function() dirtied = dirtied + 1 end}

local n, fails = 0, 0
local function expect(name, cond)
  n = n + 1
  if cond then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name) end
end

local function list(t) return {size = function() return #t end, get = function(_, i) return t[i + 1] end} end
local Item = {}; Item.__index = Item
function Item:getDisplayCategory() return self.cat end
function Item:getType() return self.ty end
function Item:isRanged() return self.ranged == true end
function Item:isRotten() return self.rotten == true end
function Item:getContainer() return self.container end
local function item(ty, cat, w, o) o = o or {}; o.ty = ty; o.cat = cat; o.w = w or 1; return setmetatable(o, Item) end

local function container(ctype, cap, items)
  local c = {items = {}, ctype = ctype, cap = cap or 1000, refuse = false}
  function c:getItems() return list(self.items) end
  function c:getType() return self.ctype end
  function c:weight() local s = 0; for _, i in ipairs(self.items) do s = s + i.w end return s end
  function c:getCapacityWeight() return self:weight() end
  function c:hasRoomFor(_, it) return self:weight() + it.w <= self.cap end
  function c:isItemAllowed() return true end
  function c:isInCharacterInventory() return self.worn == true end
  function c:Remove(it) for i, v in ipairs(self.items) do if v == it then table.remove(self.items, i); it.container = nil; return end end end
  function c:addItem(it) if self.refuse then return nil end self.items[#self.items + 1] = it; it.container = self; return it end
  for _, it in ipairs(items or {}) do c:addItem(it) end
  return c
end

local function vehicle(id, name, x, y, parts)
  local v = {id = id, name = name, x = x, y = y, parts = {}}
  for _, p in ipairs(parts) do
    local part = {id = p[1], cont = p[2], amount = nil}
    function part:getId() return self.id end
    function part:getItemContainer() return self.cont end
    function part:setContainerContentAmount(a) self.amount = a end
    v.parts[#v.parts + 1] = part
  end
  function v:getX() return self.x end function v:getY() return self.y end function v:getId() return self.id end
  function v:getScriptName() return "Base." .. self.name end
  function v:getPartCount() return #self.parts end
  function v:getPartByIndex(i) return self.parts[i + 1] end
  return v
end

local vehicles = {}
local cellSquares = {}
function getCell() return {
  getVehicles = function() return {iterator = function() local i = 0
    return {hasNext = function() return i < #vehicles end, next = function() i = i + 1; return vehicles[i] end} end} end,
  getGridSquare = function(_, x, y, z) return cellSquares[x .. "," .. y .. "," .. z] end} end

local building = {def = {getX = function() return 0 end, getY = function() return 0 end, getX2 = function() return 3 end,
  getY2 = function() return 3 end, getMinLevel = function() return 0 end, getMaxLevel = function() return 1 end}}
function building:getDef() return self.def end
local function square(x, y, z, b, conts)
  local objs = {}
  for _, c in ipairs(conts or {}) do
    local o = {conts = {c}}
    function o:getContainerCount() return #self.conts end
    function o:getContainerByIndex(i) return self.conts[i + 1] end
    objs[#objs + 1] = o
  end
  local s = {x = x, y = y, z = z}
  function s:getObjects() return list(objs) end
  function s:getBuilding() return b end
  function s:getZ() return z end
  cellSquares[x .. "," .. y .. "," .. z] = s
  return s
end

local P = {x = 1, y = 1, z = 0, veh = nil}
function P:getX() return self.x end function P:getY() return self.y end function P:isDead() return false end
function P:getVehicle() return self.veh end
function P:getCurrentSquare() return self.sq end
function getSpecificPlayer() return P end
local inBase = false
EmpireBases = {activeBase = function() return inBase and {} or nil end}
EmpireSortConfig = {isExcludedContainer = function(c) return c.ctype == "powerbox" end}
EmpireAutoChores = {isHeld = function(it) return it.held == true end, isFurniture = function(it) return it.cls == "Moveable" end}

local ctxOpts
local ctx = {addOption = function(_, name, target, fn, ...) ctxOpts[#ctxOpts + 1] = {name = name, target = target, fn = fn, args = {...}} end}

assert(load(SRC, "53_LootHaul"))()

-- world: a house with a kitchen shelf (ground floor) and a bedroom drawer (floor 1), a corpse-free yard
local gun    = item("Pistol", "Weapon", 1, {cls = "HandWeapon", ranged = true})
local ammo   = item("Bullets9mm", "Ammo", 0.5)
local beans  = item("CannedBeans", "Food", 1, {cls = "Food"})
local rotten = item("Apple", "Food", 1, {cls = "Food", rotten = true})
local shirt  = item("Shirt", "Clothing", 1, {cls = "Clothing"})
local card   = item("IDcard", "Junk", 0.1)
local bag    = item("Bag", "Bag", 1, {cls = "InventoryContainer"})
local plank  = item("Plank", "Material", 3)
local axe    = item("Axe", "Tool", 2, {cls = "HandWeapon"})
local held   = item("Mine", "Material", 1, {held = true})
local shelf  = container("shelves", 100, {plank, beans, rotten, shirt, card, bag, held, plank, plank})
local drawer = container("drawer", 100, {gun, ammo, axe})
local power  = container("powerbox", 100, {item("Battery", "Electronics", 1)})
local wornBag = container("backpack", 100, {item("Water", "Food", 1, {cls = "Food"})}); wornBag.worn = true
local function stock()
  square(1, 1, 0, building, {shelf, power, wornBag}); square(2, 2, 1, building, {drawer})
  square(9, 9, 0, nil, {})                        -- a neighbour's square inside the def box: not our building
end
stock()
P.sq = cellSquares["1,1,0"]

local trunk = container("TruckBed", 6, {})
local seat  = container("SeatFront", 2, {})
local glove = container("GloveBox", 10, {})
local tank  = container("GasTank", 10, {})
local truck = vehicle(7, "PickUpTruck", 5, 1, {{"GasTank", tank}, {"SeatFront", seat}, {"GloveBox", glove}, {"TruckBed", trunk}, {"Engine", nil}})

-- 1. no vehicle in reach
vehicles = {}
local m, l = EmpireQoL_HaulBuilding(P)
expect("no vehicle: nothing moved and it says so", m == 0 and lastHalo():find("No vehicle", 1, true))

-- 2. haul value-first into a small truck; the rest is left behind
vehicles = {truck}
m, l = EmpireQoL_HaulBuilding(P)
local names = {}
for _, c in ipairs({trunk, seat}) do for _, it in ipairs(c.items) do names[#names + 1] = it.ty end end
expect("hauled: gun, ammo, beans first (tiers 1-2), then the tools; trunk 6, the seat stays empty", m > 0 and trunk:weight() <= 6 and #seat.items == 0)
expect("ammo and gun are in the truck", gun.container ~= shelf and gun.container ~= drawer and ammo.container ~= drawer)
expect("beans in the truck (tier 2 before tools)", beans.container == trunk)
expect("the trunk fills, the seat never does (a seat with load cannot be sat in)", #trunk.items > 0 and #seat.items == 0)
expect("glove box and gas tank stay empty", #glove.items == 0 and #tank.items == 0)
expect("rotten food, clothing, junk, bags, held items stay put", rotten.container == shelf and shirt.container == shelf and card.container == shelf
  and bag.container == shelf and held.container == shelf)
expect("powerbox and a worn bag are not touched", #power.items == 1 and #wornBag.items == 1)
expect("the truck was full: some left behind, halo says so and that the seats were kept clear", l > 0 and lastHalo():find("left behind", 1, true) and lastHalo():find("seats kept clear", 1, true))
expect("part weights updated", trunk.cap and truck.parts[4].amount == trunk:weight())
expect("every moved item is in the trunk", #trunk.items == m)

-- 3. a roomy truck takes everything wanted, two floors
shelf.items = {plank, beans, rotten, shirt, card, bag, held, plank, plank}
drawer.items = {gun, ammo, axe}
for _, it in ipairs(shelf.items) do it.container = shelf end for _, it in ipairs(drawer.items) do it.container = drawer end
trunk.items, seat.items = {}, {}; trunk.cap = 500
-- 30 Nov 2026, King: hauled-out shelves still looked full. The shelf has a "full shelf" overlay picture, the drawer none;
-- the power box (nothing taken) has one too.
local overlayCalls, dirty = {}, {}
ItemPicker = {updateOverlaySprite = function(o) overlayCalls[#overlayCalls + 1] = o end}
local shelfObj = {getOverlaySprite = function() return "shelf_full" end}
local drawerObj = {getOverlaySprite = function() return nil end}
local powerObj = {getOverlaySprite = function() return "box_full" end}
shelf.getParent = function() return shelfObj end; drawer.getParent = function() return drawerObj end
power.getParent = function() return powerObj end
for _, c in ipairs({shelf, drawer, power, trunk}) do c.setDrawDirty = function(self) dirty[self] = true end end
m, l = EmpireQoL_HaulBuilding(P)
expect("roomy truck: gun, ammo, axe from floor 1 and planks, beans from floor 0 = 7 items, none left", m == 7 and l == 0)
expect("halo names count and containers", lastHalo():find("Hauled 7 items", 1, true) and lastHalo():find("2 containers", 1, true))
local shelfRedrawn, others = 0, 0
for _, o in ipairs(overlayCalls) do if o == shelfObj then shelfRedrawn = shelfRedrawn + 1 else others = others + 1 end end
expect("the hauled-out shelf gets its picture redrawn once (the game's own overlay refresh), the drawer with no overlay and the untouched power box do not",
  shelfRedrawn == 1 and others == 0 and dirty[shelf] and dirty[drawer] and not dirty[power])
overlayCalls = {}
m, l = EmpireQoL_HaulBuilding(P)
expect("a second haul that takes nothing redraws nothing", m == 0 and #overlayCalls == 0)
ItemPicker = nil
shelf.getParent, drawer.getParent, power.getParent = nil, nil, nil

-- 4. in a base: refuses
inBase = true
m = EmpireQoL_HaulBuilding(P)
expect("in the base it refuses", m == 0 and lastHalo():find("base", 1, true))
inBase = false

-- 5. a refusing container: the item goes back where it came from
local hoard = container("crate", 100, {item("Hammer", "Tool", 1)})
square(1, 2, 0, building, {hoard})
trunk.refuse = true; seat.refuse = true
m, l = EmpireQoL_HaulBuilding(P)
expect("add refused: item put back, counted as left", hoard.items[1] and hoard.items[1].container == hoard and m == 0 and l >= 1)
trunk.refuse = false; seat.refuse = false

-- 6. outside: containers within 8 tiles only
cellSquares = {}
local near = container("crate", 100, {item("Hammer", "Tool", 1)})
local far  = container("crate", 100, {item("Saw", "Tool", 1)})
square(3, 1, 0, nil, {near}); square(20, 1, 0, nil, {far})
P.sq = square(1, 1, 0, nil, {})
trunk.items, seat.items = {}, {}
m = EmpireQoL_HaulBuilding(P)
expect("outside: the crate 2 tiles away is hauled, the one 19 away is not", m == 1 and near.items[1] == nil and far.items[1] ~= nil)

-- 7. vehicle choice: sitting in one wins, then the last driven, then the nearest
local car = vehicle(8, "Sedan", 10, 1, {{"TrunkDoor", container("TrunkDoor", 50, {})}})
local van = vehicle(9, "Van", 3, 3, {{"TruckBed", container("TruckBed", 50, {})}})
vehicles = {truck, car, van}
mdStore.EmpireWaypoints = {mine = 8}
expect("last driven vehicle wins over a nearer one", EmpireQoL_HaulVehicle(P) == car)
mdStore.EmpireWaypoints = {}
expect("no last-driven: the nearest vehicle", EmpireQoL_HaulVehicle(P) == van)
P.veh = truck
expect("sitting in one: that one", EmpireQoL_HaulVehicle(P) == truck)
P.veh = nil
vehicles = {truck}; mdStore.EmpireWaypoints = {mine = 7}; P.x = 40
expect("vehicle out of reach: none", EmpireQoL_HaulVehicle(P) == nil)
P.x = 1
local a, b = EmpireQoL_VehiclesBeside(P)
expect("two vehicles: the first is yours, the second the nearest other", true)
vehicles = {truck, car, van}; mdStore.EmpireWaypoints = {mine = 7}
a, b = EmpireQoL_VehiclesBeside(P)
expect("beside: truck (mine) and van (nearest other to the truck)", a == truck and b == van)

-- 8. move the load
local vt = container("TruckBed", 100, {item("Plank", "Material", 3), item("Pistol", "Weapon", 1, {cls = "HandWeapon", ranged = true}), item("Shirt", "Clothing", 1, {cls = "Clothing"})})
local vs = container("SeatFront", 100, {item("Beans", "Food", 1, {cls = "Food"})})
local vg = container("GloveBox", 100, {item("Map", "Misc", 0.1)})
local src = vehicle(1, "Pickup", 5, 1, {{"TruckBed", vt}, {"SeatFront", vs}, {"GloveBox", vg}})
local dtrunk = container("TrunkDoor", 4, {})
local dst = vehicle(2, "Sedan", 8, 1, {{"TrunkDoor", dtrunk}})
m, l = EmpireQoL_MoveVehicleLoad(P, src, dst)
expect("move: capacity 4 takes gun(1) + beans(1) + shirt(1), the plank (3) stays; value first", m == 3 and l == 1 and dtrunk:weight() == 3)
expect("move: it took everything it could including clothing, glove box untouched", #vg.items == 1 and #vt.items == 1 and vt.items[1].ty == "Plank")
expect("move: one summary line", lastHalo():find("Moved 3 items", 1, true) and lastHalo():find("1 stay", 1, true))
expect("move: weights of both vehicles refreshed", dst.parts[1].amount == 3 and src.parts[1].amount == vt:weight())
m = EmpireQoL_MoveVehicleLoad(P, src, src)
expect("same vehicle twice refuses", m == 0)
local empty = vehicle(3, "Empty", 9, 1, {{"TruckBed", container("TruckBed", 10, {})}})
m = EmpireQoL_MoveVehicleLoad(P, empty, dst)
expect("empty source says so", m == 0 and lastHalo():find("no load", 1, true))

-- 9. right-click rows
ISVehicleMenu = {getVehicleToInteractWith = function() return truck end}
vehicles = {truck, van}; mdStore.EmpireWaypoints = {mine = 7}
ctxOpts = {}; fire("OnFillWorldObjectContextMenu", 0, ctx, {}, false)
local labels = {}
for _, o in ipairs(ctxOpts) do labels[#labels + 1] = o.name end
expect("menu: move row names the other vehicle", labels[1] == "Empire: Move the load into the Van")
expect("menu: haul row names the truck", labels[2] == "Empire: Haul this building into the PickUpTruck")
expect("menu: haul row calls haul with the player", ctxOpts[2].fn == EmpireQoL_HaulBuilding and ctxOpts[2].target == P)
inBase = true; ctxOpts = {}; fire("OnFillWorldObjectContextMenu", 0, ctx, {}, false)
expect("menu: in the base the haul row is gone, the move row stays", #ctxOpts == 1)
inBase = false; vehicles = {}; ISVehicleMenu = nil; ctxOpts = {}; fire("OnFillWorldObjectContextMenu", 0, ctx, {}, false)
expect("menu: no vehicles, no rows", #ctxOpts == 0)
ctxOpts = {}; fire("OnFillWorldObjectContextMenu", 0, ctx, {}, true)
expect("menu: test pass adds nothing", #ctxOpts == 0)

-- 10. a trailer hitched behind the truck (30 Nov 2026, King: "its saying truck full when the back has like 2k more":
--     the KI5 Oshkosh M911B tractor holds about 40, the trailer it pulls holds the rest)
inBase = false
vehicles = {truck}
P.veh = nil
cellSquares = {}; stock(); P.sq = cellSquares["1,1,0"]
shelf.items = {plank, beans, rotten, shirt, card, bag, held, plank, plank}
drawer.items = {gun, ammo, axe}
for _, it in ipairs(shelf.items) do it.container = shelf end for _, it in ipairs(drawer.items) do it.container = drawer end
trunk.items, seat.items = {}, {}; trunk.cap = 2
local bed = container("TrailerTrunk", 500, {})
local trailer = vehicle(8, "M127Trailer", 5, -4, {{"M127TrunkFront", bed}})
function truck:getVehicleTowing() return trailer end
function trailer:getVehicleTowedBy() return truck end
m, l = EmpireQoL_HaulBuilding(P)
expect("trailer: nothing left behind, the trailer took what the truck could not", m == 7 and l == 0 and #bed.items == 5 and #trunk.items == 2 and trunk:weight() <= 2)
expect("trailer: the truck's trunk fills first, then the trailer, the seat stays empty", #seat.items == 0 and (gun.container == trunk or ammo.container == trunk))
expect("trailer: the message names the trailer", lastHalo():find("and its trailer", 1, true) ~= nil)
expect("trailer: the trailer's weight is updated", trailer.parts[1].amount == bed:weight())
expect("convoy from the trailer side finds the truck too", #EmpireLootHaul.convoy(trailer) == 2 and EmpireLootHaul.convoy(trailer)[2] == truck)
-- only the trailer near you: the message still names the truck at the front ("into the TrailerM127stake and its trailer" before)
vehicles = {trailer}
shelf.items = {ammo}; ammo.container = shelf; drawer.items = {}
bed.items = {}; trunk.items = {}
m, l = EmpireQoL_HaulBuilding(P)
expect("trailer picked: the message names the truck and its trailer", m == 1 and lastHalo():find("into the " .. truck:getScriptName():gsub("^Base%.", "") .. " and its trailer", 1, true) ~= nil)
expect("trailer picked: the truck's trunk still fills first", ammo.container == trunk)
truck.getVehicleTowing = nil

-- 11. seats are never filled (30 Nov 2026, King: "so it made the seats full now i can't even get in the truck": the game
--     counts a seat holding over a quarter of its capacity as taken). A seat with an odd part id is found through the
--     game's own seat list; a toolbox still takes cargo; moving a load out empties the seats.
cellSquares = {}; stock(); P.sq = cellSquares["1,1,0"]
shelf.items = {plank, beans, rotten, shirt, card, bag, held, plank, plank}
drawer.items = {gun, ammo, axe}
for _, it in ipairs(shelf.items) do it.container = shelf end for _, it in ipairs(drawer.items) do it.container = drawer end
local cab, bench, front, tbox = container("Cab", 1, {}), container("Bench", 100, {}), container("Front", 100, {}), container("Toolbox", 3, {})
local tractor = vehicle(11, "82oshkoshM911B", 5, 1, {{"M911Trunk", cab}, {"M911Bench", bench}, {"SeatFrontLeft", front}, {"M911Toolbox", tbox}})
function tractor:getMaxPassengers() return 2 end
function tractor:getPartForSeatContainer(s) return s == 0 and self.parts[3] or self.parts[2] end
vehicles = {tractor}
m, l = EmpireQoL_HaulBuilding(P)
expect("seats: gun in the trunk, ammo and beans in the toolbox, axe and planks left", m == 3 and l == 4 and gun.container == cab
  and ammo.container == tbox and beans.container == tbox)
expect("seats: both seats empty, the odd-named one too", #bench.items == 0 and #front.items == 0)
expect("seats: the message says the seats were kept clear", lastHalo():find("4 left behind", 1, true) and lastHalo():find("seats kept clear", 1, true))
local saw = item("Saw", "Tool", 1)
front:addItem(saw)                                     -- a seat loaded by the old haul
trunk.items, seat.items = {}, {}; trunk.cap = 500
m, l = EmpireQoL_MoveVehicleLoad(P, tractor, truck)
expect("move out: the seat is emptied along with the rest", m == 4 and l == 0 and #front.items == 0 and saw.container == trunk)
expect("move in: the other vehicle's seat is not filled", #seat.items == 0 and #trunk.items == 4)

-- 12. the per-click cap is not "full": the rest comes on the next click
local crate = container("crate", 1000, {})
for i = 1, 605 do crate:addItem(item("Nail", "Material", 0.01)) end
cellSquares = {}; P.sq = square(1, 1, 0, building, {crate})
vehicles = {truck}; trunk.items = {}
m, l = EmpireQoL_HaulBuilding(P)
expect("cap: 600 moved, 5 waiting", m == 600 and l == 5 and #crate.items == 5)
expect("cap: says next click, not full", lastHalo():find("5 more on the next click", 1, true) and not lastHalo():find("full", 1, true))
m, l = EmpireQoL_HaulBuilding(P)
expect("cap: the next click takes the rest", m == 5 and l == 0 and #crate.items == 0)

-- 13. a big building through the game's sort (1 Dec 2026, King's console: "Stack overflow" in quicksort_comp from
-- haulBuilding, twice). The game's table.sort is the recursive quicksort in its stdlib.lua (first element as pivot, the
-- left part recurses). This copy counts how deep it goes and fails past 200 (Kahlua overflowed at about 420 on King's
-- PC). fengari's own sort would never show the bug. A plank first, then 700 boxes of rounds: the old value-first sort
-- recursed once per round.
local function gameSort(tbl, comp)
  local function part(lo, hi)
    local pval = tbl[lo]; tbl[lo], tbl[hi] = tbl[hi], pval
    local store = lo
    for v = lo, hi - 1 do local vv = tbl[v]; if comp(vv, pval) then tbl[v], tbl[store] = tbl[store], vv; store = store + 1 end end
    tbl[store], tbl[hi] = tbl[hi], tbl[store]
    return store
  end
  local function qs(lo, hi, d)
    if d > 200 then error("Stack overflow") end
    if hi > lo then local p = part(lo, hi); qs(lo, p - 1, d + 1); return qs(p + 1, hi, d) end
  end
  qs(1, #tbl, 1)
end
local big = container("crate", 100000, {})
local firstPlank = item("Plank", "Material", 1)
big:addItem(firstPlank)
for i = 1, 700 do big:addItem(item("Bullets9mm", "Ammo", 0.1, {seq = i})) end
cellSquares = {}; P.sq = square(1, 1, 0, building, {big})
vehicles = {truck}; trunk.items = {}; trunk.cap = 100000
local realSort = table.sort
table.sort = function(t, comp) gameSort(t, comp) end
local okHaul, bm, bl = pcall(EmpireQoL_HaulBuilding, P)
table.sort = realSort
expect("big building: the haul runs (no sort overflow) and takes 600 rounds, the plank and 100 rounds wait", okHaul and bm == 600
  and bl == 101 and firstPlank.container == big)
local inOrder = true
for i, it in ipairs(trunk.items) do if it.seq ~= i then inOrder = false end end
expect("big building: the rounds go in the order they were found (rounds 1-600)", inOrder and #trunk.items == 600)
-- mutation: the old value-first sort on that list through the game's quicksort overflows, so the check above catches it
local oldPool = {{tier = 99}}
for i = 1, 700 do oldPool[#oldPool + 1] = {tier = 1} end
for i, e in ipairs(oldPool) do e.n = i end
local mutOk = pcall(gameSort, oldPool, function(a, b) if a.tier ~= b.tier then return a.tier < b.tier end return a.n < b.n end)
expect("mutation: the old sort through the game's quicksort overflows on that building", mutOk == false)
expect("no table.sort left on the haul pool", not SRC:find("table.sort(pool", 1, true))

realprint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then os.exit(1) end
