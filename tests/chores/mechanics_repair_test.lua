-- Mock test for the instant Empire vehicle workshop allocator.
-- Run: node tests/chores/runner.js EmpireQoL/42/media/lua/client/47_QuickRepair.lua tests/chores/mechanics_repair_test.lua
unpack = unpack or table.unpack

local handlers = {}
Events = setmetatable({}, { __index = function(t, name)
  local e = {
    Add = function(f) handlers[name] = handlers[name] or {}; handlers[name][#handlers[name] + 1] = f end,
    Remove = function(f) for i, h in ipairs(handlers[name] or {}) do if h == f then table.remove(handlers[name], i); break end end end,
  }
  rawset(t, name, e); return e
end })

local lines, halos = {}, {}
local realprint = print
function print(...)
  local row = {}; for i = 1, select("#", ...) do row[#row + 1] = tostring(select(i, ...)) end
  lines[#lines + 1] = table.concat(row, " ")
end
local function lineWith(s) for _, line in ipairs(lines) do if line:find(s, 1, true) then return line end end end

local AL = {}; AL.__index = AL
local function list(values) return setmetatable({ values = values or {} }, AL) end
function AL:size() return #self.values end
function AL:get(i) return self.values[i + 1] end
function AL:isEmpty() return #self.values == 0 end

local Item = {}; Item.__index = Item
local nextId = 0
local function item(ft, opts)
  opts = opts or {}; nextId = nextId + 1
  return setmetatable({ ft = ft, uses = opts.uses, useDelta = opts.useDelta or 0.1,
    condition = opts.condition == nil and 100 or opts.condition, tags = opts.tags or {}, id = nextId }, Item)
end
function Item:getFullType() return self.ft end
function Item:getCurrentUses() return self.uses or 0 end
function Item:getUseDelta() return self.useDelta end
function Item:setUsedDelta(delta) self.uses = math.floor(delta / self.useDelta + 0.5) end
function Item:syncItemFields() self.synced = (self.synced or 0) + 1 end
function Item:getContainer() return self.container end
function Item:getCondition() return self.condition end
function Item:setCondition(v) self.condition = v end
function Item:isBroken() return self.condition <= 0 end
function Item:setItemCapacity(v) self.capacity = v end
function Item:getID() return self.id end

function instanceof(obj, cls)
  if cls == "DrainableComboItem" then return getmetatable(obj) == Item and obj.uses ~= nil end
  if cls == "InventoryItem" then return getmetatable(obj) == Item end
  return false
end

local Cont = {}; Cont.__index = Cont
local function container(name, items)
  local c = setmetatable({ name = name, items = {}, reads = 0 }, Cont)
  for _, it in ipairs(items or {}) do c:addItem(it) end
  return c
end
function Cont:addItem(it) it.container = self; self.items[#self.items + 1] = it; return it end
function Cont:Remove(it)
  if self.failItem == it then error("mock removal failure") end
  for i, value in ipairs(self.items) do
    if value == it then table.remove(self.items, i); it.container = nil; return end
  end
  error("item not in container")
end
function Cont:getAllTypeRecurse(ft)
  self.reads = self.reads + 1
  local out = {}; for _, it in ipairs(self.items) do if it.ft == ft then out[#out + 1] = it end end
  return list(out)
end
function Cont:getFirstTagEvalRecurse(tag, predicate)
  for _, it in ipairs(self.items) do if it.tags[tag.id] and predicate(it) then return it end end
end
function Cont:count(ft)
  local n = 0; for _, it in ipairs(self.items) do if it.ft == ft then n = n + 1 end end; return n
end
function Cont:uses(ft)
  local n = 0; for _, it in ipairs(self.items) do if it.ft == ft then n = n + (it.uses or 1) end end; return n
end

ItemTag = { get = function(location) return { id = location.id } end }
ResourceLocation = { of = function(id) return { id = id } end }
ScriptManager = nil -- exercise the real container tag fallback

local playerInventory = container("player", {})
local player = { perks = {} }
function player:getInventory() return playerInventory end
function player:getPerkLevel(perk) return self.perks[perk] or 0 end
function player:getPlayerNum() return 0 end
Perks = { Mechanics = "Mechanics", FromString = function(name) return name end }

HaloTextHelper = {
  addTextWithArrow = function(_, text) halos[#halos + 1] = text end,
  getColorGreen = function() return "green" end,
  getColorWhite = function() return "white" end,
}

local BASE = {}
local invalidated = 0
EmpireBaseCache = {
  get = function() return { name = "Main", containers = BASE } end,
  invalidate = function() invalidated = invalidated + 1 end,
}
function EmpireQoL_BaseContainers() return BASE end
function isClient() return false end

local function fixer(name, uses)
  local f = { name = name, uses = uses or 1 }
  function f:getFixerName() return self.name end
  function f:getNumberOfUse() return self.uses end
  return f
end
local function fixing(fixers, global)
  local f = { fixers = fixers, global = global }
  function f:getModule() return { getName = function() return "Base" end } end
  function f:getGlobalItem() return self.global end
  function f:getFixers() return list(self.fixers) end
  return f
end
local FIX = {}
FixingManager = {
  getFixes = function(it) return list(FIX[it.ft] or {}) end,
  getCondRepaired = function(_, _, _, f) return f.gain or 25 end,
}
CleanUI_FixingHelper = { getSafeFixes = function(it) return list(FIX[it.ft] or {}) end }

local VRO = {
  PartLists = {},
  Recipes = {
    {
      name = "Engine workshop repair", require = { "Base.EnginePiece", "Base.DoorPiece" }, conditionModifier = 1,
      equip = { primaryTag = "Hammer" },
      fixers = {
        { item = "Base.RareSheet", uses = 1, skills = { Mechanics = 10 } },
        { item = "Base.Scrap", uses = 2, skills = { Mechanics = 10 } },
      },
    },
    {
      name = "One-shot repair", require = "Base.OneShot", conditionModifier = 2,
      globalItem = { item = "Base.BlowTorch", uses = 2, consume = true },
      fixers = { { item = "Base.Patch", uses = 1, skills = { Mechanics = 10 } } },
    },
    {
      name = "Rollback repair", require = "Base.RollbackPart", conditionModifier = 2,
      globalItem = { item = "Base.PartB", uses = 1, consume = true },
      fixers = { { item = "Base.PartA", uses = 1 } },
    },
  },
}
package.preload["VRO/Core"] = function() return VRO end

local Part = {}; Part.__index = Part
local function part(id, installed, compatible)
  return setmetatable({ id = id, item = installed, compatible = compatible or {}, condition = installed and installed.condition or 0 }, Part)
end
function Part:getId() return self.id end
function Part:getInventoryItem() return self.item end
function Part:getCondition() return self.condition end
function Part:setCondition(v) self.condition = v end
function Part:getItemType() return list(self.compatible) end
function Part:setInventoryItem(it) self.item = it; if it then self.condition = it.condition end end
function Part:getMechanicSkillInstaller() return 0 end
function Part:doInventoryItemStats() self.stats = (self.stats or 0) + 1 end
function Part:getContainerContentAmount() return 0 end
function Part:getTable(kind) return { complete = function() end, kind = kind } end

local Vehicle = {}; Vehicle.__index = Vehicle
local function vehicle(parts) return setmetatable({ parts = parts, txCondition = 0, txItem = 0 }, Vehicle) end
function Vehicle:getPartCount() return #self.parts end
function Vehicle:getPartByIndex(i) return self.parts[i + 1] end
function Vehicle:transmitPartCondition() self.txCondition = self.txCondition + 1 end
function Vehicle:transmitPartItem() self.txItem = self.txItem + 1 end
function Vehicle:transmitPartModData() self.txMod = (self.txMod or 0) + 1 end
function Vehicle:updatePartStats() self.stats = (self.stats or 0) + 1 end
function Vehicle:updateBulletStats() self.bullets = (self.bullets or 0) + 1 end
VehicleUtils = { callLua = function(fn, ...) return fn(...) end }

assert(load(SRC, "quickrepair"))()
local checks, failed = 0, 0
local function expect(name, condition)
  checks = checks + 1
  if condition then realprint("PASS " .. name) else failed = failed + 1; realprint("FAIL " .. name) end
end

expect("exports the one workshop repair path", type(EmpireQoL_QuickRepair) == "function")

-- 1. Whole-car planner: direct storage, no player inventory, no queues/ticks.
local rare = item("Base.RareSheet")
local hammer = item("Base.Hammer", { tags = { ["base:Hammer"] = true } })
local scrap = item("Base.Scrap", { uses = 100 })
local spareMud = item("Base.Mudflap", { condition = 85 })
local spareGun = item("Base.Gunrack", { condition = 90 })
local shelf = container("mechanics", { rare, hammer, scrap, spareMud, spareGun })
BASE = { shelf }
local engine = part("Engine", item("Base.EnginePiece", { condition = 20 }), { "Base.EnginePiece" })
local door = part("DoorFrontLeft", item("Base.DoorPiece", { condition = 20 }), { "Base.DoorPiece" })
local mud = part("DAMNMudflaps", nil, { "Base.Mudflap" })
local brokenGun = item("Base.Gunrack", { condition = 0 })
local gun = part("DAMNGunrack", brokenGun, { "Base.Gunrack" })
local car = vehicle({ engine, door, mud, gun })
local callback, result = 0, nil
result = EmpireQoL_QuickRepair(player, car, 1, { onDone = function() callback = callback + 1 end })

expect("repairs happen synchronously and callback fires once", callback == 1 and result.repaired == 4)
expect("critical and body parts reach full condition from abundant material", engine.condition == 100 and door.condition == 100)
expect("the allocator preserves the rare sheet when abundant scrap can do the work", shelf:count("Base.RareSheet") == 1 and shelf:uses("Base.Scrap") < 100)
expect("high skill requirements do not bind the base-workshop abstraction", player:getPerkLevel("Mechanics") == 0 and engine.condition == 100)
expect("required tools stay in storage and are not consumed", shelf:count("Base.Hammer") == 1)
expect("a missing custom military part is installed directly from its base shelf", mud.item == spareMud and shelf:count("Base.Mudflap") == 0)
expect("an exact better spare competes in the same plan and the worn part returns to its shelf", gun.item == spareGun and shelf:count("Base.Gunrack") == 1 and brokenGun.container == shelf)
expect("nothing is staged through the player's inventory", #playerInventory.items == 0)
expect("no timed-action or OnTick workflow exists", #(handlers.OnTick or {}) == 0 and ISTimedActionQueue == nil)
expect("changed parts are transmitted and vehicle stats update once", car.txCondition == 4 and car.txItem == 4 and car.stats == 1 and car.bullets == 1)
expect("the base cache is invalidated after one committed transaction", invalidated == 1)
expect("one concise transaction line reports the allocation", lineWith("WorkshopFix: repairedParts=4") ~= nil and lineWith("planSteps=") ~= nil)
expect("the player sees one instant-workshop result", halos[#halos] and halos[#halos]:find("Workshop fixed 4 part(s) instantly", 1, true) ~= nil)

-- 2. No arbitrary reserve: exact stock is valid; consumed global uses are direct.
local patch = item("Base.Patch")
local torch = item("Base.BlowTorch", { uses = 2 })
local exactShelf = container("exact", { patch, torch })
BASE = { exactShelf }
local oneShot = part("EngineDoor", item("Base.OneShot", { condition = 1 }), { "Base.OneShot" })
local exactCar = vehicle({ oneShot })
local exact = EmpireQoL_QuickRepair(player, exactCar)
expect("the last available fixer is used instead of being blocked by an arbitrary reserve", oneShot.condition == 100 and exact.repaired == 1 and exactShelf:count("Base.Patch") == 0)
expect("consumed globals lose exactly their required uses without entering inventory", exactShelf:count("Base.BlowTorch") == 0 and #playerInventory.items == 0)

-- 3. Globally scarce stock goes to the more important running part first.
local scarceScrap = item("Base.Scrap", { uses = 2 })
local scarceHammer = item("Base.Hammer", { tags = { ["base:Hammer"] = true } })
BASE = { container("scarce", { scarceScrap, scarceHammer }) }
local critical = part("Engine", item("Base.EnginePiece", { condition = 20 }), {})
local cosmetic = part("DoorRearLeft", item("Base.DoorPiece", { condition = 20 }), {})
EmpireQoL_QuickRepair(player, vehicle({ cosmetic, critical })) -- reverse list order on purpose
expect("scarce shared material is allocated to the engine before a cosmetic door", critical.condition > 20 and cosmetic.condition == 20)

-- 4. Vanilla FixingManager recipes use the same direct transaction.
local glue = item("Base.Glue")
local thread = item("Base.Thread")
BASE = { container("vanilla", { glue, thread }) }
local glueFixer = fixer("Glue", 1); glueFixer.gain = 100
local threadGlobal = fixer("Thread", 1)
FIX["Base.VanillaPanel"] = { fixing({ glueFixer }, threadGlobal) }
local vanilla = part("Hood", item("Base.VanillaPanel", { condition = 10 }), {})
EmpireQoL_QuickRepair(player, vehicle({ vanilla }))
expect("vanilla fallback repairs instantly and consumes from the shelf", vanilla.condition == 100 and BASE[1]:count("Base.Glue") == 0 and BASE[1]:count("Base.Thread") == 0)

-- 5. A mid-commit storage failure rolls all material back and changes no part.
local a, b = item("Base.PartA"), item("Base.PartB")
local badShelf = container("bad", { a, b }); badShelf.failItem = b
BASE = { badShelf }
local rollbackPart = part("Rollback", item("Base.RollbackPart", { condition = 10 }), {})
local rolled = EmpireQoL_QuickRepair(player, vehicle({ rollbackPart }))
expect("storage failure cancels the repair", rolled.cancelled == true and rollbackPart.condition == 10)
expect("storage transaction rollback restores every material", badShelf:count("Base.PartA") == 1 and badShelf:count("Base.PartB") == 1)

-- 6. Multiplayer clients fail honestly instead of applying a local-only car mutation.
isClient = function() return true end
BASE = { container("mp", { item("Base.Patch"), item("Base.BlowTorch", { uses = 2 }) }) }
local mpPart = part("EngineDoor", item("Base.OneShot", { condition = 5 }), {})
local mp = EmpireQoL_QuickRepair(player, vehicle({ mpPart }))
expect("multiplayer client is refused without consuming or changing condition", mp.multiplayer == true and mpPart.condition == 5 and BASE[1]:count("Base.Patch") == 1)

realprint(string.format("%d checks, %d failed", checks, failed))
if failed > 0 then os.exit(1) end
