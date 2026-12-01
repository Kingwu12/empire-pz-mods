-- Empire QoL - One battery bank powers the whole Empire base (30 Nov 2026).
-- King: "also can you not just make the power bank power everything we defined as base?"
--
-- HOW POWER WORKS (42.22.2 bytecode + Plysken Solar Revolution 3725311427):
--   A square has electricity when its chunk holds a generator position that powers it
--   (IsoGridSquare.haveElectricity -> IsoChunk.isGeneratorPoweringSquare -> IsoGenerator.isPoweringSquare: distance from
--   that position <= GeneratorTileRange, 35 in this save). A switched-on bank is an IsoGenerator, so it reaches 35 tiles.
--   To power its whole building, the solar mod adds a generator position on EVERY square of the building
--   (PowerBankObject_Server.lua psrSweepRect: chunk:addGeneratorPos(x, y, z)), which powers that square at distance 0.
--   haveElectricity reads this live, so nothing needs refreshing.
-- WHAT: the same thing for every tile painted as Empire base (Empire Zones, type "base", every floor painted). While any
--   battery bank standing on a painted base tile is switched on and running (its IsoGenerator is activated: the solar mod
--   only activates it when it is on and has charge), each painted tile gets a position. When none is running, exactly the
--   positions this file added are taken away again (kept in ModData "EmpireSolarBase", so a reload can still undo them).
--   Checked every in-game ten minutes and once about 10 real seconds after load. One console line per change.
-- Guards, from the solar mod's own: a square holding a generator (a bank or a fuel generator) is never touched, so its
--   own position is never removed by us. Positions are only added on squares that exist. A bank whose square is not
--   loaded is "unknown", and then nothing changes. Single player only.
-- NOT BILLED: the solar mod charges a bank for its own building (and areas joined with "Connect this area to the Power
--   Bank"). The rest of the base draws nothing from the batteries.
-- UNVERIFIED in game: that the lights and fridges of the far side of the base come on; the 10-minute lag; a building that
--   straddles the base edge with another bank in its unpainted part could lose that bank's power on the shared tiles for
--   up to 25 s when our last bank switches off (the solar mod re-adds its own building every pass).

EmpireSolarBase = EmpireSolarBase or {}
local M = EmpireSolarBase

local TAG = "[EmpireSolarBase] "
M.BANK_SPRITE = "solarmod_tileset_01_0"   -- PSR WorldUtil.PSRTypes: the Battery Bank
M.MAX_TILES = 8000
M.START_TICKS = 600

local floor = math.floor

local function say(s) print(TAG .. s) end

local function store()
    local d = ModData.getOrCreate("EmpireSolarBase")
    if type(d.added) ~= "table" then d.added = {} end
    if type(d.banks) ~= "table" then d.banks = {} end
    return d
end

local function key(x, y, z) return x .. "," .. y .. "," .. z end

local function unkey(k)
    local x, y, z = string.match(k, "^(-?%d+),(-?%d+),(-?%d+)$")
    if not x then return nil end
    return tonumber(x), tonumber(y), tonumber(z)
end

-- PERFORMANCE (2 Dec 2026, King's log: this pass took about 50 ms every ten minutes). The painted tiles change only
-- when King paints, and Empire Zones bumps EmpireZones.version on every change: the list (and its key set) is built
-- once per change and kept, not every ten minutes. Each pass then looks at each tile's square once (it walked them
-- twice: once for a bank, once more to add the positions). Without a version number, as before: built each pass.
local tilesCache = { ver = nil, zones = nil, list = nil, set = nil }

-- Every painted base tile: { {x, y, z, k}, ... }, capped, and the set of their keys. nil when Empire Zones is not there.
local function tilesAndSet()
    if type(EmpireZones) ~= "table" or type(EmpireZones.all) ~= "function" or type(EmpireZones.parseKey) ~= "function" then
        return nil
    end
    local ver, zs = EmpireZones.version, nil
    pcall(function() zs = EmpireZones.all() end)
    if type(ver) == "number" and tilesCache.list and tilesCache.ver == ver and tilesCache.zones == zs then
        return tilesCache.list, tilesCache.set
    end
    local out, seen = {}, {}
    local ok = pcall(function()
        for _, zone in pairs(zs or {}) do
            if type(zone) == "table" and zone.type == "base" and type(zone.tiles) == "table" then
                for k in pairs(zone.tiles) do
                    local x, y, z = EmpireZones.parseKey(k)
                    if x and y then
                        z = z or 0
                        local kk = key(x, y, z)
                        if not seen[kk] then
                            seen[kk] = true
                            out[#out + 1] = { x, y, z, kk }
                            if #out >= M.MAX_TILES then return end
                        end
                    end
                end
            end
        end
    end)
    if not ok then return nil end
    if type(ver) == "number" then tilesCache.ver, tilesCache.zones, tilesCache.list, tilesCache.set = ver, zs, out, seen end
    return out, seen
end

function M.baseTiles()
    local out = tilesAndSet()
    return out
end

local function generatorOn(sq)
    local objs = sq and sq:getObjects()
    if not objs then return false, nil end
    local has, bank = false, nil
    for i = 0, objs:size() - 1 do
        local o = objs:get(i)
        if instanceof(o, "IsoGenerator") then
            has = true
            local tex = nil
            pcall(function() tex = o:getTextureName() end)
            if tex == M.BANK_SPRITE then bank = o end
        end
    end
    return has, bank
end

local function chunkOf(cell, sq, x, y)
    local ch = nil
    if sq and sq.getChunk then ch = sq:getChunk() end
    if not ch and cell.getChunk then pcall(function() ch = cell:getChunk(floor(x / 8), floor(y / 8)) end) end
    return ch
end

local function chunkFor(cell, x, y, z)
    local sq = cell:getGridSquare(x, y, z)
    return chunkOf(cell, sq, x, y), sq
end

-- One pass. Returns "on", "off", "unknown" or nil (nothing to do here).
function M.check()
    local result = nil
    local ok, err = pcall(function()
        if isClient and isClient() then return end
        local cell = getCell and getCell()
        if not cell then return end
        local tiles, tileSet = tilesAndSet()
        if not tiles then return end
        local d = store()

        -- 1. Is a bank on a painted base tile running? Each tile's square and whether a generator stands there are
        -- kept for step 2a (one look at each square a pass)
        local running, runAt = false, nil
        local banksNow, sqs, gens = {}, {}, {}
        for i, t in ipairs(tiles) do
            local sq = cell:getGridSquare(t[1], t[2], t[3])
            if sq then
                local has, bank = generatorOn(sq)
                sqs[i], gens[i] = sq, has
                if bank then
                    banksNow[t[4]] = true
                    local on = false
                    pcall(function() on = bank:isActivated() end)
                    if on and not running then running, runAt = true, t[4] end
                end
            end
        end
        -- a bank remembered from before, on a base tile that is not loaded now: its state is unknown
        local unknown = false
        for k in pairs(d.banks) do
            if not banksNow[k] then
                local x, y, z = unkey(k)
                if x and tileSet[k] and cell:getGridSquare(x, y, z) == nil then unknown = true
                else d.banks[k] = nil end
            end
        end
        for k in pairs(banksNow) do d.banks[k] = true end

        if running then
            -- 2a. Power every painted tile (re-added each pass: addGeneratorPos skips a position it already has)
            local n, waiting = 0, 0
            for i, t in ipairs(tiles) do
                local sq = sqs[i]
                local ch = sq and chunkOf(cell, sq, t[1], t[2])
                if sq and ch then
                    if not gens[i] then
                        ch:addGeneratorPos(t[1], t[2], t[3])
                        d.added[t[4]] = true
                        n = n + 1
                    end
                else
                    waiting = waiting + 1
                end
            end
            -- a tile no longer painted: take its position back
            local dropped = 0
            for k in pairs(d.added) do
                if not tileSet[k] then
                    local x, y, z = unkey(k)
                    local ch = x and chunkFor(cell, x, y, z)
                    if ch then ch:removeGeneratorPos(x, y, z); d.added[k] = nil; dropped = dropped + 1
                    elseif not x then d.added[k] = nil end
                end
            end
            if not d.on then
                d.on = true
                say("base power ON from the battery bank at " .. tostring(runAt) .. ": " .. n .. " base tiles powered"
                    .. (waiting > 0 and (", " .. waiting .. " more when you get near them") or ""))
            end
            result = "on"
        elseif unknown then
            result = "unknown"
        else
            -- 2b. No bank running: take back exactly what we added
            local removed, left = 0, 0
            for k in pairs(d.added) do
                local x, y, z = unkey(k)
                if not x then
                    d.added[k] = nil
                else
                    local ch, sq = chunkFor(cell, x, y, z)
                    if ch and not (sq and generatorOn(sq)) then
                        ch:removeGeneratorPos(x, y, z)
                        d.added[k] = nil
                        removed = removed + 1
                    elseif ch then
                        d.added[k] = nil      -- a generator stands there now: its position is its own
                    else
                        left = left + 1       -- chunk not loaded: undone when it is
                    end
                end
            end
            if d.on then
                d.on = false
                say("base power OFF (no battery bank on the base is running): " .. removed .. " tiles back to normal"
                    .. (left > 0 and (", " .. left .. " more when you get near them") or ""))
            end
            result = "off"
        end
    end)
    if not ok and not M.failedOnce then M.failedOnce = true; say("check failed: " .. tostring(err)) end
    return result
end

local countdown = M.START_TICKS
local function onTick()
    countdown = countdown - 1
    if countdown > 0 then return end
    pcall(function() Events.OnTick.Remove(onTick) end)
    M.check()
end

pcall(function()
    if Events and Events.EveryTenMinutes then Events.EveryTenMinutes.Add(M.check) end
    if Events and Events.OnTick then Events.OnTick.Add(onTick) end
end)
