-- Mock test for 71_SolarMapBuildings.lua (30 Nov 2026): Plysken Solar Revolution's "Allow connecting map buildings"
-- is on after the save loads, single player only, one console line, nothing without the mod.
-- Run: node tests/chores/runner.js EmpireQoL/42/media/lua/client/71_SolarMapBuildings.lua tests/chores/solarconnect_test.lua
local handlers = {}
local lines = {}
local realprint = print
function print(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end; lines[#lines + 1] = table.concat(t, " ") end
local n, fails = 0, 0
local function expect(name, c, info) n = n + 1; if c then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name .. (info and ("  -- " .. info) or "")) end end
local function said() local c = 0; for _, l in ipairs(lines) do if l:find("[EmpireSolar]", 1, true) then c = c + 1 end end return c end
local function reset()
  handlers = {}; lines = {}; EmpireSolarConnect = nil
  local function ev(name) return { Add = function(f) handlers[#handlers + 1] = { name, f } end } end
  Events = { OnInitGlobalModData = ev("init"), OnGameStart = ev("start") }
  isClient = function() return false end
end
local function fire(name) for _, h in ipairs(handlers) do if h[1] == name then h[2]() end end end

-- 1. the save as King has it: the option off
reset(); SandboxVars = { PSR = { AllowVanillaConnect = false, PanelConnectRange = 20 } }
assert(load(SRC, "solar"))()
expect("nothing at file load (the save's sandbox is not there yet)", SandboxVars.PSR.AllowVanillaConnect == false and said() == 0)
fire("init")
expect("world load turns it on", SandboxVars.PSR.AllowVanillaConnect == true)
expect("the mod's other settings untouched", SandboxVars.PSR.PanelConnectRange == 20)
expect("one console line saying what the save had", said() == 1 and lines[#lines]:find("save had false", 1, true) ~= nil, lines[#lines])

-- 2. the game rebuilds SandboxVars between the two events: game start puts it back, no second line
SandboxVars = { PSR = { AllowVanillaConnect = false } }
fire("start")
expect("game start sets it again after a rebuild, quietly", SandboxVars.PSR.AllowVanillaConnect == true and said() == 1)

-- 3. on a server's client: left alone
reset(); isClient = function() return true end; SandboxVars = { PSR = { AllowVanillaConnect = false } }
assert(load(SRC, "solar"))()
fire("init"); fire("start")
expect("multiplayer client: the server's setting is left alone", SandboxVars.PSR.AllowVanillaConnect == false and said() == 0)

-- 4. no solar mod, and no SandboxVars at all
reset(); SandboxVars = {}
assert(load(SRC, "solar"))()
local ok = pcall(function() fire("init"); fire("start") end)
expect("no solar mod: quiet, no table made", ok and SandboxVars.PSR == nil and said() == 0)
reset(); SandboxVars = nil
assert(load(SRC, "solar"))()
ok = pcall(function() fire("init") end)
expect("no SandboxVars: quiet", ok and EmpireSolarConnect.apply() == false)

-- 5. no Events table and no isClient: loads, apply still works
reset(); Events = nil; isClient = nil; SandboxVars = { PSR = {} }
ok = pcall(function() assert(load(SRC, "solar"))() end)
expect("no Events and no isClient: loads, apply turns it on", ok and EmpireSolarConnect.apply() == true and SandboxVars.PSR.AllowVanillaConnect == true)

realprint(n .. " checks, " .. fails .. " failed")
if fails > 0 then error("solarconnect: " .. fails .. " failed") end
