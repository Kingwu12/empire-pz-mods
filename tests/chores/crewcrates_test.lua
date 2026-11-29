-- Mock test for EmpireSortAll_Config.lua section 5 (29 Nov 2026): the sorter and the base index leave NPC Crew job crates
-- alone (order, ingredient/supply, manure, "Never touch"), and only those. Intake, fish, yield and category crates stay
-- normal storage. NPC Crew data is the shape of its saved ModData (BanditsNPC.BeaconRegistry.Sites() -> site.storage) and
-- its live brain cache (BanditZombie.CacheLightB); St.AddressOf / St.ImplicitSupplyKey are stand-ins with NPC Crew's
-- signatures. Container calls are the verified ItemContainer / IsoObject / IsoGridSquare ones.
-- Run: node tests/chores/runner.js EmpireSortAll/42/media/lua/client/EmpireSortAll_Config.lua tests/chores/crewcrates_test.lua
local NOW = 0
function getTimestampMs() return NOW end
local lines = {}
local realprint = print
function print(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end; lines[#lines + 1] = table.concat(t, " ") end
local n, fails = 0, 0
local function expect(name, c) n = n + 1; if c then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name) end end
local function crewLines() local k = 0; for _, l in ipairs(lines) do if l:find("job crates left alone", 1, true) then k = k + 1 end end; return k end

-- a world container at x,y,z; idx = its ordinal among the tile's crates (what NPC Crew's St.EachContainer counts)
local function cont(ctype, x, y, z, idx, md)
  local sq = {getX = function() return x end, getY = function() return y end, getZ = function() return z end}
  local obj = {getSquare = function() return sq end, getModData = function() return md or {} end}
  return {x = x, y = y, z = z, idx = idx or 1, ctype = ctype,
    getType = function() return ctype end, getAcceptItemFunction = function() return nil end,
    getParent = function() return obj end}
end

assert(load(SRC, "EmpireSortAll_Config"))()
local C = EmpireSortConfig
local excl = C.isExcludedContainer

-- 1. NPC Crew not installed: nothing changes, nothing printed
local plain = cont("crate", 10, 10, 0, 1)
expect("1 no NPC Crew: a crate is sorted as before", excl(plain) == false and C.crewRoleOf(plain) == nil)
expect("1 no NPC Crew: the power box is still skipped", excl(cont("solarbox", 1, 1, 0)) == true)
expect("1 no NPC Crew: a production node is still skipped", excl(cont("crate", 2, 2, 0, 1, {EmpireProd = {recipe = "x"}})) == true)
expect("1 no NPC Crew: nothing printed about crew crates", crewLines() == 0)

-- 2. NPC Crew loaded but its registry API missing: quiet no-op
BanditsNPC = {}
expect("2 API missing: nothing excluded, no error", excl(plain) == false)
BanditsNPC = {BeaconRegistry = {}}
C.crewClaimsChanged()
expect("2 Sites() missing: nothing excluded, no error", excl(plain) == false and crewLines() == 0)

-- 3. a crew base with every kind of crate
local sitesCalls, addrCalls, implicitArgs = 0, 0, nil
local SITES = {
  ["100,100,0"] = {x = 100, y = 100, z = 0, storage = {
    orders = {["10:10:0:1"] = {{t = "Base.Plank", q = 10}}},
    manual = {["11:10:0:1"] = false, ["12:10:0:1"] = "food", ["20:20:0:2"] = false, ["-5:3:0:1"] = false},
    intake = "13:10:0:1", intakes = {["13:11:0:1"] = true},
    fishCrate = "14:10:0:1", yieldCrate = "15:10:0:1", dungCrate = "16:10:0:1"}},
  ["900,900,0"] = {x = 900, y = 900, z = 0},   -- a beacon with no storage yet
}
BanditsNPC = {
  BeaconRegistry = {Sites = function() sitesCalls = sitesCalls + 1; return SITES end},
  Storage = {
    AddressOf = function(c) addrCalls = addrCalls + 1; return {x = c.x, y = c.y, z = c.z, idx = c.idx} end,
    ImplicitSupplyKey = function(b, roles)
      implicitArgs = roles
      if type(b.prodCrate) == "string" then return nil end
      local k = b.benchKey
      if k and roles[k] then return nil end   -- never over a fish / yield / manure crate (NPC Crew's rule)
      return k
    end,
  },
}
BanditZombie = {CacheLightB = {
  [1] = {brain = {fullname = "Cook", prodCrate = "17:10:0:1"}},
  [2] = {brain = {fullname = "Smith", benchKey = "18:10:0:1"}},
  [3] = {brain = {fullname = "Farmer", benchKey = "16:10:0:1"}},   -- bench box is the manure crate: stays manure
  [4] = {brain = {fullname = "Guard"}},
}}
C.crewClaimsChanged()
local order, never, food = cont("crate", 10, 10, 0, 1), cont("crate", 11, 10, 0, 1), cont("crate", 12, 10, 0, 1)
expect("3 delivery/order crate is left alone", excl(order) == true and C.crewRoleOf(order) == "order")
expect("3 'Never touch' crate is left alone", excl(never) == true and C.crewRoleOf(never) == "never")
expect("3 a crew category bin (manual food) is still sorted", excl(food) == false)
expect("3 intake crate is still sorted", excl(cont("crate", 13, 10, 0, 1)) == false)
expect("3 extra intake crate is still sorted", excl(cont("crate", 13, 11, 0, 1)) == false)
expect("3 fish crate is still sorted", excl(cont("crate", 14, 10, 0, 1)) == false)
expect("3 yield crate is still sorted", excl(cont("crate", 15, 10, 0, 1)) == false)
local dung = cont("crate", 16, 10, 0, 1)
expect("3 manure crate is left alone", excl(dung) == true and C.crewRoleOf(dung) == "dung")
local supply = cont("crate", 17, 10, 0, 1)
expect("3 a crafter's ingredient crate (prodCrate) is left alone", excl(supply) == true and C.crewRoleOf(supply) == "supply")
local bench = cont("crate", 18, 10, 0, 1)
expect("3 the bench box a crafter works from (no prodCrate yet) is left alone", excl(bench) == true and C.crewRoleOf(bench) == "supply")
expect("3 ImplicitSupplyKey is asked with the fish/yield/manure keys", type(implicitArgs) == "table"
  and implicitArgs["14:10:0:1"] == "fish" and implicitArgs["15:10:0:1"] == "yield" and implicitArgs["16:10:0:1"] == "dung")
expect("3 a manure crate that is also a bench box stays manure", C.crewRoleOf(dung) == "dung")
local fridge, freezer = cont("fridge", 20, 20, 0, 1), cont("fridge", 20, 20, 0, 2)
expect("3 same tile: the fridge (crate 1) is sorted, the 'Never touch' freezer (crate 2) is not", excl(fridge) == false and excl(freezer) == true)
expect("3 negative coordinates parse", excl(cont("crate", -5, 3, 0, 1)) == true)
expect("3 another floor of a claimed tile is sorted", excl(cont("crate", 10, 10, 1, 1)) == false)
expect("3 an unclaimed crate is sorted", excl(cont("crate", 50, 50, 0, 1)) == false)
local noSq = {getType = function() return "crate" end, getAcceptItemFunction = function() return nil end,
  getParent = function() return {getModData = function() return {} end, getSquare = function() return nil end} end}
expect("3 a container with no square (a bag) is sorted", excl(noSq) == false)
expect("3 one console line with the counts", crewLines() == 1
  and lines[#lines]:find("left alone: 7 (order 1, supply 2, manure 1, never touch 3)", 1, true) ~= nil)

-- 4. performance: one read per 10 s, AddressOf only on claimed tiles
sitesCalls, addrCalls = 0, 0
for i = 1, 500 do excl(cont("crate", 1000 + i, 5, 0, 1)) end
expect("4 500 unclaimed containers: no re-read inside 10 s, no AddressOf", sitesCalls == 0 and addrCalls == 0)
excl(order)
expect("4 a claimed tile asks AddressOf once", addrCalls == 1)
SITES["100,100,0"].storage.orders["30:30:0:1"] = {}
local late = cont("crate", 30, 30, 0, 1)
NOW = 9999
expect("4 a new order crate shows within the 10 s window only after it", excl(late) == false and sitesCalls == 0)
NOW = 10000
expect("4 ... and is left alone after 10 s", excl(late) == true and sitesCalls == 1)
SITES["100,100,0"].storage.orders["30:30:0:1"] = nil
C.crewClaimsChanged()
expect("4 crewClaimsChanged re-reads at once", excl(late) == false and sitesCalls == 2)
local before = crewLines()
C.crewClaimsChanged(); excl(plain)
expect("4 the same counts again print nothing new", crewLines() == before)

-- 5. bad NPC Crew data / API pieces missing: quiet, no rebuild storm
BanditsNPC.BeaconRegistry.Sites = function() sitesCalls = sitesCalls + 1; error("bad save") end
C.crewClaimsChanged()
sitesCalls = 0
local ok = pcall(function() for i = 1, 50 do excl(order) end end)
expect("5 a throwing registry never breaks the sort", ok and excl(order) == false)
expect("5 ... and is retried once per 10 s, not per container", sitesCalls == 1)
BanditsNPC.BeaconRegistry.Sites = function() return SITES end
BanditsNPC.Storage.AddressOf = nil
C.crewClaimsChanged()
expect("5 St.AddressOf missing: nothing excluded, no error", excl(order) == false)
BanditsNPC.Storage.AddressOf = function(c) return {x = c.x, y = c.y, z = c.z, idx = c.idx} end
BanditsNPC.Storage.ImplicitSupplyKey = nil
BanditZombie = nil
C.crewClaimsChanged()
expect("5 no brain cache / no ImplicitSupplyKey: orders still skipped, supply quietly not", excl(order) == true and excl(bench) == false)
expect("5 the existing rules still run", excl(cont("batterybank", 3, 3, 0)) == true)

realprint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then os.exit(1) end
