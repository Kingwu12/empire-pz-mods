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
--   Top: five tiles (crew at work, how long the food lasts, what runs out first, what to bring back, water a day).
--   When five do not fit at the window's text size they use smaller text, then two rows: a tile is never dropped.
--   The tab row holds the "Work days" and "Text size" buttons. Then three tabs:
--   1. CREW. A scrolling roster of cards (round initials avatar, name, a short trade chip, a status line of up to two
--      lines with a coloured dot: working / short / idle / resting / unwell / away). The name gets its width first.
--      The selected member on the right: a big portrait (the game's 3D model of her, her initials until it draws),
--      name and trade, status, skill and wellbeing bars, her five needs as small bars, made today, what she is short
--      of, her rare finds, her job (Assign) and her standing order: only the lines she has (Keep and Have columns),
--      then one Add row, then the picked line and its Keep box with Set keep, Up, Down and Take out.
--      With no crew: one message in the middle of the tab.
--   2. PRODUCTION. "Bring back (boosts output)": what to loot, as equal cards (examples under the name, urgency
--      colour; the hover says what it feeds). "Rare finds": the last few things the crew brought back, each with when.
--      Then one row per chain: stage cards (the good's short name; the long one in the hover) joined by arrows, the
--      bottleneck stage amber with its reason wrapped inside the card. A row that wraps starts with an arrow; no arrow
--      points at nothing. Chains fold and unfold. With the chains off or unreadable: one plain line, then what each
--      trade makes from its daily work points.
--   3. STOCK. One table: good (its kind as a short tag), in stock, made, used and net a day, days left ("steady" when
--      it neither grows nor shrinks, "growing" when it grows), soonest to run out first, net green or red; a filter
--      for raw / goods / loot. "-" is the one empty mark: not counted, or nothing made or used.
-- LAYOUT: every text is placed from measured sizes (getTextManager():MeasureStringX / getFontHeight) and cut with
--   "..." to fit; numbers are right-aligned; row heights come from the font height. Lists scroll a whole card or row at
--   a time (the mouse wheel, or a click on the bar), so nothing is ever half drawn. The window can be resized
--   (800 x 600 at least) and lays itself out again. The text size button cycles Small / Medium / Large.
-- PORTRAITS: NPC Crew's own one shared 3D model (BanditsNPC.Portrait: Claim on a click, Show while drawn, Hide on
--   close or tab change) -- this window never builds a second one while NPC Crew has it. Without NPC Crew's portrait
--   module, one ISUI3DModel of our own (the whole body, framed like the vanilla character screen), built once a session
--   and moved between members. Her initials badge (the card's) shows until a 3D picture draws. A member who is not loaded,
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
    -- ZOOM / YOFFSET for our own 3D model: unset frames the whole body, the way the vanilla character screen does
    LOW_DAYS = 3, WARN_DAYS = 7,
}) do
    if CFG[k] == nil then CFG[k] = v end
end

-- ---------- colours ----------
local C = {
    white = { 1, 1, 1 }, text = { 0.92, 0.92, 0.92 }, dim = { 0.76, 0.76, 0.78 }, faint = { 0.56, 0.56, 0.58 },
    ok = { 0.50, 0.88, 0.56 }, bad = { 0.96, 0.48, 0.42 }, warn = { 1.00, 0.76, 0.30 }, info = { 0.56, 0.76, 1.00 },
    gold = { 1.00, 0.84, 0.36 }, black = { 0.05, 0.05, 0.06 },
    card = { 0.11, 0.12, 0.13 }, cardSel = { 0.12, 0.24, 0.15 }, line = { 0.34, 0.35, 0.37 }, selLine = { 0.40, 0.80, 0.48 },
    tile = { 0.09, 0.10, 0.11 }, tab = { 0.14, 0.15, 0.16 }, tabOn = { 0.13, 0.40, 0.20 }, track = { 0.20, 0.21, 0.22 },
    thumb = { 0.50, 0.52, 0.55 }, chip = { 0.16, 0.27, 0.30 }, chipText = { 0.80, 0.93, 0.96 }, zebra = { 0.15, 0.16, 0.17 },
    amberFill = { 0.40, 0.27, 0.04 }, amberLine = { 1.00, 0.72, 0.20 }, redRow = { 0.30, 0.08, 0.07 },
    on = { 0.13, 0.42, 0.20 }, off = { 0.05, 0.05, 0.05 }, redBtn = { 0.40, 0.10, 0.10 },
    stripe = { loot = { 0.40, 0.62, 0.95 }, good = { 0.60, 0.62, 0.66 }, work = { 0.36, 0.78, 0.70 }, station = { 0.72, 0.56, 0.92 } },
    tag = { raw = { 0.80, 0.80, 0.82 }, goods = { 0.60, 0.90, 0.66 }, loot = { 0.62, 0.78, 1.00 } }, tagFill = { 0.20, 0.21, 0.23 },
}
C.kind = { working = C.ok, done = { 0.40, 0.70, 0.50 }, needs = C.warn, short = C.warn, idle = { 0.80, 0.78, 0.58 }, resting = C.info,
           unwell = C.bad, away = { 0.55, 0.55, 0.57 }, missing = C.warn }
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
local DOWN = { Small = "Small", Medium = "Small", Large = "Medium" }
UI.DOWN = DOWN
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
function D.scrollbar(p, x, y, w, h, first, fit, total, kind)
    if total <= fit or h <= 4 then return end
    p:fill(x, y, w, h, C.track, 0.7)
    local th = math.max(math.min(h, w * 3), floor(h * fit / total))
    local ty = y + floor((h - th) * (first - 1) / math.max(1, total - fit))
    p:fill(x + 1, ty, w - 2, th, C.thumb, 0.9)
    p:hit(x, y, w, h, kind or "scroll", { y = y, h = h, ty = ty, th = th })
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
            if CFG.ZOOM then md:setZoom(CFG.ZOOM) end
            if CFG.YOFFSET then md:setYOffset(CFG.YOFFSET) end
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

-- the same, short, for a tile: "<1 day", "1 day", "2.4 days"
function UI.daysShort(v)
    v = tonumber(v) or 0
    if v < 1 then return "<1 day" end
    return UI.daysText(v)
end

local function urgCol(u)
    u = tonumber(u) or 0
    if u >= 0.66 then return C.bad end
    if u >= 0.33 then return C.warn end
    return C.ok
end
UI.urgCol = urgCol

-- the five tiles of the top strip, most important first (fixed short labels; what changes is the value)
UI.TILE_LABELS = { "Crew", "Food lasts", "Runs out first", "Bring back", "Water a day" }
function UI.tiles(d)
    local t = d.totals or {}
    local L = UI.TILE_LABELS
    local tiles = {}
    local crew = tonumber(t.crew) or 0
    -- "6 working, 2 done for today, 1 needs you" (done for today counts with the working)
    local atWork = (t.working or 0) + (t.done or 0)
    local parts = { (t.working or 0) .. " working" }
    if (t.done or 0) > 0 then parts[#parts + 1] = t.done .. " done for today" end
    if (t.needs or 0) > 0 then parts[#parts + 1] = t.needs .. " needs you" end
    local short = { (t.working or 0) .. " working" }
    if (t.done or 0) > 0 then short[#short + 1] = t.done .. " done" end
    if (t.needs or 0) > 0 then short[#short + 1] = t.needs .. " needs you" end
    local line = M.headerLines(t)
    tiles[1] = { label = L[1], value = crew == 0 and "no crew yet" or table.concat(parts, ", "),
        short = crew > 0 and table.concat(short, ", ") or nil, shorter = crew > 0 and (atWork .. " of " .. crew .. " at work") or nil,
        col = (crew == 0 and C.dim) or ((t.unwell or 0) > 0 and C.bad) or ((t.needs or 0) > 0 and C.warn) or C.ok,
        tip = tostring(line):gsub("^Crew (%d+):%s+", "Crew of %1: "):gsub("%s%s+", " ") .. "." }
    local f = (d.econ and d.econ.food) or {}
    local fv, fc = "not read yet", C.dim
    if f.daysLeft then fv, fc = UI.daysText(f.daysLeft), daysCol(f.daysLeft)
    elseif f.stock then fv, fc = f.stock .. " items", C.text end
    tiles[2] = { label = L[2], value = fv, col = fc,
        tip = "Food items in base storage: " .. tostring(f.stock or "not read yet") .. ". The crew eat "
            .. M.fmt1(f.avg or f.today or 0) .. " meals a day." }
    local first = nil
    for _, r in ipairs(d.stock or {}) do if r.daysLeft then first = r; break end end
    local soon = first and (", " .. UI.daysShort(first.daysLeft))
    tiles[3] = { label = L[3], value = first and ((first.name or first.label) .. soon) or "nothing",
        name = first and (first.name or first.label), keep = soon,
        col = first and daysCol(first.daysLeft) or C.dim,
        tip = first and (first.label .. ": " .. T.num(first.stock) .. " in stock, " .. T.signed(first.net) .. " a day, runs out in "
            .. UI.daysText(first.daysLeft) .. ".") or "Nothing the crew make or use is running out." }
    local w1 = (d.wanted or {})[1]
    tiles[4] = { label = L[4], value = w1 and (w1.name or w1.label) or "nothing urgent", col = w1 and urgCol(w1.urgency) or C.dim,
        tip = w1 and (w1.label .. (w1.examples and (": " .. w1.examples) or "") .. (w1.feeds and (". Feeds " .. w1.feeds) or "")
            .. ". The crew still work without it; it makes them produce more.") or "Nothing the crew need from outside right now." }
    local wt = (d.econ and d.econ.water) or {}
    tiles[5] = { label = L[5], value = M.fmt1(wt.avg or wt.today or 0) .. " drinks", col = C.text,
        tip = "Drinks of water today: " .. tostring(wt.today or 0) .. "." }
    return tiles
end

-- the tile strip for a width: the fonts and the grid. Five in a row with the body / heading fonts when the labels and
-- today's values fit whole; else smaller fonts; else (labels whole, a long value cut) two or more rows. Every tile
-- always shows.
function UI.tilePlan(m, W, tiles)
    local n = #UI.TILE_LABELS
    local labs = UI.TILE_LABELS
    local tries = { { m.key, NEXT[m.key] }, { m.key, m.key }, { DOWN[m.key], m.key }, { DOWN[m.key], DOWN[m.key] },
        { "Small", "Small" } }
    local function plan(cols, lk, vk, strict)
        local lf, vf = T.font(lk), T.font(vk)
        local lh, vh = T.h(lf), T.h(vf)
        local pad = math.max(4, floor(lh * 0.5))
        local tw = floor((W - (cols - 1) * m.gap) / cols)
        local inner = tw - 2 * pad
        for _, l in ipairs(labs) do if T.w(lf, l) > inner then return nil end end
        if T.w(vf, "Shotgun shells") > inner then return nil end
        if strict then for _, t in ipairs(tiles) do if T.w(vf, tostring(t.value)) > inner then return nil end end end
        local rows = floor((n + cols - 1) / cols)
        local th = 2 * pad + lh + 2 + vh
        return { cols = cols, rows = rows, tw = tw, th = th, pad = pad, lf = lf, vf = vf, lh = lh, vh = vh,
                 h = rows * th + (rows - 1) * m.gap }
    end
    -- one row with every value whole; else one row, then two rows (the top one fuller), then three, then a column
    if tiles then
        for _, tr in ipairs(tries) do
            local p = plan(n, tr[1], tr[2], true)
            if p then return p end
        end
    end
    for _, cols in ipairs({ n, floor((n + 1) / 2), floor((n + 2) / 3), 1 }) do
        for _, tr in ipairs(tries) do
            local p = plan(cols, tr[1], tr[2])
            if p then return p end
        end
    end
    local p = { cols = 1, rows = n, tw = W, pad = 4, lf = T.font("Small"), vf = T.font("Small") }
    p.lh, p.vh = T.h(p.lf), T.h(p.vf)
    p.th = 8 + p.lh + 2 + p.vh
    p.h = n * p.th + (n - 1) * m.gap
    return p
end

-- her trade line: "Reloading at the bench (bench tier 2)", "Sorting"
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
    -- the hover box: the hit's tip, wrapped, kept inside the panel (or the area its tipArea gives, in its coordinates)
    function Pn:drawTip()
        local over = false
        pcall(function() over = self:isMouseOver() end)
        if not over then return end
        local mx, my = 0, 0
        pcall(function() mx, my = self:getMouseX(), self:getMouseY() end)
        local h = self:hitAt(mx, my)
        local m = (self.met and self:met()) or (self.win and self.win.m)
        if not (h and h.tip and m) then return end
        local ax, ay, aw, ah = 0, 0, self.width, self.height
        if self.tipArea then ax, ay, aw, ah = self:tipArea() end
        if self.tipFor ~= h then
            local maxW = math.max(40, math.min(aw - 2 * m.bp - 2, math.max(T.w(m.F, string.rep("w", 40)), floor(aw * 0.5))))
            local lines = T.wrap(m.F, h.tip, maxW, math.max(1, floor((ah - 2 * m.bp) / m.fh)))
            local w = 0
            for _, l in ipairs(lines) do w = math.max(w, T.w(m.F, l)) end
            self.tipFor, self.tipLines, self.tipW = h, lines, w + 2 * m.bp
        end
        local lines, w = self.tipLines, self.tipW
        local hh = #lines * m.fh + 2 * m.bp
        local x = clamp(mx + 14, ax, math.max(ax, ax + aw - w))
        local y = my + m.fh + 4
        if y + hh > ay + ah then y = my - hh - 4 end
        y = clamp(y, ay, math.max(ay, ay + ah - hh))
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
        local tiles = win.tileList or UI.tiles(win.data or {})
        local p = UI.tilePlan(m, self.width, tiles)
        for i, t in ipairs(tiles) do
            local col = (i - 1) % p.cols
            local row = floor((i - 1) / p.cols)
            local x = col * (p.tw + m.gap)
            local y = row * (p.th + m.gap)
            local inner = p.tw - 2 * p.pad
            self:fill(x, y, p.tw, p.th, C.tile, 0.9)
            self:line(x, y, p.tw, p.th, C.line, 0.7)
            self:text(T.fit(p.lf, t.label, inner), x + p.pad, y + p.pad, C.dim, p.lf)
            -- a long value: smaller text first, then the name cut and its days kept
            local vf = p.vf
            local vs = T.fit(vf, t.value, inner)
            for _, k in ipairs({ DOWN[m.key], "Small" }) do
                local f = T.font(k)
                if vs ~= t.value and T.h(f) < T.h(vf) then vf, vs = f, T.fit(f, t.value, inner) end
            end
            for _, alt in ipairs({ t.short, t.shorter }) do
                if vs ~= t.value and T.fit(vf, alt, inner) == alt then vs = alt; break end
            end
            if vs ~= t.value and t.keep and T.w(vf, t.keep) <= inner * 0.6 then
                vs = T.fit(vf, t.name, inner - T.w(vf, t.keep)) .. t.keep
            end
            self:text(vs, x + p.pad, y + p.pad + p.lh + 2 + (p.vh - T.h(vf)), t.col, vf)
            self:hit(x, y, p.tw, p.th, "tile", t, (vs ~= t.value) and (t.value .. ". " .. t.tip) or t.tip)
        end
    end
    return Hd
end

-- ---------- the tab strip ----------
UI.TABS = { { key = "crew", label = "Crew" }, { key = "production", label = "Production" }, { key = "stock", label = "Stock" } }
-- a short hint beside the tabs (a shorter one when it does not fit); the whole sentence is its hover
UI.TAB_HINT = { crew = "Click a card for details.", production = "Amber holds a chain up.", stock = "Soonest to run out first." }
UI.TAB_HINT_SHORT = { crew = "Pick a card.", production = "Amber: held up.", stock = "Soonest first." }
UI.TAB_TIP = {
    crew = "Click a card for details. Assign changes the job; the standing order is what gets kept in stock.",
    production = "Loot comes in on the left, goods go out on the right. Amber holds a chain up; click a chain to fold it.",
    stock = "Everything the crew make or use, soonest to run out first. Net is made minus used, a day.",
}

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
        local hf = win.tabF or m.H
        local ty = floor((self.height - T.h(hf)) / 2)
        for _, t in ipairs(UI.TABS) do
            local b = self:badge(t.key)
            local bw = b and (T.w(m.F, b.n) + 2 * m.bp) or 0
            local w = T.w(hf, t.label) + 2 * m.pad + (b and (bw + m.gap) or 0)
            local on = win.tab == t.key
            self:fill(x, 0, w, self.height, on and C.tabOn or C.tab, 0.92)
            self:line(x, 0, w, self.height, on and C.selLine or C.line, 0.8)
            self:text(t.label, x + m.pad, ty, on and C.white or C.text, hf)
            if b then
                local bx = x + m.pad + T.w(hf, t.label) + m.gap
                local by = floor((self.height - m.fh) / 2)
                self:fill(bx, by - 1, bw, m.fh + 2, b.col, 0.95)
                self:text(b.n, bx + m.bp, by, C.white, m.F)
            end
            self:hit(x, 0, w, self.height, "tab", t.key)
            x = x + w + m.gap
        end
        -- the hint, whole or not at all (the short one when the other does not fit); none on an empty crew tab
        local hx = x + m.pad
        local hint = UI.TAB_HINT[win.tab] or ""
        if win.tab == "crew" and #((win.data or {}).rows or {}) == 0 then hint = "" end
        if win.tab == "production" and not self:badge("production") then hint = "" end
        if T.w(m.F, hint) > self.width - hx then hint = UI.TAB_HINT_SHORT[win.tab] or "" end
        if hint ~= "" and T.w(m.F, hint) <= self.width - hx then
            self:text(hint, hx, floor((self.height - m.fh) / 2), C.dim, m.F)
            self:hit(hx, 0, self.width - hx, self.height, "hint", nil, UI.TAB_TIP[win.tab])
        end
    end
    function Tb:onHit(h)
        if h.kind == "tab" then self.win:showTab(h.data) end
    end
    -- its hover box may hang below the strip, over the tab's content, as wide as the window: the strip is the window's
    -- last panel, so it draws on top, and the hint's long tip shows whole on a few lines
    function Tb:tipArea()
        local win = self.win
        local P = win.m.pad
        return P - self.x, 0, win.width - 2 * P, math.max(self.height, win.height - self.y - P)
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
            -- one message in the middle of the tab (the window hides the profile panel)
            local mw = math.min(W - 2 * m.pad, T.w(m.F, string.rep("w", 52)))
            local lines = T.wrap(m.F, "No crew yet. Recruit survivors with NPC Crew: each one shows here as a card, and you"
                .. " give them their jobs here.", mw, math.max(1, floor((H - 2 * m.pad) / m.fh)))
            local y = math.max(0, floor((H - #lines * m.fh) / 2))
            for i, l in ipairs(lines) do self:text(l, floor((W - T.w(m.F, l)) / 2), y + (i - 1) * m.fh, C.dim, m.F) end
            self.fit, self.first, self.total = 1, 1, 0
            return
        end
        local P, G = m.pad, m.gap
        local cw = W - m.sb - G
        local d = 2 * m.fh + G
        local tx = P + d + P
        local tw = cw - tx - P
        -- wide: name and chip on one line, the status (two lines) under them beside the avatar.
        -- narrow: the avatar beside the name and the chip; the status under both, the full card wide.
        local two = tw >= T.w(m.F, string.rep("W", 15)) + G + T.w(m.F, "Wwww...") + 2 * m.bp
        local inner = two and (3 * m.fh + 2 * G) or (4 * m.fh + 3 * G)
        local ch = math.max(d, inner) + 2 * P
        local step = ch + G
        local fit = math.max(1, floor((H + G) / step))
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
        local P, G = m.pad, m.gap
        local info = (win.info and win.info[r.uid]) or {}
        local sel = win.sel == r.uid
        self:fill(x, y, w, h, sel and C.cardSel or C.card, 0.92)
        self:line(x, y, w, h, sel and C.selLine or C.line, sel and 1 or 0.6)
        local chip = info.chip or ""
        local ty = y + P
        local nameS
        if self.two then
            D.avatar(self, x + P, y + floor((h - d) / 2), d, r.name, m.F, r.away)
            -- the name first (about 15 letters), then the chip's whole word, then the rest of the name
            local chipFull = (chip ~= "") and (T.w(m.F, chip) + 2 * m.bp) or 0
            local nameMin = math.min(T.w(m.F, r.name), T.w(m.F, string.rep("W", 15)))
            local chipW = math.min(chipFull, tw - G - nameMin)
            local nameW = math.min(T.w(m.F, r.name), tw - G - chipW)
            nameS = T.fit(m.F, r.name, nameW)
            self:text(nameS, x + tx, ty, C.white, m.F)
            if chip ~= "" then D.chip(self, x + tx + tw - chipW, ty, chipW, m, chip) end
            ty = ty + m.fh + G
        else
            D.avatar(self, x + P, y + P, d, r.name, m.F, r.away)
            nameS = T.fit(m.F, r.name, tw)
            self:text(nameS, x + tx, ty, C.white, m.F)
            ty = ty + m.fh + G
            if chip ~= "" then D.chip(self, x + tx, ty, math.min(T.w(m.F, chip) + 2 * m.bp, tw), m, chip) end
            ty = ty + m.fh + G
        end
        -- the status: a dot, then up to two lines
        local sx = self.two and (x + tx) or (x + P)
        local sw = self.two and tw or (w - 2 * P)
        local kc = C.kind[info.kind or r.kind] or C.dim
        local dd = math.max(6, floor(m.fh * 0.55))
        D.circle(self, sx, ty + floor((m.fh - dd) / 2), dd, kc, 1)
        local status = info.text or M.cap(r.status)
        local lines = T.wrap(m.F, status, sw - dd - G, 2)
        -- out of range with orders waiting: where they are on one line, the orders on the next (a narrow card keeps
        -- the where whole; the orders are in its hover and the profile)
        local q2 = info.queued and T.w(m.F, status) <= sw - dd - G
        if q2 then lines = { status, T.fit(m.F, info.queued, sw - dd - G) } end
        for i, l in ipairs(lines) do self:text(l, sx + dd + G, ty + (i - 1) * m.fh, (i == 2 and q2) and C.info or kc, m.F) end
        self:hit(x, y, w, h, "member", r.uid, r.name .. " -- " .. chip .. ". " .. status .. "."
            .. (info.queued and (" " .. info.queued .. ".") or "") .. (info.tip and (" " .. info.tip) or ""))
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

    -- while the profile scrolls (self.sc set), everything it draws moves up by the scroll and is cut at the panel's
    -- top and bottom edges: a text or an outline only when whole, a fill or a hit area cut to fit
    local Pn = UI.Panel
    local function cut(self, y, h)
        y = y - self.sc
        local y0, y1 = math.max(0, y), math.min(self.height, y + h)
        return y0, y1 - y0
    end
    function Dt:text(s, x, y, col, font, a)
        if self.sc then
            y = y - self.sc
            if y < 0 or y + T.h(font) > self.height then return end
        end
        Pn.text(self, s, x, y, col, font, a)
    end
    function Dt:fill(x, y, w, h, col, a)
        if self.sc then y, h = cut(self, y, h) end
        Pn.fill(self, x, y, w, h, col, a)
    end
    function Dt:line(x, y, w, h, col, a)
        if self.sc then
            y = y - self.sc
            if y < 0 or y + h > self.height then return end
        end
        Pn.line(self, x, y, w, h, col, a)
    end
    function Dt:hit(x, y, w, h, kind, data, tip)
        if self.sc then y, h = cut(self, y, h) end
        if h > 0 then Pn.hit(self, x, y, w, h, kind, data, tip) end
    end

    function Dt:createWidgets()
        local win = self.win
        local m = win.m
        win.jobBox = ISComboBox:new(0, 0, 10, 10, win, nil)
        win.jobBox.font = m.F
        win.jobBox:initialise()
        self:addChild(win.jobBox)
        win.assignBtn = button(self, "Assign", UI.Window.onAssign, "Same as Give the crew jobs, for this one person: a new trade goes"
            .. " through NPC Crew's profession change, then a free bench (or the parked one), a crate, a standing order and Auto.")
        win.keepEntry = ISTextEntryBox:new("", 0, 0, 10, 10)
        win.keepEntry.font = m.F
        win.keepEntry:initialise(); win.keepEntry:instantiate()
        pcall(function() win.keepEntry:setOnlyNumbers(true) end)
        win.keepEntry.tooltip = "Keep this many in base storage; work stops when the shelves hold it."
        self:addChild(win.keepEntry)
        win.keepBtn = button(self, "Set keep", UI.Window.onKeep, "Keep the number in the box in stock for the picked line.")
        win.upBtn = button(self, "Up", UI.Window.onUp, "The first line below its target gets made first (work lines take turns).")
        win.downBtn = button(self, "Down", UI.Window.onDown, "Moves the picked line down the standing order.")
        win.removeBtn = button(self, "Take out", UI.Window.onRemove, "Takes the picked line out of the standing order.")
        win.removeBtn.backgroundColor = { r = C.redBtn[1], g = C.redBtn[2], b = C.redBtn[3], a = 0.7 }
        win.addBox = ISComboBox:new(0, 0, 10, 10, win, nil)
        win.addBox.font = m.F
        win.addBox:initialise()
        self:addChild(win.addBox)
        win.addBtn = button(self, "Add line", UI.Window.onAdd, "Adds the picked line with its usual keep target (work lines first).")
        -- a refusal's next step (63's OPEN action: "Draw a forest area" and the like), right under the job row
        win.fixBtn = button(self, "Set it up", UI.Window.onFix, "Opens NPC Crew's own tool or window for it.")
        win.fixBtn.backgroundColor = { r = C.on[1], g = C.on[2], b = C.on[3], a = 0.85 }
        self.widgets = { win.jobBox, win.assignBtn, win.keepEntry, win.keepBtn, win.upBtn, win.downBtn, win.removeBtn,
                         win.addBox, win.addBtn, win.fixBtn }
    end

    -- how much of her profile shows: the fullest first, then less until her standing order has room (short window or
    -- big text). Name, status, skill and wellbeing, made today, rare finds, the job row and the order controls always
    -- show. own: the picked line and the last answer on lines of their own (else they share one).
    local LEVELS = {
        { trade = true, split = true, needs = true, words = true, short = true, made2 = true, own = true, rows = 3 },
        { trade = true, split = true, needs = true, short = true, made2 = true, own = true, rows = 3 },
        { needs = true, short = true, made2 = true, own = true, rows = 3 },
        { needs = true, made2 = true, rows = 2 },
        { needs = true, rows = 2 },
        { rows = 2 },
    }
    UI.DETAIL_LEVELS = LEVELS

    local function madeText(r)
        return (#(r and r.today or {}) > 0) and M.madeText(r.today) or "nothing yet today"
    end

    -- the profile's own text size: the window's, or smaller when even the leanest profile would not fit (big fonts in a
    -- small window). Set by layout(); every part of the profile draws with it, so every box and button stays clickable.
    function Dt:met() return self.dm or self.win.m end

    -- the button under the job row: a refusal's next step (with the last answer), else what a "needs you" status
    -- needs (Find a bench, Turn work days on). Returns the step, the words beside it and their colour, or nil.
    function UI.fixNow(win)
        if win.fix and win.msg then return win.fix, win.msg, C.bad end
        local r = win.selRow
        if r and not win.msg and type(r.fix) == "table" and type(r.fix.run) == "function" then
            return r.fix, M.cap(r.status), C.warn
        end
        return nil
    end

    -- the fullest level that fits at text size m: its sizes, and whether the panel holds it (height, and the order and
    -- job rows across with the short button titles)
    local function plan(self, m, W, H)
        local win = self.win
        local P, G = m.pad, m.gap
        local rowH = m.fh + 2 * m.bp
        local line = m.fh + G
        local tight = m.fh + 2
        local r = win.selRow
        local nLines = #(win.planRows or {})
        local lab = math.max(T.w(m.F, "Made today"), T.w(m.F, "Short of"), T.w(m.F, "Rare finds"), T.w(m.F, "Last seen")) + 2 * G
        local made2 = r ~= nil and T.w(m.F, madeText(r)) > W - 2 * P - lab
        -- a refusal's reason and its button: one row, or the reason on lines of its own above the button when narrow
        local fixA, fixM, fixC = UI.fixNow(win)
        local fixRow = fixA ~= nil
        local fixW, fixLines, fixH = 0, 0, 0
        if fixRow then
            fixW = math.min(T.w(m.F, fixA.label or "Set it up") + 2 * m.pad, W - 2 * P)
            if T.w(m.F, fixM) > W - 2 * P - fixW - G then fixLines = #T.wrap(m.F, fixM, W - 2 * P, 2) end
            fixH = m.btnH + G + fixLines * line
        end
        -- out of range: what they last did, and the orders waiting for them, on lines of their own
        local info = r and win.info and win.info[r.uid] or {}
        local awayN = (r and r.away) and 2 or 0
        local L
        for i, lv in ipairs(LEVELS) do
            L = { level = i, needs = lv.needs, words = lv.words, trade = lv.trade, split = lv.split, short = lv.short,
                  own = lv.own, made2 = lv.made2 and made2 }
            local beside = (lv.trade and 1 or 0) + 1 + (lv.split and 2 or 1) + (lv.needs and 1 or 0) + (lv.words and 1 or 0)
            L.lines = m.lh + G + beside * line
            L.S = clamp(math.min(L.lines - G, floor(W * 0.3)), m.lh * 2, 240)
            L.top = math.max(L.S, L.lines - G)
            L.infoN = (L.made2 and 2 or 1) + (lv.short and 1 or 0) + 1 + awayN
            L.queued = info.queued
            L.fixRow, L.fixW, L.fixLines, L.fixH, L.fixA, L.fixM, L.fixC = fixRow, fixW, fixLines, fixH, fixA, fixM, fixC
            L.msgOwn = lv.own and win.msg ~= nil and not fixRow
            local listMin = math.max(1, math.min(nLines, lv.rows)) * rowH
            L.below = G + m.btnH + G + line + m.btnH + (L.msgOwn and (G + line) or 0) + P
            L.need = P + L.top + G + L.infoN * tight + G + m.btnH + G + fixH + line + listMin + L.below
            if L.need <= H then break end
        end
        L.rowH, L.line, L.tight, L.lab = rowH, line, tight, lab
        L.rowLab = math.max(T.w(m.F, "Job"), T.w(m.F, "Add"), T.w(m.F, "Keep")) + 2 * G
        L.entryW = T.w(m.F, "99999") + 2 * m.pad
        local across = L.rowLab + L.entryW + 4 * G
        for _, t in ipairs({ "Set", "Up", "Down", "Out" }) do across = across + T.w(m.F, t) + 2 * m.pad end
        L.aw = math.max(T.w(m.F, "Assign"), T.w(m.F, "Add line")) + 2 * m.pad
        local comboW = W - 2 * P - L.rowLab - L.aw - G
        L.fits = L.need <= H and across <= W - 2 * P and comboW >= T.w(m.F, "Trade: wwww") + 2 * m.pad
        -- too wide even with the short titles: Up, Down and Out on a row of their own under the box and Set
        L.rows2 = across > W - 2 * P
        return L
    end

    -- the text sizes the profile may use: the window's, then a size down, then Small (its name a size above it)
    local function sizes(m)
        local out = { m }
        for _, k in ipairs({ DOWN[m.key], "Small" }) do
            if k ~= out[#out].key then
                local s = UI.metrics(k)
                s.L = T.font(NEXT[k]); s.lh = T.h(s.L)
                out[#out + 1] = s
            end
        end
        return out
    end

    -- where everything goes, from the panel size, the fonts and the member's data (how many order lines, a message, how long
    -- "made today" is). Called on every build; it also places the boxes and buttons.
    function Dt:layout()
        local win = self.win
        local W, H = self.width, self.height
        local L, m
        for _, mm in ipairs(sizes(win.m)) do
            m = mm
            L = plan(self, m, W, H)
            if L.fits then break end
        end
        -- not even Small fits (a big font scale in a small window): the leanest profile at Small scrolls, with a bar on
        -- the right, so every box and button can still be reached
        if not L.fits then
            W = W - m.sb - m.gap
            L = plan(self, m, W, -1)
            L.scroll = true
            if L.rows2 then L.below, L.need = L.below + m.btnH + m.gap, L.need + m.btnH + m.gap end
        else
            L.rows2 = false
        end
        L.W, L.VH = W, L.scroll and L.need or H
        self.sc = L.scroll and clamp(self.sc or 0, 0, math.max(0, L.VH - H)) or nil
        self.dm = m
        for _, wd in ipairs(self.widgets or {}) do
            if wd.font ~= m.F then
                wd.font = m.F
                if wd.setFont then pcall(wd.setFont, wd, m.F) end
            end
        end
        local P, G = m.pad, m.gap
        local rowH, line, tight = L.rowH, L.line, L.tight
        local nLines = #(win.planRows or {})
        local VH = L.VH
        L.infoY = P + L.top + G
        L.jobY = L.infoY + L.infoN * tight + G
        L.fixY = L.jobY + m.btnH + G
        L.titleY = L.fixY + (L.fixH or 0)
        L.listY = L.titleY + line
        -- the order list: only her lines (scrolling when there are more than fit), then the Add row right under them
        L.fit = math.max(1, floor((VH - L.below - L.listY) / rowH))
        L.shown = math.max(1, math.min(nLines, L.fit))
        L.listH = L.shown * rowH
        L.addY = L.listY + L.listH + G
        L.selY = L.addY + m.btnH + G
        L.keepY = L.selY + line
        local keep2 = L.rows2 and (m.btnH + G) or 0
        L.msgY = L.msgOwn and (L.keepY + keep2 + m.btnH + G) or L.selY
        -- the row labels (Job, Add, Keep) and the widgets (moved up by the scroll; one scrolled out of view is hidden)
        local sc, on = self.sc or 0, win.selRow ~= nil
        local function put(el, x, y, w, h)
            set(el, x, y - sc, w, h)
            el:setVisible(on and y - sc >= 0 and y - sc + h <= H)
        end
        local function bw(b) return T.w(m.F, b.title) + 2 * m.pad end
        local x = P + L.rowLab
        local entryW = L.entryW
        win.keepBtn:setTitle("Set keep"); win.removeBtn:setTitle("Take out")
        local need = L.rowLab + entryW + bw(win.keepBtn) + bw(win.upBtn) + bw(win.downBtn) + bw(win.removeBtn) + 4 * G
        if need > W - 2 * P then win.keepBtn:setTitle("Set"); win.removeBtn:setTitle("Out") end
        put(win.keepEntry, x, L.keepY, entryW, m.btnH); x = x + entryW + G
        local ky = L.keepY
        for i, b in ipairs({ win.keepBtn, win.upBtn, win.downBtn, win.removeBtn }) do
            if i == 2 and L.rows2 then x, ky = P + L.rowLab, ky + m.btnH + G end
            local w = bw(b)
            put(b, x, ky, w, m.btnH)
            x = x + w + G
        end
        local aw = L.aw
        local comboX = P + L.rowLab
        local comboW = W - P - aw - G - comboX
        put(win.jobBox, comboX, L.jobY, comboW, m.btnH)
        put(win.assignBtn, W - P - aw, L.jobY, aw, m.btnH)
        put(win.addBox, comboX, L.addY, comboW, m.btnH)
        put(win.addBtn, W - P - aw, L.addY, aw, m.btnH)
        if L.fixRow then
            win.fixBtn:setTitle(L.fixA.label or "Set it up")
            win.fixBtn.tooltip = L.fixA.tip
            if L.fixLines > 0 then put(win.fixBtn, P, L.fixY + L.fixLines * line, L.fixW, m.btnH)
            else put(win.fixBtn, W - P - L.fixW, L.fixY, L.fixW, m.btnH) end
        else
            win.fixBtn:setVisible(false)
        end
        self.lay = L
        return L
    end

    -- a labelled info line: the label on the common left edge, the value (one or more lines) cut to fit, its tip when cut
    function Dt:infoLine(y, label, value, col, tip, maxLines)
        local win = self.win
        local m = self:met()
        local L = self.lay
        local P = m.pad
        self:text(label, P, y, C.dim, m.F)
        local x = P + L.lab
        local avail = L.W - P - x
        local lines = T.wrap(m.F, value, avail, maxLines or 1)
        for i, l in ipairs(lines) do self:text(l, x, y + (i - 1) * m.fh, col, m.F) end
        local cut = table.concat(lines, " ") ~= value
        if cut or tip then self:hit(P, y, L.W - 2 * P, #lines * m.fh, "info", nil, tip or value) end
        return math.max(1, #lines)
    end

    local NEEDS = { { "Fed", "hunger" }, { "Water", "thirst" }, { "Rest", "fatigue" }, { "Fun", "boredom" }, { "Clean", "hygiene" } }

    function Dt:build()
        self:begin()
        self.avatarOps, self.port = {}, nil
        local win = self.win
        local m = win.m
        local r = win.selRow
        for _, wd in ipairs(self.widgets or {}) do wd:setVisible(r ~= nil) end
        local P, G = m.pad, m.gap
        local W = self.width
        if not r then
            local lines = T.wrap(m.F, "Pick someone on the left.", W - 2 * P, 2)
            for i, l in ipairs(lines) do self:text(l, P, P + (i - 1) * m.fh, C.dim, m.F) end
            return
        end
        local L = self:layout()
        m = self:met()
        P, G, W = m.pad, m.gap, L.W
        local info = (win.info and win.info[r.uid]) or {}
        -- the portrait frame; the initials badge (the card's style) is drawn whenever the 3D picture is not, and while
        -- the profile scrolls (the 3D picture cannot be cut at the panel's edge)
        local S = L.S
        if L.scroll and not self.flat then UI.portraitHide(self) elseif self.flat and not L.scroll then UI.portraitClaim(self, "tab") end
        self.flat = L.scroll
        self.port = { x = P, y = P - (self.sc or 0), s = S, flat = L.scroll }
        self:line(P - 1, P - 1, S + 2, S + 2, C.line, 0.9)
        local keep = self.ops
        self.ops = {}
        self:fill(P, P, S, S, C.black, 0.6)
        local ad = floor(S * 0.62)
        D.avatar(self, P + floor((S - ad) / 2), P + floor((S - ad) / 2) - (r.away and floor(m.fh / 2) or 0), ad, r.name, m.L, r.away)
        if r.away then
            local aw = T.w(m.F, "out of range") <= S - 4 and "out of range" or "away"
            if T.w(m.F, aw) <= S - 4 then self:text(aw, P + floor((S - T.w(m.F, aw)) / 2), P + S - m.fh - 2, C.dim, m.F) end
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
        if stS ~= st or info.tip then self:hit(x0, y, cw, m.fh, "status", nil, st .. (info.tip and (". " .. info.tip) or "")) end
        y = y + m.fh + G
        -- skill and wellbeing: a bar each (or on one line when the window is short)
        local lv = tonumber(r.skill)
        local skillTip = lv and ("Trade skill grows one level after level x 2 days of work. "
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
            local sw = T.w(m.F, "Skill 10") + 2 * G
            self:text(T.fit(m.F, skillLab, sw - 2 * G), x0, y, C.text, m.F)
            if skillTip then self:hit(x0, y, sw, m.fh, "bar", nil, skillTip) end
            local labW = T.w(m.F, "Wellbeing 120%") + G
            if cw - sw - labW >= 40 then
                barAt(x0 + sw, cw - sw, wbLab, labW, r.wellbeing or 0, r.wellbeing and wbCol(r.wellbeing) or C.dim, nil, wbTip)
            else
                -- no room for a bar: the words, in the bar's colour
                self:text(T.fit(m.F, wbLab, cw - sw), x0 + sw, y, r.wellbeing and wbCol(r.wellbeing) or C.dim, m.F)
                if wbTip then self:hit(x0 + sw, y, cw - sw, m.fh, "bar", nil, wbTip) end
            end
            y = y + m.fh + G
        end
        -- her five needs: five equal slots, each a word and a small bar (smaller words when the column is narrow)
        if L.needs and type(r.needs) == "table" then
            local slot = floor((cw - 4 * G) / 5)
            local nf, stack = nil, false
            for _, k in ipairs({ m.key, DOWN[m.key], "Small" }) do
                local f = T.font(k)
                if not nf and T.w(f, "Clean") + 4 + 30 <= slot then nf = f end
            end
            if not nf then
                local f = T.font("Small")
                if T.w(f, "Clean") <= slot and m.fh - T.h(f) - 1 >= 4 then nf, stack = f, true
                elseif T.w(f, "Clean") + 4 + 12 <= slot then nf = f end
            end
            for i, nd in ipairs(NEEDS) do
                local gx = x0 + (i - 1) * (slot + G)
                local v = 1 - clamp(tonumber(r.needs[nd[2]]) or 0, 0, 100) / 100
                local bx = gx
                if stack then
                    self:text(nd[1], gx, y, C.dim, nf)
                    D.bar(self, gx, y + T.h(nf) + 1, slot, m.fh - T.h(nf) - 1, v, wbCol(v))
                else
                    if nf then
                        self:text(nd[1], gx, y + floor((m.fh - T.h(nf)) / 2), C.dim, nf)
                        bx = gx + T.w(nf, nd[1]) + 4
                    end
                    D.bar(self, bx, y + 2, gx + slot - bx, m.fh - 3, v, wbCol(v))
                end
                self:hit(gx, y, slot, m.fh, "need", nil, nd[1] .. ": " .. floor(v * 100 + 0.5) .. "%.")
            end
            y = y + m.fh + G
        end
        if L.words then
            local why = (r.why ~= nil and r.why ~= "") and r.why or "-"
            local s = T.fit(m.F, why, cw)
            self:text(s, x0, y, C.dim, m.F)
            if s ~= why then self:hit(x0, y, cw, m.fh, "why", nil, why) end
        end
        -- made today, short of, rare finds: labels on one left edge, values on another
        y = L.infoY
        local made = madeText(r)
        local n = self:infoLine(y, "Made today", made, #(r.today or {}) > 0 and C.text or C.dim,
            "Today: " .. made .. ". This week: " .. ((#(r.week or {}) > 0) and M.madeText(r.week, 8) or "nothing") .. ".",
            L.made2 and 2 or 1)
        y = y + (n - 1) * m.fh + L.tight
        if L.short then
            local short = {}
            for _, sh in ipairs(info.short or {}) do short[#short + 1] = sh.why .. " (" .. sh.stage .. ")" end
            self:infoLine(y, "Short of", (#short > 0) and table.concat(short, "; ") or "nothing", (#short > 0) and C.warn or C.dim)
            y = y + L.tight
        end
        local finds = {}
        for _, f in ipairs(info.finds or {}) do finds[#finds + 1] = (f.name or f.label) .. ", " .. M.whenText(f.day, (win.data or {}).today) end
        self:infoLine(y, "Rare finds", (#finds > 0) and table.concat(finds, "; ") or "none yet", (#finds > 0) and C.gold or C.dim,
            (#finds > 0) and ("Rare finds on runs: " .. table.concat(finds, "; ") .. ".") or nil)
        -- out of range: the last status seen while they were loaded, and the orders waiting for them
        if r.away then
            y = y + L.tight
            self:infoLine(y, "Last seen", info.last or "not seen yet", info.last and C.text or C.dim)
            y = y + L.tight
            self:infoLine(y, "Queued", info.queued and info.queued:gsub("^Queued: ", "") or "nothing", info.queued and C.info or C.dim,
                "Assign, Set keep and the order buttons wait here and go out when they are back in range.")
        end
        -- the row labels
        self:text("Job", P, L.jobY + floor((m.btnH - m.fh) / 2), C.dim, m.F)
        self:text("Add", P, L.addY + floor((m.btnH - m.fh) / 2), C.dim, m.F)
        self:text("Keep", P, L.keepY + floor((m.btnH - m.fh) / 2), C.dim, m.F)
        self:hit(P, L.keepY, L.rowLab, m.btnH, "keeplab", nil, "How many of the picked line to keep in base storage.")
        self:orderList()
        -- the picked line
        local pl = win.planRows and win.planSel and win.planRows[win.planSel] or nil
        local sel = pl and UI.lineDetail(pl) or ""
        if not pl and #(win.planRows or {}) > 0 then sel = "Pick a line to change it." end
        if not (win.msg and not L.msgOwn) then
            local ss = T.fit(m.F, sel, W - 2 * P)
            self:text(ss, P, L.selY, pl and C.text or C.dim, m.F)
            if ss ~= sel then self:hit(P, L.selY, W - 2 * P, m.fh, "picked", nil, sel) end
        end
        -- a refusal with a next step: the reason and its button, right under the job row
        if L.fixRow then
            local tip = L.fixM .. (L.fixA.tip and (". " .. L.fixA.tip) or "")
            if L.fixLines > 0 then
                for i, s in ipairs(T.wrap(m.F, L.fixM, W - 2 * P, 2)) do self:text(s, P, L.fixY + (i - 1) * L.line, L.fixC, m.F) end
                self:hit(P, L.fixY, W - 2 * P, L.fixLines * L.line, "msg", nil, tip)
            else
                local room = W - 2 * P - L.fixW - G
                self:text(L.fixM, P, L.fixY + floor((m.btnH - m.fh) / 2), L.fixC, m.F)
                self:hit(P, L.fixY, room, m.btnH, "msg", nil, tip)
            end
        end
        -- the last action's answer (on its own line, or over the picked line when the window is short)
        if win.msg and not L.fixRow then
            local s = T.fit(m.F, win.msg, W - 2 * P)
            self:text(s, P, L.msgY, win.msgOk and C.ok or C.bad, m.F)
            if s ~= win.msg then self:hit(P, L.msgY, W - 2 * P, m.fh, "msg", nil, win.msg) end
        end
        -- the profile's own scroll bar (drawn where it is, not moved by the scroll)
        if L.scroll then
            local sc = self.sc
            self.sc = nil
            D.scrollbar(self, self.width - m.sb, 0, m.sb, self.height, sc + 1, self.height, L.VH, "pscroll")
            self.sc = sc
        end
    end

    -- her standing order: a title with the Keep and Have columns, then only the lines she has
    function Dt:orderList()
        local win = self.win
        local m = self:met()
        local L = self.lay
        local P, G = m.pad, m.gap
        local rows = win.planRows or {}
        local W = L.W
        local r = win.selRow
        local scroll = #rows > L.fit
        local lw = W - 2 * P - (scroll and (m.sb + G) or 0)
        local numW = math.max(T.w(m.F, "Keep"), T.w(m.F, "Have"), T.w(m.F, "99999")) + 2 * m.pad
        local cols = (lw - 2 * numW >= T.w(m.F, "1. 5.56x45mm (Marz)") + 2 * m.bp) and 2 or 1
        local nameW = lw - cols * numW
        -- the title row
        local title = "Standing order" .. ((r and r.st) and (" (" .. (r.trade or "") .. ")") or "") .. (win.planWhy and (": " .. win.planWhy) or "")
        if T.w(m.F, title) > nameW - m.bp then title = "Standing order" end
        local full = "Standing order" .. ((r and r.st) and (" (" .. (r.trade or "") .. ")") or "") .. (win.planWhy and (": " .. win.planWhy) or "")
        local tS = T.fit(m.F, title, nameW - m.bp)
        self:text(tS, P, L.titleY, C.white, m.F)
        if tS ~= full then self:hit(P, L.titleY, nameW, m.fh, "title", nil, full) end
        if #rows > 0 then
            self:text("Keep", P + nameW + numW - m.pad - T.w(m.F, "Keep"), L.titleY, C.dim, m.F)
            if cols == 2 then self:text("Have", P + nameW + 2 * numW - m.pad - T.w(m.F, "Have"), L.titleY, C.dim, m.F) end
            self:hit(P + nameW, L.titleY, cols * numW, m.fh, "cols", nil, "Keep: how many to keep in base storage."
                .. " Have: how many there are now.")
        end
        if #rows == 0 then
            self:text(T.fit(m.F, "No lines yet. Add one below.", lw), P, L.listY + m.bp, C.dim, m.F)
            return
        end
        self.orderFit = L.fit
        self.orderFirst = clamp(self.orderFirst or 1, 1, math.max(1, #rows - L.fit + 1))
        local y = L.listY
        for i = self.orderFirst, math.min(#rows, self.orderFirst + L.shown - 1) do
            local l = rows[i]
            local sel = win.planSel == i
            self:fill(P, y, lw, L.rowH, sel and C.cardSel or ((i % 2 == 0) and C.zebra or C.card), 0.9)
            if sel then self:line(P, y, lw, L.rowH, C.selLine, 1) end
            local ty = y + m.bp
            local bad = l.missing or l.tierOk == false
            local name = i .. ". " .. l.name
            local ns = T.fit(m.F, name, nameW - 2 * m.bp)
            self:text(ns, P + m.bp, ty, bad and C.bad or C.white, m.F)
            local k = T.num(l.target)
            self:text(k, P + nameW + numW - m.pad - T.w(m.F, k), ty, C.text, m.F)
            if cols == 2 then
                local hv = l.have and T.num(l.have) or "-"
                local low = l.have and l.target and l.have < l.target
                self:text(hv, P + nameW + 2 * numW - m.pad - T.w(m.F, hv), ty, low and C.warn or C.text, m.F)
            end
            self:hit(P, y, lw, L.rowH, "line", i, UI.lineDetail(l))
            y = y + L.rowH
        end
        if scroll then D.scrollbar(self, W - P - m.sb, L.listY, m.sb, L.listH, self.orderFirst, L.shown, #rows) end
    end

    function Dt:renderExtra()
        local p = self.port
        if not p then return end
        local win = self.win
        local shown = false
        if win.selZ and not win.closed and not p.flat then shown = UI.portraitShow(self, win.selZ, p.x, p.y, p.s, p.s) end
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
            self.orderFirst = self:scrollClick(h, y + (self.sc or 0), self.orderFirst or 1, self.orderFit or 1, #(win.planRows or {}))
            self:build()
        elseif h.kind == "pscroll" and self.lay then
            self.sc = self:scrollClick(h, y, (self.sc or 0) + 1, self.height, self.lay.VH) - 1
            self:build()
        end
    end

    -- the wheel over the order list scrolls its lines; anywhere else it scrolls the profile when it scrolls
    function Dt:onWheel(dir, my)
        local L = self.lay
        if not L then return end
        local vy = my + (self.sc or 0)
        local n = #(self.win.planRows or {})
        if vy >= L.listY and vy < L.listY + L.listH and n > (self.orderFit or 1) then
            self.orderFirst = clamp((self.orderFirst or 1) + dir, 1, math.max(1, n - (self.orderFit or 1) + 1))
        elseif L.scroll then
            self.sc = clamp((self.sc or 0) + dir * 2 * L.line, 0, math.max(0, L.VH - self.height))
        else
            return
        end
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
        s = s .. ((l.uses and l.uses ~= "") and ("uses " .. l.uses) or "materials from the crate")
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

    -- "Bring back": equal cards of what to loot, at most maxRows rows (the rest in a "+N more" card)
    function Pd:bringBack(x, y, w, maxRows, d)
        local win = self.win
        local m = win.m
        local G = m.gap
        local build = false
        for _, it in ipairs(d.wanted or {}) do if it.build then build = true end end
        local title = build and "Bring back or build (boosts output)" or "Bring back (boosts output)"
        self:text(T.fit(m.H, title, w), x, y, C.white, m.H)
        local sub = "The crew still work without it."
        local tx = x + T.w(m.H, title) + 2 * G
        if tx + T.w(m.F, sub) <= x + w then self:text(sub, tx, y + floor((m.hh - m.fh) / 2), C.dim, m.F) end
        local cy = y + m.hh + G
        local list = d.wanted or {}
        if #list == 0 then
            local s = (d.mode == "on") and "Nothing needed from outside right now." or "Shown when the chains are on."
            self:text(T.fit(m.F, s, w), x, cy, C.dim, m.F)
            return m.hh + G + m.fh
        end
        local ch = 2 * m.fh + 2 + 2 * m.bp
        local stripe = math.max(3, floor(m.bp))
        -- one width for every card: as many columns as fit a card of about 16 letters, never wider than 30
        local minW = T.w(m.F, string.rep("w", 16)) + 2 * m.bp + stripe
        local maxW = T.w(m.F, string.rep("w", 30)) + 2 * m.bp + stripe
        local cols = math.max(1, floor((w + G) / (minW + G)))
        local slots = cols * maxRows
        local showN = (#list <= slots) and #list or (slots - 1)
        local rest = #list - showN
        local used = showN + (rest > 0 and 1 or 0)
        local perRow = math.min(cols, used)
        local cw = math.min(maxW, floor((w - (cols - 1) * G) / cols))
        local rows = floor((used + cols - 1) / cols)
        for i = 1, showN do
            local it = list[i]
            local px = x + ((i - 1) % cols) * (cw + G)
            local py = cy + floor((i - 1) / cols) * (ch + G)
            local uc = urgCol(it.urgency)
            self:fill(px, py, cw, ch, C.card, 0.95)
            self:line(px, py, cw, ch, uc, 0.85)
            self:fill(px, py, stripe, ch, uc, 0.95)
            local inner = cw - stripe - 2 * m.bp
            self:text(T.fit(m.F, it.name or it.label, inner), px + stripe + m.bp, py + m.bp, C.white, m.F)
            if it.examples then self:text(T.fit(m.F, it.examples, inner), px + stripe + m.bp, py + m.bp + m.fh + 2, C.dim, m.F) end
            self:hit(px, py, cw, ch, "want", it, (it.tip or (it.label .. (it.examples and (": " .. it.examples) or "")))
                .. (it.feeds and (". Feeds " .. it.feeds) or "") .. ".")
        end
        if rest > 0 then
            local i = showN + 1
            local px = x + ((i - 1) % cols) * (cw + G)
            local py = cy + floor((i - 1) / cols) * (ch + G)
            local s = "+" .. rest .. " more"
            self:fill(px, py, cw, ch, C.card, 0.95)
            self:line(px, py, cw, ch, C.line, 0.85)
            self:text(T.fit(m.F, s, cw - 2 * m.bp), px + m.bp, py + m.bp, C.text, m.F)
            local names = {}
            for k = showN + 1, #list do names[#names + 1] = list[k].name or list[k].label end
            self:text(T.fit(m.F, table.concat(names, ", "), cw - 2 * m.bp), px + m.bp, py + m.bp + m.fh + 2, C.dim, m.F)
            self:hit(px, py, cw, ch, "more", nil, "Also: " .. table.concat(names, ", ") .. ".")
        end
        self.wantCols, self.wantW = perRow, cw
        return m.hh + G + rows * ch + (rows - 1) * G
    end

    -- "Rare finds": the last few things the crew brought back from their runs, each with when it came in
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
            for _, f in ipairs(list) do all[#all + 1] = f.label .. " (" .. M.whenText(f.day, d.today) .. ", " .. f.worker .. ")" end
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
            D.diamond(self, x, ly + floor((m.fh - dd) / 2), dd, C.gold, 0.8)
            local tx = x + dd + G
            local avail = x + w - tx
            -- the find, then when right after it, then who (when there is room)
            local ww = T.w(m.F, when)
            local nameAvail = avail - ((ww > 0) and (ww + G) or 0)
            if nameAvail < T.w(m.F, "Wwwwwww") then nameAvail, ww = avail, 0 end
            local fs = T.fit(m.F, f.name or f.label, nameAvail)
            self:text(fs, tx, ly, C.gold, m.F)
            local ex = tx + T.w(m.F, fs) + G
            if ww > 0 then
                self:text(when, ex, ly, C.text, m.F)
                ex = ex + ww + G
                local who = "by " .. f.worker
                if ex + T.w(m.F, who) <= x + w then self:text(who, ex, ly, C.dim, m.F) end
            end
            self:hit(x, ly, w, m.fh, "find", f, f.label .. " (" .. when .. "), brought back by " .. f.worker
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

    -- a chain header's words: its name, then how it is doing ("Held up at Gunpowder" / "Running: ...")
    function Pd:headWords(c, open)
        local bn = c.bottleneck
        local summary, scol
        if bn then
            summary, scol = "Held up at " .. (bn.name or bn.label), C.warn
        else
            local last = c.stages[#c.stages]
            summary = (#c.stages == 0) and "no stages"
                or ("Running: " .. (last and ((last.name or last.label) .. " " .. T.signed(last.madePerDay) .. " a day") or ""))
            scol = C.ok
        end
        if not open then summary = summary .. " (" .. #c.stages .. " stages)" end
        return summary, scol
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
            local s = (d.mode == "error") and "The production chains can't be shown right now. Below: what each trade makes"
                .. " from its daily work points." or "Production chains are off. Below: what each trade makes from"
                .. " its daily work points."
            local lines = T.wrap(m.F, s, W, 2)
            blocks[#blocks + 1] = { h = #lines * m.fh + G, draw = function(p, y)
                for i, l in ipairs(lines) do p:text(l, 0, y + (i - 1) * m.fh, C.dim, m.F) end
            end }
        end
        if #chains == 0 then
            local s = (d.mode == "on") and "No production chains yet." or "Nothing made yet. Give the crew trades (Crew tab, Assign)."
            blocks[#blocks + 1] = { h = m.fh + G, draw = function(p, y) p:text(T.fit(m.F, s, W), 0, y, C.dim, m.F) end }
        end
        -- stage cards: as many in a row as fit, the same width in every row; five lines (name, stock or who, a day,
        -- and the reason over two lines)
        local aw = math.max(14, m.fh)
        local minCard = T.w(m.F, "Wwwwwwwwwwwww") + 2 * m.bp
        local cardH = 3 + 2 * m.bp + 5 * (m.fh + 2) - 2
        -- a lead slot, then nFit cards each with an arrow slot after it; every chain uses the same card width
        local nFit = math.max(1, floor((W - aw) / (minCard + aw)))
        local cw = floor((W - (nFit + 1) * aw) / nFit)
        local small = self.height < 24 * m.fh
        local hh = m.hh + 2 * m.bp
        local bs = m.hh - 2
        local lx = m.bp + bs + G
        for ci, c in ipairs(chains) do
            local open = self:expanded(c, ci)
            local summary, scol = self:headWords(c, open)
            -- the name gets the header first; the summary goes beside it when it fits whole, else (open) it leads
            -- the lines under the header, or (folded) it is cut with "..."
            local avail = W - lx - m.bp
            local lw, sw = T.w(m.H, c.label), T.w(m.F, summary)
            local nameS, sumS, lead = c.label, summary, nil
            if lw + 2 * G + sw > avail then
                if open then
                    nameS, sumS, lead = T.fit(m.H, c.label, avail), "", summary
                else
                    nameS = T.fit(m.H, c.label, math.min(lw, math.max(floor(avail * 0.5), avail - sw - 2 * G)))
                    sumS = T.fit(m.F, summary, avail - T.w(m.H, nameS) - 2 * G)
                end
            end
            local adv = nil
            if open then
                local bn = c.bottleneck
                local why = (bn and bn.short) and (M.cap(bn.short) .. ".") or nil
                adv = lead and (lead .. ".") or nil
                if why then adv = adv and (adv .. " " .. why) or why end
                if c.advice then adv = adv and (adv .. " " .. c.advice) or c.advice end
            end
            local maxAdv = ((small and not c.bottleneck) and 1 or 2) + (lead and 1 or 0)
            local advLines = adv and T.wrap(m.F, adv, W - lx, maxAdv) or {}
            local head = { name = nameS, sum = sumS, scol = scol, lead = lead, tip = summary }
            blocks[#blocks + 1] = { h = hh + #advLines * m.fh + G, draw = function(p, y) p:chainHead(c, y, W, hh, open, head, advLines) end }
            if open and #c.stages > 0 then
                local n = math.min(nFit, #c.stages)
                local i = 1
                while i <= #c.stages do
                    local from, to = i, math.min(#c.stages, i + n - 1)
                    blocks[#blocks + 1] = { h = cardH + G, draw = function(p, y)
                        -- a wrapped row starts with an arrow into its first card; a row never ends with an arrow
                        if from > 1 then D.arrow(p, 0, y, aw - 2, cardH, C.dim); p:hit(0, y, aw - 2, cardH, "arrow", from) end
                        for k = from, to do
                            local x = aw + (k - from) * (cw + aw)
                            p:stageCard(c.stages[k], x, y, cw, cardH)
                            if k < to then
                                D.arrow(p, x + cw + 1, y, aw - 2, cardH, C.dim)
                                p:hit(x + cw + 1, y, aw - 2, cardH, "arrow", k + 1)
                            end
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

    function Pd:chainHead(c, y, W, hh, open, head, advLines)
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
        self:text(head.name, lx, y + floor((hh - m.hh) / 2), C.white, m.H)
        if head.sum ~= "" then
            local sw = T.w(m.F, head.sum)
            self:text(head.sum, W - m.bp - sw, y + floor((hh - m.fh) / 2), head.scol, m.F)
        end
        self:hit(0, y, W, hh, "chain", c.key, (open and "Click to fold. " or "Click to unfold. ") .. c.label .. ": " .. head.tip
            .. ((bn and bn.short) and (": " .. bn.short) or "") .. (c.advice and (". " .. c.advice) or ""))
        for i, l in ipairs(advLines) do
            local col = (i == 1 and head.lead) and C.warn or C.dim
            self:text(l, lx, y + hh + (i - 1) * m.fh + 1, col, m.F)
        end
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
        local nm = s.name or s.label
        local uses = nm:find("%(uses%)%s*$") ~= nil
        if T.w(m.F, nm) > inner then nm = nm:gsub("%s*%(.-%)%s*$", "") end
        self:text(T.fit(m.F, nm, inner), tx, ly, bn and C.warn or C.white, m.F)
        ly = ly + step
        -- what it is: stock (by the use for a drainable), its stations, or who works it
        local l2, c2
        if s.kind == "station" then
            if s.stations and s.stations.count > 0 then l2, c2 = floor(s.stations.count) .. " x " .. s.stations.label, C.text
            else l2, c2 = "none built", C.bad end
        elseif s.kind == "work" then
            if #s.workers > 0 then l2, c2 = UI.namesText(s.workers, m, inner), C.text else l2, c2 = "no one on it", C.warn end
        else
            l2, c2 = "in stock " .. (s.stock and (T.num(s.stock) .. (uses and " uses" or "")) or "-"), s.stock and C.text or C.dim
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
        -- why it is short (over two lines), or who works it
        local l4, c4 = nil, C.dim
        if s.short then l4, c4 = M.cap(s.short), C.warn
        elseif bn then l4, c4 = "Holds the chain up", C.warn
        elseif s.kind ~= "work" and #s.workers > 0 then l4 = "by " .. UI.namesText(s.workers, m, inner - T.w(m.F, "by ")) end
        if l4 then
            for i, l in ipairs(T.wrap(m.F, l4, inner, 2)) do self:text(l, tx, ly + (i - 1) * step, c4, m.F) end
        end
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

-- a stock row's five cells as { words, colour }: in stock, made, used, net a day, days left
function UI.stockCells(r)
    local made, used = tonumber(r.made) or 0, tonumber(r.used) or 0
    local net = tonumber(r.net) or (made - used)
    local moving = made > 0 or used > 0
    local netS, netC
    if not moving then netS, netC = "-", C.dim
    elseif math.abs(net) < 0.05 then netS, netC = "steady", C.dim
    else netS, netC = T.signed(net), (net > 0) and C.ok or C.bad end
    local dS, dC
    if r.daysLeft then dS, dC = M.fmt1(r.daysLeft), daysCol(r.daysLeft)
    elseif not moving then dS, dC = "-", C.dim
    elseif math.abs(net) < 0.05 then dS, dC = "steady", C.dim
    else dS, dC = "growing", C.ok end
    return {
        { r.stock and T.num(r.stock) or "-", r.stock and C.text or C.dim },
        { (made > 0) and T.num(made) or "-", (made > 0) and C.text or C.dim },
        { (used > 0) and T.num(used) or "-", (used > 0) and C.text or C.dim },
        { netS, netC },
        { dS, dC },
    }
end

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
        local rows = {}
        for _, r in ipairs(all) do if filter == "all" or r.group == filter then rows[#rows + 1] = r end end
        -- every cell's words first: "-" is the one empty mark (not counted, nothing made or used); "steady" when
        -- the stock neither grows nor shrinks, "growing" when it grows. The words and each column's widest cell are
        -- kept until the data, the filter or the font changes, so a wheel notch only moves the rows.
        local wc = self.colCache
        if not (wc and wc.all == all and wc.filter == filter and wc.F == m.F) then
            local cells, widest = {}, {}
            for i, r in ipairs(rows) do cells[i] = UI.stockCells(r) end
            for i = 1, #UI.COLS do
                local w = 0
                for _, c in ipairs(cells) do w = math.max(w, T.w(m.F, c[i][1])) end
                widest[i] = w
            end
            wc = { all = all, filter = filter, F = m.F, cells = cells, widest = widest }
            self.colCache = wc
        end
        local cells = wc.cells
        -- the columns: the good's name gets its room first (with its kind as a tag under All); the numbers take
        -- what their words need, with short headings and less padding when the table is narrow
        local tw = W - m.sb - G
        local tagW = (filter == "all") and (T.w(m.F, "goods") + 2 * m.bp) or 0
        local nameNeed = T.w(m.F, string.rep("w", 18)) + 2 * P + ((tagW > 0) and (tagW + G) or 0)
        local short, cp = false, P
        local function colW(i)
            return math.max(T.w(m.F, UI.COLS[i][short and 2 or 1]), wc.widest[i]) + 2 * cp
        end
        local function sum() local n = 0; for i = 1, #UI.COLS do n = n + colW(i) end; return n end
        local numW = sum()
        if tw - numW < nameNeed then short = true; numW = sum() end
        if tw - numW < nameNeed then cp = math.max(2, floor(G / 2)); numW = sum() end
        local nameW = math.max(0, tw - numW)
        local rowH = m.fh + 2 * m.bp
        -- header row
        self:fill(0, ty, tw, rowH, C.tab, 0.95)
        self:text(T.fit(m.F, "Good", nameW - 2 * P - tagW), P, ty + m.bp, C.white, m.F)
        if tagW > 0 and T.w(m.F, "Kind") <= tagW then self:text("Kind", nameW - P - tagW, ty + m.bp, C.white, m.F) end
        local cx = nameW
        local colX = {}
        for i = 1, #UI.COLS do
            local w = colW(i)
            local head = UI.COLS[i][short and 2 or 1]
            self:text(head, cx + w - cp - T.w(m.F, head), ty + m.bp, C.white, m.F)
            colX[i] = { cx, w }
            cx = cx + w
        end
        self:hit(nameW, ty, numW, rowH, "head", nil, "Made, used and net are a day (7-day average). Days left: how long the"
            .. " stock lasts at today's net; steady when it neither grows nor shrinks. - : not counted, or nothing made or used.")
        local ry = ty + rowH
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
            -- under All, what kind of good it is, as a tag at the end of the name column (never dropped)
            local nameAvail = nameW - 2 * P
            if tagW > 0 then
                local word = UI.GROUP_WORD[r.group] or "raw"
                local gx = nameW - P - tagW
                self:fill(gx, y + 1, tagW, rowH - 2, C.tagFill, 0.95)
                self:text(T.fit(m.F, word, tagW - 2 * m.bp), gx + m.bp, y + m.bp, C.tag[r.group] or C.text, m.F)
                nameAvail = nameAvail - tagW - G
            end
            local label = r.name or r.label
            local ns = T.fit(m.F, label, nameAvail)
            self:text(ns, P, y + m.bp, C.text, m.F)
            for k, cell in ipairs(cells[i]) do
                local s = T.fit(m.F, cell[1], colX[k][2] - 2 * cp)
                self:text(s, colX[k][1] + colX[k][2] - cp - T.w(m.F, s), y + m.bp, cell[2], m.F)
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
        self.textBtn = ISButton:new(0, 0, 10, 10, "Text size: " .. self.m.key, self, Win.onTextSize)
        self.textBtn.font = self.m.F
        self.textBtn.tooltip = "Bigger or smaller text in this window (Small, Medium, Large)."
        self.textBtn:initialise(); self.textBtn:instantiate()
        self:addChild(self.textBtn)
        self.crewView = ISPanel:new(0, 0, 10, 10)
        self.crewView:initialise()
        self.crewView:noBackground()
        self:addChild(self.crewView)
        self.roster = add(self.crewView, UI.Roster:new(0, 0, 10, 10, self))
        self.detail = add(self.crewView, UI.Detail:new(0, 0, 10, 10, self))
        self.detail:createWidgets()
        self.prodView = add(self, UI.Prod:new(0, 0, 10, 10, self))
        self.stockView = add(self, UI.Stock:new(0, 0, 10, 10, self))
        -- the tab row last: its hover box hangs over the content below it and must draw on top
        self.tabStrip = add(self, UI.Tabs:new(0, 0, 10, 10, self))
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
        local hh = UI.tilePlan(m, W - 2 * P, self.tileList).h
        local hy = th + G
        set(self.header, P, hy, W - 2 * P, hh)
        -- the tab row: tabs and hint on the left, Work days and Text size on the right
        local ty = hy + hh + G
        local tabH = math.max(m.hh + 2 * m.bp + 2, m.btnH)
        local small = T.font(DOWN[m.key])
        local function tabsW(f)
            local s = 0
            for _, t in ipairs(UI.TABS) do s = s + T.w(f, t.label) + 2 * m.pad + T.w(m.F, "99") + 2 * m.bp + 2 * G end
            return s
        end
        local tf, bf, ww, tw
        for _, tr in ipairs({ { m.H, m.F }, { m.H, small }, { m.F, small }, { small, small } }) do
            tf, bf = tr[1], tr[2]
            ww = T.w(bf, "Work days: OFF") + 2 * m.pad
            tw = T.w(bf, "Text size: Medium") + 2 * m.pad
            if tabsW(tf) + ww + tw + 3 * G <= W - 2 * P then break end
        end
        self.tabF = tf
        self.textBtn.font, self.workBtn.font = bf, bf
        local by = ty + floor((tabH - m.btnH) / 2)
        set(self.textBtn, W - P - tw, by, tw, m.btnH)
        set(self.workBtn, W - P - tw - G - ww, by, ww, m.btnH)
        set(self.tabStrip, P, ty, W - 2 * P - tw - ww - 3 * G, tabH)
        local cy = ty + tabH + G
        local ch = H - cy - P - rh
        for _, v in ipairs({ self.crewView, self.prodView, self.stockView }) do set(v, P, cy, W - 2 * P, ch) end
        self:layoutCrew()
        self.laidW, self.laidH = W, H
    end

    -- the Crew tab: the roster and her profile side by side; with no crew, the roster's one message the full width
    function Win:layoutCrew()
        local m = self.m
        local G = m.gap
        local cw, ch = self.crewView.width, self.crewView.height
        local empty = #((self.data or {}).rows or {}) == 0
        self.crewEmpty = empty
        if empty then
            set(self.roster, 0, 0, cw, ch)
            self.detail:setVisible(false)
            return
        end
        local rw = clamp(floor(cw * 0.34), math.min(T.w(m.F, string.rep("w", 27)), floor(cw * 0.45)), floor(cw * 0.45))
        set(self.roster, 0, 0, rw, ch)
        set(self.detail, rw + G, 0, cw - rw - G, ch)
        self.detail:setVisible(true)
        self.detail:layout()
    end

    function Win:rebuild()
        local on = false
        local W = EmpireCrewWork
        if type(W) == "table" and type(W.isOn) == "function" then pcall(function() on = W.isOn() == true end) end
        self.workBtn:setTitle(on and "Work days: ON" or "Work days: OFF")
        local c = on and C.on or C.off
        self.workBtn.backgroundColor = { r = c[1], g = c[2], b = c[3], a = 0.9 }
        -- the header, the tab row and the shown tab only: a hidden tab is built when it is shown (showTab refreshes)
        local shown = { crew = { self.roster, self.detail }, production = { self.prodView }, stock = { self.stockView } }
        local list = { self.header, self.tabStrip }
        for _, p in ipairs(shown[self.tab] or shown.crew) do list[#list + 1] = p end
        for _, p in ipairs(list) do
            local ok, err = pcall(p.build, p)
            if not ok then
                if not UI.buildErr then UI.buildErr = true; print(TAG .. "drawing error: " .. tostring(err)) end
            end
        end
    end

    -- fn with NPC Crew's squad list read once for all its lookups (76 shares it until the read ends, even on an error)
    local function oneRead(fn, ...)
        pcall(M.readBegin)
        local ok, err = pcall(fn, ...)
        pcall(M.readEnd)
        if not ok then error(err, 0) end
    end

    -- everything the window shows, read once (on open, a tab switch, an action, or every few game minutes)
    function Win:refresh(fresh)
        oneRead(self.refreshNow, self, fresh)
    end
    function Win:refreshNow(fresh)
        self.lastMs, self.lastGm = UI.nowMs(), UI.gameMin()
        local player = nil
        pcall(function() player = getSpecificPlayer(self.playerNum or 0) end)
        local d = {}
        -- orders queued for a member out of range go out as soon as they are back (also on the ten-minute tick)
        if type(M.applyQueued) == "function" then safe("queued orders", 0, M.applyQueued, player) end
        d.rows = safe("crew list", {}, M.workerRows) or {}
        d.econ = safe("economy", {}, M.economy, nil, fresh) or {}
        d.totals = safe("totals", {}, M.totals, d.rows, d.econ) or {}
        d.chains, d.mode, d.why = safe("chains", nil, M.chains, player)
        d.mode = d.mode or "off"
        d.idx = safe("base index", nil, M.baseIndex)
        if not d.chains then d.fallback = safe("fallback chains", {}, M.fallbackChains, d.rows, d.econ, d.idx) or {} end
        d.wanted = safe("wanted", {}, M.wantedList, player) or {}
        d.finds = safe("finds", {}, M.finds, player) or {}
        if not d.chains then d.at = safe("crew base", nil, M.crewBase) end
        d.stock = safe("stock", {}, M.stockRows, d.chains, d.econ, d.idx, d.at) or {}
        d.today = safe("today", nil, M.today)
        self.data = d
        self.tileList = UI.tiles(d)
        self.info = {}
        for _, r in ipairs(d.rows) do self.info[r.uid] = safe("member info", {}, M.memberInfo, r, d.chains or d.fallback, d.finds) end
        local keep = self.sel
        self.rowsBy = {}
        for _, r in ipairs(d.rows) do self.rowsBy[r.uid] = r end
        if keep and not self.rowsBy[keep] then self.sel = nil end
        if not self.sel and d.rows[1] then self.sel = d.rows[1].uid end
        if self.sel ~= keep then self:selectionChanged() end
        self:refreshDetail()
        if UI.tilePlan(self.m, self.header.width, self.tileList).h ~= self.header.height then self:layout()
        elseif (#d.rows == 0) ~= self.crewEmpty then self:layoutCrew() end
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
                self.addBox:addOptionWithData(c.label, c.name, c.work and "A work line: paid by daily work points."
                    or "A material line: takes its materials from the crate.")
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

    -- a different member selected, by a click or because the selected one left the crew: nothing of the last one's
    -- carries over (the picked line, the last answer, the Keep box, the list and profile scroll, the job boxes), so a
    -- Set keep or Take out click right after can never act on the new member's line by mistake
    function Win:selectionChanged()
        self.msg, self.fix = nil, nil
        self.planSel = nil
        self.jobFor = nil
        if self.keepEntry then pcall(function() self.keepEntry:setText("") end) end
        if self.detail then
            self.detail.orderFirst = 1
            if self.detail.sc then self.detail.sc = 0 end
        end
    end

    function Win:select(uid)
        local changed = self.sel ~= uid
        self.sel = uid
        if changed then self:selectionChanged() end
        oneRead(self.refreshDetail, self)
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

    -- the last answer; a refusal may bring its next step (fix: 63's OPEN action), shown as a button by the message
    function Win:say(ok, msg, fix)
        self.msg, self.msgOk = msg, ok and true or false
        self.fix = (not ok) and type(fix) == "table" and type(fix.run) == "function" and fix or nil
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
        local ok, msg, fix = M.assign(player(self), self.sel, key)
        self:say(ok, msg, fix)
        self.jobFor = nil
        self:refresh(false)
    end

    -- the refusal's button: NPC Crew's own tool or window. A drag tool needs the world in view, so the window steps
    -- aside; it opens again on that member with the answer when the tool is done (M.showSetup)
    function Win:onFix()
        local fix, uid = (UI.fixNow(self)), self.sel
        if not (fix and uid) then return end
        local ok, msg, how = M.runSetup(player(self), uid, fix)
        if ok and how == "tool" then
            print(TAG .. tostring(msg))
            self:close()
            return
        end
        self:say(ok, msg, (not ok) and fix or nil)
        self:refresh(false)
    end

    function Win:onKeep()
        local l = pickedLine(self)
        if not l then self:say(false, "Pick a line in the standing order first."); self.detail:build(); return end
        local v = tonumber(self.keepEntry:getText() or "")
        if not v then self:say(false, "Type how many to keep."); self.detail:build(); return end
        self:say(M.setTarget(self.sel, l.name, v))
        self:refresh(false)
    end

    function Win:onUp()
        local l = pickedLine(self)
        if not l then self:say(false, "Pick a line in the standing order first."); self.detail:build(); return end
        local ok, msg = M.moveLine(self.sel, l.name, -1)
        self:say(ok, msg)
        if ok then self.planSel = math.max(1, (self.planSel or 1) - 1) end
        self:refresh(false)
    end

    function Win:onDown()
        local l = pickedLine(self)
        if not l then self:say(false, "Pick a line in the standing order first."); self.detail:build(); return end
        local ok, msg = M.moveLine(self.sel, l.name, 1)
        self:say(ok, msg)
        if ok then self.planSel = (self.planSel or 1) + 1 end
        self:refresh(false)
    end

    function Win:onRemove()
        local l = pickedLine(self)
        if not l then self:say(false, "Pick a line in the standing order first."); self.detail:build(); return end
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

-- the answer of a refusal's next step (76 setupDone): the window (open again if it stepped aside for a drag tool) on
-- that member, with the answer and, when it failed, the button to try again
function M.showSetup(player, uid, ok, msg, fix)
    local win = UI.instance
    if not win then
        if not player then pcall(function() player = getSpecificPlayer(0) end) end
        if not M.open(player) then return false end
        win = UI.instance
    end
    if not win then return false end
    if win.tab ~= "crew" then win:showTab("crew") end
    win:select(uid)
    win:say(ok, msg, fix)
    win:refresh(false)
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
