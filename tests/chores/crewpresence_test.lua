-- Mock test for 82_CrewPresence.lua (SRC) (1 Dec 2026): crew posted in the base come back while King is in the base,
-- "Bring here" doesn't cost a worker their job, new recruits get a job, and the window row for Follow / Stay.
-- 2 Dec 2026: posts on a bed (King's console: six members posted on upstairs beds never came back), the plain reason for a
-- refusal, one try a minute after five, the card's Bring here, Bring here on a sleeper.
-- SRC2 = 76_CrewEconomy.lua (only its hook lines are checked here).
-- Mocks follow NPC Crew 3.14.93.1: roster = ModData "TrueCompanionsRoster"[uid] = { brain, post, ... };
-- Persistence.LoadedOf(set) -> { uid = { zombie } }, BeginRestore(uid, entry) -> true | false, why (as the real one: a
-- post square that is not safe is a bare false, Persistence:5668-5677), Unstuck(uid, opts) (a body in the world: set to
-- follow you and moved, :10282; no body: rebuilt next to you, program kept), pending / awaiting, IsRidingOrParking,
-- TakenAtSave, InWarmup; Nav.IsSafeSquare (BanditsNPCNav.lua:68: isFree(false) and a floor); Interact.SetOrder /
-- ApplyOrder (falls back to SetOrder through the table, as :2555 does) / SendHome(z, site, say) -> ok, why;
-- Production.SetAuto(z, on) -> ok, msg; BanditsNPC.AtBase(z) -> site, ok; Base.SiteFor; ResolvedProgram (transient
-- programs resolve to jobBack / prevProgram); Schedule.BlockForHour / ApplyBlock (the sleep block: NPCRoutine to bed).
-- Squares as the game's IsoGridSquare: isFree(false) is false on a bed or furniture (solidtrans) and on open air,
-- isFree(true) also when someone stands there, canReachTo only to a neighbour on the same level with no wall between.
-- Run: NODE_PATH=$HOME/node_modules node tests/chores/runner.js EmpireQoL/42/media/lua/client/82_CrewPresence.lua \
--          tests/chores/crewpresence_test.lua EmpireQoL/42/media/lua/client/76_CrewEconomy.lua
-- The whole suite is one function, so the mutations at the end can run it again on a broken copy of the source.
local realPrint = print
local SRCP, SRC76 = SRC, SRC2

local function suite(src, expect)
  local ms, hours, hod, mp, warm, inBase
  local handlers, lines, calls, md, roster, world, squares, walls, answer, bare, riding, cool
  local player = { getX = function() return 6088.5 end, getY = function() return 5227.5 end, getZ = function() return 0 end }
  local RECT = { x1 = 6040, x2 = 6130, y1 = 5200, y2 = 5275 }
  local SITE = { x = 6085, y = 5230, z = 0 }
  local TR = { NPCRoutine = true, NPCDowned = true, NPCAnimPlay = true }

  local function log(s) calls[#calls + 1] = s end
  local function count(pat) local k = 0; for _, c in ipairs(calls) do if c:find(pat, 1, true) then k = k + 1 end end return k end
  local function said(pat) local k = 0; for _, l in ipairs(lines) do if l:find(pat, 1, true) then k = k + 1 end end return k end
  local function lastLine() return lines[#lines] or "" end
  local function copy(t) local c = {}; for k, v in pairs(t) do c[k] = (type(v) == "table") and copy(v) or v end return c end
  local function fire(name, ...) for _, f in ipairs(handlers[name] or {}) do f(...) end end

  -- a body in the world at x, y, z
  local function mkBody(uid, b, x, y, z)
    local nb = copy(b)
    local zb = { brain = nb, atBase = true, x = x, y = y, z = z }
    world[uid] = zb
    return zb
  end

  -- a square as the game has it: squares[key] = true (floor), "bed", "furn" (solidtrans furniture) or "air" (no floor)
  local function sqAt(x, y, z)
    local kind = squares[x .. "," .. y .. "," .. z]
    if not kind then return nil end
    local s = {}
    function s.getX() return x end
    function s.getY() return y end
    function s.getZ() return z end
    function s.getFloor() if kind == "air" then return nil end return {} end
    function s.isFree(_, moving)
      if kind ~= true then return false end
      if moving then
        for _, zb in pairs(world) do if zb.x == x and zb.y == y and zb.z == z then return false end end
        if math.floor(player.getX()) == x and math.floor(player.getY()) == y and player.getZ() == z then return false end
      end
      return true
    end
    function s.canReachTo(_, o)
      local ox, oy, oz = o:getX(), o:getY(), o:getZ()
      if oz ~= z or math.abs(ox - x) + math.abs(oy - y) ~= 1 then return false end
      if kind ~= true then return false end       -- real furniture (notably a bed) is not a valid path origin
      return not (walls[x .. "," .. y .. "|" .. ox .. "," .. oy .. "," .. z] or walls[ox .. "," .. oy .. "|" .. x .. "," .. y .. "," .. z])
    end
    function s.isBlockedTo(_, o)
      local ox, oy, oz = o:getX(), o:getY(), o:getZ()
      if oz ~= z or math.abs(ox - x) + math.abs(oy - y) ~= 1 then return true end
      return (walls[x .. "," .. y .. "|" .. ox .. "," .. oy .. "," .. z]
        or walls[ox .. "," .. oy .. "|" .. x .. "," .. y .. "," .. z]) and true or false
    end
    return s
  end

  local function fresh(keepSave)
    ms = (keepSave and ms) or 1000000          -- the real clock is wall time: it carries on over a reload
    hours, hod, mp, warm, inBase = 100, 12, false, false, true
    handlers, lines, calls, world, answer, bare, riding, cool = {}, {}, {}, {}, {}, {}, {}, {}
    if not keepSave then md = {}; roster = {}; md.TrueCompanionsRoster = roster; squares = {}; walls = {} end
    print = function(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end; lines[#lines + 1] = table.concat(t, " ") end
    function getTimestampMs() return ms end
    function getGameTime() return { getWorldAgeHours = function() return hours end, getHour = function() return hod end } end
    function isClient() return mp end
    function isServer() return false end
    function getSpecificPlayer() return player end
    function getCell() return { getGridSquare = function(_, x, y, z) return sqAt(x, y, z) end } end
    ModData = { exists = function(k) return md[k] ~= nil end, get = function(k) return md[k] end,
                getOrCreate = function(k) md[k] = md[k] or {}; return md[k] end }
    EmpireBases = { activeBase = function() return inBase and copy(RECT) or nil end }
    BanditBrain = { Get = function(z) return z and z.brain end }
    Events = setmetatable({}, { __index = function(t, name)
      local e = { Add = function(f) handlers[name] = handlers[name] or {}; table.insert(handlers[name], f) end }
      rawset(t, name, e); return e end })
    local P = { pending = {}, awaiting = {} }
    function P.LoadedOf(set)
      log("LoadedOf")
      local out = {}
      for uid in pairs(set) do if world[uid] then out[uid] = { world[uid] } end end
      return out
    end
    function P.BeginRestore(uid, entry)
      log("BeginRestore " .. uid)
      if answer[uid] then return false, answer[uid] end
      if P.pending[uid] then return false end
      local p = entry.post
      local sq = getCell():getGridSquare(p.x, p.y, p.z or 0)
      -- the real one asks vanilla AdjacentFreeTileFinder for one tile beside it first; on King's 2 Dec console that
      -- found nothing safe for any of the six bed posts, so here: a bare false
      if not BanditsNPC.Nav.IsSafeSquare(sq) then return false end
      if bare[uid] then return false end                   -- createZombie failed, or id 0 / an id taken (:5690-5754)
      mkBody(uid, entry.brain, sq:getX(), sq:getY(), sq:getZ())
      return true
    end
    function P.IsRidingOrParking(uid) return riding[uid] == true end
    function P.TakenAtSave(entry) return entry.bsTaken ~= nil end
    function P.InWarmup() return warm end
    function P.Unstuck(uid, opts)
      log("Unstuck " .. uid)
      if cool[uid] then return false, "cooldown", 30 end
      local z = world[uid]
      if z then
        z.brain.tasks = {}
        z.brain.program = { name = "NPCCompanion", stage = "Prepare" }
        z.brain.routineTask, z.brain.sleeping = false, false
        return true, "moved"
      end
      local e = roster[uid]
      e.brain.jobBack = nil
      e.post = { x = 6088, y = 5228, z = 0 }
      mkBody(uid, e.brain, 6088, 5228, 0)
      return true, "respawned"
    end
    local I = {}
    function I.SetOrder(z, prog) log(z.brain.fullname .. ":SetOrder " .. prog); z.brain.program = { name = prog, stage = "Prepare" } end
    function I.ApplyOrder(z, prog)
      log(z.brain.fullname .. ":ApplyOrder " .. prog)
      if prog == "NPCFish" and not z.brain.fishSite then return end
      BanditsNPC.Interact.SetOrder(z, prog)
    end
    function I.SendHome(z, site, sayIt)
      log(z.brain.fullname .. ":SendHome say=" .. tostring(sayIt))
      if z.brain.downed then return false, "down" end
      if not site then return false, "nobase" end
      z.brain.program = { name = "NPCRelax", stage = "Prepare" }
      return true
    end
    BanditsNPC = {
      IsMine = function(b) return b.mine ~= false end,
      ResolvedProgram = function(b)
        local n = b.program and b.program.name
        if n and TR[n] then return (b.jobBack and b.jobBack.name) or (b.prevProgram and b.prevProgram.name) or n end
        return n
      end,
      AtBase = function(z) return SITE, z.atBase == true end,
      Base = { SiteFor = function(z) return SITE end },
      Persistence = P, Interact = I,
      Nav = { IsSafeSquare = function(sq) if sq == nil then return false end return sq:isFree(false) and sq:getFloor() ~= nil end },
      Schedule = {
        BlockForHour = function(h) if h >= 6 and h < 14 then return 1 elseif h >= 14 and h < 22 then return 2 end return 3 end,
        ApplyBlock = function(z, idx)
          log(z.brain.fullname .. ":ApplyBlock " .. idx)
          local blk = z.brain.schedule.blocks[idx]
          if blk.type == "sleep" then
            z.brain.prevProgram, z.brain.routineTask = { name = "NPCStay" }, { spotKey = "bed", mode = "shift" }
            z.brain.program = { name = "NPCRoutine", stage = "Prepare" }
          end
        end,
      },
      Production = { SetAuto = function(z, on)
        log(z.brain.fullname .. ":SetAuto")
        if not z.brain.workstation then return false, "Pick their workstation first" end
        z.brain.program = { name = "NPCWork" }
        return true, "On it"
      end },
    }
    EmpireCrewJobs = { run = function(pl, auto)
      log("jobs.run " .. tostring(auto))
      local out = { given = {}, idle = {} }
      for uid, z in pairs(world) do
        if z.brain.program.name == "NPCRelax" then
          z.brain.program = { name = "NPCHaul" }
          out.given[#out.given + 1] = { uid = uid, name = z.brain.fullname, word = "sorter" }
        end
      end
      return out
    end }
    -- 76's card for a member out of range (the real one also sets the distance, the last status and the queue)
    EmpireCrewEconomy = { awayRow = function(row, uid)
      row.where, row.status = "Out of range, 40 tiles east of you", "out of range"
    end }
    EmpireCrewPresence = nil
    assert(load(src, "crewpresence"))()
    fire("OnGameStart")
  end

  -- a roster member: o = { prog, post = {x,y,z}, live, downed, rh, mine, ... }
  local nextId = 100
  local function member(name, o)
    o = o or {}
    nextId = nextId + 1
    local uid = "u-" .. name:gsub(" ", "")
    local b = { fullname = name, npcUid = uid, recruited = true, id = nextId, program = { name = o.prog or "NPCHaul" },
                downed = o.downed, mine = o.mine, tcRecruitHour = o.rh or 50, workstation = o.workstation,
                stayPos = o.stayPos, fishSite = o.fishSite, prevProgram = o.prev and { name = o.prev } or nil,
                schedule = o.schedule }
    local e = { brain = b, post = o.post or { x = 6116, y = 5250, z = 0 }, bsTaken = o.bsTaken, dismissed = o.dismissed }
    roster[uid] = e
    local key = e.post.x .. "," .. e.post.y .. "," .. e.post.z
    if o.loaded ~= false and squares[key] == nil then squares[key] = true end
    if o.live then mkBody(uid, b, e.post.x, e.post.y, e.post.z) end
    return uid, e
  end
  local function pass(n) for _ = 1, (n or 1) do ms = ms + 5000; fire("EveryOneMinute") end end
  local function floorRect(x1, y1, x2, y2, z) for x = x1, x2 do for y = y1, y2 do squares[x .. "," .. y .. "," .. z] = true end end end
  local function wallX(x, y1, y2, z) for y = y1, y2 do walls[(x - 1) .. "," .. y .. "|" .. x .. "," .. y .. "," .. z] = true end end
  local function postOf(uid) local p = roster[uid].post; return p.x .. "," .. p.y .. "," .. p.z end
  local function at(uid) local zb = world[uid]; return zb and (zb.x .. "," .. zb.y .. "," .. zb.z) or "none" end
  local function noShe(s) s = " " .. s:lower() .. " "; return not (s:find("[^%a]she[^%a]") or s:find("[^%a]her[^%a]")) end
  local function plainLines() for _, l in ipairs(lines) do if not noShe(l) then return false, l end end return true end
  local M
  local function store() return md.EmpireCrewPresence end

  -- King's upstairs (level 1) as the 2 Dec console has it: two beds side by side against the west wall of a room, a
  -- dresser beside the first, a hallway behind the wall; a second room with one bed. Each bed is two tiles.
  local function upstairs()
    floorRect(6116, 5245, 6120, 5253, 1)              -- room A
    floorRect(6115, 5245, 6115, 5253, 1)              -- the hallway behind its west wall
    wallX(6116, 5245, 5253, 1)
    squares["6116,5248,1"], squares["6116,5249,1"] = "bed", "bed"
    squares["6116,5250,1"], squares["6116,5251,1"] = "bed", "bed"
    squares["6117,5248,1"] = "furn"                   -- a dresser
    floorRect(6080, 5256, 6086, 5262, 1)              -- room B
    squares["6083,5260,1"], squares["6083,5261,1"] = "bed", "bed"
    floorRect(6117, 5253, 6121, 5257, 0)              -- downstairs, by the door
  end

  -- ===== A. install =====
  fresh()
  M = EmpireCrewPresence
  expect("A wraps Unstuck, SetOrder and 76's awayRow", BanditsNPC.Persistence.Unstuck == M._unstuck
    and BanditsNPC.Interact.SetOrder == M._setOrder and EmpireCrewEconomy.awayRow == M._awayRow)
  local u1, a1 = M._unstuck, M._awayRow
  M.install()
  expect("A install twice keeps one wrapper", BanditsNPC.Persistence.Unstuck == u1 and EmpireCrewEconomy.awayRow == a1)

  -- ===== B. start delay and the timer =====
  fresh()
  member("Charles Mitchell")
  ms = ms + 20000; fire("EveryOneMinute")
  expect("B nothing in the first 30 s", count("LoadedOf") == 0)
  ms = ms + 15000
  for _ = 1, 10 do fire("EveryOneMinute") end
  expect("B many minutes within 5 s: one pass", count("LoadedOf") == 1, tostring(count("LoadedOf")))

  -- ===== C. a far post inside the base is rebuilt =====
  fresh()
  local uC, eC = member("Charles Mitchell")
  local oldId = eC.brain.id
  pass(5)          -- passes at +5..+25 s: the start delay
  pass(1)          -- +30 s, the first pass that counts: seen 1
  expect("C first miss: no rebuild yet", count("BeginRestore") == 0)
  pass(5)          -- 25 s missing
  expect("C missing 25 s: no rebuild yet", count("BeginRestore") == 0)
  pass(1)          -- 30 s
  expect("C missing 30 s: rebuilt once", count("BeginRestore u-CharlesMitchell") == 1, tostring(count("BeginRestore")))
  expect("C old id parked first, as the sweep does", type(eC.parkedIds) == "table" and eC.parkedIds[1] == oldId)
  expect("C one line: name, post, distance, why",
    said("[EmpireCrewPresence] Charles Mitchell: rebuilt at their post 6116,5250,0 (36 tiles from you, inside the base, post loaded, missing 30 s); NPC Crew rebuilds only within 25 tiles") == 1, lastLine())
  expect("C a post on open floor is not moved", said("moved to") == 0 and postOf(uC) == "6116,5250,0")
  pass(10)
  expect("C back in the world: no more rebuilds", count("BeginRestore") == 1)

  -- ===== D. left alone =====
  local cases = {
    { "post outside the base", { post = { x = 6200, y = 5250, z = 0 } } },
    { "post square not loaded", { loaded = false } },
    { "a follower", { prog = "NPCCompanion" } },
    { "on a loot run", { prog = "NPCLoot" } },
    { "downed", { downed = true } },
    { "dismissed", { dismissed = true } },
    { "someone else's", { mine = false } },
  }
  for _, c in ipairs(cases) do
    fresh()
    member("Ann Case", c[2])
    pass(30)
    expect("D left alone: " .. c[1], count("BeginRestore") == 0)
  end
  fresh(); member("Ann Case"); inBase = false; pass(30)
  expect("D left alone: King outside the base", count("BeginRestore") == 0)
  fresh(); member("Ann Case"); riding["u-AnnCase"] = true; pass(30)
  expect("D left alone: riding or parking", count("BeginRestore") == 0)
  fresh(); member("Ann Case"); BanditsNPC.Persistence.pending["u-AnnCase"] = 1; pass(30)
  expect("D left alone: NPC Crew already building them", count("BeginRestore") == 0)
  fresh(); member("Ann Case"); warm = true; pass(30)
  expect("D left alone: NPC Crew's warmup", count("BeginRestore") == 0)
  fresh(); member("Ann Case"); mp = true; pass(30)
  expect("D left alone: multiplayer", count("BeginRestore") == 0 and count("LoadedOf") == 0)
  fresh(); member("Ann Case"); BanditsNPC.Persistence.LoadedOf = nil; pass(30)
  expect("D no NPC Crew doors: quiet", count("BeginRestore") == 0 and #lines == 0)
  -- NPC Crew's own sweep has them first: within its 25 tiles (it builds after 8 s), or taken at save (any distance)
  for _, c in ipairs({ { "near post", { post = { x = 6085, y = 5224, z = 0 } } }, { "taken at save", { bsTaken = { w = 1 } } } }) do
    fresh()
    member("Ann Case", c[2])
    pass(23)                -- missing 85 s (counted from the first pass at +30 s)
    expect("D " .. c[1] .. ": NPC Crew's sweep first, no try of ours in 85 s", count("BeginRestore") == 0)
    pass(1)                 -- 90 s: the sweep has not brought them, so it is failing
    expect("D " .. c[1] .. ": our try after 90 s missing", count("BeginRestore") == 1
      and said("Ann Case: rebuilt at their post") == 1 and lastLine():find("NPC Crew's own sweep had not brought them back in 90 s", 1, true) ~= nil, lastLine())
  end

  -- ===== E. bounded: two a pass =====
  fresh()
  for i = 1, 5 do member("Crew " .. i, { post = { x = 6110 + i, y = 5255, z = 0 } }) end
  pass(12)
  expect("E first due pass: two rebuilds", count("BeginRestore") == 2, tostring(count("BeginRestore")))
  pass(1)
  expect("E next pass: two more", count("BeginRestore") == 4)
  pass(1)
  expect("E then the last", count("BeginRestore") == 5)

  -- ===== F. refused: the reason in plain words, five quick tries, then one a minute =====
  fresh()
  member("Noah Nelson", { post = { x = 6080, y = 5260, z = 0 } })
  answer["u-NoahNelson"] = "neutralhere"
  pass(12)
  expect("F refused: NPC Crew's answer in plain words", said("Noah Nelson: not rebuilt at their post 6080,5260,0 (34 tiles from you") == 1
    and lastLine():find(": a copy of them that left your crew stands there (NPC Crew's answer: neutralhere; try 1)", 1, true) ~= nil, lastLine())
  pass(4)
  expect("F five quick tries, one a pass", count("BeginRestore") == 5, tostring(count("BeginRestore")))
  expect("F then one line: not back, what happens next, what King can do",
    said("Noah Nelson: not back after 5 tries (a copy of them that left your crew stands there). Trying again every 60 s while you are in the base; Bring here on their card in the crew window builds them next to you") == 1, lastLine())
  pass(11)
  expect("F no try for the next 55 s", count("BeginRestore") == 5)
  pass(1)
  expect("F a try after a minute", count("BeginRestore") == 6)
  pass(48)
  expect("F one a minute after that, never giving up", count("BeginRestore") == 10, tostring(count("BeginRestore")))
  expect("F the same reason is not said again", said("not rebuilt at their") == 5 and said("not back after") == 1, tostring(said("not rebuilt at their")))
  answer["u-NoahNelson"] = "warmup"
  pass(12)
  expect("F a new reason is said once", said("the game is still loading the crew (NPC Crew's answer: warmup; try 11)") == 1, lastLine())
  answer["u-NoahNelson"] = nil
  pass(12)
  expect("F back at last: one line with the tries", world["u-NoahNelson"] ~= nil
    and said("Noah Nelson: rebuilt at their post 6080,5260,0") == 1 and lastLine():find("after 12 tries", 1, true) ~= nil, lastLine())
  fresh()
  member("Una Known", { post = { x = 6080, y = 5260, z = 0 } })
  answer["u-UnaKnown"] = "brandnew"
  pass(12)
  expect("F a reason we don't know: NPC Crew's own word", lastLine():find(": NPC Crew said brandnew (NPC Crew's answer: brandnew; try 1)", 1, true) ~= nil, lastLine())
  fresh()
  member("Bo Body", { post = { x = 6080, y = 5260, z = 0 } })
  bare["u-BoBody"] = true
  pass(12)
  expect("F a bare false on a good tile: NPC Crew could not make the body",
    lastLine():find(": NPC Crew could not make their body (NPC Crew's answer: no, with no reason; try 1)", 1, true) ~= nil, lastLine())

  -- ===== G. the wait restarts when King leaves the base =====
  fresh()
  member("Mia Ramos")
  pass(11)                -- seen for 20 s
  inBase = false; pass(1)
  inBase = true; pass(6)  -- 25 s again
  expect("G left the base: the 30 s start again", count("BeginRestore") == 0)
  pass(1)
  expect("G 30 s after coming back: rebuilt", count("BeginRestore") == 1)

  -- ===== H. Bring here keeps the job =====
  fresh()
  local uH = member("Bo Haul", { live = true })
  pass(7)
  local ok, why = BanditsNPC.Persistence.Unstuck(uH)
  expect("H Bring here still answers like NPC Crew", ok == true and why == "moved")
  expect("H noted with a line", store().brought[uH] ~= nil
    and said("Bo Haul: Bring here set them to follow you; back to sorting once they stand in a crew base") == 1, lastLine())
  pass(3)
  expect("H within 20 s: still following", world[uH].brain.program.name == "NPCCompanion" and count("ApplyOrder") == 0)
  pass(1)
  expect("H after 20 s in the base: back to sorting through ApplyOrder", world[uH].brain.program.name == "NPCHaul"
    and count("Bo Haul:ApplyOrder NPCHaul") == 1)
  expect("H one line for the restore", said("Bo Haul: back to sorting after Bring here") == 1, lastLine())
  expect("H our own order is not taken as King's", store().done[uH] == nil and store().brought[uH] == nil)

  -- ===== I. Follow by hand after Bring here: stays a follower =====
  fresh()
  local uI = member("Ivy Hand", { live = true })
  pass(7)
  BanditsNPC.Persistence.Unstuck(uI)
  BanditsNPC.Interact.SetOrder(world[uI], "NPCCompanion")      -- the roster card's Follow
  pass(10)
  expect("I Follow by hand: note gone, still following", store().brought[uI] == nil
    and world[uI].brain.program.name == "NPCCompanion" and count("ApplyOrder") == 0)
  expect("I says why", said("Ivy Hand: given following you by hand, so not put back to sorting") == 1, lastLine())

  -- ===== J. the other jobs come back through their own doors =====
  fresh()
  local uF = member("Finn Follow", { live = true, prog = "NPCCompanion" })
  local uW = member("Wes Bench", { live = true, prog = "NPCWork", workstation = { x = 1 } })
  local uR = member("Rae Relax", { live = true, prog = "NPCRelax" })
  local uS = member("Sam Stay", { live = true, prog = "NPCStay", stayPos = { x = 6090, y = 5230, z = 0 } })
  local uN = member("Nat Nostay", { live = true, prog = "NPCStay" })
  local uX = member("Xan Fish", { live = true, prog = "NPCFish" })
  pass(7)
  for _, u in ipairs({ uF, uW, uR, uS, uN, uX }) do BanditsNPC.Persistence.Unstuck(u) end
  expect("J a follower brought is not noted", store().brought[uF] == nil)
  pass(5)
  expect("J bench worker: Production.SetAuto", world[uW].brain.program.name == "NPCWork" and count("Wes Bench:SetAuto") == 1)
  expect("J relaxing: Send home, silent", world[uR].brain.program.name == "NPCRelax" and count("Rae Relax:SendHome say=false") == 1)
  expect("J staying: SetOrder Stay, no tile cursor", world[uS].brain.program.name == "NPCStay"
    and count("Sam Stay:SetOrder NPCStay") == 1 and count("Sam Stay:ApplyOrder") == 0)
  expect("J staying with no spot saved: keeps following, says why", world[uN].brain.program.name == "NPCCompanion"
    and said("Nat Nostay: not put back to staying put after Bring here (no stay spot saved)") == 1)
  expect("J a door that refuses: keeps following, says why", world[uX].brain.program.name == "NPCCompanion"
    and said("Xan Fish: not put back to fishing after Bring here (NPC Crew left them on following you)") == 1)

  -- ===== K. not in a crew base yet: waits =====
  fresh()
  local uK = member("Kai Away", { live = true })
  pass(7)
  BanditsNPC.Persistence.Unstuck(uK)
  world[uK].atBase = false
  pass(10)
  expect("K out of the base: still following", world[uK].brain.program.name == "NPCCompanion" and store().brought[uK] ~= nil)
  world[uK].atBase = true
  pass(1)
  expect("K back in a crew base: back to work", world[uK].brain.program.name == "NPCHaul")

  -- ===== L. another order (not SetOrder), a rebuild by Bring here =====
  fresh()
  local uL = member("Lee Other", { live = true })
  local uQ = member("Quinn Gone", { loaded = false, post = { x = 6120, y = 5262, z = 0 } })
  pass(7)
  BanditsNPC.Persistence.Unstuck(uL)
  world[uL].brain.program = { name = "NPCFarm" }                -- e.g. the farm window
  pass(5)
  expect("L another order: note dropped, left on it", store().brought[uL] == nil and world[uL].brain.program.name == "NPCFarm"
    and said("Lee Other: now farming by another order, so not put back to sorting") == 1)
  BanditsNPC.Persistence.Unstuck(uQ)
  expect("L Bring here rebuilt them (program kept): nothing noted", store().brought[uQ] == nil
    and world[uQ].brain.program.name == "NPCHaul")

  -- ===== M. save and reload keep the note =====
  fresh()
  local uM = member("Max Saved", { live = true })
  pass(7)
  BanditsNPC.Persistence.Unstuck(uM)
  local z = world[uM]
  fresh(true)
  world[uM] = z
  pass(7)
  expect("M after a reload: back to sorting", world[uM].brain.program.name == "NPCHaul")

  -- ===== N. new recruits =====
  fresh()
  member("Old Timer", { live = true, prog = "NPCCompanion", rh = 50 })
  pass(7)                                   -- first pass: the start hour (100)
  hours = 101
  local uNw = member("Nina New", { live = true, prog = "NPCCompanion", rh = 101 })
  pass(1)
  hours = 101.4; pass(1)
  expect("N new recruit, 24 min in the base: not yet", world[uNw].brain.program.name == "NPCCompanion")
  hours = 101.5; pass(1)
  expect("N after 30 min in the base: sent to relax, silent", world[uNw].brain.program.name == "NPCRelax"
    and count("Nina New:SendHome say=false") == 1)
  expect("N one line", said("Nina New: new recruit, in the base for 30 min with no job: sent to relax at the base") == 1, lastLine())
  hours = 104; pass(3)
  expect("N members from before this file: never sent", world["u-OldTimer"].brain.program.name == "NPCCompanion"
    and count("Old Timer:SendHome") == 0)
  world[uNw].brain.program = { name = "NPCCompanion" }   -- King makes them follow again later
  hours = 106; pass(3)
  expect("N sent once only", count("Nina New:SendHome") == 1)

  fresh()
  pass(7)
  hours = 101
  local uH2 = member("Hal Hand", { live = true, prog = "NPCCompanion", rh = 101 })
  pass(1)
  BanditsNPC.Interact.SetOrder(world[uH2], "NPCCompanion")   -- Follow, by hand
  hours = 103; pass(3)
  expect("N Follow by hand: a recruit stays a follower", world[uH2].brain.program.name == "NPCCompanion"
    and count("Hal Hand:SendHome") == 0)

  fresh()
  pass(7)
  hours = 101
  local uT = member("Tia Trip", { live = true, prog = "NPCCompanion", rh = 101 })
  world[uT].atBase = false
  pass(1); hours = 102; pass(1)
  expect("N out of the base: the half hour doesn't run", world[uT].brain.program.name == "NPCCompanion")
  world[uT].atBase = true
  pass(1); hours = 102.4; pass(1)
  expect("N the half hour counts from arriving", world[uT].brain.program.name == "NPCCompanion")
  world[uT].brain.program = { name = "NPCRoutine" }; world[uT].brain.prevProgram = { name = "NPCCompanion" }
  hours = 102.5; pass(1)
  expect("N asleep or eating: waits, not taken as an order", world[uT].brain.program.name == "NPCRoutine"
    and store().done[uT] == nil)
  world[uT].brain.program = { name = "NPCCompanion" }
  hours = 102.6; pass(1)
  expect("N awake again: sent", world[uT].brain.program.name == "NPCRelax")

  fresh()
  pass(7)
  hours = 101
  local uO = member("Ola Order", { live = true, prog = "NPCCompanion", rh = 101 })
  pass(1)
  world[uO].brain.program = { name = "NPCFarm" }      -- given a field in NPC Crew's farm window
  pass(1)
  world[uO].brain.program = { name = "NPCCompanion" }
  hours = 103; pass(3)
  expect("N given any order once: never sent", count("Ola Order:SendHome") == 0)

  -- ===== O. the window row =====
  fresh()
  M = EmpireCrewPresence
  pass(7)
  local uB = member("Bea Follow", { live = true, prog = "NPCCompanion" })
  local row = { uid = uB, status = "no job (following you)", kind = "idle" }
  M.row(row, world[uB].brain, world[uB], "NPCCompanion", "NPCCompanion")
  expect("O follower: plain words and a button", row.status == "following you, so no job" and type(row.fix) == "table"
    and row.fix.label == "Give a job" and row.kind == "idle")
  local okJ, msgJ = row.fix.run(player, world[uB])
  expect("O Give a job: Send home (silent), then the relaxing-crew pass", okJ == true and msgJ == "Bea Follow -> sorter"
    and count("Bea Follow:SendHome say=false") == 1 and count("jobs.run true") == 1, tostring(msgJ))
  local uS2 = member("Stu Stay", { live = true, prog = "NPCStay" })
  row = { uid = uS2, status = "no job (staying put)", kind = "idle" }
  M.row(row, world[uS2].brain, world[uS2], "NPCStay", "NPCStay")
  expect("O staying: plain words and a button", row.status == "staying put, so no job" and row.fix.label == "Give a job")
  local benchFix = { label = "Find a bench" }
  row = { uid = uS2, status = "needs you: no carpentry bench", kind = "needs", fix = benchFix }
  M.row(row, world[uS2].brain, world[uS2], "NPCStay", "NPCStay")
  expect("O 76's own bench step stays", row.fix == benchFix and row.status == "needs you: no carpentry bench")
  local uD = member("Dee Down", { live = true, prog = "NPCCompanion", downed = true })
  row = { uid = uD, status = "unwell: downed", kind = "unwell" }
  M.row(row, world[uD].brain, world[uD], "NPCCompanion", "NPCCompanion")
  expect("O downed: untouched", row.status == "unwell: downed" and row.fix == nil)
  row = { uid = uB, status = "working: sorting", kind = "working" }
  M.row(row, world[uB].brain, world[uB], "NPCHaul", "NPCHaul")
  expect("O a worker: untouched", row.status == "working: sorting" and row.fix == nil)
  row = { uid = uB, status = "out of range", kind = "away" }
  M.row(row, world[uB].brain, nil, "NPCCompanion", "NPCCompanion")
  expect("O out of range: untouched", row.status == "out of range" and row.fix == nil)
  local uBr = member("Bri Brought", { live = true })
  BanditsNPC.Persistence.Unstuck(uBr)
  row = { uid = uBr, status = "no job (following you)", kind = "idle" }
  M.row(row, world[uBr].brain, world[uBr], "NPCCompanion", "NPCCompanion")
  expect("O after Bring here: says they go back, with Back to work",
    row.status == "following you after Bring here: back to sorting once they stand in the base" and row.fix.label == "Back to work")
  local okB = row.fix.run(player, world[uBr])
  expect("O Back to work now", okB == true and world[uBr].brain.program.name == "NPCHaul")
  hours = 101
  local uNr = member("Nia Recruit", { live = true, prog = "NPCCompanion", rh = 101 })
  row = { uid = uNr, status = "no job (following you)", kind = "idle" }
  M.row(row, world[uNr].brain, world[uNr], "NPCCompanion", "NPCCompanion")
  expect("O a new recruit: says when they get a job", row.status == "new, following you: relaxes at the base after 30 min there, then gets a job"
    and row.fix.label == "Give a job")
  expect("O no she or her in any line", (plainLines()))

  -- ===== P. 76 calls the row and the away card =====
  expect("P 76 workerRows has the one hook line", type(SRC76) == "string"
    and SRC76:find("if isFn(EmpireCrewPresence, \"row\") then pcall(EmpireCrewPresence.row, row, b, z, prog, raw) end", 1, true) ~= nil)
  expect("P 76 calls the away card through its table (so the wrapper is used)", type(SRC76) == "string"
    and SRC76:find("M.awayRow(row, uid, m, d, today, px, py)", 1, true) ~= nil)

  -- ===== Q. King's 2 Dec console: six members posted on upstairs beds come back, each on a free tile of their own =====
  fresh()
  M = EmpireCrewPresence
  upstairs()
  local bedCrew = {
    { "Lincoln Gray", { x = 6116, y = 5248, z = 1 }, "6116,5247,1" },
    { "Mia Ramos", { x = 6116, y = 5248, z = 1 }, "6116,5246,1" },
    { "Luca Bennett", { x = 6116, y = 5248, z = 1 }, "6117,5247,1" },
    { "Charles Mitchell", { x = 6116, y = 5250, z = 1 }, "6117,5250,1" },
    { "Noah Nelson", { x = 6116, y = 5250, z = 1 }, "6118,5250,1" },
    { "Gabriel Jackson", { x = 6083, y = 5260, z = 1 }, "6084,5260,1" },
  }
  for _, c in ipairs(bedCrew) do member(c[1], { post = c[2] }) end
  member("Wyatt Peterson", { post = { x = 6119, y = 5255, z = 0 } })   -- open floor: came back before too
  member("Lucy Price", { post = { x = 6084, y = 5258, z = 1 } })
  local origBR = BanditsNPC.Persistence.BeginRestore
  local refused = 0
  for _, c in ipairs(bedCrew) do
    local e = roster["u-" .. c[1]:gsub(" ", "")]
    local okR = origBR("probe", { brain = { fullname = "probe" }, post = copy(e.post) })
    if okR == false then refused = refused + 1 end
  end
  world["probe"] = nil
  expect("Q the mock refuses a bed post with a bare false, as the game did", refused == 6)
  calls = {}
  pass(6)                                     -- the first pass that counts (+30 s)
  local movedOk, distinct, seenAt = true, true, {}
  for _, c in ipairs(bedCrew) do
    local uid = "u-" .. c[1]:gsub(" ", "")
    if postOf(uid) ~= c[3] then movedOk = false; realPrint("   " .. c[1] .. " at " .. postOf(uid) .. ", wanted " .. c[3]) end
  end
  expect("Q each bed post moved to the nearest free floor, inside the room (never through the wall, never the dresser)", movedOk)
  expect("Q one line per move, with the old and new post", said("Lincoln Gray: post 6116,5248,1 is not free floor (a bed or other furniture); moved to 6116,5247,1, the nearest free floor, so NPC Crew can rebuild them there") == 1
    and said("moved to") == 6, tostring(said("moved to")))
  expect("Q posts on open floor stay", postOf("u-WyattPeterson") == "6119,5255,0" and postOf("u-LucyPrice") == "6084,5258,1")
  pass(6)                                     -- 30 s missing: two a pass
  pass(3)
  for uid in pairs(roster) do
    local k = at(uid)
    if k == "none" or seenAt[k] or squares[k] ~= true then distinct = false; realPrint("   " .. uid .. " at " .. k) end
    seenAt[k] = true
  end
  expect("Q all eight back within four passes, none refused", count("BeginRestore") == 8 and said("not rebuilt") == 0,
    count("BeginRestore") .. " / " .. said("not rebuilt"))
  expect("Q each on a free floor tile of their own (no one on a bed, no two on one tile)", distinct)
  expect("Q the rebuild line names the new post", said("Lincoln Gray: rebuilt at their post 6116,5247,1 (") == 1)
  pass(20)
  expect("Q back in the world: no more moves, no more rebuilds", said("moved to") == 6 and count("BeginRestore") == 8)
  expect("Q no she or her in any line", (plainLines()))

  -- the same, reloaded after the posts were moved and before they were back: the moved posts are kept
  fresh()
  upstairs()
  for _, c in ipairs(bedCrew) do member(c[1], { post = copy(c[2]) }) end
  pass(6)
  fresh(true)
  pass(6 + 6 + 3)
  expect("Q a reload keeps the moved posts: no second move, all six back", said("moved to") == 0 and count("BeginRestore") == 6
    and at("u-LincolnGray") == "6116,5247,1")

  -- a crew member standing beside the bed, and a safe post two members share
  fresh()
  upstairs()
  member("Wes Stand", { post = { x = 6084, y = 5260, z = 1 }, live = true, prog = "NPCWork" })
  member("Gabriel Jackson", { post = { x = 6083, y = 5260, z = 1 } })
  member("Ann Twin", { post = { x = 6119, y = 5255, z = 0 } })
  member("Wyatt Peterson", { post = { x = 6119, y = 5255, z = 0 } })
  pass(6)
  expect("Q the tile someone stands on is skipped", postOf("u-GabrielJackson") == "6082,5260,1", postOf("u-GabrielJackson"))
  expect("Q a shared post: the first keeps it, the other moves", postOf("u-AnnTwin") == "6119,5255,0"
    and postOf("u-WyattPeterson") == "6120,5255,0"
    and said("Wyatt Peterson: post 6119,5255,0 is also Ann Twin's post; moved to 6120,5255,0") == 1, postOf("u-WyattPeterson"))
  pass(9)
  expect("Q all three back, none on another", at("u-GabrielJackson") == "6082,5260,1" and at("u-WyattPeterson") == "6120,5255,0"
    and at("u-AnnTwin") == "6119,5255,0")

  -- ===== R. no free floor anywhere near: automatically rebuilt next to King; cooldown keeps the manual card =====
  fresh()
  M = EmpireCrewPresence
  squares["6125,5265,1"] = "bed"                -- a bed on a landing with no floor around it
  local uIv = member("Ivy Isolated", { post = { x = 6125, y = 5265, z = 1 } })
  pass(12)
  expect("R the post stays (nowhere to move it)", postOf(uIv) == "6125,5265,1" and said("moved to") == 0)
  expect("R refused: why in plain words and NPC Crew's answer", lastLine():find("Ivy Isolated: not rebuilt at their post 6125,5265,1 (", 1, true) ~= nil
    and lastLine():find(": no free floor by their post (NPC Crew's answer: no, with no reason; try 1)", 1, true) ~= nil, lastLine())
  pass(4)
  expect("R after five tries: NPC Crew's Bring-here door runs automatically and keeps the job",
    world[uIv] ~= nil and M.stuck[uIv] == nil and count("Unstuck " .. uIv) == 1
    and said("Ivy Isolated: no usable floor by their saved post after 5 tries; rebuilt next to you automatically, job kept") == 1)
  row = { uid = uIv, away = true, status = "out of range" }
  EmpireCrewEconomy.awayRow(row, uIv, nil, nil, 10, 6088.5, 5227.5)
  expect("R once automatically back, the card has no Bring here", row.fix == nil)
  local rowN = { uid = "u-Nobody", away = true }
  EmpireCrewEconomy.awayRow(rowN, "u-Nobody")
  expect("R a member who is only out of range: 76's card as it was", rowN.where == "Out of range, 40 tiles east of you" and rowN.fix == nil)
  -- If NPC Crew's own Bring-here door is cooling down, nothing is forced: the reason and manual retry stay visible.
  fresh()
  M = EmpireCrewPresence
  squares["6125,5265,1"] = "bed"
  uIv = member("Ivy Isolated", { post = { x = 6125, y = 5265, z = 1 } })
  cool[uIv] = true
  pass(16)
  row = { uid = uIv, away = true, status = "out of range" }
  EmpireCrewEconomy.awayRow(row, uIv, nil, nil, 10, 6088.5, 5227.5)
  expect("R cooldown: the card explains the bad post and keeps Bring here", row.where == "Not back: no free floor by their post"
    and row.status == "not back: no free floor by their post. Clear a spot by their post, or press Bring here."
    and row.missing == true and type(row.fix) == "table" and row.fix.label == "Bring here" and row.fix.anyRange == true, tostring(row.status))
  local helpUp = { key = "helpup", label = "Help up" }
  local rowH = { uid = uIv, away = true, fix = helpUp }
  EmpireCrewEconomy.awayRow(rowH, uIv)
  expect("R a card with its own button (Help up) keeps it", rowH.fix == helpUp)
  local okBh, msgBh = row.fix.run()
  expect("R Bring here just used: says to wait", okBh == false and msgBh == "Bring here was just used on Ivy Isolated: try again in a minute", tostring(msgBh))
  cool[uIv] = nil
  okBh, msgBh = row.fix.run()
  expect("R Bring here: NPC Crew's own, they are back next to you", okBh == true and msgBh == "Ivy Isolated is back, next to you"
    and count("Unstuck " .. uIv) == 3 and world[uIv] ~= nil and M.stuck[uIv] == nil, tostring(msgBh))
  row = { uid = uIv, away = true }
  EmpireCrewEconomy.awayRow(row, uIv)
  expect("R once back, the card has no Bring here", row.fix == nil)
  -- King clears a spot instead: the next pass moves the post, the next minute's try brings them
  fresh()
  M = EmpireCrewPresence
  squares["6125,5265,1"] = "bed"
  uIv = member("Ivy Isolated", { post = { x = 6125, y = 5265, z = 1 } })
  cool[uIv] = true
  pass(16)
  squares["6125,5264,1"] = true
  cool[uIv] = nil
  pass(1)
  expect("R a spot cleared: the post moves there", postOf(uIv) == "6125,5264,1" and count("BeginRestore") == 5)
  pass(11)
  expect("R and the next minute's try brings them", at(uIv) == "6125,5264,1" and said("after 6 tries") == 1 and M.stuck[uIv] == nil, lastLine())
  expect("R no she or her in any line", (plainLines()))

  -- ===== S. King leaves while they sleep, comes back by day or by night; outside the base; downed in bed =====
  -- coming back: a bed post (P.Record wrote it while they slept) is moved even when King is just outside the base, so
  -- NPC Crew's own sweep can use it; our own try waits for the base
  fresh()
  upstairs()
  inBase = false
  local uOut = member("Olga Out", { post = { x = 6116, y = 5248, z = 1 } })
  pass(20)
  expect("S outside the base: the bed post is still moved, no rebuild of ours", postOf(uOut) == "6116,5247,1" and count("BeginRestore") == 0)
  inBase = true
  pass(7)
  expect("S then inside the base: back", at(uOut) == "6116,5247,1")
  -- taken at save on a bed (a reload while they slept): moved for NPC Crew's sweep, our try only after 90 s
  fresh()
  upstairs()
  local uTk = member("Tom Taken", { post = { x = 6116, y = 5250, z = 1 }, bsTaken = { w = 1 } })
  pass(6)
  expect("S taken at save: the post moved at once", postOf(uTk) == "6117,5250,1")
  pass(17)
  expect("S taken at save: NPC Crew's sweep first (85 s)", count("BeginRestore") == 0)
  pass(1)
  expect("S taken at save: our try after 90 s", at(uTk) == "6117,5250,1")
  -- downed in bed: NPC Crew and 83 (Help up, Bring here) handle them; the post is left as it is
  fresh()
  upstairs()
  local uDn = member("Dan Down", { post = { x = 6116, y = 5248, z = 1 }, downed = true })
  pass(40)
  expect("S downed in bed: post untouched, not rebuilt by us", postOf(uDn) == "6116,5248,1" and count("BeginRestore") == 0)

  -- ===== T. Bring here on a sleeper =====
  local NIGHT = { enabled = true, blocks = { { type = "work" }, { type = "work" }, { type = "sleep" } } }
  fresh()
  M = EmpireCrewPresence
  hod = 23
  local uZz = member("Sid Sleep", { live = true, prog = "NPCRoutine", prev = "NPCStay", schedule = copy(NIGHT) })
  pass(7)
  BanditsNPC.Persistence.Unstuck(uZz)
  expect("T a sleeper brought: noted to go back to bed", store().brought[uZz] and store().brought[uZz].prog == "sleep"
    and said("Sid Sleep: Bring here set them to follow you; back to bed once they stand in a crew base") == 1, lastLine())
  row = { uid = uZz, status = "no job (following you)", kind = "idle" }
  M.row(row, world[uZz].brain, world[uZz], "NPCCompanion", "NPCCompanion")
  expect("T the card: back to bed, with Back to bed", row.status == "following you after Bring here: back to bed once they stand in the base"
    and row.fix.label == "Back to bed", tostring(row.status))
  pass(3)
  expect("T within 20 s: still with you", world[uZz].brain.program.name == "NPCCompanion" and count("ApplyBlock") == 0)
  pass(1)
  expect("T after 20 s in the base at night: NPC Crew's sleep block again", count("Sid Sleep:ApplyBlock 3") == 1
    and world[uZz].brain.program.name == "NPCRoutine" and said("Sid Sleep: back to bed after Bring here") == 1, lastLine())
  -- brought late at night, the morning comes before the 20 s: not sent to bed, their day block takes over
  fresh()
  hod = 5
  local uMo = member("Mo Morning", { live = true, prog = "NPCRoutine", prev = "NPCStay", schedule = copy(NIGHT) })
  pass(7)
  BanditsNPC.Persistence.Unstuck(uMo)
  hod = 6
  pass(5)
  expect("T morning came: not put back to bed, says so once", count("ApplyBlock") == 0 and store().brought[uMo] == nil
    and said("Mo Morning: morning came, so not put back to bed; their shift plan's day block gives the job back") == 1, lastLine())
  -- no shift plan: a member sleeping on their own (Stay, tired) is put back to staying put as before
  fresh()
  hod = 23
  local uOwn = member("Ola Own", { live = true, prog = "NPCRoutine", prev = "NPCStay", stayPos = { x = 6090, y = 5230, z = 0 } })
  pass(7)
  BanditsNPC.Persistence.Unstuck(uOwn)
  pass(4)
  expect("T no shift plan: back to staying put", world[uOwn].brain.program.name == "NPCStay" and count("ApplyBlock") == 0)
  expect("T no she or her in any line", (plainLines()))
end

local n, fails = 0, 0
local function expect(name, c, info)
  n = n + 1
  if c then realPrint("PASS " .. name) else fails = fails + 1; realPrint("FAIL " .. name .. (info and ("  -- " .. info) or "")) end
end
local okRun, errRun = pcall(suite, SRCP, expect)
print = realPrint
expect("the suite ran to the end" .. (okRun and "" or (": " .. tostring(errRun))), okRun)

-- ===== mutations: each must make the suite fail =====
local quiet = function() end
local function probe(src)
  local bad = 0
  local keep = realPrint
  realPrint = quiet
  local ok = pcall(suite, src, function(_, cond) if not cond then bad = bad + 1 end end)
  realPrint = keep
  print = realPrint
  return ok and bad == 0
end
expect("M the probe passes on the real source", probe(SRCP) == true)
local MUTANTS = {
  { "rebuilds inside NPC Crew's 25 tiles at once", "sweep = d <= CFG.NEAR or takenAtSave(a, entry)", "sweep = takenAtSave(a, entry)" },
  { "taken at save rebuilt at 30 s", "sweep = d <= CFG.NEAR or takenAtSave(a, entry)", "sweep = d <= CFG.NEAR" },
  { "rebuilds posts outside the base", "ok = inRect(x, y, rect) and loaded", "ok = loaded" },
  { "no 30 s wait", "local due = m.seen >= 2 and now - m.since >= (sweep and CFG.NEAR_MS or CFG.MISSING_MS)", "local due = true" },
  { "no cap per pass", "built < CFG.PER_PASS then", "true then" },
  { "no minute between tries after five", "local slow = m.tries < CFG.TRIES or now - (m.lastTry or 0) >= CFG.SLOW_MS", "local slow = true" },
  { "gives up after five tries", "local slow = m.tries < CFG.TRIES or now - (m.lastTry or 0) >= CFG.SLOW_MS", "local slow = m.tries < CFG.TRIES" },
  { "never says they are not back", "if not m.saidStuck then", "if false then" },
  { "the card never learns", "M.stuck[uid] = { why = plain, what = WHAT[key] or \"Press Bring here.\", tries = m.tries }", "" },
  { "every slow try said again", "if m.tries <= CFG.TRIES or plain ~= m.lastWhy then", "if true then" },
  { "a bare false on a bed reads as a body problem", "if not safe(a, sq) then return \"no, with no reason\", WHY.notile, \"notile\" end", "" },
  { "rebuilds followers", "if FOLLOW[prog or \"NPCCompanion\"] then return true end", "" },
  { "downed members' posts moved and rebuilt", "if entry.dismissed or entry.riding or entry.loggedOut or b.downed then return true end",
    "if entry.dismissed or entry.riding or entry.loggedOut then return true end" },
  { "a bed post is never moved", "c.entry.post = { x = nx, y = ny, z = nz }", "" },
  { "posts moved only inside the base", "if not warm then fixPosts(a, mine, live) end\n    local rect = activeBase(player)",
    "local rect = activeBase(player)\n    if rect and not warm then fixPosts(a, mine, live) end" },
  { "a shared post stays shared", "if not taken[k] and free(a, c.sq) then", "if free(a, c.sq) then" },
  { "two moved members get one tile", "taken[keyOf(nx, ny, nz)] = c.uid", "" },
  { "the first tile out of furniture goes through walls", "reach = asked and not blocked", "reach = true" },
  { "a tile someone stands on counts as free", "if not taken[k] and empty(n) then return n end", "if not taken[k] then return n end" },
  { "the card has no Bring here", "pcall(M.awayStuck, row, uid)", "" },
  { "a sleeper brought goes back to their day job", "if sleepTime(a, b) then return { prog = \"sleep\", name = nameOf(b, uid) } end   -- asleep (or due): back to bed", "" },
  { "a sleeper put back to bed after the morning", "if rec.prog == \"sleep\" and b and not sleepTime(a, b) then", "if false then" },
  { "no start delay", "if now - M.startMs < CFG.START_MS then return end", "" },
  { "a Follow by hand is ignored", "if not M._ours then pcall(M.handOrder, z, prog) end", "" },
  { "our own order counts as King's", "M._ours = true\n    local ok, r1, r2 = pcall(f, ...)", "M._ours = false\n    local ok, r1, r2 = pcall(f, ...)" },
  { "Bring here not noted", "if not RESTORE[prog] then return nil end", "if true then return nil end" },
  { "back to work before reaching a base", "and atBase(a, z) then\n                M.backToWork(uid, z)", "then\n                M.backToWork(uid, z)" },
  { "new recruits sent at once", "if hours - M.newAt[uid] >= CFG.NEW_HOURS then", "if true then" },
  { "old members taken as new", "if not (rh and tonumber(d.init) and rh >= d.init) then return false end", "if not rh then return false end" },
}
for _, mu in ipairs(MUTANTS) do
  local a, b = SRCP:find(mu[2], 1, true)
  if not a then expect("M mutation '" .. mu[1] .. "' applies", false)
  else expect("M mutation '" .. mu[1] .. "' is caught", probe(SRCP:sub(1, a - 1) .. mu[3] .. SRCP:sub(b + 1)) == false) end
end

realPrint(string.format("%d checks, %d failed", n, fails))
if fails > 0 then error("crewpresence: " .. fails .. " failed") end
