-- Empire QoL - livestock governor (2 Dec 2026).
--
-- Hands off already gives every private crew pen a keeper, water/feed roles and manure collection. This file closes the
-- harder loop: it keeps a production herd inside a conservative capacity, favours females by keeping one breeding male,
-- and collects fertile poultry eggs while the herd is full. It never implements killing itself. Every rule goes through
-- NPC Crew's Livestock.SetRule and its slaughter core, which protects babies, pregnant animals, mothers, named animals,
-- the last female, breeding males and every large animal when a valid butcher hook is not available.
--
-- Performance contract: one fully loaded animal-zone group per game hour, round-robin; no OnTick/OnRender hook; the UI
-- reads the last saved decision and never rescans animals. NPC Crew's cached ZonesOfSite/HerdOf/Rect APIs are reused.
-- A rule the player changes after this file owned it becomes manual and is never overwritten again.

EmpireCrewLivestock = EmpireCrewLivestock or {}
local M = EmpireCrewLivestock

local CFG = {
    MAX_RECORDS = 64,
    AGE_PCT = 99,       -- replace animals only at NPC Crew/Vanilla's old-age boundary
    KILL_DAY = 2,       -- deliberately slow correction; no mass cull after loading a save
    MALES = 1,
    KEEP_MALES = 1,
}
M.cfg = CFG

-- Adult targets are deliberately below the game's physical maximum: babies need headroom and IsoAnimals are not free.
-- pair is the adult throughput allowed by one feed+water trough pair; density is outdoor tiles per adult. Poultry also
-- obey 75% of connected hutch slots. Unsupported/wild groups remain entirely NPC Crew/the player's concern.
local POLICY = {
    chicken = { label = "chickens", density = 4,  min = 4, max = 24, pair = 12, hutch = 0.75, fertile = true },
    turkey  = { label = "turkeys",  density = 6,  min = 4, max = 18, pair = 8,  hutch = 0.75, fertile = true },
    cow     = { label = "cattle",   density = 35, min = 3, max = 8,  pair = 3 },
    pig     = { label = "pigs",     density = 18, min = 4, max = 12, pair = 4 },
    sheep   = { label = "sheep",    density = 15, min = 3, max = 12, pair = 5 },
}
M.policy = POLICY

local TAG = "[EmpireCrewLivestock] "
local STORE = "EmpireCrewLivestock"
local cursor = 0

local function isFn(t, k) return type(t) == "table" and type(t[k]) == "function" end
local function floor(n) return math.floor(tonumber(n) or 0) end
local function count(t) local n = 0; if type(t) == "table" then for _ in pairs(t) do n = n + 1 end end; return n end
local function mpClient()
    local yes = false
    pcall(function() yes = isClient() == true end)
    return yes
end

local function data()
    local d = nil
    pcall(function() d = ModData.getOrCreate(STORE) end)
    if type(d) ~= "table" then return nil end
    if type(d.zones) ~= "table" then d.zones = {} end
    return d
end

local function worldHour()
    local h = nil
    pcall(function() h = getGameTime():getWorldAgeHours() end)
    return tonumber(h)
end

local function record(d, sk, lead)
    local id = tostring(sk) .. "|" .. tostring(lead)
    local r = d.zones[id]
    if type(r) ~= "table" then
        if count(d.zones) >= CFG.MAX_RECORDS then
            local oldest, at = nil, nil
            for k, v in pairs(d.zones) do
                local n = type(v) == "table" and tonumber(v.at) or nil
                if oldest == nil or n == nil or (at ~= nil and n < at) then oldest, at = k, n end
            end
            if oldest then d.zones[oldest] = nil end
        end
        r = { sk = tostring(sk), lead = tostring(lead), groups = {} }
        d.zones[id] = r
    end
    return r
end

local function say(r, line)
    if r.lastLine == line then return end
    r.lastLine = line
    print(TAG .. line)
end

local function api()
    local B = BanditsNPC
    if type(B) ~= "table" then return nil, "NPC Crew isn't running" end
    local Lv, R = B.Livestock, B.BeaconRegistry
    if not (isFn(Lv, "ZonesOfSite") and isFn(Lv, "HerdOf") and isFn(Lv, "SetRule") and
            isFn(Lv, "KillRules") and isFn(Lv, "KillCount")) then
        return nil, "NPC Crew's livestock governor APIs aren't loaded"
    end
    if not (isFn(R, "Sites") and isFn(R, "KeyFor")) then return nil, "NPC Crew bases aren't loaded" end
    return { B = B, Lv = Lv, R = R }
end

local function handsOn()
    local H = EmpireCrewHandsOff
    if type(H) == "table" and type(H.isAuto) == "function" then
        local ok, on = pcall(H.isAuto)
        return ok and on ~= false
    end
    return true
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
        if type(s) == "table" and tonumber(s.x) and tonumber(s.y) then out[#out + 1] = s end
    end
    table.sort(out, function(x, y)
        if x.x ~= y.x then return x.x < y.x end
        if x.y ~= y.y then return x.y < y.y end
        return (x.z or 0) < (y.z or 0)
    end)
    return out
end

local function groupsOf(a, site)
    local out = {}
    pcall(function()
        local x = a.Lv.ZonesOfSite(site)
        if type(x) == "table" then out = x end
    end)
    return out
end

local function groupSig(g)
    local keys = {}
    for _, k in ipairs(type(g.keys) == "table" and g.keys or { g.lead }) do keys[#keys + 1] = tostring(k) end
    table.sort(keys, function(x, y)
        local nx, ny = tonumber(x), tonumber(y)
        if nx and ny then return nx < ny end
        return x < y
    end)
    return table.concat(keys, ",")
end

-- All private groups are candidates, but only fully loaded ones are scanned. A group in reach of two crew beacons is
-- deliberately left manual, matching 79_CrewHandsOff.
local function candidates(a, d)
    local sites, by, owners = mySites(a), {}, {}
    for _, site in ipairs(sites) do
        local sk = a.R.KeyFor(site.x, site.y, site.z or 0)
        local gs = groupsOf(a, site)
        by[#by + 1] = { site = site, sk = sk, groups = gs }
        local seen = {}
        for _, g in ipairs(gs) do
            for _, k in ipairs(type(g.keys) == "table" and g.keys or { g.lead }) do
                k = tostring(k)
                if not seen[k] then owners[k], seen[k] = (owners[k] or 0) + 1, true end
            end
        end
    end
    local out = {}
    for _, b in ipairs(by) do
        for _, g in ipairs(b.groups) do
            if type(g) == "table" and g.lead ~= nil then
                local shared = false
                for _, k in ipairs(type(g.keys) == "table" and g.keys or { g.lead }) do
                    if (owners[tostring(k)] or 0) > 1 then shared = true end
                end
                local r = record(d, b.sk, g.lead)
                if shared then
                    r.view = { state = "manual", tone = "warn", text = "shared by two crew bases; herd rules stay yours" }
                elseif g.loaded == true then
                    out[#out + 1] = { site = b.site, sk = b.sk, g = g, r = r }
                elseif type(r.view) ~= "table" then
                    r.view = { state = "unloaded", tone = "dim", text = "waiting until the whole pen is loaded" }
                end
            end
        end
    end
    table.sort(out, function(x, y)
        if tostring(x.sk) ~= tostring(y.sk) then return tostring(x.sk) < tostring(y.sk) end
        return tostring(x.g.lead) < tostring(y.g.lead)
    end)
    return out
end

local function areaOf(Lv, g)
    local zone = g.leadZone or (type(g.zones) == "table" and g.zones[1]) or nil
    local n = nil
    if zone then pcall(function() n = tonumber(zone:getFullZoneSize()) end) end
    if n and n > 0 then return floor(n) end
    n = 0
    if isFn(Lv, "Rect") then
        for i, z in ipairs(type(g.zones) == "table" and g.zones or {}) do
            local k = type(g.keys) == "table" and g.keys[i] or g.lead
            local rr = nil
            pcall(function() rr = Lv.Rect(k, false, z) end)
            if type(rr) == "table" then n = n + floor(rr.w) * floor(rr.h) end
        end
    end
    return n
end

local function housingOf(g)
    local zone = g.leadZone or (type(g.zones) == "table" and g.zones[1]) or nil
    if not zone then return 0 end
    local slots, seen = 0, {}
    pcall(function()
        local hs = zone:getHutchsConnected()
        for i = 0, hs:size() - 1 do
            local h, master = hs:get(i), nil
            if h then pcall(function() master = h:getHutch() end); master = master or h end
            if master and not seen[master] then
                seen[master] = true
                local n = nil
                pcall(function() n = tonumber(master:getMaxAnimals()) end)
                slots = slots + math.max(0, floor(n))
            end
        end
    end)
    return slots
end

local function troughsOf(Lv, sk, g)
    local w, f, n = 0, 0, 0
    if not (isFn(Lv, "TroughsOf") and isFn(Lv, "TroughRole")) then return w, f, n end
    pcall(function()
        local list, err = Lv.TroughsOf(g)
        if err then return end
        for _, t in ipairs(list or {}) do
            local role = Lv.TroughRole(sk, g.lead, t.key)
            if role == "w" then w = w + 1 elseif role == "f" then f = f + 1 end
            n = n + 1
        end
    end)
    return w, f, n
end

-- Pure helpers are exported for the mock regression and for keeping the policy understandable.
function M.target(grp, area, housing, pairs, speciesN)
    local p = POLICY[grp]
    if not p then return nil end
    area, housing, pairs, speciesN = math.max(0, floor(area)), math.max(0, floor(housing)),
        math.max(0, floor(pairs)), math.max(1, floor(speciesN))
    if pairs <= 0 then return nil end
    local share = area / speciesN
    local cap = floor(share / p.density)
    if p.hutch and housing > 0 then cap = math.min(cap, floor(housing * p.hutch)) end
    cap = math.min(cap, floor((pairs * p.pair) / speciesN), p.max)
    if cap < p.min then return nil end
    return cap
end

function M.fertileWanted(target, adults, babies, previous)
    target, adults, babies = math.max(1, floor(target)), math.max(0, floor(adults)), math.max(0, floor(babies))
    local total = adults + babies
    local stopAt = math.max(2, floor(target * 0.80))
    local startAt = math.max(1, floor(target * 0.60))
    local babyStop = math.max(2, floor(target * 0.20))
    if previous == false then return total <= startAt and babies < babyStop end
    return total < stopAt and babies < babyStop
end

local function rawZone(Lv, sk, lead)
    local z = nil
    if isFn(Lv, "ZoneRec") then pcall(function() z = Lv.ZoneRec(sk, lead) end) end
    return type(z) == "table" and z or {}
end

local KILL_FIELDS = { "kill", "killSig", "killAge", "killDay", "killMax", "killMales", "killKeep" }
local function hasKillChoice(raw)
    for _, k in ipairs(KILL_FIELDS) do if raw[k] ~= nil then return true end end
    return false
end

local function killChanged(Lv, r, rules, sig, raw)
    if r.ownedKill ~= true then return false end
    if r.wantKill ~= true then return hasKillChoice(raw) end
    if r.sig ~= sig then return false end   -- the zone shape changed; NPC Crew may clear the old signature itself
    if r.wantKill == true and rules.on ~= true then return true end
    if floor(rules.age) ~= CFG.AGE_PCT or floor(rules.day) ~= CFG.KILL_DAY then return true end
    for grp, want in pairs(type(r.groups) == "table" and r.groups or {}) do
        if floor(Lv.KillCount(rules, "max", grp)) ~= floor(want.max) or
           floor(Lv.KillCount(rules, "males", grp)) ~= CFG.MALES or
           floor(Lv.KillCount(rules, "keep", grp)) ~= CFG.KEEP_MALES then return true end
    end
    for _, field in ipairs({ "killMax", "killMales", "killKeep" }) do
        local map = type(raw) == "table" and raw[field] or nil
        if type(map) == "table" then
            for grp in pairs(map) do if type(r.groups) ~= "table" or r.groups[grp] == nil then return true end end
        end
    end
    return false
end

local function setRule(Lv, sk, lead, field, value, key)
    local ok, code = false, nil
    local called, err = pcall(function() ok, code = Lv.SetRule(sk, lead, field, value, key) end)
    if not called then return false, tostring(err) end
    return ok == true, code
end

local function keeperCount(Lv, site, lead)
    local n = 0
    if isFn(Lv, "KeepersOf") then pcall(function() n = #(Lv.KeepersOf(site, lead) or {}) end) end
    return n
end

local function speciesText(list)
    local out = {}
    for _, e in ipairs(list) do
        out[#out + 1] = tostring(e.label) .. " " .. tostring(e.adults) .. "/" .. tostring(e.target)
            .. ((e.babies > 0) and (" + " .. tostring(e.babies) .. " young") or "")
    end
    return table.concat(out, "; ")
end

local function inspect(a, c)
    local Lv, sk, g, r = a.Lv, c.sk, c.g, c.r
    local lead, sig = tostring(g.lead), groupSig(g)
    local herd, herr = nil, nil
    local okH, eH = pcall(function() herd, herr = Lv.HerdOf(g) end)
    if not okH then herr = eH end
    r.at = worldHour() or r.at or 0
    if type(herd) ~= "table" then
        r.view = { state = "unloaded", tone = "dim", text = "herd check waiting: " .. tostring(herr or "not loaded") }
        return 0
    end

    local area, housing = areaOf(Lv, g), housingOf(g)
    local water, feed, troughN = troughsOf(Lv, sk, g)
    local pairsN = math.min(water, feed)
    local supported = {}
    for _, grp in ipairs(type(herd.order) == "table" and herd.order or {}) do
        local h = type(herd.groups) == "table" and herd.groups[grp] or nil
        if POLICY[grp] and type(h) == "table" and h.tended ~= false then supported[#supported + 1] = grp end
    end
    if #supported == 0 then
        r.view = { state = (herd.n or 0) > 0 and "manual" or "empty", tone = "dim", area = area, housing = housing,
            water = water, feed = feed, text = (herd.n or 0) > 0 and "no supported domestic production herd in this pen" or
                "ready; bring domestic animals into this pen" }
        return 0
    end

    local entries, desired, anyNoCapacity = {}, {}, false
    for _, grp in ipairs(supported) do
        local h, p = herd.groups[grp], POLICY[grp]
        local adults, babies = floor(h.f) + floor(h.m), floor(h.b)
        local target = M.target(grp, area, housing, pairsN, #supported)
        if target then
            desired[grp] = { max = target, adults = adults, babies = babies, females = floor(h.f), males = floor(h.m) }
            entries[#entries + 1] = { group = grp, label = p.label, target = target, adults = adults, babies = babies }
        else
            anyNoCapacity = true
            entries[#entries + 1] = { group = grp, label = p.label, target = "?", adults = adults, babies = babies }
        end
    end

    -- Fertile poultry eggs are the fast breeding valve and work even before slaughter is unlocked. It is separately owned:
    -- a player's egg choice does not disable the adult governor, and a player's slaughter choice does not disable egg collection.
    local raw = rawZone(Lv, sk, lead)
    if r.fertOwned == nil then
        local baseKeep = nil
        if isFn(Lv, "SiteRec") then
            pcall(function()
                local sr = Lv.SiteRec(sk)
                if type(sr) == "table" and type(sr.def) == "table" then baseKeep = sr.def.keepFert end
            end)
        end
        -- A base-wide egg setting is just as deliberate as a setting on this pen. Never silently turn a player's
        -- Animals-tab default into an Empire-owned rule merely because the zone inherits it.
        r.fertHand = raw.keepFert ~= nil or baseKeep ~= nil
        r.fertOwned = not r.fertHand
    elseif r.fertOwned and r.fertWant ~= nil then
        local cur = nil
        pcall(function() cur = Lv.Rule(sk, lead, "keepFert") end)
        if cur ~= r.fertWant then r.fertOwned, r.fertHand = false, true end
    end
    local fertWant, fertileSeen = nil, false
    for _, e in ipairs(entries) do
        local p = POLICY[e.group]
        if p and p.fertile then
            fertileSeen = true
            local w = (type(e.target) == "number") and M.fertileWanted(e.target, e.adults, e.babies, r.fertWant) or false
            if fertWant == nil then fertWant = w elseif w == false then fertWant = false end
        end
    end
    local changes = 0
    if fertileSeen and r.fertOwned and fertWant ~= nil then
        local cur = nil
        pcall(function() cur = Lv.Rule(sk, lead, "keepFert") end)
        if cur ~= fertWant then
            local ok = setRule(Lv, sk, lead, "keepFert", fertWant)
            if ok then changes = changes + 1 else fertWant = cur end
        end
        r.fertWant = fertWant
    end

    local rules = Lv.KillRules(sk, lead)
    if r.ownedKill == nil then
        r.killHand = hasKillChoice(raw)
        r.ownedKill = not r.killHand
    elseif r.ownedKill and killChanged(Lv, r, rules, sig, raw) then
        r.ownedKill, r.killHand = false, true
        say(r, "beacon " .. tostring(sk) .. " zone " .. tostring(g.name or lead)
            .. ": slaughter rules changed by hand; herd target is now yours")
    end

    local keepers = keeperCount(Lv, c.site, g.lead)
    local blocker = nil
    if anyNoCapacity then
        blocker = (troughN < 2 or pairsN < 1) and "needs at least one feed trough and one water trough" or
            "pen is too small for a safe breeding herd"
    elseif keepers <= 0 then
        blocker = "waiting for an animal keeper"
    end

    local live = false
    if isFn(Lv, "KillLive") then pcall(function() live = Lv.KillLive() == true end) end
    local writeOk, writeWhy = true, nil
    if r.ownedKill and not blocker and live then
        -- The same order as NPC Crew's slaughter window: keep before lowering max males, then adult cap, shared numbers,
        -- and the main switch last so its group signature stamps a complete rule set.
        for _, grp in ipairs(supported) do
            local want = desired[grp]
            if want then
                local ops = {
                    { "killKeep", CFG.KEEP_MALES, grp, "keep" },
                    { "killMales", CFG.MALES, grp, "males" },
                    { "killMax", want.max, grp, "max" },
                }
                for _, op in ipairs(ops) do
                    if floor(Lv.KillCount(rules, op[4], grp)) ~= floor(op[2]) then
                        local ok, why = setRule(Lv, sk, lead, op[1], op[2], op[3])
                        if ok then changes = changes + 1 else writeOk, writeWhy = false, why; break end
                    end
                end
            end
            if not writeOk then break end
        end
        if writeOk and floor(rules.age) ~= CFG.AGE_PCT then
            local ok, why = setRule(Lv, sk, lead, "killAge", CFG.AGE_PCT)
            if ok then changes = changes + 1 else writeOk, writeWhy = false, why end
        end
        if writeOk and floor(rules.day) ~= CFG.KILL_DAY then
            local ok, why = setRule(Lv, sk, lead, "killDay", CFG.KILL_DAY)
            if ok then changes = changes + 1 else writeOk, writeWhy = false, why end
        end
        if writeOk then
            rules = Lv.KillRules(sk, lead)
            if rules.state ~= "on" then
                local ok, why = setRule(Lv, sk, lead, "kill", true)
                if ok then changes = changes + 1 else writeOk, writeWhy = false, why end
            end
        end
        if writeOk then
            r.groups, r.sig, r.wantKill = {}, sig, true
            for grp, v in pairs(desired) do r.groups[grp] = { max = v.max } end
        end
    end

    rules = Lv.KillRules(sk, lead)
    local active = false
    if isFn(Lv, "SlaughterActive") then pcall(function() active = Lv.SlaughterActive(rules) == true end)
    else active = rules.state == "on" and live end
    local base = speciesText(entries) .. "; keeps 1 breeding male"
    if fertileSeen then
        base = base .. ((r.fertHand and "; fertile eggs: your setting") or
            (r.fertWant == false and "; fertile eggs collected while stocked" or "; fertile eggs kept for replacements"))
    end
    local state, tone, suffix
    if r.killHand then
        state, tone, suffix = "manual", "warn", "; adult limits are yours"
    elseif blocker then
        state, tone, suffix = "blocked", "warn", "; " .. blocker
    elseif not live then
        state, tone, suffix = "training", "warn", "; adult limits start when NPC Crew slaughtering is unlocked"
    elseif not writeOk then
        state, tone, suffix = "error", "warn", "; NPC Crew refused a rule (" .. tostring(writeWhy) .. ")"
    elseif active then
        state, tone, suffix = "active", "ok", "; surplus corrected at no more than " .. CFG.KILL_DAY .. "/day"
    else
        state, tone, suffix = "waiting", "dim", "; rules saved, waiting for NPC Crew"
    end
    r.view = { state = state, tone = tone, text = base .. suffix, species = entries, area = area, housing = housing,
        water = water, feed = feed, keepers = keepers, active = active, manual = r.killHand == true, fertManual = r.fertHand == true,
        updated = r.at }
    if changes > 0 then
        say(r, "beacon " .. tostring(sk) .. " zone " .. tostring(g.name or lead) .. ": " .. r.view.text)
    end
    return changes
end

-- One group per game hour by default. all=true exists for the bounded mock/debug command, not for the scheduled path.
function M.auto(all)
    if mpClient() or not handsOn() then return 0 end
    local a = api()
    if not a then return 0 end
    local d = data()
    if not d then return 0 end
    local list = candidates(a, d)
    if #list == 0 then return 0 end
    local changes = 0
    if all == true then
        for i = 1, math.min(#list, CFG.MAX_RECORDS) do
            local ok, n = pcall(inspect, a, list[i])
            if ok then changes = changes + (tonumber(n) or 0) else print(TAG .. "check failed: " .. tostring(n)) end
        end
        cursor = #list
    else
        cursor = (cursor % #list) + 1
        local ok, n = pcall(inspect, a, list[cursor])
        if ok then changes = tonumber(n) or 0 else print(TAG .. "check failed: " .. tostring(n)) end
    end
    d.cursor = cursor
    return changes
end

function M.statusFor(sk, lead)
    local d = data()
    local r = d and d.zones[tostring(sk) .. "|" .. tostring(lead)] or nil
    if type(r) == "table" and type(r.view) == "table" then return r.view end
    return { state = "waiting", tone = "dim", text = "waiting for the hourly herd check" }
end

function M.resetSession() cursor = 0 end

if type(Events) == "table" then
    if Events.OnGameStart then Events.OnGameStart.Add(M.resetSession) end
    if Events.EveryHours then Events.EveryHours.Add(function()
        local ok, err = pcall(M.auto, false)
        if not ok then print(TAG .. "hourly check failed: " .. tostring(err)) end
    end) end
end

print("[EmpireQoL] Livestock governor loaded: one fully loaded pen per game hour; safe adult targets, breeder protection and"
    .. " poultry replacement control through NPC Crew's own rules")
