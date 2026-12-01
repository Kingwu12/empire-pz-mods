-- Empire QoL :: 43_FurnitureClear.lua  (28 Nov 2026, B42.22)
-- King: "can you have a right click menu to pick up items like furniture? there's this room I want to clear out
-- first to make the armoury but there's a black office chair in there I can't pick up or get rid of."
--
-- WHY VANILLA SAYS NO. The vanilla Pick Up (ISMoveableSpriteProps) refuses when the piece has no pick-up flag,
-- needs a tool or a skill level, is too heavy for your bag, still holds items, or is a table with something on
-- top. Some map decorations have no pick-up flag at all, so vanilla gives you no option for them.
--
-- WHAT THIS ADDS (right-click the furniture, or the floor of the room):
--   Empire: Furniture >
--       Pick up <name>      the vanilla pick-up with every check switched off (tool, skill, weight, contents).
--                           You get the item (a multi-tile piece such as a couch is dropped on the floor).
--       Remove <name>       deletes the object from the world, whatever it is. Anything inside it drops to the floor.
--       Remove everything listed here
--       Clear this room of furniture...   one confirm, then every movable piece and every container in the
--                           room goes. Indoors it uses the room you clicked in; outdoors the 4 tiles around.
--       Remove these stairs (1 Dec 2026)  shown when you right-click a step: the whole flight goes, with no tool,
--                           grouped by the game's own stair code (the sledgehammer's), top floor tile included when
--                           the game would take it too.
--
--       Remove knocked-over cone (1 Dec 2026)   outdoors, one at a time: what a car leaves behind (cones, stop and
--                           street signs, parking meters, mailboxes, bins, barrier posts) and street litter (trash,
--                           junk, broken glass). Named in plain words. Things on the 8 tiles around the click are
--                           listed too, marked "(next tile)", because a flat cone is hard to click exactly.
--       Clear small clutter around here...      outdoors, one confirm: every piece of that street clutter within
--                           5 tiles (outdoor tiles only, capped at 150). Nothing else goes.
--
-- WHAT IT NEVER TOUCHES (except the stairs entry above): floors, walls, doors, windows, window frames, curtains, stairs, trees, barricades, fires,
-- generators, items lying on the floor, corpses, zombies, wall posters and rugs (a room clear leaves those; you
-- can still remove one by hand from the submenu).
-- An object that is not furniture by the game's own flags (no pick-up flag, no container) is listed too, but only
-- indoors and only one at a time ("Remove <sprite name>"): that is how an unpickable office chair is still reachable.
-- Outdoors such an object is listed only when it matches the street-clutter rule below, and never when it is a fence,
-- lamp post, utility pole, road or sidewalk tile, or carries a wall or floor flag.
--
-- WHAT A RUN-OVER CONE IS (1 Dec 2026, read from the B42.22 pz.jar bytecode and media/tile_definitions/
-- newtiledefinitions.tiles, not guessed). King: "cones once ran over i can't do anything to it like remove it".
--   * A map cone is a plain IsoObject with sprite street_decoration_01_26 or _27 ("Road Cone": IsMoveAble, HitByCar,
--     MinimumCarSpeedDmg 5, DamagedSprite damaged_objects_01_26 / _27).
--   * BaseVehicle.breakingObjects calls IsoObject.Collision on anything with HitByCar; above the minimum speed that
--     calls IsoObject.HitByVehicle, which swaps the SAME object's sprite to its DamagedSprite and sets its damage to 50.
--     No item is dropped, no debris object is made, the object is not replaced.
--   * The tile damaged_objects_01_26/27 has only CanScrap, Material PlasticHard, FloorOverlay and a placeholder
--     CustomName ("CustomName"). No IsMoveAble, so vanilla Pick Up is gone; no HitByCar, so driving over it again does
--     nothing; no container. It stays for good, and outdoors this file used to skip it. That is the bug King hit.
--   * The same swap happens to stop signs (damaged_objects_01_0-3), parking meters (4-7), mailboxes (8-11, 18-21),
--     wheelie and recycling bins (12-14) and street-name signs (22). Tiles 56-71 are broken barrier posts that no
--     vanilla tile points at (a map or mod can still place them). Things with HitByCar and no DamagedSprite (fences,
--     crosses, lamp posts, pylons) are removed or bent by the game itself, so they never become clutter.
--   * Litter: trash_01 and d_trash_1 ("Trash") and brokenglass_1 can already be picked up (IsMoveAble);
--     trash&junk_01 has no tile properties at all (the game uses it as junk drawn on top of bins).
--   NOT CONFIRMED (needs the real game): whether vanilla offers Disassemble on a fallen cone when you carry the right
--   tool (it has CanScrap and a material, so the scrap menu may accept it); whether the right-click's own object list
--   picks up a flat FloorOverlay sprite (the 8-tile look-around covers that either way); whether a mod map adds other
--   debris sheets (the rule also accepts sheet names with debris, rubble or litter in them, still behind the guard).
--
-- PERFORMANCE: nothing per frame. Right-clicking scans the object stack of the clicked square (and, outdoors, the 8
-- tiles around it); the room scan happens once, after you click "Clear this room" (capped at 600 objects), and the
-- clutter scan once, after you click "Clear small clutter" (11 x 11 tiles, capped at 150).

EmpireFurniture = EmpireFurniture or {}
local F = EmpireFurniture
local TAG = "[EmpireFurniture] "

local MAX_CLEAR = 600        -- objects one room clear may delete
local RADIUS = 4             -- tiles around the click when there is no room (outdoors)
local MAX_LISTED = 10        -- entries in the right-click submenu
local CLUTTER_RADIUS = 5     -- tiles around the click for "Clear small clutter around here"
local MAX_CLUTTER = 150      -- objects one clutter clear may delete

local function try(f, default)
    local ok, r = pcall(f)
    if ok and r ~= nil then return r end
    return default
end

-- ---------- what counts as structure (never offered) ----------

local EXCLUDED_CLASSES = { "IsoWorldInventoryObject", "IsoMovingObject", "IsoDeadBody", "IsoWindow", "IsoWindowFrame",
    "IsoDoor", "IsoCurtain", "IsoTree", "IsoBarricade", "IsoFire", "IsoWallBloodSplat", "IsoZombieGiblets",
    "IsoGenerator", "IsoStairs" }
local STRUCT_TYPE_NAMES = { "wall", "tree", "doorW", "doorN", "doorFrW", "doorFrN", "stairsBN", "stairsBW", "stairsMN",
    "stairsMW", "stairsTN", "stairsTW", "curtainN", "curtainS", "curtainW", "curtainE", "WestRoofB", "WestRoofM",
    "WestRoofT" }
local STRUCT_FLAG_NAMES = { "WallN", "WallW", "WallNW", "WallSE", "WindowN", "WindowW", "windowN", "windowW",
    "DoorWallN", "DoorWallW", "doorN", "doorW", "solidfloor" }
-- moveable kinds that are decoration or fixtures: removable by hand, left alone by a room clear
local FIXTURE_MOVE_TYPES = { Window = true, WindowObject = true, WallOverlay = true, FloorTile = true }

local structTypes, structFlags

local function buildSets()
    structTypes, structFlags = {}, {}
    for _, n in ipairs(STRUCT_TYPE_NAMES) do
        local v = try(function() return IsoObjectType[n] end, nil)
        if v ~= nil then structTypes[#structTypes + 1] = v end
    end
    for _, n in ipairs(STRUCT_FLAG_NAMES) do
        local v = try(function() return IsoFlagType[n] end, nil)
        if v ~= nil then structFlags[#structFlags + 1] = v end
    end
end

local function spriteOf(obj) return try(function() return obj:getSprite() end, nil) end

local function spriteName(obj)
    local s = spriteOf(obj)
    return s and try(function() return s:getName() or "" end, "") or ""
end

local function isStructural(obj, sq)
    for _, cls in ipairs(EXCLUDED_CLASSES) do
        if try(function() return instanceof(obj, cls) end, false) then return true end
    end
    if sq and try(function() return sq:getFloor() == obj end, false) then return true end
    if not structTypes then buildSets() end
    local t = try(function() return obj:getType() end, nil)
    if t ~= nil then
        for _, st in ipairs(structTypes) do if t == st then return true end end
    end
    local props = try(function() return spriteOf(obj):getProperties() end, nil)
    if props then
        for _, fl in ipairs(structFlags) do
            if try(function() return props:has(fl) end, false) then return true end
        end
    end
    return false
end

-- ---------- street clutter (1 Dec 2026): what a car leaves behind, and litter ----------
-- Matched by the sprite's sheet name (the part before the last _number). See the header for where these come from.
local CLUTTER_SHEETS = { "^damaged_objects", "^trash&junk", "^trash_%d", "^d_trash", "^brokenglass", "debris", "rubble", "litter" }
local DAMAGED_NAMES = {}
local function nameRange(a, b, n) for i = a, b do DAMAGED_NAMES[i] = n end end
nameRange(0, 3, "knocked-down stop sign")
nameRange(4, 7, "knocked-over parking meter")
nameRange(8, 11, "smashed mailbox")
nameRange(12, 13, "knocked-over wheelie bin")
nameRange(14, 14, "knocked-over recycling bin")
nameRange(18, 21, "smashed mailbox")
nameRange(22, 22, "knocked-down street sign")
nameRange(26, 27, "knocked-over cone")
nameRange(56, 71, "broken barrier")
local LITTER_NAMES = { ["trash&junk_01"] = "junk", trash_01 = "trash", d_trash_1 = "trash", brokenglass_1 = "broken glass" }

-- the outdoor guard: never offered outdoors even when the sheet name looks like clutter
local KEEP_SHEETS = { "fenc", "railing", "lighting_outdoor", "lamp", "pole", "pylon", "radio_tower", "floors_", "blends_",
    "street_curbs", "street_trafficlines", "streetcracks", "walls_", "roofs_", "vegetation_trees", "jumbo_tree" }
local KEEP_FLAG_NAMES = { "collideN", "collideW", "HoppableN", "HoppableW", "TallHoppableN", "TallHoppableW", "WallN",
    "WallW", "WallNW", "WallSE", "WallNTrans", "WallWTrans", "WallOverlay", "solidfloor", "attachedFloor", "IsFloorAttached",
    "FloorHeightOneThird", "FloorHeightTwoThirds", "solid", "solidtrans", "HasLightOnSprite" }
local KEEP_PROPS = { "streetlight", "lightswitch", "HasLightOnSprite", "PhysicsShape", "attachedFloor", "WallN", "WallW", "wall" }
local KEEP_CLASSES = { "IsoLightSwitch", "BaseVehicle", "IsoZombie", "IsoPlayer", "IsoAnimal" }
-- FloorOverlay is NOT in the guard: the fallen cone itself carries it (it is drawn flat on the road). Road paint and
-- street blends, which also carry it, are kept out by their sheet names instead.

local keepFlags
local function keptOutdoors(obj, sheet)
    for _, k in ipairs(KEEP_SHEETS) do
        if sheet:find(k, 1, true) then return true end
    end
    for _, cls in ipairs(KEEP_CLASSES) do
        if try(function() return instanceof(obj, cls) end, false) then return true end
    end
    if not keepFlags then
        keepFlags = {}
        for _, n in ipairs(KEEP_FLAG_NAMES) do
            local v = try(function() return IsoFlagType[n] end, nil)
            if v ~= nil then keepFlags[#keepFlags + 1] = v end
        end
    end
    local props = try(function() return spriteOf(obj):getProperties() end, nil)
    if props then
        for _, fl in ipairs(keepFlags) do
            if try(function() return props:has(fl) end, false) then return true end
        end
        for _, k in ipairs(KEEP_PROPS) do
            if try(function() return props:has(k) end, false) then return true end
        end
    end
    return false
end

local function readableSheet(sheet)
    local s = sheet:gsub("_%d+$", ""):gsub("^d_", ""):gsub("_", " ")
    if s == "" then s = "street clutter" end
    return s
end

-- the plain name of a piece of street clutter ("knocked-over cone"), or nil when the object is not clutter
function F.clutterName(obj, sq)
    if not obj then return nil end
    local name = spriteName(obj)
    local sheet, idx = name:match("^(.-)_(%d+)$")
    if not sheet then return nil end
    sheet = sheet:lower()
    local hit = false
    for _, pat in ipairs(CLUTTER_SHEETS) do
        if sheet:find(pat) then hit = true; break end
    end
    if not hit then return nil end
    if isStructural(obj, sq) or keptOutdoors(obj, sheet) then return nil end
    if sheet:find("^damaged_objects") then
        return (sheet == "damaged_objects_01" and DAMAGED_NAMES[tonumber(idx)]) or "wrecked street object"
    end
    return LITTER_NAMES[sheet] or readableSheet(sheet)
end

local function containers(obj)
    local out = {}
    local n = try(function() return obj:getContainerCount() end, 0)
    for i = 0, n - 1 do
        local c = try(function() return obj:getContainerByIndex(i) end, nil)
        if c then out[#out + 1] = c end
    end
    if #out == 0 then
        local c = try(function() return obj:getContainer() end, nil)
        if c then out[1] = c end
    end
    return out
end

local function moveProps(obj)
    if not ISMoveableSpriteProps then return nil end
    local p = try(function() return ISMoveableSpriteProps.fromObject(obj) end, nil)
    if p and p.isMoveable then return p end
    return nil
end

local function isIndoors(sq)
    return sq ~= nil and try(function() return sq:getRoom() ~= nil end, false)
end

-- what an object is, for the menu: "furniture", "fixture", "other", "clutter" or nil (leave it alone)
-- returns kind, moveProps-or-nil, clutter-name-or-nil (outdoors only)
function F.classify(obj, sq)
    if not obj then return nil end
    if isStructural(obj, sq) then return nil end
    local indoors = isIndoors(sq)
    local junk = nil
    if sq and not indoors then junk = F.clutterName(obj, sq) end
    local p = moveProps(obj)
    if p then
        if FIXTURE_MOVE_TYPES[p.type or ""] then return "fixture", p, junk end
        return "furniture", p, junk
    end
    if #containers(obj) > 0 then return "furniture", nil, junk end
    if indoors then return "other", nil end
    if junk then return "clutter", nil, junk end
    return nil
end

local function labelOf(obj, p)
    local n
    if p and p.name and p.name ~= "" and not p.name:find("Moveable object", 1, true) and not p.name:find("Scrapable object", 1, true) then
        n = p.name
    end
    if not n then
        local cn = try(function() return obj:getName() end, nil)
        if cn and cn ~= "" then n = tostring(cn) end
    end
    if not n then n = spriteName(obj) end
    if n == "" then n = "object" end
    if #n > 40 then n = n:sub(1, 37) .. "..." end
    return n
end

-- ---------- doing it ----------

local function stillOnSquare(sq, obj)
    local found = false
    pcall(function()
        local objs = sq:getObjects()
        for i = 0, objs:size() - 1 do if objs:get(i) == obj then found = true; break end end
    end)
    return found
end

-- everything inside the object goes on the floor of its tile (nothing is silently lost)
local function spill(sq, obj)
    local dropped = 0
    for _, c in ipairs(containers(obj)) do
        pcall(function()
            local items = c:getItems()
            for i = items:size() - 1, 0, -1 do
                local it = items:get(i)
                if it then
                    pcall(function() c:Remove(it) end)
                    pcall(function() sq:AddWorldInventoryItem(it, 0.5, 0.5, 0) end)
                    dropped = dropped + 1
                end
            end
        end)
    end
    return dropped
end

local function halo(player, msg, red)
    pcall(function()
        local col = red and HaloTextHelper.getColorRed() or HaloTextHelper.getColorGreen()
        HaloTextHelper.addTextWithArrow(player, msg, "[br/]", false, col)
    end)
end

-- delete one object; true when it is really gone
function F.removeOne(sq, obj)
    if not sq or not obj then return false end
    spill(sq, obj)
    pcall(function() triggerEvent("OnObjectAboutToBeRemoved", obj) end)
    pcall(function() sq:transmitRemoveItemFromSquare(obj) end)
    if stillOnSquare(sq, obj) then pcall(function() sq:RemoveTileObject(obj) end) end
    if stillOnSquare(sq, obj) then
        pcall(function() sq:transmitRemoveItemFromSquare(obj) end)
        pcall(function() obj:removeFromWorld() end)
        pcall(function() obj:removeFromSquare() end)
    end
    return not stillOnSquare(sq, obj)
end

-- vanilla pick-up, every check off
function F.pickUp(player, entry)
    if not player or not entry or not entry.props then return false end
    local sq, obj = entry.sq, entry.obj
    spill(sq, obj)
    pcall(function() entry.props:pickUpMoveable(player, sq, true, true) end)
    local gone = not stillOnSquare(sq, obj)
    print(TAG .. "pick up '" .. spriteName(obj) .. "' gone=" .. tostring(gone))
    if gone then halo(player, "Picked up " .. entry.label, false)
    else halo(player, "Couldn't pick that up - try Remove", true) end
    return gone
end

function F.removeEntry(player, entry)
    if not player or not entry then return false end
    local name = spriteName(entry.obj)
    local gone = F.removeOne(entry.sq, entry.obj)
    print(TAG .. "remove '" .. name .. "' gone=" .. tostring(gone))
    if gone then halo(player, "Removed " .. entry.label, false)
    else halo(player, "Couldn't remove that - see console", true) end
    return gone
end

function F.removeList(player, entries)
    local n = 0
    for _, e in ipairs(entries) do
        if F.removeOne(e.sq, e.obj) then n = n + 1 end
    end
    print(TAG .. "removed " .. n .. " of " .. #entries)
    halo(player, "Removed " .. n .. " object" .. (n == 1 and "" or "s"), n == 0)
    return n
end

-- ---------- scanning ----------

local function stackOf(sq)
    local out = {}
    pcall(function()
        local objs = sq:getObjects()
        for i = objs:size() - 1, 0, -1 do     -- top of the stack first
            local o = objs:get(i)
            if o then out[#out + 1] = o end
        end
    end)
    return out
end

local function entriesOnSquare(sq, seen, out)
    for _, o in ipairs(stackOf(sq)) do
        if not seen[o] then
            seen[o] = true
            local kind, p, junk = F.classify(o, sq)
            if kind then
                out[#out + 1] = { obj = o, sq = sq, kind = kind, props = p, label = junk or labelOf(o, p), clutter = junk }
            end
        end
    end
end

local function squareAt(x, y, z)
    return try(function() return getCell():getGridSquare(x, y, z) end, nil)
end

local function coordsOf(sq)
    return try(function() return sq:getX() end, nil), try(function() return sq:getY() end, nil), try(function() return sq:getZ() end, nil)
end

-- street clutter on the 8 outdoor tiles around a square (small flat things are hard to click exactly)
function F.clutterNear(sq, seen, skip)
    local out = {}
    local x, y, z = coordsOf(sq)
    if not (x and y and z) then return out end
    for dy = -1, 1 do
        for dx = -1, 1 do
            local s = (dx ~= 0 or dy ~= 0) and squareAt(x + dx, y + dy, z) or nil
            if s and not (skip and skip[s]) and not isIndoors(s) then
                for _, o in ipairs(stackOf(s)) do
                    local junk = not seen[o] and F.clutterName(o, s) or nil     -- the cheap name test first
                    if junk then
                        seen[o] = true
                        local kind, p = F.classify(o, s)
                        if kind then
                            out[#out + 1] = { obj = o, sq = s, kind = kind, props = p, label = junk .. " (next tile)", clutter = junk }
                        end
                    end
                end
            end
        end
    end
    return out
end

-- every piece of street clutter on the outdoor tiles within CLUTTER_RADIUS, capped
function F.clutterList(sq)
    local found, seen = {}, {}
    local x, y, z = coordsOf(sq)
    if not (x and y and z) then return found, false end
    for dy = -CLUTTER_RADIUS, CLUTTER_RADIUS do
        for dx = -CLUTTER_RADIUS, CLUTTER_RADIUS do
            local s = squareAt(x + dx, y + dy, z)
            if s and not isIndoors(s) and #found <= MAX_CLUTTER then
                for _, o in ipairs(stackOf(s)) do
                    if not seen[o] then
                        seen[o] = true
                        local junk = F.clutterName(o, s)
                        if junk then found[#found + 1] = { obj = o, sq = s, kind = "clutter", label = junk, clutter = junk } end
                    end
                end
            end
        end
    end
    local capped = #found > MAX_CLUTTER
    while #found > MAX_CLUTTER do found[#found] = nil end
    return found, capped
end

-- the squares a room clear covers: the room the click is in, or a square patch outdoors
function F.clearSquares(sq)
    local out = {}
    local room = try(function() return sq:getRoom() end, nil)
    local list = room and try(function() return room:getSquares() end, nil) or nil
    if list then
        for i = 0, list:size() - 1 do
            local s = list:get(i)
            if s then out[#out + 1] = s end
        end
        return out, "room"
    end
    local x, y, z = try(function() return sq:getX() end, 0), try(function() return sq:getY() end, 0), try(function() return sq:getZ() end, 0)
    for dx = -RADIUS, RADIUS do
        for dy = -RADIUS, RADIUS do
            local s = try(function() return getCell():getGridSquare(x + dx, y + dy, z) end, nil)
            if s then out[#out + 1] = s end
        end
    end
    return out, "area"
end

-- everything a room clear would delete: furniture only, capped
function F.clearList(sq)
    local squares, scope = F.clearSquares(sq)
    local seen, found = {}, {}
    for _, s in ipairs(squares) do
        local here = {}
        entriesOnSquare(s, seen, here)
        for _, e in ipairs(here) do
            if e.kind == "furniture" then found[#found + 1] = e end
        end
        if #found > MAX_CLEAR then break end     -- one past the cap is enough to know it was cut
    end
    local capped = #found > MAX_CLEAR
    while #found > MAX_CLEAR do found[#found] = nil end
    return found, scope, capped
end

local function onClearConfirm(target, button)
    if button and button.internal == "YES" then F.removeList(target.player, target.list) end
end

function F.askClear(player, sq)
    if not player or not sq then return false end
    local list, scope, capped = F.clearList(sq)
    if #list == 0 then
        halo(player, "No furniture to clear here", true)
        return false
    end
    local text = string.format("Remove %d piece%s of furniture from %s?  Anything inside is dropped on the floor.  This cannot be undone.%s",
        #list, #list == 1 and "" or "s", scope == "room" and "this room" or "the area around here",
        capped and ("  (Only the first " .. MAX_CLEAR .. "; run it again for the rest.)") or "")
    local ok = pcall(function()
        local w, h = 380, 150
        local x = (getCore():getScreenWidth() - w) / 2
        local y = (getCore():getScreenHeight() - h) / 2
        local modal = ISModalDialog:new(x, y, w, h, text, true, { player = player, list = list }, onClearConfirm)
        modal:initialise()
        modal:addToUIManager()
    end)
    if not ok then F.removeList(player, list) end    -- no dialog class: do it (the click was the intent)
    return true
end

function F.askClutter(player, sq)
    if not player or not sq then return false end
    local list, capped = F.clutterList(sq)
    if #list == 0 then
        halo(player, "No street clutter around here", true)
        return false
    end
    local text = string.format("Remove %d piece%s of street clutter within %d tiles (knocked-over cones and signs, trash, broken glass)?  Furniture, fences, lamps, cars and items on the ground stay.  This cannot be undone.%s",
        #list, #list == 1 and "" or "s", CLUTTER_RADIUS,
        capped and ("  (Only the first " .. MAX_CLUTTER .. "; run it again for the rest.)") or "")
    local ok = pcall(function()
        local w, h = 380, 150
        local x = (getCore():getScreenWidth() - w) / 2
        local y = (getCore():getScreenHeight() - h) / 2
        local modal = ISModalDialog:new(x, y, w, h, text, true, { player = player, list = list }, onClearConfirm)
        modal:initialise()
        modal:addToUIManager()
    end)
    if not ok then F.removeList(player, list) end
    return true
end

-- ---------- the right-click menu ----------

-- ---------- stairs (1 Dec 2026, King: "i buitl a stair wrong but can't get rid of it") ----------
-- Vanilla only takes stairs down with a sledgehammer (Destroy) or a dismantle that needs tools and skill. This removes
-- the whole flight with no tool: the game's own grouping (buildUtil.getStairObjects, what the sledgehammer uses) picks
-- the three steps and the lone floor tile at the top, so it ends the same as a sledgehammer would. Map stairs too.
local STAIR_TYPES = { "stairsTN", "stairsMN", "stairsBN", "stairsTW", "stairsMW", "stairsBW" }

local function stairKind(obj)
    local t = try(function() return obj:getType() end, nil)
    if t == nil then return nil end
    for _, n in ipairs(STAIR_TYPES) do
        local v = try(function() return IsoObjectType[n] end, nil)
        if v ~= nil and t == v then return n end
    end
    return nil
end
local function isStair(obj)
    if not obj then return false end
    if try(function() return obj:isStairsObject() end, false) then return true end
    return stairKind(obj) ~= nil
end
F.isStair = isStair

-- the first step on a square, or nil
function F.stairOn(sq)
    local found = nil
    pcall(function()
        local objs = sq:getObjects()
        for i = 0, objs:size() - 1 do
            local o = objs:get(i)
            if isStair(o) then found = o; break end
        end
    end)
    return found
end

-- every step of the flight this step belongs to (and the top floor tile when the game would take it too)
function F.flightOf(obj)
    if buildUtil and type(buildUtil.getStairObjects) == "function" then
        local ok, list = pcall(buildUtil.getStairObjects, obj)
        if ok and type(list) == "table" and #list > 0 then return list end
    end
    -- the same layout as the game's: top step at the low x (west) or low y (north) end, then middle, then bottom
    local k = stairKind(obj)
    if not k then return { obj } end
    local x = try(function() return obj:getX() end, nil)
    local y = try(function() return obj:getY() end, nil)
    local z = try(function() return obj:getZ() end, nil)
    if not (x and y and z) then return { obj } end
    local at = ({ T = 0, M = 1, B = 2 })[k:sub(7, 7)] or 0
    local west = k:sub(8, 8) == "W"
    local out = {}
    for i = 0, 2 do
        if i == at then out[#out + 1] = obj
        else
            local d = i - at
            local sq = try(function() return getCell():getGridSquare(west and x + d or x, west and y or y + d, z) end, nil)
            local s = sq and F.stairOn(sq)
            if s then out[#out + 1] = s end
        end
    end
    return out
end

function F.removeStairs(player, obj)
    local list = F.flightOf(obj)
    local gone = 0
    for _, o in ipairs(list) do
        local sq = try(function() return o:getSquare() end, nil)
        if sq and F.removeOne(sq, o) then gone = gone + 1 end
    end
    print(TAG .. "stairs removed: " .. gone .. " of " .. #list .. " pieces")
    if gone > 0 then halo(player, "Removed the stairs (" .. gone .. " pieces)")
    else halo(player, "Couldn't remove the stairs (see console)", true) end
    return gone
end

local function clickedSquares(worldobjects)
    local squares, seenSq = {}, {}
    for _, obj in ipairs(worldobjects or {}) do
        if obj then
            local sq = try(function() return obj:getSquare() end, nil)
            if sq and not seenSq[sq] then seenSq[sq] = true; squares[#squares + 1] = sq end
        end
    end
    return squares
end

local function onFill(playerNum, context, worldobjects, test)
    if test then return end
    local player = getSpecificPlayer(playerNum)
    if not player or player:isDead() then return end
    local squares = clickedSquares(worldobjects)
    if #squares == 0 then return end
    local entries, seen, clicked = {}, {}, {}
    for _, sq in ipairs(squares) do clicked[sq] = true; entriesOnSquare(sq, seen, entries) end
    local indoors = isIndoors(squares[1])
    local anyClutter = false
    if not indoors then
        for _, e in ipairs(F.clutterNear(squares[1], seen, clicked)) do entries[#entries + 1] = e end
        for _, e in ipairs(entries) do if e.clutter then anyClutter = true; break end end
    end
    local stair = nil
    for _, obj in ipairs(worldobjects or {}) do
        if not stair and isStair(obj) then stair = obj end
    end
    for _, sq in ipairs(squares) do stair = stair or F.stairOn(sq) end
    if #entries == 0 and not indoors and not stair then return end

    local opt = context:addOption("Empire: Furniture")
    local sub = ISContextMenu:getNew(context)
    context:addSubMenu(opt, sub)
    if stair then sub:addOption("Remove these stairs (no tool needed)", player, F.removeStairs, stair) end
    for i, e in ipairs(entries) do
        if i > MAX_LISTED then break end
        if e.props then sub:addOption("Pick up " .. e.label, player, F.pickUp, e) end
        sub:addOption("Remove " .. e.label, player, F.removeEntry, e)
    end
    if #entries > 1 then
        local listed = {}
        for i = 1, math.min(#entries, MAX_LISTED) do listed[i] = entries[i] end
        sub:addOption("Remove everything listed here (" .. #listed .. ")", player, F.removeList, listed)
    end
    if anyClutter then sub:addOption("Clear small clutter around here...", player, F.askClutter, squares[1]) end
    sub:addOption(indoors and "Clear this room of furniture..." or "Clear furniture around here...", player, F.askClear, squares[1])
end

Events.OnFillWorldObjectContextMenu.Add(onFill)

print("[EmpireQoL] Furniture clear loaded: right-click furniture, a room's floor or street clutter > Empire: Furniture (pick up, remove, clear room, clear clutter)")
