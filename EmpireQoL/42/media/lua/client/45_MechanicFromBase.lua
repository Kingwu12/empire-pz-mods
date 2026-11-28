-- EmpireQoL :: 45_MechanicFromBase.lua -- the mechanic's quartermaster
-- Vehicle mechanics reads ONLY the player inventory (no container chokepoint like the
-- craft/build panels), so illusion-free base visibility is impossible there. Instead:
-- when you right-click a part in the mechanics window, the quartermaster PHYSICALLY
-- hands you what that part needs BEFORE vanilla builds the menu -- the replacement
-- part itself plus the install/uninstall tools -- pulled from nearby base storage
-- (same source as CraftFromBase: registry cache, else proximity scan). Vanilla then
-- sees them in your inventory and enables its options; consume works untouched.
-- Leftover tools go back on the shelves with the next Numpad3 -- that's the sorter's job.
--
-- 29 Nov 2026: install/uninstall tools are read from the part tables' `items` list the way
-- vanilla reads them (VehicleUtils.getItemScripts), only for the table the slot needs (filled:
-- uninstall, empty: install); tags go to the engine as ItemTag objects; the
-- Repair belt fetches only the fixer that was clicked; the tuning window reads base storage once
-- per window open instead of every frame; telemetry prints sit behind DEBUG.

local DEBUG = false   -- true: part right-click telemetry and the PART AUTOPSY lines

local function notBroken(it) return not it:isBroken() end

-- "Wrench" / "base:wrench" -> ItemTag (the engine's tag calls take ItemTag objects, not strings)
local function toTag(name)
    if name == nil then return nil end
    if type(name) ~= "string" then return name end
    local sName = name
    if not sName:find(":", 1, true) then sName = "base:" .. sName end
    local t = nil
    pcall(function() t = ItemTag.get(ResourceLocation.of(sName)) end)
    return t
end

-- fixing scripts sometimes name items without a module ("Screws"): try as-is, then Base.
local function typeVariants(ft)
    if ft:find("%.", 1, false) then return { ft } end
    return { "Base." .. ft, ft }
end

-- uses one item gives: a drainable's remaining uses, any other item 1 (vanilla countUses rule)
local function usesOf(it)
    if instanceof(it, "DrainableComboItem") then
        local u = it:getCurrentUses()
        if u and u > 0 then return u end
        return 0
    end
    return 1
end
local function usable(it) return usesOf(it) > 0 and not it:isBroken() end

local function firstFromStorage(fullType, pred)
    pred = pred or notBroken
    local conts = nil
    pcall(function() conts = EmpireQoL_BaseContainers(nil) end)
    if not conts then return nil, nil end
    for _, v in ipairs(typeVariants(fullType)) do
        for _, c in ipairs(conts) do
            local it = nil
            pcall(function() it = c:getFirstTypeEvalRecurse(v, pred) end)
            if it then return it, c end
        end
    end
    return nil, nil
end

-- carried USES of a type (recipes and fixings count uses, a half-full glue bottle is not "1")
local function carriedUses(inv, fullType)
    local best = 0
    for _, v in ipairs(typeVariants(fullType)) do
        local n = 0
        pcall(function()
            local list = inv:getAllTypeRecurse(v)
            for i = 0, list:size() - 1 do n = n + usesOf(list:get(i)) end
        end)
        if n > best then best = n end
    end
    return best
end

local function firstTagFromStorage(tag)
    local tagObj = toTag(tag)
    if not tagObj then return nil, nil end
    local conts = nil
    pcall(function() conts = EmpireQoL_BaseContainers(nil) end)
    if not conts then return nil, nil end
    for _, c in ipairs(conts) do
        local it = nil
        pcall(function() it = c:getFirstTagEvalRecurse(tagObj, notBroken) end)
        if it then return it, c end
    end
    return nil, nil
end

-- fetched: the list of names for the halo; fetched.moves (when set) also gets {it=, from=} per
-- item, so a caller can put them back (48_QuickReplace when its swap gate then says no)
local function moveToPlayer(it, from, playerInv, fetched)
    -- remove from the bag or shelf it really sits in (a Recurse find can return a bagged item)
    local src = nil
    local ok = pcall(function() src = it:getContainer() or from; src:Remove(it); playerInv:addItem(it) end)
    if ok then
        if EmpireAutoChores and EmpireAutoChores.hold then pcall(EmpireAutoChores.hold, it) end   -- taken from base: the auto sort leaves it on you
        local nm = "item"
        pcall(function() nm = it:getDisplayName() end)
        fetched[#fetched+1] = nm
        if fetched.moves then fetched.moves[#fetched.moves + 1] = { it = it, from = src } end
    end
    return ok
end

-- one entry per token: "Base.Jack" (full type) or "Tag.JackTool" (tag)
local function fetchToken(token, playerInv, fetched)
    if not token or token == "" then return end
    token = token:gsub("^%s+", ""):gsub("%s+$", "")
    if token == "" then return end
    if token:sub(1, 4) == "Tag." then
        local tag = token:sub(5)
        local tagObj = toTag(tag)
        if not tagObj then return end
        local have = nil
        pcall(function() have = playerInv:getFirstTagEvalRecurse(tagObj, notBroken) end)
        if have then return end
        local it, from = firstTagFromStorage(tagObj)
        if it then moveToPlayer(it, from, playerInv, fetched) end
    else
        local have = nil
        pcall(function() have = playerInv:getFirstTypeRecurse(token) end)
        if have then return end
        local it, from = firstFromStorage(token)
        if it then moveToPlayer(it, from, playerInv, fetched) end
    end
end

-- full types that satisfy one getItemScripts entry ({item=..., scripts={{script=}|{unknownType=}|{unknownTag=}}})
local function entryTypes(entry)
    local types = {}
    for _, thing in ipairs(entry.scripts or {}) do
        if thing.script then
            local ft = nil
            pcall(function() ft = thing.script:getFullName() end)
            if ft then types[#types + 1] = ft end
        end
    end
    return types
end

-- one tool entry: carried (not broken, `count` of them) or fetched from base, by type then by tag
local function fetchToolEntry(playerInv, entry, fetched)
    local want = entry.item or {}
    local need = tonumber(want.count) or 1
    if need < 1 then need = 1 end
    local types = entryTypes(entry)
    local have = 0
    for _, ft in ipairs(types) do
        local n = 0
        pcall(function() n = playerInv:getCountTypeEvalRecurse(ft, notBroken) or 0 end)
        have = have + n
    end
    if have >= need then return end
    for _, ft in ipairs(types) do
        while have < need do
            local it, from = firstFromStorage(ft)
            if not it or not moveToPlayer(it, from, playerInv, fetched) then break end
            have = have + 1
        end
        if have >= need then return end
    end
end

-- Install / uninstall tools, read exactly where vanilla reads them: the part's install and
-- uninstall tables keep them in tbl.items, and ISVehiclePartMenu.transferRequiredItems resolves
-- each entry through VehicleUtils.getItemScripts. (The old reader looked for a `tools` string no
-- vehicle script has, so the wrench, screwdriver and jack were never fetched.)
-- Only the table the slot needs: a filled slot can only be uninstalled, an empty one installed.
-- Vanilla greys Install / Uninstall at menu build unless the tools are carried, so they are fetched
-- when the menu opens, not when an option is picked.
-- Exported: 48_QuickReplace fetches the same tools for a swap (both tables, after its own gates).
local function slotTables(part)
    local filled = false
    pcall(function() filled = part:getInventoryItem() ~= nil end)
    if filled then return { "uninstall" } end
    return { "install" }
end
local function fetchPartTools(playerObj, part, fetched, which)
    if not (playerObj and part and VehicleUtils and VehicleUtils.getItemScripts) then return end
    local playerInv = playerObj:getInventory()
    for _, tblName in ipairs(which or slotTables(part)) do
        local tbl = part:getTable(tblName)
        if tbl and tbl.items then
            local entries = nil
            pcall(function() entries = VehicleUtils.getItemScripts(tbl.items) end)
            for _, entry in ipairs(entries or {}) do
                pcall(fetchToolEntry, playerInv, entry, fetched)
            end
        end
    end
end
-- returns the fetched names and the moves ({it=, from=} each) so a caller can undo them
function EmpireQoL_FetchPartTools(playerObj, part, which)
    local fetched = { moves = {} }
    fetchPartTools(playerObj, part, fetched, which)
    local moves = fetched.moves
    fetched.moves = nil
    return fetched, moves
end

local function fetchForPart(playerObj, part)
    if not playerObj or not part then return end
    local playerInv = playerObj:getInventory()
    local fetched = {}
    -- telemetry: prove whether the storage source is live at fetch time
    if DEBUG then pcall(function()
        local src = EmpireQoL_BaseContainers(playerObj)
        print("[EmpireQoL] MechanicFromBase: storage source = " .. tostring(src and #src or 0) .. " containers")
    end) end
    -- 1) the replacement part item itself (first acceptable type found in storage),
    --    only when the slot is empty (installing) and you don't already carry one
    pcall(function()
        local types = part:getItemType()
        if types and not types:isEmpty() and not part:getInventoryItem() then
            local carrying = false
            for i = 0, types:size() - 1 do
                local ft = types:get(i)
                local have = nil
                pcall(function() have = playerInv:getFirstTypeRecurse(ft) end)
                if have then carrying = true; break end
            end
            if not carrying then
                for i = 0, types:size() - 1 do
                    local it, from = firstFromStorage(types:get(i))
                    if it then moveToPlayer(it, from, playerInv, fetched); break end
                end
            end
        end
    end)
    -- 2) the tools of the table the slot needs (tbl.items, see fetchPartTools)
    pcall(fetchPartTools, playerObj, part, fetched)
    if #fetched > 0 then
        pcall(function()
            HaloTextHelper.addTextWithArrow(playerObj, "Quartermaster: " .. table.concat(fetched, ", "), "[br/]", false, HaloTextHelper.getColorGreen())
        end)
        print("[EmpireQoL] MechanicFromBase fetched: " .. table.concat(fetched, ", "))
    end
end

-- REPAIR MATERIALS, ON DEMAND. The Repair submenu greys its options against the
-- player's own inventory, so materials must be carried BEFORE the menu opens --
-- but pre-fetching every fixer for every fixing flooded the inventory. Instead:
-- an explicit "Stock repair materials" option per part fetches, on one click,
-- each fixing's global tool + fixers (correct B42 API: getNumberOfUse, fixer
-- types qualified by the fixing's own module). Counts are uses (29 Nov 2026).

-- top up one type until `need` uses are carried; at most maxItems items moved (nil = no cap)
local function stockType(playerInv, ft, need, fetched, maxItems)
    local pulled = 0
    while carriedUses(playerInv, ft) < need and (not maxItems or pulled < maxItems) do
        local it, from = firstFromStorage(ft, usable)
        if not it or not moveToPlayer(it, from, playerInv, fetched) then break end
        pulled = pulled + 1
    end
end

-- one fixing: its global tool plus its fixers (only fixer onlyFixerNum when given)
local function stockFixing(playerInv, fixing, onlyFixerNum, fetched, maxItems)
    local moduleName = nil
    pcall(function() moduleName = fixing:getModule():getName() end)
    local gi = nil
    pcall(function() gi = fixing:getGlobalItem() end)
    if gi then
        local gt, gNeed = nil, 1
        pcall(function() gt = gi:getFixerName() end)
        pcall(function() gNeed = gi:getNumberOfUse() or 1 end)
        if gt and gt ~= "" then
            if gt:sub(1, 4) == "Tag." then fetchToken(gt, playerInv, fetched)
            else stockType(playerInv, gt, gNeed, fetched, 2) end
        end
    end
    local fixers = nil
    pcall(function() fixers = fixing:getFixers() end)
    if not fixers then return end
    for j = 0, fixers:size() - 1 do
        if onlyFixerNum == nil or onlyFixerNum == j then
            local fixer = fixers:get(j)
            local ft, need = nil, 1
            pcall(function() ft = fixer:getFixerName() end)
            pcall(function() need = fixer:getNumberOfUse() or 1 end)
            if ft and ft ~= "" then
                if moduleName and not ft:find("%.", 1, false) then ft = moduleName .. "." .. ft end
                stockType(playerInv, ft, need, fetched, maxItems)
            end
        end
    end
end

local function fetchRepairMaterials(playerObj, part)
    if not playerObj or not part then return end
    local playerInv = playerObj:getInventory()
    local fetched = {}
    pcall(function()
        local invItem = part:getInventoryItem()
        if not invItem then return end
        local fixingList = FixingManager.getFixes(invItem)
        if not fixingList or fixingList:isEmpty() then return end
        for i = 0, fixingList:size() - 1 do
            stockFixing(playerInv, fixingList:get(i), nil, fetched, 4)   -- 4 items per fixer at most: no flood
        end
    end)
    if #fetched > 0 then
        pcall(function()
            HaloTextHelper.addTextWithArrow(playerObj, "Quartermaster: " .. table.concat(fetched, ", "), "[br/]", false, HaloTextHelper.getColorGreen())
        end)
        print("[EmpireQoL] MechanicFromBase repair stock: " .. table.concat(fetched, ", "))
    else
        print("[EmpireQoL] MechanicFromBase repair stock: nothing missing or nothing in base")
        pcall(function()
            HaloTextHelper.addTextWithArrow(playerObj, "Quartermaster: nothing to fetch", "[br/]", false, HaloTextHelper.getColorWhite())
        end)
    end
end

-- BELT for a clicked Repair option: only that fixing's global tool and the clicked fixer.
local function fetchForFix(playerObj, brokenObject, fixingNum, fixerNum)
    local fixing = FixingManager.getFixes(brokenObject):get(fixingNum)
    if not fixing then return end
    local fetched = {}
    stockFixing(playerObj:getInventory(), fixing, fixerNum, fetched, nil)
    if #fetched > 0 then
        pcall(function()
            HaloTextHelper.addTextWithArrow(playerObj, "Quartermaster: " .. table.concat(fetched, ", "), "[br/]", false, HaloTextHelper.getColorGreen())
        end)
        print("[EmpireQoL] MechanicFromBase repair belt: " .. table.concat(fetched, ", "))
    end
end

-- INSTALL ONE TICK LATE: AutoMechanics (active in this save) touches the same
-- mechanics UI. Installing after everyone's OnGameStart means we wrap whatever won.
local function installMechShim()
    if not (ISVehicleMechanics and type(ISVehicleMechanics.doPartContextMenu) == "function") then
        print("[EmpireQoL] MechanicFromBase: ISVehicleMechanics:doPartContextMenu not found -- skipped")
        return
    end
    local orig = ISVehicleMechanics.doPartContextMenu
    ISVehicleMechanics.doPartContextMenu = function(self, part, x, y)
        -- 47_QuickRepair builds this menu off-screen for every damaged part: no fetch,
        -- no autopsy, no extra option there (it fetches its own materials)
        if self.inhibitAutoMechanics_doPartContextMenu then return orig(self, part, x, y) end
        local pid = "?"
        pcall(function() pid = part:getId() end)
        if DEBUG then print("[EmpireQoL] MechanicFromBase: part right-click fired (" .. tostring(pid) .. ")") end
        pcall(function()
            local playerObj = getSpecificPlayer(self.playerNum) or self.chr
            fetchForPart(playerObj, part)
        end)
        -- PART AUTOPSY: the ground truth of why install is or isn't offered
        if DEBUG then pcall(function()
            local playerObj = getSpecificPlayer(self.playerNum) or self.chr
            local inv = playerObj:getInventory()
            local hasInstall, canInst, slotItem = false, nil, "empty"
            pcall(function() hasInstall = part:getTable("install") ~= nil end)
            pcall(function() canInst = part:getVehicle():canInstallPart(playerObj, part) end)
            pcall(function() local ii = part:getInventoryItem(); if ii then slotItem = ii:getFullType() end end)
            print("[EmpireQoL] PART AUTOPSY (" .. tostring(pid) .. "): installTable=" .. tostring(hasInstall)
                .. " canInstallPart=" .. tostring(canInst) .. " slot=" .. slotItem)
            local types = nil
            pcall(function() types = part:getItemType() end)
            if types and not types:isEmpty() then
                for i = 0, types:size() - 1 do
                    local ft = tostring(types:get(i))
                    local n, conds = 0, ""
                    pcall(function()
                        local list = inv:getAllTypeRecurse(ft)
                        if list then
                            n = list:size()
                            for j = 0, n - 1 do
                                conds = conds .. " cond=" .. tostring(list:get(j):getCondition())
                            end
                        end
                    end)
                    print("[EmpireQoL]   slot accepts: " .. ft .. " | carried x" .. n .. conds)
                end
            else
                print("[EmpireQoL]   slot accepts: (no itemTypes)")
            end
        end) end
        local r = orig(self, part, x, y)
        -- inject "Stock repair materials" when this part has any fixing recipes
        pcall(function()
            local playerObj = getSpecificPlayer(self.playerNum) or self.chr
            local invItem = part:getInventoryItem()
            if playerObj and invItem and self.context then
                local fixingList = FixingManager.getFixes(invItem)
                if fixingList and not fixingList:isEmpty() then
                    self.context:addOption("Empire: Stock repair materials", playerObj, fetchRepairMaterials, part)
                end
            end
        end)
        return r
    end
    -- BELT: when a specific repair IS clickable, top up that exact fixing from
    -- base before the action validates (covers a global tool sitting in base).
    if ISInventoryPaneContextMenu and type(ISInventoryPaneContextMenu.onFix) == "function" then
        local prevFix = ISInventoryPaneContextMenu.onFix
        ISInventoryPaneContextMenu.onFix = function(brokenObject, player, fixingNum, fixerNum, vehiclePart, ...)
            pcall(function()
                if vehiclePart and brokenObject then
                    local playerObj = getSpecificPlayer(player)
                    if playerObj then fetchForFix(playerObj, brokenObject, fixingNum, fixerNum) end
                end
            end)
            return prevFix(brokenObject, player, fixingNum, fixerNum, vehiclePart, ...)
        end
        print("[EmpireQoL] MechanicFromBase: onFix belt armed")
    end
    print("[EmpireQoL] MechanicFromBase v3 active: right-click = part + tools only; repair materials via explicit menu option")
end

-- ATA / tsarslib TUNING window: it keeps its own container list (containerListLua,
-- inventory + open loot windows only). Append base storage after its own gather, so
-- HasAllRequiredItems and the ingredient panel see the whole base.
-- 29 Nov 2026: tsarslib calls getContainers on EVERY render frame. The base list is now read
-- once per window open (setVisible(true)), with a 30 s backstop while it stays open, and the
-- dedupe only looks at the window's own short list. One print per window open.
local TUNE_TTL_MS = 30000

local function tuningBase(self)
    local now = getTimestampMs()
    local list = self._empireBase
    if list == nil or (now - (self._empireBaseAt or 0)) > TUNE_TTL_MS then
        list = EmpireQoL_BaseContainers(self.character) or false
        local set = {}
        if list then for i = 1, #list do set[list[i]] = true end end
        self._empireBase, self._empireBaseSet, self._empireBaseAt = list, set, now
    end
    return list
end

local function appendBase(self)
    local cl = self.containerListLua
    if not cl then return end
    local extra = tuningBase(self)
    local noted = self._empireBaseNoted
    if not extra then
        if not noted then
            self._empireBaseNoted = true
            print("[EmpireQoL] TuningFromBase: storage source = 0 containers")
        end
        return
    end
    -- the window's own list is short (inventory + loot backpacks): mark the base boxes already in it
    local set, dup, nDup = self._empireBaseSet, self._empireDup, 0
    if not dup then dup = {}; self._empireDup = dup end
    for i = 1, #cl do
        local c = cl[i]
        if set[c] then dup[c] = true; nDup = nDup + 1 end
    end
    local added = 0
    for i = 1, #extra do
        local c = extra[i]
        if c and not dup[c] then cl[#cl + 1] = c; added = added + 1 end
    end
    if nDup > 0 then for k in pairs(dup) do dup[k] = nil end end
    if not noted then
        self._empireBaseNoted = true
        print("[EmpireQoL] TuningFromBase: +" .. added .. " storage containers visible to tuning window")
    end
end

local function installTuningShim()
    if not (ISVehicleTuning2 and type(ISVehicleTuning2.getContainers) == "function") then
        print("[EmpireQoL] TuningFromBase: ISVehicleTuning2 not present -- skipped")
        return
    end
    local orig = ISVehicleTuning2.getContainers
    ISVehicleTuning2.getContainers = function(self, ...)
        local r = orig(self, ...)
        pcall(appendBase, self)
        return r
    end
    -- a fresh read each time the window opens (it is one persistent window per player)
    if type(ISVehicleTuning2.setVisible) == "function" then
        local prevVis = ISVehicleTuning2.setVisible
        ISVehicleTuning2.setVisible = function(self, bVisible, ...)
            if bVisible then self._empireBase = nil; self._empireBaseNoted = nil end
            return prevVis(self, bVisible, ...)
        end
    end
    print("[EmpireQoL] TuningFromBase active: ATA tuning window sees base storage")
end

-- TUNING QUARTERMASTER: the window counts materials against base storage (shim
-- above), but onInstallPart fetches through ISInventoryTransferAction, which
-- range-validates the source container -- far shelves fail SILENTLY and the
-- install starves. So on install click, BEFORE the mod's own transfer pass,
-- instant-pull the recipe's use+tools items (fullType or tag match) from base
-- storage into the player. The mod's transferItems then finds them already on
-- the player and skips its transfers.
local function installTuningQuartermaster()
    if not (ISVehicleTuning2 and type(ISVehicleTuning2.onInstallPart) == "function") then
        print("[EmpireQoL] TuningQM: ISVehicleTuning2.onInstallPart not found -- skipped")
        return
    end
    local function tagOf(itemTag)
        local t = nil
        if itemTag then pcall(function() t = ItemTag.get(ResourceLocation.of(itemTag)) end) end
        return t
    end
    local function pullList(player, list, fetched)
        if not list then return end
        local inv = player:getInventory()
        local src = EmpireQoL_BaseContainers(player)
        if not src or #src == 0 then return end
        for _, req in pairs(list) do
            local fullType, need = req.fullType, req.count or 1
            local tagObj = tagOf(req.itemTag)
            local have = 0
            if fullType then pcall(function() have = inv:getAllTypeRecurse(fullType):size() end) end
            if have == 0 and tagObj then
                pcall(function()   -- the 3-argument form vanilla calls (ISWorldObjectContextMenu)
                    local found = ArrayList.new()
                    inv:getAllTagEvalRecurse(tagObj, notBroken, found)
                    have = found:size()
                end)
            end
            local missing = need - have
            while missing > 0 do
                local got, from = nil, nil
                for _, c in ipairs(src) do
                    pcall(function()
                        local items = c:getItems()
                        for i = 0, items:size() - 1 do
                            local it = items:get(i)
                            if it then
                                local ok = false
                                if fullType then pcall(function() ok = it:getFullType() == fullType end) end
                                if not ok and tagObj then pcall(function() ok = it:hasTag(tagObj) end) end
                                if ok and notBroken(it) then got = it; from = c; break end   -- never a broken tool
                            end
                        end
                    end)
                    if got then break end
                end
                if not got then break end
                local ok2 = pcall(function() from:Remove(got); inv:addItem(got) end)
                if not ok2 then break end
                if EmpireAutoChores and EmpireAutoChores.hold then pcall(EmpireAutoChores.hold, got) end   -- taken from base: the auto sort leaves it on you
                local nm = fullType or req.itemTag or "?"
                pcall(function() nm = got:getDisplayName() end)
                fetched[#fetched + 1] = nm
                missing = missing - 1
            end
        end
    end
    local prev = ISVehicleTuning2.onInstallPart
    ISVehicleTuning2.onInstallPart = function(self, button, ...)
        pcall(function()
            print("[EmpireQoL] TuningQM: install click received")
            local player = self.character
            local box = self.getRecipeListBox and self:getRecipeListBox()
            local RecipeItem = box and box.items and box.items[box.selected] and box.items[box.selected].item
            if not RecipeItem then
                print("[EmpireQoL] TuningQM: selected recipe did not resolve (listbox state) -- fetch skipped")
            else
                local valid = nil
                pcall(function() valid = self:IsRecipeValid(RecipeItem) end)
                print("[EmpireQoL] TuningQM: recipe '" .. tostring(RecipeItem.name or RecipeItem.partName or "?")
                    .. "' type=" .. tostring(RecipeItem.type)
                    .. " IsRecipeValid=" .. tostring(valid)
                    .. (RecipeItem.error and (" | error: " .. tostring(RecipeItem.error)) or ""))
            end
            if player and RecipeItem then
                local fetched = {}
                pullList(player, RecipeItem.use, fetched)
                pullList(player, RecipeItem.tools, fetched)
                if #fetched > 0 then
                    pcall(function()
                        HaloTextHelper.addTextWithArrow(player, "Quartermaster: " .. table.concat(fetched, ", "), "[br/]", true, HaloTextHelper.getColorGreen())
                    end)
                    print("[EmpireQoL] TuningQM: quartermaster fetched " .. #fetched .. " item(s) for tuning install")
                    pcall(function() if EmpireBaseCache and EmpireBaseCache.invalidate then EmpireBaseCache.invalidate() end end)
                else
                    print("[EmpireQoL] TuningQM: install click, nothing to fetch (already carried or not in base)")
                end
            end
        end)
        return prev(self, button, ...)
    end
    print("[EmpireQoL] TuningQM: install-click quartermaster armed (ISVehicleTuning2.onInstallPart)")
end

-- WHY-DISABLED REPORTER: tsarslib sets craftOneButton.enable = RecipeItem.available
-- every render, and three gates inside IsRecipeValid (recipe not learned, skill
-- too low, missing items) return false WITHOUT setting any error text -- the
-- click just dies on a dead button with green ingredients still showing. This
-- watches the selected recipe after each render and, once per selection,
-- prints + halos exactly which gate said no.
local function installTuningWhyDisabled()
    if not (ISVehicleTuning2 and type(ISVehicleTuning2.render) == "function") then
        print("[EmpireQoL] TuningWhy: ISVehicleTuning2.render not found -- skipped")
        return
    end
    local function diagnose(self, RecipeItem)
        local out = {}
        if RecipeItem.recipeNotLearn and RecipeItem.recipeNotLearn ~= "" then
            out[#out + 1] = "recipe NOT LEARNED (need: " .. tostring(RecipeItem.recipeNotLearn) .. ")"
        end
        local part = nil
        pcall(function() part = self.vehicle:getPartById(RecipeItem.partName) end)
        if not part then
            out[#out + 1] = "vehicle has no part slot '" .. tostring(RecipeItem.partName) .. "'"
        elseif RecipeItem.type == "install" then
            if RecipeItem.requireModel then
                local m = nil
                pcall(function()
                    local md = part:getModData()
                    m = md.tuning2 and md.tuning2.model
                end)
                if m ~= RecipeItem.requireModel then
                    out[#out + 1] = "needs base model '" .. tostring(RecipeItem.requireModel)
                        .. "' first (slot has '" .. tostring(m) .. "')"
                end
            else
                local ii = nil
                pcall(function() ii = part:getInventoryItem() end)
                if ii then out[#out + 1] = "slot already occupied -- uninstall the current part first" end
            end
        end
        if RecipeItem.skills then
            for perkName, perkLevel in pairs(RecipeItem.skills) do
                local have = 0
                pcall(function()
                    local perk = Perks.FromString(perkName)
                    if perk then have = self.character:getPerkLevel(perk) end
                end)
                if have < perkLevel then
                    out[#out + 1] = "SKILL " .. tostring(perkName) .. " " .. have .. "/" .. perkLevel
                end
            end
        end
        local hasAll = true
        pcall(function() hasAll = self:HasAllRequiredItems(RecipeItem) end)
        if not hasAll then
            local miss = {}
            local inv = self.character:getInventory()
            for _, list in ipairs({ RecipeItem.use, RecipeItem.tools }) do
                if list then
                    for _, req in pairs(list) do
                        local need = req.count or 1
                        local have = 0
                        if req.fullType then
                            pcall(function() have = inv:getAllTypeRecurse(req.fullType):size() end)
                        end
                        if have < need then
                            miss[#miss + 1] = tostring(req.fullType or req.itemTag or "?") .. " " .. have .. "/" .. need .. " carried"
                        end
                    end
                end
            end
            out[#out + 1] = "required-items gate failed"
                .. (#miss > 0 and (": " .. table.concat(miss, ", ")) or "")
        end
        local driving = false
        pcall(function() driving = self.character:isDriving() end)
        if driving then out[#out + 1] = "player is driving" end
        if RecipeItem.error then out[#out + 1] = "mod error: " .. tostring(RecipeItem.error) end
        if #out == 0 then out[#out + 1] = "no gate identified -- available flag stale (report this)" end
        return table.concat(out, " | ")
    end
    -- runs after every render frame: compare the raw selection first, build nothing until it changes
    local function whyCheck(self)
        -- one-shot heartbeat per window: proves this hook sees the window
        -- King is actually clicking in (two tsarslib copies are installed;
        -- if the Modification window is another class, this never prints)
        if not self._empireWhySeen then
            self._empireWhySeen = true
            print("[EmpireQoL] TuningWhy: tuning window render observed -- hook is on the live class")
        end
        local box = self.getRecipeListBox and self:getRecipeListBox()
        local sel = box and box.selected
        local it = sel and box.items and box.items[sel]
        local RecipeItem = it and it.item
        if not RecipeItem or RecipeItem.type == "fake" then return end
        local avail = RecipeItem.available
        if self._empireWhySet and self._empireWhySel == sel and self._empireWhyAvail == avail then return end
        self._empireWhySet, self._empireWhySel, self._empireWhyAvail = true, sel, avail
        -- non-recipe rows (e.g. category headers) have no recipe fields:
        -- report their shape once instead of mis-diagnosing them
        if RecipeItem.partName == nil and RecipeItem.type == nil then
            local keys = {}
            pcall(function()
                for k in pairs(RecipeItem) do
                    keys[#keys + 1] = tostring(k)
                    if #keys >= 8 then break end
                end
            end)
            print("[EmpireQoL] TuningWhy: selected row is not a recipe (keys: " .. table.concat(keys, ",") .. ")")
            return
        end
        -- nil counts as disabled: the button gate is enable=available,
        -- and nil disables it exactly like false while dodging ==false
        if not avail then
            local why = diagnose(self, RecipeItem)
            print("[EmpireQoL] TuningWhy: '" .. tostring(RecipeItem.itemName or RecipeItem.partName or "?")
                .. "' DISABLED (available=" .. tostring(avail) .. ") -- " .. why)
            pcall(function()
                HaloTextHelper.addTextWithArrow(self.character, "Tuning blocked: " .. why, "[br/]", false, HaloTextHelper.getColorRed())
            end)
        end
    end
    local prevRender = ISVehicleTuning2.render
    ISVehicleTuning2.render = function(self, ...)
        local r = prevRender(self, ...)
        pcall(whyCheck, self)
        return r
    end
    print("[EmpireQoL] TuningWhy: disabled-button reporter armed (render hook, one-shot per selection)")
end

Events.OnGameStart.Add(function()
    local installed = false
    local function install()
        if installed then return end
        installed = true
        Events.OnTick.Remove(install)
        installMechShim()
        installTuningShim()
        installTuningQuartermaster()
        installTuningWhyDisabled()
    end
    Events.OnTick.Add(install)
end)
