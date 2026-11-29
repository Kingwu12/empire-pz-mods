-- Empire QoL - Cupboards close again (29 Nov 2026)
-- King: "cupboards and some storage things just keeps opening and never close... like can you fix that..? only open
-- when we are using it"
--
-- WHY IT HAPPENS (read in the Workshop mod Open All Containers [B42], 3465040406, and vanilla 42.22.2):
--   * Vanilla has no open look for furniture. Open All Containers swaps a cupboard, drawer, counter or wardrobe to an
--     open sprite while it is highlighted, and the loot window highlights the box it is showing
--     (ISInventoryPage:updateContainerHighlight). So any box the loot window shows as you walk by opens.
--   * It closes a box again only when its "Auto close" option is ticked, and that option ships unticked. King's
--     ModOptions.ini has OAC_autoClose = false, so every box it ever opened stayed open, saved open in the map.
--   * Even ticked, it only looks at the 5x5 tiles around you, once every "tick rate" ticks (King's is 60, about once
--     a second). The loot window drops a box one tile away; walk on and it is two or three tiles behind before the next
--     look, so it is left open until you come back.
--
-- WHAT IT DOES:
--   1. At game start it ticks the mod's own "Auto close" option and saves it (Options > Mods > Open All Containers
--      shows it ticked). Untick it there and leave EmpireContainerClose.FORCE_AUTO_CLOSE = false to go back.
--   2. Every box the loot window shows is noted. Once it is no longer highlighted and you are outside the mod's 5x5
--      look, it is closed the same way the mod closes one (same sprite swap, overlay restore and door-sprite removal,
--      no sound since you have walked away). Inside the 5x5 the mod closes it itself, with its sound. Two-tile
--      wardrobes are left to the mod, which closes both halves as you pass. Boxes already open in the save close the
--      next time you walk past them.
--
-- DESIGN (proven pattern, internal note): The Sims and Stardew Valley open a fridge or chest only while its menu is
-- up and shut it the moment you step away; that is the rule King asked for.
--
-- PERFORMANCE: nothing per frame while no box is open. Noting a box happens when the loot window changes what it shows
-- (one sprite-name lookup). While boxes are noted, one check every 30 ticks walks that short list (48 at most).
--
-- UNVERIFIED IN THE ENGINE: that setValue + PZAPI.ModOptions:save() at OnGameStart keeps the option ticked after the
-- Options screen reloads ModOptions.ini; that IsoObject:isHighlighted() with no player number reads the loot window's
-- highlight (the Workshop mod relies on it); require("OAC_SpriteData") returning the mod's table to a second mod.

EmpireContainerClose = EmpireContainerClose or {}
local C = EmpireContainerClose
C.FORCE_AUTO_CLOSE = (C.FORCE_AUTO_CLOSE ~= false)
C.SWEEP_TICKS = C.SWEEP_TICKS or 30
C.MAX = C.MAX or 48
local TAG = "[EmpireContainerClose] "

local watched = {}     -- list of IsoObjects the loot window showed, oldest first
C._watched = watched
local ticking, tickCount = false, 0
C.closedFar = 0

local SD, U = nil, nil
local function mods()
    if SD == nil then
        local ok, sd = pcall(require, "OAC_SpriteData")
        SD = (ok and type(sd) == "table" and type(sd.getSpriteDataByOriginalSprite) == "function") and sd or false
        local ok2, u = pcall(require, "OAC_Utils")
        U = (ok2 and type(u) == "table" and type(u.replaceAllObjectsBySprite) == "function") and u or false
    end
    return SD, U
end
C._mods = mods
function C._reset() SD, U = nil, nil end

local function present() return type(OAC) == "table" and type(OAC.options) == "table" end

local function dataOf(obj)
    local sd = mods()
    if not sd or not obj or not obj.getSprite then return nil end
    local spr = obj:getSprite()
    if not spr then return nil end
    local name = spr:getName()
    if not name then return nil end
    return sd.getSpriteDataByOriginalSprite(name), name
end

local function isOpenName(d, name)
    return name ~= d.originalSprite and (name == d.openSprite or name == d.openSprite2 or name == d.openSprite3
        or name == d.openSprite4PostFlag)
end

local function autoCloseOn(obj, d)
    local md = obj:getModData()
    if md and md.forceAutoClose then return true end
    if d.autoClosed then return true end
    local o = OAC.options.autoClose
    return o ~= nil and o.getValue ~= nil and o:getValue() == true
end

-- still standing on its square (picked up, destroyed or unloaded boxes drop out)
local function inWorld(obj)
    local sq = obj:getSquare()
    if not sq then return nil end
    local objs = sq:getObjects()
    if objs and objs.indexOf and objs:indexOf(obj) < 0 then return nil end
    return sq
end

-- the mod's own close, for one single-tile box (OAC_Main OnTick, the not-highlighted branch)
function C.closeOne(obj, d, name, sq)
    local _, u = mods()
    if not u then return false end
    u.replaceAllObjectsBySprite(sq, name, d.originalSprite)
    if d.openSprite4PostFlag and u.isModActivated and u.isModActivated("P4PostFlag") and ItemPicker then
        ItemPicker.updateOverlaySprite(obj)
    elseif u.restoreOriginalTileOverlay then
        u.restoreOriginalTileOverlay(obj)
    end
    local door = d.doorSprite
    if type(door) == "table" and door.sprite and door.dx and door.dy and u.removeAllObjectsBySprite then
        local dsq = getCell():getGridSquare(sq:getX() + door.dx, sq:getY() + door.dy, sq:getZ())
        if dsq then u.removeAllObjectsBySprite(dsq, door.sprite) end
    end
    local md = obj:getModData()
    if md then md.autoOpened = nil; md.currentState = nil end
    return true
end

-- true = done with it (closed, already shut, gone); false = keep watching
local function check(obj, px, py, pz)
    local sq = inWorld(obj)
    if not sq then return true end
    local d, name = dataOf(obj)
    if not d then return true end
    if not isOpenName(d, name) then
        -- shut (the mod closed it, or it never opened): done once nothing highlights it
        return not obj:isHighlighted()
    end
    if obj:isHighlighted() then return false end
    if sq:getZ() == pz and math.abs(sq:getX() - px) <= 2 and math.abs(sq:getY() - py) <= 2 then
        return false -- inside the mod's 5x5 look: it closes it itself, with its sound
    end
    if d.pairedOffsets then return true end -- two-tile wardrobe: the mod closes both halves when you pass
    if not autoCloseOn(obj, d) then return true end
    if C.closeOne(obj, d, name, sq) then C.closedFar = C.closedFar + 1 end
    return true
end

local function sweep()
    local p = getSpecificPlayer(0)
    local psq = p and p:getSquare()
    if not psq then return end
    local px, py, pz = psq:getX(), psq:getY(), psq:getZ()
    local keep = {}
    for _, obj in ipairs(watched) do
        local ok, done = pcall(check, obj, px, py, pz)
        if ok and not done then keep[#keep + 1] = obj end
    end
    for i = #watched, 1, -1 do watched[i] = nil end
    for i, o in ipairs(keep) do watched[i] = o end
end
C._sweep = sweep

local function onTick()
    tickCount = tickCount + 1
    if tickCount < C.SWEEP_TICKS then return end
    tickCount = 0
    sweep()
    if #watched == 0 and ticking then
        Events.OnTick.Remove(onTick)
        ticking = false
    end
end
C._onTick = onTick
function C._ticking() return ticking end

function C.watch(obj)
    if not present() or not obj then return false end
    if not instanceof(obj, "IsoObject") or instanceof(obj, "IsoPlayer") or instanceof(obj, "IsoDeadBody") then return false end
    if not dataOf(obj) then return false end
    for _, o in ipairs(watched) do if o == obj then return false end end
    watched[#watched + 1] = obj
    if #watched > C.MAX then table.remove(watched, 1) end -- the oldest closes when you pass it
    if not ticking then
        tickCount = 0
        Events.OnTick.Add(onTick)
        ticking = true
    end
    return true
end

-- note the box the loot window shows, whenever it changes what it shows (never per frame)
local function noteFrom(page)
    if page and not page.onCharacter and page.inventory and page.inventory.getParent then
        local parent = page.inventory:getParent()
        if parent then C.watch(parent) end
    end
end
C._noteFrom = noteFrom

if type(ISInventoryPage) == "table" and not C._wrapped then
    for _, fname in ipairs({ "setNewContainer", "selectContainer", "refreshBackpacks" }) do
        local orig = ISInventoryPage[fname]
        if type(orig) == "function" then
            ISInventoryPage[fname] = function(self, ...)
                local r = orig(self, ...)
                pcall(noteFrom, self)
                return r
            end
        end
    end
    C._wrapped = true
end

function C.forceAutoClose()
    if not C.FORCE_AUTO_CLOSE or not present() then return false end
    local o = OAC.options.autoClose
    if not o or not o.getValue or not o.setValue then return false end
    if o:getValue() == true then return false end
    o:setValue(true)
    if PZAPI and PZAPI.ModOptions and PZAPI.ModOptions.save then pcall(function() PZAPI.ModOptions:save() end) end
    print(TAG .. "ticked Open All Containers' Auto close (it was off, so opened boxes never closed) and saved it")
    return true
end

Events.OnGameStart.Add(function()
    pcall(C.forceAutoClose)
    print(TAG .. "loaded: Open All Containers " .. (present() and "found" or "not loaded")
        .. ", auto close " .. tostring(present() and OAC.options.autoClose and OAC.options.autoClose:getValue())
        .. ", sprite data " .. tostring(mods() and true or false))
end)
