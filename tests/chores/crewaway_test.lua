-- Mock test for 72_CrewAwayWatch.lua (30 Nov 2026): the read-only "who is away and why" console watch for NPC Crew.
-- Mocks follow NPC Crew 3.14.x: BanditZombie.CacheLightB[id] = {brain=..., x, y}; BanditZombie.Cache[id] = zombie;
-- BanditsNPC.Skills.HiddenB (downed members, same shape as CacheLightB); BanditsNPC.IsMine(brain); brain.recruited,
-- brain.npcUid, brain.fullname; roster = ModData "TrueCompanionsRoster"[uid] = { brain, post = {x,y,z}, bsDownAt };
-- BanditUtils.GetZombieID(z) for the identity check; EmpireBases.activeBase(player) for "in the base".
-- Run: NODE_PATH=$HOME/node_modules node tests/chores/runner.js EmpireQoL/42/media/lua/client/72_CrewAwayWatch.lua \
--          tests/chores/crewaway_test.lua
local handlers = {}
Events = setmetatable({}, {__index = function(t, name)
  local e = {Add = function(f) handlers[name] = handlers[name] or {}; table.insert(handlers[name], f) end,
    Remove = function(f) local h = handlers[name] or {}; for i = #h, 1, -1 do if h[i] == f then table.remove(h, i) end end end}
  rawset(t, name, e); return e end})
local function fire(name, ...) local h = {}; for i, f in ipairs(handlers[name] or {}) do h[i] = f end; for _, f in ipairs(h) do f(...) end end
local function nh(name) return #(handlers[name] or {}) end
local lines = {}
local realprint = print
function print(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end; lines[#lines + 1] = table.concat(t, " ") end
local function saidN(pat) local k = 0; for _, l in ipairs(lines) do if l:find(pat, 1, true) then k = k + 1 end end return k end
local function last() return lines[#lines] end
local n, fails = 0, 0
local function expect(name, c, info) n = n + 1; if c then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name .. (info and ("  -- " .. info) or "")) end end

local mp, hours, inBase = false, 100, true
local loadedSquares = {}
local roster = {}
function isClient() return mp end
function getGameTime() return { getWorldAgeHours = function() return hours end } end
local player = { getX = function() return 6100.4 end, getY = function() return 5256.2 end, getZ = function() return 0 end }
function getSpecificPlayer(i) return player end
function getCell() return { getGridSquare = function(_, x, y, z) return loadedSquares[x .. "," .. y .. "," .. z] and {} or nil end } end
ModData = { exists = function(k) return k == "TrueCompanionsRoster" end, get = function(k) if k == "TrueCompanionsRoster" then return roster end return nil end }
EmpireBases = { activeBase = function(p) return inBase and { name = "Main" } or nil end }

local function zed(id, dead) return { id = id, isDead = function() return dead or false end } end
local function brain(uid, name, mine) return { npcUid = uid, fullname = name, recruited = true, mine = mine ~= false, downed = false } end
local function setupMods()
  BanditsNPC = { IsMine = function(b) return b.mine end, Skills = { HiddenB = {} } }
  BanditUtils = { GetZombieID = function(z) return z.id end }
  BanditZombie = { CacheLightB = {}, Cache = {} }
end
local function live(b, id, z) BanditZombie.CacheLightB[id] = { brain = b, x = 1, y = 1 }; BanditZombie.Cache[id] = z or zed(id) end
local function load_()
  handlers = {}; lines = {}; EmpireCrewAwayWatch = nil
  assert(load(SRC, "crewaway"))()
end
local function check() fire("EveryTenMinutes") end

-- 1. member present: no line
setupMods(); roster = {}; mp = false; hours = 100; inBase = true; loadedSquares = {}
local lucy = brain("npc_1", "Lucy Price")
roster.npc_1 = { brain = lucy, post = { x = 6120, y = 5230, z = 0 } }
live(lucy, 11)
load_()
expect("hooks EveryTenMinutes and a start countdown", nh("EveryTenMinutes") == 1 and nh("OnTick") == 1)
check()
expect("member present: no line", #lines == 0, last())

-- 2. goes away (post square loaded, in base)
BanditZombie.CacheLightB[11] = nil; BanditZombie.Cache[11] = nil
loadedSquares["6120,5230,0"] = true; hours = 101
check()
expect("goes away: one line", saidN("[EmpireCrewAway]") == 1, last())
expect("line names her, post, distance, you, loaded, in base, 25 rule",
  last():find("Lucy Price is away: post 6120,5230,0 is 33 tiles from you (6100,5256,0), post square loaded=true, you are in the base; NPC Crew only rebuilds within 25 tiles", 1, true) ~= nil, last())

-- 3. still away: no new line
hours = 101.2; check()
expect("still away next check: no new line", saidN("[EmpireCrewAway]") == 1)

-- 4. third check away at a loaded post in base: extra line, once
hours = 101.4; check()
expect("3 checks at a loaded post in base: extra line", saidN("still missing at a loaded post") == 1 and saidN("[EmpireCrewAway]") == 2, last())
hours = 101.6; check(); hours = 101.8; check()
expect("extra line is said once", saidN("still missing at a loaded post") == 1)

-- 5. comes back
live(lucy, 11); hours = 101 + 2 + 10 / 60
check()
expect("comes back: one line with the time away", saidN("is back") == 1 and last():find("Lucy Price is back (was away 2 h 10 min in game)", 1, true) ~= nil, last())
check()
expect("back stays quiet", saidN("[EmpireCrewAway]") == 3)

-- 6. downed member in HiddenB is not away
setupMods(); roster = {}; lines = {}; load_()
local dn = brain("npc_2", "Ann Down"); dn.downed = true
roster.npc_2 = { brain = dn, post = { x = 1, y = 1, z = 0 } }
BanditsNPC.Skills.HiddenB[22] = { brain = dn }; BanditZombie.Cache[22] = zed(22)
check()
expect("downed member in HiddenB is not away", #lines == 0, last())

-- 7. recycled Cache id fails the identity check -> away
setupMods(); roster = {}; lines = {}; load_()
local bo = brain("npc_3", "Bo Reused")
roster.npc_3 = { brain = bo, post = { x = 6130, y = 5300, z = 0 } }
BanditZombie.CacheLightB[33] = { brain = bo }; BanditZombie.Cache[33] = zed(99)   -- id 33 now points at somebody else
inBase = false; loadedSquares = {}
check()
expect("recycled Cache id: away", saidN("Bo Reused is away") == 1 and last():find("loaded=false, you are outside the base", 1, true) ~= nil, last())

-- 8. someone else's companion is ignored
setupMods(); roster = {}; lines = {}; load_()
roster.npc_4 = { brain = brain("npc_4", "Not Mine", false) }
check()
expect("someone else's companion is ignored", #lines == 0, last())

-- 9. no NPC Crew loaded: quiet, no error
lines = {}; load_(); BanditsNPC = nil; BanditZombie = nil
local ok = pcall(check)
expect("no NPC Crew: quiet, no error", ok and #lines == 0)

-- 10. client: nothing
setupMods(); roster = {}; lines = {}; load_()
roster.npc_5 = { brain = brain("npc_5", "Mp Girl"), post = { x = 1, y = 1, z = 0 } }
mp = true; check(); mp = false
expect("isClient() true: nothing", #lines == 0)

-- 11. a throwing cache: no error, no line, no state change
setupMods(); roster = {}; lines = {}; load_()
roster.npc_6 = { brain = brain("npc_6", "Err Girl"), post = { x = 1, y = 1, z = 0 } }
BanditZombie.CacheLightB = setmetatable({}, { __pairs = function() error("boom") end, __index = function() error("boom") end })
BanditZombie.Cache = setmetatable({}, { __index = function() error("boom") end })
ok = pcall(check)
expect("throwing cache: no error, no line", ok and #lines == 0)

-- 12. start countdown fires one check and removes itself
setupMods(); roster = {}; lines = {}; load_()
roster.npc_7 = { brain = brain("npc_7", "Late Girl"), post = { x = 6120, y = 5230, z = 0 } }
for _ = 1, 599 do fire("OnTick") end
expect("nothing before 10 s", #lines == 0 and nh("OnTick") == 1)
fire("OnTick")
expect("after 10 s: one check, tick handler removed", saidN("Late Girl is away") == 1 and nh("OnTick") == 0)

realprint(n .. " checks, " .. fails .. " failed")
if fails > 0 then error("crewaway: " .. fails .. " failed") end
