-- EmpireQoL 81_CrewCatchUp.lua (client) -- 1 Dec 2026
-- King, 1 Dec 2026: "also teh crew away thing is kinda fucked beacuse they stop logging when im away... like do they
--   still do the jbo? didnt we say we can fake it by sure we dont render it but it all calculates after them rendering in?"
--
-- WHAT IT DOES. A crew member's body exists only while King is near her base. While he is away she does nothing: the
-- base is not loaded, NPC Crew's bench loop does not run, 75_CrewWork grants no work points. Now, when she loads again at
-- her base, the work days she missed are settled in one go, at the same rates as live work:
--   * a missed day = a game day with no work-point grant of hers (75 records each grant: m.gd) and on which she was not
--     loaded at all (this file stamps every loaded member every ten minutes: m.cu.day; before its first look, 75's
--     m.seen and grants stand in). The day she left and the day she came back are live days: what she had not spent when she left carries
--     into her next grant (75's carry), and the day she comes back is granted live.
--   * away = no body: a member counts as away whenever NPC Crew has no body of hers loaded (Squad.Collect gives no
--     zombie), also while King stands in the base and her post is just too far for NPC Crew to rebuild her.
--   * her needs: NPC Crew stops her needs while she has no body (shared/BanditsNPCNeeds.lua:56-70), so the base fed
--     nobody. A settled day charges them (needRates, the one place the bill is worked out): hunger and thirst rise at
--     NPC Crew's own rate, read from its tables (Needs.Rate, 1.2 and 2.0 a game hour in 3.14.93.1, times its sandbox
--     NeedsRateMult, Needs.lua:34, :156, :481), and when one reaches NPC Crew's eat point (Needs.GetCritical(), 70: a
--     worker's, Routine.lua:685; about 0.41 meals a day at NeedsRateMult 1; NPC Crew's needs not readable: nothing is
--     charged) she eats one food from base storage (NPC Crew's FoodRules: what she may eat, the one
--     to eat first; one piece is a full meal, -100, Programs.lua:5129) or drinks at one of the base's water spots (NPC
--     Crew's own spot list, "bathroom": every water source, Base.lua:974, :1144; clean ones only, its CleanWaterAt; a
--     well or a running tap costs nothing, a barrel or a sink's reserve gives NPC Crew's drink, 1.2 l x thirst / 100,
--     Routine.lua:1847). 84_CrewThirst (2 Dec 2026): 2 l a day, a drink paid by its litres (thirstDay). No food or no
--     water: the need keeps rising, and 75's own rule takes the day's
--     work (starving or parched at 90: no points that day; hungry or thirsty: lower wellbeing). Every meal, drink and
--     batch goes into 76's books on the day it was for (noteAte as an away meal / noteDrank / noteJob), so the averages
--     see those days and "meals a day each, near you" leaves the away meals out.
--   * each missed day gets 75's own daily grant (dayPoints: the same skill, wellbeing, bench and "too hungry / tired to
--     work" sum, with her hunger and thirst of that day; her other needs stay as she left),
--     and the points are spent the way her live picks spend them: her standing order and her trade's chain lines (75's
--     autoLines), taking turns after the last line, a line only while it is under its keep target, the cost of a batch
--     (75: goods x 10 / rate), the inputs of a pipeline line off base storage (75's canMake / liveCheck / pipeCharge,
--     the same takes as live), her trade's fallback line when a line is short, and at most DAY_BATCHES batches a day.
--     What is left of the last missed day's points joins her balance (at most the carry cap), as a live day's would.
--   * a batch's goods go into base storage, into the box the sorter picks for them (75's homeFor: EmpireSortAll's rules,
--     never a fridge) with room for the whole batch; no such box: the line stops for that day ("no room"). The mechanic's car salvage run comes with the
--     batch (pipeCharge), a scavenger's rare find is rolled once for each missed day they scavenged (as at 20:00 live).
--   * at most the last CAP_DAYS (7) missed days are settled: 75's ledger keeps 7 days and the crew window's averages are
--     7-day ones, so a longer absence pays a week of work, not a month that no window could show; and one settle stays
--     small (7 x a few batches per member).
--   * never twice: the member's record is stamped to today (m.cu.day) BEFORE anything is settled, the days still to
--     settle are saved with her record (m.cu.pend: the day reached, the points left, what was made) and moved on batch by
--     batch, so a save in the middle and a reload carry on where it stopped instead of starting again; a second
--     stream-in the same day finds nothing missed. Live work and the settle never share a day (granted days are skipped).
--   * spread over ticks like 75's base read: the settle waits for a base read started after she came back (item
--     references from before go stale when cells unload), then runs a batch at a time, about SLICE_MS of work a tick;
--     its OnTick handler is on only while a settle runs. A tick over SLOW_MS says so on the console.
--   * not settled, and why (docs/CREW-WORK.md "While you're away"): fishing (NPC Crew settles a fisher's missed casts
--     itself, Fishing.lua CatchUp); material lines (cook and other NPC Crew recipes: their inputs come from her crate
--     through NPC Crew's own take, with food ages and tools, nothing this file can copy); fresh meat from the hunter
--     (it would be minted fresh days late, into a box that is not cold); the forester (84_CrewAwayWork.lua fells her
--     trees); the farmer and animal keeper (their work is vanilla plants and animals, and vanilla already moves them on
--     with the clock while unloaded); junk breakdown, bird feeders and nitre beds (hourly chores of a loaded base).
--   * nothing spawns: no zombie, no NPC, no raid; items are only added to and taken from base storage. Singleplayer:
--     a multiplayer client does nothing (75's own rule).
-- One console line per settled member ([EmpireCrewCatchUp] Name: 62 h away, days 4-6, made ...; short of: ...), and one
-- short note for King when it is done ("While you were away: ..."), with the horde nights 74 ran meanwhile. The crew window shows it in the "Made today" tip.
-- Mock test: tests/chores/crewcatchup_test.lua.

if EmpireCrewCatchUp and EmpireCrewCatchUp._loaded then return end
EmpireCrewCatchUp = EmpireCrewCatchUp or {}
local M = EmpireCrewCatchUp
M._loaded = true

local TAG = "[EmpireCrewCatchUp] "
local EPS = 1e-6
local floor = math.floor

M.CFG = {
    CAP_DAYS = 7,        -- missed days settled at most (the last ones): 75's ledger and the window's averages are 7 days
    DAY_BATCHES = 72,    -- batches in one day at most: 24 h / 20 min (NPC Crew: time 1 x TimeMult 1/3 at a tier-1 bench)
    SLICE_MS = 4,        -- work a tick by the clock (as 75's base read)
    SLICE_STEPS = 40,    -- steps a tick at most (a batch or a day's grant is one), for a clock that steps too coarsely
    SLOW_MS = 20,        -- a tick that took longer says so on the console
    WAIT_TRIES = 36,     -- ten-minute looks to wait for her base's boxes to load (6 game hours); then unloaded lines skip
    HALO_LINES = 3,      -- members named in the note; the rest are counted
}
local NC_DRINK_L = 1.2   -- litres of a full drink (NPC Crew's DrinkAt, Routine.lua:1847: 1.2 x thirst / 100, at least 0.1)
local CFG = M.CFG

-- ---------- small helpers ----------
local function isFn(t, k) return type(t) == "table" and type(t[k]) == "function" end
local function W() return EmpireCrewWork end
local function CU() local w = W(); return type(w) == "table" and type(w._cu) == "table" and w._cu or nil end
local function mpClient() local mp = false; pcall(function() mp = isClient() == true end); return mp end
local function msNow() local t = 0; pcall(function() t = getTimestampMs() end); return tonumber(t) or 0 end
local function hoursNow() local h = nil; pcall(function() h = getGameTime():getWorldAgeHours() end); return tonumber(h) end
local function player0() local p = nil; pcall(function() p = getSpecificPlayer(0) end); return p end
local function clamp(v, lo, hi) if v < lo then return lo end if v > hi then return hi end return v end
local function firstName(nm) nm = tostring(nm or "?"); return nm:match("^(%S+)") or nm end

local function halo(msg)
    pcall(function()
        local p = player0()
        if not p then return end
        HaloTextHelper.addTextWithArrow(p, msg, "[br/]", false, HaloTextHelper.getColorGreen())
    end)
end

-- the brain of a loaded entry (its body's), else the roster's; nil for an away member (never BanditBrain.Get(nil))
local function liveBrain(e)
    local b = nil
    if e.zombie then pcall(function() b = BanditBrain.Get(e.zombie) end) end
    if type(b) ~= "table" then b = e.brain end
    return type(b) == "table" and b or nil
end

local function progOf(b) return type(b.program) == "table" and b.program.name or nil end

-- 63_CrewAutoJobs moved this trade worker off an idle bench onto a base job ("done for today"): still a trade worker
local function movedOff(uid, prog)
    local rec = nil
    pcall(function()
        local d = ModData.getOrCreate("EmpireCrewJobs")
        rec = type(d.moved) == "table" and d.moved[uid] or nil
    end)
    return type(rec) == "table" and (rec.prog == nil or rec.prog == prog)
end

-- her catch-up record inside 75's member record (saved with it)
local function recOf(m)
    if type(m.cu) ~= "table" then m.cu = {} end
    return m.cu
end

-- a day whose points 75 granted her (live, or by a look at the crew window)
local function granted(m, day)
    if type(m.gdFloor) == "number" and day <= m.gdFloor then return true end
    if type(m.gd) == "table" then for i = 1, #m.gd do if m.gd[i] == day then return true end end
    elseif type(m.day) == "number" and day <= m.day then
        return true   -- a record from before 75 kept the list: every day up to its last grant counts as granted
    end
    return false
end
M.granted = granted

-- the last day she was here before today: our stamp (every ten minutes she is loaded). Before this file's first look at
-- her, 75's records: the last day its hourly pass saw her or her points were granted, before today (on the day she is
-- back 75's hourly pass may run before this look and stamp today: that must not hide the days she missed)
local function lastDay(m, today)
    local a = type(m.cu) == "table" and tonumber(m.cu.day) or nil
    if a then return a end
    local best = nil
    local s = tonumber(m.seen)
    if s and s < today then best = s end
    for _, g in ipairs(type(m.gd) == "table" and m.gd or {}) do
        if type(g) == "number" and g < today and (best == nil or g > best) then best = g end
    end
    if best == nil and type(m.day) == "number" and m.day < today then best = m.day end
    return best
end

-- a made list ({ [line] = n }) in plain words, by line name (75's madeText)
local function madeWords(st, made)
    local w = W()
    local reg = (type(w) == "table" and type(w.REG) == "table" and st and w.REG[st]) or {}
    local keys = {}
    for name, n in pairs(made or {}) do
        if (tonumber(n) or 0) > 0 then
            local at = #keys + 1
            for i = 1, #keys do if name < keys[i] then at = i; break end end
            table.insert(keys, at, name)
        end
    end
    local parts = {}
    for _, name in ipairs(keys) do
        local n = made[name]
        local line = reg[name]
        local word = (type(line) == "table" and line.word) or name
        parts[#parts + 1] = (type(line) == "table" and line.ammo) and (n .. " x " .. word) or (n .. " " .. word)
    end
    return table.concat(parts, ", ")
end
M.madeWords = madeWords

-- days as plain text: "day 4", "days 4-6", "days 2, 4-5" (a day granted meanwhile is left out)
function M.span(days)
    local runs, i = {}, 1
    while i <= #days do
        local j = i
        while j < #days and days[j + 1] == days[j] + 1 do j = j + 1 end
        runs[#runs + 1] = (i == j) and tostring(days[i]) or (days[i] .. "-" .. days[j])
        i = j + 1
    end
    return ((#days == 1) and "day " or "days ") .. table.concat(runs, ", ")
end

-- a short good's plain words from 75's reason ("short of nitre (needs 38, base has 4)" -> "nitre")
local function shortWord(why)
    why = tostring(why or "")
    return why:match("^short of ([^%(]+)") and (why:match("^short of ([^%(]+)"):gsub("%s+$", "")) or why
end

-- a perishable food (fresh meat): never minted days late
local PERISH = {}
local function perishable(ft)
    if PERISH[ft] ~= nil then return PERISH[ft] end
    local y = false
    pcall(function()
        local it = instanceItem(ft)
        if it and instanceof(it, "Food") then
            local off = tonumber(it:getOffAgeMax())
            y = off ~= nil and off < 1e8
        end
    end)
    PERISH[ft] = y
    return y
end

-- ---------- her needs on a day she was away ----------
-- NPC Crew's NeedsRateMult, read as its own rateMult reads it (Needs.lua:156-190): a world rule, the sandbox option, the
-- sandbox table; 0..5
local function needsMult()
    local v = nil
    pcall(function()
        local st = BanditsNPC.OptStore and BanditsNPC.OptStore()
        if type(st) == "table" and type(st.NeedsRateMult) == "number" then v = st.NeedsRateMult end
    end)
    if v == nil then
        pcall(function()
            local opt = getSandboxOptions():getOptionByName("BanditsNPC.NeedsRateMult")
            if opt then v = tonumber(opt:getValue()) end
        end)
    end
    if v == nil then pcall(function() v = tonumber(BanditsNPC.Opt("NeedsRateMult", 1.0)) end) end
    if v == nil or v ~= v then v = 1.0 end
    return clamp(v, 0, 5)
end
-- THE BILL FOR A DAY AWAY, in one place: a game day's rise of hunger and thirst and the point she eats or drinks at,
-- all read from NPC Crew's own tables (Needs.Rate, Needs.GetCritical() / Needs.Critical, NeedsRateMult as NPC Crew reads
-- it). 3.14.93.1: 1.2 and 2.0 an hour, eat at 70 (a worker's; 40 while relaxing): about 0.41 meals and 0.69 drinks a day
-- at NeedsRateMult 1. 76's hungerModel shows the same numbers in the window. 2 Dec 2026 (King: "Realistic, 2 a day"):
-- with 84_CrewHunger a day's hunger is its DAY_PTS (140: two meals of 1,100 kcal), whatever NeedsRateMult is (0 still
-- means needs off), and a meal is paid in calories (mealOf below). nil when NPC Crew's needs cannot be read: nothing is
-- charged.
local function needRates()
    local N = type(BanditsNPC) == "table" and BanditsNPC.Needs or nil
    if type(N) ~= "table" or type(N.Rate) ~= "table" then return nil end
    local h, t = tonumber(N.Rate.hunger), tonumber(N.Rate.thirst)
    local at = nil
    if isFn(N, "GetCritical") then pcall(function() at = tonumber(N.GetCritical()) end) end
    at = at or tonumber(N.Critical)
    if not (h and t and at and at > 0) then return nil end
    local mult = needsMult()
    local hDay, tDay = h * mult * 24, t * mult * 24
    local H, Th = EmpireCrewHunger, EmpireCrewThirst
    if isFn(H, "dayRise") then pcall(function() hDay = tonumber(H.dayRise()) or hDay end) end
    if isFn(Th, "dayRise") then pcall(function() tDay = tonumber(Th.dayRise()) or tDay end) end   -- 2 l a day
    return { hunger = hDay, thirst = tDay, at = at }
end
M.needRates = needRates

-- may she eat this (NPC Crew's FoodRules; without them: a food that fills and is not rotten)
local function mayEat(b)
    local FR = type(BanditsNPC) == "table" and BanditsNPC.FoodRules or nil
    return function(it)
        local ok = false
        pcall(function()
            if not instanceof(it, "Food") then return end
            if isFn(FR, "MayEat") then ok = FR.MayEat(it, b, true) == true; return end
            ok = (tonumber(it:getHungChange()) or 0) < 0 and not it:isRotten()
        end)
        return ok
    end
end
-- the base's foods (the types whose first item is food), once a settle
local function foodTypes(job, bc)
    if job.foods then return job.foods end
    local list = {}
    for ft, e in pairs(bc.byType or {}) do
        local r = type(e) == "table" and type(e.refs) == "table" and e.refs[1] or nil
        local y = false
        if type(r) == "table" and r.it ~= nil then pcall(function() y = instanceof(r.it, "Food") end) end
        if y then list[#list + 1] = ft end
    end
    table.sort(list)
    job.foods = list
    return list
end
-- one meal of hers out of base storage: the food NPC Crew would have her eat first (FoodRules.EatsBefore: soonest to
-- spoil, then its rank, then the smallest); its full type, or nil (nothing she may eat)
local function pickType(job, bc, ok)
    local FR = BanditsNPC.FoodRules
    local best, bestD = nil, nil
    for _, ft in ipairs(foodTypes(job, bc)) do
        local e = bc.byType[ft]
        local it = nil
        for _, r in ipairs((type(e) == "table" and type(e.refs) == "table") and e.refs or {}) do
            if type(r) == "table" and r.it ~= nil and ok(r.it) then it = r.it; break end
        end
        if it then
            local d = { ft = ft }
            pcall(function()
                d.left = FR.LeftDays(it); d.rank = FR.EatRank(it); d.val = -(tonumber(it:getHungChange()) or 0)
            end)
            local first = bestD == nil
            if not first then pcall(function() first = FR.EatsBefore(d, bestD) == true end) end
            if first then best, bestD = ft, d end
        end
    end
    return best
end
local function eatOne(job, bc)
    local ok = mayEat(job.b)
    local best = pickType(job, bc, ok)
    if not best then return nil end
    return CU().takeItem(bc, best, ok) ~= nil and best or nil
end

-- 84_CrewHunger: one meal of hers out of base storage, by calories (her hunger x KCAL_PT): piece after piece in NPC Crew's
-- order (pickType), the last only in part when it holds more than she still needs (84's eatPart, the vanilla way: the
-- rest stays in the box). Each piece booked in 76 as an away meal with its calories (a part: calories only). Returns the
-- hunger points it is worth (100 for a food with no calories, NPC Crew's own meal) and the pieces touched (0: nothing
-- she may eat).
local function mealOf(job, bc, h)
    local H, cu, b, p = EmpireCrewHunger, CU(), job.b, job.p
    local Ec = EmpireCrewEconomy
    local ok = mayEat(b)
    local need = h * H.KCAL_PT
    local ate, n, max = 0, 0, (type(H.CFG) == "table" and tonumber(H.CFG.ITEMS_MAX)) or 40
    while n < max and ate < need - 0.5 do
        local ft = pickType(job, bc, ok)
        if not ft then break end
        local it = isFn(cu, "peekItem") and cu.peekItem(bc, ft, ok) or nil
        local kc = it and H.kcalOf(it) or nil
        local part = kc and H.eatPart(it, need - ate, kc) or nil
        if part then
            ate, n = ate + part, n + 1
            if isFn(Ec, "noteAte") then pcall(Ec.noteAte, b, ft, true, p.d, part, true) end
            break
        end
        local got = cu.takeItem(bc, ft, ok)
        if got == nil then break end
        n = n + 1
        local k = H.kcalOf(got)
        if isFn(Ec, "noteAte") then pcall(Ec.noteAte, b, ft, true, p.d, k) end
        if not k then return 100, n end
        ate = ate + k
    end
    return H.points(ate), n
end
local function realistic()
    local H = EmpireCrewHunger
    return isFn(H, "points") and isFn(H, "eatPart") and isFn(H, "kcalOf") and tonumber(H.KCAL_PT) ~= nil
end

-- the base's water spots (NPC Crew's own list for the base: "bathroom", every water source, Base.lua:46, :974, :1144),
-- the clean ones (its CleanWaterAt, as its ThirstFilter, Routine.lua:1690-1697), the water object on each, once a settle.
-- Until 2 Dec 2026 this read a "water" list NPC Crew doesn't have: nobody drank on days away.
local function waterSpots(job)
    if job.water then return job.water end
    local list = {}
    pcall(function()
        local Bs, R = BanditsNPC.Base, BanditsNPC.Routine
        local spots = isFn(Bs, "SpotsCached") and Bs.SpotsCached(job.site) or nil
        if type(spots) ~= "table" and isFn(Bs, "Spots") then spots = Bs.Spots(job.site) end
        local cell = getCell()
        for _, s in ipairs((type(spots) == "table" and type(spots.bathroom) == "table") and spots.bathroom or {}) do
            local clean = true
            if isFn(R, "CleanWaterAt") then pcall(function() clean = R.CleanWaterAt(s) == true end) end
            local sq = clean and cell:getGridSquare(s.x, s.y, s.z or 0) or nil
            if sq then
                local objs = sq:getObjects()
                for i = 0, objs:size() - 1 do
                    local o = objs:get(i)
                    if Bs.P.water(o) then list[#list + 1] = o; break end
                end
            end
        end
    end)
    job.water = list
    return list
end
-- one drink from a source, taken as NPC Crew's DrinkAt takes it (Routine.lua:1832-1880; a fixture: drainNonVessel
-- :1786): the litres drunk (0: none)
local function drinkAt(o, liters)
    local W = BanditsNPC.Water
    local got = 0
    pcall(function()
        if isFn(W, "IsVessel") and W.IsVessel(o) then
            if isFn(W, "HasFluid") and not W.HasFluid(o) then return end
            if isFn(W, "IsEndless") and W.IsEndless(o) then got = liters; return end   -- a well: the engine fills it
            local have = tonumber(o:getFluidContainer():getAmount()) or 0
            local move = math.min(liters, have)
            if move <= 0 then return end
            local tmp = o:moveFluidToTemporaryContainer(move)
            if tmp and FluidContainer and FluidContainer.DisposeContainer then FluidContainer.DisposeContainer(tmp) end
            got = move
            return
        end
        local piped, ownFc = false, false
        pcall(function() piped = o:getProperties():has(IsoFlagType.waterPiped) == true end)
        pcall(function() ownFc = o:getFluidContainer() ~= nil end)
        if not (piped or ownFc) then got = liters; return end   -- a lake, a river, a pond
        if isFn(W, "HasFluid") and not W.HasFluid(o) then return end
        if o.hasWater and not o:hasWater() then return end
        local used = tonumber(o:useFluid(liters)) or 0
        if used > 0 then got = math.min(used, liters) end
    end)
    return got
end
-- a drink at the first spot that gives any: its litres (0: no water at any spot)
local function drinkOne(job, thirst)
    local liters = math.max(0.1, floor(NC_DRINK_L * clamp(thirst, 0, 100) + 0.5) / 100)
    for _, o in ipairs(waterSpots(job)) do
        local l = drinkAt(o, liters)
        if l > 0 then return l end
    end
    return 0
end
-- 84_CrewThirst is loaded: a day's thirst is 2 l, a drink is paid by its litres
local function realWater()
    local Th = EmpireCrewThirst
    return isFn(Th, "points") and isFn(Th, "dayRise")
end

-- horde nights 74 has set off so far (EmpireHordeNight), or nil
local function hordes()
    local n = nil
    pcall(function() n = tonumber(EmpireHordeNight.state().count) end)
    return n
end

-- =====================================================================================================================
-- ---------- the settles in progress (one at a time, a batch per step) ----------
local Q = {}          -- jobs in order
local QBY = {}        -- by uid
local done = {}       -- settled in this pass, for the note
local ticking, onTick = false, nil
M._q = Q

local function startTicking()
    if ticking then return end
    ticking = true
    pcall(function() Events.OnTick.Add(onTick) end)
end
local function stopTicking()
    if not ticking then return end
    ticking = false
    pcall(function() Events.OnTick.Remove(onTick) end)
end
function M.ticking() return ticking end

local function dropJob(job)
    for i = #Q, 1, -1 do if Q[i] == job then table.remove(Q, i) end end
    QBY[job.uid] = nil
end

-- the note for King once every settle of the pass is in
local function noteKing()
    if #done == 0 then return end
    local shown, hn = 0, 0
    for _, s in ipairs(done) do hn = math.max(hn, tonumber(s.hordes) or 0) end
    if hn > 0 then
        halo("While you were away: " .. (hn == 1 and "a horde night" or (hn .. " horde nights")) .. " came to the base")
    end
    for _, s in ipairs(done) do
        if shown < CFG.HALO_LINES then
            shown = shown + 1
            local t = "While you were away: " .. firstName(s.name) .. " made " .. (s.text ~= "" and s.text or "nothing")
            if s.short ~= "" then t = t .. " (short of " .. s.short .. ")" end
            halo(t)
        end
    end
    if #done > shown then halo("While you were away: " .. (#done - shown) .. " more worked (crew window)") end
    for i = #done, 1, -1 do done[i] = nil end
end

-- ---------- one settle ----------
-- the plan she works from: her standing order, then her trade's chain lines the base needs (75's wrapPick)
local function fullPlan(job, bc)
    local w = W()
    local plan = job.b.prodPlan
    local full = {}
    for i = 1, #plan do full[i] = plan[i] end
    if bc and w.pipelinesOn() and isFn(w, "autoLines") then
        local ok, extra = pcall(w.autoLines, bc, job.st, plan)
        if ok and type(extra) == "table" then for i = 1, #extra do full[#full + 1] = extra[i] end end
    end
    return full
end

-- the stock of a good, as her pick reads it: NPC Crew's own count (first ask in this settle) plus what this settle
-- made, or the base index if that says more (another member's settle filed some since). unsure: a box not loaded.
local function stockOf(job, bc, ft)
    local s = job.stock[ft]
    if s == nil then
        local have, unsure = 0, false
        pcall(function()
            local h, u = BanditsNPC.Production.StockOf(job.site, ft, job.z)
            have, unsure = tonumber(h) or 0, u == true
        end)
        s = { n = have, unsure = unsure }
        job.stock[ft] = s
    end
    local cu = CU()
    local idx = (bc and cu) and cu.unitsOf(bc, ft) or 0
    return math.max(s.n + (job.made[ft] or 0), tonumber(idx) or 0), s.unsure
end

-- what stopped a line, kept for the console line and the window: a good the base ran out of ("short of"), or another
-- reason (a note: fresh meat, boxes not loaded)
local function shortNote(p, key, why)
    p.short = type(p.short) == "table" and p.short or {}
    if not p.short[key] then p.short[key] = why end
end
local function otherNote(p, key, why)
    p.notes = type(p.notes) == "table" and p.notes or {}
    if not p.notes[key] then p.notes[key] = why end
end

-- the next batch of the day: entry, line, recipe -- or nil (her day is over)
local function pickOne(job, bc)
    local w, cu, p = W(), CU(), job.p
    local st = job.st
    local full = fullPlan(job, bc)
    local work, lines = {}, {}
    for i = 1, #full do
        local e = full[i]
        if type(e) == "table" then
            local line, r = cu.lineOf(st, e.name)
            if line then work[#work + 1] = e; lines[e] = { line = line, r = r } end
        end
    end
    if #work == 0 then return nil end
    local start = 1
    for k = 1, #work do if work[k].name == p.last then start = k + 1 end end
    local pipes = w.pipelinesOn()
    local tier = 1
    pcall(function() tier = tonumber(BanditsNPC.Production.StationTier(job.b)) or 1 end)
    local shorts = 0
    for k = 0, #work - 1 do
        local e = work[((start - 1 + k) % #work) + 1]
        local L = lines[e]
        local line, r = L.line, L.r
        local cost = w.costOf(line, r, 1)
        local skip = job.skip[e.name]
        if line.only and not line.live then
            -- a pipeline line while pipelines are off: never offered
        elseif skip then
            -- stopped earlier in this settle (no room, not in this game, fresh meat)
        elseif cost > p.bal + EPS then
            -- not enough points left today
        elseif (r.minTier or 1) > tier then
            -- her bench is too low for it
        else
            local have, unsure = stockOf(job, bc, r.output)
            if unsure then
                otherNote(p, "storage", "some base boxes were not loaded")
            elseif have < (tonumber(e.target) or 0) then
                if line.pipe and pipes and bc then
                    local ok, why = w.canMake(bc, e.name, cu.batchOf(r, 1))
                    if ok then return e, line, r end
                    shorts = shorts + 1
                    shortNote(p, e.name, shortWord(why))
                else
                    return e, line, r
                end
            end
        end
    end
    -- short of inputs: her trade's fallback line (from nothing), as live
    if shorts > 0 and isFn(w, "fallbackOf") then
        local fbName, fl, fr = w.fallbackOf(st)
        if fl and not job.skip[fbName] and w.costOf(fl, fr, 1) <= p.bal + EPS then
            local entry = nil
            for i = 1, #full do if type(full[i]) == "table" and full[i].name == fbName then entry = full[i] end end
            entry = entry or { name = fbName, target = w.keepOf(st, fbName) or 20 }
            local have, unsure = stockOf(job, bc, fr.output)
            if not unsure and have < (tonumber(entry.target) or 0) then return entry, fl, fr end
        end
    end
    return nil
end

-- one batch: its goods need a home, then its points and inputs are taken, then the goods go in
local function batch(job, bc, e, line, r)
    local w, cu, p = W(), CU(), job.p
    local m, b, z, st = job.m, job.b, job.z, job.st
    local count = cu.batchOf(r, 1)
    if perishable(r.output) then
        job.skip[e.name] = true
        otherNote(p, "meat|" .. e.name, (line.word or e.name) .. " (fresh: hunted only live)")
        return false
    end
    local first = nil
    pcall(function() first = instanceItem(r.output) end)
    if first == nil then job.skip[e.name] = true; return false end
    local dst = w.homeFor(bc, first)
    if not (dst and cu.roomFor(dst.c, cu.weightOf(first) * count)) then
        job.skip[e.name] = true
        shortNote(p, "room|" .. r.output, "room in base storage")
        return false
    end
    if line.pipe and w.pipelinesOn() then
        local ok, why = w.liveCheck(bc, e.name, count)
        if not ok then
            job.skip[e.name] = true   -- taken since the count: this line rests for the rest of the settle day
            p.rest = type(p.rest) == "table" and p.rest or {}
            p.rest[e.name] = true
            shortNote(p, e.name, shortWord(why))
            return false
        end
    end
    -- the charge, as 75's M.charge: the cost off the day's points
    local cost = count * 10 / line.rate
    p.bal = p.bal - cost
    p.last, p.wk = e.name, true
    -- pipelines on: inputs off base storage, the ledger, the car salvage run (75's pipeCharge, the same takes as live).
    -- Her "today" fields are kept: these are past days.
    local used = nil
    if w.pipelinesOn() and isFn(w, "pipeCharge") then
        local keep = { m.scavDay, m.scavWords, m.carDay, m.carToday, m.made, m.rep }
        local made0 = type(m.made) == "table" and (m.made["car parts"] or 0) or 0
        m.made = { ["car parts"] = made0 }
        local ok, res = pcall(w.pipeCharge, b, { name = e.name, output = r.output, count = count }, z, st, line, m,
            count, cost, p.d)
        local cars = (tonumber(m.made["car parts"]) or 0) - made0
        m.scavDay, m.scavWords, m.carDay, m.carToday, m.made, m.rep = keep[1], keep[2], keep[3], keep[4], keep[5], keep[6]
        if ok then used = res else print(TAG .. "could not take a batch's inputs: " .. tostring(res)) end
        if cars > 0 then p.made["car parts"] = (p.made["car parts"] or 0) + cars end
        if line.scav then p.scav = true end
    end
    -- the goods (NPC Crew's Update mints a batch's goods; here they go straight into base storage)
    local its, got = { first }, 0
    for _ = 2, count do
        local it = nil
        pcall(function() it = instanceItem(r.output) end)
        if it then its[#its + 1] = it end
    end
    local put = {}
    for _, it in ipairs(its) do
        local ok = false
        pcall(function() ok = dst.c:AddItem(it) ~= nil end)
        if ok then got = got + 1; put[#put + 1] = it end
    end
    cu.indexAdd(bc, r.output, dst, put)
    p.made[e.name] = (p.made[e.name] or 0) + got
    job.made[r.output] = (job.made[r.output] or 0) + got
    p.n = (p.n or 0) + 1
    -- the crew economy's books (as 75's TakeInputs wrapper hands every batch to 76), on the day it was made
    local Ec = EmpireCrewEconomy
    if type(Ec) == "table" and isFn(Ec, "noteJob") then
        pcall(Ec.noteJob, b, { name = e.name, output = r.output, count = got, inputs = type(used) == "table" and used or {} },
            st, z, p.d)
    end
    return true
end

-- the end of a settled day: a rare find for a scavenging day, as 75 rolls one at 20:00
local function endDay(job, bc)
    local cu, p = CU(), job.p
    if p.scav and job.st and isFn(cu, "rareFind") then
        local ok, f = pcall(cu.rareFind, bc, { m = job.m, st = job.st, b = job.b, z = job.z }, p.d, nil)
        if ok and type(f) == "table" then p.finds = (p.finds or 0) + 1 end
    end
    p.scav, p.rest = nil, nil
    for k in pairs(job.skip) do job.skip[k] = nil end
    p.i, p.g, p.n = p.i + 1, false, 0
end

-- the settle is over: the rest of the points, the last day's level, the console line, her record for the window
local function finishJob(job)
    local cu, p, m = CU(), job.p, job.m
    if p.wk then cu.growSkill(m, job.b, job.st); p.wk = false end
    local rest = clamp(p.bal or 0, 0, (W().CFG and W().CFG.CARRY_CAP) or 10)
    m.bal = (tonumber(m.bal) or 0) + rest
    local function words(t)
        local out = {}
        for _, why in pairs(type(t) == "table" and t or {}) do
            local have = false
            for _, s in ipairs(out) do if s == why then have = true end end
            if not have then out[#out + 1] = why end
        end
        table.sort(out)
        return table.concat(out, ", ")
    end
    local shorts, notes = words(p.short), words(p.notes)
    local offs = {}
    for why, n in pairs(type(p.off) == "table" and p.off or {}) do offs[#offs + 1] = why .. " " .. n .. " day" .. (n > 1 and "s" or "") end
    table.sort(offs)
    local text = madeWords(job.st, p.made)
    local d1, d2 = p.days[1], p.days[#p.days]
    local hn = tonumber(p.hordes) or 0
    print(TAG .. tostring(m.name or job.name) .. ": " .. (p.away and (p.away .. " h away") or "away") .. ", " .. M.span(p.days)
        .. " settled, made " .. (text ~= "" and text or "nothing")
        .. ((p.finds or 0) > 0 and (", " .. p.finds .. " rare find" .. (p.finds > 1 and "s" or "")) or "")
        .. ", ate " .. (p.ate or 0) .. ", drank " .. (p.drank or 0)
        .. (#offs > 0 and (", no work: " .. table.concat(offs, ", ")) or "")
        .. (hn > 0 and (", " .. hn .. " horde night" .. (hn > 1 and "s" or "") .. " meanwhile") or "")
        .. "; short of: " .. (shorts ~= "" and shorts or "nothing")
        .. (notes ~= "" and ("; not made: " .. notes) or ""))
    local c = recOf(m)
    c.last = { from = d1, to = d2, span = M.span(p.days), away = p.away, made = p.made, text = text, short = shorts,
               notes = notes, ate = p.ate or 0, drank = p.drank or 0, finds = p.finds or 0, hordes = hn, h = cu.hourNow() }
    c.pend = nil
    done[#done + 1] = { name = m.name or job.name, text = text, short = shorts, hordes = hn }
    dropJob(job)
end

-- 84_CrewHunger: her hunger over a day away: it rises by the day's hunger, and every time it reaches the eat point she eats
-- a meal (two a day at 140 a day and 70); storage short of food: she stays hungry the rest of the day. Her hunger at the
-- day's end.
local function hungerDay(job, bc, r)
    local p = job.p
    local R = math.max(0, tonumber(r.hunger) or 0)
    local h = clamp(tonumber(p.nd.hunger) or 0, 0, 100)
    for _ = 1, 12 do
        if h >= r.at then
            local pts, n = mealOf(job, bc, h)
            if (n or 0) > 0 then p.ate = (p.ate or 0) + 1 end
            h = math.max(0, h - (tonumber(pts) or 0))
            if h >= r.at then shortNote(p, "food", "food"); break end
        end
        if R <= 0 then break end
        local rise = math.min(R, r.at - h)
        h, R = h + rise, R - rise
    end
    return clamp(h + R, 0, 100)
end

-- 84_CrewThirst: the member's thirst over a day away: it rises by the day's thirst (2 l), and every time it reaches the
-- drink point the member drinks at the base's spots, paid by the litres got (a barrel running dry pays part, and the
-- next spot is tried); no water at any spot: thirsty the rest of the day. Each drink booked in 76 in litres.
local function thirstDay(job, r)
    local p, b, Th, Ec = job.p, job.b, EmpireCrewThirst, EmpireCrewEconomy
    local R = math.max(0, tonumber(r.thirst) or 0)
    local t = clamp(tonumber(p.nd.thirst) or 0, 0, 100)
    for _ = 1, 32 do
        if t >= r.at then
            local l = drinkOne(job, t)
            if l <= 0 then shortNote(p, "water", "water"); break end
            p.drank = (p.drank or 0) + 1
            if isFn(Ec, "noteDrank") then pcall(Ec.noteDrank, b, p.d, l) end
            t = math.max(0, t - (tonumber(Th.points(l)) or 0))
        else
            if R <= 0 then break end
            local rise = math.min(R, r.at - t)
            t, R = t + rise, R - rise
        end
    end
    return clamp(t + R, 0, 100)
end

-- her hunger and thirst over a day she was away (NPC Crew's rise), her meal and drink when one reaches the eat point,
-- booked in 76 on that day (a meal as an away meal); her needs for the day's grant (the rest as she left them). NPC
-- Crew's needs not readable: nothing charged, her needs stay as she left them (said once)
local saidNoNeeds = false
local function feedDay(job, bc)
    local p, b = job.p, job.b
    local r = needRates()
    p.nd = type(p.nd) == "table" and p.nd or {}
    if not r then
        if not saidNoNeeds then
            saidNoNeeds = true
            print(TAG .. "NPC Crew's needs (Needs.Rate, GetCritical) could not be read: no food or water charged for days away")
        end
        local nd0 = CU().needsOf(b)
        nd0.hunger, nd0.thirst = tonumber(p.nd.hunger) or nd0.hunger, tonumber(p.nd.thirst) or nd0.thirst
        return nd0
    end
    local h = clamp((tonumber(p.nd.hunger) or 0) + r.hunger, 0, 100)
    local t = clamp((tonumber(p.nd.thirst) or 0) + r.thirst, 0, 100)
    local Ec = EmpireCrewEconomy
    if realistic() then
        h = hungerDay(job, bc, r)
    elseif h >= r.at then
        local ft = eatOne(job, bc)
        if ft then
            h = math.max(0, h - 100)
            p.ate = (p.ate or 0) + 1
            if isFn(Ec, "noteAte") then pcall(Ec.noteAte, b, ft, true, p.d) end
        else
            shortNote(p, "food", "food")
        end
    end
    if realWater() then
        t = thirstDay(job, r)
    elseif t >= r.at then
        local l = drinkOne(job, t)
        if l > 0 then
            t = math.max(0, t - 100)
            p.drank = (p.drank or 0) + 1
            if isFn(Ec, "noteDrank") then pcall(Ec.noteDrank, b, p.d, l) end
        else
            shortNote(p, "water", "water")
        end
    end
    p.nd.hunger, p.nd.thirst = h, t
    local nd = CU().needsOf(b)
    nd.hunger, nd.thirst = h, t
    return nd
end

-- one step: a day's grant, or one batch, or the end of a day; true when the settle is over
local function step(job)
    local cu, p = CU(), job.p
    local bc = W()._bc[job.key]
    if not bc then job.phase = "read"; return false end   -- never a batch without the base's read (inputs, a home)
    if p.i > #p.days then finishJob(job); return true end
    if not p.g then
        -- a day she worked counts toward her next level at the next day's grant (75's grant): the settle's own days,
        -- and her last live day before the first one (the grant that would have counted it never ran)
        p.d = p.days[p.i]
        local m = job.m
        if p.i == 1 and type(m.worked) == "number" and m.worked > (tonumber(m.skDay) or -1) and m.worked < p.d then
            m.skDay = m.worked
            cu.growSkill(m, job.b, m.wst or job.st)
        end
        if p.wk then cu.growSkill(m, job.b, job.st); p.wk = false end
        local nd = feedDay(job, bc)
        local pts, _, _, _, off = cu.dayPoints(job.d, m, job.b, job.z, p.d, job.st, nd)
        local cap = (W().CFG and W().CFG.CARRY_CAP) or 10
        p.bal = clamp(tonumber(p.bal) or 0, -cap, cap) + (tonumber(pts) or 0)
        if off then p.off = type(p.off) == "table" and p.off or {}; p.off[off] = (p.off[off] or 0) + 1 end
        if isFn(cu, "noteGranted") and not granted(m, p.d) then cu.noteGranted(m, p.d) end   -- paid once: never again
        p.g, p.n = true, 0
        return false
    end
    if (p.n or 0) >= CFG.DAY_BATCHES then endDay(job, bc); return false end
    local e, line, r = pickOne(job, bc)
    if not e then endDay(job, bc); return false end
    batch(job, bc, e, line, r)
    return false
end

-- the bodies NPC Crew has loaded now (a member with none is away), read once a tick while a settle runs
local function loadedNow()
    local set = {}
    pcall(function()
        local entries = BanditsNPC.Squad.Collect(nil) or {}
        for i = 1, #entries do
            local e = entries[i]
            if e.zombie and not e.away then set[e.zombie] = true end
        end
    end)
    return set
end
-- still the member we settle: NPC Crew still has this body of hers loaded, and it is hers (a recycled body is someone
-- else's)
local function stillHere(job, here)
    if not here[job.z] then return false end
    local b = nil
    if job.z then pcall(function() b = BanditBrain.Get(job.z) end) end
    return b == job.b
end

-- before the batches: a base read started after she came back, then her base's boxes loaded
local function prepare(job)
    local w, cu = W(), CU()
    if job.phase == "read" then
        if job.asked then return false end
        job.asked = true
        local joined = w._reads[job.key] ~= nil   -- a read already running may have started before she was back
        w.whenRead(job.site, player0(), function(bc)
            job.asked = false
            if not bc then job.phase = "drop"; return end
            if joined then joined = false; job.phase = "read"; return end
            job.phase = "go"
        end, true)
        return false
    end
    if job.phase == "go" then
        local bc = w._bc[job.key]
        if not bc then job.phase = "drop"; return false end
        -- her lines' goods must be countable (NPC Crew counts every box near the beacon; one unloaded = not sure)
        local p = job.p
        local unsure = false
        for _, e in ipairs(fullPlan(job, bc)) do
            local line, r = cu.lineOf(job.st, type(e) == "table" and e.name or nil)
            if line and r then
                local _, u = stockOf(job, bc, r.output)
                if u then unsure = true end
            end
        end
        if unsure and (p.waits or 0) < CFG.WAIT_TRIES then
            p.waits = (p.waits or 0) + 1
            job.phase = "wait"
            return false
        end
        job.phase = "run"
        return true
    end
    return job.phase == "run"
end

onTick = function()
    local t0 = msNow()
    local steps = 0
    local ok, err = pcall(function()
        local here = loadedNow()
        while #Q > 0 and steps < CFG.SLICE_STEPS do
            local job = Q[1]
            if not stillHere(job, here) then
                dropJob(job)                       -- gone again: her saved progress waits for her next return
            elseif job.phase ~= "run" then
                prepare(job)
                if job.phase == "drop" or job.phase == "wait" then dropJob(job)
                elseif job.phase ~= "run" then break end   -- the read runs a slice per tick (75)
            else
                steps = steps + 1
                step(job)
            end
            if msNow() - t0 >= CFG.SLICE_MS then break end
        end
    end)
    if not ok then
        -- never half paid twice: the job comes off; her saved progress stays and is picked up at the next look
        print(TAG .. "settle error: " .. tostring(err))
        if Q[1] then dropJob(Q[1]) end
    end
    local dt = msNow() - t0
    if dt > CFG.SLOW_MS then print(TAG .. "a settle tick took " .. dt .. " ms (" .. steps .. " steps)") end
    if #Q == 0 then
        stopTicking()
        noteKing()
    end
end
M._tick = function() if onTick then onTick() end end

-- ---------- the ten-minute look: stamp who is here, find who came back ----------
-- why she has nothing to settle, or nil (st and site when she has); a second value true: the reason may pass (her
-- base not found yet while the area loads)
local function eligible(b, z, uid)
    local w, cu = W(), CU()
    -- asleep on 81_CrewSleep's night plan (NPC Crew's shift plan: NPCRoutine in bed until 6:00): the job they hold by
    -- day, as 63 and 80 read it, so coming back at night still settles the days missed
    local prog = nil
    if isFn(EmpireCrewSleep, "dayProg") then pcall(function() prog = EmpireCrewSleep.dayProg(b) end) end
    prog = prog or progOf(b)
    if prog == "NPCFish" then return "fishing (NPC Crew settles a fisher's missed casts itself)" end
    if not (prog == "NPCWork" or movedOff(uid, prog)) then return "not at a bench (" .. tostring(prog or "no job") .. ")" end
    if not w.isOn() then return "crew work days are off" end
    local st = cu.stationOf(b)
    if not (st and type(w.REG) == "table" and w.REG[st]) then return "no work lines at this station" end
    if type(b.prodPlan) ~= "table" or #b.prodPlan == 0 then return "no standing order" end
    local site = cu.siteOf(z)
    if not site then return "not at a base", true end
    return nil, st, site
end

-- she is back with missed days: stamped now, the days saved, the settle queued
local function plan(e, b, z, uid, m, d, last, today, nowH)
    local c = recOf(m)
    local days = {}
    for day = math.max(last + 1, today - CFG.CAP_DAYS), today - 1 do
        if not granted(m, day) then days[#days + 1] = day end
    end
    local awayH = (tonumber(c.h) and nowH) and floor(nowH - c.h + EPS) or nil
    local hn = hordes()
    local hAway = (hn and tonumber(c.hc)) and math.max(0, hn - c.hc) or 0
    c.day, c.h, c.hc = today, nowH, hn        -- stamped first: a second look, a reload never pays these days again
    if #days == 0 then return end
    local why, again = eligible(b, z, uid)
    if why and not again then
        print(TAG .. tostring(m.name or b.fullname) .. ": " .. (awayH and (awayH .. " h away") or "away") .. ", nothing"
            .. " settled: " .. why)
        return
    end
    local nd = W()._cu.needsOf(b)
    c.pend = { days = days, i = 1, g = false, bal = 0, made = {}, away = awayH, st = W()._cu.stationOf(b),
               nd = { hunger = nd.hunger, thirst = nd.thirst }, hordes = hAway }
end

local function queue(e, b, z, uid, m, d)
    if QBY[uid] then return end
    local cu = CU()
    local c = recOf(m)
    local p = c.pend
    local why, st, site = eligible(b, z, uid)
    if why == "not at a base" and (p.waits or 0) < CFG.WAIT_TRIES then
        p.waits = (p.waits or 0) + 1          -- her base may not be found yet while the area loads: the next look tries
        return
    end
    if why or st ~= p.st then
        print(TAG .. tostring(m.name or b.fullname) .. ": the rest of the settle is dropped: "
            .. (why or ("station changed to " .. tostring(st))))
        c.pend = nil
        return
    end
    local job = { uid = uid, b = b, z = z, m = m, d = d, st = st, site = site, key = cu.siteKey(site), p = p,
                  name = b.fullname, phase = "read", stock = {}, made = {}, skip = {} }
    for k in pairs(type(p.rest) == "table" and p.rest or {}) do job.skip[k] = true end
    Q[#Q + 1] = job
    QBY[uid] = job
    startTicking()
end

function M.ready()
    if mpClient() then return false end
    local w, cu = W(), CU()
    if not (cu and isFn(w, "isOn") and isFn(w, "today")) then return false end
    local B = BanditsNPC
    return type(B) == "table" and type(B.Squad) == "table" and isFn(B.Squad, "Collect")
end

function M.watch()
    if not M.ready() then return end
    local w, cu = W(), CU()
    local d = cu.store()
    local today = w.today()
    local nowH = hoursNow()
    if not (d and today) then return end
    local entries = {}
    pcall(function() entries = BanditsNPC.Squad.Collect(nil) or {} end)
    for i = 1, #entries do
        local e = entries[i]
        local z = (e.zombie and not e.away) and e.zombie or nil
        if z then
            local b = liveBrain(e)
            local uid = b and cu.uidOf(b) or nil
            local m = uid and d.members[uid] or nil
            if type(m) == "table" then
                local c = recOf(m)
                if c.pend == nil then
                    local last = lastDay(m, today)
                    if last and today - last >= 2 then
                        plan(e, b, z, uid, m, d, last, today, nowH)
                    else
                        c.day, c.h, c.hc = today, nowH, hordes()
                    end
                end
                if type(c.pend) == "table" then queue(e, b, z, uid, m, d) end
            end
        end
    end
end

-- for the crew window: the settle of a member in the last day ({ from, to, span, away, text, short, finds, h }), or nil
function M.lastOf(m)
    local last = (type(m) == "table" and type(m.cu) == "table" and type(m.cu.last) == "table") and m.cu.last or nil
    if not last then return nil end
    local now = hoursNow()
    if now and tonumber(last.h) and now - last.h > 24 then return nil end
    return last
end

-- the window's words for it: "days 4-6 (62 h away): 30 x 5.56x45mm, 12 nails; short of gunpowder"
function M.text(last)
    if type(last) ~= "table" then return nil end
    local span = last.span or ((last.from == last.to) and ("day " .. tostring(last.from))
        or ("days " .. tostring(last.from) .. "-" .. tostring(last.to)))
    return span .. (last.away and (" (" .. last.away .. " h away)") or "") .. ": "
        .. ((last.text and last.text ~= "") and last.text or "nothing made")
        .. ((last.short and last.short ~= "") and ("; short of " .. last.short) or "")
        .. ((last.notes and last.notes ~= "") and ("; not made: " .. last.notes) or "")
end

-- a game loaded: nothing queued from before (her saved progress is picked up at the next look)
function M.reset()
    for i = #Q, 1, -1 do Q[i] = nil end
    for k in pairs(QBY) do QBY[k] = nil end
    for i = #done, 1, -1 do done[i] = nil end
    stopTicking()
end

if type(Events) == "table" and not mpClient() then
    pcall(function() Events.EveryTenMinutes.Add(function()
        local ok, err = pcall(M.watch)
        if not ok then print(TAG .. "look error: " .. tostring(err)) end
    end) end)
    pcall(function() Events.OnGameStart.Add(M.reset) end)
end
print("[EmpireQoL] Crew catch-up: missed work days are settled when a crew member is back at the base (at most "
    .. CFG.CAP_DAYS .. " days)")
