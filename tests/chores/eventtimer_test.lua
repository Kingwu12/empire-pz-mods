-- Mock test for 01_EventTimer.lua.
-- Run: node tests/chores/runner.js EmpireQoL/42/media/lua/client/01_EventTimer.lua tests/chores/eventtimer_test.lua
local clock = 0
function getTimestampMs() return clock end
function instanceof(o, cls) return cls == "LuaClosure" and type(o) == "function" end
local files = {}
function getFilenameOfClosure(f) return files[f] end
function getFirstLineOfClosure(f) return 7 end

-- an Events table like the game's: per event a plain table with Add / Remove
local handlers = {}
local function mkEvent(name)
  handlers[name] = {}
  return {
    Add = function(f) table.insert(handlers[name], f) end,
    Remove = function(f) for i, h in ipairs(handlers[name]) do if h == f then table.remove(handlers[name], i); return end end end,
  }
end
Events = {OnEnterVehicle = mkEvent("OnEnterVehicle"), OnExitVehicle = mkEvent("OnExitVehicle"),
  OnSwitchVehicleSeat = mkEvent("OnSwitchVehicleSeat"), OnTick = mkEvent("OnTick"),
  EveryOneMinute = mkEvent("EveryOneMinute"), EveryTenMinutes = mkEvent("EveryTenMinutes"),
  EveryHours = mkEvent("EveryHours"), EveryDays = mkEvent("EveryDays"), OnPlayerUpdate = mkEvent("OnPlayerUpdate")}
local function fire(name, ...) local list = {}; for i, h in ipairs(handlers[name]) do list[i] = h end for _, h in ipairs(list) do h(...) end end

local lines = {}
local realPrint = print
print = function(s) lines[#lines + 1] = tostring(s); realPrint(s) end

local early = 0
Events.OnEnterVehicle.Add(function() early = early + 1 end)   -- added before the timer: invisible to it
local f, err = load(SRC, "01_EventTimer"); assert(f, err); f()

local fails, n = 0, 0
local function expect(name, cond) n = n + 1; if cond then realPrint("PASS " .. name) else fails = fails + 1; realPrint("FAIL " .. name) end end
local T = EmpireEventTimer
local function reports() local c = 0; for _, l in ipairs(lines) do if l:find("%[EmpireEventTimer%]") then c = c + 1 end end return c end

expect("load line printed", lines[#lines]:find("EventTimer loaded") ~= nil)
expect("load line counts 3 vehicle and 4 game-clock events", lines[#lines]:find("on 3 vehicle events") ~= nil
  and lines[#lines]:find("and 4 game%-clock events %(slow firing > 50 ms%)") ~= nil)
expect("all three events wrapped", T.state.wrappers.OnEnterVehicle and T.state.wrappers.OnExitVehicle and T.state.wrappers.OnSwitchVehicleSeat)
expect("zero cost until an event fires: OnTick not added yet", #handlers.OnTick == 0)

-- handlers: fast, slow (file known), slower (Java-ish: no file), medium
local calls = {}
local function fast() calls.fast = (calls.fast or 0) + 1 end
local function slowA(p, q) clock = clock + 12; calls.a = {p, q}; return "ignored" end
local function slowB() clock = clock + 20 end
local function mid() clock = clock + 5 end
files[slowA] = "/home/z/Zomboid/mods/EmpireQoL/42/media/lua/client/20_Slow.lua"
Events.OnEnterVehicle.Add(fast); Events.OnEnterVehicle.Add(slowA); Events.OnEnterVehicle.Add(slowB); Events.OnEnterVehicle.Add(mid)
expect("handlers go through the wrapper (not the original)", handlers.OnEnterVehicle[3] ~= fast and handlers.OnEnterVehicle[4] ~= slowA)
expect("late performance guards can identify active handlers by source", #T.state.handlers.OnEnterVehicle == 4
  and T.state.handlers.OnEnterVehicle[2].original == slowA
  and T.state.handlers.OnEnterVehicle[2].label:find("20_Slow.lua", 1, true) ~= nil
  and T.state.handlers.OnEnterVehicle[2].active == true)

clock = 1000
fire("OnEnterVehicle", "player", "veh")
expect("handlers still run, with their arguments", calls.fast == 1 and calls.a[1] == "player" and calls.a[2] == "veh" and early == 1)
expect("an OnTick reporter is armed by the firing", #handlers.OnTick == 1)
expect("nothing printed before the tick (a firing is closed by the next firing or the tick)", reports() == 0)
clock = 1100
fire("OnTick")
local rep
for _, l in ipairs(lines) do if l:find("OnEnterVehicle took") then rep = l end end
expect("one slow-firing line: event and total 37 ms over 4 timed handlers", rep ~= nil and rep:find("took 37 ms over 4") ~= nil)
expect("slowest three named, slowest first, file+line for known closures", rep ~= nil and rep:find("slowest: handler #3 20ms | EmpireQoL/42/media/lua/client/20_Slow.lua:7 %(#2%) 12ms | handler #4 5ms") ~= nil)
expect("the reporter removed itself (no per-tick cost afterwards)", #handlers.OnTick == 0)
local stallLines = 0
for _, l in ipairs(lines) do if l:find("next OnTick") then stallLines = stallLines + 1 end end
expect("enter->tick of 100 ms is reported as a stall", stallLines == 1)
local lastE = T.state.last.OnEnterVehicle
expect("the firing is kept for 03_CarLag: total, count, slowest, time", lastE ~= nil and lastE.total == 37 and lastE.n == 4
  and lastE.at == 1100 and lastE.slowest:find("^handler #3 20ms") ~= nil)

-- fast firing: silent, and a stall under the limit is silent
lines = {}
clock = 2000; calls = {}
Events.OnEnterVehicle.Remove(slowB); Events.OnEnterVehicle.Remove(slowA); Events.OnEnterVehicle.Remove(mid)
fire("OnEnterVehicle", "p", "v"); clock = 2030; fire("OnTick")
expect("a quick firing and a 30 ms enter->tick print nothing", reports() == 0)
expect("fast handler still runs after the others were removed", calls.fast == 1)
expect("a quick firing is kept for 03_CarLag too (not only slow ones)", T.state.last.OnEnterVehicle.total == 0 and T.state.last.OnEnterVehicle.n == 1 and T.state.last.OnEnterVehicle.at == 2030)
-- the handlers list: early, stamp, wrapper(fast)
expect("after removing three originals only early + stamp + fast's wrapper remain", #handlers.OnEnterVehicle == 3)
Events.OnEnterVehicle.Remove(fast)
expect("removing the last original removes its wrapper", #handlers.OnEnterVehicle == 2)
expect("the public handler record marks a removed wrapper inactive", T.state.handlers.OnEnterVehicle[1].active == false)
Events.OnEnterVehicle.Remove(fast)
expect("removing something not added is passed through harmlessly", #handlers.OnEnterVehicle == 2)

-- the same function added twice: two wrappers, removed one at a time
calls = {}
Events.OnExitVehicle.Add(fast); Events.OnExitVehicle.Add(fast)
fire("OnExitVehicle"); expect("the same function added twice runs twice", calls.fast == 2)
Events.OnExitVehicle.Remove(fast); expect("one Remove drops one wrapper", #handlers.OnExitVehicle == 1)
Events.OnExitVehicle.Remove(fast); expect("the second Remove drops the other", #handlers.OnExitVehicle == 0)

-- errors propagate unchanged; the timer survives
local function boom() error("kaboom", 0) end
Events.OnSwitchVehicleSeat.Add(boom)
local ok, e = pcall(fire, "OnSwitchVehicleSeat", "p")
expect("a throwing handler's error reaches the caller unchanged", ok == false and e == "kaboom")
local fine = 0
Events.OnSwitchVehicleSeat.Add(function() fine = fine + 1 end)
local ok2 = pcall(fire, "OnSwitchVehicleSeat", "p")
expect("a later firing still reaches the same error (the timer did not swallow or alter it)", ok2 == false)

-- a second firing in the same tick closes the first: two lines
fire("OnTick"); lines = {}; clock = 5000
local function slowC() clock = clock + 30 end
Events.OnExitVehicle.Add(slowC)
fire("OnExitVehicle"); fire("OnExitVehicle")
expect("the first firing is reported when the second begins", reports() == 1)
fire("OnTick")
expect("and the second on the tick", reports() == 2)

-- disabled
lines = {}; T.cfg.ENABLED = false
local runs = 0
Events.OnExitVehicle.Add(function() runs = runs + 1 end)
expect("disabled: Add passes the function through unwrapped", handlers.OnExitVehicle[#handlers.OnExitVehicle] ~= nil and runs == 0)
fire("OnExitVehicle"); expect("disabled: handler still works", runs == 1)
T.cfg.ENABLED = true

-- game-clock events (1 Dec 2026 lag hunt): own 50 ms limit, at most one line per event per 10 s
expect("the four game-clock events are wrapped, per-frame events are not",
  T.state.wrappers.EveryOneMinute and T.state.wrappers.EveryTenMinutes and T.state.wrappers.EveryHours
  and T.state.wrappers.EveryDays and not T.state.wrappers.OnPlayerUpdate and not T.state.wrappers.OnTick)
fire("OnTick"); lines = {}; clock = 100000
local hourCost = 40
local function crewPass() clock = clock + hourCost end
local function sorter() clock = clock + 15 end
files[crewPass] = "/home/z/Zomboid/mods/EmpireQoL/42/media/lua/client/63_CrewAutoJobs.lua"
Events.EveryHours.Add(crewPass); Events.EveryHours.Add(sorter)
fire("EveryHours"); fire("OnTick")
expect("a 55 ms hourly firing is reported, naming the slow handler first", reports() == 1
  and lines[#lines]:find("EveryHours took 55 ms over 2 timed handlers; slowest: EmpireQoL/42/media/lua/client/63_CrewAutoJobs.lua:7") ~= nil)
lines = {}; hourCost = 20; clock = 120000
fire("EveryHours"); fire("OnTick")
expect("a 35 ms hourly firing is under the 50 ms limit: silent", reports() == 0)
local function vehQuick() clock = clock + 30 end
Events.OnExitVehicle.Remove(slowC)
Events.OnExitVehicle.Add(vehQuick)
fire("OnExitVehicle"); fire("OnTick")
expect("the vehicle limit is unchanged (30 ms exit still reported)", reports() == 1)
Events.OnExitVehicle.Remove(vehQuick)
lines = {}; hourCost = 100; clock = 130000
fire("EveryHours"); fire("OnTick")       -- printed (more than 10 s since the last EveryHours line)
clock = 131000; fire("EveryHours"); fire("OnTick")   -- held back
clock = 132000; fire("EveryHours"); fire("OnTick")   -- held back
expect("a burst of slow hourly firings (sleep, fast forward) prints one line", reports() == 1)
clock = 141000; fire("EveryHours"); fire("OnTick")
expect("after the gap the next line says how many were held back", reports() == 2
  and lines[#lines]:find("%(%+2 more slow firings since the last line%)") ~= nil)
clock = 142000; fire("EveryHours"); fire("OnTick")   -- held back again
clock = 152000; fire("EveryHours"); fire("OnTick")
expect("the held-back count starts again after each line (+1, not +3)", reports() == 3
  and lines[#lines]:find("%(%+1 more slow firings since the last line%)") ~= nil)
lines = {}; clock = 150000
local function minuteSlow() clock = clock + 60 end
Events.EveryOneMinute.Add(minuteSlow)
fire("EveryOneMinute"); fire("OnTick")
expect("each game-clock event has its own gap (a minute line right after an hour line)", reports() == 1
  and lines[1]:find("EveryOneMinute took 60 ms") ~= nil)
Events.EveryOneMinute.Remove(minuteSlow)
expect("Remove works on game-clock events too", #handlers.EveryOneMinute == 0)
expect("the reporter removed itself afterwards", #handlers.OnTick == 0)

-- loading twice does not double-wrap
local before = Events.OnEnterVehicle.Add
local f2 = load(SRC, "01_EventTimer"); f2()
expect("loading the file twice keeps the first wrapping", Events.OnEnterVehicle.Add == before)

print = realPrint
realPrint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then os.exit(1) end
