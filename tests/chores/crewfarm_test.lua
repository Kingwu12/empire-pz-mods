-- Mock test for 65_CrewFarm.lua (30 Nov 2026): Empire farm zones become NPC Crew fields, plus the farm painter.
-- The crew mod below is a faithful copy of what 65 depends on in NPC Crew v3.14 (Workshop 3800132623):
--   SiteRules.FishRange (75), FarmZones / FarmZoneById / FarmTiles, CheckFarmParts (far, farmground, farmlarge, farmoverlap
--   with this beacon's and every other beacon's fields, farmanimal), Zones.Set's farm branch (new field: fid + free number,
--   or opts.fid appends; farmmany at 64), Zones.Remove by identity, BeaconRegistry Sites / KeyFor / MySites, and PushSite
--   replacing the stored record.
-- The Empire zones are the real EmpireZones_Core.lua (SRC2) and EmpireZones_Paint.lua (SRC3).
-- Run: node tests/chores/runner.js EmpireQoL/42/media/lua/client/65_CrewFarm.lua tests/chores/crewfarm_test.lua \
--        EmpireZones/42/media/lua/shared/EmpireZones_Core.lua EmpireZones/42/media/lua/client/EmpireZones_Paint.lua
local handlers = {}
Events = setmetatable({}, {__index = function(t, name)
  local e = {Add = function(f) handlers[name] = handlers[name] or {}; table.insert(handlers[name], f) end,
             Remove = function(f) local l = handlers[name] or {}; for i = #l, 1, -1 do if l[i] == f then table.remove(l, i) end end end}
  rawset(t, name, e); return e end})
local function fire(name, ...) for _, h in ipairs({table.unpack(handlers[name] or {})}) do h(...) end end

local lines = {}
local realprint = print
function print(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end; lines[#lines + 1] = table.concat(t, " ") end
local function logged(pat) local n = 0; for _, l in ipairs(lines) do if l:find(pat, 1, true) then n = n + 1 end end; return n end

local md = {}
ModData = {getOrCreate = function(k) md[k] = md[k] or {}; return md[k] end}
local halos = {}
HaloTextHelper = {getColorGreen = function() return "green" end, getColorRed = function() return "red" end,
  addTextWithArrow = function(_, msg, _, _, c) halos[#halos + 1] = c .. ":" .. msg end}
local function lastHalo() return halos[#halos] end
local mp = false
function isClient() return mp end
local P = {x = 6091.5, y = 5226.5, z = 0}
function P:getX() return self.x end
function P:getY() return self.y end
function P:getZ() return self.z end
function P:getCurrentSquare() return nil end
function getSpecificPlayer() return P end
function getCell() return {getGridSquare = function() return nil end} end

-- ---------- NPC Crew (copy) ----------
local floor, abs, max, min = math.floor, math.abs, math.max, math.min
BanditsNPC = {SiteRules = {FARM_TILES_MAX = 400, FARM_MAX_PER_SITE = 64, FARM_KIND = "farm"},
  Zones = {KIND = {BASE = "base", FARM = "farm"}}, BeaconRegistry = {}}
local SR, Z, R = BanditsNPC.SiteRules, BanditsNPC.Zones, BanditsNPC.BeaconRegistry
local function norm(p)
  local x1, y1, x2, y2 = tonumber(p.x1), tonumber(p.y1), tonumber(p.x2), tonumber(p.y2)
  if not (x1 and y1 and x2 and y2) then return nil end
  return {x1 = min(x1, x2), y1 = min(y1, y2), x2 = max(x1, x2), y2 = max(y1, y2)}
end
local function overlap(a, b) return a.x1 <= b.x2 and b.x1 <= a.x2 and a.y1 <= b.y2 and b.y1 <= a.y2 end
function SR.FishRange() return 75 end
function SR.FarmZones(site)
  local out = {}
  if type(site) ~= "table" or type(site.zones) ~= "table" then return out end
  for i = 1, #site.zones do
    local zn = site.zones[i]
    if type(zn) == "table" and zn.kind == "farm" and type(zn.parts) == "table" and #zn.parts > 0 then out[#out + 1] = zn end
  end
  return out
end
function SR.FarmZoneById(site, fid) for _, zn in ipairs(SR.FarmZones(site)) do if zn.fid == fid then return zn end end end
function SR.FarmTiles(zone) local n = 0; for _, p in ipairs(zone.parts) do n = n + (p.x2 - p.x1 + 1) * (p.y2 - p.y1 + 1) end; return n end
local animalAt = nil   -- test hook: a vanilla animal zone
function SR.CheckFarmParts(site, parts, z, fid, before, ctx)
  local bx, by = floor(site.x), floor(site.y)
  local reach = 0
  for _, p in ipairs(parts) do reach = max(reach, abs(p.x1 - bx), abs(p.x2 - bx), abs(p.y1 - by), abs(p.y2 - by)) end
  if reach > SR.FishRange() then return false, "far", "75" end
  if z ~= 0 then return false, "farmground" end
  local tiles = 0
  for _, p in ipairs(parts) do tiles = tiles + (p.x2 - p.x1 + 1) * (p.y2 - p.y1 + 1) end
  if (before or 0) + tiles > SR.FARM_TILES_MAX then return false, "farmlarge", "400" end
  for _, zn in ipairs(ctx.zones) do
    if zn.fid ~= fid and floor(zn.z or 0) == z then
      for _, q in ipairs(zn.parts) do for _, p in ipairs(parts) do if overlap(p, q) then return false, "farmoverlap", tostring(zn.no) end end end
    end
  end
  for key, other in pairs(ctx.sites or {}) do
    if key ~= ctx.ownKey and other ~= site then
      for _, zn in ipairs(SR.FarmZones(other)) do
        if floor(zn.z or 0) == z then
          for _, q in ipairs(zn.parts) do for _, p in ipairs(parts) do if overlap(p, q) then return false, "farmoverlap", key end end end
        end
      end
    end
  end
  if animalAt then
    for _, p in ipairs(parts) do for x = p.x1, p.x2 do for y = p.y1, p.y2 do if animalAt(x, y) then return false, "farmanimal", "1" end end end end
  end
  return true
end
local store = {sites = {}}
function R.Sites() return store.sites end
function R.KeyFor(x, y, z) return floor(x) .. "," .. floor(y) .. "," .. floor(z) end
function R.MySites()
  local out = {}
  for _, s in pairs(store.sites) do if s.owner == nil or s.owner == "player" then out[#out + 1] = s end end
  table.sort(out, function(a, b) return a.x < b.x end)
  return out
end
local function deepcopy(t) if type(t) ~= "table" then return t end; local o = {}; for k, v in pairs(t) do o[k] = deepcopy(v) end; return o end
function R.PushSite(site) store.sites[R.KeyFor(site.x, site.y, site.z or 0)] = deepcopy(site) end
local setCalls, removeCalls, nextFid = 0, 0, 0
function Z.Set(site, kind, parts, z, up, opts)   -- the farm branch (setFarm)
  setCalls = setCalls + 1
  if type(site.zones) ~= "table" then site.zones = {} end
  if type(parts) ~= "table" or #parts == 0 then return nil end
  local n = {}
  for i = 1, #parts do local p = norm(parts[i]); n[#n + 1] = {x1 = floor(p.x1), y1 = floor(p.y1), x2 = floor(p.x2), y2 = floor(p.y2)} end
  Z.LastRefusal = nil
  assert(kind == "farm", "only fields here")
  local existing = opts and opts.fid and SR.FarmZoneById(site, opts.fid)
  if opts and opts.fid and not existing then Z.LastRefusal = {code = "farmgone"}; return nil end
  if not existing and #SR.FarmZones(site) >= SR.FARM_MAX_PER_SITE then Z.LastRefusal = {code = "farmmany", detail = "64"}; return nil end
  local ctx = {zones = SR.FarmZones(site), sites = R.Sites(), ownKey = R.KeyFor(site.x, site.y, site.z or 0)}
  local ok, code, detail = SR.CheckFarmParts(site, n, floor(z or 0), existing and existing.fid, existing and SR.FarmTiles(existing) or 0, ctx)
  if not ok then Z.LastRefusal = {code = code, detail = detail}; return nil end
  if existing then
    for i = 1, #n do existing.parts[#existing.parts + 1] = n[i] end
    R.PushSite(site)
    return existing
  end
  local used = {}
  for _, zn in ipairs(SR.FarmZones(site)) do used[zn.no] = true end
  local no = 1; while used[no] do no = no + 1 end
  nextFid = nextFid + 1
  local zone = {kind = "farm", z = floor(z or 0), parts = n, up = 0, fid = "f" .. nextFid, no = no}
  site.zones[#site.zones + 1] = zone
  R.PushSite(site)
  return zone
end
function Z.Remove(site, zone)
  removeCalls = removeCalls + 1
  local zones = site and site.zones
  if not (type(zones) == "table" and zone) then return false end
  for i = #zones, 1, -1 do if zones[i] == zone then table.remove(zones, i); R.PushSite(site); return true end end
  return false
end

-- ---------- the right-click menu (for the painter) ----------
local function newMenu() local m = {opts = {}}
  function m:addOption(name, target, fn) local o = {name = name, target = target, fn = fn}; self.opts[#self.opts + 1] = o; return o end
  function m:addSubMenu(opt, sub) opt.sub = sub end
  return m end
ISContextMenu = {getNew = function() return newMenu() end}
local function rightClick(x, y, z)
  local ctx = newMenu()
  local sq = {getX = function() return x end, getY = function() return y end, getZ = function() return z or 0 end}
  fire("OnFillWorldObjectContextMenu", 0, ctx, {{getSquare = function() return sq end}}, false)
  for _, o in ipairs(ctx.opts) do if o.name == "Empire Zones" then return o.sub end end
end
local function row(sub, text) for _, o in ipairs(sub.opts) do if o.name:find(text, 1, true) then return o end end end
local function choose(sub, text) local o = assert(row(sub, text), "no row " .. text); o.fn(o.target) end

-- ---------- load ----------
assert(load(SRC2, "EmpireZones_Core"))()
assert(load(SRC3, "EmpireZones_Paint"))()
assert(load(SRC, "crewfarm"))()
local M = EmpireCrewFarm
local EZ = EmpireZones
local n, fails = 0, 0
local function expect(name, c) n = n + 1; if c then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name) end end

local function newSite(x, y, z) local s = {x = x, y = y, z = z or 0, zones = {}}; store.sites[R.KeyFor(x, y, z or 0)] = s; return s end
local function siteAt(x, y) return store.sites[R.KeyFor(x, y, 0)] end
local function rect(id, x1, y1, x2, y2, z) for x = x1, x2 do for y = y1, y2 do EZ.addTile(id, x, y, z or 0) end end end
local function fieldsAt(x, y) return SR.FarmZones(siteAt(x, y)) end
local function tilesOf(list) local t = 0; for _, zn in ipairs(list) do t = t + SR.FarmTiles(zn) end; return t end
local function fids(list) local t = {}; for _, zn in ipairs(list) do t[#t + 1] = zn.fid end; table.sort(t); return table.concat(t, ",") end
local function fieldAt(list, x, y)
  for _, zn in ipairs(list) do for _, p in ipairs(zn.parts) do if x >= p.x1 and x <= p.x2 and y >= p.y1 and y <= p.y2 then return zn end end end
end
local function ours(key) local t = {}; for fid in pairs((md.EmpireCrewAutoFarm.fields or {})[key] or {}) do t[#t + 1] = fid end; return #t end
local function tick() fire("EveryTenMinutes") end
local K1 = "6091,5226,0"

-- ===== 1. one farm, one field, at game start =====
newSite(6091, 5226, 0)
local f1 = EZ.newZone("Veg", "farm"); rect(f1, 6100, 5260, 6111, 5269)      -- 12 x 10, 43 tiles from the beacon
fire("OnGameStart"); for _ = 1, M.START_DELAY do fire("OnTick") end
local list = fieldsAt(6091, 5226)
expect("a farm becomes one crew field", #list == 1 and tilesOf(list) == 120 and list[1].no == 1 and list[1].z == 0)
expect("console: fields, tiles, too far, refused", logged("beacon 6091,5226,0: crew fields from your Empire farms: 1 fields (made 1, kept 0, "
  .. "removed 0), 120 tiles; too far from the beacon (past 75) 0 tiles; refused by NPC Crew 0 tiles; left out under fields you drew 0") == 1)
expect("remembered as ours", ours(K1) == 1)
local calls = setCalls + removeCalls
tick(); tick(); tick()
expect("nothing changed: no work, no repeat line", setCalls + removeCalls == calls and logged("crew fields from your Empire farms") == 1)

-- ===== 2. a big farm is cut into fields of at most 400 tiles on a 20-tile grid from its corner =====
local f2 = EZ.newZone("Big", "farm"); rect(f2, 6050, 5180, 6079, 5204)       -- 30 x 25 = 750
local before = fids(fieldsAt(6091, 5226))
tick()
list = fieldsAt(6091, 5226)
local biggest = 0; for _, zn in ipairs(list) do biggest = max(biggest, SR.FarmTiles(zn)) end
expect("750 tiles: four fields (400, 200, 100, 50), none over 400", #list == 5 and tilesOf(list) == 870 and biggest == 400
  and SR.FarmTiles(fieldAt(list, 6050, 5180)) == 400 and SR.FarmTiles(fieldAt(list, 6079, 5204)) == 50)
expect("the first field is kept (same id, its crop pick stays)", fids(list):find(before, 1, true) == 1 and logged("made 4, kept 1, removed 0") == 1)
local keep2 = fids(list)
rect(f2, 6049, 5180, 6049, 5204)                                             -- paint a column left of the corner
tick()
list = fieldsAt(6091, 5226)
expect("painting more never moves the cuts: 5 fields kept, 2 made", #list == 7 and fids(list):find(keep2, 1, true) ~= nil
  and logged("made 2, kept 5, removed 0") == 1)
rect(f2, 6080, 5180, 6080, 5185)                                             -- grow one square of the grid
tick()
list = fieldsAt(6091, 5226)
expect("a changed square is made again, the rest kept", #list == 7 and logged("made 1, kept 6, removed 1") == 1
  and fieldAt(list, 6080, 5182) ~= nil)

-- ===== 3. past 75 tiles =====
local f3 = EZ.newZone("Edge", "farm"); rect(f3, 6160, 5226, 6175, 5229)      -- 6167..6175 are past 75
tick()
list = fieldsAt(6091, 5226)
expect("the part within 75 is a field, the rest counted too far", fieldAt(list, 6166, 5227) and not fieldAt(list, 6167, 5227)
  and logged("too far from the beacon (past 75) 36 tiles") == 1)
local f4 = EZ.newZone("Far", "farm"); rect(f4, 6300, 5226, 6305, 5230)
tick()
expect("a farm past 75 from every beacon: one plain line", logged("Empire farm 'Far' (30 tiles) is 209 tiles from your nearest beacon; "
  .. "NPC Crew farms only within 75 tiles of a beacon, so a beacon within 75 tiles of it would make it a crew farm") == 1
  and not fieldAt(fieldsAt(6091, 5226), 6300, 5226))
M.sync(true); M.sync(true)
expect("... said once", logged("Empire farm 'Far'") == 1)

-- ===== 4. more beacons: each farm goes to the nearest one that reaches it =====
newSite(6290, 5226, 0)
tick()
expect("a beacon near the far farm makes it a crew farm there", #fieldsAt(6290, 5226) == 1 and tilesOf(fieldsAt(6290, 5226)) == 30
  and logged("beacon 6290,5226,0: crew fields from your Empire farms: 1 fields (made 1") == 1)
newSite(6170, 5228, 0)
local n1 = #fieldsAt(6091, 5226)
tick()
expect("a farm moves to a nearer beacon (removed there first, so no overlap refusal)", #fieldsAt(6170, 5228) == 1
  and tilesOf(fieldsAt(6170, 5228)) == 64 and #fieldsAt(6091, 5226) == n1 - 1 and logged("refused by NPC Crew 0 tiles") >= 1
  and logged("beacon 6170,5228,0: crew fields from your Empire farms: 1 fields (made 1, kept 0, removed 0), 64 tiles") == 1)

-- ===== 5. HAND RULE =====
Z.Set(siteAt(6091, 5226), "farm", {{x1 = 6120, y1 = 5240, x2 = 6124, y2 = 5244}}, 0, 0)    -- King draws a field by hand
local hand = fieldAt(fieldsAt(6091, 5226), 6120, 5240).fid
local f5 = EZ.newZone("Beside", "farm"); rect(f5, 6120, 5240, 6129, 5249)  -- an Empire farm over it
tick()
list = fieldsAt(6091, 5226)
expect("farm tiles under a field King drew are left out; his field untouched", fieldAt(list, 6120, 5240).fid == hand
  and SR.FarmTiles(fieldAt(list, 6120, 5240)) == 25 and fieldAt(list, 6127, 5247) and SR.FarmTiles(fieldAt(list, 6127, 5247)) == 75
  and logged("left out under fields you drew 25") == 1)
EZ.delete(f5)
tick()
list = fieldsAt(6091, 5226)
expect("a deleted Empire farm takes its fields with it, never his", fieldAt(list, 6120, 5240).fid == hand and not fieldAt(list, 6127, 5247))
-- King deletes one of ours in the Fields tab
local s1 = siteAt(6091, 5226)
Z.Remove(s1, fieldAt(SR.FarmZones(s1), 6105, 5265))
tick()
expect("a field King deleted is not made again", not fieldAt(fieldsAt(6091, 5226), 6105, 5265)
  and logged("1 field(s) you deleted are not made again") == 1 and logged("of fields you deleted 120") == 1)
tick(); M.sync(true)
expect("... still not", not fieldAt(fieldsAt(6091, 5226), 6105, 5265))
rect(f1, 6112, 5260, 6112, 5269)
tick()
expect("... until that part of the farm changes", fieldAt(fieldsAt(6091, 5226), 6105, 5265) and SR.FarmTiles(fieldAt(fieldsAt(6091, 5226), 6105, 5265)) == 130)
-- King adds a piece to one of ours: it is his now
s1 = siteAt(6091, 5226)
local mine = fieldAt(SR.FarmZones(s1), 6105, 5265)
Z.Set(s1, "farm", {{x1 = 6100, y1 = 5270, x2 = 6101, y2 = 5271}}, 0, 0, {fid = mine.fid})
tick()
EZ.delete(f1)
tick()
expect("a field of ours King changed is his: kept even when the farm goes", fieldAt(fieldsAt(6091, 5226), 6105, 5265)
  and fieldAt(fieldsAt(6091, 5226), 6100, 5270) and logged("1 field(s) you changed are yours now") == 1)

-- ===== 6. NPC Crew refuses: the reason is said, and it is tried again =====
animalAt = function(x, y) return x >= 6040 and x <= 6045 and y >= 5300 and y <= 5305 end
local f6 = EZ.newZone("Pen", "farm"); rect(f6, 6040, 5296, 6049, 5300)
tick()
expect("refused: counted with its reason", not fieldAt(fieldsAt(6091, 5226), 6040, 5296)
  and logged("refused by NPC Crew 50 tiles (in an animal zone 50)") == 1)
animalAt = nil
tick()
expect("refused: tried again on the next check (the animal zone went)", fieldAt(fieldsAt(6091, 5226), 6040, 5296) ~= nil)

-- ===== 7. the farm painter (right-click > Empire Zones) =====
P.x, P.y = 6091.5, 5226.5
local sub = rightClick(6060, 5240)
expect("painter: Farm: corner 1 here", row(sub, "Farm: corner 1 here") and not row(sub, "Farm: delete"))
choose(sub, "Farm: corner 1 here")
sub = rightClick(6067, 5245)
expect("painter: then FINISH and cancel", row(sub, "Farm: FINISH here (the crew farms it)") and row(sub, "Farm: cancel"))
halos = {}
choose(sub, "Farm: FINISH here")
list = fieldsAt(6091, 5226)
local painted = nil
for id, zz in pairs(EZ.all()) do if zz.type == "farm" and zz.tiles["6060,5240,0"] then painted = zz end end
expect("painter: an 8 x 6 farm zone, a crew field at once", painted and EZ.tileCount(painted) == 48 and fieldAt(list, 6063, 5242)
  and SR.FarmTiles(fieldAt(list, 6063, 5242)) == 48)
expect("painter: says so", halos[1] == "green:Farm set: 8x6 (48 tiles)" and lastHalo() == "green:Crew field ready: pick its crop in NPC Crew's Fields tab")
sub = rightClick(6062, 5243)
expect("painter: on a farm tile, delete this farm", row(sub, "Farm: delete this farm (" .. painted.name .. ")"))
choose(sub, "Farm: delete this farm")
expect("painter: delete takes the zone and its field", not fieldAt(fieldsAt(6091, 5226), 6063, 5242) and EZ.get(painted.id) == nil)
choose(rightClick(6000, 5100), "Farm: corner 1 here"); choose(rightClick(6070, 5110), "Farm: FINISH here")
expect("painter: more than 60 a side is refused", lastHalo() == "green:Too big: a farm is at most 60 tiles a side. Cancelled.")
choose(rightClick(6000, 5100), "Farm: corner 1 here"); choose(rightClick(6001, 5101), "Farm: cancel")
expect("painter: cancel", row(rightClick(6000, 5100), "Farm: corner 1 here") ~= nil)

-- a ragged farm: more than 64 pieces in one square of the grid becomes the rectangle it fills
local f9 = EZ.newZone("Rag", "farm")
for x = 6100, 6119 do for y = 5180, 5199 do if (x + y) % 2 == 0 then EZ.addTile(f9, x, y, 0) end end end
tick()
local rag = fieldAt(fieldsAt(6091, 5226), 6101, 5181)
expect("a ragged square (200 pieces) becomes the one rectangle it fills, 400 tiles", rag and #rag.parts == 1 and SR.FarmTiles(rag) == 400)
EZ.delete(f9)

-- ===== 8. a broken or missing NPC Crew never throws =====
local keepSet = Z.Set; Z.Set = function() error("crew mod bug") end
local f8 = EZ.newZone("Bug", "farm"); rect(f8, 6080, 5300, 6081, 5301)
lines = {}
local ok8 = pcall(tick)
expect("a crew mod that throws on Set: caught, said", ok8 and logged("NPC Crew failed on a field") == 1 and logged("NPC Crew failed 4") == 1)
Z.Set = keepSet
local keepRemove = Z.Remove; Z.Remove = function() error("crew mod bug") end
EZ.delete(f8); EZ.delete(f6)
lines = {}
expect("a crew mod that throws on Remove: caught", pcall(tick) and logged("removing field") == 1)
Z.Remove = keepRemove
local keepFZ = SR.FarmZones; SR.FarmZones = nil
local r8, why8 = M.sync(true)
expect("no fields in the crew mod: does nothing, says why", r8 == nil and why8:find("fields aren't available", 1, true))
SR.FarmZones = keepFZ
local keepB = BanditsNPC; BanditsNPC = nil
r8, why8 = M.sync(true)
expect("no crew mod: does nothing", r8 == nil and why8 == "NPC Crew isn't running" and pcall(tick))
BanditsNPC = keepB
mp = true
local cnt = setCalls + removeCalls
EZ.newZone("MP", "farm")
expect("multiplayer client: does nothing", M.sync(true) == nil and setCalls + removeCalls == cnt)
mp = false

realprint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then error("failures") end
