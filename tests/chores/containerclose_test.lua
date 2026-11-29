-- Mock test for 56_ContainerClose.lua (29 Nov 2026): Open All Containers' Auto close gets ticked and saved, and a box
-- the loot window showed is shut once nothing highlights it and you are outside the mod's 5x5 look. Calls mocked with
-- the names the Workshop mod and vanilla use (OAC.options.autoClose tickbox, PZAPI.ModOptions:save, OAC_SpriteData
-- getSpriteDataByOriginalSprite, OAC_Utils replaceAllObjectsBySprite / restoreOriginalTileOverlay /
-- removeAllObjectsBySprite, ISInventoryPage setNewContainer / selectContainer / refreshBackpacks).
-- Run: node tests/chores/runner.js EmpireQoL/42/media/lua/client/56_ContainerClose.lua tests/chores/containerclose_test.lua
local handlers, tickers = {}, {}
Events = setmetatable({}, {__index = function(t, name)
  local e = {Add = function(f) if name == "OnTick" then tickers[f] = true else handlers[name] = f end end,
             Remove = function(f) if name == "OnTick" then tickers[f] = nil end end}
  rawset(t, name, e); return e end})
local function tickN(n) for _ = 1, n do for f in pairs(tickers) do f() end end end
local function nTickers() local k = 0; for _ in pairs(tickers) do k = k + 1 end return k end

-- the Workshop mod's option and save
local saved = 0
OAC = {options = {autoClose = {value = false, getValue = function(s) return s.value end, setValue = function(s, v) s.value = v end}}}
PZAPI = {ModOptions = {save = function() saved = saved + 1 end}}

-- sprite data: a counter (single tile, door sprite), a wardrobe (two tiles), and their open names
local counter = {originalSprite = "counter_0", openSprite = "counter_open", openSprite2 = "counter_open2",
  doorSprite = {sprite = "counter_door", dx = 0, dy = 1}}
local wardrobe = {originalSprite = "ward_0", openSprite = "ward_open", pairedOffsets = {{x = 1, y = 0}}}
local lookup = {}
for _, d in ipairs({counter, wardrobe}) do for _, v in pairs(d) do if type(v) == "string" then lookup[v] = d end end end
local calls = {}
package.preload["OAC_SpriteData"] = function() return {getSpriteDataByOriginalSprite = function(n) return lookup[n] end} end
package.preload["OAC_Utils"] = function() return {
  replaceAllObjectsBySprite = function(sq, old, new)
    calls[#calls + 1] = "swap " .. old .. ">" .. new
    for _, o in ipairs(sq.objs) do if o.spr == old then o.spr = new end end end,
  restoreOriginalTileOverlay = function(o) calls[#calls + 1] = "overlay" end,
  removeAllObjectsBySprite = function(sq, s) calls[#calls + 1] = "door " .. sq.x .. "," .. sq.y .. " " .. s end,
  isModActivated = function() return false end} end

-- world
local squares = {}
local function jlist(t) return {size = function() return #t end, get = function(_, i) return t[i + 1] end,
  indexOf = function(_, x) for i, v in ipairs(t) do if v == x then return i - 1 end end return -1 end} end
local function square(x, y, z)
  local k = x .. "," .. y .. "," .. z
  if not squares[k] then
    local sq = {x = x, y = y, z = z, objs = {}}
    function sq:getX() return self.x end
    function sq:getY() return self.y end
    function sq:getZ() return self.z end
    function sq:getObjects() return jlist(self.objs) end
    squares[k] = sq
  end
  return squares[k]
end
function getCell() return {getGridSquare = function(_, x, y, z) return square(x, y, z) end} end
local function box(spr, x, y, z)
  local o = {spr = spr, hl = false, md = {}, isObj = true}
  o.sq = square(x, y, z); table.insert(o.sq.objs, o)
  function o:getSprite() local s = self; return {getName = function() return s.spr end} end
  function o:getSquare() return self.sq end
  function o:isHighlighted() return self.hl end
  function o:getModData() return self.md end
  return o
end
function instanceof(o, cls)
  if type(o) ~= "table" then return false end
  if cls == "IsoObject" then return o.isObj == true end
  if cls == "IsoPlayer" then return o.isPlayer == true end
  return false
end
local player = {isPlayer = true, isObj = true}
local psq = square(100, 100, 0)
function player:getSquare() return psq end
function getSpecificPlayer() return player end

-- vanilla loot window
local pageCalls = {}
ISInventoryPage = {}
function ISInventoryPage:setNewContainer(inv) self.inventory = inv; pageCalls[#pageCalls + 1] = "set" end
function ISInventoryPage:selectContainer(btn) self.inventory = btn.inventory; pageCalls[#pageCalls + 1] = "select" end
function ISInventoryPage:refreshBackpacks() pageCalls[#pageCalls + 1] = "refresh"; return "r" end
local loot = setmetatable({onCharacter = false}, {__index = ISInventoryPage})
local mine = setmetatable({onCharacter = true}, {__index = ISInventoryPage})
local function inv(parent) return {getParent = function() return parent end} end

assert(load(SRC, "containerclose"))()
local C = EmpireContainerClose
local n, fails = 0, 0
local function expect(name, c) n = n + 1; if c then print("PASS " .. name) else fails = fails + 1; print("FAIL " .. name) end end

-- 1. game start ticks Auto close once and saves it
handlers.OnGameStart()
expect("Auto close is ticked at game start", OAC.options.autoClose.value == true)
expect("and saved to ModOptions.ini", saved == 1)
handlers.OnGameStart()
expect("already ticked: not saved again", saved == 1)

-- 2. the loot window shows a counter: it is noted, and vanilla's call still ran
local c1 = box("counter_0", 101, 100, 0)
loot:setNewContainer(inv(c1))
expect("vanilla setNewContainer still ran", pageCalls[#pageCalls] == "set" and loot.inventory ~= nil)
expect("the counter is noted", #C._watched == 1 and C._watched[1] == c1)
expect("a per-tick check starts only now", nTickers() == 1)
mine:setNewContainer(inv(box("counter_0", 100, 101, 0)))
expect("the inventory panel (your bags) is never noted", #C._watched == 1)
loot:setNewContainer(inv(c1))
expect("the same box is noted once", #C._watched == 1)
loot:setNewContainer(inv(box("plain_shelf", 99, 100, 0)))
expect("a box Open All Containers has no open look for is ignored", #C._watched == 1)
expect("refreshBackpacks still returns vanilla's value", loot:refreshBackpacks() == "r")

-- 3. the mod opens it while highlighted; you walk off two tiles: the mod's own look still covers it, left alone
c1.hl = true; c1.spr = "counter_open"
tickN(30)
expect("highlighted and open: kept, not closed", c1.spr == "counter_open" and #C._watched == 1)
c1.hl = false; psq = square(103, 100, 0)
tickN(30)
expect("not highlighted but 2 tiles away (inside the mod's 5x5): left to the mod", c1.spr == "counter_open" and #calls == 0)

-- 4. three tiles away: closed the mod's way, door sprite removed, mod data cleared
c1.md.autoOpened = true
psq = square(104, 100, 0)
tickN(30)
expect("3 tiles away and not highlighted: shut", c1.spr == "counter_0")
expect("same steps as the mod: swap, overlay, door", table.concat(calls, "|") == "swap counter_open>counter_0|overlay|door 101,101 counter_door")
expect("its open marker is cleared", c1.md.autoOpened == nil)
expect("dropped from the list, per-tick check removed", #C._watched == 0 and nTickers() == 0 and C.closedFar == 1)

-- 5. the second open look (the mod's E key cycles) closes too; another floor counts as away
calls = {}
local c2 = box("counter_open2", 100, 100, 1)
loot:selectContainer({inventory = inv(c2)})
expect("selectContainer notes too", #C._watched == 1)
tickN(30)
expect("open on another floor: shut", c2.spr == "counter_0")

-- 6. two-tile wardrobe: left to the mod, dropped from the list
local w = box("ward_open", 110, 110, 0)
loot:setNewContainer(inv(w))
tickN(30)
expect("a wardrobe is never half-closed by us", w.spr == "ward_open" and #C._watched == 0)

-- 7. shut boxes the mod closed itself drop out; a picked-up box drops out
local c3 = box("counter_0", 120, 120, 0)
loot:setNewContainer(inv(c3))
tickN(30)
expect("a shut, unhighlighted box drops out", #C._watched == 0)
local c4 = box("counter_open", 130, 130, 0)
loot:setNewContainer(inv(c4))
c4.sq.objs = {}
tickN(30)
expect("a box no longer on its square drops out untouched", #C._watched == 0 and c4.spr == "counter_open")

-- 8. Auto close unticked by hand (and the switch off): far boxes stay as the mod leaves them
C.FORCE_AUTO_CLOSE = false
OAC.options.autoClose.value = false
handlers.OnGameStart()
expect("switched off: the option is not re-ticked", OAC.options.autoClose.value == false)
local c5 = box("counter_open", 140, 140, 0)
loot:setNewContainer(inv(c5))
tickN(30)
expect("option off: we do not close it either", c5.spr == "counter_open")
c5.md.forceAutoClose = true
loot:setNewContainer(inv(c5))
tickN(30)
expect("the mod's per-box Auto close still counts", c5.spr == "counter_0")

-- 9. list is capped
C.FORCE_AUTO_CLOSE = true; OAC.options.autoClose.value = true
for i = 1, 50 do local b = box("counter_0", 200 + i, 200, 0); b.hl = true; loot:setNewContainer(inv(b)) end
expect("never more than 48 noted", #C._watched == 48)

-- 10. without the Workshop mod nothing is noted and no tick is added
OAC = nil
for f in pairs(tickers) do tickers[f] = nil end
for i = #C._watched, 1, -1 do C._watched[i] = nil end
loot:setNewContainer(inv(box("counter_0", 300, 300, 0)))
expect("no Open All Containers: nothing noted, nothing ticking", #C._watched == 0 and nTickers() == 0)

print(string.format("%d checks, %d failed", n, fails))
if fails > 0 then os.exit(1) end
