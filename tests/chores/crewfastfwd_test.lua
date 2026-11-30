-- Mock test for 68_CrewFastForward.lua (30 Nov 2026): NPC Crew's fast-forward danger box becomes the game's own
-- (7 tiles, same floor), whichever mod loads first; a smaller value is kept; no NPC Crew, no error.
-- Run: node tests/chores/runner.js EmpireQoL/42/media/lua/client/68_CrewFastForward.lua tests/chores/crewfastfwd_test.lua
local handlers = {}
local function reset()
  handlers = {}
  Events = { OnGameStart = { Add = function(f) handlers[#handlers + 1] = f end } }
end
local lines = {}
local realprint = print
function print(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end; lines[#lines + 1] = table.concat(t, " ") end
local n, fails = 0, 0
local function expect(name, c, info) n = n + 1; if c then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name .. (info and ("  -- " .. info) or "")) end end
local function start() for _, h in ipairs(handlers) do h() end end
local function said() local c = 0; for _, l in ipairs(lines) do if l:find("[EmpireFastFwd]", 1, true) then c = c + 1 end end return c end
local function npcCrew() return { R_PRE = 15, R_THREAT = 10, DZ_THREAT = 1, R_CREW = 7.5, R_VANILLA = 7 } end

-- 1. NPC Crew loaded first: set at once, one console line
reset(); lines = {}; EmpireCrewFastFwd = nil
BanditsNPC = { FastFwd = npcCrew() }
assert(load(SRC, "crewfastfwd"))()
local FF = BanditsNPC.FastFwd
expect("NPC Crew first: danger box is the game's (7 tiles, same floor) right away", FF.R_THREAT == 7 and FF.DZ_THREAT == 0,
  tostring(FF.R_THREAT) .. "/" .. tostring(FF.DZ_THREAT))
expect("the rest of NPC Crew's settings are untouched", FF.R_PRE == 15 and FF.R_CREW == 7.5 and FF.R_VANILLA == 7)
expect("one console line names the old and new box", said() == 1 and lines[#lines]:find("within 7 tiles", 1, true) ~= nil
  and lines[#lines]:find("NPC Crew had 10 tiles +-1 floors", 1, true) ~= nil, lines[#lines])
start()
expect("game start applies again without a second line", FF.R_THREAT == 7 and said() == 1)

-- 2. our file loads before NPC Crew: nothing to set yet, game start does it
reset(); lines = {}; EmpireCrewFastFwd = nil; BanditsNPC = nil
assert(load(SRC, "crewfastfwd"))()
expect("NPC Crew not loaded yet: no error, no line", said() == 0)
BanditsNPC = { FastFwd = npcCrew() }
start()
expect("NPC Crew after us: game start sets the game's box", BanditsNPC.FastFwd.R_THREAT == 7 and BanditsNPC.FastFwd.DZ_THREAT == 0 and said() == 1)

-- 3. a smaller box (a later NPC Crew, or set by hand) is kept
reset(); lines = {}; EmpireCrewFastFwd = nil
BanditsNPC = { FastFwd = { R_THREAT = 5, DZ_THREAT = 0, R_VANILLA = 7 } }
assert(load(SRC, "crewfastfwd"))()
expect("a smaller danger radius is kept", BanditsNPC.FastFwd.R_THREAT == 5 and BanditsNPC.FastFwd.DZ_THREAT == 0)

-- 4. an NPC Crew without R_VANILLA: our 7
reset(); lines = {}; EmpireCrewFastFwd = nil
BanditsNPC = { FastFwd = { R_THREAT = 10, DZ_THREAT = 1 } }
assert(load(SRC, "crewfastfwd"))()
expect("no R_VANILLA field: 7 tiles, same floor", BanditsNPC.FastFwd.R_THREAT == 7 and BanditsNPC.FastFwd.DZ_THREAT == 0)

-- 5. no NPC Crew at all, and no Events table
reset(); lines = {}; EmpireCrewFastFwd = nil; BanditsNPC = nil; Events = nil
local ok = pcall(function() assert(load(SRC, "crewfastfwd"))() end)
expect("no NPC Crew and no Events: loads quietly", ok and said() == 0 and EmpireCrewFastFwd.apply() == false)

realprint(n .. " checks, " .. fails .. " failed")
if fails > 0 then error("crewfastfwd: " .. fails .. " failed") end
