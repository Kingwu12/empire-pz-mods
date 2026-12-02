-- Mock test for 02_PerformanceGuard.lua.
local handlers = {}
Events = {OnGameStart = {Add = function(f) handlers[#handlers + 1] = f end}}
SandboxVars = {ammomakerOptions = {DroppedCasingsLifetime = 168, KeepThisOption = 37}}

local lines, realPrint = {}, print
print = function(s) lines[#lines + 1] = tostring(s) end

local f, err = load(SRC, "02_PerformanceGuard"); assert(f, err); f()

local fails, n = 0, 0
local function expect(name, cond)
  n = n + 1
  if cond then realPrint("PASS " .. name) else fails = fails + 1; realPrint("FAIL " .. name) end
end

expect("load applies Ammo Maker's supported never-expire value", SandboxVars.ammomakerOptions.DroppedCasingsLifetime == 0)
expect("unrelated Ammo Maker settings are untouched", SandboxVars.ammomakerOptions.KeepThisOption == 37)
expect("original configured lifetime is retained for diagnosis", EmpirePerformance.originalDroppedCasingsLifetime == 168)
expect("one OnGameStart repair handler is registered", #handlers == 1)
expect("the performance tradeoff is logged once", #lines == 1 and lines[1]:find("casing expiry scan disabled", 1, true) ~= nil)

SandboxVars.ammomakerOptions.DroppedCasingsLifetime = 168
handlers[1]()
expect("OnGameStart reapplies the guard after sandbox values finish loading", SandboxVars.ammomakerOptions.DroppedCasingsLifetime == 0)
expect("repeat application does not spam the console", #lines == 1)

SandboxVars.ammomakerOptions = nil
local ok, result = pcall(handlers[1])
expect("a save without Ammo Maker is harmless", ok == true and result == false)

-- Bandits: retain the scheduler but suppress its hard-coded per-clan diagnostic burst.
local ten = {}
Events.EveryTenMinutes = {
  Add = function(f) ten[#ten + 1] = f end,
  Remove = function(f) for i, h in ipairs(ten) do if h == f then table.remove(ten, i); return end end end,
}
local banditRuns = 0
local function banditCheck()
  banditRuns = banditRuns + 1
  print("[BANDITS] Checking spawn configuration for clan one for day 12")
  print("bandit event result kept")
end
ten[1] = banditCheck
EmpireEventTimer = {state = {handlers = {EveryTenMinutes = {
  {active = true, original = banditCheck, label = "Bandits/42.22/media/lua/server/BanditServerSpawner.lua:1122"}
}}}}
local beforeLines = #lines
expect("Bandits scheduler is replaced once, not disabled", EmpirePerformance.patchBanditSpawner() == true
  and #ten == 1 and ten[1] ~= banditCheck)
ten[1]()
local clanLines = 0
for i = beforeLines + 1, #lines do if lines[i]:find("Checking spawn configuration", 1, true) then clanLines = clanLines + 1 end end
expect("Bandits still runs but the per-clan flood is gone", banditRuns == 1 and clanLines == 0
  and lines[#lines] == "bandit event result kept")
expect("Bandits wrapper is idempotent", EmpirePerformance.patchBanditSpawner() == false and #ten == 1)

-- Ahu: NPC Crew passes nil as the break callback's player; recover the NPC from the item container.
local owner = {getInventory = function() return "npc inventory" end}
local c = {getParent = function() return owner end, Remove = function() error("should not remove owned tool") end}
local item = {getContainer = function() return c end}
local gotOwner = nil
OnBreak = {AhuFireHandAxe = function(_, who) gotOwner = who; return who:getInventory() end}
expect("Ahu compatibility wrappers install", EmpirePerformance.patchAhuBreaks() == true)
local wrapped = OnBreak.AhuFireHandAxe
local okAhu, inv = pcall(wrapped, item, nil)
expect("NPC-owned Ahu tool break receives the real NPC, without a stack", okAhu and inv == "npc inventory" and gotOwner == owner)
EmpirePerformance.patchAhuBreaks()
expect("Ahu wrappers are not nested on repeat install", OnBreak.AhuFireHandAxe == wrapped)

print = realPrint
realPrint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then os.exit(1) end
