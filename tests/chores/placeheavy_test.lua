-- Mock test for 55_PlaceHeavy.lua (29 Nov 2026): furniture in a box, the truck or the floor goes into your inventory
-- with no weight test and the vanilla place cursor opens on it; "Put it back" returns it. Calls mocked with the names
-- vanilla uses (ISGrabItemAction:transferItem floor removal, ISMoveableContextMenu.openMovableCursor,
-- Moveable:getCustomNameFull / getWorldSprite, ItemContainer:AddItem / Remove / getItems / getCapacityWeight).
-- Run: node tests/chores/runner.js EmpireQoL/42/media/lua/client/55_PlaceHeavy.lua tests/chores/placeheavy_test.lua
local handlers = {}
Events = setmetatable({}, {__index = function(t, name)
  local e = {Add = function(f) handlers[name] = f end}; rawset(t, name, e); return e end})
local halos = {}
HaloTextHelper = {addTextWithArrow = function(_, m) halos[#halos + 1] = m end, getColorGreen = function() return 1 end}
local cursors = {}
-- vanilla's furniture rules constructor (ISMoveableSpriteProps.new reads these from the tile)
ISMoveableSpriteProps = {}
function ISMoveableSpriteProps.new(sprite)
  if sprite == "sink" then return {isMoveable = true, pickUpTool = "Plumbing", placeTool = "Plumbing", pickUpLevel = 3, canBreak = true, material = "Metal"} end
  if sprite == "chair" then return {isMoveable = true} end
  return {isMoveable = false, pickUpTool = "Crowbar"}
end
local internalCalls = 0
-- PlaceAnywhere's replacement (Workshop 3613917826): no nil check, throws on a missing square
function ISMoveableSpriteProps:canPlaceMoveableInternal(chr, sq, it) internalCalls = internalCalls + 1; return sq:has("IsTable") end
ISMoveableContextMenu = {openMovableCursor = function(item, p) cursors[#cursors + 1] = {item = item, p = p} end}
function instanceof(o, cls)
  if type(o) ~= "table" then return false end
  if cls == "InventoryItem" then return o.isItem == true end
  if cls == "Moveable" then return o.isMoveable == true end
  return false
end

local function jlist(t) return {size = function() return #t end, get = function(_, i) return t[i + 1] end} end
local function container(name, cap) local c = {name = name, items = {}, cap = cap or 50}
  function c:Remove(it) for i, x in ipairs(self.items) do if x == it then table.remove(self.items, i); it.cont = nil; return end end end
  function c:AddItem(it) if it.cont then it.cont:Remove(it) end; self.items[#self.items + 1] = it; it.cont = self; return it end
  function c:getItems() return jlist(self.items) end
  function c:getCapacityWeight() local w = 0; for _, x in ipairs(self.items) do w = w + x.w end; return w end
  function c:has(it) for _, x in ipairs(self.items) do if x == it then return true end end return false end
  return c end
local function item(name, w, moveable, full)
  local it = {isItem = true, isMoveable = moveable, name = name, w = w, full = full}
  function it:getContainer() return self.cont end
  function it:getWorldItem() return self.wi end
  function it:setWorldItem(x) self.wi = x end
  function it:getWorldSprite() return self.isMoveable and "appliances_refrigeration_01_42" or nil end
  function it:getCustomNameFull() return self.full or self.name end
  function it:getActualWeight() return self.w end
  function it:getDisplayName() return self.name end
  return it end

local inv = container("inventory")
local P = {}
function P:getInventory() return inv end
function getSpecificPlayer() return P end

assert(load(SRC, "placeheavy"))()
local n, fails = 0, 0
local function expect(name, c) n = n + 1; if c then print("PASS " .. name) else fails = fails + 1; print("FAIL " .. name) end end
local function menu(list)
  local ctx = {opts = {}}
  function ctx:addOption(label, target, fn, arg) self.opts[#self.opts + 1] = {label = label, target = target, fn = fn, arg = arg} end
  handlers.OnFillInventoryObjectContextMenu(0, ctx, list)
  return ctx.opts
end
local function click(o) return o.fn(o.target, o.arg) end

-- 1. one fridge in a crate, hands already full of gear (vanilla's transfer would refuse it)
local crate = container("crate")
inv:AddItem(item("gear", 45, false))
local fridge = crate:AddItem(item("Industrial Fridge", 48, true))
local o = menu({fridge})
expect("a fridge in a crate gets the option", #o == 1 and o[1].label == "Place it (ignore weight)")
click(o[1])
expect("the fridge is now in the inventory", inv:has(fridge) and not crate:has(fridge))
expect("the inventory went past 50, nothing refused it", inv:getCapacityWeight() > 50)
expect("vanilla's place cursor opened on the fridge", #cursors == 1 and cursors[1].item == fridge and cursors[1].p == P)

-- 2. now in the inventory: no second Place option (vanilla has its own), but Put it back is offered
o = menu({fridge})
expect("in the inventory it offers Put it back only", #o == 1 and o[1].label == "Put it back")
click(o[1])
expect("Put it back returns it to the crate", crate:has(fridge) and not inv:has(fridge))
expect("Put it back says so", halos[#halos] == "Put back 1 piece")
o = menu({fridge})
expect("back in the crate the Place option is there again", #o == 1 and o[1].label == "Place it (ignore weight)")

-- 3. not furniture: nothing offered
local axe = crate:AddItem(item("Axe", 3, false))
expect("an axe gets no option", #menu({axe}) == 0)

-- 4. a stack of three (the stack wrapper repeats its first item): all three come, counted once each
local truck = container("truck")
local f1, f2, f3 = truck:AddItem(item("Fridge", 40, true)), truck:AddItem(item("Fridge", 40, true)), truck:AddItem(item("Fridge", 40, true))
o = menu({{items = {f1, f1, f2, f3}}})
expect("a stack of three says Place 3", #o == 1 and o[1].label == "Place 3 (ignore weight)")
local moved = click(o[1])
expect("all three moved out of the truck", moved == 3 and inv:has(f1) and inv:has(f2) and inv:has(f3) and #truck.items == 0)
expect("the cursor opens on the first", cursors[#cursors].item == f1)
o = menu({{items = {f1, f1, f2, f3}}})
expect("Put 3 back offered", #o == 1 and o[1].label == "Put 3 back")
click(o[1])
expect("all three back in the truck", #truck.items == 3)

-- 5. a two-tile piece: the other half in the same box comes along, a different piece's half does not
local shelfBox = container("shelf box")
local half1 = shelfBox:AddItem(item("Big Fridge", 30, true, "Big Fridge (1/2)"))
local half2 = shelfBox:AddItem(item("Big Fridge", 30, true, "Big Fridge (2/2)"))
local other = shelfBox:AddItem(item("Shelf", 10, true, "Shelf (2/2)"))
o = menu({half1})
click(o[1])
expect("both halves of the two-tile piece moved", inv:has(half1) and inv:has(half2))
expect("another piece's half stayed", shelfBox:has(other))
expect("the cursor opens on the half clicked", cursors[#cursors].item == half1)

-- 6. on the floor: the world object is removed the vanilla way, and Put it back drops it on that square
local sqCalls = {}
local sq = {transmitRemoveItemFromSquare = function(_, w) sqCalls[#sqCalls + 1] = "transmit" end,
  AddWorldInventoryItem = function(_, it, x, y, z) sqCalls[#sqCalls + 1] = "drop"; it.wi = {} end}
local floor = container("floor")
local onFloor = floor:AddItem(item("Floor Fridge", 45, true))
local wi = {}
function wi:getSquare() return sq end
function wi:removeFromWorld() sqCalls[#sqCalls + 1] = "world" end
function wi:removeFromSquare() sqCalls[#sqCalls + 1] = "square" end
function wi:setSquare(s) sqCalls[#sqCalls + 1] = "nil-square" end
onFloor.wi = wi
o = menu({onFloor})
expect("a floor fridge gets the option", #o == 1 and o[1].label == "Place it (ignore weight)")
click(o[1])
expect("floor removal ran in vanilla order", table.concat(sqCalls, ",") == "transmit,world,square,nil-square")
expect("the floor fridge is in the inventory with no world item", inv:has(onFloor) and onFloor.wi == nil)
o = menu({onFloor})
click(o[1])
expect("Put it back drops it on the same square", sqCalls[#sqCalls] == "drop" and not inv:has(onFloor))

-- 7. no skill, no tools: the constructor clears the tool, skill level and break chance; scrap fields stay
local sink = ISMoveableSpriteProps.new("sink")
expect("a sink needs no pick-up or place tool", sink.pickUpTool == nil and sink.placeTool == nil)
expect("and no skill level, and cannot break on lift", sink.pickUpLevel == 0 and sink.canBreak == false)
expect("its scrap material is untouched", sink.material == "Metal")
local chair = ISMoveableSpriteProps.new("chair")
expect("a piece with no needs is left as it was", chair.isMoveable == true and chair.pickUpTool == nil and chair.canBreak == nil)
expect("a non-moveable keeps its fields", ISMoveableSpriteProps.new("wall").pickUpTool == "Crowbar")
EmpirePlaceHeavy.NO_REQUIREMENTS = false
expect("switched off, vanilla's needs come back", ISMoveableSpriteProps.new("sink").placeTool == "Plumbing")
EmpirePlaceHeavy.NO_REQUIREMENTS = true

-- 8. a two-tile piece whose second half hangs over a missing square: false, no error (PlaceAnywhere would throw)
local ok, r = pcall(ISMoveableSpriteProps.canPlaceMoveableInternal, {}, P, nil, {})
expect("a missing square answers false without an error", ok and r == false and internalCalls == 0)
local sqT = {has = function(_, k) return k == "IsTable" end}
ok, r = pcall(ISMoveableSpriteProps.canPlaceMoveableInternal, {}, P, sqT, {})
expect("a real square still goes to the original check", ok and r == true and internalCalls == 1)

print(string.format("%d checks, %d failed", n, fails))
if fails > 0 then os.exit(1) end
