-- Empire QoL :: 41_VehicleUnstick.lua  (v3, 30 Nov 2026)
-- Empire menu (Numpad 0) > Vehicle > "Unstick it (lift + upright)", or right-click a vehicle. Frees vehicles and trailers
-- sunk into the ground and stands a fallen motorbike back up.
--
-- v3: King, 30 Nov 2026: "now the fucking truck part storage part of the car is stuck into the ground and i dont think the
-- unstuck recognize it". Three faults in v2, all read from the 42.22 jar:
--   * It looked at one vehicle only, from ISVehicleMenu.getVehicleToInteractWith -> IsoGameCharacter.getNearVehicle. That
--     returns the FIRST vehicle in chunk order whose CENTRE is within 4 tiles and on your floor. Beside a hitched trailer it
--     is usually the truck. A long KI5 trailer's bed reaches about 6 tiles ahead of its centre (TrailerM127stake: chassis
--     4.2 long, body box 8.1), so you can stand at it and be out of range.
--   * A hitched trailer was never touched.
--   * setDebugZ lifts within the floor the vehicle's physics height is on:
--     origin.y = (fastfloor(y / 2.44949) + clamp(z, 0, 0.99)) * 2.44949. A vehicle sunk below the ground plane reads as
--     the floor below, so v2's lift sent it further down.
-- What v3 does:
--   * Picks the vehicle whose BODY is nearest you (its chassis plus every physics box, in its own frame), not its centre.
--     A right-click on a vehicle's tile picks that vehicle.
--   * Frees the whole rig: the truck and the trailer it pulls. A hitched rig is unhitched first (vanilla's own detach),
--     both are levelled and lifted, and the trailer is hitched again about a second later, once both have settled
--     (vanilla's own attach check, canAttachTrailer: hitch points within about 2 to 3 tiles and lined up).
--   * A vehicle sunk below your floor is raised onto your floor first, then lifted as before.
-- The recipe is still the one from the game's own vehicle-angles tool (ISVehicleAngles.lua): physics off -> level the body
-- -> lift -> physics on, and the engine re-settles the vehicle onto the ground.
-- DESIGN (internal reference only): BeamNG's "recover vehicle" and Forza's "reset car" (one button puts the whole rig
--   back on its wheels where it stands, trailer included).
-- UNVERIFIED IN THE ENGINE: the unhitch and re-hitch calls (vanilla's breakConstraint / addPointConstraint, the same ones
--   18_Waypoints uses) and the raise of a vehicle sunk below the floor (setWorldTransform, which waypoint travel uses and
--   which works). Read the "[EmpireUnstick]" lines in console.txt after the first use.

EmpireUnstick = EmpireUnstick or {}
local M = EmpireUnstick
local TAG = "[EmpireUnstick] "

M.REACH = 4            -- tiles from the vehicle's body
M.SCAN = 14            -- only vehicles whose centre is this close are measured
M.LIFT = 0.45          -- setDebugZ lift, as a fraction of a floor (0..0.99), about 1.1 m
M.LEVEL_M = 2.44949    -- metres per floor in the physics frame (BaseVehicle.getDebugZ / setDebugZ)
M.REHITCH_WAIT = 40    -- ticks to let both settle before hitching the trailer again
M.REHITCH_EVERY = 10
M.REHITCH_LOOKS = 8
M.pending = nil

local function halo(player, msg, good)
    pcall(function()
        HaloTextHelper.addTextWithArrow(player, msg, "[br/]", good and true or false,
            good and HaloTextHelper.getColorGreen() or HaloTextHelper.getColorRed())
    end)
end

local function vehName(v)
    local n = "vehicle"
    pcall(function() n = (tostring(v:getScriptName() or n):gsub("^Base%.", "")) end)
    return n
end

local function vehId(v)
    local id = nil
    pcall(function() id = v:getId() end)
    return id
end

local function dist(ax, ay, bx, by)
    local dx, dy = ax - bx, ay - by
    return math.sqrt(dx * dx + dy * dy)
end

-- IsoCell.getVehicles() is a java.util.Set in 42.22: no get(i). Calling get(i) threw on every right-click (King's console,
-- 30 Nov: 52 stack traces) and the pick never saw a vehicle. Iterate, as 18_Waypoints and 53_LootHaul do.
local function eachVehicle(fn)
    local set = nil
    pcall(function() set = getCell():getVehicles() end)
    if not set then return end
    local list = {}
    local ok = pcall(function()
        local it = set:iterator()
        while it:hasNext() do list[#list + 1] = it:next() end
    end)
    if not ok then
        list = {}
        pcall(function() for i = 1, set:size() do list[#list + 1] = set:get(i - 1) end end)
    end
    for _, v in ipairs(list) do if v then fn(v) end end
end

-- ---------- which vehicle ----------

-- The body as a box in the vehicle's own frame (x across, z along): the chassis extents around the centre-of-mass
-- offset (as BaseVehicle.getClosestPointOnExtents does), widened by every physics box (a KI5 trailer's bed).
local function bodyBox(v)
    local box = nil
    pcall(function()
        local sc = v:getScript()
        local e, c = sc:getExtents(), sc:getCenterOfMassOffset()
        box = { x0 = c:x() - e:x() / 2, x1 = c:x() + e:x() / 2, z0 = c:z() - e:z() / 2, z1 = c:z() + e:z() / 2 }
        pcall(function()
            for i = 0, sc:getPhysicsShapeCount() - 1 do
                local s = sc:getPhysicsShape(i)
                local o, x = s:getOffset(), s:getExtents()
                box.x0 = math.min(box.x0, o:x() - x:x() / 2); box.x1 = math.max(box.x1, o:x() + x:x() / 2)
                box.z0 = math.min(box.z0, o:z() - x:z() / 2); box.z1 = math.max(box.z1, o:z() + x:z() / 2)
            end
        end)
    end)
    return box
end

-- distance from (px, py) to the vehicle's body; its centre distance when the body cannot be read
function M.bodyDist(v, px, py)
    local centre = dist(v:getX(), v:getY(), px, py)
    local d = nil
    pcall(function()
        local box = bodyBox(v)
        if not box then return end
        local l = v:getLocalPos(px, py, 0, Vector3f.new())
        local lx, lz = l:x(), l:z()
        local dx = math.max(box.x0 - lx, 0, lx - box.x1)
        local dz = math.max(box.z0 - lz, 0, lz - box.z1)
        d = math.sqrt(dx * dx + dz * dz)
    end)
    if d == nil or d ~= d or d > centre then d = centre end
    return d
end

-- the vehicle on the clicked tile, else the one whose body is nearest you (within REACH)
function M.pick(player, sq)
    local v = nil
    if sq then pcall(function() v = sq:getVehicleContainer() end) end
    if v then return v end
    local px, py, pz = player:getX(), player:getY(), player:getZ()
    local best, bd = nil, M.REACH
    eachVehicle(function(c)
        local cz = pz
        pcall(function() cz = c:getZ() end)
        if math.abs(cz - pz) > 1.5 then return end           -- a sunk vehicle reads up to a floor low
        if dist(c:getX(), c:getY(), px, py) > M.SCAN then return end
        local d = M.bodyDist(c, px, py)
        if d <= bd then best, bd = c, d end
    end)
    return best
end

-- the rig: the vehicle at the front, then whatever it pulls (at most 3 hitched in a row)
function M.rig(v)
    local head = v
    for _ = 1, 3 do
        local up = nil
        pcall(function() up = head:getVehicleTowedBy() end)
        if not up or up == v then break end
        head = up
    end
    local list, cur = { head }, head
    for _ = 1, 3 do
        local nx = nil
        pcall(function() nx = cur:getVehicleTowing() end)
        if not nx or nx == head then break end
        list[#list + 1] = nx
        cur = nx
    end
    return list
end

-- ---------- freeing one vehicle ----------

local function newTransform()
    local t, pooled = nil, false
    pcall(function() t = Transform.new() end)
    if not t then pcall(function() t = BaseVehicle.allocTransform(); pooled = true end) end
    return t, pooled
end

-- physics off, level the body, lift, physics on. `floor` = the floor you stand on. `yaw` (degrees, optional) = the
-- heading to level it at; without it the vehicle keeps its own (33_TrailerPlace passes the heading it just set).
local function settle(v, floor, yaw)
    local r = { name = vehName(v) }
    pcall(function() v:setPhysicsActive(false) end)
    -- level the body: zero roll and pitch, keep the heading (units match vanilla's ISVehicleAngles)
    pcall(function() v:setAngles(0, yaw or v:getAngleY(), 0); r.levelled = true end)
    local h = nil
    pcall(function() h = v:getDebugZ() end)
    r.before = h
    if h and h < floor - 0.02 then
        -- sunk below your floor: setDebugZ would lift it within the floor below, so put it on your floor first
        pcall(function()
            local t, pooled = newTransform()
            if not t then return end
            v:getWorldTransform(t)
            local o = t:getOrigin()
            o:set(o:x(), (floor + 0.01) * M.LEVEL_M, o:z())
            v:setWorldTransform(t)
            if pooled then pcall(function() BaseVehicle.releaseTransform(t) end) end
            r.raised = true
        end)
        h = floor + 0.01
    end
    -- lift: LIFT above its floor, or a little above where it sits if that is higher (a tall trailer), never lower
    local frac = M.LIFT
    if h then frac = math.max(M.LIFT, math.min(0.99, (h - math.floor(h)) + 0.1)) end
    pcall(function() v:setDebugZ(frac); r.lift = frac end)
    pcall(function() r.after = v:getDebugZ() end)
    pcall(function() v:setPhysicsActive(true) end)
    return r
end
M.settle, M.bodyBox = settle, bodyBox   -- shared with 33_TrailerPlace

local function fmt(x) return x and string.format("%.2f", x) or "?" end

-- ---------- hitching the trailer again ----------

local onTick

local function stopTick()
    M.pending = nil
    pcall(function() Events.OnTick.Remove(onTick) end)
end

local function towingNow(truck)
    local now = nil
    pcall(function() now = truck:getVehicleTowing() end)
    return now
end

onTick = function()
    local p = M.pending
    if not p then stopTick(); return end
    p.t = p.t + 1
    if p.t < M.REHITCH_WAIT or (p.t - M.REHITCH_WAIT) % M.REHITCH_EVERY ~= 0 then return end
    p.looks = p.looks + 1
    local now = towingNow(p.truck)
    if now and vehId(now) == vehId(p.trailer) then
        print(TAG .. p.trailerName .. " is hitched to the " .. p.truckName .. " again (look " .. p.looks .. ")")
        halo(p.player, "Trailer hitched again", true)
        stopTick(); return
    end
    local can = false
    pcall(function() can = p.truck:canAttachTrailer(p.trailer, p.a, p.b) end)
    if can and not now then
        pcall(function() p.truck:addPointConstraint(p.player, p.trailer, p.a, p.b) end)
        now = towingNow(p.truck)
        if now and vehId(now) == vehId(p.trailer) then
            print(TAG .. p.trailerName .. " hitched to the " .. p.truckName .. " again (" .. tostring(p.a) .. "/" .. tostring(p.b) ..
                ", look " .. p.looks .. ")")
            halo(p.player, "Trailer hitched again", true)
            stopTick(); return
        end
    end
    if p.looks >= M.REHITCH_LOOKS then
        print(TAG .. p.trailerName .. " freed but NOT hitched again: canAttachTrailer=" .. tostring(can) .. " after " .. p.looks .. " looks")
        halo(p.player, "Trailer freed, not hitched: hitch it again from the vehicle menu (V)", false)
        stopTick()
    end
end

-- ---------- the whole rig ----------

-- Free the rig `veh` belongs to. Returns true when it ran.
function M.unstickRig(player, veh)
    if not player or not veh then return false end
    local rig = M.rig(veh)
    for _, v in ipairs(rig) do
        local driver = nil
        pcall(function() driver = v:getDriver() end)
        if driver then
            halo(player, "Get out of the vehicle first", false)
            return false
        end
    end
    if M.pending then stopTick() end
    local floor = 0
    pcall(function() floor = math.floor(player:getZ()) end)

    -- unhitch first, so the hitch does not fight the lift (vanilla's detach, VehicleCommands.detachTrailer)
    local hitch = nil
    if #rig >= 2 then
        local truck, trailer = rig[1], rig[2]
        local a, b = nil, nil
        pcall(function() a = truck:getTowAttachmentSelf(); b = truck:getTowAttachmentOther() end)
        local ok = pcall(function() truck:breakConstraint(player, true, false) end)
        if not ok then pcall(function() truck:breakConstraint(true, false) end) end
        local still = towingNow(truck) ~= nil
        print(TAG .. "unhitch " .. vehName(trailer) .. " from the " .. vehName(truck) .. ": " .. (still and "STILL HITCHED, lifting both anyway" or "ok"))
        if not still then
            hitch = { truck = truck, trailer = trailer, a = a or "trailer", b = b or "trailer",
                      truckName = vehName(truck), trailerName = vehName(trailer), player = player, t = 0, looks = 0 }
        end
    end

    local names, ok = {}, false
    for _, v in ipairs(rig) do
        local r = settle(v, floor)
        if r.levelled then ok = true end
        names[#names + 1] = r.name
        print(string.format(TAG .. "%s: height %s -> %s (floor %d, lift %s%s)", r.name, fmt(r.before), fmt(r.after), floor,
            fmt(r.lift), r.raised and ", was below the floor: raised onto it first" or ""))
    end

    if hitch then
        M.pending = hitch
        Events.OnTick.Add(onTick)
    end

    if ok then
        local what = #rig >= 2 and "Truck and trailer lifted + re-settled" or "Vehicle uprighted + re-settled"
        halo(player, what, true)
        pcall(function() player:Say("That should do it.") end)
    else
        halo(player, "Couldn't adjust this vehicle", false)
    end
    print(TAG .. "freed " .. table.concat(names, " + ") .. (hitch and "; hitching the trailer again shortly" or ""))
    return ok
end

-- ---------- right-click and the Empire menu ----------

local function clickedSquare(worldobjects)
    local sq = nil
    pcall(function()
        for _, o in ipairs(worldobjects or {}) do
            local s = o and o:getSquare()
            if s then sq = s; break end
        end
    end)
    return sq
end

local function onFillWorldObjectContextMenu(playerNum, context, worldobjects, test)
    if test then return end
    local player = getSpecificPlayer(playerNum)
    if not player then return end
    local veh = M.pick(player, clickedSquare(worldobjects))
    if not veh then return end
    if M.bodyDist(veh, player:getX(), player:getY()) > M.REACH then return end
    context:addOption("Empire: Unstick vehicle (lift + upright)", player, M.unstickRig, veh)
end
Events.OnFillWorldObjectContextMenu.Add(onFillWorldObjectContextMenu)

-- Empire menu (Numpad 0) entry: the vehicle whose body is nearest you, with its trailer. true = done.
function EmpireQoL_Unstick(player)
    player = player or getSpecificPlayer(0)
    if not player then return false end
    local veh = nil
    pcall(function() veh = player:getVehicle() end)
    if veh then
        halo(player, "Get out of the vehicle first", false)
        return false
    end
    veh = M.pick(player, nil)
    if not veh then
        pcall(function() player:Say("Stand next to the stuck vehicle first.") end)
        return false
    end
    local ok, res = pcall(M.unstickRig, player, veh)
    if not ok then print(TAG .. "error: " .. tostring(res)) end
    return ok and res
end

print("[EmpireQoL] Vehicle Unstick v3 loaded (nearest body, whole rig with its trailer, sunk-below-floor raise).")
