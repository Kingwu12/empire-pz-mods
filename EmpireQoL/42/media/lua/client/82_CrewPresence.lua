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
--    skipped: followers, downed, riding or parking, taken at save, pending. At most 2 rebuilds a pass, one pass at most
--    every 5 real seconds (on EveryOneMinute), at most 5 tries per member per session.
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
-- 4. NEW RECRUITS. NPC Crew starts every recruit following (Interact.lua:1128) and 63's hourly pass only takes relaxing
--    crew (63_CrewAutoJobs.lua:84 FREE_AUTO), so a recruit never got a job. A member recruited after this file first ran
--    (brain.tcRecruitHour, written only by Interact.Recruit :1124) who is still following and has stood in a crew base
--    for half an in-game hour is sent to relax there (Interact.SendHome with say = false, the door of "Relax at base",
--    OrderRelax :6124); 63's hourly pass then gives them a job. Once anyone gives them an order they are never touched.
-- 5. THE WINDOW ROW. M.row (one hook line in 76 workerRows) says "following you, so no job" or "staying put, so no job"
--    with a "Give a job" button (relax at the base, then 63's relaxing-crew pass), and "back to <job> once at the base"
--    with a "Back to work" button for a member Bring here turned into a follower.
--
-- Console: one "[EmpireCrewPresence]" line per rebuild try, per Bring here noted, per job put back or not, per recruit
-- sent. Single player only. Saved: ModData "EmpireCrewPresence" (the Bring here notes and the order marks).
--
-- UNVERIFIED in game: that a body rebuilt by BeginRestore past 25 tiles never meets a second copy re-made by Bandits'
-- population (NPC Crew's copy net is built for exactly this and "Bring here" rebuilds at any distance, but only the game
-- shows it); that EmpireBases.activeBase and NPC Crew's AtBase agree on where the base is; the 30 s and 20 s waits.

EmpireCrewPresence = EmpireCrewPresence or {}
local M = EmpireCrewPresence

local TAG = "[EmpireCrewPresence] "
local STORE = "EmpireCrewPresence"

M.CFG = {
    PASS_MS = 5000,       -- one pass at most every 5 real seconds
    START_MS = 30000,     -- nothing in the first 30 real seconds after the game starts
    MISSING_MS = 30000,   -- missing on every pass this long, at a loaded post, before a rebuild
    PER_PASS = 2,         -- rebuilds per pass
    TRIES = 5,            -- rebuild tries per member per session
    NEAR = 25,            -- NPC Crew's RESTORE_NEAR: inside it, NPC Crew's own sweep rebuilds them
    BRING_MS = 20000,     -- after Bring here: back to work once in a crew base and this long has passed
    NEW_HOURS = 0.5,      -- a new recruit in a crew base this long (in-game hours) is sent to relax there
    MAX = 40,             -- members looked at per pass
}
local CFG = M.CFG

M.miss = {}       -- [uid] = { since, last, seen, tries, gaveUp }   (session)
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
    NPCLoot = "a loot run", NPCCorpse = "corpse duty" }
local FOLLOW = { NPCCompanion = true, NPCCorpse = true, NPCLoot = true }   -- their post is the player (Persistence:9481)
local TRANSIENT = { NPCRoutine = true, NPCDowned = true, NPCAnimPlay = true }   -- BanditsNPC.TRANSIENT_PROGRAMS
local REFUSE = { down = "is down: help them up first", riding = "is riding with you", gone = "is not in the world right now",
    nobase = "has no crew base to go to", notmine = "is not in your crew" }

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

-- back on their job through NPC Crew's doors; true, or false and why
local function putBack(a, z, prog)
    local b = brainOf(z)
    if not b then return false, "not in the world" end
    if prog == "NPCWork" then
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
            if b and raw ~= "NPCCompanion" and not TRANSIENT[raw or ""] then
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
-- true when NPC Crew's own sweep handles them, or nobody should rebuild them now (a follower's post is the player)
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
        if isFn(a.P, "TakenAtSave") and a.P.TakenAtSave(entry) then skip = true end   -- the sweep rebuilds those anywhere
    end)
    return skip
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
        local d, ok = 0, false
        if live[uid] then
            M.miss[uid] = nil                                   -- in the world: a later miss starts afresh
            m = nil
        elseif x and y and not leaveAlone(a, uid, entry) then
            d = sqrt((px - (x + 0.5)) ^ 2 + (py - (y + 0.5)) ^ 2)
            local loaded = false
            pcall(function() loaded = getCell():getGridSquare(x, y, zz) ~= nil end)
            ok = d > CFG.NEAR and inRect(x, y, rect) and loaded
        end
        if not ok then
            if m then m.since, m.seen = nil, 0 end
        else
            if not m then m = { tries = 0, seen = 0 }; M.miss[uid] = m end
            if not m.since or now - (m.last or 0) > 3 * CFG.PASS_MS then m.since, m.seen = now, 0 end
            m.last, m.seen = now, m.seen + 1
            if not m.gaveUp and m.seen >= 2 and now - m.since >= CFG.MISSING_MS and built < CFG.PER_PASS then
                built = built + 1
                m.tries = m.tries + 1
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
                    say(name .. ": rebuilt at their " .. where .. "; NPC Crew rebuilds only within " .. CFG.NEAR .. " tiles")
                else
                    local ans = okC and tostring(why or "no reason given") or ("error: " .. tostring(res))
                    say(name .. ": not rebuilt at their " .. where .. ", NPC Crew said " .. ans .. " (try " .. m.tries
                        .. " of " .. CFG.TRIES .. ")")
                    if m.tries >= CFG.TRIES then
                        m.gaveUp = true
                        say(name .. ": no more rebuild tries this session; NPC Crew's own sweep still tries when you are"
                            .. " within " .. CFG.NEAR .. " tiles of their post")
                    end
                end
            end
        end
    end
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
    local rect = activeBase(player)
    if rect then rebuild(a, player, rect, mine, live) else M.miss = {} end
end

-- wraps NPC Crew's P.Unstuck and Interact.SetOrder once each (again if something replaced them)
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
        row.fix = { key = "presence", label = "Back to work", tip = "Puts them back to " .. word(rec.prog) .. " now.",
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
