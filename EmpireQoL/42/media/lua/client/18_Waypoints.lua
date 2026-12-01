-- Empire QoL :: 18_Waypoints.lua  (28 Nov 2026, B42.22)
-- King: "we want the teleportation... the base location is good its just super far from anything... when we
-- teleport we want the vehicle together".
-- HOME IS YOUR EMPIRE BASE (King, 30 Nov 2026: "for the travelling can you not have the defeined base ? its just wrong...
-- i had to define a river patrol place as base but having a wrong place is fucked"). There is no built-in "Base" place any
-- more: the one added on 28 Nov (the Riverside police / fire station, 6032,5238) is removed from saves where it was never
-- moved. Home is worked out from the base you painted (Empire menu, Base zone): a place you saved inside it (one called
-- "Base" first, else the first in your list), else the painted tile nearest its middle. With nothing painted, a place you
-- saved called "Base" is home. See W.home.
--
-- WHAT IT DOES
--   Save places ("waypoints") and jump between them in one click, taking your truck along.
--   Right-click the ground -> "Empire: Travel" -> pick a place, or "Save a waypoint here...".
--   Numpad 1 = one-press round trip: away from the base it takes you HOME (your Empire base, W.home); at the base
--   it takes you BACK to where you left from, truck parked on the exact spot you left it.
--
-- HOW IT IS BUILT (all verified against the 42.22.2 game jar, read-only):
--   * Player: IsoGameCharacter.teleportTo(x,y,z) is vanilla Lua-callable in single player (the game's own
--     Zombie Population map uses it) and calls ensureNotInVehicle() first, so you step out of the truck.
--   * Vehicle: no vanilla Lua moves a vehicle, but BaseVehicle.setWorldTransform(Transform) is exposed and
--     its bytecode calls Bullet.teleportVehicle(id, x, y, z, quat): the engine's own physics teleport. We read
--     the current transform (getWorldTransform), shift its origin by the world delta and write it back. The
--     origin maps x -> world X, z -> world Y, y -> height (BaseVehicle.update does exactly that mapping).
--   * The old area unloads right after the jump, so the vehicle is moved in the SAME call, before the engine
--     re-centres its chunk map. X/Y/Z are also set directly so a vehicle saved while unloading is saved at
--     the destination (the vehicle database stores the position). A short-lived OnTick then finds the vehicle
--     by its id near the target (it may be a fresh object loaded from the database), puts you back in the
--     driver's seat if you were driving, and tells you if it did not make it.
--   * Every outcome is printed to console.txt as [EmpireWaypoints] lines, so the first real trip settles
--     what the engine really does. WORST CASE: the truck stays parked where you left it (nothing is deleted).
--
-- A LONG TRIP GOES THROUGH THE VEHICLE DATABASE (King, 30 Nov 2026: "the vehicle with teleport lags behidn", and
-- "parts of the car becomes missing and it stinks into the ground"). His console: on every long trip the truck never
-- loaded at the destination, or turned up much later. Read in the 42.22.2 jar: a jump past the loaded area unloads
-- the old area at once (IsoChunkMap.Unload -> BaseVehicle.removeFromWorld) and only QUEUES its save behind the whole
-- old grid, while the destination chunks are read from the database first (WorldStreamer: nearest load first, oldest
-- save first). The truck's row is written after the destination already looked for vehicles, so it only appears
-- after the area unloads and reloads. Meanwhile BaseVehicle.update on a vehicle with no square clamps it into its
-- chunk and sets its height to 0.2 used as metres (it sinks), and a seated exit() write saves it clamped to the OLD
-- square under the new key (wrong spot). So when the destination is not loaded, the trip writes the row FIRST:
--   1. seated: veh:exit(player) and OnExitVehicle, as vanilla's ISExitVehicle does (removeFromWorld does nothing
--      while you sit in it);
--   2. truck and trailer each: the physics origin and X/Y/Z set to the destination (asleep: no physics wake-up),
--      setSquare(nil) so the save is not clamped to the old square, exit(nil) (in single player BaseVehicle.exit
--      queues VehiclesDB2.updateVehicleAndTrailer, the immediate database write, then returns false for nil),
--      then removeFromWorld (the engine's own unload step: it leaves the world, the old chunk's save finds it
--      again). If a write call fails, nothing leaves the world and the trip moves them in the world as before;
--   3. you stand still STASH_TICKS ticks (the write goes through while nothing else streams), then you jump;
--   4. the destination loads them from the database where they should be; the arrival check finds them by database
--      id only (the runtime id changes when a vehicle loads), seats you and hitches the trailer as before.
-- A short trip (the destination is already loaded) moves them in the world as before. Heights: the physics origin's
-- Y is metres, a level is 2.44949 m (the jar's constant); levels used to be added as metres.
--
-- THE TRAILER COMES TOO (King, 29 Nov 2026: the truck carry refused a truck with a trailer; he wants the trailer
-- along). Read in the 42.22.2 jar and vanilla Lua:
--   * Unhitch before the jump with vanilla's own detach: VehicleCommands.detachTrailer runs
--     vehicle:breakConstraint(player, true, false). We call that directly, because sendClientCommand is a queued
--     packet even in single player (SinglePlayerClient.sendClientCommand) and the jump cannot wait a frame: a
--     one-sided move would snap the tow. If it is still hitched afterwards, nothing moves and the halo says so.
--   * The trailer is moved in the SAME call as the truck, by the same world delta, so it keeps its exact place
--     and heading behind the tow hitch (they were hitched, so the hitch points meet). Its contents are in its own
--     parts' containers and are never touched; the auto-unload is armed for the truck only.
--   * On arrival, once the truck is on target (and you are back in the seat), the trailer is found by its
--     database id (getSqlId: the id the engine itself uses to re-find a towed partner after a reload; the short
--     runtime id can change when a vehicle streams back in), shifted again onto its spot behind where the truck
--     really is (same closed loop as the truck, up to 3 times), and re-hitched with vanilla's attach:
--     VehicleCommands.attachTrailer runs vehicleA:addPointConstraint(player, vehicleB, attachmentA, attachmentB),
--     with the attachment names the rig had (getTowAttachmentSelf / Other: "trailer", "trailerfront").
--   * Safety gate before the hitch: vehicleA:canAttachTrailer(trailer, a, b), the check vanilla's attach menu
--     uses (both have physics, neither is already hitched, hitch points under 1 tile apart, upright, facing
--     roughly the same way), and the trailer must stand on a loaded square. Not ready within ~10 s (30 looks):
--     it stays parked right behind the truck and the halo says to hitch it from the vehicle menu (V). A trailer
--     that has not streamed in goes to the late watch with the truck. It is never deleted or dropped.
--
-- PERFORMANCE: no per-frame work at rest. The only handlers are the right-click menu (runs when you open it),
-- one key, OnEnterVehicle (remembers which vehicle is yours) and OnGameStart. During a trip a short OnTick
-- (<= 30 s, every 20th tick does anything) runs and removes itself; a trailer adds one more cell walk per look.
--
-- SAFETY: blocked while a zombie is chasing or very close. Queued timed actions are cleared. A trailer is
-- unhitched before the jump and hitched again after it (above); three vehicles hitched in a row are refused.
-- The arrival square is checked once the area loads: water, a wall or a tree and you are moved to the nearest
-- free tile. Waypoints live in the world's ModData ("EmpireWaypoints"), so they survive a death and a new character.
--
-- UNVERIFIED until the first real trip with a trailer: that the trailer streams in with the truck (it is moved
-- the same way), and that a hitch made right after the arrival holds (canAttachTrailer gates it; the engine then
-- eases the hitch in over 2 s itself, checkTrailerAttachTime). At a saved truck spot with a wall right behind
-- it the trailer can clip the wall (it keeps the layout it had when you left): the Empire menu's Unstick helps.

EmpireWaypoints = EmpireWaypoints or {}
local W = EmpireWaypoints

local CFG = {
    MAX_WAYPOINTS  = 12,
    VEHICLE_REACH  = 14,    -- tiles: YOUR vehicle this close (or the one you sit in) travels with you
    NEAREST_REACH  = 8,     -- tiles: from the menu any vehicle this close can be picked, and named in the entry
    HOME_NAME      = "Base",
    HOME_RADIUS    = 60,    -- tiles from the home spot that count as "at home" for Numpad 1
    HOME_MARGIN    = 10,    -- tiles around the painted Empire base that count as "at home" too
    BLOCK_WHEN_CHASED = true,
    VERIFY_TICKS   = 1800,  -- the arrival check gives up after this many ticks (~30 s); a far truck streams in late
    VERIFY_EVERY   = 20,    -- and only does anything on every Nth tick
    VEHICLE_TOL    = 6,     -- tiles: the vehicle counts as arrived when it is this close to its target
    VEHICLE_TRIES  = 4,     -- looks at a vehicle that is loaded but off target (after the fixes) before reporting it
    LATE_MINUTES   = 20,    -- game minutes the late watch keeps looking for a vehicle that never streamed in
    VEHICLE_FIXES  = 3,     -- times the vehicle is shifted onto its target again when it landed off (see onTick)
    SAFE_RADIUS    = 10,    -- tiles searched for a free square when the arrival square is blocked
    TRAILER_TOL    = 0.5,   -- tiles: the trailer is in place when its centre is this close to its spot behind the truck
    TRAILER_FAR    = 3,     -- tiles: left further than this from its spot, the halo says where it is
    TRAILER_LOOKS  = 30,    -- looks (20 ticks apart, ~10 s) the trailer gets to load and be ready before it is left parked
    OLD_SEED = { name = "Base", x = 6032, y = 5238 },  -- the built-in Base of 28 Nov: removed on load when never moved
    STASH_TICKS    = 40,    -- long trip: ticks you stand still after the vehicle's database write, before the jump
    LEVEL_M        = 2.44949,   -- metres per level in the physics frame (BaseVehicle.update's constant)
    FOOT_REACH     = 7,     -- tiles around the truck's centre read for its outline (a 9 m 6x6 reaches ~5)
    CLEAR_RADIUS   = 8,     -- tiles searched for a clear spot when the truck lands across a wall (see W.clearSpot)
}
W.CFG = CFG

local TAG = "[EmpireWaypoints] "
local pending = nil     -- the trip being verified (nil when idle)
local late = nil        -- a vehicle the arrival check gave up on before it streamed in (see lateCheck)

-- ---------- small helpers ----------

local function say(player, msg, kind)
    if player then
        pcall(function()
            local c = HaloTextHelper.getColorWhite()
            if kind == "ok" then c = HaloTextHelper.getColorGreen()
            elseif kind == "bad" then c = HaloTextHelper.getColorRed() end
            HaloTextHelper.addTextWithArrow(player, msg, "[br/]", false, c)
        end)
    end
    print(TAG .. msg)
end

W.say = say

local function store()
    local d = ModData.getOrCreate("EmpireWaypoints")
    d.list = d.list or {}
    return d
end
W.store = store

local function lower(s) return string.lower(tostring(s or "")) end

local function indexOf(d, name)
    local n = lower(name)
    for i, w in ipairs(d.list) do
        if lower(w.name) == n then return i, w end
    end
    return nil
end

local function dist(ax, ay, bx, by)
    local dx, dy = ax - bx, ay - by
    return math.sqrt(dx * dx + dy * dy)
end

local function eachVehicle(fn)
    local set = nil
    pcall(function() set = getCell():getVehicles() end)
    if not set then return end
    -- IsoCell.getVehicles() returns a java.util.Set in 42.22: there is no get(i), and calling it makes the engine
    -- log a Java stack on every right-click. Iterate; size()/get(i) is only a last resort.
    local ok = pcall(function()
        local it = set:iterator()
        while it:hasNext() do fn(it:next()) end
    end)
    if not ok then
        pcall(function()
            for i = 1, set:size() do fn(set:get(i - 1)) end
        end)
    end
end
W.eachVehicle = eachVehicle

local function vehId(v)
    local id = nil
    pcall(function() id = v:getId() end)
    return id
end

local function vehName(v)
    local n = "vehicle"
    pcall(function() n = (tostring(v:getScriptName() or n):gsub("^Base%.", "")) end)
    return n
end
W.vehicleName = vehName

-- the vehicle database id (stays the same when a vehicle streams back in; -1 = not saved yet)
local function sqlId(v)
    local s = nil
    pcall(function() s = v:getSqlId() end)
    if s == -1 then s = nil end
    return s
end

-- The rig around a picked vehicle: the truck that drives and the trailer it pulls (nil when it pulls nothing).
-- Picking the trailer itself gives the truck pulling it. Three hitched in a row: nil, nil, "chain".
local function rigOf(v)
    local towing, towedBy = nil, nil
    pcall(function() towing = v:getVehicleTowing() end)
    pcall(function() towedBy = v:getVehicleTowedBy() end)
    if towedBy then
        if towing then return nil, nil, "chain" end
        local up = nil
        pcall(function() up = towedBy:getVehicleTowedBy() end)
        if up then return nil, nil, "chain" end
        return towedBy, v
    end
    if towing then
        local further = nil
        pcall(function() further = towing:getVehicleTowing() end)
        if further then return nil, nil, "chain" end
        return v, towing
    end
    return v, nil
end

-- Which vehicle comes along. The one you sit in; else YOUR vehicle (the last one you drove) if it is within
-- VEHICLE_REACH; else, only when `anyNearby`, the nearest vehicle within NEAREST_REACH (menu picks).
-- Returns truck, nil, trailer (trailer nil when it tows nothing), or nil, why.
local function pickVehicle(player, anyNearby)
    local v = nil
    pcall(function() v = player:getVehicle() end)
    if not v then
        local mine = store().mine
        local px, py = player:getX(), player:getY()
        if mine then
            eachVehicle(function(c)
                if vehId(c) == mine and dist(c:getX(), c:getY(), px, py) <= CFG.VEHICLE_REACH then v = c end
            end)
        end
        if not v and anyNearby then
            local bd = CFG.NEAREST_REACH
            eachVehicle(function(c)
                local d = dist(c:getX(), c:getY(), px, py)
                if d <= bd then v, bd = c, d end
            end)
        end
    end
    if not v then return nil end
    local truck, trailer, why = rigOf(v)
    if not truck then return nil, why end
    return truck, nil, trailer
end
W.pickVehicle = pickVehicle

-- "Tatra815" or "Tatra815 and its trailer", for menu rows and halos
local function rigName(truck, trailer)
    return vehName(truck) .. (trailer and " and its trailer" or "")
end
W.rigName = rigName

-- the travel safety rule: a zombie chasing you or very close. Shared with 33_TrailerPlace.
local function zombiesNear(player)
    local near = false
    pcall(function()
        local s = player:getStats()
        near = s:getNumChasingZombies() > 0 or s:getNumVeryCloseZombies() > 0
    end)
    return near
end
W.zombiesNear = zombiesNear

local function canTravel(player)
    if not player or player:isDead() then return false, "You can't travel right now" end
    if pending then return false, "Still arriving, give it a second" end
    if CFG.BLOCK_WHEN_CHASED then
        if zombiesNear(player) then return false, "Zombies are on you: lose them first (travel is blocked while chased)" end
    end
    return true
end

-- ---------- moving a vehicle ----------

-- BaseVehicle.setWorldTransform -> Bullet.teleportVehicle. The transform origin is (worldX, height, worldY)
-- in the physics frame, so we shift it by the world delta instead of relying on the engine's offsets.
-- 28 Nov 2026, first real trip: the truck landed 69 tiles from the target (about 49 on each axis), because the
-- physics frame re-centres when the player teleports. The arrival check therefore calls this again, from where
-- the truck actually is once the destination has loaded (closed loop), and every call logs what it saw.
local function moveVehicle(veh, x, y, z, why, asleep)
    local ok = false
    pcall(function()
        -- allocTransform is STATIC in the jar (class BaseVehicle); Transform.new() is the public constructor
        local t, pooled = nil, false
        pcall(function() t = Transform.new() end)
        if not t then pcall(function() t = BaseVehicle.allocTransform(); pooled = true end) end
        if not t then return end
        veh:getWorldTransform(t)
        local o = t:getOrigin()
        local ox, oy, oz = o:x(), o:y(), o:z()
        local vx, vy, vz = veh:getX(), veh:getY(), veh:getZ()
        local dx, dy, dz = x - vx, y - vy, z - vz
        o:set(ox + dx, oy + dz * CFG.LEVEL_M, oz + dy)   -- height is metres: levels x 2.44949
        veh:setWorldTransform(t)
        if pooled then pcall(function() BaseVehicle.releaseTransform(t) end) end
        ok = true
        print(string.format(TAG .. "move%s: world (%.1f,%.1f,%.1f) physics origin (%.1f,%.1f,%.1f) shifted by (%.1f,%.1f,%.1f)",
            why and (" " .. why) or "", vx, vy, vz, ox, oy, oz, dx, dy, dz))
    end)
    -- also write the fields: if the chunk unloads before the next physics update the vehicle database
    -- saves the vehicle where these say it is (the destination), not where it was
    pcall(function() veh:setX(x); veh:setY(y); veh:setZ(z) end)
    if not asleep then pcall(function() veh:setPhysicsActive(true) end) end
    return ok
end
W.moveVehicle = moveVehicle

-- ---------- out of the seat and back in, the way the game does it ----------
-- King, 30 Nov 2026: "i think the can't enter vehicle bug comes after tping". Read in the 42.22.2 jar and vanilla Lua:
--   * vanilla's exit (ISExitVehicle:perform) is vehicle:exit(chr), setCharacterPosition(chr, seat, "outside"),
--     chr:PlayAnim("Idle"), OnExitVehicle, updateHasExtendOffsetForExitEnd(chr). The trip did the first and the event
--     only (teleportTo's own ensureNotInVehicle does the same two), so you left the seat still in the seated pose.
--   * the game's re-seat after a load (IsoCell.putInVehicle) seats you at the INSIDE position and fires
--     OnEnterVehicle; vanilla's enter (ISEnterVehicle) calls vehicle:enter, then setCharacterPosition "inside", the
--     idle seat anim and OnEnterVehicle. The trip called vehicle:enter(0, player) alone, which seats you at the
--     OUTSIDE (door) position, half in.
local function leaveSeat(veh, player)
    local seat = 0
    pcall(function() seat = veh:getSeat(player) end)
    local ok = false
    pcall(function() ok = veh:exit(player) end)
    pcall(function() veh:setCharacterPosition(player, seat, "outside") end)
    pcall(function() player:PlayAnim("Idle") end)
    pcall(function() triggerEvent("OnExitVehicle", player) end)
    pcall(function() veh:updateHasExtendOffsetForExitEnd(player) end)
    return ok
end
W.leaveSeat = leaveSeat

local function takeSeat(veh, player, seat)
    seat = seat or 0
    local entered = false
    pcall(function() entered = veh:enter(seat, player) end)
    if not entered then return false end
    pcall(function() veh:setCharacterPosition(player, seat, "inside") end)
    pcall(function() veh:playPassengerAnim(seat, "idle") end)
    pcall(function() triggerEvent("OnEnterVehicle", player) end)   -- the vehicle check, Numpad 1's "mine", the crew
    return true
end
W.takeSeat = takeSeat

-- ---------- a clear spot for the truck ----------
-- King's console, 30 Nov: after both trips home he could not get back in the Tatra. The log shows him knocked back
-- with no attacker each time he tried (PlayerHitReactionState "zombie is null" = IsoGameCharacter.onHitByVehicle),
-- none before the first trip, and he deleted the first truck. A vehicle only hits you while it moves
-- (BaseVehicle.shouldCollideWithCharacters: engine on and over 0.05 m/s, or over 1 m/s). The trip puts the truck's
-- centre on the waypoint's saved truck spot but keeps the heading it had where you left, and nothing looked at its
-- outline, so a long truck could land across the station wall or the compound fence and keep shoving against it.
-- Now, once it has loaded, its outline is read from the engine (vehicle:isIntersectingSquare, the test the game uses
-- for the squares a vehicle covers) and checked tile by tile: a solid tile, a tree, water, a wall or fence between
-- two covered tiles, or another vehicle. If anything is in the way it is moved to the nearest spot within
-- CLEAR_RADIUS tiles where the same outline is clear, before you are put back in the seat.
-- UNVERIFIED in game: that this was the cause (the console cannot show the truck shaking), and the outline read.
local function outlineOf(v)
    local cx, cy, cz = math.floor(v:getX()), math.floor(v:getY()), math.floor(v:getZ())
    local list, set = {}, {}
    local R = CFG.FOOT_REACH
    for x = cx - R, cx + R do
        for y = cy - R, cy + R do
            local hit = false
            pcall(function() hit = v:isIntersectingSquare(x, y, cz) end)
            if hit then list[#list + 1] = { x = x, y = y }; set[x .. "," .. y] = true end
        end
    end
    return list, set, cz
end
W.outlineOf = outlineOf

-- What blocks one tile of an outline: a short reason, "you", "unloaded" (not loaded), or nil (clear). (x, y) is where
-- the tile is checked; t is the same tile in the outline's own frame, whose west / north neighbours in `set` decide
-- whether a wall on its edge runs through the outline. Shared with 33_TrailerPlace.
local function tileBlocked(t, set, x, y, z, others, avoid)
    if avoid and avoid[x .. "," .. y] then return "you" end
    local sq = nil
    pcall(function() sq = getCell():getGridSquare(x, y, z) end)
    if not sq then return "unloaded" end
    local why = nil
    pcall(function() if sq:isSolid() or sq:isSolidTrans() then why = "a wall" end end)
    if not why then pcall(function() if sq:HasTree() then why = "a tree" end end) end
    if not why then pcall(function() if sq:hasWater() then why = "water" end end) end
    if not why and IsoFlagType then
        -- a wall or fence on this tile's west / north edge, with the outline on both sides of it
        pcall(function()
            if IsoFlagType.collideW and sq:has(IsoFlagType.collideW) and set[(t.x - 1) .. "," .. t.y] then why = "a wall" end
            if not why and IsoFlagType.collideN and sq:has(IsoFlagType.collideN) and set[t.x .. "," .. (t.y - 1)] then why = "a wall" end
        end)
    end
    if not why then
        for _, o in ipairs(others) do
            local hit = false
            pcall(function() hit = o:isIntersectingSquare(x, y, z) end)
            if hit then why = "the " .. vehName(o); break end
        end
    end
    return why
end
W.tileBlocked = tileBlocked

-- what blocks the outline shifted by (dx, dy): a short reason, "unloaded" when a tile is not loaded, or nil (clear)
local function outlineBlocked(list, set, z, dx, dy, others, avoid)
    for _, t in ipairs(list) do
        local x, y = t.x + dx, t.y + dy
        local why = tileBlocked(t, set, x, y, z, others, avoid)
        if why == "you" or why == "unloaded" then return why end
        if why then return why, x, y end
    end
    return nil
end

-- nil when the truck stands clear (or its outline could not be read); else the reason and the nearest clear shift
-- (dx, dy), or the reason alone when no clear spot is in reach. `skip` = vehicles not to count (its own trailer);
-- `player` = when set, the shifted outline keeps off the tile you stand on.
function W.clearSpot(v, skip, player)
    local list, set, z = outlineOf(v)
    if #list == 0 then return nil end
    local vx, vy = v:getX(), v:getY()
    local others = {}
    eachVehicle(function(o)
        if o ~= v and not (skip and skip[o]) and dist(o:getX(), o:getY(), vx, vy) <= 2 * CFG.FOOT_REACH + CFG.CLEAR_RADIUS then
            others[#others + 1] = o
        end
    end)
    local avoid = nil
    if player then
        pcall(function() avoid = { [math.floor(player:getX()) .. "," .. math.floor(player:getY())] = true } end)
    end
    local why, bx, by = outlineBlocked(list, set, z, 0, 0, others, nil)
    if not why or why == "unloaded" then return nil end
    for r = 1, CFG.CLEAR_RADIUS do
        local best, bd = nil, nil
        for dx = -r, r do
            for dy = -r, r do
                if math.max(math.abs(dx), math.abs(dy)) == r then
                    local d2 = dx * dx + dy * dy
                    if (not bd or d2 < bd) and not outlineBlocked(list, set, z, dx, dy, others, avoid) then
                        best, bd = { dx, dy }, d2
                    end
                end
            end
        end
        if best then return why, best[1], best[2], bx, by end
    end
    return why, nil, nil, bx, by
end

-- Long trip, step 2 (see the header). The vehicle already carries its destination. dbWrite queues its database row
-- (setSquare(nil) first, so the save is not clamped to the old square); when the call fails the square is put back
-- and nothing else happens. dbRemove then takes it out of the world the way the engine's own unload does.
local function dbWrite(veh, why)
    local old = nil
    pcall(function() old = veh:getSquare() end)
    pcall(function() veh:setSquare(nil) end)
    local ok = pcall(function() veh:exit(nil) end)
    if not ok and old then pcall(function() veh:setSquare(old) end) end
    print(string.format(TAG .. "db write %s: %s sql=%s at (%.1f,%.1f,%.1f): %s", why, vehName(veh), tostring(sqlId(veh)),
        veh:getX(), veh:getY(), veh:getZ(), ok and "queued" or "FAILED, square put back"))
    return ok
end
local function dbRemove(veh, why)
    local a = pcall(function() veh:removeFromWorld() end)
    local b = pcall(function() veh:removeFromSquare() end)
    print(TAG .. "out of the world " .. why .. ": " .. vehName(veh) .. " removeFromWorld=" .. tostring(a) .. " removeFromSquare=" .. tostring(b))
end
W.dbWrite, W.dbRemove = dbWrite, dbRemove

-- ---------- arrival check (short-lived OnTick) ----------

local onTick   -- forward

local function finish(p, msg, kind)
    if msg then say(getSpecificPlayer(0), msg, kind) end
    pending = nil
    Events.OnTick.Remove(onTick)
end

local function freeSquare(sq)
    if not sq then return false end
    local free = false
    pcall(function() free = sq:isFree(false) and sq:hasFloor() end)
    pcall(function() if sq:hasWater() then free = false end end)
    pcall(function()
        -- B42.22 renamed PropertyContainer:Is to :has (the old call threw 'tried to call nil' and filled the console)
        if IsoFlagType and IsoFlagType.water and sq:getProperties():has(IsoFlagType.water) then free = false end
    end)
    pcall(function() if sq:HasTree() then free = false end end)
    return free
end

local function safeLanding(player, p)
    local sq = nil
    pcall(function() sq = getCell():getGridSquare(p.ptx, p.pty, p.ptz) end)
    if freeSquare(sq) then return end
    local cx, cy, cz = math.floor(p.ptx), math.floor(p.pty), math.floor(p.ptz)
    for r = 1, CFG.SAFE_RADIUS do
        for dx = -r, r do
            for dy = -r, r do
                if math.max(math.abs(dx), math.abs(dy)) == r then
                    local s = nil
                    pcall(function() s = getCell():getGridSquare(cx + dx, cy + dy, cz) end)
                    if freeSquare(s) then
                        pcall(function() player:teleportTo(cx + dx + 0.5, cy + dy + 0.5, cz) end)
                        print(TAG .. "arrival square blocked, moved " .. dx .. "," .. dy)
                        return
                    end
                end
            end
        end
    end
    print(TAG .. "arrival square blocked and no free square within " .. CFG.SAFE_RADIUS)
end

-- by the database id first (it survives a vehicle streaming back in), else by the runtime id as before
local function findVehicle(id, sid)
    local found, byId = nil, nil
    eachVehicle(function(c)
        local cs = sid and sqlId(c) or nil
        if sid and cs == sid then found = c
        elseif vehId(c) == id and not cs then byId = c end   -- a known, different database id is another vehicle
    end)
    return found or byId
end

-- ---------- the trailer: unhitch before the jump, hitch again behind the truck after it ----------

local function towAttachments(truck)
    local a, b = nil, nil
    pcall(function() a = truck:getTowAttachmentSelf(); b = truck:getTowAttachmentOther() end)
    return a or "trailer", b or "trailer"
end

-- vanilla's detach (VehicleCommands.detachTrailer), called directly so it happens before the jump in this call
local function detachTrailer(player, truck)
    pcall(function() truck:breakConstraint(player, true, false) end)
    local still = true
    pcall(function() still = truck:getVehicleTowing() ~= nil end)
    print(TAG .. "unhitch trailer from " .. vehName(truck) .. ": " .. (still and "STILL HITCHED, trip refused" or "ok"))
    return not still
end

-- distance between the truck's tow hitch and the trailer's hitch point (console only; nil when unknown)
local function hitchGap(truck, tr, a, b)
    if not Vector3f then return nil end
    local g = nil
    pcall(function()
        local h = truck:getTowingWorldPos(a, Vector3f.new())
        local k = tr:getTowedByWorldPos(b, Vector3f.new())
        if h and k then g = dist(h:x(), h:y(), k:x(), k:y()) end
    end)
    return g
end

local function gapText(g) return g and string.format("%.2f", g) or "?" end

-- One look at the trailer. t = {id, sid, name, dx, dy, dz (its offset from the truck at departure), a, b, fixes, looks}.
-- Returns "wait" (look again), "attached", "parked" (left unhitched behind the truck) or "missing" (not loaded).
local function trailerStep(t, truck, player, final)
    t.looks = t.looks + 1
    local tx, ty, tz = nil, nil, nil
    pcall(function() tx, ty, tz = truck:getX() + t.dx, truck:getY() + t.dy, truck:getZ() + t.dz end)
    if not tx then return final and "missing" or "wait" end
    t.tx, t.ty = tx, ty
    local tr = findVehicle(t.id, t.sid)
    if not tr then
        if final or t.looks >= CFG.TRAILER_LOOKS then
            print(TAG .. "trailer " .. t.name .. " not in the loaded world after " .. t.looks .. " looks")
            return "missing"
        end
        return "wait"
    end
    local gx, gy = tr:getX(), tr:getY()
    local gap = dist(gx, gy, tx, ty)
    t.gap, t.gx, t.gy = gap, gx, gy
    if gap > CFG.TRAILER_TOL and t.fixes < CFG.VEHICLE_FIXES and not final then
        -- it landed off its spot (the physics frame re-centred, or the truck was shifted after it): put it back behind
        t.fixes = t.fixes + 1
        local moved = moveVehicle(tr, tx, ty, tz, "trailer fix " .. t.fixes)
        print(string.format(TAG .. "trailer fix %d: %s was %.1f tiles from its spot behind the %s; shifted onto (%.1f,%.1f) moved=%s",
            t.fixes, t.name, gap, vehName(truck), tx, ty, tostring(moved)))
        return "wait"
    end
    local sq, can = nil, false
    pcall(function() sq = tr:getSquare() end)
    if sq then pcall(function() can = truck:canAttachTrailer(tr, t.a, t.b) end) end
    if can then
        pcall(function() truck:addPointConstraint(player, tr, t.a, t.b) end)
        local now = nil
        pcall(function() now = truck:getVehicleTowing() end)
        if now and (vehId(now) == vehId(tr)) then
            print(string.format(TAG .. "trailer %s hitched to %s again (%s/%s), %.2f tiles from its spot, hitch gap %s, look %d",
                t.name, vehName(truck), tostring(t.a), tostring(t.b), gap, gapText(hitchGap(truck, tr, t.a, t.b)), t.looks))
            return "attached"
        end
        print(TAG .. "trailer: addPointConstraint did not hitch " .. t.name .. " (look " .. t.looks .. ")")
    end
    if final or t.looks >= CFG.TRAILER_LOOKS then
        print(string.format(TAG .. "trailer %s left parked, not hitched: square=%s canAttach=%s, %.2f tiles from its spot, hitch gap %s",
            t.name, tostring(sq ~= nil), tostring(can), gap, gapText(hitchGap(truck, tr, t.a, t.b))))
        return "parked"
    end
    return "wait"
end

local function parkedText(t, truckName)
    if t.gap and t.gap > CFG.TRAILER_FAR and t.gx then
        return string.format("The trailer ended up %d tiles from its spot behind the %s (%d,%d), not hitched: tow it over yourself",
            math.floor(t.gap + 0.5), truckName, math.floor(t.gx), math.floor(t.gy))
    end
    return "The trailer is parked right behind the " .. truckName .. ", not hitched (it was not ready): hitch it from the vehicle menu (V)"
end

-- the trailer part of the arrival check, once the truck is done (p.msg / p.note hold the truck's halo)
local function trailerLook(p, v, player, final)
    local t = p.trailer
    if not v then
        print(TAG .. "trailer: the " .. p.vname .. " left the loaded world before the trailer was hitched")
        return finish(p, p.msg .. p.note .. ". The trailer is not hitched: it should be right behind the truck", "bad")
    end
    local st = trailerStep(t, v, player, final)
    if st == "wait" then return end
    if st == "attached" then return finish(p, p.msg .. " and its trailer" .. p.note, "ok") end
    if st == "missing" then
        W.watchLate(p)
        return finish(p, p.msg .. p.note .. string.format(". The trailer has not loaded yet: it should appear behind the %s near %d,%d. Watching for it.",
            p.vname, math.floor(t.tx or p.vtx), math.floor(t.ty or p.vty)), "bad")
    end
    return finish(p, p.msg .. p.note .. ". " .. parkedText(t, p.vname), "bad")
end

onTick = function()
    local p = pending
    if not p then Events.OnTick.Remove(onTick); return end
    p.ticks = p.ticks + 1
    if p.stage == "stash" then
        -- long trip: the vehicle's database row is being written; then you jump (see the header)
        if p.ticks < CFG.STASH_TICKS then return end
        p.stage, p.ticks = nil, 0
        local okTp = pcall(function() getSpecificPlayer(0):teleportTo(p.ptx, p.pty, p.ptz) end)
        print(string.format(TAG .. "jump after the database write: player -> (%.0f,%.0f,%.0f) ok=%s", p.ptx, p.pty, p.ptz, tostring(okTp)))
        if not okTp then
            return finish(p, string.format("The teleport call failed (see console). The %s was already sent ahead: it is at %d,%d",
                p.vname, math.floor(p.vtx), math.floor(p.vty)), "bad")
        end
        return
    end
    local timeout = p.ticks >= CFG.VERIFY_TICKS
    if p.ticks % CFG.VERIFY_EVERY ~= 0 and not timeout then return end
    local player = getSpecificPlayer(0)
    if not player then return finish(p) end
    local sq = nil
    pcall(function() sq = getCell():getGridSquare(p.ptx, p.pty, p.ptz) end)
    if not sq then
        if timeout then finish(p, "Arrival area never loaded (" .. p.name .. "). Try again.", "bad") end
        return
    end
    if not p.landed then
        p.landed = true
        -- a square he stood on himself (Back, a saved spot) is not second-guessed: the truck or a zombie standing
        -- on it read as "blocked" and moved him off his own doorstep (console 28 Nov)
        if not p.seated and not p.stood then safeLanding(player, p) end
    end
    if not p.vid then
        return finish(p, "Arrived at " .. p.name, "ok")
    end
    local v = findVehicle(p.dbCarry and nil or p.vid, p.vsid)   -- from the database: by its database id only
    if p.truckDone then return trailerLook(p, v, player, timeout) end   -- the truck is in, only the trailer is left
    local d, vx, vy = nil, nil, nil
    if v then pcall(function() vx, vy = v:getX(), v:getY(); d = dist(vx, vy, p.vtx, p.vty) end) end
    -- 28 Nov: the truck had not streamed in yet when four looks 20 ticks apart (80 ticks) gave up on it.
    -- A vehicle that is not loaded uses no look; the trip waits for it until VERIFY_TICKS.
    if not (v and d) and not timeout then
        if p.ticks % 300 == 0 then print(TAG .. "waiting for " .. p.vname .. " to load, ticks=" .. p.ticks) end
        return
    end
    p.tries = p.tries + 1
    print(TAG .. "check " .. p.tries .. ": vehicle " .. p.vname .. " id=" .. tostring(p.vid)
        .. ((v and d) and string.format(" found at (%.0f,%.0f), %.1f tiles from target (%.0f,%.0f)", vx, vy, d, p.vtx, p.vty)
            or " not in the loaded world")
        .. " fixes=" .. tostring(p.fixes) .. " ticks=" .. p.ticks)
    if v and d and d <= CFG.VEHICLE_TOL and not p.cleared then
        -- landed across a wall, a tree or another vehicle? move it clear before anyone gets in (see W.clearSpot)
        p.cleared = true
        local skip = {}
        if p.trailer then
            local tr = findVehicle(p.trailer.id, p.trailer.sid)
            if tr then skip[tr] = true end
        end
        local ok, why, cdx, cdy, bx, by = pcall(W.clearSpot, v, skip, (not p.seated) and player or nil)
        if ok and why then
            if cdx then
                local nx, ny = vx + cdx, vy + cdy
                local moved = moveVehicle(v, nx, ny, p.vtz, "clear spot")
                print(string.format(TAG .. "landing spot blocked by %s at %d,%d: moved the %s %d,%d tiles to (%.0f,%.0f) moved=%s",
                    tostring(why), bx or 0, by or 0, p.vname, cdx, cdy, nx, ny, tostring(moved)))
                p.vtx, p.vty = nx, ny
                p.clearNote = " (parked clear of " .. tostring(why) .. ")"
                p.tries = p.tries - 1     -- moving it clear does not use up a look
                return
            end
            print(string.format(TAG .. "landing spot blocked by %s at %d,%d and no clear spot within %d tiles",
                tostring(why), bx or 0, by or 0, CFG.CLEAR_RADIUS))
            p.clearNote = " (it is up against " .. tostring(why) .. ": if it shakes, use Unstick in the Empire menu)"
        elseif not ok then
            print(TAG .. "clear spot check failed: " .. tostring(why))
        end
    end
    if v and d and d <= CFG.VEHICLE_TOL then
        p.truckDone = true
        pcall(function() v:setPhysicsActive(true) end)
        pcall(function()
            print(string.format(TAG .. "%s at rest check: speed %.2f m/s, engine %s", p.vname, v:getSpeed2D(),
                v:isEngineRunning() and "running" or "off"))
        end)
        -- loaded from the database it has a new runtime id: keep it "your vehicle" for Numpad 1
        local nid = vehId(v); if nid then store().mine = nid end
        p.msg = "Arrived at " .. p.name .. " with the " .. p.vname
        p.note = p.clearNote or ""
        if p.seated then
            -- the game's own way back into the seat: inside position, idle seat anim, OnEnterVehicle (see takeSeat)
            if not takeSeat(v, player, 0) then p.note = p.note .. " (take the driver's seat)" end
        end
        -- the truck only: what is in the trailer stays in the trailer
        pcall(function()
            if EmpireAutoChores and EmpireAutoChores.armUnload then EmpireAutoChores.armUnload(v) end
        end)
        if p.trailer then return trailerLook(p, v, player, timeout) end
        return finish(p, p.msg .. p.note, "ok")
    end
    if v and d and p.fixes < CFG.VEHICLE_FIXES and not timeout then
        -- it is here but not where it should be: shift it by the error we can now measure, then look again
        p.fixes = p.fixes + 1
        local moved = moveVehicle(v, p.vtx, p.vty, p.vtz, "fix " .. p.fixes)
        print(string.format(TAG .. "fix %d: %s was %.1f tiles off at (%.0f,%.0f); shifted onto (%.0f,%.0f) moved=%s",
            p.fixes, p.vname, d, vx, vy, p.vtx, p.vty, tostring(moved)))
        p.tries = p.tries - 1     -- a correction does not use up a look
        return
    end
    if p.tries >= CFG.VEHICLE_TRIES or timeout then
        local msg
        if v and d then
            msg = string.format("Arrived at %s, but the %s ended up %d tiles away (%d,%d). Walk over to it, or try the trip again.",
                p.name, p.vname, math.floor(d + 0.5), math.floor(vx), math.floor(vy))
            if p.trailer then
                msg = msg .. " Its trailer is unhitched near it."
                print(TAG .. "trailer " .. p.trailer.name .. " left unhitched: the truck never reached its target")
            end
        else
            msg = string.format("Arrived at %s. The %s has not loaded yet: it should appear near %d,%d%s. Watching for it.",
                p.name, p.vname, math.floor(p.vtx), math.floor(p.vty), p.trailer and " (its trailer right behind it)" or "")
            W.watchLate(p)
        end
        return finish(p, msg, "bad")
    end
end

-- ---------- late watch: a vehicle that streamed in after the arrival check gave up ----------

-- Once a game minute for LATE_MINUTES: when the vehicle is loaded, shift it onto its target once (unless someone
-- is driving it), then report where it is and arm the auto-unload. A trailer that came along is then put behind
-- it and hitched (or left parked there) the same way as in the arrival check. One cheap cell walk a game minute
-- (two with a trailer), no OnTick.
local lateCheck   -- forward
local function stopLate()
    late = nil
    Events.EveryOneMinute.Remove(lateCheck)
end

lateCheck = function()
    local l = late
    if not l then Events.EveryOneMinute.Remove(lateCheck); return end
    l.left = l.left - 1
    local v = findVehicle(l.dbCarry and nil or l.vid, l.vsid)
    local d = nil
    if v then pcall(function() d = dist(v:getX(), v:getY(), l.vtx, l.vty) end) end
    local driven = false
    if v then pcall(function() driven = v:getDriver() ~= nil end) end
    if v and d and not l.truckDone then
        if d > CFG.VEHICLE_TOL and not driven and not l.moved then
            l.moved = true
            print(string.format(TAG .. "late: %s streamed in %.1f tiles off target, shifting it", l.vname, d))
            moveVehicle(v, l.vtx, l.vty, l.vtz, "late")
            return   -- look again next minute
        end
        l.truckDone = true
        pcall(function() if EmpireAutoChores and EmpireAutoChores.armUnload then EmpireAutoChores.armUnload(v) end end)
        if d <= CFG.VEHICLE_TOL then say(getSpecificPlayer(0), "The " .. l.vname .. " has arrived", "ok")
        else say(getSpecificPlayer(0), string.format("The %s turned up %d tiles away", l.vname, math.floor(d + 0.5)), "bad") end
        print(string.format(TAG .. "late: %s loaded, %.1f tiles from target", l.vname, d))
        if not l.trailer then return stopLate() end
        -- the trailer usually streams in with it: carry on below in the same minute
    end
    if l.truckDone and l.trailer and v and not driven then
        local st = trailerStep(l.trailer, v, getSpecificPlayer(0), l.left <= 0)
        if st == "attached" then
            stopLate()
            return say(getSpecificPlayer(0), "The trailer is hitched to the " .. l.vname .. " again", "ok")
        end
        if st == "parked" then
            stopLate()
            return say(getSpecificPlayer(0), parkedText(l.trailer, l.vname), "bad")
        end
        -- "wait" / "missing": look again next minute
    end
    if l.left <= 0 then
        stopLate()
        if l.truckDone and l.trailer then
            local t = l.trailer
            say(getSpecificPlayer(0), string.format("The trailer has not turned up behind the %s yet: look near %d,%d",
                l.vname, math.floor(t.tx or l.vtx), math.floor(t.ty or l.vty)), "bad")
            print(TAG .. "late: trailer " .. t.name .. " not hitched within " .. CFG.LATE_MINUTES .. " game minutes")
        else
            print(TAG .. "late: " .. l.vname .. " never streamed in within " .. CFG.LATE_MINUTES .. " game minutes")
        end
    end
end

function W.watchLate(p)
    Events.EveryOneMinute.Remove(lateCheck)
    local t = p.trailer
    if t then t.looks, t.fixes = 0, 0 end   -- the watch gets its own looks and shifts for the trailer
    late = { vid = p.vid, vsid = p.vsid, vname = p.vname, vtx = p.vtx, vty = p.vty, vtz = p.vtz, left = CFG.LATE_MINUTES,
             moved = false, trailer = t, truckDone = p.truckDone == true, dbCarry = p.dbCarry }
    Events.EveryOneMinute.Add(lateCheck)
end

-- ---------- travel ----------

-- wp = {name, x, y, z, hasV, vx, vy, vz}. withVeh: bring the vehicle (when one qualifies).
function W.travel(player, wp, withVeh)
    local ok, why = canTravel(player)
    if not ok then say(player, why, "bad"); return false end
    if not wp or not wp.x or not wp.y then say(player, "That waypoint has no position", "bad"); return false end

    local seated = false
    pcall(function() seated = player:getVehicle() ~= nil end)
    local veh, vwhy, trailer = nil, nil, nil
    if withVeh then veh, vwhy, trailer = pickVehicle(player, true) end
    if withVeh and vwhy == "chain" then
        say(player, "Three vehicles are hitched in a row: unhitch one first (or travel on foot)", "bad")
        return false
    end

    local p0x, p0y, p0z = player:getX(), player:getY(), player:getZ()
    local ptx, pty, ptz = wp.x, wp.y, wp.z or 0
    local v0x, v0y, v0z, vtx, vty, vtz
    if veh then
        v0x, v0y, v0z = veh:getX(), veh:getY(), veh:getZ()
        if wp.hasV and wp.vx and wp.vy then
            vtx, vty, vtz = wp.vx, wp.vy, wp.vz or ptz
            ptx, pty = vtx + (p0x - v0x), vty + (p0y - v0y)    -- you keep your place beside it
        else
            vtx, vty, vtz = ptx + (v0x - p0x), pty + (v0y - p0y), ptz    -- same layout around the spot
        end
        if seated then ptx, pty, ptz = vtx, vty, vtz end       -- you are put back in the seat on arrival
    end

    -- the trailer comes too: unhitch it first (a one-sided jump would snap the tow). If it stays hitched, nothing moves.
    local tinfo = nil
    if veh and trailer then
        local t0x, t0y, t0z = trailer:getX(), trailer:getY(), trailer:getZ()
        local a, b = towAttachments(veh)
        if not detachTrailer(player, veh) then
            say(player, "The trailer would not unhitch, so nothing moved: unhitch it yourself, or travel on foot", "bad")
            return false
        end
        tinfo = { id = vehId(trailer), sid = sqlId(trailer), name = vehName(trailer),
                  dx = t0x - v0x, dy = t0y - v0y, dz = t0z - v0z, a = a, b = b, fixes = 0, looks = 0 }
    end

    -- remember where this trip started so "Back" / Numpad 1 returns you (and the truck) to the same spot
    local d = store()
    d.back = { name = "Back", x = p0x, y = p0y, z = p0z, hasV = veh ~= nil, vx = v0x, vy = v0y, vz = v0z, stood = true }

    if late then late = nil; Events.EveryOneMinute.Remove(lateCheck) end   -- a new trip ends the old watch
    pcall(function() ISTimedActionQueue.clear(player) end)
    -- long trip: the destination is not loaded, so the vehicles go through the database (see the header). Only when
    -- every vehicle has a database id to be found by afterwards; else the in-world move as before.
    local dbCarry = false
    if veh and sqlId(veh) and (not tinfo or tinfo.sid) then
        local dsq = nil
        pcall(function() dsq = getCell():getGridSquare(math.floor(vtx), math.floor(vty), math.floor(vtz or 0)) end)
        dbCarry = dsq == nil
    end
    local moved, tmoved = nil, nil
    if dbCarry then
        if seated then leaveSeat(veh, player) end   -- out of the seat first, the way vanilla's ISExitVehicle does it
        moved = moveVehicle(veh, vtx, vty, vtz, "first, asleep", true)
        if tinfo then tmoved = moveVehicle(trailer, vtx + tinfo.dx, vty + tinfo.dy, vtz + tinfo.dz, "trailer first, asleep", true) end
        local wroteT = dbWrite(veh, "truck")
        local wroteR = wroteT and (not tinfo or dbWrite(trailer, "trailer"))
        if wroteT and wroteR then
            dbRemove(veh, "truck")
            if tinfo then dbRemove(trailer, "trailer"); tinfo.id = nil end
        else
            -- the write call failed: nothing left the world, carry on as a short trip (in the world, jump now)
            dbCarry = false
            print(TAG .. "database write failed: moving in the world instead")
            pcall(function() veh:setPhysicsActive(true) end)
            if tinfo then pcall(function() trailer:setPhysicsActive(true) end) end
        end
    end
    if not dbCarry then
        -- the jump's own exit (teleportTo -> ensureNotInVehicle) leaves the seated pose on you: leave the seat properly
        if seated and veh then
            local inVeh = nil
            pcall(function() inVeh = player:getVehicle() end)
            if inVeh then leaveSeat(inVeh, player) end
        end
        if veh and moved == nil then moved = moveVehicle(veh, vtx, vty, vtz, "first") end
        -- same call, same world delta: it keeps its place and heading behind the hitch
        if tinfo and tmoved == nil then tmoved = moveVehicle(trailer, vtx + tinfo.dx, vty + tinfo.dy, vtz + tinfo.dz, "trailer first") end
        local okTp = pcall(function() player:teleportTo(ptx, pty, ptz) end)
        if not okTp then
            say(player, "The teleport call failed (see console)", "bad")
            return false
        end
    end

    print(string.format(TAG .. "travel to %s%s: player (%.0f,%.0f,%.0f)%s%s", tostring(wp.name),
        dbCarry and " (long trip: vehicles through the database, jump in " .. CFG.STASH_TICKS .. " ticks)" or "", ptx, pty, ptz,
        veh and string.format(", %s id=%s -> (%.0f,%.0f,%.0f) moved=%s seated=%s", vehName(veh), tostring(vehId(veh)),
            vtx, vty, vtz, tostring(moved), tostring(seated)) or ", on foot",
        tinfo and string.format(", trailer %s id=%s sql=%s offset (%.1f,%.1f) %s/%s moved=%s", tinfo.name, tostring(tinfo.id),
            tostring(tinfo.sid), tinfo.dx, tinfo.dy, tostring(tinfo.a), tostring(tinfo.b), tostring(tmoved)) or ""))
    pending = {
        name = tostring(wp.name), ptx = ptx, pty = pty, ptz = ptz, seated = seated and veh ~= nil,
        vid = veh and vehId(veh) or nil, vsid = veh and sqlId(veh) or nil, vname = veh and vehName(veh) or nil,
        vtx = vtx, vty = vty, vtz = vtz, ticks = 0, tries = 0, fixes = 0, landed = false,
        stood = wp.stood == true and veh == nil,   -- he lands on the very square he saved, not one worked out from a truck
        trailer = tinfo, dbCarry = dbCarry, stage = dbCarry and "stash" or nil,
    }
    if dbCarry then say(player, "Sending the " .. rigName(veh, tinfo and trailer or nil) .. " ahead...", "ok") end
    Events.OnTick.Add(onTick)
    return true
end

function W.travelTo(player, name, withVeh)
    local d = store()
    local _, wp = indexOf(d, name)
    if not wp then say(player, "No waypoint called " .. tostring(name), "bad"); return false end
    return W.travel(player, wp, withVeh)
end

function W.back(player, withVeh)
    local b = store().back
    if not b then say(player, "Nowhere to go back to yet", "bad"); return false end
    return W.travel(player, b, withVeh)
end

-- ---------- saving ----------

local function putWaypoint(player, name, wp, veh)
    local d = store()
    local i = indexOf(d, name)
    if not i and #d.list >= CFG.MAX_WAYPOINTS then
        say(player, "Waypoint list is full (" .. CFG.MAX_WAYPOINTS .. "): delete one first", "bad")
        return false
    end
    wp.name = name
    if i then d.list[i] = wp else d.list[#d.list + 1] = wp end
    say(player, (i and "Updated" or "Saved") .. " waypoint " .. name
        .. (wp.hasV and (" (truck spot saved: " .. vehName(veh) .. ")")
            or ((wp.fromMap or wp.typed) and " (coordinates only)" or " (on foot: stand next to your truck to save a truck spot)")), "ok")
    return true
end

local function cleanName(name)
    name = tostring(name or ""):gsub("^%s+", ""):gsub("%s+$", "")
    return name
end

function W.saveHere(player, name)
    name = cleanName(name)
    if name == "" then say(player, "A waypoint needs a name", "bad"); return false end
    local wp = { x = player:getX(), y = player:getY(), z = player:getZ(), hasV = false, stood = true }
    local veh = pickVehicle(player, true)
    if veh then
        wp.hasV, wp.vx, wp.vy, wp.vz = true, veh:getX(), veh:getY(), veh:getZ()
    end
    return putWaypoint(player, name, wp, veh)
end

-- a point picked on the world map: no truck spot (the truck keeps its layout around you on arrival)
function W.saveAt(player, name, x, y)
    name = cleanName(name)
    if name == "" then say(player, "A waypoint needs a name", "bad"); return false end
    return putWaypoint(player, name, { x = x, y = y, z = 0, hasV = false, fromMap = true }, nil)
end

-- typed coordinates (the Travel window's form): same as a map point, with a height
function W.saveXYZ(player, name, x, y, z)
    name = cleanName(name)
    if name == "" then say(player, "A waypoint needs a name", "bad"); return false end
    if not (tonumber(x) and tonumber(y)) then say(player, "A waypoint needs X and Y", "bad"); return false end
    return putWaypoint(player, name, { x = tonumber(x), y = tonumber(y), z = tonumber(z) or 0, hasV = false, typed = true }, nil)
end

function W.travelXY(player, x, y, withVeh)
    return W.travel(player, { name = "the map point", x = x, y = y, z = 0, hasV = false }, withVeh)
end

function W.delete(player, name)
    local d = store()
    local i = indexOf(d, name)
    if not i then return false end
    table.remove(d.list, i)
    say(player, "Deleted waypoint " .. tostring(name), "ok")
    return true
end

-- ---------- home = your Empire base ----------

local function paintedBase()
    local b = nil
    pcall(function() if EmpireBases and EmpireBases.getEmpireZoneBase then b = EmpireBases.getEmpireZoneBase() end end)
    return b
end

local function inBounds(b, x, y, m)
    m = m or 0
    return x >= b.x1 - m and x <= b.x2 + m and y >= b.y1 - m and y <= b.y2 + m
end

-- the painted base tile nearest the middle of the base, ground floor first (cached until the zones change)
local midCache = nil
local function middleTile(b)
    local ver = EmpireZones and EmpireZones.version
    if midCache and ver ~= nil and midCache.ver == ver then return midCache.t end
    local cx, cy = (b.x1 + b.x2) / 2, (b.y1 + b.y2) / 2
    local best, bd = nil, nil
    pcall(function()
        for _, zone in pairs(EmpireZones.all()) do
            if zone and zone.type == "base" and zone.tiles then
                for k in pairs(zone.tiles) do
                    local x, y, z = EmpireZones.parseKey(k)
                    if x then
                        local dd = math.abs(z) * 1e9 + (x - cx) ^ 2 + (y - cy) ^ 2
                        if not bd or dd < bd or (dd == bd and (y < best.y or (y == best.y and x < best.x))) then
                            best, bd = { x = x, y = y, z = z }, dd
                        end
                    end
                end
            end
        end
    end)
    if ver ~= nil then midCache = { ver = ver, t = best } end
    return best
end

-- Where home is: a waypoint-shaped table (name, x, y, z, hasV) and the painted base bounds (or nil), or nil.
function W.home()
    local d = store()
    local b = paintedBase()
    if b then
        local pick = nil
        for _, w in ipairs(d.list) do
            if inBounds(b, w.x, w.y) then
                if lower(w.name) == lower(CFG.HOME_NAME) then pick = w; break end
                pick = pick or w
            end
        end
        if pick then return pick, b end
        local t = middleTile(b)
        if t then return { name = "Empire base", x = t.x + 0.5, y = t.y + 0.5, z = t.z, hasV = false, painted = true }, b end
    end
    local _, w = indexOf(d, CFG.HOME_NAME)
    if w then return w, nil end
    return nil
end

-- Is x,y at home: inside the painted base (plus a margin) or near the home spot.
function W.nearHome(x, y, home, b)
    if not home then return false end
    if b and inBounds(b, x, y, CFG.HOME_MARGIN) then return true end
    return dist(x, y, home.x, home.y) <= CFG.HOME_RADIUS
end

W.NO_HOME = "No home yet: paint your base (Empire menu, Base zone)"

-- ---------- Numpad 1: home / back ----------

function W.homeOrBack(player)
    local d = store()
    local home, b = W.home()
    if not home then say(player, W.NO_HOME, "bad"); return false end
    if W.nearHome(player:getX(), player:getY(), home, b) then
        -- at home: Numpad 1 goes back to where the last trip started, if that was somewhere else
        if d.back and not W.nearHome(d.back.x, d.back.y, home, b) then
            return W.back(player, true)
        end
        say(player, "You are home. Right-click > Empire: Travel to pick a destination", nil)
        return false
    end
    return W.travel(player, home, true)
end

-- ---------- right-click menu ----------

local function onSaveName(target, button, playerNum, x, y)
    if button.internal ~= "OK" then return end
    local p = getSpecificPlayer(playerNum or 0)
    local nm = nil
    pcall(function() nm = button.parent.entry:getText() end)
    if not (p and nm) then return end
    if x and y then W.saveAt(p, nm, x, y) else W.saveHere(p, nm) end
end

-- x, y given: the point was picked on the world map
local function promptSave(player, x, y)
    local pn = 0
    pcall(function() pn = player:getPlayerNum() end)
    local modal = ISTextBox:new(0, 0, 300, 180, "Waypoint name (same name updates it):",
        "", nil, onSaveName, pn, pn, x, y)
    modal:initialise()
    modal:addToUIManager()
end
-- Empire menu (Numpad 0): "Save a waypoint here..." asks for the name like the right-click row
function W.askSaveHere(player) promptSave(player or getSpecificPlayer(0)) end

local function onFill(playerNum, context, worldobjects, test)
    if test then return end
    local player = getSpecificPlayer(playerNum)
    if not player or player:isDead() then return end
    local d = store()
    local veh, _, trailer = pickVehicle(player, true)
    local opt = context:addOption("Empire: Travel")
    local sub = ISContextMenu:getNew(context)
    context:addSubMenu(opt, sub)
    if W.openUI then sub:addOption("Open the Travel window (Numpad 1)", player, W.openUI) end
    local home = W.home()
    if home and home.painted then
        if veh then
            sub:addOption("Go home (Empire base) with the " .. rigName(veh, trailer), player, W.travel, home, true)
            sub:addOption("Go home (Empire base) on foot", player, W.travel, home, false)
        else
            sub:addOption("Go home (Empire base)", player, W.travel, home, false)
        end
    end
    for _, wp in ipairs(d.list) do
        if veh then
            sub:addOption("Go to " .. wp.name .. " with the " .. rigName(veh, trailer), player, W.travel, wp, true)
            sub:addOption("Go to " .. wp.name .. " on foot", player, W.travel, wp, false)
        else
            sub:addOption("Go to " .. wp.name, player, W.travel, wp, false)
        end
    end
    if d.back then
        sub:addOption("Back to where I left from" .. (d.back.hasV and " (with the truck)" or ""),
            player, W.back, d.back.hasV and veh ~= nil)
    end
    sub:addOption("Save a waypoint here...", player, promptSave)
    if #d.list > 0 then
        local delOpt = sub:addOption("Delete a waypoint")
        local delSub = ISContextMenu:getNew(sub)
        sub:addSubMenu(delOpt, delSub)
        for _, wp in ipairs(d.list) do
            delSub:addOption(wp.name, player, W.delete, wp.name)
        end
    end
end
Events.OnFillWorldObjectContextMenu.Add(onFill)

-- ---------- world map right-click ----------
-- Vanilla's map menu (Teleport Here -> player:teleportTo(x, y, 0)) only exists in debug mode. Outside debug we
-- add our own: right-click a spot on the world map to travel there, with your truck, or save it as a waypoint.
local function wrapWorldMap()
    if not (ISWorldMap and ISWorldMap.onRightMouseUp) or ISWorldMap.empireWaypointsWrapped then return end
    ISWorldMap.empireWaypointsWrapped = true
    local orig = ISWorldMap.onRightMouseUp
    ISWorldMap.onRightMouseUp = function(self, x, y)
        local r = orig(self, x, y)
        if r then return r end                               -- the map symbols UI used the click
        local debug = false
        pcall(function() debug = getDebug() end)
        if debug then return r end                           -- debug mode keeps the vanilla menu
        local player = getSpecificPlayer(0)
        if not player or player:isDead() then return r end
        local wx, wy, valid = nil, nil, false
        pcall(function()
            wx, wy = self.mapAPI:uiToWorldX(x, y), self.mapAPI:uiToWorldY(x, y)
            valid = getWorld():getMetaGrid():isValidChunk(wx / 10, wy / 10)
        end)
        if not (wx and valid) then return r end
        local ok = pcall(function()
            local context = ISContextMenu.get(0, x + self:getAbsoluteX(), y + self:getAbsoluteY())
            local veh, _, trailer = pickVehicle(player, false)
            if veh then
                context:addOption("Empire: Travel here with the " .. rigName(veh, trailer), player, W.travelXY, wx, wy, true)
            end
            context:addOption("Empire: Travel here" .. (veh and " on foot" or ""), player, W.travelXY, wx, wy, false)
            context:addOption("Empire: Save a waypoint here...", player, promptSave, wx, wy)
        end)
        return ok
    end
end
Events.OnGameStart.Add(wrapWorldMap)
pcall(wrapWorldMap)

-- ---------- keys, vehicle memory, first-run seed ----------

-- Numpad 1 opens the Travel window (20_TravelMenu.lua); Shift+Numpad 1 is the old one-press home / back.
-- A text box with focus in that window keeps its own keys.
Events.OnKeyPressed.Add(function(key)
    local k1 = 79   -- lwjgl KEY_NUMPAD1
    pcall(function() if Keyboard and Keyboard.KEY_NUMPAD1 then k1 = Keyboard.KEY_NUMPAD1 end end)
    if key ~= k1 then return end
    local p = getSpecificPlayer(0)
    if not p or p:isDead() then return end
    local typing = false
    pcall(function()
        local ui = EmpireTravelUI and EmpireTravelUI.instance
        if ui and ui:isVisible() then
            for _, e in ipairs({ ui.xEntry, ui.yEntry, ui.zEntry, ui.nameEntry }) do
                if e and e:isFocused() then typing = true end
            end
        end
    end)
    if typing then return end
    local shift = false
    pcall(function() shift = isShiftKeyDown() end)
    if shift or not W.toggleUI then
        pcall(W.homeOrBack, p)
    else
        W.toggleUI(p)
    end
end)

-- YOUR vehicle = the last one you got into. Numpad 1 only ever takes that one, never a random wreck.
Events.OnEnterVehicle.Add(function(ch)
    local p = getSpecificPlayer(0)
    if not p or ch ~= p then return end
    local v = nil
    pcall(function() v = ch:getVehicle() end)
    local id = v and vehId(v) or nil
    if id then store().mine = id end
end)

Events.OnGameStart.Add(function()
    pending = nil
    Events.OnTick.Remove(onTick)
    local d = store()
    d.seeded = true          -- old saves: the 28 Nov seed never comes back
    if not d.oldSeedGone then
        d.oldSeedGone = true
        local i, w = indexOf(d, CFG.OLD_SEED.name)
        if w and math.floor(w.x) == CFG.OLD_SEED.x and math.floor(w.y) == CFG.OLD_SEED.y and not w.hasV then
            table.remove(d.list, i)
            print(TAG .. "removed the built-in Base waypoint (Riverside station " .. CFG.OLD_SEED.x .. "," .. CFG.OLD_SEED.y
                .. "): home is your painted Empire base now")
        end
    end
    local home = W.home()
    print(TAG .. "home: " .. (home and (tostring(home.name) .. " (" .. math.floor(home.x) .. "," .. math.floor(home.y) .. ")")
        or "none yet (paint your base)"))
    local names = {}
    for _, w in ipairs(d.list) do names[#names + 1] = w.name end
    print(TAG .. "loaded: " .. #d.list .. " waypoints (" .. table.concat(names, ", ")
        .. "); Numpad 1 = Travel window, Shift+Numpad 1 = home/back, right-click > Empire: Travel; a hitched trailer comes along")
end)
