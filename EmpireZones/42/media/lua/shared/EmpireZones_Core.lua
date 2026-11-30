-- ============================================================
-- Empire Zones : core (shared)
-- A zone is a freeform SET of tiles, each stored as "x,y,z" so it spans floors
-- and undergrounds naturally - irregular shapes, multiple bases, satellites.
-- Persisted in global ModData (saves with the world). No radius anywhere.
-- ============================================================

EmpireZones = EmpireZones or {}
local EZ = EmpireZones

EZ.TYPES = { "base", "farm", "guard", "workshop", "storage" }

-- Bumped by every mutator below. Readers that derive something expensive from the tiles
-- (EmpireBases.getEmpireZoneBase walks every tile of every base zone) cache it against this
-- number instead of recomputing on each call. Mutate zones only through these functions.
EZ.version = 0

local function store()
    local d = ModData.getOrCreate("EmpireZones")
    d.zones = d.zones or {}
    d.nextId = d.nextId or 1
    return d
end
EZ.store = store

function EZ.key(x, y, z) return math.floor(x) .. "," .. math.floor(y) .. "," .. math.floor(z) end

function EZ.parseKey(k)
    local x, y, z = k:match("(-?%d+),(-?%d+),(-?%d+)")
    return tonumber(x), tonumber(y), tonumber(z)
end

function EZ.all() return store().zones end
function EZ.get(id) return store().zones[tostring(id)] end

function EZ.tileCount(zone)
    local n = 0
    if zone and zone.tiles then for _ in pairs(zone.tiles) do n = n + 1 end end
    return n
end

function EZ.newZone(name, ztype)
    local d = store()
    local id = tostring(d.nextId)
    d.nextId = d.nextId + 1
    d.zones[id] = { id = id, name = name or ("Zone " .. id), type = ztype or "base", tiles = {} }
    EZ.version = EZ.version + 1
    return id
end

function EZ.addTile(id, x, y, z)
    local zone = EZ.get(id); if not zone then return end
    zone.tiles[EZ.key(x, y, z)] = true
    EZ.version = EZ.version + 1
end

function EZ.addBlock(id, cx, cy, z, r)
    for dx = -r, r do for dy = -r, r do EZ.addTile(id, cx + dx, cy + dy, z) end end
end

function EZ.removeTile(id, x, y, z)
    local zone = EZ.get(id); if not zone then return end
    zone.tiles[EZ.key(x, y, z)] = nil
    EZ.version = EZ.version + 1
end

function EZ.zoneAt(x, y, z)
    local k = EZ.key(x, y, z)
    for _, zone in pairs(store().zones) do
        if zone.tiles[k] then return zone end
    end
    return nil
end

function EZ.delete(id) store().zones[tostring(id)] = nil; EZ.version = EZ.version + 1 end

-- iterate a zone's tiles as numbers: EZ.forEachTile(zone, function(x,y,z) end)
function EZ.forEachTile(zone, fn)
    if not zone or not zone.tiles then return end
    for k in pairs(zone.tiles) do
        local x, y, z = EZ.parseKey(k)
        if x then fn(x, y, z) end
    end
end

-- ============================================================
-- THE YARD (30 Nov 2026). King: "could you extend the base area which right now has just the indoors to some part
-- outdoors too? ... just like 10 or 5 tiles out from the indoor defined base?"
-- The base reaches N tiles out from every painted base tile on the ground floor (default 6; the Empire menu cycles
-- 6 -> 10 -> 3 -> off). Crates, rain barrels and fields in that ring count as base, and the crew's base area
-- (59_CrewAutoBase) takes the ring in too, which also joins base pieces that stand a few tiles apart.
--   * Ground floor only: the ring is the painted tiles' outline on z >= 0, grown N tiles (a square step, so corners are
--     filled) and laid on z = 0. Basements get no ring.
--   * An Empire farm zone is never yard: farm tiles are cut out of the ring (they are the crew's fields, 65_CrewFarm).
--   * Nothing per frame: the ring is worked out once per zone change (cached against EZ.version) as runs per row.
-- DESIGN (references, internal only): RimWorld's home area, which spreads from what the colony builds; Fallout 4's
--   settlement border, a fixed margin around the buildings that counts as the settlement.
-- UNVERIFIED IN THE GAME: the ring is flat, so a neighbour's house within N tiles counts as base too (its ground floor).
-- ============================================================
EZ.YARD_DEFAULT = 6
EZ.YARD_STEPS = { 6, 10, 3, 0 }
EZ.YARD_MAX = 20

local function clampYard(n)
    n = math.floor(tonumber(n) or EZ.YARD_DEFAULT)
    if n < 0 then n = 0 elseif n > EZ.YARD_MAX then n = EZ.YARD_MAX end
    return n
end

-- tiles the base reaches out on the ground floor (0 = off). Unset means the default.
function EZ.yard()
    local v = store().yard
    if v == nil then return EZ.YARD_DEFAULT end
    return clampYard(v)
end

function EZ.setYard(n)
    n = clampYard(n)
    store().yard = n
    EZ.version = EZ.version + 1
    return n
end

-- the next step of the menu's cycle (6 -> 10 -> 3 -> off -> 6); a value off the cycle goes to the first step
function EZ.nextYard()
    local cur, steps = EZ.yard(), EZ.YARD_STEPS
    local nxt = steps[1]
    for i = 1, #steps do
        if steps[i] == cur then nxt = steps[i % #steps + 1]; break end
    end
    return EZ.setYard(nxt)
end

-- merge sorted {a, b} segments into a flat run list {a1, b1, a2, b2, ...}
local function mergeSegs(segs)
    table.sort(segs, function(p, q) return p[1] < q[1] end)
    local out = {}
    for i = 1, #segs do
        local a, b = segs[i][1], segs[i][2]
        local n = #out
        if n > 0 and a <= out[n] + 1 then
            if b > out[n] then out[n] = b end
        else
            out[n + 1] = a; out[n + 2] = b
        end
    end
    return out
end

-- cut the sorted x list `xs` out of a flat run list
local function cutRuns(runs, xs)
    local out = {}
    for j = 1, #runs, 2 do
        local a, b = runs[j], runs[j + 1]
        for i = 1, #xs do
            local x = xs[i]
            if x > b then break end
            if x >= a then
                if x > a then out[#out + 1] = a; out[#out + 1] = x - 1 end
                a = x + 1
            end
        end
        if a <= b then out[#out + 1] = a; out[#out + 1] = b end
    end
    return out
end

local function sortedXs(set)
    local xs = {}
    for x in pairs(set) do xs[#xs + 1] = x end
    table.sort(xs)
    return xs
end

local function computeYard(d, N)
    local foot, farm, any = {}, {}, false
    for _, zone in pairs(d.zones) do
        if type(zone) == "table" and type(zone.tiles) == "table" then
            if zone.type == "base" then
                for k in pairs(zone.tiles) do
                    local x, y, z = EZ.parseKey(k)
                    if x and z >= 0 then
                        local r = foot[y]; if not r then r = {}; foot[y] = r end
                        r[x] = true; any = true
                    end
                end
            elseif zone.type == "farm" then
                for k in pairs(zone.tiles) do
                    local x, y, z = EZ.parseKey(k)
                    if x and z == 0 then
                        local r = farm[y]; if not r then r = {}; farm[y] = r end
                        r[x] = true
                    end
                end
            end
        end
    end
    if not any then return nil end
    -- 1. each row's painted tiles, grown N to the left and right (runs closer than 2N + 1 merge)
    local hr, ymin, ymax, painted = {}, nil, nil, 0
    for y, set in pairs(foot) do
        local xs = sortedXs(set)
        painted = painted + #xs
        local runs, i = {}, 1
        while i <= #xs do
            local a, b = xs[i], xs[i]
            while i < #xs and xs[i + 1] <= b + 2 * N + 1 do i = i + 1; b = xs[i] end
            runs[#runs + 1] = a - N; runs[#runs + 1] = b + N
            i = i + 1
        end
        hr[y] = runs
        ymin = ymin and math.min(ymin, y) or y
        ymax = ymax and math.max(ymax, y) or y
    end
    -- 2. each row takes the runs of the rows within N above and below
    local rows, tiles = {}, 0
    local x1, x2, y1, y2
    for y = ymin - N, ymax + N do
        local segs = {}
        for yy = y - N, y + N do
            local r = hr[yy]
            if r then for j = 1, #r, 2 do segs[#segs + 1] = { r[j], r[j + 1] } end end
        end
        if #segs > 0 then
            local runs = mergeSegs(segs)
            -- 3. never over an Empire farm
            if farm[y] then runs = cutRuns(runs, sortedXs(farm[y])) end
            if #runs > 0 then
                rows[y] = runs
                for j = 1, #runs, 2 do tiles = tiles + runs[j + 1] - runs[j] + 1 end
                x1 = x1 and math.min(x1, runs[1]) or runs[1]
                x2 = x2 and math.max(x2, runs[#runs]) or runs[#runs]
                y1 = y1 or y; y2 = y
            end
        end
    end
    if not x1 then return nil end
    -- painted ground tiles that are also farm are not base either
    local paintedLeft = painted
    for y, set in pairs(farm) do
        local r = foot[y]
        if r then for x in pairs(set) do if r[x] then paintedLeft = paintedLeft - 1 end end end
    end
    return { n = N, rows = rows, tiles = tiles, yard = tiles - paintedLeft, x1 = x1, x2 = x2, y1 = y1, y2 = y2 }
end

local _yard = { have = false }
-- The ground area the base covers with its yard: { n, rows = { [y] = {a1, b1, a2, b2, ...} }, tiles (painted footprint
-- plus yard), yard (yard tiles only), x1, x2, y1, y2 }, or nil when the yard is off or nothing is painted.
-- Do not change the returned table: it is the cache.
function EZ.yardArea()
    local d = store()
    if _yard.have and _yard.ver == EZ.version and _yard.d == d then return _yard.area end
    local N = EZ.yard()
    local area = nil
    if N > 0 then area = computeYard(d, N) end
    _yard.have, _yard.ver, _yard.d, _yard.area = true, EZ.version, d, area
    return area
end

-- Is x,y (on the ground floor; z, when given, must be 0) inside the base's yard (painted footprint included)?
function EZ.inYard(x, y, z)
    if z ~= nil and math.floor(z) ~= 0 then return false end
    local a = EZ.yardArea()
    if not a then return false end
    local r = a.rows[math.floor(y)]
    if not r then return false end
    x = math.floor(x)
    for j = 1, #r, 2 do
        if x < r[j] then return false end
        if x <= r[j + 1] then return true end
    end
    return false
end
