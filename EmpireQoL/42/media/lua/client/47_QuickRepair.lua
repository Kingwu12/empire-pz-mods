-- EmpireQoL :: 47_QuickRepair.lua -- one-click vehicle repair from base stock
-- Right-click a vehicle at base -> "Empire: Quick repair from base".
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
end

-- move one base item onto the player; returns the uses it brought
local function takeItem(s, got, c, playerInv, ft, fetched)
    if not pcall(moveItem, got, c, playerInv) then return 0 end
    if EmpireAutoChores and EmpireAutoChores.hold then pcall(EmpireAutoChores.hold, got) end   -- taken from base: the auto sort leaves it on you
    local u = usesOf(got)
    if ft and s.uses[ft] then s.uses[ft] = s.uses[ft] - u end
    s.moved = true
    local nm = ft or "item"
    pcall(function() nm = got:getDisplayName() end)
    fetched[#fetched + 1] = nm
    return u
end

-- pull from base until the player carries `need` uses of ft (items with uses left only). The items
-- are picked first and moved only when together they cover the need (nothing half-moved). The
-- reserve is checked by the callers in uses CONSUMED: what is left in a taken bottle rides back to
-- base with the next sort, so one 10-use bottle may pay a 2-use fix.
local function pullUses(s, playerInv, ft, need, fetched)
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
        if takeItem(s, p.it, p.c, playerInv, ft, fetched) <= 0 then return false end
    end
    return true
end

-- one tool or global item: a single carried item with `need` uses is enough, else fetch one
local function pullOneWith(s, playerInv, ft, need, fetched)
    local pred = atLeastUses(need or 1)
    local carried = nil
    pcall(function() carried = playerInv:getFirstTypeEvalRecurse(ft, pred) end)
    if carried then return true end
    for _ = 1, 2 do
        for _, c in ipairs(stockConts(s, ft)) do
            local got = nil
            pcall(function() got = c:getFirstTypeEvalRecurse(ft, pred) end)
            if got then return takeItem(s, got, c, playerInv, ft, fetched) > 0 end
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
local function vroPullByTag(s, playerInv, tagName, fetched, need)
    local tg = vroTagObj(tagName)
    if not tg then return false end
    local pred = need and need > 1 and atLeastUses(need) or usableTool
    local carried = nil
    pcall(function() carried = playerInv:getFirstTagEvalRecurse(tg, pred) end)
    if carried then return true end
    for _, c in ipairs(s.all) do
        local ok, got = pcall(firstTagIn, c, tg, pred)
        if ok and got then return takeItem(s, got, c, playerInv, nil, fetched) > 0 end
    end
    return false
end

local function vroPullSpec(s, playerInv, spec, fetched)
    -- spec shapes: "Base.X" | { item=..., uses=n } | { tag=... } | { tags={...} }
    if type(spec) == "string" then
        return pullOneWith(s, playerInv, spec, 1, fetched)
    end
    if type(spec) ~= "table" then return false end
    local need = tonumber(spec.uses) or 1
    if spec.item then
        return pullOneWith(s, playerInv, spec.item, need, fetched)
    elseif spec.tag then
        return vroPullByTag(s, playerInv, spec.tag, fetched, need)
    elseif type(spec.tags) == "table" then
        for _, tg in ipairs(spec.tags) do
            if vroPullByTag(s, playerInv, tg, fetched, need) then return true end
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
local function vroFixerItem(s, playerInv, fx, fetched, st)
    local need = tonumber(fx.uses) or 1
    local carried = carriedUses(playerInv, fx.item)
    if carried >= need then return end
    local stock = baseUses(s, fx.item, need - carried + RESERVE)
    if carried + stock < need then st.missing = st.missing + 1; return end
    if stock - (need - carried) < RESERVE then st.reserve = st.reserve + 1; return end
    if not pullUses(s, playerInv, fx.item, need, fetched) then st.missing = st.missing + 1 end
end

local function vroPrefetch(s, playerObj, playerInv, recipes, fetched, st)
    for _, rec in ipairs(recipes) do
        local gl = {}
        if rec.globalItem then gl[#gl + 1] = rec.globalItem end
        if type(rec.globalItems) == "table" then
            for _, g in ipairs(rec.globalItems) do gl[#gl + 1] = g end
        end
        for _, g in ipairs(gl) do vroPullSpec(s, playerInv, g, fetched) end
        if type(rec.equip) == "table" then
            for _, k in ipairs({ "primary", "secondary", "wear" }) do
                if rec.equip[k] then vroPullSpec(s, playerInv, rec.equip[k], fetched) end
            end
            if rec.equip.primaryTag then vroPullByTag(s, playerInv, rec.equip.primaryTag, fetched) end
            if rec.equip.secondaryTag then vroPullByTag(s, playerInv, rec.equip.secondaryTag, fetched) end
            if rec.equip.wearTag then vroPullByTag(s, playerInv, rec.equip.wearTag, fetched) end
        end
        if type(rec.fixers) == "table" then
            for _, fx in ipairs(rec.fixers) do
                if not skillsMet(playerObj, fx.skills) then
                    st.skill = st.skill + 1
                else
                    if fx.item then
                        vroFixerItem(s, playerInv, fx, fetched, st)
                    elseif fx.tag or fx.tags then
                        if not vroPullSpec(s, playerInv, { tag = fx.tag, tags = fx.tags, uses = fx.uses }, fetched) then
                            st.missing = st.missing + 1
                        end
                    end
                    if fx.globalItem then vroPullSpec(s, playerInv, fx.globalItem, fetched) end
                    if type(fx.equip) == "table" then
                        for _, k in ipairs({ "primary", "secondary", "wear" }) do
                            if fx.equip[k] then vroPullSpec(s, playerInv, fx.equip[k], fetched) end
                        end
                    end
                end
            end
        end
    end
end

-- Build the part's REAL context menu off-screen and click the best enabled
-- repair option programmatically. Reuses VRO's (and vanilla's) entire option
-- pipeline -- availability, item bundles, equip chain, timed action.
-- R = this pass (player, stock, fetched, repaired), P = this part (pid, cond, reasons, fixer tallies).
local function vroTryPart(R, P)
    if not VROCore then return false end
    local playerObj, vehicle, part, cond = R.playerObj, R.vehicle, P.part, P.cond
    local matched = vroMatchedRecipes(P.ft, P.pid)
    if #matched == 0 then return false end
    P.vro = true
    vroPrefetch(R.s, playerObj, R.inv, matched, R.fetched, P.st)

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
    pcall(function() ISVehicleMechanics.doPartContextMenu(fake, part, 0, 0) end)

    local queuedHere = false
    pcall(function()
        local repairTxt = getText("ContextMenu_Repair")
        local parentOpt = nil
        for i = 1, #ctx.options do
            local o = ctx.options[i]
            if o and o.name == repairTxt and o.subOption then parentOpt = o; break end
        end
        if not parentOpt then return end
        local sub = ctx:getSubMenu(parentOpt.subOption)
        if not (sub and sub.options) then return end
        local bestOpt, bestScore = nil, -1
        local blocked = {}
        for i = 1, #sub.options do
            local o = sub.options[i]
            if o and o.notAvailable then
                blocked[#blocked + 1] = tostring(o.name)
            elseif o and o.onSelect then
                -- rank by tooltip percentages (success chance + potential repair)
                local score = 0
                pcall(function()
                    local d = (o.toolTip and o.toolTip.description) or ""
                    for num in string.gmatch(d, "(%d+)%%") do
                        score = score + (tonumber(num) or 0)
                    end
                end)
                if score > bestScore then bestScore, bestOpt = score, o end
            end
        end
        if bestOpt then
            bestOpt.onSelect(bestOpt.target, bestOpt.param1, bestOpt.param2, bestOpt.param3,
                bestOpt.param4, bestOpt.param5, bestOpt.param6, bestOpt.param7,
                bestOpt.param8, bestOpt.param9, bestOpt.param10)
            R.repaired[#R.repaired + 1] = tostring(P.pid or "part") .. " (" .. cond .. "% VRO: " .. tostring(bestOpt.name) .. ")"
            queuedHere = true
        elseif #blocked > 0 then
            -- blocked parts are named; vanilla still gets a shot
            P.reasons[#P.reasons + 1] = "VRO: " .. #blocked .. " option(s) blocked"
                .. (DEBUG and (" (" .. table.concat(blocked, " / ") .. ")") or "")
        end
    end)
    pcall(function() ctx:hideAndChildren() end)
    pcall(function() ctx:setVisible(false) end)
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

-- Score every vanilla fixer of every fixing by predicted gain; tally the ones that cannot be used.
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
                        if (not best) or gain > best.gain
                            or (gain == best.gain and stock > best.stock) then
                            best = { fixingNum = i, fixerNum = j, ft = ft, need = need, stock = stock,
                                     toolFt = toolFt, toolNeed = toolNeed, gain = gain, failCh = failCh }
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
    local ok = pullUses(R.s, inv, best.ft, best.need + (committed[best.ft] or 0), R.fetched)
    if ok and best.toolFt then
        ok = pullUses(R.s, inv, best.toolFt, best.toolNeed + (committed[best.toolFt] or 0), R.fetched)
    end
    if not ok then
        R.skipReserve = R.skipReserve + 1
        P.reasons[#P.reasons + 1] = "not enough stock above reserve"
        return false
    end
    -- mirror vanilla onFix's own gate before queueing
    local items = nil
    pcall(function()
        local fixing = fixingList:get(best.fixingNum)
        local fixer = fixing:getFixers():get(best.fixerNum)
        items = fixing:getRequiredItems(playerObj, fixer, P.invItem)
    end)
    if items == nil then
        R.skipGate = R.skipGate + 1  -- skill or requirement gate said no
        P.reasons[#P.reasons + 1] = "skill/requirements"
        return false
    end
    local queued = false
    pcall(function()
        -- vanilla onFix moves the fixers out of bags first: ISFixVehiclePartAction:isValid
        -- only looks in the main inventory, and a failed start wipes the whole queue
        ISInventoryPaneContextMenu.transferIfNeeded(playerObj, items)
        local area = part:getArea()
        if area then
            ISTimedActionQueue.add(ISPathFindAction:pathToVehicleArea(playerObj, R.vehicle, area))
        end
        ISTimedActionQueue.add(ISFixVehiclePartAction:new(playerObj, part, best.fixingNum, best.fixerNum))
        queued = true
        committed[best.ft] = (committed[best.ft] or 0) + best.need
        if best.toolFt then committed[best.toolFt] = (committed[best.toolFt] or 0) + best.toolNeed end
        local failTxt = best.failCh and (" fail " .. math.ceil(best.failCh) .. "%") or ""
        R.repaired[#R.repaired + 1] = P.pid .. " (" .. P.cond .. "% +" .. math.floor(best.gain) .. "% via " .. best.ft .. failTxt .. ")"
    end)
    return queued
end

-- One damaged part: VRO first, then vanilla. Returns true when a fix was queued.
local function repairPart(R, P)
    if P.cond <= 0 then
        -- vanilla cannot fix 0% parts, but VRO recipes often can: try VRO
        -- first; only if VRO has nothing is this truly a replace job
        if vroTryPart(R, P) then return true end
        R.replaceOnly = R.replaceOnly + 1
        P.reasons[#P.reasons + 1] = P.vro and "destroyed, VRO cannot fix it -- use Quick replace"
            or "destroyed, no VRO recipe -- use Quick replace"
        return false
    end
    -- VRO FIRST: its lua recipes supersede (and deliberately hide)
    -- several script fixings that FixingManager still returns -- the
    -- welding ones need torch USES, and queueing them produced
    -- "bugged action, cleared queue" wipes.
    if vroTryPart(R, P) then return true end
    local fixingList = nil
    pcall(function() fixingList = FixingManager.getFixes(P.invItem) end)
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
        P.reasons[#P.reasons + 1] = "best fixer only +" .. math.floor(best.gain) .. "% -- use Quick replace"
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

local MAX_PASSES = 4
local _watcher = nil

local function queueEmpty(playerObj)
    local empty = true
    pcall(function()
        local q = ISTimedActionQueue.getTimedActionQueue(playerObj)
        empty = (not q) or (not q.queue) or (#q.queue == 0)
    end)
    return empty
end

local function quickRepair(playerObj, vehicle, pass)
    pass = pass or 1
    if not playerObj or not vehicle then return end
    local R = { playerObj = playerObj, inv = playerObj:getInventory(), vehicle = vehicle,
                s = newStock(playerObj), fetched = {}, repaired = {}, committed = {},
                skipReserve = 0, skipNoFix = 0, skipGate = 0, replaceOnly = 0 }
    if pass == 1 then noBaseHalo(R) end
    local skipNames = {}   -- DEBUG: "PartId (cond%): reason" per skipped part

    local partCount = 0
    pcall(function() partCount = vehicle:getPartCount() end)
    for p = 0, partCount - 1 do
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
        if part and invItem and cond < COND_THRESHOLD then
            local P = { part = part, invItem = invItem, cond = cond, pid = "part", ft = nil, reasons = {},
                        st = { skill = 0, reserve = 0, missing = 0, noTool = 0 } }
            pcall(function() P.pid = tostring(part:getId()) end)
            pcall(function() P.ft = invItem:getFullType() end)
            if not repairPart(R, P) and #P.reasons > 0 then
                print(skipLine(P))
                skipNames[#skipNames + 1] = P.pid .. " (" .. tostring(cond) .. "%): " .. table.concat(P.reasons, "; ")
            end
        end
    end

    local repaired, fetched = R.repaired, R.fetched
    print("[EmpireQoL] QuickRepair pass " .. pass .. ": queued=" .. #repaired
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
        pcall(function()
            HaloTextHelper.addTextWithArrow(playerObj, "Quick repair pass " .. pass .. ": " .. #repaired .. " part(s) queued", "[br/]", true, HaloTextHelper.getColorGreen())
        end)
        print("[EmpireQoL] QuickRepair parts: " .. table.concat(repaired, ", "))
        -- MULTI-PASS: repairs heal partial condition per fix. When the action
        -- queue drains, run the next pass automatically until a pass queues 0.
        if pass < MAX_PASSES then
            if _watcher then Events.OnTick.Remove(_watcher); _watcher = nil end
            local ticks = 0
            _watcher = function()
                ticks = ticks + 1
                if ticks % 30 ~= 0 then return end  -- check twice a second, not every tick
                if queueEmpty(playerObj) then
                    Events.OnTick.Remove(_watcher); _watcher = nil
                    quickRepair(playerObj, vehicle, pass + 1)
                end
            end
            Events.OnTick.Add(_watcher)
        end
    else
        pcall(function()
            HaloTextHelper.addTextWithArrow(playerObj, "Quick repair: nothing repairable (see console)", "[br/]", false, HaloTextHelper.getColorWhite())
        end)
    end
end

Events.OnFillWorldObjectContextMenu.Add(function(playerNum, context, worldobjects, test)
    if test then return end
    pcall(function()
        local player = getSpecificPlayer(playerNum)
        if not (player and ISVehicleMenu and ISVehicleMenu.getVehicleToInteractWith) then return end
        local veh = nil
        pcall(function() veh = ISVehicleMenu.getVehicleToInteractWith(player) end)
        if not veh then return end
        -- only offer where base storage is actually reachable (cheap read: no base re-sweep per right-click)
        local src = nil
        local reader = EmpireQoL_BaseContainersCached or EmpireQoL_BaseContainers
        pcall(function() src = reader(player) end)
        if not src or #src == 0 then return end
        context:addOption("Empire: Quick repair from base", player, function(p, v)
            -- run OUTSIDE ISContextMenu.onMouseUp: vroTryPart reuses the
            -- context-menu singleton, and mutating it mid-click crashed
            local fired = false
            local once
            once = function()
                if fired then return end
                fired = true
                Events.OnTick.Remove(once)
                quickRepair(p, v)
            end
            Events.OnTick.Add(once)
        end, veh)
    end)
end)

-- exported for the combined FIX flow in 48_QuickReplace (replace, then repair);
-- the FIX watcher already calls this from OnTick, outside any menu handler
EmpireQoL_QuickRepair = quickRepair

print("[EmpireQoL] QuickRepair loaded: vanilla + VRO repair from base stock (best gain wins, min gain " .. MIN_GAIN .. "%, reserve " .. RESERVE .. ", VRO " .. (VROCore and "detected" or "absent") .. ")")
