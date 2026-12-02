-- EmpireQoL :: 47_QuickRepair.lua -- one-click vehicle repair from base stock
-- Internal repair stage for 48_QuickReplace's single player-facing
-- "Quick fix vehicle" action.  Repair and replacement are deliberately not
-- exposed as separate menu choices: the player asked to fix a vehicle, not to
-- choose between two implementation taxonomies.
-- For every damaged repairable part: score every valid fixer by PREDICTED
-- CONDITION GAIN (FixingManager.getCondRepaired -- the exact number the vanilla
-- tooltip shows as "Potential repair"), so Fix-a-Flat beats duct tape on a tire
-- automatically. Ties break toward the most plentiful base stock, but only
-- if using it leaves at least RESERVE units on the shelves -- a quick repair
-- must never drain the last of anything. Fetch exactly what the chosen fix
-- needs (fixers + the fixing's global tool), then queue the vanilla fix action
-- with a path-to-part in front. One fix per part per run; run it again for
-- another pass. Skips are reported with reasons.
--
-- v3: Vehicle Repair Overhaul integration. VRO runs a PARALLEL repair system
-- (VRO.Recipes + VRO.DoFixAction) that never touches FixingManager, and it
-- flips isRepairMechanic lazily only when a part's menu is opened -- so most
-- VRO-fixable parts were invisible here. Now: parts vanilla can't fix are
-- matched against VRO recipes, materials are pre-fetched from base, and the
-- part's REAL context menu is built off-screen so the best enabled repair
-- option can be invoked programmatically -- the exact code path of a manual
-- click, zero reimplementation drift.

-- 29 Nov 2026: counts are USES, not items. A fixing asks for uses (vanilla counts them with
-- fixing:countUses: a drainable gives its uses, anything else gives 1), and so does VRO. Counting
-- items made a half-full glue bottle look like "1 of 2" and blocked fixes the base could pay for.
-- Base storage is read once per pass (EmpireBaseCache.containersFor when a base is set, else the
-- proximity list), fixers are moved into the main inventory before the fix is queued (the fix
-- action only checks the main inventory), and each skipped part logs one short line saying how many
-- fixers were skill-gated, below reserve or missing.

local DEBUG = false        -- true: the full per-pass skip list and VRO blocked-option names
local RESERVE = 4          -- never let base stock of a material drop below this many uses
local COND_THRESHOLD = 96  -- only bother with parts below this condition
local MIN_GAIN = 3         -- skip fixes predicted to restore less than this %

local function qualify(ft, moduleName)
    if not ft or ft == "" then return nil end
    if ft:find("%.", 1, false) then return ft end
    return (moduleName or "Base") .. "." .. ft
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
local function hasUses(it) return usesOf(it) > 0 end
local function usableTool(it) return usesOf(it) > 0 and not it:isBroken() end
local function atLeastUses(need)
    return function(it) return usesOf(it) >= need and not it:isBroken() end
end

local function sumUses(list)
    local n = 0
    if list then
        for i = 0, list:size() - 1 do n = n + usesOf(list:get(i)) end
    end
    return n
end

local function carriedUses(inv, ft)
    if not ft then return 0 end
    return sumUses(inv:getAllTypeRecurse(ft))
end

-- One read of base storage per pass. Cached base: first only the containers the index says hold the
-- type. The index lists top-level items only, so when those come up short the type is widened to
-- every base container, searched recursively (glue in a toolbox on a shelf). No base set: the
-- proximity list (EmpireQoL_BaseContainers), searched recursively as before.
local function newStock(playerObj)
    local s = { uses = {}, wide = {}, cached = false, all = nil }
    local c = nil
    if EmpireBaseCache and EmpireBaseCache.get then
        local ok, got = pcall(EmpireBaseCache.get)
        if ok then c = got end
    end
    if c and c.containers and #c.containers > 0 and EmpireBaseCache.containersFor then
        s.cached = true
        s.all = c.containers
    else
        local src = nil
        if EmpireQoL_BaseContainers then src = EmpireQoL_BaseContainers(playerObj) end
        s.all = src or {}
    end
    return s
end

local function stockConts(s, ft)
    if s.cached and not s.wide[ft] then return EmpireBaseCache.containersFor(ft) or {} end
    return s.all
end

-- cached base only: search every base container for ft from now on (true when it was not yet)
local function widen(s, ft)
    if not s.cached or s.wide[ft] then return false end
    s.wide[ft] = true
    s.uses[ft] = nil
    return true
end

local function containerUses(c, ft)
    if c:getCountTypeRecurse(ft) <= 0 then return 0 end
    return sumUses(c:getAllTypeRecurse(ft))
end

local function usesIn(conts, ft)
    local n = 0
    for _, c in ipairs(conts) do
        local ok, u = pcall(containerUses, c, ft)
        if ok and u then n = n + u end
    end
    return n
end

-- base uses of ft; `want` = the uses the caller needs to see (need + reserve). When the indexed
-- containers hold fewer, every base container is counted instead (bags and boxes on shelves).
local function baseUses(s, ft, want)
    if not ft then return 0 end
    local n = s.uses[ft]
    if n == nil then
        n = usesIn(stockConts(s, ft), ft)
        s.uses[ft] = n
    end
    if want and n < want and widen(s, ft) then
        n = usesIn(stockConts(s, ft), ft)
        s.uses[ft] = n
    end
    return n
end

local function moveItem(got, c, playerInv)
    local from = got:getContainer() or c   -- the bag or shelf it really sits in
    from:Remove(got)
    playerInv:addItem(got)
    return from
end

-- move one base item onto the player; returns the uses it brought
local function takeItem(s, got, c, playerInv, ft, fetched, moves)
    local ok, from = pcall(moveItem, got, c, playerInv)
    if not ok then return 0 end
    local u = usesOf(got)
    if ft and s.uses[ft] then s.uses[ft] = s.uses[ft] - u end
    s.moved = true
    local nm = ft or "item"
    pcall(function() nm = got:getDisplayName() end)
    fetched[#fetched + 1] = nm
    if moves then
        moves[#moves + 1] = { it = got, from = from, ft = ft, uses = u, fetchedIndex = #fetched }
    end
    return u
end

-- A fetch is not a commitment. If the action constructor, the VRO menu, or
-- the final queue call refuses the repair, put every item moved for that
-- attempt back on its exact shelf/bag. This is the important invariant:
-- storage only changes after a real repair action exists in the queue.
local function restoreMoves(R, first)
    local restored = 0
    for i = #R.moves, first, -1 do
        local m = R.moves[i]
        local movedBack = false
        local ok = pcall(function()
            local current = m.it:getContainer()
            if current == m.from then
                movedBack = true
            elseif current == R.inv then
                R.inv:Remove(m.it)
                m.from:addItem(m.it)
                movedBack = true
            end
        end)
        if ok and movedBack then
            restored = restored + 1
            -- A successful repair may have consumed only some uses from a
            -- drainable.  Put the surviving item back on its exact shelf and
            -- credit only the uses that still exist, never the pre-repair
            -- amount.  The base cache is invalidated as well, but keeping this
            -- pass-local count honest prevents a later repair in the same
            -- click from spending imaginary stock.
            if m.ft and R.s.uses[m.ft] ~= nil then
                R.s.uses[m.ft] = R.s.uses[m.ft] + usesOf(m.it)
            end
        else
            print("[EmpireQoL] QuickRepair rollback could not return " .. tostring(m.ft or m.it) .. " to its source container")
        end
        if m.fetchedIndex then table.remove(R.fetched, m.fetchedIndex) end
        table.remove(R.moves, i)
    end
    return restored
end

local function holdMoves(R, first)
    if not (EmpireAutoChores and EmpireAutoChores.hold) then return end
    for i = first, #R.moves do pcall(EmpireAutoChores.hold, R.moves[i].it) end
end

local function queueSize(playerObj)
    local n = 0
    pcall(function()
        local q = ISTimedActionQueue.getTimedActionQueue(playerObj)
        if q and q.queue then n = #q.queue end
    end)
    return n
end

-- pull from base until the player carries `need` uses of ft (items with uses left only). The items
-- are picked first and moved only when together they cover the need (nothing half-moved). The
-- reserve is checked by the callers in uses CONSUMED: what is left in a taken bottle rides back to
-- base with the next sort, so one 10-use bottle may pay a 2-use fix.
local function pullUses(s, playerInv, ft, need, fetched, moves)
    local have = carriedUses(playerInv, ft)
    if have >= need then return true end
    local picks, chosen = {}, {}
    local function free(it) return hasUses(it) and not chosen[it] end
    local function pick()
        for _, c in ipairs(stockConts(s, ft)) do
            while have < need do
                local got = nil
                pcall(function() got = c:getFirstTypeEvalRecurse(ft, free) end)
                if not got then break end
                chosen[got] = true
                picks[#picks + 1] = { it = got, c = c }
                have = have + usesOf(got)
            end
            if have >= need then return end
        end
    end
    pick()
    if have < need and widen(s, ft) then pick() end
    if have < need then return false end
    for _, p in ipairs(picks) do
        if takeItem(s, p.it, p.c, playerInv, ft, fetched, moves) <= 0 then return false end
    end
    return true
end

-- one tool or global item: a single carried item with `need` uses is enough, else fetch one
local function pullOneWith(s, playerInv, ft, need, fetched, moves)
    local pred = atLeastUses(need or 1)
    local carried = nil
    pcall(function() carried = playerInv:getFirstTypeEvalRecurse(ft, pred) end)
    if carried then return true end
    for _ = 1, 2 do
        for _, c in ipairs(stockConts(s, ft)) do
            local got = nil
            pcall(function() got = c:getFirstTypeEvalRecurse(ft, pred) end)
            if got then return takeItem(s, got, c, playerInv, ft, fetched, moves) > 0 end
        end
        if not widen(s, ft) then break end   -- cached base: then look in every container
    end
    return false
end

----------------------------------------------------------------
-- VRO integration helpers
----------------------------------------------------------------
local VROCore = nil
pcall(function() VROCore = require "VRO/Core" end)

local function vroOwnsRepairFlow()
    if not VROCore then return false end
    local useVanilla = nil
    if type(VROCore.UseVanillaFixingRecipes) == "function" then
        pcall(function() useVanilla = VROCore.UseVanillaFixingRecipes() end)
    elseif type(VRO_UseVanillaFixingRecipes) == "function" then
        pcall(function() useVanilla = VRO_UseVanillaFixingRecipes() end)
    end
    -- VRO's default and the user's live setting are its own server-backed
    -- repair actions.  Only an explicit true authorizes the old FixingManager
    -- path for a recipe VRO matched.
    return useVanilla ~= true
end

local function vroExpandRequire(entry, out, seen)
    seen = seen or {}
    local t = type(entry)
    if t == "string" then
        if entry:sub(1, 1) == "@" then
            local key = entry:sub(2)
            if key ~= "" and not seen[key] and VROCore and type(VROCore.PartLists) == "table" then
                seen[key] = true
                local lst = VROCore.PartLists[key]
                if type(lst) == "table" then
                    for i = 1, #lst do out[lst[i]] = true end
                end
            end
        else
            out[entry] = true
        end
    elseif t == "table" then
        local key = entry.list or entry.requireList
        if type(key) == "string" then
            vroExpandRequire("@" .. key, out, seen)
        else
            for i = 1, #entry do vroExpandRequire(entry[i], out, seen) end
        end
    end
end

local function vroMatchedRecipes(ft, pid)
    local matched = {}
    if not (VROCore and type(VROCore.Recipes) == "table") then return matched end
    for _, rec in ipairs(VROCore.Recipes) do
        local set = {}
        pcall(function()
            if rec.require ~= nil then vroExpandRequire(rec.require, set) end
            if rec.requireLists ~= nil then
                if type(rec.requireLists) == "string" then
                    vroExpandRequire("@" .. rec.requireLists, set)
                elseif type(rec.requireLists) == "table" then
                    for i = 1, #rec.requireLists do vroExpandRequire("@" .. tostring(rec.requireLists[i]), set) end
                end
            end
        end)
        if (ft and set[ft]) or (pid and set[pid]) then matched[#matched + 1] = rec end
    end
    return matched
end

local function vroTagObj(tagName)
    local t = nil
    if tagName then
        pcall(function()
            local sName = tostring(tagName)
            if not sName:find(":", 1, true) then sName = "base:" .. sName end
            t = ItemTag.get(ResourceLocation.of(sName))
        end)
    end
    return t
end

local function firstTagIn(c, tg, pred) return c:getFirstTagEvalRecurse(tg, pred) end

-- one item carrying the tag (with `need` uses when it is a drainable): carried, else from base
local function vroPullByTag(s, playerInv, tagName, fetched, moves, need)
    local tg = vroTagObj(tagName)
    if not tg then return false end
    local pred = need and need > 1 and atLeastUses(need) or usableTool
    local carried = nil
    pcall(function() carried = playerInv:getFirstTagEvalRecurse(tg, pred) end)
    if carried then return true end
    for _, c in ipairs(s.all) do
        local ok, got = pcall(firstTagIn, c, tg, pred)
        if ok and got then return takeItem(s, got, c, playerInv, nil, fetched, moves) > 0 end
    end
    return false
end

local function vroPullSpec(s, playerInv, spec, fetched, moves)
    -- spec shapes: "Base.X" | { item=..., uses=n } | { tag=... } | { tags={...} }
    if type(spec) == "string" then
        return pullOneWith(s, playerInv, spec, 1, fetched, moves)
    end
    if type(spec) ~= "table" then return false end
    local need = tonumber(spec.uses) or 1
    if spec.item then
        return pullOneWith(s, playerInv, spec.item, need, fetched, moves)
    elseif spec.tag then
        return vroPullByTag(s, playerInv, spec.tag, fetched, moves, need)
    elseif type(spec.tags) == "table" then
        for _, tg in ipairs(spec.tags) do
            if vroPullByTag(s, playerInv, tg, fetched, moves, need) then return true end
        end
    end
    return false
end

local function skillsMet(playerObj, skills)
    if type(skills) ~= "table" then return true end
    for perkName, lvl in pairs(skills) do
        local have = 0
        pcall(function()
            local perk = Perks.FromString(perkName)
            if perk then have = playerObj:getPerkLevel(perk) end
        end)
        if have < lvl then return false end
    end
    return true
end

-- the fixer's own uses, reserve-aware: counts st.reserve / st.missing when it cannot be paid
local function vroFixerItem(s, playerInv, fx, fetched, moves, st)
    local need = tonumber(fx.uses) or 1
    local carried = carriedUses(playerInv, fx.item)
    if carried >= need then return end
    local stock = baseUses(s, fx.item, need - carried + RESERVE)
    if carried + stock < need then st.missing = st.missing + 1; return end
    if stock - (need - carried) < RESERVE then st.reserve = st.reserve + 1; return end
    if not pullUses(s, playerInv, fx.item, need, fetched, moves) then st.missing = st.missing + 1 end
end

local function vroPullEquip(s, playerInv, eq, fetched, moves)
    if type(eq) ~= "table" then return true end
    local ok = true
    for _, k in ipairs({ "primary", "secondary", "wear" }) do
        if eq[k] and not vroPullSpec(s, playerInv, eq[k], fetched, moves) then ok = false end
    end
    for _, k in ipairs({ "primaryTag", "secondaryTag", "wearTag" }) do
        if eq[k] and not vroPullByTag(s, playerInv, eq[k], fetched, moves) then ok = false end
    end
    return ok
end

-- VRO's recipe order is strongest repair first. Fetch one viable fixer only,
-- instead of every material/tool for every matching recipe. The old broad
-- prefetch was why unrelated glue, tape and tools disappeared into the player
-- inventory even when a different option (or no option) was selected.
local function vroPrefetchCandidate(R, rec, fx, st)
    if not skillsMet(R.playerObj, fx.skills) then st.skill = st.skill + 1; return false end
    local missing0 = st.missing

    if fx.item then
        vroFixerItem(R.s, R.inv, fx, R.fetched, R.moves, st)
    elseif fx.tag or fx.tags then
        if not vroPullSpec(R.s, R.inv, { tag = fx.tag, tags = fx.tags, uses = fx.uses }, R.fetched, R.moves) then
            st.missing = st.missing + 1
        end
    end

    -- Fixer globals override recipe globals, exactly as VRO._normalizeGlobals.
    local globals = fx.globalItems or rec.globalItems
    if globals and type(globals) == "table" then
        if not globals[1] and (globals.item or globals.tag or globals.tags) then globals = { globals } end
        for _, g in ipairs(globals) do
            if not vroPullSpec(R.s, R.inv, g, R.fetched, R.moves) then st.missing = st.missing + 1 end
        end
    else
        local g = fx.globalItem or rec.globalItem
        if g and not vroPullSpec(R.s, R.inv, g, R.fetched, R.moves) then st.missing = st.missing + 1 end
    end

    local equip = {}
    for _, k in ipairs({ "primary", "secondary", "wear", "primaryTag", "secondaryTag", "wearTag" }) do
        equip[k] = (fx.equip and fx.equip[k]) or (rec.equip and rec.equip[k])
    end
    if not vroPullEquip(R.s, R.inv, equip, R.fetched, R.moves) then st.missing = st.missing + 1 end
    return st.missing == missing0
end

-- Build the part's REAL context menu off-screen and click the exact VRO option
-- for the one candidate whose materials were fetched. Reuses VRO's entire
-- option pipeline -- availability, item bundles, equip chain, timed action.
-- R = this pass (player, stock, fetched, repaired), P = this part (pid, cond, reasons, fixer tallies).
local function vroTryPart(R, P)
    if not VROCore then return false end
    local playerObj, vehicle, part, cond = R.playerObj, R.vehicle, P.part, P.cond
    local matched = vroMatchedRecipes(P.ft, P.pid)
    if #matched == 0 then return false end
    P.vro = true

    local rec, fx, moveMark = nil, nil, nil
    for _, candidate in ipairs(matched) do
        for _, fixer in ipairs(candidate.fixers or {}) do
            local mark = #R.moves + 1
            if vroPrefetchCandidate(R, candidate, fixer, P.st) then
                rec, fx, moveMark = candidate, fixer, mark
                break
            end
            restoreMoves(R, mark)
        end
        if rec then break end
    end
    if not rec then
        P.reasons[#P.reasons + 1] = "VRO: no option clears skill+reserve"
        return false
    end

    local playerNum = 0
    pcall(function() playerNum = playerObj:getPlayerNum() end)
    local ctx = nil
    pcall(function() ctx = ISContextMenu.get(playerNum, 0, 0) end)
    if not ctx then return false end
    local fake = {
        playerNum = playerNum,
        chr = playerObj,
        character = playerObj,
        vehicle = vehicle,
        context = ctx,
        getAbsoluteX = function() return 0 end,
        getAbsoluteY = function() return 0 end,
        doMenuTooltip = function() end,
        -- AutoMechanics and WarThunderVehicleLibrary both wrap
        -- doPartContextMenu, both crash on this stand-in self, and both honor
        -- this inhibit flag (Panzer copied AutoMechanics' code). No-op methods
        -- kept as a second line of defense. 45_MechanicFromBase and
        -- 46_M998PartCompat skip their fetch, autopsy and sweep on it too.
        inhibitAutoMechanics_doPartContextMenu = true,
        addAutoMechanicsButtons = function() end,
        noEnginePart = function() end,
    }
    -- Quick Fix is the full-service workshop path.  VRO normally greys a
    -- brake/suspension/door repair until its covering tire/window is manually
    -- removed.  Requiring that manual dismantling defeats a one-click vehicle
    -- repair and, worse, made us fall through to VRO's compatibility fixings:
    -- those consumed materials without changing the installed part while VRO
    -- was using its own repair system.  Relax only the synchronous menu build;
    -- no sandbox/save setting is changed and VRO's server still validates the
    -- real materials and skills.
    local oldUninstallRule = VROCore and VROCore.IsUninstallRequirementDisabled or nil
    if type(oldUninstallRule) == "function" then
        VROCore.IsUninstallRequirementDisabled = function() return true end
    end
    local menuOK, menuErr = pcall(function() ISVehicleMechanics.doPartContextMenu(fake, part, 0, 0) end)
    if type(oldUninstallRule) == "function" then
        VROCore.IsUninstallRequirementDisabled = oldUninstallRule
    end
    if not menuOK then
        print("[EmpireQoL] QuickRepair VRO menu failed for " .. tostring(P.pid) .. ": " .. tostring(menuErr))
        P.reasons[#P.reasons + 1] = "VRO menu failed (materials returned)"
        restoreMoves(R, moveMark)
        pcall(function() ctx:hideAndChildren() end)
        pcall(function() ctx:setVisible(false) end)
        return false
    end

    local queuedHere = false
    local invokeErr = nil
    local searchOK, searchErr = pcall(function()
        local repairTxt = getText("ContextMenu_Repair")
        for i = 1, #ctx.options do
            local o = ctx.options[i]
            if o and o.name == repairTxt and o.subOption then
                local sub = ctx:getSubMenu(o.subOption)
                for j = 1, #((sub and sub.options) or {}) do
                    local opt = sub.options[j]
                    if opt and not opt.notAvailable and opt.onSelect and opt.param2 == rec and opt.param3 == fx then
                        local before = queueSize(playerObj)
                        local ok, err = pcall(opt.onSelect, opt.target, opt.param1, opt.param2, opt.param3,
                            opt.param4, opt.param5, opt.param6, opt.param7, opt.param8, opt.param9, opt.param10)
                        if not ok then invokeErr = err; return end
                        if queueSize(playerObj) > before then
                            R.repaired[#R.repaired + 1] = tostring(P.pid or "part") .. " (" .. cond .. "% VRO: " .. tostring(opt.name) .. ")"
                            R.queued[part] = cond
                            queuedHere = true
                        end
                        return
                    end
                end
            end
        end
    end)
    pcall(function() ctx:hideAndChildren() end)
    pcall(function() ctx:setVisible(false) end)
    if not searchOK then invokeErr = searchErr end
    if not queuedHere then
        if invokeErr then
            print("[EmpireQoL] QuickRepair VRO action failed for " .. tostring(P.pid) .. ": " .. tostring(invokeErr))
        else
            print("[EmpireQoL] QuickRepair VRO action did not queue for " .. tostring(P.pid))
        end
        P.reasons[#P.reasons + 1] = "VRO action did not queue (materials returned)"
        restoreMoves(R, moveMark)
    else
        holdMoves(R, moveMark)
    end
    return queuedHere
end

local function fixerSkillsOk(playerObj, fixer)
    local ok = true
    pcall(function()
        local sk = fixer:getFixerSkills()
        if sk then
            for s = 0, sk:size() - 1 do
                local req = sk:get(s)
                local perk = Perks.FromString(req:getSkillName())
                if perk and playerObj:getPerkLevel(perk) < req:getSkillLevel() then
                    ok = false
                    break
                end
            end
        end
    end)
    return ok
end

-- CleanUI replaces ISFixVehiclePartAction and reconstructs the valid-fixing
-- list itself. Select from that same list when present; handing its constructor
-- an index from FixingManager's differently-filtered list can return nil after
-- materials have already been fetched.
local function vehicleFixingList(invItem)
    local list = nil
    if CleanUI_FixingHelper and CleanUI_FixingHelper.getSafeFixes then
        pcall(function() list = CleanUI_FixingHelper.getSafeFixes(invItem) end)
    end
    if not list then pcall(function() list = FixingManager.getFixes(invItem) end) end
    return list
end

-- Score every vanilla fixer by expected condition gain (potential gain times
-- success chance), then raw gain and stock. This avoids choosing a spectacular
-- but near-certain failure that merely burns the material.
local function pickVanillaFix(R, P, fixingList)
    local playerObj, inv, s, invItem = R.playerObj, R.inv, R.s, P.invItem
    local st = P.st
    local best = nil  -- {fixingNum, fixerNum, ft, need, stock, toolFt, toolNeed, gain, failCh}
    for i = 0, fixingList:size() - 1 do
        local fixing = fixingList:get(i)
        local moduleName = nil
        pcall(function() moduleName = fixing:getModule():getName() end)
        local toolFt, toolNeed = nil, 1
        pcall(function()
            local gi = fixing:getGlobalItem()
            if gi then
                toolFt = qualify(gi:getFixerName(), moduleName)
                toolNeed = gi:getNumberOfUse() or 1
            end
        end)
        if toolNeed < 1 then toolNeed = 1 end
        -- a fixing whose global tool (with enough uses) exists neither on us nor in base is dead
        local toolOk = true
        if toolFt then
            local free = carriedUses(inv, toolFt) - (R.committed[toolFt] or 0)
            toolOk = (free + baseUses(s, toolFt, toolNeed - free)) >= toolNeed
        end
        local fixers = nil
        pcall(function() fixers = fixing:getFixers() end)
        if fixers and not toolOk then
            st.noTool = st.noTool + 1
            st.missing = st.missing + fixers:size()
        elseif fixers then
            for j = 0, fixers:size() - 1 do
                local fixer = fixers:get(j)
                local ft, need = nil, 1
                pcall(function() ft = qualify(fixer:getFixerName(), moduleName) end)
                pcall(function() need = fixer:getNumberOfUse() or 1 end)
                -- skill gate FIRST: never fetch for a fix the
                -- character cannot perform (vanilla tooltip API)
                if ft and not fixerSkillsOk(playerObj, fixer) then
                    st.skill = st.skill + 1
                elseif ft then
                    -- uses already promised to fixes queued earlier in this pass are not free
                    local carried = carriedUses(inv, ft) - (R.committed[ft] or 0)
                    if carried < 0 then carried = 0 end
                    -- reserve rule counts the USES that must LEAVE the base (none when
                    -- the player already carries enough: the shelves do not change)
                    local fromBase = need - carried
                    if fromBase < 0 then fromBase = 0 end
                    local stock = baseUses(s, ft, fromBase > 0 and (fromBase + RESERVE) or nil)
                    if (carried + stock) < need then
                        st.missing = st.missing + 1
                    elseif fromBase > 0 and (stock - fromBase) < RESERVE then
                        st.reserve = st.reserve + 1
                    else
                        -- predicted % restored: same java call the vanilla
                        -- fix tooltip uses ("Potential repair"). Accounts
                        -- for fixer strength, skill and times-repaired.
                        local gain, failCh = 5, nil
                        pcall(function() gain = FixingManager.getCondRepaired(invItem, playerObj, fixing, fixer) or 5 end)
                        pcall(function() failCh = FixingManager.getChanceOfFail(invItem, playerObj, fixing, fixer) end)
                        local fail = tonumber(failCh) or 0
                        if fail < 0 then fail = 0 elseif fail > 100 then fail = 100 end
                        local expected = gain * (100 - fail) / 100
                        if (not best) or expected > best.expected
                            or (expected == best.expected and gain > best.gain)
                            or (expected == best.expected and gain == best.gain and stock > best.stock) then
                            best = { fixingNum = i, fixerNum = j, ft = ft, need = need, stock = stock,
                                     toolFt = toolFt, toolNeed = toolNeed, gain = gain, failCh = failCh,
                                     expected = expected }
                        end
                    end
                end
            end
        end
    end
    return best
end

-- Fetch what the chosen fix needs, move it into the main inventory, queue the vanilla fix.
local function queueVanillaFix(R, P, fixingList, best)
    local playerObj, inv, part = R.playerObj, R.inv, P.part
    local committed = R.committed
    local fixing, fixer = fixingList:get(best.fixingNum), nil
    pcall(function() fixer = fixing:getFixers():get(best.fixerNum) end)

    -- Prove the current override can construct the exact action before a
    -- single item leaves storage. CleanUI returns nil when its safe-list index
    -- does not resolve.
    local action, actionErr = nil, nil
    local actionOK, err = pcall(function()
        action = ISFixVehiclePartAction:new(playerObj, part, best.fixingNum, best.fixerNum)
    end)
    if not actionOK then actionErr = err end
    if not action or (action.fixing and action.fixing ~= fixing) or (action.fixer and action.fixer ~= fixer) then
        R.skipGate = R.skipGate + 1
        P.reasons[#P.reasons + 1] = "repair action unavailable"
        print("[EmpireQoL] QuickRepair action unavailable for " .. tostring(P.pid)
            .. (actionErr and (": " .. tostring(actionErr)) or ""))
        return false
    end

    local moveMark = #R.moves + 1
    local ok = pullUses(R.s, inv, best.ft, best.need + (committed[best.ft] or 0), R.fetched, R.moves)
    if ok and best.toolFt then
        ok = pullUses(R.s, inv, best.toolFt, best.toolNeed + (committed[best.toolFt] or 0), R.fetched, R.moves)
    end
    if not ok then
        restoreMoves(R, moveMark)
        R.skipReserve = R.skipReserve + 1
        P.reasons[#P.reasons + 1] = "not enough stock above reserve"
        return false
    end
    -- mirror vanilla onFix's own gate before queueing
    local items = nil
    pcall(function()
        items = fixing:getRequiredItems(playerObj, fixer, P.invItem)
    end)
    if items == nil then
        restoreMoves(R, moveMark)
        R.skipGate = R.skipGate + 1  -- skill or requirement gate said no
        P.reasons[#P.reasons + 1] = "skill/requirements"
        return false
    end
    local queued = false
    local queueOK, queueErr = pcall(function()
        -- vanilla onFix moves the fixers out of bags first: ISFixVehiclePartAction:isValid
        -- only looks in the main inventory, and a failed start wipes the whole queue
        ISInventoryPaneContextMenu.transferIfNeeded(playerObj, items)
        local area = part:getArea()
        if area then
            ISTimedActionQueue.add(ISPathFindAction:pathToVehicleArea(playerObj, R.vehicle, area))
        end
        ISTimedActionQueue.add(action)
        queued = true
        committed[best.ft] = (committed[best.ft] or 0) + best.need
        if best.toolFt then committed[best.toolFt] = (committed[best.toolFt] or 0) + best.toolNeed end
        local failTxt = best.failCh and (" fail " .. math.ceil(best.failCh) .. "%") or ""
        R.repaired[#R.repaired + 1] = P.pid .. " (" .. P.cond .. "% +" .. math.floor(best.gain) .. "% via " .. best.ft .. failTxt .. ")"
        R.queued[part] = P.cond
    end)
    if not (queueOK and queued) then
        restoreMoves(R, moveMark)
        P.reasons[#P.reasons + 1] = "repair action did not queue (materials returned)"
        print("[EmpireQoL] QuickRepair queue failed for " .. tostring(P.pid) .. ": " .. tostring(queueErr))
        return false
    end
    holdMoves(R, moveMark)
    return queued
end

-- One damaged part: VRO first, then vanilla. Returns true when a fix was queued.
local function repairPart(R, P)
    if P.cond <= 0 then
        -- vanilla cannot fix 0% parts, but VRO recipes often can: try VRO
        -- first; only if VRO has nothing is this truly a replace job
        if vroTryPart(R, P) then return true end
        R.replaceOnly = R.replaceOnly + 1
        P.reasons[#P.reasons + 1] = P.vro and "destroyed, VRO cannot fix it -- needs a base spare"
            or "destroyed, no VRO recipe -- needs a base spare"
        return false
    end
    -- VRO FIRST: its lua recipes supersede (and deliberately hide)
    -- several script fixings that FixingManager still returns -- the
    -- welding ones need torch USES, and queueing them produced
    -- "bugged action, cleared queue" wipes.
    if vroTryPart(R, P) then return true end
    if P.vro and vroOwnsRepairFlow() then
        R.skipGate = R.skipGate + 1
        P.reasons[#P.reasons + 1] = "VRO option unavailable -- compatibility fixing not used"
        return false
    end
    local fixingList = vehicleFixingList(P.invItem)
    if not (fixingList and not fixingList:isEmpty()) then
        R.skipNoFix = R.skipNoFix + 1
        P.reasons[#P.reasons + 1] = "no vanilla or VRO repair recipe -- replace-only"
        return false
    end
    local best = pickVanillaFix(R, P, fixingList)
    if best and best.gain < MIN_GAIN then
        -- even the BEST fixer barely moves the needle: repairing is
        -- a waste of materials, replacing is the real answer.
        R.replaceOnly = R.replaceOnly + 1
        P.reasons[#P.reasons + 1] = "best fixer only +" .. math.floor(best.gain) .. "% -- needs a base spare"
        return false
    elseif not best then
        R.skipReserve = R.skipReserve + 1  -- nothing plentiful enough / reserve rule
        P.reasons[#P.reasons + 1] = "no material clears skill+reserve"
        return false
    end
    return queueVanillaFix(R, P, fixingList, best)
end

local function skipLine(P)
    local st = P.st
    local line = "[EmpireQoL] QuickRepair skip " .. P.pid .. " (" .. tostring(P.cond) .. "%): " .. table.concat(P.reasons, "; ")
    if st.skill + st.reserve + st.missing > 0 then
        line = line .. " | fixers: " .. st.skill .. " skill-gated, " .. st.reserve .. " below reserve, " .. st.missing .. " missing"
        if st.noTool > 0 then line = line .. " (" .. st.noTool .. " fixing(s) without their tool)" end
    end
    return line
end

-- No base registered: say so once per click, with what the fallback actually reaches.
local function noBaseHalo(R)
    local base = nil
    if EmpireBases and EmpireBases.nearBase then
        pcall(function() base = EmpireBases.nearBase(R.playerObj) end)   -- within REACH outside the base counts too
    elseif EmpireBases and EmpireBases.activeBase then
        pcall(function() base = EmpireBases.activeBase(R.playerObj) end)
    end
    R.sourceTxt = (base and "base " .. tostring(base.name) or "proximity") .. " " .. #R.s.all .. " containers"
    if base then return end
    local msg = "No base set: using the " .. #R.s.all .. " containers within " .. tostring(EmpireQoL_ProximityRadius or 16)
        .. " tiles. Numpad 0 > Set the base here"
    pcall(function()
        HaloTextHelper.addTextWithArrow(R.playerObj, msg, "[br/]", false, HaloTextHelper.getColorWhite())
    end)
end

-- One repair action at a time.  VRO actions carry concrete item references and
-- server-side consumption; batching a whole vehicle let the first action use
-- the shared bundle and left the other 19 actions invalid.  The old watcher
-- then reported them as queued even though only one condition changed.  A
-- serial transaction also lets every surviving tool/drainable go back to the
-- exact base container after each action.
local MAX_PART_PASSES = 4
local MAX_ACTIONS = 96
local SETTLE_CHECKS = 4       -- queue empty for ~2 seconds before declaring no change
local _watcher = nil

local function queueEmpty(playerObj)
    return queueSize(playerObj) == 0
end

local function finishSession(session, result)
    if not session or session.done then return end
    session.done = true
    result = result or {}
    result.improved = result.improved or session.totalImproved or 0
    result.unchanged = result.unchanged or session.totalUnchanged or 0
    result.returned = result.returned or session.totalReturned or 0
    if session.onDone then pcall(session.onDone, result) end
end

local function quickRepair(playerObj, vehicle, step, session)
    step = step or 1
    session = session or { blocked = {}, attempts = {}, cursor = 0, actions = 0,
                           totalImproved = 0, totalUnchanged = 0, totalReturned = 0 }
    session.blocked = session.blocked or {}
    session.attempts = session.attempts or {}
    session.cursor = tonumber(session.cursor) or 0
    session.actions = tonumber(session.actions) or 0
    session.totalImproved = tonumber(session.totalImproved) or 0
    session.totalUnchanged = tonumber(session.totalUnchanged) or 0
    session.totalReturned = tonumber(session.totalReturned) or 0
    if not playerObj or not vehicle then
        finishSession(session, { step = step, invalid = true })
        return
    end
    local R = { playerObj = playerObj, inv = playerObj:getInventory(), vehicle = vehicle,
                s = newStock(playerObj), fetched = {}, moves = {}, repaired = {}, queued = {}, committed = {},
                skipReserve = 0, skipNoFix = 0, skipGate = 0, replaceOnly = 0 }
    if step == 1 then noBaseHalo(R) end
    local skipNames = {}   -- DEBUG: "PartId (cond%): reason" per skipped part

    local partCount = 0
    pcall(function() partCount = vehicle:getPartCount() end)
    local queuedPart = nil
    local function scan(fromIndex, toIndex)
        for p = fromIndex, toIndex do
            local part = nil
            pcall(function() part = vehicle:getPartByIndex(p) end)
            local invItem, cond = nil, 100
            if part then
                pcall(function() invItem = part:getInventoryItem() end)
                pcall(function() cond = part:getCondition() or 100 end)
            end
            -- NOTE: isRepairMechanic() is NOT consulted -- VRO flips that flag
            -- lazily only when a part's menu is opened, so it lies for any part
            -- the player hasn't clicked this session (bus seat bug, 2026-07-03).
            if part and invItem and cond < COND_THRESHOLD and not session.blocked[part] then
                if (session.attempts[part] or 0) >= MAX_PART_PASSES then
                    session.blocked[part] = true
                else
                    local P = { part = part, invItem = invItem, cond = cond, pid = "part", ft = nil, reasons = {},
                                st = { skill = 0, reserve = 0, missing = 0, noTool = 0 } }
                    pcall(function() P.pid = tostring(part:getId()) end)
                    pcall(function() P.ft = invItem:getFullType() end)
                    if repairPart(R, P) then
                        queuedPart = part
                        session.cursor = p + 1
                        return true
                    elseif #P.reasons > 0 then
                        -- Nothing can become more available later in this same
                        -- click, so do not rebuild its menus every transaction.
                        session.blocked[part] = true
                        print(skipLine(P))
                        skipNames[#skipNames + 1] = P.pid .. " (" .. tostring(cond) .. "%): " .. table.concat(P.reasons, "; ")
                    end
                end
            end
        end
        return false
    end

    -- Round-robin across the vehicle: every damaged part gets one attempt
    -- before diminishing repairs spend a second batch on an earlier part.
    local start = math.max(0, math.min(session.cursor, partCount))
    if start < partCount then scan(start, partCount - 1) end
    if not queuedPart and start > 0 then
        session.cursor = 0
        scan(0, start - 1)
    end

    local repaired, fetched = R.repaired, R.fetched
    print("[EmpireQoL] QuickRepair step " .. step .. ": queued=" .. #repaired
        .. " reserveOrStockSkips=" .. R.skipReserve
        .. " skillGateSkips=" .. R.skipGate
        .. " noFixRecipe=" .. R.skipNoFix
        .. " replaceOnlyParts=" .. R.replaceOnly
        .. " source=" .. tostring(R.sourceTxt or (#R.s.all .. " containers"))
        .. (#fetched > 0 and (" | fetched: " .. table.concat(fetched, ", ")) or ""))
    if DEBUG and #skipNames > 0 then
        print("[EmpireQoL] QuickRepair skips: " .. table.concat(skipNames, " | "))
    end
    if R.s.moved and EmpireBaseCache and EmpireBaseCache.invalidate then
        pcall(EmpireBaseCache.invalidate)   -- items left the base: the next read re-indexes
    end
    if #repaired > 0 then
        session.actions = session.actions + 1
        if step == 1 then
            pcall(function()
                HaloTextHelper.addTextWithArrow(playerObj, "Quick fix: repairing one part at a time", "[br/]", true, HaloTextHelper.getColorGreen())
            end)
        end
        print("[EmpireQoL] QuickRepair parts: " .. table.concat(repaired, ", "))
        if _watcher then Events.OnTick.Remove(_watcher); _watcher = nil end
        local ticks, emptyChecks = 0, 0
        _watcher = function()
            ticks = ticks + 1
            if ticks % 30 ~= 0 then return end  -- check twice a second, not every tick
            if queueEmpty(playerObj) then
                emptyChecks = emptyChecks + 1
                local improved, unchanged, afterNow = 0, 0, nil
                for part, before in pairs(R.queued) do
                    local after = before
                    pcall(function() after = part:getCondition() or before end)
                    afterNow = after
                    if after > before then
                        improved = improved + 1
                    else
                        unchanged = unchanged + 1
                    end
                end
                -- VRO mutates on the local server and then syncs the part back.
                -- The timed queue can empty just before that response arrives.
                if improved == 0 and emptyChecks < SETTLE_CHECKS then return end

                Events.OnTick.Remove(_watcher); _watcher = nil
                local returned = restoreMoves(R, 1)
                session.totalReturned = session.totalReturned + returned
                if returned > 0 and EmpireBaseCache and EmpireBaseCache.invalidate then
                    pcall(EmpireBaseCache.invalidate)
                end

                if improved > 0 then
                    session.totalImproved = session.totalImproved + improved
                    session.attempts[queuedPart] = (session.attempts[queuedPart] or 0) + 1
                    if (afterNow or COND_THRESHOLD) >= COND_THRESHOLD
                        or session.attempts[queuedPart] >= MAX_PART_PASSES then
                        session.blocked[queuedPart] = true
                    end
                else
                    session.totalUnchanged = session.totalUnchanged + unchanged
                    session.blocked[queuedPart] = true
                end
                print("[EmpireQoL] QuickRepair step " .. step .. " outcome: improved=" .. improved
                    .. " unchanged=" .. unchanged .. " returned=" .. returned)
                if unchanged > 0 then
                    pcall(function()
                        HaloTextHelper.addTextWithArrow(playerObj,
                            "Quick fix: " .. unchanged .. " repair did not land; its unused stock was returned",
                            "[br/]", false, HaloTextHelper.getColorWhite())
                    end)
                end
                if session.actions < MAX_ACTIONS then
                    quickRepair(playerObj, vehicle, step + 1, session)
                else
                    finishSession(session, { step = step, capped = true })
                end
            else
                emptyChecks = 0
            end
        end
        Events.OnTick.Add(_watcher)
    else
        local msg
        if session.actions > 0 then
            msg = "Quick fix complete: " .. session.totalImproved .. " repair(s) landed"
                .. (session.totalUnchanged > 0 and (", " .. session.totalUnchanged .. " failed") or "")
        else
            msg = "Quick fix: nothing repairable with current stock (see console)"
        end
        pcall(function()
            HaloTextHelper.addTextWithArrow(playerObj, msg, "[br/]", session.totalImproved > 0, HaloTextHelper.getColorWhite())
        end)
        finishSession(session, { step = step })
    end
end

-- exported for the combined FIX flow in 48_QuickReplace (replace, then repair);
-- intentionally not registered as its own menu option.
EmpireQoL_QuickRepair = quickRepair

print("[EmpireQoL] QuickRepair loaded: vanilla + VRO repair from base stock (best expected gain wins, min gain " .. MIN_GAIN .. "%, reserve " .. RESERVE .. ", VRO " .. (VROCore and "detected" or "absent") .. ")")
