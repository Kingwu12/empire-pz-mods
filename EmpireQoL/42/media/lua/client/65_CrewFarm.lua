-- Empire QoL - Your Empire farm becomes the crew's fields (30 Nov 2026)
-- King (30 Nov) wants a farm of its own, apart from the base, that the crew works.
-- WHY: NPC Crew's farmer (v3.14, Workshop 3800132623) works only "fields" drawn tile by tile with its own zone cursor in its
-- Fields tab. King paints with Empire Zones instead (right-click > Empire Zones > Farm: corner 1 here / Farm: FINISH here),
-- so this keeps the crew's fields equal to his Empire farm zones (EmpireZones zones of type "farm").
--   * RANGE: each Empire farm goes to King's nearest beacon that reaches it. NPC Crew takes a field only when every tile is
--     within 75 tiles of the beacon (SiteRules.FishRange; counted like the base area, the farthest tile in x or y). Tiles
--     past 75 are left out and counted; a farm past 75 from every beacon gets one console line saying that a beacon within
--     75 tiles of it would make it a crew farm.
--   * SIZE: a field is at most 400 tiles (NPC Crew SR.FARM_TILES_MAX, 20 x 20). A bigger farm is cut on a 20-tile grid that
--     starts at the farm's corner (remembered, so painting more never moves the cuts): one field per square of the grid.
--     At most 64 fields per beacon (NPC Crew refuses the 65th; the console says so).
--   * HAND RULE: never touches a field King drew by hand. Only fields this made are changed or removed ("ours" are
--     remembered by NPC Crew's field id and their exact pieces, ModData EmpireCrewAutoFarm). Farm tiles under a field he
--     drew are left out. A field of ours he changed becomes his; one he deleted is not made again until that part of the
--     farm changes. Kept fields keep their id, so the crop picked for them in the Fields tab stays.
--   * WHEN: at game start, every ten game minutes when the Empire zones or the crew's fields changed (EmpireZones.version
--     and the fields' pieces; nothing is worked out otherwise), and at once from the farm painter.
--   * Through NPC Crew's own calls (Zones.Set with kind "farm", Zones.Remove), so its rules run: in range, not over another
--     field, not in a vanilla animal zone, ground floor unless the sandbox allows dirt above ground.
--   * The yard (EmpireZones_Core) never grows over an Empire farm, and farm tiles are never the crew's base area.
-- The farmer starts once a crop is picked for the field in NPC Crew's Fields tab (63_CrewAutoJobs then gives someone the
-- farm job).
-- WHAT THE FARMER USES (read in NPC Crew 3.14.93, not changed here): seeds and buckets come from the beacon's base storage
-- wherever the field is (inside the base area or not); water comes from the nearest water tile within 45 tiles of the
-- plot (NPC Crew's "Beet" means the plot, not a bed), or from the barrel set for the field in its Fields tab.
-- DESIGN (references, internal only): a growing zone (paint the area, the colonists sow and harvest it) and a
-- crop field (a drawn rectangle that a set of farmers owns).
-- UNVERIFIED IN THE GAME: that Zones.Set takes the fields on King's save (the "[EmpireCrewFarm]" console line gives fields,
-- tiles and every refusal with its reason); that a field removed and made again (King changed that part of the farm) needs
-- its crop picked again; that the farmer walks to a field outside the base area.

EmpireCrewFarm = EmpireCrewFarm or {}
local M = EmpireCrewFarm
local TAG = "[EmpireCrewFarm] "
M.DATA = "EmpireCrewAutoFarm"
M.CELL = 20             -- 20 x 20 = 400 tiles, NPC Crew SR.FARM_TILES_MAX
M.MAX_PARTS = 64        -- NPC Crew client/BanditsNPCZones.lua MAX_PARTS (pieces per field)
M.RANGE = 75            -- NPC Crew SR.FishRange(), used when the crew mod does not say
M.START_DELAY = 330     -- ticks after game start (after 59_CrewAutoBase's 300)
M._memo = nil           -- the Empire zones + crew fields last synced this session
M._said = {}            -- the last console line per beacon or farm, so a line is not repeated

local floor, abs, max, min = math.floor, math.abs, math.max, math.min

local function isFn(t, k) return type(t) == "table" and type(t[k]) == "function" end

local function mpClient()
    local c = false
    pcall(function() c = isClient() and true or false end)
    return c
end

local function halo(player, msg, ok)
    if not player then return end
    pcall(function()
        local c = ok and HaloTextHelper.getColorGreen() or HaloTextHelper.getColorRed()
        HaloTextHelper.addTextWithArrow(player, msg, "[br/]", false, c)
    end)
end

-- the NPC Crew calls this needs, or nil + why
local function api()
    local B = BanditsNPC
    if type(B) ~= "table" then return nil, "NPC Crew isn't running" end
    local Z, R, SR = B.Zones, B.BeaconRegistry, B.SiteRules
    if not (isFn(Z, "Set") and isFn(Z, "Remove") and isFn(R, "Sites") and isFn(R, "KeyFor") and isFn(SR, "FarmZones")) then
        return nil, "NPC Crew's fields aren't available (needs NPC Crew 3.14 or newer)"
    end
    return { Z = Z, R = R, SR = SR, KIND = (type(Z.KIND) == "table" and Z.KIND.FARM) or "farm" }
end

function M.ready() return api() ~= nil and type(EmpireZones) == "table" and isFn(EmpireZones, "all") end

local function range(a)
    local n = M.RANGE
    pcall(function() if isFn(a.SR, "FishRange") then n = tonumber(a.SR.FishRange()) or n end end)
    return floor(n)
end

local function store()
    local d = ModData.getOrCreate(M.DATA)
    if type(d.fields) ~= "table" then d.fields = {} end   -- [beacon key][fid] = { key = farm|z|cell, sig }: the fields this made
    if type(d.gone) ~= "table" then d.gone = {} end       -- [beacon key|farm|z|cell|sig] = true: a field of ours King deleted
    if type(d.origin) ~= "table" then d.origin = {} end   -- [farm zone id] = { x, y }: where the farm's 20-tile grid starts
    return d
end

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

local function keyOf(a, site) return a.R.KeyFor(floor(site.x), floor(site.y), floor(site.z or 0)) end

local function sortedSites(a)
    local sites = mySites(a)
    table.sort(sites, function(p, q) return keyOf(a, p) < keyOf(a, q) end)
    return sites
end

local function parseKey(k)
    if isFn(EmpireZones, "parseKey") then return EmpireZones.parseKey(k) end
    local x, y, z = tostring(k):match("(-?%d+),(-?%d+),(-?%d+)")
    return tonumber(x), tonumber(y), tonumber(z)
end

local function sortedKeys(t)
    local ks = {}
    for k in pairs(t) do ks[#ks + 1] = k end
    table.sort(ks, function(p, q) return tostring(p) < tostring(q) end)
    return ks
end

-- the exact pieces of a field, order-free
local function sigOf(parts)
    local t = {}
    for i = 1, #(parts or {}) do
        local p = parts[i]
        t[#t + 1] = floor(min(p.x1, p.x2)) .. "," .. floor(min(p.y1, p.y2)) .. "," .. floor(max(p.x1, p.x2)) .. ","
            .. floor(max(p.y1, p.y2))
    end
    table.sort(t)
    return table.concat(t, ";")
end
M.sigOf = sigOf

local function numKeys(t)
    local ks = {}
    for k in pairs(t) do ks[#ks + 1] = k end
    table.sort(ks)
    return ks
end

-- tiles { [y] = { [x] = true } } as rectangles: runs along each row, stacked where the same run repeats on the next row
local function cover(rows)
    local out, open, prevY = {}, {}, nil
    for _, y in ipairs(numKeys(rows)) do
        local xs = numKeys(rows[y])
        local nextOpen = {}
        local i = 1
        while i <= #xs do
            local a, b = xs[i], xs[i]
            while i < #xs and xs[i + 1] == b + 1 do i = i + 1; b = xs[i] end
            local k = a .. ":" .. b
            local o = (prevY == y - 1) and open[k] or nil
            if o then o.y2 = y
            else o = { x1 = a, y1 = y, x2 = b, y2 = y }; out[#out + 1] = o end
            nextOpen[k] = o
            i = i + 1
        end
        open, prevY = nextOpen, y
    end
    return out
end
M.cover = cover

local function fieldsOf(a, site)
    local list = {}
    pcall(function() list = a.SR.FarmZones(site) or {} end)
    return list
end

local function liveField(a, site, fid)
    for _, zn in ipairs(fieldsOf(a, site)) do if zn.fid == fid then return zn end end
    return nil
end

-- the Empire farm zones: { id, name, n, z = { [z] = { {x, y}, ... } }, x1, y1 }
local function empireFarms()
    local out = {}
    for id, zone in pairs(EmpireZones.all() or {}) do
        if type(zone) == "table" and zone.type == "farm" and type(zone.tiles) == "table" then
            local f = { id = tostring(zone.id or id), name = tostring(zone.name or ("Farm " .. tostring(id))), n = 0, z = {} }
            for k in pairs(zone.tiles) do
                local x, y, z = parseKey(k)
                if x and y and z then
                    f.z[z] = f.z[z] or {}
                    f.z[z][#f.z[z] + 1] = { x, y }
                    f.n = f.n + 1
                    f.x1 = f.x1 and min(f.x1, x) or x
                    f.y1 = f.y1 and min(f.y1, y) or y
                end
            end
            if f.n > 0 then out[#out + 1] = f end
        end
    end
    table.sort(out, function(p, q) return p.id < q.id end)
    return out
end

-- the pieces of every field this did not make, per floor (they are left alone, and farm tiles under them left out)
local function otherFields(a, d)
    local byZ = {}
    for key, site in pairs(a.R.Sites() or {}) do
        if type(site) == "table" then
            local recs = d.fields[tostring(key)] or {}
            for _, zn in ipairs(fieldsOf(a, site)) do
                if not (zn.fid and recs[zn.fid]) and type(zn.parts) == "table" then
                    local z = floor(tonumber(zn.z) or 0)
                    byZ[z] = byZ[z] or {}
                    for _, p in ipairs(zn.parts) do byZ[z][#byZ[z] + 1] = p end
                end
            end
        end
    end
    return byZ
end

local function under(list, x, y)
    if not list then return false end
    for i = 1, #list do
        local p = list[i]
        if x >= min(p.x1, p.x2) and x <= max(p.x1, p.x2) and y >= min(p.y1, p.y2) and y <= max(p.y1, p.y2) then return true end
    end
    return false
end

local function newStats()
    return { fields = 0, made = 0, kept = 0, removed = 0, tiles = 0, far = 0, under = 0, deleted = 0, refused = 0,
             why = {}, handed = 0, gone = 0, farms = 0 }
end

local WHY = { far = "past the range", farmoverlap = "over another field", farmanimal = "in an animal zone",
              farmground = "above the ground floor (the sandbox does not allow dirt above ground)",
              farmmany = "the beacon has 64 fields already", farmlarge = "over 400 tiles", farmparts = "too many pieces",
              farmforeign = "in another player's base", reserved = "next to another player's beacon",
              nomodule = "NPC Crew's farm rules are missing", error = "NPC Crew failed" }

-- Plan: which beacon each Empire farm goes to, cut into fields. Returns plans[beacon key] = { site, stats, want = {
-- [farm|z|cell] = { parts, sig, n } } } and the farms no beacon reaches.
local function plan(a, d, sites, lim)
    local plans, unreached, others = {}, {}, otherFields(a, d)
    for _, s in ipairs(sites) do plans[keyOf(a, s)] = { site = s, stats = newStats(), want = {} } end
    local live = {}
    for _, f in ipairs(empireFarms()) do
        live[f.id] = true
        local best, bestD = nil, nil
        for _, s in ipairs(sites) do
            local bx, by = floor(s.x), floor(s.y)
            local dmin = nil
            for _, tiles in pairs(f.z) do
                for i = 1, #tiles do
                    local dd = max(abs(tiles[i][1] - bx), abs(tiles[i][2] - by))
                    if not dmin or dd < dmin then dmin = dd end
                end
            end
            if dmin and (not bestD or dmin < bestD) then best, bestD = s, dmin end
        end
        if not best or bestD > lim then
            unreached[#unreached + 1] = { farm = f, d = bestD }
        else
            local P = plans[keyOf(a, best)]
            local st = P.stats
            st.farms = st.farms + 1
            local o = d.origin[f.id]
            if type(o) ~= "table" then o = { x = f.x1, y = f.y1 }; d.origin[f.id] = o end
            local bx, by = floor(best.x), floor(best.y)
            for z, tiles in pairs(f.z) do
                for i = 1, #tiles do
                    local x, y = tiles[i][1], tiles[i][2]
                    if max(abs(x - bx), abs(y - by)) > lim then st.far = st.far + 1
                    elseif under(others[z], x, y) then st.under = st.under + 1
                    else
                        local ck = f.id .. "|" .. z .. "|" .. floor((x - o.x) / M.CELL) .. "," .. floor((y - o.y) / M.CELL)
                        local w = P.want[ck]
                        if not w then w = { z = z, rows = {}, n = 0 }; P.want[ck] = w end
                        w.rows[y] = w.rows[y] or {}
                        w.rows[y][x] = true
                        w.n = w.n + 1
                    end
                end
            end
        end
    end
    for _, id in ipairs(sortedKeys(d.origin)) do if not live[id] then d.origin[id] = nil end end
    for _, k in ipairs(sortedKeys(d.gone)) do
        local fid = tostring(k):match("^[^|]*|([^|]*)|")
        if not (fid and live[fid]) then d.gone[k] = nil end
    end
    for _, P in pairs(plans) do
        for _, w in pairs(P.want) do
            w.parts = cover(w.rows)
            if #w.parts > M.MAX_PARTS then   -- a ragged corner of a farm: the square it fills instead
                local x1, y1, x2, y2
                for _, p in ipairs(w.parts) do
                    x1 = x1 and min(x1, p.x1) or p.x1; y1 = y1 and min(y1, p.y1) or p.y1
                    x2 = x2 and max(x2, p.x2) or p.x2; y2 = y2 and max(y2, p.y2) or p.y2
                end
                w.parts = { { x1 = x1, y1 = y1, x2 = x2, y2 = y2 } }
            end
            w.sig = sigOf(w.parts)
            w.rows = nil
        end
    end
    return plans, unreached
end

-- the fields of ours King deleted or changed since the last look
local function audit(a, d, sk, site, st)
    local recs = d.fields[sk]
    if type(recs) ~= "table" then recs = {}; d.fields[sk] = recs end
    for _, fid in ipairs(sortedKeys(recs)) do
        local rec = recs[fid]
        local zn = liveField(a, site, fid)
        if not zn then
            d.gone[sk .. "|" .. tostring(rec.key) .. "|" .. tostring(rec.sig)] = true
            recs[fid] = nil
            st.gone = st.gone + 1
        elseif sigOf(zn.parts) ~= rec.sig then
            recs[fid] = nil
            st.handed = st.handed + 1
        end
    end
    return recs
end

local function fresh(a, sk, site)
    local s = nil
    pcall(function() s = (a.R.Sites() or {})[sk] end)
    return type(s) == "table" and s or site
end

-- Make one beacon's fields match its plan, in two steps for every beacon: first the fields of ours that go (so a farm
-- that moved to a nearer beacon is free), then the fields to make.
local function removeStep(a, d, sk, P)
    local site, st = P.site, P.stats
    local recs = audit(a, d, sk, site, st)
    local kept = {}
    P.kept, P.recs = kept, recs
    for _, fid in ipairs(sortedKeys(recs)) do
        local rec = recs[fid]
        local w = P.want[rec.key]
        if w and w.sig == rec.sig and not kept[rec.key] then
            kept[rec.key] = fid
        else
            local zn = liveField(a, site, fid)
            local ok = false
            if zn then
                local okCall, r = pcall(a.Z.Remove, site, zn)
                ok = okCall and r and true or false
                if not okCall then print(TAG .. "beacon " .. sk .. ": removing field " .. tostring(fid) .. " failed: " .. tostring(r)) end
            end
            if ok or not zn then recs[fid] = nil; st.removed = st.removed + 1 end
            site = fresh(a, sk, site)
        end
    end
end

local function makeStep(a, d, sk, P)
    local site, st, kept, recs = fresh(a, sk, P.site), P.stats, P.kept, P.recs
    for _, ck in ipairs(sortedKeys(P.want)) do
        local w = P.want[ck]
        if kept[ck] then
            st.kept = st.kept + 1; st.fields = st.fields + 1; st.tiles = st.tiles + w.n
        elseif d.gone[sk .. "|" .. ck .. "|" .. w.sig] then
            st.deleted = st.deleted + w.n
        else
            a.Z.LastRefusal = nil
            local okCall, zn = pcall(a.Z.Set, site, a.KIND, w.parts, w.z, 0)
            if okCall and type(zn) == "table" and zn.fid ~= nil then
                recs[zn.fid] = { key = ck, sig = w.sig }
                st.made = st.made + 1; st.fields = st.fields + 1; st.tiles = st.tiles + w.n
            else
                local lr = a.Z.LastRefusal
                local code = (not okCall and "error") or (type(lr) == "table" and tostring(lr.code)) or "error"
                if not okCall then print(TAG .. "beacon " .. sk .. ": NPC Crew failed on a field: " .. tostring(zn)) end
                st.refused = st.refused + w.n
                st.why[code] = (st.why[code] or 0) + w.n
            end
            site = fresh(a, sk, site)
        end
    end
end

local function line(sk, st, lim)
    local why = {}
    for _, code in ipairs(sortedKeys(st.why)) do why[#why + 1] = (WHY[code] or code) .. " " .. st.why[code] end
    local extra = ""
    if st.handed > 0 then extra = extra .. "; " .. st.handed .. " field(s) you changed are yours now (left alone)" end
    if st.gone > 0 then extra = extra .. "; " .. st.gone .. " field(s) you deleted are not made again" end
    return string.format("beacon %s: crew fields from your Empire farms: %d fields (made %d, kept %d, removed %d), %d tiles; "
        .. "too far from the beacon (past %d) %d tiles; refused by NPC Crew %d tiles%s; left out under fields you drew %d, "
        .. "of fields you deleted %d%s",
        sk, st.fields, st.made, st.kept, st.removed, st.tiles, lim, st.far, st.refused,
        (#why > 0) and (" (" .. table.concat(why, ", ") .. ")") or "", st.under, st.deleted, extra)
end

local function say(key, msg)
    if M._said[key] == msg then return false end
    M._said[key] = msg
    print(TAG .. msg)
    return true
end

-- what the sync looks at: the Empire zones, the range and every field of every beacon of yours
local function memoOf(a, sites, lim)
    local t = { tostring(EmpireZones.version), tostring(lim) }
    for _, s in ipairs(sites) do
        local fs = {}
        for _, zn in ipairs(fieldsOf(a, s)) do fs[#fs + 1] = tostring(zn.fid) .. "=" .. sigOf(zn.parts) end
        table.sort(fs)
        t[#t + 1] = keyOf(a, s) .. ":" .. table.concat(fs, "/")
    end
    return table.concat(t, "|")
end

-- Sync the crew's fields with the Empire farm zones. force skips the "nothing changed" memo (the farm painter).
-- Returns { [beacon key] = stats }, plus the list of farms no beacon reaches; nil + why when it cannot run.
function M.sync(force, player)
    if mpClient() then return nil, "multiplayer client" end
    local a, why = api()
    if not a then return nil, why end
    if not (type(EmpireZones) == "table" and isFn(EmpireZones, "all")) then return nil, "Empire Zones isn't running" end
    local sites = sortedSites(a)
    local lim = range(a)
    local memo = memoOf(a, sites, lim)
    if not force and M._memo == memo then return nil, "same" end
    local d = store()
    local plans, unreached = plan(a, d, sites, lim)
    local out, failed = {}, {}
    local made, refused, nFailed = 0, 0, 0
    for _, step in ipairs({ removeStep, makeStep }) do
        for _, s in ipairs(sites) do
            local sk = keyOf(a, s)
            if not failed[sk] then
                local ok, err = pcall(step, a, d, sk, plans[sk])
                if not ok then failed[sk] = true; nFailed = nFailed + 1; print(TAG .. "beacon " .. sk .. ": field sync failed: " .. tostring(err)) end
            end
        end
    end
    for _, s in ipairs(sites) do
        local sk = keyOf(a, s)
        local st = plans[sk].stats
        if not failed[sk] then
            out[sk] = st
            made = made + st.made
            refused = refused + st.refused
            local ours = sortedKeys(d.fields[sk] or {})[1] ~= nil
            if st.farms > 0 or st.removed > 0 or st.gone > 0 or st.handed > 0 or ours then say(sk, line(sk, st, lim)) end
        end
    end
    for _, u in ipairs(unreached) do
        local f = u.farm
        local msg
        if u.d then
            msg = string.format("Empire farm '%s' (%d tiles) is %d tiles from your nearest beacon; NPC Crew farms only within "
                .. "%d tiles of a beacon, so a beacon within %d tiles of it would make it a crew farm", f.name, f.n, u.d, lim, lim, lim)
        else
            msg = string.format("Empire farm '%s' (%d tiles): you have no beacon yet; a beacon within %d tiles of it would make "
                .. "it a crew farm", f.name, f.n, lim)
        end
        say("farm|" .. f.id, msg)
    end
    if player then
        if made > 0 then halo(player, "Crew field ready: pick its crop in NPC Crew's Fields tab", true)
        elseif #unreached > 0 then halo(player, "This farm is past " .. lim .. " tiles from every beacon: the crew can't farm it", false) end
    end
    -- a refusal is tried again at the next ten-minute check (an animal zone may have moved; nothing else would tell us)
    M._memo = (refused == 0 and nFailed == 0) and memoOf(a, sortedSites(a), lim) or nil
    return out, unreached
end

local function auto()
    local ok, err = pcall(M.sync, false)
    if not ok then print(TAG .. "auto failed: " .. tostring(err)) end
end

local wait = nil
local function tick()
    if not wait then return end
    wait = wait - 1
    if wait > 0 then return end
    wait = nil
    Events.OnTick.Remove(tick)
    auto()
end

Events.OnGameStart.Add(function()
    wait = M.START_DELAY
    Events.OnTick.Add(tick)
end)
Events.EveryTenMinutes.Add(function()
    if wait then return end
    auto()
end)
