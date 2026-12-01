-- Mock test for 61_CrewGear.lua (30 Nov 2026): "Gear up the crew", with the real 54_CrewQoL.lua (its Arm the crew runs
-- first) and EmpireSortAll_Config.lua loaded too.
-- NPC Crew is a stand-in with the signatures of the installed mod (3.14.93.1):
--   Interact.WearClothing(z, fullType, loc, rec) -> true | false | nil (not commandable); pushes off the same location and
--     the ones exclusive with it, each through HandBackOrDrop into her bag (client/BanditsNPCInteract.lua ~6760)
--   Interact.WearBag(z, fullType, rec) -> true | false | nil; the old bag through HandBackOrDrop (~6699)
--   Interact.EquipWeapon(z, fullType, item) -> true, "melee" | true, slot (guns) | false, why | nil (~5025)
--   Interact.HandBackOrDrop(z, brain, type, cond, extra), LocationOf(item), IsBag(item), CaptureItemLook(item, brain),
--   BanditsNPC.CaptureWorn(item) -> rec, MayCommand(z), IsMine(brain), Usable(item), ResolvedProgram(brain),
--   Persistence.Record/OldGen/ManifestRoom, Storage.TellServerRemoved, BanditCompatibility.InstanceItem(type).
-- Body locations are objects (B42); BodyLocations.getGroup("Human"):isExclusive(a, b) says which push each other off.
-- Run: node tests/chores/runner.js EmpireQoL/42/media/lua/client/61_CrewGear.lua tests/chores/crewgear_test.lua \
--          EmpireQoL/42/media/lua/client/54_CrewQoL.lua EmpireSortAll/42/media/lua/client/EmpireSortAll_Config.lua
local NOW = 0
function getTimestampMs() return NOW end
local lines = {}
local realprint = print
function print(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end; lines[#lines + 1] = table.concat(t, " ") end
local function lastLine(pat) for i = #lines, 1, -1 do if lines[i]:find(pat, 1, true) then return lines[i] end end return nil end
local n, fails = 0, 0
local function expect(name, c) n = n + 1; if c then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name) end end
local halos = {}
HaloTextHelper = {addTextWithArrow = function(_, m, _, _, col) halos[#halos + 1] = {msg = m, col = col} end,
  getColorRed = function() return "red" end, getColorGreen = function() return "green" end}
local function lastHalo() return halos[#halos] or {msg = "", col = nil} end
function instanceof(o, cls) return type(o) == "table" and o.cls == cls end
local mp = false
function isClient() return mp end
local seq = {}   -- the order of NPC Crew calls and crate removals

-- ---- body locations ----
local LOC = {}
local function locObj(id) if not id then return nil end local o = LOC[id]; if not o then o = {id = id}; LOC[id] = o end; return o end
local EXCL = {["FullHat|Hat"] = true, ["FullHat|Mask"] = true}
local function exclusive(a, b) return EXCL[a .. "|" .. b] == true or EXCL[b .. "|" .. a] == true end
BodyLocations = {getGroup = function(name)
  if name ~= "Human" then return nil end
  return {indexOf = function(_, o) return (type(o) == "table" and o.id) and 0 or -1 end,
          isExclusive = function(_, a, b) return exclusive(a.id, b.id) end}
end}

-- ---- item types ----
local TYPES = {
  ["Base.Hat_RiotHelmet"]    = {cloth = true, loc = "FullHat", bite = 80, scratch = 100, parts = 1},                 -- 180
  ["Base.Hat_ArmyHelmet"]    = {cloth = true, loc = "Hat", bite = 40, scratch = 60, parts = 1},                      -- 100
  ["Base.Hat_Bike"]          = {cloth = true, loc = "Hat", bite = 10, scratch = 20, parts = 1},                      -- 30
  ["Base.Hat_Cap"]           = {cloth = true, loc = "Hat", scratch = 5, parts = 1},                                  -- 5: not armour
  ["Base.Hat_GasMask"]       = {cloth = true, loc = "Mask", bite = 5, scratch = 15, parts = 1},                      -- 20
  ["Base.Vest_BulletArmy"]   = {cloth = true, loc = "TorsoExtraVestBullet", bite = 30, scratch = 55, bullet = 80, parts = 4},  -- 660
  ["Base.Vest_BulletPolice"] = {cloth = true, loc = "TorsoExtraVestBullet", bite = 20, scratch = 40, bullet = 60, parts = 4},  -- 480
  ["Base.Vest_Cursed"]       = {cloth = true, loc = "TorsoExtraVestBullet", bite = 50, scratch = 70, bullet = 80, parts = 4},  -- 800
  ["Base.Jacket_Leather"]    = {cloth = true, loc = "Jacket", bite = 15, scratch = 25, parts = 6},                   -- 240
  ["Base.Jacket_Padded"]     = {cloth = true, loc = "Jacket", bite = 10, scratch = 20, parts = 6},                   -- 180
  ["Base.Necklace_Gold"]     = {cloth = true, loc = "Neck", parts = 1},                                              -- 0
  ["Base.Gloves_Leather"]    = {cloth = true, loc = "Hands", bite = 5, scratch = 10, parts = 2},                     -- 30
  ["Base.Bag_ALICEpack"]     = {bagcap = 28, equip = "Back"},
  ["Base.Bag_BigHikingBag"]  = {bagcap = 24, equip = "Back"},
  ["Base.Bag_DuffelBag"]     = {bagcap = 18, equip = "Back"},
  ["Base.Bag_Schoolbag"]     = {bagcap = 10, equip = "Back"},
  ["Base.Bag_FannyPack"]     = {bagcap = 2, equip = "FannyPackFront"},
  ["Base.Bag_Cursed"]        = {bagcap = 40, equip = "Back"},
  ["Base.Toolbox"]           = {bagcap = 30},                                                                         -- not wearable
  ["Base.Katana"]            = {melee = true, mn = 2, mx = 3.5},
  ["Base.Machete"]           = {melee = true, mn = 1.5, mx = 2.5},   -- 2.0
  ["Base.Axe"]               = {melee = true, mn = 0.8, mx = 2.0},   -- 1.4
  ["Base.BaseballBat"]       = {melee = true, mn = 0.8, mx = 1.2},   -- 1.0
  ["Base.Crowbar"]           = {melee = true, mn = 0.6, mx = 1.2},   -- 0.9
  ["Base.KitchenKnife"]      = {melee = true, mn = 0.3, mx = 0.7},   -- 0.5: not solid
  ["Base.Sledgehammer"]      = {melee = true, mn = 2, mx = 4},       -- never
  ["Base.Spear_Cursed"]      = {melee = true, mn = 3, mx = 5},
  ["Base.Apple"]             = {},
}

-- ---- items, containers ----
local function list(t) return {size = function() return #t end, get = function(_, i) return t[i + 1] end} end
local container
local Item = {}; Item.__index = Item
function Item:getFullType() return self.ft end
function Item:getDisplayName() return self.ft end
function Item:getName() return self.ft end
function Item:isFavorite() return self.fav == true end
function Item:getContainer() return self.container end
function Item:getCurrentAmmoCount() return self.ammo or 0 end
function Item:isRanged() return self.ranged == true end
function Item:getMagazineType() return self.mag end
function Item:getAmmoType() if not self.round then return nil end local r = self.round; return {getItemKey = function() return r end} end
function Item:IsClothing() return self.cloth == true end
function Item:IsInventoryContainer() return self.bagcap ~= nil end
function Item:IsWeapon() return self.cls == "HandWeapon" end
function Item:getBodyLocation() if self.cloth then return locObj(self.loc) end return nil end
function Item:canBeEquipped() return locObj(self.equip) end
function Item:getBiteDefense() return self.bite or 0 end
function Item:getScratchDefense() return self.scratch or 0 end
function Item:getBulletDefense() return self.bullet or 0 end
function Item:getCoveredParts() local k = self.parts or 1; return {size = function() return k end} end
function Item:getHolesNumber() return self.holes or 0 end
function Item:getCondition() return self.cond or 10 end
function Item:getConditionMax() return 10 end
function Item:isBroken() return self.broken == true end
function Item:getWetness() return self.wet or 0 end
function Item:getBloodlevel() return self.blood or 0 end   -- 0..100 here; the mod also takes 0..1
function Item:getMinDamage() return self.mn or 0 end
function Item:getMaxDamage() return self.mx or 0 end
function Item:getInventory() return self.inner end
function Item:getVisual() return nil end
local function make(ft, o)
  local it = {}
  for k, v in pairs(TYPES[ft] or {}) do it[k] = v end
  for k, v in pairs(o or {}) do it[k] = v end
  it.ft = ft
  if it.melee then it.cls = "HandWeapon" end
  setmetatable(it, Item)
  if it.bagcap then it.inner = container("bag", 0, 0, 0); it.inner.cap = it.bagcap end
  return it
end
local scanned = {}
container = function(ctype, x, y, z)
  local c = {items = {}, ctype = ctype, x = x, y = y, z = z or 0, cap = 50}
  function c:getItems() scanned[self] = (scanned[self] or 0) + 1; return list(self.items) end
  function c:getType() return self.ctype end
  function c:getEffectiveCapacity() return self.cap end
  function c:getCapacity() return self.cap end
  function c:hasRoomFor(_, _) return not self.full end
  function c:Remove(it)
    for i, v in ipairs(self.items) do if v == it then
      table.remove(self.items, i); it.container = nil
      if self.ctype ~= "npcinv" and self.ctype ~= "bag" then seq[#seq + 1] = "remove " .. it.ft end
      return end end
  end
  function c:AddItem(it) if it.container then it.container:Remove(it) end self.items[#self.items + 1] = it; it.container = self; return it end
  return c
end
local function put(c, ft, o) local it = make(ft, o); c:AddItem(it); return it end
local function countIn(c, ft) local k = 0; for _, it in ipairs(c.items) do if it.ft == ft then k = k + 1 end end; return k end
local function find(c, ft) for _, it in ipairs(c.items) do if it.ft == ft then return it end end return nil end

-- ---- the player ----
local P = {x = 30, y = 30, z = 0}
function P:getX() return self.x end function P:getY() return self.y end function P:getZ() return self.z end
function P:getPlayerNum() return 0 end
function P:getPrimaryHandItem() return nil end
function P:getSecondaryHandItem() return nil end
function getSpecificPlayer() return P end
function getPlayerHotbar() return {attachedItems = {}} end

-- ---- item scripts (54's gun lookups, our gun names) ----
local SCRIPTS = {["Base.Pistol"] = {ranged = true, dmg = 0.6, name = "M9 Pistol"}, ["Base.Bullets9mm"] = {dmg = 0, name = "9mm Rounds"}}
function getScriptManager() return {FindItem = function(_, ft) local s = SCRIPTS[ft]; if not s then return nil end
  return {isRanged = function() return s.ranged == true end, getMaxDamage = function() return s.dmg end, getDisplayName = function() return s.name end} end} end

-- ---- NPC Crew stand-in ----
local zone = {name = "base zone"}            -- the crew base area: x,y in [0,60), floor 0
local REFUSE = {["Base.Vest_Cursed"] = true, ["Base.Bag_Cursed"] = true, ["Base.Spear_Cursed"] = true}
local worn, handBacks, records, told = {}, {}, {}, 0
BanditBrain = {Get = function(z) return z.brain end}
BanditCompatibility = {InstanceItem = function(ft) if TYPES[ft] then return make(ft) end return nil end}
local function mayCommand(z) return z.brain.noCommand ~= true end
BanditsNPC = {
  Storage = {TellServerRemoved = function(c, it) told = told + 1; seq[#seq + 1] = "told " .. it.ft end},
  Base = {SiteNear = function() return {x = 100, y = 100, z = 0} end, Zone = function(site) return site and zone or nil end},
  Zones = {Contains = function(zn, x, y, z) return zn == zone and x >= 0 and x < 60 and y >= 0 and y < 60 and z == 0 end},
  IsMine = function(b) return b.mine == true end,
  MayCommand = mayCommand,
  Usable = function(it) return not it.broken and it:getCondition() > 0 end,
  ResolvedProgram = function(b) return b.prog end,
  AMMO_BOXES = {},
  CaptureWorn = function(it) worn[#worn + 1] = it; seq[#seq + 1] = "worn " .. it.ft; return {wr = 1, t = it.ft, c = it:getCondition()} end,
  Persistence = {ManifestRoom = function() return 100 end, OldGen = function(z, b) return b.oldgen == true end,
    Record = function(z) records[z.brain.fullname] = (records[z.brain.fullname] or 0) + 1; seq[#seq + 1] = "record " .. z.brain.fullname end},
}
local I = {}
BanditsNPC.Interact = I
function I.LocationOf(it)
  local l = nil
  if it:IsClothing() or it:IsInventoryContainer() then l = it:getBodyLocation() end
  if l == nil then l = it:canBeEquipped() end
  return l and l.id or nil
end
function I.IsBag(it) return it:IsInventoryContainer() == true end
function I.CaptureItemLook(it, brain) seq[#seq + 1] = "look " .. it.ft; brain.npcClothVar = brain.npcClothVar or {}; brain.npcClothVar[it.ft] = {} end
function I.HandBackOrDrop(z, brain, prevType, cond, extra)
  local it = make(prevType, {cond = cond})
  z.inv:AddItem(it)
  handBacks[#handBacks + 1] = {who = brain.fullname, ft = prevType, cond = cond}
  seq[#seq + 1] = "handback " .. prevType
  return it
end
function I.WearClothing(z, ft, loc, rec)
  if not mayCommand(z) then return nil end
  seq[#seq + 1] = "wear " .. ft
  if REFUSE[ft] then return false end
  local b = BanditBrain.Get(z)
  b.clothing = b.clothing or {}
  local out = {}
  for l, prev in pairs(b.clothing) do if prev and (l == loc or exclusive(l, loc)) then out[#out + 1] = l end end
  for _, l in ipairs(out) do
    local pr = type(b.wornRec) == "table" and b.wornRec[l] or nil
    I.HandBackOrDrop(z, b, b.clothing[l], pr and pr.c, pr)
    b.clothing[l] = nil
    if type(b.wornRec) == "table" then b.wornRec[l] = nil end
  end
  b.clothing[loc] = ft
  b.wornRec = b.wornRec or {}; b.wornRec[loc] = rec
  return true
end
function I.WearBag(z, ft, rec)
  if not mayCommand(z) then return nil end
  seq[#seq + 1] = "wearbag " .. ft
  if REFUSE[ft] then return false end
  local b = BanditBrain.Get(z)
  if b.bag and b.bag.name then I.HandBackOrDrop(z, b, b.bag.name, nil, nil) end
  b.bag = {name = ft}
  return true
end
local SLOT = {["Base.Pistol"] = "secondary"}
local MAGROUND = {["Base.9mmClip"] = "Base.Bullets9mm"}
function I.EquipWeapon(z, ft, it)
  if not mayCommand(z) then return nil end
  seq[#seq + 1] = "equip " .. ft
  if REFUSE[ft] then return false, "broken" end
  local b = z.brain
  if it.ranged then
    local spec = it.mag and {name = ft, type = "mag", magName = it.mag, magSize = 15} or {name = ft, type = "nomag", ammoName = it.round}
    local slot = SLOT[ft] or "primary"
    b.weapons[slot] = spec
    return true, slot
  end
  b.weapons.melee = ft
  b.npcMeleeState = {t = ft, c = it:getCondition()}
  return true, "melee"
end
function I.SyncAmmo() return 0 end
function I.RoundNameFor(w) if w.type == "nomag" then return w.ammoName end return MAGROUND[w.magName] end
function I.HandoverBusy(z, b) return b.busy == true end
function I.UbMode() return false end
function I.SetKeepFetch() return true, "set" end
function I.SetAutoRefill(z, on) z.brain.autoRefill = on; return true end
BanditsNPCDialogWindow = {giveToCompanion = function(self, it) self.zombie.inv:AddItem(it); return it end}

-- ---- Empire stand-ins ----
local heldSet = {}
EmpireAutoChores = {isHeld = function(it) return heldSet[it] == true end}
local CONTS = {}
local inBase, invalidated = true, 0
local function index(cs)
  local by = {}
  for _, c in ipairs(cs) do for _, it in ipairs(c.items) do
    local r = by[it.ft]; if not r then r = {count = 0, containers = {}, seen = {}}; by[it.ft] = r end
    r.count = r.count + 1; if not r.seen[c] then r.seen[c] = true; r.containers[#r.containers + 1] = c end end end
  return by
end
EmpireBaseCache = {get = function() if not inBase then return nil end return {base = {name = "Home"}, byType = index(CONTS), containers = CONTS} end,
  invalidate = function() invalidated = invalidated + 1 end}

assert(load(SRC3, "EmpireSortAll_Config"))()
assert(load(SRC2, "54_CrewQoL"))()
assert(load(SRC, "61_CrewGear"))()
expect("load line printed", lastLine("[EmpireQoL] Crew gear loaded") ~= nil)
expect("global for the Empire menu; not ready before NPC Crew's body caches exist", type(EmpireQoL_CrewGearUp) == "function"
  and EmpireCrewGear.ready() == false)

-- =========================== the base ===========================
local wardrobe = container("wardrobe", 10, 10)
local riot1 = put(wardrobe, "Base.Hat_RiotHelmet")
local riot2 = put(wardrobe, "Base.Hat_RiotHelmet", {cond = 5})
put(wardrobe, "Base.Hat_ArmyHelmet"); put(wardrobe, "Base.Hat_ArmyHelmet")
local favHelmet = put(wardrobe, "Base.Hat_ArmyHelmet", {fav = true})
put(wardrobe, "Base.Hat_Bike", {cond = 0, broken = true})
put(wardrobe, "Base.Hat_Cap")
local armyVest = put(wardrobe, "Base.Vest_BulletArmy")
put(wardrobe, "Base.Vest_BulletPolice", {wet = 80})
put(wardrobe, "Base.Vest_BulletPolice", {blood = 80})
local policeVest = put(wardrobe, "Base.Vest_BulletPolice")
local leather = put(wardrobe, "Base.Jacket_Leather")
local holed = put(wardrobe, "Base.Jacket_Leather", {holes = 3})
put(wardrobe, "Base.Necklace_Gold")
put(wardrobe, "Base.Gloves_Leather")
local heldGloves = put(wardrobe, "Base.Gloves_Leather"); heldSet[heldGloves] = true
local closet = container("closet", 11, 10)
local alice = put(closet, "Base.Bag_ALICEpack"); alice.inner:AddItem(make("Base.Apple"))
local hiking = put(closet, "Base.Bag_BigHikingBag")
local duffel = put(closet, "Base.Bag_DuffelBag")
put(closet, "Base.Bag_Schoolbag", {fav = true})
local fanny = put(closet, "Base.Bag_FannyPack")
put(closet, "Base.Toolbox")
local rack = container("rack", 12, 10)
put(rack, "Base.Katana", {fav = true})
local machete1 = put(rack, "Base.Machete")
local machete2 = put(rack, "Base.Machete")
local axe = put(rack, "Base.Axe")
put(rack, "Base.KitchenKnife"); put(rack, "Base.Sledgehammer")
put(rack, "Base.Crowbar", {cond = 0, broken = true})
local gunbox = container("crate", 5, 5)
put(gunbox, "Base.Pistol", {cls = "HandWeapon", ranged = true, round = "Base.Bullets9mm", mag = "Base.9mmClip"})
local ammobox = container("crate", 6, 5)
for _ = 1, 30 do put(ammobox, "Base.Bullets9mm") end
local pantry = container("pantry", 13, 10)
for _ = 1, 5 do put(pantry, "Base.Apple") end
CONTS = {wardrobe, closet, rack, gunbox, ammobox, pantry}

-- =========================== the crew ===========================
BanditZombie = {CacheLightB = {}, Cache = {}}
local function npc(id, name, d, o)
  o = o or {}
  local b = {fullname = name, mine = o.mine ~= false, weapons = o.weapons or {melee = "Base.BareHands"}, clothing = o.clothing or {},
    wornRec = o.wornRec, bag = o.bag, prog = o.prog, npcMeleeState = o.ms, busy = o.busy, oldgen = o.oldgen, noCommand = o.noCommand}
  local z = {brain = b, inv = container("npcinv", 0, 0, 0)}
  function z:getX() return P.x + d end function z:getY() return P.y end function z:getZ() return 0 end
  function z:isDead() return o.dead == true end
  function z:getInventory() return self.inv end
  BanditZombie.CacheLightB[id] = {brain = b}; BanditZombie.Cache[id] = z
  return z
end
local anna = npc(1, "Anna", 5)
expect("ready once NPC Crew is up", EmpireCrewGear.ready() == true)
local ben = npc(2, "Ben", 10, {clothing = {Hat = "Base.Hat_Bike", Mask = "Base.Hat_GasMask", Jacket = "Base.Jacket_Padded"},
  wornRec = {Hat = {wr = 1, t = "Base.Hat_Bike", c = 10}}, bag = {name = "Base.Bag_Schoolbag"},
  weapons = {melee = "Base.BaseballBat", primary = {name = "Base.HuntingRifle", type = "nomag"}}, ms = {t = "Base.BaseballBat", c = 7}})
local cara = npc(3, "Cara", 11, {prog = "NPCForest", clothing = {TorsoExtraVestBullet = "Base.Vest_BulletArmy"},
  wornRec = {TorsoExtraVestBullet = {wr = 1, t = "Base.Vest_BulletArmy", c = 10}}})
local dan = npc(4, "Dan", 12, {clothing = {Hat = "Base.Hat_ArmyHelmet"}, wornRec = {Hat = {wr = 1, t = "Base.Hat_ArmyHelmet", c = 9}},
  bag = {name = "Base.Bag_Schoolbag"}, weapons = {melee = "Base.Crowbar"}, ms = {t = "Base.Crowbar", c = 10}})
local ivy = npc(5, "Ivy", 20, {busy = true})
local jo = npc(6, "Jo", 22, {oldgen = true})
local kim = npc(7, "Kim", 24, {noCommand = true})
local gus = npc(8, "Gus", 3, {mine = false})
local hal = npc(9, "Hal", 300)
local lu = npc(10, "Lu", 26, {dead = true})

local function noDup(t) local s = {}; for _, v in ipairs(t) do if s[v] then return false end s[v] = true end return true end
local function pos(what) for i, v in ipairs(seq) do if v == what then return i end end return nil end
local function before(a, b) local i, j = pos(a), pos(b); return i ~= nil and j ~= nil and i < j end
local function empty(t) for _ in pairs(t) do return false end return true end

-- =========================== press 1 ===========================
halos = {}
local geared, tot = EmpireQoL_CrewGearUp(P)
local A, Bn, C, D = anna.brain, ben.brain, cara.brain, dan.brain
expect("1 gears 4 crew", geared == 4)
expect("1 the arm step ran first: Anna got the spare pistol", type(A.weapons.secondary) == "table" and A.weapons.secondary.name == "Base.Pistol"
  and countIn(gunbox, "Base.Pistol") == 0 and pos("equip Base.Pistol") ~= nil and pos("equip Base.Pistol") < pos("look Base.Vest_BulletArmy"))
expect("1 one halo for the whole click (Arm the crew's halo folded in)", #halos == 1
  and halos[1].msg == "Geared 4 crew: 8 armour, 3 bags, 3 weapons, 1 gun" and halos[1].col == "green")
expect("1 Anna: the best piece per slot (army vest, whole leather jacket, the good riot helmet, gloves)",
  A.clothing.TorsoExtraVestBullet == "Base.Vest_BulletArmy" and A.clothing.Jacket == "Base.Jacket_Leather"
  and A.clothing.FullHat == "Base.Hat_RiotHelmet" and A.wornRec.FullHat.c == 10 and A.clothing.Hands == "Base.Gloves_Leather"
  and armyVest.container == nil and leather.container == nil and riot1.container == nil)
expect("1 Anna: no army helmet over her riot helmet (it would push off more protection)", A.clothing.Hat == nil)
expect("1 a visual-only accessory and a 5-point cap are not worth a slot", A.clothing.Neck == nil and countIn(wardrobe, "Base.Necklace_Gold") == 1
  and countIn(wardrobe, "Base.Hat_Cap") == 1)
expect("1 Anna: the biggest EMPTY bag (the fuller ALICE pack and the toolbox stay)", A.bag and A.bag.name == "Base.Bag_BigHikingBag"
  and alice.container == closet and countIn(closet, "Base.Toolbox") == 1 and hiking.container == nil)
expect("1 Anna: a solid melee weapon when she had none (the favourite katana stays)", A.weapons.melee == "Base.Machete"
  and countIn(rack, "Base.Katana") == 1)
expect("1 the exact NPC Crew order per piece: look, worn record, wear, out of the crate, server told",
  before("look Base.Vest_BulletArmy", "worn Base.Vest_BulletArmy") and before("worn Base.Vest_BulletArmy", "wear Base.Vest_BulletArmy")
  and before("wear Base.Vest_BulletArmy", "remove Base.Vest_BulletArmy") and before("remove Base.Vest_BulletArmy", "told Base.Vest_BulletArmy")
  and before("wearbag Base.Bag_BigHikingBag", "remove Base.Bag_BigHikingBag") and before("equip Base.Machete", "remove Base.Machete"))
expect("1 Ben: the second riot helmet beats his bike helmet + gas mask together; both pushed off and back in the wardrobe",
  Bn.clothing.FullHat == "Base.Hat_RiotHelmet" and Bn.clothing.Hat == nil and Bn.clothing.Mask == nil and riot2.container == nil
  and countIn(wardrobe, "Base.Hat_GasMask") == 1 and #ben.inv.items == 0
  and (function() for _, it in ipairs(wardrobe.items) do if it.ft == "Base.Hat_Bike" and not it.broken then return true end end return false end)())
expect("1 Ben: the clean police vest (the wet one and the bloody one stay)", Bn.clothing.TorsoExtraVestBullet == "Base.Vest_BulletPolice"
  and policeVest.container == nil and countIn(wardrobe, "Base.Vest_BulletPolice") == 2)
expect("1 Ben: a holed leather jacket is not better than his padded one", Bn.clothing.Jacket == "Base.Jacket_Padded")
expect("1 Ben: duffel over his schoolbag, the schoolbag back in the closet", Bn.bag.name == "Base.Bag_DuffelBag" and duffel.container == nil
  and countIn(closet, "Base.Bag_Schoolbag") == 2)
expect("1 Ben: a clearly better melee (machete over his worn bat); the bat comes back with its condition",
  Bn.weapons.melee == "Base.Machete" and machete2.container == nil and before("equip Base.Machete", "handback Base.BaseballBat")
  and find(rack, "Base.BaseballBat") ~= nil and find(rack, "Base.BaseballBat").cond == 7)
expect("1 Ben: his gun is untouched, one Record for his changes", Bn.weapons.primary.name == "Base.HuntingRifle" and records["Ben"] == 1)
expect("1 no item went to two people", noDup(worn) and riot1.container == nil and riot2.container == nil
  and A.wornRec.FullHat ~= Bn.wornRec.FullHat)
expect("1 Cara (forester): the holed jacket and an army helmet; her melee slot is left to her job", C.clothing.Jacket == "Base.Jacket_Leather"
  and holed.container == nil and C.clothing.Hat == "Base.Hat_ArmyHelmet" and C.weapons.melee == "Base.BareHands"
  and lastLine("Cara: got") and lastLine("Cara: got"):find("left to the job (NPCForest)", 1, true) ~= nil)
expect("1 Cara: her own army vest is not swapped for a worse one; the fanny pack beats no bag", C.clothing.TorsoExtraVestBullet == "Base.Vest_BulletArmy"
  and C.bag and C.bag.name == "Base.Bag_FannyPack" and fanny.container == nil)
expect("1 Dan: a spare army helmet is not clearly better than his own at 90% (margin), so nothing at that slot",
  D.clothing.Hat == "Base.Hat_ArmyHelmet" and D.wornRec.Hat.c == 9 and countIn(wardrobe, "Base.Hat_ArmyHelmet") == 2)
expect("1 Dan: the axe clearly beats his crowbar; the crowbar goes back to the rack", D.weapons.melee == "Base.Axe" and axe.container == nil
  and countIn(rack, "Base.Crowbar") == 2)
expect("1 Dan: a fanny pack would not beat his schoolbag (and Cara had it)", D.bag.name == "Base.Bag_Schoolbag")
expect("1 favourites, held, broken and never-melee items stay", favHelmet.container == wardrobe and heldGloves.container == wardrobe
  and countIn(closet, "Base.Bag_Schoolbag") == 2 and countIn(rack, "Base.Sledgehammer") == 1 and countIn(rack, "Base.KitchenKnife") == 1)
expect("1 skipped: busy, old body, not commandable; not mine, far and dead untouched",
  empty(ivy.brain.clothing) and empty(jo.brain.clothing) and empty(kim.brain.clothing) and empty(gus.brain.clothing)
  and empty(hal.brain.clothing) and empty(lu.brain.clothing) and ivy.brain.weapons.melee == "Base.BareHands"
  and lastLine("Ivy: nothing new; skipped: hand-over in flight") ~= nil and lastLine("Jo: nothing new; skipped: old body") ~= nil
  and lastLine("Kim: nothing new; skipped: not yours to command") ~= nil and lastLine("Gus:") == nil and lastLine("Hal:") == nil
  and lastLine("Lu:") == nil)
expect("1 one console line per member, with what she got", lastLine("Anna: got 7; gun Base.Pistol (Arm the crew); wore Base.Vest_BulletArmy") ~= nil
  and lastLine("Ben: got 4;") ~= nil and lastLine("Ben: got 4;"):find("4 old pieces back in the crate", 1, true) ~= nil
  and lastLine("Dan: got 1;") ~= nil and lastLine("geared 4 of 7 crew: armour 8, bags 3, melee 3, guns 1; old pieces back in crates 5; skipped 3") ~= nil)
expect("1 base index refreshed", invalidated >= 1 and tot.back == 5)

-- =========================== press 2 and 3 ===========================
local p1scans = scanned[pantry] or 0
halos = {}
local g2 = EmpireQoL_CrewGearUp(P)
expect("2 the pieces handed back are spares now: Cara gets Ben's gas mask and schoolbag", g2 == 1 and C.clothing.Mask == "Base.Hat_GasMask"
  and C.bag.name == "Base.Bag_Schoolbag" and countIn(closet, "Base.Bag_FannyPack") == 1
  and lastHalo().msg == "Geared Cara (Base.Hat_GasMask, Base.Bag_Schoolbag)" and #halos == 1)
expect("2 nobody else changes", A.clothing.Hat == nil and A.clothing.Mask == nil and D.clothing.Mask == nil and Bn.bag.name == "Base.Bag_DuffelBag")
expect("2 types are classified once: a box holding none of ours is not walked again", p1scans == 1 and (scanned[pantry] or 0) == 1)
local w2 = #worn
local g3 = EmpireQoL_CrewGearUp(P)
expect("3 nothing left to improve: says so, touches nothing", g3 == 0 and #worn == w2 and lastHalo().msg == "The crew already have the best gear here"
  and lastHalo().col == "green")

-- =========================== refusals, a full crate ===========================
BanditZombie.CacheLightB, BanditZombie.Cache = {}, {}
local mo = npc(20, "Mo", 6)
local cursed = container("crate", 14, 10)
local cv, cb, cs = put(cursed, "Base.Vest_Cursed"), put(cursed, "Base.Bag_Cursed"), put(cursed, "Base.Spear_Cursed")
CONTS = {cursed}
halos = {}
local g4 = EmpireQoL_CrewGearUp(P)
expect("R NPC Crew refusing the vest, the bag and the weapon leaves all three in their crate", g4 == 0
  and cv.container == cursed and cb.container == cursed and cs.container == cursed and empty(mo.brain.clothing) and mo.brain.bag == nil
  and mo.brain.weapons.melee == "Base.BareHands" and pos("wear Base.Vest_Cursed") and pos("wearbag Base.Bag_Cursed") and pos("equip Base.Spear_Cursed"))
expect("R says why", lastHalo().msg == "NPC Crew would not take the spare gear" and lastHalo().col == "red"
  and lastLine("Mo: nothing new;"):find("NPC Crew would not put on Base.Vest_Cursed", 1, true) ~= nil
  and lastLine("Mo: nothing new;"):find("NPC Crew would not equip Base.Spear_Cursed (broken)", 1, true) ~= nil)
local fullbox = container("crate", 15, 10); fullbox.full = true
local newVest = put(fullbox, "Base.Vest_BulletArmy")
mo.brain.clothing = {TorsoExtraVestBullet = "Base.Vest_BulletPolice"}
mo.brain.wornRec = {TorsoExtraVestBullet = {wr = 1, t = "Base.Vest_BulletPolice", c = 10}}
CONTS = {fullbox}
local g5 = EmpireQoL_CrewGearUp(P)
expect("R a full crate: the new vest goes on, the old one stays in her bag", g5 == 1 and mo.brain.clothing.TorsoExtraVestBullet == "Base.Vest_BulletArmy"
  and newVest.container == nil and countIn(mo.inv, "Base.Vest_BulletPolice") == 1
  and lastLine("Mo: got 1;"):find("1 old piece stayed in the bag (crate full)", 1, true) ~= nil)

-- a crate whose removal does nothing (the item stays after NPC Crew said yes): still only one person gets it
BanditZombie.CacheLightB, BanditZombie.Cache = {}, {}
local pia, quin = npc(21, "Pia", 4), npc(22, "Quin", 7)
local stuck = container("crate", 16, 10)
local stuckGloves = put(stuck, "Base.Gloves_Leather")
function stuck:Remove() end
CONTS = {stuck}
local wornBefore = #worn
EmpireQoL_CrewGearUp(P)
expect("U never the same item to two people, even when it does not leave its crate", pia.brain.clothing.Hands == "Base.Gloves_Leather"
  and quin.brain.clothing.Hands == nil and #worn == wornBefore + 1 and worn[#worn] == stuckGloves)
BanditZombie.CacheLightB, BanditZombie.Cache = {[20] = {brain = mo.brain}}, {[20] = mo}
CONTS = {fullbox}

-- =========================== refusals by Empire ===========================
put(fullbox, "Base.Hat_RiotHelmet")
mp = true
local s1 = #seq
expect("M multiplayer: does nothing, says single player only", EmpireQoL_CrewGearUp(P) == nil and #seq == s1
  and lastHalo().msg == "Gear up the crew works in single player only" and lastHalo().col == "red")
mp = false
inBase = false
expect("M outside the base: asks to stand in it", EmpireQoL_CrewGearUp(P) == nil and lastHalo().msg == "Stand in your base first")
inBase = true
local saveWear = I.WearClothing
I.WearClothing = nil
expect("M NPC Crew wear missing: ready() false, quiet halo", EmpireCrewGear.ready() == false and EmpireQoL_CrewGearUp(P) == nil
  and lastHalo().msg == "NPC Crew's wear and equip aren't available")
I.WearClothing = saveWear
local saveArm = EmpireCrewQoL.armCrew
EmpireCrewQoL.armCrew = nil
expect("M without Arm the crew it still gears up", EmpireQoL_CrewGearUp(P) == 1 and mo.brain.clothing.FullHat == "Base.Hat_RiotHelmet"
  and lastLine("arm step not run: Arm the crew isn't loaded") ~= nil)
EmpireCrewQoL.armCrew = saveArm
BanditZombie.CacheLightB, BanditZombie.Cache = {}, {}
expect("M nobody near: says so", EmpireQoL_CrewGearUp(P) == 0 and lastHalo().msg == "No crew near the base")
expect("M the halo helper is restored after the muted arm step", HaloTextHelper.addTextWithArrow ~= nil and #halos > 0
  and (function() local k = #halos; HaloTextHelper.addTextWithArrow(P, "x", "", false, "green"); return #halos == k + 1 end)())

realprint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then os.exit(1) end
