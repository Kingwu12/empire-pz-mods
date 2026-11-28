-- Mock test for 45_MechanicFromBase.lua (29 Nov 2026): install/uninstall tools read from tbl.items
-- (VehicleUtils.getItemScripts), ItemTag objects for tag calls, the Repair belt fetching only the clicked
-- fixer, uses-aware stocking, the tuning window reading base storage once per open, quiet telemetry.
-- Run: node tests/chores/runner.js EmpireQoL/42/media/lua/client/45_MechanicFromBase.lua tests/chores/mechanics_parts_test.lua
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
local function logged(pat) local n = 0; for _, l in ipairs(lines) do if l:find(pat, 1, true) then n = n + 1 end end; return n end

local AL = {}; AL.__index = AL
local function list(t) return setmetatable({ t = t or {} }, AL) end
function AL:size() return #self.t end
function AL:get(i) return self.t[i + 1] end
function AL:isEmpty() return #self.t == 0 end
function AL:add(x) self.t[#self.t + 1] = x end
ArrayList = { new = function() return list({}) end }

local Item = {}; Item.__index = Item
local function item(ft, o)
  o = o or {}
  return setmetatable({ ft = ft, uses = o.uses, cond = o.cond or 100, tags = o.tags or {}, name = o.name or ft }, Item)
end
function Item:getFullType() return self.ft end
function Item:getCurrentUses() return self.uses end
function Item:isBroken() return self.cond <= 0 end
function Item:getCondition() return self.cond end
function Item:getDisplayName() return self.name end
function Item:getContainer() return self.container end
function instanceof(o, cls)
  if cls == "DrainableComboItem" then return type(o) == "table" and getmetatable(o) == Item and o.uses ~= nil end
  return false
end

local Cont = {}; Cont.__index = Cont
local function cont(items) local c = setmetatable({ items = {} }, Cont); for _, it in ipairs(items or {}) do c:addItem(it) end; return c end
function Cont:addItem(it) it.container = self; self.items[#self.items + 1] = it; return it end
function Cont:Remove(it) for i, x in ipairs(self.items) do if x == it then table.remove(self.items, i); return end end end
function Cont:getItems() return list(self.items) end
local function tagArg(tg) if type(tg) ~= "table" or not tg.isTag then error("ItemTag expected, got " .. type(tg)) end end
local function pick(c, ok) local out = {}; for _, it in ipairs(c.items) do if ok(it) then out[#out + 1] = it end end; return out end
function Cont:getFirstTypeRecurse(ft) return pick(self, function(it) return it.ft == ft end)[1] end
function Cont:getFirstTypeEvalRecurse(ft, p) return pick(self, function(it) return it.ft == ft and p(it) end)[1] end
function Cont:getAllTypeRecurse(ft) return list(pick(self, function(it) return it.ft == ft end)) end
function Cont:getCountTypeRecurse(ft) return #pick(self, function(it) return it.ft == ft end) end
function Cont:getCountTypeEvalRecurse(ft, p) return #pick(self, function(it) return it.ft == ft and p(it) end) end
function Cont:getFirstTagEvalRecurse(tg, p) tagArg(tg); return pick(self, function(it) return it.tags[tg.id] and p(it) end)[1] end
function Cont:getAllTagEvalRecurse(tg, p, out)   -- the 3-argument form vanilla calls; the 2-argument one is not verified
  tagArg(tg)
  if out == nil then error("getAllTagEvalRecurse: only the (tag, predicate, list) form is known") end
  for _, it in ipairs(pick(self, function(x) return x.tags[tg.id] and p(x) end)) do out:add(it) end
  return out
end
function Cont:count(ft) return #pick(self, function(it) return it.ft == ft end) end
function Cont:has(ft) return pick(self, function(it) return it.ft == ft end)[1] end
ItemTag = { get = function(rl) return { isTag = true, id = rl.id } end }
ResourceLocation = { of = function(s) return { id = s } end }

-- scripts: getItem / getItemsTag, and vanilla VehicleUtils.getItemScripts (Vehicles.lua 1121, copied)
local SCRIPTS = { ["Base.Wrench"] = true, ["Base.Screwdriver"] = true, ["Base.Jack"] = true }
local TAGGED = { ["base:screwdriver"] = { "Base.Screwdriver" } }
local function script(ft) return { getFullName = function() return ft end } end
function getItem(ft) if SCRIPTS[ft] then return script(ft) end; return nil end
function getScriptManager()
  return { getItemsTag = function(_, tg) tagArg(tg); local out = {}; for _, ft in ipairs(TAGGED[tg.id] or {}) do out[#out + 1] = script(ft) end; return list(out) end }
end
VehicleUtils = { getItemScripts = function(items)
  if not items then return {} end
  local result = {}
  for _, it in pairs(items) do
    local itemTable = { item = it, scripts = {} }
    table.insert(result, itemTable)
    if it.type then
      local scriptItem = getItem(it.type)
      if scriptItem then table.insert(itemTable.scripts, { script = scriptItem }) else table.insert(itemTable.scripts, { unknownType = it.type }) end
    end
    if it.tags then
      for _, tag in ipairs(it.tags:split(";")) do
        local allItems = getScriptManager():getItemsTag(ItemTag.get(ResourceLocation.of(tag)))
        if allItems ~= nil and not allItems:isEmpty() then
          for i = 1, allItems:size() do table.insert(itemTable.scripts, { script = allItems:get(i - 1) }) end
        else
          table.insert(itemTable.scripts, { unknownTag = tag })
        end
      end
    end
  end
  return result
end }

local playerInv = cont()
local P = {}
function P:getInventory() return playerInv end
function P:getPerkLevel() return 0 end
function P:isDriving() return false end
function getSpecificPlayer() return P end
Perks = { FromString = function(n) return n end }
local now = 1000000
function getTimestampMs() return now end
local halos = {}
HaloTextHelper = { addTextWithArrow = function(_, t) halos[#halos + 1] = t end,
                   getColorGreen = function() end, getColorWhite = function() end, getColorRed = function() end }
EmpireAutoChores = { hold = function() end }

local brokenWrench = item("Base.Wrench", { cond = 0 })
local shelf = cont({ brokenWrench, item("Base.Wrench"), item("Base.Screwdriver", { tags = { ["base:screwdriver"] = true } }),
  item("Base.Jack", { tags = { ["base:jack"] = true } }), item("Base.Jack", { tags = { ["base:jack"] = true } }),
  item("Base.WeldingMask", { tags = { ["base:WeldingMask"] = true } }),
  item("Base.Glue", { uses = 5 }), item("Base.Glue", { uses = 5 }), item("Base.Glue", { uses = 5 }),
  item("Base.DuctTape", { uses = 4 }), item("Base.Woodglue", { uses = 5 }), item("Base.BlowTorch", { uses = 10 }),
  item("Base.Hinge"), item("Base.Hinge") })
local lootC = cont()
local bcCalls = 0
function EmpireQoL_BaseContainers() bcCalls = bcCalls + 1; return { lootC, shelf } end

-- fixings: [0] glue (global: Tag.WeldingMask), [1] blowtorch + duct tape / woodglue
local function fixer(name, uses) return { getFixerName = function() return name end, getNumberOfUse = function() return uses end } end
local function fixing(fixers, global)
  return { getModule = function() return { getName = function() return "Base" end } end,
           getGlobalItem = function() return global end, getFixers = function() return list(fixers) end }
end
local FIXES = { fixing({ fixer("Glue", 2) }, fixer("Tag.WeldingMask", 1)),
                fixing({ fixer("DuctTape", 1), fixer("Woodglue", 1) }, fixer("Base.BlowTorch", 1)) }
local HOOD_FIXES = { fixing({ fixer("Hinge", 1) }) }
FixingManager = { getFixes = function(it) if not it then return list({}) end; if it.ft == "Base.Hood" then return list(HOOD_FIXES) end; return list(FIXES) end }

local function mkPart(id, slot, install, uninstall)
  local part = { id = id, it = slot, install = install, uninstall = uninstall }
  function part:getId() return self.id end
  function part:getInventoryItem() return self.it end
  function part:getItemType() return list({}) end
  function part:getTable(n) if n == "install" then return self.install end; if n == "uninstall" then return self.uninstall end end
  return part
end
local door = mkPart("EngineDoor", item("Base.EngineDoor", { cond = 40 }),
  { items = { { type = "Base.Wrench", count = 1 }, { tags = "base:screwdriver", count = 1 } } },
  { items = { { type = "Base.Jack", count = 1 } } })

local origMenu = 0
ISVehicleMechanics = { doPartContextMenu = function() origMenu = origMenu + 1; return "menu" end }
local fixCalls = {}
ISInventoryPaneContextMenu = { onFix = function(...) fixCalls[#fixCalls + 1] = { ... } end }

-- tsarslib tuning window stand-in: getContainers on every render, refresh on setVisible(true)
local invC = cont()
ISVehicleTuning2 = {}
ISVehicleTuning2.__index = ISVehicleTuning2
function ISVehicleTuning2:getContainers() self.containerListLua = { invC, lootC } end
function ISVehicleTuning2:refresh() self:getContainers() end
function ISVehicleTuning2:setVisible(b) self.visible = b; if b then self:refresh() end end
function ISVehicleTuning2:render() self:getContainers() end
function ISVehicleTuning2:getRecipeListBox() return self.box end
function ISVehicleTuning2:IsRecipeValid() return true end
function ISVehicleTuning2:HasAllRequiredItems() return true end
local tuneInstalls = 0
function ISVehicleTuning2:onInstallPart() tuneInstalls = tuneInstalls + 1 end

assert(load(SRC, "mechanicfrombase"))()
fire("OnGameStart"); fire("OnTick")
local n, fails = 0, 0
local function expect(name, c) n = n + 1; if c then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name) end end

-- 1. part right-click: the tools of the table the slot needs, from tbl.items ----------------
local function menu() local c = { opts = {} }; function c:addOption(label, target, fn, arg) self.opts[#self.opts + 1] = { label = label, target = target, fn = fn, arg = arg } end; return c end
local ctx = menu()
local win = { playerNum = 0, chr = P, context = ctx }
lines = {}
local r = ISVehicleMechanics.doPartContextMenu(win, door, 0, 0)
expect("vanilla menu still built and returned", origMenu == 1 and r == "menu")
expect("filled slot: the uninstall tool is fetched", playerInv:count("Base.Jack") == 1)
expect("filled slot: the install tools stay on the shelf (only Uninstall can be offered)",
  playerInv:count("Base.Wrench") == 0 and playerInv:count("Base.Screwdriver") == 0)
expect("one fetched line, no telemetry or PART AUTOPSY lines",
  logged("MechanicFromBase fetched:") == 1 and logged("PART AUTOPSY") == 0 and logged("part right-click fired") == 0 and logged("storage source") == 0)
expect("Stock repair materials offered for a part with fixings", #ctx.opts == 1 and ctx.opts[1].label == "Empire: Stock repair materials")
local slot = mkPart("WindowFL", nil, door.install, door.uninstall)
lines = {}
ISVehicleMechanics.doPartContextMenu({ playerNum = 0, chr = P, context = menu() }, slot, 0, 0)
expect("empty slot: install tool by type fetched, the good wrench and not the broken one",
  playerInv:count("Base.Wrench") == 1 and playerInv:has("Base.Wrench").cond == 100 and brokenWrench.container == shelf)
expect("empty slot: install tool by tag fetched (getItemScripts resolves base:screwdriver)", playerInv:count("Base.Screwdriver") == 1)
expect("empty slot: no uninstall tool fetched", playerInv:count("Base.Jack") == 1)
lines = {}
ISVehicleMechanics.doPartContextMenu({ playerNum = 0, chr = P, context = menu() }, slot, 0, 0)
expect("second right-click: tools already carried, nothing fetched", logged("fetched") == 0 and playerInv:count("Base.Wrench") == 1)

-- 2. QuickRepair's off-screen menu: no fetch, no option, no prints ---------------------
local hood = mkPart("Hood", item("Base.Hood", { cond = 40 }), { items = { { type = "Base.Jack", count = 2 } } }, nil)
local ctx2 = { opts = {} }
function ctx2:addOption(label) self.opts[#self.opts + 1] = { label = label } end
lines = {}
local menus0 = origMenu
ISVehicleMechanics.doPartContextMenu({ playerNum = 0, chr = P, context = ctx2, inhibitAutoMechanics_doPartContextMenu = true }, hood, 0, 0)
expect("inhibit flag: vanilla menu still built", origMenu == menus0 + 1)
expect("inhibit flag: nothing fetched, no extra option, nothing printed",
  playerInv:count("Base.Jack") == 1 and #ctx2.opts == 0 and #lines == 0)

-- 3. Stock repair materials: uses, and tags as ItemTag objects ---------------------------
lines = {}
ctx.opts[1].fn(ctx.opts[1].target, ctx.opts[1].arg)
expect("a Tag. global item is looked up with an ItemTag (a String threw before)", playerInv:count("Base.WeldingMask") == 1)
expect("uses: one 5-use glue bottle covers a 2-use fixer", playerInv:count("Base.Glue") == 1)

-- 4. the Repair belt: only the clicked fixer and its fixing's global item ----------------
for _, it in ipairs({ table.unpack(playerInv.items) }) do playerInv:Remove(it); shelf:addItem(it) end   -- back on the shelf
lines = {}
ISInventoryPaneContextMenu.onFix(door:getInventoryItem(), 0, 1, 1, door)
expect("belt: the clicked fixer (woodglue) and the fixing's blowtorch are fetched",
  playerInv:count("Base.Woodglue") == 1 and playerInv:count("Base.BlowTorch") == 1)
expect("belt: the other fixer and the other fixing are left on the shelf",
  playerInv:count("Base.DuctTape") == 0 and playerInv:count("Base.Glue") == 0 and playerInv:count("Base.WeldingMask") == 0)
expect("belt: vanilla onFix still runs with the same arguments", #fixCalls == 1 and fixCalls[1][3] == 1 and fixCalls[1][4] == 1 and fixCalls[1][5] == door)

-- 5. tuning window: base storage read once per window open --------------------------------
local RI = { partName = "Hood", type = "install", available = false, itemName = "Spoiler", recipeNotLearn = "Spoiler Mag",
             use = {}, tools = { { itemTag = "base:jack", count = 1 } } }
local tw = setmetatable({ character = P, vehicle = { getPartById = function() return hood end },
                          box = { selected = 1, items = { { item = RI }, { item = { partName = "Trunk", type = "install", available = false } } } } }, ISVehicleTuning2)
lines = {}
local bc0 = bcCalls
tw:setVisible(true)
local realtostring = tostring
local strs = 0
for _ = 1, 3 do tw:render() end   -- the first frames diagnose the selection once
tostring = function(v) strs = strs + 1; return realtostring(v) end
for _ = 1, 100 do tw:render() end
tostring = realtostring
expect("tuning: 100 frames after opening read base storage once (was once per frame)", bcCalls - bc0 == 1)
local seen, dups = {}, 0
for _, c in ipairs(tw.containerListLua) do if seen[c] then dups = dups + 1 end; seen[c] = true end
expect("tuning: base storage appended, the loot box already listed is not doubled", #tw.containerListLua == 3 and dups == 0 and seen[shelf])
expect("tuning: one 'visible to tuning window' line per open", logged("visible to tuning window") == 1)
expect("tuning: an unchanged selection builds no strings per frame", strs == 0)
expect("tuning: the disabled recipe is reported once", logged("DISABLED") == 1 and logged("NOT LEARNED") == 1)
tw.box.selected = 2
tw:render()
expect("tuning: a new selection is diagnosed once more", logged("DISABLED") == 2)
tw:setVisible(false); tw:setVisible(true)
expect("tuning: reopening the window reads base storage afresh", bcCalls - bc0 == 2)
now = now + 31000
tw:render()
expect("tuning: a window left open re-reads after 30 s", bcCalls - bc0 == 3)

-- 6. tuning install click: a broken carried tag tool does not count, a good one does ---------
function Item:hasTag(tg) tagArg(tg); return self.tags[tg.id] == true end
function Cont:getAllTag(tg) tagArg(tg); return list(pick(self, function(it) return it.tags[tg.id] end)) end   -- top level, broken too
local function goodJacks(c) return #pick(c, function(it) return it.ft == "Base.Jack" and it.cond > 0 end) end
for _, it in ipairs({ table.unpack(playerInv.items) }) do playerInv:Remove(it); shelf:addItem(it) end
playerInv:addItem(item("Base.Jack", { cond = 0, tags = { ["base:jack"] = true } }))
local shelfBroken = item("Base.Jack", { cond = 0, tags = { ["base:jack"] = true } })
shelfBroken.container = shelf; table.insert(shelf.items, 1, shelfBroken)   -- first on the shelf
tw.box.selected = 1
tw:onInstallPart({})
expect("tuning QM: a broken jack in hand is not counted; a good one comes from the shelf, not the broken one",
  goodJacks(playerInv) == 1 and shelfBroken.container == shelf and tuneInstalls == 1)
local shelfJacks = shelf:count("Base.Jack")
tw:onInstallPart({})
expect("tuning QM: the good jack now carried is counted, nothing more fetched", shelf:count("Base.Jack") == shelfJacks and tuneInstalls == 2)

-- 7. the export for QuickReplace: names plus the moves it can undo ----------------------------
expect("EmpireQoL_FetchPartTools is exported", type(EmpireQoL_FetchPartTools) == "function")
local hood2 = mkPart("Hood2", item("Base.Hood"), { items = { { type = "Base.Jack", count = 2 } } }, nil)
local names, moves = {}, nil
if EmpireQoL_FetchPartTools then names, moves = EmpireQoL_FetchPartTools(P, hood2, { "install" }) end
expect("the export returns each move (the item and the container it came from) so a swap can put it back",
  #names == 1 and type(moves) == "table" and #moves == 1 and moves[1].it.ft == "Base.Jack" and moves[1].from == shelf)

realprint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then os.exit(1) end
