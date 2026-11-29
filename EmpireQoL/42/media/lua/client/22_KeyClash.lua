-- Other mods that bind the numpad keys Empire uses. Proximity Inventory's defaults are Numpad 1 = "turn the
-- Proximity tab off/on" and Numpad 0 = "force-select its tab", so every Travel window press (Numpad 1) flipped
-- the tab off and every Empire menu press (Numpad 0) toggled force-select (29 Nov 2026: King's ModOptions.ini
-- had Proximity disabled; "proximity storage thing is gone again"). At game start, unbind any of its keys that
-- sit on the numpad, and turn the tab back on the time we do it. Later choices in its options are left alone.
EmpireKeyClash = EmpireKeyClash or {}
local K = EmpireKeyClash

function K.fix()
    local PI = ProximityInventory
    if type(PI) ~= "table" then return 0 end
    local own = {}
    pcall(function() for i = 0, 9 do local k = Keyboard["KEY_NUMPAD" .. i]; if k then own[k] = true end end end)
    local moved = {}
    for _, name in ipairs({ "toggleEnabledOption", "toggleForceSelectedOption" }) do
        local opt, key = PI[name], nil
        pcall(function() key = opt:getValue() end)
        if key and own[key] and pcall(function() opt:setValue(0) end) then moved[#moved + 1] = name end
    end
    if #moved > 0 then
        pcall(function() if PI.isEnabled and not PI.isEnabled:getValue() then PI.isEnabled:setValue(true) end end)
        pcall(function() PZAPI.ModOptions:save() end)
        print("[EmpireQoL] Proximity Inventory keys taken off the Empire numpad (" .. table.concat(moved, ", ")
            .. "); its tab is on again. Rebind them in Options > Mods if you want them.")
    end
    return #moved
end

Events.OnGameStart.Add(function() pcall(K.fix) end)
