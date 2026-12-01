-- Empire QoL - Crew ammo from boxes (30 Nov 2026): the crew use the ammo the way King stores it, in boxes and cartons.
-- King: "are you sure right now survivors crew auto get ammo? make sure they recognize ammo boxes beacuse we organize it
--        all into carton and boxes instead of loose rounds... and let them open if needed..."
--
-- WHAT NPC CREW DID (3.14.93.1, read in its source):
--   * A crew member's ammo is counters on her brain. NPC Crew's SyncAmmo (client/BanditsNPCInteract.lua ~4507) opens a box or
--     carton in HER bag into those counters, but only the nine vanilla boxes in BanditsNPC.AMMO_BOXES / AMMO_CARTONS
--     (shared/BanditsNPC.lua ~5939). Guns of Marz boxes (MarzGuns.*_Box, SWMG.* rounds) were never counted: a box handed
--     over stayed a box and she still fought with an empty gun.
--   * Her own Auto-refill (H.PlanRestock, shared/BanditsNPCHaul.lua ~7499) only fetches LOOSE rounds or loaded magazines
--     from the crates. A base that keeps its ammo boxed has nothing she can see, so she never restocked.
-- WHAT THIS FILE DOES:
--   1. REGISTER: every Guns of Marz box (round + count from Guns of Marz's own OpenBox recipes) and carton (12 boxes, the
--      same number NPC Crew assumes) whose items exist in this game goes into NPC Crew's two tables. The tables are
--      filled in place, never replaced: Interact keeps them as file locals. From then on SyncAmmo opens them, a Give of a
--      box counts as rounds, the "Take weapon" refund packs rounds back into Guns of Marz boxes, and the server's
--      owed-items check (AmmoPackOf) knows them. Crates of 4 cartons are not added (NPC Crew has no third level).
--   2. TOP-UP: every 10 in-game minutes, each of your crew who carries a gun, stands in the crew base area and is low
--      (under half of her Keep row for that round, or under TARGET rounds) gets ammo from base storage through NPC
--      Crew's own V > Give hand-over: loose rounds first, then whole boxes (as few as cover the shortfall), and when
--      there are only cartons, one carton is opened in its crate into 12 boxes first (King: "let them open if needed").
--      Only crates (4 cartons, what the Pack ammo button makes, 1 Dec): one crate opens into 4 cartons, one of them into 12 boxes.
--      One SyncAmmo after, as NPC Crew's Give button does, opens the boxes into her counters.
--      Within 40 tiles of the Empire base counts as at base (EmpireBases.nearBase, the same reach as building). An EMPTY
--      gun is re-armed even mid-fight (King, 30 Nov: "she didnt shoot with zombie close ebacuse no ammo"); with some
--      rounds left she waits until 30 s after the fight. Skipped: melee-only crew, a hand-over in flight, an old body,
--      crew farther out, multiplayer. Once she is topped up (or the base has none of her round) she is not looked at for COOLDOWN_MS.
--
-- DESIGN (references, internal only): RimWorld's pawns re-arming from a stockpile and State of Decay 2's auto resupply at
--   the base locker: no button, the crew just stay stocked while at home. Same hand-over as our "Arm the crew" (54).
-- PERFORMANCE: EveryTenMinutes (about 25 s of real time). Per tick it walks the loaded crew (a few bodies) and reads
--   counters; the base index (EmpireBaseCache, already built) is only read for someone who is short.
-- UNVERIFIED in game: SyncAmmo opening a Guns of Marz box (same code path as vanilla boxes, new table rows);
--   AddItem of 12 boxes into a crate in SP; the boxes' item ids resolving through FindItem at OnGameStart.

EmpireCrewAmmo = EmpireCrewAmmo or {}

local CFG = {
    ON          = true,
    TARGET      = 60,       -- rounds per gun when she has no Keep row for that round
    LOW         = 0.5,      -- top up when she has less than this share of the target
    MAX_BOXES   = 6,        -- boxes per top-up
    COOLDOWN_MS = 300000,   -- 5 real minutes before the same crew member is looked at again
    QUIET_MS    = 30000,    -- no top-up within 30 s of a fight (NPC Crew's RESTOCK_QUIET_MS)
}
EmpireCrewAmmo.cfg = CFG
local LOG = "[EmpireQoL] Crew ammo: "

local GOM_BOXES = {   -- box = { round, rounds per box }  (Guns of Marz recipes/ammunition.txt OpenBoxOf50/25/20/10Bullets)
    ["MarzGuns.12Gauge_Box_Buckshot"] = { "SWMG.12Gauge_Shell_Buckshot", 25 },
    ["MarzGuns.12Gauge_Box_Slug"] = { "SWMG.12Gauge_Shell_Slug", 25 },
    ["MarzGuns.223_Box"] = { "SWMG.223_Bullet", 20 },
    ["MarzGuns.3006_Box"] = { "SWMG.3006_Bullet", 20 },
    ["MarzGuns.3030_Box"] = { "SWMG.3030_Bullet", 20 },
    ["MarzGuns.308_Box"] = { "SWMG.308_Bullet", 20 },
    ["MarzGuns.357_Box"] = { "SWMG.357_Bullet", 50 },
    ["MarzGuns.38_Box"] = { "SWMG.38_Bullet", 50 },
    ["MarzGuns.40mm_Box_Buckshot"] = { "SWMG.40mm_Round_Buckshot", 10 },
    ["MarzGuns.40mm_Box_HE"] = { "SWMG.40mm_Round_HE", 10 },
    ["MarzGuns.40mm_Box_Incendiary"] = { "SWMG.40mm_Round_Incendiary", 10 },
    ["MarzGuns.44_Box"] = { "SWMG.44_Bullet", 25 },
    ["MarzGuns.4570_Box"] = { "SWMG.4570_Bullet", 20 },
    ["MarzGuns.45_Box"] = { "SWMG.45_Bullet", 50 },
    ["MarzGuns.50_Box"] = { "SWMG.50_Bullet", 25 },
    ["MarzGuns.545x39_Box"] = { "SWMG.545x39_Bullet", 20 },
    ["MarzGuns.556x45_Box"] = { "SWMG.556x45_Bullet", 20 },
    ["MarzGuns.556x45_Box_ArmorPiercing"] = { "SWMG.556x45_Bullet_ArmorPiercing", 20 },
    ["MarzGuns.556x45_Box_HollowPoint"] = { "SWMG.556x45_Bullet_HollowPoint", 20 },
    ["MarzGuns.556x45_Box_Overpressured"] = { "SWMG.556x45_Bullet_Overpressured", 20 },
    ["MarzGuns.556x45_Box_Subsonic"] = { "SWMG.556x45_Bullet_Subsonic", 20 },
    ["MarzGuns.762x39_Box"] = { "SWMG.762x39_Bullet", 20 },
    ["MarzGuns.762x51_Box"] = { "SWMG.762x51_Bullet", 20 },
    ["MarzGuns.762x54_Box"] = { "SWMG.762x54_Bullet", 20 },
    ["MarzGuns.9x19_Box"] = { "SWMG.9x19_Bullet", 50 },
    ["MarzGuns.9x39_Box"] = { "SWMG.9x39_Bullet", 20 },
}
local GOM_CARTONS = {   -- carton = box  (OpenCartonOfBoxesOfAmmo: 12 boxes, the same 12 NPC Crew assumes)
    ["MarzGuns.12Gauge_Carton_Buckshot"] = "MarzGuns.12Gauge_Box_Buckshot",
    ["MarzGuns.12Gauge_Carton_Slug"] = "MarzGuns.12Gauge_Box_Slug",
    ["MarzGuns.223_Carton"] = "MarzGuns.223_Box",
    ["MarzGuns.3006_Carton"] = "MarzGuns.3006_Box",
    ["MarzGuns.3030_Carton"] = "MarzGuns.3030_Box",
    ["MarzGuns.308_Carton"] = "MarzGuns.308_Box",
    ["MarzGuns.357_Carton"] = "MarzGuns.357_Box",
    ["MarzGuns.38_Carton"] = "MarzGuns.38_Box",
    ["MarzGuns.44_Carton"] = "MarzGuns.44_Box",
    ["MarzGuns.4570_Carton"] = "MarzGuns.4570_Box",
    ["MarzGuns.45_Carton"] = "MarzGuns.45_Box",
    ["MarzGuns.50_Carton"] = "MarzGuns.50_Box",
    ["MarzGuns.545x39_Carton"] = "MarzGuns.545x39_Box",
    ["MarzGuns.556x45_Carton"] = "MarzGuns.556x45_Box",
    ["MarzGuns.556x45_Carton_ArmorPiercing"] = "MarzGuns.556x45_Box_ArmorPiercing",
    ["MarzGuns.556x45_Carton_HollowPoint"] = "MarzGuns.556x45_Box_HollowPoint",
    ["MarzGuns.556x45_Carton_Overpressured"] = "MarzGuns.556x45_Box_Overpressured",
    ["MarzGuns.556x45_Carton_Subsonic"] = "MarzGuns.556x45_Box_Subsonic",
    ["MarzGuns.762x39_Carton"] = "MarzGuns.762x39_Box",
    ["MarzGuns.762x51_Carton"] = "MarzGuns.762x51_Box",
    ["MarzGuns.762x54_Carton"] = "MarzGuns.762x54_Box",
    ["MarzGuns.9x19_Carton"] = "MarzGuns.9x19_Box",
    ["MarzGuns.9x39_Carton"] = "MarzGuns.9x39_Box",
}
EmpireCrewAmmo.GOM_BOXES, EmpireCrewAmmo.GOM_CARTONS = GOM_BOXES, GOM_CARTONS

local function isFn(t, k) return type(t) == "table" and type(t[k]) == "function" end
local function isMP() return type(isClient) == "function" and isClient() == true end
local function now() return (getTimestampMs and getTimestampMs()) or 0 end

local function itemExists(ft)
    local ok, r = pcall(function()
        local sm = (getScriptManager and getScriptManager()) or (ScriptManager and ScriptManager.instance)
        return sm and sm:FindItem(ft)
    end)
    return ok and r ~= nil
end

-- 1. REGISTER ---------------------------------------------------------------------------------------------------------
function EmpireCrewAmmo.register()
    local B = BanditsNPC
    if type(B) ~= "table" or type(B.AMMO_BOXES) ~= "table" or type(B.AMMO_CARTONS) ~= "table" then return 0 end
    local boxes, cartons = 0, 0
    for box, b in pairs(GOM_BOXES) do
        if B.AMMO_BOXES[box] == nil and itemExists(box) and itemExists(b[1]) then
            B.AMMO_BOXES[box] = { round = b[1], count = b[2] }
            boxes = boxes + 1
        end
    end
    for carton, box in pairs(GOM_CARTONS) do
        if B.AMMO_CARTONS[carton] == nil and B.AMMO_BOXES[box] ~= nil and itemExists(carton) then
            B.AMMO_CARTONS[carton] = box
            cartons = cartons + 1
        end
    end
    if boxes + cartons > 0 then
        print(LOG .. "NPC Crew now opens " .. boxes .. " Guns of Marz box types and " .. cartons .. " carton types")
    end
    return boxes + cartons
end

-- 2. TOP-UP -----------------------------------------------------------------------------------------------------------
local function api()
    local B = BanditsNPC
    if type(B) ~= "table" then return nil end
    local I = B.Interact
    if not (isFn(I, "SyncAmmo") and isFn(I, "RoundNameFor") and isFn(B, "IsMine") and isFn(B, "AtBase")
            and isFn(BanditsNPCDialogWindow, "giveToCompanion") and type(B.AMMO_BOXES) == "table"
            and type(BanditZombie) == "table" and type(BanditZombie.CacheLightB) == "table"
            and type(BanditZombie.Cache) == "table") then
        return nil
    end
    return { B = B, I = I, St = B.Storage, Pm = B.Persistence, K = B.Keep }
end

local function baseIndex()
    if type(EmpireBaseCache) ~= "table" then return nil end
    local idx = nil
    pcall(function()
        if isFn(EmpireBaseCache, "getNear") then idx = EmpireBaseCache.getNear() else idx = EmpireBaseCache.get() end
    end)
    if type(idx) == "table" and type(idx.byType) == "table" then return idx end
    return nil
end

local function held(it)
    return EmpireAutoChores ~= nil and isFn(EmpireAutoChores, "isHeld") and EmpireAutoChores.isHeld(it) == true
end

-- free items of one type in the base: { {it=, c=} ... } (live boxes only when you stand outside the base)
local function itemsOf(idx, ft, used, max)
    local out = {}
    local rec = idx.byType[ft]
    if not rec or type(rec.containers) ~= "table" then return out end
    for _, c in ipairs(rec.containers) do
        local live = true
        if idx.outside and isFn(EmpireBaseCache, "live") then live = EmpireBaseCache.live(c) end
        if live then
            local items = c:getItems()
            for i = 0, items:size() - 1 do
                local it = items:get(i)
                if it:getFullType() == ft and not used[it] and not it:isFavorite() and not held(it) then
                    out[#out + 1] = { it = it, c = c }
                    if max and #out >= max then return out end
                end
            end
        end
    end
    return out
end

local function boxesOf(B, round)
    local out = {}
    for ft, b in pairs(B.AMMO_BOXES) do
        if type(b) == "table" and b.round == round then out[#out + 1] = { ft = ft, n = tonumber(b.count) or 0 } end
    end
    return out
end

local function keepTarget(brain, round)
    if type(brain.keepList) == "table" then
        for _, e in pairs(brain.keepList) do
            if type(e) == "table" and e.t == round and tonumber(e.q) and tonumber(e.q) > 0 then return tonumber(e.q) end
        end
    end
    return CFG.TARGET
end

local function have(a, brain, round)
    local n = 0
    if a.K and isFn(a.K, "Virtual") then pcall(function() n = a.K.Virtual(brain, round) or 0 end) end
    return n
end

-- the rounds her guns fire: { round ... } (one entry per distinct round)
local function roundsOf(a, brain)
    local out, seen = {}, {}
    local w = brain.weapons
    if type(w) ~= "table" then return out end
    for _, slot in ipairs({ "primary", "secondary" }) do
        local g = w[slot]
        if type(g) == "table" and g.name then
            local r = nil
            pcall(function() r = a.I.RoundNameFor(g) end)
            if type(r) == "string" and r ~= "" and not seen[r] then seen[r] = true; out[#out + 1] = r end
        end
    end
    return out
end

-- take one packed item out of its box and put n of what it holds in the same box; returns the new items as {it=, c=}
local function unpack(a, e, into, n)
    local made = {}
    local ok = pcall(function()
        e.c:Remove(e.it)
        if isFn(a.St, "TellServerRemoved") then a.St.TellServerRemoved(e.c, e.it) end
        for _ = 1, n do
            local nb = e.c:AddItem(into)
            if nb then made[#made + 1] = { it = nb, c = e.c } end
        end
    end)
    if not ok then return {} end
    -- 1 Dec 2026: the base index does not see a box opened this way (the rest of the opened boxes stay in this crate);
    -- mark it stale so the next restock finds them instead of opening another carton
    if #made > 0 and isFn(EmpireBaseCache, "invalidate") then pcall(EmpireBaseCache.invalidate) end
    return made
end

-- open one carton of this round in its crate into 12 boxes; returns the new boxes as {it=, c=} rows. With no carton, a
-- Guns of Marz crate (4 cartons, what the "Pack ammo" button makes, 1 Dec 2026) is opened into 4 cartons first, and one
-- of those into 12 boxes, so ammo packed all the way up still reaches the crew.
local function openCarton(a, idx, round, used)
    local kinds = {}
    for carton, box in pairs(a.B.AMMO_CARTONS) do
        local b = a.B.AMMO_BOXES[box]
        if type(b) == "table" and b.round == round then
            kinds[#kinds + 1] = { carton = carton, box = box }
            local e = itemsOf(idx, carton, used, 1)[1]
            if e then
                local made = unpack(a, e, box, 12)
                if #made > 0 then
                    print(LOG .. "opened a " .. carton .. " into " .. #made .. " boxes in its crate")
                    return made
                end
            end
        end
    end
    for _, k in ipairs(kinds) do
        local crate = (k.carton:gsub("_Carton", "_Crate"))
        if crate ~= k.carton then
            local e = itemsOf(idx, crate, used, 1)[1]
            if e then
                local cartons = unpack(a, e, k.carton, 4)
                if #cartons > 0 then
                    local made = unpack(a, cartons[1], k.box, 12)
                    print(LOG .. "opened a " .. crate .. " into " .. #cartons .. " cartons and one of them into "
                        .. #made .. " boxes")
                    if #made > 0 then return made end
                end
            end
        end
    end
    return {}
end

local function give(a, z, e, ctx)
    local got, why = BanditsNPCDialogWindow.giveToCompanion({ zombie = z }, e.it, ctx)
    if not got then return false, why or "full" end
    if isFn(a.St, "TellServerRemoved") then a.St.TellServerRemoved(e.c, e.it) end
    return true
end

local function name(ft)
    local n = ft
    pcall(function() local it = getScriptManager():FindItem(ft); if it then n = it:getDisplayName() end end)
    return n
end

-- top up one crew member for one round. Returns rounds given, a text for the halo, or 0 + why.
local function topUpRound(a, idx, z, brain, round, used, fighting)
    local want = keepTarget(brain, round)
    local got = have(a, brain, round)
    if got >= want * CFG.LOW then return 0, "has " .. got end
    if fighting and got > 0 then return 0, "fighting" end   -- an EMPTY gun is re-armed even mid-fight
    local short = want - got
    local ctx = { room = (a.Pm and isFn(a.Pm, "ManifestRoom")) and a.Pm.ManifestRoom(z) or nil }
    local given, boxesGiven, stop = 0, 0, nil
    for _, e in ipairs(itemsOf(idx, round, used, short)) do
        local ok, why = give(a, z, e, ctx)
        if not ok then stop = why; break end
        used[e.it] = true; given = given + 1
    end
    if given < short and not stop then
        local kinds = boxesOf(a.B, round)
        local rows = {}
        for _, k in ipairs(kinds) do
            for _, e in ipairs(itemsOf(idx, k.ft, used, CFG.MAX_BOXES)) do e.n = k.n; rows[#rows + 1] = e end
        end
        if #rows == 0 then
            for _, e in ipairs(openCarton(a, idx, round, used)) do
                local b = a.B.AMMO_BOXES[e.it:getFullType()]
                e.n = (type(b) == "table" and tonumber(b.count)) or 0
                rows[#rows + 1] = e
            end
        end
        for _, e in ipairs(rows) do
            if given >= short or boxesGiven >= CFG.MAX_BOXES then break end
            local ok, why = give(a, z, e, ctx)
            if not ok then stop = why; break end
            used[e.it] = true; given = given + e.n; boxesGiven = boxesGiven + 1
        end
    end
    if given == 0 then return 0, stop or "none in base" end
    local what = boxesGiven > 0 and (boxesGiven .. (boxesGiven == 1 and " box" or " boxes")) or (given .. " rounds")
    return given, what .. " of " .. name(round)
end

local lastLook = {}   -- crew key -> timestamp of the last top-up or empty look
EmpireCrewAmmo._lastLook = lastLook

local function keyOf(id, brain) return tostring(brain.id or brain.fullname or id) end

function EmpireCrewAmmo.tick()
    if not CFG.ON or isMP() then return 0 end
    local a = api()
    if not a then return 0 end
    local t, idx, done = now(), nil, 0
    local used = {}
    for id, e in pairs(BanditZombie.CacheLightB) do
        local brain = type(e) == "table" and e.brain or nil
        if type(brain) == "table" and a.B.IsMine(brain) and not brain.npcNoGuns then
            local k = keyOf(id, brain)
            local z = BanditZombie.Cache[id]
            if z and not z:isDead() and (t - (lastLook[k] or -CFG.COOLDOWN_MS)) >= CFG.COOLDOWN_MS
                    and not (isFn(a.I, "HandoverBusy") and a.I.HandoverBusy(z, brain))
                    and not (a.Pm and isFn(a.Pm, "OldGen") and a.Pm.OldGen(z, brain) == true) then
                local rounds = roundsOf(a, brain)
                local _, atBase = false, false
                if #rounds > 0 then
                    _, atBase = a.B.AtBase(z)
                    -- within EmpireBases.REACH (40 tiles) of the Empire base counts too, like building from base storage
                    if not atBase and EmpireBases and isFn(EmpireBases, "nearBase") then
                        pcall(function() atBase = EmpireBases.nearBase(z) ~= nil end)
                    end
                end
                local fighting = (t - (brain.npcFightMs or 0)) < CFG.QUIET_MS
                if atBase then
                    idx = idx or baseIndex()
                    if not idx then return done end   -- you are not near the base: nothing to hand out from
                    local gave, texts = 0, {}
                    for _, r in ipairs(rounds) do
                        local n, what = topUpRound(a, idx, z, brain, r, used, fighting)
                        if n > 0 then gave = gave + n; texts[#texts + 1] = what end
                    end
                    lastLook[k] = t
                    if gave > 0 then
                        pcall(function() a.I.SyncAmmo(z) end)
                        done = done + 1
                        local who = tostring(brain.fullname or "Crew member")
                        local line = who .. " took " .. table.concat(texts, ", ") .. " from base storage"
                        print(LOG .. line)
                        pcall(function()
                            local p = getSpecificPlayer(0)
                            if p then HaloTextHelper.addTextWithArrow(p, line, "[br/]", false, HaloTextHelper.getColorGreen()) end
                        end)
                    end
                end
            end
        end
    end
    return done
end

EmpireCrewAmmo.register()   -- items may not be resolvable yet at load; OnGameStart tries again
if Events then
    if Events.OnGameStart then Events.OnGameStart.Add(function() EmpireCrewAmmo.register() end) end
    if Events.EveryTenMinutes then Events.EveryTenMinutes.Add(function() pcall(EmpireCrewAmmo.tick) end) end
end
