-- Empire QoL :: one-use player death rescue.
--
-- The original full rescue is deliberately synchronous. A repaired character must not spend even one gameplay
-- tick at the death site: recover player-body gear, remove nearby vanilla zombies, teleport home, heal, save, and
-- consume the external request before control returns to the game. A gear-only retry is asynchronous because the
-- saved reanimated player is added to the world only after its death chunk streams in; the player stays invisible,
-- invulnerable and at the saved reanimated coordinate until that happens, then returns home in the same tick.
-- With no armed Zomboid/Lua/EmpireDeathRecovery.txt request this file does no ongoing work.

EmpireDeathRecovery = EmpireDeathRecovery or {}
local R = EmpireDeathRecovery

local REQUEST_FILE = "EmpireDeathRecovery.txt"
local DEFAULT_CLEAR_RADIUS = 20

local function trim(s)
    return tostring(s or ""):match("^%s*(.-)%s*$")
end

local function compactName(s)
    return string.lower(trim(s)):gsub("%s+", "")
end

local function readRequest()
    local reader = nil
    local ok, err = pcall(function() reader = getFileReader(REQUEST_FILE, false) end)
    if not ok then
        print("[EmpireDeathRecovery] FAILED request read: " .. tostring(err))
        return nil
    end
    if not reader then return nil end
    local request = {}
    while true do
        local line = reader:readLine()
        if not line then break end
        local key, value = line:match("^%s*([^=#]+)%s*=%s*(.-)%s*$")
        if key then request[trim(key)] = trim(value) end
    end
    reader:close()
    if request.status ~= "armed" or not request.token or request.token == "" then return nil end
    return request
end

local function writeStatus(request, status)
    local writer = nil
    local ok, err = pcall(function() writer = getFileWriter(REQUEST_FILE, true, false) end)
    if not (ok and writer) then
        print("[EmpireDeathRecovery] FAILED marker open: " .. tostring(err))
        return false
    end
    local wrote, writeErr = pcall(function()
        writer:write("status=" .. status .. "\n")
        writer:write("token=" .. tostring(request.token or "") .. "\n")
        writer:write("player=" .. tostring(request.player or "") .. "\n")
        writer:close()
    end)
    if not wrote then
        print("[EmpireDeathRecovery] FAILED marker write: " .. tostring(writeErr))
        return false
    end
    return true
end

local function playerName(player)
    local name = ""
    pcall(function()
        local d = player:getDescriptor()
        name = trim(tostring(d:getForename() or "") .. " " .. tostring(d:getSurname() or ""))
    end)
    if name == "" then pcall(function() name = trim(player:getDisplayName()) end) end
    return name
end

local function matches(player, request)
    if not player or not request then return false end
    return request.player == nil or request.player == ""
        or compactName(playerName(player)) == compactName(request.player)
end

local function heal(player)
    local ok, err = pcall(function()
        player:setGodMod(true)
        player:setInvisible(true)
        player:setHealth(1.0)
        local body = player:getBodyDamage()
        body:RestoreToFullHealth()
        body:setOverallBodyHealth(100.0)
        body:setInfected(false)
        body:setInfectionTime(-1.0)
        body:setIsFakeInfected(false)
        local parts = body:getBodyParts()
        for i = 0, parts:size() - 1 do
            local part = parts:get(i)
            part:RestoreToFullHealth()
            part:SetBitten(false)
            part:SetInfected(false)
            part:SetFakeInfected(false)
            part:setInfectedWound(false)
            part:setWoundInfectionLevel(0)
        end
    end)
    if not ok then return false, tostring(err) end
    return true
end

local function moveContainer(source, destination)
    local ok, movedOrErr = pcall(function()
        local items = source:getItems()
        local copy = {}
        for i = 0, items:size() - 1 do copy[#copy + 1] = items:get(i) end
        local moved = 0
        for _, item in ipairs(copy) do
            source:Remove(item)
            local added, addErr = pcall(function() destination:AddItem(item) end)
            if not added then
                pcall(function() source:AddItem(item) end)
                error("destination rejected " .. tostring(item) .. ": " .. tostring(addErr))
            end
            moved = moved + 1
        end
        return moved
    end)
    if not ok then return false, 0, tostring(movedOrErr) end
    return true, movedOrErr, nil
end

local function isPlayerCorpse(object)
    if not object or not instanceof(object, "IsoDeadBody") then return false end
    local ok, value = pcall(function() return object:isPlayer() end)
    return ok and value == true
end

local function isReanimatedPlayer(zombie)
    if not zombie or not instanceof(zombie, "IsoZombie") then return false end
    local ok, value = pcall(function() return zombie:isReanimatedPlayer() end)
    if ok and value == true then return true end
    ok, value = pcall(function() return zombie:getReanimatedPlayer() end)
    return ok and value ~= nil
end

local function salvagePlayerBodies(player, radius)
    local cell = getCell()
    local px, py, pz = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    local destination = player:getInventory()
    local seen, result = {}, { items = 0, corpses = 0, reanimated = 0, errors = 0 }

    local function salvage(container, kind)
        if not container or seen[container] then return end
        seen[container] = true
        local ok, count, err = moveContainer(container, destination)
        if not ok then
            result.errors = result.errors + 1
            print("[EmpireDeathRecovery] gear salvage warning: " .. tostring(err))
            return
        end
        result.items = result.items + count
        result[kind] = result[kind] + 1
    end

    for dx = -radius, radius do
        for dy = -radius, radius do
            if dx * dx + dy * dy <= radius * radius then
                local square = cell:getGridSquare(px + dx, py + dy, pz)
                if square then
                    local statics = square:getStaticMovingObjects()
                    if statics then
                        for i = 0, statics:size() - 1 do
                            local body = statics:get(i)
                            if isPlayerCorpse(body) then salvage(body:getContainer(), "corpses") end
                        end
                    end
                    local moving = square:getMovingObjects()
                    if moving then
                        for i = 0, moving:size() - 1 do
                            local zombie = moving:get(i)
                            if isReanimatedPlayer(zombie) then salvage(zombie:getInventory(), "reanimated") end
                        end
                    end
                end
            end
        end
    end
    pcall(function() destination:setDrawDirty(true) end)
    return result
end

local function isEmpireNpc(zombie)
    local ok, value = pcall(function() return zombie:getVariableBoolean("Bandit") end)
    if ok and value == true then return true end
    if type(BanditZombie) == "table" and type(BanditZombie.CacheLightB) == "table"
        and type(BanditUtils) == "table" and BanditUtils.GetZombieID then
        local id = nil
        pcall(function() id = BanditUtils.GetZombieID(zombie) end)
        if id ~= nil and BanditZombie.CacheLightB[id] ~= nil then return true end
    end
    return false
end

local function clearVanillaZombies(player, radius)
    local px, py, pz = player:getX(), player:getY(), math.floor(player:getZ())
    local list = getCell():getZombieList()
    local targets = {}
    for i = 0, list:size() - 1 do
        local zombie = list:get(i)
        local ok, close = pcall(function()
            if not zombie or zombie:isDead() or math.floor(zombie:getZ()) ~= pz then return false end
            local dx, dy = zombie:getX() - px, zombie:getY() - py
            return dx * dx + dy * dy <= radius * radius
        end)
        if ok and close and not isEmpireNpc(zombie) then targets[#targets + 1] = zombie end
    end
    local removed, errors = 0, 0
    for _, zombie in ipairs(targets) do
        local ok, err = pcall(function()
            zombie:removeFromWorld()
            zombie:removeFromSquare()
        end)
        if ok then removed = removed + 1 else
            errors = errors + 1
            print("[EmpireDeathRecovery] zombie clear warning: " .. tostring(err))
        end
    end
    return removed, errors
end

local function homePoint(request)
    local home = nil
    if type(EmpireWaypoints) == "table" and type(EmpireWaypoints.home) == "function" then
        local ok, value = pcall(EmpireWaypoints.home)
        if ok then home = value end
    end
    if home and tonumber(home.x) and tonumber(home.y) then
        return { x = tonumber(home.x), y = tonumber(home.y), z = tonumber(home.z) or 0 }
    end
    local x, y = tonumber(request.homeX), tonumber(request.homeY)
    if x and y then return { x = x, y = y, z = tonumber(request.homeZ) or 0 } end
    return nil
end

-- ---------- gear-only retry for a saved reanimated player ----------
-- A player who quits just after dying is commonly stored in reanimated.bin, not as an IsoDeadBody. The original
-- rescue searched only 20 tiles around the spawning character before the death chunk had necessarily streamed in.
-- mode=gear teleports under protection to the coordinate read from reanimated.bin by the external recovery helper,
-- waits for that exact named reanimated player to materialise, takes its whole inventory, and returns home.
local fail, gearTick
local gearWorker = false

local function stopGearWorker()
    if not gearWorker then return end
    gearWorker = false
    pcall(function() Events.OnTick.Remove(gearTick) end)
end

local function restoreProtection(g)
    if not g then return end
    pcall(function() g.player:setInvisible(g.wasInvisible == true) end)
    pcall(function() g.player:setGodMod(g.wasGod == true) end)
end

local function findSavedPlayerZombie(g)
    local zombies = getCell():getZombieList()
    local wanted = compactName(g.request.player)
    local nearest, nearestD2 = nil, nil
    local radius = math.max(20, math.min(500, tonumber(g.request.searchRadius) or 160))
    for i = 0, zombies:size() - 1 do
        local zombie = zombies:get(i)
        if isReanimatedPlayer(zombie) then
            local name = compactName(playerName(zombie))
            if wanted ~= "" and name == wanted then return zombie end
            -- Only use position as a fallback when this build exposes no descriptor name. A named old player
            -- zombie near Glen's death tile belongs to somebody else and must never be looted by this recovery.
            if name == "" then
                local ok, d2 = pcall(function()
                    local dx, dy = zombie:getX() - g.deathX, zombie:getY() - g.deathY
                    return dx * dx + dy * dy
                end)
                if ok and d2 <= radius * radius and (nearestD2 == nil or d2 < nearestD2) then
                    nearest, nearestD2 = zombie, d2
                end
            end
        end
    end
    return nearest
end

local function finishGear(g, zombie)
    local ok, count, moveErr = moveContainer(zombie:getInventory(), g.player:getInventory())
    if not ok then
        print("[EmpireDeathRecovery] gear retry warning: " .. tostring(moveErr))
        return false
    end

    -- Empty and detach only the recovered player zombie. Clearing the flag first keeps it out of the next
    -- reanimated-player save even on builds where removeFromWorld alone leaves the Java registry entry behind.
    pcall(function() zombie:setReanimatedPlayer(false) end)
    pcall(function() zombie:removeFromWorld() end)
    pcall(function() zombie:removeFromSquare() end)

    local home = homePoint(g.request)
    if not home then return false end
    local moved, moveHomeErr = pcall(function() g.player:teleportTo(home.x, home.y, home.z) end)
    if not moved then
        print("[EmpireDeathRecovery] gear retry home warning: " .. tostring(moveHomeErr))
        return false
    end
    local healed, healErr = heal(g.player)
    if not healed then
        print("[EmpireDeathRecovery] gear retry heal warning: " .. tostring(healErr))
        return false
    end
    pcall(function() g.player:getInventory():setDrawDirty(true) end)
    pcall(function() g.player:getModData().empireDeathRecoveryToken = g.request.token end)
    restoreProtection(g)
    local saved, saveErr = pcall(function() g.player:save() end)
    if not saved then
        print("[EmpireDeathRecovery] gear retry save warning: " .. tostring(saveErr))
        return false
    end
    local marked = writeStatus(g.request, "used")
    print(string.format("[EmpireDeathRecovery] GEAR COMPLETE player=%s source=%s items=%d zombie=%.1f,%.1f,%.0f home=%.1f,%.1f,%.0f%s",
        playerName(g.player), playerName(zombie), count, zombie:getX(), zombie:getY(), zombie:getZ(),
        home.x, home.y, home.z, marked and "" or " marker-retry-needed"))
    return marked
end

local function abortGear(g, reason)
    local home = homePoint(g.request)
    if home then pcall(function() g.player:teleportTo(home.x, home.y, home.z) end) end
    heal(g.player)
    restoreProtection(g)
    R.pendingGear = nil
    stopGearWorker()
    print("[EmpireDeathRecovery] GEAR FAILED; request remains armed: " .. tostring(reason))
end

gearTick = function()
    local g = R.pendingGear
    if not g then stopGearWorker(); return end
    g.ticks = g.ticks + 1
    if g.ticks % 60 == 0 then heal(g.player) end
    local zombie = findSavedPlayerZombie(g)
    if zombie then
        R.pendingGear = nil
        stopGearWorker()
        if not finishGear(g, zombie) then abortGear(g, "could not finish recovered zombie transfer") end
        return
    end
    if g.ticks >= g.maxTicks then abortGear(g, "named reanimated player did not stream in") end
end

local function startGearRecovery(player, request)
    if R.pendingGear then return false end
    local deathX, deathY = tonumber(request.deathX), tonumber(request.deathY)
    if not (deathX and deathY) then return fail("gear retry has no reanimated coordinate") end

    local wasGod, wasInvisible = false, false
    pcall(function() wasGod = player:isGodMod() end)
    pcall(function() wasInvisible = player:isInvisible() end)
    local healed, healErr = heal(player)
    if not healed then return fail("gear retry initial heal: " .. tostring(healErr)) end
    local deathZ = tonumber(request.deathZ) or 0
    local moved, moveErr = pcall(function() player:teleportTo(deathX, deathY, deathZ) end)
    if not moved then restoreProtection({player = player, wasGod = wasGod, wasInvisible = wasInvisible}); return fail("gear retry teleport: " .. tostring(moveErr)) end

    R.pendingGear = { player = player, request = request, deathX = deathX, deathY = deathY, deathZ = deathZ,
        wasGod = wasGod, wasInvisible = wasInvisible, ticks = 0,
        maxTicks = math.max(300, math.min(7200, tonumber(request.maxTicks) or 3600)) }
    if not gearWorker then gearWorker = true; Events.OnTick.Add(gearTick) end
    print(string.format("[EmpireDeathRecovery] GEAR SEARCH player=%s at %.1f,%.1f,%.0f",
        playerName(player), deathX, deathY, deathZ))
    return true
end

fail = function(reason)
    print("[EmpireDeathRecovery] FAILED; request remains armed: " .. tostring(reason))
    return false
end

function R.arm(player)
    if not player then return false end
    local request = readRequest()
    if not matches(player, request) then return false end

    local already = false
    pcall(function() already = player:getModData().empireDeathRecoveryToken == request.token end)
    if already then
        writeStatus(request, "used")
        return false
    end

    if request.mode == "gear" then return startGearRecovery(player, request) end

    local wasGod, wasInvisible = false, false
    pcall(function() wasGod = player:isGodMod() end)
    pcall(function() wasInvisible = player:isInvisible() end)

    local healed, healErr = heal(player)
    if not healed then return fail("initial heal: " .. tostring(healErr)) end

    local radius = math.max(5, math.min(50, tonumber(request.clearRadius) or DEFAULT_CLEAR_RADIUS))
    local salvaged = salvagePlayerBodies(player, radius)
    local removed, clearErrors = clearVanillaZombies(player, radius)
    local home = homePoint(request)
    if not home then return fail("no Empire base/home coordinate") end

    local teleported, teleportErr = pcall(function() player:teleportTo(home.x, home.y, home.z) end)
    if not teleported then return fail("teleport: " .. tostring(teleportErr)) end

    healed, healErr = heal(player)
    if not healed then return fail("post-teleport heal: " .. tostring(healErr)) end
    pcall(function() player:getModData().empireDeathRecoveryToken = request.token end)
    pcall(function() player:setInvisible(wasInvisible == true) end)
    pcall(function() player:setGodMod(wasGod == true) end)

    local saved, saveErr = pcall(function() player:save() end)
    if not saved then return fail("player save: " .. tostring(saveErr)) end
    local marked = writeStatus(request, "used")
    local status = marked and "COMPLETE" or "SAVED; marker retry needed"
    print(string.format("[EmpireDeathRecovery] %s player=%s items=%d corpses=%d reanimated=%d zombiesRemoved=%d salvageErrors=%d clearErrors=%d home=%.1f,%.1f,%d",
        status, playerName(player), salvaged.items, salvaged.corpses, salvaged.reanimated, removed,
        salvaged.errors, clearErrors, home.x, home.y, home.z))
    return marked
end

local function onCreatePlayer(_, player)
    local ok, err = pcall(R.arm, player)
    if not ok then fail("unhandled OnCreatePlayer error: " .. tostring(err)) end
end

local function onGameStart()
    local ok, err = pcall(R.arm, getSpecificPlayer(0))
    if not ok then fail("unhandled OnGameStart error: " .. tostring(err)) end
end

Events.OnCreatePlayer.Add(onCreatePlayer)
Events.OnGameStart.Add(onGameStart)
print("[EmpireQoL] one-use death rescue ready (idle unless EmpireDeathRecovery.txt is armed)")
