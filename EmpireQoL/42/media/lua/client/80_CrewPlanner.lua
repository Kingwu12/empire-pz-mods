-- Empire QoL - Best jobs (1 Dec 2026): one action plans every crew member's job bottom-up for the supply chain, shows
-- a preview that reads in seconds, and applies it. Built on NPC Crew (Bandits) through 63_CrewAutoJobs' own doors.
-- King (1 Dec 2026): "could you basically give an option for best way to sort NPCs... auto sort each NPC with job that
--   best efficient the supply chain... from giving NPC bottom work first like the farmer... and if the job requires me
--   to do things like define areas or build things it will show and let me know... so everything is clear"
-- King, standing: "i want to be as hands off as possible", "automate as much as possible", "dont make up shit".
--
-- WHAT IT DOES (EmpireCrewPlanner, single player):
--   plan(player) reads the crew (NPC Crew's list) and, per crew base, fills a ladder of jobs from the bottom up:
--   1. SURVIVAL: a water carrier when the base has a water list (that is how the base says it needs one); then food:
--      a farmer (a field exists, or can be drawn), an animal keeper (only with an animal zone), the hunter's work line
--      (75 on), a fisher, one cook. How many on food: one per FOOD_PER crew, more when 76's books say food runs out
--      soon (meals eaten a day against food in storage), fewer when it lasts FOOD_PLENTY days.
--   2. UPKEEP: one sorter while the crew storage system is on.
--   3. RAW MATERIALS: a forester, then the scavenging trades (75's work lines, from nothing) that have a free bench.
--   4. PROCESSING: the ammo chain's makers from 75 (the medic for nitre and gunpowder, the smith for heads and casings
--      at the furnace and forge, the reloader), and one more worker for the trade at the chain's current bottleneck
--      (75's chainStatus) unless that bottleneck is a missing station or missing loot (a worker would not help).
--   Then any crew still free get a spare job that is ready (second farmer, second fisher, ...).
--   FIT: each slot, in ladder order, takes the free member who fits it best: NPC Crew's own skill for base jobs
--   (Skills.LevelRO) and +PROF_BONUS when the profession matches (a Farmer on the fields); for trades 75's trade level
--   (its record, else SKILL_FIT when the old job fits, else SKILL_START) and +PROF_BONUS for the same profession.
--   Someone already on a job keeps it (claims that slot first), except a food worker not levelled in that food job
--   and SWAP_GAIN levels better at another ready one (a poor fisher who farms well farms). A member levelled in the job (KEEP_LEVEL) only moves
--   when food is short (under FOOD_LOW days) or the gain is clear (SWAP_GAIN levels). A lower rung pulls a worker from
--   a higher one (food before ammo); two members trade places when both gain SWAP_GAIN levels together.
--   NEVER MOVED: anyone set by hand (below), anyone following the player, on guard, on a shift plan or not ours to
--   command. Away (not loaded), outside the base area or unwell crew are planned, and applied when back or well.
--   SET BY HAND: 63 keeps no record of who chose a job, so we keep one (ModData EmpireCrewPlanner.hand[uid]). Marked:
--   a job King gives in the Crew economy window (EmpireCrewEconomy.assign, wrapped), and a job change we see between
--   two looks (hourly, each plan) that neither 63's pass (EmpireCrewJobs.run, wrapped) nor this planner made: NPC
--   Crew's own windows. Cleared when the member goes back to relaxing. A click on a row in the preview sets or clears
--   it. Jobs held before the first look count as automatic.
--   READINESS: every planned job is checked: 63's OPEN.* for base jobs (a field, a forest zone, a crate, a fishing
--   zone, a water list, an animal zone), a free bench for trades (63's pickBench), 75's missing stations for the ammo
--   chain (furnace, forge, kiln, ...). A job that can't start is still planned, and King gets one "For you to do" line
--   (what, where, who starts then), with a button when 63's OPEN.* hands back a third value (the NPC Crew tool).
--   apply(player, plan) goes through 63's own doors only (EmpireCrewJobs.assignOne: SwitchTrade + bench + crate +
--   standing order + Auto, or the base job's order). Trade leavers go first, so their bench is free. Rows that wait
--   (for King, for the member to come back or get well, or busy right now) are kept as pending and tried each game
--   hour until PENDING_DAYS days. One summary halo; one console line per member.
--   RE-PLAN EVERY MORNING (on by default): at the first game hour from MORNING_HOUR it plans again and moves at most
--   ONE member, only for a clear gain (an idle member, food short, or SWAP_GAIN levels), never anyone set by hand.
--   One halo, one console line.
--   THE PREVIEW (open(player)): one row per member (name, now -> planned, one short reason; changed rows lit), the to-do
--   lines in chain order, Re-plan every morning ON/OFF, Apply, Cancel. 78's drawing kit, colours and text size.
-- DESIGN: work priorities (every worker takes the most needed job they are best at, each job staffed before any is
--   doubled) and a bottom-up production chain: survival, upkeep, raw materials, processing. The preview is a
--   work-assignment screen: one line per worker, current and planned job side by side, the change lit, one confirm bar.
-- PERFORMANCE: nothing per frame or per tick. A plan reads the crew list once, 63's OPEN.* once per job per base (a
--   few table reads), the base's benches once per BENCH_MS (63's scan, MAX_SCAN tiles at most), 75's chain status and
--   76's books once. It runs on the button, once a game hour (the look and the pending tries; the morning plan once a
--   day), and while the preview is open at most once every REPLAN_MS.
-- UNVERIFIED in game: that NPC Crew's own windows leave a job change we can see between looks (a program change); that
--   EveryHours fires on the client in single player (63 relies on it too); the bench hand-over in one apply (a member
--   leaving a trade keeps the bench in NPC Crew's brain.workstation until ReleaseBench gives it to the one taking that
--   trade up; a taker who waits, away or unwell, then finds "every bench here is taken" and the next plan says so);
--   OPEN.*'s third value (another builder adds it); the whole thing against NPC Crew 3.14.93.1 in a real save.
--
-- NPC Crew calls (3.14.93.1), all wrapped in pcall behind an isFn check:
--   Squad.Collect(nil) -> { brain, zombie, away, name }            shared/BanditsNPCSquad.lua:56
--   BanditsNPC.AtBase(z) -> site, ok                                shared/BanditsNPC.lua:3673
--   BanditsNPC.HoldsPost(brain) / ResolvedProgram(brain)           shared/BanditsNPC.lua:6320 / :6309
--   BanditsNPC.MayCommand(z), TRANSIENT_PROGRAMS                    shared/BanditsNPC.lua:7285 / :3730
--   BeaconRegistry.KeyFor(x, y, z)                                  shared/BanditsNPCBeaconRegistry.lua:50
--   Skills.LevelRO(brain, key) (read only; Level writes)            shared/BanditsNPCSkills.lua:800 (:661)
--   Production.GetStationType(brain)                                shared/BanditsNPCProduction.lua:1337
--   Production.StationAtSpot(brain, st)                             shared/BanditsNPCProduction.lua:6940
--   Schedule.IsOn(z)                                                shared/BanditsNPCSchedule.lua:2201
--   Routine.MidJob(brain)                                           shared/BanditsNPCRoutine.lua:278
--   Interact.HandoverBusy(z, brain)                                 client/BanditsNPCInteract.lua:4465
--   Production.ReleaseBench(x, y, z, keepId)                        shared/BanditsNPCProduction.lua:5857
--   BanditUtils.GetCharacterID(z) (keepId, as 63's takeOver)        Bandits' own id of a body
--   BanditBrain.Get(z)                                              (the brain of a loaded member)
--   Everything that changes a job goes through EmpireCrewJobs.assignOne (63), and readiness through its OPEN.* and
--   pickBench (Production.BenchOwner :5708, IsValidStationObject).

EmpireCrewPlanner = EmpireCrewPlanner or {}
local M = EmpireCrewPlanner

local LOG = "[EmpireQoL] Best jobs: "
local STORE = "EmpireCrewPlanner"
local floor = math.floor

local CFG = {
    KEEP_LEVEL   = 4,      -- a member at this level or more in the job they do now keeps it ...
    SWAP_GAIN    = 3,      -- ... unless the gain is clear: this many levels (one move, or two members trading places)
    PROF_BONUS   = 2,      -- levels added when the NPC Crew profession matches the job
    MAX_PER_JOB  = 2,      -- crew on one base job (63's MAX_PER_JOB)
    FOOD_PER     = 5,      -- one food worker per this many crew at the base ...
    FOOD_LOW     = 3,      -- ... more under this many days of food (and food jobs may take a levelled worker) ...
    FOOD_WARN    = 7,      -- ... one more under this many ...
    FOOD_PLENTY  = 14,     -- ... one fewer from this many
    MORNING_HOUR = 6,      -- the morning re-plan: the first game hour from this one
    PENDING_DAYS = 3,      -- a planned job that waits is tried each game hour for this many days
    BENCH_MS     = 30000,  -- a base's benches are read again after this long (real ms)
    REPLAN_MS    = 3000,   -- the open preview plans again at most this often (real ms)
    TODO_MAX     = 10,     -- "For you to do" lines at most
    WANT_MAX     = 2,      -- things to bring (75's wanted list) among them at most
    MIN_W = 600, MIN_H = 440, MAX_W = 1000, MAX_H = 760, SHARE_W = 0.5, SHARE_H = 0.66,
}
M.cfg = CFG
local PW = {}   -- the preview window (classes built on first open, the open one)
M._ui = PW

-- ---------- words ----------
local ROLE = { haul = "Sorter", farm = "Farmer", livestock = "Animal keeper", fish = "Fisher", forest = "Forester",
    water = "Water carrier", cooking = "Cook", hunting = "Hunter", smithing = "Smith", chemistry = "Medic",
    science = "Scientist", reloading = "Reloader", mechanical = "Mechanic", carpentry = "Carpenter",
    electronics = "Electrician", tailoring = "Tailor", farming = "Farmer (bench)" }
M.ROLE = ROLE
local BASE_JOB = { haul = true, farm = true, livestock = true, fish = true, forest = true, water = true }
-- NPC Crew skill per base job (63's JOBS) and what the reason line calls it
local SKILL_OF = { haul = "hauling", farm = "farming", livestock = "animalcare", fish = "fishing", forest = "strength",
    water = "fitness" }
local SKILL_WORD = { hauling = "Hauling", farming = "Farming", animalcare = "Animal care", fishing = "Fishing",
    strength = "Strength", fitness = "Fitness" }
local TRADE_WORD = { cooking = "Cooking", hunting = "Hunting", smithing = "Smithing", chemistry = "Medicine",
    science = "Science", reloading = "Reloading", mechanical = "Mechanics", carpentry = "Carpentry",
    electronics = "Electronics", tailoring = "Tailoring", farming = "Farm produce" }
-- a base job the NPC Crew profession fits (the Farmer works the fields)
local PROF_JOB = { farm = "farming" }

-- what each job brings, for the reason line
local WHY = { haul = "keeps storage sorted", forest = "logs for charcoal and planks", water = "the base has a water list",
    mechanical = "scrap metal for bullet heads", tailoring = "ripped sheets and thread", carpentry = "planks and nails",
    electronics = "electronics scrap and wire", chemistry = "nitre and gunpowder", science = "nitre and gunpowder",
    smithing = "bullet heads and casings", reloading = "rounds from the parts" }

-- the ladder's rungs
local T_WATER, T_FOOD, T_UPKEEP, T_RAW, T_PROC, T_SPARE = 1, 2, 3, 4, 5, 6
local FOOD_JOBS = { "farm", "livestock", "hunting", "fish", "cooking" }
local FOOD_CAP = { farm = 2, livestock = 2, hunting = 2, fish = 2, cooking = 1 }
local FOOD_WAIT = { "farm", "fish", "hunting", "cooking" }    -- food jobs worth a to-do when the ready ones fall short
local RAW_TRADES = { "mechanical", "tailoring", "carpentry", "electronics" }
local AMMO_MAKERS = { "chemistry", "smithing", "reloading" }  -- bottom-up: nitre and gunpowder, heads and casings, rounds
local AMMO_CHAINS = { "nitre", "gunpowder", "ammo", "primers" }
local SPARE = { "farm", "fish", "livestock", "hunting", "forest", "mechanical", "tailoring", "carpentry", "electronics",
    "chemistry", "smithing", "reloading" }

-- NPC Crew programs
local PROG_JOB = { NPCWork = "trade", NPCBoil = "trade", NPCHaul = "haul", NPCFarm = "farm", NPCLivestock = "livestock",
    NPCFish = "fish", NPCForest = "forest", NPCWater = "water" }
local FREE_WORD = { NPCRelax = "Relaxing", NPCStay = "Staying put" }
local KEPT_WORD = { NPCCompanion = "Following you", NPCGuard = "On guard" }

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

local function hasAny(t)
    if type(t) ~= "table" then return false end
    for _ in pairs(t) do return true end
    return false
end

local function countOf(t)
    local n = 0
    if type(t) == "table" then for _ in pairs(t) do n = n + 1 end end
    return n
end

local function tileKey(x, y, z)
    return tostring(floor(x)) .. "," .. tostring(floor(y)) .. "," .. tostring(floor(z or 0))
end

local function cap1(s)
    s = tostring(s or "")
    return (s:gsub("^%l", string.upper))
end

local function lower1(s)
    s = tostring(s or "")
    return (s:gsub("^%u", string.lower))
end

local function firstName(name)
    return tostring(name or "?"):match("^(%S+)") or tostring(name or "?")
end

local function halo(player, msg, ok)
    if not player then return end
    pcall(function()
        local c = ok and HaloTextHelper.getColorGreen() or HaloTextHelper.getColorRed()
        HaloTextHelper.addTextWithArrow(player, msg, "[br/]", false, c)
    end)
end

local function getPlayer()
    local p = nil
    pcall(function() p = getSpecificPlayer(0) end)
    return p
end

local function daysWord(v)
    v = tonumber(v)
    if not v then return nil end
    if v < 1 then return "under a day" end
    local n = floor(v)
    return n .. (n == 1 and " day" or " days")
end

-- game day and time of day (75's clock when it is there)
local function today()
    local W = EmpireCrewWork
    if isFn(W, "today") then
        local ok, d, t = pcall(W.today)
        if ok and type(d) == "number" then return d, t end
    end
    local w, t = nil, nil
    pcall(function()
        local gt = getGameTime()
        w = gt:getWorldAgeHours()
        t = gt:getTimeOfDay()
    end)
    if type(w) ~= "number" then return nil end
    if type(t) ~= "number" then t = w % 24 end
    return floor((w - t) / 24 + 0.5) + 1, t
end

-- ---------- saved state (the save's ModData) ----------
-- hand[uid] = { job, day }: set by hand, never moved. ours[uid] = job key (or "*": the next job seen) that 63 or this
-- planner gave. seen[uid] = job key at the last look ("" free, "~" kept). where[uid] = the base key last seen at.
-- pending[uid] = { job, sk, day, why }. morning = false when the morning re-plan is off; lastMorning = its last day.
local function store()
    local d = nil
    pcall(function() d = ModData.getOrCreate(STORE) end)
    if type(d) ~= "table" then return nil end
    for _, k in ipairs({ "hand", "ours", "seen", "where", "pending" }) do
        if type(d[k]) ~= "table" then d[k] = {} end
    end
    return d
end
M.state = store

function M.morningOn()
    local d = store()
    return not (d and d.morning == false)
end

function M.setMorning(on)
    local d = store()
    if d then d.morning = on and true or false end
    print(LOG .. "re-plan every morning " .. (on and "on" or "off"))
    return on and true or false
end

-- set or clear "set by hand" for one member (the preview's row click)
function M.setHand(uid, on, job)
    local d = store()
    if not (d and uid) then return false end
    if on then
        d.hand[uid] = { job = job or d.seen[uid], day = today() }
        d.pending[uid] = nil
    else
        d.hand[uid] = nil
    end
    return true
end

-- ---------- NPC Crew and our own modules ----------
local function api()
    local B = BanditsNPC
    if type(B) ~= "table" then return nil, "NPC Crew isn't running" end
    local J = EmpireCrewJobs
    if not (isFn(J, "assignOne") and isFn(J, "pickBench") and type(J.OPEN) == "table") then
        return nil, "the crew job mod (63_CrewAutoJobs) isn't loaded"
    end
    if not (isFn(B.Squad, "Collect") and isFn(B, "AtBase") and isFn(B.BeaconRegistry, "KeyFor")
            and isFn(BanditBrain, "Get")) then
        return nil, "NPC Crew's crew list isn't available"
    end
    return { B = B, I = B.Interact, Q = B.Squad, Base = B.Base, Z = B.Zones, R = B.BeaconRegistry, P = B.Production,
             Sk = B.Skills, S = B.Schedule, J = J }
end

-- 75 while it is on, else nil
local function workApi()
    local W = EmpireCrewWork
    if not isFn(W, "isOn") then return nil end
    local on = false
    pcall(function() on = W.isOn() == true end)
    return on and W or nil
end

local function uidOf(b)
    local u = type(b) == "table" and (b.npcUid or b.id) or nil
    return u ~= nil and tostring(u) or nil
end

local function liveBrain(e)
    local b = nil
    if e.zombie then pcall(function() b = BanditBrain.Get(e.zombie) end) end
    if type(b) ~= "table" then b = e.brain end
    return type(b) == "table" and b or nil
end

-- the program they really hold: a meal or a knock-down resolves to the job they go back to (HoldsPost :6320,
-- ResolvedProgram :6309), as 63 reads it
local function jobName(a, brain)
    local dp = isFn(EmpireCrewSleep, "dayProg") and EmpireCrewSleep.dayProg(brain) or nil; if dp then return dp end   -- asleep
    local name = nil
    if isFn(a.B, "HoldsPost") then
        local ok, _, n = pcall(a.B.HoldsPost, brain)
        if ok and type(n) == "string" then name = n end
    end
    if not name and isFn(a.B, "ResolvedProgram") then
        local ok, n = pcall(a.B.ResolvedProgram, brain)
        if ok and type(n) == "string" then name = n end
    end
    if not name and type(brain.program) == "table" then name = brain.program.name end
    return name
end

local function stationOf(a, b)
    local st = nil
    if isFn(a.P, "GetStationType") then pcall(function() st = a.P.GetStationType(b) end) end   -- Production.lua:1337
    return type(st) == "string" and st or nil
end

-- never ours to plan: not ours to command (MayCommand :7285) or on a shift plan (Schedule.IsOn :2201)
local function keptWhy(a, z)
    local why = nil
    pcall(function()
        if isFn(a.B, "MayCommand") and not a.B.MayCommand(z) then why = "not yours to command"; return end
        if isFn(EmpireCrewSleep, "onPlan") and EmpireCrewSleep.onPlan(BanditBrain.Get(z)) then return end   -- 81's night plan
        if isFn(a.S, "IsOn") and a.S.IsOn(z) then why = "on a shift plan" end
    end)
    return why
end

-- busy right now (a job change waits): eating or resting (TRANSIENT_PROGRAMS :3730), knocked down, mid-job
-- (Routine.MidJob :278), in a vehicle, in a hand-over (Interact.HandoverBusy :4465)
local function busyNow(a, z, brain)
    local why = nil
    local ok = pcall(function()
        local raw = type(brain.program) == "table" and brain.program.name or nil
        local T = a.B.TRANSIENT_PROGRAMS
        if brain.downed or (raw and type(T) == "table" and T[raw]) then why = "eating, resting or hurt"; return end
        local Rt = a.B.Routine
        if isFn(Rt, "MidJob") and Rt.MidJob(brain) then why = "in the middle of something"; return end
        if z:getVehicle() then why = "in a vehicle"; return end
        if isFn(a.I, "HandoverBusy") and a.I.HandoverBusy(z, brain) then why = "busy with a hand-over" end
    end)
    if not ok then why = "busy" end
    return why
end

-- the crew base they stand in (AtBase :3673) and its key (KeyFor :50), or nil
local function baseOf(a, z)
    local site, at = nil, false
    pcall(function() site, at = a.B.AtBase(z) end)
    if not (at and type(site) == "table" and site.x and site.y) then return nil end
    local sk = nil
    pcall(function() sk = a.R.KeyFor(site.x, site.y, site.z or 0) end)
    if type(sk) ~= "string" then return nil end
    return site, sk
end

-- where a base job holder works (NPC Crew's assignment fields, as 63's SITE_OF)
local SITE_OF = {
    haul      = function(b) return b.haulSiteKey end,
    farm      = function(b) return type(b.farm) == "table" and b.farm.s or nil end,
    livestock = function(b) return type(b.livestock) == "table" and b.livestock.s or nil end,
    fish      = function(b) return b.fishSite end,
    forest    = function(b) return type(b.forester) == "table" and b.forester.s or nil end,
    water     = function(b) return type(b.wcarrier) == "table" and b.wcarrier.s or nil end,
}

-- 63's record of trade workers it moved to a base job while their bench has nothing to make: they still count as
-- their trade (63 sends them back)
local function moved63()
    local t = nil
    pcall(function()
        local d = ModData.getOrCreate("EmpireCrewJobs")
        t = type(d) == "table" and d.moved or nil
    end)
    return type(t) == "table" and t or {}
end

-- ---------- the crew, as the planner sees them ----------
-- set by hand: the planner never moves them (a member following the player or relaxing has nothing to lock)
local function lockOf(d, uid, m) return d.hand[uid] ~= nil and not m.kept and not m.free end

-- m = { uid, name, b, z, away, st (profession), prog, cur (job key or nil), free, kept (why), locked (hand),
--       site, sk, atBase, busy, unwell, fit = {} }
local function gather(a)
    local entries = {}
    pcall(function() entries = a.Q.Collect(nil) or {} end)   -- Squad.Collect, BanditsNPCSquad.lua:56
    local d = store() or { hand = {}, ours = {}, seen = {}, where = {}, pending = {} }
    local moved = moved63()
    local W = EmpireCrewWork
    local list, bases, order = {}, {}, {}
    for i = 1, #entries do
        local e = entries[i]
        local b = liveBrain(e)
        local uid = b and uidOf(b) or nil
        if uid then
            local z = (e.zombie and not e.away) and e.zombie or nil
            local m = { uid = uid, name = tostring(b.fullname or e.name or uid), b = b, z = z, away = z == nil, fit = {},
                        raw = {} }
            m.st = stationOf(a, b)
            m.prog = jobName(a, b)
            local pj = m.prog and PROG_JOB[m.prog] or nil
            local rec = moved[uid]
            if type(rec) == "table" and m.prog == rec.prog and m.st then
                m.cur, m.by63 = m.st, true
            elseif pj == "trade" then
                if m.st then m.cur = m.st else m.kept = "at a bench with no trade" end
            elseif pj == "haul" then
                -- (1 Dec 2026) no sorter any more: someone sorting counts as free and is planned onto a real job
                m.free = true
            elseif pj then
                m.cur = pj
            elseif m.prog == nil or FREE_WORD[m.prog] then
                m.free = true
            else
                m.kept = KEPT_WORD[m.prog] or "busy with another order"
            end
            if z and not m.kept then m.kept = keptWhy(a, z) end
            if z then
                local site, sk = baseOf(a, z)
                if site then
                    m.site, m.sk, m.atBase = site, sk, true
                    if not bases[sk] then bases[sk] = { site = site, sk = sk }; order[#order + 1] = sk end
                end
                m.busy = busyNow(a, z, b)
                if b.downed then m.unwell = "knocked down" end
                -- too unwell for any work (75: starving, parched, exhausted)
                if not m.unwell and isFn(W, "wellbeing") then
                    local ok, _, _, off = pcall(W.wellbeing, b, z)
                    if ok and type(off) == "string" then m.unwell = off end
                end
            end
            m.locked = lockOf(d, uid, m)
            list[#list + 1] = m
        end
    end
    -- away or outside the base area: the base they were last seen at, 75's record, or their job's base
    local W75 = nil
    if isFn(W, "state") then pcall(function() W75 = W.state() end) end
    for _, m in ipairs(list) do
        if not m.sk then
            local k = d.where[m.uid]
            if not (k and bases[k]) and type(W75) == "table" and type(W75.members) == "table" then
                local r = W75.members[m.uid]
                if type(r) == "table" and type(r.base) == "string" then k = r.base end
            end
            if not (k and bases[k]) and m.cur and SITE_OF[m.cur] then
                local ok, v = pcall(SITE_OF[m.cur], m.b)
                if ok and type(v) == "string" then k = v end
            end
            if not (k and bases[k]) and #order == 1 then k = order[1] end
            if k and bases[k] then m.sk, m.site = k, bases[k].site end
        end
    end
    return list, bases, order, entries
end

-- ---------- who set a job by hand ----------
local function seenKey(m)
    if m.free then return "" end
    if m.kept or not m.cur then return "~" end
    return m.cur
end

-- a look: a job that changed since the last look, to a job neither 63 nor we gave, was set by hand (NPC Crew's own
-- windows); a member back to relaxing is free again
local function look(list)
    local d = store()
    if not d then return end
    local day = today()
    for _, m in ipairs(list) do
        local now = seenKey(m)
        local was = d.seen[m.uid]
        local ours = d.ours[m.uid]
        if m.free then
            d.hand[m.uid], d.ours[m.uid] = nil, nil
        elseif now ~= "~" then
            if ours == "*" then
                d.ours[m.uid] = now
            elseif was ~= nil and was ~= now and ours ~= now and not d.hand[m.uid] then
                d.hand[m.uid] = { job = now, day = day }
                d.pending[m.uid] = nil
                print(LOG .. m.name .. " was given " .. (ROLE[now] or now) .. " by hand: the planner leaves them there")
            end
        end
        d.seen[m.uid] = now
        if m.atBase and m.sk then d.where[m.uid] = m.sk end
        if m.locked ~= nil then m.locked = lockOf(d, m.uid, m) end
    end
end
M.look = look

local function noteRun(out)
    local d = store()
    if not (d and type(out) == "table" and type(out.given) == "table") then return end
    for _, g in ipairs(out.given) do
        if g.uid then d.ours[tostring(g.uid)] = "*" end
    end
end

local function noteHand(uid, key)
    local d = store()
    if not (d and uid) then return end
    uid = tostring(uid)
    d.hand[uid] = { job = key, day = today() }
    d.ours[uid], d.pending[uid] = nil, nil
    d.seen[uid] = key
end

-- 63's pass (the Empire menu button and the hourly pass) gives automatic jobs; the Crew economy window's job box is
-- King's own choice. Wrapped once each (again if a file reload replaced them).
local function install()
    local J = EmpireCrewJobs
    if isFn(J, "run") and J.run ~= M._run then
        local orig = J.run
        M._run = function(...)
            local out = orig(...)
            pcall(noteRun, out)
            return out
        end
        J.run = M._run
    end
    local E = EmpireCrewEconomy
    if isFn(E, "assign") and E.assign ~= M._assign then
        local orig = E.assign
        M._assign = function(player, uid, key, ...)
            local ok, msg = orig(player, uid, key, ...)
            if ok then pcall(noteHand, uid, key) end
            return ok, msg
        end
        E.assign = M._assign
    end
end
M.install = install

-- ---------- fit ----------
local function npcSkill(a, b, key)
    local v = 0
    if isFn(a.Sk, "LevelRO") then pcall(function() v = tonumber(a.Sk.LevelRO(b, key)) or 0 end)   -- Skills.lua:800
    elseif isFn(a.Sk, "Level") then pcall(function() v = tonumber(a.Sk.Level(b, key)) or 0 end) end   -- :661
    return v
end

-- 75's trade level for them: its record, else SKILL_FIT when their old job fits the trade, else SKILL_START
local function tradeLevel(m, st)
    local W = EmpireCrewWork
    local cfg = type(W) == "table" and type(W.CFG) == "table" and W.CFG or {}
    local d = nil
    if isFn(W, "state") then pcall(function() d = W.state() end) end
    local r = type(d) == "table" and type(d.members) == "table" and d.members[m.uid] or nil
    local s = type(r) == "table" and type(r.sk) == "table" and r.sk[st] or nil
    if type(s) == "table" and tonumber(s.lv) then return tonumber(s.lv) end
    local occ = string.lower(tostring(m.b.occupationName or ""))   -- BanditsNPCBackstory.lua:466
    local fit = type(W) == "table" and type(W.FIT) == "table" and W.FIT[st] or nil
    if occ ~= "" and type(fit) == "table" then
        for _, kw in ipairs(fit) do
            if occ:find(kw, 1, true) then return tonumber(cfg.SKILL_FIT) or 3 end
        end
    end
    return tonumber(cfg.SKILL_START) or 1
end

-- fit for a job (level + profession bonus) and the plain level
local function fitOf(P, m, key)
    if not key then return 0, 0 end
    local f = m.fit[key]
    if f then return f, m.raw[key] end
    local lv, bonus = 0, 0
    if BASE_JOB[key] then
        lv = npcSkill(P.a, m.b, SKILL_OF[key])
        if PROF_JOB[key] and m.st == PROF_JOB[key] then bonus = CFG.PROF_BONUS end
    else
        lv = tradeLevel(m, key)
        if m.st == key then bonus = CFG.PROF_BONUS end
    end
    m.fit[key], m.raw[key] = lv + bonus, lv
    return lv + bonus, lv
end

local PROF_WORD = { farming = "Farmer", cooking = "Cook", chemistry = "Medic", science = "Scientist",
    mechanical = "Mechanic", electronics = "Electrician", carpentry = "Builder", tailoring = "Tailor",
    reloading = "Reloader", smithing = "Blacksmith", hunting = "Hunter" }

local function skillText(P, m, key)
    local f, lv = fitOf(P, m, key)
    local word = BASE_JOB[key] and SKILL_WORD[SKILL_OF[key]] or TRADE_WORD[key] or cap1(key)
    local s = word .. " " .. tostring(floor(lv + 0.5))
    if f > lv and m.st and PROF_WORD[m.st] then s = s .. ", " .. PROF_WORD[m.st] .. " by trade" end
    return s
end

-- ---------- readiness ----------
local BENCHES = {}   -- by base key: { t, list, byGid, tileGid } (63's scan, kept BENCH_MS)

function M.forget() BENCHES = {} end

-- every bench a crew member holds (live: the trade they are on; parked: a trade slot they are not on), as 63 reads it
local function takenTiles(list)
    local t = {}
    local function mark(ws, live, who)
        if not (type(ws) == "table" and ws.x and ws.y) then return end
        local k = tileKey(ws.x, ws.y, ws.z)
        if live then t[k] = { live = true }
        elseif not t[k] then t[k] = { who = who } end
    end
    for _, m in ipairs(list) do
        mark(m.b.workstation, true, m.name)
        if type(m.b.tradeSlots) == "table" then
            for _, s in pairs(m.b.tradeSlots) do if type(s) == "table" then mark(s.workstation, false, m.name) end end
        end
    end
    return t
end

-- the base's benches from the cache when fresh (who holds which is read again each plan)
local function prepBenches(P, B)
    local c = BENCHES[B.sk]
    local now = nowMs()
    if not (c and now >= c.t and now - c.t < CFG.BENCH_MS) then return end
    local found = { list = c.list, byGid = c.byGid, tileGid = c.tileGid, takenG = {} }
    for tk, cl in pairs(P.pass.taken) do
        local g = found.tileGid[tk]
        if g and not (found.takenG[g] and found.takenG[g].live) then found.takenG[g] = cl end
    end
    B.ctx.benches, B.cached = found, true
end

local function keepBenches(B)
    local f = B.ctx.benches
    if f and not B.cached then BENCHES[B.sk] = { t = nowMs(), list = f.list, byGid = f.byGid, tileGid = f.tileGid } end
end

-- 63's OPEN[job](a, ctx) -> ok, why, act: true when the base can run the job now; else what would set it up (no why:
-- the job is off or missing here); act (when there) opens the NPC Crew tool
local function openOf(P, B, key)
    local c = B.open[key]
    if c == nil then
        c = { ok = false }
        local fn = P.a.J.OPEN[key]
        if type(fn) == "function" then
            local ok, yes, why, act = pcall(fn, P.a, B.ctx)
            if ok then c = { ok = yes == true, why = (yes ~= true) and why or nil, act = act }
            else print(LOG .. key .. " check error: " .. tostring(yes)) end
        end
        B.open[key] = c
    end
    return c
end

-- a bench for one more worker of a trade: an incumbent's own, else a free one (63's pickBench; taken = reserved for
-- this plan). Returns ok, need. dry = only look.
local function takeBench(P, B, st, dry)
    if (B.own[st] or 0) > 0 then
        if not dry then B.own[st] = B.own[st] - 1 end
        return true
    end
    local bench, any = nil, false
    local ok, err = pcall(function() bench, any = P.a.J.pickBench(P.a, B.ctx, st, nil) end)
    if not ok then print(LOG .. "bench check error: " .. tostring(err)) end
    if bench then
        if not dry then B.ctx.pass.used[bench.gid] = true end
        return true
    end
    local label = (P.a.J.BENCH_LABEL or {})[st] or (st .. " bench")
    if any then return false, "every " .. label .. " here is taken" end
    return false, "build a " .. label
end

-- ---------- the ladder ----------
local function addSlot(B, s)
    s.i = #B.slots + 1
    B.slots[s.i] = s
    return s
end

local function baseSlot(P, B, key, tier, why, opts)
    local o = openOf(P, B, key)
    if not o.ok and not o.why then return nil end
    opts = opts or {}
    if opts.readyOnly and not o.ok then return nil end
    return addSlot(B, { key = key, tier = tier, why = why, ready = o.ok, need = o.why, act = o.act, food = opts.food,
                        urgent = opts.urgent })
end

local function tradeSlot(P, B, st, tier, why, opts)
    opts = opts or {}
    local ok, need = takeBench(P, B, st, true)
    if opts.readyOnly and not ok then return nil end
    if ok then takeBench(P, B, st, false) end
    return addSlot(B, { key = st, tier = tier, why = why, ready = ok, need = need, food = opts.food, urgent = opts.urgent,
                        trade = true })
end

local function slotFor(P, B, key, tier, why, opts)
    if BASE_JOB[key] then return baseSlot(P, B, key, tier, why, opts) end
    return tradeSlot(P, B, key, tier, why, opts)
end

-- food workers wanted at a base of n crew with `days` of food left
local function foodCount(n, days)
    local base = math.max(1, math.ceil(n / CFG.FOOD_PER))
    local f = base
    if days ~= nil then
        if days < CFG.FOOD_LOW then f = math.max(base + 1, math.ceil(n / 3))
        elseif days < CFG.FOOD_WARN then f = base + 1
        elseif days >= CFG.FOOD_PLENTY then f = math.max(n >= 3 and 1 or 0, base - 1) end
    end
    return math.min(f, n)
end
M.foodCount = foodCount

local function foodSlots(P, B)
    local days = P.food.days
    local urgent = days ~= nil and days < CFG.FOOD_LOW
    local why = P.food.why
    local F = foodCount(B.n, days)
    local used, n = {}, 0
    -- who is on a food job now keeps it (up to F): hand-set first, then the best at it
    local inc = {}
    for _, m in ipairs(B.members) do
        if m.cur and FOOD_CAP[m.cur] and not m.kept then inc[#inc + 1] = m end
    end
    for i = 2, #inc do
        local v, j = inc[i], i - 1
        local function before(x, y)
            if (x.locked and true or false) ~= (y.locked and true or false) then return x.locked end
            return fitOf(P, x, x.cur) > fitOf(P, y, y.cur)
        end
        while j >= 1 and before(v, inc[j]) do inc[j + 1] = inc[j]; j = j - 1 end
        inc[j + 1] = v
    end
    for _, m in ipairs(inc) do
        if n < F or m.locked then
            -- not levelled in this food job and clearly better at another one that is ready here: that one instead
            local better = nil
            if not m.locked then
                local _, lv = fitOf(P, m, m.cur)
                local bestF = nil
                if lv < CFG.KEEP_LEVEL then
                    for _, k2 in ipairs(FOOD_JOBS) do
                        local f2 = fitOf(P, m, k2)
                        if k2 ~= m.cur and BASE_JOB[k2] and (used[k2] or 0) < FOOD_CAP[k2] and f2 - lv >= CFG.SWAP_GAIN
                                and (bestF == nil or f2 > bestF) and openOf(P, B, k2).ok then
                            better, bestF = k2, f2
                        end
                    end
                end
            end
            if better then
                addSlot(B, { key = better, tier = T_FOOD, why = why, ready = true, food = true, urgent = urgent })
                used[better] = (used[better] or 0) + 1
            else
                local s = addSlot(B, { key = m.cur, tier = T_FOOD, why = why, ready = true, food = true, urgent = urgent,
                                       trade = not BASE_JOB[m.cur] })
                if s.trade and (B.own[m.cur] or 0) > 0 then B.own[m.cur] = B.own[m.cur] - 1 end
                s.claim = m
                used[m.cur] = (used[m.cur] or 0) + 1
            end
            n = n + 1
        end
    end
    local W = workApi()
    local function avail(key)
        if key == "hunting" then return W ~= nil end
        if key == "livestock" then return openOf(P, B, key).ok end
        if BASE_JOB[key] then local o = openOf(P, B, key); return o.ok or o.why ~= nil end
        return true
    end
    for round = 1, 2 do
        for _, key in ipairs(FOOD_JOBS) do
            if n < F and (used[key] or 0) < math.min(round, FOOD_CAP[key]) and avail(key) then
                local s = slotFor(P, B, key, T_FOOD, why, { food = true, urgent = urgent, readyOnly = true })
                if s then used[key] = (used[key] or 0) + 1; n = n + 1 end
            end
        end
    end
    for _, key in ipairs(FOOD_WAIT) do
        if n < F and (used[key] or 0) == 0 and avail(key) then
            local s = slotFor(P, B, key, T_FOOD, why, { food = true, urgent = urgent })
            if s then used[key] = 1; n = n + 1 end
        end
    end
end

-- the ammo chain from 75 (chainStatus): a chain held up by a good running low (under 3 days at the last week's use) gets
-- one more worker for the trade that makes that good (the chain's own work stage for it, e.g. gunpowder grains: the
-- medic; scrap metal: the mechanic), unless that maker is short of inputs right now (75's shorts: another worker would
-- wait too). A missing station or loot is a to-do, not a worker. Returns { { st, why } } or nil (pipelines off).
local function chainNeeds(P)
    local W = P.W
    if not (W and P.chains) then return nil end
    local def, maker = {}, {}
    for _, ch in ipairs(type(W.CHAINS) == "table" and W.CHAINS or {}) do
        def[ch.key] = {}
        for _, s in ipairs(ch.stages or {}) do
            def[ch.key][s.key] = s
            local g = s.good or s.key
            if s.kind == "work" and type(s.sts) == "table" and s.sts[1] and not maker[g] then maker[g] = s.sts[1] end
        end
    end
    local waiting = {}   -- goods whose maker is short of inputs now
    for _, c in ipairs(P.chains) do
        for _, st in ipairs(c.stages or {}) do
            local d = def[c.key] and def[c.key][st.key]
            if st.kind == "work" and st.short then waiting[(d and d.good) or st.key] = true end
        end
    end
    local extra, seen = {}, {}
    for _, ck in ipairs(AMMO_CHAINS) do
        for _, c in ipairs(P.chains) do
            local d = c.key == ck and c.bottleneck and def[ck] and def[ck][c.bottleneck] or nil
            if d and d.kind == "good" then
                local g = d.good or d.key
                local st = maker[g]
                if st and not waiting[g] and not seen[st] then
                    seen[st] = true
                    local label = d.label
                    for _, x in ipairs(c.stages or {}) do if x.key == c.bottleneck then label = x.label or label end end
                    extra[#extra + 1] = { st = st, why = "the ammo chain waits on " .. lower1(label or g) }
                end
            end
        end
    end
    return extra
end

local function ladder(P, B)
    -- water: only with a water list (that is how the base says it needs a carrier)
    baseSlot(P, B, "water", T_WATER, WHY.water, { readyOnly = true })
    foodSlots(P, B)
    -- upkeep: no sorter (1 Dec 2026, King: "why do we need sorter? ... we dont need sorter beacuse of our empire sort").
    -- Empire Sort keeps the base's storage, and hands off files the crew's crates into it, so NPC Crew's Sorter job
    -- would only take a worker off the chains. A member already sorting is planned onto a real job.
    -- raw materials
    baseSlot(P, B, "forest", T_RAW, WHY.forest)
    local W = P.W
    if W then
        -- a trade the ammo chain waits on goes first
        local order, first = {}, {}
        for _, e in ipairs(P.extra or {}) do first[e.st] = true end
        for _, st in ipairs(RAW_TRADES) do if first[st] then order[#order + 1] = st end end
        for _, st in ipairs(RAW_TRADES) do if not first[st] then order[#order + 1] = st end end
        for _, st in ipairs(order) do tradeSlot(P, B, st, T_RAW, WHY[st], { readyOnly = true }) end
    end
    -- processing: the ammo chain's makers, then one more for the trade it waits on
    local extra = P.extra
    if extra then
        for _, st in ipairs(AMMO_MAKERS) do tradeSlot(P, B, st, T_PROC, WHY[st]) end
        for _, e in ipairs(extra) do tradeSlot(P, B, e.st, T_PROC, e.why) end
    else
        tradeSlot(P, B, "reloading", T_PROC, WHY.reloading)
    end
end

-- ---------- filling the ladder ----------
-- may m take slot s? Hand-set and kept members never; someone on a job keeps it unless their level there is under
-- KEEP_LEVEL, the slot is urgent (food short), or the gain is clear
local function canMove(P, m, s)
    if m.locked or m.kept then return false end
    if m.cur == nil or m.cur == s.key then return true end
    local _, lv = fitOf(P, m, m.cur)
    if lv < CFG.KEEP_LEVEL or s.urgent then return true end
    return fitOf(P, m, s.key) - lv >= CFG.SWAP_GAIN
end

local function place(m, s)
    if m.slot and m.slot ~= s then m.slot.member = nil end
    if s.member and s.member ~= m then s.member.slot = nil end
    s.member, m.slot = m, s
end

local function fill(P, B)
    -- 1. claims: the job they do now (hand-set first, then the best at it)
    for _, s in ipairs(B.slots) do
        if s.claim then place(s.claim, s) end
    end
    for _, s in ipairs(B.slots) do
        if not s.member then
            local best = nil
            for _, m in ipairs(B.members) do
                if not m.slot and not m.kept and m.cur == s.key then
                    if not best or (m.locked and not best.locked)
                            or ((m.locked and true or false) == (best.locked and true or false) and fitOf(P, m, s.key) > fitOf(P, best, s.key)) then
                        best = m
                    end
                end
            end
            if best then place(best, s) end
        end
    end
    -- 2. ready slots in ladder order: the best fit among the free, the spare and (pulled down a rung) the placed
    for _, s in ipairs(B.slots) do
        if s.ready and not s.member then
            local best, bestSc = nil, nil
            for _, m in ipairs(B.members) do
                local later = m.slot and m.slot.i > s.i
                if (not m.slot or later) and canMove(P, m, s) then
                    local cost = (m.cur == nil) and 0 or (m.slot and CFG.SWAP_GAIN or 1)
                    local sc = fitOf(P, m, s.key) - cost
                    if bestSc == nil or sc > bestSc then best, bestSc = m, sc end
                end
            end
            if best then place(best, s) end
        end
    end
    -- 3. slots that can't start yet: the free and the spare (they keep what they do until it can)
    for _, s in ipairs(B.slots) do
        if not s.ready and not s.member then
            local best, bestSc = nil, nil
            for _, m in ipairs(B.members) do
                if not m.slot and canMove(P, m, s) then
                    local sc = fitOf(P, m, s.key) - ((m.cur == nil) and 0 or 1)
                    if bestSc == nil or sc > bestSc then best, bestSc = m, sc end
                end
            end
            if best then place(best, s) end
        end
    end
    -- 4. two members trade places when both together gain SWAP_GAIN levels
    local guard = 0
    local swapped = true
    while swapped and guard < 20 do
        swapped, guard = false, guard + 1
        for i = 1, #B.slots do
            local sa = B.slots[i]
            local A = sa.member
            if A and sa.ready and not A.locked then
                for j = i + 1, #B.slots do
                    local sb = B.slots[j]
                    local Bm = sb.member
                    if Bm and sb.ready and not Bm.locked and sa.key ~= sb.key then
                        local gain = fitOf(P, A, sb.key) + fitOf(P, Bm, sa.key) - fitOf(P, A, sa.key) - fitOf(P, Bm, sb.key)
                        if gain >= CFG.SWAP_GAIN then
                            sa.member, sb.member, A.slot, Bm.slot = Bm, A, sb, sa
                            A.swap, Bm.swap = true, true
                            A, swapped = Bm, true
                        end
                    end
                end
            end
        end
    end
    -- 5. still free: a spare job that is ready, best fit first (base jobs up to MAX_PER_JOB, trades with a free bench)
    local count = {}
    for _, m in ipairs(B.members) do
        local k = (m.slot and m.slot.key) or (not m.slot and m.cur) or nil
        if k then count[k] = (count[k] or 0) + 1 end
    end
    local W = P.W
    for _, m in ipairs(B.members) do
        if not m.slot and m.free and not m.kept then
            local best, bestF = nil, nil
            for _, key in ipairs(SPARE) do
                local room = false
                if BASE_JOB[key] then
                    room = (count[key] or 0) < CFG.MAX_PER_JOB and openOf(P, B, key).ok
                elseif W then
                    room = takeBench(P, B, key, true)
                end
                if room then
                    local f = fitOf(P, m, key)
                    if bestF == nil or f > bestF then best, bestF = key, f end
                end
            end
            if best then
                local s = slotFor(P, B, best, T_SPARE, "spare hands", { readyOnly = true })
                if s then place(m, s); count[best] = (count[best] or 0) + 1 end
            end
        end
    end
end

-- ---------- rows and to-dos ----------
local NEED_TEXT = {
    ["draw a farm field"] = "Draw a farm field for %s",
    ["pick a crop for a farm field"] = "Pick a crop for a farm field at %s",
    ["draw an animal zone"] = "Draw an animal zone for %s",
    ["draw a fishing zone"] = "Draw a fishing zone for %s",
    ["draw a forest zone"] = "Draw a forest area for %s",
    ["mark trees to clear"] = "Mark trees to clear for %s",   -- 63 since 1 Dec 2026 (the Work areas tab, Clear trees)
    ["make a water list"] = "Make a water list for %s",
    ["set a collection crate"] = "Set a collection crate within 45 tiles of the beacon of %s",   -- St.INTAKE_RANGE :3364
    ["label some storage boxes"] = "Label some storage boxes in %s",
    ["switch the crew storage system on"] = "Switch the crew storage system on",
}

-- 79 (crew hands off) makes the nearest empty plain box within 45 tiles the collection crate by itself
local function handsOffCrates()
    local H = EmpireCrewHandsOff
    local on = false
    pcall(function() on = isFn(H, "isAuto") and H.isAuto() and not (type(H.cfg) == "table" and H.cfg.ENABLED == false) end)
    return on
end

local function needLine(need, where)
    need = tostring(need or "")
    if need == "set a collection crate" and handsOffCrates() then
        return "Place an empty box within 45 tiles of the beacon of " .. where .. " (crew hands off makes it the collection crate)"
    end
    local t = NEED_TEXT[need]
    if t then return (t:gsub("%%s", where)) end
    local label = need:match("^build an? (.+)$")
    if label then return "Build a " .. label .. " in " .. where end
    label = need:match("^every (.+) here is taken$")
    if label then return "Build another " .. label .. " in " .. where .. " (every one is taken)" end
    return cap1(need)
end
M.needLine = needLine

local function shortNeed(need)
    need = tostring(need or "")
    if need:match("^every .+ here is taken$") then return "a free " .. (need:match("^every (.+) here is taken$")) end
    return (need:gsub("^draw a forest zone$", "draw a forest area"))
end

local function whoText(list)
    local names, roles, same = {}, {}, true
    for i, r in ipairs(list) do
        names[i] = firstName(r.name)
        roles[i] = ROLE[r.job] or r.job
        if roles[i] ~= roles[1] then same = false end
    end
    local s
    if same then
        s = table.concat(names, ", ", 1, math.max(1, #names - 1))
        if #names > 1 then s = s .. " and " .. names[#names] end
        s = s .. " (" .. roles[1] .. ")"
    else
        local parts = {}
        for i = 1, #names do parts[i] = names[i] .. " (" .. roles[i] .. ")" end
        s = table.concat(parts, ", ")
    end
    return s .. ((#list > 1) and " start" or " starts")
end

local function nowWord(m)
    if m.kept and m.prog and KEPT_WORD[m.prog] then return KEPT_WORD[m.prog] end
    if m.cur then return ROLE[m.cur] or cap1(m.cur) end
    if m.free then return FREE_WORD[m.prog or ""] or "No job" end
    return "Busy"
end

local function rowOf(P, B, m)
    local s = m.slot
    local job = (s and s.key) or m.cur
    local r = { uid = m.uid, name = m.name, sk = B and B.sk, now = m.cur, nowWord = nowWord(m), job = job,
                jobWord = job and (ROLE[job] or cap1(job)) or nowWord(m), changed = job ~= nil and job ~= m.cur,
                ready = true, state = "ok", swap = m.swap, tier = s and s.tier or nil }
    if m.kept then
        r.job, r.jobWord, r.changed, r.state = m.cur, nowWord(m), false, "kept"
        r.note = (m.prog and KEPT_WORD[m.prog]) and "not planned" or (m.kept .. ", not planned")
        r.why = m.cur and skillText(P, m, m.cur) or ""
        return r
    end
    if m.locked then
        r.job, r.jobWord, r.changed, r.state = m.cur, nowWord(m), false, "hand"
        r.note = "set by hand"
        r.why = m.cur and skillText(P, m, m.cur) or ""
        return r
    end
    if not job then
        r.jobWord, r.state = nowWord(m), "free"
        r.why = B and "nothing ready for them here" or "not at a crew base"
        return r
    end
    local sk = skillText(P, m, job)
    if r.changed then
        r.why = sk .. "; " .. (s and s.why or "")
        r.ready = s == nil or s.ready
        r.need, r.act = s and s.need, s and s.act
        if not r.ready then r.state, r.note = "waits", "waits for " .. shortNeed(r.need)
        elseif m.away or not m.atBase then r.state, r.note = "away", "applies when back"
        elseif m.unwell then r.state, r.note = "unwell", "applies when well" end
        -- a clear gain (the morning re-plan moves only these): an idle member, food short, or SWAP_GAIN levels
        local gain = 99
        if m.cur then
            local _, lv = fitOf(P, m, m.cur)
            gain = fitOf(P, m, job) - lv
            if s and s.urgent then gain = math.max(gain, CFG.SWAP_GAIN) end
        end
        r.gain, r.clear = gain, gain >= CFG.SWAP_GAIN
    else
        local _, lv = fitOf(P, m, job)
        r.why = sk .. "; " .. ((lv >= CFG.KEEP_LEVEL) and "levelled here, stays" or (s and s.why or "stays"))
        if not s then r.why = sk .. "; " .. ((lv >= CFG.KEEP_LEVEL) and "levelled here, stays" or "stays") end
    end
    return r
end

-- ---------- the plan ----------
local function foodInfo()
    local E = EmpireCrewEconomy
    local f = { why = "food days not known yet" }
    if not isFn(E, "economy") then f.text = "Food: not counted (the Crew economy books aren't loaded)"; return f end
    local ok, res = pcall(E.economy)
    local food = ok and type(res) == "table" and res.food or nil
    if type(food) ~= "table" then f.text = "Food: not counted yet"; return f end
    f.days, f.stock = tonumber(food.daysLeft), tonumber(food.stock)
    f.meals = tonumber(food.avg) or tonumber(food.today)
    -- 2 Dec 2026, 84_CrewHunger: days by calories (the food in storage over what the whole crew eat a day), meals by calories
    f.kcal, f.needKcal = tonumber(food.stockKcal), tonumber(food.needKcal)
    local E2 = EmpireCrewEconomy
    if f.kcal and isFn(E2, "kcalText") then
        if f.days then
            f.why = "food lasts " .. daysWord(f.days)
            local meals = isFn(E2, "fmt1") and E2.fmt1(f.meals or 0) or tostring(floor((f.meals or 0) + 0.5))
            f.text = "Food lasts " .. daysWord(f.days) .. " (" .. meals .. " meals a day, " .. E2.kcalText(f.kcal) .. " in storage)"
            f.short = "Food lasts " .. daysWord(f.days)
        else
            f.text = "Food in storage: " .. E2.kcalText(f.kcal) .. " (nobody eats it: no crew, or NPC Crew's needs are off)"
        end
        return f
    end
    if f.days then
        f.why = "food lasts " .. daysWord(f.days)
        f.text = "Food lasts " .. daysWord(f.days) .. " (" .. tostring(floor((f.meals or 0) + 0.5)) .. " eaten a day, "
            .. tostring(floor((f.stock or 0) + 0.5)) .. " in storage)"
        f.short = "Food lasts " .. daysWord(f.days)
    elseif f.stock then
        f.text = "Food in storage: " .. tostring(floor(f.stock + 0.5)) .. " (how fast it goes: not on the books yet)"
    else
        f.text = "Food: not counted yet"
    end
    return f
end

-- 75's chain status (nil when the pipelines are off) and its wanted list
local function chainInfo(P, player)
    local W = P.W
    if not (W and isFn(W, "chainStatus")) then return end
    local ok, ch = pcall(W.chainStatus, player)
    if ok and type(ch) == "table" then P.chains = ch end
    if P.chains and isFn(W, "wanted") then
        local ok2, w = pcall(W.wanted, player)
        if ok2 and type(w) == "table" then P.wanted = w end
    end
end

-- 75's missing stations on the ammo chains (furnace, forge, kiln, Electrolysis Setup), with who needs them, and up to
-- WANT_MAX things to bring that a chain is held up by (75's wanted list, urgency 0.9 and up: the bottleneck's own loot)
local function chainTodos(P, todo)
    if not P.chains then return end
    local W = P.W
    local STN = type(W.STATION) == "table" and W.STATION or {}
    local seenK = {}
    local plannedBy = {}
    for _, r in ipairs(P.rows) do
        if r.job and not plannedBy[r.job] and r.state ~= "kept" then plannedBy[r.job] = r end
    end
    for ci, ck in ipairs(AMMO_CHAINS) do
        for _, c in ipairs(P.chains) do
            if c.key == ck then
                for si, s in ipairs(c.stages or {}) do
                    if s.kind == "station" and s.short then
                        local short = tostring(s.short)
                        local kind = nil
                        if s.key == "electro" then kind = "electro"
                        else
                            local word = short:match("^needs (.+) in the base$")
                            if word then for k, d in pairs(STN) do if d.word == word then kind = k end end end
                        end
                        local d = kind and STN[kind]
                        if d and not seenK[kind] then
                            seenK[kind] = true
                            local maker = (kind == "electro") and plannedBy.chemistry or plannedBy.smithing
                            local who = maker and (firstName(maker.name) .. " (" .. (ROLE[maker.job] or maker.job) .. ") needs it for ")
                                or "needed for "
                            local what = "Build " .. d.what .. " in the base"
                            if kind == "electro" and short:find("no power", 1, true) then what = "Give the Electrolysis Setup power" end
                            -- after each base's own processing lines (bench first, then what the bench needs)
                            todo[#todo + 1] = { ord = T_PROC * 1000 + 600 + ci * 50 + si, text = what .. ": " .. who .. lower1(d.feeds) }
                        end
                    end
                end
            end
        end
    end
    local loot = {}   -- only things to bring (75's WANT list), not its build or manure lines
    for _, w in ipairs(type(W.WANT) == "table" and W.WANT or {}) do loot[w.label or ""] = true end
    local n = 0
    for _, w in ipairs(P.wanted or {}) do
        if n < CFG.WANT_MAX and (tonumber(w.urgency) or 0) >= 0.9 and loot[w.label or ""] then
            n = n + 1
            todo[#todo + 1] = { ord = T_PROC * 1000 + 900 + n, text = "Bring " .. lower1(w.label) .. " (" .. tostring(w.examples)
                .. "): " .. lower1(w.feeds) }
        end
    end
end

-- (1 Dec 2026, tool wear) a member stopped for a tool: "Craft or find a saw for Ann" (76's toolTodos: NPC Crew's own
-- tool check, and none in base storage for 69's hourly pass to bring), after the water and food needs: their job stands
-- still until it's there
local function toolTodos(todo)
    local E = EmpireCrewEconomy
    if not isFn(E, "toolTodos") then return end
    local ok, list = pcall(E.toolTodos)
    if not (ok and type(list) == "table") then return end
    for i, t in ipairs(list) do
        if type(t) == "table" and type(t.text) == "string" then todo[#todo + 1] = { ord = T_UPKEEP * 1000 - 50 + i, text = t.text } end
    end
end

-- the whole plan. Returns { ok, why, bases = { { sk, label, n, rows } }, rows, todo, short, changes, waiting, food }
function M.plan(player)
    install()
    local plan = { ok = false, bases = {}, rows = {}, todo = {}, short = {}, changes = 0, waiting = 0, made = nowMs() }
    if mpClient() then plan.why = "Best jobs work in single player only"; return plan end
    local a, why = api()
    if not a then plan.why = why; return plan end
    local list, bases, order = gather(a)
    look(list)
    local P = { a = a, W = workApi(), player = player, food = foodInfo(), rows = plan.rows,
                pass = { used = {}, taken = takenTiles(list), entries = {} } }
    plan.food = P.food
    chainInfo(P, player)
    P.extra = chainNeeds(P)
    local multi = #order > 1
    local byBase = {}
    for _, sk in ipairs(order) do byBase[sk] = {} end
    local loose = {}
    for _, m in ipairs(list) do
        if m.sk and byBase[m.sk] then local l = byBase[m.sk]; l[#l + 1] = m else loose[#loose + 1] = m end
    end
    local todo, shortSeen = {}, {}
    for bi, sk in ipairs(order) do
        local site = bases[sk].site
        local where = multi and ("the base at " .. floor(site.x) .. "," .. floor(site.y)) or "the base"
        local B = { sk = sk, site = site, members = byBase[sk], n = #byBase[sk], slots = {}, open = {}, own = {},
                    ctx = { pass = P.pass, player = player, site = site, sk = sk, wantCook = true, open = {} } }
        for _, m in ipairs(B.members) do
            if m.cur and not BASE_JOB[m.cur] and not m.by63 and not m.kept then B.own[m.cur] = (B.own[m.cur] or 0) + 1 end
        end
        prepBenches(P, B)
        ladder(P, B)
        fill(P, B)
        keepBenches(B)
        local entry = { sk = sk, label = "Crew base at " .. floor(site.x) .. "," .. floor(site.y), n = B.n, rows = {} }
        for _, m in ipairs(B.members) do
            local r = rowOf(P, B, m)
            entry.rows[#entry.rows + 1] = r
            plan.rows[#plan.rows + 1] = r
        end
        -- to-dos: each slot that can't start, with who starts then (one line per need)
        local byNeed, needOrder = {}, {}
        for _, s in ipairs(B.slots) do
            if not s.ready and s.member and s.need and not s.member.locked then
                local k = tostring(s.need)
                if not byNeed[k] then byNeed[k] = { s = s, who = {} }; needOrder[#needOrder + 1] = k end
                local w = byNeed[k].who
                for _, r in ipairs(entry.rows) do if r.uid == s.member.uid then w[#w + 1] = r end end
            end
        end
        for _, k in ipairs(needOrder) do
            local e = byNeed[k]
            todo[#todo + 1] = { ord = e.s.tier * 1000 + bi * 100 + e.s.i, text = needLine(e.s.need, where) .. ": "
                .. whoText(e.who) .. " when it's there", act = e.s.act }
        end
        -- rungs nobody could take
        for _, s in ipairs(B.slots) do
            local word = ROLE[s.key] or s.key
            if not s.member and s.tier <= T_PROC and not shortSeen[word] then
                shortSeen[word] = true
                plan.short[#plan.short + 1] = word
            end
        end
        plan.bases[#plan.bases + 1] = entry
    end
    if #loose > 0 then
        local entry = { label = "Not at a crew base", n = #loose, rows = {}, loose = true }
        for _, m in ipairs(loose) do
            local r = rowOf(P, nil, m)
            r.changed, r.job, r.jobWord = false, m.cur, nowWord(m)
            if r.state ~= "kept" and r.state ~= "hand" then r.state, r.note, r.why = "free", "not at a crew base", "" end
            if m.cur then r.why = skillText(P, m, m.cur) end
            entry.rows[#entry.rows + 1] = r
            plan.rows[#plan.rows + 1] = r
        end
        plan.bases[#plan.bases + 1] = entry
    end
    chainTodos(P, todo)
    toolTodos(todo)
    -- chain order (insertion sort: short list, and Kahlua's table.sort is fussy about orders)
    for i = 2, #todo do
        local v, j = todo[i], i - 1
        while j >= 1 and todo[j].ord > v.ord do todo[j + 1] = todo[j]; j = j - 1 end
        todo[j + 1] = v
    end
    for i = 1, math.min(#todo, CFG.TODO_MAX) do plan.todo[i] = todo[i] end
    for _, r in ipairs(plan.rows) do
        if r.changed then
            plan.changes = plan.changes + 1
            if r.state == "waits" then plan.waiting = plan.waiting + 1 end
        end
    end
    plan.crew = #list
    plan.ok = true
    M.last = plan
    return plan
end

-- ---------- apply ----------
-- 63's halo per call held back while we apply (one summary halo instead); always put back
local function quietHalos(fn)
    local H = HaloTextHelper
    local saved = type(H) == "table" and H.addTextWithArrow or nil
    if saved then H.addTextWithArrow = function() end end
    local ok, a, b = pcall(fn)
    if saved then H.addTextWithArrow = saved end
    if not ok then print(LOG .. "apply error: " .. tostring(a)) end
    return a, b
end

local function findLive(a, uid)
    local entries = {}
    pcall(function() entries = a.Q.Collect(nil) or {} end)
    for _, e in ipairs(entries) do
        local b = liveBrain(e)
        if b and uidOf(b) == uid then
            return (e.zombie and not e.away) and e.zombie or nil, b
        end
    end
    return nil, nil
end

local function pend(d, r, why)
    d.pending[r.uid] = { job = r.job, sk = r.sk, day = today(), why = why }
end

-- one row: move now through 63's assignOne, or keep it as pending. Returns ok (moved), text
local function applyRow(a, d, player, r)
    if r.state == "waits" then pend(d, r, "waits for you"); return nil, "waits for you: " .. shortNeed(r.need) end
    if r.state == "away" then pend(d, r, "applies when back"); return nil, "applies when back" end
    if r.state == "unwell" then pend(d, r, "applies when well"); return nil, "applies when well" end
    local z, b = findLive(a, r.uid)
    if not b then return false, "not in the crew any more" end
    if not z then pend(d, r, "applies when back"); return nil, "applies when back" end
    local busy = busyNow(a, z, b)
    if busy then pend(d, r, "busy"); return nil, "busy (" .. busy .. "), starts later" end
    local ok, done, msg = pcall(a.J.assignOne, player, z, r.job)
    if not ok then return false, "error: " .. tostring(done) end
    if done == true then
        d.ours[r.uid], d.pending[r.uid] = r.job, nil
        return true, (r.nowWord or "?") .. " -> " .. (r.jobWord or r.job)
    end
    local why = tostring(msg or "no reason given"):gsub("^" .. r.name:gsub("%p", "%%%0") .. ":%s*", "")
    return false, "NPC Crew said no (" .. why .. ")"
end

-- apply the plan's changed rows (or `only`, a list of rows). Returns { moved, waiting, failed, lines }
local function applyRows(player, rows, tag)
    local res = { moved = {}, waiting = {}, failed = {}, lines = {} }
    local a, why = api()
    local d = store()
    if not (a and d) then res.lines[1] = why or "no save data"; return res end
    -- trade leavers first: their bench is free for the next one
    local first, rest = {}, {}
    for _, r in ipairs(rows) do
        if r.changed and r.state ~= "hand" and r.state ~= "kept" and r.state ~= "free" then
            if r.now and not BASE_JOB[r.now] then first[#first + 1] = r else rest[#rest + 1] = r end
        end
    end
    for _, r in ipairs(rest) do first[#first + 1] = r end
    -- a leaver's bench goes to whoever takes up that trade in this apply: NPC Crew keeps it on the leaver
    -- (brain.workstation), so it is handed over with NPC Crew's own takeover, Production.ReleaseBench(x, y, z, keepId)
    -- (BanditsNPCProduction.lua:5857, the Job tab's "Take it over?" yes; keepId = the one receiving it)
    local freed = {}
    local function handOver(r)
        local list = freed[r.job]
        if BASE_JOB[r.job] or not (list and list[1]) or not isFn(a.P, "ReleaseBench") then return end
        local z = findLive(a, r.uid)
        local keep = nil
        if z then pcall(function() keep = BanditUtils.GetCharacterID(z) end) end
        if keep == nil then return end
        local ws = table.remove(list, 1)
        local ok, err = pcall(a.P.ReleaseBench, ws.x, ws.y, ws.z, keep)
        if not ok then print(LOG .. "bench hand-over error: " .. tostring(err)) end
    end
    quietHalos(function()
        for _, r in ipairs(first) do
            if r.state == "ok" then handOver(r) end
            local ok, text = applyRow(a, d, player, r)
            if ok == true and r.now and not BASE_JOB[r.now] then
                local _, b = findLive(a, r.uid)
                local ws = b and b.workstation
                if type(ws) == "table" and ws.x and ws.y then
                    freed[r.now] = freed[r.now] or {}
                    local l = freed[r.now]
                    l[#l + 1] = { x = ws.x, y = ws.y, z = ws.z or 0 }
                end
            end
            local line = r.name .. ": " .. tostring(text)
            if ok == true then res.moved[#res.moved + 1] = r
            elseif ok == nil then res.waiting[#res.waiting + 1] = r
            else res.failed[#res.failed + 1] = r end
            r.result = text
            res.lines[#res.lines + 1] = line
            print(LOG .. (tag and (tag .. ": ") or "") .. line .. ((ok == true and r.why) and (" (" .. r.why .. ")") or ""))
        end
    end)
    M.forget()
    return res
end

local function names(list, n)
    local parts = {}
    for i = 1, math.min(#list, n) do parts[i] = firstName(list[i].name) .. " " .. (list[i].jobWord or "") end
    local s = table.concat(parts, ", ")
    if #list > n then s = s .. " +" .. (#list - n) .. " more" end
    return s
end

function M.apply(player, plan)
    if mpClient() then return { moved = {}, waiting = {}, failed = {}, lines = { "single player only" } } end
    plan = plan or M.plan(player)
    if not (type(plan) == "table" and plan.ok) then
        halo(player, "Best jobs: " .. tostring(plan and plan.why or "no plan"), false)
        return { moved = {}, waiting = {}, failed = {}, lines = { tostring(plan and plan.why or "no plan") } }
    end
    local res = applyRows(player, plan.rows)
    local msg
    if #res.moved > 0 then msg = "Best jobs: " .. names(res.moved, 3)
    elseif #res.waiting > 0 then msg = "Best jobs: nothing moved now"
    elseif #res.failed > 0 then msg = "Best jobs: nothing moved"
    else msg = "Best jobs: everyone is already on their best job" end
    if #res.waiting > 0 then msg = msg .. "; " .. #res.waiting .. " start later" end
    if #res.failed > 0 then msg = msg .. "; " .. #res.failed .. " refused" end
    halo(player, msg, #res.moved > 0 or (#res.failed == 0))
    res.msg = msg
    -- the next look sees our own changes as ours
    local a = api()
    if a then pcall(function() look((gather(a))) end) end
    return res
end

-- ---------- pending: tried each game hour ----------
local function retryPending(player)
    local d = store()
    if not (d and hasAny(d.pending)) then return end
    local a = api()
    if not a then return end
    local day = today()
    local list, bases = gather(a)
    local byUid = {}
    for _, m in ipairs(list) do byUid[m.uid] = m end
    local keys = {}
    for uid in pairs(d.pending) do keys[#keys + 1] = uid end
    local pass = { used = {}, taken = takenTiles(list), entries = {} }
    local done = {}
    quietHalos(function()
        for _, uid in ipairs(keys) do
            local p = d.pending[uid]
            local m = byUid[uid]
            if type(p) ~= "table" or not m or d.hand[uid] or m.kept
                    or (day and tonumber(p.day) and day - p.day > CFG.PENDING_DAYS) or m.cur == p.job then
                d.pending[uid] = nil
            elseif m.z and m.atBase and m.sk == p.sk and not m.unwell and not m.busy then
                local ctx = { pass = pass, player = player, site = m.site, sk = m.sk, wantCook = true, open = {} }
                local ready = false
                if BASE_JOB[p.job] then
                    local fn = a.J.OPEN[p.job]
                    if type(fn) == "function" then
                        local ok, yes = pcall(fn, a, ctx)
                        ready = ok and yes == true
                    end
                else
                    local own = m.cur == p.job
                    if not own then
                        local ok, bench = pcall(a.J.pickBench, a, ctx, p.job, nil)
                        own = ok and bench ~= nil
                    end
                    ready = own
                end
                if ready then
                    local ok, yes = pcall(a.J.assignOne, player, m.z, p.job)
                    if ok and yes == true then
                        d.pending[uid], d.ours[uid] = nil, p.job
                        done[#done + 1] = { name = m.name, jobWord = ROLE[p.job] or p.job }
                        print(LOG .. m.name .. ": " .. nowWord(m) .. " -> " .. (ROLE[p.job] or p.job) .. " (planned, now it can start)")
                    end
                end
            end
        end
    end)
    if #done > 0 then halo(player, "Best jobs: " .. names(done, 3), true) end
end
M.retryPending = retryPending

-- ---------- the morning re-plan: at most one move a day ----------
function M.morning(player)
    local plan = M.plan(player)
    if not plan.ok then return nil end
    local best = nil
    for _, r in ipairs(plan.rows) do
        if r.changed and r.ready and r.state == "ok" and r.clear and not r.swap then
            if not best or (r.tier or 9) < (best.tier or 9) or ((r.tier or 9) == (best.tier or 9) and (r.gain or 0) > (best.gain or 0)) then
                best = r
            end
        end
    end
    if not best then
        print(LOG .. "morning re-plan: nobody needs to move")
        return nil
    end
    local res = applyRows(player, { best }, "morning")
    if #res.moved > 0 then
        halo(player, "Best jobs: " .. firstName(best.name) .. " -> " .. best.jobWord .. " (" .. tostring(best.why) .. ")", true)
    end
    local a = api()
    if a then pcall(function() look((gather(a))) end) end
    return best, res
end

-- once a game hour: the look (who set a job by hand), the pending tries, the morning re-plan once a day
function M.hourly()
    if mpClient() then return end
    install()
    local a = api()
    if not a then return end
    local player = getPlayer()
    look((gather(a)))
    retryPending(player)
    local d = store()
    local day, t = today()
    if d and day and t and M.morningOn() and d.lastMorning ~= day and t >= CFG.MORNING_HOUR and t < CFG.MORNING_HOUR + 6 then
        d.lastMorning = day
        M.morning(player)
    end
end

function M.status()
    local d = store() or {}
    return { ready = api() ~= nil, morning = M.morningOn(), pending = countOf(d.pending), hand = countOf(d.hand),
             lastMorning = d.lastMorning, open = PW.instance ~= nil }
end

-- ---------- the preview window ----------

local function textKey()
    local E = EmpireCrewEconomy
    local cfg = type(E) == "table" and E.UICFG or nil
    if type(cfg) == "table" and not PW.textRead then
        PW.textRead = true
        pcall(function()
            local t = E.state().uiText
            if t == "Small" or t == "Medium" or t == "Large" then cfg.TEXT = t end
        end)
    end
    return type(cfg) == "table" and cfg.TEXT or "Small"
end

local function buildUI()
    if PW.Window then return true end
    local E = EmpireCrewEconomy
    local UI = type(E) == "table" and E.UI or nil
    if not (isFn(UI, "build") and ISCollapsableWindow and ISButton) then return false end
    if not UI.build() then return false end
    if not UI.Panel then return false end
    local C, T, D = UI.C, UI.T, UI.D
    local clamp = UI.clamp
    -- cut at a word, not in the middle of one ("logs for charcoal and..."), else the kit's cut
    local function fitWords(f, s, w)
        if T.w(f, s) <= w then return s end
        local cut = s
        while true do
            local shorter = cut:match("^(.*%S)[%s,;]+%S+$")
            if not shorter then break end
            cut = shorter
            if T.w(f, cut .. "...") <= w then return cut .. "..." end
        end
        return T.fit(f, s, w)
    end
    local ok, err = pcall(function()
        -- the summary: crew and changes, food
        local Hd = UI.Panel:derive("EmpireCrewPlannerHead")
        function Hd:build()
            self:begin()
            local win, m = self.win, self.win.m
            local plan = win.plan or {}
            local l1, l1s
            local nt = #(plan.todo or {})
            if not plan.ok then l1 = tostring(plan.why or "No plan yet")
            else
                local ch = plan.changes == 0 and "everyone is on their best job"
                    or (plan.changes .. (plan.changes == 1 and " change" or " changes"))
                l1 = (plan.crew or 0) .. " crew: " .. ch
                l1s = ch
                if (plan.waiting or 0) > 0 then
                    l1 = l1 .. ", " .. plan.waiting .. " wait for you"
                    l1s = l1s .. ", " .. plan.waiting .. " wait"
                end
                if nt > 0 then
                    local td = nt .. (nt == 1 and " to-do" or " to-dos")
                    l1 = l1 .. " (" .. td .. " below)"
                    l1s = l1s .. ", " .. td
                end
            end
            if l1s and T.w(m.H, l1) > self.width then l1 = l1s end
            self:text(T.fit(m.H, l1, self.width), 0, 0, plan.ok and C.white or C.bad, m.H)
            local food = plan.food or {}
            local l2 = food.text or ""
            if food.short and T.w(m.F, l2) > self.width then l2 = food.short end
            self:text(T.fit(m.F, l2, self.width), 0, m.hh + 2, C.dim, m.F)
            self:hit(0, 0, self.width, self.height, "head", nil,
                "Bottom-up: water and food first, then sorting, raw materials, then the ammo chain. Each job takes the"
                .. " crew member who fits it best; anyone levelled in a job keeps it unless the gain is clear."
                .. (nt > 0 and " Click: show the to-dos." or ""))
        end
        function Hd:onHit(h)
            local body = self.win.body
            if h.kind == "head" and body and body.todoAt then
                body.first = clamp(body.todoAt, 1, body.lastFirst or 1)
                body:build()
            end
        end
        PW.Head = Hd

        -- the list: bases, member rows, the to-dos, who is missing
        local Bd = UI.Panel:derive("EmpireCrewPlannerBody")
        function Bd:items(w)
            local win, m = self.win, self.win.m
            local plan = win.plan or {}
            local items = {}
            local rowH = 2 * m.fh + 2 * m.bp + 2
            local nameCol = 0
            for _, b in ipairs(plan.bases or {}) do
                for _, r in ipairs(b.rows) do nameCol = math.max(nameCol, T.w(m.F, r.name)) end
            end
            nameCol = math.min(nameCol, floor((w - 2 * m.pad) * 0.4))
            self.nameCol = nameCol
            if not plan.ok or #(plan.bases or {}) == 0 then
                local msg = plan.ok and "No crew in a crew base." or tostring(plan.why or "")
                local lines = T.wrap(m.F, msg, w, 3)
                items[#items + 1] = { kind = "msg", lines = lines, h = #lines * m.fh }
                return items
            end
            for _, b in ipairs(plan.bases) do
                items[#items + 1] = { kind = "base", text = b.label .. ": " .. b.n .. " crew", h = m.hh + 2 }
                for _, r in ipairs(b.rows) do items[#items + 1] = { kind = "row", r = r, h = rowH } end
            end
            if #(plan.todo or {}) > 0 then
                items[#items + 1] = { kind = "head", text = "For you to do", h = m.hh + 2, todos = true }
                for i, t in ipairs(plan.todo) do
                    local bw = t.act and (T.w(m.F, "Open") + 2 * m.pad) or 0
                    local tx = m.bp + floor(m.fh * 0.6) + m.gap
                    local tw = w - tx - (bw > 0 and (bw + m.gap) or 0) - m.bp
                    local lines = T.wrap(m.F, i .. ". " .. t.text, tw, 6)
                    items[#items + 1] = { kind = "todo", t = t, idx = i, lines = lines, bw = bw, tx = tx,
                                          h = math.max(#lines * m.fh, bw > 0 and m.btnH or 0) + 2 * m.bp }
                end
            end
            if #(plan.short or {}) > 0 then
                local lines = T.wrap(m.F, "Not enough crew for: " .. table.concat(plan.short, ", "), w, 2)
                items[#items + 1] = { kind = "short", lines = lines, h = #lines * m.fh }
            end
            return items
        end
        -- the smallest first item from which the rest fits
        local function lastFirst(items, H, G)
            local y, f = 0, #items + 1
            for i = #items, 1, -1 do
                if y + items[i].h > H then break end
                y, f = y + items[i].h + G, i
            end
            return math.max(1, math.min(f, #items))
        end
        function Bd:build()
            self:begin()
            local m = self.win.m
            local G = m.gap
            local W, H = self.width, self.height
            local items = self:items(W)
            local cw = W
            if lastFirst(items, H, G) > 1 then
                cw = W - m.sb - G
                items = self:items(cw)
            end
            local total = #items
            local lf = lastFirst(items, H, G)
            self.lastFirst, self.total = lf, total
            self.todoAt = nil
            for i, it in ipairs(items) do if it.todos then self.todoAt = i end end
            self.first = clamp(self.first or 1, 1, lf)
            -- the last item shown from `first` in a height (a heading with none of its lines under it waits)
            local function lastShown(Hh)
                local y, last = 0, self.first - 1
                for i = self.first, total do
                    local it, nx = items[i], items[i + 1]
                    if y + it.h > Hh then break end
                    if (it.kind == "head" or it.kind == "base") and nx and y + it.h + G + nx.h > Hh then break end
                    y, last = y + it.h + G, i
                end
                return last
            end
            -- the to-dos further down: one line at the bottom says so (a click shows them)
            local peek = self.todoAt ~= nil and self.first <= self.todoAt and lastShown(H) < self.todoAt
            if peek then
                H = H - m.fh - G
                local nt = 0
                for _, it in ipairs(items) do if it.kind == "todo" then nt = nt + 1 end end
                local s = fitWords(m.F, "More below: " .. nt .. (nt == 1 and " thing" or " things") .. " for you to do (click to show)", cw)
                self:text(s, 0, self.height - m.fh, C.warn, m.F)
                self:hit(0, self.height - m.fh, math.min(cw, T.w(m.F, s)), m.fh, "todos", nil, "Shows the to-dos.")
            end
            local y, shown = 0, 0
            for i = self.first, total do
                local it = items[i]
                if y + it.h > H then break end
                -- a heading with none of its lines under it waits for the next scroll
                local nx = items[i + 1]
                if (it.kind == "head" or it.kind == "base") and nx and y + it.h + G + nx.h > H then break end
                self:item(it, y, cw)
                y, shown = y + it.h + G, shown + 1
            end
            self.fit = shown
            if total > shown then D.scrollbar(self, W - m.sb, 0, m.sb, H, self.first, shown, total, "scroll") end
        end
        function Bd:item(it, y, w)
            local m = self.win.m
            local G, bp = m.gap, m.bp
            if it.kind == "msg" or it.kind == "short" then
                for i, l in ipairs(it.lines) do self:text(l, 0, y + (i - 1) * m.fh, it.kind == "msg" and C.dim or C.info, m.F) end
            elseif it.kind == "base" or it.kind == "head" then
                self:text(T.fit(m.H, it.text, w), 0, y, it.kind == "head" and C.warn or C.text, m.H)
                self:fill(0, y + m.hh, w, 1, C.line, 0.8)
            elseif it.kind == "row" then
                local r = it.r
                self:fill(0, y, w, it.h, r.changed and C.cardSel or C.card, 0.95)
                self:line(0, y, w, it.h, r.changed and C.selLine or C.line, r.changed and 0.9 or 0.5)
                local px = bp + 2
                local ty = y + bp + 1
                local nameW = math.min(T.w(m.F, r.name), self.nameCol or 0)
                self:text(T.fit(m.F, r.name, nameW), px, ty, C.white, m.F)
                local jx = px + (self.nameCol or 0) + 2 * G
                local avail = w - jx - px
                if r.changed and avail > 0 then
                    local aw = m.fh
                    local half = floor((avail - aw - 2 * G) / 2)
                    local pw = T.w(m.F, r.jobWord)
                    local nw = math.min(T.w(m.F, r.nowWord), math.max(half, avail - aw - 2 * G - pw))
                    local ns = T.fit(m.F, r.nowWord, nw)
                    self:text(ns, jx, ty, C.dim, m.F)
                    local ax = jx + T.w(m.F, ns) + G
                    D.arrow(self, ax, ty, aw, m.fh, C.ok)
                    local plx = ax + aw + G
                    self:text(T.fit(m.F, r.jobWord, w - px - plx), plx, ty, C.ok, m.F)
                elseif avail > 0 then
                    self:text(T.fit(m.F, r.jobWord, avail), jx, ty, C.text, m.F)
                end
                local ly = ty + m.fh
                local lx = px
                local inner = w - 2 * px
                if r.note then
                    local col = (r.state == "waits" and C.warn) or ((r.state == "away" or r.state == "unwell") and C.info) or C.faint
                    local ns = T.fit(m.F, r.note .. ".", inner)
                    self:text(ns, lx, ly, col, m.F)
                    lx = lx + T.w(m.F, ns) + G
                end
                if r.why and r.why ~= "" and w - px - lx > 0 then
                    self:text(fitWords(m.F, r.why, w - px - lx), lx, ly, C.dim, m.F)
                end
                local tip = r.name .. ": " .. tostring(r.nowWord) .. (r.changed and (" -> " .. tostring(r.jobWord)) or ", stays")
                    .. ". " .. tostring(r.why or "") .. (r.note and (". " .. cap1(r.note)) or "") .. ". "
                    .. (((r.state == "kept") or not r.now) and ""
                        or ((r.state == "hand") and "Click: let the planner move them again." or "Click: keep them where they are (set by hand)."))
                self:hit(0, y, w, it.h, "row", r, tip)
            elseif it.kind == "todo" then
                local mk = floor(m.fh * 0.6)
                self:fill(bp, y + bp + floor((m.fh - mk) / 2), mk, mk, C.warn, 0.9)
                for i, l in ipairs(it.lines) do self:text(l, it.tx, y + bp + (i - 1) * m.fh, C.text, m.F) end
                if it.bw > 0 then
                    local bx = w - it.bw - bp
                    local by = y + bp
                    self:fill(bx, by, it.bw, m.btnH, C.tab, 0.95)
                    self:line(bx, by, it.bw, m.btnH, C.line, 0.9)
                    self:text("Open", bx + floor((it.bw - T.w(m.F, "Open")) / 2), by + floor((m.btnH - m.fh) / 2), C.white, m.F)
                    self:hit(bx, by, it.bw, m.btnH, "act", it.t, "Opens NPC Crew's tool for this.")
                end
            end
        end
        function Bd:onHit(h, x, y)
            local win = self.win
            if h.kind == "row" then
                local r = h.data
                if r.state == "kept" or not r.now then return end
                M.setHand(r.uid, r.state ~= "hand", r.now)
                win:refresh(true)
            elseif h.kind == "act" then
                local act = h.data and h.data.act
                local p = win:player()
                local fn = type(act) == "function" and act or (type(act) == "table" and (act.fn or act.run or act.open)) or nil
                if fn then
                    local ok, e = pcall(fn, p)
                    if not ok then print(LOG .. "open tool error: " .. tostring(e)) end
                end
            elseif h.kind == "todos" then
                self.first = clamp(self.todoAt or 1, 1, self.lastFirst or 1)
                self:build()
            elseif h.kind == "scroll" then
                local d = h.data
                if y < d.ty then self.first = clamp((self.first or 1) - math.max(1, (self.fit or 1) - 1), 1, self.lastFirst or 1)
                elseif y > d.ty + d.th then self.first = clamp((self.first or 1) + math.max(1, (self.fit or 1) - 1), 1, self.lastFirst or 1) end
                self:build()
            end
        end
        function Bd:onWheel(dir)
            self.first = clamp((self.first or 1) + dir, 1, self.lastFirst or 1)
            self:build()
        end
        PW.Body = Bd

        -- the message line above the buttons
        local Ft = UI.Panel:derive("EmpireCrewPlannerFoot")
        function Ft:build()
            self:begin()
            local win, m = self.win, self.win.m
            local msg, col = win.msg, win.msgOk and C.ok or C.bad
            if not msg then
                msg, col = "Apply moves the changed rows now. Waiting rows start on their own.", C.faint
            end
            local lines = T.wrap(m.F, msg, self.width, math.max(1, floor(self.height / m.fh)))
            for i, l in ipairs(lines) do self:text(l, 0, (i - 1) * m.fh, col, m.F) end
        end
        PW.Foot = Ft

        local Win = ISCollapsableWindow:derive("EmpireCrewPlannerUI")
        function Win:new(x, y, w, h, pn)
            local o = ISCollapsableWindow.new(self, x, y, w, h)
            o.playerNum = pn or 0
            o.title = "Best jobs"
            o.minimumWidth, o.minimumHeight = CFG.MIN_W, CFG.MIN_H
            o:setResizable(true)
            return o
        end
        function Win:player()
            local p = nil
            pcall(function() p = getSpecificPlayer(self.playerNum or 0) end)
            return p
        end
        function Win:createChildren()
            ISCollapsableWindow.createChildren(self)
            self.m = UI.metrics(textKey())
            local function add(el) el:initialise(); self:addChild(el); return el end
            local function btn(title, fn, tip)
                local b = ISButton:new(0, 0, 10, 10, title, self, fn)
                b.font = self.m.F
                b.tooltip = tip
                b:initialise(); b:instantiate()
                self:addChild(b)
                return b
            end
            self.head = add(PW.Head:new(0, 0, 10, 10, self))
            self.body = add(PW.Body:new(0, 0, 10, 10, self))
            self.foot = add(PW.Foot:new(0, 0, 10, 10, self))
            self.morningBtn = btn("Re-plan every morning: ON", Win.onMorning,
                "Each morning at 6:00 the plan is made again and at most one crew member moves, only for a clear gain."
                .. " Nobody set by hand is moved.")
            self.applyBtn = btn("Apply", Win.onApply, "Move the changed rows now.")
            self.cancelBtn = btn("Cancel", Win.onCancel, "Close without changing anything.")
            self:layout()
            self:refresh(true)
        end
        function Win:morningTitle(long)
            local on = M.morningOn()
            if long then return on and "Re-plan every morning: ON" or "Re-plan every morning: OFF" end
            return on and "Each morning: ON" or "Each morning: OFF"
        end
        function Win:layout()
            local m = self.m
            local P, G = m.pad, m.gap
            local W, H = self.width, self.height
            local th = self:titleBarHeight()
            local rh = 0
            pcall(function() if self.resizable then rh = self:resizeWidgetHeight() end end)
            -- the buttons: long words in the body font, else short words, else one size down
            local small = T.font(UI.DOWN[m.key])
            local f, long, mw, aw, cw
            for _, tr in ipairs({ { m.F, true }, { m.F, false }, { small, true }, { small, false } }) do
                f, long = tr[1], tr[2]
                mw = math.max(T.w(f, self:morningTitle(long)), T.w(f, long and "Re-plan every morning: OFF" or "Each morning: OFF")) + 2 * P
                aw = T.w(f, "Apply") + 4 * P
                cw = T.w(f, "Cancel") + 2 * P
                if mw + aw + cw + 3 * G <= W - 2 * P then break end
            end
            self.btnFont, self.btnLong = f, long
            local bh = T.h(f) + 2 * m.bp + 2
            local by = H - rh - P - bh
            for _, b in ipairs({ self.morningBtn, self.applyBtn, self.cancelBtn }) do b.font = f end
            self.morningBtn:setTitle(self:morningTitle(long))
            local c = M.morningOn() and C.on or C.off
            self.morningBtn.backgroundColor = { r = c[1], g = c[2], b = c[3], a = 0.9 }
            UI.set(self.morningBtn, P, by, mw, bh)
            UI.set(self.cancelBtn, W - P - cw, by, cw, bh)
            UI.set(self.applyBtn, W - P - cw - G - aw, by, aw, bh)
            local fh = 2 * m.fh
            local fy = by - 2 * G - fh
            UI.set(self.foot, P, fy, W - 2 * P, fh)
            local hy = th + G
            local hh = m.hh + 2 + m.fh
            UI.set(self.head, P, hy, W - 2 * P, hh)
            local yb = hy + hh + G
            UI.set(self.body, P, yb, W - 2 * P, math.max(m.fh, fy - G - yb))
            self.laidW, self.laidH = W, H
        end
        function Win:rebuild()
            self.head:build(); self.body:build(); self.foot:build()
        end
        function Win:refresh(force)
            if not force and nowMs() - (self.lastMs or 0) < CFG.REPLAN_MS and nowMs() >= (self.lastMs or 0) then return end
            self.lastMs = nowMs()
            local ok, plan = pcall(M.plan, self:player())
            if ok then self.plan = plan
            else
                print(LOG .. "plan error: " .. tostring(plan))
                self.plan = { ok = false, why = "the plan failed (see the console)", bases = {}, rows = {}, todo = {}, short = {} }
            end
            self:rebuild()
        end
        function Win:prerender()
            ISCollapsableWindow.prerender(self)
            if self.m and (self.laidW ~= self.width or self.laidH ~= self.height) then
                self:layout()
                self:rebuild()
            end
        end
        function Win:update()
            ISCollapsableWindow.update(self)
            if self.closed then return end
            local ok, e = pcall(self.refresh, self, false)
            if not ok and not PW.err then PW.err = true; print(LOG .. "refresh error: " .. tostring(e)) end
        end
        function Win:onMorning()
            M.setMorning(not M.morningOn())
            self:layout()
            self:rebuild()
        end
        function Win:onApply()
            local res = M.apply(self:player(), self.plan)
            local moved, waiting, failed = #res.moved, #res.waiting, #res.failed
            local parts = {}
            for _, r in ipairs(res.moved) do parts[#parts + 1] = firstName(r.name) .. " -> " .. r.jobWord end
            local msg = (moved > 0) and ("Moved: " .. table.concat(parts, ", ") .. ".") or "Nobody moved now."
            if waiting > 0 then msg = msg .. " " .. waiting .. " start later by themselves." end
            for _, r in ipairs(res.failed) do msg = msg .. " " .. firstName(r.name) .. ": " .. tostring(r.result) .. "." end
            self.msg, self.msgOk = msg, failed == 0
            self:refresh(true)
        end
        function Win:onCancel() self:close() end
        function Win:close()
            self.closed = true
            PW.last = { x = self.x, y = self.y, w = self.width, h = self.height }
            self:setVisible(false)
            self:removeFromUIManager()
            if PW.instance == self then PW.instance = nil end
        end
        PW.Window = Win
    end)
    if not ok then
        print(LOG .. "could not build the window: " .. tostring(err))
        PW.Window = nil
        return false
    end
    return true
end

-- opens the preview. True when it opened.
function M.open(player)
    if mpClient() then halo(player, "Best jobs work in single player only", false); return false end
    install()
    if not buildUI() then
        print(LOG .. "the window needs the Crew economy window (78) loaded")
        halo(player, "Best jobs: the Crew economy window isn't loaded", false)
        return false
    end
    if PW.instance then pcall(function() PW.instance:close() end) end
    local pn = 0
    pcall(function() pn = player:getPlayerNum() or 0 end)
    local sw, sh, sx, sy = 1280, 800, 0, 0
    pcall(function()
        sw, sh = getPlayerScreenWidth(pn), getPlayerScreenHeight(pn)
        sx, sy = getPlayerScreenLeft(pn), getPlayerScreenTop(pn)
    end)
    local last = PW.last
    local function clamp(v, lo, hi) if v < lo then return lo end if v > hi then return hi end return v end
    local w = last and last.w or floor(sw * CFG.SHARE_W)
    local h = last and last.h or floor(sh * CFG.SHARE_H)
    w = math.min(clamp(w, CFG.MIN_W, CFG.MAX_W), math.max(CFG.MIN_W, sw))
    h = math.min(clamp(h, CFG.MIN_H, CFG.MAX_H), math.max(CFG.MIN_H, sh))
    local ok, err = pcall(function()
        local win = PW.Window:new(0, 0, w, h, pn)
        win:initialise()
        win:addToUIManager()
        local x = last and last.x or (sx + math.max(0, (sw - w) / 2))
        local y = last and last.y or (sy + math.max(10, (sh - h) / 2))
        win:setX(clamp(x, sx, math.max(sx, sx + sw - w)))
        win:setY(clamp(y, sy, math.max(sy, sy + sh - h)))
        win:bringToTop()
        PW.instance = win
    end)
    if not ok then
        print(LOG .. "could not open the window: " .. tostring(err))
        return false
    end
    return true
end

-- ---------- hooks ----------
install()
if type(Events) == "table" and type(Events.EveryHours) == "table" and type(Events.EveryHours.Add) == "function" then
    Events.EveryHours.Add(function()
        local ok, err = pcall(M.hourly)
        if not ok then print(LOG .. "hourly error: " .. tostring(err)) end
    end)
end

print("[EmpireQoL] Best jobs loaded: EmpireCrewPlanner.open(player) plans every crew member's job bottom-up"
    .. " (water, food, sorting, raw materials, ammo chain); re-plans each morning")
