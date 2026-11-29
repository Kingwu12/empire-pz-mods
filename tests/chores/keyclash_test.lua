-- 22_KeyClash: Proximity Inventory's Numpad 1 / Numpad 0 binds collided with Travel and the Empire menu.
-- The stand-in below copies the real 42.22 PZAPI.ModOptions shape (create / addTickBox / addKeyBind / getOptions /
-- getOption, options with getValue/setValue) and registers Proximity's options the way its own file does:
-- through a LOCAL table, so there is no global ProximityInventory (the first fix depended on one and did nothing).
local handlers = {}
Events = setmetatable({}, {__index=function(t,name) local e={Add=function(f) handlers[name]=handlers[name] or {}; table.insert(handlers[name],f) end}; rawset(t,name,e); return e end})
Keyboard = { KEY_NUMPAD0 = 82, KEY_NUMPAD1 = 79, KEY_NUMPAD2 = 80, KEY_F5 = 63 }
local saves, dirty = 0, 0
ISInventoryPage = { dirtyUI = function() dirty = dirty + 1 end }
local Options = {}
Options.__index = Options
function Options:addTickBox(id, name, v)
  local o = { id = id, value = v, getValue = function(s) return s.value end, setValue = function(s, x) s.value = x end }
  self.dict[id] = o; return o end
function Options:addKeyBind(id, name, key)
  local o = { id = id, key = key, getValue = function(s) return s.key end, setValue = function(s, x) s.key = x end }
  self.dict[id] = o; return o end
function Options:getOption(id) return self.dict[id] end
PZAPI = { ModOptions = { Dict = {},
  create = function(self, id) local o = setmetatable({ dict = {} }, Options); self.Dict[id] = o; return o end,
  getOptions = function(self, id) return self.Dict[id] end,
  save = function() saves = saves + 1 end } }
local function loadProximity(on, k1, k0)
  PZAPI.ModOptions.Dict = {}
  local ProximityInventory = {}   -- local, exactly like the real mod
  ProximityInventory.options = PZAPI.ModOptions:create("ProximityInventory", "Proximity Inventory")
  ProximityInventory.isEnabled = ProximityInventory.options:addTickBox("ProximityInventory_isEnabled", "", true)
  ProximityInventory.toggleEnabledOption = ProximityInventory.options:addKeyBind("ProximityInventory_toggleEnabled", "", Keyboard.KEY_NUMPAD1)
  ProximityInventory.toggleForceSelectedOption = ProximityInventory.options:addKeyBind("ProximityInventory_ToggleForceSelected", "", Keyboard.KEY_NUMPAD0)
  -- what ModOptions.ini loads over the defaults
  ProximityInventory.isEnabled.value = on; ProximityInventory.toggleEnabledOption.key = k1; ProximityInventory.toggleForceSelectedOption.key = k0
  return ProximityInventory
end
local printed = {}
local realPrint = print
print = function(s) printed[#printed + 1] = tostring(s) end
assert(load(SRC, "keyclash"))()
local n, fails = 0, 0
local function expect(name, c) n = n + 1; if c then realPrint("PASS " .. name) else fails = fails + 1; realPrint("FAIL " .. name) end end

expect("no Proximity Inventory: nothing to do, no throw", EmpireKeyClash.fix() == 0)
-- King's ModOptions.ini on 29 Nov: isEnabled false, toggleEnabled 79 (Numpad 1), ToggleForceSelected 82 (Numpad 0)
local PI = loadProximity(false, 79, 82)
expect("there is no global ProximityInventory (the real mod keeps it local)", rawget(_G, "ProximityInventory") == nil)
for _, h in ipairs(handlers.OnGameStart or {}) do h() end
expect("game start unbinds Numpad 1 and Numpad 0", PI.toggleEnabledOption.key == 0 and PI.toggleForceSelectedOption.key == 0)
expect("the Proximity tab is turned back on and the window redraws", PI.isEnabled.value == true and dirty == 1)
expect("the new binds are saved and the change is in console.txt", saves == 1 and printed[#printed]:find("Proximity Inventory keys", 1, true))
PI.isEnabled.value = false
expect("next start: nothing collides, his own off switch is left alone", EmpireKeyClash.fix() == 0 and PI.isEnabled.value == false and saves == 1)
PI = loadProximity(true, 63, 82)
expect("a non-numpad bind (F5) is kept, only the numpad one moves", EmpireKeyClash.fix() == 1
  and PI.toggleEnabledOption.key == 63 and PI.toggleForceSelectedOption.key == 0)
PI = loadProximity(false, 79, 82)
PI.toggleEnabledOption.getValue = function() error("broken") end
expect("a broken option does not throw", select(1, pcall(EmpireKeyClash.fix)) == true)

realPrint(n .. " checks, " .. fails .. " failed")
if fails > 0 then error("keyclash: " .. fails .. " failed") end
