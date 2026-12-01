-- Empire QoL - Crew near the base (2 Dec 2026). A forester works only areas inside or next to the crew base, a
-- forester with none goes home and the crew window says why, and a member found far out is brought back.
-- King, 2 Dec 2026: "like i just had charles davis crew like so far away from the base wtf? i never sent hm out? he is
--   the forester wtf?" (post 5905,5300, about 190 tiles west of the base). docs/CREW-WORK.md "THE RULE, said twice".
--
-- WHY, from the code (NPC Crew 3.14.93.1):
--   * NPC Crew's forester has no distance limit. ForestZones.Work (ForestZones.lua:430) hands her the area her shift block
--     chose, else her assignment (brain.forester f/c), else her old legacy rectangles, wherever they lie; clear-fell
--     walks to the nearest tree in it (ForestJob.lua:4078 clearFell). Drawing one far only warns (Interact.lua:7219).
--   * 63's forest job (OPEN.forest) gave the base's first planting and clearing areas with no distance check, for Assign
--     all, "Give a job", the Best jobs plan and the hourly pass alike. Old legacy rectangles within 150 tiles of a
--     beacon are moved into base areas (FZ.MIG_RANGE, ForestZones.lua:45), so an old far one can be "Clearing N".
--   * 82_CrewWoodYard carried logs from every finished clearing it remembered, near or far.
-- WHAT (single player only; NPC Crew's own doors, nothing of ours moves a body):
--   1. NEAR RULE. A rectangle is near a base when every corner is inside its base area or at most EDGE tiles past its
--      edge, or within RANGE tiles of its beacon (NPC Crew's own "at the workplace", Schedule.HOME_RANGE = 75,
--      Schedule.lua:1491). Bases are NPC Crew's own sites with a base area (Base.Zone). No base known: everything counts
--      as near (nothing changes).
--   2. ForestZones.Work (the one answer NPC Crew's forester, its windows, its shift plan and 82 all read at call time) is
--      wrapped: a planting or clearing area that is not near its base is dropped from the answer, with one console line
--      per member and area. Nothing left: why = "far", and ForestZones.WhyText("far") says "No clearing near the base:
--      draw one in Work areas." (NPC Crew's own "no area" stop says it once and stands still, ForestJob.lua:3484).
--   3. A FORESTER WITH NOTHING NEAR GOES HOME: the pass sends a loaded member whose job is NPCForest and whose answer is
--      "far" to relax at the base through Interact.SendHome (Interact.lua:5911, "Relax at base"), at most once an hour of
--      game time each; mid-batch NPC Crew does it after the batch. Not while 82 has her carrying logs. The crew window
--      row says "needs you: no clearing near the base: draw one in Work areas" (hook: EmpireCrewWork.statusOf, which 76
--      reads for every row and 75 leaves free).
--   4. FAR MEMBERS. While King is in an Empire base (EmpireBases.activeBase), a member whose body or post is not near
--      any base gets one console line per far spell: name, where, how far, job, and why if known. One with no body, a
--      base job (forestry, relaxing, a bench, boiling, sorting), more than 25 tiles from King and far for a real minute
--      is brought back next to King through NPC Crew's own "Bring here" (Persistence.Unstuck, :10012; its copy net and
--      checks stay), at most 2 tries a session. Followers, loot and corpse runs, Stay and Guard, fishing, farming,
--      animals and water runs (their areas may lie out there) are only reported, never moved.
--   5. For 63 (Assign all, Give a job, Best jobs, the hourly pass): M.areaNear(site, zone) picks only near areas, and a
--      base whose forest areas are all far says "no clearing near the base: draw one in Work areas". For 82: finished
--      clearings that are far are forgotten (their logs stay). For the Work areas tab: M.farWord.
-- CONSOLE: lines start with "[EmpireCrewNear]".
-- UNVERIFIED in game: EDGE 60 against King's real clearings (a near one must not read far: the line names the area and
--   how far out it lies); that Bring here of a far member with no body lands next to King with the job kept.

EmpireCrewNear = EmpireCrewNear or {}
local M = EmpireCrewNear
local TAG = "[EmpireCrewNear] "

M.CFG = {
    EDGE = 60,        -- tiles past the base area's edge that still count as next to the base
    RANGE = 75,       -- or within this many tiles of the beacon (NPC Crew's Schedule.HOME_RANGE)
    PASS_MS = 10000,  -- one pass at most every 10 real seconds (on EveryOneMinute)
    START_MS = 30000, -- nothing in the first 30 real seconds after the game starts
    FAR_MS = 60000,   -- far with no body this long (real ms, King in the base) before Bring here
    TRIES = 2,        -- Bring here tries per member per session
    HOME_MIN = 60,    -- game minutes between two Send homes of the same forester
    NEAR = 25,        -- NPC Crew's own sweep rebuilds a member within this many tiles of King
    MAX = 40,         -- members looked at per pass
    BASES_MS = 2000,  -- the base list is reused this long
}
local CFG = M.CFG

M.NO_AREA = "no clearing near the base: draw one in Work areas"
local WHY_TEXT = "No clearing near the base: draw one in Work areas."

local BRING = { NPCForest = true, NPCRelax = true, NPCWork = true, NPCBoil = true, NPCHaul = true }
local WORD = { NPCWork = "their bench", NPCHaul = "sorting", NPCFarm = "farming", NPCLivestock = "animal keeping",
    NPCFish = "fishing", NPCForest = "forestry", NPCWater = "water carrying", NPCBoil = "boiling water",
    NPCStay = "staying put", NPCGuard = "guarding", NPCRelax = "relaxing at the base", NPCCompanion = "following you",
    NPCLoot = "a loot run", NPCCorpse = "corpse duty" }
local SENT = { NPCCompanion = "following you", NPCLoot = "sent on a loot run", NPCCorpse = "sent on corpse duty",
    NPCStay = "told to stay there", NPCGuard = "told to guard there", NPCFish = "their fishing spot",
    NPCFarm = "their farm field", NPCLivestock = "their animal zone", NPCWater = "their water run" }

local floor, sqrt, abs, max, min = math.floor, math.sqrt, math.abs, math.max, math.min

-- ---------- small helpers ----------
local function isFn(t, k) return type(t) == "table" and type(t[k]) == "function" end
local function mp() local y = false; pcall(function() y = (isClient() == true) or (isServer() == true) end); return y end
local function say(s) print(TAG .. s) end
local function nowMs() local t = 0; pcall(function() t = getTimestampMs() end); return tonumber(t) or 0 end
local function nowMin()
    local h = 0
    pcall(function() h = getGameTime():getWorldAgeHours() end)
    return (tonumber(h) or 0) * 60
end
local function uidOf(b) if type(b) ~= "table" then return nil end return b.npcUid or b.id end
local function nameOf(b, uid) return tostring((type(b) == "table" and b.fullname) or uid or "?") end
local function rawProg(b) return type(b) == "table" and type(b.program) == "table" and b.program.name or nil end
local function word(prog) return WORD[prog or ""] or tostring(prog or "no job") end
local function rectKey(r) return tostring(r.x1) .. ":" .. tostring(r.y1) .. ":" .. tostring(r.x2) .. ":" .. tostring(r.y2) end
local function Bn() return type(BanditsNPC) == "table" and BanditsNPC or nil end
local function Zs() local B = Bn(); return B and B.ForestZones or nil end

M.far = {}        -- [uid] = { kind, name, out, sk, at }: the far area dropped from their answer   (session)
M.said = {}       -- [uid .. "|" .. rect] = true: the dropped-area line was said   (session)
M.sent = {}       -- [uid] = { at, name }: sent home with no area near the base   (session)
M.away = {}       -- [uid] = { since, last, said, tries, gaveUp }: far from the base while King is in it   (session)
M.errs = {}
M.lastPass, M.startMs = nil, nil

local function errOnce(k, e)
    if M.errs[k] then return end
    M.errs[k] = true
    say("error (" .. k .. "): " .. tostring(e) .. " -- this part works as NPC Crew alone would.")
end

-- ---------- 1. the near rule ----------
-- a base: { site, x, y, parts }, from NPC Crew's own base area (Base.Zone, Zones.Base) and beacon
local function baseOf(site)
    local B = Bn()
    if not (B and type(site) == "table" and tonumber(site.x) and tonumber(site.y)) then return nil end
    local Bs = B.Base
    if not isFn(Bs, "Zone") then return nil end
    local zn = nil
    pcall(function() zn = Bs.Zone(site) end)
    if type(zn) ~= "table" or type(zn.parts) ~= "table" or not zn.parts[1] then return nil end
    if isFn(Bs, "SiteUsable") then
        local ok = true
        pcall(function() ok = Bs.SiteUsable(site) ~= false end)
        if not ok then return nil end
    end
    return { site = site, x = tonumber(site.x), y = tonumber(site.y), parts = zn.parts }
end

local cache = { at = nil, list = nil }
-- every own base with a base area (NPC Crew's Base.SiteNear rule), reused BASES_MS
function M.bases()
    local now = nowMs()
    if cache.list and cache.at and now >= cache.at and now - cache.at < CFG.BASES_MS then return cache.list end
    local out = {}
    local B = Bn()
    local R = B and B.BeaconRegistry
    if isFn(R, "AllSites") then
        pcall(function()
            for _, site in ipairs(R.AllSites() or {}) do
                local b = baseOf(site)
                if b then out[#out + 1] = b end
            end
        end)
    end
    cache.at, cache.list = now, out
    return out
end
function M.resetCache() cache.at, cache.list = nil, nil end

-- tiles past the base area's edge (0 inside), Chebyshev like NPC Crew's tile ranges
local function gapTo(b, x, y)
    local best = nil
    for _, p in ipairs(b.parts) do
        local x1, x2 = min(p.x1, p.x2), max(p.x1, p.x2)
        local y1, y2 = min(p.y1, p.y2), max(p.y1, p.y2)
        local g = max(x1 - x, 0, x - x2, y1 - y, 0, y - y2)
        if not best or g < best then best = g end
    end
    return best or math.huge
end
-- near one base: inside or EDGE past its area, or RANGE from its beacon; and how far past the edge it is
local function nearBase(b, x, y)
    local g = gapTo(b, x, y)
    if g <= CFG.EDGE then return true, g end
    local dx, dy = x - b.x, y - b.y
    local d = sqrt(dx * dx + dy * dy)
    return d <= CFG.RANGE, g
end
-- a point near any of the bases; the fewest tiles out
local function pointNear(bs, x, y)
    local out = nil
    for _, b in ipairs(bs) do
        local ok, g = nearBase(b, x, y)
        if ok then return true, g end
        if not out or g < out then out = g end
    end
    return false, out or 0
end
M.pointNear = function(x, y)
    local bs = M.bases()
    if #bs == 0 then return true, 0 end
    return pointNear(bs, tonumber(x) or 0, tonumber(y) or 0)
end

-- the bases a rectangle is measured against: its site's own base when it has one, else every base
local function basesFor(site)
    local b = site and baseOf(site)
    if b then return { b } end
    return M.bases()
end
-- every corner near; the farthest corner's tiles past the edge. No base known: near.
function M.rectNear(r, site)
    if type(r) ~= "table" or not (tonumber(r.x1) and tonumber(r.y1) and tonumber(r.x2) and tonumber(r.y2)) then return true, 0 end
    local bs = basesFor(site)
    if #bs == 0 then return true, 0 end
    local okAll, worst = true, 0
    for _, c in ipairs({ { r.x1, r.y1 }, { r.x2, r.y1 }, { r.x1, r.y2 }, { r.x2, r.y2 } }) do
        local ok, g = pointNear(bs, c[1], c[2])
        if not ok then okAll = false end
        if g > worst then worst = g end
    end
    return okAll, worst
end

-- a zone of NPC Crew's (parts), near the base of site
local function zoneRect(zn)
    if type(zn) ~= "table" or type(zn.parts) ~= "table" or not zn.parts[1] then return nil end
    local r = nil
    for _, p in ipairs(zn.parts) do
        if tonumber(p.x1) and tonumber(p.y1) and tonumber(p.x2) and tonumber(p.y2) then
            local x1, x2 = min(p.x1, p.x2), max(p.x1, p.x2)
            local y1, y2 = min(p.y1, p.y2), max(p.y1, p.y2)
            if not r then r = { x1 = x1, y1 = y1, x2 = x2, y2 = y2 }
            else r.x1, r.y1, r.x2, r.y2 = min(r.x1, x1), min(r.y1, y1), max(r.x2, x2), max(r.y2, y2) end
        end
    end
    return r
end
function M.areaNear(site, zn)
    if mp() then return true, 0 end
    local r = zoneRect(zn)
    if not r then return true, 0 end
    return M.rectNear(r, site)
end
-- the Work areas tab's words for a far forest area, or nil
function M.farWord(site, zn)
    local ok = M.areaNear(site, zn)
    if ok then return nil end
    return "too far out, the foresters skip it"
end

-- ---------- 2. ForestZones.Work ----------
local function areaName(site, id, kind)
    local Z = Zs()
    local n = nil
    pcall(function()
        local zn = Z.ZoneById(site, id, kind)
        if zn then n = Z.Name(zn) end
    end)
    return n
end

local function dropFar(brain, out)
    if not (out.plant or out.clear) then return end
    local Z = Zs()
    local uid = uidOf(brain)
    local dropped = nil
    for _, kind in ipairs({ "plant", "clear" }) do
        local r = out[kind]
        if type(r) == "table" then
            local ok, past = M.rectNear(r, out.site)
            if not ok then
                local id = out[kind .. "Id"]
                local zk = (kind == "plant") and (Z and Z.KIND_PLANT or "forest") or (Z and Z.KIND_CLEAR or "fclear")
                local name = (id and out.site and areaName(out.site, id, zk))
                    or ((kind == "plant") and "their old planting area" or "their old clearing")
                dropped = { kind = kind, name = name, out = floor(past + 0.5), sk = out.sk, at = nowMin(),
                    where = r.x1 .. "," .. r.y1 .. " to " .. r.x2 .. "," .. r.y2 }
                out[kind], out[kind .. "Id"], out[kind .. "Legacy"] = nil, nil, nil
                if uid ~= nil then
                    local k = tostring(uid) .. "|" .. rectKey(r)
                    if not M.said[k] then
                        M.said[k] = true
                        say(nameOf(brain, uid) .. ": " .. name .. " (" .. dropped.where .. ") lies " .. dropped.out
                            .. " tiles past the base (" .. CFG.EDGE .. " at most): skipped, foresters work only near the base.")
                    end
                end
            end
        end
    end
    if uid ~= nil then
        if dropped then M.far[uid] = dropped
        elseif out.plant or out.clear then M.far[uid] = nil end
    end
    if dropped and not (out.plant or out.clear) then out.why = "far" end
end

local O = M._orig or {}
local W = M._wrap or {}
M._orig, M._wrap = O, W

local function workWrap(orig)
    return function(brain, ...)
        local out = orig(brain, ...)
        if type(out) ~= "table" or type(brain) ~= "table" or mp() then return out end
        local ok, e = pcall(dropFar, brain, out)
        if not ok then errOnce("work", e) end
        return out
    end
end
local function whyWrap(orig)
    return function(why, ...)
        if why == "far" then return WHY_TEXT end
        return orig(why, ...)
    end
end

local function wrap(t, k, make)
    if type(t) ~= "table" or type(t[k]) ~= "function" then return false end
    if W[k] ~= nil and t[k] == W[k] then return true end
    O[k] = t[k]
    W[k] = make(t[k])
    t[k] = W[k]
    return true
end

-- the answer for one member (wrapped Work), or nil
local function workOf(b)
    local Z = Zs()
    if not isFn(Z, "Work") then return nil end
    local ok, w = pcall(Z.Work, b)
    if ok and type(w) == "table" then return w end
    return nil
end
M.workOf = workOf

-- ---------- 3. the crew window ----------
-- a near planting or clearing area at the base of sk exists
local function nearAreaAt(sk)
    local Z = Zs()
    if not (isFn(Z, "ZonesOf") and type(sk) == "string") then return false end
    local site = nil
    pcall(function() site = Z.Site(sk) end)
    local found = false
    pcall(function()
        for _, kind in ipairs({ Z.KIND_PLANT or "forest", Z.KIND_CLEAR or "fclear" }) do
            for _, zn in ipairs(Z.ZonesOf(sk, kind) or {}) do
                if M.areaNear(site, zn) then found = true; return end
            end
        end
    end)
    return found
end
M.nearAreaAt = nearAreaAt

-- 76 workerRows reads EmpireCrewWork.statusOf(b, z) for every row: our words, or nil for 76's own
function M.statusOf(b, z)
    if mp() or type(b) ~= "table" then return nil end
    local prog, uid = rawProg(b), uidOf(b)
    if prog == "NPCForest" then
        local w = workOf(b)
        if w and w.why == "far" then return "needs you: " .. M.NO_AREA, "needs" end
    elseif prog == "NPCRelax" and uid ~= nil and M.sent[uid] then
        local fo = b.forester
        if type(fo) == "table" and nearAreaAt(fo.s) then
            M.sent[uid] = nil
            return nil
        end
        return "needs you: " .. M.NO_AREA, "needs"
    end
    return nil
end

-- ---------- 4. the pass ----------
local function api()
    local B = Bn()
    if not (B and type(BanditBrain) == "table") then return nil end
    local P, I = B.Persistence, B.Interact
    if not (isFn(B, "IsMine") and isFn(P, "LoadedOf")) then return nil end
    return { B = B, P = P, I = I, Base = B.Base }
end

-- NPC Crew's roster, mine only (ModData.get, never getOrCreate)
local function rosterMine(a)
    local out, n = {}, 0
    pcall(function()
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
    return out
end

local function liveOf(a, set)
    local out = {}
    pcall(function()
        for uid, zs in pairs(a.P.LoadedOf(set) or {}) do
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

local function resolved(a, b)
    local p = nil
    if isFn(a.B, "ResolvedProgram") then pcall(function() p = a.B.ResolvedProgram(b) end) end
    return p or rawProg(b)
end

local function activeBase(player)
    local r = nil
    pcall(function() r = EmpireBases and EmpireBases.activeBase and EmpireBases.activeBase(player) end)
    if type(r) == "table" and tonumber(r.x1) then return r end
    return nil
end

-- the base a forester goes home to: her forest base when it has a base area, else NPC Crew's own SiteFor
local function homeOf(a, z, b)
    local fo = b.forester
    local Z = Zs()
    if type(fo) == "table" and type(fo.s) == "string" and isFn(Z, "Site") then
        local s = nil
        pcall(function() s = Z.Site(fo.s) end)
        if s and baseOf(s) then return s end
    end
    local s = nil
    if a.Base and isFn(a.Base, "SiteFor") then pcall(function() s = a.Base.SiteFor(z) end) end
    return s
end

local REFUSE = { notmine = "not in your crew", nobase = "no crew base to go to", down = "down", riding = "riding with you",
    gone = "not in the world" }

-- 3. a forester with nothing near goes home
local function sendHome(a, uid, z, b)
    if not isFn(a.I, "SendHome") then return end
    local w = workOf(b)
    if not (w and w.why == "far") then return end
    local WY = EmpireWoodYard
    if isFn(WY, "carrying") then
        local busy = false
        pcall(function() busy = WY.carrying(uid) == true end)
        if busy then return end
    end
    local t = nowMin()
    local s = M.sent[uid]
    if s and s.at and t >= s.at and t - s.at < CFG.HOME_MIN then return end
    local name = nameOf(b, uid)
    local f = M.far[uid]
    local what = f and (f.name .. " lies " .. f.out .. " tiles past the base") or "no area near the base"
    local ok, why = false, nil
    local okC, e = pcall(function() ok, why = a.I.SendHome(z, homeOf(a, z, b), false) end)
    M.sent[uid] = { at = t, name = name }
    if okC and ok == true then
        say(name .. " (forester): no clearing or planting area near the base (" .. what .. "): "
            .. ((why == "deferred") and "goes to relax at the base after this batch." or "sent to relax at the base.")
            .. " Draw one near the base in Work areas.")
    else
        say(name .. " (forester): no area near the base (" .. what .. "), and NPC Crew's Send home said "
            .. tostring(okC and (REFUSE[why or ""] or why or "no") or ("error: " .. tostring(e))) .. ".")
    end
end

-- why a far member is out there, when we know
local function whyFar(a, uid, b)
    local prog = resolved(a, b)
    if SENT[prog or ""] then return SENT[prog] end
    if prog == "NPCForest" then
        if not M.far[uid] then workOf(b) end                    -- one with no body: ask NPC Crew's answer now
        local f = M.far[uid]
        if f then return "their area " .. f.name .. " lies out there (skipped now)" end
    end
    if prog == "NPCRelax" and M.sent[uid] then return "sent home from a far area, on the way" end
    return "why not known"
end

local function leaveAlone(a, uid, entry)
    local b = entry.brain
    if entry.dismissed or entry.riding or entry.loggedOut or b.downed then return true end
    local skip = false
    pcall(function()
        if (a.P.pending and a.P.pending[uid]) or (a.P.awaiting and a.P.awaiting[uid]) then skip = true end
        if isFn(a.P, "IsRidingOrParking") and a.P.IsRidingOrParking(uid) then skip = true end
        if isFn(a.P, "TakenAtSave") and a.P.TakenAtSave(entry) then skip = true end
    end)
    return skip
end

-- 4. far members while King is in the base
local function farMembers(a, player, mine, live)
    local bs = M.bases()
    if #bs == 0 then return end
    local now = nowMs()
    local px, py = player:getX(), player:getY()
    local asleep, inCar, warm = false, false, false
    pcall(function() asleep = player:isAsleep() == true end)
    pcall(function() inCar = player:getVehicle() ~= nil end)
    pcall(function() warm = isFn(a.P, "InWarmup") and a.P.InWarmup() == true end)
    for uid, entry in pairs(mine) do
        local z = live[uid]
        local b = (z and brainOf(z)) or entry.brain
        local x, y, zz, at = nil, nil, 0, "post"
        if z then
            pcall(function() x, y, zz = floor(z:getX()), floor(z:getY()), floor(z:getZ()) end)
            at = "at"
        elseif type(entry.post) == "table" then
            x, y, zz = tonumber(entry.post.x), tonumber(entry.post.y), tonumber(entry.post.z) or 0
            if x then x, y = floor(x), floor(y) end
        end
        local prog = resolved(a, b)
        local far, out = false, 0
        if x and y and not entry.dismissed then
            local ok
            ok, out = pointNear(bs, x, y)
            far = not ok and not (prog == "NPCCompanion" or prog == "NPCCorpse")   -- a follower's post is King
        end
        local m = M.away[uid]
        if not far then
            if m then m.since, m.said = nil, nil end
        else
            if not m then m = { tries = 0 }; M.away[uid] = m end
            if not m.since then m.since = now end
            local name = nameOf(b, uid)
            local kx, ky = px - (x + 0.5), py - (y + 0.5)
            local dK = sqrt(kx * kx + ky * ky)
            if not m.said then
                m.said = true
                say(name .. " is far from the base: " .. at .. " " .. x .. "," .. y .. "," .. zz .. ", " .. floor(out + 0.5)
                    .. " tiles past the base, " .. floor(dK + 0.5) .. " from you" .. (z and "" or " (not in the world)")
                    .. "; job: " .. word(prog) .. "; why: " .. whyFar(a, uid, b) .. ".")
            end
            if not z and BRING[prog or ""] and not leaveAlone(a, uid, entry) and not m.gaveUp and dK > CFG.NEAR
               and not asleep and not inCar and not warm and (now - m.since) >= CFG.FAR_MS and isFn(a.P, "Unstuck") then
                local cool = 0
                if isFn(a.P, "UnstuckCooldownLeft") then pcall(function() cool = tonumber(a.P.UnstuckCooldownLeft(uid)) or 0 end) end
                if cool <= 0 then
                    m.tries = m.tries + 1
                    local okC, r1, r2 = pcall(a.P.Unstuck, uid)
                    if okC and r1 == true then
                        m.since, m.said = nil, nil
                        say(name .. ": brought back next to you (NPC Crew's Bring here) from " .. x .. "," .. y .. ","
                            .. zz .. "; job kept: " .. word(prog) .. ".")
                    else
                        say(name .. ": not brought back from " .. x .. "," .. y .. "," .. zz .. ", NPC Crew said "
                            .. tostring(okC and (r2 or "no reason given") or ("error: " .. tostring(r1))) .. " (try "
                            .. m.tries .. " of " .. CFG.TRIES .. ").")
                        m.since = now                                -- the next try a full FAR_MS later
                        if m.tries >= CFG.TRIES then
                            m.gaveUp = true
                            say(name .. ": no more tries this session; the roster card's Bring here still works.")
                        end
                    end
                end
            end
        end
    end
end

function M.pass()
    if mp() then return end
    local a = api()
    if not a then return end
    local player = nil
    pcall(function() player = getSpecificPlayer(0) end)
    if not player then return end
    local mine = rosterMine(a)
    local set, any = {}, false
    for uid in pairs(mine) do set[uid] = true; any = true end
    if not any then return end
    local live = liveOf(a, set)
    for uid, z in pairs(live) do
        local b = brainOf(z)
        if b and rawProg(b) == "NPCForest" and not b.downed then
            local ok, e = pcall(sendHome, a, uid, z, b)
            if not ok then errOnce("home", e) end
        elseif b and M.sent[uid] and rawProg(b) ~= "NPCRelax" and rawProg(b) ~= "NPCRoutine" then
            M.sent[uid] = nil                                  -- another job now
        end
    end
    if activeBase(player) then
        local ok, e = pcall(farMembers, a, player, mine, live)
        if not ok then errOnce("far", e) end
    else
        for _, m in pairs(M.away) do m.since, m.said = nil, nil end
    end
end

function M.tick()
    local now = nowMs()
    if not M.startMs then M.startMs = now end
    if now - M.startMs < CFG.START_MS and now >= M.startMs then return end
    if M.lastPass and now - M.lastPass < CFG.PASS_MS and now >= M.lastPass then return end
    M.lastPass = now
    pcall(M.install)
    local ok, err = pcall(M.pass)
    if not ok then errOnce("pass", err) end
end

-- ---------- install ----------
function M.install()
    if mp() then return false end
    local Z = Zs()
    if type(Z) ~= "table" then return false end
    local ok = wrap(Z, "Work", workWrap)
    wrap(Z, "WhyText", whyWrap)
    local Wk = EmpireCrewWork
    if type(Wk) == "table" and (Wk.statusOf == nil or Wk.statusOf ~= M._status) then   -- 75 has none of its own
        local prev = Wk.statusOf
        M._status = function(b, z, ...)
            local okS, t, k = pcall(M.statusOf, b, z)
            if okS and t then return t, k end
            if type(prev) == "function" then return prev(b, z, ...) end
            return nil
        end
        Wk.statusOf = M._status
    end
    if ok and not M.installed then
        M.installed = true
        say("on: foresters work only areas within " .. CFG.EDGE .. " tiles of the base (or " .. CFG.RANGE
            .. " of the beacon); a forester with none goes home, a member far out is brought back while you are in the base.")
    end
    return ok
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
