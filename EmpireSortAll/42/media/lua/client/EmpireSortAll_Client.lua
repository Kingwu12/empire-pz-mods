-- ============================================================
-- Empire Smart Sort v3  (type affinity + tags + respect-existing)
-- F9 / right-click inventory -> "Smart Sort Base".
-- Right-click any storage in the world -> "Empire Storage" to LOCK it to a
-- category (e.g. the gun cabinet = Guns & Ammo). The lock persists in your save.
--
-- How it decides, per container:
--   * Cold storage (fridge/freezer)  -> holds ONLY perishable food. Anything else
--     gets evicted to its proper home. No more electronics in the freezer.
--   * Tagged container               -> holds ONLY its tagged categories. The gun
--     cabinet keeps guns/ammo; nothing else creeps in, nothing gets pulled out.
--   * A few distinctive furniture types auto-claim a category (wardrobe = clothes)
--     so you needn't tag the obvious ones.
--   * EVERY other container (plain crates/shelves) is left exactly as you arranged
--     it -- the sort never shuffles your organised storage around.
-- Loose loot in your inventory + worn bags is filed into the right homes.
-- ============================================================

local RADIUS = 12
local EMPIRE_SORT_DEBUG = false  -- true prints a full breakdown to console on each sort (slow: classifies every stored item)

-- ---- item categorisation ----
local DRY_FOOD = {
    TinnedBeans=true, TinnedSardines=true, TinnedCorn=true, TinnedPeas=true,
    CannedCorn=true, CannedPeas=true, CannedTomato=true, CannedBolognese=true,
    CannedChili=true, CannedCarrots=true, CannedMushroomSoup=true,
    TinnedSoup=true, CornedBeef=true, TunaTin=true, Dogfood=true,
    Rice=true, RiceUncooked=true, Pasta=true, PastaUncooked=true,
    Crackers=true, Chips=true, Crisps=true, Sugar=true, Flour=true,
    Cereal=true, Coffee=true, Honey=true, Salt=true, Pop=true,
    CandyPackage=true, BeefJerky=true, Twiggies=true,
}

-- The game tags every item with a DisplayCategory (its own in-game label). We read
-- that and fold the 50-odd game labels into clean storage buckets. Anything we don't
-- explicitly map keeps its raw game label as its own bucket -- so nothing lands in a
-- generic pile, and MODDED items auto-sort by whatever label their mod gave them.
local CAT_MAP = {
    -- ===== FOOD (mapped to "Food" -> split into Perishable / DryFood below by spoilage) =====
    Food="Food",
    FoodP="Food", FoodB="Food", FoodN="Food", FoodS="Food", FoodC="Food", -- Hydrocraft food families
    AnimalDead="Food",                              -- HC carcasses / butchered meat -> fridge
    -- ===== DRINK =====
    Water="Water", WaterContainer="Water",
    -- ===== COOKING =====
    Cooking="Cooking", CookRef="Cooking",
    -- ===== COMBAT =====
    Weapon="Weapon", WeaponCrafted="Weapon", WepMelee="Weapon", WepShield="Weapon", WepBow="Weapon",
    WepRange="Gun", WepFire="Gun",
    MilitaryFirearms="Gun", CivilianFirearms="Gun", PoliceFirearms="Gun",
    WeaponPart="GunParts", WepPart="GunParts", FirearmPart="GunParts",
    Ammo="Ammo", WepAmmoMag="Mags", AmmoBox="Ammo", AmmoCarton="Ammo",
    Bullets="Ammo", Casings="Ammo", Magazine="Mags",   -- gun mags: own tag, see magsFollowAmmo
    Explosives="Explosives", WepBomb="Explosives",
    -- ===== MEDICAL (incl. HC drugs/pills, which are Type=Food but belong with meds) =====
    FirstAid="Medical", Bandage="Medical", Medical="Medical", Drugs="Medical",
    -- ===== TOOLS / TECH / VEHICLE =====
    Tool="Tools", ToolWeapon="Tools",
    VehicleMaintenance="VehicleParts",
    Electronics="Electronics", Communications="Electronics", CraftElec="Electronics", -- HC CraftElec = electronics
    Devices="Electronics",
    Tuning="VehicleParts", TuningService="VehicleParts",
    LightSource="Light", FireSource="Light",
    -- ===== OUTDOORS / SURVIVAL (HC Sur* family + manure -> gardening) =====
    Gardening="Gardening", SurFarm="Gardening", SurFor="Gardening", SurApi="Gardening", AnimalPoop="Gardening",
    Fishing="Fishing", SurFish="Fishing", SurBug="Fishing",
    Trapping="Trapping", SurTrap="Trapping", SurHunt="Trapping",
    Camping="Camping", SurCamp="Camping",
    -- ===== MATERIALS / CRAFTING (HC Craft* metalwork/carpentry/masonry/mining/bone/gem/etc.) =====
    -- RecipeResource is a MIXED vanilla bucket (recipe mags/schematics/picture books = reading,
    -- vs empty seed bags = gardening). NOT mapped here -- split by item type in categoryOfRaw.
    Material="Materials", Paint="Materials", Mineral="Materials", Fuel="Materials", Tile="Materials",
    Craft="Materials", Crafting="Materials", CraftMet="Materials", CraftMetal="Materials",
    CraftCarp="Materials", CraftMas="Materials", CraftMine="Materials", CraftBone="Materials",
    CraftGem="Materials", CraftRec="Materials", CraftRef="Materials", CraftInd="Materials",
    CraftMisc="Materials", CraftAmmo="Materials", CraftCom="Materials", CraftDist="Materials",
    -- ===== CHEMICALS (own shelf -- HC CraftChem is 300+ lab/chemistry items) =====
    CraftChem="Chemicals",
    -- ===== ANIMALS (live animals, cages, animal misc) =====
    Animal="Animals", AnimalMisc="Animals", AnimalEnc="Animals",
    -- ===== BOOKS / READING (HC LitR recipe mags, LitE books) =====
    Literature="Books", Cartography="Books", LitR="Books", LitE="Books", LitW="Books",
    SkillBook="SkillBooks",
    -- ===== ENTERTAINMENT (toys, instruments, sports, fitness) =====
    Entertainment="Entertainment", Sports="Entertainment", Toy="Entertainment",
    Instrument="Entertainment", Fitness="Entertainment",
    -- ===== CLOTHING (HC Cloth* families + appearance/accessories) =====
    Clothing="Clothing", ClothP="Clothing", ClothN="Clothing", ClothM="Clothing",
    Accessory="Accessory",
    Appearance="Household", Appear="Household",
    -- ARMOUR (body armour / protective gear -> its own shelf with the combat kit)
    ProtectiveGear="Armor", BulletproofVest="Armor",
    -- ===== CONTAINERS / FURNITURE / HOUSEHOLD =====
    Bag="Bags", Container="Bags",
    Furniture="Furniture",
    Household="Household", Cleaning="Household",
    -- ===== JUNK / MISC (HC Useless/Trash/Money + vanilla corpse/body labels) =====
    Misc="Misc", Junk="Misc", Useless="Misc", Trash="Misc", Money="Misc", Item="Misc", Memento="Misc",
    Corpse="Misc", MaleBody="Misc", Wound="Misc", ZedDmg="Misc", Hidden="Misc", Security="Misc",
    -- ===== ANIMAL PARTS (butchered parts -- vanilla labels each species separately) =====
    AnimalPart="AnimalParts",
    Badger="AnimalParts", Beaver="AnimalParts", Bunny="AnimalParts", Fox="AnimalParts",
    Hedgehog="AnimalParts", Mole="AnimalParts", Raccoon="AnimalParts", Squirrel="AnimalParts",
}

-- ===== improvised weapons -> stored by FUNCTION, not the armoury =====
-- A frying pan / shovel / bat / axe is wielded as a weapon (DisplayCategory "<X>Weapon")
-- but you STORE it where it's used. Map each suffix label to its real home. Only a
-- DESIGNED weapon (DisplayCategory Weapon/WeaponCrafted) goes to the weapon locker.
local IMPROV_WEAPON_BASE = {
    ToolWeapon="Tools", CookingWeapon="Cooking", HouseholdWeapon="Household",
    GardeningWeapon="Gardening", SportsWeapon="Entertainment", FishingWeapon="Fishing",
    InstrumentWeapon="Entertainment", JunkWeapon="Misc", MaterialWeapon="Materials",
    AnimalPartWeapon="AnimalParts", FirstAidWeapon="Medical",
    VehicleMaintenanceWeapon="VehicleParts",
}

-- the improvised-weapon labels whose hard hitters are real melee weapons (see the HandWeapon branch below)
local WEAPON_IF_STRONG = { ToolWeapon = true, GardeningWeapon = true, SportsWeapon = true, AnimalPartWeapon = true }

-- ===== drink split (used inside the food branch) =====
-- Alcohol and soft drinks come off the food shelves into their own homes. Plain water
-- is mapped to "Water" before the food branch, so it never reaches here.
local ALCOHOL_WORDS = { "beer","wine","whiskey","whisky","vodka","bourbon","tequila",
    "brandy","liquor","cognac","scotch","moonshine","champagne","spiced rum" }
local DRINK_TYPES  = { Pop=true, PopBottle=true }
-- EatType is how the engine DRINKS an item -- a far more reliable "this is a beverage" signal
-- than the display name, so it catches modded energy drinks / sodas whose names don't contain
-- a keyword. Canned + canned-drink eat types -> Drinks (alcohol is caught earlier by the flag).
local DRINK_EATTYPES = { popcan = true, candrink = true }
local DRINK_WORDS  = { "soda","cola","juice","lemonade","energydrink","energy drink",
    "softdrink","soft drink","kool","gatorade","sports drink","iced tea" }
local function hayHas(hay, words)
    for _, w in ipairs(words) do if hay:find(w, 1, true) then return true end end
    return false
end

-- ===== FREEZER vs FRIDGE (how a real survivor sorts cold storage) =====
-- Raw protein / fish / ice cream goes to the FREEZER (frozen = zero spoilage, long-term).
-- Cooked meals, dairy, produce, drinks stay in the FRIDGE (short-term, eat soon).
local FREEZE_FOODTYPES = { Meat=true, Beef=true, Poultry=true, Fish=true, Seafood=true, Sausage=true, Venison=true, Pork=true }
local FROZEN_WORDS = { "ice cream", "icecream", "popsicle", "gelato", "frozen" }
local function isFreezerFood(item, hay)
    if hayHas(hay, FROZEN_WORDS) then return true end
    local ft = nil
    pcall(function() ft = item:getFoodType() end)
    if ft and FREEZE_FOODTYPES[tostring(ft)] then
        local cooked = false
        pcall(function() cooked = item:isCooked() end)
        if not cooked then return true end   -- raw protein -> freeze it; cooked -> fridge
    end
    return false
end

-- ===== animal-part labels: vanilla fragments these into one bucket PER SPECIES =====
local ANIMAL_WORDS = { "raccoon","fox","badger","beaver","bunny","rabbit","hedgehog",
    "mole","squirrel","deer","possum","skunk","carcass","pelt","antler","hoof","talon" }

-- ===== MATERIALS SPLIT (King, 30 Nov 2026: "survival isnt a broad cateogiry that should have medicine and building
-- materials") =====
-- Vanilla files 383 items under DisplayCategory "Material" (plus Paint and the MaterialWeapon planks and pipes): wood
-- and nails, hides and thread, ores and ingots all in one bucket. They are split by item type into three kinds, the
-- way a storage filter splits raw resources into textiles / metals / stone and keeps Building
-- apart from Resources. Rules are lowercase Lua patterns on the item type, first match wins; anything unmatched (and
-- modded labels like CraftMisc) stays "Materials". A box tagged "Materials" (every box tagged before the split) still
-- takes all three kinds: see expandTag. Checked against every vanilla 42.22 Material item.
local MAT_KINDS = { "Building", "Textiles", "Smithing" }
local MATERIAL_RULES = {
    -- forge and kiln work first: unfired clay, moulds, crucibles, blades and tool heads (StoneAxeHead, SwordBlade)
    { "unfired", "Smithing" }, { "mold", "Smithing" }, { "crucible", "Smithing" }, { "head$", "Smithing" },
    { "head_", "Smithing" }, { "blade", "Smithing" }, { "shard", "Smithing" },
    -- building: wood, hardware, glass, masonry, plaster and paint, sandbags, tarps, rope, wire, tape and glue, welding
    { "^log", "Building" }, { "plank", "Building" }, { "branch", "Building" }, { "stick", "Building" },
    { "sapling", "Building" }, { "twigs", "Building" }, { "firewood", "Building" }, { "nail", "Building" },
    { "screw", "Building" }, { "hinge", "Building" }, { "doorknob", "Building" }, { "latch", "Building" },
    { "nutsbolts", "Building" }, { "drawer", "Building" }, { "glasspanel", "Building" }, { "brick", "Building" },
    { "tile", "Building" }, { "shingle", "Building" }, { "pipesegment", "Building" }, { "cement", "Building" },
    { "concrete", "Building" }, { "plaster", "Building" }, { "wallpaper", "Building" }, { "paint", "Building" },
    { "stone", "Building" }, { "quicklime", "Building" }, { "sandbag", "Building" }, { "gravelbag", "Building" },
    { "dirtbag", "Building" }, { "barricade", "Building" }, { "barbedwire", "Building" }, { "wire", "Building" },
    { "tarp", "Building" }, { "rope", "Building" }, { "tape", "Building" }, { "glue", "Building" },
    { "epoxy", "Building" }, { "sheetmetal", "Building" }, { "scrapmetal", "Building" }, { "metalpipe", "Building" },
    { "leadpipe", "Building" }, { "metalbar", "Building" }, { "weldingrod", "Building" }, { "propane", "Building" },
    { "chain", "Building" }, { "railroadspike", "Building" },
    -- leather and fabric: hides, leathers, cloth, strips, thread, yarn, plant fibre, sewing bits
    { "leather", "Textiles" }, { "hide", "Textiles" }, { "fabric", "Textiles" }, { "denim", "Textiles" },
    { "strips", "Textiles" }, { "rippedsheet", "Textiles" }, { "^sheet$", "Textiles" }, { "thread", "Textiles" },
    { "yarn", "Textiles" }, { "twine", "Textiles" }, { "string", "Textiles" }, { "wool", "Textiles" },
    { "flax", "Textiles" }, { "hemp", "Textiles" }, { "burlap", "Textiles" }, { "button", "Textiles" },
    { "buckle", "Textiles" }, { "pillow", "Textiles" }, { "cheesecloth", "Textiles" }, { "floss", "Textiles" },
    { "dye", "Textiles" }, { "braintan", "Textiles" }, { "dogbane", "Textiles" }, { "sinew", "Textiles" },
    -- metal and clay stock: ores, ingots, metal scrap and bars, anvils, forge fuel, raw clay and pottery
    { "ingot", "Smithing" }, { "ore$", "Smithing" }, { "bloom", "Smithing" }, { "hematite", "Smithing" },
    { "malachite", "Smithing" }, { "anvil", "Smithing" }, { "bellows", "Smithing" }, { "drawplate", "Smithing" },
    { "glassblowing", "Smithing" }, { "^coke$", "Smithing" }, { "charcoal", "Smithing" }, { "^clay", "Smithing" },
    { "^iron", "Smithing" }, { "^steel", "Smithing" }, { "^pierced", "Smithing" }, { "copper", "Smithing" },
    { "brass", "Smithing" }, { "gold", "Smithing" }, { "silver", "Smithing" }, { "alumin", "Smithing" },
    { "handle", "Smithing" }, { "flint", "Smithing" },
}
local function materialKind(item)
    local t = ""
    pcall(function() t = (item:getType() or ""):lower() end)
    if t == "" then return nil end
    for _, r in ipairs(MATERIAL_RULES) do
        if t:find(r[1]) then return r[2] end
    end
    return nil
end

-- ===== pattern fallback =====
-- Unmapped labels resolve by keyword so a NEW mod self-classifies instead of spawning a
-- junk bucket per mod (the main cause of category sprawl). Common cases fold together;
-- only a genuinely novel label still falls through to its own bucket downstream.
local function patternBucket(disp)
    if not disp or disp == "" then return nil end
    local d = disp:lower()
    if d:find("firearm", 1, true) then return "Gun" end
    -- NOTE: "magazine" is deliberately NOT here -- gun magazines are already caught by the
    -- exact map (Magazine="Mags") and structurally (getMaxAmmo>0). Keyword-matching "magazine"
    -- only ever mis-grabs READING magazines (skill/recipe mags) and dumps them in Ammo.
    if d:find("ammo", 1, true) or d:find("bullet", 1, true) or d:find("casing", 1, true)
        or d:find("shell", 1, true) then return "Ammo" end
    if d:find("bulletproof", 1, true) or d:find("protection", 1, true)
        or d:find("armor", 1, true) or d:find("armour", 1, true)
        or d:find("plate carrier", 1, true) or d:find("kevlar", 1, true) then return "Armor" end
    if d:find("frockin", 1, true) then return "Clothing" end
    if d:find("first aid", 1, true) or d:find("firstaid", 1, true) or d:find("medic", 1, true) then return "Medical" end
    if d:find("tuning", 1, true) then return "VehicleParts" end
    if d:find("device", 1, true) then return "Electronics" end
    -- skill books get their own shelf; journals/recipe mags are general reading -> Books.
    if d:find("skillbook", 1, true) then return "SkillBooks" end
    if d:find("journal", 1, true) then return "Books" end
    if d:find("recipe", 1, true) then return "Books" end
    if d:find("scrap", 1, true) then return "Materials" end
    for _, w in ipairs(ANIMAL_WORDS) do if d:find(w, 1, true) then return "AnimalParts" end end
    return nil
end

-- War Thunder Vehicle Library ammo: tank/aircraft rounds (module "Base", no shared prefix,
-- so we match an explicit allowlist + a few unmistakable tokens small arms never use). These
-- go to their own "AmmoVehicle" home so they don't clog the normal RF/vanilla ammo box.
local WT_VEHICLE_AMMO = {
    apammo=true, apfsdsammo=true, heammo=true, heatammo=true,
    ["30mmap"]=true, ["30mmhe"]=true, ["792box"]=true, ["792bullets"]=true,
    antitankmissile10=true, machinegun10=true, rocket10=true, rocketnest10=true,
}
local function isVehicleAmmo(item)
    local t = ""
    pcall(function() t = (item:getType() or ""):lower() end)
    if t == "" then return false end
    if WT_VEHICLE_AMMO[t] then return true end
    -- tight patterns only (no loose "heat" -> would catch wheat/heater); future-proofs the
    -- mod's per-vehicle generated rounds without ever grabbing small-arms ammo.
    return t:find("apfsds", 1, true) ~= nil or t:find("heatammo", 1, true) ~= nil
        or t:find("antitankmissile", 1, true) ~= nil or t:find("rocketnest", 1, true) ~= nil
end

-- jewellery / watch / belt / glasses slots: the 42.22 ItemBodyLocation objects (vanilla keys tables by them,
-- ISWearClothing WearClothingAnimations) plus the old strings for earlier builds
local ACC_SLOTS = { Necklace=true, Necklace_Long=true, Ears=true, EarTop=true, Nose=true, BellyButton=true,
    Right_MiddleFinger=true, Left_MiddleFinger=true, Right_RingFinger=true, Left_RingFinger=true,
    Belt=true, BeltExtra=true, Wrist=true, Eyes=true }
for _, n in ipairs({ "NECKLACE", "NECKLACE_LONG", "EARS", "EAR_TOP", "NOSE", "BELLY_BUTTON", "RIGHT_MIDDLE_FINGER",
        "LEFT_MIDDLE_FINGER", "RIGHT_RING_FINGER", "LEFT_RING_FINGER", "BELT", "BELT_EXTRA", "RIGHT_WRIST",
        "LEFT_WRIST", "EYES" }) do
    pcall(function() local v = ItemBodyLocation and ItemBodyLocation[n]; if v ~= nil then ACC_SLOTS[v] = true end end)
end

local function categoryOfRaw(item)
    local result = "Misc"
    pcall(function()
        if not item then return end
        -- War Thunder vehicle ammo -> its own home, before any other rule.
        if isVehicleAmmo(item) then result = "AmmoVehicle"; return end
        -- firearms first: a ranged hand weapon is a Gun no matter what label it carries
        if instanceof(item, "HandWeapon") then
            local ranged = false
            pcall(function() ranged = item:isRanged() end)
            if ranged then result = "Gun"; return end
            -- Real melee weapon? Two ways to qualify:
            --   1. it's a DESIGNED weapon (DisplayCategory Weapon/WeaponCrafted) -- machete,
            --      katana, hunting knife, spears, and most modded (Brita) weapons; or
            --   2. it actually hits hard (max damage > 1.0) -- catches bats (labelled Sports),
            --      crowbars, axes, and modded weapons with odd labels.
            -- Everything weaker (pen 0.1, fork 0.1, rolling pin 0.5, kitchen knife 0.7,
            -- screwdriver 0.7, hammer 1.0) is NOT treated as a weapon -- it falls through to
            -- its real category (household/tools/cooking) so junk never clogs the weapon locker.
            local d = nil
            pcall(function() d = item:getDisplayCategory() end)
            if d == "Weapon" or d == "WeaponCrafted" then result = "Weapon"; return end
            -- improvised weapon (pan/shovel/bat/axe/crowbar): store by FUNCTION, not the
            -- armoury -- a "<X>Weapon" label maps to its real home (ToolWeapon->Tools etc.).
            if d and IMPROV_WEAPON_BASE[d] then
                local home = IMPROV_WEAPON_BASE[d]
                -- A hard-hitting "recreational weapon" (metal bat is SportsWeapon, dmg 1.1)
                -- is a real weapon, not decor -> send it to the locker. Weak rec gear
                -- (tennis racket 0.5, dumbbell 1.0) stays in its recreational home, and
                -- functional tool-weapons (pan->Cooking, shovel->Gardening) are untouched.
                -- (29 Nov 2026, King: "i have this weapon melee place... and also what about fire axes... it should go
                -- right?") Every tool, garden, sports or bone weapon that hits harder than a hammer (max damage > 1.0)
                -- is a real melee weapon and goes to the weapon locker: fire axe 2.0, wood axe 3, hand axe 1.5,
                -- crowbar 1.15, large knife 1.1, sledgehammer 3, pickaxe 2.2, machete 3 (labelled Gardening!),
                -- shovel 1.9, metal bat 1.1, bone clubs (42.22.2 scripts). Weaker ones (hammer 1.0, wrench 1.0,
                -- trowel 0.4, rake 0.5) stay with their tools. Building stock (steel bars, pipes, branches),
                -- instruments, kitchen knives (0.7) and household junk keep their own homes.
                if WEAPON_IF_STRONG[d] then
                    local sdmg = 0
                    pcall(function() sdmg = item:getMaxDamage() end)
                    if sdmg > 1.0 then result = "Weapon"; return end
                end
                result = home; return
            end
            local dmg = 0
            pcall(function() dmg = item:getMaxDamage() end)
            if dmg > 1.0 then result = "Weapon"; return end
            -- not a real weapon: do NOT return -- fall through to normal mapping below
        end
        if instanceof(item, "Ammo") then result = "Ammo"; return end
        -- gun magazines / clips hold rounds -> their own category, Mags (they still go to the ammo boxes
        -- until a box is tagged Mags: magsFollowAmmo). They are NOT HandWeapons so they slip past the gun
        -- check above; getMaxAmmo > 0 = a magazine.
        local maxAmmo = 0
        pcall(function() maxAmmo = item:getMaxAmmo() end)
        if maxAmmo and maxAmmo > 0 then result = "Mags"; return end

        -- WEARABLES (armour + clothing). Brita's Armor Pack is 549 clothing pieces + 101
        -- wearable plate-carrier *containers*, and most carry NO DisplayCategory -- so they
        -- used to fall through to Misc/Bags and never get sorted. Catch any worn item:
        -- a Clothing instance, OR anything with a real body location (covers the armour
        -- vests that are Type=Container but worn). Worn bags/backpacks are excluded -- they
        -- aren't Clothing instances and report no body location, so they still sort to Bags.
        do
            local worn = instanceof(item, "Clothing")
            local bl = nil
            pcall(function() bl = item:getBodyLocation() end)
            if bl == "" or bl == "Bag" then bl = nil end   -- pre-42.22 strings; 42.22 returns an ItemBodyLocation or nil
            if not worn and bl then worn = true end
            if worn then
                local d = nil
                pcall(function() d = item:getDisplayCategory() end)
                -- ARMOUR: body armour / protective gear -> stored with combat kit
                if d == "ProtectiveGear" or d == "BulletproofVest" or patternBucket(d) == "Armor" then
                    result = "Armor"; return
                end
                local nm = ""; pcall(function() nm = (item:getName() or ""):lower() end)
                if nm:find("bulletproof",1,true) or nm:find("kevlar",1,true)
                   or nm:find("plate carrier",1,true) or nm:find(" vest",1,true) then
                    result = "Armor"; return
                end
                -- ACCESSORY: jewellery / watches / belts / glasses -> their own shelf
                if d == "Accessory" then result = "Accessory"; return end
                if bl and ACC_SLOTS[bl] then result = "Accessory"; return end
                result = "Clothing"; return
            end
        end

        local disp = nil
        pcall(function() disp = item:getDisplayCategory() end)
        local mapped = disp and CAT_MAP[disp] or nil

        -- food: split fresh from long-life so fresh routes to the fridge/freezer
        if mapped == "Food" or (not mapped and instanceof(item, "Food")) then
            local t = item:getType() or ""
            local hay = t:lower()
            pcall(function() hay = (t .. " " .. (item:getName() or "")):lower() end)
            -- ALCOHOL: the engine flag is authoritative -- trust it first.
            local alc = false
            pcall(function() alc = item:isAlcoholic() end)
            if alc then result = "Alcohol"; return end
            -- EatType is authoritative: a canned/canned-drink item is a Drink no matter what
            -- it's named -- this is what catches modded energy drinks that miss the keywords.
            local et = ""; pcall(function() et = (item:getEatType() or ""):lower() end)
            if DRINK_EATTYPES[et] then result = "Drinks"; return end
            -- Keyword matching is a backup, but it's substring-based so it needs a guard:
            -- "chocolate" contains "cola", "baking soda" contains "soda", "butterscotch"
            -- contains "scotch", "root beer" contains "beer". These are food, not drinks.
            local foodGuard = hay:find("choc",1,true) or hay:find("cocoa",1,true)
                or hay:find("baking",1,true) or hay:find("scotch",1,true)
                or hay:find("licoric",1,true) or hay:find("root beer",1,true)
                or hay:find("rootbeer",1,true) or hay:find("ginger beer",1,true)
                or hay:find("gingerbeer",1,true)
            if not foodGuard then
                if hayHas(hay, ALCOHOL_WORDS) then result = "Alcohol"; return end
                if DRINK_TYPES[t] or hayHas(hay, DRINK_WORDS) then result = "Drinks"; return end
            end
            -- remaining food: long-life (pantry) vs fresh (fridge)
            if DRY_FOOD[t] then result = "DryFood"; return end
            local off = 0
            pcall(function() off = item:getOffAgeMax() or 0 end)
            if off > 200000 then result = "DryFood"; return end
            -- fresh: raw protein / fish / ice cream -> FREEZER (long-term); else fridge.
            if isFreezerFood(item, hay) then result = "Frozen" else result = "Perishable" end
            return
        end

        -- RecipeResource (vanilla): recipe magazines / schematics / picture books are READING
        -- (-> Books); empty seed bags are gardening stock (-> Gardening). Same DisplayCategory,
        -- so split by item type. Without this the recipe mags all landed in the Materials crate.
        if disp == "RecipeResource" then
            local rt = ""; pcall(function() rt = (item:getType() or ""):lower() end)
            if rt:find("seed", 1, true) then result = "Gardening" else result = "Books" end
            return
        end

        if mapped then result = mapped; return end
        -- unmapped: try keyword patterns so new/modded labels self-classify (firearm->Gun,
        -- frockin->Clothing, protection->Armor, animal names->AnimalParts, etc.) instead of
        -- each mod spawning its own junk bucket.
        local pb = patternBucket(disp)
        if pb then result = pb; return end
        -- BEVERAGE RESCUE: modded energy drinks / sodas can be defined OUTSIDE the Food
        -- class (even vanilla Pop lives in normal.txt), so they skip the food branch above
        -- and would fall to Misc. Catch them by name keyword here, guarded against food
        -- false-positives (chocolate/baking soda/root beer/butterscotch).
        do
            local nm = ""
            pcall(function() nm = ((item:getName() or "") .. " " .. (item:getType() or "")):lower() end)
            local guard = nm:find("choc", 1, true) or nm:find("cocoa", 1, true)
                or nm:find("baking", 1, true) or nm:find("scotch", 1, true)
                or nm:find("root beer", 1, true) or nm:find("rootbeer", 1, true)
                or nm:find("ginger beer", 1, true) or nm:find("gingerbeer", 1, true)
            if not guard then
                if hayHas(nm, ALCOHOL_WORDS) then result = "Alcohol"; return end
                if hayHas(nm, DRINK_WORDS) then result = "Drinks"; return end
            end
        end
        -- still novel: keep the game's own label as a bucket (rare long-tail)
        if disp and disp ~= "" then result = disp; return end
        -- last resort: the item's broad type category
        local cat = item:getCategory() or "Misc"
        if cat == "Weapon" then result = "Weapon"
        elseif cat == "Ammo" then result = "Ammo"
        elseif cat == "Literature" then result = "Books"
        elseif cat == "Container" then result = "Bags"
        else result = "Misc" end
    end)
    if result == "Materials" then result = materialKind(item) or "Materials" end
    return result
end

-- Per-F9-run memo cache. The same item gets classified several times in one sort
-- (countByCat, home-cat build, eviction, magnets, apply, DIAG). categoryOfRaw makes
-- ~8 engine calls each, so on a Hydrocraft base (thousands of items x several passes)
-- that classifier dominates F9 time. Caching by item identity collapses it to ONE
-- classification per item per sort. smartSort resets this table at the start of each run.
local _catCache = {}
local function categoryOf(item)
    if item == nil then return "Misc" end
    local c = _catCache[item]
    if c ~= nil then return c end
    c = categoryOfRaw(item)
    _catCache[item] = c
    return c
end

-- Items we must NEVER auto-move: anything you've favourited (the star) or equipped.
-- A favourite getting yanked into a bin is unacceptable, so this guards every move loop.
local function isProtected(it)
    local p = false
    pcall(function() p = it:isFavorite() end)
    if p then return true end
    pcall(function() p = it:isEquipped() end)
    if p then return true end
    -- holstered / on the hotbar (pistol in a holster, knife on the belt) is part of your
    -- active loadout, even though it isn't "equipped" in-hand -- never auto-sort it.
    -- getAttachedSlot() is an INT index; -1 = not attached (matches vanilla ISHotbar:
    -- it checks == -1 / ~= -1 and sets -1 on detach). The old "~= ''" string compare was
    -- ALWAYS true for the int -1, so every inventory item read as protected and nothing
    -- ever sorted off the player. Compare to -1, and also accept the string slot-type as
    -- a belt-and-suspenders signal.
    pcall(function() local s = it:getAttachedSlot(); p = (type(s) == "number" and s ~= -1) end)
    if not p then pcall(function() local t = it:getAttachedSlotType(); p = (t ~= nil and t ~= "") end) end
    if p == true then return true end
    -- keys and key rings stay where they are: a car key filed into Misc strands the truck
    -- (vanilla tests: instanceof(item, "Key"), ItemType.KEY_RING / ItemTag.KEY_RING, ISInventoryPane)
    if instanceof(it, "Key") then return true end
    pcall(function()
        p = (ItemType ~= nil and ItemType.KEY_RING ~= nil and it:isItemType(ItemType.KEY_RING))
            or (ItemTag ~= nil and ItemTag.KEY_RING ~= nil and it:hasTag(ItemTag.KEY_RING)) or false
    end)
    return p == true
end

-- ---- container helpers ----
local function containerType(cont)
    local ctype = ""
    pcall(function() ctype = cont:getType() or "" end)
    return ctype
end

-- Corrupted items (e.g. food that lived through the stub incident) can carry NaN
-- weight. NaN poisons every comparison silently AND hard-crashes Kahlua's
-- string.format("%.1f"). Every weight read funnels through this: NaN/inf -> fallback.
local function safeNum(x, fb)
    if type(x) ~= "number" or x ~= x or x == math.huge or x == -math.huge then return fb end
    if x > 1e9 or x < -1e9 then return fb end
    if x > -1e-6 and x < 1e-6 then return 0 end   -- denormal weights ALSO crash Kahlua's %f
    return x
end

-- EFFECTIVE capacity -- what the game actually enforces and the UI displays.
-- getCapacity() is only the BASE value; traits modify it (Organized = +30%,
-- so a "50" crate really holds 65). Using base capacity made the sorter refuse
-- to fill shelves past ~77%, and made the over-cap shed pass actively DRAIN
-- legitimately full containers back down to base. Vanilla's own transfer action
-- uses getEffectiveCapacity(player) (ISInventoryTransferAction.lua:548).
local function capOf(c, player)
    local mx = nil
    local ok = pcall(function() mx = c:getEffectiveCapacity(player) end)
    if (not ok) or (not mx) or mx <= 0 then
        pcall(function() mx = c:getCapacity() end)
    end
    return safeNum(mx or 0, 0)
end
local function isFreezer(ct)
    ct = (ct or ""):lower()
    return ct == "freezer" or ct == "icecream" or ct:find("freezer", 1, true) ~= nil
end
local function isFridge(ct)
    ct = (ct or ""):lower()
    return ct == "fridge" or ct:find("fridge", 1, true) ~= nil
end

-- Composter: vanilla container type is "composter" (see ContainerButtonIcons.composter
-- in vanilla source). Auto-recognized as the Compost home -- no manual tag needed.
-- Rotten food routes IN via PASS A; nothing is ever evicted/magneted/consolidated OUT.
local function isComposter(ct)
    ct = (ct or ""):lower()
    return ct:find("compost", 1, true) ~= nil
end

-- Distinctive furniture that auto-claims a category. Kept deliberately small --
-- generic crates/shelves/lockers are NOT here, because you have many of them and
-- they have no single meaning. You tag those.
local TYPE_AFFINITY = {
    wardrobe="Clothing", clothingrack="Clothing", dresser="Clothing",
    medicine="Medical",
}
local function affinityOf(ct)
    ct = (ct or ""):lower()
    if ct == "" then return nil end
    if TYPE_AFFINITY[ct] then return TYPE_AFFINITY[ct] end
    for key, cat in pairs(TYPE_AFFINITY) do
        if ct:find(key, 1, true) then return cat end
    end
    return nil
end

-- SMART-BY-DEFAULT via ROOM: PZ container TYPES are mostly generic (crate/shelf/
-- locker), but the ROOM a container sits in encodes purpose. So an untagged box in
-- a kitchen attracts food, a bedroom box attracts clothes, etc. This is a soft
-- filing preference (loose items flow here) -- it does NOT evict, so it never rips
-- out things you deliberately stored. Tag a container for strict food-only eviction.
local ROOM_CATS = {
    kitchen  = { Perishable = true, DryFood = true, Cooking = true },
    pantry   = { DryFood = true, Perishable = true, Cooking = true },
    bedroom  = { Clothing = true },
    closet   = { Clothing = true },
    wardrobe = { Clothing = true },
    bathroom = { Medical = true, Household = true },
    garage   = { Tools = true, VehicleParts = true, Building = true },
    shed     = { Tools = true, Gardening = true, Building = true },
    toolshed = { Tools = true, Building = true },
    medical  = { Medical = true },
    clinic   = { Medical = true },
    pharmacy = { Medical = true },
    office   = { Books = true, Household = true },
    library  = { Books = true, SkillBooks = true },
}
local function roomCatsOf(cont)
    local name = nil
    pcall(function()
        local sq
        local pa = cont:getParent(); if pa then sq = pa:getSquare() end
        if not sq and cont.getSquare then sq = cont:getSquare() end
        local room = sq and sq:getRoom()
        if room and room.getName then name = room:getName() end
    end)
    if not name or name == "" then return nil end
    name = name:lower()
    if ROOM_CATS[name] then return ROOM_CATS[name] end
    for key, cats in pairs(ROOM_CATS) do
        if name:find(key, 1, true) then return cats end
    end
    return nil
end

-- ---- tags (persisted on the furniture object's ModData, survives save/load) ----
local VALID = {
    Perishable=true, Frozen=true, DryFood=true, Water=true, Drinks=true, Alcohol=true, Cooking=true, Compost=true,
    Gun=true, Weapon=true, Ammo=true, Mags=true, AmmoVehicle=true, GunParts=true, Explosives=true, Armor=true,
    Medical=true, Tools=true, VehicleParts=true, Materials=true, Chemicals=true, Electronics=true,
    Building=true, Textiles=true, Smithing=true,
    Light=true, Gardening=true, Fishing=true, Trapping=true, Camping=true, Animals=true, AnimalParts=true,
    Books=true, SkillBooks=true, Entertainment=true,
    Clothing=true, Accessory=true, Bags=true, Furniture=true, Household=true, Misc=true,
}

-- Tags live in ONE persisted global table keyed by the container's WORLD POSITION
-- (+ its type), NOT on the furniture object's ModData. This is the RV/vehicle fix:
-- the object you right-click and the object the F9 scan finds can be different Lua
-- instances that do NOT share ModData, so a lock set via the menu was invisible to the
-- sorter ("nothing to move"). A position key resolves identically from both paths.
local function tagTable()
    local t = nil
    pcall(function() t = ModData.getOrCreate("EmpireStorageTags") end)
    return t or {}
end
local function containerKey(c)
    if not c then return nil end
    local sq = nil
    pcall(function() local pa = c:getParent(); if pa then sq = pa:getSquare() end end)
    if not sq then pcall(function() sq = c:getSourceGrid() end) end
    if not sq then return nil end
    local x, y, z = 0, 0, 0
    pcall(function() x = sq:getX(); y = sq:getY(); z = sq:getZ() end)
    local ct = ""; pcall(function() ct = c:getType() or "" end)
    return x .. "|" .. y .. "|" .. z .. "|" .. ct
end
-- ---- ONE SHELF, ONE TAG (King, 30 Nov 2026: "when i define the storage of a crate right now i think it also defines
-- crates on top which is good... but when i define a shelve it have halves... beacuse shelve is two blocks.. make it just
-- the shelve is good") ----
-- Crates stacked on one tile already share a tag: same tile and type = same key. A shelf two tiles wide is ONE piece of
-- furniture made of two objects (a sprite grid), each with its own container on its own tile, so a tag landed on one
-- half. gridMates(c) finds the containers of the same type in the other parts of the same piece, with the engine's
-- own sprite-grid lookup (IsoObject.getSpriteGridObjectsExcludingSelf, 42.22.2 jar). Tags and PRIMARY marks are
-- written to every part, and a part with no tag of its own reads the tag of a part that has one (shelves tagged
-- before this, one half only).
local function gridMates(c)
    local out = {}
    local h = nil
    pcall(function() h = c:getParent() end)
    if not h then return out end
    local has = false
    pcall(function() has = h:hasSpriteGrid() == true end)
    if not has then return out end
    local list = nil
    pcall(function() list = h:getSpriteGridObjectsExcludingSelf(ArrayList.new()) end)
    if not list then return out end
    local ct = containerType(c)
    pcall(function()
        for i = 0, list:size() - 1 do
            local o = list:get(i)
            local nc = 0
            pcall(function() nc = o:getContainerCount() or 0 end)
            for ci = 0, nc - 1 do
                local cc = nil
                pcall(function() cc = o:getContainerByIndex(ci) end)
                if cc and cc ~= c and containerType(cc) == ct then out[#out + 1] = cc end
            end
        end
    end)
    return out
end

local function readTagSet(c)
    local key = containerKey(c)
    if not key then return nil end
    local raw = tagTable()[key]
    if not raw or raw == "" then
        -- the other half of the same shelf may carry it (tagged before one tag covered the whole piece)
        raw = nil
        for _, m in ipairs(gridMates(c)) do
            local mk = containerKey(m)
            local r = mk and tagTable()[mk] or nil
            if r and r ~= "" then raw = r; break end
        end
    end
    if not raw or raw == "" then return nil end
    local set, any = {}, false
    for part in tostring(raw):gmatch("[^,]+") do
        part = part:gsub("%s+", "")
        if VALID[part] then set[part] = true; any = true end
    end
    if not any then return nil end
    return set
end
-- ---- TAGS FOLLOW A MOVED BOX (King, 28 Nov 2026) ----
-- The tag table is keyed by WORLD POSITION, so picking a locker up and putting it down elsewhere used to leave
-- its tag behind. Vanilla copies obj:getModData().movableData onto the item when a piece is picked up and back onto
-- the object when it is placed, so every tag and PRIMARY mark is ALSO written there, stamped with the position it
-- was set at. syncMoved() (run once per container per scan, and when you right-click it) compares that stamp with
-- where the box stands now: different = it was moved, so the tag is carried to the new position and the old
-- entry is dropped. The position table stays the source of truth otherwise (the RV/vehicle fix above).
local function mirrorEntry(c, create)
    local h = nil
    pcall(function() h = c:getParent() end)
    if not h then return nil end
    if instanceof(h, "BaseVehicle") or instanceof(h, "VehiclePart") then return nil end
    local md = nil
    pcall(function() md = h:getModData() end)
    if not md then return nil end
    local mv = md.movableData
    if not mv then
        if not create then return nil end
        mv = {}; md.movableData = mv
    end
    local es = mv.empireStore
    if not es then
        if not create then return nil end
        es = {}; mv.empireStore = es
    end
    local ct = ""
    pcall(function() ct = c:getType() or "" end)
    local e = es[ct]
    if not e and create then e = {}; es[ct] = e end
    return e, es, ct
end
local function mirrorSave(c, field, val)
    local key = containerKey(c)
    if not key then return end
    local e, es, ct = mirrorEntry(c, val ~= nil)
    if not e then return end
    e[field] = val
    e.key = key
    if e.tag == nil and e.primary == nil then es[ct] = nil end
end
-- What a box takes when sorting: its tags, where "Materials" (any material: every box tagged before the 30 Nov split)
-- also takes the three kinds it was split into. The added kinds are listed in set.__wide so a box tagged for one kind
-- is offered first. The menu and the Storage overview read the plain tags (readTagSet), so toggling stays exact.
local function expandTag(set)
    if not set or not set.Materials then return set end
    local out, wide = {}, {}
    for k, v in pairs(set) do out[k] = v end
    for _, k in ipairs(MAT_KINDS) do if not out[k] then out[k] = true; wide[k] = true end end
    return out, wide
end

local function writeTagOne(c, str)
    local key = containerKey(c)
    if not key then return end
    local t = tagTable()
    if str == nil or str == "" then t[key] = nil else t[key] = str end
    pcall(mirrorSave, c, "tag", (str ~= nil and str ~= "") and str or nil)
end
-- the whole piece of furniture: every part of a two-tile shelf gets the same tag (see ONE SHELF, ONE TAG)
local function writeTag(c, str)
    writeTagOne(c, str)
    for _, m in ipairs(gridMates(c)) do writeTagOne(m, str) end
end

-- ---- PRIMARY homes ("fill this one first") ----
-- Same position-key store as tags, separate table. A PRIMARY container is filled
-- before any other home of the same category; non-primary homes (basement deep
-- storage) only take the overflow. This is the armoury-vs-basement mechanism.
local function primaryTable()
    local t = nil
    pcall(function() t = ModData.getOrCreate("EmpireStoragePrimary") end)
    return t or {}
end
local function isPrimaryCont(c)
    local key = containerKey(c)
    if not key then return false end
    if primaryTable()[key] == true then return true end
    -- the other half of the same shelf may carry the mark (see ONE SHELF, ONE TAG)
    if tagTable()[key] == nil then
        for _, m in ipairs(gridMates(c)) do
            local mk = containerKey(m)
            if mk and primaryTable()[mk] == true then return true end
        end
    end
    return false
end
local function writePrimaryOne(c, on)
    local key = containerKey(c)
    if not key then return end
    local t = primaryTable()
    if on then t[key] = true else t[key] = nil end
    pcall(mirrorSave, c, "primary", on and true or nil)
end
local function writePrimary(c, on)
    writePrimaryOne(c, on)
    for _, m in ipairs(gridMates(c)) do writePrimaryOne(m, on) end
end

-- Reconcile one container's table entries with the stamp on the box (see "TAGS FOLLOW A MOVED BOX").
-- Returns true when it changed anything. Never throws.
local function syncMoved(c)
    local changed = false
    pcall(function()
        local key = containerKey(c)
        if not key then return end
        local e = mirrorEntry(c, false)
        local t, pt = tagTable(), primaryTable()
        if not e then
            -- a box tagged before this existed: give it a stamp so it can travel from now on
            if t[key] ~= nil then mirrorSave(c, "tag", t[key]); changed = true end
            if pt[key] == true then mirrorSave(c, "primary", true); changed = true end
            return
        end
        if e.key ~= nil and e.key ~= key then
            -- moved since the tag was written: carry it to where the box stands now, drop the old entry
            if t[e.key] == e.tag then t[e.key] = nil end
            if e.primary and pt[e.key] == true then pt[e.key] = nil end
            t[key] = e.tag
            pt[key] = e.primary and true or nil
            e.key = key
            changed = true
        else
            -- same place: refill a table entry that went missing from the box's own copy
            if e.tag and t[key] == nil then t[key] = e.tag; changed = true end
            if e.primary and pt[key] == nil then pt[key] = true; changed = true end
        end
    end)
    return changed
end
-- stable partition: primary containers first, original order kept within each half.
local function primaryFirst(list)
    if not list or #list < 2 then return list end
    local pri, rest = {}, {}
    for _, c in ipairs(list) do
        if isPrimaryCont(c) then pri[#pri+1] = c else rest[#rest+1] = c end
    end
    if #pri == 0 then return list end
    for _, c in ipairs(rest) do pri[#pri+1] = c end
    return pri
end

-- ---- storage-scan cache: containers don't move, so re-sweeping the whole base on
-- every F9 was the lag. Scan once, reuse for a short TTL, then auto-rescan. ----
local _ss_cache, _ss_cacheKey, _ss_cacheAt = nil, nil, 0
local lastNoHome = {}    -- cat -> items that had no home at the end of the last sort (see "NO-HOME" in smartSort)
local lastNoHomeVehicle = nil   -- the truck that sort unloaded, if it was a truck unload (the fix re-runs the same unload)
local SS_CACHE_TTL_MS = 20000   -- reuse the scanned container list for up to 20s
-- runaway guard: never sweep a box wider than this. Was 64, which silently cut a base painted over two buildings
-- (King's, 29 Nov 2026: 67 tiles across) down to the 64 around you, so the far building's boxes were never sorted.
-- 96 covers that with room for one more building; a sweep that still gets clamped now says so in the console.
local SS_MAX_SPAN     = 96
local SS_HALF_SPAN    = 48

-- The base footprint as collectStorages bounds: the painted EmpireZone base, else the registered base rectangle,
-- reaching down into basements. nil when no base is set. Used by the truck unload (you stand outside by the truck)
-- and by the Storage overview when it is opened outside the base.
local function baseBounds()
    if not EmpireBases then return nil end
    local b = EmpireBases.getEmpireZoneBase and EmpireBases.getEmpireZoneBase() or nil
    if not b and EmpireBases.list then
        local lst = EmpireBases.list()
        if lst and lst[1] and lst[1].x1 then
            local r = lst[1]; b = { x1 = r.x1, x2 = r.x2, y1 = r.y1, y2 = r.y2, zmin = r.z, zmax = r.z }
        end
    end
    if not b then return nil end
    local down = EmpireBases.BASEMENT_REACH or 6
    local up   = EmpireBases.FLOOR_SPREAD or 2
    return { b.x1, b.x2, b.y1, b.y2, (b.zmin or b.z or 0) - down, (b.zmax or b.z or 0) + up }
end

-- a placed container (an item put on the floor, t = its lowercased type) -> which category it homes, or nil.
-- Unrecognized types stay excluded: a random placed box should never silently start receiving loot.
local function placedCatOf(t)
    if t:find("granade", 1, true) or t:find("grenade", 1, true) or t:find("explos", 1, true) then return "Explosives" end
    if t:find("ammo", 1, true) then return "Ammo" end
    return affinityOf(t)
end

-- ---- gather every storage within radius, on every floor ----
-- Returns list of { c=container, obj=ownerObject, ctype=string, tag=set|nil }.
local function collectStorages(player, boundsOverride)
    local out, seen = {}, {}
    local sq = player:getCurrentSquare()
    if not sq then return out end
    local cell = getCell()
    -- SCAN AREA: the WHOLE defined base when you're standing in one (shared base
    -- pool); otherwise a radius box around you (the old behaviour). Base sweep
    -- still runs on the floor you're on -- stand on each level and F9 for multi-floor.
    local bx1, bx2, by1, by2, bz1, bz2
    local _clampCx, _clampCy
    local _scanBase = nil   -- the base the sweep covers (nil: a radius box around you)
    if boundsOverride then
        -- VEHICLE UNLOAD: sweep the BASE footprint, not a box around the player. When you
        -- unload the semi you stand OUTSIDE the base next to it, so a player-centred box
        -- would scan the street and find no base storage. Clamp (if ever needed) around the
        -- base centre, not the player.
        bx1, bx2, by1, by2, bz1, bz2 = boundsOverride[1], boundsOverride[2], boundsOverride[3], boundsOverride[4], boundsOverride[5], boundsOverride[6]
        _clampCx, _clampCy = math.floor((bx1 + bx2) / 2), math.floor((by1 + by2) / 2)
    else
        if EmpireBases and EmpireBases.scanBounds then
            bx1, bx2, by1, by2, bz1, bz2, _scanBase = EmpireBases.scanBounds(player, RADIUS)
        end
        if not bx1 then
            local px, py = sq:getX(), sq:getY()
            bx1, bx2, by1, by2, bz1, bz2 = px - RADIUS, px + RADIUS, py - RADIUS, py + RADIUS, sq:getZ(), sq:getZ()
        end
        _clampCx, _clampCy = sq:getX(), sq:getY()
    end
    -- runaway guard: clamp an over-large sweep to a box around the clamp centre
    if (bx2 - bx1) > SS_MAX_SPAN or (by2 - by1) > SS_MAX_SPAN then
        print(string.format("[EmpireSort] base is %d x %d tiles, wider than the %d-tile sweep: sorting the %d around (%d,%d) only",
            bx2 - bx1 + 1, by2 - by1 + 1, SS_MAX_SPAN, SS_MAX_SPAN, _clampCx, _clampCy))
    end
    if (bx2 - bx1) > SS_MAX_SPAN then bx1, bx2 = _clampCx - SS_HALF_SPAN, _clampCx + SS_HALF_SPAN end
    if (by2 - by1) > SS_MAX_SPAN then by1, by2 = _clampCy - SS_HALF_SPAN, _clampCy + SS_HALF_SPAN end
    -- cache: same scan box within TTL -> reuse the list, skip the whole sweep
    local _sskey = bx1 .. "," .. bx2 .. "," .. by1 .. "," .. by2 .. "," .. bz1 .. "," .. bz2
    if _ss_cache and _ss_cacheKey == _sskey and (getTimestampMs() - _ss_cacheAt) < SS_CACHE_TTL_MS then
        return _ss_cache
    end
    for z = bz1, bz2 do
        for x = bx1, bx2 do
            for y = by1, by2 do
                local s = cell:getGridSquare(x, y, z)
                if s then
                    local objs = s:getObjects()
                    for i = 0, objs:size() - 1 do
                        local obj = objs:get(i)
                        -- One object can carry MORE THAN ONE container -- e.g. an
                        -- industrial fridge is a single object with a fridge compartment
                        -- AND a freezer compartment. getContainer() returns only the first,
                        -- so the other half was invisible to the sort. Enumerate them all
                        -- via getContainerByIndex (the API the vanilla inventory UI uses),
                        -- falling back to getContainer() for single-container objects.
                        local conts = {}
                        local ncont = 0
                        pcall(function() ncont = obj:getContainerCount() or 0 end)
                        if ncont and ncont > 0 then
                            for ci = 0, ncont - 1 do
                                local cc = nil
                                pcall(function() cc = obj:getContainerByIndex(ci) end)
                                if cc then conts[#conts+1] = cc end
                            end
                        else
                            local cc = nil
                            pcall(function() cc = obj:getContainer() end)
                            if cc then conts[#conts+1] = cc end
                        end
                        for _, c in ipairs(conts) do
                            if c and not seen[c] then
                                seen[c] = true
                                -- HARD SKIP functional containers (ISA solar power box, etc.):
                                -- never scanned, never evicted, never magneted out of -- so F9
                                -- can never yank a working battery out of the power box.
                                if not (EmpireSortConfig and EmpireSortConfig.isExcludedContainer
                                        and EmpireSortConfig.isExcludedContainer(c)) then
                                    local holder = obj
                                    pcall(function() local pa = c:getParent(); if pa then holder = pa end end)
                                    syncMoved(c)    -- a box that was picked up and put down elsewhere brings its tag along
                                    local tag, wide = expandTag(readTagSet(c))
                                    out[#out+1] = {
                                        c = c, obj = holder, ctype = containerType(c),
                                        tag = tag, tagWide = wide,
                                    }
                                end
                            end
                        end
                    end
                    -- PLACED AMMO CANS: an ammo can SET DOWN on a bench is a world-
                    -- inventory item, not a furniture object -- invisible to the
                    -- getObjects() scan above. Any placed InventoryContainer whose type
                    -- contains "ammo" joins the store list as a dedicated Ammo home.
                    -- Deliberately narrow (ammo only) so no random placed box or
                    -- display bag starts receiving loot. Keep-bags/never-move skipped.
                    local wos = nil
                    pcall(function() wos = s:getWorldObjects() end)
                    if wos then
                        for wi = 0, wos:size() - 1 do
                            local wo = wos:get(wi)
                            local it = nil
                            pcall(function() it = wo:getItem() end)
                            if it and instanceof(it, "InventoryContainer") then
                                local t = ""
                                pcall(function() t = (it:getType() or ""):lower() end)
                                -- recognized placed container -> which category it homes (placedCatOf)
                                local pcat = placedCatOf(t)
                                if pcat then
                                    local keep, nm = false, false
                                    pcall(function() local md = it:getModData(); keep = md and md.empireKeepBag == true end)
                                    pcall(function() nm = EmpireSortConfig and EmpireSortConfig.isNeverMove and EmpireSortConfig.isNeverMove(it) end)
                                    local ic = nil
                                    pcall(function() ic = it:getInventory() end)
                                    local capMx = 0
                                    if ic then pcall(function() capMx = ic:getCapacity() end) end
                                    if ic and not seen[ic] and not keep and not nm and capMx > 0 then
                                        seen[ic] = true
                                        out[#out+1] = {
                                            c = ic, obj = nil, ctype = "placed:" .. t,
                                            tag = nil, placedAmmo = true, placedCat = pcat,
                                            sq = s, wobj = wo,     -- where it stands (the Storage overview)
                                        }
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    -- COMPOST BINS IN THE YARD (30 Nov 2026, King: rotten food only reached the compost bin when he stood next to
    -- it). The sweep above covers the base's own rectangle; a compost bin usually stands outside by the fields.
    -- When you sort from inside the base, the ground floor of the base's yard (Empire Zones "Base yard") is
    -- swept too, for compost bins only: a real composter or a box tagged Compost. No other yard box joins.
    if not boundsOverride and EmpireZones and EmpireZones.yardArea then
        local area = nil
        if _scanBase then pcall(function() area = EmpireZones.yardArea() end) end
        if area and area.rows then
            for y, r in pairs(area.rows) do
                for j = 1, #r, 2 do
                    for x = r[j], r[j + 1] do
                        local inRect = x >= bx1 and x <= bx2 and y >= by1 and y <= by2 and bz1 <= 0 and bz2 >= 0
                        local s = (not inRect) and cell:getGridSquare(x, y, 0) or nil
                        if s then
                            local objs = s:getObjects()
                            for i = 0, objs:size() - 1 do
                                local obj = objs:get(i)
                                local c = nil
                                pcall(function() c = obj:getContainer() end)
                                if c and not seen[c] then
                                    local ct = containerType(c)
                                    local tag, wide = expandTag(readTagSet(c))
                                    if isComposter(ct) or (tag and tag.Compost) then
                                        seen[c] = true
                                        out[#out+1] = { c = c, obj = obj, ctype = ct, tag = tag, tagWide = wide, yardCompost = true }
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    _ss_cache, _ss_cacheKey, _ss_cacheAt = out, _sskey, getTimestampMs()
    return out
end

-- rotten food test (used to PURGE rot to the floor and to SKIP rot during floor pickup)
local function isRottenItem(it)
    -- isRotten() exists ONLY on Food items. Calling it on a tool/weapon/material is a
    -- nil-method call -- pcall catches it for control flow, but PZ's VM still logs the
    -- exception, flooding the console with one trace per non-food item. Guard with an
    -- instanceof Food check first (same pattern AutoFeed uses) so it's never called blind.
    local food = false
    pcall(function() food = instanceof(it, "Food") end)
    if not food then return false end
    local r = false
    pcall(function() r = it:isRotten() end)
    return r
end

-- Tell "loot I dumped to sort" apart from "stuff I PLACED on purpose". Floor pickup must
-- NEVER grab the second kind: your ammo furnace, generators, decorations, placed furniture.
-- Guard 1: Moveable item-form (all furniture/decor you set down). Guard 2: a denylist of
-- functional deployables by type. Favourite anything else you want permanently left alone.
local PLACED_KEEP_KEYS = {
    "furnace","smelt","foundr","forge","anvil","kiln","crucible","bellows","grindstone",
    "generator","campfire","compost","rainco","still","brew","loom","spinningwheel",
    "beehive","trough","workbench","smithy","cauldron",
}
-- Functional crafting STATIONS that are item-form containers, NOT Moveables, and whose
-- type name carries none of the keywords above -- so the keyword/Moveable guards miss them
-- and F9 "packs them up" off the floor. The Lee Load-Master / Lyman reloading presses are
-- exactly this: Type=Container, DisplayCategory=ReloadingTool. Keep by DisplayCategory so
-- ANY reloading bench from ANY mod is left where you placed it, with exact types as backup.
local PLACED_KEEP_CATS  = { ReloadingTool = true }
local PLACED_KEEP_TYPES = { lee_loadmaster = true, lyman_tmag = true }
local function isPlacedKeepItem(it)
    if not it then return false end
    local mv = false
    pcall(function() mv = instanceof(it, "Moveable") end)
    if mv then return true end
    local disp = nil
    pcall(function() disp = it:getDisplayCategory() end)
    if disp and PLACED_KEEP_CATS[disp] then return true end
    local t = ""
    pcall(function() t = (it:getType() or ""):lower() end)
    if t ~= "" then
        if PLACED_KEEP_TYPES[t] then return true end
        for _, k in ipairs(PLACED_KEEP_KEYS) do
            if t:find(k, 1, true) then return true end
        end
    end
    return false
end

-- ---- items you PLACED by hand stay where you put them (29 Nov 2026) ----
-- King: "a lot of specially i placed items when i press 3 also gets sorted... i dont want that".
-- Vanilla 42.22.2 marks every item put down with the Place cursor (right-click > Place item, ISPlace3DItemCursor ->
-- ISDropWorldItemAction:complete) with IsoWorldInventoryObject:setIgnoreRemoveSandbox(true), so the sandbox's
-- ground-item cleanup never takes it; the flag is written to the save (IsoWorldInventoryObject.save/load). A plain
-- drop (drag to the floor, right-click > Drop) goes through the inventory transfer and has no flag, so "dump it on
-- the floor and press 3" still files it. The only other vanilla setters: dropping out of a car door
-- (ISDropVehicleItemAction) and world-story spawns (ItemSpawner.spawnItem); both are left alone too.
local LEAVE_PLACED = true
local function placedByHand(wo)
    local placed = false
    pcall(function() placed = wo:isIgnoreRemoveSandbox() == true end)
    return placed
end
EmpireSortAll = EmpireSortAll or {}
EmpireSortAll._placedByHand = placedByHand

-- ---- gather loose items lying on the FLOOR within radius, every floor ----
-- You dump loot on the ground for "sort later", so the sort has to see it. Returns
-- { wo=IsoWorldInventoryObject, item=InventoryItem, sq=square } for each ground item.
local function collectFloorItems(player)
    local out = {}
    local sq = player:getCurrentSquare()
    if not sq then return out end
    local cell = getCell()
    if not cell then return out end
    -- SCAN AREA: floor loot is dumped near you, so scan only a radius box around the
    -- player (not the whole base). This keeps F9 cheap -- the big sweep was the lag.
    local bx1, bx2, by1, by2, bz1, bz2
    do
        local px, py = sq:getX(), sq:getY()
        bx1, bx2, by1, by2, bz1, bz2 = px - RADIUS, px + RADIUS, py - RADIUS, py + RADIUS, sq:getZ(), sq:getZ()
    end
    for z = bz1, bz2 do
        for x = bx1, bx2 do
            for y = by1, by2 do
                local s = cell:getGridSquare(x, y, z)
                if s then
                    local wos = nil
                    pcall(function() wos = s:getWorldObjects() end)
                    if wos then
                        for i = 0, wos:size() - 1 do
                            local wo = wos:get(i)
                            local it = nil
                            pcall(function() it = wo:getItem() end)
                            if it and not isPlacedKeepItem(it) and not (LEAVE_PLACED and placedByHand(wo)) then
                                out[#out+1] = { wo = wo, item = it, sq = s }
                            end
                        end
                    end
                end
            end
        end
    end
    return out
end

-- count items per category currently in a container
local function countByCat(cont)
    local counts = {}
    local items = cont:getItems()
    for i = 0, items:size() - 1 do
        local k = categoryOf(items:get(i))
        counts[k] = (counts[k] or 0) + 1
    end
    return counts
end

-- Carried-only runs (the automation beat, D1) reuse per-container category counts for a short while.
-- The counts only seed "which general box already holds what" filing hints, so a value a few seconds
-- old merely nudges which shelf takes the next deposit. Full sorts (F9) always count fresh.
-- The whole table is dropped once it is older than CBC_TTL_MS, and a container a sort touched is dropped
-- at the end of that sort.
local CBC_TTL_MS = 30000
local _cbc, _cbcAt = {}, 0
local function countByCatCached(cont)
    local now = getTimestampMs()
    if (now - _cbcAt) > CBC_TTL_MS then _cbc = {}; _cbcAt = now end
    local c = _cbc[cont]
    if not c then c = countByCat(cont); _cbc[cont] = c end
    return c
end

-- storage ItemContainers of a SPECIFIC vehicle (trunk/bed/seats/glovebox). Parts without
-- storage are skipped. Verified vs vanilla: getPartCount/getPartByIndex, VehiclePart:getItemContainer.
local function vehicleStorageContainers(veh)
    local conts = {}
    if not veh then return conts end
    pcall(function()
        local n = veh:getPartCount() or 0
        for i = 0, n - 1 do
            local part = veh:getPartByIndex(i)
            local c = nil
            if part then pcall(function() c = part:getItemContainer() end) end
            if c then conts[#conts + 1] = c end
        end
    end)
    return conts
end

-- The game's Lua (Kahlua) has no next(): calling it throws "tried to call nil" (29 Nov 2026: every sort and every
-- tag toggle errored). Test emptiness with pairs instead; tests/chores/runner.js removes next to match the game.
local function isEmpty(t) for _ in pairs(t) do return false end return true end

-- Gun magazines have their own tag, Mags (29 Nov 2026, King: "for storage we need a mag part too"). Until some
-- box is tagged Mags, every box that takes Ammo (a tagged box or an auto ammo can) takes mags too, so nothing
-- leaves the ammo boxes the day the tag appeared. Runs on every pass, after the home rules are set.
local function magsFollowAmmo(stores)
    local magsBox = false
    for _, st in ipairs(stores) do if st.tag and st.tag.Mags then magsBox = true; break end end
    for _, st in ipairs(stores) do
        local hc = st.homeCats
        st.magsViaAmmo = (not magsBox) and st.designated == true and hc ~= nil and hc.Ammo == true and not hc.Mags
        if st.magsViaAmmo then
            local copy = {}
            for k, v in pairs(hc) do copy[k] = v end
            copy.Mags = true
            st.homeCats = copy
        end
    end
end
-- a tagged box takes `cat`: its own tags, plus Mags while mags follow ammo
local function tagTakes(st, cat)
    return st.tag ~= nil and (st.tag[cat] == true or (cat == "Mags" and st.magsViaAmmo == true))
end
-- NARROW TAGS FIRST (King, 1 Dec 2026: "more specific niched defined storage should be prioritized over more
-- general... so if we have ammo defined all ammo should first go into that ammo storatge thent he weapon general
-- storage"). How wide a tagged box is: the number of kinds its own tag takes. An Ammo box (1) goes before an Ammo &
-- gun mags box (2), which goes before All weapons (8). A kind taken only as "Any material" (st.tagWide) is the widest
-- of all. Lower = fill first. nil when the box is not tagged for `cat`.
local TAG_RANK_WIDE = 10000
local function tagRank(st, cat)
    if not (st and tagTakes(st, cat)) then return nil end
    if st.tagWide and st.tagWide[cat] then return TAG_RANK_WIDE end
    local n = 0
    for k, v in pairs(st.tag) do if v == true and not (st.tagWide and st.tagWide[k]) then n = n + 1 end end
    return math.max(n, 1)
end

local function smartSort(player, opts)
    if not player then player = getSpecificPlayer(0) end
    if not player then return end
    opts = opts or {}

    _catCache = {}   -- fresh category cache for this sort run (perf: classify each item once)
    -- AUTOMATION OPTIONS (EmpireQoL chores; none of them is set by the keys or menus, so F9 is unchanged):
    --   carriedOnly : a DEPOSIT only. File what is carried (or opts.sources) into homes; skip eviction, over-cap
    --                 shed, magnet, rot purge (PASS A), floor pickup (PASS B), placed-can restock and the
    --                 consolidate pass. This is what the 10-minute beat needs and none of the base-wide work.
    --   sources     : list of containers whose items are filed as if carried (a production node's output).
    --   noCarried   : do not touch the survivor's own inventory (use with sources).
    --   itemFilter  : function(item) -> true for the items that may move (sources/carried alike).
    --   quiet       : no "already in order" / "no storage" chatter (implied by carriedOnly).
    local carriedOnly = opts.carriedOnly == true
    local quiet = opts.quiet == true or carriedOnly
    local srcConts = {}   -- containers handed in via opts.sources (a delivery, not the survivor's pack)
    local countOf = carriedOnly and countByCatCached or countByCat
    -- VEHICLE UNLOAD sweeps the BASE footprint (you stand outside by the truck, not in base).
    -- Use the painted EmpireZone base if there is one, ELSE fall back to the registered base
    -- rectangle (KS/SSC-seeded) so the unload still targets base storage instead of the street.
    -- Reach DOWN into basement floors either way.
    local _boundsOverride = opts.vehicle and baseBounds() or nil
    local stores = collectStorages(player, _boundsOverride)
    -- XFER DIAG (transfer only): show WHY a truck unload isn't landing -- truck container
    -- count, the bounds actually swept (incl. z-range), and a per-floor container tally.
    if opts.vehicle then
        local vn = 0; pcall(function() vn = #vehicleStorageContainers(opts.vehicle) end)
        if _boundsOverride then
            local bs = _boundsOverride
            print(string.format("[EmpireSort XFER] truckConts=%d sweptBounds x[%d..%d] y[%d..%d] z[%d..%d] stores=%d",
                vn, bs[1], bs[2], bs[3], bs[4], bs[5], bs[6], #stores))
        else
            print(string.format("[EmpireSort XFER] truckConts=%d override=NIL (no base found -> radius sweep around truck) stores=%d", vn, #stores))
        end
        local perZ = {}
        for _, st in ipairs(stores) do
            local z = nil
            pcall(function() local sq = st.obj and st.obj:getSquare(); if sq then z = sq:getZ() end end)
            z = tostring(z or "?")
            perZ[z] = (perZ[z] or 0) + 1
        end
        local parts = {}
        for z, n in pairs(perZ) do parts[#parts+1] = "z" .. z .. "=" .. n end
        print("[EmpireSort XFER] containers per floor: " .. table.concat(parts, " "))
    end
    if #stores == 0 then
        if not quiet then
            HaloTextHelper.addTextWithArrow(player, "No storage nearby to sort", "[br/]", false, HaloTextHelper.getColorRed())
            player:Say("No storage close enough to sort.")
        end
        return
    end

    -- Shared base pool: when you're standing in a defined base, F9 swept the
    -- WHOLE base (collectStorages handled the area). Surface which base so it's visible.
    local _activeBase = (EmpireBases and EmpireBases.activeBase and EmpireBases.activeBase(player)) or nil
    if _activeBase and not quiet then
        HaloTextHelper.addTextWithArrow(player, "BASE SORT: " .. (_activeBase.name or "Main") .. " (" .. #stores .. " containers)", "[br/]", false, HaloTextHelper.getColorGreen())
    end

    -- Classify each store + decide its strict home categories.
    --   designated = true means it evicts anything outside homeCats.
    --   general containers (designated=false) keep whatever they already hold.
    for _, st in ipairs(stores) do
        if isComposter(st.ctype) then
            -- composter = AUTOMATIC Compost home. Designated so it never joins the
            -- general pool / round-robin, and PASS A routes rot into it with no tag.
            st.designated, st.homeCats, st.compost = true, { Compost = true }, true
        elseif st.tag then
            st.designated, st.homeCats = true, st.tag
            if st.tag.Compost then st.compost = true end
        elseif isFreezer(st.ctype) then
            st.designated, st.homeCats = true, { Frozen = true }
            st.cold = true; st.freezer = true
        elseif isFridge(st.ctype) then
            st.designated, st.homeCats = true, { Perishable = true }
            st.cold = true
        elseif st.placedAmmo then
            -- placed container: dedicated home for its category, resolved at scan time
            -- (grenade->Explosives, ammo->Ammo, else type affinity: first-aid->Medical,
            -- toolbox->Tools...). Contents are King-curated: never evicted, consolidate
            -- hands off, and they LEAD their tier's queue (see placedFirst).
            st.designated, st.homeCats = true, { [st.placedCat or "Ammo"] = true }
        else
            local aff = affinityOf(st.ctype)
            if aff then
                st.designated, st.homeCats = true, { [aff] = true }
            else
                st.designated = false
                local hc = {}
                for cat in pairs(countOf(st.c)) do hc[cat] = true end
                -- ROOM-SMART DEFAULT: a general box inherits its room's preferred
                -- categories as a SOFT filing hint (kitchen->food, bedroom->clothes,
                -- garage->tools...). We only ADD to homeCats so loose items flow here;
                -- designated stays false, so nothing already stored is ever evicted.
                st.roomCats = roomCatsOf(st.c)
                if st.roomCats then for cat in pairs(st.roomCats) do hc[cat] = true end end
                st.homeCats = hc           -- respect existing arrangement + room hint
            end
        end
    end

    magsFollowAmmo(stores)

    -- which containers are cold (food appliances) -- used so we only warn about
    -- non-food that's genuinely trapped in a fridge/freezer with no shelf to take it.
    local coldConts = {}
    for _, st in ipairs(stores) do if st.cold then coldConts[st.c] = true end end

    -- Build destFor[cat] = the single best container to FILE a loose/evicted item of
    -- that category into. destsFor[cat] keeps the FULL ordered fallback list so a full
    -- primary container spills over to the next valid one instead of "nowhere to go".
    -- Priority: tagged > affinity/cold > general-holding-most > any general.
    local destFor = {}
    local destsFor = {}
    local function offer(cat, cont)
        if not cat or not cont then return end
        if not destFor[cat] then destFor[cat] = cont end
        local lst = destsFor[cat]; if not lst then lst = {}; destsFor[cat] = lst end
        for _, c in ipairs(lst) do if c == cont then return end end
        lst[#lst+1] = cont
    end

    for _, st in ipairs(stores) do        -- tagged first (a box tagged for the kind before an "any material" box)
        if st.tag then
            for cat in pairs(st.tag) do if not (st.tagWide and st.tagWide[cat]) then offer(cat, st.c) end end
            if st.magsViaAmmo then offer("Mags", st.c) end
        end
    end
    for _, st in ipairs(stores) do
        if st.tag and st.tagWide then for cat in pairs(st.tagWide) do offer(cat, st.c) end end
    end
    for _, st in ipairs(stores) do        -- cold + affinity
        if st.designated and not st.tag then
            for cat in pairs(st.homeCats) do offer(cat, st.c) end
        end
    end
    -- cold cross-fallback: a freezer is the primary Frozen home and a fridge the primary
    -- Perishable home (offered above via homeCats). But if you only own ONE of them, it
    -- takes the other's overflow too -- a freezer accepts fridge food, a fridge accepts
    -- frozen food -- ranked AFTER the proper appliance so it's only a fallback.
    for _, st in ipairs(stores) do
        if st.designated and not st.tag and st.cold then
            if st.freezer then offer("Perishable", st.c) else offer("Frozen", st.c) end
        end
    end
    -- room-smart: a general box sitting in a kitchen/bedroom/garage/etc is a PREFERRED
    -- filing home for that room's categories -- offered ahead of "general holding the
    -- most" so loose food flows to the kitchen box, clothes to the bedroom box, etc.
    -- Still non-evicting (these stores stay designated=false); this only sets where
    -- HOMELESS/loose items prefer to land.
    for _, st in ipairs(stores) do
        if not st.designated and st.roomCats then
            for cat in pairs(st.roomCats) do offer(cat, st.c) end
        end
    end
    -- general containers: give each category to the general container already holding
    -- the most of it (extends your existing organisation instead of fighting it).
    local mostOf = {}                      -- cat -> {cont=, n=}
    local generals = {}
    for _, st in ipairs(stores) do
        if not st.designated then
            generals[#generals+1] = st.c
            for cat, n in pairs(countOf(st.c)) do
                if not mostOf[cat] or n > mostOf[cat].n then mostOf[cat] = { cont = st.c, n = n } end
            end
        end
    end
    for cat, rec in pairs(mostOf) do offer(cat, rec.cont) end
    -- round-robin any general container to categories still without a destination
    if #generals > 0 then
        local CATS = {
            "Perishable","Frozen","DryFood","Water","Drinks","Alcohol","Cooking","Gun","Weapon","Ammo","Mags","AmmoVehicle","GunParts",
            "Explosives","Armor","Medical","Tools","VehicleParts","Building","Textiles","Smithing","Materials",
            "Chemicals","Electronics",
            "Light","Gardening","Fishing","Trapping","Camping","Animals","AnimalParts","Books","SkillBooks",
            "Entertainment","Clothing","Accessory","Bags","Furniture","Household","Misc",
        }
        local gi = 0
        for _, cat in ipairs(CATS) do
            if not destFor[cat] then offer(cat, generals[(gi % #generals) + 1]); gi = gi + 1 end
        end
    end

    -- UNIVERSAL HOME: guarantee EVERY category that shows up gets a general-box home,
    -- even odd/modded buckets and Misc (money/coins) not in the fixed list above. This is
    -- what stops "a pile of stuff that never gets sorted" -- if you own ANY unlabelled box,
    -- anything homeless flows into one (round-robin) instead of being left behind.
    local _rrIdx = 0
    local function homeFor(cat)
        if destFor[cat] then return destFor[cat] end
        if #generals > 0 then
            _rrIdx = _rrIdx + 1
            local c = generals[((_rrIdx - 1) % #generals) + 1]
            offer(cat, c)
            return c
        end
        return nil
    end

    -- free weight (headroom) of a container -- drives load-sharing + the overfill guard.
    -- Memoised for this run: byFreeDesc / byFillFirst call it from inside sort comparators for every
    -- placement. The memo only orders candidates; placeInto re-checks the real capacity before any move.
    -- Every container a move touches is dropped from the memo (freeDirty).
    local _freeMemo = {}
    local function freeOf(c)
        local v = _freeMemo[c]
        if v ~= nil then return v end
        local mx, cur = capOf(c, player), 0
        pcall(function() cur = c:getCapacityWeight() end)
        v = (mx or 0) - safeNum(cur or 0, 0)
        _freeMemo[c] = v
        return v
    end
    local function freeDirty(a, b)
        if a then _freeMemo[a] = nil end
        if b then _freeMemo[b] = nil end
    end
    -- copy + sort emptiest-first so items SPREAD across same-category containers instead
    -- of cramming the first one to the brim. Never mutates the input list.
    local function byFreeDesc(list)
        local out = {}
        if list then for _, c in ipairs(list) do out[#out+1] = c end end
        table.sort(out, function(a, b) return freeOf(a) > freeOf(b) end)
        return out
    end
    -- FILL-ONE-FIRST: the fullest box that still has room goes first; full boxes sink to the
    -- bottom. So loose rounds pack ONE box to the brim before a fresh one is opened, instead
    -- of scattering across many half-empty boxes.
    local function byFillFirst(list)
        local out = {}
        if list then for _, c in ipairs(list) do out[#out+1] = c end end
        local function k(c) local f = freeOf(c); if f <= 0 then return math.huge end return f end
        table.sort(out, function(a, b) return k(a) < k(b) end)
        return out
    end
    -- categories that should consolidate (fill-one-first) rather than spread. Ammo only,
    -- by request -- food still spreads across fridges so one doesn't cram while others sit empty.
    local CONSOLIDATE_FIRST = { Ammo = true, AmmoVehicle = true }
    -- Placed containers LEAD their tier: under fill-one-first an EMPTY ammo can loses
    -- to a half-full cabinet forever -- the cans starved despite being valid homes.
    -- Ladder: PRIMARY marks > placed containers > everything else in the tier.
    local isPlacedCan = {}
    for _, st in ipairs(stores) do if st.placedAmmo then isPlacedCan[st.c] = true end end
    local function placedFirst(list)
        if not list or #list < 2 then return list end
        local pc, rest = {}, {}
        for _, c in ipairs(list) do
            if isPlacedCan[c] then pc[#pc+1] = c else rest[#rest+1] = c end
        end
        if #pc == 0 then return list end
        for _, c in ipairs(rest) do pc[#pc+1] = c end
        return pc
    end
    -- a box tagged for this exact kind goes before a box that only takes it as "Any material" (st.tagWide)
    local wideOf = {}
    for _, st in ipairs(stores) do if st.tagWide then wideOf[st.c] = st.tagWide end end
    local function specificFirst(cat, list)
        local a, b = {}, {}
        for _, c in ipairs(list) do
            if wideOf[c] and wideOf[c][cat] then b[#b + 1] = c else a[#a + 1] = c end
        end
        if #b == 0 then return list end
        for _, c in ipairs(b) do a[#a + 1] = c end
        return a
    end
    -- NARROW TAGS FIRST (see tagRank): the boxes tagged for `cat` trade places among their own slots so the
    -- narrowest tag comes first (Ammo box, then All weapons). Untagged homes (fridges, placed cans) keep their
    -- places, and boxes of the same width keep their order, so PRIMARY and the fill policy still decide among them.
    local tagStOf = {}
    for _, st in ipairs(stores) do if st.tag then tagStOf[st.c] = st end end
    local function narrowFirst(cat, list)
        if not list or #list < 2 then return list end
        local slots, boxes, r0, mixed = {}, {}, nil, false
        for i, c in ipairs(list) do
            local r = tagRank(tagStOf[c], cat)
            if r then
                slots[#slots + 1] = i
                boxes[#boxes + 1] = { c = c, r = r }
                if r0 == nil then r0 = r elseif r ~= r0 then mixed = true end
            end
        end
        if not mixed then return list end
        for i = 2, #boxes do   -- stable insertion sort: a kind has a handful of tagged homes
            local b, j = boxes[i], i - 1
            while j >= 1 and boxes[j].r > b.r do boxes[j + 1] = boxes[j]; j = j - 1 end
            boxes[j + 1] = b
        end
        local out = {}
        for i, c in ipairs(list) do out[i] = c end
        for k, i in ipairs(slots) do out[i] = boxes[k].c end
        return out
    end
    local function byPolicy(cat, list)
        -- PRIMARY containers always outrank the rest of their tier (armoury before
        -- basement crate); within each half the normal spread/fill policy applies.
        if CONSOLIDATE_FIRST[cat] then return specificFirst(cat, narrowFirst(cat, primaryFirst(placedFirst(byFillFirst(list))))) end
        return specificFirst(cat, narrowFirst(cat, primaryFirst(placedFirst(byFreeDesc(list)))))
    end
    local isDesig = {}
    for _, st in ipairs(stores) do if st.designated then isDesig[st.c] = true end end

    -- EMPIRE PATCH: spill list for a category = its priority homes, THEN every other
    -- unlabelled box. Load-shared WITHIN each tier (emptiest first) but tiers kept in
    -- order, so fresh food still fills fridges/designated homes before loose shelves --
    -- it just spreads evenly across them instead of jamming the first.
    local function spillCands(cat, emergency)
        local out, seen = {}, {}
        local desig, gen = {}, {}
        for _, c in ipairs(destsFor[cat] or {}) do
            if isDesig[c] then desig[#desig + 1] = c else gen[#gen + 1] = c end
        end
        local function push(list)
            for _, c in ipairs(list) do if not seen[c] then seen[c] = true; out[#out + 1] = c end end
        end
        push(byPolicy(cat, desig))     -- designated homes (fridges/tagged/affinity)
        push(byPolicy(cat, gen))       -- general boxes already holding this category
        push(byPolicy(cat, generals))  -- any general box at all
        -- EMERGENCY TIER (deposits only): the truck/inventory must DRAIN. Any remaining
        -- scanned container with room takes the overflow -- tagged boxes included --
        -- EXCEPT cold (food-only, strict) and compost homes. Overflow self-heals: the
        -- magnet pass pulls tagged categories home when their shelf frees up, and the
        -- eviction pass re-files the rest on the next tidy.
        if emergency then
            local rest = {}
            for _, st in ipairs(stores) do
                if not seen[st.c] and not st.cold and not st.compost then rest[#rest + 1] = st.c end
            end
            push(byFreeDesc(rest))
        end
        return out
    end

    -- ---- plan moves ----
    local moves = {}
    local strayNoHome = {}   -- cat -> items in a box TAGGED for other things, with no box of their own to go to

    -- (1) containers: only DESIGNATED ones evict mis-filed items; generals are left alone.
    -- A box you TAGGED always lets go of what its tags don't cover, loot on you or not (offTag; King, 30 Nov 2026:
    -- "when a container storage i define it after not defining it or wrongly defining it and i press 3 to sort again
    -- ... the containre just doesnt change"). He always comes home carrying loot, so the carry scope below skipped
    -- these moves on every press. Fridges, freezers and type-affinity boxes keep the carry scope.
    -- PLACED CANS are exempt: their contents are hand-curated (grenades in the grenade
    -- box classify as Explosives, mags as parts...) -- evicting emptied them every sort.
    for _, st in ipairs(stores) do
        if (not carriedOnly) and st.designated and not st.placedAmmo then
            local items = st.c:getItems()
            local snap = {}
            for i = 0, items:size() - 1 do snap[#snap+1] = items:get(i) end
            for _, it in ipairs(snap) do
                -- ROTTEN is owned entirely by PASS A (compost routing). Evicting it here
                -- would rip rot OUT of the composter (rot classifies as Perishable, which
                -- isn't in the composter's homeCats) and shelve it with fresh food.
                if not isProtected(it) and not isRottenItem(it) then
                    local cat = categoryOf(it)
                    if not st.homeCats[cat] then
                        local dest = homeFor(cat)
                        -- fridges/freezers must end up food-only. If a misfiled item has no
                        -- home shelf nearby (e.g. inside the RV), pull it into your inventory
                        -- so it still leaves the cold instead of being stuck there.
                        if (not dest) and st.cold then dest = player:getInventory() end
                        if dest and dest ~= st.c then moves[#moves+1] = { item = it, from = st.c, to = dest, offTag = st.tag ~= nil }
                        elseif st.tag then strayNoHome[cat] = (strayNoHome[cat] or 0) + 1 end
                    end
                end
            end
        end
    end

    -- (1a) EMPIRE PATCH: rebalance OVER-CAPACITY boxes (general AND designated/tagged).
    -- If a box is stuffed past its weight limit, shed just enough items to get it back
    -- under cap, through the capacity-checked apply path (room-checked per destination).
    --   * general / affinity / cold boxes -> shed via the normal spill path.
    --   * TAGGED boxes -> shed as MAGNET moves so overflow only goes to ANOTHER tagged
    --     home of the same category; if none has room it stays put. This stops overflow
    --     landing in a general box that the (1b) magnet pass would just yank back (thrash).
    for _, st in ipairs(carriedOnly and {} or stores) do
        local mx, cur = capOf(st.c, player), 0
        pcall(function() cur = st.c:getCapacityWeight() end)
        cur = safeNum(cur, 0)
        -- compost homes are never shed: their contents are rot mid-composting, and
        -- shedding would push it back onto the food shelves.
        if (not st.compost) and mx and mx > 0 and cur and cur > mx then
            local items = st.c:getItems()
            local snap = {}
            for i = 0, items:size() - 1 do snap[#snap+1] = items:get(i) end
            local proj = cur
            for _, it in ipairs(snap) do
                if proj <= mx then break end
                if not isProtected(it) then
                    local iw = 0; pcall(function() iw = it:getActualWeight() end)
                    if st.tag then
                        -- shed=true: over-cap overflow MUST leave the box. Try sibling
                        -- tagged homes first (magnet), then ANY container with room.
                        moves[#moves+1] = { item = it, from = st.c, magnet = true, shed = true }
                    else
                        moves[#moves+1] = { item = it, from = st.c }
                    end
                    proj = proj - (iw or 0)
                end
            end
        end
    end

    -- (1b) MAGNET: anything whose category you've TAGGED a container for gets pulled
    -- into that container from ANYWHERE nearby -- untagged shelves included. This is what
    -- makes "tag the cabinet Guns & Ammo, hit F9" actually gather every gun into it.
    -- Untagged categories are still left where they are (respect-existing); only the
    -- types you explicitly locked act as magnets, so nothing else gets shuffled.
    local taggedDest = {}      -- cat -> first magnet container (planning)
    local taggedDests = {}     -- cat -> ALL magnet containers for that cat (apply spillover)
    local coldCatOf = {}       -- cold container -> the food cat it magnets ("Perishable"/"Frozen")
    local function addMagnetHome(cat, cont)
        if not taggedDest[cat] then taggedDest[cat] = cont end
        local l = taggedDests[cat]; if not l then l = {}; taggedDests[cat] = l end
        l[#l+1] = cont
    end
    -- manual tags magnet their category (tag a cabinet Guns -> every gun gathers into it)
    for _, st in ipairs(stores) do
        if st.tag then for cat in pairs(st.tag) do
            if not (st.tagWide and st.tagWide[cat]) then addMagnetHome(cat, st.c) end
        end end
    end
    for _, st in ipairs(stores) do
        if st.tag and st.tagWide then for cat in pairs(st.tagWide) do addMagnetHome(cat, st.c) end end
    end
    -- COLD MAGNET: fridges/freezers pull their food category in from ANYWHERE too -- so
    -- perishables left on a (basement) shelf get gathered into the fridge instead of rotting,
    -- exactly like a manual tag does. fridge -> Perishable, freezer -> Frozen.
    for _, st in ipairs(stores) do
        if st.cold and not st.tag then
            local cat = st.freezer and "Frozen" or "Perishable"
            addMagnetHome(cat, st.c)
            coldCatOf[st.c] = cat
        end
    end
    -- (1c) MAIN HOMES PULL (29 Nov 2026, King: "now that i placed all the food storage area with fridge and pressed 3
    -- to sort nothing is going in there"). Food already in ANY fridge counted as home, so a new basement food store
    -- never received what sat in the kitchen fridges. Now a home marked PRIMARY (main) also pulls its category out of
    -- the other, non-main homes for it, while it has room: a "Preferred" stockpile over a "Normal" one.
    -- Main homes never pull from each other (no ping-pong), and a full main home leaves the rest where it is.
    -- Nothing is marked main unless you mark it (box right-click, the Storage overview, or "Make this room the
    -- food store"), so a base with no marks sorts exactly as before.
    -- PERFORMANCE: one PRIMARY read per container (not per item), and only when some main home exists.
    local primaryHomes = {}    -- cat -> the PRIMARY magnet homes for it
    local anyPrimary = false
    local priOf = {}           -- container -> PRIMARY? (one read per container)
    local function isPri(c)
        local v = priOf[c]
        if v == nil then v = isPrimaryCont(c) == true; priOf[c] = v end
        return v
    end
    for cat, l in pairs(taggedDests) do
        for _, c in ipairs(l) do
            if isPri(c) then
                local pl = primaryHomes[cat]; if not pl then pl = {}; primaryHomes[cat] = pl end
                pl[#pl+1] = c; anyPrimary = true
            end
        end
    end
    -- (1d) NARROWER HOMES PULL (King, 1 Dec 2026, see tagRank): ammo already in the All weapons box moves to the Ammo
    -- box while that has room. Together with (1c) one rule decides which home a copy moves up to: between two tagged
    -- boxes the narrower tag wins, and at the same width (or when either home is untagged, like a fridge) a main home
    -- wins over a plain one. That order has no loops, so nothing ping-pongs, and a full better home leaves it be.
    local anyNarrow = false
    for cat, l in pairs(taggedDests) do
        local r0 = nil
        for _, c in ipairs(l) do
            local r = tagRank(tagStOf[c], cat)
            if r then
                if r0 == nil then r0 = r elseif r ~= r0 then anyNarrow = true; break end
            end
        end
        if anyNarrow then break end
    end
    local betterMemo = {}      -- container -> cat -> list of better homes, or false
    local function betterHomes(st, cat)
        local m = betterMemo[st.c]
        if not m then m = {}; betterMemo[st.c] = m end
        local v = m[cat]
        if v ~= nil then return v end
        local out = {}
        local sr, sp = tagRank(st, cat), isPri(st.c)
        for _, c in ipairs(taggedDests[cat] or {}) do
            if c ~= st.c then
                local hr, hp = tagRank(tagStOf[c], cat), isPri(c)
                local better
                if sr and hr then better = hr < sr or (hr == sr and hp and not sp)
                else better = hp and not sp end
                if better then out[#out + 1] = c end
            end
        end
        v = (#out > 0) and out or false
        m[cat] = v
        return v
    end
    for _, st in ipairs(carriedOnly and {} or stores) do
        local items = st.c:getItems()
        local snap = {}
        for i = 0, items:size() - 1 do snap[#snap+1] = items:get(i) end
        local pullUp = anyPrimary or anyNarrow
        for _, it in ipairs(snap) do
            if not isProtected(it) and not isRottenItem(it) then
                -- NOTE: rotten food is owned entirely by PASS A (compost routing), so it is
                -- never magnet-pulled here -- otherwise it'd get yanked out of the compost
                -- bin toward a Perishable/fridge home on the next sort.
                local cat = categoryOf(it)
                local dest = taggedDest[cat]
                -- magnet=true: belongs in a TAGGED container ONLY. If all tagged homes
                -- for it are full, it STAYS put (never shuffled to a random shelf) and is
                -- reported as "couldn't fit" so you know to tag a bigger container.
                -- IDEMPOTENCY: if the item is ALREADY in a container tagged for its own
                -- category it's already home -- don't drag it toward the "first" tagged box.
                -- (That was making two same-tag containers ping-pong items every sort.)
                local alreadyHome = tagTakes(st, cat) or (coldCatOf[st.c] == cat)
                if dest and dest ~= st.c and not alreadyHome then moves[#moves+1] = { item = it, from = st.c, to = dest, magnet = true }
                elseif alreadyHome and pullUp then
                    local better = betterHomes(st, cat)
                    if better then moves[#moves+1] = { item = it, from = st.c, promote = true, better = better } end
                end
            end
        end
    end

    -- (2) loose loot the player is carrying (inventory + worn bags) -> homes.
    -- WORN-GEAR LOADOUT RULE: a vest/rig/pouch you're WEARING is loadout by definition.
    -- Its combat kit (ammo, mags, guns, gun parts, explosives, armour, meds) is NEVER
    -- sorted out -- your rig keeps its layout. Non-combat loot in a worn backpack still
    -- files normally, so coming home with a stuffed bag works exactly as before.
    local LOADOUT_CATS = {
        Ammo = true, AmmoVehicle = true, Gun = true, Weapon = true,
        GunParts = true, Explosives = true, Armor = true, Medical = true,
    }
    -- sweep telemetry: why did each carried item stay? (v19.8 diag)
    local swTotal, swProt, swLoad, swWorn, swKept = 0, 0, 0, 0, 0
    local swWornNames, swKeptNames = {}, {}
    local wornConts = {}       -- sub-inventories that live inside a WORN item
    local carried, seenC = {}, {}
    local function addCarried(cont, depth, worn)
        if not cont or seenC[cont] or depth > 4 then return end
        seenC[cont] = true
        carried[#carried+1] = cont
        if worn then wornConts[cont] = true end
        local items = nil
        pcall(function() items = cont:getItems() end)
        if not items then return end
        for i = 0, items:size() - 1 do
            local it = items:get(i)
            local sub = nil
            local subWorn = worn
            if instanceof(it, "InventoryContainer") then
                -- a bag you've marked "keep" (loadout bag) is skipped whole -- its
                -- contents never get sorted out. Flag lives on the bag's ModData.
                local keep = false
                pcall(function() local md = it:getModData(); keep = md and md.empireKeepBag == true end)
                if keep then
                    swKept = swKept + 1
                    if #swKeptNames < 4 then
                        local nm = "?"; pcall(function() nm = it:getDisplayName() end)
                        swKeptNames[#swKeptNames + 1] = nm
                    end
                end
                if not keep then pcall(function() sub = it:getInventory() end) end
                -- equipped/worn container (vest, rig, pouch, worn backpack) -> its whole
                -- chain is "worn". Nested pouches inside a worn rig inherit the flag.
                local eq = false
                pcall(function() eq = it:isEquipped() end)
                if eq then subWorn = true end
            end
            if sub and sub ~= cont then addCarried(sub, depth + 1, subWorn) end
        end
    end
    if not opts.noCarried then pcall(function() addCarried(player:getInventory(), 0) end) end
    -- DELIVERY SOURCES (opts.sources): containers whose items are filed like carried loot, e.g. the output
    -- sitting in a production node. They are never destinations (the caller's containers are excluded from
    -- the store scan) and the survivor's gun-loadout rule does not apply to them.
    if opts.sources then
        for _, sc in ipairs(opts.sources) do
            if sc then srcConts[sc] = true; pcall(function() addCarried(sc, 0) end) end
        end
    end
    local function passesFilter(it)
        if not opts.itemFilter then return true end
        local ok, r = pcall(opts.itemFilter, it)
        return ok and r == true
    end

    -- VEHICLE UNLOAD (right-click vehicle -> "Transfer loot to base"): pull loot from the
    -- SPECIFIC vehicle you clicked (opts.vehicle) into base homes. addCarried recurses into
    -- bags in the trunk too. Same protections (favourites/holstered/loadout ammo skipped).
    if opts.vehicle then
        local vconts = vehicleStorageContainers(opts.vehicle)
        if #vconts > 0 then
            HaloTextHelper.addTextWithArrow(player, "UNLOADING VEHICLE -> base", "[br/]", false, HaloTextHelper.getColorGreen())
            for _, vc in ipairs(vconts) do pcall(function() addCarried(vc, 0) end) end
        end
    end

    -- LOADOUT PROTECTION: keep ammo + magazines that match any gun you're actively
    -- carrying (in-hand or holstered), so a sort never strips your gun's ammo. The mag
    -- already inside the gun moves with the protected gun; this covers SPARE mags and
    -- LOOSE rounds. No favouriting required.
    local neededAmmo, neededMags = {}, {}
    do
        local function addGun(w)
            if not w or not instanceof(w, "HandWeapon") then return end
            local ranged = false; pcall(function() ranged = w:isRanged() end)
            if not ranged then return end
            local at, mt = nil, nil
            -- some modded weapons return a non-string here; tostring() before any
            -- string op, or Kahlua throws "Object tried to call nil" on :gsub.
            -- 42.22: getAmmoType() is an AmmoType object; its item is getItemKey() (ISInventoryPaneContextMenu).
            -- tostring() of the object never matched a round's full type, so loose rounds were filed away.
            pcall(function()
                local a = w:getAmmoType()
                if type(a) == "string" then at = a elseif a ~= nil then at = tostring(a:getItemKey()) end
            end)
            pcall(function() mt = w:getMagazineType(); if mt ~= nil then mt = tostring(mt) end end)
            if at and at ~= "" then neededAmmo[at] = true; neededAmmo[at:gsub("^.*%.", "")] = true end
            if mt and mt ~= "" then neededMags[mt] = true; neededMags[mt:gsub("^.*%.", "")] = true end
        end
        pcall(function() addGun(player:getPrimaryHandItem()) end)
        pcall(function() addGun(player:getSecondaryHandItem()) end)
        pcall(function()
            local hb = getPlayerHotbar(0)
            if hb and hb.attachedItems then for _, hit in pairs(hb.attachedItems) do addGun(hit) end end
        end)
    end
    local function isLoadoutItem(it)
        local ft, tp = "", ""
        pcall(function() ft = it:getFullType() or "" end)
        pcall(function() tp = it:getType() or "" end)
        return (neededAmmo[ft] or neededAmmo[tp] or neededMags[ft] or neededMags[tp]) == true
    end

    -- SCOPE TRACKING: which categories the player is actually depositing this run. When you're
    -- carrying something, base-internal reorganizing (eviction/magnet/rotten) is limited to
    -- these categories -- dumping logs never rummages your fridges. Empty-handed = full tidy.
    local activeCats, anyCarried = {}, false
    local noHomeCat = {}   -- cat -> count of carried items with NO home container at all
    -- cat -> carried items whose category has no box of its own (no tag, no general box), whether they then
    -- stuck or overflowed into a spare box for something else. Report only: the Storage overview and the
    -- one-click "tag a box for these" read it (lastNoHome). It changes no move.
    local homelessCat = {}
    if opts.vehicle then anyCarried = true end
    for _, cont in ipairs(carried) do
        local items = nil
        pcall(function() items = cont:getItems() end)
        if items then
            local snap = {}
            for i = 0, items:size() - 1 do snap[#snap+1] = items:get(i) end
            for _, it in ipairs(snap) do
                local isBag = instanceof(it, "InventoryContainer")
                -- worn-gear rule: combat kit inside a WORN container never sorts out
                -- v19.9: worn-bag combat-kit gate REMOVED per King. Only equipped/
                -- attached/favourite gear (isProtected) and ammo+mags for guns you
                -- actually carry (isLoadoutItem) stay. Everything else in a worn
                -- bag files to base like any loose loot.
                local wornKit = false
                swTotal = swTotal + 1
                if isProtected(it) then swProt = swProt + 1
                elseif isLoadoutItem(it) then swLoad = swLoad + 1
                elseif wornKit then
                    swWorn = swWorn + 1
                    if #swWornNames < 8 then
                        local nm = "?"; pcall(function() nm = it:getDisplayName() end)
                        swWornNames[#swWornNames + 1] = nm
                    end
                end
                if not isProtected(it) and not (isLoadoutItem(it) and not srcConts[cont]) and not wornKit and passesFilter(it)
                   and not (carriedOnly and isRottenItem(it)) then   -- a deposit-only run has no rot purge: never shelve rot with fresh food
                    if isBag then
                        -- loose EMPTY bags (garbage/paper bag, spare duffel) are clutter ->
                        -- file them like any item. A bag with stuff inside is left so its
                        -- contents sort out first (it files once empty); a worn/favourited
                        -- bag is already protected above; a "keep" bag is skipped; and a
                        -- placed cart/deployable is blocked downstream by NEVER_MOVE.
                        local empty, keep = true, false
                        pcall(function() empty = it:getInventory():getItems():isEmpty() end)
                        pcall(function() local md = it:getModData(); keep = md and md.empireKeepBag == true end)
                        if empty and not keep then
                            local cat = categoryOf(it)
                            activeCats[cat] = true; anyCarried = true
                            local dest = homeFor(cat)
                            -- no proper home -> STILL plan it: the emergency tier at
                            -- apply time drains it into any spare container.
                            if dest ~= cont then moves[#moves+1] = { item = it, from = cont, to = dest, carried = true } end
                        end
                    else
                        local cat = categoryOf(it)
                        activeCats[cat] = true; anyCarried = true
                        local dest = homeFor(cat)
                        -- no proper home -> STILL plan it: the emergency tier at apply
                        -- time drains it into any spare container instead of leaving it
                        -- in the truck. "No home" is now judged at apply time.
                        if dest ~= cont then moves[#moves+1] = { item = it, from = cont, to = dest, carried = true } end
                    end
                end
            end
        end
    end

    if EMPIRE_SORT_DEBUG then
        local swPlan = 0
        for _, m in ipairs(moves) do if m.carried then swPlan = swPlan + 1 end end
        print("[EmpireSort DIAG] carried sweep: items=" .. swTotal .. " planned=" .. swPlan
            .. " protected=" .. swProt .. " loadout=" .. swLoad .. " wornKit=" .. swWorn
            .. " keptBags=" .. swKept)
        if #swWornNames > 0 then print("[EmpireSort DIAG]   wornKit held: " .. table.concat(swWornNames, ", ")) end
        if #swKeptNames > 0 then print("[EmpireSort DIAG]   keep-bags skipped whole: " .. table.concat(swKeptNames, ", ")) end
    end

    -- ---- apply moves: primary dest, then fall back to other containers of the same
    -- category. If nothing has room, the item is LEFT where it is (it was already in a
    -- valid spot) instead of reporting a fake "nowhere to go". Only non-food still
    -- trapped in a fridge/freezer is reported, because that genuinely needs a shelf.
    local moved, touched, byCat = 0, {}, {}
    local stuckCold, blocked, noRoom = 0, 0, 0
    local noRoomCat = {}   -- cat -> count of items whose every eligible shelf was full
    -- move `item` out of `fromCont` into the first of `candidates` that has room
    local function placeInto(item, fromCont, candidates)
        if not candidates then return false end
        -- never relocate items flagged NEVER_MOVE (wheeled carts, deployables, etc.)
        if EmpireSortConfig and EmpireSortConfig.isNeverMove and EmpireSortConfig.isNeverMove(item) then return false end
        for _, dest in ipairs(candidates) do
            if dest ~= fromCont then
                local fits = false
                pcall(function()
                    local ok = dest:isItemAllowed(item) and dest:hasRoomFor(player, item)
                    -- OVERFILL GUARD: some containers report room past their weight cap,
                    -- which is how a box ends up at 60/50. Enforce the cap ourselves --
                    -- against EFFECTIVE capacity (trait-adjusted), same as vanilla.
                    if ok then
                        local mx, cur, iw = capOf(dest, player), 0, 0
                        pcall(function() cur = dest:getCapacityWeight() end)
                        pcall(function() iw = item:getActualWeight() end)
                        cur, iw = safeNum(cur, 0), safeNum(iw, 0)
                        if mx and mx > 0 and (cur + (iw or 0)) > mx + 0.001 then ok = false end
                    end
                    fits = ok
                end)
                if fits then
                    local ok = pcall(function() dest:addItem(item); fromCont:Remove(item) end)
                    if ok then touched[dest] = true; touched[fromCont] = true; freeDirty(dest, fromCont); return dest end
                end
            end
        end
        return false
    end
    -- container -> its store record (for overflow detection at apply time)
    local stByCont = {}
    for _, st in ipairs(stores) do stByCont[st.c] = st end
    local overflowN = 0   -- deposits that landed in a NON-matching tagged box (emergency)
    local promoted, promoteFull = 0, {}   -- (1c/1d) items pulled into better homes; box -> categories whose better homes filled
    for _, mv in ipairs(moves) do
        local stillThere = false
        pcall(function() stillThere = mv.from:contains(mv.item) end)
        if stillThere then
            local cat = categoryOf(mv.item)
            -- SCOPE: when carrying loot, only reorganize categories you're depositing. Carried
            -- moves always run; base-internal moves (eviction/magnet) for other categories are
            -- skipped so dumping logs never reshuffles your food/ammo. Empty-handed = full tidy.
            -- (29 Nov 2026) gathering INTO a home you tagged or marked main (magnet, not an over-cap shed) and the
            -- main-home pull now run on every press, loot on you or not: King's sword never reached the melee
            -- locker and his food never reached the new food store because he always comes home carrying loot.
            -- The rule that stops a deposit reshuffling the base (eviction, sheds, floor and rot passes) stays.
            if (not mv.carried) and anyCarried and not activeCats[cat] and not mv.promote and not (mv.magnet and not mv.shed)
                and not mv.offTag then
                -- leave this stored item exactly where it is
            elseif mv.promote then
                -- (1c/1d) into a better home for its category (narrower tag, or main), or it stays where it is (it is
                -- home already). The first miss marks the category full for that box this sort, so a full food store
                -- costs one try per box, not one per item.
                local pf = promoteFull[mv.from]
                if not pf then pf = {}; promoteFull[mv.from] = pf end
                if not pf[cat] then
                    if placeInto(mv.item, mv.from, byPolicy(cat, mv.better)) then
                        moved = moved + 1; byCat[cat] = (byCat[cat] or 0) + 1; promoted = promoted + 1
                    else
                        pf[cat] = true
                    end
                end
            elseif mv.magnet then
                -- tag-pull: into a tagged container for this category first.
                if placeInto(mv.item, mv.from, byPolicy(cat, taggedDests[cat])) then
                    moved = moved + 1; byCat[cat] = (byCat[cat] or 0) + 1
                elseif mv.shed then
                    -- over-cap SHED with all sibling tagged homes full: it must still
                    -- leave the box -- drain into any container with room (emergency).
                    local dst = placeInto(mv.item, mv.from, spillCands(cat, true))
                    if dst then
                        moved = moved + 1; byCat[cat] = (byCat[cat] or 0) + 1
                        overflowN = overflowN + 1
                    else
                        blocked = blocked + 1   -- literally the whole base is full
                    end
                else
                    -- normal gather with full home: item is already stored somewhere
                    -- valid -- leave it exactly where it is (moving it to a random box
                    -- would be pure churn). It gathers home when the shelf frees up.
                    blocked = blocked + 1
                end
            else
                -- eviction / loose loot: file into any home (tagged or general).
                -- EMERGENCY tier is ALWAYS on: if every proper home is full, the item
                -- drains into ANY container with room (unlabelled first, then any
                -- non-matching box). Nothing stays misfiled just because its shelf is
                -- full -- overflow self-heals to the proper home on later sorts.
                if mv.carried and not destFor[cat] and #generals == 0 then
                    homelessCat[cat] = (homelessCat[cat] or 0) + 1
                end
                -- an item leaving a tagged box skips the emergency tier: from one wrong box into another is churn
                local dst = placeInto(mv.item, mv.from, spillCands(cat, not mv.offTag))
                if dst then
                    moved = moved + 1; byCat[cat] = (byCat[cat] or 0) + 1
                    local stt = stByCont[dst]
                    if stt and stt.designated and stt.homeCats and not stt.homeCats[cat] then
                        overflowN = overflowN + 1   -- landed in a non-matching tagged box
                    end
                elseif coldConts[mv.from] then
                    -- non-food trapped in cold -> any free shelf, so the cold goes food-only
                    if placeInto(mv.item, mv.from, generals) then
                        moved = moved + 1; byCat[cat] = (byCat[cat] or 0) + 1
                    else
                        stuckCold = stuckCold + 1
                    end
                elseif mv.carried and not destFor[cat] and #generals == 0 then
                    -- carried item: no proper home existed AND even emergency failed
                    noHomeCat[cat] = (noHomeCat[cat] or 0) + 1
                else
                    noRoom = noRoom + 1   -- every shelf for this category is full
                    noRoomCat[cat] = (noRoomCat[cat] or 0) + 1
                end
            end
        end
    end
    -- ---- PASS A: purge ROTTEN food -> into a Compost-tagged bin, else dropped on floor ----
    -- Rotten food is never eaten (AutoFeed skips it) and just clogs fridges/crates. Pull
    -- every rotten item out of every scanned container. If you've tagged a bin "Compost",
    -- rotten food goes IN there (for composting). Only if there's no compost bin -- or it's
    -- full -- does it fall back to the floor (old behaviour). Favourites are left alone.
    local rottenKept, rottenComposted = 0, 0
    -- find every compost bin in range up front: REAL composters (auto-detected by
    -- container type) plus anything manually tagged "Compost". st.compost covers both.
    local compostBins = {}
    for _, st in ipairs(stores) do
        if st.compost and not carriedOnly then compostBins[#compostBins+1] = st end
    end
    -- v19.10: NEVER trust hasRoomFor on composters. A live composter reported
    -- cached weight -1.0 with 444 items inside (java dirty-cache sentinel);
    -- hasRoomFor said yes forever and every scrap of rot funneled into that one
    -- black-hole bin while the rest sat empty. Compute weights ourselves and
    -- keep a running cache so routing stays O(items).
    local function itemW(it)
        local w = 0.1
        pcall(function() w = it:getActualWeight() or 0.1 end)
        if w < 0 then w = 0.1 end
        return w
    end
    local function binCap(cb)
        local cap = 39
        pcall(function() cap = cb.c:getCapacity() or 39 end)
        return cap
    end
    -- v19.11: corrupt weight sanitizer. A live bin summed 22,132,612.6 weight
    -- from rot items with broken actual weights (UI shows negative). Repair any
    -- impossible weight (NaN / negative / heavier than a watermelon) to 0.3.
    local rotSanitized = 0
    local function sanitizeWeight(it)
        local w = nil
        pcall(function() w = it:getActualWeight() end)
        if w == nil or w ~= w or w < 0 or w > 5 then
            local ok = pcall(function() it:setActualWeight(0.3) end)
            if ok then rotSanitized = rotSanitized + 1 end
        end
    end
    for _, cb in ipairs(compostBins) do
        pcall(function()
            local its = cb.c:getItems()
            for i = 0, its:size() - 1 do sanitizeWeight(its:get(i)) end
        end)
    end
    local usedCache = {}
    for _, cb in ipairs(compostBins) do
        local sum = 0
        pcall(function()
            local its = cb.c:getItems()
            for i = 0, its:size() - 1 do sum = sum + itemW(its:get(i)) end
        end)
        usedCache[cb] = sum
    end
    -- bin with the MOST real free space that truly fits the item
    local function bestBinFor(it, exclude)
        local best, bestFree = nil, 0
        local w = itemW(it)
        for _, cb in ipairs(compostBins) do
            if cb ~= exclude then
                local free = binCap(cb) - usedCache[cb]
                if free >= w and free > bestFree then best, bestFree = cb, free end
            end
        end
        return best
    end
    -- REBALANCE: drain over-capacity bins (the black hole) into bins with room
    local rotRebalanced = 0
    for _, cb in ipairs(compostBins) do
        local cap = binCap(cb)
        if usedCache[cb] > cap then
            local snap = {}
            pcall(function()
                local its = cb.c:getItems()
                for i = 0, its:size() - 1 do snap[#snap+1] = its:get(i) end
            end)
            for _, it in ipairs(snap) do
                if usedCache[cb] <= cap then break end
                local dst = bestBinFor(it, cb)
                if not dst then break end
                local ok = pcall(function() dst.c:addItem(it); cb.c:Remove(it) end)
                if ok then
                    freeDirty(dst.c, cb.c)
                    local w = itemW(it)
                    usedCache[dst] = usedCache[dst] + w
                    usedCache[cb] = usedCache[cb] - w
                    rotRebalanced = rotRebalanced + 1
                    touched[cb.c] = true; touched[dst.c] = true
                end
            end
        end
    end
    if EMPIRE_SORT_DEBUG and #compostBins > 0 then
        local txt = ""
        for _, cb in ipairs(compostBins) do
            txt = txt .. string.format(" %.1f/%.0f", usedCache[cb], binCap(cb))
        end
        print("[EmpireSort DIAG] compost bins=" .. #compostBins .. " (real used/cap):" .. txt
            .. (rotRebalanced > 0 and (" | rebalanced " .. rotRebalanced .. " out of over-full bins") or "")
            .. (rotSanitized > 0 and (" | sanitized " .. rotSanitized .. " corrupt item weight(s)") or ""))
    end
    -- SCOPE: only purge rotten food on a full tidy (empty-handed) or when you're actually
    -- depositing food. Dumping logs shouldn't make the sorter rummage every fridge for rot.
    -- v19.10: always purge rot. The old empty-handed/food-sort gate meant rot
    -- lingered across every carry-sort, reading as "compost doesn't work".
    local doRotten = not carriedOnly   -- a deposit-only run leaves rot, compost routing and the floor to the full tidy
    for _, st in ipairs(stores) do
        if doRotten and not st.compost then   -- never pull rotten OUT of any compost home
            local its = st.c:getItems()
            local snap = {}
            for i = 0, its:size() - 1 do snap[#snap+1] = its:get(i) end
            for _, it in ipairs(snap) do
                if isRottenItem(it) and not isProtected(it) then
                    local placed = false
                    sanitizeWeight(it)  -- v19.11: repair corrupt weight before weighing
                    -- 1) route INTO the compost bin with the most REAL room
                    --    (computed weights; the cached java weight lied -- v19.10)
                    local cb = bestBinFor(it, nil)
                    local allowed = false
                    if cb then pcall(function() allowed = cb.c:isItemAllowed(it) end) end
                    if cb and allowed then
                        local ok = pcall(function()
                            cb.c:addItem(it)
                            st.c:Remove(it)
                        end)
                        if ok then
                            freeDirty(cb.c, st.c)
                            placed = true
                            usedCache[cb] = usedCache[cb] + itemW(it)
                            rottenComposted = rottenComposted + 1
                            touched[st.c] = true; touched[cb.c] = true
                        end
                    end
                    -- 2) no compost bin in reach (or all full): it stays where it is and waits for the next sort.
                    --    30 Nov 2026, King: rot dropped on the floor beside the fridge was the wrong place; the compost
                    --    bin is. Nothing is dropped on the floor any more.
                    if not placed then rottenKept = rottenKept + 1 end
                end
            end
        end
    end

    -- ---- PASS B: file loose loot lying on the FLOOR into its home containers ----
    -- You dump loot on the ground to "sort later" -- this is the later. Skips rotten (so
    -- PASS A's pile isn't re-shelved) and favourited/equipped items. Uses the exact detach
    -- sequence from the game's own ISGrabItemAction so nothing dupes or vanishes.
    local floorSorted, floorLeft = 0, 0
    for _, fi in ipairs(carriedOnly and {} or collectFloorItems(player)) do
        local it, wo, sq = fi.item, fi.wo, fi.sq
        local rotFloor = it and isRottenItem(it) and not isProtected(it)
        if rotFloor then
            -- FLOOR ROT -> COMPOSTER. The old skip predates composters (rot used to be
            -- purged TO the floor deliberately). Ground rot now files into the first
            -- compost home with room; no bin or no room -> it stays put (old behavior --
            -- and PASS A's purged pile can't loop back, purge implies the bins are full).
            local cb = bestBinFor(it, nil)
            local allowed = false
            if cb then pcall(function() allowed = cb.c:isItemAllowed(it) end) end
            if cb and allowed then
                local ok = pcall(function()
                    sq:transmitRemoveItemFromSquare(wo)
                    wo:removeFromWorld()
                    wo:removeFromSquare()
                    wo:setSquare(nil)
                    it:setWorldItem(nil)
                    it:setJobDelta(0.0)
                    cb.c:addItem(it)
                end)
                if ok then
                    freeDirty(cb.c)
                    floorSorted = floorSorted + 1
                    rottenComposted = rottenComposted + 1
                    usedCache[cb] = usedCache[cb] + itemW(it)
                    touched[cb.c] = true
                end
            end
        elseif it and not isProtected(it)
           and not instanceof(it, "InventoryContainer")
           and not (EmpireSortConfig and EmpireSortConfig.isNeverMove and EmpireSortConfig.isNeverMove(it)) then
            local cat = categoryOf(it)
            -- SCOPE: when carrying loot, only floor-sort the categories you're depositing,
            -- so dumping logs never re-shelves food lying on the floor. Empty-handed = full tidy.
            if not (anyCarried and not activeCats[cat]) then
            homeFor(cat)
            local cands = spillCands(cat, true)   -- floor deposits drain too (emergency tier)
            local placed = false
            if cands then
                for _, dest in ipairs(cands) do
                    local fits = false
                    pcall(function() fits = dest:isItemAllowed(it) and dest:hasRoomFor(player, it) end)
                    if fits then
                        local ok = pcall(function()
                            sq:transmitRemoveItemFromSquare(wo)
                            wo:removeFromWorld()
                            wo:removeFromSquare()
                            wo:setSquare(nil)
                            it:setWorldItem(nil)
                            it:setJobDelta(0.0)
                            dest:addItem(it)
                        end)
                        if ok then
                            freeDirty(dest)
                            placed = true
                            floorSorted = floorSorted + 1
                            byCat[cat] = (byCat[cat] or 0) + 1
                            touched[dest] = true
                            break
                        end
                    end
                end
            end
            if not placed then floorLeft = floorLeft + 1 end
            end  -- close carry-scope gate
        end
    end
    moved = moved + floorSorted

    local contN = 0
    for c in pairs(touched) do
        contN = contN + 1
        _cbc[c] = nil   -- what this sort moved changes the container's category counts
        pcall(function() c:setDrawDirty(true) end)
        -- refresh the WORLD graphic the same way the game does on a manual transfer:
        -- ItemPicker.updateOverlaySprite on the container's parent object. Without this a
        -- shelf/fridge the sort just filled still renders EMPTY, so you can't tell which
        -- containers actually hold anything. setDrawDirty alone does not swap the sprite.
        pcall(function()
            local par = c:getParent()
            if par and ItemPicker and ItemPicker.updateOverlaySprite then
                ItemPicker.updateOverlaySprite(par)
            end
        end)
    end

    local LABELS = {
        Perishable="fridge", Frozen="freezer", DryFood="dry food", Water="water", Drinks="drinks", Alcohol="alcohol",
        Cooking="cooking", Compost="compost",
        Gun="guns", Weapon="melee", Ammo="ammo", Mags="gun mags", AmmoVehicle="vehicle ammo", GunParts="gun parts",
        Explosives="explosives", Armor="armour", Medical="meds", Tools="tools", VehicleParts="car parts",
        Materials="materials", Chemicals="chemicals", Electronics="electronics", Light="lights",
        Building="building materials", Textiles="leather & fabric", Smithing="smithing & pottery",
        Gardening="gardening", Fishing="fishing", Trapping="trapping", Camping="camping",
        Animals="animals", AnimalParts="animal parts", Books="books", SkillBooks="skill books",
        Entertainment="entertainment",
        Clothing="clothing", Accessory="accessories", Bags="bags", Furniture="furniture",
        Household="household", Misc="misc",
    }
    local parts = {}
    for cat, n in pairs(byCat) do parts[#parts+1] = n .. " " .. (LABELS[cat] or cat) end
    local breakdown = table.concat(parts, ", ")

    -- PASS: PLACED-CAN RESTOCK. The cans ARE the storage; cabinets/shelves are bulk.
    -- Each placed can PULLS matching-category stock out of ordinary storage until full
    -- (fullest can tops off first). Never raided: PRIMARY-marked containers (explicit
    -- King choice), other placed cans (curated), compost and cold homes. Respects the
    -- carry-scope gate so dumping logs never reshuffles the armoury. The can's own
    -- isItemAllowed still applies -- a 9mm case only ever pulls 9mm.
    local canRestocked = 0
    if not carriedOnly then
        local srcByCat = {}
        local function sourcesFor(cat)
            if srcByCat[cat] then return srcByCat[cat] end
            local list = {}
            for _, st2 in ipairs(stores) do
                if (not st2.placedAmmo) and (not st2.compost) and (not st2.cold)
                   and not isPrimaryCont(st2.c) then
                    local items = nil
                    pcall(function() items = st2.c:getItems() end)
                    if items then
                        for i = 0, items:size() - 1 do
                            local it = items:get(i)
                            if it and not isProtected(it) and not isRottenItem(it)
                               and not isLoadoutItem(it) and categoryOf(it) == cat then
                                list[#list+1] = { it = it, from = st2.c }
                            end
                        end
                    end
                end
            end
            srcByCat[cat] = list
            return list
        end
        local cans = {}
        for _, st2 in ipairs(stores) do if st2.placedAmmo then cans[#cans+1] = st2 end end
        table.sort(cans, function(a, b)
            local fa, fb2 = 0, 0
            pcall(function() fa = a.c:getCapacityWeight() end)
            pcall(function() fb2 = b.c:getCapacityWeight() end)
            return safeNum(fa, 0) > safeNum(fb2, 0)
        end)
        for _, st2 in ipairs(cans) do
            local cat = st2.placedCat or "Ammo"
            if not (anyCarried and not activeCats[cat]) then
                for _, rec in ipairs(sourcesFor(cat)) do
                    if rec.it then
                        local fits = false
                        pcall(function()
                            local ok = st2.c:isItemAllowed(rec.it) and st2.c:hasRoomFor(player, rec.it)
                            if ok then
                                local mx, cur, iw = capOf(st2.c, player), 0, 0
                                pcall(function() cur = st2.c:getCapacityWeight() end)
                                pcall(function() iw = rec.it:getActualWeight() end)
                                cur, iw = safeNum(cur, 0), safeNum(iw, 0)
                                if mx and mx > 0 and (cur + iw) > mx + 0.001 then ok = false end
                            end
                            fits = ok
                        end)
                        if fits then
                            local ok2 = pcall(function() st2.c:addItem(rec.it); rec.from:Remove(rec.it) end)
                            if ok2 then
                                freeDirty(st2.c, rec.from)
                                canRestocked = canRestocked + 1
                                touched[st2.c] = true; touched[rec.from] = true
                                rec.it = nil
                            end
                        end
                    end
                end
            end
        end
    end
    moved = moved + canRestocked

    -- one-shot visibility: shows what F9 actually saw and did, so we never guess again.
    if EMPIRE_SORT_DEBUG then
        local tagged = 0
        for _, st in ipairs(stores) do if st.tag then tagged = tagged + 1 end end
        print(string.format("[EmpireSort DIAG] stores=%d tagged=%d planned=%d moved=%d blocked=%d noRoom=%d stuckCold=%d rotten=%d composted=%d floorSorted=%d floorLeft=%d canRestock=%d",
            #stores, tagged, #moves, moved, blocked, noRoom, stuckCold, rottenKept, rottenComposted, floorSorted, floorLeft, canRestocked))
        for _, st in ipairs(stores) do
            local tg = "-"
            if st.tag then local k = {}; for c in pairs(st.tag) do k[#k+1] = c end; tg = table.concat(k, "+") end
            local n = 0; pcall(function() n = st.c:getItems():size() end)
            local w, mx = -1, -1
            pcall(function() w = st.c:getCapacityWeight() end)
            w = safeNum(w, -1)
            mx = capOf(st.c, player)
            print(string.format("[EmpireSort DIAG]   ctype=%s tag=%s items=%d weight=%.1f/%.1f", tostring(st.ctype), tg, n, w, mx))
            -- For a LOCKED/designated container, list items that DON'T belong (foreign), with
            -- their game label + how we classified them. This is how we see WHY (e.g.) an
            -- electrical item is stuck in your Gardening crate: either it's labelled wrong by
            -- its mod (sortedAs=Gardening) or it has no Electronics home to be evicted to.
            if st.designated and st.homeCats then
                local its2 = nil; pcall(function() its2 = st.c:getItems() end)
                local shown = 0
                if its2 then
                    for i = 0, its2:size() - 1 do
                        local it = its2:get(i)
                        local cat = categoryOf(it)
                        if not st.homeCats[cat] and shown < 8 then
                            local nm, dsp = "?", "?"
                            pcall(function() nm = it:getName() end)
                            pcall(function() dsp = it:getDisplayCategory() end)
                            local hasHome = destFor[cat] ~= nil
                            print(string.format("[EmpireSort DIAG]       FOREIGN: %s | label=%s | sortedAs=%s | hasHomeNearby=%s",
                                tostring(nm), tostring(dsp), tostring(cat), tostring(hasHome)))
                            shown = shown + 1
                        end
                    end
                end
            end
        end
    end

    if rottenComposted > 0 then
        HaloTextHelper.addTextWithArrow(player, "Composted " .. rottenComposted .. " ROTTEN food", "[br/]", false, HaloTextHelper.getColorGreen())
    end
    if rottenKept > 0 then
        HaloTextHelper.addTextWithArrow(player, rottenKept .. " rotten food waiting: no compost bin with room in reach", "[br/]", false, HaloTextHelper.getColorRed())
    end
    if floorLeft > 0 then
        HaloTextHelper.addTextWithArrow(player, floorLeft .. " floor items have no shelf yet", "[br/]", false, HaloTextHelper.getColorGreen())
    end

    -- NO-HOME: carried items whose category has no container at all (not tagged, no general
    -- box). This is the usual reason "my logs won't go in" -- there's simply nowhere set for
    -- them. Name the exact category that needs a box instead of failing silently.
    local noHomeN, noHomeList = 0, {}
    for cat, n in pairs(noHomeCat) do noHomeN = noHomeN + n; noHomeList[#noHomeList+1] = (LABELS[cat] or cat) end
    lastNoHome = {}
    for cat, n in pairs(homelessCat) do lastNoHome[cat] = n end   -- the overview window and the one-click fix read this
    for cat, n in pairs(noHomeCat) do if not lastNoHome[cat] then lastNoHome[cat] = n end end
    lastNoHomeVehicle = opts.vehicle
    if noHomeN > 0 then
        table.sort(noHomeList)
        local cats = table.concat(noHomeList, ", ")
        HaloTextHelper.addTextWithArrow(player, noHomeN .. " items have NO home -- tag a box for: " .. cats, "[br/]", false, HaloTextHelper.getColorRed())
        player:Say("Nowhere set for " .. cats .. ". Tag a container for it and sort again.")
    end
    -- items a tagged box does not take, with nowhere else to go: they stay, and the halo names the box to tag
    local strayN, strayList = 0, {}
    for cat, n in pairs(strayNoHome) do strayN = strayN + n; strayList[#strayList + 1] = (LABELS[cat] or cat) end
    if strayN > 0 and not quiet then
        table.sort(strayList)
        HaloTextHelper.addTextWithArrow(player, strayN .. " items don't match their box and have no box of their own -- tag a box for: "
            .. table.concat(strayList, ", "), "[br/]", false, HaloTextHelper.getColorRed())
    end
    -- one click instead of a walk round the base: offer to tag a box for what had no home of its own, stuck or
    -- overflowed (manual sorts only, never the auto chores)
    if not isEmpty(lastNoHome) and not quiet and not opts.noAsk and EmpireSortAll and EmpireSortAll.askNoHome then
        pcall(EmpireSortAll.askNoHome, player)
    end
    if EmpireSortAll and EmpireSortAll.overviewRefresh then pcall(EmpireSortAll.overviewRefresh) end   -- an open Storage overview shows the new fill

    -- OVERFLOW: deposits that landed in a NON-matching tagged box because their proper
    -- home was full/missing. They self-heal on later sorts once space opens.
    if overflowN > 0 then
        HaloTextHelper.addTextWithArrow(player, overflowN .. " items OVERFLOWED into spare boxes (will re-file when homes free up)", "[br/]", false, HaloTextHelper.getColorWhite())
    end

    -- FULL-SHELVES: items that HAVE a home category but every eligible container is
    -- full. Was silently counted before -- items just stayed in the truck/inventory
    -- with no explanation ("transfer didn't work"). Now it names the categories.
    if noRoom > 0 then
        local nrList = {}
        for cat in pairs(noRoomCat) do nrList[#nrList+1] = (LABELS[cat] or cat) end
        table.sort(nrList)
        HaloTextHelper.addTextWithArrow(player, noRoom .. " items: every shelf FULL for " .. table.concat(nrList, ", "), "[br/]", false, HaloTextHelper.getColorRed())
    end

    -- VEHICLE UNLOAD REPORT: count what actually stayed in the vehicle and say so,
    -- instead of leaving cargo behind silently. Bag shells with contents are skipped
    -- (left by design -- their contents sort out; the bag files once empty).
    if opts.vehicle then
        local leftN = 0
        pcall(function()
            for _, vc in ipairs(vehicleStorageContainers(opts.vehicle)) do
                local its = vc:getItems()
                for i = 0, its:size() - 1 do
                    local it = its:get(i)
                    local skip = false
                    if instanceof(it, "InventoryContainer") then
                        local empty = true
                        pcall(function() empty = it:getInventory():getItems():isEmpty() end)
                        if not empty then skip = true end
                    end
                    if (not skip) and not isProtected(it) and not isLoadoutItem(it) then leftN = leftN + 1 end
                end
            end
        end)
        if leftN > 0 then
            HaloTextHelper.addTextWithArrow(player, leftN .. " items STILL IN VEHICLE (reasons above)", "[br/]", false, HaloTextHelper.getColorRed())
            player:Say(leftN .. " items stayed in the vehicle -- no home set, or every home shelf is full.")
        else
            HaloTextHelper.addTextWithArrow(player, "Vehicle fully unloaded", "[br/]", false, HaloTextHelper.getColorGreen())
        end
    end

    if moved > 0 then
        HaloTextHelper.addTextWithArrow(player, "SORTED " .. moved .. " items -> " .. contN .. " containers", "[br/]", false, HaloTextHelper.getColorGreen())
        if breakdown ~= "" then player:Say("Sorted: " .. breakdown .. ".")
        else player:Say("Sorted " .. moved .. " items.") end
        if blocked > 0 then
            HaloTextHelper.addTextWithArrow(player, blocked .. " couldn't fit - tagged container FULL", "[br/]", false, HaloTextHelper.getColorRed())
        end
        if stuckCold > 0 then
            HaloTextHelper.addTextWithArrow(player, stuckCold .. " non-food stuck in cold - needs a shelf", "[br/]", false, HaloTextHelper.getColorRed())
        end
    elseif blocked > 0 then
        HaloTextHelper.addTextWithArrow(player, "Tagged storage FULL - " .. blocked .. " items can't fit", "[br/]", false, HaloTextHelper.getColorRed())
        player:Say("Your tagged container's full -- " .. blocked .. " items won't fit. Tag a bigger or 2nd container and F9.")
    elseif stuckCold > 0 then
        HaloTextHelper.addTextWithArrow(player, stuckCold .. " non-food stuck in fridge/freezer - tag a shelf for it", "[br/]", false, HaloTextHelper.getColorRed())
        player:Say("Non-food's stuck in the cold with no shelf to take it. Tag a crate and F9 again.")
    elseif rottenKept > 0 then
        player:Say(rottenKept .. " rotten item(s) wait in their box: no compost bin with room in reach.")
    elseif not quiet then
        HaloTextHelper.addTextWithArrow(player, "Nothing to move - already sorted", "[br/]", false, HaloTextHelper.getColorGreen())
        player:Say("Storage's already in order.")
    end
end

-- ============================================================
-- CONSOLIDATE DUPLICATES  (F10 / right-click inventory -> "Consolidate Duplicates")
-- Deliberate, separate pass from F9 Smart Sort. Smart Sort respects how you've
-- arranged general shelves; this one INTENTIONALLY overrides that for ONE purpose:
-- gather every instance of the SAME item type into a single container, so you stop
-- finding the same welding rod spread across five shelves. For each item type it
-- finds the eligible container ALREADY holding the most of that type (the natural
-- pile) and pulls the rest toward it, spilling to the next-biggest pile only if the
-- first fills. Respects cold storage (food only), your tagged locks, favourites/equipped.
-- ============================================================
local CONSOLIDATE_MIN_TOTAL = 2   -- ignore types you only own one of -- nothing to merge

local function consolidateTypes(player, bounds)
    if not player then player = getSpecificPlayer(0) end
    if not player then return end

    _catCache = {}
    local stores = collectStorages(player, bounds)
    if #stores == 0 then
        HaloTextHelper.addTextWithArrow(player, "No storage nearby to consolidate", "[br/]", false, HaloTextHelper.getColorRed())
        player:Say("No storage close enough.")
        return
    end

    -- Same home-rules as Smart Sort so consolidation never fights your locks:
    --   cold = food only, tagged = its categories only, affinity furniture = its category.
    for _, st in ipairs(stores) do
        st.cold = false
        if isComposter(st.ctype) then
            -- composter: never a consolidate source OR target. Its rot is mid-composting.
            st.designated, st.homeCats, st.compost = true, { Compost = true }, true
        elseif st.tag then
            st.designated, st.homeCats = true, st.tag
            if st.tag.Compost then st.compost = true end
        elseif isFreezer(st.ctype) then
            st.designated, st.homeCats, st.cold, st.freezer = true, { Frozen = true }, true, true
        elseif isFridge(st.ctype) then
            st.designated, st.homeCats, st.cold = true, { Perishable = true }, true
        elseif st.placedAmmo then
            -- placed containers: same category as Smart Sort. eligible() and the tally
            -- both hard-skip them, so this only keeps them out of the general pool.
            st.designated, st.homeCats = true, { [st.placedCat or "Ammo"] = true }
        else
            local aff = affinityOf(st.ctype)
            if aff then st.designated, st.homeCats = true, { [aff] = true }
            else st.designated = false end
        end
    end

    magsFollowAmmo(stores)

    -- A container may RECEIVE an item of category `cat` only if it's allowed to hold it.
    -- Cold mirrors Smart Sort exactly (freezer=Frozen, fridge=Perishable) so consolidate
    -- never pulls a frozen item out of the freezer that Smart Sort would just put back.
    local function eligible(st, cat)
        if st.compost then return false end   -- compost homes never receive via consolidate
        if st.placedAmmo then return false end -- placed cans are curated: consolidate hands off
        if st.cold then
            if st.freezer then return cat == "Frozen" end
            return cat == "Perishable"
        end
        if st.tag then return tagTakes(st, cat) end
        if st.designated then return st.homeCats and st.homeCats[cat] == true end
        return true   -- plain general shelf: takes anything
    end

    local function fullTypeOf(it)
        local ft = nil
        pcall(function() ft = it:getFullType() end)
        if not ft or ft == "" then pcall(function() ft = it:getType() end) end
        return ft
    end

    -- Tally: for each item type, how many sit in each store + its category + grand total.
    -- ROTTEN and compost-home contents are skipped entirely: a rotten cabbage has the
    -- SAME fullType as a fresh one, so without this guard consolidate merged rot into
    -- the fresh-food pile (and dragged it back out of the composter).
    local typeData = {}        -- ft -> { cat=, total=, perCont = { [st] = n } }
    for _, st in ipairs(stores) do
        if not st.compost and not st.placedAmmo then
        local items = st.c:getItems()
        for i = 0, items:size() - 1 do
            local it = items:get(i)
            if not isProtected(it) and not isRottenItem(it) then
                local ft = fullTypeOf(it)
                if ft then
                    local d = typeData[ft]
                    if not d then d = { cat = categoryOf(it), total = 0, perCont = {} }; typeData[ft] = d end
                    d.perCont[st] = (d.perCont[st] or 0) + 1
                    d.total = d.total + 1
                end
            end
        end
        end -- close compost-source skip
    end

    -- Pick each type's ANCHOR = where every copy of that type merges.
    -- STABLE ANCHOR: the best home (see anchorScore) > biggest pile.
    -- The flat "biggest pile wins" rule flip-flopped between runs as piles shifted,
    -- which reshuffled the same items every sort. The tier bonuses dwarf any count,
    -- so the anchor stays put once you've tagged/marked a home.
    -- (Fall back to any eligible store if every current holder is ineligible -- e.g. a
    -- non-food item currently trapped only in a fridge.)
    -- (1 Dec 2026) The order is the one Smart Sort's pulls (1c/1d) move copies up by, so the two never fight: a main
    -- fridge / freezer first, then boxes tagged for the kind from the narrowest tag (an Ammo box before All weapons;
    -- main first at the same width), then a plain fridge / freezer, then any other box (main first). Copies only ever
    -- merge UP this order. (Before, a main box beat a narrower one, so consolidate pulled rounds back out of the Ammo
    -- box that the sort had just filled.)
    local function anchorScore(st, cat, n)
        local pri = isPrimaryCont(st.c) == true
        local r = tagRank(st, cat)
        local class, sub
        if r then class, sub = 2, -2 * r + (pri and 1 or 0)
        elseif (not st.tag) and st.cold and cat == (st.freezer and "Frozen" or "Perishable") then class, sub = pri and 3 or 1, 0
        else class, sub = 0, pri and 1 or 0 end
        return class * 1e12 + sub * 1e6 + n
    end
    for ft, d in pairs(typeData) do
        local best, bestScore = nil, -math.huge
        for st, n in pairs(d.perCont) do
            if eligible(st, d.cat) then
                local score = anchorScore(st, d.cat, n)
                if score > bestScore then best, bestScore = st, score end
            end
        end
        if not best then
            for _, st in ipairs(stores) do
                if eligible(st, d.cat) then best = st; break end
            end
        end
        d.anchor = best
    end

    -- move helper: first store in `cands` with room takes it (never back into `fromC`).
    local moved, touched, typesDone, noRoom = 0, {}, {}, 0
    local function placeInto(it, fromC, cands)
        for _, st in ipairs(cands) do
            local dest = st.c
            if dest ~= fromC then
                local fits = false
                pcall(function()
                    local ok = dest:isItemAllowed(it) and dest:hasRoomFor(player, it)
                    -- OVERFILL GUARD (same as Smart Sort): hasRoomFor can report room past
                    -- the weight cap. Overstuffing the anchor here made the next sort's
                    -- shed pass pull items straight back out -- an every-press churn loop.
                    -- Uses EFFECTIVE (trait-adjusted) capacity, same as vanilla transfers.
                    if ok then
                        local mx, cur, iw = capOf(dest, player), 0, 0
                        pcall(function() cur = dest:getCapacityWeight() end)
                        pcall(function() iw = it:getActualWeight() end)
                        cur, iw = safeNum(cur, 0), safeNum(iw, 0)
                        if mx and mx > 0 and (cur + (iw or 0)) > mx + 0.001 then ok = false end
                    end
                    fits = ok
                end)
                if fits then
                    local ok = pcall(function() dest:addItem(it); fromC:Remove(it) end)
                    if ok then touched[dest] = true; touched[fromC] = true; return true end
                end
            end
        end
        return false
    end

    for ft, d in pairs(typeData) do
        if d.anchor and d.total >= CONSOLIDATE_MIN_TOTAL then
            -- ANCHOR-ONLY: items merge INTO the anchor or stay put. The old "spill to
            -- the next-biggest holder" moved items SIDEWAYS between piles when the
            -- anchor was full -- motion with zero merging, i.e. pure shuffle noise.
            local cands = { d.anchor }

            -- pull every instance that ISN'T already in the anchor toward it
            local didType = false
            for st in pairs(d.perCont) do
                if st ~= d.anchor then
                    local items = st.c:getItems()
                    local snap = {}
                    for i = 0, items:size() - 1 do
                        local it = items:get(i)
                        if fullTypeOf(it) == ft and not isProtected(it) and not isRottenItem(it) then snap[#snap+1] = it end
                    end
                    for _, it in ipairs(snap) do
                        if placeInto(it, st.c, cands) then moved = moved + 1; didType = true
                        else noRoom = noRoom + 1 end
                    end
                end
            end
            if didType then typesDone[ft] = true end
        end
    end

    local contN = 0
    for c in pairs(touched) do
        contN = contN + 1
        pcall(function() c:setDrawDirty(true) end)
        -- refresh the WORLD graphic the same way the game does on a manual transfer:
        -- ItemPicker.updateOverlaySprite on the container's parent object. Without this a
        -- shelf/fridge the sort just filled still renders EMPTY, so you can't tell which
        -- containers actually hold anything. setDrawDirty alone does not swap the sprite.
        pcall(function()
            local par = c:getParent()
            if par and ItemPicker and ItemPicker.updateOverlaySprite then
                ItemPicker.updateOverlaySprite(par)
            end
        end)
    end
    local typeN = 0; for _ in pairs(typesDone) do typeN = typeN + 1 end

    if EMPIRE_SORT_DEBUG then
        local seen = 0; for _ in pairs(typeData) do seen = seen + 1 end
        print(string.format("[EmpireConsolidate DIAG] stores=%d types=%d consolidated=%d itemsMoved=%d noRoom=%d containersTouched=%d",
            #stores, seen, typeN, moved, noRoom, contN))
    end

    if moved > 0 then
        HaloTextHelper.addTextWithArrow(player, "CONSOLIDATED " .. typeN .. " item types (" .. moved .. " moved)", "[br/]", false, HaloTextHelper.getColorGreen())
        player:Say("Merged " .. moved .. " duplicates into " .. typeN .. " home piles.")
        if noRoom > 0 then
            HaloTextHelper.addTextWithArrow(player, noRoom .. " couldn't fit - home pile FULL", "[br/]", false, HaloTextHelper.getColorRed())
        end
    elseif noRoom > 0 then
        HaloTextHelper.addTextWithArrow(player, "Home piles FULL - " .. noRoom .. " items couldn't merge", "[br/]", false, HaloTextHelper.getColorRed())
        player:Say("No room to merge -- the target shelves are full.")
    else
        HaloTextHelper.addTextWithArrow(player, "Already consolidated - nothing to merge", "[br/]", false, HaloTextHelper.getColorGreen())
        player:Say("Every item type's already in one place.")
    end
end

-- ============================================================
-- Tagging: right-click a storage in the world -> "Empire Storage"
-- ============================================================
-- Each leaf is a single category key. The menu TOGGLES it on/off for the container, so
-- one box can hold several categories at once (multi-select).
local TAG_GROUPS = {
    { "Food & drink", { "Perishable", "Frozen", "DryFood", "Cooking", "Water", "Drinks", "Alcohol", "Compost" } },
    { "Weapons", { "Gun", "Weapon", "Ammo", "Mags", "AmmoVehicle", "GunParts", "Explosives", "Armor" } },
    { "Medical", { "Medical" } },
    { "Building & crafting", { "Building", "Textiles", "Smithing", "Chemicals", "Materials" } },
    { "Tools & tech", { "Tools", "VehicleParts", "Electronics", "Light" } },
    { "Outdoors", { "Gardening", "Fishing", "Trapping", "Camping", "Animals", "AnimalParts" } },
    { "Clothing & bags", { "Clothing", "Accessory", "Bags" } },
    { "Home & books", { "Books", "SkillBooks", "Entertainment", "Household", "Furniture", "Misc" } },
}

local function onClearTag(playerNum, obj)
    pcall(function()
        writeTag(obj, nil)
        _ss_cache = nil                                   -- the scan cache holds the old tags
        local p = getSpecificPlayer(playerNum)
        if p then pcall(function() HaloTextHelper.addBadText(p, "Lock cleared -- takes anything") end) end
    end)
end

local PRETTY = {
    Perishable="Fresh food", Frozen="Freezer", DryFood="Dry food", Water="Water", Drinks="Soft drinks",
    Alcohol="Alcohol", Cooking="Cooking", Compost="Compost bin",
    Gun="Guns", Weapon="Melee", Ammo="Ammo", Mags="Gun mags", AmmoVehicle="Vehicle ammo", GunParts="Gun parts", Explosives="Explosives",
    Armor="Armour",
    Medical="Medical", Tools="Tools", VehicleParts="Car parts", Materials="Any material",
    Building="Building materials", Textiles="Leather & fabric", Smithing="Smithing & pottery",
    Chemicals="Chemicals", Electronics="Electronics", Light="Lights", Gardening="Gardening",
    Fishing="Fishing", Trapping="Trapping", Camping="Camping", Animals="Animals", AnimalParts="Animal parts",
    Books="Books", SkillBooks="Skill books",
    Entertainment="Entertainment", Clothing="Clothing", Accessory="Accessories", Bags="Bags",
    Furniture="Furniture", Household="Household", Misc="Misc",
}
-- A group that is entirely on reads "All weapons" instead of seven names (King, 28 Nov 2026: tagging a
-- box for weapons took opening Weapons, then clicking each of its seven sub-categories).
local function prettyTags(set)
    local names, covered = {}, {}
    for _, g in ipairs(TAG_GROUPS) do
        local all = #g[2] > 1
        for _, cat in ipairs(g[2]) do if not set[cat] then all = false; break end end
        if all then
            names[#names+1] = "All " .. g[1]:lower()
            for _, cat in ipairs(g[2]) do covered[cat] = true end
        end
    end
    for cat in pairs(set) do if not covered[cat] then names[#names+1] = PRETTY[cat] or cat end end
    table.sort(names)
    return table.concat(names, ", ")
end

-- MULTI-SELECT: toggle ONE category on/off for this container, keeping the rest. A box
-- with several categories takes items for ALL of them.
local function onToggleTag(playerNum, obj, cat)
    -- whole body guarded: a tagging action must NEVER throw to the context menu (that pops
    -- an error overlay + spams console). Persist the tag FIRST, then best-effort feedback.
    pcall(function()
        local set = readTagSet(obj) or {}
        if set[cat] then set[cat] = nil else set[cat] = true end
        local parts = {}
        for c in pairs(set) do parts[#parts+1] = c end
        table.sort(parts)
        writeTag(obj, table.concat(parts, ","))           -- PERSIST -- the part that matters
        _ss_cache = nil                                   -- the scan cache holds the old tags
        local p = getSpecificPlayer(playerNum)
        if not p then return end
        local added = set[cat] ~= nil
        local msg
        if isEmpty(set) then msg = "Lock cleared -- takes anything now"
        else msg = (added and "+ " or "- ") .. (PRETTY[cat] or cat) .. "  ->  " .. prettyTags(set) end
        -- addGoodText/addBadText are the simple 2-arg halos (no nil-prone color lookups)
        pcall(function() if added then HaloTextHelper.addGoodText(p, msg) else HaloTextHelper.addBadText(p, msg) end end)
        pcall(function() p:Say(isEmpty(set) and "Unlocked -- takes anything now." or ("Holds: " .. prettyTags(set) .. ".")) end)
    end)
end

-- ONE CLICK FOR A WHOLE GROUP: every category of the group on, or, when they are all already on, all off.
-- The tag stays a plain set of leaf categories, so the sorter itself needs no change.
local function toggleGroupSet(c, group)
    local set = readTagSet(c) or {}
    local all = true
    for _, cat in ipairs(group[2]) do if not set[cat] then all = false; break end end
    for _, cat in ipairs(group[2]) do set[cat] = (not all) or nil end
    local parts = {}
    for cat in pairs(set) do parts[#parts+1] = cat end
    table.sort(parts)
    writeTag(c, table.concat(parts, ","))                 -- PERSIST first, feedback after
    _ss_cache = nil                                       -- the scan cache holds the old tags
    return set, all
end

local function onToggleGroup(playerNum, obj, group)
    pcall(function()
        local set, all = toggleGroupSet(obj, group)
        local p = getSpecificPlayer(playerNum)
        if not p then return end
        local msg
        if isEmpty(set) then msg = "Lock cleared -- takes anything now"
        else msg = (all and "- All " or "+ All ") .. group[1]:lower() .. "  ->  " .. prettyTags(set) end
        pcall(function() if all then HaloTextHelper.addBadText(p, msg) else HaloTextHelper.addGoodText(p, msg) end end)
        pcall(function() p:Say(isEmpty(set) and "Unlocked -- takes anything now." or ("Holds: " .. prettyTags(set) .. ".")) end)
    end)
end

-- PRIMARY toggle: "fill this one first". The armoury cabinet is PRIMARY Ammo/Guns;
-- the basement crates hold the same tags un-marked, so they only take the overflow.
local function onTogglePrimary(playerNum, cont)
    pcall(function()
        local on = not isPrimaryCont(cont)
        writePrimary(cont, on)
        local p = getSpecificPlayer(playerNum)
        if not p then return end
        local msg = on and "PRIMARY -- fills first; others take overflow" or "Primary off -- normal fill order"
        pcall(function() if on then HaloTextHelper.addGoodText(p, msg) else HaloTextHelper.addBadText(p, msg) end end)
    end)
end

-- right-click your vehicle while base storage is in range -> one-click transfer its loot
-- into the base, sorted. Only the vehicle you're at is touched -- never a global sweep.
-- How many tiles from ANY painted base tile a vehicle may be parked and still unload to
-- base. The semi never fits indoors, so we dock by proximity instead of "park inside".
local DOCK_RADIUS = 8

-- depositOnly (the auto-unload at the dock): file the truck's load into homes and stop there, no base-wide
-- tidy or consolidate on every parking. The right-click keeps the full sort; its consolidate pass covers the
-- base, not the street around the truck you stand beside.
local function onTransferVehicleToBase(player, veh, itemFilter, depositOnly)
    if not player or not veh then return end
    pcall(function() smartSort(player, { vehicle = veh, itemFilter = itemFilter, carriedOnly = depositOnly == true }) end)
    if not depositOnly then pcall(function() consolidateTypes(player, baseBounds()) end) end
    if EmpireBaseCache and EmpireBaseCache.invalidate then EmpireBaseCache.invalidate() end
end

local function onFillWorldObjectContextMenu(playerNum, context, worldobjects, test)
    if test then return end

    -- VEHICLE: offer "Transfer loot to base" when you're AT a vehicle that's docked within
    -- DOCK_RADIUS tiles of the base. getVehicleToInteractWith = the vehicle you're in or the
    -- useable one beside you -- so it targets exactly that one vehicle.
    do
        local player = getSpecificPlayer(playerNum)
        if player and ISVehicleMenu and ISVehicleMenu.getVehicleToInteractWith then
            local veh = nil
            pcall(function() veh = ISVehicleMenu.getVehicleToInteractWith(player) end)
            if veh and #vehicleStorageContainers(veh) > 0 then
                -- DOCK MODEL: show the transfer when the truck is parked within DOCK_RADIUS
                -- tiles of ANY painted base tile. No need to stand in the base or fit the
                -- vehicle inside it (the semi never will) -- unload pulls into base storage.
                local nearBase = false
                pcall(function()
                    nearBase = (EmpireBases and EmpireBases.vehicleNearBase
                                and EmpireBases.vehicleNearBase(veh, DOCK_RADIUS)) or false
                end)
                if nearBase then
                    context:addOption("Empire: Transfer loot to base", player, onTransferVehicleToBase, veh)
                end
            end
        end
    end

    local owner, ownerC = nil, nil
    for _, o in ipairs(worldobjects) do
        local c = nil
        pcall(function() c = o:getContainer() end)
        if c then owner = o; ownerC = c; break end
    end
    if not owner then return end

    -- canonical tag holder = the container's parent: the SAME object the sorter reads,
    -- so a lock set here is always seen by F9 (incl. vehicles / RV interiors).
    local holder = owner
    pcall(function() local pa = ownerC:getParent(); if pa then holder = pa end end)

    syncMoved(ownerC)
    local current = readTagSet(ownerC)
    local label = current and ("Empire Storage (" .. prettyTags(current) .. ")") or "Empire Storage"

    local main = context:addOption(label, nil, nil)
    local root = ISContextMenu:getNew(context)
    context:addSubMenu(main, root)

    -- always-visible status line so you can SEE what a container is locked to
    local statusTxt = current and ("Currently: " .. prettyTags(current)) or "Currently: not locked"
    local statusOpt = root:addOption(statusTxt, nil, nil)
    statusOpt.notAvailable = true

    -- PRIMARY toggle right under the status line -- visible state, one click.
    local priMark = isPrimaryCont(ownerC) and "[x] " or "[ ] "
    root:addOption(priMark .. "PRIMARY - fill this one first", playerNum, onTogglePrimary, ownerC)

    -- one row per group (King, 29 Nov 2026: "make the base first layer able to be clicked or hovered on for detail
    -- parts"): CLICK the row = tag the box for the whole group, HOVER it = its single kinds. Vanilla's context menu
    -- calls a row's onSelect on click and opens its submenu on hover (ISContextMenu:onMouseUp), so one row does
    -- both and the old "Pick exact categories..." layer is gone. [x] all on, [-] some on, [ ] none.
    for _, group in ipairs(TAG_GROUPS) do
      if #group[2] == 1 then
        local cat = group[2][1]
        root:addOption(((current and current[cat]) and "[x] " or "[ ] ") .. (PRETTY[cat] or cat), playerNum, onToggleTag, ownerC, cat)
      else
        local on = 0
        for _, cat in ipairs(group[2]) do if current and current[cat] then on = on + 1 end end
        local mark = (on == #group[2]) and "[x] " or (on > 0 and "[-] " or "[ ] ")
        local gopt = root:addOption(mark .. "All " .. group[1]:lower(), playerNum, onToggleGroup, ownerC, group)
        local gsub = ISContextMenu:getNew(root)
        root:addSubMenu(gopt, gsub)
        for _, cat in ipairs(group[2]) do
            local leafMark = (current and current[cat]) and "[x] " or "[ ] "
            gsub:addOption(leafMark .. (PRETTY[cat] or cat), playerNum, onToggleTag, ownerC, cat)
        end
      end
    end
    if current then root:addOption("-- Clear all --", playerNum, onClearTag, ownerC) end
end
Events.OnFillWorldObjectContextMenu.Add(function(playerNum, context, worldobjects, test)
    local __t0 = getTimestampMs()
    onFillWorldObjectContextMenu(playerNum, context, worldobjects, test)
    local __dt = getTimestampMs() - __t0
    if EMPIRE_DEBUG_ON == true and __dt >= 1 then print("[EMPIRE-DEBUG]   H EmpireSortAll: " .. __dt .. "ms") end
end)

-- ---- right-click inventory option ----
local function onToggleKeepBag(playerObj, bagItem)
    local md = bagItem:getModData()
    md.empireKeepBag = not (md.empireKeepBag == true)
    pcall(function()
        local on = md.empireKeepBag == true
        local msg = on and "Keep bag ON -- contents won't be sorted" or "Keep bag OFF -- contents will sort again"
        local col = on and HaloTextHelper.getColorGreen() or HaloTextHelper.getColorRed()
        HaloTextHelper.addTextWithArrow(playerObj, msg, "[br/]", false, col)
    end)
end

local function onFillInventoryObjectContextMenu(player, context, items)
    local playerObj = player
    if type(player) == "number" then playerObj = getSpecificPlayer(player) end
    if not playerObj then return end
    -- (Smart Sort / Consolidate removed from the item right-click menu to keep it clean --
    --  use the Numpad3 / Numpad4 keys for those.)
    -- if a bag is right-clicked, offer a one-click "keep this bag" toggle (loadout bag)
    local it = items and items[1]
    if it and type(it) == "table" and it.items then it = it.items[1] end
    if it and instanceof(it, "InventoryContainer") then
        local kept = false
        pcall(function() local md = it:getModData(); kept = md and md.empireKeepBag == true end)
        local label = kept and "Empire: Stop keeping this bag" or "Empire: Keep this bag (don't sort its contents)"
        context:addOption(label, playerObj, onToggleKeepBag, it)
    end
end
Events.OnFillInventoryObjectContextMenu.Add(onFillInventoryObjectContextMenu)

-- ============================================================
-- REORGANIZE THE BASE (King, 30 Nov 2026: "in the menu we could have a big sort like reorganize everything and same
-- itesm together... beacuse right now lets say just pressing 3 doesnt put all the same itesm together")
-- ============================================================
-- Why Numpad 3 leaves copies apart: its consolidate only merges a kind INTO the box that already holds most of it,
-- and when that box is full the rest stay where they are ("Home piles FULL"); deposits also spread across every box
-- of a category, emptiest first. Neither ever moves other things out to make room.
-- This is the deliberate, heavier pass, done the way the big "sort everything" buttons work (a quick stack to
-- nearby chests puts an item where that item already is; a chest Organize button; an area sort):
-- plan the whole base first, then move.
--   PLAN  every item in the base's boxes is laid out again: each kind goes WHOLE into one home box when one has room
--         (the box already holding most of that kind first, so a tidy base barely moves), else it fills its homes in
--         order. Homes per category, in order: boxes tagged for it, the narrowest tag first (an Ammo box, then All
--         weapons; PRIMARY first within the same width, see tagRank), boxes tagged "Any material",
--         fridges / freezers / type boxes, the other cold box (a freezer takes fridge food when the fridge is full,
--         as Numpad 3 does), then untagged boxes (a room that suits the category first). Categories
--         are laid out in the storage menu's order, so untagged boxes fill category by category, not mixed.
--   KEEPS what Numpad 3 keeps: favourites, equipped, keys, rotten food (the composter's), compost bins, placed cans,
--         NPC Crew job crates and every box F9 skips. Cold boxes only take their food. Capacity is the real
--         (trait-adjusted) cap. A kind with no room anywhere stays where it is.
--   MOVE  in slices of REORG_PER_TICK moves a tick (no long freeze on a big base): a move into a box that is still
--         full waits on that box and goes again the moment something leaves it. When nothing can go (two full boxes
--         swapping kinds), one waiting copy is set down in a box with room, the way you would put it on a free shelf,
--         and carried on from there (1 Dec 2026, see reorgStep). Weights are the game's own (reorgWeight).
-- One reorganize at a time; it says when it starts and what it did.
-- The game's table.sort is a recursive quicksort (stdlib.lua: first element as pivot, the left part recurses). A long list
-- where most keys tie and the rest is already in order recurses once per item and overflows the Lua stack (King's
-- console, 30 Nov: Base storage Take on hundreds of planks). "Most held first, then list order" over a big base's boxes
-- and "copies already here first, lightest first" over thousands of one kind are that shape, so the reorganizer sorts
-- with this loop-based merge sort, which also keeps ties in their order.
local function reorgSort(t, lt)
    local n = #t
    if n < 2 then return t end
    local src, dst, width = t, {}, 1
    while width < n do
        local i = 1
        while i <= n do
            local mid = math.min(i + width, n + 1)
            local hi = math.min(i + 2 * width, n + 1)
            local a, b, k = i, mid, i
            while a < mid and b < hi do
                if lt(src[b], src[a]) then dst[k] = src[b]; b = b + 1 else dst[k] = src[a]; a = a + 1 end
                k = k + 1
            end
            while a < mid do dst[k] = src[a]; a = a + 1; k = k + 1 end
            while b < hi do dst[k] = src[b]; b = b + 1; k = k + 1 end
            i = hi
        end
        src, dst = dst, src
        width = width * 2
    end
    if src ~= t then for k = 1, n do t[k] = src[k] end end
    return t
end

local REORG_PER_TICK = 200
-- What an item adds to a box's weight, the way the game counts it (1 Dec 2026, from the 42.22.2 jar):
-- ItemContainer.getCapacityWeight -> getContentsWeight sums InventoryItem.getUnequippedWeight, which is getActualWeight
-- PLUS the rounds loaded in a gun or magazine and the liquid in a bottle or can. getActualWeight alone left those out,
-- so the plan filled boxes past what the game lets in and those moves could never land (King's console: 1,641 and
-- 1,801 items stuck).
local function reorgWeight(it)
    local w = nil
    pcall(function() w = it:getUnequippedWeight() end)
    if type(w) ~= "number" then pcall(function() w = it:getActualWeight() end) end
    return safeNum(w, 0)
end
local reorgJob = nil

local function reorgCatOrder()
    local order, seen = {}, {}
    for _, g in ipairs(TAG_GROUPS) do
        for _, cat in ipairs(g[2]) do if not seen[cat] then seen[cat] = true; order[#order + 1] = cat end end
    end
    return order, seen
end

local function planReorganize(player, stores)
    _catCache = {}
    local usable = {}
    for _, st in ipairs(stores) do
        st.cold, st.freezer = false, false
        if isComposter(st.ctype) or (st.tag and st.tag.Compost) or st.placedAmmo then
            st.skip = true
        elseif st.tag then
            st.designated, st.homeCats = true, st.tag
        elseif isFreezer(st.ctype) then
            st.designated, st.homeCats, st.cold, st.freezer = true, { Frozen = true }, true, true
        elseif isFridge(st.ctype) then
            st.designated, st.homeCats, st.cold = true, { Perishable = true }, true
        else
            local aff = affinityOf(st.ctype)
            if aff then st.designated, st.homeCats = true, { [aff] = true }
            else st.designated, st.homeCats = false, nil; st.roomCats = roomCatsOf(st.c) end
        end
        if not st.skip then
            st.cap = capOf(st.c, player)
            if st.cap and st.cap > 0 then usable[#usable + 1] = st end
        end
    end
    magsFollowAmmo(usable)

    -- what moves and what stays: kinds by category, and the weight each box keeps no matter what
    local kinds, fixedW, nItems = {}, {}, 0
    for _, st in ipairs(usable) do
        fixedW[st] = 0
        local items = nil
        pcall(function() items = st.c:getItems() end)
        if items then
            for i = 0, items:size() - 1 do
                local it = items:get(i)
                local w = reorgWeight(it)
                local ft = nil; pcall(function() ft = it:getFullType() end)
                if (not ft) or isProtected(it) or isRottenItem(it)
                    or (EmpireSortConfig and EmpireSortConfig.isNeverMove and EmpireSortConfig.isNeverMove(it)) then
                    fixedW[st] = fixedW[st] + w
                else
                    local k = kinds[ft]
                    if not k then k = { ft = ft, cat = categoryOf(it), items = {}, w = 0, held = {} }; kinds[ft] = k end
                    k.items[#k.items + 1] = { it = it, from = st, w = w }
                    k.w = k.w + w
                    k.held[st] = (k.held[st] or 0) + 1
                    nItems = nItems + 1
                end
            end
        end
    end

    local load = {}
    for _, st in ipairs(usable) do load[st] = fixedW[st] end
    local function room(st) return st.cap - load[st] end

    -- homes for a category, as tiers in order (see the header). A kind only drops to a later tier when no box
    -- of an earlier tier has room, so the box already holding most of it wins only inside its own tier
    -- (apples in a bedroom shelf still go to the fridge).
    local homesCache = {}
    local function homesFor(cat)
        if homesCache[cat] then return homesCache[cat] end
        local wide, designated, coldBack, general, generalRoom = {}, {}, {}, {}, {}
        local byRank, ranks = {}, {}   -- tagged homes by width (tagRank): one tier per width, narrowest first
        for _, st in ipairs(usable) do
            if st.tag then
                if tagTakes(st, cat) then
                    if st.tagWide and st.tagWide[cat] then wide[#wide + 1] = st
                    else
                        local r = tagRank(st, cat)
                        local g = byRank[r]
                        if not g then g = { pri = {}, rest = {} }; byRank[r] = g; ranks[#ranks + 1] = r end
                        if isPrimaryCont(st.c) then g.pri[#g.pri + 1] = st else g.rest[#g.rest + 1] = st end
                    end
                end
            elseif st.designated then
                if st.homeCats and st.homeCats[cat] then designated[#designated + 1] = st
                -- the sorter's cold fallback: a freezer takes fridge food and a fridge frozen food, before any shelf
                elseif st.cold and cat == (st.freezer and "Perishable" or "Frozen") then coldBack[#coldBack + 1] = st end
            else
                if st.roomCats and st.roomCats[cat] then generalRoom[#generalRoom + 1] = st else general[#general + 1] = st end
            end
        end
        for _, st in ipairs(general) do generalRoom[#generalRoom + 1] = st end
        local tiers = {}
        reorgSort(ranks, function(a, b) return a < b end)
        for _, r in ipairs(ranks) do
            local g = byRank[r]
            for _, st in ipairs(g.rest) do g.pri[#g.pri + 1] = st end   -- PRIMARY first within the same width
            tiers[#tiers + 1] = g.pri
        end
        for _, l in ipairs({ wide, designated, coldBack, generalRoom }) do if #l > 0 then tiers[#tiers + 1] = l end end
        homesCache[cat] = tiers
        return tiers
    end

    local allowedMemo = {}
    local function allows(st, k)
        local m = allowedMemo[st]
        if not m then m = {}; allowedMemo[st] = m end
        local v = m[k.ft]
        if v == nil then
            v = true
            pcall(function() v = st.c:isItemAllowed(k.items[1].it) and true or false end)
            m[k.ft] = v
        end
        return v
    end

    -- lay out: categories in menu order, kinds heaviest first within a category (fewer split kinds)
    local order, known = reorgCatOrder()
    local byCat = {}
    for _, k in pairs(kinds) do
        local l = byCat[k.cat]; if not l then l = {}; byCat[k.cat] = l end
        l[#l + 1] = k
    end
    local extra = {}
    for cat in pairs(byCat) do if not known[cat] then extra[#extra + 1] = cat end end
    table.sort(extra)
    for _, cat in ipairs(extra) do order[#order + 1] = cat end

    local moves, stay, split, homeless, splitKinds = {}, 0, 0, 0, {}
    for _, cat in ipairs(order) do
        local list = byCat[cat]
        if list then
            reorgSort(list, function(a, b) if a.w ~= b.w then return a.w > b.w end return a.ft < b.ft end)
            local tiers = homesFor(cat)
            for _, k in ipairs(list) do
              if #tiers == 0 then
                -- every box is tagged and none takes this category: it stays where it is
                for _, e in ipairs(k.items) do load[e.from] = load[e.from] + e.w end
                homeless = homeless + #k.items
              else
                -- whole kind into one box: the first tier with room; inside it, the box already holding most of it
                local target = nil
                for _, tier in ipairs(tiers) do
                    local best, bestN, first = nil, 0, nil
                    for _, st in ipairs(tier) do
                        if allows(st, k) and room(st) >= k.w - 0.001 then
                            first = first or st
                            local n = k.held[st] or 0
                            if n > bestN then best, bestN = st, n end
                        end
                    end
                    target = best or first
                    if target then break end
                end
                if target then
                    load[target] = load[target] + k.w
                    for _, e in ipairs(k.items) do
                        if e.from ~= target then moves[#moves + 1] = { it = e.it, from = e.from, to = target, w = e.w, ft = k.ft } end
                    end
                else
                    -- no single box has room: fill its homes in tier order (holders first inside a tier, so copies
                    -- already in place stay), item by item; what fits nowhere stays where it is
                    local dests = {}
                    for _, tier in ipairs(tiers) do
                        local t = {}
                        for i, st in ipairs(tier) do if allows(st, k) then t[#t + 1] = { st = st, n = k.held[st] or 0, i = i } end end
                        reorgSort(t, function(x, y) if x.n ~= y.n then return x.n > y.n end return x.i < y.i end)
                        for _, d in ipairs(t) do dests[#dests + 1] = d.st end
                    end
                    local left = {}
                    for _, e in ipairs(k.items) do left[#left + 1] = e end
                    local used = 0
                    for _, st in ipairs(dests) do
                        if #left == 0 then break end
                        -- copies already in this box first (they don't move), then the rest
                        reorgSort(left, function(x, y)
                            local xa, ya = x.from == st and 0 or 1, y.from == st and 0 or 1
                            if xa ~= ya then return xa < ya end
                            return x.w < y.w
                        end)
                        local rest, took = {}, false
                        for _, e in ipairs(left) do
                            if room(st) >= e.w - 0.001 then
                                load[st] = load[st] + e.w
                                took = true
                                if e.from ~= st then moves[#moves + 1] = { it = e.it, from = e.from, to = st, w = e.w, ft = k.ft } end
                            else
                                rest[#rest + 1] = e
                            end
                        end
                        if took then used = used + 1 end
                        left = rest
                    end
                    for _, e in ipairs(left) do
                        load[e.from] = load[e.from] + e.w   -- it stays, and keeps its weight where it is
                        stay = stay + 1
                    end
                    if used > 1 or #left > 0 then split = split + 1; splitKinds[k.ft] = true end
                end
              end
            end
        end
    end
    local nKinds = 0; for _ in pairs(kinds) do nKinds = nKinds + 1 end
    return { moves = moves, items = nItems, kinds = nKinds, stay = stay, split = split, homeless = homeless,
             splitKinds = splitKinds, finalLoad = load,
             boxes = #usable, stores = usable }
end

-- same fit test as the sorter: allowed, vanilla room, and never past the effective (trait-adjusted) cap
local function reorgFits(job, st, it, w)
    local fits = false
    pcall(function()
        local ok = st.c:isItemAllowed(it)
        if ok and job.player then
            local r = true; pcall(function() r = st.c:hasRoomFor(job.player, it) end)
            ok = r ~= false
        end
        if ok then
            local cur = 0; pcall(function() cur = st.c:getCapacityWeight() end)
            ok = safeNum(cur, 0) + w <= st.cap + 0.001
        end
        fits = ok
    end)
    return fits
end

-- Where a copy can be set down for a while: a box that keeps room for it after the whole plan (an untagged shelf
-- first), else any box with room now (an untagged shelf first). Never its own target or the box it is in.
local function reorgParkSpot(job, m)
    local final = job.plan.finalLoad or {}
    for round = 1, 4 do
        for _, st in ipairs(job.plan.stores) do
            if st ~= m.to and st ~= m.from then
                local slack = final[st] ~= nil and (st.cap - final[st]) >= m.w - 0.001
                local okRound = (round == 1 and slack and not st.designated) or (round == 2 and slack)
                    or (round == 3 and not st.designated) or round == 4
                if okRound and reorgFits(job, st, m.it, m.w) then return st end
            end
        end
    end
    return nil
end

-- room opened in st: every move waiting for it goes back in the queue
local function reorgWake(job, st)
    local l = job.waitingBy[st]
    if not l then return end
    job.waitingBy[st] = nil
    job.nWaiting = job.nWaiting - #l
    for _, m in ipairs(l) do job.qn = job.qn + 1; job.ready[job.qn] = m end
end

-- Nothing in the queue and moves still waiting: full boxes waiting on each other (two shelves swapping kinds).
-- Set down one waiting copy whose own box has moves waiting for it, the way you would put it on a free shelf; that
-- box then takes the next copy and the chain runs again. A copy whose box nobody waits for would free nothing, so
-- when there is no such copy (or no room anywhere), the rest stays where it is.
local function reorgPark(job)
    for _, tst in ipairs(job.plan.stores) do
        local l = job.waitingBy[tst]
        if l then
            for _, m in ipairs(l) do
                if job.waitingBy[m.from] then
                    local there = false
                    pcall(function() there = m.from.c:contains(m.it) end)
                    if there then
                        local spot = reorgParkSpot(job, m)
                        if spot and pcall(function() spot.c:addItem(m.it); m.from.c:Remove(m.it) end) then
                            job.touched[spot.c] = true; job.touched[m.from.c] = true
                            job.parked = job.parked + 1
                            local left = m.from
                            m.from = spot
                            reorgWake(job, left)
                            return true
                        end
                    end
                end
            end
        end
    end
    return false
end

local function reorgMove(job, m)
    local there = false
    pcall(function() there = m.from.c:contains(m.it) end)
    if not there then return "gone" end
    if not reorgFits(job, m.to, m.it, m.w) then return "wait" end
    local ok = pcall(function() m.to.c:addItem(m.it); m.from.c:Remove(m.it) end)
    if not ok then return "wait" end
    job.touched[m.to.c] = true; job.touched[m.from.c] = true
    return "moved"
end

-- One slice of moves; returns true when the job is finished. A move into a full box waits on THAT box and is tried
-- again the moment something leaves it (1 Dec 2026: the old full passes over every waiting move, one parked copy
-- per stalled pass and at most 40 passes, left 1,800 items where they were on King's 525-box base).
local function reorgStep(job, budget)
    local n = 0
    while n < budget do
        local m = job.ready[job.qi]
        if m then
            job.ready[job.qi] = nil
            job.qi = job.qi + 1
            local from = m.from
            local r = reorgMove(job, m)
            if r == "moved" then
                job.moved = job.moved + 1
                reorgWake(job, from)
            elseif r == "gone" then
                reorgWake(job, from)          -- taken out by hand meanwhile: its box has room now too
            elseif r == "wait" then
                local l = job.waitingBy[m.to]
                if not l then l = {}; job.waitingBy[m.to] = l end
                l[#l + 1] = m
                job.nWaiting = job.nWaiting + 1
            end
            job.attempts = job.attempts + 1
            if job.attempts >= job.maxAttempts then return true end
        else
            if job.nWaiting == 0 then return true end
            n = n + 24                        -- a park scans every box for a spot: at most ~8 a tick, no stutter
            if not reorgPark(job) then return true end
        end
        n = n + 1
    end
    return false
end

local function reorgFinish(job)
    reorgJob = nil
    for c in pairs(job.touched) do
        pcall(function() c:setDrawDirty(true) end)
        pcall(function()
            local par = c:getParent()
            if par and ItemPicker and ItemPicker.updateOverlaySprite then ItemPicker.updateOverlaySprite(par) end
        end)
    end
    _ss_cache = nil
    if EmpireBaseCache and EmpireBaseCache.invalidate then pcall(EmpireBaseCache.invalidate) end
    -- what did not land: still waiting, or never tried (the attempts cap); its kind is not together
    local stuck, apart = 0, {}
    for k in pairs(job.plan.splitKinds or {}) do apart[k] = true end
    local function left(m)
        local there = false
        pcall(function() there = m.from.c:contains(m.it) end)
        if there then stuck = stuck + 1; if m.ft then apart[m.ft] = true end end
    end
    for _, l in pairs(job.waitingBy) do for _, m in ipairs(l) do left(m) end end
    for i = job.qi, job.qn do local m = job.ready[i]; if m then left(m) end end
    local nApart = 0
    for _ in pairs(apart) do nApart = nApart + 1 end
    job.stuck, job.apart = stuck, nApart
    print(string.format("[EmpireSortAll] reorganize: boxes=%d kinds=%d items=%d planned=%d moved=%d stuck=%d keptPut=%d noHome=%d split=%d apart=%d parked=%d attempts=%d ticks=%d",
        job.plan.boxes, job.plan.kinds, job.plan.items, #job.plan.moves, job.moved, stuck, job.plan.stay, job.plan.homeless,
        job.plan.split, nApart, job.parked, job.attempts, job.ticks))
    local p = job.player
    if p then
        local msg = "Base reorganized: " .. job.moved .. " items moved, " .. (job.plan.kinds - nApart) .. " of "
            .. job.plan.kinds .. " kinds in one box each"
        pcall(function() HaloTextHelper.addTextWithArrow(p, msg, "[br/]", false, HaloTextHelper.getColorGreen()) end)
        if stuck + job.plan.stay > 0 then
            pcall(function() HaloTextHelper.addTextWithArrow(p, (stuck + job.plan.stay) .. " items stayed put: their boxes are full",
                "[br/]", false, HaloTextHelper.getColorRed()) end)
        end
        if job.plan.homeless > 0 then
            pcall(function() HaloTextHelper.addTextWithArrow(p, job.plan.homeless .. " items stayed put: no box is tagged for them",
                "[br/]", false, HaloTextHelper.getColorRed()) end)
        end
    end
    if EmpireSortAll and EmpireSortAll.overviewRefresh then pcall(EmpireSortAll.overviewRefresh) end
    if EmpireSortAll and EmpireSortAll.refreshUI then pcall(EmpireSortAll.refreshUI) end
end

local function reorgTick()
    local job = reorgJob
    if not job then Events.OnTick.Remove(reorgTick); return end
    job.ticks = job.ticks + 1
    local done = false
    local ok = pcall(function() done = reorgStep(job, REORG_PER_TICK) end)
    if done or not ok then
        Events.OnTick.Remove(reorgTick)
        reorgFinish(job)
    end
end

-- opts.now: do every move in this call (tests, tiny bases). Returns the job (nil when nothing to do or busy).
local function reorganizeBase(player, opts)
    opts = opts or {}
    player = player or getSpecificPlayer(0)
    if not player then return nil end
    if reorgJob then
        pcall(function() HaloTextHelper.addTextWithArrow(player, "Still reorganizing, give it a second", "[br/]", false, HaloTextHelper.getColorRed()) end)
        return nil
    end
    _ss_cache = nil
    local stores = collectStorages(player, baseBounds())
    if #stores == 0 then
        pcall(function() HaloTextHelper.addTextWithArrow(player, "No storage nearby to reorganize", "[br/]", false, HaloTextHelper.getColorRed()) end)
        return nil
    end
    local plan = planReorganize(player, stores)
    local ready = {}
    for i, m in ipairs(plan.moves) do ready[i] = m end
    local job = { player = player, plan = plan, ready = ready, qi = 1, qn = #ready, waitingBy = {}, nWaiting = 0, attempts = 0,
                  maxAttempts = 20 * #plan.moves + 1000, moved = 0, ticks = 0, touched = {}, parked = 0, stuck = 0 }
    if #plan.moves == 0 then
        print(string.format("[EmpireSortAll] reorganize: boxes=%d kinds=%d items=%d: nothing to move (keptPut=%d noHome=%d)",
            plan.boxes, plan.kinds, plan.items, plan.stay, plan.homeless))
        if plan.stay + plan.homeless == 0 then
            pcall(function() HaloTextHelper.addTextWithArrow(player, "Base already in order: every kind is where it belongs", "[br/]", false, HaloTextHelper.getColorGreen()) end)
        end
        if plan.stay > 0 then
            pcall(function() HaloTextHelper.addTextWithArrow(player, plan.stay .. " items stayed put: their boxes are full", "[br/]", false, HaloTextHelper.getColorRed()) end)
        end
        if plan.homeless > 0 then
            pcall(function() HaloTextHelper.addTextWithArrow(player, plan.homeless .. " items stayed put: no box is tagged for them", "[br/]", false, HaloTextHelper.getColorRed()) end)
        end
        return job
    end
    reorgJob = job
    pcall(function() HaloTextHelper.addTextWithArrow(player, "Reorganizing the base: " .. #plan.moves .. " items to move", "[br/]", false, HaloTextHelper.getColorGreen()) end)
    if opts.now then
        while not reorgStep(job, 100000) do end
        reorgFinish(job)
    else
        Events.OnTick.Add(reorgTick)
    end
    return job
end

-- ---- Numpad3 = Smart Sort (files + consolidates in one press) ----
-- (Numpad4's separate consolidate was removed as a duplicate.)
local function onKeyPressed(key)
    local player = getSpecificPlayer(0)
    if not player or player:isDead() then return end
    if key == Keyboard.KEY_NUMPAD3 then
        pcall(smartSort, player)        -- 1) file everything into its category home
        pcall(consolidateTypes, player) -- 2) then stack identical items into ONE pile
    else
        return
    end
    -- items just moved -> the base material cache is stale; rebuild on next read.
    if EmpireBaseCache and EmpireBaseCache.invalidate then EmpireBaseCache.invalidate() end
end
Events.OnKeyPressed.Add(onKeyPressed)

-- Public entry for automation (EmpireQoL 13_AutoChores). Same two passes as Numpad3, one call.
-- Returns true when the sort ran without throwing. Never called per frame: the caller is a
-- low-frequency, event-driven chore, not a poll of this file.
EmpireSortAll = EmpireSortAll or {}
-- opts (all optional, see smartSort): carriedOnly, sources, noCarried, itemFilter, quiet. With carriedOnly the
-- base-wide consolidate pass is skipped too. No opts = the old behaviour exactly.
-- The menu's "Reorganize the base": every kind laid out again, same items together (see REORGANIZE THE BASE).
-- ============================================================
-- PACK AMMO (King, 1 Dec 2026: "im getting so much ammo especially in boxes but we need to package them into cartons
-- and then package them into carton then crates... could we have a auto button that does that?")
-- ============================================================
-- Guns of Marz packs loose rounds into a box (50, 25, 20 or 10 a box by calibre), 12 boxes into a carton and 4 cartons
-- into a crate, with no tool and nothing lost: its place*BulletsInBox, PlaceBoxesOfAmmoInCarton and
-- PlaceBoxesOfAmmoInCrates recipes. The tables below are generated from Marz's scripts/MarzWeapons/recipes/
-- ammunition.txt (1 Dec 2026). One press makes the same swaps across the base's storage: the rounds that go in are the
-- rounds that come out. The sum is base-wide: every calibre is counted across ALL the base's storage (shelves, crates,
-- lockers, placed ammo cans) and packed into the biggest packs it can (crates, then cartons, then boxes). Each new box,
-- carton or crate goes into the box that held most of what it was packed from (after Numpad 3 that is the Ammo box); when
-- that one has no room (rounds weigh 0, a box does not) any other base box with room takes it, so one full shelf never
-- strands a calibre (1 Dec 2026: King's console showed noRoom=12 and 2 left over on every press, and "still had to pack
-- some myself"). Copies are taken from the smallest piles first.
-- KEEPS PACK_RESERVE_ROUNDS loose rounds of each calibre, because that is what the trip restock (EmpireQoL
-- 17_PreTripRestock, 40 a gun) and Top off mags read: they only take loose rounds and never open a box. The crew
-- (60_CrewAmmo) opens boxes, cartons and crates itself, so it needs no loose stock. Less than a full box stays loose. What
-- you carry, favourites, fridges, compost and the boxes F9 skips are left alone. A type the game does not know is skipped.
local PACK_RESERVE_ROUNDS = 40
local PACK_STAGES   -- set below the tables
local PACK_BOX = {
    ["SWMG.12Gauge_Shell_Buckshot"] = { "MarzGuns.12Gauge_Box_Buckshot", 25 },
    ["SWMG.12Gauge_Shell_Slug"] = { "MarzGuns.12Gauge_Box_Slug", 25 },
    ["SWMG.223_Bullet"] = { "MarzGuns.223_Box", 20 },
    ["SWMG.3006_Bullet"] = { "MarzGuns.3006_Box", 20 },
    ["SWMG.3030_Bullet"] = { "MarzGuns.3030_Box", 20 },
    ["SWMG.308_Bullet"] = { "MarzGuns.308_Box", 20 },
    ["SWMG.357_Bullet"] = { "MarzGuns.357_Box", 50 },
    ["SWMG.38_Bullet"] = { "MarzGuns.38_Box", 50 },
    ["SWMG.40mm_Round_Buckshot"] = { "MarzGuns.40mm_Box_Buckshot", 10 },
    ["SWMG.40mm_Round_HE"] = { "MarzGuns.40mm_Box_HE", 10 },
    ["SWMG.40mm_Round_Incendiary"] = { "MarzGuns.40mm_Box_Incendiary", 10 },
    ["SWMG.44_Bullet"] = { "MarzGuns.44_Box", 25 },
    ["SWMG.4570_Bullet"] = { "MarzGuns.4570_Box", 20 },
    ["SWMG.45_Bullet"] = { "MarzGuns.45_Box", 50 },
    ["SWMG.50_Bullet"] = { "MarzGuns.50_Box", 25 },
    ["SWMG.545x39_Bullet"] = { "MarzGuns.545x39_Box", 20 },
    ["SWMG.556x45_Bullet"] = { "MarzGuns.556x45_Box", 20 },
    ["SWMG.556x45_Bullet_ArmorPiercing"] = { "MarzGuns.556x45_Box_ArmorPiercing", 20 },
    ["SWMG.556x45_Bullet_HollowPoint"] = { "MarzGuns.556x45_Box_HollowPoint", 20 },
    ["SWMG.556x45_Bullet_Overpressured"] = { "MarzGuns.556x45_Box_Overpressured", 20 },
    ["SWMG.556x45_Bullet_Subsonic"] = { "MarzGuns.556x45_Box_Subsonic", 20 },
    ["SWMG.762x39_Bullet"] = { "MarzGuns.762x39_Box", 20 },
    ["SWMG.762x51_Bullet"] = { "MarzGuns.762x51_Box", 20 },
    ["SWMG.762x54_Bullet"] = { "MarzGuns.762x54_Box", 20 },
    ["SWMG.9x19_Bullet"] = { "MarzGuns.9x19_Box", 50 },
    ["SWMG.9x39_Bullet"] = { "MarzGuns.9x39_Box", 20 },
}
local PACK_CARTON = {
    ["MarzGuns.12Gauge_Box_Buckshot"] = { "MarzGuns.12Gauge_Carton_Buckshot", 12 },
    ["MarzGuns.12Gauge_Box_Slug"] = { "MarzGuns.12Gauge_Carton_Slug", 12 },
    ["MarzGuns.223_Box"] = { "MarzGuns.223_Carton", 12 },
    ["MarzGuns.3006_Box"] = { "MarzGuns.3006_Carton", 12 },
    ["MarzGuns.3030_Box"] = { "MarzGuns.3030_Carton", 12 },
    ["MarzGuns.308_Box"] = { "MarzGuns.308_Carton", 12 },
    ["MarzGuns.357_Box"] = { "MarzGuns.357_Carton", 12 },
    ["MarzGuns.38_Box"] = { "MarzGuns.38_Carton", 12 },
    ["MarzGuns.44_Box"] = { "MarzGuns.44_Carton", 12 },
    ["MarzGuns.4570_Box"] = { "MarzGuns.4570_Carton", 12 },
    ["MarzGuns.45_Box"] = { "MarzGuns.45_Carton", 12 },
    ["MarzGuns.50_Box"] = { "MarzGuns.50_Carton", 12 },
    ["MarzGuns.545x39_Box"] = { "MarzGuns.545x39_Carton", 12 },
    ["MarzGuns.556x45_Box"] = { "MarzGuns.556x45_Carton", 12 },
    ["MarzGuns.556x45_Box_ArmorPiercing"] = { "MarzGuns.556x45_Carton_ArmorPiercing", 12 },
    ["MarzGuns.556x45_Box_HollowPoint"] = { "MarzGuns.556x45_Carton_HollowPoint", 12 },
    ["MarzGuns.556x45_Box_Overpressured"] = { "MarzGuns.556x45_Carton_Overpressured", 12 },
    ["MarzGuns.556x45_Box_Subsonic"] = { "MarzGuns.556x45_Carton_Subsonic", 12 },
    ["MarzGuns.762x39_Box"] = { "MarzGuns.762x39_Carton", 12 },
    ["MarzGuns.762x51_Box"] = { "MarzGuns.762x51_Carton", 12 },
    ["MarzGuns.762x54_Box"] = { "MarzGuns.762x54_Carton", 12 },
    ["MarzGuns.9x19_Box"] = { "MarzGuns.9x19_Carton", 12 },
    ["MarzGuns.9x39_Box"] = { "MarzGuns.9x39_Carton", 12 },
}
local PACK_CRATE = {
    ["MarzGuns.12Gauge_Carton_Buckshot"] = { "MarzGuns.12Gauge_Crate_Buckshot", 4 },
    ["MarzGuns.12Gauge_Carton_Slug"] = { "MarzGuns.12Gauge_Crate_Slug", 4 },
    ["MarzGuns.223_Carton"] = { "MarzGuns.223_Crate", 4 },
    ["MarzGuns.3006_Carton"] = { "MarzGuns.3006_Crate", 4 },
    ["MarzGuns.3030_Carton"] = { "MarzGuns.3030_Crate", 4 },
    ["MarzGuns.308_Carton"] = { "MarzGuns.308_Crate", 4 },
    ["MarzGuns.357_Carton"] = { "MarzGuns.357_Crate", 4 },
    ["MarzGuns.38_Carton"] = { "MarzGuns.38_Crate", 4 },
    ["MarzGuns.44_Carton"] = { "MarzGuns.44_Crate", 4 },
    ["MarzGuns.4570_Carton"] = { "MarzGuns.4570_Crate", 4 },
    ["MarzGuns.45_Carton"] = { "MarzGuns.45_Crate", 4 },
    ["MarzGuns.50_Carton"] = { "MarzGuns.50_Crate", 4 },
    ["MarzGuns.545x39_Carton"] = { "MarzGuns.545x39_Crate", 4 },
    ["MarzGuns.556x45_Carton"] = { "MarzGuns.556x45_Crate", 4 },
    ["MarzGuns.556x45_Carton_ArmorPiercing"] = { "MarzGuns.556x45_Crate_ArmorPiercing", 4 },
    ["MarzGuns.556x45_Carton_HollowPoint"] = { "MarzGuns.556x45_Crate_HollowPoint", 4 },
    ["MarzGuns.556x45_Carton_Overpressured"] = { "MarzGuns.556x45_Crate_Overpressured", 4 },
    ["MarzGuns.556x45_Carton_Subsonic"] = { "MarzGuns.556x45_Crate_Subsonic", 4 },
    ["MarzGuns.762x39_Carton"] = { "MarzGuns.762x39_Crate", 4 },
    ["MarzGuns.762x51_Carton"] = { "MarzGuns.762x51_Crate", 4 },
    ["MarzGuns.762x54_Carton"] = { "MarzGuns.762x54_Crate", 4 },
    ["MarzGuns.9x19_Carton"] = { "MarzGuns.9x19_Crate", 4 },
    ["MarzGuns.9x39_Carton"] = { "MarzGuns.9x39_Crate", 4 },
}
PACK_STAGES = { { tbl = PACK_BOX, name = "box", keep = PACK_RESERVE_ROUNDS }, { tbl = PACK_CARTON, name = "carton", keep = 0 },
                { tbl = PACK_CRATE, name = "crate", keep = 0 } }

-- rounds in one copy of any packable type, and which loose round it comes from (for the per-calibre report)
local PACK_ROUNDS, PACK_ROOT = {}, {}
for lf, v in pairs(PACK_BOX) do
    PACK_ROUNDS[lf] = 1; PACK_ROOT[lf] = lf
    PACK_ROUNDS[v[1]] = v[2]; PACK_ROOT[v[1]] = lf
    local c = PACK_CARTON[v[1]]
    if c then
        PACK_ROUNDS[c[1]] = v[2] * c[2]; PACK_ROOT[c[1]] = lf
        local k = PACK_CRATE[c[1]]
        if k then PACK_ROUNDS[k[1]] = v[2] * c[2] * k[2]; PACK_ROOT[k[1]] = lf end
    end
end
local function packName(lf)
    local n = tostring(lf):gsub("^SWMG%.", ""):gsub("_Bullet", ""):gsub("_Shell", ""):gsub("_Round", ""):gsub("_", " ")
    return n
end
local function packNum(n)
    local s = tostring(math.floor(n))
    local out = s
    repeat s = out; out = s:gsub("^(-?%d+)(%d%d%d)", "%1,%2") until out == s
    return out
end
local function packWord(n, one, many) return n .. " " .. (n == 1 and one or many) end

local function packKnown(memo, ft)
    local v = memo[ft]
    if v == nil then
        v = false
        pcall(function() v = getScriptManager():FindItem(ft) ~= nil end)
        memo[ft] = v
    end
    return v
end
local function packMake(ft)
    local it = nil
    pcall(function() it = instanceItem(ft) end)
    if not it then pcall(function() it = InventoryItemFactory.CreateItem(ft) end) end
    return it
end
local function packFits(player, c, it)
    local ok = false
    pcall(function()
        ok = c:isItemAllowed(it) and c:hasRoomFor(player, it)
        if ok then
            local mx, cur = capOf(c, player), 0
            pcall(function() cur = c:getCapacityWeight() end)
            if mx and mx > 0 and safeNum(cur, 0) + reorgWeight(it) > mx + 0.001 then ok = false end
        end
    end)
    return ok == true
end

local function packAmmo(player, opts)
    opts = opts or {}
    player = player or getSpecificPlayer(0)
    if not player then return nil end
    _ss_cache = nil
    local stores = collectStorages(player, baseBounds())
    local usable = {}
    for _, st in ipairs(stores) do
        if not (isComposter(st.ctype) or (st.tag and st.tag.Compost)
                or isFridge(st.ctype) or isFreezer(st.ctype)) then
            usable[#usable + 1] = st
        end
    end
    -- every packable copy in the base: full type -> { { it =, st = } }
    local have = {}
    for _, st in ipairs(usable) do
        local items = nil
        pcall(function() items = st.c:getItems() end)
        if items then
            for i = 0, items:size() - 1 do
                local it = items:get(i)
                local ft = nil
                pcall(function() ft = it:getFullType() end)
                if ft and (PACK_BOX[ft] or PACK_CARTON[ft] or PACK_CRATE[ft]) and not isProtected(it) then
                    local l = have[ft]
                    if not l then l = {}; have[ft] = l end
                    l[#l + 1] = { it = it, st = st }
                end
            end
        end
    end
    -- rounds per calibre before anything is packed (loose + boxes + cartons + crates, all in base storage)
    local cal = {}   -- loose type -> { rounds =, made = {box,carton,crate}, short = 0 }
    local function calOf(ft)
        local lf = PACK_ROOT[ft]
        local c = cal[lf]
        if not c then c = { lf = lf, rounds = 0, made = { box = 0, carton = 0, crate = 0 }, short = 0 }; cal[lf] = c end
        return c
    end
    for ft, l in pairs(have) do calOf(ft).rounds = calOf(ft).rounds + #l * PACK_ROUNDS[ft] end
    -- every box that can take a new pack, once: the box that held the inputs goes first, then the Ammo homes, then the rest
    local others, othersAmmo = {}, {}
    for _, st in ipairs(usable) do
        if st.tag and st.tag.Ammo and not st.placedAmmo then othersAmmo[#othersAmmo + 1] = st else others[#others + 1] = st end
    end
    local known, made, noRoom, touched = {}, { box = 0, carton = 0, crate = 0 }, 0, {}
    for _, stage in ipairs(PACK_STAGES) do
        local ins = {}
        for ft in pairs(stage.tbl) do if have[ft] then ins[#ins + 1] = ft end end
        reorgSort(ins, function(a, b) return a < b end)
        for _, inFt in ipairs(ins) do
            local outFt, per = stage.tbl[inFt][1], stage.tbl[inFt][2]
            local l = have[inFt]
            local packs = math.floor(math.max(0, #l - stage.keep) / per)
            if packs > 0 and packKnown(known, outFt) then
                -- holders, biggest pile first; copies leave the smallest piles first, so what stays is the big pile
                local cnt, holders = {}, {}
                for _, e in ipairs(l) do
                    if not cnt[e.st] then cnt[e.st] = 0; holders[#holders + 1] = e.st end
                    cnt[e.st] = cnt[e.st] + 1
                end
                reorgSort(holders, function(a, b) return cnt[a] > cnt[b] end)
                local rank = {}
                for i, st in ipairs(holders) do rank[st] = i end
                reorgSort(l, function(a, b) return rank[a.st] > rank[b.st] end)
                local order, inOrder = {}, {}
                for _, group in ipairs({ holders, othersAmmo, others }) do
                    for _, st in ipairs(group) do
                        if not inOrder[st] then inOrder[st] = true; order[#order + 1] = st end
                    end
                end
                local cantTake = {}   -- boxes that had no room for this pack type (cleared when a source box frees room)
                local i, done = 1, 0
                for _ = 1, packs do
                    local batch = {}
                    for k = i, i + per - 1 do batch[#batch + 1] = l[k] end
                    local out = packMake(outFt)
                    if not out then break end
                    local okAll = true
                    for _, e in ipairs(batch) do
                        if not pcall(function() e.st.c:Remove(e.it) end) then okAll = false end
                        cantTake[e.st] = nil
                    end
                    local dest = nil
                    if okAll then
                        for _, st in ipairs(order) do
                            if not cantTake[st] then
                                if packFits(player, st.c, out) then dest = st; break end
                                cantTake[st] = true
                            end
                        end
                    end
                    if dest and pcall(function() dest.c:addItem(out) end) then
                        i = i + per
                        done = done + 1
                        made[stage.name] = made[stage.name] + 1
                        calOf(inFt).made[stage.name] = calOf(inFt).made[stage.name] + 1
                        touched[dest.c] = true
                        for _, e in ipairs(batch) do touched[e.st.c] = true end
                        local nl = have[outFt]
                        if not nl then nl = {}; have[outFt] = nl end
                        nl[#nl + 1] = { it = out, st = dest }
                    else
                        -- no box in the base has room for it: every copy goes back where it was and this kind stops here
                        for _, e in ipairs(batch) do
                            local back = false
                            pcall(function() back = e.st.c:contains(e.it) end)
                            if not back then pcall(function() e.st.c:addItem(e.it) end) end
                        end
                        noRoom = noRoom + 1
                        calOf(inFt).short = calOf(inFt).short + (packs - done)
                        break
                    end
                end
                -- what was packed is gone from the list the next stage reads
                local rest = {}
                for k = i, #l do rest[#rest + 1] = l[k] end
                have[inFt] = rest
            end
        end
    end
    local total = made.box + made.carton + made.crate
    -- one line per calibre that was packed or got stuck: what is now in base storage, biggest pack first
    local lines, calList = {}, {}
    for _, c in pairs(cal) do calList[#calList + 1] = c end
    reorgSort(calList, function(a, b) return a.rounds > b.rounds end)
    local function nowIn(ft) local l = have[ft]; return l and #l or 0 end
    for _, c in ipairs(calList) do
        c.crates, c.cartons, c.boxes, c.loose = 0, 0, 0, nowIn(c.lf)
        local bx = PACK_BOX[c.lf][1]
        local ct = PACK_CARTON[bx] and PACK_CARTON[bx][1]
        local cr = ct and PACK_CRATE[ct] and PACK_CRATE[ct][1]
        c.boxes, c.cartons, c.crates = nowIn(bx), ct and nowIn(ct) or 0, cr and nowIn(cr) or 0
        if c.made.box + c.made.carton + c.made.crate > 0 or c.short > 0 then
            local parts = {}
            if c.crates > 0 then parts[#parts + 1] = packWord(c.crates, "crate", "crates") end
            if c.cartons > 0 then parts[#parts + 1] = packWord(c.cartons, "carton", "cartons") end
            if c.boxes > 0 then parts[#parts + 1] = packWord(c.boxes, "box", "boxes") end
            parts[#parts + 1] = c.loose .. " loose"
            local line = packName(c.lf) .. " " .. packNum(c.rounds) .. " rounds -> " .. table.concat(parts, ", ")
            if c.short > 0 then line = line .. " (no room for " .. c.short .. " more pack" .. (c.short == 1 and "" or "s") .. ")" end
            lines[#lines + 1] = line
        end
    end
    print(string.format("[EmpireSortAll] pack ammo: boxes=%d made: box=%d carton=%d crate=%d noRoom=%d reserve=%d",
        #usable, made.box, made.carton, made.crate, noRoom, PACK_RESERVE_ROUNDS))
    for _, line in ipairs(lines) do print("[EmpireSortAll] pack ammo: " .. line) end
    if not opts.quiet then
        local msg
        if total == 0 then
            msg = "Ammo already packed: nothing makes a full box, carton or crate"
        else
            local parts = {}
            if made.box > 0 then parts[#parts + 1] = made.box .. (made.box == 1 and " box" or " boxes") end
            if made.carton > 0 then parts[#parts + 1] = made.carton .. (made.carton == 1 and " carton" or " cartons") end
            if made.crate > 0 then parts[#parts + 1] = made.crate .. (made.crate == 1 and " crate" or " crates") end
            msg = "Ammo packed: " .. table.concat(parts, ", ") .. " (" .. PACK_RESERVE_ROUNDS .. " loose rounds kept per calibre)"
        end
        pcall(function() HaloTextHelper.addTextWithArrow(player, msg, "[br/]", false, HaloTextHelper.getColorGreen()) end)
        for k = 1, math.min(#lines, 4) do
            pcall(function() HaloTextHelper.addTextWithArrow(player, lines[k], "[br/]", false, HaloTextHelper.getColorWhite()) end)
        end
        if noRoom > 0 then
            pcall(function() HaloTextHelper.addTextWithArrow(player, "Some ammo not packed: no box in the base has room for it", "[br/]", false, HaloTextHelper.getColorRed()) end)
        end
    end
    if EmpireBaseCache and EmpireBaseCache.invalidate then pcall(EmpireBaseCache.invalidate) end
    if EmpireSortAll.refreshUI then pcall(EmpireSortAll.refreshUI) end
    return { made = made, noRoom = noRoom, total = total, lines = lines }
end
function EmpireSortAll.packAmmo(player, opts) return packAmmo(player, opts) end
EmpireSortAll._PACK = { box = PACK_BOX, carton = PACK_CARTON, crate = PACK_CRATE, reserve = PACK_RESERVE_ROUNDS }

function EmpireSortAll.reorganize(player, opts) return reorganizeBase(player, opts) end
EmpireSortAll.reorganizing = function() return reorgJob ~= nil end

function EmpireSortAll.run(player, opts)
    player = player or getSpecificPlayer(0)
    if not player or player:isDead() then return false end
    opts = opts or {}
    local ok1 = pcall(smartSort, player, opts)
    local ok2 = true
    if not opts.carriedOnly then ok2 = pcall(consolidateTypes, player) end
    -- opts.keepCache: the caller invalidates the base index itself, only when something moved (79_CrewHandsOff files the
    -- crew's crates every 10 game minutes; a run that moved nothing must not rebuild the index)
    if not opts.keepCache then
        if EmpireBaseCache and EmpireBaseCache.invalidate then EmpireBaseCache.invalidate() end
        if EmpireSortAll.refreshUI then pcall(EmpireSortAll.refreshUI) end
    end
    return ok1 and ok2
end

-- Same as right-click vehicle -> "Empire: Transfer loot to base", callable by automation.
-- Counts the truck's items first and does nothing below minItems, so a spare tire and a toolbox
-- never trigger a whole-base sort. Returns the number of items that LEFT the truck (0 = skipped, or
-- nothing moved: no base storage in range or all of it full, so the caller says nothing).
-- opts.itemFilter (optional): function(item) -> true for the items that may move (truck and pack alike).
-- items in a container; deep = also what is inside bags in it (a duffel in the trunk empties item by item)
local function itemsIn(cont, deep, depth)
    local n = 0
    pcall(function()
        local items = cont:getItems()
        n = items:size()
        if deep and depth < 3 then
            for i = 0, items:size() - 1 do
                local it = items:get(i)
                if instanceof(it, "InventoryContainer") then
                    local sub = it:getInventory()
                    if sub and sub ~= cont then n = n + itemsIn(sub, true, depth + 1) end
                end
            end
        end
    end)
    return n
end
local function vehicleItemCount(veh, deep)
    local n = 0
    for _, c in ipairs(vehicleStorageContainers(veh)) do n = n + itemsIn(c, deep, 0) end
    return n
end
-- The vehicle plus whatever is hitched to it (the trailer it pulls, or the truck pulling it), `veh` first.
-- (30 Nov 2026: the loot haul fills the trailer behind the truck, so the unload at home empties it too.)
local function hitched(veh)
    local out, seen = { veh }, { [veh] = true }
    for _, getter in ipairs({ "getVehicleTowing", "getVehicleTowedBy" }) do
        local cur = veh
        for _ = 1, 3 do
            local nxt = nil
            pcall(function() nxt = cur[getter](cur) end)
            if not nxt or seen[nxt] then break end
            seen[nxt] = true
            out[#out + 1] = nxt
            cur = nxt
        end
    end
    return out
end
EmpireSortAll._hitched = hitched
function EmpireSortAll.transferVehicle(player, veh, minItems, opts)
    player = player or getSpecificPlayer(0)
    if not player or player:isDead() or not veh then return 0 end
    local list = hitched(veh)
    local n = 0
    for _, v in ipairs(list) do n = n + vehicleItemCount(v, false) end
    if n == 0 or n < (minItems or 1) then return 0 end
    local moved = 0
    for _, v in ipairs(list) do
        if vehicleItemCount(v, false) > 0 then
            local before = vehicleItemCount(v, true)
            local ok = pcall(onTransferVehicleToBase, player, v, opts and opts.itemFilter or nil, true)
            if ok then moved = moved + math.max(0, before - vehicleItemCount(v, true)) end
        end
    end
    if EmpireSortAll.refreshUI then pcall(EmpireSortAll.refreshUI) end
    return moved
end

-- ============================================================
-- Storage API for the Storage overview window and the one-click "no home" fix (EmpireSortAll_Overview.lua).
-- Read and retag only: it never moves an item itself, it calls smartSort like Numpad 3 does.
-- ============================================================
local Storage = {}
EmpireSortAll.storage = Storage
Storage.GROUPS = TAG_GROUPS
Storage.PRETTY = PRETTY
Storage.prettyTags = prettyTags

local function holderSquare(st)
    local sq = st.sq
    if not sq then pcall(function() if st.obj then sq = st.obj:getSquare() end end) end
    if not sq then pcall(function() sq = st.c:getSourceGrid() end) end
    return sq
end

-- what kind of home a box is, in words the window shows ("Fridge (auto)", "takes anything", "All weapons")
local function kindOf(st)
    local ct = st.ctype or ""
    if st.placedAmmo then return "placed", "Placed " .. (PRETTY[st.placedCat or "Ammo"] or "ammo"):lower() .. " box (auto)" end
    if st.tag then return "tagged", prettyTags(st.tag) end
    if isComposter(ct) then return "compost", "Compost (auto)" end
    if isFreezer(ct) then return "freezer", "Freezer: frozen food (auto)" end
    if isFridge(ct) then return "fridge", "Fridge: fresh food (auto)" end
    local aff = affinityOf(ct)
    if aff then return "affinity", (PRETTY[aff] or aff) .. " (auto)" end
    return "general", "Untagged: takes anything"
end

local function titleOf(st)
    local ct = st.ctype or ""
    if st.placedAmmo then ct = ct:gsub("^placed:", "") end
    local t = nil
    pcall(function() t = getTextOrNull("IGUI_ContainerTitle_" .. ct) end)
    if t and t ~= "" then return t end
    if ct == "" then return "Container" end
    return (ct:gsub("^%l", string.upper))
end

-- the storages the window lists: the whole base when one is set (also from outside it), else the sort's radius
local function overviewStores(player)
    local inBase = false
    pcall(function()
        if EmpireBases and EmpireBases.scanBounds then
            local r = { EmpireBases.scanBounds(player, RADIUS) }
            inBase = r[7] ~= nil
        end
    end)
    if inBase then return collectStorages(player) end
    return collectStorages(player, baseBounds())
end

-- One row per storage box: { st, c, obj, x, y, z, title, kind, tagText, tags, primary, used, cap, fill, items, canTag }.
-- Floors in order, nearest first on each. A fresh scan every call (the window calls it on open and after a change).
function Storage.list(player)
    player = player or getSpecificPlayer(0)
    if not player then return {} end
    _ss_cache = nil
    local stores = overviewStores(player)
    local psq = player:getCurrentSquare()
    local px, py, pz = 0, 0, 0
    if psq then px, py, pz = psq:getX(), psq:getY(), psq:getZ() end
    local rows = {}
    for _, st in ipairs(stores) do
        local sq = holderSquare(st)
        local x, y, z = px, py, pz
        if sq then x, y, z = sq:getX(), sq:getY(), sq:getZ() end
        local cap, used, items = capOf(st.c, player), 0, 0
        pcall(function() used = st.c:getCapacityWeight() end)
        used = safeNum(used, 0)
        pcall(function() items = st.c:getItems():size() end)
        local kind, tagText = kindOf(st)
        local dx, dy = x - px, y - py
        rows[#rows + 1] = {
            st = st, c = st.c, obj = st.obj or st.wobj, x = x, y = y, z = z,
            title = titleOf(st), kind = kind, tagText = tagText, tags = st.tag,
            primary = (not st.placedAmmo) and isPrimaryCont(st.c) or false,
            used = used, cap = cap, fill = (cap > 0) and math.min(1, used / cap) or 0, items = items,
            dist = math.sqrt(dx * dx + dy * dy), dx = dx, dy = dy, dz = z - pz,
            canTag = not st.placedAmmo,
        }
    end
    table.sort(rows, function(a, b)
        if a.z ~= b.z then return a.z < b.z end
        if a.dist ~= b.dist then return a.dist < b.dist end
        if a.x ~= b.x then return a.x < b.x end
        return a.y < b.y
    end)
    return rows
end

-- retag one box. what = a TAG_GROUPS entry (toggled like the right-click "All weapons"), one category name
-- (toggled on its own), "primary" or "clear".
-- Returns the box's new tag set (or nil when untagged) and its PRIMARY state.
-- ---- the same boxes, found another way (2 Dec 2026) ----
-- King's log, 2 Dec 2026: the crew read base storage three times a game hour, each time in one frame; Storage.list
-- was two of them (54_CrewQoL's labels, 69_CrewRestock's restock), each a fresh sweep of the whole base. Those now
-- take their boxes from the crew pipelines' read of the crew base (75_CrewWork, a slice per tick) and ask the sorter
-- only what it knows of a box. Nothing here reads a square.
-- sweepBox(player): the box Storage.list sweeps, { x1, x2, y1, y2, z1, z2 }, by the same rules (overviewStores and
-- collectStorages: the base King stands in, else the painted base, else a radius around him; the same clamp, quiet).
function Storage.sweepBox(player)
    player = player or getSpecificPlayer(0)
    if not player then return nil end
    local sq = nil
    pcall(function() sq = player:getCurrentSquare() end)
    if not sq then return nil end
    local r = {}
    pcall(function()
        if EmpireBases and EmpireBases.scanBounds then r = { EmpireBases.scanBounds(player, RADIUS) } end
    end)
    local b, cx, cy = nil, sq:getX(), sq:getY()
    if r[7] == nil then
        local o = baseBounds()
        if o then
            b = o
            cx, cy = math.floor((o[1] + o[2]) / 2), math.floor((o[3] + o[4]) / 2)
        end
    end
    if not b and r[1] ~= nil then b = { r[1], r[2], r[3], r[4], r[5], r[6] } end
    if not b then b = { cx - RADIUS, cx + RADIUS, cy - RADIUS, cy + RADIUS, sq:getZ(), sq:getZ() } end
    if (b[2] - b[1]) > SS_MAX_SPAN then b[1], b[2] = cx - SS_HALF_SPAN, cx + SS_HALF_SPAN end
    if (b[4] - b[3]) > SS_MAX_SPAN then b[3], b[4] = cy - SS_HALF_SPAN, cy + SS_HALF_SPAN end
    return b
end
-- rowOf(c, x, y, z): Storage.list's row for a box someone else found ({ c, x, y, z, kind, tags, canTag }), or nil for
-- a container the sorter never lists (a working container: EmpireSortConfig.isExcludedContainer; a placed item of no
-- known category). A placed ammo can (or toolbox, first-aid kit...) reads as the list reads it: its home is automatic,
-- it cannot be tagged (canTag false).
function Storage.rowOf(c, x, y, z)
    if not c then return nil end
    local skip = false
    pcall(function() skip = EmpireSortConfig and EmpireSortConfig.isExcludedContainer and EmpireSortConfig.isExcludedContainer(c) == true end)
    if skip then return nil end
    local item = nil
    pcall(function() item = c:getContainingItem() end)
    if item ~= nil then
        local t = ""
        pcall(function() t = (item:getType() or ""):lower() end)
        local pcat = placedCatOf(t)
        if not pcat then return nil end
        local st = { c = c, ctype = "placed:" .. t, placedAmmo = true, placedCat = pcat }
        local kind, tagText = kindOf(st)
        return { st = st, c = c, x = x, y = y, z = z, kind = kind, tagText = tagText, tags = nil, canTag = not st.placedAmmo }
    end
    syncMoved(c)    -- a box that was picked up and put down elsewhere brings its tag along (as the sweep does)
    local tag, wide = expandTag(readTagSet(c))
    local st = { c = c, ctype = containerType(c), tag = tag, tagWide = wide }
    local kind, tagText = kindOf(st)
    return { st = st, c = c, x = x, y = y, z = z, kind = kind, tagText = tagText, tags = tag, canTag = true }
end

function Storage.retag(c, what)
    if not c then return nil, false end
    if what == "primary" then
        writePrimary(c, not isPrimaryCont(c))
    elseif what == "clear" then
        writeTag(c, nil)
    elseif type(what) == "table" and what[2] then
        toggleGroupSet(c, what)
    elseif type(what) == "string" and VALID[what] then      -- one category on/off, the rest kept
        local set = readTagSet(c) or {}
        if set[what] then set[what] = nil else set[what] = true end
        local parts = {}
        for k in pairs(set) do parts[#parts + 1] = k end
        table.sort(parts)
        writeTag(c, table.concat(parts, ","))
    end
    _ss_cache = nil
    return readTagSet(c), isPrimaryCont(c)
end

-- "Make this room the food store" (29 Nov 2026, King: "i placed all the food storage area with fridge and pressed
-- 3 to sort nothing is going in there"). Marks main (PRIMARY) every fridge and freezer on your floor of the building
-- you stand in, and every box there tagged for food or drink. From then on each sort pulls food out of the other
-- fridges and food shelves into them while they have room ((1c) in smartSort). Boxes there tagged for anything
-- else (tools, survival gear) are left alone, so a shared basement keeps its other shelves. Outside a building:
-- the boxes within 8 tiles on your floor. Returns cold, shelves, newly marked (nil when you have no square).
-- PERFORMANCE: one storage scan, on the click only.
local FOOD_CATS = { Perishable = true, Frozen = true, DryFood = true, Cooking = true, Water = true, Drinks = true, Alcohol = true }
function Storage.foodStoreHere(player)
    player = player or getSpecificPlayer(0)
    local psq = player and player:getCurrentSquare()
    if not psq then return nil end
    local bld, pz = nil, psq:getZ()
    pcall(function() bld = psq:getBuilding() end)
    local cold, shelves, marked = 0, 0, 0
    for _, r in ipairs(Storage.list(player)) do
        local here = false
        if r.canTag and r.z == pz then
            if bld then
                local sq = holderSquare(r.st)
                pcall(function() here = sq ~= nil and sq:getBuilding() == bld end)
            else
                here = math.abs(r.dx) <= 8 and math.abs(r.dy) <= 8
            end
        end
        if here then
            local isCold = isFridge(r.st.ctype) or isFreezer(r.st.ctype)
            local isFood = false
            if r.tags then for cat in pairs(r.tags) do if FOOD_CATS[cat] then isFood = true end end end
            if (r.tags and isFood) or (not r.tags and isCold) then
                if isCold then cold = cold + 1 else shelves = shelves + 1 end
                if not r.primary then writePrimary(r.c, true); marked = marked + 1 end
            end
        end
    end
    _ss_cache = nil
    return cold, shelves, marked
end

-- the button: mark the food store, say what it found, then sort so the food moves in now
function EmpireSortAll.makeFoodStore(player)
    player = player or getSpecificPlayer(0)
    if not player then return 0 end
    local cold, shelves, marked = Storage.foodStoreHere(player)
    print(string.format("[EmpireSort] food store here: %s fridges/freezers, %s food shelves, %s newly marked main",
        tostring(cold), tostring(shelves), tostring(marked)))
    if not cold or cold + shelves == 0 then
        HaloTextHelper.addTextWithArrow(player, "No fridges or food shelves on this floor here", "[br/]", false, HaloTextHelper.getColorRed())
        return 0
    end
    HaloTextHelper.addTextWithArrow(player, "Food store: " .. cold .. " fridges/freezers, " .. shelves .. " food shelves. Sorting food in",
        "[br/]", false, HaloTextHelper.getColorGreen())
    EmpireSortAll.run(player)
    return cold + shelves
end

-- the categories the last sort could not give a box of their own: { {cat, n, label} ... }, most items first
function Storage.noHome()
    local out = {}
    for cat, n in pairs(lastNoHome or {}) do
        if VALID[cat] then out[#out + 1] = { cat = cat, n = n, label = PRETTY[cat] or cat } end
    end
    table.sort(out, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.cat < b.cat end)
    return out
end

-- The box the one-click fix would tag: the nearest storage that is EMPTY (or holds only items of the categories
-- being fixed: the sort's overflow drops homeless items into the emptiest box, so that box is the natural home)
-- and is not a fridge, freezer, compost bin, placed can or PRIMARY box. Untagged boxes first, then furniture with an
-- automatic home (wardrobe...), then a box tagged for something else. Another floor counts as 8 tiles further.
-- Searched in the same place the sort looked, so the re-sort sees it. cats: set of categories (default: last sort's).
local function onlyHolds(c, cats)
    local ok, only, n = true, true, 0
    ok = pcall(function()
        local items = c:getItems()
        n = items:size()
        if n > 200 then only = false; return end
        for i = 0, n - 1 do
            if not cats[categoryOf(items:get(i))] then only = false; return end
        end
    end)
    return ok and only, n == 0
end
function Storage.nearestEmptyBox(player, vehicle, cats)
    player = player or getSpecificPlayer(0)
    if not player then return nil end
    local psq = player:getCurrentSquare()
    if not psq then return nil end
    if not cats then cats = {}; for cat in pairs(lastNoHome or {}) do cats[cat] = true end end
    _ss_cache = nil
    local stores = collectStorages(player, vehicle and baseBounds() or nil)
    local best, bestRank, bestDist, bestEmpty = nil, nil, nil, false
    local px, py, pz = psq:getX(), psq:getY(), psq:getZ()
    for _, st in ipairs(stores) do
        local ct = st.ctype or ""
        if not st.placedAmmo and not isFridge(ct) and not isFreezer(ct) and not isComposter(ct) and not isPrimaryCont(st.c) then
            local fits, empty = onlyHolds(st.c, cats)
            if fits and capOf(st.c, player) > 0 then
                local rank = 1
                if st.tag then rank = 3 elseif affinityOf(ct) then rank = 2 end
                local sq = holderSquare(st)
                local d = 999
                if sq then
                    local dx, dy = sq:getX() - px, sq:getY() - py
                    d = math.sqrt(dx * dx + dy * dy) + math.abs(sq:getZ() - pz) * 8
                end
                if not best or rank < bestRank or (rank == bestRank and d < bestDist) then
                    best, bestRank, bestDist, bestEmpty = st, rank, d, empty
                end
            end
        end
    end
    if not best then return nil end
    local sq = holderSquare(best)
    return { st = best, c = best.c, obj = best.obj, title = titleOf(best), dist = bestDist, empty = bestEmpty,
             x = sq and sq:getX() or px, y = sq and sq:getY() or py, z = sq and sq:getZ() or pz,
             wasTag = best.tag and prettyTags(best.tag) or nil }
end

-- Tag box (or the nearest empty box) for exactly cats (default: what the last sort had no home for), then sort
-- again the way that sort ran (Numpad 3, or the same truck unload). Returns true, box on success; false, reason.
function Storage.fixNoHome(player, cats, box)
    player = player or getSpecificPlayer(0)
    if not player or player:isDead() then return false, "noplayer" end
    local list = {}
    for _, e in ipairs(cats or Storage.noHome()) do
        local cat = type(e) == "table" and e.cat or e
        if VALID[cat] then list[#list + 1] = cat end
    end
    if #list == 0 then return false, "nothing" end
    local veh = lastNoHomeVehicle
    local set = {}
    for _, cat in ipairs(list) do set[cat] = true end
    if box and not onlyHolds(box.c, set) then box = nil end      -- something else went in since the question
    box = box or Storage.nearestEmptyBox(player, veh, set)
    if not box then
        pcall(function() HaloTextHelper.addBadText(player, "No empty box in reach -- put down a crate or empty one, then sort again") end)
        return false, "nobox"
    end
    table.sort(list)
    writeTag(box.c, table.concat(list, ","))
    writePrimary(box.c, false)
    _ss_cache = nil
    local now = readTagSet(box.c) or {}
    pcall(function() HaloTextHelper.addGoodText(player, "Tagged " .. box.title .. " for " .. prettyTags(now)) end)
    pcall(smartSort, player, { vehicle = veh, noAsk = true })
    if not veh then pcall(consolidateTypes, player) end
    if EmpireBaseCache and EmpireBaseCache.invalidate then EmpireBaseCache.invalidate() end
    if EmpireSortAll.refreshUI then pcall(EmpireSortAll.refreshUI) end
    return true, box
end

-- The home a NEW item would be filed into among `conts` (a base's containers, in the caller's order): the box tagged
-- for its category with the narrowest tag (PRIMARY first among equals), else furniture that takes it on its own (a
-- wardrobe for clothes), else the first untagged box. Never a fridge, freezer, compost bin or placed can, never a box
-- tagged only for other things, and only a box with room for it (effective capacity). nil when none has room.
-- EmpireQoL's crew files what it makes and finds with this (75_CrewWork). Reads tags only; moves nothing.
function Storage.homeFor(item, conts, player)
    player = player or getSpecificPlayer(0)
    if item == nil or type(conts) ~= "table" then return nil end
    local cat = categoryOf(item)
    local w = 0
    pcall(function() w = item:getActualWeight() end)
    w = safeNum(w, 0)
    local best, bestRank, auto, plain = nil, nil, nil, nil
    for _, c in ipairs(conts) do
        local ct = containerType(c)
        if not (isFridge(ct) or isFreezer(ct) or isComposter(ct) or ct:find("^placed:")) then
            local used = 0
            pcall(function() used = c:getCapacityWeight() end)
            if capOf(c, player) - safeNum(used, 0) + 1e-6 >= w then
                local set, wide = expandTag(readTagSet(c))
                if set then
                    local rank = tagRank({ tag = set, tagWide = wide }, cat)
                    if rank then
                        rank = rank * 2 - (isPrimaryCont(c) and 1 or 0)
                        if not bestRank or rank < bestRank then best, bestRank = c, rank end
                    end
                else
                    local aff = affinityOf(ct)
                    if aff == cat then auto = auto or c
                    elseif aff == nil then plain = plain or c end
                end
            end
        end
    end
    return best or auto or plain
end

print("[EmpireSortAll] Smart Sort v19.11 loaded. CAN RESTOCK: placed cans now PULL matching stock from cabinets/shelves until full (PRIMARY-marked never raided). Denormal-weight crash fixed. CAPACITY FIX: all limits now use EFFECTIVE (trait-adjusted) capacity like vanilla - Organized +30% respected, shelves fill to true cap, shed pass no longer drains them. Deposits always drain (emergency overflow, self-heals); composter auto-detect; PRIMARY homes; stable consolidate. Numpad3 = sort + consolidate (Numpad4 retired).")
