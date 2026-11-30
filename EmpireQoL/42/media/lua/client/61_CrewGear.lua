-- Empire QoL - Gear up the crew (30 Nov 2026): one click dresses and arms every crew member near the base from base storage.
-- King: "for the crew can we also give them armour and like equitpments and shit in one click?"
--       and "i want everything to be as auto as possible not me hand feeding everything"
--
-- GEAR UP THE CREW  (EmpireQoL_CrewGearUp, single player). For each of your crew near the base (in the crew base area or
-- within NEAR_TILES of you, the same rule as "Arm the crew"), nearest first:
--   0. GUN: "Arm the crew" (54_CrewQoL.lua, EmpireCrewQoL.armCrew) runs first when it is loaded: an unarmed member gets the
--      weakest spare gun with ammo, mags, rounds and a Keep row. Its halo is folded into this one; its console lines stay.
--   1. ARMOUR: per body location (helmet, vest, jacket, trousers, boots, gloves, and any other location with real defence),
--      the spare piece in base storage with the most protection, worn only when it clearly beats what she wears there now.
--      Protection = (bite + scratch + bullet defence) x body parts it covers x condition share, less its holes. "What she
--      wears there" is every piece the new one would push off: the same location, or one vanilla calls exclusive with it (a
--      full helmet pushes off a hat and a mask), read the way NPC Crew's WearClothing reads it. Clearly beats = BETTER times
--      as much and MIN_GAIN more. Strongest location first, so a full helmet goes on before a hat is looked at.
--      Never: favourites, anything the auto-chores hold, broken, wet or very bloody pieces, and pieces under MIN_DEF defence
--      (visual-only accessories are not worth a slot).
--   2. BAG: the empty wearable bag with the most capacity, when it holds MIN_BAG_GAIN more than hers. Bags with anything in
--      them stay put.
--   3. MELEE: a solid spare melee weapon (average damage MIN_MELEE or more, condition MIN_MELEE_COND or more) when she has
--      none, or one BETTER_MELEE times as good as hers. Not for foresters and farmers (their melee slot is their work tool),
--      never a sledgehammer.
--   Every piece goes on through NPC Crew's own Gear-window path, in its order (BanditsNPCDialogWindow ctxWear / ctxEquip):
--   Interact.CaptureItemLook, BanditsNPC.CaptureWorn, then Interact.WearClothing / WearBag / EquipWeapon, and only after NPC
--   Crew says yes does the item leave its crate (then Storage.TellServerRemoved, like 54's gun). A melee swap hands her old
--   weapon back with its condition (HandBackOrDrop, as ctxEquip does). Whatever she took off lands in her bag (NPC Crew's
--   own hand-back); with RETURN_OLD it then goes into the crate the new piece came from, room permitting, so her bag does
--   not fill with old clothes. One Persistence.Record per member. No item goes to two people in one click.
--   One console line per member (what she got, or why not), one summary halo.
--   Skipped and said: not yours to command, a hand-over in flight, an old body (NPC Crew's own refusal), crew far away.
--
-- DESIGN (references, internal only): State of Decay 2's locker "equip best" button (one press, best-for-them pick from the
--   base supply), RimWorld outfit policies (pawns swap into better apparel from the stockpile and drop the old piece back),
--   Dwarf Fortress squad uniforms, and the loot-compare green arrow of Diablo / Borderlands for "clearly better" (a margin,
--   so a 1-point gain never churns her outfit). Ours: one Empire menu button, a halo with the result, a console line each.
-- PERFORMANCE: nothing per frame, per tick or on a timer. One pass on click: the base index (EmpireBaseCache) containers
--   are walked once to list candidates (after the first click only the containers holding clothing, bags or melee
--   weapons); item types are classified once per session and cached (types never change); per member a few short lists.
-- UNVERIFIED in game: the B42.22 names of Clothing getCoveredParts / getHolesNumber / getWetness / getBloodlevel (each read
--   in a pcall; a missing one counts as 1 part, no holes, dry, clean); bag capacity through getInventory():
--   getEffectiveCapacity(zombie) (NPC Crew's Haul reading); WearClothing's push-off putting the old piece in her bag and our
--   move of it back into the crate (hasRoomFor + AddItem) in SP; the HaloTextHelper field swap that mutes 54's halo.
--   Note: the engine counts a crew member's armour from a fresh item of the worn TYPE, so condition only decides which copy
--   she gets (and what comes back when she takes it off), not her protection today.

EmpireCrewGear = EmpireCrewGear or {}

local CFG = {
    NEAR_TILES     = 40,     -- crew this close count as "near the base" (EmpireCrewQoL.cfg.NEAR_TILES wins when 54 is loaded)
    MIN_DEF        = 15,     -- bite + scratch + bullet points a piece needs to count as armour at all
    BETTER         = 1.2,    -- a new piece must protect this many times as much as what it pushes off ...
    MIN_GAIN       = 10,     -- ... and this much more (defence points x body parts)
    WET_MAX        = 50,     -- wetness 0..100 above this: stays in the crate
    BLOOD_MAX      = 0.5,    -- blood 0..1 at or above this: stays in the crate
    MIN_BAG_GAIN   = 2,      -- capacity a bag must add over hers
    MIN_MELEE      = 0.8,    -- average damage of a "solid" melee weapon (a baseball bat or better)
    MIN_MELEE_COND = 0.3,    -- condition share a spare melee weapon needs
    BETTER_MELEE   = 1.3,    -- a melee swap must hit this many times as hard as hers
    RETURN_OLD     = true,   -- what she took off goes back into the crate the new piece came from
    ARM_FIRST      = true,   -- run "Arm the crew" (54) first
}
EmpireCrewGear.cfg = CFG

local TOOL_JOBS = { NPCForest = true, NPCFarm = true }   -- their melee slot is their work tool (forester's axe, farmer's spade)
local NEVER_MELEE = { ["Base.BareHands"] = true, ["Base.Sledgehammer"] = true, ["Base.Sledgehammer2"] = true }
EmpireCrewGear.NEVER_MELEE = NEVER_MELEE

local LOG = "[EmpireQoL] Crew gear: "

-- ---------- small helpers (same as 54_CrewQoL's locals) ----------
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

local function floorPos(o)
    return math.floor(o:getX()), math.floor(o:getY()), math.floor(o:getZ())
end

local function held(it)
    return EmpireAutoChores ~= nil and type(EmpireAutoChores.isHeld) == "function" and EmpireAutoChores.isHeld(it) == true
end

-- The NPC Crew calls Gear up needs, or nil + why.
local function gearApi()
    local B = BanditsNPC
    if type(B) ~= "table" then return nil, "NPC Crew isn't running" end
    local I = B.Interact
    if not (isFn(I, "WearClothing") and isFn(I, "LocationOf") and isFn(I, "EquipWeapon") and isFn(B, "IsMine")
            and type(BanditBrain) == "table" and type(BanditBrain.Get) == "function"
            and type(BanditZombie) == "table" and type(BanditZombie.CacheLightB) == "table"
            and type(BanditZombie.Cache) == "table") then
        return nil, "NPC Crew's wear and equip aren't available"
    end
    return { B = B, I = I, St = B.Storage, Pm = B.Persistence, Base = B.Base, Z = B.Zones }
end

function EmpireCrewGear.ready() return gearApi() ~= nil end

-- The crew base zone the player stands in, or nil.
local function crewZoneAt(api, x, y, z)
    if not (isFn(api.Base, "SiteNear") and isFn(api.Base, "Zone") and isFn(api.Z, "Contains")) then return nil end
    local zone = nil
    pcall(function()
        local site = api.Base.SiteNear(x, y, z)
        local zn = site and api.Base.Zone(site)
        if zn and api.Z.Contains(zn, x + 0.5, y + 0.5, z) then zone = zn end
    end)
    return zone
end

-- your crew near the base, nearest first: { {z=, brain=, d=} ... } (54's rule)
local function crewNear(api, player, zone)
    local near = CFG.NEAR_TILES
    if EmpireCrewQoL and type(EmpireCrewQoL.cfg) == "table" and tonumber(EmpireCrewQoL.cfg.NEAR_TILES) then
        near = tonumber(EmpireCrewQoL.cfg.NEAR_TILES)
    end
    local px, py = player:getX(), player:getY()
    local out = {}
    for id, e in pairs(BanditZombie.CacheLightB) do   -- keyed by id; BanditZombie.Cache holds the body under the same id
        local b = type(e) == "table" and e.brain or nil
        if type(b) == "table" and api.B.IsMine(b) then
            local z = BanditZombie.Cache[id]
            if z and not z:isDead() then
                local zx, zy, zz = z:getX(), z:getY(), z:getZ()
                local d = math.sqrt((zx - px) * (zx - px) + (zy - py) * (zy - py))
                local inArea = false
                if zone ~= nil then pcall(function() inArea = api.Z.Contains(zone, zx, zy, math.floor(zz)) and true or false end) end
                if inArea or d <= near then out[#out + 1] = { z = z, brain = b, d = d } end
            end
        end
    end
    table.sort(out, function(a, b) return a.d < b.d end)   -- a handful of bodies
    return out
end

local function liveBrain(m)
    local b = nil
    pcall(function() b = BanditBrain.Get(m.z) end)
    if type(b) ~= "table" then b = m.brain end
    return b
end

local function nameOf(it, ft)
    local n = nil
    pcall(function() n = it:getDisplayName() end)
    return n or ft
end

local function typeName(ft)
    local n = nil
    pcall(function() local s = getScriptManager():FindItem(ft); n = s and s:getDisplayName() end)
    return n or ft
end

-- ---------- what an item type is (cached per type for the session) ----------
local typeInfo = {}   -- fullType -> { kind = "cloth" | "bag" | "melee", ... } or false (none of these)
local noInstance = {} -- worn types NPC Crew could not instance this session
local bagTypeCap = {} -- worn bag type -> capacity

local function bodyGroup()
    local g = nil
    pcall(function() g = BodyLocations.getGroup("Human") end)
    return g
end

-- the body-location object of an item, the way WearClothing compares them (getBodyLocation, else canBeEquipped)
local function locObjOf(it, group)
    local obj = nil
    if not group then return nil end
    pcall(function()
        local l = nil
        if it.getBodyLocation then l = it:getBodyLocation() end
        if (l == nil or l == "") and it.canBeEquipped then l = it:canBeEquipped() end
        if l ~= nil and l ~= "" and type(l) ~= "string" and group:indexOf(l) ~= -1 then obj = l end
    end)
    return obj
end

local function number(v)
    v = tonumber(v) or 0
    if v ~= v then v = 0 end
    return v
end

local function classify(api, it)
    local I, B, info = api.I, api.B, false
    pcall(function()
        local ft = it:getFullType()
        if it.IsClothing and it:IsClothing() then
            local loc = I.LocationOf(it)
            if not loc then return end
            local b, s, u, parts, cmax = 0, 0, 0, 1, 0
            pcall(function() b = number(it:getBiteDefense()) end)
            pcall(function() s = number(it:getScratchDefense()) end)
            pcall(function() u = number(it:getBulletDefense()) end)
            pcall(function() local cp = it:getCoveredParts(); if cp and cp:size() > 0 then parts = cp:size() end end)
            pcall(function() cmax = number(it:getConditionMax()) end)
            info = { kind = "cloth", def = b + s + u, parts = parts, cmax = cmax, loc = loc, locObj = locObjOf(it, bodyGroup()) }
            return
        end
        if isFn(I, "IsBag") and I.IsBag(it) then
            if I.LocationOf(it) then info = { kind = "bag" } end   -- a bag she can wear (canBeEquipped)
            return
        end
        if instanceof(it, "HandWeapon") and it:isRanged() ~= true and not NEVER_MELEE[ft] then
            if B.Fishing and isFn(B.Fishing, "IsRod") and B.Fishing.IsRod(it) then return end
            local mn, mx, cmax = 0, 0, 0
            pcall(function() mn = number(it:getMinDamage()) end)
            pcall(function() mx = number(it:getMaxDamage()) end)
            pcall(function() cmax = number(it:getConditionMax()) end)
            info = { kind = "melee", avg = (mn + mx) / 2, cmax = cmax }
        end
    end)
    return info
end

-- a fresh item of a worn type, thrown away after reading (NPC Crew's D.Protection does the same)
local function instanceOf(ft)
    local it = nil
    pcall(function()
        if BanditCompatibility and type(BanditCompatibility.InstanceItem) == "function" then
            it = BanditCompatibility.InstanceItem(ft)
        elseif type(instanceItem) == "function" then
            it = instanceItem(ft)
        end
    end)
    return it
end

-- what a type is; nil when it cannot be read at all (then nothing of hers is replaced on a guess)
local function infoOf(api, ft)
    local info = typeInfo[ft]
    if info ~= nil then return info end
    if noInstance[ft] then return nil end
    local it = instanceOf(ft)
    if not it then noInstance[ft] = true; return nil end
    info = classify(api, it)
    typeInfo[ft] = info
    return info
end

local function condShare(it)
    local f = 1
    pcall(function()
        local mx = number(it:getConditionMax())
        if mx > 0 then f = number(it:getCondition()) / mx end
    end)
    if f < 0 then f = 0 elseif f > 1 then f = 1 end
    return f
end

local function usable(api, it)
    if isFn(api.B, "Usable") then
        local ok = false
        pcall(function() ok = api.B.Usable(it) and true or false end)
        return ok
    end
    local broken = false
    pcall(function() broken = it:isBroken() == true end)
    return not broken and condShare(it) > 0
end

local function wetOrBloody(it)
    local wet, blood = 0, 0
    pcall(function() wet = number(it:getWetness()) end)
    pcall(function()
        if it.getBloodlevel then blood = number(it:getBloodlevel())
        elseif it.getBloodLevel then blood = number(it:getBloodLevel()) end
    end)
    if blood > 1 then blood = blood / 100 end   -- some builds answer 0..100
    return wet > CFG.WET_MAX or blood >= CFG.BLOOD_MAX
end

local function pieceScore(it, info)
    local f = condShare(it)
    pcall(function()
        local h = number(it:getHolesNumber())
        if h > 0 then f = f * math.max(0, 1 - h / info.parts) end
    end)
    return info.def * info.parts * f
end

local function bagCap(it, z)
    local cap = 0
    pcall(function()
        local inv = it:getInventory()
        if not inv then return end
        if z then pcall(function() cap = number(inv:getEffectiveCapacity(z)) end) end
        if cap <= 0 then cap = number(inv:getCapacity()) end
    end)
    return cap
end

local function bagEmpty(it)
    local empty = false
    pcall(function() empty = it:getInventory():getItems():size() == 0 end)
    return empty
end

-- ---------- the candidates in base storage ----------
-- containers worth walking: all of them while a type in the base is still unclassified, else only those holding ours
local function containersToScan(idx)
    local want = {}
    for ft, rec in pairs(idx.byType or {}) do
        local info = typeInfo[ft]
        if info == nil then return idx.containers end
        if info and type(rec) == "table" and (rec.count or 1) > 0 and type(rec.containers) == "table" then
            for _, c in ipairs(rec.containers) do want[c] = true end
        end
    end
    local out = {}
    for _, c in ipairs(idx.containers or {}) do if want[c] then out[#out + 1] = c end end
    return out
end

-- { cloth = { [loc] = { {it, c, ft, info, score} ... } }, bags = {...}, melee = {...}, order = { loc... } }
local function collect(api, idx, z0)
    local cloth, bags, melee, n = {}, {}, {}, 0
    for _, c in ipairs(containersToScan(idx)) do
        local ok, err = pcall(function()
            local items = c:getItems()
            for i = 0, items:size() - 1 do
                local it = items:get(i)
                local ft = it:getFullType()
                local info = typeInfo[ft]
                if info == nil then info = classify(api, it); typeInfo[ft] = info end
                if info and not it:isFavorite() and not held(it) then
                    if info.kind == "cloth" then
                        if info.def >= CFG.MIN_DEF and usable(api, it) and not wetOrBloody(it) then
                            local s = pieceScore(it, info)
                            if s > 0 then
                                local l = cloth[info.loc]
                                if not l then l = {}; cloth[info.loc] = l end
                                l[#l + 1] = { it = it, c = c, ft = ft, info = info, score = s }; n = n + 1
                            end
                        end
                    elseif info.kind == "bag" then
                        if bagEmpty(it) then
                            local cap = bagCap(it, z0)
                            if cap > 0 then bags[#bags + 1] = { it = it, c = c, ft = ft, score = cap }; n = n + 1 end
                        end
                    elseif info.kind == "melee" then
                        local cs = condShare(it)
                        local ub = isFn(api.I, "UbMode") and api.I.UbMode(it)
                        if info.avg >= CFG.MIN_MELEE and cs >= CFG.MIN_MELEE_COND and not ub and usable(api, it) then
                            melee[#melee + 1] = { it = it, c = c, ft = ft, info = info, score = info.avg * (0.75 + 0.25 * cs) }
                            n = n + 1
                        end
                    end
                end
            end
        end)
        if not ok then print(LOG .. "skipped a container while listing spares: " .. tostring(err)) end
    end
    -- strongest location first (a full helmet before a hat); a short list, one row per body location
    local order = {}
    for loc, l in pairs(cloth) do
        local top = 0
        for _, e in ipairs(l) do if e.score > top then top = e.score end end
        order[#order + 1] = { loc = loc, top = top }
    end
    table.sort(order, function(a, b) if a.top ~= b.top then return a.top > b.top end return a.loc < b.loc end)
    return { cloth = cloth, bags = bags, melee = melee, order = order, n = n }
end

-- the best spare still in its crate and not handed out this click
local function bestFree(list, used)
    local best = nil
    for _, e in ipairs(list or {}) do
        if not used[e.it] and e.it:getContainer() == e.c and (best == nil or e.score > best.score) then best = e end
    end
    return best
end

-- ---------- what she wears now ----------
local function wornScore(api, brain, loc)
    local ft = type(brain.clothing) == "table" and brain.clothing[loc] or nil
    if not ft then return 0 end
    local info = infoOf(api, ft)
    if info == nil then return nil end
    if not (info and info.kind == "cloth") then return 0 end
    local f = 1
    local rec = type(brain.wornRec) == "table" and brain.wornRec[loc] or nil
    if type(rec) == "table" and (rec.t == nil or rec.t == ft) then
        if type(rec.c) == "number" and (info.cmax or 0) > 0 then f = math.max(0, math.min(1, rec.c / info.cmax)) end
        if type(rec.ho) == "table" then
            local h = 0
            for _ in pairs(rec.ho) do h = h + 1 end
            f = f * math.max(0, 1 - h / info.parts)
        end
    end
    return info.def * info.parts * f
end

-- the protection of everything a new piece would push off her (same location, or exclusive with it), or nil if unreadable
local function pushedOff(api, brain, info, group)
    local total, locs = 0, {}
    if type(brain.clothing) ~= "table" then return 0, locs end
    for loc, ft in pairs(brain.clothing) do
        if ft then
            local hit = loc == info.loc
            if not hit and info.locObj ~= nil then
                local other = infoOf(api, ft)
                local o = other and other.locObj or nil
                if o ~= nil then
                    if o == info.locObj then hit = true
                    else pcall(function() hit = group:isExclusive(info.locObj, o) and true or false end) end
                end
            end
            if hit then
                local s = wornScore(api, brain, loc)
                if s == nil then return nil end
                total = total + s
                locs[#locs + 1] = loc
            end
        end
    end
    return total, locs
end

-- ---------- putting it on (NPC Crew's Gear-window order) ----------
local function invSet(z)
    local set = {}
    pcall(function()
        local items = z:getInventory():getItems()
        for i = 0, items:size() - 1 do set[items:get(i)] = true end
    end)
    return set
end

-- the item becomes a type on her brain: take it out of its crate (NPC Crew's tool swap does the same)
local function takeOut(api, it)
    pcall(function()
        local c = it:getContainer()
        if c then
            c:Remove(it)
            if isFn(api.St, "TellServerRemoved") then api.St.TellServerRemoved(c, it) end
        end
    end)
end

-- what NPC Crew handed back into her bag goes into the crate the new piece came from. Returns moved, kept.
local function returnOld(player, z, before, crate)
    if not (CFG.RETURN_OLD and crate) then return 0, 0 end
    local fresh = {}
    pcall(function()
        local items = z:getInventory():getItems()
        for i = 0, items:size() - 1 do
            local k = items:get(i)
            if not before[k] then fresh[#fresh + 1] = k end
        end
    end)
    local moved, kept = 0, 0
    for _, k in ipairs(fresh) do
        local ok = false
        pcall(function()
            if crate:hasRoomFor(player, k) then
                z:getInventory():Remove(k)
                crate:AddItem(k)
                ok = true
            end
        end)
        if ok then moved = moved + 1 else kept = kept + 1 end
    end
    return moved, kept
end

local function look(api, it, brain)
    if isFn(api.I, "CaptureItemLook") then pcall(function() api.I.CaptureItemLook(it, brain) end) end
    local rec = nil
    if isFn(api.B, "CaptureWorn") then pcall(function() rec = api.B.CaptureWorn(it) end) end
    return rec
end

-- one NPC Crew call; a throw counts as a refusal and is printed
local function call(what, f, ...)
    local ok, a, b = pcall(f, ...)
    if not ok then print(LOG .. what .. " threw: " .. tostring(a)); return false, "error" end
    return a, b
end

-- ---------- one crew member ----------
local function gearOne(api, player, m, cand, used, group)
    local I, z = api.I, m.z
    local brain = liveBrain(m)
    local who = tostring(brain.fullname or m.brain.fullname or "crew member")
    local r = { who = who, got = {}, notes = {}, armour = 0, bag = 0, melee = 0, back = 0, kept = 0, refused = 0 }
    if isFn(api.B, "MayCommand") and not api.B.MayCommand(z) then r.skip = "not yours to command"; return r end
    if isFn(I, "HandoverBusy") and I.HandoverBusy(z, brain) then r.skip = "hand-over in flight"; return r end
    if api.Pm and isFn(api.Pm, "OldGen") and api.Pm.OldGen(z, brain) == true then r.skip = "old body"; return r end
    local function done(e, moved, kept, line)
        used[e.it] = true
        r.got[#r.got + 1] = nameOf(e.it, e.ft)
        r.back, r.kept = r.back + moved, r.kept + kept
        r.notes[#r.notes + 1] = line
    end

    -- 1. armour, strongest location first
    local better = 0
    for _, row in ipairs(cand.order) do
        local e = bestFree(cand.cloth[row.loc], used)
        if e then
            local cur, locs = pushedOff(api, brain, e.info, group)
            if cur == nil then
                r.notes[#r.notes + 1] = row.loc .. ": can't read what she wears"
            elseif e.score >= cur * CFG.BETTER and e.score - cur >= CFG.MIN_GAIN then
                local rec = look(api, e.it, brain)
                local before = invSet(z)
                local res = call("WearClothing", I.WearClothing, z, e.ft, e.info.loc, rec)
                if res == true then
                    takeOut(api, e.it)
                    local moved, kept = returnOld(player, z, before, e.c)
                    r.armour = r.armour + 1
                    done(e, moved, kept, string.format("wore %s (%s %d > %d%s)", e.ft, e.info.loc, math.floor(e.score + 0.5),
                        math.floor(cur + 0.5), #locs > 0 and (", off: " .. table.concat(locs, "+")) or ""))
                    brain = liveBrain(m)
                elseif res == nil then
                    r.skip = "not yours to command"; break
                else
                    r.refused = r.refused + 1
                    r.notes[#r.notes + 1] = "NPC Crew would not put on " .. e.ft
                end
            else
                better = better + 1
            end
        end
    end
    if r.skip and #r.got == 0 then return r end
    if better > 0 then r.notes[#r.notes + 1] = better .. " slot" .. (better == 1 and "" or "s") .. " already as good" end

    -- 2. bag
    local bagE = isFn(I, "WearBag") and bestFree(cand.bags, used) or nil
    if bagE and not r.skip then
        local bt = type(brain.bag) == "table" and brain.bag.name or nil
        local cur = 0
        if type(bt) == "string" and bt ~= "" then
            cur = bagTypeCap[bt]
            if cur == nil then
                local inst = instanceOf(bt)
                cur = inst and bagCap(inst, z) or nil
                bagTypeCap[bt] = cur
            end
        end
        if cur == nil then
            r.notes[#r.notes + 1] = "bag: can't read hers"
        elseif bagE.score >= cur + CFG.MIN_BAG_GAIN and bagEmpty(bagE.it) then
            local rec = look(api, bagE.it, brain)
            local before = invSet(z)
            local res = call("WearBag", I.WearBag, z, bagE.ft, rec)
            if res == true then
                takeOut(api, bagE.it)
                local moved, kept = returnOld(player, z, before, bagE.c)
                r.bag = 1
                done(bagE, moved, kept, string.format("bag %s (capacity %d > %d)", bagE.ft, math.floor(bagE.score + 0.5), math.floor(cur + 0.5)))
                brain = liveBrain(m)
            elseif res == nil then
                r.skip = "not yours to command"
            else
                r.refused = r.refused + 1
                r.notes[#r.notes + 1] = "NPC Crew would not take " .. bagE.ft
            end
        else
            r.notes[#r.notes + 1] = "bag: hers is as big"
        end
    end

    -- 3. melee
    local prog = nil
    if isFn(api.B, "ResolvedProgram") then pcall(function() prog = api.B.ResolvedProgram(brain) end) end
    local meleeE = (not r.skip) and bestFree(cand.melee, used) or nil
    if meleeE and type(brain.weapons) ~= "table" then
        meleeE = nil; r.notes[#r.notes + 1] = "melee: no weapon slots"
    elseif meleeE and prog and TOOL_JOBS[prog] then
        meleeE = nil; r.notes[#r.notes + 1] = "melee: left to her job (" .. tostring(prog) .. ")"
    end
    if meleeE then
        local old = brain.weapons.melee
        local none = type(old) ~= "string" or old == "" or old == "Base.BareHands"
        local curScore = 0
        if not none then
            local info = infoOf(api, old)
            curScore = nil
            if info and info.kind == "melee" then
                local cs = 1
                local ms = brain.npcMeleeState
                if type(ms) == "table" and (ms.t == nil or ms.t == old) and type(ms.c) == "number" and (info.cmax or 0) > 0 then
                    cs = math.max(0, math.min(1, ms.c / info.cmax))
                end
                curScore = info.avg * (0.75 + 0.25 * cs)
            end
        end
        local give = none or (curScore ~= nil and meleeE.score >= curScore * CFG.BETTER_MELEE and isFn(I, "HandBackOrDrop"))
        if give then
            -- captured before the swap: EquipWeapon overwrites npcMeleeState (ctxEquip's order)
            local oldCond, oldState = nil, nil
            pcall(function()
                local ms = brain.npcMeleeState
                if type(ms) == "table" and (ms.t == nil or ms.t == old) then oldCond = ms.c; oldState = ms end
            end)
            local before = invSet(z)
            local ok, slot = call("EquipWeapon", I.EquipWeapon, z, meleeE.ft, meleeE.it)
            if ok == true then
                takeOut(api, meleeE.it)
                if slot == "melee" and not none and isFn(I, "HandBackOrDrop") then
                    pcall(function() I.HandBackOrDrop(z, brain, old, oldCond, oldState) end)
                end
                local moved, kept = returnOld(player, z, before, meleeE.c)
                r.melee = 1
                done(meleeE, moved, kept, string.format("melee %s (%.2f > %s)", meleeE.ft, meleeE.score,
                    none and "none" or string.format("%.2f", curScore or 0)))
                brain = liveBrain(m)
            elseif ok == nil then
                r.skip = "not yours to command"
            else
                r.refused = r.refused + 1
                r.notes[#r.notes + 1] = "NPC Crew would not equip " .. meleeE.ft .. " (" .. tostring(slot) .. ")"
            end
        elseif curScore == nil then
            r.notes[#r.notes + 1] = "melee: can't read hers"
        else
            r.notes[#r.notes + 1] = "melee: hers is as good"
        end
    end

    if #r.got > 0 and api.Pm and isFn(api.Pm, "Record") then
        pcall(function() api.Pm.Record(z, liveBrain(m)) end)
    end
    return r
end

-- ---------- the arm step (54) ----------
local function gunOf(brain)
    local w = type(brain) == "table" and brain.weapons or nil
    if type(w) ~= "table" then return nil end
    if type(w.primary) == "table" and w.primary.name then return w.primary.name end
    if type(w.secondary) == "table" and w.secondary.name then return w.secondary.name end
    return nil
end

-- runs EmpireCrewQoL.armCrew with its halo muted (ours says it). Returns how many it armed, or nil + why not.
local function armFirst(player)
    if not CFG.ARM_FIRST then return nil, "off" end
    local Q = EmpireCrewQoL
    if not (type(Q) == "table" and type(Q.armCrew) == "function") then return nil, "Arm the crew isn't loaded" end
    if type(Q.armReady) == "function" and not Q.armReady() then return nil, "NPC Crew's hand-over isn't available" end
    local H, saved = HaloTextHelper, nil
    local muted = pcall(function() saved = H.addTextWithArrow; H.addTextWithArrow = function() end end)
    local ok, res = pcall(Q.armCrew, player)
    if muted then pcall(function() H.addTextWithArrow = saved end) end
    if not ok then print(LOG .. "arm step threw: " .. tostring(res)); return nil, "failed" end
    return res
end

-- ============================================================
-- Gear up the crew
-- ============================================================
function EmpireCrewGear.gearUp(player)
    player = player or getSpecificPlayer(0)
    if not player then return nil end
    local api, why = gearApi()
    if not api then
        say(player, why, false); print(LOG .. why); return nil
    end
    if isMP() then
        say(player, "Gear up the crew works in single player only", false); print(LOG .. "multiplayer, not run"); return nil
    end
    local idx = EmpireBaseCache and type(EmpireBaseCache.get) == "function" and EmpireBaseCache.get() or nil
    if not idx then
        say(player, "Stand in your base first", false); print(LOG .. "not in a base"); return nil
    end
    local px, py, pz = floorPos(player)
    local zone = crewZoneAt(api, px, py, pz)
    local members = crewNear(api, player, zone)
    if #members == 0 then
        say(player, "No crew near the base", false); print(LOG .. "no crew near the base"); return 0
    end

    -- 0. guns first (54), then see who got one
    local gunBefore = {}
    for i, m in ipairs(members) do gunBefore[i] = gunOf(liveBrain(m)) end
    local armed, armWhy = armFirst(player)
    if armed == nil and armWhy ~= "off" then print(LOG .. "arm step not run: " .. tostring(armWhy)) end
    idx = EmpireBaseCache.get() or idx

    local cand = collect(api, idx, members[1].z)
    local group = bodyGroup()
    local used = {}
    local tot = { geared = 0, armour = 0, bags = 0, melee = 0, guns = 0, skipped = 0, back = 0, refused = 0 }
    local named = {}
    for i, m in ipairs(members) do
        local r = gearOne(api, player, m, cand, used, group)
        local gun = gunOf(liveBrain(m))
        if gun and gun ~= gunBefore[i] then
            r.gun = gun
            table.insert(r.got, 1, typeName(gun))
            tot.guns = tot.guns + 1
        end
        if #r.got > 0 then
            tot.geared = tot.geared + 1
            tot.armour, tot.bags, tot.melee, tot.back = tot.armour + r.armour, tot.bags + r.bag, tot.melee + r.melee, tot.back + r.back
            local shown = {}
            for k = 1, math.min(3, #r.got) do shown[k] = r.got[k] end
            if #r.got > 3 then shown[#shown + 1] = "+" .. (#r.got - 3) end
            named[#named + 1] = r.who .. " (" .. table.concat(shown, ", ") .. ")"
        end
        if r.skip and #r.got == 0 then tot.skipped = tot.skipped + 1 end
        tot.refused = tot.refused + r.refused
        local parts = {}
        if r.gun then parts[#parts + 1] = "gun " .. r.gun .. " (Arm the crew)" end
        for _, s in ipairs(r.notes) do parts[#parts + 1] = s end
        if r.back > 0 then parts[#parts + 1] = r.back .. " old piece" .. (r.back == 1 and "" or "s") .. " back in the crate" end
        if r.kept > 0 then parts[#parts + 1] = r.kept .. " old piece" .. (r.kept == 1 and "" or "s") .. " stayed in her bag (crate full)" end
        if r.skip then parts[#parts + 1] = "skipped: " .. r.skip end
        print(LOG .. r.who .. ": " .. (#r.got > 0 and ("got " .. #r.got .. "; ") or "nothing new; ")
            .. (#parts > 0 and table.concat(parts, "; ") or "nothing better in the base"))
    end
    if tot.geared > 0 and type(EmpireBaseCache.invalidate) == "function" then EmpireBaseCache.invalidate() end
    print(string.format("%sgeared %d of %d crew: armour %d, bags %d, melee %d, guns %d; old pieces back in crates %d; skipped %d; "
        .. "refused by NPC Crew %d; spares listed %d", LOG, tot.geared, #members, tot.armour, tot.bags, tot.melee, tot.guns, tot.back,
        tot.skipped, tot.refused, cand.n))
    if tot.geared > 0 then
        local msg
        if tot.geared <= 2 then
            msg = "Geared " .. table.concat(named, ", ")
        else
            local bits = {}
            if tot.armour > 0 then bits[#bits + 1] = tot.armour .. " armour" end
            if tot.bags > 0 then bits[#bits + 1] = tot.bags .. (tot.bags == 1 and " bag" or " bags") end
            if tot.melee > 0 then bits[#bits + 1] = tot.melee .. (tot.melee == 1 and " weapon" or " weapons") end
            if tot.guns > 0 then bits[#bits + 1] = tot.guns .. (tot.guns == 1 and " gun" or " guns") end
            msg = "Geared " .. tot.geared .. " crew: " .. table.concat(bits, ", ")
        end
        say(player, msg, true)
    elseif tot.skipped == #members then
        say(player, "No crew free to gear up right now", false)
    elseif tot.refused > 0 then
        say(player, "NPC Crew would not take the spare gear", false)
    elseif cand.n == 0 then
        say(player, "No spare armour, bags or weapons in the base", false)
    else
        say(player, "The crew already have the best gear here", true)
    end
    return tot.geared, tot
end

-- global for the Empire menu (Numpad 0 > Base > Gear up the crew)
function EmpireQoL_CrewGearUp(player) return EmpireCrewGear.gearUp(player) end

print("[EmpireQoL] Crew gear loaded: Empire menu > Base > Gear up the crew (gun via Arm the crew, best armour per slot x"
    .. CFG.BETTER .. ", biggest empty bag, solid melee)")
