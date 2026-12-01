-- Empire QoL - Crew work days (1 Dec 2026): every trade worker brings goods in each day from her work, paid for by her
-- daily work points, not by materials.
-- King: "i still feel like the crew things are kinda shit... like they use matierla to craft things instead of finding
--        things... make them basically stable source of income for certain things like maybe each has 'energy' based on
--        how good they are and how well they are treated... basically they get the base space and food and whatever else
--        they need and they work". Then: "we want them to keep crafting 5.56 and 7.62 51s", and "yes build out the whole
--        new crew things". Design: docs/CREW-WORK.md.
--
-- WHAT NPC CREW DID (3.14.93.1, read in its source):
--   * A worker on a standing order (brain.prodPlan, Auto on) asks Production.PickNext (shared/BanditsNPCProduction.lua
--     :7063) every 12 s from NPCWork (shared/BanditsNPCPrograms.lua:3862); it returns the FIRST plan line under its
--     "keep N" target whose materials and tier fit, then AutoStart (:8022) freezes a one-batch job and TakeInputs (:4646)
--     takes the materials from her crate; prodChargeStart (:4450) sets job.finishHour and Update (:5041) mints the goods.
--     With no materials she stood on "no materials" for ever (Mia, Noah, Lucy and Lincoln in King's save on 1 Dec).
--   * Nothing limited how much a line made except materials: a line with no inputs would make goods without end.
-- WHAT THIS FILE DOES (single player; nothing per frame; state in ModData "EmpireCrewWork"):
--   1. WORK LINES. Recipe lines with NO inputs, appended to Production.Recipes[station] at load the way 62_CrewReloader
--      adds its Guns of Marz lines (before NPC Crew's recipe editor snapshot, only for goods that exist in this game,
--      never touching a vanilla line, idempotent): hunting, mechanics, carpentry, medicine (chemistry), science,
--      electronics, tailoring and smithing (M.LINES). The reloader's work lines are 62's Guns of Marz lines (no
--      gunpowder since 1 Dec). Cook, farmer, fisher, forester, water carrier, hauler and guard are unchanged.
--   2. WORK POINTS. Once a day (the first look at her after midnight) she gets
--        points = 10 x skill x wellbeing x bench   (+ what was left yesterday, at most CARRY_CAP)
--      skill: our own trade level 1-10 (starts at 3 when her old job fits the trade, else 1; level N -> N+1 after
--      N x 2 days she worked), factor 0.6 + 0.06 x level. Wellbeing 0.2-1.2 from NPC Crew's needs averaged over the
--      day before (hourly samples of brain.needs: fed, watered, rested, not bored, clean) plus treatment (a bed of her
--      own, affinity, not hurt, no crew death in 7 days). Starving or exhausted at that moment: 0 points today, and she
--      says why. Bench tier x1.0 / x1.25 / x1.5 (Production.StationTier).
--   3. THE GATE. Production.PickNext is wrapped: her standing order is shown to it with the work lines she can still
--      pay for, taking turns (the line after the last one she made comes first, so 7.62x51 is not starved by 5.56), the
--      material lines unchanged in place. Nothing left: she stops with "Done for today" / "Too hungry to work" / "Too
--      tired to work" (StatusText wrapped), and 63_CrewAutoJobs gives a "done for today" worker a base job until her
--      points come back. TakeInputs is wrapped: when a work-line batch really starts (finishHour set) its cost comes off
--      her points and the goods are counted for the report. Start (the Job tab's Produce) is capped to what she can pay.
--      Materials in base storage are never used by these lines; her "keep N in stock" target still stops her.
--   4. ONE-TIME SWITCH (ModData flag). The crew of the save when this first runs: a reloader gets "5.56x45mm (Marz)"
--      keep 2000 and "7.62x51mm (Marz)" keep 1000 at the TOP of her standing order (her other lines stay after); every
--      other covered-trade worker gets her trade's first two work lines in front. Each change is one console line.
--   5. REPORT. At 20:00 one console line per base and one halo: "Crew day 52: Mia 40 x 5.56x45mm (skill 3, fed,
--      rested); Charles 3 venison (skill 3, fed, rested); Noah 0 (starving)". EmpireCrewWork.openReport(player) opens the
--      Crew economy window (76_CrewEconomy: workers, jobs, standing orders, food in vs goods out); without it the rows
--      (rows(): trade, skill, points today, wellbeing and why, made today, status) go to the console.
--   API: EmpireCrewWork.ready(), isOn() / setOn(bool) (saved, default ON; OFF hides every work line: no free goods),
--   openReport(player), rows(), member(brain, zombie, create), wellbeing(brain, zombie), isWorkLine(station, name),
--   keepOf(station, name), preferred(station), costOf(line, recipe, qty), tick() (the hourly pass). Every batch that
--   starts is also handed to EmpireCrewEconomy.noteJob (76) for the economy's books.
--
-- DESIGN (references, internal only): State of Decay 2's community (each survivor's skills and morale, facilities give
--   daily output, the community eats every day), Fallout 4 settlements (each assigned settler yields per day, happiness
--   scales it), RimWorld (mood and skill change how fast work goes; its bills keep "do until you have X").
-- PERFORMANCE: lines are added once at load. Every game hour one pass over the crew (NPC Crew's Squad.Collect, a few
--   table reads per worker, one roster read for crew deaths). PickNext's wrapper costs one plan copy and one recipe
--   lookup per work line on NPC Crew's own 12 s scan; TakeInputs / Start / StatusText add a table lookup. Nothing per
--   frame.
-- NOT VERIFIED in the engine: client files loading before OnGameBoot in 42.22 (the console line says if the lines went
--   missing); NPC Crew calling Production.* through the table every time (read in its source, Programs.lua:3313); a job
--   frozen with gunpowder before this update (it waits for its old materials); goods landing in the collection crate and
--   being filed by the crew sorter; crew death in single player (NPC Crew writes the same brainless roster stone for a
--   death and a dismissal, so a death is only counted when she was hurt or downed at the hour before, or the stone says
--   died).

EmpireCrewWork = EmpireCrewWork or {}
local M = EmpireCrewWork

local TAG = "[EmpireCrewWork] "
local STORE = "EmpireCrewWork"
local EPS = 1e-6
local floor = math.floor

M.CFG = {
    BASE = 10,                 -- points = BASE x skill x wellbeing x bench
    SKILL_FIT = 3,             -- starting level when her old job fits the trade
    SKILL_START = 1,           -- otherwise
    SKILL_MAX = 10,
    SKILL_BASE = 0.6,          -- skill factor = SKILL_BASE + SKILL_STEP x level (0.66 at 1, 0.9 at 5, 1.2 at 10)
    SKILL_STEP = 0.06,
    DAYS_PER_LEVEL = 2,        -- level N -> N+1 after N x DAYS_PER_LEVEL days worked
    WB_MIN = 0.2, WB_MAX = 1.2,
    WB_FLOOR = 0.3,            -- wellbeing = WB_FLOOR + WB_NEEDS x needs score (0-1) + treatment
    WB_NEEDS = 0.7,
    NEED_WEIGHTS = { hunger = 0.3, thirst = 0.2, fatigue = 0.3, boredom = 0.1, hygiene = 0.1 },
    BED_BONUS = 0.1,           -- a bed of her own in the base
    AFFINITY_BONUS = 0.1,      -- x affinity / 100
    HURT_MALUS = 0.2,          -- downed, or health under HURT_RATIO
    HURT_RATIO = 0.7,
    LOSS_MALUS = 0.15,         -- a crew member died in the last LOSS_DAYS days
    LOSS_DAYS = 7,
    STARVING = 90,             -- hunger or thirst (0-100) at which she does no work
    EXHAUSTED = 90,            -- fatigue
    WORD_HUNGRY = 50, WORD_TIRED = 50, WORD_BORED = 60, WORD_DIRTY = 60, WORD_THIRSTY = 50,
    BENCH = { 1.0, 1.25, 1.5 },
    CARRY_CAP = 10,            -- points carried into the next day at most (and owed at most)
    REPORT_HOUR = 20,
    MIGRATE_LINES = 2,         -- work lines put in front of a non-reloader's standing order at the one-time switch
    RELOADER_FIRST = {         -- the reloader's one-time switch, in this order at the top
        { name = "5.56x45mm (Marz)", target = 2000 },
        { name = "7.62x51mm (Marz)", target = 1000 },
    },
    -- goods per 10 work points, for every work line (one table to tune; names are the standing-order keys)
    RATES = {
        -- reloader (62_CrewReloader's Guns of Marz lines)
        ["9x19mm (Marz)"] = 60, [".38 Special (Marz)"] = 60,
        [".45 ACP (Marz)"] = 40, [".44 Magnum (Marz)"] = 40, [".357 Magnum (Marz)"] = 40, [".50 AE (Marz)"] = 40,
        ["12ga Buckshot (Marz)"] = 30, ["12ga Slugs (Marz)"] = 30,
        ["5.56x45mm (Marz)"] = 40, [".223 Remington (Marz)"] = 40, ["7.62x39mm (Marz)"] = 40,
        ["5.45x39mm (Marz)"] = 40, ["9x39mm (Marz)"] = 40, [".30-30 (Marz)"] = 40,
        ["7.62x51mm (Marz)"] = 25, [".308 Winchester (Marz)"] = 25, [".30-06 Springfield (Marz)"] = 25,
        ["7.62x54mmR (Marz)"] = 25, [".45-70 Government (Marz)"] = 25,
        -- hunter
        ["Hunt Venison"] = 3, ["Hunt Beef"] = 2, ["Hunt Rabbit"] = 4, ["Hunt Deer Hide"] = 1, ["Hunt Bones"] = 3,
        -- mechanic
        ["Salvage Scrap Metal"] = 20, ["Salvage Sheet Metal"] = 3, ["Salvage Engine Parts"] = 2,
        -- carpenter
        ["Salvage Planks"] = 20, ["Salvage Nails"] = 50,
        -- medicine and science
        ["Scavenge Bandages"] = 10, ["Scavenge Painkillers"] = 2, ["Scavenge Antibiotics"] = 1, ["Scavenge Gunpowder"] = 3,
        -- electronics
        ["Salvage Batteries"] = 3, ["Salvage Electronics Scrap"] = 10,
        -- tailoring
        ["Scavenge Thread"] = 15, ["Scavenge Leather Strips"] = 10, ["Scavenge Ripped Sheets"] = 10,
        -- smithing
        ["Smith Nails"] = 50, ["Smith Metal Bars"] = 3, ["Smith Metal Pipes"] = 2,
    },
}
local CFG = M.CFG

-- Work lines of the other trades (the reloader's are 62's). st: NPC Crew station; name: the standing-order key (never
-- rename one); out: the good; n: goods per batch; word: how the report says it; keep: the "keep N in stock" target the
-- one-time switch and 63's default lines give it. All tier 1, one game hour raw.
local MED = {
    { name = "Scavenge Bandages",    out = "Base.Bandage",     n = 5, word = "bandages", keep = 50 },
    { name = "Scavenge Painkillers", out = "Base.Pills",       n = 1, word = "painkillers", keep = 10 },
    { name = "Scavenge Antibiotics", out = "Base.Antibiotics", n = 1, word = "antibiotics", keep = 10 },
    { name = "Scavenge Gunpowder",   out = "Base.GunPowder",   n = 1, word = "gunpowder", keep = 20 },
}
M.LINES = {
    { st = "hunting",     name = "Hunt Venison",              out = "Base.Venison",          n = 1,  word = "venison", keep = 20 },
    { st = "hunting",     name = "Hunt Beef",                 out = "Base.Beef",             n = 1,  word = "beef", keep = 20 },
    { st = "hunting",     name = "Hunt Rabbit",               out = "Base.Rabbitmeat",       n = 1,  word = "rabbit", keep = 20 },
    { st = "hunting",     name = "Hunt Deer Hide",            out = "Base.DeerLeather_Fur",  n = 1,  word = "deer hide", keep = 5 },
    { st = "hunting",     name = "Hunt Bones",                out = "Base.AnimalBone",       n = 1,  word = "bones", keep = 20 },
    { st = "mechanical",  name = "Salvage Scrap Metal",       out = "Base.ScrapMetal",       n = 10, word = "scrap metal", keep = 200 },
    { st = "mechanical",  name = "Salvage Sheet Metal",       out = "Base.SmallSheetMetal",  n = 1,  word = "sheet metal", keep = 20 },
    { st = "mechanical",  name = "Salvage Engine Parts",      out = "Base.EngineParts",      n = 1,  word = "engine parts", keep = 20 },
    { st = "carpentry",   name = "Salvage Planks",            out = "Base.Plank",            n = 5,  word = "planks", keep = 100 },
    { st = "carpentry",   name = "Salvage Nails",             out = "Base.Nails",            n = 10, word = "nails", keep = 500 },
    { st = "electronics", name = "Salvage Batteries",         out = "Base.Battery",          n = 1,  word = "batteries", keep = 20 },
    { st = "electronics", name = "Salvage Electronics Scrap", out = "Base.ElectronicsScrap", n = 5,  word = "electronics scrap", keep = 50 },
    { st = "tailoring",   name = "Scavenge Thread",           out = "Base.Thread",           n = 5,  word = "thread", keep = 50 },
    { st = "tailoring",   name = "Scavenge Leather Strips",   out = "Base.LeatherStrips",    n = 5,  word = "leather strips", keep = 50 },
    { st = "tailoring",   name = "Scavenge Ripped Sheets",    out = "Base.RippedSheets",     n = 5,  word = "ripped sheets", keep = 50 },
    { st = "smithing",    name = "Smith Nails",               out = "Base.Nails",            n = 10, word = "nails", keep = 500 },
    { st = "smithing",    name = "Smith Metal Bars",          out = "Base.MetalBar",         n = 1,  word = "metal bars", keep = 20 },
    { st = "smithing",    name = "Smith Metal Pipes",         out = "Base.MetalPipe",        n = 1,  word = "metal pipes", keep = 20 },
}
for _, st in ipairs({ "chemistry", "science" }) do
    for _, l in ipairs(MED) do M.LINES[#M.LINES + 1] = { st = st, name = l.name, out = l.out, n = l.n, word = l.word, keep = l.keep } end
end

M.TRADE = { reloading = "Reloading", hunting = "Hunting", mechanical = "Mechanics", carpentry = "Carpentry",
    chemistry = "Medicine", science = "Science", electronics = "Electronics", tailoring = "Tailoring", smithing = "Smithing" }
-- her old job (NPC Crew's occupationName, lower case) fits a trade when it contains one of these
M.FIT = {
    reloading   = { "soldier", "security", "gun", "police", "military", "reloader" },
    hunting     = { "hunter", "trapper", "gamekeeper", "ranger", "wilderness", "scout" },
    mechanical  = { "mechanic", "machinist", "scrapper" },
    carpentry   = { "carpenter", "handyman", "building", "construction", "demolition" },
    chemistry   = { "nurse", "paramedic", "med student", "doctor", "pharmac", "chemist" },
    science     = { "nurse", "paramedic", "med student", "doctor", "scien", "chemist" },
    electronics = { "electrician", "lineman", "engineer" },
    tailoring   = { "tailor", "seamstress" },
    smithing    = { "smith", "machinist", "welder", "metalworker" },
}
M.PREFER = { reloading = { "5.56x45mm (Marz)", "7.62x51mm (Marz)" } }

-- what each pause code means: 63_CrewAutoJobs reads the codes, StatusText shows `text`, the report shows `word`
M.PAUSE = {
    workdone   = { text = "Done for today -- her work points are spent. More tomorrow.", word = "points spent" },
    workhungry = { text = "Too hungry to work -- she needs a meal first.", word = "too hungry" },
    worktired  = { text = "Too tired to work -- she needs sleep first.", word = "too tired" },
    workoff    = { text = "Crew work days are off (Empire menu).", word = "work days off" },
}
local NPC_WORD = { done = "shelves full", nomats = "no materials", unsure = "storage not loaded", nosite = "no base storage",
    noplan = "no standing order", norecipe = "line missing", cratego = "crate gone", unreach = "can't reach her crate" }

-- ---------- small helpers ----------
local function isFn(t, k) return type(t) == "table" and type(t[k]) == "function" end

local function hasAny(t)
    if type(t) ~= "table" then return false end
    for _ in pairs(t) do return true end
    return false
end

local function mpClient()
    local mp = false
    pcall(function() mp = isClient() == true end)
    return mp
end

local function clamp(v, lo, hi) if v < lo then return lo end if v > hi then return hi end return v end

local function fmt1(v)
    v = tonumber(v) or 0
    local r = floor(v * 10 + 0.5) / 10
    if r == floor(r) then return tostring(floor(r)) end
    return string.format("%.1f", r)
end

local function firstName(b, fallback)
    local nm = tostring((type(b) == "table" and b.fullname) or fallback or "?")
    return nm:match("^(%S+)") or nm
end

local function uidOf(b)
    local u = type(b) == "table" and (b.npcUid or b.id) or nil
    return u ~= nil and tostring(u) or nil
end

local function itemExists(ft)
    local ok, r = pcall(function()
        local sm = (getScriptManager and getScriptManager()) or (ScriptManager and ScriptManager.instance)
        return sm and sm:FindItem(ft)
    end)
    return ok and r ~= nil
end

local function halo(player, msg, good)
    pcall(function()
        local p = player or getSpecificPlayer(0)
        if not p then return end
        local c = good and HaloTextHelper.getColorGreen() or HaloTextHelper.getColorRed()
        HaloTextHelper.addTextWithArrow(p, msg, "[br/]", false, c)
    end)
end

local said = {}
local function sayOnce(key, line)
    if said[key] then return end
    said[key] = true
    print(TAG .. line)
end

local function Prod()
    local B = BanditsNPC
    return type(B) == "table" and type(B.Production) == "table" and B.Production or nil
end

local function stationOf(b)
    local P = Prod()
    local st = nil
    if isFn(P, "GetStationType") then pcall(function() st = P.GetStationType(b) end) end
    return type(st) == "string" and st or nil
end

-- game day (day 1 = the world's first day, counted from midnight) and the time of day, or nil
function M.today()
    local w, t = nil, nil
    pcall(function()
        local gt = getGameTime()
        w = gt:getWorldAgeHours()
        t = gt:getTimeOfDay()
    end)
    if type(w) ~= "number" or type(t) ~= "number" then return nil end
    return floor((w - t) / 24 + 0.5) + 1, t
end

-- ---------- saved state ----------
local function store()
    local d = nil
    pcall(function() d = ModData.getOrCreate(STORE) end)
    if type(d) ~= "table" then return nil end
    if type(d.members) ~= "table" then d.members = {} end
    if type(d.known) ~= "table" then d.known = {} end
    return d
end
function M.state() return store() end

function M.isOn()
    local d = store()
    return not (d and d.on == false)
end

function M.ready()
    local P = Prod()
    return not mpClient() and isFn(P, "PickNext") and isFn(P, "TakeInputs") and M._gate == true
end

-- ---------- the registry: which recipe lines are work lines ----------
-- REG[station][name] = { rate, word, ammo }; built at load from M.LINES and 62's LINES
local REG = {}
M.REG = REG

local function register(st, name, word, ammo)
    local rate = tonumber(CFG.RATES[name])
    if not rate or rate <= 0 then return false end
    REG[st] = REG[st] or {}
    REG[st][name] = { rate = rate, word = word, ammo = ammo == true }
    return true
end

local function recipeOf(st, name)
    local P = Prod()
    local r = nil
    if isFn(P, "RecipeByName") then pcall(function() r = P.RecipeByName(st, name) end) end
    return type(r) == "table" and r or nil
end

-- a work line: registered, and its recipe (as NPC Crew holds it now) takes no materials
local function lineOf(st, name, r)
    local reg = type(st) == "string" and REG[st] or nil
    local line = reg and type(name) == "string" and reg[name] or nil
    if not line then return nil end
    r = r or recipeOf(st, name)
    if not r or hasAny(r.inputs) then return nil end
    return line, r
end

function M.isWorkLine(st, name) return lineOf(st, name) ~= nil end

-- the default "keep N" of a work line (M.LINES), or nil
function M.keepOf(st, name)
    for _, l in ipairs(M.LINES) do if l.st == st and l.name == name then return l.keep end end
    return nil
end
function M.preferred(st) return M.PREFER[st] end

local function batchOf(r, qty)
    local P = Prod()
    local n = nil
    if isFn(P, "BatchOf") then pcall(function() n = tonumber(P.BatchOf(r, qty or 1)) end) end
    return n or math.max(1, floor((tonumber(r.outCount) or 1) * (qty or 1) + 0.5))
end

-- points one batch of qty costs
local function costOf(line, r, qty) return batchOf(r, qty or 1) * 10 / line.rate end
M.costOf = costOf

-- ---------- wellbeing ----------
local function needsOf(b)
    local n = type(b.needs) == "table" and b.needs or {}
    local out = {}
    for _, k in ipairs({ "hunger", "thirst", "fatigue", "boredom", "hygiene" }) do
        out[k] = clamp(tonumber(n[k]) or 0, 0, 100)
    end
    return out
end

local function ownBed(b)
    local Base = BanditsNPC and BanditsNPC.Base
    local s = nil
    if isFn(Base, "HandState") then pcall(function() s = Base.HandState(b, "bed") end) end   -- Base.lua:1943
    return s == "home" or s == "fallback"
end

local function isHurt(b, z)
    if b.downed then return true end
    local hurt = false
    if z then
        pcall(function()
            local maxH = tonumber(b.health)
            local h = tonumber(z:getHealth())
            if maxH and maxH > 0 and h then hurt = h / maxH < CFG.HURT_RATIO end
        end)
    end
    return hurt
end

local function recentLoss(d, today)
    local l = d and d.loss
    return type(l) == "table" and today ~= nil and (today - (tonumber(l.day) or -99)) < CFG.LOSS_DAYS
end

-- one reading: wellbeing (clamped), the needs, hurt, own bed, recent loss. noLoss: leave the loss out (the hourly
-- samples; the daily grant takes the loss as it stands then)
local function reading(b, z, d, today, noLoss)
    local nd = needsOf(b)
    local score = 0
    for k, w in pairs(CFG.NEED_WEIGHTS) do score = score + w * (1 - (nd[k] or 0) / 100) end
    local wb = CFG.WB_FLOOR + CFG.WB_NEEDS * score
    local bed = ownBed(b)
    if bed then wb = wb + CFG.BED_BONUS end
    wb = wb + clamp(tonumber(b.affinity) or 0, 0, 100) / 100 * CFG.AFFINITY_BONUS
    local hurt = isHurt(b, z)
    if hurt then wb = wb - CFG.HURT_MALUS end
    local loss = recentLoss(d, today)
    if loss and not noLoss then wb = wb - CFG.LOSS_MALUS end
    return clamp(wb, CFG.WB_MIN, CFG.WB_MAX), nd, hurt, bed, loss
end

-- why, in plain words: fed / rested always, then what is wrong
local function wordsOf(nd, hurt, bed, loss, short)
    local w = {}
    w[#w + 1] = (nd.hunger >= CFG.STARVING and "starving") or (nd.hunger >= CFG.WORD_HUNGRY and "hungry") or "fed"
    w[#w + 1] = (nd.fatigue >= CFG.EXHAUSTED and "exhausted") or (nd.fatigue >= CFG.WORD_TIRED and "tired") or "rested"
    if nd.thirst >= CFG.STARVING then w[#w + 1] = "parched" elseif nd.thirst >= CFG.WORD_THIRSTY then w[#w + 1] = "thirsty" end
    if nd.boredom >= CFG.WORD_BORED then w[#w + 1] = "bored" end
    if nd.hygiene >= CFG.WORD_DIRTY then w[#w + 1] = "dirty" end
    if hurt then w[#w + 1] = "hurt" end
    if not bed then w[#w + 1] = "no bed" elseif not short then w[#w + 1] = "own bed" end
    if loss then w[#w + 1] = "lost a crew mate" end
    return table.concat(w, ", ")
end

-- the reason she does no work at all right now, or nil
local function offWhy(nd)
    if nd.hunger >= CFG.STARVING then return "starving" end
    if nd.thirst >= CFG.STARVING then return "parched" end
    if nd.fatigue >= CFG.EXHAUSTED then return "exhausted" end
    return nil
end

-- her wellbeing now (0.2-1.2), its reasons in words, and the reason she can do no work at all (or nil), for the window
function M.wellbeing(b, z)
    local d = store()
    local wb, nd, hurt, bed, loss = reading(b, z, d, M.today())
    return wb, wordsOf(nd, hurt, bed, loss, false), offWhy(nd), nd, hurt
end
M.NPC_WORD = NPC_WORD

-- ---------- skill ----------
local function fits(b, st)
    local occ = string.lower(tostring(type(b) == "table" and b.occupationName or ""))
    for _, kw in ipairs(M.FIT[st] or {}) do
        if occ:find(kw, 1, true) then return true end
    end
    return false
end

local function skillRec(m, b, st)
    if type(m.sk) ~= "table" then m.sk = {} end
    local s = m.sk[st]
    if type(s) ~= "table" then
        s = { lv = fits(b, st) and CFG.SKILL_FIT or CFG.SKILL_START, d = 0 }
        m.sk[st] = s
    end
    return s
end

function M.skillFactor(lv) return CFG.SKILL_BASE + CFG.SKILL_STEP * (tonumber(lv) or 1) end

-- ---------- the daily grant ----------
local function benchOf(b)
    local P = Prod()
    local t = nil
    if isFn(P, "StationTier") then pcall(function() t = tonumber(P.StationTier(b)) end) end   -- Production.lua:7915
    t = t and clamp(floor(t), 1, #CFG.BENCH) or 1
    return t, CFG.BENCH[t] or 1
end

local function grant(d, m, b, z, today)
    local st = stationOf(b) or m.st
    if st then m.st = st end
    -- a day she worked since the last grant counts once toward her next level
    if st and type(m.worked) == "number" and m.worked > (tonumber(m.skDay) or -1) then
        m.skDay = m.worked
        local s = skillRec(m, b, m.wst or st)
        s.d = (tonumber(s.d) or 0) + 1
        if s.lv < CFG.SKILL_MAX and s.d >= s.lv * CFG.DAYS_PER_LEVEL then
            s.lv, s.d = s.lv + 1, 0
            print(TAG .. tostring(b.fullname or m.name) .. "'s " .. string.lower(M.TRADE[m.wst or st] or (m.wst or st))
                .. " rose to level " .. s.lv)
        end
    end
    local lv = st and skillRec(m, b, st).lv or CFG.SKILL_START
    local wbNow, nd, hurt, bed, loss = reading(b, z, d, today)
    local wb = wbNow
    local smp = m.smp
    if type(smp) == "table" and smp.day == today - 1 and (tonumber(smp.n) or 0) > 0 then
        wb = clamp(smp.sum / smp.n - (loss and CFG.LOSS_MALUS or 0), CFG.WB_MIN, CFG.WB_MAX)
    end
    m.smp = { day = today, sum = 0, n = 0 }
    local tier, bench = benchOf(b)
    local pts = CFG.BASE * M.skillFactor(lv) * wb * bench
    local off = offWhy(nd)
    if off then pts = 0 end
    m.bal = clamp(tonumber(m.bal) or 0, -CFG.CARRY_CAP, CFG.CARRY_CAP) + pts
    m.pts, m.wb, m.lv, m.tier, m.off, m.day = pts, wb, lv, tier, off, today
    m.why = wordsOf(nd, hurt, bed, loss, true)
    m.whyLong = wordsOf(nd, hurt, bed, loss, false)
    m.made = {}
    m.hurt = hurt
end

-- her record (created when create ~= false), with today's points granted
local function member(b, z, create)
    local d = store()
    local uid = uidOf(b)
    if not (d and uid) then return nil end
    local m = d.members[uid]
    if type(m) ~= "table" then
        if create == false then return nil end
        m = { bal = 0, sk = {}, made = {}, rep = {} }
        d.members[uid] = m
    end
    m.name = tostring(b.fullname or m.name or uid)
    local today = M.today()
    if today and m.day ~= today then grant(d, m, b, z, today) end
    return m, d, today
end
M.member = member

-- ---------- 1. the lines ----------
-- Returns added, missing, already -- or nil, why. Same rules as 62_CrewReloader.install.
function M.install()
    local B = BanditsNPC
    local P = Prod()
    if type(P) ~= "table" or type(P.Recipes) ~= "table" then return nil, "NPC Crew isn't running" end
    if mpClient() then return nil, "multiplayer: the server's recipe list rules, no work lines added" end
    local E = B.Editor
    if type(E) == "table" and E._builtin ~= nil then
        return nil, "NPC Crew's recipe catalogue was already taken (loaded after game boot?), no work lines added"
    end
    local added, missing, already = 0, 0, 0
    M.names = {}
    for _, l in ipairs(M.LINES) do
        local list = P.Recipes[l.st]
        if type(list) == "table" then
            local have = false
            for i = 1, #list do
                local r = list[i]
                if type(r) == "table" and r.name == l.name then have = true; break end
            end
            if not itemExists(l.out) then
                missing = missing + 1
            elseif have then
                already = already + 1
                M.names[#M.names + 1] = l.st .. "|" .. l.name
            else
                list[#list + 1] = { name = l.name, inputs = {}, output = l.out, outCount = l.n, time = 1, minTier = 1 }
                added = added + 1
                M.names[#M.names + 1] = l.st .. "|" .. l.name
            end
        else
            missing = missing + 1
        end
    end
    if added > 0 and isFn(P, "InvalidatePlanRows") then pcall(P.InvalidatePlanRows) end
    return added, missing, already
end

function M.registerAll()
    for k in pairs(REG) do REG[k] = nil end
    local n = 0
    for _, l in ipairs(M.LINES) do if register(l.st, l.name, l.word, false) then n = n + 1 end end
    local R = EmpireCrewReloader
    if type(R) == "table" and type(R.LINES) == "table" then
        for _, l in ipairs(R.LINES) do
            local word = tostring(l.name):gsub(" %(Marz%)$", "")
            if register(R.STATION or "reloading", l.name, word, true) then n = n + 1 end
        end
    end
    return n
end

-- ---------- 2. the gate: PickNext, TakeInputs, Start, StatusText ----------
-- why she may not work at all right now, or nil
local function blockCode(b, m)
    if not M.isOn() then return "workoff" end
    local nd = needsOf(b)
    if nd.hunger >= CFG.STARVING or nd.thirst >= CFG.STARVING then return "workhungry" end
    if nd.fatigue >= CFG.EXHAUSTED then return "worktired" end
    return nil
end

-- any hidden line still under its target (or unknown) -> true
local function hiddenOpen(P, zombie, st, hidden)
    local site = nil
    pcall(function()
        local Hl = BanditsNPC.Haul
        site = Hl and Hl.FindSite and Hl.FindSite(zombie, 60) or nil
    end)
    if not (site and isFn(P, "StockOf")) then return true end
    for i = 1, #hidden do
        local e = hidden[i]
        local r = recipeOf(st, e.name)
        if r then
            local ok, have, unsure = pcall(P.StockOf, site, r.output, zombie)
            if not ok or unsure or (tonumber(have) or 0) < (tonumber(e.target) or 0) then return true end
        end
    end
    return false
end

function M.wrapPick(orig)
    local function pick(zombie, brain, ...)
        if M._inPick or type(brain) ~= "table" or type(brain.prodPlan) ~= "table" or #brain.prodPlan == 0 then
            return orig(zombie, brain, ...)
        end
        local plan = brain.prodPlan
        local st = stationOf(brain)
        if not (st and REG[st]) then return orig(zombie, brain, ...) end
        local work, lines = {}, {}
        for i = 1, #plan do
            local e = plan[i]
            if type(e) == "table" then
                local line, r = lineOf(st, e.name)
                if line then work[#work + 1] = e; lines[e] = { line = line, r = r } end
            end
        end
        if #work == 0 then return orig(zombie, brain, ...) end
        local m = member(brain, zombie)
        local code = blockCode(brain, m)
        -- taking turns: the line after the last one she made comes first
        local start = 1
        local last = m and m.last
        for k = 1, #work do if work[k].name == last then start = k + 1 end end
        local view, hidden, wi = {}, {}, 0
        local bal = m and tonumber(m.bal) or 0
        for i = 1, #plan do
            local e = plan[i]
            if type(e) == "table" and lines[e] then
                local w = work[((start - 1 + wi) % #work) + 1]
                wi = wi + 1
                local L = lines[w]
                if not code and costOf(L.line, L.r, 1) <= bal + EPS then view[#view + 1] = w else hidden[#hidden + 1] = w end
            else
                view[#view + 1] = e
            end
        end
        local r1, r2, r3, r4 = nil, nil, nil, nil
        if #view > 0 then
            M._inPick = true
            brain.prodPlan = view
            local ok
            ok, r1, r2, r3, r4 = pcall(orig, zombie, brain, ...)
            brain.prodPlan = plan
            M._inPick = false
            if not ok then error(r1) end
            if r1 then return r1, r2, r3, r4 end
        else
            r2 = "done"
        end
        if #hidden > 0 and (r2 == "done" or r2 == "nomats" or r2 == "noplan" or r2 == "norecipe")
           and hiddenOpen(Prod(), zombie, st, hidden) then
            r2 = code or "workdone"
        end
        if m then m.pause = r2 end
        return nil, r2
    end
    return pick
end

-- a work-line batch whose charge just started: its cost comes off her points
function M.charge(brain, job)
    if type(job) ~= "table" or hasAny(job.inputs) then return false end
    local st = stationOf(brain)
    local reg = st and REG[st]
    local line = reg and reg[job.name]
    if not line then return false end
    local m, _, today = member(brain, nil)
    if not m then return false end
    local count = tonumber(job.count) or 1
    m.bal = (tonumber(m.bal) or 0) - count * 10 / line.rate
    m.made = type(m.made) == "table" and m.made or {}
    m.made[job.name] = (m.made[job.name] or 0) + count
    m.rep = type(m.rep) == "table" and m.rep or {}
    m.rep[job.name] = (m.rep[job.name] or 0) + count
    m.last, m.worked, m.wst, m.pause = job.name, today, st, nil
    return true
end

function M.wrapTake(orig)
    local function take(zombie, brain, ...)
        local job = type(brain) == "table" and brain.prodJob or nil
        local waiting = type(job) == "table" and job.finishHour == nil
        local r1, r2, r3, r4 = orig(zombie, brain, ...)
        if waiting and job.finishHour ~= nil then
            local ok, err = pcall(M.charge, brain, job)
            if not ok then sayOnce("charge", "could not count a batch: " .. tostring(err)) end
            -- every batch that starts (work line or material line) goes into the crew economy's books (76_CrewEconomy)
            local Ec = EmpireCrewEconomy
            if type(Ec) == "table" and type(Ec.noteJob) == "function" then
                local ok2, err2 = pcall(Ec.noteJob, brain, job, stationOf(brain), zombie)
                if not ok2 then sayOnce("econ", "could not book a batch for the crew economy: " .. tostring(err2)) end
            end
        end
        return r1, r2, r3, r4
    end
    return take
end

function M.wrapStart(orig)
    local function start(zombie, stationType, recipe, qty, ...)
        local line = type(recipe) == "table" and lineOf(stationType, recipe.name, recipe) or nil
        if line then
            local b = nil
            pcall(function() b = BanditBrain.Get(zombie) end)
            if type(b) == "table" then
                if not M.isOn() then return false, "Crew work days are off -- turn them on in the Empire menu first." end
                local m = member(b, zombie)
                local per = costOf(line, recipe, 1)
                local can = floor(((m and tonumber(m.bal)) or 0) / per + EPS)
                if can < 1 then
                    return false, firstName(b) .. " has no work points left today (" .. fmt1(m and m.bal) .. " of "
                        .. fmt1(per) .. " needed). More tomorrow."
                end
                qty = math.min(math.max(1, floor(tonumber(qty) or 1)), can)
            end
        end
        return orig(zombie, stationType, recipe, qty, ...)
    end
    return start
end

function M.wrapStatus(orig)
    local function status(brain, ...)
        local p = type(brain) == "table" and M.PAUSE[brain.prodPause or ""] or nil
        if p and brain.prodAuto and not (brain.prodJob and brain.prodJob ~= false) and not brain.prodDrop
           and type(brain.program) == "table" and brain.program.name == "NPCWork" then
            return p.text
        end
        return orig(brain, ...)
    end
    return status
end

-- wraps each Production function once (a second load finds its own wrapper and leaves it)
function M.installGate()
    local P = Prod()
    if mpClient() then return false, "multiplayer" end
    if not (isFn(P, "PickNext") and isFn(P, "TakeInputs")) then return false, "NPC Crew has no PickNext / TakeInputs" end
    M._w = M._w or {}
    local function wrap(name, maker)
        if not isFn(P, name) then return end
        if M._w[name] and P[name] == M._w[name] then return end
        local w = maker(P[name])
        M._w[name] = w
        P[name] = w
    end
    wrap("PickNext", M.wrapPick)
    wrap("TakeInputs", M.wrapTake)
    wrap("Start", M.wrapStart)
    wrap("StatusText", M.wrapStatus)
    M._gate = true
    return true
end

-- the gate could not be installed: work lines would make goods for free, so every one is put out of reach
local function failClosed(why)
    local P = Prod()
    local n = 0
    for st, reg in pairs(REG) do
        local list = type(P) == "table" and type(P.Recipes) == "table" and P.Recipes[st] or nil
        for _, r in ipairs(type(list) == "table" and list or {}) do
            if type(r) == "table" and reg[r.name] and not hasAny(r.inputs) then r.minTier = 99; n = n + 1 end
        end
    end
    if n > 0 then print(TAG .. "no work-point gate (" .. tostring(why) .. "): " .. n .. " work lines blocked") end
end

-- ---------- 4. the one-time switch ----------
local function planIndex(plan, name)
    for i = 1, #plan do if type(plan[i]) == "table" and plan[i].name == name then return i end end
    return nil
end

-- puts `name` (keep `target`) at plan position `pos`; returns true, or false + why
local function putAt(P, z, b, name, target, pos)
    local plan = P.Plan(b)
    local i = planIndex(plan, name)
    if not i then
        if not P.SetPlanTarget(z, name, target) then return false, "her standing order is full or NPC Crew refused" end
        plan = P.Plan(b)
        i = planIndex(plan, name)
        if not i then return false, "the line did not appear" end
    elseif (tonumber(plan[i].target) or 0) < target then
        P.SetPlanTarget(z, name, target)
    end
    while i > pos do
        if not P.MovePlanItem(z, i, -1) then break end
        i = i - 1
    end
    return true
end

function M.migrateOne(z, b)
    local P = Prod()
    if not (isFn(P, "Plan") and isFn(P, "SetPlanTarget") and isFn(P, "MovePlanItem")) then return nil, "NPC Crew's plan calls are missing" end
    local st = stationOf(b)
    if not (st and REG[st]) then return true, nil end   -- no work lines for her trade (or no bench): nothing to change
    local tier = 1
    pcall(function() tier = tonumber(P.StationTier(b)) or 1 end)
    local want = {}
    if st == "reloading" then
        for _, w in ipairs(CFG.RELOADER_FIRST) do want[#want + 1] = { name = w.name, target = w.target } end
    else
        for _, l in ipairs(M.LINES) do
            local r = (l.st == st) and recipeOf(st, l.name) or nil
            if r and lineOf(st, l.name, r) and (tonumber(r.minTier) or 1) <= tier and #want < CFG.MIGRATE_LINES then
                want[#want + 1] = { name = l.name, target = l.keep or math.max(4, math.min(60, batchOf(r, 1) * 4)) }
            end
        end
    end
    local done, notes = {}, {}
    for _, w in ipairs(want) do
        if not recipeOf(st, w.name) then
            notes[#notes + 1] = w.name .. " is not in this game"
        else
            local ok, why = putAt(P, z, b, w.name, w.target, #done + 1)
            if ok then done[#done + 1] = w.name .. " keep " .. w.target else notes[#notes + 1] = w.name .. ": " .. tostring(why) end
        end
    end
    local line = tostring(b.fullname or uidOf(b)) .. " (" .. string.lower(M.TRADE[st] or st) .. "): "
        .. (#done > 0 and ("work lines first in her standing order: " .. table.concat(done, ", ")) or "no work line added")
        .. (#notes > 0 and (" (" .. table.concat(notes, "; ") .. ")") or "")
    print(TAG .. "one-time switch: " .. line)
    if #done > 0 then
        pcall(function() BanditsNPC.Persistence.RecordSoon(z, "empirecrewwork") end)   -- Persistence.lua:10615
    end
    return true, line
end

-- ---------- 5. the report ----------
local function madeText(st, made)
    local parts, keys = {}, {}
    local reg = st and REG[st] or {}
    for name, n in pairs(made or {}) do
        if (tonumber(n) or 0) > 0 then
            local line = reg[name]
            local word = line and line.word or name
            local at = #keys + 1                       -- by line name, so the line reads the same every day
            for i = 1, #keys do if name < keys[i] then at = i; break end end
            table.insert(keys, at, name)
            table.insert(parts, at, (line and line.ammo) and (n .. " x " .. word) or (n .. " " .. word))
        end
    end
    return table.concat(parts, ", ")
end

-- the console line part for one worker
local function reportPart(m)
    local made = madeText(m.wst or m.st, m.rep)
    local nm = (tostring(m.name or "?")):match("^(%S+)") or "?"
    if made ~= "" then
        return nm .. " " .. made .. " (skill " .. tostring(m.lv or CFG.SKILL_START) .. ", " .. tostring(m.why or "") .. ")", nm .. " " .. made
    end
    local why = m.off or (M.PAUSE[m.pause or ""] and M.PAUSE[m.pause].word) or NPC_WORD[m.pause or ""] or "no batch started"
    return nm .. " 0 (" .. why .. ")", nm .. " 0 (" .. why .. ")"
end

-- the daily line per base and one halo; returns the lines
function M.report(player)
    local d = store()
    local today = M.today()
    if not (d and today) then return {} end
    local byBase, order = {}, {}
    for uid, m in pairs(d.members) do
        if type(m) == "table" and (m.seen == today or hasAny(m.rep)) then
            local bk = m.base or "?"
            if not byBase[bk] then byBase[bk] = { long = {}, short = {}, names = {} }; order[#order + 1] = bk end
            local g = byBase[bk]
            -- by name, so the line reads the same every day
            local nm = tostring(m.name or uid)
            local at = #g.names + 1
            for i = 1, #g.names do if nm < g.names[i] then at = i; break end end
            local long, short = reportPart(m)
            table.insert(g.names, at, nm); table.insert(g.long, at, long); table.insert(g.short, at, short)
            m.rep = {}
        end
    end
    local out, halos = {}, {}
    for _, bk in ipairs(order) do
        local g = byBase[bk]
        local where = (#order > 1) and (" at " .. bk) or ""
        out[#out + 1] = "Crew day " .. today .. where .. ": " .. table.concat(g.long, "; ")
        halos[#halos + 1] = table.concat(g.short, "; ")
        print(TAG .. out[#out])
    end
    d.reported = today
    if #halos > 0 then halo(player, "Crew day " .. today .. ": " .. table.concat(halos, "; "), true) end
    return out
end

-- ---------- the hourly pass ----------
local function liveBrain(e)
    local b = nil
    if e.zombie then pcall(function() b = BanditBrain.Get(e.zombie) end) end
    if type(b) ~= "table" then b = e.brain end
    return type(b) == "table" and b or nil
end

local function baseKey(z)
    local k = nil
    pcall(function()
        local site, at = BanditsNPC.AtBase(z)
        if at and type(site) == "table" then
            k = BanditsNPC.BeaconRegistry.KeyFor(site.x, site.y, site.z or 0)
        end
    end)
    return type(k) == "string" and k or nil
end

-- a crew member we knew is now a brainless roster stone: died (stone says so, or she was hurt at the last look) or dismissed
local function lossCheck(d, today, seen)
    local roster = nil
    pcall(function()
        local RS = BanditsNPC.RosterStore
        roster = (RS and RS.Store and RS.Store()) or ModData.getOrCreate("TrueCompanionsRoster")
    end)
    if type(roster) ~= "table" then return end
    for uid, k in pairs(d.known) do
        if not seen[uid] then
            local e = roster[uid]
            if type(e) == "table" and e.dismissed and type(e.brain) ~= "table" then
                if e.died == true or (type(k) == "table" and k.hurt) then
                    d.loss = { day = today, name = type(k) == "table" and k.name or uid }
                    print(TAG .. "crew death: " .. tostring(d.loss.name) .. " -- the crew's wellbeing is lower for "
                        .. CFG.LOSS_DAYS .. " days")
                end
                d.known[uid] = nil
                d.members[uid] = nil
            end
        end
    end
end

function M.tick(player)
    if not (M.ready() and M.isOn()) then return end
    local d = store()
    local today, hour = M.today()
    if not (d and today) then return end
    local Q = BanditsNPC.Squad
    if not isFn(Q, "Collect") then return end
    local entries = {}
    pcall(function() entries = Q.Collect(nil) or {} end)
    local first = d.mig == nil
    if first then d.mig = { todo = {} } end
    local seen = {}
    for i = 1, #entries do
        local e = entries[i]
        local b = liveBrain(e)
        local uid = b and uidOf(b) or nil
        if uid then
            seen[uid] = true
            if first then d.mig.todo[uid] = true end
            local z = (e.zombie and not e.away) and e.zombie or nil
            local st = stationOf(b)
            local k = type(d.known[uid]) == "table" and d.known[uid] or {}
            d.known[uid] = k
            k.name = tostring(b.fullname or e.name or uid)
            if z and st and REG[st] then
                local m = member(b, z)
                if m then
                    local wb, _, hurt = reading(b, z, d, today, true)
                    if type(m.smp) ~= "table" or m.smp.day ~= today then m.smp = { day = today, sum = 0, n = 0 } end
                    m.smp.sum, m.smp.n = m.smp.sum + wb, m.smp.n + 1
                    m.seen, m.st, m.hurt = today, st, hurt
                    m.base = baseKey(z) or m.base
                    k.hurt = hurt or b.downed == true
                end
            elseif z then
                k.hurt = isHurt(b, z)
            end
            if z and d.mig.todo[uid] then
                local ok, res = pcall(M.migrateOne, z, b)
                if ok and res then
                    d.mig.todo[uid] = nil
                elseif not ok then
                    sayOnce("mig|" .. uid, "one-time switch for " .. k.name .. " failed: " .. tostring(res))
                end
            end
        end
    end
    lossCheck(d, today, seen)
    if hour and hour + EPS >= CFG.REPORT_HOUR and d.reported ~= today then M.report(player) end
end

-- ---------- on / off ----------
function M.setOn(on)
    on = on and true or false
    local d = store()
    if d then d.on = on end
    print(TAG .. "crew work days " .. (on and "on" or "off (work lines hidden: no free goods)"))
    return on
end

function M.toggle(player)
    local on = M.setOn(not M.isOn())
    halo(player, on and "Crew work days: on" or "Crew work days: off", on)
    return on
end

-- ---------- rows (the console fallback of the window) ----------
-- one row per worker we have a record of, by name
function M.rows()
    local d = store()
    local today = M.today()
    local rows = {}
    if not d then return rows end
    for uid, m in pairs(d.members) do
        if type(m) == "table" then
            local st = m.st
            local s = type(m.sk) == "table" and st and m.sk[st] or nil
            local lv = (type(s) == "table" and s.lv) or m.lv or CFG.SKILL_START
            local status = (M.PAUSE[m.pause or ""] and M.PAUSE[m.pause].word) or NPC_WORD[m.pause or ""] or "working"
            if m.off then status = "no work today (" .. m.off .. ")" end
            if not M.isOn() then status = M.PAUSE.workoff.word end
            local row = {
                uid = uid, name = tostring(m.name or uid), trade = M.TRADE[st or ""] or tostring(st or "no bench"),
                skill = lv, skillDays = (type(s) == "table" and tonumber(s.d) or 0), skillNeed = lv * CFG.DAYS_PER_LEVEL,
                tier = m.tier or 1, points = m.pts or 0, left = m.bal or 0, wellbeing = m.wb or 0,
                why = m.whyLong or m.why or "", made = madeText(m.wst or st, m.made), status = status,
                fresh = m.day == today,
            }
            local at = #rows + 1
            for i = 1, #rows do if row.name < rows[i].name then at = i; break end end
            table.insert(rows, at, row)
        end
    end
    return rows
end

-- The window is 76_CrewEconomy's (Workers | Economy). Without it, the rows go to the console.
function M.openReport(player)
    local Ec = EmpireCrewEconomy
    if type(Ec) == "table" and type(Ec.open) == "function" then
        local ok, res = pcall(Ec.open, player)
        if ok and res then return true end
        if not ok then print(TAG .. "could not open the Crew economy window: " .. tostring(res)) end
    end
    for _, r in ipairs(M.rows()) do
        print(TAG .. r.name .. ": " .. r.trade .. ", skill " .. r.skill .. ", " .. fmt1(r.points) .. " points ("
            .. fmt1(r.left) .. " left), wellbeing " .. floor(r.wellbeing * 100 + 0.5) .. "% (" .. r.why .. "), " .. r.status)
    end
    return false
end
M.fmt1 = fmt1

-- ---------- load ----------
local added, missing, already = M.install()
M.added = added
local nReg = M.registerAll()
local gateOk, gateWhy = false, nil
if not mpClient() then
    local ok, res, why = pcall(M.installGate)
    gateOk, gateWhy = ok and res == true, ok and why or res
    if not gateOk then failClosed(gateWhy) end
end
if not M._hooked and type(Events) == "table" then
    M._hooked = true
    pcall(function() Events.EveryHours.Add(function()
        local ok, err = pcall(M.tick, nil)
        if not ok then sayOnce("tick|" .. tostring(err), "hourly pass error: " .. tostring(err)) end
    end) end)
    pcall(function() Events.OnGameStart.Add(function()
        for k in pairs(said) do said[k] = nil end
        M.registerAll()
    end) end)
end
if type(added) == "number" then
    print(string.format("[EmpireQoL] Crew work days: added %d work lines (%d not in this game, %d already there); %d work lines"
        .. " on daily work points%s", added, missing, already, nReg, gateOk and "" or (" -- NOT gated: " .. tostring(gateWhy))))
else
    print("[EmpireQoL] Crew work days: " .. tostring(missing))
end
