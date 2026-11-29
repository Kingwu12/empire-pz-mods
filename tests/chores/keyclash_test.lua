-- 22_KeyClash: Proximity Inventory's Numpad 1 / Numpad 0 binds collided with Travel and the Empire menu.
local handlers = {}
Events = setmetatable({}, {__index=function(t,name) local e={Add=function(f) handlers[name]=handlers[name] or {}; table.insert(handlers[name],f) end}; rawset(t,name,e); return e end})
Keyboard = { KEY_NUMPAD0 = 82, KEY_NUMPAD1 = 79, KEY_NUMPAD2 = 80, KEY_F5 = 63 }
local saves = 0
PZAPI = { ModOptions = { save = function() saves = saves + 1 end } }
local function opt(v) return { v = v, getValue = function(self) return self.v end, setValue = function(self, x) self.v = x end } end
local printed = {}
local realPrint = print
print = function(s) printed[#printed + 1] = tostring(s) end
assert(load(SRC, "keyclash"))()
local n, fails = 0, 0
local function expect(name, c) n = n + 1; if c then realPrint("PASS " .. name) else fails = fails + 1; realPrint("FAIL " .. name) end end

expect("no Proximity Inventory: nothing to do, no throw", EmpireKeyClash.fix() == 0)
ProximityInventory = { isEnabled = opt(false), toggleEnabledOption = opt(79), toggleForceSelectedOption = opt(82) }
for _, h in ipairs(handlers.OnGameStart or {}) do h() end
local PI = ProximityInventory
expect("game start unbinds Numpad 1 and Numpad 0", PI.toggleEnabledOption.v == 0 and PI.toggleForceSelectedOption.v == 0)
expect("the Proximity tab is turned back on", PI.isEnabled.v == true)
expect("the new binds are saved and the change is in console.txt", saves == 1 and printed[#printed]:find("Proximity Inventory keys", 1, true))
PI.isEnabled.v = false
expect("next start: nothing collides, his own off switch is left alone", EmpireKeyClash.fix() == 0 and PI.isEnabled.v == false and saves == 1)
ProximityInventory = { isEnabled = opt(true), toggleEnabledOption = opt(63), toggleForceSelectedOption = opt(82) }
expect("a non-numpad bind (F5) is kept, only the numpad one moves", EmpireKeyClash.fix() == 1
  and ProximityInventory.toggleEnabledOption.v == 63 and ProximityInventory.toggleForceSelectedOption.v == 0)
ProximityInventory = { isEnabled = opt(false), toggleEnabledOption = { getValue = function() error("broken") end } }
expect("a broken option does not throw", select(1, pcall(EmpireKeyClash.fix)) == true)

realPrint(n .. " checks, " .. fails .. " failed")
if fails > 0 then error("keyclash: " .. fails .. " failed") end
