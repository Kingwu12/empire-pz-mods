-- EmpireQoL :: 47_QuickRepair.lua
--
-- One-click Empire workshop repair. This is deliberately NOT a wrapper around
-- the vanilla/VRO timed actions: those require concrete items in the player's
-- inventory and are designed for one manual repair at a time. Batching them
-- made the first action consume a shared bundle and invalidated the rest.
--
-- The workshop path indexes the base once, considers exact compatible spares
-- plus every VRO/vanilla repair option, globally allocates scarce stock, then
-- commits the whole plan directly from source boxes. Nothing enters the player
-- inventory, no timed action is queued, and no OnTick watcher is installed.

local TARGET_CONDITION = 100
local MAX_PLAN_STEPS = 192
local DEBUG = false

local VRO = nil
pcall(function() VRO = require "VRO/Core" end)

local function call(obj, name, default, ...)
    if not obj or type(obj[name]) ~= "function" then return default end
    local ok, value = pcall(obj[name], obj, ...)
    if ok then return value end
    return default
end

local function qualify(ft, moduleName)
    if not ft or ft == "" then return nil end
    ft = tostring(ft)
    if ft:find(".", 1, true) then return ft end
    return (moduleName or "Base") .. "." .. ft
end

local function itemType(it)
    return call(it, "getFullType", nil)
end

local function isDrainable(it)
    local ok, value = pcall(instanceof, it, "DrainableComboItem")
    return ok and value == true
end

local function usesOf(it)
    if isDrainable(it) then
        local n = tonumber(call(it, "getCurrentUses", 0)) or 0
        return math.max(0, n)
    end
    return 1
end

local function usable(it)
    return it and usesOf(it) > 0 and call(it, "isBroken", false) ~= true
end

local function listSize(list)
    return list and tonumber(call(list, "size", 0)) or 0
end

local function listGet(list, i)
    return call(list, "get", nil, i)
end

local function baseContainers(playerObj)
    local cache = nil
    if EmpireBaseCache and EmpireBaseCache.get then
        local ok, value = pcall(EmpireBaseCache.get)
        if ok then cache = value end
    end
    if cache and cache.containers and #cache.containers > 0 then
        return cache.containers, "base " .. tostring(cache.name or "storage")
    end
    local containers = nil
    if EmpireQoL_BaseContainers then
        local ok, value = pcall(EmpireQoL_BaseContainers, playerObj)
        if ok then containers = value end
    end
    return containers or {}, "nearby storage"
end

local function newStock(playerObj)
    local containers, source = baseContainers(playerObj)
    return {
        containers = containers,
        source = source,
        entries = {},
        total = {},
        remaining = {},
        loaded = {},
        tagTypes = {},
    }
end

-- Lazy per-type index. Recipes name a bounded set of item types, so this avoids
-- recursively materialising every unrelated item in a large base.
local function loadType(stock, ft)
    if not ft then return {} end
    if stock.loaded[ft] then return stock.entries[ft] or {} end
    stock.loaded[ft] = true
    local entries, seen, total = {}, {}, 0
    for _, root in ipairs(stock.containers) do
        local list = nil
        pcall(function() list = root:getAllTypeRecurse(ft) end)
        if list then
            for i = 0, listSize(list) - 1 do
                local it = listGet(list, i)
                if it and not seen[it] and usesOf(it) > 0 then
                    seen[it] = true
                    local from = call(it, "getContainer", nil) or root
                    local n = usesOf(it)
                    entries[#entries + 1] = { item = it, from = from, uses = n }
                    total = total + n
                end
            end
        end
    end
    stock.entries[ft], stock.total[ft], stock.remaining[ft] = entries, total, total
    return entries
end

local function available(stock, ft)
    loadType(stock, ft)
    return stock.remaining[ft] or 0
end

local function toolAvailable(stock, ft, need)
    need = tonumber(need) or 1
    for _, entry in ipairs(loadType(stock, ft)) do
        if usable(entry.item) and entry.uses >= need then return true end
    end
    return false
end

local function tagObject(name)
    local tag = nil
    pcall(function()
        local key = tostring(name)
        if not key:find(":", 1, true) then key = "base:" .. key end
        tag = ItemTag.get(ResourceLocation.of(key))
    end)
    return tag
end

local function scriptFullType(scriptItem)
    local ft = call(scriptItem, "getFullName", nil)
    if ft then return ft end
    local moduleName = call(scriptItem, "getModuleName", nil)
    local name = call(scriptItem, "getName", nil)
    if moduleName and name then return tostring(moduleName) .. "." .. tostring(name) end
    return nil
end

local function typesForTag(stock, tagName)
    local key = tostring(tagName or "")
    if stock.tagTypes[key] then return stock.tagTypes[key] end
    local out, seen = {}, {}
    local tag = tagObject(tagName)
    local scripts = nil
    pcall(function()
        local sm = ScriptManager and ScriptManager.instance
        if sm and sm.getItemsTag then scripts = sm:getItemsTag(tag)
        elseif sm and sm.getAllItemsWithTag then scripts = sm:getAllItemsWithTag(tag) end
    end)
    if scripts then
        for i = 0, listSize(scripts) - 1 do
            local ft = scriptFullType(listGet(scripts, i))
            if ft and not seen[ft] then seen[ft] = true; out[#out + 1] = ft end
        end
    end
    -- Test doubles and older builds may not expose ScriptManager tag lookup.
    if #out == 0 and tag then
        for _, root in ipairs(stock.containers) do
            local got = nil
            pcall(function() got = root:getFirstTagEvalRecurse(tag, usable) end)
            local ft = got and itemType(got) or nil
            if ft and not seen[ft] then seen[ft] = true; out[#out + 1] = ft end
        end
    end
    stock.tagTypes[key] = out
    return out
end

local function specTags(spec)
    if type(spec) ~= "table" then return nil end
    if type(spec.tags) == "table" then return spec.tags end
    if spec.tag then return { spec.tag } end
    return nil
end

-- Consumable tags choose the concrete type with the largest stock-to-cost
-- ratio. That is how abundant scrap wins over a rare sheet when it is the more
-- sensible whole-base allocation.
local function resolveSpec(stock, spec, reserved, consume)
    if type(spec) == "string" then spec = { item = spec } end
    if type(spec) ~= "table" then return nil end
    local need = math.max(1, tonumber(spec.uses) or 1)
    if spec.item then
        local ft = tostring(spec.item)
        local free = available(stock, ft) - (reserved[ft] or 0)
        if consume then
            if free >= need then return ft, need end
        elseif toolAvailable(stock, ft, need) then
            return ft, need
        end
        return nil
    end
    local best, bestRatio = nil, -1
    for _, tag in ipairs(specTags(spec) or {}) do
        for _, ft in ipairs(typesForTag(stock, tag)) do
            local free = available(stock, ft) - (reserved[ft] or 0)
            if consume then
                local ratio = free / need
                if free >= need and ratio > bestRatio then best, bestRatio = ft, ratio end
            elseif toolAvailable(stock, ft, need) then
                local ratio = available(stock, ft) / need
                if ratio > bestRatio then best, bestRatio = ft, ratio end
            end
        end
    end
    return best, need
end

local function addCost(costs, ft, uses)
    costs[ft] = (costs[ft] or 0) + (tonumber(uses) or 0)
end

local function normalizeGlobals(fixer, recipe)
    local list = (fixer and fixer.globalItems) or (recipe and recipe.globalItems)
    if type(list) == "table" then return list[1] and list or { list } end
    local one = (fixer and fixer.globalItem) or (recipe and recipe.globalItem)
    return one and { one } or {}
end

local function mergedEquip(fixer, recipe)
    local out = {}
    local a, b = fixer and fixer.equip or nil, recipe and recipe.equip or nil
    for _, key in ipairs({ "primary", "secondary", "wear", "primaryTag", "secondaryTag", "wearTag" }) do
        out[key] = (a and a[key]) or (b and b[key])
    end
    return out
end

local function vroExpandRequire(entry, out, seen)
    seen = seen or {}
    if type(entry) == "string" then
        if entry:sub(1, 1) == "@" then
            local name = entry:sub(2)
            if name ~= "" and not seen[name] and VRO and type(VRO.PartLists) == "table" then
                seen[name] = true
                for _, value in ipairs(VRO.PartLists[name] or {}) do out[value] = true end
            end
        else
            out[entry] = true
        end
    elseif type(entry) == "table" then
        local listName = entry.list or entry.requireList
        if listName then vroExpandRequire("@" .. tostring(listName), out, seen)
        else for i = 1, #entry do vroExpandRequire(entry[i], out, seen) end end
    end
end

local function vroRecipesFor(ft, pid)
    local matches = {}
    if not (VRO and type(VRO.Recipes) == "table") then return matches end
    for _, recipe in ipairs(VRO.Recipes) do
        local set = {}
        vroExpandRequire(recipe.require, set)
        if type(recipe.requireLists) == "string" then
            vroExpandRequire("@" .. recipe.requireLists, set)
        elseif type(recipe.requireLists) == "table" then
            for _, name in ipairs(recipe.requireLists) do vroExpandRequire("@" .. tostring(name), set) end
        end
        if (ft and set[ft]) or (pid and set[pid]) then matches[#matches + 1] = recipe end
    end
    return matches
end

local function vehicleFixings(item)
    local list = nil
    if CleanUI_FixingHelper and CleanUI_FixingHelper.getSafeFixes then
        pcall(function() list = CleanUI_FixingHelper.getSafeFixes(item) end)
    end
    if not list and FixingManager and FixingManager.getFixes then
        pcall(function() list = FixingManager.getFixes(item) end)
    end
    return list
end

-- Templates describe requirements without reserving a concrete tag alternative.
local function templatesFor(partState, playerObj)
    local item, pid, ft = partState.item, partState.pid, partState.ft
    if not item then return {} end
    local out = {}
    local matched = vroRecipesFor(ft, pid)
    for _, recipe in ipairs(matched) do
        for index, fixer in ipairs(recipe.fixers or {}) do
            if fixer and fixer.item then
                local costs = { { item = fixer.item, uses = fixer.uses or 1 } }
                local tools = {}
                for _, global in ipairs(normalizeGlobals(fixer, recipe)) do
                    if global.consume == false then tools[#tools + 1] = global
                    else costs[#costs + 1] = global end
                end
                local equip = mergedEquip(fixer, recipe)
                for _, key in ipairs({ "primary", "secondary", "wear" }) do
                    if equip[key] then tools[#tools + 1] = equip[key] end
                end
                for _, key in ipairs({ "primaryTag", "secondaryTag", "wearTag" }) do
                    if equip[key] then tools[#tools + 1] = { tag = equip[key] } end
                end
                local base = index == 1 and 50 or (index == 2 and 20 or 10)
                out[#out + 1] = {
                    kind = "VRO",
                    label = tostring(recipe.name or "VRO repair") .. " via " .. tostring(fixer.item),
                    costSpecs = costs,
                    toolSpecs = tools,
                    percent = math.max(1, base * (tonumber(recipe.conditionModifier) or 1)),
                }
            end
        end
    end

    -- VRO is authoritative for a part it matches. Never fall through to its
    -- compatibility FixingManager recipes; that was a false-success path.
    if #matched > 0 then return out end

    local fixes = vehicleFixings(item)
    for i = 0, listSize(fixes) - 1 do
        local fixing = listGet(fixes, i)
        local moduleName = nil
        pcall(function() moduleName = fixing:getModule():getName() end)
        local global = call(fixing, "getGlobalItem", nil)
        local globalSpec = nil
        if global then
            globalSpec = {
                item = qualify(call(global, "getFixerName", nil), moduleName),
                uses = call(global, "getNumberOfUse", 1),
            }
        end
        local fixers = call(fixing, "getFixers", nil)
        for j = 0, listSize(fixers) - 1 do
            local fixer = listGet(fixers, j)
            local fixerFt = qualify(call(fixer, "getFixerName", nil), moduleName)
            if fixerFt then
                local gain = 10
                pcall(function() gain = tonumber(FixingManager.getCondRepaired(item, playerObj, fixing, fixer)) or 10 end)
                local costs = { { item = fixerFt, uses = call(fixer, "getNumberOfUse", 1) } }
                if globalSpec and globalSpec.item then costs[#costs + 1] = globalSpec end
                out[#out + 1] = {
                    kind = "vanilla",
                    label = "vanilla repair via " .. fixerFt,
                    costSpecs = costs,
                    toolSpecs = {},
                    points = math.max(1, math.floor(gain)),
                }
            end
        end
    end
    return out
end

local function materialize(stock, template)
    local costs = {}
    for _, spec in ipairs(template.costSpecs or {}) do
        local ft, need = resolveSpec(stock, spec, costs, true)
        if not ft then return nil end
        addCost(costs, ft, need)
        if costs[ft] > available(stock, ft) then return nil end
    end
    for _, spec in ipairs(template.toolSpecs or {}) do
        if not resolveSpec(stock, spec, {}, false) then return nil end
    end
    return costs
end

local function partPriority(pid)
    local id = tostring(pid or ""):lower()
    if id:find("engine", 1, true) then return 12 end
    if id:find("brake", 1, true) or id:find("tire", 1, true) or id:find("wheel", 1, true) then return 10 end
    if id:find("gastank", 1, true) or id:find("gas_tank", 1, true) then return 9 end
    if id:find("suspension", 1, true) then return 8 end
    if id:find("battery", 1, true) then return 7 end
    if id:find("muffler", 1, true) then return 5 end
    if id:find("windshield", 1, true) or id:find("window", 1, true) or id:find("door", 1, true) then return 3 end
    return 2
end

local function gainFor(template, condition)
    local missing = TARGET_CONDITION - condition
    if missing <= 0 then return 0 end
    if template.points then return math.min(missing, template.points) end
    local gain = math.floor(missing * ((template.percent or 10) / 100) + 0.5)
    return math.min(missing, math.max(1, gain))
end

local function scarcity(stock, costs)
    local value = 0
    for ft, need in pairs(costs) do value = value + need / math.max(1, available(stock, ft)) end
    return value
end

local function compatibleTypes(part)
    local out = {}
    local types = call(part, "getItemType", nil)
    for i = 0, listSize(types) - 1 do out[#out + 1] = tostring(listGet(types, i)) end
    return out
end

local function bestSpare(stock, partState, reservedItems)
    if partState.replacement then return nil end
    local best = nil
    for _, ft in ipairs(compatibleTypes(partState.part)) do
        local count = 0
        for _, entry in ipairs(loadType(stock, ft)) do
            if not reservedItems[entry.item] then count = count + 1 end
        end
        for _, entry in ipairs(loadType(stock, ft)) do
            if not reservedItems[entry.item] then
                local cond = tonumber(call(entry.item, "getCondition", 0)) or 0
                local gain = cond - partState.condition
                if gain > 0 then
                    local score = gain / (0.25 + (1 / math.max(1, count)))
                    if not best or score > best.rawScore then
                        best = { item = entry.item, from = entry.from, ft = ft, condition = cond,
                                 gain = gain, rawScore = score, available = count }
                    end
                end
            end
        end
    end
    return best
end

local function readParts(vehicle)
    local parts = {}
    local count = tonumber(call(vehicle, "getPartCount", 0)) or 0
    for i = 0, count - 1 do
        local part = call(vehicle, "getPartByIndex", nil, i)
        if part then
            local item = call(part, "getInventoryItem", nil)
            local pid = tostring(call(part, "getId", "part"))
            local condition = item and (tonumber(call(part, "getCondition", 0)) or 0) or 0
            parts[#parts + 1] = {
                part = part,
                pid = pid,
                item = item,
                ft = item and itemType(item) or nil,
                condition = condition,
                initial = condition,
                priority = partPriority(pid),
            }
        end
    end
    return parts
end

local function refreshTemplates(partState, playerObj)
    partState.templates = templatesFor(partState, playerObj)
end

-- Greedy re-scoring is intentional: after every proposed spend, scarcity
-- changes, so the next sheet may be saved for brakes while common scrap fixes a
-- door. Compatible spares compete in the same plan instead of running first.
local function buildPlan(stock, parts, playerObj)
    local plan = { steps = {}, costs = {}, replacements = {}, reservedItems = {}, capped = false }
    for _, p in ipairs(parts) do refreshTemplates(p, playerObj) end

    for _ = 1, MAX_PLAN_STEPS do
        local best = nil
        for _, p in ipairs(parts) do
            if p.condition < TARGET_CONDITION then
                for _, template in ipairs(p.templates or {}) do
                    local costs = materialize(stock, template)
                    if costs then
                        local gain = gainFor(template, p.condition)
                        local score = p.priority * gain * (1 + (TARGET_CONDITION - p.condition) / 100)
                            / (0.25 + scarcity(stock, costs))
                        if gain > 0 and (not best or score > best.score) then
                            best = { kind = "repair", partState = p, template = template,
                                     costs = costs, gain = gain, score = score }
                        end
                    end
                end
                local spare = bestSpare(stock, p, plan.reservedItems)
                if spare then
                    local score = p.priority * spare.rawScore
                        * (1 + (TARGET_CONDITION - p.condition) / 100)
                    if not best or score > best.score then
                        best = { kind = "replace", partState = p, spare = spare,
                                 gain = spare.gain, score = score }
                    end
                end
            end
        end
        if not best then return plan end

        local p = best.partState
        if best.kind == "replace" then
            plan.reservedItems[best.spare.item] = true
            plan.replacements[#plan.replacements + 1] = { partState = p, spare = best.spare }
            stock.remaining[best.spare.ft] = math.max(0, available(stock, best.spare.ft) - usesOf(best.spare.item))
            p.replacement = best.spare
            p.item, p.ft, p.condition = best.spare.item, best.spare.ft, best.spare.condition
            refreshTemplates(p, playerObj)
        else
            for ft, need in pairs(best.costs) do
                stock.remaining[ft] = available(stock, ft) - need
                addCost(plan.costs, ft, need)
            end
            p.condition = math.min(TARGET_CONDITION, p.condition + best.gain)
            plan.steps[#plan.steps + 1] = {
                partState = p,
                label = best.template.label,
                gain = best.gain,
                costs = best.costs,
            }
        end
    end
    plan.capped = true
    return plan
end

local function selectConsumption(stock, costs, excluded)
    local selected = {}
    for ft, need0 in pairs(costs) do
        local need = need0
        for _, entry in ipairs(loadType(stock, ft)) do
            if need <= 0 then break end
            if not excluded[entry.item] and usesOf(entry.item) > 0 then
                local take = math.min(need, usesOf(entry.item))
                selected[#selected + 1] = { item = entry.item, from = entry.from, ft = ft,
                                           take = take, beforeUses = usesOf(entry.item) }
                need = need - take
            end
        end
        if need > 0 then return nil, "stock changed while planning: " .. tostring(ft) end
    end
    return selected
end

local function setDrainableUses(item, uses)
    local delta = tonumber(call(item, "getUseDelta", 0)) or 0
    if delta <= 0 or type(item.setUsedDelta) ~= "function" then return false end
    item:setUsedDelta(math.max(0, uses) * delta)
    if type(item.syncItemFields) == "function" then item:syncItemFields() end
    return true
end

local function rollbackConsumption(journal)
    for i = #journal, 1, -1 do
        local rec = journal[i]
        pcall(function()
            if rec.drainable then
                if rec.removed then rec.from:addItem(rec.item) end
                setDrainableUses(rec.item, rec.beforeUses)
            elseif rec.removed then
                rec.from:addItem(rec.item)
            end
        end)
    end
end

local function consumeSelected(selected)
    local journal = {}
    for _, take in ipairs(selected) do
        local rec = { item = take.item, from = take.from, beforeUses = take.beforeUses,
                      drainable = isDrainable(take.item), removed = false }
        journal[#journal + 1] = rec
        local ok = pcall(function()
            if rec.drainable then
                local left = take.beforeUses - take.take
                assert(setDrainableUses(take.item, left), "cannot set drainable uses")
                if left <= 0 then rec.from:Remove(take.item); rec.removed = true end
            else
                rec.from:Remove(take.item); rec.removed = true
            end
        end)
        if not ok then rollbackConsumption(journal); return false, "storage consume failed" end
    end
    return true, journal
end

local function installReplacement(vehicle, replacement, playerObj, journal)
    local p, spareRec = replacement.partState, replacement.spare
    local part, spare, source = p.part, spareRec.item, spareRec.from
    local old = call(part, "getInventoryItem", nil)
    local entry = { part = part, spare = spare, source = source, old = old, removed = false, oldStored = false }
    journal[#journal + 1] = entry
    local ok = pcall(function()
        source:Remove(spare); entry.removed = true
        if old then
            if type(old.setItemCapacity) == "function" then
                old:setItemCapacity(call(part, "getContainerContentAmount", 0))
            end
            part:setInventoryItem(nil)
            local uninstall = call(part, "getTable", nil, "uninstall")
            if uninstall and uninstall.complete and VehicleUtils and VehicleUtils.callLua then
                VehicleUtils.callLua(uninstall.complete, vehicle, part, old)
            end
            source:addItem(old); entry.oldStored = true
        end
        local mechanics = 0
        pcall(function() mechanics = playerObj:getPerkLevel(Perks.Mechanics) end)
        part:setInventoryItem(spare, mechanics)
        local install = call(part, "getTable", nil, "install")
        if install and install.complete and VehicleUtils and VehicleUtils.callLua then
            VehicleUtils.callLua(install.complete, vehicle, part)
        end
    end)
    return ok
end

local function rollbackReplacements(journal)
    for i = #journal, 1, -1 do
        local rec = journal[i]
        pcall(function()
            rec.part:setInventoryItem(nil)
            if rec.oldStored then rec.source:Remove(rec.old) end
            if rec.old then rec.part:setInventoryItem(rec.old) end
            if rec.removed then rec.source:addItem(rec.spare) end
        end)
    end
end

local function persistPart(vehicle, part, condition)
    part:setCondition(condition)
    local item = call(part, "getInventoryItem", nil)
    if item and type(item.setCondition) == "function" then item:setCondition(condition) end
    if item and type(part.doInventoryItemStats) == "function" then
        part:doInventoryItemStats(item, call(part, "getMechanicSkillInstaller", 0))
    end
    if type(vehicle.transmitPartCondition) == "function" then vehicle:transmitPartCondition(part) end
    if type(vehicle.transmitPartItem) == "function" then vehicle:transmitPartItem(part) end
    if type(vehicle.transmitPartModData) == "function" then vehicle:transmitPartModData(part) end
end

local function costSummary(costs)
    local rows = {}
    for ft, uses in pairs(costs) do rows[#rows + 1] = tostring(ft) .. " x" .. tostring(uses) end
    table.sort(rows)
    return #rows > 0 and table.concat(rows, ", ") or "no raw materials"
end

local function finish(session, result)
    if session and session.onDone then pcall(session.onDone, result or {}) end
end

local function halo(playerObj, message, good)
    pcall(function()
        HaloTextHelper.addTextWithArrow(playerObj, message, "[br/]", good == true,
            good and HaloTextHelper.getColorGreen() or HaloTextHelper.getColorWhite())
    end)
end

local function quickRepair(playerObj, vehicle, _step, session)
    session = session or {}
    if not playerObj or not vehicle then
        local result = { invalid = true }; finish(session, result); return result
    end
    if isClient and isClient() then
        halo(playerObj, "Empire workshop fix is unavailable on a multiplayer client", false)
        local result = { multiplayer = true }; finish(session, result); return result
    end

    local stock = newStock(playerObj)
    if #stock.containers == 0 then
        halo(playerObj, "Quick fix: no base storage is available", false)
        local result = { noBase = true }; finish(session, result); return result
    end

    local parts = readParts(vehicle)
    local plan = buildPlan(stock, parts, playerObj)
    if #plan.steps == 0 and #plan.replacements == 0 then
        local damaged = 0
        for _, p in ipairs(parts) do if p.condition < TARGET_CONDITION then damaged = damaged + 1 end end
        local msg = damaged == 0 and "Quick fix: vehicle is already fully repaired"
            or "Quick fix: base has no compatible spare or repair material"
        halo(playerObj, msg, damaged == 0)
        print("[EmpireQoL] WorkshopFix: no plan; damaged=" .. damaged .. " source=" .. stock.source)
        local result = { repaired = 0, replaced = 0, damaged = damaged }
        finish(session, result); return result
    end

    -- Preselect every material before mutating either storage or vehicle.
    local selected, selectErr = selectConsumption(stock, plan.costs, plan.reservedItems)
    if not selected then
        halo(playerObj, "Quick fix cancelled: base stock changed; nothing was repaired", false)
        print("[EmpireQoL] WorkshopFix cancelled before commit: " .. tostring(selectErr))
        local result = { cancelled = true, error = selectErr }
        finish(session, result); return result
    end

    local consumedOK, consumption = consumeSelected(selected)
    if not consumedOK then
        halo(playerObj, "Quick fix cancelled: storage transaction failed", false)
        local result = { cancelled = true, error = consumption }
        finish(session, result); return result
    end

    local replacementJournal = {}
    local replacementsOK = true
    for _, replacement in ipairs(plan.replacements) do
        if not installReplacement(vehicle, replacement, playerObj, replacementJournal) then
            replacementsOK = false; break
        end
    end
    if not replacementsOK then
        rollbackReplacements(replacementJournal)
        rollbackConsumption(consumption)
        halo(playerObj, "Quick fix cancelled: a compatible spare could not be installed", false)
        local result = { cancelled = true, error = "replacement commit failed" }
        finish(session, result); return result
    end

    local changed, points, remainingDamaged = 0, 0, 0
    for _, p in ipairs(parts) do
        local nowItem = call(p.part, "getInventoryItem", nil)
        if nowItem and p.condition > p.initial then
            persistPart(vehicle, p.part, p.condition)
            changed = changed + 1
            points = points + (p.condition - p.initial)
        end
        if (nowItem and p.condition < TARGET_CONDITION)
            or (not nowItem and #compatibleTypes(p.part) > 0) then
            remainingDamaged = remainingDamaged + 1
        end
    end
    if type(vehicle.updatePartStats) == "function" then vehicle:updatePartStats() end
    if type(vehicle.updateBulletStats) == "function" then vehicle:updateBulletStats() end
    if EmpireBaseCache and EmpireBaseCache.invalidate then pcall(EmpireBaseCache.invalidate) end

    local msg = "Workshop fixed " .. changed .. " part(s) instantly"
        .. (#plan.replacements > 0 and (", " .. #plan.replacements .. " spare(s) installed") or "")
        .. (remainingDamaged > 0 and ("; " .. remainingDamaged .. " still need stock") or "")
    halo(playerObj, msg, true)
    print("[EmpireQoL] WorkshopFix: repairedParts=" .. changed
        .. " replacements=" .. #plan.replacements
        .. " conditionPoints=" .. points
        .. " remainingDamaged=" .. remainingDamaged
        .. " planSteps=" .. #plan.steps
        .. " source=" .. stock.source
        .. " | consumed: " .. costSummary(plan.costs)
        .. (plan.capped and " | planner cap reached" or ""))
    if DEBUG then
        for _, step in ipairs(plan.steps) do
            print("[EmpireQoL] WorkshopFix choice " .. step.partState.pid .. ": " .. step.label
                .. " +" .. step.gain .. " via " .. costSummary(step.costs))
        end
    end

    local result = {
        repaired = changed,
        replaced = #plan.replacements,
        conditionPoints = points,
        remainingDamaged = remainingDamaged,
        consumed = plan.costs,
        steps = #plan.steps,
        capped = plan.capped,
    }
    finish(session, result)
    return result
end

EmpireQoL_QuickRepair = quickRepair

print("[EmpireQoL] WorkshopFix loaded: instant whole-car allocation from base storage; no inventory shuffle or timed actions")
