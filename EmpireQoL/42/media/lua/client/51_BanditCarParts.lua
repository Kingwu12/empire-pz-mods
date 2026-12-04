-- EmpireQoL :: 51_BanditCarParts.lua -- NPC gunfire no longer breaks or deletes car parts (29 Nov 2026)
--
-- King: "random car parts keeps going missing like the doors and back doors of cars just gone randomly".
-- Cause: Bandits (Workshop 3268487204, the engine NPC Crew runs on), BanditUtils.ManageLineOfFire. Every NPC shot walks
-- the bullet line from shooter to target plus a 5x5 field around the target. On each square with a car (no 'Armor'
-- part) it rolls ZombRand(30) into BanditUtils.VehicleParts. 21 of 30 rolls damage a part (lights, windows, the four
-- doors, hood, tyres). A part that reaches 0% is deleted outright: setInventoryItem(nil), nothing drops. Hostile bandit
-- clans (General_OriginalBandits is on in King's save) and wild survivors shooting zombies near parked cars wear the
-- doors down until they vanish.
-- Bandits has no sandbox switch for this. General_SabotageVehicles is a different thing: mechanic bandits take the
-- tyres off hotwired cars. NPC Crew (BanditsNPCCarShot.lua) already empties the table for its own crew's shots and puts
-- it back after each one, so hostile bandits and wild NPCs still hit cars.
-- Fix: ManageLineOfFire reads BanditUtils.VehicleParts into a local on every call and only touches a car behind
-- `if vp[partRandom]`, so an empty table switches the car branch off for every NPC. Bullets pass cars, the car takes
-- no damage, nothing is deleted. Shots, ammo, sounds and hits on zombies are untouched. NPC Crew's wrapper keeps
-- working: it saves the (now empty) table, swaps in its own empty one and puts ours back.
-- Parts already gone are gone: Empire: Quick fix vehicle (48) fills empty slots from base stock before repairing.
-- After a Bandits update: check that BanditUtils.lua still has `local vp = BanditUtils.VehicleParts`.

local function apply()
    local bu = BanditUtils
    if type(bu) ~= "table" or type(bu.VehicleParts) ~= "table" then return false end
    local n = 0
    for _ in pairs(bu.VehicleParts) do n = n + 1 end
    if n == 0 then return true end
    bu.VehicleParts = {}
    print("[EmpireQoL] BanditCarParts: NPC gunfire no longer damages or deletes car parts (" .. n .. " part kinds off)")
    return true
end

apply()
Events.OnGameStart.Add(apply)

-- Tyre theft off (29 Nov 2026, King: "yeah turn off the tyre theft too"). Bandits' mechanic bandits take the tyres off
-- hotwired cars (ZPBandit.lua:71, ZAVehicleAction). Its onComplete drops the tyre on the ground and only then asks the
-- server to empty the slot, so blocking the server step would duplicate the tyre: the switch itself is turned off,
-- the way the game's sandbox panel saves it (same calls as 50_Cheats' walls switch), so it stays off in the save.
-- Known gap in Bandits: a bandit that is both electrician and mechanic, with Generator cutoff on, still runs it
-- (its own check is commented out at ZPBandit.lua:95).
local SABOTAGE = "Bandits.General_SabotageVehicles"
local function tyreTheftOff()
    if not (SandboxVars and SandboxVars.Bandits) then return end
    if SandboxVars.Bandits.General_SabotageVehicles == false then return end
    pcall(function()
        local so = getSandboxOptions()
        so:getOptionByName(SABOTAGE):setValue(false)
        so:set(SABOTAGE, false)
        so:toLua()
    end)
    SandboxVars.Bandits.General_SabotageVehicles = false
    print("[EmpireQoL] BanditCarParts: Bandits tyre theft (vehicle sabotage) turned off")
end
Events.OnGameStart.Add(tyreTheftOff)
