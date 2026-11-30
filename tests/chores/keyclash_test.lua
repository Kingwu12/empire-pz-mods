-- 22_KeyClash: Proximity Inventory's Numpad 1 / Numpad 0 binds collided with Travel and the Empire menu, and engine
-- key bindings from NPC Crew (Show fields = Numpad 0, Show animal zones = Numpad 7) and Authentic Z (Hotbar 17-19 =
-- Numpad 7-9) collided with the Empire menu, corpse vacuum, top off mags and auto test.
-- The stand-in below copies the real 42.22 PZAPI.ModOptions shape (create / addTickBox / addKeyBind / getOptions /
-- getOption, options with getValue/setValue) and registers Proximity's options the way its own file does:
-- through a LOCAL table, so there is no global ProximityInventory (the first fix depended on one and did nothing).
local handlers = {}
Events = setmetatable({}, {__index=function(t,name) local e={
  Add=function(f) handlers[name]=handlers[name] or {}; table.insert(handlers[name],f) end,
  Remove=function(f) for i, g in ipairs(handlers[name] or {}) do if g == f then table.remove(handlers[name], i); return end end end}
  rawset(t,name,e); return e end})
Keyboard = { KEY_NUMPAD0 = 82, KEY_NUMPAD1 = 79, KEY_NUMPAD2 = 80, KEY_NUMPAD3 = 81, KEY_NUMPAD4 = 75, KEY_NUMPAD5 = 76,
  KEY_NUMPAD6 = 77, KEY_NUMPAD7 = 71, KEY_NUMPAD8 = 72, KEY_NUMPAD9 = 73, KEY_F5 = 63 }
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

-- ---- engine key bindings ----
-- getCore() stand-in: getKey / addKeyBinding over a name -> key map, like Core's keyMaps. keyBinding is the
-- Options list (vanilla + Authentic Z's "Hotbar 9".."Hotbar 20" rows).
local keys = {}
local function setKing()
  keys = { ["Show fields"] = 82, ["Show animal zones"] = 71, ["Debug Spawn Flashbang Key (hold Shift)"] = 78 }
  for i = 11, 20 do keys["Hotbar " .. i] = 54 + i end   -- 65..74, as in King's keysB42.ini
end
getCore = function() return {
  getKey = function(self, name) return keys[name] or 0 end,
  addKeyBinding = function(self, name, key, alt, sh, ct, al) keys[name] = key end } end
keyBinding = { { value = "[Hotkeys]" } }
for i = 11, 20 do keyBinding[#keyBinding + 1] = { value = "Hotbar " .. i, key = 54 + i } end
keyBinding[#keyBinding + 1] = { value = "Zoom in", key = 13 }
BanditsNPC = {}
setKing()
expect("the first-tick pass is waiting after game start", handlers.OnTick and #handlers.OnTick == 1)
for _, h in ipairs({ table.unpack(handlers.OnTick) }) do h(1) end
expect("NPC Crew Show fields moves Numpad 0 -> Numpad .", keys["Show fields"] == 83)
expect("NPC Crew Show animal zones moves Numpad 7 -> Numpad *", keys["Show animal zones"] == 55)
expect("Hotbar 17/18/19 (Numpad 7/8/9) are unbound", keys["Hotbar 17"] == 0 and keys["Hotbar 18"] == 0 and keys["Hotbar 19"] == 0)
expect("keys off the Empire numpad are left alone (Hotbar 16 ScrollLock, Hotbar 20 Numpad -)",
  keys["Hotbar 16"] == 70 and keys["Hotbar 20"] == 74 and keys["Debug Spawn Flashbang Key (hold Shift)"] == 78)
expect("the pass removes itself: nothing runs per tick after", #handlers.OnTick == 0)
expect("console says what moved", printed[#printed]:find("Show fields -> Numpad .", 1, true)
  and printed[#printed]:find("Hotbar 19 unbound", 1, true))
expect("next start with the new keys: nothing to do", EmpireKeyClash.fixEngine() == 0)
setKing(); keys["Zoom in"] = 83
expect("a spare already taken is skipped (Numpad . in use -> Numpad *, then Numpad /)", EmpireKeyClash.fixEngine() == 5
  and keys["Show fields"] == 55 and keys["Show animal zones"] == 181 and keys["Zoom in"] == 83)
setKing(); keys["Show animal zones"] = nil
expect("NPC Crew unbound (0 = its Numpad 7 default) still gets a spare", EmpireKeyClash.fixEngine() == 5
  and keys["Show animal zones"] == 55)
setKing(); keys["Show fields"] = nil; keys["Show animal zones"] = nil; BanditsNPC = nil
expect("without NPC Crew its names are not created", EmpireKeyClash.fixEngine() == 3
  and keys["Show fields"] == nil and keys["Show animal zones"] == nil)

-- ---- NPC Crew "Open the crew window" (ModOptions page NPCCrew, option CrewKey, default F6) ----
-- King's files on 30 Nov: keysB42.ini "Fast Forward x3=key:64" (his mouse side button), ModOptions.ini CrewKey 64,
-- and the option also listed as a key row "Open the crew window=key:64".
local function loadCrew(k)
  PZAPI.ModOptions.Dict = {}
  local page = PZAPI.ModOptions:create("NPCCrew", "NPC Crew")
  local o = page:addKeyBind("CrewKey", "Open the crew window", 64)
  o.key = k
  return o
end
local function setSpeed()
  setKing(); keys["Fast Forward x3"] = 64; keys["Open the crew window"] = 64
end
keyBinding[#keyBinding + 1] = { value = "Fast Forward x3", key = 64 }
keyBinding[#keyBinding + 1] = { value = "Open the crew window", key = 64 }
expect("no NPC Crew options page: nothing to do", EmpireKeyClash.fixCrewWindow() == 0)
setSpeed(); local CK = loadCrew(64)
local s0 = saves
handlers.OnTick = {}
for _, h in ipairs(handlers.OnGameStart or {}) do h() end
for _, h in ipairs({ table.unpack(handlers.OnTick) }) do h(1) end
expect("game start moves the crew window key off F6 (Fast Forward x3) to Home", CK.key == 199)
expect("the new key is saved and console.txt names the clash", saves == s0 + 1
  and printed[#printed]:find("Crew window key moved to Home", 1, true) and printed[#printed]:find("Fast Forward x3", 1, true))
expect("Fast Forward x3 keeps F6", keys["Fast Forward x3"] == 64)
expect("next start: Home clashes with nothing, left alone", EmpireKeyClash.fixCrewWindow() == 0 and CK.key == 199)
setSpeed(); CK = loadCrew(0)
expect("an unset key (0 = the crew mod's F6) also moves", EmpireKeyClash.fixCrewWindow() == 1 and CK.key == 199)
setSpeed(); keys["Zoom in"] = 199; CK = loadCrew(64)
expect("Home already used -> Insert", EmpireKeyClash.fixCrewWindow() == 1 and CK.key == 210)
setSpeed(); keys["Zoom in"] = 13; keys["Open the crew window"] = 88; CK = loadCrew(88)
expect("his own key with no clash is kept, its own key row does not count", EmpireKeyClash.fixCrewWindow() == 0 and CK.key == 88)
setSpeed(); CK = loadCrew(64); CK.getValue = function() error("broken") end
expect("a broken option does not throw", select(1, pcall(EmpireKeyClash.fixCrewWindow)) == true)

getCore = function() error("no core") end
expect("a broken getCore does not throw", select(1, pcall(EmpireKeyClash.fixEngine)) == true)

realPrint(n .. " checks, " .. fails .. " failed")
if fails > 0 then error("keyclash: " .. fails .. " failed") end
