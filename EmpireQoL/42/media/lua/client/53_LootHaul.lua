-- Empire QoL - Loot haul (30 Nov 2026)
-- King: looting containers one by one is his worst remaining chore.
--
-- Two instant moves, no per-item timed actions:
--   1. HAUL THIS BUILDING: away from your base, with your truck parked within HAUL_REACH tiles, take every worthwhile item
--      out of the containers of the building you stand in (every loaded floor of it; outside, containers within OUT_RANGE
--      tiles) into the truck's cargo, value first (guns/ammo/mags/parts, meds/food, tools/melee, the rest). Back home the
--      existing truck unload (EmpireSortAll.transferVehicle) files it.  Right-click world menu row + EmpireQoL_HaulBuilding.
--   2. MOVE THE LOAD: everything in one vehicle's cargo into the other vehicle's, until it is full.  Right-click a vehicle:
--      "Empire: Move the load into the <other>" + EmpireQoL_MoveVehicleLoad(player, from, to).
--
-- DESIGN (references, internal only): Project Zomboid's own "Loot All / Transfer All" buttons (one click, whole box), the
--   Diablo-style "stash to chest" button and Stardew's "Add to existing stacks" (value-first, say what did not fit).
--   Ours is the same one click, but across a whole building and into a vehicle.
-- Same capacity rule as vanilla's ISTransferAction: ItemContainer:hasRoomFor(player, item) (weight) plus isItemAllowed.
-- Cargo = every vehicle part with an item container except the glove box, gas tank, engine, battery and the SEATS. Trunk /
--   truck bed fill first, other cargo boxes (a toolbox) next. Seats are never filled (30 Nov 2026: a seat holding more
--   than a quarter of its capacity cannot be sat in, so a full haul locked King out of his truck); moving a load OUT of a
--   vehicle does empty its seats. After the moves each touched part gets setContainerContentAmount(getCapacityWeight())
--   like vanilla's transfer does, so the vehicle's weight follows.
-- Skipped: Clothing/Accessory/Appearance/Junk display categories, bags (InventoryContainer), rotten food, furniture and
--   items the auto-chores hold, corpses (they are not object containers), containers EmpireSortConfig excludes, anything in
--   a container the player wears or holds. Moving a vehicle's load moves everything (the glove box stays).
--
-- PERFORMANCE: nothing runs per frame or per tick. The right-click rows cost one pass over the vehicle set (a few dozen
--   objects) and no container scan; the scan runs only when the row or the function is called.
-- TRAILERS (30 Nov 2026): the haul fills the whole convoy (the trailer the truck pulls, or the truck pulling the trailer
--   you stand by): every trunk and bed first, truck then trailer, never a seat. getVehicleTowing / getVehicleTowedBy.
-- UNVERIFIED in game: BuildingDef bounds cover all rooms of an L-shaped building (squares are also checked against the
--   building itself); vehicle part ids differ on modded vehicles (anything unknown that holds items counts as a seat).

local TAG = "[EmpireLootHaul] "
local HAUL_REACH = 12   -- tiles: the vehicle must be this close to the player
local OUT_RANGE  = 8    -- tiles: outside a building, containers this close are hauled
local MAX_ITEMS  = 600  -- safety cap per click

local SKIP_DISP = { Clothing = true, Accessory = true, Appearance = true, Junk = true }
local NO_CARGO  = { "gastank", "engine", "battery", "glovebox" }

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

local function dist(ax, ay, bx, by)
    local dx, dy = ax - bx, ay - by
    return math.sqrt(dx * dx + dy * dy)
end

local function eachVehicle(fn)
    local set = nil
    pcall(function() set = getCell():getVehicles() end)
    if not set then return end
    -- IsoCell.getVehicles() is a java.util.Set in 42.22 (iterator, no get(i))
    local ok = pcall(function()
        local it = set:iterator()
        while it:hasNext() do fn(it:next()) end
    end)
    if not ok then
        pcall(function() for i = 1, set:size() do fn(set:get(i - 1)) end end)
    end
end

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

-- ---------- vehicles ----------

-- Your vehicle (the last one you drove, remembered by 18_Waypoints) within `reach`, else the nearest one. The one you
-- sit in always wins.
local function haulVehicle(player, reach)
    reach = reach or HAUL_REACH
    local v = nil
    pcall(function() v = player:getVehicle() end)
    if v then return v end
    local px, py = player:getX(), player:getY()
    local mine = nil
    pcall(function() mine = ModData.getOrCreate("EmpireWaypoints").mine end)
    local best, bd = nil, reach
    local nearest, nd = nil, reach
    eachVehicle(function(c)
        local d = dist(c:getX(), c:getY(), px, py)
        if mine and vehId(c) == mine and d <= reach then best, bd = c, d end
        if d <= nd then nearest, nd = c, d end
    end)
    return best or nearest
end

-- The other vehicle within reach of `veh` (and of the player): the nearest one that is not `veh`.
local function otherVehicle(player, veh)
    local px, py = player:getX(), player:getY()
    local vx, vy = veh:getX(), veh:getY()
    local best, bd = nil, HAUL_REACH
    eachVehicle(function(c)
        if c ~= veh then
            local d = dist(c:getX(), c:getY(), vx, vy)
            if d <= bd and dist(c:getX(), c:getY(), px, py) <= HAUL_REACH + 6 then best, bd = c, d end
        end
    end)
    return best
end

-- Two vehicles beside the player: the first is the one he sits in / drove last / is nearest, the second the nearest other.
local function vehiclesBeside(player)
    local a = haulVehicle(player, HAUL_REACH)
    if not a then return nil, nil end
    return a, otherVehicle(player, a)
end

-- The part ids of a vehicle's seats: the game's own seat containers (getPartForSeatContainer for every seat), plus any
-- part id with "seat" in it (modded vehicles).
-- (30 Nov 2026, King: "so it made the seats full now i can't even get in the truck". The game treats a seat holding
-- more than a quarter of its capacity as taken (BaseVehicle.isSeatOccupied -> isSeatHoldingItems: contents x 4 >
-- capacity), so nobody can sit there, the driver's seat included.)
local function seatIds(veh)
    local set = {}
    pcall(function()
        local n = veh:getMaxPassengers() or 0
        for s = 0, n - 1 do
            local p = veh:getPartForSeatContainer(s)
            if p then set[string.lower(tostring(p:getId() or ""))] = true end
        end
    end)
    return set
end

-- Cargo containers of a vehicle, trunk and truck bed first: { {part=, cont=, prio=, seat=} ... }. Seats only with
-- withSeats (a load being moved OUT of the vehicle); nothing is ever put into a seat.
local function cargoParts(veh, withSeats)
    local out = {}
    if not veh then return out end
    local seats = seatIds(veh)
    pcall(function()
        local n = veh:getPartCount() or 0
        for i = 0, n - 1 do
            local part = veh:getPartByIndex(i)
            local c = nil
            if part then c = part:getItemContainer() end
            if c then
                local id = string.lower(tostring(part:getId() or ""))
                local skip = false
                for _, bad in ipairs(NO_CARGO) do if id:find(bad, 1, true) then skip = true end end
                local isSeat = seats[id] == true or id:find("seat", 1, true) ~= nil
                if not skip and (withSeats or not isSeat) then
                    local prio = (id:find("trunk", 1, true) or id:find("truckbed", 1, true)) and 1 or (isSeat and 3 or 2)
                    out[#out + 1] = { part = part, cont = c, prio = prio, idx = i, seat = isSeat }
                end
            end
        end
    end)
    table.sort(out, function(a, b)
        if a.prio ~= b.prio then return a.prio < b.prio end
        return a.idx < b.idx
    end)
    return out
end

-- ---------- items ----------

local function wanted(it)
    local keep = true
    pcall(function()
        if instanceof(it, "InventoryContainer") then keep = false; return end
        if instanceof(it, "Clothing") then keep = false; return end
        local disp = it:getDisplayCategory()
        if disp and SKIP_DISP[disp] then keep = false; return end
        if instanceof(it, "Food") and it:isRotten() then keep = false; return end
        if EmpireAutoChores then
            if EmpireAutoChores.isFurniture and EmpireAutoChores.isFurniture(it) then keep = false; return end
            if EmpireAutoChores.isHeld and EmpireAutoChores.isHeld(it) then keep = false; return end
        end
    end)
    return keep
end

-- lower = first (same tiers as 12_Vacuum)
local function tierOf(it)
    local t = 99
    pcall(function()
        local disp = it:getDisplayCategory() or ""
        local typ  = it:getType() or ""
        if instanceof(it, "Ammo") or disp == "Ammo" then t = 1; return end
        if typ:find("Magazine") or typ:find("Clip") then t = 1; return end
        if instanceof(it, "WeaponPart") then t = 1; return end
        if instanceof(it, "HandWeapon") and it:isRanged() then t = 1; return end
        if disp == "FirstAid" then t = 2; return end
        if instanceof(it, "Food") then t = 2; return end
        if it.isWaterSource and it:isWaterSource() then t = 2; return end
        if instanceof(it, "HandWeapon") then t = 3; return end
        if disp == "Tool" or disp == "ToolWeapon" then t = 3; return end
        if disp == "Electronics" or disp == "Communications" then t = 3; return end
    end)
    return t
end

-- Value first, and in the order found within a tier. Not table.sort: the game's is a recursive quicksort (first element
-- as pivot, the left part recurses), and a big building where a low-value item comes first and hundreds of valuable ones
-- follow recurses once per item and overflows the Lua stack (King's console, 1 Dec 2026: "Stack overflow" in
-- quicksort_comp from haulBuilding, twice, and nothing was hauled). Tiers are a handful of numbers, so the pool is
-- bucketed by tier in one pass: no comparator, no recursion, ties keep their order.
local function sortPool(pool)
    local byTier, tiers = {}, {}
    for _, e in ipairs(pool) do
        local t = e.tier or 99
        local b = byTier[t]
        if not b then b = {}; byTier[t] = b; tiers[#tiers + 1] = t end
        b[#b + 1] = e
    end
    for i = 2, #tiers do                          -- a handful of tiers: insertion sort
        local v, j = tiers[i], i - 1
        while j >= 1 and tiers[j] > v do tiers[j + 1] = tiers[j]; j = j - 1 end
        tiers[j + 1] = v
    end
    local k = 0
    for _, t in ipairs(tiers) do for _, e in ipairs(byTier[t]) do k = k + 1; pool[k] = e end end
end

-- Containers items left during this haul; finish() refreshes their picture (30 Nov 2026, King: "when we do haul to
-- truck from a place the shelves don't change like it doesn't go empty visually").
local emptied = {}

-- Put `it` (currently in `src`) into the first cargo container with room. Returns the part it went into, or nil.
local function place(player, src, it, cargo)
    for _, cp in ipairs(cargo) do
        local c = cp.cont
        local fits = false
        pcall(function() fits = c:hasRoomFor(player, it) and c:isItemAllowed(it) end)
        if fits then
            local ok = pcall(function() src:Remove(it); c:addItem(it) end)
            if ok then
                local landed = false
                pcall(function() landed = (it:getContainer() == c) end)
                if landed then emptied[src] = true; return cp end
                pcall(function() src:addItem(it) end)   -- the add did not take: put it back
            else
                pcall(function() if not it:getContainer() then src:addItem(it) end end)
            end
        end
    end
    return nil
end

local function finish(cargoLists)
    for _, cargo in ipairs(cargoLists) do
        for _, cp in ipairs(cargo) do
            if cp.touched then
                pcall(function() cp.part:setContainerContentAmount(cp.cont:getCapacityWeight()) end)
            end
        end
    end
    -- the shelves, fridges and crates the items came out of: redraw them the way the game's own transfer does
    -- (ISInventoryTransferAction: ItemPicker.updateOverlaySprite on the source's parent when it has an overlay), so a
    -- hauled-out shelf shows empty. setDrawDirty alone does not swap the "full shelf" overlay.
    for c in pairs(emptied) do
        pcall(function() c:setDrawDirty(true) end)
        pcall(function()
            local par = c:getParent()
            if par and par.getOverlaySprite and par:getOverlaySprite() and ItemPicker and ItemPicker.updateOverlaySprite then
                ItemPicker.updateOverlaySprite(par)
            end
        end)
    end
    emptied = {}
    pcall(function() if ISInventoryPage and ISInventoryPage.dirtyUI then ISInventoryPage.dirtyUI() end end)
end

-- Moves the pooled items, value first, into cargo. Returns moved, left (all not moved), capped (not moved only because
-- of the per-click cap, so the next click takes them).
local function moveAll(player, pool, cargo)
    sortPool(pool)
    local moved, left, capped = 0, 0, 0
    for _, e in ipairs(pool) do
        if moved >= MAX_ITEMS then capped = capped + 1
        else
            local cp = place(player, e.c, e.it, cargo)
            if cp then cp.touched = true; moved = moved + 1 else left = left + 1 end
        end
    end
    return moved, left + capped, capped
end

-- ---------- 1. haul a building ----------

local function playerBuilding(player)
    local b = nil
    pcall(function()
        local sq = player:getCurrentSquare()
        if sq then b = sq:getBuilding() end
    end)
    return b
end

-- every worthwhile item of every usable container on the square set -> pool
local function addSquareContainers(pool, seen, sq, player, excl)
    local objs = sq:getObjects()
    for i = 0, objs:size() - 1 do
        local obj = objs:get(i)
        local nc = 0
        pcall(function() nc = obj:getContainerCount() end)
        for ci = 0, nc - 1 do
            local c = obj:getContainerByIndex(ci)
            if c and not seen[c] then
                seen[c] = true
                local skip = false
                pcall(function()
                    if excl and excl(c) then skip = true end
                    if not skip and c:isInCharacterInventory(player) then skip = true end
                end)
                if not skip then
                    pool.nc = (pool.nc or 0) + 1
                    local items = nil
                    pcall(function() items = c:getItems() end)
                    if items then
                        for k = 0, items:size() - 1 do
                            local it = items:get(k)
                            if wanted(it) then pool[#pool + 1] = { it = it, c = c, tier = tierOf(it) } end
                        end
                    end
                end
            end
        end
    end
end

local function gatherBuilding(player)
    local pool, seen, nCont = {}, {}, 0
    local cell = getCell()
    local psq = player:getCurrentSquare()
    if not cell or not psq then return pool, 0 end
    local excl = EmpireSortConfig and EmpireSortConfig.isExcludedContainer
    local b = playerBuilding(player)
    local x1, y1, x2, y2, z1, z2
    if b then
        local def = b:getDef()
        x1, y1, x2, y2 = def:getX(), def:getY(), def:getX2(), def:getY2()
        z1, z2 = def:getMinLevel(), def:getMaxLevel()
    else
        local px, py, pz = math.floor(player:getX()), math.floor(player:getY()), psq:getZ()
        x1, y1, x2, y2, z1, z2 = px - OUT_RANGE, py - OUT_RANGE, px + OUT_RANGE, py + OUT_RANGE, pz, pz
    end
    for z = z1, z2 do
        for x = x1, x2 do
            for y = y1, y2 do
                local sq = cell:getGridSquare(x, y, z)
                -- inside: only squares of this very building (the def box can overlap a neighbour)
                if sq and (not b or sq:getBuilding() == b) then
                    addSquareContainers(pool, seen, sq, player, excl)
                end
            end
        end
    end
    return pool, pool.nc or 0
end

-- The vehicles hitched together with `veh`, `veh` first: the trailer it pulls (and one behind that), or the truck
-- pulling it. (30 Nov 2026, King: "its saying truck full when the back has like 2k more": the KI5 Oshkosh M911B tractor
-- holds about 40 itself, the trailer behind it is where the room is.)
local function convoy(veh)
    local out, seen = { veh }, { [veh] = true }
    for _, getter in ipairs({ "getVehicleTowing", "getVehicleTowedBy" }) do
        local cur = veh
        for _ = 1, 3 do
            local nxt = nil
            pcall(function() nxt = cur[getter](cur) end)
            if not nxt or seen[nxt] then break end
            seen[nxt] = true
            out[#out + 1] = nxt
            cur = nxt
        end
    end
    return out
end

-- Cargo of the whole convoy: every trunk and truck bed first (truck, then trailer), then other cargo boxes; no seats.
local function convoyCargo(veh)
    local all, list = {}, convoy(veh)
    for vi, v in ipairs(list) do
        for _, cp in ipairs(cargoParts(v)) do cp.vi = vi; all[#all + 1] = cp end
    end
    table.sort(all, function(a, b)
        if a.prio ~= b.prio then return a.prio < b.prio end
        if a.vi ~= b.vi then return a.vi < b.vi end
        return a.idx < b.idx
    end)
    return all, #list
end

local function haulBuilding(player)
    player = player or getSpecificPlayer(0)
    if not player or player:isDead() then return 0, 0 end
    if EmpireBases and EmpireBases.activeBase and EmpireBases.activeBase(player) ~= nil then
        say(player, "You are in your base - use the sort, not the haul", "bad"); return 0, 0
    end
    local veh = haulVehicle(player, HAUL_REACH)
    if not veh then say(player, "No vehicle within " .. HAUL_REACH .. " tiles to haul into", "bad"); return 0, 0 end
    -- name and fill from the truck at the front, even when the trailer was the vehicle nearest you
    for _ = 1, 3 do
        local up = nil
        pcall(function() up = veh:getVehicleTowedBy() end)
        if not up then break end
        veh = up
    end
    local cargo, nVeh = convoyCargo(veh)
    if #cargo == 0 then say(player, "The " .. vehName(veh) .. " has no cargo space", "bad"); return 0, 0 end
    local t0 = getTimestampMs and getTimestampMs() or 0
    local pool, nCont = gatherBuilding(player)
    if #pool == 0 then say(player, "Nothing worth taking here (" .. nCont .. " containers)", "ok"); return 0, 0 end
    local moved, left, capped = moveAll(player, pool, cargo)
    finish({ cargo })
    local ms = (getTimestampMs and getTimestampMs() or 0) - t0
    local msg = "Hauled " .. moved .. " items from " .. nCont .. " containers into the " .. vehName(veh)
        .. (nVeh > 1 and " and its trailer" or "")
    local full = left - capped
    if full > 0 then
        msg = msg .. ", " .. full .. " left behind (" .. (nVeh > 1 and "truck and trailer" or "truck")
            .. " full, seats kept clear)"
    end
    if capped > 0 then msg = msg .. ", " .. capped .. " more on the next click" end
    say(player, msg, left > 0 and "bad" or "ok")
    print(TAG .. "haul " .. moved .. " moved, " .. left .. " left, " .. nCont .. " containers, " .. ms .. " ms")
    return moved, left
end

-- ---------- 2. move a vehicle's load into another ----------

local function moveVehicleLoad(player, from, to)
    player = player or getSpecificPlayer(0)
    if not player or player:isDead() then return 0, 0 end
    if not from or not to or from == to then say(player, "Need two different vehicles", "bad"); return 0, 0 end
    local src, dst = cargoParts(from, true), cargoParts(to)   -- empties the seats of `from`, never fills those of `to`
    if #dst == 0 then say(player, "The " .. vehName(to) .. " has no cargo space", "bad"); return 0, 0 end
    local pool = {}
    for _, cp in ipairs(src) do
        local items = nil
        pcall(function() items = cp.cont:getItems() end)
        if items then
            for k = 0, items:size() - 1 do
                local it = items:get(k)
                pool[#pool + 1] = { it = it, c = cp.cont, tier = tierOf(it), sp = cp }
            end
        end
    end
    if #pool == 0 then say(player, "The " .. vehName(from) .. " has no load to move", "ok"); return 0, 0 end
    local moved, left = 0, 0
    sortPool(pool)
    for _, e in ipairs(pool) do
        if moved >= MAX_ITEMS then left = left + 1
        else
            local cp = place(player, e.c, e.it, dst)
            if cp then cp.touched = true; e.sp.touched = true; moved = moved + 1 else left = left + 1 end
        end
    end
    finish({ src, dst })
    local msg = "Moved " .. moved .. " items from the " .. vehName(from) .. " into the " .. vehName(to)
    if left > 0 then msg = msg .. ", " .. left .. " stay (full)" end
    say(player, msg, left > 0 and "bad" or "ok")
    return moved, left
end

-- ---------- public entries (the Empire menu calls these) ----------
EmpireQoL_HaulBuilding     = haulBuilding
EmpireQoL_MoveVehicleLoad  = moveVehicleLoad
EmpireQoL_VehiclesBeside   = vehiclesBeside   -- player -> vehicle A (yours / nearest), vehicle B (nearest other) or nil
EmpireQoL_HaulVehicle      = haulVehicle      -- player -> the vehicle a haul would fill, or nil
EmpireLootHaul = { haul = haulBuilding, move = moveVehicleLoad, cargoParts = cargoParts, vehiclesBeside = vehiclesBeside,
                   convoy = convoy,
                   haulVehicle = haulVehicle, reach = HAUL_REACH }

-- ---------- right-click rows (no container scan until clicked) ----------
Events.OnFillWorldObjectContextMenu.Add(function(playerNum, context, worldobjects, test)
    if test then return end
    pcall(function()
        local player = getSpecificPlayer(playerNum)
        if not player or player:isDead() then return end
        -- vehicle row: the one the right-click is on, and the nearest other
        local iv = nil
        if ISVehicleMenu and ISVehicleMenu.getVehicleToInteractWith then
            pcall(function() iv = ISVehicleMenu.getVehicleToInteractWith(player) end)
        end
        if iv then
            local other = otherVehicle(player, iv)
            if other then
                context:addOption("Empire: Move the load into the " .. vehName(other), player, moveVehicleLoad, iv, other)
            end
        end
        -- building row: only away from a base, with a vehicle in reach
        local inBase = EmpireBases and EmpireBases.activeBase and EmpireBases.activeBase(player) ~= nil
        if not inBase then
            local veh = haulVehicle(player, HAUL_REACH)
            if veh then
                context:addOption("Empire: Haul this building into the " .. vehName(veh), player, haulBuilding)
            end
        end
    end)
end)

print("[EmpireQoL] LootHaul loaded: right-click > Empire: Haul this building into the truck / Move the load into the other vehicle (reach "
    .. HAUL_REACH .. " tiles).")
