-- Mock test for 58_CrewBaseArea.lua (30 Nov 2026): the crew's base area limit goes to the crew mod's maximum (75).
-- SR.Radius below is a faithful copy of NPC Crew's shared/BanditsNPCSiteRules.lua (v3.12.34), the function the crew mod's
-- base-area check reads live.
-- Run: node tests/chores/runner.js EmpireQoL/42/media/lua/client/58_CrewBaseArea.lua tests/chores/crewarea_test.lua
local handlers = {}
Events = setmetatable({}, {__index = function(t, name)
  local e = {Add = function(f) handlers[name] = handlers[name] or {}; table.insert(handlers[name], f) end,
             Remove = function() end}
  rawset(t, name, e); return e end})
local function fire(name, ...) for _, h in ipairs({table.unpack(handlers[name] or {})}) do h(...) end end

local lines = {}
local realprint = print
function print(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end; lines[#lines + 1] = table.concat(t, " ") end
local function logged(pat) local n = 0; for _, l in ipairs(lines) do if l:find(pat, 1, true) then n = n + 1 end end; return n end

-- the crew mod's own limit function (copy)
BanditsNPC = {SiteRules = {RADIUS_MIN = 45, RADIUS_MAX = 75}}
local SR = BanditsNPC.SiteRules
function SR.Radius()
  local sv = SandboxVars and SandboxVars.BanditsNPC
  local n = sv and tonumber(sv.BaseAreaRadius)
  if n == nil then return SR.RADIUS_MIN end
  n = math.floor(n)
  if n < SR.RADIUS_MIN then n = SR.RADIUS_MIN end
  if n > SR.RADIUS_MAX then n = SR.RADIUS_MAX end
  return n
end

local mp = false
function isClient() return mp end
local opt, setValueWorks
local function mkOpt(v)
  opt = {v = v, sets = 0}
  function opt:getValue() return self.v end
  function opt:setValue(n) self.sets = self.sets + 1; if setValueWorks then self.v = n else error("no int") end end
  function opt:asConfigOption() local o = self; return {parse = function(_, s) o.v = tonumber(s) end} end
end
function getSandboxOptions()
  return {getOptionByName = function(_, name) if name == "BanditsNPC.BaseAreaRadius" then return opt end end}
end

-- King's save: BaseAreaRadius 45 (console: "BaseAreaRadius 45")
SandboxVars = {BanditsNPC = {BaseAreaRadius = 45}}
setValueWorks = true; mkOpt(45)
assert(load(SRC, "crewarea"))()
local M = EmpireCrewArea
local n, fails = 0, 0
local function expect(name, c) n = n + 1; if c then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name) end end

expect("on load: the crew limit is 75", SandboxVars.BanditsNPC.BaseAreaRadius == 75 and SR.Radius() == 75)
expect("saved with the game", opt.v == 75)
expect("console says so", logged("crew base area limit raised from 45 to 75 tiles around the beacon (saved with the game, setValue)") == 1)
expect("King's Empire base (49 east of the beacon) now fits", 49 <= SR.Radius())
fire("OnGameStart")
expect("game start again: nothing more to do, one line", logged("[EmpireCrew]") == 1 and opt.sets == 1)

-- the save's sandbox options are loaded after our file: game start raises it then
lines = {}
SandboxVars = {BanditsNPC = {BaseAreaRadius = 45}}; mkOpt(45)
fire("OnGameStart")
expect("game start raises a freshly loaded 45", SandboxVars.BanditsNPC.BaseAreaRadius == 75 and opt.v == 75)

-- setValue refused: parse writes the option
lines = {}
SandboxVars = {BanditsNPC = {BaseAreaRadius = 50}}; setValueWorks = false; mkOpt(50)
expect("apply returns the new limit", M.apply() == 75)
expect("parse fallback saves it", opt.v == 75 and logged("(saved with the game, parse)") == 1)

-- the saved option missing: this session only, and it says so
lines = {}
SandboxVars = {BanditsNPC = {BaseAreaRadius = 45}}; opt = nil
M.apply()
expect("no saved option: SandboxVars still 75", SandboxVars.BanditsNPC.BaseAreaRadius == 75 and logged("this session only") == 1)

-- never lowers, never goes past the crew mod's own maximum
setValueWorks = true
SandboxVars = {BanditsNPC = {BaseAreaRadius = 75}}; mkOpt(75)
expect("already 75: untouched", M.apply() == nil and opt.sets == 0)
SR.RADIUS_MAX = 60
SandboxVars = {BanditsNPC = {BaseAreaRadius = 45}}; mkOpt(45)
M.apply()
expect("a crew mod with a lower maximum gets its maximum", SandboxVars.BanditsNPC.BaseAreaRadius == 60)
SR.RADIUS_MAX = 75

-- not ours to change: a multiplayer client, a game without the crew mod
mp = true
SandboxVars = {BanditsNPC = {BaseAreaRadius = 45}}; mkOpt(45)
expect("MP client: the server's options rule", M.apply() == nil and SandboxVars.BanditsNPC.BaseAreaRadius == 45 and opt.sets == 0)
mp = false
SandboxVars = {}
expect("no crew mod: nothing", M.apply() == nil)
SandboxVars = {BanditsNPC = {}}; mkOpt(45)
expect("missing value counts as the default 45 and is raised", M.apply() == 75 and SandboxVars.BanditsNPC.BaseAreaRadius == 75)

realprint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then os.exit(1) end
