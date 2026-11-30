-- Empire QoL - The crew's base area is drawn from your Empire base (30 Nov 2026)
-- King: "i still dont ge tthe zone drawing shit for the crew mod... like do i have to crop areas? isn't that annoying ?
-- could we have more intelligent NPC like just allow thme to consume food and use ammo anyways..."
--
-- WHY: NPC Crew (Workshop 3800132623) does nothing at home until its base area is drawn by hand. Without one the beacon is
-- "a radio, not a home" (its Base.SiteNear skips the site), so the crew never counts as at base: it never eats from base
-- boxes, never restocks ammo, never stores loot and finds no beds or chairs. King's save had a beacon and no area drawn.
-- WHAT IT DOES: draws the crew's base area over the Empire base already painted (EmpireZones zones of type "base", on the
-- beacon's floors) plus its yard (EmpireZones_Core EZ.yard: 6 tiles outdoors by default, ground floor, never over an Empire
-- farm), clipped to the crew mod's limit around the beacon (SiteRules.Radius, 75 with 58_CrewBaseArea). It goes through the
-- crew mod's own calls (BanditsNPC.Zones.Set / Remove), so the crew mod's own checks run: in range, not over another player's
-- base, every piece joined to the beacon.
--   * By itself, shortly after the game loads and every ten game minutes: a beacon with no base area gets one, and an area
--     this drew follows the Empire base: when the painted base or the yard setting changes, the area is redrawn to match
--     (Remove, then Set; if NPC Crew takes none of the new pieces, the old area is put back).
--   * HAND RULE: an area King drew, changed or cleared by hand is never touched by itself. "Ours" is remembered per beacon
--     as the exact list of pieces this set (ModData EmpireCrewAutoBase.ours); any other shape is his. An area from the
--     30 Nov version (done[] without ours[]) is adopted only when every tile of it is painted Empire base or the beacon path.
--   * From the Empire menu, "Crew area = Empire base": replaces the crew area with the Empire base and its yard and takes
--     it back under the automatic rule (pressing it is King saying so). "Base yard" in the same menu redraws at once.
--   * Then labels the tagged Empire boxes for the crew (54_CrewQoL) when you stand inside the area.
--   The crew mod takes at most 64 rectangles per base area. An irregular Empire base is merged into fewer, slightly
--   larger rectangles (cells of 2, 4, 8... tiles) until it fits. A beacon outside the Empire base gets a one-tile path to
--   it. JOINING (King's save 30 Nov: 457 of 1304 tiles were in pieces not joined to the beacon): the yard ring joins base
--   pieces up to twice the yard apart; a piece still cut off gets a one-tile link to the nearest joined piece when the gap
--   is at most LINK_MAX tiles and the piece budget allows (a link stays inside the range: it runs between two pieces that
--   are both in range). The console line says how many painted tiles are joined now.
-- DESIGN (references, internal only): RimWorld's home area, marked automatically from what the colony builds and still
--   editable by hand; Factorio's construction area, which follows the roboports you place instead of being drawn.
-- UNVERIFIED IN THE ENGINE: that Zones.Set takes the pieces on King's save (the "[EmpireCrewBase]" console line gives the
--   pieces, tiles, joined tiles and any refusal); that Zones.Remove followed by Zones.Set keeps the crew's spots and jobs
--   (it drops NPC Crew's furniture scan, which rebuilds); that the crew then eats from base boxes and refills ammo (needs
--   crew at base); that a link path across a road does not send the crew wandering along it.

EmpireCrewBase = EmpireCrewBase or {}
local M = EmpireCrewBase
local TAG = "[EmpireCrewBase] "
M.MAX_PARTS = 64        -- NPC Crew client/BanditsNPCZones.lua MAX_PARTS (rectangles per base area)
M.FLOOR_DOWN = 1        -- a crew base area spans one floor below the beacon to three above (Zones.FLOOR_DOWN/UP)
M.FLOOR_UP = 3
M.START_DELAY = 300     -- ticks after game start, so the crew mod's beacons and 58_CrewBaseArea's limit are in place
M.DATA = "EmpireCrewAutoBase"
M.CELLS = { 1, 2, 4, 8, 16, 32 }
M.LINK_MAX = 30         -- tiles of gap a link may bridge between a cut-off piece and the joined base
M._seen = {}            -- per beacon: the Empire zone version + limit + area last synced this session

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
    if type(d.done) ~= "table" then d.done = {} end    -- 30 Nov v1: a beacon this looked at (drawn by it, or by hand)
    if type(d.ours) ~= "table" then d.ours = {} end    -- the exact pieces this last set (see sigOf)
    if type(d.hand) ~= "table" then d.hand = {} end    -- King drew, changed or cleared it by hand: never touched by itself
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

-- The x,y of every Empire base tile on the beacon's floors within the limit, as a grid around the beacon, plus the yard
-- (ground floor; only when the beacon's floors reach z = 0). Tiles of an Empire farm zone are never base.
-- noYard = true gives the 30 Nov v1 footprint (painted tiles only, farms not cut out), used to recognise its areas.
-- Returns g = { set = {[key]=true}, n, W, ox, oy, past (distinct x,y past the limit), base = {[key]=true} (painted),
-- painted (count), yard (yard tiles added), yardN (the yard setting, 0 = off) }.
local function footprint(site, lim, noYard)
    local bx, by, bz = floor(site.x), floor(site.y), floor(site.z or 0)
    local g = { set = {}, n = 0, W = 2 * lim + 1, ox = bx - lim, oy = by - lim, past = 0, base = {}, painted = 0,
                yard = 0, yardN = 0 }
    local zlo, zhi = bz - M.FLOOR_DOWN, bz + M.FLOOR_UP
    local farm = {}
    local pastSeen = {}
    local zones = EmpireZones.all() or {}
    if not noYard then
        for _, zone in pairs(zones) do
            if type(zone) == "table" and zone.type == "farm" and type(zone.tiles) == "table" then
                for k in pairs(zone.tiles) do
                    local x, y, z = parseKey(k)
                    if x and y and z and z >= zlo and z <= zhi and abs(x - bx) <= lim and abs(y - by) <= lim then
                        farm[(y - g.oy) * g.W + (x - g.ox)] = true
                    end
                end
            end
        end
    end
    for _, zone in pairs(zones) do
        if type(zone) == "table" and zone.type == "base" and type(zone.tiles) == "table" then
            for k in pairs(zone.tiles) do
                local x, y, z = parseKey(k)
                if x and y and z and z >= zlo and z <= zhi then
                    if abs(x - bx) <= lim and abs(y - by) <= lim then
                        local key = (y - g.oy) * g.W + (x - g.ox)
                        if not g.set[key] and not farm[key] then
                            g.set[key] = true; g.base[key] = true; g.n = g.n + 1; g.painted = g.painted + 1
                        end
                    else
                        local pk = x .. "," .. y
                        if not pastSeen[pk] then pastSeen[pk] = true; g.past = g.past + 1 end
                    end
                end
            end
        end
    end
    if noYard or zlo > 0 or zhi < 0 or not isFn(EmpireZones, "yardArea") then return g end
    local area = EmpireZones.yardArea()
    if type(area) ~= "table" or type(area.rows) ~= "table" then return g end
    g.yardN = tonumber(area.n) or 0
    for y = max(area.y1, by - lim), min(area.y2, by + lim) do
        local r = area.rows[y]
        if r then
            for j = 1, #r, 2 do
                for x = max(r[j], bx - lim), min(r[j + 1], bx + lim) do
                    local key = (y - g.oy) * g.W + (x - g.ox)
                    if not g.set[key] then g.set[key] = true; g.n = g.n + 1; g.yard = g.yard + 1 end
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

-- The empty tiles between two pieces along x and y (0 when they overlap or touch on that axis).
local function gap(p, q)
    return max(0, q.x1 - p.x2 - 1, p.x1 - q.x2 - 1), max(0, q.y1 - p.y2 - 1, p.y1 - q.y2 - 1)
end

-- A one-tile link from piece p to piece q: along a row out of p, then along a column into q (one piece when they line up).
-- Listed q-side first, so each link piece touches what is already joined when NPC Crew checks it.
local function linkParts(p, q)
    local ax, bx, ay, by
    if p.x2 < q.x1 then ax, bx = p.x2, q.x1 elseif p.x1 > q.x2 then ax, bx = p.x1, q.x2 else ax = max(p.x1, q.x1); bx = ax end
    if p.y2 < q.y1 then ay, by = p.y2, q.y1 elseif p.y1 > q.y2 then ay, by = p.y1, q.y2 else ay = max(p.y1, q.y1); by = ay end
    local out = {}
    if ay ~= by then out[#out + 1] = { x1 = bx, y1 = min(ay, by), x2 = bx, y2 = max(ay, by) } end
    if ax ~= bx then out[#out + 1] = { x1 = min(ax, bx), y1 = ay, x2 = max(ax, bx), y2 = ay } end
    return out
end

-- The pieces as one comparable string: what this set is remembered by (the hand rule).
local function sigOf(parts)
    local t = {}
    for _, p in ipairs(parts or {}) do
        if type(p) == "table" then
            t[#t + 1] = tostring(floor(tonumber(p.x1) or 0)) .. "," .. tostring(floor(tonumber(p.y1) or 0)) .. ","
                .. tostring(floor(tonumber(p.x2) or 0)) .. "," .. tostring(floor(tonumber(p.y2) or 0))
        end
    end
    table.sort(t)
    return table.concat(t, ";")
end
M.sigOf = sigOf

-- What the crew area should be for `site`: the Empire base + yard as pieces in an order NPC Crew accepts, a beacon path
-- when the base does not reach the beacon, and links for pieces that are still cut off. Returns a plan table, or nil + g
-- when there is no base within the limit.
local function plan(site, lim)
    local bx, by = floor(site.x), floor(site.y)
    local g = footprint(site, lim)
    if g.n == 0 then return nil, g end
    local beacon = { x1 = bx, y1 = by, x2 = bx, y2 = by }
    local start = { beacon }
    local budget = M.MAX_PARTS
    local joins = false
    for k in pairs(g.set) do
        local x, y = xyOf(g, k)
        if touch({ x1 = x, y1 = y, x2 = x, y2 = y }, beacon) then joins = true; break end
    end
    local path = {}
    if not joins then path = pathTo(g, bx, by) end
    local parts, cell = fit(g, budget - #path)
    if #path + #parts > budget then parts, cell = { bbox(g) }, "box" end
    local all = {}
    for _, p in ipairs(path) do all[#all + 1] = p end
    for _, p in ipairs(parts) do all[#all + 1] = p end
    local ordered, islands = order(all, start)
    -- links: the cut-off piece nearest to the joined base first, while it is close and the 64 pieces allow
    local links, linkTiles = 0, 0
    while #islands > 0 and #all < budget do
        local best, bestLen = nil, nil
        local joined = { beacon }
        for _, q in ipairs(ordered) do joined[#joined + 1] = q end
        for _, p in ipairs(islands) do
            for _, q in ipairs(joined) do
                local dx, dy = gap(p, q)
                local len = dx + dy
                if not bestLen or len < bestLen then best, bestLen = { p = p, q = q }, len end
            end
        end
        if not best or bestLen > M.LINK_MAX then break end
        local lp = linkParts(best.p, best.q)
        if #lp == 0 or #all + #lp > budget then break end
        for _, p in ipairs(lp) do all[#all + 1] = p end
        links, linkTiles = links + 1, linkTiles + bestLen
        ordered, islands = order(all, start)
    end
    return { ordered = ordered, islands = islands, path = #path > 0, cell = cell, links = links, linkTiles = linkTiles, g = g }
end

-- Painted Empire base tiles (of g.base) covered by the pieces.
local function joinedCount(g, parts)
    local n = 0
    for key in pairs(g.base) do
        local x, y = xyOf(g, key)
        for _, p in ipairs(parts) do if inside(p, x, y) then n = n + 1; break end end
    end
    return n
end

-- Was this area drawn by the 30 Nov v1 of this file? Every tile of every piece is a painted Empire base tile (v1's
-- footprint) or on v1's path from the beacon. An area King drew by hand almost never fits that.
local function legacyOurs(site, lim, parts)
    if type(parts) ~= "table" or #parts == 0 then return false end
    local g = footprint(site, lim, true)
    if g.n == 0 then return false end
    local ok = {}
    for k in pairs(g.set) do ok[k] = true end
    for _, p in ipairs(pathTo(g, floor(site.x), floor(site.y))) do
        for y = p.y1, p.y2 do for x = p.x1, p.x2 do ok[(y - g.oy) * g.W + (x - g.ox)] = true end end
    end
    for _, p in ipairs(parts) do
        local x1, y1, x2, y2 = floor(tonumber(p.x1) or 0), floor(tonumber(p.y1) or 0), floor(tonumber(p.x2) or 0), floor(tonumber(p.y2) or 0)
        if x1 < g.ox or y1 < g.oy or x2 > g.ox + g.W - 1 or y2 > g.oy + g.W - 1 then return false end
        for y = y1, y2 do
            for x = x1, x2 do
                if not ok[(y - g.oy) * g.W + (x - g.ox)] then return false end
            end
        end
    end
    return true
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
local function note(msg)
    if told[msg] then return end
    told[msg] = true
    print(TAG .. msg)
end

-- Replace the base area of `site` with `parts`: Remove the old area, Set the new one; when NPC Crew takes none of the new
-- pieces, the old pieces are set back. Returns added, refused, refusal.
local function replaceArea(a, site, key, parts, bz)
    local zone = a.Z.Base(site)
    local old = {}
    if zone and type(zone.parts) == "table" then
        for _, p in ipairs(zone.parts) do old[#old + 1] = { x1 = p.x1, y1 = p.y1, x2 = p.x2, y2 = p.y2 } end
    end
    if zone then
        local removed = false
        if isFn(a.Z, "Remove") then removed = a.Z.Remove(site, zone) and true or false end
        if not removed and isFn(a.Z, "Clear") then removed = (tonumber(a.Z.Clear(site, a.BASE)) or 0) > 0 end
        if not removed then return 0, #parts, { code = "cannot remove the old area" } end
        site = a.R.Sites()[key] or site
    end
    local done, refused, why = setParts(a, site, key, parts, bz)
    if done == 0 and #old > 0 then
        site = a.R.Sites()[key] or site
        local back = setParts(a, site, key, old, bz)
        print(TAG .. "beacon " .. key .. ": NPC Crew took none of the new pieces, the old area was put back ("
            .. back .. " of " .. #old .. " pieces)")
    end
    return done, refused, why
end

-- Draw the crew base area of `site` (default: your beacon nearest to you) from the Empire base and its yard.
--   auto = nil/false: the Empire menu button. Replaces whatever area is there and takes it under the automatic rule.
--   auto = true: by itself, only for a beacon with no base area.
--   auto = "sync": by itself, an area this drew follows the Empire base (quiet when nothing changed).
-- Returns a result table, or nil + why.
function M.draw(player, auto, site)
    player = player or getSpecificPlayer(0)
    local quiet = auto and true or false
    local a, why = api()
    if not a then return fail(player, why, quiet) end
    if not (type(EmpireZones) == "table" and isFn(EmpireZones, "all")) then return fail(player, "Empire Zones isn't running", quiet) end
    site = site or nearestSite(a, player)
    if not site then return fail(player, "Place your crew beacon first", quiet) end
    local bx, by, bz = floor(site.x), floor(site.y), floor(site.z or 0)
    local key = a.R.KeyFor(bx, by, bz)
    local existing = a.Z.Base(site)
    if auto == true and existing then return nil, "has an area" end

    local lim = limit(a)
    local pl, g0 = plan(site, lim)
    if not pl then
        return fail(player, g0.past > 0 and ("Your Empire base is more than " .. lim .. " tiles from the crew beacon")
            or "Paint your Empire base first (Empire menu, Base zone)", quiet)
    end
    local g = pl.g
    if #pl.ordered == 0 then return fail(player, "Your Empire base doesn't reach the crew beacon", quiet) end
    local d = store()
    local want = sigOf(pl.ordered)
    if existing and sigOf(existing.parts) == want then
        d.ours[key] = want; d.hand[key] = nil; d.done[key] = true
        if not quiet then
            print(TAG .. "beacon " .. key .. ": the crew area already matches the Empire base and its yard ("
                .. area(existing.parts) .. " tiles)")
            say(player, "Crew area already matches your Empire base", true)
        end
        return { added = 0, same = true, covers = area(existing.parts), joined = joinedCount(g, existing.parts), tiles = g.painted }
    end

    local done, refused, refusal = replaceArea(a, site, key, pl.ordered, bz)
    site = a.R.Sites()[key] or site
    local zone = a.Z.Base(site)
    if done == 0 or not zone then
        local code = refusal and tostring(refusal.code) or "piece limit"
        return fail(player, "NPC Crew refused the area (" .. code .. (refusal and refusal.detail and (", " .. tostring(refusal.detail)) or "") .. ")", quiet)
    end
    d.ours[key] = sigOf(zone.parts); d.hand[key] = nil; d.done[key] = true

    local parts = type(zone.parts) == "table" and zone.parts or pl.ordered
    local joined = joinedCount(g, parts)
    local res = { added = done, refused = refused, islands = #pl.islands, cell = pl.cell, path = pl.path, links = pl.links,
                  tiles = g.painted, joined = joined, notJoined = g.painted - joined, yard = g.yard, yardN = g.yardN,
                  past = g.past, covers = area(parts), grew = existing ~= nil }
    local how = pl.cell == 1 and "exact" or (pl.cell == "box" and "as one box" or ("merged into " .. pl.cell .. "x" .. pl.cell .. " cells"))
    local verb = existing and (auto == "sync" and "redrawn to follow" or "replaced with") or (auto and "drawn by itself from" or "drawn from")
    print(string.format("%sbeacon %s: crew base area %s the Empire base%s, %d pieces (%s), totalling %d tiles; Empire base "
        .. "within %d tiles of the beacon %d tiles, joined to the beacon now %d, not joined %d, past the limit %d; yard %d tiles; "
        .. "links between pieces %d (%d tiles of gap); path from the beacon %s; refused by NPC Crew %d%s",
        TAG, key, verb, g.yardN > 0 and (" with its " .. g.yardN .. "-tile yard") or " (yard off)", #parts, how, res.covers,
        lim, g.painted, joined, res.notJoined, g.past, g.yard, pl.links, pl.linkTiles, pl.path and "yes" or "no",
        refused, refusal and (" (" .. tostring(refusal.code) .. ")") or ""))
    say(player, existing and "Crew area follows your Empire base" or "Crew base area = your Empire base", true)
    if auto == "sync" then return res end

    -- the crew's labels for the Empire boxes (54_CrewQoL wants you standing in the area)
    local px, py, pz = nil, nil, nil
    if player then pcall(function() px, py, pz = floor(player:getX()), floor(player:getY()), floor(player:getZ()) end) end
    if px and isFn(a.Z, "Contains") and EmpireCrewQoL and isFn(EmpireCrewQoL, "labelBoxes")
            and a.Z.Contains(zone, px + 0.5, py + 0.5, pz) then
        local ok, err = pcall(EmpireCrewQoL.labelBoxes, player)
        if not ok then print(TAG .. "label boxes failed: " .. tostring(err)) end
        res.labelled = ok
    else
        print(TAG .. "boxes not labelled now: stand in the base and use Empire menu, Label my boxes for the crew")
    end
    return res
end

-- One beacon, by itself: draw it when it has no area, keep an area this drew in step with the Empire base, and leave an
-- area King drew, changed or cleared by hand alone. Returns what it did (a word, for the tests).
local function syncSite(a, d, site, player, force)
    local key = a.R.KeyFor(site.x, site.y, site.z or 0)
    if d.hand[key] then return "hand" end
    local zone = a.Z.Base(site)
    if not zone then
        if d.ours[key] or d.done[key] then
            d.hand[key] = true; d.ours[key] = nil
            note("beacon " .. key .. ": the crew area was cleared by hand, so it is left alone (Empire menu, "
                .. "Crew area = Empire base draws it again)")
            return "hand"
        end
    else
        local s = sigOf(zone.parts)
        if d.ours[key] then
            if d.ours[key] ~= s then
                d.hand[key] = true; d.ours[key] = nil
                note("beacon " .. key .. ": the crew area was changed by hand, so it no longer follows the Empire base "
                    .. "(Empire menu, Crew area = Empire base takes it back)")
                return "hand"
            end
        elseif d.done[key] and legacyOurs(site, limit(a), zone.parts) then
            d.ours[key] = s
            note("beacon " .. key .. ": the crew area drawn on 30 Nov now follows the Empire base and its yard")
        else
            d.hand[key] = true
            note("beacon " .. key .. ": the crew area was drawn by hand, so it is left alone (Empire menu, "
                .. "Crew area = Empire base replaces it)")
            return "hand"
        end
    end
    local memo = tostring(EmpireZones.version) .. "|" .. tostring(limit(a)) .. "|" .. (zone and sigOf(zone.parts) or "-")
    if not force and M._seen[key] == memo then return "same" end
    M._seen[key] = memo
    local r = M.draw(player, zone and "sync" or true, site)
    if r and r.same then return "same" end
    return r and "drawn" or "failed"
end

-- By itself: every beacon of yours (force = true skips the "nothing changed" memo: the yard button).
function M.auto(force, player)
    if mpClient() then return end
    local a = api()
    if not a or not (type(EmpireZones) == "table" and isFn(EmpireZones, "all")) then return end
    local d = store()
    local out = {}
    for _, site in ipairs(mySites(a)) do
        local ok, r = pcall(syncSite, a, d, site, player or getSpecificPlayer(0), force)
        if not ok then print(TAG .. "beacon sync failed: " .. tostring(r)) end
        out[#out + 1] = ok and r or "error"
    end
    return out
end

-- Redraw now (the Empire menu's yard button), still keeping off areas drawn by hand.
function M.resync(player) return M.auto(true, player) end

function EmpireQoL_CrewAutoBase(player) return M.draw(player, false) end

local wait = nil
local function tick()
    if not wait then return end
    wait = wait - 1
    if wait > 0 then return end
    wait = nil
    Events.OnTick.Remove(tick)
    local ok, err = pcall(M.auto, false)
    if not ok then print(TAG .. "auto failed: " .. tostring(err)) end
end

Events.OnGameStart.Add(function()
    wait = M.START_DELAY
    Events.OnTick.Add(tick)
end)
Events.EveryTenMinutes.Add(function()
    if wait then return end
    local ok, err = pcall(M.auto, false)
    if not ok then print(TAG .. "auto failed: " .. tostring(err)) end
end)
