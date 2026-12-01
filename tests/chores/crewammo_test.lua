-- Mock test for 60_CrewAmmo.lua (30 Nov 2026): Guns of Marz boxes and cartons registered with NPC Crew in place, and
-- the at-base top-up from boxed ammo (loose first, then as few boxes as cover the shortfall, a carton opened into 12
-- boxes when there is nothing else), with its skips.
-- Run: node tests/chores/runner.js EmpireQoL/42/media/lua/client/60_CrewAmmo.lua tests/chores/crewammo_test.lua
local handlers = {}
Events = setmetatable({}, {__index = function(t, name)
  local e = {Add = function(f) handlers[name] = handlers[name] or {}; table.insert(handlers[name], f) end, Remove = function() end}
  rawset(t, name, e); return e end})
local function fire(name, ...) for _, h in ipairs(handlers[name] or {}) do h(...) end end
local lines = {}
local realprint = print
function print(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end; lines[#lines + 1] = table.concat(t, " ") end
local n, fails = 0, 0
local function expect(name, c) n = n + 1; if c then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name) end end

local nowMs = 1000000
function getTimestampMs() return nowMs end
local mp = false
function isClient() return mp end

-- items the game knows (Guns of Marz 5.56 round deliberately missing)
local KNOWN = { ["MarzGuns.9x19_Box"] = true, ["SWMG.9x19_Bullet"] = true, ["MarzGuns.9x19_Carton"] = true,
                ["MarzGuns.556x45_Box"] = true, ["MarzGuns.556x45_Carton"] = true, ["Base.Bullets9mmBox"] = true }
local sm = { FindItem = function(_, ft) if KNOWN[ft] then return { getDisplayName = function() return ft end } end return nil end }
function getScriptManager() return sm end

local halos = {}
HaloTextHelper = { addTextWithArrow = function(_, t) halos[#halos + 1] = t end, getColorGreen = function() end, getColorRed = function() end }
local P = {}
function getSpecificPlayer() return P end

-- containers and items
local L = {}; L.__index = L
function L:size() return #self.t end
function L:get(i) return self.t[i + 1] end
local function cont(name)
  local c = { name = name, t = {} }
  function c:getItems() return setmetatable({ t = self.t }, L) end
  function c:Remove(it) for i, x in ipairs(self.t) do if x == it then table.remove(self.t, i); it.c = nil; return end end end
  function c:AddItem(ft)
    local it = { ft = ft, fav = false }
    function it:getFullType() return self.ft end
    function it:isFavorite() return self.fav end
    function it:getContainer() return self.c end
    it.c = self; self.t[#self.t + 1] = it; return it
  end
  function c:count(ft) local k = 0; for _, x in ipairs(self.t) do if x.ft == ft then k = k + 1 end end; return k end
  return c
end
local crate1, crate2 = cont("crate1"), cont("crate2")
for _ = 1, 4 do crate1:AddItem("MarzGuns.9x19_Box") end
local cartonItem = crate2:AddItem("MarzGuns.9x19_Carton")

local indexOn = true
local function byType()
  local m = {}
  for _, c in ipairs({ crate1, crate2 }) do
    for _, it in ipairs(c.t) do m[it.ft] = m[it.ft] or { containers = {} }
      local cs = m[it.ft].containers; if cs[#cs] ~= c then cs[#cs + 1] = c end end
  end
  return m
end
local staleMarks = 0   -- EmpireBaseCache.invalidate calls (1 Dec 2026)
EmpireBaseCache = { getNear = function() if not indexOn then return nil end return { byType = byType(), containers = { crate1, crate2 } } end,
                    invalidate = function() staleMarks = staleMarks + 1 end }

-- NPC Crew
local origBoxes = { ["Base.Bullets9mmBox"] = { round = "Base.Bullets9mm", count = 50 } }
local origCartons = { ["Base.Bullets9mmCarton"] = "Base.Bullets9mmBox" }
local gives, syncs = {}, 0
BanditZombie = { CacheLightB = {}, Cache = {} }
local busy, oldGen = {}, {}
BanditsNPC = {
  AMMO_BOXES = origBoxes, AMMO_CARTONS = origCartons,
  IsMine = function(b) return b.mine end,
  AtBase = function(z) return {}, z.atBase end,
  Keep = { Virtual = function(brain, ft) if brain.weapons.primary.round == ft then return brain.rounds end return 0 end },
  Persistence = { ManifestRoom = function() return 1000 end, OldGen = function(z) return oldGen[z] == true end },
  Interact = {
    RoundNameFor = function(g) return g.round end,
    HandoverBusy = function(z) return busy[z] == true end,
    SyncAmmo = function(z)
      syncs = syncs + 1
      local b = z.brain
      for i = #z.inv, 1, -1 do
        local it = z.inv[i]
        local box = BanditsNPC.AMMO_BOXES[it.ft]
        if box and box.round == b.weapons.primary.round then b.rounds = b.rounds + box.count; table.remove(z.inv, i)
        elseif it.ft == b.weapons.primary.round then b.rounds = b.rounds + 1; table.remove(z.inv, i) end
      end
    end,
  },
}
BanditsNPCDialogWindow = { giveToCompanion = function(self, it, ctx)
  local z = self.zombie
  if z.full then return nil, "full" end
  if it.c then it.c:Remove(it) end
  z.inv[#z.inv + 1] = it; gives[#gives + 1] = { z = z, ft = it.ft }; return true end }

local function crew(id, name, rounds, opts)
  opts = opts or {}
  local b = { id = id, fullname = name, mine = opts.mine ~= false, rounds = rounds, npcNoGuns = opts.melee,
              npcFightMs = opts.fight, keepList = opts.keep,
              weapons = { primary = { name = "MarzGuns.Glock17", type = "mag", round = opts.round or "SWMG.9x19_Bullet" } } }
  local z = { brain = b, inv = {}, atBase = opts.atBase ~= false }
  function z:isDead() return false end
  BanditZombie.CacheLightB[id] = { brain = b }; BanditZombie.Cache[id] = z
  return z, b
end
local farOut = {}
EmpireBases = { nearBase = function(z) if farOut[z] then return nil end return { name = "Main" }, true end }
local function clearCrew() BanditZombie.CacheLightB = {}; BanditZombie.Cache = {} end

-- load
assert(load(SRC, "crewammo"))()
fire("OnGameStart")

-- 1. register ----------------------------------------------------------------------------------------------------------
expect("the table objects are the same ones NPC Crew holds (filled in place)", BanditsNPC.AMMO_BOXES == origBoxes and BanditsNPC.AMMO_CARTONS == origCartons)
local b9 = origBoxes["MarzGuns.9x19_Box"]
expect("Guns of Marz 9x19 box registered: 50 SWMG.9x19_Bullet", b9 and b9.round == "SWMG.9x19_Bullet" and b9.count == 50)
expect("its carton registered as 12 of that box", origCartons["MarzGuns.9x19_Carton"] == "MarzGuns.9x19_Box")
expect("a box whose round is not in this game is left out (and so is its carton)", origBoxes["MarzGuns.556x45_Box"] == nil and origCartons["MarzGuns.556x45_Carton"] == nil)
expect("vanilla rows untouched", origBoxes["Base.Bullets9mmBox"].count == 50 and origCartons["Base.Bullets9mmCarton"] == "Base.Bullets9mmBox")
expect("no crates (4 cartons) added", origBoxes["MarzGuns.9x19_Crate"] == nil)
expect("registering again adds nothing", EmpireCrewAmmo.register() == 0)

-- 2. top-up from boxes -------------------------------------------------------------------------------------------------
local zA, bA = crew(1, "Ann", 10)
lines, halos, gives, syncs = {}, {}, {}, 0
EmpireCrewAmmo.tick()
expect("Ann (10 of 60) gets one box, the fewest that cover 50", #gives == 1 and gives[1].ft == "MarzGuns.9x19_Box" and crate1:count("MarzGuns.9x19_Box") == 3)
expect("one SyncAmmo after the hand-over opens it into her counters", syncs == 1 and bA.rounds == 60)
expect("a halo and a console line say what she took", #halos == 1 and halos[1]:find("Ann took 1 box", 1, true) ~= nil)
gives = {}
bA.rounds = 0
EmpireCrewAmmo.tick()
expect("no second look at Ann within the cooldown", #gives == 0)
nowMs = nowMs + EmpireCrewAmmo.cfg.COOLDOWN_MS
EmpireCrewAmmo.tick()
expect("after the cooldown, empty Ann gets two boxes (60 short)", #gives == 2)
clearCrew()

-- 3. Keep row target ---------------------------------------------------------------------------------------------------
for _ = 1, 4 do crate1:AddItem("MarzGuns.9x19_Box") end
local _, bB = crew(2, "Ben", 50, { keep = { { t = "SWMG.9x19_Bullet", q = 200 } } })
gives = {}
EmpireCrewAmmo.tick()
expect("Ben's Keep row (200) wins: 50 of 200 is low, three boxes for 150", #gives == 3 and bB.rounds == 200)
expect("boxes taken as they are: the base index is not marked stale", staleMarks == 0)
clearCrew()

-- 4. only a carton: opened in its crate into 12 boxes -----------------------------------------------------------------
while crate1:count("MarzGuns.9x19_Box") > 0 do crate1:Remove(crate1.t[1]) end
local _, bC = crew(3, "Cara", 0)
gives = {}
EmpireCrewAmmo.tick()
expect("Cara: the carton is opened in its crate", crate2:count("MarzGuns.9x19_Carton") == 0 and cartonItem.c == nil)
expect("she takes two of its boxes, ten stay in the crate", #gives == 2 and crate2:count("MarzGuns.9x19_Box") == 10 and bC.rounds == 100)
expect("an opened carton marks the base index stale (the ten boxes left in the crate are new to it)", staleMarks >= 1)
clearCrew()

-- 4b. only a crate (1 Dec 2026: the Pack ammo button packs 4 cartons into a crate): opened into 4 cartons, one of them
-- into 12 boxes, so the crew still reach ammo packed all the way up -----------------------------------------------------
nowMs = nowMs + EmpireCrewAmmo.cfg.COOLDOWN_MS
while #crate2.t > 0 do crate2:Remove(crate2.t[1]) end
while #crate1.t > 0 do crate1:Remove(crate1.t[1]) end
local crateItem = crate2:AddItem("MarzGuns.9x19_Crate")
local _, bD = crew(4, "Dana", 0)
gives = {}
EmpireCrewAmmo.tick()
expect("Dana: the crate is opened into 4 cartons, one of them into 12 boxes", crateItem.c == nil
  and crate2:count("MarzGuns.9x19_Crate") == 0 and crate2:count("MarzGuns.9x19_Carton") == 3)
expect("Dana takes two of the boxes, ten stay in the crate", #gives == 2 and crate2:count("MarzGuns.9x19_Box") == 10 and bD.rounds == 100)
clearCrew()
-- a crate of a round she does not fire is left shut
nowMs = nowMs + EmpireCrewAmmo.cfg.COOLDOWN_MS
while #crate2.t > 0 do crate2:Remove(crate2.t[1]) end
local otherCrate = crate2:AddItem("MarzGuns.45_Crate")
local _, bE = crew(5, "Eve", 0)
gives = {}
EmpireCrewAmmo.tick()
expect("a crate of another round stays shut and she gets nothing", otherCrate.c == crate2 and #gives == 0 and bE.rounds == 0)
clearCrew()
while #crate2.t > 0 do crate2:Remove(crate2.t[1]) end
for _ = 1, 10 do crate2:AddItem("MarzGuns.9x19_Box") end   -- back to how section 4 left it

-- 5. skips -------------------------------------------------------------------------------------------------------------
nowMs = nowMs + EmpireCrewAmmo.cfg.COOLDOWN_MS
local zs = {}
zs[1] = crew(10, "Melee", 0, { melee = true })
zs[2] = crew(11, "Fighter", 10, { fight = nowMs - 10000 })
zs[3] = crew(12, "Away", 0, { atBase = false }); farOut[zs[3]] = true
zs[4] = crew(13, "Stranger", 0, { mine = false })
zs[5] = crew(14, "Busy", 0); busy[zs[5]] = true
zs[6] = crew(15, "Old", 0); oldGen[zs[6]] = true
zs[7] = crew(16, "Stocked", 40)
gives = {}
EmpireCrewAmmo.tick()
expect("melee-only, fighting with rounds left, away past the reach, not yours, hand-over in flight, old body, stocked (40 of 60): nothing", #gives == 0)
clearCrew()
nowMs = nowMs + EmpireCrewAmmo.cfg.COOLDOWN_MS
for _ = 1, 4 do crate1:AddItem("MarzGuns.9x19_Box") end
local _, bG = crew(20, "Gina", 0, { fight = nowMs - 5000 })
gives = {}
EmpireCrewAmmo.tick()
expect("an EMPTY gun is re-armed mid-fight (King: 'she didnt shoot ... because no ammo')", #gives == 2 and bG.rounds == 100)
clearCrew()
local _, bH = crew(21, "Hana", 0, { atBase = false })
gives = {}
EmpireCrewAmmo.tick()
expect("outside the crew area but within the Empire base reach: topped up", #gives == 2 and bH.rounds == 100)
clearCrew()
crew(17, "Dan", 0)
mp = true; gives = {}
EmpireCrewAmmo.tick()
expect("multiplayer: nothing", #gives == 0)
mp = false
indexOn = false
local ok = pcall(EmpireCrewAmmo.tick)
expect("away from the base (no index): no error, nothing", ok and #gives == 0)
indexOn = true
clearCrew()

-- 6. favourites, full bag --------------------------------------------------------------------------------------------
nowMs = nowMs + EmpireCrewAmmo.cfg.COOLDOWN_MS
for _, it in ipairs(crate2.t) do it.fav = true end
crew(18, "Eve", 0)
gives = {}
EmpireCrewAmmo.tick()
expect("favourite boxes are never handed out", #gives == 0)
for _, it in ipairs(crate2.t) do it.fav = false end
clearCrew()
nowMs = nowMs + EmpireCrewAmmo.cfg.COOLDOWN_MS
local zF = crew(19, "Fay", 0); zF.full = true
local okF = pcall(EmpireCrewAmmo.tick)
expect("a refused hand-over (full) stops cleanly and leaves the boxes", okF and crate2:count("MarzGuns.9x19_Box") == 10)
clearCrew()

-- 7. the timer -----------------------------------------------------------------------------------------------------------
expect("runs on EveryTenMinutes", handlers.EveryTenMinutes ~= nil and #handlers.EveryTenMinutes == 1)

realprint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then error("crewammo: " .. fails .. " failed") end
