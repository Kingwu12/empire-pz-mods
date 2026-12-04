-- Empire QoL - Crew auto jobs (30 Nov 2026): one click (and then every in-game hour) puts every idle crew member at a
-- crew base on the best job that base can run right now. Built on the NPC Crew mod (Bandits).
-- King: "just the whole crew UI of the original thing is so complicated maybe its just me first time seeing it... but idk
--        how to give jobs and shit i want everything to be as auto as possible not me hand feeding everything"
-- King: "for the jobs i realised its just what they can produce..."
-- King (30 Nov, night): "it looks like theres the can produce tab... but basically they just becomes workshops of work
--        station? but i want to make them more alive no? they already auto consumme things make them useful?"
--
-- WHAT IT DOES (EmpireQoL_CrewAutoJobs, single player):
--   Every loaded crew member standing in a crew base area with no job (following you, relaxing, or staying) gets one.
--   Nobody is ever taken off a job (except a trade worker with nothing to make, TRADE WORKERS below), and crew on a
--   shift plan, eating or sleeping, knocked down, in a car or mid hand-over are left alone. Per member, in this order:
--   1. HER OWN TRADE, when a bench for it stands in that base and nobody else has it (a built crew bench, a bench you
--      set, or for a cook any stove, fireplace or barbecue): Production.AssignStationAt (NPC Crew's "Select" on the Job
--      tab, with its crate-placing cursor held back), Production.EnsureCrate (her bench's own container or the nearest
--      free storage box), and when her standing order is empty up to DEFAULT_LINES lines her bench's tier can make
--      (one per product, "keep N in stock" = STOCK_BATCHES batches, STOCK_BATCHES_FOOD for food and medicine lines;
--      a reloader takes the calibres your crew's guns, your own guns and the guns in base storage fire first), then
--      Production.SetAuto (she starts working).
--   2. A BASE JOB, each one filled once before any gets a second worker: sorter (one per base, only
--      with a collection crate and storage boxes), farmer (fields with a crop picked), animal keeper (animal zones),
--      fisher (a fishing zone), forester (a forest or clearing zone), water carrier (a water list). For each job the
--      free member with the best matching skill goes (hauling, farming, animal care, fishing, strength, fitness),
--      at most MAX_PER_JOB per job (MAX_SORTERS sorters). Each goes through NPC Crew's own order door:
--      Interact.OrderHaul, OrderFarm(all fields), OrderLivestock(all zones), OrderFish, ForestAssign + SetOrder
--      NPCForest, WaterAssign + OrderWater. A refusal is reported and the next member or job is tried.
--   Members with nothing possible keep doing what they do; the console says what would give them work ("build a
--   reloading bench", "draw a fishing zone"). One summary halo per click, one console line per member.
--   AUTOMATIC MODE (on by default, EmpireCrewJobs.setAuto / isAuto, saved in the save's ModData): every in-game hour,
--   crew relaxing or staying at a base get the same treatment. Followers are never touched by it. Use Best jobs' pin
--   when a specific member must stay on their current assignment; "Stay here" is no longer a hidden permanent job lock.
--   PRODUCTIVE RESERVE (2 Dec 2026): a fit member still without useful production after that pass becomes Base reserve
--   through NPC Crew's NPCGuard order and stands watch at the base. This is not an invented resource job: hunting and
--   scrap are one-worker workshop trades, while a city loot run needs an armed crew, a marked area and a loading zone.
--   Reserve guards re-enter this assignment pool every pass, so a real food, forest, field, animal, water or bench need
--   takes them immediately. A guard King set by hand is never reserve and is never touched. 81 gives reserve guards the
--   normal night plan and bed; the fallback therefore means useful security between jobs, not a sleepless permanent lock.
--   TRADE WORKERS (30 Nov 2026, night; every pass, click and hourly): every crew member at a base on her standing order
--   (NPCWork, Auto on, lines, an ingredient crate) first gets her crate restocked from base storage (69_CrewRestock).
--   Then, when she is not mid-batch, delivering, eating or otherwise busy (the guards above) and NPC Crew's own
--   planner (Production.PickNext) says all her lines are met ("done") or she has no materials ("nomats"), she joins
--   the free crew of her base for a BASE JOB (step 2 only; her bench, crate and lines stay hers), but only one the base
--   is short of: a food job while food lasts under FOOD_WARN days, the forest while logs run short (JOBS STAY PUT
--   below). Work points spent for today or work days off: she stays at her bench. Who we moved is saved
--   (ModData EmpireCrewJobs.moved). Each pass, a member we moved who is still on that job and free gets her crate
--   restocked, and once PickNext finds a line to make, or the base is no longer short of what that job makes (food for
--   FOOD_PLENTY days, logs not short), Production.SetAuto puts her back at her bench. If the player
--   gives her another job, or she leaves her standing order, our claim on her ends: she is never moved back. Nobody
--   the player put on a job by hand is ever moved back, and a worker with no base job free stays at her bench.
--   JOBS STAY PUT (2 Dec 2026, King: "i dont like how jobs keeps switching... like fisher had so many people go into it...
--   even with 50 days of food left"): a job gets more people only when the base is short of what it makes. Crew with no
--   job get a food job (farm, animals, fish) while food lasts under FOOD_WARN days (80's line, "food lasts N days" from
--   76's books), only a first one on it while the days are not known yet, none from FOOD_WARN days: Best jobs (80)
--   sizes food from there. The console says "no job here needs more hands (food lasts 41 days)".
--   TOOLS (1 Dec 2026; every pass, and right after assignOne gives a base job, so also the Crew economy window and the
--   Best jobs planner): every loaded crew member of yours on a forester, fisher or farmer job, not in a car, goes through
--   69's EmpireCrewRestock.tools at the base of her job: no tool for it on her or in NPC Crew's own store -> one carried
--   from base storage into her bag, one console line "[EmpireCrewTools] name: tool from box at x,y".
--
-- DESIGN: work priorities (every colonist with nothing to do takes the most needed job they are best at, each job
--   staffed before any is doubled), and an unassigned settler walks to a free workstation and starts on it. Ours: one Empire menu button plus an hourly pass, NPC Crew's own
--   order doors for every change, a halo with the result and one console line per member.
-- PERFORMANCE: nothing runs per frame or per tick. One pass per click and one per game hour. A pass reads the crew list
--   once (Squad.Collect); per worker on a standing order one restock (69: base storage read once per base per pass,
--   only when someone is short) and one PickNext (what NPCWork itself asks every few seconds); the base tiles are read
--   only when someone needs a bench (one read per base per pass, MAX_SCAN tiles at most, only objects carrying mod data,
--   stoves only when a cook needs one); calibres from base storage are worked out only when a reloader needs lines.
-- UNVERIFIED in game: that holding back Production.BeginPlaceSupplyCrate during AssignStationAt leaves no cursor
--   behind; that IsoObject:hasModData() is cheap on every base tile; OrderFarm / OrderLivestock with "all" from code
--   (the Job tab buttons do the same); that a forester set by ForestAssign + SetOrder starts like the menu's; that
--   EveryHours fires on the client in single player; that OrderHaul / OrderFish / ... take a worker who still has her
--   bench, crate and Auto on, and that SetAuto(z, true) brings her back from them cleanly (the farm / fish assignment
--   stays on her brain as it does for any job change); the whole thing against NPC Crew 3.14.93.1 in a real save.

EmpireCrewJobs = EmpireCrewJobs or {}
local M = EmpireCrewJobs

local CFG = {
    MAX_PER_JOB   = 2,      -- crew on one base job (farm, animals, fish, forest, water) before it counts as full
    MAX_SORTERS   = 0,      -- sorters per base: none (1 Dec 2026, King: Empire Sort and hands off do it)
    DEFAULT_LINES = 3,      -- standing-order lines a new worker gets when her plan is empty
    STOCK_BATCHES = 4,      -- "keep in stock" target = this many batches of the line's output ...
    STOCK_BATCHES_FOOD = 8, -- ... this many for food and medicine (the crew eat and use them up, see FOOD_MED) ...
    STOCK_MIN     = 4,      -- ... but at least this ...
    STOCK_MAX     = 60,     -- ... and at most this
    MAX_SCAN      = 40000,  -- base tiles (width x depth x floors) read when looking for benches
    MAX_REFUSED   = 2,      -- NPC Crew refusals of one job at one base before this pass stops offering it
    HALO_NAMES    = 3,      -- names in the summary halo before "+N more"
}
M.cfg = CFG

local LOG = "[EmpireQoL] Crew jobs: "
local STORE = "EmpireCrewJobs"

-- what she is doing (NPC Crew program, borrowed errands and meals resolved) -> our job key
local PROG_JOB = { NPCWork = "trade", NPCBoil = "trade", NPCHaul = "haul", NPCFarm = "farm", NPCLivestock = "livestock",
                   NPCFish = "fish", NPCForest = "forest", NPCWater = "water" }
local FREE_CLICK = { NPCCompanion = true, NPCRelax = true, NPCStay = true }   -- no job: follow, relax, stay
local FREE_AUTO  = { NPCRelax = true, NPCStay = true }                       -- the hourly pass: every idle body at base

local BENCH = { cooking = "cooking station", chemistry = "chemistry bench", mechanical = "mechanic's bench",
    electronics = "electronics bench", science = "science bench", farming = "farming bench",
    carpentry = "carpentry bench", tailoring = "tailoring bench", reloading = "reloading bench",
    smithing = "smithing bench", hunting = "hunting bench" }
local TRADE_WORD = { cooking = "cooking", chemistry = "medicine", mechanical = "mechanics", electronics = "electronics",
    science = "science", farming = "farm produce", carpentry = "carpentry", tailoring = "tailoring",
    reloading = "reloading", smithing = "smithing", hunting = "hunting" }

-- food and medicine lines (30 Nov 2026, night): every line of a cooking station or a medicine bench, plus the jerky,
-- pill, antibiotic and antiseptic lines of the hunting and science benches. The crew eat and use these up between
-- batches (NPC Crew's CrewConsumes), so their default target is STOCK_BATCHES_FOOD batches, not STOCK_BATCHES.
local FOOD_STATION = { cooking = true, chemistry = true }
local FOOD_OUTPUT = { ["Base.BeefJerky"] = true, ["Base.Pills"] = true, ["Base.Antibiotics"] = true,
                      ["Base.Disinfectant"] = true }

-- base jobs in order of preference (also the order a round fills them)
local JOBS = {
    { key = "haul",      word = "sorting",        skill = "hauling",    prog = "NPCHaul" },
    { key = "farm",      word = "farming",        skill = "farming",    prog = "NPCFarm" },
    { key = "livestock", word = "animal keeping", skill = "animalcare", prog = "NPCLivestock" },
    { key = "fish",      word = "fishing",        skill = "fishing",    prog = "NPCFish" },
    { key = "forest",    word = "forester",       skill = "strength",   prog = "NPCForest" },
    { key = "water",     word = "water carrying", skill = "fitness",    prog = "NPCWater" },
}
M.JOBS = JOBS

-- where a job holder works (NPC Crew's assignment fields)
local SITE_OF = {
    haul      = function(b) return b.haulSiteKey end,
    farm      = function(b) return type(b.farm) == "table" and b.farm.s or nil end,
    livestock = function(b) return type(b.livestock) == "table" and b.livestock.s or nil end,
    fish      = function(b) return b.fishSite end,
    forest    = function(b) return type(b.forester) == "table" and b.forester.s or nil end,
    water     = function(b) return type(b.wcarrier) == "table" and b.wcarrier.s or nil end,
}

-- ---------- small helpers ----------
local function say(player, msg, ok)
    if not player then return end
    pcall(function()
        local c = ok and HaloTextHelper.getColorGreen() or HaloTextHelper.getColorRed()
        HaloTextHelper.addTextWithArrow(player, msg, "[br/]", false, c)
    end)
end

local function isFn(t, k) return type(t) == "table" and type(t[k]) == "function" end

local function mpClient()
    local mp = false
    pcall(function() mp = isClient() == true end)
    return mp
end

local function hasAny(t)
    if type(t) ~= "table" then return false end
    for _ in pairs(t) do return true end
    return false
end

local function tileKey(x, y, z)
    return tostring(math.floor(x)) .. "," .. tostring(math.floor(y)) .. "," .. tostring(math.floor(z or 0))
end

-- console lines; the hourly pass says each "why not" once per session, not every hour
local told, toldN = {}, 0
local function note(line, auto)
    if auto then
        if told[line] then return end
        if toldN > 300 then told, toldN = {}, 0 end
        told[line], toldN = true, toldN + 1
    end
    print(LOG .. line)
end

-- ---------- settings (saved in the save's ModData) ----------
local function store()
    local d = nil
    pcall(function() d = ModData.getOrCreate(STORE) end)
    return type(d) == "table" and d or nil
end

function M.isAuto()
    local d = store()
    return not (d and d.auto == false)
end

function M.setAuto(on)
    on = on and true or false
    local d = store()
    if d then d.auto = on end
    print(LOG .. "automatic mode " .. (on and "on" or "off"))
    return on
end

function M.toggleAuto(player)
    local on = M.setAuto(not M.isAuto())
    say(player, on and "Crew auto jobs: on" or "Crew auto jobs: off", on)
    return on
end

-- trade workers WE moved off an idle bench onto a base job: moved[npcUid] = { prog = the job's program, sk = base }.
-- Only these are ever sent back to their bench; anyone the player moves by hand is never touched.
local function movedStore()
    local d = store()
    if not d then return nil end
    if type(d.moved) ~= "table" then d.moved = {} end
    return d.moved
end

local function uidOf(b)
    local u = type(b) == "table" and (b.npcUid or b.id) or nil
    return u ~= nil and tostring(u) or nil
end

-- Fit crew with no useful production left stand watch until demand opens. The mark distinguishes our temporary reserve
-- from a guard King deliberately posted: only the former may be borrowed by this pass or Best jobs.
local function reserveStore()
    local d = store()
    if not d then return nil end
    if type(d.reserve) ~= "table" then d.reserve = {} end
    return d.reserve
end

function M.isReserve(uid, prog)
    if uid == nil then return false end
    uid = tostring(uid)
    local r = reserveStore()
    if not r or type(r[uid]) ~= "table" then return false end
    if prog ~= nil and prog ~= "NPCGuard" then r[uid] = nil; return false end
    return true
end

local function clearReserve(uid)
    local r = uid ~= nil and reserveStore() or nil
    if r then r[tostring(uid)] = nil end
end

-- 82_CrewPresence calls this only for a real hand order. Our reserve order sets its `_ours` guard, so a hand-posted
-- guard always wins and immediately stops being borrowable.
function M.handOrder(uid)
    clearReserve(uid)
end

-- ---------- NPC Crew ----------
-- The NPC Crew calls every pass needs, or nil + why. Trades and each base job check their own calls when used.
local function jobApi()
    local B = BanditsNPC
    if type(B) ~= "table" then return nil, "NPC Crew isn't running" end
    local I, Q, Base, Z, R = B.Interact, B.Squad, B.Base, B.Zones, B.BeaconRegistry
    if not (isFn(I, "SetOrder") and isFn(Q, "Collect") and isFn(B, "MayCommand") and isFn(B, "AtBase")
            and isFn(Base, "Zone") and isFn(Z, "Contains") and isFn(R, "KeyFor") and isFn(BanditBrain, "Get")) then
        return nil, "NPC Crew's job orders aren't available"
    end
    return { B = B, I = I, Q = Q, Base = Base, Z = Z, R = R, P = B.Production, Sk = B.Skills, S = B.Schedule }
end

function M.ready() return jobApi() ~= nil end

local function liveBrain(e)
    local b = nil
    if e.zombie then pcall(function() b = BanditBrain.Get(e.zombie) end) end
    if type(b) ~= "table" then b = e.brain end
    return type(b) == "table" and b or nil
end

local function progOf(z)
    local name = nil
    pcall(function()
        local b = BanditBrain.Get(z)
        name = b and type(b.program) == "table" and b.program.name or nil
    end)
    return name
end

-- the program she really holds: a meal or a knock-down resolves to the job she goes back to, a borrowed errand
-- (auto-refill using the sorter program) to what she was doing before (NPC Crew's HoldsPost / ResolvedProgram)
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

-- nil when she may be given a job now, else why not
local function busyWhy(a, z, brain)
    local why = nil
    local ok = pcall(function()
        if not a.B.MayCommand(z) then why = "not yours to command"; return end
        if isFn(EmpireCrewSleep, "bedtime") then why = EmpireCrewSleep.bedtime(z, brain); if why then return end end
        if isFn(a.S, "IsOn") and a.S.IsOn(z) then why = "on a shift plan"; return end
        local raw = type(brain.program) == "table" and brain.program.name or nil
        local T = a.B.TRANSIENT_PROGRAMS
        if brain.downed or (raw and type(T) == "table" and T[raw]) then why = "busy (eating, resting or hurt)"; return end
        local Rt = a.B.Routine
        if isFn(Rt, "MidJob") and Rt.MidJob(brain) then why = "in the middle of something"; return end
        if z:getVehicle() then why = "in a vehicle"; return end
        if isFn(a.I, "HandoverBusy") and a.I.HandoverBusy(z, brain) then why = "busy with a hand-over"; return end
    end)
    if not ok then why = "could not read the worker's state" end
    return why
end

-- the crew base she stands in (NPC Crew's own "at base" answer) and its key, or nil
local function baseOf(a, z)
    local site, at = nil, false
    pcall(function() site, at = a.B.AtBase(z) end)
    if not (at and type(site) == "table" and site.x and site.y) then return nil end
    local sk = nil
    pcall(function() sk = a.R.KeyFor(site.x, site.y, site.z or 0) end)
    if type(sk) ~= "string" then return nil end
    return site, sk
end

local function inBase(a, site, p)
    local ok = false
    pcall(function()
        local zone = a.Base.Zone(site)
        ok = zone ~= nil and a.Z.Contains(zone, p.x + 0.5, p.y + 0.5, p.z or 0) == true
    end)
    return ok
end

local function skillOf(a, b, key)
    local v = 0
    if isFn(a.Sk, "Level") then pcall(function() v = tonumber(a.Sk.Level(b, key)) or 0 end) end
    return v
end

-- who already holds which base job: per[siteKey][job], plus any[job] for a holder whose base is not recorded
local function holders(a, entries)
    local per, any = {}, {}
    for i = 1, #entries do
        local b = liveBrain(entries[i])
        local job = b and PROG_JOB[jobName(a, b) or ""] or nil
        if job and job ~= "trade" then
            local sk = SITE_OF[job](b)
            if type(sk) == "string" then
                per[sk] = per[sk] or {}
                per[sk][job] = (per[sk][job] or 0) + 1
            else
                any[job] = (any[job] or 0) + 1
            end
        end
    end
    return { per = per, any = any }
end

local function heldBy(h, sk, job) return ((h.per[sk] or {})[job] or 0) + (h.any[job] or 0) end

local function addHolder(h, sk, job)
    h.per[sk] = h.per[sk] or {}
    h.per[sk][job] = (h.per[sk][job] or 0) + 1
end

-- every bench tile a crew member (here or away) already has: t[tile] = { live = true } for the trade she is on now,
-- or { who = name } when it is only a PARKED trade's bench (brain.tradeSlots: a trade she is not on). 1 Dec 2026, King:
-- "when i give crew jobs it says no bench found but i literally have all the job stations at the base" -- Lucy, a cook,
-- still held the mechanic's bench and the chemistry bench through trades she had once been put on, so Luca the mechanic
-- found "every mechanic's bench here is taken". A parked claim is now taken over (NPC Crew's own takeover, ReleaseBench)
-- when no bench of the type is free; a bench someone works right now never is.
local function takenTiles(entries)
    local t = {}
    local function mark(ws, live, who)
        if not (type(ws) == "table" and ws.x and ws.y) then return end
        local k = tileKey(ws.x, ws.y, ws.z)
        if live then t[k] = { live = true }
        elseif not t[k] then t[k] = { who = who } end
    end
    for i = 1, #entries do
        local b = liveBrain(entries[i])
        if b then
            local who = b.fullname or entries[i].name or "?"
            mark(b.workstation, true, who)
            if type(b.tradeSlots) == "table" then
                for _, s in pairs(b.tradeSlots) do if type(s) == "table" then mark(s.workstation, false, who) end end
            end
        end
    end
    return t
end

-- ---------- benches in a base ----------
local COOKERS = { "IsoStove", "IsoFireplace", "IsoBarbecue" }

local function isCooker(o)
    for i = 1, #COOKERS do if instanceof(o, COOKERS[i]) then return true end end
    return false
end

local function validStation(a, o, st)
    if not isFn(a.P, "IsValidStationObject") then return true end
    local ok, v = pcall(a.P.IsValidStationObject, o, st)
    return ok and v == true
end

-- one square: crew benches (tagged npcWorkstation by NPC Crew's build or its "Select"), stoves when a cook needs one
local function scanSquare(a, sq, x, y, z, wantCook, found)
    local objs = sq:getObjects()
    for i = 0, objs:size() - 1 do
        local o = objs:get(i)
        local st, tier, gid, primary = nil, 1, nil, false
        if o:hasModData() then
            local md = o:getModData()
            if type(md.npcWorkstation) == "string" then
                st, tier = md.npcWorkstation, tonumber(md.npcWorkstationTier) or 1
                gid, primary = md.npcWorkstationGroup, md.npcWorkstationPrimary == true
            end
        end
        if not st and wantCook and isCooker(o) then st = "cooking" end
        if st and validStation(a, o, st) then
            local tk = tileKey(x, y, z)
            gid = gid ~= nil and (st .. "#" .. tostring(gid)) or ("tile " .. tk)
            found.tileGid[tk] = gid
            local cur = found.byGid[gid]
            if not cur then
                cur = { st = st, x = x, y = y, z = z, tier = tier, gid = gid, primary = primary }
                found.byGid[gid] = cur
                found.list[#found.list + 1] = cur
            else
                if primary and not cur.primary then cur.x, cur.y, cur.z, cur.primary = x, y, z, true end
                if tier > cur.tier then cur.tier = tier end
            end
        end
    end
end

-- every crew bench in a base: list of { st, x, y, z, tier, gid } (a bench of several tiles is one entry, at its
-- primary piece) and tileGid[tile] = bench for every tile of one
local function scanBenches(a, site, wantCook)
    local found = { list = {}, byGid = {}, tileGid = {} }
    local zone = nil
    pcall(function() zone = a.Base.Zone(site) end)
    if not (type(zone) == "table" and type(zone.parts) == "table") then return found end
    local levels = { zone.z or site.z or 0 }
    if isFn(a.Z, "ZLevels") then pcall(function() levels = a.Z.ZLevels(zone) or levels end) end
    local n, cut = 0, false
    local ok, err = pcall(function()
        local cell = getCell()
        for pi = 1, #zone.parts do
            local p = zone.parts[pi]
            for x = p.x1, p.x2 do
                for y = p.y1, p.y2 do
                    for li = 1, #levels do
                        n = n + 1
                        if n > CFG.MAX_SCAN then cut = true; return end
                        local sq = cell:getGridSquare(x, y, levels[li])
                        if sq then scanSquare(a, sq, x, y, levels[li], wantCook, found) end
                    end
                end
            end
        end
    end)
    if not ok then print(LOG .. "bench scan stopped: " .. tostring(err)) end
    if cut then print(LOG .. "base bigger than " .. CFG.MAX_SCAN .. " tiles, benches past that not looked at") end
    return found
end

local function benchesOf(a, ctx)
    if not ctx.benches then
        local found = scanBenches(a, ctx.site, ctx.wantCook)
        found.takenG = {}   -- gid -> { live = true } or { who = name of a parked claim } (a live claim wins)
        for tk, c in pairs(ctx.pass.taken) do
            local g = found.tileGid[tk]
            if g and not (found.takenG[g] and found.takenG[g].live) then found.takenG[g] = c end
        end
        ctx.benches = found
    end
    return ctx.benches
end

-- the best free bench of a type (highest tier), and whether the base has one of that type at all. With none free, the
-- best one held only by someone's parked trade, and whose claim it is (the caller takes it over).
local function pickBench(a, ctx, st, z)
    local found = benchesOf(a, ctx)
    local best, any, parked, parkedWho = nil, false, nil, nil
    for i = 1, #found.list do
        local bn = found.list[i]
        if bn.st == st then any = true end
        if bn.st == st and not ctx.pass.used[bn.gid] then
            local c = found.takenG[bn.gid]
            if not c and not (best and best.tier >= bn.tier) then
                local who = nil
                if isFn(a.P, "BenchOwner") then pcall(function() who = a.P.BenchOwner(z, bn.x, bn.y, bn.z) end) end
                if not who then best = bn end
            elseif c and not c.live and not (parked and parked.tier >= bn.tier) then
                parked, parkedWho = bn, c.who
            end
        end
    end
    if best then return best, any end
    return parked, any, parkedWho
end
M.pickBench = pickBench

-- hand a bench held only by a parked trade to her: NPC Crew's own takeover (Production.ReleaseBench, the Job tab's
-- "Take it over?" yes), which lets everybody but her go of it, crate included. True when nobody holds it any more.
local function takeOver(a, m, bench)
    local P = a.P
    if not isFn(P, "ReleaseBench") then return false end
    local keep = nil
    pcall(function() keep = BanditUtils.GetCharacterID(m.z) end)
    if keep == nil then return false end
    local ok = pcall(P.ReleaseBench, bench.x, bench.y, bench.z, keep)
    if not ok then return false end
    local who = nil
    if isFn(P, "BenchOwner") then pcall(function() who = P.BenchOwner(m.z, bench.x, bench.y, bench.z) end) end
    return who == nil
end

-- ---------- standing-order lines ----------
local function addRound(set, k)
    if type(k) ~= "string" or k == "" then return end
    set[k] = true
    if not string.find(k, ".", 1, true) then set["Base." .. k] = true end
end

local function ammoKey(x)
    local at = x:getAmmoType()
    if at == nil then return nil end
    if type(at) == "string" then return at ~= "" and at or nil end
    local k = at:getItemKey()
    return k and tostring(k) or nil
end

local gunAmmo = {}   -- fullType -> round it fires, false for anything else (types never change)
local function gunRound(ft)
    local r = gunAmmo[ft]
    if r == nil then
        r = false
        pcall(function()
            local s = getScriptManager():FindItem(ft)
            if s and s:isRanged() then r = ammoKey(s) or false end
        end)
        gunAmmo[ft] = r
    end
    return r or nil
end

local function itemRound(it)
    local r = nil
    pcall(function()
        if it and instanceof(it, "HandWeapon") and it:isRanged() then r = ammoKey(it) end
    end)
    return r
end

-- the rounds the guns around fire: the crew's (NPC Crew weapon specs), his hands and hotbar, the base's storage
local function wantedRounds(a, ctx)
    if ctx.pass.wanted then return ctx.pass.wanted end
    local w = {}
    for i = 1, #ctx.pass.entries do
        local b = liveBrain(ctx.pass.entries[i])
        local wp = b and b.weapons or nil
        if type(wp) == "table" and isFn(a.I, "RoundNameFor") then
            pcall(function() addRound(w, a.I.RoundNameFor(wp.primary)) end)
            pcall(function() addRound(w, a.I.RoundNameFor(wp.secondary)) end)
        end
    end
    local p = ctx.player
    if p then
        pcall(function() addRound(w, itemRound(p:getPrimaryHandItem())) end)
        pcall(function() addRound(w, itemRound(p:getSecondaryHandItem())) end)
        pcall(function()
            local hb = getPlayerHotbar(p:getPlayerNum())
            if hb and type(hb.attachedItems) == "table" then
                for _, it in pairs(hb.attachedItems) do addRound(w, itemRound(it)) end
            end
        end)
    end
    pcall(function()
        local idx = isFn(EmpireBaseCache, "get") and EmpireBaseCache.get() or nil
        if type(idx) == "table" and type(idx.byType) == "table" then
            for ft, rec in pairs(idx.byType) do
                if type(rec) == "table" and (tonumber(rec.count) or 0) > 0 then addRound(w, gunRound(ft)) end
            end
        end
    end)
    ctx.pass.wanted = w
    return w
end

-- crew work days (75_CrewWork, 1 Dec 2026): its API while it is on, else nil
local function workApi()
    local W = EmpireCrewWork
    if not (isFn(W, "isWorkLine") and isFn(W, "isOn")) then return nil end
    local on = false
    pcall(function() on = W.isOn() == true end)
    return on and W or nil
end

-- up to DEFAULT_LINES lines her bench can make: one per product, list order; a reloader's calibres in use first.
-- 1 Dec 2026: work lines (no materials, paid by her daily work points) before material lines; a reloader's preferred
-- calibres (75_CrewWork: 5.56 and 7.62x51) first, then the calibres in use; a work line keeps its own target (keepOf).
local function defaultLines(a, ctx, st, tier)
    local P = a.P
    local list = type(P.Recipes) == "table" and P.Recipes[st] or nil
    if type(list) ~= "table" then return {} end
    local wanted = (st == "reloading") and wantedRounds(a, ctx) or nil
    local W = workApi()
    local function isWork(r)
        local yes = false
        if W then pcall(function() yes = W.isWorkLine(st, r.name) == true end) end
        return yes
    end
    local pick, seen = {}, {}
    local function usable(r)
        if type(r) ~= "table" or type(r.name) ~= "string" or type(r.output) ~= "string" then return false end
        if (tonumber(r.minTier) or 1) > tier then return false end
        if isFn(P, "OutputMintable") then
            local ok, v = pcall(P.OutputMintable, r.output)
            if ok and v == false then return false end
        end
        return true
    end
    local function take(want)
        for i = 1, #list do
            if #pick >= CFG.DEFAULT_LINES then return end
            local r = list[i]
            if usable(r) and not seen[r.output] and want(r) then
                seen[r.output] = true
                local n = tonumber(r.outCount) or 1
                local batches = (FOOD_STATION[st] or FOOD_OUTPUT[r.output]) and CFG.STOCK_BATCHES_FOOD or CFG.STOCK_BATCHES
                local target = math.max(CFG.STOCK_MIN, math.min(CFG.STOCK_MAX, n * batches))
                if W and isFn(W, "keepOf") then
                    local k = nil
                    pcall(function() k = tonumber(W.keepOf(st, r.name)) end)
                    if k and k > 0 and isWork(r) then target = k end
                end
                pick[#pick + 1] = { name = r.name, target = target }
            end
        end
    end
    if W then
        local pref = nil
        if isFn(W, "preferred") then pcall(function() pref = W.preferred(st) end) end
        for _, nm in ipairs(type(pref) == "table" and pref or {}) do
            take(function(r) return r.name == nm and isWork(r) end)
        end
        if wanted then take(function(r) return wanted[r.output] and isWork(r) end) end
        take(isWork)
    end
    if #pick == 0 and wanted then take(function(r) return wanted[r.output] end) end
    if #pick == 0 then take(function() return true end) end
    return pick
end
M.defaultLines = defaultLines

-- ---------- her own trade ----------
local function stationOf(a, b)
    local st = nil
    if isFn(a.P, "GetStationType") then pcall(function() st = a.P.GetStationType(b) end) end
    return type(st) == "string" and st or nil
end

local function tradeReady(P)
    return isFn(P, "AssignStationAt") and isFn(P, "SetAuto") and isFn(P, "Plan") and isFn(P, "SetPlanTarget")
end

-- AssignStationAt with NPC Crew's "now place a supply crate" cursor held back (no cursor in an automatic pass)
local function assignBench(a, ctx, m, st, bench)
    local P = a.P
    local saved = P.BeginPlaceSupplyCrate
    P.BeginPlaceSupplyCrate = function() return false end
    local ok, res = pcall(P.AssignStationAt, ctx.player, m.z, m.b, st, { x = bench.x, y = bench.y, z = bench.z })
    P.BeginPlaceSupplyCrate = saved
    if not ok then print(LOG .. m.name .. ": bench error " .. tostring(res)) end
    return ok and res == true
end

-- empty standing order: add the default lines; returns lines added (0 = nothing she can make)
local function fillPlan(a, ctx, m, st, tier)
    local P = a.P
    if isFn(P, "StationTier") then
        pcall(function() local v = P.StationTier(m.b); if type(v) == "number" then tier = v end end)
    end
    local lines = defaultLines(a, ctx, st, tier or 1)
    local added = 0
    for i = 1, #lines do
        local ok = false
        pcall(function() ok = P.SetPlanTarget(m.z, lines[i].name, lines[i].target) == true end)
        if ok then added = added + 1 end
    end
    return added
end

-- her trade, start to finish: bench, crate, standing order, Auto. Returns word, nil, detail on success, or nil + why.
local function giveTrade(a, ctx, m)
    local P, st, b = a.P, m.st, m.b
    if not (st and tradeReady(P)) then return nil end
    local label = BENCH[st] or (st .. " bench")
    local tier, where = nil, nil
    local own = nil
    if type(b.workstation) == "table" and isFn(P, "StationAtSpot") then pcall(function() own = P.StationAtSpot(b, st) end) end
    if own then
        if not inBase(a, ctx.site, b.workstation) then
            -- 30 Nov 2026: this used to say "at another base", which was wrong whenever the station simply lies outside
            -- the crew area (the crew area follows the Empire base and its yard since 59_CrewAutoBase). Say where and how.
            local w = b.workstation
            return nil, "the " .. label .. " at " .. tileKey(w.x, w.y, w.z or 0) .. " is outside the crew's base area"
                .. " (stand there: Empire menu > Base > Add this area to the base)"
        end
        where = "existing " .. label
    else
        local bench, any, parkedBy = pickBench(a, ctx, st, m.z)
        if not bench then
            if any then return nil, "every " .. label .. " here is taken, build another" end
            return nil, "build a " .. label
        end
        if parkedBy and not takeOver(a, m, bench) then
            return nil, "the " .. label .. " at " .. tileKey(bench.x, bench.y, bench.z) .. " is still held by "
                .. parkedBy .. " (an old trade); NPC Crew didn't let go of it"
        end
        if not assignBench(a, ctx, m, st, bench) then return nil, "NPC Crew refused the " .. label end
        ctx.pass.used[bench.gid] = true
        tier, where = bench.tier, label .. " at " .. tileKey(bench.x, bench.y, bench.z)
        if parkedBy then where = where .. ", taken over from " .. parkedBy .. "'s old " .. (TRADE_WORD[st] or st) .. " trade" end
    end
    local crate = type(b.prodCrate) == "string" and b.prodCrate or nil
    if not crate and isFn(P, "EnsureCrate") then pcall(function() crate = P.EnsureCrate(m.z, b) end) end
    if type(crate) ~= "string" then return nil, "put a storage box next to the " .. label end
    local plan, added = {}, 0
    pcall(function() plan = P.Plan(b) or {} end)
    if #plan == 0 then
        added = fillPlan(a, ctx, m, st, tier)
        if added == 0 then return nil, "nothing to make at that " .. label .. " yet" end
    end
    local ok, on, msg = pcall(P.SetAuto, m.z, true)
    if not (ok and on == true) then
        local r = ok and msg or on
        if r == nil or r == "" then r = "no reason given" end
        return nil, "NPC Crew didn't start the work: " .. tostring(r)
    end
    return TRADE_WORD[st] or st, nil, where .. (added > 0 and (", " .. added .. " standing-order lines") or "")
end

-- ---------- base jobs ----------
-- OPEN[job](a, ctx) -> true when this base can run the job now, else false + what would set it up
local OPEN = {}
-- (1 Dec 2026) a refusal comes with its next step, OPEN's third value: an action { key, label, tip, sk,
-- run = function(player, z, done) } that opens NPC Crew's own tool or window for it (SETUP, after the OPEN functions)
local SETUP = {}
local function act(key, a, ctx)
    local s = SETUP[key]
    if not s then return nil end
    local site, sk = ctx.site, ctx.sk
    return { key = key, label = s.label, tip = s.tip, sk = sk, areas = s.areas,
             run = function(player, z, done) return s.run(a, { site = site, sk = sk }, player, z, done) end }
end
function OPEN.haul(a, ctx)
    local H, St = a.B.Haul, a.B.Storage
    if not (isFn(a.I, "OrderHaul") and isFn(H, "Enabled") and isFn(St, "Data") and isFn(St, "BinsFor")) then return false end
    if not H.Enabled() then return false, "switch the crew storage system on" end
    local s = St.Data(ctx.site)
    if not (type(s) == "table" and (type(s.intake) == "string" or hasAny(s.intakes))) then
        return false, "set a collection crate", act("crate", a, ctx)
    end
    if #(St.BinsFor(ctx.site) or {}) == 0 then return false, "label some storage boxes", act("boxes", a, ctx) end
    return true
end
function OPEN.farm(a, ctx)
    local Fm = a.B.Farm
    if not (isFn(a.I, "OrderFarm") and isFn(Fm, "Fields") and isFn(Fm, "Rule")) then return false end
    if isFn(a.B, "FarmerEnabled") and not a.B.FarmerEnabled() then return false end
    local fields = Fm.Fields(ctx.site) or {}
    if #fields == 0 then return false, "draw a farm field", act("field", a, ctx) end
    for i = 1, #fields do
        local crop = Fm.Rule(ctx.sk, fields[i].fid, "crop")
        if crop and crop ~= "" then return true end
    end
    return false, "pick a crop for a farm field", act("crop", a, ctx)
end
function OPEN.livestock(a, ctx)
    local Lv = a.B.Livestock
    if not (isFn(a.I, "OrderLivestock") and isFn(Lv, "ZonesOfSite")) then return false end
    if isFn(a.B, "KeeperEnabled") and not a.B.KeeperEnabled() then return false end
    local list = Lv.ZonesOfSite(ctx.site)
    if type(list) == "table" and #list > 0 then return true end
    return false, "draw an animal zone", act("pen", a, ctx)
end
function OPEN.fish(a, ctx)
    local F = a.B.Fishing
    if not (isFn(a.I, "OrderFish") and isFn(F, "ZoneOf")) then return false end
    if F.ZoneOf(ctx.site) then return true end
    return false, "draw a fishing zone", act("fish", a, ctx)
end
-- 85_CrewNearBase's rule; without that file every area counts as near (fail open)
local NO_NEAR_FOREST = "no clearing near the base: draw one in Work areas"
local function areaIsNear(site, zn)
    local N = EmpireCrewNear
    if not isFn(N, "areaNear") then return true end
    local ok = true
    pcall(function() ok = N.areaNear(site, zn) ~= false end)
    return ok
end
local function nearForest(site, list)
    for _, zn in ipairs(list) do if areaIsNear(site, zn) then return zn end end
    return nil
end
function OPEN.forest(a, ctx)
    local FZ = a.B.ForestZones
    if not (isFn(a.I, "ForestAssign") and isFn(FZ, "ZonesOf")) then return false end
    if isFn(FZ, "Known") and not FZ.Known() then return false end
    local plant = FZ.ZonesOf(ctx.site, FZ.KIND_PLANT or "forest") or {}
    local clear = FZ.ZonesOf(ctx.site, FZ.KIND_CLEAR or "fclear") or {}
    -- only areas near the base (85_CrewNearBase; King, 2 Dec 2026: "i never sent hm out? he is the forester wtf?"): the
    -- first near one of each kind; a base whose areas all lie far out says so
    local p, c = nearForest(ctx.site, plant), nearForest(ctx.site, clear)
    ctx.forest = { f = p and p.fid or nil, c = c and c.fid or nil }
    if ctx.forest.f or ctx.forest.c then return true end
    if plant[1] or clear[1] then return false, NO_NEAR_FOREST, act("forest", a, ctx) end
    return false, "mark trees to clear", act("forest", a, ctx)
end
function OPEN.water(a, ctx)
    local WL = a.B.WaterLists
    if not (isFn(a.I, "WaterAssign") and isFn(a.I, "OrderWater") and isFn(WL, "Lists")) then return false end
    if isFn(WL, "Known") and not WL.Known() then return false end
    local lists = WL.Lists(ctx.site) or {}
    for i = 1, #lists do
        local l = lists[i]
        if type(l) == "table" and type(l.lid) == "string" and type(l.d) == "table" and #l.d > 0 then
            ctx.waterLid = l.lid
            return true
        end
    end
    return false, "make a water list", act("waterRun", a, ctx)
end

-- ---------- the next step of a refusal (1 Dec 2026) ----------
-- King: "if i do talk to crew member it brings up the default crew UI thing which doesnt have the forester job... and
--        even inside our own empire UI menu it isn't called forester its called forestry and also i can't even assign
--        him the job beacuse it says to draw zones first.... the whole system is fucked"
-- King, later the same day: "like can you not mix the empire our own code wiht the original crew npc UIs? ... and of
--        course we need zone define inside the fucking UI...."
-- A missing work area is drawn in the Crew economy window's own Work areas tab (78, the work areas below): forest,
-- fish, field, pen and waterRun open that tab on the right kind (a forester with no area: Clear trees, never a planting
-- area). Only what NPC Crew keeps to its own windows opens them:
--   crop     BanditsNPCFarmCropWindow.Open(sk, fid) (the Fields tab's "Choose crop...") for the first field without one.
--   water    BanditsNPCWaterWindow.OpenFor(zombie) (the Talk-to window's water button): a water run's places are
--            picked there.
--   animals  the beacon window's Animals tab (BanditsNPCBeaconWindow.OpenForSite, :3650): NPC Crew has no tool of its
--            own, a pen is drawn with the game's animal zone tool, which that tab lists.
--   crate / boxes  the beacon window's Storage tab ("Set intake crate", the area and crate buttons; its pickers are
--            local to that panel).
-- run(player, z, done) returns ok, message, and "areas" when the Work areas tab opened (or "tool" when a drag tool
-- started: the world must be in view); a later answer comes through done(ok, message, action).
CFG.FLOW_MS = 600000     -- a draw finished this long after its button still counts as ours

local function nowMs()
    local t = 0
    pcall(function() t = getTimestampMs() end)
    return tonumber(t) or 0
end

-- a loaded crew member standing in that base (the forest tool needs one)
local function memberAt(a, sk)
    local entries = {}
    pcall(function() entries = a.Q.Collect(nil) or {} end)
    for i = 1, #entries do
        local e = entries[i]
        if e.zombie and not e.away then
            local _, k = baseOf(a, e.zombie)
            if k == sk then return e.zombie end
        end
    end
    return nil
end

local function nameOf(z)
    local n = nil
    if z then pcall(function() n = BanditBrain.Get(z).fullname end) end
    return tostring(n or "This crew member")
end

local FAR_KEEP = { far = true, level = true, unknown = true }   -- the forest tool stays open after these (:630)
local CODE_WORD = { denied = "not yours to command", nobase = "no base", notyourbase = "not your base",
    nozone = "the area is gone", many = "too many areas", unknown = "NPC Crew is still loading", level = "not on one floor",
    gone = "the area is gone", off = "that job is switched off", nofield = "the field is gone" }
local function codeWord(code) return tostring(CODE_WORD[code or ""] or code or "no reason given") end

local function noop() end

-- the Work areas tab (78) on a base, a kind, an area: { sk, kind, id, pick, prefer, ok, msg }. True when it showed.
local function showAreas(player, o)
    local E = EmpireCrewEconomy
    if not isFn(E, "showAreas") then return false end
    local ok, r = pcall(E.showAreas, player, o)
    if not ok then print(LOG .. "work areas tab error: " .. tostring(r)) end
    return ok and r == true
end

-- fn on the next game tick (a drag tool's Cancel comes before its own Finish answer; the tick tells them apart)
local function later(fn)
    local Ev = Events
    if not (type(Ev) == "table" and type(Ev.OnTick) == "table" and isFn(Ev.OnTick, "Add")) then return false end
    local tick
    tick = function()
        pcall(function() Ev.OnTick.Remove(tick) end)
        local ok, err = pcall(fn)
        if not ok then print(LOG .. "work area error: " .. tostring(err)) end
    end
    Ev.OnTick.Add(tick)
    return true
end

local AREA_BY = {}   -- the work area kinds, filled below

-- Finish on a forest draw our Work areas tab started: NPC Crew's own commit saved the area; its "start now?" question
-- (askStartWorking) is closed and the window opens again on the new area with the worker pick open. NPC Crew's own range
-- check (Forestry.RangeCheck, as the commit does at :7218) warns when the crew won't work that far out.
local function forestDrawn(a, fl, z, fid, asked)
    for i = 1, #asked do
        local d = asked[i]
        pcall(function() if isFn(d, "destroy") then d:destroy() else d:removeFromUIManager() end end)
    end
    local K = AREA_BY[fl.kind] or {}
    local B = a.B
    local FZ, F = B.ForestZones, B.Forestry
    local okR, worst, bad = true, nil, nil
    if not K.shared then
        pcall(function()
            local zn = FZ.ZoneById(fl.sk, fid)
            if zn and isFn(F, "RangeCheck") then okR, worst, bad = F.RangeCheck(z, FZ.Rect(zn), FZ.Site(fl.sk)) end
        end)
    end
    local msg, good = tostring(K.title or "Area") .. " drawn. Pick who works it.", true
    if K.shared then msg = tostring(K.title or "Area") .. " drawn. Every forester of this base stacks logs there." end
    if not okR and bad ~= "no base" then
        local lim = (type(B.Schedule) == "table" and tonumber(B.Schedule.HOME_RANGE)) or 75
        msg = "That area is outside the work range: its far corner is " .. tostring(worst or "?") .. " tiles from the base,"
            .. " the limit is " .. lim .. ". Delete it and draw one closer."
        good = false
    end
    print(LOG .. "work area drawn: " .. tostring(K.title or fl.kind))
    showAreas(fl.player, { sk = fl.sk, kind = fl.kind, id = fid, pick = good and not K.shared, prefer = fl.prefer,
        ok = good, msg = msg })
end

-- NPC Crew's forest commit, wrapped once: a Finish on the draw our Work areas tab started opens the tab again
local function wrapCommit(a)
    local I = a.I
    if not isFn(I, "CommitForestZone") then return false end
    if M._commitW and I.CommitForestZone == M._commitW then return true end
    local orig = I.CommitForestZone
    local function commit(zombie, x1, y1, x2, y2, zz, extend, opts)
        local fl, b = M._flow, nil
        if zombie then pcall(function() b = BanditBrain.Get(zombie) end) end
        if not (fl and fl.uid and not extend and uidOf(b) == fl.uid and nowMs() - fl.t <= CFG.FLOW_MS) then
            return orig(zombie, x1, y1, x2, y2, zz, extend, opts)
        end
        -- the question NPC Crew asks inside the commit ("start now?"), caught to close it: King picks the worker in our tab
        local asked, MD = {}, ISModalDialog
        local newD = type(MD) == "table" and MD.new or nil
        if newD then MD.new = function(...) local o = newD(...); asked[#asked + 1] = o; return o end end
        local ok, r1, r2, r3 = pcall(orig, zombie, x1, y1, x2, y2, zz, extend, opts)
        if newD then MD.new = newD end
        if not ok then error(r1, 0) end
        local a2 = jobApi()
        if a2 and r1 == true and type(r2) == "string" then
            M._flow = nil
            local okD, err = pcall(forestDrawn, a2, fl, zombie, r2, asked)
            if not okD then print(LOG .. "work area error: " .. tostring(err)) end
        elseif r1 == false and not FAR_KEEP[r2 or ""] then
            M._flow = nil
            showAreas(fl.player, { sk = fl.sk, kind = fl.kind, ok = false,
                msg = "NPC Crew didn't save the area (" .. codeWord(r2) .. ")." })
        end
        return r1, r2, r3
    end
    M._commitW = commit
    I.CommitForestZone = commit
    return true
end

-- a drag tool's Cancel (Esc, or the tool's own Cancel button) while our draw is open: the window opens again. Its
-- Finish cancels too (before its answer), so the check waits a tick: an answer that came meanwhile took the draw.
local function wrapCancel(C, field)
    if not isFn(C, "Cancel") then return end
    if M[field] and C.Cancel == M[field] then return end
    local orig = C.Cancel
    local function cancel(...)
        local fl = M._flow
        if fl then
            later(function()
                if M._flow ~= fl then return end
                M._flow = nil
                if nowMs() - fl.t > CFG.FLOW_MS then return end   -- a tool left open that long is not our draw any more
                showAreas(fl.player, { sk = fl.sk, kind = fl.kind, msg = "Nothing drawn." })
            end)
        end
        return orig(...)
    end
    M[field] = cancel
    C.Cancel = cancel
end

-- a refusal's step that opens the Work areas tab on a kind, the member first in its worker pick
local function route(kind, label, tip)
    return { label = label, tip = tip, areas = kind, run = function(a, c, player, z)
        local b = nil
        if z then pcall(function() b = BanditBrain.Get(z) end) end
        return M.openAreas(player, c.sk, kind, uidOf(b))
    end }
end
SETUP.forest = route("clear", "Draw where to clear trees",
    "The Work areas tab, on Clear trees: drag out the trees to fell, then pick who works it.")
SETUP.fish = route("fish", "Draw a fishing spot",
    "The Work areas tab, on Fishing spot: drag out the water, then pick who fishes there.")
SETUP.field = route("farm", "Draw a farm field",
    "The Work areas tab, on Farm field: drag out the field, then pick who farms it. The crop is picked for you.")
SETUP.pen = route("pen", "Show the animal pens",
    "The Work areas tab, on Animal pen: the pens of this base and who keeps them.")
SETUP.waterRun = route("water", "Show the water runs",
    "The Work areas tab, on Water run: the water runs of this base and who carries for them.")
SETUP.crop = { label = "Pick a crop", tip = "NPC Crew's crop window, for the first field without a crop.",
    run = function(a, c)
        local Fm, CW = a.B.Farm, BanditsNPCFarmCropWindow
        if not (isFn(CW, "Open") and isFn(Fm, "Fields") and isFn(Fm, "Rule")) then return false, "NPC Crew's crop window isn't there" end
        local fid = nil
        for _, f in ipairs(Fm.Fields(c.site) or {}) do
            local crop = Fm.Rule(c.sk, f.fid, "crop")
            if not fid and not (crop and crop ~= "") then fid = f.fid end
        end
        if not fid then return false, "Every field has a crop now: press Assign again." end
        CW.Open(c.sk, fid)
        return true, "NPC Crew's crop window is open: pick a crop, then press Assign again."
    end }
SETUP.water = { label = "Make a water list", tip = "NPC Crew's water window: a new list and the places to fill.",
    run = function(a, c, player, z)
        local Ww = BanditsNPCWaterWindow
        z = z or memberAt(a, c.sk)
        if not (z and isFn(Ww, "OpenFor")) then return false, "NPC Crew's water window isn't there" end
        Ww.OpenFor(z)
        return true, "NPC Crew's water window is open: make a new list and add the places to fill, then press Assign again."
    end }
local function beaconTab(c, tab)
    local Bw = BanditsNPCBeaconWindow
    return isFn(Bw, "OpenForSite") and Bw.OpenForSite(c.sk, tab) ~= nil
end
SETUP.animals = { label = "Open the Animals tab",
    tip = "Animal zones are drawn with the game's own animal zone tool; NPC Crew's Animals tab lists them.",
    run = function(a, c)
        if not beaconTab(c, "animals") then return false, "NPC Crew's Animals tab didn't open" end
        return true, "NPC Crew's Animals tab is open. Draw the zone with the game's animal zone tool; it shows there."
            .. " Then press Assign again."
    end }
SETUP.crate = { label = "Set a collection crate", tip = "NPC Crew's Storage tab: Set intake crate, then click a crate.",
    run = function(a, c)
        if not beaconTab(c, "storage") then return false, "NPC Crew's Storage tab didn't open" end
        return true, "NPC Crew's Storage tab is open: press Set intake crate and click a crate, then press Assign again."
    end }
SETUP.boxes = { label = "Label storage boxes",
    tip = "NPC Crew's Storage tab: draw an area for a kind of goods, or Assign a single crate.",
    run = function(a, c)
        if not beaconTab(c, "storage") then return false, "NPC Crew's Storage tab didn't open" end
        return true, "NPC Crew's Storage tab is open: draw an area for a kind of goods, or press Assign a single crate."
            .. " Then press Assign again."
    end }

-- ---------- work areas (1 Dec 2026) ----------
-- Every work area the crew need, drawn, seen, given a worker and deleted from the Crew economy window's Work areas tab
-- (78), each kind named for what it does. NPC Crew's own calls only, in the order its own windows use them:
--   clear / plant / yard  BanditsNPCForestCursor.Begin(player, zombie, "clear" | "forest" | "yard", { sk })
--            (client/BanditsNPCForestCursor.lua:692; the Forester window's Draw, BanditsNPCForesterWindow.lua), saved by
--            Interact.CommitForestZone (:7115, wrapped while our draw is open). Worker: Interact.ForestAssign(z, sk,
--            "c" | "f", fid) (:7246, the window's Work here), then Interact.RequestOrder(z, "NPCForest", ApplyOrder)
--            (:6889, its Start). A wood yard has no worker: every forester of the base stacks logs there. Delete:
--            Interact.ForestZoneDelete(sk, fid) (:7311).
--   fish     BanditsNPCZoneCursor.Begin(player, site, "fish", onDone, {}) (client/BanditsNPCZoneCursor.lua:1047, the
--            Fishing tab's Draw). Worker: Interact.OrderFish(z, sk) (:3103, the Fishing tab's own door; a fisher works
--            every fishing spot of the base). Delete: Zones.Remove(site, zone) (client/BanditsNPCZones.lua:936).
--   farm     the same tool with "farm" (the Fields tab's Draw). No crop window: 67 picks the crop and the produce crate.
--            Worker: Interact.RequestFarm(z, sk, fid, onDone) (:4106, the Fields tab's Start). Delete: Zones.Remove
--            (site, SiteRules.FarmZoneById(site, fid)) (the Fields tab's Delete).
--   pen      a pen is drawn with the game's own animal zone tool; NPC Crew's Animals tab lists it (Livestock.ZonesOfSite)
--            and Draw opens that tab. Worker: Interact.RequestLivestock(z, sk, lead, onDone) (:3788, the Animals tab's
--            Assign). No Delete here: the game's tool deletes a pen.
--   mow      BanditsNPCZoneCursor.Begin(player, site, "mow", onDone, {}) (the Animals tab's Mow area Draw). There is one
--            shared area per base: every keeper at the base uses it, so it gets no worker picker. Delete uses Zones.Remove;
--            NPC Crew's own Animals tab uses Zones.Clear for the same single zone.
--   water    a water run's places are picked in NPC Crew's water window (Draw opens it). Worker:
--            Interact.WaterAssign(z, sk, lid), then OrderWater (GIVE.water's door). Delete: Interact.WaterListDelete.
-- The fish crate (the Fishing tab) and the boil spot (the boil window) are NPC Crew's pickers: a button opens each.
local AREA = {
    { key = "clear", title = "Clear trees", tool = "forest", cursor = "clear", fz = "fclear", slot = "c", job = "forest",
      prog = "NPCForest", doing = "clears trees there", draw = "Draw trees to clear",
      line = "Fells the wild trees in the area, never the ones the crew planted, and plants nothing. With a wood yard, the"
          .. " foresters then tie the logs in fours (2 ropes a bundle) and stack them there. The area goes away once it is clear." },
    { key = "plant", title = "Plant trees", tool = "forest", cursor = "forest", fz = "forest", slot = "f", job = "forest",
      prog = "NPCForest", doing = "plants trees there", draw = "Draw where to plant",
      line = "Plants saplings and grows new trees there. It does not cut down the trees already standing." },
    { key = "yard", title = "Wood yard", tool = "forest", cursor = "yard", fz = "fyard", shared = true, draw = "Draw a wood yard",
      line = "Foresters tie their logs in fours (2 ropes a bundle) and stack them on the ground here, logs from Clear trees"
          .. " areas too, and the logs stay there: nothing brings them into your storage. With no yard, a forester's logs go"
          .. " to the drop crate and into Empire storage, and logs cut in a Clear trees area stay where they fell." },
    { key = "fish", title = "Fishing spot", tool = "zone", zkind = "fish", job = "fish", prog = "NPCFish",
      doing = "fishes at this base", draw = "Draw a fishing spot",
      line = "Water the crew fish in. A fisher works every fishing spot of the base." },
    { key = "farm", title = "Farm field", tool = "zone", zkind = "farm", job = "farm", prog = "NPCFarm", doing = "farms there",
      draw = "Draw a farm field",
      line = "Ground the crew plant, water and harvest. The crop and the produce crate are picked for you." },
    { key = "pen", title = "Animal pen", tool = "tab", job = "livestock", prog = "NPCLivestock", doing = "keeps the animals there",
      draw = "Animals tab (NPC Crew)", noDelete = true,
      drawTip = "Pens are drawn with the game's own animal zone tool. NPC Crew's Animals tab lists them; they show here too.",
      line = "Animals the crew feed, water and milk. A pen is drawn with the game's own animal zone tool." },
    { key = "mow", title = "Mow area", tool = "zone", zkind = "mow", shared = true, draw = "Draw a mow area",
      drawnMsg = "Mow area drawn. Animal keepers at this base share it.",
      line = "Renewable animal feed: keepers cut grass here with a scythe or hand scythe and put grass tufts into base"
          .. " storage for the feed troughs. Draw it beside the pastures; grass regrows after the area unloads and reloads." },
    { key = "water", title = "Water run", tool = "window", job = "water", prog = "NPCWater", doing = "carries water there",
      draw = "Water window (NPC Crew)",
      drawTip = "NPC Crew's water window: make a list and pick the barrels and troughs to fill. It shows here too.",
      line = "Barrels and troughs the crew keep filled. Its places are picked in NPC Crew's water window." },
}
for _, K in ipairs(AREA) do AREA_BY[K.key] = K end
M.AREA_KINDS = AREA
local EXTRA = {
    fish = { { key = "crate", label = "Fish crate (NPC Crew)",
        tip = "NPC Crew's Fishing tab: set the crate the catch goes into." } },
    water = { { key = "boil", label = "Boil spot (NPC Crew)",
        tip = "NPC Crew's boil window: pick where the crew boil water to make it safe." } },
}
M.AREA_EXTRA = EXTRA
-- another file's kind of area (81_CrewSleep: crew quarters). It brings list(a, base), remove(base, id), worksOn(b, sk, id).
function M.addAreaKind(K)
    if type(K) ~= "table" or type(K.key) ~= "string" or AREA_BY[K.key] then return false end
    AREA[#AREA + 1] = K; AREA_BY[K.key] = K
    return true
end

-- a short list in order, stable (an insertion sort: no comparator contract for Kahlua's sort to trip on)
local function inOrder(list, before)
    for i = 2, #list do
        local v, j = list[i], i - 1
        while j >= 1 and before(v, list[j]) do
            list[j + 1] = list[j]
            j = j - 1
        end
        list[j + 1] = v
    end
    return list
end

local function entriesOf(a)
    local entries = {}
    pcall(function() entries = a.Q.Collect(nil) or {} end)
    return entries
end

-- the base keys a member's own jobs are tied to (a forester out in the trees is not standing in the base)
local function jobBases(b)
    local out = {}
    for _, t in ipairs({ b.forester, b.farm, b.livestock, b.wcarrier }) do
        if type(t) == "table" and type(t.s) == "string" then out[#out + 1] = t.s end
    end
    if type(b.fishSite) == "string" then out[#out + 1] = b.fishSite end
    return out
end

-- the crew bases: { [sk] = { sk, site, n } } and their keys, most crew first. A base is one a loaded member stands in,
-- or one their job is tied to.
local function basesOf(a, entries)
    local by, order = {}, {}
    local FZ = a.B.ForestZones
    local function add(sk, site)
        if type(sk) ~= "string" then return end
        if not by[sk] then
            if not site and isFn(FZ, "Site") then pcall(function() site = FZ.Site(sk) end) end
            if type(site) ~= "table" then return end
            by[sk] = { sk = sk, site = site, n = 0 }
            order[#order + 1] = sk
        end
        by[sk].n = by[sk].n + 1
    end
    for i = 1, #entries do
        local e = entries[i]
        local b = liveBrain(e)
        local site, sk = nil, nil
        if e.zombie and not e.away then site, sk = baseOf(a, e.zombie) end
        if sk then add(sk, site)
        elseif b then add(jobBases(b)[1]) end
    end
    inOrder(order, function(x, y) return by[x].n > by[y].n end)
    for i, sk in ipairs(order) do
        local s = by[sk].site
        by[sk].name = (type(s.name) == "string" and s.name ~= "") and s.name or ("Base " .. i)
    end
    return by, order
end

-- which way (dx, dy) points, of eight (the game's y grows south). No atan: Kahlua's math has no atan2 and its % of a
-- negative number is negative, so the old index went nil ("__concat not defined", King's log, 2 Dec 2026). A side within
-- 22.5 degrees of an axis is that axis: |dy| <= |dx| * tan(22.5) is east or west, |dx| <= |dy| * tan(22.5) south or north.
local TAN22 = 0.41421356
local function dirOf(dx, dy)
    local ax, ay = math.abs(dx), math.abs(dy)
    local ew = (dx >= 0) and "east" or "west"
    local ns = (dy >= 0) and "south" or "north"
    if ay <= ax * TAN22 then return ew end
    if ax <= ay * TAN22 then return ns end
    return ns .. "-" .. ew
end

-- how far and which way from the base an area lies (the game's north is -y), never its coordinates
local function whereOf(site, parts)
    if not (type(site) == "table" and tonumber(site.x) and type(parts) == "table" and parts[1]) then return nil end
    local sx, sy, n = 0, 0, 0
    for _, p in ipairs(parts) do
        if tonumber(p.x1) and tonumber(p.x2) and tonumber(p.y1) and tonumber(p.y2) then
            sx, sy, n = sx + (p.x1 + p.x2) / 2, sy + (p.y1 + p.y2) / 2, n + 1
        end
    end
    if n == 0 then return nil end
    local dx, dy = sx / n - site.x, sy / n - site.y
    local d = math.floor(math.sqrt(dx * dx + dy * dy) + 0.5)
    if d < 10 then return "At the base" end
    return d .. " tiles " .. dirOf(dx, dy) .. " of the base"
end
M._whereOf = whereOf

local function sizeOf(parts)
    if type(parts) ~= "table" or not parts[1] then return nil end
    local tiles, cnt = 0, 0
    for _, p in ipairs(parts) do
        local w, h = tonumber(p.x2) and tonumber(p.x1) and (math.abs(p.x2 - p.x1) + 1), tonumber(p.y2) and tonumber(p.y1)
            and (math.abs(p.y2 - p.y1) + 1)
        if w and h then tiles, cnt = tiles + w * h, cnt + 1 end
    end
    if cnt == 0 then return nil end
    if cnt == 1 then
        local p = parts[1]
        return (math.abs(p.x2 - p.x1) + 1) .. " x " .. (math.abs(p.y2 - p.y1) + 1) .. " tiles"
    end
    return tiles .. " tiles in " .. cnt .. " parts"
end

-- a fishing spot's id: the corner of its first part (NPC Crew keeps no id on these)
local function zoneId(zn)
    local p = type(zn) == "table" and type(zn.parts) == "table" and zn.parts[1] or nil
    if not p then return nil end
    return "z" .. tostring(p.x1) .. "_" .. tostring(p.y1) .. "_" .. tostring(zn.z or 0)
end

-- the areas of one kind at a base: { id, name, parts | dist | places, zone }
local function rawAreas(a, base, K)
    local B, site, sk = a.B, base.site, base.sk
    local out = {}
    if K.tool == "forest" then
        local FZ = B.ForestZones
        if not isFn(FZ, "ZonesOf") then return out end
        for _, zn in ipairs(FZ.ZonesOf(site, K.fz) or {}) do
            local nm = nil
            if isFn(FZ, "Name") then pcall(function() nm = FZ.Name(zn) end) end
            out[#out + 1] = { id = zn.fid, name = nm or K.title, parts = zn.parts, zone = zn }
        end
    elseif K.key == "fish" then
        local Z = B.Zones
        if not isFn(Z, "OfKind") then return out end
        for i, zn in ipairs(Z.OfKind(site, K.zkind) or {}) do
            out[#out + 1] = { id = zoneId(zn), name = "Fishing spot " .. i, parts = zn.parts, zone = zn }
        end
    elseif K.key == "farm" then
        local Fm = B.Farm
        if not isFn(Fm, "Fields") then return out end
        for i, f in ipairs(Fm.Fields(site) or {}) do
            local nm = nil
            if isFn(Fm, "FieldName") then pcall(function() nm = Fm.FieldName(f) end) end
            out[#out + 1] = { id = f.fid, name = nm or ("Field " .. i), parts = f.parts, zone = f }
        end
    elseif K.key == "pen" then
        local Lv = B.Livestock
        if not isFn(Lv, "ZonesOfSite") then return out end
        for i, g in ipairs(Lv.ZonesOfSite(site) or {}) do
            local nm = type(g.name) == "string" and g.name ~= "" and g.name ~= g.lead and g.name or ("Pen " .. i)
            out[#out + 1] = { id = g.lead, name = nm, dist = tonumber(g.dist), zone = g }
        end
    elseif K.key == "mow" then
        local SR, zn = B.SiteRules, nil
        if isFn(SR, "MowZone") then pcall(function() zn = SR.MowZone(site) end) end
        if not zn and isFn(B.Zones, "OfKind") then
            local all = B.Zones.OfKind(site, K.zkind) or {}
            zn = all[1]
        end
        if zn then out[#out + 1] = { id = "mow", name = "Mow area", parts = zn.parts, zone = zn } end
    elseif K.key == "water" then
        local WL = B.WaterLists
        if not isFn(WL, "Lists") then return out end
        for i, l in ipairs(WL.Lists(site) or {}) do
            local nm = nil
            if isFn(WL, "Name") then pcall(function() nm = WL.Name(l) end) end
            out[#out + 1] = { id = l.lid, name = nm or ("Water run " .. i), places = type(l.d) == "table" and #l.d or 0 }
        end
    elseif isFn(K, "list") then
        pcall(function() out = K.list(a, base) or out end)
    end
    return out
end

-- does this member work that area? (NPC Crew's own assignment fields, the same its windows read)
local function worksOn(a, b, sk, K, id)
    if K.tool == "forest" then
        local fo = b.forester
        if K.shared then
            return type(fo) == "table" and fo.s == sk and (type(fo.f) == "string" or type(fo.c) == "string")
                and jobName(a, b) == "NPCForest"
        end
        local FZ, u = a.B.ForestZones, nil
        if isFn(FZ, "UsedBy") then pcall(function() u = FZ.UsedBy(b, sk, id) end)
        elseif type(fo) == "table" and fo.s == sk and fo[K.slot] == id then u = K.slot end
        return u ~= nil
    elseif K.key == "fish" then
        return b.fishSite == sk and jobName(a, b) == "NPCFish"
    elseif K.key == "farm" or K.key == "pen" then
        local f = (K.key == "farm") and b.farm or b.livestock
        return type(f) == "table" and f.s == sk and (f.all == true or (type(f.z) == "table" and f.z[id] == true))
    elseif K.key == "water" then
        local w = b.wcarrier
        return type(w) == "table" and w.s == sk and w.l == id
    elseif isFn(K, "worksOn") then
        return K.worksOn(b, sk, id) == true
    end
    return false
end

-- the job word for what a member does now ("cooking", "forester", "no job"), or nil
local function nowWord(a, b)
    local n = jobName(a, b)
    if not n then return nil end
    if FREE_CLICK[n] then return "no job" end
    local jk = PROG_JOB[n]
    if jk == "trade" then return TRADE_WORD[stationOf(a, b) or ""] or "a trade" end
    for _, j in ipairs(JOBS) do if j.key == jk then return j.word end end
    return nil
end

local function kindAt(a, want)
    local entries = entriesOf(a)
    local by, order = basesOf(a, entries)
    local sk = (type(want) == "string" and by[want]) and want or order[1]
    return entries, by, order, sk
end

-- The Work areas tab's data for a base (want: its key; nil = the one with most crew):
-- { sk, bases = { { sk, name, n } }, why, kinds = { { key, title, line, shared, draw = { label, tip }, extra, noDelete,
--   note, areas = { { id, name, size, where, workers = { names } } } } } }
function M.workAreas(player, want)
    local view = { bases = {}, kinds = {} }
    if mpClient() then view.why = "Work areas work in single player only."; return view end
    local a, why = jobApi()
    if not a then view.why = tostring(why); return view end
    local entries, by, order, sk = kindAt(a, want)
    for i, k in ipairs(order) do view.bases[i] = { sk = k, name = by[k].name, n = by[k].n } end
    view.sk = sk
    if not sk then view.why = "No crew base yet. Set a beacon and bring the crew home: work areas belong to a base." end
    local base = sk and by[sk] or nil
    for _, K in ipairs(AREA) do
        local k = { key = K.key, title = K.title, line = K.line, shared = K.shared == true, noDelete = K.noDelete == true,
                    draw = { label = K.draw, tip = K.drawTip or ("NPC Crew's own drag tool: drag out the area, then press"
                        .. " Finish. This window steps aside while you draw.") }, extra = EXTRA[K.key] or {}, areas = {} }
        k.nobody, k.whoPre = K.nobody, K.whoPre
        if base then
            for _, r in ipairs(rawAreas(a, base, K)) do
                local ar = { id = r.id, name = tostring(r.name), size = sizeOf(r.parts), where = whereOf(base.site, r.parts),
                             workers = {} }
                if r.dist then ar.where = (r.dist < 10) and "At the base" or (math.floor(r.dist + 0.5) .. " tiles from the base") end
                if K.tool == "forest" and not K.shared and isFn(EmpireCrewNear, "farWord") then   -- 85: a far one is skipped
                    pcall(function()
                        local fw = EmpireCrewNear.farWord(base.site, r.zone)
                        if fw then ar.where = (ar.where and (ar.where .. ": ") or "") .. fw end
                    end)
                end
                if r.places then ar.size = r.places .. (r.places == 1 and " place to fill" or " places to fill") end
                for i = 1, #entries do
                    local b = liveBrain(entries[i])
                    if b and worksOn(a, b, sk, K, r.id) then ar.workers[#ar.workers + 1] = tostring(b.fullname or "?") end
                end
                k.areas[#k.areas + 1] = ar
            end
            if K.key == "fish" then
                local St, has = a.B.Storage, false
                if isFn(St, "FishCrateOf") then pcall(function() has = St.FishCrateOf(base.site) ~= nil end) end
                k.note = has and "The fish crate is set." or "No fish crate set yet."
            end
            -- 82_CrewWoodYard: logs waiting in cleared areas, no rope, a full yard (plain words, nil when all is well)
            if (K.key == "clear" or K.key == "yard") and isFn(EmpireWoodYard, "kindNote") then
                pcall(function() k.note = EmpireWoodYard.kindNote(sk, K.key) end)
            end
        end
        view.kinds[#view.kinds + 1] = k
    end
    return view
end

-- who could work an area, best fit first: { uid, name, why, works, busy }. Only crew loaded at that base can be
-- ordered; those already on it first, then the ones doing that job (foresters first for tree areas), then by skill.
function M.areaWorkers(player, sk, kind, id)
    local K = AREA_BY[kind]
    if not K or K.shared then return {} end
    local a = jobApi()
    if not a then return {} end
    local skill = "strength"
    for _, j in ipairs(JOBS) do if j.key == K.job then skill = j.skill end end
    local list = {}
    for _, e in ipairs(entriesOf(a)) do
        local z, b = e.zombie, liveBrain(e)
        local home = nil
        if z and b and not e.away then
            local _, k = baseOf(a, z)
            home = k
            if home ~= sk then for _, jb in ipairs(jobBases(b)) do if jb == sk then home = sk end end end
        end
        local mine = false
        pcall(function() mine = a.B.MayCommand(z) == true end)
        if home == sk and mine then
            local c = { uid = uidOf(b), name = tostring(b.fullname or "?"), works = worksOn(a, b, sk, K, id) == true,
                        doing = jobName(a, b) == K.prog, lv = skillOf(a, b, skill), now = nowWord(a, b) }
            local busy = busyWhy(a, z, b)
            if busy and busy ~= "not yours to command" then c.busy = busy end
            if c.works then c.why = "Works it now"
            elseif c.doing then c.why = "Already " .. (K.job == "forest" and "a forester" or ("on " .. tostring(c.now)))
            else c.why = "Skill " .. c.lv .. (c.now and (", now " .. c.now) or "") end
            list[#list + 1] = c
        end
    end
    inOrder(list, function(x, y)
        if x.works ~= y.works then return x.works end
        if x.doing ~= y.doing then return x.doing end
        return x.lv > y.lv
    end)
    return list
end

local function memberByUid(a, uid)
    if not uid then return nil end
    for _, e in ipairs(entriesOf(a)) do
        local b = liveBrain(e)
        if e.zombie and not e.away and b and uidOf(b) == tostring(uid) then return e.zombie, b end
    end
    return nil
end

-- the member who holds NPC Crew's forest tool for a base: the one King asked for, else a forester there, else anyone
local function drawerAt(a, sk, prefer)
    local z = memberByUid(a, prefer)
    if z then
        local _, k = baseOf(a, z)
        if k == sk then return z end
    end
    local any = nil
    for _, e in ipairs(entriesOf(a)) do
        local b = liveBrain(e)
        if e.zombie and not e.away and b then
            local _, k = baseOf(a, e.zombie)
            if k == sk then
                if jobName(a, b) == "NPCForest" then return e.zombie end
                any = any or e.zombie
            end
        end
    end
    return any
end

local function areaIds(a, base, K)
    local set = {}
    for _, r in ipairs(rawAreas(a, base, K)) do
        if r.id then
            local shape = {}
            for _, p in ipairs(type(r.parts) == "table" and r.parts or {}) do
                shape[#shape + 1] = table.concat({ tostring(p.x1), tostring(p.y1), tostring(p.x2), tostring(p.y2),
                    tostring(p.z or (r.zone and r.zone.z) or 0) }, ",")
            end
            set[tostring(r.id)] = table.concat(shape, ";")
        end
    end
    return set
end

-- Draw: NPC Crew's own tool for that kind at that base. Returns ok, message, and "tool" when a drag tool started (the
-- window steps aside; it opens again on the new area when the tool is done).
function M.areaDraw(player, sk, kind, prefer)
    if mpClient() then return false, "Work areas work in single player only." end
    local a, why = jobApi()
    if not a then return false, why end
    local K = AREA_BY[kind]
    if not K then return false, "Unknown kind of work area." end
    local _, by = kindAt(a, sk)
    local base = by[sk]
    if not base then return false, "That base isn't loaded: go near it first." end
    if K.tool == "forest" then
        local C = BanditsNPCForestCursor
        if not (isFn(C, "Begin") and wrapCommit(a)) then return false, "NPC Crew's forest tool isn't there." end
        local z = drawerAt(a, sk, prefer)
        if not z then return false, "Nobody from the crew is at this base right now, and NPC Crew's forest tool needs one of them there." end
        local b = nil
        if z then pcall(function() b = BanditBrain.Get(z) end) end
        wrapCancel(C, "_cancelF")
        C.Begin(player, z, K.cursor, { sk = sk })
        M._flow = { kind = K.key, sk = sk, site = base.site, uid = uidOf(b), t = nowMs(), prefer = prefer, player = player }
        return true, "Drag out the area, then press Finish.", "tool"
    elseif K.tool == "zone" then
        local C = BanditsNPCZoneCursor
        if not isFn(C, "Begin") then return false, "NPC Crew's area tool isn't there." end
        local before = areaIds(a, base, K)
        local fl = { kind = K.key, sk = sk, site = base.site, t = nowMs(), prefer = prefer, player = player }
        wrapCancel(C, "_cancelZ")
        C.Begin(player, base.site, K.zkind, function()
            if M._flow == fl then M._flow = nil end
            local a2, id = jobApi(), nil
            if a2 then for k, shape in pairs(areaIds(a2, base, K)) do if before[k] ~= shape then id = k end end end
            showAreas(player, { sk = sk, kind = K.key, id = id, pick = id ~= nil and not K.shared, prefer = prefer, ok = id ~= nil,
                msg = id and (K.drawnMsg or (K.title .. " drawn. Pick who works it.")) or "Nothing new was saved. Draw it again." })
        end, {})
        M._flow = fl
        return true, "Drag out the " .. K.title:lower() .. ", then press Finish.", "tool"
    elseif K.key == "pen" then
        if not beaconTab({ sk = sk }, "animals") then return false, "NPC Crew's Animals tab didn't open." end
        return true, "NPC Crew's Animals tab is open. Draw the pen with the game's animal zone tool; it shows here after."
    elseif K.key == "water" then
        local Ww, z = BanditsNPCWaterWindow, memberAt(a, sk)
        if not isFn(Ww, "OpenFor") then return false, "NPC Crew's water window isn't there." end
        if not z then return false, "NPC Crew's water window needs a crew member at this base." end
        Ww.OpenFor(z)
        return true, "NPC Crew's water window is open: make a list and pick the places to fill. It shows here after."
    end
    return false, "That kind can't be drawn here."
end

-- a kind's extra button: NPC Crew's fish crate (its Fishing tab) or boil spot (its boil window)
function M.areaExtra(player, sk, kind, key)
    local a, why = jobApi()
    if not a then return false, why end
    if key == "crate" then
        if not beaconTab({ sk = sk }, "fishing") then return false, "NPC Crew's Fishing tab didn't open." end
        return true, "NPC Crew's Fishing tab is open: set the fish crate there."
    elseif key == "boil" then
        local Bw, z = BanditsNPCBoilWindow, memberAt(a, sk)
        if not isFn(Bw, "OpenFor") then return false, "NPC Crew's boil window isn't there." end
        if not z then return false, "NPC Crew's boil window needs a crew member at this base." end
        Bw.OpenFor(z)
        return true, "NPC Crew's boil window is open: pick the boil spot there."
    end
    return false, "Nothing to open."
end

-- Delete an area (78 asks twice first). Returns ok, message.
function M.areaDelete(player, sk, kind, id)
    if mpClient() then return false, "Work areas work in single player only." end
    local a, why = jobApi()
    if not a then return false, why end
    local K = AREA_BY[kind]
    if not K then return false, "Unknown kind of work area." end
    if K.noDelete then return false, "A pen is deleted with the game's own animal zone tool." end
    local _, by = kindAt(a, sk)
    local base = by[sk]
    if not base then return false, "That base isn't loaded: go near it first." end
    local hit = nil
    for _, r in ipairs(rawAreas(a, base, K)) do if tostring(r.id) == tostring(id) then hit = r end end
    if not hit then return false, "That area is gone already." end
    local I, ok, code = a.I, false, nil
    if K.tool == "forest" then
        if not isFn(I, "ForestZoneDelete") then return false, "NPC Crew's forest delete isn't there." end
        pcall(function() ok, code = I.ForestZoneDelete(sk, hit.id) end)
    elseif K.key == "water" then
        if not isFn(I, "WaterListDelete") then return false, "NPC Crew's water list delete isn't there." end
        pcall(function() ok, code = I.WaterListDelete(sk, hit.id) end)
    elseif isFn(K, "remove") then
        pcall(function() ok, code = K.remove(base, hit.id) end)
    else
        local Z = a.B.Zones
        if not isFn(Z, "Remove") then return false, "NPC Crew's zone delete isn't there." end
        local zn = hit.zone
        local SR = a.B.SiteRules
        if K.key == "farm" and isFn(SR, "FarmZoneById") then pcall(function() zn = SR.FarmZoneById(base.site, hit.id) or zn end) end
        pcall(function() ok = Z.Remove(base.site, zn) == true end)
    end
    if not ok then return false, "NPC Crew didn't delete " .. hit.name .. " (" .. codeWord(code) .. ")." end
    print(LOG .. "work area deleted: " .. K.title .. " " .. hit.name)
    return true, hit.name .. " deleted."
end

-- Who works it: the member gets the area and starts, through NPC Crew's own doors in its windows' order. Returns ok,
-- message; an answer that comes later (NPC Crew asks first when they are mid-job or on a shift plan) goes to done.
function M.areaAssign(player, sk, kind, id, uid, done)
    if mpClient() then return false, "Work areas work in single player only." end
    local a, why = jobApi()
    if not a then return false, why end
    local K = AREA_BY[kind]
    if not K or K.shared then return false, "Nobody is picked for this area." end
    done = done or noop
    local z, b = memberByUid(a, uid)
    if not z then return false, "That crew member isn't nearby: go closer and try again." end
    local name, I = tostring(b.fullname or "?"), a.I
    local asks = name .. " has it. NPC Crew asks before calling them off their work: answer it."
    local function record() pcall(function() a.B.Persistence.RecordSoon(z, "empirejobs") end) end
    if K.tool == "forest" then
        if not (isFn(I, "ForestAssign") and isFn(I, "RequestOrder") and isFn(I, "ApplyOrder")) then
            return false, "NPC Crew's forester orders aren't there."
        end
        -- 85_CrewNearBase: a forester works only near the base, so a far area is not handed out
        local FZ = a.B.ForestZones
        if isFn(FZ, "ZoneById") then
            local zn, site = nil, nil
            pcall(function() site = FZ.Site(sk); zn = FZ.ZoneById(site, id, K.fz) end)
            if zn and not areaIsNear(site, zn) then
                return false, "That area is too far from the base: foresters work only near it. Draw one nearer."
            end
        end
        local ok, code = false, nil
        pcall(function() ok, code = I.ForestAssign(z, sk, K.slot, id) end)
        if not ok then return false, name .. ": NPC Crew didn't give them the area (" .. codeWord(code) .. ")." end
        record()
        local now = false
        I.RequestOrder(z, K.prog, function()
            now = true
            pcall(I.ApplyOrder, z, K.prog)
        end, function() done(true, name .. " " .. K.doing .. " once they finish what they are doing.") end)
        if not now then return true, asks end
    elseif K.key == "fish" then
        if not isFn(I, "OrderFish") then return false, "NPC Crew's fishing order isn't there." end
        local ok = false
        pcall(function() ok = I.OrderFish(z, sk) and true or false end)
        if not ok then return false, name .. ": NPC Crew didn't send them fishing (they say why)." end
        record()
    elseif K.key == "farm" or K.key == "pen" then
        local fn = (K.key == "farm") and "RequestFarm" or "RequestLivestock"
        if not isFn(I, fn) then return false, "NPC Crew's " .. (K.key == "farm" and "farming" or "animal") .. " order isn't there." end
        local inCall, res = true, nil
        local function answer(ok, code, _, started)
            local msg
            if ok and started ~= false then msg = name .. " " .. K.doing .. " now."
            elseif ok then msg = name .. " has it, but the job didn't start yet."
            else msg = name .. ": NPC Crew didn't give them the area (" .. codeWord(code) .. ")." end
            if ok then record() end
            if inCall then res = { ok == true, msg } else done(ok == true, msg) end
        end
        local sent = false
        pcall(function() sent = I[fn](z, sk, id, answer, false) and true or false end)
        inCall = false
        if res then return res[1], res[2] end
        if not sent then return false, name .. ": NPC Crew didn't take the order (that job is off, or not yours to command)." end
        return true, asks
    elseif K.key == "water" then
        if not (isFn(I, "WaterAssign") and isFn(I, "OrderWater")) then return false, "NPC Crew's water orders aren't there." end
        local ok, code = false, nil
        pcall(function() ok, code = I.WaterAssign(z, sk, id) end)
        if not ok then return false, name .. ": NPC Crew didn't give them the water run (" .. codeWord(code) .. ")." end
        pcall(I.OrderWater, z)
        record()
    end
    print(LOG .. name .. " -> " .. K.title)
    return true, name .. " " .. K.doing .. " now."
end

-- a refusal's step (route): the Work areas tab on a kind for a base, the member first in its worker pick
function M.openAreas(player, sk, kind, uid)
    local K = AREA_BY[kind]
    if not K then return false, "Unknown kind of work area." end
    local E = EmpireCrewEconomy
    if not isFn(E, "showAreas") then return false, "The Crew economy window isn't loaded." end
    if not showAreas(player, { sk = sk, kind = kind, prefer = uid }) then return false, "The Work areas tab didn't open." end
    return true, "Work areas: " .. K.title .. ". Press " .. K.draw .. ".", "areas"
end

-- (1 Dec 2026) the base's next step with no member in hand: the Crew economy window's chain rows ask it when a chain
-- waits on a job's setup (logs: a forest area) or on an NPC Crew tab (dung: the Animals tab). job: an OPEN key, asked
-- first (nil when the base already has it); setup: a SETUP key, given as it is. Nil when nobody is at a base.
function M.baseStep(player, job, setup)
    local a = jobApi()
    if not a then return nil end
    local entries = {}
    pcall(function() entries = a.Q.Collect(nil) or {} end)
    for i = 1, #entries do
        local z = entries[i].zombie
        local site, sk = nil, nil
        if z and not entries[i].away then site, sk = baseOf(a, z) end
        if site then
            local ctx = { site = site, sk = sk, player = player, open = {}, blocked = {}, refusals = {} }
            if not job then return act(setup, a, ctx) end
            if not OPEN[job] then return nil end
            local ok, yes, why, nxt = pcall(OPEN[job], a, ctx)
            if ok and yes ~= true and type(nxt) == "table" then return nxt, why end
            return nil
        end
    end
    return nil
end

-- GIVE[job](a, ctx, zombie) -> ok, code. ok nil = the door returns nothing; her program then says if it worked.
local GIVE = {}
function GIVE.haul(a, ctx, z) return a.I.OrderHaul(z) end
function GIVE.farm(a, ctx, z) return a.I.OrderFarm(z, ctx.sk, nil, true) end
function GIVE.livestock(a, ctx, z) return a.I.OrderLivestock(z, ctx.sk, nil, true) end
function GIVE.fish(a, ctx, z) return a.I.OrderFish(z, ctx.sk) end
function GIVE.forest(a, ctx, z)
    local f = ctx.forest or {}
    local any, code = false, "nozone"
    if f.f then
        local ok, c = a.I.ForestAssign(z, ctx.sk, "f", f.f)
        if ok then any = true else code = c end
    end
    if f.c then
        local ok, c = a.I.ForestAssign(z, ctx.sk, "c", f.c)
        if ok then any = true elseif not any then code = c end
    end
    if not any then return false, code end
    a.I.SetOrder(z, "NPCForest")
    return nil, "did not start"
end
function GIVE.water(a, ctx, z)
    local ok, c = a.I.WaterAssign(z, ctx.sk, ctx.waterLid)
    if not ok then return false, c end
    if a.I.OrderWater(z) == true then return true end
    return nil, "did not start"
end

local function jobOpen(a, ctx, job)
    local c = ctx.open[job.key]
    if c == nil then
        local ok, yes, why, nxt = pcall(OPEN[job.key], a, ctx)
        if not ok then print(LOG .. job.word .. " check error: " .. tostring(yes)) end
        c = { ok = ok and yes == true, why = ok and why or nil, act = ok and nxt or nil }
        ctx.open[job.key] = c
    end
    return c.ok
end

local function given(out, m, word, detail)
    clearReserve(m.uid)
    m.done = true
    out.given[#out.given + 1] = { uid = m.uid, name = m.name, word = word, detail = detail }
    pcall(function()
        local Pm = BanditsNPC.Persistence
        if isFn(Pm, "RecordSoon") then Pm.RecordSoon(m.z, "empirejobs") end
    end)
end

local function reserveOrder(a, m, why, out)
    local P = EmpireCrewPresence
    local old = type(P) == "table" and P._ours or nil
    if type(P) == "table" then P._ours = true end
    local ok, err = pcall(a.I.SetOrder, m.z, "NPCGuard")
    if type(P) == "table" then P._ours = old end
    if not ok or progOf(m.z) ~= "NPCGuard" then
        return false, ok and "NPC Crew did not start guard duty" or ("guard order failed: " .. tostring(err))
    end
    local r = reserveStore()
    if r and m.uid then r[tostring(m.uid)] = { sk = m.sk, name = m.name } end
    m.done, m.reserve = true, true
    out.given[#out.given + 1] = { uid = m.uid, name = m.name, word = "base reserve",
        detail = "standing watch; " .. tostring(why or "production is covered") }
    pcall(function()
        local Ps = BanditsNPC.Persistence
        if isFn(Ps, "RecordSoon") then Ps.RecordSoon(m.z, "empirereserve") end
    end)
    return true
end

local function lvOf(a, m, key)
    local v = m.lv[key]
    if v == nil then v = skillOf(a, m.b, key); m.lv[key] = v end
    return v
end

-- does this job still want a worker in this round (round 1 = its first worker, round 2 = its second)?
local function wants(a, ctx, job, round)
    local cap = (job.key == "haul") and CFG.MAX_SORTERS or CFG.MAX_PER_JOB
    return round <= cap and not ctx.blocked[job.key] and heldBy(ctx.h, ctx.sk, job.key) < round and jobOpen(a, ctx, job)
end

-- ---------- jobs stay put (2 Dec 2026) ----------
-- King, 2 Dec 2026: "i dont like how jobs keeps switching... like fisher had so many people go into it... even with 50
-- days of food left". A job gets more people only when the base is short of what it makes: food (farm, animals, fish)
-- by the days of food on 76's books (the "food lasts N days" Best jobs shows, read once a pass), logs by 75's chain
-- status (80's logsShort). The food lines are 80's own (EmpireCrewPlanner.cfg), these are the fallbacks.
CFG.FOOD_WARN, CFG.FOOD_PLENTY = 7, 14
local FOOD_JOB = { farm = true, livestock = true, fish = true }
local PROG_KEY = { NPCHaul = "haul", NPCFarm = "farm", NPCLivestock = "livestock", NPCFish = "fish",
                   NPCForest = "forest", NPCWater = "water" }

local function foodLine(k)
    local P = EmpireCrewPlanner
    local v = type(P) == "table" and type(P.cfg) == "table" and tonumber(P.cfg[k]) or nil
    return v or CFG[k]
end

local function daysWord(v)
    if v < 1 then return "under a day" end
    local n = math.floor(v)
    return n .. (n == 1 and " day" or " days")
end

-- what the base is short of, read at most once a pass: { days = food days or nil (not known), logs = true/false }
local function needOf(pass)
    local nd = pass.need
    if nd then return nd end
    nd = {}
    pass.need = nd
    local E = EmpireCrewEconomy
    if isFn(E, "economy") then
        local ok, res = pcall(E.economy)
        local f = ok and type(res) == "table" and type(res.food) == "table" and res.food or nil
        nd.days = f and tonumber(f.daysLeft) or nil
    end
    return nd
end

local function logsShortNow(pass)
    local nd = needOf(pass)
    if nd.logs == nil then
        nd.logs = false
        local W, P = EmpireCrewWork, EmpireCrewPlanner
        if isFn(W, "chainStatus") and isFn(P, "logsShort") then
            local ok, ch = pcall(W.chainStatus, pass.player)
            if ok and type(ch) == "table" then
                local ok2, short = pcall(P.logsShort, ch)
                nd.logs = ok2 and short == true
            end
        end
    end
    return nd.logs
end

local function foodText(pass)
    local d = needOf(pass).days
    return d and ("food lasts " .. daysWord(d)) or "food days not known yet"
end

-- how many workers this job may have for this member (0: not for them):
--   a trade worker whose bench has nothing to do now (m.bench): a food job only while food lasts under FOOD_WARN days,
--   the forest only while logs run short, nothing else: she stays at her bench;
--   crew with no job (relaxing; a click also takes following and staying crew): a food job while food lasts under
--   FOOD_WARN days, only a first one on it while the days are not known yet, none from FOOD_WARN days (Best jobs sizes
--   food from there, through Assign all and the morning re-plan); the forest: a first forester always, a second only
--   while logs run short (75's chain status, 80's logsShort; not known: one); every other job as before.
local function jobCap(ctx, job, m)
    local max = (job.key == "haul") and CFG.MAX_SORTERS or CFG.MAX_PER_JOB
    local food = FOOD_JOB[job.key]
    local cap = max
    if m.bench then
        if food then
            local d = needOf(ctx.pass).days
            cap = (d ~= nil and d < foodLine("FOOD_WARN")) and max or 0
        elseif job.key == "forest" then cap = logsShortNow(ctx.pass) and max or 0
        else cap = 0 end
    elseif food then
        local d = needOf(ctx.pass).days
        if d == nil then cap = math.min(1, max)
        elseif d >= foodLine("FOOD_WARN") then cap = 0 end
    elseif job.key == "forest" and not logsShortNow(ctx.pass) then
        cap = math.min(1, max)   -- a second forester only while logs run short (or not known: one, as food)
    end
    return cap
end

-- a member we moved off her idle bench: nil while the base still needs her there, else why she goes back. Food until
-- it lasts FOOD_PLENTY days (a wide band, so nobody bounces), logs while they run short, any other job never.
local function noNeed(pass, prog)
    local key = PROG_KEY[prog or ""]
    if FOOD_JOB[key or ""] then
        local d = needOf(pass).days
        if d ~= nil and d < foodLine("FOOD_PLENTY") then return nil end
        return foodText(pass) .. ", nobody more is needed on food"
    end
    if key == "forest" then
        if logsShortNow(pass) then return nil end
        return "logs are not short, nobody more is needed in the forest"
    end
    return "nobody more is needed on that job"
end

-- one worker for one job through NPC Crew's door; a refusal is noted and the member stays free for other jobs
local function tryPair(a, ctx, job, m, out)
    m.tried[job.key] = true
    local okG, ok, code = pcall(GIVE[job.key], a, ctx, m.z)
    if okG and (ok == true or progOf(m.z) == job.prog) then
        addHolder(ctx.h, ctx.sk, job.key)
        given(out, m, job.word, m.tradeWhy and ("trade: " .. m.tradeWhy) or nil)
        if m.bench and m.uid then
            local mv = movedStore()
            if mv then mv[m.uid] = { prog = job.prog, sk = ctx.sk } end
        end
        return
    end
    local why = okG and tostring(code or "no reason given") or ("error " .. tostring(ok))
    m.refused = true
    out.refused[#out.refused + 1] = { uid = m.uid, name = m.name, why = "NPC Crew refused " .. job.word .. " (" .. why .. ")" }
    ctx.refusals[job.key] = (ctx.refusals[job.key] or 0) + 1
    if ctx.refusals[job.key] >= CFG.MAX_REFUSED then ctx.blocked[job.key] = true end
end

-- Round by round, the best (job, member) pair goes first: the member with the highest skill for any job that still
-- wants a worker this round; equal skill goes to the job earlier in JOBS. So every open job gets one worker before
-- any job gets a second, and the best fisher fishes even when sorting comes first in the list.
local function fillJobs(a, ctx, idle, out)
    for round = 1, CFG.MAX_PER_JOB do
        local guard = 0
        while guard < 100 do
            guard = guard + 1
            local bestJ, bestM, bestLv = nil, nil, -1
            for ji = 1, #JOBS do
                local job = JOBS[ji]
                if wants(a, ctx, job, round) then
                    for i = 1, #idle do
                        local m = idle[i]
                        if not m.done and not m.tried[job.key] then
                            if round <= jobCap(ctx, job, m) then
                                local lv = lvOf(a, m, job.skill)
                                if lv > bestLv then bestJ, bestM, bestLv = job, m, lv end
                            else
                                ctx.held = ctx.held or {}
                                ctx.held[FOOD_JOB[job.key] and "food" or job.key] = true
                            end
                        end
                    end
                end
            end
            if not bestJ then break end
            tryPair(a, ctx, bestJ, bestM, out)
        end
    end
end

-- what would give a member with no trade bench work at this base
local function baseHint(a, ctx)
    local whys, anyOpen = {}, false
    for ji = 1, #JOBS do
        local job = JOBS[ji]
        if jobOpen(a, ctx, job) and not ctx.blocked[job.key] then anyOpen = true
        elseif ctx.open[job.key].why then whys[#whys + 1] = ctx.open[job.key].why end
    end
    if ctx.held then   -- an open job held back because the base is not short of what it makes (jobCap)
        local why = ctx.held.food and foodText(ctx.pass) or (ctx.held.forest and "logs are not short") or nil
        return "no job here needs more hands" .. (why and (" (" .. why .. ")") or "")
    end
    if anyOpen then return "every job at this base has its crew" end
    if #whys == 0 then return "this base has no work set up yet" end
    return whys[1] .. (whys[2] and (" or " .. whys[2]) or "")
end

-- ---------- trade workers: restock, idle at the bench, back to the bench (30 Nov 2026, night) ----------
-- King: "they already auto consumme things make them useful?" A worker on a standing order whose lines are all met, or
-- who has no materials even after a restock, takes a base job until her trade has work again; then she goes back.
-- PickNext's reasons (Production.lua:7063) that mean "nothing to make here now"; every other reason (no site, crate
-- gone, recipe list missing ...) is something for the player to fix, so she is left at her bench.
-- (2 Dec 2026, King: "i dont like how jobs keeps switching") keep = she stays at her bench whatever the base needs: work
-- points spent or work days off are a rest, not a reason to change jobs (she works again tomorrow). The others move only
-- to a base job the base is short of (jobCap: food under FOOD_WARN days, logs short), never fishing as a filler.
local BENCH_IDLE = {
    done   = { move = "standing order met, back to the bench when stock drops", stay = "the standing order is met" },
    nomats = { move = "no materials for the standing order in base storage, back to the bench when they come",
               stay = "no materials for the standing order in base storage" },
    -- 75_CrewWork's pause codes (1 Dec 2026): her work points for today are spent, or crew work days are off. Too hungry
    -- or too tired is not here: NPC Crew's routine feeds or beds her, and she stays at her bench.
    workdone = { keep = true, stay = "work points for today are spent, back to work tomorrow" },
    workoff  = { keep = true, stay = "crew work days are off, back to work when they are on" },
    -- crew pipelines: base storage is short of what her lines take, and her trade has no fallback left to run
    workshort = { move = "short of materials for the trade, back to the bench when they come",
                  stay = "short of materials for the trade" },
}

-- on a standing order: lines, an ingredient crate, Auto on (the fields Production.SetAuto checks, Production.lua:6718)
local function standingOrder(b)
    return b.prodAuto == true and type(b.prodCrate) == "string" and type(b.prodPlan) == "table" and #b.prodPlan > 0
end

-- the line she would make next, or nil + NPC Crew's reason: the call NPCWork makes, P.PickNext(bandit, brain)
-- (Programs.lua:3862). It only reads (her plan, the base's stock, her crate).
local function nextLine(a, z, b)
    if not isFn(a.P, "PickNext") then return nil, "nopick" end
    local ok, r, why = pcall(a.P.PickNext, z, b)
    if not ok then return nil, "error" end
    if r then return r end
    return nil, why
end

-- a boiling line with water to boil counts as work (Boil.Wanted(brain), Guardian.lua:2827)
local function boilWanted(a, b)
    local yes = false
    if isFn(a.B.Boil, "Wanted") then pcall(function() yes = a.B.Boil.Wanted(b) == true end) end
    return yes
end

-- mid-batch, carrying a batch to storage, or not ours to command: never moved
local function working(a, z, b)
    if type(b.prodJob) == "table" or b.prodDrop then return true end
    return busyWhy(a, z, b) ~= nil
end

-- 69_CrewRestock's pass: one base storage read per base per pass, shared by the restock and the tools
local function restockPass(pass)
    local R = EmpireCrewRestock
    if not isFn(R, "newPass") then return nil end
    if pass.rp == nil then
        local ok, rp = pcall(R.newPass, pass.player, pass.entries)
        if not ok then print(LOG .. "restock error " .. tostring(rp)) end
        pass.rp = ok and rp or false
    end
    return pass.rp or nil
end

-- 69_CrewRestock: her crate topped up from base storage
local function restock(pass, m)
    local R = EmpireCrewRestock
    if not isFn(R, "fill") then return end
    local rp = restockPass(pass)
    if not rp then return end
    local ok, n, detail = pcall(R.fill, rp, m.z, m.b, m.site, m.sk)
    local list = pass.out.restocked
    if not ok then
        list[#list + 1] = { uid = m.uid, name = m.name, detail = "restock error " .. tostring(n) }
    elseif (tonumber(n) or 0) > 0 then
        list[#list + 1] = { uid = m.uid, name = m.name, detail = "restocked the crate: " .. tostring(detail) }
    end
end

-- ---------- tools for crew on a base job (1 Dec 2026, 69's EmpireCrewRestock.tools) ----------
-- King: "the entire empire storage is open for crew for appropriate things". A forester, fisher or farmer whose own
-- search finds no tool for the job gets one carried from base storage into her bag (69 decides what and from where).
local TOOL_JOB = { NPCForest = "forest", NPCFish = "fish", NPCFarm = "farm" }

-- the base of her job (NPC Crew's assignment field, its key as BeaconRegistry.Sites() holds it), else the base she is in
local function jobSite(a, job, b, z)
    local sk = nil
    pcall(function() sk = SITE_OF[job](b) end)
    if type(sk) == "string" and isFn(a.R, "Sites") then
        local site = nil
        pcall(function() site = a.R.Sites()[sk] end)
        if type(site) == "table" and site.x and site.y then return site, sk end
    end
    return baseOf(a, z)
end

local function toolsFor(a, pass, z, b, prog)
    local R = EmpireCrewRestock
    local job = TOOL_JOB[prog or ""]
    if not (job and isFn(R, "tools")) then return end
    local rp = restockPass(pass)
    if not rp then return end
    local site, sk = jobSite(a, job, b, z)
    if not site then return end
    local ok, err = pcall(R.tools, rp, z, b, prog, site, sk)
    if not ok then print(LOG .. tostring(b.fullname or "?") .. ": tools error " .. tostring(err)) end
end

-- every loaded crew member of yours on a forester, fisher or farmer job, not in a car (toolOne: one member a step)
local function toolOne(a, pass, e)
    do
        local z = (e.zombie and not e.away) and e.zombie or nil
        local b = z and liveBrain(e) or nil
        local prog = b and jobName(a, b) or nil
        if prog and TOOL_JOB[prog] then
            local mine, inCar = false, false
            pcall(function() mine = a.B.MayCommand(z) == true end)
            pcall(function() inCar = z:getVehicle() ~= nil end)
            if mine and not inCar then toolsFor(a, pass, z, b, prog) end
        end
    end
end

-- back to her bench: Production.SetAuto(z, true) (Production.lua:6718, as giveTrade) switches her to NPCWork.
-- why: said instead of the line below its target (the base no longer needs her on the base job, noNeed)
local function sendBack(a, out, m, r, why)
    local ok, on, msg = pcall(a.P.SetAuto, m.z, true)
    if ok and on == true then
        local what = type(r) == "table" and type(r.name) == "string" and (r.name .. " is below its target") or why
        given(out, m, "back to " .. (TRADE_WORD[m.st] or "the bench"), what)
        return true
    end
    local why = ok and msg or on
    if why == nil or why == "" then why = "no reason given" end
    out.refused[#out.refused + 1] = { uid = m.uid, name = m.name,
        why = "NPC Crew didn't send the worker back to the bench (" .. tostring(why) .. "), the base job stays" }
    return false
end

-- Every loaded crew member at a base on her standing order gets her crate restocked. Then:
--   moved by us earlier, still on that job, and her trade has work again, or the base no longer needs her on that job
--   (noNeed) -> back to her bench;
--   at her bench with work points spent or work days off -> she stays there (out.stay), never moved;
--   at her bench with nothing else to make -> returned in idle[siteKey] for a base job the base is short of (runSite).
-- A member we moved who stands outside the base area (a fishing spot past its edge) is checked at the base of her record.
-- The player changing the job of someone we moved ends our claim on her for good.
-- (a member a step, 2 Dec 2026: the hourly pass runs a slice of steps a tick, a click all at once; the same steps)
local function tradeStart()
    return { moved = movedStore() or {}, idle = {}, idleOrder = {}, known = {}, forget = {} }
end
local function tradeOne(a, pass, out, t, e)
    local moved, idle, idleOrder, known, forget = t.moved, t.idle, t.idleOrder, t.known, t.forget
    do
        local b = liveBrain(e)
        local uid = b and uidOf(b) or nil
        if uid then known[uid] = true end
        local z = (e.zombie and not e.away) and e.zombie or nil
        local prog = (b and z) and jobName(a, b) or nil
        if prog and isFn(EmpireCrewSleep, "onPlan") and EmpireCrewSleep.onPlan(b) then prog = nil end   -- asleep: kept as is
        local rec = uid and moved[uid] or nil
        local site, sk = nil, nil
        if prog and standingOrder(b) and (type(rec) == "table" or prog == "NPCWork") then site, sk = baseOf(a, z) end
        if not site and type(rec) == "table" and prog == rec.prog and type(rec.sk) == "string" and isFn(a.R, "Sites")
                and standingOrder(b) then
            -- BeaconRegistry.Sites() (BanditsNPCBeaconRegistry.lua:46): her record's base, by its key
            local s = nil
            pcall(function() s = a.R.Sites()[rec.sk] end)
            if type(s) == "table" and s.x and s.y then site, sk = s, rec.sk end
        end
        local m = site and { e = e, b = b, z = z, uid = uid, name = tostring(b.fullname or e.name or "?"), site = site,
                             sk = sk, st = stationOf(a, b), tried = {}, lv = {}, bench = true } or nil
        if type(rec) == "table" and prog then
            if prog ~= rec.prog or not standingOrder(b) then
                forget[#forget + 1] = uid
            elseif m and not working(a, z, b) then
                restock(pass, m)
                local r = nextLine(a, z, b)
                local why = nil
                if not (r or boilWanted(a, b)) then why = noNeed(pass, rec.prog) end
                if r or why or boilWanted(a, b) then
                    sendBack(a, out, m, r, why)
                    forget[#forget + 1] = uid
                end
            end
        elseif m and prog == "NPCWork" then
            local mayCmd = false
            pcall(function() mayCmd = a.B.MayCommand(z) == true end)
            if mayCmd then restock(pass, m) end
            if not working(a, z, b) and not boilWanted(a, b) then
                local r, why = nextLine(a, z, b)
                local idleWhy = (not r) and BENCH_IDLE[why or ""] or nil
                if idleWhy and idleWhy.keep then
                    out.stay[#out.stay + 1] = { uid = m.uid, name = m.name, why = idleWhy.stay }
                elseif idleWhy then
                    m.tradeWhy, m.stayWhy = idleWhy.move, idleWhy.stay
                    if not idle[sk] then idle[sk] = { site = site, list = {} }; idleOrder[#idleOrder + 1] = sk end
                    local l = idle[sk].list
                    l[#l + 1] = m
                end
            end
        end
    end
end
local function tradeEnd(t)
    local moved, forget = t.moved, t.forget
    for uid in pairs(moved) do if not t.known[uid] then forget[#forget + 1] = uid end end
    for i = 1, #forget do moved[forget[i]] = nil end
    return t.idle, t.idleOrder
end

local function runSite(a, ctx, list, out)
    for i = 1, #list do
        local m = list[i]
        if not m.bench then
            m.st = stationOf(a, m.b)
            if m.st == "cooking" then ctx.wantCook = true end
        end
    end
    local idle = {}
    for i = 1, #list do
        local m = list[i]
        if m.bench then
            idle[#idle + 1] = m          -- her trade is set up and has nothing to do: base jobs only
        else
            local ok, word, why, detail = pcall(giveTrade, a, ctx, m)
            if not ok then
                print(LOG .. m.name .. ": trade error " .. tostring(word))
                word, why = nil, "the trade could not be set up"
            end
            if word then given(out, m, word, detail)
            else m.tradeWhy = why; idle[#idle + 1] = m end
        end
    end
    fillJobs(a, ctx, idle, out)
    for i = 1, #idle do
        local m = idle[i]
        if m.done then
            -- given a job above
        elseif m.bench then
            -- a refusal above already has her line this pass
            if not m.refused then out.stay[#out.stay + 1] = { uid = m.uid, name = m.name, why = m.stayWhy .. "; " .. baseHint(a, ctx) } end
        elseif m.reserve then
            -- Already doing the useful fallback. Keep the hourly pass quiet until a real job opens.
        else
            local why = m.tradeWhy or baseHint(a, ctx)
            local ok, err = reserveOrder(a, m, why, out)
            if not ok then out.idle[#out.idle + 1] = { uid = m.uid, name = m.name, why = why .. "; " .. tostring(err) } end
        end
    end
end

-- the free crew at each base, in crew-list order (nearest to you first): order = { siteKey ... }
local function gather(a, entries, free, out)
    local sites, order = {}, {}
    for i = 1, #entries do
        local e = entries[i]
        local b = (e.zombie and not e.away) and liveBrain(e) or nil
        local prog = b and jobName(a, b) or nil
        local uid = b and uidOf(b) or nil
        local reserve = prog and M.isReserve(uid, prog) or false
        if prog and (free[prog] or reserve) then
            local site, sk = baseOf(a, e.zombie)
            if site then
                local name = tostring(b.fullname or e.name or "?")
                local why = busyWhy(a, e.zombie, b)
                if why then
                    out.skipped[#out.skipped + 1] = { name = name, why = why }
                else
                    if not sites[sk] then sites[sk] = { site = site, list = {} }; order[#order + 1] = sk end
                    local l = sites[sk].list
                    l[#l + 1] = { e = e, b = b, z = e.zombie, uid = uid, name = name, tried = {}, lv = {},
                                     reserve = reserve }
                end
            end
        end
    end
    return sites, order
end

local function names(list)
    local parts = {}
    for i = 1, math.min(#list, CFG.HALO_NAMES) do parts[#parts + 1] = list[i].name .. " " .. list[i].word end
    local s = table.concat(parts, ", ")
    if #list > CFG.HALO_NAMES then s = s .. " +" .. (#list - CFG.HALO_NAMES) .. " more" end
    return s
end

local function report(player, out, auto)
    -- a restock rides on the member's other line of this pass (one console line per member), else gets its own
    local rs = {}
    for i = 1, #out.restocked do
        local r = out.restocked[i]
        if r.uid then rs[r.uid] = r end
    end
    local function line(rec, text, always)
        local r = rec.uid and rs[rec.uid] or nil
        if r and not r.said then
            r.said = true
            print(LOG .. text .. "; " .. r.detail)
        elseif always then
            print(LOG .. text)
        else
            note(text, auto)
        end
    end
    for i = 1, #out.given do
        local g = out.given[i]
        line(g, g.name .. " -> " .. g.word .. (g.detail and (" (" .. g.detail .. ")") or ""), true)
    end
    for i = 1, #out.refused do line(out.refused[i], out.refused[i].name .. ": " .. out.refused[i].why) end
    for i = 1, #out.idle do line(out.idle[i], out.idle[i].name .. ": no job, " .. out.idle[i].why) end
    for i = 1, #out.stay do line(out.stay[i], out.stay[i].name .. ": stays at the bench, " .. out.stay[i].why) end
    for i = 1, #out.skipped do note(out.skipped[i].name .. ": left alone, " .. out.skipped[i].why, auto) end
    for i = 1, #out.restocked do
        local r = out.restocked[i]
        if not r.said then print(LOG .. r.name .. ": " .. r.detail) end
    end
    if #out.given > 0 then
        local msg = (auto and "Crew auto jobs: " or "Crew jobs: ") .. names(out.given)
        if not auto and out.idle[1] then msg = msg .. ". " .. out.idle[1].name .. ": " .. out.idle[1].why end
        say(player, msg, true)
    elseif not auto then
        if #out.restocked > 0 then say(player, "Crew jobs: restocked " .. #out.restocked
                .. (#out.restocked == 1 and " worker's crate" or " workers' crates"), true)
        elseif out.idle[1] then say(player, "No job for " .. out.idle[1].name .. ": " .. out.idle[1].why, false)
        elseif out.skipped[1] then say(player, "No free crew: " .. out.skipped[1].name .. " is " .. out.skipped[1].why, false)
        else say(player, "No free crew in a crew base area", false) end
    end
end

-- ---------- one worker, one job (1 Dec 2026: the Crew economy window, 76_CrewEconomy) ----------
-- NPC Crew's profession for each trade (BanditsNPCStations.lua TYPE_BY_NAME, the survivor window's profession list)
local PROF_OF = { cooking = "Cook", chemistry = "Medic", mechanical = "Mechanic", electronics = "Electrician",
    science = "Scientist", farming = "Farmer", carpentry = "Builder", tailoring = "Tailor", reloading = "Reloader",
    smithing = "Blacksmith", hunting = "Hunter" }
M.TRADES = { "reloading", "hunting", "cooking", "chemistry", "science", "mechanical", "electronics", "carpentry",
    "tailoring", "smithing", "farming" }
M.TRADE_WORD, M.BENCH_LABEL = TRADE_WORD, BENCH

-- Gives one crew member a trade (a station type) or a base job (a JOBS key) through the doors the hourly pass
-- uses: a new trade first goes through NPC Crew's own profession switch (Production.SwitchTrade, the survivor
-- window's profession list), then giveTrade (bench, takeover of a parked bench, crate, standing order, Auto); a base
-- job goes through jobOpen + tryPair. The same console lines and halo as the pass. Returns ok, message, and for a
-- refusal its next step (the OPEN action), when it has one.
function M.assignOne(player, z, key)
    if mpClient() then return false, "Crew jobs work in single player only" end
    local a, why = jobApi()
    if not a then return false, why end
    local b = nil
    if z then pcall(function() b = BanditBrain.Get(z) end) end
    if type(b) ~= "table" then return false, "not loaded (too far away)" end
    local name = tostring(b.fullname or "?")
    local busy = busyWhy(a, z, b)
    if busy then return false, name .. " is " .. busy end
    local site, sk = baseOf(a, z)
    if not site then return false, name .. " isn't in a crew base area" end
    local entries = {}
    pcall(function() entries = a.Q.Collect(nil) or {} end)
    local out = { given = {}, idle = {}, skipped = {}, refused = {}, restocked = {}, stay = {} }
    local pass = { entries = entries, player = player, out = out, used = {}, taken = takenTiles(entries) }
    local ctx = { pass = pass, player = player, site = site, sk = sk, h = holders(a, entries), open = {}, blocked = {},
                  refusals = {} }
    local m = { b = b, z = z, uid = uidOf(b), name = name, tried = {}, lv = {} }
    if BENCH[key] then
        if stationOf(a, b) ~= key then
            local P = a.P
            local id = nil
            pcall(function() id = Bandit.Expertise[PROF_OF[key]] end)
            if not (id and isFn(P, "SwitchTrade")) then return false, "NPC Crew can't change the trade here" end
            local ok, on, msg = pcall(P.SwitchTrade, z, id)
            if not (ok and on == true) then
                local r = ok and msg or on
                if r == nil or r == "" then r = "no reason given" end
                return false, name .. ": NPC Crew didn't change the trade (" .. tostring(r) .. ")"
            end
            if z then pcall(function() b = BanditBrain.Get(z) or b end) end
            m.b = b
            print(LOG .. name .. ": trade changed to " .. (TRADE_WORD[key] or key) .. " (Crew economy window)")
        end
        m.st = stationOf(a, b)
        if m.st ~= key then return false, name .. ": the trade did not change" end
        local ok, word, why2, detail = pcall(giveTrade, a, ctx, m)
        if not ok then
            print(LOG .. name .. ": trade error " .. tostring(word))
            word, why2 = nil, "the trade could not be set up"
        end
        if word then given(out, m, word, detail)
        else out.idle[#out.idle + 1] = { uid = m.uid, name = name, why = why2 or "the trade could not be set up" } end
    else
        local job = nil
        for i = 1, #JOBS do if JOBS[i].key == key then job = JOBS[i] end end
        if not job then return false, "no such job: " .. tostring(key) end
        if jobOpen(a, ctx, job) then
            tryPair(a, ctx, job, m, out)
            if m.done then toolsFor(a, pass, z, b, job.prog) end        -- her tool for the new job, from base storage
        else
            local c = ctx.open[job.key] or {}
            out.idle[#out.idle + 1] = { uid = m.uid, name = name, why = c.why or (job.word .. " isn't available at this base"),
                                        act = c.act }
        end
    end
    report(player, out, false)
    local g = out.given[1]
    if g then return true, name .. " -> " .. g.word .. (g.detail and (" (" .. g.detail .. ")") or "") end
    local r = out.refused[1] or out.idle[1]
    return false, name .. ": " .. tostring(r and r.why or "no reason given"), r and r.act or nil
end

-- ---------- the pass, a step at a time (2 Dec 2026) ----------
-- King's log, 2 Dec 2026: this file's hourly pass took 424 ms in one frame (69's restock reading base storage inside
-- it, then the jobs), and most game hours cost 450-580 ms of hourly passes. A pass is now a list of steps: a member of
-- the trade step (her crate restocked, back to her bench or idle), the gathering of the free crew, a base of the job
-- step, a member of the tools step, the report. A click runs them all at once (M.run); the hourly pass first waits for
-- this hour's read of each crew base (75_CrewWork, a slice per tick; 69's restock and 54's labels use the same read),
-- then runs about CFG.SLICE_MS of steps a tick. The same steps in the same order: the same result.
CFG.SLICE_MS = 4       -- steps of the hourly pass a tick, by the clock (at least one step a tick)
CFG.SLEEP_EVERY = 3    -- while King sleeps or the game runs fast: the hourly pass every this many game hours
CFG.STALE_HOURS = 3    -- a pass still unfinished after this many game hours is dropped (that hour starts a new one)

local function worldHour()
    local w = 0
    pcall(function() w = getGameTime():getWorldAgeHours() end)
    return math.floor((tonumber(w) or 0) + 0.0001)
end

function M.newJob(a, player, auto, entries)
    local out = { given = {}, idle = {}, skipped = {}, refused = {}, restocked = {}, stay = {} }
    return { a = a, player = player, auto = auto, entries = entries, out = out, phase = "trade", i = 1,
             pass = { entries = entries, player = player, out = out, used = {} }, t = tradeStart() }
end

-- one step of a pass; true once the report is out. An error in the trade or tools step ends that step for the pass
-- (said on the console), as when each was one pcall
function M.jobStep(job)
    local a, pass, out = job.a, job.pass, job.out
    if job.phase == "trade" then
        local e = job.entries[job.i]
        if e ~= nil then
            job.i = job.i + 1
            local ok, err = pcall(tradeOne, a, pass, out, job.t, e)
            if ok then return false end
            print(LOG .. "trade workers error: " .. tostring(err))
            job.tradeFailed = true
        end
        job.benchIdle, job.benchOrder = {}, {}
        if not job.tradeFailed then job.benchIdle, job.benchOrder = tradeEnd(job.t) end
        job.phase = "gather"
        return false
    end
    if job.phase == "gather" then
        local sites, order = gather(a, job.entries, job.auto and FREE_AUTO or FREE_CLICK, out)
        local benchIdle, benchOrder = job.benchIdle, job.benchOrder
        for i = 1, #benchOrder do
            local sk = benchOrder[i]
            if not sites[sk] then sites[sk] = { site = benchIdle[sk].site, list = {} }; order[#order + 1] = sk end
            local l = sites[sk].list
            for j = 1, #benchIdle[sk].list do l[#l + 1] = benchIdle[sk].list[j] end
        end
        if #order > 0 then
            pass.taken = takenTiles(job.entries)
            job.h = holders(a, job.entries)
        end
        job.sites, job.order, job.phase, job.i = sites, order, "sites", 1
        return false
    end
    if job.phase == "sites" then
        local sk = job.order[job.i]
        if sk ~= nil then
            job.i = job.i + 1
            local ctx = { pass = pass, player = job.player, site = job.sites[sk].site, sk = sk, h = job.h,
                          open = {}, blocked = {}, refusals = {} }
            runSite(a, ctx, job.sites[sk].list, out)
            return false
        end
        job.phase, job.i = "tools", 1
        return false
    end
    if job.phase == "tools" then
        -- base-job crew with no tool for the job get one from base storage (also those given a job just now)
        local e = job.entries[job.i]
        if e ~= nil then
            job.i = job.i + 1
            local ok, err = pcall(toolOne, a, pass, e)
            if not ok then print(LOG .. "tools error: " .. tostring(err)); job.i = #job.entries + 1 end
            return false
        end
        job.phase = "report"
        return false
    end
    if job.phase == "report" then
        report(job.player, out, job.auto)
        job.phase = "done"
    end
    return true
end

-- the hourly pass under way (M._job) and its tick handler, on only while one runs
local tickOn, onJobTick = false, nil
local function jobOff()
    if not tickOn then return end
    tickOn = false
    pcall(function() Events.OnTick.Remove(onJobTick) end)
end
local function jobDrop()
    M._job = nil
    jobOff()
end

-- auto = the hourly pass (idle crew: relaxing or staying, quiet unless someone got a job). Returns the result, or nil. job: the
-- hourly pass finishing (its report goes out through here, so whatever wraps this function sees every pass's result).
-- A click or 82's Give a job while the hourly pass is under way: the pass now does the whole of it, that one stops.
function M.run(player, auto, job)
    if mpClient() then
        if not auto then
            say(player, "Crew jobs work in single player only", false)
            print(LOG .. "multiplayer, not run")
        end
        return nil
    end
    if type(job) == "table" and job.out then
        while not M.jobStep(job) do end
        return job.out
    end
    local a, why = jobApi()
    if not a then
        if not auto then say(player, "Crew jobs: " .. why, false) end
        note(why, auto)
        return nil
    end
    if M._job then jobDrop() end
    local entries = {}
    pcall(function() entries = a.Q.Collect(nil) or {} end)
    job = M.newJob(a, player, auto, entries)
    while not M.jobStep(job) do end
    return job.out
end

-- the steps up to the report by the clock, then the report through M.run. True once done.
local function jobSlice(job)
    local t0 = nowMs()
    while job.phase ~= "report" and job.phase ~= "done" do
        M.jobStep(job)
        if job.phase ~= "report" and nowMs() - t0 >= CFG.SLICE_MS then return false end
    end
    M.run(job.player, true, job)   -- M.run as it is now: 80_CrewPlanner's wrapper, when it wrapped it
    return true
end
local function jobGo(job)
    if M._job ~= job then return end
    local ok, done = pcall(jobSlice, job)
    if not ok then print(LOG .. "hourly pass error: " .. tostring(done)) end
    if not ok or done then jobDrop() end
    return ok and done
end
onJobTick = function()
    local job = M._job
    if not job then jobOff(); return end
    if job.ready then jobGo(job) end
end
-- the bases read: the first slice now (the whole pass when it fits) when the reads were in already, else from the
-- next tick (the tick that finished the last read has spent its share), the rest a slice per tick
local function jobRun(job, now)
    job.ready = true
    if now and (jobGo(job) or M._job ~= job) then return end
    if M._job ~= job then return end
    if not (type(Events) == "table" and type(Events.OnTick) == "table" and isFn(Events.OnTick, "Add")) then
        while M._job == job and not jobGo(job) do end   -- no tick to go on from: the rest now
        return
    end
    if not tickOn then
        tickOn = true
        pcall(function() Events.OnTick.Add(onJobTick) end)
    end
end

-- while King sleeps or the game runs fast (75_CrewWork's sleepy: King asleep, or the true speed multiplier above 1,
-- as NPC Crew's FastForward) the pass runs every CFG.SLEEP_EVERY game hours: an idle member waits up to that long
-- for a job, a trade worker's crate gets its next batches then. Nothing is kept from a skipped hour: each pass looks
-- at the crew as they are.
local lastRun = nil
local function restHour(now)
    if lastRun == nil or now < lastRun or now - lastRun >= CFG.SLEEP_EVERY then return false end
    local W = EmpireCrewWork
    local sleepy = false
    if isFn(W, "sleepy") then pcall(function() sleepy = W.sleepy(nil) == true end) end
    return sleepy
end

function M.hourly()
    if not M.isAuto() or mpClient() then return end
    local now = worldHour()
    local old = M._job
    if old then
        if now - (tonumber(old.hour) or now) < CFG.STALE_HOURS and now >= (tonumber(old.hour) or now) then
            return   -- the pass of an hour ago is still under way: it is this hour's pass too
        end
        jobDrop()
    end
    if restHour(now) then return end
    local player = nil
    pcall(function() player = getSpecificPlayer(0) end)
    if not player then return end
    local a, why = jobApi()
    if not a then note(why, true); return end
    local entries = {}
    pcall(function() entries = a.Q.Collect(nil) or {} end)
    lastRun = now
    local job = M.newJob(a, player, true, entries)
    job.hour = now
    M._job = job
    -- this hour's read of the crew bases first (75_CrewWork: a slice per tick; at once when already in)
    local W = EmpireCrewWork
    if not isFn(W, "afterReads") then jobRun(job, true); return end
    local sites = {}
    for i = 1, #entries do
        local e = entries[i]
        if e.zombie and not e.away then
            local site = nil
            pcall(function() site = baseOf(a, e.zombie) end)
            if type(site) == "table" then sites[#sites + 1] = site end
        end
    end
    local inHour = true
    local ok, err = pcall(W.afterReads, sites, player, function() jobRun(job, inHour) end)
    inHour = false
    if not ok then print(LOG .. "base read error: " .. tostring(err)); jobRun(job, true) end
end
M._lastRun = function(h) if h ~= nil then lastRun = (h ~= false) and h or nil end; return lastRun end

if type(Events) == "table" and type(Events.EveryHours) == "table" and type(Events.EveryHours.Add) == "function" then
    Events.EveryHours.Add(function()
        local ok, err = pcall(M.hourly)
        if not ok then print(LOG .. "hourly pass error: " .. tostring(err)) end
    end)
end

-- globals for the Empire menu (Numpad 0 > Base)
function EmpireQoL_CrewAutoJobs(player) return EmpireCrewJobs.run(player, false) end
function EmpireQoL_CrewAutoJobsToggle(player) return EmpireCrewJobs.toggleAuto(player) end

print("[EmpireQoL] Crew auto jobs loaded: the hourly pass and the Assign button (own trade first, then sorter, farmer,"
    .. " animal keeper, fisher, forester, water carrier; " .. CFG.MAX_PER_JOB
    .. " per job), hourly auto for relaxing or staying crew; surplus becomes Base reserve")
M.OPEN, M.GIVE = OPEN, GIVE
