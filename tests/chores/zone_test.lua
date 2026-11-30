local handlers = {}
Events = setmetatable({}, {__index=function(t,name) local e={Add=function(f) handlers[name]=handlers[name] or {}; table.insert(handlers[name],f) end}; rawset(t,name,e); return e end})
local md = {}
ModData = {getOrCreate=function(k) md[k]=md[k] or {}; return md[k] end}
getSpecificPlayer = function() return nil end
local f = assert(load(SRC, "core")); f()
local g = assert(load(SRC2, "registry")); g()
local EZ, EB = EmpireZones, EmpireBases
EZ.setYard(0)   -- the checks up to THE YARD below are the painted tiles alone
local n, fails = 0, 0
local function expect(name, c) n=n+1; if c then print("PASS "..name) else fails=fails+1; print("FAIL "..name) end end
-- count tile walks via parseKey wrapper
local walks = 0
local origParse = EZ.parseKey
EZ.parseKey = function(k) walks = walks + 1; return origParse(k) end
expect("no zone -> nil", EB.getEmpireZoneBase() == nil)
local id = EZ.newZone("Base", "base")
for x=0,29 do for y=0,29 do EZ.addTile(id, 100+x, 200+y, 0) end end
local b = EB.getEmpireZoneBase()
expect("bounds computed", b and b.x1==100 and b.x2==129 and b.y1==200 and b.y2==229 and b.zmin==0)
local w1 = walks
expect("first read walked tiles", w1 == 900)
for i=1,50 do EB.getEmpireZoneBase() end
expect("50 more reads walked ZERO tiles (cached)", walks == w1)
b.name = "Main"; local b2 = EB.getEmpireZoneBase()
expect("caller annotation does not leak into cache", b2.name == nil)
EZ.addTile(id, 150, 200, 0)
local b3 = EB.getEmpireZoneBase()
expect("addTile invalidates cache", b3.x2 == 150 and walks > w1)
EZ.removeTile(id, 150, 200, 0)
expect("removeTile invalidates", EB.getEmpireZoneBase().x2 == 129)
EZ.delete(id)
expect("delete invalidates -> nil", EB.getEmpireZoneBase() == nil)
local id2 = EZ.newZone("B2", "base"); EZ.addTile(id2, 5, 5, 1); EZ.addTile(id2, 9, 9, 1)
expect("newZone invalidates", EB.getEmpireZoneBase() ~= nil)
-- vehicleNearBase (the dock check, asked every beat while parked): walks tiles only near the base, once per spot
local id3 = EZ.newZone("Dock", "base"); for x=0,19 do for y=0,19 do EZ.addTile(id3, 1000+x, 1000+y, 0) end end
local function veh(x, y) return {getX=function() return x end, getY=function() return y end} end
EB.getEmpireZoneBase()   -- bounds cached
local w0 = walks
expect("dock: a truck beside the base is near", EB.vehicleNearBase(veh(1025, 1010), 8) == true)
local w1b = walks
for i=1,20 do EB.vehicleNearBase(veh(1025.4, 1010.2), 8) end
expect("dock: the same spot again walks ZERO tiles", walks == w1b)
expect("dock: a truck across town is not near, without a tile walk", EB.vehicleNearBase(veh(3000, 3000), 8) == false and walks == w1b)
expect("dock: just outside the reach is not near", EB.vehicleNearBase(veh(1028, 1010), 8) == false)
EZ.removeTile(id3, 1019, 1010, 0)
expect("dock: a zone edit is seen (memo dropped)", EB.vehicleNearBase(veh(1025, 1010), 8) == true and walks > w1b)
-- THE YARD (30 Nov 2026): the base reaches N tiles out on the ground floor (EZ.yard, default 6)
EZ.delete(id2); EZ.delete(id3)
EZ.store().yard = nil
expect("yard: unset means 6 tiles", EZ.yard() == 6)
local yz = EZ.newZone("Yard", "base")
for x=0,9 do for y=0,9 do EZ.addTile(yz, 500+x, 500+y, 0) end end
for x=0,3 do for y=0,3 do EZ.addTile(yz, 502+x, 502+y, -1) end end   -- a basement under it: no ring of its own
local zb = EB.getEmpireZoneBase()
expect("yard 6: the box every reader uses grows 6 each side", zb and zb.x1 == 494 and zb.x2 == 515 and zb.y1 == 494 and zb.y2 == 515
  and zb.yard == 6)
expect("yard 6: the painted box and floors are kept", zb.px1 == 500 and zb.px2 == 509 and zb.py1 == 500 and zb.py2 == 509
  and zb.zmin == -1 and zb.zmax == 0)
expect("inYard: 6 out is in, 7 is not, corners filled", EZ.inYard(494, 500) and not EZ.inYard(493, 500)
  and EZ.inYard(515, 515) and not EZ.inYard(516, 515) and EZ.inYard(505.5, 505.5, 0))
expect("inYard: ground floor only", EZ.inYard(495, 500, 0) and not EZ.inYard(495, 500, 1) and not EZ.inYard(495, 500, -1))
local ya = EZ.yardArea()
expect("yardArea: 22 x 22 with the painted 100 inside", ya and ya.n == 6 and ya.tiles == 484 and ya.yard == 384)
local wy = walks
for i=1,30 do EZ.yardArea(); EZ.inYard(500, 500); EB.getEmpireZoneBase() end
expect("yard: worked out once per change (30 more reads walk ZERO tiles)", walks == wy)
local fz = EZ.newZone("Veg", "farm")
for x=508,514 do for y=500,503 do EZ.addTile(fz, x, y, 0) end end   -- a farm over 8 painted tiles and 20 yard tiles
expect("yard: a zone change is seen; never over an Empire farm", not EZ.inYard(512, 501) and walks > wy and not EZ.inYard(508, 501) and EZ.inYard(507, 501)
  and EZ.inYard(515, 501) and EZ.inYard(512, 504))
ya = EZ.yardArea()
expect("yardArea: farm tiles taken off", ya.tiles == 484 - 28 and ya.yard == 456 - 92)
EZ.setYard(6)
expect("cycle: 6 -> 10 -> 3 -> off -> 6", EZ.nextYard() == 10 and EZ.nextYard() == 3 and EZ.nextYard() == 0 and EZ.nextYard() == 6)
EZ.setYard(0)
zb = EB.getEmpireZoneBase()
expect("yard off: the box is the painted tiles, no ring", zb.x1 == 500 and zb.x2 == 509 and zb.yard == 0
  and EZ.yardArea() == nil and not EZ.inYard(505, 505))
EZ.setYard(10)
expect("dock: a truck parked in a 10-tile yard docks, one tile further does not",
  EB.vehicleNearBase(veh(519, 505), 8) == true and EB.vehicleNearBase(veh(520, 505), 8) == false)
EZ.setYard(0)
expect("dock: yard off, the same truck is too far", EB.vehicleNearBase(veh(519, 505), 8) == false)
-- game start clears cache
for _,h in ipairs(handlers.OnGameStart or {}) do h() end
expect("OnGameStart handler registered and safe", #(handlers.OnGameStart or {}) >= 1)
print(n.." checks, "..fails.." failed"); if fails>0 then error("failures") end
