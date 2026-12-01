-- EmpireZones_Paint: "Set the base here" on a compound whose yard is open to the street (29 Nov 2026, King's
-- Riverside compound: three buildings, broken windows, the street side unfenced). SRC = EmpireZones_Paint.lua,
-- SRC2 = EmpireZones_Core.lua.
local handlers = {}
Events = setmetatable({}, {__index=function(t,name) local e={Add=function(f) handlers[name]=handlers[name] or {}; table.insert(handlers[name],f) end}; rawset(t,name,e); return e end})
local md = {}
ModData = {getOrCreate=function(k) md[k]=md[k] or {}; return md[k] end}
local halos = {}
HaloTextHelper = { addTextWithArrow=function(_, text) halos[#halos+1] = text end, getColorGreen=function() return {} end }
local printed = {}
local realPrint = print
print = function(s) printed[#printed+1] = tostring(s) end

-- ---- a fake world -----------------------------------------------------------------------------
-- Ground floor everywhere from -60 to 99 (much bigger than the 6000-tile fill cap, so a leak is a leak).
-- Building A: x 10..14, y 10..14, floors z 0 and 1. A closed door at its south wall (12,14)->(12,15) and a
-- SMASHED window on its west wall (10,12)->(9,12): a window, but not isBlockedTo. Building B: x 20..24,
-- y 20..24, z 0 and 1, closed door only. Yard fence: the square x 5..30, y 5..30. Scenario switches below.
local scen = {}
local BA, BB = { id = 1 }, { id = 2 }
function BA:getID() return self.id end
function BB:getID() return self.id end
local function bldAt(x, y)
    if x >= 10 and x <= 14 and y >= 10 and y <= 14 then return BA end
    if x >= 20 and x <= 24 and y >= 20 and y <= 24 then return BB end
    return nil
end
local function inYard(x, y) return x >= 5 and x <= 30 and y >= 5 and y <= 30 end
local function edge(a, b) return a.x .. "," .. a.y .. ">" .. b.x .. "," .. b.y end
local doors = { ["12,14>12,15"] = "closed", ["12,15>12,14"] = "closed", ["22,24>22,25"] = "closed", ["22,25>22,24"] = "closed" }
local windows = { ["10,12>9,12"] = "smashed", ["9,12>10,12"] = "smashed" }
local squares = {}
local function square(x, y, z)
    if x < -60 or x > 99 or y < -60 or y > 99 then return nil end
    if z ~= 0 and not (z == 1 and bldAt(x, y)) then return nil end
    local k = x .. "," .. y .. "," .. z
    local s = squares[k]
    if s then return s end
    s = { x = x, y = y, z = z }
    function s:getX() return self.x end
    function s:getY() return self.y end
    function s:getZ() return self.z end
    function s:getBuilding() return bldAt(self.x, self.y) end
    function s:getFloor() return { setHighlighted = function() end } end
    function s:isDoorTo(n) local e = edge(self, n); return doors[e] ~= nil or (scen.gate and scen.gate[e] == true) end
    function s:isWindowTo(n) return windows[edge(self, n)] ~= nil end
    function s:isBlockedTo(n)
        local e = edge(self, n)
        if doors[e] == "closed" then return true end
        if windows[e] then return false end              -- smashed: you can climb through
        if scen.gate and scen.gate[e] then return false end -- an open gate
        local b1, b2 = bldAt(self.x, self.y), bldAt(n.x, n.y)
        if b1 ~= b2 then return true end                -- building walls
        local y1, y2 = inYard(self.x, self.y), inYard(n.x, n.y)
        if y1 ~= y2 then
            if scen.noFence then return false end
            if scen.openSouth and math.max(self.y, n.y) == 31 then return false end
            return true
        end
        return false
    end
    squares[k] = s
    return s
end
getCell = function() return { getGridSquare = function(_, x, y, z) return square(x, y, z) end } end
local player = { at = nil }
function player:getCurrentSquare() return self.at end
getSpecificPlayer = function() return player end
ISContextMenu = { getNew = function() return {} end }

assert(load(SRC2, "core"))()
assert(load(SRC, "paint"))()
local EZ = EmpireZones
local n, fails = 0, 0
local function expect(name, c) n=n+1; if c then realPrint("PASS "..name) else fails=fails+1; realPrint("FAIL "..name) end end
local function reset(s) scen = s or {}; halos = {}; printed = {}
    for id, z in pairs(EZ.all()) do EZ.delete(z.id or id) end end
local function base() for _, z in pairs(EZ.all()) do if z.type == "base" then return z end end end
local function count() local z = base(); return z and EZ.tileCount(z) or 0 end
local function has(x, y, z) local zz = base(); return zz ~= nil and zz.tiles[EZ.key(x, y, z)] ~= nil end
local function stand(x, y, z) player.at = square(x, y, z or 0) end

-- 1. a closed yard: the fill passes doors and windows, so yard + both buildings + their upper floors
reset({})
stand(12, 12)
EmpireZonesPaint.autoDetect(0)
expect("closed yard: whole compound painted (676 yard tiles + 50 upstairs)", count() == 676 + 50)
expect("closed yard: the yard and building B's upper floor are in", has(6, 29, 0) and has(22, 22, 1))
expect("closed yard: the message gives the size", halos[#halos]:find("Auto-detected", 1, true) and halos[#halos]:find("26 x 26", 1, true))

-- 2. King's case: the yard is open to the street and A has a smashed window. Inside A -> all of A, every floor
reset({ openSouth = true })
stand(12, 12)
EmpireZonesPaint.autoDetect(0)
expect("open yard, inside A: A is painted on both floors (50 tiles)", count() == 50 and has(10, 10, 0) and has(14, 14, 1))
expect("open yard, inside A: no yard or street tiles", not has(12, 16, 0) and not has(12, 40, 0))
expect("open yard, inside A: says it added the building and to do the others", halos[#halos]:find("whole building", 1, true)
    and halos[#halos]:find("each other building", 1, true))
-- then the second building joins the same base
stand(22, 22, 1)
EmpireZonesPaint.autoDetect(0)
expect("second building joins the same base (100 tiles)", count() == 100 and has(20, 20, 0) and has(10, 10, 1))
local nb = 0; for _, z in pairs(EZ.all()) do if z.type == "base" then nb = nb + 1 end end
expect("still one base zone", nb == 1)
expect("size covers both buildings (15 x 15)", halos[#halos]:find("15 x 15", 1, true))
local logged = false; for _, l in ipairs(printed) do if l:find("[EmpireZones] base footprint 10,10 to 24,24", 1, true) then logged = true end end
expect("the footprint is written to console.txt", logged)

-- 3. in the yard (not in a building), fence complete but a gate stands open: strict mode treats it as a wall
reset({ gate = { ["17,30>17,31"] = true, ["17,31>17,30"] = true } })
stand(7, 7)
EmpireZonesPaint.autoDetect(0)
expect("open gate, in the yard: strict fill paints the yard only (676 - 50 building tiles)", count() == 626)
expect("open gate: says strict", halos[#halos]:find("strict", 1, true))

-- 4. nothing fenced and not in a building: nothing painted, and it says to stand in a building
reset({ noFence = true })
stand(40, 40)
EmpireZonesPaint.autoDetect(0)
expect("open world: nothing painted", count() == 0)
expect("open world: tells you to stand inside a building", halos[#halos]:find("Stand inside a building", 1, true))

-- 5. "Add rectangle to base" (1 Dec 2026): two right-clicks through the real menu
local syncs = 0
EmpireBases = { syncKSToOurBase = function() syncs = syncs + 1 end }
local function menuAt(x, y, z)
    local sub = { opts = {} }
    function sub:addOption(name, target, fn) self.opts[#self.opts + 1] = { name = name, fn = fn }; return {} end
    ISContextMenu = { getNew = function() return sub end }
    local ctx = { addOption = function() return {} end, addSubMenu = function() end }
    for _, f in ipairs(handlers.OnFillWorldObjectContextMenu) do
        f(0, ctx, { { getSquare = function() return square(x, y, z or 0) end } }, false)
    end
    return sub
end
local function opt(sub, name)
    for _, o in ipairs(sub.opts) do if o.name:find(name, 1, true) then return o end end
end
local function click(x, y, z, name) local o = opt(menuAt(x, y, z), name); if o then o.fn() end; return o ~= nil end
reset({ noFence = true })
local m0 = menuAt(40, 40)
expect("rect: menu offers corner 1, not FINISH, before a click", opt(m0, "Add rectangle to base: corner 1 here") ~= nil
    and opt(m0, "Add rectangle to base: FINISH here") == nil)
click(40, 40, 0, "Add rectangle to base: corner 1 here")
local m1 = menuAt(49, 44)
expect("rect: after corner 1 the menu offers FINISH and cancel, not corner 1", opt(m1, "Add rectangle to base: FINISH here") ~= nil
    and opt(m1, "Add rectangle: cancel") ~= nil and opt(m1, "Add rectangle to base: corner 1 here") == nil)
opt(m1, "Add rectangle to base: FINISH here").fn()
expect("rect: 10 x 5 open plot painted (50 tiles, ground only)", count() == 50 and has(40, 40, 0) and has(49, 44, 0)
    and not has(50, 44, 0) and not has(40, 45, 0))
expect("rect: says the size and new tiles", halos[#halos]:find("Added 10x5 to the base (50 new tiles, 50 total)", 1, true) ~= nil)
local logged2 = false; for _, l in ipairs(printed) do if l:find("[EmpireZones] rectangle 40,40 to 49,44 z0 added", 1, true) then logged2 = true end end
expect("rect: written to console.txt", logged2)
expect("rect: base registry told", syncs == 1)
-- corners clicked the other way round, overlapping the first: only new tiles count
click(52, 46, 0, "Add rectangle to base: corner 1 here")
click(45, 42, 0, "Add rectangle to base: FINISH here")
expect("rect: reversed corners + overlap: 8x5 = 40 tiles, 15 already in, 25 new (75 total)", count() == 75
    and halos[#halos]:find("Added 8x5 to the base (25 new tiles, 75 total)", 1, true) ~= nil)
-- too big: refused, nothing added
click(0, 0, 0, "Add rectangle to base: corner 1 here")
click(60, 10, 0, "Add rectangle to base: FINISH here")
expect("rect: 61 wide is refused and nothing is added", count() == 75 and halos[#halos]:find("Too big: 61x11", 1, true) ~= nil)
expect("rect: after a refusal the menu starts again at corner 1", opt(menuAt(1, 1), "Add rectangle to base: corner 1 here") ~= nil)
-- exactly 60 a side is allowed
click(-50, -50, 0, "Add rectangle to base: corner 1 here")
click(9, -50, 0, "Add rectangle to base: FINISH here")
expect("rect: 60 wide is allowed (60 tiles)", count() == 135)
-- corners on two floors: cancelled
click(10, 10, 0, "Add rectangle to base: corner 1 here")
click(12, 12, 1, "Add rectangle to base: FINISH here")
expect("rect: corners on two floors are refused", count() == 135 and halos[#halos]:find("same floor", 1, true) ~= nil)
-- cancel
click(70, 70, 0, "Add rectangle to base: corner 1 here")
click(75, 75, 0, "Add rectangle: cancel")
expect("rect: cancel clears corner 1", opt(menuAt(1, 1), "Add rectangle to base: corner 1 here") ~= nil and count() == 135)

realPrint(n .. " checks, " .. fails .. " failed")
if fails > 0 then error("zonepaint: " .. fails .. " failed") end
