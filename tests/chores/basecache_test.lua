-- Mock test for 31_BaseCache.lua (29 Nov 2026): what the base index counts, when it rebuilds, which transfers mark it stale.
-- 1 Dec 2026: rebuilds run a slice per tick in the background (sections 3-5 tick them to the end); sections 6-12 cover
-- the slices, the swap, the OnTick handler, rebuilds in one go, and sweeps that must be thrown away; 13-15 the review
-- fixes (excluded boxes not known, drops that cost their own types, a sweep the player walked out of); 16 a load.
-- Engine calls mocked with the shapes vanilla uses: IsoObject:getContainerCount/getContainerByIndex (ISMoveableSpriteProps),
-- ISInventoryTransferAction self.srcContainer / self.destContainer (client/TimedActions/ISInventoryTransferAction.lua),
-- Events.X.Add / Remove (zombie.Lua.Event: Remove takes the same closure out of the list).
-- Run: node tests/chores/runner.js EmpireQoL/42/media/lua/client/31_BaseCache.lua tests/chores/basecache_test.lua
local handlers = {}
Events = setmetatable({}, {__index = function(t, name)
  local e = {Add = function(f) handlers[name] = handlers[name] or {}; table.insert(handlers[name], f) end,
             Remove = function(f) local l = handlers[name] or {}; for i = #l, 1, -1 do if l[i] == f then table.remove(l, i) end end end}
  rawset(t, name, e); return e end})
local function fire(name, ...) local l = {}; for i, h in ipairs(handlers[name] or {}) do l[i] = h end; for _, h in ipairs(l) do h(...) end end
local function tickers() return #(handlers.OnTick or {}) end
local NOW, STEP = 100000, 0   -- STEP: ms the clock moves on every read (0 = a clock too coarse to see a slice)
function getTimestampMs() NOW = NOW + STEP; return NOW end
HaloTextHelper = {addTextWithArrow = function() end, getColorWhite = function() end, getColorGreen = function() end}
function instanceof(o, cls) return type(o) == "table" and o.kind == cls end
local lines = {}
local realprint = print
function print(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end; lines[#lines + 1] = table.concat(t, " ") end

local P = {kind = "IsoGameCharacter", x = 10, y = 10, z = 0, dead = false}
function P:getCurrentSquare() return {getX = function() return P.x end, getY = function() return P.y end, getZ = function() return P.z end} end
function P:getSquare() return self:getCurrentSquare() end
function P:isDead() return self.dead end
function getSpecificPlayer() return P end

local BASE = {name = "Main", x1 = 0, x2 = 20, y1 = 0, y2 = 20, zmin = 0, zmax = 0}
local curBase = BASE
local inBase = true
EmpireBases = {
  FLOOR_SPREAD = 2, BASEMENT_REACH = 6,
  activeBase = function() return inBase and curBase or nil end,
  -- the sorter's sweep box: the painted base, 6 floors down, 2 up
  scanBounds = function() if not inBase then return nil end return curBase.x1, curBase.x2, curBase.y1, curBase.y2, -6, 2, curBase end,
}

-- world
local squares, gridCalls = {}, 0
local function key(x, y, z) return x .. "," .. y .. "," .. z end
local function sq(x, y, z)
  local k = key(x, y, z)
  if not squares[k] then
    local s = {x = x, y = y, z = z, objs = {}}
    function s:getX() return self.x end function s:getY() return self.y end function s:getZ() return self.z end
    function s:getObjects() local o = self.objs; return {size = function() return #o end, get = function(_, i) return o[i + 1] end} end
    squares[k] = s
  end
  return squares[k]
end
function getCell() return {getGridSquare = function(_, x, y, z) gridCalls = gridCalls + 1; return squares[key(x, y, z)] end} end

local function item(ft) return {getFullType = function() return ft end, getType = function() return ft end} end
local function container(name, parent)
  local c = {name = name, list = {}, parent = parent}
  function c:getItems() local l = self.list; return {size = function() return #l end, get = function(_, i) return l[i + 1] end} end
  function c:getParent() return self.parent end
  function c:add(ft, n) for _ = 1, n or 1 do self.list[#self.list + 1] = item(ft) end return self end
  return c
end
-- a world object holding one or more containers (a fridge: fridge + freezer)
local function object(x, y, z, names)
  local o = {kind = "IsoObject", conts = {}, square = sq(x, y, z)}
  function o:getSquare() return self.square end
  function o:getContainerCount() return #self.conts end
  function o:getContainerByIndex(i) return self.conts[i + 1] end
  function o:getContainer() return self.conts[1] end
  for _, nm in ipairs(names) do o.conts[#o.conts + 1] = container(nm, o) end
  table.insert(o.square.objs, o)
  return o
end

local transferred = 0
ISInventoryTransferAction = {perform = function(self) transferred = transferred + 1 end}

assert(load(SRC, "31_BaseCache"))()
fire("OnGameStart")
local C = EmpireBaseCache
C.DEBUG = false
local n, fails = 0, 0
local function expect(name, c) n = n + 1; if c then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name) end end
local function transfer(src, dest, ft) ISInventoryTransferAction.perform({srcContainer = src, destContainer = dest, item = item(ft or "Base.Nails")}) end
-- run the background rebuild to its end; returns how many ticks it took
local function settle(max) local t = 0; while C.sweeping() and t < (max or 10000) do fire("OnTick"); t = t + 1 end; return t end
local function has(list, c) for _, x in ipairs(list or {}) do if x == c then return true end end return false end

-- 1. what a build counts
local fridge = object(5, 5, 0, {"fridge", "freezer"})
fridge.conts[1]:add("Base.Milk", 2); fridge.conts[2]:add("Base.Peas", 1)
local crate = object(6, 5, 0, {"crate"}); crate.conts[1]:add("Base.Nails", 3)
local cellar = object(7, 7, -1, {"crate"}); cellar.conts[1]:add("Base.Bolts", 1)
local outside = object(40, 40, 0, {"crate"}); outside.conts[1]:add("Base.Nails", 9)
expect("a fridge's freezer counts (every container of an object)", C.count("Base.Milk") == 2 and C.count("Base.Peas") == 1)
expect("the very first read builds in one go (there is no index to serve yet)", C._rebuilds == 1 and C.sweeping() == nil)
expect("a basement box within BASEMENT_REACH counts, like the sorter sees it", C.count("Base.Bolts") == 1)
expect("a box outside the base does not", C.count("Base.Nails") == 3)

-- 2. transfers that do not touch the base leave the index alone
local builds = C._rebuilds
local inv = container("inventory", P)
NOW = NOW + 5000
transfer(outside.conts[1], inv)
C.get()
expect("looting a box outside the base: no rebuild", C._rebuilds == builds and C.sweeping() == nil)
local bag = container("bag", P)
transfer(inv, bag); C.get()
expect("bag-to-bag inside his own inventory: no rebuild", C._rebuilds == builds and C.sweeping() == nil)
local truck = container("trunk", {kind = "BaseVehicle", getSquare = function() return sq(5, 6, 0) end})
transfer(truck, inv); C.get()
expect("a truck parked inside the base is not a base box: no rebuild", C._rebuilds == builds and C.sweeping() == nil)

-- 3. transfers that do touch it mark it stale (once), debounced; the rebuild runs in the background
transfer(inv, crate.conts[1]); C.get()
expect("putting something in a base box: the next read starts a background rebuild", C.sweeping() ~= nil and C._rebuilds == builds)
settle()
expect("... which swaps in when its last slice is done", C._rebuilds == builds + 1 and C.sweeping() == nil)
transfer(inv, crate.conts[1]); C.get()
expect("a second move inside the debounce window: no second rebuild yet", C._rebuilds == builds + 1 and C.sweeping() == nil)
NOW = NOW + 3000; C.get(); settle()
expect("after the debounce: rebuilt", C._rebuilds == builds + 2)
local newCrate = object(8, 8, 0, {"crate"})
NOW = NOW + 3000
transfer(inv, newCrate.conts[1]); C.get(); settle()
expect("a crate built since the last sweep (inside the box) counts as base", C._rebuilds == builds + 3)
NOW = NOW + 3000
transfer(inv, crate.conts[1], "Base.Bullets9mm"); C.get(); settle()
expect("ammo moves still never invalidate", C._rebuilds == builds + 3)
expect("the original transfer always runs", transferred == 7)

-- 4. an empty base is retried, but not on every read
for k in pairs(squares) do squares[k].objs = {} end
C.invalidate(); NOW = NOW + 3000; C.get(); settle()
local b0, g0 = C._rebuilds, gridCalls
for _ = 1, 5 do C.get() end
expect("no boxes in the base: five reads in a row do not re-sweep five times", C._rebuilds == b0 and gridCalls == g0 and C.sweeping() == nil)
NOW = NOW + 3000; C.get(); settle()
expect("an empty index is retried after the debounce", C._rebuilds == b0 + 1)

-- 5. REACH (30 Nov 2026, King building outer walls): within EmpireBases.REACH outside the base, getNear() hands the
-- base's boxes that are still loaded; inside it is get(); an index built from outside is rebuilt once read from inside.
for k in pairs(squares) do squares[k] = nil end
local f2 = object(5, 5, 0, {"fridge"}); f2.conts[1]:add("Base.Milk", 1)
local c2 = object(18, 18, 0, {"crate"}); c2.conts[1]:add("Base.Plank", 40)
local cel2 = object(7, 7, -1, {"crate"}); cel2.conts[1]:add("Base.Bolts", 1)
local near = false
EmpireBases.nearBase = function() if inBase then return curBase, false end if near then return curBase, true end return nil end
inBase = true; NOW = NOW + 400000
local gi = C.getNear(true)
expect("inside the base getNear is get (no outside flag)", gi and gi.outside == nil and #gi.containers == 3)
inBase = false; near = true; P.x, P.y = 50, 10; NOW = NOW + 400000
local go = C.getNear(true)
expect("within the reach outside: the base's boxes, the basement too (same floors as from inside)",
  go and go.outside == true and #go.containers == 3)
local rb = C._rebuilds
squares[key(18, 18, 0)] = nil   -- the far crate's chunk unloads
NOW = NOW + 3001
local go2 = C.getNear()
expect("a box whose square the game unloaded is left out", #go2.containers == 2 and not has(go2.containers, c2.conts[1]) and C._rebuilds == rb)
expect("live(): loaded box yes, unloaded no", C.live(f2.conts[1]) == true and C.live(c2.conts[1]) == false)
local pk = C.peekNear()
expect("peekNear: the last index, live boxes only, no rebuild", pk and #pk.containers == 2 and C._rebuilds == rb)
NOW = NOW + 30001; C.getNear(); settle()
expect("an index built from outside is refreshed after 30 s when read from outside", C._rebuilds == rb + 1)
inBase = true; near = false; P.x, P.y = 10, 10
C.get()
expect("read from inside after an outside build: a rebuild starts at once (the far side may not have been loaded)", C.sweeping() ~= nil)
settle()
expect("... and swaps in", C._rebuilds == rb + 2)
C.get()
expect("then read normally", C._rebuilds == rb + 2 and C.sweeping() == nil)
inBase = false; P.x, P.y = 200, 10
expect("past the reach: nothing", C.getNear() == nil)
inBase = true; P.x, P.y = 10, 10

-- a fresh base of 40 crates, 25 planks each (1,000 planks), for the slice tests
local function freshBase(extra)
  for k in pairs(squares) do squares[k] = nil end
  local crates = {}
  for i = 0, 39 do
    local o = object(i % 20, 2 + math.floor(i / 20) * 10, 0, {"crate"})
    o.conts[1]:add("Base.Plank", 25)
    crates[#crates + 1] = o
  end
  if extra then extra() end
  return crates
end
local function stale() C.invalidate(); NOW = NOW + 3000 end

-- 6. slices: several ticks, the old index until the swap, the handler only while it runs
local crates = freshBase()
C.CFG.SLICE_WORK = 300
stale()
local beforeIdx = C.peek()
local oldPlanks = (beforeIdx.byType["Base.Plank"] or {count = 0}).count
local r6 = C._rebuilds
local first = C.get()
expect("a stale read starts a background rebuild and returns at once", C.sweeping() ~= nil and C._rebuilds == r6)
expect("... with the last complete index (the new planks are not in it yet)", (first.byType["Base.Plank"] or {count = 0}).count == oldPlanks and oldPlanks == 0)
expect("one OnTick handler while it runs", tickers() == 1)
fire("OnTick")
local mid = C.get()
expect("after one slice readers still get the old index, not a half one", C.sweeping() ~= nil and mid.byType == first.byType
  and (mid.byType["Base.Plank"] or {count = 0}).count == 0 and C.count("Base.Plank") == 0)
local t6 = settle() + 1
expect("the rebuild took several ticks (" .. t6 .. ")", t6 >= 5)
expect("the new index swapped in whole: all 1,000 planks in 40 crates", C.count("Base.Plank") == 1000 and #C.get().containers == 40 and C._rebuilds == r6 + 1)
expect("no OnTick handler once it is done", tickers() == 0 and C.sweeping() == nil)
for _ = 1, 5 do C.get() end
expect("idle reads add no handler and start nothing", tickers() == 0 and C.sweeping() == nil and C._rebuilds == r6 + 1)

-- the console line (one per finished rebuild)
C.DEBUG = true
lines = {}
stale(); C.get(); settle()
local line = lines[#lines] or ""
expect("one console line: built in N ms over K ticks (M ms worst tick)", #lines == 1 and line:find("built in %d+ ms over %d+ ticks %(%d+ ms worst tick%)") ~= nil)
C.DEBUG = false

-- the clock: on a fine clock the time budget ends a slice long before the work cap
C.CFG.SLICE_WORK = 1000000
STEP = 1
stale(); C.get()
local t6b = settle()
STEP = 0
expect("with a clock that moves, SLICE_MS ends each slice (" .. t6b .. " ticks with no work cap)", t6b >= 3 and C.count("Base.Plank") == 1000)
C.CFG.SLICE_WORK = 300

-- 7. force still rebuilds in one go, and cancels a running rebuild
stale(); C.get()
expect("a background rebuild is running", C.sweeping() ~= nil and tickers() == 1)
crates[1].conts[1]:add("Base.Plank", 5)
local r7 = C._rebuilds
local forced = C.get(true)
expect("get(true): rebuilt on the spot, the new count in the answer", C._rebuilds == r7 + 1 and forced.byType["Base.Plank"].count == 1005)
expect("... and the background one is gone with its handler", C.sweeping() == nil and tickers() == 0)

-- 8. a base change mid-sweep: thrown away, never swapped in
stale(); C.get(); fire("OnTick")
local r8 = C._rebuilds
local OTHER = {name = "Second", x1 = 100, x2 = 110, y1 = 100, y2 = 110, zmin = 0, zmax = 0}
curBase = OTHER
fire("OnTick")
expect("walking into another base mid-rebuild: the rebuild is dropped", C.sweeping() == nil and tickers() == 0 and C._rebuilds == r8)
expect("... and the last full index of the first base stays (nothing half-built)", C.peek().base == "Main" and C.peek().byType["Base.Plank"].count == 1005)
local other = C.get()
expect("the first read in the other base builds it in one go", C._rebuilds == r8 + 1 and other.base.name == "Second" and #other.containers == 0)
curBase = BASE
C.get()
expect("back in the first base: in one go again (another base)", C._rebuilds == r8 + 2 and C.count("Base.Plank") == 1005)

-- 9. a box that unloads mid-sweep is left out of the new index, with what it held
crates = freshBase(function() object(19, 19, 0, {"crate"}).conts[1]:add("Base.Nails", 7) end)
stale(); C.get()
local guard = 0
repeat fire("OnTick"); guard = guard + 1; local s = C.sweeping() until not s or s.z > 0 or guard > 500
-- the scan has passed floor 0: every crate is in the new index; now the far corner's chunk unloads
squares[key(19, 19, 0)] = nil
C.DEBUG = true; lines = {}
settle()
C.DEBUG = false
local after9 = C.peek()
expect("the crate whose square unloaded is not in the swapped index", #after9.containers == 40 and after9.byType["Base.Nails"] == nil)
expect("... its nails are not counted, the planks are", after9.totalItems == 1000 and after9.byType["Base.Plank"].count == 1000)
expect("... and the console says so", (lines[#lines] or ""):find("1 boxes unloaded meanwhile left out", 1, true) ~= nil)
C.get()
expect("an index missing a box is refreshed on the next read from inside", C.sweeping() ~= nil)
settle()

-- 10. the player dies mid-sweep
stale(); C.get(); fire("OnTick")
local r10 = C._rebuilds
P.dead = true
fire("OnTick")
expect("dead player: the rebuild is dropped on the next tick", C.sweeping() == nil and tickers() == 0 and C._rebuilds == r10)
P.dead = false
stale(); C.get(); fire("OnTick")
fire("OnPlayerDeath", P)
expect("OnPlayerDeath drops it at once", C.sweeping() == nil and tickers() == 0 and C._rebuilds == r10)
expect("the last full index stays readable (peek) after a death", C.peek() and C.peek().byType["Base.Plank"].count == 1000)

-- 11. a rebuild that comes up short on a click
stale(); C.get(); settle()
local r11 = C._rebuilds
expect("rebuildIfShort right after a rebuild, nothing moved since: no (the answer stands)", C.rebuildIfShort("recipe:Floor") == false and C._rebuilds == r11)
NOW = NOW + 3000
expect("index a few seconds old: one rebuild in one go, retry", C.rebuildIfShort("recipe:Floor") == true and C._rebuilds == r11 + 1)
NOW = NOW + 3000
expect("the same click again, nothing moved: no second rebuild", C.rebuildIfShort("recipe:Floor") == false and C._rebuilds == r11 + 1)
C.invalidate()
expect("after something moved: rebuild again", C.rebuildIfShort("recipe:Floor") == true and C._rebuilds == r11 + 2)
stale(); C.get()
expect("while a background rebuild runs: in one go, and the background one is cancelled",
  C.rebuildIfShort("take:Base.Plank") == true and C.sweeping() == nil and tickers() == 0)
inBase = false
expect("no base: nothing to rebuild", C.rebuildIfShort("recipe:Floor") == false)
inBase = true

-- 12. noteConsumed, containersHolding, warm
NOW = NOW + 3000; C.get()
local c1 = crates[1].conts[1]
C.noteConsumed("Base.Plank", 3, c1)
expect("noteConsumed with the box: the count drops in place, no rebuild", C.count("Base.Plank") == 997 and C.sweeping() == nil)
local stray = container("bag", P); stray:add("Base.Plank", 2)
C.noteConsumed("Base.Plank", 2, stray)
expect("noteConsumed from a box the index never counted: ignored", C.count("Base.Plank") == 997)
local types = {["Base.Plank"] = true}
local h = C.containersHolding(types)
expect("containersHolding: the boxes holding a type, and every box the index knows", h and h.count == 40 and h.holding[c1] and h.known[c1])
expect("each indexed type keeps one sample item for typed readers", C.get().byType["Base.Plank"].sample:getFullType() == "Base.Plank")
expect("cache view exposes generation and clean/sweeping state", type(C.get().generation) == "number" and C.get().dirty == false and C.get().sweeping == false)
expect("containersHolding is worked out once per index", C.containersHolding(types) == h)
C.invalidate()
expect("containersHolding says nothing while the index is stale", C.containersHolding(types) == nil)
local staleHolding = C.containersHolding(types, true)
expect("display-only narrowing can reuse the last complete box map while a rebuild is pending",
  staleHolding and staleHolding.holding[c1] and staleHolding.stale == true)
NOW = NOW + 3000
local r12 = C._rebuilds
C.warm()
expect("warm(): starts a background rebuild, never one in one go", C.sweeping() ~= nil and C._rebuilds == r12)
expect("cache view tells readers to wait while the sliced rebuild is pending", C.get().dirty == true and C.get().sweeping == true)
C.noteConsumed("Base.Plank", 1, crates[40].conts[1])
settle()
expect("a take from a box the rebuild has not read yet: it reads the box as it is", C._rebuilds == r12 + 1)
stale(); C.get()
repeat fire("OnTick") local s = C.sweeping() until not s or s.z > 0
local mid12 = C.sweeping()
C.noteConsumed("Base.Plank", 4, c1)      -- c1 was read already: the new index is corrected too
settle()
expect("a take from a box the rebuild already read is taken off the new index too", mid12 ~= nil and C.count("Base.Plank") == 996)
stale(); C.get(); fire("OnTick")
transfer(inv, c1)
settle()
expect("a base transfer during a rebuild: the swapped index is marked stale again", C.containersHolding(types) == nil)
NOW = NOW + 3000; C.get(); settle()
expect("... and refreshed after the debounce", C.containersHolding(types) ~= nil)

-- 13. an excluded box (a production node, a crew job crate) is neither indexed nor known (1 Dec 2026 review: it was
-- marked known before the exclusion test, so the build window took it for a box the index had read and dropped it)
local node
crates = freshBase(function() node = object(19, 19, 0, {"node"}); node.conts[1]:add("Base.Plank", 30) end)
EmpireSortConfig = {isExcludedContainer = function(c) return c.name == "node" end}
stale(); C.get(); settle()
local h13 = C.containersHolding({["Base.Plank"] = true})
expect("an excluded box is not counted", C.count("Base.Plank") == 1000 and #C.get().containers == 40)
expect("... and not known (only boxes actually indexed are)", h13 ~= nil and h13.known[node.conts[1]] == nil
  and not h13.holding[node.conts[1]] and h13.known[crates[1].conts[1]] ~= nil)
expect("known says how many items each box held when it was read", h13 ~= nil and h13.known[crates[1].conts[1]] == 25)
EmpireSortConfig = nil

-- 14. many boxes unloading at once cost their own types, not every type in the index (1 Dec 2026 review: a drop
-- walked every type in the index and counted as one unit of work, so driving along the base edge inside the reach
-- while chunks unload could blow the slice). Cost is measured in Lua VM instructions per tick (debug.sethook count).
local function worstTick()
  local worst, guard, cnt = 0, 0, 0
  while C.sweeping() and guard < 10000 do
    cnt = 0
    debug.sethook(function() cnt = cnt + 1 end, "", 10)
    fire("OnTick")
    debug.sethook()
    if cnt > worst then worst = cnt end
    guard = guard + 1
  end
  return worst * 10
end
local boxes14 = {}
local function base14()
  for k in pairs(squares) do squares[k] = nil end
  boxes14 = {}
  for x = 0, 19 do for y = 0, 19 do
    local o = object(x, y, 0, {"crate"})
    local i = x * 20 + y
    for k = 0, 5 do o.conts[1]:add("Base.T" .. ((i * 6 + k) % 600), 2) end
    boxes14[#boxes14 + 1] = {c = o.conts[1], x = x}
  end end
end
base14()
stale(); C.get()
local plain = worstTick()
expect("400 boxes of 6 types each (600 types): indexed", #C.get().containers == 400 and C.get().totalItems == 4800)
stale(); C.get()
-- the scan has passed floor 0 (every box read) and has the empty floors above still to go, so no box is verified yet
repeat fire("OnTick") local s = C.sweeping() until not s or s.z > 0
local saved = {}
for k, v in pairs(squares) do if v.x >= 10 then saved[k] = v; squares[k] = nil end end   -- half the base unloads
local dropped = worstTick()
realprint(string.format("MEASURE worst tick: %d instructions with no box dropped, %d with 200 boxes dropped", plain, dropped))
expect("200 boxes dropped at once: no tick costs more than twice a plain slice", dropped <= 2 * plain)
local want, wantBoxes = {}, {}
for _, b in ipairs(boxes14) do
  if b.x < 10 then
    for _, it in ipairs(b.c.list) do
      local ft = it:getFullType()
      want[ft] = (want[ft] or 0) + 1
      wantBoxes[ft] = wantBoxes[ft] or {}; wantBoxes[ft][b.c] = true
    end
  end
end
local idx14 = C.peek()
local right = #idx14.containers == 200 and idx14.totalItems == 2400
for ft, rec in pairs(idx14.byType) do
  if rec.count ~= want[ft] then right = false end
  local nb = 0; for _ in pairs(wantBoxes[ft] or {}) do nb = nb + 1 end
  if #rec.containers ~= nb then right = false end
  for _, c in ipairs(rec.containers) do if not (wantBoxes[ft] or {})[c] then right = false end end
end
for ft in pairs(want) do if not idx14.byType[ft] then right = false end end
expect("... and the swapped index holds exactly the 200 boxes still loaded, every count and box list right", right)
for k, v in pairs(saved) do squares[k] = v end
-- a box the sweep has read, 4 taken from it (noteConsumed), then it unloads: what is left in it comes off, not what it
-- held when it was read
crates = freshBase()
stale(); C.get()
repeat fire("OnTick") local s = C.sweeping() until not s or s.z > 0
local c14 = crates[1].conts[1]
for _ = 1, 4 do table.remove(c14.list) end
C.noteConsumed("Base.Plank", 4, c14)
local sq14 = squares[key(0, 2, 0)]
squares[key(0, 2, 0)] = nil
settle()
expect("read, 4 taken, then unloaded: the other 39 boxes' 975 planks are left", C.peek().byType["Base.Plank"].count == 975
  and C.peek().totalItems == 975 and #C.peek().containers == 39)
squares[key(0, 2, 0)] = sq14

-- 15. a sweep started inside that finishes with the player outside is partial (1 Dec 2026 review: a square that
-- unloaded before the scan reached it was never counted, and the index was marked complete)
local far
crates = freshBase(function() far = object(19, 19, 0, {"crate"}); far.conts[1]:add("Base.Nails", 7) end)
stale(); C.get(); fire("OnTick")
expect("a rebuild started inside is running", C.sweeping() ~= nil)
inBase, near = false, true; P.x, P.y = 50, 10            -- he walks out, still within the reach
local farSq = squares[key(19, 19, 0)]
squares[key(19, 19, 0)] = nil                             -- the far corner unloads before the scan gets there
settle()
expect("it finishes from outside, without the far crate", C.sweeping() == nil and C.peek().byType["Base.Nails"] == nil)
inBase, near = true, false; P.x, P.y = 10, 10
squares[key(19, 19, 0)] = farSq                           -- back inside: the chunk loads again
C.get()
expect("the first read from inside rebuilds at once (the index may miss boxes)", C.sweeping() ~= nil)
settle()
expect("... and finds the far crate", C.count("Base.Nails") == 7)

-- 16. a game that starts or loads mid-sweep (last: OnGameStart wraps the transfer action again)
stale(); C.get(); fire("OnTick")
fire("OnGameStart")
expect("a load mid-rebuild: no rebuild running, no handler, no index from before", C.sweeping() == nil and tickers() == 0 and C.peek() == nil)
local r13 = C._rebuilds
C.get()
expect("the first read after the load builds in one go", C._rebuilds == r13 + 1 and C.count("Base.Plank") > 0)

print = realprint
print(string.format("%d checks, %d failed", n, fails))
if fails > 0 then error(fails .. " checks failed") end
