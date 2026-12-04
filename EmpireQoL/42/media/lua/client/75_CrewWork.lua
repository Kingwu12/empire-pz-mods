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
--      With pipelines off, materials in base storage are never used by these lines (6 changes that); her "keep N in
--      stock" target still stops her.
--   4. ONE-TIME SWITCH (ModData flag). The crew of the save when this first runs: a reloader gets "5.56x45mm (Marz)"
--      keep 2000 and "7.62x51mm (Marz)" keep 1000 at the TOP of her standing order (her other lines stay after); every
--      other covered-trade worker gets her trade's first two work lines in front. Each change is one console line.
--   5. REPORT. At 20:00 one console line per base and one halo: "Crew day 52: Mia 40 x 5.56x45mm (skill 3, fed,
--      rested); Charles 3 venison (skill 3, fed, rested); Noah 0 (starving)". EmpireCrewWork.openReport(player) opens the
--      Crew economy window (76_CrewEconomy: workers, jobs, standing orders, food in vs goods out); without it the rows
--      (rows(): trade, skill, points today, wellbeing and why, made today, status) go to the console.
--   6. PIPELINES (Empire menu "Crew pipelines", saved, default ON; OFF = every line exactly as in 1-5). Makers (chemist,
--      smith, reloader, the carpenter's Cut Planks) take their inputs from base storage per batch, on top of work points;
--      short of an input she runs her trade's fallback line and her status says what is short ("short of nitre (needs
--      15, base has 4)"). Scavengers (mechanic, electronics, tailoring, carpenter salvage, medicine scavenge) still bring
--      goods from nothing at the full rate, roll once a day for a rare find, and on top break junk in base storage down
--      (a bonus worth up to half their day's points, not taken from their runs). The mechanic's run is a car salvage
--      run: 1-2 real car parts per 10 points on top. The smith's Cut Small Sheets and the carpenter's Cut Planks are
--      added to her lines only while the base has their input. A sorter or farmer on duty feeds spare seeds to Ammo
--      Maker's bird feeders and dung to its nitre beds, hourly, and brings the droppings and nitre back. Never touched:
--      the player's inventory, weapons, ammo, gun parts, food, medicine, seeds, keys, maps, favourites, containers
--      marked "Crew: never salvage from here".
--   API: EmpireCrewWork.ready(), isOn() / setOn(bool) (saved, default ON; OFF hides every work line: no free goods),
--   openReport(player), rows(), member(brain, zombie, create), wellbeing(brain, zombie), isWorkLine(station, name),
--   keepOf(station, name), preferred(station), costOf(line, recipe, qty), tick() (the hourly pass). Every batch that
--   starts is also handed to EmpireCrewEconomy.noteJob (76) for the economy's books (a pipeline batch with the items it
--   took). Pipelines (the contract the window reads, docs/CREW-WORK.md "Contract"): pipelinesOn(), setPipelines(bool),
--   togglePipelines(player), chainStatus(player), lineInputs(lineName), wanted(player), recentFinds(player).
--
-- DESIGN: a survivor community where each member's skill and morale set her daily output, facilities raise it and
--   everyone eats every day; settlers assigned to a post yield goods per day, scaled by how happy they are; mood and
--   skill change how fast work goes, and a work order says "make this until you have X". Pipelines: a work order
--   pulls its ingredients from the base's stockpile, and a worker short of them takes the next job she can do.
-- PERFORMANCE: lines are added once at load. Every game hour one pass over the crew (NPC Crew's Squad.Collect, a few
--   table reads per worker, one roster read for crew deaths). PickNext's wrapper costs one plan copy and one recipe
--   lookup per work line on NPC Crew's own 12 s scan; TakeInputs / Start / StatusText add a table lookup. Each base's
--   storage is read once a game hour, a slice per tick (about 4 ms; a tick handler that is on only while a read
--   runs); otherwise nothing per frame.
-- NOT VERIFIED in the engine: client files loading before OnGameBoot in 42.22 (the console line says if the lines went
--   missing); NPC Crew calling Production.* through the table every time (read in its source, Programs.lua:3313); a job
--   frozen with gunpowder before this update (it waits for its old materials); goods landing in the collection crate and
--   being filed by the crew sorter; crew death in single player (NPC Crew writes the same brainless roster stone for a
--   death and a dismissal, so a death is only counted when she was hurt or downed at the hour before, or the stone says
--   died). Pipelines (each in pcall, falls back or skips): InventoryItem setCurrentUses (else setUsedDelta) on a
--   partly used can or stack; getCurrentUses; getTeachedRecipes and getKnownRecipes:contains (a magazine is kept when
--   the check fails); isCustomName / getCustomPages (written notebooks kept); getCondition on car parts;
--   ItemTag.get(ResourceLocation.of(...)) and hasTag; getMetalValue; getFabricType / getNbrOfCoveredParts; Ammo
--   Maker's ModData lists of feeders, beds and electrolysis setups and their container types; IsoGridSquare
--   haveElectricity / hasGridPower; NPC Crew's Storage.MoveItem / ClaimedBins / Data / BinsFor / ResolveBin / AddressOf
--   (read in its source); a fallback batch picked from a one-line plan that is not her standing order;
--   OnFillWorldObjectContextMenu's container on the clicked objects.

EmpireCrewWork = EmpireCrewWork or {}
local M = EmpireCrewWork

local TAG = "[EmpireCrewWork] "
local STORE = "EmpireCrewWork"
local EPS = 1e-6
local floor = math.floor
-- a finite number, or nil (nil, a string, a table, an engine object, NaN and the infinities are not)
local function num(x)
    if type(x) ~= "number" or x ~= x or x == math.huge or x == -math.huge then return nil end
    return x
end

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
    WORD_TIRED = 50, WORD_BORED = 60, WORD_DIRTY = 60,   -- "hungry" / "thirsty": NPC Crew's eat point (needPoint)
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
        ["Salvage Scrap Metal"] = 20, ["Salvage Sheet Metal"] = 3, ["Salvage Engine Parts"] = 2, ["Salvage Screws"] = 15,
        -- carpenter
        ["Salvage Planks"] = 20, ["Salvage Nails"] = 50,
        -- medicine and science
        ["Scavenge Bandages"] = 10, ["Scavenge Painkillers"] = 2, ["Scavenge Antibiotics"] = 1, ["Scavenge Gunpowder"] = 3,
        -- electronics
        ["Salvage Batteries"] = 3, ["Salvage Electronics Scrap"] = 10, ["Salvage Electric Wire"] = 4,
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
    { st = "mechanical",  name = "Salvage Screws",            out = "Base.Screws",           n = 5,  word = "screws", keep = 100 },
    { st = "carpentry",   name = "Salvage Planks",            out = "Base.Plank",            n = 5,  word = "planks", keep = 100 },
    { st = "carpentry",   name = "Salvage Nails",             out = "Base.Nails",            n = 10, word = "nails", keep = 500 },
    { st = "electronics", name = "Salvage Batteries",         out = "Base.Battery",          n = 1,  word = "batteries", keep = 20 },
    { st = "electronics", name = "Salvage Electronics Scrap", out = "Base.ElectronicsScrap", n = 5,  word = "electronics scrap", keep = 50 },
    { st = "electronics", name = "Salvage Electric Wire",     out = "Base.ElectricWire",     n = 2,  word = "electric wire", keep = 40 },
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
    workdone   = { text = "Done for today -- work points are spent. More tomorrow.", word = "points spent" },
    workhungry = { text = "Too hungry to work -- needs a meal first.", word = "too hungry" },
    workthirsty = { text = "Too thirsty to work -- needs water first.", word = "too thirsty" },
    worktired  = { text = "Too tired to work -- needs sleep first.", word = "too tired" },
    workoff    = { text = "Crew work days are off (Empire menu).", word = "work days off" },
    workshort  = { text = "Short of materials -- the base has too little for these lines.", word = "short of materials" },
    -- 84_CrewHunger's hold (2 Dec 2026): past the eat point with food (water) to have, no new batch until they've had it
    workeat    = { text = "Eating before the next batch.", word = "eating first" },
    workdrink  = { text = "Drinking before the next batch.", word = "drinking first" },
}
local NPC_WORD = { done = "shelves full", nomats = "no materials", unsure = "storage not loaded", nosite = "no base storage",
    noplan = "no standing order", norecipe = "line missing", cratego = "crate gone", unreach = "can't reach the crate" }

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

-- (a pipeline-only line counts only while it may run: pipelines on and its items in this game)
function M.isWorkLine(st, name)
    local line = lineOf(st, name)
    return line ~= nil and not (line.only and not line.live)
end

-- the default "keep N" of a work line (M.LINES, then the pipeline lines), or nil
function M.keepOf(st, name)
    for _, l in ipairs(M.LINES) do if l.st == st and l.name == name then return l.keep end end
    for _, l in ipairs(M.PIPE_LINES or {}) do if l.st == st and l.name == name then return l.keep end end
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
-- samples; the daily grant takes the loss as it stands then). nd: needs to read instead of hers (81_CrewCatchUp: a day she
-- was away, her hunger and thirst as they would have been)
local function reading(b, z, d, today, noLoss, nd)
    nd = nd or needsOf(b)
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

-- NPC Crew's eat and drink point: the number Routine.MaybeStart sends a member to eat or drink at (Needs.GetCritical(),
-- else Needs.Critical, else 70; at most 40 while relaxing, shared/BanditsNPCRoutine.lua:685-695). "hungry" and "thirsty"
-- start there, so the word means "eats (drinks) now" (King, 2 Dec 2026: what the windows say must match what the crew
-- do; from 50 a well-fed member read "hungry" 3 hours in 10).
local function needPoint(b)
    local N, at = type(BanditsNPC) == "table" and BanditsNPC.Needs or nil, nil
    if isFn(N, "GetCritical") then pcall(function() at = tonumber(N.GetCritical()) end) end
    at = at or (type(N) == "table" and tonumber(N.Critical)) or 70
    if type(b) == "table" and type(b.program) == "table" and b.program.name == "NPCRelax" then at = math.min(at, 40) end
    return at
end
M.needPoint = needPoint

-- why, in plain words: fed / rested always, then what is wrong. at: her eat and drink point (needPoint)
local function wordsOf(nd, hurt, bed, loss, short, at)
    at = tonumber(at) or needPoint(nil)
    local w = {}
    w[#w + 1] = (nd.hunger >= CFG.STARVING and "starving") or (nd.hunger >= at and "hungry") or "fed"
    w[#w + 1] = (nd.fatigue >= CFG.EXHAUSTED and "exhausted") or (nd.fatigue >= CFG.WORD_TIRED and "tired") or "rested"
    if nd.thirst >= CFG.STARVING then w[#w + 1] = "parched" elseif nd.thirst >= at then w[#w + 1] = "thirsty" end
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
    return wb, wordsOf(nd, hurt, bed, loss, false, needPoint(b)), offWhy(nd), nd, hurt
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

-- one worked day toward her next level of a trade
local function growSkill(m, b, st)
    local s = skillRec(m, b, st)
    s.d = (tonumber(s.d) or 0) + 1
    if s.lv < CFG.SKILL_MAX and s.d >= s.lv * CFG.DAYS_PER_LEVEL then
        s.lv, s.d = s.lv + 1, 0
        print(TAG .. tostring(b.fullname or m.name) .. "'s " .. string.lower(M.TRADE[st] or st) .. " rose to level " .. s.lv)
    end
end

-- one day's points for her at her station st (her record is not changed): points, wellbeing, level, bench tier, the
-- reason she does no work at all (or nil), and the reading's needs, hurt, bed and loss. 81_CrewCatchUp prices the days
-- she was away with it, the same sum as the daily grant (ndOver: her needs on that day, as reading's nd).
local function dayPoints(d, m, b, z, today, st, ndOver)
    local lv = st and skillRec(m, b, st).lv or CFG.SKILL_START
    local wbNow, nd, hurt, bed, loss = reading(b, z, d, today, false, ndOver)
    local wb = wbNow
    local smp = m.smp
    if type(smp) == "table" and smp.day == today - 1 and (tonumber(smp.n) or 0) > 0 then
        wb = clamp(smp.sum / smp.n - (loss and CFG.LOSS_MALUS or 0), CFG.WB_MIN, CFG.WB_MAX)
    end
    local tier, bench = benchOf(b)
    -- pipelines: skill books of her trade she read before they were pulped count as levels (at most +5)
    local elv = lv
    if st and isFn(M, "pipelinesOn") and M.pipelinesOn() and isFn(M, "studyOf") then elv = lv + M.studyOf(m, st) end
    local pts = CFG.BASE * M.skillFactor(elv) * wb * bench
    local off = offWhy(nd)
    if off then pts = 0 end
    return pts, wb, lv, tier, off, nd, hurt, bed, loss
end

-- the days her points were granted (the last GRANTED_KEEP), so a day is paid once: by the grant or by 81_CrewCatchUp.
-- A record from before this list began counts every day up to its last grant as granted (gdFloor).
local GRANTED_KEEP = 12
local function noteGranted(m, today)
    if type(m.gd) ~= "table" then
        m.gd = {}
        if type(m.day) == "number" then m.gdFloor = m.day end
    end
    m.gd[#m.gd + 1] = today
    while #m.gd > GRANTED_KEEP do table.remove(m.gd, 1) end
end

local function grant(d, m, b, z, today)
    local st = stationOf(b) or m.st
    if st then m.st = st end
    -- a day she worked since the last grant counts once toward her next level
    if st and type(m.worked) == "number" and m.worked > (tonumber(m.skDay) or -1) then
        m.skDay = m.worked
        growSkill(m, b, m.wst or st)
    end
    local pts, wb, lv, tier, off, nd, hurt, bed, loss = dayPoints(d, m, b, z, today, st)
    m.smp = { day = today, sum = 0, n = 0 }
    noteGranted(m, today)
    m.bal = clamp(tonumber(m.bal) or 0, -CFG.CARRY_CAP, CFG.CARRY_CAP) + pts
    m.pts, m.wb, m.lv, m.tier, m.off, m.day = pts, wb, lv, tier, off, today
    m.why = wordsOf(nd, hurt, bed, loss, true, needPoint(b))
    m.whyLong = wordsOf(nd, hurt, bed, loss, false, needPoint(b))
    m.made = {}
    m.hurt = hurt
end

-- her record (created when create ~= false), with today's points granted -- unless peek (the crew window's row of a
-- member with no body: her missed days are settled by 81_CrewCatchUp when she is back, never granted meanwhile)
local function member(b, z, create, peek)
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
    if today and m.day ~= today and not peek then grant(d, m, b, z, today) end
    return m, d, today
end
M.member = member

-- =====================================================================================================================
-- ---------- 6. PIPELINES (1 Dec 2026): makers take real inputs from base storage ----------
-- King: "i think ammo making consumes paper type things right? and also if we have a pipeline with crew then we want
--   primer right?", "the ultimate idea is a good input and output type thing where theres reason we go out and keep
--   looting", then "most salvage trades should almost act like individual survivors and they go out and salvage ...
--   sometimes they find rare finds ... but yeah i like the idea of them breaking down things too", and "we have so much
--   steel sheet but a lot of crafting need small version of it". On scrapping cars: "if i do mark car for scrapping it
--   wouldve just being faster myself... think about the game design". Design and numbers: docs/CREW-WORK.md.
-- =====================================================================================================================
do
local PC = {
    SEED_RESERVE = 20,   -- seeds kept per crop for sowing (a seed packet counts as SEED_PACKET)
    SEED_PACKET = 5,     -- vanilla 42.22.2 OpenPacketOfSeeds: a packet opens into 5 seeds (recipes_farming.txt)
    FEEDER_DAY = 10,     -- droppings' worth fed to one feeder per day at most (a seed is one, a 0.1 kg insect five)
    FEEDER_HOLD = 6,     -- seeds and insects in one feeder at once at most
    SEED_KG = 0.02,      -- Ammo Maker: one dropping per 20 g of seed or insect
    INSECT_KEEP = 10,    -- insects kept back for bait and food
    FERT_KEEP = 16,      -- fertilizer uses kept back for the farm (two bags)
    STATION_SQUARES = 20000,   -- squares with something on them read per base per game hour (stations and storage)
    LOOKS = 250000,      -- squares looked at per read at most (empty ones too: a runaway guard for a huge area)
    SLOW_MS = 20,        -- a read that holds a frame longer says so on the console (a sliced read: its worst tick)
    -- the hourly read runs a slice per tick (King's base, 1 Dec 2026: 436 boxes, 6000 items, 220-360 ms in one frame,
    -- twice an hour): about SLICE_MS of work a tick by the clock, and never more than SLICE_WORK (a square looked at is
    -- 1, an object on it 1, a box 5, an item read 20: an estimate from those numbers, ~37 us an item), as the game
    -- clock may step too coarsely to stop on by itself; the clock is looked at every CLOCK_EVERY work
    SLICE_MS = 4, SLICE_WORK = 3000, CLOCK_EVERY = 64,
    BED_HOLD = 20,       -- dung and plants in one nitre bed at once at most
    BREAK_SHARE = 0.5,   -- breaking junk down: a bonus of up to this share of her day's points (not taken from her runs)
    BREAK_COST = 0.5,    -- bonus points per junk item
    RARE_BASE = 0.05, RARE_STEP = 0.01, RARE_MAX = 0.15,   -- rare find per scavenge day: 5% + 1% per level, 15% at most
    CAR_PER_10 = 1,      -- car parts per 10 points of car salvage: CAR_PER_10 + a roll of 0-1 (so 1-2)
    KEEP_COOKWARE = 2, KEEP_TOOL = 1, KEEP_TINS = 4, LIBRARY = 1, STUDY_MAX = 5,
    KEEP_CLOTHES = 2,    -- of each plain cotton or denim garment, before the tailor rips the rest
    HERB_KEEP = 10,      -- nettles and comfrey (medicine) kept for King before any goes to the nitre beds
    LEDGER_DAYS = 7, FINDS = 10, WANTED = 8,
    -- every item is counted (King's base, 2 Dec 2026: 6000-23000 items; the old 6000 cap counted the first 6000 only).
    -- An item's reference (what a batch, a restock or a catch-up takes) is kept for the first REFS_EACH items of each
    -- type and MAX_REFS in all; the rest count in the type's n and items without one (cutN, cutI)
    REFS_EACH = 500, MAX_REFS = 50000,
    -- while King sleeps or the game runs fast (NPC Crew's FastForward: the true multiplier above 1), the hourly
    -- pipelines pass runs every SLEEP_EVERY game hours; the first hour of a day and the report hour always run
    SLEEP_EVERY = 3,
    SCRAP_VALUE = 30,    -- vanilla MetalValue of one Base.ScrapMetal
    PLANK_KG = 3,        -- vanilla weight of one Base.Plank
    PAPER_KG = 10,       -- filter paper per kg of printed paper (a notebook: 0.5 kg -> 10, half of it is cover and glue)
    -- breaking down stops while the base holds this much of what it makes (skill books are pulped anyway)
    BREAK_CAP = { scrap = 200, brass = 100, filterpaper = 40, sheets = 100, sheetmetal = 50, planks = 200,
        ["Base.ElectronicsScrap"] = 100, ["Base.DenimStrips"] = 50, ["Base.LeatherStrips"] = 50 },
}
CFG.PIPES = PC
local AMP = "ammomaker.ammomaker_"
local CHEM = { "chemistry", "science" }

-- pipeline-only lines (hidden while pipelines are off). kind: make | forage | fallback. chain: when the line is offered
-- outside her standing order: "powder" (a reloader at the base), "primer" (and Primers on), "part" (a reloader's
-- calibre needs it), "always", or nil (only from her standing order)
M.PIPE_LINES = {}
local function pl(st, name, out, n, word, keep, rate, o)
    o = o or {}
    CFG.RATES[name] = CFG.RATES[name] or rate
    for _, s in ipairs(type(st) == "table" and st or { st }) do
        M.PIPE_LINES[#M.PIPE_LINES + 1] = { st = s, name = name, out = out, n = n, word = word, keep = keep,
            kind = o.kind or "make", good = o.good, per = o.per, chain = o.chain, size = o.size }
    end
end
pl(CHEM, "Make Nitre", AMP .. "Nitre", 20, "nitre", 60, 40, { good = "nitre", chain = "powder" })
pl(CHEM, "Nitre from Fertilizer", AMP .. "Nitre", 2, "nitre", 60, 20, { good = "nitre", chain = "powder" })
pl(CHEM, "Grind Charcoal", AMP .. "CharcoalPowder", 80, "charcoal powder", 40, 800, { good = "charpowder", chain = "powder" })
pl(CHEM, "Extract Sulfur", AMP .. "Sulfur", 10, "sulfur", 20, 40, { good = "sulfur", chain = "powder" })
pl(CHEM, "Make Potash", AMP .. "Potash", 5, "potash", 10, 20, { good = "potash", chain = "primer" })
pl(CHEM, "Make Potassium Chlorate", AMP .. "PotassiumChlorate", 2, "potassium chlorate", 4, 8, { good = "kclo3", chain = "primer" })
pl(CHEM, "Make Primer Compound", AMP .. "PrimerCompound", 1, "primer compound", 1, 4, { good = "compound", per = 1000, chain = "primer" })
pl(CHEM, "Gather Stones", "Base.Stone2", 6, "stones", 12, 30, { kind = "forage", good = "stones", chain = "powder" })
pl(CHEM, "Gather Nettles", "Base.Nettles", 5, "nettles", 10, 20, { kind = "forage", good = "nettles" })
pl(CHEM, "Find Stibnite", AMP .. "Stibnite", 1, "stibnite", 2, 2, { kind = "forage", good = "stibnite", chain = "primer" })
pl("smithing", "Burn Charcoal", "Base.CharcoalCrafted", 12, "charcoal", 40, 60, { good = "charcoal", chain = "powder" })
pl("smithing", "Cut Small Sheets", "Base.SmallSheetMetal", 4, "small sheet metal", 20, 40, { good = "smallsheet", chain = "always" })
for _, h in ipairs({ { "Cast Rifle Heads (S)", "BulletRifleS", 100, 300, 200 }, { "Cast Rifle Heads (M)", "BulletRifleM", 50, 150, 100 },
        { "Cast Pistol Heads (S)", "BulletHandgunS", 100, 300, 200 }, { "Cast Pistol Heads (M)", "BulletHandgunM", 50, 150, 100 },
        { "Cast Pistol Heads (L)", "BulletHandgunL", 25, 50, 50 }, { "Cast Buckshot", "Balls00", 3, 30, 6 },
        { "Cast Slugs", "Slug12", 35, 70, 70 } }) do
    pl("smithing", h[1], AMP .. h[2], h[3], "bullet heads", h[4], h[5], { good = "heads", chain = "part" })
end
for _, c in ipairs({ { "BottleneckS", 25, 300 }, { "BottleneckM", 15, 150 }, { "BottleneckMRim", 12, 60 },
        { "StraightS", 50, 300 }, { "StraightM", 25, 150 }, { "StraightL", 10, 50 }, { "StraightMRim", 25, 150 },
        { "StraightLRim", 10, 50 } }) do
    pl("smithing", "Form Casings (" .. c[1] .. ")", AMP .. "Casing" .. c[1], c[2], "casings", c[3], c[2] * 4, { good = "casings", chain = "part" })
end
pl("smithing", "Form Hulls (Shotgun)", AMP .. "HullShotgunS", 20, "shotgun hulls", 60, 80, { good = "casings", chain = "part" })
for _, s in ipairs({ "S", "M", "L" }) do
    pl("smithing", "Punch Primer Cups (" .. s .. ")", AMP .. "PrimerCups" .. s, 1, "primer cups", 1, 4,
        { good = "cups", per = 1000, chain = "primer", size = s })
    pl("reloading", "Make Primers (" .. s .. ")", AMP .. "Primer" .. s, 100, "primers", 300, 500,
        { good = "primers", chain = "primer", size = s })
end
pl("smithing", "Smith Scrap Salvage", "Base.ScrapMetal", 5, "scrap metal", 200, 10, { kind = "fallback", good = "scrap" })
pl("reloading", "Pick Up Spent Brass", AMP .. "RecBrass", 2, "brass", 50, 6, { kind = "fallback", good = "brass" })
-- the from-nothing trickle: powder pulled from old shells, fireworks and flares, a few rounds' worth a day
pl(CHEM, "Scrounge Gunpowder", AMP .. "GunPowderGrains", 3, "gunpowder", 10, 5, { kind = "fallback", good = "grains" })
pl("carpentry", "Cut Planks", "Base.Plank", 6, "planks", 100, 40, { good = "planks", chain = "always" })
pl("carpentry", "Dig Clay", "Base.Clay", 5, "clay", 20, 20, { kind = "forage", good = "clay" })
local LINE = {}
for _, l in ipairs(M.PIPE_LINES) do LINE[l.name] = l end

-- the trade's fallback when her maker lines are short (a from-nothing line of her own trade; a list: the first one this
-- game has). The chemist's is the gunpowder trickle, so ammo never stops; painkillers without Ammo Maker.
M.FALLBACK = { smithing = "Smith Scrap Salvage", reloading = "Pick Up Spent Brass",
    chemistry = { "Scrounge Gunpowder", "Scavenge Painkillers" }, science = { "Scrounge Gunpowder", "Scavenge Painkillers" },
    carpentry = "Salvage Planks" }
-- scavenge lines: from nothing at the full rate, rare finds, junk breakdown on top (the mechanic's are her car salvage run)
M.SCAV = { ["Salvage Scrap Metal"] = true, ["Salvage Sheet Metal"] = true, ["Salvage Engine Parts"] = true,
    ["Salvage Planks"] = true, ["Salvage Nails"] = true, ["Salvage Batteries"] = true, ["Salvage Electronics Scrap"] = true,
    ["Scavenge Thread"] = true, ["Scavenge Leather Strips"] = true, ["Scavenge Ripped Sheets"] = true,
    ["Scavenge Bandages"] = true, ["Scavenge Painkillers"] = true, ["Scavenge Antibiotics"] = true,
    ["Salvage Screws"] = true, ["Salvage Electric Wire"] = true }
-- a maker line's rate while it takes its inputs, where it differs from CFG.RATES. King (1 Dec 2026): "i think we dont
-- need ammo crafting to be super fast... like we want realistic... in apocalypse ammo is prbably hard to craft anyways".
-- So the reloader loads at the same pace as before pipelines (5.56: 40 rounds per 10 points, about one gunpowder batch
-- of Ammo Maker's a day for a skilled reloader on a good bench), and a can of gunpowder (2.5 batches) costs the chemist
-- 5 points (under a skill-1 day, so a new chemist can still afford one). Nitre sets the real pace: docs/CREW-WORK.md
-- "How fast".
CFG.PIPE_RATES = {
    ["Scavenge Gunpowder"] = 2,
}

-- goods: a key and the items that count for it (per: units one item, or one use of a drainable, gives)
local function A(ft, per, uses) return { ft = ft, per = per or 1, uses = uses == true } end
local GOODS = {
    -- Ammo Maker's nitre extraction takes chicken and turkey dung with the bird droppings (its item list, by name)
    droppings = { label = "bird droppings", A(AMP .. "BirdExcrement"), A("Base.Dung_Chicken"), A("Base.Dung_Turkey") },
    -- the dung its nitre beds take (its list, by name: cow 0.8 nitre, pig 0.7, sheep and deer 0.5, rabbit and raccoon
    -- 0.3, mouse and rat 0.1); the manure crate counts as base storage
    dung = { label = "animal dung", A("Base.Dung_Cow"), A("Base.Dung_Pig"), A("Base.Dung_Sheep"), A("Base.Dung_Deer"),
        A("Base.Dung_Rabbit"), A("Base.Dung_Raccoon"), A("Base.Dung_Mouse"), A("Base.Dung_Rat") },
    -- fertilizer by the use (a bag has 8); FERT_KEEP uses stay for the farm, none from a "never salvage" container
    fertilizer = { label = "fertilizer", keep = PC.FERT_KEEP, guard = true, A("Base.Fertilizer", 1, true) },
    filterpaper = { label = "filter paper", A(AMP .. "FilterPaper") },
    sheets = { label = "ripped sheets", A("Base.RippedSheets") },
    charcoal = { label = "charcoal", A("Base.Charcoal"), A("Base.CharcoalCrafted"), A("Base.Coke") },
    stones = { label = "stones", A("Base.Stone2") },
    nettles = { label = "nettles", A("Base.Nettles") },
    clay = { label = "clay", A("Base.Clay") },
    nitre = { label = "nitre", A(AMP .. "Nitre") },
    charpowder = { label = "charcoal powder", A(AMP .. "CharcoalPowder") },
    sulfur = { label = "sulfur", A(AMP .. "Sulfur") },
    woodash = { label = "wood ash", A(AMP .. "WoodAsh") },
    potash = { label = "potash", A(AMP .. "Potash") },
    kclo3 = { label = "potassium chlorate", A(AMP .. "PotassiumChlorate") },
    stibnite = { label = "stibnite", A(AMP .. "Stibnite") },
    salt = { label = "salt", A(AMP .. "Salt"), A("Base.Salt") },
    tincan = { label = "empty tin cans", A("Base.TinCanEmpty") },
    logs = { label = "logs", A("Base.Log"), A("Base.LogStacks2", 2), A("Base.LogStacks3", 3), A("Base.LogStacks4", 4) },
    planks = { label = "planks", A("Base.Plank") },
    scrap = { label = "scrap metal", A("Base.ScrapMetal") },
    sheetmetal = { label = "sheet metal", A("Base.SheetMetal") },
    smallsheet = { label = "small sheet metal", A("Base.SmallSheetMetal") },
    brass = { label = "brass", A(AMP .. "RecBrass") },
    plastic = { label = "plastic", A(AMP .. "RecPlastic") },
    grains = { label = "gunpowder", A(AMP .. "GunPowderGrains", 1, true), A("Base.GunPowder", 700, true) },
    compound = { label = "primer compound", A(AMP .. "PrimerCompound", 1, true) },
    cupsS = { label = "small primer cups", A(AMP .. "PrimerCupsS", 1, true) },
    cupsM = { label = "medium primer cups", A(AMP .. "PrimerCupsM", 1, true) },
    cupsL = { label = "large primer cups", A(AMP .. "PrimerCupsL", 1, true) },
}
M.GOODS = GOODS
local USES = {}
local GUARD = {}      -- items of a guarded good: never from a "never salvage" container
local OUT_GOOD = {}   -- an item -> the good it is booked under
for key, g in pairs(GOODS) do
    for _, a in ipairs(g) do
        if a.uses then USES[a.ft] = true end
        if g.guard then GUARD[a.ft] = true end
        if OUT_GOOD[a.ft] == nil then OUT_GOOD[a.ft] = key end
    end
end
-- the insects Ammo Maker's bird feeder takes: vanilla B42's FoodType = Insect items (scripts/generated/items/food.txt)
local INSECT = {}
for _, s in ipairs({ "AmericanLadyCaterpillar", "BandedWoolyBearCaterpillar", "Centipede", "Centipede2", "Cockroach",
        "Cricket", "Grasshopper", "Maggots", "Millipede", "Millipede2", "MonarchCaterpillar", "Pillbug", "SawflyLarva",
        "SilkMothCaterpillar", "Slug", "Slug2", "Snail", "SwallowtailCaterpillar", "Termites", "Worm" }) do
    INSECT["Base." .. s] = true
end
M.INSECT = INSECT

-- units one new item of a made good gives (a can of gunpowder: 10 uses of 700 grains; compound and cups: 1000 uses)
local OUT_PER = { ["Base.GunPowder"] = 7000, [AMP .. "GunPowderGrains"] = 100, [AMP .. "PrimerCompound"] = 1000,
    [AMP .. "PrimerCupsS"] = 1000, [AMP .. "PrimerCupsM"] = 1000, [AMP .. "PrimerCupsL"] = 1000 }

-- maker inputs per batch of the line's own size (scaled when NPC Crew's output multiplier changes the batch)
local IN = {
    ["Make Nitre"] = { { "droppings", 100 }, { "filterpaper", 2 }, { "sheets", 2 } },
    -- a bag (8 uses) gives 2 nitre: NPC Crew's farmer makes a bag from 2 cow dung (or 3 pig, 4 sheep), which a nitre
    -- bed would turn into 1.6-2.1 nitre, so fertilizer gives about what its dung would have and never beats the beds
    ["Nitre from Fertilizer"] = { { "fertilizer", 8 }, { "filterpaper", 1 } },
    ["Grind Charcoal"] = { { "charcoal", 1 } },
    ["Extract Sulfur"] = { { "stones", 6 } },
    ["Scavenge Gunpowder"] = { { "nitre", 38 }, { "charpowder", 8 }, { "sulfur", 5 } },   -- 2.5 x MakeGunpowder: a full can
    ["Make Potash"] = { { "woodash", 5 }, { "filterpaper", 2 }, { "sheets", 2 } },
    ["Make Potassium Chlorate"] = { { "salt", 3 }, { "potash", 5 }, station = "electro" },
    ["Make Primer Compound"] = { { "kclo3", 2 }, { "stibnite", 1 }, { "tincan", 1 } },
    ["Burn Charcoal"] = { { "logs", 2 }, by = { { AMP .. "WoodAsh", 2 } }, station = "kiln" },
    ["Cut Small Sheets"] = { { "sheetmetal", 1 } },
    ["Smith Nails"] = { { "scrap", 3 } }, ["Smith Metal Bars"] = { { "scrap", 3 } }, ["Smith Metal Pipes"] = { { "scrap", 2 } },
    ["Cut Planks"] = { { "logs", 2 } },
}
for _, l in ipairs(M.PIPE_LINES) do
    -- the station each takes (Ammo Maker's recipes): heads a furnace, brass sheet a forge, straight casings and hulls
    -- a Forge, bottleneck casings the Advanced Forge
    if l.good == "heads" then IN[l.name] = { { "scrap", 1 }, { "charcoal", 1 }, station = "furnace" }
    elseif l.good == "casings" then
        IN[l.name] = l.name:find("Hulls", 1, true) and { { "brass", 2 }, { "charcoal", 2 }, { "plastic", 1 } }
            or { { "brass", 2 }, { "charcoal", 2 } }
        IN[l.name].station = l.name:find("Bottleneck", 1, true) and "aforge" or "forge"
    elseif l.good == "cups" then IN[l.name] = { { "brass", 1 }, station = "pforge" }
    elseif l.good == "primers" then
        IN[l.name] = { { "cups" .. l.size, 100 }, { "compound", ({ S = 100, M = 200, L = 400 })[l.size] } }
    end
end
M.IN = IN

-- the reloader's calibres: Ammo Maker key, grains, bullet head (and how many), casing, primer. Read from Ammo Maker's
-- ammoMakerAmmoData at runtime when it is there, else these (read from its data file, 1 Dec 2026; names and numbers only)
local AMMO = {}
for _, a in ipairs({
    { "9x19mm (Marz)", "9x19Para", 10, "BulletHandgunS", 1, "CasingStraightS", "PrimerS" },
    { ".38 Special (Marz)", "38SP", 12, "BulletHandgunM", 1, "CasingStraightMRim", "PrimerM" },
    { ".45 ACP (Marz)", "45ACP", 16, "BulletHandgunM", 1, "CasingStraightM", "PrimerM" },
    { ".44 Magnum (Marz)", "44Mag", 30, "BulletHandgunM", 1, "CasingStraightMRim", "PrimerM" },
    { ".357 Magnum (Marz)", "357Mag", 18, "BulletHandgunM", 1, "CasingStraightMRim", "PrimerM" },
    { ".50 AE (Marz)", "50AE", 60, "BulletHandgunL", 1, "CasingStraightL", "PrimerL" },
    { "12ga Buckshot (Marz)", "12Buck00", 40, "Balls00", 10, "HullShotgunS", "PrimerS" },
    { "12ga Slugs (Marz)", "12Slug", 40, "Slug12", 1, "HullShotgunS", "PrimerS" },
    { "5.56x45mm (Marz)", "556x45NATO", 50, "BulletRifleS", 1, "CasingBottleneckS", "PrimerS" },
    { ".223 Remington (Marz)", "223Rem", 48, "BulletRifleS", 1, "CasingBottleneckS", "PrimerS" },
    { "7.62x39mm (Marz)", "762x39", 50, "BulletRifleS", 1, "CasingBottleneckS", "PrimerS" },
    { "5.45x39mm (Marz)", "545x39", 56, "BulletRifleS", 1, "CasingBottleneckS", "PrimerS" },
    { "9x39mm (Marz)", "9x39", 20, "BulletHandgunS", 1, "CasingBottleneckS", "PrimerS" },
    { ".30-30 (Marz)", "3030Win", 60, "BulletRifleM", 1, "CasingBottleneckMRim", "PrimerM" },
    { "7.62x51mm (Marz)", "762x51NATO", 86, "BulletRifleM", 1, "CasingBottleneckM", "PrimerM" },
    { ".308 Winchester (Marz)", "308Win", 90, "BulletRifleM", 1, "CasingBottleneckM", "PrimerM" },
    { ".30-06 Springfield (Marz)", "3006Spring", 104, "BulletRifleM", 1, "CasingBottleneckM", "PrimerM" },
    { "7.62x54mmR (Marz)", "762x54R", 100, "BulletRifleM", 1, "CasingBottleneckMRim", "PrimerM" },
    { ".45-70 Government (Marz)", "4570Gov", 90, "BulletHandgunL", 1, "CasingStraightLRim", "PrimerL" },
}) do
    AMMO[a[1]] = { key = a[2], grains = a[3], head = AMP .. a[4], heads = a[5], casing = AMP .. a[6], primer = AMP .. a[7] }
end
M.AMMO = AMMO

local function ammoOf(name)
    local a = AMMO[name]
    if not a then return nil end
    local live = nil
    pcall(function() live = ammoMakerAmmoData[a.key] end)
    if type(live) ~= "table" then return a end
    return { key = a.key, grains = tonumber(live.grainsAmount) or a.grains,
        head = type(live.bulletType) == "string" and live.bulletType or a.head,
        heads = tonumber(live.bulletCount) or a.heads,
        casing = type(live.casingType) == "string" and live.casingType or a.casing,
        primer = type(live.primerType) == "string" and live.primerType or a.primer }
end
M.ammoOf = ammoOf

-- ---------- switches ----------
local function pipeData()
    local d = store()
    if not d then return nil end
    local P = d.pipe
    if type(P) ~= "table" then P = {}; d.pipe = P end
    for _, k in ipairs({ "credit", "led", "marks", "feed", "finds", "rare" }) do
        if type(P[k]) ~= "table" then P[k] = {} end
    end
    return P, d
end
M.pipeData = pipeData

function M.pipelinesOn()
    local d = store()
    return not (d and d.pipes == false)
end

-- Ammo Maker's own Primers option: King's own sandbox choice (nothing of ours sets it). Ammo Maker reads it once when a
-- game loads, so the crew reads it once too (again only when a game loads) and the two always agree: rounds take a
-- primer, and the crew makes primer cups, only while it is on
local primers = nil
function M.primersOn()
    if primers == nil then
        local on = false
        pcall(function() on = SandboxVars.ammomakerOptions.Primers == true end)
        primers = on
    end
    return primers
end
pcall(function() Events.OnInitGlobalModData.Add(function() primers = nil end) end)

-- ---------- goods ----------
local partGoods = {}
local function goodOf(key)
    local g = GOODS[key] or partGoods[key]
    if g then return g end
    local short = tostring(key):gsub("^ammomaker%.ammomaker_", "")
    local label = (tostring(key):match("%.([^%.]+)$")) or short
    if short:find("^Bullet") or short == "Balls00" or short == "Slug12" then label = "bullet heads (" .. short:gsub("^Bullet", "") .. ")"
    elseif short:find("^Casing") or short:find("^Hull") then label = "casings (" .. short:gsub("^Casing", "") .. ")"
    elseif short:find("^Primer%u$") then label = "primers (" .. short:sub(-1) .. ")" end
    g = { label = label, A(key) }
    if short:find("^Casing") then   -- fired casings count as casings (Ammo Maker's partOld)
        local old = nil
        pcall(function() old = ammoMakerAmmoParts[key].partOld end)
        g[2] = A(type(old) == "string" and old or (key .. "Old"))
    elseif short == "HullShotgunS" then
        g[2] = A(AMP .. "HullFiredShotgunS")
    end
    partGoods[key] = g
    return g
end
M.goodOf = goodOf

-- the ledger group a good is booked under (bullet parts by kind, everything else by its key)
local function groupOf(key)
    key = OUT_GOOD[key] or key
    local short = tostring(key):gsub("^ammomaker%.ammomaker_", "")
    if short:find("^Bullet") or short == "Balls00" or short == "Slug12" then return "heads" end
    if short:find("^Casing") or short:find("^Hull") then return "casings" end
    if short:find("^Primer%u$") then return "primers" end
    if short:find("^cups") or short:find("^PrimerCups") then return "cups" end
    return key
end
M.groupOf = groupOf

local function lineN(name)
    if LINE[name] then return LINE[name].n end
    for _, l in ipairs(M.LINES) do if l.name == name then return l.n end end
    local R = EmpireCrewReloader
    if type(R) == "table" and type(R.LINES) == "table" then
        for _, l in ipairs(R.LINES) do if l.name == name then return l.n end end
    end
    return 1
end

-- this line's inputs for a batch of `count` goods ({ { good, units }, station =, by = }), or nil (from nothing)
local function inputsFor(name, count)
    local am = ammoOf(name)
    if am then
        local out = { { "grains", am.grains * count }, { am.head, am.heads * count }, { am.casing, count } }
        if M.primersOn() then out[#out + 1] = { am.primer, count } end
        return out
    end
    local spec = IN[name]
    if not spec then return nil end
    local scale = count / math.max(1, lineN(name))
    local out = {}
    for i = 1, #spec do out[i] = { spec[i][1], math.max(1, math.ceil(spec[i][2] * scale - EPS)) } end
    out.station = spec.station
    if spec.by then
        out.by = {}
        for i = 1, #spec.by do out.by[i] = { spec.by[i][1], floor(spec.by[i][2] * scale + EPS) } end
    end
    return out
end
M.inputsFor = inputsFor

local exists = {}
local function have(ft)
    if exists[ft] == nil then exists[ft] = itemExists(ft) end
    return exists[ft]
end
M._exists = exists

-- every input good of the line has an item that exists in this game: true, takes-inputs (true, false: from nothing)
local function inputsExist(name)
    local ins = inputsFor(name, lineN(name))
    if not ins then return true, false end
    for i = 1, #ins do
        local any = false
        for _, a in ipairs(goodOf(ins[i][1])) do if have(a.ft) then any = true; break end end
        if not any then return false, true end
    end
    return true, true
end

-- registerAll calls this: pipeline lines on REG, and every line's flags and rate for the switch as it is now.
--   only: a pipeline-only line; live: it may run now; pipe: it takes inputs; scav: a scavenge line (pipelines on)
function M.pipeRegister()
    local n = 0
    for _, l in ipairs(M.PIPE_LINES) do
        local rate = tonumber(CFG.RATES[l.name])
        if rate and rate > 0 then
            REG[l.st] = REG[l.st] or {}
            if not REG[l.st][l.name] then n = n + 1 end
            REG[l.st][l.name] = { rate = rate, word = l.word, ammo = false }
        end
    end
    local on = M.pipelinesOn()
    for _, reg in pairs(REG) do
        for name, line in pairs(reg) do
            local ok, takes = inputsExist(name)
            line.only = LINE[name] ~= nil or nil
            line.live = (on and ok) or nil
            line.pipe = (on and ok and takes) or nil
            line.scav = (on and M.SCAV[name]) or nil
            line.rate = tonumber(CFG.RATES[name]) or line.rate
            if line.pipe and tonumber(CFG.PIPE_RATES[name]) then line.rate = tonumber(CFG.PIPE_RATES[name]) end
        end
    end
    M.pipeReg = n
    return n
end

-- ---------- items (every engine call in pcall) ----------
local function itemsOfC(c)
    local out = {}
    pcall(function()
        local items = c:getItems()
        for i = 0, items:size() - 1 do
            local it = items:get(i)
            if it then out[#out + 1] = it end
        end
    end)
    return out
end
local function ftOf(it) local ft = nil; pcall(function() ft = it:getFullType() end); return ft end
local function favourite(it) local y = false; pcall(function() y = it:isFavorite() == true end); return y end
local function catOf(it) local c = nil; pcall(function() c = it:getDisplayCategory() end); return c and tostring(c) or "" end
local function weightOf(it)
    local w = nil
    pcall(function() w = it:getActualWeight() end)
    if type(w) ~= "number" then pcall(function() w = it:getWeight() end) end
    return tonumber(w) or 0
end
-- a drainable's uses: always a finite number (a use delta of 0 would make the float path infinite)
local function usesOf(it)
    local u = nil
    pcall(function() u = it:getCurrentUses() end)
    u = num(tonumber(u))
    if not u then pcall(function() u = num(floor(it:getCurrentUsesFloat() / it:getUseDelta() + 0.5)) end) end
    return u or 1
end
local tagCache = {}
local function hasTag(it, name)
    local t = tagCache[name]
    if t == nil then
        t = false
        pcall(function() t = ItemTag.get(ResourceLocation.of(name)) or false end)
        tagCache[name] = t
    end
    if not t then return false end
    local y = false
    pcall(function() y = it:hasTag(t) == true end)
    return y
end
local function isA(it, cls) local y = false; pcall(function() y = instanceof(it, cls) == true end); return y end
local function shortOf(ft) return (tostring(ft):match("%.([^%.]+)$")) or tostring(ft) end
M._tagCache = tagCache

local function siteOf(z)
    local site = nil
    if z then pcall(function() site = BanditsNPC.Haul.FindSite(z, 60) end) end
    return type(site) == "table" and site or nil
end
local function siteKey(site) return tostring(site.x) .. "," .. tostring(site.y) .. "," .. tostring(site.z or 0) end
local function hourNow()
    local w = nil
    pcall(function() w = getGameTime():getWorldAgeHours() end)
    return type(w) == "number" and floor(w + EPS) or 0
end
local function player0() local p = nil; pcall(function() p = getSpecificPlayer(0) end); return p end

-- the key container marks are saved under (NPC Crew's crate address when it has one, else the square and type), and
-- where the container stands (x, y, z; nil when neither is known)
local function contAt(c)
    if not c then return nil, nil, nil, nil end
    local k, x, y, z = nil, nil, nil, nil
    local St = type(BanditsNPC) == "table" and BanditsNPC.Storage or nil
    if type(St) == "table" and type(St.AddressOf) == "function" and type(St.BinKey) == "function" then
        pcall(function()
            local ad = St.AddressOf(c)
            if type(ad) == "table" and ad.x ~= nil then
                k = St.BinKey(ad.x, ad.y, ad.z or 0, ad.idx or 1)
                x, y, z = tonumber(ad.x), tonumber(ad.y), tonumber(ad.z) or 0
            end
        end)
    end
    if k then return k, x, y, z end

    -- Containers can outlive their world object for a moment while the game unloads or removes it. Calling
    -- c:getParent():getSquare() in one expression used to throw inside pcall for every such orphan. Kahlua still writes
    -- caught exceptions (and their full stack) to console.txt, so a busy base could repeat the same expensive error many
    -- times per frame. A missing parent/square is ordinary transient state: skip it without throwing.
    local parent = c:getParent()
    if not parent then return nil, nil, nil, nil end
    local sq = parent:getSquare()
    if not sq then return nil, nil, nil, nil end
    x, y, z = sq:getX(), sq:getY(), sq:getZ()
    k = x .. ":" .. y .. ":" .. z .. ":" .. tostring(c:getType())
    return k, x, y, z
end
local function contKey(c) return (contAt(c)) end
M.contKey = contKey

local AM_CONT = { ammomaker_BirdFeeder = "feeder", ammomaker_NitreBed = "bed", ammomaker_ElectrolysisSetup = "electro" }
local OK_ROLE = { bin = true, fish = true, yield = true }

-- Ammo Maker's feeders / beds / electrolysis setups inside the base (its ModData lists "x,y,z[,...][;items]")
local function amPlaces(zone, id, ctype)
    local out = {}
    local list = nil
    pcall(function() list = ModData.get(id) end)
    if type(list) ~= "table" then return out end
    local Z = BanditsNPC and BanditsNPC.Zones
    for i = 1, #list do
        local x, y, z = tostring(list[i]):match("^(%-?%d+),(%-?%d+),(%-?%d+)")
        x, y, z = tonumber(x), tonumber(y), tonumber(z)
        if x then
            local inside = false
            if type(Z) == "table" and type(Z.Contains) == "function" then
                pcall(function() inside = Z.Contains(zone, x + 0.5, y + 0.5, z) == true end)
            end
            if inside then
                -- Ammo Maker keeps coordinates in global ModData after their square unloads (and sometimes after
                -- a workstation is removed). That is normal save state, not an exceptional condition. Calling
                -- getObjects on the missing square used to throw and be caught here on every crew scan, producing
                -- a full engine stack trace and a recurring hitch inside the base.
                local cell = getCell()
                local sq = cell and cell:getGridSquare(x, y, z) or nil
                local c = nil
                if sq then pcall(function()
                    local objs = sq:getObjects()
                    if not objs then return end
                    for j = 0, objs:size() - 1 do
                        local o = objs:get(j)
                        local oc = o and o:getContainer()
                        if oc and oc:getType() == ctype then c = oc; break end
                    end
                end) end
                if c then out[#out + 1] = { x = x, y = y, z = z, c = c, sq = sq, key = x .. "," .. y .. "," .. z } end
            end
        end
    end
    return out
end

local function powered(p)
    local on = false
    pcall(function() on = p.sq:haveElectricity() == true end)
    if not on then pcall(function() on = p.sq:hasGridPower() == true and p.sq:isInARoom() == true end) end
    return on
end

-- ---------- workstations in the base: furnaces, forges, charcoal kilns ----------
-- Vanilla B42 entities (scripts/generated/entities/blacksmith/workstations), each found by a sprite no other vanilla
-- entity uses (one tile per built station), and what each counts as. The Forge and the Advanced Forge also do what the
-- smaller ones do. The primitive forge's east face starts on an anvil tile, so its second tile (crafted_01_62) is used.
local STATION_SPRITE = {}
local function stn(kinds, list) for _, s in ipairs(list) do STATION_SPRITE[s] = kinds end end
stn({ furnace = true }, { "crafted_01_112", "crafted_01_113" })                     -- Primitive_Furnace
stn({ furnace = true }, { "crafted_01_16", "crafted_01_33" })                       -- Smelting_Furnace
stn({ furnace = true }, { "crafted_02_11" })                                        -- Blast_Furnace
stn({ pforge = true }, { "crafted_01_61", "crafted_01_62" })                        -- Forge_Primitive_Forge
stn({ pforge = true, forge = true }, { "crafted_01_42", "crafted_01_54" })          -- Forge
stn({ pforge = true, forge = true, aforge = true }, { "crafted_02_25", "crafted_02_26" })   -- Advanced_Forge
stn({ kiln = true }, { "crafted_01_126", "crafted_01_81", "crafted_01_98",          -- Charcoal_Pit, Dome_Kiln,
    "crafted_02_48", "crafted_02_49", "crafted_02_50", "crafted_02_51" })           -- the four charcoal burners
M.STATION_SPRITE = STATION_SPRITE
-- what a line needs: the words said when the base has none
M.STATION = {
    furnace = { word = "a furnace", label = "Furnace", what = "a furnace (a primitive one will do)", feeds = "Bullet heads" },
    pforge = { word = "a forge", label = "Forge", what = "a forge (a primitive one will do)", feeds = "Brass sheet -> primer cups" },
    forge = { word = "a Forge", label = "Forge", what = "a Forge (the primitive forge can't form casings)",
        feeds = "Casings and shotgun hulls" },
    aforge = { word = "an Advanced Forge", label = "Advanced Forge", what = "an Advanced Forge (a Forge with large bellows)",
        feeds = "Rifle casings" },
    kiln = { word = "a charcoal pit or kiln", label = "Charcoal kiln", what = "a charcoal pit, dome kiln or charcoal burner",
        feeds = "Charcoal -> gunpowder, bullet heads, casings" },
    electro = { word = "an Electrolysis Setup", label = "Electrolysis Setup", what = "an Electrolysis Setup with power",
        feeds = "Potassium chlorate -> primers" },
}

local STN = {}   -- by site key: { hour, n = { kind = count } }; set by the base's hourly read when it is in
M._stn = STN
local function objRead(w, o)   -- in pcall: one object on a base square (a station tile, its containers)
    local sp = o:getSprite()
    local kinds = sp and STATION_SPRITE[tostring(sp:getName())]
    if kinds then for k in pairs(kinds) do w.n[k] = (w.n[k] or 0) + 1 end end
    local nc = 0
    pcall(function() nc = o:getContainerCount() or 0 end)
    if nc > 0 then   -- one object can hold more than one (a fridge with a freezer)
        for i = 0, nc - 1 do
            local c = o:getContainerByIndex(i)
            if c then w.conts[#w.conts + 1] = c end
        end
    else
        local c = o:getContainer()
        if c then w.conts[#w.conts + 1] = c end
    end
end
-- the base area's floors: the beacon's own first, then NPC Crew's other levels of the area
local function levelsOf(zone)
    local z0 = tonumber(zone.z) or 0
    local out = { z0 }
    pcall(function()
        local zl = BanditsNPC.Zones.ZLevels(zone)
        if type(zl) == "table" then
            for _, z in ipairs(zl) do
                z = tonumber(z)
                if z and z ~= z0 then out[#out + 1] = z end
            end
        end
    end)
    return out
end
-- the stations of a base, as its last read found them
local function stationsOf(bc)
    local c = bc and STN[bc.key]
    return (c and c.n) or (bc and bc.st) or {}
end
M.stationsOf = stationsOf

local BC = {}          -- base caches by site key: the last complete read of each base; the crew's own takes and adds adjust it
M._bc = BC
local classify         -- below

local function msNow() local t = 0; pcall(function() t = getTimestampMs() end); return tonumber(t) or 0 end

-- a type's entry in a base's index, made or mended: n (units) and items are always numbers, refs a list
-- (cutN, cutI: the units and items counted without a reference, PC.REFS_EACH and PC.MAX_REFS)
local function entryOf(bc, ft)
    local e = bc.byType[ft]
    if type(e) ~= "table" or type(e.refs) ~= "table" then
        e = { n = 0, items = 0, refs = {} }
        bc.byType[ft] = e
    elseif not (num(e.n) and num(e.items)) then
        local n = 0
        for _, r in ipairs(e.refs) do n = n + (type(r) == "table" and num(r.u) or 0) end
        e.n, e.items = n + (num(e.cutN) or 0), #e.refs + (num(e.cutI) or 0)
    end
    return e
end

-- ---------- the base read: once a game hour, a slice per tick ----------
-- King's log, 1 Dec 2026: the read took 220-360 ms in one frame (436 boxes, 6000 items), and twice in the same frame
-- most hours (the hourly pass read the base again after a pick had). Now: one read an hour, whoever asks first, walked
-- a slice per tick (PC.SLICE_MS, PC.SLICE_WORK). Readers keep the last COMPLETE read until the new one is in; it
-- replaces it in one step, with whatever the crew filed or took meanwhile applied to it (replay). The first read of a
-- base runs a slice per tick too (King's log, 2 Dec 2026: the first read after loading took the whole hourly pass's
-- frame): until it is in, baseFor answers nil and the pipelines wait (a pick without chain lines, a batch that does not
-- start yet). The result is the same as a read in one go (M.scanBase, kept for tests): the same boxes and items in the
-- same order. Every item is counted (no cap since 2 Dec 2026); references are kept per PC.REFS_EACH and PC.MAX_REFS.
local READS, readQ = {}, {}   -- reads in progress by site key, and their keys in the order asked
M._reads = READS
local ticking, onTick = false, nil
local replay   -- below (after indexAdd)
-- food (2 Dec 2026, 84_CrewHunger): the read sums the calories the crew may eat of each food type (e.food, e.kcal), by
-- 76_CrewEconomy's own rule (kcalIfEaten: NPC Crew's FoodRules.MayEat, then the piece's calories as it is now), so the
-- Hands off food card and Best jobs read the food in calories from this read instead of walking the boxes again.
-- water (2 Dec 2026, 84_CrewThirst): the same read sums the clean drinking water in each type's items (e.water, litres;
-- EmpireCrewThirst.itemLitres: a table read for a type that holds no fluid), for the Hands off water card
local FOODT = {}   -- full type -> is it food (instanceof Food), once known

-- a read of a base: the crew part at once (a few members); the base area's squares, their boxes, the sorter's bins
-- and the Ammo Maker places in step(). Nothing in it depends on where King stands.
local function newRead(site, player, sync)
    M._scans = (M._scans or 0) + 1
    local Ec = EmpireCrewEconomy
    local kcalOf = (type(Ec) == "table" and type(Ec.kcalIfEaten) == "function") and Ec.kcalIfEaten or nil
    local Th = EmpireCrewThirst
    local waterOf = (type(Th) == "table" and type(Th.itemLitres) == "function") and Th.itemLitres or nil
    local B = BanditsNPC
    local St, Base = B and B.Storage, B and B.Base
    local P = pipeData() or { marks = {} }
    local bc = { site = site, key = siteKey(site), hour = hourNow(), list = {}, byType = {}, junk = {}, seeds = {},
        insects = {}, reads = 0, refs = 0, feeders = {}, beds = {}, electro = {}, powered = 0, need = {}, reloaders = 0, st = {} }
    local r = { bc = bc, site = site, player = player, sync = sync == true, phase = "done", cbs = {}, adds = {},
        took = {}, ms = 0, ticks = 0, worst = 0 }
    bc.kcal = kcalOf ~= nil   -- food types carry e.food, e.kcal
    bc.water = waterOf ~= nil   -- types holding clean water carry e.water (litres)
    pcall(function() bc.zone = Base.Zone(site) end)
    if not bc.zone then return r end
    local claims, data = {}, {}
    if isFn(St, "ClaimedBins") then pcall(function() claims = St.ClaimedBins(site.x, site.y, site.z or 0) or {} end) end
    if isFn(St, "Data") then pcall(function() data = St.Data(site) or {} end) end
    local manual = type(data.manual) == "table" and data.manual or {}
    local orders = type(data.orders) == "table" and data.orders or {}
    local intakes = type(data.intakes) == "table" and data.intakes or {}
    -- the crew at this base: ingredient crates (never storage), and the parts the reloaders' calibres need
    local crates = {}
    local entries = {}
    pcall(function() entries = B.Squad.Collect(nil) or {} end)
    for i = 1, #entries do
        local e = entries[i]
        local b = nil
        if e.zombie then pcall(function() b = BanditBrain.Get(e.zombie) end) end   -- an away member has no body (King's 1 Dec log)
        if type(b) ~= "table" then b = e.brain end
        if type(b) == "table" then
            if type(b.prodCrate) == "string" then crates[b.prodCrate] = true end
            local s2 = (e.zombie and not e.away) and siteOf(e.zombie) or nil
            if s2 and siteKey(s2) == bc.key and stationOf(b) == "reloading" then
                bc.reloaders = bc.reloaders + 1
                local any = false
                local tier = 1   -- only calibres her bench can make (a tier-3 rifle line on a tier-1 bench needs no parts)
                pcall(function() tier = tonumber(Prod().StationTier(b)) or 1 end)
                for _, pe in ipairs(type(b.prodPlan) == "table" and b.prodPlan or {}) do
                    local am = type(pe) == "table" and ammoOf(pe.name) or nil
                    local r = am and recipeOf("reloading", pe.name) or nil
                    if r and (tonumber(r.minTier) or 1) <= tier then
                        any = true; bc.need[am.head], bc.need[am.casing], bc.need[am.primer] = true, true, true
                    end
                end
                if not any then
                    for _, nm in ipairs(M.PREFER.reloading or {}) do
                        local am = ammoOf(nm)
                        if am then bc.need[am.head], bc.need[am.casing], bc.need[am.primer] = true, true, true end
                    end
                end
            end
        end
    end
    local seen = {}
    -- a container: its row in the read and its items to read (nothing when it is not storage). The items are read by
    -- readItem, a slice at a time: a box of thousands of items no longer holds one frame (2 Dec 2026)
    local function open(c)
        if not c then return end
        local carried = false   -- a player's or a crew member's inventory, or a bag: never
        pcall(function()
            local par = c:getParent()
            if par ~= nil and instanceof(par, "IsoGameCharacter") then carried = true end
        end)
        pcall(function() if c:getContainingItem() ~= nil then carried = true end end)
        if carried then return end
        local ct = ""
        pcall(function() ct = tostring(c:getType() or "") end)
        local key, cx, cy, cz = contAt(c)
        if not key or seen[key] then return end
        -- a composter is never storage, unless it is NPC Crew's manure crate: then only its dung is read
        local compost = ct:lower():find("compost", 1, true) ~= nil
        local dungOnly = compost and key == data.dungCrate
        if AM_CONT[ct] or (compost and not dungOnly) then return end
        seen[key] = true
        if crates[key] or orders[key] ~= nil or manual[key] == false then return end
        local role = claims[key]
        if role ~= nil and not OK_ROLE[role] and key ~= data.intake and key ~= data.dungCrate and not intakes[key] then return end
        local heat = false
        pcall(function() heat = isFn(St, "IsHeatContainer") and St.IsHeatContainer(ct) == true end)
        if heat then return end
        local trough = false
        pcall(function() trough = isFn(St, "IsTroughObject") and St.IsTroughObject(c:getParent()) == true end)
        if trough then return end
        -- the sorter's working containers (a solar power box and the like) are never storage either
        local busy = false
        pcall(function() busy = EmpireSortConfig.isExcludedContainer(c) == true end)
        if busy then return end
        local lc = ct:lower()
        local src = { c = c, key = key, keep = P.marks[key] == "keep", bin = P.marks[key] == "bin", dungOnly = dungOnly,
            cold = lc:find("fridge", 1, true) ~= nil or lc:find("freezer", 1, true) ~= nil or lc == "icecream",
            x = cx, y = cy, z = cz, ct = ct }
        bc.list[#bc.list + 1] = src
        return src, itemsOfC(c)
    end
    local function readItem(src, it)
        bc.reads = bc.reads + 1
        local ft = ftOf(it)
        -- a guarded good (fertilizer) and insects are never taken from a "never salvage" container
        if ft and not favourite(it) and not (src.keep and GUARD[ft]) and not (src.dungOnly and not ft:find("^Base%.Dung_")) then
            local e = entryOf(bc, ft)
            local u = USES[ft] and usesOf(it) or 1
            e.n, e.items = e.n + u, e.items + 1
            if kcalOf then
                local fd = FOODT[ft]
                if fd == nil then
                    fd = false
                    pcall(function() fd = instanceof(it, "Food") == true end)
                    FOODT[ft] = fd
                end
                if fd then
                    local k = 0
                    pcall(function() k = tonumber(kcalOf(it)) or 0 end)
                    e.food, e.kcal = true, (num(e.kcal) or 0) + k
                end
            end
            if waterOf then
                local l = waterOf(it, ft)   -- never throws
                if l and l > 0 then e.water = (num(e.water) or 0) + l end
            end
            if #e.refs < PC.REFS_EACH and bc.refs < PC.MAX_REFS then
                e.refs[#e.refs + 1] = { s = src, it = it, u = u }
                bc.refs = bc.refs + 1
            else
                e.cutN, e.cutI = (num(e.cutN) or 0) + u, (num(e.cutI) or 0) + 1
            end
            if INSECT[ft] and not src.keep then bc.insects[#bc.insects + 1] = { s = src, it = it, ft = ft } end
            local cls = classify(it, ft, src)
            if cls then bc.junk[#bc.junk + 1] = { s = src, it = it, ft = ft, cls = cls } end
            -- seeds: loose seeds may feed the birds; packets only count toward the sowing reserve. Seeds in a "never
            -- salvage" container are King's: not counted, never fed
            local cat = catOf(it)
            if not src.keep and (cat == "Gardening" or hasTag(it, "base:isseed")) then
                local t = shortOf(ft)
                local crop, units, loose = nil, 0, false
                if t:find("BagSeed", 1, true) then
                    crop, units = t:gsub("BagSeed%d*$", ""), PC.SEED_PACKET
                elseif hasTag(it, "base:isseed") or t:find("Seed", 1, true) then
                    crop, units, loose = t:gsub("Seeds?%d*$", ""), 1, true
                end
                if crop then
                    local s = bc.seeds[crop] or { units = 0, loose = {} }
                    bc.seeds[crop] = s
                    s.units = s.units + units
                    if loose then s.loose[#s.loose + 1] = { s = src, it = it, ft = ft } end
                end
            end
        end
    end
    r.open, r.readItem, r.St, r.data, r.seen = open, readItem, St, data, seen
    r.w = { n = {}, conts = {} }   -- stations by kind, containers in square order
    r.levels = levelsOf(bc.zone)
    r.li, r.pi, r.si, r.ci = 1, 1, 0, 1
    r.left, r.looks, r.sqSeen = PC.STATION_SQUARES, PC.LOOKS, {}
    r.multi = type(bc.zone.parts) == "table" and #bc.zone.parts > 1
    r.phase = type(bc.zone.parts) == "table" and "walk" or "conts"
    return r
end

-- counts a slice's work; true once this tick's share is used up (never for a read in one go)
local function spend(r, w)
    r.work = r.work + w
    if r.sync then return false end
    if r.work >= PC.SLICE_WORK then
        r.out = true
    elseif r.work >= r.clockAt then
        r.clockAt = r.work + PC.CLOCK_EVERY
        if msNow() - r.tick0 >= PC.SLICE_MS then r.out = true end
    end
    return r.out
end

-- the walk over the base area: the beacon's floor first, then the others, each part's squares in x, y order (square
-- si of a part is x1 + floor(si / height), y1 + si % height). Only a square with something on it spends the
-- STATION_SQUARES budget: empty floors above and below cost a look each and nothing more, and LOOKS caps the looks.
-- Returns true when the walk is over (r.stop: "squares" or "looks" when a limit stopped it), false when the tick's
-- share is used up.
local function walkSlice(r, cell)
    local parts, levels, w = r.bc.zone.parts, r.levels, r.w
    while r.li <= #levels do
        local z, p = levels[r.li], parts[r.pi]
        if not p then
            r.li, r.pi, r.si = r.li + 1, 1, 0
        else
            local x1, x2 = tonumber(p.x1) or 0, tonumber(p.x2) or -1
            local y1, y2 = tonumber(p.y1) or 0, tonumber(p.y2) or -1
            local h = y2 >= y1 and floor(y2 - y1) + 1 or 0
            local total = (x2 >= x1 and h > 0) and (floor(x2 - x1) + 1) * h or 0
            if r.si >= total then
                r.pi, r.si = r.pi + 1, 0
            else
                local x, y = x1 + floor(r.si / h), y1 + r.si % h
                r.si = r.si + 1
                local k = r.multi and (x .. "," .. y .. "," .. z) or nil
                if not (k and r.sqSeen[k]) then
                    if k then r.sqSeen[k] = true end
                    r.looks = r.looks - 1
                    if r.looks < 0 then r.stop = "looks"; return true end
                    local sq = cell:getGridSquare(x, y, z)
                    local objs = nil
                    if sq then pcall(function() objs = sq:getObjects() end) end
                    local no = objs and objs:size() or 0
                    if no > 0 then
                        r.left = r.left - 1
                        if r.left < 0 then r.stop = "squares"; return true end
                        for j = 0, no - 1 do pcall(objRead, w, objs:get(j)) end
                    end
                    if spend(r, 1 + no) then return false end
                end
            end
        end
    end
    return true
end

-- a box joins the read (r.cur: its items, read from the next slice on when this one is used up)
local function openBox(r, c)
    local src, items = r.open(c)
    spend(r, 5)
    if src and #items > 0 then r.cur = { src = src, items = items, i = 1 } end
end
-- the open box's items from where the last slice stopped; true when the box is done
local function readBox(r)
    local cur = r.cur
    while cur.i <= #cur.items do
        if r.out then return false end
        local i = cur.i
        cur.i = i + 1
        r.readItem(cur.src, cur.items[i])
        spend(r, 20)
    end
    r.cur = nil
    return true
end

-- one slice of a read (all of it for a read in one go): the walk, the boxes it found, the sorter's bins and the
-- collection and dung crates, then the Ammo Maker places. True when the read is complete.
local function step(r)
    local bc = r.bc
    r.tick0, r.work, r.clockAt, r.out = msNow(), 0, PC.CLOCK_EVERY, false
    if r.phase == "walk" then
        local cell = nil
        pcall(function() cell = getCell() end)
        local ok, over = true, true
        if cell then ok, over = pcall(walkSlice, r, cell) end
        if ok and not over then return false end
        r.phase = "conts"
        if ok and r.stop == "squares" then
            sayOnce("pipestn|" .. bc.key, "the base area has more than " .. PC.STATION_SQUARES .. " squares with something on"
                .. " them: stations and storage are looked for in the first " .. PC.STATION_SQUARES)
        elseif ok and r.stop == "looks" then
            sayOnce("pipestn|" .. bc.key, "the base area is larger than " .. PC.LOOKS .. " squares over its floors: stations and"
                .. " storage are looked for in the first " .. PC.LOOKS)
        end
    end
    if r.phase == "conts" then
        local list = r.w.conts
        while r.cur or r.ci <= #list do
            if r.out then return false end
            if r.cur then
                if not readBox(r) then return false end
            else
                openBox(r, list[r.ci])
                r.ci = r.ci + 1
            end
        end
        r.phase, r.ci = "bins", 1
    end
    if r.phase == "bins" then
        local St = r.St
        if not r.keys then
            r.keys = {}
            if isFn(St, "BinsFor") and isFn(St, "ParseKey") and isFn(St, "ResolveBin") then
                local bins = {}
                pcall(function() bins = St.BinsFor(r.site) or {} end)
                for i = 1, #bins do
                    local k = type(bins[i]) == "table" and bins[i].key or bins[i]
                    if type(k) == "string" then r.keys[#r.keys + 1] = k end
                end
                -- the collection crate and the dung crate (animal dung goes to the nitre beds)
                for _, k in ipairs({ r.data.intake or false, r.data.dungCrate or false }) do
                    if type(k) == "string" then r.keys[#r.keys + 1] = k end
                end
            end
        end
        while r.cur or r.ci <= #r.keys do
            if r.out then return false end
            if r.cur then
                if not readBox(r) then return false end
            else
                local k = r.keys[r.ci]
                r.ci = r.ci + 1
                if not r.seen[k] then
                    local c = nil
                    pcall(function() c = St.ResolveBin(St.ParseKey(k)) end)
                    openBox(r, c)
                end
            end
        end
        r.phase = "tail"
    end
    if r.phase == "tail" then
        if r.out then return false end
        local data = r.data
        bc.dungKey = type(data.dungCrate) == "string" and data.dungCrate or nil   -- NPC Crew's manure crate (Animals tab)
        bc.feeders = amPlaces(bc.zone, "ammoMakerBirdFeeder", "ammomaker_BirdFeeder")
        bc.beds = amPlaces(bc.zone, "ammoMakerNitreBeds", "ammomaker_NitreBed")
        bc.electro = amPlaces(bc.zone, "ammoMakerElectrolysisSetups", "ammomaker_ElectrolysisSetup")
        for _, p in ipairs(bc.electro) do if powered(p) then bc.powered = bc.powered + 1 end end
        bc.st = r.w.n
        bc.manure = M.manureOf(bc)
        if bc.refs >= PC.MAX_REFS then sayOnce("piperefs|" .. bc.key, "base storage holds more than " .. PC.MAX_REFS
            .. " items: all " .. bc.reads .. " are counted, the crew takes from the first " .. PC.MAX_REFS .. " read") end
        r.phase = "done"
    end
    return r.phase == "done"
end

-- whatever waited for a read (the hourly pass, the day's report): an error in one never stops the others
local function runWaiting(cbs, bc)
    for _, cb in ipairs(cbs) do
        local ok, err = pcall(cb, bc)
        if not ok then sayOnce("pipehour|" .. tostring(err), "crew pipelines hourly pass error: " .. tostring(err)) end
    end
end

-- a read is in: it replaces the base's last one in one step
local function finish(r)
    local bc = r.bc
    if READS[bc.key] == r then READS[bc.key] = nil end
    if bc.zone then STN[bc.key] = { hour = bc.hour, n = r.w.n } end
    if not r.sync and replay then replay(r) end
    BC[bc.key] = bc
    if r.stale then bc.hour = -1 end   -- a box was marked while it ran: the next ask reads again
    -- a read that held a frame longer than SLOW_MS says so: in one go all of it, a slice per tick its worst tick
    if (r.sync and r.ms or r.worst) > PC.SLOW_MS then
        print(TAG .. "base read took " .. r.ms .. " ms " .. (r.sync and "in one go" or ("over " .. r.ticks .. " ticks, worst tick "
            .. r.worst .. " ms")) .. " (" .. #bc.list .. " containers, " .. bc.reads .. " items, base " .. bc.key .. ")")
    end
    runWaiting(r.cbs, bc)
end

local function stopTicking()
    if not ticking then return end
    ticking = false
    pcall(function() Events.OnTick.Remove(onTick) end)
end
local function startTicking()
    if ticking then return end
    ticking = true
    pcall(function() Events.OnTick.Add(onTick) end)
end

-- a read in one go (M.scanBase: tests, and a click that must answer now). The game's own reads all run a slice per
-- tick (whenRead). A read of it in progress is dropped, and whatever waited for that one gets this one.
local function readNow(site, player, cb)
    local key = siteKey(site)
    local old = READS[key]
    READS[key] = nil
    local t0 = msNow()
    local r = newRead(site, player, true)
    if old then r.cbs = old.cbs end
    if cb then r.cbs[#r.cbs + 1] = cb end
    if r.phase ~= "done" then step(r) end
    r.ms = msNow() - t0
    finish(r)
    return r.bc
end
M.scanBase = readNow

-- this hour's read of a base, a slice per tick (one at a time, whoever asks; readers keep the last complete read
-- meanwhile); cb(bc) once it is in. The first read of a base runs a slice per tick too (2 Dec 2026; the last argument,
-- once 81_CrewCatchUp's way of asking for that, is no longer needed)
local function whenRead(site, player, cb)
    local key = siteKey(site)
    local r = READS[key]
    if r then
        if cb then r.cbs[#r.cbs + 1] = cb end
        return
    end
    local t0 = msNow()
    r = newRead(site, player, false)
    r.ms = msNow() - t0
    if cb then r.cbs[#r.cbs + 1] = cb end
    if r.phase == "done" then finish(r); return end   -- no base area: nothing to walk
    READS[key] = r
    readQ[#readQ + 1] = key
    startTicking()
end
M.whenRead = whenRead

-- the next slice of the first read waiting; the handler is on only while a read runs
onTick = function()
    local key = readQ[1]
    while key ~= nil and READS[key] == nil do table.remove(readQ, 1); key = readQ[1] end
    if key == nil then stopTicking(); return end
    local r = READS[key]
    local t0 = msNow()
    local ok, done = pcall(step, r)
    local dt = msNow() - t0
    r.ticks, r.ms = r.ticks + 1, r.ms + dt
    if dt > r.worst then r.worst = dt end
    if ok and not done then return end
    table.remove(readQ, 1)
    if ok then
        finish(r)
    else
        -- never half used: the last complete read stays for the rest of the hour, and whatever waited gets it
        READS[key] = nil
        local last = BC[key]
        if last then last.hour = r.bc.hour end
        sayOnce("readerr|" .. tostring(done), "the base read stopped (" .. tostring(done) .. "): the last complete read stays"
            .. " until the next hour")
        runWaiting(r.cbs, last)
    end
    -- nothing else waiting (whatever waited may have asked for another base): the handler comes off now
    while readQ[1] ~= nil and READS[readQ[1]] == nil do table.remove(readQ, 1) end
    if readQ[1] == nil then stopTicking() end
end
M._readTick = function() if onTick then onTick() end end

-- no read in progress (the pipelines switched, a game loaded): whatever waited gets nil
local function dropReads()
    for k, r in pairs(READS) do
        READS[k] = nil
        runWaiting(r.cbs, nil)
    end
    for i = #readQ, 1, -1 do readQ[i] = nil end
    stopTicking()
end

-- the crew took a type out of a base while its next read ran: the read checks that type again at the swap
local function tookOut(bc, ft)
    local r = bc and READS[bc.key]
    if r and r.bc ~= bc and ft ~= nil then r.took[ft] = true end
end

-- the base cache for a worker, or nil: read once a game hour, a slice per tick; the last complete read serves until
-- the new one is in. nil until the base's first read is in (it starts here; a few seconds after loading). Batches that
-- start and things the crew makes or moves adjust it (takeGood, indexAdd, liveCheck); the next hour's read finds the
-- rest.
local function baseFor(z)
    local site = siteOf(z)
    if not site then return nil end
    local bc = BC[siteKey(site)]
    if not bc or bc.hour ~= hourNow() then whenRead(site, player0()) end
    return bc
end
M.baseFor = baseFor

-- ---------- the one storage read, shared (2 Dec 2026) ----------
-- King's log, 2 Dec 2026: base storage was read three times a game hour (69's restock in 63's pass, 54's labels and
-- this file's read), each in one frame. 63_CrewAutoJobs, 69_CrewRestock and 54_CrewQoL now use this file's read.
-- storeOf(site): the base's last complete read, or nil (never starts one).
function M.storeOf(site)
    if type(site) ~= "table" or site.x == nil or site.y == nil then return nil end
    return BC[siteKey(site)]
end
-- storeList(): the last complete read of every crew base read since loading (76_CrewEconomy: the food in calories)
function M.storeList()
    local out = {}
    for _, bc in pairs(BC) do out[#out + 1] = bc end
    return out
end
-- afterReads(sites, player, cb): cb(reads) once every base in sites ({ site } or { { site = site } }) has this hour's
-- read in, keyed by the read's key; each read runs a slice per tick, one at a time. A read already in this hour is used
-- as it is. cb runs from the tick that finishes the last read, or now when all are in already.
function M.afterReads(sites, player, cb)
    local out, waiting, fired = {}, 1, false
    local function one()
        waiting = waiting - 1
        if waiting <= 0 and not fired then
            fired = true
            if cb then cb(out) end
        end
    end
    local asked = {}
    for _, x in ipairs(type(sites) == "table" and sites or {}) do
        local site = (type(x) == "table" and type(x.site) == "table") and x.site or x
        if type(site) == "table" and site.x ~= nil and site.y ~= nil then
            local k = siteKey(site)
            if not asked[k] then
                asked[k] = true
                local bc = BC[k]
                if bc and bc.hour == hourNow() and not READS[k] then
                    out[k] = bc
                else
                    waiting = waiting + 1
                    whenRead(site, player or player0(), function(nb)
                        out[k] = nb
                        one()
                    end)
                end
            end
        end
    end
    one()
end

local function creditOf(bc)
    local P = pipeData()
    if not P then return {} end
    if type(P.credit[bc.key]) ~= "table" then P.credit[bc.key] = {} end
    return P.credit[bc.key]
end

-- the units of a type a base's index holds. King's log, 1 Dec 2026: "__mul not defined for operands in haveOf", ~40
-- times, from the hourly pass (breakDown -> mayBreak) and from the window (chainStatus and wanted, in pairs): a count
-- or a good's per that was not a number stopped the hourly pass and the window. A count that is not a finite number is
-- now counted again from the type's items (none: 0), and the console says once which type held what, so the next log
-- names the source.
local function unitsOf(bc, ft)
    local e = bc.byType[ft]
    if e == nil then return 0 end
    local n = type(e) == "table" and num(e.n) or nil
    if n then return n end
    sayOnce("badcount|" .. tostring(ft), "the base index held a count that is not a number for " .. tostring(ft) .. " ("
        .. type(e) .. (type(e) == "table" and (", n = " .. type(e.n) .. " " .. tostring(e.n)) or "") .. "): counted again"
        .. " from its items")
    return entryOf(bc, ft).n
end
local function perOf(key, a)
    local p = num(a.per)
    if p then return p end
    sayOnce("badper|" .. tostring(key), "the good " .. tostring(key) .. " has a per that is not a number (" .. type(a.per) .. " "
        .. tostring(a.per) .. "): counted as 1")
    return 1
end

-- how much of a good the base has (credit left from an opened stack or can counts too); never throws
local function haveOf(bc, key)
    if type(bc) ~= "table" or type(bc.byType) ~= "table" then return 0 end
    local n = num(tonumber(creditOf(bc)[key])) or 0
    for _, a in ipairs(goodOf(key)) do
        if type(a) == "table" then n = n + unitsOf(bc, a.ft) * perOf(key, a) end
    end
    return n
end
M.haveOf = haveOf

-- ---------- the ledger: made and used per day, for chainStatus's 7-day averages ----------
local function book(group, made, used)
    local P = pipeData()
    local today = M.today()
    if not (P and today) then return end
    local day = P.led[today]
    if type(day) ~= "table" then
        day = {}
        P.led[today] = day
        if P.start == nil then P.start = today end
        local old = {}
        for k in pairs(P.led) do if (tonumber(k) or today) <= today - PC.LEDGER_DAYS then old[#old + 1] = k end end
        for i = 1, #old do P.led[old[i]] = nil end
    end
    local r = day[group]
    if type(r) ~= "table" then r = { m = 0, u = 0 }; day[group] = r end
    r.m, r.u = r.m + (made or 0), r.u + (used or 0)
end
M.book = book

local function perDay(group)
    local P = pipeData()
    local today = M.today()
    if not (P and today) then return 0, 0 end
    local m, u = 0, 0
    for k = today - PC.LEDGER_DAYS + 1, today do
        local r = type(P.led[k]) == "table" and P.led[k][group] or nil
        if type(r) == "table" then m, u = m + (r.m or 0), u + (r.u or 0) end
    end
    local days = math.max(1, math.min(PC.LEDGER_DAYS, today - (tonumber(P.start) or today) + 1))
    return m / days, u / days
end
M.perDay = perDay

-- ---------- moving items ----------
local function removeItem(c, it)
    local ok = false
    pcall(function() c:Remove(it); ok = true end)
    return ok
end
-- adds n of a type to a container: how many went in, and the items
local function addTo(c, ft, n)
    local got, its = 0, {}
    for _ = 1, n or 1 do
        local it = nil
        pcall(function() it = c:AddItem(ft) end)
        if it == nil then break end
        got = got + 1
        its[got] = it
    end
    return got, its
end
local function stillIn(c, it)
    local y = true
    pcall(function() y = c:contains(it) == true end)
    return y
end
-- things the crew made or moved into src count at once, each with its reference (so they can be taken this hour too);
-- the base is not read again for them
local function indexAdd(bc, ft, src, its)
    if not (src and type(its) == "table" and #its > 0) then return end
    local e = entryOf(bc, ft)
    for i = 1, #its do
        local u = USES[ft] and usesOf(its[i]) or 1
        e.n, e.items = e.n + u, e.items + 1
        e.refs[#e.refs + 1] = { s = src, it = its[i], u = u }
    end
    -- filed while the base's next read runs (it may have passed that box already): the read gets it at the swap
    local r = READS[bc.key]
    if r and r.bc ~= bc then r.adds[#r.adds + 1] = { ft = ft, key = src.key, its = its } end
end
-- one type's entry checked against the boxes: gone items leave it, drainables' uses are read again; its units
local function relive(bc, ft)
    local e = bc.byType[ft]
    if e == nil then return 0 end
    e = entryOf(bc, ft)
    local refs, sum = e.refs, 0
    for i = #refs, 1, -1 do
        local r = refs[i]
        local u = 0
        if type(r) == "table" and type(r.s) == "table" and stillIn(r.s.c, r.it) then u = USES[ft] and usesOf(r.it) or 1 end
        if u > 0 then r.u = u; sum = sum + u else table.remove(refs, i) end
    end
    -- what was counted without a reference (PC.REFS_EACH) stays counted until the next read
    e.n, e.items = sum + (num(e.cutN) or 0), #refs + (num(e.cutI) or 0)
    return e.n
end
-- what the crew filed or took while a read ran, applied to it at the swap: an item filed into a box the read lists is
-- added unless the read counted it already; a type taken is checked against the boxes again
replay = function(r)
    local bc = r.bc
    if #r.adds > 0 then
        local byKey = {}
        for _, s in ipairs(bc.list) do byKey[s.key] = s end
        for _, a in ipairs(r.adds) do
            local s = byKey[a.key]
            if s then
                local have = {}
                local e = bc.byType[a.ft]
                if type(e) == "table" and type(e.refs) == "table" then
                    for _, x in ipairs(e.refs) do if type(x) == "table" and x.it ~= nil then have[x.it] = true end end
                end
                local its = {}
                for _, it in ipairs(a.its) do if not have[it] and stillIn(s.c, it) then its[#its + 1] = it end end
                indexAdd(bc, a.ft, s, its)
            end
        end
    end
    for ft in pairs(r.took) do relive(bc, ft) end
end
-- taken(bc, ft): another file moved items of type ft out of the base's boxes (69's restock): the type is checked
-- against the boxes again now, and again at the swap if a read runs
function M.taken(bc, ft)
    if type(bc) ~= "table" or type(bc.byType) ~= "table" or type(ft) ~= "string" then return end
    tookOut(bc, ft)
    relive(bc, ft)
end
local function moveItem(src, dst, it, ft)
    local ok = false
    pcall(function()
        local St = BanditsNPC.Storage
        if isFn(St, "MoveItem") then ok = St.MoveItem(src, dst, it) and not stillIn(src, it) end
    end)
    if ok then return true end
    if not stillIn(src, it) or not removeItem(src, it) then return false end
    if addTo(dst, ft, 1) == 1 then return true end
    pcall(function() src:AddItem(it) end)   -- the target refused it: put it back
    return false
end
-- ---------- filing new things (King, 1 Dec 2026 review: never into the box nearest him, never a fridge) ----------
-- room for w kg in a container (the effective capacity, as vanilla's transfer checks it)
local function roomFor(c, w)
    local cap, used = 0, 0
    pcall(function() cap = c:getEffectiveCapacity(player0()) end)
    if not (tonumber(cap) and cap > 0) then pcall(function() cap = c:getCapacity() end) end
    pcall(function() used = c:getCapacityWeight() end)
    return (tonumber(cap) or 0) - (tonumber(used) or 0) + EPS >= w
end
-- the base container a new item goes into: its home by the sorter's tags (EmpireSortAll: the narrowest tag for its
-- kind, PRIMARY first, else an untagged box), with room for it. Never a fridge or freezer, a "never salvage" box, a
-- salvage bin or the manure crate. Without the sorter: the first such box with room. nil when none has room.
local function homeFor(bc, it)
    if type(bc) ~= "table" or type(bc.list) ~= "table" then return nil end   -- no read of the base yet
    local srcs, conts = {}, {}
    for _, s in ipairs(bc.list) do
        if not (s.bin or s.keep or s.dungOnly or s.cold) then srcs[#srcs + 1] = s; conts[#conts + 1] = s.c end
    end
    local ES = EmpireSortAll
    if type(ES) == "table" and isFn(ES.storage, "homeFor") then
        local ok, c = pcall(ES.storage.homeFor, it, conts, player0())
        if ok then
            for i = 1, #conts do if conts[i] == c then return srcs[i] end end
            return nil
        end
    end
    local w = weightOf(it)
    for _, s in ipairs(srcs) do if roomFor(s.c, w) then return s end end
    return nil
end
M.homeFor = homeFor
-- n new things of one type (a batch's by-product, car parts, a rare find) into their home; returns how many went in.
-- rare: marked as a rare find (never broken down)
local function fileNew(bc, ft, n, rare)
    local got = 0
    if type(bc) ~= "table" or type(bc.list) ~= "table" then return got end   -- no read of the base yet
    for _ = 1, n or 1 do
        local it = nil
        pcall(function() it = instanceItem(ft) end)
        if it == nil then break end
        if rare then pcall(function() it:getModData().empireRare = true end) end
        local dst = homeFor(bc, it)
        if not dst then
            sayOnce("noroom|" .. bc.key .. "|" .. ft, "base storage has no room for " .. shortOf(ft)
                .. ": the crew left it behind (make room, or tag a box for it in the sorter)")
            break
        end
        local ok = false
        pcall(function() ok = dst.c:AddItem(it) ~= nil end)
        if not ok then break end
        got = got + 1
        indexAdd(bc, ft, dst, { it })
    end
    return got
end
M.fileNew = fileNew

-- leaves `left` uses in a drainable (B42 setCurrentUses, else the older used-delta)
local function setUses(it, left)
    if pcall(function() it:setCurrentUses(left) end) then return true end
    return (pcall(function() it:setUsedDelta(left * it:getUseDelta()) end))
end

-- takes `need` units of a good from the base; adds the items taken to used ({ [ft] = n }); returns the units still short
local function takeGood(bc, key, need, used)
    local cr = creditOf(bc)
    local c0 = num(tonumber(cr[key])) or 0
    local fromCredit = math.min(c0, need)
    cr[key] = c0 - fromCredit
    need = need - fromCredit
    for _, a in ipairs(goodOf(key)) do
        local e = bc.byType[a.ft]
        if e ~= nil then e = entryOf(bc, a.ft) end
        local per = perOf(key, a)
        local refs = e and e.refs or {}
        local i = #refs
        while need > EPS and i >= 1 do
            local r = refs[i]
            local take = 0
            if type(r) == "table" and type(r.s) == "table" and (num(r.u) or 0) > 0 and stillIn(r.s.c, r.it) then
                if a.uses then
                    take = math.min(r.u, math.ceil(need / per - EPS))
                    local left = r.u - take
                    if left <= 0 then
                        if not removeItem(r.s.c, r.it) then take = 0 end
                    elseif not setUses(r.it, left) then
                        take = 0
                    end
                else
                    take = removeItem(r.s.c, r.it) and 1 or 0
                end
            end
            if take > 0 then
                r.u = r.u - take
                e.n = e.n - take
                used[a.ft] = (used[a.ft] or 0) + take
                need = need - take * per
                tookOut(bc, a.ft)
            end
            if type(r) ~= "table" or not ((num(r.u) or 0) > 0) or take == 0 then
                if type(r) == "table" and not ((num(r.u) or 0) > 0) then e.items = e.items - 1 end
                table.remove(refs, i)
            end
            i = math.min(i - 1, #refs)
        end
    end
    if need < -EPS then cr[key] = (tonumber(cr[key]) or 0) - need; need = 0 end   -- an opened stack or can: the rest is credit
    return need > EPS and need or 0
end

-- may she start one batch of this line (the hour's count of the base): true, or false + the plain reason + the short
-- good's group + the good (or station) itself
local function canMake(bc, name, count)
    local ins = inputsFor(name, count)
    if not ins then return true end
    local need = ins.station
    if need == "electro" and (bc.powered or 0) < 1 then
        return false, (#bc.electro > 0) and "the Electrolysis Setup has no power" or "build an Electrolysis Setup (needs power)", "electro", "electro"
    elseif need and need ~= "electro" and M.STATION[need] and ((bc.st or {})[need] or 0) < 1 then
        return false, "needs " .. M.STATION[need].word .. " in the base", need, need
    end
    for i = 1, #ins do
        local key, n = ins[i][1], ins[i][2]
        local g = goodOf(key)
        local h = haveOf(bc, key) - (g.keep or 0)   -- a reserve (fertilizer for the farm) is never taken
        if h + EPS < n then
            return false, "short of " .. g.label .. " (needs " .. fmt1(n) .. ", base has " .. fmt1(math.max(0, floor(h + EPS)))
                .. (g.keep and (" over the " .. g.keep .. " kept") or "") .. ")", groupOf(key), key
        end
    end
    return true
end
M.canMake = canMake

-- a good as base storage holds it now: every indexed item is looked at (still there, its uses), gone ones leave the
-- index, so the hour's count is right again for every maker's next pick. Credit from an opened stack counts.
local function liveHave(bc, key)
    if type(bc) ~= "table" or type(bc.byType) ~= "table" then return 0 end
    local n = num(tonumber(creditOf(bc)[key])) or 0
    for _, a in ipairs(goodOf(key)) do
        if type(a) == "table" and bc.byType[a.ft] ~= nil then n = n + relive(bc, a.ft) * perOf(key, a) end
    end
    return n
end
-- a batch's inputs against base storage as it is now (not the hour's count): true, or false + why + group + good
local function liveCheck(bc, name, count)
    local ins = inputsFor(name, count)
    if not ins then return true end
    for i = 1, #ins do
        local key, n = ins[i][1], ins[i][2]
        local g = goodOf(key)
        local live = liveHave(bc, key) - (g.keep or 0)
        if live + EPS < n then
            return false, "short of " .. g.label .. " (needs " .. fmt1(n) .. ", base has " .. fmt1(math.max(0, floor(live + EPS)))
                .. (g.keep and (" over the " .. g.keep .. " kept") or "") .. ")", groupOf(key), key
        end
    end
    return true
end
M.liveCheck = liveCheck

-- takes one batch's inputs; returns the items used ({ [ft] = n }). M.liveGate checked them against base storage as it
-- is now just before (in the same tick), so nothing is short here
function M.pipeTake(zombie, name, count)
    local bc = baseFor(zombie)
    local ins = inputsFor(name, count)
    if not (bc and ins) then return nil end
    local used = {}
    for i = 1, #ins do
        local left = takeGood(bc, ins[i][1], ins[i][2], used)
        book(groupOf(ins[i][1]), 0, ins[i][2] - left)
        if left > 0 then sayOnce("took|" .. name .. "|" .. tostring(M.today()), name .. ": " .. goodOf(ins[i][1]).label
            .. " went missing while the batch's inputs were taken") end
    end
    for _, b in ipairs(ins.by or {}) do
        if b[2] > 0 then book(groupOf(b[1]), fileNew(bc, b[1], b[2]), 0) end
    end
    return used
end

-- ---------- the view: chain lines, short lines ----------
local function chainWanted(bc, l)
    if l.chain == "always" then return M.canMake(bc, l.name, l.n) == true end   -- only while the base has its input
    if bc.reloaders < 1 then return false end
    if l.chain == "powder" then return true end
    if l.chain == "primer" then
        if not M.primersOn() then return false end
        if l.size then return bc.need[AMP .. "Primer" .. l.size] == true end
        return true
    end
    if l.chain == "part" then return bc.need[l.out] == true end
    return false
end

-- links of the chains that are ordinary work lines (not pipeline-only), offered the same way: Scavenge Gunpowder turns
-- the nitre, charcoal powder and sulfur into the cans the reloaders' grains come from (the one link from nitre to
-- rounds no standing order has by default)
M.CHAIN_EXTRA = {
    { st = "chemistry", name = "Scavenge Gunpowder", keep = 20, chain = "powder" },
    { st = "science", name = "Scavenge Gunpowder", keep = 20, chain = "powder" },
}
-- plan entries for her trade's chain lines that are not in her standing order (offered at their keep targets)
function M.autoLines(bc, st, plan)
    local out = {}
    if not bc then return out end
    local inPlan = {}
    for i = 1, #plan do if type(plan[i]) == "table" then inPlan[plan[i].name] = true end end
    for _, list in ipairs({ M.PIPE_LINES, M.CHAIN_EXTRA }) do
        for _, l in ipairs(list) do
            local line = REG[st] and REG[st][l.name]
            if l.st == st and l.chain and not inPlan[l.name] and line and line.live and chainWanted(bc, l) and recipeOf(st, l.name) then
                inPlan[l.name] = true
                out[#out + 1] = { name = l.name, target = l.keep, auto = true }
            end
        end
    end
    return out
end

-- breaking junk down: which trade takes which kind
local BREAK_CLS = { mechanical = { metal = true, brass = true }, electronics = { electronics = true },
    tailoring = { clothing = true }, carpentry = { wood = true }, chemistry = { paper = true }, science = { paper = true } }
local function breakBudget(m)
    local today = M.today()
    if m.bdDay ~= today then m.bdDay, m.bdSpent = today, 0 end
    return math.max(0, (tonumber(m.pts) or 0) * PC.BREAK_SHARE - (tonumber(m.bdSpent) or 0))
end
-- may this junk item be broken down now (keep counts, the library copy, the stock caps)
local function mayBreak(bc, j)
    if j.s.bin then return true end
    local e = bc.byType[j.ft]
    if e ~= nil then e = entryOf(bc, j.ft) end
    if j.cls.keep and e and e.items <= j.cls.keep then return false end
    if j.cls.library and e and e.items <= PC.LIBRARY then return false end
    if j.cls.book then return true end
    local cap = PC.BREAK_CAP[j.cls.out1]
    return not (cap and haveOf(bc, j.cls.out1) >= cap)
end

-- ---------- junk: what may be broken down, and into what ----------
-- the hard never-list (salvage bins too): weapons, ammo, gun parts, explosives, food, drink, medicine, seeds, keys, maps
local HARD_CAT = { Weapon = true, WeaponCrafted = true, SportsWeapon = true, Ammo = true, WeaponPart = true,
    Explosives = true, Food = true, FirstAid = true, Bandage = true, Wound = true, Gardening = true, Security = true,
    Cartography = true, WaterContainer = true, Corpse = true, Bug = true, AnimalPart = true, AnimalPartWeapon = true }
local NOT_JUNK = {}   -- crew materials and goods are never broken down
for _, g in pairs(GOODS) do for _, a in ipairs(g) do NOT_JUNK[a.ft] = true end end
for _, ft in ipairs({ "Base.ElectronicsScrap", "Base.ElectricWire", "Base.Amplifier", "Base.Battery", "Base.Thread",
    "Base.DenimStrips", "Base.LeatherStrips", "Base.Nails", "Base.MetalBar", "Base.MetalPipe", "Base.Twine",
    "Base.Generator", "Base.CarBattery1", "Base.CarBattery2", "Base.CarBattery3", "Base.SheetPaper2", "Base.LightBulb",
    "Base.BlowTorch", "Base.PropaneTank", "Base.WeldingRods" }) do NOT_JUNK[ft] = true end
local TOOL_TAGS = { "base:scissors", "base:screwdriver", "base:hammer", "base:saw", "base:sharpknife", "base:sewingneedle",
    "base:canopener", "base:pliers", "base:wrench", "base:metalsaw", "base:sheetmetalsnips", "base:smallsaw", "base:crudesaw",
    "base:mortarpestle", "base:blowtorch" }
-- Outside salvage bins only plain junk is broken down: an allow-list by vanilla 42.22.2 item, each with its display
-- category (scripts/generated/items). A kitchen knife, a frying pan or a spoon is a HandWeapon (CookingWeapon) and stays;
-- so does anything not listed (a modded item, a lantern, an umbrella, a jar lid). Keep counts: KEEP_COOKWARE of each
-- cookware, KEEP_TINS cans.
local JUNK_METAL = {
    cook = { "BakingPan", "BakingTray", "CheeseGrater", "Corkscrew", "GrillBrush", "Kettle", "Kettle_Copper", "Ladle",
        "MuffinTray", "PizzaCutter", "Pot", "PotForged", "RoastingPan", "Strainer", "Whisk" },
    tin = { "TinCanEmpty", "PopEmpty", "Pop2Empty", "Pop3Empty", "WaterRationCanEmpty" },
    junk = { "Bell", "Razor", "Stapler" },
}
local JUNK_WOOD = { CuttingBoardWooden = "cook", WoodenSpoon = "cook", WoodenFork = "cook", Chopsticks = "cook",
    SkewersWooden = "cook" }
local METAL_OF = {}
for kind, list in pairs(JUNK_METAL) do for _, t in ipairs(list) do METAL_OF["Base." .. t] = kind end end
local JUNK_CAT = { Cooking = true, Household = true, Junk = true }
-- electronics: small gadgets only (vanilla tags), never a radio, a walkie-talkie, a light, a generator or a battery
local GADGET_TAGS = { "base:miscelectronic", "base:camera", "base:tvremote" }
local GADGET_CAT = { Electronics = true, Junk = true, Household = true }
-- rare finds (M.RARE, below) and the kit they stand for are kept outside salvage bins: the set is built on first use
local RARE_FT = nil
-- RecycleBrass (Ammo Maker): brass per item, its 1 plus the item's extra
local BRASS = { ToyBadge = 2, Badge = 2, Medal_Bronze = 3, Medal_Silver = 3, Medal_Gold = 3, Padlock = 3, BrassScrap = 5,
    BrassNameplate = 10, Doorknob = 10, Trumpet = 10, Saxophone = 30, TrophyBronze = 30, TrophySilver = 30, TrophyGold = 30 }
-- MakeFilterPaper (Ammo Maker): the paper it takes and the filter paper it gives
local PAPER = { SheetPaper2 = 1, IndexCard = 1, Note = 1, Paperwork = 1, LetterHandwritten = 1, Doodle = 1, DoodleKids = 1,
    StockCertificate = 1, Brochure = 1, GenericMail = 1, ParkingTicket = 1, SpeedingTicket = 1, MenuCard = 1,
    Notepad = 2, Notebook = 10, Journal = 20 }
-- broken car parts (condition 0) -> metal. panel: doors, hoods, trunk lids; tank: gas tanks, mufflers; small: brakes,
-- suspension; tyre: the steel in a tyre
local CAR_SCRAP = { FrontCarDoor = "panel", RearCarDoor = "panel", RearCarDoorDouble = "panel", EngineDoor = "panel",
    TrunkDoor = "panel", SmallGasTank = "tank", NormalGasTank = "tank", BigGasTank = "tank", OldCarMuffler = "tank",
    NormalCarMuffler = "tank", ModernCarMuffler = "tank", OldBrake = "small", NormalBrake = "small", ModernBrake = "small",
    NormalSuspension = "small", ModernSuspension = "small", OldTire = "tyre", NormalTire = "tyre", ModernTire = "tyre" }
M.BRASS, M.PAPER, M.CAR_SCRAP = BRASS, PAPER, CAR_SCRAP

local function hardNo(it, ft, cat)
    if favourite(it) or HARD_CAT[cat] or NOT_JUNK[ft] then return true end
    local eq = false
    pcall(function() eq = it:isEquipped() == true end)
    if eq then return true end
    if isA(it, "Food") or isA(it, "Key") or isA(it, "MapItem") or isA(it, "WeaponPart") then return true end
    if isA(it, "HandWeapon") then
        local ranged = false
        pcall(function() ranged = it:isRanged() == true end)
        if ranged then return true end
    end
    if hasTag(it, "base:isseed") then return true end
    if isA(it, "InventoryContainer") then
        local full = true
        pcall(function() full = it:getItemContainer():getItems():size() > 0 end)
        if full then return true end
    end
    return false
end
M.hardNo = hardNo

local function isTool(it)
    for _, t in ipairs(TOOL_TAGS) do if hasTag(it, t) then return true end end
    return false
end

-- kept outside salvage bins whatever it is: any weapon (a brass trumpet too), a radio or walkie-talkie, a light, a bag,
-- leather, a memento (medals, trophies and badges are Ammo Maker brass only from a salvage bin), furniture, protective
-- clothing and accessories, a rare find (marked, or a rare-find item)
local function kit(it, ft, cat)
    if isA(it, "HandWeapon") or isA(it, "Radio") or isA(it, "InventoryContainer") then return true end
    if cat == "Communications" or cat == "LightSource" or cat == "Bag" or cat == "Memento" or cat == "Furniture"
       or cat == "ProtectiveGear" or cat == "Accessory" or cat == "Camping" then return true end
    if hasTag(it, "base:flashlight") or hasTag(it, "base:ripclothingleather") then return true end
    local rare = false
    pcall(function() rare = it:getModData().empireRare == true end)
    if rare then return true end
    if not RARE_FT then
        RARE_FT = {}
        for _, list in pairs(M.RARE) do
            for _, r in ipairs(list) do
                for _, x in ipairs(r[1]) do
                    local t = shortOf(x)
                    if not (t:find("^Book") or t:find("Mag%d+$")) then RARE_FT[x] = true end   -- books: the library rule
                end
            end
        end
    end
    return RARE_FT[ft] == true
end

-- the recipes a magazine teaches: true when the player knows them all, false when not (or the check fails), nil when
-- it teaches none
local function allKnown(it, player)
    local list, n = nil, 0
    local ok0 = pcall(function()
        list = it:getTeachedRecipes()
        n = list and list:size() or 0
    end)
    if not ok0 then return false end
    if n == 0 then return nil end
    local ok, all = pcall(function()
        local known = player:getKnownRecipes()
        for i = 0, n - 1 do if not known:contains(list:get(i)) then return false end end
        return true
    end)
    return ok and all == true
end

-- a notebook or journal someone wrote in, or a renamed paper: kept
local function written(it)
    local y = false
    pcall(function() if it:isCustomName() == true then y = true end end)
    pcall(function() local p = it:getCustomPages(); if p and p:size() > 0 then y = true end end)
    return y
end

-- the class of a junk item and what it breaks into, or nil. src.bin: a salvage bin (only the hard never-list applies)
classify = function(it, ft, src)
    if src.keep then return nil end
    local cat = catOf(it)
    if hardNo(it, ft, cat) then return nil end
    local t = shortOf(ft)
    local bin = src.bin == true
    if not bin and kit(it, ft, cat) then return nil end
    -- paper: books, magazines, newspapers, notebooks, loose paper
    if PAPER[t] or cat == "Literature" or cat == "SkillBook" or cat == "RecipeResource" then
        local fp = have(AMP .. "FilterPaper") and AMP .. "FilterPaper" or "Base.SheetPaper2"
        if not bin and written(it) then return nil end
        local n = PAPER[t] or math.max(1, floor(weightOf(it) * PC.PAPER_KG + 0.5))
        local skill = t:match("^Book(%a+)%d+$")
        if cat == "SkillBook" or skill then
            return { cls = "paper", out = { { fp, n } }, book = skill or t, library = not bin, out1 = "filterpaper" }
        end
        local known = allKnown(it, player0())
        if known == false and not bin then return nil end   -- a recipe magazine King hasn't learned (or can't tell)
        if known == nil and cat == "RecipeResource" and not bin then return nil end
        return { cls = "paper", out = { { fp, n } }, out1 = "filterpaper" }
    end
    if BRASS[t] and have(AMP .. "RecBrass") then
        local opt = t ~= "Doorknob"
        if not opt then pcall(function() opt = SandboxVars.ammomakerOptions.BrassDoorknobs == true end) end
        if opt then return { cls = "brass", out = { { AMP .. "RecBrass", BRASS[t] } }, out1 = "brass" } end
    end
    -- car parts: only broken ones (condition 0); working parts are King's to fit or salvage himself
    if cat == "VehicleMaintenance" then
        local kind = CAR_SCRAP[t:match("^(%a+)%d$") or ""]
        if not kind then
            if bin then return { cls = "metal", out = { { "Base.ScrapMetal", math.max(0.25, weightOf(it) / 5) } }, out1 = "scrap" } end
            return nil
        end
        local cond = nil
        pcall(function() cond = tonumber(it:getCondition()) end)
        if not bin and not (cond and cond <= 0) then return nil end
        local w = weightOf(it)
        local out = (kind == "panel" and { { "Base.SheetMetal", w / 10 }, { "Base.ScrapMetal", 2 } })
            or (kind == "tank" and { { "Base.SheetMetal", 0.5 }, { "Base.ScrapMetal", w / 5 } })
            or (kind == "small" and { { "Base.ScrapMetal", 2 } }) or { { "Base.ScrapMetal", 1 } }
        return { cls = "metal", out = out, out1 = "scrap", car = true }
    end
    -- clothing by fabric (vanilla RipClothing / RipDenimClothing). Outside bins: plain cotton and denim clothes only
    -- (not leather, not protective: bite defence over 10 or scratch over 20), KEEP_CLOTHES of each kept
    local fabric = (hasTag(it, "base:ripclothingcotton") and "Base.RippedSheets")
        or (hasTag(it, "base:ripclothingdenim") and "Base.DenimStrips")
        or (hasTag(it, "base:ripclothingleather") and "Base.LeatherStrips") or nil
    if not fabric and isA(it, "Clothing") then
        local fab = nil
        pcall(function() fab = tostring(it:getFabricType() or "") end)
        fabric = (fab == "Cotton" and "Base.RippedSheets") or (fab == "Denim" and "Base.DenimStrips")
            or (fab == "Leather" and "Base.LeatherStrips") or nil
    end
    if fabric then
        local keep = nil
        if not bin then
            local bite, scratch = 0, 0
            pcall(function() bite = tonumber(it:getBiteDefense()) or 0 end)
            pcall(function() scratch = tonumber(it:getScratchDefense()) or 0 end)
            if cat ~= "Clothing" or fabric == "Base.LeatherStrips" or bite > 10 or scratch > 20 then return nil end
            keep = PC.KEEP_CLOTHES
        end
        local parts = nil
        pcall(function() parts = tonumber(it:getNbrOfCoveredParts()) end)
        local n = clamp(floor(parts or 2), 1, 4)
        return { cls = "clothing", out = { { fabric, n }, { "Base.Thread", 0.25 } }, keep = keep,
            out1 = (fabric == "Base.RippedSheets") and "sheets" or fabric }
    end
    -- electronics (vanilla DismantleElectronics, extras averaged): outside bins small gadgets only
    local gadget = false
    for _, t in ipairs(GADGET_TAGS) do if hasTag(it, t) then gadget = true end end
    if bin and (isA(it, "Radio") or cat == "Communications") then
        if hasTag(it, "base:generator") then return nil end
        return { cls = "electronics", out = { { "Base.ElectronicsScrap", weightOf(it) >= 5 and 4 or 2 }, { "Base.ElectricWire", 0.5 } },
            out1 = "Base.ElectronicsScrap" }
    end
    if (gadget and GADGET_CAT[cat]) or (bin and (gadget or hasTag(it, "base:digital") or hasTag(it, "base:flashlight"))) then
        if hasTag(it, "base:generator") then return nil end
        local out = { { "Base.ElectronicsScrap", 1 } }
        if hasTag(it, "base:flashlight") then out[2] = { "Base.Battery", 0.5 } end
        return { cls = "electronics", out = out, keep = (not bin) and PC.KEEP_TOOL or nil, out1 = "Base.ElectronicsScrap" }
    end
    -- metal: cookware, tin cans, plain metal junk -> scrap by vanilla MetalValue (30 a scrap)
    local mv = nil
    pcall(function() mv = tonumber(it:getMetalValue()) end)
    local kind = METAL_OF[ft]
    if (bin or (kind and JUNK_CAT[cat])) and ((mv and mv > 0) or hasTag(it, "base:hasmetal")) then
        local n = (mv and mv > 0) and mv / PC.SCRAP_VALUE or math.max(0.25, weightOf(it))
        local keep = nil
        if not bin then
            if kind == "tin" then keep = PC.KEEP_TINS
            elseif isTool(it) then keep = PC.KEEP_TOOL
            elseif kind == "cook" then keep = PC.KEEP_COOKWARE end
        end
        return { cls = "metal", out = { { "Base.ScrapMetal", n } }, keep = keep, out1 = "scrap" }
    end
    -- wood: wooden kitchen things and scraps -> planks by weight (a plank weighs 3)
    local wood = JUNK_WOOD[shortOf(ft)]
    if (bin or (wood and JUNK_CAT[cat] and ft:find("^Base%."))) and hasTag(it, "base:isfirefuel") then
        if not bin and isTool(it) then return nil end
        return { cls = "wood", out = { { "Base.Plank", weightOf(it) / PC.PLANK_KG } }, out1 = "planks",
            keep = (wood == "cook" and not bin) and PC.KEEP_COOKWARE or nil }
    end
    if bin then return { cls = "metal", out = { { "Base.ScrapMetal", math.max(0.25, weightOf(it) / 5) } }, out1 = "scrap" } end
    return nil
end
M.classify = function(it, ft, src) return classify(it, ft, src or {}) end

-- ---------- skill books: studied before they are pulped ----------
local BOOK_TRADE = { Carpentry = { "carpentry" }, Mechanic = { "mechanical" }, Electrician = { "electronics" },
    Tailoring = { "tailoring" }, MetalWelding = { "smithing" }, Blacksmith = { "smithing" },
    FirstAid = { "chemistry", "science" }, Aiming = { "reloading" }, Reloading = { "reloading" },
    Trapping = { "hunting" }, Tracking = { "hunting" }, Butchering = { "hunting" } }
M.BOOK_TRADE = BOOK_TRADE

-- her study bonus for a trade: +1 effective level per volume of her trade read, at most STUDY_MAX (our own data)
function M.studyOf(m, st)
    local s = type(m) == "table" and type(m.study) == "table" and m.study[st] or nil
    return type(s) == "table" and math.min(PC.STUDY_MAX, tonumber(s.n) or 0) or 0
end

local function study(ft, skill, members)
    local trades = BOOK_TRADE[skill or ""]
    if not trades then return nil end
    for _, w in ipairs(members or {}) do
        for _, tr in ipairs(trades) do
            local m = w.m
            if w.st == tr and type(m) == "table" then
                m.study = type(m.study) == "table" and m.study or {}
                local s = type(m.study[tr]) == "table" and m.study[tr] or { n = 0, books = {} }
                m.study[tr] = s
                if type(s.books) ~= "table" then s.books = {} end
                if not s.books[ft] and (tonumber(s.n) or 0) < PC.STUDY_MAX then
                    s.books[ft] = true
                    s.n = (tonumber(s.n) or 0) + 1
                    print(TAG .. tostring(m.name) .. " read " .. shortOf(ft) .. " before it was pulped: "
                        .. string.lower(M.TRADE[tr] or tr) .. " +" .. s.n .. " (at most +" .. PC.STUDY_MAX .. ")")
                    return m.name
                end
            end
        end
    end
    return nil
end

-- breaks junk down for one worker (salvage bins first, then base storage); returns the items broken down. A bonus on
-- top of her work: up to half her day's points' worth, never taken from the points her lines and runs use
local function breakDown(bc, w, members, today)
    local m, st = w.m, w.st
    local cls = BREAK_CLS[st]
    if not (cls and m) then return 0 end
    local budget = breakBudget(m)
    if budget + EPS < PC.BREAK_COST then return 0 end
    local cr = creditOf(bc)
    local done = 0
    for pass = 1, 2 do
        local i = 1
        while i <= #bc.junk and budget + EPS >= PC.BREAK_COST do
            local j = bc.junk[i]
            local go = cls[j.cls.cls] == true and ((pass == 1) == (j.s.bin == true)) and mayBreak(bc, j)
            if go and stillIn(j.s.c, j.it) and removeItem(j.s.c, j.it) then
                if j.cls.book then study(j.ft, j.cls.book, members) end
                if bc.byType[j.ft] ~= nil then
                    local e = entryOf(bc, j.ft)
                    e.n, e.items = e.n - 1, e.items - 1
                    tookOut(bc, j.ft)
                end
                for _, o in ipairs(j.cls.out) do
                    local key = "brk|" .. o[1]
                    local v = (tonumber(cr[key]) or 0) + o[2]
                    local whole = floor(v + EPS)
                    cr[key] = v - whole
                    if whole > 0 then
                        local got, its = addTo(j.s.c, o[1], whole)
                        indexAdd(bc, o[1], j.s, its)
                        book(groupOf(o[1]), got, 0)
                    end
                end
                book("loot:" .. j.cls.cls, 0, 1)
                table.remove(bc.junk, i)
                budget = budget - PC.BREAK_COST
                m.bdSpent = (tonumber(m.bdSpent) or 0) + PC.BREAK_COST
                done = done + 1
            else
                i = i + 1
            end
        end
    end
    if done > 0 then
        m.made = type(m.made) == "table" and m.made or {}
        m.rep = type(m.rep) == "table" and m.rep or {}
        m.made["junk broken down"] = (m.made["junk broken down"] or 0) + done
        m.rep["junk broken down"] = (m.rep["junk broken down"] or 0) + done
        m.worked, m.wst = today, st
    end
    return done
end
M.breakDown = breakDown

-- ---------- random rolls (M._rand replaces it in tests) ----------
local function roll()
    if type(M._rand) == "function" then return M._rand() end
    local r = nil
    pcall(function() r = ZombRand(10000) / 10000 end)
    return r or 0.5
end
local function wpick(list, wi)
    local total = 0
    for _, e in ipairs(list) do total = total + e[wi] end
    local x = roll() * total
    for _, e in ipairs(list) do
        x = x - e[wi]
        if x < 0 then return e end
    end
    return list[#list]
end

-- ---------- the mechanic's car salvage run ----------
-- 1-2 real car parts per 10 points, from the vanilla B42 part items. Suffix 1 / 2 / 3 is the car type (standard,
-- heavy-duty, sport); Old / Normal / Modern the quality. Common parts weigh most; doors, hoods, windshields least.
M.CAR_PARTS = {   -- one, many, weight, { { item, weight } }, typed
    { "a tyre", "tyres", 20, { { "Base.OldTire", 4 }, { "Base.NormalTire", 4 }, { "Base.ModernTire", 1 } }, true },
    { "a car battery", "car batteries", 16, { { "Base.CarBattery", 1 } }, true },   -- every wreck has one: solar banks
    { "brakes", "brakes", 14, { { "Base.OldBrake", 4 }, { "Base.NormalBrake", 4 }, { "Base.ModernBrake", 1 } }, true },
    { "suspension", "suspension", 12, { { "Base.NormalSuspension", 4 }, { "Base.ModernSuspension", 1 } }, true },
    { "a muffler", "mufflers", 10, { { "Base.OldCarMuffler", 4 }, { "Base.NormalCarMuffler", 4 }, { "Base.ModernCarMuffler", 1 } }, true },
    { "a gas tank", "gas tanks", 8, { { "Base.SmallGasTank", 2 }, { "Base.NormalGasTank", 3 }, { "Base.BigGasTank", 1 } }, true },
    { "a headlight bulb", "headlight bulbs", 8, { { "Base.LightBulb", 1 } }, false },
    { "a window", "windows", 6, { { "Base.FrontWindow", 1 }, { "Base.RearWindow", 1 } }, true },
    { "a windshield", "windshields", 3, { { "Base.Windshield", 2 }, { "Base.RearWindshield", 1 } }, true },
    { "a car door", "car doors", 4, { { "Base.FrontCarDoor", 3 }, { "Base.RearCarDoor", 2 }, { "Base.RearCarDoorDouble", 1 } }, true },
    { "a hood", "hoods", 3, { { "Base.EngineDoor", 1 } }, true },
    { "a trunk lid", "trunk lids", 2, { { "Base.TrunkDoor", 1 } }, true },
}
M.CAR_TYPE = { { "1", 6 }, { "2", 2 }, { "3", 2 } }

-- one car part that exists in this game: its item and its kind, or nil
local function carPick()
    for _ = 1, 6 do
        local k = wpick(M.CAR_PARTS, 3)
        local base = wpick(k[4], 2)[1]
        local ft = k[5] and (base .. wpick(M.CAR_TYPE, 2)[1]) or base
        if have(ft) then return ft, k end
    end
    return nil
end

-- a car salvage batch of `cost` points: her car parts, filed into base storage (their home, with room); returns how many
function M.carRun(zombie, m, cost, today)
    m.carCarry = (tonumber(m.carCarry) or 0) + cost / 10 * (PC.CAR_PER_10 + roll())
    local n = floor(m.carCarry + EPS)
    if n < 1 then return 0 end
    -- no read of the base yet: the parts stay carried until the next run (they were lost here before 2 Dec 2026)
    local bc = baseFor(zombie)
    if not bc then return 0 end
    m.carCarry = m.carCarry - n
    if m.carDay ~= today then m.carDay, m.carToday = today, {} end
    local got = 0
    for _ = 1, n do
        local ft, k = carPick()
        if ft and fileNew(bc, ft, 1) == 1 then
            got = got + 1
            book("carparts", 1, 0)
            local c = m.carToday
            local at = nil
            for i = 1, #c do if c[i].one == k[1] then at = c[i] end end
            if not at then at = { one = k[1], many = k[2], n = 0 }; c[#c + 1] = at end
            at.n = at.n + 1
            m.made = type(m.made) == "table" and m.made or {}
            m.rep = type(m.rep) == "table" and m.rep or {}
            m.made["car parts"] = (m.made["car parts"] or 0) + 1
            m.rep["car parts"] = (m.rep["car parts"] or 0) + 1
        end
    end
    return got
end

-- ---------- rare finds ----------
-- { items (one is picked), label, how many }
M.RARE = {
    mechanical = {
        { { "Base.NormalTire2" }, "Heavy-duty tyre set", 4 },
        { { "Base.ModernTire1", "Base.ModernTire2", "Base.ModernTire3" }, "Performance tyre set", 4 },
        { { "Base.CarBattery2" }, "Heavy-duty car battery" },
        { { "Base.ModernBrake1", "Base.ModernBrake2", "Base.ModernBrake3" }, "Performance brake set", 4 },
        { { "Base.ModernSuspension1", "Base.ModernSuspension2", "Base.ModernSuspension3" }, "Performance suspension set", 4 },
        { { "Base.BlowTorch" }, "Blowtorch" },
        { { "Base.PropaneTank" }, "Propane tank" },
        { { "Base.BookMechanic1", "Base.BookMechanic2", "Base.BookMechanic3", "Base.BookMechanic4", "Base.BookMechanic5" }, "Mechanics skill book" },
        { { "Base.BookMetalWelding1", "Base.BookMetalWelding2", "Base.BookMetalWelding3", "Base.BookMetalWelding4", "Base.BookMetalWelding5" }, "Metalworking skill book" },
        { { "Base.MechanicMag1", "Base.MechanicMag2", "Base.MechanicMag3" }, "Mechanics magazine" },
    },
    electronics = { { { "Base.HamRadio1" }, "Ham radio" }, { { "Base.RadioRed" }, "Radio" },
        { { "Base.CarBatteryCharger" }, "Car battery charger" }, { { "Base.BookElectrician1" }, "Electrical skill book" } },
    chemistry = { { { "Base.Antibiotics" }, "Antibiotics", 2 }, { { "Base.BookFirstAid1" }, "First aid skill book" },
        { { AMP .. "Stibnite" }, "Stibnite", 2 } },
    tailoring = { { { "Base.Bag_BigHikingBag", "Base.Bag_ALICEpack" }, "Good backpack" }, { { "Base.Jacket_Leather" }, "Leather jacket" } },
    carpentry = { { { "Base.Toolbox" }, "Toolbox" }, { { "Base.BookCarpentry1" }, "Carpentry skill book" } },
}
M.RARE.science = M.RARE.chemistry
local TRADE_WORD = { mechanical = "mechanic", electronics = "electronics", chemistry = "medicine", science = "medicine",
    tailoring = "tailoring", carpentry = "carpenter" }

function M.rareChance(lv) return math.min(PC.RARE_MAX, PC.RARE_BASE + PC.RARE_STEP * (tonumber(lv) or 1)) end

local function rareFind(bc, w, today, player)
    local m, st = w.m, w.st
    local list = M.RARE[st]
    if not (list and m) then return nil end
    local lv = (type(m.sk) == "table" and type(m.sk[st]) == "table" and m.sk[st].lv) or m.lv or CFG.SKILL_START
    if roll() >= M.rareChance(lv) then return nil end
    local ok = {}
    for _, r in ipairs(list) do
        local fts = {}
        for _, ft in ipairs(r[1]) do if have(ft) then fts[#fts + 1] = ft end end
        if #fts > 0 then ok[#ok + 1] = { fts, r[2], r[3] or 1 } end
    end
    if #ok == 0 then return nil end
    local pick = ok[math.min(#ok, floor(roll() * #ok) + 1)]
    local ft = pick[1][math.min(#pick[1], floor(roll() * #pick[1]) + 1)]
    local got = fileNew(bc, ft, pick[3], true)
    if got < 1 then return nil end
    local P = pipeData()
    local f = { worker = firstName({ fullname = m.name }), label = pick[2], day = today, trade = TRADE_WORD[st] or st, item = ft, n = got }
    if P then
        table.insert(P.finds, 1, f)
        while #P.finds > PC.FINDS do table.remove(P.finds) end
    end
    book("rare", 1, 0)
    print(TAG .. "rare find: " .. tostring(m.name) .. " came back with " .. string.lower(pick[2])
        .. (got > 1 and (" (" .. got .. ")") or "") .. " (" .. f.trade .. ", day " .. tostring(today) .. ")")
    halo(player, f.worker .. " found: " .. pick[2], true)
    return f
end

function M.recentFinds(player)
    local P = pipeData()
    local out = {}
    if not P then return out end
    for i = 1, math.min(PC.FINDS, #P.finds) do
        local f = P.finds[i]
        out[i] = { worker = f.worker, label = f.label, day = f.day, trade = f.trade }
    end
    return out
end

-- ---------- bird feeders and nitre beds (sorter or farmer on duty, base loaded) ----------
local BED_IN = { "Base.Dung_Cow", "Base.Dung_Deer", "Base.Dung_Mouse", "Base.Dung_Pig", "Base.Dung_Rabbit",
    "Base.Dung_Raccoon", "Base.Dung_Rat", "Base.Dung_Sheep", "Base.Nettles", "Base.Comfrey" }
local BED_SET = {}
for _, ft in ipairs(BED_IN) do BED_SET[ft] = true end

-- where a collected item goes: with the others of its type if that box has room, else its home (never a fridge)
local function storeFor(bc, ft, it)
    local e = bc.byType[ft]
    local r1 = type(e) == "table" and type(e.refs) == "table" and e.refs[1] or nil
    local s = type(r1) == "table" and r1.s or nil
    if s and not (s.bin or s.keep or s.dungOnly or s.cold) and roomFor(s.c, weightOf(it)) then return s end
    return homeFor(bc, it)
end

-- takes the birds' droppings and feathers (or the beds' nitre) back to base storage; returns how many
local function collect(bc, place, types)
    local n = 0
    for _, it in ipairs(itemsOfC(place.c)) do
        local ft = ftOf(it)
        if ft and types[ft] then
            local dst = storeFor(bc, ft, it)
            if not dst then
                sayOnce("noroom|" .. bc.key .. "|" .. ft, "base storage has no room for " .. shortOf(ft)
                    .. ": it stays where it is (make room, or tag a box for it in the sorter)")
                return n
            end
            if moveItem(place.c, dst.c, it, ft) then
                n = n + 1
                indexAdd(bc, ft, dst, { it })
                book(types[ft], 1, 0)
            end
        end
    end
    return n
end

function M.keepBirds(bc, today)
    local P = pipeData()
    if not (P and bc) then return 0, 0 end
    local fed, got = 0, 0
    for _, f in ipairs(bc.feeders) do
        got = got + collect(bc, f, { [AMP .. "BirdExcrement"] = "droppings", [AMP .. "BirdFeather"] = "feathers" })
        local rec = type(P.feed[f.key]) == "table" and P.feed[f.key] or {}
        if rec.day ~= today then rec = { day = today, n = 0 } end
        P.feed[f.key] = rec
        local inside = 0
        for _, it in ipairs(itemsOfC(f.c)) do
            local ft = ftOf(it) or ""
            if INSECT[ft] or hasTag(it, "base:isseed") or shortOf(ft):find("Seed", 1, true) then inside = inside + 1 end
        end
        -- the starter, not the main source: spare seeds (each crop keeps SEED_RESERVE for sowing, packets are never
        -- opened; the crop with the most to spare goes first), then insects over INSECT_KEEP; FEEDER_DAY droppings'
        -- worth a day (Ammo Maker: one dropping per 20 g)
        while inside < PC.FEEDER_HOLD and rec.n < PC.FEEDER_DAY do
            local best, bestSpare = nil, 0
            for _, s in pairs(bc.seeds) do
                local spare = math.min(#s.loose, s.units - PC.SEED_RESERVE)
                if spare > bestSpare then best, bestSpare = s, spare end
            end
            local r, kind = nil, "seeds"
            if best then
                r = table.remove(best.loose)
                best.units = best.units - 1
            elseif #bc.insects > PC.INSECT_KEEP then
                r, kind = table.remove(bc.insects), "insects"
            end
            if not r then break end
            if stillIn(r.s.c, r.it) and moveItem(r.s.c, f.c, r.it, r.ft) then
                if bc.byType[r.ft] ~= nil then
                    local e = entryOf(bc, r.ft)
                    e.n, e.items = e.n - 1, e.items - 1
                    tookOut(bc, r.ft)
                end
                rec.n = rec.n + math.max(1, floor(weightOf(r.it) / PC.SEED_KG + 0.5))
                fed, inside = fed + 1, inside + 1
                book(kind, 0, 1)
            end
        end
    end
    return fed, got
end

function M.keepBeds(bc)
    if not bc then return 0, 0 end
    local put, got = 0, 0
    for _, b in ipairs(bc.beds) do
        got = got + collect(bc, b, { [AMP .. "Nitre"] = "nitre" })
        local inside = 0
        for _, it in ipairs(itemsOfC(b.c)) do if BED_SET[ftOf(it) or ""] then inside = inside + 1 end end
        for _, ft in ipairs(BED_IN) do
            local e = bc.byType[ft]
            if e ~= nil then e = entryOf(bc, ft) end
            local refs = e and e.refs or {}
            -- nothing is taken from a "never salvage" box. Nettles and comfrey are medicine too: HERB_KEEP of each
            -- stay for King (over any in a "never salvage" box)
            local herb = not ft:find("Dung", 1, true)
            local spare = 0
            for _, r in ipairs(refs) do if not r.s.keep then spare = spare + 1 end end
            if herb then spare = spare - PC.HERB_KEEP end
            local i = #refs
            while inside < PC.BED_HOLD and spare > 0 and i >= 1 do
                local r = refs[i]
                if not r.s.keep then
                    if not stillIn(r.s.c, r.it) then
                        table.remove(refs, i)
                        e.n, e.items, spare = e.n - 1, e.items - 1, spare - 1
                    elseif moveItem(r.s.c, b.c, r.it, ft) then
                        table.remove(refs, i)
                        e.n, e.items, spare = e.n - 1, e.items - 1, spare - 1
                        tookOut(bc, ft)
                        inside, put = inside + 1, put + 1
                        book(herb and "nettles" or "dung", 0, 1)
                    else
                        break
                    end
                end
                i = i - 1
            end
        end
    end
    return put, got
end

-- ---------- manure raking: NPC Crew's animal keeper rakes dung into the manure crate, the nitre beds take it there ----------
-- Read only (79_CrewHandsOff.lua owns NPC Crew's livestock settings): the Animals tab rule "manure" (off by default) and
-- the manure crate set there (within 45 tiles of the beacon; a composter works). The crate is read by its key, inside the
-- base area or not. Raking also needs a rake, which NPC Crew's keeper asks for herself.
local function livestockApi()
    local L = BanditsNPC and BanditsNPC.Livestock
    if type(L) == "table" and isFn(L, "Rule") then return L end
    return nil
end
-- { crate = set?, rake = on in any of the base's animal zones? } or nil without NPC Crew's animal keeper
function M.manureOf(bc)
    local Lv = livestockApi()
    if not (Lv and bc) then return nil end
    local rake = false
    pcall(function()
        local groups = isFn(Lv, "ZonesOfSite") and Lv.ZonesOfSite(bc.key) or nil
        if type(groups) == "table" and #groups > 0 then
            for _, g in ipairs(groups) do if Lv.Rule(bc.key, g.lead, "manure") == true then rake = true end end
        else
            rake = Lv.Rule(bc.key, "def", "manure") == true
        end
    end)
    return { crate = bc.dungKey ~= nil, rake = rake }
end
local function manureShort(mn)   -- what the base lacks for raked dung, or nil
    if not mn then return nil end
    if not mn.crate then return "place a manure crate (a composter works) and set it in the beacon's Animals tab" end
    if not mn.rake then return "turn on manure raking in NPC Crew's Animals tab" end
    return nil
end
M.manureShort = manureShort

-- ---------- the hourly pass (75's tick calls it while pipelines are on) ----------
local KEEPERS = { NPCHaul = true, NPCFarm = true, NPCLivestock = true }   -- the sorter, the farmer, the animal keeper
-- one base's share of the hourly pass, on this hour's read
local function passOn(bc, g, today, hour, player)
    if g.keeper then
        M.keepBirds(bc, today)
        M.keepBeds(bc)
    end
    for _, w in ipairs(g.members) do
        if w.m and w.m.day == today and not w.m.off and BREAK_CLS[w.st] then breakDown(bc, w, g.members, today) end
    end
    if hour and hour + EPS >= CFG.REPORT_HOUR then
        local P = pipeData()
        for _, w in ipairs(g.members) do
            local m = w.m
            local uid = uidOf(w.b) or "?"
            if P and m and M.RARE[w.st] and P.rare[uid] ~= today and m.scavDay == today then
                P.rare[uid] = today
                rareFind(bc, w, today, player)
            end
        end
    end
end

-- the hourly pass: each base's on this hour's read (the one a pick made this hour, or the read it starts, which runs a
-- slice per tick: the pass runs when it is in); after() once every base's pass has run
function M.pipeHour(entries, today, hour, player, after)
    local waiting, fired = 1, false
    local function doneOne()
        waiting = waiting - 1
        if waiting <= 0 and not fired then
            fired = true
            if after then after() end
        end
    end
    if not M.pipelinesOn() then doneOne(); return end
    local bases, order = {}, {}
    for i = 1, #(entries or {}) do
        local e = entries[i]
        local b = nil
        if e.zombie then pcall(function() b = BanditBrain.Get(e.zombie) end) end   -- an away member has no body (King's 1 Dec log)
        if type(b) ~= "table" then b = e.brain end
        local z = (e.zombie and not e.away) and e.zombie or nil
        local site = (type(b) == "table" and z) and siteOf(z) or nil
        if site then
            local k = siteKey(site)
            if not bases[k] then bases[k] = { site = site, members = {}, keeper = false }; order[#order + 1] = k end
            local g = bases[k]
            local prog = type(b.program) == "table" and b.program.name or nil
            if KEEPERS[prog or ""] then g.keeper = true end
            local st = stationOf(b)
            local m = (st and REG[st]) and member(b, z, false) or nil
            g.members[#g.members + 1] = { b = b, z = z, st = st, m = m }
        end
    end
    waiting = waiting + #order
    for _, k in ipairs(order) do
        local g = bases[k]
        local bc = BC[k]
        if bc and bc.hour == hourNow() and not READS[k] then
            local ok, err = pcall(passOn, bc, g, today, hour, player)
            if not ok then sayOnce("pipehour|" .. tostring(err), "crew pipelines hourly pass error: " .. tostring(err)) end
            doneOne()
        else
            whenRead(g.site, player or player0(), function(nb)
                if nb then
                    local ok, err = pcall(passOn, nb, g, today, hour, player)
                    if not ok then sayOnce("pipehour|" .. tostring(err), "crew pipelines hourly pass error: " .. tostring(err)) end
                end
                doneOne()
            end)
        end
    end
    doneOne()
end

-- a batch that just started (charge): the inputs it takes, the ledger, the car salvage run; returns the items used
function M.pipeCharge(brain, job, zombie, st, line, m, count, cost, today)
    local used = nil
    if line.pipe then
        used = M.pipeTake(zombie, job.name, count)
        if m.shortLine == job.name then m.short, m.shortKey, m.shortLine = nil, nil, nil end
        if type(m.shortAll) == "table" then
            local gone = {}
            for k, x in pairs(m.shortAll) do if type(x) ~= "table" or x.line == job.name then gone[#gone + 1] = k end end
            for _, k in ipairs(gone) do m.shortAll[k] = nil end
        end
    end
    local ft = job.output
    if AMMO[job.name] then book("rounds", count, 0)
    elseif type(ft) == "string" then book(groupOf(ft), count * (OUT_PER[ft] or (LINE[job.name] and LINE[job.name].per) or 1), 0) end
    if line.scav then
        if m.scavDay ~= today then m.scavDay, m.scavWords = today, {} end
        m.scavWords = type(m.scavWords) == "table" and m.scavWords or {}
        local have1 = false
        for _, w in ipairs(m.scavWords) do if w == line.word then have1 = true end end
        if not have1 then m.scavWords[#m.scavWords + 1] = line.word end
        if st == "mechanical" then M.carRun(zombie, m, cost, today) end
    end
    return used
end

-- her saved record without granting points (StatusText reads it)
function M.pipeMember(brain)
    local d = store()
    local uid = uidOf(brain)
    local m = (d and uid) and d.members[uid] or nil
    return type(m) == "table" and m or nil
end

-- the status while a scavenge batch runs: "Out scavenging (back with ...)", the mechanic "Out on a car salvage run"
function M.scavText(st, m, line)
    local words, seen = {}, {}
    local function add(w) if w and not seen[w] and #words < 4 then seen[w] = true; words[#words + 1] = w end end
    if st == "mechanical" and type(m.carToday) == "table" and m.carDay == m.scavDay then
        for _, c in ipairs(m.carToday) do add(c.n > 1 and c.many or c.one) end
    end
    add(line and line.word)
    for _, w in ipairs(type(m.scavWords) == "table" and m.scavWords or {}) do add(w) end
    local head = (st == "mechanical") and "Out on a car salvage run" or "Out scavenging"
    return head .. " (back with " .. table.concat(words, ", ") .. ")"
end

-- the status of a running batch when pipelines change it (a fallback line, a scavenge run), or nil
function M.jobText(brain)
    local job = brain.prodJob
    local st = stationOf(brain)
    local line = (st and REG[st]) and REG[st][job.name or ""] or nil
    local m = M.pipeMember(brain)
    if not (line and m) then return nil end
    if m.fb == job.name and m.short then
        return (m.short:gsub("^%l", string.upper)) .. " -- " .. tostring(line.word) .. " instead"
    end
    if line.scav then return M.scavText(st, m, line) end
    return nil
end

-- ---------- the switch ----------
function M.setPipelines(on)
    on = on and true or false
    local d = store()
    if d then d.pipes = on end
    M.registerAll()
    dropReads()
    for k in pairs(BC) do BC[k] = nil end
    for k in pairs(STN) do STN[k] = nil end
    print(TAG .. "crew pipelines " .. (on and "on (makers take their inputs from base storage)"
        or "off (every work line makes its goods from nothing, as before)"))
    return on
end

function M.togglePipelines(player)
    local on = M.setPipelines(not M.pipelinesOn())
    halo(player, on and "Crew pipelines: on" or "Crew pipelines: off", on)
    return on
end

-- ---------- what the window reads ----------
-- one batch's inputs: { item, n, label } ({} for a from-nothing line, and for every line while pipelines are off)
function M.lineInputs(lineName)
    local out = {}
    if not M.pipelinesOn() then return out end
    local ins = inputsFor(lineName, lineN(lineName))
    if not ins then return out end
    for i = 1, #ins do
        local g = goodOf(ins[i][1])
        out[#out + 1] = { item = g[1].ft, n = ins[i][2], label = g.label }
    end
    return out
end

local function isCarPart(ft)
    local base = shortOf(ft):match("^(%a+)%d$") or ""
    return CAR_SCRAP[base] ~= nil or base == "CarBattery" or base:find("Window", 1, true) ~= nil
        or base:find("Windshield", 1, true) ~= nil
end

local function stageStock(bc, s)
    if not bc then return nil end
    if s.group then
        local n = 0
        for ft in pairs(bc.byType) do if groupOf(ft) == s.group then n = n + unitsOf(bc, ft) end end
        return n
    end
    if s.loot then
        local n = 0
        for _, j in ipairs(bc.junk) do if j.cls.cls == s.loot then n = n + 1 end end
        return n
    end
    if s.key == "seeds" then   -- spare seeds and spare insects
        local n = math.max(0, #bc.insects - PC.INSECT_KEEP)
        for _, sd in pairs(bc.seeds) do n = n + math.max(0, math.min(#sd.loose, sd.units - PC.SEED_RESERVE)) end
        return n
    end
    if s.key == "carparts" then
        local n = 0
        for ft, e in pairs(bc.byType) do if isCarPart(ft) then n = n + (type(e) == "table" and num(e.items) or 0) end end
        return n
    end
    if s.good then return haveOf(bc, s.good) end
    return nil
end

-- at most 12 stages a chain (the Crew economy window shows 12)
local CHAINS = {
    -- nitre comes from several places and none is endless alone: animal dung in the nitre beds (the main one), spare
    -- seeds and insects in the bird feeders (the starter), fertilizer at the chemist. So no single one of them (alt) is
    -- the bottleneck; nitre is, and its advice says which source to add next.
    { key = "nitre", label = "Nitre", stages = {
        { key = "dung", label = "Animal dung", kind = "loot", good = "dung", alt = true },
        { key = "beds", label = "Nitre beds", kind = "station", station = "beds", word = "Nitre bed", alt = true },
        { key = "seeds", label = "Spare seeds and insects", kind = "loot", alt = true },
        { key = "feeders", label = "Bird feeders", kind = "station", station = "feeders", word = "Bird feeder", alt = true },
        { key = "droppings", label = "Bird droppings", kind = "good", good = "droppings", alt = true },
        { key = "fertilizer", label = "Fertilizer (uses)", kind = "loot", good = "fertilizer", alt = true },
        { key = "filterpaper", label = "Filter paper", kind = "good", good = "filterpaper" },
        { key = "nitre", label = "Nitre", kind = "work", good = "nitre", sts = CHEM } } },
    { key = "gunpowder", label = "Gunpowder", stages = {
        { key = "nitre", label = "Nitre", kind = "good", good = "nitre" },
        { key = "kiln", label = "Charcoal kiln", kind = "station", station = "kiln", word = "Charcoal pit or kiln" },
        { key = "charcoal", label = "Charcoal", kind = "work", good = "charcoal", sts = { "smithing" } },
        { key = "charpowder", label = "Charcoal powder", kind = "work", good = "charpowder", sts = CHEM },
        { key = "stones", label = "Stones", kind = "work", good = "stones", sts = CHEM },
        { key = "sulfur", label = "Sulfur", kind = "work", good = "sulfur", sts = CHEM },
        { key = "grains", label = "Gunpowder (grains)", kind = "work", good = "grains", sts = CHEM } } },
    { key = "ammo", label = "Ammunition", stages = {
        { key = "grains", label = "Gunpowder (grains)", kind = "good", good = "grains" },
        { key = "scrap", label = "Scrap metal", kind = "good", good = "scrap" },
        { key = "furnace", label = "Furnace", kind = "station", station = "furnace", word = "Furnace" },
        { key = "heads", label = "Bullet heads", kind = "work", group = "heads", sts = { "smithing" } },
        { key = "brass", label = "Brass", kind = "good", good = "brass" },
        { key = "forge", label = "Forge", kind = "station", station = "forge", word = "Forge" },
        { key = "casings", label = "Casings", kind = "work", group = "casings", sts = { "smithing" } },
        { key = "primers", label = "Primers", kind = "work", group = "primers", sts = { "reloading" }, primers = true },
        { key = "rounds", label = "Rounds", kind = "work", sts = { "reloading" } } } },
    { key = "primers", label = "Primers", primers = true, stages = {
        { key = "woodash", label = "Wood ash", kind = "good", good = "woodash" },
        { key = "potash", label = "Potash", kind = "work", good = "potash", sts = CHEM },
        { key = "salt", label = "Salt", kind = "loot", good = "salt" },
        { key = "electro", label = "Electrolysis", kind = "station", station = "electro", word = "Electrolysis Setup" },
        { key = "kclo3", label = "Potassium chlorate", kind = "work", good = "kclo3", sts = CHEM },
        { key = "stibnite", label = "Stibnite", kind = "good", good = "stibnite" },
        { key = "tincan", label = "Empty tin cans", kind = "loot", good = "tincan" },
        { key = "compound", label = "Primer compound (uses)", kind = "work", good = "compound", sts = CHEM },
        { key = "pforge", label = "Forge (brass sheet)", kind = "station", station = "pforge", word = "Forge" },
        { key = "cups", label = "Primer cups (uses)", kind = "work", group = "cups", sts = { "smithing" } },
        { key = "primers", label = "Primers", kind = "work", group = "primers", sts = { "reloading" } } } },
    { key = "salvage", label = "Salvage", stages = {
        { key = "loot:metal", label = "Cookware and metal junk", kind = "loot", loot = "metal" },
        { key = "loot:brass", label = "Brass junk", kind = "loot", loot = "brass" },
        { key = "loot:electronics", label = "Electronics junk", kind = "loot", loot = "electronics" },
        { key = "loot:clothing", label = "Clothing", kind = "loot", loot = "clothing" },
        { key = "loot:wood", label = "Wooden junk", kind = "loot", loot = "wood" },
        { key = "carparts", label = "Car parts", kind = "work", sts = { "mechanical" } },
        { key = "scrap", label = "Scrap metal", kind = "work", good = "scrap", sts = { "mechanical" } },
        { key = "Base.ElectronicsScrap", label = "Electronics scrap", kind = "work", good = "Base.ElectronicsScrap", sts = { "electronics" } },
        { key = "sheets", label = "Ripped sheets", kind = "work", good = "sheets", sts = { "tailoring" } } } },
    { key = "paper", label = "Paper", stages = {
        { key = "loot:paper", label = "Books, magazines, paper", kind = "loot", loot = "paper" },
        { key = "filterpaper", label = "Filter paper", kind = "work", good = "filterpaper", sts = CHEM } } },
    { key = "build", label = "Building materials", stages = {
        { key = "logs", label = "Logs", kind = "loot", good = "logs" },
        { key = "planks", label = "Planks", kind = "work", good = "planks", sts = { "carpentry" } },
        { key = "Base.Nails", label = "Nails", kind = "work", good = "Base.Nails", sts = { "smithing", "carpentry" } } } },
    { key = "metal", label = "Metal", stages = {
        { key = "loot:metal", label = "Cookware and metal junk", kind = "loot", loot = "metal" },
        { key = "scrap", label = "Scrap metal", kind = "work", good = "scrap", sts = { "mechanical" } },
        { key = "sheetmetal", label = "Sheet metal", kind = "good", good = "sheetmetal" },
        { key = "smallsheet", label = "Small sheet metal", kind = "work", good = "smallsheet", sts = { "smithing" } },
        { key = "Base.MetalBar", label = "Metal bars", kind = "work", good = "Base.MetalBar", sts = { "smithing" } },
        { key = "Base.MetalPipe", label = "Metal pipes", kind = "work", good = "Base.MetalPipe", sts = { "smithing" } } } },
    { key = "medicine", label = "Medicine", stages = {
        { key = "sheets", label = "Ripped sheets", kind = "good", good = "sheets" },
        { key = "Base.Bandage", label = "Bandages", kind = "work", good = "Base.Bandage", sts = CHEM },
        { key = "Base.Pills", label = "Painkillers", kind = "work", good = "Base.Pills", sts = CHEM },
        { key = "Base.Antibiotics", label = "Antibiotics", kind = "work", good = "Base.Antibiotics", sts = CHEM } } },
}
M.CHAINS = CHAINS

local ADVICE = {
    dung = "Keep animals: their dung (the manure crate counts) goes to the nitre beds, the main source of nitre.",
    beds = "Build a nitre bed in the base: animal dung turns into nitre in it.",
    seeds = "Bring seeds and insects: spare ones feed the birds (each crop keeps 20 for sowing).",
    feeders = "Build a bird feeder in the base: a slow start for nitre while the animals come.",
    droppings = "Bring seeds and insects for the bird feeders.",
    fertilizer = "Bring fertilizer: the chemist gets a little nitre from it (two bags stay for the farm).",
    nitre = "Nitre is the limit: more animals and another nitre bed; spare seeds in a bird feeder and fertilizer help.",
    filterpaper = "Bring books, magazines or newspapers: the chemist pulps them into filter paper.",
    sheets = "Bring clothing: it is ripped into sheets.",
    charcoal = "Bring logs: the smith burns them into charcoal.",
    charpowder = "Bring logs: the smith burns charcoal and the chemist grinds it.",
    stones = "Bring stones: the chemist gets sulfur from them.",
    sulfur = "Bring stones: the chemist gets sulfur from them.",
    grains = "Gunpowder is the limit: keep the chemist in nitre, charcoal powder and sulfur.",
    scrap = "Bring cookware and metal junk: it becomes scrap metal for bullet heads and nails.",
    heads = "Bring cookware and metal junk: the smith casts bullet heads from scrap metal.",
    brass = "Bring brass (trophies, padlocks, medals, spent casings): it becomes casings and primer cups.",
    casings = "Bring brass or your spent casings: the smith forms casings from brass.",
    cups = "Bring brass: the smith punches primer cups from it.",
    primers = "Primers are the limit: keep the chemist in potash, salt and stibnite, and the smith in brass.",
    woodash = "Keep the smith burning charcoal: wood ash comes from it.",
    potash = "Potash needs wood ash, filter paper and ripped sheets.",
    salt = "Bring salt.",
    electro = "Build an Electrolysis Setup in the base and give it power.",
    furnace = "Build a furnace in the base (a primitive one will do): the smith casts bullet heads in it.",
    forge = "Build a Forge in the base: the smith forms casings and shotgun hulls there.",
    aforge = "Build an Advanced Forge (a Forge with large bellows): rifle casings need it.",
    pforge = "Build a forge in the base (a primitive one will do): the smith makes brass sheet for primer cups there.",
    kiln = "Build a charcoal pit, a dome kiln or a charcoal burner: the smith burns charcoal in it.",
    kclo3 = "Bring salt and keep the Electrolysis Setup powered.",
    stibnite = "Stibnite is rare: the medic finds some while scavenging, and you can bring any you find.",
    tincan = "Bring empty tin cans.",
    compound = "Primer compound needs potassium chlorate, stibnite and an empty tin can.",
    logs = "Bring logs.",
    planks = "Bring logs: the carpenter cuts planks from them.",
    sheetmetal = "Bring sheet metal: the smith cuts it into small sheets.",
}

local function workersOf(sts)
    local d = store()
    local out = {}
    if not (d and sts) then return out end
    local set = {}
    for _, s in ipairs(sts) do set[s] = true end
    for _, m in pairs(d.members) do
        if type(m) == "table" and set[m.st or ""] then
            local nm = firstName({ fullname = m.name })
            local at = #out + 1
            for i = 1, #out do if nm < out[i] then at = i; break end end
            table.insert(out, at, nm)
        end
    end
    return out
end

local function anyBase()
    local best = nil
    for _, bc in pairs(BC) do if bc.zone and (not best or #bc.list > #best.list) then best = bc end end
    return best
end

-- what a maker is short of now, by group: said within the last day (a maker checks a line again when she can afford it,
-- often once a day) and not covered since (the base now has what she needed)
local function shortsByGroup()
    local d = store()
    local out = {}
    if not d then return out end
    local now = hourNow()
    local bc = anyBase()
    for _, m in pairs(d.members) do
        if type(m) == "table" and (type(m.shortAll) == "table" or (tonumber(m.shortHour) or -99) >= now - 12) then
            local list = {}
            if type(m.shortAll) == "table" then
                for k, x in pairs(m.shortAll) do
                    if type(x) == "table" and x.why and (tonumber(x.hour) or tonumber(m.shortHour) or -99) >= now - 24 then list[#list + 1] = { k, x.why, x.need } end
                end
            elseif m.shortKey and m.short then
                list[1] = { m.shortKey, m.short }
            end
            for _, e in ipairs(list) do
                -- key: the chain's group (heads, casings, primers, cups, or a good); good: what she was short of (a part)
                local key, why, good = e[1], tostring(e[2]), e[3] or e[1]
                local need, have = tonumber(why:match("needs (%d+)")), nil
                if need and bc then pcall(function() have = tonumber(haveOf(bc, good)) - (goodOf(good).keep or 0) end) end
                local built = bc and ((key == "electro" and (bc.powered or 0) > 0)
                    or (key ~= "electro" and M.STATION[key] and ((bc.st or {})[key] or 0) > 0))
                if not (built or (need and have and have >= need)) then out[key] = out[key] or why end
            end
        end
    end
    return out
end
M.shortsByGroup = shortsByGroup

-- the kind of station a chain stage needs and the base lacks, or nil. The Forge stage asks what the reloaders' calibres
-- need (bottleneck casings: the Advanced Forge; straight ones and hulls: a Forge). Said once a maker hit it or the
-- base has a reloader (the chain is in use).
local function stationShort(bc, s, shorts)
    if not bc then return nil end
    local kinds = { s.station }
    if s.station == "forge" then
        local want = {}
        for ft in pairs(bc.need) do
            local sh = shortOf(ft)
            if sh:find("^ammomaker_CasingBottleneck") then want.aforge = true
            elseif sh:find("^ammomaker_CasingStraight") or sh:find("^ammomaker_Hull") then want.forge = true end
        end
        kinds = {}   -- the Advanced Forge first: the bigger build is the one to name
        if want.aforge then kinds[#kinds + 1] = "aforge" end
        if want.forge then kinds[#kinds + 1] = "forge" end
    end
    for _, k in ipairs(kinds) do
        if ((bc.st or {})[k] or 0) < 1 and (shorts[k] or (bc.reloaders or 0) > 0) then return k end
    end
    return nil
end

-- which nitre source to add next
local function nitreAdvice(bc)
    if bc and #bc.beds == 0 then
        return "Nitre is the limit: build a nitre bed and keep animals -- their dung (the manure crate counts) is the main"
            .. " source. A bird feeder with spare seeds gets you started."
    end
    if bc and haveOf(bc, "dung") < 1 then
        local ms = manureShort(bc.manure)
        if ms then return "Nitre is the limit: the nitre beds need animal dung -- " .. ms .. "." end
        return "Nitre is the limit: the nitre beds need animal dung -- keep cows, pigs or sheep (the manure crate counts)."
            .. " Spare seeds in a bird feeder and fertilizer help."
    end
    return ADVICE.nitre
end

local AM_LIST = { feeders = true, beds = true, electro = true }

function M.chainStatus(player)
    if not M.pipelinesOn() then return nil end
    local bc = anyBase()
    local shorts = shortsByGroup()
    local out = {}
    for _, ch in ipairs(CHAINS) do
        if not ch.primers or M.primersOn() then
            -- the bottleneck: a missing station first (nothing moves without it), else the first stage, upstream first,
            -- that a maker is short of, or a raw stage (one nobody on the crew makes) with under 3 days of stock at the
            -- last 7 days' use. A short further down is its symptom. The nitre sources (alt) are never it alone.
            local c = { key = ch.key, label = ch.label, stages = {}, bottleneck = nil, advice = nil }
            local stnNeck, stnAdv, neck, adv = nil, nil, nil, nil
            for _, s in ipairs(ch.stages) do
                if not s.primers or M.primersOn() then
                    local grp = s.group or (s.loot and ("loot:" .. s.loot)) or (s.good and groupOf(s.good)) or s.key
                    local made, used = perDay(grp)
                    local st = { key = s.key, label = s.label, kind = s.kind, stock = stageStock(bc, s),
                        madePerDay = made, usedPerDay = used, workers = workersOf(s.sts), stations = nil, short = shorts[grp] }
                    if s.station then
                        local n = 0
                        if bc then n = AM_LIST[s.station] and #bc[s.station] or ((bc.st or {})[s.station] or 0) end
                        st.stations = { label = s.word, count = n }
                        st.stock = nil
                        if s.station == "electro" then
                            if not bc or #bc.electro == 0 then st.short = "build an Electrolysis Setup (needs power)"
                            elseif (bc.powered or 0) < 1 then st.short = "the Electrolysis Setup has no power" end
                        elseif not AM_LIST[s.station] then
                            local k = stationShort(bc, s, shorts)
                            st.short = k and ("needs " .. M.STATION[k].word .. " in the base") or nil
                            if k and not stnNeck then stnNeck, stnAdv = s.key, ADVICE[k] end
                        end
                        if s.station == "electro" and st.short and not stnNeck then stnNeck, stnAdv = s.key, ADVICE.electro end
                    end
                    -- raked dung: say what NPC Crew's Animals tab still lacks while the base is low on dung
                    if s.key == "dung" and bc and not st.short and haveOf(bc, "dung") < PC.BED_HOLD then
                        st.short = manureShort(bc.manure)
                    end
                    c.stages[#c.stages + 1] = st
                    local low = s.kind ~= "work" and st.stock and used > EPS and st.stock / used < 3
                    if not neck and not s.alt and (st.short or low) then neck, adv = s.key, ADVICE[s.key] end
                end
            end
            c.bottleneck, c.advice = stnNeck or neck, stnAdv or adv
            if c.bottleneck == "nitre" then c.advice = nitreAdvice(bc) end
            out[#out + 1] = c
        end
    end
    return out
end

local WANT = {
    { label = "Cookware", examples = "pots, pans, kettles, cutlery, tin cans", feeds = "Scrap metal -> bullet heads, nails", goods = { "scrap", "heads" }, keep = 200 },
    { label = "Brass", examples = "trophies, padlocks, medals, spent casings", feeds = "Brass -> casings and primer cups", goods = { "brass", "casings", "cups" }, keep = 50 },
    { label = "Paper", examples = "books, magazines, newspapers, notebooks", feeds = "Filter paper -> nitre and potash", goods = { "filterpaper" }, keep = 20 },
    { label = "Clothing", examples = "t-shirts, jeans, leather jackets", feeds = "Ripped sheets -> nitre, potash, bandages", goods = { "sheets" }, keep = 50 },
    { label = "Animal dung", examples = "dung from the pens (the manure crate counts): cow, pig, sheep, deer", feeds = "Nitre beds -> nitre", goods = { "dung", "nitre" }, keep = 60 },
    { label = "Seeds and insects", examples = "spare crop seeds, crickets, grasshoppers", feeds = "Bird feeders -> droppings -> nitre", goods = { "seeds", "droppings", "nitre", "grains" }, keep = 40 },
    { label = "Fertilizer", examples = "fertilizer bags (two stay for the farm)", feeds = "A little nitre", goods = { "fertilizer", "nitre" }, keep = 32 },
    { label = "Logs", examples = "logs", feeds = "Charcoal and planks", goods = { "logs", "charcoal", "charpowder", "planks" }, keep = 20 },
    { label = "Stones", examples = "stones", feeds = "Sulfur -> gunpowder", goods = { "stones", "sulfur" }, keep = 12 },
    { label = "Electronics", examples = "radios, TVs, cameras, flashlights", feeds = "Electronics scrap, wire, batteries", goods = { "Base.ElectronicsScrap" }, keep = 50 },
    { label = "Salt", examples = "salt", feeds = "Potassium chlorate -> primers", goods = { "salt", "kclo3" }, keep = 6, primers = true },
    { label = "Empty tin cans", examples = "empty tin cans", feeds = "Primer compound", goods = { "tincan", "compound" }, keep = 4, primers = true },
    { label = "Sheet metal", examples = "sheet metal, broken car doors and hoods", feeds = "Small sheet metal", goods = { "sheetmetal", "smallsheet" }, keep = 10 },
}
M.WANT = WANT

-- loot that raises output or feeds a short maker: up to 8, most urgent first
function M.wanted(player, chains)
    local out = {}
    if not M.pipelinesOn() then return out end
    local bc = anyBase()
    local shorts = shortsByGroup()
    local necks, seenStn = {}, {}
    chains = type(chains) == "table" and chains or (M.chainStatus(player) or {})
    for _, c in ipairs(chains) do if c.bottleneck then necks[c.bottleneck] = true end end
    for _, w in ipairs(WANT) do
        if not w.primers or M.primersOn() then
            local u = 0
            for i, g in ipairs(w.goods) do
                if necks[g] then u = math.max(u, i == 1 and 1 or 0.9) end
                if shorts[groupOf(g)] then u = math.max(u, 0.8) end
            end
            local main = w.goods[1]
            if bc then
                local stock = (main == "seeds") and (stageStock(bc, { key = "seeds" }) or 0) or haveOf(bc, main)
                u = math.max(u, 0.6 * math.max(0, 1 - (tonumber(stock) or 0) / w.keep))
            end
            if u > 0.05 then
                local e = { label = w.label, examples = w.examples, feeds = w.feeds, urgency = floor(u * 100 + 0.5) / 100 }
                local at = #out + 1
                for i = 1, #out do if e.urgency > out[i].urgency then at = i; break end end
                table.insert(out, at, e)
            end
        end
    end
    -- a station a chain needs and the base lacks: build it (the bottleneck first)
    for _, c in ipairs(chains) do
        for _, st in ipairs(c.stages) do
            local k = st.kind == "station" and st.short and st.short:match("^needs (.+) in the base$")
            local kind = nil
            if k then for key, d in pairs(M.STATION) do if d.word == k then kind = key end end end
            if st.key == "electro" and st.short then kind = "electro" end
            local d = kind and M.STATION[kind]
            if d and not seenStn[kind] then
                seenStn[kind] = true
                local e = { label = d.label, examples = "build " .. d.what .. " in the base", feeds = d.feeds,
                    urgency = (c.bottleneck == st.key) and 1 or 0.85 }
                local at = #out + 1
                for i = 1, #out do if e.urgency > out[i].urgency then at = i; break end end
                table.insert(out, at, e)
            end
        end
    end
    -- NPC Crew's manure raking (dung is the main nitre source): the crate or the switch the Animals tab still lacks
    local ms = (bc and haveOf(bc, "dung") < PC.BED_HOLD) and manureShort(bc.manure) or nil
    if ms then
        local e = { label = bc.manure.crate and "Manure raking" or "Manure crate", examples = ms,
            feeds = "Animal dung -> nitre beds -> nitre", urgency = necks.nitre and 0.95 or 0.75 }
        local at = #out + 1
        for i = 1, #out do if e.urgency > out[i].urgency then at = i; break end end
        table.insert(out, at, e)
    end
    while #out > PC.WANTED do table.remove(out) end
    return out
end

-- ---------- container marks: "never salvage from here" and salvage bins (saved in our ModData) ----------
function M.markOf(c)
    local P = pipeData()
    local k = c and contKey(c)
    return (P and k) and P.marks[k] or nil
end
function M.setMark(c, mark)
    local P = pipeData()
    local k = c and contKey(c)
    if not (P and k) then return false end
    P.marks[k] = mark
    for _, bc in pairs(BC) do bc.hour = -1 end   -- read the base again
    for _, r in pairs(READS) do r.stale = true end   -- a read running now may have passed that box
    print(TAG .. "container " .. k .. ": " .. ((mark == "keep" and "the crew never salvages from it")
        or (mark == "bin" and "salvage bin (the crew breaks down what is in it)") or "normal storage again"))
    return true
end

function M.onFillPipes(player, context, worldobjects, test)
    if test or mpClient() or not M.pipelinesOn() then return end
    local c = nil
    for _, o in ipairs(worldobjects or {}) do pcall(function() c = c or o:getContainer() end) end
    if not c then return end
    local ct = ""
    pcall(function() ct = tostring(c:getType() or "") end)
    if AM_CONT[ct] then return end
    local mark = M.markOf(c)
    local p = nil
    pcall(function() p = getSpecificPlayer(player) end)
    pcall(function()
        if mark == "keep" then
            context:addOption("Crew: may salvage from here again", c, function(cc) M.setMark(cc, nil); halo(p, "The crew may salvage from here again", true) end)
        else
            context:addOption("Crew: never salvage from here", c, function(cc) M.setMark(cc, "keep"); halo(p, "The crew never salvages from here", true) end)
        end
        if mark == "bin" then
            context:addOption("Crew: stop using as salvage bin", c, function(cc) M.setMark(cc, nil); halo(p, "No longer a salvage bin", true) end)
        else
            context:addOption("Crew: use as salvage bin", c, function(cc) M.setMark(cc, "bin"); halo(p, "Salvage bin: the crew breaks down what goes in it", true) end)
        end
    end)
end

-- ---------- the pipeline lines (at load, like M.install; installed whatever the switch, hidden while it is off) ----------
function M.installPipes()
    local P = Prod()
    if type(P) ~= "table" or type(P.Recipes) ~= "table" then return nil, "NPC Crew isn't running" end
    if mpClient() then return nil, "multiplayer" end
    local E = BanditsNPC.Editor
    if type(E) == "table" and E._builtin ~= nil then return nil, "NPC Crew's recipe catalogue was already taken" end
    local added, missing, already = 0, 0, 0
    for _, l in ipairs(M.PIPE_LINES) do
        local list = P.Recipes[l.st]
        if type(list) == "table" and have(l.out) then
            local there = false
            for i = 1, #list do if type(list[i]) == "table" and list[i].name == l.name then there = true; break end end
            if there then already = already + 1
            else
                list[#list + 1] = { name = l.name, inputs = {}, output = l.out, outCount = l.n, time = 1, minTier = 1 }
                added = added + 1
            end
        else
            missing = missing + 1
        end
    end
    if added > 0 and isFn(P, "InvalidatePlanRows") then pcall(P.InvalidatePlanRows) end
    return added, missing, already
end

M._pipe = { hourNow = hourNow, siteKey = siteKey, PC = PC, LINE = LINE }
-- for 81_CrewCatchUp (the days a member was away, settled on her return): the same pieces live work runs on
-- one item of a type out of a base's index and its box, the first (from the end, as takeGood) that ok(item) accepts:
-- the item, or nil (81_CrewCatchUp: a meal of hers on a day she was away)
local function takeItem(bc, ft, ok)
    local e = bc.byType[ft]
    if e == nil then return nil end
    e = entryOf(bc, ft)
    local refs = e.refs
    for i = #refs, 1, -1 do
        local r = refs[i]
        if type(r) == "table" and type(r.s) == "table" and (num(r.u) or 0) > 0 and stillIn(r.s.c, r.it)
            and (ok == nil or ok(r.it)) and removeItem(r.s.c, r.it) then
            table.remove(refs, i)
            e.n, e.items = e.n - r.u, e.items - 1
            tookOut(bc, ft)
            return r.it
        end
    end
    return nil
end
-- the item takeItem would take, left where it is (84_CrewHunger eats part of it in place: a pot feeds several meals)
local function peekItem(bc, ft, ok)
    local e = bc.byType[ft]
    if e == nil then return nil end
    e = entryOf(bc, ft)
    local refs = e.refs
    for i = #refs, 1, -1 do
        local r = refs[i]
        if type(r) == "table" and type(r.s) == "table" and (num(r.u) or 0) > 0 and stillIn(r.s.c, r.it)
            and (ok == nil or ok(r.it)) then
            return r.it
        end
    end
    return nil
end
M._cu = { dayPoints = dayPoints, growSkill = growSkill, lineOf = lineOf, batchOf = batchOf, stationOf = stationOf,
    store = store, uidOf = uidOf, siteOf = siteOf, siteKey = siteKey, hourNow = hourNow, roomFor = roomFor,
    indexAdd = indexAdd, unitsOf = unitsOf, weightOf = weightOf, rareFind = rareFind, PC = PC, LINE = LINE,
    needsOf = needsOf, noteGranted = noteGranted, takeItem = takeItem, peekItem = peekItem, CFG = CFG }
end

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
    -- the pipeline lines, and every line's flags and rate for the pipelines switch as it is now
    local ok, err = pcall(M.pipeRegister)
    if not ok then sayOnce("pipereg", "could not register the crew pipelines: " .. tostring(err)) end
    return n
end

-- ---------- 2. the gate: PickNext, TakeInputs, Start, StatusText ----------
-- why she may not work at all right now, or nil
local function blockCode(b, m)
    if not M.isOn() then return "workoff" end
    local nd = needsOf(b)
    if nd.hunger >= CFG.STARVING then return "workhungry" end
    if nd.thirst >= CFG.STARVING then return "workthirsty" end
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

-- her trade's fallback line: the first of M.FALLBACK[st] this game has (name, line, recipe), or nil
local function fallbackOf(st)
    local fb = M.FALLBACK[st]
    for _, nm in ipairs(type(fb) == "table" and fb or { fb }) do
        local fl, fr = lineOf(st, nm)
        if fl and not (fl.only and not fl.live) then return nm, fl, fr end
    end
    return nil
end
M.fallbackOf = fallbackOf

function M.wrapPick(orig)
    local function pick(zombie, brain, ...)
        if M._inPick or type(brain) ~= "table" or type(brain.prodPlan) ~= "table" or #brain.prodPlan == 0 then
            return orig(zombie, brain, ...)
        end
        local plan = brain.prodPlan
        local st = stationOf(brain)
        if not (st and REG[st]) then return orig(zombie, brain, ...) end
        -- pipelines on: her trade's chain lines the base needs come after her standing order
        local pipes = M.pipelinesOn()
        local bc = pipes and M.baseFor(zombie) or nil
        local full = plan
        if bc then
            local extra = M.autoLines(bc, st, plan)
            if #extra > 0 then
                full = {}
                for i = 1, #plan do full[i] = plan[i] end
                for i = 1, #extra do full[#full + 1] = extra[i] end
            end
        end
        local work, lines = {}, {}
        for i = 1, #full do
            local e = full[i]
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
        local view, hidden, shorts, wi, checked, seen = {}, {}, {}, 0, false, {}
        local spend = m and tonumber(m.bal) or 0
        for i = 1, #full do
            local e = full[i]
            if type(e) == "table" and lines[e] then
                local w = work[((start - 1 + wi) % #work) + 1]
                wi = wi + 1
                local L = lines[w]
                if L.line.only and not L.line.live then
                    -- a pipeline line while pipelines are off (or its items are not in this game): never offered
                elseif code or costOf(L.line, L.r, 1) > spend + EPS then
                    hidden[#hidden + 1] = w
                elseif L.line.pipe and bc then
                    checked = true
                    seen[w.name] = true
                    local ok, why, key, good = M.canMake(bc, w.name, batchOf(L.r, 1))
                    if ok then view[#view + 1] = w
                    elseif hiddenOpen(Prod(), zombie, st, { w }) then shorts[#shorts + 1] = { e = w, why = why, key = key, good = good } end
                else
                    view[#view + 1] = w
                end
            else
                view[#view + 1] = e
            end
        end
        if m and pipes and checked then   -- out of points or paused: her last short stays for the window
            local s = shorts[1]
            m.short, m.shortKey, m.shortLine = s and s.why, s and s.key, s and s.e.name
            local now = M._pipe.hourNow()
            if s then m.shortHour = now end
            -- every short she hit in the last day, for the window's chains (the first one is the status line's): a line
            -- checked again replaces what it said before; a line she cannot afford again until tomorrow keeps it
            local all, gone, any = type(m.shortAll) == "table" and m.shortAll or {}, {}, false
            for k, x in pairs(all) do
                if type(x) ~= "table" or seen[x.line or ""] or (tonumber(x.hour) or -99) < now - 24 then gone[#gone + 1] = k end
            end
            for _, k in ipairs(gone) do all[k] = nil end
            for _, x in ipairs(shorts) do
                if x.key and not (all[x.key] and all[x.key].hour == now) then all[x.key] = { why = x.why, line = x.e.name, hour = now, need = x.good } end
            end
            for _ in pairs(all) do any = true; break end
            m.shortAll = any and all or nil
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
            if r1 then
                if m then m.fb = nil end
                return r1, r2, r3, r4
            end
        else
            r2 = "done"
        end
        -- short of inputs for a line under its target: her trade's fallback line (from nothing), else "short of materials"
        if #shorts > 0 and not code and r2 ~= "unsure" then
            local fbName, fl, fr = fallbackOf(st)
            if fl and costOf(fl, fr, 1) <= spend + EPS then
                local entry = nil
                for i = 1, #plan do if type(plan[i]) == "table" and plan[i].name == fbName then entry = plan[i] end end
                entry = entry or { name = fbName, target = M.keepOf(st, fbName) or 20 }
                M._inPick = true
                brain.prodPlan = { entry }
                local ok, f1, f2, f3, f4 = pcall(orig, zombie, brain, ...)
                brain.prodPlan = plan
                M._inPick = false
                if not ok then error(f1) end
                if f1 then
                    if m then m.fb, m.pause = fbName, nil end
                    return f1, f2, f3, f4
                end
                r2 = "workshort"
            elseif fl and costOf(fl, fr, 1) > spend + EPS then
                r2 = "workdone"
            else
                r2 = "workshort"
            end
        end
        if r2 ~= "workshort" and #hidden > 0 and (r2 == "done" or r2 == "nomats" or r2 == "noplan" or r2 == "norecipe")
           and hiddenOpen(Prod(), zombie, st, hidden) then
            r2 = code or "workdone"
        end
        if m then m.pause = r2 end
        return nil, r2
    end
    return pick
end

-- a work-line batch whose charge just started: its cost comes off her points (pipelines on: and its inputs off base
-- storage). Returns true and the items it took ({ [item] = n }, or nil), or false.
function M.charge(brain, job, zombie)
    if type(job) ~= "table" or hasAny(job.inputs) then return false end
    local st = stationOf(brain)
    local reg = st and REG[st]
    local line = reg and reg[job.name]
    if not line then return false end
    local m, _, today = member(brain, nil)
    if not m then return false end
    local count = tonumber(job.count) or 1
    local cost = count * 10 / line.rate
    m.bal = (tonumber(m.bal) or 0) - cost
    m.made = type(m.made) == "table" and m.made or {}
    m.made[job.name] = (m.made[job.name] or 0) + count
    m.rep = type(m.rep) == "table" and m.rep or {}
    m.rep[job.name] = (m.rep[job.name] or 0) + count
    m.last, m.worked, m.wst, m.pause = job.name, today, st, nil
    local used = nil
    if M.pipelinesOn() then
        local ok, res = pcall(M.pipeCharge, brain, job, zombie, st, line, m, count, cost, today)
        if ok then used = res else sayOnce("pipecharge", "could not take a batch's inputs: " .. tostring(res)) end
    end
    return true, used
end

-- just before NPC Crew takes a pipeline batch's inputs: base storage must still hold them now, not only at the hour's
-- count (two makers picked on the same 40 nitre, King took some since, or the job was picked while pipelines were
-- off). Short: nothing is taken, nothing made, no points charged, and the line is marked short for her window and her
-- next pick (the gone items have left the count). Returns true when the batch may start.
function M.liveGate(brain, job, zombie)
    if not M.pipelinesOn() or type(job) ~= "table" or hasAny(job.inputs) then return true end
    local st = stationOf(brain)
    local line = st and REG[st] and REG[st][job.name]
    if not (line and line.pipe) then return true end
    local bc = M.baseFor(zombie)
    if not bc then return false end
    local ok, why, key, good = M.liveCheck(bc, job.name, tonumber(job.count) or 1)
    if ok then return true end
    local m = member(brain, zombie)
    if m then
        local now = M._pipe.hourNow()
        m.short, m.shortKey, m.shortLine, m.shortHour = why, key, job.name, now
        if key then
            m.shortAll = type(m.shortAll) == "table" and m.shortAll or {}
            m.shortAll[key] = { why = why, line = job.name, hour = now, need = good }
        end
    end
    sayOnce("gate|" .. tostring(firstName(brain)) .. "|" .. job.name .. "|" .. tostring(M.today()), tostring(firstName(brain))
        .. ": " .. job.name .. " did not start, " .. tostring(why) .. " (taken since the hour's count)")
    return false
end

function M.wrapTake(orig)
    local function take(zombie, brain, ...)
        local job = type(brain) == "table" and brain.prodJob or nil
        local waiting = type(job) == "table" and job.finishHour == nil
        if waiting then
            -- the check failing is a bug: the batch does not start (never goods from nothing)
            local okG, go = pcall(M.liveGate, brain, job, zombie)
            if not okG then sayOnce("gate", "could not check a batch's inputs: " .. tostring(go)); return false end
            if go == false then return false end
        end
        local r1, r2, r3, r4 = orig(zombie, brain, ...)
        if waiting and job.finishHour ~= nil then
            local ok, err, used = pcall(M.charge, brain, job, zombie)
            if not ok then sayOnce("charge", "could not count a batch: " .. tostring(err)) end
            -- every batch that starts (work line or material line) goes into the crew economy's books (76_CrewEconomy);
            -- a pipeline batch is booked with the inputs it took from base storage
            local Ec = EmpireCrewEconomy
            if type(Ec) == "table" and type(Ec.noteJob) == "function" then
                local booked = job
                if ok and type(used) == "table" then
                    booked = {}
                    for k, v in pairs(job) do booked[k] = v end
                    booked.inputs = used
                end
                local ok2, err2 = pcall(Ec.noteJob, brain, booked, stationOf(brain), zombie)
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
            if zombie then pcall(function() b = BanditBrain.Get(zombie) end) end
            if type(b) == "table" then
                if not M.isOn() then return false, "Crew work days are off -- turn them on in the Empire menu first." end
                if line.only and not line.live then
                    return false, M.pipelinesOn() and "This line needs Ammo Maker's items, which are not in this game."
                        or "Crew pipelines are off -- turn them on in the Empire menu first."
                end
                local m = member(b, zombie)
                local per = costOf(line, recipe, 1)
                local can = floor(((m and tonumber(m.bal)) or 0) / per + EPS)
                if can < 1 then
                    return false, firstName(b) .. " has no work points left today (" .. fmt1(m and m.bal) .. " of "
                        .. fmt1(per) .. " needed). More tomorrow."
                end
                qty = math.min(math.max(1, floor(tonumber(qty) or 1)), can)
                -- pipelines: as many batches as base storage has the inputs for (the hour's count, with what was taken
                -- since looked at now; things brought in count from the next hour)
                local bc = (line.pipe and M.pipelinesOn()) and M.baseFor(zombie) or nil
                if line.pipe and M.pipelinesOn() and not bc then
                    return false, firstName(b) .. " can't start it yet: base storage is being read (a few seconds)."
                end
                if bc then
                    M.liveCheck(bc, recipe.name, batchOf(recipe, 1))
                    local ok, why = M.canMake(bc, recipe.name, batchOf(recipe, qty))
                    while not ok and qty > 1 do
                        qty = qty - 1
                        ok, why = M.canMake(bc, recipe.name, batchOf(recipe, qty))
                    end
                    if not ok then return false, firstName(b) .. " can't start it: " .. tostring(why)
                        .. ". Base storage is counted on the hour." end
                end
            end
        end
        return orig(zombie, stationType, recipe, qty, ...)
    end
    return start
end

function M.wrapStatus(orig)
    local function status(brain, ...)
        local p = type(brain) == "table" and M.PAUSE[brain.prodPause or ""] or nil
        local atWork = type(brain) == "table" and type(brain.program) == "table" and brain.program.name == "NPCWork"
        if p and atWork and brain.prodAuto and not (brain.prodJob and brain.prodJob ~= false) and not brain.prodDrop then
            if brain.prodPause == "workshort" then
                local m = M.pipeMember(brain)
                if m and m.short and M.STATION[m.shortKey or ""] then return (m.short:gsub("^%l", string.upper)) .. "." end
                if m and m.short then return "Short of materials -- " .. m.short .. "." end
            end
            return p.text
        end
        -- pipelines: a fallback batch says what is short, a scavenge batch says she is out and what she brings
        if atWork and type(brain.prodJob) == "table" and M.pipelinesOn() then
            local ok, txt = pcall(M.jobText, brain)
            if ok and txt then return txt end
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
        if not P.SetPlanTarget(z, name, target) then return false, "the standing order is full or NPC Crew refused" end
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
        .. (#done > 0 and ("work lines first in the standing order: " .. table.concat(done, ", ")) or "no work line added")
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
    -- Idempotency belongs at the write door, not only at its hourly callers. Fast-forward can leave several sliced
    -- hourly passes waiting on the same base read; an old save showed four reports in one frame, the later three empty
    -- because the first had already cleared m.rep.
    if d.reported == today then return {} end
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
    -- pipelines: bird feeders and nitre beds, junk broken down, the day's rare finds
    -- the day's report after the pass (it books the evening's breakdowns and finds), which may wait for the hour's read
    local reported = false
    local function report()
        if reported then return end
        reported = true
        if hour and hour + EPS >= CFG.REPORT_HOUR and d.reported ~= today then M.report(player) end
    end
    if M.pipelinesOn() and M.restHour(d, today, hour) then
        report()   -- nothing to book this hour: the next pass reads the base and books what the crew did
    elseif M.pipelinesOn() then
        d.pipeAt, d.pipeDay = M._pipe.hourNow(), today
        local ok, err = pcall(M.pipeHour, entries, today, hour, player, report)
        if not ok then sayOnce("pipehour|" .. tostring(err), "crew pipelines hourly pass error: " .. tostring(err)); report() end
    else
        report()
    end
end

-- King asleep, or the game running fast (NPC Crew's FastForward reads the same: the true speed multiplier above 1)
function M.sleepy(player)
    local p = player
    if p == nil then pcall(function() p = getSpecificPlayer(0) end) end
    local yes = false
    if p ~= nil then pcall(function() yes = p:isAsleep() == true end) end
    if yes then return true end
    pcall(function() yes = (tonumber(getGameTime():getTrueMultiplier()) or 1) > 1.01 end)
    return yes
end
-- King's log, 2 Dec 2026: most game hours cost 450-580 ms of hourly passes, so sleeping or running fast stuttered on
-- every hour. While he sleeps or runs fast the pipelines pass runs every PC.SLEEP_EVERY game hours: true for an hour
-- it rests. The first hour of each day and the evening report hour (while today's report is not out) always run; the
-- feeders, beds, breakdowns and rare finds are budgeted per day, so a pass every few hours does the same day's work.
function M.restHour(d, today, hour)
    if type(d) ~= "table" or not M.sleepy(nil) then return false end
    local last = tonumber(d.pipeAt)
    if not last or d.pipeDay ~= today then return false end
    if hour and hour + EPS >= CFG.REPORT_HOUR and d.reported ~= today then return false end
    return M._pipe.hourNow() - last < M._pipe.PC.SLEEP_EVERY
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
local pAdded, pMissing, pAlready = M.installPipes()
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
        M.registerAll()   -- the save's pipelines switch is read now
    end) end)
    pcall(function() Events.OnFillWorldObjectContextMenu.Add(M.onFillPipes) end)
end
if type(added) == "number" then
    print(string.format("[EmpireQoL] Crew work days: added %d work lines (%d not in this game, %d already there); %d work lines"
        .. " on daily work points%s", added, missing, already, nReg, gateOk and "" or (" -- NOT gated: " .. tostring(gateWhy))))
else
    print("[EmpireQoL] Crew work days: " .. tostring(missing))
end
if type(pAdded) == "number" then
    print(string.format("[EmpireQoL] Crew pipelines: added %d pipeline lines (%d not in this game, %d already there);"
        .. " switch: Empire menu, Crew pipelines", pAdded, pMissing, pAlready))
end
