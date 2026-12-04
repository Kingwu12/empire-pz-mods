-- Empire QoL - Crew sleep and beds: the crew go to bed at night, one crew member per sleeping side (1 Dec 2026)
-- King (1 Dec 2026): "also NPCs arent going to bed and sleeping at night... coudl we have each NPC literally claims a bed
--   and bed influences their happiness? so we need to build beds? and have rooms quaters?"
-- King (30 Nov 2026): "i dont want crew sleeping in my specific bed at night ... ill make some quaters type place"
-- WHY THEY STAYED UP: NPC Crew (Workshop 3800132623, v3.14.93) sends a crew member to bed at night only while they stay
--   or relax (shared/BanditsNPCRoutine.lua:239-249, Routine.SleepCheck: NPCStay / NPCRelax and fatigue 30+). Anyone on a
--   job (bench, fishing, fields, trees, water, animals, sorting) works on until fatigue 90 and drops where they stand.
-- WHAT IT DOES (hands off, nothing to click):
--   * NIGHT PLAN: from 22:00 every crew member on a job at a crew base (and anyone relaxing there) gets NPC Crew's own
--     shift plan: Morning and Evening = their job, Night = Sleep (Schedule.SetType / SetEnabled, Schedule.lua:184, 267).
--     NPC Crew then walks them to bed itself (its sleep block, Schedule.lua:1890-2010) and wakes them at 6:00. At 6:00
--     the plan is switched off again (Schedule.SetEnabled(false) restores the job they had, Schedule.lua:242-253) and a
--     bench worker on a standing order gets Auto back (Production.SetAuto, Production.lua:6718: the sleep block turned
--     it off, Schedule.lua:557). 63's hourly pass and the planner leave them alone at night (they are asleep).
--     Never touched: a shift plan you set up yourself, hand-posted guards, followers, anyone you told to stay, crew not yours to
--     command. Turn the plan off for someone in NPC Crew's Orders tab (or give them an order) and they are left as they
--     are for the rest of that night.
--   * A BED OF THEIR OWN: every crew member at a base takes a free sleeping side there as their own, set the way NPC Crew's
--     Orders tab sets one by hand (brain.spots.bed, Interact.lua:6178-6182). Beds in crew quarters first, then any free
--     crew bed in the base; never your beds (66_KingsBed), never two on one side, never a side you gave someone by hand.
--     A normal single bed has one side. A real 2x2 double bed has two parallel sides. Each side uses its own head tile and
--     Project Zomboid's SeatingManager facing, so two crew can share it without lying across the mattress.
--     Checked every hour, at game start, when the crew window opens and when quarters change: a bed picked up, moved or
--     taken by you is given up and another found (Interact.ClearSpot, Interact.lua:6859).
--   * CREW QUARTERS: drawn in the Crew economy window's Work areas tab ("Crew quarters", NPC Crew's own drag tool).
--   * BEDS LINE: with fewer beds than crew, the Hands off tab shows "Beds: 4 of 6 crew have a bed. Build or bring 2 more
--     beds." with a button that opens Crew quarters. Crew with no body loaded (out of range) are not counted.
--   * CARD LINE: the crew card says where they sleep ("Sleeps in: good bed, crew quarters").
-- BED QUALITY AND WELLBEING (what the code says, nothing made up):
--   * NPC Crew has no mood stat. Its needs have no effect inside NPC Crew (BanditsNPCRoutine.lua:258-270), and it never
--     reads a bed's quality for a crew member (BedType is read only for the player's own sleep, client/BanditsNPCSleep.lua
--     :264-267). In a bed fatigue falls 15 an hour, on the floor 10.5 (Programs.lua:5367, :5313); a night shift ends at
--     6:00 either way.
--   * Our own Crew economy (75_CrewWork) does use it: a bed of their own adds BED_BONUS 0.1 to wellbeing (75:110, 385-388,
--     417-418), and wellbeing counts fatigue at 0.3 (75:109), so a night in bed means more work points next day. A good
--     bed and a bad bed count the same: the card shows the quality, nothing reads it.
-- WRAPPED (installed at load and again at game start, never twice; anything else runs the original unchanged):
--   * Schedule.Apply: at 6:00, for our night plan only, switches the plan off instead of starting the day block.
--   * Zones.Set / Zones.KindName: the crew quarters kind only ("empire_quarters"), kept in our own ModData, not NPC Crew's.
-- UNVERIFIED IN THE GAME: that every job program asks Schedule.Apply often enough at night to start the sleep block (NPC
--   Crew's own programs call it, Programs.lua:1200-9170); that the morning switch-off is clean for every job; that a bed
--   set this way is used like one set in the Orders tab; that the events keep up while you sleep through the night.
--   A Base reserve guard created by 63 is temporary work, not King's permanent guard order: it gets a guard/guard/sleep
--   plan and a bed like every other worker. Hand-posted guards remain on watch all night unless King gives them a plan.

EmpireCrewSleep = EmpireCrewSleep or {}
local M = EmpireCrewSleep
local TAG = "[EmpireCrewSleep] "
local STORE = "EmpireCrewSleep"
local floor = math.floor

local CFG = {
    ON = true,
    NIGHT_FROM = 22,    -- NPC Crew's night block (Schedule.BlockForHour: 22:00-6:00)
    MORNING = 6,
    LAST_START = 5,     -- no night plan starts from this hour on: an hour's sleep is not worth the change
    NEEDS_MS = 15000,   -- the Beds line looks at the beds again at most this often (real time)
    SIDE_MS = 2000,     -- resolveBed's look for another crew member set on the same side, reused this long (real time)
}
M.CFG = CFG
M.QKIND = "empire_quarters"

-- the job they hold -> NPC Crew's block that does it (Schedule.lua:23-45). Not here: following, staying, guarding,
-- corpse runs and loot runs (never ours to plan)
local JOB_BLOCK = { NPCWork = "craft", NPCBoil = "craft", NPCHaul = "sort", NPCFarm = "fields", NPCLivestock = "animals",
    NPCFish = "fish", NPCForest = "forest", NPCWater = "water", NPCRelax = "relax" }
local BLOCK_WORD = { craft = "the bench", sort = "sorting", fields = "the fields", animals = "the animals",
    fish = "fishing", forest = "the trees", water = "water carrying", relax = "relaxing", guard = "base security" }
local DEFAULT_SIG = "follow|follow|follow"
local QUALITY = { goodBed = "good bed", goodBedPillow = "good bed", averageBed = "average bed",
    averageBedPillow = "average bed", badBed = "bad bed", badBedPillow = "bad bed" }

-- ---------- small helpers ----------
local function isFn(t, k) return type(t) == "table" and type(t[k]) == "function" end

local function mpClient()
    local mp = false
    pcall(function() mp = isClient() == true end)
    return mp
end

local function nowMs()
    local t = 0
    pcall(function() t = getTimestampMs() end)
    return tonumber(t) or 0
end

local function uidOf(b)
    local u = type(b) == "table" and (b.npcUid or b.id) or nil
    return u ~= nil and tostring(u) or nil
end

local function reserveGuard(b, prog)
    local J, uid = EmpireCrewJobs, uidOf(b)
    if not (prog == "NPCGuard" and uid and isFn(J, "isReserve")) then return false end
    local ok, yes = pcall(J.isReserve, uid, prog)
    return ok and yes == true
end

local function nameOf(b) return tostring(type(b) == "table" and (b.fullname or b.name) or "A crew member") end

local function store()
    local d = nil
    pcall(function() d = ModData.getOrCreate(STORE) end)
    if type(d) ~= "table" then return nil end
    if type(d.m) ~= "table" then d.m = {} end      -- night plans: [uid] = { sig, on, night, prog, auto, name, off }
    if type(d.b) ~= "table" then d.b = {} end      -- beds we gave: [uid] = "x,y,z"
    if type(d.q) ~= "table" then d.q = {} end      -- crew quarters: [base key] = { { id, parts, z, up } }
    return d
end

-- the hour, and the night it belongs to (the game day it began on)
local function clock()
    local h, w, t = nil, nil, nil
    pcall(function()
        local gt = getGameTime()
        h = gt:getHour(); w = gt:getWorldAgeHours(); t = gt:getTimeOfDay()
    end)
    local night = nil
    if type(w) == "number" and type(t) == "number" then
        night = floor((w - t) / 24 + 0.5) + 1
        if type(h) == "number" and h < 12 then night = night - 1 end
    end
    return h, night
end

local function isNight(h) return type(h) == "number" and (h >= CFG.NIGHT_FROM or h < CFG.MORNING) end
local function startHour(h) return type(h) == "number" and (h >= CFG.NIGHT_FROM or h < CFG.LAST_START) end

local function keyOf(x, y, z) return floor(x) .. "," .. floor(y) .. "," .. floor(tonumber(z) or 0) end

local function spotOk(s) return type(s) == "table" and tonumber(s.x) ~= nil and tonumber(s.y) ~= nil end

local function handBed(b)
    local s = type(b) == "table" and type(b.spots) == "table" and b.spots.bed or nil
    return spotOk(s) and s or nil
end

local function squareAt(x, y, z)
    local sq = nil
    pcall(function() sq = getCell():getGridSquare(floor(x), floor(y), floor(tonumber(z) or 0)) end)
    return sq
end

-- the bed on a square (66's bed test, the same as NPC Crew's own), or nil
local function bedObject(sq)
    local K, found = EmpireKingsBed, nil
    pcall(function()
        local objs = sq:getObjects()
        for i = 0, objs:size() - 1 do
            local o = objs:get(i)
            local yes = false
            if isFn(K, "isBed") then yes = K.isBed(o)
            else yes = o:getSprite() ~= nil and o:getProperties():has(IsoFlagType.bed) end
            if yes then found = o; return end
        end
    end)
    return found
end

-- ---------- physical bed -> sleeping sides ----------
-- NPC Crew deliberately files one origin for every furniture group. That is right for a single bed, but it also collapses a
-- 2x2 double bed to one place. Project Zomboid itself exposes every sprite-grid object and the furniture facing; use those
-- once in the hourly bed pass to turn a double into two parallel head-tile slots. No tick scan is added.
local function objectXYZ(o)
    local x, y, z = nil, nil, nil
    pcall(function() x, y, z = o:getX(), o:getY(), o:getZ() end)
    if not (tonumber(x) and tonumber(y)) then
        pcall(function()
            local sq = o:getSquare()
            if sq then x, y, z = sq:getX(), sq:getY(), sq:getZ() end
        end)
    end
    if not (tonumber(x) and tonumber(y)) then return nil end
    return floor(x), floor(y), floor(tonumber(z) or 0)
end

local function bedTiles(o)
    local out, seen = {}, {}
    local function add(v)
        local x, y, z = objectXYZ(v)
        if not x then return end
        local k = keyOf(x, y, z)
        if not seen[k] then seen[k] = true; out[#out + 1] = { o = v, x = x, y = y, z = z, key = k } end
    end
    pcall(function()
        local a = ArrayList.new()
        local got = o:getSpriteGridObjectsIncludingSelf(a) or a
        for i = 0, got:size() - 1 do add(got:get(i)) end
    end)
    if #out == 0 then add(o) end
    return out
end

local function propOf(o, key)
    local v = nil
    pcall(function()
        local p = o:getProperties()
        if p and p.get then v = p:get(key) end
    end)
    return v
end

local function bedFacing(o, minX, minY, maxX, maxY)
    local dir = nil
    pcall(function()
        local sm = SeatingManager.getInstance()
        dir = sm and sm:getFacingDirection(o) or nil
    end)
    if dir ~= "N" and dir ~= "S" and dir ~= "E" and dir ~= "W" then dir = tostring(propOf(o, "Facing") or "") end
    if dir ~= "N" and dir ~= "S" and dir ~= "E" and dir ~= "W" then
        -- A linear bed's long axis is unambiguous. A 2x2 mod bed without Facing safely defaults to S.
        dir = ((maxX - minX) > (maxY - minY)) and "E" or "S"
    end
    return dir
end

local function bedLayout(s)
    if not spotOk(s) then return nil end
    local sk = keyOf(s.x, s.y, s.z)
    if type(M._layoutByTile) == "table" and M._layoutByTile[sk] then return M._layoutByTile[sk] end
    local sq = squareAt(s.x, s.y, s.z)
    local o = sq and bedObject(sq) or nil
    if not o then return nil end
    local tiles = bedTiles(o)
    if #tiles == 0 then return nil end
    local minX, minY, maxX, maxY = tiles[1].x, tiles[1].y, tiles[1].x, tiles[1].y
    for i = 2, #tiles do
        local t = tiles[i]
        minX, minY, maxX, maxY = math.min(minX, t.x), math.min(minY, t.y), math.max(maxX, t.x), math.max(maxY, t.y)
    end
    local dir = bedFacing(o, minX, minY, maxX, maxY)
    local custom = string.lower(tostring(propOf(o, "CustomName") or ""))
    local double = #tiles == 4 and maxX - minX == 1 and maxY - minY == 1
        and custom ~= "tent" and custom ~= "shelter"
    local head = (dir == "N" and maxY) or (dir == "S" and minY) or (dir == "W" and maxX) or minX
    local candidates = {}
    for _, t in ipairs(tiles) do
        if ((dir == "N" or dir == "S") and t.y == head) or ((dir == "E" or dir == "W") and t.x == head) then
            candidates[#candidates + 1] = t
        end
    end
    table.sort(candidates, function(a, b) return (a.x == b.x) and a.y < b.y or a.x < b.x end)
    if #candidates == 0 then candidates[1] = tiles[1] end
    local slots, limit = {}, double and 2 or 1
    for i = 1, math.min(limit, #candidates) do
        local t = candidates[i]
        slots[#slots + 1] = { x = t.x, y = t.y, z = t.z, key = t.key, dir = dir }
    end
    local root = keyOf(minX, minY, tiles[1].z)
    local layout = { root = root, dir = dir, shared = #slots == 2, slots = slots, tiles = tiles }
    for _, sl in ipairs(slots) do sl.root, sl.shared = root, layout.shared end
    M._layoutByTile = M._layoutByTile or {}
    for _, t in ipairs(tiles) do
        M._layoutByTile[t.key] = layout
        -- A foot tile maps to the parallel side with the same width coordinate.
        local lane = slots[1]
        for _, sl in ipairs(slots) do
            if ((dir == "N" or dir == "S") and sl.x == t.x) or ((dir == "E" or dir == "W") and sl.y == t.y) then
                lane = sl; break
            end
        end
        t.slot = lane
    end
    return layout
end

local function slotKey(s)
    local layout = bedLayout(s)
    if layout then
        local k = keyOf(s.x, s.y, s.z)
        for _, t in ipairs(layout.tiles) do if t.key == k and t.slot then return t.slot.key end end
    end
    return keyOf(s.x, s.y, s.z)
end

local function slotFree(s, bandit)
    local sq = squareAt(s.x, s.y, s.z)
    if not sq then return true end   -- unloaded is not evidence that the saved side is occupied
    local free = true
    pcall(function()
        local movers = sq:getMovingObjects()
        if not movers then return end
        for i = 0, movers:size() - 1 do
            local o = movers:get(i)
            if o and o ~= bandit and instanceof(o, "IsoGameCharacter") and not instanceof(o, "IsoAnimal") then
                local dead = false
                pcall(function() dead = o:isDead() end)
                if not dead then free = false; return end
            end
        end
    end)
    return free
end

-- ---------- NPC Crew ----------
local function api()
    local B = BanditsNPC
    if type(B) ~= "table" or not isFn(BanditBrain, "Get") then return nil end
    local S, Q, R = B.Schedule, B.Squad, B.BeaconRegistry
    if not (isFn(S, "SetEnabled") and isFn(S, "SetType") and isFn(S, "IsOn") and isFn(Q, "Collect") and isFn(B, "MayCommand")
            and isFn(B, "AtBase") and isFn(R, "KeyFor")) then
        return nil
    end
    return { B = B, S = S, Q = Q, R = R, Base = B.Base, I = B.Interact, P = B.Production, Z = B.Zones }
end

local function liveBrain(e)
    local b = nil
    if e.zombie then pcall(function() b = BanditBrain.Get(e.zombie) end) end
    if type(b) ~= "table" then b = e.brain end
    return type(b) == "table" and b or nil
end

local function collect(a)
    local list = {}
    pcall(function() list = a.Q.Collect(nil) or {} end)   -- Squad.Collect, Squad.lua:56: loaded and away
    return list
end

-- the program they really hold (NPC Crew's HoldsPost / ResolvedProgram, BanditsNPC.lua:6320 / 6309)
local function progOf(a, b)
    local name = nil
    if isFn(a.B, "HoldsPost") then
        local ok, _, n = pcall(a.B.HoldsPost, b)
        if ok and type(n) == "string" then name = n end
    end
    if not name and isFn(a.B, "ResolvedProgram") then
        local ok, n = pcall(a.B.ResolvedProgram, b)
        if ok and type(n) == "string" then name = n end
    end
    if not name and type(b.program) == "table" then name = b.program.name end
    return name
end

local function mayCommand(a, z)
    local ok = false
    pcall(function() ok = a.B.MayCommand(z) == true end)
    return ok
end

-- the crew base they stand in (AtBase, BanditsNPC.lua:3673), else the one their job is tied to: site, key
local function siteOfKey(a, sk)
    local found = nil
    pcall(function()
        for _, s in pairs(a.R.Sites() or {}) do
            if type(s) == "table" and s.x and a.R.KeyFor(s.x, s.y, s.z or 0) == sk then found = s; return end
        end
    end)
    return found
end

local function homeOf(a, z, b)
    local site, at = nil, false
    pcall(function() site, at = a.B.AtBase(z) end)
    if at and type(site) == "table" and site.x and site.y then
        local sk = nil
        pcall(function() sk = a.R.KeyFor(site.x, site.y, site.z or 0) end)
        if type(sk) == "string" then return site, sk end
    end
    for _, t in ipairs({ b.forester, b.farm, b.livestock, b.wcarrier }) do
        if type(t) == "table" and type(t.s) == "string" then
            local s2 = siteOfKey(a, t.s)
            if s2 then return s2, t.s end
        end
    end
    if type(b.fishSite) == "string" then
        local s3 = siteOfKey(a, b.fishSite)
        if s3 then return s3, b.fishSite end
    end
    return nil
end

-- ---------- the night plan ----------
local function sigOf(b)
    local sch = type(b.schedule) == "table" and b.schedule or nil
    local bl = sch and type(sch.blocks) == "table" and sch.blocks or {}
    local t = {}
    for i = 1, 3 do t[i] = (type(bl[i]) == "table" and type(bl[i].type) == "string") and bl[i].type or "follow" end
    return table.concat(t, "|")
end

local function recOf(b)
    local d, uid = store(), uidOf(b)
    local r = d and uid and d.m[uid] or nil
    return type(r) == "table" and r or nil, d, uid
end

-- our night plan is on for them right now (and still the one we set)
local function ours(b, rec)
    if not (rec and rec.on) then return false end
    local sch = type(b.schedule) == "table" and b.schedule or nil
    return sch ~= nil and sch.enabled == true and sigOf(b) == rec.sig
end

-- a shift plan you made: on and not ours, or blocks set up that are not the ones we set
local function kingsPlan(b, rec)
    local sch = type(b.schedule) == "table" and b.schedule or nil
    if not sch then return false end
    if sch.enabled == true and not (rec and rec.on) then return true end
    local s = sigOf(b)
    if s == DEFAULT_SIG then return false end
    return not (rec and rec.sig == s)
end

-- may they get the night plan? the block of their job, or nil
local function eligible(a, z, b, rec)
    if b.downed or b.schedOffProg or not b.master then return nil end
    if not mayCommand(a, z) then return nil end
    local veh = false
    pcall(function() veh = z:getVehicle() ~= nil end)
    if veh then return nil end
    if kingsPlan(b, rec) then return nil end
    local prog = progOf(a, b)
    local J = prog and JOB_BLOCK[prog] or nil
    if not J and reserveGuard(b, prog) then J = "guard" end
    if not J then return nil end
    if not homeOf(a, z, b) then return nil end
    return J, prog
end

local function startPlan(a, d, z, b, uid, J, prog, night)
    local auto = b.prodAuto == true
    local want = { J, J, "sleep" }
    local bl = type(b.schedule) == "table" and type(b.schedule.blocks) == "table" and b.schedule.blocks or {}
    for i = 1, 3 do
        local cur = (type(bl[i]) == "table" and bl[i].type) or "follow"
        if cur ~= want[i] then a.S.SetType(z, i, want[i]) end
    end
    a.S.SetEnabled(z, true)
    local b2 = b
    if z then pcall(function() b2 = BanditBrain.Get(z) or b end) end
    local sig = table.concat(want, "|")
    if not (a.S.IsOn(z) and sigOf(b2) == sig) then
        print(TAG .. nameOf(b) .. ": NPC Crew didn't take the night plan, so they stay as they are tonight")
        d.m[uid] = { sig = sig, on = false, off = night, prog = prog, name = nameOf(b) }
        return false
    end
    d.m[uid] = { sig = sig, on = true, night = night, prog = prog, auto = auto, name = nameOf(b) }
    print(TAG .. nameOf(b) .. ": night plan on, sleeps until 6:00 and goes back to " .. (BLOCK_WORD[J] or J)
        .. " (NPC Crew shift plan: " .. J .. ", " .. J .. ", sleep)")
    return true
end

-- the morning: the plan off (their job comes back), Auto back on for a standing order. True when it is off.
local function release(a, z, b, rec)
    a.S.SetEnabled(z, false)
    if a.S.IsOn(z) then return false end
    local word = BLOCK_WORD[JOB_BLOCK[rec.prog or ""] or ""] or "their job"
    local tail = ""
    if rec.auto and isFn(a.P, "SetAuto") then
        local ok, on, msg = pcall(a.P.SetAuto, z, true)
        if not (ok and on == true) then
            tail = " (the bench's Auto didn't come back on: " .. tostring((ok and msg) or on or "no reason given") .. ")"
        end
    end
    rec.on = false
    print(TAG .. nameOf(b) .. ": up for the day, back to " .. word .. tail .. " (night plan off until 22:00)")
    return true
end

local function step(a, d, z, b, uid, h, night)
    local rec = type(d.m[uid]) == "table" and d.m[uid] or nil
    if rec and rec.on then
        local sch = type(b.schedule) == "table" and b.schedule or nil
        if not (sch and sch.enabled == true) then
            rec.on, rec.off = false, night
            print(TAG .. nameOf(b) .. ": the night plan was switched off by hand, so they are left as they are tonight")
        elseif sigOf(b) ~= rec.sig then
            d.m[uid] = nil
            print(TAG .. nameOf(b) .. ": their shift plan was changed by hand, so it is yours now and left as it is")
        elseif not isNight(h) then
            local raw = type(b.program) == "table" and b.program.name or nil
            local T = a.B.TRANSIENT_PROGRAMS
            if not (raw and type(T) == "table" and T[raw]) then release(a, z, b, rec) end
        end
        return
    end
    if not startHour(h) then return end
    if rec and rec.off == night then return end
    local J, prog = eligible(a, z, b, rec)
    if J then startPlan(a, d, z, b, uid, J, prog, night) end
end

-- every ten game minutes: the night plan on for whoever is due, and off for whoever the morning missed
function M.tick()
    if not CFG.ON or mpClient() then return end
    local a = api()
    if not a then return end
    local d = store()
    if not d then return end
    local h, night = clock()
    if type(h) ~= "number" then return end
    local entries = collect(a)
    local alive = {}
    for i = 1, #entries do
        local e = entries[i]
        local b = liveBrain(e)
        local uid = b and uidOf(b) or nil
        if uid then
            alive[uid] = true
            if e.zombie and not e.away then
                local ok, err = pcall(step, a, d, e.zombie, b, uid, h, night)
                if not ok then print(TAG .. nameOf(b) .. ": night plan error: " .. tostring(err)) end
            end
        end
    end
    if #entries > 0 then
        local gone = {}
        for uid in pairs(d.m) do if not alive[uid] then gone[#gone + 1] = uid end end
        for i = 1, #gone do d.m[gone[i]] = nil end
    end
end

-- Schedule.Apply (Schedule.lua:2243): in the morning our plan is switched off instead of starting the day block.
-- True = done here (the program changed, as Apply's own block change does).
local function morning(bandit)
    local b = BanditBrain.Get(bandit)
    if type(b) ~= "table" or b.schedOffProg then return false end
    if type(b.program) == "table" and b.program.name == "NPCRoutine" then return false end
    local rec = recOf(b)
    if not ours(b, rec) then return false end
    local h = clock()
    if type(h) ~= "number" or isNight(h) then return false end
    local a = api()
    if not a then return false end
    local Rt = a.B.Routine
    if isFn(Rt, "MidJob") and Rt.MidJob(b) then return false end
    return release(a, bandit, b, rec)
end

local function wrapApply(orig)
    return function(bandit, ...)
        local ok, done = pcall(morning, bandit)
        if not ok then print(TAG .. "morning switch-off failed: " .. tostring(done)) end
        if ok and done then return true end
        return orig(bandit, ...)
    end
end

-- the job they have by day while our night plan is on, else nil (63 and the planner read this at night, so a sleeper
-- still counts as the fisher, not as someone standing around)
function M.dayProg(b)
    local rec = recOf(b)
    if rec and type(rec.prog) == "string" and ours(b, rec) then return rec.prog end
    return nil
end

function M.onPlan(b) return M.dayProg(b) ~= nil end

-- why 63 leaves them alone now: asleep on our plan, or due for it (from 22:00, before the ten-minute look); nil otherwise
function M.bedtime(z, b)
    if type(b) ~= "table" then return nil end
    local rec = recOf(b)
    if ours(b, rec) then return "asleep for the night (up at 6:00)" end
    if not CFG.ON or mpClient() or not z then return nil end
    local h, night = clock()
    if not startHour(h) then return nil end
    if rec and rec.off == night then return nil end
    local a = api()
    if not a then return nil end
    local ok, J = pcall(eligible, a, z, b, rec)
    if ok and J then return "going to bed (up at 6:00)" end
    return nil
end

-- ---------- crew quarters ----------
local function inQuarters(q, x, y, z)
    if type(q) ~= "table" or type(q.parts) ~= "table" then return false end
    local qz = tonumber(q.z) or 0
    if z < qz or z > qz + (tonumber(q.up) or 0) then return false end
    for _, p in ipairs(q.parts) do
        if x >= p.x1 and x <= p.x2 and y >= p.y1 and y <= p.y2 then return true end
    end
    return false
end

-- the quarters holding this tile (in one base, or in any when sk is nil)
local function quartersAt(d, sk, x, y, z)
    if not d then return nil end
    for k, list in pairs(d.q) do
        if (sk == nil or k == sk) and type(list) == "table" then
            for _, q in ipairs(list) do if inQuarters(q, x, y, z) then return q, k end end
        end
    end
    return nil
end

-- A scanned base's sleeping sides, never yours: a single bed contributes one; a 2x2 double contributes two.
local function bedsOf(a, d, site, sk, forceScan)
    M._slotMeta = M._slotMeta or {}
    local spots = nil
    -- NPC Crew exposes a read-only cache specifically for hot paths. Base.Spots is normally cached too, but when its
    -- answer was forgotten it performs the first entire-base scan synchronously; the live 16-person base caught one
    -- such hourly bed census at 396 ms. Hourly/UI status reads therefore never create a scan. NPC Crew's own routines
    -- refresh the cache in slices; explicit quarters edits may pay for a first answer because King just requested it.
    if isFn(a.Base, "SpotsCached") then pcall(function() spots = a.Base.SpotsCached(site) end) end
    if type(spots) ~= "table" and forceScan and isFn(a.Base, "Spots") then
        pcall(function() spots = a.Base.Spots(site) end)
    end
    if type(spots) ~= "table" then return nil end
    local K = EmpireKingsBed
    local list, seen = {}, {}
    for _, s in ipairs((type(spots) == "table" and type(spots.bed) == "table") and spots.bed or {}) do
        if spotOk(s) then
            local kings = false
            if isFn(K, "spotIsKings") then pcall(function() kings = K.spotIsKings(s) == true end) end
            local x, y, z = floor(s.x), floor(s.y), floor(tonumber(s.z) or 0)
            local sq = squareAt(x, y, z)
            if not kings and not (sq and not bedObject(sq)) then   -- a scan can be a minute old: a bed picked up since is left out
                local layout = bedLayout({ x = x, y = y, z = z })
                if layout and not seen[layout.root] then
                    seen[layout.root] = true
                    for _, sl in ipairs(layout.slots) do
                        local bd = { x = sl.x, y = sl.y, z = sl.z, key = sl.key, root = sl.root, dir = sl.dir,
                            shared = sl.shared, q = quartersAt(d, sk, sl.x, sl.y, sl.z) ~= nil }
                        list[#list + 1] = bd
                        M._slotMeta[bd.key] = bd
                    end
                elseif not layout then
                    -- First pass while this room is unloaded: retain known sides, otherwise keep NPC Crew's one safe slot.
                    local root, reused = keyOf(x, y, z), false
                    for k, old in pairs(M._oldSlotMeta or {}) do
                        if old.root == root and not seen[root] then
                            local bd = { x = old.x, y = old.y, z = old.z, key = k, root = root, dir = old.dir,
                                shared = old.shared, q = quartersAt(d, sk, old.x, old.y, old.z) ~= nil }
                            list[#list + 1] = bd; M._slotMeta[k] = bd; reused = true
                        end
                    end
                    if reused then seen[root] = true
                    elseif not seen[root] then
                        seen[root] = true
                        local bd = { x = x, y = y, z = z, key = root, root = root, shared = false,
                            q = quartersAt(d, sk, x, y, z) ~= nil }
                        list[#list + 1] = bd; M._slotMeta[bd.key] = bd
                    end
                end
            end
        end
    end
    local function before(p, r)
        if p.q ~= r.q then return p.q end
        if p.z ~= r.z then return p.z < r.z end
        if p.x ~= r.x then return p.x < r.x end
        return p.y < r.y
    end
    for i = 2, #list do
        local v, j = list[i], i - 1
        while j >= 1 and before(v, list[j]) do list[j + 1] = list[j]; j = j - 1 end
        list[j + 1] = v
    end
    return list
end

local function saveQuarters(site, parts, z, up)
    local a, d = api(), store()
    if not (a and d and type(site) == "table" and type(parts) == "table" and #parts > 0) then return nil end
    local sk = a.R.KeyFor(site.x, site.y, site.z or 0)
    if type(sk) ~= "string" then return nil end
    local norm = {}
    for _, p in ipairs(parts) do
        norm[#norm + 1] = { x1 = math.min(p.x1, p.x2), y1 = math.min(p.y1, p.y2), x2 = math.max(p.x1, p.x2),
            y2 = math.max(p.y1, p.y2) }
    end
    d.qn = (tonumber(d.qn) or 0) + 1
    local q = { id = "q" .. d.qn, parts = norm, z = floor(tonumber(z) or 0), up = math.max(0, floor(tonumber(up) or 0)),
        kind = M.QKIND }
    if type(d.q[sk]) ~= "table" then d.q[sk] = {} end
    local list = d.q[sk]
    list[#list + 1] = q
    print(TAG .. "crew quarters drawn at base " .. sk .. ": " .. #norm .. " piece(s); beds in them are given out first")
    pcall(M.bedPass, "crew quarters drawn")
    return q
end

local function wrapSet(orig)
    return function(site, kind, parts, z, up, opts, ...)
        if kind ~= M.QKIND then return orig(site, kind, parts, z, up, opts, ...) end
        local ok, r = pcall(saveQuarters, site, parts, z, up)
        if not ok then print(TAG .. "saving the crew quarters failed: " .. tostring(r)) end
        return ok and r or nil
    end
end

local function wrapKindName(orig)
    return function(kind, ...)
        if kind == M.QKIND then return "Crew quarters" end
        return orig(kind, ...)
    end
end

-- ---------- a bed of their own ----------
local function syncSpots(z, b)
    BanditBrain.Update(z, b)
    if isFn(Bandit, "ForceSyncPart") then   -- the fields NPC Crew's own spot setter sends (Interact.lua:157-192)
        Bandit.ForceSyncPart(z, { id = b.id, spots = b.spots, autoTrip = b.autoTrip or false, autoPrev2 = b.autoPrev2 or false,
            schedOffProg = b.schedOffProg or false, schedOffFull = b.schedOffFull or false })
    end
end

local function giveBed(a, z, b, bed)
    if not mayCommand(a, z) then return false end
    local live = b
    if z then pcall(function() live = BanditBrain.Get(z) or b end) end
    if type(live.spots) ~= "table" then live.spots = {} end
    live.spots.bed = { x = bed.x, y = bed.y, z = bed.z, dir = bed.dir }
    syncSpots(z, live)
    return true
end

local function dropBed(a, z, b)
    if not mayCommand(a, z) then return false end
    if isFn(a.I, "ClearSpot") then pcall(a.I.ClearSpot, z, "bed") end
    local live = b
    if z then pcall(function() live = BanditBrain.Get(z) or b end) end
    if handBed(live) then
        live.spots.bed = nil
        syncSpots(z, live)
    end
    return true
end

-- why a bed we gave is no good any more: "it is your bed now", "the bed is gone", "it is in another base"; nil = fine
local function badBed(a, s, site)
    local K = EmpireKingsBed
    local kings = false
    if isFn(K, "spotIsKings") then pcall(function() kings = K.spotIsKings(s) == true end) end
    if kings then return "it is your bed now" end
    local sq = squareAt(s.x, s.y, s.z)
    if sq and not bedObject(sq) then return "the bed is gone" end
    local inside = true
    pcall(function()
        local zone = a.Base.Zone(site)
        if zone then inside = a.Z.Contains(zone, floor(s.x) + 0.5, floor(s.y) + 0.5, floor(tonumber(s.z) or 0)) == true end
    end)
    if not inside then return "it is in another base" end
    return nil
end

-- who sleeps at a base: not a follower (they go where you go), not a hand-posted guard on watch all night
-- (the automatic Base reserve does get a sleep shift)
local function wantsBed(a, z, b)
    if not mayCommand(a, z) then return false end
    local p = progOf(a, b)
    if p == "NPCCompanion" then return false end
    if p == "NPCGuard" then
        if reserveGuard(b, p) then return true end
        local on = false
        pcall(function() on = a.S.IsOn(z) == true end)
        return on
    end
    return true
end

local function sortByName(list)
    for i = 2, #list do
        local v, j = list[i], i - 1
        while j >= 1 and v.name < list[j].name do list[j + 1] = list[j]; j = j - 1 end
        list[j + 1] = v
    end
end

-- the first bed nobody has as their own and nobody lies in now (quarters first: the list is sorted)
local function firstFree(beds, taken, inUse, onlyQ)
    for _, bd in ipairs(beds) do
        if not taken[bd.key] and not inUse[bd.key] and (bd.q or not onlyQ) then return bd end
    end
    return nil
end

-- one base: a bed for each member there who has none; ours on a gone or taken bed given up first
local function baseBeds(a, d, base, taken, inUse, day, forceScan)
    local beds = bedsOf(a, d, base.site, base.sk, forceScan)
    if beds == nil then
        -- No cached NPC Crew scan yet: preserve every assignment and the last honest capacity instead of forcing the
        -- synchronous scan or treating all beds as gone. A later normal pass reconciles once NPC Crew has an answer.
        for k, v in pairs(M._oldSlotMeta or {}) do if M._slotMeta[k] == nil then M._slotMeta[k] = v end end
        local have = 0
        for _, m in ipairs(base.members) do if handBed(m.b) then have = have + 1 end end
        local known = have
        local last = M._last
        for _, r in ipairs(type(last) == "table" and type(last.bases) == "table" and last.bases or {}) do
            if r.sk == base.sk then known = tonumber(r.beds) or known; break end
        end
        return { sk = base.sk, site = base.site, n = #base.members, have = have, beds = known, pending = true }
    end
    local byKey = {}
    for _, bd in ipairs(beds) do byKey[bd.key] = bd end
    sortByName(base.members)
    local have = 0
    for _, m in ipairs(base.members) do
        local s = handBed(m.b)
        local mine = s and d.b[m.uid] == keyOf(s.x, s.y, s.z)
        if s and mine then
            local why = badBed(a, s, base.site)
            if not why and not byKey[d.b[m.uid]] then why = "that sleeping side is gone" end
            if not why and taken[d.b[m.uid]] and taken[d.b[m.uid]] ~= m.uid then
                why = "that sleeping side belongs to someone else"
            end
            local better = nil
            if not why and day and type(m.b.routineTask) ~= "table"
                    and not quartersAt(d, base.sk, floor(s.x), floor(s.y), floor(tonumber(s.z) or 0)) then
                better = firstFree(beds, taken, inUse, true)   -- by day, a bed in crew quarters comes free: they move in
            end
            if why or better then
                local k0 = d.b[m.uid] or slotKey(s)
                if taken[k0] == m.uid then taken[k0] = nil end
                dropBed(a, m.z, m.b)
                d.b[m.uid] = nil
                if why then print(TAG .. m.name .. " gave up their bed at " .. keyOf(s.x, s.y, s.z) .. ": " .. why) end
                s = nil
            end
        elseif not s and d.b[m.uid] then
            d.b[m.uid] = nil   -- NPC Crew dropped it (the bed was gone when they went to sleep, Programs.lua:5323-5332)
        elseif s and d.b[m.uid] then
            d.b[m.uid] = nil   -- you gave them another bed by hand: yours, never touched
        end
        if not s then
            local bd = firstFree(beds, taken, inUse, false)
            if bd and giveBed(a, m.z, m.b, bd) then
                taken[bd.key] = m.uid
                d.b[m.uid] = bd.key
                s = bd
                print(TAG .. m.name .. " takes the bed at " .. bd.key .. " as their own" .. (bd.q and " (crew quarters)" or ""))
            end
        end
        if s then have = have + 1 end
    end
    return { sk = base.sk, site = base.site, n = #base.members, have = have, beds = #beds }
end

-- every base: who has a bed. Returns the summary (also kept for the Beds line), or nil.
function M.bedPass(why)
    if not CFG.ON or mpClient() then return nil end
    local a = api()
    if not (a and a.Base) then return nil end
    local d = store()
    if not d then return nil end
    M._oldSlotMeta, M._slotMeta, M._layoutByTile = M._slotMeta or {}, {}, {}
    local entries = collect(a)
    if #entries == 0 then M._last = { at = nowMs(), why = why, bases = {} }; return M._last end
    local h = clock()
    local day = type(h) == "number" and not isNight(h)
    local forceScan = why == "crew quarters drawn" or why == "crew quarters deleted"
    local taken, inUse, alive, bases, order = {}, {}, {}, {}, {}
    for i = 1, #entries do
        local e = entries[i]
        local b = liveBrain(e)
        local uid = b and uidOf(b) or nil
        if uid then
            alive[uid] = true
            local s = handBed(b)
            if s then
                local k = d.b[uid] or slotKey(s)
                -- A hand-given place wins over one Empire assigned earlier; Empire-owned duplicates keep the first claimant.
                if not d.b[uid] or not taken[k] then taken[k] = uid end
            end
            local rt = b.routineTask
            if e.zombie and type(rt) == "table" and rt.spotKey == "bed" and spotOk(rt.spot) then
                inUse[d.b[uid] or slotKey(rt.spot)] = uid   -- lying on this side now
            end
            local z = (e.zombie and not e.away) and e.zombie or nil
            if z and wantsBed(a, z, b) then
                local site, sk = homeOf(a, z, b)
                if sk then
                    if not bases[sk] then bases[sk] = { sk = sk, site = site, members = {} }; order[#order + 1] = sk end
                    local list = bases[sk].members
                    list[#list + 1] = { z = z, b = b, uid = uid, name = nameOf(b) }
                end
            end
        end
    end
    local gone = {}
    for uid in pairs(d.b) do if not alive[uid] then gone[#gone + 1] = uid end end
    for i = 1, #gone do d.b[gone[i]] = nil end
    -- most crew first, named as the Work areas tab names them (63 basesOf: the beacon's name, else "Base 1", "Base 2")
    for i = 2, #order do
        local v, j = order[i], i - 1
        while j >= 1 and #bases[v].members > #bases[order[j]].members do order[j + 1] = order[j]; j = j - 1 end
        order[j + 1] = v
    end
    local sum = { at = nowMs(), why = why, bases = {} }
    for i, sk in ipairs(order) do
        local ok, r = pcall(baseBeds, a, d, bases[sk], taken, inUse, day, forceScan)
        if ok and r then
            local s = bases[sk].site
            r.name = (type(s.name) == "string" and s.name ~= "") and s.name or ("Base " .. i)
            sum.bases[#sum.bases + 1] = r
        elseif not ok then
            print(TAG .. "bed check failed at base " .. sk .. ": " .. tostring(r))
        end
    end
    M._last = sum
    M._oldSlotMeta = nil
    return sum
end

-- Called from 66_KingsBed's one Base.Resolve wrapper. NPC Crew treats the whole furniture group as exclusive; only for an
-- Empire-owned side of a real double bed, let its second side resolve independently. Its exact tile still has to be free.
function M.resolveBed(brain, bandit, filter, dry, noShare, skip)
    local d, uid = store(), uidOf(brain)
    local s = handBed(brain)
    if not (d and uid and s) then return nil, false end
    local k = keyOf(s.x, s.y, s.z)
    local meta = M._slotMeta and M._slotMeta[k] or nil
    if d.b[uid] ~= k or not (meta and meta.shared) then return nil, false end
    local K, kings = EmpireKingsBed, false
    if isFn(K, "spotIsKings") then pcall(function() kings = K.spotIsKings(s) == true end) end
    if kings then return nil, false end
    local ok = true
    if filter then pcall(function() ok = filter(s) == true end) end
    if not ok then return nil, false end
    if skip then pcall(function() if skip(s) then ok = false end end) end
    if not ok or not slotFree(s, bandit) then return nil, false end
    -- Catch a same-side hand assignment made after the last hourly census. The other side maps to a different slot key.
    -- NPC Crew may ask on every pass of a sleeper's routine, so the crew walk is reused for CFG.SIDE_MS (real time).
    local memo, t = M._sideSeen and M._sideSeen[uid .. "|" .. k] or nil, nowMs()
    local clash = nil
    if memo and t >= memo.at and t - memo.at < CFG.SIDE_MS then clash = memo.clash end
    if clash == nil then
        clash = false
        local a = api()
        if a then
            for _, e in ipairs(collect(a)) do
                local other = liveBrain(e)
                local ouid, os = other and uidOf(other) or nil, other and handBed(other) or nil
                if ouid and ouid ~= uid and os and slotKey(os) == k then clash = true; break end
            end
        end
        M._sideSeen = M._sideSeen or {}
        M._sideSeen[uid .. "|" .. k] = { at = t, clash = clash }
    end
    if clash then return nil, false end
    return s, true
end

-- ---------- what the crew window shows ----------
-- the Beds line, for the Hands off tab's "Needs you" (76 handsOff): { { text, tip, fix = { label, tip, run } } }
function M.needs()
    local last, t = M._last, nowMs()
    if not last or t < last.at or t - last.at >= CFG.NEEDS_MS then pcall(M.bedPass, "the crew window") end
    last = M._last
    local out = {}
    if not last then return out end
    local many = #last.bases > 1
    for _, r in ipairs(last.bases) do
        local short = r.n - r.have
        if short > 0 then
            local sk = r.sk
            out[#out + 1] = {
                text = (many and (r.name .. ": ") or "") .. "Beds: " .. r.have .. " of " .. r.n
                    .. " crew have a sleeping place. Add " .. short .. " more sleeping " .. ((short == 1) and "place" or "places")
                    .. " (a double bed counts as 2).",
                tip = "Each crew member takes one free side: a single bed has 1 sleeping place and a double bed has 2. Crew"
                    .. " quarters are preferred and your bed is never used. Crew with no place use another free bed at night or"
                    .. " sleep on the floor. Crew out of range are counted once they are back.",
                fix = { label = "Crew quarters", tip = "Opens Work areas on Crew quarters: draw the rooms the crew sleep in.",
                    run = function(player)
                        local J = EmpireCrewJobs
                        if not isFn(J, "openAreas") then return false, "Crew auto jobs isn't loaded." end
                        return J.openAreas(player, sk, "quarters")
                    end } }
        end
    end
    return out
end

-- the card's "Sleeps in" line: text, has a bed, tip (nil = no line)
function M.cardLine(b, z)
    if type(b) ~= "table" then return nil end
    local d = store()
    local s = handBed(b)
    if not s then
        if not z then return nil end
        local a = api()
        if a and not wantsBed(a, z, b) then return nil end
        return "no bed of their own yet", false, "No free crew bed in their base. Build or bring a bed: they take it on"
            .. " their own (beds in Crew quarters first). Until then they take any free bed at night, or the floor."
    end
    local x, y, zz = floor(s.x), floor(s.y), floor(tonumber(s.z) or 0)
    local kind = "a bed"
    local sq = squareAt(x, y, zz)
    local o = sq and bedObject(sq) or nil
    if o then
        local bt = nil
        pcall(function() bt = o:getProperties():get("BedType") end)   -- the game's own bed quality (vanilla getBedQuality)
        kind = QUALITY[bt or "averageBed"] or "average bed"
    end
    local meta = M._slotMeta and M._slotMeta[keyOf(x, y, zz)] or nil
    if meta and meta.shared then kind = "one side of a double bed" end
    local where = quartersAt(d, nil, x, y, zz) and "crew quarters" or "in the base"
    local mine = d and d.b[uidOf(b) or ""] == keyOf(x, y, zz)
    local text = kind .. ", " .. where .. (mine and "" or " (given by hand)")
    return text, true, "Where they sleep at night: " .. text .. ". NPC Crew sleeps them the same in any bed; a bed of their"
        .. " own adds to their wellbeing in the Crew economy."
end

-- ---------- the Work areas kind (63) ----------
local function quartersList(sk)
    local d = store()
    local list = d and d.q[sk] or nil
    return type(list) == "table" and list or {}
end

M.AREA = {
    key = "quarters", title = "Crew quarters", tool = "zone", zkind = M.QKIND, shared = true,
    draw = "Draw crew quarters",
    drawTip = "NPC Crew's own drag tool: drag out the rooms the crew sleep in, then press Finish. This window steps aside"
        .. " while you draw.",
    line = "Where the crew sleep. Each crew member takes one sleeping place: single beds count as 1, double beds as 2. Crew"
        .. " quarters come first, then any free bed in the base, never yours.",
    drawnMsg = "Crew quarters drawn. Sleeping places in it are given out first.",
    nobody = "Nobody sleeps here yet", whoPre = "Sleeps here: ",
    list = function(a, base)
        local out = {}
        local api2, d = api(), store()
        local beds = (api2 and api2.Base) and bedsOf(api2, d, base.site, base.sk) or {}
        for i, q in ipairs(quartersList(base.sk)) do
            local n = 0
            for _, bd in ipairs(beds) do if inQuarters(q, bd.x, bd.y, bd.z) then n = n + 1 end end
            out[#out + 1] = { id = q.id, name = "Crew quarters " .. i .. ": " .. ((n == 0) and "no sleeping places yet"
                or (n == 1) and "1 sleeping place" or (n .. " sleeping places")), parts = q.parts, zone = q }
        end
        return out
    end,
    remove = function(base, id)
        local list = quartersList(base.sk)
        for i = #list, 1, -1 do
            if tostring(list[i].id) == tostring(id) then
                table.remove(list, i)
                print(TAG .. "crew quarters " .. tostring(id) .. " deleted at base " .. tostring(base.sk))
                pcall(M.bedPass, "crew quarters deleted")
                return true
            end
        end
        return false, "gone"
    end,
    worksOn = function(b, sk, id)
        local s = handBed(b)
        if not s then return false end
        for _, q in ipairs(quartersList(sk)) do
            if tostring(q.id) == tostring(id) then return inQuarters(q, floor(s.x), floor(s.y), floor(tonumber(s.z) or 0)) end
        end
        return false
    end,
}

-- ---------- install ----------
function M.install()
    local B = BanditsNPC
    if type(B) ~= "table" then return 0 end
    local did = {}
    local S, Z, Base = B.Schedule, B.Zones, B.Base
    if isFn(S, "Apply") and S.Apply ~= M._apply then
        M._apply = wrapApply(S.Apply); S.Apply = M._apply; did[#did + 1] = "Schedule.Apply"
    end
    if isFn(Z, "Set") and Z.Set ~= M._set then
        M._set = wrapSet(Z.Set); Z.Set = M._set; did[#did + 1] = "Zones.Set"
    end
    if isFn(Z, "KindName") and Z.KindName ~= M._kindName then
        M._kindName = wrapKindName(Z.KindName); Z.KindName = M._kindName; did[#did + 1] = "Zones.KindName"
    end
    if isFn(Base, "SeatFree") and Base.SeatFree ~= M._seatFree then
        local orig = Base.SeatFree
        M._seatFree = function(spot, bandit, key, ...)
            local free = orig(spot, bandit, key, ...)
            if free or key ~= "bed" or not spotOk(spot) then return free end
            local b = nil
            if bandit then pcall(function() b = BanditBrain.Get(bandit) end) end
            local d, uid = store(), uidOf(b)
            local k = keyOf(spot.x, spot.y, spot.z)
            local meta = M._slotMeta and M._slotMeta[k] or nil
            if d and uid and d.b[uid] == k and meta and meta.shared and slotFree(spot, bandit) then return true end
            return free
        end
        Base.SeatFree = M._seatFree; did[#did + 1] = "Base.SeatFree"
    end
    local J = EmpireCrewJobs
    if isFn(J, "addAreaKind") and J.addAreaKind(M.AREA) then did[#did + 1] = "Work areas: Crew quarters" end
    if #did > 0 then print(TAG .. "the crew go to bed at night; double beds have two correctly faced sides: "
        .. table.concat(did, ", ")) end
    return #did
end

pcall(M.install)   -- NPC Crew's shared files load before client files; Zones (client) may load after this file
if type(Events) == "table" then
    if type(Events.OnGameStart) == "table" then
        Events.OnGameStart.Add(function()
            pcall(M.install)
            local ok, err = pcall(M.bedPass, "game start")
            if not ok then print(TAG .. "bed check error: " .. tostring(err)) end
        end)
    end
    if type(Events.EveryTenMinutes) == "table" then
        Events.EveryTenMinutes.Add(function()
            local ok, err = pcall(M.tick)
            if not ok then print(TAG .. "night plan error: " .. tostring(err)) end
        end)
    end
    if type(Events.EveryHours) == "table" then
        Events.EveryHours.Add(function()
            local ok, err = pcall(M.bedPass, "hourly")
            if not ok then print(TAG .. "bed check error: " .. tostring(err)) end
        end)
    end
end
