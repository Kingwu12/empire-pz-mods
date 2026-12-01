-- Empire QoL :: 03_CarLag.lua  (1 Dec 2026, B42.22)
-- King, 1 Dec: "game also still lags whenever i try to get into a car". 01_EventTimer printed nothing in his 1 Dec
-- session because it is blind where it matters: EmpireQoL loads near the end of ~207 mods, so every OnEnterVehicle
-- handler added before it is never timed; its enter->tick stamp is added late too, so it runs after those handlers
-- and their time is not in its number; and the hitch may not be in OnEnterVehicle at all (the right-click or E press,
-- the start of the enter action, or the UI refresh after sitting down). This probe watches the whole car entry.
--
-- WRAPPED AT OnGameStart, after every mod has loaded and overridden things, so these wrappers are the outermost.
-- Each wrapped function is timed (getTimestampMs before and after). Wrapped when they exist:
--   ISEnterVehicle.new / .start / .perform. perform calls triggerEvent("OnEnterVehicle"), so its time holds EVERY
--     mod's OnEnterVehicle handler, whatever the load order.
--   ISSwitchVehicleSeat.perform, ISExitVehicle.perform, ISVehicleDashboard.setVehicle, ISInventoryPage.refreshBackpacks
--   ISWorldObjectContextMenu.createMenu (the whole right-click menu, every mod's entries)
--   ISVehicleMenu.OnFillWorldObjectContextMenu / FillMenuOutsideVehicle / onKeyStartPressed / onKeyPressed /
--     showRadialMenu / showRadialMenuOutside / onEnter
-- THE E KEY: vanilla's VehicleUtils.OnUseVehicle (server/Vehicles/Vehicles.lua, on the OnUseVehicle event) calls
-- ISVehicleMenu.onEnter through the table, so onEnter is the E press. ISVehicleMenu.onKeyPressed / onKeyStartPressed
-- are the other car keys (engine, heater, horn, seat menu) and run on every key press, so they open the window only
-- when one call is slow.
--
-- REGISTERED HANDLERS, SWAP OFF BY DEFAULT: vanilla registered ISVehicleMenu.OnFillWorldObjectContextMenu /
-- onKeyPressed / onKeyStartPressed with Events.X.Add(fn) at load; replacing the table field does not change the
-- registered handler. A swap (Remove the original from the event, Add the wrapper) would time them, but it adds the
-- wrapper at the end of the event's list, so vanilla's car entries would move below other mods' entries in the
-- right-click menu King uses all the time. So CFG.SWAP_EVENTS is false and those three are not wrapped at all; the
-- timing still comes through createMenu (the whole right-click build) and onEnter (the E press), which need no swap.
-- With SWAP_EVENTS = true a swap happens only when the original is surely the registered one: Events.X.Remove
-- exists, the field still holds the function it held when this file loaded, and getFilenameOfClosure says it was
-- defined in Vehicles/ISUI/ISVehicleMenu.lua (the file whose last lines register it). Otherwise the field is left
-- alone: a wrapper the event never calls would only break a later Events.X.Remove(field).
--
-- THE CAR WINDOW opens when King's own character presses E on a car (onEnter), right-clicks a car
-- (FillMenuOutsideVehicle, not the joypad test pass), opens the V car menu, or an enter action is made or starts
-- (ISEnterVehicle.new / .start / .perform); also when one call of a right-click or key handler takes over FN_MS.
-- It closes 4 s of real time after ISEnterVehicle.perform, or 8 s after the last opener if perform never comes
-- (30 s hard cap). While open, an OnTick handler records the gap between ticks (added on open, removed on close).
-- It keeps the worst gap, its phase (before start / during the enter animation / the perform tick / after perform),
-- the tick number in that phase, and the timed Lua that ran inside that frame (outermost calls only, so nested
-- wrapped calls are not counted twice). Each wrapped function's count, total and slowest call in the window are
-- kept on its own entry.
--
-- REPORT when the window closes, only if the worst gap is over GAP_MS or one wrapped call took over FN_MS. At most
-- two lines:
--   [EmpireCarLag] worst frame 640 ms after getting in (tick 2 after perform); ... timed Lua in that frame 12 ms, so
--     ~628 ms is engine-side (Java: vehicle:enter, models, sound, GC) or mod code not timed here. Lua: perform 12 ms, ...
--   [EmpireCarLag] per handler (01_EventTimer, only mods loaded after EmpireQoL; ...): OnEnterVehicle 8 ms over 3 (...)
-- A big frame with small timed Lua means the engine (or mod code nobody times, such as other mods' OnTick).
-- Plus one line at once (on the next tick) when a right-click / E / V / car-key call took over FN_MS.
--
-- PERFORMANCE: outside a window there is no OnTick handler and no per-frame work. A wrapped call costs two
-- timestamps and two pcalls (refreshBackpacks runs when the loot pane follows you, a few times a second at most).
-- Inside a window: one timestamp and a few numbers per tick. One table per window.
-- ERRORS: the original is called directly (no pcall), so its errors propagate exactly as before (a call that throws
-- is not timed). Our own bookkeeping runs under pcall and can never break the call.
--
-- UNVERIFIED IN GAME: the event swap, if turned on (Remove/Add of a vanilla handler from Lua, and the path
-- getFilenameOfClosure gives for a vanilla file: if it gives none, nothing is swapped); that the Java side finds ISEnterVehicle.start / perform
-- through the action's class after game start (likely: mods that override timed-action methods rely on the same
-- lookup, and the action is only made when King presses E); that the E key reaches ISVehicleMenu.onEnter through
-- OnUseVehicle (the Java trigger was not read); and whether OnTick runs while paused (a gap of 10 s or more is
-- skipped as a pause). The install line in console.txt says what was wrapped and which swaps happened.

local CFG = {
    ENABLED          = true,
    GAP_MS           = 100,    -- report a window whose worst frame is over this
    FN_MS            = 30,     -- ... or where one wrapped call took over this; also the at-once line for a slow menu/key call
    AFTER_PERFORM_MS = 4000,   -- the window closes this long after ISEnterVehicle.perform
    NO_PERFORM_MS    = 8000,   -- ... or this long after the last opener when perform never comes
    MAX_MS           = 30000,  -- hard cap on one window
    PAUSE_MS         = 10000,  -- a gap this long is a pause or alt-tab, not a hitch: skipped
    TOP              = 6,      -- functions named in the report
    SWAP_EVENTS      = false,  -- Remove/Add swap for the three registered ISVehicleMenu handlers (moves car menu entries)
}

if EmpireCarLag ~= nil then return end   -- loaded twice: keep the first
local S = { installed = false, win = nil, busy = false, wins = 0, reports = 0, lines = 0, swapped = 0,
            entries = {}, byName = {}, notWrapped = {}, atLoad = {}, list = {}, parts = {} }
EmpireCarLag = { cfg = CFG, state = S }

local VMENU_FILE = "Vehicles/ISUI/ISVehicleMenu.lua"

local function now() return getTimestampMs() end

local function isMe(chr)
    if chr == nil or type(getPlayer) ~= "function" then return false end
    local p = getPlayer()
    return p ~= nil and chr == p
end
-- gates: is this call King's own interaction (opens the window, sets the start/perform marks)?
local function gateSelf(self) return type(self) == "table" and isMe(self.character) end
local function gateArg1(chr) return isMe(chr) end
local function gateArg2(cls, chr) return isMe(chr) end
local function gateNotTest(a, b, c, test) return not test end

-- { table, field, short name, open = "always"|"slow", gate, mark = "start"|"perform", ask = what it is, event }
local SPECS = {
    { "ISEnterVehicle", "new", "new", open = "always", gate = gateArg2 },
    { "ISEnterVehicle", "start", "start", open = "always", gate = gateSelf, mark = "start" },
    { "ISEnterVehicle", "perform", "perform", open = "always", gate = gateSelf, mark = "perform" },
    { "ISSwitchVehicleSeat", "perform", "switchSeat.perform" },
    { "ISExitVehicle", "perform", "exit.perform" },
    { "ISVehicleDashboard", "setVehicle", "setVehicle" },
    { "ISInventoryPage", "refreshBackpacks", "refreshBackpacks" },
    { "ISWorldObjectContextMenu", "createMenu", "createMenu", ask = "the whole right-click menu, every mod's entries" },
    { "ISVehicleMenu", "OnFillWorldObjectContextMenu", "OnFillWorldObjectContextMenu", open = "slow", gate = gateNotTest,
      event = "OnFillWorldObjectContextMenu", ask = "vanilla's right-click handler for cars" },
    { "ISVehicleMenu", "FillMenuOutsideVehicle", "FillMenuOutsideVehicle", open = "always", gate = gateNotTest,
      ask = "the car's right-click entries" },
    { "ISVehicleMenu", "onKeyStartPressed", "onKeyStartPressed", open = "slow", event = "OnKeyStartPressed",
      ask = "vanilla's car key handler: horn, seat menu" },
    { "ISVehicleMenu", "onKeyPressed", "onKeyPressed", open = "slow", event = "OnKeyPressed",
      ask = "vanilla's car key handler: engine, heater, mechanics" },
    { "ISVehicleMenu", "showRadialMenu", "showRadialMenu", open = "always", gate = gateArg1, ask = "the V car menu" },
    { "ISVehicleMenu", "showRadialMenuOutside", "showRadialMenuOutside", open = "always", gate = gateArg1,
      ask = "the V car menu outside" },
    { "ISVehicleMenu", "onEnter", "onEnter", open = "always", gate = gateArg1,
      ask = "E on a car: seat checks and queuing the walk, door and enter actions" },
}

local onTick, openWindow, closeWindow, report   -- forward

local function phaseText(ph, k)
    if ph == 1 then return string.format("before the enter action started (tick %d after the window opened)", k) end
    if ph == 2 then return string.format("during the enter animation (tick %d after start)", k) end
    if ph == 3 then return "on the perform tick (sitting down; every mod's OnEnterVehicle handler runs there)" end
    if ph == 4 then return string.format("after getting in (tick %d after perform)", k) end
    return "(no tick measured)"
end

openWindow = function(t, e)
    local w = S.win
    if w then
        if not w.performAt then   -- a new opener before perform: give it its own 8 s
            local d = math.min(t + CFG.NO_PERFORM_MS, w.hardEnd)
            if d > w.deadline then w.deadline = d end
        end
        return w
    end
    local ents = S.entries
    for i = 1, #ents do local x = ents[i]; x.n = 0; x.ms = 0; x.max = 0 end
    Events.OnTick.Add(onTick)
    w = { openedAt = t, lastTick = t, deadline = t + CFG.NO_PERFORM_MS, hardEnd = t + CFG.MAX_MS, cause = e.name,
          ticks = 0, skipped = 0, before = 0, during = 0, after = 0, lua = 0,
          worst = -1, worstPhase = 0, worstK = 0, worstLua = 0, askMs = 0, askDone = false, pendingPerform = false }
    S.win = w
    S.wins = S.wins + 1
    return w
end

local function printAsk(w)
    local e = w.ask
    S.lines = S.lines + 1
    print(string.format("[EmpireCarLag] slow car interaction: %s took %d ms in Lua (%s)%s",
        e.name, w.askMs, e.ask, (e.open ~= "slow" and not w.startAt) and ", before the enter action started" or ""))
end

onTick = function()
    local w = S.win
    if not w then pcall(Events.OnTick.Remove, onTick); return end
    local t = now()
    local gap = t - w.lastTick
    w.lastTick = t
    S.busy = false   -- a wrapped call that threw never cleared it; calls never span ticks
    local ph, k
    if w.pendingPerform then
        w.pendingPerform = false; ph = 3; k = 1
    elseif w.performAt then
        w.after = w.after + 1; ph = 4; k = w.after
    elseif w.startAt then
        w.during = w.during + 1; ph = 2; k = w.during
    else
        w.before = w.before + 1; ph = 1; k = w.before
    end
    if gap >= CFG.PAUSE_MS then
        w.skipped = w.skipped + 1
    else
        w.ticks = w.ticks + 1
        if gap > w.worst then w.worst = gap; w.worstPhase = ph; w.worstK = k; w.worstLua = w.lua end
    end
    w.lua = 0
    if w.ask and not w.askDone then w.askDone = true; pcall(printAsk, w) end
    if t >= w.deadline then closeWindow() end
end

closeWindow = function()
    local w = S.win
    S.win = nil
    pcall(Events.OnTick.Remove, onTick)
    if w then pcall(report, w) end
end

local function byMs(a, b) return a.ms > b.ms end

report = function(w)
    local list, parts = S.list, S.parts
    for i = #list, 1, -1 do list[i] = nil end
    for i = #parts, 1, -1 do parts[i] = nil end
    local slowCall = false
    local ents = S.entries
    for i = 1, #ents do
        local e = ents[i]
        if e.n > 0 then list[#list + 1] = e end
        if e.max > CFG.FN_MS then slowCall = true end
    end
    if not (w.worst > CFG.GAP_MS or slowCall) then return end
    table.sort(list, byMs)
    for i = 1, math.min(CFG.TOP, #list) do
        local e = list[i]
        if e.n > 1 then parts[i] = string.format("%s %dx %d ms (max %d)", e.name, e.n, e.ms, e.max)
        else parts[i] = string.format("%s %d ms", e.name, e.ms) end
    end
    if #list > CFG.TOP then parts[#parts + 1] = string.format("%d more", #list - CFG.TOP) end
    local worst = w.worst
    if worst < 0 then worst = 0 end
    local lua = w.worstLua
    local split
    if worst > 0 and lua * 2 >= worst then
        split = string.format("timed Lua in that frame %d ms, so mostly Lua (named below)", lua)
    else
        split = string.format("timed Lua in that frame %d ms, so ~%d ms is engine-side (Java: vehicle:enter, models, sound, GC) or mod code not timed here",
            lua, worst - lua)
    end
    S.reports = S.reports + 1
    S.lines = S.lines + 1
    print(string.format("[EmpireCarLag] worst frame %d ms %s; %d ticks over %.1f s, opened by %s; %s. Lua: %s",
        worst, phaseText(w.worstPhase, w.worstK), w.ticks, (w.lastTick - w.openedAt) / 1000, w.cause, split,
        #parts > 0 and table.concat(parts, ", ") or "none"))
    -- the second line: what 01_EventTimer saw of the vehicle events during this window (handlers added after it)
    local last = EmpireEventTimer and EmpireEventTimer.state and EmpireEventTimer.state.last
    if type(last) ~= "table" then return end
    local seen = {}
    for _, name in ipairs({ "OnEnterVehicle", "OnSwitchVehicleSeat", "OnExitVehicle" }) do
        local r = last[name]
        if type(r) == "table" and type(r.at) == "number" and r.at >= w.openedAt then
            seen[#seen + 1] = string.format("%s %d ms over %d (slowest: %s)", name, r.total, r.n, tostring(r.slowest))
        end
    end
    if #seen > 0 then
        S.lines = S.lines + 1
        print("[EmpireCarLag] per handler (01_EventTimer, only mods loaded after EmpireQoL; perform above holds them all): "
            .. table.concat(seen, "; "))
    end
end

-- the timing core; both halves run under pcall from the wrapper
local function begin(e, ...)
    local t0 = now()
    local mine = true
    if e.gate then mine = e.gate(...) and true or false end
    if mine and e.open == "always" then openWindow(t0, e) end
    local w = S.win
    if w and mine and e.mark == "start" and not w.startAt and not w.performAt then w.startAt = t0 end
    local top = not S.busy
    if top then S.busy = true end
    return t0, top, mine
end

local function finish(e, t0, top, mine)
    local t1 = now()
    local ms = t1 - t0
    if top then S.busy = false end
    local w = S.win
    if not w and e.open == "slow" and mine and ms > CFG.FN_MS then w = openWindow(t0, e) end
    if not w then return end
    e.n = e.n + 1
    e.ms = e.ms + ms
    if ms > e.max then e.max = ms end
    if top then w.lua = w.lua + ms end
    if mine and e.mark == "perform" and not w.performAt then
        w.performAt = t1
        w.pendingPerform = true
        w.deadline = math.min(t1 + CFG.AFTER_PERFORM_MS, w.hardEnd)
    end
    if e.ask and mine and ms > CFG.FN_MS and not w.askDone and ms > w.askMs then w.askMs = ms; w.ask = e end
end

local function makeWrapper(e, orig)
    local function after(t0, top, mine, ...)
        pcall(finish, e, t0, top, mine)
        return ...
    end
    return function(...)
        if not CFG.ENABLED then return orig(...) end
        local ok, t0, top, mine = pcall(begin, e, ...)
        if not ok then return orig(...) end
        return after(t0, top, mine, orig(...))
    end
end

local function definedIn(f, tail)
    if type(getFilenameOfClosure) ~= "function" then return false end
    if type(instanceof) == "function" and not instanceof(f, "LuaClosure") then return false end
    local file = getFilenameOfClosure(f)
    if type(file) ~= "string" then return false end
    file = string.gsub(file, "\\", "/")
    return #file >= #tail and string.sub(file, -#tail) == tail
end

-- true when swapped; otherwise a short reason (the field is then left alone)
local function swapEvent(sp, cur, wrapper)
    if not CFG.SWAP_EVENTS then return "swap off" end
    local ev = Events and Events[sp.event]
    if ev == nil or type(ev.Add) ~= "function" or type(ev.Remove) ~= "function" then return "no Events." .. sp.event .. ".Remove" end
    if S.atLoad[sp[1] .. "." .. sp[2]] ~= cur then return "changed after this file loaded" end
    if not definedIn(cur, VMENU_FILE) then return "not defined in ISVehicleMenu.lua" end
    if not pcall(ev.Remove, cur) then return "Remove failed" end
    if not pcall(ev.Add, wrapper) then pcall(ev.Add, cur); return "Add failed" end
    S.swapped = S.swapped + 1
    return true
end

local function installOne(sp)
    local tbl = _G[sp[1]]
    if type(tbl) ~= "table" then return "missing" end
    local orig = tbl[sp[2]]
    if type(orig) ~= "function" then return "missing" end
    local e = { name = sp[3], open = sp.open, gate = sp.gate, mark = sp.mark, ask = sp.ask, n = 0, ms = 0, max = 0 }
    local wrapper = makeWrapper(e, orig)
    if sp.event then
        local res = swapEvent(sp, orig, wrapper)
        if res ~= true then return res end
    end
    tbl[sp[2]] = wrapper
    e.orig, e.wrapper = orig, wrapper
    S.entries[#S.entries + 1] = e
    S.byName[e.name] = e
    return true
end

local function install()
    if S.installed then return end
    S.installed = true
    for _, sp in ipairs(SPECS) do
        local ok, res = pcall(installOne, sp)
        if not ok or (res ~= true and res ~= "swap off") then
            S.notWrapped[#S.notWrapped + 1] = sp[1] .. "." .. sp[2] .. " (" .. (ok and tostring(res) or ("error: " .. tostring(res))) .. ")"
        end
    end
    print(string.format("[EmpireCarLag] watching %d car functions from game start (%s)%s. Prints when the seconds around getting into a car have a frame over %d ms or one call over %d ms.",
        #S.entries, CFG.SWAP_EVENTS and string.format("event swaps %d of 3", S.swapped) or "event swaps off", #S.notWrapped > 0 and ("; not wrapped: " .. table.concat(S.notWrapped, ", ")) or "",
        CFG.GAP_MS, CFG.FN_MS))
end

S.onTick = onTick   -- for the test: it must never be on Events.OnTick outside a window

-- the registered handlers as they are now, while this file loads (vanilla client Lua has loaded)
for _, sp in ipairs(SPECS) do
    if sp.event then
        local tbl = _G[sp[1]]
        if type(tbl) == "table" then S.atLoad[sp[1] .. "." .. sp[2]] = tbl[sp[2]] end
    end
end

if Events and Events.OnGameStart and type(Events.OnGameStart.Add) == "function" then
    Events.OnGameStart.Add(install)
end
