-- Empire QoL - The crew's reloader makes Guns of Marz ammo (30 Nov 2026)
-- King: "for the jobs i realised its just what they can produce... but for like reloader... we have gun mods and ammo mods
--        but that reloader thing only produces vanilla gun ammos... just details like that can you make sure to udpate and improve"
--
-- WHAT NPC CREW DID (3.14.93.1, read in its source):
--   * A crew reloader crafts from BanditsNPC.Production.Recipes.reloading (shared/BanditsNPCProduction.lua ~1101): eight
--     vanilla lines (9mm, .38, .45, .44, .357, shotgun shells, two bulk lines). King's guns are Guns of Marz, which fire
--     SWMG.* rounds, so nothing the reloader made fit a gun he owns.
--   * A standing order ("keep N in stock", brain.prodPlan) asks Production.StockOf (~8378), which counts exactly the
--     output type (St.CountStock, crew bags, goods in flight). Rounds kept in boxes or cartons counted 0, so with all of
--     King's ammo boxed the reloader saw an empty base and crafted for ever (vanilla 9mm too).
-- WHAT THIS FILE DOES:
--   1. LINES: one reloader line per Guns of Marz calibre (standard loads; no hollow point, armour piercing, subsonic,
--      +P or 40mm), appended to the END of Recipes.reloading at file load, only for rounds whose item exists in this
--      game (getScriptManager():FindItem), the same way NPC Crew adds its own optional (Grizzly Buddy) recipes: a fresh
--      copy at the end, before NPC Crew's recipe editor takes its snapshot of the built-in catalogue (Editor.BuiltinRecipes
--      on OnGameBoot), so every reader sees them as built-in: the Job tab list, the standing-order window, PlanMax /
--      PlanRowsMax (we clear its memo, InvalidatePlanRows), RecipeByName (plan lines, SetPlanTarget, PickNext,
--      SupplyNeed), the recipe file (only changes are saved; appending at the end shifts no saved entry), and Production's
--      optional-output answers (_optOn: OptionalOff drops recipe-file entries for a missing round instead of turning them
--      into a broken own recipe; IsOptionalOutput lets a running batch give its ingredients back if the round is gone).
--      Cost and tier copy the vanilla line of the same calibre; other pistol and shotgun loads cost like .44 / shells
--      (tier 2), intermediate rifle rounds GunPowder 2 + ScrapMetal 1 for 6 (tier 2), full-power rifle rounds
--      GunPowder 3 + SmallSheetMetal 1 for 6 (tier 3). Names never change: a standing-order line is stored by name.
--      Loaded twice, it adds nothing new. Never touches a vanilla line or a saved plan line. Multiplayer: no lines (the
--      server's recipe list rules there, and a dedicated server never loads client files).
--   2. STOCK: Production.StockOf is wrapped so that, for a round NPC Crew knows a box of (BanditsNPC.AMMO_BOXES; Guns of
--      Marz boxes are added by 60_CrewAmmo), each box counts as its rounds, each carton (AMMO_CARTONS) as 12 boxes and
--      each Guns of Marz crate (the carton's "_Crate", what Pack ammo makes; 1 Dec 2026) as 4 cartons,
--      in the same places the round is counted (bins, intake, crew bags, goods in flight), with "some crate not loaded"
--      carried over. Every other type goes straight to NPC Crew. One answer for every reader (PickNext, SupplyNeed,
--      the plan window, the Production tab), so the window shows the number the reloader acts on.
--
-- DESIGN (references, internal only): Factorio's and RimWorld's "do until you have X" bills count every stack of the item
--   in storage, not only loose ones, and modded items join the same bill list as vanilla ones; NPC Crew's own optional
--   recipe block (append a copy at the end when the item exists) is the pattern followed for the lines.
-- PERFORMANCE: the lines are added once at load. Nothing runs per frame or on a timer. StockOf, which NPC Crew calls per
--   plan line on its 12 s scan and on window refreshes, costs one table read for a type with no box, and for a round one
--   extra NPC Crew count per box or carton type of it; which boxes belong to a round is worked out once per round and
--   kept until the next game start.
-- UNVERIFIED in game: that client files load before OnGameBoot in 42.22 (they do in the jar's boot order; the console
--   line at game start says if the lines went missing); the crafted SWMG rounds being filed into the ammo bin by the
--   crew sorter; the standing-order window's height with 27 reloader lines on a small screen.

EmpireCrewReloader = EmpireCrewReloader or {}
local R = EmpireCrewReloader

local LOG = "[EmpireQoL] Crew reloader: "
local STATION = "reloading"
local CARTON_BOXES = 12   -- boxes per carton: the number NPC Crew's own code uses (Interact SyncAmmo, AmmoPackOf)
local CRATE_CARTONS = 4   -- cartons per Guns of Marz crate (its open-crate recipe; 60_CrewAmmo opens them the same way)
local GP, SCRAP, SHEET = "Base.GunPowder", "Base.ScrapMetal", "Base.SmallSheetMetal"

-- name: shown in the crew's recipe list and the key of a standing-order line (never rename one);
-- out: the Guns of Marz round; gp: gunpowder; metal: one of it; n: rounds per batch; time: raw hours (NPC Crew scales it); tier.
local LINES = {
    -- pistol rounds (the first five copy the vanilla line of the same calibre exactly, .357 included: vanilla puts it at tier 3)
    { name = "9x19mm (Marz)",              out = "SWMG.9x19_Bullet",            gp = 1, metal = SCRAP, n = 10, time = 1,   tier = 1 },
    { name = ".38 Special (Marz)",         out = "SWMG.38_Bullet",              gp = 1, metal = SCRAP, n = 8,  time = 1,   tier = 1 },
    { name = ".45 ACP (Marz)",             out = "SWMG.45_Bullet",              gp = 2, metal = SCRAP, n = 8,  time = 1,   tier = 2 },
    { name = ".44 Magnum (Marz)",          out = "SWMG.44_Bullet",              gp = 2, metal = SCRAP, n = 6,  time = 1,   tier = 2 },
    { name = ".357 Magnum (Marz)",         out = "SWMG.357_Bullet",             gp = 2, metal = SHEET, n = 6,  time = 1.5, tier = 3 },
    { name = ".50 AE (Marz)",              out = "SWMG.50_Bullet",              gp = 2, metal = SCRAP, n = 5,  time = 1,   tier = 2 },
    -- shotgun (buckshot copies vanilla's Shotgun Shells)
    { name = "12ga Buckshot (Marz)",       out = "SWMG.12Gauge_Shell_Buckshot", gp = 2, metal = SCRAP, n = 6,  time = 1,   tier = 2 },
    { name = "12ga Slugs (Marz)",          out = "SWMG.12Gauge_Shell_Slug",     gp = 2, metal = SCRAP, n = 6,  time = 1,   tier = 2 },
    -- intermediate rifle rounds
    { name = "5.56x45mm (Marz)",           out = "SWMG.556x45_Bullet",          gp = 2, metal = SCRAP, n = 6,  time = 1,   tier = 2 },
    { name = ".223 Remington (Marz)",      out = "SWMG.223_Bullet",             gp = 2, metal = SCRAP, n = 6,  time = 1,   tier = 2 },
    { name = "7.62x39mm (Marz)",           out = "SWMG.762x39_Bullet",          gp = 2, metal = SCRAP, n = 6,  time = 1,   tier = 2 },
    { name = "5.45x39mm (Marz)",           out = "SWMG.545x39_Bullet",          gp = 2, metal = SCRAP, n = 6,  time = 1,   tier = 2 },
    { name = "9x39mm (Marz)",              out = "SWMG.9x39_Bullet",            gp = 2, metal = SCRAP, n = 6,  time = 1,   tier = 2 },
    { name = ".30-30 (Marz)",              out = "SWMG.3030_Bullet",            gp = 2, metal = SCRAP, n = 6,  time = 1,   tier = 2 },
    -- full-power rifle rounds
    { name = "7.62x51mm (Marz)",           out = "SWMG.762x51_Bullet",          gp = 3, metal = SHEET, n = 6,  time = 1.5, tier = 3 },
    { name = ".308 Winchester (Marz)",     out = "SWMG.308_Bullet",             gp = 3, metal = SHEET, n = 6,  time = 1.5, tier = 3 },
    { name = ".30-06 Springfield (Marz)",  out = "SWMG.3006_Bullet",            gp = 3, metal = SHEET, n = 6,  time = 1.5, tier = 3 },
    { name = "7.62x54mmR (Marz)",          out = "SWMG.762x54_Bullet",          gp = 3, metal = SHEET, n = 6,  time = 1.5, tier = 3 },
    { name = ".45-70 Government (Marz)",   out = "SWMG.4570_Bullet",            gp = 3, metal = SHEET, n = 6,  time = 1.5, tier = 3 },
}
R.LINES = LINES
R.STATION = STATION

local function isMP()
    local mp = false
    pcall(function() mp = isClient() and true or false end)
    return mp
end

local function itemExists(ft)
    local ok, r = pcall(function()
        local sm = (getScriptManager and getScriptManager()) or (ScriptManager and ScriptManager.instance)
        return sm and sm:FindItem(ft)
    end)
    return ok and r ~= nil
end

-- a fresh recipe table in NPC Crew's format (its recipe editor edits the live catalogue in single player, so never share LINES)
local function recipeOf(l)
    local inputs = {}
    inputs[GP] = l.gp
    inputs[l.metal] = 1
    return { name = l.name, inputs = inputs, output = l.out, outCount = l.n, time = l.time, minTier = l.tier }
end
R.recipeOf = recipeOf

-- ---------- 1. the lines ----------
-- Returns added, missing (round not in this game), already (name already in the list) -- or nil, why.
function R.install()
    local B = BanditsNPC
    local Pr = type(B) == "table" and B.Production or nil
    if type(Pr) ~= "table" or type(Pr.Recipes) ~= "table" then return nil, "NPC Crew isn't running" end
    local list = Pr.Recipes[STATION]
    if type(list) ~= "table" then return nil, "NPC Crew has no reloader recipe list" end
    if isMP() then return nil, "multiplayer: the server's recipe list rules, no lines added" end
    -- Past the editor's snapshot a new line would be saved as the player's own recipe and come back twice: add nothing.
    local E = B.Editor
    if type(E) == "table" and E._builtin ~= nil then
        return nil, "NPC Crew's recipe catalogue was already taken (loaded after game boot?), no lines added"
    end
    local have = {}
    for i = 1, #list do
        local r = list[i]
        if type(r) == "table" and type(r.name) == "string" then have[r.name] = true end
    end
    local optOn = type(Pr._optOn) == "table" and Pr._optOn or nil
    local added, missing, already, names = 0, 0, 0, {}
    for _, l in ipairs(LINES) do
        local on = itemExists(l.out)
        if optOn and optOn[l.out] == nil then optOn[l.out] = on end   -- NPC Crew's own optional-output answer
        if not on then
            missing = missing + 1
        elseif have[l.name] then
            already = already + 1
            names[#names + 1] = l.name
        else
            list[#list + 1] = recipeOf(l)
            have[l.name] = true
            added = added + 1
            names[#names + 1] = l.name
        end
    end
    R.names = names
    if added > 0 and type(Pr.InvalidatePlanRows) == "function" then pcall(Pr.InvalidatePlanRows) end
    return added, missing, already
end

-- ---------- 2. boxes and cartons count as their rounds ----------
local memo, memoBoxes, memoCartons = {}, nil, nil

-- { {ft = box or carton type, mult = rounds in it}, ... } for a round, or nil. Worked out once per type.
function R.packsOf(ft)
    if type(ft) ~= "string" then return nil end
    local B = BanditsNPC
    local boxes = type(B) == "table" and B.AMMO_BOXES or nil
    if type(boxes) ~= "table" then return nil end
    local cartons = type(B.AMMO_CARTONS) == "table" and B.AMMO_CARTONS or nil
    if boxes ~= memoBoxes or cartons ~= memoCartons then memo = {}; memoBoxes, memoCartons = boxes, cartons end
    local hit = memo[ft]
    if hit ~= nil then return hit or nil end
    local out = {}
    for box, b in pairs(boxes) do
        local per = type(b) == "table" and tonumber(b.count) or nil
        if per and per > 0 and b.round == ft and type(box) == "string" then
            out[#out + 1] = { ft = box, mult = per }
            if cartons then
                for carton, bx in pairs(cartons) do
                    if bx == box and type(carton) == "string" then
                        out[#out + 1] = { ft = carton, mult = per * CARTON_BOXES }
                        -- 1 Dec 2026: the Pack ammo button packs cartons into crates ("X_Carton" -> "X_Crate"); a crated
                        -- stock read 0 and the reloader would have crafted on past her "keep N" for ever
                        local crate = carton:find("_Carton$") and (carton:gsub("_Carton$", "_Crate")) or nil
                        if crate and itemExists(crate) then
                            out[#out + 1] = { ft = crate, mult = per * CARTON_BOXES * CRATE_CARTONS }
                        end
                    end
                end
            end
        end
    end
    memo[ft] = (#out > 0) and out or false
    return memo[ft] or nil
end

function R.refresh() memo, memoBoxes, memoCartons = {}, nil, nil end

-- Wraps Production.StockOf once. R._inPack makes a second wrapper in the chain (this file loaded again under another
-- mod's wrapper) pass straight through, so a box is never counted twice.
function R.wrapStock()
    local B = BanditsNPC
    local Pr = type(B) == "table" and B.Production or nil
    if type(Pr) ~= "table" or type(Pr.StockOf) ~= "function" then return false end
    if Pr.StockOf == R._stockWrap then return true end
    local orig = Pr.StockOf
    local function stockOf(site, fullType, zombie)
        if R._inPack then return orig(site, fullType, zombie) end
        local packs = R.packsOf(fullType)
        if not packs then return orig(site, fullType, zombie) end
        R._inPack = true
        local ok, have, unsure, ukey = pcall(orig, site, fullType, zombie)
        local extra, pu, pk = 0, false, nil
        if ok then
            for i = 1, #packs do
                local okP, h, u, k = pcall(orig, site, packs[i].ft, zombie)
                if okP then
                    extra = extra + (tonumber(h) or 0) * packs[i].mult
                    if u then pu = true; pk = pk or k end
                end
            end
        end
        R._inPack = false
        if not ok then error(have) end
        have = (tonumber(have) or 0) + extra
        if pu and not unsure then unsure, ukey = true, pk end
        return have, unsure, ukey
    end
    R._stockWrap = stockOf
    Pr.StockOf = stockOf
    return true
end

-- ---------- game start: forget box lookups, say if lines went missing ----------
function R.onGameStart()
    R.refresh()
    local Pr = BanditsNPC and BanditsNPC.Production
    local list = type(Pr) == "table" and type(Pr.Recipes) == "table" and Pr.Recipes[STATION] or nil
    if type(list) ~= "table" or type(R.names) ~= "table" or #R.names == 0 then return end
    local present = {}
    for i = 1, #list do
        local r = list[i]
        if type(r) == "table" and type(r.name) == "string" then present[r.name] = true end
    end
    local gone = 0
    for _, nm in ipairs(R.names) do if not present[nm] then gone = gone + 1 end end
    if gone > 0 then
        print(LOG .. gone .. " of " .. #R.names .. " Guns of Marz lines are not in the reloader's list (removed in the recipe editor?)")
    end
end

-- ---------- load ----------
local added, missing, already = R.install()
local wrapped = R.wrapStock()
R.added = added
if not R._hooked and Events and Events.OnGameStart then
    R._hooked = true
    Events.OnGameStart.Add(function() pcall(R.onGameStart) end)
end
local stockNote = wrapped and "; ammo boxes, cartons and crates count toward standing orders" or ""
if type(added) == "number" then
    print(string.format("%sadded %d Guns of Marz lines to the reloader (%d not in this game, %d already there)%s",
        LOG, added, missing, already, stockNote))
else
    print(LOG .. tostring(missing) .. stockNote)
end
