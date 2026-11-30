-- Mock test for 65_CrewHome.lua (30 Nov 2026): crew on Follow are sent home to work, and the auto jobs pass runs as
-- soon as one of them is relaxing at the base.
-- NPC Crew stand-in with the installed mod's signatures (3.14.93.1): Squad.Collect -> {zombie, brain, away, name},
-- Interact.SendHome(z, site) -> true | true, "deferred" | false, why; Base.SiteFor(z) -> site | nil; AtBase(z) -> site, ok;
-- MayCommand(z); Schedule.IsOn(z); Interact.HandoverBusy(z, brain).
-- Run: NODE_PATH=$HOME/node_modules node tests/chores/runner.js EmpireQoL/42/media/lua/client/65_CrewHome.lua \
--          tests/chores/crewhome_test.lua
local lines = {}
local realprint = print
function print(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end; lines[#lines + 1] = table.concat(t, " ") end
local function count(pat) local c = 0; for _, l in ipairs(lines) do if l:find(pat, 1, true) then c = c + 1 end end return c end
local n, fails = 0, 0
local function expect(name, c) n = n + 1; if c then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name) end end
local halos = {}
HaloTextHelper = {addTextWithArrow = function(_, m, _, _, col) halos[#halos + 1] = {msg = m, col = col} end,
  getColorRed = function() return "red" end, getColorGreen = function() return "green" end}
local function lastHalo() return halos[#halos] or {msg = "", col = nil} end
local mp = false
function isClient() return mp end
local hours = 100
function getGameTime() return {getWorldAgeHours = function() return hours end} end
local P = {}
function getSpecificPlayer() return P end
local md = {}
ModData = {getOrCreate = function(k) md[k] = md[k] or {}; return md[k] end}
local tenFns = {}
Events = {EveryTenMinutes = {Add = function(fn) tenFns[#tenFns + 1] = fn end}}
local function tick() hours = hours + 1 / 6; for _, fn in ipairs(tenFns) do fn() end end

-- ---- NPC Crew stand-in ----
local BASE = {x = 100, y = 200, z = 0}
local crew = {}
local function member(name, prog, o)
  local z = o or {}
  z.brain = {fullname = name, npcUid = "uid-" .. name, recruited = true, program = prog and {name = prog} or nil}
  z.atBase, z.site, z.mine = z.atBase or false, z.site == nil and BASE or z.site, z.mine ~= false
  function z:getVehicle() return self.car end
  crew[#crew + 1] = {zombie = z, name = name, away = z.away}
  return z
end
local sendCalls, refuse, deferNext, throwNext = {}, {}, {}, false
BanditBrain = {Get = function(z) return z.brain end}
local planOn, handover = {}, {}
BanditsNPC = {
  MayCommand = function(z) return z.mine end,
  AtBase = function(z) return z.atBase and BASE or nil, z.atBase end,
  Squad = {Collect = function() return crew end},
  Base = {SiteFor = function(z) return z.site ~= false and z.site or nil end},
  Schedule = {IsOn = function(z) return planOn[z] == true end},
  Interact = {
    HandoverBusy = function(z) return handover[z] == true end,
    SendHome = function(z, site)
      if throwNext then throwNext = false; error("boom") end
      sendCalls[#sendCalls + 1] = {z = z, site = site}
      if refuse[z] then return false, refuse[z] end
      z.brain.program = {name = "NPCRelax"}
      if deferNext[z] then return true, "deferred" end
      return true
    end},
}
local jobRuns = {}
local autoJobs = true
EmpireCrewJobs = {isAuto = function() return autoJobs end, run = function(p, auto) jobRuns[#jobRuns + 1] = {p = p, auto = auto} end}

local anna = member("Anna", "NPCCompanion")
local bob = member("Bob", "NPCWork")
local cara = member("Cara", "NPCRelax", {atBase = true})
local dan = member("Dan", "NPCStay")

assert(load(SRC, "crewhome"))()
local M = EmpireCrewHome
expect("the pass is on a 10 game minute clock", #tenFns == 1)
expect("on by default, ready with NPC Crew", M.isOn() == true and M.ready() == true)

-- 1. a follower goes home, nobody else is touched
tick()
expect("Anna on Follow is sent home to her base", #sendCalls == 1 and sendCalls[1].z == anna and sendCalls[1].site == BASE)
expect("working, relaxing and staying crew are left alone", bob.brain.program.name == "NPCWork"
  and cara.brain.program.name == "NPCRelax" and dan.brain.program.name == "NPCStay")
expect("one green halo names her", lastHalo().msg == "Heading home to work: Anna" and lastHalo().col == "green")
expect("the console says why", count("Anna was following you: sent home to work") == 1)
expect("relaxing crew already at base do not trigger the jobs pass by themselves", #jobRuns == 0)

-- 2. she walks home: nothing new until she relaxes at the base
tick()
expect("on her way home: not sent again, no jobs pass yet", #sendCalls == 1 and #jobRuns == 0)
anna.atBase = true
tick()
expect("relaxing at the base: the auto jobs pass runs at once for her", #jobRuns == 1 and jobRuns[1].auto == true and jobRuns[1].p == P)
tick()
expect("and only once", #jobRuns == 1)

-- 3. who is never sent home
local eve = member("Eve", "NPCCompanion", {car = true})
local fay = member("Fay", "NPCCompanion"); fay.brain.downed = true
local gus = member("Gus", "NPCCompanion"); planOn[gus] = true
local hal = member("Hal", "NPCCompanion"); handover[hal] = true
local ivy = member("Ivy", "NPCCompanion", {mine = false})
local jon = member("Jon", "NPCCompanion", {away = true})
local kim = member("Kim", "NPCDowned")
local before = #sendCalls
tick()
expect("in a car, down, on a shift plan, mid hand-over, not yours, not loaded: none sent home", #sendCalls == before)
car, eve.car = nil, nil
fay.brain.downed = nil; planOn[gus] = nil; handover[hal] = nil
tick()
expect("once free they go home too", #sendCalls == before + 4)
expect("the halo lists three and counts the rest", lastHalo().msg == "Heading home to work: Eve, Fay, Gus +1 more")

-- 4. no crew base yet: she keeps following, told once
local lea = member("Lea", "NPCCompanion", {site = false})
before = #sendCalls
local h0 = #halos
tick()
expect("no base: not sent home", #sendCalls == before)
expect("one console line and one red halo say a base is needed", count("Lea keep following you: no crew base yet") == 1
  and halos[#halos].msg == "No crew base yet: Lea follow you" and halos[#halos].col == "red" and #halos == h0 + 1)
tick(); tick()
expect("not repeated every 10 minutes", count("Lea keep following you: no crew base yet") == 1 and #halos == h0 + 1)
lea.brain.program = {name = "NPCRelax"}

-- 5. NPC Crew refuses or throws
local max = member("Max", "NPCCompanion"); refuse[max] = "riding"
tick()
expect("a refusal is one console line, no halo for her", count("Max could not be sent home: riding") == 1
  and not lastHalo().msg:find("Max", 1, true))
tick()
expect("the refusal is not repeated", count("Max could not be sent home: riding") == 1)
refuse[max] = nil; max.brain.program = {name = "NPCRelax"}
local ned = member("Ned", "NPCCompanion"); throwNext = true
expect("a throwing SendHome does not break the pass", select(1, pcall(tick)) == true and count("Ned could not be sent home") == 1)
ned.brain.program = {name = "NPCRelax"}

-- 6. a batch in progress
local ola = member("Ola", "NPCCompanion"); deferNext[ola] = true
tick()
expect("mid-batch: the console says she goes after the batch", count("Ola was following you: sent home to work (after the batch") == 1)

-- 7. auto jobs off: she relaxes, no pass
autoJobs = false
local pia = member("Pia", "NPCCompanion")
tick(); pia.atBase = true
local runs = #jobRuns
tick()
expect("auto jobs off: no jobs pass on arrival", #jobRuns == runs)
autoJobs = true

-- 8. never arrives: forgotten after 6 h
local quin = member("Quin", "NPCCompanion")
tick()
expect("Quin is remembered while she walks", M._sent["uid-Quin"] ~= nil)
hours = hours + 7
tick()
expect("after 6 game hours without arriving she is forgotten", M._sent["uid-Quin"] == nil)

-- 9. the switch
M.toggle(P)
expect("toggle off: saved in the save and said on screen", M.isOn() == false and md.EmpireCrewHome.on == false
  and lastHalo().msg == "Crew stays home: OFF (Follow works)")
local rob = member("Rob", "NPCCompanion")
before = #sendCalls
tick()
expect("off: a follower keeps following", #sendCalls == before and rob.brain.program.name == "NPCCompanion")
M.toggle(P)
tick()
expect("on again: she goes home", #sendCalls == before + 1 and lastHalo().msg == "Heading home to work: Rob")
expect("the menu global toggles it", type(EmpireQoL_CrewHomeToggle) == "function")

-- 10. multiplayer and no NPC Crew
mp = true
local sam = member("Sam", "NPCCompanion")
before = #sendCalls
tick()
expect("multiplayer: nothing", #sendCalls == before and M.pass(P) == nil)
mp = false
local saved = BanditsNPC
BanditsNPC = nil
expect("without NPC Crew: not ready, no throw", M.ready() == false and select(1, pcall(tick)) == true)
BanditsNPC = saved

realprint(n .. " checks, " .. fails .. " failed")
if fails > 0 then error("crewhome: " .. fails .. " failed") end
