-- Empire QoL - One solar battery bank can power several map buildings (30 Nov 2026).
-- King: "what's the solar panel thing i build also? and do i need to build one in each three buildings?" Told him: a
--   Plysken Solar Revolution battery bank powers the map building it stands in; another map building can only be added
--   with the mod's setting "Allow connecting map buildings", off in his save. King: "Yes, one bank for all".
--
-- WHAT: turn that setting (SandboxVars.PSR.AllowVanillaConnect) on each time the save loads. Then right-clicking a wall
--   or floor of another building offers the mod's own "Connect this area to the Power Bank", and the mod picks the
--   nearest bank within its search range (20 tiles, 8 floors: PSR_ConnectStructure.SEARCH_R / SEARCH_Z) and bills that
--   building's devices to it. Nothing else in the mod changes.
-- WHY it is safe here: the mod keeps it off by default only because on a public server anyone could connect a
--   neighbour's house and switch their appliances off from the Solar Computer. Single player has no neighbours.
-- The mod reads the setting each time it is used (PSRUI.lua at the right-click, ConnectStructure.lua when the action
--   completes), never when its files load, so setting it at world load holds for the session. The game only rebuilds
--   SandboxVars when it loads the save's sandbox file, which is before these events.
-- Single player only: on a server the server decides, and this client could not change that.
-- UNVERIFIED in game: that "Connect this area to the Power Bank" shows on a map building and powers it.

EmpireSolarConnect = EmpireSolarConnect or {}
local M = EmpireSolarConnect

local said = false

-- Returns true when the solar mod's setting is now on.
function M.apply()
    if isClient and isClient() then return false end
    local sv = SandboxVars and SandboxVars.PSR
    if type(sv) ~= "table" then return false end -- the solar mod is not in this game
    local was = sv.AllowVanillaConnect
    sv.AllowVanillaConnect = true
    if not said then
        said = true
        print("[EmpireSolar] map buildings can join a battery bank (Connect this area to the Power Bank); save had "
            .. tostring(was))
    end
    return true
end

if Events then
    if Events.OnInitGlobalModData then Events.OnInitGlobalModData.Add(M.apply) end
    if Events.OnGameStart then Events.OnGameStart.Add(M.apply) end
end
