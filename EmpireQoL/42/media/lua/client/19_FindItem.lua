-- ============================================================
-- Empire Find Item  v2
-- Numpad 2 outside a base (or the Empire menu) -> type a name, press Enter.
-- (29 Nov 2026: inside a base Numpad 2 opens the Base storage window instead, 52_BaseStorage.lua: search, take, drop.)
-- Scans EVERY storage within RADIUS tiles, all floors, HIGHLIGHTS each
-- container holding a match green, and reports count + distance/direction.
-- Highlights auto-clear after a while, or on the next search.
-- READ-ONLY locator: it never moves or touches a single item.
-- ============================================================

local RADIUS       = 14       -- a touch wider than Smart Sort's 12
local HIGHLIGHT_MS = 30000    -- auto-clear the glow after 30s
local FIND_KEY     = Keyboard.KEY_NUMPAD2   -- numpad 2 = find item in base (NumLock ON)

local litObjects = {}         -- objects we've lit up
local clearAt    = nil        -- timestamp to auto-clear at
local armClear               -- forward decl: arms the expiry handler only while highlights are lit
local activeMatch = nil       -- function(item)->bool while a find is live; tints matching rows in any open container

-- D: clear the green row-tint inside any open loot/inventory window
local function clearPaneHighlights()
    local pages = {}
    pcall(function() pages[#pages+1] = getPlayerLoot(0) end)
    pcall(function() pages[#pages+1] = getPlayerInventory(0) end)
    for _, page in ipairs(pages) do
        if page and page.inventoryPane then
            pcall(function() page.inventoryPane:setItemsToHighlight(page, nil) end)
        end
    end
end

local function clearHighlights()
    for _, o in ipairs(litObjects) do
        pcall(function() o:setHighlighted(false) end)
    end
    litObjects = {}
    clearAt = nil
    activeMatch = nil
    pcall(clearPaneHighlights)
end

-- D: when a container is open during a live find, tint the rows that match.
-- Uses vanilla ISInventoryPane:setItemsToHighlight (auto-clears when the window closes).
local function applyHighlight(page)
    if not activeMatch or not page or not page.inventoryPane then return end
    local pane = page.inventoryPane
    local inv = pane.inventory
    if not inv then return end
    local items = nil
    pcall(function() items = inv:getItems() end)
    if not items then return end
    local map, any = {}, false
    for i = 0, items:size() - 1 do
        local it = items:get(i)
        local ok = false
        pcall(function() ok = activeMatch(it) end)
        if ok then map[it] = true; any = true end
    end
    if any then
        pcall(function() pane:setItemsToHighlight(page, map) end)
    else
        pcall(function() pane:setItemsToHighlight(page, nil) end)
    end
end

-- re-tint whatever's open right now (called at the end of a find)
local function applyHighlightToOpen()
    pcall(function() applyHighlight(getPlayerLoot(0)) end)
    pcall(function() applyHighlight(getPlayerInventory(0)) end)
end

-- 8-way compass from player to a square (PZ: +x = east, +y = south)
local function compass(dx, dy)
    local ns = ""
    if dy <= -3 then ns = "N" elseif dy >= 3 then ns = "S" end
    local ew = ""
    if dx >= 3 then ew = "E" elseif dx <= -3 then ew = "W" end
    local c = ns .. ew
    if c == "" then return "right next to you" end
    return c
end

-- collect every container within RADIUS on every floor (mirrors Smart Sort's scan)
local function nearbyContainers(player)
    local out = {}
    local sq = player:getCurrentSquare()
    if not sq then return out, 0, 0 end
    local cell = getCell()
    local px, py = sq:getX(), sq:getY()
    local seen = {}
    -- scan basements too (negative z). This used to start at 0, so a crate sitting in a
    -- container down in the police-station basement was never scanned -> "nothing found"
    -- even when it was right next to you.
    for z = -8, 8 do
        for x = px - RADIUS, px + RADIUS do
            for y = py - RADIUS, py + RADIUS do
                local s = cell:getGridSquare(x, y, z)
                if s then
                    local objs = s:getObjects()
                    for i = 0, objs:size() - 1 do
                        local obj = objs:get(i)
                        -- every container of the object: a fridge's freezer is its second one
                        for ci = 0, obj:getContainerCount() - 1 do
                            local c = obj:getContainerByIndex(ci)
                            if c and not seen[c] then
                                seen[c] = true
                                out[#out + 1] = { c = c, obj = obj, x = x, y = y }
                            end
                        end
                    end
                end
            end
        end
    end
    return out, px, py
end

-- match query against the item's display name AND its script type (so "lighter"
-- hits both the readable name and the raw "Lighter" type, modded items included)
local function itemMatches(it, q)
    local hit = false
    pcall(function()
        local n = (it:getName() or ""):lower()
        local t = (it:getType() or ""):lower()
        -- fast path: whole phrase appears in name or type
        if n:find(q, 1, true) or t:find(q, 1, true) then hit = true; return end
        -- multi-word fallback: every word in the query must appear (any order) across
        -- name+type combined, so "double bed" matches "Bed (Double, Black Frame)" etc.
        local hay = n .. " " .. t
        local any = false
        for w in q:gmatch("%S+") do
            any = true
            if not hay:find(w, 1, true) then return end   -- a word missing -> no match
        end
        if any then hit = true end
    end)
    return hit
end

local function doFind(player, query)
    if not player then player = getSpecificPlayer(0) end
    if not player or not query then return end
    query = tostring(query):gsub("^%s+", ""):gsub("%s+$", ""):lower()
    if query == "" then clearHighlights(); return end

    clearHighlights()
    activeMatch = function(it) return itemMatches(it, query) end

    local stores, px, py = nearbyContainers(player)
    local hc = nil
    pcall(function() hc = getCore():getGoodHighlitedColor() end)

    local spots, total = {}, 0
    for _, st in ipairs(stores) do
        local n, items = 0, nil
        pcall(function() items = st.c:getItems() end)
        if items then
            for i = 0, items:size() - 1 do
                local it = items:get(i)
                if itemMatches(it, query) then n = n + 1 end
                -- a bag sitting in the crate: look inside it too (one level)
                if instanceof(it, "InventoryContainer") then
                    local inner = nil
                    pcall(function() inner = it:getInventory():getItems() end)
                    if inner then for k = 0, inner:size() - 1 do if itemMatches(inner:get(k), query) then n = n + 1 end end end
                end
            end
        end
        if n > 0 then
            total = total + n
            pcall(function()
                if hc then st.obj:setHighlightColor(hc) end
                st.obj:setHighlighted(true, false)
            end)
            litObjects[#litObjects + 1] = st.obj
            local dx, dy = st.x - px, st.y - py
            local dist = math.floor(math.sqrt(dx * dx + dy * dy) + 0.5)
            local ct = ""; pcall(function() ct = st.c:getType() or "" end)
            spots[#spots + 1] = { n = n, dist = dist, dir = compass(dx, dy), ct = ct }
        end
    end

    if total == 0 then
        activeMatch = nil   -- nothing lit: stop tinting rows on every inventory refresh
        HaloTextHelper.addTextWithArrow(player, "No '" .. query .. "' in storage within " .. RADIUS .. " tiles", "[br/]", false, HaloTextHelper.getColorRed())
        player:Say("No " .. query .. " stored nearby.")
        return
    end

    HaloTextHelper.addTextWithArrow(player, "FOUND " .. total .. " '" .. query .. "' in " .. #spots .. " spot(s) - lit green", "[br/]", false, HaloTextHelper.getColorGreen())
    table.sort(spots, function(a, b) return a.dist < b.dist end)
    print("[EmpireFind] query='" .. query .. "' total=" .. total .. " spots=" .. #spots)
    for _, s in ipairs(spots) do
        print(string.format("[EmpireFind]   %dx in %s - %d tiles %s", s.n, (s.ct ~= "" and s.ct or "container"), s.dist, s.dir))
    end
    local nr = spots[1]
    player:Say(string.format("Found %d. Nearest: %d in a %s, %d tiles %s.", total, nr.n, (nr.ct ~= "" and nr.ct or "container"), nr.dist, nr.dir))

    clearAt = getTimestampMs() + HIGHLIGHT_MS
    if armClear then armClear() end
    pcall(applyHighlightToOpen)
end

-- ---- text-input prompt ----
local function onPromptClick(target, button)
    if button.internal ~= "OK" then return end
    local txt = ""
    pcall(function() txt = button.parent.entry:getText() end)
    pcall(function() doFind(getSpecificPlayer(0), txt) end)
end

local function openPrompt()
    local player = getSpecificPlayer(0)
    if not player or player:isDead() then return end
    local modal = ISTextBox:new(0, 0, 340, 120, "Find item in base (name or part of it):", "", nil, onPromptClick, 0)
    modal:initialise()
    -- Enter submits, exactly like clicking OK. ISTextEntryBox:onCommandEntered is the
    -- engine's Return hook -- empty by default, which is why you had to click OK. We route
    -- it through the normal OK button (modal.yes, internal="OK") so it also closes the box.
    pcall(function()
        modal.entry.onCommandEntered = function()
            pcall(function() modal:onClick(modal.yes) end)
        end
    end)
    modal:addToUIManager()
    pcall(function() modal:setAlwaysOnTop(true) end)
end

EmpireQoL_FindPrompt = openPrompt   -- the Empire menu (21_EmpireMenu.lua) opens the same prompt as Numpad 2

-- Light these objects green for HIGHLIGHT_MS, the same glow as a find (52_BaseStorage "Light the boxes").
-- match(item) -> bool tints the matching rows in any container window you open meanwhile. Returns how many lit.
function EmpireQoL_LightBoxes(objs, match)
    clearHighlights()
    local hc = nil
    pcall(function() hc = getCore():getGoodHighlitedColor() end)
    for _, o in ipairs(objs or {}) do
        local ok = pcall(function()
            if hc then o:setHighlightColor(hc) end
            o:setHighlighted(true, false)
        end)
        if ok then litObjects[#litObjects + 1] = o end
    end
    if #litObjects == 0 then return 0 end
    activeMatch = match
    clearAt = getTimestampMs() + HIGHLIGHT_MS
    if armClear then armClear() end
    pcall(applyHighlightToOpen)
    return #litObjects
end

-- ---- triggers ----
-- Numpad 2: in a base it opens the Base storage window (52_BaseStorage: search, take, drop); anywhere else it is
-- this find-nearby prompt (a loot site, a town).
local function onKeyPressed(key)
    if key ~= FIND_KEY then return end
    local took = false
    if EmpireBaseStorage and EmpireBaseStorage.handleKey then
        local ok, res = pcall(EmpireBaseStorage.handleKey, getSpecificPlayer(0))
        took = ok and res == true
    end
    if not took then pcall(openPrompt) end
end
Events.OnKeyPressed.Add(onKeyPressed)


-- 42.22 perf pass: this used to be a permanent per-frame OnTick handler. It now exists only
-- while a find highlight is lit (armed by the two places that set clearAt) and removes itself
-- once the highlights are cleared, so an idle game pays nothing for it.
local tickArmed = false
local function onTick()
    if not clearAt then
        Events.OnTick.Remove(onTick); tickArmed = false
        return
    end
    if getTimestampMs() >= clearAt then pcall(clearHighlights) end   -- sets clearAt=nil; removed next tick
end
armClear = function()
    if not tickArmed then tickArmed = true; Events.OnTick.Add(onTick) end
end

-- D: every time a loot/inventory window finishes refreshing (open a container,
-- switch tab, proximity remerge), re-tint the rows matching the live find.
local function onWindowRefresh(page, state)
    if state ~= "end" then return end
    if not activeMatch then return end
    pcall(function() applyHighlight(page) end)
end
Events.OnRefreshInventoryWindowContainers.Add(onWindowRefresh)

print("[EmpireFind] v2 loaded. Numpad 2 or the Empire menu -> 'Find item in base...' (Enter submits). Lights up nearby storage holding the item; auto-clears in " .. (HIGHLIGHT_MS / 1000) .. "s.")
