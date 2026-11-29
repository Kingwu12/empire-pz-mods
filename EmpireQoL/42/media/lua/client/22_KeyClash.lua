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

Events.OnGameStart.Add(function() pcall(K.fix) end)
