-- Mock test for EmpireQoL 51_DeathRecovery.lua.
local handlers = {}
Events = setmetatable({}, {__index = function(t, name)
  local e = {
    Add = function(f) handlers[name] = handlers[name] or {}; table.insert(handlers[name], f) end,
    Remove = function(f)
      for i = #(handlers[name] or {}), 1, -1 do if handlers[name][i] == f then table.remove(handlers[name], i) end end
    end
  }
  rawset(t, name, e); return e
end})
local function fire(name, ...)
  local copy = {}; for i, h in ipairs(handlers[name] or {}) do copy[i] = h end
  for _, h in ipairs(copy) do h(...) end
end
local realprint = print; print = function() end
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

local request = {"status=armed", "token=death-2", "player=Glen Wong", "clearRadius=20",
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

local part = {heals = 0}
function part:RestoreToFullHealth() self.heals = self.heals + 1 end
function part:SetBitten(v) self.bitten = v end
function part:SetInfected(v) self.infected = v end
function part:SetFakeInfected(v) self.fake = v end
function part:setInfectedWound(v) self.wound = v end
function part:setWoundInfectionLevel(v) self.level = v end
local parts = list({part})
local body = {heals = 0, infected = true}
function body:RestoreToFullHealth() self.heals = self.heals + 1 end
function body:setOverallBodyHealth(v) self.health = v end
function body:setInfected(v) self.infected = v end
function body:setInfectionTime(v) self.infectionTime = v end
function body:setIsFakeInfected(v) self.fake = v end
function body:getBodyParts() return parts end

local corpseGear = container({"rifle", "armour"})
local zombieGear = container({"backpack"})
local corpse = {_type = "IsoDeadBody"}
function corpse:isPlayer() return true end function corpse:getContainer() return corpseGear end
local function zombie(reanimated, bandit, gear)
  local z = {_type = "IsoZombie", reanimated = reanimated, bandit = bandit, inventory = gear or container({})}
  function z:isReanimatedPlayer() return self.reanimated end
  function z:getReanimatedPlayer() return self.reanimated and {} or nil end
  function z:getInventory() return self.inventory end
  function z:getVariableBoolean(name) return name == "Bandit" and self.bandit end
  function z:isDead() return false end
  function z:getX() return 100 end function z:getY() return 100 end function z:getZ() return 0 end
  function z:removeFromWorld() self.worldRemoved = true end
  function z:removeFromSquare() self.squareRemoved = true end
  return z
end
local reanimated = zombie(true, false, zombieGear)
local vanilla = zombie(false, false)
local crew = zombie(false, true)
function instanceof(object, kind) return object and object._type == kind end

local deathSquare = {getStaticMovingObjects = function() return list({corpse}) end,
  getMovingObjects = function() return list({reanimated, vanilla, crew}) end}
local emptySquare = {getStaticMovingObjects = function() return list({}) end,
  getMovingObjects = function() return list({}) end}
local cell = {}
function cell:getGridSquare(x, y, z) if x == 100 and y == 100 and z == 0 then return deathSquare end return emptySquare end
function cell:getZombieList() return list({reanimated, vanilla, crew}) end
function getCell() return cell end

EmpireWaypoints = {home = function() return {x = 6091.5, y = 5226.5, z = 0} end}
local data, inventory = {}, container({})
local player = {god = false, invisible = false, health = 0, saves = 0, x = 100, y = 100, z = 0}
function player:getDescriptor() return {getForename = function() return "Glen" end, getSurname = function() return "Wong" end} end
function player:setGodMod(v) self.god = v end function player:isGodMod() return self.god end
function player:setInvisible(v) self.invisible = v end function player:isInvisible() return self.invisible end
function player:setHealth(v) self.health = v end
function player:getBodyDamage() return body end
function player:getModData() return data end function player:save() self.saves = self.saves + 1 end
function player:getInventory() return inventory end
function player:getX() return self.x end function player:getY() return self.y end function player:getZ() return self.z end
function player:teleportTo(x, y, z) self.x, self.y, self.z = x, y, z end
function getSpecificPlayer() return player end

assert(load(SRC, "51_DeathRecovery"))()
fire("OnCreatePlayer", 0, player)
expect("fatal state is healed synchronously", player.health == 1 and body.infected == false and body.health == 100 and part.heals == 2)
expect("all gear is recovered from corpse and reanimated player", #inventory.values == 3
  and #corpseGear.values == 0 and #zombieGear.values == 0 and inventory.dirty == true)
expect("nearby vanilla zombies are removed but Empire crew is preserved", reanimated.worldRemoved and vanilla.worldRemoved
  and not crew.worldRemoved)
expect("player is teleported to Empire base before control returns", player.x == 6091.5 and player.y == 5226.5 and player.z == 0)
expect("safe state is saved immediately without a tick handler", player.saves == 1 and not player.god and not player.invisible
  and #(handlers.OnTick or {}) == 0)
expect("request is marked used and token is stored", written:find("status=used", 1, true)
  and data.empireDeathRecoveryToken == "death-2")
fire("OnGameStart")
expect("the same recovery token cannot run twice", player.saves == 1 and #inventory.values == 3)

print = realprint
print(string.format("%d checks, %d failed", checks, fails))
if fails > 0 then error(fails .. " checks failed") end
