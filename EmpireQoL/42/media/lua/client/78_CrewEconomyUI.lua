-- Empire QoL - Crew economy window (1 Dec 2026): who does what, what is made and used per day, what is running out,
-- what is holding a chain up, and what to go out and loot.
-- King: "the crew economy tab still arent the best UI... maybe text over lap each other and still confusing what is
--        what... and also for crew profile add their image... just better... come on man... design this bset". The
--        economy he wants: "a good input and output type thing where theres reason we go out and keep looting... even
--        normal daily things like cooking ware ... crew can turn it into scrap or base resource and craft into
--        something more useful like ammo". And: "most salvage trades should almost act like individual survivors and
--        they go out and salvage... sometimes they find rare finds".
--
-- THE WINDOW (Empire menu > Crew economy; EmpireCrewEconomy.open, called by EmpireCrewWork.openReport):
--   Top: five tiles (crew at work, days of food, what runs out first, what to bring back, water a day) and the
--   "Work days" and "Text size" buttons. Then three tabs:
--   1. CREW. A scrolling roster of cards (round initials avatar, name, job chip, one status line with a coloured
--      dot: working / short / idle / resting / unwell / away). The selected member on the right: a big portrait (the
--      game's 3D model of her), name and trade, skill bar, wellbeing and its five needs, made today, what she is short
--      of, her rare finds, her job (Assign) and her standing order (Set keep, Up, Down, Take out, Add line).
--   2. PRODUCTION. "Bring back (boosts output)": what to loot, as chips (examples under the name, urgency colour; the
--      hover says what it feeds). "Rare finds": the last five things the crew brought back. Then one row per chain:
--      stage cards joined by arrows (in stock, +made / -used a day, who works it, stations), the bottleneck stage
--      amber with its reason. Chains fold and unfold. With the chains off: what each trade makes from work points.
--   3. STOCK. One table: good, in stock, made, used and net a day, days left (a dash when it is not running out),
--      soonest to run out first, net green or red; a filter for raw / goods / loot.
-- LAYOUT: every text is placed from measured sizes (getTextManager():MeasureStringX / getFontHeight) and cut with
--   "..." to fit; numbers are right-aligned; row heights come from the font height. Lists scroll a whole card or row at
--   a time (the mouse wheel, or a click on the bar), so nothing is ever half drawn. The window can be resized
--   (800 x 600 at least) and lays itself out again. The text size button cycles Small / Medium / Large.
-- PORTRAITS: NPC Crew's own one shared 3D model (BanditsNPC.Portrait: Claim on a click, Show while drawn, Hide on
--   close or tab change) -- this window never builds a second one while NPC Crew has it. Without NPC Crew's portrait
--   module, one ISUI3DModel of our own, built once a session and moved between members. A member who is not loaded,
--   NPC Crew's "3D portrait" option off, or the model busy in another window: a round initials avatar and "away".
-- PERFORMANCE: nothing is read per frame. The window reads its data on open, on a tab switch, after an action, and at
--   most every few game minutes while it is open (never more than once a second); each panel turns that data into a
--   list of draw calls once, and a frame only replays the list. No table.sort, no per-tick hook.
-- DESIGN: the references studied for this window are internal only and are never named in this repo.
-- NOT VERIFIED in the engine: the 3D portrait on an NPC Crew character in this window (NPC Crew's own windows do it
--   the same way); the real font widths; the feel of the whole-card scrolling; the resize corner.

EmpireCrewEconomy = EmpireCrewEconomy or {}
local M = EmpireCrewEconomy
local UI = M.UI or {}
M.UI = UI

local TAG = "[EmpireCrewEconomy] "
local floor = math.floor

M.UICFG = M.UICFG or {}
local CFG = M.UICFG
for k, v in pairs({
    TEXT = "Small",        -- the window's text size: Small / Medium / Large (the Text size button)
    REFRESH_MIN = 3,       -- game minutes between data reads while open
    REFRESH_MS = 1000,     -- and never more than once a second (fast forward)
    FALLBACK_MS = 5000,    -- with no game clock: real milliseconds
    MIN_W = 800, MIN_H = 600, MAX_W = 1440, MAX_H = 900, SHARE_W = 0.8, SHARE_H = 0.82,
    ZOOM = 14, YOFFSET = -0.85,   -- head and shoulders (NPC Crew's own framing)
    LOW_DAYS = 3, WARN_DAYS = 7,
}) do
    if CFG[k] == nil then CFG[k] = v end
end

-- ---------- colours ----------
local C = {
    white = { 1, 1, 1 }, text = { 0.90, 0.90, 0.90 }, dim = { 0.62, 0.62, 0.64 }, faint = { 0.40, 0.40, 0.42 },
    ok = { 0.50, 0.88, 0.56 }, bad = { 0.96, 0.48, 0.42 }, warn = { 1.00, 0.76, 0.30 }, info = { 0.56, 0.76, 1.00 },
    gold = { 1.00, 0.84, 0.36 }, black = { 0.05, 0.05, 0.06 },
    card = { 0.11, 0.12, 0.13 }, cardSel = { 0.12, 0.24, 0.15 }, line = { 0.34, 0.35, 0.37 }, selLine = { 0.40, 0.80, 0.48 },
    tile = { 0.09, 0.10, 0.11 }, tab = { 0.14, 0.15, 0.16 }, tabOn = { 0.13, 0.40, 0.20 }, track = { 0.20, 0.21, 0.22 },
    thumb = { 0.50, 0.52, 0.55 }, chip = { 0.16, 0.27, 0.30 }, chipText = { 0.80, 0.93, 0.96 }, zebra = { 0.15, 0.16, 0.17 },
    amberFill = { 0.40, 0.27, 0.04 }, amberLine = { 1.00, 0.72, 0.20 }, redRow = { 0.30, 0.08, 0.07 },
    on = { 0.13, 0.42, 0.20 }, off = { 0.05, 0.05, 0.05 }, redBtn = { 0.40, 0.10, 0.10 },
    stripe = { loot = { 0.40, 0.62, 0.95 }, good = { 0.60, 0.62, 0.66 }, work = { 0.36, 0.78, 0.70 }, station = { 0.72, 0.56, 0.92 } },
}
C.kind = { working = C.ok, short = C.warn, idle = { 0.80, 0.78, 0.58 }, resting = C.info, unwell = C.bad, away = { 0.55, 0.55, 0.57 } }
UI.C = C

-- ---------- text: measured, cut to fit ----------
local T = {}
UI.T = T

function T.font(key)
    local f = nil
    pcall(function() f = UIFont[key] end)
    return f or UIFont.Small
end

function T.w(font, s)
    local w = 0
    pcall(function() w = getTextManager():MeasureStringX(font, tostring(s)) end)
    return tonumber(w) or 0
end

function T.h(font)
    local h = 14
    pcall(function() h = getTextManager():getFontHeight(font) end)
    return tonumber(h) or 14
end

-- s cut with "..." to fit maxW (whole UTF-8 characters); "" when not even "..." fits
function T.fit(font, s, maxW)
    s = tostring(s or "")
    if maxW <= 0 or s == "" then return "" end
    if T.w(font, s) <= maxW then return s end
    local ew = T.w(font, "...")
    if ew > maxW then return "" end
    local lo, hi = 0, #s
    while lo < hi do
        local mid = floor((lo + hi + 1) / 2)
        if T.w(font, s:sub(1, mid)) + ew <= maxW then lo = mid else hi = mid - 1 end
    end
    while lo > 0 and (s:byte(lo + 1) or 0) >= 128 and (s:byte(lo + 1) or 0) < 192 do lo = lo - 1 end
    local cut = s:sub(1, lo):gsub("[%s,;:%-]+$", "")
    return cut .. "..."
end

-- word wrap into at most maxLines lines of maxW (the last one cut with "...")
function T.wrap(font, s, maxW, maxLines)
    local lines, cur = {}, ""
    for word in tostring(s or ""):gmatch("%S+") do
        local try = (cur == "") and word or (cur .. " " .. word)
        if T.w(font, try) <= maxW or cur == "" then
            cur = try
        else
            lines[#lines + 1] = cur
            cur = word
        end
    end
    if cur ~= "" then lines[#lines + 1] = cur end
    maxLines = maxLines or #lines
    if #lines > maxLines then
        local keep = {}
        for i = 1, maxLines do keep[i] = lines[i] end
        keep[maxLines] = keep[maxLines] .. " " .. table.concat(lines, " ", maxLines + 1)
        lines = keep
    end
    for i = 1, #lines do lines[i] = T.fit(font, lines[i], maxW) end
    return lines
end

-- a number for a cell: 12.5, 99999, 120k
function T.num(v)
    v = tonumber(v)
    if not v then return "-" end
    local a = math.abs(v)
    if a >= 100000 then return string.format("%dk", floor(v / 1000 + 0.5)) end
    if a >= 1000 then return tostring(floor(v + 0.5)) end
    return M.fmt1(v)
end

function T.signed(v)
    v = tonumber(v) or 0
    local s = T.num(v)
    if v > 0.05 then return "+" .. s end
    if v > -0.05 then return "0" end
    return s
end

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end
UI.clamp = clamp

-- sizes from the fonts: the body text, the heading one size up, the big name
local NEXT = { Small = "Medium", Medium = "Large", Large = "Large" }
function UI.metrics(key)
    local m = {}
    m.key = (key == "Medium" or key == "Large") and key or "Small"
    m.F, m.H, m.L = T.font(m.key), T.font(NEXT[m.key]), T.font("Large")
    m.fh, m.hh, m.lh = T.h(m.F), T.h(m.H), T.h(m.L)
    m.pad = math.max(6, floor(m.fh * 0.5))
    m.gap = math.max(4, floor(m.fh * 0.3))
    m.bp = math.max(3, floor(m.fh * 0.25))
    m.btnH = m.fh + 2 * m.bp + 2
    m.sb = math.max(6, floor(m.fh * 0.45))
    return m
end

-- ---------- shapes (rect strips: no stencil, no texture) ----------
local D = {}
UI.D = D
local SHAPES = {}

local function rowsOf(kind, d)
    d = math.max(2, floor(d))
    local key = kind .. d
    if SHAPES[key] then return SHAPES[key] end
    local rows = {}
    local step = math.max(1, floor(d / 14))
    local r = d / 2
    local y = 0
    while y < d do
        local h = math.min(step, d - y)
        local cy = math.abs(y + h / 2 - r)
        local half = (kind == "c") and math.sqrt(math.max(0, r * r - cy * cy)) or math.max(0, r - cy)
        local x0 = floor(r - half + 0.5)
        if d - 2 * x0 > 0 then rows[#rows + 1] = { x0, y, d - 2 * x0, h } end
        y = y + h
    end
    SHAPES[key] = rows
    return rows
end

function D.circle(p, x, y, d, col, a)
    for _, r in ipairs(rowsOf("c", d)) do p:fill(x + r[1], y + r[2], r[3], r[4], col, a) end
end

function D.diamond(p, x, y, d, col, a)
    for _, r in ipairs(rowsOf("d", d)) do p:fill(x + r[1], y + r[2], r[3], r[4], col, a) end
end

-- an arrow pointing right, centred in (x, y, w, h)
function D.arrow(p, x, y, w, h, col)
    local head = math.max(3, math.min(floor(h / 2), floor(w / 2)))
    local cy = y + floor(h / 2)
    p:fill(x + 2, cy - 1, math.max(1, w - head - 2), 2, col, 0.9)
    for i = 0, head - 1 do
        local hh = 2 * (head - i)
        p:fill(x + w - head + i, cy - floor(hh / 2), 1, hh, col, 0.9)
    end
end

function D.bar(p, x, y, w, h, frac, col)
    if w <= 2 or h <= 2 then return end
    frac = clamp(tonumber(frac) or 0, 0, 1)
    p:fill(x, y, w, h, C.black, 0.8)
    if frac > 0 then p:fill(x + 1, y + 1, floor((w - 2) * frac + 0.5), h - 2, col, 0.9) end
    p:line(x, y, w, h, C.line, 0.8)
end

local AV_COLS = { { 0.34, 0.50, 0.74 }, { 0.60, 0.40, 0.68 }, { 0.28, 0.58, 0.50 }, { 0.74, 0.48, 0.28 },
    { 0.68, 0.34, 0.40 }, { 0.44, 0.58, 0.28 }, { 0.32, 0.54, 0.62 }, { 0.64, 0.56, 0.30 } }
local AVATARS = {}

-- initials and a colour from the name (cached)
function UI.avatarOf(name)
    name = tostring(name or "?")
    local a = AVATARS[name]
    if a then return a end
    local h = 7
    for i = 1, #name do h = (h * 31 + string.byte(name, i)) % 1000003 end
    local words = {}
    for w in name:gmatch("%S+") do words[#words + 1] = w end
    local function first(w)
        local n = 1
        while (w:byte(n + 1) or 0) >= 128 and (w:byte(n + 1) or 0) < 192 do n = n + 1 end
        return string.upper(w:sub(1, n))
    end
    local ini = words[1] and first(words[1]) or ""
    if #words > 1 then ini = ini .. first(words[#words]) end
    a = { ini = (ini ~= "") and ini or "?", col = AV_COLS[(h % #AV_COLS) + 1] }
    AVATARS[name] = a
    return a
end

function D.avatar(p, x, y, d, name, font, dimmed)
    local av = UI.avatarOf(name)
    D.circle(p, x, y, d, av.col, dimmed and 0.45 or 0.95)
    local tw, th = T.w(font, av.ini), T.h(font)
    if tw <= d - 4 and th <= d then
        p:text(av.ini, x + floor((d - tw) / 2), y + floor((d - th) / 2), dimmed and C.dim or C.white, font)
    end
end

-- a chip: a filled box with text cut to fit
function D.chip(p, x, y, w, m, s, fillCol, textCol)
    p:fill(x, y - 1, w, m.fh + 2, fillCol or C.chip, 0.95)
    p:text(T.fit(m.F, s, w - 2 * m.bp), x + m.bp, y, textCol or C.chipText, m.F)
end

-- a scroll bar for whole-item scrolling: first shown, how many fit, how many there are
function D.scrollbar(p, x, y, w, h, first, fit, total)
    if total <= fit or h <= 4 then return end
    p:fill(x, y, w, h, C.track, 0.7)
    local th = math.max(math.min(h, w * 3), floor(h * fit / total))
    local ty = y + floor((h - th) * (first - 1) / math.max(1, total - fit))
    p:fill(x + 1, ty, w - 2, th, C.thumb, 0.9)
    p:hit(x, y, w, h, "scroll", { y = y, h = h, ty = ty, th = th })
end

-- the first item that a page down from `first` would show, kept so the last item still fits
function UI.pageFirst(first, fit, total, dir)
    return clamp(first + dir * math.max(1, fit - 1), 1, math.max(1, total - fit + 1))
end

-- ---------- portraits ----------
function UI.portraitPt()
    local B = BanditsNPC
    local Pt = type(B) == "table" and B.Portrait or nil
    if type(Pt) == "table" and type(Pt.Show) == "function" then return Pt end
    return nil
end

function UI.portraitClaim(owner, why)
    local Pt = UI.portraitPt()
    if Pt and type(Pt.Claim) == "function" then pcall(Pt.Claim, "human", owner, why) end
end

function UI.ownModel()
    if UI.model == false then return nil end
    if UI.model then return UI.model end
    if not ISUI3DModel then UI.model = false; return nil end
    local ok = pcall(function()
        local md = ISUI3DModel:new(0, 0, 100, 100)
        md:initialise()
        md:instantiate()
        md:setState("idle")
        pcall(function() md:setDirection(IsoDirections.S) end)
        if md.setIsometric then md:setIsometric(false) end
        md:setAnimateWhilePaused(true)
        UI.model = md
    end)
    if not ok then UI.model = false end
    return UI.model or nil
end

-- shows her 3D model at (x, y, w, h) of owner; false when there is none to show (then the initials are drawn)
function UI.portraitShow(owner, z, x, y, w, h)
    local Pt = UI.portraitPt()
    if Pt then
        local ok, res = pcall(Pt.Show, owner, z, x, y, w, h)
        return ok and res == true
    end
    local md = UI.ownModel()
    if not md then return false end
    local ok = pcall(function()
        if md.parent ~= owner then
            if md.parent and md.parent.removeChild then md.parent:removeChild(md) end
            md.parent = nil
            owner:addChild(md)
        end
        if md.x ~= x or md.y ~= y or md.width ~= w or md.height ~= h then
            md:setX(x); md:setY(y); md:setWidth(w); md:setHeight(h)
        end
        if not UI.modelShown then md:setVisible(true); UI.modelShown = true end
        if UI.modelChar ~= z then
            UI.modelChar = z
            md:setCharacter(z)
            md:setZoom(CFG.ZOOM)
            md:setYOffset(CFG.YOFFSET)
        end
    end)
    return ok
end

function UI.portraitHide(owner)
    local Pt = UI.portraitPt()
    if Pt then
        if type(Pt.Hide) == "function" then pcall(Pt.Hide, owner) end
        return
    end
    local md = UI.model
    if not md or md.parent ~= owner then return end
    pcall(function()
        owner:removeChild(md)
        md.parent = nil
        md:setVisible(false)
    end)
    UI.modelShown, UI.modelChar = false, nil
end

-- ---------- small data helpers for the screen ----------
local function wbCol(wb)
    wb = tonumber(wb) or 0
    if wb >= 0.8 then return C.ok end
    if wb >= 0.5 then return C.warn end
    return C.bad
end

local function daysCol(d)
    if not d then return C.ok end
    if d < CFG.LOW_DAYS then return C.bad end
    if d < CFG.WARN_DAYS then return C.warn end
    return C.text
end

-- "under a day", "1 day", "4.5 days"
function UI.daysText(v)
    v = tonumber(v) or 0
    if v < 1 then return "under a day" end
    if v < 1.05 then return "1 day" end
    return M.fmt1(v) .. " days"
end

local function urgCol(u)
    u = tonumber(u) or 0
    if u >= 0.66 then return C.bad end
    if u >= 0.33 then return C.warn end
    return C.ok
end
UI.urgCol = urgCol

-- the five tiles of the top strip, most important first
function UI.tiles(d)
    local t = d.totals or {}
    local tiles = {}
    local crew = tonumber(t.crew) or 0
    local atWork = (t.working or 0)
    tiles[1] = { label = "Crew at work", value = crew == 0 and "no crew yet" or (atWork .. " of " .. crew),
        col = ((t.unwell or 0) > 0 and C.bad) or ((t.short or 0) > 0 and C.warn) or C.ok,
        tip = string.format("%d working, %d short of something, %d idle, %d resting, %d unwell, %d away (not loaded).",
            t.working or 0, t.short or 0, t.idle or 0, t.resting or 0, t.unwell or 0, t.away or 0) }
    local f = (d.econ and d.econ.food) or {}
    local fv, fc = "not read yet", C.dim
    if f.daysLeft then fv, fc = UI.daysText(f.daysLeft), daysCol(f.daysLeft)
    elseif f.stock then fv, fc = f.stock .. " items", C.text end
    tiles[2] = { label = "Food in storage", value = fv, col = fc,
        tip = "Food items in base storage: " .. tostring(f.stock or "not read yet") .. ". The crew eat "
            .. M.fmt1(f.avg or f.today or 0) .. " meals a day." }
    local first = nil
    for _, r in ipairs(d.stock or {}) do if r.daysLeft then first = r; break end end
    tiles[3] = { label = first and ("Runs out in " .. UI.daysText(first.daysLeft)) or "Runs out first", value = first and first.label or "nothing",
        col = first and daysCol(first.daysLeft) or C.ok,
        tip = first and (first.label .. ": " .. T.num(first.stock) .. " in stock, " .. T.signed(first.net) .. " a day.")
            or "Nothing the crew make or use is running out." }
    local w1 = (d.wanted or {})[1]
    tiles[4] = { label = "Bring back", value = w1 and w1.label or "nothing urgent", col = w1 and urgCol(w1.urgency) or C.text,
        tip = w1 and (w1.label .. (w1.examples and (": " .. w1.examples) or "") .. (w1.feeds and (". Feeds " .. w1.feeds) or "")
            .. ". The crew still work without it; it makes them produce more.") or "Nothing the crew need from outside right now." }
    local wt = (d.econ and d.econ.water) or {}
    tiles[5] = { label = "Water a day", value = M.fmt1(wt.avg or wt.today or 0) .. " drinks", col = C.text,
        tip = "Drinks of water today: " .. tostring(wt.today or 0) .. "." }
    return tiles
end

-- her trade line: "Reloading at her bench (bench tier 2)", "Sorting"
function UI.tradeLine(r)
    local ok, t = pcall(M.rowText, r)
    return M.cap(ok and t[2] or tostring(r.job or ""))
end

-- ---------- the window ----------
local function set(el, x, y, w, h)
    el:setX(x); el:setY(y); el:setWidth(math.max(1, w)); el:setHeight(math.max(1, h))
end
UI.set = set

function UI.nowMs()
    local t = 0
    pcall(function() t = getTimestampMs() end)
    return tonumber(t) or 0
end

function UI.gameMin()
    local v = nil
    pcall(function() v = getGameTime():getWorldAgeHours() * 60 end)
    return tonumber(v)
end

-- time for a data read? (at most every REFRESH_MIN game minutes, never twice in REFRESH_MS)
function UI.due(win)
    local now = UI.nowMs()
    local dt = now - (win.lastMs or 0)
    if dt >= 0 and dt < CFG.REFRESH_MS then return false end
    local gm = UI.gameMin()
    if gm and win.lastGm then return gm - win.lastGm >= CFG.REFRESH_MIN or gm < win.lastGm end
    return dt < 0 or dt >= CFG.FALLBACK_MS
end

-- one call that must never break the window: its result, or `def` and one console line
local warned = {}
local function safe(what, def, fn, ...)
    local ok, a, b, c = pcall(fn, ...)
    if ok then return a, b, c end
    if not warned[what] then warned[what] = true; print(TAG .. what .. " failed: " .. tostring(a)) end
    return def
end
UI.safe = safe

function UI.buildPanel()
    local Pn = ISPanel:derive("EmpireCrewEconPanel")
    UI.Panel = Pn
    function Pn:new(x, y, w, h, win)
        local o = ISPanel.new(self, x, y, w, h)
        o.win, o.ops, o.hits = win, {}, {}
        o.background = false
        return o
    end
    function Pn:begin() self.ops, self.hits = {}, {} end
    function Pn:text(s, x, y, col, font, a)
        if s == nil or s == "" then return end
        self.ops[#self.ops + 1] = { 1, s, x, y, col[1], col[2], col[3], a or 1, font }
    end
    function Pn:fill(x, y, w, h, col, a)
        if w <= 0 or h <= 0 then return end
        self.ops[#self.ops + 1] = { 2, x, y, w, h, a or 1, col[1], col[2], col[3] }
    end
    function Pn:line(x, y, w, h, col, a)
        if w <= 0 or h <= 0 then return end
        self.ops[#self.ops + 1] = { 3, x, y, w, h, a or 1, col[1], col[2], col[3] }
    end
    function Pn:hit(x, y, w, h, kind, data, tip)
        self.hits[#self.hits + 1] = { x = x, y = y, w = w, h = h, kind = kind, data = data, tip = tip }
    end
    function Pn:replay(ops)
        for i = 1, #ops do
            local o = ops[i]
            if o[1] == 1 then self:drawText(o[2], o[3], o[4], o[5], o[6], o[7], o[8], o[9])
            elseif o[1] == 2 then self:drawRect(o[2], o[3], o[4], o[5], o[6], o[7], o[8], o[9])
            else self:drawRectBorder(o[2], o[3], o[4], o[5], o[6], o[7], o[8], o[9]) end
        end
    end
    function Pn:prerender() end
    function Pn:render()
        self:replay(self.ops)
        if self.renderExtra then self:renderExtra() end
        self:drawTip()
    end
    function Pn:hitAt(x, y)
        for i = #self.hits, 1, -1 do
            local h = self.hits[i]
            if x >= h.x and x < h.x + h.w and y >= h.y and y < h.y + h.h then return h end
        end
        return nil
    end
    function Pn:onMouseDown(x, y)
        local h = self:hitAt(x, y)
        if h and self.onHit then
            local ok, err = pcall(self.onHit, self, h, x, y)
            if not ok then print(TAG .. "click error: " .. tostring(err)) end
        end
        return true
    end
    function Pn:onMouseWheel(del)
        if self.onWheel then
            local my = 0
            pcall(function() my = self:getMouseY() end)
            local ok, err = pcall(self.onWheel, self, del > 0 and 1 or -1, my)
            if not ok then print(TAG .. "scroll error: " .. tostring(err)) end
        end
        return true
    end
    -- a scroll-bar click pages up or down
    function Pn:scrollClick(h, y, first, fit, total)
        local d = h.data
        if y < d.ty then return UI.pageFirst(first, fit, total, -1) end
        if y > d.ty + d.th then return UI.pageFirst(first, fit, total, 1) end
        return first
    end
    -- the hover box: the hit's tip, wrapped, kept inside the panel
    function Pn:drawTip()
        local over = false
        pcall(function() over = self:isMouseOver() end)
        if not over then return end
        local mx, my = 0, 0
        pcall(function() mx, my = self:getMouseX(), self:getMouseY() end)
        local h = self:hitAt(mx, my)
        local m = self.win and self.win.m
        if not (h and h.tip and m) then return end
        if self.tipFor ~= h then
            local maxW = math.max(40, math.min(self.width - 2 * m.bp - 2, math.max(T.w(m.F, string.rep("w", 40)), floor(self.width * 0.5))))
            local lines = T.wrap(m.F, h.tip, maxW, math.max(1, floor((self.height - 2 * m.bp) / m.fh)))
            local w = 0
            for _, l in ipairs(lines) do w = math.max(w, T.w(m.F, l)) end
            self.tipFor, self.tipLines, self.tipW = h, lines, w + 2 * m.bp
        end
        local lines, w = self.tipLines, self.tipW
        local hh = #lines * m.fh + 2 * m.bp
        local x = clamp(mx + 14, 0, math.max(0, self.width - w))
        local y = my + m.fh + 4
        if y + hh > self.height then y = my - hh - 4 end
        y = clamp(y, 0, math.max(0, self.height - hh))
        self:drawRect(x, y, w, hh, 0.96, 0.04, 0.04, 0.05)
        self:drawRectBorder(x, y, w, hh, 1, C.line[1], C.line[2], C.line[3])
        for i, l in ipairs(lines) do self:drawText(l, x + m.bp, y + m.bp + (i - 1) * m.fh, 0.92, 0.92, 0.92, 1, m.F) end
    end
    return Pn
end

-- ---------- the top strip ----------
function UI.buildHeader()
    local Hd = UI.Panel:derive("EmpireCrewEconHeader")
    UI.Header = Hd
    function Hd:build()
        self:begin()
        local win = self.win
        local m = win.m
        local tiles = UI.tiles(win.data or {})
        local minW = math.max(T.w(m.H, "Gunpowder: 9.9"), T.w(m.F, "Food in storage")) + 2 * m.pad
        local n = clamp(floor((self.width + m.gap) / (minW + m.gap)), 1, #tiles)
        local tw = floor((self.width - (n - 1) * m.gap) / n)
        for i = 1, n do
            local t = tiles[i]
            local x = (i - 1) * (tw + m.gap)
            local inner = tw - 2 * m.pad
            self:fill(x, 0, tw, self.height, C.tile, 0.9)
            self:line(x, 0, tw, self.height, C.line, 0.7)
            self:text(T.fit(m.F, t.label, inner), x + m.pad, m.pad, C.dim, m.F)
            self:text(T.fit(m.H, t.value, inner), x + m.pad, m.pad + m.fh + 2, t.col, m.H)
            self:hit(x, 0, tw, self.height, "tile", t, t.tip)
        end
    end
    return Hd
end

-- ---------- the tab strip ----------
UI.TABS = { { key = "crew", label = "Crew" }, { key = "production", label = "Production" }, { key = "stock", label = "Stock" } }
UI.TAB_HINT = {
    crew = "Click a card to see her. Assign changes her job; her standing order is what she keeps in stock.",
    production = "Loot comes in on the left, goods go out on the right. Amber holds a chain up; click a chain to fold it.",
    stock = "Everything the crew make or use, soonest to run out first. Net is made minus used, a day.",
}
UI.TAB_HINT_SHORT = { crew = "Click a card to see her.", production = "Amber holds a chain up.", stock = "Soonest to run out first." }

function UI.buildTabs()
    local Tb = UI.Panel:derive("EmpireCrewEconTabs")
    UI.Tabs = Tb
    function Tb:badge(key)
        local d = self.win.data or {}
        if key == "crew" then
            local n = #(d.rows or {})
            return n > 0 and { n = tostring(n), col = C.faint } or nil
        elseif key == "production" then
            local n = 0
            for _, c in ipairs(d.chains or {}) do if c.bottleneck then n = n + 1 end end
            return n > 0 and { n = tostring(n), col = C.amberFill } or nil
        end
        local n = 0
        for _, r in ipairs(d.stock or {}) do if r.daysLeft and r.daysLeft < CFG.LOW_DAYS then n = n + 1 end end
        return n > 0 and { n = tostring(n), col = C.redBtn } or nil
    end
    function Tb:build()
        self:begin()
        local win = self.win
        local m = win.m
        local x = 0
        local ty = floor((self.height - m.hh) / 2)
        for _, t in ipairs(UI.TABS) do
            local b = self:badge(t.key)
            local bw = b and (T.w(m.F, b.n) + 2 * m.bp) or 0
            local w = T.w(m.H, t.label) + 2 * m.pad + (b and (bw + m.gap) or 0)
            local on = win.tab == t.key
            self:fill(x, 0, w, self.height, on and C.tabOn or C.tab, 0.92)
            self:line(x, 0, w, self.height, on and C.selLine or C.line, 0.8)
            self:text(t.label, x + m.pad, ty, on and C.white or C.text, m.H)
            if b then
                local bx = x + m.pad + T.w(m.H, t.label) + m.gap
                local by = floor((self.height - m.fh) / 2)
                self:fill(bx, by - 1, bw, m.fh + 2, b.col, 0.95)
                self:text(b.n, bx + m.bp, by, C.white, m.F)
            end
            self:hit(x, 0, w, self.height, "tab", t.key)
            x = x + w + m.gap
        end
        -- the hint, whole or not at all (the short one when the long one does not fit)
        local hx = x + m.pad
        local hint = UI.TAB_HINT[win.tab] or ""
        if T.w(m.F, hint) > self.width - hx then hint = UI.TAB_HINT_SHORT[win.tab] or "" end
        if hint ~= "" and T.w(m.F, hint) <= self.width - hx then
            self:text(hint, hx, floor((self.height - m.fh) / 2), C.dim, m.F)
            if hint ~= UI.TAB_HINT[win.tab] then self:hit(hx, 0, self.width - hx, self.height, "hint", nil, UI.TAB_HINT[win.tab]) end
        end
    end
    function Tb:onHit(h)
        if h.kind == "tab" then self.win:showTab(h.data) end
    end
    return Tb
end

-- ---------- Crew tab: the roster ----------
function UI.buildRoster()
    local Rs = UI.Panel:derive("EmpireCrewEconRoster")
    UI.Roster = Rs
    function Rs:build()
        self:begin()
        local win = self.win
        local m = win.m
        local rows = (win.data and win.data.rows) or {}
        local W, H = self.width, self.height
        if #rows == 0 then
            local lines = T.wrap(m.F, "No crew yet. Recruit survivors with NPC Crew; they show here, and you give them"
                .. " their jobs on the right.", W - 2 * m.pad, math.max(1, floor((H - 2 * m.pad) / m.fh)))
            for i, l in ipairs(lines) do self:text(l, m.pad, m.pad + (i - 1) * m.fh, C.dim, m.F) end
            self.fit, self.first = 1, 1
            return
        end
        local cw = W - m.sb - m.gap
        local d = 2 * m.fh + m.gap
        local tx = m.pad + d + m.pad
        local tw = cw - tx - m.pad
        local two = tw >= T.w(m.F, "Wwwwwwwwww") + m.gap + T.w(m.F, "Wwwwww") + 2 * m.bp
        if not two then                                  -- narrow: name, job and status on three lines, a smaller avatar
            d = floor(m.fh * 1.5)
            tx = m.pad + d + m.pad
            tw = cw - tx - m.pad
        end
        local inner = two and (2 * m.fh + m.gap) or (3 * m.fh + 2 * m.gap)
        local ch = math.max(d, inner) + 2 * m.pad
        local step = ch + m.gap
        local fit = math.max(1, floor((H + m.gap) / step))
        self.fit, self.two, self.total = fit, two, #rows
        self.first = clamp(self.first or 1, 1, math.max(1, #rows - fit + 1))
        local y = 0
        for i = self.first, math.min(#rows, self.first + fit - 1) do
            if y + ch > H then break end
            self:card(rows[i], 0, y, cw, ch, d, tx, tw)
            y = y + step
        end
        D.scrollbar(self, W - m.sb, 0, m.sb, H, self.first, fit, #rows)
    end
    function Rs:card(r, x, y, w, h, d, tx, tw)
        local win = self.win
        local m = win.m
        local info = (win.info and win.info[r.uid]) or {}
        local sel = win.sel == r.uid
        self:fill(x, y, w, h, sel and C.cardSel or C.card, 0.92)
        self:line(x, y, w, h, sel and C.selLine or C.line, sel and 1 or 0.6)
        D.avatar(self, x + m.pad, y + floor((h - d) / 2), d, r.name, m.F, r.away)
        local ty = y + m.pad
        local chip = info.chip or ""
        if self.two then
            local chipW = math.min(T.w(m.F, chip) + 2 * m.bp, floor(tw * 0.5))
            local cx = x + tx + tw - chipW
            D.chip(self, cx, ty, chipW, m, chip)
            self:text(T.fit(m.F, r.name, cx - (x + tx) - m.gap), x + tx, ty, C.white, m.F)
        else
            self:text(T.fit(m.F, r.name, tw), x + tx, ty, C.white, m.F)
            ty = ty + m.fh + m.gap
            D.chip(self, x + tx, ty, math.min(T.w(m.F, chip) + 2 * m.bp, tw), m, chip)
        end
        ty = ty + m.fh + m.gap
        local kc = C.kind[info.kind or r.kind] or C.dim
        local dd = math.max(6, floor(m.fh * 0.55))
        D.circle(self, x + tx, ty + floor((m.fh - dd) / 2), dd, kc, 1)
        local status = info.text or M.cap(r.status)
        self:text(T.fit(m.F, status, tw - dd - m.gap), x + tx + dd + m.gap, ty, kc, m.F)
        self:hit(x, y, w, h, "member", r.uid, r.name .. " -- " .. chip .. ". " .. status .. ".")
    end
    function Rs:onHit(h, x, y)
        if h.kind == "member" then
            self.win:select(h.data)
        elseif h.kind == "scroll" then
            self.first = self:scrollClick(h, y, self.first or 1, self.fit or 1, self.total or 0)
            self:build()
        end
    end
    function Rs:onWheel(dir)
        self.first = clamp((self.first or 1) + dir, 1, math.max(1, (self.total or 0) - (self.fit or 1) + 1))
        self:build()
    end
    return Rs
end

-- ---------- Crew tab: the selected member ----------
function UI.buildDetail()
    local Dt = UI.Panel:derive("EmpireCrewEconDetail")
    UI.Detail = Dt

    local function button(dt, title, fn, tip)
        local win = dt.win
        local b = ISButton:new(0, 0, 10, 10, title, win, fn)
        b.font = win.m.F
        b:initialise(); b:instantiate()
        if tip then b.tooltip = tip end
        dt:addChild(b)
        return b
    end

    function Dt:createWidgets()
        local win = self.win
        local m = win.m
        win.jobBox = ISComboBox:new(0, 0, 10, 10, win, nil)
        win.jobBox.font = m.F
        win.jobBox:initialise()
        self:addChild(win.jobBox)
        win.assignBtn = button(self, "Assign", UI.Window.onAssign, "Same as Give the crew jobs, for her alone: a new trade goes"
            .. " through NPC Crew's profession change, then a free bench (or her parked one), her crate, a standing order and Auto.")
        win.keepEntry = ISTextEntryBox:new("", 0, 0, 10, 10)
        win.keepEntry.font = m.F
        win.keepEntry:initialise(); win.keepEntry:instantiate()
        pcall(function() win.keepEntry:setOnlyNumbers(true) end)
        win.keepEntry.tooltip = "Keep this many in base storage; she stops when the shelves hold it."
        self:addChild(win.keepEntry)
        win.keepBtn = button(self, "Set keep", UI.Window.onKeep, "Keep the number in the box in stock for the picked line.")
        win.upBtn = button(self, "Up", UI.Window.onUp, "She makes the first line below its target first (work lines take turns).")
        win.downBtn = button(self, "Down", UI.Window.onDown, "Moves the picked line down her standing order.")
        win.removeBtn = button(self, "Take out", UI.Window.onRemove, "Takes the picked line out of her standing order.")
        win.removeBtn.backgroundColor = { r = C.redBtn[1], g = C.redBtn[2], b = C.redBtn[3], a = 0.7 }
        win.addBox = ISComboBox:new(0, 0, 10, 10, win, nil)
        win.addBox.font = m.F
        win.addBox:initialise()
        self:addChild(win.addBox)
        win.addBtn = button(self, "Add line", UI.Window.onAdd, "Adds the picked line with its usual keep target (work lines first).")
        self.widgets = { win.jobBox, win.assignBtn, win.keepEntry, win.keepBtn, win.upBtn, win.downBtn, win.removeBtn,
                         win.addBox, win.addBtn }
    end

    -- how much of her profile shows: the fullest first, then fewer lines until her standing order has room
    -- (short window or big text). Status, skill and the order controls always show.
    local LEVELS = {
        { needs = true, words = true, trade = true, split = true, short = true, msg = true, rows = 3 },
        { needs = true, trade = true, split = true, short = true, msg = true, rows = 3 },
        { trade = true, split = true, short = true, msg = true, rows = 3 },
        { trade = true, rows = 2 },
        { rows = 2 },
    }
    UI.DETAIL_LEVELS = LEVELS

    -- where everything goes, from the panel size and the fonts (not from her data: the buttons never jump)
    function Dt:layout()
        local win = self.win
        local m = win.m
        local W, H = self.width, self.height
        local P, G = m.pad, m.gap
        local rowH = m.fh + 2 * m.bp
        local line = m.fh + G
        local L
        for i, lv in ipairs(LEVELS) do
            L = { level = i, needs = lv.needs, words = lv.words, trade = lv.trade, split = lv.split, short = lv.short,
                  msgLine = lv.msg }
            local n = 2 + (lv.trade and 1 or 0) + (lv.split and 1 or 0) + (lv.needs and 1 or 0) + (lv.words and 1 or 0)
            L.lines = m.lh + G + n * line                                     -- name, then the lines beside the portrait
            L.info = lv.short and 3 or 2                                      -- made today, (short of,) rare finds
            L.mid = L.info * line + m.btnH + G + line                         -- info lines, job row, order title
            L.bottom = line + m.btnH + G + m.btnH + (lv.msg and (G + m.fh) or 0)   -- picked line, keep, add (, message)
            L.listH = H - 2 * P - L.lines - L.mid - L.bottom - G
            if L.listH >= lv.rows * rowH then break end
        end
        L.S = clamp(math.min(L.lines - G, floor(W * 0.3)), m.lh * 2, 240)
        L.top = math.max(L.S, L.lines - G)
        L.rowH = rowH
        L.infoY = P + L.top + G
        L.jobY = L.infoY + L.info * line
        L.titleY = L.jobY + m.btnH + G
        L.listY = L.titleY + line
        L.selY = H - P - L.bottom
        L.listH = math.max(0, L.selY - G - L.listY)
        L.fit = math.max(0, floor(L.listH / rowH))
        L.keepY = L.selY + line
        L.addY = L.keepY + m.btnH + G
        L.msgY = L.msgLine and (L.addY + m.btnH + G) or L.selY
        -- the label column of the info lines and the job / add rows
        L.lab = math.max(T.w(m.F, "Made today"), T.w(m.F, "Short of"), T.w(m.F, "Rare finds"), T.w(m.F, "Job"),
                         T.w(m.F, "Add")) + 2 * P
        -- buttons sized from their titles
        local function bw(b) return T.w(m.F, b.title) + 2 * m.pad end
        local x = P
        local cw = W - 2 * P
        local entryW = T.w(m.F, "99999") + 2 * m.pad
        win.keepBtn:setTitle("Set keep"); win.removeBtn:setTitle("Take out")
        local need = entryW + bw(win.keepBtn) + bw(win.upBtn) + bw(win.downBtn) + bw(win.removeBtn) + 4 * G
        if need > cw then
            win.keepBtn:setTitle("Keep"); win.removeBtn:setTitle("Out")
        end
        set(win.keepEntry, x, L.keepY, entryW, m.btnH); x = x + entryW + G
        for _, b in ipairs({ win.keepBtn, win.upBtn, win.downBtn, win.removeBtn }) do
            local w = bw(b)
            set(b, x, L.keepY, w, m.btnH)
            x = x + w + G
        end
        local aw = math.max(bw(win.assignBtn), bw(win.addBtn))
        L.rowLab = math.max(T.w(m.F, "Job"), T.w(m.F, "Add")) + 2 * P
        local comboX = P + L.rowLab
        local comboW = W - P - aw - G - comboX
        set(win.jobBox, comboX, L.jobY, comboW, m.btnH)
        set(win.assignBtn, W - P - aw, L.jobY, aw, m.btnH)
        set(win.addBox, comboX, L.addY, comboW, m.btnH)
        set(win.addBtn, W - P - aw, L.addY, aw, m.btnH)
        self.lay = L
    end

    -- a labelled info line: dim label, value cut to fit (and its tip when cut)
    function Dt:infoLine(y, label, value, col, tip, mark)
        local win = self.win
        local m = win.m
        local L = self.lay
        local P = m.pad
        self:text(label, P, y, C.dim, m.F)
        local x = P + L.lab
        if mark then
            local dd = math.max(6, floor(m.fh * 0.6))
            D.diamond(self, x, y + floor((m.fh - dd) / 2), dd, C.gold, 1)
            x = x + dd + m.gap
        end
        local avail = self.width - P - x
        local s = T.fit(m.F, value, avail)
        self:text(s, x, y, col, m.F)
        if s ~= value or tip then self:hit(P, y, self.width - 2 * P, m.fh, "info", nil, tip or value) end
    end

    function Dt:build()
        self:begin()
        self.avatarOps, self.port = {}, nil
        local win = self.win
        local m = win.m
        local L = self.lay
        if not L then return end
        local P, G = m.pad, m.gap
        local W = self.width
        local r = win.selRow
        for _, wd in ipairs(self.widgets or {}) do wd:setVisible(r ~= nil) end
        if not r then
            local lines = T.wrap(m.F, (#((win.data or {}).rows or {}) == 0) and "When you have a crew, the one you pick shows"
                .. " here: her picture, skill, wellbeing, what she makes and her job." or "Pick someone on the left.",
                W - 2 * P, 4)
            for i, l in ipairs(lines) do self:text(l, P, P + (i - 1) * m.fh, C.dim, m.F) end
            return
        end
        local info = (win.info and win.info[r.uid]) or {}
        -- the portrait frame; the initials avatar is drawn only when the 3D picture is not
        local S = L.S
        self.port = { x = P, y = P, s = S }
        self:line(P - 1, P - 1, S + 2, S + 2, C.line, 0.9)
        local keep = self.ops
        self.ops = {}
        self:fill(P, P, S, S, C.black, 0.6)
        local ad = floor(S * 0.62)
        D.avatar(self, P + floor((S - ad) / 2), P + floor((S - ad) / 2) - floor(m.fh / 2), ad, r.name, m.L, r.away)
        if r.away and T.w(m.F, "away") <= S - 4 then
            self:text("away", P + floor((S - T.w(m.F, "away")) / 2), P + S - m.fh - 2, C.dim, m.F)
        end
        self.avatarOps, self.ops = self.ops, keep
        -- the column beside it
        local x0 = P + S + P
        local cw = W - x0 - P
        local y = P
        local trade = UI.tradeLine(r)
        local nameS = T.fit(m.L, r.name, cw)
        self:text(nameS, x0, y, C.white, m.L)
        if nameS ~= r.name or not L.trade then self:hit(x0, y, cw, m.lh, "name", nil, r.name .. ": " .. trade .. ".") end
        y = y + m.lh + G
        if L.trade then
            local ts = T.fit(m.F, trade, cw)
            self:text(ts, x0, y, C.text, m.F)
            if ts ~= trade then self:hit(x0, y, cw, m.fh, "trade", nil, trade) end
            y = y + m.fh + G
        end
        local kc = C.kind[info.kind or r.kind] or C.dim
        local dd = math.max(6, floor(m.fh * 0.55))
        D.circle(self, x0, y + floor((m.fh - dd) / 2), dd, kc, 1)
        local st = info.text or M.cap(r.status)
        local stS = T.fit(m.F, st, cw - dd - G)
        self:text(stS, x0 + dd + G, y, kc, m.F)
        if stS ~= st then self:hit(x0, y, cw, m.fh, "status", nil, st) end
        y = y + m.fh + G
        -- skill and wellbeing: a bar each (or side by side when the window is short)
        local lv = tonumber(r.skill)
        local skillTip = lv and ("Her trade skill grows one level after level x 2 days of work. "
            .. ((lv < 10) and ((r.skillDays or 0) .. " of " .. (r.skillNeed or 0) .. " days to level " .. (lv + 1)) or "Top level")
            .. ". Work points: " .. M.fmt1(r.points or 0) .. " today, " .. M.fmt1(r.left or 0) .. " left.") or nil
        local skillFrac = lv and ((lv >= 10) and 1 or ((r.skillDays or 0) / math.max(1, r.skillNeed or 1))) or 0
        local wbPct = r.wellbeing and floor(r.wellbeing * 100 + 0.5) or nil
        local wbTip = r.wellbeing and ("Why: " .. ((r.why ~= nil and r.why ~= "") and r.why or "-")
            .. ". Higher wellbeing, more work points.") or nil
        local function barAt(bx, bwid, label, labW, frac, col, right, tip)
            local ls = T.fit(m.F, label, math.min(labW, bwid) - G)
            self:text(ls, bx, y, C.text, m.F)
            local rw = right and T.w(m.F, right) or 0
            local barW = bwid - labW - (rw > 0 and (rw + G) or 0)
            if barW < 30 then rw, barW = 0, bwid - labW end
            if barW >= 12 then D.bar(self, bx + labW, y + 2, barW, m.fh - 3, frac, col) end
            if rw > 0 then self:text(right, bx + bwid - rw, y, C.dim, m.F) end
            if tip then self:hit(bx, y, bwid, m.fh, "bar", nil, tip) end
        end
        local skillLab = lv and ("Skill " .. lv) or "Skill -"
        local wbLab = wbPct and ("Wellbeing " .. wbPct .. "%") or "Wellbeing -"
        if L.split then
            local labW = math.max(T.w(m.F, "Skill 10"), T.w(m.F, "Wellbeing 120%")) + G
            local right = lv and ((lv < 10) and ((r.skillDays or 0) .. " of " .. (r.skillNeed or 0) .. " days to level " .. (lv + 1))
                or "top level") or "not counted for this job"
            barAt(x0, cw, skillLab, labW, skillFrac, C.info, right, skillTip)
            y = y + m.fh + G
            barAt(x0, cw, wbLab, labW, r.wellbeing or 0, r.wellbeing and wbCol(r.wellbeing) or C.dim, nil, wbTip)
            y = y + m.fh + G
        else
            -- one line: "Skill 6", then "Wellbeing 92%" and its bar
            local sw = T.w(m.F, "Skill 10") + 2 * G
            self:text(T.fit(m.F, skillLab, sw - 2 * G), x0, y, C.text, m.F)
            if skillTip then self:hit(x0, y, sw, m.fh, "bar", nil, skillTip) end
            barAt(x0 + sw, cw - sw, wbLab, T.w(m.F, "Wellbeing 120%") + G, r.wellbeing or 0,
                r.wellbeing and wbCol(r.wellbeing) or C.dim, nil, wbTip)
            y = y + m.fh + G
        end
        -- the five needs as small gauges (as many as fit)
        if L.needs and type(r.needs) == "table" then
            local gx = x0
            local gw = math.max(24, 2 * m.fh)
            for _, nd in ipairs({ { "Fed", "hunger" }, { "Water", "thirst" }, { "Rest", "fatigue" }, { "Fun", "boredom" }, { "Clean", "hygiene" } }) do
                local v = 1 - clamp(tonumber(r.needs[nd[2]]) or 0, 0, 100) / 100
                local w = T.w(m.F, nd[1]) + 4 + gw
                if gx + w > x0 + cw then break end
                self:text(nd[1], gx, y, C.dim, m.F)
                D.bar(self, gx + T.w(m.F, nd[1]) + 4, y + 2, gw, m.fh - 3, v, wbCol(v))
                self:hit(gx, y, w, m.fh, "need", nil, nd[1] .. ": " .. floor(v * 100 + 0.5) .. "%.")
                gx = gx + w + G + 2
            end
            y = y + m.fh + G
        end
        if L.words then
            local why = (r.why ~= nil and r.why ~= "") and r.why or "-"
            local s = T.fit(m.F, why, cw)
            self:text(s, x0, y, C.dim, m.F)
            if s ~= why then self:hit(x0, y, cw, m.fh, "why", nil, why) end
        end
        -- made today, short of, rare finds
        y = L.infoY
        local made = (#(r.today or {}) > 0) and M.madeText(r.today) or "nothing yet today"
        self:infoLine(y, "Made today", made, #(r.today or {}) > 0 and C.text or C.dim,
            "This week: " .. ((#(r.week or {}) > 0) and M.madeText(r.week, 8) or "nothing") .. ".")
        y = y + m.fh + G
        if L.short then
            local short = {}
            for _, s in ipairs(info.short or {}) do short[#short + 1] = s.why .. " (" .. s.stage .. ")" end
            self:infoLine(y, "Short of", (#short > 0) and table.concat(short, "; ") or "nothing", (#short > 0) and C.warn or C.dim)
            y = y + m.fh + G
        end
        local finds = {}
        for _, f in ipairs(info.finds or {}) do finds[#finds + 1] = f.label .. ", " .. M.whenText(f.day, (win.data or {}).today) end
        self:infoLine(y, "Rare finds", (#finds > 0) and table.concat(finds, "; ") or "none yet", (#finds > 0) and C.gold or C.dim,
            (#finds > 0) and ("Rare finds on her runs: " .. table.concat(finds, "; ") .. ".") or nil, #finds > 0)
        -- the row labels
        self:text("Job", P, L.jobY + floor((m.btnH - m.fh) / 2), C.dim, m.F)
        self:text("Add", P, L.addY + floor((m.btnH - m.fh) / 2), C.dim, m.F)
        -- her standing order
        local title = "Standing order" .. (r.st and (" (" .. (r.trade or "") .. ")") or "") .. (win.planWhy and (": " .. win.planWhy) or "")
        local tS = T.fit(m.F, title, W - 2 * P)
        self:text(tS, P, L.titleY, C.white, m.F)
        if tS ~= title then self:hit(P, L.titleY, W - 2 * P, m.fh, "title", nil, title) end
        local hint = "what she keeps in stock"
        local hx = P + T.w(m.F, tS) + 2 * G
        if hx + T.w(m.F, hint) <= W - P then self:text(hint, hx, L.titleY, C.dim, m.F) end
        self:orderList()
        -- the picked line
        local pl = win.planRows and win.planSel and win.planRows[win.planSel] or nil
        local sel = pl and UI.lineDetail(pl) or ""
        if not pl and #(win.planRows or {}) > 0 then
            sel = "Pick a line above, then Set keep, Up, Down or Take out."
            if T.w(m.F, sel) > W - 2 * P then sel = "Pick a line to change it." end
        end
        if not (win.msg and not L.msgLine) then
            local ss = T.fit(m.F, sel, W - 2 * P)
            self:text(ss, P, L.selY, pl and C.text or C.dim, m.F)
            if ss ~= sel then self:hit(P, L.selY, W - 2 * P, m.fh, "picked", nil, sel) end
        end
        -- the last action's answer (on its own line, or over the picked line when the window is short)
        if win.msg then
            local s = T.fit(m.F, win.msg, W - 2 * P)
            self:text(s, P, L.msgY, win.msgOk and C.ok or C.bad, m.F)
            if s ~= win.msg then self:hit(P, L.msgY, W - 2 * P, m.fh, "msg", nil, win.msg) end
        end
    end

    function Dt:orderList()
        local win = self.win
        local m = win.m
        local L = self.lay
        local P = m.pad
        local rows = win.planRows or {}
        local W = self.width
        local lw = W - 2 * P - m.sb - m.gap
        if #rows == 0 then
            self:text(T.fit(m.F, "No lines yet. Pick one in the Add box below.", lw), P, L.listY, C.dim, m.F)
            return
        end
        self.orderFit = math.max(1, L.fit)
        self.orderFirst = clamp(self.orderFirst or 1, 1, math.max(1, #rows - self.orderFit + 1))
        local y = L.listY
        for i = self.orderFirst, math.min(#rows, self.orderFirst + self.orderFit - 1) do
            if y + L.rowH > L.listY + L.listH then break end
            local l = rows[i]
            local sel = win.planSel == i
            self:fill(P, y, lw, L.rowH, sel and C.cardSel or ((i % 2 == 0) and C.zebra or C.card), 0.9)
            if sel then self:line(P, y, lw, L.rowH, C.selLine, 1) end
            local right = "keep " .. T.num(l.target) .. (l.have and ("   have " .. T.num(l.have)) or "")
            local rw = T.w(m.F, right)
            if lw - 2 * m.bp - rw - m.gap < T.w(m.F, "1. 5.56x45mm (Marz)") then
                right = "keep " .. T.num(l.target); rw = T.w(m.F, right)
            end
            local ty = y + m.bp
            self:text(right, P + lw - m.bp - rw, ty, C.dim, m.F)
            local bad = l.missing or l.tierOk == false
            local name = i .. ". " .. l.name
            local ns = T.fit(m.F, name, lw - 2 * m.bp - rw - m.gap)
            self:text(ns, P + m.bp, ty, bad and C.bad or C.white, m.F)
            self:hit(P, y, lw, L.rowH, "line", i, UI.lineDetail(l))
            y = y + L.rowH
        end
        -- the free slots: faint rows (room for more lines), the first one saying how to add one
        local k = 0
        while y + L.rowH <= L.listY + L.listH do
            self:fill(P, y, lw, L.rowH, C.card, 0.35)
            self:line(P, y, lw, L.rowH, C.line, 0.15)
            if k == 0 then
                local s = "Free slot: add a line with the Add box below."
                if T.w(m.F, s) <= lw - 2 * m.bp then self:text(s, P + m.bp, y + m.bp, C.faint, m.F) end
            end
            k = k + 1
            y = y + L.rowH
        end
        D.scrollbar(self, W - P - m.sb, L.listY, m.sb, L.fit * L.rowH, self.orderFirst, self.orderFit, #rows)
    end

    function Dt:renderExtra()
        local p = self.port
        if not p then return end
        local win = self.win
        local shown = false
        if win.selZ and not win.closed then shown = UI.portraitShow(self, win.selZ, p.x, p.y, p.s, p.s) end
        if not shown then self:replay(self.avatarOps or {}) end
    end

    function Dt:onHit(h, x, y)
        local win = self.win
        if h.kind == "line" then
            win.planSel = h.data
            local l = win.planRows and win.planRows[h.data]
            if l then pcall(function() win.keepEntry:setText(tostring(l.target or "")) end) end
            self:build()
        elseif h.kind == "scroll" then
            self.orderFirst = self:scrollClick(h, y, self.orderFirst or 1, self.orderFit or 1, #(win.planRows or {}))
            self:build()
        end
    end

    function Dt:onWheel(dir, my)
        local L = self.lay
        if not (L and my >= L.listY and my < L.listY + L.listH) then return end
        local n = #(self.win.planRows or {})
        self.orderFirst = clamp((self.orderFirst or 1) + dir, 1, math.max(1, n - (self.orderFit or 1) + 1))
        self:build()
    end
    return Dt
end

-- what a line of her standing order is, in one sentence
function UI.lineDetail(l)
    if l.missing then return l.name .. ": not a recipe in this game any more." end
    local s = l.name .. ": "
    if l.work then
        s = s .. "work line, " .. M.fmt1(l.cost or 0) .. " work points a batch"
        if l.uses and l.uses ~= "" then s = s .. ", uses " .. l.uses else s = s .. ", no materials" end
    else
        s = s .. ((l.uses and l.uses ~= "") and ("uses " .. l.uses) or "materials from her crate")
    end
    s = s .. "; keep " .. T.num(l.target) .. (l.have and (", have " .. T.num(l.have)) or "")
    if l.tierOk == false then s = s .. ". Needs bench tier " .. tostring(l.minTier) end
    return s .. "."
end

-- ---------- Production tab ----------
function UI.buildProd()
    local Pd = UI.Panel:derive("EmpireCrewEconProd")
    UI.Prod = Pd

    function Pd:build()
        self:begin()
        local win = self.win
        local m = win.m
        local d = win.data or {}
        local W, H = self.width, self.height
        local G = m.gap
        local fw = clamp(floor(W * 0.34), T.w(m.F, string.rep("w", 28)), floor(W * 0.5))
        local wide = (W - fw - G) >= T.w(m.F, string.rep("w", 30))
        local bw = wide and (W - fw - 2 * G) or W
        local maxRows = (H >= 24 * m.fh) and 2 or 1
        local bh = self:bringBack(0, 0, bw, maxRows, d)
        local fh
        if wide then
            -- the finds box no taller than the Bring back strip (at least two finds)
            local fl = clamp(floor((bh - m.hh - G) / (m.fh + 2)), 2, 5)
            fh = self:findsBox(bw + 2 * G, 0, fw - G, fl, d)
        else
            fh = self:findsBox(0, bh + G, W, 2, d)
            bh = bh + G + fh
            fh = 0
        end
        local top = math.max(bh, fh) + G
        self:fill(0, top, W, 1, C.line, 0.8)
        self:chains(top + G, H - top - G, d)
    end

    -- "Bring back": chips of what to loot, at most maxRows rows (the rest in a "+N more" chip)
    function Pd:bringBack(x, y, w, maxRows, d)
        local win = self.win
        local m = win.m
        local G = m.gap
        local title = "Bring back (boosts output)"
        self:text(T.fit(m.H, title, w), x, y, C.white, m.H)
        local sub = "The crew still work without it."
        local tx = x + T.w(m.H, title) + 2 * G
        if tx + T.w(m.F, sub) <= x + w then self:text(sub, tx, y + floor((m.hh - m.fh) / 2), C.dim, m.F) end
        local cy = y + m.hh + G
        local list = d.wanted or {}
        if #list == 0 then
            local s = (d.mode == "on") and "Nothing needed from outside right now." or "Shows what to loot once the production chains are on."
            self:text(T.fit(m.F, s, w), x, cy, C.dim, m.F)
            return m.hh + G + m.fh
        end
        local ch = 2 * m.fh + 2 + 2 * m.bp
        local stripe = math.max(3, floor(m.bp))
        local maxW = math.max(T.w(m.F, "Wwwwwwww"), floor(w * 0.5))
        local chips = {}
        for i, it in ipairs(list) do
            local cwid = math.max(T.w(m.F, it.label), it.examples and T.w(m.F, it.examples) or 0) + 2 * m.bp + stripe
            chips[i] = { it = it, w = math.min(maxW, cwid) }
        end
        local more = function(n) return "+" .. n .. " more" end
        local placed, row, cx = {}, 1, x
        for i, c in ipairs(chips) do
            if cx > x and cx + c.w > x + w then row = row + 1; cx = x end
            if row > maxRows then break end
            placed[#placed + 1] = { c = c, x = cx, row = row }
            cx = cx + c.w + G
        end
        -- not all fit: make room for the "+N more" chip on the last row
        local rest = #chips - #placed
        if rest > 0 then
            local mw = T.w(m.F, more(rest + 1)) + 2 * m.bp
            while #placed > 0 do
                local last = placed[#placed]
                local endX = last.x + last.c.w + G
                if last.row == maxRows and endX + mw <= x + w then break end
                if last.row < maxRows and x + mw <= x + w then break end
                placed[#placed] = nil
            end
            rest = #chips - #placed
        end
        local rows = 0
        for _, p in ipairs(placed) do
            local it = p.c.it
            local py = cy + (p.row - 1) * (ch + G)
            local uc = urgCol(it.urgency)
            self:fill(p.x, py, p.c.w, ch, C.card, 0.95)
            self:line(p.x, py, p.c.w, ch, uc, 0.85)
            self:fill(p.x, py, stripe, ch, uc, 0.95)
            local inner = p.c.w - stripe - 2 * m.bp
            self:text(T.fit(m.F, it.label, inner), p.x + stripe + m.bp, py + m.bp, C.white, m.F)
            if it.examples then self:text(T.fit(m.F, it.examples, inner), p.x + stripe + m.bp, py + m.bp + m.fh + 2, C.dim, m.F) end
            self:hit(p.x, py, p.c.w, ch, "want", it, it.label .. (it.examples and (": " .. it.examples) or "")
                .. (it.feeds and (". Feeds " .. it.feeds) or "") .. ".")
            rows = math.max(rows, p.row)
        end
        if rest > 0 then
            local last = placed[#placed]
            local mrow = last and last.row or 1
            local mx = last and (last.x + last.c.w + G) or x
            if last and last.row < maxRows then mrow, mx = last.row + 1, x end
            local s = more(rest)
            local mw = T.w(m.F, s) + 2 * m.bp
            local py = cy + (mrow - 1) * (ch + G)
            self:fill(mx, py, mw, ch, C.card, 0.95)
            self:line(mx, py, mw, ch, C.line, 0.85)
            self:text(s, mx + m.bp, py + m.bp, C.text, m.F)
            local names = {}
            for i = #placed + 1, #chips do names[#names + 1] = chips[i].it.label end
            self:hit(mx, py, mw, ch, "more", nil, "Also: " .. table.concat(names, ", ") .. ".")
            rows = math.max(rows, mrow)
        end
        return m.hh + G + rows * ch + (rows - 1) * G
    end

    -- "Rare finds": the last few things the crew brought back from their runs
    function Pd:findsBox(x, y, w, maxLines, d)
        local win = self.win
        local m = win.m
        local G = m.gap
        local dd = math.max(6, floor(m.fh * 0.6))
        local list = d.finds or {}
        D.diamond(self, x, y + floor((m.hh - dd) / 2), dd, C.gold, 1)
        local title = "Rare finds"
        if #list > maxLines then
            local all = {}
            for _, f in ipairs(list) do all[#all + 1] = f.worker .. ": " .. f.label .. " (" .. M.whenText(f.day, d.today) .. ")" end
            title = "Rare finds, last " .. maxLines .. " of " .. #list
            if T.w(m.H, title) > w - dd - G then title = "Rare finds" end
            self:hit(x, y, w, m.hh, "finds", nil, "Rare finds: " .. table.concat(all, "; ") .. ".")
        end
        self:text(T.fit(m.H, title, w - dd - G), x + dd + G, y, C.gold, m.H)
        local ly = y + m.hh + G
        if #list == 0 then
            local lines = T.wrap(m.F, "None yet. Scavengers sometimes bring back something rare.", w, maxLines)
            for i, l in ipairs(lines) do self:text(l, x, ly + (i - 1) * m.fh, C.dim, m.F) end
            return m.hh + G + #lines * m.fh
        end
        local n = math.min(#list, maxLines)
        for i = 1, n do
            local f = list[i]
            local when = M.whenText(f.day, d.today)
            local ww = T.w(m.F, when)
            D.diamond(self, x, ly + floor((m.fh - dd) / 2), dd, C.gold, 0.8)
            local tx = x + dd + G
            local s = f.worker .. ": " .. f.label
            local avail = w - (tx - x) - ww - G
            if avail < T.w(m.F, "Wwwwwwww") then ww, when, avail = 0, "", w - (tx - x) end
            local fs = T.fit(m.F, s, avail)
            self:text(fs, tx, ly, C.gold, m.F)
            if when ~= "" then self:text(when, x + w - ww, ly, C.dim, m.F) end
            self:hit(x, ly, w, m.fh, "find", f, s .. " (" .. M.whenText(f.day, d.today) .. ")"
                .. (f.trade and (", " .. f.trade) or "") .. ".")
            ly = ly + m.fh + 2
        end
        return m.hh + G + n * (m.fh + 2)
    end

    function Pd:expanded(c, i)
        local e = self.win.expanded[c.key]
        if e ~= nil then return e end
        return c.bottleneck ~= nil or i <= 2
    end

    -- the chains as blocks (a header, then rows of stage cards), scrolled a block at a time
    function Pd:chains(y0, h, d)
        local win = self.win
        local m = win.m
        local G = m.gap
        local W = self.width - m.sb - G
        local blocks = {}
        local chains = (d.mode == "on") and (d.chains or {}) or (d.fallback or {})
        if d.mode ~= "on" then
            local s = (d.mode == "error") and "Could not read the production chains (the console says why). Below: what each"
                .. " trade makes from its daily work points." or "Production chains are off. Below: what each trade makes from"
                .. " its daily work points."
            local lines = T.wrap(m.F, s, W, 2)
            blocks[#blocks + 1] = { h = #lines * m.fh + G, draw = function(p, y)
                for i, l in ipairs(lines) do p:text(l, 0, y + (i - 1) * m.fh, (d.mode == "error") and C.warn or C.dim, m.F) end
            end }
        end
        if #chains == 0 then
            local s = (d.mode == "on") and "No production chains yet." or "Nothing made yet. Give the crew trades (Crew tab, Assign)."
            blocks[#blocks + 1] = { h = m.fh + G, draw = function(p, y) p:text(T.fit(m.F, s, W), 0, y, C.dim, m.F) end }
        end
        -- stage cards: as many in a row as fit, the same width in every row
        local aw = math.max(14, m.fh)
        local minCard = T.w(m.F, "Wwwwwwwwwwwww") + 2 * m.bp
        local cardH = 4 * m.fh + 3 * 2 + 2 * m.bp + 3
        -- a lead arrow, then nFit cards each with the arrow after it; every chain uses the same card width
        local nFit = math.max(1, floor((W - aw) / (minCard + aw)))
        local cw = floor((W - (nFit + 1) * aw) / nFit)
        local small = self.height < 24 * m.fh
        for ci, c in ipairs(chains) do
            local open = self:expanded(c, ci)
            local hh = m.hh + 2 * m.bp
            local adv = open and c.advice or nil
            if open and c.bottleneck and c.bottleneck.short then
                adv = M.cap(c.bottleneck.short) .. "." .. (adv and (" " .. adv) or "")
            end
            local advLines = adv and T.wrap(m.F, adv, W - m.hh - G, (small and not c.bottleneck) and 1 or 2) or {}
            blocks[#blocks + 1] = { h = hh + #advLines * m.fh + G, draw = function(p, y) p:chainHead(c, y, W, hh, open, advLines) end }
            if open and #c.stages > 0 then
                local n = math.min(nFit, #c.stages)
                local i = 1
                while i <= #c.stages do
                    local from, to = i, math.min(#c.stages, i + n - 1)
                    blocks[#blocks + 1] = { h = cardH + G, draw = function(p, y)
                        if from > 1 then D.arrow(p, 0, y, aw - 2, cardH, C.dim) end
                        for k = from, to do
                            local x = aw + (k - from) * (cw + aw)
                            p:stageCard(c.stages[k], x, y, cw, cardH)
                            if k < #c.stages then D.arrow(p, x + cw + 1, y, aw - 2, cardH, C.dim) end
                        end
                    end }
                    i = to + 1
                end
            end
        end
        -- whole blocks only
        local fit, used = 0, 0
        self.blocks = blocks
        local last = #blocks
        local acc, lastFirst = 0, #blocks
        for k = #blocks, 1, -1 do
            if acc + blocks[k].h > h then break end
            acc = acc + blocks[k].h
            lastFirst = k
        end
        self.lastFirst = math.max(1, lastFirst)
        self.first = clamp(self.first or 1, 1, self.lastFirst)
        local y = y0
        for k = self.first, last do
            if used + blocks[k].h > h then break end
            blocks[k].draw(self, y)
            y = y + blocks[k].h
            used = used + blocks[k].h
            fit = fit + 1
        end
        self.fit, self.total, self.chainsY, self.chainsH = fit, #blocks, y0, h
        D.scrollbar(self, self.width - m.sb, y0, m.sb, h, self.first, #blocks - self.lastFirst + 1, #blocks)
    end

    function Pd:chainHead(c, y, W, hh, open, advLines)
        local win = self.win
        local m = win.m
        local G = m.gap
        local bn = c.bottleneck
        self:fill(0, y, W, hh, bn and C.amberFill or C.tab, bn and 0.55 or 0.85)
        self:line(0, y, W, hh, bn and C.amberLine or C.line, 0.8)
        local bs = m.hh - 2
        local by = y + floor((hh - bs) / 2)
        self:line(m.bp, by, bs, bs, C.text, 0.8)
        local sign = open and "-" or "+"
        self:text(sign, m.bp + floor((bs - T.w(m.H, sign)) / 2), by + floor((bs - m.hh) / 2), C.white, m.H)
        local lx = m.bp + bs + G
        local summary, scol
        if bn then
            summary, scol = "Held up at " .. bn.label .. ((bn.short and not open) and (": " .. bn.short) or ""), C.warn
        else
            local last = c.stages[#c.stages]
            summary = (#c.stages == 0) and "no stages" or ("Running: " .. (last and (last.label .. " " .. T.signed(last.madePerDay) .. " a day") or ""))
            scol = C.ok
        end
        if not open then summary = summary .. "   (" .. #c.stages .. " stages)" end
        local lw = T.w(m.H, c.label)
        local sAvail = W - lx - math.min(lw, floor((W - lx) * 0.4)) - 2 * G - m.bp
        local ss = T.fit(m.F, summary, sAvail)
        local sw = T.w(m.F, ss)
        self:text(ss, W - m.bp - sw, y + floor((hh - m.fh) / 2), scol, m.F)
        self:text(T.fit(m.H, c.label, W - lx - sw - 2 * G - m.bp), lx, y + floor((hh - m.hh) / 2), C.white, m.H)
        self:hit(0, y, W, hh, "chain", c.key, (open and "Click to fold. " or "Click to unfold. ") .. summary
            .. ((bn and bn.short and open) and (": " .. bn.short) or "") .. (c.advice and (". " .. c.advice) or ""))
        for i, l in ipairs(advLines) do self:text(l, lx, y + hh + (i - 1) * m.fh + 1, C.dim, m.F) end
    end

    function Pd:stageCard(s, x, y, w, h)
        local win = self.win
        local m = win.m
        local bn = s.bottleneck
        self:fill(x, y, w, h, bn and C.amberFill or C.card, 0.95)
        self:line(x, y, w, h, bn and C.amberLine or C.line, bn and 1 or 0.7)
        self:fill(x, y, w, 3, C.stripe[s.kind] or C.stripe.good, 0.95)
        local inner = w - 2 * m.bp
        local tx = x + m.bp
        local ly = y + m.bp + 3
        local step = m.fh + 2
        self:text(T.fit(m.F, s.label, inner), tx, ly, bn and C.warn or C.white, m.F)
        ly = ly + step
        -- what it is: stock, its stations, or who works it
        local l2, c2
        if s.kind == "station" then
            if s.stations and s.stations.count > 0 then l2, c2 = floor(s.stations.count) .. " x " .. s.stations.label, C.text
            else l2, c2 = "none built", C.bad end
        elseif s.kind == "work" then
            if #s.workers > 0 then l2, c2 = UI.namesText(s.workers, m, inner), C.text else l2, c2 = "no one on it", C.warn end
        else
            l2, c2 = s.stock and ("in stock " .. T.num(s.stock)) or "in stock: not counted", s.stock and C.text or C.dim
        end
        self:text(T.fit(m.F, l2, inner), tx, ly, c2, m.F)
        ly = ly + step
        -- a day: +made  -used (or the net when both do not fit)
        local made, used = s.madePerDay or 0, s.usedPerDay or 0
        if made == 0 and used == 0 then
            self:text(T.fit(m.F, "nothing moving", inner), tx, ly, C.dim, m.F)
        else
            local a = (made > 0) and ("+" .. T.num(made)) or ""
            local b = (used > 0) and ("-" .. T.num(used)) or ""
            local c = " a day"
            local sp = (a ~= "" and b ~= "") and m.gap or 0
            local wa, wb, wc = T.w(m.F, a), T.w(m.F, b), T.w(m.F, c)
            if wa + sp + wb + wc <= inner then
                if a ~= "" then self:text(a, tx, ly, C.ok, m.F) end
                if b ~= "" then self:text(b, tx + wa + sp, ly, C.bad, m.F) end
                self:text(c, tx + wa + sp + wb, ly, C.dim, m.F)
            else
                local net = made - used
                self:text(T.fit(m.F, "net " .. T.signed(net), inner), tx, ly, (net >= 0) and C.ok or C.bad, m.F)
            end
        end
        ly = ly + step
        -- why it is short, or who works it
        local l4, c4 = nil, C.dim
        if s.short then l4, c4 = s.short, C.warn
        elseif bn then l4, c4 = "holds the chain up", C.warn
        elseif s.kind ~= "work" and #s.workers > 0 then l4 = "by " .. UI.namesText(s.workers, m, inner - T.w(m.F, "by ")) end
        if l4 then self:text(T.fit(m.F, l4, inner), tx, ly, c4, m.F) end
        local tip = s.label .. " (" .. ((s.kind == "loot" and "loot you bring in") or (s.kind == "work" and "crew work")
            or (s.kind == "station" and "station") or "good") .. "). In stock: " .. T.num(s.stock) .. ". Made "
            .. T.num(made) .. " and used " .. T.num(used) .. " a day (7-day average)."
            .. ((#s.workers > 0) and (" Worked by " .. table.concat(s.workers, ", ") .. ".") or "")
            .. (s.stations and (" Stations: " .. floor(s.stations.count) .. " x " .. s.stations.label .. ".") or "")
            .. (s.short and (" Short: " .. s.short .. ".") or "")
        self:hit(x, y, w, h, "stage", s, tip)
    end

    function Pd:onHit(h, x, y)
        local win = self.win
        if h.kind == "chain" then
            local c = nil
            for i, ch in ipairs((win.data.mode == "on") and (win.data.chains or {}) or (win.data.fallback or {})) do
                if ch.key == h.data then c = { ch, i } end
            end
            if c then win.expanded[h.data] = not self:expanded(c[1], c[2]) end
            UI.expanded = win.expanded
            self:build()
        elseif h.kind == "scroll" then
            local d = h.data
            if y < d.ty then self.first = clamp((self.first or 1) - math.max(1, (self.fit or 1) - 1), 1, self.lastFirst or 1)
            elseif y > d.ty + d.th then self.first = clamp((self.first or 1) + math.max(1, (self.fit or 1) - 1), 1, self.lastFirst or 1) end
            self:build()
        end
    end

    function Pd:onWheel(dir)
        self.first = clamp((self.first or 1) + dir, 1, self.lastFirst or 1)
        self:build()
    end
    return Pd
end

-- "Lucy, Mia +3" in the width there is
function UI.namesText(list, m, w)
    local s = ""
    for i, n in ipairs(list) do
        local try = (s == "") and n or (s .. ", " .. n)
        local rest = #list - i
        local tail = (rest > 0) and (" +" .. rest) or ""
        if T.w(m.F, try .. tail) > w and s ~= "" then
            return s .. " +" .. (#list - i + 1)
        end
        s = try
    end
    return s
end

-- ---------- Stock tab ----------
UI.FILTERS = { { key = "all", label = "All" }, { key = "raw", label = "Raw" }, { key = "goods", label = "Goods" }, { key = "loot", label = "Loot" } }
UI.GROUP_WORD = { raw = "raw", goods = "goods", loot = "loot" }
UI.COLS = { { "In stock", "Stock" }, { "Made/day", "Made" }, { "Used/day", "Used" }, { "Net/day", "Net" }, { "Days left", "Days" } }

function UI.buildStock()
    local St = UI.Panel:derive("EmpireCrewEconStock")
    UI.Stock = St
    function St:build()
        self:begin()
        local win = self.win
        local m = win.m
        local d = win.data or {}
        local W, H = self.width, self.height
        local G, P = m.gap, m.pad
        local all = d.stock or {}
        local counts = { all = #all, raw = 0, goods = 0, loot = 0 }
        for _, r in ipairs(all) do counts[r.group] = (counts[r.group] or 0) + 1 end
        local filter = win.filter or "all"
        if (counts[filter] or 0) == 0 then filter = "all" end
        -- the filter chips and the summary
        local x = 0
        local fy = 0
        local chipH = m.fh + 2 * m.bp
        for _, f in ipairs(UI.FILTERS) do
            local n = counts[f.key] or 0
            if f.key == "all" or n > 0 then
                local s = f.label .. " " .. n
                local w = T.w(m.F, s) + 2 * m.pad
                local on = filter == f.key
                self:fill(x, fy, w, chipH, on and C.tabOn or C.tab, 0.92)
                self:line(x, fy, w, chipH, on and C.selLine or C.line, 0.8)
                self:text(s, x + m.pad, fy + m.bp, on and C.white or C.text, m.F)
                self:hit(x, fy, w, chipH, "filter", f.key, f.key == "raw" and "Raw materials: what the crew break loot into."
                    or (f.key == "goods" and "Goods: what a chain makes at its end.") or (f.key == "loot" and "Loot you bring in.")
                    or "Everything.")
                x = x + w + G
            end
        end
        local soon = 0
        for _, r in ipairs(all) do if r.daysLeft and r.daysLeft < CFG.LOW_DAYS then soon = soon + 1 end end
        local sum = (#all == 0) and "" or ((soon > 0) and (soon .. " run out within " .. CFG.LOW_DAYS .. " days") or "Nothing runs out within " .. CFG.LOW_DAYS .. " days")
        local sumS = T.fit(m.F, sum, W - x - G)
        if sumS ~= "" then self:text(sumS, W - T.w(m.F, sumS), fy + m.bp, (soon > 0) and C.bad or C.ok, m.F) end
        local ty = chipH + G
        -- the columns: numbers measured, the good's name takes the rest
        local tw = W - m.sb - G
        local short = false
        local function colW(i)
            local head = UI.COLS[i][short and 2 or 1]
            return math.max(T.w(m.F, head), T.w(m.F, "-99999.9")) + 2 * P
        end
        local numW = 0
        for i = 1, #UI.COLS do numW = numW + colW(i) end
        if tw - numW < T.w(m.F, "Wwwwwwwwww") + 2 * P then
            short = true
            numW = 0
            for i = 1, #UI.COLS do numW = numW + colW(i) end
        end
        local nameW = math.max(0, tw - numW)
        local rowH = m.fh + 2 * m.bp
        -- header row
        self:fill(0, ty, tw, rowH, C.tab, 0.95)
        self:text(T.fit(m.F, "Good", nameW - 2 * P), P, ty + m.bp, C.white, m.F)
        local cx = nameW
        local colX = {}
        for i = 1, #UI.COLS do
            local w = colW(i)
            local head = UI.COLS[i][short and 2 or 1]
            self:text(head, cx + w - P - T.w(m.F, head), ty + m.bp, C.white, m.F)
            colX[i] = { cx, w }
            cx = cx + w
        end
        if short then self:hit(nameW, ty, numW, rowH, "head", nil, "Made, used and net are a day (7-day average). Days: how long the stock lasts at today's net.") end
        local ry = ty + rowH
        local rows = {}
        for _, r in ipairs(all) do if filter == "all" or r.group == filter then rows[#rows + 1] = r end end
        if #rows == 0 then
            local lines = T.wrap(m.F, "Nothing counted yet. Goods show here once the crew make or use them.", tw - 2 * P, 3)
            for i, l in ipairs(lines) do self:text(l, P, ry + m.bp + (i - 1) * m.fh, C.dim, m.F) end
            self.fit, self.total, self.first = 1, 0, 1
            return
        end
        local fit = math.max(1, floor((H - ry) / rowH))
        self.fit, self.total = fit, #rows
        self.first = clamp(self.first or 1, 1, math.max(1, #rows - fit + 1))
        local y = ry
        for i = self.first, math.min(#rows, self.first + fit - 1) do
            if y + rowH > H then break end
            local r = rows[i]
            local low = r.daysLeft and r.daysLeft < CFG.LOW_DAYS
            if low then self:fill(0, y, tw, rowH, C.redRow, 0.55)
            elseif i % 2 == 0 then self:fill(0, y, tw, rowH, C.zebra, 0.8) end
            -- under All, what kind of good it is (raw / goods / loot) at the end of the name column, when there is room
            local nameAvail = nameW - 2 * P
            local gword = (filter == "all") and UI.GROUP_WORD[r.group] or nil
            if gword and nameAvail - T.w(m.F, "goods") - m.gap >= T.w(m.F, "Wwwwwwwwww") then
                nameAvail = nameAvail - T.w(m.F, "goods") - m.gap
                self:text(gword, nameW - P - T.w(m.F, gword), y + m.bp, C.dim, m.F)
            end
            local ns = T.fit(m.F, r.label, nameAvail)
            self:text(ns, P, y + m.bp, C.text, m.F)
            local net = r.net or 0
            local cells = {
                { T.num(r.stock), r.stock and C.text or C.dim },
                { T.num(r.made), C.text },
                { T.num(r.used), C.text },
                { T.signed(net), (net > 0.05 and C.ok) or (net < -0.05 and C.bad) or C.dim },
                { r.daysLeft and M.fmt1(r.daysLeft) or "-", r.daysLeft and daysCol(r.daysLeft) or C.dim },
            }
            for k, cell in ipairs(cells) do
                local s = T.fit(m.F, cell[1], colX[k][2] - 2 * m.bp)
                self:text(s, colX[k][1] + colX[k][2] - P - T.w(m.F, s), y + m.bp, cell[2], m.F)
            end
            self:hit(0, y, tw, rowH, "good", r, (ns ~= r.label) and r.label or nil)
            y = y + rowH
        end
        D.scrollbar(self, W - m.sb, ry, m.sb, fit * rowH, self.first, fit, #rows)
    end
    function St:onHit(h, x, y)
        if h.kind == "filter" then
            self.win.filter = h.data
            UI.filter = h.data
            self.first = 1
            self:build()
        elseif h.kind == "scroll" then
            self.first = self:scrollClick(h, y, self.first or 1, self.fit or 1, self.total or 0)
            self:build()
        end
    end
    function St:onWheel(dir)
        self.first = clamp((self.first or 1) + dir, 1, math.max(1, (self.total or 0) - (self.fit or 1) + 1))
        self:build()
    end
    return St
end

-- ---------- the window ----------
function UI.buildWindow()
    local Win = ISCollapsableWindow:derive("EmpireCrewEconomyUI")
    UI.Window = Win

    function Win:new(x, y, w, h, pn)
        local o = ISCollapsableWindow.new(self, x, y, w, h)
        o.playerNum = pn or 0
        o.title = "Crew economy"
        o.lastMs, o.lastGm = 0, nil
        o.msg, o.msgOk = nil, true
        o.tab = UI.tab or "crew"
        o.expanded = UI.expanded or {}
        o.filter = UI.filter or "all"
        o.minimumWidth, o.minimumHeight = CFG.MIN_W, CFG.MIN_H
        o:setResizable(true)
        return o
    end

    function Win:createChildren()
        ISCollapsableWindow.createChildren(self)
        self.m = UI.metrics(CFG.TEXT)
        local function add(parent, el) el:initialise(); parent:addChild(el); return el end
        self.header = add(self, UI.Header:new(0, 0, 10, 10, self))
        self.workBtn = ISButton:new(0, 0, 10, 10, "Work days: ON", self, Win.onToggle)
        self.workBtn.font = self.m.F
        self.workBtn.tooltip = "Crew work days: trade workers bring goods in from daily work points. Off: work lines stop."
        self.workBtn:initialise(); self.workBtn:instantiate()
        self:addChild(self.workBtn)
        self.textBtn = ISButton:new(0, 0, 10, 10, "Text: " .. self.m.key, self, Win.onTextSize)
        self.textBtn.font = self.m.F
        self.textBtn.tooltip = "Bigger or smaller text in this window (Small, Medium, Large)."
        self.textBtn:initialise(); self.textBtn:instantiate()
        self:addChild(self.textBtn)
        self.tabStrip = add(self, UI.Tabs:new(0, 0, 10, 10, self))
        self.crewView = ISPanel:new(0, 0, 10, 10)
        self.crewView:initialise()
        self.crewView:noBackground()
        self:addChild(self.crewView)
        self.roster = add(self.crewView, UI.Roster:new(0, 0, 10, 10, self))
        self.detail = add(self.crewView, UI.Detail:new(0, 0, 10, 10, self))
        self.detail:createWidgets()
        self.prodView = add(self, UI.Prod:new(0, 0, 10, 10, self))
        self.stockView = add(self, UI.Stock:new(0, 0, 10, 10, self))
        self:layout()
        self:refresh(true)
        self:showTab(self.tab, true)
    end

    function Win:layout()
        local m = self.m
        local P, G = m.pad, m.gap
        local W, H = self.width, self.height
        local th = self:titleBarHeight()
        local rh = 0
        pcall(function() if self.resizable then rh = self:resizeWidgetHeight() end end)
        local hh = 2 * m.pad + m.fh + 2 + m.hh
        local hy = th + G
        set(self.header, P, hy, W - 2 * P, hh)
        -- the tab row: tabs and hint on the left, Work days and Text size on the right
        local ty = hy + hh + G
        local tabH = math.max(m.hh + 2 * m.bp + 2, m.btnH)
        local ww = T.w(m.F, "Work days: OFF") + 2 * m.pad
        local tw = T.w(m.F, "Text: Medium") + 2 * m.pad
        local by = ty + floor((tabH - m.btnH) / 2)
        set(self.textBtn, W - P - tw, by, tw, m.btnH)
        set(self.workBtn, W - P - tw - G - ww, by, ww, m.btnH)
        set(self.tabStrip, P, ty, W - 2 * P - tw - ww - 3 * G, tabH)
        local cy = ty + tabH + G
        local ch = H - cy - P - rh
        for _, v in ipairs({ self.crewView, self.prodView, self.stockView }) do set(v, P, cy, W - 2 * P, ch) end
        local cw = W - 2 * P
        local rw = clamp(floor(cw * 0.34), math.min(T.w(m.F, string.rep("w", 24)), floor(cw * 0.45)), floor(cw * 0.45))
        set(self.roster, 0, 0, rw, ch)
        set(self.detail, rw + G, 0, cw - rw - G, ch)
        self.detail:layout()
        self.laidW, self.laidH = W, H
    end

    function Win:rebuild()
        local on = false
        local W = EmpireCrewWork
        if type(W) == "table" and type(W.isOn) == "function" then pcall(function() on = W.isOn() == true end) end
        self.workBtn:setTitle(on and "Work days: ON" or "Work days: OFF")
        local c = on and C.on or C.off
        self.workBtn.backgroundColor = { r = c[1], g = c[2], b = c[3], a = 0.9 }
        for _, p in ipairs({ self.header, self.tabStrip, self.roster, self.detail, self.prodView, self.stockView }) do
            local ok, err = pcall(p.build, p)
            if not ok then
                if not UI.buildErr then UI.buildErr = true; print(TAG .. "drawing error: " .. tostring(err)) end
            end
        end
    end

    -- everything the window shows, read once (on open, a tab switch, an action, or every few game minutes)
    function Win:refresh(fresh)
        self.lastMs, self.lastGm = UI.nowMs(), UI.gameMin()
        local player = nil
        pcall(function() player = getSpecificPlayer(self.playerNum or 0) end)
        local d = {}
        d.rows = safe("crew list", {}, M.workerRows) or {}
        d.econ = safe("economy", {}, M.economy, nil, fresh) or {}
        d.totals = safe("totals", {}, M.totals, d.rows, d.econ) or {}
        d.chains, d.mode, d.why = safe("chains", nil, M.chains, player)
        d.mode = d.mode or "off"
        d.idx = safe("base index", nil, M.baseIndex)
        if not d.chains then d.fallback = safe("fallback chains", {}, M.fallbackChains, d.rows, d.econ, d.idx) or {} end
        d.wanted = safe("wanted", {}, M.wantedList, player) or {}
        d.finds = safe("finds", {}, M.finds, player) or {}
        d.stock = safe("stock", {}, M.stockRows, d.chains, d.econ, d.idx) or {}
        d.today = safe("today", nil, M.today)
        self.data = d
        self.info = {}
        for _, r in ipairs(d.rows) do self.info[r.uid] = safe("member info", {}, M.memberInfo, r, d.chains or d.fallback, d.finds) end
        local keep = self.sel
        self.rowsBy = {}
        for _, r in ipairs(d.rows) do self.rowsBy[r.uid] = r end
        if keep and not self.rowsBy[keep] then self.sel = nil end
        if not self.sel and d.rows[1] then self.sel = d.rows[1].uid; self.jobFor = nil end
        self:refreshDetail()
        self:rebuild()
    end

    -- the selected member: her row, her body (for the portrait), her standing order, the job and line boxes
    function Win:refreshDetail()
        local r = self.sel and self.rowsBy and self.rowsBy[self.sel] or nil
        self.selRow = r
        local z = nil
        if r then z = safe("find", nil, M.find, r.uid) end
        if self.selZ and not z then UI.portraitHide(self.detail) end
        self.selZ = z
        if self.jobFor ~= self.sel then
            self.jobFor = self.sel
            self.jobBox:clear()
            self.choices = r and safe("job choices", {}, M.jobChoices, r) or {}
            local pick = 1
            for i, c in ipairs(self.choices) do
                self.jobBox:addOptionWithData(c.label, c.key, c.tip)
                if c.current then pick = i end
            end
            self.jobBox.selected = (#self.choices > 0) and pick or 0
            self.addBox:clear()
            local lines = r and safe("line choices", {}, M.lineChoices, r.uid) or {}
            for _, c in ipairs(lines) do
                self.addBox:addOptionWithData(c.label, c.name, c.work and "A work line: paid by her daily work points."
                    or "A material line: takes its materials from her crate.")
            end
            self.addBox.selected = (#lines > 0) and 1 or 0
        end
        self.planRows, self.planWhy = {}, nil
        if r then
            local lines, why = safe("standing order", {}, M.planRows, r.uid)
            self.planRows, self.planWhy = lines or {}, why
            for _, l in ipairs(self.planRows) do l.uses = safe("line inputs", nil, M.lineUses, l.name) end
        end
        if self.planSel and not self.planRows[self.planSel] then self.planSel = nil end
    end

    function Win:select(uid)
        if self.sel ~= uid then
            self.msg = nil
            self.planSel = nil
            if self.detail then self.detail.orderFirst = 1 end
        end
        self.sel = uid
        self:refreshDetail()
        UI.portraitClaim(self.detail, "click")
        self.roster:build()
        self.detail:build()
    end

    function Win:showTab(key, opening)
        local ok = false
        for _, t in ipairs(UI.TABS) do if t.key == key then ok = true end end
        if not ok then key = "crew" end
        self.tab, UI.tab = key, key
        self.crewView:setVisible(key == "crew")
        self.prodView:setVisible(key == "production")
        self.stockView:setVisible(key == "stock")
        if key == "crew" then UI.portraitClaim(self.detail, opening and "open" or "tab") else UI.portraitHide(self.detail) end
        if opening then self:rebuild() else self:refresh(false) end
    end

    function Win:prerender()
        ISCollapsableWindow.prerender(self)
        if self.m and (self.laidW ~= self.width or self.laidH ~= self.height) then
            self:layout()
            self:rebuild()
        end
    end

    function Win:update()
        ISCollapsableWindow.update(self)
        if self.closed then return end
        if UI.due(self) then
            local ok, err = pcall(self.refresh, self, false)
            if not ok and not UI.refreshErr then UI.refreshErr = true; print(TAG .. "refresh error: " .. tostring(err)) end
        end
    end

    function Win:say(ok, msg)
        self.msg, self.msgOk = msg, ok and true or false
    end

    local function selectedData(box)
        local o = box.options and box.options[box.selected or 0]
        return type(o) == "table" and o.data or nil
    end

    local function pickedLine(self)
        return self.planRows and self.planSel and self.planRows[self.planSel] or nil
    end

    local function player(self)
        local p = nil
        pcall(function() p = getSpecificPlayer(self.playerNum or 0) end)
        return p
    end

    function Win:onAssign()
        local key = selectedData(self.jobBox)
        if not (self.sel and key) then self:say(false, "Pick someone and a job first."); self.detail:build(); return end
        local ok, msg = M.assign(player(self), self.sel, key)
        self:say(ok, msg)
        self.jobFor = nil
        self:refresh(false)
    end

    function Win:onKeep()
        local l = pickedLine(self)
        if not l then self:say(false, "Pick a line in her standing order first."); self.detail:build(); return end
        local v = tonumber(self.keepEntry:getText() or "")
        if not v then self:say(false, "Type how many to keep."); self.detail:build(); return end
        self:say(M.setTarget(self.sel, l.name, v))
        self:refresh(false)
    end

    function Win:onUp()
        local l = pickedLine(self)
        if not l then self:say(false, "Pick a line in her standing order first."); self.detail:build(); return end
        local ok, msg = M.moveLine(self.sel, l.name, -1)
        self:say(ok, msg)
        if ok then self.planSel = math.max(1, (self.planSel or 1) - 1) end
        self:refresh(false)
    end

    function Win:onDown()
        local l = pickedLine(self)
        if not l then self:say(false, "Pick a line in her standing order first."); self.detail:build(); return end
        local ok, msg = M.moveLine(self.sel, l.name, 1)
        self:say(ok, msg)
        if ok then self.planSel = (self.planSel or 1) + 1 end
        self:refresh(false)
    end

    function Win:onRemove()
        local l = pickedLine(self)
        if not l then self:say(false, "Pick a line in her standing order first."); self.detail:build(); return end
        self:say(M.setTarget(self.sel, l.name, 0))
        self.planSel = nil
        self.jobFor = nil
        self:refresh(false)
    end

    function Win:onAdd()
        local name = selectedData(self.addBox)
        if not (self.sel and name) then self:say(false, "Pick a line to add first."); self.detail:build(); return end
        self:say(M.addLine(self.sel, name))
        self.jobFor = nil
        self:refresh(false)
    end

    function Win:onToggle()
        local W = EmpireCrewWork
        if type(W) == "table" and type(W.toggle) == "function" then pcall(W.toggle, player(self)) end
        self:refresh(false)
    end

    -- Small -> Medium -> Large -> Small: saved, and the window opens again in the same place
    function Win:onTextSize()
        local nextKey = { Small = "Medium", Medium = "Large", Large = "Small" }
        CFG.TEXT = nextKey[CFG.TEXT] or "Small"
        pcall(function() M.state().uiText = CFG.TEXT end)
        local p = player(self)
        self:close()
        M.open(p)
    end

    function Win:close()
        self.closed = true
        UI.portraitHide(self.detail)
        UI.last = { x = self.x, y = self.y, w = self.width, h = self.height }
        self:setVisible(false)
        self:removeFromUIManager()
        if UI.instance == self then UI.instance = nil end
    end
    return Win
end

function UI.build()
    if UI.Window then return true end
    if not (ISCollapsableWindow and ISPanel and ISButton and ISComboBox and ISTextEntryBox and getTextManager and UIFont) then
        return false
    end
    local ok, err = pcall(function()
        UI.buildPanel(); UI.buildHeader(); UI.buildTabs(); UI.buildRoster(); UI.buildDetail(); UI.buildProd()
        UI.buildStock(); UI.buildWindow()
    end)
    if not ok then
        print(TAG .. "could not build the window: " .. tostring(err))
        UI.Window = nil
        return false
    end
    return true
end

-- opens the window (the Empire menu's Crew economy button, through EmpireCrewWork.openReport). True when it opened.
function M.open(player)
    local mp = false
    pcall(function() mp = isClient() == true end)
    if mp then return false end
    if not UI.build() then return false end
    if UI.instance then pcall(function() UI.instance:close() end) end
    if not UI.textRead then
        UI.textRead = true
        pcall(function()
            local t = M.state().uiText
            if t == "Small" or t == "Medium" or t == "Large" then CFG.TEXT = t end
        end)
    end
    local pn = 0
    pcall(function() pn = player:getPlayerNum() or 0 end)
    local sw, sh, sx, sy = 1280, 800, 0, 0
    pcall(function()
        sw, sh = getPlayerScreenWidth(pn), getPlayerScreenHeight(pn)
        sx, sy = getPlayerScreenLeft(pn), getPlayerScreenTop(pn)
    end)
    local last = UI.last
    local w = last and last.w or floor(sw * CFG.SHARE_W)
    local h = last and last.h or floor(sh * CFG.SHARE_H)
    w = math.min(clamp(w, CFG.MIN_W, CFG.MAX_W), math.max(CFG.MIN_W, sw))
    h = math.min(clamp(h, CFG.MIN_H, CFG.MAX_H), math.max(CFG.MIN_H, sh))
    local ok, err = pcall(function()
        local win = UI.Window:new(0, 0, w, h, pn)
        win:initialise()
        win:addToUIManager()
        local x = last and last.x or (sx + math.max(0, (sw - w) / 2))
        local y = last and last.y or (sy + math.max(10, (sh - h) / 2))
        win:setX(clamp(x, sx, math.max(sx, sx + sw - w)))
        win:setY(clamp(y, sy, math.max(sy, sy + sh - h)))
        win:bringToTop()
        UI.instance = win
    end)
    if not ok then
        print(TAG .. "could not open the window: " .. tostring(err))
        return false
    end
    return true
end

print("[EmpireQoL] Crew economy window: Crew | Production | Stock (Empire menu > Crew economy)")
