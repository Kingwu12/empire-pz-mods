-- Mock regression for 86_CrewLivestockGovernor.lua (2 Dec 2026): bounded hourly work, capacity targets, poultry
-- replacement hysteresis, NPC Crew's safe slaughter-rule door, manual-choice ownership and shared-pen protection.
-- Run: NODE_PATH=$HOME/node_modules node tests/chores/runner.js \
--   EmpireQoL/42/media/lua/client/86_CrewLivestockGovernor.lua tests/chores/crewlivestock_test.lua
local realprint = print
local n, fails = 0, 0
local function expect(name, yes)
  n = n + 1
  if yes then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name) end
end

local handlers = {}
Events = setmetatable({}, {__index = function(t, k)
  local e = {Add = function(f) handlers[k] = handlers[k] or {}; handlers[k][#handlers[k] + 1] = f end}
  rawset(t, k, e); return e
end})
local function fire(k) for _, f in ipairs(handlers[k] or {}) do f() end end
local function nh(k) return #(handlers[k] or {}) end
function isClient() return false end
local hour = 100
function getGameTime() return {getWorldAgeHours = function() return hour end} end
local md = {}
ModData = {getOrCreate = function(k) md[k] = md[k] or {}; return md[k] end}
EmpireCrewHandsOff = {isAuto = function() return true end}

local function list(t) return {size = function() return #t end, get = function(_, i) return t[i + 1] end} end
local SK1, SK2 = "100,100,0", "160,100,0"
local site1, site2 = {x = 100, y = 100, z = 0}, {x = 160, y = 100, z = 0}
local sites, groupsBy, raws, siteDefaults, herds, troughRoles
local calls, herdCalls, live, keeperN
local function zone(area, hutchSlots)
  local master = {getMaxAnimals = function() return hutchSlots or 0 end}
  local hutch = {getHutch = function() return master end}
  return {
    getFullZoneSize = function() return area end,
    getHutchsConnected = function() return list((hutchSlots or 0) > 0 and {hutch} or {}) end,
  }
end
local function group(lead, area, hutchSlots, herd, roles)
  local z = zone(area, hutchSlots)
  local g = {lead = tostring(lead), keys = {tostring(lead)}, zones = {z}, leadZone = z, loaded = true, anyLoaded = true,
    name = "Pen " .. tostring(lead), troughs = {}}
  for i, r in ipairs(roles or {}) do local key = tostring(lead) .. "," .. i .. ",0"; g.troughs[i] = {key = key}; troughRoles[key] = r end
  herds[tostring(lead)] = herd
  return g
end
local function raw(sk, lead)
  raws[sk] = raws[sk] or {}
  raws[sk][tostring(lead)] = raws[sk][tostring(lead)] or {}
  return raws[sk][tostring(lead)]
end
local function reset()
  sites, groupsBy, raws, siteDefaults, herds, troughRoles = {[SK1] = site1}, {}, {}, {}, {}, {}
  calls, herdCalls, live, keeperN, md, hour = {}, 0, true, 1, {}, 100
  EmpireCrewLivestock.resetSession()
end

local Lv = {}
function Lv.ZonesOfSite(s) return groupsBy[(s.x == 100) and SK1 or SK2] or {} end
function Lv.HerdOf(g) herdCalls = herdCalls + 1; return herds[tostring(g.lead)] end
function Lv.TroughsOf(g) return g.troughs, nil end
function Lv.TroughRole(_, _, key) return troughRoles[key] end
function Lv.KeepersOf() local out = {}; for i = 1, keeperN do out[i] = {name = "Keeper " .. i} end; return out end
function Lv.ZoneRec(sk, lead) return raw(sk, lead) end
function Lv.SiteRec(sk) return {def = siteDefaults[sk] or {}} end
function Lv.Rule(sk, lead, field)
  local r = raw(sk, lead)
  if r[field] ~= nil then return r[field] end
  if siteDefaults[sk] and siteDefaults[sk][field] ~= nil then return siteDefaults[sk][field] end
  if field == "keepFert" then return true end
  if field == "kill" then return false end
  return nil
end
function Lv.SetRule(sk, lead, field, value, key)
  calls[#calls + 1] = {field = field, value = value, key = key, lead = tostring(lead)}
  local r = raw(sk, lead)
  if key then r[field] = r[field] or {}; r[field][key] = value else r[field] = value end
  if field == "kill" and value == true then r.killSig = tostring(lead) end
  return true, "ok"
end
function Lv.KillRules(sk, lead)
  local r = raw(sk, lead)
  return {on = r.kill == true, state = (r.kill == true) and "on" or "off", age = tonumber(r.killAge) or 99,
    day = tonumber(r.killDay) or 2, max = r.killMax or {}, males = r.killMales or {}, keep = r.killKeep or {}}
end
function Lv.KillCount(rules, which, grp)
  local map, d = rules[which], (which == "max") and 0 or 1
  return (type(map) == "table" and tonumber(map[grp])) or d
end
function Lv.KillLive() return live end
function Lv.SlaughterActive(rules) return live and rules.state == "on" end

local R = {
  Sites = function() return sites end,
  MySites = function() local out = {}; for _, s in pairs(sites) do out[#out + 1] = s end; return out end,
  KeyFor = function(x, y) return tostring(x) .. "," .. tostring(y) .. ",0" end,
}
BanditsNPC = {Livestock = Lv, BeaconRegistry = R}

assert(load(SRC, "86_CrewLivestockGovernor"))()
local M = EmpireCrewLivestock

expect("loads one hourly scheduler and no per-frame scheduler", nh("EveryHours") == 1 and nh("OnTick") == 0
  and nh("OnPlayerUpdate") == 0 and nh("OnRenderTick") == 0)
expect("three chicken houses remain performance-bounded at 24 adults", M.target("chicken", 300, 60, 3, 1) == 24)
expect("large stock uses its own space and trough capacity", M.target("cow", 300, 0, 2, 1) == 6)
expect("unsupported animals are never governed", M.target("deer", 1000, 0, 5, 1) == nil)
expect("fertile eggs stop at 80 percent and restart only below 60 percent", M.fertileWanted(20, 16, 0, true) == false
  and M.fertileWanted(20, 13, 0, false) == false and M.fertileWanted(20, 12, 0, false) == true)

-- Full chicken loop: one male retained, adult ceiling, fertile eggs collected, main switch last.
reset()
groupsBy[SK1] = {group("7", 300, 60, {n = 21, order = {"chicken"}, groups = {
  chicken = {f = 18, m = 2, b = 1, n = 21, tended = true}}}, {"w", "w", "w", "f", "f", "f"})}
local changed = M.auto(true)
local r7 = raw(SK1, "7")
expect("governor writes through NPC Crew and activates a 24-adult/one-male rule", changed > 0 and r7.kill == true
  and r7.killMax.chicken == 24 and (r7.killMales == nil or (r7.killMales.chicken or 1) == 1)
  and (r7.killKeep == nil or (r7.killKeep.chicken or 1) == 1))
expect("a stocked poultry herd collects fertile eggs", r7.keepFert == false)
expect("main slaughter switch is the final rule write", calls[#calls].field == "kill")
expect("status explains target, young stock, breeder and daily correction", M.statusFor(SK1, "7").state == "active"
  and M.statusFor(SK1, "7").text:find("chickens 20/24 + 1 young", 1, true)
  and M.statusFor(SK1, "7").text:find("keeps 1 breeding male", 1, true))
local scans, writes = herdCalls, #calls
M.statusFor(SK1, "7"); M.statusFor(SK1, "7")
expect("UI status is saved data and never scans animals", herdCalls == scans)
M.auto(true)
expect("stable rules produce no repeat writes", #calls == writes)

-- Player changes one governed count: whole adult policy becomes manual and is not fought.
r7.killMax.chicken = 20
local before = #calls
M.auto(true)
expect("a player rule change is detected and never overwritten", r7.killMax.chicken == 20 and #calls == before
  and M.statusFor(SK1, "7").state == "manual")

-- A pre-existing player choice is never adopted or overwritten.
reset()
groupsBy[SK1] = {group("8", 200, 20, {n = 8, order = {"chicken"}, groups = {
  chicken = {f = 7, m = 1, b = 0, n = 8, tended = true}}}, {"w", "f"})}
raw(SK1, "8").kill = false
raw(SK1, "8").killMax = {chicken = 8}
M.auto(true)
local killWrites = 0
for _, c in ipairs(calls) do if c.field:sub(1, 4) == "kill" then killWrites = killWrites + 1 end end
expect("pre-existing slaughter rules stay entirely manual", killWrites == 0 and M.statusFor(SK1, "8").state == "manual")

-- A default chosen for the whole base is a player choice too; a pen inheriting it must not be claimed as auto-owned.
reset()
siteDefaults[SK1] = {keepFert = false}
groupsBy[SK1] = {group("81", 200, 20, {n = 4, order = {"chicken"}, groups = {
  chicken = {f = 3, m = 1, b = 0, n = 4, tended = true}}}, {"w", "f"})}
M.auto(true)
local fertWrites = 0
for _, c in ipairs(calls) do if c.field == "keepFert" then fertWrites = fertWrites + 1 end end
expect("a base-wide fertile-egg choice is inherited and never overwritten", fertWrites == 0 and raw(SK1, "81").keepFert == nil)

-- Before slaughter is live, the cheap egg valve still prevents a hatch explosion; no kill rule is written.
reset(); live = false
groupsBy[SK1] = {group("9", 200, 20, {n = 18, order = {"chicken"}, groups = {
  chicken = {f = 15, m = 1, b = 2, n = 18, tended = true}}}, {"w", "f"})}
M.auto(true)
killWrites = 0
for _, c in ipairs(calls) do if c.field:sub(1, 4) == "kill" then killWrites = killWrites + 1 end end
expect("training stage controls fertile eggs but never bypasses locked slaughter", raw(SK1, "9").keepFert == false
  and killWrites == 0 and M.statusFor(SK1, "9").state == "training")

-- Missing feed role is a capacity blocker and stops hatching rather than guessing a herd size.
reset()
groupsBy[SK1] = {group("10", 200, 20, {n = 6, order = {"chicken"}, groups = {
  chicken = {f = 5, m = 1, b = 0, n = 6, tended = true}}}, {"w", "w"})}
M.auto(true)
expect("no feed trough means no adult rule and no new fertile eggs", raw(SK1, "10").kill ~= true
  and raw(SK1, "10").keepFert == false and M.statusFor(SK1, "10").state == "blocked")

-- Same zone in two crew-base radii: no herd scan and no write.
reset()
sites[SK2] = site2
local shared = group("11", 300, 60, {n = 10, order = {"chicken"}, groups = {
  chicken = {f = 9, m = 1, b = 0, n = 10, tended = true}}}, {"w", "f"})
groupsBy[SK1], groupsBy[SK2] = {shared}, {shared}
M.auto(true)
expect("a shared pen stays manual without even scanning its herd", herdCalls == 0 and #calls == 0
  and M.statusFor(SK1, "11").state == "manual")

-- Scheduled path is round-robin and scans at most one fully loaded group per game hour.
reset()
groupsBy[SK1] = {
  group("12", 100, 20, {n = 4, order = {"chicken"}, groups = {chicken = {f = 3, m = 1, b = 0, n = 4, tended = true}}}, {"w", "f"}),
  group("13", 100, 20, {n = 4, order = {"chicken"}, groups = {chicken = {f = 3, m = 1, b = 0, n = 4, tended = true}}}, {"w", "f"}),
}
fire("EveryHours")
expect("one hourly event scans exactly one pen", herdCalls == 1)
hour = hour + 1; fire("EveryHours")
expect("the next hour advances to the next pen, still one scan", herdCalls == 2)

realprint(string.format("%d checks, %d failures", n, fails))
if fails > 0 then error("crew livestock test failed") end
