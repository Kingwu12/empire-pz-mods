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
-- Checks: bottom-up order (food before ammo when food is short; the ammo chain's bottleneck gets the next worker),
-- skill fit (and the profession), a levelled member kept, a hand-set member never moved (the Crew economy window and
-- NPC Crew's own windows), the to-do lines (farm field, forest area, furnace, ...), apply through assignOne (one halo,
-- trade leavers first, the bench handed over), the morning re-plan (one move a day at most), away and unwell members
-- marked and applied later, the preview laid out without overlaps at several sizes and text sizes, no she/her in what
-- a player reads, and a mutation of each key rule caught.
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
function getTextManager()
  return {MeasureStringX = function(_, f, s) return #tostring(s) * (CW[f] or 7) end, getFontHeight = function(_, f) return FH[f] or 13 end}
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
  drawn[#drawn + 1] = {k = "text", s = s, x = self:absX() + x, y = self:absY() + y, w = #s * (CW[font] or 7), h = FH[font] or 13,
                       el = self, font = font, col = {r, g, b, a}}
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
      local tw = #tostring(el.title) * (CW[f] or 7)
      drawn[#drawn + 1] = {k = "text", s = tostring(el.title), x = el:absX() + (el.width - tw) / 2,
                           y = el:absY() + (el.height - (FH[f] or 13)) / 2, w = tw, h = FH[f] or 13, el = el, font = f, own = true}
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
BanditsNPC = {
  TRANSIENT_PROGRAMS = {NPCRoutine = true, NPCDowned = true},
  MayCommand = function(z) return z.brain.notMine ~= true end,
  AtBase = function(z) return z.site, (z.site ~= nil and z.atBase) end,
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
  wellbeing = function(b) return 1, "", WS.off[b.npcUid], {}, false end,
  chainStatus = function() if not WS.pipes then return nil end return WS.chains end,
  wanted = function() return WS.wanted end,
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
  WS.on, WS.pipes, WS.chains, WS.wanted, WS.members, WS.off = true, false, {}, {}, {}, {}
  FOOD = {}
  haulOn = false
  GAMEH = 24 * 40 + 8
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
    and tostring(row(p, "Ana").why):find("Reloading 5", 1, true) == 1, rowsText(p) .. " / " .. tostring(row(p, "Ana").why)) and ok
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
  ok = chk("3 the reason is the skill and the food days", row(p, "Dan").why == "Farming 7; food lasts 5 days", row(p, "Dan").why) and ok
  reset()
  S = site(100, 100, with(FIELDS))
  WS.on = false
  npc("Gus", {site = S, skills = {farming = 4}})
  npc("Fay", {site = S, trade = "Farmer", skills = {farming = 3}})
  p = PL.plan(PLAYER)
  ok = chk("3 a Farmer by trade comes first for the fields (3 + 2 over 4)", row(p, "Fay").tier == 2 and job(p, "Fay") == "farm"
    and tostring(row(p, "Fay").why):find("Farming 3, Farmer by trade", 1, true) == 1, rowsText(p) .. " / " .. tostring(row(p, "Fay").why)) and ok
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
    and row(p, "Jack").why == "Strength 5; levelled here, stays" and shortOf(p):find("Farmer", 1, true) ~= nil,
    rowsText(p) .. " / " .. tostring(row(p, "Jack").why) .. " / " .. shortOf(p)) and ok
  jack.skills.strength = 2
  EmpireCrewPlanner.forget()
  p = PL.plan(PLAYER)
  ok = chk("4 not levelled: food comes first, the forester farms", job(p, "Jack") == "farm", rowsText(p)) and ok
  jack.skills.strength, jack.skills.farming = 5, 9
  p = PL.plan(PLAYER)
  ok = chk("4 levelled but a clear gain (farming 9 over strength 5): moves", job(p, "Jack") == "farm", rowsText(p)) and ok
  return ok
end

-- 5. set by hand: never moved
function SC.hand()
  local ok = true
  reset()
  local S = site(100, 100, with(FIELDS, FISH))
  WS.on = false
  FOOD = {daysLeft = 5, stock = 50, avg = 10}
  local kim, kimZ = npc("Kim", {site = S, skills = {farming = 1, fishing = 8}})
  npc("Lou", {site = S, skills = {farming = 6, fishing = 1}})
  local p = PL.plan(PLAYER)
  ok = chk("5 without a hand-set job: Kim fishes", job(p, "Kim") == "fish" and job(p, "Lou") == "farm", rowsText(p)) and ok
  local okA = E.assign(PLAYER, "Kim", "farm")
  ok = chk("5 King gives Kim farming in the Crew economy window: recorded as set by hand", okA == true and prog(kim) == "NPCFarm"
    and PL.status().hand == 1) and ok
  p = PL.plan(PLAYER)
  ok = chk("5 the plan leaves Kim farming and says why", job(p, "Kim") == "farm" and row(p, "Kim").changed == false
    and row(p, "Kim").note == "set by hand" and job(p, "Lou") == "fish", rowsText(p)) and ok
  assigned = {}
  PL.apply(PLAYER, p)
  local touched = false
  for _, a in ipairs(assigned) do if a:find("^Kim>") then touched = true end end
  ok = chk("5 apply never touches the hand-set member", not touched and prog(kim) == "NPCFarm" and prog(entryOf("Lou").brain) == "NPCFish",
    table.concat(assigned, ",")) and ok
  -- NPC Crew's own window: a job change neither 63 nor the planner made
  local mo, moZ = npc("Mo", {site = S, prog = "NPCFarm", skills = {fishing = 9}})
  PL.plan(PLAYER)
  setProg(moZ, "NPCFish"); mo.fishSite = tk(100, 100, 0)
  p = PL.plan(PLAYER)
  ok = chk("5 a job given in NPC Crew's own window counts as set by hand", row(p, "Mo").state == "hand"
    and logHas("Mo was given Fisher by hand") ~= nil, rowsText(p)) and ok
  setProg(moZ, "NPCRelax")
  p = PL.plan(PLAYER)
  ok = chk("5 back to relaxing: free for the planner again", row(p, "Mo").state ~= "hand" and md.EmpireCrewPlanner.hand.Mo == nil,
    rowsText(p)) and ok
  PL.setHand("Kim", false)
  p = PL.plan(PLAYER)
  ok = chk("5 a row click lets the planner move them again", row(p, "Kim").state ~= "hand", rowsText(p)) and ok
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
    and tostring(fr.note):find("waits for draw a farm field", 1, true) == 1, rowsText(p) .. " " .. tostring(fr and fr.note)) and ok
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

-- 8. the morning re-plan: one move a day at most, never a hand-set member
function SC.morning()
  local ok = true
  reset()
  local S = site(100, 100, with(FIELDS, FISH, FOREST))
  WS.on = false
  npc("Ty", {site = S, skills = {farming = 5}})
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
  PL.setHand("Uma", true, nil)
  GAMEH = 24 * 42 + 6
  PL.hourly()
  ok = chk("8 the next morning: one more, and never a member set by hand", #assigned == 2 and assigned[2] ~= nil
    and assigned[2]:find("^Uma>") == nil, table.concat(assigned, ",")) and ok
  PL.setMorning(false)
  GAMEH = 24 * 43 + 6
  PL.hourly()
  ok = chk("8 switched off: no morning move", #assigned == 2 and PL.status().morning == false, table.concat(assigned, ",")) and ok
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
  ok = chk("9 out of the base area: planned and marked 'applies when back'", job(p, "Wes") == "farm" and row(p, "Wes").state == "away"
    and row(p, "Wes").note == "applies when back", rowsText(p)) and ok
  ok = chk("9 unwell: planned and marked 'applies when well'", job(p, "Xia") == "forest" and row(p, "Xia").note == "applies when well",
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

-- 10. never planned: following the player, on guard, on a shift plan
function SC.kept()
  local ok = true
  reset()
  local S = site(100, 100, with(FIELDS))
  WS.on = false
  npc("Yan", {site = S, prog = "NPCCompanion", skills = {farming = 9}})
  npc("Zed", {site = S, prog = "NPCFarm", sched = true})
  local p = PL.plan(PLAYER)
  ok = chk("10 following the player and on a shift plan: shown, never planned", row(p, "Yan").changed == false
    and row(p, "Yan").state == "kept" and row(p, "Yan").nowWord == "Following you" and row(p, "Zed").state == "kept"
    and tostring(row(p, "Zed").note):find("on a shift plan", 1, true) ~= nil, rowsText(p)) and ok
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
  ok = chk("13 asleep on the night plan: still the fisher, not kept on a shift plan, not set by hand", okP and row(p, "Rae").state ~= "kept"
    and row(p, "Rae").state ~= "hand" and md.EmpireCrewPlanner.hand.Rae == nil and job(p, "Rae") == "fish",
    okP and rowsText(p) or tostring(p)) and ok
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
        if d.wt == "button" and #tostring(d.title) * (CW[d.el.font or "Small"] or 7) > d.w then bad("button title cut: " .. tostring(d.title)) end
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

-- a busy base: long names, every kind of row, to-dos with a tool button
local LONG = {"Bartholomew Featherstone", "Anastasia Kowalczykowska", "Maximiliana Vandersloots", "Christopher Wolfeschlegl",
  "Mia", "Zoe Okonkwo-Fairweather", "Guinevere Montgomery-Ash", "Ruby", "Theodora Blackwood-Smyth", "Ignatius Fitzwilliam-Day",
  "Priya Ramanathan", "Ezekiel Wainwright-Holt"}
local function busyScene()
  reset()
  local S = site(100, 100, with(FIELDS))
  bench(104, 100, "chemistry"); bench(106, 100, "reloading")
  haulOn = true
  WS.pipes = true
  WS.chains = chainsWith({ammo = {bottleneck = "furnace", short = {furnace = "needs a furnace in the base"}},
    gunpowder = {short = {kiln = "needs a charcoal pit or kiln in the base"}}})
  WS.wanted = {{label = "Cookware", examples = "pots, pans, kettles, cutlery, tin cans", feeds = "Scrap metal -> bullet heads, nails", urgency = 1}}
  FOOD = {daysLeft = 2.4, stock = 29, avg = 12}
  for i, nm in ipairs(LONG) do
    local o = {site = S, skills = {farming = i % 7, strength = (i * 3) % 8, hauling = i % 5}}
    if i == 3 then o.prog = "NPCCompanion" end
    if i == 4 then o.atBase = false end
    if i == 6 then o.prog, o.trade, o.ws = "NPCWork", "Reloader", {x = 106, y = 100, z = 0} end
    npc(nm, o)
  end
  WS.members[LONG[6]] = {sk = {reloading = {lv = 6}}}
  md.EmpireCrewPlanner = nil
  PL.setHand(LONG[8], true)   -- nothing to lock while relaxing: still planned
end
local planCalls = 0
local SCENES = {}
local function openPreview(font, w, h, setup)
  local ui = PL._ui
  if ui.instance then ui.instance:close() end
  ui.last, ui.textRead = nil, true
  E.UICFG.TEXT = font
  SCREEN.w, SCREEN.h = w, h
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
      realprint(string.format("@@T %d %d %s %.3f %.3f %.3f %.3f %s", x, y, d.font or "Small",
        c[1] or 1, c[2] or 1, c[3] or 1, c[4] or 1, d.s))
    elseif d.k == "widget" then
      realprint(string.format("@@W %s %d %d %d %d %s", d.wt, x, y, f(d.w), f(d.h), ""))
    else
      realprint(string.format("@@R %s %d %d %d %d %.3f %.3f %.3f %.3f", d.k, x, y, f(d.w), f(d.h), c[1] or 0, c[2] or 0, c[3] or 0, c[4] or 1))
    end
  end
end

function SC.ui()
  local ok = true
  local real = farmWithTool()
  local sizes = {{"Small", 1920, 1080}, {"Medium", 1920, 1080}, {"Large", 1920, 1080}, {"Small", 1280, 800}, {"Medium", 1280, 800},
    {"Large", 1280, 800}, {"Small", 600, 440}, {"Medium", 600, 440}, {"Large", 600, 440}}
  for _, sc in ipairs(sizes) do
    for _, kind in ipairs({"busy", "todo", "few"}) do
      local setup = (kind == "busy") and busyScene or ((kind == "todo") and todoScene or function()
        reset(); local S = site(100, 100, with(FIELDS, FISH)); WS.on = false
        npc("Dan", {site = S, skills = {farming = 7}}); npc("Eve", {site = S, skills = {fishing = 6}}) end)
      local win = openPreview(sc[1], sc[2], sc[3], setup)
      local name = string.format("planner_%dx%d_%s_%s", sc[2], sc[3], sc[1], kind)
      if not win then ok = chk("U " .. name .. " opens", false) and ok
      else
        frame(win)
        local p = problems(win)
        ok = chk("U " .. name .. ": nothing overlaps, clips or leaves its panel", #p == 0, table.concat(p, " | ")) and ok
        local hd = drew("For you to do")
        local under = false
        for _, d in ipairs(drawn) do if hd and d.k == "text" and d.y > hd.y and d.s:find("^%d+%. ") then under = true end end
        ok = chk("U " .. name .. ": 'For you to do' never alone at the bottom", hd == nil or under) and ok
        SCENES[name] = win
        dumpScene(name, win)
        if kind == "busy" then
          -- scrolled to the end: the to-dos and the short line
          win.body.first = win.body.lastFirst
          win.body:build()
          frame(win)
          local p2 = problems(win)
          ok = chk("U " .. name .. " scrolled to the end: still clean", #p2 == 0, table.concat(p2, " | ")) and ok
          dumpScene(name .. "_end", win)
        end
      end
    end
  end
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
  ok = chk("U a changed row is lit, with now -> planned and the reason", changedFill and drew("Kai") ~= nil and drew("Relaxing") ~= nil
    and drew("Farmer") ~= nil) and ok
  ok = chk("U the head: crew, changes, how many to-dos below, and food", drew("7 crew: ") ~= nil and drew("to-dos below)") ~= nil
    and drew("Food: not counted yet") ~= nil) and ok
  local pk = drew("More below: ")
  ok = chk("U the to-dos start below the rows here, and the bottom line says so", drew("For you to do") == nil and body.todoAt ~= nil
    and pk ~= nil and pk.s:find("things for you to do (click to show)", 1, true) ~= nil, pk and pk.s) and ok
  local ph = nil
  for _, h in ipairs(body.hits) do if h.kind == "todos" then ph = h end end
  if ph then body:onMouseDown(ph.x + 1, ph.y + 1) end
  frame(win)
  ok = chk("U a click on that line shows the to-dos (and the line goes)", ph ~= nil and drew("For you to do") ~= nil
    and drew("More below: ") == nil) and ok
  body.first = 1
  body:build()
  frame(win)
  local hh = nil
  for _, h in ipairs(win.head.hits) do if h.kind == "head" then hh = h end end
  if hh then win.head:onMouseDown(hh.x + 1, hh.y + 1) end
  frame(win)
  ok = chk("U a click on the head line shows 'For you to do' and its numbered lines", hh ~= nil
    and drew("For you to do") ~= nil and drew("1. Draw a farm field for the base") ~= nil) and ok
  ok = chk("U Apply, Cancel and the morning switch", win.applyBtn.title == "Apply" and win.cancelBtn.title == "Cancel"
    and win.morningBtn.title == "Re-plan every morning: ON") and ok
  -- the Open button: NPC Crew's tool
  local hit = nil
  -- (the farm line's stand-in tool: 63's real ones come with the other lines, scene T)
  for _, h in ipairs(body.hits) do if h.kind == "act" and type(h.data.act) == "function" then hit = h end end
  opened = 0
  if hit then body:onMouseDown(hit.x + 1, hit.y + 1) end
  ok = chk("U the to-do's Open button opens the NPC Crew tool", hit ~= nil and opened == 1) and ok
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
  -- the switch, Apply, Cancel
  winL:onMorning()
  ok = chk("U the switch turns the morning re-plan off and says so", PL.status().morning == false and winL.morningBtn.title:find("OFF", 1, true) ~= nil) and ok
  winL:onMorning()
  assigned = {}
  winL:onApply()
  frame(winL)
  ok = chk("U Apply moves the ready rows and says who moved", #assigned >= 1 and winL.msg ~= nil and winL.msg:find("Moved: ", 1, true) == 1
    and winL.msg:find("start later by themselves", 1, true) ~= nil, tostring(winL.msg)) and ok
  ok = chk("U ... and the plan shown is the new one", winL.plan.changes < 7 and #problems(winL) == 0) and ok
  winL:onCancel()
  ok = chk("U Cancel closes", PL._ui.instance == nil and PL.status().open == false) and ok
  -- a row click keeps a member where they are
  local winC = openPreview("Small", 1280, 800, function()
    reset(); local S = site(100, 100, with(FIELDS, FISH)); WS.on = false; FOOD = {daysLeft = 5, stock = 50, avg = 10}
    npc("Dan", {site = S, prog = "NPCFish", skills = {farming = 7, fishing = 1}}); npc("Eve", {site = S, prog = "NPCFarm", skills = {fishing = 6, farming = 1}}) end)
  local rh = nil
  for _, h in ipairs(winC.body.hits) do if h.kind == "row" and h.data.name == "Dan" then rh = h end end
  local before = rh and rh.data.changed
  if rh then winC.body:onMouseDown(rh.x + 1, rh.y + 1) end
  ok = chk("U a click on a planned row keeps them where they are (set by hand)", before == true and row(winC.plan, "Dan").state == "hand"
    and row(winC.plan, "Dan").changed == false) and ok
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
for _, k in ipairs({"food", "bottleneck", "fit", "keep", "hand", "todo", "apply", "morning", "away", "kept", "asleep", "ui", "tool"}) do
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
  {"skill ignored", "fit", {{"local sc = fitOf(P, m, s.key) - cost", "local sc = - cost"}}},
  {"a poor food worker stays on the wrong food job", "fit", {{"if lv < CFG.KEEP_LEVEL then\n                    for _, k2 in ipairs(FOOD_JOBS) do",
    "if false then\n                    for _, k2 in ipairs(FOOD_JOBS) do"}}},
  {"no profession bonus", "fit", {{"if PROF_JOB[key] and m.st == PROF_JOB[key] then bonus = CFG.PROF_BONUS end", ""}}},
  {"a levelled member is moved anyway", "keep", {{"if lv < CFG.KEEP_LEVEL or s.urgent then return true end", "if true then return true end"}}},
  {"set by hand ignored", "hand", {{"return d.hand[uid] ~= nil and not m.kept and not m.free end", "return false end"}}},
  {"NPC Crew's own windows not seen", "hand", {{"elseif was ~= nil and was ~= now and ours ~= now and not d.hand[m.uid] then", "elseif false then"}}},
  {"no to-do for a job that can't start", "todo", {{"if not s.ready and s.member and s.need and not s.member.locked then", "if false then"}}},
  {"no station to-dos from 75", "todo", {{"    chainTodos(P, todo)\n", ""}}},
  {"to-dos not in chain order", "todo", {{"while j >= 1 and todo[j].ord > v.ord do", "while false do"}}},
  {"apply not through assignOne", "apply", {{"local ok, done, msg = pcall(a.J.assignOne, player, z, r.job)", "local ok, done, msg = true, true, \"ok\""}}},
  {"no bench hand-over", "apply", {{"            if r.state == \"ok\" then handOver(r) end\n", ""}}},
  {"the morning moves everyone", "morning", {{"local res = applyRows(player, { best }, \"morning\")", "local res = applyRows(player, plan.rows, \"morning\")"}}},
  {"away members not marked", "away", {{"elseif m.away or not m.atBase then r.state, r.note = \"away\", \"applies when back\"", "elseif false then"}}},
  {"pending never retried", "away", {{"    retryPending(player)\n    local d = store()", "    local d = store()"}}},
  {"kept members planned", "kept", {{"if m.locked or m.kept then return false end", "if m.locked then return false end"},
    {"    if m.kept then\n        r.job, r.jobWord, r.changed, r.state = m.cur, nowWord(m), false, \"kept\"", "    if false then\n        r.job, r.jobWord, r.changed, r.state = m.cur, nowWord(m), false, \"kept\""}}},
  {"a sleeper on 81's night plan counts as on a shift plan", "asleep",
    {{"if isFn(EmpireCrewSleep, \"onPlan\") and EmpireCrewSleep.onPlan(BanditBrain.Get(z)) then return end", ""}}},
  {"a sleeper's job read as the routine (set by hand)", "asleep",
    {{"local dp = isFn(EmpireCrewSleep, \"dayProg\") and EmpireCrewSleep.dayProg(brain) or nil; if dp then return dp end", ""}}},
  {"the preview plans every frame", "ui", {{"if not force and nowMs() - (self.lastMs or 0) < CFG.REPLAN_MS and nowMs() >= (self.lastMs or 0) then return end", ""}}},
  {"a heading left alone at the bottom", "ui", {{"if (it.kind == \"head\" or it.kind == \"base\") and nx and y + it.h + G + nx.h > H then break end", ""},
    {"if (it.kind == \"head\" or it.kind == \"base\") and nx and y + it.h + G + nx.h > Hh then break end", ""}}},
  {"no line saying the to-dos are further down", "ui", {{"local peek = self.todoAt ~= nil and", "local peek = false and"}}},
  {"the Open button only runs a bare function, not 63's tool", "tool",
    {{"local fn = type(act) == \"function\" and act or (type(act) == \"table\" and (act.fn or act.run or act.open)) or nil",
      "local fn = type(act) == \"function\" and act or nil"}}},
  {"a to-do drops its tool", "tool", {{"act = e.s.act }", "act = nil }"}}},
  {"to-do lines not wrapped", "ui", {{"local lines = T.wrap(m.F, i .. \". \" .. t.text, tw, 6)", "local lines = { i .. \". \" .. t.text }"}}},
}
expect("M the probe passes on the real source", probe(SRC, "food") and probe(SRC, "todo") and probe(SRC, "apply"))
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

realprint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then os.exit(1) end
