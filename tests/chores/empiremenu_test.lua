-- Mock test for 21_EmpireMenu.lua (28 Nov 2026): the Empire menu (every feature as a button).
-- Run: node tests/chores/runner.js EmpireQoL/42/media/lua/client/21_EmpireMenu.lua tests/chores/empiremenu_test.lua
local handlers = {}
Events = setmetatable({}, {__index = function(t, name)
  local e = {Add = function(f) handlers[name] = handlers[name] or {}; table.insert(handlers[name], f) end,
             Remove = function(f) for i, h in ipairs(handlers[name] or {}) do if h == f then table.remove(handlers[name], i); return end end end}
  rawset(t, name, e); return e end})
local function fire(name, ...) for _, h in ipairs({table.unpack(handlers[name] or {})}) do h(...) end end
Keyboard = {KEY_NUMPAD0 = 82}
ISContextMenu = {}
local P = {}
function P:isDead() return false end function P:getPlayerNum() return 0 end
function getSpecificPlayer() return P end

UIFont = {Small = "Small"}
function getTextManager() return {getFontHeight = function() return 14 end, MeasureStringX = function(_, f, t) return #tostring(t) * 7 end} end
function getPlayerScreenLeft() return 0 end function getPlayerScreenTop() return 0 end
function getPlayerScreenWidth() return 1920 end function getPlayerScreenHeight() return 1080 end
local uiManager = {}
local function class(base) local c = {}; c.__index = c; if base then setmetatable(c, {__index = base}) end; function c:derive() return class(self) end; return c end
ISCollapsableWindow = class()
function ISCollapsableWindow:new(x, y, w, h) local o = {x = x, y = y, width = w, height = h, children = {}, visible = true}; setmetatable(o, self); self.__index = self; return o end
function ISCollapsableWindow:initialise() self:createChildren() end
function ISCollapsableWindow:createChildren() end
function ISCollapsableWindow:titleBarHeight() return 16 end
function ISCollapsableWindow:addChild(c) self.children[#self.children + 1] = c end
function ISCollapsableWindow:setHeight(h) self.height = h end function ISCollapsableWindow:setWidth(w) self.width = w end
function ISCollapsableWindow:setX(x) self.x = x end function ISCollapsableWindow:setY(y) self.y = y end
function ISCollapsableWindow:setResizable() end function ISCollapsableWindow:bringToTop() end
function ISCollapsableWindow:setVisible(v) self.visible = v end function ISCollapsableWindow:isVisible() return self.visible end
function ISCollapsableWindow:addToUIManager() uiManager[self] = true end function ISCollapsableWindow:removeFromUIManager() uiManager[self] = nil end
ISLabel = class()
function ISLabel:new(x, y, h, name) return setmetatable({x = x, y = y, name = name}, self) end
function ISLabel:initialise() end function ISLabel:instantiate() end
ISButton = class()
function ISButton:new(x, y, w, h, title, target, onclick) return setmetatable({x = x, y = y, width = w, title = title, target = target, onclick = onclick, enable = true}, self) end
function ISButton:initialise() end function ISButton:instantiate() end
function ISButton:setEnable(e) self.enable = e end function ISButton:setTitle(t) self.title = t end function ISButton:enableCancelColor() end
local function click(b) assert(b.enable ~= false, "clicked a disabled button: " .. tostring(b.title)); b.onclick(b.target, b) end

assert(load(SRC, "empiremenu"))()
local M, UI = EmpireMenu, EmpireMenuUI
local n, fails = 0, 0
local function expect(name, c) n = n + 1; if c then print("PASS " .. name) else fails = fails + 1; print("FAIL " .. name) end end
local function btn(win, text) for _, b in ipairs(win.buttons) do if b.title:find(text, 1, true) then return b end end error("no button " .. text) end
local function close() if UI.instance then UI.instance:close() end end

-- 1. nothing else installed: opens, every feature button greyed, no errors
fire("OnKeyPressed", 82)
local win = UI.instance
expect("Numpad 0 opens the menu", win and win:isVisible() and uiManager[win])
-- King plays at 1920x1080, font size 1x (options.ini 30 Nov): the menu must stay well under 1080 px tall
expect("menu is centred and sized by its content", win.x > 300 and win.height > 300 and win.height < 900)
local allOff = true
for _, b in ipairs(win.buttons) do if b.enable then allOff = false end end
expect("with no feature installed every button is greyed out", allOff and #win.buttons == 40)
expect("horde nights button reads plainly with 74_HordeNight missing", btn(win, "Horde nights").title == "Horde nights")
fire("OnKeyPressed", 82)
expect("Numpad 0 again closes it", not win:isVisible() and not uiManager[win] and UI.instance == nil)
fire("OnKeyPressed", 12)
expect("other keys ignored", UI.instance == nil)

-- 2. features installed (stubs record the calls)
local calls = {}
local function rec(name) return function(...) calls[#calls + 1] = name; return 0 end end
EmpireWaypoints = {openUI = rec("travel"), homeOrBack = rec("home")}
EmpireSortAll = {run = rec("sort"), reorganize = rec("reorg"), packAmmo = rec("packammo"), openOverview = rec("storage"), makeFoodStore = rec("foodstore")}
EmpireBaseStorage = {open = rec("basestorage")}
EmpireQoL_FindPrompt = rec("find"); EmpireQoL_Vacuum = rec("vacuum"); EmpireQoL_TopOffMags = rec("mags")
EmpireQoL_HaulBuilding = rec("haul"); EmpireQoL_MoveVehicleLoad = rec("moveload")
EmpireQoL_VehiclesBeside = function() return "carA", "carB" end
EmpireQoL_CrewLabelBoxes = rec("crewlabel"); EmpireQoL_CrewArm = rec("crewarm"); EmpireQoL_CrewAutoBase = rec("crewbase")
EmpireCrewBase = {ready = function() return true end, resync = function() calls[#calls + 1] = "resync" end}
local yardN = 6
EmpireZones = {yard = function() return yardN end,
  nextYard = function() yardN = ({[6] = 10, [10] = 3, [3] = 0, [0] = 6})[yardN] or 6; return yardN end}
EmpireCrewQoL = {crewReady = function() return true end, armReady = function() return true end}
EmpireQoL_CrewGearUp = rec("crewgear"); EmpireCrewGear = {ready = function() return true end}
local autoJobs = false
EmpireQoL_CrewAutoJobs = rec("crewjobs")
EmpireCrewJobs = {ready = function() return true end, isAuto = function() return autoJobs end,
  setAuto = function(on) autoJobs = on; calls[#calls + 1] = "crewauto:" .. tostring(on) end}
local autoFarm = true
EmpireCrewFarmAuto = {ready = function() return true end, isAuto = function() return autoFarm end,
  setAuto = function(on) autoFarm = on; calls[#calls + 1] = "farmauto:" .. tostring(on) end}
local chores = {state = {on = true}}
chores.toggle = function() chores.state.on = not chores.state.on; calls[#calls + 1] = "chores" end
EmpireAutoChores = chores
local baseExists = false
EmpireZonesPaint = {baseZone = function() return baseExists and {} or nil end,
  autoDetect = function(p) baseExists = true; calls[#calls + 1] = "zone:" .. tostring(p) end,
  show = rec("show"), hide = rec("hide")}
local hordeOn, hordeActive = true, false
EmpireHordeNight = {ready = function() return true end,
  menuLabel = function() if not hordeOn then return "Horde nights: OFF" end
    return hordeActive and "Horde nights: ON (horde under way)" or "Horde nights: ON (next: day 9, in 4 days)" end,
  toggle = function() hordeOn = not hordeOn; calls[#calls + 1] = "horde:" .. tostring(hordeOn); return hordeOn end,
  canTonight = function() return hordeOn and not hordeActive end,
  tonight = function() hordeActive = true; calls[#calls + 1] = "tonight"; return "now" end}
local thump = true
EmpireCheats = {openItems = rec("items"), openVehicles = rec("vehicles"), thumpOn = function() return thump end,
  toggleThump = function() thump = not thump; calls[#calls + 1] = "thump" end}

M.open(P); win = UI.instance
local enabled = 0
for _, b in ipairs(win.buttons) do if b.enable then enabled = enabled + 1 end end
expect("with everything installed all but 'Show outline' are on", enabled == 28 and btn(win, "Show the outline").enable == false)
expect("no label is wider than its button", (function()
  for _, b in ipairs(win.buttons) do if #b.title * 7 + 12 > b.width then return false end end return true end)())

click(btn(win, "Sort the base"))
expect("an action button runs the feature and closes the menu", calls[#calls] == "sort" and not win:isVisible() and UI.instance == nil)
for _, t in ipairs({{"Find an item", "find"}, {"Loot corpses", "vacuum"}, {"Top off mags", "mags"}, {"Item list", "items"},
                    {"Spawn vehicle", "vehicles"}, {"Travel window", "travel"}, {"Home / Back", "home"},
                    {"Reorganize the whole base", "reorg"}, {"Pack ammo", "packammo"}, {"Storage overview", "storage"}, {"Make this room the food store", "foodstore"}, {"Base storage", "basestorage"},
                    {"Haul the building", "haul"}, {"Move load to the other", "moveload"},
                    {"Crew area = Empire base", "crewbase"}, {"Label my boxes", "crewlabel"}, {"Gear up the crew", "crewgear"},
                    {"Give the crew jobs", "crewjobs"}}) do
  M.open(P); win = UI.instance; click(btn(win, t[1]))
  expect("button '" .. t[1] .. "' calls " .. t[2], calls[#calls] == t[2] and UI.instance == nil)
end

-- 3. state buttons re-label in place and keep the window open
M.open(P); win = UI.instance
expect("auto-chores shows ON", btn(win, "Auto-chores").title:find("ON"))
click(btn(win, "Auto-chores"))
expect("toggling auto-chores flips the label and keeps the menu", calls[#calls] == "chores" and btn(win, "Auto-chores").title:find("OFF") and win:isVisible())
click(btn(win, "Auto-chores"))
expect("and flips back", btn(win, "Auto-chores").title:find("ON"))
expect("crew auto jobs shows OFF", btn(win, "Crew auto jobs").title:find("OFF"))
click(btn(win, "Crew auto jobs"))
expect("crew auto jobs turns on in place", calls[#calls] == "crewauto:true" and btn(win, "Crew auto jobs").title:find("ON") and win:isVisible())
expect("crew farm auto shows ON", btn(win, "Crew farm").title == "Crew farm: auto ON")
click(btn(win, "Crew farm"))
expect("crew farm auto turns off in place", calls[#calls] == "farmauto:false" and btn(win, "Crew farm").title == "Crew farm: auto OFF" and win:isVisible())
expect("the old Arm button is gone (Gear up runs the arm step)", not pcall(btn, win, "Arm the crew"))
-- horde nights (1 Dec 2026): the toggle re-labels in place, "tonight" is greyed while OFF or while a horde runs
expect("horde nights shows ON with the next day", btn(win, "Horde nights").title == "Horde nights: ON (next: day 9, in 4 days)")
expect("the two horde buttons share a row", btn(win, "Horde nights").y == btn(win, "Horde night: tonight").y
  and btn(win, "Horde night: tonight").x > btn(win, "Horde nights").x)
click(btn(win, "Horde nights"))
expect("horde nights turns OFF in place, tonight greyed", calls[#calls] == "horde:false" and btn(win, "Horde nights").title == "Horde nights: OFF"
  and btn(win, "Horde night: tonight").enable == false and win:isVisible())
click(btn(win, "Horde nights"))
expect("and ON again, tonight offered", calls[#calls] == "horde:true" and btn(win, "Horde nights").title:find("ON (next: day 9", 1, true)
  and btn(win, "Horde night: tonight").enable == true)
click(btn(win, "Horde night: tonight"))
expect("tonight runs and closes the menu", calls[#calls] == "tonight" and not win:isVisible() and UI.instance == nil)
M.open(P); win = UI.instance
expect("while a horde runs: label says so, tonight greyed", btn(win, "Horde nights").title == "Horde nights: ON (horde under way)"
  and btn(win, "Horde night: tonight").enable == false)
hordeActive = false
EmpireHordeNight.ready = function() return false end
win:refresh()
expect("multiplayer client: the horde toggle is greyed", btn(win, "Horde nights").enable == false)
EmpireHordeNight.ready = function() return true end
win:refresh()
expect("walls button shows the live state", btn(win, "Zombies").title:find("attack my walls: ON"))
click(btn(win, "Zombies"))
expect("walls toggle flips the label", thump == false and btn(win, "Zombies").title:find("leave my walls alone"))
expect("zone button offers to set the base first", btn(win, "Set the base here"))
click(btn(win, "Set the base here"))
expect("zone detect runs for player 0, stays open, label becomes add-to-base", calls[#calls] == "zone:0" and win:isVisible() and btn(win, "Add this building"))
expect("the outline buttons are available once a base exists", btn(win, "Show the outline").enable and btn(win, "Hide the outline").enable)
click(btn(win, "Show the outline")); click(btn(win, "Hide the outline"))
expect("show and hide run and keep the menu", calls[#calls - 1] == "show" and calls[#calls] == "hide" and win:isVisible())
-- the yard (30 Nov 2026): how far the base reaches outdoors, 6 -> 10 -> 3 -> off
expect("yard button shows the live setting", btn(win, "Base yard").title == "Base yard: 6 tiles")
click(btn(win, "Base yard"))
expect("yard: 10 tiles in place, the crew area re-synced at once, menu stays", btn(win, "Base yard").title == "Base yard: 10 tiles"
  and calls[#calls] == "resync" and win:isVisible())
click(btn(win, "Base yard")); click(btn(win, "Base yard"))
expect("yard: then 3, then off", yardN == 0 and btn(win, "Base yard").title == "Base yard: off")
EmpireCrewBase.resync = function() error("crew mod bug") end
expect("yard: a failing crew re-sync is caught and the yard still changes", pcall(click, btn(win, "Base yard"))
  and btn(win, "Base yard").title == "Base yard: 6 tiles" and win:isVisible())

-- 4. a failing feature does not break the menu
EmpireSortAll.run = function() error("boom") end
click(btn(win, "Sort the base"))
expect("a throwing feature is caught", not win:isVisible() and UI.instance == nil)

-- 5. walls switch unavailable (setting not found): greyed
EmpireCheats.thumpOn = function() return nil end
M.open(P); win = UI.instance
expect("walls button greyed when the setting is missing", btn(win, "Zombies and my walls").enable == false)
close()

-- 6. right-click entry; reopening leaves one window
local menu = {opts = {}}
function menu:addOption(name, target, fn) self.opts[#self.opts + 1] = {name = name, target = target, fn = fn} end
fire("OnFillWorldObjectContextMenu", 0, menu, {}, false)
expect("right-click has Empire: Menu", menu.opts[1] and menu.opts[1].name:find("Empire: Menu"))
menu.opts[1].fn(menu.opts[1].target); local w1 = UI.instance
menu.opts[1].fn(menu.opts[1].target)
expect("opening twice leaves exactly one window", UI.instance ~= w1 and not w1:isVisible() and not uiManager[w1])
fire("OnFillWorldObjectContextMenu", 0, menu, {}, true)
expect("skipped on the test pass", #menu.opts == 1)
expect("no per-frame handlers", #(handlers.OnTick or {}) == 0)

-- right-click rows the menu now holds are taken back out; rows that act on what was clicked stay (29 Nov 2026)
do
  local ctx = {options = {}, removed = {}}
  for i, nm in ipairs({"Empire: Cheats", "Empire: Check vehicle (weight, engine power)", "Empire: Transfer loot to base",
      "Empire Storage (All weapons)", "Empire Zones", "Empire: Menu (Numpad 0)", "Walk to"}) do ctx.options[i] = {name = nm} end
  function ctx:removeOptionByName(nm) self.removed[#self.removed + 1] = nm end
  local n = EmpireMenu.pruneContext(ctx)
  local r = table.concat(ctx.removed, "|")
  expect("prune: the moved rows go (cheats, vehicle check, transfer)", n == 3 and r:find("Empire: Cheats", 1, true)
    and r:find("Check vehicle", 1, true) and r:find("Transfer loot", 1, true), r)
  expect("prune: storage tags, zones, the menu entry and vanilla rows stay", not r:find("Storage", 1, true) and not r:find("Zones", 1, true)
    and not r:find("Menu", 1, true) and not r:find("Walk", 1, true), r)
  expect("prune: a context without removeOptionByName does not throw", select(1, pcall(EmpireMenu.pruneContext, {options = {{name = "Empire: Cheats"}}})) == true)
  expect("menu: the vehicle actions sit in their own section", btn(win, "Unload it into the base") and btn(win, "FIX it") and btn(win, "Delete it"))
end

print(n .. " checks, " .. fails .. " failed"); if fails > 0 then error("failures") end
