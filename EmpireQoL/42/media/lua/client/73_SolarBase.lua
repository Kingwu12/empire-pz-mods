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
M.ASYNC_WORK = 96                           -- at most this many tile/key operations in one frame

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

-- A pass is a small state machine. M.check drains it synchronously for explicit callers/tests; the event hooks below
-- advance only ASYNC_WORK entries per frame. On King's large painted base the old EveryTenMinutes callback put its entire
-- 20-40 ms tile walk in one frame. The sliced path produces the same final state without that periodic hitch.
local function beginCheck()
    if isClient and isClient() then return nil end
    local cell = getCell and getCell()
    if not cell then return nil end
    local tiles, tileSet = tilesAndSet()
    if not tiles then return nil end
    return { phase = "scan", cell = cell, tiles = tiles, tileSet = tileSet, d = store(), i = 1,
        running = false, runAt = nil, unknown = false, banksNow = {}, bankNowKeys = {}, bankKeys = {},
        sqs = {}, gens = {}, n = 0, waiting = 0, removed = 0, left = 0, addedKeys = {} }
end

local function finishCheck(w, result)
    local d = w.d
    if result == "on" and not d.on then
        d.on = true
        say("base power ON from the battery bank at " .. tostring(w.runAt) .. ": " .. w.n .. " base tiles powered"
            .. (w.waiting > 0 and (", " .. w.waiting .. " more when you get near them") or ""))
    elseif result == "off" and d.on then
        d.on = false
        say("base power OFF (no battery bank on the base is running): " .. w.removed .. " tiles back to normal"
            .. (w.left > 0 and (", " .. w.left .. " more when you get near them") or ""))
    end
    w.result, w.done = result, true
end

local function stepCheck(w, limit)
    local used = 0
    while not w.done and used < limit do
        if w.phase == "scan" then
            local t = w.tiles[w.i]
            if not t then
                w.phase = "bankKeys"
                w.iter, w.iterState, w.cursor = pairs(w.d.banks)
            else
                local sq = w.cell:getGridSquare(t[1], t[2], t[3])
                if sq then
                    local has, bank = generatorOn(sq)
                    w.sqs[w.i], w.gens[w.i] = sq, has
                    if bank then
                        if not w.banksNow[t[4]] then w.bankNowKeys[#w.bankNowKeys + 1] = t[4] end
                        w.banksNow[t[4]] = true
                        local on = false
                        pcall(function() on = bank:isActivated() end)
                        if on and not w.running then w.running, w.runAt = true, t[4] end
                    end
                end
                w.i, used = w.i + 1, used + 1
            end
        elseif w.phase == "bankKeys" then
            local k = w.iter(w.iterState, w.cursor)
            if k then
                w.cursor = k
                w.bankKeys[#w.bankKeys + 1] = k
                used = used + 1
            else
                w.phase, w.i = "banks", 1
            end
        elseif w.phase == "banks" then
            local k = w.bankKeys[w.i]
            if not k then
                w.phase, w.i = "remember", 1
            else
                if not w.banksNow[k] then
                    local x, y, z = unkey(k)
                    if x and w.tileSet[k] and w.cell:getGridSquare(x, y, z) == nil then w.unknown = true
                    else w.d.banks[k] = nil end
                end
                w.i, used = w.i + 1, used + 1
            end
        elseif w.phase == "remember" then
            local k = w.bankNowKeys[w.i]
            if k then
                w.d.banks[k] = true
                w.i, used = w.i + 1, used + 1
            elseif w.running then
                w.phase, w.i, w.mode = "power", 1, "on"
            elseif w.unknown then
                finishCheck(w, "unknown")
            else
                w.phase, w.mode = "addedKeys", "off"
                w.iter, w.iterState, w.cursor = pairs(w.d.added)
            end
        elseif w.phase == "power" then
            local t = w.tiles[w.i]
            if not t then
                w.phase = "addedKeys"
                w.iter, w.iterState, w.cursor = pairs(w.d.added)
            else
                local sq = w.sqs[w.i]
                local ch = sq and chunkOf(w.cell, sq, t[1], t[2])
                if sq and ch then
                    if not w.gens[w.i] then
                        ch:addGeneratorPos(t[1], t[2], t[3])
                        w.d.added[t[4]] = true
                        w.n = w.n + 1
                    end
                else
                    w.waiting = w.waiting + 1
                end
                w.i, used = w.i + 1, used + 1
            end
        elseif w.phase == "addedKeys" then
            local k = w.iter(w.iterState, w.cursor)
            if k then
                w.cursor = k
                w.addedKeys[#w.addedKeys + 1] = k
                used = used + 1
            else
                w.phase, w.i = w.mode == "on" and "drop" or "remove", 1
            end
        elseif w.phase == "drop" then
            local k = w.addedKeys[w.i]
            if not k then
                finishCheck(w, "on")
            else
                if not w.tileSet[k] then
                    local x, y, z = unkey(k)
                    local ch = x and chunkFor(w.cell, x, y, z)
                    if ch then ch:removeGeneratorPos(x, y, z); w.d.added[k] = nil
                    elseif not x then w.d.added[k] = nil end
                end
                w.i, used = w.i + 1, used + 1
            end
        elseif w.phase == "remove" then
            local k = w.addedKeys[w.i]
            if not k then
                finishCheck(w, "off")
            else
                local x, y, z = unkey(k)
                if not x then
                    w.d.added[k] = nil
                else
                    local ch, sq = chunkFor(w.cell, x, y, z)
                    if ch and not (sq and generatorOn(sq)) then
                        ch:removeGeneratorPos(x, y, z)
                        w.d.added[k] = nil
                        w.removed = w.removed + 1
                    elseif ch then
                        w.d.added[k] = nil      -- a generator stands there now: its position is its own
                    else
                        w.left = w.left + 1     -- chunk not loaded: undone when it is
                    end
                end
                w.i, used = w.i + 1, used + 1
            end
        end
    end
end

local function failed(err)
    if not M.failedOnce then M.failedOnce = true; say("check failed: " .. tostring(err)) end
end

-- One immediate pass. Returns "on", "off", "unknown" or nil (nothing to do here).
function M.check()
    local w = nil
    local ok, err = pcall(function() w = beginCheck() end)
    if not ok then failed(err); return nil end
    if not w then return nil end
    ok, err = pcall(function() while not w.done do stepCheck(w, 1000000) end end)
    if not ok then failed(err); return nil end
    return w.result
end

local async, again, workerAdded = nil, false, false
local workTick, startAsync
local function stopWorker()
    if not workerAdded then return end
    workerAdded = false
    pcall(function() Events.OnTick.Remove(workTick) end)
end
startAsync = function()
    local ok, err = pcall(function() async = beginCheck() end)
    if not ok then async = nil; failed(err); return end
    if async and not workerAdded then
        workerAdded = true
        pcall(function() Events.OnTick.Add(workTick) end)
    end
end
workTick = function()
    if not async then stopWorker(); return end
    local ok, err = pcall(function() stepCheck(async, M.ASYNC_WORK) end)
    if not ok then async, again = nil, false; failed(err) end
    if async and async.done then
        async = nil
        if again then again = false; startAsync() end
    end
    if not async then stopWorker() end
end

function M.requestCheck()
    if async then again = true; return false end
    startAsync()
    return async ~= nil
end
function M.checkBusy() return async ~= nil end

local countdown = M.START_TICKS
local function startTick()
    countdown = countdown - 1
    if countdown > 0 then return end
    pcall(function() Events.OnTick.Remove(startTick) end)
    M.requestCheck()
end

pcall(function()
    if Events and Events.EveryTenMinutes then Events.EveryTenMinutes.Add(M.requestCheck) end
    if Events and Events.OnTick then Events.OnTick.Add(startTick) end
end)
