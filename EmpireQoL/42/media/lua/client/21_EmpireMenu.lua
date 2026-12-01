-- Empire QoL :: 21_EmpireMenu.lua  (28 Nov 2026, B42.22; laid out again 1 Dec 2026)
-- King: "make a better one... same for base and everything... is it possible for you to create menus and good UIs".
-- King, 1 Dec 2026: "the empire menu is getting hectic and large can we do some improvements to the UI? like for
--   example one idea is just the base zone hide and show outline we can just make toggle right? and just make it all
--   nicer... and maybe wide as well?"
-- One window that holds every Empire feature, so nothing needs a numpad key you forgot or a right-click submenu you
-- have to hunt for. The keys still work; a button with a key shows it.
--
--   Numpad 0   opens / closes the Empire menu          Right-click the ground > "Empire: Menu"
--
--   SWITCHES (top strip, lit green when on, the menu stays open): Auto-chores, Crew auto jobs, Crew farm auto, Crew
--     pipelines, Crew hands off, Horde nights, Base outline (one switch: was Show / Hide), Base yard (6 / 10 / 3 tiles /
--     off), Easy aim, Zombies attack walls.
--   ACTIONS in four columns (the menu closes and the action runs, unless it is a base-zone step):
--     Base      Sort, Reorganize, Pack ammo, Storage overview, Base storage, Food store room, Set the base here /
--               Add this area, Horde night tonight
--     Crew      Best jobs, Gear up, Label boxes, Crew area = Empire base, Crew economy; You: Find an item,
--               Loot corpses, Top off mags
--     Vehicle   Unload, Haul the building, Move the load, FIX, Quick repair, Quick replace, Unstick, Place trailer,
--               Check, Delete
--     Travel    Travel window, Save a waypoint, Home / Back; Cheats: Item list, Spawn vehicle, Spawn furniture,
--               Clear this room
--   Short labels; what a button does is in its hover tip. Buttons that delete or clear things are tinted red.
--
-- DESIGN: a phone's quick-settings panel (on/off tiles that light up, kept apart from one-shot actions), an options
--   screen of "Name: ON" toggle buttons in a grid, and a shortcut bar where a lit button means the thing is on. Wide
--   and short so it fits a 1080p screen without scrolling.
--
-- Everything it calls is a public entry the features already had: EmpireSortAll, EmpireBaseStorage,
-- EmpireAutoChores, EmpireZonesPaint, EmpireZones, EmpireCrewJobs, EmpireCrewFarmAuto, EmpireCrewWork, EmpireCrewHandsOff,
-- EmpireCheats, EmpireVehicleCheck, EmpireFurniture, EmpireWaypoints, EmpireHordeNight and the EmpireQoL_* functions. A
-- feature that is not installed shows its button greyed out.
-- PERFORMANCE: nothing per frame; the window removes itself from the UI manager when closed.
-- UNVERIFIED in game: the look (colours, tooltips, widths) has only been laid out in the mock test, never seen.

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
local TILE_H = FONT_HGT + 14
local GAP = 6
local COLS = 4
local MIN_COL_W = 190
local CLOSE_W = 120

-- button colours (ISButton fields): a switch that is on, one that is off, a button that deletes or clears things
local ON_BG     = { r = 0.13, g = 0.42, b = 0.20, a = 0.95 }
local ON_HOVER  = { r = 0.19, g = 0.55, b = 0.27, a = 1.00 }
local OFF_BG    = { r = 0.00, g = 0.00, b = 0.00, a = 0.80 }
local OFF_HOVER = { r = 0.30, g = 0.30, b = 0.30, a = 1.00 }
local RED_BG    = { r = 0.40, g = 0.10, b = 0.10, a = 0.70 }
local RED_HOVER = { r = 0.58, g = 0.16, b = 0.16, a = 1.00 }
local BORDER    = { r = 1, g = 1, b = 1, a = 0.10 }
M.COLOURS = { on = ON_BG, off = OFF_BG, red = RED_BG }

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

-- the vehicle you sit in, else the one beside you (vanilla's interact pick); says so when there is none
local function besideVeh(p)
    local veh = nil
    pcall(function() veh = p:getVehicle() end)
    if not veh then pcall(function() veh = ISVehicleMenu.getVehicleToInteractWith(p) end) end
    if not veh then pcall(function() p:Say("No vehicle beside me.") end) end
    return veh
end
-- THE YARD switch (30 Nov 2026): cycles 6 -> 10 -> 3 -> off tiles of outdoor base around the painted base
local function yardN()
    local n = 0
    pcall(function() n = tonumber(EmpireZones.yard()) or 0 end)
    return n
end
local function yardLabel()
    local n = yardN()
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
-- THE OUTLINE switch (1 Dec 2026): one button for the old Show / Hide pair. EmpireZonesPaint.isShown says whether
-- the outline is lit; an older EmpireZones without it falls back to what this menu last did.
local outlineLit = false
local function outlineOn()
    if EmpireZonesPaint and type(EmpireZonesPaint.isShown) == "function" then
        local ok, r = pcall(EmpireZonesPaint.isShown)
        if ok then return r == true end
    end
    return outlineLit
end
local function outlineFlip()
    if outlineOn() then EmpireZonesPaint.hide(0); outlineLit = false
    else outlineLit = EmpireZonesPaint.show(0) ~= false end
end
-- horde nights: 74_HordeNight's label is "Horde nights: ON (next: day 9, in 4 days)"; the tile shows the part before
-- the bracket and the tip the rest
local function hordeFull()
    local t = "Horde nights"
    pcall(function() if EmpireHordeNight.menuLabel then t = EmpireHordeNight.menuLabel() or t end end)
    return t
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

-- ---------- what the buttons are ----------
-- A switch: label (string, shown as "label: ON/OFF") or a label function, on() -> true / false / nil, run(player),
-- ok() -> false greys it out, tip (string or function). Switches keep the menu open.
-- An action: label, run(player), ok(), tip, keep (stay open), red (deletes or clears things).
local SWITCHES = {
    { label = "Auto-chores", key = "Num 5", on = choresOn,
      tip = "The 10-minute beat: unload the truck, sort, loot, farm and production.",
      ok = function() return EmpireAutoChores ~= nil and EmpireAutoChores.toggle ~= nil end,
      run = function() EmpireAutoChores.toggle() end },
    { label = "Crew auto jobs", on = function() return EmpireCrewJobs.isAuto() == true end,
      tip = "Every hour, crew relaxing at the base get a job (their trade first).",
      ok = function() return EmpireCrewJobs ~= nil and EmpireCrewJobs.setAuto ~= nil and EmpireCrewJobs.ready() end,
      run = function() EmpireCrewJobs.setAuto(not EmpireCrewJobs.isAuto()) end },
    { label = "Crew farm auto", on = function() return EmpireCrewFarmAuto.isAuto() == true end,
      tip = "The crew farmers plant and harvest the Empire farm fields on their own.",
      ok = function() return EmpireCrewFarmAuto ~= nil and EmpireCrewFarmAuto.setAuto ~= nil and EmpireCrewFarmAuto.ready() end,
      run = function() EmpireCrewFarmAuto.setAuto(not EmpireCrewFarmAuto.isAuto()) end },
    -- 1 Dec 2026: crew pipelines (75_CrewWork): makers take their inputs from base storage
    { label = "Crew pipelines", on = function() return EmpireCrewWork.pipelinesOn() == true end,
      tip = "ON: crew makers take their inputs from base storage (logs, scrap, brass, nitre) and scavengers break junk"
          .. " down. OFF: every crew work line makes its goods from nothing, as before.",
      ok = function() return EmpireCrewWork ~= nil and EmpireCrewWork.togglePipelines ~= nil and EmpireCrewWork.pipelinesOn ~= nil
          and (EmpireCrewWork.ready == nil or EmpireCrewWork.ready()) end,
      run = function(p) EmpireCrewWork.togglePipelines(p) end },
    -- 1 Dec 2026: crew hands off (79_CrewHandsOff): the crew's goods filed into the Empire store, crates and pens set up
    { label = "Crew hands off", on = function() return EmpireCrewHandsOff.isAuto() == true end,
      tip = "ON: the crew's goods go into your storage (fresh food to the fridge, meat and fish to the freezer, the rest"
          .. " to its tagged box), and each crew base gets its collection and manure crates, pen keepers, trough roles and"
          .. " manure raking by itself. What you set by hand stays yours. OFF: the crew keep their goods in their own crates.",
      ok = function() return EmpireCrewHandsOff ~= nil and EmpireCrewHandsOff.isAuto ~= nil
          and type(EmpireQoL_CrewHandsOffToggle) == "function" end,
      run = function(p) EmpireQoL_CrewHandsOffToggle(p) end },
    { label = function() return (hordeFull():gsub("%s*%(.*%)%s*$", "")) end,
      on = function() return hordeFull():find(": ON", 1, true) ~= nil end,
      tip = function()
          local extra = hordeFull():match("%((.*)%)%s*$")
          return (extra and ((extra:gsub("^%l", string.upper)) .. ". ") or "")
              .. "Every 4-6 days real zombies from the map are drawn to the base by sound, never spawned. OFF stops a running horde."
      end,
      ok = function() return EmpireHordeNight ~= nil and EmpireHordeNight.toggle ~= nil and EmpireHordeNight.ready() end,
      run = function(p) EmpireHordeNight.toggle(p) end },
    { label = "Base outline", on = outlineOn,
      tip = "Lights the floor of the Empire base (the tiles near you that are loaded).",
      ok = function() return EmpireZonesPaint ~= nil and EmpireZonesPaint.baseZone ~= nil and EmpireZonesPaint.baseZone() ~= nil end,
      run = function() outlineFlip() end },
    -- 30 Nov: how far the base reaches outdoors (EmpireZones_Core EZ.yard); the crew's area follows it
    { label = yardLabel, on = function() return yardN() > 0 end,
      tip = "How far the base reaches outdoors on the ground floor. Click: 6, 10, 3 tiles, off. The crew area follows.",
      ok = function() return EmpireZones ~= nil and EmpireZones.nextYard ~= nil and EmpireZones.yard ~= nil end,
      run = function(p) yardStep(p) end },
    { label = "Easy aim", on = function() return EmpireCheats.easyAimOn() == true end,
      tip = "ON: guns hit 80% or more. OFF: normal shooting.",
      ok = function() return EmpireCheats ~= nil and EmpireCheats.toggleEasyAim ~= nil and EmpireCheats.easyAimOn ~= nil end,
      run = function(p) EmpireCheats.toggleEasyAim(p) end },
    { label = function()
          local cur = nil
          pcall(function() cur = EmpireCheats.thumpOn() end)
          if cur == nil then return "Zombies attack walls" end
          return "Zombies attack walls: " .. (cur and "ON" or "OFF")
      end,
      on = function() return EmpireCheats.thumpOn() == true end,
      tip = "ON: zombies can break your walls, doors and barricades (the save's setting).",
      ok = function() return EmpireCheats ~= nil and EmpireCheats.thumpOn ~= nil and EmpireCheats.thumpOn() ~= nil end,
      run = function(p) EmpireCheats.toggleThump(p) end },
}

-- four columns of { title, items }
local COLUMNS = {
    { { title = "Base", items = {
        { label = "Sort the base   [Num 3]", tip = "Every loose item in the base goes to its tagged box.",
          ok = function() return EmpireSortAll ~= nil and EmpireSortAll.run ~= nil end,
          run = function(p) EmpireSortAll.run(p) end },
        -- the heavy pass: every kind laid out again, same items together (King, 30 Nov 2026)
        { label = "Reorganize the whole base", tip = "Lays every kind out again so the same items sit together. Slow on a big base.",
          ok = function() return EmpireSortAll ~= nil and EmpireSortAll.reorganize ~= nil end,
          run = function(p) EmpireSortAll.reorganize(p) end },
        { label = "Pack ammo", tip = "Every calibre in the base: rounds into boxes, boxes into cartons, cartons into crates. Keeps 40 loose per calibre for your guns.",
          ok = function() return EmpireSortAll ~= nil and EmpireSortAll.packAmmo ~= nil end,
          run = function(p) EmpireSortAll.packAmmo(p) end },
        { label = "Storage overview", tip = "Every box in the base: its tag, how full it is, which is primary. Retag from here.",
          ok = function() return EmpireSortAll ~= nil and EmpireSortAll.openOverview ~= nil end,
          run = function(p) EmpireSortAll.openOverview(p) end },
        { label = "Base storage   [Num 2]", tip = "Take from and drop into any box in the base from one window.",
          ok = function() return EmpireBaseStorage ~= nil and EmpireBaseStorage.open ~= nil end,
          run = function(p) EmpireBaseStorage.open(p) end },
        { label = "This room = food store", tip = "Make this room the food store: its fridges and food shelves become the main homes for food.",
          ok = function() return EmpireSortAll ~= nil and EmpireSortAll.makeFoodStore ~= nil end,
          run = function(p) EmpireSortAll.makeFoodStore(p) end },
        { label = function()
              local has_ = EmpireZonesPaint and EmpireZonesPaint.baseZone and EmpireZonesPaint.baseZone()
              return has_ and "Add this area to the base" or "Set the base here"
          end, keep = true,
          tip = "Stand inside a building or a walled yard first: the walled area you stand in becomes base.",
          ok = function() return EmpireZonesPaint ~= nil and EmpireZonesPaint.autoDetect ~= nil end,
          run = function(p) EmpireZonesPaint.autoDetect(0) end },
        { label = "Horde night: tonight", tip = "A horde starts walking to the base now and arrives around midnight.",
          ok = function() return EmpireHordeNight ~= nil and EmpireHordeNight.tonight ~= nil and EmpireHordeNight.canTonight() end,
          run = function(p) EmpireHordeNight.tonight(p) end },
    } } },
    { { title = "Crew", items = {
        -- 1 Dec 2026: Best jobs (80_CrewPlanner) plans every member's job for the chains; it replaces "Give the crew
        -- jobs" (the hourly Crew auto jobs switch above still gives relaxing crew a job)
        { label = "Best jobs", tip = function()
              if EmpireCrewPlanner ~= nil and EmpireCrewPlanner.open ~= nil then
                  return "Plans every crew member's job for the chains, bottom-up (water and food first), and lists what"
                      .. " you must do for it (an area to draw, a bench to build). One click on Assign all moves everyone."
              end
              return "Best jobs: the job planner isn't loaded (Empire QoL's 80_CrewPlanner)."
          end,
          ok = function() return EmpireCrewPlanner ~= nil and EmpireCrewPlanner.open ~= nil end,
          run = function(p) EmpireCrewPlanner.open(p) end },
        -- 30 Nov: one click for guns, ammo, armour, a bag and a melee weapon (61_CrewGear runs the old arm step first)
        { label = "Gear up the crew", tip = "Guns, ammo, armour, a bag and a melee weapon for each crew member, from base storage.",
          ok = function() return has("EmpireQoL_CrewGearUp") and EmpireCrewGear ~= nil and EmpireCrewGear.ready() end,
          run = function(p) EmpireQoL_CrewGearUp(p) end },
        { label = "Label my boxes for the crew", tip = "Gives your tagged boxes NPC Crew's labels so the crew sorter uses them.",
          ok = function() return has("EmpireQoL_CrewLabelBoxes") and EmpireCrewQoL ~= nil and EmpireCrewQoL.crewReady() end,
          run = function(p) EmpireQoL_CrewLabelBoxes(p) end },
        { label = "Crew area = Empire base", tip = "Redraws the crew's base area from your Empire base and its yard now.",
          ok = function() return has("EmpireQoL_CrewAutoBase") and EmpireCrewBase ~= nil and EmpireCrewBase.ready() end,
          run = function(p) EmpireQoL_CrewAutoBase(p) end },
        { label = "Crew economy", tip = "The crew economy window: who does which job (and assign it), what each makes and uses a day, what is running out, what holds production up and what to bring back.",
          ok = function() return EmpireCrewWork ~= nil and EmpireCrewWork.openReport ~= nil
              and (EmpireCrewWork.ready == nil or EmpireCrewWork.ready()) end,
          run = function(p) EmpireCrewWork.openReport(p) end },
      } },
      { title = "You", items = {
        { label = "Find an item nearby", tip = "Type a name: the boxes nearby that hold it light up.",
          ok = function() return has("EmpireQoL_FindPrompt") end,
          run = function() EmpireQoL_FindPrompt() end },
        { label = "Loot corpses   [Num 7]", tip = "Takes the loot from the corpses around you.",
          ok = function() return has("EmpireQoL_Vacuum") end,
          run = function() EmpireQoL_Vacuum(nil) end },
        { label = "Top off mags   [Num 8]", tip = "Fills every magazine you carry from the rounds you carry.",
          ok = function() return has("EmpireQoL_TopOffMags") end,
          run = function() EmpireQoL_TopOffMags() end },
    } } },
    { { title = "Vehicle (in it or beside it)", items = {
        { label = "Unload it into the base", tip = "Everything in the vehicle goes into base storage.",
          ok = function() return EmpireSortAll ~= nil and EmpireSortAll.transferVehicle ~= nil end,
          run = function(p) local v = besideVeh(p); if v then EmpireSortAll.transferVehicle(p, v) end end },
        { label = "Haul the building into it", tip = "Everything in the building you stand in goes into the vehicle.",
          ok = function() return has("EmpireQoL_HaulBuilding") end,
          run = function(p) EmpireQoL_HaulBuilding(p) end },
        { label = "Move load to the other car", tip = "Park two vehicles next to you: the load moves from one to the other.",
          ok = function() return has("EmpireQoL_MoveVehicleLoad") and has("EmpireQoL_VehiclesBeside") end,
          run = function(p)
              local a, b = EmpireQoL_VehiclesBeside(p)
              if a and b then EmpireQoL_MoveVehicleLoad(p, a, b)
              else HaloTextHelper.addTextWithArrow(p, "Park two vehicles next to you first", "[br/]", false, HaloTextHelper.getColorRed()) end
          end },
        { label = "FIX it from base", tip = "Replaces broken parts from base spares, then repairs the rest.",
          ok = function() return has("EmpireQoL_FixVehicle") end, run = onVeh("EmpireQoL_FixVehicle") },
        { label = "Quick repair from base", tip = "Repairs parts with materials from base storage.",
          ok = function() return has("EmpireQoL_QuickRepair") end, run = onVeh("EmpireQoL_QuickRepair") },
        { label = "Quick replace from spares", tip = "Swaps broken parts for spares kept in base storage.",
          ok = function() return has("EmpireQoL_QuickReplace") end, run = onVeh("EmpireQoL_QuickReplace") },
        { label = "Unstick it", tip = "Lifts the vehicle and sets it upright.",
          ok = function() return has("EmpireQoL_Unstick") end, run = function(p) EmpireQoL_Unstick(p) end },
        { label = "Place trailer", tip = function()
              local why = nil
              pcall(function() why = EmpireTrailerPlace.menuWhy(player0()) end)
              return (why and (why .. ". ") or "") .. "Unhitched trailer within 8 tiles: its outline follows the mouse, green is free. R turns it, left-click places it, right-click or Esc cancels."
          end,
          ok = function() return EmpireTrailerPlace ~= nil and EmpireTrailerPlace.menuWhy ~= nil and EmpireTrailerPlace.menuWhy(player0()) == nil end,
          run = function(p) EmpireTrailerPlace.startNearest(p) end },
        { label = "Check it (weight, power)", tip = "Load weight, engine power and what slows it down.",
          ok = function() return EmpireVehicleCheck ~= nil and EmpireVehicleCheck.checkNearest ~= nil end,
          run = function(p) EmpireVehicleCheck.checkNearest(p) end },
        { label = "Delete it (press twice)", keep = true, red = true, tip = "Removes the vehicle for good. Press twice to confirm.",
          ok = function() return EmpireCheats ~= nil and EmpireCheats.deleteNearest ~= nil end,
          run = function(p) EmpireCheats.deleteNearest(p) end },
    } } },
    { { title = "Travel", items = {
        { label = "Travel window   [Num 1]", tip = "Coordinates and saved places.",
          ok = function() return EmpireWaypoints ~= nil and EmpireWaypoints.openUI ~= nil end,
          run = function(p) EmpireWaypoints.openUI(p) end },
        { label = "Save a waypoint here", tip = "Names this spot and keeps it in the travel window.",
          ok = function() return EmpireWaypoints ~= nil and EmpireWaypoints.askSaveHere ~= nil end,
          run = function(p) EmpireWaypoints.askSaveHere(p) end },
        { label = "Home / Back   [Shift+Num 1]", tip = "To the Empire base, or back to where you were.",
          ok = function() return EmpireWaypoints ~= nil end,
          run = function(p) EmpireWaypoints.homeOrBack(p) end },
      } },
      { title = "Cheats", items = {
        { label = "Item list   [Num 4]", tip = "Spawn any item.",
          ok = function() return EmpireCheats ~= nil and EmpireCheats.openItems ~= nil end,
          run = function() EmpireCheats.openItems() end },
        { label = "Spawn vehicle   [Num 6]", tip = "Spawn any vehicle, with its key.",
          ok = function() return EmpireCheats ~= nil and EmpireCheats.openVehicles ~= nil end,
          run = function() EmpireCheats.openVehicles() end },
        { label = "Spawn furniture...", tip = "Spawn a piece of furniture by name.",
          ok = function() return EmpireCheats ~= nil and EmpireCheats.askFurniture ~= nil end,
          run = function(p) EmpireCheats.askFurniture(p) end },
        { label = "Clear this room", red = true, tip = "Removes the furniture in this room (asks first).",
          ok = function() return EmpireFurniture ~= nil and EmpireFurniture.askClear ~= nil end,
          run = function(p) EmpireFurniture.askClear(p, p:getSquare()) end },
    } } },
}
M.SWITCHES, M.COLUMNS = SWITCHES, COLUMNS

-- ---------- window ----------

local function call(f, ...)
    if type(f) ~= "function" then return nil end
    local ok, r = pcall(f, ...)
    if ok then return r end
    return nil
end

local function switchOn(item) return item.on ~= nil and call(item.on) == true end

local function titleOf(item, isSwitch)
    if type(item.label) == "function" then
        local ok, t = pcall(item.label)
        return ok and t or "?"
    end
    if isSwitch then
        return item.label .. ": " .. (switchOn(item) and "ON" or "OFF") .. (item.key and ("   [" .. item.key .. "]") or "")
    end
    return item.label
end

local function tipOf(item)
    if type(item.tip) == "function" then return call(item.tip) end
    return item.tip
end

local function itemOk(item)
    if not item.ok then return true end
    local ok, r = pcall(item.ok)
    return ok and r and true or false
end

local function addLabel(self, x, y, text, grey)
    local g = grey or 0.75
    local l = ISLabel:new(x, y, BTN_H, text, g, g, g, 1, FONT, true)
    l:initialise(); l:instantiate()
    self:addChild(l)
    return l
end

function UI:addItemButton(x, y, w, h, item, kind)
    local b = ISButton:new(x, y, w, h, titleOf(item, kind == "switch"), self, UI.onItem)
    b:initialise(); b:instantiate()
    b.borderColor = BORDER
    b.item, b.kind = item, kind
    self:addChild(b)
    self.buttons[#self.buttons + 1] = b
    return b
end

-- labels that change while the menu is open: the column width leaves room for the longest form of each
local LONGEST = { "Add this area to the base", "Zombies attack walls: OFF", "Horde nights: OFF", "Base yard: 10 tiles",
    "Auto-chores: OFF   [Num 5]", "Crew farm auto: OFF", "Crew auto jobs: OFF" }

-- one column width for everything: the widest label, never clipped (worked out before the window is made, so the
-- title bar's own buttons sit at the right edge)
function M.columnWidth()
    local tm = getTextManager()
    local colW = MIN_COL_W
    local function fit(t) colW = math.max(colW, tm:MeasureStringX(FONT, t or "") + 24) end
    for _, t in ipairs(LONGEST) do fit(t) end
    for _, it in ipairs(SWITCHES) do fit(titleOf(it, true)) end
    for _, col in ipairs(COLUMNS) do
        for _, g in ipairs(col) do
            fit(g.title)
            for _, it in ipairs(g.items) do fit(titleOf(it)) end
        end
    end
    return colW
end

function UI:createChildren()
    ISCollapsableWindow.createChildren(self)
    local colW = self.colW or M.columnWidth()
    local W = COLS * colW + (COLS + 1) * PAD
    self.buttons = {}
    local y = self:titleBarHeight() + PAD
    -- the switch strip
    addLabel(self, PAD, y, "Switches   (green = on, click to flip)")
    y = y + BTN_H
    for i, it in ipairs(SWITCHES) do
        local c = (i - 1) % COLS
        self:addItemButton(PAD + c * (colW + PAD), y, colW, TILE_H, it, "switch")
        if c == COLS - 1 or i == #SWITCHES then y = y + TILE_H + GAP end
    end
    y = y + PAD
    -- the action columns, side by side
    local top, bottom = y, y
    for ci, col in ipairs(COLUMNS) do
        local cx = PAD + (ci - 1) * (colW + PAD)
        local cy = top
        for gi, g in ipairs(col) do
            if gi > 1 then cy = cy + PAD end
            addLabel(self, cx, cy, g.title)
            cy = cy + BTN_H
            for _, it in ipairs(g.items) do
                self:addItemButton(cx, cy, colW, BTN_H, it, it.red and "red" or "action")
                cy = cy + BTN_H + GAP
            end
        end
        if cy > bottom then bottom = cy end
    end
    y = bottom + PAD
    -- footer: the hint on the left, Close on the right
    addLabel(self, PAD, y, "Hover a button to see what it does. Numpad keys work too (NumLock ON).", 0.6)
    self.closeBtn = ISButton:new(W - PAD - CLOSE_W, y, CLOSE_W, BTN_H, "Close", self, UI.close)
    self.closeBtn:initialise(); self.closeBtn:instantiate()
    self.closeBtn.borderColor = BORDER
    self.closeBtn:enableCancelColor()
    self:addChild(self.closeBtn)
    y = y + BTN_H + PAD
    self:setHeight(y)
    self:refresh()
end

local function setTip(b, text)
    if type(b.setTooltip) == "function" then pcall(b.setTooltip, b, text) else b.tooltip = text end
end

function UI:refresh()
    for _, b in ipairs(self.buttons or {}) do
        b:setTitle(titleOf(b.item, b.kind == "switch"))
        b:setEnable(itemOk(b.item))
        setTip(b, tipOf(b.item))
        if b.kind == "switch" then
            local on = switchOn(b.item)
            b.backgroundColor = on and ON_BG or OFF_BG
            b.backgroundColorMouseOver = on and ON_HOVER or OFF_HOVER
        elseif b.kind == "red" then
            b.backgroundColor, b.backgroundColorMouseOver = RED_BG, RED_HOVER
        end
    end
end

function UI:onItem(button)
    local item = button and button.item
    if not item then return end
    local p = player0()
    if not p then return end
    local keep = item.keep or button.kind == "switch"
    if not keep then self:close() end
    local ok, err = pcall(item.run, p)
    if not ok then print(TAG .. "button '" .. tostring(titleOf(item, button.kind == "switch")) .. "' failed: " .. tostring(err)) end
    if keep and UI.instance == self then self:refresh() end
end

function UI:close()
    self:setVisible(false)
    self:removeFromUIManager()
    if UI.instance == self then UI.instance = nil end
end

function UI:new(x, y, playerNum)
    local colW = M.columnWidth()
    local o = ISCollapsableWindow.new(self, x, y, COLS * colW + (COLS + 1) * PAD, 600)
    o.colW = colW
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

print("[EmpireQoL] Empire menu loaded: Numpad 0 = switches on top, every Empire action below, in one wide window")
