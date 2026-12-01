-- Mock test for the build window's base boxes (1 Dec 2026): 44_CraftFromBase.lua with the real 31_BaseCache.lua.
-- King: "for base storage... why does it have to keep scanning? surely we can basically treat the whole base as one
-- and jsut take and do things right? does that make even crafting and building better?"
-- The build windows get only the base boxes holding something a build recipe can use; the craft windows keep them all;
-- a build or craft click that comes up short with the last index rebuilds it once, in one go, and fetches again.
-- Engine shapes: ScriptManager.getAllBuildableRecipes() -> CraftRecipe list; CraftRecipe getInputs / getToolBoth /
-- getToolRight / getToolLeft -> InputScript; InputScript.getPossibleInputItems() -> Item list (tags already resolved,
-- filled in OnPostWorldDictionaryInit); Item.getFullName(). Neat Building's createBuildIsoEntity(dontSetDrag) is called
-- with true by its "onUpdateContainers" listener (nb_buildingpanel.lua 42.22) and with nothing on a real start.
-- The base below is a stand-in for King's (~550 boxes, ~23,000 items, sorted by kind): 50 boxes of build materials and
-- tools, 40 mixed boxes holding one to three build items, 100 empty, 360 of everything else. The real split shows in
-- his console ("build window: N of M base boxes").
-- Run: node tests/chores/runner.js EmpireQoL/42/media/lua/client/44_CraftFromBase.lua tests/chores/buildpanel_test.lua EmpireQoL/42/media/lua/client/31_BaseCache.lua
local handlers = {}
Events = setmetatable({}, {__index = function(t, name)
  local e = {Add = function(f) handlers[name] = handlers[name] or {}; table.insert(handlers[name], f) end,
             Remove = function(f) local l = handlers[name] or {}; for i = #l, 1, -1 do if l[i] == f then table.remove(l, i) end end end}
  rawset(t, name, e); return e end})
local function fire(name, ...) local l = {}; for i, h in ipairs(handlers[name] or {}) do l[i] = h end; for _, h in ipairs(l) do h(...) end end

local lines = {}
local realprint = print
function print(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end; lines[#lines + 1] = table.concat(t, " ") end
local function logged(pat) for i = #lines, 1, -1 do if lines[i]:find(pat, 1, true) then return lines[i] end end return nil end
local n, fails = 0, 0
local function expect(name, c) n = n + 1; if c then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name) end end

local NOW = 7000000
function getTimestampMs() return NOW end
HaloTextHelper = {addTextWithArrow = function() end, getColorWhite = function() end, getColorGreen = function() end}
function instanceof(o, cls) return type(o) == "table" and o.kind == cls end

local AL = {}; AL.__index = AL
local function list(t) return setmetatable({ t = t or {} }, AL) end
function AL:size() return #self.t end
function AL:get(i) return self.t[i + 1] end
function AL:add(x) self.t[#self.t + 1] = x end
function AL:isEmpty() return #self.t == 0 end
ArrayList = { new = function() return list({}) end }

-- items and boxes
local Item = {}; Item.__index = Item
function Item:getFullType() return self.ft end
function Item:getType() return self.ft end
function Item:getDisplayName() return self.ft end
function Item:getCurrentUses() return 1 end
function Item:getContainer() return self.box end
local Box = {}; Box.__index = Box
function Box:getItems() return list(self.items) end
function Box:getParent() return self.parent end
function Box:add(ft, k) for _ = 1, k or 1 do self.items[#self.items + 1] = setmetatable({ ft = ft, box = self }, Item) end return self end
function Box:Remove(it) for i = #self.items, 1, -1 do if self.items[i] == it then table.remove(self.items, i); it.box = nil; return end end end
function Box:addItem(it) self.items[#self.items + 1] = it; it.box = self; return it end
function Box:getAllTypeRecurse(ft) local out = {}; for _, it in ipairs(self.items) do if it.ft == ft then out[#out + 1] = it end end; return list(out) end
local function newBox(parent) return setmetatable({ items = {}, parent = parent }, Box) end

-- world: one box per square
local squares = {}
local function key(x, y, z) return x .. "," .. y .. "," .. z end
local function place(x, y, z)
  local s = { x = x, y = y, z = z, objs = {} }
  function s:getX() return self.x end function s:getY() return self.y end function s:getZ() return self.z end
  function s:getObjects() return list(self.objs) end
  squares[key(x, y, z)] = s
  local o = { kind = "IsoObject", square = s }
  function o:getSquare() return self.square end
  function o:getContainerCount() return 1 end
  function o:getContainerByIndex() return self.box end
  function o:getContainer() return self.box end
  o.box = newBox(o)
  s.objs[#s.objs + 1] = o
  return o.box
end
function getCell() return { getGridSquare = function(_, x, y, z) return squares[key(x, y, z)] end, getDrag = function() return nil end } end

-- the player
local invBox = newBox(nil)
local P = { kind = "IsoGameCharacter", x = 15, y = 15, dead = false }
function P:getInventory() return invBox end
function P:getCurrentSquare() local me = self; return { getX = function() return me.x end, getY = function() return me.y end, getZ = function() return 0 end } end
function P:getSquare() return self:getCurrentSquare() end
function P:getX() return self.x end
function P:getY() return self.y end
function P:isDead() return self.dead end
function P:getPlayerNum() return 0 end
invBox.parent = P
function getSpecificPlayer() return P end

local BASE = { name = "Home", x1 = 0, x2 = 29, y1 = 0, y2 = 29, zmin = 0, zmax = 0 }
local inBase, near = true, false
EmpireBases = {
  FLOOR_SPREAD = 2, BASEMENT_REACH = 6, REACH = 40,
  activeBase = function() return inBase and BASE or nil end,
  nearBase = function() if inBase then return BASE, false end if near then return BASE, true end return nil end,
  scanBounds = function() if not inBase then return nil end return 0, 29, 0, 29, -6, 2, BASE end,
}

-- the game's build recipes (tags resolved the way InputScript.getPossibleInputItems hands them back)
local function input(types, amount, keep)
  local possible = {}
  for _, ft in ipairs(types) do possible[#possible + 1] = { getFullName = function() return ft end } end
  return { getPossibleInputItems = function() return list(possible) end, getIntAmount = function() return amount or 1 end,
           getAmount = function() return amount or 1 end, isKeep = function() return keep == true end,
           hasConsumeFromItem = function() return false end, hasCreateToItem = function() return false end,
           isAutomationOnly = function() return false end }
end
local HAMMER = { "Base.Hammer", "Base.HammerStone", "Base.BallPeenHammer", "Base.ClubHammer" }
local SAW = { "Base.Saw", "Base.GardenSaw" }
local function recipe(name, tool, inputs)
  return { getName = function() return name end, getToolBoth = function() return tool end,
           getToolRight = function() return nil end, getToolLeft = function() return nil end,
           getInputs = function() return list(inputs) end }
end
local FLOOR = recipe("Wooden Floor", nil, { input(HAMMER, 1, true), input({ "Base.Plank" }, 1), input({ "Base.Nails" }, 1) })
local RECIPES = {
  FLOOR,
  recipe("Wooden Wall", nil, { input(HAMMER, 1, true), input({ "Base.Plank" }, 3), input({ "Base.Nails" }, 3) }),
  recipe("Wooden Door", input(SAW, 1, true), { input({ "Base.Screwdriver" }, 1, true), input({ "Base.Plank" }, 4), input({ "Base.Nails" }, 4),
    input({ "Base.Hinge" }, 2), input({ "Base.Doorknob" }, 1) }),
  recipe("Metal Wall", input({ "Base.BlowTorch" }, 1, true), { input({ "Base.WeldingRods" }, 2), input({ "Base.SheetMetal", "Base.SmallSheetMetal" }, 2),
    input({ "Base.WeldingMask" }, 1, true) }),
  recipe("Metal Pipe Fence", input({ "Base.BlowTorch" }, 1, true), { input({ "Base.MetalPipe" }, 2), input({ "Base.ScrapMetal" }, 2) }),
  recipe("Brick Wall", input({ "Base.Trowel" }, 1, true), { input({ "Base.ClayBrick" }, 6), input({ "Base.BucketConcreteFull" }, 1) }),
  recipe("Log Wall", nil, { input({ "Base.Log" }, 4), input({ "Base.Rope", "Base.SheetRope", "Base.RippedSheets", "Base.Twine" }, 2) }),
  recipe("Stone Path", input({ "Base.Shovel", "Base.Shovel2", "Base.HandShovel" }, 1, true), { input({ "Base.Stone" }, 2), input({ "Base.Gravelbag", "Base.Sandbag" }, 1) }),
  recipe("Paint Wall", nil, { input({ "Base.Paintbrush" }, 1, true), input({ "Base.PaintWhite", "Base.PaintBlue" }, 1) }),
}
function getScriptManager() return { getAllBuildableRecipes = function() return list(RECIPES) end } end

-- windows
ISInventoryPaneContextMenu = { getContainers = function() return list({ invBox }) end }
ISBuildPanel = {
  updateContainers = function(self) self.conts = ISInventoryPaneContextMenu.getContainers(self.player) end,
  createBuildIsoEntity = function(self) self.conts = ISInventoryPaneContextMenu.getContainers(self.player) end,
}
ISHandCraftPanel = { updateContainers = function(self) self.conts = ISInventoryPaneContextMenu.getContainers(self.player) end }
local nbStarts = {}
NB_BuildingPanel = {
  updateContainers = function(self) self.logic:setContainers(ISInventoryPaneContextMenu.getContainers(self.player)) end,
  createBuildIsoEntity = function(self, dontSetDrag) nbStarts[#nbStarts + 1] = dontSetDrag == true end,
}
ISInventoryTransferAction = { perform = function() end }

-- 31 first (its OnGameStart wraps the transfer action), then 44
assert(load(SRC2, "31_BaseCache"))()
assert(load(SRC, "44_CraftFromBase"))()
fire("OnGameStart"); fire("OnTick")
local C = EmpireBaseCache
C.DEBUG = false
local function settle() local t = 0; while C.sweeping() and t < 10000 do fire("OnTick"); t = t + 1 end; return t end

-- King's base, as a stand-in (see the header)
local BUILD = {}
for _, r in ipairs(RECIPES) do
  local function add(i) if i then local l = i.getPossibleInputItems(); for k = 0, l:size() - 1 do BUILD[l:get(k).getFullName()] = true end end end
  add(r.getToolBoth())
  local ins = r.getInputs(); for k = 0, ins:size() - 1 do add(ins:get(k)) end
end
local OTHER = { "Base.CannedBeans", "Base.CannedCorn", "Base.TinnedSoup", "Base.Rice", "Base.Pasta", "Base.WaterBottle",
  "Base.Tshirt_DefaultTEXTURE", "Base.Trousers", "Base.Shoes_Black", "Base.Jacket_Padded", "Base.Socks_Ankle", "Base.Hat_Beany",
  "Base.Book", "Base.Magazine", "Base.Newspaper", "Base.Bandage", "Base.Pills", "Base.Disinfectant", "Base.Pistol", "Base.Shotgun",
  "Base.Bullets9mm", "Base.ShotgunShells", "Base.Pot", "Base.Pan", "Base.KitchenKnife", "Base.CarrotSeed", "Base.Battery",
  "Base.Radio", "Base.CarBattery1", "Base.Tire1" }
local slot = 0
local function nextBox() local x, y = slot % 30, math.floor(slot / 30); slot = slot + 1; return place(x, y, 0) end
local buildBoxesList, mixed = {}, {}
local function stock(spec) local b = nextBox(); for _, s in ipairs(spec) do b:add(s[1], s[2]) end; buildBoxesList[#buildBoxesList + 1] = b; return b end
for _ = 1, 15 do stock({ { "Base.Plank", 150 } }) end
for _ = 1, 6 do stock({ { "Base.Log", 40 } }) end
for _ = 1, 3 do stock({ { "Base.Nails", 600 } }) end
for _ = 1, 8 do stock({ { "Base.SheetMetal", 15 }, { "Base.SmallSheetMetal", 15 }, { "Base.MetalPipe", 10 }, { "Base.ScrapMetal", 15 }, { "Base.WeldingRods", 5 } }) end
for _ = 1, 6 do stock({ { "Base.ClayBrick", 40 }, { "Base.Stone", 25 }, { "Base.Gravelbag", 8 }, { "Base.Sandbag", 7 } }) end
for _ = 1, 6 do stock({ { "Base.Hammer", 6 }, { "Base.Saw", 5 }, { "Base.Screwdriver", 6 }, { "Base.BlowTorch", 3 }, { "Base.Trowel", 2 }, { "Base.Shovel", 3 } }) end
for _ = 1, 2 do stock({ { "Base.Hinge", 20 }, { "Base.Doorknob", 20 } }) end
for _ = 1, 2 do stock({ { "Base.Rope", 30 }, { "Base.Twine", 30 } }) end
for _ = 1, 2 do stock({ { "Base.PaintWhite", 15 }, { "Base.Paintbrush", 15 } }) end
local STRAY = { "Base.Hammer", "Base.RippedSheets", "Base.Rope", "Base.Screwdriver", "Base.Nails" }
for i = 1, 40 do
  local b = nextBox()
  for k = 1, 25 do b:add(OTHER[(i + k) % #OTHER + 1], 1) end
  for k = 1, (i % 3) + 1 do b:add(STRAY[(i + k) % #STRAY + 1], 1) end
  mixed[#mixed + 1] = b
end
for _ = 1, 100 do nextBox() end
for i = 1, 360 do local b = nextBox(); for k = 1, 45 do b:add(OTHER[(i * 7 + k) % #OTHER + 1], 1) end end

local function itemsIn(conts) local t = 0; for i = 0, conts:size() - 1 do t = t + #conts:get(i).items end; return t end
local function countIn(conts, ft) local t = 0; for i = 0, conts:size() - 1 do for _, it in ipairs(conts:get(i).items) do if it.ft == ft then t = t + 1 end end end; return t end
local function hasBox(conts, b) for i = 0, conts:size() - 1 do if conts:get(i) == b then return true end end; return false end

-- 1. the item set, once at game start
local setLine = logged("build window item set:")
expect("the build item set is read once at game start from the build recipes (" .. tostring(setLine) .. ")",
  setLine ~= nil and setLine:find("from " .. #RECIPES .. " build recipes", 1, true) ~= nil)

-- 2. the build window on King's base: before (every box) and after
C.get()   -- the first read builds the index in one go
local base = C.get()
local allBoxes, allItems = #base.containers, base.totalItems
local craft = { player = P }
ISHandCraftPanel.updateContainers(craft)
local bp = { player = P }
ISBuildPanel.updateContainers(bp)
local beforeBoxes, beforeItems = craft.conts:size() - 1, itemsIn(craft.conts) - #invBox.items
local afterBoxes, afterItems = bp.conts:size() - 1, itemsIn(bp.conts) - #invBox.items
realprint(string.format("MEASURE build window on a %d-box / %d-item base: before %d boxes / %d items read per refresh, after %d boxes / %d items",
  allBoxes, allItems, beforeBoxes, beforeItems, afterBoxes, afterItems))
expect("the stand-in base is King's size (~550 boxes, ~23,000 items)", allBoxes == 550 and allItems > 22000 and allItems < 24000)
expect("the craft window still gets every base box", beforeBoxes == 550)
expect("the build window gets only the boxes holding build items (90 of 550)", afterBoxes == 90 and afterItems < beforeItems / 3)
local same = true
for ft in pairs(BUILD) do if countIn(bp.conts, ft) ~= countIn(craft.conts, ft) then same = false; realprint("  short of " .. ft) end end
expect("every build item in the base is still in the build window, every last one", same)
local allMixed = true
for _, b in ipairs(mixed) do if not hasBox(bp.conts, b) then allMixed = false end end
expect("a kitchen box with one stray hammer is kept", allMixed)
expect("the console says how many boxes the build window got", logged("build window: 90 of 550 base boxes") ~= nil)
local nbp = { player = P, logic = { setContainers = function(self, l) self.l = l end } }
NB_BuildingPanel.updateContainers(nbp)
expect("the Neat build window gets the same short list", nbp.logic.l:size() - 1 == 90)

-- 3. a stale index: every box until the background rebuild catches up; then the box that got planks is in
local foodBox = nil
for i = 0, craft.conts:size() - 1 do local b = craft.conts:get(i); if b ~= invBox and #b.items > 0 and not hasBox(bp.conts, b) then foodBox = b; break end end
foodBox:add("Base.Plank", 2)
ISInventoryTransferAction.perform({ srcContainer = invBox, destContainer = foodBox, item = foodBox.items[#foodBox.items] })
ISBuildPanel.updateContainers(bp)
expect("right after planks go into a food box: the build window keeps every box (the index is behind)", bp.conts:size() - 1 == 550)
NOW = NOW + 3000
ISBuildPanel.updateContainers(bp)
expect("a refresh starts the background rebuild (no rebuild in one go)", C.sweeping() ~= nil)
settle()
ISBuildPanel.updateContainers(bp)
expect("once it swaps in: the short list again, with the food box that now holds planks", bp.conts:size() - 1 == 91 and hasBox(bp.conts, foodBox))

-- 4. outside the base within the reach: a box by you the index never saw is kept
inBase, near = false, true
P.x, P.y = 35, 15
local shed = place(36, 15, 0); shed:add("Base.CannedBeans", 3)
NOW = NOW + 61000
ISBuildPanel.updateContainers(bp)
expect("outside: a box beside you the index never swept stays in the build window", hasBox(bp.conts, shed))
inBase, near = true, false
P.x, P.y = 15, 15
NOW = NOW + 31000
C.get(); settle()

-- 5. a build click that comes up short: one rebuild in one go, then the fetch again
-- (a crate set down in the base since the last rebuild, nails put in it without a transfer the index saw)
local newCrate = place(20, 25, 0); newCrate:add("Base.Nails", 50)
for _, b in ipairs(buildBoxesList) do for i = #b.items, 1, -1 do if b.items[i].ft == "Base.Nails" then table.remove(b.items, i) end end end
for _, b in ipairs(mixed) do for i = #b.items, 1, -1 do if b.items[i].ft == "Base.Nails" then table.remove(b.items, i) end end end
NOW = NOW + 3000
local r5 = C._rebuilds
lines = {}
local got = EmpireQoL_FetchForRecipe(P, FLOOR, 1, nil, true)
local nails = 0; for _, it in ipairs(invBox.items) do if it.ft == "Base.Nails" then nails = nails + 1 end end
expect("short on nails with the last index: rebuilt once in one go", C._rebuilds == r5 + 1 and C.sweeping() == nil)
expect("... and the retry fetched the nails from the new crate", nails == 1 and got == 3 and #newCrate.items == 49)
expect("... and the console says so", logged("came up short with the last base index; rebuilt it and fetched 1 more") ~= nil)
expect("the fetch tells the index what it took instead of marking it stale", C.containersHolding(BUILD) ~= nil)
local idxAfter = C.peek()
expect("... the index is not stale after a fetch (no rebuild per placement)", C.sweeping() == nil and C.get() and C._rebuilds == r5 + 1)
expect("... and its plank count dropped by the one plank taken", idxAfter.byType["Base.Plank"].count == 15 * 150 + 2 - 1)
-- nothing left anywhere: the next clicks do not rebuild again
for i = #newCrate.items, 1, -1 do table.remove(newCrate.items, i) end
for i = #invBox.items, 1, -1 do table.remove(invBox.items, i) end
EmpireQoL_FetchForRecipe(P, FLOOR, 1, nil, true)
NOW = NOW + 3000
EmpireQoL_FetchForRecipe(P, FLOOR, 1, nil, true)
expect("no nails in the base at all: the next clicks do not rebuild again", C._rebuilds == r5 + 1)

-- 6. Neat Building: a real start may rebuild once; its listener's refreshes never do
C.invalidate(); NOW = NOW + 3000
local r6 = C._rebuilds
local nb = { player = P, logic = { getRecipe = function() return FLOOR end, setContainers = function() end } }
NB_BuildingPanel.createBuildIsoEntity(nb, true)
expect("listener refresh (dontSetDrag = true), short: no rebuild in one go", C._rebuilds == r6)
settle()
C.invalidate(); NOW = NOW + 3000
local r6b = C._rebuilds
NB_BuildingPanel.createBuildIsoEntity(nb)
expect("a real start, short with a stale index: one rebuild in one go", C._rebuilds == r6b + 1 and nbStarts[#nbStarts] == false)


-- 7. an excluded box (a Saw Planks production node full of planks) by you outside the base stays in the build window
-- (1 Dec 2026 review: the index marked it known before the exclusion test, so the filter dropped it, although the
-- quartermaster still fetches from it)
local node = place(29, 22, 0); node:add("Base.Plank", 60)
EmpireSortConfig = { isExcludedContainer = function(c) return c == node end }
C.invalidate(); NOW = NOW + 3000; C.get(); settle()
inBase, near = false, true
P.x, P.y = 35, 15
NOW = NOW + 61000
ISBuildPanel.updateContainers(bp)
expect("outside: a production node full of planks 6 tiles away stays in the build window", hasBox(bp.conts, node))
inBase, near = true, false
P.x, P.y = 15, 15
NOW = NOW + 31000
C.get(); settle()
ISBuildPanel.updateContainers(bp)
expect("inside: the node is not in the base list at all (excluded), the rest is the short list", not hasBox(bp.conts, node)
  and C.containersHolding(BUILD) ~= nil)
EmpireSortConfig = nil

-- 8. a box something filled without a transfer the index sees (a fallen survivor's kit going back into the nearest
-- base box: Remove + AddItem) is in the build window from the next refresh, with no rebuild (1 Dec 2026 review)
ISBuildPanel.updateContainers(bp)
local short8 = bp.conts:size() - 1
local kitBox = nil
for i = 0, craft.conts:size() - 1 do local b = craft.conts:get(i); if b ~= invBox and #b.items > 0 and not hasBox(bp.conts, b) then kitBox = b; break end end
local r8 = C._rebuilds
kitBox:add("Base.Hammer", 1); kitBox:add("Base.Nails", 20)
ISBuildPanel.updateContainers(bp)
expect("the box that got a hammer and nails is in the build window at once", kitBox ~= nil and hasBox(bp.conts, kitBox)
  and bp.conts:size() - 1 == short8 + 1)
expect("... with no rebuild of the index", C._rebuilds == r8)
ISBuildPanel.updateContainers(bp)
expect("... and stays on the next refresh", hasBox(bp.conts, kitBox) and bp.conts:size() - 1 == short8 + 1)

realprint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then error(fails .. " checks failed") end
