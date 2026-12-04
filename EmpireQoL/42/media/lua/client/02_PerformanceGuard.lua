-- Empire QoL :: 02_PerformanceGuard.lua
-- Disable Ammo Maker's supported dropped-casing expiry scan. King's save has thousands of historical casing
-- records, so that mod's EveryTenMinutes cleanup repeatedly walks a large registry even when no casing needs work.
-- A lifetime of zero is Ammo Maker's own documented "never expire" setting and makes its handler return at once.
-- Casings remain in the world until collected; no save data is deleted and there is no per-tick work here.

EmpirePerformance = EmpirePerformance or {}
local P = EmpirePerformance
P.DISABLE_AMMO_MAKER_CLEANUP = true

local announced = false
local unpack = unpack or table.unpack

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

-- Bandits 42.22 prints one line PER CLAN from its ten-minute spawn check. King's last run wrote 4,896 identical
-- "Checking spawn configuration" lines. Keep the check and every spawn decision exactly as-is; replace only that
-- registered handler with a wrapper which filters the hard-coded diagnostic while it runs. EventTimer's registry lets
-- us identify the closure by its source file instead of depending on Bandits' private local function name.
function P.patchBanditSpawner()
    if P.banditSpawnerQuiet then return false end
    local T = EmpireEventTimer
    local list = type(T) == "table" and type(T.state) == "table" and type(T.state.handlers) == "table"
        and T.state.handlers.EveryTenMinutes or nil
    local ev = type(Events) == "table" and Events.EveryTenMinutes or nil
    if type(list) ~= "table" or type(ev) ~= "table" or type(ev.Add) ~= "function" or type(ev.Remove) ~= "function" then
        return false
    end
    for _, e in ipairs(list) do
        if e.active and type(e.original) == "function" and type(e.label) == "string"
                and e.label:find("BanditServerSpawner.lua", 1, true) then
            local original = e.original
            ev.Remove(original)
            ev.Add(function(...)
                local oldPrint = print
                print = function(...)
                    local a = { ... }
                    if tostring(a[1]):find("[BANDITS] Checking spawn configuration for clan", 1, true) then return end
                    return oldPrint(unpack(a))
                end
                local out = { pcall(original, ...) }
                print = oldPrint
                if not out[1] then error(out[2], 0) end
                return unpack(out, 2)
            end)
            P.banditSpawnerQuiet = true
            print("[EmpirePerformance] Bandits clan spawn checks kept; per-clan log flood filtered")
            return true
        end
    end
    return false
end

-- Ahu's ToolWeapon break callbacks assume their second argument is always the player. NPC Crew can break those axes
-- while chopping with a nil second argument, producing a large Java/Lua stack trace in the middle of a frame. Recover
-- the actual NPC owner from the weapon's inventory container; if the item is already detached, remove it quietly.
function P.patchAhuBreaks()
    if type(OnBreak) ~= "table" then return false end
    P._ahuWrapped = P._ahuWrapped or {}
    local n = 0
    for name, original in pairs(OnBreak) do
        if type(name) == "string" and name:find("^Ahu") and type(original) == "function" and not P._ahuWrapped[original] then
            local wrapped = function(item, owner, ...)
                if owner == nil and item ~= nil then
                    pcall(function()
                        local c = item:getContainer()
                        if c then owner = c:getParent() end
                    end)
                end
                if owner ~= nil then return original(item, owner, ...) end
                -- No character remains to receive salvaged parts. Do not call the broken callback and emit a full stack.
                pcall(function()
                    local c = item and item:getContainer()
                    if c then c:Remove(item) end
                end)
                return nil
            end
            P._ahuWrapped[original] = wrapped
            P._ahuWrapped[wrapped] = wrapped
            OnBreak[name] = wrapped
            n = n + 1
        end
    end
    if n > 0 and not P.ahuAnnounced then
        P.ahuAnnounced = true
        print("[EmpirePerformance] Ahu tool break callbacks made safe for NPC Crew owners (" .. n .. " callbacks)")
    end
    return n > 0
end

local lateArmed = false
local function lateInstall()
    lateArmed = false
    if type(Events) == "table" and type(Events.OnTick) == "table" and type(Events.OnTick.Remove) == "function" then
        Events.OnTick.Remove(lateInstall)
    end
    P.patchBanditSpawner()
    P.patchAhuBreaks()
end

local function onGameStart()
    local applied = P.apply()
    P.patchAhuBreaks()
    -- Bandits registers its scheduler from a later OnGameStart handler. Run once on the following frame, then remove
    -- ourselves; there is no permanent per-frame guard.
    if not lateArmed and type(Events) == "table" and type(Events.OnTick) == "table"
            and type(Events.OnTick.Add) == "function" and type(Events.OnTick.Remove) == "function" then
        lateArmed = true
        Events.OnTick.Add(lateInstall)
    end
    return applied
end

P.apply()
P.patchAhuBreaks()
if type(Events) == "table" and type(Events.OnGameStart) == "table" and type(Events.OnGameStart.Add) == "function" then
    Events.OnGameStart.Add(onGameStart)
end
