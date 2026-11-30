-- Empire QoL - Fast-forward next to the crew (30 Nov 2026).
-- King: "because the NPC crew are zombies as baseline i can't speed up because it says there are zombies nearby even
--        though it's my crew"
--
-- WHY: every NPC Crew member is an IsoZombie, so the game drops fast-forward to x1 whenever one stands close. NPC Crew's
--   own module (client/BanditsNPCFastForward.lua, BanditsNPC.FastFwd) puts the speed back when the only thing close is
--   your own crew. It is stricter than the game: it refuses whenever anything that is not your crew (a zombie, a
--   stranger) stands within FF.R_THREAT = 10 tiles on your floor or the floor above or below, and then says "Not safe to
--   fast-forward - something is close." The game itself only stops fast-forward for a zombie it can see within 7 tiles
--   on your own floor. So a zombie at the fence 8-10 tiles away, or one in the basement, kept fast-forward off at base.
--
-- WHAT: set NPC Crew's danger box to the game's own: 7 tiles (FF.R_VANILLA), same floor only. Your crew then never costs
--   you fast-forward, and anything that is not your crew within 7 tiles on your floor still stops it, seen or not, so it
--   is never looser than the game without a crew. Everything else in NPC Crew's module stays: a hostile bandit within 30
--   tiles, a stranger who is not in your crew, being in a car or aiming. A smaller value already set is kept.
--
-- NPC Crew reads these two fields each time it looks (scanCore and strangerCore), and sets them only once when it loads,
-- so setting them at game start holds for the whole session. Single player only, like NPC Crew's module.
-- UNVERIFIED in game: that the speed now holds at base with zombies outside the walls.

EmpireCrewFastFwd = EmpireCrewFastFwd or {}
local M = EmpireCrewFastFwd

M.R_THREAT = 7   -- tiles; the game's own largest fast-forward stop radius
M.DZ_THREAT = 0  -- floors apart; the game only looks at your own floor

local said = false

-- Returns true when NPC Crew's module was found and its danger box is now the game's.
function M.apply()
    local FF = BanditsNPC and BanditsNPC.FastFwd
    if type(FF) ~= "table" then return false end
    local r = M.R_THREAT
    if type(FF.R_VANILLA) == "number" and FF.R_VANILLA > 0 then r = FF.R_VANILLA end
    if type(FF.R_THREAT) == "number" and FF.R_THREAT < r then r = FF.R_THREAT end
    local dz = M.DZ_THREAT
    if type(FF.DZ_THREAT) == "number" and FF.DZ_THREAT < dz then dz = FF.DZ_THREAT end
    local before = tostring(FF.R_THREAT) .. " tiles +-" .. tostring(FF.DZ_THREAT) .. " floors"
    FF.R_THREAT, FF.DZ_THREAT = r, dz
    if not said then
        said = true
        print("[EmpireFastFwd] fast-forward next to the crew: stops only for what is not your crew within " .. r
            .. " tiles on your floor (NPC Crew had " .. before .. ")")
    end
    return true
end

M.apply()
if Events and Events.OnGameStart then Events.OnGameStart.Add(M.apply) end
