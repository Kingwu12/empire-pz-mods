-- Empire QoL :: 01_EventTimer.lua  (29 Nov 2026, B42.22)
-- King: "lag when getting into a car". Nobody knows which handler causes it, so this finds out.
-- CAR-ENTRY LAG PROBE: wraps Events.OnEnterVehicle / OnExitVehicle / OnSwitchVehicleSeat .Add so that every
-- handler added AFTER this file is timed (getTimestampMs around each call). When one firing of an event takes more
-- than SLOW_MS in total it prints ONE console line: the event, the total, and the slowest three handlers named
-- by their source file and first line. A second probe prints the time from OnEnterVehicle to the next OnTick when
-- that is more than STALL_MS (catches stalls inside the engine, which no Lua handler can show).
--
-- LIMIT, read this first: EmpireQoL's client files load in filename order and "01_" loads very early, but it
-- cannot see handlers that mods loaded BEFORE it already added (vanilla's own, and any mod whose folder sorts
-- earlier). Those are not timed and not in the totals. A firing's total is the sum of the timed handlers only.
-- 1 Dec: this printed nothing in King's session while the lag went on, so 03_CarLag.lua now times the whole car
-- entry from outside (ISEnterVehicle.perform holds every mod's OnEnterVehicle handler). Each event's last firing is
-- kept in EmpireEventTimer.state.last[event] = { total, n, slowest, at } for 03_CarLag's second report line.
--
-- NAMING: vanilla's debug UIs read a closure's file with getFilenameOfClosure(closure) and getFirstLineOfClosure
-- (ObjectViewer.lua guards it with instanceof(item, "LuaClosure")). It is called once, when the handler is
-- added, never when the event fires. A Java function or anything else falls back to "handler #N" (N = order
-- the handler was added in).
--
-- DESIGN:
--   * Remove(original) still works: an original -> wrapper map (a stack per function, in case one function was
--     added twice) so the real Remove gets the wrapper.
--   * Errors propagate exactly as before: the wrapper calls the handler with no pcall, so the engine's own
--     handler-error logging sees the same error. (A handler that throws is not timed.)
--   * A new firing is told apart by order: handlers of one firing run in the order they were added, so a handler
--     whose number is not above the previous one's starts a new firing and the previous firing is reported.
--     The last firing of a burst is reported on the next OnTick.
--
-- GAME-CLOCK EVENTS (1 Dec 2026): EveryOneMinute / EveryTenMinutes / EveryHours / EveryDays are wrapped the same way,
-- with their own limit (PERIODIC_SLOW_MS) and at most one line per event per PERIODIC_GAP_MS. The engine's Event.Add
-- is a plain ArrayList.add (read from the 42.22 jar), so a wrapper per Add keeps the same order and the same
-- duplicates as before.
--
-- PERFORMANCE: nothing runs unless one of the wrapped events fires. A firing costs two timestamps per timed handler.
-- The OnTick handler is added when an event fires and removes itself on the tick that reports, so no per-tick
-- work exists in between.
--
-- UNVERIFIED: getFilenameOfClosure / getFirstLineOfClosure were checked in the jar's GlobalObject and vanilla
-- debug Lua, but never called from a mod handler in game; if they return nil the name falls back to "handler #N".
-- Whether Events.X.Add can be reassigned: the jar's Event.register rawsets Add/Remove into a plain Lua table
-- per event, so assignment works (a mock test proves our side only).

local CFG = {
    ENABLED  = true,
    SLOW_MS  = 15,    -- report a firing whose timed handlers took more than this in total
    STALL_MS = 50,    -- report OnEnterVehicle -> next OnTick when it is more than this
    TOP      = 3,     -- slowest handlers named in a report
    -- 1 Dec 2026, King: "the game is lagging more and more could you spot what?". His console showed hundreds of
    -- spikes over 50 ms that the perf mod could only call "uncategorised". The base-wide work (sorting, crew passes,
    -- restocks, base index) runs on the game clock, so those events are timed too, with their own limit.
    PERIODIC_SLOW_MS = 50,     -- report a game-clock firing whose timed handlers took more than this in total
    PERIODIC_GAP_MS  = 10000,  -- at most one line per game-clock event per this many real ms (sleep and fast
                               -- forward fire them many times a second); the next line says how many were held back
}
local EVENTS = { "OnEnterVehicle", "OnExitVehicle", "OnSwitchVehicleSeat" }
local PERIODIC = { "EveryOneMinute", "EveryTenMinutes", "EveryHours", "EveryDays" }
local isPeriodic = {}
for _, n in ipairs(PERIODIC) do isPeriodic[n] = true end

if EmpireEventTimer ~= nil then return end   -- loaded twice: keep the first wrapping
local state = { seq = 0, ev = {}, enterAt = nil, armed = false, wrappers = {}, handlers = {}, reports = 0, last = {},
                printedAt = {}, held = {} }
EmpireEventTimer = { cfg = CFG, state = state }

local function now() return getTimestampMs() end

-- a short name for a handler closure: mod folder (or last path segments) + file + first line
local function nameOf(f, n)
    local file, line = nil, nil
    if type(f) == "function" and type(getFilenameOfClosure) == "function" and instanceof(f, "LuaClosure") then
        file = getFilenameOfClosure(f)
        if type(getFirstLineOfClosure) == "function" then line = getFirstLineOfClosure(f) end
    end
    if type(file) ~= "string" or file == "" then return "handler #" .. n end
    file = file:gsub("\\", "/")
    local tail = file:match("/mods/(.+)$") or file:match("([^/]+/[^/]+/[^/]+)$") or file
    return tail .. (line and (":" .. tostring(line)) or "") .. " (#" .. n .. ")"
end

local report   -- forward
local onTick

local function arm()
    if state.armed then return end
    state.armed = true
    Events.OnTick.Add(onTick)
end

-- one firing's record per event: { last = seq of the previous handler, total = ms, n = handlers, top = {{name, ms}} }
local function rec(name)
    local r = state.ev[name]
    if not r then r = { last = 0, total = 0, n = 0, top = {} }; state.ev[name] = r end
    return r
end

report = function(name, r)
    if r.n > 0 then
        table.sort(r.top, function(a, b) return a.ms > b.ms end)
        local parts = {}
        for i = 1, math.min(CFG.TOP, #r.top) do parts[i] = string.format("%s %dms", r.top[i].name, r.top[i].ms) end
        local slowest = table.concat(parts, " | ")
        -- kept for 03_CarLag's report (its second line), whether or not this firing was slow
        state.last[name] = { total = r.total, n = r.n, slowest = slowest, at = now() }
        local limit = isPeriodic[name] and CFG.PERIODIC_SLOW_MS or CFG.SLOW_MS
        if r.total > limit then
            local t = now()
            if isPeriodic[name] and state.printedAt[name] and (t - state.printedAt[name]) < CFG.PERIODIC_GAP_MS then
                state.held[name] = (state.held[name] or 0) + 1   -- too soon after the last line for this event
            else
                local held = state.held[name] or 0
                state.held[name] = 0
                state.printedAt[name] = t
                state.reports = state.reports + 1
                print(string.format("[EmpireEventTimer] %s took %d ms over %d timed handlers; slowest: %s%s",
                    name, r.total, r.n, slowest,
                    held > 0 and string.format(" (+%d more slow firings since the last line)", held) or ""))
            end
        end
    end
    r.last, r.total, r.n, r.top = 0, 0, 0, {}
end

local function record(name, seq, label, ms)
    local r = rec(name)
    if seq <= r.last and r.n > 0 then report(name, r) end   -- a new firing began: close the previous one
    r.last = seq
    r.total = r.total + ms
    r.n = r.n + 1
    -- keep only the slowest TOP entries (a firing has a handful of handlers; the list stays tiny)
    local top = r.top
    top[#top + 1] = { name = label, ms = ms }
    if #top > CFG.TOP + 4 then
        table.sort(top, function(a, b) return a.ms > b.ms end)
        for i = #top, CFG.TOP + 1, -1 do top[i] = nil end
    end
    arm()
end

onTick = function()
    state.armed = false
    Events.OnTick.Remove(onTick)
    for _, list in ipairs({ EVENTS, PERIODIC }) do
        for _, name in ipairs(list) do
            local r = state.ev[name]
            if r and r.n > 0 then report(name, r) end
        end
    end
    local t0 = state.enterAt
    if t0 then
        state.enterAt = nil
        local dt = now() - t0
        if dt > CFG.STALL_MS then
            state.reports = state.reports + 1
            print(string.format("[EmpireEventTimer] OnEnterVehicle -> next OnTick took %d ms (engine-side stall if the handlers above are small)", dt))
        end
    end
end

local function wrapEvent(name)
    local ev = Events[name]
    if type(ev) ~= "table" and type(ev) ~= "userdata" then return false end
    local origAdd, origRemove = ev.Add, ev.Remove
    if type(origAdd) ~= "function" or type(origRemove) ~= "function" then return false end
    local map = {}   -- original handler -> stack of wrappers
    local entries = {}
    state.handlers[name] = entries   -- late compatibility guards may replace a proven hot handler by its source label
    local function after(name_, seq, label, t0, ...)
        record(name_, seq, label, now() - t0)
        return ...
    end
    ev.Add = function(f, ...)
        if not CFG.ENABLED or type(f) ~= "function" then return origAdd(f, ...) end
        state.seq = state.seq + 1
        local seq = state.seq
        local label = nameOf(f, seq)
        local function wrapper(...)
            return after(name, seq, label, now(), f(...))
        end
        local st = map[f]
        if not st then st = {}; map[f] = st end
        st[#st + 1] = wrapper
        entries[#entries + 1] = { original = f, wrapper = wrapper, label = label, seq = seq, active = true }
        return origAdd(wrapper, ...)
    end
    ev.Remove = function(f, ...)
        local st = type(f) == "function" and map[f] or nil
        if st and #st > 0 then
            local w = st[#st]
            st[#st] = nil
            if #st == 0 then map[f] = nil end
            for i = #entries, 1, -1 do
                local e = entries[i]
                if e.active and e.wrapper == w then e.active = false; break end
            end
            return origRemove(w, ...)
        end
        return origRemove(f, ...)
    end
    state.wrappers[name] = true
    return true
end

-- the OnEnterVehicle stamp for the engine-stall probe: added with the ORIGINAL Add before wrapping, so it is
-- not timed itself and runs as early as a handler can
if Events.OnEnterVehicle and type(Events.OnEnterVehicle.Add) == "function" then
    state.stamp = function()
        if not CFG.ENABLED then return end
        state.enterAt = now()
        arm()
    end
    Events.OnEnterVehicle.Add(state.stamp)
end

local wrapped, wrappedP = 0, 0
for _, name in ipairs(EVENTS) do if wrapEvent(name) then wrapped = wrapped + 1 end end
for _, name in ipairs(PERIODIC) do if wrapEvent(name) then wrappedP = wrappedP + 1 end end

print(string.format("[EmpireQoL] EventTimer loaded: timing handlers added after this file on %d vehicle events (slow firing > %d ms, enter-to-tick stall > %d ms) and %d game-clock events (slow firing > %d ms). Handlers from mods that load earlier are not seen.",
    wrapped, CFG.SLOW_MS, CFG.STALL_MS, wrappedP, CFG.PERIODIC_SLOW_MS))
