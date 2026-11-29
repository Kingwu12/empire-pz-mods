-- Empire QoL - Place heavy furniture (29 Nov 2026)
-- King: "also i got all these industiral fridge... idk how normally people place them but beacuse they are too heavy
-- i can't even place them.... how can i do this? should we cheat our baseline inventory up?"
--
-- WHY IT HAPPENS (vanilla 42.22.2, read in the Lua and the jar):
--   * Placing furniture only looks in your MAIN inventory (ISMoveableCursor:getInventoryObjectList,
--     ISMoveableSpriteProps:findInInventory). Placing itself has no weight check at all.
--   * Taking a fridge out of a box, the truck or the floor into your inventory does: ItemContainer.hasRoomFor
--     refuses when what you hold plus the item goes over your inventory's capacity (a hard 50, separate from the
--     carry-strength number on the weight bar). An industrial fridge alone is about 40-50, so with any gear on you
--     it can never get into your hands, and so it can never be placed.
--   * Our "Empire: Furniture > Pick up" skips the weight rule when lifting (pickUpMoveable(..., forceAllow)), which
--     is how 12 fridges got into the truck. Getting them back OUT is where the wall is.
--   * Raising the capacity for everything would make every loot run weightless, and the Workshop has nothing for
--     B42 that fixes it (Carryable Everything still leaves a fridge at 40; Weight Void keeps the 50 cap).
--
-- WHAT IT DOES: right-click furniture anywhere you can reach in the loot window (a box, the truck, the floor, a bag)
-- -> "Place it (ignore weight)". It moves the piece straight into your inventory without the weight test (the engine's
-- ItemContainer.AddItem has none; only the transfer action checks) and opens the normal place cursor, the same one
-- vanilla's "Place Object" opens. No skill or tool is needed (section below). Several selected (a
-- stack of fridges) all come along, so the cursor can place them one after another. Two-tile pieces bring their other
-- half from the same box. Changed your mind? Right-click it in your inventory -> "Put it back" returns it to the box
-- or floor it came from (this session only).
--
-- DESIGN (proven patterns, internal note): Fallout 4 workshop mode and RimWorld "Install/Reinstall" both place
-- furniture straight from storage with no carry weight in the way; vanilla's own "Place Object" -> move cursor does
-- the placing, so the look and controls are the game's own.
--
-- PERFORMANCE: nothing runs until you right-click an item; then only the clicked items (and, for a two-tile piece,
-- the box it sits in) are looked at. No events, no ticks.
--
-- UNVERIFIED IN THE ENGINE: walking while holding more than the cap (expected: very slow, never blocked); a two-tile
-- piece whose halves sit in different boxes (only the clicked box is searched).

EmpirePlaceHeavy = EmpirePlaceHeavy or {}
local H = EmpirePlaceHeavy
local TAG = "[EmpirePlaceHeavy] "

-- where each lifted piece came from, so "Put it back" can return it; weak keys, gone when the item is placed
local origin = setmetatable({}, { __mode = "k" })
H._origin = origin

-- flatten the context menu's list (single items and stack wrappers, which repeat their first item), like 37_DeleteItem
local function collectItems(items)
    local seen, out = {}, {}
    local function add(it)
        if instanceof(it, "InventoryItem") and not seen[it] then
            seen[it] = true
            out[#out + 1] = it
        end
    end
    for _, v in ipairs(items or {}) do
        if instanceof(v, "InventoryItem") then
            add(v)
        elseif type(v) == "table" and v.items then
            for _, it in ipairs(v.items) do add(it) end
        end
    end
    return out
end

function H.isFurniture(it)
    return instanceof(it, "Moveable") and it:getWorldSprite() ~= nil
end

-- "Industrial Fridge (1/2)" -> "Industrial Fridge", 1, 2 ; single-tile pieces -> nil
local function partOf(it)
    local full = it:getCustomNameFull()
    if not full then return nil end
    local base, k, max = full:match("^(.*) %((%d+)/(%d+)%)$")
    if not base then return nil end
    return base, tonumber(k), tonumber(max)
end

-- the other halves of a two-tile piece from the same box (one of each missing part number)
local function siblings(it, c, picked)
    local base, k, max = partOf(it)
    if not base or max < 2 or not c then return {} end
    local have, out = { [k] = true }, {}
    local items = c:getItems()
    for i = 0, items:size() - 1 do
        local o = items:get(i)
        if o ~= it and not picked[o] and H.isFurniture(o) then
            local b2, k2, m2 = partOf(o)
            if b2 == base and m2 == max and not have[k2] then
                have[k2] = true
                out[#out + 1] = o
            end
        end
    end
    return out
end

-- take one item out of wherever it is and into the main inventory, skipping the weight rule
local function lift(player, it, inv)
    local wi = it:getWorldItem()
    local from = nil
    if wi then
        local sq = wi:getSquare()
        from = { sq = sq }
        -- same floor removal as vanilla ISGrabItemAction:transferItem (and our 37_DeleteItem)
        if sq then sq:transmitRemoveItemFromSquare(wi) end
        wi:removeFromWorld()
        wi:removeFromSquare()
        wi:setSquare(nil)
        it:setWorldItem(nil)
    end
    local c = it:getContainer()
    if c and c ~= inv then
        if not from then from = { c = c } end
        c:Remove(it)
    end
    inv:AddItem(it)
    if from then origin[it] = from end
    return true
end

-- the whole action: lift every selected piece (and missing halves), then open vanilla's place cursor on the first
function H.place(player, list)
    if not player or not list or #list == 0 then return 0 end
    local inv = player:getInventory()
    local picked, order = {}, {}
    for _, it in ipairs(list) do
        if not picked[it] and H.isFurniture(it) then
            picked[it] = true
            order[#order + 1] = it
            for _, s in ipairs(siblings(it, it:getContainer(), picked)) do
                picked[s] = true
                order[#order + 1] = s
            end
        end
    end
    local n, w = 0, 0
    for _, it in ipairs(order) do
        if it:getContainer() ~= inv or it:getWorldItem() then
            lift(player, it, inv)
            n = n + 1
            w = w + (it:getActualWeight() or 0)
        end
    end
    print(string.format("%splace %d piece(s) '%s', %.1f weight lifted (inventory now %.1f)", TAG, n,
        tostring(order[1] and order[1]:getDisplayName()), w, inv:getCapacityWeight()))
    if order[1] then ISMoveableContextMenu.openMovableCursor(order[1], player) end
    return n
end

-- "Put it back": every selected piece we lifted goes back where it came from
function H.putBack(player, list)
    local inv = player:getInventory()
    local n = 0
    for _, it in ipairs(list) do
        local from = origin[it]
        if from and it:getContainer() == inv then
            inv:Remove(it)
            if from.c then
                from.c:AddItem(it)
            elseif from.sq then
                from.sq:AddWorldInventoryItem(it, 0.5, 0.5, 0)
            end
            origin[it] = nil
            n = n + 1
        end
    end
    print(TAG .. "put back " .. n .. " piece(s)")
    HaloTextHelper.addTextWithArrow(player, "Put back " .. n .. " piece" .. (n == 1 and "" or "s"), "[br/]", false,
        HaloTextHelper.getColorGreen())
    return n
end

-- ---- NO SKILL, NO TOOLS to move furniture (29 Nov 2026) ------------------------------------------------------
-- King: "ok so it ignore weight to place but then for some reason some things require skills like carpentry and items
-- can we just make it all gone?"
-- Every skill and tool need for picking up and placing furniture comes from three fields each piece reads from its
-- tile in ISMoveableSpriteProps.new: pickUpTool, placeTool (the tool definition also names the skill) and pickUpLevel.
-- With them cleared, vanilla's own checks pass: hasRequiredSkill finds no tool definition and returns true,
-- canPlaceMoveableInternal / canPickUpMoveable take "no tool needed", walkToAndEquip walks over without equipping, and
-- the info panel shows no red skill or tool line. canBreak (a lift with low skill can break the piece) goes too.
-- Overriding hasTool to return true instead would crash walkToAndEquip (it calls tool:getType() on the result).
-- Scrapping and repairing keep their own tools and skills (separate fields). Weight is untouched here (see above).
-- PERFORMANCE: a few field reads per new() call, nothing else.
H.NO_REQUIREMENTS = true

function H.strip(s)
    if type(s) == "table" and s.isMoveable and (s.pickUpTool or s.placeTool or (s.pickUpLevel or 0) > 0) then
        s.pickUpTool, s.placeTool, s.pickUpLevel, s.canBreak = nil, nil, 0, false
    end
    return s
end

if type(ISMoveableSpriteProps) == "table" and type(ISMoveableSpriteProps.new) == "function" and not H._wrappedNew then
    local origNew = ISMoveableSpriteProps.new
    ISMoveableSpriteProps.new = function(...)
        local s = origNew(...)
        if H.NO_REQUIREMENTS then H.strip(s) end
        return s
    end
    H._wrappedNew = true
end

-- ---- two-tile pieces over a missing square (29 Nov 2026) ------------------------------------------------------
-- King's console, 29 Nov: 108 stack traces "attempted index: has of non-table: null" at
-- PlaceAnywhere_MoveableCursor.lua:49 (Workshop 3613917826) <- ISMoveableSpriteProps:canPlaceMoveable (the grid loop for
-- a two-tile piece) <- ISMoveableCursor:isValid, while placing the industrial fridges. When the second half of the
-- piece hangs over a tile that does not exist, vanilla passes a nil square; vanilla's own canPlaceMoveableInternal
-- checks for it ("if _square and ..."), PlaceAnywhere's replacement calls _square:has() and throws every frame. The
-- answer is the same as vanilla's (cannot place there); this only stops the error and its hitch.
-- PERFORMANCE: one nil test per call, only while a place cursor is up.
if type(ISMoveableSpriteProps) == "table" and type(ISMoveableSpriteProps.canPlaceMoveableInternal) == "function"
    and not H._wrappedInternal then
    local origInternal = ISMoveableSpriteProps.canPlaceMoveableInternal
    ISMoveableSpriteProps.canPlaceMoveableInternal = function(self, character, square, ...)
        if square == nil then return false end
        return origInternal(self, character, square, ...)
    end
    H._wrappedInternal = true
end

local function onFill(playerNum, context, items)
    local player = getSpecificPlayer(playerNum)
    if not player then return end
    local inv = player:getInventory()
    local away, mine = {}, {}
    for _, it in ipairs(collectItems(items)) do
        if H.isFurniture(it) then
            if it:getContainer() ~= inv or it:getWorldItem() then
                away[#away + 1] = it
            elseif origin[it] then
                mine[#mine + 1] = it
            end
        end
    end
    if #away > 0 then
        local label = (#away == 1) and "Place it (ignore weight)" or ("Place " .. #away .. " (ignore weight)")
        context:addOption(label, player, H.place, away)
    end
    if #mine > 0 then
        context:addOption((#mine == 1) and "Put it back" or ("Put " .. #mine .. " back"), player, H.putBack, mine)
    end
end

Events.OnFillInventoryObjectContextMenu.Add(onFill)

print("[EmpireQoL] Place heavy furniture loaded: right-click furniture in a box, truck or floor -> Place it (ignore weight); moving furniture needs no skill or tools: " .. tostring(EmpirePlaceHeavy._wrappedNew == true))
