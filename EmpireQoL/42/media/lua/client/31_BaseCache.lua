-- EmpireQoL :: 31_BaseCache.lua
-- Live material index for the base you're standing in. Built when you enter a base,
-- kept warm by a background heartbeat, and rebuilt on demand if read while stale.
-- Craft/build/sort read this instead of sweeping the world every click.
--   EmpireBaseCache.get()            -> { base, byType, containers, totalItems } or nil
--   EmpireBaseCache.count(fullType)  -> how many of that item are in the base
--   EmpireBaseCache.containersFor(ft)-> list of containers holding that item
--   EmpireBaseCache.invalidate()     -> mark stale; next read rebuilds
-- Counts are item-instance counts; the actual consume step re-verifies before taking.

EmpireBaseCache = EmpireBaseCache or {}
EmpireBaseCache.DEBUG = true       -- one console line per rebuild (mute by setting false)
EmpireBaseCache._rebuilds = 0       -- rebuild counter (tests, AutoTest)

local REFRESH_MS = 300000           -- SAFETY NET ONLY (5 min). Real freshness is event-driven: the cache
                                    -- is marked dirty the moment items move (transfer/sort/loot/craft/build),
                                    -- so it rebuilds on the next read after a change -- not on a clock.

local MIN_REBUILD_MS = 2000         -- DEBOUNCE. Even when items have moved, never run a full base re-sweep
                                    -- more than once per this window. On a busy base (NPCs feeding, auto-sort,
                                    -- looting) multiple consumers reading back-to-back each used to force their
                                    -- own ~84ms / 17k-item rebuild; this caps the whole base to one rebuild per
                                    -- window. Counts can be momentarily stale; every consume re-verifies before
                                    -- taking, and a real rebuild follows within the window, so nothing breaks.

local state = {
    baseName = nil, builtMs = 0, dirty = true,
    byType = {}, containers = {}, totalItems = 0,
    contSet = {}, bounds = nil,      -- what the last build swept: its containers and its box (for invalidation)
    partial = false,                 -- built from outside the base: the far side may not have been loaded
}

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

local function indexContainer(idx, c)
    local items = c:getItems()
    if not items then return end
    for k = 0, items:size() - 1 do
        local it = items:get(k)
        local ft = it and it:getFullType()
        if ft then
            local rec = idx.byType[ft]
            if not rec then rec = { count = 0, containers = {}, seenC = {} }; idx.byType[ft] = rec end
            rec.count = rec.count + 1
            if not rec.seenC[c] then rec.seenC[c] = true; rec.containers[#rec.containers + 1] = c end
            idx.totalItems = idx.totalItems + 1
        end
    end
end

-- Sweep the base and build a fresh index. Every container of an object counts (a fridge's freezer is its
-- second container). Verified engine calls run bare: a pcall closure per object was most of the build cost.
local function enumerate(base, playerObj)
    local idx = { byType = {}, containers = {}, totalItems = 0, contSet = {}, bounds = nil }
    local sq = playerObj:getCurrentSquare()
    if not sq then return idx end
    local cell = getCell()
    if not cell then return idx end
    local bb = sweepBounds(base, playerObj, sq:getZ())
    idx.bounds = bb
    local seen = idx.contSet
    local excl = EmpireSortConfig and EmpireSortConfig.isExcludedContainer
    for z = bb.zlo, bb.zhi do
        for x = bb.x1, bb.x2 do
            for y = bb.y1, bb.y2 do
                local s = cell:getGridSquare(x, y, z)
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
                                    idx.containers[#idx.containers + 1] = c
                                    -- one guard per container: a broken modded item cannot end the whole build
                                    pcall(indexContainer, idx, c)
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    return idx
end

-- Rebuild the index for `base` and store it. Returns nothing.
local function rebuild(base, playerObj, outside)
    local t0 = getTimestampMs()
    local idx = enumerate(base, playerObj)
    state.partial    = outside == true
    state.baseName   = base.name
    state.byType     = idx.byType
    state.containers = idx.containers
    state.totalItems = idx.totalItems
    state.contSet    = idx.contSet
    state.bounds     = idx.bounds
    state.builtMs    = getTimestampMs()
    state.dirty      = false
    EmpireBaseCache._rebuilds = EmpireBaseCache._rebuilds + 1
    if EmpireBaseCache.DEBUG then
        local types = 0; for _ in pairs(idx.byType) do types = types + 1 end
        print(string.format("[EmpireBaseCache] %s: %d items / %d containers / %d types (built in %dms)",
            tostring(base.name), idx.totalItems, #idx.containers, types, getTimestampMs() - t0))
    end
end

local function activeBaseFor(playerObj)
    if not (EmpireBases and EmpireBases.activeBase) then return nil end
    return EmpireBases.activeBase(playerObj)
end

-- Rebuild when it must (forced, another base, empty, the 5-min net, built from outside and now read from inside, or
-- built from outside more than PARTIAL_MS ago), or when dirty and past the debounce.
local PARTIAL_MS = 30000
local function serve(base, p, force, outside)
    local now = getTimestampMs()
    -- (an empty index is retried, but no more than once per MIN_REBUILD_MS: a base with no boxes, or one
    -- whose squares have not loaded, used to re-sweep on every single read)
    local mustRebuild = force or state.baseName ~= base.name
        or (state.partial and not outside) or (state.partial and outside and (now - state.builtMs) >= PARTIAL_MS)
        or (#state.containers == 0 and (now - state.builtMs) >= MIN_REBUILD_MS) or (now - state.builtMs) >= REFRESH_MS
    local debouncedDirty = state.dirty and (now - state.builtMs) >= MIN_REBUILD_MS
    if mustRebuild or debouncedDirty then rebuild(base, p, outside) end
end

-- Get the live index for the base you're in, rebuilding if stale. nil if not in a base.
function EmpireBaseCache.get(force)
    local p = getSpecificPlayer(0)
    if not p then return nil end
    local base = activeBaseFor(p)
    if not base then return nil end
    -- Always rebuild immediately on: explicit force, switching to a different base, an empty
    -- index, or the 5-min safety net. For an ordinary "items moved" dirty flag, DEBOUNCE -- a
    -- busy base can't trigger back-to-back full re-sweeps; rebuild at most once per MIN_REBUILD_MS.
    serve(base, p, force, false)
    return { base = base, byType = state.byType, containers = state.containers, totalItems = state.totalItems }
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
local _live = { list = nil, built = -1, at = -1 }
local function liveList()
    local now = getTimestampMs()
    if _live.list and _live.built == state.builtMs and (now - _live.at) < LIVE_MS then return _live.list end
    local out = {}
    for _, c in ipairs(state.containers) do if EmpireBaseCache.live(c) then out[#out + 1] = c end end
    _live.list, _live.built, _live.at = out, state.builtMs, now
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
    return { base = base, byType = state.byType, containers = liveList(), totalItems = state.totalItems, outside = true }
end

-- peek() for the reach: the last-built boxes, live ones only. Never rebuilds (panel refresh paths).
function EmpireBaseCache.peekNear()
    if #state.containers == 0 then return nil end
    return { base = state.baseName, containers = liveList(), builtMs = state.builtMs, stale = true }
end

-- The last index that was built, even when the player is NOT in the base right now (get() returns nil
-- outside). For the pre-trip restock, which runs a beat after leaving. Never rebuilds. The caller must
-- check the containers are still live (loaded square) before moving anything out of them.
function EmpireBaseCache.peek()
    if #state.containers == 0 then return nil end
    return { base = state.baseName, byType = state.byType, containers = state.containers, totalItems = state.totalItems, builtMs = state.builtMs, stale = true }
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

-- Cheap in-place adjustment: a build consume removes a KNOWN number of a KNOWN type from the
-- base, so we just decrement the cached count instead of forcing a full re-sweep of the whole
-- base on the next read. The live consume re-verifies real instances before taking, and any
-- small drift is corrected on the next real rebuild (transfer / craft / 5-min safety net).
-- This is what lets you build fence after fence without the base re-indexing each time.
function EmpireBaseCache.noteConsumed(fullType, n)
    if not fullType or not n or n <= 0 then return end
    if state.dirty then return end          -- nothing trustworthy cached; next read rebuilds anyway
    local rec = state.byType[fullType]
    if rec then
        rec.count = rec.count - n
        if rec.count < 0 then rec.count = 0 end
    end
    state.totalItems = state.totalItems - n
    if state.totalItems < 0 then state.totalItems = 0 end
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
    print(string.format("[EmpireBaseCache] %s: %d items / %d containers / %d types",
        tostring(c.base.name), c.totalItems, #c.containers, types))
end

-- Background heartbeat: keep the active base's index warm so reads are instant.
-- Rebuilds on entering a base, and on the REFRESH_MS throttle while inside it.
local function heartbeat()
    local p = getSpecificPlayer(0)
    if not p or p:isDead() then return end
    local base = activeBaseFor(p)
    if not base then
        if state.baseName ~= nil then
            state.baseName = nil; state.byType = {}; state.containers = {}; state.totalItems = 0; state.dirty = true
        end
        return
    end
    local now = getTimestampMs()
    if state.baseName ~= base.name or state.dirty or (now - state.builtMs) >= REFRESH_MS then
        rebuild(base, p)
    end
end
-- Heartbeat OFF by default: the cache builds ON DEMAND (only when sort/craft/build
-- actually reads it), so it costs nothing while you're just walking around the base.
-- Set EmpireBaseCache.HEARTBEAT = true to pre-warm it in the background instead.
EmpireBaseCache.HEARTBEAT = false
if EmpireBaseCache.HEARTBEAT then
    Events.EveryOneMinute.Add(heartbeat)
end

print("[EmpireBaseCache] base material cache loaded (on-demand mode).")

-- ============================================================
-- EVENT-DRIVEN INVALIDATION
-- The cache only rebuilds when the base actually changes. We mark it dirty whenever
-- items move: any inventory transfer (manual grab, auto-sort, looting, crafting haul-in)
-- and any craft or build consume. After that, the next read rebuilds once -- and only once.
-- ============================================================
Events.OnGameStart.Add(function()
    -- every item transfer between containers
    if ISInventoryTransferAction and ISInventoryTransferAction.perform then
        local origT = ISInventoryTransferAction.perform
        ISInventoryTransferAction.perform = function(self)
            origT(self)
            if state.dirty then return end   -- already stale: nothing to do (the common case while looting)
            -- Only a move that touches a base container changes the base. Looting a house, bag-to-bag
            -- shuffles and the truck's own load no longer throw the whole index away.
            local base = false
            pcall(function() base = touchesBase(self.srcContainer) or touchesBase(self.destContainer) end)
            if not base then return end
            -- Skip invalidation for AMMO. "Grab 200 bullets" is 200 separate transfer actions;
            -- ammo counts don't drive sort/craft/build, so we must NOT mark the whole base dirty
            -- (which forces a full ~17k-item re-sweep on the next read) once per round moved.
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
    -- NOTE: building no longer blanket-invalidates the cache. SmartBuild's consume reports the
    -- exact materials it pulled via EmpireBaseCache.noteConsumed(), so the count is decremented
    -- in place instead of re-sweeping the ENTIRE base after every single placement -- that full
    -- per-build re-sweep was the lag between consecutive builds on a big base.
    print("[EmpireBaseCache] event-driven invalidation armed (transfer / craft; build = in-place decrement).")
end)
