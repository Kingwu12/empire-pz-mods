-- Empire QoL - Crew "away" watch (30 Nov 2026). Read-only diagnostic.
-- King: "why does some times survives show away and just gone? ... itsays out of range waiting where you left them but i
--        never took them they were always in base"
--
-- WHY: NPC Crew's roster window shows a member as Away ("Out of range - waiting where you left them") when she is in the
--   roster but not in Bandits' live caches (client/ISUI/BanditsNPCRosterPanel.lua collectCompanions: BanditZombie.CacheLightB
--   merged with BanditsNPC.Skills.HiddenB, then an identity check against BanditZombie.Cache). Its restore sweep
--   (client/BanditsNPCPersistence.lua, RESTORE_NEAR = 25) only rebuilds a missing member when you stand within 25 tiles of
--   her post, and the base is about 87 x 72 tiles, so one posted across the base can stay missing. NPC Crew's own log is
--   off in this save, so we could not see who went away or why.
--
-- WHAT: every in-game ten minutes (and once about 10 real seconds after game start) it asks the roster panel's question
--   for each of your rostered members, and prints one "[EmpireCrewAway]" console line when one CHANGES: went away (name,
--   her post as the sweep reads it, entry.post or entry.bsDownAt, the distance from you to it, whether the post square is
--   loaded, whether you are in your Empire base) or came back (and how long she was away in game time). A member away at a
--   loaded post while you stand in the base for 3 checks in a row (30 game minutes) gets one extra "still missing" line.
--   It never moves, restores, recruits, dismisses or edits crew or roster data. Single player only. State is a Lua table.
--
-- UNVERIFIED in game: that entry.post is filled for the members who go missing; that the player's "in base" answer
--   (EmpireBases.activeBase, a rectangle test on the painted base) matches where the crew is posted; the 10 s start delay.

EmpireCrewAwayWatch = EmpireCrewAwayWatch or {}
local M = EmpireCrewAwayWatch

local TAG = "[EmpireCrewAway] "
M.RESTORE_NEAR = 25     -- NPC Crew BanditsNPCPersistence.lua RESTORE_NEAR (tiles)
M.MAX_MEMBERS = 20
M.STUCK_CHECKS = 3      -- checks in a row (30 game minutes) away at a loaded post while you are in the base
M.START_TICKS = 600     -- about 10 real seconds at 60 ticks a second

M.state = {}            -- [rosterUid] = { away, name, since (world hours), stuck (checks), said }

local floor, sqrt = math.floor, math.sqrt

local function say(s) print(TAG .. s) end

local function nowHours()
    local h = nil
    pcall(function() h = getGameTime():getWorldAgeHours() end)
    return tonumber(h)
end

local function span(hours)
    local m = floor((tonumber(hours) or 0) * 60 + 0.5)
    if m < 0 then m = 0 end
    if m >= 60 then return floor(m / 60) .. " h " .. (m % 60) .. " min" end
    return m .. " min"
end

-- The roster panel's question (collectCompanions): who of mine is in the live caches. Returns the set of npcUids seen,
-- or nil when NPC Crew / Bandits are not there or a read failed.
local function liveSet()
    local B = BanditsNPC
    if type(B) ~= "table" or type(B.IsMine) ~= "function" then return nil end
    if type(BanditZombie) ~= "table" then return nil end
    local seen = {}
    local ok = pcall(function()
        local cacheB = BanditZombie.CacheLightB or {}
        local hidden = B.Skills and B.Skills.HiddenB
        if hidden then
            local merged = {}
            for id, l in pairs(cacheB) do merged[id] = l end
            for id, l in pairs(hidden) do merged[id] = l end
            cacheB = merged
        end
        local cache = BanditZombie.Cache or {}
        for id, light in pairs(cacheB) do
            local brain = light and light.brain
            if brain and brain.recruited and B.IsMine(brain) then
                local z = cache[id]
                pcall(function()
                    if z and BanditUtils and BanditUtils.GetZombieID and BanditUtils.GetZombieID(z) ~= id then z = nil end
                end)
                local dead = false
                if z then pcall(function() dead = z:isDead() end) end
                if z and not dead and brain.npcUid then seen[brain.npcUid] = true end
            end
        end
    end)
    if not ok then return nil end
    return seen
end

-- The roster's own members that are rostered and mine: { uid = entry }, capped.
local function rosterMine()
    local out, n = {}, 0
    local ok = pcall(function()
        local r = nil
        -- ModData.get, never getOrCreate: this file must not create NPC Crew's roster
        if ModData.exists and not ModData.exists("TrueCompanionsRoster") then return end
        r = ModData.get("TrueCompanionsRoster")
        for uid, entry in pairs(r or {}) do
            local brain = type(entry) == "table" and entry.brain
            if brain and BanditsNPC.IsMine(brain) then
                n = n + 1
                if n > M.MAX_MEMBERS then break end
                out[uid] = entry
            end
        end
    end)
    if not ok then return nil end
    return out
end

-- Where NPC Crew's sweep rebuilds her: a downed member's bsDownAt, else entry.post (BanditsNPCPersistence.lua ~9490).
local function postOf(entry)
    local p = nil
    pcall(function()
        local d = entry.bsDownAt
        if type(d) == "table" and type(entry.brain) == "table" and entry.brain.downed
           and tonumber(d.x) and tonumber(d.y) then
            p = { x = tonumber(d.x), y = tonumber(d.y), z = tonumber(d.z) or 0 }
        elseif type(entry.post) == "table" and tonumber(entry.post.x) and tonumber(entry.post.y) then
            p = { x = tonumber(entry.post.x), y = tonumber(entry.post.y), z = tonumber(entry.post.z) or 0 }
        end
    end)
    return p
end

local function inBase(player)
    local b = nil
    pcall(function() b = EmpireBases and EmpireBases.activeBase and EmpireBases.activeBase(player) end)
    return b ~= nil
end

function M.check()
    pcall(function()
        if isClient() then return end
        local player = getSpecificPlayer(0)
        if not player then return end
        local seen = liveSet()
        local mine = rosterMine()
        if not seen or not mine then return end      -- no NPC Crew, or a read failed: change nothing
        local now = nowHours()
        local px, py, pz = player:getX(), player:getY(), player:getZ()
        local base = inBase(player)
        for uid, entry in pairs(mine) do
            local st = M.state[uid]
            local name = tostring(entry.brain.fullname or uid)
            if not seen[uid] then
                local post = postOf(entry)
                local loaded = false
                if post then
                    pcall(function() loaded = getCell():getGridSquare(post.x, post.y, post.z) ~= nil end)
                end
                if not st or not st.away then
                    st = { away = true, name = name, since = now, stuck = 0, said = false }
                    M.state[uid] = st
                    local where = "post unknown"
                    local rule = ""
                    if post then
                        local d = sqrt((px - (post.x + 0.5)) ^ 2 + (py - (post.y + 0.5)) ^ 2)
                        where = "post " .. post.x .. "," .. post.y .. "," .. post.z .. " is " .. floor(d + 0.5)
                            .. " tiles from you (" .. floor(px) .. "," .. floor(py) .. "," .. floor(pz)
                            .. "), post square loaded=" .. tostring(loaded)
                        st.dist = d
                    end
                    say(name .. " is away: " .. where .. ", you are " .. (base and "in the base" or "outside the base")
                        .. "; NPC Crew only rebuilds within " .. M.RESTORE_NEAR .. " tiles")
                end
                st.name = name
                if loaded and base then st.stuck = (st.stuck or 0) + 1 else st.stuck = 0 end
                if st.stuck >= M.STUCK_CHECKS and not st.said then
                    st.said = true
                    say(name .. " is still missing at a loaded post: away for " .. st.stuck .. " checks in a row ("
                        .. (st.stuck * 10) .. " in-game minutes) with you in the base")
                end
            elseif st and st.away then
                say(name .. " is back (was away " .. span((now or 0) - (st.since or now or 0)) .. " in game)")
                M.state[uid] = nil
            end
        end
        -- left the roster (dismissed, gone) while marked away: forget quietly
        for uid in pairs(M.state) do if not mine[uid] then M.state[uid] = nil end end
    end)
end

local countdown = M.START_TICKS
local function onTick()
    countdown = countdown - 1
    if countdown > 0 then return end
    pcall(function() Events.OnTick.Remove(onTick) end)
    M.check()
end

pcall(function()
    if Events and Events.EveryTenMinutes then Events.EveryTenMinutes.Add(M.check) end
    if Events and Events.OnTick then Events.OnTick.Add(onTick) end
end)
