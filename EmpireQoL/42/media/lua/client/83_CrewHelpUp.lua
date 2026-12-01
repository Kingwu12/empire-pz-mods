-- Empire QoL - Crew help-up (1 Dec 2026): a downed crew member is helped up on their own once the fight is over, and goes
-- back to their job. Built on NPC Crew (Bandits) 3.14.93.1.
-- King: "i want to be as hands off as possible"
--
-- WHAT NPC CREW DOES (read in its source):
--   * A knocked-down member runs NPCDowned: it "lies incapacitated and can't move or fight until you help it up via the V
--     window" (shared/BanditsNPCPrograms.lua:10154). NPC Crew's own Auto-unstuck (client/BanditsNPCAutoUnstuck.lua) helps
--     up only the HUD squad (followers and their duties, :330 squadDuty), and only while its option is on (:279 IsOn). A
--     member on a base job (bench, field, fishing, forest, sorting, guard) lies there until the player presses Help up.
--   * Combat.HelpUp(zombie) (client/BanditsNPCCombat.lua:161) is that button. It needs a loaded body and brain.downed and
--     checks nothing about the player: it clears the downed hold, stands them up (Guardian.ForceGetUp) and puts them back
--     on the job they had (WayBack(brain, "Aufhelfen"), or an order given while they were down, :215-225).
--   * NPC Crew's skill hooks wrap it (client/BanditsNPCSkillsHooks.lua:3830-3901). A member moved off while down (tcExiled,
--     :536-635, only when zombies were within 12 tiles of them) is moved next to the PLAYER (:647-680 recallExiled). Every
--     member helped up stands just above the knockdown line for DownedFragileSecs (15 s by default): "the next single hit
--     puts her down again" (:3812).
--   * Persistence.Unstuck(uid) (client/BanditsNPCPersistence.lua:10012) brings a member who isn't loaded next to the
--     player, still downed (v3.13.96, :10190-10236), with its own cooldown (:9860, 60 s by default).
--   So NPC Crew needs the player beside the member only in two cases, and only because it moves the member to him: a member
--   moved off while down, and a member who isn't loaded. Everyone else can be helped up wherever they lie.
-- WHAT THIS FILE DOES (single player; every 10 in-game minutes; nothing per frame; no saved state):
--   For each of our recruited members lying downed (Squad.Collect; the HUD squad is left to NPC Crew's Auto-unstuck when
--   that is on, so two helpers never pull on one member):
--   * NPC Crew's own gates first: not dying (Persistence.DyingWait), no restore open (RestoreOpen), MayCommand, bag matched
--     to its save (Reconciled). No horde night under way (74_HordeNight, 16:00 to 02:00): they wait for the morning.
--   * Loaded where they fell: no live zombie or hostile bandit within 12 tiles of them (NPC Crew's own mob test, the one
--     its exile uses, SkillsHooks.lua:377 and :603-612, own crew and friendly bandits not counted) -> Combat.HelpUp.
--   * Moved off while down, or not loaded (NPC Crew brings them to you): only while you are in an Empire base, awake, on
--     foot, with no zombie within 12 tiles of you. Moved off -> Combat.HelpUp (its hook brings them); not loaded ->
--     Persistence.Unstuck(uid), they arrive still downed and the next pass helps them up.
--   One console line each time, e.g. "[EmpireCrewHelpUp] Ann Lee helped up at 6120,5230, no zombies within 12 tiles,
--   back to their job". No halo. EmpireCrewHelpUp.waitWord(uid) says why someone is still down (the crew window shows it).
--   The crew window's downed row has a "Help up" button (76 statusOf) that runs the same steps at once, without the waits
--   for zombies, the horde, a base or sleep: King asked for it.
-- NOT DONE ON PURPOSE: helping up with zombies near, morning or not. The fragile window means one hit floors them again.
-- UNVERIFIED in game: Combat.HelpUp from an EveryTenMinutes handler (NPC Crew calls it from a button and an OnTick); the
--   cell's zombie list as the threat test for a member at the edge of the loaded area; Unstuck of a downed member who isn't
--   loaded while the player stands in the base; all of it against NPC Crew 3.14.93.1 in a real save.

EmpireCrewHelpUp = EmpireCrewHelpUp or {}
local M = EmpireCrewHelpUp

local CFG = {
    CLEAR = 12,          -- tiles with no zombie around them (NPC Crew's EXILE_CLEAR, SkillsHooks.lua:251)
    MAX_PER_PASS = 4,    -- members helped up or brought over in one pass
}
M.cfg = CFG

local TAG = "[EmpireCrewHelpUp] "
local floor = math.floor

local function isFn(t, k) return type(t) == "table" and type(t[k]) == "function" end

local function mpClient()
    local mp = false
    pcall(function() mp = isClient() == true end)
    return mp
end

local function uidOf(b)
    local u = type(b) == "table" and (b.npcUid or b.id) or nil
    return u ~= nil and tostring(u) or nil
end

-- a call into NPC Crew that answers yes or no; nil when it is missing or throws
local function ask(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, r = pcall(fn, ...)
    if not ok then return nil end
    return r == true
end

-- live zombies and hostile bandits within CFG.CLEAR tiles of x, y (NPC Crew's mob test: SkillsHooks.lua:377 snapshotZombies,
-- own crew and friendly bandits left out)
function M.threatsNear(x, y, skip)
    local n = 0
    if not (tonumber(x) and tonumber(y)) then return 0 end
    pcall(function()
        local zl = getCell():getZombieList()
        for i = 0, zl:size() - 1 do
            local o = zl:get(i)
            local take = false
            pcall(function() take = o ~= nil and o ~= skip and o:isAlive() == true end)
            if take then
                pcall(function()
                    if o:getVariableBoolean("Bandit") then
                        local b = BanditBrain and BanditBrain.Get(o)
                        if b and (b.recruited or not (b.hostile or b.hostileP)) then take = false end
                    end
                end)
            end
            if take then
                local dx, dy = o:getX() - x, o:getY() - y
                if dx * dx + dy * dy < CFG.CLEAR * CFG.CLEAR then n = n + 1 end
            end
        end
    end)
    return n
end

local function hordeOn()
    local H = EmpireHordeNight
    local d = nil
    if isFn(H, "state") then pcall(function() d = H.state() end) end
    return type(d) == "table" and type(d.active) == "table"
end

local function inBase(player)
    local B, yes = EmpireBases, false
    if isFn(B, "inBase") then pcall(function() yes = B.inBase(player) == true end) end
    return yes
end

local function asleep(player)
    local yes = false
    pcall(function() yes = player:isAsleep() == true end)
    return yes
end

local function inVehicle(player)
    local yes = false
    pcall(function() yes = player:getVehicle() ~= nil end)
    return yes
end

-- NPC Crew's Auto-unstuck looks after this member (it is on and they are in the HUD squad)
local function autoUnstuckHas(b)
    local B = BanditsNPC
    if not (ask(B.AutoUnstuck and B.AutoUnstuck.IsOn) == true) then return false end
    local H = B.HudPaint
    if isFn(H, "isSquad") then return ask(H.isSquad, b) == true end
    return false
end

-- why someone is still down, by uid (the crew window's row reads it through waitWord)
local WAIT = {}
M.WAIT = WAIT
function M.waitWord(uid) return uid and WAIT[tostring(uid)] or nil end

-- One downed member: helps them up, or brings them over, or says why not.
-- manual = King pressed Help up: no waits for zombies, the horde, a base or sleep.
-- Returns ok, words (for King), waitWord (for the row: "helped up once no zombies are near them").
local function tryOne(e, b, player, manual)
    local B = BanditsNPC
    local P = B.Persistence
    local uid = uidOf(b)
    local name = tostring(b.fullname or e.name or uid)
    local z = (e.zombie and not e.away) and e.zombie or nil
    if ask(P and P.DyingWait, uid) == true then return false, "NPC Crew is still settling " .. name .. "'s death.", nil end
    if ask(P and P.RestoreOpen, uid) == true then
        return false, name .. " is still being restored by NPC Crew: try again in a moment.", "helped up once NPC Crew has restored them"
    end
    if not manual and hordeOn() then return false, nil, "helped up after the horde" end
    local toYou = (z == nil) or b.tcExiled == true
    if toYou then
        if not manual and not inBase(player) then return false, nil, "helped up when you're back at a base" end
        if not manual and asleep(player) then return false, nil, "helped up when you wake" end
        if inVehicle(player) then return false, "Get out of the vehicle first: NPC Crew brings " .. name .. " to you.", "helped up when you're on foot" end
        if not manual and M.threatsNear(player:getX(), player:getY(), nil) > 0 then
            return false, nil, "helped up once no zombies are near you"
        end
    end
    if z then
        local x, y = 0, 0
        pcall(function() x, y = z:getX(), z:getY() end)
        local near = M.threatsNear(x, y, z)
        if not manual and near > 0 then return false, nil, "helped up once no zombies are near them" end
        if ask(B.MayCommand, z) == false then return false, "NPC Crew won't take orders for " .. name .. " right now.", nil end
        if ask(P and P.Reconciled, z) == false then
            return false, "NPC Crew is still matching " .. name .. "'s bag: try again in a moment.", "helped up once NPC Crew has matched their bag"
        end
        local okC, okH = pcall(B.Combat.HelpUp, z)
        if okC and okH == true then
            local how = (near > 0) and (near .. " zombies within " .. CFG.CLEAR .. " tiles, by your button")
                or ("no zombies within " .. CFG.CLEAR .. " tiles" .. (manual and ", by your button" or ""))
            print(TAG .. name .. " helped up at " .. floor(x) .. "," .. floor(y) .. ", " .. how
                .. (toYou and ", brought to you" or "") .. ", back to their job")
            local say = name .. " is up and back to their job."
            if near > 0 then say = say .. " Zombies are near them: one hit floors them again." end
            return true, say, nil
        end
        if not okC then print(TAG .. "Combat.HelpUp error for " .. name .. ": " .. tostring(okH)) end
        return false, "NPC Crew's Help up didn't stand " .. name .. " up.", nil
    end
    -- not loaded: NPC Crew rebuilds them next to you, still downed (Unstuck), and the next pass helps them up
    if not isFn(P, "Unstuck") then return false, "NPC Crew's Unstuck isn't there.", nil end
    local okU, r1, r2, r3 = pcall(P.Unstuck, uid)
    if okU and r1 then
        print(TAG .. name .. " brought to you from where they fell (" .. tostring(r2) .. "), still downed: helped up on the next pass")
        return true, name .. " is on the way to you: they get up in a moment.", nil
    end
    if okU and r2 == "cooldown" then
        return false, "NPC Crew's Unstuck is cooling down: " .. tostring(r3 or "?") .. " s.", "helped up once NPC Crew can bring them"
    end
    if not okU then print(TAG .. "Persistence.Unstuck error for " .. name .. ": " .. tostring(r1)) end
    return false, "NPC Crew couldn't bring " .. name .. " over (" .. tostring(okU and r2 or "error") .. ").", "helped up once NPC Crew can bring them"
end
M.tryOne = tryOne

local function ready()
    local B = BanditsNPC
    return type(B) == "table" and isFn(B.Squad, "Collect") and isFn(B.Combat, "HelpUp") and type(BanditBrain) == "table"
end

local function player0()
    local p = nil
    pcall(function() p = getSpecificPlayer(0) end)
    local dead = false
    if p then pcall(function() dead = p:isDead() == true end) end
    return (p and not dead) and p or nil
end

-- The 10-minute pass. Returns how many were helped up or brought over.
function M.pass()
    if mpClient() or not ready() then return 0 end
    local player = player0()
    if not player then return 0 end
    local list = {}
    pcall(function() list = BanditsNPC.Squad.Collect(nil) or {} end)
    local done, seen = 0, {}
    for _, e in ipairs(list) do
        local b = type(e) == "table" and e.brain or nil
        local uid = uidOf(b)
        if uid and b.recruited and b.downed == true and not autoUnstuckHas(b) then
            seen[uid] = true
            if done >= CFG.MAX_PER_PASS then
                WAIT[uid] = "helped up in a moment"
            else
                local ok, _, word = tryOne(e, b, player, false)
                if ok then done = done + 1; WAIT[uid] = nil else WAIT[uid] = word end
            end
        end
    end
    for uid in pairs(WAIT) do if not seen[uid] then WAIT[uid] = nil end end
    return done
end

-- King's "Help up" button (76's downed row): ok, words
function M.helpUp(uid, player)
    if mpClient() then return false, "Crew help-up works in single player only" end
    if not ready() then return false, "NPC Crew's Help up isn't available" end
    player = player or player0()
    if not player then return false, "No player" end
    local list = {}
    pcall(function() list = BanditsNPC.Squad.Collect(nil) or {} end)
    for _, e in ipairs(list) do
        local b = type(e) == "table" and e.brain or nil
        if uidOf(b) == tostring(uid) then
            if b.downed ~= true then return false, tostring(b.fullname or e.name or uid) .. " isn't down any more." end
            local ok, msg, word = tryOne(e, b, player, true)
            WAIT[tostring(uid)] = (not ok) and word or nil
            return ok, msg or "Not yet."
        end
    end
    return false, "Not in the crew any more"
end

if type(Events) == "table" and type(Events.EveryTenMinutes) == "table" and type(Events.EveryTenMinutes.Add) == "function" then
    Events.EveryTenMinutes.Add(function()
        local ok, err = pcall(M.pass)
        if not ok then print(TAG .. "pass error: " .. tostring(err)) end
    end)
end

print("[EmpireQoL] Crew help-up loaded: a downed crew member is helped up through NPC Crew's own Help up once no zombie is"
    .. " within " .. CFG.CLEAR .. " tiles and no horde is on, every 10 game minutes in single player")
