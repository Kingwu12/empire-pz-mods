-- Empire QoL - The MAN KAT1 stops sinking into the ground (30 Nov 2026).
-- King: "when i unstick lift it up it just sticks back into ground anyways"
--
-- WHY: the truck was KI5's '80 MAN KAT1 (script 80manKat1). King's DebugLog, 30 Nov 20:20-20:21: Unstick read its height
--   as 0.35, then 0.00, then -0.13 floors twice (it had dropped back into the ground after each lift), and in gear it made
--   0.0 km/h at 2070 rpm. The truck itself does this: it ships with 14 cm of suspension travel carrying its mass on a 7.8 m
--   chassis, so loaded the wheels bottom out, the body drops through the terrain and has no travel left to climb out.
--   Unstick lifts it, the physics puts it back on the same springs, and it sinks again.
--   KI5 General Fixes (Workshop 3789366983, already in the pack) carries the cure: its file ki5gf_kat1_suspension.lua
--   raises the KAT1's suspension travel and rest length and stiffens it (stiffness 41 -> 100, damping 3.88 -> 4.88,
--   travel 14 -> 20 cm, rest length 0.15 -> 0.5, before the model's 0.9 scale). It only does that when its sandbox option
--   KI5GF.FixKat1Suspension is on. That option is off by default, and it is off in King's save (map_sand.bin).
--
-- WHAT: at world load, turn that option on and run KI5 General Fixes' own patch (KI5GF.ApplyKat1Suspension), whichever of
--   the two files hears the event first. Their patch checks the script still has KI5's shipped values before it writes,
--   and does nothing on a second run, so this never stacks. Nothing of KI5's is edited. One console line says what the
--   KAT1's suspension is after it.
--   The patch changes the script before any KAT1's physics is built, so it needs a game load: a KAT1 already in the world
--   picks it up the next time the save is loaded.
-- UNVERIFIED in game: that the KAT1 now sits on its wheels and drives, loaded.

EmpireKat1 = EmpireKat1 or {}
local M = EmpireKat1
local TAG = "[EmpireKat1] "
M.SCRIPT = "80manKat1"

local said = false

local function suspension()
    local s = nil
    pcall(function() s = ScriptManager.instance:getVehicle(M.SCRIPT) end)
    if not s then return nil end
    local r = {}
    pcall(function() r.travel = s:getSuspensionTravel() end)
    pcall(function() r.rest = s:getSuspensionRestLength() end)
    pcall(function() r.stiff = s:getSuspensionStiffness() end)
    return r
end

local function fmt(r)
    if not r then return "?" end
    local function n(x) return x and string.format("%.3g", x) or "?" end
    return "travel " .. n(r.travel) .. " cm, rest " .. n(r.rest) .. ", stiffness " .. n(r.stiff)
end

-- Returns true when KI5 General Fixes was found and its KAT1 patch ran.
function M.apply()
    if type(KI5GF) ~= "table" or type(KI5GF.ApplyKat1Suspension) ~= "function" then return false end
    if type(SandboxVars) ~= "table" then return false end
    local before = suspension()
    if not before then return false end -- the KAT1 is not installed
    if type(SandboxVars.KI5GF) ~= "table" then SandboxVars.KI5GF = {} end
    local was = SandboxVars.KI5GF.FixKat1Suspension
    SandboxVars.KI5GF.FixKat1Suspension = true
    local ok, err = pcall(KI5GF.ApplyKat1Suspension)
    if not said then
        said = true
        if ok then
            print(TAG .. "MAN KAT1 anti-sinking suspension on (KI5 General Fixes, save had " .. tostring(was) .. "): "
                .. fmt(before) .. " -> " .. fmt(suspension()))
        else
            print(TAG .. "KI5 General Fixes' KAT1 patch failed: " .. tostring(err))
        end
    end
    return ok
end

if Events and Events.OnInitGlobalModData then Events.OnInitGlobalModData.Add(M.apply) end
