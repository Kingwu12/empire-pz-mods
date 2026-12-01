-- Mock test for 03_CarLag.lua (SRC), with 01_EventTimer.lua (SRC2) for the report's second line.
-- Run: node tests/chores/runner.js EmpireQoL/42/media/lua/client/03_CarLag.lua tests/chores/carlag_test.lua \
--        EmpireQoL/42/media/lua/client/01_EventTimer.lua
-- The whole suite is one function, so the mutations at the end can run it again on a broken copy of the source.
local realPrint = print
local CAR, TIMER = SRC, SRC2
local VFILE = "C:\\Program Files (x86)\\Steam\\steamapps\\common\\ProjectZomboid\\media\\lua\\client\\Vehicles\\ISUI\\ISVehicleMenu.lua"

local clock, lines, handlers, files, calls, cost, echo, page, dash
local PLAYER = { who = "king" }
local NPC = { who = "crew member" }

function getTimestampMs() return clock end
function getPlayer() return PLAYER end
function instanceof(o, cls) return cls == "LuaClosure" and type(o) == "function" end
function getFilenameOfClosure(f) return files[f] end
function getFirstLineOfClosure() return 1 end

-- an Events table like the game's: per event a plain table with Add / Remove
local function mkEvent(name, noRemove)
  handlers[name] = {}
  local ev = { Add = function(f) table.insert(handlers[name], f) end }
  if not noRemove then
    ev.Remove = function(f) for i, h in ipairs(handlers[name]) do if h == f then table.remove(handlers[name], i); return end end end
  end
  return ev
end
local function fire(name, ...) local list = {}; for i, h in ipairs(handlers[name]) do list[i] = h end; for _, h in ipairs(list) do h(...) end end
local function count(name, f) local c = 0; for _, h in ipairs(handlers[name]) do if h == f then c = c + 1 end end return c end
local function carLines()
  local out = {}
  for _, l in ipairs(lines) do if l:find("[EmpireCarLag]", 1, true) and not l:find("watching", 1, true) then out[#out + 1] = l end end
  return out
end
local function anyLine(pat) for _, l in ipairs(lines) do if l:find(pat, 1, true) then return l end end return nil end

-- the vanilla tables the probe touches; `cost` is how many ms each takes
local function world(opts)
  clock = 1000; lines = {}; handlers = {}; files = {}; calls = {}
  cost = { start = 2, perform = 3, setVehicle = 1, refresh = 1, menu = 1, fill = 1, key = 0, onEnter = 1, earlyMod = 0, lateMod = 8 }
  EmpireCarLag = nil; EmpireEventTimer = nil
  Events = {}
  for _, n in ipairs({ "OnTick", "OnGameStart", "OnEnterVehicle", "OnExitVehicle", "OnSwitchVehicleSeat",
                       "OnFillWorldObjectContextMenu", "OnKeyStartPressed" }) do Events[n] = mkEvent(n) end
  Events.OnKeyPressed = mkEvent("OnKeyPressed", opts.noRemove)

  ISEnterVehicle = {}
  function ISEnterVehicle:new(chr, veh, seat)
    calls.new = { chr, veh, seat }
    local o = { character = chr, vehicle = veh, seat = seat }
    setmetatable(o, self); self.__index = self
    return o
  end
  function ISEnterVehicle:start() clock = clock + cost.start; calls.start = (calls.start or 0) + 1 end
  function ISEnterVehicle:perform()
    clock = clock + cost.perform
    fire("OnEnterVehicle", self.character)   -- triggerEvent("OnEnterVehicle", self.character)
    calls.perform = (calls.perform or 0) + 1
    return "performed", nil, 3
  end
  ISSwitchVehicleSeat = {}
  function ISSwitchVehicleSeat:perform() fire("OnSwitchVehicleSeat", self.character); page:refreshBackpacks() end
  ISExitVehicle = nil
  if not opts.noExit then
    ISExitVehicle = {}
    function ISExitVehicle:perform() if self.boom then error("exit boom", 0) end calls.exit = true end
  end
  ISVehicleDashboard = {}
  function ISVehicleDashboard:setVehicle(v) clock = clock + cost.setVehicle; calls.dash = v end
  dash = setmetatable({}, { __index = ISVehicleDashboard })
  ISInventoryPage = {}
  function ISInventoryPage:refreshBackpacks() clock = clock + cost.refresh; calls.refresh = (calls.refresh or 0) + 1 end
  page = setmetatable({}, { __index = ISInventoryPage })
  ISWorldObjectContextMenu = {}
  ISWorldObjectContextMenu.createMenu = function(player, worldobjects, x, y, test)
    clock = clock + cost.menu
    fire("OnFillWorldObjectContextMenu", player, "context", worldobjects, test)
    return "context"
  end
  ISVehicleMenu = {}
  function ISVehicleMenu.OnFillWorldObjectContextMenu(player, context, worldobjects, test)
    calls.fill = (calls.fill or 0) + 1
    if worldobjects == "car" then return ISVehicleMenu.FillMenuOutsideVehicle(player, context, "veh", test) end
  end
  function ISVehicleMenu.FillMenuOutsideVehicle(player, context, vehicle, test) clock = clock + cost.fill; return "filled" end
  function ISVehicleMenu.onKeyStartPressed(key) calls.keyStart = key end
  function ISVehicleMenu.onKeyPressed(key) clock = clock + cost.key; calls.key = key end
  function ISVehicleMenu.showRadialMenu(p) calls.radial = p end
  if not opts.noRadialOutside then function ISVehicleMenu.showRadialMenuOutside(p) return 1, nil, 3 end end
  function ISVehicleMenu.onEnter(p, veh, seat) clock = clock + cost.onEnter; calls.action = ISEnterVehicle:new(p, veh, seat) end
  for _, k in ipairs({ "OnFillWorldObjectContextMenu", "onKeyStartPressed", "onKeyPressed" }) do files[ISVehicleMenu[k]] = VFILE end
  -- vanilla registers its handlers at load, long before any mod
  Events.OnFillWorldObjectContextMenu.Add(ISVehicleMenu.OnFillWorldObjectContextMenu)
  Events.OnKeyPressed.Add(ISVehicleMenu.onKeyPressed)
  Events.OnKeyStartPressed.Add(ISVehicleMenu.onKeyStartPressed)
  Events.OnEnterVehicle.Add(function(chr) dash:setVehicle("veh") end)          -- ISVehicleDashboard.onEnterVehicle
  Events.OnEnterVehicle.Add(function() clock = clock + cost.earlyMod end)      -- a mod that loads before EmpireQoL
end

local function boot(src, opts)
  opts = opts or {}
  world(opts)
  print = function(s)
    lines[#lines + 1] = tostring(s)
    if echo and tostring(s):find("[EmpireCarLag]", 1, true) then realPrint("    " .. tostring(s)) end
  end
  local f1 = assert(load(TIMER, "01_EventTimer")); f1()
  local f3, err = load(src, "03_CarLag"); assert(f3, err); f3()
  Events.OnEnterVehicle.Add(function() clock = clock + cost.lateMod end)   -- a mod after EmpireQoL: 01 times it
  if opts.beforeStart then opts.beforeStart() end
  return EmpireCarLag
end
local function gameStart() fire("OnGameStart") end
local function tick(ms) clock = clock + (ms or 16); fire("OnTick") end
local function ticks(n, ms) for _ = 1, n do tick(ms) end end
local function runToClose(cap) local i = 0; while EmpireCarLag.state.win and i < (cap or 5000) do tick(); i = i + 1 end end
local function ourTicks() return count("OnTick", EmpireCarLag.state.onTick) end

local function suite(src, expect)
  -- ===== A. wrapped at OnGameStart, around what is there by then =====
  local C = boot(src, { beforeStart = function()
    EmpireCarLag.cfg.SWAP_EVENTS = true   -- the swap tests below; the default (off) is checked in K
    local vanillaPerform = ISEnterVehicle.perform
    calls.modPerformFn = function(self, ...) calls.modPerform = (calls.modPerform or 0) + 1; return vanillaPerform(self, ...) end
    ISEnterVehicle.perform = calls.modPerformFn   -- a mod overrides perform after EmpireQoL loaded
  end })
  local modPerformFn = calls.modPerformFn
  expect("A nothing is wrapped before OnGameStart", ISEnterVehicle.perform == modPerformFn and C.state.installed == false
    and #C.state.entries == 0)
  gameStart()
  local P = C.state.byName
  expect("A at OnGameStart perform is our wrapper around the mod's override",
    ISEnterVehicle.perform ~= modPerformFn and P.perform ~= nil and P.perform.orig == modPerformFn)
  expect("A install line: 15 functions, 3 of 3 swaps",
    anyLine("[EmpireCarLag] watching 15 car functions from game start (event swaps 3 of 3)") ~= nil)
  expect("A no OnTick handler after install", ourTicks() == 0)

  -- ===== B. a full entry by E with a 640 ms frame two ticks after perform =====
  lines = {}
  clock = 5000
  ISVehicleMenu.onEnter(PLAYER, "veh", 0)
  local W = C.state.win
  expect("B E (onEnter) opens the window", W ~= nil and W.cause == "onEnter")
  expect("B the window's OnTick handler is added once", ourTicks() == 1)
  expect("B onEnter's arguments reached vanilla (King, seat 0)", calls.action and calls.action.character == PLAYER and calls.new[3] == 0)
  ticks(5)                 -- walking to the door
  page:refreshBackpacks()  -- the loot pane follows him
  tick()
  local act = calls.action
  act:start()
  expect("B start marks the window", W.startAt ~= nil and calls.start == 1)
  ticks(3)
  local r1, r2, r3 = act:perform()
  expect("B perform's return values come back unchanged, nil hole included", r1 == "performed" and r2 == nil and r3 == 3)
  expect("B the mod's override ran inside the wrapper, once", calls.modPerform == 1 and calls.perform == 1)
  expect("B every OnEnterVehicle handler ran inside perform (dashboard setVehicle)", calls.dash == "veh")
  local performAt = W.performAt
  tick(); tick(); tick(640)
  expect("B still open 3 ticks after perform", C.state.win == W)
  runToClose()
  expect("B closes 4 s after perform", C.state.win == nil and clock >= performAt + 4000 and clock < performAt + 4016)
  expect("B the OnTick handler is gone after close", ourTicks() == 0)
  local out = carLines()
  expect("B two lines at close", #out == 2)
  local l1 = out[1] or ""
  expect("B line 1: worst frame 640 ms, 2nd tick after perform",
    l1:find("worst frame 640 ms after getting in (tick 2 after perform)", 1, true) ~= nil)
  expect("B line 1: small Lua in that frame, so engine-side",
    l1:find("timed Lua in that frame 0 ms, so ~640 ms is engine-side (Java: vehicle:enter, models, sound, GC)", 1, true) ~= nil)
  expect("B line 1: perform holds all its handlers (3 + 1 + 0 + 8 = 12 ms), the others named",
    l1:find("perform 12 ms", 1, true) and l1:find("start 2 ms", 1, true) and l1:find("setVehicle 1 ms", 1, true)
    and l1:find("refreshBackpacks 1 ms", 1, true) and l1:find("opened by onEnter", 1, true))
  expect("B line 2 names what 01_EventTimer saw (the late mod's 8 ms handler)",
    (out[2] or ""):find("[EmpireCarLag] per handler (01_EventTimer, only mods loaded after EmpireQoL; perform above holds them all): OnEnterVehicle 8 ms over 1 (slowest: handler #1 8ms)", 1, true) ~= nil)

  -- ===== C. phases =====
  lines = {}
  ISVehicleMenu.onEnter(PLAYER, "veh", 0); act = calls.action
  tick(); tick(300); tick(); act:start(); ticks(3); act:perform(); runToClose()
  expect("C a hitch while walking up is before start (tick 2 after the window opened)",
    (carLines()[1] or ""):find("worst frame 300 ms before the enter action started (tick 2 after the window opened)", 1, true) ~= nil)
  lines = {}
  ISVehicleMenu.onEnter(PLAYER, "veh", 0); act = calls.action
  ticks(2); act:start(); tick(); tick(250); act:perform(); runToClose()
  expect("C a hitch in the animation is between start and perform (tick 2 after start)",
    (carLines()[1] or ""):find("worst frame 250 ms during the enter animation (tick 2 after start)", 1, true) ~= nil)
  lines = {}
  cost.perform = 500
  ISVehicleMenu.onEnter(PLAYER, "veh", 0); act = calls.action
  ticks(2); act:start(); ticks(2); act:perform(); runToClose()
  cost.perform = 3
  local lp = carLines()[1] or ""
  expect("C a slow perform lands on the perform tick (500 + 1 + 8 + 16 = 525 ms)",
    lp:find("worst frame 525 ms on the perform tick", 1, true) ~= nil)
  expect("C ... and is called Lua, not engine", lp:find("timed Lua in that frame 509 ms, so mostly Lua", 1, true) ~= nil)

  -- ===== D. thresholds =====
  local reports0 = C.state.reports
  lines = {}
  ISVehicleMenu.onEnter(PLAYER, "veh", 0); act = calls.action
  ticks(3); act:start(); ticks(3); act:perform(); runToClose()
  expect("D a smooth entry prints nothing", #carLines() == 0 and C.state.reports == reports0)
  lines = {}
  ISVehicleMenu.onEnter(PLAYER, "veh", 0); act = calls.action
  ticks(3); act:start(); tick(); tick(100); act:perform(); runToClose()
  expect("D a frame of exactly 100 ms prints nothing (over 100 only)", #carLines() == 0)
  lines = {}
  ISVehicleMenu.onEnter(PLAYER, "veh", 0); act = calls.action
  cost.refresh = 10
  for _ = 1, 5 do page:refreshBackpacks(); tick() end
  cost.refresh = 1
  act:start(); ticks(2); act:perform(); runToClose()
  expect("D five 10 ms refreshes (50 ms in all, none over 30) print nothing", #carLines() == 0)
  lines = {}
  ISVehicleMenu.onEnter(PLAYER, "veh", 0); act = calls.action
  act:start(); ticks(2); act:perform(); tick()
  cost.refresh = 40; page:refreshBackpacks(); cost.refresh = 1
  runToClose()
  local ls = carLines()
  expect("D one 40 ms call is reported though no frame is over 100", #ls == 2 and ls[1]:find("worst frame 56 ms", 1, true)
    and ls[1]:find("refreshBackpacks 40 ms", 1, true) ~= nil)
  expect("D never more than 2 lines at close", #ls <= 2)

  -- ===== E. a right-click on a car with no entry after it =====
  lines = {}
  local before = C.state.wins
  ISWorldObjectContextMenu.createMenu(0, "ground", 10, 10)
  ISWorldObjectContextMenu.createMenu(0, "car", 10, 10, true)
  expect("E right-click off a car, or the joypad test pass, opens nothing", C.state.win == nil and C.state.wins == before and ourTicks() == 0)
  cost.fill = 80
  local opened = clock
  local res = ISWorldObjectContextMenu.createMenu(0, "car", 10, 10)
  cost.fill = 1
  expect("E right-click on a car opens the window and returns the menu", C.state.win ~= nil and C.state.win.cause == "FillMenuOutsideVehicle" and res == "context")
  tick()
  local ask = anyLine("slow car interaction")
  expect("E the slow right-click is named at once, outermost call first",
    ask ~= nil and ask:find("createMenu took 81 ms in Lua (the whole right-click menu, every mod's entries), before the enter action started", 1, true) ~= nil)
  runToClose()
  expect("E with no perform it closes 8 s after opening", C.state.win == nil and clock >= opened + 8000 and clock < opened + 8016 and ourTicks() == 0)
  ls = carLines()
  expect("E the ask line once, then the report (slow call, 96 ms frame)", #ls == 2 and ls[2]:find("worst frame 96 ms before the enter action started (tick 1", 1, true)
    and ls[2]:find("FillMenuOutsideVehicle 80 ms", 1, true) ~= nil)

  -- ===== F. someone else's car, slow key handlers =====
  lines = {}
  ISVehicleMenu.onEnter(NPC, "veh", 1)
  calls.action:start(); calls.action:perform()
  expect("F a crew member getting in opens nothing", C.state.win == nil and ourTicks() == 0 and calls.perform ~= nil)
  fire("OnKeyPressed", 42)
  expect("F a quick key press goes through the swapped handler and opens nothing", calls.key == 42 and C.state.win == nil)
  cost.key = 45
  fire("OnKeyPressed", 43)
  cost.key = 0
  expect("F a 45 ms key handler opens the window", calls.key == 43 and C.state.win ~= nil and C.state.win.cause == "onKeyPressed")
  tick()
  expect("F ... and is named at once", anyLine("slow car interaction: onKeyPressed took 45 ms in Lua") ~= nil)
  runToClose()

  -- ===== G. errors propagate unchanged; the probe carries on =====
  local ok, e = pcall(ISExitVehicle.perform, { boom = true })
  expect("G an error outside a window reaches the caller unchanged", ok == false and e == "exit boom")
  ISVehicleMenu.onEnter(PLAYER, "veh", 0); act = calls.action
  ok, e = pcall(ISExitVehicle.perform, { boom = true })
  expect("G an error inside a window reaches the caller unchanged", ok == false and e == "exit boom")
  tick(); act:start(); tick(); act:perform(); tick()
  expect("G the window still runs to perform after the error", C.state.win and C.state.win.performAt ~= nil)
  runToClose()
  expect("G and closes", C.state.win == nil and ourTicks() == 0)
  expect("G a call outside a window adds no tick handler", (function() page:refreshBackpacks(); return ourTicks() == 0 and C.state.win == nil end)())
  local a1, a2, a3 = ISVehicleMenu.showRadialMenuOutside(PLAYER)
  expect("G several return values with a nil hole pass through", a1 == 1 and a2 == nil and a3 == 3)
  runToClose()

  -- ===== H. the registered-handler swap =====
  for _, k in ipairs({ { "OnKeyPressed", "onKeyPressed" }, { "OnKeyStartPressed", "onKeyStartPressed" },
                       { "OnFillWorldObjectContextMenu", "OnFillWorldObjectContextMenu" } }) do
    local ent = P[k[2]]
    expect("H " .. k[1] .. ": the wrapper replaced the original on the event, once",
      ent ~= nil and count(k[1], ISVehicleMenu[k[2]]) == 1 and count(k[1], ent.orig) == 0 and ISVehicleMenu[k[2]] == ent.wrapper)
  end
  fire("OnKeyStartPressed", 7)
  expect("H the swapped handler still gets the key", calls.keyStart == 7)

  -- ===== I. disabled, deadline extension, hard cap, pause, loading twice =====
  C.cfg.ENABLED = false
  ISVehicleMenu.onEnter(PLAYER, "veh", 2)
  expect("I disabled: calls pass through and nothing opens", calls.new[3] == 2 and C.state.win == nil)
  C.cfg.ENABLED = true
  ISWorldObjectContextMenu.createMenu(0, "car", 1, 1)
  ticks(300)   -- 4.8 s
  ISWorldObjectContextMenu.createMenu(0, "car", 1, 1)
  local again = clock
  runToClose()
  expect("I a second right-click before perform gives the window 8 s from then", clock >= again + 8000 and clock < again + 8016)
  tick()
  ISWorldObjectContextMenu.createMenu(0, "car", 1, 1)
  local first, closedAt = C.state.win, nil
  for i = 1, 2400 do   -- right-click every 4 s for 38 s
    tick()
    if not closedAt and C.state.win ~= first then closedAt = clock end
    if i % 250 == 0 and not closedAt then ISWorldObjectContextMenu.createMenu(0, "car", 1, 1) end
  end
  expect("I the window never outlives 30 s", closedAt ~= nil and closedAt >= first.openedAt + 30000 and closedAt < first.openedAt + 30016)
  runToClose()
  lines = {}
  ISVehicleMenu.onEnter(PLAYER, "veh", 0)
  tick(); tick(12000)
  expect("I a 12 s gap (a pause) is not a hitch", C.state.win == nil and #carLines() == 0)
  local f2 = load(src, "03_CarLag"); f2()
  gameStart()
  expect("I loading the file twice keeps the first install", EmpireCarLag == C and ISEnterVehicle.perform == P.perform.wrapper)

  -- ===== J. a swap that is not safe leaves the field alone =====
  C = boot(src, { noRemove = true, beforeStart = function()
    EmpireCarLag.cfg.SWAP_EVENTS = true
    calls.modKey = function(key) calls.modKeyGot = key end
    ISVehicleMenu.onKeyStartPressed = calls.modKey            -- repointed after EmpireQoL loaded
    files[ISVehicleMenu.OnFillWorldObjectContextMenu] = nil   -- the game cannot say where this one came from
  end })
  local fillOrig, keyOrig = ISVehicleMenu.OnFillWorldObjectContextMenu, ISVehicleMenu.onKeyPressed
  gameStart()
  expect("J no swaps, the rest still wrapped (12)", anyLine("watching 12 car functions from game start (event swaps 0 of 3)") ~= nil)
  expect("J no Remove: field and event untouched", ISVehicleMenu.onKeyPressed == keyOrig and count("OnKeyPressed", keyOrig) == 1
    and anyLine("ISVehicleMenu.onKeyPressed (no Events.OnKeyPressed.Remove)") ~= nil)
  expect("J changed after load: the mod's function stays, unwrapped", ISVehicleMenu.onKeyStartPressed == calls.modKey
    and anyLine("ISVehicleMenu.onKeyStartPressed (changed after this file loaded)") ~= nil)
  expect("J file unknown: field and event untouched", ISVehicleMenu.OnFillWorldObjectContextMenu == fillOrig
    and count("OnFillWorldObjectContextMenu", fillOrig) == 1
    and anyLine("ISVehicleMenu.OnFillWorldObjectContextMenu (not defined in ISVehicleMenu.lua)") ~= nil)
  ISWorldObjectContextMenu.createMenu(0, "car", 1, 1)
  expect("J a car right-click still opens the window through FillMenuOutsideVehicle", C.state.win ~= nil)
  runToClose()

  -- ===== K. missing vanilla functions, swaps switched off =====
  C = boot(src, { noExit = true, noRadialOutside = true })
  expect("K the swap is off by default", C.cfg.SWAP_EVENTS == false)
  local fillK, keyK, keyStartK = ISVehicleMenu.OnFillWorldObjectContextMenu, ISVehicleMenu.onKeyPressed, ISVehicleMenu.onKeyStartPressed
  local okStart = pcall(gameStart)
  expect("K default: nothing swapped, the three fields and their events untouched", C.state.swapped == 0
    and ISVehicleMenu.OnFillWorldObjectContextMenu == fillK and count("OnFillWorldObjectContextMenu", fillK) == 1
    and ISVehicleMenu.onKeyPressed == keyK and count("OnKeyPressed", keyK) == 1
    and ISVehicleMenu.onKeyStartPressed == keyStartK and count("OnKeyStartPressed", keyStartK) == 1)
  expect("K missing functions are skipped without error", okStart and C.state.installed and ISExitVehicle == nil
    and ISVehicleMenu.showRadialMenuOutside == nil)
  expect("K the install line says swaps off and names only the missing ones",
    anyLine("watching 10 car functions from game start (event swaps off); not wrapped: ISExitVehicle.perform (missing), ISVehicleMenu.showRadialMenuOutside (missing).") ~= nil)
  ISWorldObjectContextMenu.createMenu(0, "car", 1, 1)
  expect("K default: a car right-click still opens the window (createMenu and FillMenuOutsideVehicle need no swap)",
    C.state.win ~= nil and C.state.win.cause == "FillMenuOutsideVehicle")
  runToClose()
  ISVehicleMenu.onEnter(PLAYER, "veh", 0)
  expect("K entering still opens the window", C.state.win ~= nil)
  runToClose()
  expect("K and closes with no handler left", C.state.win == nil and ourTicks() == 0)
end

-- ===== the real run =====
local n, fails = 0, 0
local function expect(name, cond)
  n = n + 1
  if cond then realPrint("PASS " .. name) else fails = fails + 1; realPrint("FAIL " .. name) end
end
echo = true
local okRun, errRun = pcall(suite, CAR, expect)
print = realPrint
echo = false
expect("the suite ran to the end" .. (okRun and "" or (": " .. tostring(errRun))), okRun)

-- ===== mutations: each must make the suite fail =====
local function probe(src)
  local bad = 0
  local ok = pcall(suite, src, function(_, cond) if not cond then bad = bad + 1 end end)
  print = realPrint
  return ok and bad == 0
end
expect("M the probe passes on the real source", probe(CAR) == true)
local MUTANTS = {
  { "wraps at load, not at OnGameStart", "Events.OnGameStart.Add(install)", "install()" },
  { "the tick handler is never removed", "    pcall(Events.OnTick.Remove, onTick)\n    if w then pcall(report, w) end", "    if w then pcall(report, w) end" },
  { "the perform tick is not marked", "w.pendingPerform = true", "w.pendingPerform = false" },
  { "every window is reported", "if not (w.worst > CFG.GAP_MS or slowCall) then return end", "if not (w.worst >= 0 or slowCall) then return end" },
  { "the call threshold reads totals, not one call", "if e.max > CFG.FN_MS then slowCall = true end", "if e.ms > CFG.FN_MS then slowCall = true end" },
  { "swaps without the file check", "if not definedIn(cur, VMENU_FILE) then", "if false then" },
  { "the original's errors are swallowed", "return after(t0, top, mine, orig(...))", "return after(t0, top, mine, pcall(orig, ...))" },
  { "anyone's E press opens a window", "local function gateArg1(chr) return isMe(chr) end", "local function gateArg1(chr) return true end" },
  { "the swap on by default", "SWAP_EVENTS      = false,", "SWAP_EVENTS      = true," },
  { "nested calls counted twice in the frame", "if top then w.lua = w.lua + ms end", "w.lua = w.lua + ms" },
}
for _, mu in ipairs(MUTANTS) do
  local a, b = CAR:find(mu[2], 1, true)
  if not a then expect("M mutation '" .. mu[1] .. "' applies", false)
  else expect("M mutation '" .. mu[1] .. "' is caught", probe(CAR:sub(1, a - 1) .. mu[3] .. CAR:sub(b + 1)) == false) end
end

realPrint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then os.exit(1) end
