-- Mock test for 64_HomeBags.lua (30 Nov 2026): what you take out of a kept bag goes back into it once you are done,
-- an ejected mag goes to the bag that holds that kind of mag, and the auto sort skips what is waiting to go back.
-- Run: node tests/chores/runner.js EmpireQoL/42/media/lua/client/64_HomeBags.lua tests/chores/homebags_test.lua
local handlers = {}
Events = setmetatable({}, {__index = function(t, name)
  local e = {Add = function(f) handlers[name] = handlers[name] or {}; table.insert(handlers[name], f) end, Remove = function() end}
  rawset(t, name, e); return e end})
local lines = {}
local realprint = print
function print(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end; lines[#lines + 1] = table.concat(t, " ") end
local n, fails = 0, 0
local function expect(name, c) n = n + 1; if c then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name) end end

local nowMs = 1000000
function getTimestampMs() return nowMs end
local mp = false
function isClient() return mp end
local halos = {}
HaloTextHelper = { addTextWithArrow = function(_, t) halos[#halos + 1] = t end, getColorGreen = function() end }
local dirty = 0
ISInventoryPage = { dirtyUI = function() dirty = dirty + 1 end }
local doing = false
ISTimedActionQueue = { isPlayerDoingAction = function() return doing end }
function instanceof(o, cls)
  if type(o) ~= "table" then return false end
  if cls == "InventoryContainer" then return o.inv ~= nil end
  if cls == "HandWeapon" then return o.gun == true end
  return false
end

-- containers and items
local L = {}; L.__index = L
function L:size() return #self.t end
function L:get(i) return self.t[i + 1] end
local nextId = 100
local function cont(name, cap)
  local c = { name = name, t = {}, cap = cap or 99, allow = true }
  function c:getItems() return setmetatable({ t = self.t }, L) end
  function c:Remove(it) for i, x in ipairs(self.t) do if x == it then table.remove(self.t, i); it.c = nil; return end end end
  function c:addItem(it) it.c = self; self.t[#self.t + 1] = it; return it end
  function c:hasRoomFor(_, it) return #self.t < self.cap end
  function c:isItemAllowed(it) return self.allow end
  function c:has(it) for _, x in ipairs(self.t) do if x == it then return true end end return false end
  return c
end
local function item(ft, name, o)
  nextId = nextId + 1
  local it = o or {}
  it.id, it.ft, it.name, it.slot = nextId, ft, name, -1
  function it:getID() return self.id end
  function it:getFullType() return self.ft end
  function it:getDisplayName() return self.name end
  function it:isEquipped() return self.eq == true end
  function it:isFavorite() return self.fav == true end
  function it:getAttachedSlot() return self.slot end
  function it:getContainer() return self.c end
  function it:getMaxAmmo() return self.maxAmmo or 0 end
  function it:getAmmoType() return self.ammo end
  return it
end
local function bag(name, keep, cap)
  local b = item("Base.Bag_" .. name, name)
  b.inv = cont(name, cap)
  b.md = keep and { empireKeepBag = true } or nil
  function b:getInventory() return self.inv end
  function b:hasModData() return self.md ~= nil end
  function b:getModData() self.md = self.md or {}; return self.md end
  return b
end
local function mag(ft) return item(ft, "Mag", { maxAmmo = 15, ammo = "Base.Bullets9mm" }) end

local main = cont("main")
local P = { hands = {} }
function P:getInventory() return main end
function P:getPrimaryHandItem() return self.hands[1] end
function P:getSecondaryHandItem() return self.hands[2] end
function P:isDead() return false end
function getSpecificPlayer() return P end

local toolBag = bag("Tool bag", true)
local magPouch = bag("Mag pouch", true)
local backpack = bag("Backpack", false)
local box = bag("Toolbox", true)   -- a kept bag inside the (not kept) backpack
main:addItem(toolBag); main:addItem(magPouch); main:addItem(backpack); backpack.inv:addItem(box)
local hammer = toolBag.inv:addItem(item("Base.Hammer", "Hammer"))
local saw = toolBag.inv:addItem(item("Base.Saw", "Saw"))
local clip1 = magPouch.inv:addItem(mag("Base.9mmClip"))
local wrench = box.inv:addItem(item("Base.Wrench", "Wrench"))
local loot = backpack.inv:addItem(item("Base.Screwdriver", "Screwdriver"))

-- the game's transfer action and action queue (30 Nov 2026: what you take out by hand stays out)
local actionQueue = {}
ISTimedActionQueue.getTimedActionQueue = function() return { queue = actionQueue } end
ISInventoryTransferAction = { Type = "ISInventoryTransferAction" }
ISInventoryTransferAction.__index = ISInventoryTransferAction
function ISInventoryTransferAction:perform() self.srcContainer:Remove(self.item); self.destContainer:addItem(self.item) end
local function transfer(it, from, to)
  return setmetatable({ character = P, item = it, srcContainer = from, destContainer = to, queueList = { { items = { it } } } },
    ISInventoryTransferAction)
end
local craftAction = { Type = "ISCraftAction" }

assert(load(SRC, "homebags"))()
local H = EmpireHomeBags
local function tick() nowMs = nowMs + 2500; for _, h in ipairs(handlers.OnTick or {}) do h() end end
local function move(it, to) it.c:Remove(it); to:addItem(it) end

tick()
expect("first look: everything stays where it is", toolBag.inv:has(hammer) and magPouch.inv:has(clip1) and backpack.inv:has(loot))
expect("items in kept bags are remembered (a kept bag inside a plain one too), loot in the plain backpack is not",
  H.memory() == 4)

-- the game moves the hammer into the main inventory for a craft
move(hammer, main); doing = true
tick(); tick()
expect("while a timed action runs the hammer is not touched", main:has(hammer))
expect("the auto sort skips it meanwhile", H.waiting(hammer) == true)
doing = false
tick()
expect("first idle look after the action: still loose (no fighting a quick swap)", main:has(hammer))
tick()
expect("second idle look: back in the Tool bag", toolBag.inv:has(hammer) and not main:has(hammer))
expect("one halo names the bag and the item", halos[#halos] == "Back in Tool bag: Hammer" and dirty == 1)
expect("back in its bag it is no longer waiting", H.waiting(hammer) == false)

-- in hand, worn, on the belt or a favourite: never pulled away
move(saw, main); P.hands[1] = saw
tick(); tick(); tick()
expect("a tool in your hand stays", main:has(saw))
P.hands[1] = nil; saw.slot = 2
tick(); tick()
expect("a tool on the belt / hotbar stays", main:has(saw))
saw.slot = -1; saw.fav = true
tick(); tick()
expect("a favourite stays", main:has(saw))
saw.fav = false; saw.eq = true
tick(); tick()
expect("an equipped item stays", main:has(saw))
saw.eq = false
tick(); tick()
expect("put away: back in the Tool bag", toolBag.inv:has(saw))

-- a magazine that comes out of the gun was never in the pouch: its type finds the pouch
local ejected = main:addItem(mag("Base.9mmClip"))
local otherMag = main:addItem(mag("Base.556Clip"))
tick(); tick()
expect("an ejected 9mm mag goes to the pouch that holds 9mm mags", magPouch.inv:has(ejected))
expect("a mag type no kept bag holds stays loose", main:has(otherMag) and H.waiting(otherMag) == false)

-- a tool from the kept toolbox nested in the backpack goes back there
move(wrench, main)
tick(); tick()
expect("a kept bag inside a plain backpack gets its wrench back", box.inv:has(wrench))

-- moved on purpose into a bag that is not kept: it forgets its home
move(hammer, backpack.inv)
tick()
move(hammer, main)
tick(); tick(); tick()
expect("a hammer you put in the plain backpack forgot the Tool bag", main:has(hammer) and H.waiting(hammer) == false)
move(hammer, toolBag.inv); tick()

-- a full bag: stays in your inventory, one console line, retried later
move(saw, main)
toolBag.inv.cap = #toolBag.inv.t
local before = #lines
tick(); tick(); tick(); tick()
local said = 0
for i = before + 1, #lines do if lines[i]:find("no room in Tool bag for Saw", 1, true) then said = said + 1 end end
expect("a full bag: the saw stays, one console line", main:has(saw) and said == 1)
toolBag.inv.cap = 99
tick()
expect("room again: it goes back", toolBag.inv:has(saw))

-- a pouch that refuses the item (isItemAllowed) keeps nothing it should not
magPouch.inv.allow = false
move(ejected, main)
tick(); tick()
expect("a pouch that does not allow it: the mag stays", main:has(ejected))
magPouch.inv.allow = true
tick()
expect("allowed again: back in the pouch", magPouch.inv:has(ejected))

-- the bag is not on you any more
move(hammer, main); main:Remove(toolBag)
tick(); tick()
expect("the Tool bag is off you: the hammer stays, not waiting", main:has(hammer) and H.waiting(hammer) == false)
main:addItem(toolBag)
tick(); tick()
expect("the bag is back on you: the hammer goes in", toolBag.inv:has(hammer))

-- the look runs every 2 s, not every frame
move(hammer, main)
nowMs = nowMs + 2500
for _ = 1, 50 do for _, h in ipairs(handlers.OnTick or {}) do h() end end
expect("50 frames inside 2 s are one look (the hammer is still loose)", main:has(hammer))
tick()
expect("the next look puts it back", toolBag.inv:has(hammer))

-- a failed add puts the item back in the main inventory, nothing is lost
local realAdd = toolBag.inv.addItem
toolBag.inv.addItem = function() error("boom") end
move(hammer, main)
tick(); tick()
expect("a failed add leaves the hammer in your inventory", main:has(hammer) and hammer.c == main)
toolBag.inv.addItem = realAdd
tick()

-- multiplayer: off
mp = true
move(hammer, main)
tick(); tick(); tick()
expect("multiplayer: nothing moves", main:has(hammer))
mp = false
tick(); tick()

-- what you take out yourself stays out (King: "so now i can't take the mag out if i want another gun")
expect("the transfer hook is in once", ISInventoryTransferAction.empireHomeBagsHooked == true and H.hookTransfer() == false)
local a1 = transfer(clip1, magPouch.inv, main); actionQueue = { a1 }
a1:perform(); actionQueue = {}
tick(); tick(); tick()
expect("a mag you drag out of the pouch yourself stays in your inventory", main:has(clip1) and H.waiting(clip1) == false)
local a2 = transfer(hammer, toolBag.inv, main); local a3 = transfer(saw, toolBag.inv, main); actionQueue = { a2, a3 }
a2:perform(); table.remove(actionQueue, 1); a3:perform(); actionQueue = {}
tick(); tick(); tick()
expect("two items dragged out in one go both stay out", main:has(hammer) and main:has(saw))
local a4 = transfer(wrench, box.inv, main); actionQueue = { a4, craftAction }
a4:perform(); actionQueue = {}
tick(); tick()
expect("a transfer the game queued for a craft still goes back after", box.inv:has(wrench))
local a5 = transfer(loot, backpack.inv, toolBag.inv); actionQueue = { a5 }
a5:perform(); actionQueue = {}; tick()
expect("dragging into a kept bag (not your main inventory) marks nothing: it lives there now", toolBag.inv:has(loot) and H.waiting(loot) == false)
move(hammer, toolBag.inv); tick()
move(hammer, main); tick(); tick()
expect("put back in its bag by hand, it is remembered again: the next game move out goes back", toolBag.inv:has(hammer))
local errQ = ISTimedActionQueue.getTimedActionQueue
ISTimedActionQueue.getTimedActionQueue = function() error("no queue") end
local a6 = transfer(saw, main, toolBag.inv); a6:perform(); tick()
local a7 = transfer(saw, toolBag.inv, main); a7:perform()
ISTimedActionQueue.getTimedActionQueue = errQ
tick(); tick()
expect("no readable action queue: the item is treated as moved by the game (goes back), no error", toolBag.inv:has(saw))

-- the auto sort hook in 13_AutoChores
expect("13_AutoChores asks EmpireHomeBags.waiting in the sort filter",
  SRC2 ~= nil and SRC2:find("EmpireHomeBags.waiting(it)", 1, true) ~= nil)

realprint(n .. " checks, " .. fails .. " failed")
if fails > 0 then error("homebags: " .. fails .. " failed") end
