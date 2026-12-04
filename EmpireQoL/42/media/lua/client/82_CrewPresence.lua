-- Empire QoL - Crew presence (1 Dec 2026). Crew posted in the base come back while King is in the base, "Bring here"
-- no longer costs a worker their job, and a new recruit who settles in the base gets a job.
-- King: "i want to be as hands off as possible"
--
-- 1. MISSING AT A LOADED POST. NPC Crew (3.14.93.1) rebuilds a member who is missing from the world only when the player
--    stands within 25 tiles of their post (client/BanditsNPCPersistence.lua:9347 RESTORE_NEAR, :9512-9519 farAway). The
--    base is about 87 x 72 tiles, so a member posted across it stayed missing while King stood in the base (console
--    1 Dec: posts 36 and 42 tiles away stayed missing, near ones came back within 4 minutes). While King is inside an
--    Empire base (EmpireBases.activeBase), this file rebuilds a member whose post is inside that base, whose post square
--    is loaded, whose post is more than 25 tiles from King (nearer is NPC Crew's own sweep) and who has been missing on
--    every pass for 30 real seconds. It calls NPC Crew's own rebuild, P.BeginRestore (:5372), after the same old-id
--    parking the sweep does first (:9693-9706): the two steps of the sweep's rebuild (:9740) and of the roster card's
--    "Bring here" for a member with no body (P.Unstuck :10212-10225), without the 25-tile distance. RESTORE_NEAR is a
--    local inside P.Tick, so it can't be widened from outside; calling the door it guards is the smallest way round it.
--    BeginRestore keeps all its own checks: the warmup after loading, "already in the world", a neutral copy standing
--    there, a safe tile, and the copy net (OldGen scan, parked ids, RetireOrphans). Members NPC Crew handles itself are
--    skipped: followers, downed, riding or parking, pending. At most 2 rebuilds a pass, one pass at most every 5 real
--    seconds (on EveryOneMinute); 5 quick tries, then one a minute (7 below).
-- 2. BRING HERE. NPC Crew's "Bring here / unstick" (P.Unstuck, roster card :1215) sets a member who is in the world to
--    follow you (:10282), so a worker brought over lost their job. This file wraps P.Unstuck: when it turns a worker
--    (a job, relaxing, staying or guarding) into a follower, we note the job and put them back on it through NPC Crew's
--    own doors once they stand in a crew base (BanditsNPC.AtBase, BanditsNPC.lua:3673) and 20 real seconds have passed:
--    Production.SetAuto for a bench worker (Production.lua:6718, as 63 does), Interact.ApplyOrder for the other jobs
--    (Interact.lua:2513, NPC Crew's own "resume this order" door, used by Schedule.lua:2141 and :2197), Interact.SetOrder
--    for Stay and Guard (keeps the saved spot; ApplyOrder would open the tile cursor) and Interact.SendHome for relaxing
--    (Interact.lua:5911). A member Bring here REBUILDS (no body in the world) keeps their program (:10212-10225), so
--    there is nothing to put back.
-- 3. FOLLOWERS ON PURPOSE stay followers. Any order through Interact.SetOrder (the roster card's Follow :1300, the crew
--    wheel's Follow and Stay here, the fishing window's Follow) clears our note for that member: our own mark.
-- 4. NEW RECRUITS. NPC Crew starts every recruit following (Interact.lua:1128), so a recruit cannot enter the hourly
--    job pass until that follow order is released. A member recruited after this file first ran
--    (brain.tcRecruitHour, written only by Interact.Recruit :1124) who is still following and has stood in a crew base
--    for half an in-game hour is sent to relax there (Interact.SendHome with say = false, the door of "Relax at base",
--    OrderRelax :6124); 63's hourly pass then gives them a job. Once anyone gives them an order they are never touched.
-- 5. THE WINDOW ROW. M.row (one hook line in 76 workerRows) says "following you, so no job" with a "Give a job" button
--    (relax at the base, then 63's idle-crew pass), and "back to <job> once at the base"
--    with a "Back to work" button for a member Bring here turned into a follower.
--
-- Console: one "[EmpireCrewPresence]" line per post moved, per rebuild try (after 5 tries only when the reason changes),
-- per Bring here noted, per job put back or not, per recruit sent. Single player only. Saved: ModData "EmpireCrewPresence" (the Bring here notes and the order marks).
--
-- 6. POSTS NOBODY CAN STAND ON (2 Dec 2026). King: "and many npc are missing didn't we say we fix this". Console 2 Dec:
--    six members posted on upstairs beds (6116,5248,1 for three of them, 6116,5250,1 for two, 6083,5260,1) were refused
--    five times each with no reason, while members posted on open floor came back. NPC Crew writes a member's post as the
--    tile their body stands on (postFor, Persistence:776-805); a sleeper's resolves to Stay with no spot (the sleep
--    block, Schedule.lua:1890-2010), so the post is the bed tile. BeginRestore builds only on a safe square
--    (Nav.IsSafeSquare: free, a floor, not a station piece) and a bed is not free; its one fallback, vanilla
--    AdjacentFreeTileFinder.Find, tries the four tiles beside it with canStand only and keeps the one nearest King, and
--    when that one is not safe either it returns a bare false (Persistence:5668-5677, "nowhere safe to stand"). Its own
--    sweep fails the same way within 25 tiles and gives up after 30 tries (:9680, :9742).
--    Now, on every pass (inside a base or not), a missing member whose post square is loaded but is not safe, or holds
--    someone, or is the post of another missing member, gets a new post: the nearest free floor within 4 tiles, found by
--    stepping out of bad furniture with isBlockedTo, then only between floor tiles canReachTo says are connected (no
--    wall, no closed door, same level), and never a tile another missing member already holds. The post stays moved
--    (it is only where NPC Crew rebuilds
--    them; P.Record writes it again from the body once they are back), so NPC Crew's own sweep and Bring here use it too.
--    One console line per move. Downed, riding, followers, pending: untouched (NPC Crew and 83 handle those).
-- 7. NOT BACK AFTER 5 TRIES. Each refusal line now says why in plain words: BeginRestore's own reason ("warmup",
--    "alreadyhere", "neutralhere"), or for its bare false what it looked at (no safe floor at the post, else NPC Crew
--    could not make the body: createZombie, id 0 or an id taken, :5690-5754). After 5 quick tries (one a pass) it tries
--    once a minute for as long as King is in the base, one console line when it switches and one more only when the
--    reason changes. The crew window's card for them says "Not back: <why>" with a "Bring here" button (NPC Crew's
--    P.Unstuck: builds them next to King, job kept), through a wrapper on 76's awayRow (76 calls M.awayRow through its
--    table). A member within 25 tiles (NPC Crew's sweep builds after 8 s) or taken at save (its sweep builds them at any
--    table). For the common "no safe floor by the post" case, the fifth refusal automatically uses the same Unstuck
--    rebuild next to King and keeps the job; the button remains for cooldowns or refusal reasons that must not be
--    overridden. A member within 25 tiles (NPC Crew's sweep builds after 8 s) or taken at save (its sweep builds them at
--    any distance) gets our try too once they have been missing 90 s: the sweep may have spent its 30 tries on a bad post.
-- 8. BRING HERE ON A SLEEPER. NPC Crew's Bring here wakes them (program follow, routineTask off) and its shift plan does
--    not send them to bed again in the same night block (Schedule.Apply, :2262-2275). A member brought while their shift
--    plan's block is Sleep (81's night plan or one King made) is noted "bed": once they stand in a crew base for 20 s and
--    it is still the sleep block, Schedule.ApplyBlock (the Orders tab's "Test now", :2066) sends them back to bed. In the
--    morning the note goes and the plan's day block (81's morning switch-off) gives the job back.
--
-- UNVERIFIED in game: that a body rebuilt by BeginRestore past 25 tiles never meets a second copy re-made by Bandits'
-- population (NPC Crew's copy net is built for exactly this and "Bring here" rebuilds at any distance, but only the game
-- shows it); that EmpireBases.activeBase and NPC Crew's AtBase agree on where the base is; the 30 s and 20 s waits; that
-- IsoGridSquare.canReachTo and isFree(true) answer in the game as the bytecode reads (a tile beside a bed, through an
-- open door; a tile with someone on it); that a member rebuilt beside their bed at night walks back into it.

EmpireCrewPresence = EmpireCrewPresence or {}
local M = EmpireCrewPresence

local TAG = "[EmpireCrewPresence] "
local STORE = "EmpireCrewPresence"

M.CFG = {
    PASS_MS = 5000,       -- one pass at most every 5 real seconds
    START_MS = 30000,     -- nothing in the first 30 real seconds after the game starts
    MISSING_MS = 30000,   -- missing on every pass this long, at a loaded post, before a rebuild
    PER_PASS = 2,         -- rebuilds per pass
    TRIES = 5,            -- quick rebuild tries (one a pass), then one a minute
    SLOW_MS = 60000,      -- after the quick tries: one try a minute while King is in the base
    NEAR = 25,            -- NPC Crew's RESTORE_NEAR: inside it, NPC Crew's own sweep rebuilds them
    NEAR_MS = 90000,      -- inside it (or taken at save), our try only once they have been missing this long
    RADIUS = 4,           -- a post nobody can stand on moves to the nearest free floor within this many tiles
    BRING_MS = 20000,     -- after Bring here: back to work once in a crew base and this long has passed
    NEW_HOURS = 0.5,      -- a new recruit in a crew base this long (in-game hours) is sent to relax there
    MAX = 40,             -- members looked at per pass
}
local CFG = M.CFG

M.miss = {}       -- [uid] = { since, last, seen, tries, lastTry, lastWhy, saidStuck }   (session)
M.stuck = {}      -- [uid] = { why, what, tries }: not back after the quick tries (the crew window's card reads it)   (session)
M.newAt = {}      -- [uid] = world hours they were first seen in a crew base, still new   (session)
M.saidNew = {}    -- [uid] = true once a refused Send home for a new recruit has been said   (session)
M.lastPass = nil
M.startMs = nil
M._ours = false   -- true while this file gives an order itself (our SetOrder wrapper then ignores it)

-- what we put back, and what the console and the window call it
local RESTORE = { NPCWork = true, NPCHaul = true, NPCFarm = true, NPCLivestock = true, NPCFish = true, NPCForest = true,
    NPCWater = true, NPCBoil = true, NPCStay = true, NPCGuard = true, NPCRelax = true }
local WORD = { NPCWork = "their bench", NPCHaul = "sorting", NPCFarm = "farming", NPCLivestock = "animal keeping",
    NPCFish = "fishing", NPCForest = "forestry", NPCWater = "water carrying", NPCBoil = "boiling water",
    NPCStay = "staying put", NPCGuard = "guarding", NPCRelax = "relaxing at the base", NPCCompanion = "following you",
    NPCLoot = "a loot run", NPCCorpse = "corpse duty", sleep = "bed" }
local FOLLOW = { NPCCompanion = true, NPCCorpse = true, NPCLoot = true }   -- their post is the player (Persistence:9481)
local TRANSIENT = { NPCRoutine = true, NPCDowned = true, NPCAnimPlay = true }   -- BanditsNPC.TRANSIENT_PROGRAMS
local REFUSE = { down = "is down: help them up first", riding = "is riding with you", gone = "is not in the world right now",
    nobase = "has no crew base to go to", notmine = "is not in your crew" }
-- why NPC Crew did not rebuild them, in plain words (BeginRestore's own reasons, and ours for its bare false)
local WHY = { warmup = "the game is still loading the crew", alreadyhere = "NPC Crew sees their body in the world already",
    neutralhere = "a copy of them that left your crew stands there", notile = "no free floor by their post",
    nobody = "NPC Crew could not make their body", dying = "they just died" }
-- what King can do about it (the card's line beside the Bring here button)
local WHAT = { notile = "Clear a spot by their post, or press Bring here." }
local DIRS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

local floor, sqrt = math.floor, math.sqrt

local function isFn(t, k) return type(t) == "table" and type(t[k]) == "function" end
local function say(s) print(TAG .. s) end
local function word(prog) return WORD[prog or ""] or tostring(prog or "?") end

local function singlePlayer()
    local mp = true
    pcall(function() mp = (isClient() == true) or (isServer() == true) end)
    return not mp
end

local function nowMs()
    local t = 0
    pcall(function() t = getTimestampMs() end)
    return tonumber(t) or 0
end

local function nowHours()
    local h = nil
    pcall(function() h = getGameTime():getWorldAgeHours() end)
    return tonumber(h)
end

-- NPC Crew's doors, or nil when any is missing
local function api()
    local B = BanditsNPC
    if type(B) ~= "table" or type(BanditBrain) ~= "table" then return nil end
    local P, I = B.Persistence, B.Interact
    if not (isFn(B, "IsMine") and isFn(B, "ResolvedProgram") and isFn(B, "AtBase")) then return nil end
    if not (isFn(P, "LoadedOf") and isFn(P, "BeginRestore")) then return nil end
    if not (isFn(I, "SetOrder") and isFn(I, "ApplyOrder") and isFn(I, "SendHome")) then return nil end
    return { B = B, P = P, I = I, Base = B.Base, Prod = B.Production }
end

-- our saved notes: brought[uid] = { prog, name, ms, hour }; done[uid] = { why, rh } (rh = the recruit hour it applies to)
local function store()
    local d = nil
    pcall(function() d = ModData.getOrCreate(STORE) end)
    if type(d) ~= "table" then return nil end
    if type(d.brought) ~= "table" then d.brought = {} end
    if type(d.done) ~= "table" then d.done = {} end
    return d
end
M.store = store

-- NPC Crew's roster, mine only: { uid = entry }. ModData.get, never getOrCreate: this file must not create it.
local function rosterMine(a)
    local out, n = {}, 0
    local ok = pcall(function()
        if ModData.exists and not ModData.exists("TrueCompanionsRoster") then return end
        local r = ModData.get("TrueCompanionsRoster")
        for uid, entry in pairs(r or {}) do
            local b = type(entry) == "table" and entry.brain or nil
            if type(b) == "table" and n < CFG.MAX and a.B.IsMine(b) then
                n = n + 1
                out[uid] = entry
            end
        end
    end)
    if not ok then return nil end
    return out
end

-- one live body per uid (NPC Crew's own lookup, old generations left out: Persistence:4562)
local function liveOf(a, set)
    local out = {}
    pcall(function()
        local l = a.P.LoadedOf(set) or {}
        for uid, zs in pairs(l) do
            local z = type(zs) == "table" and zs[1] or nil
            if z then out[uid] = z end
        end
    end)
    return out
end

local function brainOf(z)
    local b = nil
    if z then pcall(function() b = BanditBrain.Get(z) end) end
    return type(b) == "table" and b or nil
end

local function rawProg(b) return type(b) == "table" and type(b.program) == "table" and b.program.name or nil end

local function atBase(a, z)
    local site, ok = nil, false
    pcall(function() site, ok = a.B.AtBase(z) end)
    return ok == true, site
end

local function siteFor(a, z)
    local s = nil
    if isFn(a.Base, "SiteFor") then pcall(function() s = a.Base.SiteFor(z) end) end
    if not s then local _, s2 = atBase(a, z); s = s2 end
    return s
end

local function nameOf(b, uid) return tostring((type(b) == "table" and b.fullname) or uid or "?") end

local function inRect(x, y, r)
    return x >= math.min(r.x1, r.x2) and x <= math.max(r.x1, r.x2) and y >= math.min(r.y1, r.y2) and y <= math.max(r.y1, r.y2)
end

local function activeBase(player)
    local r = nil
    pcall(function() r = EmpireBases and EmpireBases.activeBase and EmpireBases.activeBase(player) end)
    if type(r) == "table" and tonumber(r.x1) and tonumber(r.x2) and tonumber(r.y1) and tonumber(r.y2) then return r end
    return nil
end

-- give an order ourselves (our SetOrder wrapper leaves it alone)
local function ours(f, ...)
    M._ours = true
    local ok, r1, r2 = pcall(f, ...)
    M._ours = false
    if not ok then return false, "NPC Crew's door failed: " .. tostring(r1) end
    return r1, r2
end

-- ---------- 2. Bring here ----------

-- their shift plan's block now is Sleep (81's night plan or one King made): true and the block (Schedule.lua:140)
local function sleepTime(a, b)
    local S = a.B.Schedule
    if not (isFn(S, "BlockForHour") and type(b) == "table" and type(b.schedule) == "table") then return false end
    local sch = b.schedule
    if sch.enabled ~= true or type(sch.blocks) ~= "table" then return false end
    local idx = nil
    pcall(function() idx = S.BlockForHour(getGameTime():getHour()) end)
    local blk = idx and sch.blocks[idx]
    return type(blk) == "table" and blk.type == "sleep", idx
end

-- back on their job through NPC Crew's doors; true, or false and why
local function putBack(a, z, prog)
    local b = brainOf(z)
    if not b then return false, "not in the world" end
    if prog == "sleep" then
        local on, idx = sleepTime(a, b)
        if not on then return false, "morning came" end
        if not isFn(a.B.Schedule, "ApplyBlock") then return false, "NPC Crew's shift plan isn't loaded" end
        ours(a.B.Schedule.ApplyBlock, z, idx)            -- the Orders tab's "Test now": the sleep block again
        local now = rawProg(brainOf(z))
        if now == "NPCRoutine" or now == "NPCStay" then return true end   -- Stay: no bed found, they stay put the night
        return false, "NPC Crew left them on " .. word(now)
    elseif prog == "NPCWork" then
        if not isFn(a.Prod, "SetAuto") then return false, "NPC Crew's production isn't loaded" end
        local on, msg = ours(a.Prod.SetAuto, z, true)
        if on ~= true then return false, tostring(msg ~= "" and msg or "their bench isn't set up") end
    elseif prog == "NPCStay" or prog == "NPCGuard" then
        if prog == "NPCStay" and type(b.stayPos) ~= "table" then return false, "no stay spot saved" end
        if prog == "NPCGuard" and type(b.guardA) ~= "table" then return false, "no guard spot saved" end
        ours(a.I.SetOrder, z, prog)
    elseif prog == "NPCRelax" then
        local ok, why = ours(a.I.SendHome, z, siteFor(a, z), false)
        if ok ~= true then return false, REFUSE[why or ""] or tostring(why) end
    else
        ours(a.I.ApplyOrder, z, prog)
    end
    local now = rawProg(brainOf(z))
    if now == prog then return true end
    return false, "NPC Crew left them on " .. word(now)
end

-- P.Unstuck wrapper, before the call: a worker in the world, what they are doing
function M.beforeBring(uid)
    if not singlePlayer() then return nil end
    local a = api()
    if not a or uid == nil then return nil end
    local z = liveOf(a, { [uid] = true })[uid]
    local b = z and brainOf(z)
    if not b or b.downed then return nil end          -- no body: Bring here rebuilds them and keeps their program
    if sleepTime(a, b) then return { prog = "sleep", name = nameOf(b, uid) } end   -- asleep (or due): back to bed
    local prog = a.B.ResolvedProgram(b)
    if not RESTORE[prog] then return nil end
    return { prog = prog, name = nameOf(b, uid) }
end

-- after: NPC Crew moved them and set them to follow you -> note it
function M.afterBring(uid, rec, ok)
    if ok ~= true or type(rec) ~= "table" then return end
    local a = api()
    local d = store()
    if not (a and d) then return end
    local z = liveOf(a, { [uid] = true })[uid]
    if rawProg(z and brainOf(z)) ~= "NPCCompanion" then return end
    d.brought[uid] = { prog = rec.prog, name = rec.name, ms = nowMs(), hour = nowHours() }
    say(rec.name .. ": Bring here set them to follow you; back to " .. word(rec.prog)
        .. " once they stand in a crew base (press Follow on their card to keep them following)")
end

-- the job back now (the window's Back to work button); true, or false and why
function M.backToWork(uid, z)
    local a, d = api(), store()
    if not (a and d) then return false, "NPC Crew isn't loaded" end
    local rec = d.brought[uid]
    if type(rec) ~= "table" then return false, "nothing to go back to" end
    z = z or liveOf(a, { [uid] = true })[uid]
    if not z then return false, tostring(rec.name) .. " is out of range: go near them first" end
    d.brought[uid] = nil
    local ok, why = putBack(a, z, rec.prog)
    if ok then
        say(tostring(rec.name) .. ": back to " .. word(rec.prog) .. " after Bring here")
        return true, tostring(rec.name) .. " is back to " .. word(rec.prog)
    end
    say(tostring(rec.name) .. ": not put back to " .. word(rec.prog) .. " after Bring here (" .. tostring(why)
        .. "); they keep following you")
    return false, tostring(rec.name) .. ": " .. tostring(why)
end

-- 20 s since the bring (a clock that went backwards counts as waited)
local function waited(now, at)
    local age = now - (tonumber(at) or 0)
    return age < 0 or age >= CFG.BRING_MS
end

local function restoreBrought(a, d, mine, live)
    local now = nowMs()
    for uid, rec in pairs(d.brought) do
        if not mine[uid] or type(rec) ~= "table" then
            d.brought[uid] = nil
        else
            local z = live[uid]
            local b = z and brainOf(z)
            local raw = rawProg(b)
            if rec.prog == "sleep" and b and not sleepTime(a, b) then
                d.brought[uid] = nil
                say(tostring(rec.name) .. ": morning came, so not put back to bed; their shift plan's day block gives the job back")
            elseif b and raw ~= "NPCCompanion" and not TRANSIENT[raw or ""] then
                d.brought[uid] = nil
                say(tostring(rec.name) .. ": now " .. word(raw) .. " by another order, so not put back to "
                    .. word(rec.prog))
            elseif b and raw == "NPCCompanion" and not b.downed and waited(now, rec.ms) and atBase(a, z) then
                M.backToWork(uid, z)
            end
        end
    end
end

-- ---------- 3. orders by hand ----------
-- any Interact.SetOrder that is not ours: the member stays as ordered (our Bring here note goes, a new recruit is theirs)
function M.handOrder(z, prog)
    local b = brainOf(z)
    local uid = b and b.npcUid
    local d = store()
    if uid == nil or not d then return end
    local J = EmpireCrewJobs
    if isFn(J, "handOrder") then pcall(J.handOrder, uid, prog) end
    local rec = d.brought[uid]
    if type(rec) == "table" then
        d.brought[uid] = nil
        say(nameOf(b, uid) .. ": given " .. word(prog) .. " by hand, so not put back to " .. word(rec.prog))
    end
    d.done[uid] = { why = "hand", rh = tonumber(b.tcRecruitHour) or 0 }
    M.newAt[uid] = nil
end

-- ---------- 4. new recruits ----------
local function isNew(d, b, uid)
    local rh = tonumber(b.tcRecruitHour)
    if not (rh and tonumber(d.init) and rh >= d.init) then return false end
    local dn = d.done[uid]
    return not (type(dn) == "table" and dn.rh == rh)
end
M.isNew = function(uid, b) local d = store(); return d ~= nil and type(b) == "table" and isNew(d, b, uid) end

local function newcomers(a, d, mine, live)
    local hours = nowHours()
    for uid, entry in pairs(mine) do
        local z = live[uid]
        local b = z and brainOf(z)
        if not (b and isNew(d, b, uid)) then
            M.newAt[uid] = nil
        else
            local raw = rawProg(b)
            if raw ~= "NPCCompanion" then
                if not TRANSIENT[raw or ""] then      -- someone gave them an order: theirs from now on
                    d.done[uid] = { why = "ordered", rh = tonumber(b.tcRecruitHour) }
                    M.newAt[uid] = nil
                end
            elseif b.downed or d.brought[uid] or not atBase(a, z) or not hours then
                M.newAt[uid] = nil
            else
                M.newAt[uid] = M.newAt[uid] or hours
                if hours - M.newAt[uid] >= CFG.NEW_HOURS then
                    local ok, why = ours(a.I.SendHome, z, siteFor(a, z), false)
                    M.newAt[uid] = nil
                    if ok == true then
                        d.done[uid] = { why = "sent", rh = tonumber(b.tcRecruitHour) }
                        say(nameOf(b, uid) .. ": new recruit, in the base for " .. floor(CFG.NEW_HOURS * 60 + 0.5)
                            .. " min with no job: sent to relax at the base, so the crew job pass gives them a job")
                    elseif not M.saidNew[uid] then          -- tried again every half hour, said once a session
                        M.saidNew[uid] = true
                        say(nameOf(b, uid) .. ": new recruit, not sent to relax at the base: "
                            .. (REFUSE[why or ""] or tostring(why)))
                    end
                end
            end
        end
    end
end

-- ---------- 1. missing at a loaded post ----------
-- true when nobody should rebuild them now: NPC Crew handles them another way (a follower's post is the player)
local function leaveAlone(a, uid, entry)
    local b = entry.brain
    if entry.dismissed or entry.riding or entry.loggedOut or b.downed then return true end
    local prog = nil
    pcall(function() prog = a.B.ResolvedProgram(b) end)
    if FOLLOW[prog or "NPCCompanion"] then return true end
    local skip = false
    pcall(function()
        if (a.P.pending and a.P.pending[uid]) or (a.P.awaiting and a.P.awaiting[uid]) then skip = true end
        if isFn(a.P, "IsRidingOrParking") and a.P.IsRidingOrParking(uid) then skip = true end
    end)
    return skip
end

-- Bandits took their body at save: NPC Crew's sweep rebuilds them at any distance (Persistence:9506-9512)
local function takenAtSave(a, entry)
    local t = false
    pcall(function() t = isFn(a.P, "TakenAtSave") and a.P.TakenAtSave(entry) and true or false end)
    return t
end

local function keyOf(x, y, z) return x .. "," .. y .. "," .. z end

local function squareAt(x, y, z)
    local sq = nil
    pcall(function() sq = getCell():getGridSquare(x, y, z) end)
    return sq
end

-- NPC Crew's own test for a square to build on (Nav.IsSafeSquare, BanditsNPCNav.lua:68: free, a floor, not a station
-- piece). A bed is not free.
local function safe(a, sq)
    local ok = false
    if sq and isFn(a.B.Nav, "IsSafeSquare") then pcall(function() ok = a.B.Nav.IsSafeSquare(sq) == true end) end
    return ok
end

-- nobody standing on it: isFree(true) also counts what moves (a crew member, a zombie, you)
local function empty(sq)
    local ok = false
    pcall(function() ok = sq:isFree(true) == true end)
    return ok
end

local function free(a, sq) return safe(a, sq) and empty(sq) end

-- the nearest free floor to a post. A furniture tile cannot be used as a pathfinding origin in the real game (a bed's
-- canReachTo is false even for the clear floor beside it), so the first step out of an unsafe post accepts an adjacent
-- safe square. From that first floor tile onward it follows canReachTo and never crosses a wall or closed door.
-- The search stays on the same level, inside RADIUS, and never returns a tile in taken. Nil when there is none.
local function freeTile(a, x, y, z, taken)
    local start = squareAt(x, y, z)
    if not start then return nil end
    local unsafeStart = not safe(a, start)
    local R = CFG.RADIUS
    local queue, head, seen = { start }, 1, { [keyOf(x, y, z)] = true }
    while head <= #queue do
        local sq = queue[head]
        head = head + 1
        local sx, sy = sq:getX(), sq:getY()
        for i = 1, #DIRS do
            local nx, ny = sx + DIRS[i][1], sy + DIRS[i][2]
            local k = keyOf(nx, ny, z)
            if not seen[k] and math.abs(nx - x) <= R and math.abs(ny - y) <= R then
                local n = squareAt(nx, ny, z)
                local reach = false
                if n then
                    if unsafeStart and sq == start then
                        local blocked, asked = false, false
                        pcall(function() blocked, asked = sq:isBlockedTo(n) == true, true end)
                        reach = asked and not blocked
                    else pcall(function() reach = sq:canReachTo(n) == true end) end
                end
                if reach and safe(a, n) then
                    seen[k] = true
                    if not taken[k] and empty(n) then return n end
                    queue[#queue + 1] = n
                end
            end
        end
    end
    return nil
end

-- 6. a missing member's post nobody can be built on (a bed), that someone stands on, or that another missing member
-- holds: moved for good to the nearest free floor. Runs every pass, inside a base or not (NPC Crew's own sweep and Bring
-- here read the same post).
local function fixPosts(a, mine, live)
    if not isFn(a.B.Nav, "IsSafeSquare") then return end
    local list = {}
    for uid, entry in pairs(mine) do
        local p = type(entry.post) == "table" and entry.post or nil
        local x, y = p and tonumber(p.x), p and tonumber(p.y)
        if not live[uid] and x and y and not leaveAlone(a, uid, entry) then
            local z = floor(tonumber(p.z) or 0)
            local sq = squareAt(x, y, z)
            if sq then list[#list + 1] = { uid = uid, entry = entry, x = x, y = y, z = z, sq = sq } end
        end
    end
    table.sort(list, function(p, q) return tostring(p.uid) < tostring(q.uid) end)
    local taken, move = {}, {}
    for _, c in ipairs(list) do
        local k = keyOf(c.x, c.y, c.z)
        if not taken[k] and free(a, c.sq) then taken[k] = c.uid else move[#move + 1] = c end
    end
    for _, c in ipairs(move) do
        local was = keyOf(c.x, c.y, c.z)
        local other = taken[was] and mine[taken[was]]
        local why = (not safe(a, c.sq)) and "is not free floor (a bed or other furniture)"
            or (other and ("is also " .. nameOf(other.brain, taken[was]) .. "'s post"))
            or "has someone standing on it"
        local n = nil
        pcall(function() n = freeTile(a, c.x, c.y, c.z, taken) end)
        if n then
            local nx, ny, nz = n:getX(), n:getY(), n:getZ()
            taken[keyOf(nx, ny, nz)] = c.uid
            c.entry.post = { x = nx, y = ny, z = nz }
            say(nameOf(c.entry.brain, c.uid) .. ": post " .. was .. " " .. why .. "; moved to " .. keyOf(nx, ny, nz)
                .. ", the nearest free floor, so NPC Crew can rebuild them there")
        end
    end
end

-- why BeginRestore said no: its own reason, or for its bare false what it looked at (Persistence:5665-5754). Returns
-- NPC Crew's answer as given, the plain words and the key.
local function reasonOf(a, entry, okC, res, why)
    if not okC then return "error: " .. tostring(res), "NPC Crew's rebuild hit an error", "error" end
    if why ~= nil then return tostring(why), WHY[tostring(why)] or ("NPC Crew said " .. tostring(why)), tostring(why) end
    local p = type(entry.post) == "table" and entry.post or {}
    local sq = squareAt(tonumber(p.x), tonumber(p.y), floor(tonumber(p.z) or 0))
    if not safe(a, sq) then return "no, with no reason", WHY.notile, "notile" end
    return "no, with no reason", WHY.nobody, "nobody"
end

local function rebuild(a, player, rect, mine, live)
    local warm = false
    pcall(function() warm = isFn(a.P, "InWarmup") and a.P.InWarmup() == true end)
    if warm then return end                                     -- BeginRestore would only say "warmup"
    local now = nowMs()
    local px, py = player:getX(), player:getY()
    local built = 0
    for uid, entry in pairs(mine) do
        local b = entry.brain
        local m = M.miss[uid]
        local post = type(entry.post) == "table" and entry.post or nil
        local x, y, zz = post and tonumber(post.x), post and tonumber(post.y), post and (tonumber(post.z) or 0)
        local d, ok, sweep = 0, false, false
        if live[uid] then
            M.miss[uid], M.stuck[uid] = nil, nil                -- in the world: a later miss starts afresh
            m = nil
        elseif x and y and not leaveAlone(a, uid, entry) then
            d = sqrt((px - (x + 0.5)) ^ 2 + (py - (y + 0.5)) ^ 2)
            local loaded = false
            pcall(function() loaded = getCell():getGridSquare(x, y, zz) ~= nil end)
            ok = inRect(x, y, rect) and loaded
            sweep = d <= CFG.NEAR or takenAtSave(a, entry)     -- NPC Crew's own sweep has them first
        end
        if not ok then
            if m then m.since, m.seen = nil, 0 end
            M.stuck[uid] = nil
        else
            if not m then m = { tries = 0, seen = 0 }; M.miss[uid] = m end
            if not m.since or now - (m.last or 0) > 3 * CFG.PASS_MS then m.since, m.seen = now, 0 end
            m.last, m.seen = now, m.seen + 1
            local due = m.seen >= 2 and now - m.since >= (sweep and CFG.NEAR_MS or CFG.MISSING_MS)
            local slow = m.tries < CFG.TRIES or now - (m.lastTry or 0) >= CFG.SLOW_MS
            if due and slow and built < CFG.PER_PASS then
                built = built + 1
                m.tries = m.tries + 1
                m.lastTry = now
                local name = nameOf(b, uid)
                local where = "post " .. x .. "," .. y .. "," .. zz .. " (" .. floor(d + 0.5)
                    .. " tiles from you, inside the base, post loaded, missing " .. floor((now - m.since) / 1000 + 0.5) .. " s)"
                -- the sweep's own step before its rebuild (Persistence:9693-9706): park the old body's id
                pcall(function()
                    local oid = b.id
                    if oid ~= nil and oid ~= 0 then
                        entry.parkedIds = entry.parkedIds or {}
                        local dup = false
                        for i = 1, #entry.parkedIds do if entry.parkedIds[i] == oid then dup = true end end
                        if not dup then entry.parkedIds[#entry.parkedIds + 1] = oid end
                    end
                end)
                local okC, res, why = pcall(a.P.BeginRestore, uid, entry)
                if okC and res == true then
                    m.since, m.seen = nil, 0
                    M.stuck[uid] = nil
                    say(name .. ": rebuilt at their " .. where .. (m.tries > 1 and (" after " .. m.tries .. " tries") or "")
                        .. "; " .. (sweep and ("NPC Crew's own sweep had not brought them back in " .. floor(CFG.NEAR_MS / 1000)
                            .. " s") or ("NPC Crew rebuilds only within " .. CFG.NEAR .. " tiles")))
                else
                    local ans, plain, key = reasonOf(a, entry, okC, res, why)
                    if m.tries <= CFG.TRIES or plain ~= m.lastWhy then
                        say(name .. ": not rebuilt at their " .. where .. ": " .. plain .. " (NPC Crew's answer: " .. ans
                            .. "; try " .. m.tries .. ")")
                    end
                    m.lastWhy = plain
                    if m.tries >= CFG.TRIES then
                        -- A bad saved post is an internal recovery problem, not a chore for King. If no nearby floor
                        -- exists after the quick retries, use NPC Crew's own Bring-here rebuild automatically. It keeps
                        -- the saved job when there is no body (the same door as the card button). Other refusal reasons
                        -- such as a neutral duplicate still stay visible and are never overridden.
                        local brought = false
                        if key == "notile" and not m.autoBring and isFn(a.P, "Unstuck") then
                            m.autoBring = true
                            local okU, rU = pcall(a.P.Unstuck, uid)
                            brought = okU and rU == true
                            if brought then
                                M.stuck[uid], M.miss[uid] = nil, nil
                                say(name .. ": no usable floor by their saved post after " .. m.tries
                                    .. " tries; rebuilt next to you automatically, job kept")
                            end
                        end
                        if not brought then
                            M.stuck[uid] = { why = plain, what = WHAT[key] or "Press Bring here.", tries = m.tries }
                            if not m.saidStuck then
                                m.saidStuck = true
                                say(name .. ": not back after " .. m.tries .. " tries (" .. plain .. "). Trying again every "
                                    .. floor(CFG.SLOW_MS / 1000) .. " s while you are in the base; Bring here on their card in"
                                    .. " the crew window builds them next to you")
                            end
                        end
                    end
                end
            end
        end
    end
end

-- 7. the crew window's card for a member with no body (76's awayRow, wrapped): not back after the quick tries, why, and
-- NPC Crew's Bring here
function M.bringHere(uid)
    if not singlePlayer() then return false, "Crew jobs work in single player only" end
    local a = api()
    if not (a and isFn(a.P, "Unstuck")) then return false, "NPC Crew isn't loaded" end
    local entry = (rosterMine(a) or {})[uid]
    local name = nameOf(entry and entry.brain, uid)
    local ok, r1, r2 = pcall(a.P.Unstuck, uid)
    if ok and r1 == true then
        M.stuck[uid], M.miss[uid] = nil, nil
        say(name .. ": Bring here from the crew window: built next to you")
        return true, name .. " is back, next to you"
    end
    local why = ok and r2 or ("error: " .. tostring(r1))
    if why == "cooldown" then return false, "Bring here was just used on " .. name .. ": try again in a minute" end
    return false, name .. ": Bring here didn't work (" .. (WHY[tostring(why or "")] or tostring(why or "no reason given")) .. ")"
end

function M.awayStuck(row, uid)
    local s = M.stuck[uid]
    if type(row) ~= "table" or type(s) ~= "table" or row.fix then return end
    row.missing = true
    row.where = "Not back: " .. s.why
    row.status = "not back: " .. s.why .. ". " .. s.what
    row.tip = "Tried " .. s.tries .. " times to bring them back at their post. Tries again every minute while you're in the base."
    row.fix = { key = "presence", label = "Bring here", anyRange = true,
                tip = "NPC Crew's Bring here: builds them next to you. They keep their job.",
                run = function() return M.bringHere(uid) end }
end

-- ---------- the pass ----------
function M.pass()
    if not singlePlayer() then return end
    local a = api()
    if not a then return end
    local player = nil
    pcall(function() player = getSpecificPlayer(0) end)
    if not player then return end
    local d = store()
    local mine = rosterMine(a)
    if not (d and mine) then return end
    if not tonumber(d.init) then d.init = nowHours() end   -- members recruited before this are never "new"
    local set, any = {}, false
    for uid in pairs(mine) do set[uid] = true; any = true end
    local live = any and liveOf(a, set) or {}
    restoreBrought(a, d, mine, live)
    newcomers(a, d, mine, live)
    local warm = false
    pcall(function() warm = isFn(a.P, "InWarmup") and a.P.InWarmup() == true end)
    if not warm then fixPosts(a, mine, live) end
    local rect = activeBase(player)
    if rect then rebuild(a, player, rect, mine, live) else M.miss, M.stuck = {}, {} end
end

-- wraps NPC Crew's P.Unstuck and Interact.SetOrder, and 76's awayRow, once each (again if something replaced them)
function M.install()
    local B = BanditsNPC
    local P = type(B) == "table" and B.Persistence or nil
    local I = type(B) == "table" and B.Interact or nil
    if isFn(P, "Unstuck") and P.Unstuck ~= M._unstuck then
        local orig = P.Unstuck
        M._unstuck = function(uid, ...)
            local rec = nil
            pcall(function() rec = M.beforeBring(uid) end)
            local r1, r2, r3, r4 = orig(uid, ...)
            if rec then pcall(M.afterBring, uid, rec, r1) end
            return r1, r2, r3, r4
        end
        P.Unstuck = M._unstuck
    end
    if isFn(I, "SetOrder") and I.SetOrder ~= M._setOrder then
        local orig = I.SetOrder
        M._setOrder = function(z, prog, ...)
            if not M._ours then pcall(M.handOrder, z, prog) end
            return orig(z, prog, ...)
        end
        I.SetOrder = M._setOrder
    end
    local E = EmpireCrewEconomy                     -- 76 calls M.awayRow through its table (workerRows)
    if isFn(E, "awayRow") and E.awayRow ~= M._awayRow then
        local orig = E.awayRow
        M._awayRow = function(row, uid, ...)
            local r = orig(row, uid, ...)
            pcall(M.awayStuck, row, uid)
            return r
        end
        E.awayRow = M._awayRow
    end
end

function M.tick()
    local now = nowMs()
    if not M.startMs then M.startMs = now end
    if now - M.startMs < CFG.START_MS then return end
    if M.lastPass and now - M.lastPass < CFG.PASS_MS and now >= M.lastPass then return end
    M.lastPass = now
    pcall(M.install)
    local ok, err = pcall(M.pass)
    if not ok then print(TAG .. "pass error: " .. tostring(err)) end
end

-- ---------- 5. the window row (76 workerRows calls this for every row) ----------
-- "Give a job": relax at the base (NPC Crew's Send home), then 63's relaxing-crew pass, the hourly one, right away
function M.giveJob(player, z)
    if not singlePlayer() then return false, "Crew jobs work in single player only" end
    local a = api()
    if not a then return false, "NPC Crew isn't loaded" end
    local b = brainOf(z)
    if not b then return false, "not in the world" end
    local uid, name = b.npcUid, nameOf(b, b.npcUid)
    local ok, why = ours(a.I.SendHome, z, siteFor(a, z), false)
    if ok ~= true then return false, name .. " " .. (REFUSE[why or ""] or tostring(why)) end
    local d = store()
    if d and uid ~= nil then
        d.brought[uid] = nil
        d.done[uid] = { why = "button", rh = tonumber(b.tcRecruitHour) or 0 }
    end
    M.newAt[uid or ""] = nil
    say(name .. ": Give a job: sent to relax at the base for the crew job pass")
    local J = EmpireCrewJobs
    if isFn(J, "run") then
        local okR, out = pcall(J.run, player, true)
        if okR and type(out) == "table" then
            for _, g in ipairs(out.given or {}) do
                if g.uid == uid then return true, name .. " -> " .. tostring(g.word) end
            end
            for _, i in ipairs(out.idle or {}) do
                if i.uid == uid and i.why then return true, name .. " is relaxing at the base: " .. tostring(i.why) end
            end
        end
    end
    return true, name .. " is relaxing at the base; the hourly job pass gives them a job when one is open"
end

function M.row(row, b, z, prog, raw)
    if type(row) ~= "table" or type(b) ~= "table" or not z then return end
    if b.downed or raw == "NPCRoutine" or raw == "NPCDowned" then return end
    if prog ~= "NPCCompanion" and prog ~= "NPCStay" then return end
    local uid = row.uid
    local d = store()
    local rec = d and uid ~= nil and d.brought[uid] or nil
    if prog == "NPCCompanion" and type(rec) == "table" then
        row.status = "following you after Bring here: back to " .. word(rec.prog) .. " once they stand in the base"
        row.fix = { key = "presence", label = rec.prog == "sleep" and "Back to bed" or "Back to work",
                    tip = "Puts them back to " .. word(rec.prog) .. " now.",
                    run = function(player, z2) return M.backToWork(uid, z2 or z) end }
        return
    end
    local giveJob = { key = "presence", label = "Give a job",
                      tip = "They stop " .. (prog == "NPCStay" and "staying put" or "following you")
                          .. " and relax at the base; the crew job pass then gives them a job.",
                      run = function(player, z2) return M.giveJob(player, z2 or z) end }
    if row.fix then return end    -- 76's own next step (a bench) already puts them to work
    if prog == "NPCCompanion" and d and uid ~= nil and isNew(d, b, uid) then
        row.status = "new, following you: relaxes at the base after " .. floor(CFG.NEW_HOURS * 60 + 0.5)
            .. " min there, then gets a job"
        row.fix = giveJob
        return
    end
    row.status = (prog == "NPCStay" and "staying put" or "following you") .. ", so no job"
    row.fix = giveJob
end

pcall(function()
    if Events and Events.OnGameStart then
        Events.OnGameStart.Add(function()
            M.startMs = nowMs()
            pcall(M.install)
        end)
    end
    if Events and Events.EveryOneMinute then Events.EveryOneMinute.Add(M.tick) end
end)
pcall(M.install)
