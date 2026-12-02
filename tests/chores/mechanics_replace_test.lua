-- Mock test for 48_QuickReplace.lua (29 Nov 2026): a filled slot is swapped (uninstall, then install)
-- when the uninstall test and the install table's own requirements pass. The checks that need no
-- tools run before any tool leaves the base; tools fetched for a swap that is then refused go back.
-- A part with its own install test is never swapped.
-- Run: node tests/chores/runner.js EmpireQoL/42/media/lua/client/48_QuickReplace.lua tests/chores/mechanics_replace_test.lua
unpack = unpack or table.unpack
function string.split(s, sep)
  local out = {}
  for piece in (s .. sep):gmatch("(.-)" .. sep:gsub("%p", "%%%0")) do out[#out + 1] = piece end
  return out
end
local handlers = {}
Events = setmetatable({}, {__index = function(t, name)
  local e = {Add = function(f) handlers[name] = handlers[name] or {}; table.insert(handlers[name], f) end,
             Remove = function(f) for i, h in ipairs(handlers[name] or {}) do if h == f then table.remove(handlers[name], i); return end end end}
  rawset(t, name, e); return e end})
local function fire(name, ...) for _, h in ipairs({table.unpack(handlers[name] or {})}) do h(...) end end

local lines = {}
local realprint = print
function print(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end; lines[#lines + 1] = table.concat(t, " ") end
local function lineWith(pat) for _, l in ipairs(lines) do if l:find(pat, 1, true) then return l end end; return nil end

local AL = {}; AL.__index = AL
local function list(t) return setmetatable({ t = t or {} }, AL) end
function AL:size() return #self.t end
function AL:get(i) return self.t[i + 1] end
function AL:isEmpty() return #self.t == 0 end

local Item = {}; Item.__index = Item
local function item(ft, cond) return setmetatable({ ft = ft, cond = cond or 100 }, Item) end
function Item:getFullType() return self.ft end
function Item:getCondition() return self.cond end
function Item:getContainer() return self.container end
function Item:getDisplayName() return self.ft end

local Cont = {}; Cont.__index = Cont
local function cont(items) local c = setmetatable({ items = {} }, Cont); for _, it in ipairs(items or {}) do c:addItem(it) end; return c end
function Cont:addItem(it) it.container = self; self.items[#self.items + 1] = it; return it end
function Cont:Remove(it) for i, x in ipairs(self.items) do if x == it then table.remove(self.items, i); return end end end
function Cont:getAllTypeRecurse(ft) local out = {}; for _, it in ipairs(self.items) do if it.ft == ft then out[#out + 1] = it end end; return list(out) end
function Cont:has(ft) for _, it in ipairs(self.items) do if it.ft == ft then return true end end; return false end

local playerInv = cont({ item("Base.Wrench") })
local P = {}
function P:getInventory() return playerInv end
function P:getPlayerNum() return 0 end
function getSpecificPlayer() return P end
local halos = {}
HaloTextHelper = { addTextWithArrow = function(_, t) halos[#halos + 1] = t end, getColorGreen = function() end, getColorWhite = function() end }
local held = {}
EmpireAutoChores = { hold = function(it) held[#held + 1] = it end }

-- vanilla's tests, cut down to what these parts use (Vehicles.lua InstallTest/UninstallTest.Default)
local KNOWN_RECIPES = {}
VehicleUtils = {
  getItems = function()
    local typeToItem = {}
    for _, it in ipairs(playerInv.items) do
      if it.cond > 0 then typeToItem[it.ft] = typeToItem[it.ft] or {}; table.insert(typeToItem[it.ft], it) end
    end
    return typeToItem, {}
  end,
  testItems = function(_, items, typeToItem)
    if not items then return true end
    for _, it in pairs(items) do if not (it.type and typeToItem[it.type]) then return false end end
    return true
  end,
  testProfession = function() return true end,
  testTraits = function() return true end,
  testRecipes = function(_, recipes)
    if not recipes or recipes == "" then return true end
    for _, r in ipairs(recipes:split(";")) do if not KNOWN_RECIPES[r] then return false end end
    return true
  end,
}
local canInCalls = 0
local function mkPart(veh, id, slotItem, o)
  local part = { id = id, it = slotItem, veh = veh, install = o.install, uninstall = o.uninstall, types = o.types }
  function part:getId() return self.id end
  function part:getInventoryItem() return self.it end
  function part:getCondition() return self.it and self.it.cond or 0 end
  function part:getTable(name) if name == "install" then return self.install end; if name == "uninstall" then return self.uninstall end end
  function part:getItemType() return list(self.types) end
  function part:getVehicle() return self.veh end
  return part
end
local function mkVeh()
  local v = { parts = {}, byId = {} }
  function v:getPartCount() return #self.parts end
  function v:getPartByIndex(i) return self.parts[i + 1] end
  function v:getPartById(id) return self.byId[id] end
  function v:add(p) self.parts[#self.parts + 1] = p; self.byId[p.id] = p end
  function v:canInstallPart(chr, part)   -- InstallTest.Default: an occupied slot is always "no"
    canInCalls = canInCalls + 1
    if part:getInventoryItem() then return false end
    local t, tt = VehicleUtils.getItems(0)
    return VehicleUtils.testRecipes(chr, part.install.recipes) and VehicleUtils.testItems(chr, part.install.items, t, tt)
  end
  function v:canUninstallPart(chr, part)
    if not part:getInventoryItem() then return false end
    local t, tt = VehicleUtils.getItems(0)
    return VehicleUtils.testItems(chr, part.uninstall.items, t, tt)
  end
  return v
end
local Q = {}
ISVehiclePartMenu = {
  onUninstallPart = function(_, part) Q[#Q + 1] = { kind = "uninstall", part = part:getId() } end,
  onInstallPart = function(_, part, it) Q[#Q + 1] = { kind = "install", part = part:getId(), item = it } end,
}
ISTimedActionQueue = { getTimedActionQueue = function() return { queue = Q } end }
local function qIndex(kind, id) for i, a in ipairs(Q) do if a.kind == kind and a.part == id then return i end end; return nil end

local spareDoor, spareTrunk, spareHood, spareMuffler, spareWindow, spareSeat =
  item("Base.EngineDoor", 90), item("Base.TrunkDoor", 90), item("Base.Hood", 90), item("Base.Muffler", 90), item("Base.Window", 90), item("Base.Seat", 90)
local spareSpoiler, spareBumper, crowbar = item("Base.Spoiler", 90), item("Base.Bumper", 90), item("Base.Crowbar")
local shelf = cont({ spareDoor, spareTrunk, spareHood, spareMuffler, spareWindow, spareSeat, item("Base.Jack"), spareSpoiler, spareBumper, crowbar })
local bcCalls, cachedCalls, invalidated = 0, 0, 0
function EmpireQoL_BaseContainers() bcCalls = bcCalls + 1; return { shelf } end
function EmpireQoL_BaseContainersCached() cachedCalls = cachedCalls + 1; return { shelf } end
EmpireBaseCache = { invalidate = function() invalidated = invalidated + 1 end }
local fetchCalls = {}
function EmpireQoL_FetchPartTools(_, part, which)   -- 45's export: pull the tables' tools from base
  fetchCalls[#fetchCalls + 1] = { part = part:getId(), which = table.concat(which or {}, ",") }
  local got, moves = {}, {}
  for _, tblName in ipairs(which or {}) do
    for _, want in pairs((part:getTable(tblName) or {}).items or {}) do
      if not playerInv:has(want.type) then
        for _, it in ipairs(shelf.items) do
          if it.ft == want.type then
            shelf:Remove(it); playerInv:addItem(it); got[#got + 1] = it.ft; moves[#moves + 1] = { it = it, from = shelf }; break
          end
        end
      end
    end
  end
  return got, moves
end

local wrenchTbl = { items = { { type = "Base.Wrench", count = 1 } } }
local veh = mkVeh()
veh:add(mkPart(veh, "EngineDoor", item("Base.EngineDoor", 10), { install = { items = wrenchTbl.items, test = "Vehicles.InstallTest.Default" }, uninstall = wrenchTbl, types = { "Base.EngineDoor" } }))
veh:add(mkPart(veh, "TrunkDoor", item("Base.TrunkDoor", 20), { install = { items = wrenchTbl.items, recipes = "Advanced Mechanics" }, uninstall = wrenchTbl, types = { "Base.TrunkDoor" } }))
veh:add(mkPart(veh, "Hood", item("Base.Hood", 15), { install = wrenchTbl, uninstall = { items = { { type = "Base.Screwdriver" } } }, types = { "Base.Hood" } }))
local jackTbl = { items = { { type = "Base.Jack", count = 1 } } }
veh:add(mkPart(veh, "Muffler", item("Base.Muffler", 5), { install = jackTbl, uninstall = jackTbl, types = { "Base.Muffler" } }))
veh:add(mkPart(veh, "Window", nil, { install = wrenchTbl, uninstall = wrenchTbl, types = { "Base.Window" } }))
veh:add(mkPart(veh, "Seat", item("Base.Seat", 10), { install = { items = wrenchTbl.items, requireInstalled = "Frame" }, uninstall = wrenchTbl, types = { "Base.Seat" } }))
veh:add(mkPart(veh, "Frame", nil, { install = nil, uninstall = nil, types = { "Base.Frame" } }))
veh:add(mkPart(veh, "Spoiler", item("Base.Spoiler", 10), { install = { items = wrenchTbl.items, test = "Vehicles.InstallTest.ModSpoiler" }, uninstall = wrenchTbl, types = { "Base.Spoiler" } }))
veh:add(mkPart(veh, "Bumper", item("Base.Bumper", 10), { install = { items = { { type = "Base.BlowTorch" } } }, uninstall = { items = { { type = "Base.Crowbar" } } }, types = { "Base.Bumper" } }))

assert(load(SRC, "quickreplace"))()
local n, fails = 0, 0
local function expect(name, c) n = n + 1; if c then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name) end end

-- the one right-click entry, and the cheap source behind it
ISVehicleMenu = { getVehicleToInteractWith = function() return veh end }
local ctx = { opts = {} }
function ctx:addOption(label, target, fn, arg) self.opts[#self.opts + 1] = { label = label, target = target, fn = fn, arg = arg } end
fire("OnFillWorldObjectContextMenu", 0, ctx, {}, false)
expect("one Quick fix vehicle entry offered near base storage", #ctx.opts == 1 and ctx.opts[1].label == "Empire: Quick fix vehicle")
expect("the offer check uses the cached reader, not a base re-sweep", bcCalls == 0 and cachedCalls == 1)

lines = {}
EmpireQoL_QuickReplace(P, veh)
local u, i = qIndex("uninstall", "EngineDoor"), qIndex("install", "EngineDoor")
expect("wrecked filled slot: uninstall queued, then install of the spare (canInstallPart alone always said no)",
  u ~= nil and i ~= nil and u < i and Q[i].item == spareDoor)
expect("the spare rode onto the player and is held", spareDoor.container == playerInv and held[1] == spareDoor)
expect("install table's recipe missing: no swap, the spare stays on the shelf",
  qIndex("uninstall", "TrunkDoor") == nil and spareTrunk.container == shelf)
expect("uninstall tool nowhere: no swap, named as the uninstall gate",
  qIndex("uninstall", "Hood") == nil and spareHood.container == shelf and (lineWith("Hood (15%): skill/recipe/tool gate (uninstall)") ~= nil))
expect("tools are fetched from base before the gate: the jack makes the muffler swap possible",
  qIndex("install", "Muffler") ~= nil and playerInv:has("Base.Jack"))
local fetchedFor = {}
for _, c in ipairs(fetchCalls) do fetchedFor[c.part] = c.which end
expect("a filled slot fetches both tables' tools, an empty one only the install tools",
  fetchedFor.Muffler == "uninstall,install" and fetchedFor.Window == "install")
expect("empty slot still goes through canInstallPart, install only", canInCalls >= 1 and qIndex("install", "Window") ~= nil and qIndex("uninstall", "Window") == nil)
expect("requireInstalled part missing: no swap", qIndex("uninstall", "Seat") == nil and spareSeat.container == shelf)
expect("an install table naming vanilla's Default test still swaps", Q[i] ~= nil and Q[i].part == "EngineDoor")
expect("a part with its own install test is not swapped: no uninstall, the spare stays, named in the skip line",
  qIndex("uninstall", "Spoiler") == nil and spareSpoiler.container == shelf and lineWith("Spoiler (10%): own install test") ~= nil)
expect("a gate that needs no tools runs first: nothing is fetched for the trunk door (recipe missing)", fetchedFor.TrunkDoor == nil)
expect("tools fetched for a swap the install test then refuses go back on the shelf",
  qIndex("uninstall", "Bumper") == nil and crowbar.container == shelf and not playerInv:has("Base.Crowbar")
  and lineWith("Bumper (10%): skill/recipe/tool gate (install)") ~= nil)
expect("one summary line with the queued and skipped counts", lineWith("QuickReplace: queued=3 skipped=5") ~= nil)
expect("spares left the base: the base index is invalidated", invalidated == 1)

-- the visible combined action hands off to repair only after replacements drain
local repairCalls = 0
EmpireQoL_QuickRepair = function(_, v, pass, session)
  repairCalls = repairCalls + 1
  if session and session.onDone then session.onDone({}) end
end
Q = {}
ctx.opts[1].fn(ctx.opts[1].target, ctx.opts[1].arg)
for _ = 1, 30 do fire("OnTick") end
expect("Quick fix vehicle runs the repair stage after the replacement queue drains", repairCalls == 1
  and lineWith("QuickFixVehicle: complete") ~= nil)

realprint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then os.exit(1) end
