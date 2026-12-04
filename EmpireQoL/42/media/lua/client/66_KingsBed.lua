-- Empire QoL - King's bed: the crew keeps off it (30 Nov 2026)
-- King: "i dont want crew sleeping in my specific bed at night ... ill make some quaters type place"
-- WHAT IT DOES:
--   * The bed you sleep in is yours: the first game minute you are asleep in it, every tile of it is marked. Sleep in another
--     bed and that one is yours instead (the old one is free for the crew again). A bed you marked by hand stays yours.
--   * Right-click a bed: "Empire: My bed (crew keep off)" marks it; on a bed of yours, "Empire: Let the crew use this bed"
--     frees it for good (sleeping in it no longer marks it; "My bed" takes it back).
--   * NPC Crew (Workshop 3800132623) keeps off your beds: they are left out of its scan of the base's beds, and a crew
--     member given one of your beds by hand in its Orders tab loses that spot and takes a free bed.
-- WHERE THE MARK LIVES: in the bed object's ModData ("EmpireBed" = "mine", "crew" or "auto:<n>"), on every tile of the bed,
--   so it saves with the bed and there is no list to keep. "auto:<n>" counts only while n is the latest bed you slept in
--   (global ModData EmpireKingBed.auto).
-- WHICH NPC CREW FUNCTIONS ARE WRAPPED, AND WHY (shared/BanditsNPCBase.lua, v3.14.93):
--   * Base.Classify(square): the one test its base scan files beds with (looked up through the table for every square).
--     A square holding one of your beds answers "no bed" there, so the scan never lists it.
--   * Base.Resolve(brain, "bed", ...): the one door every bed choice goes through (routine, schedule, guardian, programs).
--     It takes the hand-set bed first, then the scanned ones, and already has a skip filter: your beds are added to the
--     skip, and a hand-set spot on your bed is cleared through NPC Crew's own Interact.ClearSpot (one console line).
--     A side of a real double bed that 81_CrewSleep gave a crew member is answered by 81 first (EmpireCrewSleep.resolveBed,
--     3 Dec 2026): NPC Crew holds the whole bed for whoever lies in it, which kept the second sleeper out.
--   Both wraps run the original unchanged for anything else, and fall back to it if this part fails. Installed at load and
--   again at game start (the crew mod may load after this file), never twice.
-- The sleep itself is not wrapped (NPC Crew replaces the vanilla sleep gate and re-asserts it at game start): a check once
-- per game minute asks whether you are asleep and in which bed (IsoPlayer isAsleep / getBed, jar 42.22.2).
-- DESIGN (references, internal only): a bed owner (a bed assigned to one colonist is used by no one else) and
--   a claimed bed (sleeping in a bed makes it yours).
-- UNVERIFIED IN THE GAME: that getBed answers the bed you lie in on King's save (sleeping pills, a bed in a vehicle); that a
--   two-tile bed lists both tiles (getSpriteGridObjectsIncludingSelf); that the crew's bed scan is rebuilt soon after a mark
--   (Base.Forget is called for every beacon); that the mark reaches other players in multiplayer (transmitModData).

EmpireKingsBed = EmpireKingsBed or {}
local M = EmpireKingsBed
local TAG = "[EmpireKingsBed] "
M.KEY = "EmpireBed"
M.DATA = "EmpireKingBed"
M._told = {}            -- [crew member|spot] = true: the console line about a lost hand-set bed, once per session

local floor = math.floor

local function halo(player, msg)
    if not player then return end
    pcall(function() HaloTextHelper.addTextWithArrow(player, msg, "[br/]", false, HaloTextHelper.getColorGreen()) end)
end

local function crewBase()
    local B = BanditsNPC
    return type(B) == "table" and type(B.Base) == "table" and B.Base or nil
end

-- a real bed: NPC Crew's own bed test when it is there (chairs and sofas with the bed flag are not beds), else the
-- engine's bed flag
local function isBed(o)
    if not o then return false end
    local ok = false
    pcall(function()
        local B = crewBase()
        if B and type(B.P) == "table" and type(B.P.bed) == "function" then
            ok = B.P.bed(o) and true or false
        else
            ok = (o:getSprite() ~= nil and o:getProperties():has(IsoFlagType.bed)) and true or false
        end
    end)
    return ok
end
M.isBed = isBed

local function latest()
    local n = 0
    pcall(function() n = tonumber(ModData.getOrCreate(M.DATA).auto) or 0 end)
    return n
end

local function markOf(o)
    local v = nil
    pcall(function() if o:hasModData() then v = o:getModData()[M.KEY] end end)
    return v
end

-- is this bed yours?
local function isKings(o)
    local v = markOf(o)
    if v == "mine" then return true end
    if type(v) == "string" and v:sub(1, 5) == "auto:" then return tonumber(v:sub(6)) == latest() end
    return false
end
M.isKings = isKings

-- every tile of the bed (a single bed is two objects, a double four)
local function tilesOf(bed)
    local out = { bed }
    pcall(function()
        local list = bed:getSpriteGridObjectsIncludingSelf(ArrayList.new())
        if list and list:size() > 0 then
            out = {}
            for i = 0, list:size() - 1 do out[#out + 1] = list:get(i) end
        end
    end)
    return out
end

-- the crew mod files beds once per scan: drop the scans so the next look sees the mark
local function forgetScans()
    pcall(function()
        local B = crewBase()
        local R = BanditsNPC.BeaconRegistry
        if not (B and type(B.Forget) == "function" and type(R) == "table" and type(R.Sites) == "function") then return end
        for _, s in pairs(R.Sites() or {}) do pcall(B.Forget, s) end
    end)
end

function M.setMark(bed, v)
    local n = 0
    for _, o in ipairs(tilesOf(bed)) do
        local ok = pcall(function() o:getModData()[M.KEY] = v end)
        if ok then n = n + 1 end
        pcall(function() o:transmitModData() end)
    end
    forgetScans()
    return n
end

local function where(o)
    local s = "?"
    pcall(function() s = o:getX() .. "," .. o:getY() .. "," .. o:getZ() end)
    if s == "?" then pcall(function() local q = o:getSquare(); s = q:getX() .. "," .. q:getY() .. "," .. q:getZ() end) end
    return s
end

-- one of your beds on this square?
local function kingsBedAt(sq)
    if not sq then return false end
    local hit = false
    pcall(function()
        local objs = sq:getObjects()
        for i = 0, objs:size() - 1 do
            local o = objs:get(i)
            if markOf(o) ~= nil and isKings(o) then hit = true; return end
        end
    end)
    return hit
end
M.kingsBedAt = kingsBedAt

-- a crew spot { x, y, z } on one of your beds?
local function spotIsKings(s)
    if type(s) ~= "table" or not tonumber(s.x) or not tonumber(s.y) then return false end
    local sq = nil
    pcall(function() sq = getCell():getGridSquare(floor(s.x), floor(s.y), floor(tonumber(s.z) or 0)) end)
    return kingsBedAt(sq)
end
M.spotIsKings = spotIsKings

-- ---------- NPC Crew ----------
local function wrapClassify(orig)
    return function(square, ...)
        local r = orig(square, ...)
        if type(r) == "table" and r.bed then
            local ok, mine = pcall(kingsBedAt, square)
            if ok and mine then r.bed = false; r.bedGrid = nil; r.bedOrigin = nil; r.kingsBed = true end
        end
        return r
    end
end

local function dropHandBed(brain, bandit, s)
    local name = tostring(brain.fullname or brain.name or brain.npcUid or brain.id or "A crew member")
    local spot = floor(s.x) .. "," .. floor(s.y) .. "," .. floor(tonumber(s.z) or 0)
    local I = BanditsNPC.Interact
    if bandit and type(I) == "table" and type(I.ClearSpot) == "function" then pcall(I.ClearSpot, bandit, "bed") end
    local cleared = not (type(brain.spots) == "table" and brain.spots.bed == s)
    local k = name .. "|" .. spot .. "|" .. tostring(cleared)
    if M._told[k] then return end
    M._told[k] = true
    if cleared then
        print(TAG .. name .. " had your bed at " .. spot .. " as their bed (set by hand); it is yours, so they take a free bed "
            .. "now (NPC Crew Orders tab: Set bed gives them another)")
    else
        print(TAG .. name .. " has your bed at " .. spot .. " as their bed (set by hand); they skip it and take a free bed")
    end
end

local function wrapResolve(orig)
    return function(brain, key, bandit, filter, dry, noShare, skip, ...)
        if key ~= "bed" then return orig(brain, key, bandit, filter, dry, noShare, skip, ...) end
        local skip2 = skip
        local ok = pcall(function()
            local s = type(brain) == "table" and type(brain.spots) == "table" and brain.spots.bed or nil
            if s and spotIsKings(s) then dropHandBed(brain, bandit, s) end
            skip2 = function(sp)
                if spotIsKings(sp) then return true end
                if skip then return skip(sp) end
                return false
            end
        end)
        if not ok then skip2 = skip end
        -- 81_CrewSleep (3 Dec 2026): NPC Crew holds a whole bed for whoever lies in it, so the second side of a real double
        -- bed was refused while the first side was taken. For a side 81 gave this member (its own tile free, not yours,
        -- the caller's filter and skip passed) 81 answers; anything else goes to NPC Crew as before.
        local CS = EmpireCrewSleep
        if type(CS) == "table" and type(CS.resolveBed) == "function" then
            local okS, s, mine = pcall(CS.resolveBed, brain, bandit, filter, dry, noShare, skip2)
            if okS and mine == true and s then return s end
        end
        return orig(brain, key, bandit, filter, dry, noShare, skip2, ...)
    end
end

function M.install()
    local B = crewBase()
    if not B then return 0 end
    local did = {}
    if type(B.Classify) == "function" and B.Classify ~= M._classify then
        M._classify = wrapClassify(B.Classify); B.Classify = M._classify; did[#did + 1] = "Base.Classify"
    end
    if type(B.Resolve) == "function" and B.Resolve ~= M._resolve then
        M._resolve = wrapResolve(B.Resolve); B.Resolve = M._resolve; did[#did + 1] = "Base.Resolve"
    end
    if #did > 0 then print(TAG .. "the crew keeps off your beds: " .. table.concat(did, ", ")) end
    return #did
end

-- ---------- the bed you sleep in ----------
-- Returns true when this made the bed yours.
function M.slept(player, bed)
    if not isBed(bed) then return false end
    local v = markOf(bed)
    if v == "crew" or v == "mine" or isKings(bed) then return false end
    local d = ModData.getOrCreate(M.DATA)
    d.auto = (tonumber(d.auto) or 0) + 1
    M.setMark(bed, "auto:" .. d.auto)
    print(TAG .. "the bed you sleep in at " .. where(bed) .. " is yours now: the crew keeps off it (right-click it, "
        .. "Empire: Let the crew use this bed, to share it)")
    halo(player, "This bed is yours now: the crew keeps off it")
    return true
end

local lastBed = nil
local function onMinute()
    local p = getSpecificPlayer(0)
    if not p then return end
    local asleep = false
    pcall(function() asleep = p:isAsleep() == true end)
    if not asleep then lastBed = nil; return end
    local bed = nil
    pcall(function() bed = p:getBed() end)
    if not bed or bed == lastBed then return end
    lastBed = bed
    local ok, err = pcall(M.slept, p, bed)
    if not ok then print(TAG .. "marking the bed failed: " .. tostring(err)) end
end

-- ---------- right-click a bed ----------
local function bedIn(worldobjects)
    for _, o in ipairs(worldobjects or {}) do if isBed(o) then return o end end
    for _, o in ipairs(worldobjects or {}) do
        local found = nil
        pcall(function()
            local objs = o:getSquare():getObjects()
            for i = 0, objs:size() - 1 do
                if isBed(objs:get(i)) then found = objs:get(i); return end
            end
        end)
        if found then return found end
    end
    return nil
end

local function onFill(player, context, worldobjects, test)
    if test then return end
    local bed = bedIn(worldobjects)
    if not bed then return end
    local p = getSpecificPlayer(player)
    if isKings(bed) then
        context:addOption("Empire: Let the crew use this bed", bed, function(b)
            M.setMark(b, "crew")
            print(TAG .. "the crew may sleep in the bed at " .. where(b) .. " now")
            halo(p, "The crew may sleep in this bed now")
        end)
    else
        context:addOption("Empire: My bed (crew keep off)", bed, function(b)
            M.setMark(b, "mine")
            print(TAG .. "the bed at " .. where(b) .. " is yours: the crew keeps off it")
            halo(p, "This bed is yours: the crew keeps off it")
        end)
    end
end

pcall(M.install)                                            -- the crew mod's shared files load before client files
Events.OnGameStart.Add(function() pcall(M.install) end)     -- and again in case it loaded after this file
Events.EveryOneMinute.Add(onMinute)
Events.OnFillWorldObjectContextMenu.Add(function(player, context, worldobjects, test)
    local ok, err = pcall(onFill, player, context, worldobjects, test)
    if not ok then print(TAG .. "bed menu failed: " .. tostring(err)) end
end)
