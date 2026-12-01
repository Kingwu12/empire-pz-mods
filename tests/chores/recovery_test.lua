-- Mock test for EmpireNPC 13_Recovery.lua (1 Dec 2026): a fallen survivor's kit goes into the nearest base box, and the
-- base index (EmpireQoL 31_BaseCache) is marked stale, because the move (inventory Remove + box AddItem) is not a
-- transfer the index sees. Without it the build window and the quartermaster went by the box's old contents.
-- Engine shapes: Events.OnCharacterDeath(character); IsoPlayer:isLocalPlayer(); ItemContainer Remove / AddItem.
-- Run: node tests/chores/runner.js EmpireNPC/media/lua/client/13_Recovery.lua tests/chores/recovery_test.lua
local handlers = {}
Events = setmetatable({}, {__index = function(t, name)
  local e = {Add = function(f) handlers[name] = handlers[name] or {}; table.insert(handlers[name], f) end, Remove = function() end}
  rawset(t, name, e); return e end})
local function fire(name, ...) for _, h in ipairs(handlers[name] or {}) do h(...) end end
local realprint = print
print = function() end
local n, fails = 0, 0
local function expect(name, c) n = n + 1; if c then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name) end end

HaloTextHelper = {addText = function() end, getColorGreen = function() end}
local function list(t) return {size = function() return #t end, get = function(_, i) return t[i + 1] end} end
local function box()
  local b = {items = {}}
  function b:getItems() return list(self.items) end
  function b:AddItem(it) self.items[#self.items + 1] = it; return it end
  function b:Remove(it) for i = #self.items, 1, -1 do if self.items[i] == it then table.remove(self.items, i) end end end
  return b
end
local crate = box(); crate:AddItem("Base.Plank")
local sq = {getObjects = function() return list({ {getContainer = function() return crate end} }) end}
function getCell() return {getGridSquare = function(_, x, y, z) if x == 11 and y == 10 and z == 0 then return sq end return nil end} end
local P = {}
function getSpecificPlayer() return P end
function instanceof(o, cls) return cls == "IsoPlayer" and type(o) == "table" and o.isLocalPlayer ~= nil end
local function survivor(x, kit)
  local s = {inv = box()}
  for _, ft in ipairs(kit) do s.inv:AddItem(ft) end
  function s:isLocalPlayer() return false end
  function s:getX() return x end function s:getY() return 10 end function s:getZ() return 0 end
  function s:getInventory() return self.inv end
  return s
end
local stale = 0
EmpireBaseCache = {invalidate = function() stale = stale + 1 end}

assert(load(SRC, "13_Recovery"))()

local npc = survivor(10, {"Base.Hammer", "Base.Nails", "Base.Pistol"})
fire("OnCharacterDeath", npc)
expect("a fallen survivor's kit goes into the nearest base box", #crate.items == 4 and #npc.inv.items == 0)
expect("... and the base index is marked stale (the move is not a transfer it sees)", stale == 1)
fire("OnCharacterDeath", npc)
expect("nothing left on him: the index is left alone", stale == 1)
local field = survivor(500, {"Base.Hammer"})
fire("OnCharacterDeath", field)
expect("died in the field (no box near): the kit stays on him, the index is left alone", #field.inv.items == 1 and stale == 1)
fire("OnCharacterDeath", P)
expect("the player's own death: nothing moves", stale == 1 and #crate.items == 4)
EmpireBaseCache = nil
fire("OnCharacterDeath", survivor(10, {"Base.Saw"}))
expect("no base index loaded (EmpireQoL off): the kit still goes back", #crate.items == 5)

print = realprint
print(string.format("%d checks, %d failed", n, fails))
if fails > 0 then error(fails .. " checks failed") end
