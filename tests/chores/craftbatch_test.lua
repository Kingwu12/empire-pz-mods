-- Mock test for 44_CraftFromBase.lua with Neat Crafting's batch (30 Nov 2026).
-- King: "im crafting but then it just nothing happens" and "when i try to do 20 earbuds at once it takes 50 screw
-- drivers into my inventory and makes my character walk somewhere".
-- Neat Crafting (workshop 3502080466, NC_CraftActionPanel.lua) moves every input that is not on you into your main
-- inventory with the game's transfer, which walks to the box; each batch step refreshes the window through
-- HandCraftPanel:updateContainers, where our shim used to add the base shelves. Checked here: the click fetches (one kept
-- tool per batch, the chosen items and types first), then the windows see only what is in reach until Neat ends the
-- batch (craftTimes and progressiveCraftBatch cleared), and the consume-time rescue only acts when a chosen item is
-- really off you. Mocks follow Neat's startHandcraft (sets craftTimes, progressiveCraftBatch, first-step refresh).
-- Run: NODE_PATH=$HOME/node_modules node tests/chores/runner.js EmpireQoL/42/media/lua/client/44_CraftFromBase.lua \
--          tests/chores/craftbatch_test.lua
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
local function logged(pat) local k = 0; for _, l in ipairs(lines) do if l:find(pat, 1, true) then k = k + 1 end end; return k end
local n, fails = 0, 0
local function expect(name, c, info) n = n + 1; if c then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name .. (info and ("  -- " .. tostring(info)) or "")) end end

local AL = {}; AL.__index = AL
local function list(t) return setmetatable({ t = t or {} }, AL) end
function AL:size() return #self.t end
function AL:get(i) return self.t[i + 1] end
function AL:add(x) self.t[#self.t + 1] = x end
function AL:set(i, x) self.t[i + 1] = x end
function AL:isEmpty() return #self.t == 0 end
local function has(l, x) for _, v in ipairs(l and l.t or {}) do if v == x then return true end end; return false end
ArrayList = { new = function() return list({}) end }

local now = 5000000
function getTimestampMs() return now end

-- items, containers, the player ------------------------------------------------------------------------------------
local nextId = 0
local function item(ft)
  nextId = nextId + 1
  local it = { ft = ft, id = nextId }
  function it:getFullType() return self.ft end
  function it:getID() return self.id end
  function it:getContainer() return self.cont end
  function it:getDisplayName() return (self.ft:gsub("^.-%.", "")) end
  function it:getCurrentUses() return nil end
  return it
end
local function container(name)
  local c = { name = name, list = list({}) }
  function c:getItems() return self.list end
  function c:Remove(it) for i, v in ipairs(self.list.t) do if v == it then table.remove(self.list.t, i); it.cont = nil; return end end end
  function c:addItem(it) self.list.t[#self.list.t + 1] = it; it.cont = self; return it end
  function c:getAllTypeRecurse(ft)
    local out = list({})
    local function walk(cc) for _, v in ipairs(cc.list.t) do if v.ft == ft then out:add(v) end; if v.bag then walk(v.bag) end end end
    walk(self); return out
  end
  function c:getItemById(id)
    local function walk(cc) for _, v in ipairs(cc.list.t) do if v.id == id then return v end; if v.bag then local r = walk(v.bag); if r then return r end end end end
    return walk(self)
  end
  return c
end
local function fill(c, ft, k) local made = {}; for _ = 1, k do made[#made + 1] = c:addItem(item(ft)) end; return made end
local function count(c, ft) return c:getAllTypeRecurse(ft):size() end

local P = { inv = container("inv") }
function P:getInventory() return self.inv end
function getSpecificPlayer() return P end
local nearBox = container("near")                       -- a box beside you: in reach
ISInventoryPaneContextMenu = { getContainers = function() return list({ P.inv, nearBox }) end }

local shelf1, shelf2 = container("shelf1"), container("shelf2")
local held = 0
EmpireAutoChores = { hold = function() held = held + 1 end }

-- recipes (InputScript: getPossibleInputItems, getIntAmount, isKeep, hasConsumeFromItem, hasCreateToItem) ------------
local function input(types, amount, opts)
  opts = opts or {}
  local poss = list({})
  for _, ft in ipairs(types) do poss:add({ getFullName = function() return ft end }) end
  return { getPossibleInputItems = function() return poss end, getIntAmount = function() return amount end,
    isKeep = function() return opts.keep == true end, hasConsumeFromItem = function() return opts.fluid == true end,
    hasCreateToItem = function() return false end, isAutomationOnly = function() return false end }
end
local function recipe(name, inputs) return { getName = function() return name end, getInputs = function() return list(inputs) end } end
local DISMANTLE = recipe("Dismantle Earbuds", { input({ "Base.Earbuds" }, 1), input({ "Base.Screwdriver" }, 1, { keep = true }) })

-- Neat Crafting -----------------------------------------------------------------------------------------------------
local order = {}
local logic = { picked = {}, canPerform = true, busy = false, flips = 0, manual = true }
function logic:setContainers(l) self.conts = l; order[#order + 1] = "set" end
function logic:refresh() order[#order + 1] = "refresh" end
function logic:getRecipe() return self.rec end
function logic:getRecipeData() local s = self; return { getAllInputItems = function() return list(s.picked) end } end
function logic:isCraftActionInProgress() return self.busy end
function logic:canPerformCurrentRecipe() return self.canPerform end
function logic:setManualSelectInputs(v) self.manual = v; self.flips = self.flips + 1 end
function logic:isManualSelectInputs() return self.manual end

NC_HandCraftPanel = { updateContainers = function(self) self.logic:setContainers(ISInventoryPaneContextMenu.getContainers(self.player)) end }
local hcp = setmetatable({ player = P, logic = logic }, { __index = NC_HandCraftPanel })
local returning, neatMode, shCalls, duringStart = false, "batch", 0, nil
NC_VanillaInputTransfer = { isReturningInputs = function() return returning end }
NC_CraftActionPanel = {
  startHandcraft = function(self, force, craftTimes)
    shCalls = shCalls + 1
    order[#order + 1] = "neat"
    if neatMode == "throw" then error("neat boom") end
    if self.logic:isCraftActionInProgress() or neatMode == "none" then return end
    self.craftTimes = craftTimes or 1
    self.progressiveCraftBatch = { firstIteration = true }
    self.HandCraftPanel:updateContainers()           -- Neat's first step re-reads the window
    duringStart = self.logic.conts
  end,
}
local cap = setmetatable({ player = P, logic = logic, HandCraftPanel = hcp }, { __index = NC_CraftActionPanel })
local queue = {}
ISTimedActionQueue = { getTimedActionQueue = function() return { queue = queue } end }
local performed = 0
ISHandcraftAction = { start = function() end, performRecipe = function() performed = performed + 1 end }

assert(load(SRC, "craftfrombase"))()
fire("OnGameStart"); fire("OnTick")
EmpireQoL_BaseContainers = function() return { shelf1, shelf2 } end
EmpireQoL_BaseContainersCached = function() return { shelf1, shelf2 } end

local function refreshSees() hcp:updateContainers(); return logic.conts end
local function reset()
  P.inv = container("inv"); shelf1.list = list({}); shelf2.list = list({})
  held, order, lines, shCalls, duringStart = 0, {}, {}, 0, nil
  cap.craftTimes, cap.progressiveCraftBatch = nil, nil
  logic.busy, returning, neatMode, queue = false, false, "batch", {}
  refreshSees(); order = {}
end

expect("the craft click is wrapped", NC_CraftActionPanel.startHandcraft ~= nil and logged("craft quartermaster armed") == 1)

-- 1. twenty earbuds: twenty earbuds and ONE screwdriver come, the chosen ones first -----------------------------------
reset()
local buds = fill(shelf1, "Base.Earbuds", 25)
local drivers = fill(shelf1, "Base.Screwdriver", 3)
fill(shelf2, "Base.Screwdriver", 50)
logic.rec = DISMANTLE
logic.picked = { buds[7], drivers[3] }
expect("outside a batch the window sees the base shelves", has(refreshSees(), shelf1))
order = {}
cap:startHandcraft(false, 20)
expect("20 earbuds fetched", count(P.inv, "Base.Earbuds") == 20, count(P.inv, "Base.Earbuds"))
expect("one screwdriver for the whole batch (was one per earbud)", count(P.inv, "Base.Screwdriver") == 1, count(P.inv, "Base.Screwdriver"))
expect("the very earbud and screwdriver the window chose are the ones fetched", buds[7].cont == P.inv and drivers[3].cont == P.inv)
expect("everything fetched is held from the auto sort", held == 21, held)
expect("in-reach list set and picked again before Neat runs", table.concat(order, ",", 1, 3) == "set,refresh,neat", table.concat(order, ","))
expect("Neat's first step sees no base shelf (nothing to walk to)", duringStart and not has(duringStart, shelf1) and not has(duringStart, shelf2)
  and has(duringStart, P.inv) and has(duringStart, nearBox))
expect("one console line for the batch", logged("Neat batch of 20 'Dismantle Earbuds', 21 item(s) fetched") == 1, lines[#lines])

-- 2. mid-batch refreshes stay in reach; the batch ending brings the base back ------------------------------------------
cap.craftTimes = 12
expect("a refresh mid-batch: still no base shelf", not has(refreshSees(), shelf1))
cap.craftTimes, cap.progressiveCraftBatch = nil, nil
expect("batch over: the window sees the base again", has(refreshSees(), shelf1) and has(logic.conts, shelf2))
expect("one 'batch ended' line", logged("Neat batch ended") == 1)
expect("and only one", (function() refreshSees(); return logged("Neat batch ended") == 1 end)())

-- 3. a screwdriver already in your bag: none fetched --------------------------------------------------------------------
reset()
fill(shelf1, "Base.Earbuds", 10); fill(shelf1, "Base.Screwdriver", 2)
local bag = item("Base.Bag_ToolBag"); bag.bag = container("toolbag"); P.inv:addItem(bag)
fill(bag.bag, "Base.Screwdriver", 1)
logic.picked = {}
cap:startHandcraft(false, 5)
expect("carried screwdriver (in a bag): 5 earbuds, no screwdriver", count(P.inv, "Base.Earbuds") == 5 and count(P.inv, "Base.Screwdriver") == 1)
cap.craftTimes, cap.progressiveCraftBatch = nil, nil

-- 4. a kept item something is poured from (a pot of water) is still counted per craft (unchanged) ----------------------
reset()
fill(shelf1, "Base.WaterPot", 5)
logic.rec = recipe("Boil", { input({ "Base.WaterPot" }, 1, { keep = true, fluid = true }) })
cap:startHandcraft(false, 3)
expect("keep + pour-from input x3: 3 fetched, as before", count(P.inv, "Base.WaterPot") == 3)
cap.craftTimes, cap.progressiveCraftBatch = nil, nil

-- 5. a tag input: the chosen kind, the chosen copy first ----------------------------------------------------------------
reset()
fill(shelf1, "Base.BatteryA", 3)
local bs = fill(shelf2, "Base.BatteryB", 3)
logic.rec = recipe("Wire", { input({ "Base.BatteryA", "Base.BatteryB" }, 1) })
logic.picked = { bs[2] }
cap:startHandcraft(false, 3)
expect("3 of the chosen kind, none of the other", count(P.inv, "Base.BatteryB") == 3 and count(P.inv, "Base.BatteryA") == 0)
expect("the chosen copy is among them", bs[2].cont == P.inv)
cap.craftTimes, cap.progressiveCraftBatch = nil, nil
-- already carrying one of that kind: the chosen shelf copy is not fetched on top
reset()
P.inv:addItem(item("Base.BatteryB"))
bs = fill(shelf2, "Base.BatteryB", 2)
logic.picked = { bs[1] }
cap:startHandcraft(false, 1)
expect("one already on you: nothing more fetched", count(P.inv, "Base.BatteryB") == 1 and held == 0)
cap.craftTimes, cap.progressiveCraftBatch = nil, nil

-- 6. clicks Neat turns down: nothing fetched, nothing held ----------------------------------------------------------------
reset()
fill(shelf1, "Base.Earbuds", 5); fill(shelf1, "Base.Screwdriver", 1)
logic.rec, logic.picked = DISMANTLE, {}
logic.busy = true
cap:startHandcraft(false, 5)
expect("a craft already running: nothing fetched, Neat still asked", count(P.inv, "Base.Earbuds") == 0 and shCalls == 1)
expect("and the window keeps the base", has(refreshSees(), shelf1))
logic.busy = false; returning = true
cap:startHandcraft(false, 5)
expect("last batch still putting things back: nothing fetched", count(P.inv, "Base.Earbuds") == 0 and has(refreshSees(), shelf1))
returning = false

-- 7. Neat starts nothing, or throws: no hold left behind ------------------------------------------------------------------
reset()
fill(shelf1, "Base.Earbuds", 5); fill(shelf1, "Base.Screwdriver", 1)
neatMode = "none"
cap:startHandcraft(false, 2)
expect("Neat started nothing: the window sees the base at once, no batch line", has(refreshSees(), shelf1) and logged("Neat batch of") == 0)
neatMode = "throw"
local ok, err = pcall(cap.startHandcraft, cap, false, 1)
expect("Neat throws: the error is passed on and the hold is off", not ok and tostring(err):find("neat boom", 1, true) and has(refreshSees(), shelf1), err)
neatMode = "batch"

-- 8. a batch that never ends (window closed mid-batch): let go after 5 minutes with nothing moving or queued --------------
reset()
fill(shelf1, "Base.Earbuds", 5); fill(shelf1, "Base.Screwdriver", 1)
cap:startHandcraft(false, 3)
now = now + 200000
expect("3 min with the count still: held", not has(refreshSees(), shelf1))
now = now + 110000; queue = { "craft" }
expect("past 5 min but an action is queued: held", not has(refreshSees(), shelf1))
queue = {}
expect("past 5 min, nothing queued: the base comes back, one line", has(refreshSees(), shelf1) and logged("idle for 5 min") == 1)
reset()
fill(shelf1, "Base.Earbuds", 9); fill(shelf1, "Base.Screwdriver", 1)
cap:startHandcraft(false, 9)
local stillHeld = true
for k = 1, 4 do now = now + 200000; cap.craftTimes = 9 - k; if has(refreshSees(), shelf1) then stillHeld = false end end
expect("a long batch whose count keeps moving stays held (13 min)", stillHeld)
cap.craftTimes, cap.progressiveCraftBatch = nil, nil; refreshSees()

-- 9. consume-time rescue: only when a chosen item is really off you ----------------------------------------------------
reset()
fill(shelf1, "Base.Earbuds", 2); fill(shelf1, "Base.Screwdriver", 1)
logic.rec, logic.picked = DISMANTLE, {}
cap:startHandcraft(false, 1)                                  -- fetched: the quartermaster stamp is fresh
cap.craftTimes, cap.progressiveCraftBatch = nil, nil
logic.canPerform, logic.flips, performed = false, 0, 0
local onMe = P.inv:getAllTypeRecurse("Base.Earbuds"):get(0)
ISHandcraftAction.performRecipe({ logic = logic, character = P, manualInputs = { [0] = list({ onMe }) } })
expect("every chosen item on you: no switch to automatic, the craft runs", logic.flips == 0 and performed == 1 and logged("fallback auto-select") == 0)
local away = item("Base.Earbuds"); shelf2:addItem(away)
ISHandcraftAction.performRecipe({ logic = logic, character = P, manualInputs = { [0] = list({ onMe, away }) } })
expect("a chosen item still on a shelf: switched to automatic, one line", logic.flips == 1 and logged("fallback auto-select") == 1)
ISHandcraftAction.performRecipe({ logic = logic, character = P, manualInputs = false })
expect("automatic window: nothing switched", logic.flips == 1)
now = now + 200000                                            -- no quartermaster craft lately (a double-click on an ammo box)
ISHandcraftAction.performRecipe({ logic = logic, character = P, manualInputs = { [0] = list({ away }) } })
expect("no quartermaster craft lately: never switched (the 28 Nov ammo box)", logic.flips == 1)

-- 10. builds still fetch a missing kept tool ------------------------------------------------------------------------------
reset()
fill(shelf1, "Base.Screwdriver", 2)
local nb = EmpireQoL_FetchForRecipe(P, recipe("Wall", { input({ "Base.Screwdriver" }, 1, { keep = true }) }), 1)
expect("a build with no screwdriver on you fetches one", nb == 1 and count(P.inv, "Base.Screwdriver") == 1)

realprint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then os.exit(1) end
