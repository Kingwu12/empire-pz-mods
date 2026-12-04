-- Empire QoL - Crew hunger, realistic (2 Dec 2026). The crew eat two meals a day, about 2,200 kcal, and a meal is
-- what its calories are worth, not one item.
-- King (asked how much the crew should eat): "Realistic, 2 a day"
--
-- NPC Crew 3.14.93.1, read in its source (nothing of it is edited; its functions are wrapped from here):
--   * hunger rises Needs.Rate.hunger = 1.2 a game hour x the sandbox NeedsRateMult x an affinity factor (1.0 down to 0.6
--     for a happy member) (shared/BanditsNPCNeeds.lua:34, :419-426, :481); Update holds every need at 0 when
--     NeedsRateMult is 0 (:395-413) and skips time without a body (BodySeen :220).
--   * a member eats at Needs.GetCritical() = 70 (40 while relaxing, shared/BanditsNPCRoutine.lua:685-690), and every
--     piece of food takes 100 off hunger, a crisp the same as a pot of stew (shared/BanditsNPCPrograms.lua:5047, :5129).
--     The eating routine goes on, a piece a pass, until hunger is at 5 or below (:4559).
--   * at hunger 100 nothing happens: "needs in this mod have NO mechanical consequence" (Routine.lua:255-262). The
--     profile says Hungry from 45 and Starving from 75 (ProfileData.lua:208); 75_CrewWork gives no work points from 90.
--   So with 1.2 an hour a member ate one item every 2.4 days. Now, for King's recruited crew only (brain.recruited):
--   1. THE RISE. Needs.Update is wrapped: while it runs, Rate.hunger is set so the rise is DAY_PTS (140) points a game day,
--      5.83 a game hour, whatever NeedsRateMult and the affinity factor are (both divided out), then put back. That is
--      two meals a day from the eat point (70) down to 0. NeedsRateMult 0 stays NPC Crew's "needs off".
--   2. A MEAL. Routine.EatFromInventory (the member's bag) and Routine.EatFromContainer (a food crate) are wrapped: one call is one
--      meal. The member's hunger in calories is hunger x DAY_KCAL / DAY_PTS (15.7 kcal a point). The member eats food after food in
--      NPC Crew's own order (FoodInInventory; for a crate the same candidates and FoodRules.EatsBefore order as
--      EatFromContainer) through NPC Crew's own call, until the calories cover the hunger. A food holding more than the member
--      still needs is eaten only in part, the vanilla way: Food.multiplyFoodValues(1 - part), the call vanilla's
--      ISAddBaitAction.lua:39 makes from Lua, which scales hunger, calories, carbohydrates, proteins and lipids
--      (NPC Crew's own reading of the B42 jar, BanditsNPCProduction.lua:3862); the rest stays where it was (a pot of
--      stew feeds several meals). Vanilla's crumb rule (ISEatFoodAction.lua:285): a rest worth less than 0.01 hunger is
--      eaten too. A part from the bag is written to the member's saved bag the way NPC Crew writes a bait portion
--      (Persistence.ConsumedUse field "h", then its snapshot). Needs.Reduce is wrapped: NPC Crew's "-100" after that
--      meal becomes the meal's calories in points (kcal x 140 / 2200).
--      Food with no calories: NPC Crew's own full meal (-100), as before; the meal ends with it.
--   3. NOTHING LEFT. A meal eats at most ITEMS_MAX pieces; when the food runs out mid-meal the hunger stays up, and NPC
--      Crew ends the routine itself (bag: nothing left, :5070; crate: see below), so nothing loops. A crate with no food
--      at all gave NPC Crew's old free 40 points a pass ("the old 40", Programs.lua:5106-5129): now it answers
--      "refused" (NPC Crew's own no-credit end, :5086-5094) and the spot counts as an empty food spot (IsDeadFood) until
--      food is in it again, so a hungry member doesn't walk to it every two minutes.
--   4. SEALED FOOD (2 Dec 2026). King: "they should be able to open cans with tools". NPC Crew locks every sealed can and
--      jar by default (FoodRules.IsMarked -> DefaultOff -> IsSealed; MayEat answers "sealed"), so a base full of tins fed
--      nobody while the books counted them. FoodRules.MayEat is wrapped: a "sealed" no becomes a yes when the piece can
--      be opened the vanilla 42.22 way (recipes_cannedFood.txt, recipes_jarring.txt): a jar (OpenJarOfFood) and a
--      pull-tab can (OpenCannedFood2: corned beef, sardines) by hand; any other can (OpenCannedFood, the unlabeled and
--      dented cans) with a can opener (tag base:canopener) or a sharp knife that isn't dull (tag base:sharpknife, the
--      ...WithKnifeOrSharpStoneFlake recipes) in the member's bag or in the crew base's storage (75_CrewWork's read). A
--      kind King locked himself in NPC Crew's food list ("marked") stays locked. NPC Crew itself leaves the empty can or
--      the jar and its lid (Routine giveBackLeftover, FoodRules.SealedLeftover). A sealed piece is always eaten whole.
--      76 counts sealed food only while it can be opened; with no opener its Economy line and Hands off say
--      "N cans: needs a can opener" (M.cansShut).
--   5. A MEAL BEFORE THE NEXT BATCH (2 Dec 2026, King: "npc are starving apparantly"; Luca sat at a bench all day,
--      hungry). NPC Crew never sends a bench worker to eat mid-batch (Routine.MidJob), and between batches it starts the
--      next one at once, so a meal had one tick to start in. Production.PickNext is wrapped: a member past the eat point
--      with food they may eat gets no new batch until they have eaten. A batch is never cut. See section 5 below.
--   6. STARVATION PRIORITY. NPC Crew normally considers fatigue before hunger. At hunger 85, hunger is tried first; an
--      existing non-food routine is replaced only when food is actually carried or Base.Resolve finds a food spot. The
--      current routine is left alone when no food exists, and a worker mid-batch keeps NPC Crew's MidJob protection.
--      Both MaybeStart and the saved NPCRoutine entry are covered, so an old fatigue task heals after an update too.
--   Single player only (as 76): in multiplayer the server eats (Storage.CrateUse) and nothing here is installed.
-- The numbers are in this file only: 76 (the books, the Hands off food card), 80 (Best jobs) and 81 (days away) read
-- them from here. Console, once a session: "[EmpireCrewHunger] realistic: 2 meals a day (2200 kcal), 5.83 a game hour,
-- NeedsRateMult 1". And at most once a game hour per member and kind (M.say): "meal: <name> ate <food> (<kcal>) from
-- <where>", "no meal: <name> at <x,y,z>: <why>", and "hungry: <name> hunger <n>, ...: <what the eat routine is doing>"
-- for a member 10 points past the eat point.

EmpireCrewHunger = EmpireCrewHunger or {}
local M = EmpireCrewHunger
local TAG = "[EmpireCrewHunger] "

M.DAY_KCAL = 2200                       -- THE NUMBER: what one crew member eats a game day
M.MEALS = 2                             -- ... in two meals
M.DAY_PTS = 140                         -- NPC Crew hunger points a game day: twice from its eat point (70) to 0
M.MEAL_KCAL = M.DAY_KCAL / M.MEALS      -- 1100
M.KCAL_PT = M.DAY_KCAL / M.DAY_PTS      -- 15.71 kcal a hunger point
M.HOUR = M.DAY_PTS / 24                 -- 5.83 points a game hour
M.CFG = {
    ITEMS_MAX = 40,     -- pieces of food in one meal at most (tiny pieces: the next pass eats on)
    CREDIT_MS = 1000,   -- a meal's points wait this long for NPC Crew's Reduce right after it
    EMPTY_MS = 5000,    -- an empty food spot is looked into again at most this often
    EMPTY_MAX = 64,     -- empty food spots remembered
    CRUMB = 0.01,       -- vanilla's crumb rule: a rest worth less hunger than this is eaten too
    OPEN_MS = 5000,     -- the answer "is there a can opener in the crew's storage" is kept this long
    HUNGRY_OVER = 10,   -- the "hungry:" console line: this many points past the eat point
    HOLD_PICKS = 3,     -- 5.: a bench worker past the eat point gets "workeat" from PickNext this many times at most
                        -- (NPC Crew asks every 12 s, Production.SCAN_MS): about half a minute free for NPC Crew to send them
    COOL_H = 1,         -- a hold that brought no meal (the food is out of reach): not again for that member for a game hour
    STARVE_FIRST = 85,  -- at this point hunger goes before fatigue/boredom/hygiene and may replace their routine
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
    if v == nil then pcall(function() v = tonumber(B.Opt("NeedsRateMult", 1.0)) end) end
    if v == nil or v ~= v then v = 1.0 end
    M._mult, M._multAt = clamp(v, 0, 5), now
    return M._mult
end
function M.on() return M.needsMult() > 0 end
-- a game day's hunger rise of one member (0 when NPC Crew's needs are off), and what one member eats a day
function M.dayRise() return M.on() and M.DAY_PTS or 0 end
function M.dayKcal() return M.on() and M.DAY_KCAL or 0 end
function M.meals(kcal) return (tonumber(kcal) or 0) / M.MEAL_KCAL end
function M.points(kcal) return (tonumber(kcal) or 0) / M.KCAL_PT end
-- the calories in a piece of food (what is left of it), or nil (none, or not readable)
function M.kcalOf(it)
    local k = nil
    if it then pcall(function() k = tonumber(it:getCalories()) end) end
    if k and k > 0 then return k end
    return nil
end
-- NPC Crew's eat point (70; 40 while relaxing is per member)
local function eatPoint()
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
-- the model, for 76's window and books: { realistic, mult, on, rate (points a game hour), crit (eat point), perDay (meals a
-- day each), every (days between meals), kcalDay, mealKcal, dayPts }
function M.model()
    local mult = M.needsMult()
    local on = mult > 0
    return { realistic = true, mult = mult, on = on, rate = on and M.HOUR or 0, crit = eatPoint(),
             perDay = on and M.MEALS or 0, every = on and (1 / M.MEALS) or nil, kcalDay = on and M.DAY_KCAL or 0,
             mealKcal = M.MEAL_KCAL, dayPts = on and M.DAY_PTS or 0 }
end

-- the member's hunger now (0-100)
local function hungerOf(b)
    local N, n = (NPC() or {}).Needs, nil
    if isFn(N, "Get") then pcall(function() n = N.Get(b) end) end
    if type(n) ~= "table" then n = b.needs end
    return type(n) == "table" and (tonumber(n.hunger) or 0) or 0
end
-- a member this file feeds: King's recruited crew, NPC Crew's needs on
local function mine(b) return type(b) == "table" and b.recruited and M.needsMult() > 0 or false end
local function nameOf(it) local s = nil; pcall(function() s = it:getName() end); return s or "?" end
local function ftOf(it) local s = nil; pcall(function() s = it:getFullType() end); return s end
local function who(b) return tostring(type(b) == "table" and (b.fullname or b.npcUid) or "?") end
local function xyz(x, y, z) return tostring(x) .. "," .. tostring(y) .. "," .. tostring(z or 0) end
local function sqWhere(sq) local s = "?"; pcall(function() s = xyz(sq:getX(), sq:getY(), sq:getZ()) end); return s end

-- ---------- the console: what each member ate, or why not ----------
-- one line per member and kind ("meal", "nomeal", "hungry") a game hour at most; the hour of each member's last meal
local SAID, LAST = {}, {}
local function worldHours() local h = nil; pcall(function() h = tonumber(getGameTime():getWorldAgeHours()) end); return h end
local function uidOf(b) return tostring(type(b) == "table" and (b.npcUid or b.fullname) or "?") end
function M.say(b, kind, text)
    local k = uidOf(b) .. "|" .. tostring(kind)
    local h = worldHours()
    h = h and math.floor(h) or nil
    if h ~= nil and SAID[k] == h then return false end
    SAID[k] = h
    print(TAG .. text)
    return true
end
M._lines = function() return SAID, LAST end

-- ---------- 4. sealed food: opened the vanilla way ----------
-- what opening a sealed kind takes: "hands" (a jar, a pull-tab can), "tool" (any other can), or nil (not sealed)
local NEEDS = {}
function M.openNeeds(ft)
    if type(ft) ~= "string" then return nil end
    local c = NEEDS[ft]
    if c ~= nil then return c or nil end
    local FR = (NPC() or {}).FoodRules
    local sealed = false
    if isFn(FR, "IsSealed") then pcall(function() sealed = FR.IsSealed(ft) == true end) end
    if not sealed then NEEDS[ft] = false; return nil end
    local extra = type(FR.SEALED_EXTRA) == "table" and FR.SEALED_EXTRA[ft] or nil
    local need = "tool"
    if extra == "Base.EmptyJar" then need = "hands"
    elseif not extra then
        local rec = nil
        pcall(function() local si = getScriptManager():FindItem(ft); rec = si and si:getOpeningRecipe() end)
        if rec == "OpenCannedFood2" or rec == "OpenJarOfFood" then need = "hands" end
    end
    NEEDS[ft] = need
    return need
end

local function tagged(it, name)
    local yes = false
    pcall(function() local t = ItemTag and ItemTag[name]; if t ~= nil then yes = it:hasTag(t) == true end end)
    return yes
end
-- does this piece open a can? a can opener, or a sharp knife that isn't dull; never a broken one
function M.isOpener(it)
    if not it then return false end
    local broken = false
    pcall(function() broken = it:isBroken() == true end)
    if broken then return false end
    if tagged(it, "CAN_OPENER") then return true end
    if tagged(it, "SHARP_KNIFE") then
        local dull = false
        pcall(function() dull = it:isDull() == true end)
        return not dull
    end
    local ft = ftOf(it)   -- without the tags (14_AutoNeeds does the same): the opener's type name
    return type(ft) == "string" and (ft:find("TinOpener", 1, true) ~= nil or ft:find("CanOpener", 1, true) ~= nil)
end

-- a can opener in the member's bag, or nil
function M.bagOpener(zombie)
    local found = nil
    pcall(function()
        local inv = zombie:getInventory()
        for _, name in ipairs({ "CAN_OPENER", "SHARP_KNIFE" }) do
            local t = ItemTag and ItemTag[name]
            local it = (t ~= nil) and inv:getFirstTagRecurse(t) or nil
            if it and M.isOpener(it) then found = it; return end
        end
        local items = inv:getItems()
        for i = 0, items:size() - 1 do
            local it = items:get(i)
            if M.isOpener(it) then found = it; return end
        end
    end)
    return found
end

-- a can opener in the crew bases' storage (75_CrewWork's reads, else the Empire base index): its full type, or nil.
-- Kept OPEN_MS.
local OPT = {}   -- full type -> "opener" | "knife" | false (what the type is, from a piece of it)
local function kindOf(ft, it)
    local k = OPT[ft]
    if k ~= nil then return k end
    if not it then return nil end
    k = false
    if tagged(it, "SHARP_KNIFE") and not tagged(it, "CAN_OPENER") then k = "knife"
    elseif M.isOpener(it) then k = "opener" end
    OPT[ft] = k
    return k
end
local OPEN = { at = nil, ft = nil }
function M.baseOpener()
    local now = nowMs()
    if OPEN.at and now >= OPEN.at and now - OPEN.at < CFG.OPEN_MS then return OPEN.ft end
    local found = nil
    local W = EmpireCrewWork
    local reads = nil
    if isFn(W, "storeList") then pcall(function() reads = W.storeList() end) end
    if type(reads) == "table" and #reads > 0 then
        for _, bc in ipairs(reads) do
            for ft, e in pairs(type(bc) == "table" and type(bc.byType) == "table" and bc.byType or {}) do
                local refs = type(e) == "table" and type(e.refs) == "table" and e.refs or {}
                local r1 = type(refs[1]) == "table" and refs[1].it or nil
                local k = kindOf(ft, r1)
                if k == "opener" and r1 and M.isOpener(r1) then found = ft
                elseif k == "knife" then   -- a dull knife opens nothing: a sharp piece of the kind
                    for _, r in ipairs(refs) do
                        if type(r) == "table" and r.it and M.isOpener(r.it) then found = ft; break end
                    end
                end
                if found then break end
            end
            if found then break end
        end
    else
        local C = EmpireBaseCache
        local idx = nil
        if isFn(C, "peek") then pcall(function() idx = C.peek() end) end
        for ft, rec in pairs(type(idx) == "table" and type(idx.byType) == "table" and idx.byType or {}) do
            local c = type(rec) == "table" and type(rec.containers) == "table" and rec.containers[1] or nil
            local it = nil
            if c then pcall(function() it = c:getFirstTypeRecurse(ft) end) end
            if kindOf(ft, it) and it and M.isOpener(it) then found = ft; break end
        end
    end
    OPEN.at, OPEN.ft = now, found
    return found
end
M._forgetOpener = function() OPEN.at, OPEN.ft = nil, nil; OPT = {}; NEEDS = {} end

-- may the crew open this sealed kind now? (zombie: the member asking, whose bag counts too)
local curZ = nil   -- the member an NPC Crew eat call is for, while it runs
function M.canOpen(ft, zombie)
    local need = M.openNeeds(ft)
    if need == nil then return false end
    if need == "hands" then return true end
    zombie = zombie or curZ
    if zombie and M.bagOpener(zombie) then return true end
    return M.baseOpener() ~= nil
end
function M.wrapMayEat(orig)
    return function(item, brain, noWait, ...)
        local ok, why, r3 = orig(item, brain, noWait, ...)
        if ok or why ~= "sealed" then return ok, why, r3 end
        if M.canOpen(ftOf(item)) then return true, "ok" end
        return ok, why, r3
    end
end
local function withZombie(zombie, fn, ...)
    local prev = curZ
    curZ = zombie
    local ok, r1, r2, r3 = pcall(fn, ...)
    curZ = prev
    if not ok then error(r1, 0) end
    return r1, r2, r3
end
function M.wrapFoodInInv(orig)
    return function(zombie, ...) return withZombie(zombie, orig, zombie, ...) end
end

-- the sealed food in the crew bases' storage nobody can open (no can opener or sharp knife there): { n = pieces,
-- kinds = number of kinds }, or nil (none, an opener is there, or nothing read). A kind King locked himself isn't counted.
function M.cansShut()
    if M.baseOpener() then return nil end
    local W = EmpireCrewWork
    local FR = (NPC() or {}).FoodRules
    if not (isFn(W, "storeList") and isFn(FR, "IsMarked")) then return nil end
    local key = nil
    if isFn(FR, "OwnerKey") then pcall(function() key = FR.OwnerKey() end) end
    local n, kinds, seen = 0, 0, {}
    local reads = {}
    pcall(function() reads = W.storeList() or {} end)
    for _, bc in ipairs(reads) do
        for ft, e in pairs(type(bc) == "table" and type(bc.byType) == "table" and bc.byType or {}) do
            if type(e) == "table" and e.food and M.openNeeds(ft) == "tool" then
                local byDefault = false
                pcall(function()
                    byDefault = FR.IsMarked(key, ft) == true and (not isFn(FR, "MarkedByDefault") or FR.MarkedByDefault(key, ft) == true)
                end)
                if byDefault then
                    n = n + (tonumber(e.items) or tonumber(e.n) or 0)
                    if not seen[ft] then seen[ft] = true; kinds = kinds + 1 end
                end
            end
        end
    end
    return (n > 0) and { n = n, kinds = kinds } or nil
end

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
        local was = R.hunger
        R.hunger = M.HOUR / (M.needsMult() * affinity(b))
        local ok, r1, r2 = pcall(orig, zombie, ...)
        R.hunger = was
        if not ok then error(r1, 0) end
        pcall(M.hungryLine, b)
        return r1, r2
    end
end

-- NPC Crew considers fatigue before hunger. That is sensible at ordinary levels, but a member already walking to a bed
-- can sit in that routine while hunger reaches 100. At STARVE_FIRST, hunger gets the first attempt. A current non-food
-- routine is replaced only when food is actually available (in the bag, or through NPC Crew's own Force/Resolve door);
-- otherwise the current routine is left intact. A worker mid-batch still keeps NPC Crew's own MidJob protection.
local function startHungerNow(zombie, b, R)
    local rt = type(b.routineTask) == "table" and b.routineTask or nil
    if not (rt and rt.need ~= "hunger") or rt.sleeping then return false end
    local item = nil
    if isFn(R, "FoodInInventory") then pcall(function() item = R.FoodInInventory(zombie) end) end
    if item then
        local x, y, z = 0, 0, 0
        pcall(function() x, y, z = math.floor(zombie:getX()), math.floor(zombie:getY()), math.floor(zombie:getZ()) end)
        b.routineTask = { need = "hunger", spotKey = "self", spot = { x = x, y = y, z = z } }
        b.routinePhase = nil
        b.program = { name = "NPCRoutine", stage = "Prepare" }
        if type(BanditBrain) == "table" and isFn(BanditBrain, "Update") then pcall(BanditBrain.Update, zombie, b) end
        return true
    end
    if isFn(R, "Force") then
        local ok, yes = pcall(R.Force, zombie, "hunger", "food")
        if ok and yes == true then return true end
    end
    return false
end

-- A routine already saved as fatigue/hygiene never calls MaybeStart again: NPCRoutine.Main consumes the saved task
-- directly. Check that one entry too so an old starvation state heals after this update. Main only runs when its task
-- queue is empty; after a successful switch the task is hunger, so this can resolve/sync at most once per episode.
function M.wrapRoutineMain(orig)
    return function(zombie, ...)
        local b = brainOf(zombie)
        local R = (NPC() or {}).Routine
        if mine(b) and type(R) == "table" and hungerOf(b) >= CFG.STARVE_FIRST and startHungerNow(zombie, b, R) then
            M.say(b, "priority", "meal first: " .. who(b) .. " reached hunger " .. math.floor(hungerOf(b) + 0.5)
                .. "; food takes priority over the other need routine")
        end
        return orig(zombie, ...)
    end
end

function M.wrapMaybeStart(orig)
    return function(zombie, ...)
        local b = brainOf(zombie)
        local R = (NPC() or {}).Routine
        if not (mine(b) and type(R) == "table" and hungerOf(b) >= CFG.STARVE_FIRST) then return orig(zombie, ...) end
        if startHungerNow(zombie, b, R) then
            M.say(b, "priority", "meal first: " .. who(b) .. " reached hunger " .. math.floor(hungerOf(b) + 0.5)
                .. "; food takes priority over the other need routine")
            return true
        end
        local list = type(R.NeedSpots) == "table" and R.NeedSpots or nil
        local hi = nil
        if list then
            for i = 1, #list do if type(list[i]) == "table" and list[i].need == "hunger" then hi = i; break end end
        end
        if not (hi and hi > 1) then return orig(zombie, ...) end
        local saved = {}
        for i = 1, #list do saved[i] = list[i] end
        local hunger = table.remove(list, hi)
        table.insert(list, 1, hunger)
        local ok, r1, r2, r3 = pcall(orig, zombie, ...)
        for i = #list, 1, -1 do list[i] = nil end
        for i = 1, #saved do list[i] = saved[i] end
        if not ok then error(r1, 0) end
        return r1, r2, r3
    end
end

-- "hungry:" a member HUNGRY_OVER points past the eat point, once a game hour: what NPC Crew's eat routine is doing
-- (King, 2 Dec 2026: some of the crew fed, some hungry; this says which and why, from the game itself)
function M.hungryLine(b)
    local h = hungerOf(b)
    local at = eatPoint()
    if h < at + CFG.HUNGRY_OVER then return false end
    local k = uidOf(b) .. "|hungry"
    local hr = worldHours()
    if hr and SAID[k] == math.floor(hr) then return false end
    local R = (NPC() or {}).Routine
    local rt = type(b.routineTask) == "table" and b.routineTask or nil
    local prog = type(b.program) == "table" and tostring(b.program.name) or "?"
    local doing
    if rt and rt.need == "hunger" then
        local sp = type(rt.spot) == "table" and xyz(rt.spot.x, rt.spot.y, rt.spot.z) or "?"
        doing = ((b.routinePhase == "at") and "eating at " or "on the way to food at ") .. sp
            .. ((rt.spotKey == "self") and " (own bag)" or "")
    elseif rt then
        doing = "busy with its " .. tostring(rt.need) .. " routine first"
    else
        local mid = false
        if isFn(R, "MidJob") then pcall(function() mid = R.MidJob(b) == true end) end
        doing = mid and ("no eat routine: mid-job (" .. prog .. "); NPC Crew eats between batches")
            or ("no eat routine (" .. prog .. "): no food spot it may use, or it can't reach one")
    end
    local last = LAST[uidOf(b)]
    local ago = (last and hr) and (math.floor(hr - last + 0.5) .. " h ago") or "none this session"
    return M.say(b, "hungry", "hungry: " .. who(b) .. " hunger " .. math.floor(h + 0.5) .. " (eats at " .. math.floor(at + 0.5)
        .. "), last meal " .. ago .. ": " .. doing)
end

-- ---------- 2. a meal ----------
-- what NPC Crew's eat call took out (Storage.TellServerRemoved, called for the eaten piece in both eat calls)
local cap = nil
function M.wrapRemoved(orig)
    return function(c, item, ...)
        local k = cap
        if k and item then
            local food = false
            pcall(function() food = instanceof(item, "Food") == true end)
            if food then
                k.n = k.n + 1
                local kc = M.kcalOf(item)
                if kc then k.kcal = k.kcal + kc else k.none = true end
                k.names[#k.names + 1] = nameOf(item)
                if not k.from then pcall(function() k.from = tostring(c:getType()) end) end
            end
        end
        return orig(c, item, ...)
    end
end
local function callEat(orig, ...)
    local k = { n = 0, kcal = 0, none = false, names = {} }
    local prev = cap
    cap = k
    local ok, r1, r2, r3 = pcall(orig, ...)
    cap = prev
    if not ok then error(r1, 0) end
    return k, r1, r2, r3
end

-- eat `need` kcal of a piece holding `kcal`, in place (the vanilla way); the kcal eaten, or nil: eat it whole (it holds
-- no more than the member needs, the rest would be a crumb, it is not food that fills, or the engine refused)
function M.eatPart(it, need, kcal)
    need, kcal = tonumber(need), tonumber(kcal)
    if not (it and need and kcal and need > 0 and kcal > need) then return nil end
    if M.openNeeds(ftOf(it)) then return nil end   -- a sealed can or jar: NPC Crew opens it and eats it whole (the empty can stays)
    local p = need / kcal
    local h = nil
    pcall(function() if instanceof(it, "Food") then h = tonumber(it:getHungChange()) end end)
    if not (h and h < 0) then return nil end
    if h * (1 - p) > -CFG.CRUMB then return nil end
    local ok = pcall(function() it:multiplyFoodValues(1 - p) end)
    if not ok then return nil end
    -- the piece must really be smaller now (its hunger value scaled), or it would feed every meal forever: eat it whole
    local h2 = nil
    pcall(function() h2 = tonumber(it:getHungChange()) end)
    if not (h2 and h2 > h + 1e-6) then return nil end
    return need
end

local credit = {}   -- uid (or brain) -> { pts, at }: the points of the meal just eaten, for NPC Crew's Reduce
local function creditKey(b) return (type(b.npcUid) == "string" and b.npcUid) or b end
local function setCredit(b, pts) credit[creditKey(b)] = { pts = pts, at = nowMs() } end
function M.wrapReduce(orig)
    return function(zombie, key, amount, ...)
        if key == "hunger" and amount == 100 then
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

local function book(b, it, kcal)   -- a part eaten: its calories into 76's books (no piece used up)
    local Ec = EmpireCrewEconomy
    if isFn(Ec, "noteAte") then pcall(Ec.noteAte, b, ftOf(it) or "?", nil, nil, kcal, true) end
end

-- the member's bag: a part stays in the bag; the saved bag follows (NPC Crew's bait-portion way, Fishing.lua:1550-1560)
local function partInBag(zombie, b, it, need, kcal)
    local B = NPC()
    local pr = nil
    pcall(function() pr = B.ItemPrint and B.ItemPrint(it) or nil end)
    local ate = M.eatPart(it, need, kcal)
    if not ate then return nil end
    local Pp, ft = B.Persistence, ftOf(it)
    local okU = false
    if isFn(Pp, "ConsumedUse") and ft then
        pcall(function() okU = Pp.ConsumedUse(zombie, ft, pr, tonumber(it:getHungChange()), "empire meal", "h") == true end)
    end
    if not okU and isFn(Pp, "RecordSoon") then pcall(Pp.RecordSoon, zombie, "empire meal") end
    book(b, it, ate)
    return ate
end

-- the "meal:" line (kcal nil: a food with no calories, NPC Crew's full meal)
local function mealLine(b, names, kcal, from)
    local hr = worldHours()
    if hr then LAST[uidOf(b)] = hr end
    local what = tostring(names[1] or "food")
    if #names > 1 then what = what .. " + " .. (#names - 1) .. " more" end
    M.say(b, "meal", "meal: " .. who(b) .. " ate " .. what .. " ("
        .. (kcal and (math.floor(kcal + 0.5) .. " kcal") or "a full meal") .. ") from " .. tostring(from))
end
local function addNames(to, k, what)
    if #k.names > 0 then for _, nm in ipairs(k.names) do to[#to + 1] = nm end
    elseif what then to[#to + 1] = tostring(what) end
end

function M.eatBag(orig, zombie, b, ...)
    local R = NPC().Routine
    local need = hungerOf(b) * M.KCAL_PT
    credit[creditKey(b)] = nil
    if need <= 0 or not isFn(R, "FoodInInventory") then return orig(zombie, ...) end
    local first, ate, full, n, names = nil, 0, false, 0, {}
    while n < CFG.ITEMS_MAX and ate < need - 0.5 do
        local it = nil
        pcall(function() it = R.FoodInInventory(zombie) end)
        if not it then break end
        local kc = M.kcalOf(it)
        local part = kc and partInBag(zombie, b, it, need - ate, kc) or nil
        if part then
            first, ate, n = first or nameOf(it), ate + part, n + 1
            names[#names + 1] = nameOf(it)
            break
        end
        local k, what = callEat(orig, zombie, ...)
        if what == nil then break end
        first, n = first or what, n + 1
        addNames(names, k, what)
        if k.none or (k.n == 0 and not kc) then full = true; break end
        ate = ate + ((k.n > 0) and k.kcal or kc)
    end
    if first then
        setCredit(b, full and 100 or M.points(ate))
        mealLine(b, names, (not full) and ate or nil, "own bag")
    else
        M.say(b, "nomeal", "no meal: " .. who(b) .. " (own bag): nothing left in the bag it may eat")
    end
    return first
end
function M.wrapEatBag(orig)
    return function(zombie, ...)
        local b = brainOf(zombie)
        if not mine(b) then return orig(zombie, ...) end
        return withZombie(zombie, M.eatBag, orig, zombie, b, ...)
    end
end

-- the piece NPC Crew's EatFromContainer takes next on this square (its candidates: every container of every object,
-- recursively, food it may eat (FoodRules.MayEat), it may take (Storage.MayEatFrom / MayTakeFrom); first by
-- FoodRules.EatsBefore, ties in container order), or nil
function M.crateNext(square, b)
    local B = NPC()
    if not (B and square) then return nil end
    local FR, St = B.FoodRules, B.Storage
    local best, bestD, ord = nil, nil, 0
    local function consider(it)
        ord = ord + 1
        local ok, rank = true, 0
        if isFn(FR, "MayEat") then
            local g, r = pcall(FR.MayEat, it, b)
            ok = g and r == true
            if ok and isFn(FR, "EatRank") then pcall(function() rank = tonumber(FR.EatRank(it)) or 0 end) end
        end
        if ok and isFn(St, "MayTakeFrom") then
            pcall(function()
                local c = it:getContainer()
                if c then
                    if isFn(St, "MayEatFrom") then ok = St.MayEatFrom(c, it) == true else ok = St.MayTakeFrom(c, it) == true end
                end
            end)
        end
        if not ok then return end
        local d = { rank = rank, val = 0, ord = ord }
        pcall(function() d.val = -(tonumber(it:getHungerChange()) or 0) end)
        if isFn(FR, "LeftDays") then pcall(function() d.left = FR.LeftDays(it) end) end
        local first = bestD == nil
        if not first then
            if isFn(FR, "EatsBefore") then pcall(function() first = FR.EatsBefore(d, bestD) == true end)
            else first = d.rank < bestD.rank end
        end
        if first then best, bestD = it, d end
    end
    local function collect(cont)
        if not cont then return end
        pcall(function()
            local list = ArrayList.new()
            cont:getAllEvalRecurse(function(x) return x.IsFood and x:IsFood() end, list)
            for i = 0, list:size() - 1 do consider(list:get(i)) end
        end)
    end
    pcall(function()
        local objs = square:getObjects()
        for i = 0, objs:size() - 1 do
            local o = objs:get(i)
            if B.MainContainer then collect(B.MainContainer(o)) end
            if B.ExtraContainers then B.ExtraContainers(o, function(c) collect(c) end) end
        end
    end)
    return best
end

-- empty food spots: "x,y,z" -> { at, food }
local EMPTY, emptyN = {}, 0
local function spotKey(x, y, z) return tostring(x) .. "," .. tostring(y) .. "," .. tostring(z or 0) end
local function noFoodAt(square)
    local Bs = (NPC() or {}).Base
    if not isFn(Bs, "FoodAt") then return false end
    local ok, fOk, fBlk, fAny = pcall(Bs.FoodAt, square)
    return ok and not fOk and not fBlk and not fAny
end
local function markEmpty(square)
    local k = nil
    pcall(function() k = spotKey(square:getX(), square:getY(), square:getZ()) end)
    if not k then return end
    if not EMPTY[k] then
        emptyN = emptyN + 1
        if emptyN > CFG.EMPTY_MAX then EMPTY, emptyN = {}, 1 end
    end
    EMPTY[k] = { at = nowMs(), food = false }
end
M._empty = function() return EMPTY end
function M.wrapDeadFood(orig)
    return function(spot, ...)
        if orig(spot, ...) then return true end
        if type(spot) ~= "table" or not spot.x then return false end
        local k = spotKey(spot.x, spot.y, spot.z)
        local e = EMPTY[k]
        if not e then return false end
        local now = nowMs()
        if not (now >= e.at and now - e.at < CFG.EMPTY_MS) then
            e.at = now
            local R = (NPC() or {}).Routine
            local fOk, fBlk, fAny = true, false, false
            if isFn(R, "FoodHere") then pcall(function() fOk, fBlk, fAny = R.FoodHere(spot) end) end
            e.food = (fOk or fBlk or fAny) and true or false
        end
        if e.food then EMPTY[k] = nil; emptyN = math.max(0, emptyN - 1); return false end
        return true
    end
end

-- why nothing was eaten at a food spot, in words (NPC Crew's Base.FoodAt: allowed food, blocked food, any food), or nil
local function whyNone(square)
    local Bs = (NPC() or {}).Base
    if not isFn(Bs, "FoodAt") then return nil end
    local ok, fOk, fBlk, fAny = pcall(Bs.FoodAt, square)
    if not ok or fOk then return nil end
    if fBlk then return "only food it may not eat there (locked in NPC Crew's food list, raw, spoiled, or a can with no can opener)" end
    if fAny then return "only food it may not take there" end
    return "no food there any more (the spot is skipped until food is back)"
end
local function contName(it) local s = nil; pcall(function() s = tostring(it:getContainer():getType()) end); return s end

function M.eatCrate(orig, square, zombie, b, ...)
    local need = hungerOf(b) * M.KCAL_PT
    credit[creditKey(b)] = nil
    if need <= 0 then return orig(square, zombie, ...) end
    local ate, full, n, any, names, from = 0, false, 0, false, {}, nil
    while n < CFG.ITEMS_MAX and ate < need - 0.5 do
        local it = M.crateNext(square, b)
        local kc = it and M.kcalOf(it) or nil
        local part = kc and M.eatPart(it, need - ate, kc) or nil
        if part then
            book(b, it, part)
            ate, n, any = ate + part, n + 1, true
            names[#names + 1] = nameOf(it) .. " (part)"
            from = from or contName(it)
            break
        end
        local k, r1, r2, r3 = callEat(orig, square, zombie, ...)
        if r1 ~= true then
            if any then break end
            -- nothing eaten at all: a crate with no food in it gets no free points (NPC Crew's old 40)
            if r1 == false and r2 == nil and noFoodAt(square) then
                markEmpty(square)
                M.say(b, "nomeal", "no meal: " .. who(b) .. " at " .. sqWhere(square) .. ": " .. tostring(whyNone(square)))
                return false, "refused"
            end
            if r1 == false and r2 == nil then
                local why = whyNone(square)
                if why then M.say(b, "nomeal", "no meal: " .. who(b) .. " at " .. sqWhere(square) .. ": " .. why) end
            end
            return r1, r2, r3
        end
        any, n = true, n + 1
        addNames(names, k, nil)
        from = from or k.from
        if k.none or (k.n == 0 and not kc) then full = true; break end
        ate = ate + ((k.n > 0) and k.kcal or kc)
    end
    setCredit(b, full and 100 or M.points(ate))
    mealLine(b, names, (not full) and ate or nil, "the " .. tostring(from or "box") .. " at " .. sqWhere(square))
    return true
end
function M.wrapEatCrate(orig)
    return function(square, zombie, ...)
        local b = brainOf(zombie)
        if not (square and mine(b)) then return orig(square, zombie, ...) end
        return withZombie(zombie, M.eatCrate, orig, square, zombie, b, ...)
    end
end

-- ---------- 5. a meal before the next batch (2 Dec 2026) ----------
-- A person finishes the batch in hand, then eats. NPC Crew sends a member to eat from Routine.MaybeStart, at the top of
-- every NPCWork tick (shared/BanditsNPCPrograms.lua:3177), but never mid-batch: Routine.MidJob says yes while
-- prodJob.finishHour is set or a finished batch is on its way to storage (shared/BanditsNPCRoutine.lua:523, :528), and
-- MaybeStart then returns false (:660). Once the batch is in, NPCWork asks Production.PickNext for the next line
-- (Programs.lua:3862; Production.lua:7063) and starts it at once (AutoStart, Programs.lua:3889): one tick for a meal.
-- Production.PickNext is wrapped (the outermost wrap: 75_CrewWork's gate loads first). A recruited member on NPCWork with
-- no batch in hand, at or past NPC Crew's eat point (Needs.GetCritical: the number MaybeStart compares, Routine.lua:685)
-- and with food they may eat (in their bag: Routine.FoodInInventory, NPC Crew's own pick; or in the crew's storage: 76's
-- foodKcal, the food the crew may eat) gets no line and the code "workeat". NPCWork writes it to prodPause and waits at
-- the bench (Programs.lua:3893), where MidJob is false, so MaybeStart on the next tick sends them to eat. Thirst the
-- same ("workdrink"): MaybeStart uses one point for every need (84_CrewThirst reads it as its drink point); water is
-- their bottle (Routine.DrinkInInventory) or 84_CrewThirst's stock (barrels, sinks, bottles in storage, taps, a well).
-- 84_CrewThirst's wraps are not touched. Hunger first, NPC Crew's NeedSpots order (Routine.lua:212).
-- Never stuck: no food (or water) they may use -> no hold, the batch starts; the Hands off food card and the "no meal:"
-- line say why. A hold gives HOLD_PICKS answers; if no meal came of it (the food is out of reach), the batch starts and
-- that member isn't held again for COOL_H game hours. 63_CrewAutoJobs asks PickNext too: "workeat" is no code it moves a
-- member for (BENCH_IDLE), and a member on another job is never held. Console: "hold: <name> ...", once a game hour.
local function thirstOf(b)
    local N, n = (NPC() or {}).Needs, nil
    if isFn(N, "Get") then pcall(function() n = N.Get(b) end) end
    if type(n) ~= "table" then n = b.needs end
    return type(n) == "table" and (tonumber(n.thirst) or 0) or 0
end
-- NPC Crew's drink point, as 84_CrewThirst reads it (its model().crit); the eat point without it (the same number)
local function drinkPoint()
    local Th, at = EmpireCrewThirst, nil
    if isFn(Th, "model") then pcall(function() at = tonumber(Th.model().crit) end) end
    return at or eatPoint()
end
-- food this member may eat: true + where ("bag", "storage", "unread": storage not read yet, the hold is short), or false
function M.foodFor(zombie)
    local R, it = (NPC() or {}).Routine, nil
    if zombie and isFn(R, "FoodInInventory") then pcall(function() it = R.FoodInInventory(zombie) end) end
    if it then return true, "bag" end
    local E, k = EmpireCrewEconomy, nil
    if isFn(E, "foodKcal") then pcall(function() k = E.foodKcal(false) end) end
    if k == nil then return true, "unread" end
    return (tonumber(k) or 0) > 0, "storage"
end
-- water this member may drink: the same answers ("endless": taps or a well)
function M.waterFor(zombie)
    local R, it = (NPC() or {}).Routine, nil
    if zombie and isFn(R, "DrinkInInventory") then pcall(function() it = R.DrinkInInventory(zombie) end) end
    if it then return true, "bag" end
    local Th, st = EmpireCrewThirst, nil
    if isFn(Th, "stock") then pcall(function() st = Th.stock(false) end) end
    if type(st) ~= "table" then return true, "unread" end
    if st.endless then return true, "endless" end
    if (tonumber(st.litres) or 0) > 0 then return true, "storage" end
    if not st.read then return true, "unread" end
    return false, "none"
end
local HOLD = {}   -- uid -> { kind = "eat" | "drink", n = answers given, cool = the game hour it may hold again }
M._hold = function() return HOLD end
-- true + "workeat" / "workdrink" when this member eats or drinks before starting the next batch; false otherwise
function M.holdBatch(zombie, b)
    if not (mine(b) and type(b.program) == "table" and b.program.name == "NPCWork") then return false end
    if b.routineTask or (b.prodJob and b.prodJob ~= false) or type(b.prodDrop) == "string" then return false end
    local uid = uidOf(b)
    local kind, h, at = nil, nil, eatPoint()
    if hungerOf(b) >= at and M.foodFor(zombie) then kind, h = "eat", hungerOf(b)
    elseif thirstOf(b) >= drinkPoint() and M.waterFor(zombie) then kind, h, at = "drink", thirstOf(b), drinkPoint() end
    local hold = HOLD[uid]
    if not kind then HOLD[uid] = nil; return false end   -- fed and watered (or nothing to eat): the next batch
    local hr = worldHours()
    if hold and hold.cool then
        if hr and hr >= hold.cool - CFG.COOL_H and hr < hold.cool then return false end
        hold = nil
    end
    if hold and hold.kind ~= kind then hold = nil end
    if not hold then hold = { kind = kind, n = 0 }; HOLD[uid] = hold end
    local what = (kind == "eat") and "hunger" or "thirst"
    if hold.n >= CFG.HOLD_PICKS then
        hold.cool = (hr or 0) + CFG.COOL_H
        M.say(b, "holdoff", "hold: " .. who(b) .. " " .. what .. " " .. math.floor(h + 0.5) .. ": no "
            .. ((kind == "eat") and "meal" or "drink") .. " came of the wait (out of reach?), starts the next batch")
        return false
    end
    hold.n = hold.n + 1
    M.say(b, "hold", "hold: " .. who(b) .. " " .. what .. " " .. math.floor(h + 0.5) .. " (" .. ((kind == "eat") and "eats" or "drinks")
        .. " at " .. math.floor(at + 0.5) .. "): " .. ((kind == "eat") and "eats" or "drinks") .. " before the next batch")
    return true, (kind == "eat") and "workeat" or "workdrink"
end
function M.wrapPickNext(orig)
    return function(zombie, brain, ...)
        local ok, hold, why = pcall(M.holdBatch, zombie, brain)
        if ok and hold then return nil, why end
        return orig(zombie, brain, ...)
    end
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
    wrap(B.Routine, "Routine", "MaybeStart", M.wrapMaybeStart)
    wrap(type(ZombiePrograms) == "table" and ZombiePrograms.NPCRoutine or nil,
        "ZombiePrograms.NPCRoutine", "Main", M.wrapRoutineMain)
    wrap(B.Routine, "Routine", "EatFromInventory", M.wrapEatBag)
    wrap(B.Routine, "Routine", "EatFromContainer", M.wrapEatCrate)
    wrap(B.Routine, "Routine", "IsDeadFood", M.wrapDeadFood)
    wrap(B.Routine, "Routine", "FoodInInventory", M.wrapFoodInInv)
    wrap(B.Storage, "Storage", "TellServerRemoved", M.wrapRemoved)
    wrap(B.FoodRules, "FoodRules", "MayEat", M.wrapMayEat)
    wrap(B.Production, "Production", "PickNext", M.wrapPickNext)
    return hooked, missing
end

-- the session's one console line
function M.line(missing)
    local m = M.needsMult()
    local s = TAG .. "realistic: " .. M.MEALS .. " meals a day (" .. M.DAY_KCAL .. " kcal), "
        .. ((m > 0) and (fmt2(M.HOUR) .. " a game hour, NeedsRateMult " .. fmt2(m))
            or "NeedsRateMult 0: NPC Crew's needs are off, the crew never get hungry")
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
