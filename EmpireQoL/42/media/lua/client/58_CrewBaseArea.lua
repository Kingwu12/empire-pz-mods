-- Empire QoL - The crew's base area reaches as far as the crew mod allows (30 Nov 2026)
-- King: "since my base area so large like theres a farm land area next to the whole river patrol area... but then the NPC
-- mod area is only limited to the beacon center radius right? so its kinda shit?"
--
-- WHY: NPC Crew (Workshop 3800132623) only lets you draw its base area within BaseAreaRadius tiles of the beacon
-- (Chebyshev, sandbox option, default 45; the mod allows 45 to 75: BanditsNPC.SiteRules.Radius, read live). King's save
-- has 45, and his Empire base zone reaches 49 tiles east of the beacon. Farm fields, forest, fishing and animal zones
-- already reach 75 (BanditsNPC.Schedule.HOME_RANGE). 75 is the crew mod's ceiling on purpose: the game keeps about 76
-- tiles around you loaded, so past that the crew could never work an area while you are at the beacon.
-- WHAT IT DOES: at game start it raises BaseAreaRadius to 75, the crew mod's own maximum, in the sandbox options (saved
-- with the game) and in SandboxVars (what the crew mod reads). It never lowers a higher value. Single player only: on a
-- multiplayer client the server's options rule. Nothing else about the crew changes.
-- UNVERIFIED IN THE ENGINE: that the sandbox option takes the new value (setValue, else parse); the console line says
--   which, and the crew mod reads SandboxVars, which is set either way.

EmpireCrewArea = EmpireCrewArea or {}
local M = EmpireCrewArea
local TAG = "[EmpireCrew] "
M.TARGET = 75
M.OPTION = "BanditsNPC.BaseAreaRadius"

local function mpClient()
    local c = false
    pcall(function() c = isClient() and true or false end)
    return c
end

-- the most the crew mod accepts (its own constant when loaded, else 75)
local function ceiling()
    local n = M.TARGET
    pcall(function()
        local SR = BanditsNPC and BanditsNPC.SiteRules
        if SR and tonumber(SR.RADIUS_MAX) then n = math.min(n, tonumber(SR.RADIUS_MAX)) end
    end)
    return n
end

-- write the saved sandbox option; returns how ("setValue", "parse") or nil
local function saveOption(target)
    local opt = nil
    pcall(function() opt = getSandboxOptions():getOptionByName(M.OPTION) end)
    if not opt then return nil end
    local ok = pcall(function() opt:setValue(target) end)
    if ok then
        local now = nil
        pcall(function() now = tonumber(opt:getValue()) end)
        if now == target then return "setValue" end
    end
    ok = pcall(function() opt:asConfigOption():parse(tostring(target)) end)
    if ok then
        local now = nil
        pcall(function() now = tonumber(opt:getValue()) end)
        if now == target then return "parse" end
    end
    return nil
end

-- Raise the crew's base area limit. Returns the new limit, or nil when nothing changed.
function M.apply()
    if mpClient() then return nil end
    local sv = SandboxVars and SandboxVars.BanditsNPC
    if type(sv) ~= "table" then return nil end              -- the crew mod is not in this game
    local cur = tonumber(sv.BaseAreaRadius) or 45
    local target = ceiling()
    if cur >= target then return nil end
    sv.BaseAreaRadius = target
    local how = saveOption(target)
    print(TAG .. "crew base area limit raised from " .. cur .. " to " .. target .. " tiles around the beacon"
        .. (how and (" (saved with the game, " .. how .. ")") or " (this session only: the saved option did not take it)"))
    return target
end

pcall(M.apply)
Events.OnGameStart.Add(function() pcall(M.apply) end)   -- after the save's sandbox options are loaded
