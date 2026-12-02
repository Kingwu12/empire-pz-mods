-- EmpireQoL :: 48_QuickReplace.lua -- one-click part replacement from base spares
-- Replacement stage plus the one player-facing "Quick fix vehicle" action.
-- Vanilla only lets you REPAIR parts that have fixing recipes; destroyed (0%)
-- and recipe-less parts are replace-only. This sweeps every part and, when a
-- better spare exists in base storage, swaps it in via the vanilla flows
-- (ISVehiclePartMenu.onUninstallPart / onInstallPart -- pathing, timing and
-- skill checks included). The worn part comes back to your inventory when the
-- action completes; the next sort files it to base -- total part count is
-- preserved, so no spare-count reserve is needed.
--
-- Replace policy per part:
--   missing part          -> install best spare
--   condition <= WRECKED  -> swap for best spare
--   condition <  UPGRADE  -> swap only if the spare beats it by >= MIN_GAIN
-- Skipped (named): wheels/tires/battery/gas tank (specialized vanilla flows:
-- jack, charge, siphon), parts gated by skill/recipe, parts with no spare.
--
-- 29 Nov 2026: a FILLED slot never passed the old gate. vehicle:canInstallPart runs
-- Vehicles.InstallTest.Default, which says no while the slot holds a part, so the wrecked and
-- upgrade swaps were always skipped. A filled slot is now gated on canUninstallPart plus the install
-- table's own requirements (the checks InstallTest.Default makes once the slot is empty). A part
-- whose install table names its own test is not swapped (that test cannot be run on a filled slot,
-- and a failed install after the uninstall would leave the slot empty). The checks that need no
-- tools run first; only then are the tools fetched from base (45's EmpireQoL_FetchPartTools) for
-- vanilla's tool tests, and they go back to their shelf when a test still says no.

local DEBUG    = false   -- true: per-part gate results in console.txt
local WRECKED  = 25   -- at or below: replace unconditionally if a spare exists
local UPGRADE  = 60   -- below this, consider an upgrade swap
local MIN_GAIN = 25   -- upgrade swap must improve condition by at least this

local SPECIAL = { "tire", "wheel", "battery", "gastank", "gas_tank" }
local function isSpecialPart(pid)
    local s = tostring(pid):lower()
    for _, k in ipairs(SPECIAL) do
        if s:find(k, 1, true) then return true end
    end
    return false
end

local function bestSpare(part, minCond)
    local best, bestCond, bestCont = nil, minCond, nil
    pcall(function()
        local types = part:getItemType()
        if not types or types:isEmpty() then return end
        local conts = EmpireQoL_BaseContainers(nil)
        if not conts then return end
        for t = 0, types:size() - 1 do
            local ft = types:get(t)
            for _, c in ipairs(conts) do
                pcall(function()
                    local list = c:getAllTypeRecurse(ft)
                    if list then
                        for i = 0, list:size() - 1 do
                            local it = list:get(i)
                            local cond = it:getCondition() or 0
                            if cond > bestCond then best, bestCond, bestCont = it, cond, c end
                        end
                    end
                end)
            end
        end
    end)
    return best, bestCond, bestCont
end

-- an install table naming a test other than vanilla's Default (scripts give it by name)
local function hasOwnInstallTest(kv)
    local t = kv and kv.test
    if t == nil or t == "" or t == "Vehicles.InstallTest.Default" then return false end
    if Vehicles and Vehicles.InstallTest and t == Vehicles.InstallTest.Default then return false end
    return true
end

-- The install table's requirements, checked the way Vehicles.InstallTest.Default checks them,
-- minus its "slot must be empty" line: for a filled slot the uninstall runs first.
-- withItems = false: everything but the tools (run before anything is fetched).
local function installRequirementsMet(vehicle, part, playerObj, withItems)
    if ISVehicleMechanics and ISVehicleMechanics.cheat then return true end
    local kv = part:getTable("install")
    if not kv or not VehicleUtils then return false end
    local types = part:getItemType()
    if not types or types:isEmpty() then return false end
    if kv.requireInstalled then
        for _, v in ipairs(kv.requireInstalled:split(";")) do
            local rp = vehicle:getPartById(v)
            if not rp or not rp:getInventoryItem() then return false end
        end
    end
    if VehicleUtils.testProfession and not VehicleUtils.testProfession(playerObj, kv.professions) then return false end
    if VehicleUtils.testRecipes and not VehicleUtils.testRecipes(playerObj, kv.recipes) then return false end
    if VehicleUtils.testTraits and not VehicleUtils.testTraits(playerObj, kv.traits) then return false end
    if withItems and VehicleUtils.testItems and VehicleUtils.getItems then
        local typeToItem, tagToItem = VehicleUtils.getItems(playerObj:getPlayerNum())
        if not VehicleUtils.testItems(playerObj, kv.items, typeToItem, tagToItem) then return false end
    end
    if VehicleUtils.RequiredKeyNotFound and VehicleUtils.RequiredKeyNotFound(part, playerObj) then return false end
    return true
end

-- tools fetched for a swap that is not going ahead go back where they came from; returns how many
-- could not (they stay on the player, so the base index must be rebuilt)
local function putBack(playerObj, moves)
    local stranded = 0
    if not moves then return 0 end
    local inv = playerObj:getInventory()
    for _, m in ipairs(moves) do
        if not pcall(function() inv:Remove(m.it); m.from:addItem(m.it) end) then stranded = stranded + 1 end
    end
    return stranded
end

-- true, nil, moves when the swap may go ahead (moves = the tools fetched for it);
-- false, why, nil, stranded when a gate says no (fetched tools are put back first)
local function swapGate(playerObj, vehicle, part, filled)
    local kv = nil
    pcall(function() kv = part:getTable("install") end)
    local own = hasOwnInstallTest(kv)
    -- 1) the checks that need no tools: nothing leaves the base for a swap that cannot happen
    if filled and own then return false, "own install test " .. tostring(kv.test) .. " -- swap by hand" end
    if not own then
        local ok, r = pcall(installRequirementsMet, vehicle, part, playerObj, false)
        if not (ok and r) then return false, "skill/recipe gate (install)" end
    end
    -- 2) the tools from base, then vanilla's tests (they read the player's own inventory)
    local moves = nil
    if EmpireQoL_FetchPartTools then
        local ok, _, m = pcall(EmpireQoL_FetchPartTools, playerObj, part, filled and { "uninstall", "install" } or { "install" })
        if ok then moves = m end
    end
    local pass, why = false, "skill/recipe/tool gate (install)"
    if not filled then
        local canIn = false
        pcall(function() canIn = vehicle:canInstallPart(playerObj, part) end)
        if DEBUG then print("[EmpireQoL] QuickReplace gate " .. tostring(part:getId()) .. ": empty slot canInstallPart=" .. tostring(canIn)) end
        pass = canIn
    else
        local canOut, reqIn = false, false
        pcall(function() canOut = vehicle:canUninstallPart(playerObj, part) end)
        if canOut then
            local ok, r = pcall(installRequirementsMet, vehicle, part, playerObj, true)
            reqIn = ok and r
        end
        if DEBUG then
            print("[EmpireQoL] QuickReplace gate " .. tostring(part:getId()) .. ": canUninstallPart=" .. tostring(canOut)
                .. " installRequirements=" .. tostring(reqIn))
        end
        pass = canOut and reqIn
        if not canOut then why = "skill/recipe/tool gate (uninstall)" end
    end
    if pass then return true, nil, moves end
    return false, why, nil, putBack(playerObj, moves)
end

local function quickReplace(playerObj, vehicle)
    if not playerObj or not vehicle then return end
    local inv = playerObj:getInventory()
    local replaced, skips = {}, {}
    local moved = false
    local function skip(pid, cond, why)
        skips[#skips + 1] = tostring(pid) .. " (" .. tostring(cond) .. "%): " .. why
    end

    local partCount = 0
    pcall(function() partCount = vehicle:getPartCount() end)
    for p = 0, partCount - 1 do
        local part = nil
        pcall(function() part = vehicle:getPartByIndex(p) end)
        if part then
            local pid = "part"
            pcall(function() pid = part:getId() end)
            local hasInstall = false
            pcall(function() hasInstall = part:getTable("install") ~= nil end)
            local invItem, cond = nil, nil
            pcall(function() invItem = part:getInventoryItem() end)
            pcall(function() if invItem then cond = part:getCondition() or 0 end end)

            local wants = false
            local minCond = 0
            if hasInstall and not isSpecialPart(pid) then
                if not invItem then
                    wants, minCond = true, 0
                elseif cond and cond <= WRECKED then
                    wants, minCond = true, cond
                elseif cond and cond < UPGRADE then
                    wants, minCond = true, cond + MIN_GAIN - 1
                end
            elseif isSpecialPart(pid) and ((not invItem) or (cond and cond <= WRECKED)) then
                skip(pid, cond or "missing", "specialized part (jack/charge/siphon flow) -- do manually")
            end

            if wants then
                local spare, spareCond, fromCont = bestSpare(part, minCond)
                if not spare then
                    if (not invItem) or (cond and cond <= WRECKED) then
                        skip(pid, cond or "missing", "no spare in base")
                    end
                else
                    -- gates BEFORE touching the spare
                    local pass, why, moves, stranded = swapGate(playerObj, vehicle, part, invItem ~= nil)
                    if (stranded or 0) > 0 then moved = true end
                    if not pass then
                        skip(pid, cond or "missing", why)
                    else
                        local ok = pcall(function()
                            local src = spare:getContainer() or fromCont   -- the bag or shelf it really sits in
                            src:Remove(spare); inv:addItem(spare)
                        end)
                        if ok then
                            moved = true
                            if EmpireAutoChores and EmpireAutoChores.hold then pcall(EmpireAutoChores.hold, spare) end   -- taken from base: the auto sort leaves it on you
                            pcall(function()
                                if invItem then ISVehiclePartMenu.onUninstallPart(playerObj, part) end
                                ISVehiclePartMenu.onInstallPart(playerObj, part, spare)
                            end)
                            replaced[#replaced + 1] = tostring(pid) .. " " .. tostring(cond or "missing") .. "%->" .. tostring(spareCond) .. "%"
                        elseif putBack(playerObj, moves) > 0 then
                            moved = true   -- the spare would not move: its tools go back too
                        end
                    end
                end
            end
        end
    end

    print("[EmpireQoL] QuickReplace: queued=" .. #replaced .. " skipped=" .. #skips
        .. (#replaced > 0 and (" | " .. table.concat(replaced, ", ")) or ""))
    if moved and EmpireBaseCache and EmpireBaseCache.invalidate then pcall(EmpireBaseCache.invalidate) end
    if #skips > 0 then
        print("[EmpireQoL] QuickReplace skips: " .. table.concat(skips, " | "))
    end
    if #replaced > 0 then
        pcall(function()
            HaloTextHelper.addTextWithArrow(playerObj, "Quick replace: " .. #replaced .. " part(s) queued (worn parts ride back in your bag)", "[br/]", true, HaloTextHelper.getColorGreen())
        end)
    else
        pcall(function()
            HaloTextHelper.addTextWithArrow(playerObj, "Quick replace: nothing to swap (see console)", "[br/]", false, HaloTextHelper.getColorWhite())
        end)
    end
end

-- COMBINED FIX: King's mental model is "fix my bus", not the game's
-- repair-vs-replace taxonomy. One option does the full flow: replace the
-- destroyed/missing/recipe-less parts from base spares first, then when the
-- action queue drains hand off to QuickRepair's multi-pass to top up
-- everything patchable. Red parts that stay red afterwards mean "no spare in
-- base" -- QuickReplace names each one in its skip line.
local activeFix = {}
local function fixVehicle(playerObj, vehicle)
    if not playerObj or not vehicle then return end
    if activeFix[playerObj] then
        pcall(function()
            HaloTextHelper.addTextWithArrow(playerObj, "Quick fix vehicle is already running", "[br/]", false, HaloTextHelper.getColorWhite())
        end)
        return
    end
    activeFix[playerObj] = vehicle
    print("[EmpireQoL] QuickFixVehicle: stage 1 = replace from spares, stage 2 = repair passes")
    local replaceOK, replaceErr = pcall(quickReplace, playerObj, vehicle)
    if not replaceOK then
        activeFix[playerObj] = nil
        print("[EmpireQoL] QuickFixVehicle replace stage failed: " .. tostring(replaceErr))
        return
    end
    local ticks = 0
    local watcher
    watcher = function()
        ticks = ticks + 1
        if ticks % 30 ~= 0 then return end
        local empty = true
        pcall(function()
            local q = ISTimedActionQueue.getTimedActionQueue(playerObj)
            empty = (not q) or (not q.queue) or (#q.queue == 0)
        end)
        if empty then
            Events.OnTick.Remove(watcher)
            print("[EmpireQoL] QuickFixVehicle: replace queue drained -> repair passes")
            if EmpireQoL_QuickRepair then
                local repairOK, repairErr = pcall(EmpireQoL_QuickRepair, playerObj, vehicle, 1, {
                    blocked = {},
                    onDone = function()
                        activeFix[playerObj] = nil
                        print("[EmpireQoL] QuickFixVehicle: complete")
                    end,
                })
                if not repairOK then
                    activeFix[playerObj] = nil
                    print("[EmpireQoL] QuickFixVehicle repair stage failed: " .. tostring(repairErr))
                end
            else
                activeFix[playerObj] = nil
                print("[EmpireQoL] QuickFixVehicle repair stage unavailable")
            end
        end
    end
    Events.OnTick.Add(watcher)
end

-- Empire menu (Numpad 0) entries, same calls as the right-click rows below
EmpireQoL_FixVehicle = fixVehicle
EmpireQoL_QuickReplace = quickReplace

Events.OnFillWorldObjectContextMenu.Add(function(playerNum, context, worldobjects, test)
    if test then return end
    pcall(function()
        local player = getSpecificPlayer(playerNum)
        if not (player and ISVehicleMenu and ISVehicleMenu.getVehicleToInteractWith) then return end
        local veh = nil
        pcall(function() veh = ISVehicleMenu.getVehicleToInteractWith(player) end)
        if not veh then return end
        -- cheap read: no base re-sweep on every right-click near a vehicle
        local src = nil
        local reader = EmpireQoL_BaseContainersCached or EmpireQoL_BaseContainers
        pcall(function() src = reader(player) end)
        if not src or #src == 0 then return end
        context:addOption("Empire: Quick fix vehicle", player, fixVehicle, veh)
    end)
end)

print("[EmpireQoL] QuickFixVehicle loaded: one action replaces wrecked/missing parts, then repairs the rest from base")
