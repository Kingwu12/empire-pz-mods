-- Empire QoL :: 65_CrewHome.lua
-- The crew does not follow you: it goes home and works (30 Nov 2026, King: "wait so i still dont get it in the order vs
-- job tab... like if they have a job crew... shouldnt they just do the job? i dont want anyone following me basically
-- since they just die most of hte time...").
--
-- WHY THEY FOLLOW: in NPC Crew a crew member holds ONE program at a time. The Orders tab (Follow, Stay, Guard, Relax,
-- Hide, Storekeeper) and the Job tab write the same slot, so the last button pressed wins. Follow takes her off her job
-- (her bench and crate stay hers; the Orders tab's grey "Working" chip only reports), and a new recruit starts on
-- Follow. A follower with a job is not working it.
-- WHAT THIS DOES (single player; ON by default; Empire menu > Base > "Crew stays home: ON/OFF", saved in the save):
--   every 10 in-game minutes, each loaded crew member on Follow who has a crew base (NPC Crew's Base.SiteFor: the base
--   she belongs to, else the nearest) is sent home with NPC Crew's own "Send home" order (Interact.SendHome: she stops,
--   walks to the base and relaxes there; a batch in progress is finished and handed in first). One halo names who went.
--   Left alone: crew riding with you or in a car, down, on a shift plan, mid hand-over, not yours, or eating/resting.
--   With no crew base yet she keeps following, and you are told once that a Crew Beacon base area is needed.
--   When someone it sent home is relaxing at a base, the auto jobs pass (63_CrewAutoJobs, when its automatic mode is on)
--   runs at once instead of at the next hour, so she goes from home to working without standing about.
-- Turn it OFF when you do want someone along: then Follow works as NPC Crew made it.
-- PERFORMANCE: nothing per frame. One read of the crew list every 10 game minutes; nothing else when nobody follows.
-- UNVERIFIED in game: Interact.SendHome called from code on 3.14.93.1 (the Orders tab and the crew map call the same
--   function), Events.EveryTenMinutes on the client in single player, how a member sent home crosses unloaded ground.
EmpireCrewHome = EmpireCrewHome or {}
local M = EmpireCrewHome

local CFG = { FORGET_MIN = 360, HALO_NAMES = 3 }   -- a member sent home who never shows up relaxing is forgotten after 6 h
M.cfg = CFG
local LOG = "[EmpireQoL] Crew home: "
local STORE = "EmpireCrewHome"

local function isFn(t, k) return type(t) == "table" and type(t[k]) == "function" end
local function mpClient() local mp = false; pcall(function() mp = isClient() == true end); return mp end
local function say(player, msg, ok)
    if not player then return end
    pcall(function()
        local c = ok and HaloTextHelper.getColorGreen() or HaloTextHelper.getColorRed()
        HaloTextHelper.addTextWithArrow(player, msg, "[br/]", false, c)
    end)
end
local told, toldN = {}, 0
local function noteOnce(line)
    if told[line] then return false end
    if toldN > 300 then told, toldN = {}, 0 end
    told[line], toldN = true, toldN + 1
    print(LOG .. line)
    return true
end
local function gameMin()
    local t = 0
    pcall(function() t = getGameTime():getWorldAgeHours() * 60 end)
    return tonumber(t) or 0
end

-- ---------- setting (saved in the save's ModData) ----------
local function store()
    local d = nil
    pcall(function() d = ModData.getOrCreate(STORE) end)
    return type(d) == "table" and d or nil
end
function M.isOn() local d = store(); return not (d and d.on == false) end
function M.setOn(on)
    on = on and true or false
    local d = store()
    if d then d.on = on end
    print(LOG .. (on and "on: crew on Follow are sent home to work" or "off: Follow works as NPC Crew made it"))
    return on
end
function M.toggle(player)
    local on = M.setOn(not M.isOn())
    say(player, on and "Crew stays home: ON" or "Crew stays home: OFF (Follow works)", on)
    return on
end

-- ---------- NPC Crew ----------
local function api()
    local B = BanditsNPC
    if type(B) ~= "table" then return nil end
    local I, Q, Base = B.Interact, B.Squad, B.Base
    if not (isFn(I, "SendHome") and isFn(Q, "Collect") and isFn(B, "MayCommand") and isFn(Base, "SiteFor")
            and type(BanditBrain) == "table" and isFn(BanditBrain, "Get")) then
        return nil
    end
    return { B = B, I = I, Q = Q, Base = Base, S = B.Schedule }
end
function M.ready() return api() ~= nil end

-- nil when she may be sent home now, else why not
local function blocked(a, z, b)
    local why = nil
    local ok = pcall(function()
        if not a.B.MayCommand(z) then why = "not yours"; return end
        if b.downed then why = "down"; return end
        if z:getVehicle() then why = "in a car"; return end
        if isFn(a.S, "IsOn") and a.S.IsOn(z) then why = "on a shift plan"; return end
        if isFn(a.I, "HandoverBusy") and a.I.HandoverBusy(z, b) then why = "mid hand-over"; return end
    end)
    if not ok then why = "unreadable" end
    return why
end

local function atBase(a, z)
    if not isFn(a.B, "AtBase") then return false end
    local at = false
    pcall(function() local _, ok = a.B.AtBase(z); at = ok == true end)
    return at
end

local sent = {}   -- crew id -> game minute she was sent home
M._sent = sent

local function list(names)
    local s = table.concat(names, ", ", 1, math.min(#names, CFG.HALO_NAMES))
    if #names > CFG.HALO_NAMES then s = s .. " +" .. (#names - CFG.HALO_NAMES) .. " more" end
    return s
end

-- One pass. Returns { sent = {names}, nobase = {names}, arrived = n } or nil when off / not available.
function M.pass(player)
    if mpClient() or not M.isOn() then return nil end
    local a = api()
    if not a then return nil end
    local entries = {}
    pcall(function() entries = a.Q.Collect(nil) or {} end)
    local out = { sent = {}, nobase = {}, arrived = 0 }
    local t = gameMin()
    for i = 1, #entries do
        local e = entries[i]
        local z = (type(e) == "table" and not e.away) and e.zombie or nil
        local b = nil
        if z then pcall(function() b = BanditBrain.Get(z) end) end
        if type(b) == "table" then
            local id = tostring(b.npcUid or b.id or e.name or i)
            local name = tostring(b.fullname or e.name or "?")
            local prog = type(b.program) == "table" and b.program.name or nil
            if prog == "NPCCompanion" then
                if not blocked(a, z, b) then
                    local site = nil
                    pcall(function() site = a.Base.SiteFor(z) end)
                    if type(site) ~= "table" then
                        out.nobase[#out.nobase + 1] = name
                    else
                        local okCall, okHome, why = pcall(a.I.SendHome, z, site)
                        if okCall and okHome then
                            sent[id] = t
                            out.sent[#out.sent + 1] = name
                            print(LOG .. name .. " was following you: sent home to work"
                                .. (why == "deferred" and " (after the batch she is making)" or ""))
                        else
                            noteOnce(name .. " could not be sent home: " .. tostring(okCall and why or okHome))
                        end
                    end
                end
            elseif sent[id] then
                if prog == "NPCRelax" and atBase(a, z) then
                    sent[id] = nil
                    out.arrived = out.arrived + 1
                elseif t - sent[id] > CFG.FORGET_MIN or t < sent[id] then
                    sent[id] = nil
                end
            end
        end
    end
    if #out.sent > 0 then say(player, "Heading home to work: " .. list(out.sent), true) end
    if #out.nobase > 0 then
        local first = noteOnce(list(out.nobase) .. " keep following you: no crew base yet (place a Crew Beacon and mark"
            .. " its base area, or Empire menu > Base > Crew area = Empire base)")
        if first then say(player, "No crew base yet: " .. list(out.nobase) .. " follow you", false) end
    end
    if out.arrived > 0 then
        local J = EmpireCrewJobs
        if type(J) == "table" and isFn(J, "run") and isFn(J, "isAuto") and J.isAuto() then
            local ok, err = pcall(J.run, player, true)
            if not ok then print(LOG .. "auto jobs pass error: " .. tostring(err)) end
        end
    end
    return out
end

if type(Events) == "table" and type(Events.EveryTenMinutes) == "table" and isFn(Events.EveryTenMinutes, "Add") then
    Events.EveryTenMinutes.Add(function()
        local p = nil
        pcall(function() p = getSpecificPlayer(0) end)
        if not p then return end
        local ok, err = pcall(M.pass, p)
        if not ok then print(LOG .. "pass error: " .. tostring(err)) end
    end)
end

-- global for the Empire menu (Numpad 0 > Base)
function EmpireQoL_CrewHomeToggle(player) return EmpireCrewHome.toggle(player) end

print("[EmpireQoL] Crew home loaded: crew on Follow are sent home to work every 10 game minutes"
    .. " (Empire menu > Base > Crew stays home)")
