-- Mock test for 50_Cheats.lua: the doors open the vanilla windows, nothing else.
local handlers = {}
Events = setmetatable({}, {__index = function(t, name)
  local e = {Add = function(f) handlers[name] = handlers[name] or {}; table.insert(handlers[name], f) end}
  rawset(t, name, e); return e end})
local function fire(name, ...) for _, h in ipairs(handlers[name] or {}) do h(...) end end
Keyboard = {KEY_NUMPAD4 = 75, KEY_NUMPAD6 = 77}
local P = {}
function getSpecificPlayer() return P end
local opened = {items = 0, veh = 0, vehDestroyed = 0, vehPlayer = nil}
ISItemsListViewer = {OnOpenPanel = function() opened.items = opened.items + 1 end}
ISSpawnVehicleUI = {new = function(self, x, y, w, h, p)
  local o = {destroy = function() opened.vehDestroyed = opened.vehDestroyed + 1 end}
  function o:initialise() end function o:addToUIManager() opened.veh = opened.veh + 1 end
  opened.vehPlayer = p; return o end}
ISContextMenu = {getNew = function() local m = {opts = {}}
  m.addOption = function(self, name, target, fn) local o = {name = name, target = target, fn = fn}; self.opts[#self.opts + 1] = o; return o end
  m.addSubMenu = function(self, opt, sub) opt.sub = sub end
  return m end}
local SO = {val = true, sets = {}, lua = 0, fail = false}
function getSandboxOptions() return {
  getOptionByName = function(_, n) if n ~= "ZombieLore.ThumpOnConstruction" or SO.fail then error("no option") end
    return {getValue = function() return SO.val end, setValue = function(_, v) SO.val = v end} end,
  set = function(_, n, v) SO.sets[#SO.sets + 1] = n .. "=" .. tostring(v) end,
  toLua = function() SO.lua = SO.lua + 1 end} end
HaloTextHelper = {getColorWhite = function() end, getColorGreen = function() end, getColorRed = function() end,
  addTextWithArrow = function() end}
local f = assert(load(SRC, "cheats")); f()
local n, fails = 0, 0
local function expect(name, c) n = n + 1; if c then print("PASS " .. name) else fails = fails + 1; print("FAIL " .. name) end end
fire("OnKeyPressed", 75)
expect("Numpad 4 opens the item list", opened.items == 1)
fire("OnKeyPressed", 77)
expect("Numpad 6 opens the spawn-vehicle window for player 1", opened.veh == 1 and opened.vehPlayer == P)
fire("OnKeyPressed", 77)
expect("a second open closes the first window", opened.veh == 2 and opened.vehDestroyed == 1)
fire("OnKeyPressed", 12)
expect("other keys ignored", opened.items == 1 and opened.veh == 2)
local menu = ISContextMenu:getNew()
fire("OnFillWorldObjectContextMenu", 0, menu, {}, false)
local top = menu.opts[1]
expect("right-click has Empire: Cheats submenu", top and top.name == "Empire: Cheats" and #top.sub.opts >= 2)
top.sub.opts[1].fn(top.sub.opts[1].target); top.sub.opts[2].fn(top.sub.opts[2].target)
expect("menu entries open both windows", opened.items == 2 and opened.veh == 3)
expect("walls switch and easy aim switch shown (4 entries)", #top.sub.opts == 4 and top.sub.opts[3].name:find("attack my walls: ON") and top.sub.opts[4].name:find("Easy aim: OFF", 1, true))
top.sub.opts[3].fn(top.sub.opts[3].target)
expect("toggle turns walls off, mirrors vanilla set + toLua", SO.val == false and SO.sets[1] == "ZombieLore.ThumpOnConstruction=false" and SO.lua == 1)
local m3 = ISContextMenu:getNew(); fire("OnFillWorldObjectContextMenu", 0, m3, {}, false)
expect("label flips after the change", m3.opts[1].sub.opts[3].name:find("leave my walls alone: ON"))
m3.opts[1].sub.opts[3].fn(P)
expect("toggle back on", SO.val == true and SO.lua == 2)
SO.fail = true
local m4 = ISContextMenu:getNew(); fire("OnFillWorldObjectContextMenu", 0, m4, {}, false)
expect("no walls entry when the option cannot be read", #m4.opts[1].sub.opts == 3 and not m4.opts[1].sub.opts[3].name:find("walls"))
expect("toggle with unreadable option does not throw", select(1, pcall(EmpireCheats.toggleThump, P)) == true)
SO.fail = false
local m2 = ISContextMenu:getNew(); fire("OnFillWorldObjectContextMenu", 0, m2, {}, true)
expect("menu skipped on the test pass", #m2.opts == 0)
ISItemsListViewer = nil
expect("missing vanilla UI is handled, no throw", select(1, pcall(EmpireCheats.openItems)) == true and EmpireCheats.openItems() == false)
-- delete vehicle: armed by the first press, removed by the second, never the one you sit in
local halos = {}
HaloTextHelper = {addTextWithArrow = function(_, m) halos[#halos + 1] = m end, getColorWhite = function() end,
  getColorGreen = function() end, getColorRed = function() end}
local clock = 1000
function getTimestampMs() return clock end
function isClient() return false end
function getText(k) return k == "IGUI_VehicleNameBase.Tatra" and "Tatra 815" or k end
local removed = 0
local TATRA = {getId = function() return 7 end, getScript = function() return {getName = function() return "Base.Tatra" end} end,
  permanentlyRemove = function() removed = removed + 1 end}
local nearVeh = TATRA
ISVehicleMenu = {getVehicleToInteractWith = function() return nearVeh end}
function P:getVehicle() return self.inVeh end
expect("delete: first press only asks, names the vehicle", EmpireCheats.deleteNearest(P) == false and removed == 0
  and halos[#halos]:find("Tatra 815", 1, true) and halos[#halos]:find("again", 1, true))
clock = 4000
expect("delete: second press within 10 s removes it", EmpireCheats.deleteNearest(P) == true and removed == 1
  and halos[#halos]:find("Deleted the Tatra 815", 1, true))
expect("delete: a third press asks again (not armed)", EmpireCheats.deleteNearest(P) == false and removed == 1)
clock = 20000
expect("delete: a press after 10 s asks again", EmpireCheats.deleteNearest(P) == false and removed == 1)
P.inVeh = TATRA
expect("delete: refuses the vehicle you sit in", EmpireCheats.deleteNearest(P) == false and removed == 1 and halos[#halos]:find("Get out", 1, true))
P.inVeh = nil; nearVeh = nil
expect("delete: no vehicle beside you says so", EmpireCheats.deleteNearest(P) == false and halos[#halos]:find("Stand right next", 1, true))

-- spawn furniture by name (29 Nov 2026): furniture is made from a tile, so it is not in the item list
local function list(t) return { size = function() return #t end, get = function(_, i) return t[i + 1] end } end
local TILES = {
  carpentry_01 = { "carpentry_01_0", "carpentry_01_1", "carpentry_01_2", "carpentry_01_3" },
  walls_01 = { "walls_01_0" },
}
local PROPS = {
  carpentry_01_0 = { IsMoveAble = "", GroupName = "Wood Top", CustomName = "Workbench" },
  carpentry_01_1 = { IsMoveAble = "", GroupName = "Wood Top", CustomName = "Workbench" },   -- other facing: listed once
  carpentry_01_2 = { IsMoveAble = "", CustomName = "Shelves" },
  carpentry_01_3 = { IsMoveAble = "", GroupName = "Metal", CustomName = "Workbench" },
  walls_01_0 = { CustomName = "Wall" },                                                      -- not moveable: never listed
}
local tileCalls = 0
function getWorld() return {
  getAllTilesName = function() return list({ "carpentry_01", "walls_01" }) end,
  getAllTiles = function(_, set) tileCalls = tileCalls + 1; return list(TILES[set]) end } end
function getSprite(nm) local pr = PROPS[nm]; if not pr then return nil end
  return { getProperties = function() return { has = function(_, k) return pr[k] ~= nil end, get = function(_, k) return pr[k] end } end } end
Translator = { getMoveableDisplayName = function(raw) return raw end }
local made = {}
function instanceItem(t) local it = { t = t }; function it:ReadFromWorldSprite(sn) self.sprite = sn end; made[#made + 1] = it; return it end
local inv = {}
function P:getInventory() return { AddItem = function(_, it) inv[#inv + 1] = it end } end
function P:getPlayerNum() return 0 end
local hits = EmpireCheats.findFurniture("wood workbench")
expect("furniture: 'wood workbench' finds Wood Top Workbench once (two facings, one row)", #hits == 1 and hits[1].name == "Wood Top Workbench" and hits[1].sprite == "carpentry_01_0")
expect("furniture: walls and other non-moveable tiles are not listed", #EmpireCheats.findFurniture("wall") == 0)
expect("furniture: the tile list is built once, not per search", tileCalls == 2)
expect("furniture: spawning makes a Moveables.Moveable from that tile and puts it in the inventory",
  EmpireCheats.spawnFurniture(P, hits[1].sprite, hits[1].name) == true and made[#made].t == "Moveables.Moveable"
  and made[#made].sprite == "carpentry_01_0" and inv[#inv] == made[#made] and halos[#halos]:find("Place", 1, true))
local box = nil
ISTextBox = { new = function(self, x, y, w, h, text, def, target, onclick, pn, a1) box = { onclick = onclick, target = target, a1 = a1 }
  function box:initialise() end function box:addToUIManager() end; return box end }
local shown = nil
getMouseX = function() return 0 end; getMouseY = function() return 0 end
ISContextMenu.get = function() shown = { opts = {} }; function shown:addOption(nm, t, fn) self.opts[#self.opts + 1] = { name = nm, t = t, fn = fn } end; return shown end
expect("furniture: the Empire menu button opens a name box", EmpireCheats.askFurniture(P) == true and box ~= nil)
local function answer(text) box.onclick(box.target, { internal = "OK", parent = { entry = { getText = function() return text end } } }, box.a1) end
local before = #inv
answer("shelves")
expect("furniture: one match is added straight away", #inv == before + 1 and inv[#inv].sprite == "carpentry_01_2")
answer("workbench")
expect("furniture: several matches show a pick list, and picking one adds it", shown ~= nil and #shown.opts == 2
  and (function() shown.opts[1].fn(shown.opts[1].t); return inv[#inv].sprite == "carpentry_01_3" end)())
answer("spaceship")
expect("furniture: no match says so", halos[#halos]:find("No furniture", 1, true))
-- ---- easy aim ----
local CFG = { vals = {} }
local function ckey(name, def) return { name = name, getDefaultValue = function() return def end } end
CombatConfigKey = { MINIMUM_TO_HIT_CHANCE = ckey("MIN", 5.0), MOVING_TO_HIT_PENALTY = ckey("MOV", 5.0),
  RUNNING_TO_HIT_PENALTY = ckey("RUN", 15.0) }
function getCombatConfig() return { get = function(_, k) return CFG.vals[k.name] or k.getDefaultValue() end,
  set = function(_, k, v) CFG.vals[k.name] = v end } end
local MD = {}
ModData = { getOrCreate = function(name) MD[name] = MD[name] or {}; return MD[name] end }
local SB = { FirearmMoodleMultiplier = 1.0, FirearmWeatherMultiplier = 1.0, lua = 0 }
function getSandboxOptions() return {
  getOptionByName = function(_, n) if SB[n] == nil then error("no option " .. n) end
    return { setValue = function(_, v) SB[n] = v end } end,
  set = function() end, toLua = function() SB.lua = SB.lua + 1 end } end
expect("easy aim starts off", EmpireCheats.easyAimOn() == false)
expect("turning it on reports success", EmpireCheats.toggleEasyAim(P) == true)
expect("hit floor 80, walking penalty 0, running 5", CFG.vals.MIN == 80 and CFG.vals.MOV == 0 and CFG.vals.RUN == 5)
expect("moodle and weather penalties off in Sandbox, SandboxVars refreshed",
  SB.FirearmMoodleMultiplier == 0 and SB.FirearmWeatherMultiplier == 0 and SB.lua == 1)
expect("the switch is kept in the save", MD.EmpireCheats.easyAim == true and EmpireCheats.easyAimOn() == true)
CFG.vals = {}   -- a new session: combat values back to defaults in memory
fire("OnGameStart")
expect("game start applies it again", CFG.vals.MIN == 80 and CFG.vals.MOV == 0)
expect("turning it off restores every default", EmpireCheats.toggleEasyAim(P) == true and CFG.vals.MIN == 5
  and CFG.vals.MOV == 5 and CFG.vals.RUN == 15 and SB.FirearmMoodleMultiplier == 1 and SB.FirearmWeatherMultiplier == 1)
CFG.vals = {}; fire("OnGameStart")
expect("off: nothing set at start", CFG.vals.MIN == nil)
local saved = getCombatConfig
getCombatConfig = function() error("no combat config") end
expect("no combat config in this build: says so, no throw", select(1, pcall(EmpireCheats.setEasyAim, P, true)) == true
  and EmpireCheats.setEasyAim(P, true) == false)
getCombatConfig = saved

print(n .. " checks, " .. fails .. " failed"); if fails > 0 then error("failures") end
