-- EmpireQoL :: 31_BaseCache.lua
-- Live material index for the base you're standing in. Built the first time something reads it in a base, and
-- refreshed in the background (a slice per tick) when items move. Craft/build/sort read this instead of sweeping
-- the world every click.
--   EmpireBaseCache.get(force)          -> { base, byType, containers, totalItems } or nil (not in a base)
--   EmpireBaseCache.getNear(force)      -> the same within EmpireBases.REACH outside the base (live boxes only)
--   EmpireBaseCache.peek() / peekNear() -> the last index, never starts anything
--   EmpireBaseCache.count(ft) / containersFor(ft) / live(c) / touchesBase(c) / status()
--   EmpireBaseCache.invalidate()        -> mark stale; the next read starts a background rebuild
--   EmpireBaseCache.noteConsumed(ft, n, c) -> n of ft left base box c (no rebuild needed)
--   EmpireBaseCache.rebuildIfShort(key) -> a click that came up short: one rebuild in one go, then retry
--   EmpireBaseCache.containersHolding(types) -> which indexed boxes hold any of those types (nil when unsure)
--   EmpireBaseCache.warm()              -> start a background rebuild if one is due; never blocks
-- Counts are item-instance counts; the actual consume step re-verifies before taking.
--
-- SLICED REBUILD (1 Dec 2026). King: "for base storage... why does it have to keep scanning? surely we can basically
-- treat the whole base as one and jsut take and do things right? does that make even crafting and building better?"
-- His base holds ~23,000 items in ~550 boxes. A rebuild read every square of the base inside one frame: 90-120 ms,
-- 53 times in 33 minutes, and while he laid wood floors every placement set one off, so the 1% low fell to 2-4 FPS.
-- Now:
--   * A rebuild walks the base a slice per tick: about CFG.SLICE_MS of work, and never more than CFG.SLICE_WORK
--     squares + items (the game clock can step in ~16 ms jumps, too coarse to stop on by itself). It carries its
--     place from tick to tick. The OnTick handler is added when a sweep starts and removed when it ends.
--   * Readers keep the last COMPLETE index the whole time. The new one replaces it in one step when it finishes.
--   * A sweep is thrown away, never half used, when the player dies, leaves the base's reach, goes to another base,
--     or a game starts or loads. Boxes whose squares unloaded while the sweep ran are taken out before the swap.
--   * A rebuild in one go happens only when there is no index yet, he is in a different base, a caller forces it
--     (the Base storage window's Refresh button), or a click came up short (rebuildIfShort: once per click kind
--     per index, and only when the index might be behind).
--   * Taking materials for a build no longer marks the index stale: the quartermaster reports what it took.
--   * Review fixes (1 Dec 2026, later): only boxes actually indexed count as known (an excluded production node or
--     crew job crate stays in the build window); a box that unloads mid-sweep costs its own types, not every type in
--     the index; a sweep that started inside and finished with the player outside is marked partial.
-- Console: one line per finished rebuild, "... (built in N ms over K ticks (M ms worst tick))". N is the work time.
-- NOT verified in the real game (mock tests only): how long a slice really takes on his base (SLICE_WORK is an
-- estimate from the console numbers above, ~23k items + the base's squares in ~100 ms); that removing the OnTick
-- handler from inside itself is harmless (the jar's Event.trigger walks its live list by index, so the handler
-- registered after ours misses that one tick); that IsoCell.getGridSquare hands back nil or a new square object for a
-- chunk that unloaded during a sweep (how the sweep spots unloaded boxes, the same test live() has always used).

EmpireBaseCache = EmpireBaseCache or {}
EmpireBaseCache.DEBUG = true       -- one console line per rebuild (mute by setting false)
EmpireBaseCache._rebuilds = 0       -- rebuild counter (tests, AutoTest)
EmpireBaseCache.CFG = {
    SLICE_MS    = 4,     -- work per tick, by the clock
    SLICE_WORK  = 2500,  -- and never more than this many squares + items per tick (the clock may be too coarse)
    CLOCK_EVERY = 64,    -- look at the clock after this much work
}
local CFG = EmpireBaseCache.CFG

local REFRESH_MS = 300000           -- SAFETY NET ONLY (5 min). Real freshness is event-driven: the cache
                                    -- is marked dirty the moment items move (transfer/sort/loot/craft),
                                    -- so a rebuild starts on the next read after a change -- not on a clock.

local MIN_REBUILD_MS = 2000         -- DEBOUNCE. Even when items have moved, never start a full base re-sweep
                                    -- more than once per this window. On a busy base (NPCs feeding, auto-sort,
                                    -- looting) consumers read back-to-back; this caps the whole base to one rebuild
                                    -- per window. Counts can be momentarily stale; every consume re-verifies before
                                    -- taking, and a real rebuild follows within the window, so nothing breaks.

local PARTIAL_MS = 30000            -- an index built from outside the base is refreshed this often when read from outside

local state = {
    baseName = nil, builtMs = 0, gen = 0, dirty = true,
    byType = {}, containers = {}, totalItems = 0,
    contSet = {}, bounds = nil,      -- what the last build swept: its containers and its box (for invalidation)
    partial = false,                 -- built from outside the base (the far side may not have been loaded), or boxes
                                     -- unloaded while it was built
}

local function resetState()
    state.baseName, state.builtMs, state.dirty = nil, 0, true
    state.byType, state.containers, state.totalItems = {}, {}, 0
    state.contSet, state.bounds, state.partial = {}, nil, false
    state.gen = state.gen + 1
end

-- The box a build sweeps: the same one the sorter uses (EmpireBases.scanBounds: the painted base plus
-- BASEMENT_REACH floors down and FLOOR_SPREAD up), so craft/needs/restock see the boxes Numpad 3 files into.
local function sweepBounds(base, playerObj, pz)
    local bx1, bx2, by1, by2, lo, hi, b = nil, nil, nil, nil, nil, nil, nil
    pcall(function() bx1, bx2, by1, by2, lo, hi, b = EmpireBases.scanBounds(playerObj) end)
    if b and bx1 then return { x1 = bx1, x2 = bx2, y1 = by1, y2 = by2, zlo = lo, zhi = hi } end
    -- painted zones carry their exact floor span; legacy rects fall back to +/- spread
    -- (also the path for a build made from OUTSIDE the base, within EmpireBases.REACH: the same floors scanBounds
    -- sweeps from inside, basements included, so the index is the same one either way)
    local zlo, zhi
    if base.zmin or base.zmax then
        local down = (EmpireBases and EmpireBases.BASEMENT_REACH) or 6
        local up = (EmpireBases and EmpireBases.FLOOR_SPREAD) or 2
        zlo = math.min((base.zmin or pz) - down, pz)
        zhi = math.max((base.zmax or pz) + up, pz)
    else
        local spread = (EmpireBases and EmpireBases.FLOOR_SPREAD) or 0
        zlo, zhi = pz - spread, pz + spread
    end
    return { x1 = math.min(base.x1, base.x2), x2 = math.max(base.x1, base.x2),
             y1 = math.min(base.y1, base.y2), y2 = math.max(base.y1, base.y2), zlo = zlo, zhi = zhi }
end

-- Index one box; returns how many items it read (the sweep's work count). Only boxes indexed here are in contSet
-- (an excluded box, a production node or a crew job crate, is not: 1 Dec 2026 review). contSet[c] = how many items the
-- box held when read (the build window keeps a box that has grown since: something filled it that the index did not
-- see), rec.seenC[c] = how many of that type it holds, idx.typesOf[c] = its types (so a drop touches only those).
-- rec.sample is one live InventoryItem reference of the type. Readers such as AutoNeeds can classify the roughly
-- 2,700 types once, then inspect only food/water boxes instead of walking all ~24,000 items when hunger fires.
local function indexContainer(idx, c)
    local items = c:getItems()
    if not items then idx.contSet[c] = 0; return 0 end
    local n = items:size()
    idx.contSet[c] = n
    local fts = {}
    idx.typesOf[c] = fts
    for k = 0, n - 1 do
        local it = items:get(k)
        local ft = it and it:getFullType()
        if ft then
            local rec = idx.byType[ft]
            if not rec then rec = { count = 0, containers = {}, seenC = {}, sample = it }; idx.byType[ft] = rec end
            rec.count = rec.count + 1
            local had = rec.seenC[c]
            if had then rec.seenC[c] = had + 1
            else rec.seenC[c] = 1; rec.containers[#rec.containers + 1] = c; fts[#fts + 1] = ft end
            idx.totalItems = idx.totalItems + 1
        end
    end
    return n
end

-- A box whose square unloaded while the sweep ran: take what it held back out of the new index, from the counts kept
-- when it was read (its live items are not read again). Its types' box lists are cleaned in the prune phase, once per
-- type. Returns the work done: one per type it held, plus the box (1 Dec 2026 review: a drop used to walk every type
-- in the index and count as one unit, so many boxes unloading at once could blow the slice budget).
local function dropContainer(sw, idx, c)
    idx.contSet[c] = nil
    local fts = idx.typesOf[c]
    idx.typesOf[c] = nil
    if not fts then return 1 end
    for i = 1, #fts do
        local ft = fts[i]
        local rec = idx.byType[ft]
        local had = rec and rec.seenC[c]
        if had then
            rec.seenC[c] = nil
            rec.count = rec.count - had
            if rec.count < 0 then rec.count = 0 end
            idx.totalItems = idx.totalItems - had
            if idx.totalItems < 0 then idx.totalItems = 0 end
            if not sw.pruneSet[ft] then sw.pruneSet[ft] = true; sw.prune[#sw.prune + 1] = ft end
        end
    end
    return 1 + #fts
end

-- ------------------------------------------------------------------ the sweep
-- sweep = { base, outside (read from outside the base at any point: the far side may not have been loaded), bb, x, y,
--           z, phase = "scan" | "verify" | "prune" | "done", idx (the index being built), seen (every box met, excluded
--           ones too), sq/sx/sy/sz (each box's square, by its place in idx.containers), vi, kept (verify), prune/pruneSet/pi
--           (types whose box lists lost a dropped box), stale (something moved while it ran), dropped, ticks, workMs, worst }
local sweep, ticking = nil, false
local onTick   -- forward

local function newSweep(base, playerObj, outside)
    local idx = { byType = {}, containers = {}, totalItems = 0, contSet = {}, typesOf = {}, bounds = nil }
    local sw = { base = base, outside = outside == true, idx = idx, phase = "done", stale = false, dropped = 0,
                 seen = {}, sq = {}, sx = {}, sy = {}, sz = {}, prune = {}, pruneSet = {}, pi = 1,
                 ticks = 0, workMs = 0, worst = 0 }
    local sq = playerObj:getCurrentSquare()
    if not sq or not getCell() then return sw end
    local bb = sweepBounds(base, playerObj, sq:getZ())
    idx.bounds = bb
    sw.bb = bb
    sw.x, sw.y, sw.z = bb.x1, bb.y1, bb.zlo
    sw.phase = "scan"
    return sw
end

-- Do up to one slice of work (unlimited for a rebuild in one go). Every container of an object counts (a fridge's
-- freezer is its second container). Verified engine calls run bare: a pcall closure per object was most of the cost.
-- A box is read whole, so a slice can run over by one box's items. Returns true when the index is complete.
local function advance(sw, cell, t0, unlimited)
    local maxWork = unlimited and 1e15 or (CFG.SLICE_WORK or 2500)
    local maxMs = unlimited and 1e15 or (CFG.SLICE_MS or 4)
    local every = CFG.CLOCK_EVERY or 64
    local work, nextCheck = 0, every
    local idx = sw.idx
    if sw.phase == "scan" then
        local bb, seen, conts = sw.bb, sw.seen, idx.containers
        local excl = EmpireSortConfig and EmpireSortConfig.isExcludedContainer
        local x, y, z = sw.x, sw.y, sw.z
        while z <= bb.zhi do
            local s = cell:getGridSquare(x, y, z)
            work = work + 1
            if s then
                local objs = s:getObjects()
                for i = 0, objs:size() - 1 do
                    local obj = objs:get(i)
                    local nc = obj:getContainerCount()
                    for ci = 0, nc - 1 do
                        local c = obj:getContainerByIndex(ci)
                        if c and not seen[c] then
                            seen[c] = true
                            local excluded = false
                            if excl then pcall(function() excluded = excl(c) end) end
                            if not excluded then
                                local k = #conts + 1
                                conts[k] = c
                                sw.sq[k], sw.sx[k], sw.sy[k], sw.sz[k] = s, x, y, z
                                -- one guard per container: a broken modded item cannot end the whole build
                                local ok, read = pcall(indexContainer, idx, c)
                                if ok and read then work = work + read end
                            end
                        end
                    end
                end
            end
            y = y + 1
            if y > bb.y2 then
                y = bb.y1; x = x + 1
                if x > bb.x2 then x = bb.x1; z = z + 1 end
            end
            if work >= maxWork then break end
            if work >= nextCheck then
                nextCheck = work + every
                if (getTimestampMs() - t0) >= maxMs then break end
            end
        end
        sw.x, sw.y, sw.z = x, y, z
        if z > bb.zhi then sw.phase = "verify"; sw.vi = 1; sw.kept = {} end
        if work >= maxWork then return false end
    end
    if sw.phase == "verify" then
        -- every box found must still stand on a loaded square: one whose chunk unloaded since is a stale copy
        local conts, kept = idx.containers, sw.kept
        local i = sw.vi
        while i <= #conts do
            local c = conts[i]
            if cell:getGridSquare(sw.sx[i], sw.sy[i], sw.sz[i]) == sw.sq[i] then
                kept[#kept + 1] = c
                work = work + 1
            else
                work = work + dropContainer(sw, idx, c)
                sw.dropped = sw.dropped + 1
            end
            i = i + 1
            if work >= maxWork then break end
            if work >= nextCheck then
                nextCheck = work + every
                if (getTimestampMs() - t0) >= maxMs then break end
            end
        end
        sw.vi = i
        if i > #conts then idx.containers = kept; sw.phase = "prune" end
        if work >= maxWork then return false end
    end
    if sw.phase == "prune" then
        -- the box lists of the types a dropped box held: keep the boxes still counted (one pass per type)
        local list = sw.prune
        local i = sw.pi
        while i <= #list do
            local ft = list[i]
            local rec = idx.byType[ft]
            if rec then
                local keep, old = {}, rec.containers
                for j = 1, #old do if rec.seenC[old[j]] then keep[#keep + 1] = old[j] end end
                work = work + 1 + #old
                if #keep == 0 then idx.byType[ft] = nil else rec.containers = keep end
            end
            i = i + 1
            if work >= maxWork then break end
            if work >= nextCheck then
                nextCheck = work + every
                if (getTimestampMs() - t0) >= maxMs then break end
            end
        end
        sw.pi = i
        if i > #list then sw.phase = "done" end
    end
    return sw.phase == "done"
end

-- Put a finished index in place of the old one, all at once.
local function swapIn(sw, how)
    local idx = sw.idx
    state.partial    = sw.outside or sw.dropped > 0
    state.baseName   = sw.base.name
    state.byType     = idx.byType
    state.containers = idx.containers
    state.totalItems = idx.totalItems
    state.contSet    = idx.contSet
    state.bounds     = idx.bounds
    state.builtMs    = getTimestampMs()
    state.gen        = state.gen + 1
    state.dirty      = sw.stale == true
    EmpireBaseCache._rebuilds = EmpireBaseCache._rebuilds + 1
    if EmpireBaseCache.DEBUG then
        local types = 0; for _ in pairs(idx.byType) do types = types + 1 end
        print(string.format("[EmpireBaseCache] %s: %d items / %d containers / %d types (built in %d ms over %d ticks (%d ms worst tick))%s%s",
            tostring(sw.base.name), idx.totalItems, #idx.containers, types, sw.workMs, sw.ticks, sw.worst,
            sw.dropped > 0 and (", " .. sw.dropped .. " boxes unloaded meanwhile left out") or "", how or ""))
    end
end

local function stopSweep()
    sweep = nil
    if ticking then
        ticking = false
        Events.OnTick.Remove(onTick)
    end
end

local function abortSweep(why)
    if sweep and EmpireBaseCache.DEBUG then
        print("[EmpireBaseCache] rebuild of " .. tostring(sweep.base.name) .. " dropped (" .. why .. "); the last full index stays")
    end
    stopSweep()
end

local function activeBaseFor(playerObj)
    if not (EmpireBases and EmpireBases.activeBase) then return nil end
    return EmpireBases.activeBase(playerObj)
end

-- the base you are in, or near (within EmpireBases.REACH); outside = true when near
local function nearBaseFor(playerObj)
    if EmpireBases and EmpireBases.nearBase then return EmpireBases.nearBase(playerObj) end
    return activeBaseFor(playerObj), false
end

onTick = function()
    local sw = sweep
    if not sw then stopSweep(); return end
    local p = getSpecificPlayer(0)
    if not p or p:isDead() then abortSweep("the player is gone"); state.dirty = true; return end
    local base, outside = nearBaseFor(p)
    if not base or base.name ~= sw.base.name then abortSweep("left the base"); return end
    -- stepped outside mid-sweep (1 Dec 2026 review): a square that unloads before the scan reaches it is never seen,
    -- so the index may miss boxes; it is marked partial and the next read from inside rebuilds it
    if outside then sw.outside = true end
    local cell = getCell()
    if not cell then abortSweep("no world"); return end
    local t0 = getTimestampMs()
    local ok, done = pcall(advance, sw, cell, t0, false)
    local dt = getTimestampMs() - t0
    sw.ticks = sw.ticks + 1
    sw.workMs = sw.workMs + dt
    if dt > sw.worst then sw.worst = dt end
    if not ok then abortSweep("error: " .. tostring(done)); return end
    if done then
        stopSweep()
        swapIn(sw, "")
    end
end

-- Start a background rebuild unless one for this base is already running.
local function startSweep(base, playerObj, outside)
    if sweep then
        if sweep.base.name == base.name then return end
        abortSweep("another base")
    end
    local sw = newSweep(base, playerObj, outside)
    if sw.phase == "done" then return end   -- nowhere to stand yet (no square, no world): a later read tries again
    sweep = sw
    if not ticking then
        ticking = true
        Events.OnTick.Add(onTick)
    end
end

-- Rebuild in one go (no index, another base, forced, a short click). Cancels any background rebuild.
local function rebuildNow(base, playerObj, outside, why)
    stopSweep()
    local t0 = getTimestampMs()
    local sw = newSweep(base, playerObj, outside)
    if sw.phase ~= "done" then advance(sw, getCell(), t0, true) end
    local dt = getTimestampMs() - t0
    sw.ticks, sw.workMs, sw.worst = 1, dt, dt
    swapIn(sw, " [in one go: " .. why .. "]")
end

-- In one go: forced, no index yet, or another base (noSync: start a background rebuild instead).
-- In the background: built from outside and now read from inside, built from outside more than PARTIAL_MS ago, empty,
-- the 5-min net, or dirty past the debounce.
local function serve(base, p, force, outside, noSync)
    if force then rebuildNow(base, p, outside, "forced"); return end
    if state.baseName ~= base.name then
        if noSync then startSweep(base, p, outside)
        else rebuildNow(base, p, outside, state.baseName and "another base" or "first read") end
        return
    end
    local age = getTimestampMs() - state.builtMs
    -- (an empty index is retried, but no more than once per MIN_REBUILD_MS: a base with no boxes, or one
    -- whose squares have not loaded, used to re-sweep on every single read)
    local due = (state.partial and not outside) or (state.partial and outside and age >= PARTIAL_MS)
        or (#state.containers == 0 and age >= MIN_REBUILD_MS) or age >= REFRESH_MS
        or (state.dirty and age >= MIN_REBUILD_MS)
    if due then startSweep(base, p, outside) end
end

-- The index for the base you're in (the last complete one; a stale read starts a background rebuild). nil if not in
-- a base.
function EmpireBaseCache.get(force)
    local p = getSpecificPlayer(0)
    if not p then return nil end
    local base = activeBaseFor(p)
    if not base then return nil end
    serve(base, p, force, false)
    return { base = base, byType = state.byType, containers = state.containers, totalItems = state.totalItems,
        generation = state.gen, dirty = state.dirty == true, sweeping = sweep ~= nil }
end

-- A box the game still has: its object sits on a square the cell has loaded right now, and is still on it. Outside the
-- base (EmpireBases.REACH) the far side of a big base can unload; a box there is a stale copy, and taking from it could
-- duplicate the item when its chunk loads back from the save.
function EmpireBaseCache.live(c)
    local ok, r = pcall(function()
        local o = c:getParent()
        if not o then return false end
        local s = o:getSquare()
        if not s then return false end
        if getCell():getGridSquare(s:getX(), s:getY(), s:getZ()) ~= s then return false end
        local idx = nil
        pcall(function() idx = o:getObjectIndex() end)
        return not (idx ~= nil and idx < 0)
    end)
    return ok and r == true
end

-- The last-built boxes that are still live, worked out at most once per LIVE_MS (panel refreshes ask often).
local LIVE_MS = 3000
local _live = { list = nil, gen = -1, at = -1 }
local function liveList()
    local now = getTimestampMs()
    if _live.list and _live.gen == state.gen and (now - _live.at) < LIVE_MS then return _live.list end
    local out = {}
    for _, c in ipairs(state.containers) do if EmpireBaseCache.live(c) then out[#out + 1] = c end end
    _live.list, _live.gen, _live.at = out, state.gen, now
    return out
end

-- The base boxes for building, crafting and the Base storage window: get() inside the base; within EmpireBases.REACH
-- outside it, the same index (built from where you stand if it must be) with only the live boxes. nil when neither.
function EmpireBaseCache.getNear(force)
    local p = getSpecificPlayer(0)
    if not p then return nil end
    if not (EmpireBases and EmpireBases.nearBase) then return EmpireBaseCache.get(force) end
    local base, outside = EmpireBases.nearBase(p)
    if not base then return nil end
    if not outside then return EmpireBaseCache.get(force) end
    serve(base, p, force, true)
    return { base = base, byType = state.byType, containers = liveList(), totalItems = state.totalItems, outside = true,
        generation = state.gen, dirty = state.dirty == true, sweeping = sweep ~= nil }
end

-- peek() for the reach: the last-built boxes, live ones only. Never rebuilds (panel refresh paths).
function EmpireBaseCache.peekNear()
    if #state.containers == 0 then return nil end
    return { base = state.baseName, byType = state.byType, containers = liveList(), totalItems = state.totalItems,
        builtMs = state.builtMs, generation = state.gen, dirty = state.dirty == true, sweeping = sweep ~= nil, stale = true }
end

-- The last index that was built, even when the player is NOT in the base right now (get() returns nil
-- outside). For the pre-trip restock, which runs a beat after leaving. Never rebuilds. The caller must
-- check the containers are still live (loaded square) before moving anything out of them.
function EmpireBaseCache.peek()
    if #state.containers == 0 then return nil end
    return { base = state.baseName, byType = state.byType, containers = state.containers, totalItems = state.totalItems,
        builtMs = state.builtMs, generation = state.gen, dirty = state.dirty == true, sweeping = sweep ~= nil, stale = true }
end

-- Panel refresh paths: start a background rebuild if one is due (or the index is for another base). Never blocks.
function EmpireBaseCache.warm()
    local p = getSpecificPlayer(0)
    if not p then return end
    local base, outside = nearBaseFor(p)
    if not base then return end
    serve(base, p, false, outside, true)
end

-- A click (build or craft quartermaster, a Base storage take) found too few with the last index. If the index might
-- be behind (items moved since, a rebuild is running, or it was built from outside and you are now in), rebuild it in
-- one go and say so: the caller tries once more. Once per click kind (key) per index, so a base that really has none
-- costs one rebuild, not one per click. false = nothing rebuilt, the answer stands.
local _shortFor = {}
function EmpireBaseCache.rebuildIfShort(key)
    local p = getSpecificPlayer(0)
    if not p then return false end
    local base, outside = nearBaseFor(p)
    if not base then return false end
    key = tostring(key or "?")
    local behind = state.baseName ~= base.name or state.dirty or sweep ~= nil or (state.partial and not outside)
    if not behind then
        if (getTimestampMs() - state.builtMs) < MIN_REBUILD_MS then return false end   -- just built: nothing to gain
        if _shortFor[key] == state.gen then return false end                          -- this click had its rebuild
    end
    rebuildNow(base, p, outside, "short click: " .. key)
    _shortFor[key] = state.gen
    return true
end

-- Which indexed boxes hold at least one of `types` (a set of full types). Returns { holding = set of boxes,
-- known = every box the index read (box -> how many items it held then; an excluded box is not in it), count, total },
-- worked out once per index. nil when the index is stale (items moved since) or missing: then the caller keeps every box.
-- `allowStale` is for display-only narrowing. Craft panels may use the last complete index to choose which physical
-- boxes the game's recipe logic should inspect while a sliced rebuild catches up; the craft click still uses get()
-- and rebuildIfShort(), so stale narrowing is never trusted to consume stock.
local _hold = { gen = -1, types = nil, res = nil }
function EmpireBaseCache.containersHolding(types, allowStale)
    if not types or (state.dirty and not allowStale) or not state.baseName then return nil end
    if _hold.res and _hold.gen == state.gen and _hold.types == types then
        _hold.res.stale = state.dirty == true or sweep ~= nil
        return _hold.res
    end
    local set, n = {}, 0
    -- Walk the recipe's usually-small input set, not every one of the base's ~2,700 indexed item types.
    for ft in pairs(types) do
        local rec = state.byType[ft]
        if rec then
            for _, c in ipairs(rec.containers) do
                if not set[c] then set[c] = true; n = n + 1 end
            end
        end
    end
    local res = { holding = set, known = state.contSet, count = n, total = #state.containers,
        stale = state.dirty == true or sweep ~= nil }
    _hold.gen, _hold.types, _hold.res = state.gen, types, res
    return res
end

-- A rebuild running in the background right now? (status lines, tests)
function EmpireBaseCache.sweeping()
    if not sweep then return nil end
    return { base = sweep.base.name, phase = sweep.phase, ticks = sweep.ticks, stale = sweep.stale,
             x = sweep.x, y = sweep.y, z = sweep.z }
end

function EmpireBaseCache.count(fullType)
    local c = EmpireBaseCache.get()
    if not c then return 0 end
    local rec = c.byType[fullType]
    return rec and rec.count or 0
end

function EmpireBaseCache.containersFor(fullType)
    local c = EmpireBaseCache.get()
    if not c then return {} end
    local rec = c.byType[fullType]
    return rec and rec.containers or {}
end

function EmpireBaseCache.invalidate()
    state.dirty = true
    if sweep then sweep.stale = true end   -- it may already have passed the box that changed
end

-- Does a transfer from/to this container change the base? Yes for a container the last build indexed, or one
-- standing inside the swept box (a crate built since). No for the survivor's own bags, vehicles, other houses.
local function touchesBase(c)
    if not c then return false end
    if state.contSet[c] then return true end
    local b = state.bounds
    if not b then return false end
    local sq = nil
    pcall(function()
        local pa = c:getParent()
        if pa then
            if instanceof(pa, "IsoGameCharacter") or instanceof(pa, "BaseVehicle") then return end
            sq = pa:getSquare()
        end
    end)
    if not sq then return false end
    local x, y, z = sq:getX(), sq:getY(), sq:getZ()
    return x >= b.x1 and x <= b.x2 and y >= b.y1 and y <= b.y2 and z >= b.zlo and z <= b.zhi
end
EmpireBaseCache.touchesBase = touchesBase

local function decrement(idx, fullType, n, c)
    local rec = idx.byType[fullType]
    if c ~= nil then
        local had = rec and rec.seenC[c]
        if not had then return end   -- that box was not counted for this type
        rec.seenC[c] = had > n and had - n or 0   -- still listed (0 is kept): the next rebuild drops it
    end
    if rec then
        rec.count = rec.count - n
        if rec.count < 0 then rec.count = 0 end
    end
    idx.totalItems = idx.totalItems - n
    if idx.totalItems < 0 then idx.totalItems = 0 end
end

-- Cheap in-place adjustment: a build consume removes a KNOWN number of a KNOWN type from the
-- base, so we just decrement the cached count instead of forcing a full re-sweep of the whole
-- base on the next read. The live consume re-verifies real instances before taking, and any
-- small drift is corrected on the next real rebuild (transfer / craft / 5-min safety net).
-- This is what lets you build fence after fence without the base re-indexing each time.
-- c (optional): the box it came out of. Then only a box the index counted that type in is decremented, and a rebuild
-- running in the background is corrected too if it has already read that box (otherwise it reads it as it is now).
function EmpireBaseCache.noteConsumed(fullType, n, c)
    if not fullType or not n or n <= 0 then return end
    if sweep then
        if c == nil then sweep.stale = true
        elseif sweep.idx.contSet[c] then decrement(sweep.idx, fullType, n, c) end
    end
    if state.dirty then return end          -- nothing trustworthy cached; the next read rebuilds anyway
    decrement(state, fullType, n, c)
end

-- prints a one-line status on demand (for testing)
function EmpireBaseCache.status()
    local c = EmpireBaseCache.get()
    local p = getSpecificPlayer(0)
    if not c then
        if p then HaloTextHelper.addTextWithArrow(p, "Not in a base", "[br/]", false, HaloTextHelper.getColorWhite()) end
        print("[EmpireBaseCache] not in a base")
        return
    end
    local types = 0; for _ in pairs(c.byType) do types = types + 1 end
    if p then
        HaloTextHelper.addTextWithArrow(p, "BASE CACHE: " .. c.totalItems .. " items / " .. #c.containers .. " stores", "[br/]", false, HaloTextHelper.getColorGreen())
    end
    print(string.format("[EmpireBaseCache] %s: %d items / %d containers / %d types%s",
        tostring(c.base.name), c.totalItems, #c.containers, types, sweep and " (rebuilding in the background)" or ""))
end

-- Background heartbeat: keep the active base's index warm so reads are instant.
-- Starts a background rebuild on entering a base, and on the REFRESH_MS throttle while inside it.
local function heartbeat()
    local p = getSpecificPlayer(0)
    if not p or p:isDead() then return end
    local base = activeBaseFor(p)
    if not base then
        if state.baseName ~= nil then
            stopSweep()
            resetState()
        end
        return
    end
    local now = getTimestampMs()
    if state.baseName ~= base.name or state.dirty or (now - state.builtMs) >= REFRESH_MS then
        startSweep(base, p, false)
    end
end
-- Heartbeat OFF by default: the cache builds ON DEMAND (only when sort/craft/build
-- actually reads it), so it costs nothing while you're just walking around the base.
-- Set EmpireBaseCache.HEARTBEAT = true to pre-warm it in the background instead.
EmpireBaseCache.HEARTBEAT = false
if EmpireBaseCache.HEARTBEAT then
    Events.EveryOneMinute.Add(heartbeat)
end

-- A death drops a running rebuild (its squares and player are gone); the next read in a base starts over.
Events.OnPlayerDeath.Add(function()
    abortSweep("the player died")
    state.dirty = true
end)

print("[EmpireBaseCache] base material cache loaded (on-demand mode, rebuilt a slice per tick).")

-- ============================================================
-- EVENT-DRIVEN INVALIDATION
-- The cache only rebuilds when the base actually changes. We mark it dirty whenever
-- items move: any inventory transfer (manual grab, auto-sort, looting, crafting haul-in)
-- and any craft consume. After that, the next read starts one rebuild -- and only one.
-- ============================================================
Events.OnGameStart.Add(function()
    -- a game that starts or loads never sees an index (or a half-built one) from before
    stopSweep()
    resetState()
    _shortFor = {}
    _live.list = nil
    _hold.res = nil
    -- every item transfer between containers
    if ISInventoryTransferAction and ISInventoryTransferAction.perform then
        local origT = ISInventoryTransferAction.perform
        ISInventoryTransferAction.perform = function(self)
            origT(self)
            -- already stale and nothing running that could miss it: nothing to do (the common case while looting)
            if state.dirty and not (sweep and not sweep.stale) then return end
            -- Only a move that touches a base container changes the base. Looting a house, bag-to-bag
            -- shuffles and the truck's own load no longer throw the whole index away.
            local base = false
            pcall(function() base = touchesBase(self.srcContainer) or touchesBase(self.destContainer) end)
            if not base then return end
            -- Skip invalidation for AMMO. "Grab 200 bullets" is 200 separate transfer actions;
            -- ammo counts don't drive sort/craft/build, so we must NOT mark the whole base dirty
            -- (which starts a full re-sweep) once per round moved.
            local skip = false
            pcall(function()
                local it = self.item
                local ft = it and (it:getFullType() or "")
                if ft and (string.find(ft, "Bullets", 1, true)
                        or string.find(ft, "ShotgunShells", 1, true)
                        or string.find(ft, "Ammo", 1, true)) then
                    skip = true
                end
            end)
            if not skip then pcall(function() EmpireBaseCache.invalidate() end) end
        end
    end
    -- vanilla single craft consume (our instant batch invalidates itself)
    if ISCraftAction and ISCraftAction.perform then
        local origC = ISCraftAction.perform
        ISCraftAction.perform = function(self)
            origC(self)
            pcall(function() EmpireBaseCache.invalidate() end)
        end
    end
    -- NOTE: building does not invalidate the cache. The build quartermaster (44) and SmartBuild report the exact
    -- materials they took out of base boxes via EmpireBaseCache.noteConsumed(), so the count is decremented in place.
    print("[EmpireBaseCache] event-driven invalidation armed (transfer / craft; build = in-place decrement).")
end)
