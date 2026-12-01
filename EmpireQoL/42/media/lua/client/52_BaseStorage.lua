-- EmpireQoL :: 52_BaseStorage.lua -- Base storage window: search everything in the base, take it or drop it at your feet
-- (29 Nov 2026, B42.22)
--
-- King: "since we have the base locator... instead of actually locating it and needing me to go find it could we just
-- have a big list or searcher that allows me to just take it into my inventory or drop it near the floor which ever
-- item if i have in base already?"
--
--   Numpad 2 in the base     opens / closes this window (outside a base Numpad 2 is still the find-nearby prompt)
--   Numpad 0 > Base          "Base storage: take, drop"
--
-- PATTERN: a storage terminal. A search box on top that filters as you type, one list with every kind of item and its
-- total, the take buttons right under the list. Ours needs no terminal to build and no area to draw: it reads the same base boxes Numpad 3 sorts
-- into (EmpireBaseCache), and items move at once, no walking.
--
-- THE WINDOW
--   * status: base name, items, kinds, boxes
--   * search (every word must match the name or type, like Find item) + kind filter (All kinds / Furniture / ...)
--     + sort (A-Z / most first) + Refresh
--   * list: name and how many; kind, the boxes holding it and how far the nearest one is. Furniture rows are gold.
--   * How many [1]  [Take to my inventory] [Drop at my feet]   (double-click a row = take that many)
--     [Take all N] [Drop all N] [Light the boxes]
--   * a take picks the best ones first: fresh food, then stale, rotten last; tools and weapons in the best condition
--   * what you take is held: the auto-sort leaves it on you until your next trip (13_AutoChores.hold)
--   * furniture: take it and right-click it > Place, or drop it and pick it up where you want it. The auto-sort never
--     files furniture you carry in (13_AutoChores.isFurniture).
--
-- CLEARING OUT (29 Nov 2026, evening): [Delete N] removes N of the picked row from the base for good, worst first
-- (rotten food, then the most worn), and [Clear out all junk] removes every item the game files as Junk (empty cans,
-- scraps, toys...). Both need a second press within 4 seconds; the first press says what will go. Favourites,
-- furniture and bags with something inside are never deleted. Pattern: Diablo IV's "mark as junk, then salvage all
-- junk" and Path of Exile's destroy-item confirmation (a destructive button always asks once, and says what it hits).
--
-- MOVING AN ITEM: box:Remove(item) first, then inventory:addItem(item) or square:AddWorldInventoryItem(item, ...).
-- That order matters: ItemContainer.Remove clears the item's container field (game jar), so removing after adding
-- would leave the item in the inventory list with no container. If the add fails the item goes back into its box.
--
-- PERFORMANCE: one pass over the base boxes when the window opens and on Refresh (King's base, ~17k items: tens of ms,
-- once). Typing only re-filters the rows already built. A take reads only the boxes that hold that item. Nothing runs
-- while the window is closed. Items inside bags that sit in a box are not listed (the base cache counts top-level
-- items too).

if not (ISCollapsableWindow and ISButton and ISLabel and ISTextEntryBox and ISScrollingListBox and ISComboBox
        and getTextManager) then
    print("[EmpireQoL] Base storage: UI classes missing, window not installed")
    return
end

EmpireBaseStorage = EmpireBaseStorage or {}
local S = EmpireBaseStorage
local TAG = "[EmpireBaseStorage] "

-- THE GAME'S table.sort IS A RECURSIVE QUICKSORT (stdlib.lua in the game folder: the first element is the pivot, the left
-- part recurses). On a long list where most keys tie and the rest is already in order it recurses once per item and the
-- Lua stack overflows. King's console, 30 Nov: "Stack overflow" in quicksort_comp from Take, three times, and the planks
-- never moved ("i can't even take planck"). Best-first on a few hundred planks in the same condition is exactly that
-- list. This merge sort loops instead of recursing, and keeps ties in their order. Every sort in this window uses it.
local function msort(t, lt)
    local n = #t
    if n < 2 then return t end
    local src, dst, width = t, {}, 1
    while width < n do
        local i = 1
        while i <= n do
            local mid = math.min(i + width, n + 1)
            local hi = math.min(i + 2 * width, n + 1)
            local a, b, k = i, mid, i
            while a < mid and b < hi do
                if lt(src[b], src[a]) then dst[k] = src[b]; b = b + 1 else dst[k] = src[a]; a = a + 1 end
                k = k + 1
            end
            while a < mid do dst[k] = src[a]; a = a + 1; k = k + 1 end
            while b < hi do dst[k] = src[b]; b = b + 1; k = k + 1 end
            i = hi
        end
        src, dst = dst, src
        width = width * 2
    end
    if src ~= t then for k = 1, n do t[k] = src[k] end end
    return t
end

-- Standing outside the base proper (within the reach)? Then a box is only used while the game still has it loaded.
local function outsideBase(player)
    local _, outside = S.inBase(player)   -- S.inBase is defined below; looked up when called
    return outside
end
local function boxLive(c)
    if not (EmpireBaseCache and EmpireBaseCache.live) then return true end
    return EmpireBaseCache.live(c)
end

EmpireBaseStorageUI = ISCollapsableWindow:derive("EmpireBaseStorageUI")
local UI = EmpireBaseStorageUI

local FONT = UIFont.Small
local FONT_HGT = getTextManager():getFontHeight(FONT)
local PAD = 10
local BTN_H = FONT_HGT + 8
local ROW_H = FONT_HGT * 2 + 8
local LIST_ROWS = 10
local WIN_W = 560
local ALL_KINDS = "All kinds"
local FURNITURE = "Furniture"
local WHERE_MAX = 3          -- boxes named on a row; the rest are "+N more"
local FAR = 9999

-- ---------- widgets (the same helpers as the Travel window) ----------

local function button(parent, x, y, w, title, fn)
    local b = ISButton:new(x, y, w, BTN_H, title, parent, fn)
    b:initialise()
    b:instantiate()
    b.borderColor = { r = 1, g = 1, b = 1, a = 0.1 }
    parent:addChild(b)
    return b
end

local function label(parent, x, y, text, r, g, b)
    local l = ISLabel:new(x, y, BTN_H, text, r or 1, g or 1, b or 1, 1, FONT, true)
    l:initialise()
    l:instantiate()
    parent:addChild(l)
    return l
end

local function entry(parent, x, y, w, text, numbers)
    local e = ISTextEntryBox:new(text or "", x, y, w, BTN_H)
    e:initialise()
    e:instantiate()
    if numbers then e:setOnlyNumbers(true) end
    parent:addChild(e)
    return e
end

local function player0()
    local p = getSpecificPlayer(0)
    if p and not p:isDead() then return p end
    return nil
end

local function halo(p, msg, good)
    pcall(function()
        local col = good == false and HaloTextHelper.getColorRed() or HaloTextHelper.getColorGreen()
        HaloTextHelper.addTextWithArrow(p, msg, "[br/]", false, col)
    end)
end

-- ---------- what a row says ----------

local function furniture(it)
    local f = EmpireAutoChores and EmpireAutoChores.isFurniture
    if f then return f(it) end
    local yes = false
    pcall(function()
        if instanceof(it, "Moveable") then yes = true; return end
        local ft = it:getFullType()
        if ft and ft:sub(1, 10) == "Moveables." then yes = true end
    end)
    return yes
end

local kindNames = {}
local function kindOf(it)
    if furniture(it) then return FURNITURE end
    local cat = nil
    pcall(function() cat = it:getDisplayCategory() end)
    if not cat or cat == "" then pcall(function() cat = it:getCategory() end) end
    if not cat or cat == "" then return "Other" end
    local nm = kindNames[cat]
    if nm == nil then
        pcall(function() nm = getTextOrNull("IGUI_ItemCat_" .. cat) end)
        nm = nm or cat
        kindNames[cat] = nm
    end
    return nm
end

local boxNames = {}
local function boxName(c)
    local t = "box"
    pcall(function() t = c:getType() or "box" end)
    local nm = boxNames[t]
    if nm == nil then
        pcall(function() nm = getTextOrNull("IGUI_ContainerTitle_" .. t) end)
        nm = nm or t
        boxNames[t] = nm
    end
    return nm
end

local function distTo(c, px, py)
    local d = FAR
    pcall(function()
        local o = c:getParent()
        local sq = o and o:getSquare()
        if sq then d = math.sqrt((sq:getX() - px) ^ 2 + (sq:getY() - py) ^ 2) end
    end)
    return d
end

local function whereText(r)
    local parts, more = {}, 0
    for i, w in ipairs(r.where) do
        if i <= WHERE_MAX then parts[#parts + 1] = boxName(w.c) .. " " .. w.n else more = more + 1 end
    end
    local t = table.concat(parts, ", ")
    if more > 0 then t = t .. ", +" .. more .. " more" end
    return t
end

local function describe(r)
    local name = r.ft
    pcall(function() name = r.sample:getName() or r.ft end)
    r.name = name
    r.lname = name:lower()
    r.kind = kindOf(r.sample)
    local cat = nil
    pcall(function() cat = r.sample:getDisplayCategory() end)
    r.junk = (cat == "Junk") and r.kind ~= FURNITURE
    local ty = r.ft:match("%.(.+)$") or r.ft
    r.hay = r.lname .. " " .. ty:lower()
    msort(r.where, function(a, b) return a.d < b.d end)
    r.nearest = r.where[1] and r.where[1].d or nil
    r.whereText = whereText(r)
end

-- ---------- reading the base ----------

-- one box: every top-level item, grouped by full type; the box's distance is worked out once, on its first item
local function scanBox(acc, c, px, py)
    local items = c:getItems()
    local n = items:size()
    if n == 0 then return end
    acc.full = acc.full + 1
    local d = nil
    for k = 0, n - 1 do
        local it = items:get(k)
        local ft = it and it:getFullType()
        if ft then
            local r = acc.byFt[ft]
            if not r then
                r = { ft = ft, sample = it, count = 0, where = {} }
                acc.byFt[ft] = r
                acc.rows[#acc.rows + 1] = r
            end
            r.count = r.count + 1
            local w = r.where[#r.where]
            if w and w.c == c then
                w.n = w.n + 1
            else
                if not d then d = distTo(c, px, py) end
                r.where[#r.where + 1] = { c = c, n = 1, d = d }
            end
            acc.total = acc.total + 1
        end
    end
end

-- Everything in the base you stand in: { rows, byFt, total, full, boxes, base } or nil when not in a base.
function S.scan(player, force)
    if not (player and EmpireBaseCache and EmpireBaseCache.get) then return nil end
    local cache = nil
    pcall(function()
        if EmpireBaseCache.getNear then cache = EmpireBaseCache.getNear(force) else cache = EmpireBaseCache.get(force) end
    end)
    if not cache then return nil end
    local px, py = player:getX(), player:getY()
    local acc = { rows = {}, byFt = {}, total = 0, full = 0 }
    for _, c in ipairs(cache.containers or {}) do pcall(scanBox, acc, c, px, py) end   -- one broken modded item skips one box
    for _, r in ipairs(acc.rows) do describe(r) end
    acc.base = (cache.base and cache.base.name) or "Base"
    acc.boxes = #(cache.containers or {})
    acc.outside = cache.outside == true
    return acc
end

-- recount one row from its boxes after a move (only those boxes are read)
function S.recount(r)
    local total, keep = 0, {}
    for _, w in ipairs(r.where) do
        local n = 0
        pcall(function()
            local items = w.c:getItems()
            for k = 0, items:size() - 1 do
                local it = items:get(k)
                if it and it:getFullType() == r.ft then n = n + 1 end
            end
        end)
        if n > 0 then w.n = n; keep[#keep + 1] = w; total = total + n end
    end
    r.where = keep
    r.count = total
    r.nearest = keep[1] and keep[1].d or nil
    r.whereText = whereText(r)
end

-- best first: fresh food, stale, rotten last; otherwise the best condition. Ties keep the nearest box first.
local function rank(cands)
    local ok = pcall(function()
        for _, e in ipairs(cands) do
            local it, q = e.it, 0
            if instanceof(it, "Food") then
                if it:isRotten() then q = -1 elseif it:isFresh() then q = 2 else q = 1 end
            else
                local mx = it:getConditionMax()
                if mx and mx > 0 then q = it:getCondition() / mx end
            end
            e.q = q
        end
    end)
    if not ok then return end
    msort(cands, function(a, b)
        if (a.q or 0) ~= (b.q or 0) then return (a.q or 0) > (b.q or 0) end
        return a.i < b.i
    end)
end

-- The boxes holding ft by the base index, nearest first (a take that came up short, after the index was rebuilt).
local function freshWhere(player, ft)
    local cache = nil
    pcall(function()
        if EmpireBaseCache.getNear then cache = EmpireBaseCache.getNear() else cache = EmpireBaseCache.get() end
    end)
    local rec = cache and cache.byType and cache.byType[ft]
    if not rec then return nil end
    local px, py = player:getX(), player:getY()
    local where = {}
    for _, c in ipairs(rec.containers or {}) do where[#where + 1] = { c = c, n = 0, d = distTo(c, px, py) } end
    msort(where, function(a, b) return a.d < b.d end)
    return where
end

-- Move up to n of row r out of the base boxes: into the main inventory, or onto the floor under the player.
-- Returns how many moved.
-- 1 Dec 2026: the base index is rebuilt a slice per tick in the background, so the boxes of a row can be a little
-- behind. A take that finds fewer than asked rebuilds the index once, in one go (EmpireBaseCache.rebuildIfShort: only
-- when it might be behind, once per item per index) and takes the rest from the boxes it finds then.
function S.move(player, r, n, toFloor)
    if not (player and r) or not n or n <= 0 then return 0 end
    local inv, sq = nil, nil
    pcall(function() inv = player:getInventory(); sq = player:getCurrentSquare() end)
    if not inv or (toFloor and not sq) then return 0 end
    local farOnly = outsideBase(player)
    local hold = EmpireAutoChores and EmpireAutoChores.hold
    local moved, lost = 0, 0
    local function pass()
        local cands = {}
        for _, w in ipairs(r.where) do
            if not farOnly or boxLive(w.c) then pcall(function()
                local items = w.c:getItems()
                for k = 0, items:size() - 1 do
                    local it = items:get(k)
                    if it and it:getFullType() == r.ft then cands[#cands + 1] = { it = it, c = w.c, i = #cands + 1 } end
                end
            end) end
        end
        if (n - moved) < #cands then rank(cands) end
        for _, e in ipairs(cands) do
            if moved >= n then break end
            local removed = pcall(function() e.c:Remove(e.it) end)
            if removed then
                local ok = pcall(function()
                    if toFloor then
                        sq:AddWorldInventoryItem(e.it, ZombRandFloat(0.2, 0.8), ZombRandFloat(0.2, 0.8), 0)
                    else
                        inv:addItem(e.it)
                    end
                end)
                if ok then
                    moved = moved + 1
                    if hold and not toFloor then pcall(hold, e.it) end
                elseif not pcall(function() e.c:addItem(e.it) end) then
                    lost = lost + 1
                end
            end
        end
    end
    pass()
    if moved < n and EmpireBaseCache and EmpireBaseCache.rebuildIfShort then
        local again = false
        pcall(function() again = EmpireBaseCache.rebuildIfShort("take:" .. r.ft) == true end)
        if again then
            local where = freshWhere(player, r.ft)
            if where then
                local before = moved
                r.where = where
                pass()
                print(string.format("%sshort with the last base index: rebuilt it, %d more %s found", TAG, moved - before, r.ft))
            end
        end
    end
    if moved > 0 then
        pcall(function() EmpireBaseCache.invalidate() end)
        S.recount(r)
    end
    print(string.format("%s%s %d/%d %s (%s)%s", TAG, toFloor and "dropped" or "took", moved, n, r.ft,
        toFloor and "at the player's feet" or "to the inventory", lost > 0 and (", " .. lost .. " could not go back") or ""))
    return moved
end

-- never deleted: favourites, and bags that still hold something
local function keepSafe(it)
    local keep = false
    pcall(function()
        if it:isFavorite() then keep = true; return end
        if instanceof(it, "InventoryContainer") then
            local inv = it:getInventory()
            if inv and inv:getItems():size() > 0 then keep = true end
        end
    end)
    return keep
end

-- Delete up to n of row r from the base boxes for good, worst first. Returns how many went.
function S.delete(player, r, n)
    if not r or not n or n <= 0 then return 0 end
    local farOnly = outsideBase(player)
    local cands = {}
    for _, w in ipairs(r.where) do
        if not farOnly or boxLive(w.c) then pcall(function()
            local items = w.c:getItems()
            for k = 0, items:size() - 1 do
                local it = items:get(k)
                if it and it:getFullType() == r.ft and not keepSafe(it) then cands[#cands + 1] = { it = it, c = w.c, i = #cands + 1 } end
            end
        end) end
    end
    rank(cands)
    local gone = 0
    for k = #cands, 1, -1 do                      -- rank puts the best first, so delete from the end
        if gone >= n then break end
        local e = cands[k]
        if pcall(function() e.c:Remove(e.it) end) then gone = gone + 1 end
    end
    if gone > 0 then
        pcall(function() EmpireBaseCache.invalidate() end)
        S.recount(r)
    end
    print(string.format("%sdeleted %d/%d %s", TAG, gone, n, r.ft))
    return gone
end

-- The rows the game files as Junk, most first, and how many of their items may go.
function S.junkRows(data)
    local rows, total = {}, 0
    for _, r in ipairs(data and data.rows or {}) do
        if r.junk and r.count > 0 then rows[#rows + 1] = r; total = total + r.count end
    end
    msort(rows, function(a, b) return a.count > b.count end)
    return rows, total
end

function S.deleteJunk(player, data)
    local rows = S.junkRows(data)
    local gone, kinds = 0, 0
    for _, r in ipairs(rows) do
        local before = r.count
        local g = S.delete(player, r, before)
        if g > 0 then gone = gone + g; kinds = kinds + 1 end
    end
    print(string.format("%scleared out %d junk items of %d kinds", TAG, gone, kinds))
    return gone, kinds
end

-- In the base, or within EmpireBases.REACH tiles outside it (30 Nov 2026: building the outer walls). Returns base, outside.
function S.inBase(player)
    local b, outside = nil, false
    pcall(function()
        if EmpireBases and EmpireBases.nearBase then b, outside = EmpireBases.nearBase(player)
        elseif EmpireBases and EmpireBases.activeBase then b = EmpireBases.activeBase(player) end
    end)
    return b ~= nil, outside == true
end


-- ---------- window ----------

function UI:createChildren()
    ISCollapsableWindow.createChildren(self)
    local x = PAD
    local w = self.width - PAD * 2
    local y = self:titleBarHeight() + PAD
    local win = self

    self.status = label(self, x, y, "Reading the base boxes...")
    y = y + BTN_H + 2

    self.search = entry(self, x, y, w, "")
    self.search.onTextChange = function() win:applyFilter() end
    y = y + BTN_H + 4

    local third = math.floor((w - PAD * 2) / 3)
    self.kind = ISComboBox:new(x, y, third, BTN_H, self, UI.onKind)
    self.kind:initialise()
    self:addChild(self.kind)
    self.sortBtn = button(self, x + third + PAD, y, third, "Sort: A-Z", UI.onSort)
    self.refreshBtn = button(self, x + (third + PAD) * 2, y, w - (third + PAD) * 2, "Refresh", UI.onRefresh)
    y = y + BTN_H + PAD

    self.list = ISScrollingListBox:new(x, y, w, ROW_H * LIST_ROWS)
    self.list:initialise()
    self.list:instantiate()
    self.list.itemheight = ROW_H
    self.list.selected = 0
    self.list.font = FONT
    self.list.drawBorder = true
    self.list.doDrawItem = UI.drawRow
    self.list:setOnMouseDownFunction(self, UI.onPick)
    self.list:setOnMouseDoubleClick(self, UI.onDouble)
    self:addChild(self.list)
    y = y + ROW_H * LIST_ROWS + PAD

    local lw = 70
    label(self, x, y, "How many", 0.75, 0.75, 0.75)
    self.qty = entry(self, x + lw, y, 60, "1", true)
    self.qty.onTextChange = function() win:updateButtons() end
    local bx = x + lw + 60 + PAD
    local half = math.floor((x + w - bx - PAD) / 2)
    self.takeBtn = button(self, bx, y, half, "Take to my inventory", UI.onTake)
    self.takeBtn:enableAcceptColor()
    self.dropBtn = button(self, bx + half + PAD, y, x + w - bx - half - PAD, "Drop at my feet", UI.onDrop)
    y = y + BTN_H + 4

    self.takeAllBtn = button(self, x, y, third, "Take all", UI.onTakeAll)
    self.dropAllBtn = button(self, x + third + PAD, y, third, "Drop all", UI.onDropAll)
    self.lightBtn = button(self, x + (third + PAD) * 2, y, w - (third + PAD) * 2, "Light the boxes", UI.onLight)
    y = y + BTN_H + 4

    local halfW = math.floor((w - PAD) / 2)
    self.delBtn = button(self, x, y, halfW, "Delete", UI.onDelete)
    self.delBtn:enableCancelColor()
    self.junkBtn = button(self, x + halfW + PAD, y, w - halfW - PAD, "Clear out all junk", UI.onJunk)
    self.junkBtn:enableCancelColor()
    y = y + BTN_H + PAD

    self.closeBtn = button(self, x, y, w, "Close", UI.close)
    self.closeBtn:enableCancelColor()
    y = y + BTN_H + PAD

    self:setHeight(y)
    self:refresh(false)
end

-- one list row: name + count, then kind, boxes, nearest distance
function UI.drawRow(list, y, item, alt)
    if not item.height then item.height = list.itemheight end
    if item.height <= 0 then return y + item.height end
    if (y + list:getYScroll() + list.itemheight < 0) or (y + list:getYScroll() >= list.height) then
        return y + item.height
    end
    if list.selected == item.index then
        list:drawSelection(0, y, list:getWidth(), item.height - 1)
    elseif list.mouseoverselected == item.index and list:isMouseOver() and not list:isMouseOverScrollBar() then
        list:drawMouseOverHighlight(0, y, list:getWidth(), item.height - 1)
    end
    list:drawRectBorder(0, y, list:getWidth(), item.height, 0.5, list.borderColor.r, list.borderColor.g, list.borderColor.b)
    local r = item.item
    local right = list:getWidth() - 14
    if list.vscroll and list.vscroll:isVisible() then right = right - 14 end
    if r.kind == FURNITURE then
        list:drawText(r.name, 12, y + 4, 1, 0.85, 0.55, 1, FONT)
    else
        list:drawText(r.name, 12, y + 4, 1, 1, 1, 1, FONT)
    end
    local ct = tostring(r.count)
    local cw = getTextManager():MeasureStringX(FONT, ct)
    list:drawText(ct, right - cw, y + 4, 0.85, 0.85, 0.85, 1, FONT)
    local sub = r.kind .. "   " .. r.whereText
    if r.nearest and r.nearest < FAR then sub = sub .. "   nearest " .. math.floor(r.nearest + 0.5) .. " tiles" end
    list:drawText(sub, 12, y + 4 + FONT_HGT, 0.6, 0.75, 0.6, 1, FONT)
    return y + item.height
end

function UI:picked()
    local it = self.list.items and self.list.items[self.list.selected]
    return it and it.item or nil
end

function UI:refresh(force)
    local p = player0()
    self.data = p and S.scan(p, force) or nil
    if not self.data then
        self.status:setName("Stand inside your base to see its storage (Numpad 0 > Set the base here)")
    else
        local d = self.data
        self.status:setName(string.format("%s: %d items, %d kinds, in %d boxes", d.base, d.total, #d.rows, d.full))
    end
    self:fillKinds()
    self:applyFilter()
end

function UI:fillKinds()
    local keep = nil
    pcall(function() keep = self.kind:getSelectedText() end)
    self.kind:clear()
    self.kind:addOption(ALL_KINDS)
    local set, list = {}, {}
    for _, r in ipairs(self.data and self.data.rows or {}) do
        if not set[r.kind] then set[r.kind] = true; list[#list + 1] = r.kind end
    end
    msort(list, function(a, b)
        if a == FURNITURE then return b ~= FURNITURE end
        if b == FURNITURE then return false end
        return a < b
    end)
    for _, k in ipairs(list) do self.kind:addOption(k) end
    self.kind.selected = 1
    if keep and set[keep] then self.kind:select(keep) end
end

local function matches(r, words)
    for _, wd in ipairs(words) do
        if not r.hay:find(wd, 1, true) then return false end
    end
    return true
end

function UI:applyFilter()
    local rows = self.data and self.data.rows or {}
    local q = ""
    pcall(function() q = (self.search:getText() or ""):lower() end)
    local words = {}
    for wd in q:gmatch("%S+") do words[#words + 1] = wd end
    local kind = nil
    pcall(function() kind = self.kind:getSelectedText() end)
    if kind == ALL_KINDS then kind = nil end
    local shown = {}
    for _, r in ipairs(rows) do
        if r.count > 0 and (not kind or r.kind == kind) and matches(r, words) then shown[#shown + 1] = r end
    end
    if self.sortMost then
        msort(shown, function(a, b)
            if a.count ~= b.count then return a.count > b.count end
            return a.lname < b.lname
        end)
    else
        msort(shown, function(a, b)
            if a.lname ~= b.lname then return a.lname < b.lname end
            return a.ft < b.ft
        end)
    end
    local keep = self:picked()
    self.list:clear()
    self.list.selected = 0
    for i, r in ipairs(shown) do
        local it = self.list:addItem(r.name, r)
        it.index = i
        if keep and r == keep then self.list.selected = i end
    end
    -- nothing picked (first open, or the pick went away): the top row is picked, so Take works straight after typing
    if self.list.selected == 0 and #shown > 0 then self.list.selected = 1 end
    if self.list.selected > 0 then pcall(function() self.list:ensureVisible(self.list.selected) end) end
    self.shown = #shown
    self:updateButtons()
end

function UI:updateButtons()
    local r = self:picked()
    local on = r ~= nil and r.count > 0
    for _, b in ipairs({ self.takeBtn, self.dropBtn, self.takeAllBtn, self.dropAllBtn, self.lightBtn }) do b:setEnable(on) end
    self.takeAllBtn:setTitle(on and ("Take all " .. r.count) or "Take all")
    self.dropAllBtn:setTitle(on and ("Drop all " .. r.count) or "Drop all")
    self.sortBtn:setTitle(self.sortMost and "Sort: most first" or "Sort: A-Z")
    local a = self.armed
    if a and (a.what ~= "row" or a.r ~= r) and a.what ~= "junk" then self.armed = nil; a = nil end
    local n = on and math.min(self:qtyWanted(), r.count) or 0
    self.delBtn:setEnable(on)
    if a and a.what == "row" then
        self.delBtn:setTitle("Press again: delete " .. a.n)
    else
        self.delBtn:setTitle(on and ("Delete " .. n .. " (worst first)") or "Delete")
    end
    local _, junk = S.junkRows(self.data)
    self.junkBtn:setEnable(junk > 0)
    if a and a.what == "junk" then
        self.junkBtn:setTitle("Press again: delete " .. a.n .. " junk")
    else
        self.junkBtn:setTitle(junk > 0 and ("Clear out all junk (" .. junk .. ")") or "No junk in the boxes")
    end
end

function UI:qtyWanted()
    local n = nil
    pcall(function() n = tonumber(self.qty:getText()) end)
    n = math.floor(n or 1)
    if n < 1 then n = 1 end
    return n
end

-- ---------- actions ----------

function UI:onPick(row) self:updateButtons() end
function UI:onKind() self:applyFilter() end
function UI:onSort() self.sortMost = not self.sortMost; self:applyFilter() end
function UI:onRefresh() self:refresh(true) end

local function overloaded(p)
    local over = false
    pcall(function() local inv = p:getInventory(); over = inv:getCapacityWeight() > inv:getEffectiveCapacity(p) end)
    return over
end

function UI:doMove(n, toFloor)
    local p, r = player0(), self:picked()
    if not (p and r) then return end
    if n > r.count then n = r.count end
    local name = r.name
    local moved = S.move(p, r, n, toFloor)
    if moved <= 0 then
        halo(p, "No " .. name .. " left in those boxes: press Refresh", false)
    elseif toFloor then
        halo(p, "Dropped " .. moved .. " " .. name .. " at your feet", true)
    elseif overloaded(p) then
        halo(p, "Took " .. moved .. " " .. name .. ". You are carrying too much", false)
    else
        halo(p, "Took " .. moved .. " " .. name, true)
    end
    self:applyFilter()
end

function UI:onTake() self:doMove(self:qtyWanted(), false) end
function UI:onDrop() self:doMove(self:qtyWanted(), true) end
function UI:onDouble(row) self:doMove(self:qtyWanted(), false) end
function UI:onTakeAll() local r = self:picked(); if r then self:doMove(r.count, false) end end
function UI:onDropAll() local r = self:picked(); if r then self:doMove(r.count, true) end end

-- destructive buttons need a second press within ARM_MS; the first press says exactly what will go
local ARM_MS = 4000
local function armedFor(self, what, r)
    local a = self.armed
    return a and a.what == what and a.r == r and (getTimestampMs() - a.at) <= ARM_MS
end

function UI:onDelete()
    local p, r = player0(), self:picked()
    if not (p and r) then return end
    local n = math.min(self:qtyWanted(), r.count)
    if not armedFor(self, "row", r) or self.armed.n ~= n then
        self.armed = { what = "row", r = r, n = n, at = getTimestampMs() }
        halo(p, "Delete " .. n .. " " .. r.name .. " for good (worst first)? Press again", false)
        self:updateButtons()
        return
    end
    self.armed = nil
    local name = r.name
    local gone = S.delete(p, r, n)
    if gone > 0 then
        halo(p, "Deleted " .. gone .. " " .. name, true)
    else
        halo(p, "Nothing deleted: favourites and full bags stay", false)
    end
    self:applyFilter()
end

function UI:onJunk()
    local p = player0()
    if not (p and self.data) then return end
    local rows, total = S.junkRows(self.data)
    if total == 0 then return end
    if not armedFor(self, "junk", nil) then
        local names = {}
        for i = 1, math.min(3, #rows) do names[#names + 1] = rows[i].name end
        self.armed = { what = "junk", n = total, at = getTimestampMs() }
        halo(p, "Delete " .. total .. " junk items (" .. table.concat(names, ", ") .. (#rows > 3 and ", ..." or "")
            .. ") for good? Press again", false)
        self:updateButtons()
        return
    end
    self.armed = nil
    local gone, kinds = S.deleteJunk(p, self.data)
    halo(p, "Cleared out " .. gone .. " junk items (" .. kinds .. " kinds)", gone > 0)
    self:applyFilter()
end

function UI:onLight()
    local p, r = player0(), self:picked()
    if not (p and r) then return end
    local objs, seen = {}, {}
    for _, w in ipairs(r.where) do
        local o = nil
        pcall(function() o = w.c:getParent() end)
        if o and not seen[o] then seen[o] = true; objs[#objs + 1] = o end
    end
    local n = 0
    if EmpireQoL_LightBoxes then
        local ft = r.ft
        n = EmpireQoL_LightBoxes(objs, function(it) return it:getFullType() == ft end) or 0
    end
    if n > 0 then
        halo(p, "Lit " .. n .. (n == 1 and " box" or " boxes") .. " holding " .. r.name .. " green for 30 seconds", true)
    else
        halo(p, "Could not light the boxes", false)
    end
end

function UI:close()
    self:setVisible(false)
    self:removeFromUIManager()
    if UI.instance == self then UI.instance = nil end
end

function UI:new(x, y, playerNum)
    local o = ISCollapsableWindow.new(self, x, y, WIN_W, 600)
    o.playerNum = playerNum or 0
    o.title = "Empire Base Storage"
    o:setResizable(false)
    o.sortMost = false
    return o
end

-- ---------- opening ----------

function S.open(player)
    player = player or player0()
    if not player then return false end
    if not S.inBase(player) then
        halo(player, "Come within " .. tostring((EmpireBases and EmpireBases.REACH) or 0) .. " tiles of your base to open Base storage", false)
        return false
    end
    if UI.instance then pcall(function() UI.instance:close() end) end
    local pn = 0
    pcall(function() pn = player:getPlayerNum() or 0 end)
    local ok, err = pcall(function()
        local win = UI:new(0, 0, pn)
        win:initialise()
        win:addToUIManager()
        local x, y = 100, 60
        pcall(function()
            x = getPlayerScreenLeft(pn) + (getPlayerScreenWidth(pn) - win.width) / 2
            y = getPlayerScreenTop(pn) + math.max(10, (getPlayerScreenHeight(pn) - win.height) / 2)
        end)
        win:setX(x); win:setY(y)
        win:bringToTop()
        UI.instance = win
        pcall(function() win.search:focus() end)   -- type straight away, like a storage terminal
    end)
    if not ok then
        print(TAG .. "could not open the window: " .. tostring(err))
        return false
    end
    return true
end

function S.toggle(player)
    if UI.instance and UI.instance:isVisible() then
        UI.instance:close()
        return true
    end
    return S.open(player)
end

-- Numpad 2 (19_FindItem asks here first). Returns true when this window took the key: it is open (closes it, or the
-- key was typed into its boxes), or the player is in a base (opens it). Outside a base Numpad 2 stays the find prompt.
function S.handleKey(player)
    local ui = UI.instance
    if ui and ui:isVisible() then
        local typing = false
        pcall(function() typing = ui.search:isFocused() or ui.qty:isFocused() end)
        if not typing then ui:close() end
        return true
    end
    player = player or player0()
    if player and S.inBase(player) then
        S.open(player)
        return true
    end
    return false
end

print("[EmpireQoL] Base storage loaded: Numpad 2 in the base = search, take, drop")
