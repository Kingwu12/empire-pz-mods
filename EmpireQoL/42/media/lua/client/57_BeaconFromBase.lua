-- Empire QoL - Crew beacon and crew stations pay from the base (30 Nov 2026)
-- King: "in the crew beacon it can be upgraded but i still need to gather matierla are there a way we can connect that
-- to our empire thing so it can see?"
--
-- WHY: NPC Crew (Workshop 3800132623, mods/NPCCrew/42) counts and takes every material cost from your own inventory
-- only. The beacon upgrade counts with B.CanUpgrade -> countInInventory (getAllEvalRecurse) and pays in B.ApplyUpgrade
-- -> BanditsNPC.Stations.TakeMaterials(player, cost). Workstation builds and upgrades, production orders and the crate
-- use the same Stations.HasMaterials / Stations.TakeMaterials. The base shelves never count.
--
-- WHAT IT DOES:
--   * The beacon window's "Needed to upgrade" list, and every crew "do you have the materials" check, count what is on
--     you PLUS what is in the base: the same containers the build quartermaster uses (EmpireQoL_BaseContainers in
--     44_CraftFromBase: the whole base when you are in one, otherwise boxes within 16 tiles).
--   * When the crew mod pays (the moment the upgrade's job finishes, or a station is built), the quartermaster first
--     moves just the shortfall from the base shelves into your inventory, then the crew mod takes it from you as usual.
--     Walk away or cancel the job and nothing has moved.
--   * All or nothing: if you and the base together are short on any line, nothing moves and the crew mod says what is
--     missing, as before. The pay step itself still checks your inventory only, so it never takes half.
--   * HAMMER (30 Nov, King: "and even upgrading crew stations for jobs we need it to read our base..."): a station build or
--     upgrade also needs a hammer, and NPC Crew looked for it on you only (S.HasHammer, WorkstationBuild.lua ~1104), so the
--     Upgrade row stayed grey with "Need a hammer." while the hammer sat on a base shelf. A usable hammer in the base now
--     counts, and when the upgrade or build starts the quartermaster hands you one from the base (before the crew mod
--     checks), so the build action can use it.
-- DESIGN (references, internal only): Factorio's logistic network and RimWorld's haul-to-build (the job sees the
--   storage, the worker fetches what it needs), the same pattern as our build and craft quartermaster.
-- PERFORMANCE: the beacon window checks the cost every frame while it is open. Base counts are cached for 1 second per
--   item type, so that is one pass over the base boxes per second, and only while a check comes up short on you.
--   Nothing runs otherwise. Single player only: on a multiplayer client the crew mod pays on the server, so this stays
--   out of it.
-- UNVERIFIED IN THE ENGINE: the move from a base shelf into the inventory right before the crew mod pays (the same
--   c:Remove + inv:addItem the build quartermaster uses, which works in the engine).

EmpireBeaconFromBase = EmpireBeaconFromBase or {}
local M = EmpireBeaconFromBase
local TAG = "[EmpireBeacon] "
local CACHE_MS = 1000

M.OFF = M.OFF or false
M._paying = false
M._typeCache = {}

local function now()
    local t = 0
    pcall(function() t = getTimestampMs() or 0 end)
    return t
end

local function mpClient()
    local c = false
    pcall(function() c = isClient() and true or false end)
    return c
end

local function stations() return BanditsNPC and BanditsNPC.Stations end
local function beacon() return BanditsNPC and BanditsNPC.Beacon end

local function cheat(player)
    local S = stations()
    local c = false
    if S and S.BuildCheat then pcall(function() c = S.BuildCheat(player) and true or false end) end
    return c
end

-- what the crew mod itself counts on you: every item of that full type, in bags too
local function countOn(player, ft)
    local n = 0
    pcall(function()
        local list = ArrayList.new()
        player:getInventory():getAllEvalRecurse(function(it) return it ~= nil and it:getFullType() == ft end, list)
        n = list:size()
    end)
    return n
end

local function label(ft)
    local nm = (ft:gsub("^Base%.", ""))
    pcall(function()
        local n = getItemNameFromFullType(ft)
        if n and n ~= "" then nm = n end
    end)
    return nm
end

-- base boxes: live for the pay moment (rebuilds the base index when it is dirty), cached for checks
local function baseContainers(player, live)
    local src = nil
    if live then
        if EmpireQoL_BaseContainers then pcall(function() src = EmpireQoL_BaseContainers(player) end) end
    elseif EmpireQoL_BaseContainersCached then
        pcall(function() src = EmpireQoL_BaseContainersCached(player) end)
    end
    return src or {}
end

-- a base box we may take from: not your inventory or a bag you carry (those the crew mod already counts)
local function usable(c, player, inv)
    if not c or c == inv then return false end
    local mine = false
    pcall(function() mine = c:isInCharacterInventory(player) end)
    return not mine
end

-- one pass over the base boxes counting the given full types
local function countBase(player, types, live)
    local out = {}
    for ft in pairs(types) do out[ft] = 0 end
    local inv = player:getInventory()
    for _, c in ipairs(baseContainers(player, live)) do
        if usable(c, player, inv) then
            pcall(function()
                local items = c:getItems()
                for i = 0, items:size() - 1 do
                    local it = items:get(i)
                    local ft = it and it:getFullType()
                    if ft and out[ft] then out[ft] = out[ft] + 1 end
                end
            end)
        end
    end
    return out
end

-- base counts for the types in `mats` ({fullType = n}), from the 1-second cache where it is fresh
function M.baseCounts(player, mats)
    local t, stale, out = now(), {}, {}
    local any = false
    for ft in pairs(mats) do
        local e = M._typeCache[ft]
        if e and t - e.t < CACHE_MS then out[ft] = e.n else stale[ft] = true; any = true end
    end
    if any then
        local fresh = countBase(player, stale, false)
        for ft, n in pairs(fresh) do
            M._typeCache[ft] = { t = t, n = n }
            out[ft] = n
        end
    end
    return out
end

-- {fullType = n} from the beacon's cost list ({ {type=, count=}, ... })
local function costMap(list)
    local m = {}
    for _, need in ipairs(list or {}) do
        if type(need) == "table" and type(need.type) == "string" then
            m[need.type] = (m[need.type] or 0) + (tonumber(need.count) or 0)
        end
    end
    return m
end

-- Move the shortfall of `mats` from the base into the inventory, but only if you + the base cover every line.
-- Returns the number of items moved.
function M.fetch(player, mats)
    if M.OFF or not player or type(mats) ~= "table" or mpClient() or cheat(player) then return 0 end
    local short, anyShort = {}, false
    for ft, n in pairs(mats) do
        local s = (tonumber(n) or 0) - countOn(player, ft)
        if s > 0 then short[ft] = s; anyShort = true end
    end
    if not anyShort then return 0 end
    local avail = countBase(player, short, true)
    for ft, s in pairs(short) do
        if (avail[ft] or 0) < s then return 0 end   -- the base cannot cover this line: move nothing
    end
    local inv = player:getInventory()
    local src = baseContainers(player, true)
    local moved, names = 0, {}
    for ft, s in pairs(short) do
        local got = 0
        for _, c in ipairs(src) do
            if got >= s then break end
            if usable(c, player, inv) then
                local take = {}
                pcall(function()
                    local items = c:getItems()
                    for i = 0, items:size() - 1 do
                        local it = items:get(i)
                        if it and it:getFullType() == ft then
                            take[#take + 1] = it
                            if got + #take >= s then break end
                        end
                    end
                end)
                for _, it in ipairs(take) do
                    local ok = pcall(function() c:Remove(it); inv:addItem(it) end)
                    local landed = false
                    pcall(function() landed = (it:getContainer() == inv) end)
                    if ok and landed then
                        got = got + 1
                        if EmpireAutoChores and EmpireAutoChores.hold then pcall(EmpireAutoChores.hold, it) end
                    else
                        pcall(function() if it:getContainer() ~= c then inv:Remove(it); c:addItem(it) end end)
                    end
                end
            end
        end
        if got > 0 then
            moved = moved + got
            names[#names + 1] = got .. " " .. label(ft)
        end
    end
    if moved > 0 then
        table.sort(names)
        local txt = table.concat(names, ", ")
        pcall(function()
            HaloTextHelper.addTextWithArrow(player, "Quartermaster: " .. txt, "[br/]", true, HaloTextHelper.getColorGreen())
        end)
        print(TAG .. "fetched " .. moved .. " item(s) from the base for the crew: " .. txt)
        M._typeCache = {}
        pcall(function() if EmpireBaseCache and EmpireBaseCache.invalidate then EmpireBaseCache.invalidate() end end)
    end
    return moved
end

-- ---------- the wraps ----------

-- Stations.HasMaterials: you + base. Inside our own pay step it is the original, inventory only, so the crew mod's
-- all-or-nothing payment stays exact.
local function wrapHas(orig)
    return function(player, mats, ...)
        local ok, missing = orig(player, mats, ...)
        if ok or M.OFF or M._paying or not player or type(mats) ~= "table" or mpClient() then return ok, missing end
        local base = M.baseCounts(player, mats)
        local miss = {}
        for ft, n in pairs(mats) do
            local have = countOn(player, ft) + (base[ft] or 0)
            if have < n then miss[#miss + 1] = (ft:gsub("^Base%.", "")) .. " " .. have .. "/" .. n end
        end
        table.sort(miss)
        return (#miss == 0), table.concat(miss, ", ")
    end
end

-- Stations.TakeMaterials: fetch the shortfall from the base, then let the crew mod pay from you.
local function wrapTake(orig)
    return function(player, mats, ...)
        pcall(M.fetch, player, mats)
        M._paying = true
        local r = { pcall(orig, player, mats, ...) }
        M._paying = false
        if not r[1] then error(r[2], 0) end
        return r[2], r[3]
    end
end

-- Beacon.CanUpgrade: the window's rows and the button's check count you + base.
local function wrapCan(orig)
    return function(player, stage, ...)
        local ok, missing, rows = orig(player, stage, ...)
        if ok or M.OFF or M._paying or type(rows) ~= "table" or not player or mpClient() then return ok, missing, rows end
        local B = beacon()
        local cost = B and B.UPGRADE_COST and B.UPGRADE_COST[stage]
        if type(cost) ~= "table" then return ok, missing, rows end
        local base = M.baseCounts(player, costMap(cost))
        local miss = {}
        for i, r in ipairs(rows) do
            local need = cost[i]
            local extra = (need and base[need.type]) or 0
            if type(r) == "table" and type(r.have) == "number" and type(r.need) == "number" then
                r.have = r.have + extra
                r.ok = r.have >= r.need
                if not r.ok then miss[#miss + 1] = string.format("%s %d/%d", tostring(r.label), r.have, r.need) end
            end
        end
        if #miss > 0 then return false, table.concat(miss, ", "), rows end
        return true, nil, rows
    end
end

-- ---------- the hammer ----------
local function hammerTag() return ItemTag and ItemTag.HAMMER end
local function usableTool(it)
    local ok = true
    pcall(function() if BanditsNPC and BanditsNPC.Usable then ok = BanditsNPC.Usable(it) and true or false end end)
    return ok
end
-- a usable hammer in a base box: item, its box (or nil)
function M.baseHammer(player)
    local tag = hammerTag()
    if not (player and tag) then return nil end
    local inv = player:getInventory()
    for _, c in ipairs(baseContainers(player, true)) do
        if usable(c, player, inv) then
            local h = nil
            pcall(function() h = c:getFirstTagEvalRecurse(tag, function(it) return usableTool(it) end) end)
            if h then
                local hc = c
                pcall(function() hc = h:getContainer() or c end)
                return h, hc
            end
        end
    end
    return nil
end
-- move a base hammer into your inventory; true when one landed
function M.fetchHammer(player)
    if M.OFF or mpClient() or not player then return false end
    local h, c = M.baseHammer(player)
    if not h then return false end
    local inv = player:getInventory()
    local landed = false
    pcall(function() c:Remove(h); inv:addItem(h); landed = (h:getContainer() == inv) end)
    if not landed then
        pcall(function() if h:getContainer() ~= c then inv:Remove(h); c:addItem(h) end end)
        return false
    end
    if EmpireAutoChores and EmpireAutoChores.hold then pcall(EmpireAutoChores.hold, h) end
    pcall(function()
        HaloTextHelper.addTextWithArrow(player, "Quartermaster: " .. tostring(h:getDisplayName()), "[br/]", true, HaloTextHelper.getColorGreen())
    end)
    print(TAG .. "handed you a hammer from the base for the crew station")
    pcall(function() if EmpireBaseCache and EmpireBaseCache.invalidate then EmpireBaseCache.invalidate() end end)
    return true
end
-- Stations.HasHammer: yours, or one in the base
local function wrapHammer(orig)
    return function(player, ...)
        if orig(player, ...) then return true end
        if M.OFF or mpClient() or not player then return false end
        return M.baseHammer(player) ~= nil
    end
end
-- Stations.BeginUpgrade / BeginBuildTier1: hand over a base hammer first, so the crew mod's own check and the
-- build action find it on you
local function wrapBegin(orig)
    return function(player, ...)
        pcall(function()
            local S = stations()
            local has = M._hammerOrig and M._hammerOrig(player)
            if not has and S then M.fetchHammer(player) end
        end)
        return orig(player, ...)
    end
end

function M.install()
    local S, B = stations(), beacon()
    local did = {}
    if S and type(S.HasMaterials) == "function" and S.HasMaterials ~= M._has then
        M._has = wrapHas(S.HasMaterials); S.HasMaterials = M._has; did[#did + 1] = "Stations.HasMaterials"
    end
    if S and type(S.TakeMaterials) == "function" and S.TakeMaterials ~= M._take then
        M._take = wrapTake(S.TakeMaterials); S.TakeMaterials = M._take; did[#did + 1] = "Stations.TakeMaterials"
    end
    if B and type(B.CanUpgrade) == "function" and B.CanUpgrade ~= M._can then
        M._can = wrapCan(B.CanUpgrade); B.CanUpgrade = M._can; did[#did + 1] = "Beacon.CanUpgrade"
    end
    if S and type(S.HasHammer) == "function" and S.HasHammer ~= M._hammer then
        M._hammerOrig = S.HasHammer
        M._hammer = wrapHammer(S.HasHammer); S.HasHammer = M._hammer; did[#did + 1] = "Stations.HasHammer"
    end
    for _, k in ipairs({ "BeginUpgrade", "BeginBuildTier1" }) do
        M._begin = M._begin or {}
        if S and type(S[k]) == "function" and S[k] ~= M._begin[k] then
            M._begin[k] = wrapBegin(S[k]); S[k] = M._begin[k]; did[#did + 1] = "Stations." .. k
        end
    end
    if #did > 0 then print(TAG .. "crew materials count the base: " .. table.concat(did, ", ")) end
    return #did
end

pcall(M.install)                       -- Stations is shared and already loaded
Events.OnGameStart.Add(function() pcall(M.install) end)   -- the beacon file is a client file loaded after this one
