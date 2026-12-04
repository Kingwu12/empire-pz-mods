-- Mock test for 80_CrewPlanner.lua (1 Dec 2026): "Best jobs" plans every crew member's job bottom-up, shows a
-- preview and applies it through 63's doors.
-- King: "auto sort each NPC with job that best efficient the supply chain... from giving NPC bottom work first like the
-- farmer... and if the job requires me to do things like define areas or build things it will show and let me know".
-- NPC Crew is a stand-in with the signatures of the installed mod (3.14.93.1), as in crewjobs_test: Squad.Collect,
-- AtBase, HoldsPost/ResolvedProgram, MayCommand, Schedule.IsOn, Routine.MidJob, the base-job orders, Production
-- (GetStationType, StationAtSpot, AssignStationAt, EnsureCrate, Plan, SetPlanTarget, SetAuto, BenchOwner, ReleaseBench,
-- SwitchTrade), Skills.LevelRO (read only, :800). The real 63 (assignOne, OPEN, pickBench), 76 (books stubbed: food
-- days) and 78 (the window kit) are loaded; 75 (EmpireCrewWork) is a stand-in: isOn, pipelinesOn, trade levels,
-- wellbeing, chainStatus, wanted, CHAINS, STATION, WANT.
-- King, 2 Dec 2026: "i can't just one click assign all to best positions right? most needed things... like right now we
-- have two on foresting... no need". So: Assign all sorts everyone from the most needed job down, a job given by hand
-- no longer locks (only a pin, a click on the name, does), and a second worker on a job needs a reason.
-- Checks: bottom-up order (food before ammo when food is short; the ammo chain's bottleneck gets the next worker),
-- skill fit (and the profession), a levelled member kept, a job given by hand still sorted by Assign all (the Crew
-- economy window and NPC Crew's own windows) while a pin keeps them, no second one on a job without a need (King's two
-- foresters; food short, logs short), the to-do lines (farm field, forest area, furnace, ...), apply through assignOne
-- (one halo, trade leavers first, the bench handed over), the morning re-plan (one move a day at most, never a pinned
-- or hand-given member), away, unwell and asleep members marked and applied later, following and guard never moved,
-- Stay treated as idle (only a pin locks a placement), the preview laid out without overlaps at several sizes and text sizes (2x font too), no she/her in what a
-- player reads, and a mutation of each key rule caught. Also (2 Dec 2026) one food-days figure: the real 76 and 78
-- reloaded at the end, and the Economy tab's header, its Food lasts tile, the Hands off food line and the plan's "Food
-- lasts N days" all read 76's foodDays from one state.
-- Run: NODE_PATH=$HOME/node_modules node tests/chores/runner.js EmpireQoL/42/media/lua/client/80_CrewPlanner.lua \
--        tests/chores/crewplanner_test.lua EmpireQoL/42/media/lua/client/63_CrewAutoJobs.lua \
--        EmpireQoL/42/media/lua/client/76_CrewEconomy.lua EmpireQoL/42/media/lua/client/78_CrewEconomyUI.lua [PLANNER_DUMP]
-- With PLANNER_DUMP the preview scenes' draw lists are printed (@@SCENE / @@P / @@R / @@T / @@W) for
-- tools/dev/crewui_preview.py --planner.

local DUMP = (SRC5 == "PLANNER_DUMP")
local realprint = print
local lines = {}
function print(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end; lines[#lines + 1] = table.concat(t, " ") end
local function logHas(s) for _, l in ipairs(lines) do if l:find(s, 1, true) then return l end end return nil end
local function logCount(s) local c = 0; for _, l in ipairs(lines) do if l:find(s, 1, true) then c = c + 1 end end return c end
local n, fails = 0, 0
local MUTE = false
local function expect(name, c, detail)
  n = n + 1
  if c then if not DUMP then realprint("PASS " .. name) end
  else fails = fails + 1; realprint("FAIL " .. name .. (detail ~= nil and (" -- " .. tostring(detail)) or "")) end
end
-- a check inside a scenario: counted in the main run, silent when a mutation probe runs the scenario
local function chk(name, c, detail)
  c = c and true or false
  if not MUTE then expect(name, c, detail) end
  return c
end

-- ---- engine stand-ins ----
local mp = false
function isClient() return mp end
local PLAYER = {getPlayerNum = function() return 0 end, getPrimaryHandItem = function() return nil end,
  getSecondaryHandItem = function() return nil end}
function getSpecificPlayer() return PLAYER end
function getPlayerHotbar() return {attachedItems = {}} end
local NOW = 100000
function getTimestampMs() return NOW end
local GAMEH = 24 * 40 + 8   -- day 41, 08:00
function getGameTime() return {getWorldAgeHours = function() return GAMEH end, getTimeOfDay = function() return GAMEH % 24 end} end
local SCREEN = {w = 1280, h = 800}
function getPlayerScreenWidth() return SCREEN.w end
function getPlayerScreenHeight() return SCREEN.h end
function getPlayerScreenLeft() return 0 end
function getPlayerScreenTop() return 0 end
local md = {}
ModData = {getOrCreate = function(k) md[k] = md[k] or {}; return md[k] end}
local hourAdds = 0
Events = setmetatable({}, {__index = function(t, k)
  local ev = {Add = function() if k == "EveryHours" then hourAdds = hourAdds + 1 end end}
  rawset(t, k, ev); return ev end})
function getScriptManager() return {FindItem = function() return nil end} end
EmpireBaseCache = {get = function() return {byType = {}} end, peek = function() return {byType = {}} end}
local halos = {}
HaloTextHelper = {addTextWithArrow = function(_, m, _, _, col) halos[#halos + 1] = {msg = m, col = col} end,
  getColorRed = function() return "red" end, getColorGreen = function() return "green" end}
function instanceof(o, cls) return type(o) == "table" and o.cls == cls end

UIFont = {Small = "Small", Medium = "Medium", Large = "Large"}
local CW = {Small = 7, Medium = 9, Large = 12}
local FH = {Small = 13, Medium = 17, Large = 23}
local SCALE = 1   -- 2: the game's font size option at 2x (every glyph twice as wide and tall)
local function cwOf(f) return (CW[f] or 7) * SCALE end
local function fhOf(f) return (FH[f] or 13) * SCALE end
function getTextManager()
  return {MeasureStringX = function(_, f, s) return #tostring(s) * cwOf(f) end, getFontHeight = function(_, f) return fhOf(f) end}
end

-- ---- mock widgets: every draw call recorded with its absolute rect (as crewui_test) ----
local drawn = {}
local HOVER, MX, MY = nil, 0, 0
local Base = {}
Base.__index = Base
function Base:derive(name) local c = setmetatable({}, {__index = self}); c.__index = c; c.Type = name; return c end
function Base.new(cls, x, y, w, h) return setmetatable({x = x, y = y, width = w, height = h, children = {}, visible = true}, cls) end
function Base:initialise() end
function Base:createChildren() end
function Base:instantiate() if not self.made then self.made = true; self:createChildren() end end
function Base:addChild(c) self.children[#self.children + 1] = c; c.parent = self; c:instantiate() end
function Base:setVisible(v) self.visible = v end
function Base:setX(v) self.x = v end
function Base:setY(v) self.y = v end
function Base:setWidth(v) self.width = v end
function Base:setHeight(v) self.height = v end
function Base:getWidth() return self.width end
function Base:addToUIManager() self:instantiate() end
function Base:removeFromUIManager() end
function Base:bringToTop() end
function Base:absX() return self.x + (self.parent and self.parent:absX() or 0) end
function Base:absY() return self.y + (self.parent and self.parent:absY() or 0) end
function Base:prerender() end
function Base:render() end
function Base:update() end
function Base:isMouseOver() return HOVER == self end
function Base:getMouseX() return MX end
function Base:getMouseY() return MY end
function Base:drawText(s, x, y, r, g, b, a, font)
  s = tostring(s)
  drawn[#drawn + 1] = {k = "text", s = s, x = self:absX() + x, y = self:absY() + y, w = #s * cwOf(font), h = fhOf(font),
                       el = self, font = font, scale = SCALE, col = {r, g, b, a}}
end
function Base:drawRect(x, y, w, h, a, r, g, b)
  drawn[#drawn + 1] = {k = "rect", x = self:absX() + x, y = self:absY() + y, w = w, h = h, el = self, col = {r, g, b, a}}
end
function Base:drawRectBorder(x, y, w, h, a, r, g, b)
  drawn[#drawn + 1] = {k = "border", x = self:absX() + x, y = self:absY() + y, w = w, h = h, el = self, col = {r, g, b, a}}
end
ISPanel = Base:derive("ISPanel")
ISCollapsableWindow = Base:derive("ISCollapsableWindow")
function ISCollapsableWindow:titleBarHeight() return 16 end
function ISCollapsableWindow:resizeWidgetHeight() return 8 end
function ISCollapsableWindow:setResizable(r) self.resizable = r end
ISButton = Base:derive("ISButton")
function ISButton.new(cls, x, y, w, h, title, target, onclick)
  local o = Base.new(cls, x, y, w, h); o.title, o.target, o.onclick, o.widget = title, target, onclick, "button"; return o
end
function ISButton:setTitle(t) self.title = t end
ISComboBox = Base:derive("ISComboBox")
function ISComboBox.new(cls, x, y, w, h) local o = Base.new(cls, x, y, w, h); o.options = {}; o.selected = 0; o.widget = "combo"; return o end
function ISComboBox:addOptionWithData(text, data, tip) self.options[#self.options + 1] = {text = text, data = data, tooltip = tip} end
function ISComboBox:clear() self.options = {}; self.selected = 0 end
ISTextEntryBox = Base:derive("ISTextEntryBox")
function ISTextEntryBox.new(cls, text, x, y, w, h) local o = Base.new(cls, x, y, w, h); o.text = text; o.widget = "entry"; return o end
function ISTextEntryBox:getText() return self.text end
function ISTextEntryBox:setText(t) self.text = t end
function ISTextEntryBox:setOnlyNumbers() end

local function renderTree(el)
  if el.visible == false then return end
  el:prerender()
  el:render()
  if el.widget then
    drawn[#drawn + 1] = {k = "widget", wt = el.widget, x = el:absX(), y = el:absY(), w = el.width, h = el.height, el = el, title = el.title}
    if el.widget == "button" then
      local f = el.font or "Small"
      local tw = #tostring(el.title) * cwOf(f)
      drawn[#drawn + 1] = {k = "text", s = tostring(el.title), x = el:absX() + (el.width - tw) / 2,
                           y = el:absY() + (el.height - fhOf(f)) / 2, w = tw, h = fhOf(f), el = el, font = f, scale = SCALE, own = true}
    end
  end
  for _, c in ipairs(el.children) do renderTree(c) end
end

-- ---- the world: squares and their objects ----
local function list(t) return {size = function() return #t end, get = function(_, i) return t[i + 1] end} end
local squares = {}
local function tk(x, y, z) return x .. "," .. y .. "," .. (z or 0) end
local function obj(o) o = o or {}
  function o:hasModData() return self.md ~= nil end
  function o:getModData() self.md = self.md or {}; return self.md end
  return o end
local function put(x, y, z, o) local k = tk(x, y, z); squares[k] = squares[k] or {}; table.insert(squares[k], o); return o end
function getCell() return {getGridSquare = function(_, x, y, z) local l = squares[tk(x, y, z)]
  if not l then return nil end return {getObjects = function() return list(l) end} end} end
local crates = {}
local function bench(x, y, st)
  put(x, y, 0, obj({md = {npcWorkstation = st, npcWorkstationTier = 1, npcWorkstationGroup = "g" .. x .. "_" .. y}}))
  crates[tk(x, y, 0)] = "bin:" .. x .. "," .. y .. ",0"
end

-- ---- crew bases ----
local sitesByKey = {}
local function site(x, y, o)
  local s = {x = x, y = y, z = 0, zone = {parts = {{x1 = x - 10, y1 = y - 10, x2 = x + 10, y2 = y + 10}}, z = 0, kind = "base"}}
  for k, v in pairs(o or {}) do s[k] = v end
  sitesByKey[tk(x, y, 0)] = s
  return s
end
local FIELDS = {fields = {{fid = "F1", no = 1}}, crops = {F1 = "carrots"}}
local function with(...) local o = {}
  for _, t in ipairs({...}) do for k, v in pairs(t) do o[k] = v end end
  return o end
local FISH = {fishZone = {kind = "fish"}}
local FOREST = {forest = {forest = {{fid = "T1"}}}}
local STORE = {storage = {intake = "bin:100,90,0"}, bins = {{key = "b1"}}}

-- ---- crew ----
local crew = {}
local function npc(name, o)
  o = o or {}
  local b = {fullname = name, npcUid = name, recruited = true, program = {name = o.prog or "NPCRelax"},
    skills = o.skills or {}, trade = o.trade, workstation = o.ws, schedule = o.sched and {enabled = true} or nil,
    occupationName = o.occ, downed = o.downed}
  local z = {brain = b, site = o.site, atBase = o.atBase ~= false}
  function z:getX() return 100 end function z:getY() return 100 end function z:getZ() return 0 end
  function z:getVehicle() return nil end
  crew[#crew + 1] = {brain = b, zombie = z, away = o.away == true}
  if o.prog == "NPCFarm" then b.farm = {v = 1, s = tk(o.site.x, o.site.y, 0)} end
  if o.prog == "NPCForest" then b.forester = {v = 1, s = tk(o.site.x, o.site.y, 0)} end
  if o.prog == "NPCFish" then b.fishSite = tk(o.site.x, o.site.y, 0) end
  return b, z
end
local function entryOf(name) for _, e in ipairs(crew) do if e.brain.fullname == name then return e end end end
local function setProg(z, name) z.brain.program = {name = name} end

-- ---- NPC Crew stand-in ----
local calls = {}
local function call(z, what) calls[#calls + 1] = z.brain.fullname .. ":" .. what end
local I = {
  SetOrder = function(z, prog) call(z, "SetOrder " .. prog); z.brain.schedule = nil; setProg(z, prog) end,
  OrderHaul = function(z) call(z, "OrderHaul"); z.brain.haulSiteKey = tk(z.site.x, z.site.y, 0); setProg(z, "NPCHaul"); return true end,
  OrderFarm = function(z, sk, fid, all) call(z, "OrderFarm"); z.brain.farm = {v = 1, s = sk, all = all == true, z = {}}; setProg(z, "NPCFarm"); return true, "ok" end,
  OrderLivestock = function(z, sk, zk, all) call(z, "OrderLivestock"); z.brain.livestock = {v = 1, s = sk}; setProg(z, "NPCLivestock"); return true, "ok" end,
  OrderFish = function(z, sk) call(z, "OrderFish"); z.brain.fishSite = sk; setProg(z, "NPCFish"); return true end,
  ForestAssign = function(z, sk, slot, fid) call(z, "ForestAssign " .. slot)
    z.brain.forester = z.brain.forester or {v = 1, s = sk, f = false, c = false}; z.brain.forester[slot] = fid; return true, "ok" end,
  WaterAssign = function(z, sk, lid) z.brain.wcarrier = {v = 1, s = sk, l = lid}; return true, "ok" end,
  OrderWater = function(z) setProg(z, "NPCWater"); return true end,
  HandoverBusy = function(z, b) return b.handover == true end,
  RoundNameFor = function(spec) return nil end,
}
local TRADE_ST = {Cook = "cooking", Medic = "chemistry", Mechanic = "mechanical", Electrician = "electronics",
  Scientist = "science", Farmer = "farming", Builder = "carpentry", Tailor = "tailoring", Reloader = "reloading",
  Blacksmith = "smithing", Hunter = "hunting"}
Bandit = {Expertise = {Cook = 1, Medic = 2, Mechanic = 3, Electrician = 4, Scientist = 5, Farmer = 6, Builder = 7, Tailor = 8,
  Reloader = 21, Blacksmith = 9, Hunter = 23}}
local function stationObjAt(p, st)
  for _, o in ipairs(squares[tk(p.x, p.y, p.z)] or {}) do
    if o.md and o.md.npcWorkstation == st then return o end
  end
  return nil
end
local Prod = {Recipes = {}}
for _, st in pairs(TRADE_ST) do Prod.Recipes[st] = {{name = st .. " goods", output = "Base.Out_" .. st, outCount = 1, minTier = 1}} end
function Prod.GetStationType(b) return TRADE_ST[b.trade or ""] end
function Prod.IsValidStationObject(o, st) return o.md ~= nil and o.md.npcWorkstation == st end
function Prod.StationAtSpot(b, st) if type(b.workstation) ~= "table" then return nil end return stationObjAt(b.workstation, st) end
function Prod.StationTier(b) return 1 end
function Prod.BeginPlaceSupplyCrate() end
function Prod.AssignStationAt(player, z, b, st, p)
  if not (player and b and p) then return false end
  call(z, "AssignStationAt " .. tk(p.x, p.y, p.z))
  b.workstation = {x = p.x, y = p.y, z = p.z}
  return true
end
function Prod.EnsureCrate(z, b) if type(b.prodCrate) == "string" then return b.prodCrate end
  local k = b.workstation and crates[tk(b.workstation.x, b.workstation.y, b.workstation.z)]; if k then b.prodCrate = k end; return k end
function Prod.Plan(b) if type(b.prodPlan) ~= "table" then b.prodPlan = {} end return b.prodPlan end
function Prod.SetPlanTarget(z, name, target) local plan = Prod.Plan(z.brain); plan[#plan + 1] = {name = name, target = target}; return true end
function Prod.SetAuto(z, on) local b = z.brain; call(z, "SetAuto")
  if #Prod.Plan(b) == 0 then return false, "Add a recipe with a target first." end
  Prod.EnsureCrate(z, b); if type(b.prodCrate) ~= "string" then return false, "Assign an ingredient crate first" end
  b.prodAuto = true; setProg(z, "NPCWork"); return true, "On it" end
function Prod.OutputMintable() return true end
local function sameWs(ws, x, y, zz) return type(ws) == "table" and ws.x == x and ws.y == y and (ws.z or 0) == (zz or 0) end
function Prod.BenchOwner(z, x, y, zz) for _, e in ipairs(crew) do
  if e.zombie ~= z and sameWs(e.brain.workstation, x, y, zz) then return e.brain.fullname end end return nil end
local released = {}
function Prod.ReleaseBench(x, y, zz, keepId)   -- NPC Crew 5857: everybody but keepId lets go
  released[#released + 1] = tk(x, y, zz) .. " keep " .. tostring(keepId)
  for _, e in ipairs(crew) do if e.brain.npcUid ~= keepId and sameWs(e.brain.workstation, x, y, zz) then
    e.brain.workstation = nil; e.brain.prodCrate = nil; e.brain.prodAuto = false end end
  return 1
end
Prod.SwitchTrade = function(z, id)   -- Production.lua:6855
  for nm, v in pairs(Bandit.Expertise) do if v == id then z.brain.trade = nm end end
  z.brain.workstation, z.brain.prodCrate, z.brain.prodPlan = nil, nil, nil
  return true
end
BanditUtils = {GetCharacterID = function(z) return z.brain.npcUid end}

local haulOn = true
local atBaseCalls, wellbeingCalls = 0, 0
BanditsNPC = {
  TRANSIENT_PROGRAMS = {NPCRoutine = true, NPCDowned = true},
  MayCommand = function(z) return z.brain.notMine ~= true end,
  AtBase = function(z) atBaseCalls = atBaseCalls + 1; return z.site, (z.site ~= nil and z.atBase) end,
  ResolvedProgram = function(b) return b.program and b.program.name end,
  HoldsPost = function(b) return false, BanditsNPC.ResolvedProgram(b) end,
  Base = {Zone = function(s) return s.zone end},
  Zones = {ZLevels = function() return {0} end, Contains = function(zone, x, y, z)
    for _, p in ipairs(zone.parts) do if x >= p.x1 and x < p.x2 + 1 and y >= p.y1 and y < p.y2 + 1 then return true end end
    return false end},
  BeaconRegistry = {KeyFor = function(x, y, z) return tk(x, y, z) end},
  Squad = {Collect = function(filter) local out = {}
    for _, e in ipairs(crew) do if not filter or filter(e.brain) then
      out[#out + 1] = {brain = e.brain, zombie = (not e.away) and e.zombie or nil, away = e.away, name = e.brain.fullname} end end
    return out end},
  Schedule = {IsOn = function(z) return z.brain.schedule ~= nil and z.brain.schedule.enabled == true end},
  Routine = {MidJob = function(b) return b.midJob == true end},
  Interact = I, Production = Prod,
  Skills = {Level = function(b, k) b.wrote = true; return b.skills[k] or 0 end,
            LevelRO = function(b, k) return b.skills[k] or 0 end},
  Persistence = {RecordSoon = function() end},
  Haul = {Enabled = function() return haulOn end},
  Storage = {Data = function(s) return s.storage or {} end, BinsFor = function(s) return s.bins or {} end},
  FarmerEnabled = function() return true end, KeeperEnabled = function() return true end,
  Farm = {Fields = function(s) return s.fields or {} end,
    Rule = function(sk, fid, key) local s = sitesByKey[sk]; return (key == "crop" and s and s.crops and s.crops[fid]) or false end},
  Livestock = {ZonesOfSite = function(s) return s.animals or {} end},
  Fishing = {ZoneOf = function(s) return s.fishZone end},
  ForestZones = {KIND_PLANT = "forest", KIND_CLEAR = "fclear", Known = function() return true end,
    ZonesOf = function(s, kind) return (s.forest or {})[kind] or {} end},
  WaterLists = {Known = function() return true end, Lists = function(s) return s.wlists or {} end},
}
BanditBrain = {Get = function(z) return z and z.brain end}

-- ---- 75 (crew work days) stand-in ----
local WS = {on = true, pipes = false, chains = {}, wanted = {}, members = {}, off = {}}
local STATION = {
  furnace = {word = "a furnace", label = "Furnace", what = "a furnace (a primitive one will do)", feeds = "Bullet heads"},
  forge = {word = "a Forge", label = "Forge", what = "a Forge (the primitive forge can't form casings)", feeds = "Casings and shotgun hulls"},
  kiln = {word = "a charcoal pit or kiln", label = "Charcoal kiln", what = "a charcoal pit, dome kiln or charcoal burner",
    feeds = "Charcoal -> gunpowder, bullet heads, casings"},
  electro = {word = "an Electrolysis Setup", label = "Electrolysis Setup", what = "an Electrolysis Setup with power",
    feeds = "Potassium chlorate -> primers"},
}
local CHEM = {"chemistry", "science"}
local CHAINS = {
  {key = "gunpowder", label = "Gunpowder", stages = {
    {key = "nitre", label = "Nitre", kind = "good", good = "nitre"},
    {key = "kiln", label = "Charcoal kiln", kind = "station", station = "kiln"},
    {key = "grains", label = "Gunpowder (grains)", kind = "work", good = "grains", sts = CHEM}}},
  {key = "ammo", label = "Ammunition", stages = {
    {key = "grains", label = "Gunpowder (grains)", kind = "good", good = "grains"},
    {key = "scrap", label = "Scrap metal", kind = "good", good = "scrap"},
    {key = "furnace", label = "Furnace", kind = "station", station = "furnace"},
    {key = "heads", label = "Bullet heads", kind = "work", group = "heads", sts = {"smithing"}},
    {key = "brass", label = "Brass", kind = "good", good = "brass"},
    {key = "rounds", label = "Rounds", kind = "work", sts = {"reloading"}}}},
  {key = "salvage", label = "Salvage", stages = {
    {key = "scrap", label = "Scrap metal", kind = "work", good = "scrap", sts = {"mechanical"}}}},
}
EmpireCrewWork = {
  isOn = function() return WS.on end,
  pipelinesOn = function() return WS.pipes end,
  today = function() return math.floor(GAMEH / 24) + 1, GAMEH % 24 end,
  state = function() return {members = WS.members} end,
  CFG = {SKILL_FIT = 3, SKILL_START = 1},
  FIT = {chemistry = {"doctor", "nurse"}, smithing = {"metalworker"}, reloading = {"soldier"}, mechanical = {"mechanic"}},
  wellbeing = function(b) wellbeingCalls = wellbeingCalls + 1; return 1, "", WS.off[b.npcUid], {}, false end,
  chainStatus = function() if not WS.pipes then return nil end return WS.chains end,
  wanted = function(_, chains) WS.wantedChains = chains; return WS.wanted end,
  CHAINS = CHAINS, STATION = STATION,
  WANT = {{label = "Cookware"}, {label = "Brass"}, {label = "Paper"}},
}
-- one chain status: stages from CHAINS with what the scene says (bottleneck, shorts, stock)
local function chainsWith(o)
  local out = {}
  for _, ch in ipairs(CHAINS) do
    local c = {key = ch.key, label = ch.label, stages = {}, bottleneck = (o[ch.key] or {}).bottleneck}
    for _, s in ipairs(ch.stages) do
      c.stages[#c.stages + 1] = {key = s.key, label = s.label, kind = s.kind, short = ((o[ch.key] or {}).short or {})[s.key]}
    end
    out[#out + 1] = c
  end
  return out
end

-- ---- load: 63, 76, 78, then 80 ----
assert(load(SRC2, "63_CrewAutoJobs"))()
assert(load(SRC3, "76_CrewEconomy"))()
assert(load(SRC4, "78_CrewEconomyUI"))()
local J, E = EmpireCrewJobs, EmpireCrewEconomy
local UI = E.UI
local FOOD = {}
E.economy = function() return {food = FOOD} end
-- every door call recorded; the real 63 does the work
local realAssign = J.assignOne
local assigned = {}
J.assignOne = function(player, z, key) assigned[#assigned + 1] = z.brain.fullname .. ">" .. key; return realAssign(player, z, key) end
local origRun, origAssign = J.run, E.assign
local hoursBefore = hourAdds
assert(load(SRC, "80_CrewPlanner"))()
local PL = EmpireCrewPlanner
expect("loads: plan, apply, open, status; one game-hour hook", type(PL.plan) == "function" and type(PL.apply) == "function"
  and type(PL.open) == "function" and type(PL.status) == "function" and hourAdds - hoursBefore == 1)
expect("63 hands out its doors (M.OPEN, M.GIVE) and nothing else changed there",
  type(J.OPEN) == "table" and type(J.OPEN.farm) == "function" and type(J.GIVE) == "table"
  and SRC2:sub(-40):find("M.OPEN, M.GIVE = OPEN, GIVE", 1, true) ~= nil)
expect("re-plan every morning is on by default", PL.status().morning == true)

local function reset()
  crew, squares, sitesByKey, calls, crates, released, assigned = {}, {}, {}, {}, {}, {}, {}
  halos, lines = {}, {}
  md.EmpireCrewPlanner, md.EmpireCrewJobs = nil, nil
  WS.on, WS.pipes, WS.chains, WS.wanted, WS.members, WS.off, WS.wantedChains = true, false, {}, {}, {}, {}, nil
  FOOD = {}
  haulOn = false
  GAMEH = 24 * 40 + 8
  atBaseCalls, wellbeingCalls = 0, 0
  NOW = NOW + 100000
  EmpireCrewPlanner.forget()
end
local function row(p, name) for _, r in ipairs(p.rows) do if r.name == name then return r end end return {} end
local function job(p, name) return row(p, name).job end
local function countJob(p, key) local c = 0; for _, r in ipairs(p.rows) do if r.job == key then c = c + 1 end end return c end
local function todo(p, s) for i, t in ipairs(p.todo) do if t.text:find(s, 1, true) then return t, i end end return nil, 0 end
local function todos(p) local t = {}; for _, x in ipairs(p.todo) do t[#t + 1] = x.text end; return table.concat(t, " | ") end
local function prog(b) return b.program and b.program.name end
local function shortOf(p) return table.concat(p.short, ",") end
local function rowsText(p) local t = {}
  for _, r in ipairs(p.rows) do t[#t + 1] = r.name .. "=" .. tostring(r.job) .. "/" .. tostring(r.state) end
  return table.concat(t, " ") end

-- ===================== scenarios (each returns true when all its checks hold) =====================
local SC = {}

-- 1. bottom-up: food before ammo while food is short; a levelled reloader stays while food lasts
function SC.food()
  local ok = true
  reset()
  local S = site(100, 100, with(FIELDS, FOREST))
  bench(104, 100, "reloading")
  local ana = npc("Ana", {site = S, prog = "NPCWork", trade = "Reloader", ws = {x = 104, y = 100, z = 0}})
  WS.members.Ana = {sk = {reloading = {lv = 5}}}
  npc("Ben", {site = S})
  FOOD = {daysLeft = 1.5, stock = 9, avg = 6}
  local p = PL.plan(PLAYER)
  ok = chk("1 food short: the free member farms first", job(p, "Ben") == "farm", rowsText(p)) and ok
  ok = chk("1 food short: food takes the levelled reloader too (food before ammo)", job(p, "Ana") == "farm"
    and row(p, "Ana").changed == true and row(p, "Ana").why:find("food lasts under a day", 1, true) == nil
    and row(p, "Ana").why:find("food lasts 1 day", 1, true) ~= nil, rowsText(p) .. " / " .. tostring(row(p, "Ana").why)) and ok
  ok = chk("1 food short: the ammo job waits for crew", shortOf(p):find("Reloader", 1, true) ~= nil, shortOf(p)) and ok
  ok = chk("1 the head says how long food lasts", tostring(p.food.text):find("Food lasts 1 day (6 eaten a day, 9 in storage)", 1, true) ~= nil,
    p.food.text) and ok
  -- 2 Dec 2026, 84_CrewHunger: the days and meals by calories, the calories in storage named
  FOOD = {daysLeft = 1.5, stock = 9, avg = 4.5, stockKcal = 13200, needKcal = 8800}
  p = PL.plan(PLAYER)
  ok = chk("1 by calories: the head says the meals a day and the kcal in storage", p.food.days == 1.5 and p.food.kcal == 13200
    and tostring(p.food.text):find("Food lasts 1 day (4.5 meals a day, 13,200 kcal in storage)", 1, true) ~= nil, p.food.text) and ok
  FOOD = {daysLeft = 30, stock = 180, avg = 6}
  p = PL.plan(PLAYER)
  ok = chk("1 food plenty: the levelled reloader stays", job(p, "Ana") == "reloading" and row(p, "Ana").changed == false
    and tostring(row(p, "Ana").skill):find("Reloading 5", 1, true) == 1, rowsText(p) .. " / " .. tostring(row(p, "Ana").skill)) and ok
  ok = chk("1 food plenty: the free member takes the next rung (forester)", job(p, "Ben") == "forest", rowsText(p)) and ok
  ok = chk("1 planning reads skills only (Skills.LevelRO, never Level)", not ana.wrote) and ok
  return ok
end

-- 2. the ammo chain: makers bottom-up, the bottleneck's maker gets the next worker
function SC.bottleneck()
  local ok = true
  reset()
  local S = site(100, 100, with(FIELDS))
  bench(104, 100, "chemistry"); bench(106, 100, "chemistry"); bench(108, 100, "smithing"); bench(110, 100, "reloading")
  WS.pipes = true
  FOOD = {daysLeft = 30, stock = 300, avg = 10}
  for _, nm in ipairs({"Cy", "Di", "Ed", "Flo", "Gil"}) do npc(nm, {site = S}) end
  WS.members.Cy = {sk = {chemistry = {lv = 6}}}
  WS.chains = chainsWith({})
  local p = PL.plan(PLAYER)
  ok = chk("2 planner reuses its chain view when building wanted loot", WS.wantedChains == WS.chains) and ok
  ok = chk("2 no bottleneck: one medic, one smith, one reloader", countJob(p, "chemistry") == 1 and countJob(p, "smithing") == 1
    and countJob(p, "reloading") == 1, rowsText(p)) and ok
  ok = chk("2 the best medic is the one with 75's chemistry level", job(p, "Cy") == "chemistry", rowsText(p)) and ok
  WS.chains = chainsWith({ammo = {bottleneck = "grains"}})
  p = PL.plan(PLAYER)
  local second = nil
  for _, r in ipairs(p.rows) do if r.job == "chemistry" and r.name ~= "Cy" then second = r end end
  ok = chk("2 gunpowder grains low: the next worker is a second medic", countJob(p, "chemistry") == 2 and second ~= nil
    and tostring(second.why):find("the ammo chain waits on gunpowder (grains)", 1, true) ~= nil,
    rowsText(p) .. " / " .. tostring(second and second.why)) and ok
  WS.chains = chainsWith({ammo = {bottleneck = "grains"}, gunpowder = {short = {grains = "needs 2 nitre"}}})
  p = PL.plan(PLAYER)
  ok = chk("2 ... but not while the medics are short of nitre (another one would wait too)", countJob(p, "chemistry") == 1,
    rowsText(p)) and ok
  return ok
end

-- 3. skill fit, and the profession
function SC.fit()
  local ok = true
  reset()
  local S = site(100, 100, with(FIELDS, FISH))
  WS.on = false
  FOOD = {daysLeft = 5, stock = 50, avg = 10}
  npc("Eve", {site = S, skills = {farming = 1, fishing = 6}})
  npc("Dan", {site = S, skills = {farming = 7, fishing = 1}})
  local p = PL.plan(PLAYER)
  ok = chk("3 each food job goes to the one who fits it best", job(p, "Dan") == "farm" and job(p, "Eve") == "fish", rowsText(p)) and ok
  ok = chk("3 the reason is the food days, the skill beside it", row(p, "Dan").why == "food lasts 5 days"
    and row(p, "Dan").skill == "Farming 7", tostring(row(p, "Dan").why) .. " / " .. tostring(row(p, "Dan").skill)) and ok
  reset()
  S = site(100, 100, with(FIELDS))
  WS.on = false
  npc("Gus", {site = S, skills = {farming = 4}})
  npc("Fay", {site = S, trade = "Farmer", skills = {farming = 3}})
  p = PL.plan(PLAYER)
  ok = chk("3 a Farmer by trade comes first for the fields (3 + 2 over 4)", row(p, "Fay").tier == 2 and job(p, "Fay") == "farm"
    and tostring(row(p, "Fay").skill):find("Farming 3, Farmer by trade", 1, true) == 1, rowsText(p) .. " / " .. tostring(row(p, "Fay").skill)) and ok
  ok = chk("3 the other free member is named for the next rung (forest area not drawn yet: waits)", job(p, "Gus") == "forest"
    and row(p, "Gus").state == "waits" and todo(p, "Mark trees to clear for the base: Gus (Forester) starts") ~= nil,
    rowsText(p) .. " / " .. todos(p)) and ok
  -- someone on the wrong food job (fishing 1, farming 7) moves to the one they are good at when food needs only one
  reset()
  S = site(100, 100, with(FIELDS, FISH))
  WS.on = false
  npc("Hal", {site = S, prog = "NPCFish", skills = {farming = 7, fishing = 1}})
  p = PL.plan(PLAYER)
  ok = chk("3 a poor fisher who farms well becomes the farmer", job(p, "Hal") == "farm" and row(p, "Hal").changed == true, rowsText(p)) and ok
  return ok
end

-- 4. a member levelled in the job keeps it unless the gain is clear
function SC.keep()
  local ok = true
  reset()
  local S = site(100, 100, with(FIELDS, FOREST))
  WS.on = false
  local jack = npc("Jack", {site = S, prog = "NPCForest", skills = {strength = 5, farming = 2}})
  local p = PL.plan(PLAYER)
  ok = chk("4 levelled forester stays (Strength 5, farming 2)", job(p, "Jack") == "forest" and row(p, "Jack").changed == false
    and row(p, "Jack").skill == "Strength 5" and shortOf(p):find("Farmer", 1, true) ~= nil,
    rowsText(p) .. " / " .. tostring(row(p, "Jack").skill) .. " / " .. shortOf(p)) and ok
  jack.skills.strength = 2
  EmpireCrewPlanner.forget()
  p = PL.plan(PLAYER)
  ok = chk("4 not levelled: food comes first, the forester farms", job(p, "Jack") == "farm", rowsText(p)) and ok
  jack.skills.strength, jack.skills.farming = 5, 9
  p = PL.plan(PLAYER)
  ok = chk("4 levelled but a clear gain (farming 9 over strength 5): moves", job(p, "Jack") == "farm", rowsText(p)) and ok
  return ok
end

-- 5. a job given by hand no longer locks (King, 2 Dec 2026: one click sorts everyone): Assign all moves them to their
--    best job. Only a pin (a click on their name in the preview) keeps a member where they are.
function SC.hand()
  local ok = true
  reset()
  local S = site(100, 100, with(FIELDS, FISH))
  WS.on = false
  FOOD = {daysLeft = 5, stock = 50, avg = 10}
  local kim, kimZ = npc("Kim", {site = S, skills = {farming = 1, fishing = 8}})
  local lou = npc("Lou", {site = S, skills = {farming = 6, fishing = 1}})
  local p = PL.plan(PLAYER)
  ok = chk("5 the plan: Kim fishes, Lou farms", job(p, "Kim") == "fish" and job(p, "Lou") == "farm", rowsText(p)) and ok
  local okA = E.assign(PLAYER, "Kim", "farm")
  ok = chk("5 King gives Kim farming in the Crew economy window: seen as given by hand", okA == true and prog(kim) == "NPCFarm"
    and PL.status().hand == 1) and ok
  p = PL.plan(PLAYER)
  ok = chk("5 ... which no longer locks: the plan still moves Kim to the best job, marked as given by hand", job(p, "Kim") == "fish"
    and row(p, "Kim").changed == true and row(p, "Kim").state == "ok" and row(p, "Kim").hand == true, rowsText(p)) and ok
  assigned = {}
  PL.apply(PLAYER, p)
  ok = chk("5 Assign all moves them too (one click sorts everyone)", prog(kim) == "NPCFish" and prog(lou) == "NPCFarm"
    and PL.status().hand == 0, table.concat(assigned, ",")) and ok
  -- a pin: a click on the name keeps them where they are, through every Assign all
  E.assign(PLAYER, "Kim", "farm")
  PL.plan(PLAYER)
  PL.setPin("Kim", true, "farm")
  p = PL.plan(PLAYER)
  ok = chk("5 a pin keeps Kim farming: never planned elsewhere", job(p, "Kim") == "farm" and row(p, "Kim").changed == false
    and row(p, "Kim").state == "pinned" and PL.status().pins == 1, rowsText(p)) and ok
  assigned = {}
  PL.apply(PLAYER, p)
  local touched = false
  for _, a in ipairs(assigned) do if a:find("^Kim>") then touched = true end end
  ok = chk("5 Assign all never touches a pinned member", not touched and prog(kim) == "NPCFarm", table.concat(assigned, ",")) and ok
  PL.setPin("Kim", false)
  p = PL.plan(PLAYER)
  ok = chk("5 unpinned: planned again", row(p, "Kim").state ~= "pinned" and PL.status().pins == 0, rowsText(p)) and ok
  -- NPC Crew's own window: a job change neither 63 nor the planner made
  local mo, moZ = npc("Mo", {site = S, prog = "NPCFarm", skills = {fishing = 9}})
  PL.plan(PLAYER)
  setProg(moZ, "NPCFish"); mo.fishSite = tk(100, 100, 0)
  p = PL.plan(PLAYER)
  ok = chk("5 a job given in NPC Crew's own window is seen as given by hand (and still planned)", row(p, "Mo").hand == true
    and row(p, "Mo").state ~= "pinned" and logHas("Mo was given Fisher by hand") ~= nil, rowsText(p)) and ok
  setProg(moZ, "NPCRelax")
  p = PL.plan(PLAYER)
  ok = chk("5 back to relaxing: no longer given by hand", not row(p, "Mo").hand and md.EmpireCrewPlanner.hand.Mo == nil,
    rowsText(p)) and ok
  -- a pin goes when they go back to relaxing
  PL.setPin("Lou", true, "farm")
  setProg(entryOf("Lou").zombie, "NPCRelax")
  p = PL.plan(PLAYER)
  ok = chk("5 a pinned member back to relaxing is free again (the pin goes)", row(p, "Lou").state ~= "pinned"
    and md.EmpireCrewPlanner.pin.Lou == nil, rowsText(p)) and ok
  return ok
end

-- 14. no second one on a job without a need (King, 2 Dec 2026: "right now we have two on foresting... no need")
function SC.double()
  local ok = true
  reset()
  local S = site(100, 100, with(FIELDS, FISH, FOREST))
  WS.on = false
  FOOD = {daysLeft = 4, stock = 40, avg = 10}
  npc("Cy", {site = S, prog = "NPCFarm", skills = {farming = 6}})
  npc("Dee", {site = S, prog = "NPCFish", skills = {fishing = 6}})
  local ana = npc("Ana", {site = S, prog = "NPCForest", skills = {strength = 3}})
  npc("Bo", {site = S, prog = "NPCForest", skills = {strength = 5}})
  local p = PL.plan(PLAYER)
  ok = chk("14 two foresters, food for 4 days: the second forester goes to food, the row says why", countJob(p, "forest") == 1
    and job(p, "Bo") == "forest" and row(p, "Ana").changed == true and (job(p, "Ana") == "farm" or job(p, "Ana") == "fish")
    and row(p, "Ana").why == "second one: food lasts 4 days", rowsText(p) .. " / " .. tostring(row(p, "Ana").why)) and ok
  assigned = {}
  PL.apply(PLAYER, p)
  ok = chk("14 one click (Assign all) moves the second forester", #assigned == 1 and assigned[1]:find("^Ana>") ~= nil
    and prog(ana) ~= "NPCForest", table.concat(assigned, ",")) and ok
  -- food plenty and logs short (75: the build chain waits on logs): the second forester stays, and says why
  reset()
  S = site(100, 100, with(FIELDS, FISH, FOREST))
  bench(104, 100, "chemistry"); bench(106, 100, "smithing"); bench(108, 100, "reloading")
  WS.pipes = true
  FOOD = {daysLeft = 30, stock = 300, avg = 10}
  npc("Cy", {site = S, prog = "NPCFarm", skills = {farming = 6}})
  npc("Ana", {site = S, prog = "NPCForest", skills = {strength = 3}})
  npc("Bo", {site = S, prog = "NPCForest", skills = {strength = 5}})
  for _, nm in ipairs({"Gil", "Hap", "Ivy"}) do npc(nm, {site = S}) end
  local function build(short)
    return {{key = "build", label = "Building", bottleneck = short and "logs" or nil,
      stages = {{key = "logs", label = "Logs", kind = "good"}, {key = "planks", label = "Planks", kind = "work"}}}}
  end
  WS.chains = build(true)
  p = PL.plan(PLAYER)
  ok = chk("14 logs run short: a second forester, and the row says why", p.logsShort == true and countJob(p, "forest") == 2
    and row(p, "Ana").changed == false and row(p, "Ana").why == "second one: logs run short",
    rowsText(p) .. " / " .. tostring(row(p, "Ana").why)) and ok
  WS.chains = build(false)
  p = PL.plan(PLAYER)
  -- (2 Dec 2026, King: "fisher had so many people go into it... even with 50 days of food left") no longer "the second
  -- forester takes a job nobody has (fishing)": jobs stay put, and fishing is never the filler
  ok = chk("14 logs fine, food plenty: the second forester keeps her job, nobody is sent fishing, the row says why",
    p.logsShort == false and countJob(p, "forest") == 2 and countJob(p, "fish") == 0 and job(p, "Ana") == "forest"
    and row(p, "Ana").changed == false and row(p, "Ana").keeps == "keeps their job: food lasts 30 days",
    rowsText(p) .. " / " .. tostring(row(p, "Ana").keeps)) and ok
  ok = chk("14 the plan's top line counts crew by area", (function()
    local t = {}
    for _, c in ipairs(p.strip or {}) do t[c.word] = c.n end
    return t.Food == 1 and t.Logs == 2 and t.Benches == 3
  end)(), (function() local t = {}; for _, c in ipairs(p.strip or {}) do t[#t + 1] = c.word .. " " .. c.n end; return table.concat(t, ", ") end)()) and ok
  -- every needed job has someone and nothing else is ready: the second one stays, and says so
  reset()
  S = site(100, 100, with(FIELDS, FOREST))
  bench(104, 100, "reloading")
  FOOD = {daysLeft = 30, stock = 300, avg = 10}
  npc("Rex", {site = S, prog = "NPCWork", trade = "Reloader", ws = {x = 104, y = 100, z = 0}})
  npc("Cy", {site = S, prog = "NPCFarm", skills = {farming = 6}})
  npc("Ana", {site = S, prog = "NPCForest", skills = {strength = 3}})
  npc("Bo", {site = S, prog = "NPCForest", skills = {strength = 5}})
  p = PL.plan(PLAYER)
  ok = chk("14 nothing better left: the second forester stays and the row says so", job(p, "Ana") == "forest"
    and row(p, "Ana").changed == false and row(p, "Ana").keeps == "keeps their job: food lasts 30 days",
    rowsText(p) .. " / " .. tostring(row(p, "Ana").keeps)) and ok
  return ok
end

-- 15. jobs stay put (King, 2 Dec 2026: "fisher had so many people go into it... even with 50 days of food left"): with
-- food for FOOD_PLENTY days or more nobody is put on a food job, neither off another job nor from relaxing; food gets
-- more people only when it runs short, sized by the days
local FOOD_KEYS = { farm = true, fish = true, livestock = true, hunting = true, cooking = true }
local function countFood(p) local c = 0; for _, r in ipairs(p.rows) do if r.job and FOOD_KEYS[r.job] then c = c + 1 end end return c end
local function plentyCrew()
  reset()
  local S = site(100, 100, with(FIELDS, FISH, FOREST))
  WS.on = false
  npc("Cy", {site = S, prog = "NPCFarm", skills = {farming = 6}})
  npc("Dee", {site = S, prog = "NPCFish", skills = {fishing = 6}})
  npc("Bo", {site = S, prog = "NPCForest", skills = {strength = 5}})
  local ana = npc("Ana", {site = S, prog = "NPCForest", skills = {strength = 3, fishing = 8}})
  local mia = npc("Mia", {site = S, skills = {fishing = 9, farming = 9}})
  return ana, mia
end
function SC.plenty()
  local ok = true
  local ana, mia = plentyCrew()
  FOOD = {daysLeft = 41, stock = 410, avg = 10}
  local p = PL.plan(PLAYER)
  ok = chk("15 41 days of food: no more fishers or farmers (the one on each stays)", countJob(p, "fish") == 1
    and countJob(p, "farm") == 1 and job(p, "Dee") == "fish" and job(p, "Cy") == "farm", rowsText(p)) and ok
  ok = chk("15 41 days: the second forester (a good fisher) keeps her job, and the row says why in one line",
    job(p, "Ana") == "forest" and row(p, "Ana").changed == false and row(p, "Ana").keeps == "keeps their job: food lasts 41 days",
    rowsText(p) .. " / " .. tostring(row(p, "Ana").keeps)) and ok
  ok = chk("15 41 days: a relaxing member (the best fisher and farmer) is not put on food, and the row says why",
    not FOOD_KEYS[job(p, "Mia") or ""] and (job(p, "Mia") ~= nil or row(p, "Mia").note == "nothing needs more hands: food lasts 41 days"),
    rowsText(p) .. " / " .. tostring(row(p, "Mia").note)) and ok
  assigned, lines = {}, {}
  PL.apply(PLAYER, p)
  local foodMoves = 0
  for _, s in ipairs(assigned) do local k = s:match(">(.+)$"); if FOOD_KEYS[k or ""] then foodMoves = foodMoves + 1 end end
  ok = chk("15 Assign all moves nobody to food, and prints one plain line for the member who stays", foodMoves == 0
    and prog(ana) == "NPCForest" and prog(mia) ~= "NPCFish" and prog(mia) ~= "NPCFarm"
    and logHas("Best jobs: Ana: keeps their job: food lasts 41 days") ~= nil,
    table.concat(assigned, ",") .. " / " .. table.concat(lines, " | ")) and ok
  -- a poor fisher on the job and a far better one relaxing, 41 days: still one fisher (the slot is the fisher's, nobody
  -- takes it over and leaves two on fishing)
  reset()
  local S = site(100, 100, with(FIELDS, FISH, FOREST))
  WS.on = false
  FOOD = {daysLeft = 41, stock = 410, avg = 10}
  npc("Dee", {site = S, prog = "NPCFish", skills = {fishing = 2}})
  npc("Bo", {site = S, prog = "NPCForest", skills = {strength = 5}})
  npc("Mia", {site = S, skills = {fishing = 9}})
  p = PL.plan(PLAYER)
  ok = chk("15 41 days, a poor fisher and a great one relaxing: still one fisher, the one on it", countJob(p, "fish") == 1
    and job(p, "Dee") == "fish" and not FOOD_KEYS[job(p, "Mia") or ""], rowsText(p)) and ok
  -- nobody on food at all, 41 days: nobody is put on food until it runs short
  reset()
  S = site(100, 100, with(FIELDS, FISH, FOREST))
  WS.on = false
  FOOD = {daysLeft = 41, stock = 410, avg = 10}
  npc("Bo", {site = S, prog = "NPCForest", skills = {strength = 5}})
  npc("Kit", {site = S, prog = "NPCForest", skills = {strength = 4}})
  npc("Mia", {site = S, skills = {farming = 9, fishing = 9}})
  p = PL.plan(PLAYER)
  ok = chk("15 41 days and nobody on food: nobody is put on food, and the plan says no food job is short of crew",
    countFood(p) == 0 and shortOf(p):find("Farmer", 1, true) == nil and shortOf(p):find("Fisher", 1, true) == nil,
    rowsText(p) .. " / short: " .. shortOf(p)) and ok
  -- 2 days: food short, the food jobs do get extra crew (the relaxing one and the second forester)
  plentyCrew()
  FOOD = {daysLeft = 2, stock = 20, avg = 10}
  p = PL.plan(PLAYER)
  ok = chk("15 2 days of food: food jobs get extra crew (relaxing and the second forester)", countFood(p) >= 4
    and FOOD_KEYS[job(p, "Mia") or ""] and FOOD_KEYS[job(p, "Ana") or ""] and row(p, "Ana").changed == true,
    rowsText(p)) and ok
  -- food days not known yet: at most one more on food (here the fisher keeps fishing), nobody pulled off a job for it
  plentyCrew()
  FOOD = {}
  p = PL.plan(PLAYER)
  ok = chk("15 food days not known: at most one more on food, the fisher stays, the second forester keeps her job",
    countFood(p) <= 3 and job(p, "Dee") == "fish" and job(p, "Ana") == "forest", rowsText(p)) and ok
  return ok
end

-- 16. a move planned earlier (pending) is made only when the base still needs it (King's console, 2 Dec 2026: "Lucy
-- Price: Forester -> Fisher (planned, now it can start)" with 41 days of food)
local function lucyCrew(days)
  reset()
  local S = site(100, 100, with(FIELDS, FISH, FOREST))
  WS.on = false
  FOOD = {daysLeft = days, stock = days * 10, avg = 10}
  npc("Cy", {site = S, prog = "NPCFarm", skills = {farming = 6}})
  npc("Dee", {site = S, prog = "NPCFish", skills = {fishing = 6}})
  npc("Bo", {site = S, prog = "NPCForest", skills = {strength = 5}})
  local lucy, lucyZ = npc("Lucy", {site = S, prog = "NPCForest", skills = {strength = 3, fishing = 7}, atBase = false})
  GAMEH = 24 * 40 + 14   -- past the morning re-plan's hours: only the pending try runs
  return lucy, lucyZ
end
function SC.pending()
  local ok = true
  local lucy, lucyZ = lucyCrew(4)
  local p = PL.plan(PLAYER)
  local to = job(p, "Lucy")
  ok = chk("16 food for 4 days: the second forester is planned onto food, away so it waits", FOOD_KEYS[to or ""]
    and row(p, "Lucy").state == "away", rowsText(p)) and ok
  assigned = {}
  PL.apply(PLAYER, p)
  ok = chk("16 Assign all leaves it pending", #assigned == 0 and PL.status().pending == 1, table.concat(assigned, ",")) and ok
  -- food is plenty by the time she is back: the planned move is dropped, she stays a forester, one plain line says why
  FOOD = {daysLeft = 41, stock = 410, avg = 10}
  lucyZ.atBase = true
  lines, assigned = {}, {}
  PL.hourly()
  local role = (to == "fish") and "Fisher" or "Farmer"
  ok = chk("16 back with 41 days of food: the planned move is not made, she stays a forester", prog(lucy) == "NPCForest"
    and #assigned == 0 and PL.status().pending == 0
    and logHas("Best jobs: Lucy: stays Forester, the planned move to " .. role .. " is not needed now (food lasts 41 days)") ~= nil
    and logHas("(planned, now it can start)") == nil, table.concat(assigned, ",") .. " / " .. table.concat(lines, " | ")) and ok
  -- food still short when she is back: the planned move is made
  lucy, lucyZ = lucyCrew(4)
  PL.apply(PLAYER, PL.plan(PLAYER))
  lucyZ.atBase = true
  lines, assigned = {}, {}
  PL.hourly()
  ok = chk("16 back with food still short: the planned move is made", #assigned == 1 and assigned[1]:find("^Lucy>") ~= nil
    and prog(lucy) ~= "NPCForest" and PL.status().pending == 0 and logHas("(planned, now it can start)") ~= nil,
    table.concat(assigned, ",") .. " / " .. table.concat(lines, " | ")) and ok
  -- Assign all with a plan that keeps her where she is drops the waiting move at once
  lucy, lucyZ = lucyCrew(4)
  PL.apply(PLAYER, PL.plan(PLAYER))
  FOOD = {daysLeft = 41, stock = 410, avg = 10}
  lines = {}
  PL.apply(PLAYER, PL.plan(PLAYER))
  ok = chk("16 Assign all whose plan keeps her drops the waiting move", (md.EmpireCrewPlanner.pending or {}).Lucy == nil
    and logHas("Best jobs: Lucy: keeps their job: food lasts 41 days") ~= nil, table.concat(lines, " | ")) and ok
  return ok
end

-- 6. what King has to do: one line per need, in chain order, with who starts then
local opened = 0
local function farmWithTool()
  local real = J.OPEN.farm
  J.OPEN.farm = function(a, ctx)
    local yes, why = real(a, ctx)
    if not yes and why then return false, why, function() opened = opened + 1 end end
    return yes, why
  end
  return real
end
local function todoScene()
  reset()
  local S = site(100, 100, {})
  bench(104, 100, "chemistry"); bench(106, 100, "reloading")
  haulOn = true
  WS.pipes = true
  WS.chains = chainsWith({ammo = {bottleneck = "furnace", short = {furnace = "needs a furnace in the base"}}})
  WS.wanted = {{label = "Cookware", examples = "pots, pans, kettles", feeds = "Scrap metal -> bullet heads, nails", urgency = 1},
    {label = "Furnace", examples = "build a furnace (a primitive one will do) in the base", feeds = "Bullet heads", urgency = 1},
    {label = "Paper", examples = "books", feeds = "Filter paper", urgency = 0.5}}
  for _, nm in ipairs({"Kai", "Lea", "Max", "Nia", "Oz", "Pia", "Rex"}) do npc(nm, {site = S}) end
  return S
end
function SC.todo()
  local ok = true
  local real = farmWithTool()
  todoScene()
  local p = PL.plan(PLAYER)
  J.OPEN.farm = real
  local tf, iF = todo(p, "Draw a farm field for the base: ")
  local _, iFish = todo(p, "Draw a fishing zone for the base")
  local _, iC = todo(p, "Place an empty box within 45 tiles")
  if iC == 0 then _, iC = todo(p, "Set a collection crate within 45 tiles of the beacon of the base") end
  local tr, iR = todo(p, "Mark trees to clear for the base: ")
  local ts, iS = todo(p, "Build a smithing bench in the base: ")
  local tu, iU = todo(p, "Build a furnace (a primitive one will do) in the base: ")
  local _, iB = todo(p, "Bring cookware (pots, pans, kettles): scrap metal -> bullet heads, nails")
  ok = chk("6 to-do: a farm field, with who starts then", tf ~= nil and tf.text:find("(Farmer) starts when it's there", 1, true) ~= nil,
    todos(p)) and ok
  ok = chk("6 to-do: a forest area (no tile range made up)", tr ~= nil and tr.text:find("(Forester) starts", 1, true) ~= nil
    and not tr.text:find("tiles", 1, true), todos(p)) and ok
  ok = chk("6 to-do: the furnace 75 says is missing, for the planned smith", tu ~= nil
    and tu.text:find("(Smith) needs it for bullet heads", 1, true) ~= nil, todos(p)) and ok
  -- (1 Dec 2026) no sorter any more (King: Empire Sort does it), so no collection-crate to-do from one: hands off sets
  -- that crate and its own tab asks for a box when there is none
  ok = chk("6 to-do: the smithing bench, the fishing zone, a thing to bring; no sorter's crate to-do", ts ~= nil and iFish > 0
    and iB > 0 and iC == 0 and not todos(p):find("Sorter", 1, true) and countJob(p, "haul") == 0, todos(p)) and ok
  -- a member sorting today (the old plan, or set by hand in NPC Crew) is planned onto a real job
  todoScene()
  for _, z in ipairs(crew) do if z.brain.fullname == "Kai" then z.brain.program = {name = "NPCHaul"}; z.brain.haulSiteKey = "100,100,0" end end
  local pk = PL.plan(PLAYER)
  ok = chk("6 a member sorting today gets a real job, marked as a change Apply makes", job(pk, "Kai") ~= nil and job(pk, "Kai") ~= "haul"
    and row(pk, "Kai").changed == true, rowsText(pk)) and ok
  ok = chk("6 to-dos in chain order: food, raw, processing", iF > 0 and iF < iR and iFish < iR and iR < iS and iS < iU and iU < iB,
    todos(p)) and ok
  ok = chk("6 a station from 75's wanted list is not said twice", select(2, todos(p):gsub("furnace", "")) == 1, todos(p)) and ok
  ok = chk("6 the NPC Crew tool comes with the farm line (OPEN's third value)", tf ~= nil and type(tf.act) == "function"
    and ts ~= nil and ts.act == nil) and ok
  local fr = nil
  for _, r in ipairs(p.rows) do if r.job == "farm" then fr = r end end
  ok = chk("6 the members waiting are marked, not moved", fr ~= nil and fr.state == "waits"
    and tostring(fr.note):find("waits for you: draw a farm field", 1, true) == 1, rowsText(p) .. " " .. tostring(fr and fr.note)) and ok
  -- two bases: the second base's food to-do comes before the first base's processing one
  reset()
  local A = site(100, 100, with(FIELDS, FOREST))
  local Bs = site(300, 300, {})
  npc("Ann", {site = A}); npc("Bo", {site = A}); npc("Cal", {site = A}); npc("Dee", {site = Bs})
  p = PL.plan(PLAYER)
  local _, iRel = todo(p, "Build a reloading bench in the base at 100,100")
  local _, iFarm = todo(p, "Draw a farm field for the base at 300,300")
  ok = chk("6 two bases: to-dos in chain order across bases (food first)", iFarm > 0 and iRel > iFarm, todos(p)) and ok
  return ok
end

-- 7. apply: through 63's assignOne, trade leavers first, one halo, per-member console lines
function SC.apply()
  local ok = true
  reset()
  local S = site(100, 100, with(FIELDS, FISH))
  WS.on = false
  FOOD = {daysLeft = 5, stock = 50, avg = 10}
  local dan = npc("Dan", {site = S, skills = {farming = 7}})
  local eve = npc("Eve", {site = S, skills = {fishing = 6}})
  local p = PL.plan(PLAYER)
  halos, assigned = {}, {}
  local res = PL.apply(PLAYER, p)
  ok = chk("7 apply goes through 63's assignOne", #assigned == 2 and prog(dan) == "NPCFarm" and prog(eve) == "NPCFish"
    and #res.moved == 2, table.concat(assigned, ",")) and ok
  ok = chk("7 one halo for the whole apply, one console line per member", #halos == 1 and halos[1].msg:find("Best jobs: ", 1, true) == 1
    and logHas("Best jobs: Dan: Relaxing -> Farmer") ~= nil and logHas("Best jobs: Eve: Relaxing -> Fisher") ~= nil,
    tostring(#halos) .. " " .. tostring(halos[1] and halos[1].msg)) and ok
  p = PL.plan(PLAYER)
  ok = chk("7 planned again: nothing left to change, and the planner's own moves are not 'set by hand'", p.changes == 0
    and PL.status().hand == 0, rowsText(p)) and ok
  -- a trade: NPC Crew's profession switch, then the bench; the leaver first and the bench handed over
  reset()
  S = site(100, 100, with(FIELDS))
  bench(104, 100, "reloading")
  local rae, raeZ = npc("Rae", {site = S, prog = "NPCWork", trade = "Reloader", ws = {x = 104, y = 100, z = 0}})
  rae.prodCrate = "bin:104,100,0"
  local sid = npc("Sid", {site = S, trade = "Cook", skills = {}})
  WS.members.Rae = {sk = {reloading = {lv = 1}}}
  WS.members.Sid = {sk = {reloading = {lv = 7}}}
  p = PL.plan(PLAYER)
  ok = chk("7 two members trade places when both gain (reloader 1 vs 7)", job(p, "Sid") == "reloading" and job(p, "Rae") == "farm",
    rowsText(p)) and ok
  assigned = {}
  res = PL.apply(PLAYER, p)
  ok = chk("7 the trade leaver goes first, the bench is handed over, the new reloader is set up",
    assigned[1] == "Rae>farm" and assigned[2] == "Sid>reloading" and #released == 1 and released[1]:find("keep Sid", 1, true) ~= nil
    and sid.trade == "Reloader" and prog(sid) == "NPCWork" and sid.workstation and sid.workstation.x == 104
    and prog(rae) == "NPCFarm", table.concat(assigned, ",") .. " / " .. table.concat(released, ",") .. " / " .. tostring(sid.trade)
    .. " " .. tostring(prog(sid))) and ok
  return ok
end

-- 8. the morning re-plan: one move a day at most, never a pinned member, never one given a job by hand
function SC.morning()
  local ok = true
  reset()
  local S = site(100, 100, with(FIELDS, FISH, FOREST))
  WS.on = false
  local ty = npc("Ty", {site = S, skills = {farming = 5}})
  npc("Uma", {site = S, skills = {fishing = 5}})
  local vic = npc("Vic", {site = S, skills = {strength = 5}})
  GAMEH = 24 * 41 + 3
  PL.hourly()
  ok = chk("8 before 6:00 nothing moves", #assigned == 0) and ok
  GAMEH = 24 * 41 + 7
  halos = {}
  PL.hourly()
  ok = chk("8 the first hour from 6:00: exactly one member moves, the lowest rung first (food)", #assigned == 1
    and assigned[1] == "Ty>farm" and #halos == 1 and logCount("Best jobs: morning: ") == 1,
    table.concat(assigned, ",") .. " halos " .. #halos) and ok
  GAMEH = 24 * 41 + 8
  PL.hourly()
  ok = chk("8 the same day: no second move", #assigned == 1, table.concat(assigned, ",")) and ok
  -- King gives Ty fishing by hand; Uma is away. The next morning: not Ty back to the farm (given by hand), Vic instead
  E.assign(PLAYER, "Ty", "fish")
  assigned = {}
  PL.hourly()
  entryOf("Uma").away = true
  GAMEH = 24 * 42 + 6
  PL.hourly()
  ok = chk("8 the next morning: one more, never a member given a job by hand", #assigned == 1 and assigned[1] == "Vic>forest"
    and prog(ty) == "NPCFish", table.concat(assigned, ",")) and ok
  -- a pin keeps Ty fishing even with the hand record gone
  md.EmpireCrewPlanner.hand.Ty = nil
  PL.setPin("Ty", true, "fish")
  GAMEH = 24 * 43 + 6
  PL.hourly()
  ok = chk("8 a pinned member: never moved by the morning", #assigned == 1 and prog(ty) == "NPCFish", table.concat(assigned, ",")) and ok
  PL.setPin("Ty", false)
  GAMEH = 24 * 44 + 6
  PL.hourly()
  ok = chk("8 unpinned: the next morning moves Ty to the farm", #assigned == 2 and assigned[2] == "Ty>farm", table.concat(assigned, ",")) and ok
  PL.setMorning(false)
  E.assign(PLAYER, "Ty", "fish")
  assigned = {}
  md.EmpireCrewPlanner.hand.Ty = nil
  GAMEH = 24 * 45 + 6
  PL.hourly()
  ok = chk("8 switched off: no morning move", #assigned == 0 and PL.status().morning == false, table.concat(assigned, ",")) and ok
  PL.setMorning(true)
  return ok
end

-- 9. away, out of the base area and unwell: planned, marked, applied when back
function SC.away()
  local ok = true
  reset()
  local S = site(100, 100, with(FIELDS, FOREST))
  WS.on = false
  local wes, wesZ = npc("Wes", {site = S, skills = {farming = 6}, atBase = false})
  local xia = npc("Xia", {site = S, skills = {strength = 4}})
  WS.off.Xia = "starving"
  local p = PL.plan(PLAYER)
  ok = chk("9 out of the base area: planned and marked 'starts when back'", job(p, "Wes") == "farm" and row(p, "Wes").state == "away"
    and row(p, "Wes").note == "starts when back", rowsText(p)) and ok
  ok = chk("9 unwell: planned and says why", job(p, "Xia") == "forest" and row(p, "Xia").note == "starts when well: starving",
    rowsText(p)) and ok
  assigned = {}
  local res = PL.apply(PLAYER, p)
  ok = chk("9 apply leaves them for later (pending), no door call", #assigned == 0 and #res.waiting == 2 and PL.status().pending == 2,
    table.concat(assigned, ",")) and ok
  wesZ.atBase = true
  WS.off.Xia = nil
  PL.hourly()
  ok = chk("9 back in the base and well again: the next game hour applies them", prog(wes) == "NPCFarm" and prog(xia) == "NPCForest"
    and PL.status().pending == 0, table.concat(assigned, ",")) and ok
  local e = entryOf("Wes")
  e.away = true
  p = PL.plan(PLAYER)
  ok = chk("9 away (not loaded): still in the plan at the base last seen", row(p, "Wes").sk == tk(100, 100, 0), rowsText(p)) and ok
  return ok
end

-- 10. never planned: following the player, on guard and on a shift plan. Stay is idle and gets planned.
function SC.kept()
  local ok = true
  reset()
  local S = site(100, 100, with(FIELDS, FISH))
  WS.on = false
  npc("Yan", {site = S, prog = "NPCCompanion", skills = {farming = 9}})
  npc("Zed", {site = S, prog = "NPCFarm", sched = true})
  local sal = npc("Sal", {site = S, prog = "NPCStay", skills = {farming = 9}})
  local gus = npc("Gus", {site = S, prog = "NPCGuard", skills = {farming = 8}})
  local p = PL.plan(PLAYER)
  ok = chk("10 following the player and on a shift plan: shown, never planned", row(p, "Yan").changed == false
    and row(p, "Yan").state == "kept" and row(p, "Yan").nowWord == "Following you" and row(p, "Zed").state == "kept"
    and tostring(row(p, "Zed").note):find("on a shift plan", 1, true) ~= nil, rowsText(p)) and ok
  ok = chk("10 told to stay is idle and planned; guard remains an explicit duty", row(p, "Sal").state ~= "kept" and row(p, "Sal").changed == true
    and row(p, "Sal").nowWord == "Staying put" and row(p, "Gus").state == "kept" and row(p, "Gus").keptWord == "On guard", rowsText(p)) and ok
  assigned = {}
  PL.apply(PLAYER, p)
  ok = chk("10 Assign all gives the staying member work and never touches the guard", #assigned == 1 and prog(sal) ~= "NPCStay" and prog(gus) == "NPCGuard",
    table.concat(assigned, ",")) and ok
  return ok
end

-- A no-op hour in a 20-person base must stay a job-only census. Full AtBase/wellbeing reads are reserved for an
-- actual pending retry or the one morning plan; this is the live path that used to cost 60-185 ms every hour.
reset()
local perfSite = site(100, 100, with(FIELDS, FISH, FOREST))
for i = 1, 20 do npc("Perf" .. i, {site = perfSite, prog = (i % 2 == 0) and "NPCFish" or "NPCForest"}) end
PL.state().lastMorning = 41
PL.hourly()
expect("P hourly no-op with 20 crew skips full base and wellbeing reads", atBaseCalls == 0 and wellbeingCalls == 0,
  tostring(atBaseCalls) .. "/" .. tostring(wellbeingCalls))

-- An exhausted Clear trees area is gone from NPC Crew's zone list, but its saved haul queue remains real work. A large
-- queue gets two foresters even with plentiful log stock; this does not create any new felling demand.
-- (3 Dec 2026) The queue is 82_CrewWoodYard.pending(sk) (remembered counts, no tile read). The second hand is not gated
-- on a live forest area: with none it waits on the forest's one to-do line (63 hands a forester's job out only through
-- an area), a forester of the base already on it keeps it, and with an area both are ready and Assign all gives both.
function SC.backlog()
  local ok = true
  local saved = EmpireWoodYard
  local Q = {readyAreas = 1, workers = 2, work = 24}
  EmpireWoodYard = {pending = function() return Q end}
  local function base(o)
    reset()
    local S = site(100, 100, o or {})
    WS.on = false
    FOOD = {daysLeft = 30, stock = 300, avg = 10}
    return S
  end
  local S = base()
  npc("Ash", {site = S, skills = {strength = 9}})
  npc("Bo", {site = S, skills = {strength = 8}})
  local p = PL.plan(PLAYER)
  ok = chk("14b finished clearing: a large haul backlog gets two hands without a live forest area",
    countJob(p, "forest") == 2 and tostring(row(p, "Bo").why):find("felled wood", 1, true) ~= nil, rowsText(p)) and ok
  local t, n = todo(p, "Mark trees to clear"), 0
  for _, x in ipairs(p.todo) do if x.text:find("Mark trees to clear", 1, true) then n = n + 1 end end
  ok = chk("14b no live area: both wait on the one forest to-do line, no second felling line", n == 1 and t ~= nil
    and t.text:find("Ash", 1, true) ~= nil and t.text:find("Bo", 1, true) ~= nil, todos(p)) and ok
  -- the forester who cleared it is still on the job: kept, and the second hand is planned beside her
  S = base()
  npc("Ash", {site = S, prog = "NPCForest", skills = {strength = 9}})
  npc("Bo", {site = S, skills = {strength = 8}})
  p = PL.plan(PLAYER)
  ok = chk("14b the forester who cleared it keeps the job, the second hand is planned beside", job(p, "Ash") == "forest"
    and row(p, "Ash").changed == false and job(p, "Bo") == "forest", rowsText(p)) and ok
  -- a small queue (82 says one hand) or nothing ready to carry (no wood yard): one forester, as without a backlog
  for _, q in ipairs({{readyAreas = 1, workers = 1, work = 8, what = "a small queue"},
                      {readyAreas = 0, workers = 2, work = 40, what = "nothing ready to carry (no wood yard)"}}) do
    Q = q
    S = base()
    npc("Ash", {site = S, skills = {strength = 9}})
    npc("Bo", {site = S, skills = {strength = 8}})
    p = PL.plan(PLAYER)
    ok = chk("14b " .. q.what .. ": one forester only", countJob(p, "forest") == 1, rowsText(p)) and ok
  end
  -- a live forest area, logs not short: the second hand is ready and Assign all makes both foresters
  Q = {readyAreas = 1, workers = 2, work = 40}
  S = base(with(FOREST))
  local ash = npc("Ash", {site = S, skills = {strength = 9}})
  local bo = npc("Bo", {site = S, skills = {strength = 8}})
  p = PL.plan(PLAYER)
  ok = chk("14b with a live forest area both hands are ready", countJob(p, "forest") == 2 and row(p, "Ash").state == "ok"
    and row(p, "Bo").state == "ok", rowsText(p)) and ok
  assigned = {}
  PL.apply(PLAYER, p)
  ok = chk("14b Assign all makes both foresters", #assigned == 2 and prog(ash) == "NPCForest" and prog(bo) == "NPCForest",
    table.concat(assigned, ",")) and ok
  EmpireWoodYard = saved
  return ok
end

-- 10b. 63's Base reserve is not a hand guard: Best jobs shows it as reserve and borrows it when demand opens.
function SC.reserve()
  local ok = true
  reset()
  local S = site(100, 100, with(FIELDS, FISH))
  WS.on = false
  FOOD.daysLeft = 41
  local rex = npc("Rex", {site = S, prog = "NPCGuard", skills = {farming = 9}})
  md.EmpireCrewJobs = {reserve = {Rex = {sk = tk(100, 100, 0), name = "Rex"}}}
  local p = PL.plan(PLAYER)
  ok = chk("10b stocked base: temporary guard is shown as Base reserve, not a hand guard",
    row(p, "Rex").state ~= "kept" and row(p, "Rex").nowWord == "Base reserve"
    and row(p, "Rex").reserve == true, rowsText(p)) and ok
  FOOD.daysLeft = 2
  p = PL.plan(PLAYER)
  ok = chk("10b food short: reserve re-enters the assignment pool", row(p, "Rex").changed == true
    and (job(p, "Rex") == "farm" or job(p, "Rex") == "fish"), rowsText(p)) and ok
  PL.apply(PLAYER, p)
  ok = chk("10b Assign all moves reserve onto production and clears the reserve mark",
    prog(rex) ~= "NPCGuard" and not J.isReserve("Rex", prog(rex)), prog(rex)) and ok
  return ok
end

-- 13. asleep on 81_CrewSleep's night plan (NPC Crew's shift plan, fish / fish / sleep): still the fisher, never "on a shift
--     plan" (kept) and never "set by hand" (81's dayProg / onPlan, stubbed here as 81 answers them)
function SC.asleep()
  local ok = true
  reset()
  local S = site(100, 100, with(FIELDS, FISH))
  WS.on = false
  local rae, raeZ = npc("Rae", {site = S, prog = "NPCFish", skills = {fishing = 9}})
  PL.plan(PLAYER)
  rae.schedule = {enabled = true}; rae.night = "NPCFish"; setProg(raeZ, "NPCRoutine")
  EmpireCrewSleep = {dayProg = function(b) return (b.schedule and b.schedule.enabled and b.night) or nil end,
    onPlan = function(b) return (b.schedule and b.schedule.enabled and b.night) ~= nil end}
  local okP, p = pcall(PL.plan, PLAYER)
  EmpireCrewSleep = nil
  ok = chk("13 asleep on the night plan: still the fisher, not kept on a shift plan, not given by hand", okP and row(p, "Rae").state ~= "kept"
    and not row(p, "Rae").hand and md.EmpireCrewPlanner.hand.Rae == nil and job(p, "Rae") == "fish",
    okP and rowsText(p) or tostring(p)) and ok
  -- asleep in bed at night (81's bedtime): planned, shown asleep, applied after 6:00 (never woken for it)
  reset()
  S = site(100, 100, with(FIELDS))
  WS.on = false
  local sam = npc("Sam", {site = S, skills = {farming = 6}})
  GAMEH = 24 * 41 + 23
  EmpireCrewSleep = {bedtime = function(z, b) return (b.fullname == "Sam" and b.inBed) and "asleep for the night (up at 6:00)" or nil end}
  sam.inBed = true
  local okA, pa = pcall(PL.plan, PLAYER)
  ok = chk("13 asleep in bed: planned, the row says asleep until 6:00", okA and job(pa, "Sam") == "farm" and row(pa, "Sam").state == "asleep"
    and row(pa, "Sam").note == "asleep until 6:00", okA and rowsText(pa) or tostring(pa)) and ok
  assigned = {}
  local okR, res = pcall(PL.apply, PLAYER, pa)
  ok = chk("13 Assign all leaves a sleeper for later (pending), no door call", okR and #assigned == 0 and #res.waiting == 1
    and PL.status().pending == 1, table.concat(assigned, ",")) and ok
  GAMEH = 24 * 42 + 6
  sam.inBed = false
  pcall(PL.hourly)
  EmpireCrewSleep = nil
  ok = chk("13 up at 6:00: the next game hour applies it", prog(sam) == "NPCFarm" and PL.status().pending == 0,
    table.concat(assigned, ",")) and ok
  return ok
end

-- ===================== the preview =====================
local function overlaps(a, b) return a.x < b.x + b.w - 0.01 and b.x < a.x + a.w - 0.01 and a.y < b.y + b.h - 0.01 and b.y < a.y + a.h - 0.01 end
local function inside(a, b) return a.x >= b.x - 0.01 and a.y >= b.y - 0.01 and a.x + a.w <= b.x + b.w + 0.01 and a.y + a.h <= b.y + b.h + 0.01 end
local function rectOf(el) return {x = el:absX(), y = el:absY(), w = el.width, h = el.height} end
local function where(d) return string.format("'%s' at %d,%d %dx%d", tostring(d.s or d.wt or d.k), d.x, d.y, d.w, d.h) end
local function problems(win)
  local out = {}
  local function bad(s) if #out < 4 then out[#out + 1] = s end end
  local th = win:titleBarHeight()
  local winR = {x = win:absX(), y = win:absY() + th, w = win.width, h = win.height - th}
  local texts, widgets = {}, {}
  for _, d in ipairs(drawn) do
    if d.w > 0 and d.h > 0 then
      if not inside(d, winR) then bad("outside the window: " .. where(d)) end
      if d.k == "text" then
        texts[#texts + 1] = d
        if not inside(d, rectOf(d.el)) then bad("text outside its panel: " .. where(d)) end
        if d.s:find("%a%.%a") then bad("an id on screen: " .. d.s) end
      elseif d.k == "widget" then
        widgets[#widgets + 1] = d
        if d.el.parent and not inside(d, rectOf(d.el.parent)) then bad("widget outside its panel: " .. where(d)) end
        if d.wt == "button" and #tostring(d.title) * cwOf(d.el.font or "Small") > d.w then bad("button title cut: " .. tostring(d.title)) end
      elseif not inside(d, rectOf(d.el)) then bad(d.k .. " outside its panel: " .. where(d)) end
    end
  end
  table.sort(texts, function(a, b) return a.y < b.y end)
  for i = 1, #texts do
    local a = texts[i]
    for j = i + 1, #texts do
      local b = texts[j]
      if b.y >= a.y + a.h then break end
      if overlaps(a, b) then bad("texts overlap: " .. where(a) .. " / " .. where(b)) end
    end
    for _, w in ipairs(widgets) do
      if a.el ~= w.el and overlaps(a, w) then bad("text under a " .. w.wt .. ": " .. where(a) .. " / " .. where(w)) end
    end
  end
  for i = 1, #widgets do for j = i + 1, #widgets do
    if overlaps(widgets[i], widgets[j]) then bad("widgets overlap: " .. where(widgets[i]) .. " / " .. where(widgets[j])) end
  end end
  return out
end
local function frame(win) drawn = {}; renderTree(win); return drawn end
local function drew(s) for _, d in ipairs(drawn) do if d.k == "text" and d.s:find(s, 1, true) then return d end end return nil end

-- a busy base: long names, every kind of row (moves, waiting, away, following, told to stay, on guard, kept here by a
-- click, two foresters), to-dos with a tool button
local LONG = {"Bartholomew Featherstone", "Anastasia Kowalczykowska", "Maximiliana Vandersloots", "Christopher Wolfeschlegl",
  "Mia", "Zoe Okonkwo-Fairweather", "Guinevere Montgomery-Ash", "Ruby", "Theodora Blackwood-Smyth", "Ignatius Fitzwilliam-Day",
  "Priya Ramanathan", "Ezekiel Wainwright-Holt"}
local function busyScene()
  reset()
  local S = site(100, 100, with(FIELDS, FOREST))
  bench(104, 100, "chemistry"); bench(106, 100, "reloading")
  haulOn = true
  WS.pipes = true
  WS.chains = chainsWith({ammo = {bottleneck = "furnace", short = {furnace = "needs a furnace in the base"}},
    gunpowder = {short = {kiln = "needs a charcoal pit or kiln in the base"}}})
  WS.wanted = {{label = "Cookware", examples = "pots, pans, kettles, cutlery, tin cans", feeds = "Scrap metal -> bullet heads, nails", urgency = 1}}
  FOOD = {daysLeft = 2.4, stock = 29, avg = 12}
  for i, nm in ipairs(LONG) do
    local o = {site = S, skills = {farming = i % 7, strength = (i * 3) % 8, hauling = i % 5}}
    if i == 1 or i == 2 then o.prog = "NPCForest" end
    if i == 3 then o.prog = "NPCCompanion" end
    if i == 4 then o.atBase = false end
    if i == 6 then o.prog, o.trade, o.ws = "NPCWork", "Reloader", {x = 106, y = 100, z = 0} end
    if i == 10 then o.prog = "NPCStay" end
    if i == 11 then o.prog = "NPCGuard" end
    npc(nm, o)
  end
  WS.members[LONG[6]] = {sk = {reloading = {lv = 6}}}
  md.EmpireCrewPlanner = nil
  PL.setPin(LONG[6], true, "reloading")   -- kept here (a click on the name)
end
local planCalls = 0
local SCENES = {}
local function openPreview(font, w, h, setup, scale)
  local ui = PL._ui
  if ui.instance then ui.instance:close() end
  ui.last, ui.textRead = nil, true
  E.UICFG.TEXT = font
  SCREEN.w, SCREEN.h = w, h
  SCALE = scale or 1
  if setup then setup() end
  if not PL.open(PLAYER) then return nil end
  return ui.instance
end
local function dumpScene(name, win)
  if not DUMP then return end
  local ox, oy = win:absX(), win:absY()
  local f = math.floor
  realprint(string.format("@@SCENE %s %d %d %d", name, f(win.width), f(win.height), f(win:titleBarHeight())))
  for _, pn in ipairs({"head", "body", "foot"}) do
    local el = win[pn]
    realprint(string.format("@@P %s %d %d %d %d", pn, f(el:absX() - ox), f(el:absY() - oy), f(el.width), f(el.height)))
  end
  for _, d in ipairs(drawn) do
    local c = d.col or {1, 1, 1, 1}
    local x, y = f(d.x - ox), f(d.y - oy)
    if d.k == "text" then
      realprint(string.format("@@T %d %d %s %.3f %.3f %.3f %.3f %s", x, y, (d.font or "Small") .. ((d.scale or 1) == 2 and "*2" or ""),
        c[1] or 1, c[2] or 1, c[3] or 1, c[4] or 1, d.s))
    elseif d.k == "widget" then
      realprint(string.format("@@W %s %d %d %d %d %s", d.wt, x, y, f(d.w), f(d.h), ""))
      local bc = d.el and d.el.backgroundColor   -- a button's own colour (ISButton draws it under the title)
      if d.wt == "button" and type(bc) == "table" and bc.r then
        realprint(string.format("@@R rect %d %d %d %d %.3f %.3f %.3f %.3f", x + 1, y + 1, f(d.w) - 2, f(d.h) - 2, bc.r, bc.g or 0, bc.b or 0, bc.a or 1))
      end
    else
      realprint(string.format("@@R %s %d %d %d %d %.3f %.3f %.3f %.3f", d.k, x, y, f(d.w), f(d.h), c[1] or 0, c[2] or 0, c[3] or 0, c[4] or 1))
    end
  end
end
-- what a scene must hold: nothing overlaps or leaves its panel, no heading alone at the bottom, every move one line
local function sceneChecks(win, name)
  local ok = true
  local p = problems(win)
  ok = chk("U " .. name .. ": nothing overlaps, clips or leaves its panel", #p == 0, table.concat(p, " | ")) and ok
  local body = win.body
  local alone = {}
  for _, hs in ipairs({"For you to do", "No change ("}) do
    local hd = drew(hs)
    if hd then
      local under = false
      for _, d in ipairs(drawn) do if d.k == "text" and d.el == body and d.y >= hd.y + hd.h then under = true end end
      if not under then alone[#alone + 1] = hs end
    end
  end
  ok = chk("U " .. name .. ": a heading is never alone at the bottom", #alone == 0, table.concat(alone, ", ")) and ok
  local m = win.m
  local multi = {}
  for _, h in ipairs(body.hits) do
    if h.kind == "row" then
      local y0 = body:absY() + h.y
      local ys = {}
      for _, d in ipairs(drawn) do
        if d.k == "text" and d.el == body and d.y >= y0 and d.y < y0 + h.h then ys[d.y] = true end
      end
      local nY = 0
      for _ in pairs(ys) do nY = nY + 1 end
      if nY ~= 1 or h.h ~= m.fh + 2 * m.bp + 2 then multi[#multi + 1] = h.data.name end
    end
  end
  ok = chk("U " .. name .. ": each move is one line", #multi == 0, table.concat(multi, ", ")) and ok
  return ok
end

function SC.ui()
  local ok = true
  local real = farmWithTool()
  -- the game's text sizes, and its font size option at 2x (SCALE 2)
  local sizes = {{"Small", 1920, 1080}, {"Medium", 1920, 1080}, {"Large", 1920, 1080}, {"Small", 1280, 800}, {"Medium", 1280, 800},
    {"Large", 1280, 800}, {"Small", 600, 440}, {"Medium", 600, 440}, {"Large", 600, 440},
    {"Small", 1920, 1080, 2}, {"Medium", 1920, 1080, 2}, {"Large", 1920, 1080, 2}, {"Small", 1280, 800, 2}, {"Large", 1280, 800, 2}}
  for _, sc in ipairs(sizes) do
    for _, kind in ipairs({"busy", "todo", "few"}) do
      local setup = (kind == "busy") and busyScene or ((kind == "todo") and todoScene or function()
        reset(); local S = site(100, 100, with(FIELDS, FISH)); WS.on = false
        npc("Dan", {site = S, skills = {farming = 7}}); npc("Eve", {site = S, skills = {fishing = 6}}) end)
      local win = openPreview(sc[1], sc[2], sc[3], setup, sc[4])
      local name = string.format("planner_%dx%d_%s%s_%s", sc[2], sc[3], sc[1], (sc[4] == 2) and "x2" or "", kind)
      if not win then ok = chk("U " .. name .. " opens", false, logHas("could not") or logHas("error")) and ok
      else
        frame(win)
        ok = sceneChecks(win, name) and ok
        SCENES[name] = win
        dumpScene(name, win)
        if kind == "busy" then
          -- scrolled to the end: the to-dos, the short line, everyone who stays
          win.body.first = win.body.lastFirst
          win.body:build()
          frame(win)
          ok = sceneChecks(win, name .. " scrolled to the end") and ok
          dumpScene(name .. "_end", win)
        end
      end
    end
  end
  SCALE = 1
  J.OPEN.farm = real
  -- what the preview says
  local win = openPreview("Medium", 1280, 800, function() farmWithTool(); todoScene() end)
  J.OPEN.farm = real
  frame(win)
  local body = win.body
  local changedFill = false
  for _, d in ipairs(drawn) do
    if d.k == "rect" and d.el == body and math.abs(d.col[1] - UI.C.cardSel[1]) < 1e-6 and math.abs(d.col[2] - UI.C.cardSel[2]) < 1e-6 then changedFill = true end
  end
  ok = chk("U a move is lit, one line: name, now -> planned, why", changedFill and drew("Kai") ~= nil and drew("Relaxing") ~= nil
    and drew("Farmer") ~= nil and drew("waits for you: draw a farm field") ~= nil) and ok
  local chips, missing = 0, {}
  for _, c in ipairs(win.plan.strip or {}) do
    chips = chips + 1
    local d = drew(c.word .. " " .. c.n)
    if not (d and d.el == win.head) then missing[#missing + 1] = c.word .. " " .. c.n end
  end
  ok = chk("U the head's top line: crew by area (Benches, Food, Waiting...)", chips >= 3 and #missing == 0 and drew("Waiting ") ~= nil,
    table.concat(missing, ", ")) and ok
  ok = chk("U the head's second line: who moves, and food", drew(" of 7 crew move, ") ~= nil and drew("Food: not counted yet.") ~= nil) and ok
  body.first = 1
  body:build()
  frame(win)
  local hh = nil
  for _, h in ipairs(win.head.hits) do if h.kind == "head" then hh = h end end
  if hh then win.head:onMouseDown(hh.x + 1, hh.y + 1) end
  frame(win)
  ok = chk("U a click on the head shows 'For you to do' and its numbered lines", hh ~= nil
    and drew("For you to do") ~= nil and drew("1. Draw a farm field for the base") ~= nil) and ok
  local oneLine = true
  for _, h in ipairs(body.hits) do
    if h.kind == "todoText" then
      local n2 = 0
      for _, d in ipairs(drawn) do if d.k == "text" and d.el == body and d.s:find("^%d+%. ") and d.y >= body:absY() + h.y and d.y < body:absY() + h.y + h.h then n2 = n2 + 1 end end
      if n2 ~= 1 then oneLine = false end
    end
  end
  ok = chk("U each to-do is one line (the whole line in its tooltip)", oneLine) and ok
  ok = chk("U Assign all, Cancel and the morning switch", win.applyBtn.title == "Assign all" and win.cancelBtn.title == "Cancel"
    and win.morningBtn.title == "Re-plan every morning: ON") and ok
  -- the Open button: NPC Crew's tool
  local hit = nil
  -- (the farm line's stand-in tool: 63's real ones come with the other lines, scene T)
  for _, h in ipairs(body.hits) do if h.kind == "act" and type(h.data.act) == "function" then hit = h end end
  opened = 0
  if hit then body:onMouseDown(hit.x + 1, hit.y + 1) end
  ok = chk("U the to-do's Open button opens the NPC Crew tool", hit ~= nil and opened == 1) and ok
  -- the to-dos further down: the bottom line says so, a click shows them
  local winB = openPreview("Large", 600, 440, busyScene)
  frame(winB)
  local bodyB = winB.body
  local pk = drew("More below: ")
  ok = chk("U the to-dos start below the rows here, and the bottom line says so", drew("For you to do") == nil and bodyB.todoAt ~= nil
    and pk ~= nil and pk.s == "More below: 6 to-dos (click to show)", pk and pk.s) and ok
  local ph = nil
  for _, h in ipairs(bodyB.hits) do if h.kind == "todos" then ph = h end end
  if ph then bodyB:onMouseDown(ph.x + 1, ph.y + 1) end
  frame(winB)
  ok = chk("U a click on that line shows the to-dos (and the line goes)", ph ~= nil and drew("For you to do") ~= nil
    and drew("More below: ") == nil) and ok
  winB:close()
  -- everyone who stays: quiet, one line, under "No change"; the one kept here says so
  winB = openPreview("Medium", 1280, 800, busyScene)
  frame(winB)
  bodyB = winB.body
  bodyB.first = bodyB.lastFirst
  bodyB:build()
  frame(winB)
  local quiet, lit = 0, false
  for _, h in ipairs(bodyB.hits) do
    if h.kind == "same" then
      quiet = quiet + 1
      for _, d in ipairs(drawn) do
        if d.k == "rect" and d.el == bodyB and d.y == bodyB:absY() + h.y and math.abs(d.col[1] - UI.C.cardSel[1]) < 1e-6 then lit = true end
      end
    end
  end
  ok = chk("U no change: quiet rows (not lit) under 'No change', kept here and on guard said",
    drew("No change (") ~= nil and quiet >= 2 and not lit and drew("kept here") ~= nil
    and drew("On guard") ~= nil, quiet .. " quiet rows") and ok
  -- the counts by area on one line when the body font fits them there (one line reads fastest)
  local chipY, chipN = {}, 0
  for _, dd in ipairs(drawn) do
    if dd.k == "text" and dd.el == winB.head and dd.s:match("^%a+ %d+$") then chipY[dd.y] = true; chipN = chipN + 1 end
  end
  local nY = 0
  for _ in pairs(chipY) do nY = nY + 1 end
  ok = chk("U the counts by area stay on one line when a smaller font fits them", chipN >= 6 and nY == 1, chipN .. " chips on " .. nY .. " lines") and ok
  local smallerOne = false
  for w = 200, winB.head.width do
    local _, chipRows, chipFont = winB.head:chips(w)
    if chipRows == 1 and chipFont == winB.m.F then smallerOne = true; break end
  end
  ok = chk("U the header tries the smaller font before accepting two chip rows", smallerOne) and ok
  winB:close()
  -- text follows the game's size
  local winL = openPreview("Large", 1280, 800, todoScene)
  frame(winL)
  local d = drew("Kai")
  ok = chk("U Large text: the rows use the Large font", d ~= nil and d.font == "Large") and ok
  -- planning while open: at most once every REPLAN_MS, never per frame
  local realPlan = PL.plan
  planCalls = 0
  PL.plan = function(...) planCalls = planCalls + 1; return realPlan(...) end
  for _ = 1, 30 do winL:update() end
  local same = planCalls
  NOW = NOW + PL.cfg.REPLAN_MS + 1
  for _ = 1, 30 do winL:update() end
  PL.plan = realPlan
  ok = chk("U while open: no plan per frame, one again after " .. PL.cfg.REPLAN_MS .. " ms", same == 0 and planCalls == 1,
    same .. " / " .. planCalls) and ok
  -- the switch, Assign all, Cancel
  winL:onMorning()
  ok = chk("U the switch turns the morning re-plan off and says so", PL.status().morning == false and winL.morningBtn.title:find("OFF", 1, true) ~= nil) and ok
  winL:onMorning()
  assigned = {}
  winL:onApply()
  frame(winL)
  ok = chk("U Assign all moves the ready rows and says who moved", #assigned >= 1 and winL.msg ~= nil and winL.msg:find("Moved: ", 1, true) == 1
    and winL.msg:find("start later by themselves", 1, true) ~= nil, tostring(winL.msg)) and ok
  ok = chk("U ... and the plan shown is the new one", winL.plan.changes < 7 and #problems(winL) == 0) and ok
  winL:onCancel()
  ok = chk("U Cancel closes", PL._ui.instance == nil and PL.status().open == false) and ok
  -- a click on a name keeps them where they are (a pin); a click again lets the plan move them
  local winC = openPreview("Small", 1280, 800, function()
    reset(); local S = site(100, 100, with(FIELDS, FISH)); WS.on = false; FOOD = {daysLeft = 5, stock = 50, avg = 10}
    npc("Dan", {site = S, prog = "NPCFish", skills = {farming = 7, fishing = 1}}); npc("Eve", {site = S, prog = "NPCFarm", skills = {fishing = 6, farming = 1}}) end)
  local rh = nil
  for _, h in ipairs(winC.body.hits) do if h.kind == "row" and h.data.name == "Dan" then rh = h end end
  local before = rh and rh.data.changed
  if rh then winC.body:onMouseDown(rh.x + 1, rh.y + 1) end
  frame(winC)
  ok = chk("U a click on a move keeps them where they are (kept here)", before == true and row(winC.plan, "Dan").state == "pinned"
    and row(winC.plan, "Dan").changed == false and drew("kept here") ~= nil and PL.status().pins == 1) and ok
  local sh = nil
  for _, h in ipairs(winC.body.hits) do if h.kind == "same" and h.data.name == "Dan" then sh = h end end
  if sh then winC.body:onMouseDown(sh.x + 1, sh.y + 1) end
  ok = chk("U a click on a kept row lets the plan move them again", sh ~= nil and row(winC.plan, "Dan").state ~= "pinned"
    and row(winC.plan, "Dan").changed == true and PL.status().pins == 0) and ok
  winC:close()
  return ok
end

-- with 63's OPEN.* third value (the real one, not a stand-in): the planner's "Mark trees to clear" to-do shows its Open
-- button, and the button opens the Crew economy window's Work areas tab on Clear trees for that base (the crew window's
-- refusal buttons, 1 Dec 2026; never NPC Crew's planting tool)
function SC.tool()
  local ok = true
  local began = nil
  local realCommit = I.CommitForestZone
  local drawn = nil
  BanditsNPCForestCursor = {Begin = function(player, z, kind, opts) drawn = kind end}
  I.CommitForestZone = function() return true, "F9" end
  local E0 = EmpireCrewEconomy
  local realShow = E0 and E0.showAreas
  if E0 then E0.showAreas = function(player, o) began = {player = player, o = o}; return true end end
  local S = nil
  local p = PL.plan(PLAYER)
  local win = openPreview("Medium", 1920, 1080, function() S = todoScene() end)
  p = win and win.plan or p
  local tr = todo(p, "Mark trees to clear for the base: ")
  ok = chk("T the forest to-do carries 63's step (label, run)", tr ~= nil and type(tr.act) == "table" and tr.act.label == "Draw where to clear trees"
    and type(tr.act.run) == "function", todos(p)) and ok
  local hit = nil
  if win then
    win.body.first = math.min(win.body.todoAt or 1, win.body.lastFirst or 1)
    win.body:build()
    frame(win)
    for _, h in ipairs(win.body.hits) do if h.kind == "act" and h.data == tr then hit = h end end
  end
  ok = chk("T the planner shows that to-do's Open button", hit ~= nil) and ok
  if hit then win.body:onMouseDown(hit.x + 1, hit.y + 1) end
  local sk = S and tk(S.x, S.y, 0)
  ok = chk("T the button opens the Work areas tab on Clear trees for that base, no planting tool", began ~= nil
    and began.player == PLAYER and type(began.o) == "table" and began.o.kind == "clear" and began.o.sk == sk and drawn == nil,
    began and (tostring(began.o and began.o.kind) .. " " .. tostring(began.o and began.o.sk)) or "not opened") and ok
  if E0 then E0.showAreas = realShow end
  if win then win:close() end
  BanditsNPCForestCursor = nil
  I.CommitForestZone = realCommit
  return ok
end

-- ===================== run =====================
for _, k in ipairs({"food", "bottleneck", "fit", "keep", "hand", "double", "backlog", "plenty", "pending", "todo", "apply", "morning", "away", "kept", "reserve", "asleep", "ui", "tool"}) do
  local okR, err = pcall(SC[k])
  if not okR then expect("scenario " .. k .. " ran", false, err) end
end

-- what a player reads: never she/her (string literals of 80)
local bad = {}
for q, s in SRC:gmatch("([\"'])(.-)%1") do
  local low = " " .. s:lower() .. " "
  if low:find("[^%a]she[^%a]") or low:find("[^%a]her[^%a]") or low:find("[^%a]hers[^%a]") or low:find("[^%a]herself[^%a]") then bad[#bad + 1] = s end
end
expect("nothing a player reads says she or her", #bad == 0, table.concat(bad, " | "))
local busyLog = 0
for _, l in ipairs(lines) do if l:find("[EmpireQoL] Best jobs", 1, true) and (l:find(" she ", 1, true) or l:find(" her ", 1, true)) then busyLog = busyLog + 1 end end
expect("no console line says she or her", busyLog == 0)
expect("multiplayer: nothing is planned or moved", (function()
  mp = true
  local p = PL.plan(PLAYER)
  local r = PL.apply(PLAYER, p)
  mp = false
  return p.ok == false and #r.moved == 0
end)())

-- ===================== mutations: each key rule, broken, is caught =====================
local function reload(src)
  if PL._ui.instance then pcall(function() PL._ui.instance:close() end) end
  J.run, E.assign = origRun, origAssign
  EmpireCrewPlanner = nil
  assert(load(src, "80_CrewPlanner"))()
  PL = EmpireCrewPlanner
end
local function probe(src, scen)
  MUTE = true
  local okL, res = pcall(function() reload(src); return SC[scen]() end)
  MUTE = false
  reload(SRC)
  return okL and res == true
end
local wasDump = DUMP
DUMP = false
local MUTANTS = {
  {"food short no longer pulls from ammo (ladder: food after the ammo chain)", "food",
    {{"    foodSlots(P, B)\n    -- upkeep", "    -- upkeep"}, {"        tradeSlot(P, B, \"reloading\", T_PROC, WHY.reloading)\n    end\nend",
      "        tradeSlot(P, B, \"reloading\", T_PROC, WHY.reloading)\n    end\n    foodSlots(P, B)\nend"}}},
  {"food short is not urgent", "food", {{"local urgent = days ~= nil and days < CFG.FOOD_LOW", "local urgent = false"}}},
  {"the bottleneck's maker gets no extra worker", "bottleneck", {{"for _, e in ipairs(extra) do tradeSlot(P, B, e.st, T_PROC, e.why) end", ""}}},
  {"skill ignored", "fit", {{"local function scoreOf(P, m, key) return fitOf(P, m, key) + stayOf(P, m, key) end",
    "local function scoreOf(P, m, key) return stayOf(P, m, key) end"}}},
  {"a poor food worker stays on the wrong food job", "fit", {{"if lv < CFG.KEEP_LEVEL then\n                    for _, k2 in ipairs(FOOD_JOBS) do",
    "if false then\n                    for _, k2 in ipairs(FOOD_JOBS) do"}}},
  {"no profession bonus", "fit", {{"if PROF_JOB[key] and m.st == PROF_JOB[key] then bonus = CFG.PROF_BONUS end", ""}}},
  {"a levelled member is moved anyway", "keep", {{"if not m.claimed or m.cur == s.key then return true end", "if true then return true end"}}},
  {"a job given by hand locks again (the old rule)", "hand", {{"local function pinOf(d, uid, m) return d.pin[uid] ~= nil and",
    "local function pinOf(d, uid, m) return (d.pin[uid] ~= nil or d.hand[uid] ~= nil) and"}}},
  {"a pin ignored", "hand", {{"local function pinOf(d, uid, m) return d.pin[uid] ~= nil and not m.kept and not m.free end",
    "local function pinOf(d, uid, m) return false end"}}},
  {"NPC Crew's own windows not seen", "hand", {{"elseif was ~= nil and was ~= now and ours ~= now then", "elseif false then"}}},
  {"a second one on a job without a need (King's two foresters)", "double",
    {{"    if foodShort then food() end\n", "    round(SPARE, 99, function() return \"nothing else is ready\" end)\n    if foodShort then food() end\n"}}},
  {"logs running short not seen", "double", {{"    if P.logsShort then round({ \"forest\" }", "    if false then round({ \"forest\" }"}}},
  {"finished clearing backlog is not given a second collector", "backlog",
    {{"    if (tonumber(q.readyAreas) or 0) > 0 and (tonumber(q.workers) or 0) > 1 then", "    if false then"}}},
  -- (3 Dec 2026) the 6bf4cea form: the second hand only with a live forest area, so a finished clearing never got one
  {"the backlog's second hand waits for a live forest area", "backlog",
    {{"        baseSlot(P, B, \"forest\", T_RAW, WHY.backlog)", "        baseSlot(P, B, \"forest\", T_RAW, WHY.backlog, { readyOnly = true })"}}},
  {"a second hand for a small queue", "backlog",
    {{"    if (tonumber(q.readyAreas) or 0) > 0 and (tonumber(q.workers) or 0) > 1 then", "    if (tonumber(q.readyAreas) or 0) > 0 then"}}},
  {"a second hand with nothing ready to carry", "backlog",
    {{"    if (tonumber(q.readyAreas) or 0) > 0 and (tonumber(q.workers) or 0) > 1 then", "    if (tonumber(q.workers) or 0) > 1 then"}}},
  {"a second one's row doesn't say why", "double", {{"            r.why = (ORDINAL[r.nth] or \"another\") .. \" one: \" .. tostring(r.why or \"\")\n", ""}}},
  -- (2 Dec 2026, King: "jobs stay put")
  {"spare crew fill fishing with food plenty (the old last rounds)", "plenty",
    {{"    round(SPARE_OTHER, 99, anyWhy, true, true)", "    round(SPARE, 99, anyWhy, true)\n    round(SPARE, 99, function() return \"nothing else is ready\" end)"}}},
  {"a food slot taken over by someone else with food plenty (two on fishing)", "plenty",
    {{"    if s.food and P.foodPlenty and m.cur ~= s.key then return false end\n", ""}}},
  {"new food slots with food plenty", "plenty",
    {{"    if P.foodPlenty then return end\n    local W = workApi()", "    local W = workApi()"}}},
  {"the member who stays has no line saying why", "plenty",
    {{"    if not s and B then r.keeps = \"keeps their job: \"", "    if false then r.keeps = \"keeps their job: \""}}},
  {"a pending move made without asking if it is still needed", "pending",
    {{"                if ready then want, row = stillWanted(uid, p.job) end\n", ""}}},
  {"Assign all leaves an old pending move waiting", "pending",
    {{"        if not r.changed and r.uid then d.pending[r.uid] = nil end\n", ""}}},
  {"no to-do for a job that can't start", "todo", {{"if not s.ready and s.member and s.need and not s.member.pinned then", "if false then"}}},
  {"no station to-dos from 75", "todo", {{"    chainTodos(P, todo)\n", ""}}},
  {"to-dos not in chain order", "todo", {{"while j >= 1 and todo[j].ord > v.ord do", "while false do"}}},
  {"apply not through assignOne", "apply", {{"local ok, done, msg = pcall(a.J.assignOne, player, z, r.job)", "local ok, done, msg = true, true, \"ok\""}}},
  {"no bench hand-over", "apply", {{"            if r.state == \"ok\" then handOver(r) end\n", ""}}},
  {"the morning moves everyone", "morning", {{"local res = applyRows(player, { best }, \"morning\")", "local res = applyRows(player, plan.rows, \"morning\")"}}},
  {"the morning moves one given a job by hand", "morning", {{"and r.clear and not r.swap and not r.hand then", "and r.clear and not r.swap then"}}},
  {"away members not marked", "away", {{"elseif m.away or not m.atBase then r.state, r.note = \"away\", \"starts when back\"", "elseif false then"}}},
  {"pending never retried", "away", {{"    if d and hasAny(d.pending) then retryPending(player) end\n", ""}}},
  {"kept members planned", "kept", {{"if m.kept or m.pinned then return false end", "if m.pinned then return false end"},
    {"    if m.kept then\n        r.job, r.jobWord, r.changed, r.state = m.cur, nowWord(m), false, \"kept\"", "    if false then\n        r.job, r.jobWord, r.changed, r.state = m.cur, nowWord(m), false, \"kept\""}}},
  {"told to stay is protected as an old permanent order", "kept", {{"local FREE_WORD = { NPCRelax = \"Relaxing\", NPCStay = \"Staying put\" }", "local FREE_WORD = { NPCRelax = \"Relaxing\" }"}}},
  {"a sleeper moved at once (woken for it)", "asleep", {{"    local why = asleepNow(z, brain)\n    if why then return why end\n", ""}}},
  {"a sleeper's row not marked", "asleep", {{"        elseif m.asleep then r.state, r.note = \"asleep\", \"asleep until 6:00\" end", "        end"}}},
  {"a sleeper on 81's night plan counts as on a shift plan", "asleep",
    {{"if isFn(EmpireCrewSleep, \"onPlan\") and EmpireCrewSleep.onPlan(BanditBrain.Get(z)) then return end", ""}}},
  {"a sleeper's job read as the routine (set by hand)", "asleep",
    {{"local dp = isFn(EmpireCrewSleep, \"dayProg\") and EmpireCrewSleep.dayProg(brain) or nil; if dp then return dp end", ""}}},
  {"the preview plans every frame", "ui", {{"if not force and nowMs() - (self.lastMs or 0) < CFG.REPLAN_MS and nowMs() >= (self.lastMs or 0) then return end", ""}}},
  {"a heading left alone at the bottom", "ui", {{"if isHead(it) and nx and y + it.h + gapOf(it, G) + nx.h > H then break end", ""},
    {"if isHead(it) and nx and y + it.h + gapOf(it, G) + nx.h > Hh then break end", ""}}},
  {"a row click doesn't keep them", "ui", {{"M.setPin(r.uid, not r.pinned, r.now)", ""}}},
  {"the head without the counts by area", "ui", {{"plan.strip = stripOf(plan.rows)", "plan.strip = {}"}}},
  {"the head's chips never wrap", "ui", {{"if x > 0 and x + SEP + cw > w then x, row = 0, row + 1 end", ""}}},
  {"the head's chips take two lines before trying the smaller font", "ui", {{"if r2 <= 1 or rows > 2 then", "if rows > 2 then"}}},
  {"unchanged rows lit like moves", "ui", {{"            elseif it.kind == \"same\" then\n", "            elseif it.kind == \"same\" then\n                self:fill(0, y, w, it.h, C.cardSel, 0.95)\n"}}},
  {"no line saying the to-dos are further down", "ui", {{"local peek = self.todoAt ~= nil and", "local peek = false and"}}},
  {"the Open button only runs a bare function, not 63's tool", "tool",
    {{"local fn = type(act) == \"function\" and act or (type(act) == \"table\" and (act.fn or act.run or act.open)) or nil",
      "local fn = type(act) == \"function\" and act or nil"}}},
  {"a to-do drops its tool", "tool", {{"act = e.s.act }", "act = nil }"}}},
  {"to-do lines not fitted to one line", "ui", {{"s = fitWords(m.F, full, tw)", "s = full"}}},
}
-- every scenario a mutant runs passes on the real source (so a caught mutant is caught by the mutation)
local probed = {}
for _, mu in ipairs(MUTANTS) do
  if probed[mu[2]] == nil then
    probed[mu[2]] = probe(SRC, mu[2])
    expect("M the probe passes on the real source: " .. mu[2], probed[mu[2]])
  end
end
for _, mu in ipairs(MUTANTS) do
  local src, applied = SRC, true
  for _, fr in ipairs(mu[3]) do
    local a, b2 = src:find(fr[1], 1, true)
    if not a then applied = false; break end
    src = src:sub(1, a - 1) .. fr[2] .. src:sub(b2 + 1)
  end
  if not applied then expect("M mutation '" .. mu[1] .. "' applies", false)
  else expect("M mutation '" .. mu[1] .. "' is caught", probe(src, mu[2]) == false) end
end
DUMP = wasDump

-- ===================== one food-days figure (2 Dec 2026) =====================
-- A Hands off preview said "for 9 days (39,600 kcal in storage, the crew of 3 eat 6,600 kcal a day)" beside a "Food
-- lasts 5.3 days" tile (preview fixtures, crewui_test). In the mod every food-days number is one figure from one source,
-- 76's foodDays: kcal the crew can eat in base storage / kcal the crew eat a day. From one state (3 crew, 2,200 kcal a
-- day each, 39,600 kcal of food in storage = 6 days) the header line, the Economy tab's Food lasts tile, the Hands off
-- food line and Best jobs' "Food lasts N days" must all say 6.
local function oneFigure(src76)
  local keepH, keepStore, keepNeeds, keepFR = EmpireCrewHunger, EmpireCrewWork.storeList, BanditsNPC.Needs, BanditsNPC.FoodRules
  local out = {}
  local okF, err = pcall(function()
    -- the real 76 and 78 (the tests above stub E.economy), or a mutated 76
    assert(load(src76 or SRC3, "76_CrewEconomy"))()
    assert(load(SRC4, "78_CrewEconomyUI"))()
    local E2 = EmpireCrewEconomy
    EmpireCrewHunger = {dayKcal = function() return 2200 end, crewCount = function() return 3 end,
      meals = function(k) return k / 1100 end, cansShut = function() return nil end,
      model = function() return {realistic = true, on = true, perDay = 2, every = 0.5, kcalDay = 2200, mealKcal = 1100} end}
    BanditsNPC.Needs, BanditsNPC.FoodRules = {}, nil
    local byType = {}
    for ft, k in pairs({["Base.TinnedBeans"] = 12000, ["Base.Stew"] = 18000, ["Base.Bass"] = 9600}) do
      byType[ft] = {food = true, kcal = k, n = 1, items = 1, refs = {{s = {c = {}}}}}
    end
    EmpireCrewWork.storeList = function() return {{kcal = true, byType = byType}} end
    NOW = NOW + 100000
    E2._forgetFoodDays()
    local econ = E2.economy()
    out.econ = econ.food.daysLeft
    out.header = select(2, E2.headerLines({crew = 3, working = 3, food = econ.food}))   -- the food line
    out.tile = E2.UI.tiles({totals = {crew = 3, working = 3}, econ = econ})[2].value
    local v = E2.handsOff(PLAYER)
    local sec = v and v.sections and v.sections[1]
    out.hands = sec and sec.title == "Food" and sec.lines[1] and sec.lines[1].value or nil
    local p = PL.plan(PLAYER)
    out.plan = p and p.food and p.food.text
    out.planDays = p and p.food and p.food.days
  end)
  EmpireCrewHunger, EmpireCrewWork.storeList, BanditsNPC.Needs, BanditsNPC.FoodRules = keepH, keepStore, keepNeeds, keepFR
  if src76 then
    assert(load(SRC3, "76_CrewEconomy"))()
    assert(load(SRC4, "78_CrewEconomyUI"))()
  end
  if not okF then out.err = tostring(err) end
  return out
end
local function allSix(o)
  return o.econ ~= nil and math.abs(o.econ - 6) < 1e-9 and o.planDays ~= nil and math.abs(o.planDays - 6) < 1e-9
    and type(o.header) == "string" and o.header:find("food for about 6 days (39,600 kcal in storage)", 1, true) ~= nil
    and o.tile == "6 days"
    and o.hands == "for 6 days (39,600 kcal in storage, the crew of 3 eat 6,600 kcal a day)"
    and type(o.plan) == "string" and o.plan:find("Food lasts 6 days", 1, true) == 1
end
local one = oneFigure(nil)
local detail = table.concat({tostring(one.econ), tostring(one.header), tostring(one.tile), tostring(one.hands),
  tostring(one.plan), tostring(one.err)}, " | ")
expect("one food-days figure: the Economy tab's numbers, its header, the Food lasts tile, the Hands off food line and Best"
  .. " jobs all say 6 days for 39,600 kcal and a crew of 3 eating 6,600 kcal a day", allSix(one), detail)
local function mut76(a, b)
  local s, e = SRC3:find(a, 1, true)
  if not s then return nil end
  return SRC3:sub(1, s - 1) .. b .. SRC3:sub(e + 1)
end
local M1 = mut76("            fd.daysLeft = fdays.days   -- the one food-days figure", "            -- (no days)")
expect("one food-days figure mutation 'the tab keeps the old count by pieces' applies and is caught", M1 ~= nil and not allSix(oneFigure(M1)))
local M2 = mut76("    local d = tonumber(fd.days) or 0\n", "    local d = (tonumber(fd.stockKcal) or 0) / (crew * 1100)\n")
expect("one food-days figure mutation 'the Hands off line works out its own days (by meals)' applies and is caught",
  M2 ~= nil and not allSix(oneFigure(M2)))
local after = oneFigure(nil)
expect("one food-days figure: 76 and 78 back to the real source after the mutants", allSix(after))

realprint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then os.exit(1) end
