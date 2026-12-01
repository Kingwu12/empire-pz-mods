-- EmpireQoL 84_CrewAwayWork.lua (client) -- 2 Dec 2026
-- King, 1 Dec 2026: "also teh crew away thing is kinda fucked beacuse they stop logging when im away... like do they
--   still do the jbo? didnt we say we can fake it by sure we dont render it but it all calculates after them rendering in?"
--
-- WHAT IT DOES. A forester's body exists only while King is near her base, so while he is away no tree falls. Now, when
-- she is loaded again at work and the trees of her Clear trees area are loaded too (their squares exist), the trees she
-- would have felled meanwhile are felled, at the rate her live job fells them, with NPC Crew's own blow, and the logs go
-- where the live job puts them. 81_CrewCatchUp does the same for bench work; this file does the forester.
--
-- THE RATE, FROM NPC CREW'S SOURCE (3.14.93.1), NOT A GUESS:
--   * NPC Crew times every action in frames, about 60 a real second ("THE UNIT IS FRAMES", ForestJob.lua pend()).
--   * a blow: TimeItem ChopTree 70 (clearFell, ForestJob.lua:4422), and each blow is BanditsNPC.ChopBlow -> the vanilla
--     tree:WeaponHit(her, axe), which takes axe:getTreeDamage() off the tree's health and topples it at 0
--     (BanditsNPC.lua:2250-2251: Base.Axe, TreeDamage 35, a size-8 tree 560 -> 16 blows). Strength does not change it.
--   * a stump: TimeItem ChopTree 170, then Forestry.RemoveStump (clearFell clears stumps once no tree stands).
--   * the logs (only when they reach the wood yard, see LOGS): each log lifted (LootLow 130) and dropped on the heap
--     (LootLow 130, step 5b), 4 tied with 2 ropes (Loot 160, step 5), the bundle picked up (LootLow 130, step 4b) and
--     stacked in the yard (LootLow 130, step 0); logs a trip = 75 % of her carry weight / a log's weight, bundles a trip
--     = 75 % / 12 (FULL_AT, F.YARD_WEIGHT).
--   * walking: 2.0 tiles a real second (NPC Crew's measured companion walk, WalkDrive.lua header: 2.0-2.5), straight
--     lines: to the next tree (nearest first, as clearFell picks), log trips to the middle of the area, bundle trips from
--     there to the yard tile.
--   * a game hour is 2.5 x getMinutesPerDay() real seconds (24 game hours = that many real minutes; NPC Crew's own
--     conversion, Lv.CallStillGameH).
--   * worked example at a 60-minute day (150 real s a game hour), Base.Axe, a 560-health tree with 4 logs, the heap 5
--     tiles off, the yard 30 tiles off, 3 logs and 1 bundle a trip: 16 x 70 / 60 = 18.7 s chopping + 2.5 s walking;
--     logs 4 x (260 / 60 + 2 x 5 / 2 / 3) = 24 s; the bundle (160 + 130 + 130) / 60 + 2 x 30 / 2 = 37 s: 82 s a tree,
--     about 1.8 trees a game hour. With no rope the logs stay where they fell and cost nothing: about 7 trees a game hour.
--     The real blows, logs and distances of each tree are what is charged, not this example.
--   * work hours: 6:00-22:00 only (NPC Crew's night block, Schedule.BlockForHour 22-6; 81_CrewSleep puts crew in bed then).
--   * at most the last 7 days of an absence (as 81). Left out of the time: NPC Crew's own breaks to eat, drink and rest by
--     day (her needs stop while she has no body; 81 owns away meals), and paths longer than a straight line.
-- WHAT IS FELLED: her Clear trees area (Forestry.ClearZone, the one her live job works), its standing wild trees with a
--   loaded square (Forestry.WildTrees: her own plantation's trees are skipped, as live), nearest first from where she
--   stands, the same order clearFell picks (squared distance, then smaller x, then smaller y). The tree she or another
--   forester is felling live (brain.clearAt) is left to them. Each tree is felled by NPC Crew's own blow, one
--   BanditsNPC.ChopBlow after another (vanilla WeaponHit: the real health, the real axe wear through NPC Crew's
--   Skills.WearHeldWeapon "sync"/"store" around each blow, the real drop: dropWood puts everything on the tree's own
--   tile), all blows of a tree in one tick, a tree at most every ACT_MS. Once no tree stands in the loaded part, the
--   stumps (only Jumbo trees leave one) are cleared with Forestry.RemoveStump (one Base.UnusableWood each, as live).
--   Nothing is replanted: NPC Crew's clear-fell never plants (82_CrewWoodYard header).
-- LOGS: as live with 82_CrewWoodYard: tied 4 to a bundle with 2 ropes and stacked in the base's wood yard (Forestry.Yards,
--   the first tile Forestry.FreeYardTile offers, NPC Crew's slot offsets and rotation, F.SetRopeItems so the bundle
--   gives its ropes back when opened), rope from her bag first (NPC Crew's Persistence.Consumed, as its own tie) and then
--   from base storage (75_CrewWork's base read, the same boxes 69 tops her bag up from). No rope, no wood yard or a full
--   one: the logs stay where they fell, as live (82 starts carrying only with rope and a free yard tile); under 4 left
--   over stay too. 82's live carry and NPC Crew's own pick-up deal with them, and with the branches and twigs, later.
-- WHEN: every ten game minutes each loaded member is stamped (ModData "EmpireCrewAwayWork": the hour, the day job). A
--   member unseen for GAP_H or more who comes back is planned once, at that look: the work hours between the last stamp
--   and now (capped), saved with the stamp BEFORE anything is felled. The plan is worked off while she is on her job
--   (NPCForest, not downed, an axe in hand) and trees are loaded, one tree or bundle at a time, the record moved on after
--   each, so a reload in the middle carries on and nothing is paid twice. What can't be done yet (part of the area not
--   loaded, no axe, asleep, the area finished and the next one not yet picked live) waits; PEND_H game hours after the
--   return the rest is dropped. Her job then differs from the one she left with: nothing is settled.
-- NEVER TWICE: King sleeping or fast-forwarding at the base keeps her loaded and stamped (no gap); a second stream-in
--   starts from the new stamp; a save and reload in the middle carries on from the saved record.
-- BOOKS: the logs of each tree go into 76's books (noteGathered, "forest", Base.Log) on the game day the plan's clock had
--   reached when the tree fell. One console line a pass ([EmpireCrewCatchUp] Name (forester): ...), one halo line per
--   member ("While you were away: Ana felled 12 trees (48 logs; 10 bundles tied and stacked in the wood yard)").
-- NOT SETTLED, and why (docs/CREW-WORK.md "While you're away"):
--   * planting areas: NPC Crew's tree registry ages planted trees by the clock while unloaded (Forestry.StageAt), so ripe
--     trees wait for her and her live pass fells and replants them on return; only the replanting starts later.
--   * the farmer: vanilla grows, dries and rots crops while unloaded (SFarmingSystem.checkPlant walks every plant, loaded
--     or not, every ten minutes; a ripe crop rots after its rotTime). Her watering and harvest would have to run inside
--     that clock while she was away; doing it on return would mean undoing rot and growth the engine already did.
--   * the animal keeper: what B42 does with animals in an unloaded cell is engine code with no Lua view (only a debug
--     map shows wild herds, ISWorldMap.lua:945); every keeper task needs the loaded nest, udder or trough, and NPC
--     Crew's own egg clock skips unloaded gaps (LivestockClock.lua header). What the engine made meanwhile is collected
--     live on return; anything on top could double it.
--   * standing-order bench recipes: their inputs come from her crate through NPC Crew's own take, with food ages and
--     tools; 81 settles the work lines that can be copied and says why the rest can't.
--   * strength experience for the away blows (NPC Crew throttles Skills.Add by time; a burst would be thrown away).
-- Single player only (a multiplayer client does nothing: felling there goes through the server).
-- UNVERIFIED in game: the frames-to-seconds rate at the player's frame rate; WeaponHit from a body that stands away from
-- the tree; the chop sounds of a whole tree in one tick; LogStacks4 placed by this file next to NPC Crew's own.
-- Mock test: tests/chores/crewawaywork_test.lua.

if EmpireCrewAwayWork and EmpireCrewAwayWork._loaded then return end
EmpireCrewAwayWork = EmpireCrewAwayWork or {}
local M = EmpireCrewAwayWork
M._loaded = true

local TAG = "[EmpireCrewCatchUp] "
local STORE = "EmpireCrewAwayWork"
local floor, ceil, sqrt = math.floor, math.ceil, math.sqrt
local EPS = 1e-6

M.CFG = {
    GAP_H = 0.5,        -- game hours unseen before a return counts (three ten-minute looks missed)
    CAP_H = 168,        -- the last 7 days of an absence at most (81_CrewCatchUp's CAP_DAYS)
    PEND_H = 24,        -- game hours after the return the rest may wait (no axe, area not loaded, asleep), then dropped
    NIGHT_FROM = 22,    -- NPC Crew's night block (Schedule.BlockForHour 22:00-6:00), as 81_CrewSleep
    MORNING = 6,
    FRAMES = 60,        -- NPC Crew's action unit: about 60 frames a real second
    CHOP = 70,          -- a blow (clearFell: TimeItem ChopTree 70)
    STUMP = 170,        -- a stump (clearFell: TimeItem ChopTree 170)
    LIFT = 130,         -- a log lifted (step 5b, LootLow 130)
    DROP = 130,         -- a log dropped on the heap (step 5b, LootLow 130)
    TIE = 160,          -- a bundle tied (step 5, Loot 160)
    GRAB = 130,         -- a bundle picked up (step 4b, LootLow 130)
    STACK = 130,        -- a bundle stacked in the yard (step 0, LootLow 130)
    WALK = 2.0,         -- tiles a real second (NPC Crew's measured walk, 2.0-2.5)
    FULL_AT = 0.75,     -- NPC Crew's bag-full mark (ForestJob FULL_AT)
    BUNDLE_W = 12.0,    -- a bundle's weight (Forestry.YARD_WEIGHT)
    LOGS = 4,           -- NPC Crew's LOGS_PER_BUNDLE
    ROPES = 2,          -- NPC Crew's ROPES_PER_BUNDLE
    MAX_BLOWS = 100,    -- blows on one tree at most; one that does not fall is left
    ACT_MS = 300,       -- real ms between two settled trees, bundles or stumps
    READ_MS = 60000,    -- real ms to wait for the base read (rope from storage); then no storage rope this pass
    SLOW_MS = 20,       -- a tick that took longer says so
    HALO_LINES = 3,     -- members named in the note; the rest are counted
}
local CFG = M.CFG
local TRANSIENT = { NPCRoutine = true, NPCDowned = true, NPCAnimPlay = true }   -- BanditsNPC.TRANSIENT_PROGRAMS

-- ---------- small helpers ----------
local function isFn(t, k) return type(t) == "table" and type(t[k]) == "function" end
local function mpClient() local mp = false; pcall(function() mp = isClient() == true end); return mp end
local function msNow() local t = 0; pcall(function() t = getTimestampMs() end); return tonumber(t) or 0 end
local function hoursNow() local h = nil; pcall(function() h = getGameTime():getWorldAgeHours() end); return tonumber(h) end
local function todNow() local t = nil; pcall(function() t = getGameTime():getTimeOfDay() end); return tonumber(t) end
local function mpdNow()
    local v = nil
    pcall(function() v = getGameTime():getMinutesPerDay() end)
    v = tonumber(v)
    return (v and v > 0) and v or nil
end
local function player0() local p = nil; pcall(function() p = getSpecificPlayer(0) end); return p end
local function firstName(nm) nm = tostring(nm or "?"); return nm:match("^(%S+)") or nm end
local function plural(n, w) return tostring(n) .. " " .. w .. ((n == 1) and "" or "s") end
local function Fo() return type(BanditsNPC) == "table" and type(BanditsNPC.Forestry) == "table" and BanditsNPC.Forestry or nil end
local function W() return type(EmpireCrewWork) == "table" and EmpireCrewWork or nil end
local function CU() local w = W(); return w and type(w._cu) == "table" and w._cu or nil end
local function uidOf(b) if type(b) ~= "table" then return nil end return b.npcUid or b.id end
local function progOf(b) return type(b.program) == "table" and b.program.name or nil end
local function key2(x, y) return tostring(x) .. "," .. tostring(y) end
local function dist(a, b) local dx, dy = a.x - b.x, a.y - b.y; return sqrt(dx * dx + dy * dy) end

local function halo(msg)
    pcall(function()
        local p = player0()
        if not p then return end
        HaloTextHelper.addTextWithArrow(p, msg, "[br/]", false, HaloTextHelper.getColorGreen())
    end)
end

-- the job she holds by day: 81_CrewSleep's record while she sleeps on its night plan, else her program
local function jobOf(b)
    local p = nil
    if isFn(EmpireCrewSleep, "dayProg") then pcall(function() p = EmpireCrewSleep.dayProg(b) end) end
    return p or progOf(b)
end

-- the brain of a loaded entry (its body's), else the roster's; never BanditBrain.Get(nil)
local function liveBrain(e)
    local b = nil
    if e.zombie and isFn(BanditBrain, "Get") then pcall(function() b = BanditBrain.Get(e.zombie) end) end
    if type(b) ~= "table" then b = e.brain end
    return type(b) == "table" and b or nil
end

local function store()
    local d = nil
    pcall(function() d = ModData.getOrCreate(STORE) end)
    if type(d) ~= "table" then return nil end
    if type(d.m) ~= "table" then d.m = {} end
    return d
end
M._store = store

-- ---------- the clock: work hours, days ----------
-- the clock hour of world hour h, with off = time of day - world hour now
local function clockOf(h, off) return (h + off) % 24 end
local function isWork(c) return c >= CFG.MORNING - EPS and c < CFG.NIGHT_FROM - EPS end
local function toNext(c)   -- hours from clock hour c to the next start or end of work
    if isWork(c) then return CFG.NIGHT_FROM - c end
    if c >= CFG.NIGHT_FROM - EPS then return 24 - c + CFG.MORNING end
    return CFG.MORNING - c
end
-- work hours (MORNING to NIGHT_FROM each day) between world hours a and b
function M.workHours(a, b, off)
    local total, h, guard = 0, a, 0
    while h < b - EPS and guard < 400 do
        guard = guard + 1
        local c = clockOf(h, off)
        local e = math.min(h + math.max(toNext(c), EPS), b)
        if isWork(c) then total = total + (e - h) end
        h = e
    end
    return total
end
-- cur moved on by gh work hours (nights skipped), never past b: the new cur and the work hours it moved
function M.advance(cur, b, gh, off)
    local h, left, guard = cur, gh, 0
    while left > EPS and h < b - EPS and guard < 400 do
        guard = guard + 1
        local c = clockOf(h, off)
        local step = math.max(toNext(c), EPS)
        if isWork(c) then
            local e = math.min(h + step, b, h + left)
            left = left - (e - h)
            h = e
        else
            h = math.min(h + step, b)
        end
    end
    return h, gh - math.max(left, 0)
end
-- the game day of world hour h (75's today(): day 1 = the world's first day, counted from midnight)
function M.dayOf(h, off) local c = clockOf(h, off); return floor((h - c) / 24 + 0.5) + 1 end
local function secPerHour(p) return (tonumber(p.mpd) or 0) * 60 / 24 end   -- real seconds a game hour

-- ---------- the world ----------
local function squareAt(x, y, z)
    local sq = nil
    pcall(function() sq = getCell():getGridSquare(x, y, z or 0) end)
    return sq
end
local function treeOf(sq)
    if not sq then return nil end
    local t = nil
    pcall(function() t = sq:getTree() end)
    return t
end
-- the items lying on a tile, by type
local function itemsOn(sq)
    local out = {}
    if not sq then return out end
    pcall(function()
        local objs = sq:getWorldObjects()
        if not objs then return end
        for i = 0, objs:size() - 1 do
            local w = objs:get(i)
            local it = w and w:getItem()
            local ft = it and it:getFullType()
            if ft then out[ft] = (out[ft] or 0) + 1 end
        end
    end)
    return out
end
-- her axe in hand (NPC Crew's own test: usable and tagged CHOP_TREE), or nil
local function heldAxe(z)
    local it = nil
    pcall(function() it = z:getPrimaryHandItem() end)
    if not it then return nil end
    local ok = false
    pcall(function() ok = BanditsNPC.Usable(it) == true and it:hasTag(ItemTag.CHOP_TREE) == true end)
    return ok and it or nil
end
local function posOf(z)
    local x, y = nil, nil
    pcall(function() x, y = floor(z:getX()), floor(z:getY()) end)
    if not (x and y) then return nil end
    return { x = x, y = y }
end
-- weight she carries before NPC Crew calls the bag full (its carryMax), or 0
local function carryMax(z)
    local mw = 0
    if type(BanditsNPC.Haul) == "table" and isFn(BanditsNPC.Haul, "MaxCarry") then
        pcall(function() mw = tonumber(BanditsNPC.Haul.MaxCarry(z)) or 0 end)
    end
    if mw <= 0 then pcall(function() mw = tonumber(z:getInventory():getMaxWeight()) or 0 end) end
    return mw
end
local LOG_W = nil      -- a log's weight off its item script; false once it could not be read (one log a trip then)
local function logWeight()
    if LOG_W ~= nil then return LOG_W or nil end
    local w = nil
    pcall(function()
        local si = getScriptManager():FindItem("Base.Log")
        if si then w = tonumber(si:getActualWeight()) end
    end)
    LOG_W = (w and w > 0) and w or false
    return LOG_W or nil
end

-- the trees another forester (or she herself) is felling live: theirs
local function busyTiles(entries)
    local set = {}
    for i = 1, #entries do
        local b = entries[i].zombie and liveBrain(entries[i]) or nil
        if b and type(b.clearAt) == "table" then
            set[key2(b.clearAt.x, b.clearAt.y)] = true
        end
    end
    return set
end

-- ---------- the settles in progress (one member at a time, one tree / bundle / stump a step) ----------
local Q, QBY, done = {}, {}, {}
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

local function made(p)
    p.made = type(p.made) == "table" and p.made or {}
    local m = p.made
    for _, k in ipairs({ "trees", "logs", "bundles", "ropeBag", "ropeStore", "stumps", "blows" }) do
        m[k] = tonumber(m[k]) or 0
    end
    return m
end
local function looseTotal(p)
    local n = 0
    for _, t in ipairs(type(p.loose) == "table" and p.loose or {}) do n = n + (tonumber(t.n) or 0) end
    return n
end

local LEFT_WORD = { norope = "no rope", nofree = "the wood yard is full", noyard = "no wood yard", notime = "" }

-- the words for King and the console line, once a pass is over (a pass that did nothing prints a reason once a settle)
local function report(job, how, why)
    local p, d = job.p, job.d
    local m = made(p)
    local did = (d.trees or 0) + (d.bundles or 0) + (d.stumps or 0) > 0
    p.said = type(p.said) == "table" and p.said or {}
    if not did and how ~= "done" and p.said[tostring(why)] then return end
    p.said[tostring(why)] = true
    local name = job.name
    local used = (tonumber(p.wh) or 0) - M.workHours(p.cur or p.to, p.to, p.off or 0)
    local rate = (used > EPS and m.trees > 0) and string.format("%.2f", m.trees / used) or nil
    local left = looseTotal(p)
    local span = p.d1 and ((p.d1 == p.d2) and ("day " .. p.d1) or ("days " .. p.d1 .. "-" .. p.d2)) or "no day"
    print(TAG .. name .. " (forester): " .. tostring(p.away) .. " h away; felled " .. m.trees .. " trees"
        .. (m.trees > 0 and string.format(" (%.1f blows a tree)", m.blows / m.trees) or "")
        .. ", " .. m.logs .. " logs, " .. m.bundles .. " bundles stacked in the wood yard (" .. (m.ropeBag + m.ropeStore)
        .. " rope: " .. m.ropeBag .. " from the bag, " .. m.ropeStore .. " from storage), " .. left .. " logs where they fell"
        .. ((left > 0 and p.left) and (" (" .. tostring(LEFT_WORD[p.left] or p.left) .. ")") or "")
        .. ", " .. m.stumps .. " stumps cleared; " .. string.format("%.1f of %.1f", used, tonumber(p.wh) or 0)
        .. " work hours used, " .. span .. (rate and (", " .. rate .. " trees a work hour") or "")
        .. "; " .. how .. ": " .. tostring(why))
    if not did then return end
    local parts = {}
    if (d.trees or 0) > 0 then
        local inner = {}
        if (d.bundles or 0) > 0 then inner[#inner + 1] = plural(d.bundles, "bundle") .. " tied and stacked in the wood yard" end
        if left > 0 then
            local w = LEFT_WORD[p.left or ""]
            inner[#inner + 1] = plural(left, "log") .. " where they fell" .. ((w and w ~= "") and (": " .. w) or "")
        end
        parts[#parts + 1] = "felled " .. plural(d.trees, "tree") .. " (" .. plural(d.logs or 0, "log")
            .. (#inner > 0 and ("; " .. table.concat(inner, ", ")) or "") .. ")"
    elseif (d.bundles or 0) > 0 then
        parts[#parts + 1] = "stacked " .. plural(d.bundles, "bundle") .. " of logs in the wood yard"
    end
    if (d.stumps or 0) > 0 then parts[#parts + 1] = "cleared " .. plural(d.stumps, "stump") end
    done[#done + 1] = "While you were away: " .. firstName(name) .. " " .. table.concat(parts, ", ")
end

-- the pass ends and the rest waits for the next look (her record keeps it)
local function pause(job, why)
    report(job, "waiting", why)
    dropJob(job)
end
-- the settle is over: her record forgets it
local function finish(job, why)
    report(job, "done", why)
    job.rec.pend = nil
    dropJob(job)
end

local function noteKing()
    if #done == 0 then return end
    for i = 1, math.min(#done, CFG.HALO_LINES) do halo(done[i]) end
    if #done > CFG.HALO_LINES then halo("While you were away: " .. (#done - CFG.HALO_LINES) .. " more foresters worked") end
    for i = #done, 1, -1 do done[i] = nil end
end

-- the clock of the plan moves on by sec real seconds of work; false when that much work time is not left
local function charge(job, sec)
    local p = job.p
    local sph = secPerHour(p)
    if sph <= 0 then return false end
    local gh = sec / sph
    if M.workHours(p.cur, p.to, p.off) + EPS < gh then return false end
    p.cur = M.advance(p.cur, p.to, gh, p.off)
    return true
end
local function workLeftSec(p) return M.workHours(p.cur, p.to, p.off) * secPerHour(p) end
local function bookDay(job, ft, n)
    local p = job.p
    local day = M.dayOf(p.cur, p.off)
    p.d1 = p.d1 or day
    p.d2 = day
    if n > 0 and isFn(EmpireCrewEconomy, "noteGathered") then
        pcall(function() EmpireCrewEconomy.noteGathered(job.b, "forest", ft, n, day) end)
    end
end

-- ---------- a tree ----------
local function pickTree(trees, from, skip, busy)
    local best, bd = nil, nil
    for i = 1, #trees do
        local t = trees[i]
        local k = key2(t.x, t.y)
        if not skip[k] and not busy[k] then
            local dx, dy = t.x - from.x, t.y - from.y
            local dd = dx * dx + dy * dy
            if not bd or dd < bd or (dd == bd and (t.x < best.x or (t.x == best.x and t.y < best.y))) then best, bd = t, dd end
        end
    end
    return best
end

-- fell one tree with NPC Crew's own blow until it falls; the logs it dropped join the loose ones
local function fellOne(job, t, axe)
    local p, z, b = job.p, job.z, job.b
    local Fs = Fo()
    local sq = squareAt(t.x, t.y, t.z)
    local tree = treeOf(sq)
    if not tree then p.skip[key2(t.x, t.y)] = true; return end
    local from = p.pos or posOf(z) or { x = t.x, y = t.y }
    local walk = dist(from, t) / CFG.WALK
    -- the time it needs, before a blow: health / the axe's tree damage (the count of NPC Crew's TreeDamage note, BanditsNPC.lua)
    local hp, td = nil, nil
    pcall(function() hp = tonumber(tree:getHealth()) end)
    pcall(function() td = tonumber(axe:getTreeDamage()) end)
    if not (td and td > 0) then return "noaxe" end
    local est = (hp and hp > 0) and ceil(hp / td) or 1
    if walk + est * CFG.CHOP / CFG.FRAMES > workLeftSec(p) + EPS then return "notime" end
    local before = itemsOn(sq)
    local S = BanditsNPC.Skills
    local blows = 0
    while tree and blows < CFG.MAX_BLOWS do
        pcall(function() if isFn(S, "WearHeldWeapon") then S.WearHeldWeapon(z, "sync") end end)
        local hit = false
        local ok = pcall(function() hit = BanditsNPC.ChopBlow(z, b, tree, axe, t.x, t.y, t.z) end)
        pcall(function() if isFn(S, "WearHeldWeapon") then S.WearHeldWeapon(z, "store") end end)
        if not (ok and hit) then break end
        blows = blows + 1
        tree = treeOf(sq)
        if tree then
            axe = heldAxe(z)              -- worn out and swapped: the tree waits for her live job
            if not axe then break end
        end
    end
    p.pos = { x = t.x, y = t.y }
    local m = made(p)
    m.blows = m.blows + blows
    charge(job, walk + blows * CFG.CHOP / CFG.FRAMES)
    if tree then
        p.skip[key2(t.x, t.y)] = true      -- still standing: left to her live job
        bookDay(job, "Base.Log", 0)
        return blows > 0 and "stopped" or "nohit"
    end
    if isFn(Fs, "BumpTrees") then pcall(function() Fs.BumpTrees() end) end
    local after = itemsOn(sq)
    local logs = math.max(0, (after["Base.Log"] or 0) - (before["Base.Log"] or 0))
    m.trees, m.logs = m.trees + 1, m.logs + logs
    job.d.trees, job.d.logs = (job.d.trees or 0) + 1, (job.d.logs or 0) + logs
    if logs > 0 then p.loose[#p.loose + 1] = { x = t.x, y = t.y, z = t.z or 0, n = logs } end
    bookDay(job, "Base.Log", logs)
    return "felled"
end

-- ---------- a bundle into the wood yard ----------
local function bagRopes(z)
    local out = {}
    if not isFn(BanditsNPC, "IsRope") then return out end
    pcall(function()
        local items = z:getInventory():getItems()
        for i = 0, items:size() - 1 do
            local it = items:get(i)
            if BanditsNPC.IsRope(it) then out[#out + 1] = it end
        end
    end)
    return out
end
local ROPE_TYPES = { "Base.Rope", "Base.SheetRope" }
local function storeRopes(bc)
    if type(bc) ~= "table" or type(bc.byType) ~= "table" then return 0 end
    local n = 0
    for _, ft in ipairs(ROPE_TYPES) do
        local e = bc.byType[ft]
        n = n + ((type(e) == "table" and tonumber(e.n)) or 0)
    end
    return n
end
-- the loose logs of this settle still lying where they fell (King or her live job may have taken some)
local function recount(p)
    local keep = {}
    for _, t in ipairs(p.loose) do
        local have = itemsOn(squareAt(t.x, t.y, t.z))["Base.Log"] or 0
        local n = math.min(tonumber(t.n) or 0, have)
        if n > 0 then t.n = n; keep[#keep + 1] = t end
    end
    p.loose = keep
    return looseTotal(p)
end
local function yardSlot(b)
    local Fs = Fo()
    local yards = {}
    if not (isFn(Fs, "Yards") and isFn(Fs, "FreeYardTile")) then return nil, "noyard" end
    pcall(function() yards = Fs.Yards(b) or {} end)
    if type(yards) ~= "table" then yards = {} end
    if #yards == 0 then return nil, "noyard" end
    for i = 1, #yards do
        local s = nil
        pcall(function() s = Fs.FreeYardTile(yards[i]) end)
        if type(s) == "table" then return s end
    end
    return nil, "nofree"
end

-- one bundle: "done", "read" (storage rope needs the base read first) or why not ("norope", "noyard", "nofree", "notime")
local function bundleOne(job, cz)
    local p, z, b = job.p, job.z, job.b
    local Fs = Fo()
    local slot, why = yardSlot(b)
    if not slot then return why end
    local inBag = bagRopes(z)
    local bc = job.bc
    if #inBag < CFG.ROPES and not job.readDone and job.site then return "read" end
    if #inBag + storeRopes(bc) < CFG.ROPES then return "norope" end
    -- the time: each log lifted and dropped on the heap (in the middle of the area), the tie, the trip to the yard
    local heap = { x = floor((cz.x1 + cz.x2) / 2), y = floor((cz.y1 + cz.y2) / 2) }
    local cm, lw = carryMax(z), logWeight()
    local perTrip = (cm > 0 and lw) and math.max(1, floor(CFG.FULL_AT * cm / lw)) or 1
    local bPerTrip = cm > 0 and math.max(1, floor(CFG.FULL_AT * cm / CFG.BUNDLE_W)) or 1
    local sec, k = 0, 0
    for _, t in ipairs(p.loose) do
        for _ = 1, (tonumber(t.n) or 0) do
            if k < CFG.LOGS then
                k = k + 1
                sec = sec + (CFG.LIFT + CFG.DROP) / CFG.FRAMES + 2 * dist(t, heap) / CFG.WALK / perTrip
            end
        end
    end
    sec = sec + (CFG.TIE + CFG.GRAB + CFG.STACK) / CFG.FRAMES + 2 * dist(heap, slot) / CFG.WALK / bPerTrip
    if sec > workLeftSec(p) + EPS then return "notime" end
    -- the bundle first (NPC Crew's order: put, then the logs and the ropes); nothing is taken if it can't be put
    local sq = squareAt(slot.x, slot.y, slot.z)
    if not sq then return "nofree" end
    local off = Fs.YARD_OFF and Fs.YARD_OFF[(tonumber(slot.n) or 0) + 1] or { 0.5, 0.5 }
    local put = nil
    pcall(function() put = sq:AddWorldInventoryItem("Base.LogStacks4", off[1], off[2], 0.0) end)
    if not put then return "nofree" end
    pcall(function()
        put:setWorldZRotation(Fs.YARD_ROT or 0)
        local wi = put:getWorldItem()
        if wi then
            wi:setIgnoreRemoveSandbox(true)
            wi:transmitCompleteItemToClients()
        end
    end)
    local need = CFG.LOGS
    for _, t in ipairs(p.loose) do
        if need <= 0 then break end
        local tsq = squareAt(t.x, t.y, t.z)
        if tsq then
            pcall(function()
                local objs = tsq:getWorldObjects()
                for i = objs:size() - 1, 0, -1 do
                    if need <= 0 or (tonumber(t.n) or 0) <= 0 then break end
                    local w = objs:get(i)
                    local it = w and w:getItem()
                    if it and it:getFullType() == "Base.Log" then
                        tsq:transmitRemoveItemFromSquare(w)
                        need, t.n = need - 1, t.n - 1
                    end
                end
            end)
        end
    end
    recount(p)
    local m = made(p)
    local tied, fromBag = {}, {}
    local inv = nil
    pcall(function() inv = z:getInventory() end)
    for _, it in ipairs(inBag) do
        if #tied >= CFG.ROPES or not inv then break end
        local ft = nil
        pcall(function() ft = it:getFullType() end)
        local gone = false
        pcall(function() inv:Remove(it); gone = not inv:contains(it) end)
        if gone and ft then tied[#tied + 1] = ft; fromBag[#fromBag + 1] = ft end
    end
    if #fromBag > 0 then
        pcall(function()
            local Pp = BanditsNPC.Persistence
            if Pp and Pp.Consumed then Pp.Consumed(z, fromBag, "buendel") end
        end)
        m.ropeBag = m.ropeBag + #fromBag
    end
    local cu = CU()
    for _, ft in ipairs(ROPE_TYPES) do
        while #tied < CFG.ROPES and bc and cu and isFn(cu, "takeItem") do
            local it = nil
            pcall(function() it = cu.takeItem(bc, ft) end)
            if not it then break end
            tied[#tied + 1] = ft
            m.ropeStore = m.ropeStore + 1
        end
    end
    pcall(function() if Fs.SetRopeItems then Fs.SetRopeItems(put, tied) end end)
    charge(job, sec)
    m.bundles = m.bundles + 1
    job.d.bundles = (job.d.bundles or 0) + 1
    bookDay(job, "Base.LogStacks4", 0)
    return "done"
end

-- ---------- one step: a bundle, a tree or a stump ----------
local function step(job)
    local p, z, b = job.p, job.z, job.b
    local Fs = Fo()
    if b.downed then return pause(job, "downed") end
    local prog = progOf(b)
    if prog ~= "NPCForest" then
        if not TRANSIENT[prog or ""] and jobOf(b) ~= "NPCForest" then return finish(job, "the job changed to " .. tostring(prog)) end
        return pause(job, "not at the trees right now (" .. tostring(prog) .. ")")
    end
    local cz = nil
    pcall(function() cz = Fs.ClearZone(b) end)
    if type(cz) ~= "table" then return finish(job, "no Clear trees area left") end
    if workLeftSec(p) < 1 then return finish(job, "the time away is used up") end
    -- the logs first, 4 at a time, while there is rope and room
    if not job.noBundle and recount(p) >= CFG.LOGS then
        local r = bundleOne(job, cz)
        if r == "done" then return end
        if r == "read" then job.phase = "read"; return end
        if r == "notime" then return finish(job, "the time away is used up") end
        job.noBundle = r
        p.left = r
    end
    local trees, unloaded = {}, false
    pcall(function() trees, unloaded = Fs.WildTrees(cz, false, b) end)
    trees = type(trees) == "table" and trees or {}
    local t = pickTree(trees, p.pos or posOf(z) or { x = cz.x1, y = cz.y1 }, p.skip, job.busy or {})
    if t then
        local axe = heldAxe(z)
        if not axe then return pause(job, "no axe in hand") end
        local r = fellOne(job, t, axe)
        if r == "notime" then return finish(job, "the time away is used up") end
        if r == "noaxe" then return pause(job, "the axe does no tree damage") end
        return
    end
    if #trees > 0 then return pause(job, "the trees left are being felled live or would not fall") end
    -- no tree stands in the loaded part: the stumps, as clearFell does
    if Fs.CLEAR_STUMPS and isFn(Fs, "FindStump") and isFn(Fs, "RemoveStump") then
        local s = nil
        pcall(function() s = Fs.FindStump(cz, function(x, y, zz)
            if p.skip[key2(x, y)] or (job.busy or {})[key2(x, y)] then return true end
            return (isFn(Fs, "StumpRefused") and Fs.StumpRefused(b.npcUid, x, y, zz)) and true or false
        end) end)
        if type(s) == "table" then
            local from = p.pos or posOf(z) or s
            local sec = dist(from, s) / CFG.WALK + CFG.STUMP / CFG.FRAMES
            if sec > workLeftSec(p) + EPS then return finish(job, "the time away is used up") end
            local zid = nil
            if isFn(BanditUtils, "GetZombieID") then pcall(function() zid = BanditUtils.GetZombieID(z) end) end
            local ok = false
            pcall(function() ok = Fs.RemoveStump(s.x, s.y, s.z, b.npcUid, zid) == true end)
            if isFn(Fs, "BumpTrees") then pcall(function() Fs.BumpTrees() end) end
            p.skip[key2(s.x, s.y)] = true
            if ok then
                p.pos = { x = s.x, y = s.y }
                charge(job, sec)
                local m = made(p)
                m.stumps = m.stumps + 1
                job.d.stumps = (job.d.stumps or 0) + 1
                bookDay(job, "Base.UnusableWood", 0)
            end
            return
        end
    end
    if unloaded then return pause(job, "part of the area is not loaded") end
    return pause(job, "nothing left to fell; the live job finishes the area")
end

-- the bodies NPC Crew has loaded now, and the trees foresters are felling live
local function loadedNow()
    local set, entries = {}, {}
    pcall(function() entries = BanditsNPC.Squad.Collect(nil) or {} end)
    for i = 1, #entries do
        local e = entries[i]
        if e.zombie and not e.away then set[e.zombie] = true end
    end
    return set, entries
end
local function stillHere(job, here)
    if not (job.z and here[job.z] and isFn(BanditBrain, "Get")) then return false end
    local b = nil
    pcall(function() b = BanditBrain.Get(job.z) end)
    return b == job.b
end

-- storage rope: 75's base read of her base (sliced over ticks, joined if one is under way)
local function prepare(job)
    local w = W()
    if not (w and isFn(w, "whenRead") and job.site) then job.readDone, job.phase = true, "run"; return end
    if job.asked then
        if msNow() - (job.askMs or 0) > CFG.READ_MS then job.readDone, job.phase, job.asked = true, "run", false end
        return
    end
    job.asked, job.askMs = true, msNow()
    w.whenRead(job.site, player0(), function(bc)                       -- 75's takeItem checks each item is still there
        job.asked = false
        job.bc = (type(bc) == "table") and bc or nil
        job.readDone, job.phase = true, "run"
    end, true)
end

onTick = function()
    local t0 = msNow()
    local ok, err = pcall(function()
        local job = Q[1]
        if not job then return end
        if job.phase == "read" then prepare(job); return end
        if t0 - (job.lastMs or -math.huge) < CFG.ACT_MS then return end
        local here, entries = loadedNow()
        if not stillHere(job, here) then return pause(job, "out of range again") end
        job.busy = busyTiles(entries)
        step(job)
        job.lastMs = msNow()
    end)
    if not ok then
        print(TAG .. "away work error: " .. tostring(err))
        local job = Q[1]
        if job then
            dropJob(job)                     -- her record keeps the rest; the next look carries on
            local p = job.rec and job.rec.pend
            if type(p) == "table" then
                p.errs = (tonumber(p.errs) or 0) + 1
                if p.errs >= 3 then          -- the same error at every look: the rest is dropped, not retried for a day
                    job.rec.pend = nil
                    print(TAG .. tostring(job.name) .. " (forester): the rest of the away time is dropped after 3 errors")
                end
            end
        end
    end
    local dt = msNow() - t0
    if dt > CFG.SLOW_MS then print(TAG .. "an away-work tick took " .. dt .. " ms") end
    if #Q == 0 then
        stopTicking()
        noteKing()
    end
end
M._tick = function() if onTick then onTick() end end

-- ---------- the ten-minute look ----------
-- she is back after a gap: the work hours to settle, saved before anything is felled
local function plan(rec, b, uid, jobNow, nowH)
    local was = rec.prog
    local away = nowH - rec.h
    local name = tostring(b.fullname or uid)
    if was ~= "NPCForest" then return end
    if jobNow ~= "NPCForest" then
        print(TAG .. name .. " (forester): " .. floor(away + EPS) .. " h away, nothing settled: the job changed to "
            .. tostring(jobNow))
        return
    end
    local mpd, tod = mpdNow(), todNow()
    if not (mpd and tod) then
        print(TAG .. name .. " (forester): " .. floor(away + EPS) .. " h away, nothing settled: the game clock can't be read")
        return
    end
    local off = tod - nowH
    local a = math.max(rec.h, nowH - CFG.CAP_H)
    local wh = M.workHours(a, nowH, off)
    if wh <= EPS then
        print(TAG .. name .. " (forester): " .. floor(away + EPS) .. " h away, all of it at night: nothing to settle")
        return
    end
    rec.pend = { from = a, to = nowH, cur = a, born = nowH, away = floor(away + EPS), off = off, mpd = mpd, wh = wh,
                 made = {}, loose = {}, skip = {} }
    print(TAG .. name .. " (forester): " .. floor(away + EPS) .. " h away, " .. string.format("%.1f", wh)
        .. " work hours to settle (" .. CFG.MORNING .. ":00-" .. CFG.NIGHT_FROM .. ":00"
        .. (a > rec.h + EPS and (", the last " .. floor(CFG.CAP_H / 24) .. " days") or "") .. ")")
end

local function queue(e, b, uid, rec)
    if QBY[uid] then return end
    local cu = CU()
    local site = nil
    if cu and isFn(cu, "siteOf") then pcall(function() site = cu.siteOf(e.zombie) end) end
    local p = rec.pend
    p.made = type(p.made) == "table" and p.made or {}
    p.loose = type(p.loose) == "table" and p.loose or {}
    p.skip = type(p.skip) == "table" and p.skip or {}
    local job = { uid = uid, b = b, z = e.zombie, rec = rec, p = p, name = tostring(b.fullname or uid), site = site,
                  phase = "run", d = {} }
    Q[#Q + 1] = job
    QBY[uid] = job
    startTicking()
end

function M.ready()
    if mpClient() then return false end
    local B = BanditsNPC
    local Fs = Fo()
    return type(B) == "table" and type(B.Squad) == "table" and isFn(B.Squad, "Collect") and isFn(B, "ChopBlow")
        and isFn(Fs, "ClearZone") and isFn(Fs, "WildTrees")
end

function M.watch()
    if not M.ready() then return end
    local d = store()
    local nowH = hoursNow()
    if not (d and nowH) then return end
    local entries = {}
    pcall(function() entries = BanditsNPC.Squad.Collect(nil) or {} end)
    for i = 1, #entries do
        local e = entries[i]
        if e.zombie and not e.away then
            local b = liveBrain(e)
            local uid = uidOf(b)
            if uid then
                uid = tostring(uid)
                local rec = type(d.m[uid]) == "table" and d.m[uid] or {}
                d.m[uid] = rec
                local prog = jobOf(b)
                local jobNow = (TRANSIENT[prog or ""] and rec.prog) or prog
                if tonumber(rec.h) and nowH - rec.h >= CFG.GAP_H - EPS and rec.pend == nil then
                    plan(rec, b, uid, jobNow, nowH)
                end
                rec.h = nowH                                   -- stamped: a second look never plans this gap again
                if not TRANSIENT[prog or ""] then rec.prog = prog end
                local p = rec.pend
                if type(p) == "table" then
                    if nowH - (tonumber(p.born) or nowH) > CFG.PEND_H + EPS then
                        local m = made(p)
                        print(TAG .. tostring(b.fullname or uid) .. " (forester): the rest of the away time is dropped "
                            .. CFG.PEND_H .. " h after the return (" .. m.trees .. " trees felled)")
                        rec.pend = nil
                    elseif jobNow ~= "NPCForest" then
                        print(TAG .. tostring(b.fullname or uid) .. " (forester): the rest is dropped: the job changed to "
                            .. tostring(jobNow))
                        rec.pend = nil
                    else
                        queue(e, b, uid, rec)
                    end
                end
            end
        end
    end
end

-- a game loaded: nothing queued from before (the saved records are picked up at the next look)
function M.reset()
    for i = #Q, 1, -1 do Q[i] = nil end
    for k in pairs(QBY) do QBY[k] = nil end
    for i = #done, 1, -1 do done[i] = nil end
    stopTicking()
end

if type(Events) == "table" and not mpClient() then
    pcall(function() Events.EveryTenMinutes.Add(function()
        local ok, err = pcall(M.watch)
        if not ok then print(TAG .. "away work look error: " .. tostring(err)) end
    end) end)
    pcall(function() Events.OnGameStart.Add(M.reset) end)
end
print("[EmpireQoL] Crew away work: a forester's missed felling is settled when back at work (at most "
    .. floor(CFG.CAP_H / 24) .. " days)")
