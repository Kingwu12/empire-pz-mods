-- Mock test for 59_CrewAutoBase.lua (30 Nov 2026): the crew's base area is drawn from the Empire base.
-- The crew mod below is a faithful copy of what 59 depends on in NPC Crew v3.14 (Workshop 3800132623):
--   SiteRules.CheckBaseParts (far, overlap, island; the reservation of a foreign beacon is off in single player),
--   touch/overlap, Zones.Set's base branch (check, then append to the area with the 64-piece cap, or a new area),
--   Zones.Base, Zones.Contains, BeaconRegistry.Sites/KeyFor/MySites, and PushSite replacing the stored record.
-- The Empire zones are the real EmpireZones_Core.lua (SRC2).
-- Run: node tests/chores/runner.js EmpireQoL/42/media/lua/client/59_CrewAutoBase.lua tests/chores/crewautobase_test.lua \
--        EmpireZones/42/media/lua/shared/EmpireZones_Core.lua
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
function P:getUsername() return "player" end
function getSpecificPlayer() return P end
SandboxVars = {BanditsNPC = {BaseAreaRadius = 75}}

-- ---------- NPC Crew (copy) ----------
local floor, abs, max, min = math.floor, math.abs, math.max, math.min
BanditsNPC = {SiteRules = {RADIUS_MIN = 45, RADIUS_MAX = 75}, Zones = {}, BeaconRegistry = {}}
local SR, Z, R = BanditsNPC.SiteRules, BanditsNPC.Zones, BanditsNPC.BeaconRegistry
function SR.Radius()
  local sv = SandboxVars and SandboxVars.BanditsNPC
  local n = sv and tonumber(sv.BaseAreaRadius)
  if n == nil then return SR.RADIUS_MIN end
  n = floor(n); if n < SR.RADIUS_MIN then n = SR.RADIUS_MIN end; if n > SR.RADIUS_MAX then n = SR.RADIUS_MAX end
  return n
end
local function baseZone(site)
  if type(site) ~= "table" or type(site.zones) ~= "table" then return nil end
  for i = 1, #site.zones do local zn = site.zones[i]; if type(zn) == "table" and zn.kind == "base" and type(zn.parts) == "table" then return zn end end
end
local function norm(p)
  local x1, y1, x2, y2 = tonumber(p.x1), tonumber(p.y1), tonumber(p.x2), tonumber(p.y2)
  if not (x1 and y1 and x2 and y2) then return nil end
  return {x1 = min(x1, x2), y1 = min(y1, y2), x2 = max(x1, x2), y2 = max(y1, y2)}
end
local function overlap(a, b) return a.x1 <= b.x2 and b.x1 <= a.x2 and a.y1 <= b.y2 and b.y1 <= a.y2 end
local function touch(a, b) return a.x1 <= b.x2 + 1 and b.x1 <= a.x2 + 1 and a.y1 <= b.y2 + 1 and b.y1 <= a.y2 + 1 end
function SR.CheckBaseParts(site, parts, sites, ownKey)
  local bx, by = floor(site.x), floor(site.y)
  local beacon = {x1 = bx, y1 = by, x2 = bx, y2 = by}
  local own = {}
  local oz = baseZone(site)
  if oz then for i = 1, #oz.parts do own[#own + 1] = norm(oz.parts[i]) end end
  local foreign = {}
  for key, other in pairs(sites) do
    if key ~= ownKey and other ~= site then
      local fz = baseZone(other)
      if fz then for i = 1, #fz.parts do foreign[#foreign + 1] = {r = norm(fz.parts[i]), who = tostring(other.owner or key)} end end
    end
  end
  local accepted, limit = {}, SR.Radius()
  for i = 1, #parts do
    local p = norm(parts[i])
    local far = max(abs(p.x1 - bx), abs(p.x2 - bx), abs(p.y1 - by), abs(p.y2 - by))
    if far > limit then return false, "far", tostring(limit) end
    for j = 1, #foreign do if overlap(p, foreign[j].r) then return false, "overlap", foreign[j].who end end
    local joined = touch(p, beacon)
    if not joined then for j = 1, #own do if touch(p, own[j]) then joined = true; break end end end
    if not joined then for j = 1, #accepted do if touch(p, accepted[j]) then joined = true; break end end end
    if not joined then return false, "island", p.x1 .. "," .. p.y1 .. "-" .. p.x2 .. "," .. p.y2 end
    accepted[#accepted + 1] = p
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
local pushes = 0
function R.PushSite(site)   -- ApplySite stores a fresh record: callers must fetch the site again
  pushes = pushes + 1
  store.sites[R.KeyFor(site.x, site.y, site.z or 0)] = deepcopy(site)
end
Z.KIND = {BASE = "base"}
Z.FLOOR_DOWN, Z.FLOOR_UP = 1, 3
local MAX_PARTS = 64
local setCalls = 0
function Z.Base(site) return baseZone(site) end
function Z.Set(site, kind, parts, z, up)
  setCalls = setCalls + 1
  if type(site.zones) ~= "table" then site.zones = {} end
  if type(parts) ~= "table" or #parts == 0 then return nil end
  local n = {}
  for i = 1, #parts do n[#n + 1] = norm(parts[i]) end
  local zone = {kind = kind, z = floor(z or 0), parts = n, up = max(0, min(3, floor(up or 0)))}
  Z.LastRefusal = nil
  local ok, code, detail = SR.CheckBaseParts(site, n, R.Sites(), R.KeyFor(site.x, site.y, site.z or 0))
  if not ok then Z.LastRefusal = {code = code, detail = detail}; return nil end
  local existing = Z.Base(site)
  if existing then
    if #existing.parts + #n > MAX_PARTS then return nil end
    for i = 1, #n do existing.parts[#existing.parts + 1] = n[i] end
    existing.z = min(existing.z or 0, zone.z)
    R.PushSite(site)
    return existing
  end
  site.zones[#site.zones + 1] = zone
  R.PushSite(site)
  return zone
end
function Z.Contains(zone, x, y, z)
  if not (zone and zone.parts) then return false end
  if z < (zone.z or 0) - 1 or z > (zone.z or 0) + 3 then return false end
  for _, p in ipairs(zone.parts) do if x >= p.x1 and x < p.x2 + 1 and y >= p.y1 and y < p.y2 + 1 then return true end end
  return false
end

-- 54_CrewQoL's label call (records)
local labelled = 0
EmpireCrewQoL = {labelBoxes = function() labelled = labelled + 1; return {} end}

-- ---------- load ----------
assert(load(SRC2, "EmpireZones_Core"))()
assert(load(SRC, "crewautobase"))()
local M = EmpireCrewBase
local EZ = EmpireZones
local n, fails = 0, 0
local function expect(name, c) n = n + 1; if c then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name) end end

local function newSite(x, y, z, owner) local s = {x = x, y = y, z = z or 0, owner = owner, zones = {}}; store.sites[R.KeyFor(x, y, z or 0)] = s; return s end
local function siteAt(x, y, z) return store.sites[R.KeyFor(x, y, z or 0)] end
local function rect(id, x1, y1, x2, y2, z) for x = x1, x2 do for y = y1, y2 do EZ.addTile(id, x, y, z or 0) end end end
local function hole(id, x1, y1, x2, y2, z) for x = x1, x2 do for y = y1, y2 do EZ.removeTile(id, x, y, z or 0) end end end
local function tilesOf(id) local t = {}; EZ.forEachTile(EZ.get(id), function(x, y, z) t[#t + 1] = {x, y, z} end); return t end
local function allCovered(zone, tiles, skip)
  for _, t in ipairs(tiles) do
    if not (skip and skip(t)) and not Z.Contains(zone, t[1] + 0.5, t[2] + 0.5, 0) then return false, t[1] .. "," .. t[2] end
  end
  return true
end
local function within(zone, bx, by, lim)
  for _, p in ipairs(zone.parts) do if max(abs(p.x1 - bx), abs(p.x2 - bx), abs(p.y1 - by), abs(p.y2 - by)) > lim then return false end end
  return true
end
local function reset()
  store.sites = {}; md = {}; lines = {}; halos = {}; labelled = 0; setCalls = 0
  EZ.store().zones = {}; EZ.store().nextId = 1
  SandboxVars.BanditsNPC.BaseAreaRadius = 75; mp = false
  P.x, P.y, P.z = 6091.5, 5226.5, 0
end

-- ===== 1. King's save: beacon at 6091,5226 with nothing drawn; an irregular Empire base reaching 49 east =====
reset()
newSite(6091, 5226, 0)
local base = EZ.newZone("Base", "base")
rect(base, 6073, 5214, 6120, 5250)              -- the main yard
rect(base, 6121, 5230, 6140, 5266)              -- the east wing (49 from the beacon)
hole(base, 6100, 5240, 6105, 5245)              -- a pond in the middle
rect(base, 6080, 5215, 6085, 5220, 1)           -- an upper floor
local farm = EZ.newZone("Farm", "farm"); rect(farm, 6000, 5200, 6010, 5210)   -- not a base zone
local kingTiles = tilesOf(base)
fire("OnGameStart")
for _ = 1, M.START_DELAY - 1 do fire("OnTick") end
expect("nothing before the start delay", siteAt(6091, 5226).zones[1] == nil)
fire("OnTick")
local site = siteAt(6091, 5226)
local zone = Z.Base(site)
expect("game start draws the crew base area by itself", zone ~= nil and zone.z == 0)
expect("in one call to the crew mod, every piece accepted by its own rules", setCalls == 1 and Z.LastRefusal == nil)
expect("at most 64 pieces", zone and #zone.parts <= 64)
expect("every Empire base tile is in the crew area", zone and allCovered(zone, kingTiles))
expect("exactly the Empire base: the pond stays out", zone and not Z.Contains(zone, 6102.5, 5242.5, 0)
  and not Z.Contains(zone, 6005.5, 5205.5, 0))
expect("the upper floor counts (the area spans the floors above)", zone and Z.Contains(zone, 6082.5, 5217.5, 1))
expect("all within the crew mod's limit", zone and within(zone, 6091, 5226, 75))
expect("console says what it did", logged("[EmpireCrewBase] beacon 6091,5226,0: crew base area drawn by itself from the Empire base") == 1
  and logged("(exact)") == 1 and logged("past it 0") == 1)
expect("halo tells King", lastHalo() == "green:Crew base area = your Empire base")
expect("standing in the base: boxes labelled for the crew", labelled == 1)
expect("remembered for this beacon", md.EmpireCrewAutoBase and md.EmpireCrewAutoBase.done["6091,5226,0"] == true)
local before = #zone.parts
fire("EveryTenMinutes")
expect("ten minutes later: nothing more", setCalls == 1 and #Z.Base(siteAt(6091, 5226)).parts == before)

-- cleared by hand in the crew window: never redrawn by itself
siteAt(6091, 5226).zones = {}
fire("EveryTenMinutes"); fire("OnGameStart"); for _ = 1, M.START_DELAY do fire("OnTick") end
expect("an area King cleared stays cleared", Z.Base(siteAt(6091, 5226)) == nil and setCalls == 1)

-- ===== 2. the button grows the area with what was painted since =====
local r = M.draw(P, false)
zone = Z.Base(siteAt(6091, 5226))
expect("the menu button draws it again on request", r and r.added > 0 and zone and allCovered(zone, kingTiles))
rect(base, 6141, 5250, 6150, 5260)              -- King paints more base
local more = tilesOf(base)
local was, first = #zone.parts, deepcopy(zone.parts[1])
labelled = 0; halos = {}
r = M.draw(P, false)
zone = Z.Base(siteAt(6091, 5226))
expect("pressing it again adds only the new part", r and r.grew and zone and #zone.parts > was and allCovered(zone, more))
expect("the old pieces stay first", zone and zone.parts[1].x1 == first.x1 and zone.parts[1].y1 == first.y1
  and zone.parts[1].x2 == first.x2 and zone.parts[1].y2 == first.y2)
expect("grown halo", lastHalo() == "green:Crew area grown to cover your Empire base")
expect("standing inside: boxes labelled again", labelled == 1)
halos = {}
r = M.draw(P, false)
expect("everything covered: says so, changes nothing", r and r.added == 0 and lastHalo() == "green:Crew area already covers your Empire base")

-- ===== 3. a hand-drawn area: left alone by itself, grown by the button =====
reset()
local s3 = newSite(6091, 5226, 0)
s3.zones = {{kind = "base", z = 0, up = 0, parts = {{x1 = 6085, y1 = 5220, x2 = 6095, y2 = 5230}}}}
base = EZ.newZone("Base", "base"); rect(base, 6073, 5214, 6120, 5250)
fire("OnGameStart"); for _ = 1, M.START_DELAY do fire("OnTick") end
expect("hand-drawn area: game start leaves it alone", setCalls == 0 and #Z.Base(siteAt(6091, 5226)).parts == 1
  and md.EmpireCrewAutoBase.done["6091,5226,0"] == true)
r = M.draw(P, false)
zone = Z.Base(siteAt(6091, 5226))
expect("button: King's own piece kept, the rest added", zone.parts[1].x1 == 6085 and zone.parts[1].x2 == 6095
  and allCovered(zone, tilesOf(base)) and #zone.parts <= 64)

-- ===== 4. limit 45 (if the limit could not be raised): the far part is left out, nothing refused =====
reset()
SandboxVars.BanditsNPC.BaseAreaRadius = 45
newSite(6091, 5226, 0)
base = EZ.newZone("Base", "base"); rect(base, 6073, 5214, 6140, 5250)
r = M.draw(P, false)
zone = Z.Base(siteAt(6091, 5226))
expect("limit 45: drawn, nothing past 45", zone and within(zone, 6091, 5226, 45) and Z.LastRefusal == nil)
expect("limit 45: the part within 45 is covered", allCovered(zone, tilesOf(base), function(t) return abs(t[1] - 6091) > 45 end))
expect("limit 45: console counts what was left out", r.past == 4 * 37 and logged("past it 148") == 1)

-- ===== 5. a scattered base needs more than 64 rectangles: merged into bigger cells =====
reset()
newSite(6091, 5226, 0)
base = EZ.newZone("Base", "base")
local seed = 12345
local function rnd(k) seed = (seed * 1103515245 + 12345) % 2147483648; return seed % k end
for x = 6061, 6121 do for y = 5196, 5256 do if (x + y) % 2 == 0 or rnd(3) == 0 then EZ.addTile(base, x, y, 0) end end end
r = M.draw(P, false)
zone = Z.Base(siteAt(6091, 5226))
expect("scattered: fits in 64 pieces with bigger cells", zone and #zone.parts <= 64 and r.cell ~= 1 and setCalls == 1)
expect("scattered: every painted tile covered", zone and allCovered(zone, tilesOf(base)))
expect("scattered: within the limit", zone and within(zone, 6091, 5226, 75))

-- ===== 6. beacon outside the Empire base: a one-tile path to it =====
reset()
newSite(6091, 5226, 0)
base = EZ.newZone("Base", "base"); rect(base, 6100, 5230, 6120, 5250)
P.x, P.y = 6050.5, 5226.5
r = M.draw(P, false)
zone = Z.Base(siteAt(6091, 5226))
expect("beacon outside: path added and the base drawn", r and r.path and zone and allCovered(zone, tilesOf(base)) and Z.LastRefusal == nil)
expect("the path starts at the beacon", Z.Contains(zone, 6091.5, 5226.5, 0) and Z.Contains(zone, 6099.5, 5226.5, 0))
expect("console says so", logged("path from the beacon yes") == 1)
expect("not standing inside: boxes not labelled, console says how", labelled == 0 and logged("boxes not labelled now") == 1)

-- ===== 7. a part of the Empire base that doesn't join the beacon is left out =====
reset()
newSite(6091, 5226, 0)
base = EZ.newZone("Base", "base"); rect(base, 6080, 5220, 6100, 5235); rect(base, 6130, 5260, 6135, 5265)
r = M.draw(P, false)
zone = Z.Base(siteAt(6091, 5226))
expect("joined part drawn, the far-off island left out", zone and Z.Contains(zone, 6090.5, 5230.5, 0)
  and not Z.Contains(zone, 6132.5, 5262.5, 0) and r.islands == 1 and logged("not joined to the beacon 36") == 1)

-- ===== 8. NPC Crew refuses part (another beacon's base under it): keeps what it accepts =====
reset()
newSite(6091, 5226, 0)
local other = newSite(6200, 5226, 0, "neighbour")
other.zones = {{kind = "base", z = 0, up = 0, parts = {{x1 = 6110, y1 = 5214, x2 = 6125, y2 = 5240}}}}
base = EZ.newZone("Base", "base"); rect(base, 6073, 5214, 6100, 5240); rect(base, 6101, 5214, 6130, 5225)
r = M.draw(P, false)
zone = Z.Base(siteAt(6091, 5226))
expect("refused piece: the rest still drawn", zone and Z.Contains(zone, 6080.5, 5230.5, 0) and r.refused == 1
  and not Z.Contains(zone, 6115.5, 5220.5, 0))
expect("console names the refusal", logged("(overlap)") == 1)

-- ===== 9. the area already has 63 pieces: the rest goes in as one =====
reset()
local s9 = newSite(6091, 5226, 0)
local parts = {}
for i = 0, 62 do parts[#parts + 1] = {x1 = 6091 + i, y1 = 5226, x2 = 6091 + i, y2 = 5226} end
s9.zones = {{kind = "base", z = 0, up = 0, parts = parts}}
base = EZ.newZone("Base", "base"); rect(base, 6073, 5214, 6100, 5240); hole(base, 6080, 5220, 6085, 5222)
r = M.draw(P, false)
zone = Z.Base(siteAt(6091, 5226))
expect("piece budget: stays at 64, still covers the base", zone and #zone.parts == 64 and allCovered(zone, tilesOf(base)))
halos = {}
r = M.draw(P, false)
expect("full: nothing new to add says covered", r and r.added == 0)

-- ===== 10. what can't be done is said, never thrown =====
reset()
r = M.draw(P, false)
expect("no beacon: says so", r == nil and lastHalo() == "red:Place your crew beacon first")
newSite(6091, 5226, 0)
r = M.draw(P, false)
expect("no Empire base painted: says so", r == nil and lastHalo() == "red:Paint your Empire base first (Empire menu, Base zone)")
base = EZ.newZone("Base", "base"); rect(base, 6300, 5226, 6310, 5230)
r = M.draw(P, false)
expect("Empire base out of reach: says so", r == nil and lastHalo() == "red:Your Empire base is more than 75 tiles from the crew beacon")
lines = {}
for _ = 1, 3 do fire("EveryTenMinutes") end
expect("by itself: the reason goes to the console once, no halo", logged("by itself: Your Empire base is more than 75") == 1
  and lastHalo() == "red:Your Empire base is more than 75 tiles from the crew beacon")
mp = true; lines = {}
fire("EveryTenMinutes")
expect("multiplayer client: never by itself", #lines == 0 and setCalls == 0)
mp = false
local keep = BanditsNPC; BanditsNPC = nil
r = M.draw(P, false)
expect("no crew mod: says so", r == nil and lastHalo() == "red:NPC Crew isn't running" and M.ready() == false)
BanditsNPC = keep
local keepEZ = EmpireZones; EmpireZones = nil
r = M.draw(P, false)
expect("no Empire Zones: says so", r == nil and lastHalo() == "red:Empire Zones isn't running")
EmpireZones = keepEZ
expect("ready with both mods", M.ready() == true)
expect("the menu's call is there", type(EmpireQoL_CrewAutoBase) == "function")

realprint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then os.exit(1) end
