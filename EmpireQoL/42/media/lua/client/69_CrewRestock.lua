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
--
-- DESIGN (references, internal only): RimWorld's haulers bringing ingredients to a bill's stockpile, Fallout 4 supply
--   lines feeding a workshop. Ours: no new walking, the hourly pass moves the goods straight into her crate through NPC
--   Crew's own item move (as its sorter's deliveries do), so her planner sees them on its next look.
-- PERFORMANCE: nothing per frame. Only on the hourly pass or a click, and only for workers on a standing order at a
--   base. The storage of a base is read at most once per pass and only when some worker there is short of something:
--   one Empire storage list plus NPC Crew's bin list, one index of their items by type. Per worker: her plan lines, her
--   crate, the index lookups for what she is short of, at most MAX_MOVES moves.
-- UNVERIFIED in game: that St.MoveItem from a fridge into a crate keeps the item's freshness and counts as hers on
--   the planner's next look; that EmpireSortAll.storage.list from the hourly pass sees the same boxes as the window;
--   St.RoomFor asked with the worker as the character; the whole thing against NPC Crew 3.14.93.1 in a real save.

EmpireCrewRestock = EmpireCrewRestock or {}
local M = EmpireCrewRestock

local CFG = {
    BATCHES   = 3,     -- batches of each short line she gets materials for (never more than the line still needs)
    MAX_MOVES = 40,    -- items moved for one worker in one pass
    MAX_ITEMS = 6000,  -- items read from one base's storage in one pass (the index stops there)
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
    local rp = { a = a, player = player, crates = {}, bases = {} }
    if not a then return rp end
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

-- the base's storage, read once per pass: sources (container, key, position) and an index of their items by type
local function baseStore(rp, site, sk)
    local bs = rp.bases[sk]
    if bs then return bs end
    local a = rp.a
    bs = { list = {}, byType = {}, reads = 0 }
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
    local function add(c)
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
        local src = { c = c, key = key, x = ad.x, y = ad.y, z = ad.z or 0 }
        bs.list[#bs.list + 1] = src
        local items = itemsOf(c)
        for i = 1, #items do
            if bs.reads >= CFG.MAX_ITEMS then return end
            bs.reads = bs.reads + 1
            local it = items[i]
            local ft = fullType(it)
            if ft and not favourite(it) then
                local l = bs.byType[ft]
                if not l then l = {}; bs.byType[ft] = l end
                l[#l + 1] = { s = src, it = it }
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
                if type(row) == "table" and row.c and row.kind ~= "compost" then add(row.c) end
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
    if bs.reads >= CFG.MAX_ITEMS then
        print(LOG .. "base storage holds more than " .. CFG.MAX_ITEMS .. " items, the rest not looked at this hour")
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
    if not crate then return 0, nil, "her crate isn't loaded" end
    local stockSite = nil
    pcall(function() stockSite = a.H.FindSite(z, 60) end)                                    -- PickNext, Production.lua:7112
    if not stockSite then return 0, nil, "no crew storage near her" end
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
    table.sort(gotOrder, function(x, y) return rank[x] < rank[y] end)
    if moveErr then print(LOG .. tostring(b.fullname or "?") .. ": move error " .. moveErr) end
    if moved == 0 then return 0, nil, full and "her crate is full" or "nothing she needs in base storage" end
    local parts = {}
    for i = 1, #gotOrder do parts[#parts + 1] = got[gotOrder[i]] .. " " .. gotOrder[i] end
    return moved, table.concat(parts, ", ") .. (full and " (crate full)" or "")
end

print("[EmpireQoL] Crew restock loaded: workers on a standing order get their materials from base storage every hour")
