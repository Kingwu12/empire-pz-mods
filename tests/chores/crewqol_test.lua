-- Mock test for 54_CrewQoL.lua (29 Nov 2026): "Label my boxes for the crew" and "Arm the crew", with the real
-- EmpireSortAll_Config.lua loaded too (its crew job-crate lookup is what Label asks for ingredient crates).
-- NPC Crew is a stand-in with the signatures of the installed mod: St.SetManual(site, key, cat) -> true | false, why,
-- St.TileConflict(site, key, cat) -> clashing cat | nil, St.AddressOf(cont) -> {x,y,z,idx}, St.CatResolver(site) -> fn,
-- R.Sites()/R.KeyFor, Base.SiteNear/Zone, Zones.Contains, Interact.EquipWeapon(z, fullType, item) -> true, slot | false, why,
-- BanditsNPCDialogWindow.giveToCompanion(self, item, ctx) -> item | nil, why (SP: AddItem moves the item), SyncAmmo,
-- RoundNameFor, SetKeepFetch(z, ft, on, name, qty, mag), SetAutoRefill, Persistence.ManifestRoom/OldGen/Record.
-- Every SetManual replaces the stored site with a copy (R.ApplySite's wireCopy), so a stale site table is caught.
-- Item / container / script calls are the verified jar and vanilla ones.
-- Run: node tests/chores/runner.js EmpireQoL/42/media/lua/client/54_CrewQoL.lua tests/chores/crewqol_test.lua \
--          EmpireSortAll/42/media/lua/client/EmpireSortAll_Config.lua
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

-- ---- items, containers ----
local function list(t) return {size = function() return #t end, get = function(_, i) return t[i + 1] end} end
local Item = {}; Item.__index = Item
function Item:getFullType() return self.ft end
function Item:getDisplayName() return self.name or self.ft end
function Item:isFavorite() return self.fav == true end
function Item:getContainer() return self.container end
function Item:getCurrentAmmoCount() return self.ammo or 0 end
function Item:isRanged() return self.ranged == true end
function Item:getMagazineType() return self.mag end
function Item:getAmmoType() if not self.round then return nil end local r = self.round; return {getItemKey = function() return r end} end
local function item(ft, o) o = o or {}; o.ft = ft; return setmetatable(o, Item) end
local function container(ctype, x, y, z, idx)
  local c = {items = {}, ctype = ctype, x = x, y = y, z = z or 0, idx = idx or 1}
  local sq = {getX = function() return x end, getY = function() return y end, getZ = function() return z or 0 end}
  local obj = {getSquare = function() return sq end, getModData = function() return {} end}
  function c:getItems() return list(self.items) end
  function c:getType() return self.ctype end
  function c:getAcceptItemFunction() return nil end
  function c:getParent() return obj end
  function c:Remove(it) for i, v in ipairs(self.items) do if v == it then table.remove(self.items, i); it.container = nil; return end end end
  function c:AddItem(it) if it.container then it.container:Remove(it) end self.items[#self.items + 1] = it; it.container = self; return it end
  return c
end
local function fill(c, ft, k, o) for _ = 1, k do local it = item(ft, o and {fav = o.fav, ammo = o.ammo, round = o.round, mag = o.mag, cls = o.cls, ranged = o.ranged} or nil); c:AddItem(it) end end
local function countIn(c, ft) local k = 0; for _, it in ipairs(c.items) do if it.ft == ft then k = k + 1 end end; return k end

-- ---- the player ----
local P = {x = 30, y = 30, z = 0}
function P:getX() return self.x end function P:getY() return self.y end function P:getZ() return self.z end
function P:getPlayerNum() return 0 end
local kingRifle = item("Base.AssaultRifle", {cls = "HandWeapon", ranged = true, round = "Base.556Bullets", mag = "Base.556Clip"})
function P:getPrimaryHandItem() return kingRifle end
function P:getSecondaryHandItem() return nil end
function getSpecificPlayer() return P end
function getPlayerHotbar() return {attachedItems = {}} end

-- ---- item scripts ----
local SCRIPTS = {
  ["Base.Slingshot"] = {ranged = true, dmg = 0.1, name = "Slingshot"},
  ["Base.Pistol2"] = {ranged = true, dmg = 0.4, name = "M1911"},
  ["Base.Rifle556Weak"] = {ranged = true, dmg = 0.45, name = "Weak 5.56 rifle"},
  ["Base.Revolver_Short"] = {ranged = true, dmg = 0.5, name = "Short revolver"},
  ["Base.Pistol"] = {ranged = true, dmg = 0.6, name = "M9 Pistol"},
  ["Base.AssaultRifle"] = {ranged = true, dmg = 0.9, name = "M16"},
  ["Base.Shotgun"] = {ranged = true, dmg = 1.5, name = "Shotgun"},
  ["Base.Bullets9mm"] = {dmg = 0, name = "9mm Rounds"}, ["Base.ShotgunShells"] = {dmg = 0, name = "Shotgun Shells"},
}
local findCalls = 0
function getScriptManager() return {FindItem = function(_, ft) findCalls = findCalls + 1; local s = SCRIPTS[ft]; if not s then return nil end
  return {isRanged = function() return s.ranged == true end, getMaxDamage = function() return s.dmg end, getDisplayName = function() return s.name end} end} end

-- ---- NPC Crew stand-in ----
local CAT_IDX = {food = 1, fresh = 2, drinks = 3, weapons = 4, ammo = 5, clothing = 6, medical = 7, tools = 8, materials = 9,
  vehicle = 10, literature = 11, misc = 12}
local SITEKEY = "100,100,0"
local SITES
local zone = {name = "base zone"}            -- the crew base area: x,y in [0,60), floor 0
local zoneCatTiles = {["40:40:0"] = "food"}   -- a crew 'st_food' zone covers this tile
local refuseKeys = {["44:44:0:1"] = "otherbase"}
local setCalls, staleWrites = {}, 0
local function copySite(s)
  local o = {}; for k, v in pairs(s) do o[k] = v end
  local st = {}; for k, v in pairs(s.storage or {}) do st[k] = v end
  local man = {}; for k, v in pairs((s.storage or {}).manual or {}) do man[k] = v end
  st.manual = man; o.storage = st; return o
end
local St = {
  BinKey = function(x, y, z, i) return string.format("%d:%d:%d:%d", x, y, z or 0, i or 1) end,
  Data = function(site) site.storage = site.storage or {}; local s = site.storage; s.manual = s.manual or {}; s.orders = s.orders or {}; return s end,
  AddressOf = function(c) if c.noAddr then return nil end return {x = c.x, y = c.y, z = c.z, idx = c.idx} end,
  SpecialCrateRoles = function() local r = {}; for _, s in pairs(SITES) do local st = s.storage or {}
      if st.fishCrate then r[st.fishCrate] = "fish" end; if st.yieldCrate then r[st.yieldCrate] = "yield" end
      if st.dungCrate then r[st.dungCrate] = "dung" end end; return r end,
  CatResolver = function() return function(x, y, z) return zoneCatTiles[x .. ":" .. y .. ":" .. z] end end,
  TileConflict = function(site, key, cat)
    local x, y, z = key:match("^(%-?%d+):(%-?%d+):(%-?%d+):")
    for other, v in pairs(site.storage.manual) do
      local ox, oy, oz = other:match("^(%-?%d+):(%-?%d+):(%-?%d+):")
      if other ~= key and type(v) == "string" and v ~= cat and ox == x and oy == y and oz == z then return v end
    end
    return nil
  end,
  SetManual = function(site, key, cat)
    if SITES[SITEKEY] ~= site then staleWrites = staleWrites + 1 end
    setCalls[#setCalls + 1] = {key = key, cat = cat}
    if not CAT_IDX[cat] then return false, "bad" end
    local s = site.storage
    if s.intake == key then return false, "intake" end
    if refuseKeys[key] then return false, refuseKeys[key] end
    s.manual[key] = cat
    SITES[SITEKEY] = copySite(site)   -- St.Invalidate -> R.Push -> R.ApplySite stores a copy
    return true
  end,
  TellServerRemoved = function(c, it) end,
}
local removedTold = 0
St.TellServerRemoved = function(c, it) removedTold = removedTold + 1 end
local equipCalls, giveCalls, syncCalls, keepCalls, recordCalls = {}, {}, {}, {}, 0
local MAGROUND = {["Base.9mmClip"] = "Base.Bullets9mm"}
local SLOT = {["Base.Pistol"] = "secondary", ["Base.Pistol2"] = "secondary"}
BanditBrain = {Get = function(z) return z.brain end}
BanditsNPC = {
  Storage = St,
  BeaconRegistry = {Sites = function() return SITES end, KeyFor = function(x, y, z) return x .. "," .. y .. "," .. z end},
  Base = {SiteNear = function() return SITES[SITEKEY] end, Zone = function(site) return site and zone or nil end},
  Zones = {Contains = function(zn, x, y, z) return zn == zone and x >= 0 and x < 60 and y >= 0 and y < 60 and z == 0 end},
  IsMine = function(b) return b.mine == true end,
  Usable = function(it) return not it.broken end,
  AMMO_BOXES = {["Base.Bullets9mmBox"] = {round = "Base.Bullets9mm", count = 50}, ["Base.ShotgunShellsBox"] = {round = "Base.ShotgunShells", count = 25}},
  Persistence = {ManifestRoom = function() return 100 end, OldGen = function(z, b) return b.oldgen == true end,
    Record = function() recordCalls = recordCalls + 1 end},
  Interact = {
    EquipWeapon = function(z, ft, it)
      equipCalls[#equipCalls + 1] = {who = z.brain.fullname, ft = ft, it = it}
      if ft == "Base.Slingshot" then return false, "unsupported-firearm" end
      local b = z.brain
      local spec = it.mag and {name = ft, type = "mag", magName = it.mag, magSize = 15} or {name = ft, type = "nomag", ammoName = it.round}
      local slot = SLOT[ft] or "primary"
      b.weapons[slot] = spec
      return true, slot
    end,
    SyncAmmo = function(z) syncCalls[z.brain.fullname] = (syncCalls[z.brain.fullname] or 0) + 1; return 0 end,
    RoundNameFor = function(w) if w.type == "nomag" then return w.ammoName end return MAGROUND[w.magName] end,
    HandoverBusy = function(z, b) return b.busy == true end,
    UbMode = function(it) return it.ub == true end,
    SetKeepFetch = function(z, ft, on, name, qty, mag) keepCalls[#keepCalls + 1] = {who = z.brain.fullname, ft = ft, on = on, name = name, qty = qty, mag = mag}; return true, "set" end,
    SetAutoRefill = function(z, on) z.brain.autoRefill = on; return true, "" end,
  },
}
BanditsNPCDialogWindow = {giveToCompanion = function(self, it, ctx)
  local z = self.zombie
  giveCalls[#giveCalls + 1] = {who = z.brain.fullname, ft = it.ft, ctxRoom = ctx and ctx.room}
  if z.capLeft and z.capLeft <= 0 then return nil, "capfull" end
  if z.capLeft then z.capLeft = z.capLeft - 1 end
  z.inv:AddItem(it)
  return it
end}

-- ---- Empire stand-ins ----
local storageRows = {}
EmpireSortAll = {storage = {list = function() return storageRows end}}
local held = {}
EmpireAutoChores = {isHeld = function(it) return held[it] == true end}

-- game events: Add records the handler, fire() runs them (54 adds its hourly auto label)
local function newEvent() local e = {fns = {}}; e.Add = function(f) e.fns[#e.fns + 1] = f end
  e.fire = function() for _, f in ipairs(e.fns) do f() end end; return e end
Events = {EveryTenMinutes = newEvent(), EveryHours = newEvent()}
assert(load(SRC2, "EmpireSortAll_Config"))()
assert(load(SRC, "54_CrewQoL"))()
expect("load line printed", lastLine("[EmpireQoL] Crew QoL loaded") ~= nil)
expect("globals for the Empire menu", type(EmpireQoL_CrewLabelBoxes) == "function" and type(EmpireQoL_CrewArm) == "function")

-- =========================== B. Label my boxes for the crew ===========================
SITES = {[SITEKEY] = {x = 100, y = 100, z = 0, storage = {
  manual = {["20:20:0:1"] = "tools", ["21:20:0:1"] = false},
  intake = "22:20:0:1", orders = {["23:20:0:1"] = {}}, fishCrate = "24:20:0:1"}}}
BanditZombie = {CacheLightB = {[900] = {brain = {fullname = "Cook", prodCrate = "25:20:0:1"}}}, Cache = {}}
local function row(c, tags, o) o = o or {}
  local r = {c = c, x = c.x, y = c.y, z = c.z, tags = tags, canTag = o.canTag ~= false}; storageRows[#storageRows + 1] = r; return r end
local boxes = {}
local function box(name, x, y, tags, o) local c = container("crate", x, y, 0, (o and o.idx) or 1); if o and o.noAddr then c.noAddr = true end
  boxes[name] = c; row(c, tags, o); return c end
box("guns", 10, 10, {Gun = true})
box("ammo", 11, 10, {Ammo = true, Mags = true})
box("gunammo", 12, 10, {Gun = true, Ammo = true})              -- tie: weapons comes first in the crew list
box("fresh", 13, 10, {Perishable = true})
box("compost", 14, 10, {Compost = true})                        -- no crew match
box("books", 15, 10, {Books = true, SkillBooks = true, Misc = true})
box("already", 20, 20, {Tools = true})                          -- the crew already labelled it
box("clash", 20, 20, {Medical = true}, {idx = 2})               -- same tile as a tools crate
box("intake", 22, 20, {Misc = true})
box("order", 23, 20, {Misc = true})
box("fish", 24, 20, {Fishing = true})
box("supply", 25, 20, {Materials = true})                       -- the cook's ingredient crate
box("zonecat", 40, 40, {DryFood = true})                        -- inside a crew food zone
box("refused", 44, 44, {Tools = true})                          -- NPC Crew says it belongs to another base
box("outside", 200, 10, {Gun = true})                           -- outside the crew base area
box("noaddr", 16, 10, {Gun = true}, {noAddr = true})
box("placed", 17, 10, {Ammo = true}, {canTag = false})          -- a placed ammo box: not taggable
box("untagged", 18, 10, nil)

local r1 = EmpireQoL_CrewLabelBoxes(P)
local man = SITES[SITEKEY].storage.manual
expect("B labels 6 new boxes (one untagged)", r1 and r1.labelled == 6 and r1.untagged == 1)
expect("B Gun -> weapons, Ammo+Mags -> ammo", man["10:10:0:1"] == "weapons" and man["11:10:0:1"] == "ammo")
expect("B Gun+Ammo tie -> weapons", man["12:10:0:1"] == "weapons")
expect("B Perishable -> fresh, Books+SkillBooks+Misc -> literature", man["13:10:0:1"] == "fresh" and man["15:10:0:1"] == "literature")
expect("B Compost has no crew match and is skipped", man["14:10:0:1"] == nil and r1.nomatch == 1)
expect("B a box the crew already labelled is left as it is", man["20:20:0:1"] == "tools" and r1.already == 1)
expect("B one tile, one category: the clashing box is skipped", man["20:20:0:2"] == nil and r1.clash == 1)
expect("B intake, order, fish, ingredient and crew-zone crates are left alone", r1.claimed == 5
  and man["22:20:0:1"] == nil and man["23:20:0:1"] == nil and man["24:20:0:1"] == nil and man["25:20:0:1"] == nil and man["40:40:0:1"] == nil)
expect("B NPC Crew's refusal is counted and said", r1.refused == 2 and lastLine("refused 44:44:0:1 as tools (otherbase)") ~= nil)
expect("B boxes outside the crew area are skipped", r1.outside == 1 and man["200:10:0:1"] == nil)
expect("B a placed ammo box is not touched; an untagged box becomes misc", man["17:10:0:1"] == nil and man["18:10:0:1"] == "misc")
expect("B every write went to the current site (no stale copy)", staleWrites == 0)
expect("B halo and console line", lastHalo().msg == "Labelled 6 boxes for the crew" and lastHalo().col == "green"
  and lastLine("labelled 6 boxes for the crew (fresh 1, weapons 2, ammo 1, literature 1, misc 1; 1 had no Empire tag)") ~= nil)
local calls1 = #setCalls
local r2 = EmpireQoL_CrewLabelBoxes(P)
expect("B running it again labels nothing", r2.labelled == 0 and r2.already == 7 and #setCalls == calls1 + 1
  and lastHalo().msg == "Nothing new to label for the crew" and lastLine("labelled 0 boxes for the crew (none; 0 had no Empire tag)") ~= nil)
P.x = 200
local r3 = EmpireQoL_CrewLabelBoxes(P)
expect("B outside the crew base area: asks to stand inside, writes nothing", r3 == nil and #setCalls == calls1 + 1
  and lastHalo().msg == "Stand inside your crew base area first" and lastHalo().col == "red")
P.x = 30
local saveSt = BanditsNPC.Storage.SetManual
BanditsNPC.Storage.SetManual = nil
expect("B NPC Crew storage API missing: ok-check false, quiet halo", EmpireCrewQoL.crewReady() == false
  and EmpireQoL_CrewLabelBoxes(P) == nil and lastHalo().msg == "NPC Crew storage isn't available")
BanditsNPC.Storage.SetManual = saveSt
expect("B ok-check true with NPC Crew", EmpireCrewQoL.crewReady() == true)
expect("B tag map: every crew category is a real one", (function() for _, c in pairs(EmpireCrewQoL.TAG_TO_CAT) do if not CAT_IDX[c] then return false end end return true end)())

-- =========================== C. Arm the crew ===========================
local gunbox = container("crate", 5, 5, 0, 1)
local ammobox = container("crate", 6, 5, 0, 1)
local gun = function(ft, round, mag, o) o = o or {}; o.cls = "HandWeapon"; o.ranged = true; o.round = round; o.mag = mag; return o end
fill(gunbox, "Base.Slingshot", 1, gun("Base.Slingshot", "Base.Bullets9mm", nil))   -- NPC Crew can't use it
fill(gunbox, "Base.Pistol2", 1, gun("Base.Pistol2", "Base.Bullets9mm", "Base.9mmClip", {fav = true}))   -- a favourite
fill(gunbox, "Base.Rifle556Weak", 1, gun("Base.Rifle556Weak", "Base.556Bullets", nil))                -- fires King's rounds
fill(gunbox, "Base.Revolver_Short", 1, gun("Base.Revolver_Short", "Base.Bullets38", nil))              -- no .38 at base
fill(gunbox, "Base.Pistol", 2, gun("Base.Pistol", "Base.Bullets9mm", "Base.9mmClip"))
fill(gunbox, "Base.AssaultRifle", 1, gun("Base.AssaultRifle", "Base.556Bullets", "Base.556Clip"))   -- King's own gun type
fill(gunbox, "Base.Shotgun", 1, gun("Base.Shotgun", "Base.ShotgunShells", nil))
gunbox.items[#gunbox.items + 1] = item("Base.Pistol", gun("Base.Pistol", "Base.Bullets9mm", "Base.9mmClip", {broken = true}))
gunbox.items[#gunbox.items].container = gunbox
fill(ammobox, "Base.Bullets9mm", 70)
for _, k in ipairs({15, 10, 0, 5}) do fill(ammobox, "Base.9mmClip", 1, {ammo = k}) end
fill(ammobox, "Base.Bullets9mmBox", 2)
fill(ammobox, "Base.ShotgunShells", 10)
fill(ammobox, "Base.ShotgunShellsBox", 3)
fill(ammobox, "Base.556Bullets", 5)
local function index(cs)
  local by = {}
  for _, c in ipairs(cs) do for _, it in ipairs(c.items) do
    local r = by[it.ft]; if not r then r = {count = 0, containers = {}, seen = {}}; by[it.ft] = r end
    r.count = r.count + 1; if not r.seen[c] then r.seen[c] = true; r.containers[#r.containers + 1] = c end end end
  return by
end
local inBase, invalidated = true, 0
local IDX = {base = {name = "Home"}, byType = index({gunbox, ammobox}), containers = {gunbox, ammobox}}
EmpireBaseCache = {get = function() return inBase and IDX or nil end, invalidate = function() invalidated = invalidated + 1 end}

local function npc(id, name, d, o)
  o = o or {}
  local b = {fullname = name, mine = o.mine ~= false, weapons = o.weapons or {melee = "Base.Axe"}, npcNoGuns = o.noGuns,
    busy = o.busy, oldgen = o.oldgen, autoRefill = o.autoRefill}
  local z = {brain = b, capLeft = o.cap, inv = container("npcinv", 0, 0, 0)}
  function z:getX() return P.x + d end function z:getY() return P.y end function z:getZ() return 0 end
  function z:isDead() return o.dead == true end
  BanditZombie.CacheLightB[id] = {brain = b}; BanditZombie.Cache[id] = z
  return z
end
BanditZombie = {CacheLightB = {}, Cache = {}}
local anna = npc(1, "Anna", 5)
local ben = npc(2, "Ben", 10, {cap = 5})
local cara = npc(3, "Cara", 15)
local dan = npc(4, "Dan", 20)
npc(5, "Eve", 25, {weapons = {melee = "Base.Axe", primary = {name = "Base.HuntingRifle", type = "nomag"}}})
npc(6, "Finn", 26, {noGuns = true})
npc(7, "Gus", 3, {mine = false})
local hal = npc(8, "Hal", 300)                  -- far away, outside the crew base area
npc(9, "Ivy", 27, {busy = true})
npc(10, "Jo", 28, {oldgen = true})
npc(11, "Kim", 29, {dead = true})

halos = {}
local armed = EmpireQoL_CrewArm(P)
local function equipOf(who) local out = {}; for _, e in ipairs(equipCalls) do if e.who == who then out[#out + 1] = e.ft end end; return out end
local function givenTo(z, ft) return countIn(z.inv, ft) end
expect("C arms 4 crew", armed == 4)
expect("C the gun NPC Crew refuses is tried once, then the next weakest", equipOf("Anna")[1] == "Base.Slingshot"
  and equipOf("Anna")[2] == "Base.Pistol" and #equipOf("Ben") == 1 and countIn(gunbox, "Base.Slingshot") == 1
  and lastLine("would not equip Base.Slingshot (unsupported-firearm)") ~= nil)
expect("C Anna: the weakest spare gun with ammo (not the favourite, not the no-ammo revolver)",
  anna.brain.weapons.secondary and anna.brain.weapons.secondary.name == "Base.Pistol" and countIn(gunbox, "Base.Pistol2") == 1
  and countIn(gunbox, "Base.Revolver_Short") == 1)
expect("C Anna: the 3 loaded mags (fullest first), not the empty one", givenTo(anna, "Base.9mmClip") == 3
  and anna.inv.items[1].ammo == 15 and anna.inv.items[2].ammo == 10 and anna.inv.items[3].ammo == 5 and countIn(ammobox, "Base.9mmClip") == 1)
expect("C Anna: 60 loose rounds and no box on top", givenTo(anna, "Base.Bullets9mm") == 60 and givenTo(anna, "Base.Bullets9mmBox") == 0)
expect("C Anna: one SyncAmmo after the hand-over, ctx carries her bag room", syncCalls["Anna"] == 1 and giveCalls[1].ctxRoom == 100)
expect("C Anna: Keep restock row for 9mm at 60 rounds with the mag, auto-refill on", keepCalls[1].who == "Anna"
  and keepCalls[1].ft == "Base.Bullets9mm" and keepCalls[1].on == true and keepCalls[1].qty == 60 and keepCalls[1].mag == "Base.9mmClip"
  and keepCalls[1].name == "9mm Rounds" and anna.brain.autoRefill == true)
expect("C the equipped gun left its crate and NPC Crew was told", countIn(gunbox, "Base.Pistol") == 1 and removedTold > 0 and recordCalls >= 4)
expect("C Ben: the second pistol (the broken one stays), stopped when his bag was full",
  ben.brain.weapons.secondary.name == "Base.Pistol" and countIn(gunbox, "Base.Pistol") == 1 and givenTo(ben, "Base.Bullets9mm") == 5
  and lastLine("armed Ben with Base.Pistol"):find("(stopped: capfull)", 1, true) ~= nil)
expect("C Cara: the shotgun with 10 shells + 2 boxes = 60 rounds", cara.brain.weapons.primary.name == "Base.Shotgun"
  and givenTo(cara, "Base.ShotgunShells") == 10 and givenTo(cara, "Base.ShotgunShellsBox") == 2 and countIn(ammobox, "Base.ShotgunShellsBox") == 1)
expect("C Dan: a gun firing King's own rounds only when nothing else is left", dan.brain.weapons.primary.name == "Base.Rifle556Weak"
  and givenTo(dan, "Base.556Bullets") == 5)
expect("C King's own gun type is never handed out", countIn(gunbox, "Base.AssaultRifle") == 1)
expect("C skipped: has a gun, melee only, busy, old body; not mine, far and dead untouched",
  #equipOf("Eve") == 0 and #equipOf("Finn") == 0 and #equipOf("Ivy") == 0 and #equipOf("Jo") == 0 and #equipOf("Gus") == 0
  and #equipOf("Hal") == 0 and #equipOf("Kim") == 0 and hal.brain.weapons.primary == nil
  and lastLine("armed 4 crew; skipped: 1 hand-over in flight, 1 has a gun, 1 melee only, 1 old body") ~= nil)
expect("C one console line per armed crew member", lastLine("armed Anna with Base.Pistol (max damage 0.60) + 3 mags, 60 rounds of Base.Bullets9mm") ~= nil
  and lastLine("armed Cara with Base.Shotgun") ~= nil and lastLine("armed Dan with Base.Rifle556Weak") ~= nil)
expect("C halo and base index refreshed", lastHalo().msg == "Armed 4 crew with spare guns" and lastHalo().col == "green" and invalidated == 1)

local eq1 = #equipCalls
expect("C a second press finds nobody left to arm", EmpireQoL_CrewArm(P) == 0 and #equipCalls == eq1
  and lastHalo().msg == "No unarmed crew near the base")
local leo = npc(12, "Leo", 4)
gunbox.items = {}; IDX.byType = index({gunbox, ammobox})
expect("C no spare gun left: says so", EmpireQoL_CrewArm(P) == 0 and lastHalo().msg == "No spare gun with ammo in the base"
  and leo.brain.weapons.primary == nil)
fill(gunbox, "Base.Pistol", 1, gun("Base.Pistol", "Base.Bullets9mm", "Base.9mmClip"))
held[gunbox.items[1]] = true; IDX.byType = index({gunbox, ammobox})
expect("C a gun the auto-chores hold is never handed out", EmpireQoL_CrewArm(P) == 0 and countIn(gunbox, "Base.Pistol") == 1)
inBase = false
expect("C outside the base: asks to stand in it", EmpireQoL_CrewArm(P) == nil and lastHalo().msg == "Stand in your base first")
inBase = true
mp = true
local eq2 = #equipCalls
expect("C multiplayer: does nothing, says single player only", EmpireQoL_CrewArm(P) == nil and #equipCalls == eq2
  and lastHalo().msg == "Arm the crew works in single player only")
mp = false
local saveGive = BanditsNPCDialogWindow.giveToCompanion
BanditsNPCDialogWindow.giveToCompanion = nil
expect("C NPC Crew hand-over missing: ok-check false, quiet halo", EmpireCrewQoL.armReady() == false
  and EmpireQoL_CrewArm(P) == nil and lastHalo().msg == "NPC Crew's hand-over isn't available")
BanditsNPCDialogWindow.giveToCompanion = saveGive
expect("C ok-check true with NPC Crew", EmpireCrewQoL.armReady() == true)
local f0 = findCalls
EmpireQoL_CrewArm(P)
expect("C item scripts are looked up once per type, not per click", findCalls - f0 <= 1)

-- =========================== D. Empire storage is the crew's storage, every hour (1 Dec 2026) ===========================
-- King: "he then said he got no axe??? wtf we literally said the entire empire storage is open for crew". Every Empire box
-- in a crew base area is labelled for the crew by itself (untagged boxes and fridges too), wherever King stands, quietly,
-- on the first ten-minute tick and every game hour; never on an MP client.
local listCalls = 0
local function probeAuto(src, report)
  local ok, bad = pcall(function()
    local fails0 = 0
    local function chk(name, c) if not c then fails0 = fails0 + 1; if report then report(name, false) end elseif report then report(name, true) end end
    SITES = {[SITEKEY] = {x = 100, y = 100, z = 0, storage = {manual = {["30:30:0:1"] = false}, intake = "31:30:0:1"}}}
    storageRows, listCalls = {}, 0
    EmpireSortAll = {storage = {list = function() listCalls = listCalls + 1; return storageRows end}}
    local function r(name, x, y, tags, kind) local c = container("crate", x, y, 0, 1)
      storageRows[#storageRows + 1] = {c = c, x = x, y = y, z = 0, tags = tags, kind = kind, canTag = true}; return c end
    r("axes", 5, 30, {Tools = true}, "tagged")
    r("plain", 6, 30, nil, "general")          -- an untagged shelf: where the axe sat
    r("fridge", 7, 30, nil, "fridge")
    r("compost", 8, 30, nil, "compost")       -- never storage
    r("never", 30, 30, nil, "general")        -- King set "never touch" in NPC Crew
    r("intake", 31, 30, nil, "general")       -- the crew's drop crate
    r("far", 300, 30, nil, "general")         -- outside every crew base area
    r("bbq", 11, 30, nil, "general").ctype = "barbecue"   -- an appliance is never storage
    Events = {EveryTenMinutes = newEvent(), EveryHours = newEvent()}
    EmpireCrewQoL = nil
    assert(load(src, "54_CrewQoL"))()
    P.x = 200                                 -- King is out of the crew area (still in the Empire base)
    local h0 = #halos
    Events.EveryTenMinutes.fire()
    Events.EveryTenMinutes.fire()
    local man = SITES[SITEKEY].storage.manual
    chk("D the first ten-minute tick labels the crew area's boxes, King anywhere", man["5:30:0:1"] == "tools")
    chk("D an untagged box is labelled for the crew (misc)", man["6:30:0:1"] == "misc")
    chk("D a fridge is labelled fresh", man["7:30:0:1"] == "fresh")
    chk("D a composter, a never-touch box, the intake and a box outside are left alone", man["8:30:0:1"] == nil
      and man["30:30:0:1"] == false and man["31:30:0:1"] == nil and man["300:30:0:1"] == nil)
    chk("D a barbecue (an untagged appliance) is never labelled", man["11:30:0:1"] == nil)
    chk("D only the first ten-minute tick runs it", listCalls == 1)
    chk("D quiet: no halo, one console line", #halos == h0 and lastLine("auto: labelled 3 boxes for the crew") ~= nil)
    r("new", 9, 30, nil, "general")           -- a box placed later (or one 79 filed a drop into)
    Events.EveryHours.fire()
    chk("D every game hour: a new box is labelled", SITES[SITEKEY].storage.manual["9:30:0:1"] == "misc")
    local nl = #lines
    Events.EveryHours.fire()
    chk("D nothing new: no console line", #lines == nl)
    mp = true
    r("mp", 10, 30, nil, "general")
    Events.EveryHours.fire()
    mp = false
    chk("D an MP client labels nothing", SITES[SITEKEY].storage.manual["10:30:0:1"] == nil)
    P.x = 30
    return fails0
  end)
  if not ok then if report then report("D probe error " .. tostring(bad), false) end return false end
  return bad == 0
end
expect("D the auto label probe passes on the real source", probeAuto(SRC, expect))
local MUTANTS_D = {
  {"untagged boxes skipped", '    return "misc"\nend', '    return nil\nend'},
  {"fridges not fresh", 'if row.kind == "fridge" or row.kind == "freezer" then return "fresh" end', ''},
  {"composters labelled", 'if row.kind == "compost" then return nil end', ''},
  {"only the base King stands in", 'if not onlySite then site, zone = crewBaseAt(api, row.x, row.y, row.z) end', ''},
  {"no hourly pass", 'if Events.EveryHours then Events.EveryHours.Add(autoLabel) end', ''},
  {"every ten minutes", 'if not autoDone then autoDone = true; autoLabel() end', 'autoLabel()'},
  {"appliances labelled", 'if row.c and notStorage(row.c) then return nil end', ''},
  {"MP clients label", 'if not CFG.AUTO_LABEL or isMP() then return nil end', 'if not CFG.AUTO_LABEL then return nil end'},
}
for _, mu in ipairs(MUTANTS_D) do
  local a, b = SRC:find(mu[2], 1, true)
  if not a then expect("D mutation '" .. mu[1] .. "' applies", false)
  else expect("D mutation '" .. mu[1] .. "' is caught", probeAuto(SRC:sub(1, a - 1) .. mu[3] .. SRC:sub(b + 1)) == false) end
end

-- =========================== E. the auto label from the crew's base read (2 Dec 2026) ===========================
-- King's log: labelAll was among the slowest hourly lines (the sorter's list, a fresh sweep of the base, in one frame).
-- Now it takes the boxes of 75_CrewWork's read of each crew base (stand-in: afterReads hands the read over), asks the
-- sorter only rowOf for each box inside its sweep box, and labels about LABEL_SLICE_MS of boxes a tick. The same labels;
-- the sorter's list is never read; while King sleeps or runs fast, every 3 game hours.
local function probeReads(src, step, report)
  local ok, bad = pcall(function()
    local fails0 = 0
    local function chk(name, c) if not c then fails0 = fails0 + 1; if report then report(name, false) end elseif report then report(name, true) end end
    SITES = {[SITEKEY] = {x = 100, y = 100, z = 0, storage = {manual = {}, intake = "31:30:0:1"}}}
    local rowsOf, list, lc, asked, rowCalls = {}, {}, 0, 0, 0
    local function b(name, x, y, tags, kind)
      local c = container("crate", x, y, 0, 1)
      rowsOf[c] = {tags = tags, kind = kind}
      list[#list + 1] = {c = c, key = x .. ":" .. y .. ":0:1", x = x, y = y, z = 0}
      return c
    end
    b("axes", 5, 30, {Tools = true}, "tagged")
    b("plain", 6, 30, nil, "general")
    b("fridge", 7, 30, nil, "fridge")
    b("intake", 31, 30, nil, "general")         -- the crew's drop crate: left alone
    b("bbq", 11, 30, nil, "general").ctype = "barbecue"
    b("outsweep", 45, 30, nil, "general")       -- in the crew base, outside the box the sorter's list sweeps
    local bc = {site = SITES[SITEKEY], zone = zone, list = list}
    EmpireSortAll = {storage = {list = function() lc = lc + 1; return {} end,
      sweepBox = function() return {0, 40, 0, 59, 0, 0} end,
      rowOf = function(c, x, y, z) rowCalls = rowCalls + 1
        return {c = c, x = x, y = y, z = z, tags = rowsOf[c].tags, kind = rowsOf[c].kind, canTag = true} end}}
    local SLEEPY, WH = false, 50
    EmpireCrewWork = {sleepy = function() return SLEEPY end,
      afterReads = function(sites, pl, cb) asked = asked + #sites; bc.site = SITES[SITEKEY]; cb({[SITEKEY] = bc}) end}
    local savedGT, savedTS = getGameTime, getTimestampMs
    getGameTime = function() return {getWorldAgeHours = function() return WH end} end
    local clock = 0
    getTimestampMs = function() clock = clock + step; return clock end
    local ticks = {}
    local onTick = {Add = function(f) ticks[#ticks + 1] = f end,
      Remove = function(f) for i = #ticks, 1, -1 do if ticks[i] == f then table.remove(ticks, i) end end end}
    local function drain() local t = 0
      while #ticks > 0 and t < 500 do t = t + 1; local fs = {}; for i = 1, #ticks do fs[i] = ticks[i] end; for _, f in ipairs(fs) do f() end end
      return t end
    Events = {EveryTenMinutes = newEvent(), EveryHours = newEvent(), OnTick = onTick}
    EmpireCrewQoL = nil
    assert(load(src, "54_CrewQoL"))()
    P.x = 200
    Events.EveryTenMinutes.fire()
    local man = SITES[SITEKEY].storage.manual
    local midway = man["7:30:0:1"] == nil
    local t1 = drain()
    man = SITES[SITEKEY].storage.manual
    chk("E the crew base's read: tools, misc, fresh as from the sorter's list", man["5:30:0:1"] == "tools"
      and man["6:30:0:1"] == "misc" and man["7:30:0:1"] == "fresh")
    chk("E the intake and a barbecue left alone, a box outside the sorter's sweep box too", man["31:30:0:1"] == nil
      and man["11:30:0:1"] == nil and man["45:30:0:1"] == nil)
    chk("E the sorter's list never read (no second read of the base); its rowOf asked per box", lc == 0 and rowCalls == 5
      and asked == 1)
    chk("E one console line, the same words", lastLine("auto: labelled 3 boxes for the crew") ~= nil)
    if step > 0 then chk("E a slice per tick: unfinished after the ten-minute tick, done over ticks", midway and t1 >= 2) end
    -- asleep: a box placed at hour 51 waits until hour 53 (every 3 game hours), nothing lost
    SLEEPY = true
    b("late", 8, 30, nil, "general")
    WH = 51; Events.EveryHours.fire(); drain()
    local rest1 = SITES[SITEKEY].storage.manual["8:30:0:1"] == nil
    WH = 52; Events.EveryHours.fire(); drain()
    chk("E asleep: the next two game hours rest", rest1 and SITES[SITEKEY].storage.manual["8:30:0:1"] == nil)
    WH = 53; Events.EveryHours.fire(); drain()
    chk("E asleep: the third hour labels the box placed meanwhile", SITES[SITEKEY].storage.manual["8:30:0:1"] == "misc")
    getGameTime, getTimestampMs = savedGT, savedTS
    EmpireCrewWork = nil
    P.x = 30
    return fails0
  end)
  if not ok then if report then report("E probe error " .. tostring(bad), false) end return false end
  return bad == 0
end
expect("E the label from the base read passes (a stopped clock)", probeReads(SRC, 0, expect))
expect("E the label from the base read passes (a moving clock)", probeReads(SRC, 3, expect))
local MUTANTS_E = {
  {"the sorter's list read again", 'if isFn(W, "afterReads") and isFn(ES.storage, "rowOf") and isFn(ES.storage, "sweepBox") then',
    'if false then', 0},
  {"no budget a tick", "        if nowMs() - t0 >= CFG.LABEL_SLICE_MS then return false end\n", "", 3},
  {"the sweep box ignored", "x >= box[1] and x <= box[2]\n                    and y >= box[3] and y <= box[4] and z >= box[5] and z <= box[6]",
    "true", 0},
  {"never rests while asleep", "        if sleepy then return end\n", "", 0},
}
for _, mu in ipairs(MUTANTS_E) do
  local a, b = SRC:find(mu[2], 1, true)
  if not a then expect("E mutation '" .. mu[1] .. "' applies", false)
  else expect("E mutation '" .. mu[1] .. "' is caught", probeReads(SRC:sub(1, a - 1) .. mu[3] .. SRC:sub(b + 1), mu[4]) == false) end
end
assert(load(SRC, "54_CrewQoL"))()

realprint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then os.exit(1) end
