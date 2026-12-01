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
--   3. CONTROLS: assign(player, uid, job) -- a trade or a base job through 63_CrewAutoJobs.assignOne, the very doors
--      "Give the crew jobs" uses (NPC Crew's profession switch, then bench, takeover, crate, standing order, Auto; or
--      the base job's order), same console line and halo; setTarget / moveLine / addLine on her standing order through
--      NPC Crew's own plan calls. A refusal comes back as the reason, never as an error.
--   4. THE WINDOW is 78_CrewEconomyUI (Crew | Production | Stock). EmpireCrewWork.openReport(player) (the Empire menu's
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
--   the crew won't eat (raw, marked) count in "food in storage"; a day with the game closed still counts.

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

-- the dot a pause code gets: 75's own `kind` when it gives one, a meal or sleep is resting, no materials is short
local KIND_OK = { working = true, short = true, idle = true, resting = true, unwell = true, away = true }
local REST_PAUSE = { workhungry = true, worktired = true }
local SHORT_PAUSE = { nomats = true }
function M.pauseKind(code, rec, word)
    if type(rec) == "table" and KIND_OK[rec.kind] then return rec.kind end
    if REST_PAUSE[code] then return "resting" end
    if SHORT_PAUSE[code] then return "short" end
    if tostring(word or ""):lower():find("scaveng", 1, true) then return "working" end
    return "idle"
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
            row.needs = type(nd) == "table" and nd or nil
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
                    local word = (PW[pause] and PW[pause].word) or NW[pause]
                    row.status, row.kind = word, M.pauseKind(pause, PW[pause], word)
                else
                    row.status, row.kind = "at the bench", "working"
                end
            elseif WORKING[prog or ""] then
                row.status, row.kind = row.job, "working"
            else
                row.status, row.kind = "no job (" .. row.job .. ")", "idle"
            end
            if st and not row.bench and prog ~= "NPCWork" then row.status = row.status .. "; no bench" end
            if z and raw == "NPCRoutine" and row.kind ~= "unwell" then
                row.status, row.kind = "resting: eating or sleeping", "resting"
            end
            -- 75's own words for her, when it has them (a scavenger out on a run says what she brings back)
            if z and W and isFn(W, "statusOf") then
                local okS, txt, kind = pcall(W.statusOf, b, z)
                if okS and type(txt) == "string" and txt ~= "" then
                    row.status = txt
                    if KIND_OK[kind] then row.kind = kind end
                end
            end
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
    local t = { crew = #rows, working = 0, short = 0, idle = 0, resting = 0, unwell = 0, away = 0 }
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
    for _, job in ipairs(J.JOBS or {}) do
        list[#list + 1] = { key = job.key, label = "Base job: " .. job.word, tip = "Leaves the bench and does " .. job.word .. "." }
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
    if not b then return false, "not in the crew any more" end
    if not z then return false, tostring(b.fullname or "This crew member") .. " isn't loaded (too far away)" end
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
    if not b then return {}, "not in the crew any more" end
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
    if not b then return nil, nil, "not in the crew any more" end
    if not z then return nil, nil, tostring(b.fullname or "This crew member") .. " isn't loaded (too far away)" end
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
        return false, (target > 0) and "the standing order is full -- take a line out first" or (name .. " isn't in the standing order")
    end
    record(z)
    return true, (target > 0) and (name .. ": keep " .. target) or (name .. " taken out")
end

function M.moveLine(uid, name, delta)
    local z, b, why = withBody(uid)
    if not z then return false, why end
    local i, plan = planIndex(b, name)
    if not i then return false, name .. " isn't in the standing order" end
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
    if planIndex(b, name) then return false, name .. " is already in the standing order" end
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

local function cleanWanted(w)
    local u = num(w.urgency) or 0
    if u < 0 then u = 0 elseif u > 1 then u = 1 end
    local label = M.plain(w.label, w.key) or "Something"
    return { label = label, name = M.shortName(label), examples = str(w.examples), feeds = str(w.feeds), urgency = u }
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
-- line and its dot, the stages she works, what she is short of, her rare finds. The status words are 75's
-- (row.status); only "short" is added, from the stage she works.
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
    if info.short[1] and (kind == "working" or kind == "idle" or kind == "short") then
        kind, text = "short", "short: " .. info.short[1].why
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
function M.stockRows(chains, econ, idx)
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
            if r.stock == nil then r.stock = countIn(idx, o.ft) end
        end
        for _, e in ipairs(econ.inputs or {}) do
            if e.kind ~= "water" and e.ft ~= "?" then
                local r = get(e.ft, e.label, "raw")
                r.used = r.used + (num(e.avg or e.today) or 0)
                if r.stock == nil then r.stock = countIn(idx, e.ft) end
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

-- ---------- the header and row text (also what the tests read) ----------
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
