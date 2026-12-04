-- Empire QoL - Crew slaughter (2 Dec 2026): NPC Crew's slaughter is switched on, once, in every pen of your crew bases,
-- with a farmer's rules, and the Hands off tab says the rules and what only you can fix. Built on the NPC Crew mod
-- (Bandits), version 3.14.93.1.
-- King, 2 Dec 2026: "turn slaughter on.. appropriate tho.." (planning a pen for long-term food) and "i want to be as
-- hands off as possible".
--
-- WHAT IT DOES (single player; shortly after load, then every 10 game minutes; EmpireCrewSlaughter.auto):
--   1. ONCE A PEN. Every animal pen of your crew bases (Lv.ZonesOfSite: one pen group, its rules kept under its lead
--      zone) gets these rules through NPC Crew's own setter, Lv.SetRule (client/BanditsNPCLivestockNet.lua:328, the
--      call its Slaughter window makes, client/ISUI/BanditsNPCLivestockSlaughterWindow.lua:466), in the window's
--      order (SW:flush, :1482): the counts, then the age rule, then the switch last.
--        killMax chicken, pig, turkey = 10   at most 10 grown animals of that kind in a pen; above that NPC Crew's
--                                             stock rule takes the spare males first, then the oldest
--                                             (shared/BanditsNPCLivestockSlaughter.lua:718 Lv.SlaughterPlan)
--        killAge = 0                          the old-age rule off: NPC Crew's 99 % would take a milking cow or ewe
--        kill = true                          the switch (NPC Crew stores the pen's shape with it, killSig)
--      Left at NPC Crew's own defaults (shared/BanditsNPCLivestock.lua:1190 Lv.RULE_DEFAULTS, :1254
--      Lv.KILL_COUNT_DEFAULT): at most 1 male of each kind and 1 kept for breeding (killMales 1, killKeep 1), 2 animals
--      a pen a day (killDay 2), no herd cap for cows and sheep (killMax 0), carcasses and bones taken care of.
--      NPC Crew itself never slaughters a young animal, a pregnant one, a mother whose young still need her, a named
--      animal, the last female of a kind or the breeding male (Lv.SlaughterPlan's protections). With no cap and no age
--      rule a cow or ewe is never taken at all, so the milk keeps coming; cows and sheep give meat through spare bulls
--      and rams.
--   2. YOUR WORD STANDS. A pen whose slaughter rules you set or change in NPC Crew's window (on, off, a count, the age
--      rule, the day limit), before this file got to it or after, is yours: it is never written again (ModData
--      "EmpireCrewSlaughter", hand). Switched off there (kill false), it stays off.
--   3. A PEN THAT CHANGES SHAPE. NPC Crew counts slaughter as off when a pen is joined to or split from another (the
--      stored shape no longer matches: Lv.KillRules "groupchanged"), and its sweep clears the switch
--      (shared/BanditsNPCLivestockHerd.lua:870). A pen that still has this file's rules untouched gets the switch
--      again.
--   4. NEVER: a pen two of your crew bases both reach (it is yours, as in 79 Crew hands off), multiplayer, while Hands
--      off is off (79's switch), or while NPC Crew can't slaughter (Lv.KillLive false) or its animal keeping is off.
--   5. THE HANDS OFF TAB (76): one line, "Slaughter", read from NPC Crew's own state each time (Lv.KillRules), and a
--      to-do for what only you can fix: no knife the keepers can reach (Lv.ToolNeeds "missing"), and no usable butcher
--      hook while a pig, cow or sheep is due (NPC Crew hangs those on the hook: "No butcher hook assigned - cows, sheep
--      and pigs are neither slaughtered nor butchered", client/ISUI/BanditsNPCLivestockPanel.lua:4041).
--
-- Console lines start with [EmpireCrewSlaughter]: one line a base when something changed.

EmpireCrewSlaughter = EmpireCrewSlaughter or {}
local M = EmpireCrewSlaughter

local CFG = {
    ENABLED     = true,  -- false: nothing is written, the Hands off line still says what NPC Crew does
    START_DELAY = 800,   -- ticks after load before the first pass (79 Crew hands off runs at 700)
    HERD        = 10,    -- grown chickens, turkeys or pigs a pen keeps
    CAPPED      = { "chicken", "pig", "turkey" },   -- sorted, as the window sends its counts
    AGE         = 0,     -- the old-age rule: 0 = off
    CACHE_MS    = 2000,  -- the tab's line and to-dos are worked out at most this often
}
M.cfg = CFG

-- what NPC Crew hangs on the butcher hook, and how the to-do names them
local BIG = { cow = "cows", pig = "pigs", sheep = "sheep" }
local BIG_ORDER = { "pig", "cow", "sheep" }
-- every slaughter field of a pen's record (BanditsNPCLivestock.lua:1212-1213; killSig only comes with kill)
local KILL_FIELDS = { "kill", "killAge", "killDay", "killMax", "killMales", "killKeep" }

local TAG = "[EmpireCrewSlaughter] "
local STORE = "EmpireCrewSlaughter"

local told, cache = {}, nil
function M.resetSession() told, cache = {}, nil end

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
    if type(d.ours) ~= "table" then d.ours = {} end   -- [sk|lead] = { lead, want, sig, fail }: rules this file wrote
    if type(d.hand) ~= "table" then d.hand = {} end   -- [sk|zone key] = true: a pen whose slaughter rules are yours
    return d
end

local function hours()
    local h = 0
    pcall(function() h = getGameTime():getWorldAgeHours() end)
    return tonumber(h) or 0
end

local function quoted(list)
    local out = {}
    for i, n in ipairs(list) do out[i] = "\"" .. tostring(n) .. "\"" end
    if #out <= 1 then return out[1] or "" end
    return table.concat(out, ", ", 1, #out - 1) .. " and " .. out[#out]
end

-- what this file writes to a pen, in the window's order: the counts, the age rule, the switch last
function M.entries()
    local out = {}
    for _, gk in ipairs(CFG.CAPPED) do out[#out + 1] = { field = "killMax", key = gk, value = CFG.HERD } end
    out[#out + 1] = { field = "killAge", value = CFG.AGE }
    out[#out + 1] = { field = "kill", value = true }
    return out
end

local function wantNow()
    local w = { killMax = {}, killAge = nil }
    for _, e in ipairs(M.entries()) do
        if e.field == "killMax" then w.killMax[e.key] = e.value
        elseif e.field == "killAge" then w.killAge = e.value end
    end
    return w
end

-- the words of the rules, for the console and the Hands off line
local function rulesText(males, herd)
    return "keeps " .. tostring(males) .. " male of each kind and every cow and ewe, culls chickens, turkeys and pigs"
        .. " above " .. tostring(herd) .. " grown a pen, never the young or pregnant"
end

-- ---------- NPC Crew ----------
local function api()
    local B = BanditsNPC
    if type(B) ~= "table" then return nil, "NPC Crew isn't running" end
    local R, Lv = B.BeaconRegistry, B.Livestock
    if not (isFn(R, "Sites") and isFn(R, "KeyFor")) then return nil, "NPC Crew bases aren't loaded" end
    if not (isFn(Lv, "ZonesOfSite") and isFn(Lv, "SetRule") and isFn(Lv, "ZoneRec") and isFn(Lv, "KillRules")) then
        return nil, "NPC Crew's animal keeping isn't loaded"
    end
    if type(Lv.RULE_FIELDS) ~= "table" or Lv.RULE_FIELDS.kill ~= "bool" or Lv.RULE_FIELDS.killMax ~= "counts" then
        return nil, "this NPC Crew has no slaughter rules"
    end
    return { B = B, R = R, Lv = Lv }
end

function M.ready() return api() ~= nil end

-- why nothing can be switched on now ("keeper" | "notlive"), and the words; nil when it can
local function blocked(a)
    if isFn(a.B, "KeeperEnabled") then
        local on = true
        pcall(function() on = a.B.KeeperEnabled() == true end)
        if not on then return "keeper", "NPC Crew's animal keeping is switched off" end
    end
    if not isFn(a.Lv, "KillLive") then return "notlive", "this NPC Crew can't slaughter" end
    local live = false
    pcall(function() live = a.Lv.KillLive() == true end)
    if not live then return "notlive", "NPC Crew's slaughter is locked" end
    return nil
end

local function paused(a)
    local p = false
    if isFn(a.Lv, "KillPaused") then pcall(function() p = a.Lv.KillPaused() == true end) end
    return p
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

-- your crew bases and their pens: { { site, sk, pens = { { g, lead, keys, name, shared } } } }. NPC Crew gives a pen to
-- every base within 75 tiles of it (Lv.ZonesOfSite, no owner), so a pen between two beacons is in both: shared.
local function basesOf(a)
    local bases, owners = {}, {}
    for _, site in ipairs(mySites(a)) do
        local sk = nil
        pcall(function() sk = a.R.KeyFor(site.x, site.y, site.z or 0) end)
        if type(sk) == "string" then
            local groups = {}
            pcall(function()
                local l = a.Lv.ZonesOfSite(site)
                if type(l) == "table" then groups = l end
            end)
            local pens, seen = {}, {}
            for _, g in ipairs(groups) do
                if type(g) == "table" and g.lead ~= nil then
                    local keys = {}
                    for _, k in ipairs(type(g.keys) == "table" and g.keys or { g.lead }) do
                        keys[#keys + 1] = tostring(k)
                    end
                    local nm = (type(g.name) == "string" and g.name ~= "") and g.name or ("pen " .. tostring(g.lead))
                    pens[#pens + 1] = { g = g, lead = tostring(g.lead), keys = keys, name = nm }
                    for _, k in ipairs(keys) do
                        if not seen[k] then seen[k] = true; owners[k] = (owners[k] or 0) + 1 end
                    end
                end
            end
            bases[#bases + 1] = { site = site, sk = sk, pens = pens }
        end
    end
    for _, b in ipairs(bases) do
        for _, p in ipairs(b.pens) do
            for _, k in ipairs(p.keys) do
                if (owners[k] or 0) > 1 then p.shared = true end
            end
        end
    end
    return bases
end
M.basesOf = basesOf

local function rawOf(a, sk, k)
    local r = nil
    pcall(function() r = a.Lv.ZoneRec(sk, k) end)
    return type(r) == "table" and r or nil
end

local function hasKillFields(r)
    if type(r) ~= "table" then return false end
    for _, f in ipairs(KILL_FIELDS) do
        if r[f] ~= nil then return true end
    end
    return false
end

local function rulesOf(a, sk, lead)
    local R = nil
    pcall(function() R = a.Lv.KillRules(sk, lead) end)
    return type(R) == "table" and R or {}
end

local function count(a, R, which, gk, dflt)
    local v = nil
    if isFn(a.Lv, "KillCount") then pcall(function() v = a.Lv.KillCount(R, which, gk) end) end
    return tonumber(v) or dflt
end

-- How a pen's record stands against what this file wrote (want):
--   "off"     switched off by hand (kill false: NPC Crew's window sends false; its own sweep clears to nil)
--   "edited"  a slaughter value this file never wrote
--   "full"    every value this file writes is there (the switch on, or cleared by NPC Crew's sweep)
--   "part"    some are there and nothing else (a write was refused half way)
local function standing(r, want)
    if type(r) ~= "table" then return "part" end
    if r.kill == false then return "off" end
    if r.kill ~= nil and r.kill ~= true then return "edited" end
    if r.killDay ~= nil or r.killMales ~= nil or r.killKeep ~= nil then return "edited" end
    if r.killAge ~= nil and r.killAge ~= want.killAge then return "edited" end
    local full = (r.killAge == want.killAge)
    local m = r.killMax
    if m ~= nil and type(m) ~= "table" then return "edited" end
    if type(m) == "table" then
        for k, v in pairs(m) do
            if (want.killMax or {})[k] ~= v then return "edited" end
        end
    end
    for k in pairs(want.killMax or {}) do
        if type(m) ~= "table" or m[k] == nil then full = false end
    end
    return full and "full" or "part"
end
M.standing = standing

local function handPen(d, sk, p)
    for _, k in ipairs(p.keys) do
        if d.hand[sk .. "|" .. k] then return true end
    end
    return false
end

local function markHand(d, sk, p)
    for _, k in ipairs(p.keys) do d.hand[sk .. "|" .. k] = true end
    for _, k in ipairs(p.keys) do d.ours[sk .. "|" .. k] = nil end
end

-- this file's record of the pen: under its lead, else under another of its zones (the lead moved)
local function oursOf(d, sk, p)
    local rec = d.ours[sk .. "|" .. p.lead]
    if type(rec) == "table" then return rec, p.lead end
    for _, k in ipairs(p.keys) do
        rec = d.ours[sk .. "|" .. k]
        if type(rec) == "table" then return rec, k end
    end
    return nil, nil
end

-- NPC Crew's setter, one value. Returns ok, code.
local function write(a, sk, lead, e)
    local ok, code = false, nil
    local fine = pcall(function() ok, code = a.Lv.SetRule(sk, lead, e.field, e.value, e.key) end)
    if not fine then return false, "error" end
    return ok == true, code
end

-- writes the rules (only = "kill": just the switch). Returns true, or false and "field: code".
local function apply(a, sk, p, only)
    for _, e in ipairs(M.entries()) do
        if only == nil or e.field == only then
            local ok, code = write(a, sk, p.lead, e)
            if not ok then return false, e.field .. ": " .. tostring(code or "refused") end
        end
    end
    return true
end

-- One pen. Returns what happened: "on", "again", "hand", "handoff", "fail" (with the words), or nil.
local function penPass(a, d, b, p)
    if p.shared or handPen(d, b.sk, p) then return nil end
    local rec, at = oursOf(d, b.sk, p)
    local r = rawOf(a, b.sk, p.lead)
    if not rec then
        for _, k in ipairs(p.keys) do
            if hasKillFields(rawOf(a, b.sk, k)) then
                markHand(d, b.sk, p)
                return "hand"
            end
        end
        rec = { lead = p.lead, want = wantNow(), at = hours() }
        d.ours[b.sk .. "|" .. p.lead] = rec   -- before writing: a half-written pen is still this file's
        local ok, why = apply(a, b.sk, p, nil)
        if not ok then rec.fail = why; return "fail", why end
        rec.fail = nil
        return "on"
    end
    local want = type(rec.want) == "table" and rec.want or wantNow()
    if at ~= p.lead then
        -- the lead moved to a zone this file never wrote: start there, unless it holds rules of yours
        if hasKillFields(r) then markHand(d, b.sk, p); return "hand" end
        local old = rawOf(a, b.sk, at)
        local st = standing(old, want)
        if st == "off" or st == "edited" then markHand(d, b.sk, p); return (st == "off") and "handoff" or "hand" end
        d.ours[b.sk .. "|" .. at] = nil
        rec = { lead = p.lead, want = wantNow(), at = hours() }
        d.ours[b.sk .. "|" .. p.lead] = rec
        local ok, why = apply(a, b.sk, p, nil)
        if not ok then rec.fail = why; return "fail", why end
        return "again"
    end
    local st = standing(r, want)
    if st == "off" then markHand(d, b.sk, p); return "handoff" end
    if st == "edited" then markHand(d, b.sk, p); return "hand" end
    if st == "part" then
        local ok, why = apply(a, b.sk, p, nil)
        if not ok then
            local again = rec.fail == why
            rec.fail = why
            if again then return nil end   -- said once already
            return "fail", why
        end
        rec.fail = nil
        return "on"
    end
    -- every value is there: is the switch on for the pen as it is today?
    local R = rulesOf(a, b.sk, p.lead)
    if r.kill == true and R.state == "on" then rec.fail = nil; return nil end
    if R.bad == true or R.state == "unknown" then return nil end
    local ok, why = apply(a, b.sk, p, "kill")
    if not ok then
        local again = rec.fail == why
        rec.fail = why
        if again then return nil end
        return "fail", why
    end
    local was = rec.fail
    rec.fail = nil
    return was and "on" or "again"
end

-- ---------- the pass ----------
local function handsOffOff()
    local H = EmpireCrewHandsOff
    if not isFn(H, "isAuto") then return false end
    local on = true
    pcall(function() on = H.isAuto() == true end)
    return not on
end

-- One pass over your crew bases' pens. Returns the number of pens switched on (or on again).
function M.auto()
    if mpClient() or not CFG.ENABLED then return 0 end
    if handsOffOff() then return 0 end
    local a, why = api()
    if not a then say("api", "nothing done: " .. why); return 0 end
    local bases = basesOf(a)
    local any = false
    for _, b in ipairs(bases) do
        for _, p in ipairs(b.pens) do
            if not p.shared then any = true end
        end
    end
    if not any then return 0 end
    local code, words = blocked(a)
    if code then say("blocked", "nothing switched on: " .. words); return 0 end
    told.blocked = nil
    local d = store()
    if not d then return 0 end
    local n = 0
    for _, b in ipairs(bases) do
        local on, again, hand, off, fail = {}, {}, {}, {}, {}
        for _, p in ipairs(b.pens) do
            local ok, what, w = pcall(penPass, a, d, b, p)
            if not ok then
                fail[#fail + 1] = "\"" .. p.name .. "\" failed: " .. tostring(what)
            elseif what == "on" then on[#on + 1] = p.name; n = n + 1
            elseif what == "again" then again[#again + 1] = p.name; n = n + 1
            elseif what == "hand" then hand[#hand + 1] = p.name
            elseif what == "handoff" then off[#off + 1] = p.name
            elseif what == "fail" then
                fail[#fail + 1] = "\"" .. p.name .. "\" not switched on (NPC Crew said " .. tostring(w)
                    .. "), tried again in 10 minutes"
            end
        end
        local parts = {}
        if #on > 0 then
            parts[#parts + 1] = "slaughter switched on in " .. quoted(on) .. ": " .. rulesText(1, CFG.HERD)
        end
        if #again > 0 then
            parts[#parts + 1] = quoted(again) .. " changed shape, so slaughter is switched on again with the same rules"
        end
        if #hand > 0 then
            parts[#parts + 1] = quoted(hand) .. ((#hand == 1) and " has" or " have")
                .. " slaughter rules set by hand: left as they are"
        end
        if #off > 0 then
            parts[#parts + 1] = "slaughter switched off by hand in " .. quoted(off) .. ": it stays off"
        end
        for _, f in ipairs(fail) do parts[#parts + 1] = f end
        if #parts > 0 then say(b.sk, "beacon " .. b.sk .. ": " .. table.concat(parts, "; ")) end
    end
    if n > 0 then cache = nil end
    return n
end

-- ---------- the Hands off tab ----------
local function fixAnimals(player)
    local J = EmpireCrewJobs
    if not isFn(J, "baseStep") then return nil end
    local ok, step = pcall(J.baseStep, player, nil, "animals")
    if ok and type(step) == "table" then return step end
    return nil
end

-- the big animals of a pen that NPC Crew's rules would slaughter now (by its own counts), as words: "pigs", "cows"
local function bigDue(a, b, p, R)
    if not isFn(a.Lv, "SlaughterPreview") then return {} end
    local pv = nil
    pcall(function() pv = a.Lv.SlaughterPreview(b.sk, p.g) end)
    if type(pv) ~= "table" or pv.state ~= "ok" or type(pv.counts) ~= "table" then return {} end
    local out = {}
    for _, gk in ipairs(BIG_ORDER) do
        local c = pv.counts[gk]
        if type(c) == "table" then
            local males = count(a, R, "males", gk, 1)
            local max = count(a, R, "max", gk, 0)
            local m, adult = tonumber(c.m) or 0, tonumber(c.adult) or 0
            if m > males or (max > 0 and adult > max) then out[#out + 1] = BIG[gk] end
        end
    end
    return out
end

local function listWords(list)
    if #list <= 1 then return list[1] or "" end
    return table.concat(list, ", ", 1, #list - 1) .. " and " .. list[#list]
end

local function build(player)
    local v = { needs = {}, line = nil }
    if mpClient() then return v end
    local a = api()
    if not a then return v end
    local bases = basesOf(a)
    -- a pen two bases reach is one pen (its smallest zone key)
    local function penId(p)
        local ks = {}
        for i, k in ipairs(p.keys) do ks[i] = k end
        table.sort(ks)
        return ks[1] or p.lead
    end
    local pens, own, counted = 0, 0, {}
    for _, b in ipairs(bases) do
        for _, p in ipairs(b.pens) do
            local id = penId(p)
            if not counted[id] then
                counted[id] = true
                pens = pens + 1
                if not p.shared then own = own + 1 end
            end
        end
    end
    if pens == 0 then return v end
    local code, words = blocked(a)
    if code == "keeper" then
        v.line = { label = "Slaughter", value = "off: " .. words, tone = "dim" }
        return v
    end
    local d = store() or { ours = {}, hand = {} }
    local many = #bases > 1
    local onOurs, onOwn, offHand, waiting, offOther, shared, listed = {}, {}, {}, {}, {}, {}, {}
    local herd, males = CFG.HERD, 1
    -- the hook is read only while NPC Crew's hook part works (Lv.KillRules reads Lv.Hook only then)
    local hookLive = false
    if isFn(a.Lv, "HookLive") then pcall(function() hookLive = a.Lv.HookLive() == true end) end
    for i, b in ipairs(bases) do
        local where = many and ("Crew base " .. i .. ": ") or ""
        local knife, hookDue, hookState = false, {}, nil
        for _, p in ipairs(b.pens) do
            local R = rulesOf(a, b.sk, p.lead)
            local on = R.state == "on" and R.bad ~= true
            local rec = oursOf(d, b.sk, p)
            local mine = (type(rec) == "table") and not handPen(d, b.sk, p)
                and standing(rawOf(a, b.sk, p.lead), type(rec.want) == "table" and rec.want or wantNow()) == "full"
            local id = penId(p)
            local first = not listed[id]
            listed[id] = true
            if not first then   -- already on the line from the other base
            elseif p.shared then
                if on then onOwn[#onOwn + 1] = p.name else shared[#shared + 1] = p.name end
            elseif on and mine then
                onOurs[#onOurs + 1] = p.name
                males = count(a, R, "males", "chicken", 1)
                herd = count(a, R, "max", "chicken", CFG.HERD)
            elseif on then onOwn[#onOwn + 1] = p.name
            elseif handPen(d, b.sk, p) then offHand[#offHand + 1] = p.name
            elseif type(rec) == "table" then waiting[#waiting + 1] = p.name
            else offOther[#offOther + 1] = p.name end
            if on then
                if not knife and isFn(a.Lv, "ToolNeeds") then
                    local res = nil
                    pcall(function() res = a.Lv.ToolNeeds(b.site, p.g, "knife") end)
                    if res == "missing" then knife = true end
                end
                if hookLive and R.hookOk ~= true and R.hook ~= "nosquare" then
                    for _, w in ipairs(bigDue(a, b, p, R)) do
                        local seen = false
                        for _, x in ipairs(hookDue) do if x == w then seen = true end end
                        if not seen then hookDue[#hookDue + 1] = w end
                    end
                    hookState = R.hook
                end
            end
        end
        if knife then
            v.needs[#v.needs + 1] = { text = where .. "No knife for slaughter: put a kitchen knife, hunting knife or"
                .. " meat cleaver in the collection crate.", tip = "The animal keepers slaughter and butcher only with a"
                .. " knife they can reach: in their bag, a crew bin or the collection crate (Hands off keeps knives there)." }
        end
        if #hookDue > 0 then
            local text
            if hookState == "gone" then
                text = where .. "The butcher hook is gone, so the spare " .. listWords(hookDue) .. " wait: put one up"
                    .. " again and assign it in the Animals tab."
            elseif hookState ~= nil and hookState ~= "unset" then
                text = where .. "The butcher hook can't be used, so the spare " .. listWords(hookDue) .. " wait: assign"
                    .. " it again in the Animals tab."
            else
                text = where .. "No butcher hook, so the spare " .. listWords(hookDue) .. " wait: put one up near the"
                    .. " pens and assign it in the Animals tab."
            end
            v.needs[#v.needs + 1] = { text = text, fix = fixAnimals(player), tip = "Pigs, cows and sheep are"
                .. " slaughtered only on a butcher hook (it needs a Large Hook, which the crew forge makes). Assign it with"
                .. " \"Assign butcher hook\" in NPC Crew's Animals tab." }
        end
    end
    -- the one line
    local parts = {}
    local nOn = #onOurs + #onOwn
    if nOn == 0 then
        if code == "notlive" then parts[1] = "off: " .. words
        elseif #offHand > 0 and #offHand == own then parts[1] = "off, as you set it"
        elseif #waiting > 0 then parts[1] = "off for now: switched on again within 10 minutes"
        else parts[1] = "off" end
    else
        local head = "on in " .. ((nOn == pens) and ((pens == 1) and "the pen" or ("all " .. pens .. " pens"))
            or (nOn .. " of " .. pens .. " pens"))
        if paused(a) then head = head .. ", but paused in NPC Crew's settings" end
        if #onOurs > 0 then head = head .. ": " .. rulesText(males, herd) end
        parts[1] = head
        if #onOwn > 0 then parts[#parts + 1] = quoted(onOwn) .. " with your own rules" end
    end
    if nOn > 0 or code ~= "notlive" then
        if #offHand > 0 and not (nOn == 0 and #offHand == own) then
            parts[#parts + 1] = quoted(offHand) .. " off, as you set it"
        end
        if #waiting > 0 and nOn > 0 then parts[#parts + 1] = quoted(waiting) .. " on again within 10 minutes" end
        if #shared > 0 then parts[#parts + 1] = quoted(shared) .. " off: two crew bases reach it, so it's yours" end
    end
    local text = table.concat(parts, ". ")
    v.line = { label = "Slaughter", value = text:sub(1, 1):upper() .. text:sub(2) .. ".",
        tone = (nOn > 0) and "text" or "dim" }
    return v
end

function M.view(player)
    local now = 0
    pcall(function() now = getTimestampMs() end)
    now = tonumber(now) or 0
    if cache and now >= cache.at and now - cache.at < CFG.CACHE_MS then return cache.v end
    local ok, v = pcall(build, player)
    if not ok or type(v) ~= "table" then
        say("view", "the Hands off line failed: " .. tostring(v))
        v = { needs = {}, line = nil }
    end
    cache = { at = now, v = v }
    return v
end

-- the Hands off tab's to-dos ({ text, tip, fix }) and its one line ({ label, value, tone }, nil with no pen)
function M.needs(player) return M.view(player).needs end
function M.line(player) return M.view(player).line end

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

print("[EmpireQoL] Crew slaughter loaded: slaughter on once in every crew pen (1 male of each kind, every cow and ewe,"
    .. " 10 grown chickens, turkeys or pigs a pen), never over your own choice, every 10 game minutes in single player")
