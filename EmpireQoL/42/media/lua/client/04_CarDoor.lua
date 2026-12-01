-- Empire QoL :: 04_CarDoor.lua  (1 Dec 2026)
-- King, 1 Dec 2026: "bug of getting in car happening again my character just keeps doing the walking animation even
-- when im right next to it".
--
-- WHY IT HAPPENS (read from vanilla 42.22.2): E on a car (or Enter from the right-click or V menu) goes through
-- ISVehicleMenu.onEnterAux, which queues ISPathFindAction:pathToVehicleSeat, then unlock / open door, ISEnterVehicle and
-- close door. That walk has no time limit (maxTime -1). It ends only when the engine's PathFindBehavior2 says Succeeded
-- or Failed. When something keeps the character off the exact door spot (a crew member standing there, a crate, a
-- bush, the car's own body after a bad park), it says neither, and the character walks on the spot until a movement key
-- is pressed. The car-entry lag probe (03_CarLag) saw no long frame in King's log, so this is not a hitch.
--
-- WHAT THIS DOES (your own character only; NPCs never use this queue):
--   * While the first action in your queue is that walk to a car seat, it watches how far you are from the seat's door
--     spot (the same "outside" point ISEnterVehicle:start measures).
--   * Stuck = you got no closer than STEP tiles for STUCK_MS of real time.
--   * Stuck within REACH tiles of the door spot: the walk is finished for you, so the door opens and you climb in the
--     game's own way. ISEnterVehicle:start itself accepts anyone within 2 tiles; REACH stays just inside that.
--   * Stuck further away for GIVEUP_MS: the walk is stopped (the game's own stop, which clears the queue) and a red
--     line says the way to the door is blocked, instead of walking on the spot forever.
--   * A pause or alt-tab (no update for PAUSE_MS) restarts the clock, so a paused game never counts as stuck.
--   * Each time, one "[EmpireCarDoor]" console line says which happened, the car, seat, distance and what stands at the
--     door spot (characters and solid objects on it and around it), so the cause can be fixed for good.
-- UNVERIFIED IN THE ENGINE: that ISTimedActionQueue.queues is keyed by the IsoPlayer (vanilla's own getTimedActionQueue
--   does that), that forceComplete on the walk runs the next queued action at once (vanilla's queue onCompleted), and
--   what actually blocks King's door spot. The console line answers the last one.

if EmpireCarDoor ~= nil then return end   -- loaded twice: keep the first
EmpireCarDoor = {}
local M = EmpireCarDoor
local TAG = "[EmpireCarDoor] "

M.cfg = {
    ENABLED   = true,
    REACH     = 1.9,    -- tiles from the door spot: finish the walk when stuck this close (ISEnterVehicle:start allows 2)
    STEP      = 0.12,   -- getting at least this much closer counts as progress
    STUCK_MS  = 1000,   -- no progress for this long = stuck
    GIVEUP_MS = 4000,   -- stuck this long further away than REACH: stop the walk and say so
    PAUSE_MS  = 1500,   -- a gap this long between updates is a pause or alt-tab, not being stuck
    LOOK      = 1,      -- squares around the door spot read for the console line
}
M.state = nil           -- { action, best, lastGain, lastSeen, started }
M.log = {}              -- what happened, for the test: { what = "in"|"blocked", dist = n }

local function now() return getTimestampMs() end

-- the walk to a car seat at the head of this player's queue, or nil
function M.walkOf(player)
    local Q = ISTimedActionQueue
    local qs = type(Q) == "table" and Q.queues or nil
    if type(qs) ~= "table" then return nil end
    local q = qs[player]
    local a = type(q) == "table" and type(q.queue) == "table" and q.queue[1] or nil
    if type(a) ~= "table" or a.Type ~= "ISPathFindAction" then return nil end
    local g = a.goal
    if type(g) ~= "table" or g[1] ~= "VehicleSeat" or g[2] == nil then return nil end
    return a
end

-- the seat's door spot in world tiles (what ISEnterVehicle:start measures against), or nil
function M.doorSpot(vehicle, seat)
    local x, y = nil, nil
    pcall(function()
        local outside = vehicle:getPassengerPosition(seat, "outside")
        if outside == nil then return end
        local w = Vector3f.new()
        vehicle:getWorldPos(outside:getOffset(), w)
        x, y = w:x(), w:y()
    end)
    if type(x) ~= "number" or type(y) ~= "number" then return nil end
    return x, y
end

local function distTo(player, x, y)
    local px, py = player:getX(), player:getY()
    local dx, dy = px - x, py - y
    return math.sqrt(dx * dx + dy * dy)
end

local function vehName(v)
    local n = "car"
    pcall(function() n = (tostring(v:getScriptName() or n):gsub("^Base%.", "")) end)
    return n
end

-- what stands at and around the door spot, for the console line (only runs when stuck, so cost does not matter)
function M.whatBlocks(player, x, y, vehicle)
    local found = {}
    pcall(function()
        local cell = getCell()
        local z = math.floor(player:getZ())
        local cx, cy = math.floor(x), math.floor(y)
        local seen = {}
        for dx = -M.cfg.LOOK, M.cfg.LOOK do
            for dy = -M.cfg.LOOK, M.cfg.LOOK do
                local sq = cell and cell:getGridSquare(cx + dx, cy + dy, z) or nil
                if sq then
                    local here = (dx == 0 and dy == 0) and "on the spot" or "beside it"
                    local mo = sq:getMovingObjects()
                    for i = 0, (mo and mo:size() or 0) - 1 do
                        local o = mo:get(i)
                        if o ~= player and o ~= vehicle and not seen[o] then
                            seen[o] = true
                            local what = "someone"
                            if instanceof(o, "IsoZombie") then what = "an NPC or zombie" elseif instanceof(o, "IsoPlayer") then what = "a player" end
                            pcall(function() if o:getDescriptor() and o:getDescriptor():getForename() then what = o:getDescriptor():getForename() .. " " .. tostring(o:getDescriptor():getSurname() or "") end end)
                            found[#found + 1] = what .. " (" .. here .. ")"
                        end
                    end
                    if dx == 0 and dy == 0 then
                        local objs = sq:getObjects()
                        for i = 0, (objs and objs:size() or 0) - 1 do
                            local o = objs:get(i)
                            local solid = false
                            pcall(function() solid = o:isSolid() or o:isSolidTrans() end)
                            if solid then
                                local nm = "object"
                                pcall(function() nm = tostring(o:getSprite():getName() or o:getObjectName() or nm) end)
                                found[#found + 1] = nm .. " (on the spot)"
                            end
                        end
                        pcall(function()
                            if sq:getVehicleContainer() and sq:getVehicleContainer() ~= vehicle then found[#found + 1] = "another vehicle (on the spot)" end
                        end)
                    end
                end
            end
        end
    end)
    return #found > 0 and table.concat(found, ", ") or "nothing seen"
end

local function halo(player, msg)
    pcall(function()
        HaloTextHelper.addTextWithArrow(player, msg, "[br/]", false, HaloTextHelper.getColorRed())
    end)
end

local function settle(player, a, what, dist, x, y)
    local vehicle, seat = a.goal[2], a.goal[3]
    local blocks = M.whatBlocks(player, x, y, vehicle)
    M.log[#M.log + 1] = { what = what, dist = dist }
    if what == "in" then
        print(string.format("%sstuck walking to the %s's door (seat %s) %.1f tiles away for %d ms: let you in. At the door: %s",
            TAG, vehName(vehicle), tostring(seat), dist, M.cfg.STUCK_MS, blocks))
        pcall(function() a:forceComplete() end)
    else
        print(string.format("%sstuck walking to the %s's door (seat %s) %.1f tiles away for %d ms: stopped. At the door: %s",
            TAG, vehName(vehicle), tostring(seat), dist, M.cfg.GIVEUP_MS, blocks))
        pcall(function() a:forceStop() end)
        halo(player, "Can't reach the car door: something is in the way")
    end
end

function M.onPlayerUpdate(player)
    if not M.cfg.ENABLED or player == nil then return end
    local a = M.walkOf(player)
    if a == nil then M.state = nil; return end
    local t = now()
    local s = M.state
    if s == nil or s.action ~= a then                     -- a new walk: start watching it
        local x, y = M.doorSpot(a.goal[2], a.goal[3])
        if x == nil then M.state = { action = a, lastSeen = t, done = true }; return end
        M.state = { action = a, x = x, y = y, best = distTo(player, x, y), lastGain = t, lastSeen = t }
        return
    end
    if s.done then s.lastSeen = t; return end              -- settled once; never twice for the same walk
    if (t - s.lastSeen) >= M.cfg.PAUSE_MS then             -- paused or alt-tabbed: restart the clock
        s.lastSeen, s.lastGain, s.best = t, t, distTo(player, s.x, s.y)
        return
    end
    s.lastSeen = t
    local d = distTo(player, s.x, s.y)
    if d < s.best - M.cfg.STEP then s.best = d; s.lastGain = t; return end
    local still = t - s.lastGain
    if d <= M.cfg.REACH and still >= M.cfg.STUCK_MS then
        s.done = true
        settle(player, a, "in", d, s.x, s.y)
    elseif d > M.cfg.REACH and still >= M.cfg.GIVEUP_MS then
        s.done = true
        settle(player, a, "blocked", d, s.x, s.y)
    end
end

local function guarded(player)
    local ok, err = pcall(M.onPlayerUpdate, player)
    if not ok and not M.errSaid then
        M.errSaid = true
        print(TAG .. "error (said once): " .. tostring(err))
    end
end
M.guarded = guarded

if Events and Events.OnPlayerUpdate and type(Events.OnPlayerUpdate.Add) == "function" then
    Events.OnPlayerUpdate.Add(guarded)
end
