-- Empire QoL - Crew restock (30 Nov 2026): a crew member working her trade at a crew base gets the materials for her
-- standing order carried from base storage into her ingredient crate, every in-game hour. Built on NPC Crew (Bandits).
-- King: "it looks like theres the can produce tab... but basically they just becomes workshops of work station? but i
--        want to make them more alive no? they already auto consumme things make them useful?"
--
-- WHAT IT DOES (EmpireCrewRestock.fill, called by 63_CrewAutoJobs's hourly pass and its menu click, single player):
--   For one worker on a standing order (her bench, her ingredient crate, standing-order lines), for every line whose
--   output is below its "keep N in stock" target (NPC Crew's own stock count, the one her planner reads), it works out
--   the inputs for up to BATCHES batches (never more batches than the line still needs), takes off what her crate
--   already holds, and carries the rest over from base storage, plus one usable tool per tool she has none of. NPC
--   Crew's own matching decides what fits: the line's input keys and their type lists (a "@meat" or "A;B" key = any of
--   its types), the piece rule of each key (whole / fresh / raw / cooked: no spoiled, no half-eaten pieces where NPC
--   Crew would refuse them), usable non-favourite tools. A "@milk" key (milk from an animal) is skipped.
--   BASE STORAGE = every container inside the crew base area (the Empire base and its yard, 59_CrewAutoBase): the boxes,
--   fridges and freezers Empire's storage list knows, and NPC Crew's labelled crew bins. NEVER taken from: her own crate,
--   any crew member's ingredient crate (current or parked trade), the collection crate, sorter order crates, the dung
--   crate, a bench's own container, boxes the player took out of crew storage, compost bins, stoves and other heat
--   containers, feeding troughs, vehicles, bags, the player's inventory or anything a character carries, favourite items.
--   It stops at once when her crate is full (NPC Crew's room check), and after MAX_MOVES items per worker per pass.
--   Fish and produce crates count as storage (NPC Crew counts them as stock too).
--   Why this is needed: NPC Crew's own supply (the sorter's SupplyNeed) only fetches from labelled crew bins, so a hunter
--   whose steaks sit in the kitchen fridge stands at her bench on "no materials" for ever.
-- TOOLS (1 Dec 2026, EmpireCrewRestock.tools, called by 63's pass and right after 63 gives a base job, single player):
--   King: "the entire empire storage is open for crew for appropriate things" (the forester Charles Davis said he had no
--   axe while axes sat in the Empire boxes). A crew member on a base job whose own search finds no usable tool for it (her
--   hand, her bag, NPC Crew's crew bins and collection crate for that job) gets ONE of each kind the job needs carried from
--   BASE STORAGE (the same read and NEVER list as above) into her bag through NPC Crew's item move, nearest box first:
--   forester: an axe when she has a forest or clearing area, a spade too when she has a planting area (NPC Crew's isAxe /
--   isSpade); fisher: a rod (NPC Crew's rod test: rod tag, usable, rod condition above 0; the broken stub has no rod tag);
--   farmer: only what NPC Crew's farmer status says she waits for ("no bucket", "no cutting tool", "no usable axe",
--   "digging by hand"), by the farmer's own tests. Never a favourite, a broken or worn-out tool, or anything in someone's
--   bag. Not before NPC Crew has matched her bag to its save (its own gate). One console line per tool:
--   "[EmpireCrewTools] Charles Davis: Axe from Crate at 6120,5230". No halo.
--   Rope for the wood yard (82_CrewWoodYard): a forester with logs waiting for her wood yard (her clear area and the
--   base's cleared areas, 82's ropeWant: 2 ropes per 4 logs, at most 16 like NPC Crew's own rope trip) and fewer ropes
--   in her bag than that, with fewer than 2 in NPC Crew's own store, gets them from base storage, nearest box first,
--   while her bag stays under 3/4 full. One line: "[EmpireWoodYard] Charles Davis: 6 ropes from Crate at 6120,5230 for
--   the wood yard (2 ropes tie 4 logs)". None there: 82 notes it once for the crew window.
--
-- DESIGN (references, internal only): haulers bringing ingredients to a bill's stockpile, supply
--   lines feeding a workshop. Ours: no new walking, the hourly pass moves the goods straight into her crate through NPC
--   Crew's own item move (as its sorter's deliveries do), so her planner sees them on its next look.
-- PERFORMANCE: nothing per frame. Only on the hourly pass or a click, and only for workers on a standing order at a
--   base. Since 2 Dec 2026 (King's log: 63's hourly line at 424 ms) the storage of a base is not read here at all:
--   75_CrewWork reads each crew base once a game hour, a slice a tick (EmpireCrewWork.storeOf), and this file indexes
--   that read (its boxes in the crew base's zone; up to 500 item references per type, every item counted; moves told
--   back to 75 with taken). 63's hourly pass waits for that read. Only with no read of the base yet (a click in the
--   first seconds after loading) or without 75 does it read the storage itself, as before: one Empire storage list
--   plus NPC Crew's bin list. Per worker: her plan lines, her crate, the index lookups for what she is short of, at
--   most MAX_MOVES moves.
-- DIFFERENT from the old read: the boxes are 75's (the crew base's zone inside the sorter's sweep), so no GUARD type is
--   taken from a box marked keep, nothing from an Ammo Maker feeder, and a type with more than 500 pieces at the base
--   shows its first 500 to a worker (the count stays whole); a tool type is tried on its first TOOL_TRY pieces.
-- UNVERIFIED in game: that St.MoveItem from a fridge into a crate keeps the item's freshness and counts as hers on
--   the planner's next look; that 75's read of the base from the hourly pass sees the same boxes as the window;
--   St.RoomFor asked with the worker as the character; the whole thing against NPC Crew 3.14.93.1 in a real save.
--   Tools: St.MoveItem from a box into a crew member's bag and the job picking the tool up on its next look; Persistence's
--   Reconciled / RestoreOpen answering as read; Farm.StatusOf still showing the wait reason at the hourly pass ("digging by
--   hand" is a 15 s work step, so it is rarely seen then); BeaconRegistry.Sites() resolving the job's base key.

EmpireCrewRestock = EmpireCrewRestock or {}
local M = EmpireCrewRestock

local CFG = {
    BATCHES   = 3,     -- batches of each short line she gets materials for (never more than the line still needs)
    MAX_MOVES = 40,    -- items moved for one worker in one pass
    TOOL_TRY  = 4,     -- tools from 75's shared read: items of one type tried before the type counts as not that tool
}
M.cfg = CFG

local LOG = "[EmpireQoL] Crew restock: "

-- crate roles (NPC Crew's St.ClaimedBins) she may take from: plain crew bins, the fishers' and the farm's drop crates
local OK_ROLE = { bin = true, fish = true, yield = true }

local function isFn(t, k) return type(t) == "table" and type(t[k]) == "function" end

local function shortName(ft)
    local s = tostring(ft or "?")
    return (s:gsub("^.-%.", ""))
end

-- ---------- NPC Crew ----------
-- every call below has the form NPC Crew itself uses (file:line in BanditsNPC 3.14.93.1)
local function api()
    local B = BanditsNPC
    if type(B) ~= "table" then return nil, "NPC Crew isn't running" end
    local P, St, H, Base, Z = B.Production, B.Storage, B.Haul, B.Base, B.Zones
    if not (isFn(P, "CrateOf") and isFn(P, "Plan") and isFn(P, "GetStationType") and isFn(P, "RecipeByName")
            and isFn(P, "StockOf") and isFn(P, "BatchOf") and isFn(P, "InputMode") and isFn(P, "KeyTypes")
            and isFn(P, "ToolFor") and isFn(St, "PieceOK") and isFn(St, "UsableTool") and isFn(St, "MoveItem")
            and isFn(St, "RoomFor") and isFn(St, "AddressOf") and isFn(St, "BinKey") and isFn(H, "FindSite")
            and isFn(Base, "Zone") and isFn(Z, "Contains")) then
        return nil, "NPC Crew's crate and storage calls aren't available"
    end
    return { B = B, P = P, St = St, H = H, Base = Base, Z = Z }
end

function M.ready() return api() ~= nil end

-- the calls tools() and the base storage read need (no Production: a base-job worker has no standing order)
local function storeApi()
    local B = BanditsNPC
    if type(B) ~= "table" then return nil, "NPC Crew isn't running" end
    local St, Base, Z = B.Storage, B.Base, B.Zones
    if not (isFn(B, "Usable") and isFn(St, "MoveItem") and isFn(St, "RoomFor") and isFn(St, "AddressOf")
            and isFn(St, "BinKey") and isFn(Base, "Zone") and isFn(Z, "Contains")) then
        return nil, "NPC Crew's storage calls aren't available"
    end
    return { B = B, St = St, H = B.Haul, Base = Base, Z = Z }
end

-- a container's crate key ("x:y:z:idx"), as NPC Crew writes it: St.AddressOf + St.BinKey (ForestJob.lua:848-849)
local function keyOf(a, c)
    local ad = nil
    pcall(function() ad = a.St.AddressOf(c) end)
    if type(ad) ~= "table" or ad.x == nil then return nil, nil end
    return a.St.BinKey(ad.x, ad.y, ad.z or 0, ad.idx or 1), ad
end

-- items of a container as a plain list (the loop of St.CountFreshTypeIn, Storage.lua:6017-6024)
local function itemsOf(c)
    local out = {}
    pcall(function()
        local items = c:getItems()
        for i = 0, items:size() - 1 do
            local it = items:get(i)
            if it then out[#out + 1] = it end
        end
    end)
    return out
end

local function favourite(it)
    local yes = false
    pcall(function() yes = it:isFavorite() == true end)   -- Production.lua:3924 (ToolFor's "what is the player's")
    return yes
end

local function fullType(it)
    local ft = nil
    pcall(function() ft = it:getFullType() end)          -- Storage.lua:6023
    return ft
end

-- a container worn or carried by a character, or a bag: never storage (vanilla's own test,
-- ISInventoryPaneContextMenu.lua:3004; NPC Crew walks bags the same way, Storage.lua:582)
local function carried(c)
    local yes = false
    pcall(function()
        local par = c:getParent()
        if par ~= nil and instanceof(par, "IsoGameCharacter") then yes = true; return end
        if c:getContainingItem() ~= nil then yes = true end
    end)
    return yes
end

-- stoves, ovens, campfires (St.IsHeatContainer(c:getType()), Production.lua:6181), compost bins, feeding troughs
local function notStorage(a, c)
    local no = false
    pcall(function()
        local ct = tostring(c:getType() or "")
        if isFn(a.St, "IsHeatContainer") and a.St.IsHeatContainer(ct) then no = true; return end
        if ct:lower():find("compost", 1, true) then no = true; return end
        if isFn(a.St, "IsTroughObject") and a.St.IsTroughObject(c:getParent()) then no = true end   -- WaterServer.lua:391
    end)
    return no
end

-- ---------- a pass ----------
-- One per hourly pass or click: the crew list (for every ingredient crate, also of crew away from base) and the player.
function M.newPass(player, entries)
    local a = api()
    local sa = a or storeApi()
    local rp = { a = a, sa = sa, player = player, crates = {}, bases = {} }
    if not sa then return rp end
    local function mark(k) if type(k) == "string" then rp.crates[k] = true end end
    for i = 1, #(entries or {}) do
        local b = entries[i] and entries[i].brain
        if type(b) == "table" then
            mark(b.prodCrate)
            if type(b.tradeSlots) == "table" then
                for _, s in pairs(b.tradeSlots) do if type(s) == "table" then mark(s.prodCrate) end end
            end
        end
    end
    return rp
end

-- ---------- the base's storage: 75_CrewWork's read, shared (2 Dec 2026) ----------
-- King's log, 2 Dec 2026: this file read the base's storage itself inside 63's hourly pass (the sorter's list, a fresh
-- sweep of the whole base, then up to 6000 items, all in one frame), a second read of the hour after 75's own. Now it
-- uses 75's read of the crew base (one a game hour, a slice per tick, every item counted; 63's hourly pass waits for
-- it): the boxes this file read before (the Empire boxes inside the crew base's zone, the crew's bins), minus the ones
-- it never takes from, and the items 75 keeps a reference for. No read of the base since loading (a click in the first
-- seconds; the hourly pass always waits for one) or no 75: this file's own read, as before, once.
local function sharedStore(rp, site)
    local W = EmpireCrewWork
    if not isFn(W, "storeOf") then return nil end
    local bc = W.storeOf(site)
    if type(bc) ~= "table" or type(bc.list) ~= "table" or type(bc.byType) ~= "table" then return nil end
    local bs = { list = {}, byType = {}, all = {}, tools = {}, reads = 0, shared = true, took = {} }
    bs.bc, bs.reads = bc, tonumber(bc.reads) or 0
    local a = rp.sa or rp.a
    local zone = bc.zone
    if not zone then pcall(function() zone = a.Base.Zone(site) end) end
    if not zone then return bs end
    local data = {}
    if isFn(a.St, "Data") then pcall(function() data = a.St.Data(site) or {} end) end
    local intakes = type(data.intakes) == "table" and data.intakes or {}
    local orders = type(data.orders) == "table" and data.orders or {}
    -- the Empire boxes: those inside the box the sorter's list sweeps (the crew's bins are read wherever they are)
    local box = nil
    local ES = EmpireSortAll
    if type(ES) == "table" and isFn(ES.storage, "sweepBox") then pcall(function() box = ES.storage.sweepBox(rp.player) end) end
    local bins = {}
    if isFn(a.St, "BinsFor") then
        pcall(function()
            for _, x in ipairs(a.St.BinsFor(site) or {}) do
                local k = type(x) == "table" and x.key or x
                if type(k) == "string" then bins[k] = true end
            end
        end)
    end
    local mine = {}   -- 75's source -> this pass's
    for _, s in ipairs(bc.list) do
        local key, x, y, z = s.key, tonumber(s.x), tonumber(s.y), tonumber(s.z) or 0
        if type(key) == "string" and x and y and not rp.crates[key] and data.intake ~= key and intakes[key] == nil
            and orders[key] == nil and data.dungCrate ~= key and not s.dungOnly then
            local inside = false
            pcall(function() inside = a.Z.Contains(zone, x + 0.5, y + 0.5, z) == true end)
            local listed = bins[key] or not box
                or (x >= box[1] and x <= box[2] and y >= box[3] and y <= box[4] and z >= box[5] and z <= box[6])
            if inside and listed then
                local src = { c = s.c, key = key, x = x, y = y, z = z }
                bs.list[#bs.list + 1] = src
                mine[s] = src
            end
        end
    end
    -- a type's items when first asked (only the types her plan is short of are ever built)
    setmetatable(bs.byType, { __index = function(t, ft)
        local e, l = bc.byType[ft], false
        if type(e) == "table" and type(e.refs) == "table" then
            for _, r in ipairs(e.refs) do
                local src = type(r) == "table" and mine[r.s] or nil
                if src and r.it ~= nil then
                    if not l then l = {} end
                    l[#l + 1] = { s = src, it = r.it, ft = ft }
                end
            end
        end
        rawset(t, ft, l)
        return l or nil
    end })
    return bs
end

-- what this pass moved out of 75's read: those types are checked against the boxes again (once a type)
local function tookFrom(bs, ft) if bs.shared and type(ft) == "string" then bs.took[ft] = true end end
local function settleShared(rp)
    local W = EmpireCrewWork
    if not isFn(W, "taken") then return end
    for _, bs in pairs(rp.bases) do
        if bs.shared and bs.bc then
            for ft in pairs(bs.took) do pcall(W.taken, bs.bc, ft) end
            bs.took = {}
        end
    end
end
M.settle = settleShared

-- the base's storage, read once per pass: sources (container, key, position) and an index of their items by type
local function baseStore(rp, site, sk)
    local bs = rp.bases[sk]
    if bs then return bs end
    bs = sharedStore(rp, site)
    if bs then rp.bases[sk] = bs; return bs end
    local a = rp.sa or rp.a
    bs = { list = {}, byType = {}, all = {}, tools = {}, reads = 0 }
    rp.bases[sk] = bs
    local zone = nil
    pcall(function() zone = a.Base.Zone(site) end)                   -- Schedule.lua:1507
    if not zone then return bs end
    local claims, data = {}, {}
    if isFn(a.St, "ClaimedBins") then
        pcall(function() claims = a.St.ClaimedBins(site.x, site.y, site.z or 0) or {} end)   -- Storage.lua:5108
    end
    if isFn(a.St, "Data") then pcall(function() data = a.St.Data(site) or {} end) end       -- Storage.lua:3629
    local manual = type(data.manual) == "table" and data.manual or {}
    local intakes = type(data.intakes) == "table" and data.intakes or {}
    local orders = type(data.orders) == "table" and data.orders or {}
    local seen = {}
    local function add(c, title)
        if not c or carried(c) then return end
        local key, ad = keyOf(a, c)
        if not key or seen[key] then return end
        seen[key] = true
        if rp.crates[key] then return end                           -- a crew member's ingredient crate
        if data.intake == key or intakes[key] ~= nil or orders[key] ~= nil or data.dungCrate == key then return end
        if manual[key] == false then return end                     -- the player took it out of crew storage
        local role = claims[key]
        if role ~= nil and not OK_ROLE[role] then return end         -- collection, orders, dung, a bench's own crate
        local inside = false
        pcall(function() inside = a.Z.Contains(zone, ad.x + 0.5, ad.y + 0.5, ad.z or 0) == true end)   -- Schedule.lua:1710
        if not inside or notStorage(a, c) then return end
        local src = { c = c, key = key, x = ad.x, y = ad.y, z = ad.z or 0, title = type(title) == "string" and title or nil }
        bs.list[#bs.list + 1] = src
        local items = itemsOf(c)
        for i = 1, #items do
            bs.reads = bs.reads + 1
            local it = items[i]
            local ft = fullType(it)
            if ft and not favourite(it) then
                local l = bs.byType[ft]
                if not l then l = {}; bs.byType[ft] = l end
                local e = { s = src, it = it }
                l[#l + 1] = e
                bs.all[#bs.all + 1] = e                                     -- read order (tools: nearest, then first read)
            end
        end
    end
    -- the Empire base's boxes, fridges and freezers (one fresh scan per call, as 67_CrewAutoFarm reads it)
    local ES = EmpireSortAll
    if type(ES) == "table" and isFn(ES.storage, "list") then
        local ok, rows = pcall(ES.storage.list, rp.player)
        if ok and type(rows) == "table" then
            for i = 1, #rows do
                local row = rows[i]
                if type(row) == "table" and row.c and row.kind ~= "compost" then add(row.c, row.title) end
            end
        elseif not ok then
            print(LOG .. "Empire storage list failed: " .. tostring(rows))
        end
    end
    -- NPC Crew's labelled crew bins (St.BinsFor -> { key }, Storage.lua:5652; resolved like CrateOf, Production.lua:2084-2087)
    if isFn(a.St, "BinsFor") and isFn(a.St, "ParseKey") and isFn(a.St, "ResolveBin") then
        local bins = {}
        pcall(function() bins = a.St.BinsFor(site) or {} end)
        for i = 1, #bins do
            local k = type(bins[i]) == "table" and bins[i].key or nil
            if type(k) == "string" and not seen[k] then
                local c = nil
                pcall(function()
                    local pk = a.St.ParseKey(k)
                    if pk then c = a.St.ResolveBin(pk) end
                end)
                add(c)
            end
        end
    end
    return bs
end

-- input keys narrow first (the order NPC Crew allocates in, inputOrder, Production.lua:3608-3616)
local function inputOrder(a, inputs)
    local order, size = {}, {}
    for key in pairs(inputs) do
        order[#order + 1] = key
        local n = 1
        pcall(function() n = #(a.P.KeyTypes(key) or {}) end)
        size[key] = n
    end
    table.sort(order, function(x, y)
        if size[x] ~= size[y] then return size[x] < size[y] end
        return tostring(x) < tostring(y)
    end)
    return order
end

local function typeSet(a, key)
    local set, any = {}, false
    pcall(function()
        for _, t in ipairs(a.P.KeyTypes(key) or {}) do set[t] = true; any = true end   -- Production.lua:6611
    end)
    return any and set or nil
end

-- what her plan is short of: { set (types), mode, n, tool, key }. Crate pieces are counted once across keys.
local function wantsOf(a, z, b, crate, site)
    local P = a.P
    local st = nil
    pcall(function() st = P.GetStationType(b) end)
    if type(st) ~= "string" then return nil, "no trade" end
    local tier = nil
    if isFn(P, "StationTier") then pcall(function() tier = P.StationTier(b) end) end        -- LineIssue, Production.lua:7998
    local body = nil
    if isFn(P, "BodyOf") then pcall(function() body = P.BodyOf(b) end) end                 -- LineIssue, Production.lua:8010
    body = body or z
    local inCrate = itemsOf(crate)
    local claimed = {}
    local function claim(set, mode, n)
        local got = 0
        for i = 1, #inCrate do
            if got >= n then break end
            local it = inCrate[i]
            if not claimed[it] then
                local ft = fullType(it)
                local ok = false
                if ft and set[ft] then pcall(function() ok = a.St.PieceOK(it, mode) == true end) end   -- Storage.lua:6023
                if ok then claimed[it] = true; got = got + 1 end
            end
        end
        return got
    end
    local wants, toolSeen = {}, {}
    local plan = {}
    pcall(function() plan = P.Plan(b) or {} end)
    for li = 1, #plan do
        local e = plan[li]
        local boil = false
        if type(e) == "table" and isFn(P, "IsBoilLine") then pcall(function() boil = P.IsBoilLine(e.name) == true end) end
        local r = nil
        if type(e) == "table" and not boil then pcall(function() r = P.RecipeByName(st, e.name) end) end   -- Production.lua:7144
        -- 1 Dec 2026: a work line (no inputs, 75_CrewWork: paid by her work points) needs nothing from storage
        local takesSome = false
        if type(r) == "table" and type(r.inputs) == "table" then for _ in pairs(r.inputs) do takesSome = true; break end end
        if takesSome and not (tier and (tonumber(r.minTier) or 1) > tier) then
            local have, unsure = 0, true
            pcall(function() have, unsure = P.StockOf(site, r.output, z) end)                -- Production.lua:7178
            local target = tonumber(e.target) or 0
            have = tonumber(have) or 0
            if not unsure and have < target then
                local per = 1
                pcall(function() per = tonumber(P.BatchOf(r, 1)) or 1 end)                   -- Production.lua:7743
                local batches = math.min(CFG.BATCHES, math.ceil((target - have) / math.max(1, per)))
                local order = inputOrder(a, r.inputs)
                for oi = 1, #order do
                    local key = order[oi]
                    local need = (tonumber(r.inputs[key]) or 0) * batches
                    local set = (key ~= P.MILK_KEY and need > 0) and typeSet(a, key) or nil
                    if set then
                        local mode = nil
                        pcall(function() mode = P.InputMode(r, key) end)                     -- Production.lua:7414
                        local short = need - claim(set, mode, need)
                        local each = tonumber(r.inputs[key]) or 0      -- pieces per batch
                        if short > 0 then wants[#wants + 1] = { set = set, mode = mode, n = short, per = each, key = key } end
                    end
                end
                if type(r.tools) == "table" then
                    for ti = 1, #r.tools do
                        local key = r.tools[ti]
                        if not toolSeen[key] then
                            toolSeen[key] = true
                            local has = true
                            pcall(function() has = P.ToolFor(body, crate, key) ~= nil end)    -- Production.lua:7439
                            local set = (not has) and typeSet(a, key) or nil
                            if set then wants[#wants + 1] = { set = set, n = 1, tool = true, key = key } end
                        end
                    end
                end
            end
        end
    end
    return wants
end

local function fits(a, w, it)
    local ok = false
    if w.tool then
        pcall(function() ok = a.St.UsableTool(it) == true end)                                -- Storage.lua:6239
    else
        pcall(function() ok = a.St.PieceOK(it, w.mode) == true end)
    end
    return ok
end

-- One worker. Returns the number of items moved and a short list of them ("6 Steak, 3 Salt"), or 0, nil, why.
-- site = the crew base she stands in (63's baseOf), sk = its key.
function M.fill(rp, z, b, site, sk)
    local a = rp and rp.a
    if not a then return 0, nil, "NPC Crew isn't ready" end
    if not (z and type(b) == "table" and type(b.prodCrate) == "string" and type(site) == "table" and sk) then
        return 0, nil, "no standing order"
    end
    local crate = nil
    pcall(function() crate = a.P.CrateOf(b) end)                                             -- Production.lua:4371
    if not crate then return 0, nil, "the crate isn't loaded" end
    local stockSite = nil
    pcall(function() stockSite = a.H.FindSite(z, 60) end)                                    -- PickNext, Production.lua:7112
    if not stockSite then return 0, nil, "no crew storage nearby" end
    local ok, wants = pcall(wantsOf, a, z, b, crate, stockSite)
    if not ok then return 0, nil, "error " .. tostring(wants) end
    if type(wants) ~= "table" or #wants == 0 then return 0 end
    local bs = baseStore(rp, site, sk)
    if #bs.list == 0 then return 0, nil, "nothing in base storage" end
    local own = keyOf(a, crate) or b.prodCrate
    local cx, cy, cz = nil, nil, 0
    if isFn(a.St, "ParseKey") then
        pcall(function()
            local pk = a.St.ParseKey(b.prodCrate)                                            -- CrateOf, Production.lua:2084
            if pk then cx, cy, cz = pk.x, pk.y, pk.z or 0 end
        end)
    end
    local function dist(s)
        if not cx then return 0 end
        return math.abs(s.x - cx) + math.abs(s.y - cy) + math.abs((s.z or 0) - cz) * 20
    end
    local moved, got, rank, gotOrder, full, moveErr = 0, {}, {}, {}, false, nil
    -- one want's candidates, nearest to her crate first (built when first needed)
    local function cands(w)
        if w.cands then return w.cands end
        local l2 = {}
        for t in pairs(w.set) do
            local l = bs.byType[t]
            if l then for i = 1, #l do if l[i].s.key ~= own then l2[#l2 + 1] = l[i] end end end
        end
        table.sort(l2, function(x, y) return dist(x.s) < dist(y.s) end)
        w.cands, w.ci = l2, 1
        return l2
    end
    -- move up to k pieces for want wi; stops for good when her crate is full
    local function take(wi, k)
        local w = wants[wi]
        local list, done = cands(w), 0
        while done < k and w.ci <= #list and not full and moved < CFG.MAX_MOVES do
            local cnd = list[w.ci]
            w.ci = w.ci + 1
            local it = cnd.it
            local there = false
            if not cnd.used then pcall(function() there = cnd.s.c:contains(it) == true end) end   -- Water.lua:3232
            if there and fits(a, w, it) then
                local room = false
                pcall(function() room = a.St.RoomFor(crate, z, it) == true end)                  -- LivestockField.lua:714
                if not room then
                    full = true
                else
                    local okM, ok2 = pcall(a.St.MoveItem, cnd.s.c, crate, it)                     -- Haul.lua:8020
                    cnd.used = true
                    if okM and ok2 then
                        moved, done, w.n = moved + 1, done + 1, w.n - 1
                        tookFrom(bs, cnd.ft)
                        local nm = shortName(fullType(it))
                        if not got[nm] then got[nm] = 0; rank[nm] = wi * 1000 + #gotOrder; gotOrder[#gotOrder + 1] = nm end
                        got[nm] = got[nm] + 1
                    elseif not okM then
                        moveErr = moveErr or tostring(ok2)
                    end
                end
            end
        end
    end
    -- tools first (one each: without it the line can't run at all), then the inputs batch by batch, so a crate
    -- that fills up holds whole batches rather than all the salt and no steak
    for wi = 1, #wants do if wants[wi].tool then take(wi, 1) end end
    for _ = 1, CFG.BATCHES do
        for wi = 1, #wants do
            local w = wants[wi]
            if not w.tool and w.n > 0 then take(wi, math.min(math.max(1, w.per or 1), w.n)) end
        end
    end
    settleShared(rp)
    table.sort(gotOrder, function(x, y) return rank[x] < rank[y] end)
    if moveErr then print(LOG .. tostring(b.fullname or "?") .. ": move error " .. moveErr) end
    if moved == 0 then return 0, nil, full and "the crate is full" or "nothing needed in base storage" end
    local parts = {}
    for i = 1, #gotOrder do parts[#parts + 1] = got[gotOrder[i]] .. " " .. gotOrder[i] end
    return moved, table.concat(parts, ", ") .. (full and " (crate full)" or "")
end

-- ---------- tools for crew on a base job (1 Dec 2026) ----------
-- King: "the entire empire storage is open for crew for appropriate things". Charles Davis, a forester, stood on "I have
-- no axe" while axes lay in the Empire base's boxes: NPC Crew's forester only looks in the labelled crew bins and the
-- collection crate (ForestJob.lua:794 findInStore). One usable tool of each kind the job needs is carried from base
-- storage (the same read and the same NEVER list as fill) into the worker's bag, only when NPC Crew's own search
-- finds none on the worker or in its own store. Each kind's test is NPC Crew's own (file:line in 3.14.93.1).
local TLOG = "[EmpireCrewTools] "
local RLOG = "[EmpireWoodYard] "
local ROPES_PER_BUNDLE = 2   -- ForestJob.lua ROPES_PER_BUNDLE: 2 ropes tie 4 logs
local ROPE_FULL_AT = 0.75    -- ForestJob.lua FULL_AT: her own rope trip stops at 3/4 of what she can carry (roomForMore)

local function hasTag(it, name)
    local yes = false
    pcall(function() yes = it:hasTag(ItemTag[name]) == true end)
    return yes
end

local function usable(a, it)
    local yes = false
    pcall(function() yes = a.B.Usable(it) == true end)                                   -- BanditsNPC.lua:5991
    return yes
end

-- a bucket in a milk run (Water.lua:419 milkMarked): never taken, as NPC Crew's own bucket grab skips it
local function milkMarked(a, it)
    local yes = false
    pcall(function()
        local WMm, Lv = a.B.WaterMove, a.B.Livestock
        if isFn(WMm, "MilkItemOpen") and WMm.MilkItemOpen(it) then yes = true; return end
        if isFn(Lv, "MilkMarked") and Lv.MilkMarked(it) then yes = true end
    end)
    return yes
end

-- kind -> ok(a) (NPC Crew has the calls the test needs), fits(a, it)
local KINDS = {
    -- the forester's axe and spade (ForestJob.lua:884 isAxe, :903 isSpade)
    axe = { ok = function(a) return true end,
            fits = function(a, it) return usable(a, it) and hasTag(it, "CHOP_TREE") end },
    spade = { ok = function(a) return true end,
              fits = function(a, it) return usable(a, it) and hasTag(it, "DIG_PLOW") end },
    -- the fisher's rod (Fishing.lua:686 rodUsable, the test of RodInStore and FindRod): a rod tag (the broken stub has
    -- none, Fishing.lua:287 IsRod), usable, rod condition above 0
    rod = { ok = function(a) return isFn(a.B.Fishing, "IsRod") and isFn(a.B.Fishing, "RodCondition") end,
            fits = function(a, it)
                local Fi, yes = a.B.Fishing, false
                pcall(function() yes = Fi.IsRod(it) == true and usable(a, it) and (tonumber(Fi.RodCondition(it)) or 0) > 0 end)
                return yes
            end },
    -- the farmer's bucket or watering can (FarmJob.lua fetchStep: W.FindCarrierSource with JobKit.storeCarrierOk, then
    -- W.FetchCarriers, Water.lua: IsCarrier :491, not milkMarked :419; empty or pure tainted water, LivestockJob.lua:893)
    bucket = { ok = function(a)
                   local Lv = a.B.Livestock
                   return isFn(a.B.Water, "IsCarrier") and type(Lv) == "table" and isFn(Lv.JobKit, "storeCarrierOk")
               end,
               fits = function(a, it)
                   local yes = false
                   pcall(function()
                       yes = a.B.Water.IsCarrier(it) == true and not milkMarked(a, it)
                             and a.B.Livestock.JobKit.storeCarrierOk(it) == true and usable(a, it)
                   end)
                   return yes
               end },
    -- the farmer's digging, cutting and felling tools (Farm.lua:4744 IsDigTool, :5117 IsCutTool, :5371 FellToolOk)
    dig = { ok = function(a) return isFn(a.B.Farm, "IsDigTool") end,
            fits = function(a, it)
                local yes = false
                pcall(function() yes = a.B.Farm.IsDigTool(it) == true and usable(a, it) end)
                return yes
            end },
    cut = { ok = function(a) return isFn(a.B.Farm, "IsCutTool") end,
            fits = function(a, it)
                local yes = false
                pcall(function() yes = a.B.Farm.IsCutTool(it) == true and usable(a, it) end)
                return yes
            end },
    fellaxe = { ok = function(a) return isFn(a.B.Farm, "FellToolOk") end,
                fits = function(a, it)
                    local yes = false
                    pcall(function() yes = a.B.Farm.FellToolOk(it) == true end)
                    return yes
                end },
    -- the forester's rope for tying logs (ForestJob.lua:1380 isRope = BanditsNPC.IsRope, BanditsNPC.lua:4219: Rope or
    -- Sheet Rope); asked for by 82_CrewWoodYard, several at once (ropesInto)
    rope = { ok = function(a) return isFn(a.B, "IsRope") end,
             fits = function(a, it)
                 local yes = false
                 pcall(function() yes = a.B.IsRope(it) == true end)
                 return yes
             end },
}
M.TOOL_KINDS = KINDS

-- a top-level item of the worker's bag that passes the test (ForestJob.lua:1384 countIn, Fishing.lua:1388 FindRod)
local function bagHas(a, z, fits)
    local inv = nil
    pcall(function() inv = z:getInventory() end)
    if not inv then return false end
    local items = itemsOf(inv)
    for i = 1, #items do if fits(a, items[i]) then return true end end
    return false
end

-- what the forester counts as "has one" (ForestJob.lua:931 useTool): the hand, the melee slot on the brain (a type string,
-- probed at the brain's condition, :960-975), the bag
local function holds(a, z, b, fits)
    local held = nil
    pcall(function() held = z:getPrimaryHandItem() end)
    if held and fits(a, held) then return true end
    local cur = type(b.weapons) == "table" and b.weapons.melee or nil
    if type(cur) == "string" and cur ~= "" and cur ~= "Base.BareHands" then
        local probe = nil
        pcall(function() probe = BanditCompatibility.InstanceItem(cur) end)
        if probe then
            pcall(function()
                local c = type(b.npcMeleeState) == "table" and b.npcMeleeState.c or nil
                if c ~= nil then probe:setCondition(c) end
            end)
            if fits(a, probe) then return true end
        end
    end
    return bagHas(a, z, fits)
end

-- the forester's own store (ForestJob.lua:794 findInStore): the crew bins of Base.SiteFor(her) and the collection crate;
-- how many items there pass the test, counted up to cap
local function forestStoreCount(a, z, fits, cap)
    local St, Base = a.St, a.B.Base
    if not (isFn(Base, "SiteFor") and isFn(St, "BinsFor") and isFn(St, "ResolveBin")) then return 0 end
    local site = nil
    pcall(function() site = Base.SiteFor(z) end)
    if type(site) ~= "table" then return 0 end
    local keys = {}
    pcall(function()
        for _, k in ipairs(St.BinsFor(site) or {}) do keys[#keys + 1] = k end
        local d = isFn(St, "Data") and St.Data(site) or nil
        if type(d) == "table" and type(d.intake) == "string" then keys[#keys + 1] = d.intake end
    end)
    local n = 0
    for i = 1, #keys do
        local c = nil
        pcall(function()
            local k = keys[i]
            if type(k) == "table" and k.x == nil then k = k.key end
            if type(k) == "string" then k = isFn(St, "ParseKey") and St.ParseKey(k) or nil end
            if k then c = St.ResolveBin(k) end
        end)
        if c then
            local items = itemsOf(c)
            for j = 1, #items do
                if fits(a, items[j]) then
                    n = n + 1
                    if n >= cap then return n end
                end
            end
        end
    end
    return n
end
local function forestStoreHas(a, z, fits) return forestStoreCount(a, z, fits, 1) >= 1 end

-- the top-level items of her bag that pass the test
local function bagCount(a, z, fits)
    local inv = nil
    pcall(function() inv = z:getInventory() end)
    if not inv then return 0 end
    local n, items = 0, itemsOf(inv)
    for i = 1, #items do if fits(a, items[i]) then n = n + 1 end end
    return n
end

-- for 82_CrewWoodYard: the rope NPC Crew's own store holds for this forester (at most 2 counted: one bundle's worth)
function M.forestRopes(z)
    local a = api() or storeApi()
    if not (a and KINDS.rope.ok(a)) then return 0 end
    local ok, n = pcall(forestStoreCount, a, z, KINDS.rope.fits, 2)
    return ok and (tonumber(n) or 0) or 0
end

-- one NPC Crew call that answers "has one" or "its store has one"; nil when the call is missing
local function asks(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, r = pcall(fn, ...)
    return ok and r ~= nil and r ~= false
end

-- the farmer's status (Farm.lua:2522 StatusOf; "in the bag or the base storage" is NPC Crew's own wording) -> the kind
-- she waits for and her own bag search (Water.lua:754 Carriers, Farm.lua:4759 DigToolIn, :5133 CutToolIn, :5417 FellToolIn)
local FARM_WAIT = { nocan = "bucket", handdig = "dig", nocuttool = "cut", nofelltool = "fellaxe" }

-- the kinds this worker needs now, each { kind, has = she has one, store = NPC Crew's own store has one }
local function needsOf(a, z, b, prog)
    local out = {}
    if prog == "NPCForest" then
        -- the axe for felling (step 3) and the clear-fell; the spade only for planting (step 4, ForestJob.lua:4977). With
        -- no area she is never asked for either ("nozone" before "noaxe", ForestJob.lua:3617).
        local F = a.B.Forestry
        local plant, clear = nil, nil
        if isFn(F, "Zone") then pcall(function() plant = F.Zone(b) end) end                 -- Forestry.lua:1327
        if isFn(F, "ClearZone") then pcall(function() clear = F.ClearZone(b) end) end       -- Forestry.lua:820
        local want = {}
        if plant or clear then want[#want + 1] = "axe" end
        if plant then want[#want + 1] = "spade" end
        for i = 1, #want do
            local fits = KINDS[want[i]].fits
            out[#out + 1] = { kind = want[i], has = holds(a, z, b, fits), store = forestStoreHas(a, z, fits) }
        end
        -- rope for the wood yard (82_CrewWoodYard.ropeWant: 2 per 4 logs waiting, at most 16): topped up to that while
        -- her bag holds fewer and NPC Crew's own store can't tie a bundle (her own rope trip reads it, findInStore :794)
        local WY = EmpireWoodYard
        if isFn(WY, "ropeWant") and KINDS.rope.ok(a) then
            local wantN = 0
            pcall(function() wantN = tonumber(WY.ropeWant(z, b)) or 0 end)
            if wantN > 0 then
                local fits = KINDS.rope.fits
                local bagN = bagCount(a, z, fits)
                local storeN = (bagN < wantN) and forestStoreCount(a, z, fits, ROPES_PER_BUNDLE) or 0
                out[#out + 1] = { kind = "rope", n = wantN - bagN, has = bagN >= wantN,
                                  store = storeN >= ROPES_PER_BUNDLE }
            end
        end
    elseif prog == "NPCFish" then
        -- Programs.lua:6588: FindRod (her bag), else RodInStore (fish crate, crew bins, collection crates)
        local Fi = a.B.Fishing
        local has = asks(Fi and Fi.FindRod, z)
        if has == nil then has = bagHas(a, z, KINDS.rod.fits) end
        out[#out + 1] = { kind = "rod", has = has, store = asks(Fi and Fi.RodInStore, z) == true }
    elseif prog == "NPCFarm" then
        local Fm, W = a.B.Farm, a.B.Water
        if not isFn(Fm, "StatusOf") then return out end
        local key = nil
        pcall(function() key = Fm.StatusOf(b) end)
        local kind = FARM_WAIT[key or ""]
        if not kind then return out end
        local uid = b.npcUid or b.id
        local has = nil
        if kind == "bucket" and isFn(W, "Carriers") then
            pcall(function() has = #(W.Carriers(z) or {}) > 0 end)
        elseif kind == "dig" then has = asks(Fm.DigToolIn, z, uid)
        elseif kind == "cut" then has = asks(Fm.CutToolIn, z, uid)
        elseif kind == "fellaxe" then has = asks(Fm.FellToolIn, z, uid) end
        if has == nil then has = bagHas(a, z, KINDS[kind].fits) end
        out[#out + 1] = { kind = kind, has = has, store = false }
    end
    return out
end

-- NPC Crew's bag gate (Programs.lua:5550 bagReconciled): nothing goes into a bag before Persistence has matched it to
-- the saved manifest, else the next snapshot replaces the manifest and items are lost
local function bagReady(a, z, b)
    local Pp = a.B.Persistence
    if not (isFn(Pp, "Reconciled") and isFn(Pp, "RestoreOpen")) then return true end
    if type(b.npcUid) ~= "string" or b.npcUid == "" then return true end
    local ok = false
    pcall(function() ok = Pp.Reconciled(z) and not Pp.RestoreOpen(b.npcUid) end)
    return ok == true
end

-- room in her bag the way the forester's fetch asks it (ForestJob.lua:2998 fetchInto): St.RoomFor, or what she carries
-- plus the item within Haul.MaxCarry (else the bag's max weight, :2095)
local function bagRoom(a, z, inv, it)
    local room = false
    pcall(function() room = a.St.RoomFor(inv, z, it) == true end)
    if room then return true end
    local cw, w, mw = 0, 0, 0
    pcall(function() cw = tonumber(inv:getCapacityWeight()) or 0 end)
    pcall(function() w = tonumber(it:getUnequippedWeight()) or 0 end)
    if isFn(a.H, "MaxCarry") then pcall(function() mw = tonumber(a.H.MaxCarry(z)) or 0 end) end
    if mw <= 0 then pcall(function() mw = tonumber(inv:getMaxWeight()) or 0 end) end
    return mw > 0 and (cw + w) <= mw
end

local function label(it)
    local s = nil
    pcall(function() s = it:getDisplayName() end)
    if type(s) ~= "string" or s == "" then s = shortName(fullType(it)) end
    return s
end

local function placeOf(src)
    local t = src.title
    if type(t) ~= "string" or t == "" then
        pcall(function() t = tostring(src.c:getType() or "") end)
        if type(t) ~= "string" or t == "" then t = "storage" end
        t = t:sub(1, 1):upper() .. t:sub(2)
    end
    return t .. " at " .. tostring(src.x) .. "," .. tostring(src.y)
end

-- room for one more rope: the tool room check, and her bag under NPC Crew's 3/4 mark (as its own rope trip, :5199)
local function ropeRoom(a, z, inv, it)
    if not bagRoom(a, z, inv, it) then return false end
    local cw, w, mw = 0, 0, 0
    pcall(function() cw = tonumber(inv:getCapacityWeight()) or 0 end)
    pcall(function() w = tonumber(it:getUnequippedWeight()) or 0 end)
    if isFn(a.H, "MaxCarry") then pcall(function() mw = tonumber(a.H.MaxCarry(z)) or 0 end) end
    if mw <= 0 then pcall(function() mw = tonumber(inv:getMaxWeight()) or 0 end) end
    if mw <= 0 then return true end
    return (cw + w) <= mw * ROPE_FULL_AT
end

-- the items of base storage that fit a tool kind ({ e, i }, in read order), once per pass. 75's shared read: the
-- types in name order, each tried on its first TOOL_TRY items (a type none of those fit is not that tool), so a base of
-- 20000 items costs a few thousand looks, not 20000 per kind
local function fitting(a, bs, kind)
    local list = bs.tools[kind]
    if list then return list end
    list = {}
    local fits = KINDS[kind].fits
    if bs.shared then
        local types = {}
        for ft in pairs(bs.bc and bs.bc.byType or {}) do types[#types + 1] = ft end
        table.sort(types)
        local i = 0
        for _, ft in ipairs(types) do
            local l = bs.byType[ft] or {}
            local any = false
            for j = 1, #l do
                if not any and j > CFG.TOOL_TRY then break end
                i = i + 1
                if fits(a, l[j].it) then list[#list + 1] = { e = l[j], i = i }; any = true end
            end
        end
    else
        for i = 1, #bs.all do
            local e = bs.all[i]
            if fits(a, e.it) then list[#list + 1] = { e = e, i = i } end
        end
    end
    bs.tools[kind] = list
    return list
end

-- up to `want` ropes from base storage into her bag, nearest box first (the tools' read and NEVER list); a rope already
-- taken this pass (by another forester of the base) is not taken again. -> moved, places, why none
local function ropesInto(a, z, inv, bs, want)
    local list = fitting(a, bs, "rope")
    local zx, zy, zz = 0, 0, 0
    pcall(function() zx, zy, zz = z:getX(), z:getY(), z:getZ() or 0 end)
    local order = {}
    for i = 1, #list do order[i] = list[i] end
    local function far(c) local s = c.e.s; return math.abs(s.x - zx) + math.abs(s.y - zy) + math.abs((s.z or 0) - zz) * 20 end
    table.sort(order, function(p, q) local fp, fq = far(p), far(q); return fp < fq or (fp == fq and p.i < q.i) end)
    local n, places, seen, why = 0, {}, {}, "no rope in Empire storage"
    for i = 1, #order do
        if n >= want then break end
        local e = order[i].e
        local there = false
        if not e.used then pcall(function() there = e.s.c:contains(e.it) == true end) end
        if there then
            if not ropeRoom(a, z, inv, e.it) then why = "no room for rope in the bag"; break end
            local okM, ok2 = pcall(a.St.MoveItem, e.s.c, inv, e.it)                          -- Storage.lua:557
            e.used = true
            if okM and ok2 then
                n = n + 1
                tookFrom(bs, e.ft)
                local p = placeOf(e.s)
                if not seen[p] then seen[p] = true; places[#places + 1] = p end
            elseif not okM then
                print(RLOG .. "rope move error " .. tostring(ok2))
            end
        end
    end
    return n, places, why
end

-- One crew member on a base job (prog = her NPC Crew program: NPCForest, NPCFish or NPCFarm) at the crew base site / sk
-- (the base of her job). For each kind she needs and has none of, with none in NPC Crew's own store either, the nearest
-- usable one in base storage goes into her bag through NPC Crew's item move. One console line per tool.
-- Returns the number moved and what ("Axe, Shovel"), or 0, nil, why.
function M.tools(rp, z, b, prog, site, sk)
    local mp = false
    pcall(function() mp = isClient() == true end)
    if mp then return 0, nil, "single player only" end
    local a = rp and rp.sa
    if not (a and isFn(a.B, "Usable")) then return 0, nil, "NPC Crew isn't ready" end
    if not (z and type(b) == "table" and type(site) == "table" and sk) then return 0, nil, "no crew base" end
    local ok, needs = pcall(needsOf, a, z, b, prog)
    if not ok then return 0, nil, "error " .. tostring(needs) end
    local want, ropeN = {}, 0
    for i = 1, #needs do
        local n = needs[i]
        if not n.has and not n.store and KINDS[n.kind].ok(a) then want[#want + 1] = n.kind end
    end
    for i = #want, 1, -1 do                                   -- rope goes several at once, after the tools (ropesInto)
        if want[i] == "rope" then
            table.remove(want, i)
            for j = 1, #needs do if needs[j].kind == "rope" then ropeN = tonumber(needs[j].n) or 0 end end
        end
    end
    if #want == 0 and ropeN <= 0 then return 0 end
    if not bagReady(a, z, b) then return 0, nil, "the bag isn't matched to its save yet" end
    local inv = nil
    pcall(function() inv = z:getInventory() end)
    if not inv then return 0, nil, "no bag" end
    local bs = baseStore(rp, site, sk)
    local zx, zy, zz = 0, 0, 0
    pcall(function() zx, zy, zz = z:getX(), z:getY(), z:getZ() or 0 end)
    local name = tostring(b.fullname or "?")
    local moved, got, why = 0, {}, "none in base storage"
    for wi = 1, #want do
        local kind = want[wi]
        -- this base's candidates for the kind, read once per pass, nearest to her first (then in read order)
        local list = fitting(a, bs, kind)
        local order = {}
        for i = 1, #list do order[i] = list[i] end
        local function d(c) local s = c.e.s; return math.abs(s.x - zx) + math.abs(s.y - zy) + math.abs((s.z or 0) - zz) * 20 end
        table.sort(order, function(p, q) local dp, dq = d(p), d(q); if dp ~= dq then return dp < dq end return p.i < q.i end)
        for i = 1, #order do
            local e = order[i].e
            local there = false
            if not e.used then pcall(function() there = e.s.c:contains(e.it) == true end) end   -- still in that box, not taken
            if there and KINDS[kind].fits(a, e.it) then
                if not bagRoom(a, z, inv, e.it) then
                    why = "the bag is full"
                else
                    local okM, ok2 = pcall(a.St.MoveItem, e.s.c, inv, e.it)                    -- Storage.lua:557
                    e.used = true
                    if okM and ok2 then
                        moved = moved + 1
                        tookFrom(bs, e.ft)
                        got[#got + 1] = label(e.it)
                        print(TLOG .. name .. ": " .. label(e.it) .. " from " .. placeOf(e.s))
                        break
                    elseif not okM then
                        print(TLOG .. name .. ": move error " .. tostring(ok2))
                    end
                end
            end
        end
    end
    if ropeN > 0 then
        local k, places, rwhy = ropesInto(a, z, inv, bs, ropeN)
        if k > 0 then
            moved = moved + k
            got[#got + 1] = k .. ((k == 1) and " rope" or " ropes")
            print(RLOG .. name .. ": " .. k .. ((k == 1) and " rope" or " ropes") .. " from " .. table.concat(places, " and ")
                .. " for the wood yard (2 ropes tie 4 logs)")
        else
            why = rwhy
        end
        local WY = EmpireWoodYard
        if isFn(WY, "ropeResult") then pcall(WY.ropeResult, sk, b, k, rwhy) end
    end
    settleShared(rp)
    if moved == 0 then return 0, nil, why end
    return moved, table.concat(got, ", ")
end

print("[EmpireQoL] Crew restock loaded: workers on a standing order get their materials from base storage every hour")
