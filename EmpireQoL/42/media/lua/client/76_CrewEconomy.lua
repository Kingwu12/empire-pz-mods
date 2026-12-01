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
-- WHAT THIS FILE DOES (single player; nothing per frame while the window is closed; books in ModData "EmpireCrewEconomy"):
--   1. THE BOOKS, per game day (7 days kept + today): food eaten by item (the item's full type, read from the
--      TellServerRemoved call inside the eat call -- counted, not estimated; a meal whose item was not seen is booked
--      as "food (kind not seen)"), drinks of water, materials used and goods made per trade (every batch that starts,
--      handed over by 75_CrewWork's TakeInputs wrapper: EmpireCrewEconomy.noteJob), and what each worker made.
--   2. DATA (pure, tested): workerRows() -- one row per crew member: job, trade and bench, trade skill and progress,
--      wellbeing and its reasons, work points, status (working / idle / unwell / away and why), made today and in 7
--      days; economy(days) -- inputs, outputs, net per item for today and a 7-day average, food eaten vs food in base
--      storage (days left); totals(); planRows / lineChoices / jobChoices.
--   3. CONTROLS: assign(player, uid, job) -- a trade or a base job through 63_CrewAutoJobs.assignOne, the very doors
--      "Give the crew jobs" uses (NPC Crew's profession switch, then bench, takeover, crate, standing order, Auto; or
--      the base job's order), same console line and halo; setTarget / moveLine / addLine on her standing order through
--      NPC Crew's own plan calls. A refusal comes back as the reason, never as an error.
--   4. THE WINDOW: EmpireCrewWork.openReport(player) (the Empire menu's button) opens it. A header like a city
--      builder's (crew count, working / idle / unwell, meals a day vs food in storage, top goods a day), then two tabs:
--      Workers (the list, and the selected worker's job and standing order on the right) and Economy (in / out / net).
--
-- DESIGN (references, internal only): RimWorld's Work and Needs tabs (one row per colonist, the job beside the needs,
--   change it in place), State of Decay 2's community screen (survivor cards: skills, morale, assigned facility, the
--   reason they are unhappy), Anno 1800 / Frostpunk statistics (each resource with production and consumption per
--   period and the balance; the header's "days of food left"). Strongest pattern followed: RimWorld's list-with-detail
--   (rows to scan, one selected worker to act on) and Anno's in / out / net table.
-- PERFORMANCE: the hooks add one table write per meal, drink or batch. The window rebuilds its rows at most once a
--   second while it is open (one Squad.Collect, a few table reads per worker, the plan of the selected worker; her
--   lines' stock is NPC Crew's StockOf, read at most every 5 s per item); food in storage reads the Empire base index
--   (31_BaseCache) without a rebuild, except one fresh read when the window opens.
-- NOT VERIFIED in the engine: the window's look and widths at 1920x1080 (laid out for 1180 x 720 at font size 1x);
--   that the eat / drink wrappers fire in the live mod (read in its source: the calls go through the tables); the
--   assign path in the live mod (63's giveTrade is played in its mock test only); food items the crew won't eat
--   (raw, marked) count in "food in storage"; a day with the game closed or the window never opened still counts.

EmpireCrewEconomy = EmpireCrewEconomy or {}
local M = EmpireCrewEconomy

local TAG = "[EmpireCrewEconomy] "
local STORE = "EmpireCrewEconomy"
local floor = math.floor

M.CFG = {
    DAYS = 7,            -- the average is over the last DAYS whole days
    KEEP_DAYS = 8,       -- days kept in the books (today and the 7 before)
    REFRESH_MS = 1000,   -- the window rebuilds at most this often, and only while open
    STOCK_MS = 5000,     -- "have N" in her standing order is read from base storage at most this often per item
    TOP = 3,             -- goods named in the header
    LOW_DAYS = 3,        -- food for fewer days than this shows red
    W = 1180, H = 720,   -- the window (fits 1920 x 1080 at font size 1x)
}
local CFG = M.CFG

-- NPC Crew programs: what the window calls them, and the base job key 63 uses for each
local PROG_WORD = { NPCHaul = "sorting", NPCFarm = "farming", NPCLivestock = "animal keeping", NPCFish = "fishing",
    NPCForest = "forestry", NPCWater = "water carrying", NPCGuard = "guarding", NPCCompanion = "following you",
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
    if type(nm) == "string" and nm ~= "" then l = nm else l = (tostring(ft):gsub("^[^%.]*%.", "")) end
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
        r = { ate = {}, drank = 0, used = {}, made = {} }
        d.days[k] = r
    end
    return r
end

local function bump(t, k, n) t[k] = (tonumber(t[k]) or 0) + n end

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

-- a batch started (75_CrewWork's TakeInputs wrapper): its goods made, its materials used
function M.noteJob(brain, job, st, zombie)
    if type(job) ~= "table" then return false end
    local d, today = store(), curDay()
    if not (d and today) then return false end
    local r = dayRec(d, today)
    local n = tonumber(job.count) or 0
    local ft = job.output
    if type(ft) == "string" and n > 0 then
        local key = tostring(st or "other")
        r.made[key] = type(r.made[key]) == "table" and r.made[key] or {}
        bump(r.made[key], ft, n)
        local uid = uidOf(brain)
        if uid then
            d.who[uid] = type(d.who[uid]) == "table" and d.who[uid] or {}
            local per = d.who[uid]
            local dk = tostring(today)
            per[dk] = type(per[dk]) == "table" and per[dk] or {}
            bump(per[dk], ft, n)
        end
    end
    if type(job.inputs) == "table" then
        for k, c in pairs(job.inputs) do
            if type(k) == "string" and (tonumber(c) or 0) > 0 then bump(r.used, k, tonumber(c)) end
        end
    end
    return true
end

function M.noteAte(brain, ft)
    local d, today = store(), curDay()
    if not (d and today) then return false end
    bump(dayRec(d, today).ate, type(ft) == "string" and ft or "?", 1)
    return true
end

function M.noteDrank(brain)
    local d, today = store(), curDay()
    if not (d and today) then return false end
    local r = dayRec(d, today)
    r.drank = (tonumber(r.drank) or 0) + 1
    return true
end

-- the eat / drink wrappers. zArg: which argument is the zombie. ate(r1): did she eat / drink.
M._eat = nil
function M.wrapEat(orig, zArg, ate)
    local function eat(...)
        local ctx = { fts = {} }
        local prev = M._eat
        M._eat = ctx
        local ok, r1, r2, r3 = pcall(orig, ...)
        M._eat = prev
        if not ok then error(r1, 0) end
        if ate(r1) then
            local b = brainOf((select(zArg, ...)))
            pcall(function()
                if #ctx.fts == 0 then M.noteAte(b, "?") end
                for i = 1, #ctx.fts do M.noteAte(b, ctx.fts[i]) end
            end)
        end
        return r1, r2, r3
    end
    return eat
end

function M.wrapDrink(orig, zArg, drank)
    local function drink(...)
        local r1, r2, r3 = orig(...)
        if drank(r1) then pcall(M.noteDrank, brainOf((select(zArg, ...)))) end
        return r1, r2, r3
    end
    return drink
end

-- inside an eat call, the item NPC Crew takes out is the meal
function M.wrapRemoved(orig)
    local function removed(container, item, ...)
        local ctx = M._eat
        if ctx and item then
            pcall(function()
                local ft = item:getFullType()
                if type(ft) == "string" then ctx.fts[#ctx.fts + 1] = ft end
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

-- food items in the Empire base's storage (31_BaseCache's index), or nil when there is none. fresh: rebuild if stale.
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
        if f then n = n + (tonumber(type(rec) == "table" and rec.count) or 0) end
    end
    return n
end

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
    local T = { ate = {}, used = {}, made = {}, drank = 0 }
    local A = { ate = {}, used = {}, made = {}, drank = 0 }
    local function take(acc, r)
        addAll(acc.ate, r.ate); addAll(acc.used, r.used)
        acc.drank = acc.drank + (tonumber(r.drank) or 0)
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
    res.inputs[#res.inputs + 1] = { kind = "water", ft = "water", label = "Water (drinks)", today = T.drank, avg = avg(A.drank) }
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
                 unseen = ((T.ate["?"] or 0) + (A.ate["?"] or 0)) > 0 }
    res.water = { today = T.drank, avg = avg(A.drank) }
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

local function entries()
    local list = {}
    local Q = BanditsNPC and BanditsNPC.Squad
    if isFn(Q, "Collect") then pcall(function() list = Q.Collect(nil) or {} end) end
    return list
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

-- one row per crew member, by name
function M.workerRows()
    local rows = {}
    local d, today = store(), curDay()
    local W, P = Work(), Prod()
    for _, e in ipairs(entries()) do
        local b = liveBrain(e)
        local uid = b and uidOf(b) or nil
        if uid then
            local z = (e.zombie and not e.away) and e.zombie or nil
            local prog, raw = progOf(b)
            local st = stationOf(b)
            local row = { uid = uid, name = tostring(b.fullname or e.name or uid), away = z == nil, prog = prog,
                          st = st, trade = tradeWord(st) or "no trade", bench = type(b.workstation) == "table" }
            -- job
            if prog == "NPCWork" then
                row.job, row.jobKey = (tradeWord(st) or "trade") .. " at her bench", st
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
            if W and isFn(W, "member") then pcall(function() m = W.member(b, z, covered and true or false) end) end
            if type(m) == "table" then
                local s = type(m.sk) == "table" and st and m.sk[st] or nil
                row.skill = (type(s) == "table" and s.lv) or m.lv
                row.skillDays = type(s) == "table" and (tonumber(s.d) or 0) or 0
                row.skillNeed = (tonumber(row.skill) or 1) * ((W.CFG and W.CFG.DAYS_PER_LEVEL) or 2)
                row.points, row.left = m.pts, m.bal
            end
            -- wellbeing
            local wb, words, off, nd, hurt = nil, nil, nil, nil, false
            if W and isFn(W, "wellbeing") then pcall(function() wb, words, off, nd, hurt = W.wellbeing(b, z) end) end
            row.wellbeing, row.why = wb, words or ""
            -- status
            local pause = b.prodPause
            local PW = W and W.PAUSE or {}
            local NW = W and W.NPC_WORD or {}
            if not z then
                row.status, row.kind = "away (not loaded)", "away"
            elseif b.downed then
                row.status, row.kind = "unwell: downed", "unwell"
            elseif off then
                row.status, row.kind = "unwell: " .. off, "unwell"
            elseif hurt then
                row.status, row.kind = "unwell: hurt", "unwell"
            elseif prog == "NPCWork" then
                if type(b.prodJob) == "table" then
                    row.status, row.kind = "working: " .. tostring(b.prodJob.name or "a batch"), "working"
                elseif b.prodDrop then
                    row.status, row.kind = "carrying goods to storage", "working"
                elseif pause and (PW[pause] or NW[pause]) then
                    row.status, row.kind = (PW[pause] and PW[pause].word) or NW[pause], "idle"
                else
                    row.status, row.kind = "at her bench", "working"
                end
            elseif WORKING[prog or ""] then
                row.status, row.kind = row.job, "working"
            else
                row.status, row.kind = "no job (" .. row.job .. ")", "idle"
            end
            if st and not row.bench and prog ~= "NPCWork" then row.status = row.status .. "; no bench" end
            -- made today and in 7 days
            local per = d and d.who[uid] or nil
            row.today = today and madeList(per, today, today) or {}
            row.week = today and madeList(per, today - CFG.DAYS + 1, today) or {}
            local at = #rows + 1
            for i = 1, #rows do if row.name < rows[i].name then at = i; break end end
            table.insert(rows, at, row)
        end
    end
    return rows
end

-- the header's counts
function M.totals(rows, econ)
    local t = { crew = #rows, working = 0, idle = 0, unwell = 0, away = 0 }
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
            tip = "She works a " .. ((J.BENCH_LABEL or {})[st] or "bench") .. " in the base (a free one, or one taken over)." }
    end
    for _, job in ipairs(J.JOBS or {}) do
        list[#list + 1] = { key = job.key, label = "Base job: " .. job.word, tip = "She leaves her bench and does " .. job.word .. "." }
    end
    if row then
        for _, c in ipairs(list) do if c.key == row.jobKey then c.current = true; c.label = c.label .. " (now)" end end
    end
    return list
end

-- a trade or base job for her through 63's assignOne (the "Give the crew jobs" doors). Returns ok, message.
function M.assign(player, uid, key)
    local J = Jobs()
    if not isFn(J, "assignOne") then return false, "Give the crew jobs (63_CrewAutoJobs) isn't loaded" end
    local z, b = find(uid)
    if not b then return false, "she isn't in the crew any more" end
    if not z then return false, tostring(b.fullname or "She") .. " isn't loaded (too far away)" end
    local ok, done, msg = pcall(J.assignOne, player, z, key)
    if not ok then
        print(TAG .. "assign error: " .. tostring(done))
        return false, "could not assign: " .. tostring(done)
    end
    return done == true, tostring(msg or "")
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

-- her standing order as rows: name, keep target, in stock, work line or materials, points per batch, tier ok
function M.planRows(uid)
    local z, b = find(uid)
    local P = Prod()
    if not b then return {}, "she isn't in the crew any more" end
    if not isFn(P, "Plan") then return {}, "NPC Crew's standing orders aren't available" end
    local st = stationOf(b)
    if not st then return {}, "no trade" end
    local plan = {}
    pcall(function() plan = P.Plan(b) or {} end)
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
                if site and isFn(P, "StockOf") then row.have = stockOf(P, site, r.output, z) end
            end
            rows[#rows + 1] = row
        end
    end
    return rows, nil, st
end

-- recipes of her trade not in her standing order yet: work lines first
function M.lineChoices(uid)
    local _, b = find(uid)
    local P = Prod()
    local list = {}
    if not (b and P and type(P.Recipes) == "table") then return list end
    local st = stationOf(b)
    local recipes = st and P.Recipes[st] or nil
    if type(recipes) ~= "table" then return list end
    local inPlan = {}
    pcall(function() for _, e in ipairs(P.Plan(b) or {}) do if type(e) == "table" then inPlan[e.name] = true end end end)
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

local function planIndex(b, name)
    local P = Prod()
    local plan = {}
    pcall(function() plan = P.Plan(b) or {} end)
    for i = 1, #plan do if type(plan[i]) == "table" and plan[i].name == name then return i, plan end end
    return nil, plan
end

local function withBody(uid)
    local z, b = find(uid)
    if not b then return nil, nil, "she isn't in the crew any more" end
    if not z then return nil, nil, tostring(b.fullname or "She") .. " isn't loaded (too far away)" end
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
    if not z then return false, why end
    target = floor(tonumber(target) or 0)
    local ok, res = pcall(Prod().SetPlanTarget, z, name, target)
    if not ok then return false, "NPC Crew refused: " .. tostring(res) end
    if res ~= true then
        return false, (target > 0) and "her standing order is full -- take a line out first" or (name .. " isn't in her standing order")
    end
    record(z)
    return true, (target > 0) and (name .. ": keep " .. target) or (name .. " taken out")
end

function M.moveLine(uid, name, delta)
    local z, b, why = withBody(uid)
    if not z then return false, why end
    local i, plan = planIndex(b, name)
    if not i then return false, name .. " isn't in her standing order" end
    local j = i + delta
    if j < 1 or j > #plan then return false, (delta < 0) and "already first" or "already last" end
    local ok, res = pcall(Prod().MovePlanItem, z, i, delta)
    if not (ok and res ~= false) then return false, "NPC Crew didn't move it" end
    record(z)
    return true, name .. ((delta < 0) and " moved up" or " moved down")
end

-- adds a line with its usual keep target (75's work-line keep, else 4 batches, 4-60)
function M.addLine(uid, name)
    local z, b, why = withBody(uid)
    if not z then return false, why end
    if planIndex(b, name) then return false, name .. " is already in her standing order" end
    local st = stationOf(b)
    local P = Prod()
    local r = nil
    if st and isFn(P, "RecipeByName") then pcall(function() r = P.RecipeByName(st, name) end) end
    if not r then return false, name .. " isn't a line of her trade" end
    local W = Work()
    local target = W and isFn(W, "keepOf") and W.keepOf(st, name) or nil
    if not target then
        local batch = tonumber(r.outCount) or 1
        if isFn(P, "BatchOf") then pcall(function() batch = tonumber(P.BatchOf(r, 1)) or batch end) end
        target = math.max(4, math.min(60, batch * 4))
    end
    return M.setTarget(uid, name, target)
end

-- ---------- 4. the window ----------
local UI = {}
M.UI = UI
local GREEN = { 0.13, 0.42, 0.20 }        -- the Empire menu's "on" (21_EmpireMenu ON_BG)
local RED = { 0.40, 0.10, 0.10 }          -- and its red
local TXT_OK = { 0.55, 0.90, 0.60 }
local TXT_BAD = { 0.95, 0.50, 0.45 }
local TXT_MID = { 0.95, 0.85, 0.50 }
local TXT_DIM = { 0.75, 0.75, 0.75 }
local KIND_COL = { working = TXT_OK, idle = TXT_MID, unwell = TXT_BAD, away = TXT_DIM }

local function wbCol(wb)
    wb = tonumber(wb) or 0
    if wb >= 0.8 then return TXT_OK end
    if wb >= 0.5 then return TXT_MID end
    return TXT_BAD
end

local function headerLines(t)
    local f = t.food or {}
    local l1 = "Crew " .. t.crew .. ":  " .. t.working .. " working,  " .. t.idle .. " idle,  " .. t.unwell .. " unwell"
        .. ((t.away or 0) > 0 and (",  " .. t.away .. " away") or "")
    local food = "Food: " .. (f.today or 0) .. " meals today"
        .. (f.avg and (", " .. fmt1(f.avg) .. " a day (7-day)") or "")
        .. (f.stock and (",  " .. f.stock .. " food items in storage") or ",  storage not read yet")
        .. (f.daysLeft and (" = about " .. fmt1(f.daysLeft) .. " days") or "")
    local tops = {}
    for _, tp in ipairs(t.top or {}) do tops[#tops + 1] = fmt1(tp.perDay) .. " " .. tp.label end
    local w = t.water or {}
    local l2 = "Top goods a day: " .. (#tops > 0 and table.concat(tops, ",  ") or "none yet")
        .. "     Water: " .. (w.today or 0) .. " drinks today" .. (w.avg and (", " .. fmt1(w.avg) .. " a day") or "")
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

-- the economy table's rows: { kind = "head" | "row", text..., col }
function M.econRows(econ)
    local out = {}
    local function head(t, tip) out[#out + 1] = { kind = "head", label = t, tip = tip } end
    local function row(label, where, tv, av, tip, signed)
        out[#out + 1] = { kind = "row", label = label, where = where or "", today = tv, avg = av, tip = tip, signed = signed }
    end
    head("IN: what the crew used", "Food eaten by item (counted at each meal), drinks of water, and materials taken by"
        .. " material lines. Work lines use no materials.")
    for _, r in ipairs(econ.inputs or {}) do
        row(r.label, r.kind, r.today, r.avg, r.kind == "food" and "Meals of this food" or nil)
    end
    head("OUT: what the crew made", "Goods of every batch that started, by trade (work lines and material lines).")
    if #(econ.outputs or {}) == 0 then row("nothing yet", "", nil, nil) end
    for _, r in ipairs(econ.outputs or {}) do row(r.label, r.trade, r.today, r.avg) end
    head("NET: made minus used, per item", "Green: the base gains it. Red: the base loses it.")
    for _, r in ipairs(econ.net or {}) do row(r.label, "", r.today, r.avg, nil, true) end
    return out
end

local function fontH()
    local h = 18
    pcall(function() h = getTextManager():getFontHeight(UIFont.Small) end)
    return h
end

-- buttons read .tooltip on hover; combo boxes take one per option (their .tooltip is a map), so not through here
local function setTip(w, tip)
    if w and tip and not w.options then w.tooltip = tip end
end

local TAB_TIP = {
    Workers = "Who does what: job, skill, wellbeing and why, work points, status, and what each made. Pick one to change her job.",
    Economy = "What goes in (meals, water, materials) and what comes out (goods per trade), today and a day on average.",
}
M.TAB_TIP = TAB_TIP

local function buildUI()
    if UI.Window then return true end
    if not (ISCollapsableWindow and ISPanel and ISTabPanel and ISScrollingListBox and ISButton and ISComboBox
            and ISTextEntryBox and getTextManager and UIFont) then return false end
    local FONT = UIFont.Small
    local FH = fontH()
    local PAD, BTN_H = 10, FH + 8
    local HEAD_H = FH * 3 + 14

    -- the workers list: three lines a row
    local function drawWorker(list, y, item)
        if not item.height then item.height = list.itemheight end
        local r = item.item
        local t = M.rowText(r)
        local w = list:getWidth()
        if list.selected == item.index then list:drawRect(0, y, w, item.height, 0.25, GREEN[1], GREEN[2], GREEN[3]) end
        list:drawRectBorder(0, y, w, item.height, 0.5, 0.4, 0.4, 0.4)
        local c = KIND_COL[r.kind] or TXT_DIM
        list:drawText(t[1], 8, y + 4, 1, 1, 1, 1, FONT)
        list:drawText(t[2], 170, y + 4, 0.85, 0.85, 0.85, 1, FONT)
        list:drawTextRight(t[3], w - 12, y + 4, c[1], c[2], c[3], 1, FONT)
        list:drawText(t[4], 8, y + 4 + FH, 0.85, 0.85, 0.85, 1, FONT)
        list:drawText(t[5], 170, y + 4 + FH, 0.85, 0.85, 0.85, 1, FONT)
        local wc = wbCol(r.wellbeing)
        list:drawText(t[6], 360, y + 4 + FH, wc[1], wc[2], wc[3], 1, FONT)
        list:drawText(t[7], 8, y + 4 + FH * 2, TXT_DIM[1], TXT_DIM[2], TXT_DIM[3], 1, FONT)
        return y + item.height
    end
    UI.drawWorker = drawWorker

    -- her standing order
    local function drawLine(list, y, item)
        if not item.height then item.height = list.itemheight end
        local r = item.item
        local w = list:getWidth()
        if list.selected == item.index then list:drawRect(0, y, w, item.height, 0.25, GREEN[1], GREEN[2], GREEN[3]) end
        local c = (r.missing or r.tierOk == false) and TXT_BAD or { 1, 1, 1 }
        list:drawText(r.index .. ". " .. r.name, 6, y + 2, c[1], c[2], c[3], 1, FONT)
        local tail = "keep " .. r.target .. (r.have and ("  (have " .. r.have .. ")") or "")
            .. (r.work and ("  work line, " .. fmt1(r.cost) .. " pts a batch") or (r.missing and "  not in this game" or "  materials"))
            .. ((r.tierOk == false) and ("  needs tier " .. tostring(r.minTier)) or "")
        list:drawTextRight(tail, w - 18, y + 2, TXT_DIM[1], TXT_DIM[2], TXT_DIM[3], 1, FONT)
        return y + item.height
    end
    UI.drawLine = drawLine

    -- the economy table
    local function drawEcon(list, y, item)
        if not item.height then item.height = list.itemheight end
        local r = item.item
        local w = list:getWidth()
        if r.kind == "head" then
            list:drawRect(0, y, w, item.height, 0.35, GREEN[1], GREEN[2], GREEN[3])
            list:drawText(r.label, 8, y + 2, 1, 1, 1, 1, FONT)
            list:drawTextRight("today", w - 190, y + 2, 1, 1, 1, 1, FONT)
            list:drawTextRight("a day (7-day)", w - 24, y + 2, 1, 1, 1, 1, FONT)
            return y + item.height
        end
        list:drawText(r.label, 16, y + 2, 0.9, 0.9, 0.9, 1, FONT)
        list:drawText(r.where, 330, y + 2, TXT_DIM[1], TXT_DIM[2], TXT_DIM[3], 1, FONT)
        local function num(v)
            if v == nil then return "-" end
            local s = fmt1(v)
            if r.signed and v > 0 then s = "+" .. s end
            return s
        end
        local function col(v)
            if not r.signed or v == nil or v == 0 then return { 0.9, 0.9, 0.9 } end
            return v > 0 and TXT_OK or TXT_BAD
        end
        local ct, ca = col(r.today), col(r.avg)
        list:drawTextRight(num(r.today), w - 190, y + 2, ct[1], ct[2], ct[3], 1, FONT)
        list:drawTextRight(num(r.avg), w - 24, y + 2, ca[1], ca[2], ca[3], 1, FONT)
        return y + item.height
    end
    UI.drawEcon = drawEcon

    local Win = ISCollapsableWindow:derive("EmpireCrewEconomyUI")
    UI.Window = Win

    function Win:new(x, y, pn)
        local o = ISCollapsableWindow.new(self, x, y, CFG.W, CFG.H)
        o.playerNum = pn or 0
        o.title = "Crew economy"
        o.lastMs = 0
        o.msg, o.msgOk = nil, true
        o:setResizable(false)
        return o
    end

    function Win:createChildren()
        ISCollapsableWindow.createChildren(self)
        local top = self:titleBarHeight() + PAD + HEAD_H
        local w = self.width - PAD * 2
        local h = self.height - top - PAD
        self.tabs = ISTabPanel:new(PAD, top, w, h)
        self.tabs:initialise()
        self:addChild(self.tabs)
        -- hover tips for the two tabs (ISTabPanel has none): drawn at the free end of the tab strip
        local tabRender = self.tabs.render
        self.tabs.render = function(tp)
            if tabRender then tabRender(tp) end
            pcall(function()
                if not tp:isMouseOver() or tp:getMouseY() > (tp.tabHeight or FH + 6) then return end
                local mx, x = tp:getMouseX(), 0
                for _, v in ipairs(tp.viewList or {}) do
                    local w2 = tonumber(v.tabWidth) or 0
                    if mx >= x and mx < x + w2 and TAB_TIP[v.name] then
                        tp:drawTextRight(TAB_TIP[v.name], tp.width - 6, 3, 0.85, 0.85, 0.85, 1, FONT)
                        return
                    end
                    x = x + w2
                end
            end)
        end
        local th = self.tabs.tabHeight or (FH + 6)
        local vh = h - th
        -- Workers
        local wv = ISPanel:new(0, th, w, vh)
        wv:initialise()
        wv:noBackground()
        self.workersView = wv
        local listW = floor(w * 0.58)
        self.workers = ISScrollingListBox:new(0, 4, listW, vh - 8)
        self.workers:initialise(); self.workers:instantiate()
        self.workers.itemheight = FH * 3 + 12
        self.workers.font = FONT
        self.workers.drawBorder = true
        self.workers.doDrawItem = drawWorker
        self.workers:setOnMouseDownFunction(self, Win.onPick)
        wv:addChild(self.workers)
        local dx, dw = listW + PAD, w - listW - PAD
        local y = 4
        self.detailX, self.detailW, self.detailY = dx, dw, y
        y = y + FH + 8
        self.jobBox = ISComboBox:new(dx, y, dw - 110, BTN_H, self, nil)
        self.jobBox:initialise()
        wv:addChild(self.jobBox)
        self.assignBtn = ISButton:new(dx + dw - 100, y, 100, BTN_H, "Assign", self, Win.onAssign)
        self.assignBtn:initialise(); self.assignBtn:instantiate()
        setTip(self.assignBtn, "Same as Give the crew jobs, for her alone: a new trade goes through NPC Crew's profession"
            .. " change, then a free bench (or her parked one), her crate, a standing order and Auto.")
        wv:addChild(self.assignBtn)
        y = y + BTN_H + FH + 14
        self.planTop = y - FH - 4
        self.plan = ISScrollingListBox:new(dx, y, dw, (FH + 6) * 8)
        self.plan:initialise(); self.plan:instantiate()
        self.plan.itemheight = FH + 6
        self.plan.font = FONT
        self.plan.drawBorder = true
        self.plan.doDrawItem = drawLine
        wv:addChild(self.plan)
        y = y + (FH + 6) * 8 + 6
        self.keepEntry = ISTextEntryBox:new("", dx, y, 80, BTN_H)
        self.keepEntry:initialise(); self.keepEntry:instantiate()
        pcall(function() self.keepEntry:setOnlyNumbers(true) end)
        setTip(self.keepEntry, "Keep this many in base storage; she stops when the shelves hold it.")
        wv:addChild(self.keepEntry)
        local bw = floor((dw - 90 - 30) / 4)
        local bx = dx + 90
        self.keepBtn = ISButton:new(bx, y, bw, BTN_H, "Set keep", self, Win.onKeep); bx = bx + bw + 10
        self.upBtn = ISButton:new(bx, y, bw, BTN_H, "Up", self, Win.onUp); bx = bx + bw + 10
        self.downBtn = ISButton:new(bx, y, bw, BTN_H, "Down", self, Win.onDown); bx = bx + bw + 10
        self.removeBtn = ISButton:new(bx, y, bw, BTN_H, "Take out", self, Win.onRemove)
        setTip(self.upBtn, "She makes the first line below its target first (work lines take turns).")
        setTip(self.removeBtn, "Takes the line out of her standing order.")
        for _, bt in ipairs({ self.keepBtn, self.upBtn, self.downBtn, self.removeBtn }) do
            bt:initialise(); bt:instantiate(); wv:addChild(bt)
        end
        self.removeBtn.backgroundColor = { r = RED[1], g = RED[2], b = RED[3], a = 0.7 }
        y = y + BTN_H + 8
        self.addBox = ISComboBox:new(dx, y, dw - 110, BTN_H, self, nil)
        self.addBox:initialise()
        wv:addChild(self.addBox)
        self.addBtn = ISButton:new(dx + dw - 100, y, 100, BTN_H, "Add line", self, Win.onAdd)
        self.addBtn:initialise(); self.addBtn:instantiate()
        wv:addChild(self.addBtn)
        self.msgY = y + BTN_H + 8
        wv.render = function(view)
            ISPanel.render(view)
            self:renderDetail(view)
        end
        self.tabs:addView("Workers", wv)
        -- Economy
        local ev = ISPanel:new(0, th, w, vh)
        ev:initialise()
        ev:noBackground()
        self.econView = ev
        self.econ = ISScrollingListBox:new(0, 4, w, vh - 8)
        self.econ:initialise(); self.econ:instantiate()
        self.econ.itemheight = FH + 6
        self.econ.font = FONT
        self.econ.drawBorder = true
        self.econ.doDrawItem = drawEcon
        ev:addChild(self.econ)
        self.tabs:addView("Economy", ev)
        self.toggleBtn = ISButton:new(self.width - PAD - 150, self:titleBarHeight() + PAD, 150, BTN_H, "", self, Win.onToggle)
        self.toggleBtn:initialise(); self.toggleBtn:instantiate()
        setTip(self.toggleBtn, "Crew work days: trade workers bring goods in from daily work points. Off: work lines stop.")
        self:addChild(self.toggleBtn)
        self:refresh(true)
    end

    function Win:renderDetail(view)
        local r = self.sel and self.rowsBy and self.rowsBy[self.sel] or nil
        local dx = self.detailX
        if not r then
            view:drawText("Pick a worker on the left.", dx, self.detailY, TXT_DIM[1], TXT_DIM[2], TXT_DIM[3], 1, FONT)
            return
        end
        view:drawText(r.name .. ": " .. r.job, dx, self.detailY, 1, 1, 1, 1, FONT)
        view:drawText("Standing order (" .. (r.trade or "no trade") .. ")" .. (self.planWhy and (": " .. self.planWhy) or ""),
            dx, self.planTop, 0.85, 0.85, 0.85, 1, FONT)
        if self.msg then
            local c = self.msgOk and TXT_OK or TXT_BAD
            view:drawText(self.msg, dx, self.msgY, c[1], c[2], c[3], 1, FONT)
        end
    end

    function Win:prerender()
        ISCollapsableWindow.prerender(self)
        if not self.head then return end
        local y = self:titleBarHeight() + PAD
        local t = self.totals or {}
        local f = t.food or {}
        local fc = (f.daysLeft and f.daysLeft < CFG.LOW_DAYS) and TXT_BAD or TXT_OK
        self:drawText(self.head[1], PAD, y, 1, 1, 1, 1, FONT)
        self:drawText(self.head[2], PAD, y + FH + 2, fc[1], fc[2], fc[3], 1, FONT)
        self:drawText(self.head[3], PAD, y + (FH + 2) * 2, 0.85, 0.85, 0.85, 1, FONT)
    end

    -- at most once a second, and only while the window is open
    function Win:update()
        ISCollapsableWindow.update(self)
        if nowMs() - (self.lastMs or 0) >= CFG.REFRESH_MS then self:refresh(false) end
    end

    function Win:refresh(fresh)
        self.lastMs = nowMs()
        local rows = M.workerRows()
        local econ = M.economy(CFG.DAYS, fresh)
        self.rows, self.econData = rows, econ
        self.totals = M.totals(rows, econ)
        self.head = { headerLines(self.totals) }
        self.rowsBy = {}
        local keep = self.sel
        self.workers:clear()
        for i, r in ipairs(rows) do
            self.rowsBy[r.uid] = r
            self.workers:addItem(r.name, r, r.why ~= "" and ("Wellbeing: " .. r.why) or nil)
            if r.uid == keep then self.workers.selected = i end
        end
        if keep and not self.rowsBy[keep] then self.sel = nil end
        if not self.sel and rows[1] then self.sel = rows[1].uid; self.workers.selected = 1; self.jobFor = nil end
        self.econ:clear()
        for _, r in ipairs(M.econRows(econ)) do self.econ:addItem(r.label, r, r.tip) end
        self:refreshDetail()
        self.toggleBtn:setTitle((Work() and Work().isOn and Work().isOn()) and "Work days: ON" or "Work days: OFF")
        local on = Work() and Work().isOn and Work().isOn()
        local c = on and GREEN or { 0, 0, 0 }
        self.toggleBtn.backgroundColor = { r = c[1], g = c[2], b = c[3], a = 0.9 }
    end

    function Win:refreshDetail()
        local r = self.sel and self.rowsBy[self.sel] or nil
        -- the job box is rebuilt only when the worker changes (so a pick isn't lost to the refresh)
        if self.jobFor ~= self.sel then
            self.jobFor = self.sel
            self.jobBox:clear()
            self.choices = r and M.jobChoices(r) or {}
            local pick = 1
            for i, c in ipairs(self.choices) do
                self.jobBox:addOptionWithData(c.label, c.key, c.tip)
                if c.current then pick = i end
            end
            self.jobBox.selected = (#self.choices > 0) and pick or 0
            self.addBox:clear()
            local lines = r and M.lineChoices(r.uid) or {}
            for _, c in ipairs(lines) do
                self.addBox:addOptionWithData(c.label, c.name, c.work and "A work line: paid by her daily work points, no materials."
                    or "A material line: takes its materials from her crate, like before.")
            end
            self.addBox.selected = (#lines > 0) and 1 or 0
        end
        local keepLine = self.plan.selected
        self.plan:clear()
        self.planWhy = nil
        if r then
            local lines, why = M.planRows(r.uid)
            self.planWhy = why
            for _, l in ipairs(lines) do self.plan:addItem(l.name, l) end
            if keepLine and keepLine >= 1 and keepLine <= #lines then self.plan.selected = keepLine end
        end
    end

    function Win:say(ok, msg)
        self.msg, self.msgOk = msg, ok and true or false
    end

    function Win:onPick(row)
        if type(row) == "table" and row.uid then
            if self.sel ~= row.uid then self.msg = nil end
            self.sel = row.uid
            self:refreshDetail()
        end
    end

    local function selectedData(box)
        local o = box.options and box.options[box.selected or 0]
        return type(o) == "table" and o.data or nil
    end

    local function selectedLine(self)
        local it = self.plan.items and self.plan.items[self.plan.selected]
        return it and it.item or nil
    end

    function Win:onAssign()
        local key = selectedData(self.jobBox)
        if not (self.sel and key) then self:say(false, "Pick a worker and a job first."); return end
        local ok, msg = M.assign(getSpecificPlayer(self.playerNum or 0), self.sel, key)
        self:say(ok, msg)
        self.jobFor = nil
        self:refresh(false)
    end

    function Win:onKeep()
        local l = selectedLine(self)
        if not l then self:say(false, "Pick a line in her standing order first."); return end
        local v = tonumber(self.keepEntry:getText() or "")
        if not v then self:say(false, "Type how many to keep."); return end
        self:say(M.setTarget(self.sel, l.name, v))
        self:refresh(false)
    end

    function Win:onUp()
        local l = selectedLine(self)
        if not l then self:say(false, "Pick a line in her standing order first."); return end
        local ok, msg = M.moveLine(self.sel, l.name, -1)
        self:say(ok, msg)
        if ok then self.plan.selected = math.max(1, (self.plan.selected or 1) - 1) end
        self:refresh(false)
    end

    function Win:onDown()
        local l = selectedLine(self)
        if not l then self:say(false, "Pick a line in her standing order first."); return end
        local ok, msg = M.moveLine(self.sel, l.name, 1)
        self:say(ok, msg)
        if ok then self.plan.selected = (self.plan.selected or 1) + 1 end
        self:refresh(false)
    end

    function Win:onRemove()
        local l = selectedLine(self)
        if not l then self:say(false, "Pick a line in her standing order first."); return end
        self:say(M.setTarget(self.sel, l.name, 0))
        self.jobFor = nil
        self:refresh(false)
    end

    function Win:onAdd()
        local name = selectedData(self.addBox)
        if not (self.sel and name) then self:say(false, "Pick a line to add first."); return end
        self:say(M.addLine(self.sel, name))
        self.jobFor = nil
        self:refresh(false)
    end

    function Win:onToggle()
        local W = Work()
        if W and isFn(W, "toggle") then W.toggle(getSpecificPlayer(self.playerNum or 0)) end
        self:refresh(false)
    end

    function Win:close()
        self:setVisible(false)
        self:removeFromUIManager()
        if UI.instance == self then UI.instance = nil end
    end
    return true
end

-- opens the window (the Empire menu's Crew economy button, through EmpireCrewWork.openReport). True when it opened.
function M.open(player)
    if mpClient() then return false end
    if not buildUI() then return false end
    if UI.instance then pcall(function() UI.instance:close() end) end
    local pn = 0
    pcall(function() pn = player:getPlayerNum() or 0 end)
    local ok, err = pcall(function()
        local win = UI.Window:new(0, 0, pn)
        win:initialise()
        win:addToUIManager()
        local x, y = 100, 60
        pcall(function()
            x = getPlayerScreenLeft(pn) + math.max(0, (getPlayerScreenWidth(pn) - win.width) / 2)
            y = getPlayerScreenTop(pn) + math.max(10, (getPlayerScreenHeight(pn) - win.height) / 2)
        end)
        win:setX(x); win:setY(y)
        win:bringToTop()
        UI.instance = win
    end)
    if not ok then
        print(TAG .. "could not open the window: " .. tostring(err))
        return false
    end
    return true
end

-- ---------- load ----------
local hooked, missing = M.installHooks()
if not M._hooked and type(Events) == "table" then
    M._hooked = true
    pcall(function() Events.EveryHours.Add(function()
        local ok = pcall(function()
            local d, today = store(), curDay()
            if d and today then dayRec(d, today); M.prune(today) end
        end)
        if not ok then return end
    end) end)
end
print("[EmpireQoL] Crew economy: " .. #hooked .. " NPC Crew calls counted (meals, drinks)"
    .. (#missing > 0 and (" -- not found: " .. table.concat(missing, ", ") .. " (those go uncounted)") or "")
    .. "; window: Empire menu > Crew economy")
