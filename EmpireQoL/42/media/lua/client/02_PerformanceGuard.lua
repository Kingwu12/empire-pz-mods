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

-- B42's farming system keeps dead plants in gos_farming.bin until their square is loaded and the visible object is
-- removed. Off-screen/crew farming therefore left 3,361 dead records in King's save. Vanilla walks the whole registry
-- every ten game minutes (several times on the hourly branch), which produced a measured 1,711 ms single-frame stall.
-- Remove only terminal plant states, from the end of the registry, in tiny real-time slices. Live crops and furrows are
-- untouched. Loaded dead plants go through the normal removePlant path; unloaded tombstones are removed directly from
-- the persistent GlobalObjectSystem because there is no IsoObject whose removal event could do it for us.
local FARM_STALE = { destroyed = true, dead = true, rotten = true, harvested = true, destroy = true }
local FARM_SLICE_OBJECTS = 48
local FARM_SLICE_MS = 4

local function nowMs()
    if type(getTimestampMs) == "function" then
        local ok, value = pcall(getTimestampMs)
        if ok and tonumber(value) then return tonumber(value) end
    end
    return 0
end

local function farmSystem()
    return type(SFarmingSystem) == "table" and SFarmingSystem.instance or nil
end

local function farmEvent(on)
    local ev = type(Events) == "table" and Events.OnTick or nil
    if type(ev) ~= "table" then return false end
    local fn = on and ev.Add or ev.Remove
    if type(fn) ~= "function" then return false end
    fn(P.farmSweepTick)
    return true
end

local function farmCoordinates(obj)
    local x, y, z = tonumber(obj and obj.x), tonumber(obj and obj.y), tonumber(obj and obj.z)
    local go = obj and obj.globalObject or nil
    if (x == nil or y == nil or z == nil) and go then
        pcall(function()
            x, y, z = tonumber(go:getX()), tonumber(go:getY()), tonumber(go:getZ())
        end)
    end
    return x, y, z
end

local function stillRegistered(sys, obj, x, y, z)
    if type(sys.getLuaObjectAt) ~= "function" then return true end
    -- Removing a GlobalObject clears the shared mod-data table, including x/y/z. Always use the coordinates captured
    -- before removePlant/removeLuaObject; passing those now-cleared fields to Java caused two large stack traces for
    -- every tombstone even though pcall caught the exception.
    if x == nil or y == nil or z == nil then return true end
    local ok, current = pcall(sys.getLuaObjectAt, sys, x, y, z)
    return (not ok) or current == obj
end

local function removeFarmTombstone(sys, obj)
    local x, y, z = farmCoordinates(obj)
    local loaded = false
    if type(obj.getSquare) == "function" then
        local ok, square = pcall(obj.getSquare, obj)
        loaded = ok and square ~= nil
    end
    if loaded and type(sys.removePlant) == "function" then
        pcall(sys.removePlant, sys, obj)
    end
    if stillRegistered(sys, obj, x, y, z) and type(sys.removeLuaObject) == "function" then
        local ok = pcall(sys.removeLuaObject, sys, obj)
        return ok and not stillRegistered(sys, obj, x, y, z)
    end
    return not stillRegistered(sys, obj, x, y, z)
end

function P.patchFarmingRegistry()
    if P.farmingRegistryPatched then return false end
    if type(isClient) == "function" and isClient() then return false end
    if type(SFarmingSystem) ~= "table" or type(SFarmingSystem.EveryTenMinutes) ~= "function" then return false end
    local original = SFarmingSystem.EveryTenMinutes
    P._farmOriginalEveryTenMinutes = original
    SFarmingSystem.EveryTenMinutes = function(self, ...)
        local sweep = P.farmSweep
        if type(sweep) == "table" and sweep.active then
            sweep.pendingUpdate = true
            return nil
        end
        return original(self, ...)
    end
    P.farmingRegistryPatched = true
    return true
end

function P.armFarmSweep(reason)
    if type(isClient) == "function" and isClient() then return false end
    local sys = farmSystem()
    if not sys or type(sys.getLuaObjectCount) ~= "function" or type(sys.getLuaObjectByIndex) ~= "function" then
        return false
    end
    if type(P.farmSweep) == "table" and P.farmSweep.active then return false end
    local count = tonumber(sys:getLuaObjectCount()) or 0
    if count <= 0 then return false end
    P.patchFarmingRegistry()
    P.farmSweep = {
        active = true, phase = "scan", reason = reason or "maintenance", system = sys,
        initial = count, index = count, checked = 0, removed = 0, failed = 0,
        startedAt = nowMs(), worstSliceMs = 0, pendingUpdate = false,
    }
    if not farmEvent(true) then
        P.farmSweep.active = false
        return false
    end
    return true
end

local function finishFarmSweep(sweep)
    sweep.active = false
    sweep.finishedAt = nowMs()
    P.farmLastSweep = sweep
    if sweep.removed > 0 or sweep.failed > 0 then
        print(string.format("[EmpirePerformance] Farm registry cleaned in slices: %d -> %d records; removed %d dead/rotten/destroyed, kept %d live; %d ms total, worst slice %d ms%s",
            sweep.initial, tonumber(sweep.system:getLuaObjectCount()) or 0, sweep.removed,
            math.max(0, sweep.initial - sweep.removed), math.max(0, sweep.finishedAt - sweep.startedAt),
            sweep.worstSliceMs, sweep.failed > 0 and ("; " .. sweep.failed .. " removals failed") or ""))
    end
    if sweep.pendingUpdate and type(P._farmOriginalEveryTenMinutes) == "function" then
        sweep.active = true
        sweep.phase = "catchup"
        return
    end
    farmEvent(false)
end

function P.farmSweepTick()
    local sweep = P.farmSweep
    if type(sweep) ~= "table" or not sweep.active then
        farmEvent(false)
        return
    end
    if sweep.phase == "catchup" then
        sweep.active = false
        farmEvent(false)
        local sys = farmSystem()
        if sys and type(P._farmOriginalEveryTenMinutes) == "function" then
            P._farmOriginalEveryTenMinutes(sys)
        end
        return
    end
    if sweep.system ~= farmSystem() then
        sweep.active = false
        farmEvent(false)
        return
    end

    local tickStart = nowMs()
    local worked = 0
    while sweep.index > 0 and worked < FARM_SLICE_OBJECTS do
        local count = tonumber(sweep.system:getLuaObjectCount()) or 0
        if sweep.index > count then sweep.index = count end
        if sweep.index <= 0 then break end
        local obj = sweep.system:getLuaObjectByIndex(sweep.index)
        sweep.index = sweep.index - 1
        sweep.checked = sweep.checked + 1
        worked = worked + 1
        if obj and FARM_STALE[tostring(obj.state)] then
            if removeFarmTombstone(sweep.system, obj) then
                sweep.removed = sweep.removed + 1
            else
                sweep.failed = sweep.failed + 1
            end
        end
        if nowMs() - tickStart >= FARM_SLICE_MS then break end
    end
    local elapsed = math.max(0, nowMs() - tickStart)
    if elapsed > sweep.worstSliceMs then sweep.worstSliceMs = elapsed end
    if sweep.index <= 0 then finishFarmSweep(sweep) end
end

function P.maintainFarmRegistry()
    P.patchFarmingRegistry()
    return P.armFarmSweep("hourly")
end

local lateArmed = false
local function lateInstall()
    lateArmed = false
    if type(Events) == "table" and type(Events.OnTick) == "table" and type(Events.OnTick.Remove) == "function" then
        Events.OnTick.Remove(lateInstall)
    end
    P.patchBanditSpawner()
    P.patchAhuBreaks()
    P.patchFarmingRegistry()
    P.armFarmSweep("load")
end

local function onGameStart()
    local applied = P.apply()
    P.patchAhuBreaks()
    P.patchFarmingRegistry()
    P.armFarmSweep("load")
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
if type(Events) == "table" and type(Events.EveryHours) == "table" and type(Events.EveryHours.Add) == "function" then
    Events.EveryHours.Add(P.maintainFarmRegistry)
end
