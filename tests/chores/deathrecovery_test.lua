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

local request = {"status=armed", "token=death-1", "player=Glen Wong"}
local written = ""
function getFileReader()
  local i = 0
  return {readLine = function() i = i + 1; return request[i] end, close = function() end}
end
function getFileWriter()
  written = ""
  return {write = function(_, s) written = written .. s end, close = function() end}
end
HaloTextHelper = {addText = function() end, getColorGreen = function() return {} end}

local part = {heals = 0}
function part:RestoreToFullHealth() self.heals = self.heals + 1 end
function part:SetBitten(v) self.bitten = v end
function part:SetInfected(v) self.infected = v end
function part:SetFakeInfected(v) self.fake = v end
function part:setInfectedWound(v) self.wound = v end
function part:setWoundInfectionLevel(v) self.level = v end
local parts = {size = function() return 1 end, get = function() return part end}
local body = {heals = 0, infected = true}
function body:RestoreToFullHealth() self.heals = self.heals + 1 end
function body:setOverallBodyHealth(v) self.health = v end
function body:setInfected(v) self.infected = v end
function body:setInfectionTime(v) self.infectionTime = v end
function body:setIsFakeInfected(v) self.fake = v end
function body:getBodyParts() return parts end
local stats = {}
for _, k in ipairs({"Hunger", "Thirst", "Fatigue", "Endurance"}) do stats["set" .. k] = function(_, v) stats[k] = v end end
local data = {}
local player = {god = false, invisible = false, health = 0, saves = 0}
function player:getDescriptor() return {getForename = function() return "Glen" end, getSurname = function() return "Wong" end} end
function player:setGodMod(v) self.god = v end function player:isGodMod() return self.god end
function player:setInvisible(v) self.invisible = v end function player:isInvisible() return self.invisible end
function player:setHealth(v) self.health = v end
function player:getBodyDamage() return body end function player:getStats() return stats end
function player:getModData() return data end function player:save() self.saves = self.saves + 1 end
function getSpecificPlayer() return player end

assert(load(SRC, "51_DeathRecovery"))()
fire("OnCreatePlayer", 0, player)
expect("armed request immediately restores fatal state", player.god and player.invisible and player.health == 1
  and body.infected == false and body.health == 100 and part.heals == 1)
expect("recovery adds one temporary tick handler", #(handlers.OnTick or {}) == 1)
for _ = 1, 1800 do fire("OnTick") end
expect("protection is removed and repaired player is saved once", not player.god and not player.invisible and player.saves == 1)
expect("request is marked used and token is stored on the player", written:find("status=used", 1, true)
  and data.empireDeathRecoveryToken == "death-1")
expect("temporary tick handler removes itself", #(handlers.OnTick or {}) == 0)
fire("OnGameStart")
expect("the same token never heals twice", #(handlers.OnTick or {}) == 0 and player.saves == 1)

print = realprint
print(string.format("%d checks, %d failed", checks, fails))
if fails > 0 then error(fails .. " checks failed") end
