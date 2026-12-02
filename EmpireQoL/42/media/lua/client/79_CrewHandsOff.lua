-- Empire QoL - Crew hands off (1 Dec 2026): the crew's drops are filed into the Empire store, every crew base gets its
-- collection crate, fish freezer and manure crate, and every animal zone gets a keeper, trough roles and manure
-- raking, without a click. Built on the NPC Crew mod (Bandits).
-- King: "do we really need produce crate? for all jobs surely we just have the NPC connected to our empire storage
--        system... they just put things whereever appropraite best... like if food or meat needs fridge it puts into
--        fridge space... and all these storage shows int he crew UI too economy. and again atuomae as much as possible"
--        and "i want to be as hands off as possible".
--
-- WHAT IT DOES (single player; once shortly after load, then every 10 game minutes; EmpireCrewHandsOff.auto):
--   1. ONE STORE. NPC Crew workers drop what they make into crates: the collection crate (and extra intakes), the
--      produce crate (harvest, eggs, milk, wool, butchering) and the fish crate. While this is on, those crates belong
--      to the crew alone (EmpireSortAll_Config role "drop": the sorter never files INTO them, the base index skips them)
--      and this file empties them into the right Empire home with the base sorter's own rules (EmpireSortAll.run,
--      deposit only, the crates as sources): fresh food to the fridge, raw meat and fish to the freezer, the rest where
--      the sorter files it. Only while you stand in the Empire base (the sorter files into that base) and are not busy
--      (asleep is not busy here: the crates are filed while you sleep, 2 Dec 2026).
--      Only a crate on a plain box is a drop crate (M.isDropBox): one you set by hand on a fridge, a tagged, PRIMARY or
--      affinity box keeps its Empire job, stays in Sort all and the base index, and is never filed from here.
--      STAYS where it is, because a crew job reads it there:
--        * seeds and seed packets of every crop (the farmer's seed count reads the collection and produce crate), and
--          up to KEEP_VEG_SEED of a vegetable that a field of this base sows from vegetables (field rule vegSeed);
--        * in the collection crate (the crew look for these only in crew bins and the collection crate, Lv.FeedSources):
--          animal feed an animal zone of this base allows, and the crew's tools and vessels, by NPC Crew's own tests:
--          rake, scythe, shears (Lv.TOOL_RANK), butchering knives while butchering is live, cleaning tools, milk
--          buckets, water carriers, dig, cut and felling tools: KEEP_TOOLS of each (KEEP_CARRIERS buckets and carriers);
--          plant care supplies (spray, fertilizer, compost bags, also in the produce crate): KEEP_CARE of each;
--        * what a crew standing order makes, up to the order's keep target: NPC Crew counts a line's stock only in crew
--          bins and drop crates (Storage.CountStock), so filed away the line would never reach its target. The rest
--          is filed;
--        * favourites and rotten food (the deposit never moves rot).
--      Never touched: the manure crate (its manure feeds the crew's ammo chain), delivery, ingredient and "Never touch"
--      crates (EmpireSortAll_Config section 5).
--      ONE OWNER PER BOX: NPC Crew's hauler only moves a drop crate's goods into crew bins (and delivers to order
--      crates); the sorter only moves goods between boxes that are not crew job crates. Neither puts anything into a drop
--      crate, so nothing goes back and forth. Workers still get their inputs through 69 Crew restock.
--   2. AUTO CRATES. A crew base with no collection crate gets one: the nearest EMPTY PLAIN Empire box within 45 tiles of
--      the beacon with ROOM_KG free (M.autoBoxOk: no Empire storage tag, not PRIMARY, no type affinity, not a fridge,
--      freezer, compost bin or trough, never an appliance (M.applianceOf: barbecue, stove, oven, microwave, fireplace,
--      campfire, grill, furnace, forge, kiln, generator and the like; King's log, 1 Dec 2026: the collection crate was
--      set to a Barbecue), nothing in it, no other crew job or crew label, not one you keep the crew out of). Set
--      through NPC Crew's own door (Storage.SetIntake, the "Set collection crate" button). A base with no fish crate
--      gets the nearest Empire freezer through Storage.SetFishCrate, so a catch is cold as soon as the fisher puts it
--      down; it remains normal Empire storage, available to Crew restock, cooks and hunger without a filing pass. A
--      base with an animal zone of its own and no manure crate gets one through Storage.SetDungCrate, the box nearest
--      the pens. No box
--      qualifies: nothing is set, and one halo and console line asks for an empty crate. A crate you set, changed or
--      cleared is yours and is never touched (remembered in the save). The crate this file set moves on when it is gone
--      or sits on an appliance (one console line; no box free: it stays, said once); a full collection crate stays while
--      filing is on (it is full of what the crew keep there).
--   3. ANIMALS. For every animal zone NPC Crew counts for a crew base (within 75 tiles of the beacon) and for no other of
--      your crew bases (a pen between two beacons belongs to both in NPC Crew, Lv.ZonesOfSite; it is left to you):
--        * a zone no keeper tends is added to the zone list of every keeper of this base (Interact.AssignLivestock, the
--          Animals tab's assign button); the keepers it went to are remembered by uid. A keeper on "all zones" already
--          tends it; a zone left out of "all zones" by hand stays yours, and so does one a living keeper of this base
--          had taken off by hand. A keeper who died, left the crew or stopped keeping animals is replaced by the next;
--        * every trough with no role gets one (Livestock.SetRule "troughs", the Animals tab's role buttons): a trough
--          holding water is a water trough, one holding feed a feed trough; empty troughs nearest the zone's water barrel
--          are water first, then at least one feed trough, then they alternate. Roles this file owns are balanced even
--          when every trough was pre-filled with water; contents are never deleted, the selected trough transitions to
--          feed after its water is used or emptied;
--        * manure raking is switched on (Livestock.SetRule "manure"), unless you set it for the zone or the base.
--      A trough role or raking switch you set or changed is yours. This file does not touch slaughter; the bounded hourly
--      86_CrewLivestockGovernor owns that separate decision loop and uses NPC Crew's safety gates.
--   4. One console line per change: "[EmpireCrewHandsOff] beacon x,y,z: ...". EmpireCrewHandsOff.status(player) returns
--      per base the drop crates (where, set by whom), the manure crate, each animal zone (keepers, raking, trough
--      roles) and the last items filed and where they went.
--   5. CHEAP FILING: one sorter run per pass for the Empire base you stand in, whatever number of crew bases share it.
--      A run that moves nothing backs off (the next run waits 2, 4, 8, then 12 passes: 2 game hours) until a drop
--      crate holds something new, and leaves the base index alone (EmpireSortAll.run keepCache; invalidated here only
--      when something moved).
--   SWITCH: CFG.ENABLED (false = this file does nothing and the drop crates are plain storage again). Automatic mode on by
--   default: EmpireCrewHandsOff.setAuto / isAuto / toggleAuto (EmpireQoL_CrewHandsOffToggle), saved in the save's ModData.
--
-- DESIGN (references, internal only): colony storage where haulers carry every product to the stockpile whose filter
--   wants it, and pens whose troughs and keepers are set up with the pen. Ours: NPC Crew's own doors for every write,
--   the base sorter's own rules for every filing, and a remembered "ours" mark per crate, zone and trough so a choice
--   made by hand always wins (the same rule as 59 Crew auto base and 67 Crew auto farm).
-- PERFORMANCE: nothing per frame or per tick (the start countdown removes itself). One pass every 10 game minutes. Per
--   base: a few table reads of NPC Crew's saved data, its cached zone list, one item walk of each loaded drop crate
--   (at most MAX_FILE items move), and one deposit-only sorter run when something is to be filed. The Empire boxes are
--   listed (one EmpireSortAll storage scan per pass, shared by all bases) only when a crate has to be set or moved.
-- UNVERIFIED in game: that EmpireSortAll.run with the drop crates as sources files from crates out of the player's
--   reach the way 16 Auto production does for nodes; that InventoryItem.getContainer names the box an item went to;
--   that Livestock.SetRule and Interact.AssignLivestock from this timer act like the Animals tab buttons; that
--   IsoFeedingTrough water and feed levels read as the tab shows them; the whole thing against NPC Crew 3.14.93.1.

EmpireCrewHandsOff = EmpireCrewHandsOff or {}
local M = EmpireCrewHandsOff

local CFG = {
    ENABLED       = true, -- false: no filing, no crates, no animal set-up, and the drop crates are plain storage again
    START_DELAY   = 700,  -- ticks after load before the first pass (67 Crew auto farm runs at 600)
    ROOM_KG       = 5,    -- free weight a box needs to become a crate
    MOVE_KG       = 2,    -- a crate this file set moves on when less than this is free
    IDLE_PASSES   = 6,    -- a crate with no box to take is looked at again after this many passes (one game hour)
    RANGE         = 45,   -- tiles from the beacon (NPC Crew's St.INTAKE_RANGE) when its reach call is missing
    MAX_FILE      = 200,  -- items filed from one base's drop crates in one pass
    KEEP_VEG_SEED = 20,   -- vegetables of one kind kept for a field that sows from vegetables
    KEEP_TOOLS    = 3,    -- crew tools of one kind kept in the collection crate (rake, shears, dig tool...)
    KEEP_CARRIERS = 6,    -- buckets and water carriers kept in the collection crate
    KEEP_CARE     = 10,   -- plant care supplies of one kind kept (spray, fertilizer, compost bag)
    MAX_BACKOFF   = 12,   -- passes (10 game minutes each) a filing run that moved nothing waits at most: 2 game hours
    LAST_N        = 12,   -- filed items remembered per base for status()
}
M.cfg = CFG

local TAG = "[EmpireCrewHandsOff] "
local STORE = "EmpireCrewHandsOff"
local NOT_PLAIN = { "fridge", "freezer", "icecream", "compost", "trough", "wardrobe", "clothingrack", "dresser", "medicine" }
-- appliances, fires and workstations (M.applianceOf): the appliance words of 54's NOT_STORAGE, kept here too
local APPLIANCE = { "barbecue", "bbq", "stove", "oven", "microwave", "fireplace", "campfire", "toaster", "coffee", "grill",
                    "furnace", "forge", "kiln", "smelt", "generator", "fueltank" }
-- in 54's NOT_STORAGE but not appliances (troughs and composters are NOT_PLAIN; NPC Crew's own manure crate may be a
-- composter, and the crate is never moved off one)
local NOT_APPLIANCE = { trough = true, compost = true, corpse = true }
local NO_BOX = "No free box for the crew's %s within %d tiles of the beacon. Place an empty crate there."
local FEED_GROUPS = { feed = true, grass = true, sheaf = true }   -- animal feed proper (NPC Crew's Lv.FeedInfo groups)

local told = {}   -- key -> the last line printed for it: one line per change
local idle = {}   -- key -> passes left before a crate with no box is looked at again
local last = {}   -- sk -> the last items filed { name, from, to }
local stuck = {}  -- sk -> items in the crew's crates the last filing run found no Empire home with room for
local seedSet = nil
local backoff = {}   -- Empire base key -> { gap, skip, seen = { [item id] = true } }: filing runs that moved nothing

function M.resetSession() told, idle, last, stuck, seedSet, backoff = {}, {}, {}, {}, nil, {} end

local function isFn(t, k) return type(t) == "table" and type(t[k]) == "function" end

local function mpClient()
    local mp = false
    pcall(function() mp = isClient() == true end)
    return mp
end

local function say(key, msg)
    if told[key] == msg then return false end
    told[key] = msg
    print(TAG .. msg)
    return true
end

local function store()
    local d = nil
    pcall(function() d = ModData.getOrCreate(STORE) end)
    if type(d) ~= "table" then return nil end
    for _, k in ipairs({ "intake", "intakeHand", "fish", "fishHand", "dung", "dungHand", "keeper", "keeperHand", "trough", "troughHand",
                         "manure", "manureHand" }) do
        if type(d[k]) ~= "table" then d[k] = {} end
    end
    return d
end

local function sub(t, k)
    local s = t[k]
    if type(s) ~= "table" then s = {}; t[k] = s end
    return s
end

function M.isAuto() local d = store(); return not (d and d.auto == false) end

-- true while the crew's drop crates belong to the crew and this file files them (EmpireSortAll_Config reads it)
function M.filing()
    if not CFG.ENABLED or type(BanditsNPC) ~= "table" or mpClient() then return false end
    return M.isAuto()
end

-- while filing, a drop crate is best a plain box (a fridge as a drop crate would hide its food from the base index)
function M.plainDrops() return M.filing() end

local function ctypeOf(c)
    local ct = ""
    pcall(function() ct = tostring(c:getType() or "") end)
    return ct
end

local function hasWord(s, words)
    s = string.lower(s or "")
    for _, w in ipairs(words) do
        if s:find(w, 1, true) then return true end
    end
    return false
end

-- the appliance a container is part of (a barbecue, stove, oven, fireplace, campfire, furnace, forge, kiln,
-- generator...), as the game names it, or nil. Never a crew crate (King's log, 1 Dec 2026: the collection crate was set
-- to a Barbecue). The words are 54's EmpireCrewQoL.NOT_STORAGE when 54 is loaded, and APPLIANCE (the same appliance
-- words) always, so this holds without 54; matched in the container type, as 54 matches them.
function M.applianceOf(c)
    if not c then return nil end
    local ct = string.lower(ctypeOf(c))
    local lists = { APPLIANCE }
    local Q = EmpireCrewQoL
    if type(Q) == "table" and type(Q.NOT_STORAGE) == "table" then lists[2] = Q.NOT_STORAGE end
    for _, list in ipairs(lists) do
        for _, w in ipairs(list) do
            if type(w) == "string" and w ~= "" and not NOT_APPLIANCE[w] and ct:find(w, 1, true) then return ct end
        end
    end
    return nil
end

-- a plain box: no Empire storage tag, not marked PRIMARY, and not a fridge, freezer, compost bin, trough, an appliance
-- (M.applianceOf) or a box the sorter gives a job by its type (wardrobe, clothing rack, dresser, medicine cabinet).
-- EmpireSortAll keys both marks by "x|y|z|type" (EmpireSortAll_Client containerKey).
function M.isPlainBox(c)
    if not c then return false end
    local ct = ctypeOf(c)
    if hasWord(ct, NOT_PLAIN) or M.applianceOf(c) then return false end
    local key = nil
    pcall(function()
        local sq = c:getParent():getSquare()
        key = sq:getX() .. "|" .. sq:getY() .. "|" .. sq:getZ() .. "|" .. ct
    end)
    if key then
        for _, name in ipairs({ "EmpireStorageTags", "EmpireStoragePrimary" }) do
            local t = nil
            pcall(function() t = ModData.getOrCreate(name) end)
            local v = type(t) == "table" and t[key] or nil
            if v ~= nil and v ~= "" and v ~= false then return false end
        end
    end
    return true
end

-- a box an automatic crate may go on (the collection, manure and produce crate): an Empire storage row (Storage.list)
-- of an untagged general box, not PRIMARY, with nothing in it, no crew job (EmpireSortConfig.crewRoleOf) and plain.
function M.autoBoxOk(row)
    if type(row) ~= "table" or not row.c or row.canTag == false then return false end
    if row.kind ~= "general" or row.primary == true then return false end
    if (tonumber(row.items) or 0) ~= 0 then return false end
    if isFn(EmpireSortConfig, "crewRoleOf") then
        local r = nil
        pcall(function() r = EmpireSortConfig.crewRoleOf(row.c) end)
        if r ~= nil then return false end
    end
    return M.isPlainBox(row.c)
end

-- the sentence for a crate with no box to go on (halo and console)
function M.noBoxText(name) return string.format(NO_BOX, name, CFG.RANGE) end

-- true when the crew crate at key may be the crew's alone, a drop or manure crate (EmpireSortAll_Config reads it): its
-- box is plain. A crate you set on a fridge, a tagged, PRIMARY or affinity box keeps that box's Empire job. A crate whose
-- tile isn't loaded counts as plain (the sorter can't reach it either); the claims are rebuilt every 10 seconds.
function M.isDropBox(key)
    local St = type(BanditsNPC) == "table" and BanditsNPC.Storage or nil
    if not (isFn(St, "ParseKey") and isFn(St, "ResolveBin")) then return true end
    local c = nil
    pcall(function()
        local pk = St.ParseKey(key)
        if pk then c = St.ResolveBin(pk) end
    end)
    if not c then return true end
    return M.isPlainBox(c)
end

local function halo(player, msg)
    pcall(function()
        HaloTextHelper.addTextWithArrow(player or getSpecificPlayer(0), msg, "[br/]", false, HaloTextHelper.getColorRed())
    end)
end

local function claimsChanged()
    pcall(function()
        if isFn(EmpireSortConfig, "crewClaimsChanged") then EmpireSortConfig.crewClaimsChanged() end
    end)
end

-- ---------- NPC Crew ----------
local function api()
    local B = BanditsNPC
    if type(B) ~= "table" then return nil, "NPC Crew isn't running" end
    local St, R = B.Storage, B.BeaconRegistry
    if not (isFn(St, "BinKey") and isFn(St, "ParseKey") and isFn(St, "AddressOf") and isFn(St, "ResolveBin")) then
        return nil, "NPC Crew storage isn't loaded"
    end
    if not (isFn(R, "Sites") and isFn(R, "KeyFor")) then return nil, "NPC Crew bases aren't loaded" end
    return { B = B, St = St, R = R, Lv = B.Livestock, Fm = B.Farm, Q = B.Squad, I = B.Interact }
end

function M.ready() return api() ~= nil end

local function keeperOn(a)
    local on = true
    if isFn(a.B, "KeeperEnabled") then pcall(function() on = a.B.KeeperEnabled() == true end) end
    return on
end

local function mySites(a)
    local list = nil
    if isFn(a.R, "MySites") then pcall(function() list = a.R.MySites() end) end
    if type(list) ~= "table" then
        list = {}
        pcall(function() for _, s in pairs(a.R.Sites()) do list[#list + 1] = s end end)
    end
    local out = {}
    for _, s in ipairs(list) do
        if type(s) == "table" and type(s.x) == "number" and type(s.y) == "number" then out[#out + 1] = s end
    end
    table.sort(out, function(p, q)
        if p.x ~= q.x then return p.x < q.x end
        if p.y ~= q.y then return p.y < q.y end
        return (p.z or 0) < (q.z or 0)
    end)
    return out
end

local function fresh(a, sk, site)
    local s = nil
    pcall(function() s = a.R.Sites()[sk] end)
    if type(s) == "table" then return s end
    return site
end

local function storageOf(site)
    return type(site) == "table" and type(site.storage) == "table" and site.storage or {}
end

local function resolveKey(a, key)
    local pk = a.St.ParseKey(key)
    if not pk then return nil, "gone" end
    local c, state = nil, nil
    local ok = pcall(function() c, state = a.St.ResolveBin(pk) end)
    if not ok then return nil, "unknown" end
    return c, state
end

local function keyXY(a, key)
    local pk = nil
    pcall(function() pk = a.St.ParseKey(key) end)
    if type(pk) ~= "table" then return nil end
    return pk.x, pk.y, pk.z or 0
end

local function inReach(a, site, x, y)
    local far = nil
    if isFn(a.St, "YieldCrateReach") then
        pcall(function()
            local _d
            _d, far = a.St.YieldCrateReach(site, x, y, CFG.RANGE)
        end)
    end
    if far == nil then
        local dx, dy = x - site.x, y - site.y
        return dx * dx + dy * dy <= CFG.RANGE * CFG.RANGE
    end
    return far == false
end

-- ---------- Empire boxes ----------
local function storageRows(ctx)
    if ctx.rows then return ctx.rows end
    ctx.rows = {}
    local ES = EmpireSortAll
    if type(ES) == "table" and isFn(ES.storage, "list") then
        local ok, r = pcall(ES.storage.list, ctx.player)
        if ok and type(r) == "table" then
            ctx.rows = r
        elseif not ok then
            say("rows", "Empire storage list failed: " .. tostring(r))
        end
    end
    return ctx.rows
end

local function rowKey(a, row)
    if row._hoAddr == nil then
        local ad = nil
        pcall(function() ad = a.St.AddressOf(row.c) end)
        row._hoAddr = ad or false
        if ad then row._hoKey = a.St.BinKey(ad.x, ad.y, ad.z or 0, ad.idx or 1) end
    end
    if not row._hoAddr then return nil, nil end
    return row._hoAddr, row._hoKey
end

local function roomOf(a, c, row)
    local free = nil
    if isFn(a.St, "FreeWeight") then pcall(function() free = a.St.FreeWeight(c, nil) end) end
    if type(free) ~= "number" and type(row) == "table" and tonumber(row.cap) and tonumber(row.cap) > 0 then
        free = tonumber(row.cap) - (tonumber(row.used) or 0)
    end
    if type(free) == "number" then return free end
    return nil
end

-- a box with any crew job or crew label (a labelled crew bin keeps its label), or one you keep the crew out of
local function busy(a, s, claims, key)
    if s.intake == key or s.fishCrate == key or s.yieldCrate == key or s.dungCrate == key then return true end
    if type(s.intakes) == "table" and s.intakes[key] ~= nil then return true end
    if type(s.orders) == "table" and s.orders[key] ~= nil then return true end
    if type(s.manual) == "table" and s.manual[key] ~= nil then return true end
    if claims[key] ~= nil then return true end
    if isFn(a.St, "ParkedSupply") then
        local parked = false
        pcall(function() parked = a.St.ParkedSupply(key) == true end)
        if parked then return true end
    end
    return false
end

local function claimsAt(a, site)
    local claims = {}
    if isFn(a.St, "ClaimedBins") then
        pcall(function() claims = a.St.ClaimedBins(site.x, site.y, site.z or 0) or {} end)
    end
    return claims
end

local function tiles(dist)
    local t = math.floor(dist + 0.5)
    if t == 1 then return "1 tile" end
    return t .. " tiles"
end

local function label(row, ad)
    return tostring(row.title or "box") .. " at " .. math.floor(ad.x) .. "," .. math.floor(ad.y)
end

-- ---------- crates: one rule for the collection crate and the manure crate ----------
-- spec = { name, rec (d table), hand (d table), current(site), set(site, key), list(ctx, site, skip) -> candidates }
local function cratePass(a, ctx, d, site, sk, spec)
    if spec.hand[sk] then return end
    local where = "beacon " .. sk .. ": "
    local ck = sk .. "|" .. spec.id
    local cur = spec.current(site)
    local rec = spec.rec[sk]
    if cur ~= nil and rec ~= cur then
        spec.hand[sk] = true
        spec.rec[sk] = nil
        say(ck, where .. spec.name .. " " .. (rec and "changed" or "set") .. " by hand, so it's yours; it won't be touched")
        return
    end
    local why, on = "none", nil
    if cur == nil and rec ~= nil then
        local _c, state = resolveKey(a, rec)
        if state == "ok" then
            spec.hand[sk] = true
            spec.rec[sk] = nil
            say(ck, where .. spec.name .. " cleared by hand, so it's yours; no new one will be set")
            return
        end
        if state ~= "gone" then return end   -- its tile isn't loaded: decide when it is
        spec.rec[sk] = nil
        why = "gone"
    elseif cur ~= nil then
        local c, state = resolveKey(a, cur)
        if state == "gone" then
            why = "gone"
        elseif c then
            on = M.applianceOf(c)
            if on then
                why = "appliance"   -- set on a barbecue or the like before appliances were ruled out: it moves to a box
            else
                local free = roomOf(a, c, nil)
                if type(free) ~= "number" or free >= CFG.MOVE_KG then return end
                if spec.stayFull and spec.stayFull() then
                    -- filing empties it every pass: still full means it holds what the crew keep there (or the store is
                    -- full)
                    say(ck, where .. spec.name .. " is full; it stays where it is (what the crew keep there fills it, or"
                        .. " the Empire boxes have no room)")
                    return
                end
                why = "full"
            end
        else
            return   -- not loaded or unreadable: left as it is
        end
    end
    if (idle[ck] or 0) > 0 then idle[ck] = idle[ck] - 1; return end
    local list = spec.list(ctx, site, cur)
    local lastCode = nil
    for _, cand in ipairs(list) do
        local ok, code = false, nil
        local okc, err = pcall(function() ok, code = spec.set(fresh(a, sk, site), cand.key) end)
        if not okc then code = "error " .. tostring(err) end
        if ok == true then
            spec.rec[sk] = cand.key
            ctx.changes = ctx.changes + 1
            claimsChanged()
            local lead = spec.name .. " set to "
            if why == "full" then lead = spec.name .. " was full, moved to "
            elseif why == "gone" then lead = spec.name .. " was gone, moved to "
            elseif why == "appliance" then lead = spec.name .. " was on a " .. on .. ", moved to " end
            say(ck, where .. lead .. cand.label .. " (" .. cand.why .. ", " .. tiles(cand.dist) .. " from the " .. spec.from .. ")")
            return
        end
        lastCode = code
    end
    idle[ck] = CFG.IDLE_PASSES
    local lead = ""
    if why == "full" then lead = "The " .. spec.name .. " is full. " elseif why == "gone" then lead = "The " .. spec.name .. " is gone. "
    elseif why == "appliance" then lead = "The " .. spec.name .. " is on a " .. on .. "; it stays there until a box is free. " end
    if #list == 0 then
        local msg = lead .. (spec.noBox and spec.noBox() or M.noBoxText(spec.name))
        if say(ck, where .. msg) then halo(ctx.player, msg) end
    else
        lead = "no " .. spec.name .. " yet: "
        if why == "full" then lead = spec.name .. " is full and " elseif why == "gone" then lead = spec.name .. " is gone and "
        elseif why == "appliance" then lead = spec.name .. " is on a " .. on .. " and " end
        say(ck, where .. lead .. "NPC Crew refused every box (last: " .. tostring(lastCode) .. ")")
    end
end

-- boxes for the collection crate, nearest the beacon first: empty plain boxes only (M.autoBoxOk)
local function intakeCandidates(a, ctx, site, skip)
    local s = storageOf(site)
    local claims = claimsAt(a, site)
    local out = {}
    for _, row in ipairs(storageRows(ctx)) do
        local ad, key = nil, nil
        if M.autoBoxOk(row) then ad, key = rowKey(a, row) end
        if ad and key and key ~= skip and inReach(a, site, ad.x, ad.y) and not busy(a, s, claims, key) then
            local free = roomOf(a, row.c, row)
            if free and free >= CFG.ROOM_KG then
                local dx, dy = ad.x - site.x, ad.y - site.y
                out[#out + 1] = { key = key, dist = math.sqrt(dx * dx + dy * dy), label = label(row, ad), why = "empty plain box" }
            end
        end
    end
    table.sort(out, function(p, q)
        if p.dist ~= q.dist then return p.dist < q.dist end
        return p.key < q.key
    end)
    return out
end

local function zoneDist(a, groups, x, y, site)
    local best = nil
    if isFn(a.Lv, "ZoneDist") then
        for _, g in ipairs(groups) do
            for i, zone in ipairs(type(g.zones) == "table" and g.zones or {}) do
                local dd = nil
                pcall(function() dd = a.Lv.ZoneDist((g.keys or {})[i], zone, x, y) end)
                if type(dd) == "number" and (best == nil or dd < best) then best = dd end
            end
        end
    end
    if best == nil then
        local dx, dy = x - site.x, y - site.y
        best = math.sqrt(dx * dx + dy * dy)
    end
    return best
end

-- boxes for the manure crate, nearest the pens first: empty plain boxes only (M.autoBoxOk; a compost bin keeps its
-- compost job). Inside the Empire base (the storage list is the base's boxes).
local function dungCandidates(a, ctx, site, skip, groups)
    local s = storageOf(site)
    local claims = claimsAt(a, site)
    local out = {}
    for _, row in ipairs(storageRows(ctx)) do
        local ad, key = nil, nil
        if M.autoBoxOk(row) then ad, key = rowKey(a, row) end
        if ad and key and key ~= skip and inReach(a, site, ad.x, ad.y) and not busy(a, s, claims, key) then
            local free = roomOf(a, row.c, row)
            if free and free >= CFG.ROOM_KG then
                out[#out + 1] = { key = key, dist = zoneDist(a, groups, ad.x, ad.y, site), label = label(row, ad),
                                  why = "empty plain box" }
            end
        end
    end
    table.sort(out, function(p, q)
        if p.dist ~= q.dist then return p.dist < q.dist end
        return p.key < q.key
    end)
    return out
end

local function intakePass(a, ctx, d, site, sk)
    if not isFn(a.St, "SetIntake") then say("nointake", "collection crates: NPC Crew's Storage.SetIntake is missing"); return end
    cratePass(a, ctx, d, site, sk, {
        id = "intake", name = "collection crate", need = "Empire box", from = "beacon", rec = d.intake, hand = d.intakeHand,
        current = function(st) local k = storageOf(st).intake; if type(k) == "string" and k ~= "" then return k end return nil end,
        set = function(st, key) return a.St.SetIntake(st, key) end,
        list = function(c, st, skip) return intakeCandidates(a, c, st, skip) end,
        stayFull = function() return M.filing() end,
    })
end

-- The fish crate is an Empire freezer, not another warm landing box. NPC Crew deliberately allows its fish target to
-- be any existing container; SetFishCrate dissolves a same-base generic crew-bin label and makes the target the fisher's
-- fixed drop. It stays a normal Empire freezer (M.isDropBox is false for cold storage), so cooks and the hunger/restock
-- layer see the catch immediately and no sorter pass is needed to make it safe.
local function fishCandidates(a, ctx, site, skip)
    local s = storageOf(site)
    local claims = claimsAt(a, site)
    local out = {}
    for _, row in ipairs(storageRows(ctx)) do
        local kind = string.lower(tostring(row.kind or ""))
        local ad, key = nil, nil
        if kind == "freezer" then ad, key = rowKey(a, row) end
        if ad and key and key ~= skip and inReach(a, site, ad.x, ad.y) then
            local why = claims[key]
            local ownRole = s.intake == key or s.yieldCrate == key or s.dungCrate == key
                or (type(s.intakes) == "table" and s.intakes[key] ~= nil)
                or (type(s.orders) == "table" and s.orders[key] ~= nil)
            local parked = false
            if isFn(a.St, "ParkedSupply") then pcall(function() parked = a.St.ParkedSupply(key) == true end) end
            -- "bin" is a generic NPC Crew category on this freezer. SetFishCrate is the official newest-choice-wins
            -- door and removes that label. Every dedicated role is preserved and rejected.
            if not ownRole and not parked and (why == nil or why == "bin") then
                local free = roomOf(a, row.c, row)
                if free and free >= CFG.ROOM_KG then
                    local dx, dy = ad.x - site.x, ad.y - site.y
                    out[#out + 1] = { key = key, dist = math.sqrt(dx * dx + dy * dy), free = free,
                                      label = label(row, ad), why = "Empire freezer" }
                end
            end
        end
    end
    table.sort(out, function(p, q)
        if p.dist ~= q.dist then return p.dist < q.dist end
        if p.free ~= q.free then return p.free > q.free end
        return p.key < q.key
    end)
    return out
end

local function fishNeeded(a, site, sk)
    local zone = nil
    local SR = a.B.SiteRules
    if isFn(SR, "FishZone") then pcall(function() zone = SR.FishZone(site) end) end
    if zone ~= nil then return true end
    if isFn(a.Q, "Collect") then
        local crew = {}
        pcall(function() crew = a.Q.Collect(nil) or {} end)
        for _, e in ipairs(crew) do
            local b = type(e) == "table" and e.brain or nil
            if type(b) == "table" and b.fishSite == sk then return true end
        end
    end
    return false
end

local function fishPass(a, ctx, d, site, sk)
    -- Do not reserve a freezer at every crew beacon. A new target is needed only for a base that actually has a
    -- fishing zone or an assigned fisher. An existing/manual target and one already owned here are still monitored.
    local cur = storageOf(site).fishCrate
    if (type(cur) ~= "string" or cur == "") and d.fish[sk] == nil and not fishNeeded(a, site, sk) then return end
    if not isFn(a.St, "SetFishCrate") then
        say("nofish", "fish freezers: NPC Crew's Storage.SetFishCrate is missing")
        return
    end
    cratePass(a, ctx, d, site, sk, {
        id = "fish", name = "fish freezer", from = "beacon", rec = d.fish, hand = d.fishHand,
        current = function(st) local k = storageOf(st).fishCrate; if type(k) == "string" and k ~= "" then return k end return nil end,
        set = function(st, key) return a.St.SetFishCrate(st, key) end,
        list = function(c, st, skip) return fishCandidates(a, c, st, skip) end,
        noBox = function()
            return "No Empire freezer with room for the crew's fish within " .. CFG.RANGE
                .. " tiles of the beacon. Add freezer space there."
        end,
    })
end

local function dungPass(a, ctx, d, site, sk, groups)
    if not isFn(a.St, "SetDungCrate") then say("nodung", "manure crates: NPC Crew's Storage.SetDungCrate is missing"); return end
    cratePass(a, ctx, d, site, sk, {
        id = "dung", name = "manure crate", need = "Empire box", from = "pens", rec = d.dung, hand = d.dungHand,
        current = function(st) local k = storageOf(st).dungCrate; if type(k) == "string" and k ~= "" then return k end return nil end,
        set = function(st, key) return a.St.SetDungCrate(st, key) end,
        list = function(c, st, skip) return dungCandidates(a, c, st, skip, groups) end,
    })
end

-- ---------- animals ----------
local function zoneName(g) return tostring(g.name or g.lead) end

local function uidOf(e)
    local b = type(e) == "table" and e.brain or nil
    local u = (type(e) == "table" and e.uid) or (type(b) == "table" and (b.npcUid or b.id)) or nil
    if u == nil then return nil end
    return tostring(u)
end

-- true when the brain keeps animals at this base (an assignment with zones, or "all zones")
local function keeperHere(a, b, sk)
    local lv = type(b) == "table" and b.livestock or nil
    if type(lv) ~= "table" or lv.s ~= sk then return false end
    local has = true
    if isFn(a.Lv, "HasAssignment") then pcall(function() has = a.Lv.HasAssignment(b) == true end) end
    return has
end

-- The keepers this file gave a zone, by uid, came back with no keeper for it. A keeper of this base who still lives and
-- keeps animals here had the zone taken off by hand: true. One who died, left the crew, went to another base or keeps
-- no animals any more: false (the next keeper takes the zone).
local function takenOffByHand(a, sk, mine)
    if type(mine) ~= "table" then return false end
    local crew = {}
    pcall(function() crew = a.Q.Collect(nil) or {} end)
    for _, e in ipairs(crew) do
        local u = uidOf(e)
        if u and mine[u] and keeperHere(a, e.brain, sk) then return true end
    end
    return false
end

local function keeperStep(a, ctx, d, site, sk, g)
    local Lv = a.Lv
    if not (isFn(Lv, "KeepersOf") and isFn(a.I, "AssignLivestock") and isFn(a.Q, "Collect")) then return end
    local lead = tostring(g.lead)
    local hand, ours = sub(d.keeperHand, sk), sub(d.keeper, sk)
    if hand[lead] then return end
    local where = "beacon " .. sk .. " zone " .. zoneName(g) .. ": "
    local kk = sk .. "|keeper|" .. lead
    local keepers = {}
    pcall(function() keepers = Lv.KeepersOf(site, g.lead) or {} end)
    if #keepers > 0 then
        -- remember who tends a zone this file set up, so a keeper later taken off by hand is told from one who died
        if ours[lead] then
            local now, same, n = {}, type(ours[lead]) == "table", 0
            for _, e in ipairs(keepers) do
                local u = uidOf(e)
                if u then now[u] = true; n = n + 1; if same and not ours[lead][u] then same = false end end
            end
            if same then for u in pairs(ours[lead]) do if not now[u] then same = false end end end
            if n > 0 and not same then ours[lead] = now end
        end
        return
    end
    if ours[lead] then
        if takenOffByHand(a, sk, ours[lead]) then
            hand[lead] = true
            ours[lead] = nil
            say(kk, where .. "taken off its keeper by hand, so it's yours; no keeper will be added")
            return
        end
        ours[lead] = nil
        say(kk, where .. "its keeper died, left or stopped keeping animals here; the next keeper takes it")
    end
    local crew = {}
    pcall(function()
        crew = a.Q.Collect(function(b)
            local lv = type(b) == "table" and b.livestock or nil
            return type(lv) == "table" and lv.s == sk
        end) or {}
    end)
    local list = {}
    for _, e in ipairs(crew) do
        local lv = e.brain and e.brain.livestock
        if type(lv) == "table" and lv.all == true then
            hand[lead] = true
            say(kk, where .. "left out of a keeper's \"all zones\" by hand, so it's yours; no keeper will be added")
            return
        end
        local has = true
        if isFn(Lv, "HasAssignment") then pcall(function() has = Lv.HasAssignment(e.brain) == true end) end
        if has then list[#list + 1] = e end
    end
    if #list == 0 then
        say(kk, where .. "no animal keeper at this base yet (Crew auto jobs gives one, or assign one in the Animals tab)")
        return
    end
    local names, uids, waiting, lastCode = {}, {}, 0, nil
    for _, e in ipairs(list) do
        if e.zombie and not e.away then
            local ok, code = false, nil
            local okc, err = pcall(function() ok, code = a.I.AssignLivestock(e.zombie, sk, g.lead) end)
            if not okc then code = "error " .. tostring(err) end
            if ok == true then
                names[#names + 1] = tostring(e.name or "?")
                local u = uidOf(e)
                if u then uids[u] = true end
            else
                lastCode = code
            end
        else
            waiting = waiting + 1
        end
    end
    if #names > 0 then
        ours[lead] = uids
        ctx.changes = ctx.changes + 1
        say(kk, where .. "now tended by " .. table.concat(names, ", ") .. " (the base's animal keeper"
            .. (#names == 1 and "" or "s") .. ")")
    elseif waiting > 0 and lastCode == nil then
        say(kk, where .. "no keeper; this base's keepers are away, it tries again when one is near")
    else
        say(kk, where .. "no keeper; NPC Crew refused the keepers (last: " .. tostring(lastCode) .. ")")
    end
end

local function troughStep(a, ctx, d, site, sk, g)
    local Lv = a.Lv
    if not (isFn(Lv, "TroughsOf") and isFn(Lv, "TroughFill") and isFn(Lv, "TroughRole") and isFn(Lv, "SetRule")) then return end
    if g.loaded == false then return end   -- not every zone piece is loaded: the troughs can't all be read
    local troughs = {}
    local okT, err = pcall(function()
        local list, e = Lv.TroughsOf(g)
        if e then error(e) end
        troughs = list or {}
    end)
    if not okT or #troughs == 0 then return end
    local lead = tostring(g.lead)
    local ours, hand = sub(d.trough, sk), sub(d.troughHand, sk)
    local where = "beacon " .. sk .. " zone " .. zoneName(g) .. ": "
    local have = { w = 0, f = 0 }
    local open = {}
    local known = {}
    for _, t in ipairs(troughs) do
        local role = nil
        pcall(function() role = Lv.TroughRole(sk, g.lead, t.key) end)
        local mine = ours[t.key]
        if mine and role ~= mine then
            ours[t.key] = nil
            hand[t.key] = true
            say(sk .. "|trough|" .. t.key, where .. "trough at " .. t.key .. " changed by hand, so it's yours")
        end
        if role == "w" or role == "f" then
            have[role] = have[role] + 1
            known[#known + 1] = { t = t, role = role, auto = (ours[t.key] == role) }
        elseif not hand[t.key] then
            open[#open + 1] = t
        end
    end
    -- the zone's water barrel, when it has one, is the water source the keeper fills from
    local wx, wy = nil, nil
    if isFn(Lv, "Barrel") then
        pcall(function()
            local _o, _st, info = Lv.Barrel(sk, g.lead)
            if type(info) == "table" and tonumber(info.x) and tonumber(info.y) then wx, wy = tonumber(info.x), tonumber(info.y) end
        end)
    end
    local plan, empty = {}, {}
    for _, t in ipairs(open) do
        local fill = nil
        pcall(function() fill = Lv.TroughFill(t.t) end)
        local content = type(fill) == "table" and fill.content or "?"
        if content == "water" then
            plan[#plan + 1] = { t = t, role = "w", why = "holds water", fill = fill }
        elseif content == "feed" then
            plan[#plan + 1] = { t = t, role = "f", why = "holds feed", fill = fill }
        elseif content == "empty" then
            local dd = 0
            if wx then
                local dx, dy = (t.x or 0) - wx, (t.y or 0) - wy
                dd = math.sqrt(dx * dx + dy * dy)
            end
            empty[#empty + 1] = { t = t, dist = dd, fill = fill }
        end   -- "?": unreadable, looked at again next pass
    end
    for _, p in ipairs(plan) do have[p.role] = have[p.role] + 1 end
    table.sort(empty, function(p, q)
        if p.dist ~= q.dist then return p.dist < q.dist end
        return tostring(p.t.key) < tostring(q.t.key)
    end)
    for _, e in ipairs(empty) do
        local role, why
        if have.w == 0 then role, why = "w", (wx and "nearest the water barrel" or "the zone had no water trough")
        elseif have.f == 0 then role, why = "f", "the zone had no feed trough"
        elseif have.w <= have.f then role, why = "w", "empty, evens out water and feed"
        else role, why = "f", "empty, evens out water and feed" end
        have[role] = have[role] + 1
        plan[#plan + 1] = { t = e.t, role = role, why = why, fill = e.fill }
    end
    -- A pen full of pre-filled water troughs used to receive only water roles forever. That leaves an animal keeper with
    -- nowhere to put feed (the exact six-water-trough failure in King's 2 Dec save). Balance only roles this automation owns:
    -- hand-set roles remain untouchable. Existing auto roles are eligible too, so an old save repairs itself. Prefer the
    -- emptiest source trough; changing the role does not delete its contents, it simply reserves that trough for the other
    -- supply once the current contents are used/emptied. One trough cannot do both, so it is left as its observed role.
    for _, p in ipairs(plan) do known[#known + 1] = { t = p.t, role = p.role, auto = true, plan = p, fill = p.fill } end
    if #troughs >= 2 then
        local function amount(e)
            local f = e.fill
            if type(f) ~= "table" then pcall(function() f = Lv.TroughFill(e.t.t) end) end
            if type(f) ~= "table" then return 1000000000 end
            if f.content == "empty" then return 0 end
            if e.role == "w" then
                if tonumber(f.pct) then return tonumber(f.pct) end
                if tonumber(f.water) then return tonumber(f.water) end
            else
                if tonumber(f.feed) then return tonumber(f.feed) end
                if tonumber(f.items) then return tonumber(f.items) end
            end
            return 1000000000
        end
        local function flip(from, to)
            local cands = {}
            for _, e in ipairs(known) do if e.auto and e.role == from then cands[#cands + 1] = e end end
            table.sort(cands, function(p, q)
                local pa, qa = amount(p), amount(q)
                if pa ~= qa then return pa < qa end
                return tostring(p.t.key) < tostring(q.t.key)
            end)
            local e = cands[1]
            if not e then return false end
            local why = (to == "f") and "balances the pen: it had no room for feed" or
                "balances the pen: it had no water trough"
            if e.plan then
                e.plan.role, e.plan.why = to, why
            else
                plan[#plan + 1] = { t = e.t, role = to, why = why, fill = e.fill }
            end
            e.role = to
            have[from], have[to] = have[from] - 1, have[to] + 1
            return true
        end
        while have.w > have.f + 1 do if not flip("w", "f") then break end end
        while have.f > have.w + 1 do if not flip("f", "w") then break end end
    end
    if #plan == 0 then return end
    for _, p in ipairs(plan) do
        local ok, code = false, nil
        local okc, e2 = pcall(function() ok, code = Lv.SetRule(sk, g.lead, "troughs", p.role, p.t.key) end)
        if not okc then code = "error " .. tostring(e2) end
        local tk = sk .. "|trough|" .. p.t.key
        if ok == true then
            ours[p.t.key] = p.role
            ctx.changes = ctx.changes + 1
            say(tk, where .. "trough at " .. p.t.key .. " is now a " .. (p.role == "w" and "water" or "feed") .. " trough (" .. p.why .. ")")
        else
            say(tk, where .. "trough at " .. p.t.key .. ": NPC Crew refused the role (" .. tostring(code) .. ")")
        end
    end
end

local function manureStep(a, ctx, d, site, sk, g)
    local Lv = a.Lv
    if not (isFn(Lv, "SetRule") and isFn(Lv, "Rule")) then return end
    local lead = tostring(g.lead)
    local ours, hand = sub(d.manure, sk), sub(d.manureHand, sk)
    if hand[lead] then return end
    local where = "beacon " .. sk .. " zone " .. zoneName(g) .. ": "
    local mk = sk .. "|manure|" .. lead
    if ours[lead] then
        local on = nil
        pcall(function() on = Lv.Rule(sk, g.lead, "manure") end)
        if on ~= true then
            ours[lead] = nil
            hand[lead] = true
            say(mk, where .. "manure raking switched off by hand, so it's yours")
        end
        return
    end
    -- set by you, for this zone or as the base's default: yours
    local zoneV, defV = nil, nil
    pcall(function()
        local zr = isFn(Lv, "ZoneRec") and Lv.ZoneRec(sk, g.lead) or nil
        if type(zr) == "table" then zoneV = zr.manure end
        local sr = isFn(Lv, "SiteRec") and Lv.SiteRec(sk) or nil
        if type(sr) == "table" and type(sr.def) == "table" then defV = sr.def.manure end
    end)
    if zoneV ~= nil or defV ~= nil then
        hand[lead] = true
        return
    end
    local ok, code = false, nil
    local okc, err = pcall(function() ok, code = Lv.SetRule(sk, g.lead, "manure", true) end)
    if not okc then code = "error " .. tostring(err) end
    if ok == true then
        ours[lead] = true
        ctx.changes = ctx.changes + 1
        say(mk, where .. "manure raking on (the keeper rakes it into the manure crate; needs a rake in crew storage)")
    else
        say(mk, where .. "NPC Crew refused manure raking (" .. tostring(code) .. ")")
    end
end

local function zonesOf(a, site)
    local groups = {}
    if isFn(a.Lv, "ZonesOfSite") then
        pcall(function()
            local list = a.Lv.ZonesOfSite(site)
            if type(list) == "table" then groups = list end
        end)
    end
    return groups
end

-- Your crew bases' animal zones: { [sk] = groups } and { [zone key] = how many of your crew bases count it }. NPC Crew
-- gives a zone to every base within 75 tiles of it (Lv.ZonesOfSite, no owner), so a pen between two beacons is in both.
local function zoneOwners(a, sites)
    local bySite, owners = {}, {}
    if not isFn(a.Lv, "ZonesOfSite") then return bySite, owners end
    for _, site in ipairs(sites) do
        local sk = a.R.KeyFor(site.x, site.y, site.z or 0)
        local groups = zonesOf(a, site)
        bySite[sk] = groups
        local seen = {}
        for _, g in ipairs(groups) do
            if type(g) == "table" then
                for _, k in ipairs(type(g.keys) == "table" and g.keys or { g.lead }) do
                    k = tostring(k)
                    if not seen[k] then seen[k] = true; owners[k] = (owners[k] or 0) + 1 end
                end
            end
        end
    end
    return bySite, owners
end

-- true when another of your crew bases counts any piece of this zone too
local function shared(owners, g)
    for _, k in ipairs(type(g.keys) == "table" and g.keys or { g.lead }) do
        if (owners[tostring(k)] or 0) > 1 then return true end
    end
    return false
end
M.zoneOwners = zoneOwners

local function animalPass(a, ctx, d, site, sk)
    if not isFn(a.Lv, "ZonesOfSite") then return end
    local groups = (ctx.zones and ctx.zones[sk]) or zonesOf(a, site)
    if #groups == 0 then return end
    if not keeperOn(a) then
        say("keeperoff", "animals: NPC Crew's animal keeping is switched off, nothing set up")
        return
    end
    -- only the zones this base alone owns: a pen another crew base counts too is left to you (keepers, troughs, raking)
    local own = {}
    for _, g in ipairs(groups) do
        if type(g) == "table" and g.lead ~= nil then
            if shared(ctx.owners or {}, g) then
                say(sk .. "|shared|" .. tostring(g.lead), "beacon " .. sk .. " zone " .. zoneName(g) .. ": also counts for"
                    .. " another of your crew bases (within 75 tiles of both beacons), so it's left to you: no keeper, trough"
                    .. " or raking is set")
            else
                own[#own + 1] = g
            end
        end
    end
    if #own == 0 then return end
    local ok, err = pcall(dungPass, a, ctx, d, site, sk, own)
    if not ok then say(sk .. "|derr", "beacon " .. sk .. ": manure crate failed: " .. tostring(err)) end
    for _, g in ipairs(own) do
        do
            ok, err = pcall(keeperStep, a, ctx, d, fresh(a, sk, site), sk, g)
            if not ok then say(sk .. "|kerr|" .. tostring(g.lead), "beacon " .. sk .. ": keeper failed: " .. tostring(err)) end
            ok, err = pcall(troughStep, a, ctx, d, site, sk, g)
            if not ok then say(sk .. "|terr|" .. tostring(g.lead), "beacon " .. sk .. ": troughs failed: " .. tostring(err)) end
            ok, err = pcall(manureStep, a, ctx, d, site, sk, g)
            if not ok then say(sk .. "|merr|" .. tostring(g.lead), "beacon " .. sk .. ": manure raking failed: " .. tostring(err)) end
        end
    end
end

-- ---------- filing: the drop crates into the Empire store ----------
-- the crates crew workers drop into, by key: intake (and extra intakes), produce (yield) and fish crate. Never the
-- manure crate.
local DROP_NAME = { intake = "collection crate", yield = "produce crate", fish = "fish crate" }
function M.dropCrates(site)
    local s = storageOf(site)
    local out, seen = {}, {}
    if type(s.dungCrate) == "string" then seen[s.dungCrate] = true end
    local function add(k, role)
        if type(k) == "string" and k ~= "" and not seen[k] then
            seen[k] = true
            out[#out + 1] = { key = k, role = role, name = DROP_NAME[role] }
        end
    end
    add(s.intake, "intake")
    if type(s.intakes) == "table" then
        local ks = {}
        for k in pairs(s.intakes) do ks[#ks + 1] = k end
        table.sort(ks)
        for _, k in ipairs(ks) do add(k, "intake") end
    end
    add(s.yieldCrate, "yield")
    add(s.fishCrate, "fish")
    return out
end

local function seedTypes(a)
    if seedSet then return seedSet end
    local set, any = {}, false
    if isFn(a.Fm, "CropList") and isFn(a.Fm, "SeedTypesOf") then
        local crops = {}
        pcall(function() crops = a.Fm.CropList() or {} end)
        for _, c in ipairs(crops) do
            pcall(function()
                for _, ft in ipairs(a.Fm.SeedTypesOf(c.key, false) or {}) do set[ft] = true; any = true end
                if isFn(a.Fm, "PacketTypesOf") then
                    for _, pt in ipairs(a.Fm.PacketTypesOf(c.key) or {}) do set[pt] = true; any = true end
                end
            end)
        end
    end
    if any then seedSet = set end
    return set
end

-- vegetables a field of this base sows from (field rule vegSeed): [fullType] = true
local function vegSeedTypes(a, site, sk)
    local out = {}
    if not (isFn(a.Fm, "Fields") and isFn(a.Fm, "Rule") and isFn(a.Fm, "SeedTypesOf")) then return out end
    local fields = {}
    pcall(function() fields = a.Fm.Fields(site) or {} end)
    local seeds = seedTypes(a)
    for _, f in ipairs(fields) do
        pcall(function()
            if a.Fm.Rule(sk, f.fid, "vegSeed") == true then
                local crop = a.Fm.Rule(sk, f.fid, "crop")
                if type(crop) == "string" and crop ~= "" then
                    for _, ft in ipairs(a.Fm.SeedTypesOf(crop, true) or {}) do
                        if not seeds[ft] then out[ft] = true end
                    end
                end
            end
        end)
    end
    return out
end

-- true when the item is animal feed an animal zone of this base allows
local function feedFor(a, sk, groups)
    if #groups == 0 or not (isFn(a.Lv, "FeedInfo") and isFn(a.Lv, "FeedAllowed")) then return nil end
    return function(it)
        local info = nil
        pcall(function() info = a.Lv.FeedInfo(it) end)
        if not (type(info) == "table" and FEED_GROUPS[info.group]) then return false end
        for _, g in ipairs(groups) do
            local yes = false
            pcall(function() yes = a.Lv.FeedAllowed(sk, g.lead, it, info) == true end)
            if yes then return true end
        end
        return false
    end
end

-- what the crew's standing orders make, for every order with a target: [fullType] = the largest target. NPC Crew's
-- Production.StockOf counts a line's stock in crew bins and drop crates only (Storage.CountStock), so up to the target
-- stays where the crew counts it.
local function lineOutputs(a)
    local out = {}
    local P = a.B and a.B.Production
    if not (isFn(P, "Plan") and isFn(P, "RecipeByName") and isFn(P, "GetStationType") and isFn(a.Q, "Collect")) then return out end
    local crew = {}
    pcall(function() crew = a.Q.Collect(function(b) return type(b) == "table" and b.recruited == true end) or {} end)
    for _, e in ipairs(crew) do
        pcall(function()
            local b = e.brain
            local st = P.GetStationType(b)
            if type(st) ~= "string" then return end
            for _, line in ipairs(P.Plan(b) or {}) do
                local t = type(line) == "table" and (tonumber(line.target) or 0) or 0
                if t > 0 then
                    local r = P.RecipeByName(st, line.name)
                    if type(r) == "table" and type(r.output) == "string" and t > (out[r.output] or 0) then out[r.output] = t end
                end
            end
        end)
    end
    return out
end

local function itemId(it)
    local id = nil
    pcall(function() id = it:getID() end)
    return id
end

local function rotten(it)
    local r = false
    pcall(function() r = instanceof(it, "Food") and it:isRotten() == true end)
    return r
end

local function isFood(it)
    local f = false
    pcall(function() f = instanceof(it, "Food") == true end)
    return f
end

local function where(c)
    if not c then return "?" end
    local ct = ctypeOf(c)
    local title = nil
    pcall(function() title = getTextOrNull("IGUI_ContainerTitle_" .. ct) end)
    if not title or title == "" then title = (ct ~= "" and (ct:gsub("^%l", string.upper)) or "box") end
    local xy = ""
    pcall(function()
        local sq = c:getParent():getSquare()
        xy = " at " .. sq:getX() .. "," .. sq:getY()
    end)
    return title .. xy
end

local function inRect(b, x, y)
    return type(b) == "table" and tonumber(b.x1) and x >= b.x1 and x <= b.x2 and y >= b.y1 and y <= b.y2
end

-- Asleep is not busy here (2 Dec 2026): filing is the sorter moving things between crates, no timed action of his, so
-- the crew's crates are filed while King sleeps. A vehicle, a timed action or zombies around still wait.
local function playerBusy(p)
    local b = false
    if isFn(EmpireAutoChores, "busy") then pcall(function() b = EmpireAutoChores.busy(p, true) == true end) end
    return b
end

local function activeBase(p)
    local b = nil
    pcall(function() b = EmpireBases.activeBase(p) end)
    return b
end

-- The crew's tools and vessels: NPC Crew looks for them only in crew bins and the collection crate (Lv.FeedSources; the
-- keeper's rake, scythe, shears and buckets, the farmer's dig, cut and felling tools and water carriers). Asked with NPC
-- Crew's own tests. Returns the kind and how many of that kind stay, or nil.
local function crewTool(a, ctx, it, ft)
    local Lv, Fm = a.Lv, a.Fm
    if isFn(Lv, "IsToolType") and type(Lv.TOOL_RANK) == "table" then
        if ctx.toolKinds == nil then
            local ks = {}
            for k in pairs(Lv.TOOL_RANK) do if type(k) == "string" then ks[#ks + 1] = k end end
            table.sort(ks)
            local butcher = false   -- butchering knives only while butchering is live (Lv.ButcherLive)
            if isFn(Lv, "ButcherLive") then pcall(function() butcher = Lv.ButcherLive() == true end) end
            ctx.toolKinds = {}
            for _, k in ipairs(ks) do
                if k ~= "knife" or butcher then ctx.toolKinds[#ctx.toolKinds + 1] = k end
            end
        end
        for _, k in ipairs(ctx.toolKinds) do
            local yes = false
            pcall(function() yes = Lv.IsToolType(ft, k) == true end)
            if yes then return k, CFG.KEEP_TOOLS end
        end
    end
    local function ask(t, fn, arg)
        if not isFn(t, fn) then return false end
        local yes = false
        pcall(function() yes = t[fn](arg) and true or false end)
        return yes
    end
    if ask(Lv, "MilkBucketType", ft) then return "bucket", CFG.KEEP_CARRIERS end
    if ask(Lv, "IsCleanerType", ft) then return "cleaner", CFG.KEEP_TOOLS end
    if ask(a.B and a.B.Water, "IsCarrier", it) then return "carrier", CFG.KEEP_CARRIERS end
    if ask(Fm, "IsDigTool", it) then return "dig", CFG.KEEP_TOOLS end
    if ask(Fm, "IsCutTool", it) then return "cut", CFG.KEEP_TOOLS end
    if ask(Fm, "IsFellTool", it) then return "fell", CFG.KEEP_TOOLS end
    return nil
end

-- plant care supplies the farmer reads from crew bins, the collection and the produce crate (Fm.CareKind)
local function careKind(a, it)
    if not isFn(a.Fm, "CareKind") then return nil end
    local k = nil
    pcall(function() k = a.Fm.CareKind(it) end)
    if type(k) == "string" and k ~= "" then return "care:" .. k end
    return nil
end

-- Gathers what this base's drop crates file: into ctx.file, filed in one sorter run per pass (fileRun).
local function filePass(a, ctx, d, site, sk)
    if not M.filing() then return end
    if not isFn(EmpireSortAll, "run") then say("norun", "filing: Empire Sort isn't running, the crew's crates stay as they are"); return end
    local p = ctx.player
    if not p then return end
    local base = ctx.base
    if base == nil then base = activeBase(p) or false; ctx.base = base end
    if not base then return end   -- the sorter files into the base you stand in
    if ctx.busy == nil then ctx.busy = playerBusy(p) end
    if ctx.busy then return end
    local drops = M.dropCrates(site)
    if #drops == 0 then return end
    local F = ctx.file
    if not F then F = { conts = {}, has = {}, allow = {}, snap = {} }; ctx.file = F end
    local beaconIn = inRect(base, site.x, site.y)
    local groups = nil
    local seeds, veg, feed, made = seedTypes(a), nil, nil, nil
    local kept = {}   -- kind or fullType -> how many stay at this base
    local function room(k, cap)
        if (kept[k] or 0) >= cap then return false end
        kept[k] = (kept[k] or 0) + 1
        return true
    end
    for _, dc in ipairs(drops) do
        local x, y = keyXY(a, dc.key)
        if x and (beaconIn or inRect(base, x, y)) then
            local c, state = resolveKey(a, dc.key)
            -- only a crate on a plain box is a drop crate: one you set on a fridge or a tagged box keeps that box's job
            if c and state == "ok" and M.isPlainBox(c) then
                local items = nil
                pcall(function() items = c:getItems() end)
                local n = 0
                pcall(function() n = items:size() end)
                local added = false
                for i = 0, n - 1 do
                    if #F.snap >= CFG.MAX_FILE then break end
                    local it = nil
                    pcall(function() it = items:get(i) end)
                    local ft = nil
                    if it then pcall(function() ft = it:getFullType() end) end
                    if ft then
                        local keep = seeds[ft] == true or rotten(it)
                        if not keep then pcall(function() keep = it:isFavorite() == true end) end
                        if not keep then
                            if made == nil then made = ctx.made or lineOutputs(a); ctx.made = made end
                            if made[ft] then keep = room("made|" .. ft, made[ft]) end
                        end
                        if not keep then
                            if veg == nil then veg = vegSeedTypes(a, site, sk) end
                            if veg[ft] then keep = room("veg|" .. ft, CFG.KEEP_VEG_SEED) end
                        end
                        if not keep and dc.role == "intake" then
                            if groups == nil then
                                groups = (ctx.zones and ctx.zones[sk]) or zonesOf(a, site)
                                feed = feedFor(a, sk, groups) or false
                            end
                            if feed then keep = feed(it) end
                            if not keep then
                                local kind, cap = crewTool(a, ctx, it, ft)
                                if kind then keep = room("tool|" .. kind, cap) end
                            end
                        end
                        if not keep and (dc.role == "intake" or dc.role == "yield") then
                            local ck = careKind(a, it)
                            if ck then keep = room(ck, CFG.KEEP_CARE) end
                        end
                        local id = itemId(it)
                        if not keep and id ~= nil and not F.allow[id] then
                            F.allow[id] = true
                            F.snap[#F.snap + 1] = { it = it, src = c, from = dc.name, ft = ft, sk = sk, id = id }
                            added = true
                        end
                    end
                end
                if added and not F.has[c] then
                    F.has[c] = true
                    F.conts[#F.conts + 1] = c
                end
            end
        end
    end
end

local function baseKey(b)
    return tostring(b.name or "base") .. "|" .. tostring(b.x1) .. "," .. tostring(b.y1) .. "," .. tostring(b.x2) .. "," .. tostring(b.y2)
end

-- One sorter run for the Empire base you stand in, whatever number of crew bases drop into it. A run that moves nothing
-- backs off (the next waits 2, 4, 8, then MAX_BACKOFF passes) until a drop crate holds an item it hasn't seen, and the
-- base index is invalidated only when something moved.
local function fileRun(a, ctx)
    local F = ctx.file
    if not F or #F.snap == 0 or not ctx.base then return end
    local bk = baseKey(ctx.base)
    local bo = backoff[bk]
    if not bo then bo = { gap = 1, skip = 0, seen = {} }; backoff[bk] = bo end
    local new = false
    for _, e in ipairs(F.snap) do
        if not bo.seen[e.id] then new = true; break end
    end
    if new then
        bo.gap, bo.skip = 1, 0
    elseif bo.skip > 0 then
        bo.skip = bo.skip - 1
        return
    end
    local allow = F.allow
    local ok, err = pcall(EmpireSortAll.run, ctx.player, {
        carriedOnly = true,   -- a deposit, not a base tidy
        noCarried   = true,   -- never the player's own inventory
        quiet       = true,
        keepCache   = true,   -- the base index is invalidated below, only when something moved
        sources     = F.conts,  -- the crew's drop crates are the pile to file
        itemFilter  = function(it) local id = itemId(it); return id ~= nil and allow[id] == true end,
    })
    if not ok then say("file|err", "filing failed: " .. tostring(err)); return end
    -- what moved where, per crew base
    local per, order, moved = {}, {}, 0
    for _, e in ipairs(F.snap) do
        local r = per[e.sk]
        if not r then
            r = { n = 0, moved = 0, groups = {}, order = {} }
            per[e.sk] = r
            order[#order + 1] = e.sk
        end
        r.n = r.n + 1
        local now = nil
        pcall(function() now = e.it:getContainer() end)
        if now and now ~= e.src then
            moved = moved + 1
            r.moved = r.moved + 1
            local name = e.ft
            pcall(function() name = e.it:getDisplayName() or e.ft end)
            local to = where(now)
            local gk = name .. "|" .. e.from .. "|" .. to
            local gr = r.groups[gk]
            if not gr then
                gr = { name = name, from = e.from, to = to, n = 0 }
                r.groups[gk] = gr
                r.order[#r.order + 1] = gr
            end
            gr.n = gr.n + 1
        end
    end
    for _, sk in ipairs(order) do
        local r = per[sk]
        if r.moved == 0 then
            stuck[sk] = r.n
            say(sk .. "|file", "beacon " .. sk .. ": " .. r.n .. " item(s) in the crew's crates have no Empire home with room yet")
        else
            told[sk .. "|file"] = nil
            stuck[sk] = nil
            local mem = sub(last, sk)
            local parts = {}
            for _, gr in ipairs(r.order) do
                parts[#parts + 1] = gr.n .. " " .. gr.name .. " (" .. gr.from .. " -> " .. gr.to .. ")"
                table.insert(mem, 1, { name = gr.name, n = gr.n, from = gr.from, to = gr.to })
            end
            while #mem > CFG.LAST_N do table.remove(mem) end
            print(TAG .. "beacon " .. sk .. ": filed " .. r.moved .. " item" .. (r.moved == 1 and "" or "s")
                .. " from the crew's crates: " .. table.concat(parts, ", "))
        end
    end
    if moved > 0 then
        pcall(function() if isFn(EmpireBaseCache, "invalidate") then EmpireBaseCache.invalidate() end end)
        pcall(function() if isFn(EmpireSortAll, "refreshUI") then EmpireSortAll.refreshUI() end end)
        bo.gap, bo.skip, bo.seen = 1, 0, {}
        ctx.changes = ctx.changes + 1
        ctx.filed = (ctx.filed or 0) + moved
        return
    end
    -- nothing could move (no home with room, a bag with items in it, an item the sorter never moves): wait longer
    bo.gap = math.min(bo.gap * 2, CFG.MAX_BACKOFF)
    bo.skip = bo.gap - 1
    local seen = {}
    for _, e in ipairs(F.snap) do seen[e.id] = true end
    bo.seen = seen
end

-- ---------- the pass ----------
-- One pass over your crew bases. Returns the number of changes (crates set or moved, zones set up, filings).
function M.auto()
    if mpClient() or not CFG.ENABLED then return 0 end
    if not M.isAuto() then return 0 end
    local a, why = api()
    if not a then say("api", "nothing done: " .. why); return 0 end
    local d = store()
    if not d then return 0 end
    local p = nil
    pcall(function() p = getSpecificPlayer(0) end)
    local ctx = { player = p, changes = 0, rows = nil }
    local sites = mySites(a)
    if #sites == 0 then return 0 end
    ctx.zones, ctx.owners = zoneOwners(a, sites)
    for _, site in ipairs(sites) do
        local sk = a.R.KeyFor(site.x, site.y, site.z or 0)
        local ok, err = pcall(intakePass, a, ctx, d, site, sk)
        if not ok then say(sk .. "|ierr", "beacon " .. sk .. ": collection crate failed: " .. tostring(err)) end
        ok, err = pcall(fishPass, a, ctx, d, fresh(a, sk, site), sk)
        if not ok then say(sk .. "|fisherr", "beacon " .. sk .. ": fish freezer failed: " .. tostring(err)) end
        ok, err = pcall(animalPass, a, ctx, d, fresh(a, sk, site), sk)
        if not ok then say(sk .. "|aerr", "beacon " .. sk .. ": animals failed: " .. tostring(err)) end
        ok, err = pcall(filePass, a, ctx, d, fresh(a, sk, site), sk)
        if not ok then say(sk .. "|ferr", "beacon " .. sk .. ": filing failed: " .. tostring(err)) end
    end
    local ok, err = pcall(fileRun, a, ctx)
    if not ok then say("file|err", "filing failed: " .. tostring(err)) end
    return ctx.changes
end

-- ---------- what it did ----------
local function crateInfo(a, key, by)
    if type(key) ~= "string" or key == "" then return nil end
    local x, y, z = keyXY(a, key)
    local box = nil
    pcall(function()
        local c = resolveKey(a, key)
        if c then box = where(c) end
    end)
    return { key = key, where = x and (math.floor(x) .. "," .. math.floor(y) .. "," .. math.floor(z)) or key, by = by,
             box = box }
end

-- Per crew base: { key, collection, produce, fish, dung (each { key, where = "x,y,z", by = "auto" | "you" } or nil),
--   extra = { more collection crates }, zones = { { lead, name, shared (another crew base counts it too: left to you),
--   keepers = { names }, raking, slaughter,
--   troughs = { { key, role = "w" | "f" | nil, by } } } }, filed = { { name, n, from, to }, newest first } }.
-- on = filing is on. Cheap: saved data, NPC Crew's cached zone list, and the troughs of loaded zones.
-- (1 Dec 2026, for the crew window's Hands off tab) also: each crate's box name when its tile is loaded (box =
-- "Crate at x,y"), stuck (items the last filing run found no Empire home with room for), each zone's loaded flag
-- (false: its troughs are not read), keeperOff (NPC Crew's animal keeping is switched off), inBase (the player stands
-- in an Empire base: filing runs only then) and range (tiles from the beacon a crate is looked for in).
function M.status(player)
    local out = { on = M.filing(), auto = M.isAuto(), enabled = CFG.ENABLED, bases = {}, range = CFG.RANGE }
    if not player then pcall(function() player = getSpecificPlayer(0) end) end
    out.inBase = player ~= nil and activeBase(player) ~= nil
    local a, why = api()
    if not a then out.why = why; return out end
    out.keeperOff = not keeperOn(a)
    local d = store() or {}
    local farm = nil
    pcall(function() farm = ModData.getOrCreate("EmpireCrewFarmAuto") end)
    local farmCrate = type(farm) == "table" and type(farm.crate) == "table" and farm.crate or {}
    local sites = mySites(a)
    local bySite, owners = zoneOwners(a, sites)
    for _, site in ipairs(sites) do
        local sk = a.R.KeyFor(site.x, site.y, site.z or 0)
        local s = storageOf(site)
        local function by(key, rec) return (rec ~= nil and rec == key) and "auto" or "you" end
        local b = { key = sk, x = site.x, y = site.y, z = site.z or 0,
                    collection = crateInfo(a, s.intake, by(s.intake, (d.intake or {})[sk])),
                    produce = crateInfo(a, s.yieldCrate, by(s.yieldCrate, farmCrate[sk])),
                    fish = crateInfo(a, s.fishCrate, by(s.fishCrate, (d.fish or {})[sk])),
                    dung = crateInfo(a, s.dungCrate, by(s.dungCrate, (d.dung or {})[sk])),
                    extra = {}, zones = {}, filed = {}, stuck = stuck[sk] }
        if type(s.intakes) == "table" then
            for k in pairs(s.intakes) do
                if k ~= s.intake then b.extra[#b.extra + 1] = crateInfo(a, k, "you") end
            end
        end
        local tOurs = type(d.trough) == "table" and d.trough[sk] or {}
        for _, g in ipairs(bySite[sk] or zonesOf(a, site)) do
            local z = { lead = g.lead, name = zoneName(g), shared = shared(owners, g), keepers = {}, troughs = {},
                        loaded = g.loaded ~= false }
            pcall(function()
                for _, e in ipairs(a.Lv.KeepersOf(site, g.lead) or {}) do z.keepers[#z.keepers + 1] = tostring(e.name or "?") end
            end)
            pcall(function() z.raking = a.Lv.Rule(sk, g.lead, "manure") == true end)
            pcall(function() z.slaughter = a.Lv.Rule(sk, g.lead, "kill") == true end)
            pcall(function()
                local G = EmpireCrewLivestock
                if type(G) == "table" and type(G.statusFor) == "function" then z.governor = G.statusFor(sk, g.lead) end
            end)
            if g.loaded ~= false and isFn(a.Lv, "TroughsOf") then
                pcall(function()
                    for _, t in ipairs(a.Lv.TroughsOf(g) or {}) do
                        local role = a.Lv.TroughRole(sk, g.lead, t.key)
                        z.troughs[#z.troughs + 1] = { key = t.key, role = role,
                            by = role and ((type(tOurs) == "table" and tOurs[t.key] == role) and "auto" or "you") or nil }
                    end
                end)
            end
            b.zones[#b.zones + 1] = z
        end
        for i, e in ipairs(last[sk] or {}) do b.filed[i] = { name = e.name, n = e.n, from = e.from, to = e.to } end
        out.bases[#out.bases + 1] = b
    end
    return out
end

function M.setAuto(on)
    on = on and true or false
    local d = store()
    if d then d.auto = on end
    claimsChanged()   -- the drop crates go back to plain storage (or to the crew) at once
    print(TAG .. "automatic mode " .. (on and "on" or "off"))
    if on then
        local ok, err = pcall(M.auto)
        if not ok then print(TAG .. "auto failed: " .. tostring(err)) end
        pcall(function()
            local G = EmpireCrewLivestock
            if type(G) == "table" and type(G.auto) == "function" then G.auto(false) end
        end)
    end
    return on
end

function M.toggleAuto(player)
    local on = M.setAuto(not M.isAuto())
    pcall(function()
        local col = on and HaloTextHelper.getColorGreen() or HaloTextHelper.getColorRed()
        HaloTextHelper.addTextWithArrow(player or getSpecificPlayer(0), on and "Crew hands off: ON" or "Crew hands off: OFF",
            "[br/]", false, col)
    end)
    return on
end

function EmpireQoL_CrewHandsOffToggle(player) return M.toggleAuto(player) end

-- ---------- timer: once after load, then every 10 game minutes. Nothing per frame. ----------
local wait = nil
local function tick()
    if not wait then return end
    wait = wait - 1
    if wait > 0 then return end
    wait = nil
    Events.OnTick.Remove(tick)
    local ok, err = pcall(M.auto)
    if not ok then print(TAG .. "auto failed: " .. tostring(err)) end
end

if type(Events) == "table" then
    if Events.OnGameStart then
        Events.OnGameStart.Add(function()
            if mpClient() or not CFG.ENABLED then return end
            wait = CFG.START_DELAY
            Events.OnTick.Add(tick)
        end)
    end
    if Events.EveryTenMinutes then
        Events.EveryTenMinutes.Add(function()
            if wait or not CFG.ENABLED then return end
            local ok, err = pcall(M.auto)
            if not ok then print(TAG .. "auto failed: " .. tostring(err)) end
        end)
    end
end

print("[EmpireQoL] Crew hands off loaded: the crew's drops are filed into the Empire store, crew bases get a collection"
    .. " crate, fish freezer and manure crate, animal zones get keepers, trough roles and manure raking, every 10 game"
    .. " minutes in single player")
