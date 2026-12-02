-- EmpireQoL :: 48_QuickReplace.lua
-- One player-facing vehicle command.  Spares and raw repairs are deliberately
-- handled by the same allocator in 47_QuickRepair; a separate replacement pass
-- would spend a rare compatible spare before the planner could compare it with
-- abundant repair material.

local activeFix = {}

local function halo(playerObj, message)
    pcall(function()
        HaloTextHelper.addTextWithArrow(playerObj, message, "[br/]", false, HaloTextHelper.getColorWhite())
    end)
end

local function fixVehicle(playerObj, vehicle)
    if not playerObj or not vehicle then return nil end
    if activeFix[playerObj] then
        halo(playerObj, "Quick fix vehicle is already running")
        return nil
    end
    if not EmpireQoL_QuickRepair then
        halo(playerObj, "Quick fix vehicle is unavailable")
        print("[EmpireQoL] QuickFixVehicle: workshop allocator unavailable")
        return nil
    end

    activeFix[playerObj] = vehicle
    print("[EmpireQoL] QuickFixVehicle: one base-wide workshop transaction")
    local completed = false
    local ok, result = pcall(EmpireQoL_QuickRepair, playerObj, vehicle, 1, {
        onDone = function()
            completed = true
            activeFix[playerObj] = nil
            print("[EmpireQoL] QuickFixVehicle: complete")
        end,
    })
    if not ok then
        activeFix[playerObj] = nil
        print("[EmpireQoL] QuickFixVehicle failed: " .. tostring(result))
        halo(playerObj, "Quick fix vehicle failed; no success was reported")
        return nil
    end
    -- The allocator is synchronous today.  Keep the callback contract so a
    -- future server-authoritative implementation can complete asynchronously.
    if not completed and result then activeFix[playerObj] = nil end
    return result
end

EmpireQoL_FixVehicle = fixVehicle
EmpireQoL_QuickReplace = fixVehicle -- compatibility alias; no second workflow

Events.OnFillWorldObjectContextMenu.Add(function(playerNum, context, worldobjects, test)
    if test then return end
    pcall(function()
        local player = getSpecificPlayer(playerNum)
        if not (player and ISVehicleMenu and ISVehicleMenu.getVehicleToInteractWith) then return end
        local vehicle = nil
        pcall(function() vehicle = ISVehicleMenu.getVehicleToInteractWith(player) end)
        if not vehicle then return end

        -- Cheap cached presence check only; the allocator performs one fresh
        -- bounded index after the player actually clicks.
        local reader = EmpireQoL_BaseContainersCached or EmpireQoL_BaseContainers
        local containers = nil
        pcall(function() containers = reader and reader(player) or nil end)
        if not containers or #containers == 0 then return end
        context:addOption("Empire: Quick fix vehicle", player, fixVehicle, vehicle)
    end)
end)

print("[EmpireQoL] QuickFixVehicle loaded: one click plans and commits spares + repairs directly from base")
