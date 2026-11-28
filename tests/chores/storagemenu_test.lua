-- Mock test for the "Empire Storage" right-click menu in EmpireSortAll_Client.lua (28 Nov 2026):
-- one click tags a box for a whole group ("All weapons"), the old drill-down lives under "Pick exact categories...".
-- Run: node tests/chores/runner.js EmpireSortAll/42/media/lua/client/EmpireSortAll_Client.lua tests/chores/storagemenu_test.lua
local realprint = print
print = function() end

local handlers = {}
Events = setmetatable({}, {__index = function(t, name)
  local e = {Add = function(f) handlers[name] = handlers[name] or {}; table.insert(handlers[name], f) end}
  rawset(t, name, e); return e end})
Keyboard = {KEY_NUMPAD3 = 51}
function getTimestampMs() return 1000 end
local md = {}
ModData = {getOrCreate = function(k) md[k] = md[k] or {}; return md[k] end}
local toasts, said = {}, {}
HaloTextHelper = {addTextWithArrow = function(_, m) toasts[#toasts + 1] = m end, addGoodText = function(_, m) toasts[#toasts + 1] = "+" .. m end,
  addBadText = function(_, m) toasts[#toasts + 1] = "-" .. m end,
  getColorGreen = function() return 1 end, getColorRed = function() return 2 end, getColorWhite = function() return 3 end}
function instanceof() return false end
local P = {}
function P:Say(m) said[#said + 1] = m end
function P:isDead() return false end
function getSpecificPlayer() return P end

ISContextMenu = {getNew = function() local m = {opts = {}}
  function m:addOption(label, target, fn, ...) local o = {label = label, target = target, fn = fn, args = {...}}; self.opts[#self.opts + 1] = o; return o end
  function m:addSubMenu(opt, sub) opt.sub = sub end
  return m end}

assert(load(SRC, "sorter"))()
local n, fails = 0, 0
local function expect(name, c) n = n + 1; if c then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name) end end

-- a shelf with a container, standing on a tile
local sq = {getX = function() return 10 end, getY = function() return 20 end, getZ = function() return 0 end}
local shelfObj = {}
local box = {}
function box:getParent() return shelfObj end
function box:getType() return "shelf" end
function shelfObj:getSquare() return sq end
function shelfObj:getContainer() return box end

local function menu()
  local ctx = ISContextMenu:getNew()
  for _, h in ipairs(handlers.OnFillWorldObjectContextMenu or {}) do pcall(h, 0, ctx, {shelfObj}, false) end
  for _, o in ipairs(ctx.opts) do if o.label:find("^Empire Storage") then return o, ctx end end
end
local function find(sub, prefix) for _, o in ipairs(sub.opts) do if o.label:find(prefix, 1, true) == 1 then return o end end end
local function click(o) o.fn(o.target, table.unpack(o.args)) end
local function tagString() local t = md["EmpireStorageTags"]; for _, v in pairs(t or {}) do return v end end

-- 1. a fresh box
local opt = menu()
expect("right-click a container: an 'Empire Storage' entry with a submenu", opt and opt.sub ~= nil)
local root = opt.sub
local labels = {}
for _, o in ipairs(root.opts) do labels[#labels + 1] = o.label end
expect("whole groups sit at the top level: one 'All ...' row per group", find(root, "[ ] All food & drink") and find(root, "[ ] All weapons")
  and find(root, "[ ] All survival") and find(root, "[ ] All outdoors") and find(root, "[ ] All goods"))
expect("the drill-down is still there, one level lower", find(root, "Pick exact categories...") and find(root, "Pick exact categories...").sub ~= nil)
local exact = find(root, "Pick exact categories...").sub
local weaponsSub = find(exact, "Weapons").sub
expect("exact categories: Weapons still lists its seven leaves", weaponsSub and #weaponsSub.opts == 7 and find(weaponsSub, "[ ] Guns") and find(weaponsSub, "[ ] Armour"))

-- 2. one click on All weapons
click(find(root, "[ ] All weapons"))
expect("one click tags every weapon category",
  tagString() == "Ammo,AmmoVehicle,Armor,Explosives,Gun,GunParts,Weapon")
expect("the toast and the speech say 'All weapons', not seven names", toasts[#toasts]:find("+ All weapons  ->  All weapons", 1, true) and said[#said] == "Holds: All weapons.")
local opt2, ctx2 = menu()
expect("the entry itself now reads 'Empire Storage (All weapons)'", opt2.label == "Empire Storage (All weapons)")
expect("status line says what it holds", find(opt2.sub, "Currently: All weapons") ~= nil)
expect("the row shows [x] when the whole group is on", find(opt2.sub, "[x] All weapons") ~= nil and find(opt2.sub, "[ ] All food & drink") ~= nil)
local w2 = find(find(opt2.sub, "Pick exact categories...").sub, "Weapons").sub
expect("exact view shows every leaf ticked", find(w2, "[x] Guns") and find(w2, "[x] Ammo") and find(w2, "[x] Armour"))

-- 3. fine-tune: take armour off the weapons box -> partial
click(find(w2, "[x] Armour"))
local opt3 = menu()
expect("with one leaf off the row shows [-] and the label lists the rest by name", find(opt3.sub, "[-] All weapons") ~= nil
  and opt3.label:find("Guns", 1, true) and not opt3.label:find("All weapons", 1, true))

-- 4. clicking a partly-on group completes it; clicking a full group clears it
click(find(opt3.sub, "[-] All weapons"))
expect("partly on: one click turns the rest on", tagString() == "Ammo,AmmoVehicle,Armor,Explosives,Gun,GunParts,Weapon")
local opt4 = menu()
click(find(opt4.sub, "[x] All weapons"))
expect("all on: one click turns the group off and unlocks the box", tagString() == nil or tagString() == "")
expect("unlocking says so", toasts[#toasts] == "Lock cleared -- takes anything now" or toasts[#toasts] == "-Lock cleared -- takes anything now")

-- 5. two groups on one box
local o5 = menu()
click(find(o5.sub, "[ ] All weapons"))
click(find(menu().sub, "[ ] All survival"))
expect("two groups in one box both read as groups", menu().label == "Empire Storage (All survival, All weapons)")
click(find(menu().sub, "[x] All weapons"))
expect("turning one group off leaves the other", menu().label == "Empire Storage (All survival)")

-- 6. a single leaf next to a group
click(find(find(find(menu().sub, "Pick exact categories...").sub, "Food & drink").sub, "[ ] Alcohol"))
expect("a lone leaf plus a group reads 'Alcohol, All survival'", menu().label == "Empire Storage (Alcohol, All survival)")

-- 7. clear all still works
click(find(menu().sub, "-- Clear all --"))
expect("Clear all empties the box", menu().label == "Empire Storage")

realprint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then os.exit(1) end
