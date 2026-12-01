-- ============================================================
-- Empire Sort - CONFIG  (edit THIS file, never the 1000-line sorter)
-- ------------------------------------------------------------
-- Everything that decides "what F9 leaves alone" and "how oddball modded items
-- get classified" lives here, in one small editable place. The main sorter
-- (EmpireSortAll_Client.lua) calls into EmpireSortConfig.* at run time, so you can
-- tune these lists without ever touching the big file.
--
-- Grounded against the active mod list (default.txt), 2026-06-23:
--   * Solar "power box" = ImmersiveSolarArrays (ISA). Container type SolarBox /
--     BatteryBank. F9 must NEVER touch it -- it was yanking the working battery
--     (the panel kept running off saved charge, graphic still showed the battery).
--   * Trolley = Tsar TMC supermarket cart (TMC.CartContainer / 2). F9 must never
--     file the cart itself onto a shelf like loose gear.
--   * Six ISA items ship with NO DisplayCategory (SolarPanel, Inverter, and the
--     batteries) so the sorter was dumping them in Misc -> mapped to Electronics.
--   * Armour (Brita / VanillaGearExpanded / any mod) is detected from the game's
--     own ballistic / bite / scratch defense stats, so it routes to "Armour" for
--     every armour mod with zero per-item upkeep.
-- ============================================================

EmpireSortConfig = EmpireSortConfig or {}

-- ---- 1) CONTAINERS F9 SKIPS ENTIRELY -------------------------------------
-- Matched as lowercase SUBSTRINGS against the container's type (same style as the
-- sorter's existing fridge/freezer test). A match = never scanned, never evicted,
-- never magneted out of. Add more (one per line) as you find functional containers
-- F9 shouldn't raid (generators, deployables, etc.).
EmpireSortConfig.EXCLUDE_CONTAINER_SUBSTR = {
    "solarbox",     -- ISA solar battery bank ("power box") -- fallback type match
    "batterybank",  -- ISA battery bank (alternate container title/type)
}

-- ---- 1b) CONTAINERS F9 SKIPS BY ACCEPT-ITEM FUNCTION ---------------------
-- The ISA "power box" is most reliably identified NOT by its container type (which can be
-- generic) but by the accept-item function ISA stamps on it. ISA itself locates the battery
-- container this way. Matched as lowercase substrings against container:getAcceptItemFunction().
EmpireSortConfig.EXCLUDE_ACCEPTITEM_SUBSTR = {
    "isa_batteries",   -- ISA solar power box / battery bank (the working-battery container)
    "psr_batteries",   -- Plysken Solar Revolution battery bank (AcceptItemFunction.PSR_Batteries)
}

-- ---- 2) ITEMS F9 NEVER RELOCATES -----------------------------------------
-- Exact full item IDs (module.item). Left wherever they are -- floor, crate, hands.
-- Use for wheeled carts, deployables, anything you don't want auto-shelved.
EmpireSortConfig.NEVER_MOVE_FULLTYPE = {
    ["TMC.CartContainer"]  = true,   -- Tsar supermarket trolley
    ["TMC.CartContainer2"] = true,   -- Tsar supermarket trolley (variant)
}

-- ---- 3) EXPLICIT ITEM -> BUCKET OVERRIDES --------------------------------
-- For modded items whose DisplayCategory is missing/wrong, so the sorter would
-- otherwise dump them in Misc. Exact full item ID -> Empire bucket name.
-- (Every ISA entry below ships with NO DisplayCategory -> was landing in Misc.)
EmpireSortConfig.FULLTYPE_BUCKET = {
    ["ISA.SolarPanel"]       = "Electronics",
    ["ISA.ISAInverter"]      = "Electronics",
    ["ISA.DeepCycleBattery"] = "Electronics",
    ["ISA.SuperBattery"]     = "Electronics",
    ["ISA.WiredCarBattery"]  = "Electronics",
    ["ISA.DIYBattery"]       = "Electronics",
}

-- ---- 4) ARMOUR DETECTION (mod-agnostic) ----------------------------------
-- Real armour carries protection stats ordinary clothes don't. Reading the game's
-- own values means Brita, VanillaGearExpanded, and any future armour mod all route
-- to "Armour" automatically. Tune if needed: raise BITE/SCRATCH if a heavy leather
-- jacket sneaks in; lower a threshold if a vest is missed.
EmpireSortConfig.ARMOUR_BULLET_MIN  = 0.1   -- ANY ballistic rating = armour
EmpireSortConfig.ARMOUR_BITE_MIN    = 50    -- or very high bite defense
EmpireSortConfig.ARMOUR_SCRATCH_MIN = 50    -- or very high scratch defense

-- ---- 5) NPC CREW JOB CRATES (King, 29 Nov 2026) ---------------------------
-- King runs the NPC Crew mod (built on Bandits) and EmpireSortAll is the base's only sorter. Some crew crates
-- hold a JOB: a delivery/order crate (site.storage.orders), a crafter's ingredient crate (brain.prodCrate, or the
-- bench's own box she works from), the manure crate (storage.dungCrate) and every crate set to "Never touch this
-- crate" (storage.manual[key] == false). F9, the base index and everything that asks isExcludedContainer leave
-- those alone. The intake, fish and yield crates and the category bins stay normal storage (the sorter may file
-- into and out of them), EXCEPT while EmpireQoL 79_CrewHandsOff files the crew's drops (EmpireCrewHandsOff.filing(),
-- 1 Dec 2026): then the intake, extra intake, fish and yield crates are role "drop", the crew's alone. The sorter
-- never files INTO them and 79 empties them into the right homes, so a crate has one owner and nothing goes back and
-- forth between NPC Crew's hauler and the sorter. Roles listed here are the ones skipped.
-- PERFORMANCE: the claimed crates are read from NPC Crew's saved data at most once per CREW_CLAIMS_TTL_MS (or
-- after crewClaimsChanged()), into a table by tile; each container then costs a table lookup. Only a container
-- standing on a claimed tile asks NPC Crew which of the tile's crates it is (St.AddressOf).
-- NPC Crew not installed or its API missing: nothing is excluded, nothing is printed.
EmpireSortConfig.CREW_SKIP_ROLES = { order = true, supply = true, dung = true, never = true, drop = true }
EmpireSortConfig.CREW_CLAIMS_TTL_MS = 10000

-- ============================================================
-- Helpers the sorter calls. Defensive (pcall everything) so a weird modded item
-- can never crash a sort.
-- ============================================================

local function lc(s) return tostring(s or ""):lower() end

-- ---- crew claims: tiles[x][y][z][idx] = role, rebuilt at most every CREW_CLAIMS_TTL_MS ----
local crew = { tiles = {}, n = 0, builtAt = nil, dirty = true, builds = 0, lastSummary = nil }
EmpireSortConfig._crew = crew   -- read by the mock test

local KEY_PAT = "^(%-?%d+):(%-?%d+):(%-?%d+):(%d+)$"   -- NPC Crew's St.BinKey "x:y:z:idx"

local function addClaim(tiles, counts, key, role)
    if type(key) ~= "string" then return end
    local x, y, z, i = key:match(KEY_PAT)
    if not x then return end
    x, y, z, i = tonumber(x), tonumber(y), tonumber(z), tonumber(i)
    local tx = tiles[x]; if not tx then tx = {}; tiles[x] = tx end
    local ty = tx[y]; if not ty then ty = {}; tx[y] = ty end
    local tz = ty[z]; if not tz then tz = {}; ty[z] = tz end
    if tz[i] == nil then counts.n = counts.n + 1 end
    tz[i] = role
    counts[role] = (counts[role] or 0) + 1
end

-- Every skipped crate of every crew base, from NPC Crew's own data (the same fields its St.ClaimedBins reads,
-- without its zone-bin rescan). Supply last, so a crafter's crate wins like it does in NPC Crew.
local function buildCrewClaims()
    local tiles, counts = {}, { n = 0 }
    local B = BanditsNPC
    local R = B.BeaconRegistry
    if not (type(R) == "table" and type(R.Sites) == "function") then return tiles, counts end
    local special = {}   -- fish/yield/dung keys of all bases: St.ImplicitSupplyKey never claims those
    local H = EmpireCrewHandsOff
    local drops = false   -- the crew's drop crates are the crew's alone while 79_CrewHandsOff files them
    if type(H) == "table" and type(H.filing) == "function" then pcall(function() drops = H.filing() == true end) end
    -- Only a crate on a plain box is the crew's alone (79 EmpireCrewHandsOff.isDropBox): one King set by hand on a fridge,
    -- a tagged, PRIMARY or affinity box keeps that box's Empire job, stays in Sort all and the base index.
    local function crewOnly(k)
        if type(H) ~= "table" or type(H.isDropBox) ~= "function" then return true end
        local yes = true
        pcall(function() yes = H.isDropBox(k) ~= false end)
        return yes
    end
    local function drop(k)
        if type(k) == "string" and crewOnly(k) then addClaim(tiles, counts, k, "drop") end
    end
    local sites = R.Sites()
    if type(sites) == "table" then
        for _, site in pairs(sites) do
            local s = type(site) == "table" and site.storage or nil
            if type(s) == "table" then
                if drops then   -- first, so every other role on the same box wins
                    drop(s.intake)
                    if type(s.intakes) == "table" then
                        for k in pairs(s.intakes) do drop(k) end
                    end
                    drop(s.fishCrate)
                    drop(s.yieldCrate)
                end
                if type(s.orders) == "table" then
                    for k in pairs(s.orders) do addClaim(tiles, counts, k, "order") end
                end
                if type(s.manual) == "table" then
                    for k, v in pairs(s.manual) do
                        if v == false then addClaim(tiles, counts, k, "never") end
                    end
                end
                if type(s.fishCrate) == "string" then special[s.fishCrate] = "fish" end
                if type(s.yieldCrate) == "string" then special[s.yieldCrate] = "yield" end
                if type(s.dungCrate) == "string" then
                    special[s.dungCrate] = "dung"
                    if crewOnly(s.dungCrate) then addClaim(tiles, counts, s.dungCrate, "dung") end
                end
            end
        end
    end
    local cache = type(BanditZombie) == "table" and BanditZombie.CacheLightB or nil
    if type(cache) == "table" then
        local St = B.Storage
        local implicit = (type(St) == "table" and type(St.ImplicitSupplyKey) == "function") and St.ImplicitSupplyKey or nil
        for _, e in pairs(cache) do
            local b = type(e) == "table" and e.brain or nil
            if type(b) == "table" then
                if type(b.prodCrate) == "string" then
                    addClaim(tiles, counts, b.prodCrate, "supply")
                elseif implicit then
                    local k = implicit(b, special)
                    if type(k) == "string" then addClaim(tiles, counts, k, "supply") end
                end
            end
        end
    end
    return tiles, counts
end

local function nowMs()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

local function refreshCrewClaims()
    local now = nowMs()
    local age = crew.builtAt and (now - crew.builtAt) or nil
    if not crew.dirty and age ~= nil and age >= 0 and age < EmpireSortConfig.CREW_CLAIMS_TTL_MS then return end
    crew.dirty = false
    crew.builtAt = now
    crew.builds = crew.builds + 1
    local ok, tiles, counts = pcall(buildCrewClaims)
    if not ok or type(tiles) ~= "table" then tiles, counts = {}, { n = 0 } end
    crew.tiles, crew.n = tiles, counts.n
    local summary = string.format("%d (order %d, supply %d, manure %d, never touch %d", counts.n,
        counts.order or 0, counts.supply or 0, counts.dung or 0, counts.never or 0)
        .. ((counts.drop or 0) > 0 and (", crew drops " .. counts.drop) or "") .. ")"
    if summary ~= crew.lastSummary and (counts.n > 0 or crew.lastSummary ~= nil) then
        print("[EmpireSortAll] NPC Crew job crates left alone: " .. summary)
    end
    crew.lastSummary = summary
end

-- Call after changing NPC Crew crates (EmpireQoL 54_CrewQoL does): the next lookup re-reads them.
function EmpireSortConfig.crewClaimsChanged()
    crew.dirty = true
end

-- The NPC Crew job role of a container ("order", "supply", "dung", "never", "drop") or nil.
function EmpireSortConfig.crewRoleOf(cont)
    if not cont or type(BanditsNPC) ~= "table" then return nil end
    refreshCrewClaims()
    if crew.n == 0 then return nil end
    local x, y, z
    pcall(function()
        local pa = cont:getParent()
        local sq = pa and pa:getSquare()
        if sq then x, y, z = sq:getX(), sq:getY(), sq:getZ() end
    end)
    if not x then return nil end
    local tx = crew.tiles[x]
    local ty = tx and tx[y]
    local tz = ty and ty[z]
    if not tz then return nil end
    local St = BanditsNPC.Storage
    if not (type(St) == "table" and type(St.AddressOf) == "function") then return nil end
    local a = St.AddressOf(cont)   -- which of the tile's crates this is (fridge + freezer are two)
    local role = a and tz[a.idx] or nil
    if role and EmpireSortConfig.CREW_SKIP_ROLES[role] then return role end
    return nil
end

function EmpireSortConfig.isExcludedContainer(cont)
    if not cont then return false end
    -- (a) container TYPE substring (legacy fallback)
    local t = ""
    pcall(function() t = lc(cont:getType()) end)
    if t ~= "" then
        for _, sub in ipairs(EmpireSortConfig.EXCLUDE_CONTAINER_SUBSTR) do
            if t:find(sub, 1, true) then return true end
        end
    end
    -- (b) ACCEPT-ITEM function substring (the reliable ISA power-box identifier)
    local af = ""
    pcall(function() af = lc(cont:getAcceptItemFunction()) end)
    if af ~= "" then
        for _, sub in ipairs(EmpireSortConfig.EXCLUDE_ACCEPTITEM_SUBSTR) do
            if af:find(sub, 1, true) then return true end
        end
    end
    -- (c) EmpireProduction nodes: the node's container holds its own inputs and outputs. Never scan,
    -- evict or magnet them, and keep them out of the base index; EmpireQoL 16_AutoProduction feeds
    -- and collects them explicitly. (Without this the sorter pulled a node's inputs back out.)
    local isNode = false
    pcall(function()
        local parent = cont:getParent()
        local md = parent and parent:getModData()
        local node = md and md.EmpireProd
        isNode = node ~= nil and node.recipe ~= nil
    end)
    if isNode then return true end
    -- (d) NPC Crew job crates: order, ingredient (supply), manure, "Never touch" and the crew's drops (section 5 above)
    if EmpireSortConfig.crewRoleOf(cont) then return true end
    return false
end

local function fullTypeOf(item)
    local ft = nil
    pcall(function() ft = item:getFullType() end)
    if not ft or ft == "" then pcall(function() ft = item:getType() end) end
    return ft
end

function EmpireSortConfig.isNeverMove(item)
    if not item then return false end
    local ft = fullTypeOf(item)
    return ft ~= nil and EmpireSortConfig.NEVER_MOVE_FULLTYPE[ft] == true
end

-- armour = Clothing with real protection
local function isArmour(item)
    local cloth = false
    pcall(function() cloth = instanceof(item, "Clothing") end)
    if not cloth then return false end
    local bullet, bite, scratch = 0, 0, 0
    pcall(function() bullet  = item:getBulletDefense()  or 0 end)
    pcall(function() bite    = item:getBiteDefense()    or 0 end)
    pcall(function() scratch = item:getScratchDefense() or 0 end)
    if bullet  >= EmpireSortConfig.ARMOUR_BULLET_MIN  then return true end
    if bite    >= EmpireSortConfig.ARMOUR_BITE_MIN    then return true end
    if scratch >= EmpireSortConfig.ARMOUR_SCRATCH_MIN then return true end
    return false
end

-- Returns an Empire bucket name for items the normal DisplayCategory logic gets
-- wrong, or nil to let the sorter classify normally.
-- Priority: explicit override > armour heuristic > nil (normal path).
function EmpireSortConfig.fulltypeBucket(item)
    if not item then return nil end
    local ft = fullTypeOf(item)
    if ft and EmpireSortConfig.FULLTYPE_BUCKET[ft] then
        return EmpireSortConfig.FULLTYPE_BUCKET[ft]
    end
    if isArmour(item) then return "Armour" end
    return nil
end

print("[EmpireSortAll] Config loaded (exclusions + NPC Crew job crates + modded-item recognition + armour detection).")
