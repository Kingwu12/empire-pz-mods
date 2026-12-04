-- Empire QoL - Crew economy (1 Dec 2026): one window for the whole crew -- who does what, how well they are, what
-- they make, what the base feeds them -- and the controls to change it.
-- King: "make sure we have good UI too almost like a economy game like show me what input im putting like what food
--        consuming and shit and what output im getting and make sure the central UI allows me to control each and the
--        economy well liek just directly who is doing what job and see their stats and conditions and also assign them
--        and see how much they produce and what they produce"
--
-- WHAT NPC CREW DID (3.14.93.1, read in its source):
--   * A crew member eats one food item per meal: NPCRoutine (shared/BanditsNPCPrograms.lua:5046 / :5076) calls
--     Routine.EatFromInventory(zombie) (shared/BanditsNPCRoutine.lua:2298, returns the item's name) or
--     Routine.EatFromContainer(square, zombie) (:2422, returns true); both take the item out with container:Remove and
--     then call Storage.TellServerRemoved(container, item) (:2353 / :2589; shared/BanditsNPCStorage.lua:3203), and the
--     meal sets her hunger back with Needs.Reduce(..., 100). She drinks with Routine.DrinkFromInventory (:1727, a sip
--     from a bottle) or Routine.DrinkAt (:1832, a tap, a barrel, a rain collector). All are called through the
--     BanditsNPC.Routine / BanditsNPC.Storage tables at call time, so a wrapper placed at load sees every call.
--   * Her trade is NPC Crew's profession (brain.exp, Production.GetStationType :1337); the survivor window changes it
--     with Production.SwitchTrade(zombie, Bandit.Expertise[name]) (:6855). Her standing order is Production.Plan /
--     SetPlanTarget (:6677) / MovePlanItem (:6703). There was no screen with the whole crew, and nothing counted food.
-- WHAT THIS FILE DOES (single player; nothing per frame; books in ModData "EmpireCrewEconomy"):
--   1. THE BOOKS, per game day (7 days kept + today): food eaten by item (the item's full type, read from the
--      TellServerRemoved call inside the eat call -- counted, not estimated; a meal whose item was not seen is booked
--      as "food (kind not seen)"), drinks of water, materials used and goods made per trade (every batch that starts,
--      handed over by 75_CrewWork's TakeInputs wrapper: EmpireCrewEconomy.noteJob), and what each worker made.
--   2. DATA (pure, tested): workerRows() -- one row per crew member: job, trade and bench, trade skill and progress,
--      wellbeing and its reasons, work points, status (working / short / idle / resting / unwell / away and why), made
--      today and in 7 days; economy(days) -- inputs, outputs, net per item for today and a 7-day average, food eaten vs
--      food in base storage (days left); totals(); planRows / lineChoices / jobChoices.
--      2b (1 Dec, the production chains): chains(player) -- 75's chainStatus cleaned up for the screen (plain labels,
--      numbers, the bottleneck stage marked), or the reason there are none (pipelines off / an error, said once);
--      fallbackChains() -- today's from-nothing work as one chain per trade when there are no chains; wantedList(),
--      finds() -- 75's "bring back" list and rare finds; stockRows() -- one row per good, soonest to run out first;
--      memberInfo() -- her job chip, status line and dot, what she is short of, her rare finds; lineUses().
--      2c (1 Dec, the Economy tab; King: "just have a what goes into the pipeline and what comes out... make things
--      simple and clear"): flow(chains, econ) -- what goes in (food as one line in meals a day and the days the food
--      the crew eat lasts, crewEats; water as one line; each chain's materials that no step makes, a line per chain)
--      and what comes out (one line per good, a good made by two steps merged), a day as the 7-day average with
--      today beside it; chainRows(chains, rows, player) -- each chain as one row of steps with their rates, the
--      slowest link (75's bottleneck, else the first step nobody works) with its reason and, when King has something
--      to do, its button (stepFor: the Animals tab, Best jobs, 63's forest-area tool); a trade with no chains starts
--      with who works it.
--   2d (1 Dec, the Hands off tab): handsOff(player) -- 79_CrewHandsOff's status as lines: its state and one sentence,
--      what only King can do (a box to place, a pen two crew bases share, a pen with no keeper) with the button that
--      helps, then the crates, the pens and what was filed lately; handsOffToggle(player) -- its switch.
--   3. CONTROLS: assign(player, uid, job) -- a trade or a base job through 63_CrewAutoJobs.assignOne, the very doors
--      the hourly auto-jobs pass uses (NPC Crew's profession switch, then bench, takeover, crate, standing order, Auto;
--      or the base job's order), same console line and halo; setTarget / moveLine / addLine on her standing order
--      through NPC Crew's own plan calls. A refusal comes back as the reason, never as an error. runStep(player, step)
--      -- a chain row's button: a member's step through runSetup, the base's own with no member, its later answer
--      shown on the Economy tab (showStep, 78). "Best jobs" (the window's tab row, the Empire menu) is
--      EmpireCrewPlanner.open (80_CrewPlanner).
--   4. THE WINDOW is 78_CrewEconomyUI (Crew | Economy | Stock | Hands off). EmpireCrewWork.openReport(player) (the Empire menu's
--      button) calls EmpireCrewEconomy.open, which 78 defines.
--
-- DESIGN: the references studied for the window are internal only and are never named in this repo.
-- PERFORMANCE: the hooks add one table write per meal, drink or batch. The window reads this data on open, on a tab
--   switch, after an action and at most every few game minutes while it is open (one Squad.Collect, a few table reads
--   per worker, one chainStatus, the plan of the selected worker; her lines' stock is NPC Crew's StockOf, read at most
--   every 5 s per item); food in storage reads the Empire base index (31_BaseCache) without a rebuild, except one fresh
--   read when the window opens.
-- NOT VERIFIED in the engine: that the eat / drink wrappers fire in the live mod (read in its source: the calls go
--   through the tables); the assign path in the live mod (63's giveTrade is played in its mock test only); food items
--   the crew won't eat are left out of "food in storage" only through NPC Crew's BanditsNPC.FoodRules (mocked; without
--   it every food counts); a day with the game closed still counts.

EmpireCrewEconomy = EmpireCrewEconomy or {}
local M = EmpireCrewEconomy

local TAG = "[EmpireCrewEconomy] "
local STORE = "EmpireCrewEconomy"
local floor = math.floor

M.CFG = {
    DAYS = 7,            -- the average is over the last DAYS whole days
    KEEP_DAYS = 8,       -- days kept in the books (today and the 7 before)
    STOCK_MS = 5000,     -- "have N" in her standing order is read from base storage at most this often per item
    TOP = 3,             -- goods named in the header
    LOW_DAYS = 3,        -- food for fewer days than this shows red
    FULL_HOURS = 20,     -- a day with at least this many hourly crew samples counts for "meals a day each, near you"
    NEAR_LOW = 0.6,      -- below this share of crew-time near you, the food line says the crew were mostly out of range
    FOOD_CARD_DAYS = 5,  -- Hands off: food for fewer days than this is a card that needs you, with the Best jobs button
    FOOD_RED_DAYS = 2,   -- ... and below this the card is red
}
local CFG = M.CFG

-- NPC Crew programs: what the window calls them, and the base job key 63 uses for each
local PROG_WORD = { NPCHaul = "sorting", NPCFarm = "farming", NPCLivestock = "animal keeping", NPCFish = "fishing",
    NPCForest = "forester", NPCWater = "water carrying", NPCGuard = "guarding", NPCCompanion = "following you",
    NPCRelax = "relaxing", NPCStay = "staying put", NPCBoil = "boiling water", NPCRoutine = "eating or sleeping" }
local PROG_JOB = { NPCHaul = "haul", NPCFarm = "farm", NPCLivestock = "livestock", NPCFish = "fish", NPCForest = "forest",
    NPCWater = "water" }
local WORKING = { NPCWork = true, NPCBoil = true, NPCHaul = true, NPCFarm = true, NPCLivestock = true, NPCFish = true,
    NPCForest = true, NPCWater = true, NPCGuard = true }

-- ---------- small helpers ----------
local function isFn(t, k) return type(t) == "table" and type(t[k]) == "function" end

local function mpClient()
    local mp = false
    pcall(function() mp = isClient() == true end)
    return mp
end

local function fmt1(v)
    v = tonumber(v) or 0
    local r = floor(v * 10 + 0.5) / 10
    if r == floor(r) then return tostring(floor(r)) end
    return string.format("%.1f", r)
end
M.fmt1 = fmt1

local function nowMs()
    local t = 0
    pcall(function() t = getTimestampMs() end)
    return tonumber(t) or 0
end

local function uidOf(b)
    local u = type(b) == "table" and (b.npcUid or b.id) or nil
    return u ~= nil and tostring(u) or nil
end

local function Prod()
    local B = BanditsNPC
    return type(B) == "table" and type(B.Production) == "table" and B.Production or nil
end

local function Work() return type(EmpireCrewWork) == "table" and EmpireCrewWork or nil end
local function Jobs() return type(EmpireCrewJobs) == "table" and EmpireCrewJobs or nil end

local function brainOf(z)
    local b = nil
    if z then pcall(function() b = BanditBrain.Get(z) end) end
    return type(b) == "table" and b or nil
end

-- game day (day 1 = the world's first day): 75's clock when it is there
local function curDay()
    local W = Work()
    if isFn(W, "today") then return W.today() end
    local w, t = nil, nil
    pcall(function() local gt = getGameTime(); w = gt:getWorldAgeHours(); t = gt:getTimeOfDay() end)
    if type(w) ~= "number" or type(t) ~= "number" then return nil end
    return floor((w - t) / 24 + 0.5) + 1
end
M.today = curDay

-- a key or an item id as plain words: "Base.GunPowder" -> "Gun Powder", "bullet_heads" -> "Bullet heads"
function M.readable(v)
    local s = tostring(v or "")
    s = s:gsub("^%a[%w_]*%.", "")
    s = s:gsub("[_%-]+", " ")
    s = s:gsub("(%l)(%u)", "%1 %2")
    s = s:gsub("%s+", " ")
    s = s:gsub("^ ", "")
    s = s:gsub(" $", "")
    if s == "" then return "?" end
    return string.upper(s:sub(1, 1)) .. s:sub(2)
end

-- an item's name as the game shows it
local LABEL = {}
function M.label(ft)
    if ft == "?" then return "food (kind not seen)" end
    local l = LABEL[ft]
    if l then return l end
    local nm = nil
    pcall(function()
        local si = getScriptManager():FindItem(ft)
        nm = si and si:getDisplayName()
    end)
    if type(nm) == "string" and nm ~= "" then l = nm else l = M.readable(ft) end
    LABEL[ft] = l
    return l
end

-- ---------- 1. the books ----------
local function store()
    local d = nil
    pcall(function() d = ModData.getOrCreate(STORE) end)
    if type(d) ~= "table" then return nil end
    if type(d.days) ~= "table" then d.days = {} end
    if type(d.who) ~= "table" then d.who = {} end
    return d
end
M.state = store

local function dayRec(d, day)
    local k = tostring(day)
    local r = d.days[k]
    if type(r) ~= "table" then
        r = { ate = {}, drank = 0, used = {}, made = {}, got = {} }
        d.days[k] = r
    end
    if type(r.got) ~= "table" then r.got = {} end
    return r
end

-- the day a booking goes to: today, or an earlier day still on the books (81_CrewCatchUp books a day a crew member was
-- away on that day); nil for a day the books no longer keep or a day still to come
local function bookDay(day)
    local today = curDay()
    day = tonumber(day) or today
    if not (today and day) or day > today or day <= today - CFG.KEEP_DAYS then return nil end
    return floor(day)
end

local function bump(t, k, n) t[k] = (tonumber(t[k]) or 0) + n end

-- what one crew member made, per day (the window's "made in 7 days")
local function bumpWho(d, brain, day, ft, n)
    local uid = uidOf(brain)
    if not uid then return end
    d.who[uid] = type(d.who[uid]) == "table" and d.who[uid] or {}
    local per = d.who[uid]
    local dk = tostring(day)
    per[dk] = type(per[dk]) == "table" and per[dk] or {}
    bump(per[dk], ft, n)
end

-- drops days older than the books keep
function M.prune(today)
    local d = store()
    today = today or curDay()
    if not (d and today) then return end
    local cut = today - CFG.KEEP_DAYS
    local drop = {}
    for k in pairs(d.days) do if (tonumber(k) or 0) <= cut then drop[#drop + 1] = k end end
    for i = 1, #drop do d.days[drop[i]] = nil end
    for uid, per in pairs(d.who) do
        if type(per) == "table" then
            local gone = {}
            local any = false
            for k in pairs(per) do if (tonumber(k) or 0) <= cut then gone[#gone + 1] = k else any = true end end
            for i = 1, #gone do per[gone[i]] = nil end
            if not any then d.who[uid] = nil end
        end
    end
end

-- a batch started (75_CrewWork's TakeInputs wrapper): its goods made, its materials used. day: the day it counts for
-- (81_CrewCatchUp: a day she was away), else today
function M.noteJob(brain, job, st, zombie, day)
    if type(job) ~= "table" then return false end
    local d, today = store(), bookDay(day)
    if not (d and today) then return false end
    local r = dayRec(d, today)
    local n = tonumber(job.count) or 0
    local ft = job.output
    if type(ft) == "string" and n > 0 then
        local key = tostring(st or "other")
        r.made[key] = type(r.made[key]) == "table" and r.made[key] or {}
        bump(r.made[key], ft, n)
        bumpWho(d, brain, today, ft, n)
    end
    if type(job.inputs) == "table" then
        for k, c in pairs(job.inputs) do
            if type(k) == "string" and (tonumber(c) or 0) > 0 then bump(r.used, k, tonumber(c)) end
        end
    end
    return true
end

-- goods the crew gathered for free (no inputs), by base job: jobKey "fish", "forest", "farm", "livestock", "water",
-- "forage", ...; water as fullType "water" in drinks' worth. day as noteJob's. Without a brain (whose work?) or with a
-- count that is not a positive number it books nothing.
function M.noteGathered(brain, jobKey, fullType, n, day)
    n = tonumber(n)
    if type(brain) ~= "table" or not uidOf(brain) then return false end
    if not (n and n > 0 and n < math.huge and type(fullType) == "string" and fullType ~= "") then return false end
    local d, today = store(), bookDay(day)
    if not (d and today) then return false end
    local r = dayRec(d, today)
    local key = tostring(jobKey or "other")
    r.got[key] = type(r.got[key]) == "table" and r.got[key] or {}
    bump(r.got[key], fullType, n)
    bumpWho(d, brain, today, fullType, n)
    return true
end

-- away: a meal charged for time the member spent out of range (a catch-up, not NPC Crew's own meal): booked like any
-- meal, and also counted in r.ateAway so "meals a day each, near you" leaves it out. day as noteJob's (81_CrewCatchUp
-- books each meal on the day it was for). kcal (2 Dec 2026, 84_CrewHunger): the calories eaten, booked in r.kcal (and
-- r.kcalAway for an away meal) beside the count; noItem: only part of a piece was eaten, so no piece is counted.
function M.noteAte(brain, ft, away, day, kcal, noItem)
    local d, today = store(), bookDay(day)
    if not (d and today) then return false end
    local r = dayRec(d, today)
    if not noItem then
        bump(r.ate, type(ft) == "string" and ft or "?", 1)
        if away then r.ateAway = (tonumber(r.ateAway) or 0) + 1 end
    end
    kcal = tonumber(kcal)
    if kcal and kcal > 0 then
        r.kcal = (tonumber(r.kcal) or 0) + kcal
        if away then r.kcalAway = (tonumber(r.kcalAway) or 0) + kcal end
    end
    return true
end

-- ---------- who was near you (1 Dec 2026) ----------
-- King: "it just doesnt look sright beacuse right now wit like over a dozen crew its showing consuming0.8 food a day".
-- NPC Crew 3.14.93.1 (read in its source): a member's hunger rises Rate.hunger = 1.2 a game hour times the sandbox
-- NeedsRateMult (shared/BanditsNPCNeeds.lua:34, :481), and the member eats one item at Needs.GetCritical() = 70, or 40
-- while relaxing (shared/BanditsNPCRoutine.lua:685-690); the meal takes hunger back down by 100 (shared/BanditsNPCPrograms.lua
-- :5047 / :5129). So one member eats about once every 2.4 game days (70 / 1.2 = 58 hours), not once a day. And hunger only
-- rises while the member's body exists (shared/BanditsNPCNeeds.lua:5-12, BodySeen): out of range the time is skipped.
-- The meals counted are all of them (the only two eat calls are hooked); the number is low because of those two rules.
-- So every game hour the books note who is near you (NPC Crew's own list, Squad.Collect: a body that is not away), and the
-- food line says how much of the time the crew were near you, how often each eats near you, and what the whole crew eats
-- at home.

-- NPC Crew's hunger as numbers: { rate, mult, crit, perDay (meals a game day of one member near you), every (game days
-- between two meals, nil when needs are off) }, or nil without NPC Crew. NeedsRateMult is read the way NPC Crew reads it
-- (rateMult, shared/BanditsNPCNeeds.lua:158): a world rule in its OptStore, the live sandbox option, then SandboxVars;
-- 0..5. High affinity slows it to as little as 0.6 times (shared/BanditsNPCAffinity.lua:107), so "about".
function M.hungerModel()
    local B = BanditsNPC
    local N = type(B) == "table" and B.Needs or nil
    if type(N) ~= "table" then return nil end
    -- 2 Dec 2026: with 84_CrewHunger the crew eat two meals a day by calories; its model says so (realistic = true)
    if isFn(EmpireCrewHunger, "model") then
        local ok, m = pcall(EmpireCrewHunger.model)
        if ok and type(m) == "table" then return m end
    end
    local rate = type(N.Rate) == "table" and tonumber(N.Rate.hunger) or nil
    local crit = nil
    if isFn(N, "GetCritical") then pcall(function() crit = tonumber(N.GetCritical()) end) end
    crit = crit or tonumber(N.Critical)
    if not (rate and crit and crit > 0) then return nil end
    local mult = nil
    if isFn(B, "OptStore") then
        pcall(function() local st = B.OptStore(); if type(st) == "table" then mult = tonumber(st.NeedsRateMult) end end)
    end
    if mult == nil then
        pcall(function()
            local o = getSandboxOptions():getOptionByName("BanditsNPC.NeedsRateMult")
            if o then mult = tonumber(o:getValue()) end
        end)
    end
    if mult == nil and isFn(B, "Opt") then pcall(function() mult = tonumber(B.Opt("NeedsRateMult", 1.0)) end) end
    if mult == nil or mult ~= mult then mult = 1 end
    mult = math.max(0, math.min(5, mult))
    local perDay = rate * mult * 24 / crit
    return { rate = rate, mult = mult, crit = crit, perDay = perDay, every = perDay > 0 and (1 / perDay) or nil }
end

-- one hourly sample into the day's books: r.hrs (samples), r.crewH (members on the roster), r.nearH (members near you,
-- the ones whose hunger runs). Single player; false when NPC Crew's list can't be read.
function M.noteHour(today)
    if mpClient() then return false end
    local Q = type(BanditsNPC) == "table" and BanditsNPC.Squad or nil
    if not isFn(Q, "Collect") then return false end
    local d = store()
    today = today or curDay()
    if not (d and today) then return false end
    local list = nil
    pcall(function() list = Q.Collect(nil) end)
    if type(list) ~= "table" then return false end
    local crew, near = 0, 0
    for _, e in ipairs(list) do
        if type(e) == "table" then
            crew = crew + 1
            if e.zombie and not e.away then near = near + 1 end
        end
    end
    local r = dayRec(d, today)
    r.hrs = (tonumber(r.hrs) or 0) + 1
    r.crewH = (tonumber(r.crewH) or 0) + crew
    r.nearH = (tonumber(r.nearH) or 0) + near
    -- once a session: NPC Crew's hunger as this game has it (nothing else prints NeedsRateMult)
    if not M._saidHunger then
        M._saidHunger = true
        local m = M.hungerModel()
        if m and not m.realistic then
            print(TAG .. "NPC Crew hunger: " .. fmt1(m.rate) .. " a game hour x NeedsRateMult " .. fmt1(m.mult) .. ", a meal at "
                .. fmt1(m.crit) .. (m.every and (": each member near you eats about once every " .. fmt1(m.every) .. " days")
                    or ": needs are off, the crew never eat")
                .. "; " .. near .. " of " .. crew .. " crew near you this hour")
        end
    end
    return true, near, crew
end

-- a drink; litres (84_CrewThirst measures every drink): r.water litres, r.wn drinks with litres. A drink without litres
-- (booked before 84_CrewThirst, or not readable) counts as OLD_DRINK_L in litresOf.
function M.noteDrank(brain, day, litres)
    local d, today = store(), bookDay(day)
    if not (d and today) then return false end
    local r = dayRec(d, today)
    r.drank = (tonumber(r.drank) or 0) + 1
    litres = tonumber(litres)
    if litres and litres >= 0 then
        r.water = (tonumber(r.water) or 0) + litres
        r.wn = (tonumber(r.wn) or 0) + 1
    end
    return true
end
-- the litres drunk on a day's record: the measured litres, and NPC Crew's drink of 1.2 l (Routine.lua:1847, the unit
-- 84_CrewLedger has always counted water in) for each drink booked without litres
M.OLD_DRINK_L = 1.2
function M.litresOf(r)
    if type(r) ~= "table" then return 0 end
    local n, wn = tonumber(r.drank) or 0, tonumber(r.wn) or 0
    return (tonumber(r.water) or 0) + math.max(0, n - wn) * M.OLD_DRINK_L
end

-- the crew's water, the ONE set of numbers every window shows (King, 2 Dec 2026: "what the windows say must match what
-- the crew do"): perDay, the litres the whole crew drink a game day, is read by the Water tile, the Hands off card or
-- line, the Economy tab's Water row and the header line, and nothing works out its own. With 84_CrewThirst it is its
-- model (2 l a member, 0 when NPC Crew's needs are off), else the books' average (today's before a whole day). today:
-- litres drunk so far today (the books). Stock, days left and taps / well from 84_CrewThirst's read.
function M.waterOf(today, avg, fresh)
    local w = { today = tonumber(today) or 0, avg = tonumber(avg) }
    local Th = EmpireCrewThirst
    if isFn(Th, "days") then
        local ok, wd = pcall(Th.days, fresh)
        if ok and type(wd) == "table" then
            w.realistic, w.crew, w.needL, w.stockL, w.endless, w.endlessWhat, w.read, w.daysLeft =
                true, wd.crew, wd.needL, wd.litres, wd.endless, wd.endlessWhat, wd.read, wd.days
        end
    end
    if w.realistic and tonumber(w.crew) then w.perDay = tonumber(w.needL) or 0
    else w.perDay = w.avg or ((w.today > 0) and w.today or nil) end
    return w
end

-- the eat / drink wrappers. zArg: which argument is the zombie. ate(r1): did she eat / drink.
M._eat = nil
function M.wrapEat(orig, zArg, ate)
    local function eat(...)
        local ctx = { fts = {}, kcal = {} }
        local prev = M._eat
        M._eat = ctx
        local ok, r1, r2, r3 = pcall(orig, ...)
        M._eat = prev
        if not ok then error(r1, 0) end
        if ate(r1) then
            local b = brainOf((select(zArg, ...)))
            pcall(function()
                if #ctx.fts == 0 then M.noteAte(b, "?") end
                for i = 1, #ctx.fts do M.noteAte(b, ctx.fts[i], nil, nil, ctx.kcal[i]) end
            end)
        end
        return r1, r2, r3
    end
    return eat
end

-- 84_CrewThirst books the drinks it wraps itself, in litres (EmpireCrewThirst._busy while NPC Crew's call runs)
function M.wrapDrink(orig, zArg, drank)
    local function drink(...)
        local r1, r2, r3 = orig(...)
        local Th = EmpireCrewThirst
        if drank(r1) and not (type(Th) == "table" and Th._busy) then pcall(M.noteDrank, brainOf((select(zArg, ...)))) end
        return r1, r2, r3
    end
    return drink
end

-- inside an eat call, the item NPC Crew takes out is the meal (and its calories, read as it leaves)
function M.wrapRemoved(orig)
    local function removed(container, item, ...)
        local ctx = M._eat
        if ctx and item then
            pcall(function()
                local ft = item:getFullType()
                if type(ft) == "string" then
                    ctx.fts[#ctx.fts + 1] = ft
                    local k = nil
                    pcall(function() k = tonumber(item:getCalories()) end)
                    if ctx.kcal then ctx.kcal[#ctx.fts] = k end
                end
            end)
        end
        return orig(container, item, ...)
    end
    return removed
end

local function isTrue(v) return v == true end
local function notNil(v) return v ~= nil end
local function notFalse(v) return v ~= false end

-- wraps each NPC Crew call once (a second load finds its own wrapper); returns the names hooked and the names missing
function M.installHooks()
    local B = BanditsNPC
    local hooked, missing = {}, {}
    if mpClient() or type(B) ~= "table" then return hooked, { "NPC Crew" } end
    M._w = M._w or {}
    local function wrap(tbl, tname, name, maker)
        if not isFn(tbl, name) then missing[#missing + 1] = tname .. "." .. name; return end
        local key = tname .. "." .. name
        if not (M._w[key] and tbl[name] == M._w[key]) then
            local w = maker(tbl[name])
            M._w[key] = w
            tbl[name] = w
        end
        hooked[#hooked + 1] = key
    end
    local R, St = B.Routine, B.Storage
    wrap(R, "Routine", "EatFromInventory", function(f) return M.wrapEat(f, 1, notNil) end)
    wrap(R, "Routine", "EatFromContainer", function(f) return M.wrapEat(f, 2, isTrue) end)
    wrap(R, "Routine", "DrinkFromInventory", function(f) return M.wrapDrink(f, 1, notNil) end)
    wrap(R, "Routine", "DrinkAt", function(f) return M.wrapDrink(f, 1, notFalse) end)
    wrap(St, "Storage", "TellServerRemoved", M.wrapRemoved)
    return hooked, missing
end

-- ---------- food in the base ----------
local FOOD = {}   -- full type -> true / false, once known
local function isFoodType(ft, rec)
    local f = nil
    pcall(function()
        local c = type(rec) == "table" and type(rec.containers) == "table" and rec.containers[1] or nil
        local it = c and c:getFirstTypeRecurse(ft) or nil
        if it then f = instanceof(it, "Food") == true end
    end)
    return f
end

-- does the crew eat this kind of food? (1 Dec 2026, King: "food in base lasts N days" counted only from food the crew
-- actually eat.) NPC Crew's own rules (BanditsNPC.FoodRules, the one question all three of its eating places ask):
-- never bait or the inedible, never a kind the player marked, a sealed can or jar only while the crew can open it
-- (84_CrewHunger.canOpen: by hand, or a can opener in the crew's storage; NPC Crew locks them by default), and a kind
-- that is dangerous raw only once cooked (one piece in the base is asked). Without those rules: any food.
local function crewEats(ft, rec)
    local FR = type(BanditsNPC) == "table" and BanditsNPC.FoodRules or nil
    if type(FR) ~= "table" then return true end
    local yes = true
    pcall(function()
        if isFn(FR, "FixedReason") and FR.FixedReason(ft) then yes = false; return end
        local key = isFn(FR, "OwnerKey") and FR.OwnerKey() or nil
        if isFn(FR, "IsMarked") and FR.IsMarked(key, ft) then
            local H = EmpireCrewHunger
            local opens = isFn(FR, "MarkedByDefault") and FR.MarkedByDefault(key, ft) and isFn(H, "canOpen") and H.canOpen(ft)
            if not opens then yes = false; return end
        end
        if isFn(FR, "RawOnlyCooked") and FR.RawOnlyCooked(ft) then
            local c = type(rec) == "table" and type(rec.containers) == "table" and rec.containers[1] or nil
            local it = c and c:getFirstTypeRecurse(ft) or nil
            if not (it and it:isCooked()) then yes = false end
        end
    end)
    return yes
end
M.crewEats = crewEats

-- food the crew eat in the Empire base's storage (31_BaseCache's index), or nil when there is none. fresh: rebuild if
-- stale.
function M.foodStock(fresh)
    local C = EmpireBaseCache
    if type(C) ~= "table" then return nil end
    local idx = nil
    if fresh and isFn(C, "getNear") then pcall(function() idx = C.getNear(false) end) end
    if not idx and isFn(C, "peek") then pcall(function() idx = C.peek() end) end
    if not (type(idx) == "table" and type(idx.byType) == "table") then return nil end
    local n = 0
    for ft, rec in pairs(idx.byType) do
        local f = FOOD[ft]
        if f == nil then
            f = isFoodType(ft, rec)
            if f ~= nil then FOOD[ft] = f end
        end
        if f and crewEats(ft, rec) then n = n + (tonumber(type(rec) == "table" and rec.count) or 0) end
    end
    return n
end

-- ---------- food in calories (2 Dec 2026, 84_CrewHunger; King: "Realistic, 2 a day") ----------
-- "23,400 kcal"
function M.kcalText(v)
    v = floor((tonumber(v) or 0) + 0.5)
    local s, out = tostring(math.abs(v)), ""
    while #s > 3 do out = "," .. s:sub(-3) .. out; s = s:sub(1, -4) end
    return ((v < 0) and "-" or "") .. s .. out .. " kcal"
end

-- the calories of one piece the crew may eat (NPC Crew's own question, FoodRules.MayEat as its base scan asks it: no
-- rotten, no raw meat, nothing marked or sealed), else 0; without those rules every piece that isn't rotten
local function kcalIfEaten(it)
    local FR = type(BanditsNPC) == "table" and BanditsNPC.FoodRules or nil
    local ok = true
    if isFn(FR, "MayEat") then
        local g, r = pcall(FR.MayEat, it, nil, true)
        ok = g and r == true
    else
        pcall(function() if it:isRotten() then ok = false end end)
    end
    if not ok then return 0 end
    local k = 0
    pcall(function() k = tonumber(it:getCalories()) or 0 end)
    return (k > 0) and k or 0
end
M.kcalIfEaten = kcalIfEaten   -- 75_CrewWork's base read sums it per food type (e.kcal)

-- (2 Dec 2026) the calories from 75_CrewWork's reads of the crew bases (one a game hour, a slice per tick; its read
-- summed kcalIfEaten per food type), or nil when no read carries them yet. A few hundred types, no box walked.
local function kcalFromReads()
    local W = EmpireCrewWork
    if not isFn(W, "storeList") then return nil end
    local total, any = 0, false
    for _, bc in ipairs(W.storeList() or {}) do
        if type(bc) == "table" and bc.kcal == true and type(bc.byType) == "table" then
            any = true
            for ft, e in pairs(bc.byType) do
                if type(e) == "table" and e.food then
                    local r = type(e.refs) == "table" and e.refs[1] or nil
                    local c = type(r) == "table" and type(r.s) == "table" and r.s.c or nil
                    if crewEats(ft, { containers = { c } }) then total = total + (tonumber(e.kcal) or 0) end
                end
            end
        end
    end
    return any and total or nil
end

-- the calories of the food the crew eat in the Empire base's storage (the same containers and kinds as foodStock, each
-- piece as it is now: half a pot counts half), or nil when storage isn't read yet. Kept STOCK_MS. From 75_CrewWork's
-- reads of the crew bases when there are any (as of the last read, at most a game hour old). When 75 is present but its
-- first sliced read is not in yet, keep the previous answer (or say "not read yet") instead of walking every base box
-- synchronously: on a large base that fallback was the remaining 500+ ms hourly hitch. Only installations without 75
-- use the old base-index fallback.
local KCAL = { at = nil, v = nil }
function M.foodKcal(fresh)
    local now = nowMs()
    if not fresh and KCAL.at and now >= KCAL.at and now - KCAL.at < CFG.STOCK_MS then return KCAL.v end
    local fromReads = kcalFromReads()
    if fromReads ~= nil then KCAL.at, KCAL.v = now, fromReads; return fromReads end
    if type(EmpireCrewWork) == "table" and isFn(EmpireCrewWork, "storeList") then return KCAL.v end
    local C = EmpireBaseCache
    if type(C) ~= "table" then return nil end
    local idx = nil
    if fresh and isFn(C, "getNear") then pcall(function() idx = C.getNear(false) end) end
    if not idx and isFn(C, "peek") then pcall(function() idx = C.peek() end) end
    if not (type(idx) == "table" and type(idx.byType) == "table") then return nil end
    local types = {}
    for ft, rec in pairs(idx.byType) do
        local f = FOOD[ft]
        if f == nil then
            f = isFoodType(ft, rec)
            if f ~= nil then FOOD[ft] = f end
        end
        if f and crewEats(ft, rec) then types[ft] = rec end
    end
    local seen, total = {}, 0
    for _, rec in pairs(types) do
        for _, c in ipairs(type(rec) == "table" and type(rec.containers) == "table" and rec.containers or {}) do
            if not seen[c] then
                seen[c] = true
                pcall(function()
                    local items = c:getItems()
                    for i = 0, items:size() - 1 do
                        local it = items:get(i)
                        local ft = nil
                        pcall(function() ft = it:getFullType() end)
                        if ft and types[ft] then total = total + kcalIfEaten(it) end
                    end
                end)
            end
        end
    end
    KCAL.at, KCAL.v = now, total
    return total
end

-- how long the base's food lasts the whole crew: { days, stockKcal, needKcal (the crew's calories a day), crew }, or nil
-- without 84_CrewHunger. days is nil when storage isn't read or nobody eats (no crew, NPC Crew's needs off).
-- (2 Dec 2026) ONE figure: every food-days number (the Economy tab's tile and header, the Hands off food line or card,
-- Best jobs' "food lasts N days" through economy().food.daysLeft) is this snapshot, days = stockKcal / needKcal of the
-- same call, kept STOCK_MS; fresh makes a new one. cansShut: sealed cans in storage nobody can open (not in stockKcal).
local FDAYS = { at = nil, v = nil }
function M.foodDays(fresh)
    local H = EmpireCrewHunger
    if not (isFn(H, "dayKcal") and isFn(H, "crewCount")) then return nil end
    local now = nowMs()
    if not fresh and FDAYS.v and FDAYS.at and now >= FDAYS.at and now - FDAYS.at < CFG.STOCK_MS then return FDAYS.v end
    local crew, day = nil, 0
    pcall(function() crew = H.crewCount() end)
    pcall(function() day = tonumber(H.dayKcal()) or 0 end)
    local stock = M.foodKcal(fresh)
    local need = (tonumber(crew) or 0) * day
    local v = { days = (stock and need > 0) and (stock / need) or nil, stockKcal = stock, needKcal = need, crew = crew,
                cansShut = M.cansShut() }
    FDAYS.at, FDAYS.v = now, v
    return v
end
M._forgetFoodDays = function() FDAYS.at, FDAYS.v = nil, nil end

-- ---------- 2. data: the economy ----------
local function addAll(acc, t, mult)
    for k, v in pairs(t or {}) do bump(acc, k, (tonumber(v) or 0) * (mult or 1)) end
end

local function sumOf(t) local s = 0; for _, v in pairs(t or {}) do s = s + (tonumber(v) or 0) end; return s end

-- biggest first, then by name (an insertion sort: lists are short, and it keeps Kahlua away from table.sort's order checks)
local function before(a, b, key)
    local va, vb = tonumber(a[key]) or 0, tonumber(b[key]) or 0
    if va ~= vb then return va > vb end
    return tostring(a.label) < tostring(b.label)
end
local function byValue(list, key)
    for i = 2, #list do
        local v = list[i]
        local j = i - 1
        while j >= 1 and before(v, list[j], key) do list[j + 1] = list[j]; j = j - 1 end
        list[j + 1] = v
    end
    return list
end

-- inputs, outputs and net per item for today and the average whole day of the last `days` (whole days on the books);
-- food eaten vs food in storage. avg fields are nil when no whole day is on the books yet.
function M.economy(days, fresh)
    days = tonumber(days) or CFG.DAYS
    local d, today = store(), curDay()
    local res = { today = today, days = 0, inputs = {}, outputs = {}, net = {}, food = {}, water = {}, top = {} }
    if not (d and today) then return res end
    local T = { ate = {}, used = {}, made = {}, drank = 0, water = 0, kcal = 0, kDays = 0 }
    local A = { ate = {}, used = {}, made = {}, drank = 0, water = 0, kcal = 0, kDays = 0 }
    local function take(acc, r)
        addAll(acc.ate, r.ate); addAll(acc.used, r.used)
        acc.drank = acc.drank + (tonumber(r.drank) or 0)
        acc.water = acc.water + M.litresOf(r)
        -- calories (84_CrewHunger): a day booked before calories were (pieces eaten, no r.kcal) is left out of their average
        if r.kcal ~= nil or sumOf(r.ate) == 0 then acc.kcal, acc.kDays = acc.kcal + (tonumber(r.kcal) or 0), acc.kDays + 1 end
        for st, per in pairs(type(r.made) == "table" and r.made or {}) do
            acc.made[st] = acc.made[st] or {}
            addAll(acc.made[st], per)
        end
    end
    for k = today - days, today - 1 do
        local r = d.days[tostring(k)]
        if type(r) == "table" then res.days = res.days + 1; take(A, r) end
    end
    local rT = d.days[tostring(today)]
    if type(rT) == "table" then take(T, rT) end
    local nd = res.days
    local function avg(v) if nd == 0 then return nil end return (tonumber(v) or 0) / nd end
    -- inputs: food by item, water, materials
    local seen = {}
    local function inRow(kind, ft, tv, av)
        res.inputs[#res.inputs + 1] = { kind = kind, ft = ft, label = M.label(ft), today = tv or 0, avg = avg(av) }
    end
    for ft in pairs(T.ate) do seen[ft] = true end
    for ft in pairs(A.ate) do seen[ft] = true end
    local foods = {}
    for ft in pairs(seen) do foods[#foods + 1] = { ft = ft, label = M.label(ft), v = (A.ate[ft] or 0) + (T.ate[ft] or 0) } end
    byValue(foods, "v")
    for _, f in ipairs(foods) do inRow("food", f.ft, T.ate[f.ft], A.ate[f.ft] or 0) end
    res.inputs[#res.inputs + 1] = { kind = "water", ft = "water", label = "Water (litres)", today = T.water, avg = avg(A.water) }
    local mats, mseen = {}, {}
    for ft in pairs(T.used) do mseen[ft] = true end
    for ft in pairs(A.used) do mseen[ft] = true end
    for ft in pairs(mseen) do mats[#mats + 1] = { ft = ft, label = M.label(ft), v = (A.used[ft] or 0) + (T.used[ft] or 0) } end
    byValue(mats, "v")
    for _, f in ipairs(mats) do inRow("material", f.ft, T.used[f.ft], A.used[f.ft] or 0) end
    -- outputs per trade
    local outs, oseen = {}, {}
    for st, per in pairs(T.made) do for ft in pairs(per) do oseen[st .. "|" .. ft] = { st = st, ft = ft } end end
    for st, per in pairs(A.made) do for ft in pairs(per) do oseen[st .. "|" .. ft] = { st = st, ft = ft } end end
    local W = Work()
    local J = Jobs()
    for _, o in pairs(oseen) do
        local tv = (T.made[o.st] or {})[o.ft] or 0
        local av = (A.made[o.st] or {})[o.ft] or 0
        local trade = (W and W.TRADE and W.TRADE[o.st]) or (J and J.TRADE_WORD and J.TRADE_WORD[o.st]) or o.st
        outs[#outs + 1] = { st = o.st, trade = trade, ft = o.ft, label = M.label(o.ft), today = tv, avg = avg(av), v = av + tv }
    end
    byValue(outs, "v")
    res.outputs = outs
    -- net per item: made - eaten - used
    local all = {}
    local function netAdd(ft, tv, av)
        local e = all[ft]
        if not e then e = { ft = ft, label = M.label(ft), t = 0, a = 0 }; all[ft] = e end
        e.t, e.a = e.t + tv, e.a + av
    end
    for _, o in ipairs(outs) do netAdd(o.ft, o.today, (A.made[o.st] or {})[o.ft] or 0) end
    for _, f in ipairs(foods) do netAdd(f.ft, -(T.ate[f.ft] or 0), -(A.ate[f.ft] or 0)) end
    for _, f in ipairs(mats) do netAdd(f.ft, -(T.used[f.ft] or 0), -(A.used[f.ft] or 0)) end
    for _, e in pairs(all) do
        res.net[#res.net + 1] = { ft = e.ft, label = e.label, today = e.t, avg = avg(e.a), v = math.abs(e.a + e.t) }
    end
    byValue(res.net, "v")
    -- food and water
    local stock = M.foodStock(fresh)
    local eatenT, eatenA = sumOf(T.ate), avg(sumOf(A.ate))
    local rate = (eatenA and eatenA > 0) and eatenA or (eatenT > 0 and eatenT or nil)
    res.food = { today = eatenT, avg = eatenA, stock = stock, daysLeft = (stock and rate) and (stock / rate) or nil,
                 unseen = ((T.ate["?"] or 0) + (A.ate["?"] or 0)) > 0, cansShut = M.cansShut() }
    -- who was near you (the hourly samples, M.noteHour): near = share of crew-time near you over the window and today;
    -- each = meals a day of one member near you, measured over whole sampled days (catch-up meals left out); away = meals
    -- charged for time out of range; model = NPC Crew's own hunger
    local nearH, crewH, eachH, eachM, awayM = 0, 0, 0, 0, 0
    local eachKH, eachK, awayK = 0, 0, 0   -- the same in calories (84_CrewHunger), days with calories on the books only
    for k = today - days, today do
        local r = d.days[tostring(k)]
        if type(r) == "table" then
            nearH, crewH = nearH + (tonumber(r.nearH) or 0), crewH + (tonumber(r.crewH) or 0)
            if k < today then
                awayM = awayM + (tonumber(r.ateAway) or 0)
                if (tonumber(r.hrs) or 0) >= CFG.FULL_HOURS then
                    eachH = eachH + (tonumber(r.nearH) or 0)
                    eachM = eachM + math.max(0, sumOf(r.ate) - (tonumber(r.ateAway) or 0))
                    if r.kcal ~= nil then
                        eachKH = eachKH + (tonumber(r.nearH) or 0)
                        eachK = eachK + math.max(0, (tonumber(r.kcal) or 0) - (tonumber(r.kcalAway) or 0))
                    end
                end
                awayK = awayK + (tonumber(r.kcalAway) or 0)
            end
        end
    end
    local fd = res.food
    fd.near = crewH > 0 and (nearH / crewH) or nil
    fd.each = eachH >= 24 and (eachM / (eachH / 24)) or nil
    fd.away = awayM
    fd.model = M.hungerModel()
    -- 2 Dec 2026, 84_CrewHunger (King: "Realistic, 2 a day"): a meal is calories (EmpireCrewHunger.MEAL_KCAL, half a day's),
    -- not a piece, and the food lasts by calories for the whole crew. The pieces stay beside: items, itemsAvg, awayItems.
    local H = EmpireCrewHunger
    if type(fd.model) == "table" and fd.model.realistic and isFn(H, "meals") then
        fd.items, fd.itemsAvg, fd.awayItems = fd.today, fd.avg, awayM
        fd.kcalToday = T.kcal
        fd.kcalAvg = (A.kDays > 0) and (A.kcal / A.kDays) or nil
        fd.today = H.meals(T.kcal)
        fd.avg = fd.kcalAvg and H.meals(fd.kcalAvg) or nil
        fd.each = (eachKH >= 24) and (H.meals(eachK) / (eachKH / 24)) or nil
        fd.away = H.meals(awayK)
        fd.kcalAway = awayK
        fd.daysLeft = nil
        local fdays = M.foodDays(fresh)
        if fdays then
            fd.stockKcal, fd.needKcal, fd.crew, fd.cansShut = fdays.stockKcal, fdays.needKcal, fdays.crew, fdays.cansShut
            fd.daysLeft = fdays.days   -- the one food-days figure (foodDays), as the Hands off card shows it
        end
    end
    -- water in litres (84_CrewThirst: 2 l a member a day): the one water figure, and how long the base's water lasts
    res.water = M.waterOf(T.water, avg(A.water), fresh)
    res.water.drinks, res.water.drinksAvg = T.drank, avg(A.drank)
    -- the header's top goods a day (the average, or today's count before a whole day is on the books)
    local tops = {}
    for _, o in ipairs(outs) do
        tops[#tops + 1] = { label = o.label, perDay = o.avg or o.today, v = o.avg or o.today }
    end
    byValue(tops, "v")
    for i = 1, math.min(CFG.TOP, #tops) do res.top[i] = tops[i] end
    return res
end

-- ---------- 2. data: the workers ----------
local function liveBrain(e)
    local b = brainOf(e.zombie)
    if not b then b = e.brain end
    return type(b) == "table" and b or nil
end

-- NPC Crew's squad list. Between M.readBegin() and M.readEnd() (one window refresh or click) it is read once and
-- shared by every lookup (the rows, the member's body, the standing order); outside one, every call reads it fresh.
local READ, readDepth = nil, 0
local function entries()
    if READ and READ.list then return READ.list end
    local list = {}
    local Q = BanditsNPC and BanditsNPC.Squad
    if isFn(Q, "Collect") then pcall(function() list = Q.Collect(nil) or {} end) end
    if READ then READ.list = list end
    return list
end
function M.readBegin()
    readDepth = readDepth + 1
    if readDepth == 1 then READ = {} end
end
function M.readEnd()
    readDepth = math.max(0, readDepth - 1)
    if readDepth == 0 then READ = nil end
end

-- the program she really holds (a meal resolves to the job she goes back to): NPC Crew's HoldsPost / ResolvedProgram
local function progOf(b)
    local B = BanditsNPC
    local name = nil
    if isFn(B, "HoldsPost") then
        local ok, _, n = pcall(B.HoldsPost, b)
        if ok and type(n) == "string" then name = n end
    end
    if not name and isFn(B, "ResolvedProgram") then
        local ok, n = pcall(B.ResolvedProgram, b)
        if ok and type(n) == "string" then name = n end
    end
    local raw = type(b.program) == "table" and b.program.name or nil
    return name or raw, raw
end

local function stationOf(b)
    local P = Prod()
    local st = nil
    if isFn(P, "GetStationType") then pcall(function() st = P.GetStationType(b) end) end
    return type(st) == "string" and st or nil
end

local function tradeWord(st)
    if not st then return nil end
    local W, J = Work(), Jobs()
    return (J and J.TRADE_WORD and J.TRADE_WORD[st]) or (W and W.TRADE and string.lower(W.TRADE[st] or "")) or st
end

local function madeList(per, fromDay, toDay)
    local acc = {}
    if type(per) == "table" then
        for k = fromDay, toDay do addAll(acc, per[tostring(k)]) end
    end
    local list = {}
    for ft, n in pairs(acc) do if n > 0 then list[#list + 1] = { ft = ft, label = M.label(ft), n = n } end end
    byValue(list, "n")
    return list
end

function M.madeText(list, max)
    local parts = {}
    for i = 1, math.min(#list, max or 4) do parts[#parts + 1] = list[i].n .. " " .. list[i].label end
    if #list > (max or 4) then parts[#parts + 1] = "+" .. (#list - (max or 4)) .. " more" end
    return table.concat(parts, ", ")
end

-- ---------- what each member is doing, in King's words (1 Dec 2026) ----------
-- kinds: working, done (done for today: counts with the working), needs (needs you), resting, unwell, away (out of
-- range), idle (no job at all). An older word some other file may still give maps onto them (short -> needs).
local KIND_OK = { working = true, done = true, needs = true, idle = true, resting = true, unwell = true, away = true }
M.KIND_OLD = { short = "needs" }
M.BACK = "back at midnight, when the day's work points come in"
-- NPC Crew's and 75's pause codes: { kind, words }. Unknown codes: needs you, with their word.
local PAUSE_STATUS = {
    workdone   = { "done", "done for today: " .. M.BACK },
    done       = { "done", "done for today: the shelves hold what they should" },
    workhungry = { "resting", "resting: too hungry to work, needs a meal" },
    workthirsty = { "resting", "resting: too thirsty to work, needs water" },
    workeat    = { "resting", "resting: eating before the next batch" },     -- 84_CrewHunger's hold (2 Dec 2026)
    workdrink  = { "resting", "resting: drinking before the next batch" },
    worktired  = { "resting", "resting: too tired to work, needs sleep" },
    workoff    = { "needs", "needs you: crew work days are off" },
    workshort  = { "needs", "needs you: short of materials" },
    nomats     = { "needs", "needs you: no materials" },
    unsure     = { "needs", "needs you: their storage isn't loaded, go near the base" },
    nosite     = { "needs", "needs you: no base storage" },
    noplan     = { "needs", "needs you: no standing order, add a line" },
    norecipe   = { "needs", "needs you: a line in their order is missing" },
    cratego    = { "needs", "needs you: their crate is gone" },
    unreach    = { "needs", "needs you: can't reach their crate" },
    -- (1 Dec 2026, King: the window said "working" for members who were stuck) the rest of NPC Crew's prodPause codes:
    -- PickNext (Production.lua:7084 recipes, :7191 cratefgn), AutoStart (:8022-8040 busy, nostation, tier, nopower,
    -- unknown), the "goods vanish" guard (Programs.lua:3822 sunk). NPC Crew's own sentences: StatusText :5479-5505.
    recipes    = { "needs", "paused: waiting for the server's recipe list" },
    cratefgn   = { "needs", "needs you: their crate is in another player's base" },
    busy       = { "working", "working: at the bench" },
    nostation  = { "needs", "needs you: their bench is gone" },
    tier       = { "needs", "needs you: the next line needs a better bench" },
    nopower    = { "needs", "needs you: their bench has no power" },
    unknown    = { "needs", "needs you: a line makes an item this game doesn't have" },
    sunk       = { "needs", "needs you: order stopped, what they make isn't staying in storage" },
}
M.PAUSE_STATUS = PAUSE_STATUS   -- 75 may read the same map (75's own PAUSE / NPC_WORD stay as they are)
function M.pauseStatus(code, W)
    local p = PAUSE_STATUS[code or ""]
    if p then return p[2], p[1] end
    local PW, NW = W and W.PAUSE or {}, W and W.NPC_WORD or {}
    local word = (PW[code or ""] and PW[code].word) or NW[code or ""]
    if not word then return nil end
    if tostring(word):lower():find("scaveng", 1, true) then return word, "working" end
    return "needs you: " .. word, "needs"
end

-- the next step of a "needs you" status, when there is one (the same buttons as a refusal's: label, tip, run)
local function workDaysOn()
    return { key = "workoff", label = "Turn work days on", tip = "Crew work days (Empire menu): makers and scavengers work again.",
             run = function(player)
                 local W = Work()
                 if not (W and isFn(W, "setOn")) then return false, "Crew work (75_CrewWork) isn't loaded" end
                 W.setOn(true)
                 return true, "Crew work days are on."
             end }
end
local function benchStep(uid, st)
    return { key = "bench", label = "Find a bench", tip = "Same as Assign for their trade: a free bench, or the one they parked.",
             run = function(player) return M.assign(player, uid, st) end }
end
-- a downed member: NPC Crew's own Help up (83_CrewHelpUp), also when they are out of range (NPC Crew brings them first)
local function helpUpStep(uid)
    return { key = "helpup", label = "Help up", anyRange = true,
             tip = "NPC Crew's own Help up: they stand and go back to their job. Not loaded or moved off while down: brought to you first.",
             run = function(player)
                 local H = EmpireCrewHelpUp
                 if not isFn(H, "helpUp") then return false, "Crew help-up (83_CrewHelpUp) isn't loaded" end
                 return H.helpUp(uid, player)
             end }
end

-- ---------- stuck at a base job or the bench: NPC Crew's own reasons (1 Dec 2026) ----------
-- Base jobs: Fishing.StatusOf (BanditsNPCFishing.lua:3733, brain.fishWait), Farm.StatusOf (BanditsNPCFarm.lua:2522),
-- Livestock.StatusOf (BanditsNPCLivestock.lua:2967) give a key; the forester has none, its last spoken line is
-- brain.forestSaid (BanditsNPCForestJob.lua:113 sayOnce, cleared on real work :129). { kind, words }; a key not here
-- (walking, harvesting, a break) leaves "working".
local BASE_READ = { NPCFish = "Fishing", NPCFarm = "Farm", NPCLivestock = "Livestock" }
local WAIT_ANY = {
    unloaded = { "needs", "needs you: their work area isn't loaded, go nearer" },
    nozone = { "needs", "needs you: no work area for this job at the base" },
    nowater = { "needs", "needs you: no water near their work area" },
    srcforeign = { "needs", "needs you: the nearest water is in another player's base" },
    cantreach = { "needs", "needs you: can't reach where the work is" },
    bagfull = { "needs", "needs you: their bag is too full" },
    bagfullh = { "needs", "needs you: their bag is too full" },
    bagfullc = { "needs", "needs you: their bag is too full" },
    nocrate = { "needs", "needs you: no produce crate or intake crate" },
    cratefull = { "needs", "needs you: the produce crate is full" },
    crateaway = { "needs", "needs you: the produce crate isn't loaded, go nearer" },
    crategone = { "needs", "needs you: the produce crate is gone" },
    barrelempty = { "needs", "needs you: the water barrel is empty" },
    barrelaway = { "needs", "needs you: the water barrel isn't loaded, go nearer" },
    barrelgone = { "needs", "needs you: the water barrel is gone" },
    barrelnotwater = { "needs", "needs you: the water barrel holds something other than water" },
    barrelforeign = { "needs", "needs you: the water barrel is in another player's base" },
    barrelcantreach = { "needs", "needs you: can't reach the water barrel" },
}
local BASE_WAIT = {
    NPCFish = {
        nobait = { "needs", "needs you: no bait" },
        baitbanned = { "needs", "needs you: their bait isn't allowed in this fishing zone" },
        baituseless = { "needs", "needs you: their bait is no use at their skill" },
        full = { "needs", "needs you: nowhere to put the fish" },
        nozone = { "needs", "needs you: no fishing zone" },
        nowater = { "needs", "needs you: no water to fish in their zone" },
        taken = { "needs", "needs you: every fishing spot in their zone is taken" },
        unloaded = { "needs", "needs you: their fishing zone isn't loaded, go nearer" },
        nocrate = { "needs", "needs you: no fish crate or intake crate" },
        cratefull = { "needs", "needs you: the fish crate is full" },
        crateunloaded = { "needs", "needs you: the fish crate isn't loaded, go nearer" },
        cratestuck = { "needs", "needs you: can't reach the fish crate" },
        crategone = { "needs", "needs you: the fish crate is gone" },
    },
    NPCFarm = {
        idle = { "done", "done for now: nothing to do in the fields yet" },
        unloaded = { "working", "off-screen progress: crops keep growing; the farmer catches up when the field loads" },
        nozone = { "needs", "needs you: no field at this base" },
        noway = { "needs", "needs you: can't reach a free spot at the field" },
        foreign = { "needs", "needs you: the field is in another player's base" },
        off = { "needs", "needs you: field work is switched off" },
        canlow = { "needs", "needs you: their bucket is almost empty and can't be topped up here" },
        nowater = { "needs", "needs you: no water near the field" },
        cantreach = { "needs", "needs you: can't reach the furrows that need water" },
        rain = { "working", "working: it's raining, the furrows get water anyway" },
        cratecantreach = { "needs", "needs you: can't reach the produce crate" },
        craterefused = { "needs", "needs you: the produce crate didn't take the harvest (they try again later)" },
        toheavy = { "needs", "needs you: the harvest won't fit in their bag" },
    },
    NPCLivestock = {
        idle = { "done", "done for now: nothing to do for the animals" },
        -- B42 advances the animals themselves while their cell is unloaded. Minting eggs/milk here would duplicate
        -- engine output; the keeper collects and services the accumulated state as soon as the pen streams back in.
        unloaded = { "working", "off-screen progress: animals keep progressing; the keeper catches up when the pen loads" },
        nozone = { "needs", "needs you: no animal zone at this base" },
        noanimals = { "needs", "needs you: no animals in their zone yet" },
        cantreach = { "needs", "needs you: can't reach a water trough" },
        nopour = { "needs", "needs you: a water trough won't take water" },
        nofeed = { "needs", "needs you: no feed they're allowed to use" },
        feedwater = { "needs", "needs you: a feed trough has water in it" },
        nofeedput = { "needs", "needs you: a feed trough won't take feed" },
        feedcantreach = { "needs", "needs you: can't reach a feed trough" },
        feedcrate = { "needs", "needs you: the feed is in a crate they can't use" },
        feedbagfull = { "needs", "needs you: their bag is too full" },
        bagfullclean = { "needs", "needs you: their bag is too full" },
        bagfulleggs = { "needs", "needs you: their bag is too full" },
        doorclosed = { "needs", "needs you: a coop with eggs is closed, open its door or egg hatch" },
        cleanclosed = { "needs", "needs you: a dirty coop is closed, open its door" },
        coopcantreach = { "needs", "needs you: can't reach a coop" },
        groundcantreach = { "needs", "needs you: can't reach eggs, feathers or wool on the ground" },
        birdout = { "working", "working: waiting for the birds to come back to the coop" },
    },
    NPCForest = {
        norope = { "needs", "needs you: no rope to bundle the wood" },
        nosapling = { "needs", "needs you: no saplings to plant" },
        noroomkeep = { "needs", "needs you: their bag is too full" },
        intakefull = { "needs", "needs you: the intake crate is full" },
        nointake = { "needs", "needs you: no intake crate to empty their bag into" },
        clearstuck = { "needs", "needs you: can't reach the last trees in their clearing area" },
        clearfar = { "needs", "needs you: go nearer so they can finish the clearing" },
        nozone = { "needs", "needs you: no forest area" },
        yardfull = { "working", "working: the wood yard is full, bundles go to the intake" },
        waiting = { "done", "done for now: the wood is planted and tidy" },
    },
}
-- the waits that are a missing tool: { words, 69_CrewRestock's tool kind (TOOL_KINDS) to look for it in storage }
local BASE_TOOL = {
    NPCFish = { norod = { "fishing rod", "rod" } },
    NPCFarm = { nocan = { "bucket or watering can", "bucket" }, nocuttool = { "cutting tool (knife, machete or axe)", "cut" },
                nofelltool = { "axe", "fellaxe" } },
    NPCLivestock = { nobucket = { "bucket", "bucket" }, norake = { "rake", nil } },
    NPCForest = { noaxe = { "axe", "axe" }, nospade = { "shovel", "spade" } },
}
-- the jobs whose missing tool 69's hourly pass (63's auto jobs) carries over from base storage: a trade's tools for an
-- outstanding line that takes inputs (69 wantsOf), the forester's, fisher's and farmer's (69 M.tools)
local RESTOCKED = { NPCWork = true, NPCForest = true, NPCFish = true, NPCFarm = true }
M.BASE_WAIT, M.WAIT_ANY, M.BASE_TOOL = BASE_WAIT, WAIT_ANY, BASE_TOOL

local function baseKey(prog, b)
    if prog == "NPCForest" then
        local k = b.forestSaid
        if type(k) ~= "string" then return nil end
        return k:find("^nozone") and "nozone" or k
    end
    local Mo = BASE_READ[prog] and type(BanditsNPC) == "table" and BanditsNPC[BASE_READ[prog]] or nil
    if not isFn(Mo, "StatusOf") then return nil end
    local key = nil
    pcall(function() key = Mo.StatusOf(b) end)
    return type(key) == "string" and key or nil
end

-- "an axe", "a saw", "pliers"
local function aTool(name)
    local n = tostring(name):lower()
    if n:find("s$") and not n:find("ss$") then return n end
    return (n:find("^[aeiou]") and "an " or "a ") .. n
end
M.aTool = aTool

-- base storage holds one: true / false, nil when not known. A trade's tool key: 31's storage index (the boxes Empire
-- knows, by type, NPC Crew's KeyTypes). A base job's tool: 69's own tool test (TOOL_KINDS) on the items of those boxes.
local STORE_SEEN = {}
local function storeHas(key, kind)
    local C = EmpireBaseCache
    local idx = nil
    if isFn(C, "peek") then pcall(function() idx = C.peek() end) end
    if not (type(idx) == "table" and type(idx.byType) == "table") then return nil end
    if key then
        local types = nil
        pcall(function() types = Prod().KeyTypes(key) end)
        if type(types) ~= "table" then return nil end
        -- a broken one doesn't count: 69 moves only what Storage.UsableTool passes (Storage.lua:5881), and the index (31)
        -- counts every piece, so the boxes it names are asked through NPC Crew's CountUsableTypeIn (:6233)
        local St = BanditsNPC and BanditsNPC.Storage
        local count = isFn(St, "CountUsableTypeIn") and St.CountUsableTypeIn or nil
        for _, ft in ipairs(types) do
            local r = idx.byType[ft]
            if type(r) == "table" and (tonumber(r.count) or 0) > 0 then
                if not count then return true end
                for _, c in ipairs(type(r.containers) == "table" and r.containers or {}) do
                    local ok, n = pcall(count, c, ft)
                    if ok and (tonumber(n) or 0) > 0 then return true end
                end
            end
        end
        return false
    end
    local R = EmpireCrewRestock
    local K = kind and R and type(R.TOOL_KINDS) == "table" and R.TOOL_KINDS[kind] or nil
    if not (K and type(K.fits) == "function") then return nil end
    local seen = STORE_SEEN[kind]
    if seen and nowMs() - seen.at < 30000 and seen.built == idx.builtMs then return seen.has end
    local a, has = { B = BanditsNPC }, false
    for _, c in ipairs(type(idx.containers) == "table" and idx.containers or {}) do
        pcall(function()
            local items = c:getItems()
            for i = 0, items:size() - 1 do
                if K.fits(a, items:get(i)) then has = true; return end
            end
        end)
        if has then break end
    end
    STORE_SEEN[kind] = { at = nowMs(), built = idx.builtMs, has = has }
    return has
end

-- the tool a member waits for, or nil: { key (NPC Crew's tool key, trades), name, store, restock }.
-- The bench: the batch in hand waits for one (StatusText "Waiting for a tool", Production.lua:5561 MissingTool), or the
-- order says "no materials" and an outstanding line has none (LineIssue "notool" :8010, which PickNext folds into
-- "nomats" :7186-7201; outstanding = NPC Crew's own count below the line's target, :7178). A base job: its tool wait.
local function toolNeed(b, z, prog, st)
    if prog ~= "NPCWork" then
        local t = BASE_TOOL[prog] and BASE_TOOL[prog][baseKey(prog, b) or ""]
        if not t then return nil end
        return { name = t[1], store = storeHas(nil, t[2]), restock = RESTOCKED[prog] == true }
    end
    local P = Prod()
    if not (P and isFn(P, "MissingTool")) then return nil end
    local crate, body, key, takes = nil, nil, nil, false
    pcall(function() crate = P.CrateOf(b) end)
    pcall(function() body = P.BodyOf(b) end)
    body = body or z
    local function takesSome(t) if type(t) == "table" then for _ in pairs(t) do return true end end return false end
    if type(b.prodJob) == "table" then
        if b.prodJob.finishHour then return nil end
        pcall(function() key = P.MissingTool(body, crate, b.prodJob) end)
        takes = takesSome(b.prodJob.inputs)
    elseif b.prodPause == "nomats" and st then
        local plan = type(b.prodPlan) == "table" and b.prodPlan or {}
        local site = nil
        pcall(function() site = BanditsNPC.Haul.FindSite(z, 60) end)
        for i = 1, #plan do
            local e, r = plan[i], nil
            if type(e) == "table" then pcall(function() r = P.RecipeByName(st, e.name) end) end
            if site and type(r) == "table" and type(r.tools) == "table" then
                local have, unsure = 0, true
                pcall(function() have, unsure = P.StockOf(site, r.output, z) end)
                local issue = nil
                if not unsure and (tonumber(have) or 0) < (tonumber(e.target) or 0) then
                    pcall(function() issue = P.LineIssue(b, r) end)
                end
                if issue == "notool" then pcall(function() key = P.MissingTool(body, crate, r) end) end
                if key then takes = takesSome(r.inputs); break end
            end
        end
    end
    if not key then return nil end
    local name = tostring(key)
    pcall(function() name = tostring(P.KeyName(key)) end)
    return { key = key, name = name:lower(), store = storeHas(key), restock = takes }
end

local function autoOn()
    local J, on = Jobs(), false
    if isFn(J, "isAuto") then pcall(function() on = J.isAuto() == true end) end
    return on
end

-- "needs you: no saw", or a wait when 69's hourly pass will carry one over from base storage
local function toolStatus(row, b, z, prog, st)
    local t = toolNeed(b, z, prog, st)
    if not t then return nil end
    row.tool = t
    if t.store and t.restock and autoOn() then
        return "waiting: the hourly restock brings " .. aTool(t.name) .. " from storage", "working"
    end
    if t.store then return "needs you: no " .. t.name .. " on them (one is in base storage)", "needs" end
    return "needs you: no " .. t.name, "needs"
end

-- a base job's wait in our words, or nil (working)
local function baseStatus(row, b, z, prog)
    local key = baseKey(prog, b)
    if not key then return nil end
    if BASE_TOOL[prog] and BASE_TOOL[prog][key] then return toolStatus(row, b, z, prog, nil) end
    local w = (BASE_WAIT[prog] and BASE_WAIT[prog][key]) or WAIT_ANY[key]
    if w then return w[2], w[1] end
    return nil
end

-- a finished batch they can't hand in (NPCWork's stuck delivery, Programs.lua:3470-3502: marks read by StatusText :5398-5415)
local function dropStatus(b)
    if not b.prodDropStuck then return nil end
    local P, uid, now = Prod(), uidOf(b), nowMs()
    local function marked(t) return type(t) == "table" and uid and type(t[uid]) == "number" and now < t[uid] end
    if P and marked(P._dropUnreach) then return "needs you: can't reach storage to hand in what they made", "needs" end
    if P and marked(P._dropNoSpot) then return "needs you: nowhere to put what they made (no intake crate, no bin with room)", "needs" end
    return nil
end

function M.statusOf(row, b, z, prog, raw, st, off, hurt, W)
    local pause = b.prodPause
    local ps, pk = nil, nil
    if st and pause then
        ps, pk = M.pauseStatus(pause, W)
        if not ps then ps, pk = "paused: " .. tostring(pause), "needs" end   -- a code nobody here knows: never "working"
    end
    local s, k = nil, nil
    if not z and b.downed then
        s, k = "unwell: downed, out of range", "unwell"
        row.fix = helpUpStep(row.uid)
    elseif not z then s, k = "out of range", "away"
    elseif b.downed then
        -- 83_CrewHelpUp helps them up once it is safe; its reason for waiting, when it has one
        s, k = "unwell: downed", "unwell"
        local H = EmpireCrewHelpUp
        local w = isFn(H, "waitWord") and H.waitWord(row.uid) or nil
        if type(w) == "string" and w ~= "" then s = s .. ", " .. w end
        row.fix = helpUpStep(row.uid)
    elseif off then s, k = "unwell: " .. off, "unwell"
    elseif hurt then s, k = "unwell: hurt", "unwell"
    elseif raw == "NPCRoutine" then s, k = "resting: eating or sleeping", "resting"
    elseif prog == "NPCWork" and type(b.prodJob) == "table" then
        s, k = toolStatus(row, b, z, prog, st)
        if not s then s, k = "working: " .. tostring(b.prodJob.name or "a batch"), "working" end
    elseif prog == "NPCWork" and b.prodDrop then
        s, k = dropStatus(b)
        if not s then s, k = "working: carrying goods to storage", "working" end
    elseif prog == "NPCWork" and ps then
        if pause == "nomats" then s, k = toolStatus(row, b, z, prog, st) end
        if not s then s, k = ps, pk end
    elseif prog == "NPCWork" then s, k = "working: at the bench", "working"
    elseif WORKING[prog or ""] then
        s, k = baseStatus(row, b, z, prog)
        if not s then s, k = "working: " .. tostring(row.job or "on the job"), "working" end
    elseif ps then s, k = ps, pk
    elseif st and not row.bench then
        local J = Jobs()
        local bench = J and type(J.BENCH_LABEL) == "table" and J.BENCH_LABEL[st] or ((tradeWord(st) or "trade") .. " bench")
        s, k = "needs you: no " .. tostring(bench), "needs"
        row.fix = benchStep(row.uid, st)
    elseif st then
        s, k = "needs you: not at their bench", "needs"
        row.fix = benchStep(row.uid, st)
    else
        s, k = "no job (" .. tostring(row.job or "?") .. ")", "idle"
    end
    if k == "needs" and pause == "workoff" then row.fix = workDaysOn() end
    if k == "needs" and pause == "nostation" and st and prog == "NPCWork" then row.fix = benchStep(row.uid, st) end
    row.status, row.kind = s, k
    return s, k
end

-- (1 Dec 2026, tool wear) the planner's to-dos (80): one line per loaded member stopped for a tool, unless 69's hourly
-- pass is about to carry one over from base storage. { uid, name, tool, text }
function M.toolTodos()
    local out = {}
    if mpClient() then return out end
    for _, e in ipairs(entries()) do
        local b = liveBrain(e)
        local z = (e.zombie and not e.away) and e.zombie or nil
        local prog = b and progOf(b) or nil
        if b and z and not b.downed and (prog == "NPCWork" or BASE_TOOL[prog or ""]) then
            local t = nil
            pcall(function() t = toolNeed(b, z, prog, stationOf(b)) end)
            local name = tostring(b.fullname or e.name or uidOf(b))
            local text = nil
            if t and t.store ~= true then text = "Craft or find " .. aTool(t.name) .. " for " .. name
            elseif t and not (t.restock and autoOn()) then text = "Give " .. name .. " " .. aTool(t.name) .. " from base storage" end
            if text then out[#out + 1] = { uid = uidOf(b), name = name, tool = t.name, text = text } end
        end
    end
    return out
end

-- ---------- out of range (1 Dec 2026) ----------
-- King: "in the crew economy it doesnt show all the crews beacuse it says not rendered in... its like they just disappear
--        and gone... but also maybe we can jsut have all rendered when we are in base"
-- The game only runs the world about 76 tiles around the player (NPC Crew's own measurement, BanditsNPCPersistence.lua
-- :8606) and Lua cannot load a far cell, so a member posted further away has no body: Squad.Collect gives the roster
-- entry (away, the saved brain). NPC Crew rebuilds a missing member at the post when the player is within 25 tiles of it
-- (RESTORE_NEAR, :9347; always on since v3.9.17). So such a card shows all we know (the saved brain's trade and job, our
-- skill, the last day's wellbeing, the books, the last status seen while loaded, where the post is) and orders for them
-- wait in a queue until they load. Nothing here writes into the roster or its brains.
CFG.NEAR = 25            -- NPC Crew's RESTORE_NEAR (tiles)
CFG.MISSING_MS = 30000   -- that close and still not loaded after this long: "missing"
CFG.QUEUE_MAX = 12       -- orders queued per member
M.RANGE_TIP = "The game only runs the world about 70 tiles around you. They keep their job and show up again when you're near."
M.MISSING = "Missing: NPC Crew brings them back at their post."

-- where NPC Crew rebuilds a member: a downed member's bsDownAt, else entry.post (P.Record, BanditsNPCPersistence.lua
-- :2852; the restore sweep reads the same). ModData.get, never getOrCreate: this file must not create NPC Crew's roster.
local function postOf(uid)
    local p = nil
    pcall(function()
        if ModData.exists and not ModData.exists("TrueCompanionsRoster") then return end
        local r = ModData.get("TrueCompanionsRoster")
        local e = type(r) == "table" and r[uid] or nil
        if type(e) ~= "table" then return end
        local d = e.bsDownAt
        if type(d) == "table" and type(e.brain) == "table" and e.brain.downed and tonumber(d.x) and tonumber(d.y) then
            p = { x = tonumber(d.x), y = tonumber(d.y) }
        elseif type(e.post) == "table" and tonumber(e.post.x) and tonumber(e.post.y) then
            p = { x = tonumber(e.post.x), y = tonumber(e.post.y) }
        end
    end)
    return p
end

-- "north-east": eight directions (north is -y, east is +x)
local function compass(dx, dy)
    local ax, ay = math.abs(dx), math.abs(dy)
    local ns, ew = (dy < 0) and "north" or "south", (dx > 0) and "east" or "west"
    if ax > 2.414 * ay then return ew end
    if ay > 2.414 * ax then return ns end
    return ns .. "-" .. ew
end

-- "Out of range, 95 tiles north-east of you" (the distance and direction from the player to the post)
function M.whereText(post, px, py)
    if not (type(post) == "table" and tonumber(px) and tonumber(py)) then return "Out of range", nil end
    local dx, dy = post.x - px, post.y - py
    local d = floor(math.sqrt(dx * dx + dy * dy) + 0.5)
    if d < 1 then return "Out of range, right where you stand", 0 end
    return "Out of range, " .. d .. (d == 1 and " tile " or " tiles ") .. compass(dx, dy) .. " of you", d
end

local function playerXY()
    local x, y = nil, nil
    pcall(function() local p = getSpecificPlayer(0); x, y = p:getX(), p:getY() end)
    return tonumber(x), tonumber(y)
end

-- since when (real ms) each member has been seen out of range, while the window reads the crew
local AWAY = {}

-- the queue: orders for a member out of range, applied when they load (ModData, so a reload keeps them)
local function queueOf(uid, create)
    local d = store()
    if not (d and uid) then return nil end
    if type(d.queue) ~= "table" then
        if not create then return nil end
        d.queue = {}
    end
    local q = d.queue[uid]
    if type(q) ~= "table" and create then q = {}; d.queue[uid] = q end
    return type(q) == "table" and q or nil
end
M.queueOf = queueOf

local function opWord(op)
    if op.op == "job" then return tostring(op.word or op.key) end
    if op.op == "keep" then
        return (tonumber(op.target) or 0) > 0 and ("keep " .. op.target .. " " .. op.name) or ("take out " .. op.name)
    end
    if op.op == "move" then return op.name .. ((tonumber(op.delta) or 0) < 0 and " up" or " down") end
    return "?"
end

-- the queued orders in words ("Hunting, keep 3 Soup"), or nil
function M.queuedText(uid)
    local q = queueOf(uid, false)
    if not (q and q[1]) then return nil end
    local parts = {}
    for i = 1, #q do parts[#parts + 1] = opWord(q[i]) end
    return table.concat(parts, ", ")
end

-- adds an order to the queue: a new job replaces a queued job, a new keep for a line replaces its queued keep
local function enqueue(uid, name, op)
    local q = queueOf(uid, true)
    if not q then return false, "could not queue it" end
    for i = #q, 1, -1 do
        local o = q[i]
        if o.op == op.op and (op.op == "job" or (op.op == "keep" and o.name == op.name)) then table.remove(q, i) end
    end
    if #q >= CFG.QUEUE_MAX then return false, "the queue for " .. name .. " is full" end
    q[#q + 1] = op
    return true, "Queued for when " .. name .. " is back in range: " .. opWord(op)
end

-- the card of a member out of range: where the post is, "missing" when near it and still not back, the last status
-- seen while loaded, the last wellbeing reading (while loaded, else 75's for the last day), the queued orders
function M.awayRow(row, uid, m, d, today, px, py)
    local where, dist = M.whereText(postOf(uid), px, py)
    local now = nowMs()
    AWAY[uid] = AWAY[uid] or now
    row.where, row.dist, row.tip = where, dist, M.RANGE_TIP
    if dist and dist <= CFG.NEAR and now - AWAY[uid] >= CFG.MISSING_MS then
        row.status, row.missing, row.where = "missing", true, M.MISSING
    end
    local last = d and type(d.last) == "table" and d.last[uid] or nil
    if type(last) == "table" and last.status then
        row.lastText = M.cap(last.status) .. (last.day and (", " .. M.whenText(last.day, today)) or "")
    end
    if type(last) == "table" and tonumber(last.wb) then
        row.wellbeing, row.why = tonumber(last.wb), tostring(last.why or "")
    elseif type(m) == "table" and tonumber(m.wb) then
        row.wellbeing, row.why = tonumber(m.wb), tostring(m.whyLong or m.why or "")
    end
    row.queued = M.queuedText(uid)
end

-- one row per crew member, by name
function M.workerRows()
    local rows = {}
    local d, today = store(), curDay()
    local W, P = Work(), Prod()
    local px, py = playerXY()
    for _, e in ipairs(entries()) do
        local b = liveBrain(e)
        local uid = b and uidOf(b) or nil
        if uid then
            local z = (e.zombie and not e.away) and e.zombie or nil
            local prog, raw = progOf(b)
            local st = stationOf(b)
            local row = { uid = uid, name = tostring(b.fullname or e.name or uid), away = z == nil, prog = prog,
                          st = st, trade = tradeWord(st) or "no trade", bench = type(b.workstation) == "table" }
            local J = Jobs()
            if prog == "NPCGuard" and isFn(J, "isReserve") then
                local okR, yes = pcall(J.isReserve, uid, prog)
                row.reserve = okR and yes == true
            end
            -- job
            if row.reserve then
                row.job, row.jobKey = "base reserve", "reserve"
            elseif prog == "NPCWork" then
                row.job, row.jobKey = (tradeWord(st) or "trade") .. " at the bench", st
            else
                row.job = PROG_WORD[prog or ""] or (prog and tostring(prog):gsub("^NPC", ""):lower()) or "?"
                row.jobKey = PROG_JOB[prog or ""]
            end
            if raw and raw ~= prog and PROG_WORD[raw] then row.job = row.job .. " (" .. PROG_WORD[raw] .. " now)" end
            -- bench tier
            row.tier = nil
            if row.bench and isFn(P, "StationTier") then pcall(function() row.tier = tonumber(P.StationTier(b)) end) end
            -- skill and points (75: the trades with work lines)
            local covered = W and st and type(W.REG) == "table" and W.REG[st] ~= nil
            local m = nil
            -- a member with no body is not granted her day here (81_CrewCatchUp settles it when she is back)
            if W and isFn(W, "member") then pcall(function() m = W.member(b, z, covered and true or false, z == nil) end) end
            if type(m) == "table" then
                local s = type(m.sk) == "table" and st and m.sk[st] or nil
                row.skill = (type(s) == "table" and s.lv) or m.lv
                row.skillDays = type(s) == "table" and (tonumber(s.d) or 0) or 0
                row.skillNeed = (tonumber(row.skill) or 1) * ((W.CFG and W.CFG.DAYS_PER_LEVEL) or 2)
                row.points, row.left = m.pts, m.bal
                -- the work days settled when they were back (81_CrewCatchUp), for the "Made today" tip
                local Cu = EmpireCrewCatchUp
                if isFn(Cu, "lastOf") and isFn(Cu, "text") then pcall(function() row.caught = Cu.text(Cu.lastOf(m)) end) end
            end
            -- wellbeing
            local wb, words, off, nd, hurt = nil, nil, nil, nil, false
            if W and isFn(W, "wellbeing") then pcall(function() wb, words, off, nd, hurt = W.wellbeing(b, z) end) end
            row.wellbeing, row.why = wb, words or ""
            row.needs = type(nd) == "table" and nd or nil
            if isFn(EmpireCrewSleep, "cardLine") then   -- 81: where they sleep (the card's "Sleeps in")
                pcall(function() row.sleeps, row.sleepsOk, row.sleepsTip = EmpireCrewSleep.cardLine(b, z) end)
            end
            -- status (1 Dec 2026, King: "right now it shows no one working"): working (at their job now), done for
            -- today (the day's work is done: counts with the working), needs you (can't work until King does
            -- something: the reason, and a button when there is one), resting, unwell, out of range; "no job" only
            -- for a member with no trade and no base job at all
            M.statusOf(row, b, z, prog, raw, st, off, hurt, W)
            -- 75's own words for them, when it has them (a scavenger out on a run says what they bring back)
            if z and W and isFn(W, "statusOf") then
                local okS, txt, kind = pcall(W.statusOf, b, z)
                if okS and type(txt) == "string" and txt ~= "" then
                    row.status = txt
                    kind = M.KIND_OLD[kind] or kind
                    if KIND_OK[kind] and not (kind == "idle" and row.kind ~= "idle") then row.kind = kind end
                end
            end
            if isFn(EmpireCrewPresence, "row") then pcall(EmpireCrewPresence.row, row, b, z, prog, raw) end   -- 82: Follow/Stay
            -- made today and in 7 days
            local per = d and d.who[uid] or nil
            row.today = today and madeList(per, today, today) or {}
            row.week = today and madeList(per, today - CFG.DAYS + 1, today) or {}
            if z then
                AWAY[uid] = nil
                -- what the card says once they are out of range
                if d then
                    if type(d.last) ~= "table" then d.last = {} end
                    d.last[uid] = { status = row.status, kind = row.kind, day = today, wb = row.wellbeing, why = row.why }
                end
            else
                M.awayRow(row, uid, m, d, today, px, py)
            end
            local at = #rows + 1
            for i = 1, #rows do if row.name < rows[i].name then at = i; break end end
            table.insert(rows, at, row)
        end
    end
    return rows
end

-- the header's counts
function M.totals(rows, econ)
    local t = { crew = #rows, working = 0, done = 0, needs = 0, idle = 0, resting = 0, unwell = 0, away = 0 }
    for _, r in ipairs(rows) do t[r.kind] = (t[r.kind] or 0) + 1 end
    econ = econ or {}
    t.food = econ.food or {}
    t.water = econ.water or {}
    t.top = econ.top or {}
    return t
end

-- ---------- 3. controls ----------
local function find(uid)
    for _, e in ipairs(entries()) do
        local b = liveBrain(e)
        if b and uidOf(b) == uid then
            local z = (e.zombie and not e.away) and e.zombie or nil
            return z, b
        end
    end
    return nil, nil
end
M.find = find

-- what the job box offers: every trade (NPC Crew's professions) and every base job, hers marked
function M.jobChoices(row)
    local J = Jobs()
    local list = {}
    if not J then return list end
    for _, st in ipairs(J.TRADES or {}) do
        list[#list + 1] = { key = st, label = "Trade: " .. ((J.TRADE_WORD or {})[st] or st),
            tip = "Works a " .. ((J.BENCH_LABEL or {})[st] or "bench") .. " in the base (a free one, or one taken over)." }
    end
    -- (1 Dec 2026) no sorting: King runs no sorter (63 CFG.MAX_SORTERS = 0), 79 files the crew's goods instead
    for _, job in ipairs(J.JOBS or {}) do
        if job.key ~= "haul" then
            list[#list + 1] = { key = job.key, label = "Base job: " .. job.word, tip = "Leaves the bench and does " .. job.word .. "." }
        end
    end
    if row then
        for _, c in ipairs(list) do if c.key == row.jobKey then c.current = true; c.label = c.label .. " (now)" end end
    end
    return list
end

-- a job key in a word or two for the queue: "Hunting", "Sorting"
function M.jobWord(key)
    local J = Jobs() or {}
    local w = (J.TRADE_WORD or {})[key]
    if not w then
        for _, job in ipairs(J.JOBS or {}) do if job.key == key then w = job.word end end
    end
    return M.cap(w or M.readable(key))
end

-- a trade or base job for them through 63's assignOne. Returns ok, message, and for a refusal its next step (63's
-- OPEN action: a button on the card).
function M.assign(player, uid, key)
    local J = Jobs()
    if not isFn(J, "assignOne") then return false, "Crew auto jobs (63_CrewAutoJobs) isn't loaded" end
    local z, b = find(uid)
    if not b then return false, "not in the crew any more" end
    if not z then return enqueue(uid, tostring(b.fullname or "This crew member"), { op = "job", key = key, word = M.jobWord(key) }) end
    local ok, done, msg, nxt = pcall(J.assignOne, player, z, key)
    if not ok then
        print(TAG .. "assign error: " .. tostring(done))
        return false, "could not assign: " .. tostring(done)
    end
    msg = tostring(msg or "")
    if done == true then return true, msg end
    return false, msg, type(nxt) == "table" and nxt or nil
end

-- what base storage holds of an item (NPC Crew's own count, Production.StockOf :8378), read at most every STOCK_MS
local STOCK = {}
local function stockOf(P, site, ft, z)
    local now = nowMs()
    local c = STOCK[ft]
    if c and now - c.t < CFG.STOCK_MS and now >= c.t then return c.n end
    local n = nil
    pcall(function() n = tonumber((P.StockOf(site, ft, z))) end)
    STOCK[ft] = { t = now, n = n }
    return n
end

-- her standing order; for a member out of range the saved brain's, read only (Production.Plan would write an empty one
-- into a brain without one, BanditsNPCProduction.lua:6369)
local function planRead(b, z)
    if not z then return type(b.prodPlan) == "table" and b.prodPlan or {} end
    local P, plan = Prod(), {}
    pcall(function() plan = P.Plan(b) or {} end)
    return type(plan) == "table" and plan or {}
end

-- her standing order as rows: name, keep target, in stock, work line or materials, points per batch, tier ok
function M.planRows(uid)
    local z, b = find(uid)
    local P = Prod()
    if not b then return {}, "not in the crew any more" end
    if not isFn(P, "Plan") then return {}, "NPC Crew's standing orders aren't available" end
    local st = stationOf(b)
    if not st then return {}, "no trade" end
    local plan = planRead(b, z)
    local W = Work()
    local site = nil
    if z then pcall(function() site = BanditsNPC.Haul.FindSite(z, 60) end) end
    local tier = 1
    if isFn(P, "StationTier") then pcall(function() tier = tonumber(P.StationTier(b)) or 1 end) end
    local rows = {}
    for i = 1, #plan do
        local e = plan[i]
        if type(e) == "table" then
            local r = nil
            if isFn(P, "RecipeByName") then pcall(function() r = P.RecipeByName(st, e.name) end) end
            local row = { index = i, name = tostring(e.name), target = tonumber(e.target) or 0, work = false, missing = r == nil }
            if r then
                row.out = r.output
                row.tierOk = (tonumber(r.minTier) or 1) <= tier
                row.minTier = tonumber(r.minTier) or 1
                if W and isFn(W, "isWorkLine") and W.isWorkLine(st, e.name) then
                    row.work = true
                    local line = type(W.REG) == "table" and W.REG[st] and W.REG[st][e.name] or nil
                    if line and isFn(W, "costOf") then pcall(function() row.cost = W.costOf(line, r, 1) end) end
                end
                if site then row.have = M.inStock(r.output, site, z, M.baseIndex()) end
            end
            rows[#rows + 1] = row
        end
    end
    return rows, nil, st
end

-- recipes of her trade not in her standing order yet: work lines first
function M.lineChoices(uid)
    local z, b = find(uid)
    local P = Prod()
    local list = {}
    if not (b and P and type(P.Recipes) == "table") then return list end
    local st = stationOf(b)
    local recipes = st and P.Recipes[st] or nil
    if type(recipes) ~= "table" then return list end
    local inPlan = {}
    for _, e in ipairs(planRead(b, z)) do if type(e) == "table" then inPlan[e.name] = true end end
    local W = Work()
    local work, mat = {}, {}
    for _, r in ipairs(recipes) do
        if type(r) == "table" and type(r.name) == "string" and not inPlan[r.name] then
            local isW = W and isFn(W, "isWorkLine") and W.isWorkLine(st, r.name)
            local c = { name = r.name, work = isW, label = r.name .. (isW and " (work line)" or " (materials)")
                .. (((tonumber(r.minTier) or 1) > 1) and (", tier " .. r.minTier) or "") }
            if isW then work[#work + 1] = c else mat[#mat + 1] = c end
        end
    end
    for _, c in ipairs(mat) do work[#work + 1] = c end
    return work
end

local function planIndex(b, name, z)
    local plan = planRead(b, z)
    for i = 1, #plan do if type(plan[i]) == "table" and plan[i].name == name then return i, plan end end
    return nil, plan
end

-- her body and brain (no body: out of range, the order is queued), or nil and the reason
local function withBody(uid)
    local z, b = find(uid)
    if not b then return nil, nil, "not in the crew any more" end
    local P = Prod()
    if not (isFn(P, "SetPlanTarget") and isFn(P, "MovePlanItem") and isFn(P, "Plan")) then
        return nil, nil, "NPC Crew's standing orders aren't available"
    end
    return z, b
end

local function record(z)
    pcall(function() BanditsNPC.Persistence.RecordSoon(z, "empireeconomy") end)
end

-- keep `target` in stock (0 or less takes the line out)
function M.setTarget(uid, name, target)
    local z, b, why = withBody(uid)
    if not b then return false, why end
    target = floor(tonumber(target) or 0)
    if not z then return enqueue(uid, tostring(b.fullname or "This crew member"), { op = "keep", name = name, target = target }) end
    local ok, res = pcall(Prod().SetPlanTarget, z, name, target)
    if not ok then return false, "NPC Crew refused: " .. tostring(res) end
    if res ~= true then
        return false, (target > 0) and "the standing order is full -- take a line out first" or (name .. " isn't in the standing order")
    end
    record(z)
    return true, (target > 0) and (name .. ": keep " .. target) or (name .. " taken out")
end

function M.moveLine(uid, name, delta)
    local z, b, why = withBody(uid)
    if not b then return false, why end
    local i, plan = planIndex(b, name, z)
    if not i then return false, name .. " isn't in the standing order" end
    local j = i + delta
    if j < 1 or j > #plan then return false, (delta < 0) and "already first" or "already last" end
    if not z then return enqueue(uid, tostring(b.fullname or "This crew member"), { op = "move", name = name, delta = delta }) end
    local ok, res = pcall(Prod().MovePlanItem, z, i, delta)
    if not (ok and res ~= false) then return false, "NPC Crew didn't move it" end
    record(z)
    return true, name .. ((delta < 0) and " moved up" or " moved down")
end

-- adds a line with its usual keep target (75's work-line keep, else 4 batches, 4-60)
function M.addLine(uid, name)
    local z, b, why = withBody(uid)
    if not b then return false, why end
    if planIndex(b, name, z) then return false, name .. " is already in the standing order" end
    local st = stationOf(b)
    local P = Prod()
    local r = nil
    if st and isFn(P, "RecipeByName") then pcall(function() r = P.RecipeByName(st, name) end) end
    if not r then return false, name .. " isn't a line of this trade" end
    local W = Work()
    local target = nil
    if isFn(W, "keepOf") then pcall(function() target = tonumber(W.keepOf(st, name)) end) end
    if not target then
        local batch = tonumber(r.outCount) or 1
        if isFn(P, "BatchOf") then pcall(function() batch = tonumber(P.BatchOf(r, 1)) or batch end) end
        target = math.max(4, math.min(60, batch * 4))
    end
    return M.setTarget(uid, name, target)
end

-- the queued orders of every member who is loaded again, in the order given (one console line each). Called by the
-- window's refresh and every ten game minutes. Returns how many members got theirs.
function M.applyQueued(player)
    local d = store()
    if not (d and type(d.queue) == "table") then return 0 end
    local any = false
    for _ in pairs(d.queue) do any = true; break end
    if not any then return 0 end
    if not player then pcall(function() player = getSpecificPlayer(0) end) end
    local n = 0
    for _, e in ipairs(entries()) do
        local b = liveBrain(e)
        local uid = b and uidOf(b) or nil
        local q = uid and d.queue[uid] or nil
        if q and e.zombie and not e.away then
            d.queue[uid] = nil
            local said = {}
            for _, op in ipairs(type(q) == "table" and q or {}) do
                local ok, msg = false, nil
                if op.op == "job" then ok, msg = M.assign(player, uid, op.key)
                elseif op.op == "keep" then ok, msg = M.setTarget(uid, op.name, op.target)
                elseif op.op == "move" then ok, msg = M.moveLine(uid, op.name, op.delta) end
                said[#said + 1] = (ok and "" or "not done: ") .. tostring(msg or opWord(op))
            end
            print(TAG .. tostring(b.fullname or uid) .. " is back in range; queued orders: " .. table.concat(said, "; "))
            n = n + 1
        end
    end
    return n
end

-- ---------- 3b. the next step of a refusal (1 Dec 2026) ----------
-- King: "i can't even assign him the job beacuse it says to draw zones first.... the whole system is fucked"
-- A base job 63 refuses for want of an area, a list or a crate comes back with its next step (63's OPEN.*: an action
-- { key, label, tip, run }) that opens NPC Crew's own tool or window for it. The window shows it as a button on the
-- card. A drag tool needs the world in view, so the window steps aside and opens again with the answer (setupDone).

-- the answer of a step: one console line, and the window (78) shows it on the member's card
function M.setupDone(uid, player, ok, msg, nxt)
    print(TAG .. tostring(msg))
    M.lastSetup = { uid = uid, ok = ok and true or false, msg = msg, fix = nxt }
    if isFn(M, "showSetup") then pcall(M.showSetup, player, uid, ok, msg, nxt) end
    return ok
end

-- runs a refusal's next step (its button) for that member. Returns ok, message, and "tool" when a drag tool started.
function M.runSetup(player, uid, nxt)
    if not (type(nxt) == "table" and isFn(nxt, "run")) then return false, "nothing to set up" end
    if mpClient() then return false, "Crew jobs work in single player only" end
    local z, b = find(uid)
    if not b then return false, "not in the crew any more" end
    if not z and not nxt.anyRange then return false, tostring(b.fullname or "This crew member") .. " is out of range: go near them first" end
    if not player then pcall(function() player = getSpecificPlayer(0) end) end
    local function done(ok, msg, again) return M.setupDone(uid, player, ok, msg, again) end
    local ok, r1, r2, r3 = pcall(nxt.run, player, z, done)
    if not ok then
        print(TAG .. "setup error: " .. tostring(r1))
        return false, "NPC Crew's tool didn't open: " .. tostring(r1)
    end
    return r1 == true, tostring(r2 or ""), r3
end

-- (1 Dec 2026) the Work areas tab (78): 63's work areas, each call guarded (63 missing or failing: false and why)
-- workAreas(player, sk) -> view; areaWorkers(player, sk, kind, id) -> list; areaDraw(player, sk, kind, prefer) ->
-- ok, msg, "tool"; areaDelete(player, sk, kind, id) / areaExtra(player, sk, kind, key) -> ok, msg;
-- areaAssign(player, sk, kind, id, uid, done) -> ok, msg (a later answer goes to done)
for _, op in ipairs({ "workAreas", "areaWorkers", "areaDraw", "areaDelete", "areaAssign", "areaExtra" }) do
    M[op] = function(...)
        local J = Jobs()
        if not isFn(J, op) then return false, "Crew auto jobs (63_CrewAutoJobs) isn't loaded" end
        if mpClient() then return false, "Crew jobs work in single player only" end
        local ok, r1, r2, r3 = pcall(J[op], ...)
        if not ok then
            print(TAG .. op .. " error: " .. tostring(r1))
            return false, "could not do that: " .. tostring(r1)
        end
        return r1, r2, r3
    end
end

-- ---------- 2b. data: production chains, what to bring back, rare finds, the stock table ----------
-- 75_CrewWork's production chains (built in parallel; read defensively: every call in a pcall, any field may be
-- missing). Everything here is cleaned for the screen: plain labels (never an item id or a key), numbers or nil.
local said = {}
local function sayOnce(key, line)
    if said[key] then return end
    said[key] = true
    print(TAG .. line)
end

local function str(v)
    if type(v) == "string" and v ~= "" then return v end
    if type(v) == "number" then return tostring(v) end
    return nil
end

local function num(v)
    v = tonumber(v)
    if v == nil or v ~= v or v == math.huge or v == -math.huge then return nil end
    return v
end

local function looksId(s) return type(s) == "string" and s:find("^%a[%w_]*%.[%w_]+$") ~= nil end

local function cap(s)
    s = tostring(s or "")
    if s == "" then return s end
    return string.upper(s:sub(1, 1)) .. s:sub(2)
end
M.cap = cap

-- a label for the screen: the label given (an item id becomes its display name), else the key in plain words
function M.plain(label, key)
    local s = str(label)
    if s then return looksId(s) and M.label(s) or s end
    local k = str(key)
    if k then return looksId(k) and M.label(k) or M.readable(k) end
    return nil
end

-- a short name for a card, a chip or a cell: the words before the first ", ", " - ", ": ", "; ", " from ", " for ",
-- " with " or " using " ("Scrap metal sheets from pots and pans, stage 4" -> "Scrap metal sheets"). The long label
-- stays in the tooltip. A label with no such break, or one that would leave under 4 letters, comes back whole.
local CUTS = { ", ", " - ", ": ", "; ", " from ", " for ", " with ", " using " }
function M.shortName(label)
    local s = tostring(label or "")
    local best = nil
    for _, c in ipairs(CUTS) do
        local i = s:find(c, 1, true)
        if i and i > 4 and (not best or i < best) then best = i end
    end
    if best then return (s:sub(1, best - 1):gsub("%s+$", "")) end
    return s
end

-- ---------- in stock anywhere in the base (1 Dec 2026) ----------
-- King: "they just put things whereever appropraite best... like if food or meat needs fridge it puts into fridge
-- space... and all these storage shows int he crew UI too economy". Crew hands off (79) files the crew's goods out of
-- their crates into the Empire boxes (fridge, freezer, tagged boxes). Three counts each see part of the base: NPC Crew's
-- StockOf (crew bins, drop crates, crew bags, goods in flight), 75's chain stock (the boxes inside the crew's base area)
-- and the Empire base index (31: every Empire box, fridges and freezers too, but no job crate and, while 79 files, no
-- drop crate). A good counts once wherever it sits: the first count plus what the index holds in the boxes that count
-- did not see. A box is told by its NPC Crew crate key (75's contKey: Storage.AddressOf + BinKey); a box NPC Crew
-- claims for any job, and every drop crate, is one StockOf counts.
local function boxKey(c)
    local seen = READ and READ.boxKeys
    if seen and seen[c] ~= nil then return seen[c] or nil end
    local k = nil
    local W = Work()
    if W and isFn(W, "contKey") then
        pcall(function() k = W.contKey(c) end)
    else
        pcall(function()
            local St = BanditsNPC.Storage
            local ad = St.AddressOf(c)
            if type(ad) == "table" and ad.x ~= nil then k = St.BinKey(ad.x, ad.y, ad.z or 0, ad.idx or 1) end
        end)
    end
    k = type(k) == "string" and k or nil
    if READ then READ.boxKeys = READ.boxKeys or {}; READ.boxKeys[c] = k or false end
    return k
end

-- the crate keys NPC Crew's StockOf counts at a crew base: every box it claims and the drop crates
local function crewKeys(site)
    local sk = tostring(site.x) .. "," .. tostring(site.y) .. "," .. tostring(site.z or 0)
    local cache = READ and READ.crewKeys
    if cache and cache[sk] then return cache[sk] end
    local set = {}
    local St = type(BanditsNPC) == "table" and BanditsNPC.Storage or nil
    if isFn(St, "ClaimedBins") then
        pcall(function() for k in pairs(St.ClaimedBins(site.x, site.y, site.z or 0) or {}) do set[k] = true end end)
    end
    if isFn(St, "Data") then
        pcall(function()
            local d = St.Data(site) or {}
            for _, f in ipairs({ "intake", "fishCrate", "yieldCrate" }) do if type(d[f]) == "string" then set[d[f]] = true end end
            if type(d.intakes) == "table" then for k in pairs(d.intakes) do set[k] = true end end
        end)
    end
    if READ then READ.crewKeys = READ.crewKeys or {}; READ.crewKeys[sk] = set end
    return set
end

-- what the base index holds of these items ({ ft, per }) in the boxes whose keys are not in `seen`
local function extraIn(idx, items, seen)
    local bt = type(idx) == "table" and type(idx.byType) == "table" and idx.byType or nil
    if not bt then return 0 end
    local n = 0
    for _, a in ipairs(items) do
        local rec = bt[a.ft]
        if type(rec) == "table" and type(rec.containers) == "table" then
            local each = type(rec.seenC) == "table" and rec.seenC or nil
            for _, c in ipairs(rec.containers) do
                local k = boxKey(c)
                if not (k and seen[k]) then
                    local h = (each and num(each[c])) or ((not each and #rec.containers == 1) and num(rec.count)) or 0
                    n = n + h * (num(a.per) or 1)
                end
            end
        end
    end
    return n
end

-- how many of an item the base holds, wherever it sits: NPC Crew's count at the crew base plus the Empire boxes it does
-- not see. No crew base: the base index alone. nil when neither can say.
function M.inStock(ft, site, z, idx)
    local P = Prod()
    local crew = (site and isFn(P, "StockOf")) and stockOf(P, site, ft, z) or nil
    local rec = type(idx) == "table" and type(idx.byType) == "table" and idx.byType[ft] or nil
    if not site then return type(rec) == "table" and num(rec.count) or nil end
    if type(rec) ~= "table" then return crew end
    local ok, extra = pcall(extraIn, idx, { { ft = ft, per = 1 } }, crewKeys(site))
    return (crew or 0) + (ok and extra or 0)
end

-- the crate keys of the boxes 75's chain stock counted (its busiest base: the one chainStatus reads), or nil
local function chainKeys()
    if READ and READ.chainKeys ~= nil then return READ.chainKeys or nil end
    local W = Work()
    local set = nil
    pcall(function()
        local best = nil
        for _, bc in pairs(W._bc or {}) do
            if type(bc) == "table" and bc.zone and type(bc.list) == "table" and (not best or #bc.list > #best.list) then
                best = bc
            end
        end
        if best then
            set = {}
            for _, s in ipairs(best.list) do if type(s) == "table" and s.key then set[s.key] = true end end
        end
    end)
    if READ then READ.chainKeys = set or false end
    return set
end

-- each good stage's stock plus what the Empire base holds of it in boxes 75 did not read. A drainable good (75 counts
-- it by the use, the index by the item) is left as 75 counted it.
local function addBaseStock(chains)
    local W = Work()
    local idx = M.baseIndex()
    local seen = chainKeys()
    if not (idx and seen and W and isFn(W, "goodOf")) then return end
    for _, c in ipairs(chains) do
        for _, s in ipairs(c.stages) do
            if (s.kind == "good" or s.kind == "loot") and s.stock ~= nil then
                local items, plain = {}, true
                pcall(function()
                    for _, a in ipairs(W.goodOf(s.key) or {}) do
                        if a.uses then plain = false elseif type(a.ft) == "string" then items[#items + 1] = a end
                    end
                end)
                if plain and #items > 0 then
                    local ok, extra = pcall(extraIn, idx, items, seen)
                    if ok then s.stock = s.stock + extra end
                end
            end
        end
    end
end

local KINDS = { good = true, work = true, station = true, loot = true }
local GROUPS = { raw = true, goods = true, loot = true }
M.LIMITS = { CHAINS = 12, STAGES = 12, WORKERS = 30, WANTED = 8, FINDS = 10 }
local LIM = M.LIMITS

local function names(v)
    local out = {}
    if type(v) == "string" and v ~= "" then out[1] = v; return out end
    if type(v) ~= "table" then return out end
    for i = 1, math.min(#v, LIM.WORKERS) do
        local n = str(v[i]) or (type(v[i]) == "table" and str(v[i].name)) or nil
        if n then out[#out + 1] = n end
    end
    return out
end

local function cleanStage(s, i, bn)
    if type(s) ~= "table" then return nil end
    local key = str(s.key) or ("stage" .. i)
    local stn = nil
    if type(s.stations) == "table" then
        stn = { label = M.plain(s.stations.label, nil) or "station", count = num(s.stations.count) or 0 }
    end
    local label = M.plain(s.label, s.key) or ("Stage " .. i)
    return { key = key, label = label, name = str(s.name) or M.shortName(label), kind = KINDS[s.kind] and s.kind or "good",
             stock = num(s.stock), madePerDay = num(s.madePerDay) or 0, usedPerDay = num(s.usedPerDay) or 0,
             workers = names(s.workers), stations = stn, short = str(s.short),
             group = GROUPS[s.group] and s.group or nil, bottleneck = bn ~= nil and key == bn }
end

-- chainStatus's list as the window shows it; chain.bottleneck is the stage (not its key)
function M.cleanChains(list)
    local out = {}
    if type(list) ~= "table" then return out end
    for i = 1, #list do
        local c = list[i]
        if type(c) == "table" and #out < LIM.CHAINS then
            local bn = str(c.bottleneck)
            local ch = { key = str(c.key) or ("chain" .. i), label = M.plain(c.label, c.key) or ("Chain " .. i),
                         advice = str(c.advice), stages = {}, bottleneck = nil }
            if type(c.stages) == "table" then
                for j = 1, #c.stages do
                    if #ch.stages >= LIM.STAGES then break end
                    local st = cleanStage(c.stages[j], j, bn)
                    if st then
                        ch.stages[#ch.stages + 1] = st
                        if st.bottleneck then ch.bottleneck = st end
                    end
                end
            end
            out[#out + 1] = ch
        end
    end
    return out
end

-- 75's production chains: chains, mode ("on" | "off" | "error"), why. A failing call is said once on the console.
function M.chains(player)
    local W = Work()
    if not (W and isFn(W, "chainStatus")) then return nil, "off" end
    if isFn(W, "pipelinesOn") then
        local ok, on = pcall(W.pipelinesOn)
        if not ok then
            sayOnce("on|" .. tostring(on), "pipelinesOn failed: " .. tostring(on))
            return nil, "error", tostring(on)
        end
        if on ~= true then return nil, "off" end
    end
    local ok, res = pcall(W.chainStatus, player)
    if not ok then
        sayOnce("chain|" .. tostring(res), "chainStatus failed: " .. tostring(res))
        return nil, "error", tostring(res)
    end
    if type(res) ~= "table" then return nil, "off" end
    local okC, list = pcall(M.cleanChains, res)
    if not okC then
        sayOnce("clean|" .. tostring(list), "chainStatus gave something unreadable: " .. tostring(list))
        return nil, "error", tostring(list)
    end
    local okB, err = pcall(addBaseStock, list)
    if not okB then sayOnce("bstock|" .. tostring(err), "base stock for the chains failed: " .. tostring(err)) end
    return list, "on"
end

-- the base index (31_BaseCache) as it stands, no rebuild: what a good's "in stock" reads when there are no chains
function M.baseIndex()
    local C = EmpireBaseCache
    local idx = nil
    if isFn(C, "peek") then pcall(function() idx = C.peek() end) end
    return type(idx) == "table" and idx or nil
end

local function countIn(idx, ft)
    local bt = type(idx) == "table" and type(idx.byType) == "table" and idx.byType or nil
    local rec = bt and bt[ft] or nil
    return type(rec) == "table" and num(rec.count) or nil
end

-- a good's stock for the Stock tab with no chains: wherever it sits in the base (M.inStock) at the crew base `at`
-- ({ site, z }, M.crewBase), or the base index alone when there is none
local function stockAt(at, ft, idx)
    if type(at) == "table" and at.site then
        local ok, n = pcall(M.inStock, ft, at.site, at.z, idx)
        if ok then return n end
    end
    return countIn(idx, ft)
end

-- the crew base the window counts stock at: the first loaded crew member's ({ site, z }), or nil
function M.crewBase()
    local H = type(BanditsNPC) == "table" and BanditsNPC.Haul or nil
    if not isFn(H, "FindSite") then return nil end
    for _, e in ipairs(entries()) do
        local z = (e.zombie and not e.away) and e.zombie or nil
        if z then
            local site = nil
            pcall(function() site = H.FindSite(z, 60) end)
            if type(site) == "table" then return { site = site, z = z } end
        end
    end
    return nil
end

-- with no chains: today's from-nothing work, one chain per trade (who works it, then each good and how many a day)
function M.fallbackChains(rows, econ, idx)
    local out, byTrade = {}, {}
    local function chainOf(st, trade)
        local key = tostring(st or "other")
        local c = byTrade[key]
        if c then return c end
        local workers = {}
        for _, r in ipairs(rows or {}) do if r.st == st then workers[#workers + 1] = r.name end end
        c = { key = key, label = cap(trade or M.readable(key)), stages = {}, fallback = true }
        c.stages[1] = { key = key .. "|work", label = "Daily work", name = "Daily work", kind = "work", madePerDay = 0, usedPerDay = 0,
                        workers = workers }
        byTrade[key] = c
        out[#out + 1] = c
        return c
    end
    for _, o in ipairs(type(econ) == "table" and econ.outputs or {}) do
        local c = chainOf(o.st, o.trade)
        if #c.stages < LIM.STAGES then
            c.stages[#c.stages + 1] = { key = tostring(o.ft), label = o.label, name = M.shortName(o.label), kind = "good",
                stock = countIn(idx, o.ft),
                madePerDay = num(o.avg or o.today) or 0, usedPerDay = 0, workers = {} }
        end
    end
    for _, r in ipairs(rows or {}) do
        if r.st and r.prog == "NPCWork" then chainOf(r.st, tradeWord(r.st)) end
    end
    return out
end

-- 1 Dec 2026: a card is two short lines, so 75's longer sentences come back as words that fit one each. A station to
-- build ("build a furnace (a primitive one will do) in the base") reads "Build a furnace" over "a primitive one will
-- do"; NPC Crew's manure crate and raking read what to do, and that crew hands off (79) does it when it is on. The
-- whole sentence stays in the tip.
local MANURE = {
    ["Manure crate"] = { "Set a manure crate", "a composter works, Animals tab", "crew hands off sets one soon" },
    ["Manure raking"] = { "Turn on manure raking", "in the Animals tab", "crew hands off turns it on soon" },
}
local function cleanWanted(w)
    local u = num(w.urgency) or 0
    if u < 0 then u = 0 elseif u > 1 then u = 1 end
    local label = M.plain(w.label, w.key) or "Something"
    local out = { label = label, name = M.shortName(label), examples = str(w.examples), feeds = str(w.feeds), urgency = u }
    local thing = out.examples and out.examples:match("^[Bb]uild (.+) in the base$")
    if thing then
        local hint = thing:match("%((.-)%)%s*$")
        thing = thing:gsub("%s*%(.-%)%s*$", "")
        local name, rest = thing:match("^(.-), (.+)$")
        out.build, out.tip = true, cap(out.examples)
        out.name = "Build " .. (name or thing)
        out.examples = hint or (rest and ("or a " .. rest)) or nil
    elseif MANURE[label] then
        local hands = false
        local H = EmpireCrewHandsOff
        if isFn(H, "filing") then pcall(function() hands = H.filing() == true end) end
        local t = MANURE[label]
        out.tip = label .. ": " .. tostring(out.examples or "")
        out.name, out.examples = t[1], hands and t[3] or t[2]
    end
    return out
end

-- what the crew want brought back (75's wanted(); most urgent first, at most 8): {} when there is none
function M.wantedList(player)
    local W = Work()
    local out = {}
    if not (W and isFn(W, "wanted")) then return out end
    local ok, res = pcall(W.wanted, player)
    if not ok then
        sayOnce("wanted|" .. tostring(res), "wanted failed: " .. tostring(res))
        return out
    end
    if type(res) ~= "table" then return out end
    for i = 1, #res do
        if type(res[i]) == "table" and #out < LIM.WANTED then out[#out + 1] = cleanWanted(res[i]) end
    end
    return out
end

-- the crew's rare finds on their runs (75's recentFinds(); newest first, at most 10): {} when there is none
function M.finds(player)
    local W = Work()
    local out = {}
    if not (W and isFn(W, "recentFinds")) then return out end
    local ok, res = pcall(W.recentFinds, player)
    if not ok then
        sayOnce("finds|" .. tostring(res), "recentFinds failed: " .. tostring(res))
        return out
    end
    if type(res) ~= "table" then return out end
    for i = 1, #res do
        local f = res[i]
        if type(f) == "table" and #out < LIM.FINDS then
            local label = M.plain(f.label, f.item) or "something"
            out[#out + 1] = { worker = str(f.worker) or "Someone", label = label, name = M.shortName(label),
                              day = num(f.day), trade = str(f.trade) }
        end
    end
    return out
end

-- "today", "yesterday", "3 days ago", or "day 12" when the day is not before today
function M.whenText(day, today)
    day, today = num(day), num(today)
    if not day then return "" end
    if not today then return "day " .. floor(day) end
    local d = floor(today - day + 0.5)
    if d == 0 then return "today" end
    if d == 1 then return "yesterday" end
    if d > 1 then return d .. " days ago" end
    return "day " .. floor(day)
end

-- the first n words of s, without a small word at the end ("sorting the storage", 2 -> "sorting")
local SMALL = { the = true, a = true, an = true, at = true, ["in"] = true, of = true, her = true, his = true, ["and"] = true,
                on = true, to = true, by = true }
function M.words(s, n)
    local out = {}
    for w in tostring(s or ""):gmatch("%S+") do
        if #out >= n then break end
        out[#out + 1] = w
    end
    while #out > 1 and SMALL[string.lower(out[#out])] do out[#out] = nil end
    return table.concat(out, " ")
end

-- the same crew member? "Lucy" names "Lucy Grey" (the chains name workers by first name)
function M.sameName(full, short)
    if type(full) ~= "string" or type(short) ~= "string" then return false end
    local a, b = full:lower(), short:lower()
    if a == b then return true end
    local fa, fb = a:match("^(%S+)"), b:match("^(%S+)")
    return (fa == b) or (fb == a)
end

-- what the window says about her: job chip (her trade or base job in a word or two, never a chain stage), status
-- line and its dot, the stages they work, what they are short of, their rare finds. The status words are
-- statusOf's (row.status); a short stage turns a "needs you" into what it needs.
function M.memberInfo(row, chains, finds)
    local info = { stages = {}, short = {}, finds = {}, kind = "idle", text = "", chip = "No job" }
    if type(row) ~= "table" then return info end
    local seen = {}
    for _, c in ipairs(chains or {}) do
        for _, s in ipairs(c.stages or {}) do
            for _, w in ipairs(s.workers or {}) do
                if M.sameName(row.name, w) then
                    info.stages[#info.stages + 1] = { chain = c.label, label = s.name or s.label, short = s.short,
                                                      bottleneck = s.bottleneck, made = s.madePerDay, fallback = c.fallback }
                    if s.short and not seen[s.short] then
                        seen[s.short] = true
                        info.short[#info.short + 1] = { why = s.short, stage = s.name or s.label }
                    end
                    break
                end
            end
        end
    end
    for _, f in ipairs(finds or {}) do
        if M.sameName(row.name, f.worker) then info.finds[#info.finds + 1] = f end
    end
    local job = tostring(row.job or ""):gsub(" %(.*%)$", "")
    if row.prog == "NPCWork" and row.st and str(row.trade) and row.trade ~= "no trade" then
        info.chip = cap(M.words(row.trade, 2))
    elseif tostring(row.status or ""):find("^no job") then
        info.chip = "No job"
    elseif job ~= "" and job ~= "?" then
        info.chip = cap(M.words(M.shortName(job), 2))
    end
    local kind, text = row.kind or "idle", tostring(row.status or "")
    -- a stage they work is short and they are not working it now: that is what they need from King
    if info.short[1] and (kind == "needs" or (kind == "idle" and row.st)) and not row.fix then
        kind, text = "needs", "needs you: " .. tostring(info.short[1].why):gsub("^needs ", "")
    end
    info.fix = row.fix
    -- out of range: where they are (or "Missing"), what they last did, the orders waiting for them
    if row.away then
        kind, text = row.missing and "missing" or "away", row.where or "Out of range"
        info.tip = row.tip
        info.last = row.lastText
        info.queued = row.queued and ("Queued: " .. row.queued .. " (when back in range)") or nil
    end
    info.kind, info.text = kind, cap(text)
    return info
end

-- what a line takes per batch, in words ("2 planks, 1 nails"), "" for a from-nothing line, nil when not known
function M.lineUses(name)
    local W = Work()
    if not (W and isFn(W, "lineInputs")) then return nil end
    local ok, res = pcall(W.lineInputs, name)
    if not ok or type(res) ~= "table" then return nil end
    local parts = {}
    for i = 1, #res do
        local e = res[i]
        if type(e) == "table" then
            parts[#parts + 1] = fmt1(num(e.n) or 1) .. " " .. (M.plain(e.label, e.item) or "?")
        end
    end
    return table.concat(parts, ", ")
end

-- soonest to run out first (no end date last), then losing most, then by name
local function stockBefore(a, b)
    if a.daysLeft and b.daysLeft then
        if a.daysLeft ~= b.daysLeft then return a.daysLeft < b.daysLeft end
    elseif a.daysLeft then return true
    elseif b.daysLeft then return false end
    if a.net ~= b.net then return a.net < b.net end
    return tostring(a.label) < tostring(b.label)
end

-- one row per good: { label, group = raw | goods | loot, stock (or nil), made, used, net (a day), daysLeft (or nil:
-- not running out) }. From the chains (a good in two chains is one row) or, with none, from the books.
function M.stockRows(chains, econ, idx, at)
    local rows, by = {}, {}
    local function get(key, label, group)
        local r = by[key]
        if not r then
            r = { key = key, label = label, name = M.shortName(label), group = group, made = 0, used = 0 }
            by[key] = r
            rows[#rows + 1] = r
        end
        return r
    end
    if type(chains) == "table" and #chains > 0 then
        for _, c in ipairs(chains) do
            local last = nil
            for i, s in ipairs(c.stages or {}) do if s.kind == "good" then last = i end end
            for i, s in ipairs(c.stages or {}) do
                if s.kind == "good" or s.kind == "loot" then
                    local g = s.group or (s.kind == "loot" and "loot") or (i == last and "goods") or "raw"
                    local r = get(s.key, s.label, g)
                    if r.stock == nil then r.stock = s.stock end
                    if (s.madePerDay or 0) > r.made then r.made = s.madePerDay end
                    if (s.usedPerDay or 0) > r.used then r.used = s.usedPerDay end
                    if g == "goods" and r.group == "raw" then r.group = "goods" end
                end
            end
        end
    elseif type(econ) == "table" then
        for _, o in ipairs(econ.outputs or {}) do
            local r = get(o.ft, o.label, "goods")
            r.made = r.made + (num(o.avg or o.today) or 0)
            if r.stock == nil then r.stock = stockAt(at, o.ft, idx) end
        end
        -- materials only: what the crew eat is one line on the Economy tab, never a row per kind of food
        for _, e in ipairs(econ.inputs or {}) do
            if e.kind == "material" and e.ft ~= "?" then
                local r = get(e.ft, e.label, "raw")
                r.used = r.used + (num(e.avg or e.today) or 0)
                if r.stock == nil then r.stock = stockAt(at, e.ft, idx) end
            end
        end
    end
    for _, r in ipairs(rows) do
        r.net = r.made - r.used
        r.daysLeft = (r.net < -1e-9 and r.stock) and (math.max(0, r.stock) / -r.net) or nil
    end
    for i = 2, #rows do
        local v = rows[i]
        local j = i - 1
        while j >= 1 and stockBefore(v, rows[j]) do rows[j + 1] = rows[j]; j = j - 1 end
        rows[j + 1] = v
    end
    return rows
end

-- ---------- 2c. the Economy tab: what goes in, what comes out, one row a chain (1 Dec 2026) ----------
-- King: "right now economy UI stil shows useless shitlike lollipop being consumed used up in2 days... like just have a
-- what goes into the pipeline and what comes out... make things simple and clear". So food is one line (meals a day,
-- and how long the food the crew eat lasts), water one line, the materials each chain takes in one line a chain, one
-- line per good that comes out, and each chain one row with its slowest link. Rates are a day: the 7-day average (75's
-- ledger for the chains, our books without them), today beside it.

-- today's made and used of a chain stage from 75's ledger (the ledger's group is the stage's key for nearly every
-- stage), or nil
local function stageToday(key)
    local W = Work()
    if not (W and isFn(W, "pipeData") and isFn(W, "today")) then return nil end
    local r = nil
    pcall(function()
        local P = W.pipeData()
        local day = type(P) == "table" and type(P.led) == "table" and P.led[W.today()] or nil
        r = type(day) == "table" and day[key] or nil
    end)
    if type(r) ~= "table" then return nil end
    return num(r.m) or 0, num(r.u) or 0
end

-- a stage's name for a line or a row: its short name without the bracket ("Fertilizer (uses)" -> "Fertilizer")
local function lineName(s)
    local n = tostring(s.name or s.label or "?")
    local cut = n:gsub("%s*%(.-%)%s*$", "")
    return cut ~= "" and cut or n
end

-- flow(chains, econ) -> { food = { perDay, today, stock, daysLeft }, water = { perDay, today },
--   mats = { { key, label (the chain), items = { { label, perDay, today } } } },
--   out = { { key, label, perDay, today, made, used, chain } } }
-- With chains: what goes in is what no step makes (loot, and goods from outside), under the first chain that takes it;
-- what comes out is each made good the chains do not use up (made minus used), and a chain's last good when nothing
-- else takes it. With none: the materials the trades used (one line) and each good made.
function M.flow(chains, econ)
    econ = type(econ) == "table" and econ or {}
    local f, w = econ.food or {}, econ.water or {}
    local res = { food = { perDay = f.avg, today = f.today or 0, stock = f.stock, daysLeft = f.daysLeft, near = f.near,
                           each = f.each, away = f.away, model = f.model, kcalToday = f.kcalToday, kcalAvg = f.kcalAvg,
                           stockKcal = f.stockKcal, needKcal = f.needKcal, crew = f.crew, items = f.items,
                           itemsAvg = f.itemsAvg },
                  water = { perDay = w.perDay or w.avg, today = w.today or 0, stockL = w.stockL, daysLeft = w.daysLeft,
                            endless = w.endless }, mats = {}, out = {} }
    if type(chains) == "table" and #chains > 0 then
        local made, taken, seenIn, seenOut, outBy = {}, {}, {}, {}, {}
        for _, c in ipairs(chains) do
            for _, s in ipairs(c.stages or {}) do
                if s.kind == "work" then made[s.key] = true
                elseif s.kind == "good" or s.kind == "loot" then taken[s.key] = true end
            end
        end
        for _, c in ipairs(chains) do
            local items, lastWork = {}, nil
            for i, s in ipairs(c.stages or {}) do if s.kind == "work" then lastWork = i end end
            for i, s in ipairs(c.stages or {}) do
                if (s.kind == "loot" or (s.kind == "good" and not made[s.key])) and not seenIn[s.key] then
                    seenIn[s.key] = true
                    local _, tu = stageToday(s.key)
                    items[#items + 1] = { key = s.key, label = lineName(s), perDay = s.usedPerDay or 0, today = tu }
                elseif s.kind == "work" and not seenOut[s.key] then
                    local net = (s.madePerDay or 0) - (s.usedPerDay or 0)
                    if net > 0.05 or (i == lastWork and not taken[s.key]) then
                        seenOut[s.key] = true
                        local tm, tu = stageToday(s.key)
                        local o = { key = s.key, label = lineName(s), perDay = math.max(0, net),
                            today = tm and math.max(0, tm - (tu or 0)) or nil, made = s.madePerDay or 0,
                            used = s.usedPerDay or 0, chain = c.label }
                        -- one line a product: the same good from two steps is added up
                        local same = outBy[o.label]
                        if same then
                            same.perDay, same.made, same.used = same.perDay + o.perDay, same.made + o.made, same.used + o.used
                            if o.today then same.today = (same.today or 0) + o.today end
                        else
                            outBy[o.label] = o
                            res.out[#res.out + 1] = o
                        end
                    end
                end
            end
            if #items > 0 then res.mats[#res.mats + 1] = { key = c.key, label = c.label, items = items } end
        end
        return res
    end
    local items = {}
    for _, e in ipairs(econ.inputs or {}) do
        if e.kind == "material" then
            items[#items + 1] = { key = e.ft, label = M.shortName(e.label), perDay = num(e.avg) or num(e.today) or 0, today = e.today }
        end
    end
    if #items > 0 then res.mats[1] = { key = "materials", label = "Materials", items = items } end
    local by = {}
    for _, o in ipairs(econ.outputs or {}) do
        local r = by[o.ft]
        if not r then
            r = { key = o.ft, label = M.shortName(o.label), perDay = 0, today = 0, made = 0, used = 0, chain = o.trade }
            by[o.ft] = r
            res.out[#res.out + 1] = r
        end
        r.perDay = r.perDay + (num(o.avg) or num(o.today) or 0)
        r.today = r.today + (num(o.today) or 0)
        r.made = r.perDay
    end
    return res
end

-- the planner's button (80_CrewPlanner, built beside this): EmpireCrewPlanner.open(player), or nil when it isn't there
function M.plannerStep()
    local P = EmpireCrewPlanner
    if not isFn(P, "open") then return nil end
    return { key = "plan", label = "Best jobs", tip = "Plans every crew member's job for the chains, and lists what you must do.",
             run = function(player) P.open(player); return true, "The job planner is open." end }
end

local function rateText(v)
    v = tonumber(v) or 0
    if v <= 0.05 then return "0" end
    return fmt1(v)
end

-- the first words of 75's advice: "Bring logs: the smith burns them into charcoal." -> "Bring logs"
local function firstWords(s)
    s = str(s)
    if not s then return nil end
    s = s:gsub("[:;].*$", ""):gsub("%.%s.*$", ""):gsub("%.$", "")
    return s ~= "" and s or nil
end

-- what King can open for the slowest link: the Animals tab when dung holds it up; when logs do, trees to clear for the
-- forester (their base has none), or the planner when nobody is a forester; the planner for a step nobody works
local function stepFor(s, text, rows, player)
    local J = Jobs()
    local t = tostring(text or ""):lower()
    local function base(job, setup)
        if not isFn(J, "baseStep") then return nil end
        local ok, a = pcall(J.baseStep, player, job, setup)
        return (ok and type(a) == "table") and a or nil
    end
    if t:find("dung", 1, true) or t:find("manure", 1, true) then return base(nil, "animals") end
    if t:find("logs", 1, true) then
        for _, r in ipairs(rows or {}) do
            if r.jobKey == "forest" and not r.away then
                local a = base("forest")
                if a then a.uid = r.uid; return a, "No trees marked to clear: " .. r.name .. " has nowhere to cut logs" end
                return nil
            end
        end
        return M.plannerStep(), "No forester: nobody cuts logs"
    end
    if s.kind == "work" and #(s.workers or {}) == 0 then return M.plannerStep() end
    return nil
end

local KIND_TIP = { loot = "loot you bring in", good = "a good", work = "crew work", station = "a station in the base" }

-- one row a chain for the Economy tab: { key, label, nodes = { { label, full, kind, value, tone, slow, tip } }, slow
-- (the node's index), why (plain words), fix (an action: label, tip, run, and uid when it is a member's) }. The
-- slowest link is 75's bottleneck, else the first step nobody works; its reason is the stage's own ("needs a Forge in
-- the base"), else the first words of 75's advice ("Bring logs"). The button is there only when King has something
-- to open (stepFor).
function M.chainRows(chains, rows, player)
    local out = {}
    for _, c in ipairs(type(chains) == "table" and chains or {}) do
        local r = { key = c.key, label = c.label, nodes = {}, fallback = c.fallback == true }
        local slow, idle = nil, nil
        for i, s in ipairs(c.stages or {}) do
            local n = { key = s.key, label = lineName(s), full = s.label, kind = s.kind }
            local tip = s.label .. " (" .. (KIND_TIP[s.kind] or "a good") .. ")"
            if s.kind == "station" then
                local k = (s.stations and num(s.stations.count)) or 0
                n.value, n.tone = (k > 0) and ("x" .. floor(k)) or "none", (k > 0) and "dim" or "bad"
                tip = tip .. ": " .. ((k > 0) and (floor(k) .. " in the base") or "none in the base")
            elseif s.kind == "work" and r.fallback then
                -- a trade with no chains starts with who works it ("Mia", "Mia +2", "No one"), then what they make
                local ws = s.workers or {}
                n.label = (#ws == 0) and "No one" or ((#ws == 1) and tostring(ws[1]) or (tostring(ws[1]) .. " +" .. (#ws - 1)))
                n.value, n.tone = "", (#ws == 0) and "warn" or "dim"
                tip = c.label .. ": " .. ((#ws == 0) and "nobody works this trade now" or (table.concat(ws, ", ") .. " work it"))
            elseif s.kind == "work" and #(s.workers or {}) == 0 then
                n.value, n.tone = "no one", "warn"
                tip = tip .. ": nobody works it"
                idle = idle or i
            elseif s.kind == "work" then
                n.value, n.tone = rateText(s.madePerDay), ((s.madePerDay or 0) > 0.05) and "ok" or "dim"
                tip = tip .. ": " .. table.concat(s.workers, ", ") .. " make " .. rateText(s.madePerDay) .. " a day"
            else
                local v = ((s.usedPerDay or 0) > 0.05) and s.usedPerDay or (s.madePerDay or 0)
                n.value, n.tone = rateText(v), (v > 0.05) and "text" or "dim"
                tip = tip .. ": " .. rateText(s.usedPerDay) .. " used and " .. rateText(s.madePerDay) .. " made a day"
                    .. (s.stock and (", " .. fmt1(s.stock) .. " in stock") or "")
            end
            if s.short then tip = tip .. ". " .. cap(s.short) end
            n.tip = tip .. "."
            if s.bottleneck and not slow then slow = i end
            r.nodes[#r.nodes + 1] = n
        end
        if not slow and idle and not r.fallback then slow = idle end
        if slow then
            local s = c.stages[slow]
            r.slow = slow
            r.nodes[slow].slow = true
            local nobody = s.kind == "work" and #(s.workers or {}) == 0
            r.why = (s.short and cap(s.short)) or (nobody and "No one works it") or firstWords(c.advice) or "Holds the chain up"
            local fix, why = stepFor(s, tostring(s.short or "") .. " " .. tostring(c.advice or "") .. " " .. tostring(s.label), rows, player)
            r.fix = fix
            if why and fix then r.why = why end
            r.advice = c.advice
        end
        out[#out + 1] = r
    end
    return out
end

-- a chain row's next step: a member's (fix.uid) goes through runSetup; the base's own (an NPC Crew tab, the planner)
-- runs with no member, and its later answer comes back to the Economy tab (M.showStep, 78)
function M.runStep(player, nxt)
    if not (type(nxt) == "table" and isFn(nxt, "run")) then return false, "nothing to set up" end
    if nxt.uid then return M.runSetup(player, nxt.uid, nxt) end
    if mpClient() then return false, "Crew jobs work in single player only" end
    if not player then pcall(function() player = getSpecificPlayer(0) end) end
    local function done(ok, msg)
        print(TAG .. tostring(msg))
        if isFn(M, "showStep") then pcall(M.showStep, player, ok == true, tostring(msg or "")) end
    end
    local ok, r1, r2, r3 = pcall(nxt.run, player, nil, done)
    if not ok then
        print(TAG .. "setup error: " .. tostring(r1))
        return false, "NPC Crew's window didn't open: " .. tostring(r1)
    end
    return r1 == true, tostring(r2 or ""), r3
end

-- ---------- the Hands off tab (79_CrewHandsOff) ----------
-- King: "ok add the hands off section and switch now". What the crew's automation does without a click (their goods
-- filed into the Empire store, their crates set, every pen given a keeper, trough roles and manure raking), what it
-- needs from King, and its switch. handsOffView(status, player) turns EmpireCrewHandsOff.status into lines:
--   { state = "on" | "off" | "missing" | "disabled" | "nocrew" | "nobase", switch (the switch can be pressed), head (one
--     sentence: what it does now), notes = { dim lines }, needs = { { text, tip, fix } }, sections = { { title, lines =
--     { { label, value, tone, tip } } } } }.
-- A need is something only King can do (place a box, set up a pen two crew bases share, find a keeper); its fix is the
-- button that helps (the Animals tab, Best jobs), or none. Nothing here writes.
local HANDS_HEAD = {
    on = "ON: the crew's goods go into your storage (fresh food to the fridge, meat and fish to the freezer, the rest"
        .. " to its box), and their crates and pens are set up for you. What you set by hand stays yours.",
    off = "OFF: the crew keep their goods in their own crates, and nothing is set up for you.",
}
M.HANDS_HEAD = HANDS_HEAD

local function plural(n, one, many) return n .. " " .. ((n == 1) and one or (many or (one .. "s"))) end

local function crateText(c)
    if type(c) ~= "table" then return nil end
    local at = str(c.box) or (str(c.where) and ("a box at " .. c.where)) or "a box"
    return at .. ((c.by == "auto") and ", set for you" or ", set by you")
end

local function troughText(z)
    if z.loaded == false then return "troughs: out of range" end
    local w, f, n = 0, 0, 0
    for _, t in ipairs(z.troughs or {}) do
        if t.role == "w" then w = w + 1 elseif t.role == "f" then f = f + 1 else n = n + 1 end
    end
    if w + f + n == 0 then return "no troughs" end
    local parts = {}
    if w > 0 then parts[#parts + 1] = w .. " water" end
    if f > 0 then parts[#parts + 1] = f .. " feed" end
    if n > 0 then parts[#parts + 1] = n .. " not set" end
    return "troughs: " .. table.concat(parts, ", ")
end

local function herdText(z)
    local g = type(z) == "table" and z.governor or nil
    if type(g) ~= "table" or not str(g.text) then return nil end
    return "herd: " .. tostring(g.text)
end

function M.handsOffView(st, player)
    local v = { state = "missing", switch = false, notes = {}, needs = {}, sections = {} }
    if type(st) ~= "table" then
        v.head = "Hands off isn't loaded (Empire QoL's 79_CrewHandsOff)."
        return v
    end
    if st.enabled == false then
        v.state, v.head = "disabled", "Hands off is turned off in this build of Empire QoL."
        return v
    end
    v.switch = true
    v.on = st.auto ~= false
    if str(st.why) then
        v.state, v.head = "nocrew", "Hands off needs NPC Crew: " .. tostring(st.why) .. "."
        return v
    end
    v.state = v.on and "on" or "off"
    v.head = v.on and HANDS_HEAD.on or HANDS_HEAD.off
    local bases = type(st.bases) == "table" and st.bases or {}
    if #bases == 0 then
        v.state = "nobase"
        v.notes[1] = "No crew base yet: once your crew have a base, its crates and pens show here."
        return v
    end
    if v.on and st.inBase == false then
        v.notes[#v.notes + 1] = "Filing runs while you're in your Empire base: until you're back, the crew's goods wait"
            .. " in their crates."
    end
    local range = num(st.range) or 45
    local many = #bases > 1
    local keeperWarned = false
    for i, b in ipairs(bases) do
        local where = many and ("Crew base " .. i .. ": ") or ""
        local zones = type(b.zones) == "table" and b.zones or {}
        local own = 0
        for _, z in ipairs(zones) do if not z.shared then own = own + 1 end end
        -- what only King can do
        if v.on then
            if not b.collection then
                v.needs[#v.needs + 1] = { text = where .. "No collection crate: place an empty box within " .. range
                    .. " tiles of the crew base.", tip = "The crew drop what they make into it. Hands off takes the nearest"
                    .. " empty plain box (no storage tag, not a fridge) within " .. range .. " tiles." }
            end
            if own > 0 and not b.dung then
                v.needs[#v.needs + 1] = { text = where .. "No manure crate: place an empty box near the pens.",
                    tip = "The animal keepers rake manure into it; the ammo chain turns it into nitre." }
            end
            local n = num(b.stuck) or 0
            if n > 0 then
                v.needs[#v.needs + 1] = { text = where .. plural(floor(n), "item") .. " in the crew's crates "
                    .. ((n == 1) and "has" or "have") .. " no storage with room: free some space, or tag a box for "
                    .. ((n == 1) and "it." or "them."), tip = "They stay in the crew's crates until a box for them has room." }
            end
            for _, z in ipairs(zones) do
                local pen = "Pen \"" .. tostring(z.name or "?") .. "\""
                if z.shared then
                    local fix = nil
                    local J = Jobs()
                    if isFn(J, "baseStep") then
                        local ok, a = pcall(J.baseStep, player, nil, "animals")
                        if ok and type(a) == "table" then fix = a end
                    end
                    v.needs[#v.needs + 1] = { text = where .. pen .. " is in reach of two crew bases, so it's yours to set"
                        .. " up: its keeper, troughs and manure raking.", fix = fix,
                        tip = "A pen two crew bases both count is never changed by hands off." }
                elseif st.keeperOff then
                    if not keeperWarned then
                        keeperWarned = true
                        v.needs[#v.needs + 1] = { text = "NPC Crew's animal keeping is switched off, so no pen is set up.",
                            tip = "Turn it on in NPC Crew's own settings." }
                    end
                elseif #(z.keepers or {}) == 0 then
                    v.needs[#v.needs + 1] = { text = where .. pen .. " has no keeper: nobody in this base keeps animals.",
                        fix = M.plannerStep(), tip = "Best jobs makes someone an animal keeper when a pen needs one." }
                elseif type(z.governor) == "table" and z.governor.state == "blocked"
                        and tostring(z.governor.text or ""):find("feed trough", 1, true) then
                    v.needs[#v.needs + 1] = { text = where .. pen .. " needs one feed trough and one water trough for a safe herd.",
                        tip = "Hands off balances roles it assigned. If every role was set by you, change or empty one trough for feed." }
                end
            end
        end
        -- the crates
        local title = many and ("Crew base " .. i .. ": crates") or "Crates"
        local lines = {}
        local function crate(label, c, always, missing)
            local t = crateText(c)
            if t then lines[#lines + 1] = { label = label, value = t, tone = "text" }
            elseif always then lines[#lines + 1] = { label = label, value = missing or "none yet", tone = v.on and "warn" or "dim" } end
        end
        crate("Collection crate", b.collection, true)
        crate("Produce crate", b.produce, false)
        crate("Fish crate", b.fish, false)
        crate("Manure crate", b.dung, own > 0)
        if type(b.extra) == "table" and #b.extra > 0 then
            local names = {}
            for _, c in ipairs(b.extra) do names[#names + 1] = str(c.box) or str(c.where) or "a box" end
            lines[#lines + 1] = { label = "More collection crates", value = table.concat(names, "; "), tone = "text" }
        end
        v.sections[#v.sections + 1] = { title = title, lines = lines }
        -- the pens
        lines = {}
        for _, z in ipairs(zones) do
            local val
            if z.shared then
                val = "in reach of two crew bases: yours to set up"
            else
                local ks = z.keepers or {}
                local who = (#ks == 0) and "no keeper" or ((#ks == 1) and (tostring(ks[1]) .. " keeps it")
                    or (table.concat(ks, ", ") .. " keep it"))
                val = who .. "; raking " .. (z.raking and "on" or "off") .. "; " .. troughText(z)
                local herd = herdText(z)
                if herd then val = val .. "; " .. herd end
            end
            lines[#lines + 1] = { label = tostring(z.name or "?"), value = val,
                tone = (z.shared or #(z.keepers or {}) == 0 or
                    (type(z.governor) == "table" and (z.governor.state == "blocked" or z.governor.state == "error")))
                    and "warn" or "text" }
        end
        if #lines == 0 then lines[1] = { label = "None", value = "no animal pen in reach of this base", tone = "dim" } end
        v.sections[#v.sections + 1] = { title = many and ("Crew base " .. i .. ": pens") or "Pens", lines = lines }
        -- what was filed lately (this session)
        lines = {}
        for _, e in ipairs(type(b.filed) == "table" and b.filed or {}) do
            local n = floor(num(e.n) or 1)
            lines[#lines + 1] = { label = n .. " " .. tostring(e.name or "?"), value = "into " .. tostring(e.to or "?")
                .. " (from the " .. tostring(e.from or "crew's crate") .. ")", tone = "text" }
        end
        if #lines == 0 then
            lines[1] = { label = "Nothing yet", value = v.on and "the crew's goods show here as they are filed" or "filing is off",
                tone = "dim" }
        end
        v.sections[#v.sections + 1] = { title = many and ("Crew base " .. i .. ": filed lately") or "Filed lately", lines = lines }
    end
    return v
end

-- the tab's data: EmpireCrewHandsOff.status, read once (the window calls it with every refresh, with its economy() so
-- the water card's numbers are the window's)
function M.handsOff(player, econ)
    local H = EmpireCrewHandsOff
    local v
    if not isFn(H, "status") then v = M.handsOffView(nil, player) else v = M.handsOffView(H.status(player), player) end
    -- 82_CrewWoodYard: no rope for the wood yard, a full wood yard (only King can fix either)
    local WY = EmpireWoodYard
    if type(v) == "table" and type(v.needs) == "table" and isFn(WY, "kingNeeds") then
        local ok, list = pcall(WY.kingNeeds)
        if ok and type(list) == "table" then
            for _, n in ipairs(list) do
                if type(n) == "table" and type(n.text) == "string" then v.needs[#v.needs + 1] = n end
            end
        end
    end
    if type(v) == "table" and type(v.needs) == "table" and isFn(EmpireCrewSleep, "needs") then   -- 81: the Beds line
        pcall(function() for _, n in ipairs(EmpireCrewSleep.needs()) do v.needs[#v.needs + 1] = n end end)
    end
    -- 84_CrewHunger: how long the food lasts, first (a card below FOOD_CARD_DAYS, else a line)
    if type(v) == "table" and type(v.needs) == "table" then
        local ok, c = pcall(M.foodCard, player)
        local nAt, sAt = 1, 1
        if ok and type(c) == "table" then
            if c.need then table.insert(v.needs, 1, c.need); nAt = 2
            elseif c.line then
                v.sections = type(v.sections) == "table" and v.sections or {}
                table.insert(v.sections, 1, { title = "Food", lines = { c.line } }); sAt = 2
            end
            -- sealed cans, no opener: a to-do right after the food one
            if type(c.cans) == "table" then table.insert(v.needs, nAt, c.cans); nAt = nAt + 1 end
        end
        -- 84_CrewThirst: how long the water lasts, right after the food
        local okW, cw = pcall(M.waterCard, player, type(econ) == "table" and econ.water or nil)
        if okW and type(cw) == "table" then
            if cw.need then table.insert(v.needs, nAt, cw.need)
            elseif cw.line then
                v.sections = type(v.sections) == "table" and v.sections or {}
                table.insert(v.sections, math.min(sAt, #v.sections + 1), { title = "Water", lines = { cw.line } })
            end
        end
    end
    return v
end

-- the tab's switch: 79's toggle (its halo says ON / OFF)
function M.handsOffToggle(player)
    if mpClient() then return false, "Hands off works in single player only" end
    if type(EmpireQoL_CrewHandsOffToggle) ~= "function" then return false, "Hands off isn't loaded" end
    local on = EmpireQoL_CrewHandsOffToggle(player)
    return true, on and "Hands off is on." or "Hands off is off."
end

-- the sealed cans in storage nobody can open (no can opener or sharp knife in the crew's storage): pieces, or nil
function M.cansShut()
    local H = EmpireCrewHunger
    if not isFn(H, "cansShut") then return nil end
    local ok, c = pcall(H.cansShut)
    return (ok and type(c) == "table" and (tonumber(c.n) or 0) > 0) and floor(c.n) or nil
end
-- (2 Dec 2026, the frame check: "3 cans: needs a can opener." read as a status) next to a food figure, short: "3 sealed
-- cans not counted: no can opener"; and what to do, a sentence: the Hands off to-do and the Economy tab's line
function M.cansWords(n)
    n = floor(tonumber(n) or 0)
    return n .. ((n == 1) and " sealed can" or " sealed cans") .. " not counted: no can opener"
end
function M.cansTodo(n)
    n = floor(tonumber(n) or 0)
    return n .. ((n == 1) and " can" or " cans") .. " the crew can't open: put a can opener or a sharp knife in a crew box. "
        .. ((n == 1) and "It isn't" or "They aren't") .. " counted as food until then."
end

-- ---------- the food line's reason (1 Dec 2026) ----------
-- short, for the header and the Economy tab's food line, or nil: NPC Crew's needs are off, or the crew were mostly out
-- of range (their hunger stood still) and no catch-up meals were booked for that time
function M.foodWhy(f)
    f = type(f) == "table" and f or {}
    local m = f.model
    if type(m) == "table" and (tonumber(m.perDay) or 0) <= 0 then return "NPC Crew's needs are off" end
    -- sealed cans nobody can open: said at the figures (cansWords) and as a to-do (cansTodo), not here
    if f.near and f.near < CFG.NEAR_LOW and (tonumber(f.away) or 0) == 0 then
        return "crew near you " .. floor(f.near * 100 + 0.5) .. "% of the time"
    end
    return nil
end

-- in full, for the hover text: why the number is what it is, how often each member eats, what the whole crew eats at
-- home (crew: how many are on the roster), and how long the base's food lasts then. "" without NPC Crew.
function M.foodWords(f, crew)
    f = type(f) == "table" and f or {}
    local m = f.model
    if type(m) ~= "table" then return "" end
    if (tonumber(m.perDay) or 0) <= 0 then
        return "NPC Crew's needs are switched off (sandbox NeedsRateMult 0): the crew never get hungry, so they eat nothing."
    end
    if m.realistic then return M.kcalWords(f, m, crew) end
    local s = {}
    if (tonumber(f.away) or 0) == 0 then
        s[#s + 1] = "The crew only get hungry while near you: NPC Crew stops a member's hunger while out of range."
        if f.near then s[#s + 1] = "This week they were near you " .. floor(f.near * 100 + 0.5) .. "% of the time." end
    end
    s[#s + 1] = "Near you, each eats about once every " .. fmt1(m.every) .. " days"
        .. (f.each and (" (measured: " .. fmt1(f.each) .. " meals a day each)") or "") .. "."
    crew = tonumber(crew)
    if crew and crew > 0 then
        local home = crew * (f.each or m.perDay)
        local line = "All " .. crew .. " at home eat about " .. fmt1(home) .. " meals a day"
        if tonumber(f.stock) and home > 0 then
            line = line .. "; the food in the base lasts about " .. fmt1(f.stock / home) .. " days with everyone home"
        end
        s[#s + 1] = line .. "."
    end
    return table.concat(s, " ")
end

-- the hover words with 84_CrewHunger: meals by calories, what was eaten this week, how long the base's food lasts
function M.kcalWords(f, m, crew)
    local s = {}
    s[#s + 1] = "Each crew member eats " .. fmt1(m.perDay) .. " meals a day (" .. M.kcalText(m.kcalDay) .. ", "
        .. M.kcalText(m.mealKcal) .. " a meal), counted by the calories of what they eat: a pot of stew feeds several meals."
    if f.kcalAvg then
        s[#s + 1] = "Eaten: " .. M.kcalText(f.kcalAvg) .. " a day this week, " .. M.kcalText(f.kcalToday or 0) .. " today"
            .. (f.itemsAvg and (" (" .. fmt1(f.itemsAvg) .. " food items a day)") or "") .. "."
    else
        s[#s + 1] = "Eaten today: " .. M.kcalText(f.kcalToday or 0) .. "."
    end
    if (tonumber(f.away) or 0) == 0 then
        s[#s + 1] = "The crew only get hungry while near you: NPC Crew stops a member's hunger while out of range."
        if f.near then s[#s + 1] = "This week they were near you " .. floor(f.near * 100 + 0.5) .. "% of the time." end
    end
    if f.each then s[#s + 1] = "Measured near you: " .. fmt1(f.each) .. " meals a day each." end
    if tonumber(f.cansShut) then s[#s + 1] = M.cansTodo(f.cansShut) .. " Jars and pull-tab cans open by hand." end
    crew = tonumber(f.crew) or tonumber(crew)
    if crew and crew > 0 then
        local day = crew * (tonumber(m.kcalDay) or 0)
        local line = "All " .. crew .. " eat " .. M.kcalText(day) .. " a day"
        if tonumber(f.stockKcal) and day > 0 then
            line = line .. "; the food in the base (" .. M.kcalText(f.stockKcal) .. ") lasts about "
                .. fmt1(f.stockKcal / day) .. " days"
        end
        s[#s + 1] = line .. "."
    end
    return table.concat(s, " ")
end

-- ---------- the Hands off food card (2 Dec 2026, 84_CrewHunger) ----------
-- "Food for N days": the calories of the food the crew eat in storage over what the whole crew eat a day. Below
-- FOOD_CARD_DAYS it needs you ({ need = card }: Best jobs puts more of the crew on food); below FOOD_RED_DAYS the card is
-- red (tone "bad"). Otherwise one line in a "Food" section ({ line = ... }). nil without 84_CrewHunger or with no crew.
local function daysWord(d) local t = fmt1(d); return t .. ((t == "1") and " day" or " days") end
function M.foodCard(player)
    local fd = M.foodDays(false)
    if type(fd) ~= "table" then return nil end
    local crew = tonumber(fd.crew) or 0
    if crew <= 0 then return nil end
    if (tonumber(fd.needKcal) or 0) <= 0 then
        return { line = { label = "Food", value = "NPC Crew's needs are off: the crew don't eat", tone = "dim" } }
    end
    if not fd.stockKcal then
        return { line = { label = "Food", value = "storage not read yet", tone = "dim" } }
    end
    local d = tonumber(fd.days) or 0
    local cn = fd.cansShut   -- the same snapshot as the days
    local cans = cn and { text = M.cansTodo(cn), key = "cans",
        tip = "The crew open cans the game's way: with a can opener or a sharp knife in a crew base box or in their own"
            .. " bag. Jars and pull-tab cans open by hand." } or nil
    local eat = "the crew of " .. crew .. " eat " .. M.kcalText(fd.needKcal) .. " a day"
    local text
    if fd.stockKcal <= 0 then text = "No food for the crew in storage: " .. eat .. "."
    else text = "Food for " .. daysWord(d) .. ": " .. M.kcalText(fd.stockKcal) .. " in storage, " .. eat .. "." end
    if d < CFG.FOOD_CARD_DAYS then
        local tip = "Each crew member eats 2 meals a day (" .. M.kcalText(fd.needKcal / crew) .. "). Counted: the food the crew"
            .. " may eat in your Empire base's storage (no rotten or raw food), by its calories. Best jobs puts more of the"
            .. " crew on food jobs."
        return { need = { text = text, tip = tip, fix = M.plannerStep(), tone = (d < CFG.FOOD_RED_DAYS) and "bad" or nil,
                          key = "food" }, cans = cans }
    end
    return { line = { label = "Food", value = "for " .. daysWord(d) .. " (" .. M.kcalText(fd.stockKcal) .. " in storage, "
        .. eat .. (cn and ("; " .. M.cansWords(cn)) or "") .. ")", tone = "text" }, cans = cans }
end

-- ---------- the Hands off water card (2 Dec 2026, 84_CrewThirst) ----------
-- "Water for N days": the clean water the base holds (barrels, sinks, water bottles in storage) over what the whole crew
-- drink a day. Taps on running water or a well: free and endless, one line. Below FOOD_CARD_DAYS it needs you; below
-- FOOD_RED_DAYS the card is red. nil without 84_CrewThirst or with no crew.
function M.litresText(l)
    l = tonumber(l) or 0
    if l >= 100 then return tostring(math.floor(l + 0.5)) .. " l" end
    return fmt1(l) .. " l"
end
-- w: the window's water (76's economy().water, M.waterOf), so the card says what the tiles and the Economy tab say;
-- without it, read the same way
function M.waterCard(player, w)
    if not (type(w) == "table" and w.realistic) then w = M.waterOf(nil, nil, false) end
    if not w.realistic then return nil end
    local crew = tonumber(w.crew) or 0
    if crew <= 0 then return nil end
    local per = tonumber(w.perDay) or 0
    if per <= 0 then
        return { line = { label = "Water", value = "NPC Crew's needs are off: the crew don't drink", tone = "dim" } }
    end
    if w.endless then
        return { line = { label = "Water", value = (w.endlessWhat == "well") and "a well: free and endless"
            or "the taps run: free and endless", tone = "text" } }
    end
    if not w.read then
        return { line = { label = "Water", value = "storage not read yet", tone = "dim" } }
    end
    local d = tonumber(w.daysLeft) or 0
    local stock = tonumber(w.stockL) or 0
    local drink = "the crew of " .. crew .. " drink " .. M.litresText(per) .. " a day"
    local text
    if stock <= 0 then text = "No water for the crew: none stored, no running tap or well; " .. drink .. "."
    else text = "Water for " .. daysWord(d) .. ": " .. M.litresText(stock) .. " stored, " .. drink .. "." end
    if d < CFG.FOOD_CARD_DAYS then
        local tip = "Each crew member drinks 2 l a day. Counted: clean water in the base's barrels and in water bottles in"
            .. " storage. Fill rain barrels or bring water. Taps on running water, or a well, are free and endless."
        return { need = { text = text, tip = tip, tone = (d < CFG.FOOD_RED_DAYS) and "bad" or nil, key = "water" } }
    end
    return { line = { label = "Water", value = "for " .. daysWord(d) .. " (" .. M.litresText(stock) .. " stored, "
        .. drink .. ")", tone = "text" } }
end

-- ---------- the header and row text (also what the tests read) ----------
local function headerLines(t)
    local f = t.food or {}
    local why = M.foodWhy(f)
    -- "6 working, 2 done for today, 1 needs you"; the rest only when there are some
    local parts = { (t.working or 0) .. " working" }
    for _, k in ipairs({ { "done", " done for today" }, { "needs", " needs you" }, { "resting", " resting" },
                         { "unwell", " unwell" }, { "away", " out of range" }, { "idle", " with no job" } }) do
        if (t[k[1]] or 0) > 0 then parts[#parts + 1] = t[k[1]] .. k[2] end
    end
    local l1 = "Crew " .. t.crew .. ":  " .. table.concat(parts, ",  ")
    local m = type(f.model) == "table" and f.model or nil
    local food
    if m and m.realistic then
        -- 84_CrewHunger: meals by calories (a meal is half a day's), the food in storage in days for the whole crew
        local tail = why and ("; " .. why) or ""
        local per = fmt1(f.avg or f.today or 0)
        food = "Food: " .. per .. ((per == "1") and " meal a day" or " meals a day")
            .. (f.avg and (" (7-day" .. tail .. ")") or (" (today so far" .. tail .. ")"))
            .. ((f.stockKcal == nil) and ",  storage not read yet"
                or (",  " .. (f.daysLeft and ("food for about " .. fmt1(f.daysLeft) .. " days ") or "")
                    .. "(" .. M.kcalText(f.stockKcal) .. " in storage"
                    .. (tonumber(f.cansShut) and ("; " .. M.cansWords(f.cansShut)) or "") .. ")"))
    else
        food = "Food: " .. (f.today or 0) .. " meals today"
            .. (f.avg and (", " .. fmt1(f.avg) .. " a day (7-day" .. (why and ("; " .. why) or "") .. ")")
                or (why and (" (" .. why .. ")") or ""))
            .. (f.stock and (",  " .. f.stock .. " food items in storage") or ",  storage not read yet")
            .. (f.daysLeft and (" = about " .. fmt1(f.daysLeft) .. " days") or "")
    end
    local tops = {}
    for _, tp in ipairs(t.top or {}) do tops[#tops + 1] = fmt1(tp.perDay) .. " " .. tp.label end
    local w = t.water or {}
    w = { today = w.today, perDay = w.perDay or w.avg }
    local l2 = "Top goods a day: " .. (#tops > 0 and table.concat(tops, ",  ") or "none yet")
        .. "     Water: " .. fmt1(w.today or 0) .. " l today" .. (w.perDay and (", " .. fmt1(w.perDay) .. " l a day") or "")
    return l1, food, l2
end
M.headerLines = headerLines

-- text of a worker row (also what the test reads)
function M.rowText(r)
    local job = r.job .. (r.bench and (" (bench tier " .. tostring(r.tier or 1) .. ")") or (r.st and " (no bench)" or ""))
    local skill = r.skill and ("Skill " .. r.skill .. " (" .. (r.skillDays or 0) .. "/" .. (r.skillNeed or 0) .. " days)") or "Skill -"
    local pts = r.points and ("Points " .. fmt1(r.points) .. " today, " .. fmt1(r.left) .. " left") or "No work points"
    local wb = r.wellbeing and ("Wellbeing " .. floor(r.wellbeing * 100 + 0.5) .. "%: " .. r.why) or "Wellbeing -"
    local made = "Today: " .. (#r.today > 0 and M.madeText(r.today) or "nothing") .. "     7 days: "
        .. (#r.week > 0 and M.madeText(r.week) or "nothing")
    return { r.name, job, r.status, skill, pts, wb, made }
end

-- ---------- load ----------
local hooked, missing = M.installHooks()
if not M._hooked and type(Events) == "table" then
    M._hooked = true
    pcall(function() Events.EveryHours.Add(function()
        local ok = pcall(function()
            local d, today = store(), curDay()
            if d and today then dayRec(d, today); M.prune(today) end
            if today then pcall(M.noteHour, today) end   -- who is near you this hour (the food line's reason)
        end)
        if not ok then return end
    end) end)
    -- orders queued for a member out of range go out when they are back
    pcall(function() Events.EveryTenMinutes.Add(function()
        if mpClient() then return end
        pcall(M.applyQueued)
    end) end)
end
print("[EmpireQoL] Crew economy: " .. #hooked .. " NPC Crew calls counted (meals, drinks)"
    .. (#missing > 0 and (" -- not found: " .. table.concat(missing, ", ") .. " (those go uncounted)") or "")
    .. "; window: Empire menu > Crew economy")
