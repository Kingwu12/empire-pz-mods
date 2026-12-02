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

print = realPrint
realPrint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then os.exit(1) end
