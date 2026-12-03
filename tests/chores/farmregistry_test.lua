-- Mock regression for the dead-crop registry sweeper in 02_PerformanceGuard.lua.
local clock = 1000
function getTimestampMs() return clock end
local client = false
function isClient() return client end

local starts, ticks, hours = {}, {}, {}
local function event(list)
  return {
    Add = function(f) for _, old in ipairs(list) do if old == f then return end end; list[#list + 1] = f end,
    Remove = function(f) for i, old in ipairs(list) do if old == f then table.remove(list, i); return end end end,
  }
end
Events = {OnGameStart = event(starts), OnTick = event(ticks), EveryHours = event(hours)}
local function fire(list)
  local copy = {}; for i, f in ipairs(list) do copy[i] = f end
  for _, f in ipairs(copy) do f() end
end

SandboxVars = {}
local objects = {}
local normalRemovals, directRemovals, vanillaUpdates = 0, 0, 0
local system = {}
function system:getLuaObjectCount() return #objects end
function system:getLuaObjectByIndex(i) return objects[i] end
function system:getLuaObjectAt(x, y, z)
  assert(type(x) == "number" and type(y) == "number" and type(z) == "number", "nil coordinate reached Java lookup")
  for _, obj in ipairs(objects) do if obj.x == x and obj.y == y and obj.z == z then return obj end end
end
function system:removeLuaObject(obj)
  for i, old in ipairs(objects) do
    if old == obj then
      table.remove(objects, i); directRemovals = directRemovals + 1
      -- B42's Java GlobalObject owns this shared mod-data table and clears its coordinates on removal.
      obj.x, obj.y, obj.z = nil, nil, nil
      return
    end
  end
end
function system:removePlant(obj)
  normalRemovals = normalRemovals + 1
  self:removeLuaObject(obj)
end

local originalEveryTenMinutes = function(self) vanillaUpdates = vanillaUpdates + 1 end
SFarmingSystem = {instance = system, EveryTenMinutes = originalEveryTenMinutes}
for i = 1, 120 do
  local state = i % 3 == 0 and "seeded" or (i % 4 == 0 and "rotten" or "dead")
  if i == 1 then state = "destroy" end
  if i == 2 then state = "destroyed" end
  if i == 4 then state = "harvested" end
  local obj = {x = i, y = 10, z = 0, state = state, loaded = i % 2 == 0}
  function obj:getSquare() return self.loaded and {} or nil end
  objects[#objects + 1] = obj
end

local lines, realPrint = {}, print
print = function(s) lines[#lines + 1] = tostring(s) end
local f, err = load(SRC, "02_PerformanceGuard"); assert(f, err); f()

local fails, n = 0, 0
local function expect(name, cond)
  n = n + 1
  if cond then realPrint("PASS " .. name) else fails = fails + 1; realPrint("FAIL " .. name) end
end

expect("one startup and one hourly handler register", #starts == 1 and #hours == 1)
fire(starts)
expect("startup patches vanilla farming and arms a sliced scan", EmpirePerformance.farmingRegistryPatched == true
  and EmpirePerformance.farmSweep.active == true and #ticks == 2)

SFarmingSystem.EveryTenMinutes(SFarmingSystem.instance)
expect("the vanilla update is deferred while the oversized registry is being cleaned",
  vanillaUpdates == 0 and EmpirePerformance.farmSweep.pendingUpdate == true)

fire(ticks)
expect("the first tick is bounded instead of deleting the entire registry in one frame",
  #objects == 88 and EmpirePerformance.farmSweep.active == true and #ticks == 1)

local guard = 0
while #ticks > 0 and guard < 10 do fire(ticks); guard = guard + 1 end
expect("all terminal records are removed and all forty live crops remain", #objects == 40
  and EmpirePerformance.farmLastSweep.removed == 80)
local allLive = true
for _, obj in ipairs(objects) do if obj.state ~= "seeded" then allLive = false end end
expect("the cleanup never removes a live crop", allLive)
expect("loaded plants use vanilla removal and unloaded tombstones use direct registry removal",
  normalRemovals > 0 and directRemovals == 80)
expect("the deferred vanilla update runs once on the following tick", vanillaUpdates == 1)
expect("the tick handler removes itself after cleanup and catch-up", #ticks == 0)
local summaries = 0
for _, line in ipairs(lines) do if line:find("Farm registry cleaned in slices", 1, true) then summaries = summaries + 1 end end
expect("one useful cleanup summary is logged", summaries == 1 and lines[#lines]:find("120 -> 40 records", 1, true) ~= nil)

fire(hours)
expect("hourly maintenance arms for future terminal plants", #ticks == 1)
fire(ticks)
expect("a clean hourly pass stays silent and leaves no permanent tick", #objects == 40 and #ticks == 0 and #lines == 1)

local dead = {x = 999, y = 10, z = 0, state = "rotten"}
function dead:getSquare() return nil end
objects[#objects + 1] = dead
fire(hours); fire(ticks)
expect("hourly maintenance prevents another tombstone buildup", #objects == 40 and #ticks == 0)

client = true
expect("multiplayer clients do not mutate the server-owned registry", EmpirePerformance.armFarmSweep("client") == false)

print = realPrint
realPrint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then os.exit(1) end
