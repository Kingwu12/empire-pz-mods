-- Empire QoL - Crew auto farm (30 Nov 2026): crew fields pick their own crop and every crew base gets a produce crate,
-- so a farmer works without anyone setting her up. Built on the NPC Crew mod (Bandits).
-- King: "i want to be as hands off as possible... we have many seeds and also idk like shoudlnt it just put food into
--        food sotrage area and how does it get seeds to plant again?"
--
-- WHY: NPC Crew's farmer only sows a field that has a crop picked (Fields tab, one field at a time), and she delivers the
--   harvest to the base's produce crate (the collection crate when none is set). Nothing picks either one by itself, so
--   a new field (one drawn in the Fields tab, or one 65_CrewFarm made from an Empire farm zone) stays empty and the
--   harvest lands wherever. Seeds come back on their own: NPC Crew's seed automation
--   (field rule seedAuto, on by default, left alone here) keeps seed beds and brings the spare seed to the produce
--   crate, where her seed count finds it again. So a crop sown once keeps itself going.
--
-- WHAT IT DOES (single player; once shortly after load, then every 10 game minutes; EmpireCrewFarmAuto.auto):
--   1. CROPS. Every field of your crew bases with no crop gets the crop you have the most seeds of that can be sown
--      this month. Seeds count like NPC Crew counts them: loose seeds + 5 x packets, in its crew bins, collection and
--      produce crate (Farm.SeedScan), what your farmers carry (Farm.SeedsIn), plus your other Empire boxes within 45
--      tiles of the beacon. A crop the farmer can reach beats one whose seeds sit only in boxes she doesn't take from
--      (the line then says to label the boxes for the crew). Ties: the crop whose best month is now, then the name key.
--      Written through NPC Crew's own door (Farm.SetRule, the same call as its crop window). The fields it picked are
--      remembered in the save. A field whose crop you picked, changed or cleared is yours and is never touched again.
--      On its own fields it re-picks when the crop can't be sown this month or its seeds and packets are all gone, but
--      never while plants of that crop are still growing (it waits for the harvest). Nothing in season with seeds: the
--      field is left alone, one console line says so, and it looks again after a game hour.
--   2. PRODUCE CRATE. A crew base with no produce crate gets one: the Empire food box (tagged fresh, dry or frozen
--      food, or an untagged fridge or freezer) nearest the base's fields (the beacon when it has none), within 45 tiles
--      of the beacon, with ROOM_KG free; else the nearest Empire box with room. Set through NPC Crew's own door
--      (Storage.SetYieldCrate, the "Assign produce crate" button). A box with another crew job (collection, delivery,
--      ingredient, fish or dung crate) or one you told the crew to keep out of is never taken; NPC Crew's own
--      refusals are respected and the next box is tried. When the crate it set is full (under MOVE_KG free) or gone,
--      it moves to the next best box. A crate you set, changed or cleared is yours and is never touched.
--      NEVER AN APPLIANCE (King's log, 1 Dec 2026: the collection crate was set to a Barbecue): a barbecue, stove,
--      oven, microwave, fireplace, campfire, grill, furnace, forge, kiln, generator and the like (79's
--      EmpireCrewHandsOff.applianceOf) is never the produce crate; one this file set on one moves to the next best box
--      (one console line; no box: it stays, said once).
--      WITH 79 CREW HANDS OFF FILING (EmpireCrewHandsOff.plainDrops(), 1 Dec 2026): the harvest is filed from the
--      produce crate into the fridge by 79, so the crate goes only on an EMPTY PLAIN Empire box (EmpireCrewHandsOff
--      .autoBoxOk: no storage tag, not PRIMARY, no type affinity, not a fridge or freezer, nothing in it), never on a
--      food box; a produce crate this file set on a food box moves to such a box. No box qualifies: nothing is set
--      and one halo and console line asks for an empty crate. A full produce crate stays (79 empties it).
--   3. One console line per field or base per change: "[EmpireCrewCrop] beacon x,y,z field N: ...".
--   AUTOMATIC MODE: on by default. EmpireCrewFarmAuto.setAuto / isAuto / toggleAuto (EmpireQoL_CrewAutoFarmToggle), saved
--   in the save's ModData.
--
-- DESIGN (references, internal only): growing zones (a zone holds one plant, colonists sow it from stock and
--   haul the harvest to the nearest stockpile that takes it) and auto-seeding (sow what you have the
--   most of, in season). Ours: NPC Crew's own doors for every write, and a remembered "ours" mark per field and per
--   crate so a choice made by hand always wins (the same rule as 59 Crew auto base).
-- PERFORMANCE: nothing per frame or per tick (the start countdown removes itself). One pass every 10 game minutes. A
--   base whose fields have their crop and whose crate is fine costs one rule read per field, one seed count of the
--   current crop per auto-picked field (NPC Crew caches it 5 s) and one crate lookup. The Empire boxes are listed (one
--   EmpireSortAll storage scan per pass, shared by all bases) only when a crop has to be picked or a crate set or
--   moved. A field or crate with nothing to do is looked at again after IDLE_PASSES passes (one game hour).
-- UNVERIFIED in game: that a crop written by Farm.SetRule from this timer makes the farmer sow like the crop window
--   does; that SFarmingSystem (read through Farm.PlantAt) knows the plants of an unloaded field in single player (a
--   field it can't read counts as "maybe growing" and is not re-picked); that farming_vegetableconf.props[crop].bestMonth
--   is a list of month numbers on 42.22 (vanilla ISFarmingMenu reads it that way); the cost of one EmpireSortAll storage
--   scan in a big base; that taking a box with a crew category label (54 Crew QoL's labels) as the produce crate leaves
--   the sorter happy (NPC Crew clears that label itself, "newest act wins"); that EveryTenMinutes fires on the client
--   in single player; the whole thing against NPC Crew 3.14.93.1 in a real save.

EmpireCrewFarmAuto = EmpireCrewFarmAuto or {}
local M = EmpireCrewFarmAuto

local CFG = {
    START_DELAY  = 600,  -- ticks after load before the first pass (59 Crew auto base runs at 300, so its areas come first)
    ROOM_KG      = 5,    -- free weight a box needs to become the produce crate
    MOVE_KG      = 2,    -- the crate this file set moves on when less than this is free
    IDLE_PASSES  = 6,    -- a field or crate with nothing to do is looked at again after this many passes (one game hour)
    PACKET_SEEDS = 5,    -- seeds per packet when NPC Crew's Farm.PACKET_SEEDS is missing
    RANGE        = 45,   -- tiles from the beacon (NPC Crew's St.YIELD_CRATE_RANGE) when its reach call is missing
}
M.cfg = CFG

local TAG = "[EmpireCrewCrop] "
local STORE = "EmpireCrewFarmAuto"   -- not "EmpireCrewAutoFarm": 65_CrewFarm keeps its fields there
local FOOD_TAGS = { Perishable = true, DryFood = true, Frozen = true }   -- Empire tags that mean "food box"

local told = {}   -- key (field, base) -> the last line printed for it: one line per change
local idle = {}   -- key -> passes left before a field or crate with nothing to do is looked at again
local seedSet = nil   -- every seed and packet type of every crop: [fullType] = "seed" | "packet"

-- forget this session's console lines and waits (the mock tests use it between cases; harmless in game)
function M.resetSession() told, idle, seedSet = {}, {}, nil end

local function isFn(t, k) return type(t) == "table" and type(t[k]) == "function" end

local function mpClient()
    local mp = false
    pcall(function() mp = isClient() == true end)
    return mp
end

local function say(key, msg)
    if told[key] == msg then return false end
    told[key] = msg
    print(TAG .. msg)
    return true
end

local function store()
    local d = nil
    pcall(function() d = ModData.getOrCreate(STORE) end)
    if type(d) ~= "table" then return nil end
    if type(d.ours) ~= "table" then d.ours = {} end            -- [sk][fid] = the crop this file set
    if type(d.hand) ~= "table" then d.hand = {} end            -- [sk][fid] = true: your field, never touched
    if type(d.crate) ~= "table" then d.crate = {} end          -- [sk] = the produce crate key this file set
    if type(d.crateHand) ~= "table" then d.crateHand = {} end  -- [sk] = true: your crate, never touched
    return d
end

function M.isAuto() local d = store(); return not (d and d.auto == false) end

-- ---------- NPC Crew ----------
local function api()
    local B = BanditsNPC
    if type(B) ~= "table" then return nil, "NPC Crew isn't running" end
    local Fm, St, R = B.Farm, B.Storage, B.BeaconRegistry
    if not (isFn(Fm, "Fields") and isFn(Fm, "Rule") and isFn(Fm, "SetRule") and isFn(Fm, "CropList")
            and isFn(Fm, "SeedScan") and isFn(Fm, "SowMonthOk")) then
        return nil, "NPC Crew farming isn't loaded"
    end
    if not (isFn(St, "YieldCrateOf") and isFn(St, "SetYieldCrate") and isFn(St, "BinKey") and isFn(St, "AddressOf")) then
        return nil, "NPC Crew storage isn't loaded"
    end
    if not (isFn(R, "Sites") and isFn(R, "KeyFor")) then return nil, "NPC Crew bases aren't loaded" end
    return { Fm = Fm, St = St, R = R, Lv = B.Livestock, Q = B.Squad }
end

function M.ready() return api() ~= nil end

-- your crew bases (R.MySites when NPC Crew has it), in a fixed order
local function mySites(a)
    local list = nil
    if isFn(a.R, "MySites") then pcall(function() list = a.R.MySites() end) end
    if type(list) ~= "table" then
        list = {}
        pcall(function() for _, s in pairs(a.R.Sites()) do list[#list + 1] = s end end)
    end
    local out = {}
    for _, s in ipairs(list) do
        if type(s) == "table" and type(s.x) == "number" and type(s.y) == "number" then out[#out + 1] = s end
    end
    table.sort(out, function(p, q)
        if p.x ~= q.x then return p.x < q.x end
        if p.y ~= q.y then return p.y < q.y end
        return (p.z or 0) < (q.z or 0)
    end)
    return out
end

-- the base record as NPC Crew holds it right now (a write can swap the table)
local function fresh(a, sk, site)
    local s = nil
    pcall(function() s = a.R.Sites()[sk] end)
    if type(s) == "table" then return s end
    return site
end

local function fieldsOf(a, ctx, site, sk)
    if ctx.fields[sk] then return ctx.fields[sk] end
    local f = nil
    pcall(function() f = a.Fm.Fields(site) end)
    if type(f) ~= "table" then f = {} end
    ctx.fields[sk] = f
    return f
end

local function cropList(a)
    local l = nil
    pcall(function() l = a.Fm.CropList() end)
    if type(l) == "table" then return l end
    return {}
end

local function cropName(a, key)
    for _, c in ipairs(cropList(a)) do
        if c.key == key then return tostring(c.name or key) end
    end
    return tostring(key)
end

local function packetSeeds(a) return tonumber(a.Fm.PACKET_SEEDS) or CFG.PACKET_SEEDS end

local function sowOk(a, crop)
    local ok = false
    pcall(function() ok = a.Fm.SowMonthOk(crop) == true end)
    return ok
end

local function bestNow(crop, m)
    local yes = false
    if not m then return false end
    pcall(function()
        local bm = farming_vegetableconf.props[crop].bestMonth
        for i = 1, #bm do
            if bm[i] == m then yes = true end
        end
    end)
    return yes
end

local function month()
    local m = nil
    pcall(function() m = getGameTime():getMonth() + 1 end)
    return m
end

-- ---------- Empire boxes ----------
-- one EmpireSortAll storage scan per pass, only when something needs it
local function storageRows(ctx)
    if ctx.rows then return ctx.rows end
    ctx.rows = {}
    local ES = EmpireSortAll
    if type(ES) == "table" and isFn(ES.storage, "list") then
        local ok, r = pcall(ES.storage.list, ctx.player)
        if ok and type(r) == "table" then
            ctx.rows = r
        elseif not ok then
            say("rows", "Empire storage list failed: " .. tostring(r))
        end
    end
    return ctx.rows
end

-- NPC Crew's address and bin key of an Empire box (once per row)
local function rowKey(a, row)
    if row._efAddr == nil then
        local ad = nil
        pcall(function() ad = a.St.AddressOf(row.c) end)
        row._efAddr = ad or false
        if ad then row._efKey = a.St.BinKey(ad.x, ad.y, ad.z or 0, ad.idx or 1) end
    end
    if not row._efAddr then return nil, nil end
    return row._efAddr, row._efKey
end

local function inReach(a, site, x, y)
    local far = nil
    if isFn(a.St, "YieldCrateReach") then
        pcall(function()
            local _d
            _d, far = a.St.YieldCrateReach(site, x, y)
        end)
    end
    if far == nil then
        local dx, dy = x - site.x, y - site.y
        return dx * dx + dy * dy <= CFG.RANGE * CFG.RANGE
    end
    return far == false
end

local function seedTypes(a)
    if seedSet then return seedSet end
    local set, any = {}, false
    for _, c in ipairs(cropList(a)) do
        pcall(function()
            for _, ft in ipairs(a.Fm.SeedTypesOf(c.key, true) or {}) do set[ft] = "seed"; any = true end
            for _, pt in ipairs(a.Fm.PacketTypesOf(c.key) or {}) do set[pt] = "packet"; any = true end
        end)
    end
    if any then seedSet = set end
    return set
end

-- seeds and packets in the Empire boxes of this base that are NOT crew bins (those NPC Crew counts itself): [fullType] = n
local function empireStock(a, ctx, site, sk)
    if ctx.emp[sk] then return ctx.emp[sk] end
    local out = {}
    ctx.emp[sk] = out
    local list = storageRows(ctx)
    if #list == 0 then return out end
    local crew = {}
    if isFn(a.Lv, "FeedSources") then
        pcall(function()
            for _, b in ipairs(a.Lv.FeedSources(site, { supply = true }) or {}) do
                if type(b.key) == "string" then crew[b.key] = true end
            end
        end)
    end
    local yk = a.St.YieldCrateOf(site)
    if yk then crew[yk] = true end
    local types = seedTypes(a)
    local good = a.Fm.GoodSeed
    for _, row in ipairs(list) do
        local ad, key = rowKey(a, row)
        if ad and key and not crew[key] and inReach(a, site, ad.x, ad.y) then
            pcall(function()
                local items = row.c:getItems()
                for i = 0, items:size() - 1 do
                    local it = items:get(i)
                    local ft = it and it:getFullType()
                    local kind = ft and types[ft]
                    if kind and not it:isFavorite() then
                        local ok = true
                        if kind == "seed" and type(good) == "function" then
                            ok = false
                            pcall(function() ok = good(it) == true end)
                        end
                        if ok then out[ft] = (out[ft] or 0) + 1 end
                    end
                end
            end)
        end
    end
    return out
end

-- ---------- seed counts ----------
local function farmersOf(a, ctx, sk)
    if not ctx.farmers then
        ctx.farmers = {}
        if isFn(a.Q, "Collect") then
            local list = {}
            pcall(function()
                list = a.Q.Collect(function(b) return type(b) == "table" and type(b.farm) == "table" end) or {}
            end)
            for _, e in ipairs(list) do
                local b, z = e.brain, e.zombie
                if z and type(b) == "table" and type(b.farm) == "table" and type(b.farm.s) == "string" then
                    local t = ctx.farmers[b.farm.s] or {}
                    t[#t + 1] = { z = z, uid = b.npcUid or b.id }
                    ctx.farmers[b.farm.s] = t
                end
            end
        end
    end
    return ctx.farmers[sk] or {}
end

-- { crew, carried, reach = crew + carried (the farmer can get these), empire (only with all), total }
local function stock(a, ctx, site, sk, crop, withVeg, all)
    local ck = sk .. "|" .. crop .. "|" .. (withVeg and "1" or "0")
    local c = ctx.counts[ck]
    if not c then
        c = { crew = 0, carried = 0, empire = nil }
        local scan = nil
        pcall(function() scan = a.Fm.SeedScan(site, crop, withVeg) end)
        if type(scan) == "table" then
            c.crew = tonumber(scan.avail)
                or ((tonumber(scan.total) or 0) + packetSeeds(a) * (tonumber(scan.packs) or 0))
        end
        if isFn(a.Fm, "SeedsIn") then
            for _, f in ipairs(farmersOf(a, ctx, sk)) do
                pcall(function() c.carried = c.carried + #(a.Fm.SeedsIn(f.z, crop, withVeg, f.uid) or {}) end)
            end
        end
        c.reach = c.crew + c.carried
        ctx.counts[ck] = c
    end
    if all and c.empire == nil then
        local emp = empireStock(a, ctx, site, sk)
        local n, p = 0, 0
        pcall(function() for _, ft in ipairs(a.Fm.SeedTypesOf(crop, withVeg) or {}) do n = n + (emp[ft] or 0) end end)
        pcall(function() for _, pt in ipairs(a.Fm.PacketTypesOf(crop) or {}) do p = p + (emp[pt] or 0) end end)
        c.empire = n + packetSeeds(a) * p
    end
    c.total = c.reach + (c.empire or 0)
    return c
end

-- the better of two candidate crops: one the farmer can reach, then more seeds, then best month now, then the key
local function better(x, y)
    if not y then return true end
    local xr, yr = x.reach > 0, y.reach > 0
    if xr ~= yr then return xr end
    if x.total ~= y.total then return x.total > y.total end
    if x.best ~= y.best then return x.best end
    return x.key < y.key
end

local function pick(a, ctx, site, sk, withVeg, skip)
    local m = month()
    local best = nil
    for _, c in ipairs(cropList(a)) do
        if type(c.key) == "string" and c.key ~= skip and sowOk(a, c.key) then
            local s = stock(a, ctx, site, sk, c.key, withVeg, true)
            if s.total > 0 then
                local cand = { key = c.key, name = tostring(c.name or c.key), reach = s.reach, total = s.total,
                               best = bestNow(c.key, m) }
                if better(cand, best) then best = cand end
            end
        end
    end
    return best
end

-- are plants of this crop growing on the field? true | false | nil (could not read every tile)
local function growing(a, zone, crop)
    if not (isFn(a.Fm, "TileList") and isFn(a.Fm, "PlantAt")) then return nil end
    local tiles = nil
    pcall(function() tiles = a.Fm.TileList(zone) end)
    if type(tiles) ~= "table" then return nil end
    local zz = tonumber(zone.z) or 0
    for i = 1, #tiles do
        local t = tiles[i]
        local p, src = nil, nil
        local ok = pcall(function() p, src = a.Fm.PlantAt(t.x, t.y, zz) end)
        if not ok or src == nil then return nil end
        if p ~= nil then
            local st, seed = nil, nil
            pcall(function() st = p.state; seed = p.typeOfSeed end)
            if st == "seeded" and seed == crop then return true end
        end
    end
    return false
end

-- ---------- crops ----------
local LABEL_HINT = "its seeds are only in Empire boxes the crew doesn't take from: Empire menu > Label my boxes for the crew"

local function setCrop(a, ctx, sk, zone, p, ours, where, fk, lead)
    local ok, code = false, nil
    local okc, err = pcall(function() ok, code = a.Fm.SetRule(sk, zone.fid, "crop", p.key) end)
    if not okc then code = "error " .. tostring(err) end
    if ok ~= true then
        idle[fk] = CFG.IDLE_PASSES
        say(fk, where .. "NPC Crew refused the crop " .. p.name .. " (" .. tostring(code) .. ")")
        return false
    end
    ours[zone.fid] = p.key
    ctx.changes = ctx.changes + 1
    local line = where .. lead .. p.name .. " (" .. p.total .. " seeds counting packets, sowable this month)"
    if p.reach <= 0 then line = line .. "; " .. LABEL_HINT end
    say(fk, line)
    return true
end

local function fieldPass(a, ctx, site, sk, zone, ours, hand)
    local fid = zone.fid
    if type(fid) ~= "string" or hand[fid] then return end
    local where = "beacon " .. sk .. " field " .. tostring(zone.no or fid) .. ": "
    local fk = sk .. "|" .. fid
    local cur = a.Fm.Rule(sk, fid, "crop")
    if not cur then cur = false end
    local mine = ours[fid]
    if mine ~= nil and cur ~= mine then
        ours[fid] = nil
        hand[fid] = true
        say(fk, where .. "crop " .. (cur and ("changed to " .. tostring(cur)) or "cleared")
            .. " by hand, so the field is yours; it won't be touched")
        return
    end
    if mine == nil and cur then
        hand[fid] = true
        say(fk, where .. "you picked " .. tostring(cur) .. ", so the field is yours; it won't be touched")
        return
    end
    if (idle[fk] or 0) > 0 then idle[fk] = idle[fk] - 1; return end
    local withVeg = false
    pcall(function() withVeg = a.Fm.Rule(sk, fid, "vegSeed") == true end)
    if mine == nil then
        local p = pick(a, ctx, site, sk, withVeg, nil)
        if not p then
            idle[fk] = CFG.IDLE_PASSES
            if #cropList(a) == 0 then
                say(fk, where .. "NPC Crew has no crop list yet, left empty")
            else
                say(fk, where .. "no seeds of anything that can be sown this month, left empty")
            end
            return
        end
        setCrop(a, ctx, sk, zone, p, ours, where, fk, "crop set to ")
        return
    end
    -- a field this file picked: keep it while the crop is in season and has seeds
    local inSeason = sowOk(a, mine)
    local have = stock(a, ctx, site, sk, mine, withVeg, false)
    if inSeason and have.reach > 0 then return end
    if inSeason then
        have = stock(a, ctx, site, sk, mine, withVeg, true)
        if have.total > 0 then
            idle[fk] = CFG.IDLE_PASSES
            say(fk, where .. cropName(a, mine) .. ": " .. LABEL_HINT)
            return
        end
    end
    local why = inSeason and " has no seeds left" or " can't be sown this month"
    local g = growing(a, zone, mine)
    if g ~= false then
        idle[fk] = CFG.IDLE_PASSES
        if g then
            say(fk, where .. cropName(a, mine) .. why .. "; waiting for the plants that are growing")
        else
            say(fk, where .. cropName(a, mine) .. why .. "; its plants couldn't be read, left as it is")
        end
        return
    end
    local p = pick(a, ctx, site, sk, withVeg, mine)
    if not p then
        idle[fk] = CFG.IDLE_PASSES
        say(fk, where .. cropName(a, mine) .. why .. " and nothing else sowable has seeds, left as it is")
        return
    end
    setCrop(a, ctx, sk, zone, p, ours, where, fk, cropName(a, mine) .. why .. ", switched to ")
end

local function forget(tbl, live)
    local dead = {}
    for fid in pairs(tbl) do
        if not live[fid] then dead[#dead + 1] = fid end
    end
    for _, fid in ipairs(dead) do tbl[fid] = nil end
end

local function cropsFor(a, ctx, d, site, sk)
    local fields = fieldsOf(a, ctx, site, sk)
    if #fields == 0 then return end
    local ours = d.ours[sk] or {}
    local hand = d.hand[sk] or {}
    d.ours[sk], d.hand[sk] = ours, hand
    local live = {}
    for _, zone in ipairs(fields) do
        if type(zone) == "table" and zone.fid then live[zone.fid] = true end
    end
    forget(ours, live)   -- fields deleted since
    forget(hand, live)
    for _, zone in ipairs(fields) do
        if type(zone) == "table" then
            local ok, err = pcall(fieldPass, a, ctx, site, sk, zone, ours, hand)
            if not ok then say(sk .. "|" .. tostring(zone.fid) .. "|err", "beacon " .. sk .. " field "
                .. tostring(zone.no or zone.fid) .. ": failed: " .. tostring(err)) end
        end
    end
end

-- ---------- produce crate ----------
local function roomOf(a, c, row)
    local free = nil
    if isFn(a.St, "FreeWeight") then pcall(function() free = a.St.FreeWeight(c, nil) end) end
    if type(free) ~= "number" and type(row) == "table" and tonumber(row.cap) and tonumber(row.cap) > 0 then
        free = tonumber(row.cap) - (tonumber(row.used) or 0)
    end
    if type(free) == "number" then return free end
    return nil
end

local function isFood(row)
    if type(row.tags) == "table" then
        for t in pairs(row.tags) do
            if FOOD_TAGS[t] then return true end
        end
        return false
    end
    return row.kind == "fridge" or row.kind == "freezer"
end

local function fieldRects(fields)
    local out = {}
    for _, zone in ipairs(fields) do
        if type(zone) == "table" and type(zone.parts) == "table" then
            for _, p in ipairs(zone.parts) do
                local x1, y1, x2, y2 = tonumber(p.x1), tonumber(p.y1), tonumber(p.x2), tonumber(p.y2)
                if x1 and y1 and x2 and y2 then
                    out[#out + 1] = { x1 = math.min(x1, x2), y1 = math.min(y1, y2), x2 = math.max(x1, x2), y2 = math.max(y1, y2) }
                end
            end
        end
    end
    return out
end

local function distTo(rects, site, x, y)
    if #rects == 0 then
        local dx, dy = x - site.x, y - site.y
        return math.sqrt(dx * dx + dy * dy)
    end
    local best = nil
    for _, r in ipairs(rects) do
        local dx = math.max(r.x1 - x, 0, x - r.x2)
        local dy = math.max(r.y1 - y, 0, y - r.y2)
        local dd = math.sqrt(dx * dx + dy * dy)
        if best == nil or dd < best then best = dd end
    end
    return best
end

-- 79 Crew hands off files the produce crate into the store: then a plain box beats a food box
local function plainFirst()
    local H = EmpireCrewHandsOff
    local on = false
    if isFn(H, "plainDrops") then pcall(function() on = H.plainDrops() == true end) end
    return on
end

-- 79's appliance check: the appliance a container is (a barbecue, stove, oven...), or nil (none without 79)
local function appliance(c)
    local H = EmpireCrewHandsOff
    local w = nil
    if isFn(H, "applianceOf") then pcall(function() w = H.applianceOf(c) end) end
    return type(w) == "string" and w or nil
end

local function plainBox(c)
    local H = EmpireCrewHandsOff
    local yes = true
    if isFn(H, "isPlainBox") then pcall(function() yes = H.isPlainBox(c) == true end) end
    return yes
end

-- with filing on, the only boxes an automatic crate may go on (79's rule: an empty untagged plain box)
local function autoBox(row)
    local H = EmpireCrewHandsOff
    if isFn(H, "autoBoxOk") then
        local yes = false
        pcall(function() yes = H.autoBoxOk(row) == true end)
        return yes
    end
    return row.kind == "general" and (tonumber(row.items) or 0) == 0 and plainBox(row.c)
end

local function noBoxText()
    local H = EmpireCrewHandsOff
    local t = nil
    if isFn(H, "noBoxText") then pcall(function() t = H.noBoxText("produce crate") end) end
    return t or ("No free box for the crew's produce crate within " .. CFG.RANGE .. " tiles of the beacon. Place an empty"
        .. " crate there.")
end

-- a box with another crew job, or one you told the crew to keep out of
local function busy(a, s, claims, key)
    if s.intake == key or s.fishCrate == key or s.dungCrate == key then return true end
    if type(s.intakes) == "table" and s.intakes[key] ~= nil then return true end
    if type(s.orders) == "table" and s.orders[key] ~= nil then return true end
    if type(s.manual) == "table" and s.manual[key] == false then return true end
    local r = claims[key]
    if r ~= nil and r ~= "bin" then return true end
    if isFn(a.St, "ParkedSupply") then
        local parked = false
        pcall(function() parked = a.St.ParkedSupply(key) == true end)
        if parked then return true end
    end
    return false
end

-- the boxes that could be the produce crate, best first: food boxes, then nearest the fields (or the beacon)
local function candidates(a, ctx, site, sk, skip)
    local s = type(site.storage) == "table" and site.storage or {}
    local claims = {}
    if isFn(a.St, "ClaimedBins") then
        pcall(function() claims = a.St.ClaimedBins(site.x, site.y, site.z or 0) or {} end)
    end
    local rects = fieldRects(fieldsOf(a, ctx, site, sk))
    local plainOn = plainFirst()
    local out = {}
    for _, row in ipairs(storageRows(ctx)) do
        local ad, key = nil, nil
        if row.c and row.canTag ~= false and row.kind ~= "compost" and not appliance(row.c) and (not plainOn or autoBox(row)) then
            ad, key = rowKey(a, row)
        end
        if ad and key and key ~= skip and inReach(a, site, ad.x, ad.y) and not busy(a, s, claims, key) then
            local free = roomOf(a, row.c, row)
            if free and free >= CFG.ROOM_KG then
                out[#out + 1] = { key = key, food = isFood(row), dist = distTo(rects, site, ad.x, ad.y),
                                  plain = plainOn,
                                  label = tostring(row.title or "box") .. " at " .. math.floor(ad.x) .. "," .. math.floor(ad.y) }
            end
        end
    end
    table.sort(out, function(p, q)
        if plainOn and p.plain ~= q.plain then return p.plain end
        if not plainOn and p.food ~= q.food then return p.food end
        if p.dist ~= q.dist then return p.dist < q.dist end
        return p.key < q.key
    end)
    return out, #rects > 0
end

local function tiles(dist)
    local t = math.floor(dist + 0.5)
    if t == 1 then return "1 tile" end
    return t .. " tiles"
end

local function resolveKey(a, key)
    if not (isFn(a.St, "ParseKey") and isFn(a.St, "ResolveBin")) then return nil, "unknown" end
    local pk = a.St.ParseKey(key)
    if not pk then return nil, "gone" end
    local c, state = nil, nil
    local ok = pcall(function() c, state = a.St.ResolveBin(pk) end)
    if not ok then return nil, "unknown" end
    return c, state
end

local function cratePass(a, ctx, d, site, sk)
    if d.crateHand[sk] then return end
    local where = "beacon " .. sk .. ": "
    local ck = sk .. "|crate"
    local yk = a.St.YieldCrateOf(site)
    local rec = d.crate[sk]
    if yk ~= nil and rec ~= yk then
        d.crateHand[sk] = true
        d.crate[sk] = nil
        say(ck, where .. "produce crate " .. (rec and "changed" or "set") .. " by hand, so it's yours; it won't be touched")
        return
    end
    local why, on = "none", nil
    if yk == nil and rec ~= nil then
        local _c, state = resolveKey(a, rec)
        if state == "ok" then
            d.crateHand[sk] = true
            d.crate[sk] = nil
            say(ck, where .. "produce crate cleared by hand, so it's yours; no new one will be set")
            return
        end
        if state ~= "gone" then return end   -- its tile isn't loaded: decide when it is
        d.crate[sk] = nil
        why = "gone"
    elseif yk ~= nil then
        local c, state = resolveKey(a, yk)
        if state == "gone" then
            why = "gone"
        elseif c then
            on = appliance(c)
            local free = roomOf(a, c, nil)
            if on then
                why = "appliance"   -- set on a barbecue or the like before appliances were ruled out: it moves
            elseif type(free) == "number" and free < CFG.MOVE_KG then
                if plainFirst() then
                    -- 79 empties it every pass: still full means the store has no room; moving it would only spread
                    say(ck, where .. "produce crate is full; it stays where it is (79 files it into the store)")
                    return
                end
                why = "full"
            elseif plainFirst() and not plainBox(c) then
                why = "plain"   -- 79 files the harvest into the fridge: the crate itself belongs on a plain box
            else
                return
            end
        else
            return   -- not loaded or unreadable: left as it is
        end
    end
    if (idle[ck] or 0) > 0 then idle[ck] = idle[ck] - 1; return end
    local list, hasFields = candidates(a, ctx, site, sk, yk)
    if why == "plain" then
        local keep = {}
        for _, cand in ipairs(list) do if cand.plain then keep[#keep + 1] = cand end end
        list = keep
        if #list == 0 then
            idle[ck] = CFG.IDLE_PASSES
            say(ck, where .. "produce crate stays on a food box: no empty plain Empire box within " .. CFG.RANGE
                .. " tiles of the beacon has " .. CFG.ROOM_KG .. " kg free")
            return
        end
    end
    local last = nil
    for _, cand in ipairs(list) do
        local ok, code = false, nil
        local okc, err = pcall(function() ok, code = a.St.SetYieldCrate(fresh(a, sk, site), cand.key) end)
        if not okc then code = "error " .. tostring(err) end
        if ok == true then
            d.crate[sk] = cand.key
            ctx.changes = ctx.changes + 1
            local lead = "produce crate set to "
            if why == "full" then lead = "produce crate was full, moved to "
            elseif why == "gone" then lead = "produce crate was gone, moved to "
            elseif why == "plain" then lead = "produce crate moved off the food box to "
            elseif why == "appliance" then lead = "produce crate was on a " .. on .. ", moved to " end
            local kindW = cand.food and "food box" or "no food box with room, nearest box"
            if plainFirst() then kindW = "empty plain box, the harvest is filed into the fridge from there" end
            say(ck, where .. lead .. cand.label .. " (" .. kindW
                .. ", " .. tiles(cand.dist) .. " from the " .. (hasFields and "fields" or "beacon") .. ")")
            return
        end
        last = code
    end
    idle[ck] = CFG.IDLE_PASSES
    local lead = "no produce crate yet: "
    if why == "full" then lead = "produce crate is full and " elseif why == "gone" then lead = "produce crate is gone and "
    elseif why == "plain" then lead = "produce crate stays on a food box: "
    elseif why == "appliance" then lead = "produce crate stays on a " .. on .. ": " end
    if #list == 0 and plainFirst() then
        local msg = (why == "gone" and "The produce crate is gone. " or "")
            .. (why == "appliance" and ("The produce crate is on a " .. on .. "; it stays there until a box is free. ") or "")
            .. noBoxText()
        if say(ck, where .. msg) then
            pcall(function()
                HaloTextHelper.addTextWithArrow(ctx.player or getSpecificPlayer(0), msg, "[br/]", false,
                    HaloTextHelper.getColorRed())
            end)
        end
    elseif #list == 0 then
        say(ck, where .. lead .. "no Empire box within " .. CFG.RANGE .. " tiles of the beacon has " .. CFG.ROOM_KG
            .. " kg free (stand in the base so its boxes are loaded)")
    else
        say(ck, where .. lead .. "NPC Crew refused every box (last: " .. tostring(last) .. ")")
    end
end

-- ---------- the pass ----------
-- One pass over your crew bases. Returns the number of changes (crops picked, crates set or moved).
function M.auto()
    if mpClient() then return 0 end
    if not M.isAuto() then return 0 end
    local a, why = api()
    if not a then say("api", "nothing done: " .. why); return 0 end
    local d = store()
    if not d then return 0 end
    local p = nil
    pcall(function() p = getSpecificPlayer(0) end)
    local ctx = { player = p, changes = 0, fields = {}, counts = {}, emp = {}, rows = nil, farmers = nil }
    local sites = mySites(a)
    if #sites == 0 then say("sites", "nothing done: no crew base yet (place a crew beacon)"); return 0 end
    for _, site in ipairs(sites) do
        local sk = a.R.KeyFor(site.x, site.y, site.z or 0)
        local ok, err = pcall(cropsFor, a, ctx, d, site, sk)
        if not ok then say(sk .. "|cerr", "beacon " .. sk .. ": crops failed: " .. tostring(err)) end
        ok, err = pcall(cratePass, a, ctx, d, fresh(a, sk, site), sk)
        if not ok then say(sk .. "|kerr", "beacon " .. sk .. ": produce crate failed: " .. tostring(err)) end
    end
    return ctx.changes
end

function M.setAuto(on)
    on = on and true or false
    local d = store()
    if d then d.auto = on end
    print(TAG .. "automatic mode " .. (on and "on" or "off"))
    if on then
        local ok, err = pcall(M.auto)
        if not ok then print(TAG .. "auto failed: " .. tostring(err)) end
    end
    return on
end

function M.toggleAuto(player)
    local on = M.setAuto(not M.isAuto())
    pcall(function()
        local col = on and HaloTextHelper.getColorGreen() or HaloTextHelper.getColorRed()
        HaloTextHelper.addTextWithArrow(player or getSpecificPlayer(0), on and "Crew farm: auto ON" or "Crew farm: auto OFF",
            "[br/]", false, col)
    end)
    return on
end

function EmpireQoL_CrewAutoFarmToggle(player) return M.toggleAuto(player) end

-- ---------- timer: once after load, then every 10 game minutes. Nothing per frame. ----------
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

if type(Events) == "table" then
    if Events.OnGameStart then
        Events.OnGameStart.Add(function()
            if mpClient() then return end
            wait = CFG.START_DELAY
            Events.OnTick.Add(tick)
        end)
    end
    if Events.EveryTenMinutes then
        Events.EveryTenMinutes.Add(function()
            if wait then return end
            local ok, err = pcall(M.auto)
            if not ok then print(TAG .. "auto failed: " .. tostring(err)) end
        end)
    end
end

print("[EmpireQoL] Crew auto farm loaded: empty crew fields get the in-season crop with the most seeds, every crew base"
    .. " gets a produce crate (nearest Empire food box), every 10 game minutes in single player")
