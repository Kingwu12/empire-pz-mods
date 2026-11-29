-- Empire QoL - The crew's base area is drawn from your Empire base (30 Nov 2026)
-- King: "i still dont ge tthe zone drawing shit for the crew mod... like do i have to crop areas? isn't that annoying ?
-- could we have more intelligent NPC like just allow thme to consume food and use ammo anyways..."
--
-- WHY: NPC Crew (Workshop 3800132623) does nothing at home until its base area is drawn by hand. Without one the beacon is
-- "a radio, not a home" (its Base.SiteNear skips the site), so the crew never counts as at base: it never eats from base
-- boxes, never restocks ammo, never stores loot and finds no beds or chairs. King's save had a beacon and no area drawn.
-- WHAT IT DOES: draws the crew's base area over the Empire base already painted (EmpireZones zones of type "base", on the
-- beacon's floors), clipped to the crew mod's limit around the beacon (SiteRules.Radius, 75 with 58_CrewBaseArea). It goes
-- through the crew mod's own call (BanditsNPC.Zones.Set), so the crew mod's own checks run: in range, not over another
-- player's base, every piece joined to the beacon.
--   * By itself, once per beacon, shortly after the game loads (and every ten game minutes for a beacon placed later),
--     when that beacon has no base area yet. An area you drew, or cleared, by hand is never touched by this.
--   * From the Empire menu, "Crew area = Empire base": adds whatever of the Empire base the crew area does not cover yet,
--     so painting more Empire base and pressing it grows the crew's area too.
--   * Then labels the tagged Empire boxes for the crew (54_CrewQoL) when you stand inside the area.
--   The crew mod takes at most 64 rectangles per base area. An irregular Empire base is merged into fewer, slightly
--   larger rectangles (cells of 2, 4, 8... tiles) until it fits. A beacon outside the Empire base gets a one-tile path to
--   it. Pieces of the Empire base that do not join up with the beacon are left out and counted in the console line.
-- DESIGN (references, internal only): RimWorld's home area, marked automatically from what the colony builds and still
--   editable by hand; Factorio's construction area, which follows the roboports you place instead of being drawn.
-- UNVERIFIED IN THE ENGINE: that Zones.Set takes the pieces on King's save (the "[EmpireCrewBase]" console line gives the
--   pieces, tiles and any refusal), and that the crew then eats from base boxes and refills ammo (needs crew at base).

EmpireCrewBase = EmpireCrewBase or {}
local M = EmpireCrewBase
local TAG = "[EmpireCrewBase] "
M.MAX_PARTS = 64        -- NPC Crew client/BanditsNPCZones.lua MAX_PARTS (rectangles per base area)
M.FLOOR_DOWN = 1        -- a crew base area spans one floor below the beacon to three above (Zones.FLOOR_DOWN/UP)
M.FLOOR_UP = 3
M.START_DELAY = 300     -- ticks after game start, so the crew mod's beacons and 58_CrewBaseArea's limit are in place
M.DATA = "EmpireCrewAutoBase"
M.CELLS = { 1, 2, 4, 8, 16, 32 }

local floor, abs, max, min = math.floor, math.abs, math.max, math.min

local function isFn(t, k) return type(t) == "table" and type(t[k]) == "function" end

local function mpClient()
    local c = false
    pcall(function() c = isClient() and true or false end)
    return c
end

local function say(player, msg, ok)
    if not player then return end
    pcall(function()
        local c = ok and HaloTextHelper.getColorGreen() or HaloTextHelper.getColorRed()
        HaloTextHelper.addTextWithArrow(player, msg, "[br/]", false, c)
    end)
end

-- The NPC Crew calls this needs, or nil + why.
local function api()
    local B = BanditsNPC
    if type(B) ~= "table" then return nil, "NPC Crew isn't running" end
    local Z, R = B.Zones, B.BeaconRegistry
    if not (isFn(Z, "Set") and isFn(Z, "Base") and isFn(R, "Sites") and isFn(R, "KeyFor")) then
        return nil, "NPC Crew's base area isn't available"
    end
    return { B = B, Z = Z, R = R, SR = B.SiteRules, BASE = (type(Z.KIND) == "table" and Z.KIND.BASE) or "base" }
end

function M.ready()
    return api() ~= nil and type(EmpireZones) == "table" and isFn(EmpireZones, "all")
end

local function limit(a)
    local n = 45
    pcall(function() if isFn(a.SR, "Radius") then n = tonumber(a.SR.Radius()) or n end end)
    return floor(n)
end

local function store()
    local d = ModData.getOrCreate(M.DATA)
    if type(d.done) ~= "table" then d.done = {} end
    return d
end

-- the player's own beacons (NPC Crew's own answer when it has one)
local function mySites(a)
    local out = {}
    if isFn(a.R, "MySites") then
        pcall(function() out = a.R.MySites() or {} end)
    else
        for _, s in pairs(a.R.Sites() or {}) do out[#out + 1] = s end
    end
    local keep = {}
    for _, s in ipairs(out) do if type(s) == "table" and tonumber(s.x) and tonumber(s.y) then keep[#keep + 1] = s end end
    return keep
end

local function nearestSite(a, player)
    local best, bestD = nil, nil
    local px, py = nil, nil
    if player then pcall(function() px, py = player:getX(), player:getY() end) end
    for _, s in ipairs(mySites(a)) do
        local d = (px and py) and max(abs(s.x - px), abs(s.y - py)) or 0
        if not bestD or d < bestD then best, bestD = s, d end
    end
    return best
end

-- ---------- rectangles ----------
local function touch(p, q)   -- NPC Crew SiteRules touch: overlapping, edge to edge or corner to corner
    return p.x1 <= q.x2 + 1 and q.x1 <= p.x2 + 1 and p.y1 <= q.y2 + 1 and q.y1 <= p.y2 + 1
end

local function inside(p, x, y) return x >= p.x1 and x <= p.x2 and y >= p.y1 and y <= p.y2 end

local function sortedKeys(t)
    local ks = {}
    for k in pairs(t) do ks[#ks + 1] = k end
    table.sort(ks)
    return ks
end

local function parseKey(k)
    if isFn(EmpireZones, "parseKey") then return EmpireZones.parseKey(k) end
    local x, y, z = tostring(k):match("(-?%d+),(-?%d+),(-?%d+)")
    return tonumber(x), tonumber(y), tonumber(z)
end

-- The x,y of every Empire base tile on the beacon's floors within the limit, as a grid around the beacon.
-- Returns g = { set = {[key]=true}, n, W, ox, oy, past (distinct x,y past the limit) }.
local function footprint(site, lim)
    local bx, by, bz = floor(site.x), floor(site.y), floor(site.z or 0)
    local g = { set = {}, n = 0, W = 2 * lim + 1, ox = bx - lim, oy = by - lim, past = 0 }
    local pastSeen = {}
    for _, zone in pairs(EmpireZones.all() or {}) do
        if type(zone) == "table" and zone.type == "base" and type(zone.tiles) == "table" then
            for k in pairs(zone.tiles) do
                local x, y, z = parseKey(k)
                if x and y and z and z >= bz - M.FLOOR_DOWN and z <= bz + M.FLOOR_UP then
                    if abs(x - bx) <= lim and abs(y - by) <= lim then
                        local key = (y - g.oy) * g.W + (x - g.ox)
                        if not g.set[key] then g.set[key] = true; g.n = g.n + 1 end
                    else
                        local pk = x .. "," .. y
                        if not pastSeen[pk] then pastSeen[pk] = true; g.past = g.past + 1 end
                    end
                end
            end
        end
    end
    return g
end

local function xyOf(g, key)
    local gy = floor(key / g.W)
    return g.ox + (key - gy * g.W), g.oy + gy
end

-- Cover the grid's tiles with rectangles on cells of s tiles: runs along each row of cells, stacked where a run
-- repeats on the next row. Exact at s = 1; coarser cells give fewer, slightly larger rectangles.
local function rectsAt(g, s)
    local rows = {}
    for key in pairs(g.set) do
        local gy = floor(key / g.W)
        local gx = key - gy * g.W
        local cy, cx = floor(gy / s), floor(gx / s)
        rows[cy] = rows[cy] or {}
        rows[cy][cx] = true
    end
    local open, cells = {}, {}
    for _, cy in ipairs(sortedKeys(rows)) do
        local xs = sortedKeys(rows[cy])
        local nextOpen = {}
        local i = 1
        while i <= #xs do
            local a, b = xs[i], xs[i]
            while i < #xs and xs[i + 1] == b + 1 do i = i + 1; b = xs[i] end
            local k = a .. ":" .. b
            local r = open[k]
            if r and r.cy2 == cy - 1 then r.cy2 = cy
            else r = { cx1 = a, cx2 = b, cy1 = cy, cy2 = cy }; cells[#cells + 1] = r end
            nextOpen[k] = r
            i = i + 1
        end
        open = nextOpen
    end
    local hi = g.W - 1
    local out = {}
    for _, r in ipairs(cells) do
        out[#out + 1] = { x1 = g.ox + r.cx1 * s, y1 = g.oy + r.cy1 * s,
                          x2 = g.ox + min(hi, (r.cx2 + 1) * s - 1), y2 = g.oy + min(hi, (r.cy2 + 1) * s - 1) }
    end
    return out
end

local function bbox(g)
    local r = nil
    for key in pairs(g.set) do
        local x, y = xyOf(g, key)
        if not r then r = { x1 = x, y1 = y, x2 = x, y2 = y }
        else r.x1, r.y1, r.x2, r.y2 = min(r.x1, x), min(r.y1, y), max(r.x2, x), max(r.y2, y) end
    end
    return r
end

-- The finest cover that fits the budget: returns the rectangles and the cell size ("box" for the bounding box).
local function fit(g, budget)
    for _, s in ipairs(M.CELLS) do
        local r = rectsAt(g, s)
        if #r <= budget then return r, s end
    end
    return { bbox(g) }, "box"
end

-- Order the pieces so each touches the beacon, the area already drawn or an earlier piece (the crew mod's rule).
-- Returns the ordered pieces and those that never join up.
local function order(parts, joinedFrom)
    local joined = {}
    for _, q in ipairs(joinedFrom) do joined[#joined + 1] = q end
    local used, out = {}, {}
    local progress = true
    while progress do
        progress = false
        for i, p in ipairs(parts) do
            if not used[i] then
                for _, q in ipairs(joined) do
                    if touch(p, q) then
                        used[i] = true; out[#out + 1] = p; joined[#joined + 1] = p; progress = true
                        break
                    end
                end
            end
        end
    end
    local islands = {}
    for i, p in ipairs(parts) do if not used[i] then islands[#islands + 1] = p end end
    return out, islands
end

-- A one-tile path from the beacon to the nearest Empire base tile: along the beacon's row, then down that column.
local function pathTo(g, bx, by)
    local best, bd = nil, nil
    for key in pairs(g.set) do
        local x, y = xyOf(g, key)
        local d = abs(x - bx) + abs(y - by)
        if not bd or d < bd or (d == bd and (y < best.y or (y == best.y and x < best.x))) then best, bd = { x = x, y = y }, d end
    end
    if not best then return {} end
    local out = { { x1 = min(bx, best.x), y1 = by, x2 = max(bx, best.x), y2 = by } }
    if best.y ~= by then out[2] = { x1 = best.x, y1 = min(by, best.y), x2 = best.x, y2 = max(by, best.y) } end
    return out
end

local function area(parts)
    local n = 0
    for _, p in ipairs(parts) do n = n + (p.x2 - p.x1 + 1) * (p.y2 - p.y1 + 1) end
    return n
end

-- Hand the pieces to the crew mod: all at once, else one by one keeping what it accepts.
local function setParts(a, site, key, parts, bz)
    a.Z.LastRefusal = nil
    if a.Z.Set(site, a.BASE, parts, bz, 0) then return #parts, 0, nil end
    local why = a.Z.LastRefusal
    local left, done = parts, 0
    local progress = true
    while progress and #left > 0 do
        progress = false
        local rest = {}
        for _, p in ipairs(left) do
            site = a.R.Sites()[key] or site
            a.Z.LastRefusal = nil
            if a.Z.Set(site, a.BASE, { p }, bz, 0) then done = done + 1; progress = true
            else rest[#rest + 1] = p; why = why or a.Z.LastRefusal end
        end
        left = rest
    end
    return done, #left, why
end

local told = {}   -- by itself, each reason goes to the console once a session (it checks every ten game minutes)
local function fail(player, msg, auto)
    if not auto then print(TAG .. msg); say(player, msg, false)
    elseif not told[msg] then told[msg] = true; print(TAG .. "by itself: " .. msg) end
    return nil, msg
end

-- Draw (or grow) the crew base area of `site` (default: your beacon nearest to you) from the Empire base.
-- auto = true: only a beacon with no base area, no halo unless it worked. Returns a result table, or nil + why.
function M.draw(player, auto, site)
    player = player or getSpecificPlayer(0)
    local a, why = api()
    if not a then return fail(player, why, auto) end
    if not (type(EmpireZones) == "table" and isFn(EmpireZones, "all")) then return fail(player, "Empire Zones isn't running", auto) end
    site = site or nearestSite(a, player)
    if not site then return fail(player, "Place your crew beacon first", auto) end
    local bx, by, bz = floor(site.x), floor(site.y), floor(site.z or 0)
    local key = a.R.KeyFor(bx, by, bz)
    local existing = a.Z.Base(site)
    if auto and existing then return nil, "has an area" end
    local own = {}
    if existing and type(existing.parts) == "table" then for _, p in ipairs(existing.parts) do own[#own + 1] = p end end

    local lim = limit(a)
    local g = footprint(site, lim)
    local total = g.n
    if total == 0 then
        return fail(player, g.past > 0 and ("Your Empire base is more than " .. lim .. " tiles from the crew beacon")
            or "Paint your Empire base first (Empire menu, Base zone)", auto)
    end
    for k in pairs(g.set) do            -- what the crew area covers already
        local x, y = xyOf(g, k)
        for _, p in ipairs(own) do if inside(p, x, y) then g.set[k] = nil; g.n = g.n - 1; break end end
    end
    if g.n == 0 then
        print(TAG .. "beacon " .. key .. ": the crew area already covers the Empire base (" .. total .. " tiles)")
        if not auto then say(player, "Crew area already covers your Empire base", true) end
        return { added = 0, total = total }
    end
    local budget = M.MAX_PARTS - #own
    if budget < 1 then return fail(player, "The crew area has " .. #own .. " pieces, the most it takes", auto) end

    local beacon = { x1 = bx, y1 = by, x2 = bx, y2 = by }
    local start = { beacon }
    for _, p in ipairs(own) do start[#start + 1] = p end
    local joins = false
    for k in pairs(g.set) do
        local x, y = xyOf(g, k)
        for _, q in ipairs(start) do if touch({ x1 = x, y1 = y, x2 = x, y2 = y }, q) then joins = true; break end end
        if joins then break end
    end
    local path = {}
    if not joins and #own == 0 then path = pathTo(g, bx, by) end
    local parts, cell = fit(g, budget - #path)
    if #path + #parts > budget then parts, cell = { bbox(g) }, "box" end
    local all = {}
    for _, p in ipairs(path) do all[#all + 1] = p end
    for _, p in ipairs(parts) do all[#all + 1] = p end
    local ordered, islands = order(all, start)
    if #ordered == 0 then
        return fail(player, "Your Empire base doesn't reach the crew beacon", auto)
    end

    local done, refused, refusal = setParts(a, site, key, ordered, bz)
    site = a.R.Sites()[key] or site
    local zone = a.Z.Base(site)
    if done == 0 then
        local code = refusal and tostring(refusal.code) or "piece limit"
        return fail(player, "NPC Crew refused the area (" .. code .. (refusal and refusal.detail and (", " .. tostring(refusal.detail)) or "") .. ")", auto)
    end
    if auto then store().done[key] = true end

    local res = { added = done, refused = refused, islands = #islands, cell = cell, path = #path > 0,
                  tiles = total, past = g.past, covers = area(zone and zone.parts or ordered), grew = existing ~= nil }
    local how = cell == 1 and "exact" or (cell == "box" and "as one box" or ("merged into " .. cell .. "x" .. cell .. " cells"))
    print(string.format("%sbeacon %s: crew base area %s from the Empire base, %d pieces added (%s), now %d pieces "
        .. "totalling %d tiles; Empire base within %d tiles of the beacon %d tiles, past it %d, in pieces not joined to the "
        .. "beacon %d; path from the beacon %s; refused by NPC Crew %d%s",
        TAG, key, existing and "grown" or (auto and "drawn by itself" or "drawn"), done, how,
        zone and type(zone.parts) == "table" and #zone.parts or done, res.covers, lim, total, g.past, area(islands),
        res.path and "yes" or "no", refused, refusal and (" (" .. tostring(refusal.code) .. ")") or ""))
    say(player, existing and "Crew area grown to cover your Empire base" or "Crew base area = your Empire base", true)

    -- the crew's labels for the Empire boxes (54_CrewQoL wants you standing in the area)
    local px, py, pz = nil, nil, nil
    if player then pcall(function() px, py, pz = floor(player:getX()), floor(player:getY()), floor(player:getZ()) end) end
    if zone and px and isFn(a.Z, "Contains") and EmpireCrewQoL and isFn(EmpireCrewQoL, "labelBoxes")
            and a.Z.Contains(zone, px + 0.5, py + 0.5, pz) then
        local ok, err = pcall(EmpireCrewQoL.labelBoxes, player)
        if not ok then print(TAG .. "label boxes failed: " .. tostring(err)) end
        res.labelled = ok
    else
        print(TAG .. "boxes not labelled now: stand in the base and use Empire menu, Label my boxes for the crew")
    end
    return res
end

-- By itself: each of your beacons with no base area that this has not drawn for before.
function M.auto()
    if mpClient() then return end
    local a = api()
    if not a or not (type(EmpireZones) == "table" and isFn(EmpireZones, "all")) then return end
    local d = store()
    for _, site in ipairs(mySites(a)) do
        local key = a.R.KeyFor(site.x, site.y, site.z or 0)
        if not d.done[key] then
            if a.Z.Base(site) then
                d.done[key] = true          -- drawn by hand: never ours to redraw, even if cleared later
            else
                M.draw(getSpecificPlayer(0), true, site)
            end
        end
    end
end

function EmpireQoL_CrewAutoBase(player) return M.draw(player, false) end

local wait = nil
local function tick()
    if not wait then return end
    wait = wait - 1
    if wait > 0 then return end
    wait = nil
    Events.OnTick.Remove(tick)
    local ok, err = pcall(M.auto)
    if not ok then print(TAG .. "auto failed: " .. tostring(err)) end
end

Events.OnGameStart.Add(function()
    wait = M.START_DELAY
    Events.OnTick.Add(tick)
end)
Events.EveryTenMinutes.Add(function()
    if wait then return end
    local ok, err = pcall(M.auto)
    if not ok then print(TAG .. "auto failed: " .. tostring(err)) end
end)
