-- Mock test for 77_HouseRules.lua: values that break King's no-respawn / no-new-zombies rules are fixed and
-- saved once; values already fine are not rewritten; a missing mod option is skipped; an MP client does nothing.
-- Generator fuel goes back to normal (King 1 Dec: "Normal fuel use"). The crew cap is raised to 20 and Ammo Maker's
-- Primers turned on for the crew pipelines.
local handlers = {}
Events = setmetatable({}, {__index = function(t, name)
  local e = {Add = function(f) handlers[name] = handlers[name] or {}; table.insert(handlers[name], f) end}
  rawset(t, name, e); return e end})
local function fire(name, ...) for _, h in ipairs(handlers[name] or {}) do h(...) end end
local lines = {}
local realPrint = print
print = function(s) lines[#lines + 1] = tostring(s) end
local MP = false
function isClient() return MP end
local VALS, sets, lua, failSet
local function reset(v) VALS = v; sets = {}; lua = 0; failSet = false; lines = {} end
function getSandboxOptions() return {
  getOptionByName = function(_, n) if VALS[n] == nil then error("no option " .. n) end
    return {getValue = function() return VALS[n] end, setValue = function(_, v) if failSet then error("boom") end VALS[n] = v end} end,
  set = function(_, n, v) if failSet then error("boom") end sets[#sets + 1] = n .. "=" .. tostring(v) end,
  toLua = function() lua = lua + 1 end} end
local f = assert(load(SRC, "houserules")); f()
local n, fails = 0, 0
local function expect(name, c) n = n + 1; if c then realPrint("PASS " .. name) else fails = fails + 1; realPrint("FAIL " .. name) end end
local function has(s) for _, l in ipairs(lines) do if l:find(s, 1, true) then return true end end return false end

-- the live save from 1 Dec: peak 1.5, migrate on, redistribute 12, ReactiveSE scenes on
local function broken() return {
  ["ZombieConfig.ZombieRespawn"] = 4, ["ZombieConfig.RespawnHours"] = 0, ["ZombieConfig.RespawnUnseenHours"] = 0,
  ["ZombieConfig.RespawnMultiplier"] = 0, ["ZombieConfig.ZombieMigrate"] = true, ["ZombieConfig.RedistributeHours"] = 12,
  ["ZombieConfig.PopulationStartMultiplier"] = 1.0, ["ZombieConfig.PopulationPeakMultiplier"] = 1.5,
  ["ReactiveSEScenes.EnableZombieScene"] = true, ["ReactiveSEScenes.EnableScreamScene"] = true,
  ["ReactiveSEScenes.ScreamZombieCount"] = 3, ["ReactiveSEScenes.EnableGunfightScene"] = true,
  ["MilitaryDrop.MinZombies"] = 2, ["MilitaryDrop.MaxZombies"] = 6, ["MetaEvent"] = 3, ["GeneratorFuelConsumption"] = 0.01 } end
reset(broken()); fire("OnGameStart")
expect("migrate off", VALS["ZombieConfig.ZombieMigrate"] == false)
expect("redistribute hours 0", VALS["ZombieConfig.RedistributeHours"] == 0)
expect("peak equals start", VALS["ZombieConfig.PopulationPeakMultiplier"] == 1.0)
expect("reactive zombie and scream scenes off, scream count 0", VALS["ReactiveSEScenes.EnableZombieScene"] == false
  and VALS["ReactiveSEScenes.EnableScreamScene"] == false and VALS["ReactiveSEScenes.ScreamZombieCount"] == 0)
expect("military drop guards 0", VALS["MilitaryDrop.MinZombies"] == 0 and VALS["MilitaryDrop.MaxZombies"] == 0)
expect("gunfight scene and MetaEvent untouched", VALS["ReactiveSEScenes.EnableGunfightScene"] == true
  and VALS["MetaEvent"] == 3)
expect("generator fuel back to normal 1.0", VALS["GeneratorFuelConsumption"] == 1.0 and has("GeneratorFuelConsumption 0.01 -> 1"))
expect("respawn values already fine are not rewritten", #sets == 9 and not has("ZombieRespawn") and not has("RespawnHours"))
expect("saved once with toLua", lua == 1)
expect("one console line per changed value", has("ZombieMigrate true -> false") and has("RedistributeHours 12 -> 0")
  and has("PopulationPeakMultiplier 1.5 -> 1") and has("9 value(s) changed, 0 failed"))
expect("nothing else printed (9 changes + 1 summary)", #lines == 10)

-- second run: all fine, nothing written
local before = #sets
lines = {}; sets = {}; lua = 0; fire("OnGameStart")
expect("second start rewrites nothing and does not call toLua", #sets == 0 and lua == 0 and has("0 value(s) changed"))

-- fuel already normal (or within rounding of it) is not rewritten; a higher value is brought down to normal
v = broken(); v["GeneratorFuelConsumption"] = 1.0
reset(v); fire("OnGameStart")
expect("fuel already 1.0 is not rewritten", not has("GeneratorFuelConsumption") and has("8 value(s) changed"))
v = broken(); v["GeneratorFuelConsumption"] = 3.0
reset(v); fire("OnGameStart")
expect("fuel 3.0 goes to 1.0", VALS["GeneratorFuelConsumption"] == 1.0 and has("GeneratorFuelConsumption 3.0 -> 1"))

-- respawn turned on by someone
local v = broken(); v["ZombieConfig.ZombieRespawn"] = 2; v["ZombieConfig.RespawnHours"] = 72; v["ZombieConfig.RespawnMultiplier"] = 0.1
reset(v); fire("OnGameStart")
expect("respawn switched back to None, hours and multiplier to 0", VALS["ZombieConfig.ZombieRespawn"] == 4
  and VALS["ZombieConfig.RespawnHours"] == 0 and VALS["ZombieConfig.RespawnMultiplier"] == 0)

-- peak below start is left alone
v = broken(); v["ZombieConfig.PopulationPeakMultiplier"] = 0.8
reset(v); fire("OnGameStart")
expect("a peak below the start multiplier is not raised", VALS["ZombieConfig.PopulationPeakMultiplier"] == 0.8)

-- no ReactiveSE / MilitaryDrop mods loaded: skipped without error
v = broken(); v["ReactiveSEScenes.EnableZombieScene"] = nil; v["ReactiveSEScenes.EnableScreamScene"] = nil
v["ReactiveSEScenes.ScreamZombieCount"] = nil; v["MilitaryDrop.MinZombies"] = nil; v["MilitaryDrop.MaxZombies"] = nil
reset(v)
expect("missing mod options do not throw", select(1, pcall(fire, "OnGameStart")) == true)
expect("the core rules still applied", VALS["ZombieConfig.ZombieMigrate"] == false and has("4 value(s) changed"))

-- bare option names (no ZombieConfig prefix) are found too
reset({ZombieMigrate = true, RedistributeHours = 0}); fire("OnGameStart")
expect("bare option names are found", VALS.ZombieMigrate == false)

-- MP client: nothing
MP = true; reset(broken()); fire("OnGameStart")
expect("MP client does nothing", #sets == 0 and lua == 0 and VALS["ZombieConfig.ZombieMigrate"] == true and #lines == 0)
MP = false

-- a throwing set() is caught
reset(broken()); failSet = true
expect("a throwing set is caught", select(1, pcall(fire, "OnGameStart")) == true)
expect("failures are counted, not saved as changes", has("0 value(s) changed, 9 failed") and lua == 0)

-- no sandbox options at all
local keep = getSandboxOptions
getSandboxOptions = function() error("no sandbox") end
expect("no sandbox options: no throw", select(1, pcall(fire, "OnGameStart")) == true)
getSandboxOptions = keep

-- the crew pipelines (1 Dec 2026): crew cap at least 20 (never lowered), Ammo Maker's primers on (from the next load)
v = broken(); v["BanditsNPC.MaxCrewPerPlayer"] = 10; v["ammomakerOptions.Primers"] = false
reset(v); fire("OnGameStart")
expect("crew cap 10 -> 20", VALS["BanditsNPC.MaxCrewPerPlayer"] == 20 and has("BanditsNPC.MaxCrewPerPlayer 10 -> 20"))
expect("primers false -> true, and it says this applies from the next load", VALS["ammomakerOptions.Primers"] == true
  and has("ammomakerOptions.Primers false -> true") and has("next load") and has("11 value(s) changed"))
v = broken(); v["BanditsNPC.MaxCrewPerPlayer"] = 30; v["ammomakerOptions.Primers"] = true
reset(v); fire("OnGameStart")
expect("a crew cap of 30 is never lowered; primers already on are untouched", VALS["BanditsNPC.MaxCrewPerPlayer"] == 30
  and VALS["ammomakerOptions.Primers"] == true and not has("MaxCrewPerPlayer") and not has("Primers") and has("9 value(s) changed"))
v = broken(); v["BanditsNPC.MaxCrewPerPlayer"] = 20
reset(v); fire("OnGameStart")
expect("a cap of exactly 20 is left alone; without Ammo Maker the primers rule is skipped", VALS["BanditsNPC.MaxCrewPerPlayer"] == 20
  and not has("MaxCrewPerPlayer") and not has("next load"))

print = realPrint
realPrint(n .. " checks, " .. fails .. " failed"); if fails > 0 then error("failures") end
