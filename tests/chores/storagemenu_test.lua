-- Mock test for the "Empire Storage" right-click menu in EmpireSortAll_Client.lua (28 Nov 2026):
-- one click tags a box for a whole group ("All weapons"); hovering the same row shows its single kinds (29 Nov 2026).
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
local sq = {x = 10, y = 20, getX = function(self) return self.x end, getY = function(self) return self.y end, getZ = function() return 0 end}
local shelfObj = {md = {}}
function shelfObj:getModData() return self.md end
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
  and find(root, "[ ] All building & crafting") and find(root, "[ ] All tools & tech") and find(root, "[ ] All outdoors")
  and find(root, "[ ] All clothing & bags") and find(root, "[ ] All home & books") and find(root, "[ ] All survival") == nil)
expect("Medical is its own row, a plain toggle (no 'All medical', no submenu)", find(root, "[ ] Medical") and find(root, "[ ] Medical").sub == nil
  and find(root, "[ ] All medical") == nil)
local bsub = find(root, "[ ] All building & crafting").sub
expect("Building & crafting lists building materials, leather & fabric, smithing & pottery, chemicals and any material",
  bsub and #bsub.opts == 5 and find(bsub, "[ ] Building materials") and find(bsub, "[ ] Leather & fabric")
  and find(bsub, "[ ] Smithing & pottery") and find(bsub, "[ ] Chemicals") and find(bsub, "[ ] Any material"))
expect("medicine and building materials are no longer in one group", find(find(root, "[ ] All tools & tech").sub, "[ ] Medical") == nil
  and find(find(root, "[ ] All tools & tech").sub, "[ ] Building materials") == nil)
expect("no extra layer: 'Pick exact categories...' is gone, the group row itself has the kinds", find(root, "Pick exact categories...") == nil
  and find(root, "[ ] All weapons").sub ~= nil and find(root, "[ ] All weapons").fn ~= nil)
local weaponsSub = find(root, "[ ] All weapons").sub
expect("exact categories: Weapons lists its eight leaves", weaponsSub and #weaponsSub.opts == 8 and find(weaponsSub, "[ ] Guns") and find(weaponsSub, "[ ] Armour"))

-- 2. one click on All weapons
click(find(root, "[ ] All weapons"))
expect("one click tags every weapon category",
  tagString() == "Ammo,AmmoVehicle,Armor,Explosives,Gun,GunParts,Mags,Weapon")
expect("the toast and the speech say 'All weapons', not eight names", toasts[#toasts]:find("+ All weapons  ->  All weapons", 1, true) and said[#said] == "Holds: All weapons.")
local opt2, ctx2 = menu()
expect("the entry itself now reads 'Empire Storage (All weapons)'", opt2.label == "Empire Storage (All weapons)")
expect("status line says what it holds", find(opt2.sub, "Currently: All weapons") ~= nil)
expect("the row shows [x] when the whole group is on", find(opt2.sub, "[x] All weapons") ~= nil and find(opt2.sub, "[ ] All food & drink") ~= nil)
local w2 = find(opt2.sub, "[x] All weapons").sub
expect("exact view shows every leaf ticked", find(w2, "[x] Guns") and find(w2, "[x] Ammo") and find(w2, "[x] Armour"))

-- 3. fine-tune: take armour off the weapons box -> partial
click(find(w2, "[x] Armour"))
local opt3 = menu()
expect("with one leaf off the row shows [-] and the label lists the rest by name", find(opt3.sub, "[-] All weapons") ~= nil
  and opt3.label:find("Guns", 1, true) and not opt3.label:find("All weapons", 1, true))

-- 4. clicking a partly-on group completes it; clicking a full group clears it
click(find(opt3.sub, "[-] All weapons"))
expect("partly on: one click turns the rest on", tagString() == "Ammo,AmmoVehicle,Armor,Explosives,Gun,GunParts,Mags,Weapon")
local opt4 = menu()
click(find(opt4.sub, "[x] All weapons"))
expect("all on: one click turns the group off and unlocks the box", tagString() == nil or tagString() == "")
expect("unlocking says so", toasts[#toasts] == "Lock cleared -- takes anything now" or toasts[#toasts] == "-Lock cleared -- takes anything now")

-- 5. two groups on one box
local o5 = menu()
click(find(o5.sub, "[ ] All weapons"))
click(find(menu().sub, "[ ] All tools & tech"))
expect("two groups in one box both read as groups", menu().label == "Empire Storage (All tools & tech, All weapons)")
click(find(menu().sub, "[x] All weapons"))
expect("turning one group off leaves the other", menu().label == "Empire Storage (All tools & tech)")

-- 6. a single leaf next to a group
click(find(find(menu().sub, "[ ] All food & drink").sub, "[ ] Alcohol"))
expect("a lone leaf plus a group reads 'Alcohol, All tools & tech'", menu().label == "Empire Storage (Alcohol, All tools & tech)")
click(find(menu().sub, "[ ] Medical"))
expect("the Medical row tags the box for medical in one click", menu().label == "Empire Storage (Alcohol, All tools & tech, Medical)"
  and find(menu().sub, "[x] Medical") ~= nil)
click(find(menu().sub, "[x] Medical"))
expect("and a second click takes it off", menu().label == "Empire Storage (Alcohol, All tools & tech)")

-- 7. clear all still works
click(find(menu().sub, "-- Clear all --"))
expect("Clear all empties the box", menu().label == "Empire Storage")

-- ================= 8. tags follow a moved box =================
click(find(menu().sub, "[ ] All weapons"))
click(find(menu().sub, "PRIMARY", 1) or find(menu().sub, "[ ] PRIMARY"))
local store = shelfObj.md.movableData and shelfObj.md.movableData.empireStore and shelfObj.md.movableData.empireStore.shelf
expect("tagging also writes the tag and PRIMARY onto the box itself, stamped with its position",
  store and store.tag == "Ammo,AmmoVehicle,Armor,Explosives,Gun,GunParts,Mags,Weapon" and store.primary == true and store.key == "10|20|0|shelf")
local tags, prim = md["EmpireStorageTags"], md["EmpireStoragePrimary"]
expect("the position table still has it too", tags["10|20|0|shelf"] ~= nil and prim["10|20|0|shelf"] == true)
-- pick the shelf up and put it down 40 tiles away: vanilla carries movableData along, the position changes
sq.x = 50
local moved = menu()
expect("moved box: the right-click label still shows the tag", moved.label == "Empire Storage (All weapons)")
expect("moved box: the tag now lives at the new position, the old entry is gone",
  tags["50|20|0|shelf"] ~= nil and tags["10|20|0|shelf"] == nil and prim["50|20|0|shelf"] == true and prim["10|20|0|shelf"] == nil)
expect("moved box: the stamp moved with it", shelfObj.md.movableData.empireStore.shelf.key == "50|20|0|shelf")
expect("moved box: PRIMARY came along", find(moved.sub, "[x] PRIMARY") ~= nil)
-- a different box put down on the old spot does not inherit anything
local other = {md = {}}
function other:getModData() return self.md end
local osq = {getX = function() return 10 end, getY = function() return 20 end, getZ = function() return 0 end}
local obox = {}
function obox:getParent() return other end
function obox:getType() return "shelf" end
function other:getSquare() return osq end
function other:getContainer() return obox end
local octx = ISContextMenu:getNew()
for _, h in ipairs(handlers.OnFillWorldObjectContextMenu or {}) do pcall(h, 0, octx, {other}, false) end
local oopt; for _, o in ipairs(octx.opts) do if o.label:find("^Empire Storage") then oopt = o end end
expect("a different box on the old spot starts untagged", oopt and oopt.label == "Empire Storage")
-- retag at the new place, move back: the newest tag wins over the stale table entry at the first place
click(find(menu().sub, "[x] All weapons"))     -- clears weapons
click(find(menu().sub, "[ ] All food & drink"))
sq.x = 10
expect("moved back: the retag wins, not whatever was once stored here", menu().label == "Empire Storage (All food & drink)")
-- a box tagged before this existed (table entry, no stamp) gets stamped on first sight
shelfObj.md.movableData = nil
tags["10|20|0|shelf"] = "Medical"
local legacy = menu()
expect("legacy box: tag kept", legacy.label == "Empire Storage (Medical)")
expect("legacy box: now carries a stamp so it can travel", shelfObj.md.movableData and shelfObj.md.movableData.empireStore.shelf.tag == "Medical")
-- the table entry lost (new save table) but the box remembers
tags["10|20|0|shelf"] = nil
expect("table entry lost: the box's own copy refills it", menu().label == "Empire Storage (Medical)" and tags["10|20|0|shelf"] == "Medical")
-- clearing removes the stamp as well
click(find(menu().sub, "-- Clear all --"))
local after = shelfObj.md.movableData.empireStore.shelf
expect("clear all removes the tag from the box's own copy too (PRIMARY is a separate mark and stays)", after and after.tag == nil and after.primary == true)

-- ================= 9. one shelf, one tag (King, 30 Nov 2026: "when i define a shelve it have halves... make it just the shelve") =================
-- a shelf two tiles wide: two objects of one sprite grid, each with its own container on its own tile
ArrayList = {new = function() local l = {items = {}}
  function l:add(x) self.items[#self.items + 1] = x end
  function l:size() return #self.items end
  function l:get(i) return self.items[i + 1] end
  return l end}
local function half(x)
  local o = {md = {}, sq = {getX = function() return x end, getY = function() return 40 end, getZ = function() return 0 end}}
  local c = {}
  function c:getParent() return o end
  function c:getType() return "shelves" end
  function o:getModData() return self.md end
  function o:getSquare() return self.sq end
  function o:getContainer() return c end
  function o:getContainerCount() return 1 end
  function o:getContainerByIndex() return c end
  function o:hasSpriteGrid() return true end
  function o:getSpriteGridObjectsExcludingSelf(l) l:add(self.mate); return l end
  o.c = c
  return o
end
local L, R = half(30), half(31)
L.mate, R.mate = R, L
local function menuOn(obj)
  local ctx = ISContextMenu:getNew()
  for _, h in ipairs(handlers.OnFillWorldObjectContextMenu or {}) do pcall(h, 0, ctx, {obj}, false) end
  for _, o in ipairs(ctx.opts) do if o.label:find("^Empire Storage") then return o end end
end
click(find(menuOn(L).sub, "[ ] All weapons"))
expect("9 tagging one half of a two-tile shelf tags both halves", tags["30|40|0|shelves"] ~= nil and tags["30|40|0|shelves"] == tags["31|40|0|shelves"])
expect("9 right-clicking the other half shows the same tag", menuOn(R).label == "Empire Storage (All weapons)")
click(find(menuOn(R).sub, "[ ] PRIMARY"))
expect("9 PRIMARY from the other half marks the whole shelf", prim["30|40|0|shelves"] == true and prim["31|40|0|shelves"] == true)
click(find(menuOn(R).sub, "-- Clear all --"))
expect("9 clearing from either half clears the whole shelf", tags["30|40|0|shelves"] == nil and tags["31|40|0|shelves"] == nil
  and menuOn(L).label == "Empire Storage")
-- a shelf tagged before this fix: one half only. The other half reads it.
tags["30|40|0|shelves"] = "Medical"
expect("9 a shelf tagged on one half before the fix: the other half reads that tag", menuOn(R).label == "Empire Storage (Medical)")
-- a lone box (no sprite grid) is unaffected
expect("9 a one-tile box still keeps its own tag only", tags["10|20|0|shelf"] == nil or tags["10|20|0|shelf"] ~= tags["30|40|0|shelves"])

-- ================= 10. Storage.homeFor: where EmpireQoL's crew files a new item (1 Dec 2026) =================
local x10 = 100
local function box10(ctype, cap, used, tag, primary)
  x10 = x10 + 1
  local x = x10
  local o = {md = {}, sq = {getX = function() return x end, getY = function() return 60 end, getZ = function() return 0 end}}
  local c = {name = ctype .. x}
  function c:getParent() return o end
  function c:getType() return ctype end
  function c:getEffectiveCapacity() return cap end
  function c:getCapacityWeight() return used or 0 end
  function o:getModData() return self.md end
  function o:getSquare() return self.sq end
  local key = x10 .. "|60|0|" .. ctype
  if tag then tags[key] = tag end
  if primary then prim[key] = true end
  return c
end
local function item10(cat, w)
  return setmetatable({}, {__index = function(_, k)
    if k == "getDisplayCategory" then return function() return cat end end
    if k == "getActualWeight" or k == "getWeight" then return function() return w end end
    return function() return nil end end})
end
local H = EmpireSortAll.storage.homeFor
local tyre, shirt = item10("VehicleMaintenance", 10), item10("Clothing", 0.5)
local fridge = box10("fridge", 100)
local full = box10("crate", 50, 45)
local foodBox = box10("crate", 50, 0, "DryFood")
local wide = box10("crate", 50, 0, "VehicleParts,Tools")
local narrow = box10("crate", 50, 0, "VehicleParts")
local plain = box10("crate", 50, 0)
expect("10 homeFor: the box tagged for its kind, the narrowest tag first (not the fridge, a full box or the food box)",
  H(tyre, {fridge, full, foodBox, wide, narrow, plain}, P) == narrow)
local narrowP = box10("shelves", 50, 0, "VehicleParts", true)
expect("10 homeFor: PRIMARY first among equal tags", H(tyre, {narrow, narrowP, plain}, P) == narrowP)
local narrowFull = box10("crate", 50, 42, "VehicleParts")
expect("10 homeFor: a tagged box without room is passed over for an untagged box with room",
  H(tyre, {fridge, narrowFull, foodBox, plain}, P) == plain)
expect("10 homeFor: no box with room (fridges and boxes tagged for other things never count): nil",
  H(tyre, {fridge, box10("freezer", 100), full, foodBox, narrowFull, box10("composter", 100)}, P) == nil)
local wardrobe = box10("wardrobe", 50, 0)
expect("10 homeFor: furniture that takes the kind on its own (a wardrobe for clothes) before a plain box, never for a tyre",
  H(shirt, {plain, wardrobe}, P) == wardrobe and H(tyre, {wardrobe, plain}, P) == plain)

realprint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then os.exit(1) end
