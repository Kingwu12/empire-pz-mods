-- Empire QoL - Horde nights (1 Dec 2026): every 4-6 in-game days a horde walks to the base at night, made only of
-- zombies that are already on the map, so the base's guns and ammo get used.
-- King: "we dont want randomly spawning zombies... like lets say if i cleared river side then those zombies to form
--        that horde will need to basically start walking ages ago". Zombie respawn is off in his save and stays off.
--
-- HOW: a moving sound. Nothing here makes a zombie: no spawn call of any kind (tests/chores/hordenight_test.lua greps
--   this file for the game's spawn functions). The game's Lua global addSound(source, x, y, z, radius, volume) with a
--   radius of 50 or more also reaches the zombie population manager (WorldSoundManager.addSound ->
--   ZombiePopulationManager.addWorldSound), which moves the virtual zombies of unloaded areas toward the sound; loaded
--   zombies hear it the normal way. The vanilla helicopter uses the same path with radius 500. So the horde is whatever
--   real zombies live along the lure's path: an area King cleared sends nobody.
--
-- WHAT IT DOES (single player; every 10 game minutes, nothing per frame; state in ModData "EmpireHordeNight", so a save
--   and load in the middle of a horde carries on where it was):
--   1. SCHEDULE. One horde every 4-6 days, setting off at 16:00. The first one comes 4-6 days after this file first runs,
--      never on the night it is installed.
--   2. SET OFF (16:00). The base is the painted Empire base (EmpireBases.getEmpireZoneBase: one box around every painted
--      base tile, yard included, the same box every Empire feature uses), else the registered "Main" base. No base: that
--      horde is skipped with one console line and the next one is scheduled. One of 8 directions, never the same as the
--      last horde. The lure starts 220 tiles out from the base edge on that side; its radius (and volume) grows by 15 a
--      horde from 80 to at most 200. A red halo and the player say "A horde is gathering to the north-east. It should
--      reach the base around midnight."
--   3. WALK IN. Every 10 minutes the sound plays at the lure point, then the point moves straight toward the base so it
--      stands 12 tiles outside the base edge at 23:00. Each step is the distance left divided by the ticks left, so a
--      reload or a skipped tick still arrives on time. An hour before: "The horde is close: north-east side."
--   4. AT THE WALLS. From arrival to 02:00 the sound stays at that spot (radius 60), holding the horde there and drawing
--      the zombies nearby, then it stops. Console: how many live zombies are loaded within 40 tiles of the base on
--      arrival and an hour later (NPC Crew members are not counted). The next horde is scheduled 4-6 days after this one.
--   The lure is placed from the base, not the player, so it runs while the player is away. Warnings go to the local
--   player only, and none while he is dead. Empire menu (21_EmpireMenu): "Horde nights: ON/OFF" (OFF stops a running
--   horde at once) and "Horde night: tonight" (16:00 today; later than that it sets off at once and still arrives about
--   23:00, or within 2 game hours after 21:00). Console lines start with [EmpireHordeNight]. Tune in EmpireHordeNight.CFG.
--
-- NOT VERIFIED in the engine (the population manager's native part cannot be read): how far unloaded zombies really walk
--   toward a sound and how fast, how tightly they group behind a moving lure, what happens when the lure crosses the
--   river, and whether they break the walls (that needs the sandbox option Damage Construction, the Empire menu's
--   "Zombies attack my walls", which is being turned on separately). The console counts are there to tune START_DIST,
--   the radius and the times after the first real horde.

EmpireHordeNight = EmpireHordeNight or {}
local M = EmpireHordeNight

local TAG = "[EmpireHordeNight] "

M.CFG = {
    MIN_DAYS = 4,          -- days between hordes: MIN_DAYS to MAX_DAYS (ZombRand)
    MAX_DAYS = 6,
    START_HOUR = 16,       -- the horde sets off at 16:00
    ARRIVE_HOUR = 23,      -- and the lure reaches the wall at 23:00
    HOLD_UNTIL = 26,       -- it holds at the wall until 02:00 the next morning (24 + 2)
    LATE_HOUR = 21,        -- set off later than 21:00 ("tonight" pressed late): arrive LATE_WALK hours later instead
    LATE_WALK = 2,
    CLOSE_HOURS = 1,       -- the "close" warning, this many hours before arrival
    START_DIST = 220,      -- tiles from the base edge where the lure starts
    ARRIVE_OUT = 12,       -- tiles outside the base edge where it stops
    RADIUS_FIRST = 80,     -- horde 1's radius (volume = radius); 50 or more is what reaches unloaded zombies
    RADIUS_STEP = 15,      -- added per horde
    RADIUS_MAX = 200,
    HOLD_RADIUS = 60,      -- at the wall
    COUNT_REACH = 40,      -- console counts: live zombies loaded within this many tiles of the base box
    LATER_HOURS = 1,       -- the second count, this long after arrival
}
local CFG = M.CFG
local EPS = 1 / 60         -- one game minute of slack on every time compare

-- PZ map: x grows to the east, y grows to the south
M.DIRS = {
    { key = "N",  name = "north",      dx = 0,  dy = -1 },
    { key = "NE", name = "north-east", dx = 1,  dy = -1 },
    { key = "E",  name = "east",       dx = 1,  dy = 0 },
    { key = "SE", name = "south-east", dx = 1,  dy = 1 },
    { key = "S",  name = "south",      dx = 0,  dy = 1 },
    { key = "SW", name = "south-west", dx = -1, dy = 1 },
    { key = "W",  name = "west",       dx = -1, dy = 0 },
    { key = "NW", name = "north-west", dx = -1, dy = -1 },
}

local floor = math.floor

local function say(s) print(TAG .. s) end

M._failed = {}
local function failOnce(what, err)
    if M._failed[what] then return end
    M._failed[what] = true
    say(what .. " failed: " .. tostring(err))
end

local function fl(x) return tostring(floor(x)) end

-- "HH:MM" of a time of day in hours (a world-age time minus the world age of that day's 00:00)
local function hhmm(t)
    local mins = floor((t % 24) * 60 + 0.5)
    if mins >= 1440 then mins = mins - 1440 end
    local h, m = floor(mins / 60), mins % 60
    return (h < 10 and "0" or "") .. h .. ":" .. (m < 10 and "0" or "") .. m
end

local function dirOf(key)
    for _, dd in ipairs(M.DIRS) do if dd.key == key then return dd end end
    return M.DIRS[1]
end

local function mpClient()
    local c = false
    pcall(function() c = isClient and isClient() end)
    return c and true or false
end

function M.ready() return not mpClient() end

local function store()
    local d = nil
    pcall(function() d = ModData.getOrCreate("EmpireHordeNight") end)
    if type(d) ~= "table" then return nil end
    if type(d.count) ~= "number" then d.count = 0 end
    return d
end
function M.state() return store() end

-- world-age hours and time of day (0-24), or nil
local function clock()
    local w, t = nil, nil
    local ok, err = pcall(function()
        local gt = getGameTime()
        w = gt:getWorldAgeHours()
        t = gt:getTimeOfDay()
    end)
    if not ok then failOnce("clock", err) end
    if type(w) ~= "number" or type(t) ~= "number" then return nil end
    return w, t
end

-- world-age hours at 00:00 of the day `now` falls in, snapped to the 10-minute grid
local function dayStartOf(now, tod) return floor((now - tod) * 6 + 0.5) / 6 end

-- the game's day count of a world-age time (day 1 = the world's first day)
function M.dayNumber(t) return floor((t + EPS) / 24) + 1 end

local function rand(n)
    local r = 0
    pcall(function() r = ZombRand(n) end)
    r = floor(tonumber(r) or 0)
    if r < 0 then r = 0 end
    if r > n - 1 then r = n - 1 end
    return r
end

-- one of the 8 directions, never `last`
function M.pickDir(last)
    local pool = {}
    for _, dd in ipairs(M.DIRS) do
        if dd.key ~= last then pool[#pool + 1] = dd end
    end
    return pool[rand(#pool) + 1]
end

function M.radiusFor(n)
    return math.min(CFG.RADIUS_FIRST + CFG.RADIUS_STEP * ((n or 1) - 1), CFG.RADIUS_MAX)
end

-- the main Empire base as a box { x1, x2, y1, y2 }, or nil
function M.findBase()
    local b = nil
    pcall(function()
        if EmpireBases and EmpireBases.getEmpireZoneBase then b = EmpireBases.getEmpireZoneBase() end
    end)
    if not b then
        pcall(function()
            if not (EmpireBases and EmpireBases.list) then return end
            local list = EmpireBases.list() or {}
            for _, lb in ipairs(list) do if lb.name == "Main" then b = lb; break end end
            b = b or list[1]
        end)
    end
    if type(b) ~= "table" then return nil end
    local x1, x2, y1, y2 = tonumber(b.x1), tonumber(b.x2), tonumber(b.y1), tonumber(b.y2)
    if not (x1 and x2 and y1 and y2) then return nil end
    if x1 == 0 and x2 == 0 and y1 == 0 and y2 == 0 then return nil end
    return { x1 = math.min(x1, x2), x2 = math.max(x1, x2), y1 = math.min(y1, y2), y2 = math.max(y1, y2) }
end

-- the point of the base box's edge on that side (a corner for a diagonal), and the unit step outwards
function M.edge(base, dd)
    local ex = (base.x1 + base.x2) / 2
    if dd.dx < 0 then ex = base.x1 elseif dd.dx > 0 then ex = base.x2 end
    local ey = (base.y1 + base.y2) / 2
    if dd.dy < 0 then ey = base.y1 elseif dd.dy > 0 then ey = base.y2 end
    local len = math.sqrt(dd.dx * dd.dx + dd.dy * dd.dy)
    return ex, ey, dd.dx / len, dd.dy / len
end

-- live zombies the game has loaded inside the box x1..x2, y1..y2 (NPC Crew members left out); nil if unreadable.
-- Only loaded zombies count: the ones the game keeps near the player. Virtual zombies in unloaded areas are not in the list.
function M.countIn(x1, x2, y1, y2)
    local n = nil
    local ok, err = pcall(function()
        local list = getCell():getZombieList()
        local crew = (type(BanditZombie) == "table" and type(BanditZombie.CacheLightB) == "table"
            and type(BanditUtils) == "table" and BanditUtils.GetZombieID) and BanditZombie.CacheLightB or nil
        n = 0
        for i = 0, list:size() - 1 do
            pcall(function()
                local z = list:get(i)
                if not z or z:isDead() then return end
                local x, y = z:getX(), z:getY()
                if x < x1 or x > x2 or y < y1 or y > y2 then return end
                if crew then
                    local id = BanditUtils.GetZombieID(z)
                    if id ~= nil and crew[id] ~= nil then return end
                end
                n = n + 1
            end)
        end
    end)
    if not ok then failOnce("zombie count", err); return nil end
    return n
end

-- within COUNT_REACH tiles of the base box
function M.countNear(a)
    local r = CFG.COUNT_REACH
    return M.countIn(a.bx1 - r, a.bx2 + r, a.by1 - r, a.by2 + r)
end

-- warnings: the local player only, never while dead
local function warn(text, player)
    local p = player
    if not p then pcall(function() p = getSpecificPlayer(0) end) end
    if not p then return false end
    local dead = false
    pcall(function() dead = p:isDead() end)
    if dead then return false end
    pcall(function() HaloTextHelper.addTextWithArrow(p, text, "[br/]", false, HaloTextHelper.getColorRed()) end)
    pcall(function() p:Say(text) end)
    return true
end

-- the lure itself: a world sound at (x, y, 0). source nil, radius >= 50 -> the population manager hears it too
local function lure(x, y, r)
    local ok, err = pcall(function() addSound(nil, floor(x), floor(y), 0, r, r) end)
    if not ok then failOnce("addSound", err) end
    return ok
end

-- the next horde MIN_DAYS..MAX_DAYS after the day starting at `fromDay`, at START_HOUR; returns the days
local function schedule(d, fromDay)
    local days = CFG.MIN_DAYS + rand(CFG.MAX_DAYS - CFG.MIN_DAYS + 1)
    d.nextStart = fromDay + days * 24 + CFG.START_HOUR
    return days
end

local function nextText(d)
    return "day " .. M.dayNumber(d.nextStart) .. " at " .. hhmm(CFG.START_HOUR)
end

-- 2. SET OFF. `day` = world-age hours at 00:00 of the horde's evening.
local function setOff(d, now, day)
    local base = M.findBase()
    if not base then
        local days = schedule(d, day)
        say("no Empire base found: horde skipped, next one on " .. nextText(d) .. " (" .. days .. " days later)")
        return false
    end
    local n = (d.count or 0) + 1
    local dd = M.pickDir(d.lastDir)
    local r = M.radiusFor(n)
    local ex, ey, ux, uy = M.edge(base, dd)
    local arriveAt = day + CFG.ARRIVE_HOUR
    if now > day + CFG.LATE_HOUR + EPS then arriveAt = now + CFG.LATE_WALK end
    local a = {
        n = n, dir = dd.key, day = day, startedAt = now, arriveAt = arriveAt,
        holdUntil = math.max(day + CFG.HOLD_UNTIL, arriveAt + CFG.LATER_HOURS),
        lx = ex + ux * CFG.START_DIST, ly = ey + uy * CFG.START_DIST,
        ax = ex + ux * CFG.ARRIVE_OUT, ay = ey + uy * CFG.ARRIVE_OUT,
        ex = ex, ey = ey, radius = r,
        bx1 = base.x1, bx2 = base.x2, by1 = base.y1, by2 = base.y2,
        hour = floor(now + EPS),
    }
    d.count = n
    d.lastDir = dd.key
    d.nextStart = nil
    d.active = a
    say("set off: horde " .. n .. " from " .. dd.name .. ", lure at " .. fl(a.lx) .. "," .. fl(a.ly) .. " radius " .. r
        .. " (reaches " .. fl(a.ax) .. "," .. fl(a.ay) .. " about " .. hhmm(arriveAt - day) .. ", holds there until "
        .. hhmm(a.holdUntil - day) .. ")")
    local left = arriveAt - now
    local when = "around midnight"
    if left < 4 then
        local h = math.max(1, floor(left + 0.5))
        when = h == 1 and "in about an hour" or ("in about " .. h .. " hours")
    end
    warn("A horde is gathering to the " .. dd.name .. ". It should reach the base " .. when .. ".")
    return true
end

-- 3 and 4. One tick of a running horde.
local function runActive(d, now)
    local a = d.active
    local dd = dirOf(a.dir)
    if not a.arrivedAt then
        if now < a.arriveAt - EPS then
            -- WALK IN: sound where the lure is, then move it by the distance left over the ticks left
            lure(a.lx, a.ly, a.radius)
            local h = floor(now + EPS)
            if h ~= a.hour then
                a.hour = h
                local out = math.sqrt((a.lx - a.ex) ^ 2 + (a.ly - a.ey) ^ 2)
                local c = M.countIn(a.lx - a.radius, a.lx + a.radius, a.ly - a.radius, a.ly + a.radius)
                say("walking: horde " .. a.n .. " lure at " .. fl(a.lx) .. "," .. fl(a.ly) .. ", " .. fl(out)
                    .. " tiles from the base edge, " .. (c and tostring(c) or "?") .. " loaded zombies within "
                    .. a.radius .. " tiles of it")
            end
            if not a.closeWarned and a.arriveAt - now <= CFG.CLOSE_HOURS + EPS then
                a.closeWarned = true
                warn("The horde is close: " .. dd.name .. " side.")
            end
            local left = math.max(1, floor((a.arriveAt - now) * 6 + 0.5))
            a.lx, a.ly = a.lx + (a.ax - a.lx) / left, a.ly + (a.ay - a.ly) / left
            return
        end
        -- AT THE WALLS
        a.lx, a.ly = a.ax, a.ay
        a.arrivedAt = now
        local c = M.countNear(a)
        say("arrived: " .. (c and tostring(c) or "?") .. " zombies near the base (horde " .. a.n .. " from the "
            .. dd.name .. ", holding at " .. fl(a.ax) .. "," .. fl(a.ay) .. " until " .. hhmm(a.holdUntil - a.day) .. ")")
    end
    if not a.laterDone and now >= a.arrivedAt + CFG.LATER_HOURS - EPS then
        a.laterDone = true
        local c = M.countNear(a)
        say("an hour later: " .. (c and tostring(c) or "?") .. " zombies near the base")
    end
    if now < a.holdUntil - EPS then
        lure(a.ax, a.ay, CFG.HOLD_RADIUS)
        return
    end
    if not a.laterDone then return end
    d.active = nil
    local days = schedule(d, a.day)
    say("horde " .. a.n .. " over: the lure stopped at " .. hhmm(now - a.day) .. ". Next horde on " .. nextText(d)
        .. " (" .. days .. " days after this one)")
end

local function step()
    local d = store()
    if not d then return end
    if d.enabled == false then
        d.active = nil
        return
    end
    local now, tod = clock()
    if not now then return end
    if type(d.active) == "table" then runActive(d, now); return end
    d.active = nil
    if type(d.nextStart) ~= "number" then
        local days = schedule(d, dayStartOf(now, tod))
        say("horde nights on: first horde on " .. nextText(d) .. " (in " .. days .. " days)")
        return
    end
    if now >= d.nextStart - EPS then
        if setOff(d, now, dayStartOf(d.nextStart - CFG.START_HOUR, 0)) then runActive(d, now) end
    end
end

-- Events.EveryTenMinutes. Never throws into the game's event loop.
function M.tick()
    if mpClient() then return end
    local ok, err = pcall(step)
    if not ok then failOnce("tick", err) end
end

-- ---------- Empire menu ----------

function M.isEnabled()
    if mpClient() then return false end
    local d = store()
    return d ~= nil and d.enabled ~= false
end

-- OFF stops a running horde at once (the next tick plays nothing). ON keeps a future date, else schedules 4-6 days out.
function M.setEnabled(on)
    on = on and true or false
    if mpClient() then return false end
    local d = store()
    if not d then return false end
    d.enabled = on
    if not on then
        if type(d.active) == "table" then
            say("horde nights off: horde " .. tostring(d.active.n) .. " called off, the lure stopped")
            d.nextStart = nil
        else
            say("horde nights off")
        end
        d.active = nil
        return false
    end
    local now, tod = clock()
    if now and type(d.active) ~= "table" and (type(d.nextStart) ~= "number" or d.nextStart < now) then
        local days = schedule(d, dayStartOf(now, tod))
        say("horde nights on: next horde on " .. nextText(d) .. " (in " .. days .. " days)")
    else
        say("horde nights on" .. (type(d.nextStart) == "number" and (": next horde on " .. nextText(d)) or ""))
    end
    return true
end

function M.menuLabel()
    if mpClient() then return "Horde nights (single player only)" end
    local d = store()
    if not d or d.enabled == false then return "Horde nights: OFF" end
    if type(d.active) == "table" then return "Horde nights: ON (horde under way)" end
    local now, tod = clock()
    if type(d.nextStart) ~= "number" and now then
        local days = schedule(d, dayStartOf(now, tod))
        say("horde nights on: first horde on " .. nextText(d) .. " (in " .. days .. " days)")
    end
    if type(d.nextStart) ~= "number" then return "Horde nights: ON" end
    local inDays = now and floor((d.nextStart - CFG.START_HOUR - dayStartOf(now, tod)) / 24 + 0.5) or nil
    local tail = ""
    if inDays and inDays <= 0 then tail = ", tonight"
    elseif inDays == 1 then tail = ", tomorrow"
    elseif inDays then tail = ", in " .. inDays .. " days" end
    return "Horde nights: ON (next: day " .. M.dayNumber(d.nextStart) .. tail .. ")"
end

function M.toggle(player)
    local on = M.setEnabled(not M.isEnabled())
    pcall(function()
        local col = on and HaloTextHelper.getColorGreen() or HaloTextHelper.getColorRed()
        HaloTextHelper.addTextWithArrow(player or getSpecificPlayer(0), M.menuLabel(), "[br/]", false, col)
    end)
    return on
end

function M.canTonight()
    if mpClient() then return false end
    local d = store()
    return d ~= nil and d.enabled ~= false and type(d.active) ~= "table"
end

-- "Horde night: tonight": the next horde at 16:00 today; past 16:00 it sets off at once, still arriving about 23:00
-- (within LATE_WALK hours when it is later than 21:00). Returns "16:00", "now" or false.
function M.tonight(player)
    if not M.canTonight() then return false end
    local result = false
    local ok, err = pcall(function()
        local d = store()
        local now, tod = clock()
        if not (d and now) then return end
        local day = dayStartOf(now, tod)
        if now < day + CFG.START_HOUR - EPS then
            d.nextStart = day + CFG.START_HOUR
            say("tonight: the next horde sets off at " .. hhmm(CFG.START_HOUR) .. " today (day " .. M.dayNumber(d.nextStart) .. ")")
            pcall(function()
                HaloTextHelper.addTextWithArrow(player or getSpecificPlayer(0), "Horde night: tonight. It sets off at "
                    .. hhmm(CFG.START_HOUR) .. ".", "[br/]", false, HaloTextHelper.getColorRed())
            end)
            result = "16:00"
            return
        end
        d.nextStart = now
        if setOff(d, now, day) then
            runActive(d, now)
            result = "now"
        end
    end)
    if not ok then failOnce("tonight", err) end
    return result
end

pcall(function()
    if Events and Events.EveryTenMinutes then Events.EveryTenMinutes.Add(M.tick) end
end)

print("[EmpireQoL] Horde nights loaded: every 4-6 days real zombies are drawn to the base by sound (no spawning),"
    .. " every 10 game minutes in single player")
