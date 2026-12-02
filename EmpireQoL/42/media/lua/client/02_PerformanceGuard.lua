-- Empire QoL :: 02_PerformanceGuard.lua
-- Disable Ammo Maker's supported dropped-casing expiry scan. King's save has thousands of historical casing
-- records, so that mod's EveryTenMinutes cleanup repeatedly walks a large registry even when no casing needs work.
-- A lifetime of zero is Ammo Maker's own documented "never expire" setting and makes its handler return at once.
-- Casings remain in the world until collected; no save data is deleted and there is no per-tick work here.

EmpirePerformance = EmpirePerformance or {}
local P = EmpirePerformance
P.DISABLE_AMMO_MAKER_CLEANUP = true

local announced = false

function P.apply()
    if not P.DISABLE_AMMO_MAKER_CLEANUP then return false end
    local options = type(SandboxVars) == "table" and SandboxVars.ammomakerOptions or nil
    if type(options) ~= "table" then return false end

    local current = tonumber(options.DroppedCasingsLifetime)
    if current ~= nil and P.originalDroppedCasingsLifetime == nil then
        P.originalDroppedCasingsLifetime = current
    end
    options.DroppedCasingsLifetime = 0

    if not announced then
        announced = true
        print(string.format("[EmpirePerformance] Ammo Maker casing expiry scan disabled (configured lifetime was %s hours); dropped casings remain until collected",
            tostring(current)))
    end
    return true
end

P.apply()
if type(Events) == "table" and type(Events.OnGameStart) == "table" and type(Events.OnGameStart.Add) == "function" then
    Events.OnGameStart.Add(P.apply)
end
