-- Mock test for 52_BaseStorage.lua (29 Nov 2026): the Base storage window (search, take, drop) and its Numpad 2 route
-- through 19_FindItem.lua. Logic only: the UI classes are small stand-ins written from the 42.22.2 vanilla ISUI sources
-- (ISComboBox clear/addOption/select/getSelectedText, ISTextEntryBox focus/isFocused/onTextChange, ISScrollingListBox
-- addItem/clear/ensureVisible); how the window LOOKS is judged in the game. ItemContainer.Remove clears the item's
-- container, as the game jar does.
-- Run: node tests/chores/runner.js EmpireQoL/42/media/lua/client/52_BaseStorage.lua tests/chores/basestorage_test.lua \
--          EmpireQoL/42/media/lua/client/19_FindItem.lua
local handlers = {}
Events = setmetatable({}, {__index = function(t, name)
  local e = {Add = function(f) handlers[name] = handlers[name] or {}; table.insert(handlers[name], f) end,
             Remove = function(f) for i, h in ipairs(handlers[name] or {}) do if h == f then table.remove(handlers[name], i); return end end end}
  rawset(t, name, e); return e end})
local function fire(name, ...) for _, h in ipairs({table.unpack(handlers[name] or {})}) do h(...) end end
Keyboard = {KEY_NUMPAD2 = 80}
local NOW = 0
function getTimestampMs() return NOW end
local halos = {}
HaloTextHelper = {addTextWithArrow = function(_, m, _, _, col) halos[#halos + 1] = {msg = m, col = col} end,
  getColorRed = function() return "red" end, getColorGreen = function() return "green" end}
local function lastHalo() return halos[#halos] or {msg = "", col = nil} end
function getCore() return {getGoodHighlitedColor = function() return "green" end} end
function instanceof(o, cls) return type(o) == "table" and o.cls == cls end
function getPlayerLoot() return nil end
function getPlayerInventory() return nil end
function ZombRandFloat(a, b) return (a + b) / 2 end
local TEXT = {IGUI_ContainerTitle_crate = "Crate", IGUI_ContainerTitle_shelves = "Shelves", IGUI_ContainerTitle_fridge = "Fridge",
  IGUI_ItemCat_Food = "Food", IGUI_ItemCat_Material = "Material", IGUI_ItemCat_Tool = "Tool", IGUI_ItemCat_Junk = "Junk"}
function getTextOrNull(k) return TEXT[k] end
local box
ISTextBox = {new = function(_, x, y, w, h, text, def, target, cb) box = {cb = cb, target = target, entry = {}}
  function box:initialise() end function box:addToUIManager() end function box:setAlwaysOnTop() end
  return box end}

-- ---- items, boxes, the player ----
local function list(t) return {size = function() return #t end, get = function(_, i) return t[i + 1] end} end
local Item = {}; Item.__index = Item
function Item:getFullType() if self.broken then error("broken modded item") end return self.ft end
function Item:getName() return self.name end
function Item:getDisplayCategory() return self.cat end
function Item:getCategory() return "Item" end
function Item:isRotten() return self.rotten == true end
function Item:isFresh() return self.fresh == true end
function Item:getConditionMax() return self.cmax or 0 end
function Item:getCondition() return self.cond or 0 end
function Item:isFavorite() return self.fav == true end
local nextId = 0
local function item(ft, name, o) o = o or {}; o.ft = ft; o.name = name; nextId = nextId + 1; o.id = nextId; return setmetatable(o, Item) end
local function container(ctype, x, y, items)
  local c = {items = {}, ctype = ctype}
  local parent = {lit = false}
  function parent:getSquare() return {getX = function() return x end, getY = function() return y end} end
  function parent:setHighlightColor(col) self.color = col end
  function parent:setHighlighted(on) self.lit = on end
  c.parent = parent
  function c:getItems() return list(self.items) end
  function c:getType() return self.ctype end
  function c:getParent() return self.parent end
  function c:Remove(it) for i, v in ipairs(self.items) do if v == it then table.remove(self.items, i); it.container = nil; return end end end
  function c:addItem(it) if self.refuse then error("full") end self.items[#self.items + 1] = it; it.container = self; return it end
  for _, it in ipairs(items or {}) do c:addItem(it) end
  return c
end
local inv = container("none", 0, 0, {})
local weight, capacity = 10, 50
function inv:getCapacityWeight() return weight end
function inv:getEffectiveCapacity() return capacity end
local floor = {world = {}}
function floor:AddWorldInventoryItem(it, x, y, z) self.world[#self.world + 1] = it; it.onFloor = true; return it end
local P = {says = {}}
function P:getX() return 10 end function P:getY() return 10 end
function P:isDead() return false end
function P:getPlayerNum() return 0 end
function P:getInventory() return inv end
function P:getCurrentSquare() return floor end
function P:Say(s) self.says[#self.says + 1] = s end
function getSpecificPlayer() return P end
function getCell() return {getGridSquare = function() return nil end} end

-- the base: a crate 3 tiles away, shelves 8 away, a fridge 20 away
local plank = function() return item("Base.Plank", "Plank", {cat = "Material"}) end
local crate, shelves, fridge
local inBase, cacheGets, invalidated = true, {}, 0
local base = {name = "River Patrol"}
EmpireBases = {activeBase = function() return inBase and base or nil end}
EmpireBaseCache = {get = function(force) cacheGets[#cacheGets + 1] = force == true; if not inBase then return nil end
    return {base = base, containers = {crate, shelves, fridge}} end,
  invalidate = function() invalidated = invalidated + 1 end}
local held = {}
EmpireAutoChores = {hold = function(it) held[it] = true end, isFurniture = function(it) return it.cls == "Moveable" end}
local function stockBase()
  crate = container("crate", 13, 10, {plank(), plank(), plank(),
    item("Base.Axe", "Axe", {cat = "Tool", cmax = 10, cond = 3}), item("Base.Axe", "Axe", {cat = "Tool", cmax = 10, cond = 9})})
  shelves = container("shelves", 18, 10, {plank(), plank(),
    item("Moveables.furniture_bedding_01_1", "Bed (Double)", {cls = "Moveable", cat = "Furniture"})})
  fridge = container("fridge", 30, 10, {item("Base.Apple", "Apple", {cls = "Food", cat = "Food", rotten = true}),
    item("Base.Apple", "Apple", {cls = "Food", cat = "Food", fresh = true}),
    item("Base.Apple", "Apple", {cls = "Food", cat = "Food"})})
end

-- ---- UI class stand-ins (same as travelmenu_test.lua, plus ISComboBox) ----
UIFont = {Small = "Small"}
function getTextManager() return {getFontHeight = function() return 14 end, MeasureStringX = function(_, f, t) return #tostring(t) * 7 end} end
function getPlayerScreenLeft() return 0 end function getPlayerScreenTop() return 0 end
function getPlayerScreenWidth() return 1920 end function getPlayerScreenHeight() return 1080 end
local uiManager = {}
local function class(base)
  local c = {}; c.__index = c
  if base then setmetatable(c, {__index = base}) end
  function c:derive(name) return class(self) end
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
function ISCollapsableWindow:isVisible() return self.visible end
function ISCollapsableWindow:addToUIManager() uiManager[self] = true end
function ISCollapsableWindow:removeFromUIManager() uiManager[self] = nil end
ISLabel = class()
function ISLabel:new(x, y, h, name) return setmetatable({x = x, y = y, name = name}, self) end
function ISLabel:initialise() end function ISLabel:instantiate() end
function ISLabel:setName(n) self.name = n end
ISButton = class()
function ISButton:new(x, y, w, h, title, target, onclick) return setmetatable({x = x, y = y, width = w, title = title, target = target, onclick = onclick, enable = true, borderColor = {}}, self) end
function ISButton:initialise() end function ISButton:instantiate() end
function ISButton:setEnable(e) self.enable = e end
function ISButton:setTitle(t) self.title = t end
function ISButton:enableAcceptColor() end function ISButton:enableCancelColor() end
local function click(b) assert(b.enable ~= false, "clicked a disabled button: " .. tostring(b.title)); b.onclick(b.target, b) end
ISTextEntryBox = class()
function ISTextEntryBox:new(title, x, y, w, h) return setmetatable({text = title, x = x, y = y, width = w, focused = false}, self) end
function ISTextEntryBox:initialise() end function ISTextEntryBox:instantiate() end
function ISTextEntryBox:setOnlyNumbers() self.numbers = true end
function ISTextEntryBox:getText() return self.text end
function ISTextEntryBox:setText(t) self.text = t or "" end
function ISTextEntryBox:focus() self.focused = true end
function ISTextEntryBox:isFocused() return self.focused end
local function typeIn(e, t) e.text = t; if e.onTextChange then e:onTextChange() end end
ISScrollingListBox = class()
function ISScrollingListBox:new(x, y, w, h) return setmetatable({x = x, y = y, width = w, height = h, items = {}, count = 0, selected = 1, itemheight = 20,
  borderColor = {r = 1, g = 1, b = 1}, drawn = {}}, self) end
function ISScrollingListBox:initialise() end function ISScrollingListBox:instantiate() end
function ISScrollingListBox:addItem(name, item) local i = {text = name, item = item, height = self.itemheight}; self.items[#self.items + 1] = i; self.count = self.count + 1; return i end
function ISScrollingListBox:clear() self.items = {}; self.selected = 1; self.count = 0 end
function ISScrollingListBox:setOnMouseDownFunction(t, f) self.onmousedown = f; self.target = t end
function ISScrollingListBox:setOnMouseDoubleClick(t, f) self.onmousedblclick = f; self.target = t end
function ISScrollingListBox:ensureVisible(i) self.visibleAsked = i end
function ISScrollingListBox:getYScroll() return 0 end function ISScrollingListBox:getWidth() return self.width end
function ISScrollingListBox:isMouseOver() return false end function ISScrollingListBox:isMouseOverScrollBar() return false end
function ISScrollingListBox:drawSelection() end function ISScrollingListBox:drawMouseOverHighlight() end
function ISScrollingListBox:drawRectBorder() end
function ISScrollingListBox:drawText(t, x, y, r, g, b) self.drawn[#self.drawn + 1] = {t = t, r = r, g = g, b = b} end
ISComboBox = class()
function ISComboBox:new(x, y, w, h, target, onChange) return setmetatable({options = {}, selected = 0, target = target, onChange = onChange}, self) end
function ISComboBox:initialise() end
function ISComboBox:clear() self.options = {}; self.selected = 0 end
function ISComboBox:addOption(o) table.insert(self.options, o); if self.selected == 0 then self.selected = 1 end end
function ISComboBox:select(o) for i, v in ipairs(self.options) do if v == o then self.selected = i; return end end end
function ISComboBox:getOptionText(i) return self.options[i] end
function ISComboBox:getSelectedText() return self:getOptionText(self.selected) end
local function choose(combo, text) combo:select(text); combo.onChange(combo.target, combo) end

-- ---- load: Find item first, as the game does (19 before 52) ----
local lines = {}
local realprint = print
function print(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end; lines[#lines + 1] = table.concat(t, " ") end
assert(load(SRC2, "19_FindItem"))()
assert(load(SRC, "52_BaseStorage"))()
local S, UI = EmpireBaseStorage, EmpireBaseStorageUI
local n, fails = 0, 0
local function expect(name, c) n = n + 1; if c then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name) end end
local function names(win) local t = {} for _, it in ipairs(win.list.items) do t[#t + 1] = it.item.name .. ":" .. it.item.count end return table.concat(t, ",") end
local function picked(win) return win:picked() end
local function pick(win, nm) for i, it in ipairs(win.list.items) do if it.item.name == nm then win.list.selected = i; win.list.onmousedown(win.list.target, it.item); return it.item end end error("no row " .. nm) end
local function reset()
  stockBase(); inv.items = {}; floor.world = {}; held = {}; halos = {}; box = nil; cacheGets = {}; invalidated = 0
  inBase = true; weight, capacity = 10, 50; inv.refuse = nil
  if UI.instance then UI.instance:close() end
end

-- 1. outside a base: Numpad 2 is still the find prompt, the window does not open -------------------------------------
reset(); inBase = false
fire("OnKeyPressed", 80)
expect("outside a base Numpad 2 opens the find prompt", box ~= nil and UI.instance == nil)
expect("opening from the menu outside a base says why", S.open(P) == false and lastHalo().msg:find("tiles of your base to open", 1, true) ~= nil)

-- 2. in the base: Numpad 2 opens the window with everything listed --------------------------------------------------
reset()
fire("OnKeyPressed", 80)
local win = UI.instance
expect("in the base Numpad 2 opens the window, not the prompt", win ~= nil and win:isVisible() and uiManager[win] and box == nil)
expect("the search box has the focus, so you can type at once", win.search.focused == true)
expect("status names the base and the totals", win.status.name == "River Patrol: 11 items, 4 kinds, in 3 boxes")
expect("one row per kind, A-Z", names(win) == "Apple:3,Axe:2,Bed (Double):1,Plank:5")
expect("the top row is picked so Take works straight away", picked(win) and picked(win).name == "Apple" and win.takeBtn.enable)
local pl = win.data.byFt["Base.Plank"]
expect("a row lists its boxes nearest first", pl.whereText == "Crate 3, Shelves 2" and math.floor(pl.nearest + 0.5) == 3)
expect("kinds: All kinds, Furniture first, then A-Z", table.concat(win.kind.options, ",") == "All kinds,Furniture,Food,Material,Tool")
expect("a furniture row is drawn gold", (function()
  win.list.drawn = {}
  for i, it in ipairs(win.list.items) do it.index = i end
  UI.drawRow(win.list, 0, win.list.items[3], false)
  local d = win.list.drawn[1]; return d.t == "Bed (Double)" and d.b < 1 end)())
expect("Take all says how many", win.takeAllBtn.title == "Take all 3")

-- 3. search and filters ------------------------------------------------------------------------------------------------
typeIn(win.search, "pla")
expect("typing filters as you type", names(win) == "Plank:5" and picked(win).name == "Plank")
typeIn(win.search, "double bed")
expect("every word must match, any order (like Find item)", names(win) == "Bed (Double):1")
typeIn(win.search, "furniture_bedding")
expect("the item type matches too", names(win) == "Bed (Double):1")
typeIn(win.search, "zzz")
expect("no match: empty list, take buttons off", #win.list.items == 0 and win.takeBtn.enable == false and win.dropAllBtn.enable == false)
typeIn(win.search, "")
choose(win.kind, "Furniture")
expect("kind filter: Furniture only", names(win) == "Bed (Double):1")
choose(win.kind, "All kinds")
click(win.sortBtn)
expect("sort: most first", names(win) == "Plank:5,Apple:3,Axe:2,Bed (Double):1" and win.sortBtn.title == "Sort: most first")
click(win.sortBtn)

-- 4. take to the inventory: nearest box first, held, cache told -------------------------------------------------------
pick(win, "Plank")
win.qty:setText("4")
click(win.takeBtn)
expect("took 4 planks into the inventory", #inv.items == 4 and inv.items[1].ft == "Base.Plank")
expect("the nearest box is emptied first", #crate.items == 2 and #shelves.items == 2)
expect("each taken item has the inventory as its container", inv.items[4].container == inv)
expect("taken items are held (the auto-sort leaves them on you)", held[inv.items[1]] and held[inv.items[4]])
expect("the base cache is told", invalidated == 1)
expect("the row recounts from its boxes", pl.count == 1 and pl.whereText == "Shelves 1" and names(win):find("Plank:1", 1, true))
expect("the pick stays on Plank", picked(win) == pl)
expect("halo says what you took", lastHalo().msg == "Took 4 Plank" and lastHalo().col == "green")
expect("one console line", lines[#lines]:find("took 4/4 Base.Plank", 1, true) ~= nil)

-- 5. best first: fresh food, rotten last; the axe in the best condition --------------------------------------------------
pick(win, "Apple"); win.qty:setText("1"); click(win.takeBtn)
expect("one apple: the fresh one", inv.items[#inv.items].fresh == true)
click(win.takeBtn)
expect("next apple: the stale one, the rotten one stays", inv.items[#inv.items].rotten ~= true and #fridge.items == 1 and fridge.items[1].rotten)
pick(win, "Axe"); click(win.takeBtn)
expect("one axe: the 9/10 one", inv.items[#inv.items].cond == 9)

-- 6. drop at my feet: furniture lands on the floor, not held -------------------------------------------------------------
local bedsBefore = #shelves.items
pick(win, "Bed (Double)"); click(win.dropBtn)
expect("the bed is on the floor at your feet", #floor.world == 1 and floor.world[1].name == "Bed (Double)" and floor.world[1].onFloor)
expect("it left its box", #shelves.items == bedsBefore - 1)
expect("a dropped item is not held", not held[floor.world[1]])
expect("an emptied row leaves the list and the top row is picked", not names(win):find("Bed", 1, true) and picked(win) ~= nil)
expect("halo says dropped", lastHalo().msg == "Dropped 1 Bed (Double) at your feet")

-- 7. take all, drop all, double-click ------------------------------------------------------------------------------------
reset(); S.open(P); win = UI.instance
pick(win, "Plank"); click(win.dropAllBtn)
expect("Drop all puts every plank on the floor", #floor.world == 5 and not names(win):find("Plank", 1, true))
pick(win, "Axe"); win.qty:setText("1"); win.list.onmousedblclick(win.list.target, picked(win))
expect("double-click takes the How many amount", #inv.items == 1 and inv.items[1].ft == "Base.Axe")
pick(win, "Apple"); click(win.takeAllBtn)
expect("Take all takes the rotten one too", #inv.items == 4 and #fridge.items == 0)
win.qty:setText("0")
expect("How many below 1 counts as 1", win:qtyWanted() == 1)

-- 8. a failed add puts the item back; overloaded warns ---------------------------------------------------------------------
reset(); S.open(P); win = UI.instance
inv.refuse = true
pick(win, "Plank"); win.qty:setText("1"); click(win.takeBtn)
expect("inventory refused: nothing moved, the plank is back in a box", #inv.items == 0 and #crate.items + #shelves.items == 8)
expect("halo says so in red", lastHalo().col == "red")
inv.refuse = nil; weight, capacity = 60, 50
click(win.takeBtn)
expect("overloaded after a take: halo warns in red", lastHalo().msg:find("carrying too much", 1, true) and lastHalo().col == "red")

-- 9. Light the boxes (Find item's glow) -------------------------------------------------------------------------------------
reset(); S.open(P); win = UI.instance
pick(win, "Plank"); click(win.lightBtn)
expect("the boxes holding it light up", crate.parent.lit and shelves.parent.lit and not fridge.parent.lit)
expect("halo says how many", lastHalo().msg:find("Lit 2 boxes holding Plank", 1, true) ~= nil)
expect("the glow clears itself after 30s", (function() NOW = NOW + 31000; fire("OnTick"); return not crate.parent.lit end)())

-- 10. Numpad 2 while the window is open ---------------------------------------------------------------------------------------
win.search.focused = true
fire("OnKeyPressed", 80)
expect("typing in the search box: Numpad 2 does not close it", win:isVisible() and box == nil)
win.search.focused = false
fire("OnKeyPressed", 80)
expect("Numpad 2 again closes it", not win:isVisible() and UI.instance == nil and not uiManager[win])

-- 11. refresh and broken items ----------------------------------------------------------------------------------------------
reset(); S.open(P); win = UI.instance
cacheGets = {}
crate:addItem(plank())
click(win.refreshBtn)
expect("Refresh forces a fresh base read and shows the new plank", cacheGets[1] == true and win.data.byFt["Base.Plank"].count == 6)
reset()
shelves.items[1].broken = true
S.open(P); win = UI.instance
expect("a box with a broken modded item is skipped, the rest still listed",
  win.data.byFt["Base.Apple"].count == 3 and win.data.byFt["Base.Axe"].count == 2)

-- 12. leaving the base with the window open ---------------------------------------------------------------------------------
reset(); S.open(P); win = UI.instance
inBase = false
click(win.refreshBtn)
expect("refresh outside the base: says so, list empty", win.status.name:find("Stand inside your base", 1, true) and #win.list.items == 0
  and win.takeBtn.enable == false)

-- 13. Delete (press twice, worst first) and Clear out all junk ----------------------------------------------------------
reset()
local can = function(o) return item("Base.TinCanEmpty", "Empty Tin Can", o or {cat = "Junk"}) end
crate:addItem(can()); crate:addItem(can()); shelves:addItem(can()); shelves:addItem(can({cat = "Junk", fav = true}))
local bagFull = item("Base.Bag_Junk", "Junk Bag", {cat = "Junk", cls = "InventoryContainer"})
bagFull.getInventory = function() return {getItems = function() return list({plank()}) end} end
crate:addItem(bagFull)
S.open(P); win = UI.instance
expect("junk button counts the junk", win.junkBtn.enable and win.junkBtn.title == "Clear out all junk (5)")
pick(win, "Axe"); win.qty:setText("1"); win:updateButtons()
expect("Delete names how many and worst first", win.delBtn.title == "Delete 1 (worst first)")
halos = {}
click(win.delBtn)
expect("first press only asks, nothing deleted", win.data.byFt["Base.Axe"].count == 2 and lastHalo().msg:find("Press again", 1, true)
  and win.delBtn.title == "Press again: delete 1")
click(win.delBtn)
expect("second press deletes the worst axe (3/10), the 9/10 stays", #crate.items == 7 and win.data.byFt["Base.Axe"].count == 1
  and (function() for _, it in ipairs(crate.items) do if it.ft == "Base.Axe" then return it.cond == 9 end end end)())
expect("delete tells the cache and says so", invalidated >= 1 and lastHalo().msg == "Deleted 1 Axe" and lines[#lines]:find("deleted 1/1 Base.Axe", 1, true))
pick(win, "Apple"); win.qty:setText("1"); click(win.delBtn)
NOW = NOW + 5000
click(win.delBtn)
expect("a second press after 4 s only asks again", win.data.byFt["Base.Apple"].count == 3 and lastHalo().msg:find("Press again", 1, true))
click(win.delBtn)
expect("deleting one apple takes the rotten one", #fridge.items == 2 and not fridge.items[1].rotten and not fridge.items[2].rotten)
pick(win, "Apple"); click(win.delBtn); pick(win, "Plank")
expect("picking another row disarms Delete", win.delBtn.title == "Delete 1 (worst first)" and win.armed == nil)
click(win.junkBtn)
expect("Clear out junk asks first and names what goes", win.data.byFt["Base.TinCanEmpty"].count == 4
  and lastHalo().msg:find("Delete 5 junk items (Empty Tin Can, Junk Bag)", 1, true))
click(win.junkBtn)
local cans, bags = 0, 0
for _, c in ipairs({crate, shelves}) do for _, it in ipairs(c.items) do
  if it.ft == "Base.TinCanEmpty" then cans = cans + 1 end; if it.ft == "Base.Bag_Junk" then bags = bags + 1 end end end
expect("junk gone except the favourite can and the bag with something inside", cans == 1 and bags == 1)
expect("planks, food and tools untouched", win.data.byFt["Base.Plank"].count == 5 and win.data.byFt["Base.Apple"].count == 2)
expect("junk halo and console line", lastHalo().msg == "Cleared out 3 junk items (1 kinds)" and lines[#lines]:find("cleared out 3 junk items", 1, true))
expect("furniture is never junk", not win.data.byFt["Moveables.furniture_bedding_01_1"].junk)

-- 20. TAKING FROM A BIG PILE (30 Nov 2026, King: "i can't even take planck"). The game's table.sort is the recursive
-- quicksort in its stdlib.lua (first element as pivot, the left part recurses). This copy of it counts how deep it goes
-- and fails past 200 (Kahlua overflowed at about 420 on King's PC). fengari's own sort would never show the bug.
local function gameSort(tbl, comp)
  local deepest = 0
  local function part(l, r)
    local pval = tbl[l]; tbl[l], tbl[r] = tbl[r], pval
    local store = l
    for v = l, r - 1 do local vv = tbl[v]; if comp(vv, pval) then tbl[v], tbl[store] = tbl[store], vv; store = store + 1 end end
    tbl[store], tbl[r] = tbl[r], tbl[store]
    return store
  end
  local function qs(l, r, d)
    if d > deepest then deepest = d end
    if d > 200 then error("Stack overflow") end
    if r > l then local p = part(l, r); qs(l, p - 1, d + 1); return qs(p + 1, r, d) end
  end
  qs(1, #tbl, 1)
  return deepest
end
local realSort = table.sort
local pile = {}
for i = 1, 3000 do pile[#pile + 1] = item("Base.Plank", "Plank", {cat = "Material", cmax = 10, cond = (i % 7 == 0) and 9 or 10}) end
local bigCrate = container("crate", 12, 10, pile)
table.sort = function(t, comp) gameSort(t, comp) end
local row = {ft = "Base.Plank", where = {{c = bigCrate, d = 2, n = 3000}}}
reset(); inBase = true
local okTake, got = pcall(S.move, P, row, 1, false)
table.sort = realSort
expect("taking 1 of 3000 planks works (no sort overflow)", okTake and got == 1 and #inv.items == 1 and inv.items[1].cond == 10
  and #bigCrate.items == 2999)
-- mutation: the same best-first list through the game's sort overflows, so the check above would catch the old code
local cands = {}
for i, it in ipairs(bigCrate.items) do cands[#cands + 1] = {q = it.cond / it.cmax, i = i} end
local mutOk = pcall(gameSort, cands, function(a, b) if a.q ~= b.q then return a.q > b.q end return a.i < b.i end)
expect("mutation: that list through the game's quicksort overflows", mutOk == false)
expect("no sort in the window goes through the game's table.sort (A-Z, most first, boxes, junk all use msort)",
  SRC:find("table.sort(", 1, true) == nil)

-- 21. REACH (30 Nov 2026, King: "im building external walls... extend the base storage range thing"): within
-- EmpireBases.REACH tiles outside the base the window opens and takes from the base boxes the game still has loaded.
local near, deadBox = false, nil
EmpireBases.REACH = 40
EmpireBases.nearBase = function() if inBase then return base, false end if near then return base, true end return nil end
EmpireBaseCache.getNear = function(force)
  if inBase then return EmpireBaseCache.get(force) end
  if near then return {base = base, containers = {crate, shelves, fridge}, outside = true} end
  return nil
end
EmpireBaseCache.live = function(c) return c ~= deadBox end
reset(); inBase = false; near = true
expect("within the reach outside the base the window opens", S.open(P) == true and UI.instance ~= nil)
expect("it lists the base boxes", UI.instance.data and UI.instance.data.byFt["Base.Plank"] and UI.instance.data.byFt["Base.Plank"].count == 5
  and UI.instance.data.outside == true)
UI.instance:close()
deadBox = crate
local r2 = {ft = "Base.Plank", where = {{c = crate, d = 3}, {c = shelves, d = 8}}}
local took = S.move(P, r2, 5, false)
expect("outside the base a box the game has unloaded is skipped", took == 2 and #inv.items == 2 and #crate.items == 5 and #shelves.items == 1)
deadBox = nil
reset(); inBase = false; near = false
expect("past the reach it stays shut and says how close to come", S.open(P) == false
  and lastHalo().msg == "Come within 40 tiles of your base to open Base storage")
reset(); inBase = true; deadBox = crate
local r3 = {ft = "Base.Plank", where = {{c = crate, d = 3}}}
expect("inside the base the loaded check is not used (nothing changes there)", S.move(P, r3, 1, false) == 1)
deadBox = nil

-- 1 Dec 2026: the base index is rebuilt a slice per tick in the background, so a row's boxes can be a little behind.
-- A take that comes up short asks for one rebuild (EmpireBaseCache.rebuildIfShort) and takes the rest from the boxes
-- the rebuilt index knows, nearest first.
reset(); inBase = true
local newBox = container("crate", 12, 10, {plank(), plank(), plank()})
local shortCalls = {}
EmpireBaseCache.rebuildIfShort = function(k) shortCalls[#shortCalls + 1] = k; return #shortCalls == 1 end
local savedGetNear = EmpireBaseCache.getNear
EmpireBaseCache.getNear = function() return {base = base, containers = {crate, shelves, fridge, newBox},
  byType = {["Base.Plank"] = {containers = {crate, shelves, newBox}}}} end
local took4 = S.move(P, {ft = "Base.Plank", where = {{c = crate, d = 3}}}, 6, false)
expect("a short take asks for one rebuild, keyed by the item", #shortCalls == 1 and shortCalls[1] == "take:Base.Plank")
expect("... and takes the rest from the boxes the rebuilt index knows, nearest first",
  took4 == 6 and #crate.items == 2 and #newBox.items == 0 and #shelves.items == 3)
expect("... and says so in the console", lines[#lines - 1]:find("short with the last base index: rebuilt it, 3 more Base.Plank found", 1, true) ~= nil)
expect("when the index has nothing to gain (no rebuild), the take stands short",
  S.move(P, {ft = "Base.Plank", where = {{c = crate, d = 3}}}, 1, false) == 0 and #shortCalls == 2)
expect("a take that finds enough never asks", S.move(P, {ft = "Base.Plank", where = {{c = shelves, d = 8}}}, 1, false) == 1 and #shortCalls == 2)
EmpireBaseCache.rebuildIfShort, EmpireBaseCache.getNear = nil, savedGetNear

realprint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then os.exit(1) end
