-- Layout test for 78_CrewEconomyUI.lua (1 Dec 2026): the Crew economy window laid out at every text size and two
-- screen sizes, with the hardest data it will see, and every draw call checked.
-- King: "the crew economy tab still arent the best UI... maybe text over lap each other and still confusing what is
-- what". So this test records every drawText / drawRect / drawRectBorder with its absolute position, plus every
-- button, box and the portrait, and checks in each scene that:
--   * no two texts overlap, and no text runs under a button or box;
--   * every text stays inside the panel that drew it, and everything stays inside the window (below its title bar);
--   * buttons and boxes do not overlap each other, and every button's title fits it;
--   * no item id or key reaches the screen ("Base.Nails");
--   * what a player reads is there: all five tiles with whole labels (and the days of the good that runs out first),
--     each crew card's name (at least 12 letters before the "...") and status (at least 26 letters over its two
--     lines), her whole trade word (not a chain stage) on the chip, the Keep and Have columns, only her order lines with the Add row right under them, Bring back cards of
--     one width, every arrow pointing at a card, short stage names, a kind tag on every stock row, "steady" for a
--     good made as fast as it is used and "-" in every empty cell; one grey message and no profile with no crew.
-- Text is measured the way the mock engine does it: characters x a per-font width (Small 7, Medium 9, Large 12 px),
-- heights 13 / 17 / 23. Scenes: Small / Medium / Large x 800x600 / 1280x800 x six data sets (demo: a believable base;
-- hard: 20 crew with names up to 24 characters, 8 chains of 8 stages with long distinct descriptions, numbers up to
-- 99999, 8 things to bring back, 10 rare finds with long names; finds0: the same with no finds; off: the production
-- chains off; error: chainStatus failing; nocrew) x the
-- five tabs, plus scrolled-to-the-end, every chain open, a filter, a long message, an away member and the 3D portrait.
-- 76_CrewEconomy's books are stubbed (crewecon_test covers them); its chain, stock, finds and member logic is real.
-- The Work areas tab (1 Dec 2026): its data is stubbed per scene (63's own kinds and words); section L runs it end to
-- end on the real 63, 76 and 78 and the NPC Crew stand-in (tests/chores/npccrew_standin.lua), by clicks.
-- Run: NODE_PATH=$HOME/node_modules node tests/chores/runner.js EmpireQoL/42/media/lua/client/78_CrewEconomyUI.lua \
--          tests/chores/crewui_test.lua EmpireQoL/42/media/lua/client/76_CrewEconomy.lua \
--          EmpireQoL/42/media/lua/client/63_CrewAutoJobs.lua tests/chores/npccrew_standin.lua [CREWUI_DUMP]
-- With CREWUI_DUMP the chosen preview scenes' draw lists are printed (@@SCENE / @@R / @@T / @@W lines) for
-- tools/dev/crewui_preview.py.

local DUMP = (SRC3 == "CREWUI_DUMP" or SRC4 == "CREWUI_DUMP" or SRC5 == "CREWUI_DUMP")
assert(type(SRC3) == "string" and SRC3:find("EmpireCrewJobs", 1, true) and type(SRC4) == "string" and SRC4:find("BanditsNPC", 1, true),
  "pass 63_CrewAutoJobs.lua and tests/chores/npccrew_standin.lua after 76_CrewEconomy.lua")
local realprint = print
local lines = {}
function print(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end; lines[#lines + 1] = table.concat(t, " ") end
local n, fails = 0, 0
local function expect(name, c, detail)
  n = n + 1
  if c then if not DUMP then realprint("PASS " .. name) end
  else fails = fails + 1; realprint("FAIL " .. name .. (detail ~= nil and (" -- " .. tostring(detail)) or "")) end
end

-- ---- engine stand-ins ----
local mp = false
function isClient() return mp end
local PLAYER = {getPlayerNum = function() return 0 end}
function getSpecificPlayer() return PLAYER end
local NOW = 100000
function getTimestampMs() return NOW end
local GAMEH = 1000
function getGameTime() return {getWorldAgeHours = function() return GAMEH end, getTimeOfDay = function() return 8 end} end
local SCREEN = {w = 1280, h = 800}
function getPlayerScreenWidth() return SCREEN.w end
function getPlayerScreenHeight() return SCREEN.h end
function getPlayerScreenLeft() return 0 end
function getPlayerScreenTop() return 0 end
local md = {}
ModData = {getOrCreate = function(k) md[k] = md[k] or {}; return md[k] end}
Events = setmetatable({}, {__index = function(t, k) local ev = {Add = function() end}; rawset(t, k, ev); return ev end})
function getScriptManager() return {FindItem = function() return nil end} end

UIFont = {Small = "Small", Medium = "Medium", Large = "Large"}
local CW = {Small = 7, Medium = 9, Large = 12}
local FH = {Small = 13, Medium = 17, Large = 23}
function getTextManager()
  return {MeasureStringX = function(_, f, s) return #tostring(s) * (CW[f] or 7) end, getFontHeight = function(_, f) return FH[f] or 13 end}
end

-- ---- mock widgets: every draw call recorded with its absolute rect ----
local drawn = {}
local UIM = {}
local HOVER, MX, MY = nil, 0, 0
local Base = {}
Base.__index = Base
function Base:derive(name) local c = setmetatable({}, {__index = self}); c.__index = c; c.Type = name; return c end
function Base.new(cls, x, y, w, h) return setmetatable({x = x, y = y, width = w, height = h, children = {}, visible = true}, cls) end
function Base:initialise() end
function Base:createChildren() end
function Base:instantiate() if not self.made then self.made = true; self:createChildren() end end
function Base:addChild(c) self.children[#self.children + 1] = c; c.parent = self; c:instantiate() end
function Base:removeChild(c) for i, k in ipairs(self.children) do if k == c then table.remove(self.children, i); break end end; c.parent = nil end
function Base:setVisible(v) self.visible = v end
function Base:setX(v) self.x = v end
function Base:setY(v) self.y = v end
function Base:setWidth(v) self.width = v end
function Base:setHeight(v) self.height = v end
function Base:getWidth() return self.width end
function Base:addToUIManager() self:instantiate(); UIM[self] = true end
function Base:removeFromUIManager() UIM[self] = nil end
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
function ISPanel:noBackground() self.background = false end
ISCollapsableWindow = Base:derive("ISCollapsableWindow")
function ISCollapsableWindow:titleBarHeight() return 16 end
function ISCollapsableWindow:resizeWidgetHeight() return 8 end
function ISCollapsableWindow:setResizable(r) self.resizable = r end
ISButton = Base:derive("ISButton")
function ISButton.new(cls, x, y, w, h, title, target, onclick)
  local o = Base.new(cls, x, y, w, h); o.title, o.target, o.onclick, o.widget = title, target, onclick, "button"; return o
end
function ISButton:setTitle(t) self.title = t end
function ISButton:setEnable(v) self.enable = v end
ISComboBox = Base:derive("ISComboBox")
function ISComboBox.new(cls, x, y, w, h) local o = Base.new(cls, x, y, w, h); o.options = {}; o.selected = 0; o.widget = "combo"; return o end
function ISComboBox:addOptionWithData(text, data, tip) self.options[#self.options + 1] = {text = text, data = data, tooltip = tip} end
function ISComboBox:clear() self.options = {}; self.selected = 0 end
ISTextEntryBox = Base:derive("ISTextEntryBox")
function ISTextEntryBox.new(cls, text, x, y, w, h) local o = Base.new(cls, x, y, w, h); o.text = text; o.widget = "entry"; return o end
function ISTextEntryBox:getText() return self.text end
function ISTextEntryBox:setText(t) self.text = t end
function ISTextEntryBox:setOnlyNumbers() end
local MODELS = 0
local function modelClass()
  local c = Base:derive("ISUI3DModel")
  function c.new(cls, x, y, w, h) MODELS = MODELS + 1; local o = Base.new(cls, x, y, w, h); o.widget = "model"; return o end
  function c:setState() end
  function c:setDirection() end
  function c:setIsometric() end
  function c:setAnimateWhilePaused() end
  function c:setCharacter(z) self.char = z end
  function c:setZoom() end
  function c:setYOffset() end
  return c
end
IsoDirections = {S = "S"}

-- one frame: prerender + render of every visible element, then its children (buttons draw their title centred)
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

-- ---- the data sets ----
local NAMES = {"Bartholomew Featherstone", "Anastasia Kowalczykowska", "Maximiliana Vandersloots", "Christopher Wolfeschlegl",
  "Mia", "Lucy Grey", "Hal", "Zoe Okonkwo-Fairweather", "Guinevere Montgomery-Ash", "Ruby", "Charles Ashworth", "Nora",
  "Theodora Blackwood-Smyth", "Sam", "Ignatius Fitzwilliam-Day", "Priya Ramanathan", "Ezekiel Wainwright-Holt",
  "Olu", "Margarethe Schoenberger", "Wilhelmina Cartwright-Yu"}
local TRADES = {"reloading", "hunting", "cooking", "chemistry", "salvage", "mechanic", "tailoring", "carpentry"}
local STATUS = {
  {"Out scavenging: brings back scrap metal, car batteries and engine parts from the wrecks", "working"},
  {"working: 5.56x45mm (Marz) ammunition, box of fifty rounds", "working"},
  {"needs you: no materials: needs gunpowder, primers and brass casings", "needs"},
  {"done for today: back at midnight, when the day's work points come in", "done"},
  {"resting: eating or sleeping", "resting"},
  {"unwell: starving, exhausted and hurt", "unwell"},
}
local LONGMADE = {{label = "Ammunition Can of 5.56x45mm Rounds", n = 99999}, {label = "Bandage", n = 12},
  {label = "Scrap Metal Sheets from cooking pots", n = 4500}, {label = "Gunpowder", n = 3}, {label = "Primers", n = 77}}

local function mkRows(count)
  local rows = {}
  for i = 1, count do
    local st = TRADES[(i - 1) % #TRADES + 1]
    local s = STATUS[(i - 1) % #STATUS + 1]
    local away = (i % 7 == 0)
    rows[#rows + 1] = {uid = "u" .. i, name = NAMES[(i - 1) % #NAMES + 1], away = away, prog = "NPCWork", st = st, trade = st,
      bench = true, tier = 3, job = st .. " at the bench", jobKey = st,
      skill = (i == 3) and nil or ((i % 10) + 1), skillDays = 7, skillNeed = 20, points = 99999, left = -99999,
      wellbeing = (i == 4) and nil or ((i % 5) / 4),
      why = "starving, exhausted, no bed, bored stiff, filthy, hurt, scared of the dark and missing home",
      needs = {hunger = 80, thirst = 10, fatigue = 50, boredom = 99, hygiene = 30},
      -- 81's "Sleeps in" line: the longest it gets, and the amber one
      sleeps = (i % 3 == 0) and "no bed of their own yet" or "average bed, crew quarters (given by hand)", sleepsOk = (i % 3 ~= 0),
      sleepsTip = "The crew bed this member sleeps in at night.",
      status = away and "out of range" or s[1], kind = away and "away" or s[2],
      today = (i % 2 == 0) and {} or LONGMADE, week = LONGMADE}
    if away then
      local r = rows[#rows]
      r.where, r.tip = "Out of range, 95 tiles north-east of you", "The game only runs the world about 70 tiles around you."
      r.lastText = "Working: 5.56x45mm (Marz) ammunition, box of fifty rounds, yesterday"
      r.queued = (i == 7) and "Hunting, keep 300 5.56x45mm (Marz) ammunition, box of fifty rounds" or nil
    end
  end
  return rows
end

local function first(name) return name:match("^(%S+)") end
-- long, distinct names (each stage label is a long description; the window shows its short name)
local CHAIN_NAMES = {"Rifle ammunition from scrap metal and gunpowder", "Medicine and bandages from bed sheets and alcohol",
  "Pistol ammunition from brass casings and primers", "Car parts and batteries from wrecks in the parking lots",
  "Planks, nails and barricades from broken furniture", "Stews and preserves from game, fish and the garden",
  "Clothing and padding from curtains and old uniforms", "Fuel and propane from barbecues and the gas station"}
local MATS = {"steel", "brass", "copper", "tin", "lead", "iron", "zinc", "nickel"}
local FINALS = {"5.56x45mm (Marz) ammunition, box of fifty rounds", "Bandages, sterilised and rolled", "9mm pistol rounds, box of fifty",
  "Rebuilt car batteries, fully charged", "Barricade planks with nails", "Venison stew in sealed jars", "Padded jackets for winter",
  "Propane tanks, refilled"}
local function stageLabel(c, s)
  local L = {
    "Cooking pots and " .. MATS[c] .. " pans from kitchens", "Salvage: breaking loot down at the scrap bench",
    "Scrap " .. MATS[c] .. " sheets from pots and pans", "Smelting furnace with a bellows",
    MATS[c]:gsub("^%l", string.upper) .. " casings for rifle and pistol rounds", "Reloading at the press",
    "Gunpowder batch " .. c .. " from shotgun shells and fertilizer", FINALS[c]}
  return L[s]
end
local function mkChains(rows)
  local kinds = {"loot", "work", "good", "station", "good", "work", "good", "good"}
  local out = {}
  for c = 1, 8 do
    local ch = {key = "chain" .. c, label = CHAIN_NAMES[c],
      advice = (c % 3 == 1) and "Bring back more car batteries and cooking pots; the salvagers break them into scrap metal for the reloading bench." or nil,
      bottleneck = (c % 2 == 1) and ("c" .. c .. "s4") or nil, stages = {}}
    for s = 1, 8 do
      local workers = {}
      if kinds[s] == "work" or s == 3 then
        for w = 1, ((c == 2) and 20 or 3) do workers[#workers + 1] = first(rows[((c + s + w) % #rows) + 1].name) end
      end
      ch.stages[s] = {key = "c" .. c .. "s" .. s, label = stageLabel(c, s), kind = kinds[s],
        stock = (s == 5) and nil or (99999 - s), madePerDay = (s == 7) and 0 or 99999, usedPerDay = (s == 7) and 0 or (12345.6 + s * 100),
        workers = workers, stations = (kinds[s] == "station") and {label = "Reloading bench with a press", count = (c == 4) and 0 or 12} or nil,
        short = (s == 4) and "no gunpowder left anywhere in the base storage" or nil}
    end
    ch.stages[6].usedPerDay = 1
    ch.stages[6].madePerDay = 5
    out[c] = ch
  end
  return out
end

local WANTED = {"Car batteries from wrecks", "Cooking pots and pans from kitchens", "Shotgun shells and fertilizer bags",
  "Bed sheets and curtains from bedrooms", "Engine parts and spark plugs from garages", "Rubbing alcohol and disinfectant from pharmacies",
  "Nails, screws and hinges from hardware stores", "Propane tanks and blowtorch fuel from barbecues"}
local function mkWanted()
  local out = {}
  for i = 1, 8 do
    out[i] = {label = WANTED[i], examples = "car battery, alternator, radiator, spark plugs",
              feeds = "Scrap metal, then gunpowder, then 5.56 ammunition", urgency = (9 - i) / 8}
  end
  return out
end

local FINDS = {"Military grade night vision goggles with case", "Hand-cranked emergency radio with a weather band",
  "Sealed box of 5.56x45mm (Marz) ammunition", "Unopened first aid kit with suture needles", "Generator manual for the old diesel model",
  "Car battery charger with clamps and cables", "Pristine hunting rifle scope, 4x magnification", "Gas mask with two spare filters",
  "Antique silver pocket watch that still ticks", "Jerry can of diesel fuel, almost full"}
local function mkFinds(count)
  local out = {}
  for i = 1, count do
    out[i] = {worker = first(NAMES[i]), label = FINDS[(i - 1) % #FINDS + 1], day = 41 - i, trade = "salvage"}
  end
  return out
end

local function mkEcon()
  local outs, ins = {}, {}
  for i = 1, 12 do
    outs[i] = {st = TRADES[(i - 1) % #TRADES + 1], trade = TRADES[(i - 1) % #TRADES + 1], ft = "Base.Out" .. i,
               label = ((i <= #FINALS) and FINALS[i] or WANTED[i - #FINALS]) .. ", lot " .. i, avg = 99999 / i, today = 3}
  end
  for i = 1, 10 do
    ins[i] = {kind = "food", ft = "Base.In" .. i, label = "Raw material with a long name " .. i, avg = 12345 / i, today = 2}
  end
  return {food = {stock = 99999, daysLeft = 2.4, avg = 35.5, today = 40}, water = {today = 99999, avg = 12.5},
          outputs = outs, inputs = ins, days = 7}
end

local function mkPlan(count)
  local out = {}
  for i = 1, count do
    out[i] = {index = i, name = "5.56x45mm (Marz) ammunition, box number " .. i, target = 99999, have = 99999, work = (i % 2 == 1),
              cost = 12.5, tierOk = (i ~= 3), minTier = 4, missing = (i == 5)}
  end
  return out
end

-- a believable base for the previews (and laid out like the rest)
local function demoData()
  local function row(i, name, st, status, kind, skill, wb, today, away)
    return {uid = "d" .. i, name = name, away = away or false, prog = "NPCWork", st = st, trade = st, bench = true, tier = 2,
      job = st .. " at the bench", jobKey = st, skill = skill, skillDays = 3, skillNeed = (skill or 1) * 2, points = 7.5, left = 2.5,
      wellbeing = wb, why = (wb and wb < 0.5) and "starving, tired, no bed" or "fed, rested, own bed",
      needs = {hunger = (wb and wb < 0.5) and 90 or 20, thirst = 15, fatigue = 40, boredom = 25, hygiene = 35},
      status = status, kind = kind, today = today or {}, week = today or {}}
  end
  local rows = {
    row(1, "Charles Ashworth", "hunting", "unwell: starving", "unwell", 3, 0.2),
    row(2, "Hal Becker", "hauling", "sorting the storage", "working", nil, 0.8),
    row(3, "Lucy Grey", "salvage", "Out scavenging: brings back scrap and car parts", "working", 4, 0.86, {{label = "Scrap Metal", n = 6}}),
    row(4, "Mia Torres", "reloading", "working: 5.56x45mm (Marz)", "working", 6, 0.92, {{label = "5.56 Round", n = 40}, {label = "Pistol Round", n = 12}}),
    row(5, "Nora Quinn", "cooking", "resting: eating or sleeping", "resting", 2, 0.7),
    row(6, "Ruby Chen", "medicine", "needs you: no rubbing alcohol", "needs", 5, 0.75),
    row(7, "Sam Ortiz", "carpentry", "done for today: back at midnight, when the day's work points come in", "done", 2, 0.66),
    row(8, "Zoe Park", "mechanic", "out of range", "away", 3, 0.8, nil, true),
  }
  rows[8].where, rows[8].tip = "Out of range, 95 tiles north-east of you",
    "The game only runs the world about 70 tiles around you. They keep their job and show up again when you're near."
  rows[8].lastText, rows[8].queued = "Out on a car salvage run, yesterday", "Hunting"
  local function st(key, label, kind, stock, made, used, workers, extra)
    local s = {key = key, label = label, kind = kind, stock = stock, madePerDay = made, usedPerDay = used, workers = workers or {}}
    for k, v in pairs(extra or {}) do s[k] = v end
    return s
  end
  -- the chains as 75 gives them (1 Dec 2026): Nitre held up by the dung (the Animals tab), Gunpowder by a missing
  -- charcoal kiln (King builds it: a reason, no button), Building materials by logs with no forester (Best jobs)
  local chains = {
    {key = "nitre", label = "Nitre", bottleneck = "dung",
     advice = "Nitre is the limit: keep animals in a pen, their dung feeds the nitre beds.", stages = {
      st("dung", "Animal dung", "loot", 2, 0, 3, {}, {short = "only 2 left in the base"}),
      st("beds", "Nitre beds", "station", nil, 0, 0, {}, {stations = {label = "Nitre bed", count = 2}}),
      st("nitre", "Nitre", "work", 6, 1.5, 1.5, {"Ruby"})}},
    {key = "powder", label = "Gunpowder", bottleneck = "kiln", advice = "Build a charcoal pit or kiln in the base.", stages = {
      st("nitre", "Nitre", "good", 6, 1.5, 1.5),
      st("kiln", "Charcoal kiln", "station", nil, 0, 0, {}, {stations = {label = "Charcoal pit or kiln", count = 0},
        short = "needs a charcoal pit or kiln in the base"}),
      st("grains", "Gunpowder (grains)", "work", 3, 0.5, 2, {"Mia"})}},
    {key = "ammo", label = "Ammunition", stages = {
      st("grains", "Gunpowder (grains)", "good", 3, 0.5, 2),
      st("scrap", "Scrap metal", "good", 42, 6, 4),
      st("furnace", "Furnace", "station", nil, 0, 0, {}, {stations = {label = "Furnace", count = 1}}),
      st("heads", "Bullet heads", "work", 80, 20, 20, {"Mia"}),
      st("rounds", "5.56 rounds", "work", 230, 36, 0, {"Mia"})}},
    {key = "salvage", label = "Salvage", stages = {
      st("loot:metal", "Pots and pans", "loot", 14, 0, 3),
      st("scrap", "Scrap metal", "work", 42, 6, 0, {"Lucy"})}},
    {key = "build", label = "Building materials", bottleneck = "logs", advice = "Bring logs.", stages = {
      st("logs", "Logs", "loot", nil, 0, 0),
      st("planks", "Planks", "work", 140, 0, 0, {"Sam"})}},
    {key = "medicine", label = "Medicine", stages = {
      st("sheets", "Bed sheets", "loot", 12, 0, 2),
      st("bandage", "Bandages", "work", 18, 4, 0, {"Ruby"})}},
  }
  local wanted = {
    {label = "Shotgun shells", examples = "shell boxes, loose shells", feeds = "gunpowder for 5.56 rounds", urgency = 0.9},
    {label = "Cooking pots", examples = "pots, pans, kettles", feeds = "scrap metal for brass casings", urgency = 0.6},
    {label = "Fertilizer", examples = "fertilizer bags", feeds = "gunpowder", urgency = 0.5},
    {label = "Bed sheets", examples = "sheets, curtains", feeds = "bandages", urgency = 0.4},
    {label = "Car batteries", examples = "from wrecks", feeds = "car parts", urgency = 0.2},
  }
  local finds = {
    {worker = "Lucy", label = "Car battery", day = 40, trade = "salvage"},
    {worker = "Lucy", label = "Military radio", day = 39, trade = "salvage"},
    {worker = "Zoe", label = "Spark plugs", day = 37, trade = "mechanic"},
    {worker = "Lucy", label = "Night vision goggles", day = 34, trade = "salvage"},
  }
  local plan = {
    {index = 1, name = "5.56x45mm (Marz)", target = 200, have = 230, work = true, cost = 5, tierOk = true, minTier = 1},
    {index = 2, name = "Pistol Ammo", target = 60, have = 12, work = true, cost = 4, tierOk = true, minTier = 1},
    {index = 3, name = "Shotgun Shells", target = 40, have = 0, work = false, tierOk = false, minTier = 3},
    {index = 4, name = "7.62x51mm (Marz)", target = 60, have = 45, work = true, cost = 6, tierOk = true, minTier = 2},
  }
  local econ = {food = {stock = 64, daysLeft = 5.3, avg = 12, today = 9}, water = {today = 8, avg = 10}, outputs = {},
    inputs = {{kind = "food", ft = "Base.Lollipop", label = "Lollipop", avg = 2, today = 1}}}
  return rows, chains, wanted, finds, plan, econ
end

-- ---- load once; each scene sets its data ----
assert(load(SRC2, "76_CrewEconomy"))()
assert(load(SRC, "78_CrewEconomyUI"))()
local E = EmpireCrewEconomy
local UI = E.UI
-- the Work areas tab's kinds, words and buttons, from the real 63 (each scene stubs the areas; section L runs 63 whole)
EmpireCrewJobs = nil
assert(load(SRC3, "63_CrewAutoJobs"))()
local AREA_KINDS, AREA_EXTRA = EmpireCrewJobs.AREA_KINDS, EmpireCrewJobs.AREA_EXTRA
EmpireCrewJobs = nil
local CHAIN_CALLS = 0
local DATA
local STEPS, STEP_RUNS, PLANNER_OPENS = {}, {}, 0

-- the Hands off tab (79_CrewHandsOff's status): demo a believable base with three things for King, hard three
-- bases with long names and everything at once, finds0 the demo switched off, off no crew base yet, error a status
-- that fails, nocrew NPC Crew not running
HANDS_ON, TOGGLES = true, 0
local function handsStatus(kind)
  if kind == "error" then error("status broke") end
  if kind == "nocrew" then return {on = false, auto = HANDS_ON, enabled = true, bases = {}, range = 45, why = "NPC Crew isn't running"} end
  if kind == "off" then return {on = HANDS_ON, auto = HANDS_ON, enabled = true, bases = {}, range = 45, inBase = true} end
  if kind == "hard" then
    local bases = {}
    for b = 1, 3 do
      local zones, filed, extra = {}, {}, {}
      for z = 1, 6 do
        local ks = {}
        if z % 3 ~= 0 then for k = 1, 4 do ks[k] = "Bartholomew-Alexander " .. b .. z .. k end end
        zones[z] = {lead = z, name = "The long eastern paddock number " .. b .. "-" .. z, shared = (z == 5), keepers = ks,
          raking = z % 2 == 0, loaded = z ~= 4, troughs = {{key = "a", role = "w"}, {key = "b", role = "f"}, {key = "c"}}}
      end
      for f = 1, 12 do
        filed[f] = {name = "Canned Corned Beef with a very long name " .. f, n = 99999, from = "collection crate",
          to = "Industrial Refrigerator at 10512,9420"}
      end
      for e = 1, 3 do extra[e] = {key = "e" .. e, where = "105" .. e .. "0,9420,0", by = "you", box = "Military Crate at 105" .. e .. "0,9420"} end
      bases[b] = {key = "b" .. b, zones = zones, filed = filed, extra = extra, stuck = 1234,
        collection = (b ~= 2) and {key = "c", where = "10512,9420,0", by = "auto", box = "Large Wooden Storage Crate at 10512,9420"} or nil,
        produce = {key = "p", where = "10508,9431,0", by = "you", box = "Wooden Crate at 10508,9431"},
        fish = {key = "f", where = "10509,9431,1", by = "you"}, dung = nil}
    end
    return {on = HANDS_ON, auto = HANDS_ON, enabled = true, bases = bases, range = 45, inBase = false}
  end
  return {on = HANDS_ON, auto = HANDS_ON, enabled = true, range = 45, inBase = true, keeperOff = false, bases = {
    {key = "10500x9400x0", extra = {}, stuck = 3,
     collection = {key = "k1", where = "10512,9420,0", by = "auto", box = "Crate at 10512,9420"},
     produce = {key = "k2", where = "10508,9431,0", by = "you", box = "Wooden Crate at 10508,9431"},
     zones = {
       {lead = 1, name = "Chicken coop", keepers = {"Mia"}, raking = true, loaded = true,
        troughs = {{key = "t1", role = "w", by = "auto"}, {key = "t2", role = "f", by = "auto"}}},
       {lead = 2, name = "Cow pasture", shared = true, keepers = {}, troughs = {}, loaded = true}},
     filed = {{name = "Carrots", n = 12, from = "collection crate", to = "Fridge at 10515,9422"},
              {name = "Raw Chicken", n = 2, from = "produce crate", to = "Freezer at 10516,9422"},
              {name = "Scrap Metal", n = 5, from = "collection crate", to = "Crate at 10520,9410"}}}}}
end

-- the Work areas tab (63's workAreas / areaWorkers, stubbed): demo one base with a few areas, the wood yard and pens
-- empty; hard three bases with long names, 8 areas of every kind with long names and long worker lists, 20 to pick
-- from; nocrew no base yet; error 76's wrapper failing (its error text must not reach the screen)
local AREA_NAMES = {"North ridge pines past the old quarry road", "Clearing 2", "Behind the long red barn and the grain silo",
  "Riverside willows by the broken footbridge", "Clearing 5", "South field edge", "Old orchard by the farmhouse well", "Clearing 8"}
local AREA_WORD = {plant = "Forest", yard = "Wood yard", fish = "Fishing spot", farm = "Field", pen = "Pen", water = "Water list"}
local AREA_SIZE = {"40 x 30 tiles", "312 tiles in 3 parts", "9 x 120 tiles", "12 x 8 tiles"}
local AREA_WHERE = {"74 tiles north-east of the base", "At the base", "112 tiles south-west of the base", "28 tiles west of the base"}
local DEMO_AREAS = {
  clear = {{"Clearing 1", "40 x 30 tiles", "74 tiles north-east of the base", {"Hal"}}, {"Clearing 2", "12 x 8 tiles", "At the base", {}}},
  plant = {{"Forest 1", "20 x 20 tiles", "31 tiles east of the base", {"Hal"}}},
  fish = {{"Fishing spot 1", "21 x 11 tiles", "66 tiles south of the base", {"Mia"}}},
  farm = {{"Field 1", "10 x 10 tiles", "At the base", {"Zoe"}}, {"Field 2", "16 x 6 tiles", "22 tiles north of the base", {}}},
  water = {{"Water list 1", "3 places to fill", nil, {}}},
}
local AREA_CALLS = {}
local function mkAreas(kind, sk)
  if kind == "error" then return false, "could not do that: 63_CrewAutoJobs.lua:1290: attempt to index a nil value" end
  local v = {bases = {}, kinds = {}}
  local hard = kind ~= "demo"
  if kind == "nocrew" then
    v.why = "No crew base yet. Set a beacon and bring the crew home: work areas belong to a base."
  elseif hard then
    v.bases = {{sk = "b1", name = "Riverside farmhouse compound by the old mill", n = 12}, {sk = "b2", name = "Base 2", n = 6},
      {sk = "b3", name = "Muldraugh warehouse district north lot", n = 2}}
    v.sk = (sk == "b2" or sk == "b3") and sk or "b1"
  else
    v.bases = {{sk = "b1", name = "Base 1", n = 5}}
    v.sk = "b1"
  end
  for _, K in ipairs(AREA_KINDS) do
    local k = {key = K.key, title = K.title, line = K.line, shared = K.shared == true, noDelete = K.noDelete == true,
      draw = {label = K.draw, tip = K.drawTip or "NPC Crew's own drag tool: drag out the area, then press Finish."},
      extra = AREA_EXTRA[K.key] or {}, areas = {}}
    if v.sk and hard then
      for i = 1, (v.sk == "b3") and 0 or 8 do
        local nm = AREA_NAMES[i]:gsub("^Clearing", AREA_WORD[K.key] or "Clearing")
        local ar = {id = K.key .. i, name = nm, size = AREA_SIZE[(i - 1) % 4 + 1], where = AREA_WHERE[(i - 1) % 4 + 1], workers = {}}
        if K.key == "pen" then ar.size, ar.where = nil, (i % 2 == 1) and "31 tiles from the base" or "At the base" end
        if K.key == "water" then ar.size, ar.where = (i * 3) .. " places to fill", nil end
        if K.shared then ar.workers = (i % 2 == 1) and {NAMES[1], NAMES[3]} or {}
        elseif i % 3 == 1 then ar.workers = {NAMES[1], NAMES[2], NAMES[4]}
        elseif i % 3 == 0 then ar.workers = {NAMES[i]} end
        k.areas[i] = ar
      end
      if K.key == "fish" then k.note = "No fish crate set yet." end
    elseif v.sk then
      for i, a in ipairs(DEMO_AREAS[K.key] or {}) do
        k.areas[i] = {id = K.key .. i, name = a[1], size = a[2], where = a[3], workers = a[4]}
      end
      if K.key == "fish" then k.note = "The fish crate is set." end
    end
    v.kinds[#v.kinds + 1] = k
  end
  return v
end
local function mkPick(kind)
  if kind == "demo" then
    return {{uid = "d1", name = "Hal", works = true, doing = true, lv = 4, why = "Works it now"},
      {uid = "d2", name = "Mia", doing = true, lv = 2, why = "Already a forester"},
      {uid = "d3", name = "Zoe", lv = 6, why = "Skill 6, now farming"},
      {uid = "d4", name = "Lucy Grey", lv = 2, why = "Skill 2, now cooking", busy = "in the middle of something"}}
  end
  local out = {}
  for i = 1, 20 do
    local c = {uid = "u" .. i, name = NAMES[i], works = i == 1, doing = i <= 4, lv = 10 - i % 10}
    if c.works then c.why = "Works it now"
    elseif c.doing then c.why = "Already a forester"
    else c.why = "Skill " .. c.lv .. ", now " .. TRADES[i % 8 + 1] .. " at the bench by the north wall" end
    if i % 5 == 0 then c.busy = "busy (eating, resting or hurt)" end
    out[i] = c
  end
  return out
end
local function stubAreas(kind)
  E.workAreas = function(pl, sk) return mkAreas(kind, sk) end
  E.areaWorkers = function() return mkPick(kind) end
  for _, op in ipairs({"areaDraw", "areaDelete", "areaAssign", "areaExtra"}) do
    E[op] = function(pl, sk, k, id) AREA_CALLS[#AREA_CALLS + 1] = op .. " " .. tostring(k) .. " " .. tostring(id); return false, "Not in this test." end
  end
end

local function setData(kind)
  local d = {}
  stubAreas(kind)
  HANDS_ON = kind ~= "finds0"
  EmpireCrewHandsOff = {status = function(pl) return handsStatus(kind) end}
  EmpireQoL_CrewHandsOffToggle = function(pl) TOGGLES = TOGGLES + 1; HANDS_ON = not HANDS_ON; return HANDS_ON end
  if kind == "demo" then
    local rows, chains, wanted, finds, plan, econ = demoData()
    d.rows, d.econ = rows, econ
    EmpireCrewWork = {today = function() return 40 end, pipelinesOn = function() return true end, isOn = function() return true end,
      chainStatus = function() CHAIN_CALLS = CHAIN_CALLS + 1; return chains end,
      pipeData = function() return {led = {[40] = {dung = {m = 0, u = 2}, nitre = {m = 2, u = 1}, grains = {m = 0, u = 2},
        heads = {m = 20, u = 20}, rounds = {m = 40, u = 0}, scrap = {m = 5, u = 4}, ["loot:metal"] = {m = 0, u = 4},
        sheets = {m = 0, u = 1}, bandage = {m = 3, u = 0}}}} end,
      wanted = function() return wanted end, recentFinds = function() return finds end,
      lineInputs = function(name)
        if name == "Shotgun Shells" then return {{item = "Base.GunPowder", n = 1, label = "Gunpowder"}, {item = "Base.ShotgunShellsCasing", n = 1}} end
        return {}
      end}
    EmpireCrewJobs, EmpireBaseCache = {baseStep = function(player, job, setup)
      STEPS[#STEPS + 1] = tostring(job) .. "/" .. tostring(setup)
      if setup == "animals" then return {key = "animals", label = "Open the Animals tab", tip = "NPC Crew's Animals tab.",
        run = function(pl, z, done) STEP_RUNS[#STEP_RUNS + 1] = "animals"; return true, "NPC Crew's Animals tab is open." end} end
      return nil end}, nil
    EmpireCrewPlanner = {open = function(pl) PLANNER_OPENS = PLANNER_OPENS + 1; return true end}
    E.workerRows = function() return d.rows end
    E.economy = function() return d.econ end
    E.find = function(uid) for _, r in ipairs(d.rows) do if r.uid == uid then return (not r.away) and {uid = uid} or nil, {uid = uid} end end end
    E.jobChoices = function() return {{key = "reloading", label = "Trade: reloading", current = true}, {key = "haul", label = "Job: sorting"}} end
    E.lineChoices = function() return {{name = "Rifle Ammo", work = true, label = "Rifle Ammo (work line)"}} end
    E.planRows = function() return plan, nil, "reloading" end
    DATA = d
    return
  end
  d.rows = (kind == "nocrew") and {} or mkRows((kind == "off" or kind == "error") and 6 or 20)
  d.econ = (kind == "nocrew") and {} or mkEcon()
  local W = {today = function() return 40 end}
  if kind ~= "nocrew" then
    W.pipelinesOn = function() return kind ~= "off" end
    W.chainStatus = function()
      CHAIN_CALLS = CHAIN_CALLS + 1
      if kind == "error" then error("chain table broke") end
      return mkChains(d.rows)
    end
    W.wanted = function() return (kind == "off" or kind == "error") and {} or mkWanted() end
    W.recentFinds = function() return (kind == "finds0" or kind == "off") and {} or mkFinds(10) end
    W.lineInputs = function() return {{item = "Base.GunPowder", n = 2, label = "Gunpowder"}, {item = "Base.Primers", n = 1}} end
  end
  EmpireCrewWork = W
  EmpireCrewJobs, EmpireCrewPlanner = nil, nil
  EmpireBaseCache = {peek = function() return {byType = {["Base.Out1"] = {count = 99999}, ["Base.In1"] = {count = 5}}} end}
  E.workerRows = function() return d.rows end
  E.economy = function() return d.econ end
  E.find = function(uid)
    for _, r in ipairs(d.rows) do if r.uid == uid then return (not r.away) and {uid = uid} or nil, {uid = uid} end end
    return nil, nil
  end
  E.jobChoices = function()
    local out = {}
    for i = 1, 12 do out[i] = {key = "k" .. i, label = "Trade: reloading at the bench number " .. i, tip = "tip", current = i == 2} end
    return out
  end
  E.lineChoices = function()
    local out = {}
    for i = 1, 10 do out[i] = {name = "Line " .. i, work = i < 4, label = "7.62x51mm (Marz) rifle ammunition box " .. i .. " (work line)"} end
    return out
  end
  E.planRows = function() return mkPlan(12), nil, "reloading" end
  DATA = d
end

local function openScene(font, w, h, kind, tab)
  if UI.instance then UI.instance:close() end
  UI.tab, UI.last, UI.expanded, UI.filter, UI.textRead, UI.areaKind = nil, nil, nil, nil, true, nil
  E.UICFG.TEXT = font
  E.UICFG.SHARE_W, E.UICFG.SHARE_H = 1, 1
  SCREEN.w, SCREEN.h = w, h
  setData(kind)
  if not E.open(PLAYER) then return nil end
  local win = UI.instance
  win:showTab(tab)
  return win
end

-- ---- the checks ----
local function overlaps(a, b) return a.x < b.x + b.w - 0.01 and b.x < a.x + a.w - 0.01 and a.y < b.y + b.h - 0.01 and b.y < a.y + a.h - 0.01 end
local function inside(a, b) return a.x >= b.x - 0.01 and a.y >= b.y - 0.01 and a.x + a.w <= b.x + b.w + 0.01 and a.y + a.h <= b.y + b.h + 0.01 end
local function rectOf(el) return {x = el:absX(), y = el:absY(), w = el.width, h = el.height} end
local function where(d) return string.format("'%s' at %d,%d %dx%d", tostring(d.s or d.wt or d.k), d.x, d.y, d.w, d.h) end

local function under(el, root)
  while el do if el == root then return true end; el = el.parent end
  return false
end
-- within: only what that element and its children draw
local function problems(win, within)
  local out = {}
  local function bad(s) if #out < 4 then out[#out + 1] = s end end
  local th = win:titleBarHeight()
  local winR = {x = win:absX(), y = win:absY() + th, w = win.width, h = win.height - th}
  local texts, widgets = {}, {}
  for _, d in ipairs(drawn) do
    if d.w > 0 and d.h > 0 and (not within or under(d.el, within)) then
      if not inside(d, winR) then bad("outside the window: " .. where(d)) end
      if d.k == "text" then
        texts[#texts + 1] = d
        if not inside(d, rectOf(d.el)) then bad("text outside its panel: " .. where(d)) end
        if d.s:find("%a%.%a") then bad("an id on screen: " .. d.s) end
      elseif d.k == "widget" then
        widgets[#widgets + 1] = d
        if d.el.parent and not inside(d, rectOf(d.el.parent)) then bad("widget outside its panel: " .. where(d)) end
        if d.wt == "button" and #tostring(d.title) * (CW[d.el.font or "Small"] or 7) > d.w then bad("button title cut: " .. tostring(d.title)) end
      else
        if not inside(d, rectOf(d.el)) then bad(d.k .. " outside its panel: " .. where(d)) end
      end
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
  for i = 1, #widgets do
    for j = i + 1, #widgets do
      if overlaps(widgets[i], widgets[j]) then bad("widgets overlap: " .. where(widgets[i]) .. " / " .. where(widgets[j])) end
    end
  end
  return out
end

local function frame(win)
  drawn = {}
  renderTree(win)
  return drawn
end

local function has(s)
  for _, d in ipairs(drawn) do if d.k == "text" and d.s:find(s, 1, true) then return d end end
  return nil
end
local function sameCol(c, ref) return c and math.abs(c[1] - ref[1]) < 1e-6 and math.abs(c[2] - ref[2]) < 1e-6 and math.abs(c[3] - ref[3]) < 1e-6 end
local function hasFill(ref, el)
  for _, d in ipairs(drawn) do if d.k == "rect" and (el == nil or d.el == el) and sameCol(d.col, ref) then return true end end
  return false
end

-- texts one panel drew; a text without its "..."
local function textsOf(el)
  local out = {}
  for _, d in ipairs(drawn) do if d.k == "text" and d.el == el then out[#out + 1] = d end end
  return out
end
local function shown(s) return (s:gsub("%.%.%.$", "")) end
local function startsWith(full, part) return #part >= 1 and full:sub(1, #part) == part end
local TRADEWORDS = {"Hauling", "Medicine", "No job"}
for _, t in ipairs(TRADES) do TRADEWORDS[#TRADEWORDS + 1] = (t:gsub("^%l", string.upper)) end

-- what each tab must show (beyond the layout checks)
local function content(win, kind, tab)
  local C = UI.C
  local miss = {}
  local function need(c, what) if not c then miss[#miss + 1] = what end end
  -- every tile with its label whole (smaller text or a second row, never left out)
  local ht = textsOf(win.header)
  for _, l in ipairs(UI.TILE_LABELS) do
    local ok = false
    for _, d in ipairs(ht) do if d.s == l then ok = true end end
    need(ok, "the tile '" .. l .. "'")
  end
  need(has("Text size: ") or has("Text: "), "the Text size button")
  need(has("Best jobs"), "the Best jobs button")
  -- the soonest-out good keeps its days when its name is cut
  local t3 = win.tileList and win.tileList[3]
  if t3 and t3.keep then
    local ok = false
    for _, d in ipairs(ht) do if d.s:sub(-#t3.keep) == t3.keep then ok = true end end
    need(ok, "the days on the 'Runs out first' tile")
  end
  if tab == "hands" then
    local v = win.data and win.data.hands
    local ts = textsOf(win.handsView)
    local function shown(pre) for _, d in ipairs(ts) do if d.s:sub(1, #pre) == pre then return true end end return false end
    if kind == "error" then need(v == nil and shown("Hands off can't be shown"), "the Hands off tab's 'can't be shown' line")
    else
      need(v ~= nil, "the Hands off data")
      if v then
        need(not v.switch or shown("Hands off: ON") or shown("Hands off: OFF"), "the Hands off switch")
        need(shown(v.head:sub(1, 12)), "the Hands off sentence")
        local b = win.tabStrip:badge("hands")
        need(#v.needs == 0 and b == nil or (b and b.n == tostring(#v.needs)), "the Hands off badge counting the amber cards")
        if v.needs[1] then need(shown(v.needs[1].text:sub(1, 12)), "the first amber card") end
      end
    end
  end
  if tab == "areas" then
    local v = (win.data or {}).areas or {}
    local kt, lt = textsOf(win.areaKinds), textsOf(win.areaList)
    local function shownIn(ts, pre) for _, d in ipairs(ts) do if d.s:sub(1, #pre) == pre then return true end end return false end
    if kind == "error" then
      need(shownIn(lt, "Work areas can't be shown right now"), "the Work areas tab's 'can't be shown' line")
      need(not has("could not do that") and not has("attempt to index"), "no error text on screen")
    else
      need(shownIn(kt, "Clear trees"), "the first kind on the left")
      need(shownIn(lt, "Clear trees") and shownIn(lt, "Fells the wild trees"), "the picked kind's title and what it does")
      if kind ~= "nocrew" then need(shownIn(lt, "Draw trees to clear"), "the Draw button") end
      if kind == "nocrew" then
        need(not shownIn(lt, "Draw trees to clear"), "no Draw with no base")
        need(shownIn(lt, "No crew base yet"), "the no-base line")
        need(shownIn(kt, "None yet"), "None yet on the kinds")
        need(win.tabStrip:badge("areas") == nil, "no Work areas badge with no base")
      else
        need(shownIn(lt, "Areas here ("), "the areas heading")
        need(shownIn(lt, "Worked by: ") or shownIn(lt, "Nobody works it yet"), "who works the first area")
        need(shownIn(lt, "Who works it") and shownIn(lt, "Delete"), "the Who works it and Delete buttons")
        local idle = 0
        for _, k in ipairs(v.kinds or {}) do
          if not k.shared then for _, a in ipairs(k.areas) do if #a.workers == 0 then idle = idle + 1 end end end
        end
        local b = win.tabStrip:badge("areas")
        need((idle == 0 and b == nil) or (b ~= nil and b.n == tostring(idle)), "the Work areas badge counting areas nobody works")
        if #(v.bases or {}) > 1 then need(shownIn(kt, "Base") and shownIn(kt, "Riverside"), "the base buttons") end
      end
    end
  end
  if kind == "nocrew" then
    for _, d in ipairs(ht) do
      if (d.s == "no crew yet" or d.s == "nothing") and not sameCol(d.col, C.dim) then miss[#miss + 1] = "'" .. d.s .. "' in grey" end
    end
  end
  if tab == "crew" then
    if kind == "nocrew" then
      need(has("No crew yet"), "the no-crew words")
      need(win.detail.visible == false, "one message, not two panels")
      need(not has("Click a card") and not has("Pick a card"), "no 'click a card' with no cards")
    else
      local rows = DATA.rows
      need(win.roster.fit >= 1 and has(first(rows[win.roster.first].name)), "the first card's name")
      need(has("Standing order"), "her standing order")
      need(win.assignBtn.visible ~= false and win.addBtn.visible ~= false, "the Assign and Add buttons")
      need(has("Keep") and (win.width < 1280 or has("Have")), "the Keep and Have columns")
      -- each card: the name gets its width first, the chip is her trade, the status reads (two lines when narrow)
      local rt = textsOf(win.roster)
      local byUid = {}
      for _, r in ipairs(rows) do byUid[r.uid] = r end
      local rx, ry = win.roster:absX(), win.roster:absY()
      for _, h in ipairs(win.roster.hits) do
        local r = h.kind == "member" and byUid[h.data]
        if r then
          local box = {x = rx + h.x, y = ry + h.y, w = h.w, h = h.h}
          local info = win.info[r.uid] or {}
          local kc = C.kind[info.kind or r.kind] or C.dim
          local name, st = "", ""
          for _, d in ipairs(rt) do
            if inside(d, box) then
              local t = shown(d.s)
              if sameCol(d.col, C.white) and startsWith(r.name, t) and #t > #name then name = t end
              if sameCol(d.col, kc) then st = st .. ((st == "") and "" or " ") .. t end
            end
          end
          need(#name >= math.min(#r.name, 12), "room for the name '" .. r.name .. "' (got '" .. name .. "')")
          need(#st >= math.min(#(info.text or r.status), 26), "room for the status of " .. r.name .. " (got '" .. st .. "')")
        end
      end
      for _, d in ipairs(rt) do
        if sameCol(d.col, C.chipText) then
          local ok = false
          for _, t in ipairs(TRADEWORDS) do if t == d.s then ok = true end end
          need(ok, "her whole trade word on the chip, not '" .. d.s .. "'")
        end
      end
      -- only her lines, then the Add row right under them
      local L = win.detail.lay
      local n = #(win.planRows or {})
      need(L and L.shown == math.max(1, math.min(n, L.fit))
        and math.abs(win.addBox.y - (L.listY + L.shown * L.rowH + win.detail:met().gap)) < 1, "the Add row right under the lines")
    end
  elseif tab == "production" then
    local pv = win.prodView
    need(has("Goes in") and has("Comes out"), "the Goes in and Comes out headings")
    need(has("Food") and has(" meals") and has("Water") and has(" drinks"), "food and water, one line each")
    need(not has("Raw material with a long name"), "no line per kind of food")
    -- the ledger gives way: the chains start in the top 60% of the tab
    local ch = nil
    for _, d in ipairs(textsOf(pv)) do if d.s == "Chains" or d.s == "Trades" then ch = d end end
    need(ch ~= nil and ch.y - pv:absY() <= pv.height * 0.6, "the chains under the ledger, in view")
    -- and the first chain itself, not only its heading, at the top of the tab
    if (pv.first or 1) == 1 and #((win.data or {}).chainRows or {}) > 0 then
      local row = false
      for _, h in ipairs(pv.hits) do if h.kind == "chain" then row = true end end
      need(row, "the first chain in view under the ledger")
    end
    -- every slow step on screen in red with a red border; the reason in red under its row
    local px, py = pv:absX(), pv:absY()
    local slow = 0
    for _, h in ipairs(pv.hits) do
      if h.kind == "node" and h.data.slow then
        slow = slow + 1
        local red, border = false, false
        for _, d in ipairs(drawn) do
          if d.el == pv and d.x == px + h.x and d.y == py + h.y and d.w == h.w and d.h == h.h then
            if d.k == "rect" and sameCol(d.col, C.redRow) then red = true end
            if d.k == "border" and sameCol(d.col, C.bad) then border = true end
          end
        end
        need(red and border, "the slow step in red")
      end
    end
    if slow > 0 then
      local reason = false
      for _, d in ipairs(textsOf(pv)) do if sameCol(d.col, C.bad) and d.s:find(": ", 1, true) then reason = true end end
      need(reason, "a held-up chain's reason in red")
    end
    if kind == "off" then need(has("Production chains are off"), "the chains-off line")
    elseif kind == "error" then need(has("can't be shown right now"), "the chain-error line")
    end
  elseif tab == "stock" then
    need(has("Good"), "the Good column")
    if kind == "nocrew" then need(has("Nothing counted yet"), "the empty table words")
    else
      -- net green when gaining, red when losing; days left only when losing; every row's kind as a tag
      local okNet, okDays = true, true
      local st = textsOf(win.stockView)
      local tags, goods = 0, 0
      for _, d in ipairs(st) do
        if d.s:match("^%+") and not sameCol(d.col, C.ok) then okNet = false end
        if d.s:match("^%-%d") and not sameCol(d.col, C.bad) then okNet = false end
        if d.s == "raw" or d.s == "goods" or d.s == "loot" then tags = tags + 1 end
      end
      for _, h in ipairs(win.stockView.hits) do if h.kind == "good" then goods = goods + 1 end end
      for _, r in ipairs(DATA.stockRows or win.data.stock) do
        if (r.net or 0) >= 0 and r.daysLeft ~= nil then okDays = false end
      end
      need(okNet, "net coloured (green up, red down)")
      need(okDays, "days left only for goods running out")
      need((win.filter or "all") ~= "all" or (goods > 0 and tags == goods), "a kind tag on every row")
      -- one empty mark: a good nothing moves shows "-" in every number; a good made as fast as used reads "steady"
      local function rowOf(label)
        for _, d in ipairs(st) do if d.s == label then return d end end
      end
      local function cellsOf(row)
        local out = {}
        for _, d in ipairs(st) do
          if d.y == row.y and d.x > row.x + row.w and d.s ~= "raw" and d.s ~= "goods" and d.s ~= "loot" then out[#out + 1] = shown(d.s) end
        end
        return out
      end
      local wreck, rip = rowOf("Logs"), rowOf("Nitre")
      if wreck then
        for _, c in ipairs(cellsOf(wreck)) do need(c == "-", "'-' in every empty cell, not '" .. c .. "'") end
      end
      if rip then
        local n = 0
        for _, c in ipairs(cellsOf(rip)) do if #c >= 2 and startsWith("steady", c) then n = n + 1 end end
        need(n == 2, "'steady' for a good made as fast as it is used")
      end
      need(kind ~= "demo" or win.width < 1280 or (wreck and rip), "the steady and the empty rows in view")
    end
  end
  return miss
end

local SCENES = {}
local function runScene(font, w, h, kind, tab, extra, label, setup)
  local name = tab .. "_" .. w .. "x" .. h .. "_" .. font .. "_" .. kind .. (extra and ("_" .. extra) or "")
  local okRun, res = pcall(function()
    local win = openScene(font, w, h, kind, tab)
    if not win then return {"the window did not open"} end
    if kind == "demo" and tab == "crew" then win:select("d4") end
    if setup then setup(win) end
    frame(win)
    local p = problems(win)
    if not extra then for _, m in ipairs(content(win, kind, tab)) do p[#p + 1] = "missing: " .. m end end
    SCENES[name] = drawn
    if DUMP then
      -- in the window's own coordinates (at 1920x1080 the window is centred, not at 0,0)
      local ox, oy = win:absX(), win:absY()
      realprint(string.format("@@SCENE %s %d %d %d", name, win.width, win.height, win:titleBarHeight()))
      for _, pn in ipairs({"header", "tabStrip", "roster", "detail", "prodView", "stockView", "handsView", "areaKinds", "areaList"}) do
        local el = win[pn]
        realprint(string.format("@@P %s %d %d %d %d", pn, el:absX() - ox, el:absY() - oy, el.width, el.height))
      end
      for _, d in ipairs(drawn) do
        local c = d.col or {1, 1, 1, 1}
        if d.k == "text" then
          realprint(string.format("@@T %d %d %s %.3f %.3f %.3f %.3f %s", math.floor(d.x - ox), math.floor(d.y - oy), d.font or "Small",
            c[1] or 1, c[2] or 1, c[3] or 1, c[4] or 1, d.s))
        elseif d.k == "widget" then
          local el, txt = d.el, ""
          if d.wt == "combo" then txt = (el.options[el.selected or 0] or {}).text or ""
          elseif d.wt == "entry" then txt = el.text or "" end
          realprint(string.format("@@W %s %d %d %d %d %s", d.wt, d.x - ox, d.y - oy, d.w, d.h, txt))
        else
          realprint(string.format("@@R %s %d %d %d %d %.3f %.3f %.3f %.3f", d.k, d.x - ox, d.y - oy, d.w, d.h, c[1] or 0, c[2] or 0, c[3] or 0, c[4] or 1))
        end
      end
    end
    return p
  end)
  if not okRun then res = {"error: " .. tostring(res)} end
  return name, res
end

-- ===================== A. the matrix =====================
local FONTS = {"Small", "Medium", "Large"}
local SIZES = {{800, 600}, {1280, 800}}
local KINDS = {"demo", "hard", "finds0", "off", "error", "nocrew"}
local TABS = {"crew", "areas", "production", "stock", "hands"}
local count = 0
for _, f in ipairs(FONTS) do
  for _, sz in ipairs(SIZES) do
    for _, k in ipairs(KINDS) do
      for _, t in ipairs(TABS) do
        local name, p = runScene(f, sz[1], sz[2], k, t)
        count = count + 1
        expect("A " .. name .. ": no overlap, all inside, all there", #p == 0, table.concat(p, " | "))
      end
    end
  end
end
expect("A 180 scenes laid out", count == 180, count)

-- ===================== B. scrolled, opened, filtered, messages, away, portrait =====================
local function toEnd(p) for _ = 1, 400 do p:onWheel(1, 0) end end
local EXTRA = {
  {"crew", "rosterEnd", function(win) toEnd(win.roster) end},
  {"crew", "orderEnd", function(win)
     local L = win.detail.lay
     for _ = 1, 50 do win.detail:onWheel(1, L.listY + 1) end
   end},
  {"crew", "message", function(win)
     win.planSel = 3
     win:say(false, "Mia could not take the reloading bench: someone else is using it and her crate is full of scrap")
     win.detail:build()
   end},
  {"crew", "away", function(win) win:select("u7") end},
  {"crew", "noskill", function(win) win:select("u3") end},
  {"crew", "nowellbeing", function(win) win:select("u4") end},
  {"production", "end", function(win) toEnd(win.prodView) end},
  {"production", "chains", function(win)
     local pv = win.prodView
     for _ = 1, 400 do
       local any = false
       for _, h in ipairs(pv.hits) do if h.kind == "node" then any = true end end
       if any or pv.first >= (pv.lastFirst or 1) then break end
       pv:onWheel(1, 0)
     end
   end},
  {"production", "message", function(win)
     win.prodMsg = {ok = false, text = "NPC Crew's Animals tab didn't open: the beacon window is closed and the base has no"
       .. " beacon in range of where you stand right now"}
     win.prodView:build()
   end},
  {"stock", "end", function(win) toEnd(win.stockView) end},
  {"stock", "raw", function(win) win.filter = "raw"; win.stockView:build() end},
  {"hands", "end", function(win) toEnd(win.handsView) end},
}
for _, f in ipairs(FONTS) do
  for _, sz in ipairs(SIZES) do
    for _, x in ipairs(EXTRA) do
      local name, p = runScene(f, sz[1], sz[2], "hard", x[1], x[2], nil, x[3])
      expect("B " .. name .. ": no overlap, all inside", #p == 0, table.concat(p, " | "))
    end
  end
end

-- the Work areas tab: a worker pick open (and scrolled to its end), each kind, the lists scrolled to their ends, a
-- long answer, a Delete asking once more, another base
local AREA_SCENES = {
  {"hard", "pick", function(win) win:onAreaPick("clear2") end},
  {"hard", "pickEnd", function(win) win:onAreaPick("clear2"); toEnd(win.areaList) end},
  {"hard", "end", function(win) toEnd(win.areaList) end},
  {"hard", "kindsEnd", function(win) toEnd(win.areaKinds) end},
  {"hard", "message", function(win)
     win.areasMsg = {ok = false, text = "That area is outside the work range: its far corner is 112 tiles from the base, the limit is 75."
       .. " Delete it and draw one closer."}
     win.areaList:build()
   end},
  {"hard", "armed", function(win) win:onAreaDelete("clear1") end},
  {"hard", "plant", function(win) win:onAreaKind("plant") end},
  {"hard", "yard", function(win) win:onAreaKind("yard") end},
  {"hard", "fish", function(win) win:onAreaKind("fish") end},
  {"hard", "farm", function(win) win:onAreaKind("farm") end},
  {"hard", "pen", function(win) win:onAreaKind("pen") end},
  {"hard", "water", function(win) win:onAreaKind("water") end},
  {"hard", "base3", function(win) win:onAreaBase("b3") end},
  {"demo", "pick", function(win) win:onAreaPick("clear1") end},
  {"demo", "fish", function(win) win:onAreaKind("fish") end},
  {"demo", "yard", function(win) win:onAreaKind("yard") end},
  {"demo", "pen", function(win) win:onAreaKind("pen") end},
}
for _, f in ipairs(FONTS) do
  for _, sz in ipairs(SIZES) do
    for _, x in ipairs(AREA_SCENES) do
      local name, p = runScene(f, sz[1], sz[2], x[1], "areas", x[2], nil, x[3])
      expect("B " .. name .. ": no overlap, all inside", #p == 0, table.concat(p, " | "))
    end
  end
end
do
  -- what the pick and the armed Delete show
  local _, p = runScene("Medium", 1280, 800, "hard", "areas", "pickCheck", nil, function(win) win:onAreaPick("clear2") end)
  local w = UI.instance
  expect("B the pick: its heading, best fit first, a Pick button per row", #p == 0 and has("Who works it? Best fit first:")
    and has("Works it now") and has("Pick") and w.areaPick == "clear2", table.concat(p, " | "))
  runScene("Large", 800, 600, "hard", "areas", "pickNarrow", nil, function(win) win:onAreaPick("clear1") end)
  local more = false
  for _, d in ipairs(drawn) do if d.k == "text" and d.s:find("and %d+ more") then more = true end end
  expect("B a narrow window: who works it ends in 'and N more'", more)
  runScene("Large", 800, 600, "demo", "areas", "pickBusy", nil, function(win) win:onAreaPick("clear1") end)
  expect("B the pick says busy first", has("In the middle of something.") and has("Lucy Grey"))
  runScene("Medium", 1280, 800, "hard", "areas", "armedCheck", nil, function(win) win:onAreaDelete("clear1") end)
  expect("B Delete asks once more: Really delete?, nothing deleted yet", has("Really delete?") and #AREA_CALLS == 0, table.concat(AREA_CALLS, ","))
  runScene("Medium", 1280, 800, "hard", "areas", "yardCheck", nil, function(win) win:onAreaKind("yard") end)
  expect("B the wood yard: no Who works it, its foresters as Logs from", not has("Who works it") and has("Logs from: ")
    and has("logs stay there"))
  runScene("Medium", 1280, 800, "demo", "areas", "penCheck", nil, function(win) win:onAreaKind("pen") end)
  expect("B pens: the Animals tab button and how a pen is drawn, no Delete", has("Animals tab (NPC Crew)")
    and has("animal zone tool") and not has("Delete"))
  runScene("Medium", 1280, 800, "demo", "areas", "fishCheck", nil, function(win) win:onAreaKind("fish") end)
  expect("B fishing: the fish crate button and its note", has("Fish crate (NPC Crew)") and has("The fish crate is set."))
  if UI.instance then UI.instance:close() end
end

-- a refusal with its next step: the reason and its button under the job row, at full HD and in narrow windows
local FIXSIZES = {{"Small", 1920, 1080}, {"Medium", 1920, 1080}, {"Large", 1920, 1080}, {"Medium", 800, 600}, {"Large", 800, 600},
  {"Large", 1280, 800}}
for _, sc in ipairs(FIXSIZES) do
  local name, p = runScene(sc[1], sc[2], sc[3], "demo", "crew", "fix", nil, function(win)
    win:select("d7")
    win.jobBox:clear(); win.jobBox:addOptionWithData("Base job: forester", "forest"); win.jobBox.selected = 1
    win:say(false, "Sam Ortiz: draw a forest zone", {key = "forest", label = "Draw a forest area",
      tip = "NPC Crew's forest tool: drag out the area, then press Finish.", run = function() end})
    win.detail:build()
  end)
  expect("B " .. name .. ": the refusal and its button, clear of everything", #p == 0 and has("draw a forest zone")
    and UI.instance and UI.instance.fixBtn.visible ~= false, table.concat(p, " | "))
end
-- the Economy tab at full HD and in a narrow window, Medium and Large text (the previews), and the narrow one scrolled
-- to its chains
local function toChains(win)
  local pv = win.prodView
  for _ = 1, 400 do
    local any = false
    for _, h in ipairs(pv.hits) do if h.kind == "node" then any = true end end
    if any or pv.first >= (pv.lastFirst or 1) then break end
    pv:onWheel(1, 0)
  end
end
for _, f in ipairs({"Medium", "Large"}) do
  for _, k in ipairs({"demo", "hard"}) do
    local name, p = runScene(f, 1920, 1080, k, "production")
    expect("B " .. name .. ": the Economy tab at full HD, clean and all there", #p == 0, table.concat(p, " | "))
  end
  local name, p = runScene(f, 800, 600, "demo", "production", "chains", nil, toChains)
  expect("B " .. name .. ": the Economy tab's chains in a narrow window, clean", #p == 0 and has("Open the Animals tab") ~= nil,
    table.concat(p, " | "))
end

-- the 3D portrait (NPC Crew's shared model): one square box in the detail panel, clear of text and buttons
local PORT = nil
BanditsNPC = {Portrait = {
  Show = function(owner, z, x, y, w, h)
    PORT = {owner = owner, z = z}
    drawn[#drawn + 1] = {k = "widget", wt = "portrait", x = owner:absX() + x, y = owner:absY() + y, w = w, h = h, el = owner}
    return true
  end,
  Claim = function() end, Hide = function(owner) if PORT and PORT.owner == owner then PORT = nil end end}}
for _, f in ipairs(FONTS) do
  for _, sz in ipairs(SIZES) do
    for _, k in ipairs({"hard", "demo"}) do
      local name, p = runScene(f, sz[1], sz[2], k, "crew", "portrait", nil, function(win) if k == "demo" then win:select("d4") end end)
      expect("B " .. name .. ": the portrait box clear of everything", #p == 0 and PORT ~= nil and not has("no 3D picture"), table.concat(p, " | "))
    end
  end
end
local winP = openScene("Medium", 1280, 800, "hard", "crew")
frame(winP)
expect("B with the portrait: no initials drawn under it", PORT ~= nil and PORT.z ~= nil and not has("no 3D picture"))
winP:select("u7")                                    -- away: no body to show
frame(winP)
expect("B a member out of range: initials and 'out of range', no portrait call", has("out of range") ~= nil and PORT == nil)
expect("B out of range: where, the last status and the queued orders", has("Out of range, 95 tiles north-east of you") ~= nil
  and has("Last seen") ~= nil and has("Working: 5.56x45mm") ~= nil and has("Queued") ~= nil and has("Hunting, keep 300") ~= nil)
expect("B the card says where they sleep (81)", has("Sleeps in") ~= nil and has("average bed, crew quarters (given by hand)") ~= nil)
winP:showTab("stock")
expect("B another tab hides the portrait", PORT == nil)
winP:close()
BanditsNPC = nil

-- without NPC Crew's portrait module: one model of our own, built once, moved between members and windows
ISUI3DModel = modelClass()
UI.model = nil                                        -- the scenes above had no ISUI3DModel
local w1 = openScene("Small", 1280, 800, "hard", "crew")
frame(w1)
w1:select("u2"); frame(w1)
w1:close()
local w2 = openScene("Small", 1280, 800, "hard", "crew")
frame(w2)
expect("B our own portrait: one model for every member and window", MODELS == 1 and UI.model and UI.model.parent == w2.detail
  and UI.model.char ~= nil, MODELS)
w2:close()
expect("B closing takes the model off the window", UI.model.parent == nil)
ISUI3DModel = nil

-- ===================== C. nothing heavy per frame =====================
local wc = openScene("Medium", 1280, 800, "hard", "production")
local calls0 = CHAIN_CALLS
for _ = 1, 10 do frame(wc); wc:update() end
expect("C ten frames: no chain reads", CHAIN_CALLS == calls0, CHAIN_CALLS - calls0)
NOW = NOW + 5000; GAMEH = GAMEH + 3 / 60
wc:update()
expect("C a few game minutes later: one read", CHAIN_CALLS == calls0 + 1, CHAIN_CALLS - calls0)
wc:showTab("stock")
expect("C a tab switch reads fresh", CHAIN_CALLS == calls0 + 2)
-- the hover box stays inside its panel
wc:showTab("production")
frame(wc)
local hit = nil
for _, h in ipairs(wc.prodView.hits) do
  if (h.kind == "node" or h.kind == "line") and h.x + h.w > wc.prodView.width * 0.8 and #(h.tip or "") > 60 then hit = h end
end
HOVER, MX, MY = wc.prodView, (hit and hit.x + hit.w - 2) or 0, (hit and hit.y + hit.h - 2) or 0
drawn = {}
wc.prodView:drawTip()
local tipOk = #drawn > 2
for _, d in ipairs(drawn) do if not inside(d, rectOf(wc.prodView)) then tipOk = false end end
expect("C a long hover tip wraps inside its panel", hit ~= nil and tipOk, #drawn)
HOVER = nil
wc:close()

-- ===================== E. wider fonts and big font scales =====================
-- The stand-in widths are a guess: the game's fonts run 10-15% wider, and a 2x font scale doubles them. At those the
-- profile must still fit its panel, every box and button inside it and clear of the text: it drops to a smaller text
-- size when even its leanest level would not fit, and scrolls when not even Small fits, so nothing is out of reach.
local function fontScale(cw, fh) for i, k in ipairs(FONTS) do CW[k], FH[k] = cw[i], fh[i] end end
local SCALES = {
  {"wider", {8, 10, 13}, {16, 19, 26}, {{800, 600}, {1280, 800}}},
  {"2x", {14, 18, 24}, {26, 34, 46}, {{1440, 900}, {1280, 800}, {800, 600}}},
}
-- every profile control in view at some scroll position (all at once when the profile does not scroll), and the crew
-- tab clean at each position (the tab row above is not part of this: at 2x below 1440 wide it is its own problem)
local function reach(win)
  local out, seen = {}, {}
  local det = win.detail
  if not win.selRow then return {"nobody selected"} end
  for _ = 1, 80 do
    frame(win)
    for _, p in ipairs(problems(win, win.crewView)) do if #out < 4 then out[#out + 1] = p end end
    for _, wd in ipairs(det.widgets) do if wd.visible ~= false then seen[wd] = true end end
    if not det.sc then break end
    local before = det.sc
    det.sc = before + 25
    det:build()
    if det.sc == before then break end
  end
  for _, wd in ipairs(det.widgets) do
    if not seen[wd] and (wd ~= win.fixBtn or win.fix) then out[#out + 1] = "never in view: " .. tostring(wd.title or wd.widget) end
  end
  return out
end
local E_EXTRA = {
  {nil, nil},
  {"message", function(win)
     win.planSel = 3
     win:say(false, "Mia could not take the reloading bench: someone else is using it and the crate is full of scrap")
     win.detail:build()
   end},
  {"orderEnd", function(win) for _ = 1, 50 do win.detail:onWheel(1, win.detail.lay.listY + 1 - (win.detail.sc or 0)) end end},
  {"fix", function(win)
     win:say(false, "Mia: draw a forest zone", { key = "forest", label = "Draw a forest area", tip = "NPC Crew's forest tool.",
       run = function() return true, "", "tool" end })
     win.detail:build()
   end},
}
for _, sc in ipairs(SCALES) do
  fontScale(sc[2], sc[3])
  for _, f in ipairs(FONTS) do
    for _, sz in ipairs(sc[4]) do
      for _, k in ipairs({"hard", "demo"}) do
        for _, x in ipairs(E_EXTRA) do
          local p = {}
          local name, rp = runScene(f, sz[1], sz[2], k, "crew", sc[1] .. (x[1] and ("_" .. x[1]) or ""), nil, function(win)
            if x[2] then x[2](win) end
            p = reach(win)
          end)
          for _, e in ipairs(rp) do if e:find("^error") or e:find("did not open") then p[#p + 1] = e end end
          expect("E " .. name .. ": the profile fits, every control in reach", #p == 0, table.concat(p, " | "))
        end
      end
    end
  end
end
-- the scrolling profile: the wheel over it scrolls it, over a scrolling order list the list; its bar pages
do
  local ws = openScene("Large", 800, 600, "hard", "crew")
  local det = ws.detail
  local sc0 = det.sc
  det:onWheel(1, 2)
  local sc1 = det.sc
  expect("E 2x in 800x600: the profile scrolls, the wheel moves it", det.lay.scroll == true and sc0 == 0 and (sc1 or 0) > 0,
    tostring(sc0) .. " -> " .. tostring(sc1))
  det.sc = 0; det:build()
  local first0 = det.orderFirst
  det:onWheel(1, det.lay.listY + 1)
  expect("E the wheel over the order list scrolls its lines, not the profile", det.sc == 0 and det.orderFirst == (first0 or 1) + 1,
    tostring(det.sc) .. " " .. tostring(det.orderFirst))
  local bar = nil
  for _, h in ipairs(det.hits) do if h.kind == "pscroll" then bar = h end end
  if bar then det:onHit(bar, bar.x + 1, bar.y + bar.h - 1) end
  expect("E a click low on the profile's bar pages down", bar ~= nil and (det.sc or 0) > 0, det.sc)
  ws:close()
end
fontScale({7, 9, 12}, {13, 17, 23})

-- ===================== F. a member who leaves takes the picked line along =====================
-- The selected member left the crew: the next refresh selects the first one, and nothing of the last one's carries
-- over (a picked line, the answer, the Keep box), so a Set keep or Take out click right after changes nothing.
do
  local wf = openScene("Medium", 1280, 800, "hard", "crew")
  local SET = {}
  local realSet = E.setTarget
  E.setTarget = function(uid, name, v) SET[#SET + 1] = {uid, name, v}; return true, "ok" end
  wf:select("u5")
  wf.planSel = 3
  wf.keepEntry:setText("77")
  wf:say(false, "could not do that")
  for i, r in ipairs(DATA.rows) do if r.uid == "u5" then table.remove(DATA.rows, i); break end end
  wf:refresh(false)
  expect("F the selected member left: the first one selected, no line picked, no answer, an empty Keep box",
    wf.sel == DATA.rows[1].uid and wf.planSel == nil and wf.msg == nil and wf.keepEntry:getText() == "",
    tostring(wf.sel) .. " " .. tostring(wf.planSel) .. " " .. tostring(wf.msg) .. " '" .. tostring(wf.keepEntry:getText()) .. "'")
  wf.keepEntry:setText("5")
  wf:onKeep()
  wf:onRemove()
  expect("F Set keep and Take out right after change nothing", #SET == 0, #SET)
  -- the same on a click: the Keep box of the last member is emptied
  wf.planSel = 2
  wf.keepEntry:setText("40")
  wf:select("u3")
  expect("F a click on another member empties the Keep box and the picked line", wf.planSel == nil and wf.keepEntry:getText() == "")
  E.setTarget = realSet
  wf:close()
end

-- ===================== G. the tab row's hint tip shows whole =====================
-- The hint's tip is ~100 letters; the strip is one line tall. Hovering it shows every word, on a few lines under the
-- strip, inside the window, drawn after (over) the tab's content.
do
  local shownTabs = 0
  for _, tab in ipairs(TABS) do
    local wg = openScene("Medium", 1280, 800, "demo", tab)
    frame(wg)
    local strip = wg.tabStrip
    local hit = nil
    for _, h in ipairs(strip.hits) do if h.kind == "hint" then hit = h end end
    if hit then
      shownTabs = shownTabs + 1
      local own = 0                                   -- what the strip draws without the tip
      for _, d in ipairs(drawn) do if d.el == strip then own = own + 1 end end
      HOVER, MX, MY = strip, hit.x + 2, hit.y + 2
      frame(wg)
      local words, lastContent, firstTip, inWin, k = {}, 0, nil, true, 0
      local th = wg:titleBarHeight()
      local winR = {x = wg:absX(), y = wg:absY() + th, w = wg.width, h = wg.height - th}
      for i, d in ipairs(drawn) do
        if d.el == strip then
          k = k + 1
          if k > own then
            firstTip = firstTip or i
            if d.k == "text" then words[#words + 1] = d.s end
            if not inside(d, winR) then inWin = false end
          end
        elseif under(d.el, wg.crewView) or under(d.el, wg.prodView) or under(d.el, wg.stockView) or under(d.el, wg.areasView) then
          lastContent = i
        end
      end
      local tip = table.concat(words, " ")
      expect("G " .. tab .. ": the hint's tip shows whole", tip == UI.TAB_TIP[tab], tip)
      expect("G " .. tab .. ": on several lines, inside the window, over the content", #words >= 2 and inWin
        and firstTip ~= nil and firstTip > lastContent, #words .. " " .. tostring(firstTip) .. " " .. lastContent)
      HOVER = nil
    end
    wg:close()
  end
  expect("G a hint on at least two tabs", shownTabs >= 2, shownTabs)
end

-- ===================== H. one squad read a refresh, only the shown tab built, no re-measuring on a scroll ==========
do
  local wh = openScene("Medium", 1280, 800, "hard", "crew")
  -- 76 reads NPC Crew's squad once for every lookup between readBegin and readEnd: the refresh opens one read
  local depth, begins, outside = 0, 0, 0
  local rb, re, wr, fd, pr = E.readBegin, E.readEnd, E.workerRows, E.find, E.planRows
  E.readBegin = function() begins = begins + 1; depth = depth + 1 end
  E.readEnd = function() depth = depth - 1 end
  local function inRead(fn) return function(...) if depth == 0 then outside = outside + 1 end; return fn(...) end end
  E.workerRows, E.find, E.planRows = inRead(wr), inRead(fd), inRead(pr)
  local builds = {}
  for _, k in ipairs({"prodView", "stockView", "roster", "detail"}) do
    local el = wh[k]
    local real = el.build
    el.build = function(self) builds[k] = (builds[k] or 0) + 1; return real(self) end
  end
  wh:refresh(false)
  expect("H a refresh: one squad read for all its lookups", begins == 1 and depth == 0 and outside == 0,
    begins .. " " .. depth .. " " .. outside)
  wh:select("u3")
  expect("H a click on a member: one squad read", begins == 2 and depth == 0 and outside == 0, begins .. " " .. outside)
  expect("H a refresh builds the shown tab only", (builds.roster or 0) >= 1 and (builds.detail or 0) >= 1
    and not builds.prodView and not builds.stockView, tostring(builds.prodView) .. " " .. tostring(builds.stockView))
  wh:showTab("stock")
  expect("H the stock tab is built when shown", (builds.stockView or 0) >= 1)
  E.readBegin, E.readEnd, E.workerRows, E.find, E.planRows = rb, re, wr, fd, pr
  -- a wheel notch on the stock table moves the rows: no cell is worded or measured again
  local st = wh.stockView
  frame(wh)
  local cellsCalls, measures = 0, 0
  local realCells, realTM = UI.stockCells, getTextManager
  UI.stockCells = function(r) cellsCalls = cellsCalls + 1; return realCells(r) end
  getTextManager = function()
    local tm = realTM()
    local mx = tm.MeasureStringX
    tm.MeasureStringX = function(...) measures = measures + 1; return mx(...) end
    return tm
  end
  st:onWheel(1)
  local notch, notchCells = measures, cellsCalls
  measures = 0
  st.colCache = nil                                   -- the same view built from scratch
  st:build()
  UI.stockCells, getTextManager = realCells, realTM
  local nRows = #(wh.data.stock or {})
  expect("H a stock wheel notch: no cell worded or measured again", nRows > 8 and (st.first or 1) > 1
    and notchCells == 0 and measures - notch >= nRows * #UI.COLS,
    nRows .. " rows, " .. notchCells .. " cells, notch " .. notch .. " vs fresh " .. measures .. " measures")
  wh:close()
end

-- ===================== I. a refusal comes with its next step =====================
-- King: "i can't even assign him the job beacuse it says to draw zones first.... the whole system is fucked". A refusal
-- with a next step (63's OPEN action) shows its button right under the job row; the button runs it; a drag tool sends
-- the window aside, and it opens again on that member with the answer (M.showSetup).
local function sectionI(expect)
  local function click(b) b.onclick(b.target, b) end
  local wi = openScene("Medium", 1280, 800, "hard", "crew")
  wi:select("u5")
  local ACT = { key = "forest", label = "Draw a forest area", tip = "NPC Crew's forest tool.", run = function() end }
  local realAssign, realRun = E.assign, E.runSetup
  local RUNS, RUNR = {}, { true, "Drag out the forest area for Mia, then press Finish.", "tool" }
  E.assign = function() return false, "Mia: draw a forest zone", ACT end
  E.runSetup = function(pl, uid, act) RUNS[#RUNS + 1] = { pl, uid, act }; return RUNR[1], RUNR[2], RUNR[3] end
  wi.jobBox:clear(); wi.jobBox:addOptionWithData("Forester", "forest"); wi.jobBox.selected = 1
  wi:onAssign()
  frame(wi)
  local L = wi.detail.lay
  local p = problems(wi, wi.crewView)
  expect("I a refusal with a next step: its button shows under the job row with its own label",
    wi.fix == ACT and wi.fixBtn.visible ~= false and wi.fixBtn.title == "Draw a forest area" and L.fixRow
      and wi.fixBtn.y >= L.jobY + 1 and wi.fixBtn.y < L.titleY and #p == 0, table.concat(p, " | "))
  expect("I the reason sits beside the button", has("Mia: draw a forest zone"))
  -- the button runs the action for the selected member; a drag tool closes the window
  click(wi.fixBtn)
  expect("I the button runs the action for that member", #RUNS == 1 and RUNS[1][2] == "u5" and RUNS[1][3] == ACT)
  expect("I a drag tool: the window steps aside", UI.instance == nil and wi.closed == true)
  -- Finish: the window opens again on that member with the answer, no button
  E.showSetup(nil, "u5", true, "Mia -> forester: works the new forest area")
  local w2 = UI.instance
  frame(w2)
  expect("I the answer: the window opens again on that member, the answer in green, no button",
    w2 ~= nil and w2.sel == "u5" and w2.msg == "Mia -> forester: works the new forest area" and w2.msgOk == true
      and w2.fix == nil and w2.fixBtn.visible == false and has("Mia -> forester"))
  -- a failed answer brings the button back (out of range)
  E.showSetup(nil, "u5", false, "Mia: that forest area is outside the work range", ACT)
  frame(w2)
  expect("I a failed answer keeps the button to try again", UI.instance == w2 and w2.fix == ACT and w2.fixBtn.visible ~= false)
  -- a window step (no drag tool): the answer, the window stays
  RUNR = { true, "NPC Crew's Storage tab is open: press Set intake crate and click a crate, then press Assign again." }
  click(w2.fixBtn)
  expect("I a window step: the window stays with the answer and no button",
    UI.instance == w2 and w2.msgOk == true and w2.fix == nil and #RUNS == 2)
  RUNR = { false, "NPC Crew's forest tool isn't there" }
  w2:say(false, "Mia: draw a forest zone", ACT)
  click(w2.fixBtn)
  expect("I the step failed: the reason, and the button stays", w2.msg == "NPC Crew's forest tool isn't there" and w2.fix == ACT)
  w2:select("u3")
  expect("I another member picked: no button", w2.fix == nil)
  w2:say(false, "no zone", { label = "x" })
  expect("I an answer with no runnable step shows no button", w2.fix == nil)
  w2:close()
  -- a "needs you" status with a next step: its button shows by itself, beside the status in the warning colour
  local w3 = openScene("Medium", 1920, 1080, "hard", "crew")
  local nr = DATA.rows[3]
  nr.status, nr.kind = "needs you: no reloading bench", "needs"
  nr.fix = {key = "bench", label = "Find a bench", tip = "Same as Assign for their trade.", run = function() end}
  w3:refresh(false)
  w3:select(nr.uid)
  frame(w3)
  expect("I a needs-you status: its button shows without an Assign", w3.fixBtn.visible ~= false and w3.fixBtn.title == "Find a bench"
    and has("Needs you: no reloading bench") ~= nil)
  RUNR = { true, "Hal Becker -> reloading (reloading bench)" }
  click(w3.fixBtn)
  expect("I its button runs that step for that member", RUNS[#RUNS][2] == nr.uid and RUNS[#RUNS][3] == nr.fix)
  -- the card of a member out of range with orders waiting: where on one line, the orders under it
  expect("I a card out of range: where, then the orders waiting", has("Queued: Hunting") ~= nil)
  E.assign, E.runSetup = realAssign, realRun
  w3:close()
end
sectionI(expect)

-- ===================== J. the Economy tab: what goes in, what comes out, the chains =====================
-- King (1 Dec 2026): "just have a what goes into the pipeline and what comes out... make things simple and clear".
-- Food and water one line each (never a lollipop), the materials one line a chain, a line per product; each chain a
-- row left to right, the slowest link in red with its reason and, when King has something to open, its button.
local function sectionJ(expect)
  local function texts(el, col)
    local out = {}
    for _, d in ipairs(drawn) do if d.k == "text" and d.el == el and (not col or sameCol(d.col, col)) then out[#out + 1] = d.s end end
    return table.concat(out, " | ")
  end
  local function hitOf(pv, kind, pred)
    for _, h in ipairs(pv.hits) do if h.kind == kind and (not pred or pred(h)) then return h end end
    return nil
  end
  local function press(pv, h) if h then pv:onMouseDown(h.x + 1, h.y + 1) end end
  local function click(b) b.onclick(b.target, b) end
  STEPS, STEP_RUNS, PLANNER_OPENS = {}, {}, 0
  local wj = openScene("Medium", 1920, 1080, "demo", "production")
  frame(wj)
  local pv = wj.prodView
  local C = UI.C
  expect("J the tab is called Economy, its badge counts the held-up chains in red", has("Economy") ~= nil
    and wj.tabStrip:badge("production") ~= nil and wj.tabStrip:badge("production").n == "3"
    and sameCol(wj.tabStrip:badge("production").col, C.redBtn), wj.tabStrip:badge("production") and wj.tabStrip:badge("production").n)
  expect("J food: one line, meals a day, how long the base's food lasts, today small", has("Food") and has("12 meals")
    and has("lasts 5.3 days") and has("today 9"), texts(pv))
  expect("J water: one line", has("Water") and has("10 drinks") and has("today 8"))
  expect("J never a line per kind of food (no lollipop)", not has("Lollipop"))
  expect("J goes in: what each chain takes in that no step makes, one line a chain", has("Animal dung 3") and has("Bed sheets 2")
    and has("Pots and pans 3") and has("Logs 0") and not has("Scrap metal 4"), texts(pv))
  local outs = {}
  for _, h in ipairs(pv.hits) do if h.kind == "line" and h.data and not h.data.list and h.data.name ~= "Food" and h.data.name ~= "Water" then
    outs[#outs + 1] = h.data.name .. " " .. h.data.value end end
  expect("J comes out: a line per product, made minus used a day", table.concat(outs, ", ") == "5.56 rounds 36, Scrap metal 6, Planks 0, Bandages 4",
    table.concat(outs, ", "))
  expect("J ... with today small beside it (75's ledger)", has("today 40") ~= nil)
  -- the chains
  local nit = hitOf(pv, "fix", function(h) return h.data.key == "nitre" end)
  local bld = hitOf(pv, "fix", function(h) return h.data.key == "build" end)
  local pow = hitOf(pv, "fix", function(h) return h.data.key == "powder" end)
  local red = texts(pv, C.bad)
  expect("J the slowest link in red with its reason", red:find("Animal dung: ", 1, true) ~= nil and red:find("Charcoal kiln: Needs a charcoal pit", 1, true) ~= nil
    and red:find("Logs: No forester: nobody cuts logs", 1, true) ~= nil, red)
  expect("J a button only where King has something to open (the Animals tab, Best jobs; none for a kiln to build)",
    nit ~= nil and nit.data.fix.label == "Open the Animals tab" and bld ~= nil and bld.data.fix.label == "Best jobs" and pow == nil
      and has("Open the Animals tab") and has("Best jobs"))
  local okRows = hitOf(pv, "node", function(h) return h.data.label == "5.56 rounds" end)
  expect("J a chain with nothing held up: its steps, no red", okRows ~= nil and not okRows.data.slow and okRows.data.value == "36")
  -- the buttons
  press(pv, nit)
  frame(wj)
  expect("J the Animals button opens NPC Crew's tab; the answer above the ledger, in green", STEP_RUNS[#STEP_RUNS] == "animals"
    and UI.instance == wj and wj.prodMsg and wj.prodMsg.ok == true and has("NPC Crew's Animals tab is open.") ~= nil)
  local opens = PLANNER_OPENS
  pv = wj.prodView
  press(pv, hitOf(pv, "fix", function(h) return h.data.key == "build" end))
  expect("J the Best jobs button on a row opens the job planner", PLANNER_OPENS == opens + 1)
  -- a drag tool: the window steps aside, the answer opens it again on this tab
  local rows = wj.data.chainRows
  for _, r in ipairs(rows) do if r.key == "nitre" then r.fix.run = function() return true, "Drag out the area, then press Finish.", "tool" end end end
  press(wj.prodView, hitOf(wj.prodView, "fix", function(h) return h.data.key == "nitre" end))
  expect("J a drag tool: the window steps aside", UI.instance == nil and wj.closed == true)
  E.showStep(nil, false, "No new animal zone was saved. Draw it again.")
  local w2 = UI.instance
  frame(w2)
  expect("J its answer: the window opens again on the Economy tab with the answer in red", w2 ~= nil and w2.tab == "production"
    and w2.prodMsg and w2.prodMsg.ok == false and has("No new animal zone was saved.") ~= nil)
  w2:showTab("stock")
  frame(w2)
  expect("J the Stock tab: no lollipop either", not has("Lollipop"))
  E.showStep(nil, true, "NPC Crew's Animals tab is open again.")
  frame(w2)
  expect("J an answer while another tab is open: back on the Economy tab with it", UI.instance == w2 and w2.tab == "production"
    and has("NPC Crew's Animals tab is open again.") ~= nil)
  w2:showTab("stock")
  w2:showTab("production")
  frame(w2)
  expect("J a tab switch clears the answer", w2.prodMsg == nil and not has("No new animal zone"))
  -- Best jobs in the tab row
  opens = PLANNER_OPENS
  expect("J Best jobs: lit when the planner is there", w2.jobsBtn.enable == true and w2.jobsBtn.title == "Best jobs")
  click(w2.jobsBtn)
  expect("J Best jobs opens the job planner", PLANNER_OPENS == opens + 1)
  w2:close()
  local wh = openScene("Medium", 1920, 1080, "hard", "production")
  frame(wh)
  expect("J Best jobs: greyed, with why, without the planner", wh.jobsBtn.enable == false
    and tostring(wh.jobsBtn.tooltip):find("isn't loaded", 1, true) ~= nil)
  click(wh.jobsBtn)
  wh:close()
  local wo = openScene("Medium", 1280, 800, "hard", "production")
  wo.prodView.first = wo.prodView.lastFirst
  wo.prodView:build()
  frame(wo)
  expect("J at the end: Bring back and the rare finds, a line each", has("Bring back (boosts output):") ~= nil and has("Rare finds:") ~= nil)
  wo:close()
  local wd = openScene("Medium", 1280, 800, "demo", "production")
  wd.prodView.first = wd.prodView.lastFirst
  wd.prodView:build()
  frame(wd)
  local gold = {}
  for _, d in ipairs(textsOf(wd.prodView)) do if sameCol(d.col, C.gold) then gold[#gold + 1] = d.s end end
  local gs = table.concat(gold, " ")
  expect("J the rare finds whole on a 1280 window (a second line, not cut)", gs:find("Night vision goggles (", 1, true) ~= nil
    and gs:find("by Lucy)", 1, true) ~= nil and not gs:find("...", 1, true), gs)
  wd:close()
  local wf = openScene("Medium", 1280, 800, "off", "production")
  frame(wf)
  expect("J chains off: says so, the trades instead", has("Production chains are off") ~= nil)
  wf:showTab("stock")
  frame(wf)
  expect("J chains off, the Stock tab: no row per kind of food", not has("Raw material"))
  wf:close()
  -- the tab row at a 2x font scale (game fonts doubled): the tabs never run under Best jobs, Work days or Text size
  fontScale({14, 18, 24}, {26, 34, 46})
  local bad = {}
  for _, f in ipairs(FONTS) do
    for _, sz in ipairs({{1920, 1080}, {1440, 900}, {1280, 800}, {800, 600}}) do
      local w = openScene(f, sz[1], sz[2], "demo", "crew")
      frame(w)
      local strip = rectOf(w.tabStrip)
      for _, d in ipairs(drawn) do
        if d.k == "text" and d.el == w.tabStrip and not inside(d, strip) then bad[#bad + 1] = f .. sz[1] .. ": tab text out of its strip " .. where(d) end
      end
      local btns = {w.jobsBtn, w.workBtn, w.textBtn}
      for i, b in ipairs(btns) do
        local r = rectOf(b)
        if overlaps(r, strip) then bad[#bad + 1] = f .. sz[1] .. ": " .. b.title .. " over the tabs" end
        if r.x < w:absX() or r.x + r.w > w:absX() + w.width then bad[#bad + 1] = f .. sz[1] .. ": " .. b.title .. " outside" end
        if #b.title * CW[b.font] > b.width then bad[#bad + 1] = f .. sz[1] .. ": " .. b.title .. " cut" end
        for j = i + 1, #btns do if overlaps(r, rectOf(btns[j])) then bad[#bad + 1] = f .. sz[1] .. ": buttons overlap" end end
      end
      if overlaps(rectOf(w.textBtn), rectOf(w.crewView)) then bad[#bad + 1] = f .. sz[1] .. ": buttons over the tab's content" end
      w:close()
    end
  end
  fontScale({7, 9, 12}, {13, 17, 23})
  expect("J 2x fonts, 800 to 1920 wide: the tab row clear of its buttons", #bad == 0, table.concat(bad, " | "))
end
sectionJ(expect)

-- ===================== K. the Hands off tab =====================
-- King: "ok add the hands off section and switch now". The switch flips 79's automatic mode and the tab follows; the
-- amber cards are what only King can do, each with the button that helps; the crates, pens and filed goods read as a
-- label and its value; the whole list scrolls to its last line; 76's view says plainly when it can't work.
local function sectionK(expect)
  local function hitOf(pv, kind, pred)
    for _, h in ipairs(pv.hits) do if h.kind == kind and (not pred or pred(h)) then return h end end
    return nil
  end
  local function press(pv, h) if h then pv:onMouseDown(h.x + 1, h.y + 1) end end
  local function textsHere(el, pre, col)
    for _, d in ipairs(drawn) do
      if d.k == "text" and d.el == el and d.s:sub(1, #pre) == pre and (not col or sameCol(d.col, col)) then return d end
    end
    return nil
  end
  local C = UI.C
  STEPS, STEP_RUNS, PLANNER_OPENS, TOGGLES = {}, {}, 0, 0
  local w = openScene("Medium", 1920, 1080, "demo", "hands")
  frame(w)
  local hv = w.handsView
  expect("K the tab is called Hands off, its badge counts the three amber cards", has("Hands off")
    and w.tabStrip:badge("hands") ~= nil and w.tabStrip:badge("hands").n == "3", w.tabStrip:badge("hands") and w.tabStrip:badge("hands").n)
  expect("K the switch reads ON, lit green", textsHere(hv, "Hands off: ON") ~= nil and hasFill(C.on, hv))
  expect("K the sentence says what it does", textsHere(hv, "ON: the crew's goods go into your storage") ~= nil)
  expect("K needs: no manure crate (the base has its own pen)", textsHere(hv, "No manure crate: place an empty box near the") ~= nil)
  expect("K needs: goods with no storage that has room", textsHere(hv, "3 items in the crew's crates have no storage") ~= nil)
  expect("K needs: the pen two crew bases share, with the Animals tab button", textsHere(hv, "Pen \"Cow pasture\" is in reach") ~= nil
    and textsHere(hv, "Open the Animals tab", C.white) ~= nil)
  expect("K no amber card for what is set up (the collection crate, the coop's keeper)", not has("No collection crate")
    and not has("has no keeper"))
  expect("K crates: which box, set for you or by you", textsHere(hv, "Crate at 10512,9420, set for you") ~= nil
    and textsHere(hv, "Wooden Crate at 10508,9431, set by you") ~= nil and textsHere(hv, "none yet", C.warn) ~= nil)
  expect("K pens: keeper, raking and troughs in plain words", textsHere(hv, "Mia keeps it; raking on; troughs: 1 water, 1 feed") ~= nil
    and textsHere(hv, "in reach of two crew bases: yours to set up", C.warn) ~= nil)
  expect("K filed lately: how many of what, into which box, from which crate", textsHere(hv, "12 Carrots") ~= nil
    and textsHere(hv, "into Fridge at 10515,9422 (from the collection crate)") ~= nil)
  expect("K no coordinates key or item id on screen", not has("10500x9400x0") and not has("Base."))
  -- the Animals tab button
  press(hv, hitOf(hv, "fix"))
  frame(w)
  expect("K the button opens NPC Crew's Animals tab and its answer shows here", STEP_RUNS[1] == "animals"
    and textsHere(w.handsView, "NPC Crew's Animals tab is open.", C.ok) ~= nil, table.concat(STEP_RUNS, ","))
  -- the switch
  press(w.handsView, hitOf(w.handsView, "toggle"))
  frame(w)
  expect("K the switch flips hands off and the tab follows: OFF, no amber cards, no badge", TOGGLES == 1 and HANDS_ON == false
    and textsHere(w.handsView, "Hands off: OFF") ~= nil and textsHere(w.handsView, "OFF: the crew keep their goods") ~= nil
    and not has("No manure crate") and w.tabStrip:badge("hands") == nil, TOGGLES)
  press(w.handsView, hitOf(w.handsView, "toggle"))
  frame(w)
  expect("K and back ON", TOGGLES == 2 and HANDS_ON == true and textsHere(w.handsView, "Hands off: ON") ~= nil)
  press(w.handsView, hitOf(w.handsView, "fix"))
  w:showTab("crew")
  expect("K a tab switch clears the answer", w.handsMsg == nil)
  w:close()
  -- 2 Dec 2026 (84_CrewHunger): 76's food card comes first; below 2 days of food it is red, and so is the tab's badge
  do
    local keepCard = E.foodCard
    local function foodScene(tone, text)
      E.foodCard = function() return {need = {text = text, tip = "t", fix = E.plannerStep(), tone = tone, key = "food"}} end
      local wf = openScene("Medium", 1920, 1080, "demo", "hands")
      frame(wf)
      return wf
    end
    local wf = foodScene("bad", "Food for 1.4 days: 6,120 kcal in storage, the crew of 2 eat 4,400 kcal a day.")
    local fv = wf.handsView
    local bdg = wf.tabStrip:badge("hands")
    expect("K food for 1.4 days: a red card on top, Best jobs at its right", textsHere(fv, "Food for 1.4 days") ~= nil
      and hasFill(C.redRow, fv) and (E.plannerStep() == nil or textsHere(fv, "Best jobs", C.white) ~= nil))
    expect("K ... and the tab's badge is red (four cards)", bdg and bdg.n == "4" and sameCol(bdg.col, C.redBtn), bdg and bdg.n)
    wf:close()
    wf = foodScene(nil, "Food for 3.4 days: 15,000 kcal in storage, the crew of 2 eat 4,400 kcal a day.")
    bdg = wf.tabStrip:badge("hands")
    expect("K food for 3.4 days: an amber card, no red, the badge amber", textsHere(wf.handsView, "Food for 3.4 days") ~= nil
      and not hasFill(C.redRow, wf.handsView) and bdg and sameCol(bdg.col, C.amberFill))
    wf:close()
    E.foodCard = keepCard
  end
  -- everything at once: three bases, the list scrolls to its last filed line, nothing overlaps at any position
  local wh = openScene("Large", 800, 600, "hard", "hands")
  frame(wh)
  local okAll, last = true, nil
  for _ = 1, 400 do
    local p = problems(wh)
    if #p > 0 then okAll = false; last = table.concat(p, " | "); break end
    local before = wh.handsView.first
    wh.handsView:onWheel(1, 0)
    frame(wh)
    if wh.handsView.first == before then break end
  end
  expect("K three bases, Large text at 800x600: clean at every scroll position", okAll, last)
  local hv2 = wh.handsView
  expect("K scrolled to the end: the very last line is on screen, a long name cut short", textsHere(hv2, "99999 Canned") ~= nil
    and hv2.first == hv2.lastFirst and hv2.first + hv2.fit - 1 == hv2.total, hv2.first .. "+" .. hv2.fit .. "/" .. hv2.total)
  wh.handsView.first = 1
  wh.handsView:build()
  frame(wh)
  expect("K away from the Empire base: says filing waits", textsHere(wh.handsView, "Filing runs while you're in your Empire") ~= nil)
  local v = wh.data.hands
  local noBox, noKeeper = 0, 0
  for _, nd in ipairs(v.needs) do
    if nd.text:find("Crew base 2: No collection crate: place an empty box within 45 tiles", 1, true) then noBox = noBox + 1 end
    if nd.text:find("has no keeper", 1, true) then noKeeper = noKeeper + 1 end
  end
  expect("K a base with no collection crate asks for a box (only that base)", noBox == 1, noBox)
  expect("K each pen with no keeper gets a card (two a base)", noKeeper == 6, noKeeper)
  wh:close()
  -- 76's view on its own: each state says so plainly
  local V = E.handsOffView
  local a = V(nil)
  expect("K 76: hands off not loaded says so, no switch", a.state == "missing" and a.switch == false and a.head:find("isn't loaded", 1, true) ~= nil)
  a = V({enabled = false, bases = {}})
  expect("K 76: turned off in the build, no switch", a.state == "disabled" and a.switch == false)
  a = V({enabled = true, auto = true, why = "NPC Crew isn't running", bases = {}})
  expect("K 76: no NPC Crew says why", a.state == "nocrew" and a.head == "Hands off needs NPC Crew: NPC Crew isn't running.")
  a = V({enabled = true, auto = true, bases = {}})
  expect("K 76: no crew base yet", a.state == "nobase" and a.notes[1]:find("No crew base yet", 1, true) ~= nil and #a.needs == 0)
  HANDS_ON = true
  local st = handsStatus("demo")
  st.keeperOff = true
  st.bases[1].zones[2] = {lead = 3, name = "Goat pen", keepers = {}, troughs = {}, loaded = true}
  st.bases[1].zones[3] = {lead = 4, name = "Pig pen", keepers = {}, troughs = {}, loaded = false}
  a = V(st)
  local ko, nk = 0, 0
  for _, nd in ipairs(a.needs) do
    if nd.text:find("animal keeping is switched off", 1, true) then ko = ko + 1 end
    if nd.text:find("has no keeper", 1, true) then nk = nk + 1 end
  end
  expect("K 76: NPC Crew's animal keeping off: one card, no keeper cards", ko == 1 and nk == 0, ko .. "/" .. nk)
  local pigLine = nil
  for _, sec in ipairs(a.sections) do for _, l in ipairs(sec.lines) do if l.label == "Pig pen" then pigLine = l.value end end end
  expect("K 76: a pen out of range says so instead of 'no troughs'", pigLine and pigLine:find("troughs: out of range", 1, true) ~= nil, pigLine)
  local keepPlanner = EmpireCrewPlanner
  st.keeperOff = false
  EmpireCrewPlanner = {open = function() return true end}
  a = V(st)
  local withBtn = 0
  for _, nd in ipairs(a.needs) do
    if nd.text:find("has no keeper", 1, true) and nd.fix and nd.fix.label == "Best jobs" then withBtn = withBtn + 1 end
  end
  expect("K 76: a pen with no keeper: its card has Best jobs (the planner is there)", withBtn == 2, withBtn)
  EmpireCrewPlanner = nil
  a = V(st)
  local fixless, cards = true, 0
  for _, nd in ipairs(a.needs) do
    if nd.text:find("has no keeper", 1, true) then cards = cards + 1; if nd.fix then fixless = false end end
  end
  expect("K 76: without the planner the no-keeper card has no dead button", fixless and cards == 2, cards)
  EmpireCrewPlanner = keepPlanner
  local keepToggle = EmpireQoL_CrewHandsOffToggle
  EmpireQoL_CrewHandsOffToggle = nil
  local ok2, msg2 = E.handsOffToggle(PLAYER)
  expect("K 76: the switch without 79 says so", ok2 == false and msg2 == "Hands off isn't loaded")
  EmpireQoL_CrewHandsOffToggle = keepToggle
end
sectionK(expect)

-- ===================== L. the Work areas tab, end to end =====================
-- the real 63, 76 and 78 on the NPC Crew stand-in (tests/chores/npccrew_standin.lua), by clicks on the tab: each kind's
-- Draw opens NPC Crew's own tool with that kind and the window steps aside; Finish opens it again on the new area with
-- its worker pick; Pick assigns, then starts, in NPC Crew's order; Delete asks once more, then deletes; Esc says
-- nothing was drawn; pens, water and the fish crate open NPC Crew's own windows; a forester's refusal button opens this
-- tab on Clear trees with that member holding the tool; the job box offers no sorting.
local function sectionL(expect, src, src2, src3)
  src, src2, src3 = src or SRC, src2 or SRC2, src3 or SRC3
  -- the game tick (a drag tool's Cancel waits one before the window opens again) and NPC Crew's question box
  local oldTick = rawget(Events, "OnTick")
  local ticks = {}
  rawset(Events, "OnTick", {Add = function(fn) ticks[#ticks + 1] = fn end,
    Remove = function(fn) for i, f in ipairs(ticks) do if f == fn then table.remove(ticks, i); break end end end})
  local function tick() local now = {}; for i, f in ipairs(ticks) do now[i] = f end; for _, f in ipairs(now) do f() end end
  local dialogs = {}
  ISModalDialog = {}
  function ISModalDialog.new(cls, x, y, w, h, text)
    local o = {text = text}
    function o:destroy() self.destroyed = true end
    dialogs[#dialogs + 1] = o
    return o
  end
  HaloTextHelper = {addTextWithArrow = function() end, getColorRed = function() return "red" end, getColorGreen = function() return "green" end}
  local ok, err = pcall(function()
    local W = assert(load(SRC4, "npccrew_standin"))()
    if UI and UI.instance then UI.instance:close() end
    EmpireCrewEconomy, EmpireCrewJobs = nil, nil
    assert(load(src2, "76_CrewEconomy"))()
    assert(load(src, "78_CrewEconomyUI"))()
    E, UI = EmpireCrewEconomy, EmpireCrewEconomy.UI
    assert(load(src3, "63_CrewAutoJobs"))()
    local J = EmpireCrewJobs
    local real = {}
    for _, op in ipairs({"workAreas", "areaWorkers", "areaDraw", "areaDelete", "areaAssign", "areaExtra", "jobChoices"}) do real[op] = E[op] end
    -- a base with a forester on a clearing, two more of the crew
    local B, BK = W.site(500, 500)
    local hal = W.npc("Hal", B, {prog = "NPCForest", skills = {farming = 1}})
    W.npc("Fay", B)
    W.npc("Zoe", B, {skills = {farming = 6, fishing = 4}})
    local clear1 = W.zone(B, "fclear", 540, 440, 579, 469)
    hal.forester = {s = BK, c = clear1.fid}
    -- the window on its demo crew (the other tabs), the areas from the real 63
    local function openL(kind)
      if UI.instance then UI.instance:close() end
      UI.tab, UI.last, UI.expanded, UI.filter, UI.textRead, UI.areaKind = nil, nil, nil, nil, true, nil
      E.UICFG.TEXT = "Medium"
      E.UICFG.SHARE_W, E.UICFG.SHARE_H = 1, 1
      SCREEN.w, SCREEN.h = 1280, 800
      setData("demo")
      for op, f in pairs(real) do E[op] = f end
      EmpireCrewJobs = J
      E.showAreas(PLAYER, {kind = kind})
      if UI.instance then frame(UI.instance) end
      return UI.instance
    end
    local function cur() local w = UI.instance; if w then frame(w) end; return w end
    local function press(pv, kind, data)
      for _, h in ipairs(pv and pv.hits or {}) do
        if h.kind == kind and (data == nil or h.data == data) then pv:onMouseDown(h.x + 1, h.y + 1); return true end
      end
      return false
    end
    local function shown(el, s)
      for _, d in ipairs(drawn) do if d.k == "text" and d.el == el and d.s:find(s, 1, true) then return true end end
      return false
    end
    local function lastBegin() return W.begins[#W.begins] or {} end
    -- the areas of a kind the window holds now (its rows), by id
    local function areasOf(w, key)
      for _, k in ipairs(((w and w.data or {}).areas or {}).kinds or {}) do
        if k.key == key then local by = {}; for _, a in ipairs(k.areas or {}) do by[a.id] = a end; return by, #(k.areas or {}) end
      end
      return {}, 0
    end

    local w = openL("clear")
    expect("L the window opens on Work areas: Clear trees, the base's clearing and who works it", w ~= nil and w.tab == "areas"
      and w.areaKind == "clear" and w.areaSk == BK and shown(w.areaKinds, "Clear trees") and shown(w.areaList, "Clearing 1")
      and shown(w.areaList, "Worked by: Hal"), w and w.tab)
    press(w.areaKinds, "kind", "fish")
    w = cur()
    expect("L a kind card shows that kind and its Draw", w.areaKind == "fish" and shown(w.areaList, "Fishing spot")
      and shown(w.areaList, "Draw a fishing spot"))
    press(w.areaKinds, "kind", "clear")
    w = cur()
    -- Draw trees to clear, Finish: the window opens again on the new clearing with its worker pick
    W.begins = {}
    press(w.areaList, "draw")
    local bg = lastBegin()
    expect("L Draw trees to clear: NPC Crew's forest tool, kind clear, this base; the window steps aside", bg.tool == "forest"
      and bg.kind == "clear" and type(bg.opts) == "table" and bg.opts.sk == BK and UI.instance == nil, tostring(bg.kind))
    W.finishForest(550, 420, 559, 429)
    local nz = B.zones[#B.zones]
    w = cur()
    expect("L Finish: the window opens again on Clear trees, the new clearing picked, its worker pick open", w ~= nil
      and w.tab == "areas" and w.areaKind == "clear" and nz.kind == "fclear" and w.areaSel == nz.fid and w.areaPick == nz.fid
      and shown(w.areaList, "Clear trees drawn. Pick who works it.") and shown(w.areaList, "Who works it? Best fit first:"),
      w and (tostring(w.areaSel) .. " " .. tostring(nz.fid)))
    expect("L NPC Crew's own start-now question is closed (the worker is picked here)", dialogs[#dialogs] ~= nil
      and dialogs[#dialogs].destroyed == true)
    tick()
    expect("L the tool's own close after Finish changes nothing", UI.instance == w and w.areaPick == nz.fid)
    -- Pick: assign, then start, in NPC Crew's order
    W.calls = {}
    press(w.areaList, "assign", "u-Fay")
    w = cur()
    local a1, a2, a3 = W.at("Fay:ForestAssign c " .. tostring(nz.fid)), W.at("Fay:RequestOrder NPCForest"), W.at("Fay:ApplyOrder NPCForest")
    expect("L Pick: ForestAssign c, then RequestOrder, then ApplyOrder", a1 > 0 and a1 < a2 and a2 < a3, table.concat(W.calls, ","))
    expect("L the answer and the clearing's worker on the tab, the pick closed", shown(w.areaList, "Fay clears trees there now.")
      and shown(w.areaList, "Worked by: Fay") and w.areaPick == nil)
    -- Delete, pressed twice
    W.calls = {}
    press(w.areaList, "delete", nz.fid)
    w = cur()
    expect("L Delete asks once more, nothing deleted yet", w.areaArm == nz.fid and shown(w.areaList, "Really delete?")
      and not W.called("ForestZoneDelete " .. tostring(nz.fid)))
    press(w.areaList, "delete", nz.fid)
    w = cur()
    local left, nLeft = areasOf(w, "clear")
    expect("L pressed again: NPC Crew deletes it, gone from the tab", W.called("ForestZoneDelete " .. tostring(nz.fid))
      and left[nz.fid] == nil and nLeft == 1 and left[clear1.fid] ~= nil and shown(w.areaList, "Clearing 1"), table.concat(W.calls, ","))
    -- Draw where to plant, Esc
    press(w.areaKinds, "kind", "plant")
    w = cur()
    W.begins = {}
    press(w.areaList, "draw")
    expect("L Draw where to plant: the forest tool, kind forest (planting); the window steps aside", lastBegin().tool == "forest"
      and lastBegin().kind == "forest" and UI.instance == nil, tostring(lastBegin().kind))
    W.escape()
    expect("L Esc: nothing until the next tick", UI.instance == nil)
    tick()
    w = cur()
    expect("L Esc: the window opens again on Plant trees, Nothing drawn", w ~= nil and w.tab == "areas" and w.areaKind == "plant"
      and shown(w.areaList, "Nothing drawn."))
    -- the wood yard
    press(w.areaKinds, "kind", "yard")
    w = cur()
    W.begins = {}
    press(w.areaList, "draw")
    expect("L Draw a wood yard: the forest tool, kind yard", lastBegin().tool == "forest" and lastBegin().kind == "yard"
      and UI.instance == nil, tostring(lastBegin().kind))
    W.escape()
    tick()
    w = cur()
    -- a fishing spot: NPC Crew's area tool, Finish, Pick
    press(w.areaKinds, "kind", "fish")
    w = cur()
    W.begins = {}
    press(w.areaList, "draw")
    expect("L Draw a fishing spot: NPC Crew's area tool, kind fish, this base", lastBegin().tool == "zone" and lastBegin().kind == "fish"
      and lastBegin().site == B and UI.instance == nil)
    W.finishZone(500, 560, 520, 570)
    tick()
    local fz = B.zones[#B.zones]
    w = cur()
    local fishBy, nFish = areasOf(w, "fish")
    expect("L Finish: the window on Fishing spot, the new spot picked, its worker pick open", w ~= nil and w.areaKind == "fish"
      and fz.kind == "fish" and nFish == 1 and w.areaSel ~= nil and fishBy[w.areaSel] ~= nil and w.areaPick == w.areaSel,
      w and tostring(w.areaSel))
    W.calls = {}
    press(w.areaList, "assign", "u-Zoe")
    expect("L Pick on a fishing spot: NPC Crew's fishing order", W.called("Zoe:OrderFish"), table.concat(W.calls, ","))
    w = cur()
    -- a farm field: the area tool, never the crop window
    press(w.areaKinds, "kind", "farm")
    w = cur()
    W.begins, W.opened = {}, {}
    press(w.areaList, "draw")
    expect("L Draw a farm field: the area tool, kind farm; no crop window", lastBegin().tool == "zone" and lastBegin().kind == "farm"
      and #W.opened == 0 and UI.instance == nil)
    W.finishZone(480, 480, 489, 489)
    tick()
    w = cur()
    expect("L Finish: the window on Farm field with the new field picked, still no crop window", w ~= nil and w.areaKind == "farm"
      and #W.opened == 0 and w.areaSel == B.zones[#B.zones].fid, table.concat(W.opened, ","))
    -- pens, water runs, the fish crate: NPC Crew's own windows
    press(w.areaKinds, "kind", "pen")
    w = cur()
    W.opened = {}
    press(w.areaList, "draw")
    expect("L pens: the button opens NPC Crew's Animals tab for this base; the window stays", W.opened[1] == "beacon " .. BK .. " animals"
      and UI.instance ~= nil, W.opened[1])
    w = cur()
    press(w.areaKinds, "kind", "water")
    w = cur()
    W.opened = {}
    press(w.areaList, "draw")
    press(cur().areaList, "extra", "boil")
    expect("L water runs: NPC Crew's water window, then its boil window", tostring(W.opened[1]):sub(1, 6) == "water "
      and tostring(W.opened[2]):sub(1, 5) == "boil ", table.concat(W.opened, ","))
    w = cur()
    press(w.areaKinds, "kind", "fish")
    w = cur()
    W.opened = {}
    press(w.areaList, "extra", "crate")
    expect("L the fish crate: NPC Crew's Fishing tab for this base", W.opened[1] == "beacon " .. BK .. " fishing", W.opened[1])
    -- a forester's refusal: its button opens this tab on Clear trees at that member's base, that member holding the tool
    local S2, SK2 = W.site(100, 100)
    local _, nedZ = W.npc("Ned", S2)
    local rok, rmsg, rfix = E.assign(PLAYER, "u-Ned", "forest")
    expect("L a forester with no clearing: refused, with its button", rok == false and rmsg == "Ned: mark trees to clear"
      and type(rfix) == "table" and rfix.label == "Draw where to clear trees", tostring(rmsg))
    w = cur()
    W.begins = {}
    w.sel = "u-Ned"
    w:say(false, rmsg, rfix)
    w:onFix()
    w = cur()
    expect("L the button opens Work areas on Clear trees at that base, no tool yet", w ~= nil and w.tab == "areas"
      and w.areaKind == "clear" and w.areaSk == SK2 and w.areaPrefer == "u-Ned" and #W.begins == 0, w and tostring(w.areaSk))
    press(w.areaList, "draw")
    expect("L its Draw: that member holds NPC Crew's tool, kind clear", lastBegin().z == nedZ and lastBegin().kind == "clear")
    W.escape()
    tick()
    -- the job box: no sorting
    local sorting, bases = false, 0
    for _, c in ipairs(real.jobChoices(nil) or {}) do
      if c.key == "haul" or tostring(c.label):lower():find("sorting", 1, true) then sorting = true end
      if tostring(c.label):find("Base job: ", 1, true) then bases = bases + 1 end
    end
    local known = false
    for _, job in ipairs(J.JOBS or {}) do if job.key == "haul" then known = true end end
    expect("L the job box offers no sorting (63 still knows the job)", known and bases > 0 and not sorting, bases)
    if UI.instance then UI.instance:close() end
  end)
  expect("L ran to the end", ok, err)
  rawset(Events, "OnTick", oldTick)
  BanditsNPC, BanditBrain, BanditsNPCForestCursor, BanditsNPCZoneCursor = nil, nil, nil, nil
  BanditsNPCFarmCropWindow, BanditsNPCWaterWindow, BanditsNPCBoilWindow, BanditsNPCBeaconWindow = nil, nil, nil, nil
  ISModalDialog, HaloTextHelper, EmpireCrewJobs = nil, nil, nil
  if UI and UI.instance then UI.instance:close() end
  EmpireCrewEconomy = nil
  assert(load(SRC2, "76_CrewEconomy"))()
  assert(load(SRC, "78_CrewEconomyUI"))()
  E, UI = EmpireCrewEconomy, EmpireCrewEconomy.UI
end
sectionL(expect)

-- ===================== D. mutations =====================
local function probe(src, src2)
  local ok, res = pcall(function()
    if UI.instance then UI.instance:close() end
    EmpireCrewEconomy = nil
    assert(load(src2 or SRC2, "76_CrewEconomy"))()
    assert(load(src or SRC, "78_CrewEconomyUI"))()
    E, UI = EmpireCrewEconomy, EmpireCrewEconomy.UI
    for _, sc in ipairs({{"Large", 800, 600, "hard"}, {"Small", 1280, 800, "hard"}, {"Medium", 1280, 800, "demo"}}) do
      for _, t in ipairs(TABS) do
        local _, p = runScene(sc[1], sc[2], sc[3], sc[4], t)
        if #p > 0 then return false end
      end
    end
    return true
  end)
  return ok and res
end
local wasDump = DUMP
DUMP = false
expect("D the probe passes on the real source", probe(SRC, SRC2) == true)
local MUTANTS = {
  {"a hard-coded width for the good's name", "local ns = T.fit(m.F, label, nameAvail)", "local ns = T.fit(m.F, label, 400)"},
  {"text not cut to fit", "if T.w(font, s) <= maxW then return s end", "if true then return s end"},
  {"the slow step not red", "self:fill(nx, ny, pl.w, L.th, C.redRow, 0.95)", "self:fill(nx, ny, pl.w, L.th, C.tab, 0.95)"},
  {"the today column a fixed width", "if l.today then w = math.max(w, T.w(small, \"today \" .. T.num(l.today))) end", ""},
  {"the ledger never gives way to the chains", "        inL, outL = capped(inL), capped(outL)\n", ""},
  {"net colours swapped", "netS, netC = T.signed(net), (net > 0) and C.ok or C.bad", "netS, netC = T.signed(net), (net > 0) and C.bad or C.ok"},
  {"days left shown when not running out", "r.daysLeft = (r.net < -1e-9 and r.stock) and", "r.daysLeft = (r.stock) and", 2},
  {"her profile never gives up lines on a short window", "if L.need <= H then break end", "break"},
  {"a chain's steps never wrap", "if i > 1 and lx + tw > right then", "if false then"},
  {"the ledger pushes the first chain out of view", "two and fit or floor(fit / 2)", "99"},
  {"a step's name not cut", "local name = T.fit(m.F, n.label, math.min(maxName,", "local name = n.label or T.fit(m.F, n.label, math.min(maxName,"},
  {"the tab row runs under the buttons", "if not fits then by = ty + tabH + G end", "if false then by = ty + tabH + G end"},
  {"the chip pushes the name to a third of the card", "local nameW = math.min(T.w(m.F, r.name), tw - G - chipW)",
   "local nameW = math.min(T.w(m.F, r.name), floor(tw * 0.3))"},
  {"the chip cut to make room for the whole name", "local chipW = math.min(chipFull, tw - G - nameMin)",
   "local chipW = math.min(chipFull, tw - G - math.min(T.w(m.F, r.name), tw - G - 20))"},
  {"the card status on one line", "local lines = T.wrap(m.F, status, sw - dd - G, 2)", "local lines = T.wrap(m.F, status, sw - dd - G, 1)"},
  {"the chip shows her chain stage", "info.chip = cap(M.words(row.trade, 2))",
   "info.chip = (info.stages[1] and info.stages[1].label) or cap(M.words(row.trade, 2))", 2},
  {"empty rows under her lines", "L.shown = math.max(1, math.min(nLines, L.fit))", "L.shown = L.fit"},
  {"the kind tag dropped when narrow", "if tagW > 0 then\n", "if tagW > 0 and nameW > 600 then\n"},
  {"tile labels cut instead of a smaller font or a second row", "if T.w(lf, l) > inner then return nil end", "if false then return nil end"},
}
for _, mu in ipairs(MUTANTS) do
  local base = (mu[4] == 2) and SRC2 or SRC
  local a, b2 = base:find(mu[2], 1, true)
  if not a then expect("D mutation '" .. mu[1] .. "' applies", false)
  else
    local m = base:sub(1, a - 1) .. mu[3] .. base:sub(b2 + 1)
    local res = (mu[4] == 2) and probe(SRC, m) or probe(m, SRC2)
    expect("D mutation '" .. mu[1] .. "' is caught", res == false)
  end
end
-- the refusal's next step (section I) on a mutated window
local function probeI(src)
  local bad = 0
  local ok, err = pcall(function()
    if UI and UI.instance then UI.instance:close() end
    EmpireCrewEconomy = nil
    assert(load(SRC2, "76_CrewEconomy"))()
    assert(load(src, "78_CrewEconomyUI"))()
    E, UI = EmpireCrewEconomy, EmpireCrewEconomy.UI
    sectionI(function(nm, c, dt) if not c then bad = bad + 1; if DEBUGI then realprint("I-probe: " .. nm .. " " .. tostring(dt)) end end end)
  end)
  if DEBUGI and not ok then realprint("I-probe error " .. tostring(err)) end
  return ok and bad == 0
end
DEBUGI = true
expect("D the section I probe passes on the real source", probeI(SRC) == true)
DEBUGI = false
local MUTANTS_I = {
  {"the refusal's step dropped", "local ok, msg, fix = M.assign(player(self), self.sel, key)", "local ok, msg = M.assign(player(self), self.sel, key)"},
  {"the button never shows", "if L.fixRow then\n            win.fixBtn:setTitle", "if false then\n            win.fixBtn:setTitle"},
  {"a drag tool leaves the window over the world", "print(TAG .. tostring(msg))\n            self:close()", "print(TAG .. tostring(msg))"},
  {"the answer doesn't open the window again", "if not M.open(player) then return false end", "if true then return false end"},
  {"the answer on whoever was selected", "    win:select(uid)\n    win:say(ok, msg, fix)", "    win:say(ok, msg, fix)"},
  {"a failed step drops the button", "self:say(ok, msg, (not ok) and fix or nil)", "self:say(ok, msg)"},
  {"a needs-you status without its button", "if r and not win.msg and type(r.fix) == \"table\"", "if false and type(r.fix) == \"table\""},
  {"the card never shows the queued orders", "if q2 then lines =", "if false then lines ="},
}
for _, mu in ipairs(MUTANTS_I) do
  local a, b2 = SRC:find(mu[2], 1, true)
  if not a then expect("D mutation '" .. mu[1] .. "' applies", false)
  else expect("D mutation '" .. mu[1] .. "' is caught", probeI(SRC:sub(1, a - 1) .. mu[3] .. SRC:sub(b2 + 1)) == false) end
end
-- the Economy tab (section J) on a mutated window or 76
local function probeJ(src, src2)
  local bad = 0
  local ok, err = pcall(function()
    if UI and UI.instance then UI.instance:close() end
    EmpireCrewEconomy = nil
    assert(load(src2 or SRC2, "76_CrewEconomy"))()
    assert(load(src or SRC, "78_CrewEconomyUI"))()
    E, UI = EmpireCrewEconomy, EmpireCrewEconomy.UI
    sectionJ(function(nm, c, dt) if not c then bad = bad + 1; if DEBUGI then realprint("J-probe: " .. nm .. " " .. tostring(dt)) end end end)
  end)
  if DEBUGI and not ok then realprint("J-probe error " .. tostring(err)) end
  return ok and bad == 0
end
DEBUGI = true
expect("D the section J probe passes on the real source", probeJ() == true)
DEBUGI = false
local MUTANTS_J = {
  {"a chain row's button does nothing", "win:onChainFix(h.data)", "return"},
  {"a drag tool from a chain row leaves the window over the world",
   "self:close()\n            return\n        end\n        self.prodMsg = { ok = ok", "return\n        end\n        self.prodMsg = { ok = ok"},
  {"the later answer not on the Economy tab", "    if win.tab ~= \"production\" then win:showTab(\"production\") end\n", ""},
  {"the answer stays after a tab switch", "if key ~= self.tab then self.prodMsg, self.handsMsg, self.areasMsg, self.areaArm = nil, nil, nil, nil end", ""},
  {"the rare finds cut on one line", "local lines = T.wrap(m.F, value, W - x, 2)", "local lines = T.wrap(m.F, value, W - x, 1)"},
  {"Best jobs never opens the planner", "local ok, err = pcall(P.open, player(self))", "local ok, err = true, nil"},
  {"Best jobs never greyed", "self.jobsBtn:setEnable(has) else", "self.jobsBtn:setEnable(true) else"},
  {"a tab runs out of its strip at big fonts", "if total(hf, short, tp) <= self.width then break end", "break"},
  {"the badge counts every chain", "do if r.slow then n = n + 1 end end", "do n = n + 1 end"},
  {"the ledger's food line per item (76: the Stock tab's fallback rows)", "if e.kind == \"material\" and e.ft ~= \"?\" then",
   "if e.ft ~= \"?\" then", 2},
}
for _, mu in ipairs(MUTANTS_J) do
  local base = (mu[4] == 2) and SRC2 or SRC
  local a, b2 = base:find(mu[2], 1, true)
  if not a then expect("D mutation '" .. mu[1] .. "' applies", false)
  else
    local m = base:sub(1, a - 1) .. mu[3] .. base:sub(b2 + 1)
    local res = (mu[4] == 2) and probeJ(SRC, m) or probeJ(m, SRC2)
    expect("D mutation '" .. mu[1] .. "' is caught", res == false)
  end
end
-- the Hands off tab (section K) on a mutated window or 76
local function probeK(src, src2)
  local bad = 0
  local ok, err = pcall(function()
    if UI and UI.instance then UI.instance:close() end
    EmpireCrewEconomy = nil
    assert(load(src2 or SRC2, "76_CrewEconomy"))()
    assert(load(src or SRC, "78_CrewEconomyUI"))()
    E, UI = EmpireCrewEconomy, EmpireCrewEconomy.UI
    sectionK(function(nm, c, dt) if not c then bad = bad + 1; if DEBUGI then realprint("K-probe: " .. nm .. " " .. tostring(dt)) end end end)
  end)
  if DEBUGI and not ok then realprint("K-probe error " .. tostring(err)) end
  return ok and bad == 0
end
DEBUGI = true
expect("D the section K probe passes on the real source", probeK() == true)
DEBUGI = false
local MUTANTS_K = {
  {"the switch does nothing", "win:onHandsToggle()", "local _ = 0"},
  {"the tab never follows the switch", "self.handsMsg = (not ok) and { ok = false, text = tostring(msg or \"\") } or nil\n        self:refresh(false)",
   "self.handsMsg = (not ok) and { ok = false, text = tostring(msg or \"\") } or nil"},
  {"a need's button does nothing", "win:onHandsFix(h.data)", "local _ = 0"},
  {"the badge counts nothing", "local n, red = #list, false", "local n, red = 0, false"},
  {"the food card never red (84)", "local bad = nd.tone == \"bad\"", "local bad = false"},
  {"the badge never red (84)", "if type(nd) == \"table\" and nd.tone == \"bad\" then red = true end", "if false then red = true end"},
  {"the amber cards stay when switched off (76)", "        if v.on then\n            if not b.collection then", "        if true then\n            if not b.collection then", 2},
  {"the shared pen gets no button (76)", "                        if ok and type(a) == \"table\" then fix = a end", "", 2},
  {"no manure-crate card (76)", "if own > 0 and not b.dung then", "if false then", 2},
  {"one keeping-off card per pen (76)", "if not keeperWarned then", "if true then", 2},
  {"filed lines never shown (76)", "        for _, e in ipairs(type(b.filed) == \"table\" and b.filed or {}) do", "        for _, e in ipairs({}) do", 2},
  {"the tab not shown", "self.handsView:setVisible(key == \"hands\")", "self.handsView:setVisible(false)"},
}
for _, mu in ipairs(MUTANTS_K) do
  local base = (mu[4] == 2) and SRC2 or SRC
  local a, b2 = base:find(mu[2], 1, true)
  if not a then expect("D mutation '" .. mu[1] .. "' applies", false)
  else
    local m = base:sub(1, a - 1) .. mu[3] .. base:sub(b2 + 1)
    local res = (mu[4] == 2) and probeK(SRC, m) or probeK(m, SRC2)
    expect("D mutation '" .. mu[1] .. "' is caught", res == false)
  end
end
-- the Work areas tab (section L) on a mutated window, 76 or 63
local function probeL(src, src2, src3)
  local bad = 0
  sectionL(function(nm, c, dt) if not c then bad = bad + 1; if DEBUGI then realprint("L-probe: " .. nm .. " " .. tostring(dt)) end end end,
    src, src2, src3)
  return bad == 0
end
local MUTANTS_L = {
  {"Draw leaves the window over the world", "            self:close()\n            return\n        end\n        areaSay(self, ok, msg)",
   "            return\n        end\n        areaSay(self, ok, msg)"},
  {"the answer not on the Work areas tab", "    if win.tab ~= \"areas\" then win:showTab(\"areas\") end\n", ""},
  {"the new area not picked", "    win.areaSel = o.id\n", "    win.areaSel = nil\n"},
  {"Delete without asking once more", "if self.areaArm ~= id then", "if false then"},
  {"Pick does nothing", "elseif h.kind == \"assign\" then win:onAreaAssign(h.data)", "elseif h.kind == \"assign\" then local _ = 0"},
  {"a kind card does nothing", "if h.kind == \"kind\" then win:onAreaKind(h.data)", "if h.kind == \"kind\" then local _ = 0"},
  {"sorting offered again (76)", "if job.key ~= \"haul\" then", "if true then", 2},
  {"Clear trees opens the planting tool (63)", "cursor = \"clear\", fz = \"fclear\", slot = \"c\",",
   "cursor = \"forest\", fz = \"fclear\", slot = \"c\",", 3},
  {"a clearing given as a planting slot (63)", "fz = \"fclear\", slot = \"c\",", "fz = \"fclear\", slot = \"f\",", 3},
  {"assigned but never started (63)", "            pcall(I.ApplyOrder, z, K.prog)\n", "", 3},
  {"Finish never opens the window again (63)", "local okD, err = pcall(forestDrawn, a2, fl, zombie, r2, asked)", "local okD, err = true, nil", 3},
  {"Esc never opens the window again (63)", "                if M._flow ~= fl then return end\n", "                if true then return end\n", 3},
  {"the forester's button opens planting (63)", "SETUP.forest = route(\"clear\", \"Draw where to clear trees\",",
   "SETUP.forest = route(\"plant\", \"Draw where to clear trees\",", 3},
  {"the fish crate opens the wrong tab (63)", "beaconTab({ sk = sk }, \"fishing\")", "beaconTab({ sk = sk }, \"animals\")", 3},
}
DEBUGI = true
expect("D the section L probe passes on the real source", probeL() == true)
DEBUGI = false
for _, mu in ipairs(MUTANTS_L) do
  local base = (mu[4] == 2 and SRC2) or (mu[4] == 3 and SRC3) or SRC
  local a, b2 = base:find(mu[2], 1, true)
  if not a then expect("D mutation '" .. mu[1] .. "' applies", false)
  else
    local m = base:sub(1, a - 1) .. mu[3] .. base:sub(b2 + 1)
    local res
    if mu[4] == 2 then res = probeL(SRC, m, SRC3) elseif mu[4] == 3 then res = probeL(SRC, SRC2, m) else res = probeL(m, SRC2, SRC3) end
    expect("D mutation '" .. mu[1] .. "' is caught", res == false)
  end
end
EmpireCrewEconomy = nil
assert(load(SRC2, "76_CrewEconomy"))()
assert(load(SRC, "78_CrewEconomyUI"))()
E, UI = EmpireCrewEconomy, EmpireCrewEconomy.UI
DUMP = wasDump

realprint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then os.exit(1) end
