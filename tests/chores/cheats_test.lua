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
expect("walls switch shown with 3 entries", #top.sub.opts == 3 and top.sub.opts[3].name:find("attack my walls: ON"))
top.sub.opts[3].fn(top.sub.opts[3].target)
expect("toggle turns walls off, mirrors vanilla set + toLua", SO.val == false and SO.sets[1] == "ZombieLore.ThumpOnConstruction=false" and SO.lua == 1)
local m3 = ISContextMenu:getNew(); fire("OnFillWorldObjectContextMenu", 0, m3, {}, false)
expect("label flips after the change", m3.opts[1].sub.opts[3].name:find("leave my walls alone: ON"))
m3.opts[1].sub.opts[3].fn(P)
expect("toggle back on", SO.val == true and SO.lua == 2)
SO.fail = true
local m4 = ISContextMenu:getNew(); fire("OnFillWorldObjectContextMenu", 0, m4, {}, false)
expect("no walls entry when the option cannot be read", #m4.opts[1].sub.opts == 2)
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
print(n .. " checks, " .. fails .. " failed"); if fails > 0 then error("failures") end
