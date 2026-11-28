-- EmpireQoL :: 46_M998PartCompat.lua -- KI5 M998 double-load item bridge
-- Game 42.19 loads BOTH the mod's legacy root scripts (B41 item names:
-- M998Bullbar1_Item, M998CarFrontDoorArmor1_Item, ...) AND the 42.13 scripts
-- (new names: 92amgeneralM998BullbarA, ...). The legacy vehicle definition wins
-- the collision, so install slots demand the LEGACY items while the crafting
-- window produces the NEW ones -- crafted parts show "you don't have it".
-- Bridge: when a mechanics or tuning window opens, convert any crafted
-- new-name part (player inventory + worn bags + base storage) into its legacy
-- twin, condition preserved. Delete this file when KI5 cleans the root folder
-- or the game stops double-loading version folders.

-- v3: runtime autopsy proved the driven Humvee is Papa_Chad's mod, whose
-- Bull_Bar slot accepts Base.M998_Bull_Bar2. ALL KI5 bullbar vintages funnel
-- there. KI5 armor cross-vintage mappings stay for any future KI5 vehicle.
local MAP = {
    ["Base.92amgeneralM998BullbarA"]         = "Base.M998_Bull_Bar2",
    ["Base.92amgeneralM998BullbarB"]         = "Base.M998_Bull_Bar2",
    ["Base.M998Bullbar1_Item"]               = "Base.M998_Bull_Bar2",
    ["Base.M998Bullbar2_Item"]               = "Base.M998_Bull_Bar2",
    ["Base.92amgeneralM998FrontArmor"]       = "Base.M998CarFrontDoorArmor1_Item",
    ["Base.92amgeneralM998RearArmor"]        = "Base.M998CarRearDoorArmor1_Item",
    ["Base.92amgeneralM998WindshieldArmor0"] = "Base.M998WindshieldArmor1_Item",
    ["Base.92amgeneralM998WindshieldArmor1"] = "Base.M998WindshieldArmor2_Item",
}

-- 29 Nov 2026: only the pairs whose target item exists in this game are converted. The condition
-- floor still covers every M998 name in MAP (either vintage) that exists, converted or not. With
-- no M998 item in the game at all, no hooks are installed. One walk per container does the
-- conversion and the floor together (it used to walk every base item twice).
local DEBUG = false   -- true: print the sweep line even when it found nothing

local ACTIVE, FLOOR = {}, {}   -- ACTIVE: new name -> existing target; FLOOR: every M998 name in MAP

local function itemExists(fullType)
    local sc = nil
    if getItem then pcall(function() sc = getItem(fullType) end) end
    if not sc and ScriptManager and ScriptManager.instance then
        pcall(function() sc = ScriptManager.instance:FindItem(fullType) end)
    end
    return sc ~= nil
end

-- returns the pairs that convert, and how many M998 names exist at all (none: nothing to floor)
local function buildActive()
    local n, known, seen = 0, 0, {}
    for k, v in pairs(MAP) do
        FLOOR[k] = true; FLOOR[v] = true   -- the floor covers both vintages, as it always did
        if itemExists(v) then ACTIVE[k] = v; n = n + 1 end
        for _, ft in ipairs({ k, v }) do
            if not seen[ft] then
                seen[ft] = true
                if itemExists(ft) then known = known + 1 end
            end
        end
    end
    return n, known
end

local _last = 0

local function convertContainer(c, out, stats)
    local items = nil
    pcall(function() items = c:getItems() end)
    if not items then return end
    -- one walk: collect what converts, and lift any M998 part (either vintage) at
    -- condition <= 0 to 100 -- vanilla's install menu silently drops items at condition 0
    -- (VehicleUtils.getItems filters getCondition() > 0), and crafted outputs can spawn at 0.
    local snap = {}
    for i = 0, items:size() - 1 do
        local it = items:get(i)
        local ft = nil
        pcall(function() ft = it and it:getFullType() end)
        if ft and FLOOR[ft] then
            if ACTIVE[ft] then snap[#snap + 1] = it end
            local cond = nil
            pcall(function() cond = it:getCondition() end)
            if cond ~= nil and cond <= 0 then
                pcall(function() it:setCondition(100) end)
                stats.condFloored = stats.condFloored + 1
            end
        end
    end
    stats.candidates = stats.candidates + #snap
    for _, old in ipairs(snap) do
        local tgt = ACTIVE[old:getFullType()]
        -- the target is known to exist (buildActive); AddItem nil is still handled,
        -- and the original is only removed after the twin exists.
        pcall(function()
            local newIt = c:AddItem(tgt)
            if newIt then
                pcall(function() newIt:setCondition(old:getCondition()) end)
                c:Remove(old)
                local nm = tgt
                pcall(function() nm = newIt:getDisplayName() end)
                out[#out + 1] = nm
            else
                stats.spawnFail = stats.spawnFail + 1
            end
        end)
    end
end

local function convertEverywhere(player)
    local now = getTimestampMs()
    if (now - _last) < 10000 then return end
    _last = now
    local out = {}
    local stats = { candidates = 0, spawnFail = 0, condFloored = 0 }
    pcall(function() convertContainer(player:getInventory(), out, stats) end)
    -- one level of carried/worn bags (crafted parts usually ride in the backpack)
    pcall(function()
        local items = player:getInventory():getItems()
        for i = 0, items:size() - 1 do
            local it = items:get(i)
            if it and instanceof(it, "InventoryContainer") then
                convertContainer(it:getInventory(), out, stats)
            end
        end
    end)
    pcall(function()
        local src = EmpireQoL_BaseContainers and EmpireQoL_BaseContainers(player)
        if src then for _, c in ipairs(src) do convertContainer(c, out, stats) end end
    end)
    if DEBUG or stats.candidates > 0 or stats.condFloored > 0 then
        print("[EmpireQoL] M998Compat: sweep candidates=" .. stats.candidates
            .. " converted=" .. #out .. " spawnFail=" .. stats.spawnFail
            .. " condFloored=" .. stats.condFloored)
    end
    if #out > 0 then
        print("[EmpireQoL] M998Compat: converted " .. #out .. " crafted part(s) to installable legacy items: " .. table.concat(out, ", "))
        pcall(function()
            HaloTextHelper.addTextWithArrow(player, "M998 parts converted: " .. #out, "[br/]", true, HaloTextHelper.getColorGreen())
        end)
        pcall(function() if EmpireBaseCache and EmpireBaseCache.invalidate then EmpireBaseCache.invalidate() end end)
    end
end

Events.OnGameStart.Add(function()
    local installed = false
    local function install()
        if installed then return end
        installed = true
        Events.OnTick.Remove(install)
        local nActive, nKnown = buildActive()
        if nKnown == 0 then
            print("[EmpireQoL] M998Compat: no M998 items in this game (Papa_Chad / KI5) -- bridge off")
            return
        end
        if nActive == 0 then
            print("[EmpireQoL] M998Compat: no M998 target items -- condition floor only (" .. nKnown .. " M998 item types)")
        else
            print("[EmpireQoL] M998Compat: " .. nActive .. " of the mapped target items exist -- bridge on")
        end
        local function hook(klassName, methodName)
            local k = _G[klassName]
            if not k or type(k[methodName]) ~= "function" then return false end
            local prev = k[methodName]
            k[methodName] = function(self, ...)
                local r = { prev(self, ...) }
                -- 47_QuickRepair's off-screen part menus: no sweep there
                if self and self.inhibitAutoMechanics_doPartContextMenu then return unpack(r) end
                pcall(function()
                    local p = (self and self.character) or getSpecificPlayer(0)
                    if p then convertEverywhere(p) end
                end)
                return unpack(r)
            end
            print("[EmpireQoL] M998Compat: hooked " .. klassName .. ":" .. methodName)
            return true
        end
        local any = false
        any = hook("ISVehicleMechanics", "setVehicle") or any
        any = hook("ISVehicleMechanics", "createChildren") or any
        any = hook("ISVehicleTuning2", "createChildren") or any
        -- proven-live trigger: part right-click (the window hooks above never
        -- fired in testing; this one demonstrably does)
        any = hook("ISVehicleMechanics", "doPartContextMenu") or any
        if not any then print("[EmpireQoL] M998Compat: no hookable windows found (game update?)") end
    end
    Events.OnTick.Add(install)
end)
