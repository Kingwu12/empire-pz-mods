-- Empire QoL :: 17_PreTripRestock.lua  (27 Nov 2026, B42.22)
-- King: "i love empire building but dont like the sorting and small things".
-- PRE-TRIP RESTOCK: before he heads out, the survivor's guns are stocked from base storage, the way a crew
-- member checks a kit before a run. For every ranged weapon in his hands or on his hotbar (the same guns
-- the sorter already protects as "loadout"):
--   * MAG_TARGET spare magazines of that gun's magazine type (fullest first),
--   * ROUND_TARGET loose rounds of its ammo type,
-- taken from base storage into the body inventory (real items moved, never spawned), then the vanilla
-- load actions fill the mags (39_TopOffMags, the game's own ISLoadBulletsInMagazine).
-- Three moments, none per frame:
--   BASE    every 10-minute beat while he is inside the base (only does anything when a gun is short),
--   VEHICLE the moment he gets into a vehicle inside the base (one-shot OnEnterVehicle; instant moves only),
--   EDGE    a beat or two after he walked out of the base, if he is still close and the base's storage is
--           still loaded: catches the case where he left before the beat came round (uses the last base
--           index, EmpireBaseCache.peek(); every container is checked to still sit on a loaded square).
-- TRIP KIT (same three moments, King: "water, food, bandages, painkillers for a trip"): he is also topped up
-- from base storage to a small kit, skipping whatever he already carries: 1 water container holding drinkable
-- water (fullest first), 2 food items (the ones that never spoil first, then the freshest, never rotten),
-- 2 bandages (Base.Bandage, else the sterilized one), 1 painkillers (Base.Pills). Every item taken is
-- held (EmpireAutoChores.hold) so the auto-sort does not put it straight back. CFG.KIT_ENABLED = false turns it off.
-- TRIP KIT OFF (1 Dec 2026). King: "right now it just randomy goes off everynow and then when im in base... and it
-- just gives me two food... so not much point... i think we just dont have it... if we want auto eat at base we could
-- have a separate system desiened". It was also the car-entry hitch: his console showed OnEnterVehicle taking 555 ms in
-- this file, the water/food pass walking all ~550 base boxes and ~23,000 items. The gun restock (mags and rounds,
-- through the base index) stays on. The kit code stays here, off, so it can come back as its own designed system.
-- WHOLE MODULE OFF (1 Dec 2026, evening). King: "nah i have never seen the gun ammo top up at base go off auto...
-- ive always manually being doing it myself it fine... off". CFG.ENABLED = false: no base beat, no car-boarding pass,
-- no just-left-base catch-up, no mag top-off from here. The Empire menu's "Top off mags" button (39_TopOffMags) is
-- separate and still works by hand. The code stays here, off.
-- It never takes guns, never takes favourites, never goes over 90% of his carry weight, and backs off for
-- an hour of game time per ammo type the base has none of.
--
-- PERFORMANCE: the check is a walk over what he carries (a few dozen items) once per beat, plus a base index
-- lookup only when something is short (water and food need one pass over the base containers, only while a kit
-- slot is short and not backed off; bandages and painkillers use the index). No scan of the world, no per-frame handler.

local CFG = {
    ENABLED       = false, -- off since 1 Dec 2026 (King: "ive always manually being doing it myself it fine... off")
    MAG_TARGET    = 3,    -- spare mags per magazine type
    ROUND_TARGET  = 40,   -- loose rounds per ammo type
    MAX_MOVE      = 150,  -- items moved per restock (instant list moves; three guns need ~130)
    BACKOFF_BEATS = 6,    -- an ammo type the base has none of is not looked for again for this many beats
    WEIGHT_LIMIT  = 0.9,  -- do not pack more above this fraction of max carry weight
    EDGE_REACH    = 30,   -- tiles from the base rectangle within which the EDGE catch-up still runs
    TOPOFF        = true, -- queue the vanilla mag-loading afterwards (BASE path only)
    TOPOFF_EVERY  = 6,    -- beats between "are any mags part-empty?" checks when nothing was restocked
    -- trip kit
    KIT_ENABLED   = false, -- off since 1 Dec 2026 (King: "i think we just dont have it"), see the header
    KIT_WATER     = 1,    -- water containers holding drinkable water
    KIT_FOOD      = 2,    -- food items (never-spoiling first, then fresh; never rotten)
    KIT_BANDAGE   = 2,
    KIT_PAINKILLERS = 1,
    WATER_MIN     = 0.3,  -- litres: a bottle with less than this does not count as water in the kit
    WATER_MAX_CAP = 2.5,  -- litres: buckets and jugs are not a trip bottle
    FOOD_MIN_HUNGER = 0.05, -- food that moves hunger less than this is a crumb, not a ration
    FAR_FUTURE    = 100000, -- spoil age at or above this = never spoils
}
local BANDAGES = { "Base.Bandage", "Base.AlcoholBandage" }
local PAINKILLER = "Base.Pills"   -- display name "Painkillers" (EN ItemName.json)

local AC = EmpireAutoChores
local m = AC.m

local state = { backoff = {}, lastTopOff = -99, last = nil }
EmpireAutoRestock = { cfg = CFG, state = state }

local function lower(s) return tostring(s or ""):lower() end

local function isRangedGun(w)
    local g = false
    pcall(function() g = w ~= nil and instanceof(w, "HandWeapon") and w:isRanged() == true end)
    return g
end

-- ammo item full type of a gun / magazine (vanilla reads it as getAmmoType():getItemKey())
local function ammoKey(x)
    local at = m(x, "getAmmoType")
    if at == nil then return nil end
    if type(at) == "string" then return at ~= "" and at or nil end
    local k = m(at, "getItemKey")
    return k and tostring(k) or nil
end

-- the ranged weapons he is actually carrying ready: hands + hotbar (the sorter's own loadout set)
local function guns(player)
    local out, seen = {}, {}
    local function add(w) if w and not seen[w] and isRangedGun(w) then seen[w] = true; out[#out + 1] = w end end
    add(m(player, "getPrimaryHandItem")); add(m(player, "getSecondaryHandItem"))
    pcall(function()
        local hb = getPlayerHotbar(player:getPlayerNum())
        if hb and hb.attachedItems then for _, it in pairs(hb.attachedItems) do add(it) end end
    end)
    return out
end

-- what the guns want: wantMag[fullType] = target, wantRound[fullType] = target
local function wants(gs)
    local wm, wr = {}, {}
    for _, g in ipairs(gs) do
        local mt = m(g, "getMagazineType")
        if type(mt) == "string" and mt ~= "" then wm[mt] = CFG.MAG_TARGET end
        local ak = ammoKey(g)
        if ak then wr[ak] = CFG.ROUND_TARGET end
    end
    return wm, wr
end

local function weightRatio(player)
    local r = 0
    pcall(function()
        local w, mx = player:getInventoryWeight(), player:getMaxWeight()
        if w and mx and mx > 0 then r = w / mx end
    end)
    return r
end

-- carried counts of the wanted types (lower-cased full type -> n), over every carried container
local function carriedCounts(player, wm, wr)
    local cm, cr = {}, {}
    local lm, lr = {}, {}
    for ft in pairs(wm) do lm[lower(ft)] = ft end
    for ft in pairs(wr) do lr[lower(ft)] = ft end
    for _, cont in ipairs(AC.carriedContainers(player)) do
        local items = nil
        pcall(function() items = cont:getItems() end)
        local n = items and (m(items, "size") or 0) or 0
        for i = 0, n - 1 do
            local it = m(items, "get", i)
            local ft = it and lower(m(it, "getFullType"))
            if ft then
                if lm[ft] then cm[lm[ft]] = (cm[lm[ft]] or 0) + 1 end
                if lr[ft] then cr[lr[ft]] = (cr[lr[ft]] or 0) + 1 end
            end
        end
    end
    return cm, cr
end

-- is this base container still safe to take from (its object sits on a loaded square)?
local function live(cont)
    local parent = m(cont, "getParent")
    return parent ~= nil and m(parent, "getSquare") ~= nil
end

local function sourcesFor(ft, how)
    local list = {}
    -- boarding a vehicle reads the last-built index too: get() would re-sweep the whole base right as he
    -- gets in when anything had moved (the car-entry hitch). take() re-checks every item anyway.
    if how == "edge" or how == "vehicle" then
        local pk = nil
        pcall(function() pk = EmpireBaseCache.peek() end)
        if not pk and how == "vehicle" then   -- nothing built yet this session: build it once
            pcall(function() list = EmpireBaseCache.containersFor(ft) or {} end)
            return list
        end
        local rec = pk and pk.byType and pk.byType[ft]
        for _, c in ipairs(rec and rec.containers or {}) do if live(c) then list[#list + 1] = c end end
    else
        pcall(function() list = EmpireBaseCache.containersFor(ft) or {} end)
    end
    return list
end

-- take up to `n` items of exact type `ft` from `srcs` into the body inventory; mags fullest first
local function take(player, ft, n, srcs, isMag, taken, capped)
    local cands = {}
    for _, src in ipairs(srcs) do
        local items = nil
        pcall(function() items = src:getItems() end)
        local c = items and (m(items, "size") or 0) or 0
        for i = 0, c - 1 do
            local it = m(items, "get", i)
            if it and m(it, "getFullType") == ft and not m(it, "isFavorite") then
                cands[#cands + 1] = { item = it, src = src, ammo = isMag and (tonumber(m(it, "getCurrentAmmoCount")) or 0) or 0 }
            end
        end
    end
    if isMag then table.sort(cands, function(a, b) return a.ammo > b.ammo end) end
    local got = 0
    for _, c in ipairs(cands) do
        if got >= n then break end
        if capped and weightRatio(player) >= CFG.WEIGHT_LIMIT then break end
        if AC.fetch(player, c.item, c.src) then
            got = got + 1
            if taken then taken[#taken + 1] = c.item end
        else break end
    end
    return got
end


-- ---- TRIP KIT: water, food, bandages, painkillers ----
local function isFoodItem(it)
    local f = false
    pcall(function() f = instanceof(it, "Food") end)
    return f
end

-- drinkable water in a bottle-sized container: amount in litres, or nil (vanilla reads the fluid the same way)
local function waterAmount(it)
    local fc = m(it, "getFluidContainer")
    if not fc or m(it, "isFavorite") or m(fc, "isEmpty") then return nil end
    local pf = m(fc, "getPrimaryFluid")
    if not pf or m(fc, "isTaintedStatusKnown") then return nil end
    if m(pf, "getFluidTypeString") ~= "Water" then return nil end
    local cap = tonumber(m(fc, "getCapacity")) or 0
    if cap > CFG.WATER_MAX_CAP then return nil end
    local a = tonumber(m(fc, "getAmount")) or 0
    if a < CFG.WATER_MIN then return nil end
    return a
end

-- a ration worth carrying: score (higher = take first) or nil. Never rotten, never burnt, never a crumb or bait.
local function foodScore(it)
    if not isFoodItem(it) then return nil end
    if m(it, "isFavorite") or m(it, "isRotten") or m(it, "isBurnt") or m(it, "isFrozen") or m(it, "isSpice")
       or m(it, "isTainted") or m(it, "isAlcoholic") then return nil end
    if m(it, "isbDangerousUncooked") and not m(it, "isCooked") then return nil end
    local si = m(it, "getScriptItem")
    if si and m(si, "isCantEat") then return nil end
    if m(it, "isFishingLure") == true then return nil end
    if -(tonumber(m(it, "getHungChange")) or 0) < CFG.FOOD_MIN_HUNGER then return nil end
    local off, age = tonumber(m(it, "getOffAgeMax")), tonumber(m(it, "getAge"))
    if off == nil or off <= 0 or off >= CFG.FAR_FUTURE then return CFG.FAR_FUTURE end   -- never spoils
    return off - (age or 0)                                                              -- days left: freshest first
end

local function kitCarried(player)
    local have = { water = 0, food = 0, bandage = 0, pills = 0 }
    local isB = {}
    for _, ft in ipairs(BANDAGES) do isB[lower(ft)] = true end
    for _, cont in ipairs(AC.carriedContainers(player)) do
        local items = nil
        pcall(function() items = cont:getItems() end)
        local n = items and (m(items, "size") or 0) or 0
        for i = 0, n - 1 do
            local it = m(items, "get", i)
            if it then
                local ft = lower(m(it, "getFullType"))
                if isB[ft] then have.bandage = have.bandage + 1
                elseif ft == lower(PAINKILLER) then have.pills = have.pills + 1
                elseif waterAmount(it) then have.water = have.water + 1
                elseif foodScore(it) then have.food = have.food + 1 end
            end
        end
    end
    return have
end

-- the base containers to walk for water and food (the same index choice as sourcesFor)
local function baseWalk(how)
    local pk = nil
    if how == "edge" or how == "vehicle" then
        pcall(function() pk = EmpireBaseCache.peek() end)
        if pk then
            local list = {}
            for _, c in ipairs(pk.containers or {}) do if live(c) then list[#list + 1] = c end end
            return list
        end
        if how == "edge" then return {} end
    end
    if EmpireBaseCache.get then pcall(function() pk = EmpireBaseCache.get() end) end
    return pk and pk.containers or {}
end

local function itemName(it)
    return tostring(m(it, "getName") or m(it, "getFullType") or "?")
end

-- Tops the kit up. Returns the list of what was taken (display names, with a slot tag), possibly empty.
local function restockKit(player, how)
    local took = {}
    if not CFG.KIT_ENABLED then return took end
    if weightRatio(player) >= CFG.WEIGHT_LIMIT then return took end
    local have = kitCarried(player)
    local beat = AC.state.beat or 0
    local function open(slot, target)
        return (target - have[slot]) > 0 and (state.backoff["kit:" .. slot] or 0) <= beat
    end
    local function done(slot, got, names)
        if got == 0 then state.backoff["kit:" .. slot] = beat + CFG.BACKOFF_BEATS end
        have[slot] = have[slot] + got
        for _, nm in ipairs(names) do took[#took + 1] = slot .. ":" .. nm end
    end
    local function grab(slot, it, src)
        if weightRatio(player) >= CFG.WEIGHT_LIMIT then return false end
        if not AC.fetch(player, it, src) then return false end
        AC.hold(it)
        return true
    end

    -- water and food: one pass over the base containers for whichever is short
    local wantW, wantF = open("water", CFG.KIT_WATER), open("food", CFG.KIT_FOOD)
    if wantW or wantF then
        local ws, fs = {}, {}
        for _, src in ipairs(baseWalk(how)) do
            local items = nil
            pcall(function() items = src:getItems() end)
            local c = items and (m(items, "size") or 0) or 0
            for i = 0, c - 1 do
                local it = m(items, "get", i)
                if it and not m(it, "isFavorite") then
                    local a = wantW and waterAmount(it)
                    if a then ws[#ws + 1] = { item = it, src = src, score = a }
                    elseif wantF then
                        local sc = foodScore(it)
                        if sc then fs[#fs + 1] = { item = it, src = src, score = sc } end
                    end
                end
            end
        end
        local function fill(slot, target, list)
            table.sort(list, function(a, b) return a.score > b.score end)
            local got, names = 0, {}
            for _, c in ipairs(list) do
                if got >= target - have[slot] then break end
                if not grab(slot, c.item, c.src) then break end
                got = got + 1; names[#names + 1] = itemName(c.item)
            end
            done(slot, got, names)
        end
        if wantW then fill("water", CFG.KIT_WATER, ws) end
        if wantF then fill("food", CFG.KIT_FOOD, fs) end
    end

    -- bandages and painkillers: exact types, through the index
    local function byType(slot, target, fts)
        if not open(slot, target) then return end
        local got, names = 0, {}
        for _, ft in ipairs(fts) do
            local need = target - have[slot] - got
            if need <= 0 then break end
            local srcs = sourcesFor(ft, how)
            if #srcs > 0 then
                local taken = {}
                local g = take(player, ft, need, srcs, false, taken, true)
                for _, it in ipairs(taken) do AC.hold(it); names[#names + 1] = itemName(it) end
                got = got + g
            end
        end
        done(slot, got, names)
    end
    byType("bandage", CFG.KIT_BANDAGE, BANDAGES)
    byType("pills", CFG.KIT_PAINKILLERS, { PAINKILLER })
    return took
end
EmpireAutoRestock.restockKit = restockKit

-- Returns mags, rounds moved, kit list. how = "base" | "vehicle" | "edge".
local function restock(player, how)
    local magsMoved, roundsMoved = 0, 0
    local gs = guns(player)
    if #gs > 0 and weightRatio(player) < CFG.WEIGHT_LIMIT then
        local wm, wr = wants(gs)
        local cm, cr = carriedCounts(player, wm, wr)
        local beat = AC.state.beat or 0
        local budget = CFG.MAX_MOVE

        local function step(want, have, isMag)
            for ft, target in pairs(want) do
                local deficit = target - (have[ft] or 0)
                if deficit > 0 and budget > 0 and (state.backoff[ft] or 0) <= beat then
                    local srcs = sourcesFor(ft, how)
                    local got = (#srcs > 0) and take(player, ft, math.min(deficit, budget), srcs, isMag) or 0
                    budget = budget - got
                    if got == 0 then state.backoff[ft] = beat + CFG.BACKOFF_BEATS end
                    if isMag then magsMoved = magsMoved + got else roundsMoved = roundsMoved + got end
                end
            end
        end
        step(wm, cm, true)
        step(wr, cr, false)
    end
    local kit = {}
    pcall(function() kit = restockKit(player, how) end)
    if magsMoved + roundsMoved + #kit > 0 then
        state.last = { how = how, beat = AC.state.beat or 0, mags = magsMoved, rounds = roundsMoved, kit = kit }
        local parts = {}
        if magsMoved + roundsMoved > 0 then parts[#parts + 1] = string.format("%d mags, %d rounds", magsMoved, roundsMoved) end
        if #kit > 0 then parts[#parts + 1] = string.format("%d kit items", #kit) end
        AC.say(player, "Packed for the trip: " .. table.concat(parts, ", "), true)
        print("[EmpireAutoRestock] " .. how .. ":"
            .. (magsMoved + roundsMoved > 0 and string.format(" +%d mags +%d rounds", magsMoved, roundsMoved) or "")
            .. (#kit > 0 and (" kit: " .. table.concat(kit, "; ")) or ""))
    end
    return magsMoved, roundsMoved, kit
end
EmpireAutoRestock.restock = restock

-- ---- EDGE: still close to the base after leaving it? ----
local function baseRect(name)
    local b = nil
    pcall(function() b = EmpireBases.getEmpireZoneBase() end)
    if b and (name == nil or name == "Main" or b.name == name) then return b end
    pcall(function()
        for _, x in ipairs(EmpireBases.list()) do if x.name == name then b = x; break end end
    end)
    return b
end

local function nearBase(player)
    local pk = nil
    pcall(function() pk = EmpireBaseCache.peek() end)
    if not pk then return false end
    local b = baseRect(pk.base)
    if not b then return false end
    local px, py = 0, 0
    pcall(function() px, py = player:getX(), player:getY() end)
    local dx = math.max(math.min(b.x1, b.x2) - px, 0, px - math.max(b.x1, b.x2))
    local dy = math.max(math.min(b.y1, b.y2) - py, 0, py - math.max(b.y1, b.y2))
    return math.max(dx, dy) <= CFG.EDGE_REACH
end

-- ---- the beat chore ----
local function chore(player, ctx)
    if not CFG.ENABLED then return false end
    local how = nil
    if ctx.inBase then how = "base"
    elseif ctx.justLeft then how = "edge"
    else return false end
    if how == "edge" then
        ctx.consumeLeave()          -- one catch-up per departure
        if not nearBase(player) then return false end
    end
    local mags, rounds = restock(player, how)
    if how ~= "base" or not CFG.TOPOFF or type(EmpireQoL_TopOffMags) ~= "function" then return false end
    -- fill the mags with the vanilla load actions: right after a restock, else now and then
    local beat = ctx.beat
    if (mags + rounds) == 0 and (beat - state.lastTopOff) < CFG.TOPOFF_EVERY then return false end
    state.lastTopOff = beat
    local queued = 0
    pcall(function() queued = EmpireQoL_TopOffMags(player, { quiet = true }) or 0 end)
    return queued > 0               -- timed actions queued: that is the heavy work of this beat
end
EmpireAutoRestock.run = chore

-- ---- VEHICLE: boarding inside the base (one-shot event, instant moves only) ----
local function isLocal(player)
    local ok = false
    pcall(function() ok = (player == getSpecificPlayer(0)) or (player:isLocalPlayer() == true) end)
    return ok
end
local function onEnterVehicle(player)
    if not CFG.ENABLED or not isLocal(player) then return end
    local on = true
    pcall(function() on = AC.state.on ~= false and not AC.state.off.restock end)
    if not on then return end
    local inBase = false
    pcall(function() inBase = EmpireBases.activeBase(player) ~= nil end)
    if not inBase then return end
    pcall(restock, player, "vehicle")
end
Events.OnEnterVehicle.Add(onEnterVehicle)

if AC and AC.register then
    AC.register("restock", 70, chore, { enabled = function() return CFG.ENABLED end })
end

print("[EmpireQoL] PreTripRestock loaded: gun restock " .. (CFG.ENABLED and "on" or "off")
    .. " (spare mags + rounds from base storage), trip kit " .. (CFG.KIT_ENABLED and "on" or "off") .. ".")
