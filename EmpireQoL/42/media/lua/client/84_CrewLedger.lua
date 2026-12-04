-- Empire QoL - Crew ledger (2 Dec 2026): the data behind the crew window's Economy tab. What the crew gather and
-- scavenge for free, where each good goes (eaten, drunk, each bench, banked), what the benches make from what, and how
-- long a good lasts when the crew draw it down. Built on NPC Crew (Bandits) and 76_CrewEconomy's books.
-- King: "i want to see what is consuming what is naturally generated for free from scavenging type crews". And: "it
--       just doesnt look sright beacuse right now wit like over a dozen crew its showing consuming0.8 food a day".
--
-- WHAT IS BOOKED, AND WHERE (all as NPC Crew hands a good over, never guessed afterwards):
--   Gathered goods go into 76's books as r.got[job][fullType] through EmpireCrewEconomy.noteGathered (76 owns those
--   records; an older 76 without it: nothing gathered is booked, and the console line says so). Our wraps,
--   all public table fields NPC Crew reads at call time (each installed once, and a second wrap books nothing twice):
--     BanditsNPC.Storage.MoveItem     a fisher, farmer, animal keeper or forester putting a good into the base's fish,
--                                     yield, intake or dung crate (Storage.lua:557; the crate's role from
--                                     Production.CrateRole, Production.lua:6068, kept 10 s per crate). Tools, bags,
--                                     vessels and seeds are not goods gathered.
--     BanditsNPC.Fishing.Deposit      a fish NPC Crew's catch-up puts straight into the crate (Fishing.lua:2181)
--     BanditsNPC.Persistence.Consumed a bundle of logs stacked in the wood yard ("holzplatz", ForestJob.lua:4574 and
--                                     :4613), the forester's own trip and the wood yard's carry spells (82) alike
--     BanditsNPC.Water.PourInto       the water carrier filling a barrel (Programs.lua:7609, Water.lua:3141; the
--                                     poured amount measured in the barrel, kept in drinks of NPC Crew's 1.2 l,
--                                     Routine.lua:1847, and shown in litres) and the animal keeper's milk barrel (only
--                                     "milk"). Troughs and the cook's pot are not gathering.
--     BanditsNPC.Livestock.NestCollect eggs put straight into the crate or left at its door (LivestockEggs.lua:918);
--                                     eggs carried in the bag are booked when they are put in the crate (MoveItem).
--   EmpireCrewEconomy.noteJob is wrapped as a decorator (its body untouched): a batch with no materials on a scavenging
--   line (75's SCAV) is booked as scavenged; a batch with materials books which trade used which material for what.
--   Kept in ModData "EmpireCrewLedger" per day (free, bench), pruned with the same 8 days as 76's books.
-- THE DAILY STOCK SNAPSHOT: on the first game hour of a day, what the base holds of each good the books name (75's crew
--   base read, else 31's base index: the reads already made, never a storage read of our own) and the food the crew eat
--   (76's count). "You / other" in a good's detail is the change in stock since then minus what was booked in and out:
--   what King hauls in or takes out, what spoils, what nobody books.
-- STATES (a good's own flow, a day): building up (more comes in than goes out; never red), steady (within 5%), drawing
--   down (amber, with the days its stock lasts), short (red: 3 days or less, or its chain stopped). Days left only for
--   food as a whole and a good a bench or job works: one food on its own (a lollipop the crew snack on) never counts
--   down, the crew eat whatever food there is. A bench good keeps its own state; the material that runs down first
--   is named under it and puts it first.
-- REALISTIC HUNGER (84_CrewHunger): the crew eat by calories, so the Food row's meals a day are 76's calories over a
--   meal's (EmpireCrewHunger.meals) and its days left are 76's foodDays (the calories in storage over the whole crew's
--   need, read once by 76's economy()). Which way it goes is pieces in against pieces eaten (76's item count), so a
--   crate filling up is never red; otherwise 3 days or less is short. The row counts pieces: "All food (pieces)".
-- PURE: L.model and L.detail turn the books into the tab's rows; the window (78) draws them. Nothing here runs per frame.
-- SINGLE PLAYER ONLY, like the other crew features: in multiplayer every wrap passes straight through.
-- NOT VERIFIED in the engine: the item checks (instanceof on a real item, the script item's type for "is it food"),
--   the milk barrel's amount read, NPC Crew calling each wrapped field through its table in a real save. Not booked: milk
--   in buckets, eggs picked off the ground (Livestock.GroundCollect), foraging (NPC Crew has no forage job): they show
--   in "You / other".

EmpireCrewLedger = EmpireCrewLedger or {}
local L = EmpireCrewLedger

local TAG = "[EmpireCrewLedger] "
local STORE = "EmpireCrewLedger"
local floor = math.floor

L.CFG = L.CFG or {}
for k, v in pairs({
    DAYS = 7,              -- the averages are over the last DAYS whole days (as 76's)
    KEEP_DAYS = 8,         -- days kept (as 76's)
    ROWS = 8,              -- COMES IN FREE rows shown before "and N more"
    SNAP_GOODS = 60,       -- goods in the daily stock snapshot (busiest first), plus food
    SHORT_DAYS = 3,        -- a good that lasts this many days or less is short (red)
    STEADY = 0.05,         -- a day's net within this much (or STEADY_SHARE of the flow) is steady
    STEADY_SHARE = 0.05,
    L_PER_DRINK = 1.2,     -- litres in one of NPC Crew's drinks (Routine.lua:1847): the unit gathered water is kept in
    ROLE_MS = 10000,       -- a crate's role is asked again after this long
}) do
    if L.CFG[k] == nil then L.CFG[k] = v end
end
local CFG = L.CFG

local function isFn(t, k) return type(t) == "table" and type(t[k]) == "function" end
local function mp()
    local m = false
    pcall(function() m = isClient() == true end)
    return m
end
local function E() return type(EmpireCrewEconomy) == "table" and EmpireCrewEconomy or nil end
local function Wk() return type(EmpireCrewWork) == "table" and EmpireCrewWork or nil end
local function num(v)
    v = tonumber(v)
    if v and v == v and v < math.huge and v > -math.huge then return v end
    return nil
end
local function bump(t, k, n) t[k] = (tonumber(t[k]) or 0) + n end
local function uidOf(b)
    local u = type(b) == "table" and (b.npcUid or b.id) or nil
    return u ~= nil and tostring(u) or nil
end
local function today()
    local e = E()
    if not isFn(e, "today") then return nil end
    local ok, v = pcall(e.today)
    return ok and num(v) or nil
end
local function nowMs()
    local t = 0
    pcall(function() t = getTimestampMs() end)
    return tonumber(t) or 0
end
local function worldHours()
    local h = nil
    pcall(function() h = getGameTime():getWorldAgeHours() end)
    return num(h)
end
-- the day a booking goes to (as 76's bookDay): today, or an earlier day still kept; nil otherwise
local function bookDay(day)
    local t = today()
    day = num(day) or t
    if not (t and day) or day > t or day <= t - CFG.KEEP_DAYS then return nil end
    return floor(day)
end

-- insertion sort (Kahlua: no table.sort with a comparer that might not be strict)
local function sortBy(list, less)
    for i = 2, #list do
        local v = list[i]
        local j = i - 1
        while j >= 1 and less(v, list[j]) do list[j + 1] = list[j]; j = j - 1 end
        list[j + 1] = v
    end
    return list
end

-- ---------- 1. the books ----------
function L.state()
    local d = nil
    pcall(function() d = ModData.getOrCreate(STORE) end)
    if type(d) ~= "table" then return nil end
    if type(d.days) ~= "table" then d.days = {} end
    if type(d.snap) ~= "table" then d.snap = {} end
    return d
end

local function myDay(d, day)
    local k = tostring(day)
    local r = d.days[k]
    if type(r) ~= "table" then r = { free = {}, bench = {} }; d.days[k] = r end
    if type(r.free) ~= "table" then r.free = {} end
    if type(r.bench) ~= "table" then r.bench = {} end
    return r
end

function L.prune(t)
    local d = L.state()
    t = t or today()
    if not (d and t) then return end
    local cut = t - CFG.KEEP_DAYS
    for _, tb in ipairs({ d.days, d.snap }) do
        local drop = {}
        for k in pairs(tb) do if (tonumber(k) or 0) <= cut then drop[#drop + 1] = k end end
        for i = 1, #drop do tb[drop[i]] = nil end
    end
end

-- a good gathered, into 76's books (76's noteGathered; never a record of ours in 76's days)
function L.gathered(brain, job, ft, n, day)
    local e = E()
    if not isFn(e, "noteGathered") then return false end
    local ok, r = pcall(e.noteGathered, brain, job, ft, n, day)
    return ok and r == true
end

-- after 76 booked a batch (the noteJob decorator): scavenged for free, or which trade used which material for what
function L.afterJob(brain, job, st, zombie, day)
    if type(job) ~= "table" then return false end
    local n, out = num(job.count) or 0, job.output
    if type(out) ~= "string" or n <= 0 then return false end
    local k, d = bookDay(day), L.state()
    if not (k and d) then return false end
    local hasIn = false
    if type(job.inputs) == "table" then
        for ft, c in pairs(job.inputs) do if type(ft) == "string" and (num(c) or 0) > 0 then hasIn = true end end
    end
    local r = myDay(d, k)
    local s = tostring(st or "other")
    local W = Wk()
    if not hasIn then
        if not (W and type(W.SCAV) == "table" and W.SCAV[job.name]) then return false end
        r.free[s] = type(r.free[s]) == "table" and r.free[s] or {}
        bump(r.free[s], out, n)
        return true
    end
    r.bench[s] = type(r.bench[s]) == "table" and r.bench[s] or {}
    local b = r.bench[s][out]
    if type(b) ~= "table" then b = { n = 0, i = {} }; r.bench[s][out] = b end
    if type(b.i) ~= "table" then b.i = {} end
    b.n = (num(b.n) or 0) + n
    for ft, c in pairs(job.inputs) do
        c = num(c)
        if type(ft) == "string" and c and c > 0 then bump(b.i, ft, c) end
    end
    return true
end

-- ---------- 2. the wraps ----------
L._w = L._w or {}
local DEPTH = {}
-- orig wrapped: pre(args) gives what to book (only the outermost call of this key books, so a second wrap of ours, or
-- NPC Crew calling itself, books once), orig runs (its error goes on up), post(what, results) books it
local function hook(key, orig, pre, post)
    return function(a1, a2, a3, a4, a5, a6, a7, a8)
        local ctx = nil
        if (DEPTH[key] or 0) == 0 and not mp() then
            local ok, c = pcall(pre, a1, a2, a3, a4, a5, a6, a7, a8)
            if ok then ctx = c end
        end
        DEPTH[key] = (DEPTH[key] or 0) + 1
        local ok, r1, r2, r3, r4, r5, r6 = pcall(orig, a1, a2, a3, a4, a5, a6, a7, a8)
        DEPTH[key] = math.max(0, (DEPTH[key] or 1) - 1)
        if not ok then error(r1, 0) end
        if ctx ~= nil then pcall(post, ctx, r1, r2, r3, r4, r5, r6) end
        return r1, r2, r3, r4, r5, r6
    end
end
L._hook = hook

local function wrap(tbl, field, key, pre, post)
    if type(tbl) ~= "table" or type(tbl[field]) ~= "function" then return false end
    local w = L._w[key]
    if w and tbl[field] == w then return true end
    local fn = hook(key, tbl[field], pre, post)
    tbl[field] = fn
    L._w[key] = fn
    return true
end

local function brainOf(z)
    local b = nil
    if z then pcall(function() b = BanditBrain.Get(z) end) end
    return type(b) == "table" and b or nil
end
local function isA(o, cls)
    local y = false
    pcall(function() y = instanceof(o, cls) == true end)
    return y
end
-- the member's base job (76's PROG_JOB over NPC Crew's own post, as 76's progOf reads it)
local PROG_JOB = { NPCHaul = "haul", NPCFarm = "farm", NPCLivestock = "livestock", NPCFish = "fish", NPCForest = "forest",
                   NPCWater = "water" }
local function jobOf(b)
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
    if not name and type(b.program) == "table" then name = b.program.name end
    return PROG_JOB[name or ""]
end
local function crewBrain(z)
    local b = brainOf(z)
    if b and b.recruited ~= false and uidOf(b) then return b end
    return nil
end
local function fullType(it)
    local ft = nil
    pcall(function() ft = it:getFullType() end)
    return type(ft) == "string" and ft or nil
end

-- the worker carrying a good: the inventory's owner, or the owner of the bag it sits in
local function moverOf(from)
    local p = nil
    pcall(function() p = from:getParent() end)
    if not (p and isA(p, "IsoZombie")) then
        p = nil
        pcall(function()
            local ci = from:getContainingItem()
            local c = ci and ci:getContainer()
            p = c and c:getParent()
        end)
    end
    if p and isA(p, "IsoZombie") then return p end
    return nil
end

-- a crate's role in NPC Crew's storage (intake / fish / yield / dung / ...), kept ROLE_MS per crate
local ROLE, ROLE_N = {}, 0
local function roleOf(z, cont)
    local St = type(BanditsNPC) == "table" and BanditsNPC.Storage or nil
    local P = type(BanditsNPC) == "table" and BanditsNPC.Production or nil
    if not (isFn(St, "AddressOf") and isFn(St, "BinKey") and isFn(P, "CrateRole")) then return nil end
    local key = nil
    pcall(function()
        local a = St.AddressOf(cont)
        if type(a) == "table" then key = St.BinKey(a.x, a.y, a.z, a.idx) end
    end)
    if type(key) ~= "string" then return nil end
    local now = nowMs()
    local c = ROLE[key]
    if c and now - c.at < CFG.ROLE_MS and now >= c.at then return c.role end
    local role = nil
    pcall(function() role = P.CrateRole(z, key) end)
    if ROLE_N >= 64 then ROLE, ROLE_N = {}, 0 end
    if not ROLE[key] then ROLE_N = ROLE_N + 1 end
    ROLE[key] = { role = role, at = now }
    return role
end
L._roles = function() ROLE, ROLE_N = {}, 0 end

local GATHER_JOB = { fish = true, farm = true, livestock = true, forest = true }
local GATHER_ROLE = { fish = true, yield = true, intake = true, dung = true }

-- not a good gathered: tools and weapons, bags, vessels (a bucket of milk is booked when it is poured), seeds
local function notGathered(it, ft, job)
    if isA(it, "HandWeapon") or isA(it, "InventoryContainer") or isA(it, "DrainableComboItem") then return true end
    local fc = nil
    pcall(function() fc = it:getFluidContainer() end)
    if fc then return true end
    if job == "farm" and ft:find("[Ss]eed") then return true end
    if job == "fish" and not isA(it, "Food") then return true end
    return false
end

function L.preMove(from, to, item)
    if not (from and to and item) then return nil end
    local z = moverOf(from)
    local b = z and crewBrain(z)
    if not b then return nil end
    local job = jobOf(b)
    if not GATHER_JOB[job or ""] then return nil end
    local ft = fullType(item)
    if not ft or notGathered(item, ft, job) then return nil end
    if not GATHER_ROLE[roleOf(z, to) or ""] then return nil end
    return { b = b, job = job, ft = ft }
end
function L.postMove(ctx, ok)
    if ok then L.gathered(ctx.b, ctx.job, ctx.ft, 1) end
end

function L.preDeposit(zombie, item, brain)
    local b = (type(brain) == "table" and brain) or crewBrain(zombie)
    local ft = item and fullType(item)
    if not (b and uidOf(b) and ft and isA(item, "Food")) then return nil end
    return { b = b, ft = ft }
end
function L.postDeposit(ctx, ok)
    if ok == true then L.gathered(ctx.b, "fish", ctx.ft, 1) end
end

function L.preConsumed(zombie, types, why)
    if why ~= "holzplatz" or type(types) ~= "table" then return nil end
    local b = crewBrain(zombie)
    if not b then return nil end
    local list = {}
    for i = 1, #types do if type(types[i]) == "string" then list[#list + 1] = types[i] end end
    return { b = b, list = list }
end
function L.postConsumed(ctx)
    for _, ft in ipairs(ctx.list) do L.gathered(ctx.b, "forest", ft, 1) end
end

local function fluidOf(obj)
    local a = nil
    pcall(function() a = obj:getFluidContainer():getAmount() end)
    return num(a)
end
function L.prePour(zombie, obj, only, meta)
    local kind = nil
    if only == nil and meta == nil then kind = "water" elseif only == "milk" then kind = "milk" end
    if not kind then return nil end
    local b = crewBrain(zombie)
    local before = fluidOf(obj)
    if not (b and before) then return nil end
    return { b = b, kind = kind, obj = obj, before = before }
end
function L.postPour(ctx)
    local after = fluidOf(ctx.obj)
    local lit = after and (after - ctx.before) or 0
    if lit <= 0.001 then return end
    if ctx.kind == "water" then L.gathered(ctx.b, "water", "water", lit / CFG.L_PER_DRINK)
    else L.gathered(ctx.b, "livestock", "milk", lit) end
end

function L.preNest(d, srv, chr)
    local b = crewBrain(chr)
    if not b then return nil end
    return { b = b }
end
-- the eggs put in the crate or left at its door (those carried in the bag are booked when put in the crate), split over
-- the kinds in proportion, the total exact
function L.postNest(ctx, ok, code, moved, dropped, byType)
    if ok ~= true then return end
    local total = floor((num(moved) or 0) + (num(dropped) or 0) + 0.5)
    if total <= 0 or type(byType) ~= "table" then return end
    local kinds, sum = {}, 0
    for ft, n in pairs(byType) do
        n = num(n)
        if type(ft) == "string" and n and n > 0 then kinds[#kinds + 1] = { ft = ft, n = n }; sum = sum + n end
    end
    if sum <= 0 then return end
    sortBy(kinds, function(a, c) if a.n ~= c.n then return a.n > c.n end return a.ft < c.ft end)
    local left = total
    for i, k in ipairs(kinds) do
        local share = (i == #kinds) and left or math.min(left, floor(total * k.n / sum + 0.5))
        if share > 0 then L.gathered(ctx.b, "livestock", k.ft, share) end
        left = left - share
        if left <= 0 then break end
    end
end

local function preJob(brain, job, st, zombie, day)
    return { brain, job, st, zombie, day }
end
local function postJob(ctx, ok)
    if ok == true then L.afterJob(ctx[1], ctx[2], ctx[3], ctx[4], ctx[5]) end
end

function L.install()
    if mp() then return false, 0 end
    local B = type(BanditsNPC) == "table" and BanditsNPC or {}
    local n = 0
    for _, w in ipairs({
        { B.Storage, "MoveItem", "move", L.preMove, L.postMove },
        { B.Fishing, "Deposit", "deposit", L.preDeposit, L.postDeposit },
        { B.Persistence, "Consumed", "consumed", L.preConsumed, L.postConsumed },
        { B.Water, "PourInto", "pour", L.prePour, L.postPour },
        { B.Livestock, "NestCollect", "nest", L.preNest, L.postNest },
    }) do
        if wrap(w[1], w[2], w[3], w[4], w[5]) then n = n + 1 end
    end
    local job = wrap(E(), "noteJob", "noteJob", preJob, postJob)
    if n ~= L._said then
        L._said = n
        print(TAG .. n .. " of 5 NPC Crew deliveries booked (catch, harvest, eggs, logs, water)"
            .. (job and "; which trade uses what, from 76's batches" or "; 76's batches not found")
            .. (isFn(E(), "noteGathered") and "" or "; 76 has no noteGathered, so nothing gathered is booked"))
    end
    return job, n
end

-- ---------- 3. stock (the reads already made) ----------
-- 75's busiest crew base read (units), else 31's Empire base index (items); nil when neither is there
local NOT_STORED = { water = true, milk = true, food = true }
local function stockReader()
    local W = Wk()
    local best = nil
    pcall(function()
        for _, bc in pairs(type(W) == "table" and W._bc or {}) do
            if type(bc) == "table" and bc.zone and type(bc.byType) == "table" and type(bc.list) == "table"
                and (not best or #bc.list > #best.list) then best = bc end
        end
    end)
    if best then
        return function(ft)
            local e = best.byType[ft]
            return type(e) == "table" and (num(e.n) or 0) or 0
        end, "bc"
    end
    local e = E()
    local idx = isFn(e, "baseIndex") and e.baseIndex() or nil
    if type(idx) == "table" and type(idx.byType) == "table" then
        return function(ft)
            local rec = idx.byType[ft]
            return type(rec) == "table" and (num(rec.count) or 0) or 0
        end, "idx"
    end
    return nil, nil
end
local function stockOf(read, ft)
    if not read or NOT_STORED[ft] or ft:find("^Base%.LogStacks") then return nil end
    return read(ft)
end

-- ---------- 4. the model ----------
local FOOD = {}
local function scriptFood(ft)
    if FOOD[ft] ~= nil then return FOOD[ft] end
    local f = false
    pcall(function()
        local si = getScriptManager():FindItem(ft)
        if si then
            -- 42.22's script Item has no getTypeString or getType (both "tried to call nil", King's log 2 Dec 2026): its
            -- type is isItemType(ItemType.FOOD), as EmpireSortAll asks ItemType.KEY_RING
            f = ItemType ~= nil and ItemType.FOOD ~= nil and si:isItemType(ItemType.FOOD) == true
        end
    end)
    FOOD[ft] = f
    return f
end
L._food = function() FOOD = {} end

local FUEL = { "Log", "Plank", "Twig", "Branch", "Charcoal", "Firewood", "Kindling" }
local function isFuel(ft)
    for _, w in ipairs(FUEL) do if ft:find(w, 1, true) then return true end end
    return false
end

L.JOB_WORD = { fish = "Fishing", forest = "Logging", farm = "Farming", livestock = "Animal keeping", water = "Carrying water",
               forage = "Foraging", haul = "Hauling" }
L.JOB_NOUN = { fish = "fisher", forest = "forester", farm = "farmer", livestock = "animal keeper", water = "water carrier",
               forage = "forager" }

local function tradeWord(st)
    local W = Wk()
    local J = type(EmpireCrewJobs) == "table" and EmpireCrewJobs or nil
    local w = (J and type(J.TRADE_WORD) == "table" and J.TRADE_WORD[st]) or (W and type(W.TRADE) == "table" and W.TRADE[st])
    return string.lower(tostring(w or st or "bench"))
end
L.tradeWord = tradeWord

function L.label(ft)
    if ft == "water" then return "Water" end
    if ft == "milk" then return "Milk" end
    if ft == "food" then return "Food" end
    local e = E()
    if isFn(e, "label") then
        local ok, s = pcall(e.label, ft)
        if ok and type(s) == "string" and s ~= "" then return s end
    end
    return tostring(ft)
end

local function newG(key)
    return { key = key, job = {}, scav = {}, made = {}, eat = 0, bench = {}, benchTo = {}, used = 0, drank = 0 }
end
-- one day's records (76's r, ours m) added into G (per good) and O (per bench output: what it took)
local function addDay(G, O, r, m)
    local function g(ft)
        local x = G[ft]
        if not x then x = newG(ft); G[ft] = x end
        return x
    end
    for job, per in pairs(type(r.got) == "table" and r.got or {}) do
        if type(per) == "table" then
            for ft, n in pairs(per) do
                n = num(n)
                if n and ft == "water" then n = n * CFG.L_PER_DRINK end   -- kept in drinks, shown in litres
                if n and n > 0 then bump(g(ft).job, tostring(job), n) end
            end
        end
    end
    local free = (m and type(m.free) == "table") and m.free or {}
    for st, per in pairs(type(r.made) == "table" and r.made or {}) do
        if type(per) == "table" then
            for ft, n in pairs(per) do
                n = num(n) or 0
                if n > 0 then
                    local f = type(free[st]) == "table" and (num(free[st][ft]) or 0) or 0
                    local s = math.min(n, f)
                    if s > 0 then bump(g(ft).scav, st, s) end
                    if n - s > 0 then bump(g(ft).made, st, n - s) end
                end
            end
        end
    end
    for ft, n in pairs(type(r.ate) == "table" and r.ate or {}) do
        n = num(n)
        if n and n > 0 then local x = g(ft); x.eat = x.eat + n end
    end
    local byBench = {}
    for st, outs in pairs((m and type(m.bench) == "table") and m.bench or {}) do
        if type(outs) == "table" then
            for out, b in pairs(outs) do
                if type(b) == "table" and type(b.i) == "table" then
                    local o = O[out]
                    if not o then o = { i = {}, n = 0, st = {} }; O[out] = o end
                    o.n = o.n + (num(b.n) or 0)
                    o.st[st] = true
                    for ft, c in pairs(b.i) do
                        c = num(c)
                        if c and c > 0 then
                            local x = g(ft)
                            bump(x.bench, st, c)
                            x.benchTo[st] = x.benchTo[st] or {}
                            bump(x.benchTo[st], out, c)
                            bump(byBench, ft, c)
                            bump(o.i, ft, c)
                        end
                    end
                end
            end
        end
    end
    for ft, c in pairs(type(r.used) == "table" and r.used or {}) do
        c = num(c)
        if c and c > 0 then
            local rest = c - (byBench[ft] or 0)
            if rest > 0.0001 then local x = g(ft); x.used = x.used + rest end
        end
    end
    -- water drunk in litres (84_CrewThirst measures each drink; 76's litresOf counts an older drink as 1.2 l)
    local Ec = EmpireCrewEconomy
    local dr = (type(Ec) == "table" and type(Ec.litresOf) == "function") and (num(Ec.litresOf(r)) or 0)
        or (num(r.drank) or 0) * CFG.L_PER_DRINK
    if dr > 0 then local x = g("water"); x.drank = x.drank + dr end
end

local function sumT(t) local s = 0; for _, v in pairs(t or {}) do s = s + (num(v) or 0) end; return s end
local function inOf(x) return x and (sumT(x.job) + sumT(x.scav) + sumT(x.made)) or 0 end
local function outOf(x) return x and (x.eat + sumT(x.bench) + x.used + x.drank) or 0 end
local function freeOf(x) return x and (sumT(x.job) + sumT(x.scav)) or 0 end

-- a good's state from its own flow a day: "up" building up, "steady", "down" drawing down, "short"; days its stock
-- lasts at that rate, only when it is drawn down and `uses` (food as a whole, or a good a bench or the crew's water
-- works): a scavenged sweet the crew snack on never counts down on its own (the Food row does, for all food)
-- realistic hunger (84_CrewHunger): the food's meals by calories and its days left, from 76's economy() food (its
-- calories and foodDays, read once by 76); nil when the crew do not eat by calories
function L.foodKcal(f)
    if type(f) ~= "table" then return nil end
    local real = (type(f.model) == "table" and f.model.realistic) or num(f.kcalAvg) ~= nil or num(f.kcalToday) ~= nil
        or num(f.stockKcal) ~= nil
    if not real then return nil end
    local H = EmpireCrewHunger
    local function meals(k)
        k = num(k)
        if not k then return nil end
        if not isFn(H, "meals") then return nil end
        local ok, v = pcall(H.meals, k)
        return ok and num(v) or nil
    end
    return {
        meals = { avg = meals(f.kcalAvg) or num(f.avg), today = meals(f.kcalToday) or num(f.today) or 0 },
        kcalAvg = num(f.kcalAvg), kcalToday = num(f.kcalToday), stock = num(f.stockKcal), need = num(f.needKcal),
        crew = num(f.crew), days = num(f.daysLeft),
        meal = (function()
            if not isFn(H, "meals") then return nil end
            local ok, v = pcall(H.meals, 1000)
            v = ok and num(v) or nil
            return (v and v > 0) and (1000 / v) or nil
        end)(),
    }
end

function L.stateOf(inD, outD, stock, uses)
    inD, outD = num(inD) or 0, num(outD) or 0
    local net = inD - outD
    local tol = math.max(CFG.STEADY, CFG.STEADY_SHARE * math.max(inD, outD))
    if net > tol then return "up", nil, net end
    if net >= -tol then return "steady", nil, net end
    local days = nil
    if num(stock) then days = math.max(0, stock) / (-net) end
    if not uses then days = nil end
    if days and days <= CFG.SHORT_DAYS then return "short", days, net end
    return "down", days, net
end
L.TONE = { up = "ok", steady = "dim", down = "warn", short = "bad", stopped = "bad" }

function L.daysWords(v)
    v = num(v) or 0
    if v < 1 then return "under a day" end
    if v < 1.05 then return "1 day" end
    local e = E()
    return (isFn(e, "fmt1") and e.fmt1(v) or tostring(floor(v + 0.5))) .. " days"
end
-- the state as words: full and short (the short one when the column is narrow)
function L.stateWords(state, days)
    if state == "up" then return "building up", "building up" end
    if state == "steady" then return "steady", "steady" end
    if state == "stopped" then return "short: stopped", "stopped" end
    if state == "short" then
        if days then return "short, " .. L.daysWords(days) .. " left", L.daysWords(days) .. " left" end
        return "short", "short"
    end
    if state == "down" then
        if days then return "drawing down, " .. L.daysWords(days), L.daysWords(days) .. " left" end
        return "drawing down", "drawing down"
    end
    return "", ""
end

local SINK_TONE = { eaten = "eat", drunk = "drink", used = "used", banked = "bank" }

-- a good's row from its window and today records: in and out a day, the bar's parts (each sink, then banked), the
-- sources, stock and state
local function rowOf(key, xa, xt, nd, stock, opts)
    opts = opts or {}
    local function per(fn, x1, x2)
        if nd > 0 then return x1 and fn(x1) / nd or 0 end
        return x2 and fn(x2) or 0
    end
    local row = { key = key, ft = key, label = opts.label or L.label(key), kind = opts.kind or "good", stock = stock }
    row.inD = opts.inD or per(inOf, xa, xt)
    row.inT = opts.inT or (xt and inOf(xt) or 0)
    row.freeD = per(freeOf, xa, xt)
    row.outD = opts.outD or per(outOf, xa, xt)
    row.outT = xt and outOf(xt) or 0
    -- where it goes: eaten, drunk, each bench (its trade word), used elsewhere, then what is banked
    local parts = {}
    local eatBooked = per(function(x) return x.eat end, xa, xt)
    local eat = opts.eatD or eatBooked
    -- food as a whole: eaten as 76 counts the meals (the header's number), so out, banked and the bar agree with it
    if opts.eatD and not opts.outD then row.outD = math.max(0, row.outD - eatBooked + eat) end
    if eat > 0 then parts[#parts + 1] = { key = "eaten", label = "eaten", v = eat, tone = "eat" } end
    local dr = per(function(x) return x.drank end, xa, xt)
    if dr > 0 then parts[#parts + 1] = { key = "drunk", label = "drunk", v = dr, tone = "drink" } end
    local sts = {}
    for st in pairs((xa and xa.bench) or {}) do sts[st] = true end
    for st in pairs((xt and xt.bench) or {}) do sts[st] = true end
    local benches = {}
    for st in pairs(sts) do
        local v = per(function(x) return num(x.bench[st]) or 0 end, xa, xt)
        if v > 0 then benches[#benches + 1] = { key = "bench|" .. st, st = st, label = tradeWord(st), v = v, tone = "bench" } end
    end
    sortBy(benches, function(a, b) if a.v ~= b.v then return a.v > b.v end return a.label < b.label end)
    for i, b in ipairs(benches) do b.shade = ((i - 1) % 3) + 1; parts[#parts + 1] = b end
    local used = per(function(x) return x.used end, xa, xt)
    if used > 0 then parts[#parts + 1] = { key = "used", label = "used", v = used, tone = "used" } end
    local bank = row.inD - row.outD
    if bank > 0 then
        parts[#parts + 1] = { key = "banked", label = "banked", v = bank, tone = "bank" }
    end
    row.parts = parts
    -- each row's bar is scaled to its own flow (in or out, the larger), never to the biggest good
    row.scale = math.max(row.inD, row.outD)
    -- what it is used for beyond a snack: all food together, a bench, the crew's drinks
    row.uses = row.kind == "foodall" or dr > 0 or used > 0 or #benches > 0
    if opts.noState then
        row.state = nil
    else
        row.state, row.days, row.net = L.stateOf(row.inD, row.outD, stock, row.uses)
    end
    row.tone = row.state and L.TONE[row.state] or "dim"
    row.alarm = row.state == "short" or (row.state == "down" and row.days ~= nil)
    -- where it comes from (for the second line and the detail)
    local src = {}
    local jobs, scav = {}, {}
    for j in pairs((xa and xa.job) or {}) do jobs[j] = true end
    for j in pairs((xt and xt.job) or {}) do jobs[j] = true end
    for st in pairs((xa and xa.scav) or {}) do scav[st] = true end
    for st in pairs((xt and xt.scav) or {}) do scav[st] = true end
    for j in pairs(jobs) do
        src[#src + 1] = { kind = "job", key = j, label = L.JOB_WORD[j] or (string.upper(j:sub(1, 1)) .. j:sub(2)),
            v = per(function(x) return num(x.job[j]) or 0 end, xa, xt) }
    end
    for st in pairs(scav) do
        src[#src + 1] = { kind = "scav", key = st, label = "Scavenged (" .. tradeWord(st) .. ")",
            v = per(function(x) return num(x.scav[st]) or 0 end, xa, xt) }
    end
    local made = {}
    for st in pairs((xa and xa.made) or {}) do made[st] = true end
    for st in pairs((xt and xt.made) or {}) do made[st] = true end
    for st in pairs(made) do
        local w = tradeWord(st)
        src[#src + 1] = { kind = "bench", key = st, label = "Made (" .. w .. ")",
            v = per(function(x) return num(x.made[st]) or 0 end, xa, xt) }
    end
    sortBy(src, function(a, b) if a.v ~= b.v then return a.v > b.v end return a.label < b.label end)
    row.src = src
    return row
end

-- the crew's water (2 Dec 2026, King: "what the windows say must match what the crew do"): its own row, what the crew
-- drink, not a good that comes in free. A day is 76's one water figure (w = economy().water, perDay: what the Water tile
-- and the Hands off card say), else the books'; today is the litres drunk so far today. Its stock and days left come
-- from 84_CrewThirst's read (none with running taps or a well), red and amber where the Hands off card is; the water
-- carriers are where it comes from. xa / xt: the books' water (the window, today). nil when nobody drinks or carries.
function L.waterRow(w, xa, xt, nd)
    w = type(w) == "table" and w or {}
    nd = num(nd) or 0
    local function per(fn)
        if nd > 0 then return xa and fn(xa) / nd or 0 end
        return xt and fn(xt) or 0
    end
    local dayL = num(w.perDay) or per(function(x) return x.drank end)
    local todayL = num(w.today) or (xt and xt.drank or 0)
    local inD, inT = per(freeOf), xt and freeOf(xt) or 0
    if dayL <= 0 and todayL <= 0 and inD <= 0 and inT <= 0 then return nil end
    local row = { key = "water", ft = "water", label = "Water (litres)", kind = "water", group = "water",
                  dayL = dayL, todayL = todayL, inD = inD, inT = inT, freeD = inD, outD = dayL, outT = todayL,
                  crew = num(w.crew), endless = w.endless == true, endlessWhat = w.endlessWhat, read = w.read,
                  realistic = w.realistic == true, uses = true }
    row.stock = (not row.endless) and num(w.stockL) or nil
    row.parts = (dayL > 0) and { { key = "drunk", label = "drunk", v = dayL, tone = "drink" } } or {}
    row.scale = dayL
    row.days = (not row.endless) and num(w.daysLeft) or nil
    local e = E()
    local ecfg = (e and type(e.CFG) == "table") and e.CFG or {}
    if row.days and row.days < (num(ecfg.FOOD_RED_DAYS) or 2) then row.state = "short"
    elseif row.days and row.days < (num(ecfg.FOOD_CARD_DAYS) or 5) then row.state = "down" end
    row.tone = row.state and L.TONE[row.state] or (row.endless and "ok" or "dim")
    row.alarm = row.state ~= nil
    row.src = {}
    if inD > 0 or inT > 0 then row.src[1] = { kind = "job", key = "water", label = L.JOB_WORD.water or "Carrying water", v = inD } end
    return row
end

local RANK = { food = 1, water = 2, fuel = 3, good = 4 }
local function rankOf(r)
    if r.kind == "foodall" then return 0 end
    return RANK[r.group] or 4
end

-- everything the Economy tab shows, from the window's data (d: econ, totals, rows, chainRows, mode) and the books
function L.model(data)
    data = type(data) == "table" and data or {}
    local res = { free = {}, bench = {}, stopped = {}, byKey = {}, nd = 0, mode = data.mode or "off" }
    local e = E()
    local ed = isFn(e, "state") and e.state() or nil
    local t = num(data.today) or today()
    res.today = t
    if not (type(ed) == "table" and type(ed.days) == "table" and t) then return res end
    local md = L.state() or { days = {}, snap = {} }
    local GA, OA, GT, OT = {}, {}, {}, {}
    local nd = 0
    for k = t - CFG.DAYS, t - 1 do
        local r = ed.days[tostring(k)]
        if type(r) == "table" then nd = nd + 1; addDay(GA, OA, r, md.days[tostring(k)]) end
    end
    local rT = ed.days[tostring(t)]
    if type(rT) == "table" then addDay(GT, OT, rT, md.days[tostring(t)]) end
    res.nd = nd
    res.GA, res.GT, res.OA, res.OT = GA, GT, OA, OT
    -- how many were here (near you) on average: 76's hourly samples over the window and today
    local hrs, nearH, days = 0, 0, 0
    for k = t - CFG.DAYS, t do
        local r = ed.days[tostring(k)]
        if type(r) == "table" and (num(r.hrs) or 0) > 0 then
            hrs, nearH, days = hrs + num(r.hrs), nearH + (num(r.nearH) or 0), days + 1
        end
    end
    res.hereAvg = (hrs > 0) and (nearH / hrs) or nil
    res.hereDays = days
    local read, src = stockReader()
    res.src = src
    -- which goods are food: eaten by the crew, or food by the game's own item type
    local keys = {}
    for ft in pairs(GA) do keys[ft] = true end
    for ft in pairs(GT) do keys[ft] = true end
    local isFood = {}
    for ft in pairs(keys) do
        local xa, xt = GA[ft], GT[ft]
        isFood[ft] = ft == "?" or ((xa and xa.eat or 0) + (xt and xt.eat or 0)) > 0
            or (ft ~= "water" and ft ~= "milk" and scriptFood(ft))
    end
    res.isFood = isFood
    -- food, all kinds together: meals from 76's count (as the header shows them), stock of the food the crew eat
    local econ = type(data.econ) == "table" and data.econ or {}
    local f = type(econ.food) == "table" and econ.food or {}
    local FA, FT = newG("food"), newG("food")
    local any = false
    for ft in pairs(keys) do
        if isFood[ft] then
            any = true
            for _, pair in ipairs({ { GA[ft], FA }, { GT[ft], FT } }) do
                local x, acc = pair[1], pair[2]
                if x then
                    for j, v in pairs(x.job) do bump(acc.job, j, v) end
                    for st, v in pairs(x.scav) do bump(acc.scav, st, v) end
                    for st, v in pairs(x.made) do bump(acc.made, st, v) end
                    for st, v in pairs(x.bench) do bump(acc.bench, st, v) end
                    acc.eat, acc.used = acc.eat + x.eat, acc.used + x.used
                end
            end
        end
    end
    if any or num(f.stock) then
        local real = L.foodKcal(f)
        local eatD = (nd > 0) and num(f.avg) or num(f.today)
        -- realistic hunger: the bar is in pieces (as what comes in is), the meals are on their own line
        if real then eatD = (nd > 0) and (num(f.itemsAvg) or num(f.items)) or num(f.items) or eatD end
        local row = rowOf("food", FA, FT, nd, num(f.stock), { label = "Food (all kinds)", kind = "foodall", eatD = eatD })
        row.group = "food"
        row.meals = { avg = num(f.avg), today = num(f.today) or 0 }
        if real then
            -- the row counts pieces (what comes in, the stock, the bar), so its name says so, as water's says litres
            row.meals, row.kcal, row.label = real.meals, real, "All food (pieces)"
            row.cans = num(f.cansShut)   -- sealed cans nobody can open: not in the figure (76's cansShut, 2 Dec 2026)
            if row.state ~= "up" then
                local days = real.days
                if days and days <= CFG.SHORT_DAYS then row.state, row.days = "short", days
                elseif row.state == "short" or row.state == "down" then row.state, row.days = "down", days
                else row.days = nil end
            end
            row.tone = row.state and L.TONE[row.state] or "dim"
            row.alarm = row.state == "short" or (row.state == "down" and row.days ~= nil)
        end
        res.food = row
        res.free[#res.free + 1] = row
        res.byKey.food = row
    end
    -- each good that comes in free (gathered or scavenged); water is its own row, below
    for ft in pairs(keys) do
        local xa, xt = GA[ft], GT[ft]
        if ft ~= "?" and ft ~= "water" and (freeOf(xa) + freeOf(xt)) > 0 then
            local row = rowOf(ft, xa, xt, nd, stockOf(read, ft))
            if ft == "milk" then row.label = "Milk (litres)" end
            row.group = isFood[ft] and "food" or (isFuel(ft) and "fuel" or "good")
            res.free[#res.free + 1] = row
            res.byKey[ft] = row
        end
    end
    res.water = L.waterRow(econ.water, GA.water, GT.water, nd)
    if res.water then res.byKey.water = res.water end
    sortBy(res.free, function(a, b)
        local ra, rb = rankOf(a), rankOf(b)
        if ra ~= rb then return ra < rb end
        local fa, fb = a.inD + a.outD, b.inD + b.outD
        if fa ~= fb then return fa > fb end
        return tostring(a.label) < tostring(b.label)
    end)
    -- what the benches make, from what
    for ft in pairs(keys) do
        local xa, xt = GA[ft], GT[ft]
        local madeA, madeT = xa and sumT(xa.made) or 0, xt and sumT(xt.made) or 0
        if ft ~= "?" and madeA + madeT > 0 then
            local row = res.byKey[ft] or rowOf(ft, xa, xt, nd, stockOf(read, ft))
            local b = { key = ft, ft = ft, label = row.label, row = row, kind = "bench", stock = row.stock }
            b.madeD = (nd > 0) and (madeA / nd) or madeT
            b.madeT = madeT
            local oa, ot = OA[ft], OT[ft]
            local ins, ia, it = {}, (oa and oa.i) or {}, (ot and ot.i) or {}
            local seen = {}
            for k in pairs(ia) do seen[k] = true end
            for k in pairs(it) do seen[k] = true end
            for k in pairs(seen) do
                local v = (nd > 0) and ((num(ia[k]) or 0) / nd) or (num(it[k]) or 0)
                if v > 0 then ins[#ins + 1] = { ft = k, label = L.label(k), v = v } end
            end
            sortBy(ins, function(p, q) if p.v ~= q.v then return p.v > q.v end return p.label < q.label end)
            b.inputs = ins
            local sts, trades = {}, {}
            for st in pairs((xa and xa.made) or {}) do sts[st] = true end
            for st in pairs((xt and xt.made) or {}) do sts[st] = true end
            for st in pairs(sts) do trades[#trades + 1] = st end
            sortBy(trades, function(p, q) return p < q end)
            b.trades = trades
            -- the worst of its materials that runs down, else its own state
            local worst = nil
            for _, i in ipairs(ins) do
                local xr = res.byKey[i.ft] or rowOf(i.ft, GA[i.ft], GT[i.ft], nd, stockOf(read, i.ft))
                if xr.alarm and (xr.state == "short" or not (worst and worst.state == "short")) then
                    if not worst or (xr.days or math.huge) < (worst.days or math.huge) or xr.state == "short" then
                        worst = { ft = i.ft, label = i.label, state = xr.state, days = xr.days }
                    end
                end
            end
            -- its state is its own (planks building up stay "building up"); the material that runs down is its own
            -- line under the row, and it puts the row first with a stripe in that material's colour
            b.worst = worst
            b.state, b.days = row.state, row.days
            b.tone = L.TONE[b.state or ""] or "dim"
            b.alarm = (worst ~= nil) or row.alarm or false
            b.alarmTone = worst and L.TONE[worst.state] or b.tone
            res.bench[#res.bench + 1] = b
            res.byKey[ft] = res.byKey[ft] or row
        end
    end
    sortBy(res.bench, function(a, b)
        local aa, ba = a.alarm and true or false, b.alarm and true or false
        if aa ~= ba then return aa end
        if a.madeD ~= b.madeD then return a.madeD > b.madeD end
        return tostring(a.label) < tostring(b.label)
    end)
    -- chains that stopped, with their reason and button (76's chain rows)
    for _, r in ipairs(type(data.chainRows) == "table" and data.chainRows or {}) do
        if type(r) == "table" and r.slow and type(r.nodes) == "table" and r.nodes[r.slow] then
            res.stopped[#res.stopped + 1] = { label = r.label, step = r.nodes[r.slow].label, why = r.why, fix = r.fix, row = r,
                state = "stopped", tone = "bad" }
        end
    end
    return res
end

-- the COMES IN FREE rows to show: alarming rows always, then the rest up to ROWS; the others folded into one line
function L.fold(rows, all)
    rows = rows or {}
    if all or #rows <= CFG.ROWS then return rows, nil end
    -- always kept: food as a whole and every alarming row; the rest of the room goes to the biggest flows, so a
    -- sweet scavenged once folds before the logs do; the list keeps its order
    local function always(r) return r.alarm or r.kind == "foodall" end
    local n, cand = 0, {}
    for _, r in ipairs(rows) do
        if always(r) then n = n + 1 else cand[#cand + 1] = r end
    end
    sortBy(cand, function(a, b) return ((a.inD or 0) + (a.outD or 0)) > ((b.inD or 0) + (b.outD or 0)) end)
    local pick = {}
    for i = 1, math.max(0, CFG.ROWS - 1 - n) do if cand[i] then pick[cand[i]] = true end end
    local keep, rest = {}, {}
    for _, r in ipairs(rows) do
        if always(r) or pick[r] then keep[#keep + 1] = r else rest[#rest + 1] = r end
    end
    if #rest == 0 then return keep, nil end
    local up, steady = 0, 0
    for _, r in ipairs(rest) do if r.state == "up" then up = up + 1 else steady = steady + 1 end end
    local w = (steady == 0) and "all building up" or ((up == 0) and "all steady" or "all building up or steady")
    return keep, { n = #rest, words = "and " .. #rest .. " more, " .. w, rows = rest }
end

-- ---------- 5. the daily stock snapshot and "You / other" ----------
local function dayNet(ed, key, k, isFood)
    local r = ed.days[tostring(k)]
    if type(r) ~= "table" then return 0 end
    local function good(ft) return (key == "food") and (isFood and isFood[ft]) or ft == key end
    local n = 0
    for _, per in pairs(type(r.got) == "table" and r.got or {}) do
        if type(per) == "table" then for ft, v in pairs(per) do if good(ft) then n = n + (num(v) or 0) end end end
    end
    for _, per in pairs(type(r.made) == "table" and r.made or {}) do
        if type(per) == "table" then for ft, v in pairs(per) do if good(ft) then n = n + (num(v) or 0) end end end
    end
    for ft, v in pairs(type(r.used) == "table" and r.used or {}) do if good(ft) then n = n - (num(v) or 0) end end
    for ft, v in pairs(type(r.ate) == "table" and r.ate or {}) do
        if good(ft) or (key == "food" and ft == "?") then n = n - (num(v) or 0) end
    end
    return n
end
L._dayNet = dayNet

-- once a day (the first hour seen): each good the books name, busiest first, and the food the crew eat
function L.snapshot(t)
    if mp() then return false end
    t = t or today()
    local d, e = L.state(), E()
    local ed = isFn(e, "state") and e.state() or nil
    if not (d and t and type(ed) == "table" and type(ed.days) == "table") then return false end
    local k = tostring(t)
    if type(d.snap[k]) == "table" then return false end
    local read, src = stockReader()
    local flow, eaten, todayTypes = {}, {}, {}
    for dk = t - CFG.DAYS, t do
        local r = ed.days[tostring(dk)]
        if type(r) == "table" then
            for _, per in pairs(type(r.got) == "table" and r.got or {}) do
                if type(per) == "table" then for ft, v in pairs(per) do
                    bump(flow, ft, num(v) or 0); if dk == t then todayTypes[ft] = true end
                end end
            end
            for _, per in pairs(type(r.made) == "table" and r.made or {}) do
                if type(per) == "table" then for ft, v in pairs(per) do
                    bump(flow, ft, num(v) or 0); if dk == t then todayTypes[ft] = true end
                end end
            end
            for ft, v in pairs(type(r.used) == "table" and r.used or {}) do
                bump(flow, ft, num(v) or 0); if dk == t then todayTypes[ft] = true end
            end
            for ft, v in pairs(type(r.ate) == "table" and r.ate or {}) do
                bump(flow, ft, num(v) or 0)
                if ft == "?" or (num(v) or 0) > 0 then eaten[ft] = true end
                if dk == t then todayTypes[ft] = true end
            end
        end
    end
    -- snapshot only needs the food membership of goods already in this small flow set. Building the complete window
    -- model here repeated all seven days of aggregation and every row/detail calculation on the hourly hook (78 ms in
    -- the last real session).
    local isFood = {}
    for ft in pairs(todayTypes) do
        isFood[ft] = eaten[ft] == true or (ft ~= "water" and ft ~= "milk" and scriptFood(ft))
    end
    local list = {}
    for ft, v in pairs(flow) do if stockOf(read, ft) then list[#list + 1] = { ft = ft, v = v } end end
    sortBy(list, function(a, b) if a.v ~= b.v then return a.v > b.v end return a.ft < b.ft end)
    local s = { at = worldHours(), src = src, n = {}, b = {} }
    for i = 1, math.min(#list, CFG.SNAP_GOODS) do
        local ft = list[i].ft
        s.n[ft] = stockOf(read, ft)
        s.b[ft] = dayNet(ed, ft, t)
    end
    local food = nil
    if isFn(e, "foodStock") then pcall(function() food = num(e.foodStock(false)) end) end
    if food then
        s.n.food = food
        s.b.food = dayNet(ed, "food", t, isFood)
        s.foodSrc = true
    end
    d.snap[k] = s
    return true
end

-- what came in (+) or went (-) a day that nobody booked: the change in stock since the oldest snapshot in the window,
-- minus what was booked in and out since; nil before half a day of it is counted, or with no snapshot of this good
function L.other(key, stockNow, isFood)
    stockNow = num(stockNow)
    if not stockNow then return nil end
    local d, e = L.state(), E()
    local ed = isFn(e, "state") and e.state() or nil
    local t = today()
    if not (d and t and type(ed) == "table" and type(ed.days) == "table") then return nil end
    local snap, sk = nil, nil
    for k = t - CFG.DAYS, t do
        local s = d.snap[tostring(k)]
        if type(s) == "table" and type(s.n) == "table" and num(s.n[key]) and num(s.at) then snap, sk = s, k; break end
    end
    if not snap then return nil end
    if key ~= "food" then
        local _, src = stockReader()
        if src ~= snap.src then return nil end
    end
    local now = worldHours()
    local span = now and ((now - snap.at) / 24) or 0
    if span < 0.5 then return nil end
    local booked = -(num(snap.b[key]) or 0)
    for k = sk, t do booked = booked + dayNet(ed, key, k, isFood) end
    return ((stockNow - snap.n[key]) - booked) / span, span
end

-- ---------- 6. a good's detail ----------
-- a bench member's standing order lines (76's planRows), each with the goods its materials take (75's lineInputs)
function L.keepRows(uid)
    local e, W = E(), Wk()
    if not isFn(e, "planRows") then return {} end
    local ok, rows = pcall(e.planRows, uid)
    if not ok or type(rows) ~= "table" then return {} end
    for _, l in ipairs(rows) do
        if type(l) == "table" and isFn(W, "lineInputs") then
            local ok2, res = pcall(W.lineInputs, l.name)
            if ok2 and type(res) == "table" then
                l.inputs = {}
                for _, it in ipairs(res) do if type(it) == "table" and type(it.item) == "string" then l.inputs[it.item] = true end end
            end
        end
    end
    return rows
end

local function firstName(s)
    s = tostring(s or "")
    return s:match("^(%S+)") or s
end

-- who did it: members whose job (or trade) matches and who booked this good in the window; all of that job if none did
local function whoOf(data, match, ft, t)
    local e = E()
    local ed = isFn(e, "state") and e.state() or nil
    local who = (type(ed) == "table" and type(ed.who) == "table") and ed.who or {}
    local all, did = {}, {}
    for _, r in ipairs(type(data.rows) == "table" and data.rows or {}) do
        if type(r) == "table" and match(r) then
            all[#all + 1] = firstName(r.name)
            local per = who[tostring(r.uid)]
            local n = 0
            if type(per) == "table" and ft and t then
                for k = t - CFG.DAYS, t do
                    local dd = per[tostring(k)]
                    if type(dd) == "table" then n = n + (num(dd[ft]) or 0) end
                end
            end
            if n > 0 then did[#did + 1] = firstName(r.name) end
        end
    end
    return (#did > 0) and did or all
end

-- the detail of one good: COMES IN by job (with who), You / other, GOES OUT (eaten, drunk, each trade and what it
-- made, used at benches), its keep lines and what to add when it runs down. keeps: the planRows reader (76's), so the
-- tests can hand one in
function L.detail(model, key, data, keeps)
    model, data = model or {}, data or {}
    local row = (model.byKey or {})[key]
    if not row then return nil end
    local t = model.today
    local det = { key = key, label = row.label, stock = row.stock, state = row.state, days = row.days, net = row.net,
                  tone = row.tone, inD = row.inD, outD = row.outD, ins = {}, outs = {}, keeps = {}, row = row }
    local isFood = model.isFood or {}
    for _, s in ipairs(row.src or {}) do
        local names = {}
        if s.kind == "job" then
            names = whoOf(data, function(r) return r.jobKey == s.key end, key ~= "food" and key or nil, t)
        else
            names = whoOf(data, function(r) return r.st == s.key end, key ~= "food" and key or nil, t)
        end
        det.ins[#det.ins + 1] = { label = s.label, names = names, v = s.v }
    end
    local other, span = L.other(key, row.stock, isFood)
    det.other, det.otherSpan = other, span
    for _, p in ipairs(row.parts or {}) do
        if p.key == "eaten" then det.outs[#det.outs + 1] = { label = "Eaten", v = p.v }
        elseif p.key == "drunk" then det.outs[#det.outs + 1] = { label = "Drunk", v = p.v }
        elseif p.st then
            -- the trade and what it made with it: "Carpentry -> planks"
            local to = {}
            for _, G in ipairs({ model.GA or {}, model.GT or {} }) do
                local x = (key == "food") and nil or G[key]
                for out in pairs((x and x.benchTo[p.st]) or {}) do to[out] = true end
            end
            local outs = {}
            for out in pairs(to) do outs[#outs + 1] = string.lower(L.label(out)) end
            sortBy(outs, function(a, b) return a < b end)
            local lab = string.upper(p.label:sub(1, 1)) .. p.label:sub(2) .. ((#outs > 0) and (" -> " .. table.concat(outs, ", ")) or "")
            det.outs[#det.outs + 1] = { label = lab, v = p.v,
                names = whoOf(data, function(r) return r.st == p.st end, nil, t) }
        elseif p.key == "used" then det.outs[#det.outs + 1] = { label = "Used at benches", v = p.v } end
    end
    -- the keep lines: the standing order lines that make this good, and those whose materials take it
    if type(keeps) == "function" then
        for _, r in ipairs(type(data.rows) == "table" and data.rows or {}) do
            if type(r) == "table" and r.bench and r.uid ~= nil then
                local ok, lines = pcall(keeps, r.uid)
                for _, l in ipairs((ok and type(lines) == "table") and lines or {}) do
                    if type(l) == "table" and l.out and (l.out == key or (l.inputs and l.inputs[key])) and (num(l.target) or 0) > 0 then
                        local have = num(l.have)
                        local word = tradeWord(r.st)
                        local s = L.label(l.out) .. " keep: " .. floor(l.target) .. (have and (", have " .. floor(have)) or "")
                        if have and have >= l.target then s = s .. " -> " .. word .. " pauses" end
                        if l.out ~= key then s = s .. "; it uses " .. string.lower(L.label(key)) end
                        det.keeps[#det.keeps + 1] = { text = s, uid = r.uid, index = l.index, who = firstName(r.name),
                            makes = l.out == key }
                    end
                end
            end
        end
    end
    -- running down and gathered by a job: which job to add more of
    if (row.state == "down" or row.state == "short") then
        local best = nil
        for _, s in ipairs(row.src or {}) do if s.kind == "job" and L.JOB_NOUN[s.key] then best = best or s.key end end
        if best then
            local noun = L.JOB_NOUN[best]
            det.short = "Short of " .. string.lower(row.label) .. "? Add " .. ((noun:find("^[aeiou]") and "an ") or "a ") .. noun .. "."
        end
    end
    return det
end

-- ---------- load ----------
L.install()
if not L._hooked and type(Events) == "table" then
    L._hooked = true
    pcall(function() Events.OnGameStart.Add(function() pcall(L.install) end) end)
    pcall(function() Events.EveryHours.Add(function()
        if mp() then return end
        pcall(L.install)
        local t = today()
        if t then pcall(L.snapshot, t); pcall(L.prune, t) end
    end) end)
end
