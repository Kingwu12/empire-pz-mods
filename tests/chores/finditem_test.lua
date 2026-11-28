-- Mock test for 19_FindItem.lua (29 Nov 2026): what a find sees and what it lights.
-- Engine calls mocked with the shapes vanilla uses: IsoObject:getContainerCount/getContainerByIndex (ISMoveableSpriteProps),
-- setHighlightColor + setHighlighted(true, false) (Tutorial Steps.lua), ISTextBox callback button.internal == "OK".
-- Run: node tests/chores/runner.js EmpireQoL/42/media/lua/client/19_FindItem.lua tests/chores/finditem_test.lua
local handlers = {}
Events = setmetatable({}, {__index = function(t, name)
  local e = {Add = function(f) handlers[name] = handlers[name] or {}; table.insert(handlers[name], f) end,
             Remove = function(f) for i, h in ipairs(handlers[name] or {}) do if h == f then table.remove(handlers[name], i); return end end end}
  rawset(t, name, e); return e end})
local function fire(name, ...) for _, h in ipairs({table.unpack(handlers[name] or {})}) do h(...) end end
Keyboard = {KEY_NUMPAD2 = 80}
local NOW = 0
function getTimestampMs() return NOW end
local halos = {}
HaloTextHelper = {addTextWithArrow = function(_, m) halos[#halos + 1] = m end, getColorRed = function() end, getColorGreen = function() end}
function getCore() return {getGoodHighlitedColor = function() return "green" end} end
function instanceof(o, cls) return type(o) == "table" and o.kind == cls end
function getPlayerLoot() return nil end
function getPlayerInventory() return nil end

local P = {says = {}}
function P:getCurrentSquare() return {getX = function() return 10 end, getY = function() return 10 end} end
function P:isDead() return false end
function P:Say(s) self.says[#self.says + 1] = s end
function getSpecificPlayer() return P end

local squares = {}
local function key(x, y, z) return x .. "," .. y .. "," .. z end
function getCell() return {getGridSquare = function(_, x, y, z) return squares[key(x, y, z)] end} end
local function list(t) return {size = function() return #t end, get = function(_, i) return t[i + 1] end} end
local function item(name, kind) return {kind = kind, name = name, getName = function(self) return self.name end, getType = function(self) return self.name end} end
local function container(ctype, items) local c = {items = items or {}}
  function c:getItems() return list(self.items) end
  function c:getType() return ctype end
  return c end
local function object(x, y, z, conts)
  local o = {conts = conts, lit = false}
  function o:getContainerCount() return #self.conts end
  function o:getContainerByIndex(i) return self.conts[i + 1] end
  function o:getContainer() return self.conts[1] end
  function o:setHighlightColor(c) self.color = c end
  function o:setHighlighted(on) self.lit = on end
  local k = key(x, y, z)
  squares[k] = squares[k] or {objs = {}}
  table.insert(squares[k].objs, o)
  squares[k].getObjects = function(self) return list(self.objs) end
  return o
end

local box
ISTextBox = {new = function(_, x, y, w, h, text, def, target, cb) box = {cb = cb, target = target, entry = {}}
  function box:initialise() end function box:addToUIManager() end function box:setAlwaysOnTop() end
  return box end}
local function find(q)
  EmpireQoL_FindPrompt()
  box.cb(box.target, {internal = "OK", parent = {entry = {getText = function() return q end}}})
end

assert(load(SRC, "19_FindItem"))()
local n, fails = 0, 0
local function expect(name, c) n = n + 1; if c then print("PASS " .. name) else fails = fails + 1; print("FAIL " .. name) end end

local fridge = object(12, 10, 0, {container("fridge", {item("Milk")}), container("freezer", {item("Peas")})})
local bag = item("Bag_Duffel", "InventoryContainer")
local bagInv = container("bag", {item("Lighter")})
bag.getInventory = function() return bagInv end
local crate = object(8, 10, 0, {container("crate", {bag, item("Hammer")})})

find("peas")
expect("an item in a fridge's freezer is found and the fridge lit", fridge.lit and fridge.color == "green" and halos[#halos]:find("FOUND 1"))
find("lighter")
expect("an item inside a bag in a crate is found", crate.lit and halos[#halos]:find("FOUND 1") and not fridge.lit)

-- a find with no result: open windows are no longer re-tinted on every refresh
local reads = 0
local page = {inventoryPane = {inventory = {getItems = function() reads = reads + 1; return list({}) end}, setItemsToHighlight = function() end}}
fire("OnRefreshInventoryWindowContainers", page, "end")
local afterHit = reads
find("unobtainium")
expect("no result says so", halos[#halos]:find("No 'unobtainium'"))
fire("OnRefreshInventoryWindowContainers", page, "end")
expect("no result: inventory refreshes stop matching rows", afterHit == 1 and reads == afterHit)

expect("Numpad 2 opens the prompt", (function() box = nil; fire("OnKeyPressed", 80); return box ~= nil end)())

print(string.format("%d checks, %d failed", n, fails))
if fails > 0 then error(fails .. " checks failed") end
