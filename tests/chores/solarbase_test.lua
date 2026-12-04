-- Mock test for 73_SolarBase.lua (30 Nov 2026): a running battery bank on the painted Empire base powers every painted
-- base tile the way Plysken Solar Revolution powers its own building (chunk:addGeneratorPos per square), and takes
-- exactly those positions back when no bank on the base runs.
-- Mocks follow 42.22.2: IsoChunk is an 8x8 column; addGeneratorPos skips a position it already holds, removeGeneratorPos
-- removes it; getGridSquare is nil where the chunk is not loaded. A bank is an IsoGenerator with sprite
-- solarmod_tileset_01_0, activated only while the solar mod has it on with charge.
-- Run: NODE_PATH=$HOME/node_modules node tests/chores/runner.js EmpireQoL/42/media/lua/client/73_SolarBase.lua \
--          tests/chores/solarbase_test.lua
local handlers = {}
Events = setmetatable({}, {__index = function(t, name)
  local e = {Add = function(f) handlers[name] = handlers[name] or {}; table.insert(handlers[name], f) end,
    Remove = function(f) local h = handlers[name] or {}; for i = #h, 1, -1 do if h[i] == f then table.remove(h, i) end end end}
  rawset(t, name, e); return e end})
local function fire(name, ...) local h = {}; for i, f in ipairs(handlers[name] or {}) do h[i] = f end; for _, f in ipairs(h) do f(...) end end
local function nh(name) return #(handlers[name] or {}) end
local lines = {}
local realprint = print
function print(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end; lines[#lines + 1] = table.concat(t, " ") end
local function saidN(pat) local k = 0; for _, l in ipairs(lines) do if l:find(pat, 1, true) then k = k + 1 end end return k end
local function last() return lines[#lines] end
local n, fails = 0, 0
local function expect(name, c, info) n = n + 1; if c then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name .. (info and ("  -- " .. info) or "")) end end

-- the world -------------------------------------------------------------------------------------------------------
local mp = false
local chunks, squares, unloaded, mdata, zones
local function ck(x, y) return math.floor(x / 8) .. ":" .. math.floor(y / 8) end
local function chunkAt(x, y)
  local k = ck(x, y)
  if not chunks[k] then
    local c = { pos = {}, adds = 0, removes = 0 }
    function c:addGeneratorPos(px, py, pz) self.adds = self.adds + 1; self.pos[px .. "," .. py .. "," .. pz] = true end
    function c:removeGeneratorPos(px, py, pz) self.removes = self.removes + 1; self.pos[px .. "," .. py .. "," .. pz] = nil end
    chunks[k] = c
  end
  return chunks[k]
end
local function powered(x, y, z) return chunkAt(x, y).pos[x .. "," .. y .. "," .. z] == true end
local function list(t) return { size = function() return #t end, get = function(_, i) return t[i + 1] end } end
local function square(x, y, z)
  local k = x .. "," .. y .. "," .. z
  if not squares[k] then
    local objs = {}
    squares[k] = { objs = objs, getObjects = function() return list(objs) end, getChunk = function() return chunkAt(x, y) end }
  end
  return squares[k]
end
local function bank(on) return { class = "IsoGenerator", on = on, getTextureName = function() return "solarmod_tileset_01_0" end,
  isActivated = function(self) return self.on end } end
local function fuelGen() return { class = "IsoGenerator", getTextureName = function() return "appliances_misc_01_0" end,
  isActivated = function() return true end } end
function instanceof(o, cls) return type(o) == "table" and o.class == cls end
function isClient() return mp end
function getCell()
  return {
    getGridSquare = function(_, x, y, z) if unloaded[ck(x, y)] then return nil end return squares[x .. "," .. y .. "," .. z] end,
    getChunk = function(_, cx, cy) local k = cx .. ":" .. cy; if unloaded[k] then return nil end return chunks[k] end,
  }
end
ModData = { getOrCreate = function(k) mdata[k] = mdata[k] or {}; return mdata[k] end }

-- the base: rows 6000..6009 x 5200..5204 at z0 (50 tiles), plus 4 tiles upstairs at z1; and a far piece 6040..6041
local function paint()
  local tiles = {}
  for x = 6000, 6009 do for y = 5200, 5204 do tiles[x .. "," .. y .. ",0"] = true; square(x, y, 0) end end
  for x = 6000, 6001 do for y = 5200, 5201 do tiles[x .. "," .. y .. ",1"] = true; square(x, y, 1) end end
  for x = 6040, 6041 do tiles[x .. ",5200,0"] = true; square(x, 5200, 0) end
  zones = { { type = "base", tiles = tiles }, { type = "farm", tiles = { ["6020,5200,0"] = true } } }
  square(6020, 5200, 0); square(6030, 5230, 0)
end
EmpireZones = { all = function() return zones end,
  parseKey = function(k) local x, y, z = k:match("^(-?%d+),(-?%d+),(-?%d+)$"); return tonumber(x), tonumber(y), tonumber(z) end }
local BASE_TILES = 56

local function reset(src)
  handlers, lines, chunks, squares, unloaded, mdata = {}, {}, {}, {}, {}, {}
  mp = false; EmpireSolarBase = nil
  paint()
  assert(load(src or SRC, "solarbase"))()
end
local function count() local c = 0; for _, ch in pairs(chunks) do for _ in pairs(ch.pos) do c = c + 1 end end return c end
local function addedN() local c = 0; for _ in pairs((mdata.EmpireSolarBase or {}).added or {}) do c = c + 1 end return c end

-- 1. no bank anywhere: nothing happens -------------------------------------------------------------------------------
reset()
expect("registers on every ten minutes and a start tick", nh("EveryTenMinutes") == 1 and nh("OnTick") == 1)
expect("no bank: off, nothing powered, quiet", EmpireSolarBase.check() == "off" and count() == 0 and saidN("[EmpireSolarBase]") == 0)

-- 2. a bank in a base room, switched on with charge -------------------------------------------------------------------
local b = bank(true)
table.insert(square(6003, 5202, 0).objs, b)
chunkAt(6003, 5202).pos["6003,5202,0"] = true            -- the engine's own position for the bank
expect("bank running: on", EmpireSolarBase.check() == "on")
expect("every painted tile is powered, on both floors and the far piece",
  powered(6000, 5200, 0) and powered(6009, 5204, 0) and powered(6001, 5201, 1) and powered(6041, 5200, 0))
expect("not the farm tile, not outside the base", not powered(6020, 5200, 0) and not powered(6030, 5230, 0))
expect("the bank's own square is left to the engine (not in our list)", addedN() == BASE_TILES - 1, tostring(addedN()))
expect("one ON line naming the bank", saidN("base power ON") == 1 and last():find("6003,5202,0", 1, true) ~= nil, last())

-- 3. next pass: still on, no second line, no duplicates
local before = count()
expect("second pass: on, quiet, no duplicate positions", EmpireSolarBase.check() == "on" and saidN("[EmpireSolarBase]") == 1 and count() == before)

-- 4. a fuel generator stands on a base tile: never touched
local g = fuelGen()
table.insert(square(6008, 5204, 0).objs, g)
EmpireSolarBase.check()
expect("a fuel generator's square stays in our list only until we leave it (it already had our position)", powered(6008, 5204, 0))

-- 5. the batteries run flat: the bank's generator is deactivated -> everything we added comes back off
b.on = false
expect("bank stopped: off", EmpireSolarBase.check() == "off")
expect("all our positions gone", addedN() == 0 and not powered(6000, 5200, 0) and not powered(6041, 5200, 0) and not powered(6001, 5201, 1))
expect("the bank's own engine position untouched", powered(6003, 5202, 0))
expect("the fuel generator's square not touched by the removal", powered(6008, 5204, 0))
expect("one OFF line", saidN("base power OFF") == 1, last())
expect("off again: quiet", EmpireSolarBase.check() == "off" and saidN("[EmpireSolarBase]") == 2)

-- 6. back on; part of the base not loaded: those tiles wait, then fill in when loaded
reset()
b = bank(true); table.insert(square(6003, 5202, 0).objs, b)
unloaded[ck(6040, 5200)] = true
EmpireSolarBase.check()
expect("far piece not loaded: the rest powered, the line says 2 wait", powered(6000, 5200, 0) and last():find("2 more", 1, true) ~= nil, last())
unloaded = {}
EmpireSolarBase.check()
expect("far piece loaded: powered on the next pass", powered(6040, 5200, 0) and powered(6041, 5200, 0))

-- 7. walking away: the bank's chunk unloads -> unknown, nothing taken away
unloaded[ck(6003, 5202)] = true
expect("bank not loaded: unknown, power left as it is", EmpireSolarBase.check() == "unknown" and powered(6041, 5200, 0))
unloaded = {}

-- 8. bank off while the far piece is unloaded: the rest goes off now, the far piece when it loads
b.on = false
unloaded[ck(6040, 5200)] = true
EmpireSolarBase.check()
expect("off with a piece unloaded: loaded tiles off, 2 kept for later", not powered(6000, 5200, 0) and addedN() == 2 and last():find("2 more", 1, true) ~= nil, last())
unloaded = {}
EmpireSolarBase.check()
expect("piece loaded: its positions removed too", addedN() == 0 and not powered(6040, 5200, 0))

-- 9. a reload in between: the list lives in ModData, so the next session still takes them back
reset()
b = bank(true); table.insert(square(6003, 5202, 0).objs, b)
chunkAt(6003, 5202).pos["6003,5202,0"] = true            -- the engine's own position for the bank
EmpireSolarBase.check()
local saved = mdata
EmpireSolarBase = nil; handlers = {}
assert(load(SRC, "solarbase"))()
mdata = saved
b.on = false
EmpireSolarBase.check()
expect("after a reload: off still removes every position it added", addedN() == 0 and not powered(6000, 5200, 0) and powered(6003, 5202, 0))

-- 10. un-painting part of the base while the bank runs: those tiles go back to normal
reset()
b = bank(true); table.insert(square(6003, 5202, 0).objs, b)
EmpireSolarBase.check()
zones[1].tiles["6040,5200,0"] = nil; zones[1].tiles["6041,5200,0"] = nil
EmpireSolarBase.check()
expect("tiles no longer painted: unpowered, the rest still on", not powered(6040, 5200, 0) and powered(6009, 5204, 0) and addedN() == BASE_TILES - 3)

-- 11. a bank outside the painted base does nothing
reset()
table.insert(square(6030, 5230, 0).objs, bank(true))
expect("bank outside the base: off, nothing powered", EmpireSolarBase.check() == "off" and count() == 0)

-- 12. the start tick queues a sliced check after ~10 s; the worker finishes it over later frames and leaves
reset()
b = bank(true); table.insert(square(6003, 5202, 0).objs, b)
for _ = 1, 599 do fire("OnTick") end
expect("nothing before 600 ticks", count() == 0)
fire("OnTick")
expect("at 600 ticks: the check is queued, not run inside the startup frame", count() == 0 and EmpireSolarBase.checkBusy())
local startFrames = 0
while EmpireSolarBase.checkBusy() and startFrames < 100 do fire("OnTick"); startFrames = startFrames + 1 end
expect("the startup worker powers the base and removes itself", powered(6000, 5200, 0) and nh("OnTick") == 0 and startFrames > 0,
  "frames " .. startFrames .. ", handlers " .. nh("OnTick"))

-- 13. the ten-minute event takes a bounded slice per frame instead of walking the whole base in its firing frame
reset()
b = bank(true); table.insert(square(6003, 5202, 0).objs, b)
EmpireSolarBase.ASYNC_WORK = 5
fire("EveryTenMinutes")
expect("ten-minute event only queues the base-power pass", count() == 0 and EmpireSolarBase.checkBusy())
fire("OnTick")
expect("one small worker slice does not finish the base walk", count() == 0 and EmpireSolarBase.checkBusy())
local sliceFrames = 1
while EmpireSolarBase.checkBusy() and sliceFrames < 1000 do fire("OnTick"); sliceFrames = sliceFrames + 1 end
expect("sliced ten-minute pass reaches the same powered result over multiple frames",
  powered(6000, 5200, 0) and powered(6041, 5200, 0) and sliceFrames > 10, "frames " .. sliceFrames)

-- 14. multiplayer client, no Empire Zones, a broken world: quiet
reset(); mp = true
table.insert(square(6003, 5202, 0).objs, bank(true))
expect("multiplayer client: nothing", EmpireSolarBase.check() == nil and count() == 0)
reset(); local z = EmpireZones; EmpireZones = nil
expect("no Empire Zones: nothing", EmpireSolarBase.check() == nil and count() == 0)
EmpireZones = z
reset(); local gc = getCell; getCell = function() error("boom") end
local ok = pcall(function() EmpireSolarBase.check(); EmpireSolarBase.check() end)
expect("a failing world read: no error out, one line", ok and saidN("check failed") == 1)
getCell = gc

-- 15. (2 Dec 2026) King's log: this pass took about 50 ms every ten minutes. The painted tiles are read once per zone
-- change (EmpireZones.version, bumped by every paint), and a pass looks at each tile's square once, not twice.
local function costScene(src)
  reset(src)
  EmpireZones.version = 1
  local pk, parses, looks = EmpireZones.parseKey, 0, 0
  EmpireZones.parseKey = function(k) parses = parses + 1; return pk(k) end
  for _, sq in pairs(squares) do local g = sq.getObjects; sq.getObjects = function(...) looks = looks + 1; return g(...) end end
  local bk = bank(true); table.insert(square(6003, 5202, 0).objs, bk)
  local r = {first = EmpireSolarBase.check() == "on" and powered(6041, 5200, 0)}
  parses, looks = 0, 0
  r.on = EmpireSolarBase.check() == "on" and count() == BASE_TILES - 1
  r.parses, r.looks = parses, looks
  zones[1].tiles["6040,5200,0"] = nil; zones[1].tiles["6041,5200,0"] = nil
  EmpireZones.version = 2
  EmpireSolarBase.check()
  r.unpaint = not powered(6040, 5200, 0) and powered(6009, 5204, 0) and addedN() == BASE_TILES - 3
  bk.on = false
  r.off = EmpireSolarBase.check() == "off" and addedN() == 0
  EmpireZones.parseKey, EmpireZones.version = pk, nil
  r.ok = r.first and r.on and r.parses == 0 and r.looks == BASE_TILES and r.unpaint and r.off
  r.info = "parses " .. r.parses .. ", looks " .. r.looks .. ", unpaint " .. tostring(r.unpaint) .. ", off " .. tostring(r.off)
  return r
end
local cs = costScene()
expect("the same powering, the tiles read once per zone change, each square looked at once a pass", cs.ok, cs.info)
local MUTANTS = {
  {"the tile list rebuilt every pass", "    if type(ver) == \"number\" and tilesCache.list and", "    if false and tilesCache.list and"},
  {"a paint not seen (the version ignored)", "tilesCache.ver == ver and tilesCache.zones == zs", "true"},
  {"each square looked at twice", "                    if not w.gens[w.i] then", "                    if not generatorOn(sq) then"},
}
for _, mu in ipairs(MUTANTS) do
  local a, z2 = SRC:find(mu[2], 1, true)
  if not a then expect("mutation '" .. mu[1] .. "' applies", false)
  else
    local ok2, r = pcall(costScene, SRC:sub(1, a - 1) .. mu[3] .. SRC:sub(z2 + 1))
    expect("mutation '" .. mu[1] .. "' is caught", ok2 and r.ok == false, ok2 and r.info or tostring(r))
  end
end
reset()

realprint(n .. " checks, " .. fails .. " failed")
if fails > 0 then error("solarbase: " .. fails .. " failed") end
