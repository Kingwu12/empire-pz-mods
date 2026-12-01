-- EmpireQoL :: 44_CraftFromBase.lua (v2) -- build & craft straight from nearby storage
-- v1 sourced containers ONLY from EmpireBaseCache, which needs the base to be
-- registered in EmpireBases -- King's isn't (or the marker misses the workshop), so
-- every shim silently no-op'd. v2: cache first, then PROXIMITY FALLBACK -- scan all
-- containers within RADIUS tiles on every floor (the sorter/FindItem pattern), cached
-- for a short TTL. Works anywhere your storage physically is, no registry required.
--
-- Scoped shims (unchanged): swap ISInventoryPaneContextMenu.getContainers only for
-- the duration of the build/craft panel methods. The global stays vanilla -- that's
-- what keeps right-click menus lag-free.
--
-- FEWER BOXES FOR THE BUILD WINDOW (1 Dec 2026). King: "for base storage... why does it have to keep scanning? surely
-- we can basically treat the whole base as one and jsut take and do things right? does that make even crafting and
-- building better?" The build windows were handed all ~550 base boxes, and the game re-reads every item in every box
-- it is handed on each refresh (BaseCraftingLogic.setContainers -> CraftRecipeManager.getAllItemsFromContainers, top
-- level items only). Now the build windows (ISBuildPanel, ISEntityBuildMenu, NB_BuildingPanel) get only the base boxes
-- holding at least one item some build recipe can use, tools included, plus any box the index has not read (excluded
-- boxes such as production nodes included) or that holds more items than when it was read. The item
-- set is worked out once at game start from the game's own recipe data: ScriptManager.getAllBuildableRecipes() (the
-- same list BuildLogic.getAllBuildableRecipes hands the vanilla build panel), each recipe's getInputs() and
-- getToolBoth/Right/Left(), and InputScript.getPossibleInputItems() (filled in OnPostWorldDictionaryInit: explicit
-- items, every item of each tag, and for "any item" inputs every item that fits). The craft windows keep every box.
-- When the index is stale (items moved since its last rebuild) the build window keeps every box until it catches up.
-- The quartermaster now reports what it took (EmpireBaseCache.noteConsumed) instead of marking the index stale, and a
-- click that comes up short rebuilds the index once and tries again (EmpireBaseCache.rebuildIfShort).
-- NOT verified in the real game: how much the shorter list saves per refresh (the console line "build window: N of M
-- base boxes" gives the counts), what the per-refresh size check on the left-out boxes costs (one getItems():size()
-- each), and that every modded build recipe lists its inputs through the same InputScript.

local DEBUG    = false   -- true: per-refresh and per-craft telemetry lines in console.txt
local RADIUS   = 16
local TTL_MS   = 10000
local REFRESH_PROX_MS = 60000   -- panel refreshes accept a proximity list up to a minute old (same 8-tile cell)
local _cache, _cacheKey, _cacheAt = nil, nil, 0
EmpireQoL_ProximityRadius = RADIUS   -- 47's "no base set" halo names the radius

-- Quartermaster stamp. The consume-time rescue and the manual-input remap further down are ONLY
-- for crafts that went through the quartermaster (QM fetched items from base storage onto the
-- player). A vanilla double-click ("open box") is NOT one of them: its manual selection is the
-- exact item the player clicked and must be left alone. 28 Nov 2026: the rescue ran on every craft
-- (canPerform reads false at consume time even when the craft works), dropped to auto-select, and
-- tag inputs such as marzguns:ammobox20 then matched ANY caliber, so opening a 7.62 box opened a
-- .223 box instead.
local QM_WINDOW_MS = 120000
local _qmStamp, _qmRecipeName = 0, nil
local function qmCraftFresh(logic)
    if (getTimestampMs() - _qmStamp) > QM_WINDOW_MS then return false end
    if not _qmRecipeName then return true end
    local nm = nil
    pcall(function() nm = logic and logic:getRecipe() and logic:getRecipe():getName() end)
    return nm == nil or nm == _qmRecipeName
end

local function proximityContainers(player, maxAge)
    local sq = player and player:getSquare()
    if not sq then return nil end
    local px, py = sq:getX(), sq:getY()
    local key = math.floor(px / 8) .. ":" .. math.floor(py / 8)
    local now = getTimestampMs()
    if _cache and _cacheKey == key and (now - _cacheAt) < (maxAge or TTL_MS) then return _cache end
    local out, seen = {}, {}
    local cell = getCell()
    for z = 0, 7 do
        for x = px - RADIUS, px + RADIUS do
            for y = py - RADIUS, py + RADIUS do
                local s = cell:getGridSquare(x, y, z)
                if s then
                    local objs = s:getObjects()
                    if objs then
                        for i = 0, objs:size() - 1 do
                            local o = objs:get(i)
                            local n = 0
                            pcall(function() n = o:getContainerCount() or 0 end)
                            if n and n > 0 then
                                for ci = 0, n - 1 do
                                    local c = nil
                                    pcall(function() c = o:getContainerByIndex(ci) end)
                                    if c and not seen[c] then seen[c] = true; out[#out+1] = c end
                                end
                            else
                                -- objects without getContainerCount (or reporting 0): single-container path
                                local c = nil
                                pcall(function() c = o:getContainer() end)
                                if c and not seen[c] then seen[c] = true; out[#out+1] = c end
                            end
                        end
                    end
                end
            end
        end
    end
    _cache, _cacheKey, _cacheAt = out, key, now
    return out
end

-- a + the boxes of b that a does not have (a new list; nil-safe)
local function union(a, b)
    if not b or #b == 0 then return a end
    local out, seen = {}, {}
    for _, c in ipairs(a) do out[#out + 1] = c; seen[c] = true end
    for _, c in ipairs(b) do if c and not seen[c] then out[#out + 1] = c; seen[c] = true end end
    return out
end

-- Shared source: cache when the base registry knows where we are, proximity otherwise.
-- REACH (30 Nov 2026): within EmpireBases.REACH tiles outside the base, the base's live boxes PLUS the boxes within
-- RADIUS of you (a crate set down by the wall you are building). EmpireBaseCache.getNear says which.
-- Exported: 45_MechanicFromBase (and anything else) reuses this exact source.
function EmpireQoL_BaseContainers(player)
    local out, outside = nil, false
    pcall(function()
        if EmpireBaseCache then
            local cache = nil
            if EmpireBaseCache.getNear then cache = EmpireBaseCache.getNear() elseif EmpireBaseCache.get then cache = EmpireBaseCache.get() end
            if cache and cache.containers and #cache.containers > 0 then out = cache.containers; outside = cache.outside == true end
        end
    end)
    if out and not outside then return out end
    local p = player
    if not p then pcall(function() p = getSpecificPlayer(0) end) end
    local prox = nil
    pcall(function() prox = proximityContainers(p) end)
    if out then return union(out, prox) end
    return prox
end

-- Cheap source for panel REFRESH paths (29 Nov 2026). ISBuildPanel:update refreshes its containers
-- whenever the player moves, and the Neat panels on every stop; going through EmpireBaseCache.get()
-- there re-swept the base after every item move. peek() never rebuilds: it hands back the last-built
-- container list, and the panel reads item counts live from those containers, so the counts stay
-- right. Build / craft CLICKS still use EmpireQoL_BaseContainers (get(), rebuilds when dirty).
function EmpireQoL_BaseContainersCached(player)
    local p = player
    if not p and getSpecificPlayer then p = getSpecificPlayer(0) end
    if not p then return nil end
    local base, outside = nil, false
    if EmpireBases and EmpireBases.nearBase then base, outside = EmpireBases.nearBase(p)
    elseif EmpireBases and EmpireBases.activeBase then base = EmpireBases.activeBase(p) end
    -- 1 Dec 2026: a refresh also starts a background rebuild when one is due (a slice per tick, never in one go), so the
    -- list catches up with moved items without a click having to rebuild it.
    local function warm() if EmpireBaseCache and EmpireBaseCache.warm then pcall(EmpireBaseCache.warm) end end
    if base and not outside then
        local c = EmpireBaseCache and EmpireBaseCache.peek and EmpireBaseCache.peek()
        if c and c.base == base.name and c.containers and #c.containers > 0 then warm(); return c.containers end
        return EmpireQoL_BaseContainers(p)   -- first read in this base: build the index once
    end
    local ok, prox = pcall(proximityContainers, p, REFRESH_PROX_MS)
    if not ok then prox = nil end
    if base then   -- within REACH outside the base: its live boxes (last-built index) plus the ones by you
        local c = EmpireBaseCache and EmpireBaseCache.peekNear and EmpireBaseCache.peekNear()
        if c and c.base == base.name and c.containers and #c.containers > 0 then warm(); return union(c.containers, prox) end
        return EmpireQoL_BaseContainers(p)   -- first read near this base: build the index once
    end
    return prox
end

local _lastNote = 0
-- v13 (29 Nov 2026): true while a build is being paid for (ISBuildIsoEntity.create below). The base shelves must stay
-- out of the build's container list then, or the game refuses the whole build as "container too far".
local _consumeHold = false

-- NEAT BATCH HOLD (30 Nov 2026, King: "im crafting but then it just nothing happens", and "when i try to do 20 earbuds
-- at once it takes 50 screw drivers into my inventory and makes my character walk somewhere").
-- Neat Crafting moves every input that is not in your main inventory there with the game's own transfer, and that
-- transfer WALKS to the box (luautils.haveToBeTransfered -> walkToContainer: clears the queue, queues a walk). Every
-- step of a Neat batch (quantity 1 included) refreshes its window through HandCraftPanel:updateContainers, and our shim
-- put the base shelves back into it, so Neat picked shelf copies and walked off to them. A walk that stops (no path,
-- another floor, a key, game speed above 2) drops the queue without telling Neat, and Neat gives the batch up 90 frames
-- later ("Recovering abandoned batch"): nothing made. Now the quartermaster fetches on the click, and from then until
-- the batch ends every window sees only what is in reach (what you carry, the boxes beside you): nothing to walk to.
-- The batch ends when Neat clears craftTimes and progressiveCraftBatch (every end path does, before its refresh).
-- A batch whose count has not moved for STALE_MS with nothing queued is let go (a window closed mid-batch).
local _ncBatch, _ncStarting, _ncCount, _ncCountAt = nil, false, nil, 0
local NC_STALE_MS = 300000
local function ncQueueBusy(p)
    local busy = false
    pcall(function()
        local q = ISTimedActionQueue.getTimedActionQueue(p.player)
        busy = q ~= nil and q.queue ~= nil and q.queue[1] ~= nil
    end)
    return busy
end
local function ncBatchLive()
    if _ncStarting then return true end
    local p = _ncBatch
    if not p then return false end
    if p.craftTimes or p.progressiveCraftBatch then
        local now = getTimestampMs()
        if p.craftTimes ~= _ncCount then _ncCount, _ncCountAt = p.craftTimes, now end
        if (now - _ncCountAt) < NC_STALE_MS or ncQueueBusy(p) then return true end
        print("[EmpireQoL] craft QM: Neat batch idle for " .. math.floor(NC_STALE_MS / 60000) .. " min with nothing queued: base storage back in the craft window")
    else
        print("[EmpireQoL] craft QM: Neat batch ended: base storage back in the craft window")
    end
    _ncBatch, _ncCount = nil, nil
    return false
end

-- BUILD ITEM SET (1 Dec 2026, see the header): every item type a build recipe can take, tools included. nil = unknown
-- (the recipe data could not be read): the build windows then keep every base box.
local _buildTypes = nil
local function buildItemTypes()
    local set, types, recipes, failed = {}, 0, 0, 0
    local ok, err = pcall(function()
        local list = getScriptManager():getAllBuildableRecipes()
        for i = 0, list:size() - 1 do
            local r = list:get(i)
            recipes = recipes + 1
            local function add(input)
                if not input then return end
                local possible = input:getPossibleInputItems()
                if not possible then return end
                for m = 0, possible:size() - 1 do
                    local ft = possible:get(m):getFullName()
                    if ft and not set[ft] then set[ft] = true; types = types + 1 end
                end
            end
            local okR = pcall(function()
                add(r:getToolBoth()); add(r:getToolRight()); add(r:getToolLeft())
                local ins = r:getInputs()
                for k = 0, ins:size() - 1 do add(ins:get(k)) end
            end)
            if not okR then failed = failed + 1 end
        end
    end)
    -- a recipe that could not be read might need anything: then no filter at all
    if not ok or recipes == 0 or types == 0 or failed > 0 then
        print("[EmpireQoL] CraftFromBase: build recipe items not readable (" .. tostring(ok and (failed .. " of " .. recipes .. " recipes failed") or err)
            .. "): the build window keeps every base box")
        return nil
    end
    print("[EmpireQoL] CraftFromBase: build window item set: " .. types .. " item types from " .. recipes .. " build recipes")
    return set
end

-- The base boxes a build window needs: those holding a build item, any box the index has not read (a crate set down
-- since, a box by you outside the base, a production node or crew job crate the index leaves out), and any box that
-- holds more items than when the index read it (1 Dec 2026 review: something put items in without a transfer the
-- index sees, such as a fallen survivor's kit going back to base). Every box while the index is stale or the item set
-- is unknown. The cut boxes' sizes are looked at on every refresh (one call per box, items are not read).
local _bf = { src = nil, res = nil, out = nil, cut = nil }
local _bfNote = nil
local function grew(c, n)
    local items = c:getItems()
    return items ~= nil and items:size() > n
end
local function buildBoxes(extra)
    if not _buildTypes or not (EmpireBaseCache and EmpireBaseCache.containersHolding) then return extra end
    local h = nil
    pcall(function() h = EmpireBaseCache.containersHolding(_buildTypes) end)
    if not h then return extra end
    local known = h.known
    if _bf.src == extra and _bf.res == h then
        local fresh = true
        local okc = pcall(function()
            local cut = _bf.cut
            for i = 1, #cut do if grew(cut[i], known[cut[i]]) then fresh = false; break end end
        end)
        if okc and fresh then return _bf.out end
    end
    local out, cut = {}, {}
    local ok = pcall(function()
        for _, c in ipairs(extra) do
            local n = known[c]
            if h.holding[c] or not n or grew(c, n) then out[#out + 1] = c else cut[#cut + 1] = c end
        end
    end)
    if not ok then return extra end
    _bf.src, _bf.res, _bf.out, _bf.cut = extra, h, out, cut
    local note = #out .. "/" .. #extra
    if note ~= _bfNote then
        _bfNote = note
        print("[EmpireQoL] CraftFromBase: build window: " .. #out .. " of " .. #extra .. " base boxes (the rest hold nothing a build recipe uses)")
    end
    return out
end

local function augment(list, live, build)
    if _consumeHold then return list end
    if ncBatchLive() then return list end
    local extra = nil
    if live then extra = EmpireQoL_BaseContainers(nil) else extra = EmpireQoL_BaseContainersCached(nil) end
    if build and extra then extra = buildBoxes(extra) end
    if not list or not extra then return list end
    pcall(function()
        local seen, added = {}, 0
        for i = 0, list:size() - 1 do seen[list:get(i)] = true end
        for _, c in ipairs(extra) do
            if c and not seen[c] then list:add(c); seen[c] = true; added = added + 1 end
        end
        local now = getTimestampMs()
        if DEBUG and added > 0 and (now - _lastNote) > 5000 then
            _lastNote = now
            print("[EmpireQoL] CraftFromBase: +" .. added .. " storage containers visible to this panel")
        end
    end)
    return list
end

-- BUILD QUARTERMASTER: Neat resolves build TOOLS strictly from the player's own
-- inventory (getAllTypeEvalRecurse on inventory), and consume is only reliable with
-- everything on you. So on build click, BEFORE the ghost cursor is created, pull the
-- selected recipe's missing tools AND input materials from base storage into the
-- player's inventory. Instant move, same pattern as the mechanics quartermaster.
-- Exported: one quartermaster for every window. Pulls the recipe's tools + input
-- materials (x times, for batch crafts) from base storage into the player's inventory.
-- 30 Nov 2026: a tool the recipe keeps (screwdriver, saw: mode:keep) serves every craft of a batch, so it is fetched
-- once, and only when you carry none (20 earbuds fetched 20+ screwdrivers before). picked = the items the craft window
-- had chosen (its picker or the game's own pick): one of those on a base shelf is fetched itself, and more copies come
-- in the types chosen first, so Neat's "same type as you picked" lock finds them on you.
-- 1 Dec 2026: retry = true on a real click (build placement, craft button). If the boxes of the last index come up
-- short, the index is rebuilt once (EmpireBaseCache.rebuildIfShort: only when it might be behind, once per recipe per
-- index) and the fetch runs again over the new boxes. Panel refreshes never pass it.
function EmpireQoL_FetchForRecipe(playerObj, recipe, times, picked, retry)
    if not playerObj or not recipe then return end
    times = times or 1
    local inv = playerObj:getInventory()
    local src = EmpireQoL_BaseContainers(playerObj)
    if not src or #src == 0 then return end
    local fetched = {}
    local taken = {}     -- { ft, c } per item taken out of a box (the base index is told, not re-swept)
    local short = false  -- some input could not be covered from these boxes
    local srcSet = {}
    local pickedTypes, pickedOnShelf = {}, {}
    local function readSource()
        srcSet, pickedOnShelf = {}, {}
        for _, c in ipairs(src) do srcSet[c] = true end
        if type(picked) == "table" then
            for _, it in ipairs(picked) do
                pcall(function()
                    local ft = it:getFullType()
                    if not ft then return end
                    pickedTypes[ft] = true
                    local c = it:getContainer()
                    if c and srcSet[c] then
                        pickedOnShelf[ft] = pickedOnShelf[ft] or {}
                        table.insert(pickedOnShelf[ft], it)
                    end
                end)
            end
        end
    end
    readSource()

    local function usesOf(it)
        local u = 1
        pcall(function()
            local c = it:getCurrentUses()
            if c and c > 0 then u = c end
        end)
        return u
    end
    -- recipe amounts are USES ("item 9 [Base.BlowTorch]" = 9 uses, not 9
    -- torches). Sum uses per carried item; non-drainables report 1 each.
    local function haveCount(ft)
        local n = 0
        pcall(function()
            local res = inv:getAllTypeRecurse(ft)
            if res then
                for i = 0, res:size() - 1 do
                    n = n + usesOf(res:get(i))
                end
            end
        end)
        return n
    end
    local function take(c, got, ft)
        local ok = pcall(function() c:Remove(got); inv:addItem(got) end)
        if not ok then return 0 end
        if EmpireAutoChores and EmpireAutoChores.hold then pcall(EmpireAutoChores.hold, got) end   -- taken from base: the auto sort leaves it on you
        local nm = ft
        pcall(function() nm = got:getDisplayName() end)
        fetched[#fetched + 1] = nm
        local gft = ft
        pcall(function() gft = got:getFullType() or ft end)
        taken[#taken + 1] = { ft = gft, c = c }
        return usesOf(got)
    end
    local function pullOne(ft)
        for _, c in ipairs(src) do
            local got = nil
            pcall(function()
                local items = c:getItems()
                for i = 0, items:size() - 1 do
                    local it = items:get(i)
                    if it and it:getFullType() == ft then got = it; break end
                end
            end)
            if got then
                local u = take(c, got, ft)
                if u > 0 then return u end
            end
        end
        return 0
    end
    -- the very item the window chose, while it still sits on a base shelf
    local function pullPicked(ft)
        local l = pickedOnShelf[ft]
        while l and #l > 0 do
            local it = table.remove(l, 1)
            local c = nil
            pcall(function() c = it:getContainer() end)
            if c and srcSet[c] then
                local u = take(c, it, ft)
                if u > 0 then return u end
            end
        end
        return 0
    end
    local function ensureInput(inputScript)
        if not inputScript then return end
        local possible = nil
        pcall(function() possible = inputScript:getPossibleInputItems() end)
        if not possible or possible:size() == 0 then return end
        local need = nil
        pcall(function() need = inputScript:getIntAmount() end)
        if (not need) or need < 1 then pcall(function() need = inputScript:getAmount() end) end
        if (not need) or need < 1 then need = 1 end
        -- a kept tool serves every repetition (Neat's own test: keep, nothing poured from it, nothing made into it)
        local pureKeep = false
        pcall(function()
            pureKeep = inputScript:isKeep() == true
            if pureKeep and inputScript:hasConsumeFromItem() then pureKeep = false end
            if pureKeep and inputScript:hasCreateToItem() then pureKeep = false end
        end)
        if not pureKeep then need = need * times end
        local have = 0
        local types = {}
        for m = 0, possible:size() - 1 do
            local ft = nil
            pcall(function() ft = possible:get(m):getFullName() end)
            if ft then types[#types + 1] = ft; have = have + haveCount(ft) end
        end
        local ordered = {}
        for _, ft in ipairs(types) do if pickedTypes[ft] then ordered[#ordered + 1] = ft end end
        for _, ft in ipairs(types) do if not pickedTypes[ft] then ordered[#ordered + 1] = ft end end
        local missing = need - have
        while missing > 0 do
            local pulled = 0
            for _, ft in ipairs(ordered) do
                pulled = pullPicked(ft)
                if pulled > 0 then break end
            end
            if pulled <= 0 then
                for _, ft in ipairs(ordered) do
                    pulled = pullOne(ft)
                    if pulled > 0 then break end
                end
            end
            if pulled <= 0 then break end
            missing = missing - pulled
        end
        if missing > 0 then short = true end
    end
    local function fetchAll()
        short = false
        pcall(function() ensureInput(recipe:getToolBoth()) end)
        pcall(function() ensureInput(recipe:getToolRight()) end)
        pcall(function() ensureInput(recipe:getToolLeft()) end)
        pcall(function()
            local ins = recipe:getInputs()
            for i = 0, ins:size() - 1 do
                local input = ins:get(i)
                local auto = false
                pcall(function() auto = input:isAutomationOnly() end)
                if not auto then ensureInput(input) end
            end
        end)
    end
    fetchAll()
    if short and retry and EmpireBaseCache and EmpireBaseCache.rebuildIfShort then
        local rn = "?"
        pcall(function() rn = tostring(recipe:getName()) end)
        local again = false
        pcall(function() again = EmpireBaseCache.rebuildIfShort("recipe:" .. rn) == true end)
        if again then
            taken = {}   -- the rebuilt index already counts what the first pass took
            local src2 = EmpireQoL_BaseContainers(playerObj)
            if src2 and #src2 > 0 then
                src = src2
                readSource()
                local before = #fetched
                fetchAll()
                print("[EmpireQoL] CraftFromBase: '" .. rn .. "' came up short with the last base index; rebuilt it and fetched "
                    .. (#fetched - before) .. " more" .. (short and " (still short)" or ""))
            end
        end
    end
    if #fetched > 0 then
        pcall(function()
            HaloTextHelper.addTextWithArrow(playerObj, "Quartermaster: " .. table.concat(fetched, ", "), "[br/]", true, HaloTextHelper.getColorGreen())
        end)
        print("[EmpireQoL] CraftFromBase: build quartermaster fetched " .. #fetched .. " item(s) to player")
        -- 1 Dec 2026: tell the index exactly what left which box (no re-sweep of the whole base per placement)
        pcall(function()
            if EmpireBaseCache and EmpireBaseCache.noteConsumed then
                for _, t in ipairs(taken) do EmpireBaseCache.noteConsumed(t.ft, 1, t.c) end
            elseif EmpireBaseCache and EmpireBaseCache.invalidate then
                EmpireBaseCache.invalidate()
            end
        end)
    end
    return #fetched
end

local function fetchForBuild(panel, retry)
    local playerObj = panel and panel.player
    if not playerObj then return end
    local recipe = nil
    pcall(function() recipe = panel.logic and panel.logic:getRecipe() end)
    if not recipe then return end
    EmpireQoL_FetchForRecipe(playerObj, recipe, 1, nil, retry)
end

-- live = true for click paths (build / place): they read the freshly rebuilt index. Refresh paths
-- (updateContainers, setSeeAllRecipe) read the cached list, see EmpireQoL_BaseContainersCached.
-- LAG HUNT (1 Dec 2026, King: "the game is lagging more and more could you spot what?"). In his console the worst
-- minutes of the session were floor building from base materials: the 1% low fell to 2-4 FPS while every placement
-- also rebuilt the base index (~100 ms for ~23,000 items). Which call costs the rest is not known, so the shimmed build
-- and craft calls and the consume-time resync time themselves: one line when a call takes more than SLOW_MS, at most
-- one line per SLOW_GAP_MS, naming the call and how many containers its list had.
local SLOW_MS, SLOW_GAP_MS = 100, 5000
local _slowAt = nil
local function slowNote(what, ms, list)
    if ms <= SLOW_MS then return end
    local now = getTimestampMs()
    if _slowAt and (now - _slowAt) < SLOW_GAP_MS then return end
    _slowAt = now
    local n = "?"
    if list ~= nil then
        pcall(function() n = tostring(type(list) == "table" and #list or list:size()) end)
    end
    print("[EmpireQoL] CraftFromBase: " .. what .. " took " .. ms .. " ms (" .. n .. " containers in its list)")
end

-- build = true for the build windows: their base boxes go through buildBoxes (see the header).
local function shim(klassName, methodName, live, build)
    local k = _G[klassName]
    if not k or type(k[methodName]) ~= "function" then
        print("[EmpireQoL] CraftFromBase: " .. klassName .. ":" .. methodName .. " not found -- skipped (game update?)")
        return
    end
    local origMethod = k[methodName]
    k[methodName] = function(self, ...)
        if DEBUG then
            local now = getTimestampMs()
            if (now - _lastNote) > 5000 then
                _lastNote = now
                local src = nil
                pcall(function() if live then src = EmpireQoL_BaseContainers(nil) else src = EmpireQoL_BaseContainersCached(nil) end end)
                print("[EmpireQoL] CraftFromBase: " .. klassName .. ":" .. methodName .. " fired; storage source = " .. tostring(src and #src or 0) .. " containers")
            end
        end
        local gc = ISInventoryPaneContextMenu.getContainers
        local lastList = nil
        ISInventoryPaneContextMenu.getContainers = function(...)
            lastList = augment(gc(...), live, build)
            return lastList
        end
        local t0 = getTimestampMs()
        local r = { pcall(origMethod, self, ...) }
        ISInventoryPaneContextMenu.getContainers = gc   -- always restore, even on error
        slowNote(klassName .. ":" .. methodName, getTimestampMs() - t0, lastList)
        if not r[1] then error(r[2]) end
        return r[2], r[3], r[4]
    end
    print("[EmpireQoL] CraftFromBase: shimmed " .. klassName .. ":" .. methodName)
end

-- INSTALL ONE TICK LATE: other mods (UI overhauls etc.) replace these same class
-- methods inside their own OnGameStart. If we install at OnGameStart too, load order
-- decides who survives. One tick later, everyone else has finished -- we wrap the winner.
Events.OnGameStart.Add(function()
    local installed = false
    local function install()
        if installed then return end
        installed = true
        Events.OnTick.Remove(install)
        _buildTypes = buildItemTypes()   -- once per game: the item types build recipes can use
        shim("ISBuildPanel", "updateContainers", false, true)        -- build menu material counts
        shim("ISBuildPanel", "createBuildIsoEntity", true, true)  -- build placement / consume start
        shim("ISHandCraftPanel", "updateContainers")    -- handcraft panel counts
        shim("ISHandCraftPanel", "setSeeAllRecipe")     -- recipe list refresh path
        shim("ISCraftLogicPanel", "updateContainers")   -- crafting-station logic panel
        -- v4: the sites ABOVE never fired in live play (telemetry-proven) -- world
        -- right-click Build clicks land in ISEntityBuildMenu.onBuildEntity.
        -- (29 Nov 2026: the ISCraftInputItems shim is gone -- 42.22 never builds that
        -- widget, vanilla and every installed mod included.)
        shim("ISEntityBuildMenu", "onBuildEntity", true, true)  -- LIVE: world build-menu click -> place/consume
        -- v5: King's ACTUAL windows are the Neat Rocco suite -- Neat_Building and
        -- Neat_Crafting replace the vanilla UIs entirely (telemetry: vanilla doors
        -- installed-but-silent, tuning window +52 proved the source is alive).
        -- Same getContainers chokepoint, the right classes this time:
        shim("NB_BuildingPanel", "updateContainers", false, true)        -- Neat build menu counts
        shim("NB_BuildingPanel", "createBuildIsoEntity", true, true)  -- Neat build place/consume
        shim("NC_CraftLogicPanel", "updateContainers")      -- Neat craft-station logic
        shim("NC_HandCraftPanel", "updateContainers")       -- Neat handcraft window
        -- v6: quartermaster fetch runs FIRST on build click, then the shimmed original
        local nb = _G["NB_BuildingPanel"]
        if nb and type(nb.createBuildIsoEntity) == "function" then
            local prev = nb.createBuildIsoEntity
            nb.createBuildIsoEntity = function(self, ...)
                -- v13: Neat Building calls this again from its "containers changed" listener while the build is
                -- being paid for; the fetch is done by then and a refresh here would put the base shelves back.
                if _consumeHold then return prev(self, ...) end
                -- a real start (no dontSetDrag) may rebuild the index once if it comes up short; the listener's
                -- refreshes (dontSetDrag = true) never do
                local dontSetDrag = ...
                pcall(function() fetchForBuild(self, dontSetDrag ~= true) end)
                -- re-resolve: the logic picked its input items BEFORE the fetch (they
                -- pointed at far base shelves and fail range checks at action time).
                -- Refreshing containers makes selection land on the items now carried.
                pcall(function() if self.updateContainers then self:updateContainers() end end)
                if DEBUG then pcall(function()
                    if self.logic and self.logic.canPerformCurrentRecipe then
                        print("[EmpireQoL] build QM: post-fetch canPerform = " .. tostring(self.logic:canPerformCurrentRecipe()))
                    end
                end) end
                return prev(self, ...)
            end
            print("[EmpireQoL] CraftFromBase: build quartermaster armed (tools + materials fetched from base on build click)")
        end
        -- v7: same quartermaster on the CRAFT button (handcraft + craft stations).
        -- startHandcraft carries the batch quantity, so batch crafts fetch enough.
        local ncap = _G["NC_CraftActionPanel"]
        if ncap and type(ncap.startHandcraft) == "function" then
            local prevSH = ncap.startHandcraft
            ncap.startHandcraft = function(self, force, craftTimes, ...)
                -- Neat turns the click down itself while a craft runs or the last batch is still putting things
                -- back: fetch nothing then (30 Nov 2026).
                local refused = true
                pcall(function()
                    refused = (not self.logic) or self.logic:isCraftActionInProgress() == true
                    if not refused and NC_VanillaInputTransfer and NC_VanillaInputTransfer.isReturningInputs
                        and NC_VanillaInputTransfer.isReturningInputs(self.player) then refused = true end
                end)
                if refused then return prevSH(self, force, craftTimes, ...) end
                local rec, fetchedN = nil, 0
                pcall(function()
                    rec = self.logic:getRecipe()
                    if rec then
                        local picked = {}
                        pcall(function()
                            local all = self.logic:getRecipeData():getAllInputItems()
                            for i = 0, all:size() - 1 do picked[#picked + 1] = all:get(i) end
                        end)
                        fetchedN = EmpireQoL_FetchForRecipe(self.player, rec, craftTimes or 1, picked, true) or 0
                        if fetchedN > 0 then
                            _qmStamp = getTimestampMs()
                            _qmRecipeName = nil
                            pcall(function() _qmRecipeName = rec:getName() end)
                        end
                    end
                end)
                -- From here until the batch ends the windows see only what is in reach (see NEAT BATCH HOLD), and
                -- the selection is picked again from it: the copies now on you, nothing for Neat to walk to.
                _ncBatch, _ncStarting, _ncCount, _ncCountAt = self, true, nil, getTimestampMs()
                pcall(function()
                    self.logic:setContainers(ISInventoryPaneContextMenu.getContainers(self.player))
                    if self.logic.refresh then self.logic:refresh() end
                end)
                if DEBUG then pcall(function()
                    if self.logic and self.logic.canPerformCurrentRecipe then
                        print("[EmpireQoL] craft QM: post-fetch canPerform = " .. tostring(self.logic:canPerformCurrentRecipe()))
                    end
                end) end
                local r = { pcall(prevSH, self, force, craftTimes, ...) }
                _ncStarting = false
                if r[1] and _ncBatch == self and (self.craftTimes or self.progressiveCraftBatch) then
                    _ncCount, _ncCountAt = self.craftTimes, getTimestampMs()
                    local rn = "?"
                    pcall(function() rn = tostring(rec and rec:getName() or "?") end)
                    print("[EmpireQoL] craft QM: Neat batch of " .. tostring(craftTimes or 1) .. " '" .. rn .. "', "
                        .. fetchedN .. " item(s) fetched; base storage out of the craft window until it ends")
                else
                    _ncBatch, _ncCount = nil, nil   -- Neat started nothing (or threw): nothing to hold
                end
                if not r[1] then error(r[2]) end
                return r[2], r[3]
            end
            print("[EmpireQoL] CraftFromBase: craft quartermaster armed (materials fetched from base on craft click, batch-aware)")
        end
        -- v9: CONSUME-TIME CONTAINER RESET. Telemetry proved canPerform=true at
        -- click but "ISBuildIsoEntity -> consume failed" at action completion:
        -- the logic rides to the build site carrying our AUGMENTED container list
        -- (base shelves included). performCurrentRecipe re-resolves inputs against
        -- that list and shelf items fail range validation at the build spot -- the
        -- fetched items on the player never get picked. Fix: right before consume,
        -- reset the logic to the vanilla in-range container set (player inventory
        -- is always in range; QM already put the materials there).
        -- v10 (29 Nov 2026, King: "literally just nothing is building... just animation goes off and
        -- nothing"). v9 alone never worked: console showed "canPerform = true" then "consume failed" on
        -- every build. The game jar says why. BuildLogic.performCurrentRecipe does NOT consume
        -- recipeData (what canPerform reads). It consumes recipeDataInProgress, a copy that
        -- startCraftAction took when the ghost was placed. The build window runs in manual-select mode
        -- (ISBuildWidgetIngredientsInputs sets it), so that copy holds the items picked while the panel
        -- still saw the base shelves. performCurrentRecipe also refuses the whole build if any container
        -- in the list is more than 2.5 tiles away (isContainersAccessible). Fix, right before consume:
        -- fetch anything still missing onto the player, keep only containers in reach, re-pick the
        -- inputs, then re-copy them into the in-progress data with startCraftAction(nil). The game's own
        -- server path makes that same call right before performCurrentRecipe.
        -- v11 (29 Nov 2026, King: "i just tried to build the crew beacon still doesnt work"). v10's console
        -- showed "canPerform = true" and then "consume failed" on all three beacon tries. The jar says why:
        -- in manual-select mode (the build window always sets it), startCraftAction does not copy the
        -- picked items. It copies BaseCraftingLogic.getMulticraftConsumedItemsFor(input), which keeps only
        -- items that are both picked AND in the multicraft list. performCurrentRecipe then consumes that
        -- copy (CraftRecipeData.consumeRecipeInputs uses InputScriptData.inputItems when no item list is
        -- passed), while canPerformCurrentRecipe tests the fresh picks. So the check passes and the
        -- consume finds nothing. Fix: for the consume, switch the logic to automatic inputs. Then
        -- performCurrentRecipe hands CraftRecipeData.perform the live item list of the containers in
        -- reach (allItems) and skips the stale copy. canPerformCurrentRecipe in that mode reads the same
        -- list, so the telemetry line now predicts the consume. The player's manual/auto choice is put back
        -- after the game's create. Also checked now: performCurrentRecipe first runs isContainersAccessible,
        -- which canPerform never does. Its rules (jar) are: vehicle part reachable, box within 2.5 tiles,
        -- and no built box locked by code or padlock without its key. inReach applies all three, and the
        -- telemetry asks the game itself.
        local function lockedAway(o, ch)
            local p = o:getParent()
            if not p or not instanceof(p, "IsoThumpable") then return false end
            if p:getLockedByCode() ~= 0 then return true end
            if p:isLockedByPadlock() and not ch:getInventory():haveThisKeyId(p:getKeyId()) then return true end
            return false
        end
        -- v12 (29 Nov 2026, King: "building still fucked i still can't build the crew station"). v11's console:
        -- "canPerform = true, containers accessible = false", so some container passed the rules copied above and
        -- still failed the game's own test. inReach now asks the game itself: BaseCraftingLogic.isContainersAccessible
        -- on a one-container list, for each container, and drops every one it refuses. The kept list then passes by
        -- construction. The dropped ones are named in the console (type and what holds it) for the next look.
        -- The copied rules stay only as the fallback when no logic is at hand.
        local function describe(c)
            local t = "?"
            pcall(function()
                local o = c:getOutermostContainer() or c
                local holder = "loose"
                local pa = o:getParent()
                if o:getVehiclePart() then holder = "vehicle"
                elseif pa then holder = tostring(pa:getObjectName() or "object") end
                t = tostring(c:getType()) .. "@" .. holder
            end)
            return t
        end
        local function inReach(ch, list, logic)
            local out, dropped, names = ArrayList.new(), 0, {}
            for i = 0, list:size() - 1 do
                local c = list:get(i)
                local ok = true
                if logic then
                    local one = ArrayList.new()
                    one:add(c)
                    ok = false
                    pcall(function() ok = logic:isContainersAccessible(one) == true end)
                else
                    pcall(function()
                        local o = c:getOutermostContainer() or c
                        local part = o:getVehiclePart()
                        if part and part:getVehicle() then
                            ok = part:getVehicle():canAccessContainer(part:getIndex(), ch) and true or false
                        elseif not part then
                            local sq = o:getSquare()
                            if sq and sq:DistToProper(ch) > 2.5 then ok = false end
                        end
                        if ok and lockedAway(o, ch) then ok = false end
                    end)
                end
                if ok then out:add(c) else dropped = dropped + 1; names[#names + 1] = describe(c) end
            end
            return out, dropped, names
        end
        -- v13 (29 Nov 2026, King: "i literally have all the items in my inventory... but i still can't build"). v12's
        -- console: 8 boxes in reach, none refused, and still "containers accessible = false". The list changed after
        -- we set it. BaseCraftingLogic.setContainers fires "onUpdateContainers" when the items it sees change; Neat
        -- Building's listener (NB_BuildingPanel:onLogicUpdateContainers) calls createBuildIsoEntity(true), and our own
        -- v6 hook on that ran updateContainers with the base shelves added (augment). So every reset we made put the
        -- far shelves straight back, and performCurrentRecipe's first step (isContainersAccessible) refused the build.
        -- Fix: _consumeHold is on for the whole create (augment and the v6 hook stand aside), and right before the
        -- game pays, the list it will check is tested again and anything it refuses is dropped (three passes at most).
        -- The materials are already on the player (the quartermaster fetched them), so nothing far is needed.
        local bie = _G["ISBuildIsoEntity"]
        if bie and type(bie.create) == "function" then
            local prevCreate = bie.create
            bie.create = function(self, ...)
                local tc = getTimestampMs()
                local restoreLogic, restoreManual = nil, nil
                _consumeHold = true
                pcall(function()
                    local ch = self.character
                    local logic = self.buildPanelLogic
                    if not ch or not logic then return end
                    local cheat = false
                    pcall(function() cheat = ch:isBuildCheat() end)
                    if cheat then return end   -- build cheat: the game consumes nothing
                    local recipe = self.craftRecipe or nil
                    if not recipe then pcall(function() recipe = logic:getRecipe() end) end
                    if recipe then pcall(EmpireQoL_FetchForRecipe, ch, recipe, 1, nil, true) end
                    local list, dropped, names = inReach(ch, ISInventoryPaneContextMenu.getContainers(ch), logic)
                    logic:setContainers(list)
                    local manual = logic:isManualSelectInputs()
                    if manual then
                        logic:setManualSelectInputs(false)   -- consume from the live list, not the stale copy
                        restoreLogic, restoreManual = logic, true
                    end
                    pcall(function() logic:autoPopulateInputs() end)
                    local synced = pcall(function() logic:startCraftAction(nil) end)
                    local readded, rnames = 0, {}
                    for _ = 1, 3 do
                        local all = false
                        pcall(function() all = logic:isContainersAccessible(logic:getContainers()) == true end)
                        if all then break end
                        local kept, d2, n2 = inReach(ch, logic:getContainers(), logic)
                        readded = readded + d2
                        for _, nm in ipairs(n2) do rnames[#rnames + 1] = nm end
                        logic:setContainers(kept)
                        pcall(function() logic:autoPopulateInputs() end)
                        synced = pcall(function() logic:startCraftAction(nil) end)
                    end
                    local ok, reach = nil, nil
                    pcall(function() ok = logic:canPerformCurrentRecipe() end)
                    pcall(function() reach = logic:isContainersAccessible(logic:getContainers()) end)
                    if ok == false and manual then
                        -- the live list can't pay for it either: hand the game back its own manual picks (v10 path)
                        logic:setManualSelectInputs(true)
                        restoreLogic = nil
                        pcall(function() logic:autoPopulateInputs() end)
                        synced = pcall(function() logic:startCraftAction(nil) end)
                    end
                    local rn = "?"
                    pcall(function() rn = tostring(recipe and recipe:getName() or "?") end)
                    local final = -1
                    pcall(function() final = logic:getContainers():size() end)
                    print("[EmpireQoL] build QM: consume-time resync v13 '" .. rn .. "' (" .. list:size() .. " containers in reach, "
                        .. dropped .. " refused by the game's reach test dropped" .. (#names > 0 and (" [" .. table.concat(names, ", ") .. "]") or "")
                        .. ", " .. readded .. " put back by another hook and removed" .. (#rnames > 0 and (" [" .. table.concat(rnames, ", ") .. "]") or "")
                        .. ", " .. final .. " in the list the game checks, inputs " .. ((manual and restoreLogic) and "automatic for the consume" or (manual and "manual (fallback)" or "automatic"))
                        .. ", in-progress copy " .. (synced and "refreshed" or "NOT refreshed")
                        .. "); canPerform = " .. tostring(ok) .. ", containers accessible = " .. tostring(reach))
                end)
                local r = { pcall(prevCreate, self, ...) }
                _consumeHold = false   -- always off again, even if the game's create threw
                slowNote("build placement (resync and the game's create)", getTimestampMs() - tc, nil)
                if restoreLogic then
                    pcall(function() restoreLogic:setManualSelectInputs(restoreManual) end)
                end
                if not r[1] then error(r[2]) end
                return r[2], r[3]
            end
            print("[EmpireQoL] CraftFromBase: consume-time resync armed (ISBuildIsoEntity.create)")
        end
        -- same medicine for CRAFT: ISHandcraftAction:start() rebuilds its logic
        -- from a containers snapshot captured at click time (our augmented list).
        -- In SP, fixMovedItems never runs (isClient-only), so stale refs survive.
        -- Recompute the snapshot fresh + in-range at action start.
        local hca = _G["ISHandcraftAction"]
        if hca and type(hca.start) == "function" then
            local prevStart = hca.start
            hca.start = function(self, ...)
                pcall(function()
                    if self.character then
                        self.containers = ISInventoryPaneContextMenu.getContainers(self.character)
                        if DEBUG then print("[EmpireQoL] craft QM: action-start containers reset to in-range set") end
                    end
                    -- v10: manualInputs hold refs to the EXACT items picked at click
                    -- time -- shelf copies, while QM fetched different copies of the
                    -- same types onto the player. Vanilla only remaps moved items in
                    -- MP (fixMovedItems is isClient-gated). Do the SP equivalent:
                    -- keep refs that are on the player, substitute same-fullType
                    -- carried items for any ref that is not.
                    if self.manualInputs and self.character and qmCraftFresh(self.logic) then
                        local inv = self.character:getInventory()
                        local remapped, unresolved = 0, 0
                        local usedIds = {}
                        for _, items in pairs(self.manualInputs) do
                            if items and items.size then
                                for i = 0, items:size() - 1 do
                                    local item = items:get(i)
                                    if item then
                                        local onMe = nil
                                        pcall(function() onMe = inv:getItemById(item:getID()) end)
                                        if onMe then
                                            usedIds[item:getID()] = true
                                        else
                                            local ft, sub = nil, nil
                                            pcall(function() ft = item:getFullType() end)
                                            if ft then
                                                local cand = nil
                                                pcall(function() cand = inv:getAllTypeRecurse(ft) end)
                                                if cand then
                                                    for j = 0, cand:size() - 1 do
                                                        local c2 = cand:get(j)
                                                        if c2 and not usedIds[c2:getID()] then sub = c2; break end
                                                    end
                                                end
                                            end
                                            if sub then
                                                items:set(i, sub)
                                                usedIds[sub:getID()] = true
                                                remapped = remapped + 1
                                            else
                                                unresolved = unresolved + 1
                                            end
                                        end
                                    end
                                end
                            end
                        end
                        if remapped > 0 or unresolved > 0 then
                            print("[EmpireQoL] craft QM: manual inputs remapped onto carried items = " .. remapped .. ", unresolved = " .. unresolved)
                        end
                    end
                end)
                return prevStart(self, ...)
            end
            print("[EmpireQoL] CraftFromBase: action-start container reset + manual-input remap armed (ISHandcraftAction.start)")
        end
        -- v10: last-line rescue at the consume moment. If the recipe still cannot
        -- perform with the manual selection, drop to auto-select -- the logic then
        -- re-picks from the in-range containers (the carried QM items). Only fires
        -- when the craft would otherwise produce NOTHING, so it strictly improves.
        -- 30 Nov 2026: only when one of the chosen items is really not on you. canPerform reads false at this moment
        -- even for a craft that works, and the switch let the game pick again: Recondition Battery could work on another
        -- battery than the one chosen, a tag input could take another kind (the 28 Nov ammo box, the same class of bug).
        -- With every chosen item in your inventory the game consumes exactly those, so nothing is switched.
        local function chosenOffPlayer(action)
            local mi = action.manualInputs
            if type(mi) ~= "table" then return false end
            local inv = nil
            pcall(function() inv = action.character:getInventory() end)
            if not inv then return false end
            local off = false
            for _, items in pairs(mi) do
                if items and items.size then
                    pcall(function()
                        for i = 0, items:size() - 1 do
                            local it = items:get(i)
                            if it and not inv:getItemById(it:getID()) then off = true end
                        end
                    end)
                end
            end
            return off
        end
        if hca and type(hca.performRecipe) == "function" then
            local prevPR = hca.performRecipe
            hca.performRecipe = function(self, ...)
                pcall(function()
                    if self.logic and self.logic.canPerformCurrentRecipe and qmCraftFresh(self.logic) then
                        local ok = self.logic:canPerformCurrentRecipe()
                        if DEBUG then print("[EmpireQoL] craft QM: consume-time canPerform = " .. tostring(ok)) end
                        if ok == false and chosenOffPlayer(self) then
                            pcall(function() self.logic:setManualSelectInputs(false) end)
                            pcall(function() ok = self.logic:canPerformCurrentRecipe() end)
                            print("[EmpireQoL] craft QM: fallback auto-select; canPerform = " .. tostring(ok))
                        end
                    end
                end)
                -- OUTPUT IDENTITY LOG: every created item passes through
                -- Actions.addOrDropItem inside vanilla performRecipe. Capture it
                -- to print the item the game ACTUALLY made -- internal fullType,
                -- display name, condition -- so crafted-vs-required identity can
                -- be compared against the PART AUTOPSY line by line.
                local addOrig = DEBUG and Actions and Actions.addOrDropItem
                if addOrig then
                    Actions.addOrDropItem = function(chr, item, ...)
                        pcall(function()
                            print("[EmpireQoL] craft OUTPUT: " .. tostring(item:getFullType())
                                .. " '" .. tostring(item:getDisplayName()) .. "'"
                                .. " cond=" .. tostring(item:getCondition()))
                        end)
                        return addOrig(chr, item, ...)
                    end
                end
                local r = { pcall(prevPR, self, ...) }
                if addOrig then Actions.addOrDropItem = addOrig end
                if not r[1] then error(r[2]) end
                return r[2], r[3]
            end
            print("[EmpireQoL] CraftFromBase: consume-time rescue armed (ISHandcraftAction.performRecipe)")
        end
        print("[EmpireQoL] CraftFromBase v3 active (late-installed): cache + proximity fallback (r=" .. RADIUS .. ")")
    end
    Events.OnTick.Add(install)
end)
