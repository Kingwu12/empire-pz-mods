-- ============================================================
-- Empire Zones : painting (client) - layer 1
-- Right-click a tile -> Empire Zones: start a zone, add the exact tile (irregular
-- shapes), add a 5x5 block (bulk), remove, show/hide highlight, delete.
-- Add rectangle (1 Dec 2026): two corners add an open rectangle (a field, a pen, a marsh) to the base.
-- Farm (30 Nov 2026): two corners make a farm zone the crew farms (EmpireQoL 65_CrewFarm). UNVERIFIED IN THE GAME:
-- the corner rows on the right-click menu and the farm highlight.
-- Tiles use the clicked square's REAL z, so rooftops and basements paint correctly
-- (no ground-floor miscalc). Drag-paint cursor is layer 2.
-- ============================================================

local EZ = EmpireZones

local function pObj(player) if type(player) == "number" then return getSpecificPlayer(player) end return player end
local function pNum(player) if type(player) == "number" then return player end return 0 end

local function halo(playerObj, text)
    pcall(function() HaloTextHelper.addTextWithArrow(playerObj, text, "[br/]", false, HaloTextHelper.getColorGreen()) end)
end

-- the exact right-clicked square (correct z); fall back to the tile under the player
local function clickedSquare(worldobjects, player)
    for _, o in ipairs(worldobjects) do
        local sq = nil
        pcall(function() sq = o.getSquare and o:getSquare() or nil end)
        if sq then return sq end
    end
    local pl = pObj(player)
    return pl and pl:getCurrentSquare() or nil
end

-- on-demand highlight of a zone's currently-loaded tiles (not per-frame)
local shown = {}
local function clearShown(playerNum)
    for _, fl in ipairs(shown) do pcall(function() fl:setHighlighted(playerNum, false, false) end) end
    shown = {}
end
local function showZone(playerNum, zone)
    clearShown(playerNum)
    local cell = getCell()
    EZ.forEachTile(zone, function(x, y, z)
        local sq = cell and cell:getGridSquare(x, y, z)
        local fl = sq and sq:getFloor()
        if fl then
            pcall(function() fl:setHighlighted(playerNum, true, false) end)
            shown[#shown + 1] = fl
        end
    end)
end

-- two-corner BASE definition (reliable rectangle; same result as SSC drag-select)
local basePending = nil
local subPending = nil      -- two-corner CUTOUT (subtract rectangle from base)
local function ensureBaseZone()
    for _, z in pairs(EZ.all()) do if z.type == "base" then return z end end
    return EZ.get(EZ.newZone("Base", "base"))
end

-- AUTO-DETECT: flood fill outward from the clicked tile across THIS floor. Walls and
-- fences stop the fill (isBlockedTo); doors and windows are passed so interior rooms
-- join the yard. A perimeter gate standing OPEN leaks the fill into the world -- the
-- tile cap catches that and we retry in STRICT mode (doors block too) and say so.
-- Trees can block isBlockedTo and leave holes behind them: patch holes with the
-- existing Add-tile / Add-5x5 smoothing tools afterwards.
local MAX_FILL = 6000
local function floodDetect(startSq, passDoors)
    local cell = getCell()
    local z = startSq:getZ()
    local visited = {}
    local order = {}
    local queue = { { startSq:getX(), startSq:getY() } }
    visited[EZ.key(startSq:getX(), startSq:getY(), z)] = true
    while #queue > 0 do
        local cur = table.remove(queue)
        order[#order + 1] = cur
        if #order > MAX_FILL then return nil, #order end
        local csq = cell:getGridSquare(cur[1], cur[2], z)
        if csq then
            for _, d in ipairs({ {1,0}, {-1,0}, {0,1}, {0,-1} }) do
                local nx, ny = cur[1] + d[1], cur[2] + d[2]
                local k = EZ.key(nx, ny, z)
                if not visited[k] then
                    local nsq = cell:getGridSquare(nx, ny, z)
                    if nsq then
                        local blocked = false
                        pcall(function() blocked = csq:isBlockedTo(nsq) end)
                        if blocked and passDoors then
                            local dw = false
                            pcall(function() dw = csq:isDoorTo(nsq) or csq:isWindowTo(nsq) end)
                            if dw then blocked = false end
                        elseif not blocked and not passDoors then
                            -- STRICT: an open gate or a smashed window is not isBlockedTo, so it leaked
                            -- in both modes. Strict now treats every door and window edge as a wall.
                            local dw = false
                            pcall(function() dw = csq:isDoorTo(nsq) or csq:isWindowTo(nsq) end)
                            if dw then blocked = true end
                        end
                        if not blocked then
                            visited[k] = true
                            queue[#queue + 1] = { nx, ny }
                        end
                    end
                end
            end
        end
    end
    return order, #order
end

-- BUILDING MODE: every square of the building you stand in, on every floor and the basement: a walk
-- over neighbouring squares (4 sides plus up and down) that report the same building. A yard that is
-- open to the street can never close for the flood fill, so a compound of several buildings is set
-- one press per building; each press adds to the one base zone.
local MAX_BUILDING = 20000
local DIRS6 = { {1,0,0}, {-1,0,0}, {0,1,0}, {0,-1,0}, {0,0,1}, {0,0,-1} }
local function buildingOf(sq)
    local b = nil
    pcall(function() b = sq:getBuilding() end)
    return b
end
local function buildingTiles(startSq)
    local b = buildingOf(startSq)
    if not b then return nil end
    local bid = nil
    pcall(function() bid = b:getID() end)
    local function same(s)
        local b2 = buildingOf(s)
        if not b2 then return false end
        if b2 == b then return true end
        local id2 = nil
        pcall(function() id2 = b2:getID() end)
        return bid ~= nil and id2 == bid
    end
    local cell = getCell()
    local sx, sy, sz = startSq:getX(), startSq:getY(), startSq:getZ()
    local seen, out = { [EZ.key(sx, sy, sz)] = true }, {}
    local q, head = { { sx, sy, sz } }, 1
    while head <= #q do
        local c = q[head]; head = head + 1
        out[#out + 1] = c
        if #out > MAX_BUILDING then return nil end
        for _, d in ipairs(DIRS6) do
            local nx, ny, nz = c[1] + d[1], c[2] + d[2], c[3] + d[3]
            local k = EZ.key(nx, ny, nz)
            if not seen[k] then
                seen[k] = true
                local s = cell:getGridSquare(nx, ny, nz)
                if s and same(s) then q[#q + 1] = { nx, ny, nz } end
            end
        end
    end
    return out
end

-- the base's footprint size, said after every define and printed to console.txt
local function sizeNote(zone)
    local x1, x2, y1, y2
    EZ.forEachTile(zone, function(x, y)
        x1 = x1 and math.min(x1, x) or x; x2 = x2 and math.max(x2, x) or x
        y1 = y1 and math.min(y1, y) or y; y2 = y2 and math.max(y2, y) or y
    end)
    if not x1 then return "" end
    local w, h = x2 - x1 + 1, y2 - y1 + 1
    print(string.format("[EmpireZones] base footprint %d,%d to %d,%d (%d x %d tiles, %d tiles painted)",
        x1, y1, x2, y2, w, h, EZ.tileCount(zone)))
    return " Base is now " .. w .. " x " .. h .. " tiles."
end

-- the smart define, shared by the right-click entry and the Empire menu (21_EmpireMenu.lua): flood-fill the walled
-- area around `sq` and stamp every real floor of it into the base zone. When the fill gets out (a yard open to
-- the street, a smashed window) and you stand in a building, that whole building is added instead.
local function autoDetectAt(pl, sq, playerNum)
    local x, y, z = sq:getX(), sq:getY(), sq:getZ()
    local tiles, n = floodDetect(sq, true)
    local mode = "doors passed"
    if not tiles and buildingOf(sq) then
        local bt = buildingTiles(sq)
        if bt then
            local zone = ensureBaseZone()
            for _, t in ipairs(bt) do EZ.addTile(zone.id, t[1], t[2], t[3]) end
            showZone(playerNum, zone)
            halo(pl, "The yard is open, so I added this whole building (" .. #bt .. " tiles, every floor)."
                .. " Do the same inside each other building: they all join one base."
                .. sizeNote(zone))
            pcall(function() if EmpireBases and EmpireBases.syncKSToOurBase then EmpireBases.syncKSToOurBase(pl) end end)
            return
        end
    end
    if not tiles then
        tiles, n = floodDetect(sq, false)
        mode = "strict -- the fill got out through an open gate, door or window, so those counted as walls this run"
    end
    if not tiles then
        halo(pl, "This spot is open to the world, so there is nothing to fill. Stand inside a building and try again: that adds the whole building.")
        return
    end
    local zone = ensureBaseZone()
    local down = (EmpireBases and EmpireBases.BASEMENT_REACH) or 6
    local up   = (EmpireBases and EmpireBases.FLOOR_SPREAD) or 2
    local cell2 = getCell()
    local painted = 0
    for _, t in ipairs(tiles) do
        for z2 = z - down, z + up do
            local okz = (z2 == z)
            if not okz then
                local s2 = cell2:getGridSquare(t[1], t[2], z2)
                if s2 then
                    local fl = nil
                    pcall(function() fl = s2:getFloor() end)
                    okz = fl ~= nil
                end
            end
            if okz then EZ.addTile(zone.id, t[1], t[2], z2); painted = painted + 1 end
        end
    end
    showZone(playerNum, zone)
    halo(pl, "Auto-detected " .. #tiles .. " footprint tiles -> " .. painted .. " painted incl. basement (" .. mode .. "). Total: " .. EZ.tileCount(zone) .. "." .. sizeNote(zone))
    pcall(function() if EmpireBases and EmpireBases.syncKSToOurBase then EmpireBases.syncKSToOurBase(pl) end end)
end

EmpireZonesPaint = {
    -- the existing base zone, or nil (never creates one)
    baseZone = function()
        for _, zz in pairs(EZ.all()) do if zz.type == "base" then return zz end end
        return nil
    end,
    -- define the base from the tile the player stands on
    autoDetect = function(player)
        local pl = pObj(player or 0)
        local sq = pl and pl:getCurrentSquare() or nil
        if not sq then return false end
        autoDetectAt(pl, sq, pNum(player or 0))
        return true
    end,
    show = function(player)
        local zz = EmpireZonesPaint.baseZone()
        if zz then showZone(pNum(player or 0), zz) end
        return zz ~= nil
    end,
    hide = function(player) clearShown(pNum(player or 0)) end,
    -- is the outline lit now (the Empire menu's one outline switch, 1 Dec 2026)
    isShown = function() return #shown > 0 end,
}

-- add a rectangle to the base (1 Dec 2026, King: a farm and animal area in the open marsh beside the base, where
-- "Add to base here" has no walls to follow and 5x5 patches are slow). Ground on the corners' floor only: an open
-- plot has no upstairs. At most RECT_SIDE_MAX a side per rectangle (the base index walks every tile); do two for more.
local RECT_SIDE_MAX = 60
function EmpireZonesPaint.addRect(player, x1, y1, x2, y2, z)
    local pl = pObj(player or 0)
    local ax1, ax2 = math.min(x1, x2), math.max(x1, x2)
    local ay1, ay2 = math.min(y1, y2), math.max(y1, y2)
    local w, h = ax2 - ax1 + 1, ay2 - ay1 + 1
    if w > RECT_SIDE_MAX or h > RECT_SIDE_MAX then
        local msg = "Too big: " .. w .. "x" .. h .. ". A rectangle is at most " .. RECT_SIDE_MAX
            .. " tiles a side; add a big area as two or more rectangles. Cancelled."
        halo(pl, msg)
        return false, msg
    end
    local zone = ensureBaseZone()
    local before = EZ.tileCount(zone)
    for ax = ax1, ax2 do for ay = ay1, ay2 do EZ.addTile(zone.id, ax, ay, z) end end
    local added = EZ.tileCount(zone) - before
    showZone(pNum(player or 0), zone)
    local msg = "Added " .. w .. "x" .. h .. " to the base (" .. added .. " new tiles, " .. EZ.tileCount(zone) .. " total)."
        .. sizeNote(zone)
    halo(pl, msg)
    print("[EmpireZones] rectangle " .. ax1 .. "," .. ay1 .. " to " .. ax2 .. "," .. ay2 .. " z" .. z .. " added to the base (" .. added .. " new tiles)")
    pcall(function() if EmpireBases and EmpireBases.syncKSToOurBase then EmpireBases.syncKSToOurBase(pl) end end)
    return true, msg
end

-- the farm painter (30 Nov 2026): two corners make an Empire farm zone (type "farm"); the crew's fields follow it
local farmPending = nil
local FARM_SIDE_MAX = 60
local function farmAt(x, y, z)
    local k = EZ.key(x, y, z)
    for id, zz in pairs(EZ.all()) do
        if type(zz) == "table" and zz.type == "farm" and zz.tiles and zz.tiles[k] then return zz, zz.id or id end
    end
    return nil
end
local function farmCount()
    local n = 0
    for _, zz in pairs(EZ.all()) do if type(zz) == "table" and zz.type == "farm" then n = n + 1 end end
    return n
end
local function syncFarm(pl)
    if EmpireCrewFarm and type(EmpireCrewFarm.sync) == "function" then
        local ok, err = pcall(EmpireCrewFarm.sync, true, pl)
        if not ok then print("[EmpireZones] crew farm sync failed: " .. tostring(err)) end
    end
end

local function onFill(player, context, worldobjects)
    local pl = pObj(player); if not pl then return end
    local sq = clickedSquare(worldobjects, player); if not sq then return end
    local x, y, z = sq:getX(), sq:getY(), sq:getZ()
    local playerNum = pNum(player)

    local opt = context:addOption("Empire Zones", nil, nil)
    local sub = ISContextMenu:getNew(context)
    context:addSubMenu(opt, sub)

    -- MINIMAL MENU (King's directive): the smart define does the heavy lifting;
    -- everything else is patch / trim / verify / reset. The room, building,
    -- two-corner and per-type painters were clutter and are gone -- existing zone
    -- DATA of other types still works, only their paint options were removed.

    -- 1) THE smart define: flood-fill the walled area, stamp every real floor
    sub:addOption("Add to base here (the walled area, or this whole building; all floors + basement)", pl, function()
        autoDetectAt(pl, sq, playerNum)
    end)

    -- 2) patch a hole the fill missed (tree shadows etc.)
    sub:addOption("Patch: add 5x5 here", pl, function()
        local zone = ensureBaseZone()
        EZ.addBlock(zone.id, x, y, z, 2)
        showZone(playerNum, zone)
        halo(pl, "Patched 5x5 (" .. EZ.tileCount(zone) .. " tiles total)")
    end)

    -- 2b) a whole open rectangle (a yard, a field, a pen): two corners
    if not basePending then
        sub:addOption("Add rectangle to base: corner 1 here", pl, function()
            basePending = { x = x, y = y, z = z }
            halo(pl, "Rectangle corner 1 set - right-click the opposite corner.")
        end)
    else
        sub:addOption("Add rectangle to base: FINISH here", pl, function()
            local c = basePending; basePending = nil
            if c.z ~= z then
                halo(pl, "Both corners must be on the same floor. Cancelled.")
                return
            end
            EmpireZonesPaint.addRect(pl, c.x, c.y, x, y, z)
        end)
        sub:addOption("Add rectangle: cancel", pl, function() basePending = nil; halo(pl, "Cancelled.") end)
    end

    -- 3) trim: carve a rectangle out of the base
    if not subPending then
        sub:addOption("Trim: cutout corner 1 here", pl, function()
            subPending = { x = x, y = y, z = z }
            halo(pl, "Cutout corner 1 set - right-click the opposite corner.")
        end)
    else
        sub:addOption("Trim: FINISH cutout here", pl, function()
            local c = subPending; subPending = nil
            local zone = ensureBaseZone()
            local ax1, ax2 = math.min(c.x, x), math.max(c.x, x)
            local ay1, ay2 = math.min(c.y, y), math.max(c.y, y)
            for ax = ax1, ax2 do for ay = ay1, ay2 do EZ.removeTile(zone.id, ax, ay, z) end end
            showZone(playerNum, zone)
            halo(pl, "Cutout removed: " .. (ax2 - ax1 + 1) .. "x" .. (ay2 - ay1 + 1) .. " (" .. EZ.tileCount(zone) .. " left)")
            pcall(function() if EmpireBases and EmpireBases.syncKSToOurBase then EmpireBases.syncKSToOurBase(pl) end end)
        end)
        sub:addOption("Trim: cancel", pl, function() subPending = nil; halo(pl, "Cancelled.") end)
    end

    -- 4) FARM (30 Nov 2026): a rectangle the crew farms (65_CrewFarm makes it NPC Crew fields at the nearest beacon).
    -- Brought back as two corners because a farm is an open plot with no walls for the smart define to follow.
    local farm, farmId = farmAt(x, y, z)
    if not farmPending then
        sub:addOption("Farm: corner 1 here", pl, function()
            farmPending = { x = x, y = y, z = z }
            halo(pl, "Farm corner 1 set - right-click the opposite corner.")
        end)
    else
        sub:addOption("Farm: FINISH here (the crew farms it)", pl, function()
            local c = farmPending; farmPending = nil
            local fx1, fx2 = math.min(c.x, x), math.max(c.x, x)
            local fy1, fy2 = math.min(c.y, y), math.max(c.y, y)
            if fx2 - fx1 + 1 > FARM_SIDE_MAX or fy2 - fy1 + 1 > FARM_SIDE_MAX then
                halo(pl, "Too big: a farm is at most " .. FARM_SIDE_MAX .. " tiles a side. Cancelled.")
                return
            end
            local id = EZ.newZone("Farm " .. (farmCount() + 1), "farm")
            for fx = fx1, fx2 do for fy = fy1, fy2 do EZ.addTile(id, fx, fy, c.z) end end
            showZone(playerNum, EZ.get(id))
            halo(pl, "Farm set: " .. (fx2 - fx1 + 1) .. "x" .. (fy2 - fy1 + 1) .. " (" .. EZ.tileCount(EZ.get(id)) .. " tiles)")
            syncFarm(pl)
        end)
        sub:addOption("Farm: cancel", pl, function() farmPending = nil; halo(pl, "Cancelled.") end)
    end
    if farm then
        sub:addOption("Farm: delete this farm (" .. tostring(farm.name) .. ")", pl, function()
            clearShown(playerNum)
            EZ.delete(farmId)
            halo(pl, "Farm deleted.")
            syncFarm(pl)
        end)
    end

    -- 5) verify
    sub:addOption("Show base highlight", pl, function()
        showZone(playerNum, ensureBaseZone())
    end)
    sub:addOption("Hide highlight", pl, function() clearShown(playerNum) end)

    -- 6) reset
    sub:addOption("Delete base zone (start over)", pl, function()
        clearShown(playerNum)
        for id, zz in pairs(EZ.all()) do
            if zz.type == "base" then EZ.delete(zz.id or id) end
        end
        halo(pl, "Base zone deleted -- use Add to base here to set it again.")
    end)
end

Events.OnFillWorldObjectContextMenu.Add(onFill)
print("[EmpireZones] layer 1 loaded. Right-click a tile -> Empire Zones.")
