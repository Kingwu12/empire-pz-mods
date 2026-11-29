-- EmpireSortAll :: EmpireSortAll_Overview.lua  (28 Nov 2026, B42.22)
-- King: storage setup is the weak part ("no overview of boxes/fill level, 'no home' only a toast").
--
-- 1. STORAGE OVERVIEW (Empire menu > Storage overview, or EmpireSortAll.openOverview): one window that lists
--    every storage box in the base: what it is, where it stands (tiles and direction from you, floor), what it
--    holds (its tag, or the automatic home of a fridge / freezer / compost bin / wardrobe), how full it is and
--    whether it is PRIMARY. Click a row and the box lights up in the world. The buttons retag the picked box:
--    All weapons / food & drink / survival / outdoors / goods (one click on, one click off, same as the
--    right-click menu), PRIMARY on/off, Clear.
-- 2. NO HOME, ONE CLICK: when a sort leaves items with no box of their own, the sorter calls
--    EmpireSortAll.askNoHome: a Yes/No box names the nearest empty box that is not a fridge (and what it was tagged
--    for), and Yes tags it for exactly those categories and sorts again. The overview has the same fix as a button.
--
-- Pattern: the storage-network / container-overview panels of base-building games and mods (a sortable list of
-- boxes with fill bars, one selected row lit in the world, action buttons under the list), in the Empire menu's
-- own window style. Everything goes through EmpireSortAll.storage (EmpireSortAll_Client.lua); this file never
-- moves an item.
-- PERFORMANCE: one base scan when the window opens and after each change, nothing per frame except drawing the
-- visible rows; the window removes itself from the UI manager when closed.

if not (EmpireSortAll and EmpireSortAll.storage) then
    print("[EmpireSortAll] Storage overview: sorter API missing, window not installed")
    return
end

local S = EmpireSortAll.storage
local TAG = "[EmpireSortAll] "

-- ---------- words ----------

local DIRS = { "E", "SE", "S", "SW", "W", "NW", "N", "NE" }   -- screen-up is north; +y is south in PZ

local function dirText(dx, dy)
    if math.abs(dx) < 1 and math.abs(dy) < 1 then return "here" end
    local a = math.atan2(dy, dx)                   -- 0 = east, pi/2 = south
    -- No % here: Kahlua's % on a negative angle gave a negative index, so dirText returned nil and the overview threw
    -- on every frame (King's console, 30 Nov: 375 stack traces, "__concat not defined for operands: null").
    local i = math.floor((a / (math.pi / 4)) + 0.5)
    while i < 0 do i = i + 8 end
    while i >= 8 do i = i - 8 end
    return DIRS[i + 1] or "?"
end

local function whereText(row)
    local d = math.floor((row.dist or 0) + 0.5)
    local floor = "floor " .. tostring(row.z or 0)
    if d < 1 then return "beside you, " .. floor end
    return d .. (d == 1 and " tile " or " tiles ") .. (dirText(row.dx or 0, row.dy or 0) or "?") .. ", " .. floor
end

local function fillText(row)
    if not row.cap or row.cap <= 0 then return "no space" end
    return math.floor(row.fill * 100 + 0.5) .. "%  (" .. string.format("%.0f", row.used) .. "/" .. string.format("%.0f", row.cap) .. ")"
end
S.whereText, S.fillText = whereText, fillText

local function noHomeText(list)
    local parts, n = {}, 0
    for _, e in ipairs(list) do parts[#parts + 1] = e.label; n = n + e.n end
    return table.concat(parts, ", "), n
end

local function halo(player, msg, good)
    pcall(function() if good then HaloTextHelper.addGoodText(player, msg) else HaloTextHelper.addBadText(player, msg) end end)
end

-- ---------- one click for "no home" ----------

local declined = nil    -- the category set King said No to; asked again only when the set changes

local function catKey(list)
    local k = {}
    for _, e in ipairs(list) do k[#k + 1] = e.cat end
    table.sort(k)
    return table.concat(k, ",")
end

local function boxText(box)
    local d = math.floor((box.dist or 0) + 0.5)
    local t = (box.empty and "the empty " or "the ") .. box.title
    if d >= 1 then t = t .. " " .. d .. (d == 1 and " tile away" or " tiles away") end
    if box.wasTag then t = t .. " (now tagged " .. box.wasTag .. ")" end
    return t
end

local function onNoHomeAnswer(target, button)
    if not (button and button.internal == "YES") then
        declined = target.key
        return
    end
    declined = nil
    local ok, err = pcall(S.fixNoHome, target.player, target.list, target.box)
    if not ok then print(TAG .. "no-home fix failed: " .. tostring(err)) end
    if EmpireSortAll.overviewRefresh then pcall(EmpireSortAll.overviewRefresh) end
end

-- Called by smartSort after a manual sort (never the auto chores) when something had no box of its own.
function EmpireSortAll.askNoHome(player)
    player = player or getSpecificPlayer(0)
    if not player then return false end
    local list = S.noHome()
    if #list == 0 then return false end
    local key = catKey(list)
    if declined == key then return false end
    local names, n = noHomeText(list)
    local box = S.nearestEmptyBox(player)
    if not box then
        halo(player, "No box for " .. names .. ", and no empty box in reach to tag", false)
        return false
    end
    local text = n .. " items had no box of their own: " .. names .. ".\n\nTag " .. boxText(box)
        .. " for exactly these and sort again?"
    local w, h = 380, 160
    local x, y = 200, 200
    pcall(function()
        x = getCore():getScreenWidth() / 2 - w / 2
        y = getCore():getScreenHeight() / 2 - h / 2
    end)
    local ok = pcall(function()
        local modal = ISModalDialog:new(x, y, w, h, text, true, { player = player, list = list, box = box, key = key }, onNoHomeAnswer)
        modal:initialise()
        modal:addToUIManager()
    end)
    return ok
end

-- ---------- the window ----------

if not (ISCollapsableWindow and ISButton and ISLabel and ISScrollingListBox and getTextManager) then
    print("[EmpireSortAll] Storage overview: UI classes missing, window not installed (the no-home question still works)")
    return
end

EmpireStorageUI = ISCollapsableWindow:derive("EmpireStorageUI")
local UI = EmpireStorageUI

local FONT = UIFont.Small
local FONT_HGT = getTextManager():getFontHeight(FONT)
local PAD = 10
local GAP = 6
local BTN_H = FONT_HGT + 10
local ROW_H = FONT_HGT * 2 + 10
local LIST_ROWS = 9
local WIN_W = 560
local BAR_W = 90

local function player0()
    local p = getSpecificPlayer(0)
    if p and not p:isDead() then return p end
    return nil
end

local function button(win, x, y, w, title, fn)
    local b = ISButton:new(x, y, w, BTN_H, title, win, fn)
    b:initialise(); b:instantiate()
    b.borderColor = { r = 1, g = 1, b = 1, a = 0.1 }
    win:addChild(b)
    return b
end

local function label(win, x, y, text, r, g, b)
    local l = ISLabel:new(x, y, BTN_H, text, r or 1, g or 1, b or 1, 1, FONT, true)
    l:initialise(); l:instantiate()
    win:addChild(l)
    return l
end

function UI:createChildren()
    ISCollapsableWindow.createChildren(self)
    local x = PAD
    local w = self.width - PAD * 2
    local y = self:titleBarHeight() + PAD

    self.summary = label(self, x, y, "Storage", 0.85, 0.85, 0.85)
    y = y + BTN_H

    self.list = ISScrollingListBox:new(x, y, w, ROW_H * LIST_ROWS)
    self.list:initialise()
    self.list:instantiate()
    self.list.itemheight = ROW_H
    self.list.selected = 0
    self.list.font = FONT
    self.list.drawBorder = true
    self.list.doDrawItem = UI.drawRow
    self.list:setOnMouseDownFunction(self, UI.onPick)
    self:addChild(self.list)
    y = y + ROW_H * LIST_ROWS + PAD

    -- What the picked box holds, as a category tree (the storage filters of RimWorld and Oxygen Not Included):
    -- each group is one row that tags the whole group, its + opens the single kinds under it, and hovering
    -- the row lists which kinds are on. One group open at a time keeps the window on screen. (King, 29 Nov
    -- 2026: "instead of having another tab option for detailed ... make the base first layer able to be
    -- clicked or hovered on for detail parts")
    self.treeLabel = label(self, x, y, "The picked box holds (click a group for all of it, + for single kinds)", 0.75, 0.75, 0.75)
    self.tree = {}
    self.groupBtns = {}
    local openW = BTN_H + 6
    for _, g in ipairs(S.GROUPS) do
        local node = { group = g, leaves = {} }
        node.btn = button(self, x, y, w - openW - GAP, "All " .. g[1]:lower(), UI.onGroup)
        node.btn.group = g
        node.openBtn = button(self, x + w - openW, y, openW, "+", UI.onOpen)
        node.openBtn.node = node
        for _, cat in ipairs(g[2]) do
            local lb = button(self, x, y, 10, (S.PRETTY and S.PRETTY[cat]) or cat, UI.onLeaf)
            lb.cat = cat
            node.leaves[#node.leaves + 1] = lb
        end
        self.tree[#self.tree + 1] = node
        self.groupBtns[#self.groupBtns + 1] = node.btn
    end
    self.clearBtn = button(self, x, y, 10, "Clear tag", UI.onClear)
    self.primaryBtn = button(self, x, y, 10, "PRIMARY: off", UI.onPrimary)
    self.noHomeLabel = label(self, x, y, "", 0.9, 0.6, 0.4)
    self.fixBtn = button(self, x, y, w, "Tag the nearest empty box for these and sort again", UI.onFix)
    self.refreshBtn = button(self, x, y, 10, "Refresh", UI.onRefresh)
    self.closeBtn = button(self, x, y, 10, "Close", UI.close)
    self.closeBtn:enableCancelColor()
    self.treeTop = y + BTN_H
    self:layout()
    self:refresh()
end

-- place the tree (only the open group shows its kinds) and everything under it; the window grows to fit
local function place(el, x, y, w)
    el:setX(x); el:setY(y)
    if w then el:setWidth(w) end
    el:setVisible(true)
end

function UI:layout()
    local x = PAD
    local w = self.width - PAD * 2
    local y = self.treeTop
    local openW = BTN_H + 6
    local indent = PAD * 2
    local leafW = math.floor((w - indent - GAP * 2) / 3)
    for _, node in ipairs(self.tree) do
        place(node.btn, x, y, w - openW - GAP)
        place(node.openBtn, x + w - openW, y)
        y = y + BTN_H + GAP
        local open = self.openGroup == node.group[1]
        node.openBtn:setTitle(open and "-" or "+")
        for k, lb in ipairs(node.leaves) do
            if open then
                local col = (k - 1) % 3
                place(lb, x + indent + col * (leafW + GAP), y, leafW)
                if col == 2 or k == #node.leaves then y = y + BTN_H + GAP end
            else
                lb:setVisible(false)
            end
        end
    end
    y = y + PAD - GAP
    local half = math.floor((w - PAD) / 2)
    place(self.clearBtn, x, y, half)
    place(self.primaryBtn, x + half + PAD, y, w - half - PAD)
    y = y + BTN_H + PAD
    place(self.noHomeLabel, x, y)
    y = y + BTN_H
    place(self.fixBtn, x, y, w)
    y = y + BTN_H + PAD
    place(self.refreshBtn, x, y, half)
    place(self.closeBtn, x + half + PAD, y, w - half - PAD)
    y = y + BTN_H + PAD
    self:setHeight(y)
end

-- one list row: name, what it holds, PRIMARY / fill bar on the right; second line where it is and item count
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
    local row = item.item
    local right = list:getWidth() - 12
    if list.vscroll and list.vscroll:isVisible() then right = right - 14 end
    -- right column: fill bar with its number under it
    local bx = right - BAR_W
    local f = row.fill or 0
    local r, g, b = 0.35, 0.7, 0.35
    if f >= 0.95 then r, g, b = 0.8, 0.3, 0.3 elseif f >= 0.75 then r, g, b = 0.85, 0.7, 0.3 end
    list:drawRect(bx, y + 6, BAR_W, FONT_HGT - 4, 0.35, 0.2, 0.2, 0.2)
    if f > 0 then list:drawRect(bx, y + 6, math.max(1, math.floor(BAR_W * f)), FONT_HGT - 4, 0.9, r, g, b) end
    local ft = fillText(row)
    list:drawText(ft, right - getTextManager():MeasureStringX(FONT, ft), y + 4 + FONT_HGT, 0.75, 0.75, 0.75, 1, FONT)
    -- left: title + PRIMARY, then what it holds and where
    local title = row.title
    if row.primary then title = title .. "   PRIMARY" end
    list:drawText(title, 10, y + 4, 1, 1, 1, 1, FONT)
    local tw = getTextManager():MeasureStringX(FONT, title)
    local tr, tg, tb = 0.6, 0.85, 0.6
    if row.kind == "general" then tr, tg, tb = 0.65, 0.65, 0.65 end
    list:drawText(row.tagText, 10 + tw + 16, y + 4, tr, tg, tb, 1, FONT)
    list:drawText(whereText(row) .. "   " .. row.items .. " items", 10, y + 4 + FONT_HGT, 0.6, 0.6, 0.7, 1, FONT)
    return y + item.height
end

function UI:picked()
    local it = self.list.items and self.list.items[self.list.selected]
    return it and it.item or nil
end

-- the picked box glows in the world while the window is open (cleared on pick change, refresh and close)
function UI:light(row)
    if self.litObj then
        local o = self.litObj
        pcall(function() o:setHighlighted(false) end)
        self.litObj = nil
    end
    if row and row.obj then
        local o = row.obj
        pcall(function()
            local hc = getCore():getGoodHighlitedColor()
            if hc then o:setHighlightColor(hc) end
            o:setHighlighted(true, false)
        end)
        self.litObj = o
    end
end

function UI:refresh(keepRow)
    local p = player0()
    local rows = {}
    if p then
        local ok, r = pcall(S.list, p)
        if ok and r then rows = r else print(TAG .. "overview scan failed: " .. tostring(r)) end
    end
    self.rows = rows
    self.list:clear()
    self.list.selected = 0
    local full, tagged, prim = 0, 0, 0
    for _, row in ipairs(rows) do
        local it = self.list:addItem(row.title, row)
        if keepRow and row.c == keepRow.c then self.list.selected = it.itemindex end
        if row.fill >= 0.95 then full = full + 1 end
        if row.kind == "tagged" then tagged = tagged + 1 end
        if row.primary then prim = prim + 1 end
    end
    if #rows == 0 then
        self.summary:setName("No storage found. Stand in the base (or set it in the Empire menu) and press Refresh.")
    else
        self.summary:setName(#rows .. " boxes: " .. tagged .. " tagged, " .. prim .. " PRIMARY, " .. full .. " full")
    end
    local nh = S.noHome()
    if #nh > 0 then
        local names, n = noHomeText(nh)
        self.noHomeLabel:setName("Last sort: " .. n .. " items had no box of their own: " .. names)
    else
        self.noHomeLabel:setName("Last sort: every item had a box of its own.")
    end
    self.fixBtn:setEnable(#nh > 0)
    self:light(self:picked())
    self:updateButtons()
end

function UI:updateButtons()
    local row = self:picked()
    local can = row ~= nil and row.canTag
    for _, node in ipairs(self.tree) do
        local g = node.group
        local on, all, lines = 0, #g[2], {}
        for k, cat in ipairs(g[2]) do
            local has = row ~= nil and row.tags ~= nil and row.tags[cat] == true
            if has then on = on + 1 end
            local lb = node.leaves[k]
            lb:setTitle((has and "[x] " or "[ ] ") .. ((S.PRETTY and S.PRETTY[cat]) or cat))
            lb:setEnable(can)
            lines[#lines + 1] = (has and "[x] " or "[ ] ") .. ((S.PRETTY and S.PRETTY[cat]) or cat)
        end
        local mark = (on == all) and "[x] " or (on > 0 and "[-] " or "")
        local title = mark .. "All " .. g[1]:lower()
        if on > 0 and on < all then title = title .. "  (" .. on .. " of " .. all .. ")" end
        node.btn:setTitle(title)
        node.btn:setEnable(can)
        pcall(function() node.btn:setTooltip(table.concat(lines, " <LINE> ")) end)   -- hover: which kinds are on
    end
    self.primaryBtn:setTitle((row and row.primary) and "PRIMARY: on (click: off)" or "PRIMARY: off (click: on)")
    self.primaryBtn:setEnable(can)
    self.clearBtn:setEnable(can and row.tags ~= nil)
end

function UI:onPick(row)
    self:light(row)
    self:updateButtons()
end

-- after a retag: rescan (the row's tag, kind and order may change) and keep the same box picked
function UI:retag(what)
    local row = self:picked()
    if not row or not row.canTag then return end
    local ok, err = pcall(S.retag, row.c, what)
    if not ok then print(TAG .. "retag failed: " .. tostring(err)); return end
    local p = player0()
    if p then
        if what == "primary" then halo(p, (not row.primary) and "PRIMARY: fills first" or "PRIMARY off", not row.primary)
        elseif what == "clear" then halo(p, "Tag cleared: takes anything", false) end
    end
    self:refresh(row)
end

function UI:onGroup(b) self:retag(b.group) end
function UI:onLeaf(b) self:retag(b.cat) end
-- + / - on a group row: open its single kinds (closing any other group), or close them
function UI:onOpen(b)
    local name = b.node.group[1]
    self.openGroup = (self.openGroup ~= name) and name or nil
    self:layout()
    self:updateButtons()
end
function UI:onPrimary() self:retag("primary") end
function UI:onClear() self:retag("clear") end

function UI:onFix()
    local p = player0(); if not p then return end
    local row = self:picked()
    local ok, err = pcall(S.fixNoHome, p, nil, nil)
    if not ok then print(TAG .. "no-home fix failed: " .. tostring(err)) end
    self:refresh(row)
end

function UI:onRefresh() self:refresh(self:picked()) end

function UI:close()
    self:light(nil)
    self:setVisible(false)
    self:removeFromUIManager()
    if UI.instance == self then UI.instance = nil end
end

function UI:new(x, y, playerNum)
    local o = ISCollapsableWindow.new(self, x, y, WIN_W, 600)
    o.playerNum = playerNum or 0
    o.title = "Empire Storage"
    o:setResizable(false)
    return o
end

function EmpireSortAll.overviewRefresh()
    if UI.instance then UI.instance:refresh(UI.instance:picked()) end
end

function EmpireSortAll.openOverview(player)
    if UI.instance then pcall(function() UI.instance:close() end) end
    local pn = 0
    pcall(function() pn = player and player:getPlayerNum() or 0 end)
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
    end)
    if not ok then print(TAG .. "could not open the storage overview: " .. tostring(err)); return false end
    return true
end

print("[EmpireSortAll] Storage overview loaded: Empire menu > Storage overview; a sort that leaves items without a box offers to tag one")
