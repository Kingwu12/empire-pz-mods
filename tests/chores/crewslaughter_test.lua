-- Mock test for 86_CrewSlaughter.lua (2 Dec 2026): NPC Crew's slaughter switched on once in every crew pen with a
-- farmer's rules, never over King's own choice, and the Hands off tab's to-dos and rules line.
-- King: "turn slaughter on.. appropriate tho.." and "i want to be as hands off as possible".
-- NPC Crew 3.14.93.1 is a stand-in that answers as its source does:
--   Lv.SetRule -> applyRuleOp (client/BanditsNPCLivestockNet.lua:328, shared/BanditsNPCLivestock.lua:3453): checks the
--     value, refuses kill = true unless Lv.KillLive, writes the field into the lead zone's record (count maps by species
--     group, an empty map is nil), and with the switch stores the pen's shape (killSig) and clears the switch of the
--     group's other records; Lv.LeaderKey (:1477) = the smallest zone key with a record, else the smallest key;
--   Lv.KillRules (shared/BanditsNPCLivestockSlaughter.lua:318): on / groupchanged / notlead, the counts, the hook;
--   Lv.KillCount (:422); Lv.SlaughterPlan (:718): the protections, the breeding male, the last female, then the males,
--     age and stock rules; NPC Crew's sweep (shared/BanditsNPCLivestockHerd.lua:870) clears a switch whose pen changed.
-- Each scenario is a function; the mutations at the end break one rule each in 86 and must make a scenario fail.
-- Run: NODE_PATH=$HOME/node_modules node tests/chores/runner.js EmpireQoL/42/media/lua/client/86_CrewSlaughter.lua \
--          tests/chores/crewslaughter_test.lua EmpireQoL/42/media/lua/client/76_CrewEconomy.lua
local lines = {}
local realprint = print
function print(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end; lines[#lines + 1] = table.concat(t, " ") end
local function linesWith(pat) local k = 0; for i = 1, #lines do if lines[i]:find(pat, 1, true) then k = k + 1 end end return k end
local function lastLine(pat) for i = #lines, 1, -1 do if lines[i]:find(pat, 1, true) then return lines[i] end end return nil end
local n, fails = 0, 0
local MUTE = false
local function expect(name, c, info)
  n = n + 1
  if c then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name .. (info and (" -- " .. tostring(info)) or "")) end
end
local function chk(name, c, info) c = c and true or false; if not MUTE then expect(name, c, info) end return c end
local GAMES = {"minecraft", "stardew", "rimworld", "valheim", "terraria", "sims", "factorio", "7 days"}
local function plainWords(texts)
  for _, s in ipairs(texts) do
    local l = " " .. tostring(s):lower() .. " "
    if l:find("[^%a]she[^%a]") or l:find("[^%a]her[^%a]") then return false, s end
    for _, g in ipairs(GAMES) do if l:find(g, 1, true) then return false, s end end
  end
  return true
end

-- ---- the game ----
local mp = false
function isClient() return mp end
function isServer() return false end
local ms = 0
function getTimestampMs() return ms end
function getGameTime() return {getWorldAgeHours = function() return 100 end} end
local md = {}
ModData = {exists = function(k) return md[k] ~= nil end, get = function(k) return md[k] end,
  getOrCreate = function(k) md[k] = md[k] or {}; return md[k] end}
Events = {OnGameStart = {Add = function() end}, EveryTenMinutes = {Add = function() end}, OnTick = {Add = function() end,
  Remove = function() end}, EveryHours = {Add = function() end}}

-- ---- NPC Crew stand-in ----
local A, B = "100,100,0", "400,100,0"
local SITES
local groups        -- { { keys = {"3"}, name, near = {[sk] = true} } }
local animals       -- [zone key] = rows
local store         -- NPC Crew's rule store: sites[sk] = { def = {}, zones = {} }
local setCalls      -- every Lv.SetRule call: { who, sk, zone, field, value, key, ok, code }
local WHO = "mod"   -- "king" while the test plays King's window
local killLive, keeperOn, paused, hookLive = true, true, false, true
local hookState     -- [sk] = "ok" | "unset" | "gone" | "bad" | "nosquare"
local knifeState    -- [sk] = "ok" | "missing" | nil
local refuseOnce    -- { field = code }: the next write of that field is refused once
local Lv = {}
local function numLess(a, b) local x, y = tonumber(a), tonumber(b); if x and y and x ~= y then return x < y end return tostring(a) < tostring(b) end
local function groupOf(zk) for _, g in ipairs(groups) do for _, k in ipairs(g.keys) do if k == tostring(zk) then return g end end end return nil end
local function sortedKeys(g) local ks = {}; for i, k in ipairs(g.keys) do ks[i] = k end; table.sort(ks, numLess); return ks end
local function siteRec(sk) store.sites[sk] = store.sites[sk] or {def = {}, zones = {}}; return store.sites[sk] end
Lv.RULE_FIELDS = {kill = "bool", killSig = "sig", killAge = "range", killDay = "range", killMax = "counts",
  killMales = "counts", killKeep = "counts", carcass = "bool", bones = "bool", keeper = "keeper", manure = "bool"}
Lv.RULE_DEFAULTS = {kill = false, killAge = 99, killDay = 2, carcass = true, bones = true}
Lv.RULE_RANGE = {killAge = {50, 100, zero = true}, killDay = {1, 20}}
Lv.RULE_COUNTS = {killMax = {0, 998}, killMales = {0, 999}, killKeep = {1, 9}}
Lv.KILL_COUNT_DEFAULT = {killMax = 0, killMales = 1, killKeep = 1}
Lv.KILL_MALES_OFF = 999
function Lv.SiteKey(s) if type(s) == "string" then return s end if type(s) == "table" then return s.x .. "," .. s.y .. "," .. (s.z or 0) end end
function Lv.SiteRec(sk) return store.sites[sk] end
function Lv.ZoneRec(sk, zk) local r = store.sites[sk]; return r and r.zones[tostring(zk)] or nil end
function Lv.GroupKeysOf(zk) local g = groupOf(zk); if not g then return nil end return sortedKeys(g) end
function Lv.LeaderKey(sk, keys)
  local ks = {}; for i, k in ipairs(keys) do ks[i] = k end
  table.sort(ks, numLess)
  local r = store.sites[sk]
  if r then for _, k in ipairs(ks) do if type(r.zones[k]) == "table" then return k end end end
  return ks[1]
end
function Lv.ZonesOfSite(site)
  local sk = Lv.SiteKey(site)
  local out = {}
  for _, g in ipairs(groups) do
    if g.near[sk] and #g.keys > 0 then
      local ks = sortedKeys(g)
      out[#out + 1] = {lead = Lv.LeaderKey(sk, ks), keys = ks, name = g.name, loaded = true, zones = {}}
    end
  end
  table.sort(out, function(p, q) return numLess(p.lead, q.lead) end)
  return out
end
function Lv.CheckValue(field, value, key)
  local kind = Lv.RULE_FIELDS[field]
  if not kind then return false, "badfield" end
  if kind == "bool" then if value ~= nil and type(value) ~= "boolean" then return false, "badvalue" end return true end
  if kind == "range" then
    if value == nil then return true end
    local r = Lv.RULE_RANGE[field]
    if type(value) ~= "number" or value ~= math.floor(value) then return false, "badvalue" end
    if r.zero and value == 0 then return true end
    if value < r[1] or value > r[2] then return false, "range" end
    return true
  end
  if kind == "counts" then
    if type(key) ~= "string" or key == "" then return false, "badkey" end
    if value == nil then return true end
    local r = Lv.RULE_COUNTS[field]
    if type(value) ~= "number" or value ~= math.floor(value) or value < r[1] or value > r[2] then return false, "range" end
    return true
  end
  return true
end
function Lv.KillLive() return killLive end
function Lv.KillPaused() return paused end
function Lv.HookLive() return hookLive end
local function applyRule(sk, zone, field, value, key)              -- applyRuleOp, the parts these fields go through
  local kind = Lv.RULE_FIELDS[field]
  if not kind or kind == "sig" then return false, "badfield" end
  local g = groupOf(zone)
  if not g then return false, "nozone" end
  if not g.near[sk] then return false, "far" end
  local gkeys = sortedKeys(g)
  local lead = Lv.LeaderKey(sk, gkeys)
  local ok, code = Lv.CheckValue(field, value, key)
  if not ok then return false, code end
  if field == "kill" and value == true and not Lv.KillLive() then return false, "notyet" end
  if refuseOnce and refuseOnce[field] then local c = refuseOnce[field]; refuseOnce[field] = nil; return false, c end
  local srec = siteRec(sk)
  local rec = srec.zones[lead]
  if type(rec) ~= "table" then rec = {}; srec.zones[lead] = rec end
  if kind == "counts" then
    local m = {}
    if type(rec[field]) == "table" then for k, v in pairs(rec[field]) do m[k] = v end end
    m[key] = value
    local any = false
    for _ in pairs(m) do any = true end
    rec[field] = any and m or nil
  else
    rec[field] = value
  end
  if field == "kill" then
    if value == true then rec.killSig = table.concat(gkeys, ",") else rec.killSig = nil end
    for _, k in ipairs(gkeys) do
      local zr = srec.zones[k]
      if k ~= lead and type(zr) == "table" then zr.kill = nil; zr.killSig = nil end
    end
  end
  return true, "ok"
end
function Lv.SetRule(site, zk, field, value, key)
  local sk = Lv.SiteKey(site)
  local c = {who = WHO, sk = sk, zone = tostring(zk), field = field, value = value, key = key}
  setCalls[#setCalls + 1] = c
  if not keeperOn then c.ok, c.code = false, "off"; return false, "off" end
  local ok, code = Lv.CheckValue(field, value, key)
  if ok then ok, code = applyRule(sk, tostring(zk), field, value, key) end
  c.ok, c.code = ok, code
  return ok, code
end
function Lv.Rule(sk, lead, field)
  local r = Lv.ZoneRec(sk, lead)
  if r and r[field] ~= nil then return r[field] end
  return Lv.RULE_DEFAULTS[field]
end
local function copyMap(t) local o = {}; if type(t) == "table" then for k, v in pairs(t) do o[k] = v end end return o end
function Lv.KillRules(sk, lead)                                    -- Slaughter.lua:318
  local R = {on = false, state = "off", age = 99, day = 2, max = {}, males = {}, keep = {}, hookOk = false}
  lead = tostring(lead)
  R.on = Lv.Rule(sk, lead, "kill") == true
  local sig = Lv.Rule(sk, lead, "killSig")
  if type(sig) == "string" and sig ~= "" then R.sig = sig end
  R.age = tonumber(Lv.Rule(sk, lead, "killAge")) or 99
  R.day = tonumber(Lv.Rule(sk, lead, "killDay")) or 2
  R.max, R.males, R.keep = copyMap(Lv.Rule(sk, lead, "killMax")), copyMap(Lv.Rule(sk, lead, "killMales")),
    copyMap(Lv.Rule(sk, lead, "killKeep"))
  if R.on then
    local keys = Lv.GroupKeysOf(lead)
    local cur = keys and table.concat(keys, ",") or nil
    local leadNow = keys and Lv.LeaderKey(sk, keys) or nil
    if cur == nil then R.state = "unknown"
    elseif tostring(leadNow) ~= lead then R.state = "notlead"
    elseif R.sig == cur then R.state = "on"
    else R.state = "groupchanged" end
  end
  if Lv.HookLive() then R.hook = hookState[sk] or "unset"; R.hookOk = R.hook == "ok" end
  return R
end
function Lv.KillCount(rules, which, grp)                           -- Slaughter.lua:422
  local field = ({max = "killMax", males = "killMales", keep = "killKeep"})[which]
  if not field then return nil end
  local t = type(rules) == "table" and rules[which] or nil
  local v = (type(t) == "table" and grp ~= nil) and tonumber(t[grp]) or nil
  local dflt = tonumber(Lv.KILL_COUNT_DEFAULT[field])
  if which == "max" then if v == nil or v < 0 then return dflt or 0 end return v end
  if which == "males" then if v == nil or v < 0 then return dflt or 1 end return v end
  if v == nil then v = dflt or 1 end
  if v < 1 then return 1 end
  return v
end
-- Lv.SlaughterPlan (Slaughter.lua:718-905), the same order and protections
local CLASS = {males = 1, age = 2, stock = 3}
local function olderFirst(x, y)
  if (x.life or 0) ~= (y.life or 0) then return (x.life or 0) > (y.life or 0) end
  if (x.days or 0) ~= (y.days or 0) then return (x.days or 0) > (y.days or 0) end
  return x.id < y.id
end
local function youngerFirst(x, y)
  if (x.days or 0) ~= (y.days or 0) then return (x.days or 0) < (y.days or 0) end
  if (x.life or 0) ~= (y.life or 0) then return (x.life or 0) < (y.life or 0) end
  return x.id < y.id
end
local function daysOlderFirst(x, y) if (x.days or 0) ~= (y.days or 0) then return (x.days or 0) > (y.days or 0) end return x.id < y.id end
local function lifeLowFirst(x, y) if (x.life or 0) ~= (y.life or 0) then return (x.life or 0) < (y.life or 0) end return youngerFirst(x, y) end
local function ageHits(r, age) return age > 0 and r.lifeSure == true and r.life ~= nil and r.life >= age end
function Lv.SlaughterPlan(rows, rules)
  local out = {kill = {}, spare = {}, counts = {}, keepers = {}, last = {}, order = {}}
  local age = tonumber(rules.age) or 0
  local byG = {}
  for _, r in ipairs(rows) do
    local list = byG[r.group]
    if not list then list = {}; byG[r.group] = list; out.order[#out.order + 1] = r.group end
    list[#list + 1] = r
  end
  table.sort(out.order)
  local picked = {}
  for _, gk in ipairs(out.order) do
    local list = byG[gk]
    local c = {f = 0, m = 0, b = 0}
    local orphanG = false
    for _, r in ipairs(list) do
      if r.baby then c.b = c.b + 1 elseif r.female then c.f = c.f + 1 else c.m = c.m + 1 end
      if r.orphan then orphanG = true end
    end
    c.adult = c.f + c.m
    out.counts[gk] = c
    for _, r in ipairs(list) do
      local why = nil
      if r.tended == false then why = "nottended"
      elseif r.wild then why = "wild"
      elseif r.hook and not rules.hookOk then why = (rules.hook == "nosquare") and "hookaway" or "nohook"
      elseif r.baby then why = "young"
      elseif r.pregnant then why = "pregnant"
      elseif r.needy then why = "mother"
      elseif orphanG and r.female then why = "mother"
      elseif r.named then why = "named" end
      if why then out.spare[r] = why end
    end
    local keep = Lv.KillCount(rules, "keep", gk)
    local fertA, fertB, notYet, sterile = {}, {}, {}, {}
    for _, r in ipairs(list) do
      if not r.baby and not r.female and not r.wild then
        if r.fertileMale then if ageHits(r, age) then fertB[#fertB + 1] = r else fertA[#fertA + 1] = r end
        elseif r.sterile then sterile[#sterile + 1] = r else notYet[#notYet + 1] = r end
      end
    end
    local kList = {}
    if #fertA + #fertB > 0 then
      table.sort(fertA, youngerFirst); table.sort(fertB, youngerFirst)
      for _, r in ipairs(fertA) do kList[#kList + 1] = r end
      for _, r in ipairs(fertB) do kList[#kList + 1] = r end
    else
      table.sort(notYet, daysOlderFirst); table.sort(sterile, daysOlderFirst)
      for _, r in ipairs(notYet) do kList[#kList + 1] = r end
      for _, r in ipairs(sterile) do kList[#kList + 1] = r end
    end
    for i = 1, math.min(keep, #kList) do out.keepers[kList[i]] = true; if out.spare[kList[i]] == nil then out.spare[kList[i]] = "breeder" end end
    local hasProt, freeF = false, {}
    for _, r in ipairs(list) do
      if not r.baby and r.female and not r.wild then if out.spare[r] ~= nil then hasProt = true else freeF[#freeF + 1] = r end end
    end
    if not hasProt and #freeF > 0 then table.sort(freeF, lifeLowFirst); out.last[freeF[1]] = true; out.spare[freeF[1]] = "lastfemale" end
    local listedG, taken = 0, {}
    local mMax = Lv.KillCount(rules, "males", gk)
    if mMax ~= Lv.KILL_MALES_OFF and c.m - mMax > 0 then
      local cand = {}
      for _, r in ipairs(list) do if not r.baby and not r.female and out.spare[r] == nil then cand[#cand + 1] = r end end
      table.sort(cand, olderFirst)
      for i = 1, math.min(c.m - mMax, #cand) do taken[cand[i]] = true; picked[#picked + 1] = {row = cand[i], why = "males"}; listedG = listedG + 1 end
    end
    if age > 0 then
      local cand = {}
      for _, r in ipairs(list) do if not r.baby and out.spare[r] == nil and not taken[r] and ageHits(r, age) then cand[#cand + 1] = r end end
      table.sort(cand, olderFirst)
      for _, r in ipairs(cand) do taken[r] = true; picked[#picked + 1] = {row = r, why = "age"}; listedG = listedG + 1 end
    end
    local sMax = Lv.KillCount(rules, "max", gk)
    if sMax > 0 and c.adult - sMax - listedG > 0 then
      local cand = {}
      for _, r in ipairs(list) do if not r.baby and out.spare[r] == nil and not taken[r] then cand[#cand + 1] = r end end
      table.sort(cand, function(x, y) if x.female ~= y.female then return x.female == false end return olderFirst(x, y) end)
      for i = 1, math.min(c.adult - sMax - listedG, #cand) do taken[cand[i]] = true; picked[#picked + 1] = {row = cand[i], why = "stock"} end
    end
  end
  table.sort(picked, function(x, y)
    local cx, cy = CLASS[x.why] or 9, CLASS[y.why] or 9
    if cx ~= cy then return cx < cy end
    return olderFirst(x.row, y.row)
  end)
  for i, p in ipairs(picked) do p.rank = i; out.kill[i] = p end
  return out
end
local function rowsOf(g) local out = {}; for _, k in ipairs(g.keys) do for _, r in ipairs(animals[k] or {}) do out[#out + 1] = r end end return out end
function Lv.SlaughterPreview(sk, g)
  if not keeperOn then return nil, "off" end
  local rows = rowsOf(groupOf(g.lead))
  local plan = Lv.SlaughterPlan(rows, Lv.KillRules(sk, g.lead))
  return {state = "ok", counts = plan.counts, n = #plan.kill, plan = plan}
end
function Lv.ToolNeeds(site, g, kind) if kind ~= "knife" then return nil end return knifeState[Lv.SiteKey(site)] end
local function sweep(sk)                                           -- Herd.lua:870: a switch whose pen changed is cleared
  local srec = store.sites[sk]
  if not srec then return end
  for k, rec in pairs(srec.zones) do
    if rec.kill == true then
      local keys = Lv.GroupKeysOf(k)
      local lead = keys and Lv.LeaderKey(sk, keys)
      if not keys or lead ~= k or rec.killSig ~= table.concat(keys, ",") then rec.kill = nil; rec.killSig = nil end
    end
  end
end
BanditsNPC = {Livestock = Lv, KeeperEnabled = function() return keeperOn end,
  BeaconRegistry = {Sites = function() local t = {}; for _, s in ipairs(SITES) do t[s.x .. "," .. s.y .. "," .. s.z] = s end return t end,
    KeyFor = function(x, y, z) return x .. "," .. y .. "," .. (z or 0) end,
    MySites = function() local t = {}; for i, s in ipairs(SITES) do t[i] = s end return t end}}
local stepAsked = 0
EmpireCrewJobs = {baseStep = function(player, job, setup)
  stepAsked = stepAsked + 1
  if setup ~= "animals" then return nil end
  return {key = "animals", label = "Animals tab", tip = "Opens NPC Crew's Animals tab.", run = function() return true end}
end}
local handsAuto = true
EmpireCrewHandsOff = {isAuto = function() return handsAuto end}

-- animals: a row as Lv.SlaughterRow makes it (the fields the plan reads)
local nid = 0
local BIGS = {cow = true, pig = true, sheep = true}
local function an(group, sex, o)
  o = o or {}
  nid = nid + 1
  local r = {id = nid, group = group, baby = sex == "b", female = sex == "f", fertileMale = sex == "m" and not o.sterile,
    sterile = o.sterile, life = o.life or 40, lifeSure = true, days = o.days or 400, hook = BIGS[group] or false,
    tended = true, hasDef = true, wild = false, pregnant = o.pregnant, needy = o.needy, named = o.named, milk = o.milk,
    tag = o.tag}
  return r
end
local function herd(spec)   -- { {group, sex, count, o} }
  local out = {}
  for _, s in ipairs(spec) do
    for i = 1, s[3] do
      local o = {}
      for k, v in pairs(s[4] or {}) do o[k] = v end
      if o.step then o.days = (o.days or 400) + i * o.step; o.life = (o.life or 40) + i * (o.lstep or 1) end
      out[#out + 1] = an(s[1], s[2], o)
    end
  end
  return out
end

local M
local function reset()
  md = {}
  SITES = {{x = 100, y = 100, z = 0}, {x = 400, y = 100, z = 0}}
  groups = {
    {keys = {"3"}, name = "Chickens", near = {[A] = true}},
    {keys = {"7"}, name = "Barn", near = {[A] = true}},
    {keys = {"12"}, name = "Middle field", near = {[A] = true, [B] = true}},
    {keys = {"20"}, name = "Goats", near = {[B] = true}},
  }
  animals = {["3"] = herd({{"chicken", "m", 1}, {"chicken", "f", 6}}), ["7"] = herd({{"pig", "m", 1}, {"pig", "f", 4}})}
  store = {sites = {}}
  -- King set the pen "Goats" himself before this file came: its day limit
  siteRec(B).zones["20"] = {killDay = 4, keeper = "Ann"}
  setCalls = {}
  WHO = "mod"
  killLive, keeperOn, paused, hookLive = true, true, false, true
  hookState, knifeState, refuseOnce = {}, {}, nil
  mp, handsAuto = false, true
  lines = {}
  ms = ms + 10000
  M.resetSession()
end
local function modCalls(sk, zone)
  local out = {}
  for _, c in ipairs(setCalls) do
    if c.who == "mod" and (sk == nil or c.sk == sk) and (zone == nil or c.zone == zone) then out[#out + 1] = c end
  end
  return out
end
local function callText(list)
  local t = {}
  for _, c in ipairs(list) do t[#t + 1] = c.field .. (c.key and ("[" .. c.key .. "]") or "") .. "=" .. tostring(c.value) end
  return table.concat(t, " ")
end
local function king(sk, zone, field, value, key)   -- King's own change in NPC Crew's window: the same setter
  WHO = "king"
  local ok, code = Lv.SetRule(sk, zone, field, value, key)
  WHO = "mod"
  ms = ms + 10000
  return ok, code
end
local function state(sk, lead) return Lv.KillRules(sk, lead).state end
local WANT = "killMax[chicken]=10 killMax[pig]=10 killMax[turkey]=10 killAge=0 kill=true"

-- ---------------------------------------------------------------- scenarios
local SC = {}

-- 1. switched on once, through the setter, in the window's order; King's pen and a shared pen left alone
function SC.apply()
  reset()
  local r = {}
  local got = M.auto()
  r.count = got == 2
  r.chickens = callText(modCalls(A, "3")) == WANT
  r.barn = callText(modCalls(A, "7")) == WANT
  r.allOk = true
  for _, c in ipairs(modCalls()) do if not c.ok then r.allOk = false end end
  r.shared = #modCalls(nil, "12") == 0
  r.goats = #modCalls(B, "20") == 0
  r.on = state(A, "3") == "on" and state(A, "7") == "on"
  r.offShared = state(A, "12") == "off" and state(B, "20") == "off"
  r.lineA = linesWith("[EmpireCrewSlaughter] beacon " .. A .. ": slaughter switched on in \"Chickens\" and \"Barn\": keeps 1 male"
    .. " of each kind and every cow and ewe, culls chickens, turkeys and pigs above 10 grown a pen, never the young or pregnant") == 1
  r.lineB = linesWith("[EmpireCrewSlaughter] beacon " .. B .. ": \"Goats\" has slaughter rules set by hand: left as they are") == 1
  r.oneLineEach = linesWith("[EmpireCrewSlaughter] beacon") == 2
  local d = md.EmpireCrewSlaughter or {}
  r.store = type(d.ours) == "table" and type(d.ours[A .. "|3"]) == "table" and type(d.ours[A .. "|7"]) == "table"
    and d.hand and d.hand[B .. "|20"] == true and d.ours[B .. "|20"] == nil
  -- a second and third pass: nothing written, nothing said
  local before, said = #setCalls, #lines
  ms = ms + 10000; M.resetSession(); M.auto(); M.auto()
  r.once = #setCalls == before and #lines == said
  r.goatsKept = Lv.ZoneRec(B, "20").killDay == 4 and Lv.ZoneRec(B, "20").kill == nil
  r.plain = plainWords(lines)
  r.calls = callText(modCalls())
  return r
end

-- 2. King's later choice in NPC Crew's window is never undone
function SC.king()
  reset()
  M.auto()
  local r = {}
  -- off for the chickens
  king(A, "3", "kill", false)
  local before = #modCalls()
  lines = {}
  M.auto(); M.auto()
  r.offKept = #modCalls() == before and state(A, "3") == "off" and Lv.ZoneRec(A, "3").kill == false
  r.offSaid = linesWith("slaughter switched off by hand in \"Chickens\": it stays off") == 1
  -- a count changed for the barn: kept, and the pen is King's even when it later changes shape
  king(A, "7", "killMax", 4, "pig")
  M.auto()
  r.editKept = #modCalls() == before and Lv.ZoneRec(A, "7").killMax.pig == 4
  r.editSaid = linesWith("\"Barn\" has slaughter rules set by hand: left as they are") == 1
  groups[#groups + 1] = {keys = {"8"}, name = "Barn yard", near = {[A] = true}}
  local g7 = groupOf("7"); local g8 = groupOf("8")
  g7.keys = {"7", "8"}; g8.keys = {}; sweep(A)
  ms = ms + 10000
  M.auto()
  r.shapeKing = #modCalls() == before and state(A, "7") == "off"
  -- the window's "on" by King after that: his too, nothing written by this file
  king(A, "7", "kill", true)
  M.auto()
  r.kingOn = #modCalls() == before and state(A, "7") == "on"
  r.plain = plainWords(lines)
  return r
end

-- 3. a pen that changes shape keeps this file's rules: the switch is set again for the pen as it is now
function SC.shape()
  reset()
  M.auto()
  local r = {}
  groups[#groups + 1] = {keys = {"4"}, name = "Run", near = {[A] = true}}
  local g3, g4 = groupOf("3"), groupOf("4")
  g3.keys = {"3", "4"}; g4.keys = {}
  r.changed = state(A, "3") == "groupchanged"
  local before = #modCalls()
  ms = ms + 10000
  M.auto()
  local new = {}
  for i = before + 1, #modCalls() do new[#new + 1] = modCalls()[i] end
  r.switchOnly = callText(new) == "kill=true"
  r.onAgain = state(A, "3") == "on" and Lv.ZoneRec(A, "3").killSig == "3,4"
  r.said = linesWith("\"Chickens\" changed shape, so slaughter is switched on again with the same rules") == 1
  -- NPC Crew's sweep cleared the switch (nil, not false): set again too
  g3.keys = {"3", "4", "5"}
  sweep(A)
  r.swept = Lv.ZoneRec(A, "3").kill == nil
  ms = ms + 10000; M.resetSession()
  M.auto()
  r.sweptAgain = state(A, "3") == "on"
  -- a new pen later: switched on there only
  groups[#groups + 1] = {keys = {"30"}, name = "Turkeys", near = {[A] = true}}
  before = #modCalls()
  M.auto()
  local later = {}
  for i = before + 1, #modCalls() do later[#later + 1] = modCalls()[i] end
  r.newPen = callText(later) == WANT and later[1].zone == "30" and state(A, "30") == "on"
  return r
end

-- 4. never: multiplayer, Hands off off, slaughter locked, animal keeping off, no NPC Crew; a refusal half way
function SC.guards()
  local r = {}
  reset(); mp = true
  r.mp = M.auto() == 0 and #setCalls == 0
  reset(); handsAuto = false
  r.handsOff = M.auto() == 0 and #setCalls == 0
  reset(); killLive = false
  r.locked = M.auto() == 0 and #setCalls == 0 and linesWith("nothing switched on: NPC Crew's slaughter is locked") == 1
  local l = M.line(nil)
  r.lockedLine = l and l.value == "Off: NPC Crew's slaughter is locked." or false
  r.lockedLineText = l and l.value
  reset(); keeperOn = false
  r.keeper = M.auto() == 0 and #setCalls == 0
  reset()
  local keep = BanditsNPC
  BanditsNPC = nil
  local ok = pcall(M.auto)
  r.noCrew = ok and #setCalls == 0 and linesWith("nothing done: NPC Crew isn't running") == 1
  BanditsNPC = keep
  -- the switch refused once (half written): the next pass finishes it, never taken for King's
  reset(); refuseOnce = {kill = "toomany"}
  M.auto()
  r.refusedSaid = linesWith("\"Chickens\" not switched on (NPC Crew said kill: toomany), tried again in 10 minutes") == 1
  r.refusedOff = state(A, "3") == "off"
  ms = ms + 10000
  M.auto()
  r.finished = state(A, "3") == "on" and not (md.EmpireCrewSlaughter.hand or {})[A .. "|3"]
  return r
end

-- 5. the protections hold with the rules written: never the last pair, young, pregnant, nursing, named or milking animal
local function planFor(lead, rows, hook)
  hookState[A] = hook or "ok"
  local R = Lv.KillRules(A, lead)
  return Lv.SlaughterPlan(rows, R), R
end
local function killedRows(plan) local out = {}; for _, e in ipairs(plan.kill) do out[#out + 1] = e.row end return out end
local function noneOf(rows, f) for _, r in ipairs(rows) do if r[f] then return false end end return true end
local function countIf(rows, f) local k = 0; for _, r in ipairs(rows) do if f(r) then k = k + 1 end end return k end
function SC.protect()
  reset()
  M.auto()
  local r = {}
  -- the last pair of chickens: nothing
  local pair = herd({{"chicken", "m", 1}, {"chicken", "f", 1}})
  r.pair = #planFor("3", pair).kill == 0
  -- a big flock: 3 roosters, 12 hens (one named, one pregnant), 5 chicks
  local flock = herd({{"chicken", "m", 3, {step = 30}}, {"chicken", "f", 10, {step = 20}}, {"chicken", "f", 1, {named = true, life = 90}},
    {"chicken", "f", 1, {pregnant = true, life = 95}}, {"chicken", "b", 5}})
  local k = killedRows(planFor("3", flock))
  r.flockN = #k == 5
  r.flockMales = countIf(k, function(x) return not x.female end) == 2
  r.flockSafe = noneOf(k, "baby") and noneOf(k, "named") and noneOf(k, "pregnant")
  r.flockKept = (15 - #k) == 10
  r.flockN_ = #k
  -- cows: 2 bulls, 11 cows (milking, one in calf, one very old), 2 calves: only the older bull
  local cows = herd({{"cow", "m", 2, {step = 50}}, {"cow", "f", 9, {milk = true, step = 10}}, {"cow", "f", 1, {pregnant = true}},
    {"cow", "f", 1, {milk = true, life = 99.5, days = 3000, tag = "old"}}, {"cow", "b", 2}})
  k = killedRows(planFor("7", cows))
  r.cowsN = #k == 1 and not k[1].female and not k[1].baby
  r.cowsN_ = #k
  r.cowsSafe = noneOf(k, "milk") and noneOf(k, "pregnant") and noneOf(k, "baby")
  -- sheep: 3 rams, 6 ewes in milk, 3 lambs (one ewe whose lamb still needs her): the 2 older rams
  local sheep = herd({{"sheep", "m", 3, {step = 40}}, {"sheep", "f", 5, {milk = true}}, {"sheep", "f", 1, {needy = true}},
    {"sheep", "b", 3}})
  k = killedRows(planFor("7", sheep))
  r.sheep = #k == 2 and noneOf(k, "female") and noneOf(k, "milk") and noneOf(k, "needy")
  -- pigs: 1 boar, 12 sows (2 in pig), 8 piglets: the 3 oldest open sows, never the boar
  local pigs = herd({{"pig", "m", 1}, {"pig", "f", 10, {step = 15}}, {"pig", "f", 2, {pregnant = true, life = 98}}, {"pig", "b", 8}})
  k = killedRows(planFor("7", pigs))
  r.pigs = #k == 3 and noneOf(k, "pregnant") and noneOf(k, "baby") and countIf(k, function(x) return not x.female end) == 0
  r.pigsN_ = #k
  -- without a hook nothing big is taken (NPC Crew's own rule)
  k = killedRows(planFor("7", pigs, "unset"))
  r.noHook = #k == 0
  return r
end

-- 6. the Hands off to-dos and the rules line
local function needText(list, pat) for _, nd in ipairs(list or {}) do if nd.text:find(pat, 1, true) then return nd end end return nil end
function SC.todos()
  reset()
  animals["7"] = herd({{"pig", "m", 2}, {"pig", "f", 4}})   -- a spare boar is due
  M.auto()
  local r = {}
  ms = ms + 10000
  local nd = M.needs(nil)
  local hook = needText(nd, "butcher hook")
  r.hook = hook ~= nil and hook.text == "Crew base 1: No butcher hook, so the spare pigs wait: put one up near the pens and assign it in"
    .. " the Animals tab."
  r.hookText = hook and hook.text
  r.hookFix = hook ~= nil and type(hook.fix) == "table" and hook.fix.key == "animals"
  r.noKnifeNeed = needText(nd, "knife") == nil
  local l = M.line(nil)
  r.line = l ~= nil and l.label == "Slaughter" and l.value == "On in 2 of 4 pens: keeps 1 male of each kind and every cow and"
    .. " ewe, culls chickens, turkeys and pigs above 10 grown a pen, never the young or pregnant. \"Goats\" off, as you set"
    .. " it. \"Middle field\" off: two crew bases reach it, so it's yours."
  r.lineText = l and l.value
  -- no knife the keepers can reach
  knifeState[A] = "missing"; ms = ms + 10000
  local kn = needText(M.needs(nil), "knife")
  r.knife = kn ~= nil and kn.text == "Crew base 1: No knife for slaughter: put a kitchen knife, hunting knife or meat cleaver in the"
    .. " collection crate." and type(kn.tip) == "string"
  knifeState[A] = "ok"
  -- a hook that works, one that is far (not loaded), one taken down
  hookState[A] = "ok"; ms = ms + 10000
  r.hookOk = needText(M.needs(nil), "butcher hook") == nil
  hookState[A] = "nosquare"; ms = ms + 10000
  r.hookAway = needText(M.needs(nil), "butcher hook") == nil
  hookState[A] = "gone"; ms = ms + 10000
  local g = needText(M.needs(nil), "butcher hook")
  r.hookGone = g ~= nil and g.text:find("The butcher hook is gone, so the spare pigs wait", 1, true) ~= nil
  -- nothing big due: no hook to-do
  hookState[A] = nil
  animals["7"] = herd({{"pig", "m", 1}, {"pig", "f", 4}}); ms = ms + 10000
  r.notDue = needText(M.needs(nil), "butcher hook") == nil
  -- King switched the chickens off: the line says so; slaughter off everywhere: no to-do
  king(A, "3", "kill", false); M.auto(); ms = ms + 10000
  l = M.line(nil)
  r.lineOff = l ~= nil and l.value:find("^On in 1 of 4 pens: keeps 1 male") ~= nil
    and l.value:find("\"Chickens\" and \"Goats\" off, as you set it.", 1, true) ~= nil
  r.lineOffText = l and l.value
  king(A, "7", "kill", false); M.auto(); knifeState[A] = "missing"; animals["7"] = herd({{"pig", "m", 3}}); ms = ms + 10000
  r.allOff = #M.needs(nil) == 0
  l = M.line(nil)
  r.allOffLine = l ~= nil and l.tone == "dim" and l.value:find("^Off") ~= nil
  r.allOffText = l and l.value
  local texts = {}
  for _, x in ipairs(lines) do texts[#texts + 1] = x end
  for _, x in ipairs(nd) do texts[#texts + 1] = x.text; texts[#texts + 1] = x.tip end
  r.plain = plainWords(texts)
  return r
end

-- 7. 76's Hands off tab shows the to-dos and the line at the end of the pens (SRC2 = 76_CrewEconomy.lua)
function SC.tab()
  reset()
  animals["7"] = herd({{"pig", "m", 2}, {"pig", "f", 4}})
  M.auto()
  local r = {}
  if not (SRC2 and SRC2 ~= "") then r.skipped = true; return r end
  local keepH = EmpireCrewHandsOff
  EmpireCrewHandsOff = {isAuto = function() return true end, status = function()
    return {auto = true, range = 45, inBase = true, bases = {{collection = {box = "Crate", by = "auto"}, dung = {box = "Box", by = "auto"},
      zones = {{name = "Chickens", keepers = {"Ann"}, raking = true, troughs = {}}, {name = "Barn", keepers = {"Ann"}, raking = true,
      troughs = {}}}}}}
  end}
  local okL = pcall(function() EmpireCrewEconomy = nil; assert(load(SRC2, "76_CrewEconomy"))() end)
  local E = okL and EmpireCrewEconomy or nil
  r.loaded = E ~= nil and type(E.handsOff) == "function"
  if r.loaded then
    ms = ms + 10000
    local ok, v = pcall(E.handsOff, nil)
    r.ran = ok and type(v) == "table"
    if r.ran then
      r.need = needText(v.needs, "No butcher hook, so the spare pigs wait") ~= nil
      local pens = nil
      for _, sec in ipairs(v.sections or {}) do if sec.title == "Pens" then pens = sec end end
      local last = pens and pens.lines[#pens.lines]
      r.line = last ~= nil and last.label == "Slaughter" and last.value:find("^On in 2 of 4 pens") ~= nil
      r.lineText = last and (last.label .. ": " .. tostring(last.value))
    else r.err = v end
  end
  EmpireCrewHandsOff = keepH
  return r
end

-- ---------------------------------------------------------------- run
assert(load(SRC, "86_CrewSlaughter"))()
M = EmpireCrewSlaughter
local ap = SC.apply()
expect("switched on once a pen, through Lv.SetRule, in the window's order (counts, age rule, switch last)",
  ap.chickens and ap.barn and ap.allOk, ap.calls)
expect("two pens switched on, both on in NPC Crew's own reading (Lv.KillRules state on)", ap.count and ap.on)
expect("a pen two crew bases reach is not touched", ap.shared and ap.offShared)
expect("a pen King set by hand before (its day limit) is not touched, and stays as he set it", ap.goats and ap.goatsKept)
expect("one console line a base: the rules in plain words", ap.lineA and ap.lineB and ap.oneLineEach, table.concat(lines, " | "))
expect("ModData records what this file applied and which pen is King's", ap.store)
expect("applied once: later passes write nothing and say nothing", ap.once)
expect("console words plain (no she/her, no other game named)", ap.plain)

local kg = SC.king()
expect("King switches slaughter off: it stays off, never switched back on", kg.offKept)
expect("King's off: one console line says it stays off", kg.offSaid)
expect("King changes a count: kept, never written over", kg.editKept and kg.editSaid)
expect("King's pen that later changes shape is not switched on again", kg.shapeKing)
expect("King's own on after that is his: nothing written by this file", kg.kingOn)

local sh = SC.shape()
expect("a pen joined to another counts as changed in NPC Crew", sh.changed)
expect("the changed pen gets only the switch again, for its shape now (killSig 3,4)", sh.switchOnly and sh.onAgain)
expect("the changed pen: one console line", sh.said)
expect("NPC Crew's sweep cleared the switch: set again", sh.swept and sh.sweptAgain)
expect("a pen made later is switched on, and only it is written", sh.newPen)

local gd = SC.guards()
expect("multiplayer: nothing written", gd.mp)
expect("Hands off switched off: nothing written", gd.handsOff)
expect("slaughter locked in NPC Crew: nothing written, said once", gd.locked)
expect("slaughter locked: the Hands off line says off and why", gd.lockedLine, gd.lockedLineText)
expect("NPC Crew's animal keeping off: nothing written", gd.keeper)
expect("no NPC Crew: no error, said once", gd.noCrew)
expect("a switch refused half way: said, and the next pass finishes it (never taken for King's)",
  gd.refusedSaid and gd.refusedOff and gd.finished)

local pr = SC.protect()
expect("the last pair is never taken", pr.pair)
expect("a big flock: 2 spare roosters and the 3 oldest hens above 10; never a chick, the named or the pregnant hen",
  pr.flockN and pr.flockMales and pr.flockSafe and pr.flockKept, pr.flockN_)
expect("cows: only the older bull; never a milking cow, the cow in calf, the very old milking cow or a calf",
  pr.cowsN and pr.cowsSafe, pr.cowsN_)
expect("sheep: only the 2 older rams; never a ewe in milk or one whose lamb needs her", pr.sheep)
expect("pigs: the 3 oldest open sows above 10; never the boar, a sow in pig or a piglet", pr.pigs, pr.pigsN_)
expect("no butcher hook: no pig, cow or sheep is taken", pr.noHook)

local td = SC.todos()
expect("a spare pig and no butcher hook: one to-do, with the Animals tab button", td.hook and td.hookFix, td.hookText)
expect("a knife within reach: no knife to-do", td.noKnifeNeed)
expect("the rules line: what NPC Crew does, and why the shared pen is off", td.line, td.lineText)
expect("no knife the keepers can reach: one to-do", td.knife)
expect("the hook works, or is only far away: no hook to-do", td.hookOk and td.hookAway)
expect("the hook was taken down: the to-do says so", td.hookGone)
expect("no pig, cow or sheep due: no hook to-do", td.notDue)
expect("King's off shows on the line", td.lineOff, td.lineOffText)
expect("slaughter off everywhere: no to-do, the line says off", td.allOff and td.allOffLine, td.allOffText)
expect("to-do and console words plain", td.plain)

local tb = SC.tab()
if not tb.skipped then
  expect("76's Hands off tab: the butcher hook to-do and the Slaughter line at the end of the pens",
    tb.loaded and tb.ran and tb.need and tb.line, tostring(tb.lineText) .. " " .. tostring(tb.err))
end

-- ---------------------------------------------------------------- mutations: each check catches its rule undone
local function mutate(src, from, to)
  local i = src:find(from, 1, true)
  assert(i, "mutation anchor missing: " .. from)
  return src:sub(1, i - 1) .. to .. src:sub(i + #from)
end
local function mutant(src, sc, test)
  MUTE = true
  assert(load(src, "86_CrewSlaughter"))()
  M = EmpireCrewSlaughter
  local ok, r = pcall(SC[sc])
  assert(load(SRC, "86_CrewSlaughter"))()
  M = EmpireCrewSlaughter
  MUTE = false
  if not ok then return true end   -- the scenario broke: caught
  return not test(r)
end
local MUT = {
  {"King's off taken as this file's again", 'if st == "off" then markHand(d, b.sk, p); return "handoff" end',
    'if st == "off" then st = "full" end', "king", function(r) return r.offKept end},
  {"King's edit not marked as his", 'if st == "edited" then markHand(d, b.sk, p); return "hand" end', "", "king",
    function(r) return r.shapeKing end},
  {"King's rules from before written over", "            if hasKillFields(rawOf(a, b.sk, k)) then\n", "            if false then\n",
    "apply", function(r) return r.goats and r.goatsKept end},
  {"written every pass", 'if r.kill == true and R.state == "on" then rec.fail = nil; return nil end', "", "apply",
    function(r) return r.once end},
  {"a shared pen written", "if p.shared or handPen(d, b.sk, p) then return nil end", "if handPen(d, b.sk, p) then return nil end",
    "apply", function(r) return r.shared end},
  {"multiplayer not kept out", "    if mpClient() or not CFG.ENABLED then return 0 end\n    if handsOffOff()",
    "    if not CFG.ENABLED then return 0 end\n    if handsOffOff()", "guards", function(r) return r.mp end},
  {"Hands off switch ignored", "    if handsOffOff() then return 0 end\n", "", "guards", function(r) return r.handsOff end},
  {"cows and sheep capped too", 'CAPPED      = { "chicken", "pig", "turkey" }', 'CAPPED      = { "chicken", "cow", "pig", "sheep", "turkey" }',
    "protect", function(r) return r.cowsN and r.cowsSafe and r.sheep end},
  {"the old-age rule left on", "AGE         = 0,", "AGE         = 99,", "protect", function(r) return r.cowsN and r.cowsSafe end},
  {"the herd cut to 2 a pen", "HERD        = 10,", "HERD        = 2,", "protect",
    function(r) return r.flockN and r.flockKept and r.pigs end},
  {"the switch written first", "    local out = {}\n    for _, gk in ipairs(CFG.CAPPED)",
    "    local out = { { field = \"kill\", value = true } }\n    for _, gk in ipairs(CFG.CAPPED)", "apply",
    function(r) return r.chickens and r.barn end},
  {"a changed pen not switched on again", 'local ok, why = apply(a, b.sk, p, "kill")', "local ok, why = true, nil", "shape",
    function(r) return r.switchOnly and r.onAgain end},
  {"the knife to-do dropped", "        if knife then\n", "        if false then\n", "todos", function(r) return r.knife end},
  {"a far hook taken for a missing one", 'R.hookOk ~= true and R.hook ~= "nosquare"', "R.hookOk ~= true", "todos",
    function(r) return r.hookAway end},
  {"the hook to-do with nothing due", "if m > males or (max > 0 and adult > max) then", "if true then", "todos",
    function(r) return r.notDue end},
  {"the line says on with nothing on", 'local on = R.state == "on" and R.bad ~= true', "local on = true", "todos",
    function(r) return r.allOff and r.allOffLine end},
}
for _, m in ipairs(MUT) do
  local src = mutate(SRC, m[2], m[3])
  if m[1] == "the switch written first" then src = mutate(src, "    out[#out + 1] = { field = \"kill\", value = true }\n    return out", "    return out") end
  expect("mutation: " .. m[1] .. " -> the " .. m[4] .. " checks fail", mutant(src, m[4], m[5]))
end

realprint(n .. " checks, " .. fails .. " failed")
if fails > 0 then error(fails .. " checks failed") end
