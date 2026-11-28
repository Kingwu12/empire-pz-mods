-- Mock test for 37_DeleteItem.lua (29 Nov 2026): Delete takes off only the item itself and removes floor items from the world.
-- 42.22: getBodyLocation() returns an ItemBodyLocation object, so the old "bl ~= ''" guard stripped whatever was worn in
-- that slot when a SPARE of the same kind was deleted. Calls mocked with the signatures vanilla uses
-- (isEquippedClothing / removeWornItem: ISTradingUI, ISMakeUpUI; floor removal: ISGrabItemAction:transferItem).
-- Run: node tests/chores/runner.js EmpireQoL/42/media/lua/client/37_DeleteItem.lua tests/chores/deleteitem_test.lua
local handlers = {}
Events = setmetatable({}, {__index = function(t, name)
  local e = {Add = function(f) handlers[name] = f end}; rawset(t, name, e); return e end})
local halos = {}
HaloTextHelper = {addTextWithArrow = function(_, m) halos[#halos + 1] = m end, getColorRed = function() return 1 end}
function getCore() return {getScreenWidth = function() return 1920 end, getScreenHeight = function() return 1080 end} end
local modals = {}
ISModalDialog = {new = function(_, x, y, w, h, text, yesno, target, cb)
  local m = {text = text, target = target, cb = cb}
  function m:initialise() end function m:addToUIManager() modals[#modals + 1] = self end
  return m end}
function instanceof(o, cls) return type(o) == "table" and o.isItem == true and cls == "InventoryItem" end

local function container(name) local c = {name = name, items = {}}
  function c:Remove(it) for i, x in ipairs(self.items) do if x == it then table.remove(self.items, i); it.cont = nil; return end end end
  function c:add(it) self.items[#self.items + 1] = it; it.cont = self end
  return c end
local function item(name) local it = {isItem = true, name = name}
  function it:getContainer() return self.cont end
  function it:getBodyLocation() return {toString = function() return "Jacket" end} end   -- an object, never ""
  function it:getWorldItem() return self.wi end
  function it:setWorldItem(w) self.wi = w end
  return it end

local P = {worn = {}, hands = {}}
function P:getPrimaryHandItem() return self.hands[1] end
function P:getSecondaryHandItem() return self.hands[2] end
function P:setPrimaryHandItem(i) self.hands[1] = i end
function P:setSecondaryHandItem(i) self.hands[2] = i end
function P:isEquippedClothing(it) for _, w in ipairs(self.worn) do if w == it then return true end end return false end
function P:removeWornItem(it) for i, w in ipairs(self.worn) do if w == it then table.remove(self.worn, i); return end end end
function P:setWornItem(loc, it) if it == nil then self.worn = {} end end   -- the old call: clears the slot whatever is in it
function getSpecificPlayer() return P end

assert(load(SRC, "deleteitem"))()
local n, fails = 0, 0
local function expect(name, c) n = n + 1; if c then print("PASS " .. name) else fails = fails + 1; print("FAIL " .. name) end end
local function delete(list)
  local ctx = {opts = {}}
  function ctx:addOption(label, target, fn, arg) self.opts[#self.opts + 1] = {label = label, target = target, fn = fn, arg = arg} end
  handlers.OnFillInventoryObjectContextMenu(0, ctx, list)
  local o = ctx.opts[1]
  o.fn(o.target, o.arg)
  local m = modals[#modals]
  m.cb(m.target, {internal = "YES"})
  return o
end

-- 1. a spare jacket in the bag while a jacket is worn
local bag = container("bag")
local worn, spare = item("worn jacket"), item("spare jacket")
P.worn = {worn}
bag:add(spare)
local o = delete({spare})
expect("the menu says Delete", o.label == "Delete")
expect("the spare is gone from the bag", #bag.items == 0)
expect("the jacket he is wearing stays on", #P.worn == 1 and P.worn[1] == worn)

-- 2. deleting the worn jacket itself takes it off first
local inv = container("inv"); inv:add(worn)
delete({worn})
expect("deleting a worn item takes it off and removes it", #P.worn == 0 and #inv.items == 0)

-- 3. an item on the floor: removed from the square and the world, as ISGrabItemAction does
local floor = container("floor")
local rock = item("rock"); floor:add(rock)
local sq = {removed = {}}
function sq:transmitRemoveItemFromSquare(w) self.removed[#self.removed + 1] = w end
local wi = {sq = sq}
function wi:getSquare() return self.sq end
function wi:removeFromWorld() self.gone = true end
function wi:removeFromSquare() self.offSquare = true end
function wi:setSquare(s) self.sq = s end
rock.wi = wi
delete({rock})
expect("a floor item is removed from its square, the world and the floor list", sq.removed[1] == wi and wi.gone and wi.offSquare
  and wi.sq == nil and rock.wi == nil and #floor.items == 0)
expect("a halo counts what was deleted", halos[#halos] == "Deleted 1 item")

-- 4. a held item is let go first
local knife = item("knife"); inv:add(knife); P.hands[1] = knife
delete({knife})
expect("a held item leaves the hand and is deleted", P.hands[1] == nil and #inv.items == 0)

print(string.format("%d checks, %d failed", n, fails))
if fails > 0 then error(fails .. " checks failed") end
