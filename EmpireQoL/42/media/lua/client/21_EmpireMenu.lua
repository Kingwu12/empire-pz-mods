-- Empire QoL :: 21_EmpireMenu.lua  (28 Nov 2026, B42.22)
-- King: "make a better one... same for base and everything... is it possible for you to create menus and good UIs".
-- One window that holds every Empire feature as a labelled button, so nothing needs a numpad key you forgot
-- or a right-click submenu you have to hunt for. The keys still work; each button shows its key.
--
--   Numpad 0   opens / closes the Empire menu          Right-click the ground > "Empire: Menu"
--
--   Travel      Travel window (coordinates, saved places)   Go Home (the Base waypoint)
--   Base        Sort the base now     Storage overview (every box: tag, fill, PRIMARY, retag)     Make this room the
--               food store (its fridges and food shelves become main homes; 29 Nov 2026)     Find an item...
--               Loot nearby corpses     Top off magazines
--               Auto-chores ON/OFF (the 10-minute beat: unload the truck, sort, loot, farm, production)
--               Horde nights ON/OFF and Horde night: tonight (real zombies drawn to the base by sound; 1 Dec 2026)
--   Base zone   Set the base here (flood-fills the walled area you stand in)     Show / Hide the outline
--               Base yard: 6 tiles / 10 / 3 / off (how far the base reaches outdoors; 30 Nov 2026)
--   Vehicle     Unload it into the base   FIX it   Quick repair   Quick replace   Unstick   Check   Delete (press twice)
--   Cheats      Item list     Spawn a vehicle     Zombies attack my walls ON/OFF
--               Clear this room of furniture (asks first; right-click furniture for pick up / remove one piece)
--
-- Pattern: the command-palette / quick-actions panel of mod menus (a short grouped list of verbs with their
-- keys written on the button), two columns so the whole thing is one screen. State buttons (auto-chores, walls)
-- re-label themselves in place and keep the window open; action buttons close it and run.
--
-- Everything it calls is a public entry the features already had or got for this menu: EmpireSortAll.run,
-- EmpireSortAll.openOverview, EmpireQoL_Vacuum, EmpireQoL_TopOffMags, EmpireQoL_FindPrompt, EmpireBaseStorage.open, EmpireAutoChores.toggle, EmpireZonesPaint,
-- EmpireCheats, EmpireVehicleCheck, EmpireFurniture, EmpireWaypoints, EmpireHordeNight. A feature that is not installed shows its
-- button greyed out.
-- PERFORMANCE: nothing per frame; the window removes itself from the UI manager when closed.

if not (ISCollapsableWindow and ISButton and ISLabel and getTextManager) then
    print("[EmpireQoL] Empire menu: UI classes missing, window not installed")
    return
end

EmpireMenu = EmpireMenu or {}
local M = EmpireMenu
local TAG = "[EmpireMenu] "

EmpireMenuUI = ISCollapsableWindow:derive("EmpireMenuUI")
local UI = EmpireMenuUI

local FONT = UIFont.Small
local FONT_HGT = getTextManager():getFontHeight(FONT)
local PAD = 10
local BTN_H = FONT_HGT + 10
local GAP = 6
local WIN_W = 480

local function player0()
    local p = getSpecificPlayer(0)
    if p and not p:isDead() then return p end
    return nil
end

local function has(name) return type(_G[name]) == "function" end

local function choresOn()
    local on = true
    pcall(function() on = EmpireAutoChores.state.on end)
    return on
end

-- ---------- what the buttons are ----------
-- label: string or function -> string. run(player). keep: stay open afterwards. ok(): false greys it out.
-- the vehicle you sit in, else the one beside you (vanilla's interact pick); says so when there is none
local function besideVeh(p)
    local veh = nil
    pcall(function() veh = p:getVehicle() end)
    if not veh then pcall(function() veh = ISVehicleMenu.getVehicleToInteractWith(p) end) end
    if not veh then pcall(function() p:Say("No vehicle beside me.") end) end
    return veh
end
-- THE YARD button (30 Nov 2026): cycles 6 -> 10 -> 3 -> off tiles of outdoor base around the painted base
local function yardLabel()
    local n = 0
    pcall(function() n = tonumber(EmpireZones.yard()) or 0 end)
    return n > 0 and ("Base yard: " .. n .. " tiles") or "Base yard: off"
end
local function yardStep(p)
    local n = EmpireZones.nextYard()
    local msg = (tonumber(n) or 0) > 0 and ("The base now reaches " .. n .. " tiles outdoors (ground floor)")
        or "The base is the painted tiles only now (no yard)"
    print(TAG .. msg)
    pcall(function() HaloTextHelper.addTextWithArrow(p, msg, "[br/]", false, HaloTextHelper.getColorGreen()) end)
    -- the crew's base area follows the new yard now, not at the next ten-minute check
    if EmpireCrewBase and type(EmpireCrewBase.resync) == "function" then
        local ok, err = pcall(EmpireCrewBase.resync, p)
        if not ok then print(TAG .. "crew area resync failed: " .. tostring(err)) end
    end
end
-- run on the next tick, outside the button click (quick repair reuses vanilla's context-menu singleton)
local function nextTick(fn)
    local once
    once = function() Events.OnTick.Remove(once); pcall(fn) end
    Events.OnTick.Add(once)
end
local function onVeh(fnName)
    return function(p)
        local v = besideVeh(p)
        if v then nextTick(function() _G[fnName](p, v) end) end
    end
end

local SECTIONS = {
    { title = "Travel", items = {
        { label = "Travel window   [Numpad 1]",
          ok = function() return EmpireWaypoints ~= nil and EmpireWaypoints.openUI ~= nil end,
          run = function(p) EmpireWaypoints.openUI(p) end },
        { label = "Save a waypoint here...",
          ok = function() return EmpireWaypoints ~= nil and EmpireWaypoints.askSaveHere ~= nil end,
          run = function(p) EmpireWaypoints.askSaveHere(p) end },
        { label = "Home / Back   [Shift+Numpad 1]",
          ok = function() return EmpireWaypoints ~= nil end,
          run = function(p) EmpireWaypoints.homeOrBack(p) end },
    } },
    { title = "Base", items = {
        { label = "Sort the base   [Numpad 3]",
          ok = function() return EmpireSortAll ~= nil and EmpireSortAll.run ~= nil end,
          run = function(p) EmpireSortAll.run(p) end },
        -- the heavy pass: every kind laid out again, same items together (King, 30 Nov 2026)
        { label = "Reorganize the whole base",
          ok = function() return EmpireSortAll ~= nil and EmpireSortAll.reorganize ~= nil end,
          run = function(p) EmpireSortAll.reorganize(p) end },
        -- rounds into boxes, boxes into cartons, cartons into crates, 200 loose kept per calibre (King, 1 Dec 2026)
        { label = "Pack ammo (boxes, cartons, crates)",
          ok = function() return EmpireSortAll ~= nil and EmpireSortAll.packAmmo ~= nil end,
          run = function(p) EmpireSortAll.packAmmo(p) end },
        { label = "Storage overview (boxes, tags, fill)",
          ok = function() return EmpireSortAll ~= nil and EmpireSortAll.openOverview ~= nil end,
          run = function(p) EmpireSortAll.openOverview(p) end },
        { label = "Make this room the food store",
          ok = function() return EmpireSortAll ~= nil and EmpireSortAll.makeFoodStore ~= nil end,
          run = function(p) EmpireSortAll.makeFoodStore(p) end },
        { label = "Base storage: take, drop  [Numpad 2]",
          ok = function() return EmpireBaseStorage ~= nil and EmpireBaseStorage.open ~= nil end,
          run = function(p) EmpireBaseStorage.open(p) end },
        { label = "Find an item nearby (lights boxes)", ok = function() return has("EmpireQoL_FindPrompt") end,
          run = function() EmpireQoL_FindPrompt() end },
        { label = "Loot corpses   [Numpad 7]", ok = function() return has("EmpireQoL_Vacuum") end,
          run = function() EmpireQoL_Vacuum(nil) end },
        { label = "Top off mags   [Numpad 8]", ok = function() return has("EmpireQoL_TopOffMags") end,
          run = function() EmpireQoL_TopOffMags() end },
        { label = "Crew area = Empire base",
          ok = function() return has("EmpireQoL_CrewAutoBase") and EmpireCrewBase ~= nil and EmpireCrewBase.ready() end,
          run = function(p) EmpireQoL_CrewAutoBase(p) end },
        { label = "Label my boxes for the crew",
          ok = function() return has("EmpireQoL_CrewLabelBoxes") and EmpireCrewQoL ~= nil and EmpireCrewQoL.crewReady() end,
          run = function(p) EmpireQoL_CrewLabelBoxes(p) end },
        -- 30 Nov: one click for guns, ammo, armour, a bag and a melee weapon (61_CrewGear runs the old arm step first)
        { label = "Gear up the crew",
          ok = function() return has("EmpireQoL_CrewGearUp") and EmpireCrewGear ~= nil and EmpireCrewGear.ready() end,
          run = function(p) EmpireQoL_CrewGearUp(p) end },
        { label = "Give the crew jobs",
          ok = function() return has("EmpireQoL_CrewAutoJobs") and EmpireCrewJobs ~= nil and EmpireCrewJobs.ready() end,
          run = function(p) EmpireQoL_CrewAutoJobs(p) end },
        { label = function() return "Crew auto jobs: " .. ((EmpireCrewJobs and EmpireCrewJobs.isAuto()) and "ON" or "OFF") end, keep = true,
          ok = function() return EmpireCrewJobs ~= nil and EmpireCrewJobs.setAuto ~= nil and EmpireCrewJobs.ready() end,
          run = function() EmpireCrewJobs.setAuto(not EmpireCrewJobs.isAuto()) end },
        { label = function() return "Crew farm: auto " .. ((EmpireCrewFarmAuto and EmpireCrewFarmAuto.isAuto()) and "ON" or "OFF") end, keep = true,
          ok = function() return EmpireCrewFarmAuto ~= nil and EmpireCrewFarmAuto.setAuto ~= nil and EmpireCrewFarmAuto.ready() end,
          run = function() EmpireCrewFarmAuto.setAuto(not EmpireCrewFarmAuto.isAuto()) end },
        { label = function() return "Auto-chores: " .. (choresOn() and "ON" or "OFF") .. "   [Numpad 5]" end, keep = true,
          ok = function() return EmpireAutoChores ~= nil and EmpireAutoChores.toggle ~= nil end,
          run = function() EmpireAutoChores.toggle() end },
        -- horde nights (1 Dec 2026, 74_HordeNight): every 4-6 days real zombies are drawn to the base by sound, never spawned.
        -- The toggle re-labels in place (OFF stops a running horde at once); "tonight" closes the menu and warns in game.
        { label = function()
              return (EmpireHordeNight and EmpireHordeNight.menuLabel) and EmpireHordeNight.menuLabel() or "Horde nights"
          end, keep = true,
          ok = function() return EmpireHordeNight ~= nil and EmpireHordeNight.toggle ~= nil and EmpireHordeNight.ready() end,
          run = function(p) EmpireHordeNight.toggle(p) end },
        { label = "Horde night: tonight",
          ok = function() return EmpireHordeNight ~= nil and EmpireHordeNight.tonight ~= nil and EmpireHordeNight.canTonight() end,
          run = function(p) EmpireHordeNight.tonight(p) end },
    } },
    { title = "Base zone (stand inside a building or a walled yard first)", items = {
        { label = function()
              local has_ = EmpireZonesPaint and EmpireZonesPaint.baseZone and EmpireZonesPaint.baseZone()
              return has_ and "Add this building / area to the base" or "Set the base here"
          end,
          ok = function() return EmpireZonesPaint ~= nil and EmpireZonesPaint.autoDetect ~= nil end, keep = true,
          run = function(p) EmpireZonesPaint.autoDetect(0) end },
        { label = "Show the outline", keep = true,
          ok = function() return EmpireZonesPaint ~= nil and EmpireZonesPaint.baseZone ~= nil and EmpireZonesPaint.baseZone() ~= nil end,
          run = function() EmpireZonesPaint.show(0) end },
        { label = "Hide the outline", keep = true,
          ok = function() return EmpireZonesPaint ~= nil and EmpireZonesPaint.hide ~= nil end,
          run = function() EmpireZonesPaint.hide(0) end },
        -- 30 Nov: how far the base reaches outdoors (EmpireZones_Core EZ.yard); the crew's area follows it
        { label = function() return yardLabel() end, keep = true,
          ok = function() return EmpireZones ~= nil and EmpireZones.nextYard ~= nil and EmpireZones.yard ~= nil end,
          run = function(p) yardStep(p) end },
    } },
    { title = "Vehicle (the one you sit in or stand beside)", items = {
        { label = "Unload it into the base",
          ok = function() return EmpireSortAll ~= nil and EmpireSortAll.transferVehicle ~= nil end,
          run = function(p) local v = besideVeh(p); if v then EmpireSortAll.transferVehicle(p, v) end end },
        { label = "Haul the building into it", ok = function() return has("EmpireQoL_HaulBuilding") end,
          run = function(p) EmpireQoL_HaulBuilding(p) end },
        { label = "Move load to the other car", ok = function() return has("EmpireQoL_MoveVehicleLoad") and has("EmpireQoL_VehiclesBeside") end,
          run = function(p)
              local a, b = EmpireQoL_VehiclesBeside(p)
              if a and b then EmpireQoL_MoveVehicleLoad(p, a, b)
              else HaloTextHelper.addTextWithArrow(p, "Park two vehicles next to you first", "[br/]", false, HaloTextHelper.getColorRed()) end
          end },
        { label = "FIX it (replace + repair from base)", ok = function() return has("EmpireQoL_FixVehicle") end,
          run = onVeh("EmpireQoL_FixVehicle") },
        { label = "Quick repair from base", ok = function() return has("EmpireQoL_QuickRepair") end,
          run = onVeh("EmpireQoL_QuickRepair") },
        { label = "Quick replace from base spares", ok = function() return has("EmpireQoL_QuickReplace") end,
          run = onVeh("EmpireQoL_QuickReplace") },
        { label = "Unstick it (lift + upright)", ok = function() return has("EmpireQoL_Unstick") end,
          run = function(p) EmpireQoL_Unstick(p) end },
        { label = "Check it (weight, power)",
          ok = function() return EmpireVehicleCheck ~= nil and EmpireVehicleCheck.checkNearest ~= nil end,
          run = function(p) EmpireVehicleCheck.checkNearest(p) end },
        { label = "Delete it (press twice)", keep = true,
          ok = function() return EmpireCheats ~= nil and EmpireCheats.deleteNearest ~= nil end,
          run = function(p) EmpireCheats.deleteNearest(p) end },
    } },
    { title = "Cheats", items = {
        { label = "Item list   [Numpad 4]",
          ok = function() return EmpireCheats ~= nil and EmpireCheats.openItems ~= nil end,
          run = function() EmpireCheats.openItems() end },
        { label = "Spawn furniture by name...",
          ok = function() return EmpireCheats ~= nil and EmpireCheats.askFurniture ~= nil end,
          run = function(p) EmpireCheats.askFurniture(p) end },
        { label = "Spawn vehicle   [Numpad 6]",
          ok = function() return EmpireCheats ~= nil and EmpireCheats.openVehicles ~= nil end,
          run = function() EmpireCheats.openVehicles() end },
        { label = function()
              local cur = EmpireCheats and EmpireCheats.thumpOn and EmpireCheats.thumpOn()
              if cur == nil then return "Zombies and my walls" end
              return cur and "Zombies attack my walls: ON (click: stop)" or "Zombies leave my walls alone: ON (click: undo)"
          end, keep = true,
          ok = function() return EmpireCheats ~= nil and EmpireCheats.thumpOn ~= nil and EmpireCheats.thumpOn() ~= nil end,
          run = function(p) EmpireCheats.toggleThump(p) end },
        { label = function()
              local on = EmpireCheats and EmpireCheats.easyAimOn and EmpireCheats.easyAimOn()
              return on and "Easy aim: ON (click: normal shooting)" or "Easy aim: OFF (click: guns hit 80%+)"
          end, keep = true,
          ok = function() return EmpireCheats ~= nil and EmpireCheats.toggleEasyAim ~= nil end,
          run = function(p) EmpireCheats.toggleEasyAim(p) end },
        { label = "Clear this room of furniture",
          ok = function() return EmpireFurniture ~= nil and EmpireFurniture.askClear ~= nil end,
          run = function(p) EmpireFurniture.askClear(p, p:getSquare()) end },
    } },
}
M.SECTIONS = SECTIONS

-- ---------- window ----------

local function titleOf(item)
    if type(item.label) == "function" then
        local ok, t = pcall(item.label)
        return ok and t or "?"
    end
    return item.label
end

local function itemOk(item)
    if not item.ok then return true end
    local ok, r = pcall(item.ok)
    return ok and r and true or false
end

function UI:createChildren()
    ISCollapsableWindow.createChildren(self)
    -- wide enough that no two-column label is clipped
    local half = math.floor((WIN_W - PAD * 3) / 2)
    for _, sec in ipairs(SECTIONS) do
        for i, item in ipairs(sec.items) do
            if not (i == #sec.items and i % 2 == 1) then
                half = math.max(half, getTextManager():MeasureStringX(FONT, titleOf(item)) + 24)
            end
        end
    end
    self:setWidth(half * 2 + PAD * 3)
    local x = PAD
    local w = self.width - PAD * 2
    local y = self:titleBarHeight() + PAD
    self.buttons = {}
    for _, sec in ipairs(SECTIONS) do
        local l = ISLabel:new(x, y, BTN_H, sec.title, 0.75, 0.75, 0.75, 1, FONT, true)
        l:initialise(); l:instantiate()
        self:addChild(l)
        y = y + BTN_H
        for i, item in ipairs(sec.items) do
            local col = (i - 1) % 2
            local bx = x + col * (half + PAD)
            local bw = half
            if i == #sec.items and col == 0 then bw = w end      -- a lone last button takes the whole row
            local b = ISButton:new(bx, y, bw, BTN_H, titleOf(item), self, UI.onItem)
            b:initialise(); b:instantiate()
            b.borderColor = { r = 1, g = 1, b = 1, a = 0.1 }
            b.item = item
            self:addChild(b)
            self.buttons[#self.buttons + 1] = b
            if col == 1 or i == #sec.items then y = y + BTN_H + GAP end
        end
        y = y + PAD - GAP
    end
    local hint = ISLabel:new(x, y, BTN_H, "Numpad keys still work too (NumLock ON).", 0.6, 0.6, 0.6, 1, FONT, true)
    hint:initialise(); hint:instantiate()
    self:addChild(hint)
    y = y + BTN_H
    self.closeBtn = ISButton:new(x, y, w, BTN_H, "Close", self, UI.close)
    self.closeBtn:initialise(); self.closeBtn:instantiate()
    self.closeBtn.borderColor = { r = 1, g = 1, b = 1, a = 0.1 }
    self.closeBtn:enableCancelColor()
    self:addChild(self.closeBtn)
    y = y + BTN_H + PAD
    self:setHeight(y)
    self:refresh()
end

function UI:refresh()
    for _, b in ipairs(self.buttons or {}) do
        b:setTitle(titleOf(b.item))
        b:setEnable(itemOk(b.item))
    end
end

function UI:onItem(button)
    local item = button and button.item
    if not item then return end
    local p = player0()
    if not p then return end
    if not item.keep then self:close() end
    local ok, err = pcall(item.run, p)
    if not ok then print(TAG .. "button '" .. tostring(titleOf(item)) .. "' failed: " .. tostring(err)) end
    if item.keep and UI.instance == self then self:refresh() end
end

function UI:close()
    self:setVisible(false)
    self:removeFromUIManager()
    if UI.instance == self then UI.instance = nil end
end

function UI:new(x, y, playerNum)
    local o = ISCollapsableWindow.new(self, x, y, WIN_W, 600)
    o.playerNum = playerNum or 0
    o.title = "Empire Menu"
    o:setResizable(false)
    return o
end

function M.open(player)
    if UI.instance then pcall(function() UI.instance:close() end) end
    local pn = 0
    pcall(function() pn = player and player:getPlayerNum() or 0 end)
    local ok, err = pcall(function()
        local win = UI:new(0, 0, pn)
        win:initialise()
        win:addToUIManager()
        local x, y = 100, 60
        pcall(function()
            x = getPlayerScreenLeft(pn) + (getPlayerScreenWidth(pn) - win.width) / 2
            y = getPlayerScreenTop(pn) + math.max(10, (getPlayerScreenHeight(pn) - win.height) / 2)
        end)
        win:setX(x); win:setY(y)
        win:bringToTop()
        UI.instance = win
    end)
    if not ok then print(TAG .. "could not open the window: " .. tostring(err)); return false end
    return true
end

function M.toggle(player)
    if UI.instance and UI.instance:isVisible() then UI.instance:close(); return false end
    return M.open(player)
end

-- ---------- Numpad 0 and the right-click entry ----------

Events.OnKeyPressed.Add(function(key)
    local k0 = 82   -- lwjgl KEY_NUMPAD0
    pcall(function() if Keyboard and Keyboard.KEY_NUMPAD0 then k0 = Keyboard.KEY_NUMPAD0 end end)
    if key ~= k0 then return end
    local p = player0()
    if p then pcall(M.toggle, p) end
end)

-- Right-click rows this menu now holds (King, 29 Nov 2026: "instead of having all that empire things inside the
-- right click menu... just have and organize most into that empire menu"). The features still add them, so each
-- works without this menu; this handler is added at game start, after theirs, and takes them back out. Rows that
-- act on what you clicked stay: a box's storage tags, production, furniture pieces, a sink, a safe, the zone
-- tools on a clicked tile, NPCs, and the map's travel-here.
M.MOVED = { "Empire: Cheats", "Empire: Travel", "Empire: Check vehicle", "Empire: Unstick vehicle",
    "Empire: Quick repair from base", "Empire: FIX vehicle", "Empire: Quick replace from base spares",
    "Empire: Transfer loot to base" }
function M.pruneContext(context)
    local drop = {}
    pcall(function()
        for _, o in pairs(context.options or {}) do
            local name = type(o) == "table" and o.name
            if type(name) == "string" then
                for _, pre in ipairs(M.MOVED) do
                    if name:sub(1, #pre) == pre then drop[#drop + 1] = name; break end
                end
            end
        end
    end)
    for _, name in ipairs(drop) do pcall(function() context:removeOptionByName(name) end) end
    return #drop
end
Events.OnGameStart.Add(function()
    Events.OnFillWorldObjectContextMenu.Add(function(playerNum, context, worldobjects, test)
        if test then return end
        M.pruneContext(context)
    end)
end)

Events.OnFillWorldObjectContextMenu.Add(function(playerNum, context, worldobjects, test)
    if test then return end
    local p = getSpecificPlayer(playerNum)
    if not p or p:isDead() then return end
    context:addOption("Empire: Menu (Numpad 0)", p, M.open)
end)

print("[EmpireQoL] Empire menu loaded: Numpad 0 = every Empire feature in one window")
