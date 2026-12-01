-- Empire QoL - Crew thirst, realistic (2 Dec 2026). The crew drink 2 litres of water a day, and a drink is what its
-- litres are worth.
-- King: "yes make water realistic", done the way realistic hunger was (84_CrewHunger; King: "Realistic, 2 a day").
--
-- NPC Crew 3.14.93.1, read in its source (nothing of it is edited; its functions are wrapped from here):
--   * thirst rises Needs.Rate.thirst = 2.0 a game hour x the sandbox NeedsRateMult x an affinity factor (1.0 down to 0.6
--     for a happy member) (shared/BanditsNPCNeeds.lua:34, :481-482); Update holds every need at 0 when NeedsRateMult is 0
--     (:395-413) and skips time without a body. Thirst rises in bed too (only fatigue stops).
--   * a member drinks at Needs.GetCritical() = 70 (40 while relaxing, shared/BanditsNPCRoutine.lua:685-695).
--     - at a water spot (Base's "bathroom" list: every water source of the base, a barrel, a sink, a well, a lake tile;
--       Base.lua:974, :1144) Routine.DrinkAt draws 1.2 l x thirst / 100 (Routine.lua:1847-1849: 0.84 l at 70) from a
--       barrel or a sink (useFluid, :1808; a barrel :1870), and NPC Crew then takes 100 off thirst
--       (shared/BanditsNPCPrograms.lua:5261), even when the barrel held less;
--     - from the bag (away from the base, or no spot) Routine.DrinkFromInventory sips DRINK_SIP = 0.5 l from the least full
--       bottle (Routine.lua:1517, :1702-1743) and NPC Crew takes 100 off too (Programs.lua:5155).
--   * NPC Crew's own litres for a thirst point: its drink at a source is 1.2 l at thirst 100 (Routine.lua:1847), 0.012 l a
--     point (its comment, Routine.lua:1756, reads vanilla's drink the same way: 0.1 thirst for 0.12 l).
--   So a member drank 48 points a day, about 0.6 l. Now, for King's recruited crew only (brain.recruited):
--   1. THE RISE. Needs.Update is wrapped: while it runs, Rate.thirst is set so the rise is DAY_PTS (166.7) points a game
--      day, 6.94 a game hour, whatever NeedsRateMult and the affinity factor are (both divided out), then put back. That
--      is 2 l a day (DAY_PTS x 0.012). NeedsRateMult 0 stays NPC Crew's "needs off".
--   2. A DRINK. At a source, DrinkAt already draws thirst x 0.012 l: the source is measured before and after, and NPC
--      Crew's "-100" after it (Needs.Reduce) becomes the litres in points (a barrel with 0.3 l left: 25 points, not 100).
--      A tap on running water, a well and a lake don't go down: there the litres NPC Crew asked for count.
--      From the bag: DrinkFromInventory runs with DRINK_SIP set to the litres still needed, bottle after bottle in NPC
--      Crew's own order (DrinkInInventory: the least full first), until the thirst is paid or the bag is dry (NPC Crew
--      leaves DRINK_FLOOR, 0.05 l, in a bottle); its "-100" becomes the litres drunk in points.
--      The water really leaves the barrel, the sink or the bottle: NPC Crew's own calls take it out.
--   3. NOTHING LEFT. NPC Crew's own rules, unchanged: an empty or dry source answers "empty" (MarkDeadWater for 120 s,
--      Routine.lua:25-46) and CleanWaterAt calls it "none" (Routine.lua:1605-1688), so nobody walks to it again; no spot
--      and a dry bag: the bark "I'm thirsty, but there's no clean water here and nothing to drink in my bag." and no walk
--      (Routine.lua:1117-1134). At thirst 100 nothing happens in NPC Crew ("needs in this mod have NO mechanical
--      consequence", Routine.lua:255-262); 75_CrewWork gives no work from 90 ("Too thirsty to work").
--   4. THE BOOKS. Every drink (any member) is booked in 76 in litres (noteDrank). How long the water lasts (M.days):
--      a tap on running water or a well = free and endless; else the clean water in the base's water spots (barrels) and
--      in water bottles in base storage (75_CrewWork's one storage read), over what the crew drink a day. A sink, toilet
--      or bath (the pipe flag) is left out: its leftover after the shutoff isn't counted, and when plumbed it reports
--      its barrel's water, which counts where that barrel is one of the base's spots.
--   Single player only (as 76 and 84_CrewHunger): in multiplayer the server moves the water and nothing here is installed.
-- The numbers are in this file only: 76 (the books, the Hands off water card), 78 and 81 (days away) read them from
-- here. Console, once a session: "[EmpireCrewThirst] realistic: 2 l a day, 6.94 a game hour, NeedsRateMult 1".

EmpireCrewThirst = EmpireCrewThirst or {}
local M = EmpireCrewThirst
local TAG = "[EmpireCrewThirst] "

M.DAY_LITRES = 2.0                      -- THE NUMBER: the water one crew member drinks a game day
M.L_PT = 0.012                          -- litres a thirst point: NPC Crew's drink, 1.2 l at 100 (Routine.lua:1847)
M.DAY_PTS = M.DAY_LITRES / M.L_PT       -- 166.7 thirst points a game day
M.HOUR = M.DAY_PTS / 24                 -- 6.94 points a game hour
M.CFG = {
    CREDIT_MS = 1000,   -- a drink's points wait this long for NPC Crew's Reduce right after it
    BOTTLES_MAX = 8,    -- bottles in one drink from the bag at most
    STOCK_MS = 5000,    -- the water stock is counted again at most this often (real time)
    ENDLESS = 10000,    -- NPC Crew's W.ENDLESS_CAP (Water.lua:2136): a tap on running water reports this (Water.lua:2240)
    TINY = 0.001,       -- litres below this are nothing
}
local CFG = M.CFG

local function isFn(t, k) return type(t) == "table" and type(t[k]) == "function" end
local function mpClient() local mp = false; pcall(function() mp = isClient() == true end); return mp end
local function nowMs() local t = 0; pcall(function() t = getTimestampMs() end); return tonumber(t) or 0 end
local function clamp(v, lo, hi) if v < lo then return lo end if v > hi then return hi end return v end
local function fmt2(v) v = tonumber(v) or 0; local r = math.floor(v * 100 + 0.5) / 100; if r == math.floor(r) then return tostring(math.floor(r)) end return tostring(r) end
local function brainOf(z) local b = nil; if z then pcall(function() b = BanditBrain.Get(z) end) end; return type(b) == "table" and b or nil end
local function NPC() return type(BanditsNPC) == "table" and BanditsNPC or nil end

-- ---------- the numbers ----------
-- NPC Crew's NeedsRateMult, read as its rateMult reads it (shared/BanditsNPCNeeds.lua:158): a world rule in its
-- OptStore, the live sandbox option, then SandboxVars; 0..5; kept a second (NPC Crew keeps it a second too)
function M.needsMult()
    local now = nowMs()
    if M._multAt and now >= M._multAt and now - M._multAt < 1000 then return M._mult end
    local B, v = NPC(), nil
    pcall(function()
        local st = B.OptStore and B.OptStore()
        if type(st) == "table" and type(st.NeedsRateMult) == "number" then v = st.NeedsRateMult end
    end)
    if v == nil then
        pcall(function()
            local opt = getSandboxOptions():getOptionByName("BanditsNPC.NeedsRateMult")
            if opt then v = tonumber(opt:getValue()) end
        end)
    end
    if v == nil and isFn(B, "Opt") then pcall(function() v = tonumber(B.Opt("NeedsRateMult", 1.0)) end) end
    if v == nil or v ~= v then v = 1.0 end
    M._mult, M._multAt = clamp(v, 0, 5), now
    return M._mult
end
function M.on() return M.needsMult() > 0 end
-- a game day's thirst rise of one member (0 when NPC Crew's needs are off), and the litres one member drinks a day
function M.dayRise() return M.on() and M.DAY_PTS or 0 end
function M.dayLitres() return M.on() and M.DAY_LITRES or 0 end
function M.points(litres) return (tonumber(litres) or 0) / M.L_PT end
function M.litres(points) return (tonumber(points) or 0) * M.L_PT end
-- NPC Crew's drink at a source for a thirst, in litres (Routine.lua:1847-1849: 1.2 l x thirst / 100, to 0.01 l, 0.1 at least)
function M.askL(thirst)
    local l = 1.2 * (clamp(tonumber(thirst) or 100, 0, 100) / 100)
    l = math.floor(l * 100 + 0.5) / 100
    if l < 0.1 then l = 0.1 end
    return l
end
-- NPC Crew's drink point (70; 40 while relaxing is per member)
local function drinkPoint()
    local N, at = (NPC() or {}).Needs, nil
    if isFn(N, "GetCritical") then pcall(function() at = tonumber(N.GetCritical()) end) end
    return at or (type(N) == "table" and tonumber(N.Critical)) or 70
end
-- King's crew (NPC Crew's own list: recruited, his), or nil when it can't be read
function M.crewCount()
    local Q = (NPC() or {}).Squad
    if not isFn(Q, "Collect") then return nil end
    local list = nil
    pcall(function() list = Q.Collect(nil) end)
    if type(list) ~= "table" then return nil end
    local n = 0
    for _, e in ipairs(list) do if type(e) == "table" then n = n + 1 end end
    return n
end
-- the model, for 76's window and books: { realistic, mult, on, rate (points a game hour), crit (drink point), litresDay,
-- dayPts, perDrink (litres at the drink point) }
function M.model()
    local mult = M.needsMult()
    local on = mult > 0
    local crit = drinkPoint()
    return { realistic = true, mult = mult, on = on, rate = on and M.HOUR or 0, crit = crit,
             litresDay = on and M.DAY_LITRES or 0, dayPts = on and M.DAY_PTS or 0, perDrink = M.litres(crit) }
end

-- the member's thirst now (0-100)
local function thirstOf(b)
    local N, n = (NPC() or {}).Needs, nil
    if isFn(N, "Get") then pcall(function() n = N.Get(b) end) end
    if type(n) ~= "table" then n = b.needs end
    return type(n) == "table" and clamp(tonumber(n.thirst) or 0, 0, 100) or 0
end
-- a member this file waters: King's recruited crew, NPC Crew's needs on
local function mine(b) return type(b) == "table" and b.recruited and M.needsMult() > 0 or false end

-- ---------- 1. the rise ----------
local function affinity(b)
    local A, f = (NPC() or {}).Affinity, 1
    if isFn(A, "NeedsFactor") then pcall(function() f = tonumber(A.NeedsFactor(b)) or 1 end) end
    if not (f and f > 0) then f = 1 end
    return f
end
function M.wrapUpdate(orig)
    return function(zombie, ...)
        local b = brainOf(zombie)
        local N = (NPC() or {}).Needs
        local R = type(N) == "table" and N.Rate or nil
        if not (type(R) == "table" and mine(b)) then return orig(zombie, ...) end
        local was = R.thirst
        R.thirst = M.HOUR / (M.needsMult() * affinity(b))
        local ok, r1, r2 = pcall(orig, zombie, ...)
        R.thirst = was
        if not ok then error(r1, 0) end
        return r1, r2
    end
end

-- ---------- 2. a drink ----------
local credit = {}   -- uid (or brain) -> { pts, at }: the points of the drink just taken, for NPC Crew's Reduce
local function creditKey(b) return (type(b.npcUid) == "string" and b.npcUid) or b end
local function setCredit(b, pts) credit[creditKey(b)] = { pts = pts, at = nowMs() } end
function M.wrapReduce(orig)
    return function(zombie, key, amount, ...)
        if key == "thirst" and amount == 100 then
            local b = brainOf(zombie)
            local c = b and credit[creditKey(b)]
            if c then
                credit[creditKey(b)] = nil
                local age = nowMs() - c.at
                if age >= 0 and age <= CFG.CREDIT_MS then amount = c.pts end
            end
        end
        return orig(zombie, key, amount, ...)
    end
end

-- the drink into 76's books, in litres (nil: a drink whose litres could not be read)
local function book(b, litres)
    local Ec = EmpireCrewEconomy
    if isFn(Ec, "noteDrank") then pcall(Ec.noteDrank, b, nil, litres) end
end
-- NPC Crew's call with 76's own drink count held back: this file books the drink, once, in litres
local function quiet(orig, ...)
    M._busy = (M._busy or 0) + 1
    local ok, r1, r2, r3 = pcall(orig, ...)
    M._busy = M._busy - 1
    if M._busy <= 0 then M._busy = nil end
    if not ok then error(r1, 0) end
    return r1, r2, r3
end

-- (every engine call here is in 42.22's jar: GameEntity.getFluidContainer, FluidContainer.getAmount, IsoObject.getFluidAmount,
-- IsoObject.getProperties, PropertyContainer.has(IsoFlagType); a nil is checked before it is called on, since Kahlua
-- prints a stack trace even for an error pcall catches)
local function bottleL(it)
    local a = nil
    pcall(function()
        local fc = it and it:getFluidContainer()
        if fc then a = tonumber(fc:getAmount()) end
    end)
    return a
end
-- the bag: one call is one drink; for King's crew, the litres the thirst needs, bottle after bottle
function M.wrapDrinkBag(orig)
    return function(zombie, ...)
        local b = brainOf(zombie)
        local R = (NPC() or {}).Routine
        if not (b and isFn(R, "DrinkInInventory")) then return orig(zombie, ...) end
        local own = mine(b)
        local need = own and M.litres(thirstOf(b)) or 0
        local was = R.DRINK_SIP
        local got, name, n, known = 0, nil, 0, true
        local x1, x2 = ...   -- NPC Crew calls it with the zombie only (Programs.lua:5153)
        local ok, err = pcall(function()
            while n < CFG.BOTTLES_MAX do
                local it = nil
                pcall(function() it = R.DrinkInInventory(zombie) end)
                if not it then break end
                local before = bottleL(it)
                if own then R.DRINK_SIP = math.max(need - got, 0.01) end
                local nm = quiet(orig, zombie, x1, x2)
                R.DRINK_SIP = was
                if not nm then break end
                name, n = name or nm, n + 1
                local after = bottleL(it)
                local d = (before and after) and (before - after) or nil
                if not (d and d > 0) then known = false; break end
                got = got + d
                if not own or got >= need - CFG.TINY then break end
            end
        end)
        R.DRINK_SIP = was
        if not ok then error(err, 0) end
        if name then
            book(b, known and got or nil)
            if own and known then setCredit(b, M.points(got)) end
        end
        return name
    end
end

-- the source DrinkAt drinks from: the first water object on the square, as DrinkAt picks it (Routine.lua:1834-1843)
local function srcOf(square)
    local P = ((NPC() or {}).Base or {}).P
    if not (square and isFn(P, "water")) then return nil end
    local src = nil
    pcall(function()
        local objs = square:getObjects()
        for i = 0, objs:size() - 1 do
            local o = objs:get(i)
            if P.water(o) then src = o; break end
        end
    end)
    return src
end
-- the litres a source holds now (a vessel: its container; a fixture: getFluidAmount), or nil
local function levelOf(o)
    local W = (NPC() or {}).Water
    local a = nil
    pcall(function()
        if isFn(W, "IsVessel") and W.IsVessel(o) then
            local fc = o:getFluidContainer()
            if fc then a = tonumber(fc:getAmount()) end
        else a = tonumber(o:getFluidAmount()) end
    end)
    return a
end
-- a source: the litres that left it; one that does not go down (a running tap, a well, a lake) gives what was asked
function M.wrapDrinkAt(orig)
    return function(zombie, square, thirst, ...)
        local b = brainOf(zombie)
        local src = srcOf(square)
        local before = src and levelOf(src) or nil
        local r1, r2, r3 = quiet(orig, zombie, square, thirst, ...)
        if r1 ~= false then
            local ask = M.askL(thirst)
            local after = src and levelOf(src) or nil
            local d = (before and after) and (before - after) or nil
            local l = (d and d > CFG.TINY) and math.min(d, ask) or ask
            book(b, l)
            if mine(b) then setCredit(b, M.points(l)) end
        end
        return r1, r2, r3
    end
end

-- ---------- 3. the water the base holds ----------
-- the clean drinking water in an item (NPC Crew's own test, Routine.lua:1558-1572: Water or CarbonatedWater, clean by
-- Routine.FluidClean), litres; 0 for an item of a type that holds no fluid (known after its first piece: a table read).
-- 75_CrewWork's storage read calls this for every item (its e.water per type)
local FLUIDT = {}   -- full type -> has a fluid container
function M.itemLitres(it, ft)
    if ft and FLUIDT[ft] == false then return 0 end
    local fc = nil
    pcall(function() fc = it:getFluidContainer() end)
    if ft then FLUIDT[ft] = fc ~= nil end
    if not fc then return 0 end
    local l = 0
    pcall(function()
        local a = tonumber(fc:getAmount()) or 0
        if a <= 0 then return end
        local pf = fc:getPrimaryFluid()
        local t = pf and pf:getFluidTypeString()
        if t ~= "Water" and t ~= "CarbonatedWater" then return end
        local R = (NPC() or {}).Routine
        if isFn(R, "FluidClean") and not R.FluidClean(fc) then return end
        l = a
    end)
    return l
end
-- one water spot of the base: "endless" (a tap on running water, a well), "stored" and its litres (a barrel, any other
-- vessel), or nil (not clean, dry, a sink, toilet or bath off the running water: the pipe flag)
function M.spotWater(s)
    local R, W = (NPC() or {}).Routine, (NPC() or {}).Water
    if type(s) ~= "table" then return nil end
    if isFn(R, "CleanWaterAt") then
        local clean = false
        pcall(function() clean = R.CleanWaterAt(s) == true end)
        if not clean then return nil end
    end
    local o = nil
    pcall(function() o = srcOf(getCell():getGridSquare(s.x, s.y, s.z or 0)) end)
    if not o then return nil end
    local vessel = false
    if isFn(W, "IsVessel") then pcall(function() vessel = W.IsVessel(o) == true end) end
    local a = levelOf(o)
    if vessel then
        local well = false
        if isFn(W, "IsEndless") then pcall(function() well = W.IsEndless(o) == true end) end
        if well then return "endless", nil, "well" end
        if a and a > CFG.TINY then return "stored", a end
        return nil
    end
    if a and a >= CFG.ENDLESS then return "endless", nil, "taps" end
    -- a sink plumbed to a barrel reports the barrel's level (Water.lua:2238-2241): that water is the barrel's. Off the
    -- running water a sink reports its leftover (Routine.lua:1774-1777); the two can't be told apart from here, so
    -- neither is counted (the safe side: the card says fewer days, never more)
    local piped = false
    pcall(function()
        local pr = o:getProperties()
        if pr and IsoFlagType and IsoFlagType.waterPiped then piped = pr:has(IsoFlagType.waterPiped) == true end
    end)
    if piped then return nil end
    if a and a > CFG.TINY then return "stored", a end
    return nil
end
-- the crew bases' last storage reads (75_CrewWork), or nil
local function reads()
    local Wk = EmpireCrewWork
    if not isFn(Wk, "storeList") then return nil end
    local list = nil
    pcall(function() list = Wk.storeList() end)
    return type(list) == "table" and list or nil
end
-- NPC Crew's water spots of a base, as last scanned (SpotsCached: never a scan), or nil
local function spotsOf(site)
    local Bs = (NPC() or {}).Base
    if not (site and isFn(Bs, "SpotsCached")) then return nil end
    local s = nil
    pcall(function() s = Bs.SpotsCached(site) end)
    return (type(s) == "table" and type(s.bathroom) == "table") and s.bathroom or nil
end
-- the water the crew bases hold: { litres, spotsL, bottlesL, endless, endlessWhat ("taps" / "well"), read }; read is
-- false until 75 has read a base's storage. Kept STOCK_MS.
function M.stock(fresh)
    local now = nowMs()
    if not fresh and M._st and M._stAt and now >= M._stAt and now - M._stAt < CFG.STOCK_MS then return M._st end
    local st = { litres = 0, spotsL = 0, bottlesL = 0, endless = false, endlessWhat = nil, read = false }
    for _, bc in ipairs(reads() or {}) do
        if type(bc) == "table" then
            if bc.water == true and type(bc.byType) == "table" then
                st.read = true
                for _, e in pairs(bc.byType) do
                    if type(e) == "table" then st.bottlesL = st.bottlesL + (tonumber(e.water) or 0) end
                end
            end
            for _, s in ipairs(spotsOf(bc.site) or {}) do
                local kind, l, what = M.spotWater(s)
                if kind == "endless" then
                    st.endless = true
                    if what == "taps" or not st.endlessWhat then st.endlessWhat = what end
                elseif kind == "stored" then st.spotsL = st.spotsL + (tonumber(l) or 0) end
            end
        end
    end
    st.litres = st.spotsL + st.bottlesL
    M._st, M._stAt = st, now
    return st
end
-- how long the water lasts the whole crew: { days, litres, needL (the crew's litres a day), crew, endless, endlessWhat,
-- read }. days is nil when the water is endless, storage isn't read or nobody drinks.
function M.days(fresh)
    local crew = M.crewCount()
    local st = M.stock(fresh)
    local need = (tonumber(crew) or 0) * M.dayLitres()
    return { days = (st.read and not st.endless and need > 0) and (st.litres / need) or nil, litres = st.litres,
             needL = need, crew = crew, endless = st.endless, endlessWhat = st.endlessWhat, read = st.read }
end

-- ---------- load ----------
-- wraps each NPC Crew call once (a second load finds its own wrapper); the names hooked and the names missing
function M.installHooks()
    local B = NPC()
    local hooked, missing = {}, {}
    if mpClient() or not B then return hooked, { "NPC Crew" } end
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
    wrap(B.Needs, "Needs", "Update", M.wrapUpdate)
    wrap(B.Needs, "Needs", "Reduce", M.wrapReduce)
    wrap(B.Routine, "Routine", "DrinkFromInventory", M.wrapDrinkBag)
    wrap(B.Routine, "Routine", "DrinkAt", M.wrapDrinkAt)
    return hooked, missing
end

-- the session's one console line
function M.line(missing)
    local m = M.needsMult()
    local s = TAG .. "realistic: " .. fmt2(M.DAY_LITRES) .. " l a day, "
        .. ((m > 0) and (fmt2(M.HOUR) .. " a game hour, NeedsRateMult " .. fmt2(m))
            or "NeedsRateMult 0: NPC Crew's needs are off, the crew never get thirsty")
    if type(missing) == "table" and #missing > 0 then s = s .. " -- not found: " .. table.concat(missing, ", ") end
    return s
end

local _, missing = M.installHooks()
M.missing = missing
if not M._said then
    local function say()
        if M._said then return end
        M._said = true
        M._multAt = nil
        print(M.line(M.missing))
    end
    local added = false
    pcall(function() if Events and Events.OnGameStart then Events.OnGameStart.Add(say); added = true end end)
    if not added then say() end
end
