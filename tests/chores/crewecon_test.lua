-- Mock test for 76_CrewEconomy.lua and 78_CrewEconomyUI.lua (1 Dec 2026): the Crew economy window -- books, worker rows,
-- economy sums, the controls, and what the window does with them (its layout has its own test, crewui_test.lua).
-- NPC Crew is a stand-in with the installed mod's signatures (3.14.93.1): Routine.EatFromInventory / EatFromContainer
-- (shared/BanditsNPCRoutine.lua:2298 / :2422 -- take one item, then Storage.TellServerRemoved(container, item), like
-- :2353 / :2589), DrinkFromInventory (:1727) / DrinkAt (:1832, false + why or true), Squad.Collect -> {brain, zombie,
-- away, name}, HoldsPost / ResolvedProgram (shared/BanditsNPC.lua:6308 / :6319), Production.GetStationType /
-- StationTier / Plan / RecipeByName / StockOf / BatchOf / PlanMax, SetPlanTarget and MovePlanItem (copies of
-- shared/BanditsNPCProduction.lua :6677 / :6703), Haul.FindSite, Persistence.RecordSoon.
-- 75_CrewWork (EmpireCrewWork) and 63_CrewAutoJobs (EmpireCrewJobs) are stubs with their real export names; their own
-- tests cover them. The window is built with mock vanilla widgets (ISCollapsableWindow, ISPanel, ISComboBox, ISButton,
-- ISTextEntryBox) that keep the vanilla 42.22.2 call shapes.
-- Run: NODE_PATH=$HOME/node_modules node tests/chores/runner.js EmpireQoL/42/media/lua/client/76_CrewEconomy.lua \
--          tests/chores/crewecon_test.lua EmpireQoL/42/media/lua/client/78_CrewEconomyUI.lua
local lines = {}
local realprint = print
function print(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end; lines[#lines + 1] = table.concat(t, " ") end
local function lastLine(pat) for i = #lines, 1, -1 do if lines[i]:find(pat, 1, true) then return lines[i] end end return nil end
local n, fails = 0, 0
local function expect(name, c, detail)
  n = n + 1
  if c then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name .. (detail ~= nil and (" -- " .. tostring(detail)) or "")) end
end
local function near(a, b) return type(a) == "number" and math.abs(a - b) < 1e-6 end
local mp = false
function isClient() return mp end
local PX, PY = 100, 0                               -- where the player stands
local PLAYER = {getPlayerNum = function() return 0 end, getX = function() return PX end, getY = function() return PY end}
function getSpecificPlayer() return PLAYER end
function instanceof(o, cls) return type(o) == "table" and o.class == cls end
local NOW = 100000
function getTimestampMs() return NOW end
local GAMEH = 100                                   -- game hours since the world began
function getGameTime() return {getWorldAgeHours = function() return GAMEH end} end

-- ---- item names ----
local NAMES = {["Base.CannedBeans"] = "Beans", ["Base.Soup"] = "Soup", ["Base.RippedSheets"] = "Ripped Sheets",
  ["SWMG.556x45_Bullet"] = "5.56 Round", ["SWMG.762x51_Bullet"] = "7.62x51 Round", ["Base.Bandage"] = "Bandage",
  ["Base.Venison"] = "Venison", ["Base.Nails"] = "Nails", ["Base.WaterBottle"] = "Water Bottle"}
function getScriptManager() return {FindItem = function(_, ft)
  if not NAMES[ft] then return nil end
  return {getDisplayName = function() return NAMES[ft] end} end} end

-- ---- save data, events ----
local md, handlers
ModData = {getOrCreate = function(k) md[k] = md[k] or {}; return md[k] end, get = function(k) return md[k] end,
  exists = function(k) return md[k] ~= nil end}
Events = setmetatable({}, {__index = function(t, k)
  local ev = {Add = function(f) handlers[k] = handlers[k] or {}; handlers[k][#handlers[k] + 1] = f end}
  rawset(t, k, ev); return ev end})
local function fire(ev) for _, f in ipairs(handlers[ev] or {}) do f() end end

-- ---- 75 and 63 stubs ----
local DAY = 10
local members, wb, toggled
local function newWork()
  return {
    today = function() return DAY end,
    CFG = {DAYS_PER_LEVEL = 2},
    TRADE = {reloading = "Reloading", hunting = "Hunting", chemistry = "Medicine", cooking = "Cooking"},
    PAUSE = {workdone = {word = "points spent"}, workhungry = {word = "too hungry"}, worktired = {word = "too tired"},
             workoff = {word = "work days off"}},
    NPC_WORD = {done = "shelves full", nomats = "no materials"},
    REG = {reloading = {["5.56x45mm (Marz)"] = {rate = 40}, ["7.62x51mm (Marz)"] = {rate = 25}}, hunting = {}},
    isOn = function() return true end,
    toggle = function() toggled = (toggled or 0) + 1 end,
    member = function(b, z, create) local m = members[b.npcUid]; if not m and create then m = {pts = 0, bal = 0}; members[b.npcUid] = m end; return m end,
    wellbeing = function(b) local w = wb[b.npcUid] or {1, "fed, rested"}; return w[1], w[2], w[3], {}, w[4] end,
    isWorkLine = function(st, name) return st == "reloading" and (name == "5.56x45mm (Marz)" or name == "7.62x51mm (Marz)") end,
    costOf = function(line, r, qty) return 10 / line.rate * 20 * qty end,
    keepOf = function(st, name) if name == "7.62x51mm (Marz)" then return 60 end return nil end,
  }
end
local assignCalls, assignReply
local function newJobs()
  return {
    TRADES = {"reloading", "hunting", "cooking"},
    TRADE_WORD = {reloading = "reloading", hunting = "hunting", cooking = "cooking", chemistry = "medicine"},
    BENCH_LABEL = {reloading = "reloading bench", hunting = "butcher's table"},
    JOBS = {{key = "haul", word = "sorting"}, {key = "farm", word = "farming"}},
    assignOne = function(player, z, key)
      assignCalls[#assignCalls + 1] = {player = player, z = z, key = key}
      if type(assignReply) == "function" then return assignReply(player, z, key) end
      return true, "ok"
    end,
  }
end

-- ---- NPC Crew stand-in ----
local crew, removed, recorded, stock, collectCalls
local SITE = {x = 1, y = 2, z = 0}
local RECIPES = {
  reloading = {
    {name = "5.56x45mm (Marz)", output = "SWMG.556x45_Bullet", outCount = 20, inputs = {}, minTier = 1},
    {name = "7.62x51mm (Marz)", output = "SWMG.762x51_Bullet", outCount = 10, inputs = {}, minTier = 3},
    {name = "Pistol Ammo", output = "Base.Bullets9mm", outCount = 30, inputs = {["Base.GunPowder"] = 1}, minTier = 1},
  },
  hunting = {{name = "Smoked Jerky", output = "Base.Jerky", outCount = 2, inputs = {["Base.Venison"] = 1}}},
}
local function z(b) return {brain = b} end
function newNPC()
  local P = {}
  P.Recipes = RECIPES
  function P.GetStationType(b) return b.st end
  function P.StationTier(b) return b.tier or 1 end
  function P.Plan(b) if type(b.prodPlan) ~= "table" then b.prodPlan = {} end return b.prodPlan end
  function P.RecipeByName(st, name) for _, r in ipairs(RECIPES[st] or {}) do if r.name == name then return r end end return nil end
  function P.StockOf(site, ft) return stock[ft] or 0 end
  function P.BatchOf(r, q) return (r.outCount or 1) * (q or 1) end
  function P.PlanMax() return 3 end
  function P.SetPlanTarget(zz, name, target)   -- shared/BanditsNPCProduction.lua:6677
    local brain = BanditBrain.Get(zz)
    if not (brain and name) then return false end
    local plan = P.Plan(brain)
    target = math.floor(tonumber(target) or 0)
    for i = 1, #plan do
      if plan[i] and plan[i].name == name then
        if target <= 0 then table.remove(plan, i) else plan[i].target = target end
        return true
      end
    end
    if target <= 0 then return false end
    if #plan >= P.PlanMax(P.GetStationType(brain)) then return false end
    plan[#plan + 1] = {name = name, target = target}
    return true
  end
  function P.MovePlanItem(zz, index, delta)   -- :6703
    local brain = BanditBrain.Get(zz)
    if not brain then return false end
    local plan = P.Plan(brain)
    local j = index + delta
    if not (plan[index] and plan[j]) then return false end
    plan[index], plan[j] = plan[j], plan[index]
    return true
  end
  local B = {Production = P}
  B.Squad = {Collect = function() collectCalls = collectCalls + 1; local out = {}
    for _, e in ipairs(crew) do out[#out + 1] = {brain = e.b, zombie = e.z, away = e.z == nil, name = e.b.fullname} end
    return out end}
  B.TRANSIENT_PROGRAMS = {NPCRoutine = true}
  function B.ResolvedProgram(b)
    local name = type(b.program) == "table" and b.program.name or nil
    if name and B.TRANSIENT_PROGRAMS[name] then return (b.jobBack and b.jobBack.name) or name end
    return name
  end
  function B.HoldsPost(b) local name = B.ResolvedProgram(b); return name == "NPCWork", name end
  B.Haul = {FindSite = function() return SITE end}
  B.Farm = {StatusOf = function(b) return b.baseWait end}
  B.Livestock = {StatusOf = function(b) return b.baseWait end}
  B.Persistence = {RecordSoon = function(zz, why) recorded[#recorded + 1] = why end}
  -- the eat and drink calls: one item out of a container, then TellServerRemoved (Routine.lua:2353 / :2589)
  local function takeOne(c)
    local it = table.remove(c.items, 1)
    if not it then return nil end
    BanditsNPC.Storage.TellServerRemoved(c, it)
    return it
  end
  B.Routine = {
    EatFromInventory = function(zz) local it = takeOne(zz.inv or {items = {}}); return it and it.name or nil end,
    EatFromContainer = function(sq, zz)
      if sq.refuse then return false, "refused" end
      if sq.silent then return true end            -- ate, but no removal seen
      return takeOne(sq) ~= nil
    end,
    DrinkFromInventory = function(zz) return zz.bottle and "Water Bottle" or nil end,
    DrinkAt = function(zz, sq) if sq.empty then return false, "empty" end return true end,
  }
  B.Storage = {TellServerRemoved = function(c, item) removed[#removed + 1] = item:getFullType() end}
  return B
end
local function food(ft) return {class = "Food", name = NAMES[ft] or ft, getFullType = function() return ft end} end
BanditBrain = {Get = function(zz) return type(zz) == "table" and zz.brain or nil end}

-- ---- 31_BaseCache stub: 14 beans (food), 50 nails (not food) ----
local cacheReads
local function newCache()
  local cBeans = {getFirstTypeRecurse = function(_, ft) return food(ft) end}
  local cNails = {getFirstTypeRecurse = function(_, ft) return {class = "Item", getFullType = function() return ft end} end}
  local idx = {byType = {["Base.CannedBeans"] = {count = 14, containers = {cBeans}}, ["Base.Nails"] = {count = 50, containers = {cNails}}}}
  return {peek = function() cacheReads.peek = cacheReads.peek + 1; return idx end,
          getNear = function() cacheReads.near = cacheReads.near + 1; return idx end}
end

-- ---- mock vanilla widgets (42.22.2 call shapes) ----
local drawn, UIM = {}, {}
local Base = {}
Base.__index = Base
function Base:derive(name) local c = setmetatable({}, {__index = self}); c.__index = c; c.Type = name; return c end
function Base.new(cls, x, y, w, h) return setmetatable({x = x, y = y, width = w, height = h, children = {}}, cls) end
function Base:initialise() self.inited = true end
function Base:createChildren() end
function Base:instantiate() if not self.made then self.made = true; self:createChildren() end end
function Base:addChild(c) self.children[#self.children + 1] = c; c.parent = self; c:instantiate() end
function Base:getWidth() return self.width end
function Base:setWidth(w) self.width = w end
function Base:setHeight(h) self.height = h end
function Base:removeChild(c) for i, k in ipairs(self.children) do if k == c then table.remove(self.children, i); break end end; c.parent = nil end
function Base:getMouseX() return 0 end
function Base:getMouseY() return 0 end
function Base:setVisible(v) self.visible = v end
function Base:setX(x) self.x = x end
function Base:setY(y) self.y = y end
function Base:addToUIManager() self:instantiate(); UIM[self] = true end
function Base:removeFromUIManager() UIM[self] = nil end
function Base:bringToTop() end
function Base:drawText(t) drawn[#drawn + 1] = tostring(t) end
Base.drawTextRight = Base.drawText
function Base:drawRect() end
function Base:drawRectBorder() end
function Base:prerender() end
function Base:render() end
function Base:update() end
function Base:isMouseOver() return false end
ISUIElement = Base
ISPanel = Base:derive("ISPanel")
function ISPanel:noBackground() self.background = false end
ISCollapsableWindow = Base:derive("ISCollapsableWindow")
function ISCollapsableWindow:titleBarHeight() return 16 end
function ISCollapsableWindow:setResizable(r) self.resizable = r end
function ISCollapsableWindow:resizeWidgetHeight() return 10 end
ISButton = Base:derive("ISButton")
function ISButton.new(cls, x, y, w, h, title, target, onclick) local o = Base.new(cls, x, y, w, h); o.title, o.target, o.onclick = title, target, onclick; return o end
function ISButton:setTitle(t) self.title = t end
ISComboBox = Base:derive("ISComboBox")
function ISComboBox.new(cls, x, y, w, h, target, onChange) local o = Base.new(cls, x, y, w, h); o.options = {}; o.selected = 0; return o end
function ISComboBox:addOptionWithData(text, data, tip) self.options[#self.options + 1] = {text = text, data = data, tooltip = tip}; if self.selected == 0 then self.selected = 1 end end
function ISComboBox:clear() self.options = {}; self.tooltip = {} end
ISTextEntryBox = Base:derive("ISTextEntryBox")
function ISTextEntryBox.new(cls, text, x, y, w, h) local o = Base.new(cls, x, y, w, h); o.text = text; return o end
function ISTextEntryBox:getText() return self.text end
function ISTextEntryBox:setText(t) self.text = t end
function ISTextEntryBox:setOnlyNumbers(v) self.onlyNumbers = v end
UIFont = {Small = "Small"}
UIFont = {Small = "Small", Medium = "Medium", Large = "Large"}
function getTextManager() return {getFontHeight = function() return 18 end, MeasureStringX = function(_, f, t) return #tostring(t) * 8 end} end
local function click(btn) return btn.onclick(btn.target, btn) end
-- a click on what a panel drew: the first hit of that kind (and data)
local function hitOf(panel, kind, data)
  for _, h in ipairs(panel.hits or {}) do if h.kind == kind and (data == nil or h.data == data) then return h end end
  return nil
end
local function clickHit(panel, kind, data)
  local h = hitOf(panel, kind, data)
  if not h then return false end
  panel:onMouseDown(h.x + 1, h.y + 1)
  return true
end
local function tipHas(panel, pat)
  for _, h in ipairs(panel.hits or {}) do if h.tip and h.tip:find(pat, 1, true) then return h.tip end end
  return nil
end
local function drew(pat) for i = 1, #drawn do if drawn[i]:find(pat, 1, true) then return drawn[i] end end return nil end

-- ---- the crew: Mia (reloader, working), Ruby (reloader, points spent), Charles (hunter, starving), Hal (hauler), Zoe (away),
--      Nora (hunter, no bench, relaxing) ----
local mia, ruby, charles, hal, zoe, nora
local function reset(src, src2)
  md, handlers, lines = {}, {}, {}
  members, wb, toggled = {}, {}, nil
  assignCalls, assignReply = {}, nil
  removed, recorded, stock, collectCalls = {}, {}, {["SWMG.556x45_Bullet"] = 120}, 0
  cacheReads = {peek = 0, near = 0}
  DAY, mp = 10, false
  mia = {npcUid = "u-mia", fullname = "Mia", st = "reloading", tier = 1, workstation = {}, program = {name = "NPCWork"},
         prodJob = {name = "5.56x45mm (Marz)"}, prodPlan = {{name = "5.56x45mm (Marz)", target = 200}, {name = "Pistol Ammo", target = 60}}}
  ruby = {npcUid = "u-ruby", fullname = "Ruby", st = "reloading", tier = 3, workstation = {}, program = {name = "NPCWork"}, prodPause = "workdone"}
  charles = {npcUid = "u-charles", fullname = "Charles", st = "hunting", workstation = {}, program = {name = "NPCWork"}}
  hal = {npcUid = "u-hal", fullname = "Hal", program = {name = "NPCHaul"}}
  zoe = {npcUid = "u-zoe", fullname = "Zoe", st = "cooking", workstation = {}, program = {name = "NPCWork"}}
  nora = {npcUid = "u-nora", fullname = "Nora", st = "hunting", program = {name = "NPCRelax"}}
  crew = {{b = mia, z = z(mia)}, {b = ruby, z = z(ruby)}, {b = charles, z = z(charles)}, {b = hal, z = z(hal)},
          {b = zoe, z = nil}, {b = nora, z = z(nora)}}
  members["u-mia"] = {pts = 7.92, bal = 3.2, lv = 3, sk = {reloading = {lv = 3, d = 2}}}
  members["u-ruby"] = {pts = 12.5, bal = -0.4, lv = 5, sk = {reloading = {lv = 5, d = 9}}}
  wb["u-mia"] = {0.9, "fed, rested, own bed"}
  wb["u-charles"] = {0.2, "starving, tired, no bed", "starving"}
  BanditsNPC = newNPC()
  EmpireCrewWork, EmpireCrewJobs, EmpireBaseCache = newWork(), newJobs(), newCache()
  EmpireCrewEconomy = nil
  assert(load(src or SRC, "76_CrewEconomy"))()
  assert(load(src2 or SRC2, "78_CrewEconomyUI"))()
  EmpireCrewLedger = nil
  if SRC3 then assert(load(SRC3, "84_CrewLedger"))() end
end
local E

-- ===================== A. load =====================
reset()
E = EmpireCrewEconomy
expect("A loads and says what it counts", lastLine("Crew economy: 5 NPC Crew calls counted") ~= nil, lines[#lines])
local R = BanditsNPC.Routine
local w1 = R.EatFromContainer
assert(load(SRC, "76_CrewEconomy"))()
expect("A a second load keeps the one wrapper", R.EatFromContainer == w1)
local box = {items = {food("Base.CannedBeans")}}
R.EatFromContainer(box, z(mia))
expect("A one meal books once after a second load", (E.state().days["10"].ate["Base.CannedBeans"] or 0) == 1)
expect("A NPC Crew's own removal still runs", #removed == 1 and removed[1] == "Base.CannedBeans")

-- ===================== B. the eating and drinking hooks =====================
reset()
E = EmpireCrewEconomy
R = BanditsNPC.Routine
local mz = z(mia)
R.EatFromContainer({items = {food("Base.CannedBeans")}}, mz)
mz.inv = {items = {food("Base.Soup")}}
expect("B EatFromInventory still returns the item's name", R.EatFromInventory(mz) == "Soup")
local okR, whyR = R.EatFromContainer({refuse = true, items = {}}, mz)
expect("B a refused meal passes NPC Crew's answer through", okR == false and whyR == "refused")
R.EatFromContainer({silent = true}, mz)
expect("B EatFromInventory with nothing to eat books nothing", R.EatFromInventory(z(ruby)) == nil)
BanditsNPC.Storage.TellServerRemoved({}, food("Base.Nails"))      -- a hauler's removal, not a meal
local day = E.state().days["10"]
expect("B meals booked by item (counted, not estimated)", day.ate["Base.CannedBeans"] == 1 and day.ate["Base.Soup"] == 1, day.ate["Base.CannedBeans"])
expect("B a meal whose item wasn't seen is booked as 'kind not seen'", day.ate["?"] == 1)
expect("B a refused meal books nothing", (day.ate["Base.CannedBeans"] or 0) == 1)
expect("B a removal outside a meal is not food", day.ate["Base.Nails"] == nil)
expect("B the eating context is closed after the call", E._eat == nil)
mz.bottle = true
R.DrinkFromInventory(mz)
R.DrinkAt(mz, {})
local okD, whyD = R.DrinkAt(mz, {empty = true})
expect("B drinks counted (bottle, tap), an empty barrel not", day.drank == 2 and okD == false and whyD == "empty", day.drank)
BanditsNPC.Routine.EatFromInventory = nil
BanditsNPC.Routine.EatFromInventory = function() error("boom") end
E._w["Routine.EatFromInventory"] = nil
E.installHooks()
local okE = pcall(BanditsNPC.Routine.EatFromInventory, mz)
expect("B an error in NPC Crew's meal goes through and the context closes", okE == false and E._eat == nil)
mp = true
local h2, m2 = E.installHooks()
expect("B multiplayer: no hooks", #h2 == 0 and m2[1] == "NPC Crew")
mp = false

-- ===================== C. batches =====================
reset()
E = EmpireCrewEconomy
E.noteJob(mia, {name = "5.56x45mm (Marz)", output = "SWMG.556x45_Bullet", count = 20, inputs = {}}, "reloading")
E.noteJob(charles, {name = "Smoked Jerky", output = "Base.Jerky", count = 2, inputs = {["Base.Venison"] = 1}}, "hunting")
day = E.state().days["10"]
expect("C goods made booked per trade", day.made.reloading["SWMG.556x45_Bullet"] == 20 and day.made.hunting["Base.Jerky"] == 2)
expect("C materials used booked", day.used["Base.Venison"] == 1)
expect("C what each worker made", E.state().who["u-mia"]["10"]["SWMG.556x45_Bullet"] == 20)
expect("C a job that isn't a table books nothing", E.noteJob(mia, nil, "reloading") == false)
-- a day she was away (81_CrewCatchUp): books on that day, never on a day the books no longer keep or still to come
E.noteJob(mia, {output = "SWMG.556x45_Bullet", count = 7, inputs = {}}, "reloading", nil, 8)
E.noteAte(mia, "Base.CannedBeans", true, 8); E.noteDrank(mia, 8)
local d8 = E.state().days["8"]
expect("C a past day: the batch, the meal (an away meal) and the drink go to that day", d8 and d8.made.reloading["SWMG.556x45_Bullet"] == 7
  and d8.ate["Base.CannedBeans"] == 1 and d8.ateAway == 1 and d8.drank == 1 and E.state().who["u-mia"]["8"]["SWMG.556x45_Bullet"] == 7
  and day.made.reloading["SWMG.556x45_Bullet"] == 20)
expect("C a day too old or still to come books nothing", E.noteAte(mia, "Base.CannedBeans", true, 2) == false
  and E.noteDrank(mia, 11) == false and E.state().days["2"] == nil and E.state().days["11"] == nil)
-- gathered goods (no inputs) by base job
expect("C noteGathered: fish and water booked by job, and to the worker", E.noteGathered(mia, "fish", "Base.Bass", 3)
  and E.noteGathered(mia, "fish", "Base.Bass", 2) and E.noteGathered(ruby, "water", "water", 4)
  and day.got.fish["Base.Bass"] == 5 and day.got.water.water == 4 and E.state().who["u-mia"]["10"]["Base.Bass"] == 5
  and E.state().who["u-ruby"]["10"].water == 4)
local okG, resG = pcall(function()
  return { E.noteGathered(nil, "fish", "Base.Bass", 3), E.noteGathered(mia, "fish", "Base.Bass", 0),
    E.noteGathered(mia, "fish", "Base.Bass", -2), E.noteGathered(mia, "fish", "Base.Bass", "lots"),
    E.noteGathered(mia, "fish", "Base.Bass", 0 / 0), E.noteGathered(mia, "fish", nil, 1), E.noteGathered({}, "fish", "Base.Bass", 1) }
end)
local allNo = okG
for i = 1, 7 do if not okG or resG[i] ~= false then allNo = false end end
expect("C noteGathered: no brain, a bad count or no item books nothing and throws nothing", allNo and day.got.fish["Base.Bass"] == 5,
  tostring(resG))

-- ===================== D. the economy: in, out, net, days of food =====================
local function seedBooks()
  DAY = 1; E.noteAte(mia, "Base.CannedBeans")                      -- too old: outside the 7 days, pruned
  DAY = 8
  E.noteAte(mia, "Base.CannedBeans"); E.noteAte(ruby, "Base.CannedBeans"); E.noteAte(hal, "Base.Soup")
  for _ = 1, 3 do E.noteDrank(mia) end
  E.noteJob(mia, {output = "SWMG.556x45_Bullet", count = 40, inputs = {}}, "reloading")
  E.noteJob(nora, {output = "Base.Bandage", count = 4, inputs = {["Base.RippedSheets"] = 4}}, "chemistry")
  DAY = 9
  for _ = 1, 3 do E.noteAte(mia, "Base.CannedBeans") end
  E.noteAte(hal, "?")
  for _ = 1, 5 do E.noteDrank(mia) end
  E.noteJob(mia, {output = "SWMG.556x45_Bullet", count = 20, inputs = {}}, "reloading")
  E.noteJob(charles, {output = "Base.Venison", count = 2, inputs = {}}, "hunting")
  DAY = 10
  E.noteAte(mia, "Base.CannedBeans")
  E.noteDrank(mia, nil, 0.84); E.noteDrank(ruby, nil, 0.5)   -- measured (84_CrewThirst): litres
  E.noteJob(ruby, {output = "SWMG.762x51_Bullet", count = 10, inputs = {}}, "reloading")
end
reset()
E = EmpireCrewEconomy
seedBooks()
local ec = E.economy(7, true)
expect("D two whole days on the books (the day-1 entry is outside the window)", ec.days == 2, ec.days)
local inp = ec.inputs
expect("D inputs: food by item, most eaten first", inp[1].label == "Beans" and inp[2].label == "Soup" and inp[3].label == "food (kind not seen)",
  (inp[1] or {}).label .. "/" .. tostring((inp[2] or {}).label))
expect("D beans: 1 today, 2.5 a day", inp[1].today == 1 and near(inp[1].avg, 2.5), tostring(inp[1].avg))
expect("D water in litres: 1.34 l today (two measured drinks), 4.8 l a day (older drinks without litres at NPC Crew's 1.2 l)",
  inp[4].kind == "water" and near(inp[4].today, 1.34) and near(inp[4].avg, 4.8) and inp[4].label == "Water (litres)"
  and ec.water.drinks == 2 and near(ec.water.today, 1.34) and near(ec.water.avg, 4.8), inp[4].label)
expect("D materials: ripped sheets, 2 a day", inp[5].kind == "material" and inp[5].label == "Ripped Sheets" and near(inp[5].avg, 2))
local out = ec.outputs
expect("D outputs per trade, biggest first", out[1].label == "5.56 Round" and out[1].trade == "Reloading" and near(out[1].avg, 30)
  and out[2].label == "7.62x51 Round" and out[2].today == 10 and out[3].label == "Bandage" and out[3].trade == "Medicine", out[1].label)
local netBy = {}
for _, r in ipairs(ec.net) do netBy[r.label] = r end
expect("D net: goods gained, food and materials lost", near(netBy["5.56 Round"].avg, 30) and netBy["7.62x51 Round"].today == 10
  and near(netBy["Beans"].avg, -2.5) and netBy["Beans"].today == -1 and near(netBy["Ripped Sheets"].avg, -2))
expect("D food: 1 meal today, 3.5 a day", ec.food.today == 1 and near(ec.food.avg, 3.5), tostring(ec.food.avg))
expect("D food in storage counts food only (14 beans, not the 50 nails)", ec.food.stock == 14, ec.food.stock)
expect("D days of food left = 14 / 3.5 = 4", near(ec.food.daysLeft, 4), tostring(ec.food.daysLeft))
expect("D an unseen meal is flagged", ec.food.unseen == true)
expect("D top goods a day", ec.top[1].label == "5.56 Round" and near(ec.top[1].perDay, 30) and ec.top[2].label == "Bandage", (ec.top[2] or {}).label)
expect("D opening reads storage fresh once", cacheReads.near == 1)
E.economy(7)
expect("D a refresh only peeks at the index", cacheReads.near == 1 and cacheReads.peek >= 1)
DAY = 7; fire("EveryHours"); DAY = 10; fire("EveryHours")
ec = E.economy(7)
expect("D an empty day the hourly hook saw counts (3 days)", ec.days == 3 and near(ec.inputs[1].avg, 5 / 3), ec.days)
expect("D the hourly hook prunes days older than the books keep", E.state().days["1"] == nil and E.state().days["8"] ~= nil)
-- first day: no whole day yet
reset()
E = EmpireCrewEconomy
E.noteAte(mia, "Base.CannedBeans"); E.noteAte(mia, "Base.CannedBeans")
ec = E.economy(7)
expect("D first day: no average yet, days left from today's meals (14 / 2)", ec.days == 0 and ec.food.avg == nil and near(ec.food.daysLeft, 7))
local h1, hf, h3 = E.headerLines(E.totals(E.workerRows(), ec))
expect("D header before a whole day", hf == "Food: 2 meals today,  14 food items in storage = about 7 days", hf)

-- ===================== E. worker rows =====================
reset()
E = EmpireCrewEconomy
seedBooks()
local rows = E.workerRows()
local by = {}
for _, r in ipairs(rows) do by[r.name] = r end
expect("E one row per crew member, by name", #rows == 6 and rows[1].name == "Charles" and rows[6].name == "Zoe", rows[1].name)
local rm = by.Mia
expect("E Mia: reloading at the bench, tier 1, working on her batch", rm.job == "reloading at the bench" and rm.bench and rm.tier == 1
  and rm.kind == "working" and rm.status == "working: 5.56x45mm (Marz)", rm.status)
expect("E Mia: skill 3, 2 of 6 days to the next level", rm.skill == 3 and rm.skillDays == 2 and rm.skillNeed == 6)
expect("E Mia: points and wellbeing words", near(rm.points, 7.92) and near(rm.left, 3.2) and rm.wellbeing == 0.9 and rm.why == "fed, rested, own bed")
expect("E Mia: made today nothing, 7 days 60 x 5.56", #rm.today == 0 and rm.week[1].n == 60 and rm.week[1].label == "5.56 Round")
local t = E.rowText(rm)
expect("E row text: job, skill, points, wellbeing, made", t[2] == "reloading at the bench (bench tier 1)" and t[4] == "Skill 3 (2/6 days)"
  and t[5] == "Points 7.9 today, 3.2 left" and t[6] == "Wellbeing 90%: fed, rested, own bed" and t[7] == "Today: nothing     7 days: 60 5.56 Round", t[7])
expect("E Ruby: done for today (points spent), back at midnight; made 10 x 7.62x51 today", by.Ruby.kind == "done"
  and by.Ruby.status == "done for today: back at midnight, when the day's work points come in"
  and by.Ruby.today[1].n == 10 and by.Ruby.tier == 3, by.Ruby.status)
expect("E Charles: unwell, starving", by.Charles.kind == "unwell" and by.Charles.status == "unwell: starving", by.Charles.status)
expect("E Hal: sorting counts as working", by.Hal.job == "sorting" and by.Hal.kind == "working" and by.Hal.jobKey == "haul", by.Hal.job)
expect("E Zoe: out of range", by.Zoe.kind == "away" and by.Zoe.away and by.Zoe.status == "out of range", by.Zoe.status)
expect("E Nora: a hunter with no bench needs you, with a Find a bench button", by.Nora.kind == "needs"
  and by.Nora.status == "needs you: no butcher's table" and by.Nora.fix and by.Nora.fix.label == "Find a bench", by.Nora.status)
ruby.prodPause = "done"
expect("E NPC Crew's shelves full: done for today", E.workerRows()[5].status == "done for today: the shelves hold what they should"
  and E.workerRows()[5].kind == "done", E.workerRows()[5].status)
mia.program = {name = "NPCRoutine"}; mia.jobBack = {name = "NPCWork"}
expect("E a meal break resolves to the job she goes back to", by.Mia and E.workerRows()[3].job == "reloading at the bench (eating or sleeping now)", E.workerRows()[3].job)
local tot = E.totals(rows, E.economy(7))
expect("E totals: 6 crew, 2 working, 1 done, 1 needs you, 1 unwell, 1 out of range", tot.crew == 6 and tot.working == 2
  and tot.done == 1 and tot.needs == 1 and tot.idle == 0 and tot.unwell == 1 and tot.away == 1)
h1, hf, h3 = E.headerLines(tot)
expect("E header line 1: working, done for today, needs you, then the rest", h1 == "Crew 6:  2 working,  1 done for today,  1 needs you,  1 unwell,  1 out of range", h1)
expect("E header food line", hf == "Food: 1 meals today, 3.5 a day (7-day),  14 food items in storage = about 4 days", hf)
expect("E header top goods and water", h3 == "Top goods a day: 30 5.56 Round,  2 Bandage,  1 Venison     Water: 1.3 l today, 4.8 l a day", h3)

-- ===================== F. a failing NPC Crew call gives a reason, not an error =====================
BanditsNPC.Production.GetStationType = function() error("npc broke") end
local okF, rowsF = pcall(E.workerRows)
expect("F a failing trade read: rows still built, 'no trade'", okF and #rowsF == 6 and rowsF[1].trade == "no trade", tostring(rowsF))
BanditsNPC.Production.GetStationType = function(b) return b.st end
EmpireCrewWork.wellbeing = function() error("75 broke") end
okF, rowsF = pcall(E.workerRows)
expect("F a failing wellbeing read: 'Wellbeing -'", okF and E.rowText(rowsF[1])[6] == "Wellbeing -")
EmpireCrewWork = newWork()
BanditsNPC.Squad.Collect = function() error("squad broke") end
okF, rowsF = pcall(E.workerRows)
expect("F a failing crew list: no rows, no error", okF and #rowsF == 0)
local okA, msgA = E.assign(PLAYER, "u-mia", "hunting")
expect("F assign with no crew list: a reason", okA == false and msgA == "not in the crew any more", msgA)
BanditsNPC = newNPC()
BanditsNPC.Production.Plan = function() error("plan broke") end
local okP, prow, pwhy = pcall(E.planRows, "u-mia")
expect("F a failing plan read: empty, no error", okP and #prow == 0)
BanditsNPC.Production.Plan = function(b) return b.prodPlan end
BanditsNPC.Production.SetPlanTarget = function() error("set broke") end
local okS, msgS = E.setTarget("u-mia", "5.56x45mm (Marz)", 50)
expect("F a failing plan change: 'NPC Crew refused'", okS == false and msgS:find("NPC Crew refused", 1, true) == 1, msgS)
BanditsNPC = newNPC()

-- ===================== G. assign from a row: the same door as Give the crew jobs =====================
assignReply = function(p, zz, key) return true, "Mia -> hunting (butcher's table, 2 standing-order lines)" end
okA, msgA = E.assign(PLAYER, "u-mia", "hunting")
local call = assignCalls[#assignCalls]
expect("G assign calls 63's assignOne with her body and the trade", call and call.z == crew[1].z and call.key == "hunting" and call.player == PLAYER)
expect("G its message comes back", okA == true and msgA == "Mia -> hunting (butcher's table, 2 standing-order lines)", msgA)
assignReply = function() return false, "Mia: NPC Crew didn't change her trade (They are in the middle of a craft -- let them finish first.)" end
okA, msgA = E.assign(PLAYER, "u-mia", "cooking")
expect("G a refusal comes back as the reason", okA == false and msgA:find("middle of a craft", 1, true) ~= nil, msgA)
local before = #assignCalls
okA, msgA = E.assign(PLAYER, "u-zoe", "haul")
expect("G a member out of range: the job is queued, 63 not called", okA == true and msgA == "Queued for when Zoe is back in range: Sorting"
  and #assignCalls == before, msgA)
E.state().queue = nil
-- a refusal with a next step (63's OPEN action): it comes back to the window as the third value
local ACT
ACT = {key = "forest", label = "Draw a forest area", tip = "the tool", run = function(pl, zz, done)
  ACT.ran = {pl, zz}; done(true, "Mia -> forester: works the new forest area"); return true, "Drag it out", "tool" end}
assignReply = function() return false, "Mia: draw a forest zone", ACT end
local okN, msgN, actN = E.assign(PLAYER, "u-mia", "forest")
expect("G a refusal with a next step: the reason and the step come back", okN == false and msgN == "Mia: draw a forest zone" and actN == ACT, msgN)
assignReply = function() return false, "Mia: NPC Crew refused sorting (busy)" end
okN, msgN, actN = E.assign(PLAYER, "u-mia", "haul")
expect("G a refusal with no next step: no button", okN == false and actN == nil)
local shown = {}
E.showSetup = function(pl, uid, ok, msg, nxt) shown[#shown + 1] = {uid = uid, ok = ok, msg = msg, nxt = nxt} end
local r1, r2, r3 = E.runSetup(PLAYER, "u-mia", ACT)
expect("G the button runs the step for that member's body", r1 == true and r2 == "Drag it out" and r3 == "tool"
  and ACT.ran and ACT.ran[1] == PLAYER and ACT.ran[2] == crew[1].z, tostring(r1) .. " " .. tostring(r2))
expect("G the step's answer reaches the window and the console", shown[1] and shown[1].uid == "u-mia" and shown[1].ok == true
  and shown[1].msg == "Mia -> forester: works the new forest area" and lastLine("Mia -> forester") ~= nil)
r1, r2 = E.runSetup(PLAYER, "u-zoe", ACT)
expect("G the step for a member out of range: said, nothing run", r1 == false and r2 == "Zoe is out of range: go near them first", r2)
r1, r2 = E.runSetup(PLAYER, "u-mia", {label = "x"})
expect("G no step to run: said", r1 == false and r2 == "nothing to set up")
ACT.run = function() error("tool broke") end
r1, r2 = E.runSetup(PLAYER, "u-mia", ACT)
expect("G a broken tool: a reason, no error", r1 == false and r2:find("didn't open", 1, true) ~= nil, r2)
E.showSetup = nil
assignReply = function() error("63 broke") end
okA, msgA = E.assign(PLAYER, "u-mia", "haul")
expect("G an error in 63 becomes a reason", okA == false and msgA:find("could not assign", 1, true) == 1, msgA)
EmpireCrewJobs.assignOne = nil
okA, msgA = E.assign(PLAYER, "u-mia", "haul")
expect("G 63 missing: a reason", okA == false and msgA:find("isn't loaded", 1, true) ~= nil, msgA)
EmpireCrewJobs = newJobs()
local ch = E.jobChoices(by.Mia)
expect("G job choices: trades then base jobs, hers marked", #ch == 4 and ch[1].key == "reloading" and ch[1].current and ch[1].label == "Trade: reloading (now)"
  and ch[4].label == "Base job: farming", ch[1].label)
local sortingOffered = false
for _, c in ipairs(ch) do if c.key == "haul" or c.label:find("sorting", 1, true) then sortingOffered = true end end
expect("G no sorting job offered (King runs no sorter; 79 files the goods)", not sortingOffered)

-- ===================== H. her standing order =====================
local pr = E.planRows("u-mia")
expect("H plan rows: work line with cost and stock, material line", #pr == 2 and pr[1].work and near(pr[1].cost, 5) and pr[1].have == 120
  and pr[2].work == false and pr[2].target == 60, tostring(pr[1] and pr[1].cost))
local lc = E.lineChoices("u-mia")
expect("H lines to add: the 7.62x51 work line (tier 3)", #lc == 1 and lc[1].name == "7.62x51mm (Marz)" and lc[1].work and lc[1].label == "7.62x51mm (Marz) (work line), tier 3", lc[1] and lc[1].label)
local okH, msgH = E.addLine("u-mia", "7.62x51mm (Marz)")
expect("H add uses 75's keep target", okH and mia.prodPlan[3].target == 60 and msgH == "7.62x51mm (Marz): keep 60", msgH)
pr = E.planRows("u-mia")
expect("H a line her bench tier can't make is flagged", pr[3].tierOk == false and pr[3].minTier == 3)
okH, msgH = E.moveLine("u-mia", "7.62x51mm (Marz)", -1)
expect("H move up", okH and mia.prodPlan[2].name == "7.62x51mm (Marz)" and msgH == "7.62x51mm (Marz) moved up")
okH, msgH = E.moveLine("u-mia", "5.56x45mm (Marz)", -1)
expect("H already first", okH == false and msgH == "already first")
okH, msgH = E.setTarget("u-mia", "5.56x45mm (Marz)", 300)
expect("H keep target changed", okH and mia.prodPlan[1].target == 300 and msgH == "5.56x45mm (Marz): keep 300")
okH, msgH = E.addLine("u-mia", "5.56x45mm (Marz)")
expect("H a line already there", okH == false and msgH:find("already", 1, true) ~= nil)
mia.prodPlan[4] = nil
BanditsNPC.Production.PlanMax = function() return 3 end
mia.prodPlan = {{name = "Pistol Ammo", target = 1}, {name = "5.56x45mm (Marz)", target = 1}, {name = "x", target = 1}}
okH, msgH = E.setTarget("u-mia", "7.62x51mm (Marz)", 5)
expect("H a full standing order: the reason", okH == false and msgH == "the standing order is full -- take a line out first", msgH)
okH, msgH = E.setTarget("u-mia", "x", 0)
expect("H take a line out", okH and #mia.prodPlan == 2 and msgH == "x taken out")
expect("H changes are saved (RecordSoon)", #recorded >= 3)
okH, msgH = E.setTarget("u-zoe", "Soup", 3)
expect("H a member out of range: the keep is queued", okH == true and msgH == "Queued for when Zoe is back in range: keep 3 Soup", msgH)
E.state().queue = nil
-- 75's keep target failing: the Add button still adds the line, with the usual 4 batches
BanditsNPC.Production.PlanMax = function() return 8 end
mia.prodPlan = {{name = "5.56x45mm (Marz)", target = 1}}
local keepOf0 = EmpireCrewWork.keepOf
EmpireCrewWork.keepOf = function() error("keep table broke") end
local okCall, okK, msgK = pcall(E.addLine, "u-mia", "7.62x51mm (Marz)")
EmpireCrewWork.keepOf = keepOf0
expect("H a failing keep target: no error, the line added with a default keep", okCall and okK == true
  and mia.prodPlan[2] and mia.prodPlan[2].name == "7.62x51mm (Marz)" and (mia.prodPlan[2].target or 0) >= 4, tostring(okK) .. " " .. tostring(msgK))

-- ===================== I. the window =====================
reset()
E = EmpireCrewEconomy
seedBooks()
drawn = {}
EmpireCrewWork.statusOf = function(b, zz) if b == hal then return "Out scavenging: brings back scrap", "working" end end
EmpireCrewWork.recentFinds = function() return {{worker = "Mia", label = "Car battery", day = 9, trade = "reloading"}} end
expect("I opens", E.open(PLAYER) == true)
local win = E.UI.instance
expect("I one window, titled, sized to the screen", win and win.title == "Crew economy" and win.width >= 800 and win.width <= 1280
  and win.height >= 600 and win.height <= 800 and UIM[win] and win.resizable == true)
expect("I the tabs: Crew | Work areas | Economy | Stock; Crew first", E.UI.TABS[1].label == "Crew" and E.UI.TABS[2].label == "Work areas"
  and E.UI.TABS[3].label == "Economy" and E.UI.TABS[4].label == "Stock" and win.tab == "crew" and win.crewView.visible and not win.prodView.visible and not win.stockView.visible)
expect("I a card per worker", win.roster.total == 6 and #win.data.rows == 6 and win.data.rows[1].name == "Charles")
win:prerender()
win.header:render()
expect("I the top tiles: the crew (working, done for today, needs you), days of food", drew("Crew") and drew("Food lasts") and drew("4 days")
  and (drew("2 working, 1 done for today, 1 needs you") or drew("2 working, 1 done, 1 needs you") or drew("3 of 6 at work")))
win.roster:render(); win.detail:render()
expect("I cards draw: name and status", drew("Mia") and drew("Unwell: starving"))
expect("I 75's own status text shows (a scavenger out on a run)", drew("Out scavenging") and win.info["u-hal"].kind == "working")
expect("I the first worker is picked, the job box filled", win.sel == "u-charles" and #win.jobBox.options == 4 and win.jobBox.options[win.jobBox.selected].data == "hunting")
expect("I her detail: name, wellbeing and why", drew("Charles") and drew("Wellbeing 20%") and tipHas(win.detail, "starving, tired, no bed"))
local calls0 = collectCalls
win:update()
expect("I no rebuild within a second", collectCalls == calls0)
NOW = NOW + 1500
win:update()
expect("I no rebuild while the game clock stands still", collectCalls == calls0)
GAMEH = GAMEH + 3 / 60
win:update()
expect("I rebuild after a few game minutes", collectCalls > calls0)
-- one refresh reads NPC Crew's squad once for all its lookups (the rows, the body, the standing order, the boxes)
calls0 = collectCalls
win:refresh(false)
expect("I a refresh reads the squad once", collectCalls == calls0 + 1, collectCalls - calls0)
calls0 = collectCalls
win:select("u-mia"); win:select("u-charles")
expect("I a click on a card reads it once", collectCalls == calls0 + 2, collectCalls - calls0)
calls0 = collectCalls
E.workerRows(); E.workerRows()
expect("I outside a refresh every call reads it fresh", collectCalls == calls0 + 2, collectCalls - calls0)
expect("I picking a card selects her; her order shown", clickHit(win.roster, "member", "u-mia") and win.sel == "u-mia"
  and #win.planRows == 2 and win.planRows[1].name == "5.56x45mm (Marz)")
drawn = {}
win.detail:render()
expect("I her week shows on the Made today line", tipHas(win.detail, "This week: 60 5.56 Round"))
expect("I her rare finds, with when", drew("Car battery, yesterday"))
win.jobBox.selected = 2                    -- Trade: hunting
assignReply = function() return true, "Mia -> hunting (butcher's table)" end
click(win.assignBtn)
expect("I Assign calls 63 for her with the picked job", assignCalls[#assignCalls].key == "hunting" and assignCalls[#assignCalls].z == crew[1].z)
drawn = {}
win.detail:render()
expect("I the result shows in the window", win.msg == "Mia -> hunting (butcher's table)" and drew("Mia -> hunting"))
NOW = NOW + 1500; GAMEH = GAMEH + 0.1; win:update()
expect("I her selection survives the refresh", win.sel == "u-mia")
clickHit(win.detail, "line", 1)
win.keepEntry:setText("250")
click(win.keepBtn)
expect("I Set keep", mia.prodPlan[1].target == 250 and win.msgOk)
clickHit(win.detail, "line", 2)
expect("I picking a line fills the keep box", win.planSel == 2 and win.keepEntry:getText() == "60")
click(win.upBtn)
expect("I Up", mia.prodPlan[1].name == "Pistol Ammo" and win.planSel == 1)
win.addBox.selected = 1
click(win.addBtn)
expect("I Add line", #mia.prodPlan == 3 and mia.prodPlan[3].name == "7.62x51mm (Marz)")
clickHit(win.detail, "line", 3)
click(win.removeBtn)
expect("I Take out", #mia.prodPlan == 2)
win.planSel = nil
click(win.upBtn)
expect("I no line picked: a hint, not an error", win.msgOk == false and win.msg:find("Pick a line", 1, true) == 1)
click(win.workBtn)
expect("I the work-days switch calls 75", toggled == 1)
local calls1 = collectCalls
expect("I a tab click switches and reads fresh data", clickHit(win.tabStrip, "tab", "production") and win.tab == "production"
  and win.prodView.visible and not win.crewView.visible and collectCalls > calls1)
drawn = {}
win.prodView:render()
expect("I Economy with the chains off: says so, then what comes in and what the benches make", drew("Production chains are off")
  and not drew("Daily work") and drew("Comes in free") and drew("Made at benches"), table.concat(drawn, " | "))
clickHit(win.tabStrip, "tab", "stock")
drawn = {}
win.stockView:render()
expect("I Stock: the goods table", win.stockView.visible and drew("In stock") and drew("Days left") and drew("5.56 Round"))
click(win.textBtn)
local win2 = E.UI.instance
expect("I Text size: Small -> Medium, saved, the window opens again on the same tab", win2 ~= win and E.UICFG.TEXT == "Medium"
  and E.state().uiText == "Medium" and win2.tab == "stock" and not UIM[win] and UIM[win2])
win = win2
E.UICFG.TEXT = "Small"
BanditsNPC.Squad.Collect = function() error("squad broke") end
NOW = NOW + 1500; GAMEH = GAMEH + 1
local okU = pcall(win.update, win)
expect("I a broken crew list doesn't break the window", okU and #win.data.rows == 0)
win:close()
expect("I closes", E.UI.instance == nil and not UIM[win])
mp = true
expect("I multiplayer: no window", E.open(PLAYER) == false)
mp = false
local keepCW = ISCollapsableWindow
ISCollapsableWindow = nil
E.UI.Window = nil
expect("I no widgets (no UI yet): open says no", E.open(PLAYER) == false)
ISCollapsableWindow = keepCW

-- ===================== J. source checks =====================
expect("J nothing per frame while closed: no OnTick / OnPlayerUpdate", not (SRC .. SRC2):find("OnTick", 1, true)
  and not (SRC .. SRC2):find("OnPlayerUpdate", 1, true))
expect("J no table.sort (Kahlua order checks)", not (SRC .. SRC2):find("table.sort(", 1, true))
-- this repo is public: the window's design references stay internal. The names are kept here shifted one letter
-- (so this file names none either).
local function unshift(t) return (t:gsub("%a", function(c) return string.char(c:byte() - 1) end)) end
local REFS = {"SjnXpsme", "Tubuf pg Efdbz", "Gsptuqvol", "Gbdupsjp", "Cbojtife", "Exbsg Gpsusftt", "Pyzhfo Opu Jodmvefe"}
local named = nil
for _, r in ipairs(REFS) do
  local w = unshift(r)
  if SRC:find(w, 1, true) or SRC2:find(w, 1, true) then named = w end
end
expect("J no game named in 76 or 78", named == nil, named)
expect("J the header says the references are internal", SRC:find("internal only", 1, true) and SRC2:find("internal only", 1, true))

-- ===================== L. in stock anywhere in the base (1 Dec 2026) =====================
-- King: "they just put things whereever appropraite best... like if food or meat needs fridge it puts into fridge
-- space... and all these storage shows int he crew UI too economy". Crew hands off files the crew's goods out of their
-- crates into Empire boxes. NPC Crew's StockOf (crew bins and drop crates), 75's chain stock (the crew area's boxes)
-- and the Empire base index (every Empire box, fridges and freezers too) each see part of the base: a good counts once
-- wherever it sits, a box both sides see once.
local function box(key) return {key = key, ad = key and {x = tonumber(key:match("^(%-?%d+)")), y = 0, z = 0, idx = 1} or nil} end
local function bins(claims, data)
  BanditsNPC.Storage.AddressOf = function(c) return c.ad end
  BanditsNPC.Storage.BinKey = function(x, y, zz, i) return x .. ":" .. y .. ":" .. zz .. ":" .. i end
  BanditsNPC.Storage.ClaimedBins = function(x, y, zz) return claims end
  BanditsNPC.Storage.Data = function(site) return data end
end
local function index(byType)
  EmpireBaseCache = {peek = function() return {byType = byType} end, getNear = function() return {byType = byType} end}
end
reset()
E = EmpireCrewEconomy
local crewBin, freezer, intake, fishC = box("1:0:0:1"), box("2:0:0:1"), box("3:0:0:1"), box("4:0:0:1")
bins({["1:0:0:1"] = "bin"}, {intake = "3:0:0:1", fishCrate = "4:0:0:1"})
-- StockOf sees the crew bin (120 rounds); the base index sees that bin too, a freezer with 30 and the collection and
-- fish crates (hands off is off, so they are plain storage to the index) with 5 and 2
index({["SWMG.556x45_Bullet"] = {count = 157, containers = {crewBin, freezer, intake, fishC},
  seenC = {[crewBin] = 120, [freezer] = 30, [intake] = 5, [fishC] = 2}}})
pr = E.planRows("u-mia")
expect("L her line's stock counts the freezer the goods were filed into, each box once", pr[1].have == 150,
  pr[1] and pr[1].have)
-- hands off on: the index skips the drop crates; a box StockOf does not count (a fridge) still adds, the crew bin never
index({["SWMG.556x45_Bullet"] = {count = 150, containers = {crewBin, freezer}, seenC = {[crewBin] = 120, [freezer] = 30}},
  ["Base.Venison"] = {count = 9, containers = {freezer}, seenC = {[freezer] = 9}}})
NOW = NOW + 10000
stock["Base.Venison"] = 4
local rowsL = E.stockRows(nil, {outputs = {{ft = "Base.Venison", label = "Venison", avg = 2}}, inputs = {}},
  E.baseIndex(), {site = SITE, z = crew[1].z})
expect("L the Stock tab without chains: crew crates plus the freezer", rowsL[1] and rowsL[1].stock == 13, rowsL[1] and rowsL[1].stock)
local rowsL0 = E.stockRows(nil, {outputs = {{ft = "Base.Venison", label = "Venison", avg = 2}}, inputs = {}}, E.baseIndex())
expect("L ... and with no crew base known, the base index alone", rowsL0[1] and rowsL0[1].stock == 9, rowsL0[1] and rowsL0[1].stock)
-- the chains: 75 counted the boxes in the crew area (the crew bin); a freezer outside it adds, a drainable good is
-- left as 75 counted it (by the use)
local nitreBox = box("5:0:0:1")
index({["ammomaker.Nitre"] = {count = 17, containers = {crewBin, nitreBox}, seenC = {[crewBin] = 10, [nitreBox] = 7}},
  ["ammomaker.GunPowderGrains"] = {count = 3, containers = {nitreBox}, seenC = {[nitreBox] = 3}}})
EmpireCrewWork.pipelinesOn = function() return true end
EmpireCrewWork.contKey = function(c) local ad = c.ad; return ad and (ad.x .. ":0:0:1") or nil end
EmpireCrewWork._bc = {["1:2:0"] = {zone = {}, list = {{key = "1:0:0:1"}}}, ["9:9:0"] = {zone = nil, list = {}}}
EmpireCrewWork.goodOf = function(key)
  if key == "nitre" then return {{ft = "ammomaker.Nitre", per = 1, uses = false}} end
  if key == "grains" then return {{ft = "ammomaker.GunPowderGrains", per = 1, uses = true}} end
  return {{ft = key, per = 1, uses = false}}
end
EmpireCrewWork.chainStatus = function() return {{key = "gunpowder", label = "Gunpowder", stages = {
  {key = "nitre", label = "Nitre", kind = "good", stock = 10},
  {key = "kiln", label = "Charcoal kiln", kind = "station", stations = {label = "Charcoal pit or kiln", count = 0},
   short = "needs a charcoal pit or kiln in the base"},
  {key = "grains", label = "Gunpowder (grains)", kind = "work", stock = 40}}}} end
local chL = E.chains(PLAYER)
expect("L a chain stage counts the base boxes 75 did not read", chL and chL[1].stages[1].stock == 17, chL and chL[1].stages[1].stock)
expect("L ... a drainable stage (counted by the use) stays as 75 counted it", chL and chL[1].stages[3].stock == 40)
EmpireCrewWork._bc = nil
chL = E.chains(PLAYER)
expect("L ... and with 75's base unread, its own count", chL and chL[1].stages[1].stock == 10)
-- nothing of this may break the window: a broken index or crate lookup leaves NPC Crew's count
BanditsNPC.Storage.AddressOf = function() error("crate lookup broke") end
EmpireCrewWork.contKey = nil
index({["SWMG.556x45_Bullet"] = {count = 150, containers = {crewBin, freezer}, seenC = {[crewBin] = 120, [freezer] = 30}}})
NOW = NOW + 10000
local okL, prL = pcall(E.planRows, "u-mia")
expect("L a failing crate lookup: no error, a number", okL and type(prL[1].have) == "number", tostring(prL))

-- ===================== M. what to build, in plain words (1 Dec 2026) =====================
-- 75's wanted() lists the stations a chain needs ("build a furnace (a primitive one will do) in the base") and NPC
-- Crew's manure crate and raking. A card is two short lines: each comes back as words that fit one.
reset()
E = EmpireCrewEconomy
local handsAuto = false
EmpireCrewHandsOff = {filing = function() return handsAuto end, isAuto = function() return handsAuto end}
EmpireCrewWork.wanted = function() return {
  {label = "Furnace", examples = "build a furnace (a primitive one will do) in the base", feeds = "Bullet heads", urgency = 1},
  {label = "Charcoal kiln", examples = "build a charcoal pit, dome kiln or charcoal burner in the base",
   feeds = "Charcoal -> gunpowder, bullet heads, casings", urgency = 0.85},
  {label = "Manure crate", examples = "place a manure crate (a composter works) and set it in the beacon's Animals tab",
   feeds = "Animal dung -> nitre beds -> nitre", urgency = 0.95},
  {label = "Manure raking", examples = "turn on manure raking in NPC Crew's Animals tab", feeds = "Animal dung", urgency = 0.75},
  {label = "Cookware", examples = "pots, pans, kettles", feeds = "Scrap metal", urgency = 0.5}} end
local wl = E.wantedList(PLAYER)
expect("M a station to build reads 'Build a furnace', with the hint and what it feeds kept", wl[1].build == true
  and wl[1].name == "Build a furnace" and wl[1].examples == "a primitive one will do" and wl[1].feeds == "Bullet heads",
  wl[1].name .. " / " .. tostring(wl[1].examples))
expect("M a long station name: the first one, the rest under it", wl[2].build and wl[2].name == "Build a charcoal pit"
  and wl[2].examples == "or a dome kiln or charcoal burner", wl[2].name .. " / " .. tostring(wl[2].examples))
expect("M the manure crate: what to do, where", wl[3].name == "Set a manure crate" and wl[3].examples == "a composter works, Animals tab"
  and wl[3].tip:find("beacon's Animals tab", 1, true) ~= nil, wl[3].name .. " / " .. tostring(wl[3].examples))
expect("M manure raking: what to do", wl[4].name == "Turn on manure raking" and wl[4].examples == "in the Animals tab")
expect("M loot stays as it was", wl[5].name == "Cookware" and wl[5].examples == "pots, pans, kettles" and not wl[5].build)
handsAuto = true
wl = E.wantedList(PLAYER)
expect("M with crew hands off on: it sets the crate and raking by itself, and the card says so",
  wl[3].examples == "crew hands off sets one soon" and wl[4].examples == "crew hands off turns it on soon", wl[3].examples)
EmpireCrewHandsOff = nil

-- ===================== S. statuses that mean what King thinks (1 Dec 2026) =====================
-- King: "right now it shows no one working". Working (at their job now), done for today (counts with the working),
-- needs you (the reason, and a button when there is one), resting, unwell, out of range; "no job" only with none at all.
local function statusCases()
  reset()
  local Em = EmpireCrewEconomy
  local bad = {}
  local function chk(name, c, d) if not c then bad[#bad + 1] = name .. (d ~= nil and (" -- " .. tostring(d)) or "") end end
  local function row(nm) for _, r in ipairs(Em.workerRows()) do if r.name == nm then return r end end return {} end
  local r = row("Mia")
  chk("a batch running: working", r.kind == "working" and r.status == "working: 5.56x45mm (Marz)", r.status)
  mia.prodJob, mia.prodDrop = nil, true
  r = row("Mia"); chk("carrying goods: working", r.kind == "working" and r.status == "working: carrying goods to storage", r.status)
  mia.prodDrop = nil
  r = row("Mia"); chk("between batches: working", r.kind == "working" and r.status == "working: at the bench", r.status)
  for _, c in ipairs({
      {"workdone", "done", "done for today: back at midnight, when the day's work points come in"},
      {"done", "done", "done for today: the shelves hold what they should"},
      {"workhungry", "resting", "resting: too hungry to work, needs a meal"},
      {"worktired", "resting", "resting: too tired to work, needs sleep"},
      {"workoff", "needs", "needs you: crew work days are off"},
      {"workshort", "needs", "needs you: short of materials"},
      {"nomats", "needs", "needs you: no materials"},
      {"unreach", "needs", "needs you: can't reach their crate"},
      {"noplan", "needs", "needs you: no standing order, add a line"}}) do
    mia.prodPause = c[1]
    r = row("Mia"); chk("pause " .. c[1], r.kind == c[2] and r.status == c[3], r.status)
  end
  EmpireCrewWork.NPC_WORD.oddcode = "odd thing"
  mia.prodPause = "oddcode"
  r = row("Mia"); chk("a code only 75 knows: needs you, in its word", r.kind == "needs" and r.status == "needs you: odd thing", r.status)
  mia.prodPause = "workoff"
  r = row("Mia")
  local on = nil
  EmpireCrewWork.setOn = function(v) on = v end
  local okOn = r.fix and r.fix.run(PLAYER)
  chk("work days off: a Turn work days on button that does it", r.fix and r.fix.label == "Turn work days on" and okOn == true and on == true)
  -- the day's work done, then off to relax: still done for today, never idle
  mia.prodPause, mia.program = "workdone", {name = "NPCRelax"}
  r = row("Mia"); chk("done, then relaxing: done for today", r.kind == "done", r.status)
  mia.prodPause = nil
  r = row("Mia")
  chk("a trade and a bench but relaxing: needs you, with Find a bench", r.kind == "needs" and r.status == "needs you: not at their bench"
    and r.fix and r.fix.label == "Find a bench", r.status)
  assignCalls = {}
  if r.fix then r.fix.run(PLAYER) end
  chk("Find a bench is Assign for their trade", assignCalls[1] and assignCalls[1].key == "reloading" and assignCalls[1].z == crew[1].z)
  mia.workstation = nil
  r = row("Mia"); chk("no bench: needs you, the bench named", r.kind == "needs" and r.status == "needs you: no reloading bench", r.status)
  mia.st = nil
  r = row("Mia"); chk("no trade and no base job: no job", r.kind == "idle" and r.status == "no job (relaxing)", r.status)
  r = row("Hal"); chk("a base job: working, in its word", r.kind == "working" and r.status == "working: sorting", r.status)
  mia.program, mia.baseWait = {name = "NPCLivestock"}, "unloaded"
  r = row("Mia"); chk("animal pen unloaded: off-screen work, never a false needs-you warning", r.kind == "working"
    and r.status == "off-screen progress: animals keep progressing; the keeper catches up when the pen loads", r.status)
  mia.program = {name = "NPCFarm"}
  r = row("Mia"); chk("field unloaded: crops progress and the farmer catches up without King", r.kind == "working"
    and r.status == "off-screen progress: crops keep growing; the farmer catches up when the field loads", r.status)
  mia.baseWait = nil
  mia.st, mia.workstation, mia.program, mia.jobBack = "reloading", {}, {name = "NPCRoutine"}, {name = "NPCWork"}
  r = row("Mia"); chk("eating or sleeping: resting", r.kind == "resting" and r.status == "resting: eating or sleeping", r.status)
  mia.program, mia.downed = {name = "NPCWork"}, true
  r = row("Mia"); chk("downed: unwell", r.kind == "unwell" and r.status == "unwell: downed", r.status)
  mia.downed = nil
  r = row("Charles"); chk("starving: unwell", r.kind == "unwell" and r.status == "unwell: starving", r.status)
  -- 75's own words: its idle never hides a job; an older "short" is needs you
  EmpireCrewWork.statusOf = function(b) if b.npcUid == "u-hal" then return "Out scavenging", "idle" end
    if b.npcUid == "u-mia" then return "short of brass", "short" end end
  chk("75 says idle for a member at work: still working", row("Hal").kind == "working" and row("Hal").status == "Out scavenging")
  chk("75's short: needs you", row("Mia").kind == "needs")
  EmpireCrewWork.statusOf = nil
  -- a short stage never hides a member at work; it names what a waiting one needs
  local chains = {{label = "G", stages = {{name = "Powder", workers = {"Mia"}, short = "needs a furnace"}}}}
  mia.prodJob = {name = "5.56x45mm (Marz)"}
  local info = Em.memberInfo(row("Mia"), chains)
  chk("a member at work stays working with a short stage", info.kind == "working", info.text)
  mia.prodJob, mia.prodPause = nil, "nomats"
  info = Em.memberInfo(row("Mia"), chains)
  chk("a waiting member: needs you, what the stage needs", info.kind == "needs" and info.text == "Needs you: a furnace", info.text)
  -- the header: only the parts there are
  local h = Em.headerLines(Em.totals({{kind = "working"}, {kind = "working"}, {kind = "done"}}))
  chk("header: no empty parts", h == "Crew 3:  2 working,  1 done for today", h)
  return bad
end
local sb = statusCases()
expect("S every status path means what King thinks", #sb == 0, table.concat(sb, " | "))
local function probeStatus(src)
  local saved = SRC
  SRC = src
  local ok, res = pcall(function() return #statusCases() == 0 end)
  SRC = saved
  return ok and res
end

-- ===================== N. out of range: the card keeps everything, orders wait (1 Dec 2026) =====================
local function awayCases()
  reset()
  local Em = EmpireCrewEconomy
  local bad = {}
  local function chk(name, c, d) if not c then bad[#bad + 1] = name .. (d ~= nil and (" -- " .. tostring(d)) or "") end end
  local function row(nm) for _, r in ipairs(Em.workerRows()) do if r.name == nm then return r end end return {} end
  PX, PY = 100, 0
  md.TrueCompanionsRoster = {["u-zoe"] = {post = {x = 167, y = -67, z = 0}, brain = zoe}}
  -- seen once while loaded: the last status and wellbeing are kept
  crew[5].z = z(zoe); zoe.prodJob = {name = "Soup"}; wb["u-zoe"] = {0.8, "fed, rested"}
  Em.workerRows()
  crew[5].z = nil; wb["u-zoe"] = nil; zoe.prodJob = nil
  local r = row("Zoe")
  chk("where: from their post", r.where == "Out of range, 95 tiles north-east of you", r.where)
  chk("the status word", r.status == "out of range" and r.kind == "away", r.status)
  chk("the last status they had", r.lastText == "Working: Soup, today", r.lastText)
  chk("wellbeing from the last reading", r.wellbeing == 0.8 and r.why == "fed, rested", r.wellbeing)
  chk("the tip", r.tip == Em.RANGE_TIP)
  local h = Em.headerLines(Em.totals(Em.workerRows()))
  chk("header: out of range", h:find("1 out of range", 1, true) ~= nil and not h:find("away", 1, true), h)
  -- near their post and still not back after 30 s: missing
  PX, PY = 160, -60
  r = row("Zoe"); chk("near, just now: not missing yet", not r.missing)
  NOW = NOW + 31000
  r = row("Zoe"); chk("near for 31 s: missing", r.missing == true and r.where == Em.MISSING, r.where)
  -- orders wait in a queue
  local okq, mq = Em.assign(PLAYER, "u-zoe", "hunting")
  chk("Assign queues", okq == true and mq == "Queued for when Zoe is back in range: Hunting", mq)
  Em.setTarget("u-zoe", "Soup", 3)
  Em.assign(PLAYER, "u-zoe", "cooking")
  chk("a new job replaces the queued one", Em.queuedText("u-zoe") == "keep 3 Soup, Cooking", Em.queuedText("u-zoe"))
  chk("nothing written into the roster", zoe.prodPlan == nil and #assignCalls == 0)
  local info = Em.memberInfo(row("Zoe"), {})
  chk("the card: missing, last seen, queued", info.kind == "missing" and info.queued == "Queued: keep 3 Soup, Cooking (when back in range)"
    and info.last == "Working: Soup, today", tostring(info.queued))
  -- back in range: applied on the ten-minute tick, one console line
  crew[5].z = z(zoe)
  fire("EveryTenMinutes")
  chk("applied when back: the keep and the job", zoe.prodPlan and zoe.prodPlan[1] and zoe.prodPlan[1].name == "Soup"
    and assignCalls[1] and assignCalls[1].key == "cooking" and assignCalls[1].z == crew[5].z)
  chk("one console line", lastLine("Zoe is back in range; queued orders:") ~= nil)
  chk("the queue is empty", Em.queuedText("u-zoe") == nil)
  crew[5].z = nil
  for i = 1, 12 do Em.setTarget("u-zoe", "L" .. i, i) end
  local okF, mF = Em.setTarget("u-zoe", "L13", 1)
  chk("a full queue: said", okF == false and mF == "the queue for Zoe is full", mF)
  return bad
end
local ab = awayCases()
expect("N an out-of-range member never looks gone, and orders wait", #ab == 0, table.concat(ab, " | "))
local function probeAway(src)
  local saved = SRC
  SRC = src
  local ok, res = pcall(function() return #awayCases() == 0 end)
  SRC = saved
  return ok and res
end

-- ===================== Q. the Economy tab: what goes in, what comes out, a row a chain (1 Dec 2026) =====================
-- King: "right now economy UI stil shows useless shitlike lollipop being consumed used up in2 days... like just have a
-- what goes into the pipeline and what comes out... make things simple and clear".
local function flowCases()
  reset()
  local Em = EmpireCrewEconomy
  local bad = {}
  local function chk(name, c, d) if not c then bad[#bad + 1] = name .. (d ~= nil and (" -- " .. tostring(d)) or "") end end
  -- food in the base: only what the crew eat (NPC Crew's own food rules)
  local function piece(ft, cooked) local f = food(ft); f.isCooked = function() return cooked end; return f end
  local cooked = false
  local function cont() return {getFirstTypeRecurse = function(_, ft) return piece(ft, cooked) end} end
  EmpireBaseCache = {peek = function() return {byType = {["Base.CannedBeans"] = {count = 14, containers = {cont()}},
    ["Base.Lollipop"] = {count = 5, containers = {cont()}}, ["Base.Worm"] = {count = 3, containers = {cont()}},
    ["Base.Steak"] = {count = 2, containers = {cont()}}, ["Base.Nails"] = {count = 50, containers = {{getFirstTypeRecurse =
      function(_, ft) return {class = "Item"} end}}}}} end}
  EmpireBaseCache.getNear = EmpireBaseCache.peek
  BanditsNPC.FoodRules = {OwnerKey = function() return "_sp" end,
    FixedReason = function(ft) return ft == "Base.Worm" and "bait" or nil end,
    IsMarked = function(key, ft) return key == "_sp" and ft == "Base.Lollipop" end,
    RawOnlyCooked = function(ft) return ft == "Base.Steak" end}
  chk("food the crew eat: no bait, no kind you marked, nothing raw that must be cooked", Em.foodStock(true) == 14, Em.foodStock(true))
  cooked = true
  chk("... a cooked steak counts", Em.foodStock(true) == 16, Em.foodStock(true))
  BanditsNPC.FoodRules = nil
  chk("... without NPC Crew's rules, any food", Em.foodStock(true) == 24, Em.foodStock(true))
  -- the Stock tab has no row per kind of food
  local sr = Em.stockRows(nil, {outputs = {}, inputs = {{kind = "food", ft = "Base.Lollipop", label = "Lollipop", avg = 2},
    {kind = "water", ft = "water", label = "Water (litres)", avg = 4}, {kind = "material", ft = "Base.Nails", label = "Nails", avg = 1}}})
  chk("the Stock tab: materials, never a lollipop", #sr == 1 and sr[1].label == "Nails", #sr)
  -- the chains as 75 gives them
  local function st(key, label, kind, o)
    local x = {key = key, label = label, kind = kind}
    for k, v in pairs(o or {}) do x[k] = v end
    return x
  end
  local chains = Em.cleanChains({
    {key = "nitre", label = "Nitre", stages = {
      st("dung", "Animal dung", "loot", {usedPerDay = 4, stock = 12}),
      st("beds", "Nitre beds", "station", {stations = {label = "Nitre bed", count = 2}}),
      st("fertilizer", "Fertilizer (uses)", "loot", {usedPerDay = 1}),
      st("filterpaper", "Filter paper", "good", {madePerDay = 1, usedPerDay = 1}),
      st("nitre", "Nitre", "work", {madePerDay = 2, usedPerDay = 2, workers = {"Ruby"}})}},
    {key = "paper", label = "Paper", stages = {
      st("loot:paper", "Books, magazines, paper", "loot", {usedPerDay = 3}),
      st("filterpaper", "Filter paper", "work", {madePerDay = 1, usedPerDay = 1, workers = {"Ruby"}})}},
    {key = "powder", label = "Gunpowder", bottleneck = "kiln", stages = {
      st("nitre", "Nitre", "good", {madePerDay = 2, usedPerDay = 2}),
      st("kiln", "Charcoal kiln", "station", {stations = {label = "Charcoal pit or kiln", count = 0},
        short = "needs a charcoal pit or kiln in the base"}),
      st("charcoal", "Charcoal", "work", {}),
      st("grains", "Gunpowder (grains)", "work", {madePerDay = 1, usedPerDay = 0.5, workers = {"Mia"}})}},
    {key = "ammo", label = "Ammunition", stages = {
      st("grains", "Gunpowder (grains)", "good", {madePerDay = 1, usedPerDay = 0.5}),
      st("scrap", "Scrap metal", "good", {usedPerDay = 4}),
      st("rounds", "Rounds", "work", {madePerDay = 40, workers = {"Mia"}})}},
    {key = "build", label = "Building materials", bottleneck = "logs", advice = "Bring logs.", stages = {
      st("logs", "Logs", "loot", {stock = 0}),
      st("planks", "Planks", "work", {workers = {"Sam"}})}},
  })
  local W = EmpireCrewWork
  W.today = function() return 10 end
  W.pipeData = function() return {led = {[10] = {rounds = {m = 12, u = 0}, dung = {m = 0, u = 1}}}} end
  local fl = Em.flow(chains, {food = {avg = 3.5, today = 1, stock = 14, daysLeft = 4}, water = {avg = 4, today = 2}})
  chk("food: one line, meals a day and days left", fl.food.perDay == 3.5 and fl.food.today == 1 and fl.food.daysLeft == 4)
  chk("water: one line", fl.water.perDay == 4 and fl.water.today == 2)
  local mt = {}
  for _, m in ipairs(fl.mats) do
    local it = {}
    for _, i in ipairs(m.items) do it[#it + 1] = i.label .. " " .. i.perDay end
    mt[#mt + 1] = m.label .. ": " .. table.concat(it, ", ")
  end
  chk("in: what no step makes, one line a chain", table.concat(mt, " | ")
    == "Nitre: Animal dung 4, Fertilizer 1 | Paper: Books 3 | Ammunition: Scrap metal 4 | Building materials: Logs 0",
    table.concat(mt, " | "))
  chk("in: today from 75's ledger", fl.mats[1].items[1].today == 1, fl.mats[1].items[1].today)
  local ot = {}
  for _, o in ipairs(fl.out) do ot[#ot + 1] = o.label .. " " .. o.perDay end
  chk("out: made and not used up, and a chain's last good", table.concat(ot, ", ") == "Gunpowder 0.5, Rounds 40, Planks 0",
    table.concat(ot, ", "))
  chk("out: today", fl.out[2].today == 12, fl.out[2].today)
  -- the same good from two steps: one line, added up
  local twice = Em.flow({{key = "a", label = "A", stages = {st("p1", "Planks", "work", {madePerDay = 3})}},
    {key = "b", label = "B", stages = {st("p2", "Planks", "work", {madePerDay = 2})}}}, {})
  chk("out: one line a product, added up", #twice.out == 1 and twice.out[1].perDay == 5, #twice.out)
  -- with no chains: the books
  local fb = Em.flow(nil, {inputs = {{kind = "food", ft = "Base.Lollipop", label = "Lollipop", avg = 2},
    {kind = "material", ft = "Base.RippedSheets", label = "Ripped Sheets", avg = 2, today = 1}},
    outputs = {{ft = "Base.Bandage", label = "Bandage", avg = 4, today = 3, trade = "Medicine"}}})
  chk("no chains: the materials as one line, no food", #fb.mats == 1 and #fb.mats[1].items == 1 and fb.mats[1].items[1].perDay == 2)
  chk("no chains: each good made", #fb.out == 1 and fb.out[1].perDay == 4 and fb.out[1].today == 3)
  -- a row a chain: rates, the slowest link and why, the button
  local rows = {{uid = "u-hal", name = "Hal", jobKey = "forest"}}
  local stepAsk = {}
  EmpireCrewJobs.baseStep = function(player, job, setup)
    stepAsk[#stepAsk + 1] = tostring(job) .. "/" .. tostring(setup)
    return {key = job or setup, label = (job == "forest") and "Draw a forest area" or "Open the Animals tab",
      run = function() return true, "opened" end}, "draw a forest zone"
  end
  local cr = Em.chainRows(chains, rows, PLAYER)
  local function nodes(r) local t = {}; for _, n in ipairs(r.nodes) do t[#t + 1] = n.label .. " " .. n.value end; return table.concat(t, " > ") end
  chk("a chain row: each step and its rate", nodes(cr[1]) == "Animal dung 4 > Nitre beds x2 > Fertilizer 1 > Filter paper 1 > Nitre 2",
    nodes(cr[1]))
  chk("a running chain has no slowest link", cr[1].slow == nil and cr[1].fix == nil)
  chk("the slowest link: 75's bottleneck, its reason", cr[3].slow == 2 and cr[3].nodes[2].slow == true
    and cr[3].why == "Needs a charcoal pit or kiln in the base", cr[3].why)
  chk("a missing station reads none, in red", cr[3].nodes[2].value == "none" and cr[3].nodes[2].tone == "bad")
  chk("a step nobody works reads no one", cr[3].nodes[3].value == "no one" and cr[3].nodes[3].tone == "warn")
  chk("a station to build: no button", cr[3].fix == nil)
  chk("logs with a forester: mark trees to clear", cr[5].fix and cr[5].fix.label == "Draw a forest area" and cr[5].fix.uid == "u-hal"
    and cr[5].why == "No trees marked to clear: Hal has nowhere to cut logs", cr[5].why)
  EmpireCrewJobs.baseStep = function(player, job, setup) stepAsk[#stepAsk + 1] = tostring(job) .. "/" .. tostring(setup); return nil end
  cr = Em.chainRows(chains, rows, PLAYER)
  chk("... the base has one: no button, 75's words", cr[5].fix == nil and cr[5].why == "Bring logs", cr[5].why)
  EmpireCrewPlanner = {open = function(p) EmpireCrewPlanner.opened = p end}
  cr = Em.chainRows(chains, {}, PLAYER)
  chk("logs and no forester: the planner", cr[5].fix and cr[5].fix.label == "Best jobs" and cr[5].why == "No forester: nobody cuts logs", cr[5].why)
  EmpireCrewPlanner = nil
  cr = Em.chainRows(chains, {}, PLAYER)
  chk("... no planner: no button, 75's words", cr[5].fix == nil and cr[5].why == "Bring logs", cr[5].why)
  -- a step nobody works holds a chain up; dung opens the Animals tab
  local c2 = Em.cleanChains({{key = "x", label = "X", stages = {st("a", "A", "loot", {usedPerDay = 1}), st("b", "B", "work", {})}},
    {key = "n", label = "N", bottleneck = "dung", advice = "Nitre is the limit: the nitre beds need animal dung.",
     stages = {st("dung", "Animal dung", "loot", {})}}})
  EmpireCrewJobs.baseStep = function(player, job, setup)
    if setup == "animals" then return {key = "animals", label = "Open the Animals tab", run = function() return true end} end
    return nil
  end
  EmpireCrewPlanner = {open = function(p) EmpireCrewPlanner.opened = p end}
  local cr2 = Em.chainRows(c2, {}, PLAYER)
  chk("nobody works a step: it is the slowest link, the planner's button", cr2[1].slow == 2 and cr2[1].why == "No one works it"
    and cr2[1].fix and cr2[1].fix.label == "Best jobs", cr2[1].why)
  chk("dung: the Animals tab", cr2[2].fix and cr2[2].fix.label == "Open the Animals tab" and cr2[2].why == "Nitre is the limit", cr2[2].why)
  local okP, msgP = Em.runStep(PLAYER, cr2[1].fix)
  chk("the planner's button opens it", okP == true and EmpireCrewPlanner.opened == PLAYER, msgP)
  EmpireCrewPlanner = nil
  local fbc = Em.chainRows({{key = "t", label = "Reloading", fallback = true, stages = {{key = "t|work", label = "Daily work", kind = "work", workers = {}}}}}, {})
  chk("with no chains: no slowest link", fbc[1].slow == nil)
  chk("a trade with nobody on it starts with No one", fbc[1].nodes[1].label == "No one" and fbc[1].nodes[1].value == "", fbc[1].nodes[1].label)
  local fb2 = Em.chainRows({{key = "t", label = "Reloading", fallback = true, stages = {{key = "t|work", label = "Daily work", kind = "work",
    workers = {"Mia", "Lucy"}}, {key = "556", label = "5.56 rounds", kind = "good", madePerDay = 36}}}}, {})
  chk("a trade starts with who works it, then what it makes", nodes(fb2[1]) == "Mia +1  > 5.56 rounds 36", nodes(fb2[1]))
  -- the steps run: a member's through runSetup (their body), the base's with none, its later answer to the tab
  local gotZ, shown = "unset", nil
  Em.showStep = function(p, ok, msg) shown = {ok, msg} end
  local okM = Em.runStep(PLAYER, {uid = "u-mia", run = function(p, zz, done) gotZ = zz; return true, "drag it" end})
  chk("a member's step gets their body", okM == true and gotZ == crew[1].z)
  local okB, mB = Em.runStep(PLAYER, {run = function(p, zz, done) gotZ = zz; done(true, "Fishing area drawn."); return true, "drag" end})
  chk("the base's step: no body, the answer shown on the tab", okB == true and mB == "drag" and gotZ == nil and shown and shown[2] == "Fishing area drawn.")
  local okE, mE = Em.runStep(PLAYER, {run = function() error("boom") end})
  chk("a step that breaks: said, no error", okE == false and mE:find("didn't open", 1, true) ~= nil, mE)
  return bad
end
local qb = flowCases()
expect("Q the Economy tab: food and water one line each, in and out per day, a row a chain", #qb == 0, table.concat(qb, " | "))
local function probeFlow(src)
  local saved = SRC
  SRC = src
  local ok, res = pcall(function() return #flowCases() == 0 end)
  SRC = saved
  return ok and res
end

-- ===================== U. the food line says why it is low (1 Dec 2026) =====================
-- King: "it just doesnt look sright beacuse right now wit like over a dozen crew its showing consuming0.8 food a day".
-- NPC Crew's own numbers (3.14.93.1): hunger 1.2 a game hour x NeedsRateMult (shared/BanditsNPCNeeds.lua:34, :481), a meal
-- at GetCritical() 70 (shared/BanditsNPCRoutine.lua:685), and no hunger without a body (BodySeen). The books now note who
-- is near you every game hour, and the food line says so.
local function foodCases(src, src2, report)
  local keepSO = getSandboxOptions
  local function needs(N) BanditsNPC.Needs = N or {Rate = {hunger = 1.2}, GetCritical = function() return 70 end} end
  local function crewOf(nn, nearN)
    local list = {}
    for i = 1, nn do
      local b = {npcUid = "u-c" .. i, fullname = "Crew " .. i, program = {name = "NPCWork"}}
      list[i] = {b = b, z = (i <= nearN) and z(b) or nil}
    end
    return list
  end
  local Em
  local function sampleDay(k, hrs, meals, awayMeals)
    DAY = k
    for _ = 1, hrs do Em.noteHour() end
    for _ = 1, meals do Em.noteAte(nil, "Base.CannedBeans") end
    for _ = 1, (awayMeals or 0) do Em.noteAte(nil, "Base.CannedBeans", true) end
  end
  local function hasShe(s) s = " " .. tostring(s) .. " "; return s:find("[^%a][Ss]he[^%a]") or s:find("[^%a][Hh]ers?[^%a]") end
  local ok, err = pcall(function()
    -- 1. NPC Crew's hunger as numbers
    reset(src, src2)
    Em = EmpireCrewEconomy
    report("no NPC Crew needs: no model, no words", Em.hungerModel() == nil and Em.foodWords({near = 0.2}, 14) == "")
    needs()
    local m = Em.hungerModel()
    report("the default: 1.2 a game hour, a meal at 70, about every 2.4 days", m and near(m.perDay, 1.2 * 24 / 70)
      and near(m.every, 70 / 28.8) and m.mult == 1 and Em.fmt1(m.every) == "2.4", m and m.every)
    getSandboxOptions = function() return {getOptionByName = function(_, nm)
      if nm == "BanditsNPC.NeedsRateMult" then return {getValue = function() return 0.5 end} end end} end
    m = Em.hungerModel()
    report("the live sandbox NeedsRateMult (0.5): every 4.9 days", m and m.mult == 0.5 and Em.fmt1(m.every) == "4.9", m and m.every)
    BanditsNPC.OptStore = function() return {NeedsRateMult = 2} end
    m = Em.hungerModel()
    report("a world rule in NPC Crew's OptStore wins (2): every 1.2 days", m and m.mult == 2 and Em.fmt1(m.every) == "1.2", m and m.mult)
    BanditsNPC.OptStore = function() return {NeedsRateMult = 9} end
    report("NeedsRateMult kept to 0..5 like NPC Crew", Em.hungerModel().mult == 5)
    BanditsNPC.OptStore = function() return {NeedsRateMult = 0} end
    m = Em.hungerModel()
    report("NeedsRateMult 0: no meals, no 'every'", m.perDay == 0 and m.every == nil)
    report("... the reason says the needs are off", Em.foodWhy({model = m, near = 0.9}) == "NPC Crew's needs are off"
      and Em.foodWords({model = m}, 14):find("switched off", 1, true) == 22, Em.foodWords({model = m}, 14))
    BanditsNPC.OptStore = nil
    getSandboxOptions = keepSO

    -- 2. the hourly sample: who is near you (Squad.Collect: a body that is not away), from the hourly hook
    reset(src, src2)
    Em = EmpireCrewEconomy
    needs()
    fire("EveryHours")
    local r = Em.state().days["10"]
    report("the hourly hook samples the crew: 6 on the roster, 5 near you (Zoe is out of range)", r.hrs == 1 and r.crewH == 6
      and r.nearH == 5, tostring(r.hrs) .. "/" .. tostring(r.crewH) .. "/" .. tostring(r.nearH))
    report("... and says NPC Crew's hunger once", lastLine("NPC Crew hunger:") == "[EmpireCrewEconomy] NPC Crew hunger: 1.2 a game hour"
      .. " x NeedsRateMult 1, a meal at 70: each member near you eats about once every 2.4 days; 5 of 6 crew near you this hour",
      lastLine("NPC Crew hunger:"))
    fire("EveryHours")
    local said = 0
    for _, l in ipairs(lines) do if l:find("NPC Crew hunger:", 1, true) then said = said + 1 end end
    report("... once a session, not every hour", said == 1 and Em.state().days["10"].hrs == 2, said)
    mp = true
    report("multiplayer: no sample", Em.noteHour() == false and Em.state().days["10"].hrs == 2)
    mp = false
    local keepQ = BanditsNPC.Squad
    BanditsNPC.Squad = {Collect = function() error("squad broke") end}
    report("a broken crew list: no sample, no error", Em.noteHour() == false and pcall(fire, "EveryHours")
      and Em.state().days["10"].hrs == 2)
    BanditsNPC.Squad = keepQ

    -- 3. King's case: 14 crew, 3 of them near you; a part day (the first), six whole days, today so far
    reset(src, src2)
    Em = EmpireCrewEconomy
    needs()
    crew = crewOf(14, 3)
    sampleDay(3, 5, 3)
    for k = 4, 9 do sampleDay(k, 24, (k == 6) and 2 or 1) end
    sampleDay(10, 6, 0)
    local ec = Em.economy(7)
    local f = ec.food
    report("the meals a day stay what was eaten: 10 in 7 days", ec.days == 7 and near(f.avg, 10 / 7), f.avg)
    report("crew near you 3 of 14 of the time", near(f.near, 3 / 14), f.near)
    report("meals a day each near you, over the whole days only: 7 / (6 days x 3)", near(f.each, 7 / 18), f.each)
    report("no catch-up meals", f.away == 0)
    report("the short reason", Em.foodWhy(f) == "crew near you 21% of the time", Em.foodWhy(f))
    local _, hf = Em.headerLines(Em.totals(Em.workerRows(), ec))
    report("the header food line says it", hf == "Food: 0 meals today, 1.4 a day (7-day; crew near you 21% of the time),  14 food"
      .. " items in storage = about 9.8 days", hf)
    local words = Em.foodWords(f, 14)
    report("the hover says it in full", words == "The crew only get hungry while near you: NPC Crew stops a member's hunger while"
      .. " out of range. This week they were near you 21% of the time. Near you, each eats about once every 2.4 days (measured:"
      .. " 0.4 meals a day each). All 14 at home eat about 5.4 meals a day; the food in the base lasts about 2.6 days with"
      .. " everyone home.", words)
    report("player text never says she or her", not hasShe(words) and not hasShe(Em.foodWhy(f)) and not hasShe(hf))
    local fl = Em.flow(nil, ec)
    report("the Economy tab's food line carries the reason", near(fl.food.near, 3 / 14) and near(fl.food.each, 7 / 18)
      and fl.food.away == 0 and fl.food.model and Em.foodWhy(fl.food) == "crew near you 21% of the time")
    -- catch-up meals (charged for time out of range) count as meals, not as meals near you, and the reason goes
    DAY = 7; Em.noteAte(nil, "Base.CannedBeans", true); Em.noteAte(nil, "Base.CannedBeans", true); DAY = 10
    ec = Em.economy(7)
    f = ec.food
    report("catch-up meals: booked as meals, left out of meals each", near(f.avg, 12 / 7) and near(f.each, 7 / 18) and f.away == 2,
      tostring(f.avg) .. " " .. tostring(f.each))
    words = Em.foodWords(f, 14)
    report("catch-up meals booked: no 'out of range' reason", Em.foodWhy(f) == nil and not words:find("only get hungry", 1, true)
      and words:find("All 14 at home eat about 5.4 meals a day", 1, true) ~= nil, words)
    -- the whole crew near you: no reason
    reset(src, src2)
    Em = EmpireCrewEconomy
    needs()
    crew = crewOf(14, 14)
    for k = 4, 9 do sampleDay(k, 24, 6) end
    DAY = 10
    f = Em.economy(7).food
    report("all near you: no short reason; each 6 / 14", Em.foodWhy(f) == nil and near(f.near, 1) and near(f.each, 6 / 14), f.each)
    report("... before a whole day sampled: NPC Crew's own rate", Em.foodWords({model = Em.hungerModel()}, 14) == "The crew only get"
      .. " hungry while near you: NPC Crew stops a member's hunger while out of range. Near you, each eats about once every 2.4"
      .. " days. All 14 at home eat about 5.8 meals a day.", Em.foodWords({model = Em.hungerModel()}, 14))

    -- 4. the window: the Food lasts tile and the Economy tab's food line
    reset(src, src2)
    Em = EmpireCrewEconomy
    needs()
    seedBooks()
    crew[2].z, crew[3].z, crew[4].z = nil, nil, nil   -- Ruby, Charles and Hal out of range: 2 of 6 near you
    for k = 8, 9 do DAY = k; for _ = 1, 24 do Em.noteHour() end end
    DAY = 10
    drawn = {}
    getPlayerScreenWidth = function() return 1920 end   -- a 1920 x 1080 screen: the window at its widest, two columns
    getPlayerScreenHeight = function() return 1080 end
    Em.open(PLAYER)
    getPlayerScreenWidth, getPlayerScreenHeight = nil, nil
    local wn = Em.UI.instance
    local tl = Em.UI.tiles(wn.data)
    report("the Food lasts tile's hover says why", tl[2].tip:find("This week they were near you 33% of the time.", 1, true) ~= nil
      and tl[2].tip:find("All 6 at home eat about", 1, true) ~= nil, tl[2].tip)
    clickHit(wn.tabStrip, "tab", "production")
    drawn = {}
    wn.prodView:render()
    report("the Economy tab's top line: the food reason on it", drew("Food: crew near you 33% of the time.") ~= nil, table.concat(drawn, " | "))
    report("... and in its hover", tipHas(wn.prodView, "This week they were near you 33% of the time.") ~= nil)
    wn:close()
  end)
  getSandboxOptions = keepSO
  getPlayerScreenWidth, getPlayerScreenHeight = nil, nil
  BanditsNPC.OptStore = nil
  if not ok then report("the food scene runs", false, err) end
end
foodCases(SRC, SRC2, function(name, c, d) expect("U " .. name, c, d) end)
local function probeFood(src, src2)
  local bad = 0
  local ok = pcall(foodCases, src, src2, function(_, c) if not c then bad = bad + 1 end end)
  return ok and bad == 0
end

-- ===================== K. mutations =====================
local function probe(src, src2)
  local ok, res = pcall(function()
    reset(src, src2)
    local Em = EmpireCrewEconomy
    local Rr = BanditsNPC.Routine
    local mz2 = z(mia)
    Rr.EatFromContainer({refuse = true, items = {}}, mz2)
    Rr.EatFromContainer({items = {food("Base.Soup")}}, mz2)
    Rr.EatFromContainer({silent = true}, mz2)
    BanditsNPC.Storage.TellServerRemoved({}, food("Base.Nails"))
    local d = Em.state().days["10"]
    if not (d.ate["Base.Soup"] == 1 and d.ate["?"] == 1 and d.ate["Base.Nails"] == nil and Em._eat == nil) then return false end
    seedBooks()
    local e = Em.economy(7)
    if not (near(e.inputs[1].avg, 2.5) and near(e.food.daysLeft, 14 / 3.5)) then return false end
    assignCalls = {}
    Em.assign(PLAYER, "u-mia", "hunting")
    if not (assignCalls[1] and assignCalls[1].z == crew[1].z) then return false end
    Em.open(PLAYER)
    local wn = Em.UI.instance
    local c0 = collectCalls
    NOW = NOW + 1500
    wn:update()
    if collectCalls ~= c0 then return false end
    GAMEH = GAMEH + 3 / 60
    wn:update()
    if collectCalls == c0 then return false end
    local c1 = collectCalls
    wn:showTab("stock")
    if collectCalls == c1 then return false end
    wn:close()
    return true
  end)
  return ok and res
end
expect("K the mutation probe passes on the real source", probe(SRC) == true)
-- the stock probe: section L's scene in one go
local function probeStock(src)
  local ok, res = pcall(function()
    reset(src)
    local Em = EmpireCrewEconomy
    local cb, fz, ik, fc, nb = box("1:0:0:1"), box("2:0:0:1"), box("3:0:0:1"), box("4:0:0:1"), box("5:0:0:1")
    bins({["1:0:0:1"] = "bin"}, {intake = "3:0:0:1", fishCrate = "4:0:0:1"})
    index({["SWMG.556x45_Bullet"] = {count = 157, containers = {cb, fz, ik, fc}, seenC = {[cb] = 120, [fz] = 30, [ik] = 5, [fc] = 2}},
      ["Base.Venison"] = {count = 9, containers = {fz}, seenC = {[fz] = 9}},
      ["ammomaker.Nitre"] = {count = 17, containers = {cb, nb}, seenC = {[cb] = 10, [nb] = 7}},
      ["ammomaker.GunPowderGrains"] = {count = 3, containers = {nb}, seenC = {[nb] = 3}}})
    if Em.planRows("u-mia")[1].have ~= 150 then return false end
    stock["Base.Venison"] = 4
    local r = Em.stockRows(nil, {outputs = {{ft = "Base.Venison", label = "Venison", avg = 2}}, inputs = {}}, Em.baseIndex(),
      {site = SITE, z = crew[1].z})
    if not (r[1] and r[1].stock == 13) then return false end
    local W = EmpireCrewWork
    W.pipelinesOn = function() return true end
    W.contKey = function(c) local ad = c.ad; return ad and (ad.x .. ":0:0:1") or nil end
    W._bc = {k = {zone = {}, list = {{key = "1:0:0:1"}}}}
    W.goodOf = function(key)
      if key == "grains" then return {{ft = "ammomaker.GunPowderGrains", per = 1, uses = true}} end
      return {{ft = "ammomaker.Nitre", per = 1, uses = false}}
    end
    W.chainStatus = function() return {{key = "g", label = "G", stages = {{key = "nitre", label = "Nitre", kind = "good", stock = 10},
      {key = "grains", label = "Grains", kind = "good", stock = 40}}}} end
    local ch = Em.chains(PLAYER)
    return ch ~= nil and ch[1].stages[1].stock == 17 and ch[1].stages[2].stock == 40
  end)
  return ok and res
end
expect("K the stock probe passes on the real source", probeStock(SRC) == true)
expect("K the status probe passes on the real source", probeStatus(SRC) == true)
expect("K the out-of-range probe passes on the real source", probeAway(SRC) == true)
expect("K the Economy tab probe passes on the real source", probeFlow(SRC) == true)
expect("K the food-reason probe passes on the real source", probeFood(SRC, SRC2) == true)
local MUTANTS = {
  {"a refused meal is booked", "        if ate(r1) then\n", "        if true then\n"},
  {"a meal whose item wasn't seen goes uncounted", 'if #ctx.fts == 0 then M.noteAte(b, "?") end', ""},
  {"the eating context stays open", "        M._eat = prev\n        if not ok", "        if not ok"},
  {"the average over the window, not the days on the books", "return (tonumber(v) or 0) / nd end", "return (tonumber(v) or 0) / days end"},
  {"assign hands 63 the brain, not her body", "pcall(J.assignOne, player, z, key)", "pcall(J.assignOne, player, b, key)"},
  {"the window reads its data every frame", "return gm - win.lastGm >= CFG.REFRESH_MIN or gm < win.lastGm", "return true", 2},
  {"a tab switch shows stale data", "if opening then self:rebuild() else self:refresh(false) end", "self:rebuild()", 2},
  {"a box both counts see is counted twice", "if not (k and seen[k]) then", "if true then", 3},
  {"the drop crates are not NPC Crew's", '{ "intake", "fishCrate", "yieldCrate" }', '{ "yieldCrate" }', 3},
  {"her line's stock is NPC Crew's alone", "row.have = M.inStock(r.output, site, z, M.baseIndex())",
   "row.have = M.inStock(r.output, site, z, nil)", 3},
  {"the Stock tab ignores the crew base", "if type(at) == \"table\" and at.site then", "if false then", 3},
  {"the chain stages read only 75's boxes", "local okB, err = pcall(addBaseStock, list)", "local okB, err = true, nil", 3},
  {"a drainable is counted by the item", "if a.uses then plain = false elseif", "if false then elseif", 3},
  {"a finished day shows as idle", 'workdone   = { "done",', 'workdone   = { "idle",', 4},
  {"a relaxing member with a trade has no job", 'elseif st then\n        s, k = "needs you: not at their bench", "needs"',
   'elseif false then\n        s, k = "needs you: not at their bench", "needs"', 4},
  {"the pause read only at the bench", "    elseif ps then s, k = ps, pk\n", "    elseif false then s, k = ps, pk\n", 4},
  {"work days off without its button", 'if k == "needs" and pause == "workoff" then row.fix = workDaysOn() end', "", 4},
  {"done for today left out of the header", '{ "done", " done for today" }, ', "", 4},
  {"a short stage hides a member at work", '(kind == "needs" or (kind == "idle" and row.st))',
   '(kind == "needs" or kind == "working" or (kind == "idle" and row.st))', 4},
  {"75's idle hides a job", 'if KIND_OK[kind] and not (kind == "idle" and row.kind ~= "idle") then', "if KIND_OK[kind] then", 4},
  {"an unknown pause code shows as working", 'return "needs you: " .. word, "needs"', 'return word, "working"', 4},
  {"out of range with no direction", 'return ns .. "-" .. ew', "return ns", 5},
  {"missing right away", "now - AWAY[uid] >= CFG.MISSING_MS", "true", 5},
  {"no snapshot while loaded", "d.last[uid] = { status = row.status", "d.last.x = { status = row.status", 5},
  {"an order for a member out of range written straight in", 'if not z then return enqueue(uid, tostring(b.fullname or "This crew member"), { op = "keep"',
   'if false then return enqueue(uid, tostring(b.fullname or "This crew member"), { op = "keep"', 5},
  {"queued orders never go out", "if q and e.zombie and not e.away then", "if false then", 5},
  {"a new job queued beside the old one", '(op.op == "job" or (op.op == "keep" and o.name == op.name))', '(op.op == "keep" and o.name == op.name)', 5},
  {"a kind of food the player marked counts", "if not opens then yes = false; return end",
   "if not opens then yes = true; return end", 6},
  {"raw meat counts as food", "if not (it and it:isCooked()) then yes = false end", "", 6},
  {"a good from two steps on two lines", "local same = outBy[o.label]", "local same = nil", 6},
  {"a row per kind of food in the Stock tab", 'if e.kind == "material" and e.ft ~= "?" then', 'if e.kind ~= "water" and e.ft ~= "?" then', 6},
  {"a good a step makes counts as going in", '(s.kind == "loot" or (s.kind == "good" and not made[s.key]))', '(s.kind == "loot" or s.kind == "good")', 6},
  {"a good the chains use up comes out", "if net > 0.05 or (i == lastWork and not taken[s.key]) then", "if net > 0.05 or i == lastWork then", 6},
  {"no today from the ledger", "r = type(day) == \"table\" and day[key] or nil", "r = nil", 6},
  {"the slowest link not marked", "            r.nodes[slow].slow = true\n", "", 6},
  {"a step nobody works never holds a chain up", "if not slow and idle and not r.fallback then slow = idle end", "", 6},
  {"the forest step for nobody", "if a then a.uid = r.uid; return a,", "if a then return a,", 6},
  {"a missing station reads as a count", '(k > 0) and ("x" .. floor(k)) or "none"', '"x" .. floor(k)', 6},
  {"a member's step runs without them", "    if nxt.uid then return M.runSetup(player, nxt.uid, nxt) end\n", "", 6},
  {"the base step's answer never reaches the tab", "pcall(M.showStep, player, ok == true, tostring(msg or \"\"))", "local _ = 0", 6},
  -- U. the food line's reason (7: 76 changed, 8: 78 changed)
  {"the hourly crew sample never runs", "            if today then pcall(M.noteHour, today) end", "", 7},
  {"a member out of range counts as near you", "if e.zombie and not e.away then near = near + 1 end", "near = near + 1", 7},
  {"a part day counts for meals each", "if (tonumber(r.hrs) or 0) >= CFG.FULL_HOURS then", "if true then", 7},
  {"catch-up meals count as meals near you", "eachM = eachM + math.max(0, sumOf(r.ate) - (tonumber(r.ateAway) or 0))",
   "eachM = eachM + sumOf(r.ate)", 7},
  {"meals each over the whole crew, not the ones near you", "eachH = eachH + (tonumber(r.nearH) or 0)",
   "eachH = eachH + (tonumber(r.crewH) or 0)", 7},
  {"a catch-up meal is not marked", "if away then r.ateAway = (tonumber(r.ateAway) or 0) + 1 end", "", 7},
  {"the out-of-range reason with catch-up meals booked", "if f.near and f.near < CFG.NEAR_LOW and (tonumber(f.away) or 0) == 0 then",
   "if f.near and f.near < CFG.NEAR_LOW then", 7},
  {"NeedsRateMult left out", "local perDay = rate * mult * 24 / crit", "local perDay = rate * 24 / crit", 7},
  {"NPC Crew's world rule ignored", 'if isFn(B, "OptStore") then', "if false then", 7},
  {"the header food line without the reason", '" a day (7-day" .. (why and ("; " .. why) or "") .. ")")', '" a day (7-day)")', 7},
  {"the food numbers lose who was near you", "fd.near = crewH > 0 and (nearH / crewH) or nil", "fd.near = nil", 7},
  {"the hunger line said every hour", "        M._saidHunger = true\n", "", 7},
  {"the Food lasts hover without the reason", '" meals a day." .. (fw ~= "" and (" " .. fw) or "") }', '" meals a day." }', 8},
  {"no food reason on the Economy tab's top line", 'if why then parts[#parts + 1] = "Food: " .. why .. "." end', "local _ = why", 8},
  {"the top line's hover without the reason", '" hunger while out of range." .. (words ~= "" and (" " .. words) or "")',
   '" hunger while out of range."', 8},
}
for _, mu in ipairs(MUTANTS) do
  local base = (mu[4] == 2 or mu[4] == 8) and SRC2 or SRC
  local a, b2 = base:find(mu[2], 1, true)
  if not a then expect("K mutation '" .. mu[1] .. "' applies", false)
  else
    local m = base:sub(1, a - 1) .. mu[3] .. base:sub(b2 + 1)
    local res
    if mu[4] == 2 then res = probe(SRC, m) elseif mu[4] == 3 then res = probeStock(m) elseif mu[4] == 4 then res = probeStatus(m)
    elseif mu[4] == 5 then res = probeAway(m) elseif mu[4] == 6 then res = probeFlow(m)
    elseif mu[4] == 7 then res = probeFood(m, SRC2) elseif mu[4] == 8 then res = probeFood(SRC, m) else res = probe(m, SRC2) end
    expect("K mutation '" .. mu[1] .. "' is caught", res == false)
  end
end

realprint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then os.exit(1) end
