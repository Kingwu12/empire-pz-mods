-- Mock test for 44_CraftFromBase.lua and 46_M998PartCompat.lua (29 Nov 2026): panel refreshes read the
-- cached base list (peek) and clicks the fresh one (get); the no-base proximity scan is not redone on
-- every refresh; telemetry is quiet; the dead ISCraftInputItems shim is gone; the M998 bridge only
-- hooks when a target item exists, walks each container once and skips QuickRepair's hidden menus.
-- Run: node tests/chores/runner.js EmpireQoL/42/media/lua/client/44_CraftFromBase.lua tests/chores/mechanics_craft_test.lua EmpireQoL/42/media/lua/client/46_M998PartCompat.lua
unpack = unpack or table.unpack
local handlers = {}
Events = setmetatable({}, {__index = function(t, name)
  local e = {Add = function(f) handlers[name] = handlers[name] or {}; table.insert(handlers[name], f) end,
             Remove = function(f) for i, h in ipairs(handlers[name] or {}) do if h == f then table.remove(handlers[name], i); return end end end}
  rawset(t, name, e); return e end})
local function fire(name, ...) for _, h in ipairs({table.unpack(handlers[name] or {})}) do h(...) end end

local lines = {}
local realprint = print
function print(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end; lines[#lines + 1] = table.concat(t, " ") end
local function logged(pat) local n = 0; for _, l in ipairs(lines) do if l:find(pat, 1, true) then n = n + 1 end end; return n end
local n, fails = 0, 0
local function expect(name, c) n = n + 1; if c then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name) end end

local AL = {}; AL.__index = AL
local function list(t) return setmetatable({ t = t or {} }, AL) end
function AL:size() return #self.t end
function AL:get(i) return self.t[i + 1] end
function AL:add(x) self.t[#self.t + 1] = x end
function AL:isEmpty() return #self.t == 0 end
local function has(l, x) for _, v in ipairs(l.t) do if v == x then return true end end; return false end

local now = 5000000
function getTimestampMs() return now end
local invC, shelfC, crateC = { name = "inv" }, { name = "shelf" }, { name = "crate" }

-- world: the proximity scan walks getGridSquare; one crate stands near the player
local squares = 0
local crateObj = { getContainerCount = function() return 1 end, getContainerByIndex = function() return crateC end }
local crateSq = { getObjects = function() return list({ crateObj }) end }
function getCell() return { getGridSquare = function(_, x, y, z) squares = squares + 1; if x == 101 and y == 100 and z == 0 then return crateSq end; return nil end } end
local P = { getSquare = function() return { getX = function() return 100 end, getY = function() return 100 end } end }
function getSpecificPlayer() return P end

-- base registry and cache (31_BaseCache's API)
local activeBase = { name = "Home" }
EmpireBases = { activeBase = function() return activeBase end }
local gets, built = 0, nil
EmpireBaseCache = {
  get = function() gets = gets + 1; if activeBase then built = { base = "Home", containers = { shelfC } }; return built end; return { containers = {} } end,
  peek = function() return built end,
  invalidate = function() end,
}

ISInventoryPaneContextMenu = { getContainers = function() return list({ invC }) end }
ISBuildPanel = {
  updateContainers = function(self) self.conts = ISInventoryPaneContextMenu.getContainers(self.player) end,
  createBuildIsoEntity = function(self) self.conts = ISInventoryPaneContextMenu.getContainers(self.player) end,
}
local cii = function(self) self.conts = ISInventoryPaneContextMenu.getContainers(self.player) end
ISCraftInputItems = { updateContainers = cii }
local made = { getFullType = function() return "Base.Plank" end, getDisplayName = function() return "Plank" end, getCondition = function() return 100 end }
local addOrDrop = function() end
Actions = { addOrDropItem = addOrDrop }
ISHandcraftAction = {
  start = function() end,
  performRecipe = function(self) Actions.addOrDropItem(self.character, made) end,
}

ArrayList = { new = function() return list({}) end }
-- Neat Building's build window (Workshop 3536052310, nb_buildingpanel.lua 42.22): updateContainers hands the logic
-- ISInventoryPaneContextMenu.getContainers; createBuildIsoEntity(true) is what its "onUpdateContainers" listener calls.
local nbCreates = 0
NB_BuildingPanel = {
  updateContainers = function(self) self.logic:setContainers(ISInventoryPaneContextMenu.getContainers(self.player)) end,
  createBuildIsoEntity = function(self, dontSetDrag) nbCreates = nbCreates + 1 end,
}
local buildOrder = {}
ISBuildIsoEntity = { create = function(self) buildOrder[#buildOrder + 1] = "create"; if probeAtCreate then probeAtCreate() end; return "built" end }

assert(load(SRC, "craftfrombase"))()
fire("OnGameStart"); fire("OnTick")

-- 1. base set: refreshes peek, clicks get --------------------------------------------------
local panel = { player = P }
lines = {}
for _ = 1, 50 do ISBuildPanel.updateContainers(panel) end
expect("50 build-panel refreshes build the base index at most once (was a get() per refresh)", gets <= 1)
expect("the refresh list still carries the base storage", has(panel.conts, shelfC) and has(panel.conts, invC))
local g0 = gets
ISBuildPanel.createBuildIsoEntity(panel)
expect("a build click reads the fresh index (get)", gets == g0 + 1 and has(panel.conts, shelfC))
expect("getContainers is restored after the call", ISInventoryPaneContextMenu.getContainers({}).t[2] == nil)
expect("no per-refresh telemetry lines", logged("storage containers visible") == 0 and logged("fired; storage source") == 0)

-- 2. the dead ISCraftInputItems shim is gone ------------------------------------------------
expect("ISCraftInputItems:updateContainers is left as it was", ISCraftInputItems.updateContainers == cii)

-- 3. quiet craft actions ----------------------------------------------------------------------
lines = {}
ISHandcraftAction.start({ character = P })
ISHandcraftAction.performRecipe({ character = P })
expect("craft action start and output print nothing (DEBUG off)", logged("action-start containers reset") == 0 and logged("craft OUTPUT") == 0)
expect("Actions.addOrDropItem is untouched", Actions.addOrDropItem == addOrDrop)

-- 4. no base: the proximity scan is shared by refreshes for a minute ---------------------------
activeBase = nil
squares = 0
ISBuildPanel.updateContainers(panel)
local oneScan = squares
expect("no base: the refresh scans the ground once and finds the crate", oneScan > 0 and has(panel.conts, crateC))
now = now + 20000
ISBuildPanel.updateContainers(panel)
expect("no base: a refresh 20 s later reuses the scan (was re-scanned after 10 s)", squares == oneScan and has(panel.conts, crateC))
ISBuildPanel.createBuildIsoEntity(panel)
expect("no base: a click 20 s later scans afresh", squares == 2 * oneScan)
now = now + 70000
ISBuildPanel.updateContainers(panel)
expect("no base: a refresh after a minute scans again", squares == 3 * oneScan)
expect("the proximity radius is exported for QuickRepair's halo", EmpireQoL_ProximityRadius == 16)

-- 4b. build consume step (29 Nov 2026: every build ended in "consume failed") ----------------------
-- performCurrentRecipe consumes the in-progress copy taken when the ghost was placed and refuses a
-- container more than 2.5 tiles away, so right before consume: fetch, keep containers in reach,
-- re-pick, re-copy with startCraftAction(nil), then let the game's create run.
local function wc(name, sq, part)
  local c = { name = name }
  c.getOutermostContainer = function() return c end
  c.getVehiclePart = function() return part end
  c.getSquare = function() return sq end
  c.getType = function() return name end
  c.getParent = function() return nil end
  return c
end
local function veh(ok) return { getVehicle = function() return { canAccessContainer = function() return ok end } end, getIndex = function() return 1 end } end
local nearC = wc("near", { DistToProper = function() return 1.4 end })
local farC = wc("far", { DistToProper = function() return 6 end })
local trunkC, gloveC = wc("trunk", nil, veh(true)), wc("glovebox", nil, veh(false))
local bagC = { name = "bag", getOutermostContainer = function() return nearC end }
ISInventoryPaneContextMenu.getContainers = function() return list({ invC, bagC, nearC, farC, trunkC, gloveC }) end
local logicConts, canPerform = nil, true
-- the game's own test (BaseCraftingLogic.isContainersAccessible, read in the 42.22.2 jar): every entry's outermost
-- container must pass -- vehicle part reachable, else within 2.5 tiles, and no built box locked to you.
-- gameRefuses holds containers the game refuses for a reason the copied rules can't see (v11's real failure).
local gameRefuses = {}
local function gameReach(c)
  if gameRefuses[c] then return false end
  local o = c.getOutermostContainer and c:getOutermostContainer() or c
  local part = o.getVehiclePart and o:getVehiclePart() or nil
  if part and part:getVehicle() and not part:getVehicle():canAccessContainer(part:getIndex()) then return false end
  if not part and o.getSquare and o:getSquare() and o:getSquare():DistToProper() > 2.5 then return false end
  local pa = o.getParent and o:getParent() or nil
  if pa and pa._t == "IsoThumpable" then
    if pa:getLockedByCode() > 0 then return false end
    if pa:isLockedByPadlock() and pa:getKeyId() ~= 55 then return false end
  end
  return true
end
local accessCalls = 0
local manualMode = true          -- the build window always sets manual select (ISBuildWidgetIngredientsInputs)
local canPerformAuto = nil       -- nil: same answer in both modes
local logic = {
  setContainers = function(_, l) buildOrder[#buildOrder + 1] = "set"; logicConts = l end,
  getContainers = function() return logicConts end,
  isManualSelectInputs = function() return manualMode end,
  setManualSelectInputs = function(_, v) buildOrder[#buildOrder + 1] = "manual:" .. tostring(v); manualMode = v end,
  isContainersAccessible = function(_, l)
    accessCalls = accessCalls + 1
    for i = 0, l:size() - 1 do if not gameReach(l:get(i)) then return false end end
    return true
  end,
  autoPopulateInputs = function() buildOrder[#buildOrder + 1] = "repick" end,
  startCraftAction = function(_, a) buildOrder[#buildOrder + 1] = "sync:" .. tostring(a) end,
  canPerformCurrentRecipe = function()
    if not manualMode and canPerformAuto ~= nil then return canPerformAuto end
    return canPerform
  end,
  getRecipe = function() return "LogicRecipe" end,
}
local gameManualAtCreate = nil
probeAtCreate = function() gameManualAtCreate = manualMode end
local fetchedFor = {}
local realFetch = EmpireQoL_FetchForRecipe
EmpireQoL_FetchForRecipe = function(_, rec) fetchedFor[#fetchedFor + 1] = rec; return 0 end
local cheatOn = false
local builder = { isBuildCheat = function() return cheatOn end }
lines = {}
buildOrder = {}
local r = ISBuildIsoEntity.create({ character = builder, buildPanelLogic = logic, craftRecipe = "Beacon" })
expect("consume step runs in order: reach list, automatic inputs, re-pick, re-copy, the game's create, manual mode back",
  table.concat(buildOrder, ",") == "set,manual:false,repick,sync:nil,create,manual:true" and r == "built")
expect("the game consumes in automatic mode (the live item list, not the stale manual copy)", gameManualAtCreate == false)
expect("the player's manual-select choice is back after the build", manualMode == true)
expect("containers in reach stay (inventory, bag, near box, open trunk)",
  logicConts and has(logicConts, invC) and has(logicConts, bagC) and has(logicConts, nearC) and has(logicConts, trunkC))
expect("a box 6 tiles away and a car part you can't reach are dropped", not has(logicConts, farC) and not has(logicConts, gloveC) and logicConts:size() == 4)
expect("missing materials are fetched for the recipe being built", fetchedFor[1] == "Beacon")
expect("one telemetry line per build, naming what it did",
  logged("consume-time resync v13 '?' (4 containers in reach, 2 refused by the game's reach test dropped [far@loose, glovebox@vehicle], 0 put back by another hook and removed, 4 in the list the game checks, inputs automatic for the consume, in-progress copy refreshed); canPerform = true, containers accessible = true") == 1)
-- v12 (29 Nov 2026, King: "building still fucked i still can't build the crew station"): v11 kept a container that
-- passed the copied rules but failed the game's test, so the consume refused. Now the game judges each container.
local oddC = wc("odd", { DistToProper = function() return 1 end })
gameRefuses[oddC] = true
ISInventoryPaneContextMenu.getContainers = function() return list({ invC, nearC, oddC }) end
buildOrder, lines = {}, {}
ISBuildIsoEntity.create({ character = builder, buildPanelLogic = logic, craftRecipe = "Beacon" })
expect("v12: a container the game refuses is dropped even when the copied rules would keep it",
  has(logicConts, invC) and has(logicConts, nearC) and not has(logicConts, oddC) and logicConts:size() == 2)
expect("v12: the kept list passes the game's test, and the dropped one is named",
  logged("1 refused by the game's reach test dropped [odd@loose]") == 1 and logged("containers accessible = true") == 1)
gameRefuses[oddC] = nil
ISInventoryPaneContextMenu.getContainers = function() return list({ invC, bagC, nearC, farC, trunkC, gloveC }) end
-- the live list can't pay but the manual picks might: hand the game back its manual mode (v10 path)
buildOrder, lines = {}, {}
canPerformAuto = false
ISBuildIsoEntity.create({ character = builder, buildPanelLogic = logic, craftRecipe = "Beacon" })
expect("automatic inputs can't pay: back to manual before the game's create, nothing flipped after",
  table.concat(buildOrder, ",") == "set,manual:false,repick,sync:nil,manual:true,repick,sync:nil,create" and gameManualAtCreate == true)
expect("the fallback says so in its line", logged("inputs manual (fallback)") == 1)
canPerformAuto = nil
-- a window left in automatic mode stays automatic, nothing flipped
manualMode = false
buildOrder = {}
ISBuildIsoEntity.create({ character = builder, buildPanelLogic = logic, craftRecipe = "Beacon" })
expect("automatic window: no mode flips", table.concat(buildOrder, ",") == "set,repick,sync:nil,create" and manualMode == false)
manualMode = true
-- a built box locked by code, or by padlock without the key, is out of reach (performCurrentRecipe refuses it)
local function thump(code, pad, key)
  return { _t = "IsoThumpable", getLockedByCode = function() return code end, isLockedByPadlock = function() return pad end, getKeyId = function() return key end }
end
local codeC, padC, keyedC = wc("code", { DistToProper = function() return 1 end }), wc("pad", { DistToProper = function() return 1 end }), wc("keyed", { DistToProper = function() return 1 end })
codeC.getParent = function() return thump(1234, false, 0) end
padC.getParent = function() return thump(0, true, 77) end
keyedC.getParent = function() return thump(0, true, 55) end
ISInventoryPaneContextMenu.getContainers = function() return list({ invC, codeC, padC, keyedC }) end
local realInstanceof = instanceof
instanceof = function(o, t) if type(o) == "table" and o._t then return o._t == t end; return realInstanceof and realInstanceof(o, t) or false end
builder.getInventory = function() return { haveThisKeyId = function(_, id) return id == 55 and {} or nil end } end
cheatOn = false
buildOrder = {}
ISBuildIsoEntity.create({ character = builder, buildPanelLogic = logic, craftRecipe = "Beacon" })
expect("code-locked box and padlocked box without key are dropped; padlock with your key stays",
  has(logicConts, invC) and has(logicConts, keyedC) and not has(logicConts, codeC) and not has(logicConts, padC))
instanceof = realInstanceof
ISInventoryPaneContextMenu.getContainers = function() return list({ invC, bagC, nearC, farC, trunkC, gloveC }) end
buildOrder, fetchedFor = {}, {}
ISBuildIsoEntity.create({ character = builder, buildPanelLogic = logic, craftRecipe = false })
expect("no craftRecipe on the ghost: the logic's recipe is fetched for", fetchedFor[1] == "LogicRecipe")
cheatOn = true
buildOrder, fetchedFor = {}, {}
ISBuildIsoEntity.create({ character = builder, buildPanelLogic = logic, craftRecipe = "Beacon" })
expect("build cheat: nothing fetched or touched, the game's create still runs", table.concat(buildOrder, ",") == "create" and #fetchedFor == 0)
buildOrder = {}
ISBuildIsoEntity.create({ character = builder })
expect("no build logic (old-style build): the game's create runs untouched", table.concat(buildOrder, ",") == "create")
-- v13 (29 Nov 2026, King: "i literally have all the items in my inventory... but i still can't build"). v12's console:
-- 8 in reach, 0 refused, still "containers accessible = false". The game's setContainers fires "onUpdateContainers"
-- when the items change; Neat Building's listener calls createBuildIsoEntity(true), and our own hook on that refreshed
-- the window with the base shelves added. Mocked the same way: a setContainers that changes the set fires the listener.
cheatOn = false
manualMode = true
local baseFarC = wc("baseshelf", { DistToProper = function() return 30 end })
local realBC, realBCC = EmpireQoL_BaseContainers, EmpireQoL_BaseContainersCached
EmpireQoL_BaseContainers = function() return { baseFarC } end
EmpireQoL_BaseContainersCached = function() return { baseFarC } end
local nbPanel = setmetatable({ player = P, logic = logic }, { __index = NB_BuildingPanel })   -- a real panel instance
local function sameSet(a, b)
  if not a or not b or a:size() ~= b:size() then return false end
  for i = 0, a:size() - 1 do if not has(b, a:get(i)) then return false end end
  return true
end
local extraHook = nil   -- some other mod re-adding a box on the same event, hold or not
local plainSet = logic.setContainers
local depth = 0
logic.setContainers = function(self, l)
  local changed = not sameSet(logicConts, l)
  plainSet(self, l)
  if changed and depth < 5 then
    depth = depth + 1
    NB_BuildingPanel.createBuildIsoEntity(nbPanel, true)
    if extraHook then extraHook() end
    depth = depth - 1
  end
end
ISInventoryPaneContextMenu.getContainers = function() return list({ invC, nearC }) end
-- first: out of a build, Neat's refresh still shows the base shelves (the build window's counts need them)
NB_BuildingPanel.updateContainers(nbPanel)
expect("v13: outside a build the window's refresh still carries the base shelves", has(logicConts, baseFarC))
local atCreate = nil
probeAtCreate = function() atCreate = logicConts end
buildOrder, lines, fetchedFor = {}, {}, {}
local creates0 = nbCreates
ISBuildIsoEntity.create({ character = builder, buildPanelLogic = logic, craftRecipe = "Beacon" })
expect("v13: Neat Building's listener ran during the build (the real chain)", nbCreates > creates0)
expect("v13: the list the game checks at create has no far base shelf", atCreate and not has(atCreate, baseFarC)
  and has(atCreate, invC) and has(atCreate, nearC))
expect("v13: the game's own test passes on it", logged("containers accessible = true") == 1)
expect("v13: Neat's listener does not fetch again mid-build (once, by our create)", #fetchedFor == 1)
NB_BuildingPanel.updateContainers(nbPanel)
expect("v13: after the build the hold is off, the window sees the base again", has(logicConts, baseFarC))
-- another hook re-adding a far box on the same event: caught by the re-check right before the game pays
local readds = 0
extraHook = function()   -- re-adds once, the way a refresh with a stale list would
  if readds > 0 then return end
  readds = readds + 1
  local l = list({}); for i = 0, logicConts:size() - 1 do l:add(logicConts:get(i)) end
  l:add(farC); plainSet(logic, l) end
buildOrder, lines = {}, {}
ISBuildIsoEntity.create({ character = builder, buildPanelLogic = logic, craftRecipe = "Beacon" })
expect("v13: a box put back by another hook is removed before the game checks", atCreate and not has(atCreate, farC)
  and has(atCreate, invC) and has(atCreate, nearC))
expect("v13: and the line names it", logged("1 put back by another hook and removed [far@loose]") == 1
  and logged("containers accessible = true") == 1)
extraHook = nil
-- the game's create throws: the hold still comes off
probeAtCreate = function() error("boom") end
local okc = pcall(ISBuildIsoEntity.create, { character = builder, buildPanelLogic = logic, craftRecipe = "Beacon" })
probeAtCreate = function() gameManualAtCreate = manualMode end
NB_BuildingPanel.updateContainers(nbPanel)
expect("v13: a create that throws still passes the error on and lifts the hold", okc == false and has(logicConts, baseFarC))
logic.setContainers = plainSet
EmpireQoL_BaseContainers, EmpireQoL_BaseContainersCached = realBC, realBCC
EmpireQoL_FetchForRecipe = realFetch
ISInventoryPaneContextMenu.getContainers = function() return list({ invC }) end

-- 46: M998 bridge ------------------------------------------------------------------------------
local fullTypeCalls = 0
local Item = {}; Item.__index = Item
local function item(ft, cond) return setmetatable({ ft = ft, cond = cond or 100 }, Item) end
function Item:getFullType() fullTypeCalls = fullTypeCalls + 1; return self.ft end
function Item:getCondition() return self.cond end
function Item:setCondition(c) self.cond = c end
function Item:getDisplayName() return self.ft end
local Cont = {}; Cont.__index = Cont
local KNOWN = {}
local function cont(items) return setmetatable({ items = items or {} }, Cont) end
function Cont:getItems() return list({ table.unpack(self.items) }) end
function Cont:AddItem(ft) if not KNOWN[ft] then return nil end; local it = item(ft); self.items[#self.items + 1] = it; return it end
function Cont:Remove(it) for i, x in ipairs(self.items) do if x == it then table.remove(self.items, i); return end end end
function Cont:has(ft) for _, it in ipairs(self.items) do if it.ft == ft then return it end end; return nil end
function instanceof() return false end
function getItem(ft) if KNOWN[ft] then return { ft = ft } end; return nil end
ScriptManager = { instance = { FindItem = function(_, ft) if KNOWN[ft] then return { ft = ft } end; return nil end } }
HaloTextHelper = { addTextWithArrow = function() end, getColorGreen = function() end }
local pInv = cont()
local M = { getInventory = function() return pInv end }
local baseShelf = cont()
EmpireQoL_BaseContainers = function() return { baseShelf } end

local function loadBridge()
  handlers = {}
  ISVehicleMechanics = { setVehicle = function() return "set" end, createChildren = function() end, doPartContextMenu = function() return "menu" end }
  ISVehicleTuning2 = { createChildren = function() end }
  local orig = ISVehicleMechanics.setVehicle
  lines = {}
  assert(load(SRC2, "m998compat"))()
  fire("OnGameStart"); fire("OnTick")
  return orig
end

-- 5. no M998 target items in this game: no hooks ------------------------------------------------
local orig = loadBridge()
expect("no target items: no hooks installed", ISVehicleMechanics.setVehicle == orig and logged("hooked") == 0)
expect("no target items: one 'bridge off' line", logged("bridge off") == 1 and #lines == 1)

-- 5b. KI5 new-name items exist, no target: the condition floor still runs, nothing converts ---------
KNOWN["Base.92amgeneralM998BullbarA"] = true
orig = loadBridge()
expect("sources but no targets: hooks still go in for the condition floor", ISVehicleMechanics.setVehicle ~= orig and logged("condition floor only") == 1)
local bar0 = item("Base.92amgeneralM998BullbarA", 0)
pInv.items = { bar0 }
now = now + 11000
lines = {}
ISVehicleMechanics.setVehicle({ character = M })
expect("sources but no targets: a crafted part at condition 0 is lifted to 100, not converted, no spawn failure",
  bar0.cond == 100 and pInv:has(bar0.ft) and logged("spawnFail=0") == 1)
KNOWN["Base.92amgeneralM998BullbarA"] = nil

-- 6. Papa_Chad's bull bar exists: bridge on, one walk, only real targets --------------------------
KNOWN["Base.M998_Bull_Bar2"] = true
orig = loadBridge()
expect("target present: hooks installed, 'bridge on' line", ISVehicleMechanics.setVehicle ~= orig and logged("bridge on") == 1 and logged("hooked") == 4)
local bar = item("Base.92amgeneralM998BullbarA", 0)
pInv.items = { bar, item("Base.Hammer"), item("Base.Nails") }
baseShelf.items = { item("Base.92amgeneralM998FrontArmor"), item("Base.Plank"), item("Base.M998_Bull_Bar2", 0) }
fullTypeCalls = 0
now = now + 11000
lines = {}
local r = ISVehicleMechanics.setVehicle({ character = M })
local newBar = pInv:has("Base.M998_Bull_Bar2")
expect("the crafted bull bar becomes the installable one, condition lifted to 100", r == "set" and newBar and newBar.cond == 100 and not pInv:has(bar.ft))
expect("an installed-vintage bar at condition 0 in base is lifted to 100", baseShelf:has("Base.M998_Bull_Bar2").cond == 100)
expect("an armor whose target does not exist is left alone, no spawn failure", baseShelf:has("Base.92amgeneralM998FrontArmor") and logged("spawnFail=0") == 1)
expect("one walk per container: each item's type read once (+1 per converted part)", fullTypeCalls <= 6 + 1)

-- 7. QuickRepair's hidden part menus do not sweep; a sweep with nothing to do is quiet ---------------
local bar2 = item("Base.92amgeneralM998BullbarB")
pInv.items = { bar2 }
now = now + 11000
lines = {}
ISVehicleMechanics.doPartContextMenu({ character = M, inhibitAutoMechanics_doPartContextMenu = true })
expect("inhibit flag: no sweep", pInv:has(bar2.ft) and #lines == 0)
ISVehicleMechanics.doPartContextMenu({ character = M })
expect("an ordinary part right-click still converts", pInv:has("Base.M998_Bull_Bar2") and not pInv:has(bar2.ft))
pInv.items = { item("Base.Hammer") }
baseShelf.items = { item("Base.Plank") }
now = now + 11000
lines = {}
ISVehicleMechanics.setVehicle({ character = M })
expect("a sweep that finds nothing prints nothing", #lines == 0)

-- REACH (30 Nov 2026, King building outer walls): within EmpireBases.REACH outside the base the build/craft source is
-- the base's live boxes PLUS the boxes within RADIUS of the player (the crate by the wall); inside it stays the index.
do
  local wallShelf = { name = "wallshelf" }
  local savedNear, savedGetNear, savedPeekNear = EmpireBases.nearBase, EmpireBaseCache.getNear, EmpireBaseCache.peekNear
  local nearMode = "out"
  local savedActive = activeBase
  activeBase = { name = "Home" }
  EmpireBases.nearBase = function() if nearMode == "in" then return activeBase, false elseif nearMode == "out" then return activeBase, true end return nil end
  EmpireBaseCache.getNear = function() if nearMode == "out" then return { base = activeBase, containers = { wallShelf }, outside = true } end
    if nearMode == "in" then return EmpireBaseCache.get() end return nil end
  EmpireBaseCache.peekNear = function() return { base = "Home", containers = { wallShelf } } end
  now = now + 120000
  local got = realBC(P)
  local hasShelf, hasCrate = false, false
  for _, c in ipairs(got or {}) do if c == wallShelf then hasShelf = true end if c == crateC then hasCrate = true end end
  expect("outside within the reach: base boxes and the crate beside you", hasShelf and hasCrate and #got == 2)
  now = now + 120000
  local cached = realBCC(P)
  local cShelf, cCrate = false, false
  for _, c in ipairs(cached or {}) do if c == wallShelf then cShelf = true end if c == crateC then cCrate = true end end
  expect("panel refresh outside within the reach: the same two, without a rebuild", cShelf and cCrate)
  nearMode = "in"
  local gin = realBC(P)
  expect("inside the base: the base index only, as before", gin and #gin == 1 and gin[1] == shelfC)
  EmpireBases.nearBase, EmpireBaseCache.getNear, EmpireBaseCache.peekNear = savedNear, savedGetNear, savedPeekNear
  activeBase = savedActive
end

-- lag hunt (1 Dec 2026): a slow shimmed build call names itself with its container count, at most once per 5 s
do
  local savedGC = ISInventoryPaneContextMenu.getContainers
  ISInventoryPaneContextMenu.getContainers = function() now = now + 150; return list({ invC }) end
  lines = {}
  local pnl = { player = P }
  now = now + 60000; ISBuildPanel.updateContainers(pnl)
  local one = logged("CraftFromBase: ISBuildPanel:updateContainers took 150 ms (")
  local named = logged("containers in its list)")
  now = now + 1000; ISBuildPanel.updateContainers(pnl)
  local two = logged(" took ")
  ISInventoryPaneContextMenu.getContainers = function() now = now + 20; return list({ invC }) end
  now = now + 10000; ISBuildPanel.updateContainers(pnl)
  local quick = logged(" took ")
  ISInventoryPaneContextMenu.getContainers = savedGC
  expect("a 150 ms build-panel refresh prints one line naming the call and its list size", one == 1 and named == 1)
  expect("a second slow refresh 1 s later is not printed", two == 1)
  expect("a 20 ms refresh is silent", quick == 1)
end

realprint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then os.exit(1) end
