-- Mock test for the Storage overview (29 Nov 2026): EmpireSortAll_Overview.lua on top of the sorter's
-- EmpireSortAll.storage API (EmpireSortAll_Client.lua), plus the one-click fix for items with no box of their own.
-- The UI classes are small stand-ins written from the 42.22.2 vanilla ISUI sources; how the window LOOKS and whether
-- the picked box glows are judged in the game.
-- Run: node tests/chores/runner.js EmpireSortAll/42/media/lua/client/EmpireSortAll_Client.lua tests/chores/overview_test.lua \
--          EmpireSortAll/42/media/lua/client/EmpireSortAll_Overview.lua EmpireSortAll/42/media/lua/client/EmpireSortAll_Config.lua
local realPrint = print
math.atan2 = math.atan2 or function(y, x) return math.atan(y, x) end   -- Kahlua (5.1) has it; fengari (5.3) folded it into atan
print = function() end   -- the sorter prints a DIAG line per container per run

Events = setmetatable({}, {__index = function(t, name)
  local e = {Add = function() end}; rawset(t, name, e); return e end})
Keyboard = {KEY_NUMPAD3 = 51}
local NOW = 5000000
function getTimestampMs() return NOW end
local WORLD, mdStore
mdStore = {}
ModData = {getOrCreate = function(k) mdStore[k] = mdStore[k] or {}; return mdStore[k] end}
local function halo(_, msg) table.insert(WORLD.halos, msg) end
HaloTextHelper = {addTextWithArrow = halo, addGoodText = halo, addBadText = halo,
  getColorGreen = function() return 1 end, getColorRed = function() return 2 end, getColorWhite = function() return 3 end}
function getTextOrNull(k) if k == "IGUI_ContainerTitle_fridge" then return "Fridge" end return nil end

-- ---- world mocks (same as sorter_test.lua) ----
local function obj(p, kind)
  local o = {p = p, kind = kind}
  return setmetatable(o, {__index = function(_, k) return function(self, ...) local v = p[k]; if type(v) == "function" then return v(self, ...) end; return v end end})
end
function instanceof(o, cls) return o ~= nil and type(o) == "table" and rawget(o, "kind") == cls end
local CAT = {Hammer = "Tool", Screws = "Material", Nails = "Material", Book = "Literature", Apple = "Food"}
local function item(ft, o)
  o = o or {}
  local tp = (ft:gsub("^.-%.", ""))
  local cat = o.cat or CAT[tp]
  local p = {getFullType = ft, getType = tp, getName = tp, getDisplayCategory = cat, getActualWeight = o.w or 1,
    isFavorite = false, isEquipped = false, isRotten = false}
  return obj(p, cat == "Food" and "Food" or nil)
end
local function wOf(it) local w = it.p.getActualWeight; return type(w) == "number" and w or 1 end
local function cont(name, o)
  o = o or {}
  local c = {name = name, list = {}, cap = o.cap or 1000, ctype = o.ctype or "crate", allow = o.allow}
  local view = {size = function() return #c.list end, get = function(_, i) return c.list[i + 1] end,
    isEmpty = function() return #c.list == 0 end}
  function c:getItems() return view end
  function c:getCapacityWeight() local s = 0; for _, x in ipairs(c.list) do s = s + wOf(x) end return s end
  function c:getEffectiveCapacity() return c.cap end
  function c:getCapacity() return c.cap end
  function c:getType() return c.ctype end
  function c:getParent() return c.parentObj end
  function c:addItem(it) c.list[#c.list + 1] = it end
  function c:Remove(it) for i, x in ipairs(c.list) do if x == it then table.remove(c.list, i); return end end end
  function c:contains(it) for _, x in ipairs(c.list) do if x == it then return true end end return false end
  function c:isItemAllowed(it) if c.allow then return c.allow(it) end return true end
  function c:hasRoomFor(_, it) return c:getCapacityWeight() + wOf(it) <= c.cap + 0.001 end
  function c:setDrawDirty() end
  return c
end
local function fill(c, ft, n, o) for _ = 1, n or 1 do c:addItem(item(ft, o)) end end
local function count(c, ft) local n = 0; for _, x in ipairs(c.list) do if x.p.getFullType == ft then n = n + 1 end end return n end
local function list(t) return {size = function() return #t end, get = function(_, i) return t[i + 1] end} end
local function sqAt(x, y, z)
  z = z or 0
  local key = x .. "," .. y .. "," .. z
  if WORLD.squares[key] then return WORLD.squares[key] end
  local sq = {objs = {}, wobjs = {}}
  function sq:getX() return x end function sq:getY() return y end function sq:getZ() return z end
  function sq:getObjects() return list(sq.objs) end
  function sq:getWorldObjects() return list(sq.wobjs) end
  function sq:getRoom() return nil end
  function sq:AddWorldInventoryItem(it) sq.wobjs[#sq.wobjs + 1] = obj({getItem = it}); return it end
  function sq:transmitRemoveItemFromSquare(wo) for i, w in ipairs(sq.wobjs) do if w == wo then table.remove(sq.wobjs, i); return end end end
  WORLD.squares[key] = sq
  return sq
end
function getCell() return {getGridSquare = function(_, x, y, z) return WORLD.squares[x .. "," .. y .. "," .. z] end} end
-- furniture with one container; lit records the world highlight the window sets on the picked box
local function store(name, x, y, ctype, o)
  o = o or {}
  local c = cont(name, {cap = o.cap, ctype = ctype})
  local sq = sqAt(x, y, 0)
  local p = {getContainer = c, getContainerCount = 1, getContainerByIndex = c, getSquare = sq, getModData = {}}
  p.setHighlighted = function(self, on) rawset(self, "lit", on) end
  p.setHighlightColor = function(self, col) rawset(self, "litColor", col) end
  local ob = obj(p)
  c.parentObj = ob
  sq.objs[#sq.objs + 1] = ob
  if o.tag then
    mdStore.EmpireStorageTags = mdStore.EmpireStorageTags or {}
    mdStore.EmpireStorageTags[x .. "|" .. y .. "|0|" .. ctype] = o.tag
  end
  if o.primary then
    mdStore.EmpireStoragePrimary = mdStore.EmpireStoragePrimary or {}
    mdStore.EmpireStoragePrimary[x .. "|" .. y .. "|0|" .. ctype] = true
  end
  WORLD.named[name] = c
  return c
end
local function placedCan(x, y, cap)
  local c = cont("can", {cap = cap, ctype = "AmmoCan", allow = function(it) return it.p.getDisplayCategory == "Ammo" end})
  local canItem = obj({getType = "AmmoCan", getFullType = "Base.AmmoCan", getModData = {}, getInventory = c}, "InventoryContainer")
  sqAt(x, y, 0).wobjs[#sqAt(x, y, 0).wobjs + 1] = obj({getItem = canItem})
  function c:getContainingItem() return canItem end   -- as in the game: a placed can's inventory belongs to the item
  WORLD.named.can = c
  return c
end

local P = {}
function P:isDead() return false end
function P:getInventory() return WORLD.inv end
function P:getCurrentSquare() return WORLD.psq end
function P:getPrimaryHandItem() return nil end
function P:getSecondaryHandItem() return nil end
function P:getPlayerNum() return 0 end
function P:Say(s) table.insert(WORLD.says, s) end
function getSpecificPlayer() return P end

local function newWorld()
  NOW = NOW + 1000000
  WORLD = {squares = {}, named = {}, halos = {}, says = {}}
  mdStore = {}
  WORLD.psq = sqAt(11, 12, 0)
  WORLD.inv = cont("inv", {cap = 500, ctype = "inventory"})
  return WORLD
end
local function hasHalo(s) for _, m in ipairs(WORLD.halos) do if m:find(s, 1, true) then return true end end return false end

-- ---- UI stand-ins (method names and signatures from the 42.22.2 ISUI sources) ----
UIFont = {Small = "Small"}
function getTextManager() return {getFontHeight = function() return 14 end, MeasureStringX = function(_, f, t) return #tostring(t) * 7 end} end
function getPlayerScreenLeft() return 0 end function getPlayerScreenTop() return 0 end
function getPlayerScreenWidth() return 1920 end function getPlayerScreenHeight() return 1080 end
local GOOD = {r = 0, g = 1, b = 0}
function getCore() return {getScreenWidth = function() return 1920 end, getScreenHeight = function() return 1080 end,
  getGoodHighlitedColor = function() return GOOD end} end
local uiManager = {}
local function class(base)
  local c = {}; c.__index = c
  if base then setmetatable(c, {__index = base}) end
  function c:derive() return class(self) end
  return c
end
ISCollapsableWindow = class()
function ISCollapsableWindow:new(x, y, w, h)
  local o = {x = x, y = y, width = w, height = h, children = {}, visible = true}
  setmetatable(o, self); self.__index = self; return o end
function ISCollapsableWindow:initialise() self:createChildren() end
function ISCollapsableWindow:createChildren() end
function ISCollapsableWindow:titleBarHeight() return 16 end
function ISCollapsableWindow:addChild(c) self.children[#self.children + 1] = c end
function ISCollapsableWindow:setHeight(h) self.height = h end
function ISCollapsableWindow:setX(x) self.x = x end function ISCollapsableWindow:setY(y) self.y = y end
function ISCollapsableWindow:setResizable() end
function ISCollapsableWindow:bringToTop() end
function ISCollapsableWindow:setVisible(v) self.visible = v end
function ISCollapsableWindow:addToUIManager() uiManager[self] = true end
function ISCollapsableWindow:removeFromUIManager() uiManager[self] = nil end
ISLabel = class()
function ISLabel:new(x, y, h, name) return setmetatable({x = x, y = y, name = name}, self) end
function ISLabel:initialise() end function ISLabel:instantiate() end
function ISLabel:setName(n) self.name = n end
ISButton = class()
function ISButton:new(x, y, w, h, title, target, onclick) return setmetatable({x = x, y = y, width = w, title = title, target = target, onclick = onclick, enable = true}, self) end
function ISButton:initialise() end function ISButton:instantiate() end
function ISButton:setEnable(e) self.enable = e end
function ISButton:setTitle(t) self.title = t end
function ISButton:enableCancelColor() self.cancel = true end
for _, cls in ipairs({ISButton, ISLabel}) do
  function cls:setX(x) self.x = x end function cls:setY(y) self.y = y end
  function cls:setWidth(w) self.width = w end function cls:setVisible(v) self.visible = v end
end
function ISButton:setTooltip(t) self.tooltip = t end
local function click(b) assert(b.enable ~= false, "clicked a disabled button: " .. tostring(b.title)); b.onclick(b.target, b) end
ISScrollingListBox = class()
function ISScrollingListBox:new(x, y, w, h) return setmetatable({x = x, y = y, width = w, height = h, items = {}, count = 0, selected = 1, itemheight = 20,
  borderColor = {r = 1, g = 1, b = 1}, drawn = {}}, self) end
function ISScrollingListBox:initialise() end function ISScrollingListBox:instantiate() end
-- vanilla addItem: { text, item, tooltip, itemindex = count + 1, height }; .index is only set while rendering
function ISScrollingListBox:addItem(name, it) local i = {text = name, item = it, itemindex = self.count + 1, height = self.itemheight}
  self.items[#self.items + 1] = i; self.count = self.count + 1; return i end
function ISScrollingListBox:clear() self.items = {}; self.selected = 1; self.count = 0 end
function ISScrollingListBox:setOnMouseDownFunction(t, f) self.onmousedown = f; self.target = t end
function ISScrollingListBox:getYScroll() return 0 end function ISScrollingListBox:getWidth() return self.width end
function ISScrollingListBox:isMouseOver() return false end function ISScrollingListBox:isMouseOverScrollBar() return false end
function ISScrollingListBox:drawSelection() self.drawn[#self.drawn + 1] = "<selection>" end
function ISScrollingListBox:drawMouseOverHighlight() end function ISScrollingListBox:drawRectBorder() end
function ISScrollingListBox:drawRect() end
function ISScrollingListBox:drawText(t) self.drawn[#self.drawn + 1] = t end
local modals = {}
ISModalDialog = {new = function(_, x, y, w, h, text, yesno, target, cb)
  local m = {text = text, yesno = yesno, target = target, cb = cb}
  function m:initialise() end
  function m:addToUIManager() modals[#modals + 1] = self end
  return m end}
local function answer(m, yes) m.cb(m.target, {internal = yes and "YES" or "NO"}) end

-- ---- load in game order: Client < Config < Overview ----
EmpireSortAll = {}
assert(load(SRC, "EmpireSortAll_Client"))()
if type(SRC3) == "string" and #SRC3 > 0 then assert(load(SRC3, "EmpireSortAll_Config"))() end
assert(load(SRC2, "EmpireSortAll_Overview"))()
local S = EmpireSortAll.storage
local UI = EmpireStorageUI

local fails, n = 0, 0
local function expect(name, cond, detail)
  n = n + 1
  if cond then realPrint("PASS " .. name) else fails = fails + 1; realPrint("FAIL " .. name .. (detail and ("  -- " .. detail) or "")) end
end
local function sort(opts) return EmpireSortAll.run(P, opts) end
local function tagOf(c) local t = S.retag and nil; for k, v in pairs(mdStore.EmpireStorageTags or {}) do if k:find("|" .. c.ctype .. "$") and k:find("^" .. c.parentObj:getSquare():getX() .. "|" .. c.parentObj:getSquare():getY() .. "|") then return v end end return nil end
local function rowOf(win, c) for i, it in ipairs(win.list.items) do if it.item.c == c then return it.item, i end end end
local function pick(win, c) local row, i = rowOf(win, c); win.list.selected = i; win.list.onmousedown(win.list.target, row); return row end
local function btn(win, prefix) for _, b in ipairs(win.groupBtns) do if b.title:find(prefix, 1, true) then return b end end end

expect("the overview loads on top of the sorter: API, window class, menu entry points",
  S and S.list and S.retag and S.fixNoHome and UI and EmpireSortAll.openOverview and EmpireSortAll.askNoHome)

-- The base used below. Player at 11,12. Every box is tagged or cold, so carried Screws/Nails (Building materials since the 30 Nov split) have no home:
--   crate 11,13  tagged Medical, PRIMARY, empty   (nearest, but PRIMARY boxes are never retagged by the fix)
--   fridge 12,11 empty                            (never: fridges stay food-only)
--   can 13,12    placed ammo can                  (never: its home is automatic)
--   crate 10,10  tagged Tools, holds a hammer
--   shelves 15,12 tagged Books, empty             (the one the fix picks)
local function base()
  newWorld()
  local W = {}
  W.prim = store("prim", 11, 13, "crate", {tag = "Medical", primary = true})
  W.fridge = store("fridge", 12, 11, "fridge")
  W.can = placedCan(13, 12, 20)
  W.tools = store("tools", 10, 10, "crate", {tag = "Tools"})
  fill(W.tools, "Base.Hammer")
  W.shelf = store("shelf", 15, 12, "shelves", {tag = "Books"})
  return W
end

-- ===================== 1. words =====================
expect("where: tiles, compass direction and floor", S.whereText({dist = 4, dx = 4, dy = 0, z = 0}) == "4 tiles E, floor 0"
  and S.whereText({dist = 3, dx = 0, dy = -3, z = 1}) == "3 tiles N, floor 1"
  and S.whereText({dist = 1, dx = 1, dy = 1, z = 0}) == "1 tile SE, floor 0"
  and S.whereText({dist = 0.2, dx = 0, dy = 0, z = 0}) == "beside you, floor 0", S.whereText({dist = 1, dx = 1, dy = 1, z = 0}))
expect("fill: percent and weight", S.fillText({fill = 0.62, used = 31, cap = 50}) == "62%  (31/50)" and S.fillText({cap = 0}) == "no space")

-- ===================== 2. the window lists every box =====================
do
  local W = base()
  expect("opening the window from the Empire menu works", EmpireSortAll.openOverview(P) == true and UI.instance ~= nil)
  local win = UI.instance
  expect("one row per box, nearest first", #win.rows == 5 and win.rows[1].c == W.prim and win.rows[5].c == W.shelf,
    #win.rows .. " rows")
  local prim = rowOf(win, W.prim)
  expect("a PRIMARY box shows its tag and PRIMARY", prim.primary == true and prim.kind == "tagged" and prim.tagText == "Medical")
  local fr = rowOf(win, W.fridge)
  expect("a fridge says what it holds automatically, titled like vanilla", fr.kind == "fridge" and fr.title == "Fridge"
    and fr.tagText:find("fresh food", 1, true) ~= nil and fr.canTag == true)
  local can = rowOf(win, W.can)
  expect("a placed ammo can is listed but cannot be retagged", can.kind == "placed" and can.canTag == false)
  local tools = rowOf(win, W.tools)
  expect("fill and item count", tools.items == 1 and math.abs(tools.fill - 0.001) < 1e-9 and tools.title == "Crate")
  expect("summary line counts boxes, tags, PRIMARY and full ones", win.summary.name == "5 boxes: 3 tagged, 1 PRIMARY, 0 full", win.summary.name)
  expect("no sort yet: the no-home line says all is well and the fix button is off",
    win.noHomeLabel.name == "Last sort: every item had a box of its own." and win.fixBtn.enable == false)
  expect("nothing picked: every tag button is off", btn(win, "All weapons").enable == false and win.primaryBtn.enable == false and win.clearBtn.enable == false)
  -- every row draws without error and shows its words
  local ok = pcall(function() local y = 0; for _, it in ipairs(win.list.items) do it.index = it.itemindex; y = UI.drawRow(win.list, y, it, false) end end)
  local drawn = table.concat(win.list.drawn, "|")
  expect("rows draw: title, PRIMARY, tag, fill and where", ok and drawn:find("Crate   PRIMARY", 1, true) and drawn:find("Medical", 1, true)
    and drawn:find("Untagged", 1, true) == nil and drawn:find("tiles E, floor 0", 1, true) and drawn:find("%", 1, true), drawn)

  -- pick the Books shelf: it lights up in the world, buttons come on
  local row = pick(win, W.shelf)
  local shelfObj = W.shelf.parentObj
  expect("picking a row lights that box in the world with the vanilla highlight colour", rawget(shelfObj, "lit") == true and rawget(shelfObj, "litColor") == GOOD)
  expect("a tagged box: group buttons, PRIMARY and Clear are on", btn(win, "All weapons").enable and win.primaryBtn.enable and win.clearBtn.enable
    and win.primaryBtn.title == "PRIMARY: off (click: on)")
  click(btn(win, "All weapons"))
  local t = tagOf(W.shelf) or ""
  expect("All weapons adds the whole weapons group to the box", t:find("Books", 1, true) and t:find("Gun", 1, true) and t:find("Ammo", 1, true), t)
  expect("after a retag the same box stays picked and the button shows [x]", win.rows[win.list.selected] and win.rows[win.list.selected].c == W.shelf
    and btn(win, "All weapons").title == "[x] All weapons", tostring(win.list.selected))
  click(btn(win, "All weapons"))
  expect("a second click takes the group off again", tagOf(W.shelf) == "Books", tagOf(W.shelf))
  click(win.primaryBtn)
  local r2 = rowOf(win, W.shelf)
  expect("PRIMARY on, said in a halo", r2.primary == true and win.primaryBtn.title == "PRIMARY: on (click: off)" and hasHalo("PRIMARY: fills first"))
  click(win.primaryBtn)
  expect("PRIMARY off again", rowOf(win, W.shelf).primary == false)
  click(win.clearBtn)
  local r3 = rowOf(win, W.shelf)
  expect("Clear unlocks the box: it takes anything now, and Clear goes grey", tagOf(W.shelf) == nil and r3.kind == "general"
    and win.clearBtn.enable == false and hasHalo("Tag cleared"))
  expect("the summary follows", win.summary.name == "5 boxes: 2 tagged, 1 PRIMARY, 0 full", win.summary.name)
  pick(win, W.can)
  expect("picking the ammo can: no tag buttons", btn(win, "All weapons").enable == false and win.primaryBtn.enable == false)
  expect("picking another row turns the old glow off", rawget(shelfObj, "lit") == false)
  click(win.closeBtn)
  expect("Close removes the window and its glow", UI.instance == nil and uiManager[win] == nil)
end

-- ===================== 3. no home: the question after a sort, YES =====================
do
  local W = base()
  fill(WORLD.inv, "Base.Screws", 3); fill(WORLD.inv, "Base.Nails", 2); fill(WORLD.inv, "Base.Hammer")
  modals = {}
  sort()
  local nh = S.noHome()
  expect("the sort remembers what had no box of its own (Building, 5 items), not what did (Tools)",
    #nh == 1 and nh[1].cat == "Building" and nh[1].n == 5, #nh > 0 and (nh[1].cat .. "=" .. nh[1].n) or "none")
  expect("the hammer still went to the Tools crate", count(W.tools, "Base.Hammer") == 2)
  local m = modals[1]
  expect("a Yes/No question opens after the sort", #modals == 1 and m.yesno == true, #modals .. " dialogs")
  expect("it names the items and the box: the Books shelves 4 tiles away, and its old tag",
    m and m.text:find("5 items had no box of their own: Building materials", 1, true) and m.text:find("Shelves 4 tiles away (now tagged Books)", 1, true), m and m.text)
  expect("it never offers the fridge or the PRIMARY crate", m and m.target.box.c == W.shelf)
  answer(m, true)
  expect("Yes: the box is tagged for exactly those categories", tagOf(W.shelf) == "Building", tagOf(W.shelf))
  expect("Yes: the sort runs again and every screw and nail lands there", count(W.shelf, "Base.Screws") == 3 and count(W.shelf, "Base.Nails") == 2
    and count(WORLD.inv, "Base.Screws") == 0 and count(W.prim, "Base.Screws") == 0)
  expect("Yes: a halo says what was tagged", hasHalo("Tagged Shelves for Building materials"))
  expect("the second sort does not ask again, and nothing is homeless now", #modals == 1 and #S.noHome() == 0)
end

-- ===================== 4. No is remembered for that set =====================
do
  base()
  fill(WORLD.inv, "Base.Screws", 2)
  modals = {}
  sort()
  expect("asked once", #modals == 1)
  answer(modals[1], false)
  NOW = NOW + 1000000
  fill(WORLD.inv, "Base.Screws", 1)
  sort()
  expect("No: the next sort with the same homeless set does not ask again", #modals == 1, #modals .. " dialogs")
  NOW = NOW + 1000000
  fill(WORLD.inv, "Base.Screws", 1); fill(WORLD.inv, "Base.Apple", 1)
  sqAt(12, 11, 0).objs = {}   -- the fridge is gone: the apple has no home either now
  sort()
  local set = {}
  for _, e in ipairs(S.noHome()) do set[#set + 1] = e.cat end
  expect("a different set (now with food) is asked about again", #modals == 2 and #set == 2, table.concat(set, ",") .. "; " .. #modals .. " dialogs")
  if modals[2] then answer(modals[2], false) end   -- No again: that two-category set is now the one remembered
end

-- ===================== 5. no box to tag =====================
do
  local W = base()
  fill(W.shelf, "Base.Book")
  fill(WORLD.inv, "Base.Screws", 2)
  modals = {}
  sort()
  expect("every box holds something else: no question, a halo says so", #modals == 0 and hasHalo("no empty box in reach to tag"), #modals .. " dialogs; halos: " .. table.concat(WORLD.halos, " / ") .. (modals[1] and (" ; " .. modals[1].text) or ""))
  expect("and the fix refuses without tagging anything", select(2, S.fixNoHome(P)) == "nobox" and tagOf(W.shelf) == "Books")
end

-- ===================== 6. quiet sorts never ask =====================
do
  base()
  fill(WORLD.inv, "Base.Screws", 2)
  modals = {}
  sort({carriedOnly = true})
  sort({quiet = true})
  expect("the auto-chores sort (carriedOnly / quiet) never opens a question", #modals == 0)
end

-- ===================== 7. the window's own fix button =====================
do
  local W = base()
  fill(WORLD.inv, "Base.Nails", 3)
  modals = {}
  EmpireSortAll.openOverview(P)
  local win = UI.instance
  sort()
  expect("an open window shows the last sort's homeless items and turns the fix on",
    win.noHomeLabel.name == "Last sort: 3 items had no box of their own: Building materials" and win.fixBtn.enable == true, win.noHomeLabel.name)
  click(win.fixBtn)
  expect("the window's fix tags the Books shelves for Building materials and files the nails", tagOf(W.shelf) == "Building" and count(W.shelf, "Base.Nails") == 3)
  expect("the window refreshes: fix off, the shelf row reads Building materials", win.fixBtn.enable == false and rowOf(win, W.shelf).tagText == "Building materials")
  click(win.closeBtn)
end

-- ===================== 8. the category tree: a group row tags all, + opens its single kinds =====================
do
  local W = base()
  EmpireSortAll.openOverview(P)
  local win = UI.instance
  local h0 = win.height
  local weapons; for _, node in ipairs(win.tree) do if node.group[1] == "Weapons" then weapons = node end end
  expect("tree: each group is one row, its kinds hidden until opened", weapons ~= nil and weapons.leaves[1].visible == false
    and weapons.openBtn.title == "+")
  pick(win, W.shelf)
  click(weapons.openBtn)
  local magsLeaf; for _, lb in ipairs(weapons.leaves) do if lb.cat == "Mags" then magsLeaf = lb end end
  expect("tree: + opens the kinds (all visible, - to close) and the window grows", magsLeaf and magsLeaf.visible == true
    and weapons.openBtn.title == "-" and win.height > h0, tostring(win.height) .. " vs " .. tostring(h0))
  expect("tree: a kind shows whether the box holds it", magsLeaf.title == "[ ] Gun mags" and magsLeaf.enable == true, magsLeaf.title)
  click(magsLeaf)
  expect("tree: clicking a kind tags just that kind, the rest kept", tagOf(W.shelf) == "Books,Mags", tagOf(W.shelf))
  magsLeaf = nil; for _, node in ipairs(win.tree) do if node.group[1] == "Weapons" then weapons = node end end
  for _, lb in ipairs(weapons.leaves) do if lb.cat == "Mags" then magsLeaf = lb end end
  expect("tree: after the click the kind reads [x] and the group shows 1 of 8", magsLeaf.title == "[x] Gun mags"
    and weapons.btn.title == "[-] All weapons  (1 of 8)", weapons.btn.title)
  expect("tree: hovering the group lists its kinds, on and off", weapons.btn.tooltip and weapons.btn.tooltip:find("[x] Gun mags", 1, true)
    and weapons.btn.tooltip:find("[ ] Guns", 1, true), tostring(weapons.btn.tooltip))
  local food; for _, node in ipairs(win.tree) do if node.group[1] == "Food & drink" then food = node end end
  click(food.openBtn)
  expect("tree: opening another group closes the first", food.leaves[1].visible == true and magsLeaf.visible == false)
  click(food.openBtn)
  expect("tree: - closes it and the window shrinks back", food.leaves[1].visible == false and win.height == h0)
  click(magsLeaf.visible and magsLeaf or weapons.btn)
  click(win.closeBtn)
end

-- ===================== rowOf and sweepBox read as the list reads (2 Dec 2026) =====================
-- 54_CrewQoL's auto label now takes its boxes from the crew's base read and asks the sorter rowOf for each one inside
-- sweepBox, in place of a second sweep through Storage.list. Every box must read the same both ways: kind, label,
-- tags, whether it can be tagged (a placed ammo can: never), and lie inside the sweep box.
local function tagKey(t) local k = {}; for c in pairs(t or {}) do k[#k + 1] = c end; table.sort(k); return table.concat(k, ",") end
local function rowsAgree(St)
  base()
  local rows, box, bad = St.list(P), St.sweepBox(P), {}
  if #rows ~= 5 then bad[#bad + 1] = #rows .. " rows" end
  for _, r in ipairs(rows) do
    local q = St.rowOf(r.c, r.x, r.y, r.z)
    if not q then bad[#bad + 1] = r.c.name .. ": no row"
    elseif q.kind ~= r.kind or q.tagText ~= r.tagText or q.canTag ~= r.canTag or tagKey(q.tags) ~= tagKey(r.tags) then
      bad[#bad + 1] = r.c.name .. ": " .. tostring(q.kind) .. "/" .. tostring(q.tagText) .. "/" .. tostring(q.canTag)
        .. " vs " .. tostring(r.kind) .. "/" .. tostring(r.tagText) .. "/" .. tostring(r.canTag)
    end
    if not (box and r.x >= box[1] and r.x <= box[2] and r.y >= box[3] and r.y <= box[4] and r.z >= box[5] and r.z <= box[6]) then
      bad[#bad + 1] = r.c.name .. " outside the sweep box"
    end
  end
  return #bad == 0, table.concat(bad, "; ")
end
local agree, why = rowsAgree(S)
expect("rowOf reads every listed box as the list does (the placed ammo can: placed, cannot be tagged); all inside sweepBox",
  agree, why)
local MUTANTS_R = {
  {"a placed can taggable through rowOf", "tagText = tagText, tags = nil, canTag = not st.placedAmmo }", "tagText = tagText, tags = nil, canTag = true }"},
  {"rowOf blind to placed cans", "    if item ~= nil then\n        local t = \"\"", "    if false then\n        local t = \"\""},
}
for _, mu in ipairs(MUTANTS_R) do
  local a, b = SRC:find(mu[2], 1, true)
  if not a then expect("rowOf mutation '" .. mu[1] .. "' applies", false)
  else
    local okLoad = pcall(function() assert(load(SRC:sub(1, a - 1) .. mu[3] .. SRC:sub(b + 1), "EmpireSortAll_Client"))() end)
    local caught = okLoad and (rowsAgree(EmpireSortAll.storage) == false)
    expect("rowOf mutation '" .. mu[1] .. "' is caught", caught)
  end
end
assert(load(SRC, "EmpireSortAll_Client"))()
if type(SRC3) == "string" and #SRC3 > 0 then assert(load(SRC3, "EmpireSortAll_Config"))() end
assert(load(SRC2, "EmpireSortAll_Overview"))()

realPrint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then error(fails .. " checks failed") end
