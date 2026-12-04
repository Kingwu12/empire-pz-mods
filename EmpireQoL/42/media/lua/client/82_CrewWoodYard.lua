-- Empire QoL - Crew wood yard (1 Dec 2026): the logs cut in a crew base's Clear trees areas end up tied in bundles and
-- stacked in that base's wood yard, with nothing for King to do and nothing replanted. Built on NPC Crew (Bandits).
-- King: "i defined a log zone but the workers arent bringing the logs there and packing it nicely"
--       "i just want one to chop down all the wood of the near lake place so we can build farm"
--
-- WHY: NPC Crew's clear-fell (ForestJob.lua:4078 clearFell) never picks anything up ("They lie where they fall and the
-- player collects them") and deletes the area when the last tree is down (FZ.FinishClear, ForestZones.lua:2028). Its
-- forester only gathers, ties (4 logs, 2 ropes) and carries to the wood yard inside a PLANTING area (steps 0, 4b, 5, 5b,
-- 6 of forestMainInner), and a planting area plants (step 4).
-- HOW (NPC Crew's own forester does the work; nothing of ours moves a log): while a forester of the base works, her
-- planting area is, for that one pass, the rectangle of a clear area whose logs need carrying ("the carry area"). Our
-- wraps, all public table fields NPC Crew reads at call time:
--   ZombiePrograms.NPCForest.Main   marks the pass (whose it is); nothing else
--   BanditsNPC.Forestry.Zone        in a marked pass with carry work: the carry area (Forestry.lua:1327)
--   BanditsNPC.Forestry.ClearZone   in that pass: none, so clear-fell waits while the logs are carried (Forestry.lua:820)
--   BanditsNPC.Forestry.Spots       for the carry area: no planting spots (Forestry.lua:1786)
--   BanditsNPC.Forestry.IsFullGrown in that pass: no tree is ripe, so no planted tree is felled (Forestry.lua:386)
--   BanditsNPC.ForestZones.FinishClear  remembers a finished clear area (its rectangle and name) before NPC Crew deletes it
-- NO PLANTING, from the code: in the job, F.Plant has one caller (ForestJob.lua:5047), inside step 4's `if spot then`
-- (:4856); `spot` comes only from freeSpot (:2208), whose only list is F.Spots(zone) (:2218). For the carry area that list
-- is empty, so step 4 is skipped whole: no sapling fetch, no spade, no planting. freeSpot keys its 3 s memo by the
-- rectangle alone, so a carry area with exactly the rectangle of a planting area is never used. The rest of the job in the
-- carry area is NPC Crew's own: stumps (step 2, clear-fell digs them too, F.CLEAR_STUMPS), bundles to the first wood yard
-- with a free tile (0, 4b; a full yard sends them to the collection crate, NPC Crew's rule), rope from her bag or NPC
-- Crew's crew bins and collection crate (5), logs carried to one heap (5b), twigs and other litter by NPC Crew's own
-- per-item pick-up rules (6), the rest handed in (7).
-- WHEN:
--   a clear area still being felled: a CARRY SPELL starts when 16 loose logs lie there (4 bundles), there is rope for a
--     bundle (her bag, or NPC Crew's own store) and a free yard tile; it ends when under 4 logs are left, rope or yard
--     room runs out, after 2 game hours (felling goes on, the next spell after 16 more logs), or when nothing moves for
--     30 game minutes. A bundle in her bag or one lying in the area is always carried first.
--   a finished clear area (remembered in ModData "EmpireWoodYard", up to 16 per base): carried until no log, bundle or
--     litter NPC Crew would pick up is left and every tile of it is loaded; then forgotten. Logs in an unloaded part keep
--     it. 30 game minutes of carrying with nothing moved: it rests 30 minutes; 6 such tries in a row with all of it
--     loaded: forgotten, the logs stay where they lie. A bundle still in her bag is always taken to the yard.
--   No wood yard at the base: nothing is carried (the logs stay where they fell); a wood yard drawn later starts it.
--   A clear area King deletes is not remembered (deleting it means stop).
-- ROPE: carrying starts only with rope for a bundle (her bag, or NPC Crew's own store, which her own rope trip reads):
-- without it NPC Crew's step 6 would send every log but one heap of 4 to the collection crate (FJ.holdLogs/FJ.logKeep).
-- 69_CrewRestock's hourly tools pass tops her bag up from Empire storage to M.ropeWant (2 per 4 logs waiting, at most 16,
-- NPC Crew's MAX_ROPE_TRIP) while NPC Crew's own store can't tie a bundle. No rope anywhere: the Work areas tab (Wood
-- yard) and the Hands off tab say so, one console line. Under 4 logs left need no rope: NPC Crew hands them in itself.
-- 69 runs on 63's hourly pass, so only while "Crew auto jobs" is on; off with logs waiting, the note and card say so.
-- YARD ROOM (2 Dec 2026, King: "it says wood yard is full even when i had a decent sized area drawn"): NPC Crew's
--   F.FreeYardTile (Forestry.lua:1688) offers a tile only when its square is LOADED, has a floor, no wall, no tree, under 2
--   bundles (F.YARD_PER_TILE) and under 48 weight with the bundle. Until now "no free tile" read as "full", so a yard King
--   was far from (not loaded: f:38472 Lucy, f:42500 Charles) was called full, and the note and the card kept saying so.
--   Now one look at every tile (M.census) counts spots (2 a tile a bundle can stand on), the bundles on them, the spots
--   free now, and the tiles that can't take one: a tree, a wall or no floor; drawn on an upper floor with no floor there
--   (the drawing tool takes the floor King stands on); covered (logs or other things lie there); not loaded. Full means
--   no free spot with every tile loaded. A yard not loaded is "out of sight": the carrying waits (a bundle could only go
--   to the collection crate), one console line, no full note, no card. The Work areas tab's Wood yard line always says
--   "Wood yard: 12 of 40 spots used." and what blocks the rest; the Needs you card comes only from a fresh look.
-- FAR AWAY (2 Dec 2026, 85_CrewNearBase): a finished clearing that lies too far from the base is forgotten (its logs stay).
-- BEST JOBS (3 Dec 2026, 80_CrewPlanner): M.pending(sk) says how much felled wood waits in the base's finished clearings
--   (the count at the finish, then each forester pass's look; no tile read of its own); CFG.TWO_HANDS logs or more are
--   worth a second forester even with no live forest area. No wood yard, or a full one: nothing is ready to carry.
-- CONSOLE: lines start with "[EmpireWoodYard]": an area remembered, a spell started or ended, what was stacked and what is
-- left (at most every 30 game minutes per area), an area done or given up, rope short, the yard full or out of sight.
-- SINGLE PLAYER ONLY (like the other crew features): in multiplayer every wrap passes straight through.
-- UNVERIFIED in game: everything above against NPC Crew 3.14.93.1 in a real save (the stand-in test walks NPC Crew's
-- control flow, not its engine calls); that Bandits looks ZombiePrograms.NPCForest.Main up on every call; walking times
-- with 12-weight bundles to a far yard.

EmpireWoodYard = EmpireWoodYard or {}
local M = EmpireWoodYard
local TAG = "[EmpireWoodYard] "

local CFG = {
    GATHER_AT = 16,       -- loose logs (4 bundles) in a clear area before felling stops for a carry spell
    LOGS = 4,             -- NPC Crew's LOGS_PER_BUNDLE (ForestJob.lua)
    ROPES = 2,            -- NPC Crew's ROPES_PER_BUNDLE
    ROPE_TRIP = 16,       -- NPC Crew's MAX_ROPE_TRIP: ropes one trip takes
    SPELL_MIN = 120,      -- game minutes a carry spell lasts at most
    STALL_MIN = 30,       -- game minutes with nothing moved: the spell ends, a finished area rests this long
    TRIES = 6,            -- rests in a row (STALL_MIN each, nothing moved, all loaded) before a finished area is given up
    SCAN_MS = 10000,      -- real ms an area scan is reused (and at most SCAN_GAME_MIN game minutes, for fast-forward)
    SCAN_GAME_MIN = 2,
    PATCH_MAX = 16,       -- finished areas remembered per base
    TWO_HANDS = 24,       -- logs waiting in a base's finished areas (a bundle counts 4) worth a second forester (M.pending)
    LINE_MIN = 30,        -- progress lines at most every 30 game minutes per area
    IDLE_N = 6,           -- NPC Crew's own idle count for "nothing to do" (ForestJob.lua:3880, about 3 s)
}
M.CFG = CFG

-- ---------- small helpers ----------
local function isFn(t, k) return type(t) == "table" and type(t[k]) == "function" end
local function mp() local y = false; pcall(function() y = isClient() == true end); return y end
local function nowMs() local t = 0; pcall(function() t = getTimestampMs() end); return tonumber(t) or 0 end
local function nowMin()
    local h = 0
    pcall(function() h = getGameTime():getWorldAgeHours() end)
    return (tonumber(h) or 0) * 60
end
local function uidOf(b) if type(b) ~= "table" then return nil end return b.npcUid or b.id end
local function nameOf(b) return tostring(type(b) == "table" and b.fullname or "a forester") end
local function Fo() return type(BanditsNPC) == "table" and BanditsNPC.Forestry or nil end
local function Zs() return type(BanditsNPC) == "table" and BanditsNPC.ForestZones or nil end
local function rectKey(r) return tostring(r.x1) .. ":" .. tostring(r.y1) .. ":" .. tostring(r.x2) .. ":" .. tostring(r.y2) .. ":" .. tostring(r.z or 0) end
local function inRect(r, x, y, z) return x >= r.x1 and x <= r.x2 and y >= r.y1 and y <= r.y2 and (r.z or 0) == (z or 0) end
local function inAny(list, x, y, z) for i = 1, #list do if inRect(list[i], x, y, z) then return true end end return false end
local function sameRect(a, b)
    return type(a) == "table" and type(b) == "table" and a.x1 == b.x1 and a.y1 == b.y1 and a.x2 == b.x2 and a.y2 == b.y2
        and (a.z or 0) == (b.z or 0)
end
local function plural(n, w) return tostring(n) .. " " .. w .. ((n == 1) and "" or "s") end
-- the carry area NPC Crew is handed: a plain rectangle, no fid or base key (FZ.PickSource then reads her own pick-up
-- list, the job's "no zone" fallback), marked so F.Spots knows it
local function mkH(r) return { x1 = r.x1, y1 = r.y1, x2 = r.x2, y2 = r.y2, z = r.z or 0, empireHaul = true } end

local O = M._orig or {}   -- the originals we wrapped
local W = M._wrap or {}   -- our wrappers (a second install sees them and does nothing)
M._orig, M._wrap = O, W

-- session state (not saved: after a load everything is looked at afresh)
local S = {}
M._state = S
function M.reset()
    S.spells, S.floors, S.areas, S.scans, S.rope, S.ropeSaid, S.ropeWhy, S.full, S.rests, S.last, S.lastH, S.errs, S.sight =
        {}, {}, {}, {}, {}, {}, {}, {}, {}, {}, {}, {}, {}
end
M.reset()

local function errOnce(k, e)
    if S.errs[k] then return end
    S.errs[k] = true
    print(TAG .. "error (" .. k .. "): " .. tostring(e) .. " -- this pass works as NPC Crew alone would.")
end

local function origZone(b)
    local f = O.Zone or (Fo() and Fo().Zone)
    if type(f) ~= "function" then return nil end
    local ok, r = pcall(f, b)
    return ok and r or nil
end
local function origClear(b)
    local f = O.ClearZone or (Fo() and Fo().ClearZone)
    if type(f) ~= "function" then return nil end
    local ok, r = pcall(f, b)
    return ok and r or nil
end
local function yardsOf(b)
    local F = Fo()
    local list = {}
    if isFn(F, "Yards") then pcall(function() list = F.Yards(b) or {} end) end
    return type(list) == "table" and list or {}
end

-- ---------- finished clear areas (ModData, saved with the world) ----------
local function store()
    local md = nil
    pcall(function() md = ModData.getOrCreate("EmpireWoodYard") end)
    if type(md) ~= "table" then md = M._md or {}; M._md = md end
    if type(md.patches) ~= "table" then md.patches = {} end
    return md
end
local function patchesOf(sk)
    local out = {}
    for _, p in ipairs(store().patches) do if type(p) == "table" and p.sk == sk then out[#out + 1] = p end end
    return out
end
M.patchesOf = patchesOf
local function dropPatch(sk, fid)
    local list = store().patches
    for i = #list, 1, -1 do
        local p = list[i]
        if type(p) == "table" and p.sk == sk and p.fid == fid then table.remove(list, i) end
    end
end
-- 85_CrewNearBase's rule for a remembered area (near, and how far out); near when that file isn't there
local function patchNear(p, sk)
    local N = EmpireCrewNear
    if not isFn(N, "rectNear") then return true, 0 end
    local ok, out = true, 0
    pcall(function()
        local Z = Zs()
        local site = (Z and isFn(Z, "Site")) and Z.Site(sk) or nil
        ok, out = N.rectNear(p, site)
    end)
    return ok ~= false, tonumber(out) or 0
end

-- ---------- what lies in an area ----------
-- a cached look is reused for SCAN_MS of real time, and never past SCAN_GAME_MIN game minutes (fast-forward would
-- otherwise freeze what the stall and spell clocks see)
local function fresh(c, now)
    if not c or now < c.at or (now - c.at) >= CFG.SCAN_MS then return false end
    local gm = nowMin()
    return gm >= (c.gm or 0) and (gm - (c.gm or 0)) < CFG.SCAN_GAME_MIN
end
-- One look at every tile of the rectangle, outside the base's wood yards: loose logs and bundles (the two types NPC
-- Crew's woodSurvey counts, ForestJob.lua:1760 scanTile), other items NPC Crew's pick-up rules would take (F.PolicyIn,
-- read only: not F.NoteIn, which learns new types), and tiles not loaded. Reused for SCAN_MS.
local function scanArea(H, yards, brain)
    local k = rectKey(H)
    local now = nowMs()
    local c = S.scans[k]
    if fresh(c, now) then return c.res end
    local res = { logs = 0, bundles = 0, litter = 0, unloaded = 0, tiles = 0 }
    local F = Fo()
    local ph = nil
    if isFn(F, "PickHandle") and isFn(F, "PolicyIn") then pcall(function() ph = F.PickHandle(brain, H) end) end
    local cell = nil
    pcall(function() cell = getCell() end)
    for y = H.y1, H.y2 do
        for x = H.x1, H.x2 do
            if not inAny(yards, x, y, H.z) then
                res.tiles = res.tiles + 1
                local sq = nil
                if cell then pcall(function() sq = cell:getGridSquare(x, y, H.z) end) end
                if not sq then
                    res.unloaded = res.unloaded + 1
                else
                    pcall(function()
                        local objs = sq:getWorldObjects()
                        if not objs then return end
                        for i = 0, objs:size() - 1 do
                            local w = objs:get(i)
                            local it = w and w:getItem()
                            if it then
                                local ft = it:getFullType()
                                if ft == "Base.Log" then
                                    res.logs = res.logs + 1
                                elseif ft == "Base.LogStacks4" then
                                    res.bundles = res.bundles + 1
                                elseif ph and F.PolicyIn(ph, ft) ~= "leave" then
                                    res.litter = res.litter + 1
                                end
                            end
                        end
                    end)
                end
            end
        end
    end
    S.scans[k] = { at = now, gm = nowMin(), res = res }
    return res
end
M.scanArea = scanArea

-- The yards' room: one look at every tile (see YARD ROOM above). spots = F.YARD_PER_TILE a tile a bundle can stand on,
-- used = bundles on those (at most that many a tile), free = spots F.FreeYardTile offers now (NPC Crew's own test, one
-- tile at a time); blocked (a tree, a wall, no floor), air (drawn on an upper floor with no floor there), covered (a tile
-- that could take one but F.FreeYardTile says no: too much lies on it), unseen (not loaded); bundles = every bundle there.
local function census(yards)
    local res = { tiles = 0, spots = 0, used = 0, free = 0, bundles = 0, blocked = 0, air = 0, covered = 0, unseen = 0 }
    local F = Fo()
    local per = (F and tonumber(F.YARD_PER_TILE)) or 2
    local cell = nil
    pcall(function() cell = getCell() end)
    for i = 1, #yards do
        local r = yards[i]
        local z = r.z or 0
        for y = r.y1, r.y2 do
            for x = r.x1, r.x2 do
                res.tiles = res.tiles + 1
                local sq = nil
                if cell then pcall(function() sq = cell:getGridSquare(x, y, z) end) end
                if not sq then
                    local ground = nil
                    if z > 0 and cell then pcall(function() ground = cell:getGridSquare(x, y, 0) end) end
                    if ground then res.air = res.air + 1 else res.unseen = res.unseen + 1 end
                else
                    local n = 0
                    pcall(function()
                        local objs = sq:getWorldObjects()
                        if not objs then return end
                        for j = 0, objs:size() - 1 do
                            local it = objs:get(j) and objs:get(j):getItem()
                            if it and it:getFullType() == "Base.LogStacks4" then n = n + 1 end
                        end
                    end)
                    res.bundles = res.bundles + n
                    local floorOk, solid = true, false
                    pcall(function() floorOk = sq:TreatAsSolidFloor() ~= false end)
                    pcall(function() solid = sq:isSolid() == true end)
                    if not solid then pcall(function() solid = sq:isSolidTrans() == true end) end
                    if not solid then pcall(function() solid = sq:getTree() ~= nil end) end
                    if not floorOk and z > 0 then
                        res.air = res.air + 1
                    elseif not floorOk or solid then
                        res.blocked = res.blocked + 1
                    else
                        res.spots = res.spots + per
                        res.used = res.used + math.min(n, per)
                        if n < per then
                            local room = nil
                            if isFn(F, "FreeYardTile") then
                                pcall(function() room = F.FreeYardTile({ x1 = x, y1 = y, x2 = x, y2 = y, z = z }) end)
                            end
                            if room then res.free = res.free + (per - n) else res.covered = res.covered + 1 end
                        end
                    end
                end
            end
        end
    end
    return res
end
M.census = census

-- the yards' look, reused like an area scan: { bundles, free (a spot free now), unseen (tiles not loaded), c (census) }
local function yardLook(yards)
    local ks = {}
    for i = 1, #yards do ks[#ks + 1] = rectKey(yards[i]) end
    local k = "Y|" .. table.concat(ks, ";")
    local now = nowMs()
    local c = S.scans[k]
    if fresh(c, now) then return c.res end
    local cs = census(yards)
    local res = { bundles = cs.bundles, free = cs.free > 0, unseen = cs.unseen, c = cs }
    S.scans[k] = { at = now, gm = nowMin(), res = res }
    return res
end
M.yardLook = yardLook

-- her bag: ropes (BanditsNPC.IsRope, NPC Crew's own test) and bundles she carries
local function bagOf(bandit)
    local ropes, bundles = 0, 0
    pcall(function()
        local its = bandit:getInventory():getItems()
        for i = 0, its:size() - 1 do
            local it = its:get(i)
            local ft = it and it:getFullType()
            if ft == "Base.LogStacks4" then
                bundles = bundles + 1
            elseif BanditsNPC.IsRope and BanditsNPC.IsRope(it) then
                ropes = ropes + 1
            end
        end
    end)
    return ropes, bundles
end
-- rope NPC Crew's own store holds for her (69 reads it the way ForestJob.lua:794 findInStore does), at most 2 counted
local function storeRopes(bandit, uid)
    local R = EmpireCrewRestock
    if not isFn(R, "forestRopes") then return 0 end
    local now = nowMs()
    local c = S.scans["R|" .. tostring(uid)]
    if fresh(c, now) then return c.res end
    local n = 0
    pcall(function() n = tonumber(R.forestRopes(bandit)) or 0 end)
    S.scans["R|" .. tostring(uid)] = { at = now, gm = nowMin(), res = n }
    return n
end

-- ---------- progress and its console lines ----------
local function track(key, s, yb, meta)
    local t = nowMin()
    local sig = s.logs .. "/" .. s.bundles .. "/" .. s.litter .. "/" .. yb
    local A = S.areas[key]
    if not A then
        A = { sig = sig, moveAt = t, lineAt = t, logs0 = s.logs, yard0 = yb }
        S.areas[key] = A
    elseif A.sig ~= sig then
        A.sig, A.moveAt = sig, t
    end
    A.logs, A.bundles, A.litter, A.yardB, A.name, A.sk = s.logs, s.bundles, s.litter, yb, meta.name, meta.sk
    return A
end
-- one line per batch carried: what was stacked, what is left, what is short (at most every LINE_MIN per area)
local function progress(A, who, short, force)
    local t = nowMin()
    local stacked = (A.yardB or 0) - (A.yard0 or 0)
    if stacked == 0 and (A.logs or 0) == (A.logs0 or 0) then return end
    if not force and (t - (A.lineAt or 0)) < CFG.LINE_MIN then return end
    local what
    if stacked > 0 then what = plural(stacked, "bundle") .. " (" .. (stacked * CFG.LOGS) .. " logs) stacked in the wood yard"
    else what = "logs gathered" end
    print(TAG .. tostring(A.name) .. " -> wood yard: " .. what .. ", " .. plural(A.logs or 0, "log") .. " left there ("
        .. tostring(who) .. "). Short: " .. (short or "nothing") .. ".")
    A.lineAt, A.logs0, A.yard0 = t, A.logs, A.yardB
end

local function shortOf(ropeOk, free, sight)
    local s = {}
    if not ropeOk then s[#s + 1] = "rope" end
    if sight then s[#s + 1] = "the wood yard in sight (too far from you to load)"
    elseif not free then s[#s + 1] = "room in the wood yard" end
    return (#s > 0) and table.concat(s, ", ") or nil
end

-- the rope note of a base: S.rope[sk] = { who = { [uid] = logs waiting for her rope }, empty = why 69 found none }.
-- Each forester sets and clears her own entry, so two foresters of a base never flip it; a line once per forester and
-- shortage (not again within a game hour).
local function setRope(sk, b, logs)
    local r = S.rope[sk]
    if not r then r = { who = {} }; S.rope[sk] = r end
    local uid = uidOf(b)
    local fresh = r.who[uid] == nil
    r.who[uid] = logs
    local t, last = nowMin(), S.ropeSaid[uid]
    if fresh and (not last or (t - last) >= 60) then
        S.ropeSaid[uid] = t
        print(TAG .. nameOf(b) .. ": " .. plural(logs, "log") .. " wait to be tied but there is no rope (2 ropes per 4 logs)."
            .. " The crew take rope from Empire storage on the hour.")
    end
end
local function clearRope(sk, b)
    local r = S.rope[sk]
    if not r then return end
    r.who[uidOf(b)] = nil
    for _ in pairs(r.who) do return end
    S.rope[sk] = nil
end
local function ropeLogs(r)
    local n = 0
    for _, v in pairs(r.who) do if (tonumber(v) or 0) > n then n = tonumber(v) end end
    return n
end
local function spotsOf(c) return tostring(c and c.used or 0) .. " of " .. tostring(c and c.spots or 0) .. " spots used" end
-- a yard with no free spot, in words (console and card): no tile can take a bundle at all, the room is covered by
-- things lying there, or it is full; then what King can do about it
local function noRoom(c)
    if c and (c.spots or 0) == 0 then
        return "the wood yard has no tile a bundle can stand on", ((c.air or 0) > 0)
            and "draw it again while standing on the ground floor" or "draw it again on open ground"
    end
    if c and (c.covered or 0) > 0 then
        return "the wood yard has no free spot (" .. spotsOf(c) .. ", " .. plural(c.covered, "tile")
            .. " covered by things lying there)", "clear what lies there, or draw a bigger wood yard"
    end
    return "the wood yard is full (" .. spotsOf(c) .. ")", "draw a bigger wood yard or another one"
end
-- truly full: no free spot and every tile loaded (yl from yardLook); the yards kept so the card can look again
local function setFull(sk, b, yl, yards)
    S.sight[uidOf(b)] = nil
    if not S.full[sk] then
        S.full[sk] = { at = nowMin(), yards = yards }
        print(TAG .. nameOf(b) .. ": " .. noRoom(yl and yl.c) .. "; bundles go to the collection crate until it has room.")
    end
end
-- no free spot among the tiles loaded and some not loaded: not known to be full, the carrying waits (once a forester)
local function setSight(b, yl)
    local uid = uidOf(b)
    if S.sight[uid] then return end
    S.sight[uid] = true
    print(TAG .. nameOf(b) .. ": the wood yard is out of sight (" .. plural(yl and yl.unseen or 0, "tile")
        .. " not loaded: you are too far from it); the carrying waits until it is in sight. Not a full yard.")
end

-- ---------- the plan for one forester's pass ----------
-- returns { H = carry area, kind = "spell" | "patch", key } or nil (NPC Crew works as it would alone)
local function planFor(bandit, brain)
    if type(brain) ~= "table" then return nil end
    local fo = brain.forester
    if type(fo) ~= "table" or type(fo.s) ~= "string" then return nil end
    local sk = fo.s
    local uid = uidOf(brain)
    local yards = yardsOf(brain)
    if #yards == 0 then return nil end        -- no wood yard: the logs stay where they fell
    local ropes, carrying = bagOf(bandit)
    local ropeOk = ropes >= CFG.ROPES or (ropes + storeRopes(bandit, uid)) >= CFG.ROPES
    local yl = yardLook(yards)
    local free = yl.free
    local sight = (not free) and (yl.unseen or 0) > 0    -- no room among the loaded tiles, some not loaded: not full
    if free then S.sight[uid] = nil end
    local plant = origZone(brain)
    local who = nameOf(brain)
    local t = nowMin()
    local idleN = tonumber(brain.forestIdleN) or 0
    local function usable(r)                  -- NPC Crew keys its planting memo by the rectangle alone
        if plant and sameRect(plant, r) then return false end
        local Z = Zs()
        local same = false
        if isFn(Z, "ZonesOf") and isFn(Z, "Rect") then
            pcall(function()
                for _, zn in ipairs(Z.ZonesOf(sk, Z.KIND_PLANT or "forest") or {}) do
                    if sameRect(Z.Rect(zn), r) then same = true end
                end
            end)
        end
        return not same
    end

    -- a clear area still being felled: carry spells
    local cz = origClear(brain)
    if cz then
        local key = "c|" .. sk .. "|" .. tostring(cz.fid or rectKey(cz))
        local H = mkH(cz)
        if not usable(H) then return nil end
        local s = scanArea(H, yards, brain)
        local name = "the clear area"
        pcall(function()
            local Z = Zs()
            if cz.fid and isFn(Z, "ZoneById") then name = Z.Name(Z.ZoneById(sk, cz.fid, Z.KIND_CLEAR)) end
        end)
        local A = track(key, s, yl.bundles, { name = name, sk = sk })
        if s.logs >= CFG.LOGS and not ropeOk then setRope(sk, brain, s.logs) else clearRope(sk, brain) end
        local sp = S.spells[uid]
        if sp and sp.key ~= key then S.spells[uid] = nil; sp = nil end
        local fl = S.floors[uid]
        if fl and (fl.key ~= key or s.logs < fl.n) then S.floors[uid] = nil; fl = nil end
        if sp then
            local stop = nil
            if carrying == 0 and s.bundles == 0 then
                if s.logs < CFG.LOGS then stop = "done"
                elseif not ropeOk then stop = "rope"
                elseif not free then stop = sight and "sight" or "full" end
            end
            if not stop and carrying == 0 and brain.forestDo == nil then
                if (t - sp.at) >= CFG.SPELL_MIN then stop = "time"
                elseif (t - (A.moveAt or sp.at)) >= CFG.STALL_MIN then stop = "stall"
                elseif idleN >= CFG.IDLE_N then stop = "idle" end
            end
            if not stop then
                if not free and carrying > 0 then
                    if sight then setSight(brain, yl) else setFull(sk, brain, yl, yards) end
                end
                progress(A, who, shortOf(ropeOk, free, sight), false)
                S.lastH[uid] = H
                return { H = H, kind = "spell", key = key }
            end
            S.spells[uid] = nil
            if stop == "time" or stop == "stall" or stop == "idle" then S.floors[uid] = { key = key, n = s.logs, b = s.bundles } end
            if stop == "full" then setFull(sk, brain, yl, yards) elseif stop == "sight" then setSight(brain, yl) end
            local why = ({ done = "fewer than 4 logs left (not a bundle)", rope = "no rope left to tie the logs",
                full = "the wood yard is full", sight = "the wood yard is out of sight, too far from you",
                time = "2 game hours of carrying, felling goes on",
                stall = "nothing moved for 30 game minutes", idle = "the rest can't be reached" })[stop]
            progress(A, who, shortOf(ropeOk, free, sight), true)
            print(TAG .. who .. ": back to felling in " .. tostring(name) .. " (" .. why .. "; " .. plural(s.logs, "log")
                .. " on the ground).")
            return nil
        end
        if brain.forestDo ~= nil and carrying == 0 then return nil end   -- mid-step: the step finishes first
        if free or sight then S.full[sk] = nil end
        local floorN, floorB = fl and fl.n or 0, fl and fl.b or 0
        local start = carrying > 0 or (free and (s.bundles > floorB or (ropeOk and s.logs >= floorN + CFG.GATHER_AT)))
        if not start then
            if not free and (s.bundles > 0 or s.logs >= CFG.GATHER_AT) then
                if sight then setSight(brain, yl) else setFull(sk, brain, yl, yards) end
            end
            return nil
        end
        S.spells[uid] = { key = key, at = t }
        A.moveAt = t
        print(TAG .. who .. ": carrying the logs of " .. tostring(name) .. " to the wood yard (" .. plural(s.logs, "log")
            .. ", " .. plural(s.bundles, "bundle") .. " on the ground, " .. plural(ropes, "rope") .. " in the bag).")
        S.lastH[uid] = H
        return { H = H, kind = "spell", key = key }
    end

    -- finished clear areas of her base
    local list = patchesOf(sk)
    local anyRope = false
    local anyFull, anySight = false, false
    for i = 1, #list do
        local p = list[i]
        local key = "p|" .. sk .. "|" .. tostring(p.fid)
        local H = mkH(p)
        local near, past = patchNear(p, sk)
        if not near then
            dropPatch(sk, p.fid)
            S.areas[key], S.rests[key] = nil, nil
            print(TAG .. tostring(p.name) .. " lies " .. math.floor(past + 0.5) .. " tiles past the base, too far for the"
                .. " foresters: forgotten, its logs stay where they lie.")
        elseif usable(H) then
            local s = scanArea(H, yards, brain)
            local A = track(key, s, yl.bundles, { name = p.name, sk = sk })
            local here = S.last[uid] == key
            local logsLeft = s.logs > 0 or s.bundles > 0
            if A.sig ~= A.restSig then A.restN = 0 end
            if not logsLeft and s.unloaded == 0 and not (here and carrying > 0)
               and (s.litter == 0 or (here and idleN >= CFG.IDLE_N)) then
                dropPatch(sk, p.fid)
                progress(A, who, nil, true)
                print(TAG .. tostring(p.name) .. ": every log is in the wood yard; done.")
                S.areas[key], S.rests[key] = nil, nil
            elseif s.unloaded == 0 and (A.restN or 0) >= CFG.TRIES and carrying == 0 then
                dropPatch(sk, p.fid)
                print(TAG .. tostring(p.name) .. ": " .. plural(s.logs, "log") .. " and " .. plural(s.bundles, "bundle")
                    .. " could not be moved in " .. CFG.TRIES .. " tries; left where they lie.")
                S.areas[key], S.rests[key] = nil, nil
            else
                local rest = S.rests[key]
                local resting = rest and t < rest
                if here and not resting and (t - (A.moveAt or t)) >= CFG.STALL_MIN and carrying == 0 then
                    S.rests[key] = t + CFG.STALL_MIN
                    A.restN, A.restSig = (A.restN or 0) + 1, A.sig
                    resting = true
                    print(TAG .. who .. ": nothing moved in " .. tostring(p.name) .. " for " .. CFG.STALL_MIN
                        .. " game minutes (" .. plural(s.logs, "log") .. " left); trying again later.")
                end
                if s.logs >= CFG.LOGS and not ropeOk then anyRope = true; setRope(sk, brain, s.logs) end
                if logsLeft and not free and not sight then anyFull = true end
                if logsLeft and sight then anySight = true end
                local active = carrying > 0
                    or (not resting and ((free and (s.bundles > 0 or (s.logs > 0 and (ropeOk or s.logs < CFG.LOGS))))
                        or (not logsLeft and s.litter > 0)))
                if active then
                    if S.last[uid] ~= key then
                        S.last[uid] = key
                        A.moveAt = t
                        print(TAG .. who .. ": carrying the logs of " .. tostring(p.name) .. " to the wood yard ("
                            .. plural(s.logs, "log") .. ", " .. plural(s.bundles, "bundle") .. " on the ground"
                            .. ((s.unloaded > 0) and (", " .. s.unloaded .. " tiles not loaded") or "") .. ").")
                    end
                    if not anyRope then clearRope(sk, brain) end
                    if free then S.full[sk] = nil end
                    progress(A, who, shortOf(ropeOk, free, sight), false)
                    S.lastH[uid] = H
                    return { H = H, kind = "patch", key = key }
                end
            end
        end
    end
    if S.last[uid] then S.last[uid] = nil end
    if not anyRope then clearRope(sk, brain) end
    if anyFull then setFull(sk, brain, yl, yards) elseif free or sight then S.full[sk] = nil end
    if anySight then setSight(brain, yl) end
    -- a bundle still in her bag (the area was finished by someone else, or after a load): she takes it to the yard from
    -- the area she last carried from
    if carrying > 0 and S.lastH[uid] then return { H = S.lastH[uid], kind = "patch", key = "last|" .. tostring(uid) } end
    S.lastH[uid] = nil
    return nil
end
M._planFor = planFor

-- ---------- the pass ----------
-- the forester whose Main runs now; the plan is made at NPC Crew's first look at her areas in that pass (so the passes
-- NPC Crew skips in its quiet window cost nothing)
local cur = nil
local function ensure(c)
    if c.planned then return end
    c.planned = true
    local ok, p = pcall(planFor, c.bandit, c.brain)
    if not ok then errOnce("plan", p); return end
    if p then c.H, c.kind, c.key = p.H, p.kind, p.key else c.H, c.kind, c.key = nil, nil, nil end
end
local function mine(brain)
    local c = cur
    if not (c and type(brain) == "table") then return nil end
    if uidOf(brain) ~= c.uid then return nil end
    ensure(c)
    return c
end
local function copyH(H) return { x1 = H.x1, y1 = H.y1, x2 = H.x2, y2 = H.y2, z = H.z, empireHaul = true } end

local function mainWrap(orig)
    return function(bandit, ...)
        if mp() then return orig(bandit, ...) end
        local brain = nil
        if bandit then pcall(function() brain = BanditBrain.Get(bandit) end) end
        local uid = uidOf(brain)
        if not uid then return orig(bandit, ...) end
        local prev = cur
        cur = { uid = uid, bandit = bandit, brain = brain }
        local ok, r = pcall(orig, bandit, ...)
        cur = prev
        if not ok then error(r, 0) end
        return r
    end
end
local function zoneWrap(orig)
    return function(brain, ...)
        local c = mine(brain)
        if c and c.H then return copyH(c.H) end
        return orig(brain, ...)
    end
end
local function clearWrap(orig)
    return function(brain, ...)
        local c = mine(brain)
        if c and c.H then return nil end
        return orig(brain, ...)
    end
end
local function spotsWrap(orig)
    return function(zone, ...)
        if type(zone) == "table" and zone.empireHaul then return {} end
        return orig(zone, ...)
    end
end
local function grownWrap(orig)
    return function(...)
        local c = cur
        if c and c.planned and c.H then return false end
        return orig(...)
    end
end
-- remember a finished clear area (before NPC Crew deletes it), then plan the rest of this pass afresh
local function finishWrap(orig)
    return function(bandit, brain, sk, fid, ...)
        local rec = nil
        if not mp() then
            pcall(function()
                local Z = Zs()
                local zn = Z.ZoneById(sk, fid, Z.KIND_CLEAR)
                local r = zn and Z.Rect(zn)
                if r then
                    rec = { sk = sk, fid = fid, name = Z.Name(zn), x1 = r.x1, y1 = r.y1, x2 = r.x2, y2 = r.y2, z = r.z or 0,
                            at = nowMin() }
                end
            end)
        end
        local ok, e = pcall(orig, bandit, brain, sk, fid, ...)
        if not ok then error(e, 0) end
        if rec then
            local okR, eR = pcall(function()
                local yards = yardsOf(brain)
                local s = scanArea(mkH(rec), yards, brain)
                if s.logs == 0 and s.bundles == 0 and s.unloaded == 0 then
                    print(TAG .. tostring(rec.name) .. " is clear; no logs on the ground.")
                    return
                end
                local md = store()
                dropPatch(sk, fid)
                local n, oldest = 0, nil
                for i, p in ipairs(md.patches) do
                    if type(p) == "table" and p.sk == sk then
                        n = n + 1
                        if not oldest or (p.at or 0) < (md.patches[oldest].at or 0) then oldest = i end
                    end
                end
                if n >= CFG.PATCH_MAX and oldest then
                    print(TAG .. tostring(md.patches[oldest].name) .. ": forgotten (more than " .. CFG.PATCH_MAX
                        .. " cleared areas wait at this base); its logs stay where they lie.")
                    table.remove(md.patches, oldest)
                end
                rec.logs, rec.bundles = s.logs, s.bundles   -- what lay there at the finish (M.pending until a forester looks)
                md.patches[#md.patches + 1] = rec
                print(TAG .. tostring(rec.name) .. " is clear: " .. plural(s.logs, "log") .. " to carry to the wood yard"
                    .. ((#yards == 0) and " once one is drawn (no wood yard yet)" or "")
                    .. ((s.unloaded > 0) and (", more in " .. s.unloaded .. " tiles not loaded") or "") .. ".")
            end)
            if not okR then errOnce("finish", eR) end
            local c = cur
            if c and uidOf(brain) == c.uid then c.planned = false end
        end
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

function M.install()
    if mp() then return false end
    local F, Z = Fo(), Zs()
    local P = type(ZombiePrograms) == "table" and ZombiePrograms.NPCForest or nil
    if not (type(F) == "table" and type(Z) == "table" and type(P) == "table") then return false end
    local ok = wrap(P, "Main", mainWrap) and wrap(F, "Zone", zoneWrap) and wrap(F, "ClearZone", clearWrap)
        and wrap(F, "Spots", spotsWrap) and wrap(F, "IsFullGrown", grownWrap) and wrap(Z, "FinishClear", finishWrap)
    if ok and not M.installed then
        M.installed = true
        print(TAG .. "on: logs cut in Clear trees areas are tied (4 logs, 2 ropes) and stacked in the base's wood yard.")
    elseif not ok and not M.warned then
        M.warned = true
        print(TAG .. "NPC Crew's forester isn't as expected (a call is missing): logs from Clear trees areas stay where they fall.")
    end
    return ok
end

-- ---------- for the other files ----------
-- 69's hourly tools pass: how many ropes this forester should have for the logs waiting in her clear area and the
-- finished areas of her base (2 per 4 logs, at most NPC Crew's 16 a trip); 0 with no wood yard
function M.ropeWant(z, b)
    if mp() or type(b) ~= "table" then return 0 end
    local fo = b.forester
    if type(fo) ~= "table" or type(fo.s) ~= "string" then return 0 end
    local yards = yardsOf(b)
    if #yards == 0 then return 0 end
    local logs = 0
    local cz = origClear(b)
    if cz then logs = logs + scanArea(mkH(cz), yards, b).logs end
    for _, p in ipairs(patchesOf(fo.s)) do
        if patchNear(p, fo.s) then logs = logs + scanArea(mkH(p), yards, b).logs end
    end
    if logs < CFG.LOGS then return 0 end
    return math.min(math.floor(logs / CFG.LOGS) * CFG.ROPES, CFG.ROPE_TRIP)
end

local NO_ROPE = "no rope in Empire storage"
-- 69 tells what its rope run for forester b found: ropes moved, or why none. No rope in Empire storage is King's to fix:
-- said once per base until rope comes (and shown in the crew window). Her bag too full for rope is hers: one line when
-- it starts, and she frees room by carrying her next bundle to the yard.
function M.ropeResult(sk, b, moved, why)
    if type(sk) ~= "string" or type(b) ~= "table" then return end
    local r = S.rope[sk]
    local uid = uidOf(b)
    if (tonumber(moved) or 0) > 0 then
        if r then r.empty = nil end
        S.ropeWhy[uid] = nil
        return
    end
    why = tostring(why or NO_ROPE)
    if why ~= NO_ROPE then
        if S.ropeWhy[uid] ~= why then
            S.ropeWhy[uid] = why
            print(TAG .. nameOf(b) .. ": " .. why .. "; the rope waits in Empire storage until the bag has room.")
        end
        return
    end
    S.ropeWhy[uid] = nil
    if not r then r = { who = {} }; S.rope[sk] = r end
    if r.who[uid] == nil then r.who[uid] = 0 end
    if r.empty then return end
    r.empty = why
    local logs = ropeLogs(r)
    print(TAG .. nameOf(b) .. ": " .. r.empty .. ". The wood yard needs rope to tie logs: 2 ropes per 4 logs"
        .. ((logs > 0) and (" (" .. plural(logs, "log") .. " waiting)") or "") .. ".")
end

local siteYards
local function yardCount(sk)
    local Z = Zs()
    local n = 0
    if isFn(Z, "ZonesOf") then pcall(function() n = #(Z.ZonesOf(sk, Z.KIND_YARD or "fyard") or {}) end) end
    return n
end
local function clearCount(sk)
    local Z = Zs()
    local n = 0
    if isFn(Z, "ZonesOf") then pcall(function() n = #(Z.ZonesOf(sk, Z.KIND_CLEAR or "fclear") or {}) end) end
    return n
end
-- 69's rope run rides on 63's hourly pass, which runs only while the Empire menu's "Crew auto jobs" switch is on
local function autoOff()
    local J = EmpireCrewJobs
    if not isFn(J, "isAuto") then return false end
    local on = true
    pcall(function() on = J.isAuto() ~= false end)
    return not on
end
local AUTO_OFF = "Crew auto jobs is off, so the crew don't take rope from Empire storage: switch it on (Empire menu),"
    .. " or put rope in a crew bin."
local function ropeText(sk)
    local r = S.rope[sk]
    if not r then return nil end
    local s = "The wood yard needs rope to tie logs: 2 ropes per 4 logs"
    local logs = ropeLogs(r)
    if logs > 0 then s = s .. " (" .. plural(logs, "log") .. " waiting)" end
    s = s .. "."
    if r.empty then s = s .. " There is none in Empire storage: put some there and the crew take it on the hour."
    elseif logs > 0 and autoOff() then s = s .. " " .. AUTO_OFF end
    return s
end

-- the base's own wood yards (NPC Crew's zones of kind fyard), as rectangles
siteYards = function(sk)
    local Z = Zs()
    local list = {}
    if not (isFn(Z, "ZonesOf") and isFn(Z, "Rect")) then return list end
    pcall(function()
        for _, zn in ipairs(Z.ZonesOf(sk, Z.KIND_YARD or "fyard") or {}) do
            local r = Z.Rect(zn)
            if r then list[#list + 1] = r end
        end
    end)
    return list
end

local function isAre(n) return (n == 1) and " is" or " are" end
-- the Wood yard line: how full it is, plainly, and what keeps the rest from taking a bundle; nil with no yard
function M.yardText(sk)
    if mp() or type(sk) ~= "string" then return nil end
    local yards = siteYards(sk)
    if #yards == 0 then return nil end
    local c = yardLook(yards).c
    local what = (#yards == 1) and "Wood yard" or "Wood yards"
    if c.unseen >= c.tiles then return what .. ": too far from you to count. Go near it to see how full it is." end
    local none = c.spots == 0 and c.unseen == 0
    local s = { none and (what .. ": no tile in it can take a bundle.") or (what .. ": " .. spotsOf(c) .. ".") }
    if c.unseen > 0 then s[#s + 1] = plural(c.unseen, "tile") .. isAre(c.unseen) .. " too far from you to count." end
    if c.air > 0 then
        s[#s + 1] = plural(c.air, "tile") .. isAre(c.air) .. " drawn upstairs where there is no floor: draw the yard again"
            .. " while standing on the ground floor."
    end
    if c.blocked > 0 then
        s[#s + 1] = plural(c.blocked, "tile") .. ((c.blocked == 1) and " has" or " have") .. " a tree, a wall or no floor"
            .. ((none and c.air == 0) and ": draw the yard again on open ground." or ".")
    end
    if c.covered > 0 then
        s[#s + 1] = plural(c.covered, "tile") .. isAre(c.covered) .. " covered (logs or other things lie there): clear"
            .. ((c.covered == 1) and " it" or " them") .. " to make room."
    end
    if c.free == 0 and c.unseen == 0 and c.spots > 0 and c.covered == 0 then
        s[#s + 1] = "It is full: the logs wait where they were cut. Draw a bigger yard or another one."
    end
    return table.concat(s, " ")
end

-- 85_CrewNearBase: a forester carrying logs for the wood yard is busy near the base (not sent home)
function M.carrying(uid) return uid ~= nil and (S.lastH[uid] ~= nil or S.spells[uid] ~= nil) end

-- the Work areas tab's line under a kind (63): "clear" and "yard"; nil when there is nothing to say
function M.kindNote(sk, key)
    if mp() or type(sk) ~= "string" then return nil end
    local out = {}
    local waiting = #patchesOf(sk)
    if key == "clear" then
        if yardCount(sk) == 0 then
            if waiting > 0 or clearCount(sk) > 0 then
                out[#out + 1] = "No wood yard: the cut logs stay where they fall. Draw a wood yard and the foresters carry"
                    .. " them there."
            end
        elseif waiting > 0 then
            out[#out + 1] = plural(waiting, "cleared area") .. ((waiting == 1) and " still has" or " still have")
                .. " logs to carry to the wood yard."
        end
    elseif key == "yard" then
        local yt = M.yardText(sk)
        if yt then out[#out + 1] = yt end
        local rt = ropeText(sk)
        if rt then out[#out + 1] = rt end
    end
    if #out == 0 then return nil end
    return table.concat(out, " ")
end

-- 80_CrewPlanner (Best jobs, 3 Dec 2026): the felled wood still waiting in this base's finished clearings, which is
-- forester work even with no live forest area left. { readyAreas, work, workers }: readyAreas = finished areas near the
-- base the foresters can carry from now (a wood yard is drawn and no fresh look found it full); work = logs left in them
-- (a bundle counts its 4), from the last look a forester's pass made, else what lay there when the area finished (an
-- area from before that is counted as 0); workers = foresters that work is worth: 2 from CFG.TWO_HANDS logs, else 1,
-- 0 with nothing ready. Reads only what is remembered: no tile is looked at here.
function M.pending(sk)
    local out = { readyAreas = 0, work = 0, workers = 0 }
    if mp() or type(sk) ~= "string" then return out end
    local list = patchesOf(sk)
    if #list == 0 or S.full[sk] ~= nil or yardCount(sk) == 0 then return out end
    for _, p in ipairs(list) do
        if patchNear(p, sk) then
            local A = S.areas["p|" .. sk .. "|" .. tostring(p.fid)]
            local logs = tonumber(A and A.logs or p.logs) or 0
            local bundles = tonumber(A and A.bundles or p.bundles) or 0
            out.readyAreas = out.readyAreas + 1
            out.work = out.work + logs + bundles * CFG.LOGS
        end
    end
    if out.readyAreas > 0 then out.workers = (out.work >= CFG.TWO_HANDS) and 2 or 1 end
    return out
end

-- the Hands off tab's "Needs you" cards (76): no rope anywhere (or Crew auto jobs off while logs wait for rope), a full
-- yard while logs wait
function M.kingNeeds()
    local out = {}
    if mp() then return out end
    local keys = {}
    local off = autoOff()
    for sk, r in pairs(S.rope) do if r.empty or (off and ropeLogs(r) > 0) then keys[#keys + 1] = sk end end
    table.sort(keys)
    for _, sk in ipairs(keys) do
        local r = S.rope[sk]
        local logs = ropeLogs(r)
        local waiting = (logs > 0) and (", " .. plural(logs, "log") .. " waiting") or ""
        if r.empty then
            out[#out + 1] = { text = "No rope for the wood yard: put rope in Empire storage (2 ropes tie 4 logs" .. waiting .. ").",
                tip = "The foresters tie the logs of Clear trees areas in fours and stack them in the wood yard. The crew"
                    .. " take rope from Empire storage on the hour." }
        else
            out[#out + 1] = { text = "No rope for the wood yard (2 ropes tie 4 logs" .. waiting .. "). " .. AUTO_OFF,
                tip = "The crew take rope from Empire storage on the hourly Crew auto jobs pass." }
        end
    end
    -- a full yard: only when a fresh look still finds no free spot with every tile loaded
    local fulls = {}
    for sk in pairs(S.full) do fulls[#fulls + 1] = sk end
    table.sort(fulls)
    local said = false
    for _, sk in ipairs(fulls) do
        local f = S.full[sk]
        local yards = (type(f) == "table" and type(f.yards) == "table" and #f.yards > 0) and f.yards or siteYards(sk)
        local c = (#yards > 0) and yardLook(yards).c or nil
        if not c or c.free > 0 or c.unseen > 0 then
            S.full[sk] = nil
        elseif not said then
            said = true
            local w, fix = noRoom(c)
            out[#out + 1] = { text = "T" .. w:sub(2) .. ": " .. fix .. ".",
                tip = "Until there is room, the logs wait where they were cut. Work areas says how full the yard is." }
        end
    end
    return out
end

M.install()
if type(Events) == "table" and type(Events.OnGameStart) == "table" and isFn(Events.OnGameStart, "Add") then
    Events.OnGameStart.Add(function() pcall(M.install) end)
end
