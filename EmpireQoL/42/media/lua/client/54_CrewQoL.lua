-- Empire QoL - Crew QoL (29 Nov 2026): two one-click base jobs for the NPC Crew mod (built on Bandits).
-- King: "will they automatically arm themselves? i have so many guns... especially weaker guns and ammo i want them to use up"
--
-- 1. LABEL MY BOXES FOR THE CREW  (EmpireQoL_CrewLabelBoxes)
--    Every Empire storage box inside the crew base area (the NPC Crew base zone you stand in) that NPC Crew has not
--    claimed yet gets the matching crew category, through St.SetManual: the same call the NPC Crew Storage panel's
--    right-click "category" menu makes, after the same tile-clash check (St.TileConflict). Empire tags map to crew
--    categories (TAG_TO_CAT); a box with several tags takes the category most of its tags share (ties: crew list order);
--    tags with no crew match (Compost, Animals, Animal parts, Furniture) are skipped. Since 1 Dec 2026 untagged boxes
--    are labelled too (fridges and freezers "fresh", composters never, the rest "misc"), and the same pass runs by
--    itself every game hour for every crew base (1b below). Left alone: boxes the crew already labelled or excluded,
--    its intake / order / fish / yield / manure / ingredient crates, and boxes in a crew category zone.
--    Running it again changes nothing. Labelled boxes are where every crew job looks for tools and supplies.
-- 2. ARM THE CREW  (EmpireQoL_CrewArm, single player)
--    Each of your crew near the base (in the crew base area or within NEAR_TILES of you) with no firearm gets the
--    weakest spare firearm in base storage (lowest max damage; never a favourite, never the type you carry in your
--    hands or hotbar, guns that share your loadout's ammo only when nothing else is left, only guns whose ammo is in
--    the base), then up to MAX_MAGS loaded magazines and up to MAX_ROUNDS rounds (loose first, then whole boxes) of its
--    ammo. The gun goes through BanditsNPC.Interact.EquipWeapon (the one door every NPC Crew equip uses, then the item
--    leaves its crate the way NPC Crew's tool swap does it); mags and rounds go through the V > Give hand-over
--    (BanditsNPCDialogWindow.giveToCompanion: carry-limit, manifest and old-body checks) and one SyncAmmo after, exactly
--    like NPC Crew's own "Give". Then a Keep row "restock" for that ammo (KEEP_ROUNDS rounds) and, with RESTOCK_ON,
--    her Auto-refill switch, so she tops herself up from the labelled boxes at base.
--    Skipped and said in the console: crew that already carry a gun, crew set to melee only, a hand-over in flight,
--    an old body (NPC Crew's own refusal), anyone far from the base.
--
-- DESIGN (references, internal only): stockpile priority + "members pick their own gear" and
--   squad uniforms (you set it once, the crew equips from storage), an "equip from locker" button (one
--   press, best-for-them pick, ammo comes with the gun), copy-paste settings (one click labels many boxes
--   from what you already set). Ours: two Empire menu buttons, a halo with the result and one console line per action.
-- PERFORMANCE: nothing runs per frame or per tick. Label reads the Storage overview rows once (EmpireSortAll.storage.list)
--   and writes only boxes that change, on click and once a game hour (1b); Arm (on click only) reads the base index
--   (EmpireBaseCache) and the loaded crew list (BanditZombie.CacheLightB), scans only the containers that hold the
--   chosen gun's ammo and mags, and caches item-script lookups per type.
-- UNVERIFIED in game: giveToCompanion is a window method called with a stand-in self ({ zombie = z }; it only reads
--   self.zombie in NPC Crew 3.14.9x); the gun's crate removal after EquipWeapon (same order as NPC Crew's ForestJob);
--   ammo that EquipWeapon's spec names differently from the item's getAmmoType (modded guns); restock trips actually
--   reaching the labelled boxes (NPC Crew's H.PlanRestock reads all its bins).

EmpireCrewQoL = EmpireCrewQoL or {}

local CFG = {
    NEAR_TILES  = 40,     -- crew this close to you count as "near the base" even outside the crew base area
    MAX_MAGS    = 3,      -- loaded magazines per crew member
    MAX_ROUNDS  = 60,     -- loose rounds / whole boxes per crew member
    KEEP_ROUNDS = 60,     -- the Keep row's level (ammo rows count rounds)
    RESTOCK_ON  = true,   -- also switch on her Auto-refill (the Keep rows do nothing while it is off)
    MAX_TRIES   = 3,      -- guns tried per crew member before giving up (a modded gun NPC Crew cannot use)
}
EmpireCrewQoL.cfg = CFG

-- Empire storage tag -> NPC Crew category (St.CATS). Same split as NPC Crew's own DISPCAT/CatOf.
local TAG_TO_CAT = {
    Perishable = "fresh", Frozen = "fresh", DryFood = "food", Cooking = "tools",
    Water = "drinks", Drinks = "drinks", Alcohol = "drinks",
    Gun = "weapons", Weapon = "weapons", GunParts = "weapons", Explosives = "weapons",
    Ammo = "ammo", Mags = "ammo", AmmoVehicle = "ammo",
    Armor = "clothing", Clothing = "clothing", Accessory = "clothing",
    Medical = "medical",
    Tools = "tools", Light = "tools", Gardening = "tools", Fishing = "tools", Trapping = "tools", Camping = "tools",
    Materials = "materials", Building = "materials", Textiles = "materials", Smithing = "materials", VehicleParts = "vehicle",
    Books = "literature", SkillBooks = "literature",
    Electronics = "misc", Chemicals = "misc", Household = "misc", Bags = "misc", Entertainment = "misc", Misc = "misc",
    -- no crew match: Compost, Animals, AnimalParts, Furniture
}
EmpireCrewQoL.TAG_TO_CAT = TAG_TO_CAT
local CAT_ORDER = { "food", "fresh", "drinks", "weapons", "ammo", "clothing", "medical",
                    "tools", "materials", "vehicle", "literature", "misc" }   -- NPC Crew St.CATS order (tie-break)

local LOG = "[EmpireQoL] Crew QoL: "

-- ---------- small helpers ----------
local function say(player, msg, ok)
    if not player then return end
    pcall(function()
        local c = ok and HaloTextHelper.getColorGreen() or HaloTextHelper.getColorRed()
        HaloTextHelper.addTextWithArrow(player, msg, "[br/]", false, c)
    end)
end

local function isFn(t, k) return type(t) == "table" and type(t[k]) == "function" end

local function isMP()
    local mp = false
    if type(isClient) == "function" then mp = isClient() and true or false end
    return mp
end

-- The NPC Crew calls Label needs, or nil + why.
local function storageApi()
    local B = BanditsNPC
    if type(B) ~= "table" then return nil, "NPC Crew isn't running" end
    local St, R, Base, Z = B.Storage, B.BeaconRegistry, B.Base, B.Zones
    if not (isFn(St, "SetManual") and isFn(St, "AddressOf") and isFn(St, "BinKey") and isFn(St, "Data")
            and isFn(R, "Sites") and isFn(R, "KeyFor") and isFn(Base, "SiteNear") and isFn(Base, "Zone")
            and isFn(Z, "Contains")) then
        return nil, "NPC Crew storage isn't available"
    end
    return { B = B, St = St, R = R, Base = Base, Z = Z }
end

-- The NPC Crew calls Arm needs, or nil + why.
local function armApi()
    local B = BanditsNPC
    if type(B) ~= "table" then return nil, "NPC Crew isn't running" end
    local I = B.Interact
    if not (isFn(I, "EquipWeapon") and isFn(I, "SyncAmmo") and isFn(I, "RoundNameFor") and isFn(B, "IsMine")
            and isFn(BanditsNPCDialogWindow, "giveToCompanion")
            and type(BanditZombie) == "table" and type(BanditZombie.CacheLightB) == "table"
            and type(BanditZombie.Cache) == "table") then
        return nil, "NPC Crew's hand-over isn't available"
    end
    return { B = B, I = I, St = B.Storage, Pm = B.Persistence, K = B.Keep, Base = B.Base, Z = B.Zones }
end

function EmpireCrewQoL.crewReady() return storageApi() ~= nil end
function EmpireCrewQoL.armReady() return armApi() ~= nil end

local function floorPos(o)
    return math.floor(o:getX()), math.floor(o:getY()), math.floor(o:getZ())
end

-- The crew base (site + zone) the player stands in, or nil.
local function crewBaseAt(api, x, y, z)
    if not (api.Base and isFn(api.Base, "SiteNear") and isFn(api.Base, "Zone") and isFn(api.Z, "Contains")) then return nil end
    local site = api.Base.SiteNear(x, y, z)
    local zone = site and api.Base.Zone(site)
    if zone and api.Z.Contains(zone, x + 0.5, y + 0.5, z) then return site, zone end
    return nil
end

-- One crew category for a set of Empire tags: the one most tags map to; ties go to the earlier crew category.
function EmpireCrewQoL.catForTags(tags)
    if type(tags) ~= "table" then return nil end
    local votes = {}
    for tag, on in pairs(tags) do
        local cat = on and TAG_TO_CAT[tag]
        if cat then votes[cat] = (votes[cat] or 0) + 1 end
    end
    local best, bestN = nil, 0
    for _, cat in ipairs(CAT_ORDER) do
        local n = votes[cat] or 0
        if n > bestN then best, bestN = cat, n end
    end
    return best
end

-- ============================================================
-- 1. Label my boxes for the crew
-- ============================================================
-- The crew category for a box with no Empire tag (1 Dec 2026): a fridge or freezer holds fresh food, a composter is not
-- storage (the manure crate is NPC Crew's own), anything else takes anything.
-- Appliances and stations are not storage, even untagged (King's 1 Dec log: hands off put the collection crate on a
-- Barbecue): matched as lowercase words in the container type.
local NOT_STORAGE = { "barbecue", "bbq", "stove", "oven", "microwave", "fireplace", "campfire", "toaster", "coffee", "grill",
                      "furnace", "forge", "kiln", "smelt", "generator", "trough", "compost", "fueltank", "corpse" }
EmpireCrewQoL.NOT_STORAGE = NOT_STORAGE
local function notStorage(c)
    local t = ""
    pcall(function() t = string.lower(c:getType() or "") end)
    for _, w in ipairs(NOT_STORAGE) do if t:find(w, 1, true) then return true end end
    return false
end
function EmpireCrewQoL.catForRow(row)
    if type(row) ~= "table" then return nil end
    if row.tags then return EmpireCrewQoL.catForTags(row.tags) end
    if row.c and notStorage(row.c) then return nil end
    if row.kind == "compost" then return nil end
    if row.kind == "fridge" or row.kind == "freezer" then return "fresh" end
    return "misc"
end

-- One box: label it for the crew base (site, siteKey) when nothing claims it yet. Counts into res.
local function labelRow(api, ctx, site, siteKey, row, res, byCat)
    local St, R = api.St, api.R
    local a = St.AddressOf(row.c)
    if not a then res.refused = res.refused + 1; return end
    local key = St.BinKey(a.x, a.y, a.z, a.idx)
    site = R.Sites()[siteKey] or site   -- every SetManual pushes a fresh copy of the site
    local s = St.Data(site)
    local cat = EmpireCrewQoL.catForRow(row)
    local catAt = ctx.catAt[siteKey]
    if catAt == nil then
        catAt = isFn(St, "CatResolver") and St.CatResolver(site) or false
        ctx.catAt[siteKey] = catAt
    end
    if s.manual[key] ~= nil then
        res.already = res.already + 1
    elseif s.intake == key or (type(s.intakes) == "table" and s.intakes[key] ~= nil)
        or (type(s.orders) == "table" and s.orders[key] ~= nil) or ctx.special[key] ~= nil
        or (ctx.jobRole and ctx.jobRole(row.c)) or (catAt and catAt(a.x, a.y, a.z)) then
        res.claimed = res.claimed + 1
    elseif not cat then
        res.nomatch = res.nomatch + 1
    elseif isFn(St, "TileConflict") and St.TileConflict(site, key, cat) then
        res.clash = res.clash + 1
    else
        local ok, whyM = St.SetManual(site, key, cat)
        if ok then
            res.labelled = res.labelled + 1
            byCat[cat] = (byCat[cat] or 0) + 1
            if not row.tags then res.untagged = res.untagged + 1 end
        else
            res.refused = res.refused + 1
            print(LOG .. "label: NPC Crew refused " .. key .. " as " .. cat .. " (" .. tostring(whyM) .. ")")
        end
    end
end

-- The shared pass. onlySite: label boxes of that crew base only (the button), else every box in any crew base area.
local function labelPass(api, player, onlySite, onlyZone)
    local St, R, Z = api.St, api.R, api.Z
    if EmpireSortConfig and type(EmpireSortConfig.crewClaimsChanged) == "function" then EmpireSortConfig.crewClaimsChanged() end
    local ctx = {
        jobRole = EmpireSortConfig and EmpireSortConfig.crewRoleOf,
        special = isFn(St, "SpecialCrateRoles") and St.SpecialCrateRoles() or {},
        catAt = {},
    }
    local res = { labelled = 0, already = 0, claimed = 0, nomatch = 0, clash = 0, refused = 0, outside = 0, tagged = 0,
                  untagged = 0, rows = 0 }
    local byCat = {}
    for _, row in ipairs(EmpireSortAll.storage.list(player)) do
        if row.canTag ~= false and row.c then
            res.rows = res.rows + 1
            if row.tags then res.tagged = res.tagged + 1 end
            local site, zone = onlySite, onlyZone
            if not onlySite then site, zone = crewBaseAt(api, row.x, row.y, row.z) end
            if not (site and zone and Z.Contains(zone, row.x + 0.5, row.y + 0.5, row.z)) then
                res.outside = res.outside + 1
            else
                labelRow(api, ctx, site, R.KeyFor(site.x, site.y, site.z or 0), row, res, byCat)
            end
        end
    end
    local parts = {}
    for _, cat in ipairs(CAT_ORDER) do if byCat[cat] then parts[#parts + 1] = cat .. " " .. byCat[cat] end end
    res.summary = string.format("labelled %d boxes for the crew (%s; %d had no Empire tag); already labelled %d, crew job or zone "
        .. "crates %d, no crew match %d, tile clash %d, refused %d, outside the crew area %d", res.labelled,
        #parts > 0 and table.concat(parts, ", ") or "none", res.untagged, res.already, res.claimed, res.nomatch, res.clash,
        res.refused, res.outside)
    return res
end

function EmpireCrewQoL.labelBoxes(player)
    player = player or getSpecificPlayer(0)
    if not player then return nil end
    local api, why = storageApi()
    if not api then
        say(player, why, false); print(LOG .. "label: " .. why); return nil
    end
    if not (EmpireSortAll and EmpireSortAll.storage and type(EmpireSortAll.storage.list) == "function") then
        say(player, "Empire Sort isn't running", false); print(LOG .. "label: EmpireSortAll.storage.list missing"); return nil
    end
    local px, py, pz = floorPos(player)
    local site, zone = crewBaseAt(api, px, py, pz)
    if not site then
        say(player, "Stand inside your crew base area first", false)
        print(LOG .. "label: not inside a crew base area at " .. px .. "," .. py .. "," .. pz); return nil
    end
    local res = labelPass(api, player, site, zone)
    print(LOG .. res.summary)
    if res.labelled > 0 then
        say(player, "Labelled " .. res.labelled .. (res.labelled == 1 and " box" or " boxes") .. " for the crew", true)
    elseif res.rows - res.outside == 0 then
        say(player, "No Empire boxes in the crew area", false)
    else
        say(player, "Nothing new to label for the crew", true)
    end
    return res
end

-- ============================================================
-- 1b. Empire storage is the crew's storage, all the time (1 Dec 2026)
-- ============================================================
-- King, 1 Dec 2026: "i got charles davis to get to felling but he then said he got no axe??? wtf we literally said the
-- entire empire storage is open for crew for appropriate things". Every base job of NPC Crew (forester, fisher, farmer,
-- animal keeper, water carrier, cook) looks for its tools and supplies in its bag, the crew's labelled boxes (St.BinsFor)
-- and the intake, never in the rest of the base. The button above labelled tagged boxes once, so an untagged box, a
-- fridge, a box placed later or a box 79 filed a drop into stayed invisible. Now every Empire box inside a crew base
-- area is labelled for that base, untagged ones too (EmpireCrewQoL.catForRow), on the first ten-minute tick after load
-- and then every game hour. Nothing else changes: a box NPC Crew already labelled or excluded ("never touch"), its
-- intake, order, fish, yield, manure and ingredient crates and crew-zone crates are left alone, and Empire Sort still
-- sorts every labelled box (category bins stay normal storage, EmpireSortAll_Config CREW_SKIP_ROLES).
-- PERFORMANCE: one Storage overview read (EmpireSortAll.storage.list) a game hour, only when NPC Crew runs, on a single
-- player game, and with the player inside an Empire base (the list is empty elsewhere); writes only boxes that change.
-- One console line when it labels something.
CFG.AUTO_LABEL = true
function EmpireCrewQoL.labelAll(player)
    if not CFG.AUTO_LABEL or isMP() then return nil end
    player = player or getSpecificPlayer(0)
    if not player then return nil end
    local api = storageApi()
    if not api then return nil end
    if not (EmpireSortAll and EmpireSortAll.storage and type(EmpireSortAll.storage.list) == "function") then return nil end
    local res = labelPass(api, player, nil, nil)
    if res.labelled > 0 or res.refused > 0 then print(LOG .. "auto: " .. res.summary) end
    return res
end

local autoDone = false
local function autoLabel()
    local ok, err = pcall(EmpireCrewQoL.labelAll)
    if not ok then print(LOG .. "auto label failed: " .. tostring(err)) end
end
if Events then
    if Events.EveryTenMinutes then
        Events.EveryTenMinutes.Add(function() if not autoDone then autoDone = true; autoLabel() end end)
    end
    if Events.EveryHours then Events.EveryHours.Add(autoLabel) end
end

-- ============================================================
-- 2. Arm the crew
-- ============================================================
local scriptInfo = {}   -- fullType -> { dmg, name } for firearms, false for everything else (types never change)

local function gunScript(ft)
    local e = scriptInfo[ft]
    if e == nil then
        e = false
        local s = getScriptManager():FindItem(ft)
        if s and s:isRanged() then e = { dmg = s:getMaxDamage() or 0, name = s:getDisplayName() or ft } end
        scriptInfo[ft] = e
    end
    return e or nil
end

local function displayName(ft)
    local s = getScriptManager():FindItem(ft)
    return (s and s:getDisplayName()) or ft
end

local function isGun(w)
    return w ~= nil and instanceof(w, "HandWeapon") and w:isRanged() == true
end

-- the round a gun or magazine fires (vanilla reads getAmmoType():getItemKey())
local function ammoKey(x)
    local at = x:getAmmoType()
    if at == nil then return nil end
    if type(at) == "string" then return at ~= "" and at or nil end
    local k = at:getItemKey()
    return k and tostring(k) or nil
end

-- the guns he carries ready (hands + hotbar, the pre-trip restock's loadout) and the rounds they fire
local function loadout(player)
    local types, ammo = {}, {}
    local function add(w)
        if isGun(w) then
            types[w:getFullType()] = true
            local k = ammoKey(w); if k then ammo[k] = true end
        end
    end
    add(player:getPrimaryHandItem()); add(player:getSecondaryHandItem())
    local hb = getPlayerHotbar(player:getPlayerNum())
    if hb and type(hb.attachedItems) == "table" then for _, it in pairs(hb.attachedItems) do add(it) end end
    return types, ammo
end

local function held(it)
    return EmpireAutoChores ~= nil and type(EmpireAutoChores.isHeld) == "function" and EmpireAutoChores.isHeld(it) == true
end

-- free to hand out: still in that box, not a favourite, not held by the auto-chores, not handed out this click
local function free(it, c, used)
    return not used[it] and it:getContainer() == c and not it:isFavorite() and not held(it)
end

-- every free item of a type in the base: { {it=, c=} ... }
local function itemsOf(idx, ft, used, max)
    local out = {}
    local rec = idx.byType[ft]
    if not rec then return out end
    for _, c in ipairs(rec.containers) do
        local items = c:getItems()
        for i = 0, items:size() - 1 do
            local it = items:get(i)
            if it:getFullType() == ft and free(it, c, used) then
                out[#out + 1] = { it = it, c = c }
                if max and #out >= max then return out end
            end
        end
    end
    return out
end

local function boxesFor(round)
    local out = {}
    local boxes = BanditsNPC.AMMO_BOXES
    if type(boxes) == "table" then
        for ft, b in pairs(boxes) do if type(b) == "table" and b.round == round then out[#out + 1] = ft end end
    end
    table.sort(out)
    return out
end

local function loadedMags(idx, magType, used)
    local out = {}
    for _, e in ipairs(itemsOf(idx, magType, used)) do
        local n = e.it:getCurrentAmmoCount() or 0
        if n > 0 then e.n = n; out[#out + 1] = e end
    end
    table.sort(out, function(a, b) return a.n > b.n end)
    return out
end

-- does the base hold ammo for this round / magazine (loose rounds, a box, a loaded mag)?
local function ammoInBase(idx, round, magType, used)
    if round and #itemsOf(idx, round, used, 1) > 0 then return true end
    if round then
        for _, ft in ipairs(boxesFor(round)) do if #itemsOf(idx, ft, used, 1) > 0 then return true end end
    end
    if magType and magType ~= "" and #loadedMags(idx, magType, used) > 0 then return true end
    return false
end

-- the spare guns in the base, weakest first: { {ft, dmg, name} ... }, never his loadout types
local function spareGunTypes(idx, loadTypes)
    local list = {}
    for ft, rec in pairs(idx.byType) do
        if rec.count > 0 and not loadTypes[ft] then
            local g = gunScript(ft)
            if g then list[#list + 1] = { ft = ft, dmg = g.dmg, name = g.name } end
        end
    end
    table.sort(list, function(a, b) if a.dmg ~= b.dmg then return a.dmg < b.dmg end return a.ft < b.ft end)
    return list
end

-- the weakest usable spare gun with ammo in the base. Guns firing his own loadout's rounds only when nothing else is left.
local function pickGun(api, idx, types, used, badType, loadAmmo)
    local I = api.I
    for pass = 1, 2 do
        for _, g in ipairs(types) do
            if not badType[g.ft] then
                for _, e in ipairs(itemsOf(idx, g.ft, used)) do
                    local it = e.it
                    if isGun(it) and (not isFn(api.B, "Usable") or api.B.Usable(it))
                        and not (isFn(I, "UbMode") and I.UbMode(it)) then
                        local round, mag = ammoKey(it), it:getMagazineType()
                        local mine = round ~= nil and loadAmmo[round] == true
                        if (pass == 2 or not mine) and ammoInBase(idx, round, mag, used) then
                            return it, e.c, g
                        end
                        break   -- one item answers for its type
                    end
                end
            end
        end
    end
    return nil
end

local function hasFirearm(brain)
    local w = brain.weapons
    return type(w) == "table" and ((type(w.primary) == "table" and w.primary.name ~= nil)
        or (type(w.secondary) == "table" and w.secondary.name ~= nil))
end

-- your crew near the base, nearest first: { {z=, brain=, d=} ... }
local function crewNear(api, player, zone)
    local px, py = player:getX(), player:getY()
    local out = {}
    for id, e in pairs(BanditZombie.CacheLightB) do   -- keyed by id; BanditZombie.Cache holds the body under the same id
        local b = type(e) == "table" and e.brain or nil
        if type(b) == "table" and api.B.IsMine(b) then
            local z = BanditZombie.Cache[id]
            if z and not z:isDead() then
                local zx, zy, zz = z:getX(), z:getY(), z:getZ()
                local d = math.sqrt((zx - px) * (zx - px) + (zy - py) * (zy - py))
                local inArea = zone ~= nil and api.Z.Contains(zone, zx, zy, math.floor(zz))
                if inArea or d <= CFG.NEAR_TILES then out[#out + 1] = { z = z, brain = b, d = d } end
            end
        end
    end
    table.sort(out, function(a, b) return a.d < b.d end)
    return out
end

-- hand one item over through NPC Crew's own V > Give (SP). Returns true, or false + why.
local function give(api, z, e, ctx)
    local got, why = BanditsNPCDialogWindow.giveToCompanion({ zombie = z }, e.it, ctx)
    if not got then return false, why or "full" end
    if isFn(api.St, "TellServerRemoved") then api.St.TellServerRemoved(e.c, e.it) end
    return true
end

-- arm one crew member. Returns a result line for the console and the gun's name, or nil + why skipped.
local function armOne(api, idx, m, types, used, badType, loadAmmo)
    local I, Pm, z = api.I, api.Pm, m.z
    local brain = m.brain
    if brain.npcNoGuns then return nil, "melee only" end
    if type(brain.weapons) ~= "table" then return nil, "no weapon slots" end
    if hasFirearm(brain) then return nil, "has a gun" end
    if isFn(I, "HandoverBusy") and I.HandoverBusy(z, brain) then return nil, "hand-over in flight" end
    if Pm and isFn(Pm, "OldGen") and Pm.OldGen(z, brain) == true then return nil, "old body" end
    local gun, g, ok, slot
    for _ = 1, CFG.MAX_TRIES do
        local pickedFrom
        gun, pickedFrom, g = pickGun(api, idx, types, used, badType, loadAmmo)
        if not gun then break end
        ok, slot = I.EquipWeapon(z, g.ft, gun)
        if ok then break end
        gun = nil
        if slot == nil then return nil, "refused by NPC Crew" end   -- EquipWeapon: not commandable / no brain
        if slot == "busy" then return nil, "busy" end                 -- hers, not the gun's: try again later
        print(LOG .. "arm: NPC Crew would not equip " .. g.ft .. " (" .. tostring(slot) .. "), trying the next gun")
        badType[g.ft] = true   -- for the whole click: the next crew member would be refused the same type
    end
    if not (gun and ok) then return nil, "no spare gun with ammo" end
    used[gun] = true
    -- the gun is a type on her brain now: take the item out of its crate (NPC Crew's tool swap does the same)
    local c = gun:getContainer()
    if c then
        c:Remove(gun)
        if isFn(api.St, "TellServerRemoved") then api.St.TellServerRemoved(c, gun) end
    end
    local live = (BanditBrain and isFn(BanditBrain, "Get") and BanditBrain.Get(z)) or brain
    if Pm and isFn(Pm, "Record") then Pm.Record(z, live) end
    local spec = type(live.weapons) == "table" and live.weapons[slot] or nil
    local round = type(spec) == "table" and I.RoundNameFor(spec) or nil
    local magName = type(spec) == "table" and spec.type == "mag" and spec.magName or nil
    -- magazines and rounds through the hand-over, then one SyncAmmo (like NPC Crew's Give button)
    local ctx = { room = (Pm and isFn(Pm, "ManifestRoom")) and Pm.ManifestRoom(z) or nil }
    local mags, rounds, stop = 0, 0, nil
    if magName then
        for _, e in ipairs(loadedMags(idx, magName, used)) do
            if mags >= CFG.MAX_MAGS then break end
            local gave, why = give(api, z, e, ctx)
            if not gave then stop = why; break end
            used[e.it] = true; mags = mags + 1
        end
    end
    if round and not stop then
        for _, e in ipairs(itemsOf(idx, round, used, CFG.MAX_ROUNDS)) do
            local gave, why = give(api, z, e, ctx)
            if not gave then stop = why; break end
            used[e.it] = true; rounds = rounds + 1
        end
        local boxes = BanditsNPC.AMMO_BOXES or {}
        for _, ft in ipairs(boxesFor(round)) do
            if stop then break end
            local per = tonumber(boxes[ft].count) or 0
            for _, e in ipairs(itemsOf(idx, ft, used)) do
                if rounds > 0 and rounds + per > CFG.MAX_ROUNDS then break end
                local gave, why = give(api, z, e, ctx)
                if not gave then stop = why; break end
                used[e.it] = true; rounds = rounds + per
            end
        end
    end
    if mags + rounds > 0 then I.SyncAmmo(z) end
    -- a Keep row "restock" for that ammo, so she tops herself up at base
    local keep = "no keep row"
    if round and isFn(I, "SetKeepFetch") then
        local kOk, kWhy = I.SetKeepFetch(z, round, true, displayName(round), CFG.KEEP_ROUNDS, magName)
        keep = "keep " .. round .. " " .. CFG.KEEP_ROUNDS .. ": " .. tostring(kOk and kWhy or ("not set, " .. tostring(kWhy)))
        if kOk and CFG.RESTOCK_ON and not live.autoRefill and isFn(I, "SetAutoRefill") then
            I.SetAutoRefill(z, true)
            keep = keep .. ", auto-refill switched on"
        end
    end
    local who = tostring(live.fullname or brain.fullname or "crew member")
    local line = string.format("armed %s with %s (max damage %.2f) + %d mags, %d rounds of %s%s; %s", who, g.ft, g.dmg or 0,
        mags, rounds, tostring(round), stop and (" (stopped: " .. tostring(stop) .. ")") or "", keep)
    return line, who, g.name
end

function EmpireCrewQoL.armCrew(player)
    player = player or getSpecificPlayer(0)
    if not player then return nil end
    local api, why = armApi()
    if not api then
        say(player, why, false); print(LOG .. "arm: " .. why); return nil
    end
    if isMP() then
        say(player, "Arm the crew works in single player only", false); print(LOG .. "arm: multiplayer, not run"); return nil
    end
    local idx = EmpireBaseCache and type(EmpireBaseCache.get) == "function" and EmpireBaseCache.get() or nil
    if not idx then
        say(player, "Stand in your base first", false); print(LOG .. "arm: not in a base"); return nil
    end
    local px, py, pz = floorPos(player)
    local _, zone = crewBaseAt(api, px, py, pz)
    local loadTypes, loadAmmo = loadout(player)
    local types = spareGunTypes(idx, loadTypes)
    local used, badType, armed, names, skipped = {}, {}, 0, {}, {}
    for _, m in ipairs(crewNear(api, player, zone)) do
        local line, whoOrWhy, gunName = armOne(api, idx, m, types, used, badType, loadAmmo)
        if line then
            armed = armed + 1
            names[#names + 1] = whoOrWhy .. " (" .. tostring(gunName) .. ")"
            print(LOG .. line)
        else
            skipped[whoOrWhy] = (skipped[whoOrWhy] or 0) + 1
            print(LOG .. "arm: skipped " .. tostring(m.brain.fullname or "crew member") .. ": " .. tostring(whoOrWhy))
        end
    end
    if armed > 0 and type(EmpireBaseCache.invalidate) == "function" then EmpireBaseCache.invalidate() end
    local parts = {}
    for k, n in pairs(skipped) do parts[#parts + 1] = n .. " " .. k end
    table.sort(parts)
    print(string.format("%sarmed %d crew; skipped: %s", LOG, armed, #parts > 0 and table.concat(parts, ", ") or "none"))
    if armed > 0 then
        local msg = armed <= 2 and ("Armed " .. table.concat(names, ", ")) or ("Armed " .. armed .. " crew with spare guns")
        say(player, msg, true)
    elseif skipped["no spare gun with ammo"] then
        say(player, "No spare gun with ammo in the base", false)
    elseif #parts > 0 then
        say(player, "No unarmed crew near the base", false)
    else
        say(player, "No crew near the base", false)
    end
    return armed
end

-- globals for the Empire menu (Numpad 0 > Base)
function EmpireQoL_CrewLabelBoxes(player) return EmpireCrewQoL.labelBoxes(player) end
function EmpireQoL_CrewArm(player) return EmpireCrewQoL.armCrew(player) end

print("[EmpireQoL] Crew QoL loaded: Empire menu > Base > Label my boxes for the crew / Arm the crew (weakest spare guns, "
    .. CFG.MAX_MAGS .. " mags, " .. CFG.MAX_ROUNDS .. " rounds, keep " .. CFG.KEEP_ROUNDS .. ")")
