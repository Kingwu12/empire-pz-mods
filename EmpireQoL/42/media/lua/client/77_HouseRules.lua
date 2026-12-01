-- Empire QoL :: 77_HouseRules.lua  (1 Dec 2026, B42.22)
-- King: "we never want respawn as that kills the satisfaction... there are soo many zombies on map to clear anyways"
-- and "we dont want randomly spawning zombies...".
-- At game start (single player only) this makes sure the save's sandbox values keep those rules, even if a
-- mod update, the sandbox page or an old preset turned something back on. It only rewrites a value that breaks
-- a rule (a value that is already fine is never touched):
--   ZombieRespawn         must be 4 (None); RespawnHours, RespawnUnseenHours, RespawnMultiplier must be 0
--   ZombieMigrate         must be false     (cleared areas do not refill from outside)
--   RedistributeHours     must be 0         (zombies are not shuffled into empty parts of a cell)
--   PopulationPeakMultiplier  must not be above PopulationStartMultiplier (no climb over the days)
--   Reactive Sound Events (only when that mod is loaded): ReactiveSEScenes.EnableZombieScene = false,
--     ReactiveSEScenes.EnableScreamScene = false, ReactiveSEScenes.ScreamZombieCount = 0.
--     Gunfight, crash and corpse scenes are left alone (they place corpses and loot, no live zombies).
--   Military Drop (only when loaded): MilitaryDrop.MinZombies = 0 and MilitaryDrop.MaxZombies = 0 (no guards).
--   GeneratorFuelConsumption must be 1.0 (normal). King 1 Dec 2026, asked whether to keep the near-free 0.01
--     the save had: "Normal fuel use". Generators burn fuel at the vanilla rate again.
--   BanditsNPC.MaxCrewPerPlayer (only when NPC Crew is loaded) at least 20: room for the crew pipelines' full chain
--     (sorter, farmer, chemist, smith, reloader and the scavengers). A higher cap is never lowered.
--   ammomakerOptions.Primers (only when Ammo Maker is loaded) true when it is false: the crew pipelines make primers
--     (75_CrewWork). Ammo Maker reads it when the game loads (OnInitGlobalModData), so it applies from the next load.
--     King's own hand-loading then needs a primer per round too.
-- Not touched: MetaEvent, Helicopter and everything else.
-- Same mechanism as 50_Cheats.lua and 58_CrewBaseArea.lua: option:setValue + getSandboxOptions():set + toLua(),
-- so the change persists in the save and SandboxVars is refreshed. The vanilla zombie options are likely under
-- "ZombieConfig." (or "ZombieLore."), so each name is tried with those prefixes and then bare; the line in
-- console.txt says which full name was found. Changes apply to cells not yet loaded: a cell already visited
-- keeps the zombies it has. One console line per changed value and one summary; nothing per frame.

EmpireHouseRules = EmpireHouseRules or {}
local H = EmpireHouseRules

local PREFIXES = { "ZombieConfig.", "ZombieLore.", "" }

local function mpClient()
    local c = false
    pcall(function() c = isClient and isClient() end)
    return c and true or false
end

-- find an option by (possibly prefix-less) name: returns fullName, value or nil
local function find(so, name, exact)
    local list = exact and { "" } or PREFIXES
    for _, p in ipairs(list) do
        local full = p .. name
        local v, found = nil, false
        pcall(function()
            local o = so:getOptionByName(full)
            if o then v = o:getValue(); found = true end
        end)
        if found then return full, v end
    end
    return nil
end

local function num(v) return tonumber(v) end

-- one rule: returns true when it changed something
local function enforce(so, st, name, bad, want, exact)
    local full, cur = find(so, name, exact)
    if not full then return false end
    if not bad(cur) then return false end
    local ok = pcall(function()
        local o = so:getOptionByName(full)
        o:setValue(want)
        so:set(full, want)
    end)
    if ok then
        st.changed = st.changed + 1
        st.dirty = true
        print("[EmpireHouseRules] " .. name .. " " .. tostring(cur) .. " -> " .. tostring(want) .. " (" .. full .. ")")
    else
        st.failed = st.failed + 1
        print("[EmpireHouseRules] could not set " .. full .. " (see console)")
    end
    return ok
end

function H.apply()
    if mpClient() then return nil end
    local so = nil
    pcall(function() so = getSandboxOptions() end)
    if not so then print("[EmpireHouseRules] no sandbox options in this build"); return nil end
    local st = { changed = 0, failed = 0, dirty = false }
    local function above0(v) return num(v) ~= nil and num(v) > 0 end
    local function isTrue(v) return v == true end
    local function notNone(v) return num(v) ~= nil and num(v) ~= 4 end

    enforce(so, st, "ZombieRespawn", notNone, 4)
    enforce(so, st, "RespawnHours", above0, 0)
    enforce(so, st, "RespawnUnseenHours", above0, 0)
    enforce(so, st, "RespawnMultiplier", above0, 0)
    enforce(so, st, "ZombieMigrate", isTrue, false)
    enforce(so, st, "RedistributeHours", above0, 0)

    -- population peak: never above the start multiplier
    local _, startM = find(so, "PopulationStartMultiplier")
    startM = num(startM)
    if startM then
        enforce(so, st, "PopulationPeakMultiplier", function(v) return num(v) ~= nil and num(v) > startM end, startM)
    end

    enforce(so, st, "ReactiveSEScenes.EnableZombieScene", isTrue, false, true)
    enforce(so, st, "ReactiveSEScenes.EnableScreamScene", isTrue, false, true)
    enforce(so, st, "ReactiveSEScenes.ScreamZombieCount", above0, 0, true)
    enforce(so, st, "MilitaryDrop.MinZombies", above0, 0, true)
    enforce(so, st, "MilitaryDrop.MaxZombies", above0, 0, true)

    -- generators burn fuel at the normal rate
    enforce(so, st, "GeneratorFuelConsumption", function(v) return num(v) ~= nil and math.abs(num(v) - 1.0) > 0.0001 end, 1.0, true)

    -- the crew pipelines (75_CrewWork, 1 Dec 2026): room for a full chain crew (never lowered), and Ammo Maker's primers
    enforce(so, st, "BanditsNPC.MaxCrewPerPlayer", function(v) return num(v) ~= nil and num(v) < 20 end, 20, true)
    if enforce(so, st, "ammomakerOptions.Primers", function(v) return v == false end, true, true) then
        print("[EmpireHouseRules] Ammo Maker reads its Primers option when the game loads: rounds need primers from the"
            .. " next load (save, quit and load once)")
    end

    if st.dirty then pcall(function() so:toLua() end) end
    print("[EmpireHouseRules] " .. st.changed .. " value(s) changed, " .. st.failed .. " failed"
        .. (st.changed > 0 and " (applies to cells not yet loaded)" or ""))
    return st
end

Events.OnGameStart.Add(function() pcall(H.apply) end)
