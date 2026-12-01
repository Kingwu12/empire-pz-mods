-- Empire QoL :: 33_TrailerPlace.lua  (1 Dec 2026, B42.22)
-- King, 1 Dec 2026: "trailers are super hard to park... are there easier life things for this or not really? like dont
--   make up shit can you think objectively... like i can't think of good ways like if we have auto menu click thing to
--   park it how does it see the game's visual parking space and shit..."   Approved design: "Yes, build it".
--
-- WHAT IT DOES
--   Unhitch a trailer, right-click it > "Empire: Place trailer" (or Empire menu > Vehicle > "Place trailer" with a
--   trailer within 8 tiles). Its outline follows the mouse like the game's own build cursor: every tile it would cover
--   is green when free and red when blocked, the white tile is the hitch end, and a line by the mouse says why it is
--   red. R turns it 90 degrees, left-click puts it there, right-click or Esc cancels. It is the same vehicle, so its
--   cargo stays inside.
--
-- HOW IT "SEES" THE PARKING SPACE: not from the picture, from the game's own tile data.
--   * The outline is the trailer's body box (41_VehicleUnstick's bodyBox: the script's getExtents(), x across and z
--     along, around the centre-of-mass offset, widened by its physics boxes) plus half a tile all round. Its centre sits
--     on the middle of the square under the mouse, turned to one of four headings.
--   * Each tile needs a floor on your level, then 18_Waypoints' landing check (W.tileBlocked, the one that parks the
--     truck clear after a trip): solid or furniture, a tree, water, a wall or fence between two outline tiles, another
--     vehicle (the engine's isIntersectingSquare), the tile you stand on. The trailer itself is not counted, so its own
--     tiles are free.
--   * The centre must be within 20 tiles of where the trailer stands now. This is parking, not a teleport.
-- HOW IT MOVES IT
--   * The cursor is vanilla's build-ghost machinery (an ISBuildingObject set with getCell():setDrag): the engine hands
--     it the square under the mouse every frame, vanilla's rotate key (R), Esc and right-click apply as for any build
--     ghost, and the tiles are drawn the way vanilla draws a multi-tile build grid (getFloorCursorSprite() ->
--     RenderGhostTileColor in the game's good / bad highlight colours).
--   * Heading: vehicle:setAngles(0, yaw, 0) (the call of vanilla's vehicle-angles tool, which Unstick uses). The heading
--     is then read back with the engine's own getWorldPos; if the trailer points another way than the outline, the
--     other three headings are tried until it matches, so the yaw sign convention cannot turn it the wrong way.
--   * Position: 18_Waypoints' moveVehicle, asleep: getWorldTransform, shift the origin (worldX, height, worldY) by the
--     world delta, setWorldTransform -> Bullet.teleportVehicle. Snapped to the tile grid (the centre of a tile).
--   * Then 41_VehicleUnstick's settle at that heading: physics off, level, lift, physics on, so it settles onto its
--     wheels instead of sinking or tilting.
--   * Console: "[EmpireTrailerPlace] placed <name> at x,y rot r" (or "refused ..." and why), then a second later one
--     "settled" line: where it ended up, its heading, its height, and how many tiles of the engine's own outline fall
--     outside the green ones.
-- GREYED OUT (with the reason): hitched, a zombie chasing you or very close (18's travel rule), multiplayer, you sit in a
--   vehicle.
-- PERFORMANCE: outside the mode only the right-click row runs (when you right-click). In the mode the engine calls the
--   cursor every frame like any build ghost; the tiles are only re-checked when the mouse reaches a new square or R
--   turns it. After a placement one OnTick counts 60 ticks, logs the settle and removes itself.
-- UNVERIFIED (only the real game shows it): the ghost drawing (colours, alpha, the tiles lining up with the world),
--   mouse-to-square on King's screen, the physics after the teleport (sinking, sliding, bouncing), trees, fences and
--   furniture as blockers (their tile flags), that right-click cancels and the menu it opens is hidden, the body box
--   against the engine's outline (the "settled" line says), the white hitch tile (read from the trailerfront
--   attachment).

EmpireTrailerPlace = EmpireTrailerPlace or {}
local T = EmpireTrailerPlace
local TAG = "[EmpireTrailerPlace] "

local CFG = {
    RANGE       = 20,    -- tiles: the new centre this close to where the trailer stands now
    MARGIN      = 0.5,   -- tiles of room kept all round the body
    REACH       = 4,     -- tiles from the trailer's body: the right-click row (41's reach)
    MENU_REACH  = 8,     -- tiles: the Empire menu row takes the nearest trailer this close
    SCAN        = 14,    -- only vehicles whose centre is this much further than the reach are measured
    FOOT_REACH  = 7,     -- tiles a vehicle's body can reach from its centre (18's FOOT_REACH)
    GRACE_MS    = 300,   -- a click this soon after the mode opens is the click that opened it
    CANCEL_MS   = 500,   -- a right-click menu this soon after a cancel is the right-click that cancelled
    CHECK_TICKS = 60,    -- the settle check after a placement
    ALPHA       = 0.8,
}
T.CFG = CFG
T.stats = { evals = 0, frames = 0 }
T.active = nil

-- the trailer's front (local +z) for each of the four headings, as a world direction: +y, +x, -y, -x
local DIRS = { [0] = { 0, 1 }, [1] = { 1, 0 }, [2] = { 0, -1 }, [3] = { -1, 0 } }
T.DIRS = DIRS

-- ---------- small helpers ----------

local function say(player, msg, good)
    if not player then return end
    pcall(function()
        HaloTextHelper.addTextWithArrow(player, msg, "[br/]", good and true or false,
            good and HaloTextHelper.getColorGreen() or HaloTextHelper.getColorRed())
    end)
end

local function now()
    local t = 0
    pcall(function() t = getTimestampMs() end)
    return t
end

local function isMP()
    local mp = false
    pcall(function() mp = isClient() == true end)
    return mp
end

local function dist(ax, ay, bx, by)
    local dx, dy = ax - bx, ay - by
    return math.sqrt(dx * dx + dy * dy)
end

local function nameOf(v)
    local n = "trailer"
    pcall(function() n = EmpireWaypoints.vehicleName(v) end)
    return n
end

local function posOf(v)
    local x, y, z = nil, nil, nil
    pcall(function() x, y, z = v:getX(), v:getY(), v:getZ() end)
    return x, y, z
end

-- vanilla's TowMenu.isTrailer: the script name says Trailer
function T.isTrailer(v)
    local n = ""
    pcall(function() n = tostring(v:getScriptName() or "") end)
    return n:lower():find("trailer", 1, true) ~= nil
end

local function hitched(v)
    local a, b = nil, nil
    pcall(function() a = v:getVehicleTowedBy() end)
    pcall(function() b = v:getVehicleTowing() end)
    return a ~= nil or b ~= nil
end

-- distance from (px, py) to the vehicle's body (41's bodyDist), its centre when that cannot be read
local function bodyDist(v, px, py)
    local d = nil
    if EmpireUnstick and EmpireUnstick.bodyDist then
        local ok, r = pcall(EmpireUnstick.bodyDist, v, px, py)
        if ok then d = r end
    end
    if not d then
        local x, y = posOf(v)
        if x then d = dist(x, y, px, py) end
    end
    return d or math.huge
end

-- the trailer nearest you (by its body, on your floor) within `reach` tiles, or nil
function T.nearestTrailer(player, reach)
    if not (player and EmpireWaypoints and EmpireWaypoints.eachVehicle) then return nil end
    local px, py, pz = nil, nil, nil
    pcall(function() px, py, pz = player:getX(), player:getY(), player:getZ() end)
    if not px then return nil end
    local best, bd = nil, reach
    EmpireWaypoints.eachVehicle(function(v)
        if not T.isTrailer(v) then return end
        local x, y, z = posOf(v)
        if not x or math.abs(z - pz) > 1.5 or dist(x, y, px, py) > reach + CFG.SCAN then return end
        local d = bodyDist(v, px, py)
        if d <= bd then best, bd = v, d end
    end)
    return best
end

-- a right-click: the trailer on a clicked square, else the nearest one within REACH
function T.trailerFor(player, worldobjects)
    local found = nil
    pcall(function()
        for _, o in ipairs(worldobjects or {}) do
            local sq = o and o:getSquare()
            local v = sq and sq:getVehicleContainer()
            if v and T.isTrailer(v) then found = v; break end
        end
    end)
    return found or T.nearestTrailer(player, CFG.REACH)
end

-- nil when placing can start for this trailer, else the reason (the greyed row's tooltip)
function T.whyNot(player, tr)
    if isMP() then return "Single player only" end
    if not player then return "No player" end
    local dead = false
    pcall(function() dead = player:isDead() end)
    if dead then return "No player" end
    if not tr then return "No trailer near you" end
    local W, U = EmpireWaypoints, EmpireUnstick
    if not (W and W.tileBlocked and W.moveVehicle and W.eachVehicle and W.zombiesNear) then
        return "Needs Empire travel (18_Waypoints)"
    end
    if not (U and U.settle and U.bodyBox) then return "Needs Unstick (41_VehicleUnstick)" end
    local seated = nil
    pcall(function() seated = player:getVehicle() end)
    if seated then return "Get out of the vehicle first" end
    if hitched(tr) then return "Unhitch it first" end
    if W.zombiesNear(player) then return "Zombies are close: lose them first" end
    return nil
end

-- the Empire menu row: nil when it can start (the nearest trailer within MENU_REACH), else why not
function T.menuWhy(player)
    if isMP() then return "Single player only" end
    if not player then return "No player" end
    local tr = T.nearestTrailer(player, CFG.MENU_REACH)
    if not tr then return "No trailer within " .. CFG.MENU_REACH .. " tiles" end
    return T.whyNot(player, tr)
end

-- 18's short reasons, in King's words
function T.reasonText(why)
    if why == nil then return nil end
    if why == "a wall" then return "Wall or furniture in the way" end
    if why == "a tree" then return "Tree in the way" end
    if why == "water" then return "Water in the way" end
    if why == "you" then return "You are standing there" end
    if why == "unloaded" then return "Not loaded" end
    if why == "no floor" then return "No floor" end
    if why == "too far" then return "Too far (" .. CFG.RANGE .. " tiles max)" end
    if why == "other floor" then return "Not on your floor" end
    if why:sub(1, 4) == "the " then return "Another vehicle (" .. why .. ")" end
    return why
end

-- ---------- the outline ----------

-- the body box in the trailer's own frame plus the margin; made the same width both sides, so only which end is the
-- front matters (that is read from the engine, see T.heading)
function T.boxOf(tr)
    local b = nil
    pcall(function() b = EmpireUnstick.bodyBox(tr) end)
    if not (b and b.x0 and b.x1 and b.z0 and b.z1) then return nil end
    if b.x0 ~= b.x0 or b.z0 ~= b.z0 or b.x1 ~= b.x1 or b.z1 ~= b.z1 then return nil end   -- NaN
    local m = CFG.MARGIN
    local half = math.max(math.abs(b.x0), math.abs(b.x1)) + m
    return { x0 = -half, x1 = half, z0 = b.z0 - m, z1 = b.z1 + m }
end

-- a point in the trailer's frame (lx across, lz along) -> its world offset at heading rot
local function toWorld(rot, lx, lz)
    local d = DIRS[rot]
    return lz * d[1] + lx * d[2], lz * d[2] - lx * d[1]
end
T.toWorld = toWorld

local EPS = 1e-6
-- the tiles the box covers with its centre at (cx, cy), heading rot: a list of {x, y} and a set "x,y". A tile only
-- touching the box edge is not covered.
function T.tilesFor(box, cx, cy, rot)
    local x0, x1, y0, y1 = math.huge, -math.huge, math.huge, -math.huge
    for _, c in ipairs({ { box.x0, box.z0 }, { box.x1, box.z0 }, { box.x0, box.z1 }, { box.x1, box.z1 } }) do
        local wx, wy = toWorld(rot, c[1], c[2])
        x0, x1 = math.min(x0, cx + wx), math.max(x1, cx + wx)
        y0, y1 = math.min(y0, cy + wy), math.max(y1, cy + wy)
    end
    local list, set = {}, {}
    for y = math.floor(y0 + EPS), math.ceil(y1 - EPS) - 1 do
        for x = math.floor(x0 + EPS), math.ceil(x1 - EPS) - 1 do
            list[#list + 1] = { x = x, y = y }
            set[x .. "," .. y] = true
        end
    end
    return list, set
end

local function hasFloor(sq)
    local f = false
    pcall(function() f = sq:getFloor() ~= nil end)
    return f
end

-- Check every tile the trailer would cover with its centre on square (sx, sy, sz), heading rot.
-- Returns { tiles = {{x, y, why}}, ok, why (the first reason), cx, cy, hx, hy (the hitch tile), sz, rot }.
function T.evaluate(cur, sx, sy, sz, rot)
    T.stats.evals = T.stats.evals + 1
    local W = EmpireWaypoints
    local cx, cy = sx + 0.5, sy + 0.5
    local list, set = T.tilesFor(cur.box, cx, cy, rot)
    local st = { sx = sx, sy = sy, sz = sz, rot = rot, cx = cx, cy = cy, tiles = list, set = set, ok = true }
    local ox, oy = toWorld(rot, cur.hitch[1], cur.hitch[2])
    st.hx, st.hy = math.floor(cx + ox), math.floor(cy + oy)
    local tx, ty = posOf(cur.trailer)
    local whole = nil
    if sz ~= cur.floor then whole = "other floor"
    elseif not tx or dist(cx, cy, tx, ty) > CFG.RANGE then whole = "too far" end
    if whole then
        for _, t in ipairs(list) do t.why = whole end
        st.ok, st.why = false, whole
        return st
    end
    -- other vehicles whose body could reach the outline (never the trailer itself: its own tiles are free)
    local others = {}
    W.eachVehicle(function(o)
        if o == cur.trailer then return end
        local x, y = posOf(o)
        if x and dist(x, y, cx, cy) <= cur.radius + CFG.FOOT_REACH then others[#others + 1] = o end
    end)
    local avoid = nil
    pcall(function() avoid = { [math.floor(cur.character:getX()) .. "," .. math.floor(cur.character:getY())] = true } end)
    for _, t in ipairs(list) do
        local sq, why = nil, nil
        pcall(function() sq = getCell():getGridSquare(t.x, t.y, sz) end)
        if not sq then why = "unloaded"
        elseif not hasFloor(sq) then why = "no floor"
        else why = W.tileBlocked(t, set, t.x, t.y, sz, others, avoid) end
        t.why = why
        if why and st.ok then st.ok, st.why = false, why end
    end
    return st
end

-- the frame's state, re-checked only when the square or the heading changes
function T.stateAt(cur, x, y, z)
    local key = x .. "," .. y .. "," .. z .. "," .. cur.rot
    if cur.key ~= key or not cur.state then
        cur.key = key
        cur.state = T.evaluate(cur, x, y, z, cur.rot)
    end
    return cur.state
end

-- ---------- the engine's view of the trailer ----------

local function vec3(x, y, z)
    local v = Vector3f.new()
    v:set(x, y, z)
    return v
end

-- the world direction {x, y} its front (local +z) points, from the engine's own getWorldPos; nil when unreadable
function T.heading(v)
    local f = nil
    pcall(function()
        local o = v:getWorldPos(vec3(0, 0, 0), Vector3f.new())
        local a = v:getWorldPos(vec3(0, 0, 1), Vector3f.new())
        local fx, fy = a:x() - o:x(), a:y() - o:y()
        local len = math.sqrt(fx * fx + fy * fy)
        if len > 0.01 then f = { fx / len, fy / len } end
    end)
    return f
end

local function along(f, rot) return f[1] * DIRS[rot][1] + f[2] * DIRS[rot][2] end

-- the nearest of the four headings to where it points now (0 when unreadable)
function T.rotOf(v)
    local f = T.heading(v)
    if not f then return 0 end
    local best, bd = 0, -2
    for r = 0, 3 do
        local d = along(f, r)
        if d > bd then best, bd = r, d end
    end
    return best
end

-- the hitch in the trailer's own frame {lx, lz}: the trailerfront attachment read back through getLocalPos, else the
-- middle of the front edge
function T.hitchOf(tr, box)
    local h = nil
    pcall(function()
        local w = tr:getTowedByWorldPos("trailerfront", Vector3f.new())
        if not w then return end
        local l = tr:getLocalPos(w:x(), w:y(), 0, Vector3f.new())
        if l and math.abs(l:z()) > 0.3 then h = { l:x(), l:z() } end
    end)
    return h or { 0, box.z1 - CFG.MARGIN }
end

-- Turn it so its front points along DIRS[rot]: setAngles(0, yaw, 0), then read the heading back. If it points
-- elsewhere (the engine's yaw runs the other way or starts on another axis) the other headings are tried.
-- Returns the yaw used and "checked" / "corrected" / "unchecked" (heading unreadable) / "MISMATCH".
function T.turn(tr, rot)
    local first = rot * 90
    local tried = {}
    for _, yaw in ipairs({ first, (360 - first) % 360, (first + 90) % 360, (first + 180) % 360, (first + 270) % 360 }) do
        if not tried[yaw] then
            tried[yaw] = true
            pcall(function() tr:setAngles(0, yaw, 0) end)
            local f = T.heading(tr)
            if not f then return first, "unchecked" end   -- the first try is always `first`
            if along(f, rot) > 0.9 then return yaw, (yaw == first) and "checked" or "corrected" end
        end
    end
    pcall(function() tr:setAngles(0, first, 0) end)
    return first, "MISMATCH"
end

-- still in the loaded world (the cell's vehicle list)
local function inWorld(tr)
    local found = false
    pcall(function()
        EmpireWaypoints.eachVehicle(function(v) if v == tr then found = true end end)
    end)
    return found
end

-- ---------- the cursor (vanilla's build ghost) ----------

local function colours()
    local good, bad = { 0.2, 1, 0.2 }, { 1, 0.2, 0.2 }
    pcall(function() local c = getCore():getGoodHighlitedColor(); good = { c:getR(), c:getG(), c:getB() } end)
    pcall(function() local c = getCore():getBadHighlitedColor(); bad = { c:getR(), c:getG(), c:getB() } end)
    return good, bad
end

-- one frame of tiles: green free, red blocked, the hitch tile white (pink when blocked). Returns the tiles drawn.
function T.draw(cur, st)
    local spr = cur.sprite
    if not spr then return 0 end
    local n = 0
    pcall(function()
        local a = CFG.ALPHA
        for _, t in ipairs(st.tiles) do
            local c = t.why and cur.bad or cur.good
            local r, g, b = c[1], c[2], c[3]
            if t.x == st.hx and t.y == st.hy then
                if t.why then r, g, b = 1, 0.6, 0.6 else r, g, b = 1, 1, 1 end
            end
            spr:RenderGhostTileColor(t.x, t.y, st.sz, r, g, b, a)
            n = n + 1
        end
        if not st.set[st.hx .. "," .. st.hy] then
            spr:RenderGhostTileColor(st.hx, st.hy, st.sz, 1, 1, 1, a)   -- a hitch reaching past the outline
            n = n + 1
        end
    end)
    return n
end

function T.tipText(st)
    local head = st.ok and "<RGB:0.5,1,0.5> Free: left-click puts it here"
        or ("<RGB:1,0.45,0.45> " .. T.reasonText(st.why))
    return head .. " <LINE> <RGB:1,1,1> R turns it. The white tile is the hitch end. Right-click or Esc cancels."
end

local function showTip(cur, text)
    if cur.tooltip and cur.tipText == text then return end
    cur.tipText = text
    pcall(function()
        if not cur.tooltip then
            local tt = ISToolTip:new()
            tt:initialise()
            tt:setVisible(true)
            tt:addToUIManager()
            tt.followMouse = true
            tt.maxLineWidth = 600
            cur.tooltip = tt
        end
        cur.tooltip:setName("Place the " .. cur.name)
        cur.tooltip.description = text
    end)
end

local function hideTip(cur)
    local tt = cur.tooltip
    cur.tooltip, cur.tipText = nil, nil
    if not tt then return end
    pcall(function() tt:removeFromUIManager() end)
    pcall(function() tt:setVisible(false) end)
end

-- the mode ended (Java calls deactivate from setDrag: Esc, right-click, our own setDrag(nil)). Idempotent.
function T.closed(cur)
    hideTip(cur)
    cur.state, cur.key = nil, nil
    if T.active == cur then T.active = nil end
    if cur.done then return end
    cur.done = true
    if not cur.placed and not cur.ownClose then
        -- Esc or right-click; a right-click also opens the world menu right after: onFill hides that one
        T.cancelledAt = now()
        say(cur.character, "Placing cancelled", false)
        print(TAG .. "cancelled: " .. tostring(cur.name) .. " not moved")
    end
end

-- end the mode ourselves (why = a halo, or nil)
function T.cancel(cur, why)
    cur.ownClose = true
    if why then
        say(cur.character, why, false)
        print(TAG .. "stopped: " .. why)
    end
    local mine = false
    pcall(function() mine = getCell():getDrag(cur.player) == cur end)
    if mine then pcall(function() getCell():setDrag(nil, cur.player) end) end
    T.closed(cur)
end

local function stopWhy(cur)
    if hitched(cur.trailer) then return "The trailer got hitched: placing stopped" end
    local v, dead = nil, false
    pcall(function() v = cur.character:getVehicle() end)
    pcall(function() dead = cur.character:isDead() end)
    if v or dead then return "Placing stopped" end
    return nil
end

-- every frame while the mode is on (the engine's build-ghost render call)
function T.frame(cur, x, y, z)
    T.stats.frames = T.stats.frames + 1
    if cur.done then return end
    local stop = stopWhy(cur)
    if stop then return T.cancel(cur, stop) end
    local st = T.stateAt(cur, math.floor(x), math.floor(y), math.floor(z))
    T.draw(cur, st)
    showTip(cur, T.tipText(st))
end

function T.rotate(cur)
    cur.rot = (cur.rot + 1) % 4
end

-- ---------- placing ----------

local watchTick   -- forward

-- one look a second after the placement: where it settled, against where it was put (console only)
function T.report(w)
    local tr = w.tr
    local x, y = posOf(tr)
    if not x then print(TAG .. "settled: " .. w.name .. " is not readable any more"); return end
    local f = T.heading(tr)
    local h = nil
    pcall(function() h = tr:getDebugZ() end)
    local n, outside = 0, 0
    local ok, list = pcall(EmpireWaypoints.outlineOf, tr)
    if ok and type(list) == "table" then
        n = #list
        for _, t in ipairs(list) do if not w.set[t.x .. "," .. t.y] then outside = outside + 1 end end
    end
    print(string.format(TAG .. "settled %s: at %.1f,%.1f (%.2f tiles from the spot), heading %s, height %s, engine outline %d tiles, %d outside the green ones",
        w.name, x, y, dist(x, y, w.cx, w.cy), f and (along(f, w.rot) > 0.9 and "as placed" or "TURNED") or "unreadable",
        h and string.format("%.2f", h) or "?", n, outside))
end

watchTick = function()
    local w = T.watching
    if not w then Events.OnTick.Remove(watchTick); return end
    w.ticks = w.ticks + 1
    if w.ticks < CFG.CHECK_TICKS then return end
    T.watching = nil
    Events.OnTick.Remove(watchTick)
    local ok, err = pcall(T.report, w)
    if not ok then print(TAG .. "settle check failed: " .. tostring(err)) end
end

local function fmt(v) return v and string.format("%.2f", v) or "?" end

-- the click (vanilla's tryBuild -> create): check the spot fresh, then turn, move and settle the trailer
function T.place(cur, sx, sy, sz)
    local p, tr, rot = cur.character, cur.trailer, cur.rot
    local where = string.format("%d,%d rot %d", sx, sy, rot * 90)
    if not inWorld(tr) then
        print(TAG .. "refused " .. cur.name .. " at " .. where .. ": not in the loaded world any more")
        T.cancel(cur, "The trailer is not loaded any more")
        return false
    end
    local why = T.whyNot(p, tr)
    if why then
        print(TAG .. "refused " .. cur.name .. " at " .. where .. ": " .. why)
        T.cancel(cur, why)
        return false
    end
    local st = T.evaluate(cur, sx, sy, sz, rot)      -- fresh: the frame's copy may be a frame old
    cur.key, cur.state = nil, nil
    if not st.ok then
        local text = T.reasonText(st.why)
        say(p, "Can't place it there: " .. text, false)
        print(TAG .. "refused " .. cur.name .. " at " .. where .. ": " .. text)
        return false                                    -- the mode stays on: pick another spot
    end
    local _, _, vz = posOf(tr)
    local x0, y0 = posOf(tr)
    pcall(function() tr:setPhysicsActive(false) end)
    local yaw, check = T.turn(tr, rot)
    local moved = EmpireWaypoints.moveVehicle(tr, st.cx, st.cy, vz, "trailer place", true)
    local r = nil
    local okSettle, err = pcall(function() r = EmpireUnstick.settle(tr, cur.floor, yaw) end)
    if not okSettle then print(TAG .. "settle failed: " .. tostring(err)) end
    print(string.format(TAG .. "placed %s at %s (centre %.1f,%.1f from %.1f,%.1f; yaw %d, heading %s; moved=%s; height %s -> %s)",
        cur.name, where, st.cx, st.cy, x0 or 0, y0 or 0, yaw, check, tostring(moved), fmt(r and r.before), fmt(r and r.after)))
    if moved then say(p, "Trailer placed", true)
    else say(p, "The trailer would not move (see console)", false) end
    cur.placed = true
    pcall(function() getCell():setDrag(nil, cur.player) end)
    T.closed(cur)
    T.watching = { tr = tr, name = cur.name, cx = st.cx, cy = st.cy, rot = rot, set = st.set, ticks = 0 }
    Events.OnTick.Remove(watchTick)
    Events.OnTick.Add(watchTick)
    return moved
end

function T.click(cur, x, y, z)
    if cur.done then return false end
    if now() - cur.startMs < CFG.GRACE_MS then return false end   -- the click that opened the mode
    return T.place(cur, math.floor(x), math.floor(y), math.floor(z))
end

-- ISBuildingObject lives in media/lua/server, which loads after the client files: the class is made on first use
local Cursor = nil
local function cursorClass()
    if Cursor then return Cursor end
    if not (ISBuildingObject and ISBuildingObject.derive) then return nil end
    Cursor = ISBuildingObject:derive("EmpireTrailerPlaceCursor")
    function Cursor:isValid(square) return true end   -- a click on red reaches create, which says why
    function Cursor:rotateMouse(x, y) end              -- R turns it; vanilla's hold-and-drag turn is off
    function Cursor:rotateKey(key)
        local isR = false
        local ok = pcall(function() isR = getCore():isKey(KeybindId.ROTATE_BUILDING, key) end)
        if not ok then pcall(function() isR = key == Keyboard.KEY_R end) end
        if isR then T.rotate(self) end
    end
    function Cursor:render(x, y, z, square) T.frame(self, x, y, z) end
    function Cursor:create(x, y, z) T.click(self, x, y, z) end
    function Cursor:deactivate() T.closed(self) end
    return Cursor
end

-- start the mode for this trailer. true when it started.
function T.start(player, tr)
    local why = T.whyNot(player, tr)
    if why then
        say(player, why, false)
        print(TAG .. "not started: " .. why)
        return false
    end
    local Cls = cursorClass()
    local box = T.boxOf(tr)
    if not (Cls and box) then
        say(player, Cls and "Can't read this trailer's size" or "The build cursor is not available", false)
        print(TAG .. "not started: " .. (Cls and "no body box for " .. nameOf(tr) or "ISBuildingObject missing"))
        return false
    end
    if T.active then T.cancel(T.active, nil) end
    local pn = 0
    pcall(function() pn = player:getPlayerNum() end)
    local cur = {}
    setmetatable(cur, Cls)
    Cls.__index = Cls
    pcall(function() cur:init() end)
    cur.deactivate = Cls.deactivate   -- on the instance too, in case the engine looks it up raw when the drag ends
    cur.character, cur.player = player, pn
    cur.noNeedHammer, cur.skipBuildAction, cur.skipWalk2, cur.dragNilAfterPlace = true, true, true, false
    cur.trailer, cur.name, cur.box = tr, nameOf(tr), box
    local far = math.max(math.abs(box.z0), math.abs(box.z1))
    cur.radius = math.sqrt(box.x1 * box.x1 + far * far)
    cur.hitch = T.hitchOf(tr, box)
    cur.rot = T.rotOf(tr)
    cur.floor = 0
    pcall(function() cur.floor = math.floor(player:getZ()) end)
    cur.startMs = now()
    cur.good, cur.bad = colours()
    pcall(function() cur.sprite = cur:getFloorCursorSprite() end)
    T.active = cur
    local ok, err = pcall(function() getCell():setDrag(cur, pn) end)
    if not ok then
        T.active = nil
        say(player, "Could not start placing (see console)", false)
        print(TAG .. "setDrag failed: " .. tostring(err))
        return false
    end
    local x, y = posOf(tr)
    print(string.format(TAG .. "placing %s from %.1f,%.1f: heading rot %d, box %.1f..%.1f x %.1f..%.1f (margin %.1f), hitch at %.1f,%.1f",
        cur.name, x or 0, y or 0, cur.rot * 90, box.x0, box.x1, box.z0, box.z1, CFG.MARGIN, cur.hitch[1], cur.hitch[2]))
    say(player, "Placing the " .. cur.name .. ": R turns it, left-click places it, right-click or Esc cancels", true)
    return true
end

-- the Empire menu row: the nearest trailer within MENU_REACH
function T.startNearest(player)
    if isMP() then say(player, "Single player only", false); return false end
    local tr = player and T.nearestTrailer(player, CFG.MENU_REACH)
    if not tr then
        say(player, "No trailer within " .. CFG.MENU_REACH .. " tiles", false)
        return false
    end
    return T.start(player, tr)
end

-- ---------- right-click ----------

local function onFill(playerNum, context, worldobjects, test)
    if test then return end
    if T.active then
        -- the right-click dropped the ghost; if the engine did not tell the cursor, close it here
        local d = nil
        pcall(function() d = getCell():getDrag(playerNum) end)
        if d ~= T.active then T.closed(T.active) end
    end
    if T.cancelledAt then
        local fresh = now() - T.cancelledAt < CFG.CANCEL_MS
        T.cancelledAt = nil
        if fresh then
            -- this right-click cancelled the placing (vanilla's createMenu drops the build ghost first): no menu
            pcall(function() context:hideAndChildren() end)
            return
        end
    end
    local p = getSpecificPlayer(playerNum)
    if not p or p:isDead() then return end
    local tr = T.trailerFor(p, worldobjects)
    if not tr then return end
    local why = T.whyNot(p, tr)
    local opt = context:addOption("Empire: Place trailer", p, T.start, tr)
    if why and opt then
        opt.notAvailable = true
        pcall(function()
            local tip = ISWorldObjectContextMenu.addToolTip()
            tip.description = why
            opt.toolTip = tip
        end)
    end
end
Events.OnFillWorldObjectContextMenu.Add(onFill)

print("[EmpireQoL] Trailer place loaded: right-click an unhitched trailer > Empire: Place trailer (or the Empire menu)")
