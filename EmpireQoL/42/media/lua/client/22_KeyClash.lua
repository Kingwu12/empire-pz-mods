-- Other mods that bind the numpad keys Empire uses. Proximity Inventory's defaults are Numpad 1 = "turn the
-- Proximity tab off/on" and Numpad 0 = "force-select its tab", so every Travel window press (Numpad 1) flipped
-- the tab off and every Empire menu press (Numpad 0) toggled force-select (29 Nov 2026: King's ModOptions.ini
-- had Proximity disabled; "proximity storage thing is gone again"). At game start, unbind any of its keys that
-- sit on the numpad, and turn the tab back on the time we do it. Later choices in its options are left alone.
-- The mod keeps its table LOCAL (`local ProximityInventory = {}`), so its options are reached the public way:
-- PZAPI.ModOptions:getOptions("ProximityInventory"):getOption(id), the same objects its key handler reads.
-- (The first version looked for a global ProximityInventory, found none, and silently did nothing.)
EmpireKeyClash = EmpireKeyClash or {}
local K = EmpireKeyClash

local MOD = "ProximityInventory"
local KEYS = { "ProximityInventory_toggleEnabled", "ProximityInventory_ToggleForceSelected" }

local function opt(id)
    local o = nil
    pcall(function() o = PZAPI.ModOptions:getOptions(MOD):getOption(id) end)
    return o
end

function K.fix()
    local own = {}
    pcall(function() for i = 0, 9 do local k = Keyboard["KEY_NUMPAD" .. i]; if k then own[k] = true end end end)
    local moved = {}
    for _, id in ipairs(KEYS) do
        local o, key = opt(id), nil
        pcall(function() key = o:getValue() end)
        if key and own[key] and pcall(function() o:setValue(0) end) then moved[#moved + 1] = id end
    end
    if #moved > 0 then
        local on = opt("ProximityInventory_isEnabled")
        pcall(function() if not on:getValue() then on:setValue(true) end end)
        pcall(function() PZAPI.ModOptions:save() end)
        pcall(function() ISInventoryPage.dirtyUI() end)
        print("[EmpireQoL] Proximity Inventory keys taken off the Empire numpad (" .. table.concat(moved, ", ")
            .. "); its tab is on again. Rebind them in Options > Mods if you want them.")
    end
    return #moved
end

-- Engine key bindings (Options > Key Bindings) on the Empire numpad, found in King's keysB42.ini on 29 Nov 2026:
--   NPC Crew "Show fields" = Numpad 0 (Empire menu) and "Show animal zones" = Numpad 7 (corpse vacuum): each press
--   also flipped its farm-field or animal-zone overlay. NPC Crew reads an unbound key (0) as "use my default", so
--   unbinding does nothing there; these get a spare numpad key instead (Numpad . then Numpad *, / and Enter).
--   Authentic Z Backpacks+ "Hotbar 17/18/19" = Numpad 7/8/9 (corpse vacuum, top off mags, auto test). Its hotbar
--   compares the pressed key with the binding, so 0 is a plain "no key": these are unbound.
-- Runs on the first tick after game start, after every mod's own OnGameStart key setup. Nothing per frame after.
local ENGINE = {
    { name = "Show fields", spare = true },
    { name = "Show animal zones", spare = true },
    { name = "Hotbar 17" }, { name = "Hotbar 18" }, { name = "Hotbar 19" },
}
local SPARES = { 83, 55, 181, 156 }   -- lwjgl Numpad . * / Enter

local function keyOf(name)
    local k = nil
    pcall(function() k = getCore():getKey(name) end)
    return k
end

local SPARE_NAME = { [83] = "Numpad .", [55] = "Numpad *", [181] = "Numpad /", [156] = "Numpad Enter" }
local function keyName(k) return SPARE_NAME[k] or tostring(k) end

function K.fixEngine()
    local own = {}
    pcall(function() for i = 0, 9 do local k = Keyboard["KEY_NUMPAD" .. i]; if k then own[k] = true end end end)
    local npcCrew = false
    pcall(function() npcCrew = BanditsNPC ~= nil end)
    -- keys already in use, so a spare never lands on a second clash
    local used = {}
    pcall(function()
        for _, b in ipairs(keyBinding or {}) do
            if b.key ~= nil then local k = keyOf(b.value); if k and k ~= 0 then used[k] = true end end
        end
    end)
    for _, e in ipairs(ENGINE) do local k = keyOf(e.name); if k and k ~= 0 then used[k] = true end end
    local moved = {}
    for _, e in ipairs(ENGINE) do
        local k = keyOf(e.name)
        local clash = (k ~= nil and own[k]) or (e.spare and npcCrew and (k == nil or k == 0))
        if clash then
            local to = 0
            if e.spare then
                to = nil
                for _, s in ipairs(SPARES) do if not used[s] then to = s; break end end
            end
            if to and pcall(function() getCore():addKeyBinding(e.name, to, 0, false, false, false) end) then
                if to ~= 0 then used[to] = true end
                moved[#moved + 1] = e.name .. (to == 0 and " unbound" or (" -> " .. keyName(to)))
            end
        end
    end
    if #moved > 0 then
        print("[EmpireQoL] Keys taken off the Empire numpad: " .. table.concat(moved, ", ")
            .. ". Change them in Options > Key Bindings if you want.")
    end
    return #moved
end

-- NPC Crew's "Open the crew window" (Options > Mods > NPC Crew, option CrewKey) defaults to F6, and F6 is vanilla's
-- "Fast Forward x3". King's mouse side button sends F6 for 3x speed, so every speed-up also opened the crew window
-- (30 Nov 2026: keysB42.ini "Fast Forward x3=key:64", ModOptions.ini "keybind|NPCCrew|CrewKey|64"; "side mouse button
-- for speed up 3x time... but it also opens the crew UI"). The crew mod reads 0 as "use F6", so the key cannot be
-- cleared; when it shares a key with any game key binding it moves to the first free one of Home, Insert, Page Up,
-- Page Down, Delete. A key that clashes with nothing (his own later choice) is left alone.
local CREW_SPARES = { 199, 210, 201, 209, 211 }   -- lwjgl Home, Insert, Page Up, Page Down, Delete
local CREW_SPARE_NAME = { [199] = "Home", [210] = "Insert", [201] = "Page Up", [209] = "Page Down", [211] = "Delete" }
local CREW_ROW = { ["Open the crew window"] = true, CrewKey = true }   -- the option's own row, if the game lists it

function K.fixCrewWindow()
    local o = nil
    pcall(function() o = PZAPI.ModOptions:getOptions("NPCCrew"):getOption("CrewKey") end)
    if not o then return 0 end
    local k = nil
    pcall(function() k = o:getValue() end)
    if type(k) ~= "number" then return 0 end
    if k == 0 then k = 64 end   -- the crew mod's own fallback (BanditsNPCModOptions crewKey)
    local used, clash = {}, nil
    pcall(function()
        for _, b in ipairs(keyBinding or {}) do
            if b.key ~= nil and not CREW_ROW[b.value] then
                local bk = keyOf(b.value)
                if bk and bk ~= 0 then
                    used[bk] = true
                    if bk == k and not clash then clash = b.value end
                end
            end
        end
    end)
    if not clash then return 0 end
    local to = nil
    for _, s in ipairs(CREW_SPARES) do if not used[s] then to = s; break end end
    if not to or not pcall(function() o:setValue(to) end) then return 0 end
    pcall(function() PZAPI.ModOptions:save() end)
    local msg = "Crew window key moved to " .. CREW_SPARE_NAME[to] .. " (its old key is " .. tostring(clash) .. ")"
    pcall(function() getPlayer():setHaloNote(msg, 120, 220, 120, 300) end)
    print("[EmpireQoL] " .. msg .. ". Change it in Options > Mods > NPC Crew if you want.")
    return 1
end

local function onFirstTick()
    Events.OnTick.Remove(onFirstTick)
    pcall(K.fixEngine)
    pcall(K.fixCrewWindow)
end

Events.OnGameStart.Add(function()
    pcall(K.fix)
    Events.OnTick.Add(onFirstTick)
end)
