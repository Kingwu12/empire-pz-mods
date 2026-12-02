-- NPC Crew (Bandits 3.14.93.1) stand-in for the work-area tests (crewsetup_test.lua, crewui_test.lua section L), with
-- the installed mod's data shapes and signatures:
--   * a base's areas in site.zones ({ kind, fid, no, parts = { { x1, y1, x2, y2 } } }): fishing spots ("fish"), fields
--     ("farm") and the three forest kinds ("forest" plant, "fclear" clear, "fyard" yard). ForestZones.ZonesOf / ZoneById /
--     Rect / Name / Site / UsedBy, Zones.OfKind / Remove, Farm.Fields / FieldName / Rule, SiteRules.FarmZoneById,
--     Fishing.ZoneOf, Storage.FishCrateOf; a shared mow area (SiteRules.MowZone); pens
--     (Livestock.ZonesOfSite -> { lead, name, dist }); water lists
--     (WaterLists.Lists -> { lid, no, name, d }, WaterLists.Name).
--   * the Interact doors: CommitForestZone (gives the drawer's empty plant/clear slot the new area and asks "start
--     now?" with an ISModalDialog, as :7115 does), ForestAssign, RequestOrder (asks first when the member is mid-job or
--     on a shift plan, :6889) / ApplyOrder, ForestZoneDelete, OrderFish, RequestFarm / RequestLivestock
--     (onDone(ok, code, afterYes, started), :4106 / :3788), WaterAssign / OrderWater / WaterListDelete, plus the old
--     SetOrder / OrderHaul / OrderFarm / OrderLivestock.
--   * the drag tools: BanditsNPCForestCursor.Begin(player, zombie, kind, opts) and BanditsNPCZoneCursor.Begin(player,
--     site, kind, onDone, opts), each with Cancel. W.finishForest / W.finishZone / W.escape play their Finish and Esc in
--     the mod's order (the forest tool commits, then cancels; the area tool saves, cancels, then calls onDone).
--   * the windows it opens (water, boil, crop, beacon tabs), logged in W.opened.
-- The caller gives ISModalDialog, Events and getTimestampMs. Every call lands in W.calls ("Mia:ForestAssign c F1").
-- Use: local W = assert(load(SRCn, "npccrew_standin"))(); W.reset(); local s, sk = W.site(100, 100); local b, z = W.npc("Mia", s)
local W = {}

local function tk(x, y, z) return x .. "," .. y .. "," .. (z or 0) end
W.tk = tk

local FKIND = { clear = "fclear", yard = "fyard", forest = "forest" }

function W.log(s) W.calls[#W.calls + 1] = s end
function W.call(z, what) W.log(tostring(z and z.brain and z.brain.fullname or "?") .. ":" .. what) end
function W.called(what) for _, c in ipairs(W.calls) do if c == what then return true end end return false end
-- the position of a call in the log (0 when never made): order checks
function W.at(what) for i, c in ipairs(W.calls) do if c == what then return i end end return 0 end
function W.prog(z) return z.brain.program and z.brain.program.name end

function W.site(x, y, o)
  local s = { x = x, y = y, z = 0, zone = { parts = { { x1 = x - 10, y1 = y - 10, x2 = x + 10, y2 = y + 10 } }, z = 0 },
              zones = {}, wlists = {}, animals = {} }
  for k, v in pairs(o or {}) do s[k] = v end
  local key = tk(x, y, 0)
  W.sites[key] = s
  return s, key
end

function W.npc(name, s, o)
  o = o or {}
  local b = { fullname = name, npcUid = "u-" .. name, recruited = true, program = { name = o.prog or "NPCCompanion" },
              skills = o.skills or {} }
  local z = { brain = b, site = s }
  function z:getX() return s.x end
  function z:getY() return s.y end
  function z:getZ() return 0 end
  function z:getVehicle() return nil end
  W.crew[#W.crew + 1] = { brain = b, zombie = z, away = o.away == true }
  return b, z
end

-- an area as NPC Crew saves it: the next number of its kind, one part
function W.zone(s, kind, x1, y1, x2, y2, o)
  o = o or {}
  local no = 0
  for _, zn in ipairs(s.zones) do if zn.kind == kind then no = math.max(no, zn.no or 0) end end
  W.nextFid = (W.nextFid or 0) + 1
  local zn = { kind = kind, no = no + 1, fid = o.fid or (kind:sub(1, 2):upper() .. W.nextFid), name = o.name,
               parts = { { x1 = x1, y1 = y1, x2 = x2, y2 = y2 } }, z = 0 }
  s.zones[#s.zones + 1] = zn
  return zn
end

local function ofKind(s, kind)
  local out = {}
  if type(s) == "string" then s = W.sites[s] end
  if type(s) ~= "table" then return out end
  for _, zn in ipairs(s.zones or {}) do if zn.kind == kind then out[#out + 1] = zn end end
  return out
end
local function removeZone(s, zone)
  for i = #s.zones, 1, -1 do if s.zones[i] == zone then table.remove(s.zones, i); return true end end
  return false
end

-- ---- the Interact doors ----
local I = {}
W.I = I
function I.SetOrder(z, p) W.call(z, "SetOrder " .. p); z.brain.program = { name = p } end
function I.OrderHaul(z) W.call(z, "OrderHaul"); z.brain.program = { name = "NPCHaul" }; return true end
function I.OrderFarm(z) W.call(z, "OrderFarm"); z.brain.program = { name = "NPCFarm" }; return true, "ok" end
function I.OrderLivestock(z) W.call(z, "OrderLivestock"); z.brain.program = { name = "NPCLivestock" }; return true, "ok" end
function I.ApplyOrder(z, p) W.call(z, "ApplyOrder " .. p); z.brain.program = { name = p } end
-- asks first (a modal, answered by W.answer) when the member is mid-job or on a shift plan; otherwise proceeds at once
function I.RequestOrder(z, p, onProceed, onAfterYes)
  W.call(z, "RequestOrder " .. p)
  if not BanditsNPC.MayCommand(z) then return end
  local function proceed()
    if onProceed then onProceed() else I.ApplyOrder(z, p) end
  end
  local nm = z.brain.fullname
  if W.MIDJOB[nm] or W.SCHED[nm] then
    W.asks[#W.asks + 1] = { z = z, prog = p, yes = function()
      W.call(z, "RequestOff " .. p)
      if onAfterYes then onAfterYes() end
    end }
    return
  end
  proceed()
end
function I.ForestAssign(z, sk, slot, fid)
  W.call(z, "ForestAssign " .. slot .. " " .. tostring(fid))
  if W.COMMIT.assign then return false, W.COMMIT.assign end
  local fo = z.brain.forester
  if not (type(fo) == "table" and fo.s == sk) then fo = { s = sk }; z.brain.forester = fo end
  fo[slot] = fid
  return true, "ok"
end
-- NPC Crew's commit: saves the area into the base; a new plant or clear area goes into the drawer's empty slot of that
-- kind, then it asks "start now?" (askStartWorking)
function W.commitOrig(zombie, x1, y1, x2, y2, zz, extend, opts)
  opts = opts or {}
  W.call(zombie, "Commit " .. tostring(opts.kind))
  if W.COMMIT.code then return false, W.COMMIT.code end
  local s = W.sites[opts.sk]
  if not s then return false, "nobase" end
  local zn = W.zone(s, opts.kind, x1, y1, x2, y2)
  if opts.kind ~= "fyard" then
    local slot = (opts.kind == "forest") and "f" or "c"
    local fo = zombie.brain.forester
    if not (type(fo) == "table" and fo.s == opts.sk) then fo = { s = opts.sk }; zombie.brain.forester = fo end
    if not fo[slot] then fo[slot] = zn.fid end
    ISModalDialog:new(0, 0, 300, 150, "Area marked out. " .. zombie.brain.fullname .. " is not working the forest yet -- start now?")
  end
  return true, zn.fid
end
function I.ForestZoneDelete(sk, fid)
  W.log("ForestZoneDelete " .. tostring(fid))
  local s = W.sites[sk]
  for _, zn in ipairs(s and s.zones or {}) do
    if zn.fid == fid then removeZone(s, zn); return true, "ok" end
  end
  return false, "nozone"
end
function I.OrderFish(z, sk)
  W.call(z, "OrderFish")
  z.brain.fishSite = sk
  z.brain.program = { name = "NPCFish" }
  return true
end
local function request(field, prog, label)
  return function(z, sk, id, onDone, all)
    W.call(z, label .. " " .. tostring(id))
    if not BanditsNPC.MayCommand(z) then return false end
    local function assign()
      z.brain[field] = { s = sk, all = all == true, z = { [id] = true } }
      return true, "ok"
    end
    I.RequestOrder(z, prog, function()
      local ok, code = assign()
      I.ApplyOrder(z, prog)
      if onDone then pcall(onDone, ok, code, false, true, nil) end
    end, function()
      local ok, code = assign()
      if onDone then pcall(onDone, ok, code, true, nil, nil) end
    end)
    return true
  end
end
I.RequestFarm = request("farm", "NPCFarm", "RequestFarm")
I.RequestLivestock = request("livestock", "NPCLivestock", "RequestLivestock")
function I.WaterAssign(z, sk, lid) W.call(z, "WaterAssign " .. lid); z.brain.wcarrier = { s = sk, l = lid }; return true, "ok" end
function I.OrderWater(z) W.call(z, "OrderWater"); z.brain.program = { name = "NPCWater" }; return true end
function I.WaterListDelete(sk, lid)
  W.log("WaterListDelete " .. tostring(lid))
  local s = W.sites[sk]
  if not (s and s.wlists[lid]) then return false, "nolist" end
  s.wlists[lid] = nil
  return true, "ok"
end

-- ---- BanditsNPC ----
BanditsNPC = {
  TRANSIENT_PROGRAMS = {},
  MayCommand = function(z) return not (z and z.brain and z.brain.foreign) end,
  AtBase = function(z) return z.site, z.site ~= nil end,
  ResolvedProgram = function(b) return b.program and b.program.name end,
  KeeperEnabled = function() return true end,
  FarmerEnabled = function() return true end,
  Base = { Zone = function(s) return s.zone end },
  Zones = {
    KIND = { BASE = "base", FISH = "fish", MOW = "mow" },
    Contains = function(zone, x, y)
      local p = zone.parts[1]
      return x >= p.x1 and x <= p.x2 + 1 and y >= p.y1 and y <= p.y2 + 1
    end,
    OfKind = function(s, kind) return ofKind(s, kind) end,
    Remove = function(s, zone)
      W.log("Zones.Remove " .. tostring(zone and zone.kind) .. " " .. tostring(zone and zone.fid))
      if not (type(s) == "table" and zone) then return false end
      local ok = removeZone(s, zone)
      if ok and zone.kind == "fish" and #ofKind(s, "fish") == 0 then s.fishCrate = nil end
      return ok
    end,
  },
  BeaconRegistry = { KeyFor = function(x, y, z) return tk(x, y, z) end },
  Squad = { Collect = function()
    local out = {}
    for _, e in ipairs(W.crew) do out[#out + 1] = { brain = e.brain, zombie = (not e.away) and e.zombie or nil, away = e.away } end
    return out
  end },
  Schedule = { IsOn = function(z) return W.SCHED[z.brain.fullname] == true end, HOME_RANGE = 75 },
  Routine = { MidJob = function(b) return W.MIDJOB[b.fullname] == true end },
  Skills = { Level = function(b, key) return (b.skills or {})[key] or 0 end },
  Interact = I,
  Persistence = { RecordSoon = function(z, why) W.call(z, "Record " .. why) end },
  Haul = { Enabled = function() return true end },
  Storage = { Data = function(s) return s.storage or {} end, BinsFor = function(s) return s.bins or {} end,
              FishCrateOf = function(s) return s.fishCrate end },
  Farm = {
    Fields = function(s) return ofKind(s, "farm") end,
    FieldName = function(zn) return "Field " .. tostring(zn.no or "?") end,
    Rule = function(sk, fid, key) local s = W.sites[sk]; return (key == "crop" and s and s.crops and s.crops[fid]) or false end,
  },
  SiteRules = {
    FarmZoneById = function(s, fid)
      for _, zn in ipairs(ofKind(s, "farm")) do if zn.fid == fid then return zn end end
      return nil
    end,
    MowZone = function(s) return ofKind(s, "mow")[1] end,
  },
  Livestock = { ZonesOfSite = function(s) return s.animals or {} end },
  Fishing = { ZoneOf = function(s) return ofKind(s, "fish")[1] end },
  ForestZones = {
    KIND_PLANT = "forest", KIND_CLEAR = "fclear", KIND_YARD = "fyard",
    Known = function() return true end,
    Site = function(sk) return W.sites[sk] end,
    ZonesOf = function(s, kind) return ofKind(s, kind) end,
    ZoneById = function(s, fid, kind)
      if type(s) == "string" then s = W.sites[s] end
      for _, zn in ipairs(s and s.zones or {}) do
        if zn.fid == fid and (kind == nil or zn.kind == kind) and (zn.kind == "forest" or zn.kind == "fclear" or zn.kind == "fyard") then
          return zn
        end
      end
      return nil
    end,
    Rect = function(zn) local p = zn.parts[1]; return { x1 = p.x1, y1 = p.y1, x2 = p.x2, y2 = p.y2, z = 0 } end,
    Name = function(zn)
      if zn.name then return zn.name end
      local word = (zn.kind == "fclear" and "Clearing") or (zn.kind == "fyard" and "Wood yard") or "Forest"
      return word .. " " .. tostring(zn.no or "?")
    end,
    UsedBy = function(b, sk, fid)
      local fo = b.forester
      if not (type(fo) == "table" and fo.s == sk) then return nil end
      if fo.f == fid then return "f" end
      if fo.c == fid then return "c" end
      return nil
    end,
  },
  Forestry = { RangeCheck = function() if W.RANGE.bad then return false, W.RANGE.worst, W.RANGE.bad end return true end },
  WaterLists = {
    Known = function() return true end,
    Lists = function(s)
      local out = {}
      for lid, e in pairs(s.wlists or {}) do out[#out + 1] = { lid = lid, no = e.no, name = e.name, d = e.d } end
      table.sort(out, function(a, b) return (a.no or 999) < (b.no or 999) end)
      return out
    end,
    Name = function(e) return e.name or ("Water list " .. tostring(e.no or "?")) end,
  },
}
BanditBrain = { Get = function(z) return z and z.brain end }

-- ---- the drag tools and windows ----
local function cancelF() W.log("ForestCursor.Cancel"); W.tool = nil end
local function cancelZ() W.log("ZoneCursor.Cancel"); W.tool = nil end
BanditsNPCForestCursor = { Begin = function(pl, z, kind, opts)
  W.begins[#W.begins + 1] = { tool = "forest", pl = pl, z = z, kind = kind, opts = opts }
  W.tool = W.begins[#W.begins]
end }
BanditsNPCZoneCursor = { Begin = function(pl, s, kind, onDone, opts)
  W.begins[#W.begins + 1] = { tool = "zone", pl = pl, site = s, kind = kind, onDone = onDone, opts = opts }
  W.tool = W.begins[#W.begins]
end }
BanditsNPCFarmCropWindow = { Open = function(sk, fid) W.opened[#W.opened + 1] = "crop " .. sk .. " " .. tostring(fid) end }
BanditsNPCWaterWindow = { OpenFor = function(z) W.opened[#W.opened + 1] = "water " .. z.brain.fullname end }
BanditsNPCBoilWindow = { OpenFor = function(z) W.opened[#W.opened + 1] = "boil " .. z.brain.fullname end }
BanditsNPCBeaconWindow = { OpenForSite = function(sk, tab) W.opened[#W.opened + 1] = "beacon " .. sk .. " " .. tab; return {} end }

-- Finish on the open forest tool: its kind's commit (the cursor maps clear -> fclear, yard -> fyard), then it closes
function W.finishForest(x1, y1, x2, y2)
  local t = W.tool
  if not (t and t.tool == "forest") then return nil end
  local ok, r1, r2 = pcall(I.CommitForestZone, t.z, x1, y1, x2, y2, 0, false, { kind = FKIND[t.kind] or "forest", sk = t.opts and t.opts.sk })
  if not ok then error(r1, 0) end
  BanditsNPCForestCursor.Cancel()
  return r1, r2
end
-- Finish on the open area tool: the area is saved, the tool closes (Cancel), then its onDone
function W.finishZone(x1, y1, x2, y2)
  local t = W.tool
  if not (t and t.tool == "zone") then return nil end
  local zn = (t.kind == "mow") and ofKind(t.site, "mow")[1] or nil
  if zn then
    zn.parts[#zn.parts + 1] = {x1 = x1, y1 = y1, x2 = x2, y2 = y2}
  else
    zn = W.zone(t.site, t.kind, x1, y1, x2, y2)
  end
  BanditsNPCZoneCursor.Cancel()
  if t.onDone then t.onDone(t.site, t.kind) end
  return zn
end
-- Esc on the open tool: Cancel only
function W.escape()
  local t = W.tool
  if not t then return end
  if t.tool == "forest" then BanditsNPCForestCursor.Cancel() else BanditsNPCZoneCursor.Cancel() end
end
-- the open "call them off their work?" question answered yes
function W.answerYes()
  local q = table.remove(W.asks, 1)
  if q then q.yes() end
  return q ~= nil
end

function W.reset()
  W.sites, W.crew, W.calls, W.opened, W.begins, W.asks = {}, {}, {}, {}, {}, {}
  W.RANGE, W.COMMIT, W.MIDJOB, W.SCHED = {}, {}, {}, {}
  W.tool, W.nextFid = nil, 0
  I.CommitForestZone = W.commitOrig
  BanditsNPCForestCursor.Cancel = cancelF
  BanditsNPCZoneCursor.Cancel = cancelZ
end
W.reset()

return W
