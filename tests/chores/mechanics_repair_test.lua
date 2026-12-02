-- Mock test for 47_QuickRepair.lua (29 Nov 2026): fixes counted in USES (vanilla countUses / VRO),
-- fixers moved out of bags before the fix is queued, one stock read per pass, the no-base halo,
-- one short skip line per part with skill-gated / below-reserve / missing counts.
-- Run: node tests/chores/runner.js EmpireQoL/42/media/lua/client/47_QuickRepair.lua tests/chores/mechanics_repair_test.lua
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
local function lineWith(pat) for _, l in ipairs(lines) do if l:find(pat, 1, true) then return l end end; return nil end

-- Java stand-ins ------------------------------------------------------------
local AL = {}; AL.__index = AL
local function list(t) return setmetatable({ t = t or {} }, AL) end
function AL:size() return #self.t end
function AL:get(i) return self.t[i + 1] end
function AL:isEmpty() return #self.t == 0 end
function AL:add(x) self.t[#self.t + 1] = x end

local Item = {}; Item.__index = Item
local nid = 0
local function item(ft, o)
  o = o or {}; nid = nid + 1
  return setmetatable({ ft = ft, uses = o.uses, cond = o.cond or 100, tags = o.tags or {}, id = nid, name = o.name or ft, inv = o.inv }, Item)
end
function Item:getFullType() return self.ft end
function Item:getCurrentUses() return self.uses end
function Item:isBroken() return self.cond <= 0 end
function Item:getCondition() return self.cond end
function Item:getDisplayName() return self.name end
function Item:getContainer() return self.container end
function Item:getID() return self.id end

function instanceof(o, cls)
  if type(o) ~= "table" then return false end
  if cls == "DrainableComboItem" then return getmetatable(o) == Item and o.uses ~= nil end
  if cls == "InventoryItem" then return getmetatable(o) == Item end
  if cls == "ArrayList" then return getmetatable(o) == AL end
  return false
end

local Cont = {}; Cont.__index = Cont
local function cont(name, items)
  local c = setmetatable({ name = name, items = {}, calls = {} }, Cont)
  for _, it in ipairs(items or {}) do c:addItem(it) end
  return c
end
local function note(c, m) c.calls[m] = (c.calls[m] or 0) + 1 end
local function reads(c) local n = 0; for _, v in pairs(c.calls) do n = n + v end; return n end
-- like Java addItem as far as this test assumes: it does NOT take the item out of its old container
function Cont:addItem(it) it.container = self; self.items[#self.items + 1] = it; return it end
function Cont:Remove(it) for i, x in ipairs(self.items) do if x == it then table.remove(self.items, i); return end end end
function Cont:getItems() return list(self.items) end
local function walk(c, fn) for _, it in ipairs(c.items) do fn(it); if it.inv then walk(it.inv, fn) end end end
function Cont:getAllTypeRecurse(ft) note(self, "all:" .. ft); local out = {}; walk(self, function(it) if it.ft == ft then out[#out + 1] = it end end); return list(out) end
function Cont:getCountTypeRecurse(ft) note(self, "count:" .. ft); local n = 0; walk(self, function(it) if it.ft == ft then n = n + 1 end end); return n end
function Cont:getFirstTypeRecurse(ft) note(self, "first:" .. ft); local r; walk(self, function(it) if not r and it.ft == ft then r = it end end); return r end
function Cont:getFirstTypeEvalRecurse(ft, pred) note(self, "first:" .. ft); local r; walk(self, function(it) if not r and it.ft == ft and pred(it) then r = it end end); return r end
local function tagArg(tg) if type(tg) ~= "table" or not tg.isTag then error("ItemTag expected, got " .. type(tg)) end end
function Cont:getFirstTagRecurse(tg) tagArg(tg); local r; walk(self, function(it) if not r and it.tags[tg.id] then r = it end end); return r end
function Cont:getFirstTagEvalRecurse(tg, pred) tagArg(tg); local r; walk(self, function(it) if not r and it.tags[tg.id] and pred(it) then r = it end end); return r end
function Cont:countAll(ft) local n = 0; walk(self, function(it) if it.ft == ft then n = n + 1 end end); return n end
ItemTag = { get = function(rl) return { isTag = true, id = rl.id } end }
ResourceLocation = { of = function(s) return { id = s } end }

local playerInv = cont("player")
local P = { perks = {} }
function P:getInventory() return playerInv end
function P:getPlayerNum() return 0 end
function P:getPerkLevel(perk) return self.perks[perk] or 0 end
Perks = { FromString = function(n) return n end }
function getSpecificPlayer() return P end
function getText(k) return k end

local halos = {}
HaloTextHelper = { addTextWithArrow = function(_, txt) halos[#halos + 1] = txt end,
                   getColorGreen = function() return "g" end, getColorWhite = function() return "w" end }
local function haloWith(pat) local n = 0; for _, h in ipairs(halos) do if h:find(pat, 1, true) then n = n + 1 end end; return n end
local held = {}
EmpireAutoChores = { hold = function(it) held[#held + 1] = it end }

-- fixing scripts ----------------------------------------------------------
local FIX = {}
local function fixer(name, uses, skills, gain)
  local f = { name = name, uses = uses, skills = skills or {}, gain = gain or 20 }
  function f:getFixerName() return self.name end
  function f:getNumberOfUse() return self.uses end
  function f:getFixerSkills()
    local out = {}
    for sk, lv in pairs(self.skills) do out[#out + 1] = { getSkillName = function() return sk end, getSkillLevel = function() return lv end } end
    return list(out)
  end
  return f
end
local function usesOfMock(it) if it.uses ~= nil then return it.uses end return 1 end
local function fixing(fixers, global)
  local fx = { fixers = fixers, global = global }
  function fx:getModule() return { getName = function() return "Base" end } end
  function fx:getGlobalItem() return self.global end
  function fx:getFixers() return list(self.fixers) end
  function fx:getRequiredItems(_, f)
    local got, have = {}, 0
    walk(playerInv, function(it) if have < f.uses and it.ft == f.name then got[#got + 1] = it; have = have + usesOfMock(it) end end)
    if have < f.uses then return nil end
    return list(got)
  end
  return fx
end
FixingManager = {
  getFixes = function(it) return list(FIX[it.ft] or {}) end,
  getCondRepaired = function(_, _, _, f) return f.gain end,
  getChanceOfFail = function() return 10 end,
}
CleanUI_FixingHelper = { getSafeFixes = function(it) return list(FIX[it.ft] or {}) end }

-- the action queue -----------------------------------------------------------
local Q = {}
ISTimedActionQueue = { add = function(a) Q[#Q + 1] = a end, getTimedActionQueue = function() return { queue = Q } end }
ISPathFindAction = { pathToVehicleArea = function(_, _, _, area) return { kind = "path", area = area } end }
local FAIL_ACTION_PART = nil
ISFixVehiclePartAction = { new = function(_, _, part, fnum, xnum)
  if part:getId() == FAIL_ACTION_PART then return nil end
  local fixes = CleanUI_FixingHelper.getSafeFixes(part:getInventoryItem())
  local fixing = fixes:get(fnum)
  local fixerObj = fixing and fixing:getFixers():get(xnum) or nil
  if not (fixing and fixerObj) then return nil end
  return { kind = "fix", part = part:getId(), fixingNum = fnum, fixerNum = xnum, fixing = fixing, fixer = fixerObj }
end }
ISInventoryPaneContextMenu = { transferIfNeeded = function(_, items)
  for i = 0, items:size() - 1 do
    local it = items:get(i)
    if it.container ~= playerInv then Q[#Q + 1] = { kind = "transfer", item = it.ft } end
  end
end }
local function qIndex(pred) for i, a in ipairs(Q) do if pred(a) then return i end end; return nil end

-- base storage ---------------------------------------------------------------
local BASE, BASECONTS, PROX = nil, {}, {}
local bcCalls, cachedCalls, invalidated = 0, 0, 0
EmpireBases = { activeBase = function() return BASE end }
EmpireBaseCache = {
  get = function() if not BASE then return nil end; return { base = BASE, containers = BASECONTS } end,
  containersFor = function(ft)
    local out = {}
    for _, c in ipairs(BASECONTS) do for _, it in ipairs(c.items) do if it.ft == ft then out[#out + 1] = c; break end end end
    return out
  end,
  invalidate = function() invalidated = invalidated + 1 end,
}
function EmpireQoL_BaseContainers() bcCalls = bcCalls + 1; if BASE then return BASECONTS end; return PROX end
function EmpireQoL_BaseContainersCached() cachedCalls = cachedCalls + 1; if BASE then return BASECONTS end; return PROX end

-- VRO stand-in: recipes + the part menu it builds -------------------------------
local VRO = { Recipes = {
  { require = { "Base.SeatPart" }, fixers = { { item = "Base.DuctTape", uses = 3 } } },
  { require = { "Base.SeatPart2" }, fixers = { { item = "Base.Glue", uses = 2, skills = { MetalWelding = 5 } } } },
  { require = { "Base.BadSeatPart" }, fixers = { { item = "Base.DuctTape", uses = 2 } } },
} }
function VRO.IsUninstallRequirementDisabled() return false end
package.preload["VRO/Core"] = function() return VRO end
local menuSelves = {}
local function carriedUsesMock(ft) local n = 0; walk(playerInv, function(it) if it.ft == ft then n = n + usesOfMock(it) end end); return n end
ISContextMenu = { get = function()
  local ctx = { options = {}, subs = {} }
  function ctx:getSubMenu(id) return self.subs[id] end
  function ctx:hideAndChildren() end
  function ctx:setVisible() end
  return ctx
end }
ISVehicleMechanics = { doPartContextMenu = function(self, part)
  menuSelves[#menuSelves + 1] = self
  local ctx = self.context
  for _, rec in ipairs(VRO.Recipes) do
    if rec.require[1] == part:getInventoryItem():getFullType() then
      local sub = { options = {} }
      for _, fx in ipairs(rec.fixers) do
        local skillOk = true
        for sk, lv in pairs(fx.skills or {}) do if P:getPerkLevel(sk) < lv then skillOk = false end end
        -- Seat stands in for a VRO repair normally hidden behind the
        -- "uninstall the covering part first" rule.  Quick Fix must relax that
        -- rule only while it builds this hidden menu.
        local blockerOK = part:getId() ~= "Seat" or VRO.IsUninstallRequirementDisabled()
        if skillOk and blockerOK and carriedUsesMock(fx.item) >= fx.uses then
          sub.options[#sub.options + 1] = { name = fx.item, toolTip = { description = "60%" },
            param1 = part, param2 = rec, param3 = fx,
            onSelect = function()
              if part:getId() ~= "BadSeat" then Q[#Q + 1] = { kind = "vro", item = fx.item, part = part:getId() } end
            end }
        else
          sub.options[#sub.options + 1] = { name = fx.item, notAvailable = true }
        end
      end
      ctx.subs[1] = sub
      ctx.options[#ctx.options + 1] = { name = "ContextMenu_Repair", subOption = 1 }
    end
  end
end }

-- vehicle --------------------------------------------------------------------
local function mkPart(id, ft, cond)
  local part = { id = id, it = item(ft, { cond = cond }), cond = cond }
  function part:getId() return self.id end
  function part:getInventoryItem() return self.it end
  function part:getCondition() return self.cond end
  function part:getArea() return "Area" .. self.id end
  function part:getScriptPart() return nil end
  return part
end
local function mkVeh(parts)
  local v = { parts = parts }
  function v:getPartCount() return #self.parts end
  function v:getPartByIndex(i) return self.parts[i + 1] end
  return v
end

-- Quick Fix deliberately runs one real repair transaction at a time.  Simulate
-- a landed action, empty the timed queue, and let its watcher advance to the
-- next part.
local function land(part, gain)
  part.cond = math.min(100, part.cond + (gain or 20))
  part.it.cond = part.cond
  Q = {}
  for _ = 1, 30 do fire("OnTick") end
end

assert(load(SRC, "quickrepair"))()
local n, fails = 0, 0
local function expect(name, c) n = n + 1; if c then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name) end end
expect("exported for the FIX flow", type(EmpireQoL_QuickRepair) == "function")

-- 1. a base is set: vanilla fixes, counted in uses -------------------------------
BASE = { name = "Main" }
local shelfGlue = cont("shelfGlue", { item("Base.Glue", { uses = 5 }), item("Base.Glue", { uses = 5 }), item("Base.Glue", { uses = 5 }) })
local shelfWood = cont("shelfWood", { item("Base.Woodglue", { uses = 5 }) })
local shelfPlanks = cont("shelfPlanks", { item("Base.Plank"), item("Base.Plank"), item("Base.Plank") })
local shelfScotch = cont("shelfScotch", { item("Base.Scotchtape", { uses = 4 }), item("Base.Scotchtape", { uses = 4 }),
                                           item("Base.Scotchtape", { uses = 4 }), item("Base.Scotchtape", { uses = 4 }) })
BASECONTS = { shelfGlue, shelfWood, shelfPlanks, shelfScotch }
local backpack = item("Base.Bag_School", { inv = cont("backpack", { item("Base.Scotchtape", { uses = 4 }) }) })
playerInv:addItem(backpack)
FIX["Base.Door"] = { fixing({ fixer("Base.Glue", 2) }) }
FIX["Base.Hood"] = { fixing({ fixer("Base.Scotchtape", 1) }) }
FIX["Base.Trunk"] = { fixing({ fixer("Base.Woodglue", 2), fixer("Base.Screws", 1, { MetalWelding = 3 }), fixer("Base.Nails", 1) }) }
local veh = mkVeh({ mkPart("Door1", "Base.Door", 50), mkPart("Door2", "Base.Door", 60), mkPart("Door3", "Base.Door", 70), mkPart("Hood", "Base.Hood", 40),
                    mkPart("Trunk", "Base.Trunk", 30), mkPart("Fine", "Base.Door", 99) })
lines, halos, Q = {}, {}, {}
EmpireQoL_QuickRepair(P, veh)
local fixes = 0
for _, a in ipairs(Q) do if a.kind == "fix" then fixes = fixes + 1 end end
expect("uses: a 5-use glue bottle pays a 2-use fix (3 bottles used to read as 3 units, under the reserve of 4)",
  qIndex(function(a) return a.kind == "fix" and a.part == "Door1" end) ~= nil)
expect("only one vehicle repair is queued at a time so actions cannot invalidate each other's material bundle",
  fixes == 1 and qIndex(function(a) return a.kind == "fix" and a.part == "Door2" end) == nil
  and qIndex(function(a) return a.kind == "fix" and a.part == "Door3" end) == nil)
expect("the one active repair's fetched bottle is held until that transaction resolves", #held == 1 and held[1].ft == "Base.Glue")
land(veh.parts[1], 20) -- Door2
land(veh.parts[2], 20) -- Door3
land(veh.parts[3], 20) -- Hood
local tIdx = qIndex(function(a) return a.kind == "transfer" and a.item == "Base.Scotchtape" end)
local hIdx = qIndex(function(a) return a.kind == "fix" and a.part == "Hood" end)
expect("a fixer carried in a bag is moved to the main inventory before its fix is queued (vanilla onFix order)",
  tIdx ~= nil and hIdx ~= nil and tIdx < hIdx)
expect("no transfer is queued for a fixer already in the main inventory",
  qIndex(function(a) return a.kind == "transfer" and a.item == "Base.Glue" end) == nil)
land(veh.parts[4], 20) -- scans and names Trunk, then starts round two
local trunk = lineWith("QuickRepair skip Trunk")
expect("one skip line for the trunk naming 1 skill-gated, 1 below reserve, 1 missing",
  trunk ~= nil and trunk:find("1 skill-gated, 1 below reserve, 1 missing", 1, true) ~= nil)
expect("the reserve is counted in uses: 5 woodglue uses minus 2 would leave 3, under 4", shelfWood:countAll("Base.Woodglue") == 1)
expect("no 34 KB skip list in the log", logged("QuickRepair skips:") == 0)
local longest = 0
for _, l in ipairs(lines) do if l:find("QuickRepair skip ", 1, true) and #l > longest then longest = #l end end
expect("skip lines stay short", longest > 0 and longest < 300)
expect("each serial transaction has one short summary", logged("QuickRepair step 1: queued=1") == 1
  and logged("QuickRepair step 2: queued=1") == 1)
expect("a parked part at 99% is left alone", lineWith("Fine") == nil and qIndex(function(a) return a.part == "Fine" end) == nil)
local function readsOf(c, ft) return (c.calls["count:" .. ft] or 0) + (c.calls["all:" .. ft] or 0) + (c.calls["first:" .. ft] or 0) end
expect("cached base: glue, which the index holds enough of, is not looked for on other shelves", readsOf(shelfPlanks, "Base.Glue") == 0)
expect("each serial transaction returns surviving base items before the next part", shelfGlue:countAll("Base.Glue") >= 2)
expect("base set: no 'No base set' halo", haloWith("No base set") == 0)
expect("items left the base: the base index is invalidated", invalidated >= 1)

-- 2. repair/replace internals are not separate player-facing menu choices ----------
ISVehicleMenu = { getVehicleToInteractWith = function() return veh end }
local ctxm = { opts = {} }
function ctxm:addOption(label, target, fn, arg) self.opts[#self.opts + 1] = { label = label, target = target, fn = fn, arg = arg } end
local bc0, cc0 = bcCalls, cachedCalls
fire("OnFillWorldObjectContextMenu", 0, ctxm, {}, false)
expect("Quick repair is internal: it does not register a second vehicle menu option", #ctxm.opts == 0)
expect("the removed standalone option does not scan base storage on right-click", bcCalls == bc0 and cachedCalls == cc0)

-- 3. no base set: proximity fallback, VRO fixers in uses --------------------------
BASE = nil
for _, it in ipairs({ table.unpack(playerInv.items) }) do playerInv:Remove(it) end
held, invalidated = {}, 0
local shelfTape = cont("shelfTape", { item("Base.DuctTape", { uses = 4 }), item("Base.DuctTape", { uses = 4 }), item("Base.DuctTape", { uses = 4 }) })
local toolbox = item("Base.Toolbox", { inv = cont("toolbox", { item("Base.Glue", { uses = 5 }), item("Base.Glue", { uses = 5 }) }) })
local shelfBox = cont("shelfBox", { toolbox })
PROX = { shelfTape, shelfBox }
local veh2 = mkVeh({ mkPart("Seat", "Base.SeatPart", 50), mkPart("Seat2", "Base.SeatPart2", 50),
                     mkPart("Window", "Base.Window", 0), mkPart("Door", "Base.Door", 40) })
lines, halos, Q = {}, {}, {}
EmpireQoL_QuickRepair(P, veh2)
expect("no base: halo says what the fallback reaches and how to set a base",
  haloWith("No base set: using the 2 containers within 16 tiles. Numpad 0 > Set the base here") == 1)
expect("VRO fixer counted in uses: one 4-use roll for a 3-use fixer, and the VRO option is clicked",
  playerInv:countAll("Base.DuctTape") == 1 and qIndex(function(a) return a.kind == "vro" and a.part == "Seat" end) ~= nil)
expect("Quick Fix temporarily relaxes VRO's uninstall blocker and restores the real sandbox rule afterwards",
  VRO.IsUninstallRequirementDisabled() == false)
halos = {}
land(veh2.parts[1], 20) -- evaluates Seat2/Window and then queues Door
local seat2 = lineWith("QuickRepair skip Seat2")
expect("a skill-gated VRO fixer is counted in the part's skip line", seat2 ~= nil and seat2:find("1 skill-gated", 1, true) ~= nil)
expect("blocked VRO candidates are named without leaking a long option list", seat2 ~= nil and seat2:find("VRO: no option clears skill+reserve", 1, true) ~= nil
  and seat2:find("Base.Glue", 1, true) == nil)
local win = lineWith("QuickRepair skip Window")
expect("a destroyed part with no VRO recipe gets its own line pointing at base spares", win ~= nil and win:find("needs a base spare", 1, true) ~= nil)
expect("proximity: a fixer in a toolbox on a shelf pays a vanilla fix (10 uses, 2 needed, 8 left)",
  qIndex(function(a) return a.kind == "fix" and a.part == "Door" end) ~= nil)
expect("the bottle comes out of the toolbox it sat in (no twin left behind)",
  toolbox.inv:countAll("Base.Glue") == 1 and playerInv:countAll("Base.Glue") == 1)
expect("off-screen menus carry the inhibit flag", #menuSelves > 0 and menuSelves[1].inhibitAutoMechanics_doPartContextMenu == true)

-- 4. the next pass does not repeat the halo -------------------------------------
expect("step 2 ran after the first transaction drained", logged("QuickRepair step 2: queued=") == 1)
expect("pass 2 does not repeat the no-base halo", haloWith("No base set") == 0)

-- 5. base set, stock inside bags and boxes on shelves (the index lists top-level items only) ----
BASE = { name = "Main" }
for _, it in ipairs({ table.unpack(playerInv.items) }) do playerInv:Remove(it) end
held, invalidated = {}, 0
local shelfA = cont("shelfA", { item("Base.Glue", { uses = 5 }) })
local box = item("Base.Toolbox", { inv = cont("box", { item("Base.Glue", { uses = 5 }), item("Base.Glue", { uses = 5 }) }) })
local shelfB = cont("shelfB", { box })
local puttyBag = item("Base.Bag_Duffel", { inv = cont("duffel", { item("Base.Putty", { uses = 10 }) }) })
local shelfC = cont("shelfC", { puttyBag })
BASECONTS = { shelfA, shelfB, shelfC }
FIX["Base.Fender"] = { fixing({ fixer("Base.Putty", 2) }) }
local veh3 = mkVeh({ mkPart("DoorA", "Base.Door", 50), mkPart("FenderA", "Base.Fender", 50) })
lines, halos, Q = {}, {}, {}
EmpireQoL_QuickRepair(P, veh3)
expect("base set: glue in a toolbox on another shelf counts when the indexed shelf alone is under need + reserve",
  qIndex(function(a) return a.kind == "fix" and a.part == "DoorA" end) ~= nil)
land(veh3.parts[1], 20) -- returns glue, then queues FenderA
expect("base set: putty only inside a bag on a shelf is found and pulled out of that bag",
  qIndex(function(a) return a.kind == "fix" and a.part == "FenderA" end) ~= nil and puttyBag.inv:countAll("Base.Putty") == 0
  and playerInv:countAll("Base.Putty") == 1)
expect("the indexed shelf is used first and its surviving bottle returns to that exact shelf",
  shelfA:countAll("Base.Glue") == 1 and box.inv:countAll("Base.Glue") == 2)

-- 6. failed constructors / VRO invocations return materials to the exact shelf ------
for _, it in ipairs({ table.unpack(playerInv.items) }) do playerInv:Remove(it) end
local failShelf = cont("failShelf", { item("Base.Glue", { uses = 10 }), item("Base.DuctTape", { uses = 10 }) })
BASECONTS = { failShelf }
FIX["Base.BadDoor"] = { fixing({ fixer("Base.Glue", 2) }) }
FIX["Base.BadSeatPart"] = { fixing({ fixer("Base.Glue", 2) }) }
FAIL_ACTION_PART = "BadDoor"
lines, halos, Q = {}, {}, {}
EmpireQoL_QuickRepair(P, mkVeh({ mkPart("BadDoor", "Base.BadDoor", 40) }))
expect("CleanUI constructor refusal: no action is queued and glue never leaves its shelf",
  #Q == 0 and failShelf:countAll("Base.Glue") == 1 and playerInv:countAll("Base.Glue") == 0
  and lineWith("QuickRepair action unavailable for BadDoor") ~= nil)

FAIL_ACTION_PART = nil
lines, halos, Q = {}, {}, {}
EmpireQoL_QuickRepair(P, mkVeh({ mkPart("BadSeat", "Base.BadSeatPart", 40) }))
expect("VRO callback that queues nothing: fetched tape is rolled back instead of being stranded on the player",
  #Q == 0 and failShelf:countAll("Base.DuctTape") == 1 and playerInv:countAll("Base.DuctTape") == 0
  and lineWith("VRO action did not queue for BadSeat") ~= nil
  and qIndex(function(a) return a.kind == "fix" end) == nil)

lines, halos, Q = {}, {}, {}
local noLand = mkPart("NoLand", "Base.BadDoor", 40)
EmpireQoL_QuickRepair(P, mkVeh({ noLand }))
Q = {} -- the action drained, but the part condition did not move
for _ = 1, 120 do fire("OnTick") end
expect("a queued repair that changes no condition is not retried four times with four more materials",
  logged("QuickRepair step 1: queued=1") == 1 and logged("QuickRepair step 2: queued=0") == 1
  and lineWith("QuickRepair step 1 outcome: improved=0 unchanged=1 returned=1") ~= nil
  and haloWith("unused stock was returned") == 1
  and failShelf:countAll("Base.Glue") == 1 and playerInv:countAll("Base.Glue") == 0)

realprint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then os.exit(1) end
