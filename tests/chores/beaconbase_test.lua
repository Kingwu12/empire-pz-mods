-- Mock test for 57_BeaconFromBase.lua (30 Nov 2026): the crew beacon upgrade and crew station costs count and take the
-- base's materials. The crew mod's own functions below copy NPC Crew 42 (Workshop 3800132623) as installed on 29 Nov:
-- Beacon.CanUpgrade (countInInventory via getAllEvalRecurse, rows in cost order), Beacon.ApplyUpgrade (re-check, then
-- Stations.TakeMaterials), Stations.HasMaterials and the all-or-nothing Stations.TakeMaterials.
-- Run: node tests/chores/runner.js EmpireQoL/42/media/lua/client/57_BeaconFromBase.lua tests/chores/beaconbase_test.lua
local handlers = {}
Events = setmetatable({}, {__index = function(t, name)
  local e = {Add = function(f) handlers[name] = handlers[name] or {}; table.insert(handlers[name], f) end}
  rawset(t, name, e); return e end})
local function fire(name, ...) for _, h in ipairs(handlers[name] or {}) do h(...) end end
local realprint = print
local printed = {}
print = function(s) printed[#printed + 1] = tostring(s) end
local halos = {}
HaloTextHelper = {addTextWithArrow = function(_, m) halos[#halos + 1] = m end, getColorGreen = function() return 1 end}
local T = 5000
function getTimestampMs() return T end
local mp = false
function isClient() return mp end
local NAMES = {["Base.ElectricWire"] = "Electric Wire", ["Base.ElectronicsScrap"] = "Electronics Scrap", ["Base.Battery"] = "Battery"}
function getItemNameFromFullType(ft) return NAMES[ft] or (ft:gsub("^Base%.", "")) end

local n, fails = 0, 0
local function expect(name, c) n = n + 1; if c then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name) end end

ArrayList = {new = function()
  local l = {t = {}}
  function l:add(x) self.t[#self.t + 1] = x end
  function l:size() return #self.t end
  function l:get(i) return self.t[i + 1] end
  return l end}

local itemsReads = 0
local function container(name, items)
  local c = {name = name, items = {}}
  function c:getItems() itemsReads = itemsReads + 1
    local t = self.items; return {size = function() return #t end, get = function(_, i) return t[i + 1] end} end
  function c:Remove(it)
    if self.locked then error("locked") end
    for i, x in ipairs(self.items) do if x == it then table.remove(self.items, i); it.cont = nil; return end end end
  function c:addItem(it) self.items[#self.items + 1] = it; it.cont = self; return it end
  function c:isInCharacterInventory() return self.carried == true end
  function c:getAllEvalRecurse(fn, list)
    list = list or ArrayList.new()
    for _, it in ipairs(self.items) do
      if fn(it) then list:add(it) end
      if it.inner then it.inner:getAllEvalRecurse(fn, list) end
    end
    return list
  end
  function c:count(ft) local k = 0; for _, it in ipairs(self.items) do if it.ft == ft then k = k + 1 end end return k end
  for _, it in ipairs(items or {}) do c:addItem(it) end
  return c
end
local function item(ft) local it = {ft = ft}
  function it:getFullType() return self.ft end
  function it:getContainer() return self.cont end
  return it end
local function many(ft, k) local t = {}; for _ = 1, k do t[#t + 1] = item(ft) end return t end
local function cat(...) local out = {}; for _, t in ipairs({...}) do for _, x in ipairs(t) do out[#out + 1] = x end end return out end

-- the player: one wire loose, one in a bag they carry
local inv = container("inventory")
local bagInv = container("bag", {item("Base.ElectricWire")}); bagInv.carried = true
local bag = item("Base.Bag_Schoolbag"); bag.inner = bagInv
inv:addItem(item("Base.ElectricWire")); inv:addItem(bag)
local P = {}
function P:getInventory() return inv end

-- the base: two shelves; the player's own inventory is in the list too and must not count twice
local shelfA = container("shelfA", cat(many("Base.ElectricWire", 3), many("Base.ElectronicsScrap", 10)))
local shelfB = container("shelfB", cat(many("Base.ElectricWire", 5), many("Base.Battery", 1), many("Base.Plank", 5)))
local baseList = {inv, shelfA, shelfB}
local liveCalls, cachedCalls = 0, 0
function EmpireQoL_BaseContainers() liveCalls = liveCalls + 1; return baseList end
function EmpireQoL_BaseContainersCached() cachedCalls = cachedCalls + 1; return baseList end
local held, invalidated = 0, 0
EmpireAutoChores = {hold = function() held = held + 1 end}
EmpireBaseCache = {invalidate = function() invalidated = invalidated + 1 end}

-- ===== NPC Crew, shared/BanditsNPCStations.lua (loaded before our client file) =====
BanditsNPC = {}
BanditsNPC.Stations = {}
local S = BanditsNPC.Stations
local cheatOn = false
function S.BuildCheat() return cheatOn end
local function countItem(player, fullType)
  local list = ArrayList.new()
  player:getInventory():getAllEvalRecurse(function(it) return it:getFullType() == fullType end, list)
  return list:size()
end
function S.HasMaterials(player, materials)
  if S.BuildCheat(player) then return true, "" end
  local missing = {}
  for ft, k in pairs(materials or {}) do
    local have = countItem(player, ft)
    if have < k then table.insert(missing, (ft:gsub("^Base%.", "")) .. " " .. have .. "/" .. k) end
  end
  return (#missing == 0), table.concat(missing, ", ")
end
function S.TakeMaterials(player, materials, out)
  if not player then return false, "" end
  if S.BuildCheat(player) then return true, "" end
  if isClient() then return false, "" end
  local ok, missing = S.HasMaterials(player, materials)
  if not ok then return false, missing end
  for ft, k in pairs(materials or {}) do
    local list = ArrayList.new()
    player:getInventory():getAllEvalRecurse(function(it) return it:getFullType() == ft end, list)
    local removed = 0
    for i = 0, list:size() - 1 do
      if removed >= k then break end
      local it = list:get(i)
      local c = it:getContainer()
      if c then c:Remove(it); removed = removed + 1 end
    end
  end
  return true, ""
end
local origTake = S.TakeMaterials
-- the hammer (30 Nov): NPC Crew's S.HasHammer looks on you only (getFirstTagEvalRecurse on the inventory)
ItemTag = {HAMMER = "Hammer"}
function BanditsNPC.Usable(it) return not it.broken end
local function findTag(c, tag, fn)
  for _, it in ipairs(c.items) do
    if it.tag == tag and fn(it) then return it end
    if it.inner then local r = findTag(it.inner, tag, fn); if r then return r end end
  end
end
for _, c in ipairs({inv, bagInv, shelfA, shelfB}) do
  c.getFirstTagEvalRecurse = function(self, tag, fn) return findTag(self, tag, fn) end
end
function S.HasHammer(player) return player:getInventory():getFirstTagEvalRecurse(ItemTag.HAMMER, BanditsNPC.Usable) ~= nil end
local origHas = S.HasHammer
local began = {}
function S.BeginUpgrade(player) began[#began + 1] = {"up", origHas(player)} end
function S.BeginBuildTier1(player) began[#began + 1] = {"t1", origHas(player)} end
local origUp, origT1 = S.BeginUpgrade, S.BeginBuildTier1
local function hammer(broken) local h = item("Base.Hammer"); h.tag = "Hammer"; h.broken = broken; return h end

assert(load(SRC, "57_BeaconFromBase"))()
expect("at load: the shared Stations pay functions are wrapped", S.TakeMaterials ~= origTake and S.TakeMaterials == EmpireBeaconFromBase._take)

-- ===== NPC Crew, client/BanditsNPCBeacon.lua (a client file loaded after ours) =====
BanditsNPC.Beacon = {}
local B = BanditsNPC.Beacon
B.UPGRADE_COST = {[2] = {{type = "Base.ElectricWire", count = 6}, {type = "Base.ElectronicsScrap", count = 10},
  {type = "Base.Battery", count = 2}}}
local function countInInventory(player, itemType)
  local k = 0
  pcall(function()
    local items = player:getInventory():getAllEvalRecurse(function(it) return it ~= nil and it:getFullType() == itemType end)
    k = items and items:size() or 0
  end)
  return k
end
function B.CanUpgrade(player, stage)
  local cost = B.UPGRADE_COST[stage]
  if not cost then return false, nil, nil end
  local missing, rows = {}, {}
  for _, need in ipairs(cost) do
    local have = countInInventory(player, need.type)
    local label = getItemNameFromFullType(need.type)
    rows[#rows + 1] = {label = label, have = have, need = need.count, ok = (have >= need.count)}
    if have < need.count then missing[#missing + 1] = string.format("%s %d/%d", label, have, need.count) end
  end
  if #missing > 0 then return false, table.concat(missing, ", "), rows end
  return true, nil, rows
end
function B.State(obj) return obj.st end
function B.ApplyUpgrade(obj, player)
  local st = B.State(obj)
  local nextStage = (st.stage or 1) + 1
  local ok, missing = B.CanUpgrade(player, nextStage)
  if not ok then B.note = missing; return end
  local cost = {}
  for _, need in ipairs(B.UPGRADE_COST[nextStage]) do cost[need.type] = (cost[need.type] or 0) + need.count end
  local paid, short = BanditsNPC.Stations.TakeMaterials(player, cost)
  if not paid then B.note = short; return end
  st.stage = nextStage
  return true
end
local beaconObj = {st = {stage = 1}}

local ok0 = B.CanUpgrade(P, 2)
expect("before the game starts the beacon check is the crew mod's own (inventory only)", ok0 == false)
fire("OnGameStart")
expect("on game start the beacon check is wrapped", B.CanUpgrade == EmpireBeaconFromBase._can)

-- 1. the window's list counts you + the base; one battery short
local ok, missing, rows = B.CanUpgrade(P, 2)
expect("window: still short of one battery", ok == false and missing == "Battery 1/2")
expect("window: wire counts the 2 on you (one in a bag) + 8 on the shelves, not your inventory twice",
  rows[1].have == 10 and rows[1].ok == true)
expect("window: scrap counts the shelf", rows[2].have == 10 and rows[2].ok == true and rows[3].have == 1 and rows[3].ok == false)

-- 2. upgrade with the base one battery short: nothing moves at all
local r = B.ApplyUpgrade(beaconObj, P)
expect("short: the upgrade does not happen", r == nil and beaconObj.st.stage == 1)
expect("short: nothing left the shelves", shelfA:count("Base.ElectricWire") == 3 and shelfA:count("Base.ElectronicsScrap") == 10
  and shelfB:count("Base.Battery") == 1 and inv:count("Base.ElectricWire") == 1)

-- 3. the 1-second cache: a battery arrives; within the second the window still reads the old count, then it updates
shelfB:addItem(item("Base.Battery"))
itemsReads = 0
ok = B.CanUpgrade(P, 2)
expect("cache: a second check within 1 s reads no shelf", itemsReads == 0 and ok == false)
T = T + 1001
ok, missing, rows = B.CanUpgrade(P, 2)
expect("cache: after 1 s it counts again and the upgrade is covered", ok == true and missing == nil and rows[3].have == 2)

-- 4. the upgrade: only the shortfall comes from the base, then the crew mod pays from you
held, invalidated, halos = 0, 0, {}
r = B.ApplyUpgrade(beaconObj, P)
expect("upgrade: done, stage 2", r == true and beaconObj.st.stage == 2)
expect("upgrade: you paid 6 wire (your 2 + 4 from the base), 4 wire stay on the shelves",
  shelfA:count("Base.ElectricWire") + shelfB:count("Base.ElectricWire") == 4 and inv:count("Base.ElectricWire") == 0
  and bagInv:count("Base.ElectricWire") == 0)
expect("upgrade: all scrap and both batteries came from the base and were spent",
  shelfA:count("Base.ElectronicsScrap") == 0 and shelfB:count("Base.Battery") == 0 and inv:count("Base.Battery") == 0)
expect("upgrade: the fetched items were held from the auto sort (16) and the base index refreshed", held == 16 and invalidated == 1)
expect("upgrade: the halo lists what came from the base", halos[1] == "Quartermaster: 10 Electronics Scrap, 2 Battery, 4 Electric Wire")

-- 5. crew stations (workstation build / upgrade): HasMaterials counts the base, TakeMaterials fetches
inv:addItem(item("Base.Plank"))
local okH, mm = S.HasMaterials(P, {["Base.Plank"] = 3})
expect("stations: 1 plank on you + 5 on the shelf covers 3", okH == true and mm == "")
local paid = S.TakeMaterials(P, {["Base.Plank"] = 3})
expect("stations: paid; 2 came from the shelf, 3 stay there", paid == true and shelfB:count("Base.Plank") == 3 and inv:count("Base.Plank") == 0)

-- 6. the pay step stays exact: a shelf that refuses to give its nails up must not lead to half a payment
local locked = container("locked", many("Base.Nails", 5)); locked.locked = true
baseList[#baseList + 1] = locked
inv:addItem(item("Base.Nails"))
T = T + 1001
okH = S.HasMaterials(P, {["Base.Nails"] = 4})
expect("exact: the check sees 1 + 5 nails", okH == true)
paid, mm = S.TakeMaterials(P, {["Base.Nails"] = 4})
expect("exact: the pay fails and takes NOTHING from you", paid == false and inv:count("Base.Nails") == 1 and locked:count("Base.Nails") == 5)
expect("exact: the refusal names what is short on you", mm == "Nails 1/4")
table.remove(baseList)

-- 7. the base cannot cover a line: nothing moves
paid = S.TakeMaterials(P, {["Base.Plank"] = 10})
expect("base short: refused, the 3 planks stay on the shelf", paid == false and shelfB:count("Base.Plank") == 3 and inv:count("Base.Plank") == 0)

-- 8. build cheat: the crew mod charges nothing, so nothing is fetched
cheatOn = true
paid = S.TakeMaterials(P, {["Base.Plank"] = 3})
expect("cheat: paid for free, the shelf keeps its planks", paid == true and shelfB:count("Base.Plank") == 3)
cheatOn = false

-- 9. a multiplayer client: hands off (the server pays there)
mp = true; T = T + 1001
okH = S.HasMaterials(P, {["Base.Plank"] = 3})
expect("multiplayer client: the crew mod's own answer (inventory only)", okH == false)
paid = S.TakeMaterials(P, {["Base.Plank"] = 3})
expect("multiplayer client: nothing fetched", paid == false and shelfB:count("Base.Plank") == 3)
mp = false

-- 9b. the hammer for a station build or upgrade
expect("at load: HasHammer, BeginUpgrade and BeginBuildTier1 are wrapped",
  S.HasHammer ~= origHas and S.BeginUpgrade ~= origUp and S.BeginBuildTier1 ~= origT1)
T = T + 1001
expect("no hammer on you or in the base: Need a hammer", S.HasHammer(P) == false)
local hb = hammer(true); shelfA:addItem(hb)
expect("a broken hammer on a base shelf does not count", S.HasHammer(P) == false)
local h1 = hammer(false); shelfB:addItem(h1)
expect("a hammer on a base shelf counts", S.HasHammer(P) == true)
local held0 = held
S.BeginUpgrade(P, "Reloader", {})
expect("starting the upgrade hands you the base hammer before the crew mod checks",
  began[#began][1] == "up" and began[#began][2] == true and h1.cont == inv and shelfB:count("Base.Hammer") == 0)
expect("the fetched hammer is held (not sorted back by the next auto sort)", held == held0 + 1)
local h2 = hammer(false); shelfA:addItem(h2)
S.BeginBuildTier1(P, "Reloader", "npc_1")
expect("your own hammer: nothing more is fetched", began[#began][1] == "t1" and h2.cont == shelfA)
inv:Remove(h1); shelfB:addItem(h1)
mp = true
expect("multiplayer client: only the hammer on you counts", S.HasHammer(P) == false)
S.BeginUpgrade(P, "Reloader", {})
expect("multiplayer client: nothing fetched", h1.cont == shelfB and h2.cont == shelfA and began[#began][2] == false)
mp = false
shelfA.locked = true; shelfB.locked = true
S.BeginUpgrade(P, "Reloader", {})
expect("a shelf that refuses the take: the hammer stays put, the upgrade still runs (and says Need a hammer)",
  h1.cont == shelfB and h2.cont == shelfA and began[#began][1] == "up" and began[#began][2] == false)
shelfA.locked = false; shelfB.locked = false
shelfA:Remove(hb); shelfA:Remove(h2); shelfB:Remove(h1)

-- 10. switched off, and installed only once
EmpireBeaconFromBase.OFF = true; T = T + 1001
okH = S.HasMaterials(P, {["Base.Plank"] = 3})
expect("off: inventory only again", okH == false)
EmpireBeaconFromBase.OFF = false
fire("OnGameStart")
expect("a second game start wraps nothing twice", EmpireBeaconFromBase.install() == 0 and B.CanUpgrade == EmpireBeaconFromBase._can)

realprint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then os.exit(1) end
