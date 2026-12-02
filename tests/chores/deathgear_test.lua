-- Mock regression for the reanimated.bin gear-only retry in 51_DeathRecovery.lua.
local handlers = {}
Events = setmetatable({}, {__index = function(t, name)
  local e = {
    Add = function(f) handlers[name] = handlers[name] or {}; table.insert(handlers[name], f) end,
    Remove = function(f)
      for i = #(handlers[name] or {}), 1, -1 do if handlers[name][i] == f then table.remove(handlers[name], i) end end
    end,
  }
  rawset(t, name, e); return e
end})
local function fire(name, ...)
  local copy = {}; for i, h in ipairs(handlers[name] or {}) do copy[i] = h end
  for _, h in ipairs(copy) do h(...) end
end
local realprint, lines = print, {}
print = function(s) lines[#lines + 1] = tostring(s) end
local checks, fails = 0, 0
local function expect(name, ok)
  checks = checks + 1
  if ok then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name) end
end

local function list(values)
  return {size = function() return #values end, get = function(_, i) return values[i + 1] end}
end
local function container(values)
  local c = {values = values}
  function c:getItems() return list(self.values) end
  function c:Remove(item) for i, v in ipairs(self.values) do if v == item then table.remove(self.values, i); return end end end
  function c:AddItem(item) self.values[#self.values + 1] = item; return item end
  function c:setDrawDirty() self.dirty = true end
  return c
end

local request = {"status=armed", "mode=gear", "token=glen-gear-3", "player=Glen Wong",
  "deathX=5642.5", "deathY=6453.2", "deathZ=0", "searchRadius=160", "maxTicks=600",
  "homeX=6076.5", "homeY=5268.5", "homeZ=0"}
local written = ""
function getFileReader()
  local i = 0
  return {readLine = function() i = i + 1; return request[i] end, close = function() end}
end
function getFileWriter()
  written = ""
  return {write = function(_, s) written = written .. s end, close = function() end}
end

local part = {}
function part:RestoreToFullHealth() end function part:SetBitten() end function part:SetInfected() end
function part:SetFakeInfected() end function part:setInfectedWound() end function part:setWoundInfectionLevel() end
local body = {}
function body:RestoreToFullHealth() end function body:setOverallBodyHealth() end function body:setInfected() end
function body:setInfectionTime() end function body:setIsFakeInfected() end function body:getBodyParts() return list({part}) end

local function zombie(name, gear, x, y)
  local first, last = name:match("^(%S+)%s+(.+)$")
  local z = {_type = "IsoZombie", inventory = gear, x = x, y = y, reanimated = true}
  function z:isReanimatedPlayer() return self.reanimated end
  function z:getReanimatedPlayer() return {} end
  function z:getInventory() return self.inventory end
  function z:getDescriptor() return {getForename = function() return first end, getSurname = function() return last end} end
  function z:getX() return self.x end function z:getY() return self.y end function z:getZ() return 0 end
  function z:setReanimatedPlayer(v) self.reanimated = v end
  function z:removeFromWorld() self.worldRemoved = true end function z:removeFromSquare() self.squareRemoved = true end
  return z
end
function instanceof(object, kind) return object and object._type == kind end

local otherGear = container({"old watch"})
local glenGear = container({"M4", "SPAS-12", "legendary backpack", "tactical rig"})
local other = zombie("Other Survivor", otherGear, 5640, 6450)
local glen = zombie("Glen Wong", glenGear, 5644, 6456)
local zombies = {other}
local cell = {getZombieList = function() return list(zombies) end}
function getCell() return cell end

EmpireWaypoints = {home = function() return {x = 6101, y = 5256, z = 0} end}
local data, inventory = {}, container({})
local player = {x = 6101, y = 5256, z = 0, god = false, invisible = false, saves = 0}
function player:getDescriptor() return {getForename = function() return "Glen" end, getSurname = function() return "Wong" end} end
function player:setGodMod(v) self.god = v end function player:isGodMod() return self.god end
function player:setInvisible(v) self.invisible = v end function player:isInvisible() return self.invisible end
function player:setHealth() end function player:getBodyDamage() return body end
function player:getModData() return data end function player:save() self.saves = self.saves + 1 end
function player:getInventory() return inventory end
function player:getX() return self.x end function player:getY() return self.y end function player:getZ() return self.z end
function player:teleportTo(x, y, z) self.x, self.y, self.z = x, y, z end
function getSpecificPlayer() return player end

assert(load(SRC, "51_DeathRecovery"))()
fire("OnCreatePlayer", 0, player)
expect("gear retry teleports under protection to the saved reanimated coordinate",
  player.x == 5642.5 and player.y == 6453.2 and player.god and player.invisible and #(handlers.OnTick or {}) == 1)
fire("OnTick")
expect("it waits when Glen's saved zombie is not streamed in", #inventory.values == 0 and EmpireDeathRecovery.pendingGear ~= nil)
zombies[#zombies + 1] = glen
fire("OnTick")
expect("the named reanimated player supplies the whole inventory", #inventory.values == 4 and #glenGear.values == 0
  and #otherGear.values == 1 and inventory.dirty == true)
expect("only Glen's recovered zombie is detached", glen.worldRemoved and glen.squareRemoved and not glen.reanimated
  and not other.worldRemoved)
expect("Glen returns home healed and the temporary protection is restored", player.x == 6101 and player.y == 5256
  and not player.god and not player.invisible and player.saves == 1)
expect("the successful retry is consumed and its tick worker is removed", written:find("status=used", 1, true)
  and data.empireDeathRecoveryToken == "glen-gear-3" and EmpireDeathRecovery.pendingGear == nil and #(handlers.OnTick or {}) == 0)
expect("the receipt names a completed four-item transfer", (function()
  for _, line in ipairs(lines) do if line:find("GEAR COMPLETE", 1, true) and line:find("items=4", 1, true) then return true end end
end)())

print = realprint
print(string.format("%d checks, %d failed", checks, fails))
if fails > 0 then error(fails .. " checks failed") end
