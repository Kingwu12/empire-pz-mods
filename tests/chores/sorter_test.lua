-- Mock test for EmpireSortAll_Client.lua (the sorter): the automation options of smartSort / EmpireSortAll.run
--   carriedOnly, sources, noCarried, itemFilter, quiet, plus the freeOf memo and the 30 s category-count cache,
--   and "no opts = the old behaviour" checked against the unpatched sorter.
-- Run (SRC = sorter, SRC2 = config, SRC3 = the sorter BEFORE the opts patch; SRC3 is optional, the A/B checks are skipped without it):
--   node tests/chores/runner.js EmpireSortAll/42/media/lua/client/EmpireSortAll_Client.lua tests/chores/sorter_test.lua \
--        EmpireSortAll/42/media/lua/client/EmpireSortAll_Config.lua /path/to/EmpireSortAll_Client.orig.lua
-- The sorter swallows most errors in pcall, so every scenario asserts that items really moved (the mocks reach the code).
local realPrint = print
local diag = {}
print = function(...)   -- the sorter prints a DIAG line per container per run; keep them out of the test output
  local t = {}
  for i = 1, select("#", ...) do t[i] = tostring((select(i, ...))) end
  diag[#diag + 1] = table.concat(t, " ")
end

Events = setmetatable({}, {__index = function(t, name)
  local e = {Add = function() end}; rawset(t, name, e); return e end})
Keyboard = {KEY_NUMPAD3 = 51}
local NOW = 5000000
function getTimestampMs() return NOW end
local WORLD, mdStore
mdStore = {}
ModData = {getOrCreate = function(k) mdStore[k] = mdStore[k] or {}; return mdStore[k] end}
local function halo(_, msg) table.insert(WORLD.halos, msg) end
HaloTextHelper = {addTextWithArrow = halo, addGoodText = halo, addBadText = halo,
  getColorGreen = function() return 1 end, getColorRed = function() return 2 end, getColorWhite = function() return 3 end}

-- ---- mocks (same style as production_test.lua) ----
local function obj(p, kind)
  local o = {p = p, kind = kind}
  return setmetatable(o, {__index = function(_, k) return function(self, ...) local v = p[k]; if type(v) == "function" then return v(self, ...) end; return v end end})
end
function instanceof(o, cls) return o ~= nil and type(o) == "table" and rawget(o, "kind") == cls end

local CAT = {Hammer = "Tool", Screws = "Material", Nails = "Material", Book = "Literature", Apple = "Food",
  Bullets9mm = "Ammo", Bullets45 = "Ammo"}
local function item(ft, o)
  o = o or {}
  local tp = (ft:gsub("^.-%.", ""))
  local cat = o.cat or CAT[tp]
  local kind = o.kind or (cat == "Food" and "Food") or nil
  local p = {getFullType = ft, getType = tp, getName = tp, getDisplayCategory = cat, getActualWeight = o.w or 1,
    isFavorite = o.fav or false, isEquipped = o.equipped or false, isRotten = o.rotten or false}
  for k, v in pairs(o.extra or {}) do p[k] = v end
  return obj(p, kind)
end
-- what an item adds to a box, as the game counts it: getUnequippedWeight (rounds loaded, liquid inside) when the item
-- has more than its own weight, else getActualWeight
local function wOf(it) local w = it.p.getUnequippedWeight or it.p.getActualWeight; return type(w) == "number" and w or 1 end

-- container with real add/remove/contains, weight capacity, and read counters (reads = items:get() calls)
local function cont(name, o)
  o = o or {}
  local c = {name = name, list = {}, cap = o.cap or 1000, ctype = o.ctype or "crate", lie = o.lie, allow = o.allow, reads = 0}
  local view = {
    size = function() return #c.list end,
    get = function(_, i) c.reads = c.reads + 1; return c.list[i + 1] end,
    isEmpty = function() return #c.list == 0 end,
  }
  function c:getItems() return view end
  function c:getCapacityWeight() local s = 0; for _, x in ipairs(c.list) do s = s + wOf(x) end return s end
  function c:getEffectiveCapacity() return c.cap end
  function c:getCapacity() return c.cap end
  function c:getType() return c.ctype end
  function c:getParent() return c.parentObj end
  function c:addItem(it) c.list[#c.list + 1] = it end
  function c:Remove(it) for i, x in ipairs(c.list) do if x == it then table.remove(c.list, i); return end end end
  function c:contains(it) for _, x in ipairs(c.list) do if x == it then return true end end return false end
  function c:isItemAllowed(it) if c.allow then return c.allow(it) end return true end
  function c:hasRoomFor(_, it) if c.lie then return true end return c:getCapacityWeight() + wOf(it) <= c.cap + 0.001 end
  function c:setDrawDirty() end
  return c
end
local function fill(c, ft, n, o) local out = {}; for _ = 1, n or 1 do local it = item(ft, o); c:addItem(it); out[#out + 1] = it end return out end
local function fillU(c, prefix, n, cat, w)   -- n items of n DISTINCT types (nothing for consolidate to merge)
  for i = 1, n do c:addItem(item("Base." .. prefix .. i, {cat = cat, w = w})) end
end
local function count(c, ft) local n = 0; for _, x in ipairs(c.list) do if x.p.getFullType == ft then n = n + 1 end end return n end
local function countPre(c, prefix) local n = 0; for _, x in ipairs(c.list) do if x.p.getFullType:find("^Base%." .. prefix) then n = n + 1 end end return n end
local function weightOf(c) return c:getCapacityWeight() end

local function list(t) return {size = function() return #t end, get = function(_, i) return t[i + 1] end} end
local function sqAt(x, y, z)
  z = z or 0
  local key = x .. "," .. y .. "," .. z
  if WORLD.squares[key] then return WORLD.squares[key] end
  local sq = {objs = {}, wobjs = {}}
  function sq:getX() return x end
  function sq:getY() return y end
  function sq:getZ() return z end
  function sq:getObjects() return list(sq.objs) end
  function sq:getWorldObjects() return list(sq.wobjs) end
  function sq:getRoom() return nil end
  function sq:AddWorldInventoryItem(it) sq.wobjs[#sq.wobjs + 1] = obj({getItem = it}); return it end
  function sq:transmitRemoveItemFromSquare(wo) for i, w in ipairs(sq.wobjs) do if w == wo then table.remove(sq.wobjs, i); return end end end
  WORLD.squares[key] = sq
  return sq
end
function getCell() return {getGridSquare = function(_, x, y, z) return WORLD.squares[x .. "," .. y .. "," .. z] end} end
local function onFloor(sq, it) sq.wobjs[#sq.wobjs + 1] = obj({getItem = it}); return it end
local function floorCount(ft)
  local n = 0
  for _, sq in pairs(WORLD.squares) do for _, wo in ipairs(sq.wobjs) do local it = wo:getItem(); if it and it.p.getFullType == ft then n = n + 1 end end end
  return n
end

-- a furniture object holding one container; tag = persisted lock (position key, same format as the sorter's containerKey)
local function store(name, x, y, ctype, o)
  o = o or {}
  local c = cont(name, {cap = o.cap, ctype = ctype, lie = o.lie, allow = o.allow})
  local sq = sqAt(x, y, 0)
  local ob = obj({getContainer = c, getContainerCount = 1, getContainerByIndex = c, getSquare = sq, getModData = o.md or {}})
  c.parentObj = ob
  sq.objs[#sq.objs + 1] = ob
  if o.tag then
    mdStore.EmpireStorageTags = mdStore.EmpireStorageTags or {}
    mdStore.EmpireStorageTags[x .. "|" .. y .. "|0|" .. ctype] = o.tag
  end
  WORLD.named[name] = c
  return c
end
-- an ammo can SET DOWN on a bench: a world item, scanned as a placed Ammo home
local function placedCan(x, y, cap)
  local c = cont("can", {cap = cap, ctype = "AmmoCan", allow = function(it) return it.p.getDisplayCategory == "Ammo" end})
  local canItem = obj({getType = "AmmoCan", getFullType = "Base.AmmoCan", getModData = {}, getInventory = c}, "InventoryContainer")
  sqAt(x, y, 0).wobjs[#sqAt(x, y, 0).wobjs + 1] = obj({getItem = canItem})
  WORLD.named.can = c
  return c
end

local P = {}
function P:isDead() return false end
function P:getInventory() return WORLD.inv end
function P:getCurrentSquare() return WORLD.psq end
function P:getPrimaryHandItem() return WORLD.hand end
function P:getSecondaryHandItem() return nil end
function P:Say(s) table.insert(WORLD.says, s) end
function getSpecificPlayer() return P end

-- a fresh world: the clock jumps far ahead so the sorter's 20 s scan cache and 30 s count cache start empty
local function newWorld()
  NOW = NOW + 1000000
  WORLD = {squares = {}, named = {}, halos = {}, says = {}}
  mdStore = {}
  WORLD.psq = sqAt(11, 12, 0)
  WORLD.inv = cont("inv", {cap = 500, ctype = "inventory"})
  return WORLD
end
local function hasHalo(s) for _, m in ipairs(WORLD.halos) do if m:find(s, 1, true) then return true end end return false end
local function hasSay(s) for _, m in ipairs(WORLD.says) do if m:find(s, 1, true) then return true end end return false end

-- content signature of a whole world, for the A/B comparison
local function sigOf(c)
  local t = {}
  for _, it in ipairs(c.list) do t[#t + 1] = it.p.getFullType .. (it.p.isFavorite and "*" or "") .. (it.p.isRotten and "!" or "") end
  table.sort(t)
  return table.concat(t, ",")
end
local function worldSig()
  local names = {}
  for n in pairs(WORLD.named) do names[#names + 1] = n end
  table.sort(names)
  local out = {}
  for _, n in ipairs(names) do out[#out + 1] = n .. "=[" .. sigOf(WORLD.named[n]) .. "]" end
  out[#out + 1] = "inv=[" .. sigOf(WORLD.inv) .. "]"
  local fl = {}
  for _, sq in pairs(WORLD.squares) do for _, wo in ipairs(sq.wobjs) do
    local it = wo:getItem()
    if it and not instanceof(it, "InventoryContainer") then fl[#fl + 1] = it.p.getFullType .. (it.p.isRotten and "!" or "") end
  end end
  table.sort(fl)
  out[#out + 1] = "floor=[" .. table.concat(fl, ",") .. "]"
  return table.concat(out, " ")
end

-- ---- load the sources ----
local function loadSorter(src, name)
  EmpireSortAll = {}   -- each load gets its own table; the module keeps its own upvalues (caches, counters)
  local f, err = load(src, name)
  if not f then return nil, err end
  local ok, e2 = pcall(f)
  if not ok or not EmpireSortAll.run then return nil, e2 or "no EmpireSortAll.run" end
  return EmpireSortAll.run
end
local cf, cerr = load(SRC2, "EmpireSortConfig"); assert(cf, cerr); cf()
local runPatched, perr = loadSorter(SRC, "EmpireSortAll_Client"); assert(runPatched, perr)
local SA_PATCHED = EmpireSortAll   -- the patched module table (transferVehicle); loading SRC3 replaces the global
local runOrig = nil
if type(SRC3) == "string" and #SRC3 > 0 then runOrig = loadSorter(SRC3, "EmpireSortAll_Client.orig") end

local fails, n = 0, 0
local function expect(name, cond, detail)
  n = n + 1
  if cond then realPrint("PASS " .. name)
  else fails = fails + 1; realPrint("FAIL " .. name .. (detail and ("  -- " .. detail) or "")) end
end
local function skip(name) realPrint("SKIP " .. name .. " (no unpatched sorter given as SRC3)") end
local RUN = runPatched
local function sortWith(run, opts) return run(P, opts) end

-- ======================================================================
-- worlds
-- ======================================================================
-- base: a Tools-locked toolbox holding a misfiled Screws, general shelves, a rotten apple, a stray hammer on a shelf,
-- duplicate books over two shelves, a nail on the floor, and a survivor carrying nails + a hammer.
local function baseWorld()
  local W = newWorld()
  local toolbox = store("toolbox", 10, 10, "crate", {tag = "Tools"})
  local shelf1 = store("shelf1", 12, 10, "shelves")
  local shelf2 = store("shelf2", 14, 10, "shelves")
  local shelf3 = store("shelf3", 16, 10, "shelves")
  fill(toolbox, "Base.Hammer"); fill(toolbox, "Base.Screws")
  fill(shelf1, "Base.Nails", 2); fill(shelf1, "Base.Apple", 1, {rotten = true})
  fill(shelf2, "Base.Book", 2)
  fill(shelf3, "Base.Book", 1); fill(shelf3, "Base.Hammer", 1)   -- the stray hammer
  onFloor(sqAt(11, 11, 0), item("Base.Nails"))
  fill(W.inv, "Base.Nails", 3); fill(W.inv, "Base.Hammer", 1)
  return W
end
-- empty-handed tidy: misfiled fresh apple in the locked toolbox, stray hammer on a shelf
local function tidyWorld()
  local W = newWorld()
  local toolbox = store("toolbox", 10, 10, "crate", {tag = "Tools"})
  local shelf1 = store("shelf1", 12, 10, "shelves")
  local shelf2 = store("shelf2", 14, 10, "shelves")
  fill(toolbox, "Base.Hammer"); fill(toolbox, "Base.Apple")
  fill(shelf1, "Base.Nails", 2); fill(shelf1, "Base.Hammer", 1)
  fill(shelf2, "Base.Book", 2)
  return W
end

-- ======================================================================
-- 1. no opts = old behaviour (and A/B against the unpatched sorter)
-- ======================================================================
do
  baseWorld()
  local ret = sortWith(RUN)
  local W = WORLD
  local tb, s1, s2, s3 = W.named.toolbox, W.named.shelf1, W.named.shelf2, W.named.shelf3
  local patchedSig = worldSig()
  expect("1 no opts: run returns true and the carried nails + hammer are filed (inventory emptied)", ret == true and #W.inv.list == 0 and count(s1, "Base.Nails") >= 5, worldSig())
  expect("1 no opts: misfiled Screws evicted from the locked toolbox", count(tb, "Base.Screws") == 0 and count(s1, "Base.Screws") == 1, worldSig())
  expect("1 no opts: magnet pulls the stray hammer and the carried one into the toolbox", count(tb, "Base.Hammer") == 3 and count(s3, "Base.Hammer") == 0, worldSig())
  -- 30 Nov 2026: no compost bin in this world, so the rotten apple waits on its shelf (it used to be dropped on the floor)
  expect("1 no opts: rotten apple with no compost bin in reach stays on its shelf (never the floor), floor nail picked up",
    count(s1, "Base.Apple") == 1 and floorCount("Base.Apple") == 0 and floorCount("Base.Nails") == 0
      and hasHalo("rotten food waiting: no compost bin with room in reach"), worldSig())
  expect("1 no opts: consolidate ran (duplicate books merged, CONSOLIDATED halo)", count(s2, "Base.Book") == 3 and #s3.list == 0 and hasHalo("CONSOLIDATED"), worldSig())
  if runOrig then
    baseWorld(); local r2 = sortWith(runOrig); local origSig = worldSig()
    expect("1 A/B: no opts leaves exactly the same contents as the unpatched sorter", r2 == true and patchedSig == origSig, patchedSig .. "  VS  " .. origSig)
  else skip("1 A/B base world") end

  -- empty-handed full tidy
  tidyWorld(); local ret2 = sortWith(RUN); local tb2, s1b = WORLD.named.toolbox, WORLD.named.shelf1
  local tsig = worldSig()
  expect("1b no opts, empty-handed: misfiled apple leaves the toolbox, stray hammer comes in",
    ret2 == true and count(tb2, "Base.Apple") == 0 and count(tb2, "Base.Hammer") == 2 and count(s1b, "Base.Hammer") == 0, tsig)
  if runOrig then
    tidyWorld(); sortWith(runOrig); local osig = worldSig()
    expect("1b A/B: empty-handed tidy identical to the unpatched sorter", tsig == osig, tsig .. "  VS  " .. osig)
  else skip("1b A/B tidy world") end
  tidyWorld(); local before = worldSig(); sortWith(RUN, {carriedOnly = true})
  expect("1b carriedOnly with nothing carried changes nothing", worldSig() == before, worldSig())
end

-- ======================================================================
-- 2. carriedOnly = deposit only
-- ======================================================================
do
  baseWorld()
  local ret = sortWith(RUN, {carriedOnly = true})
  local W = WORLD
  local tb, s1, s2, s3 = W.named.toolbox, W.named.shelf1, W.named.shelf2, W.named.shelf3
  expect("2 carriedOnly: run returns true, the carried nails are still filed and the carried hammer goes to the locked toolbox",
    ret == true and #W.inv.list == 0 and count(s1, "Base.Nails") == 5 and count(tb, "Base.Hammer") == 2, worldSig())
  expect("2 carriedOnly: the misfiled Screws stay in the toolbox (no eviction)", count(tb, "Base.Screws") == 1 and count(s1, "Base.Screws") == 0, worldSig())
  expect("2 carriedOnly: the stray hammer on a shelf is not magnet-pulled", count(s3, "Base.Hammer") == 1, worldSig())
  expect("2 carriedOnly: the rotten apple is not purged and nothing is dropped", count(s1, "Base.Apple") == 1 and floorCount("Base.Apple") == 0, worldSig())
  expect("2 carriedOnly: the floor nail is not picked up", floorCount("Base.Nails") == 1, worldSig())
  expect("2 carriedOnly: consolidateTypes does not run (books stay split, no consolidate halo)",
    count(s2, "Base.Book") == 2 and count(s3, "Base.Book") == 1 and not hasHalo("CONSOLIDATED") and not hasHalo("Already consolidated"), worldSig())

  -- placed ammo can restock
  local function canWorld(carryNails)
    local W2 = newWorld()
    local shelf1 = store("shelf1", 12, 10, "shelves")
    fill(shelf1, "Base.Bullets9mm", 4); fill(shelf1, "Base.Nails", 1)
    placedCan(13, 11, 10)
    if carryNails then fill(W2.inv, "Base.Nails", 1) end
    return W2
  end
  canWorld(false); sortWith(RUN)
  expect("2b no opts, empty-handed: the placed ammo can pulls the shelf's ammo (restock runs)", count(WORLD.named.can, "Base.Bullets9mm") == 4, worldSig())
  -- empty-handed on purpose: with something in the pack the carry-scope gate would skip the restock even without carriedOnly
  canWorld(false); local r3 = sortWith(RUN, {carriedOnly = true})
  expect("2b carriedOnly: the placed-can restock is skipped (ammo stays on the shelf, can stays empty)",
    r3 == true and count(WORLD.named.shelf1, "Base.Bullets9mm") == 4 and #WORLD.named.can.list == 0, worldSig())
  canWorld(true); sortWith(RUN, {carriedOnly = true})
  expect("2b carriedOnly with a carried nail: the nail is filed, the can is still not restocked",
    #WORLD.inv.list == 0 and count(WORLD.named.shelf1, "Base.Nails") == 2 and #WORLD.named.can.list == 0, worldSig())

  -- over-capacity shed: empty-handed, a 3-weight shelf holding 5 books
  local function shedWorld()
    local W2 = newWorld()
    local a = store("shelfA", 10, 10, "shelves", {cap = 3}); fillU(a, "Bk", 5, "Literature")
    local b = store("shelfB", 12, 10, "shelves"); fill(b, "Base.Nails", 1)
    return W2
  end
  shedWorld(); sortWith(RUN)
  expect("2c no opts: an over-capacity shelf sheds down to its cap (shed runs)", countPre(WORLD.named.shelfA, "Bk") == 3 and countPre(WORLD.named.shelfB, "Bk") == 2, worldSig())
  local ps = worldSig()
  if runOrig then
    shedWorld(); sortWith(runOrig)
    expect("2c A/B: the shed result equals the unpatched sorter", ps == worldSig(), ps .. "  VS  " .. worldSig())
  else skip("2c A/B shed world") end
  shedWorld(); sortWith(RUN, {carriedOnly = true})
  expect("2c carriedOnly: the over-capacity shelf is left alone (no shed)", countPre(WORLD.named.shelfA, "Bk") == 5 and countPre(WORLD.named.shelfB, "Bk") == 0, worldSig())

  -- compost routing (PASS A): a rotten apple on a shelf goes into the composter on a full tidy, stays on a deposit-only run
  local function compostWorld()
    local W2 = newWorld()
    local sh = store("shelf1", 10, 10, "shelves"); fill(sh, "Base.Nails", 1); fill(sh, "Base.Apple", 1, {rotten = true})
    store("composter", 12, 10, "composter", {cap = 39})
    return W2
  end
  compostWorld(); sortWith(RUN)
  expect("2c no opts: the rotten apple is routed into the composter (compost routing runs)", count(WORLD.named.composter, "Base.Apple") == 1 and floorCount("Base.Apple") == 0, worldSig())
  compostWorld(); sortWith(RUN, {carriedOnly = true})
  expect("2c carriedOnly: no compost routing, the rotten apple stays on the shelf", count(WORLD.named.composter, "Base.Apple") == 0 and count(WORLD.named.shelf1, "Base.Apple") == 1 and floorCount("Base.Apple") == 0, worldSig())

  -- rotten food in the pack: a deposit-only run has no rot purge (PASS A), so it must not shelve rot next to fresh food;
  -- the rotten apple stays in the pack until a full sort purges it. (The unpatched sorter filed it and purged it afterwards.)
  local function rotWorld()
    local W2 = newWorld()
    local fr = store("fridge", 10, 10, "fridge"); fill(fr, "Base.Apple", 1)
    store("shelf1", 12, 10, "shelves")
    fill(W2.inv, "Base.Apple", 1, {rotten = true})
    return W2
  end
  local W2 = rotWorld(); sortWith(RUN, {carriedOnly = true})
  expect("2d carriedOnly leaves a carried ROTTEN apple in the pack: the fridge keeps only the fresh one", count(WORLD.named.fridge, "Base.Apple") == 1 and count(W2.inv, "Base.Apple") == 1 and floorCount("Base.Apple") == 0, worldSig())
  local W3 = rotWorld(); sortWith(RUN)
  expect("2d no opts, no compost bin in reach: the carried rotten apple is put in the fridge and waits there, never the floor",
    count(WORLD.named.fridge, "Base.Apple") == 2 and count(W3.inv, "Base.Apple") == 0 and floorCount("Base.Apple") == 0, worldSig())

  -- 30 Nov 2026, King: rot in the fridge was dropped on the floor beside it when the compost bin was not in reach.
  -- Now: rot goes to a compost bin that takes it and has room, otherwise it stays in its box until the next full sort.
  local function fridgeRotWorld(binCap, binAllow)
    local W2 = newWorld()
    local fr = store("fridge", 10, 10, "fridge"); fill(fr, "Base.Apple", 1); fill(fr, "Base.Apple", 2, {rotten = true})
    if binCap then store("composter", 12, 10, "composter", {cap = binCap, allow = binAllow}) end
    return W2
  end
  fridgeRotWorld(nil); sortWith(RUN)
  expect("2e no compost bin in reach: both rotten apples stay in the fridge, nothing on the floor, one Say",
    count(WORLD.named.fridge, "Base.Apple") == 3 and floorCount("Base.Apple") == 0
      and hasSay("2 rotten item(s) wait in their box: no compost bin with room in reach."), worldSig())
  fridgeRotWorld(39); sortWith(RUN)
  expect("2e a compost bin in reach: both rotten apples go into it, the fresh one stays in the fridge",
    count(WORLD.named.fridge, "Base.Apple") == 1 and count(WORLD.named.composter, "Base.Apple") == 2 and floorCount("Base.Apple") == 0
      and hasHalo("Composted 2 ROTTEN food"), worldSig())
  fridgeRotWorld(39, function() return false end); sortWith(RUN)
  expect("2e a compost bin that refuses the item: the rot stays in the fridge (no forced add, no floor)",
    count(WORLD.named.fridge, "Base.Apple") == 3 and count(WORLD.named.composter, "Base.Apple") == 0 and floorCount("Base.Apple") == 0, worldSig())
  fridgeRotWorld(0.05); sortWith(RUN)
  expect("2e a full compost bin: the rot stays in the fridge, nothing on the floor",
    count(WORLD.named.composter, "Base.Apple") == 0 and floorCount("Base.Apple") == 0 and count(WORLD.named.fridge, "Base.Apple") == 3, worldSig())

  -- 30 Nov 2026, King: the compost bin only took the rot when he stood next to it. A bin outside the base's rectangle,
  -- in the Empire Zones yard, is now found when you sort from inside the base; no other yard box joins the sort.
  local function yardWorld()
    local W2 = newWorld()
    local fr = store("fridge", 10, 10, "fridge"); fill(fr, "Base.Apple", 1); fill(fr, "Base.Apple", 2, {rotten = true})
    store("composter", 35, 12, "composter", {cap = 39})          -- in the yard row, outside the base rectangle
    store("yardcrate", 30, 12, "crate")                           -- a plain crate in the yard: not part of the sort
    store("farbin", 35, 30, "composter", {cap = 39})              -- a compost bin outside the yard: not reached
    fill(W2.inv, "Base.Nails", 2)
    return W2
  end
  EmpireBases = {scanBounds = function() return 5, 20, 5, 20, 0, 0, {name = "Main"} end}
  EmpireZones = {yardArea = function() return {rows = {[12] = {3, 40}, [30] = {50, 60}}} end}
  yardWorld(); sortWith(RUN)
  expect("2f sorting inside the base: the compost bin in the yard takes both rotten apples",
    count(WORLD.named.composter, "Base.Apple") == 2 and count(WORLD.named.fridge, "Base.Apple") == 1 and floorCount("Base.Apple") == 0, worldSig())
  expect("2f a plain crate in the yard and a bin outside the yard are left alone",
    #WORLD.named.yardcrate.list == 0 and #WORLD.named.farbin.list == 0, worldSig())
  EmpireBases = {scanBounds = function() return nil end}
  yardWorld(); sortWith(RUN)
  expect("2f sorting away from the base (radius box): no yard sweep, the rot waits in the fridge",
    count(WORLD.named.composter, "Base.Apple") == 0 and count(WORLD.named.fridge, "Base.Apple") == 3, worldSig())
  EmpireBases, EmpireZones = nil, nil
  yardWorld(); sortWith(RUN)
  expect("2f no Empire Zones loaded: same as before, the rot waits in the fridge",
    count(WORLD.named.composter, "Base.Apple") == 0 and count(WORLD.named.fridge, "Base.Apple") == 3, worldSig())
end

-- ======================================================================
-- 3. sources / noCarried / itemFilter
-- ======================================================================
local function nodeWorld()
  local W = newWorld()
  store("toolbox", 10, 10, "crate", {tag = "Tools"})
  store("ammobox", 12, 10, "crate", {tag = "Ammo"})
  local shelf1 = store("shelf1", 14, 10, "shelves"); fill(shelf1, "Base.Nails", 2)
  local node = store("node", 16, 12, "crate", {md = {EmpireProd = {recipe = "charcoal"}}})   -- a production node: excluded from the store scan
  fill(node, "Base.Nails", 3); fill(node, "Base.Nails", 1, {fav = true}); fill(node, "Base.Hammer", 1); fill(node, "Base.Bullets9mm", 4)
  local gun = item("Base.Pistol", {kind = "HandWeapon", equipped = true, extra = {isRanged = true, getAmmoType = "Base.Bullets9mm"}})
  W.inv:addItem(gun); W.hand = gun    -- a pistol in the hand: its ammo type is gun loadout
  fill(W.inv, "Base.Nails", 2); fill(W.inv, "Base.Bullets9mm", 5); fill(W.inv, "Base.Hammer", 1)
  return W
end
local function filterNailsAmmo(it) local ft = it:getFullType(); return ft == "Base.Nails" or ft == "Base.Bullets9mm" end
local function filterHammer(it) return it:getFullType() == "Base.Hammer" end
do
  local W = nodeWorld()
  local node, shelf1, ammobox, tb = W.named.node, W.named.shelf1, W.named.ammobox, W.named.toolbox
  local ret = sortWith(RUN, {carriedOnly = true, sources = {node}, noCarried = true, itemFilter = filterNailsAmmo})
  expect("3 sources: only the matching items leave the node (3 nails to the shelf, 4 rounds of the pistol's ammo type to the ammo box)",
    ret == true and count(shelf1, "Base.Nails") == 5 and count(ammobox, "Base.Bullets9mm") == 4 and count(node, "Base.Nails") == 1 and count(node, "Base.Bullets9mm") == 0, worldSig())
  expect("3 sources: the non-matching hammer and the favourite nail stay in the node, nothing is deposited into the node",
    count(node, "Base.Hammer") == 1 and #node.list == 2 and (node.list[1].p.isFavorite == true or node.list[2].p.isFavorite == true) and #tb.list == 0, worldSig())
  expect("3 noCarried: the survivor's own inventory is untouched",
    #W.inv.list == 9 and count(W.inv, "Base.Nails") == 2 and count(W.inv, "Base.Bullets9mm") == 5 and count(W.inv, "Base.Hammer") == 1, worldSig())

  W = nodeWorld(); node, shelf1, ammobox, tb = W.named.node, W.named.shelf1, W.named.ammobox, W.named.toolbox
  sortWith(RUN, {carriedOnly = true, itemFilter = filterNailsAmmo})
  expect("3 carried + filter: carried nails filed, loadout rounds in the pack are NOT, filtered-out hammer stays, unlisted node untouched",
    count(shelf1, "Base.Nails") == 4 and count(W.inv, "Base.Bullets9mm") == 5 and count(ammobox, "Base.Bullets9mm") == 0 and count(W.inv, "Base.Hammer") == 1 and count(tb, "Base.Hammer") == 0
      and #node.list == 9, worldSig())   -- the node, not listed as a source, is left alone

  W = nodeWorld(); node, shelf1, ammobox, tb = W.named.node, W.named.shelf1, W.named.ammobox, W.named.toolbox
  sortWith(RUN, {carriedOnly = true, sources = {node}, itemFilter = filterNailsAmmo})
  expect("3 sources + carried: node rounds filed, the pack's own loadout rounds are not (same type, same run)",
    count(ammobox, "Base.Bullets9mm") == 4 and count(W.inv, "Base.Bullets9mm") == 5 and count(shelf1, "Base.Nails") == 7 and count(W.inv, "Base.Nails") == 0, worldSig())

  W = nodeWorld(); node, shelf1, ammobox, tb = W.named.node, W.named.shelf1, W.named.ammobox, W.named.toolbox
  sortWith(RUN, {carriedOnly = true, itemFilter = filterHammer})
  expect("3 filter applies to carried items: only the hammer is filed, to the locked toolbox",
    count(tb, "Base.Hammer") == 1 and count(W.inv, "Base.Hammer") == 0 and count(W.inv, "Base.Nails") == 2 and count(shelf1, "Base.Nails") == 2, worldSig())

  W = nodeWorld(); local before = worldSig()
  sortWith(RUN, {carriedOnly = true, noCarried = true})
  expect("3 noCarried without sources moves nothing", worldSig() == before, worldSig())
end

-- ======================================================================
-- 4. quiet / carriedOnly chatter
-- ======================================================================
local function sortedWorld()
  local W = newWorld()
  local toolbox = store("toolbox", 10, 10, "crate", {tag = "Tools"}); fill(toolbox, "Base.Hammer")
  local shelf1 = store("shelf1", 12, 10, "shelves"); fill(shelf1, "Base.Nails", 2)
  return W
end
do
  sortedWorld(); sortWith(RUN)
  expect("4 no opts, nothing to move: 'Nothing to move' halo and Say", hasHalo("Nothing to move - already sorted") and hasSay("Storage's already in order."), table.concat(WORLD.halos, " | "))
  sortedWorld(); sortWith(RUN, {carriedOnly = true})
  expect("4 carriedOnly, nothing to move: silent", not hasHalo("Nothing to move") and not hasSay("already in order"), table.concat(WORLD.halos, " | "))
  sortedWorld(); sortWith(RUN, {quiet = true})
  expect("4 quiet, nothing to move: silent", not hasHalo("Nothing to move") and not hasSay("already in order"), table.concat(WORLD.halos, " | "))
  newWorld(); sortWith(RUN)
  expect("4 no opts, no storage: 'No storage nearby' halo and Say", hasHalo("No storage nearby to sort") and hasSay("No storage close enough to sort."))
  newWorld(); sortWith(RUN, {carriedOnly = true}); local a = hasHalo("No storage nearby to sort") or hasSay("No storage close enough to sort.")
  newWorld(); sortWith(RUN, {quiet = true}); local b = hasHalo("No storage nearby to sort") or hasSay("No storage close enough to sort.")
  expect("4 carriedOnly / quiet, no storage: silent", not a and not b)
  baseWorld(); sortWith(RUN, {carriedOnly = true})
  expect("4 quiet only hides idle chatter: a real deposit still reports SORTED", hasHalo("SORTED") and hasSay("Sorted"), table.concat(WORLD.halos, " | "))
  -- the "BASE SORT: <name>" banner also counts as chatter (EmpireBases stub: no scanBounds, so the radius box is used)
  EmpireBases = {activeBase = function() return {name = "Main"} end}
  sortedWorld(); sortWith(RUN); local bannerNoOpts = hasHalo("BASE SORT: Main")
  sortedWorld(); sortWith(RUN, {carriedOnly = true}); local bannerCarried = hasHalo("BASE SORT")
  EmpireBases = nil
  expect("4 the BASE SORT banner shows on a normal sort and not on a carriedOnly beat", bannerNoOpts and not bannerCarried)
end

-- ======================================================================
-- 5. capacity + the freeOf memo
-- ======================================================================
-- 5a: two Ammo-locked crates; the first has room for 2 more, the second is empty. Ammo is fill-one-first, so the
-- fullest box with room goes first; 5 rounds must put 2 in the first and spill 3 to the second.
local function ammoWorld(lieA)
  local W = newWorld()
  local a = store("ammoA", 10, 10, "crate", {tag = "Ammo", cap = 10, lie = lieA})
  store("ammoB", 12, 10, "crate", {tag = "Ammo", cap = 20})
  fillU(a, "Fill", 8, "Ammo")
  fillU(W.inv, "Rnd", 5, "Ammo")
  return W
end
-- 5b: A is the home that already holds the category but is nearly full; B and C are general shelves. Each 2-weight
-- item must go to the shelf with the most free weight AT THAT MOMENT, so B and C alternate (B 11 free, C 10 free).
local function spreadWorld()
  local W = newWorld()
  local a = store("shelfA", 10, 10, "shelves", {cap = 5}); fill(a, "Base.Nails", 3)
  local b = store("shelfB", 12, 10, "shelves", {cap = 20}); fillU(b, "BkB", 9, "Literature")
  local c = store("shelfC", 14, 10, "shelves", {cap = 20}); fillU(c, "BkC", 10, "Literature")
  fillU(W.inv, "NutsBolts", 5, "Material", 2)   -- Building, like the nails on A (30 Nov split)
  return W
end
do
  local W = ammoWorld(false)
  local ret = sortWith(RUN, {carriedOnly = true})
  local a, b = W.named.ammoA, W.named.ammoB
  expect("5a capacity: 5 rounds -> 2 in the nearly full first box, 3 spill to the second",
    ret == true and countPre(a, "Rnd") == 2 and countPre(b, "Rnd") == 3 and #W.inv.list == 0, worldSig())
  W = ammoWorld(true); sortWith(RUN, {carriedOnly = true}); a, b = W.named.ammoA, W.named.ammoB
  expect("5a capacity: a box whose hasRoomFor lies (always true) is still held to its real weight cap",
    countPre(a, "Rnd") == 2 and weightOf(a) <= 10.001 and countPre(b, "Rnd") == 3, worldSig())
  if runOrig then
    ammoWorld(false); sortWith(RUN); local ps = worldSig()
    ammoWorld(false); sortWith(runOrig); local os_ = worldSig()
    expect("5a A/B: same distribution as the unpatched sorter", ps == os_, ps .. "  VS  " .. os_)
  else skip("5a A/B ammo world") end

  W = spreadWorld(); sortWith(RUN, {carriedOnly = true})
  local A, B, C = W.named.shelfA, W.named.shelfB, W.named.shelfC
  expect("5b freeOf memo: after every move the next item goes to the shelf that is NOW emptiest (A 1, B 2, C 2), no box over its cap",
    countPre(A, "NutsBolts") == 1 and countPre(B, "NutsBolts") == 2 and countPre(C, "NutsBolts") == 2
      and weightOf(A) <= 5.001 and weightOf(B) <= 20.001 and weightOf(C) <= 20.001, worldSig())
  if runOrig then
    spreadWorld(); sortWith(RUN); local ps = worldSig()
    spreadWorld(); sortWith(runOrig); local os_ = worldSig()
    expect("5b A/B: the memoised sorter picks the same shelves as the unpatched one", ps == os_, ps .. "  VS  " .. os_)
  else skip("5b A/B spread world") end
  -- mutation check: take the invalidation out of placeInto; the same scenario must now go wrong (B takes everything),
  -- which proves the check above actually exercises the memo.
  local mut, reps = SRC:gsub("touched%[dest%] = true; touched%[fromCont%] = true; freeDirty%(dest, fromCont%); return dest",
    "touched[dest] = true; touched[fromCont] = true; return dest")
  if reps == 1 then
    local runMut = loadSorter(mut, "EmpireSortAll_Client.mutant")
    spreadWorld(); sortWith(runMut, {carriedOnly = true})
    local mB, mC = countPre(WORLD.named.shelfB, "NutsBolts"), countPre(WORLD.named.shelfC, "NutsBolts")
    expect("5b mutation: without freeDirty in placeInto the spread breaks (check is sensitive to the memo)", mB == 4 and mC == 0, "B=" .. mB .. " C=" .. mC)
  else realPrint("SKIP 5b mutation (placeInto line not found in SRC)") end
end

-- ======================================================================
-- 6. category-count cache (carriedOnly only, 30 s)
-- ======================================================================
do
  local W = newWorld()
  local g1 = store("g1", 10, 10, "shelves"); fill(g1, "Base.Book", 3)
  local g2 = store("g2", 12, 10, "shelves"); fill(g2, "Base.Hammer", 3)
  local g3 = store("g3", 14, 10, "shelves"); fill(g3, "Base.Nails", 4)
  local T0 = NOW
  local function reset() g1.reads, g2.reads, g3.reads = 0, 0, 0 end
  fill(W.inv, "Base.Book", 1); reset()
  local r1 = sortWith(RUN, {carriedOnly = true})
  expect("6 run 1: every general container is counted once (3 + 3 + 4 item reads), the book goes to the book shelf",
    r1 == true and g1.reads == 3 and g2.reads == 3 and g3.reads == 4 and count(g1, "Base.Book") == 4, g1.reads .. "/" .. g2.reads .. "/" .. g3.reads)
  NOW = T0 + 5000; fill(W.inv, "Base.Book", 1); reset()
  sortWith(RUN, {carriedOnly = true})
  expect("6 run 2 (+5 s): the untouched containers are NOT re-read (fewer reads than run 1)", g2.reads == 0 and g3.reads == 0, g1.reads .. "/" .. g2.reads .. "/" .. g3.reads)
  expect("6 run 2 (+5 s): the container run 1 deposited into IS re-counted", g1.reads > 0 and count(g1, "Base.Book") == 5, g1.reads .. "/" .. g2.reads .. "/" .. g3.reads)
  NOW = T0 + 29000; fill(W.inv, "Base.Book", 1); reset()
  sortWith(RUN, {carriedOnly = true})
  expect("6 run 3 (+29 s): still inside the 30 s window, still cached", g2.reads == 0 and g3.reads == 0, g1.reads .. "/" .. g2.reads .. "/" .. g3.reads)
  NOW = T0 + 31000; fill(W.inv, "Base.Book", 1); reset()
  sortWith(RUN, {carriedOnly = true})
  expect("6 run 4 (+31 s): the window is over, everything is counted again", g2.reads == 3 and g3.reads == 4, g1.reads .. "/" .. g2.reads .. "/" .. g3.reads)
end
-- behavioural proof of "cached = stale hints, fresh = real counts": g1 holds a hammer, g2 a book. Run 1 (carriedOnly)
-- fills the cache. Behind the sorter's back the hammer moves to g2. Then a hammer is deposited:
--   carriedOnly within 30 s  -> cached g1 still "holds" a tool, g1 wins the tie -> hammer to g1
--   carriedOnly after 30 s   -> recounted -> g2 (it really holds the tool)
--   no opts (any time)       -> never uses the cache -> g2
local function staleRun(opts, dt)
  local W = newWorld()
  local g1 = store("g1", 10, 10, "shelves"); fill(g1, "Base.Hammer", 1)
  local g2 = store("g2", 12, 10, "shelves"); fill(g2, "Base.Book", 1)
  fill(W.inv, "Base.Book", 1)
  local T = NOW
  sortWith(RUN, {carriedOnly = true})                      -- fills the cache; the book goes to g2 (touched, so g2 is not cached)
  local h = g1.list[1]; g1:Remove(h); g2:addItem(h)        -- the hammer moves without the sorter
  NOW = T + dt
  fill(W.inv, "Base.Hammer", 1)
  sortWith(RUN, opts)
  return g1, g2
end
do
  local g1, g2 = staleRun({carriedOnly = true}, 5000)
  expect("6 carriedOnly within 30 s uses the cached counts (the hint is stale: hammer goes to g1)", count(g1, "Base.Hammer") == 1 and count(g2, "Base.Hammer") == 1, worldSig())
  g1, g2 = staleRun({carriedOnly = true}, 31000)
  expect("6 carriedOnly after 30 s recounts (hammer goes to g2, which really holds the tool)", count(g1, "Base.Hammer") == 0 and count(g2, "Base.Hammer") == 2, worldSig())
  g1, g2 = staleRun(nil, 5000)
  expect("6 a no-opts run always recounts, even with a fresh cache (hammer goes to g2)", count(g1, "Base.Hammer") == 0 and count(g2, "Base.Hammer") == 2, worldSig())
end

-- ======================================================================
-- 7. transferVehicle returns what really LEFT the truck (bug hunt r2: with no base storage in range the
--    auto-unload used to report "Unloaded the vehicle into base storage (N items)" for a truck it never touched)
-- ======================================================================
local function truckWith(nItems)
  local trunk = cont("trunk", {cap = 500, ctype = "TruckBed"})
  fillU(trunk, "Load", nItems, "Literature")
  local part = obj({getItemContainer = trunk})
  return obj({getPartCount = 1, getPartByIndex = part}), trunk
end
do
  newWorld()   -- nothing to file into
  local veh, trunk = truckWith(8)
  local got = SA_PATCHED.transferVehicle(P, veh, 6)
  expect("7 no storage in range: transferVehicle returns 0 and the truck keeps its load", got == 0 and #trunk.list == 8, tostring(got) .. " " .. worldSig())
  newWorld(); store("shelf1", 12, 10, "shelves"); veh, trunk = truckWith(8)
  got = SA_PATCHED.transferVehicle(P, veh, 6)
  expect("7 storage in range: returns the 8 items that left the truck", got == 8 and #trunk.list == 0, tostring(got) .. " " .. worldSig())
  newWorld(); store("shelf1", 12, 10, "shelves"); veh, trunk = truckWith(3)
  expect("7 below minItems: skipped", SA_PATCHED.transferVehicle(P, veh, 6) == 0 and #trunk.list == 3)
  newWorld(); store("shelf1", 12, 10, "shelves"); veh, trunk = truckWith(8)
  local keep = trunk.list[1]
  got = SA_PATCHED.transferVehicle(P, veh, 6, {itemFilter = function(it) return it ~= keep end})
  expect("7 itemFilter: the held item stays in the truck, the count says 7", got == 7 and #trunk.list == 1 and trunk.list[1] == keep, tostring(got) .. " " .. worldSig())
  -- 7b (30 Nov 2026) a trailer hitched behind the truck is unloaded too; minItems counts both
  newWorld(); store("shelf1", 12, 10, "shelves")
  local tTrunk = cont("trailer bed", {cap = 500, ctype = "TruckBed"}); fillU(tTrunk, "Load", 6, "Literature")
  local trailer = obj({getPartCount = 1, getPartByIndex = obj({getItemContainer = tTrunk})})
  local cab = cont("cab trunk", {cap = 30, ctype = "TruckBed"}); fillU(cab, "Load", 2, "Literature")
  local tractor = obj({getPartCount = 1, getPartByIndex = obj({getItemContainer = cab}), getVehicleTowing = trailer})
  got = SA_PATCHED.transferVehicle(P, tractor, 6)
  expect("7b truck 2 + trailer 6: both unloaded, the count says 8", got == 8 and #cab.list == 0 and #tTrunk.list == 0, tostring(got) .. " " .. worldSig())
  local hl = SA_PATCHED._hitched(tractor)
  expect("7b the convoy is the truck then its trailer", #hl == 2 and hl[1] == tractor and hl[2] == trailer)
end

-- ======================================================================
-- 8. review fixes (29 Nov 2026)
-- ======================================================================
do
  -- 8a 42.22 getAmmoType() returns an AmmoType object; the round's full type is getItemKey()
  local W = newWorld(); store("ammobox", 12, 10, "crate", {tag = "Ammo"})
  local ammoType = obj({getItemKey = "Base.Bullets9mm"})
  local gun = item("Base.Pistol", {kind = "HandWeapon", equipped = true, extra = {isRanged = true, getAmmoType = ammoType}})
  W.inv:addItem(gun); W.hand = gun
  fill(W.inv, "Base.Bullets9mm", 5); fill(W.inv, "Base.Bullets45", 3)
  sortWith(RUN, {carriedOnly = true})
  expect("8a AmmoType object: loose rounds for the gun in hand stay on him, other rounds are filed",
    count(W.inv, "Base.Bullets9mm") == 5 and count(W.named.ammobox, "Base.Bullets45") == 3 and count(W.named.ammobox, "Base.Bullets9mm") == 0, worldSig())

  -- 8b keys and key rings are never filed
  W = newWorld(); store("shelf1", 12, 10, "shelves")
  local key = item("Base.CarKey", {kind = "Key", cat = "Material"}); W.inv:addItem(key)
  fill(W.inv, "Base.Nails", 2)
  sortWith(RUN, {carriedOnly = true})
  expect("8b a car key stays in the pack while the nails are filed", W.inv:contains(key) and count(W.named.shelf1, "Base.Nails") == 2, worldSig())

  -- 8c the auto-unload is a deposit: the truck's load is filed, the base is not re-tidied or consolidated
  baseWorld()
  local veh, trunk = truckWith(8)
  local got = SA_PATCHED.transferVehicle(P, veh, 6)
  local s2, s3 = WORLD.named.shelf2, WORLD.named.shelf3
  expect("8c auto-unload files the 8 truck items", got == 8 and #trunk.list == 0, tostring(got) .. " " .. worldSig())
  expect("8c auto-unload leaves the stray shelf hammer and the split books alone (no tidy, no consolidate)",
    count(s3, "Base.Hammer") == 1 and count(s3, "Base.Book") == 1 and not hasHalo("CONSOLIDATED"), worldSig())
end

-- 8. gun mags (29 Nov 2026): their own tag, Mags. With no Mags box they go to the ammo box; once a box is
-- tagged Mags they move there and the rounds stay with the ammo.
do
  local function mag() return item("Base.9mmClip", {cat = "Ammo", extra = {getMaxAmmo = 15}}) end
  local function magWorld(withMagsBox)
    local W8 = newWorld()
    local ammo = store("ammobox", 12, 10, "militarycrate", {tag = "Ammo"})
    local shelf = store("shelf", 13, 10, "shelves"); fill(shelf, "Base.Book", 1)
    if withMagsBox then store("magbox", 14, 10, "militarycrate", {tag = "Mags"}) end
    return W8, ammo
  end
  local W8, ammo = magWorld(false)
  W8.inv:addItem(mag()); fill(W8.inv, "Base.Bullets9mm", 2)
  sortWith(RUN)
  expect("8 mags: with no Mags box the carried mag goes to the ammo box with the rounds",
    count(ammo, "Base.9mmClip") == 1 and count(ammo, "Base.Bullets9mm") == 2 and #W8.inv.list == 0, worldSig())
  sortWith(RUN)
  expect("8 mags: sorting again leaves the mag in the ammo box", count(ammo, "Base.9mmClip") == 1, worldSig())
  W8, ammo = magWorld(true)
  ammo:addItem(mag()); fill(ammo, "Base.Bullets9mm", 2)
  sortWith(RUN)
  expect("8 mags: once a box is tagged Mags the mag moves there and the rounds stay",
    count(WORLD.named.magbox, "Base.9mmClip") == 1 and count(ammo, "Base.9mmClip") == 0 and count(ammo, "Base.Bullets9mm") == 2, worldSig())
end

-- 9. solar battery banks are never sorted (29 Nov 2026): Plysken Solar Revolution stamps its bank with
-- AcceptItemFunction.PSR_Batteries, ISA with ISA_Batteries. A plain crate is still sorted.
do
  local function cont(t, af) return obj({getType = t, getAcceptItemFunction = af}) end
  expect("9 PSR battery bank is skipped", EmpireSortConfig.isExcludedContainer(cont("crate", "AcceptItemFunction.PSR_Batteries")) == true)
  expect("9 ISA battery bank is still skipped", EmpireSortConfig.isExcludedContainer(cont("crate", "AcceptItemFunction.ISA_Batteries")) == true)
  expect("9 a plain crate is sorted", EmpireSortConfig.isExcludedContainer(cont("crate", nil)) == false)
end

-- 10. main homes pull (29 Nov 2026, King: "now that i placed all the food storage area with fridge and pressed 3 to
-- sort nothing is going in there"). Food already in a kitchen fridge counted as home, so the new food store got
-- nothing. A fridge marked PRIMARY (main) now pulls its food out of the other fridges while it has room.
do
  local function primary(x, y, ctype)
    mdStore.EmpireStoragePrimary = mdStore.EmpireStoragePrimary or {}
    mdStore.EmpireStoragePrimary[x .. "|" .. y .. "|0|" .. ctype] = true
  end
  local function foodWorld(marks, capA)
    local W = newWorld()
    local kitchen = store("kitchen", 10, 10, "fridge", {tag = "Perishable"})
    fillU(kitchen, "Fresh", 3, "Food")
    local a = store("storeA", 14, 10, "fridge", {cap = capA})
    local b = store("storeB", 16, 10, "fridge")
    store("shelf", 12, 14, "shelves")
    if marks then primary(14, 10, "fridge"); primary(16, 10, "fridge") end
    return W, kitchen, a, b
  end
  local W, kitchen, a, b = foodWorld(false)
  sortWith(RUN)
  expect("10 no main marks: food in the kitchen fridge stays put (old behaviour)", countPre(kitchen, "Fresh") == 3, worldSig())
  W, kitchen, a, b = foodWorld(true)
  sortWith(RUN)
  expect("10 main fridges pull the food out of the kitchen fridge", countPre(kitchen, "Fresh") == 0 and countPre(a, "Fresh") + countPre(b, "Fresh") == 3, worldSig())
  sortWith(RUN)
  expect("10 sorting again moves nothing between the two main fridges", countPre(a, "Fresh") + countPre(b, "Fresh") == 3 and countPre(kitchen, "Fresh") == 0, worldSig())
  W, kitchen, a, b = foodWorld(true, 1)
  WORLD.named.storeB = nil
  mdStore.EmpireStoragePrimary["16|10|0|fridge"] = nil
  sortWith(RUN)
  expect("10 a main fridge with room for one takes one; the rest stay in the kitchen (no churn into other boxes)",
    countPre(a, "Fresh") == 1 and countPre(kitchen, "Fresh") + countPre(b, "Fresh") == 2 and countPre(WORLD.named.shelf, "Fresh") == 0, worldSig())
  W, kitchen, a, b = foodWorld(true)
  fill(W.inv, "Base.Hammer", 1)
  sortWith(RUN)
  expect("10 carrying a hammer: the main fridges still pull the food in, and the hammer is filed", countPre(kitchen, "Fresh") == 0 and count(W.inv, "Base.Hammer") == 0, worldSig())

  -- the "Make this room the food store" button: fridges, freezers and food-tagged shelves nearby become main;
  -- a shelf tagged for tools there and a fridge across the base are left alone; then the sort runs
  local W3 = newWorld()
  local f1 = store("f1", 10, 10, "fridge")
  local z1 = store("z1", 10, 11, "freezer")
  local dry = store("dry", 12, 10, "shelves", {tag = "DryFood"})
  local tools = store("tools", 13, 10, "shelves", {tag = "Tools"})
  local far = store("far", 22, 12, "fridge")
  fillU(far, "Fresh", 2, "Food")
  local saved = EmpireSortAll
  EmpireSortAll = SA_PATCHED
  local got = SA_PATCHED.makeFoodStore(P)
  EmpireSortAll = saved
  local pt = mdStore.EmpireStoragePrimary or {}
  expect("10 food store button: the fridge, the freezer and the dry-food shelf here become main",
    pt["10|10|0|fridge"] == true and pt["10|11|0|freezer"] == true and pt["12|10|0|shelves"] == true and got == 3, worldSig())
  expect("10 food store button: the tools shelf here and the fridge across the base are not marked",
    pt["13|10|0|shelves"] == nil and pt["22|12|0|fridge"] == nil)
  expect("10 food store button: it says what it found and the sort pulls the far fridge's food in",
    hasHalo("Food store: 2 fridges/freezers, 1 food shelves") and countPre(far, "Fresh") == 0 and countPre(f1, "Fresh") == 2, worldSig())
  local W4 = newWorld()
  store("toolsOnly", 12, 10, "shelves", {tag = "Tools"})
  EmpireSortAll = SA_PATCHED
  local none = SA_PATCHED.makeFoodStore(P)
  EmpireSortAll = saved
  expect("10 food store button with no fridge or food shelf here: says so, marks nothing", none == 0 and hasHalo("No fridges or food shelves") and (function() for _ in pairs(mdStore.EmpireStoragePrimary or {}) do return false end return true end)())
end

-- 11. melee weapons (29 Nov 2026, King: "i have this weapon melee place... i know theres a knife or some sword i put
-- somewhere but its not going in there... and also what about fire axes... it should go right?")
do
  local function melee(ft, label, dmg) return item(ft, {cat = label, kind = "HandWeapon", extra = {getMaxDamage = dmg, isRanged = false}}) end
  local W = newWorld()
  local locker = store("locker", 10, 10, "locker", {tag = "Weapon"})
  local toolbox = store("toolbox", 12, 10, "toolbox", {tag = "Tools"})
  local kitchen = store("kitchen", 14, 10, "counter", {tag = "Cooking"})
  local shelf = store("shelf", 16, 10, "shelves")
  shelf:addItem(melee("Base.Katana", "Weapon", 8))
  toolbox:addItem(melee("Base.Axe", "ToolWeapon", 2))
  W.inv:addItem(melee("Base.Machete", "GardeningWeapon", 3))
  W.inv:addItem(melee("Base.Hammer", "ToolWeapon", 1))
  W.inv:addItem(melee("Base.KitchenKnife", "CookingWeapon", 0.7))
  fill(W.inv, "Base.Nails", 2)
  sortWith(RUN)
  expect("11 a fire axe (tool-weapon, damage 2) moves from the toolbox to the weapon locker", count(locker, "Base.Axe") == 1 and count(toolbox, "Base.Axe") == 0, worldSig())
  expect("11 a carried machete (labelled gardening, damage 3) goes to the weapon locker", count(locker, "Base.Machete") == 1, worldSig())
  expect("11 a katana on a shelf is gathered into the locker even while you carry loot", count(locker, "Base.Katana") == 1 and count(shelf, "Base.Katana") == 0, worldSig())
  expect("11 a hammer (damage 1.0) stays a tool, a kitchen knife (0.7) goes with cooking", count(toolbox, "Base.Hammer") == 1 and count(kitchen, "Base.KitchenKnife") == 1, worldSig())
end

-- ======================================================================
-- 12. placed by hand (29 Nov 2026, King: "a lot of specially i placed items when i press 3 also gets sorted... i dont
-- want that"). Vanilla's Place cursor sets IsoWorldInventoryObject:setIgnoreRemoveSandbox(true); a plain drop does not.
do
  local W = newWorld()
  local toolbox = store("toolbox", 10, 10, "crate", {tag = "Tools"})
  local placedHammer = item("Base.Hammer")
  local sqP = sqAt(11, 11, 0)
  sqP.wobjs[#sqP.wobjs + 1] = obj({getItem = placedHammer, isIgnoreRemoveSandbox = true})
  onFloor(sqAt(12, 11, 0), item("Base.Hammer"))
  onFloor(sqAt(12, 12, 0), item("Base.Nails"))
  sortWith(RUN)
  expect("12 a hammer you placed with the Place cursor stays on the floor", floorCount("Base.Hammer") == 1 and sqP.wobjs[1] and sqP.wobjs[1]:getItem() == placedHammer, worldSig())
  expect("12 a hammer you just dropped is still filed", count(toolbox, "Base.Hammer") == 1, worldSig())
  expect("12 dropped nails are still picked up", floorCount("Base.Nails") == 0, worldSig())
end

-- ======================================================================
-- 13. categories (30 Nov 2026, King: "survival isnt a broad cateogiry that should have medicine and building materials").
-- Vanilla's one "Material" label is split by item type: building materials, leather & fabric, smithing & pottery.
-- A box tagged "Materials" before the split still takes all three; a box tagged for one kind is filled first.
do
  local function mat(ft) return item(ft, {cat = "Material"}) end
  local W = newWorld()
  local bld = store("building", 10, 10, "crate", {tag = "Building"})
  local tex = store("textiles", 11, 10, "crate", {tag = "Textiles"})
  local smi = store("smithing", 12, 10, "crate", {tag = "Smithing"})
  local any = store("anymat", 13, 10, "crate", {tag = "Materials"})
  for _, ft in ipairs({ "Base.Nails", "Base.SheetMetal", "Base.SheetRope", "Base.ClayBrick", "Base.Log", "Base.DuctTape",
      "Base.LeatherStrips", "Base.CowHide", "Base.Sheet", "Base.Thread", "Base.FabricRoll_Cotton",
      "Base.IronIngot", "Base.StoneAxeHead", "Base.ClayBrickUnfired", "Base.CopperOre", "Base.SwordBlade_Broken",
      "Base.GunPowder" }) do W.inv:addItem(mat(ft)) end
  W.inv:addItem(item("Base.PaintBlue", {cat = "Paint"}))
  W.inv:addItem(item("Base.Plank", {cat = "MaterialWeapon", kind = "HandWeapon", extra = {getMaxDamage = 0.8, isRanged = false}}))
  sortWith(RUN)
  local function holds(c, list) for _, ft in ipairs(list) do if count(c, ft) ~= 1 then return false end end return true end
  expect("13 building materials go to the Building box: nails, sheet metal, sheet rope, bricks, logs, tape, paint, planks",
    holds(bld, { "Base.Nails", "Base.SheetMetal", "Base.SheetRope", "Base.ClayBrick", "Base.Log", "Base.DuctTape",
      "Base.PaintBlue", "Base.Plank" }) and #bld.list == 8, worldSig())
  expect("13 leather and fabric go to the Textiles box: strips, a hide, a bed sheet, thread, fabric",
    holds(tex, { "Base.LeatherStrips", "Base.CowHide", "Base.Sheet", "Base.Thread", "Base.FabricRoll_Cotton" }) and #tex.list == 5, worldSig())
  expect("13 forge and kiln stock go to the Smithing box: ingot, axe head, unfired brick, ore, broken blade",
    holds(smi, { "Base.IronIngot", "Base.StoneAxeHead", "Base.ClayBrickUnfired", "Base.CopperOre", "Base.SwordBlade_Broken" })
      and #smi.list == 5, worldSig())
  expect("13 the 'Any material' box takes only what fits no kind (gunpowder) while kind boxes have room",
    #any.list == 1 and count(any, "Base.GunPowder") == 1 and #W.inv.list == 0, worldSig())

  -- a base from before the split: one box tagged Materials holding all of it. Nothing leaves it, new loot joins it.
  W = newWorld()
  local old = store("oldmat", 10, 10, "crate", {tag = "Materials"})
  store("tools", 12, 10, "crate", {tag = "Tools"})
  old:addItem(mat("Base.Nails")); old:addItem(mat("Base.Thread")); old:addItem(mat("Base.IronIngot"))
  W.inv:addItem(mat("Base.Screws")); W.inv:addItem(mat("Base.LeatherStrips"))
  sortWith(RUN)
  expect("13 a box tagged Materials before the split keeps nails, thread and ingots and takes new screws and leather",
    #old.list == 5 and count(old, "Base.Nails") == 1 and count(old, "Base.Screws") == 1 and count(old, "Base.LeatherStrips") == 1
      and #W.inv.list == 0, worldSig())
end

-- ======================================================================
-- 14. re-tagging a box (30 Nov 2026, King: "when a container storage i define it after not defining it or wrongly defining
-- it and i press 3 to sort again the old wrong items ilke the containre just doesnt change"). He always carries loot, and
-- the carry scope skipped every move out of a box. A box you tagged now lets go of what its tags do not cover.
do
  local function retagWorld(withHome)
    local W = newWorld()
    local box = store("box", 10, 10, "crate", {tag = "Tools"})     -- was a book shelf, now tagged Tools
    for i = 1, 3 do box:addItem(item("Base.Book" .. i, {cat = "Literature"})) end
    fill(box, "Base.Hammer", 1)
    if withHome then   -- an untagged shelf that already holds a book: the books' home, but no tag pulls them there
      local sh = store("shelf", 12, 10, "shelves"); sh:addItem(item("Base.BookOld", {cat = "Literature"}))
    end
    store("ammobox", 14, 10, "crate", {tag = "Ammo"})
    W.inv:addItem(item("Base.Bullets9mm", {cat = "Ammo"}))           -- carrying loot: the usual way home
    return W
  end
  local W = retagWorld(true)
  sortWith(RUN)
  local box, shelf = W.named.box, W.named.shelf
  expect("14 carrying loot, Numpad 3 still moves the books out of the box now tagged Tools, onto the shelf of books",
    countPre(box, "Book") == 0 and countPre(shelf, "Book") == 4 and count(box, "Base.Hammer") == 1 and #W.inv.list == 0, worldSig())

  W = retagWorld(false)
  sortWith(RUN)
  box = W.named.box
  local named = false
  for _, h in ipairs(W.halos) do if tostring(h):find("don't match their box", 1, true) and tostring(h):find("books", 1, true) then named = true end end
  expect("14 with no box for books they stay (never pushed into another wrong box) and the halo says to tag a box for books",
    countPre(box, "Book") == 3 and count(W.named.ammobox, "Base.Book1") == 0 and named, worldSig())

  -- mutation: without offTag the carry scope skips the move again
  local mut, reps = SRC:gsub("and not mv%.offTag then", "then")
  if reps == 1 then
    local runMut = loadSorter(mut, "EmpireSortAll_Client.mutant14")
    retagWorld(true); sortWith(runMut)
    expect("14 mutation: without offTag the books stay in the Tools box (the bug King saw)", countPre(WORLD.named.box, "Book") == 3, worldSig())
  else realPrint("SKIP 14 mutation (offTag gate not found in SRC)") end
end

-- ======================================================================
-- 15. "Reorganize the whole base" (30 Nov 2026, King: "in the menu we could have a big sort like reorganize everything
-- and same itesm together... beacuse right now lets say just pressing 3 doesnt put all the same itesm together").
-- Numpad 3 only merges a kind into the box that already holds most of it, so two full shelves of mixed copies never
-- change. Reorganize plans the whole base and moves things out of the way, so each kind ends up in one box.
do
  local REORG = SA_PATCHED.reorganize
  local function lit(ft) return item(ft, {cat = "Literature"}) end
  local function swapWorld(spare)
    local W = newWorld()
    local a = store("shelfA", 10, 10, "shelves", {cap = 6})
    local b = store("shelfB", 12, 10, "shelves", {cap = 6})
    for _ = 1, 3 do a:addItem(lit("Base.Book")); b:addItem(lit("Base.Book")) end
    fill(a, "Base.Nails", 3); fill(b, "Base.Nails", 3)
    if spare then store("shelfC", 14, 10, "shelves", {cap = 6}) end
    return W
  end
  -- Numpad 3 first: both shelves are full, so nothing merges (King's complaint)
  local W = swapWorld(true)
  sortWith(RUN)
  expect("15 Numpad 3 leaves books and nails split over two full shelves (why King asked)",
    count(W.named.shelfA, "Base.Book") == 3 and count(W.named.shelfB, "Base.Book") == 3, worldSig())

  W = swapWorld(true)
  local job = REORG(P, {now = true})
  local a, b, c = W.named.shelfA, W.named.shelfB, W.named.shelfC
  local function oneBox(ft) local n = 0; for _, x in ipairs({a, b, c}) do if count(x, ft) > 0 then n = n + 1 end end return n end
  expect("15 reorganize puts all 6 books in one box and all 6 nails in one box, though both shelves were full",
    oneBox("Base.Book") == 1 and oneBox("Base.Nails") == 1 and #a.list + #b.list + #c.list == 12, worldSig())
  expect("15 two full shelves swapping kinds get there by setting one copy down on the free shelf (no deadlock)",
    job and job.parked >= 1 and job.stuck == 0 and #c.list == 0, worldSig())
  expect("15 it says what it did", hasHalo("Reorganizing the base: 6 items to move") and hasHalo("Base reorganized: 6 items moved, 2 of 2 kinds in one box each"),
    table.concat(W.halos, " | "))
  W.halos = {}
  job = REORG(P, {now = true})
  expect("15 a second reorganize moves nothing and says the base is in order",
    job and #job.plan.moves == 0 and hasHalo("Base already in order"), table.concat(W.halos, " | "))

  -- no free room anywhere: nothing is lost, the waiting copies stay where they were and it says so
  W = swapWorld(false)
  job = REORG(P, {now = true})
  a, b = W.named.shelfA, W.named.shelfB
  expect("15 with no free shelf to set a copy down, nothing moves or is lost and the halo says the boxes are full",
    #a.list == 6 and #b.list == 6 and job.stuck == 6 and hasHalo("6 items stayed put: their boxes are full"), table.concat(W.halos, " | "))

  -- mutation: without parking the swap deadlocks even with a free shelf
  local mut, reps = SRC:gsub("if not reorgPark%(job%) then return true end", "return true")
  if reps == 1 then
    loadSorter(mut, "EmpireSortAll_Client.mutant15")
    local mREORG = EmpireSortAll.reorganize
    swapWorld(true); local mj = mREORG(P, {now = true})
    expect("15 mutation: without setting a copy down the two full shelves stay mixed", mj and mj.stuck == 6 and mj.moved == 0, worldSig())
  else realPrint("SKIP 15 mutation (parking line not found in SRC)") end

  -- 1 Dec 2026 (King: "the reorganize whole base should literally put the same items together as much as possible
  -- right? but i swear its not doing that right now"). His console: 1,641 then 1,801 items stuck after the 40-pass cap.
  -- 60 pairs of full shelves swapping kinds, one free shelf: every pair needs a copy set down; all of it lands.
  W = newWorld()
  local pairsA, pairsB = {}, {}
  for i = 1, 60 do
    local gx, gy = 2 + (i - 1) % 15, 2 + math.floor((i - 1) / 15) * 2   -- a 15 x 8 block of shelves around you
    pairsA[i] = store("pA" .. i, gx, gy, "shelves", {cap = 2})
    pairsB[i] = store("pB" .. i, gx, gy + 1, "shelves", {cap = 2})
    pairsA[i]:addItem(item("Base.PBook" .. i, {cat = "Literature"})); pairsA[i]:addItem(item("Base.PNail" .. i, {cat = "Material"}))
    pairsB[i]:addItem(item("Base.PBook" .. i, {cat = "Literature"})); pairsB[i]:addItem(item("Base.PNail" .. i, {cat = "Material"}))
  end
  local free = store("free", 18, 14, "shelves", {cap = 2})
  job = REORG(P, {now = true})
  local together = 0
  for i = 1, 60 do
    local a2, b2 = pairsA[i], pairsB[i]
    if (count(a2, "Base.PBook" .. i) == 2 or count(b2, "Base.PBook" .. i) == 2) and (count(a2, "Base.PNail" .. i) == 2 or count(b2, "Base.PNail" .. i) == 2) then together = together + 1 end
  end
  expect("15b 60 swapping pairs (far past the old 40 passes): every kind ends in one box, nothing stuck, the free shelf empty again",
    together == 60 and job.stuck == 0 and #free.list == 0 and job.parked >= 60, "together=" .. together .. " stuck=" .. tostring(job.stuck) .. " parked=" .. tostring(job.parked))
  expect("15b the halo counts what really landed", hasHalo("120 of 120 kinds in one box each"), table.concat(W.halos, " | "))

  -- a bottle with liquid in it weighs 2 in the box (getUnequippedWeight) but 1 by getActualWeight: the plan uses the
  -- game's weight, so 3 bottles (6) do not go to the 5-cap shelf holding 2 of them; they go whole to the big shelf
  W = newWorld()
  local small = store("small", 10, 10, "shelves", {cap = 5})
  local big = store("big", 12, 10, "shelves", {cap = 10})
  local function bottle() return item("Base.BleachBottle", {cat = "Literature", extra = {getUnequippedWeight = 2}}) end
  small:addItem(bottle()); small:addItem(bottle()); big:addItem(bottle())
  job = REORG(P, {now = true})
  expect("15b liquid counted: all 3 bottles in the big shelf, nothing stuck, no box over its cap",
    count(big, "Base.BleachBottle") == 3 and #small.list == 0 and job.stuck == 0 and weightOf(small) <= 5 and weightOf(big) <= 10, worldSig())
  local mutW, repsW = SRC:gsub("pcall%(function%(%) w = it:getUnequippedWeight%(%) end%)", "")
  if repsW == 1 then
    loadSorter(mutW, "EmpireSortAll_Client.mutantW")
    W = newWorld()
    small = store("small", 10, 10, "shelves", {cap = 5}); big = store("big", 12, 10, "shelves", {cap = 10})
    small:addItem(bottle()); small:addItem(bottle()); big:addItem(bottle())
    local mj = EmpireSortAll.reorganize(P, {now = true})
    expect("15b mutation: by getActualWeight the bottle waits forever for the small shelf", mj and mj.stuck == 1 and count(big, "Base.BleachBottle") == 1, worldSig())
  else realPrint("SKIP 15b weight mutation (line not found)") end

  -- the rules Numpad 3 keeps: tagged homes first (even over the shelf holding most), tags refuse other kinds,
  -- favourites and rotten food stay, a kind with no tagged home when every box is tagged stays put
  W = newWorld()
  local tb = store("toolbox", 10, 10, "crate", {tag = "Tools"})
  local sh = store("shelf", 12, 10, "shelves")
  fill(tb, "Base.Hammer", 1); fill(sh, "Base.Hammer", 2)
  fill(tb, "Base.Book", 2, {cat = "Literature"})
  local fav = fill(sh, "Base.Screws", 1, {fav = true})[1]
  fill(sh, "Base.Apple", 1, {rotten = true})
  fill(sh, "Base.Book", 1, {cat = "Literature"})
  job = REORG(P, {now = true})
  expect("15 hammers go to the Tools-tagged box though the shelf held more of them; books leave the toolbox",
    count(tb, "Base.Hammer") == 3 and count(sh, "Base.Hammer") == 0 and count(tb, "Base.Book") == 0 and count(sh, "Base.Book") == 3, worldSig())
  expect("15 a favourite and a rotten apple are never moved", sh:contains(fav) and count(sh, "Base.Apple") == 1, worldSig())

  W = newWorld()
  local t1 = store("tools", 10, 10, "crate", {tag = "Tools"})
  local t2 = store("ammo", 12, 10, "crate", {tag = "Ammo"})
  fill(t1, "Base.Book", 2, {cat = "Literature"}); fill(t2, "Base.Book", 1, {cat = "Literature"})
  job = REORG(P, {now = true})
  expect("15 every box tagged and none for books: the books stay where they are and the halo says to tag a box",
    count(t1, "Base.Book") == 2 and count(t2, "Base.Book") == 1 and job.plan.homeless == 3 and hasHalo("no box is tagged for them"),
    table.concat(W.halos, " | "))

  -- cold boxes: fresh food goes to the fridge even when a shelf held more of it; a hammer in the fridge leaves it;
  -- when the fridge is full the freezer takes the overflow before any shelf (Numpad 3's cold fallback)
  W = newWorld()
  local fridge = store("fridge", 10, 10, "fridge", {cap = 3})
  local freezer = store("freezer", 12, 10, "freezer", {cap = 10})
  local shelf = store("shelf", 14, 10, "shelves")
  fill(fridge, "Base.Apple", 1); fill(fridge, "Base.Hammer", 1); fill(shelf, "Base.Apple", 2)
  fill(shelf, "Base.Cheese", 2, {cat = "Food"})
  job = REORG(P, {now = true})
  expect("15 apples go to the fridge from the shelf, the hammer leaves the fridge, cheese overflows to the freezer not the shelf",
    count(fridge, "Base.Apple") == 3 and count(shelf, "Base.Hammer") == 1 and count(freezer, "Base.Cheese") == 2
      and count(shelf, "Base.Apple") == 0, worldSig())

  -- the real button runs in slices of 200 moves a tick; a second press while it runs is refused
  W = newWorld()
  local big1 = store("big1", 10, 10, "shelves", {cap = 2000})
  local big2 = store("big2", 12, 10, "shelves", {cap = 2000})
  fill(big1, "Base.Nails", 300); fill(big2, "Base.Nails", 450)
  local ticks = {}
  Events.OnTick.Add = function(f) ticks[#ticks + 1] = f end
  Events.OnTick.Remove = function(f) for i, g in ipairs(ticks) do if g == f then table.remove(ticks, i) end end end
  job = REORG(P)
  local busy = REORG(P)
  local nTicks = 0
  while #ticks > 0 and nTicks < 20 do ticks[1](); nTicks = nTicks + 1 end
  expect("15 the button works in slices: 300 moves over 2 ticks, a second press meanwhile is refused",
    job and busy == nil and hasHalo("Still reorganizing") and nTicks == 2 and count(big2, "Base.Nails") == 750 and #big1.list == 0,
    "ticks=" .. nTicks .. " " .. worldSig())
  Events.OnTick.Add = function() end

  -- too many of one kind for any one box: fill the box already holding it first, then the next, nothing over cap
  W = newWorld()
  local s1 = store("s1", 10, 10, "shelves", {cap = 4})
  local s2 = store("s2", 12, 10, "shelves", {cap = 4})
  local s3 = store("s3", 14, 10, "shelves", {cap = 4})
  fill(s2, "Base.Nails", 3); fill(s3, "Base.Nails", 2); fill(s1, "Base.Book", 1, {cat = "Literature"}); fill(s3, "Base.Book", 1, {cat = "Literature"})
  job = REORG(P, {now = true})
  expect("15 a kind too big for one box fills the box that held most first, then the next; no box over its cap",
    count(s2, "Base.Nails") == 4 and count(s2, "Base.Nails") + count(s1, "Base.Nails") + count(s3, "Base.Nails") == 5
      and weightOf(s1) <= 4 and weightOf(s2) <= 4 and weightOf(s3) <= 4
      and (count(s1, "Base.Book") == 2 or count(s3, "Base.Book") == 2), worldSig())
end

-- 16. narrow tags first (1 Dec 2026, King: "more specific niched defined storage should be prioritized over more
-- general... so if we have ammo defined all ammo should first go into that ammo storatge thent he weapon general
-- storage"). An Ammo box fills before an All weapons box, in Numpad 3 (deposit, pull up, consolidate) and Reorganize.
do
  local ALLW = "Gun,Weapon,Ammo,Mags,AmmoVehicle,GunParts,Explosives,Armor"
  local function primary(x, y, ctype)
    mdStore.EmpireStoragePrimary = mdStore.EmpireStoragePrimary or {}
    mdStore.EmpireStoragePrimary[x .. "|" .. y .. "|0|" .. ctype] = true
  end
  -- the All weapons box is nearer, emptier and (optionally) marked main; the Ammo box is the narrow home
  local function armoury(ammoCap, mainArmoury)
    local W = newWorld()
    local wpn = store("weapons", 10, 10, "militarycrate", {tag = ALLW, cap = 50})
    local amm = store("ammo", 14, 10, "crate", {tag = "Ammo", cap = ammoCap or 50})
    local shelf = store("shelf", 12, 14, "shelves", {cap = 50})
    if mainArmoury then primary(10, 10, "militarycrate") end
    return W, wpn, amm, shelf
  end
  local R9, R45 = "Base.Bullets9mm", "Base.Bullets45"

  local function depositCase(run)
    local W, wpn, amm = armoury(50, true)
    fill(W.inv, R9, 5)
    run(P)
    return count(amm, R9) == 5 and count(wpn, R9) == 0
  end
  expect("16 carried rounds go into the Ammo box, not the All weapons box (even one marked main)", depositCase(RUN), worldSig())

  local W, wpn, amm, shelf = armoury(3)
  fill(W.inv, R9, 5)
  sortWith(RUN)
  expect("16 Ammo box full: 3 rounds in it, the other 2 in the All weapons box, none on the plain shelf",
    count(amm, R9) == 3 and count(wpn, R9) == 2 and count(shelf, R9) == 0, worldSig())

  local function pullCase(run)
    local W2, wpn2, amm2 = armoury(50, true)
    fill(wpn2, R9, 4); fill(wpn2, R45, 2)
    run(P)
    return count(amm2, R9) == 4 and count(amm2, R45) == 2 and #wpn2.list == 0, amm2, wpn2
  end
  local ok, amm2, wpn2 = pullCase(RUN)
  expect("16 rounds already in the All weapons box (marked main) move up to the Ammo box", ok, worldSig())
  sortWith(RUN)
  expect("16 pressing again moves nothing back", count(amm2, R9) == 4 and count(amm2, R45) == 2 and #wpn2.list == 0, worldSig())

  W, wpn, amm, shelf = armoury(2)
  fill(wpn, R9, 5)
  sortWith(RUN)
  local a1, w1 = count(amm, R9), count(wpn, R9)
  sortWith(RUN)
  expect("16 Ammo box with room for 2: 2 move up, 3 stay with the weapons, none to the shelf, and a second press keeps it",
    a1 == 2 and w1 == 3 and count(amm, R9) == 2 and count(wpn, R9) == 3 and count(shelf, R9) == 0, worldSig())

  -- untagged homes keep their old order: a main fridge still pulls food out of a food-tagged shelf
  local W5 = newWorld()
  local pantry = store("pantry", 10, 10, "shelves", {tag = "Perishable,DryFood"})
  local fr = store("fr", 14, 10, "fridge")
  primary(14, 10, "fridge")
  fillU(pantry, "Fresh", 2, "Food")
  sortWith(RUN)
  expect("16 a main fridge still pulls fresh food off a food shelf", countPre(fr, "Fresh") == 2 and countPre(pantry, "Fresh") == 0, worldSig())

  -- Reorganize: rounds spread over the All weapons box and a shelf all end in the Ammo box; a kind too big for the
  -- Ammo box goes whole to the All weapons box (one box per kind still wins), the smaller kind fills the Ammo box
  local function reorgCase(reorg)
    local W6, wpn6, amm6, shelf6 = armoury(3, true)
    fill(wpn6, R45, 3); fill(shelf6, R45, 2)        -- 5 x .45: too big for the 3-cap Ammo box
    fill(wpn6, R9, 1); fill(shelf6, R9, 1)          -- 2 x 9mm
    reorg(P, {now = true})
    return count(wpn6, R45) == 5 and count(amm6, R9) == 2 and #shelf6.list == 0
  end
  expect("16 reorganize: the 9mm goes to the Ammo box, the .45 too big for it goes whole to the All weapons box",
    reorgCase(SA_PATCHED.reorganize), worldSig())
  local function reorgSmall(reorg)
    local W7, wpn7, amm7, shelf7 = armoury(50, true)
    fill(wpn7, R9, 4); fill(shelf7, R9, 1)
    reorg(P, {now = true})
    return count(amm7, R9) == 5
  end
  expect("16 reorganize: rounds held mostly by the All weapons box (marked main) still end in the Ammo box",
    reorgSmall(SA_PATCHED.reorganize), worldSig())

  -- mutations: each half of the rule matters
  local function mutant(pat, rep, name)
    local m, k = SRC:gsub(pat, rep)
    if k < 1 then realPrint("SKIP 16 mutation " .. name .. " (pattern not found)"); return nil end
    loadSorter(m, "EmpireSortAll_Client.mutant16" .. name)
    return EmpireSortAll
  end
  local M = mutant("narrowFirst%(cat, primaryFirst", "(primaryFirst", "deposit")
  if M then expect("16 mutation: without narrowFirst carried rounds go to the main All weapons box", not depositCase(M.run), worldSig()) end
  M = mutant("better = hr < sr or %(hr == sr and hp and not sp%)", "better = hp and not sp", "pull")
  if M then expect("16 mutation: without the narrower-home pull rounds stay in the All weapons box", not pullCase(M.run), worldSig()) end
  M = mutant("if r then class, sub = 2, %-2 %* r %+ %(pri and 1 or 0%)", "if r then class, sub = 2, (pri and 1 or 0)", "anchor")
  if M then
    local W8, wpn8, amm8 = armoury(2, true)
    fill(wpn8, R9, 5)
    M.run(P)
    expect("16 mutation: with the old anchor, consolidate pulls the rounds back out of the Ammo box", count(amm8, R9) == 0 and count(wpn8, R9) == 5, worldSig())
  end
  M = mutant("reorgSort%(ranks, function%(a, b%) return a < b end%)", "reorgSort(ranks, function(a, b) return a > b end)", "reorg")
  if M then expect("16 mutation: widest tier first, reorganize leaves the rounds in the All weapons box", not reorgSmall(M.reorganize), worldSig()) end
end

-- 17. pack ammo (1 Dec 2026, King: "im getting so much ammo especially in boxes but we need to package them into
-- cartons and then package them into carton then crates... could we have a auto button that does that?").
-- Marz: 20 rounds of 5.56 or 7.62x51 a box, 12 boxes a carton, 4 cartons a crate. 40 loose rounds kept per calibre (what the trip restock reads).
do
  local WT = { ["MarzGuns.556x45_Box"] = 0.153, ["MarzGuns.556x45_Carton"] = 1.469, ["MarzGuns.556x45_Crate"] = 4.701,
               ["MarzGuns.762x51_Box"] = 0.297, ["MarzGuns.762x51_Carton"] = 2.851, ["MarzGuns.762x51_Crate"] = 9.123 }
  local unknown = {}
  local savedSM, savedII = getScriptManager, instanceItem
  getScriptManager = function() return { FindItem = function(_, ft) if unknown[ft] then return nil end return {} end } end
  instanceItem = function(ft) return item(ft, {cat = "Ammo", w = WT[ft] or 0.1}) end
  local R556, R762 = "SWMG.556x45_Bullet", "SWMG.762x51_Bullet"
  local B556, B762, C762, K762 = "MarzGuns.556x45_Box", "MarzGuns.762x51_Box", "MarzGuns.762x51_Carton", "MarzGuns.762x51_Crate"
  local function rnd(ft) return {cat = "Ammo", w = 0} end
  -- rounds-equivalent of a container list, to prove nothing is lost or gained
  local function roundsIn(cs)
    local s = 0
    for _, c in ipairs(cs) do
      s = s + count(c, R556) + 20 * count(c, B556) + 240 * count(c, "MarzGuns.556x45_Carton")
        + count(c, R762) + 20 * count(c, B762) + 240 * count(c, C762) + 960 * count(c, K762)
    end
    return s
  end
  local function armouryAmmo(ammoCap)
    local W = newWorld()
    local amm = store("ammo", 14, 10, "crate", {tag = "Ammo", cap = ammoCap or 200})
    local shelf = store("shelf", 12, 14, "shelves", {cap = 200})
    fill(amm, R556, 260, rnd()); fill(shelf, R556, 40, rnd())
    fill(amm, B762, 30, {cat = "Ammo", w = WT[B762]}); fill(shelf, B762, 6, {cat = "Ammo", w = WT[B762]})
    return W, amm, shelf
  end
  local PACK = SA_PATCHED.packAmmo
  local W, amm, shelf = armouryAmmo()
  local before = roundsIn({amm, shelf})
  local r = PACK(P)
  expect("17 300 loose 5.56 (260 + 40 on a shelf): 40 kept loose in the Ammo box, 260 packed into 13 boxes there (12 of them into a carton), the shelf's 40 used first",
    count(amm, R556) == 40 and count(shelf, R556) == 0 and count(amm, B556) == 1 and count(amm, "MarzGuns.556x45_Carton") == 1, worldSig())
  expect("17 36 boxes of 7.62x51 become 3 cartons in the Ammo box, no boxes left, no crate (3 is short of 4)",
    count(amm, C762) == 3 and count(amm, B762) + count(shelf, B762) == 0 and count(amm, K762) == 0, worldSig())
  expect("17 not one round lost or gained", roundsIn({amm, shelf}) == before, before .. " vs " .. roundsIn({amm, shelf}))
  expect("17 it says what it made", r and r.made.box == 13 and r.made.carton == 4 and hasHalo("Ammo packed: 13 boxes, 4 cartons (40 loose rounds kept per calibre)"),
    table.concat(W.halos, " | "))
  expect("17 it says it per calibre: 5.56 300 rounds -> 13 boxes, 40 loose",
    hasHalo("556x45 300 rounds -> 1 carton, 1 box, 40 loose") and hasHalo("762x51 720 rounds -> 3 cartons, 0 loose"), table.concat(W.halos, " | "))
  W.halos = {}
  r = PACK(P)
  expect("17 a second press packs nothing and says so", r and r.total == 0 and hasHalo("Ammo already packed"), table.concat(W.halos, " | "))

  -- split stock: 15 loose rounds in each of 10 containers (150 in all, never 20 in one place) still make boxes
  W = newWorld()
  local sp = {}
  for k = 1, 10 do sp[k] = store("s" .. k, 10 + k, 10, "shelves", {cap = 200}); fill(sp[k], R762, 15, rnd()) end
  local sb = roundsIn(sp)
  r = PACK(P)
  local nb, nl = 0, 0
  for k = 1, 10 do nb = nb + count(sp[k], B762); nl = nl + count(sp[k], R762) end
  expect("17 15 loose in each of 10 shelves (150): 5 boxes made ((150 - 40) / 20), 50 stay loose (40 kept + 10 left over)",
    nb == 5 and nl == 50 and roundsIn(sp) == sb, nb .. " boxes, " .. nl .. " loose")

  -- partial cartons spread out: 7 boxes here, 5 there, 3 on a third shelf = 15 boxes -> 1 carton + 3 boxes
  W = newWorld()
  local p1, p2, p3 = store("p1", 10, 10, "shelves", {cap = 200}), store("p2", 12, 10, "shelves", {cap = 200}), store("p3", 14, 10, "shelves", {cap = 200})
  fill(p1, B556, 7, {cat = "Ammo", w = WT[B556]}); fill(p2, B556, 5, {cat = "Ammo", w = WT[B556]}); fill(p3, B556, 3, {cat = "Ammo", w = WT[B556]})
  PACK(P)
  local K556, C556 = "MarzGuns.556x45_Crate", "MarzGuns.556x45_Carton"
  expect("17 boxes spread 7 + 5 + 3 across three shelves make 1 carton and leave 3 boxes",
    count(p1, C556) + count(p2, C556) + count(p3, C556) == 1 and count(p1, B556) + count(p2, B556) + count(p3, B556) == 3, worldSig())

  -- everything at once across a base: loose + boxes + cartons sum into crates, cartons, boxes, the remainder stays loose
  W = newWorld()
  local g1, g2 = store("g1", 10, 10, "shelves", {cap = 400}), store("g2", 12, 10, "shelves", {cap = 400})
  fill(g1, R556, 100, rnd()); fill(g2, R556, 70, rnd())                       -- 170 loose
  fill(g1, B556, 30, {cat = "Ammo", w = WT[B556]}); fill(g2, B556, 20, {cat = "Ammo", w = WT[B556]})   -- 50 boxes
  fill(g2, C556, 5, {cat = "Ammo", w = WT[C556]})                              -- 5 cartons
  local function allRounds(cs)
    local t = 0
    for _, c in ipairs(cs) do t = t + count(c, R556) + 20 * count(c, B556) + 240 * count(c, C556) + 960 * count(c, K556) end
    return t
  end
  local gb = allRounds({g1, g2})
  W.halos = {}
  PACK(P)
  -- 170 loose: 130 packed = 6 boxes (10 left over) + 40 kept loose => loose 50; boxes 56 -> 4 cartons + 8 boxes; cartons 9 -> 2 crates + 1
  expect("17 whole-base sum: 170 loose + 50 boxes + 5 cartons end as 2 crates, 1 carton, 8 boxes, 50 loose, no round lost",
    count(g1, K556) + count(g2, K556) == 2 and count(g1, C556) + count(g2, C556) == 1
      and count(g1, B556) + count(g2, B556) == 8 and count(g1, R556) + count(g2, R556) == 50 and allRounds({g1, g2}) == gb,
    worldSig())
  expect("17 it reports the calibre in one line", hasHalo("556x45 2,370 rounds -> 2 crates, 1 carton, 8 boxes, 50 loose"), table.concat(W.halos, " | "))

  -- the box that held the stock is full: the new packs go to any other base box with room (1 Dec: noRoom=12)
  W = newWorld()
  local full = store("full", 10, 10, "shelves", {cap = 5})     -- room for one 2.85 carton once its boxes are out, not three
  local spare = store("spare", 14, 10, "shelves", {cap = 200})
  fill(full, B762, 36, {cat = "Ammo", w = 0.1})
  W.halos = {}
  r = PACK(P)
  expect("17 a full shelf does not strand the calibre: the cartons land in a box with room, none left as boxes",
    r.noRoom == 0 and count(full, B762) + count(spare, B762) == 0 and count(full, C762) + count(spare, C762) == 3, worldSig())

  -- ammo sitting in a placed ammo can is part of the base's stock too
  W = newWorld()
  local can0 = placedCan(16, 10, 100)
  fill(can0, R762, 300, rnd())
  PACK(P)
  expect("17 rounds in a placed ammo can are packed too: 300 loose 7.62x51 -> 1 carton, 1 box, 40 loose", count(can0, C762) == 1 and count(can0, B762) == 1 and count(can0, R762) == 40, worldSig())

  -- 48 boxes go all the way: 4 cartons, then 1 crate
  W = newWorld()
  local a2 = store("ammo", 14, 10, "crate", {tag = "Ammo", cap = 200})
  fill(a2, B762, 48, {cat = "Ammo", w = WT[B762]})
  PACK(P)
  expect("17 48 boxes of 7.62x51 end as 1 crate (via 4 cartons)", count(a2, K762) == 1 and #a2.list == 1, worldSig())

  -- favourites and what you carry stay as they are
  W = newWorld()
  local a3 = store("ammo", 14, 10, "crate", {tag = "Ammo", cap = 200})
  fill(a3, B762, 11, {cat = "Ammo", w = WT[B762]})
  fill(a3, B762, 1, {cat = "Ammo", w = WT[B762], fav = true})
  fill(W.inv, R556, 300, rnd())
  PACK(P)
  expect("17 a favourite box is never packed, so 11 plain boxes stay boxes", count(a3, B762) == 12 and count(a3, C762) == 0, worldSig())
  expect("17 rounds you carry are left alone", count(W.inv, R556) == 300, worldSig())

  -- no room for the new box anywhere it came from: every round goes back, nothing lost, red line
  W = newWorld()
  local tight = store("ammo", 14, 10, "crate", {tag = "Ammo", cap = 0.1})
  fill(tight, R556, 260, rnd())
  W.halos = {}
  r = PACK(P)
  expect("17 no room for a box: all 260 rounds still there, none packed, the halo says the boxes are full",
    count(tight, R556) == 260 and count(tight, B556) == 0 and r.noRoom == 1 and hasHalo("Some ammo not packed"), table.concat(W.halos, " | "))

  -- the game does not know the box type (Marz missing): nothing happens
  W = newWorld()
  local a4 = store("ammo", 14, 10, "crate", {tag = "Ammo", cap = 200})
  fill(a4, R556, 260, rnd())
  unknown[B556] = true
  PACK(P)
  unknown[B556] = nil
  expect("17 a box type the game does not know is skipped", count(a4, R556) == 260 and count(a4, B556) == 0, worldSig())

  -- mutations: each half of the fix matters
  local m, k = SRC:gsub("local PACK_RESERVE_ROUNDS = 40", "local PACK_RESERVE_ROUNDS = 0")
  if k == 1 then
    loadSorter(m, "EmpireSortAll_Client.mutant17")
    local MP = EmpireSortAll.packAmmo
    W, amm, shelf = armouryAmmo()
    MP(P)
    expect("17 mutation: with no reserve all 300 loose 5.56 are packed and none stay loose (why the reserve exists)",
      count(amm, R556) == 0 and count(amm, B556) == 3 and count(amm, "MarzGuns.556x45_Carton") == 1, worldSig())
  else realPrint("SKIP 17 mutation (reserve line not found)") end
  m, k = SRC:gsub("for _, group in ipairs%({ holders, othersAmmo, others }%)", "for _, group in ipairs({ holders })")
  if k == 1 then
    loadSorter(m, "EmpireSortAll_Client.mutant17b")
    local MP = EmpireSortAll.packAmmo
    W = newWorld()
    local f2 = store("full", 10, 10, "shelves", {cap = 5})
    local s2 = store("spare", 14, 10, "shelves", {cap = 200})
    fill(f2, B762, 36, {cat = "Ammo", w = 0.1})
    local r2 = MP(P)
    expect("17 mutation: only trying the box the stock came from, the full shelf strands the cartons (noRoom, boxes left)",
      r2.noRoom == 1 and count(f2, B762) > 0 and count(s2, C762) == 0, worldSig())
  else realPrint("SKIP 17 mutation b (order line not found)") end
  m, k = SRC:gsub("if not %(isComposter%(st.ctype%) or %(st.tag and st.tag.Compost%)", "if not (st.placedAmmo or isComposter(st.ctype) or (st.tag and st.tag.Compost)")
  if k == 1 then
    loadSorter(m, "EmpireSortAll_Client.mutant17c")
    local MP = EmpireSortAll.packAmmo
    W = newWorld()
    local can1 = placedCan(16, 10, 100)
    fill(can1, R762, 300, rnd())
    MP(P)
    expect("17 mutation: skipping placed ammo cans leaves their 300 loose rounds unpacked", count(can1, R762) == 300, worldSig())
  else realPrint("SKIP 17 mutation c (scan line not found)") end
  getScriptManager, instanceItem = savedSM, savedII
end

realPrint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then os.exit(1) end
