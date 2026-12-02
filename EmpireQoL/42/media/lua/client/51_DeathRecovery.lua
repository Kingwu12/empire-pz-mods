-- Empire QoL :: one-use player death recovery.
--
-- The external repair step flips localPlayers.isDead back to 0, but the saved player blob can
-- still contain fatal body damage. An armed Zomboid/Lua/EmpireDeathRecovery.txt request lets
-- that same character load once, clears the fatal state immediately, gives 30 seconds of spawn
-- protection, saves the repaired character, and disarms itself. With no armed request this file
-- does no per-frame work.

EmpireDeathRecovery = EmpireDeathRecovery or {}
local R = EmpireDeathRecovery

local REQUEST_FILE = "EmpireDeathRecovery.txt"
local PROTECTION_TICKS = 1800 -- about 30 seconds at 60 fps; paused time does not consume it
local active = nil

local function trim(s)
    return tostring(s or ""):match("^%s*(.-)%s*$")
end

local function readRequest()
    local reader = nil
    pcall(function() reader = getFileReader(REQUEST_FILE, false) end)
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
    local ok = pcall(function() writer = getFileWriter(REQUEST_FILE, true, false) end)
    if not (ok and writer) then return false end
    writer:write("status=" .. status .. "\n")
    writer:write("token=" .. tostring(request.token or "") .. "\n")
    writer:write("player=" .. tostring(request.player or "") .. "\n")
    writer:close()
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
    return request.player == nil or request.player == "" or playerName(player) == request.player
end

local function heal(player)
    pcall(function() player:setGodMod(true) end)
    pcall(function() player:setInvisible(true) end)
    pcall(function() player:setHealth(1.0) end)
    pcall(function()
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
    pcall(function()
        local stats = player:getStats()
        stats:setHunger(0)
        stats:setThirst(0)
        stats:setFatigue(0)
        stats:setEndurance(1)
    end)
end

local function finish()
    if not active then return end
    local player, request = active.player, active.request
    heal(player)
    pcall(function()
        local data = player:getModData()
        data.empireDeathRecoveryToken = request.token
    end)
    pcall(function() player:setInvisible(active.wasInvisible) end)
    pcall(function() player:setGodMod(active.wasGod) end)
    local saved = pcall(function() player:save() end)
    local marked = writeStatus(request, "used")
    Events.OnTick.Remove(R.onTick)
    active = nil
    print("[EmpireDeathRecovery] recovery " .. ((saved and marked) and "completed" or "completed with a save/marker warning"))
end

function R.onTick()
    if not active then Events.OnTick.Remove(R.onTick); return end
    active.ticks = active.ticks + 1
    -- Reassert during the vulnerable load window without doing the heavier body-part pass every frame.
    if active.ticks % 30 == 0 then
        pcall(function() active.player:setGodMod(true) end)
        pcall(function() active.player:setInvisible(true) end)
        pcall(function() active.player:setHealth(1.0) end)
    end
    if active.ticks >= PROTECTION_TICKS then finish() end
end

function R.arm(player)
    if active or not player then return false end
    local request = readRequest()
    if not matches(player, request) then return false end

    local already = false
    pcall(function() already = player:getModData().empireDeathRecoveryToken == request.token end)
    if already then
        writeStatus(request, "used")
        return false
    end

    local wasGod, wasInvisible = false, false
    pcall(function() wasGod = player:isGodMod() end)
    pcall(function() wasInvisible = player:isInvisible() end)
    active = { player = player, request = request, ticks = 0,
        wasGod = wasGod == true, wasInvisible = wasInvisible == true }
    heal(player)
    Events.OnTick.Add(R.onTick)
    pcall(function()
        HaloTextHelper.addText(player, "Death undone. 30 seconds of protection.", HaloTextHelper.getColorGreen())
    end)
    print("[EmpireDeathRecovery] armed recovery applied to " .. playerName(player)
        .. "; 30 seconds of temporary protection started")
    return true
end

Events.OnCreatePlayer.Add(function(_, player) pcall(R.arm, player) end)
Events.OnGameStart.Add(function() pcall(R.arm, getSpecificPlayer(0)) end)
print("[EmpireQoL] one-use death recovery ready (idle unless EmpireDeathRecovery.txt is armed)")
