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
--   The tab row holds the "Best jobs", "Work days" and "Text size" buttons. Then four tabs:
--   1. CREW. A scrolling roster of cards (round initials avatar, name, a short trade chip, a status line of up to two
--      lines with a coloured dot: working / short / idle / resting / unwell / away). The name gets its width first.
--      The selected member on the right: a big portrait (the game's 3D model of her, her initials until it draws),
--      name and trade, status, skill and wellbeing bars, her five needs as small bars, made today, what she is short
--      of, her rare finds, her job (Assign) and her standing order: only the lines she has (Keep and Have columns),
--      then one Add row, then the picked line and its Keep box with Set keep, Up, Down and Take out.
--      With no crew: one message in the middle of the tab.
--   2. ECONOMY (redesigned 2 Dec 2026, built from proven economy-game patterns; its rows come from 84_CrewLedger).
--      One line on top: "A day, 7-day average (today small under it). 12 crew, 4 here most of the week." plus the food
--      reason when there is one (76's foodWhy; the hover has 76's foodWords). Then COMES IN FREE: a row per good the
--      crew gather or scavenge (fishing, logging, farming, animals, scavenging): its name and where it comes
--      from, a day (today small under it), a bar split by where it goes (eaten, each bench, banked) scaled to
--      that good's own flow, stock, and its state: building up green, steady grey, drawing down amber (days left when
--      something uses it), short red at 3 days or less. Food (all kinds) first with 76's meals as eaten (with
--      realistic hunger: the meals by calories on its second line, its days 76's foodDays; see 84_CrewLedger), then
--      each food, fuel, the rest by flow. Past 8 lines: "and N more, all building up" and Show (the short and
--      drawing-down rows always stay). Then WATER (2 Dec 2026): one row of what the crew drink a day, 76's one water
--      figure (the Water tile and the Hands off card say the same), today small, from the taps / a well / storage, the
--      stored litres and how long they last. Then MADE AT BENCHES: a stopped chain as a card (where it stopped, the reason in
--      red, its button when King has something to open), then a row per good a bench makes: what it takes -> what it
--      makes a day, stock, and the material that runs down first. A click on a row opens that good's detail in the
--      list's place: Back, COMES IN by job with who, You / other (the count's change minus what was booked: what King
--      hauls, what spoils), GOES OUT (eaten, drunk, each trade and what it made, with who), the keep lines that pause
--      a bench (Set keep opens that member's order on the Crew tab with the line picked), and "Short of X? Add a ..."
--      with Best jobs. Without 84 one plain line says so. The tab's name counts the stopped chains.
--   3. STOCK. One table: good (its kind as a short tag), in stock, made, used and net a day, days left ("steady" when
--      it neither grows nor shrinks, "growing" when it grows), soonest to run out first, net green or red; a filter
--      for raw / goods / loot. "-" is the one empty mark: not counted, or nothing made or used.
--   4. HANDS OFF (1 Dec; King: "ok add the hands off section and switch now"). The switch (79_CrewHandsOff's toggle,
--      green when on) and one sentence on what it does now; what only King can do as amber cards (a box to place, a
--      pen two crew bases share, a pen with no keeper, goods with no storage that has room), each with the button that
--      helps when there is one (the Animals tab, Best jobs); then the crates (which box, set for you or by you), the
--      pens (keepers, raking, trough roles) and what was filed lately, a label and its value a line. The tab's name
--      counts the amber cards.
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

-- an arrow pointing right, centred in (x, y, w, h) (Best jobs, 80, draws its "now -> job" with it)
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
UI.TILE_LABELS = { "Crew", "Food lasts", "Runs out first", "Bring back", "Water" }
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
    local fw = M.foodWords and M.foodWords(f, crew) or ""
    tiles[2] = { label = L[2], value = fv, col = fc,
        tip = "Food items in base storage: " .. tostring(f.stock or "not read yet")
            .. ((f.stockKcal and M.kcalText) and (" (" .. M.kcalText(f.stockKcal) .. ")") or "")
            .. ((tonumber(f.cansShut) and M.cansWords) and (", " .. M.cansWords(f.cansShut)) or "") .. ". The crew eat "
            .. M.fmt1(f.avg or f.today or 0) .. " meals a day." .. (fw ~= "" and (" " .. fw) or "") }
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
    tiles[5] = UI.waterTile(d.econ and d.econ.water, L[5])
    return tiles
end

-- the Water tile: the crew's litres a day (76's one water figure, perDay: what the Hands off card and the Economy tab's
-- Water row say too); with running taps or a well it says so instead of a number. The hover: the figure, today, stock.
function UI.waterTile(wt, label)
    wt = type(wt) == "table" and wt or {}
    local per = tonumber(wt.perDay)
    local lt = M.litresText or function(v) return M.fmt1(v) .. " l" end
    local value, col
    if wt.endless then value, col = (wt.endlessWhat == "well") and "a well: endless" or "taps: endless", C.ok
    elseif per and per > 0 then value, col = lt(per) .. " a day", C.text
    elseif per and wt.realistic then value, col = "needs off", C.dim
    else value, col = "not counted yet", C.dim end
    local crew = tonumber(wt.crew)
    local who = (crew and crew > 0) and ("The crew of " .. crew) or "The crew"
    local tip = (per and per > 0) and (who .. " drink " .. lt(per) .. " a day; " .. lt(wt.today or 0) .. " so far today.")
        or ((per and wt.realistic) and "NPC Crew's needs are off: the crew don't drink." or "Nothing drunk on the books yet.")
    if wt.endless then tip = tip .. ((wt.endlessWhat == "well") and " A well: free and endless." or " The taps run: free and endless.")
    elseif wt.daysLeft then tip = tip .. " Stored: " .. lt(wt.stockL or 0) .. ", " .. UI.daysText(wt.daysLeft) .. " for the crew."
    elseif wt.realistic and wt.read == false then tip = tip .. " Storage not read yet." end
    return { label = label or "Water", value = value, col = col, tip = tip }
end

-- the Economy tab's Water row (84_CrewLedger.waterRow): its a-day and today words ("16 l", "today 8 l"), the same
-- litres as the tile; and its state words and colour: the taps or a well, else how long the stored water lasts (red
-- and amber where the Hands off card is)
local function litresOf(v) return M.litresText and M.litresText(v) or (M.fmt1(v) .. " l") end
function UI.waterDayText(r)
    return litresOf(r.dayL or 0), "today " .. litresOf(r.todayL or 0)
end
function UI.waterState(r)
    if r.endless then return (r.endlessWhat == "well") and "a well: endless" or "taps: endless", C.ok end
    if r.days then
        local col = (r.state == "short" and C.bad) or (r.state == "down" and C.warn) or C.text
        return UI.daysText(r.days) .. " left", col
    end
    if r.realistic and r.read == false then return "not read yet", C.dim end
    return "", C.dim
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
UI.TABS = { { key = "crew", label = "Crew" }, { key = "areas", label = "Work areas", short = "Areas" },
    { key = "production", label = "Economy", short = "Econ" }, { key = "stock", label = "Stock" },
    { key = "hands", label = "Hands off", short = "Hands" } }
-- a short hint beside the tabs (a shorter one when it does not fit); the whole sentence is its hover
UI.TAB_HINT = { crew = "Click a card for details.", areas = "Draw an area, then pick who works it.", production = "Click a good for where it goes.", stock = "Soonest to run out first.",
    hands = "Amber needs you." }
UI.TAB_HINT_SHORT = { crew = "Pick a card.", areas = "Draw, then pick.", production = "Click a good.", stock = "Soonest first.", hands = "Amber: you." }
UI.TAB_TIP = {
    crew = "Click a card for details. Assign changes the job; the standing order is what gets kept in stock.",
    areas = "Every place the crew work: trees to clear, trees to plant, the wood yard, fishing spots, farm fields, animal"
        .. " pens and water runs. Draw marks one out with NPC Crew's own tool; Who works it gives it to a crew member, who"
        .. " starts right away.",
    production = "What the crew gather and scavenge for free and where each good goes (eaten, each bench, banked), what"
        .. " the crew drink, then what the benches make from what. A day: the average of the last whole days, today in small. Click a good"
        .. " for who brings it in, where it goes and the keep that pauses a bench.",
    stock = "Everything the crew make or use, soonest to run out first. Net is made minus used, a day.",
    hands = "What the crew do without a click: their goods filed into your storage, their crates set up, and every pen"
        .. " given a keeper, trough roles and manure raking. Amber lines are what only you can do.",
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
            for _, r in ipairs(d.chainRows or {}) do if r.slow then n = n + 1 end end
            return n > 0 and { n = tostring(n), col = C.redBtn } or nil
        elseif key == "hands" then
            local list = ((d.hands or {}).needs) or {}
            local n, red = #list, false
            for _, nd in ipairs(list) do if type(nd) == "table" and nd.tone == "bad" then red = true end end
            return n > 0 and { n = tostring(n), col = red and C.redBtn or C.amberFill } or nil
        elseif key == "areas" then
            -- areas nobody works (a wood yard is every forester's)
            local n = 0
            for _, k in ipairs(((d.areas or {}).kinds) or {}) do
                if not k.shared then for _, a in ipairs(k.areas or {}) do if #(a.workers or {}) == 0 then n = n + 1 end end end
            end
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
        -- the window's tab font; when the tabs do not fit the strip (big font scales, a narrow window): smaller text,
        -- then the short names, then less padding. A tab never runs out of its strip. A count shrinks with its tab's
        -- text (never bigger than the window's text).
        local badges = {}
        for _, t in ipairs(UI.TABS) do badges[t.key] = self:badge(t.key) end
        local function countF(f) return (T.h(f) < m.fh) and f or m.F end
        local function total(f, short, pad)
            local s = 0
            for _, t in ipairs(UI.TABS) do
                local b = badges[t.key]
                s = s + T.w(f, short and (t.short or t.label) or t.label) + 2 * pad + m.gap
                    + (b and (T.w(countF(f), b.n) + 2 * m.bp + m.gap) or 0)
            end
            return s
        end
        local hf, short, tp = win.tabF or m.H, false, m.pad
        for _, o in ipairs({ { hf }, { m.F }, { T.font(DOWN[m.key]) }, { T.font("Small") }, { T.font("Small"), true },
                             { T.font("Small"), true, m.bp } }) do
            hf, short, tp = o[1], o[2] == true, o[3] or m.pad
            if total(hf, short, tp) <= self.width then break end
        end
        local ty = floor((self.height - T.h(hf)) / 2)
        local bf = countF(hf)
        for _, t in ipairs(UI.TABS) do
            local b = badges[t.key]
            local label = short and (t.short or t.label) or t.label
            local bw = b and (T.w(bf, b.n) + 2 * m.bp) or 0
            local w = T.w(hf, label) + 2 * tp + (b and (bw + m.gap) or 0)
            local on = win.tab == t.key
            self:fill(x, 0, w, self.height, on and C.tabOn or C.tab, 0.92)
            self:line(x, 0, w, self.height, on and C.selLine or C.line, 0.8)
            self:text(label, x + tp, ty, on and C.white or C.text, hf)
            if b then
                local bx = x + tp + T.w(hf, label) + m.gap
                local by = floor((self.height - T.h(bf)) / 2)
                self:fill(bx, by - 1, bw, T.h(bf) + 2, b.col, 0.95)
                self:text(b.n, bx + m.bp, by, C.white, bf)
            end
            self:hit(x, 0, w, self.height, "tab", t.key)
            x = x + w + m.gap
        end
        -- the hint, whole or not at all (the short one when the other does not fit); none on an empty crew tab
        local hx = x + m.pad
        local hint = UI.TAB_HINT[win.tab] or ""
        if win.tab == "crew" and #((win.data or {}).rows or {}) == 0 then hint = "" end
        if win.tab == "production" and not self:badge("production") then hint = "" end
        if win.tab == "hands" and not self:badge("hands") then hint = "" end
        if win.tab == "areas" and (win.data or {}).areas and ((win.data.areas.why) ~= nil) then hint = "" end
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
        win.assignBtn = button(self, "Assign", UI.Window.onAssign, "Gives this one person the job: a new trade goes"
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
        local lab = math.max(T.w(m.F, "Made today"), T.w(m.F, "Short of"), T.w(m.F, "Rare finds"), T.w(m.F, "Last seen"),
            T.w(m.F, "Sleeps in")) + 2 * G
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
            L.infoN = (L.made2 and 2 or 1) + (lv.short and 1 or 0) + 1 + awayN + ((r and r.sleeps) and 1 or 0)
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
            "Today: " .. made .. ". This week: " .. ((#(r.week or {}) > 0) and M.madeText(r.week, 8) or "nothing") .. "."
                .. (r.caught and (" While you were away, " .. r.caught .. ".") or ""),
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
        if r.sleeps then   -- 81_CrewSleep: where they sleep
            y = y + L.tight
            self:infoLine(y, "Sleeps in", r.sleeps, r.sleepsOk and C.text or C.warn, r.sleepsTip)
        end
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

-- ---------- the Economy tab (1 Dec 2026) ----------
-- King: "just have a what goes into the pipeline and what comes out... make things simple and clear". Laid out like
-- the best production screens we studied (internal references, never named): a two-column ledger, what goes in on the
-- left and what comes out on the right, a day, with the numbers right-aligned and today small beside them; under it
-- each chain as one row read left to right, step by step with its rate, the slowest link in red with its reason and,
-- when there is something to open, its button at the end of the row. Bring back and the rare finds close it, a line
-- each. Everything is scrolled a whole line or row at a time.
-- the line under the tabs: what the numbers are, how many crew there are and how many were here to eat (NPC Crew stops
-- a member's hunger while out of range, so that is why the meals can be low), and the food's reason when 76 has one.
-- Returns the line and its hover.
function UI.prodHead(d, mdl)
    d = d or {}
    local econ = d.econ or {}
    local f = econ.food or {}
    local nd = (mdl and mdl.nd) or tonumber(econ.days) or 0
    -- its sentences, kept whole on a line where they fit (a narrow window puts each on its own line)
    local parts = { (nd > 0) and ("A day, " .. nd .. "-day average (today small under it).")
        or "So far today: no whole day on the books yet." }
    local crew = tonumber((d.totals or {}).crew) or #(d.rows or {})
    if crew > 0 then
        local cs = crew .. " crew"
        local here = mdl and mdl.hereAvg or (f.near and crew * f.near) or nil
        if here then
            local days = (mdl and mdl.hereDays) or nd
            local when = (days >= 5) and "most of the week" or ((days >= 2) and "most of the time" or "today")
            cs = cs .. ", " .. floor(here + 0.5) .. " here " .. when
        end
        parts[#parts + 1] = cs .. "."
    else
        parts[#parts + 1] = "No crew yet."
    end
    local why = M.foodWhy and M.foodWhy(f) or nil
    if why then parts[#parts + 1] = "Food: " .. why .. "." end
    -- sealed cans nobody can open (76's cansTodo): what to do, in a sentence (2 Dec 2026)
    if tonumber(f.cansShut) and M.cansTodo then parts[#parts + 1] = M.cansTodo(f.cansShut) end
    local s = table.concat(parts, " ")
    local words = M.foodWords and M.foodWords(f, crew) or ""
    local tip = "Every number is a day: the average of the last whole days on the books, today's count small under it."
        .. " \"Here\" is near you: the game only runs the world about 70 tiles around you, and NPC Crew stops a member's"
        .. " hunger while out of range." .. (words ~= "" and (" " .. words) or "")
    return s, tip, parts
end

function UI.buildProd()
    local Pd = UI.Panel:derive("EmpireCrewEconProd")
    UI.Prod = Pd

    -- a bar's parts: what eats it, drinks it, each bench (three shades in turn), used elsewhere, banked
    local PART = { eat = { 0.80, 0.58, 0.30 }, drink = { 0.36, 0.60, 0.88 }, used = { 0.52, 0.52, 0.56 },
                   bank = { 0.30, 0.56, 0.36 }, bench = { { 0.56, 0.46, 0.80 }, { 0.28, 0.64, 0.64 }, { 0.70, 0.52, 0.66 } } }
    UI.PART = PART
    local function partCol(p)
        if p.tone == "bench" then return PART.bench[p.shade or 1] end
        return PART[p.tone] or C.dim
    end
    local function toneCol(t) return (t and C[t]) or C.dim end
    local function plus(v)
        v = tonumber(v) or 0
        if v > 0.05 then return "+" .. T.num(v) end
        return T.num(v)
    end
    -- the ledger's rows (84), worked out once for each read of the window's data; nil without 84
    function Pd:model()
        local Lg = EmpireCrewLedger
        if not (type(Lg) == "table" and type(Lg.model) == "function") then return nil end
        local d = self.win.data or {}
        if self.modelFor ~= d then
            self.modelFor = d
            self.mdl = safe("economy ledger", nil, Lg.model, d)
            self.det, self.detFor = nil, nil
        end
        return self.mdl
    end

    function Pd:build()
        self:begin()
        local win = self.win
        local m = win.m
        local d = win.data or {}
        local W = self.width - m.sb - m.gap
        local blocks = {}
        local mdl = self:model()
        if self.detailKey and not (mdl and (mdl.byKey or {})[self.detailKey]) then self.detailKey = nil end
        if self.detailKey then
            self:detailBlocks(blocks, d, mdl, W)
        else
            self:notice(blocks, d, W)
            self:headBlock(blocks, d, mdl, W)
            if mdl then
                self:freeBlocks(blocks, d, mdl, W)
                self:waterBlocks(blocks, d, mdl, W)
                self:benchBlocks(blocks, d, mdl, W)
            else
                local lines = T.wrap(m.F, "The crew ledger (84_CrewLedger) isn't loaded, so what comes in and where it goes"
                    .. " can't be shown.", W, 2)
                blocks[#blocks + 1] = { h = #lines * m.fh + m.gap, draw = function(p, y)
                    for i, l in ipairs(lines) do p:text(l, 0, y + (i - 1) * m.fh, C.dim, m.F) end
                end }
            end
        end
        local h = self.height
        local acc, lastFirst = 0, #blocks
        for k = #blocks, 1, -1 do
            if acc + blocks[k].h > h then break end
            acc = acc + blocks[k].h
            lastFirst = k
        end
        self.lastFirst = math.max(1, lastFirst)
        self.first = clamp(self.first or 1, 1, self.lastFirst)
        local y, fit = 0, 0
        for k = self.first, #blocks do
            if y + blocks[k].h > h then break end
            blocks[k].draw(self, y)
            y = y + blocks[k].h
            fit = fit + 1
        end
        self.blocks, self.fit, self.total = blocks, fit, #blocks
        D.scrollbar(self, self.width - m.sb, 0, m.sb, h, self.first, #blocks - self.lastFirst + 1, #blocks)
    end

    -- the answer of a button pressed here (a stopped chain's fix)
    function Pd:notice(blocks, d, W)
        local m = self.win.m
        local msg = self.win.prodMsg
        if msg and msg.text ~= "" then
            local lines = T.wrap(m.F, msg.text, W, 2)
            blocks[#blocks + 1] = { h = #lines * m.fh + m.gap, draw = function(p, y)
                for i, l in ipairs(lines) do p:text(l, 0, y + (i - 1) * m.fh, msg.ok and C.ok or C.bad, m.F) end
                p:hit(0, y, W, #lines * m.fh, "msg", nil, msg.text)
            end }
        end
    end

    function Pd:headBlock(blocks, d, mdl, W)
        local m = self.win.m
        local s, tip, parts = UI.prodHead(d, mdl)
        local lines = {}
        if T.w(m.F, s) <= W then
            lines[1] = s
        else
            -- a sentence joins the line before when it fits whole, else starts its own (wrapped when it must be)
            for _, part in ipairs(parts) do
                local last = lines[#lines]
                if last and T.w(m.F, last .. " " .. part) <= W then
                    lines[#lines] = last .. " " .. part
                else
                    for _, l in ipairs(T.wrap(m.F, part, W, 2)) do lines[#lines + 1] = l end
                end
            end
            -- three lines at most; one more when the sealed-cans to-do is there, so that sentence is never cut (2 Dec 2026)
            local cap = tonumber((((d or {}).econ or {}).food or {}).cansShut) and 4 or 3
            if #lines > cap then
                local keep = {}
                for i = 1, cap - 1 do keep[i] = lines[i] end
                keep[cap] = T.fit(m.F, lines[cap] .. " " .. lines[cap + 1], W)
                lines = keep
            end
        end
        blocks[#blocks + 1] = { h = #lines * m.fh + m.gap, draw = function(p, y)
            for i, l in ipairs(lines) do p:text(l, 0, y + (i - 1) * m.fh, C.text, m.F) end
            p:hit(0, y, W, #lines * m.fh, "head", nil, tip)
        end }
    end

    -- a section's heading: its name, then a few words on what it holds when they fit
    local function heading(blocks, m, W, title, sub, tip, top)
        blocks[#blocks + 1] = { h = m.hh + m.gap + (top or 0), draw = function(p, y)
            local yy = y + (top or 0)
            if (top or 0) > 0 then p:fill(0, y + floor((top or 0) / 2), W, 1, C.line, 0.8) end
            p:text(T.fit(m.H, title, W), 0, yy, C.white, m.H)
            local sx = T.w(m.H, title) + m.gap
            if sub and sx + T.w(m.F, sub) <= W then p:text(sub, sx, yy + (m.hh - m.fh), C.dim, m.F) end
            if tip then p:hit(0, yy, W, m.hh, "heading", nil, tip) end
        end }
    end

    -- the columns of a row: name, a day, the bar (or what a bench takes), stock, state; each measured from what it holds
    function Pd:cols(W, rows)
        local m = self.win.m
        local G, P = m.gap, m.pad
        local small = T.font(DOWN[m.key])
        local nameW = T.w(m.F, "wwwwww")
        for _, r in ipairs(rows) do nameW = math.max(nameW, T.w(m.F, r.label or "")) end
        nameW = math.min(nameW, floor(W * 0.24))
        local inW = math.max(T.w(m.F, "+99.9"), T.w(small, "today 99"))
        for _, r in ipairs(rows) do
            if r.kind == "water" then
                local a, t = UI.waterDayText(r)
                inW = math.max(inW, T.w(m.F, a), T.w(small, t))
            else
                inW = math.max(inW, T.w(m.F, plus(r.inD or r.madeD)), T.w(small, "today " .. T.num(r.inT or r.madeT or 0)))
            end
        end
        local stockW = math.max(T.w(m.F, "999"), T.w(small, "stock"))
        for _, r in ipairs(rows) do if tonumber(r.stock) then stockW = math.max(stockW, T.w(m.F, T.num(r.stock))) end end
        local stW = T.w(m.F, "building up")
        for _, r in ipairs(rows) do
            stW = math.max(stW, T.w(m.F, (r.kind == "water") and (UI.waterState(r)) or (EmpireCrewLedger.stateWords(r.state, r.days))))
        end
        local stFull = stW
        stW = math.min(stW, math.max(T.w(m.F, "building up"), floor(W * 0.26)))
        local c = { P = P, G = G, small = small, sh = T.h(small) }
        c.nameX, c.nameW = P, nameW
        c.inR = P + nameW + 2 * G + inW
        c.barX = c.inR + 2 * G
        c.stateX = W - P - stW
        c.stateW = stW
        c.stateShort = stFull > stW
        c.stockR = c.stateX - 2 * G
        c.barW = c.stockR - stockW - 2 * G - c.barX
        -- a narrow window: the name gives way first, so the bar keeps at least 8 letters' room
        local need = T.w(m.F, "wwwwwwww") - c.barW
        if need > 0 then
            local give = math.min(need, math.max(0, nameW - T.w(m.F, "wwww")))
            c.nameW, c.inR, c.barX, c.barW = nameW - give, c.inR - give, c.barX - give, c.barW + give
        end
        c.rh = m.fh + c.sh + 2 * m.bp + 2
        return c
    end

    -- a row's state words: in full, else short, else cut
    local function stateText(m, r, w, short1)
        local full, short = EmpireCrewLedger.stateWords(r.state, r.days)
        if T.w(m.F, full) <= w and not short1 then return full end
        if T.w(m.F, short) <= w then return short end
        return T.fit(m.F, short, w)
    end

    -- the bar: each part of where the good goes, scaled to this good's own flow; when it is drawn down, an amber mark
    -- where what comes in ends (the part past it comes out of stock)
    local function bar(p, x, y, w, h, r)
        if w <= 4 or h <= 2 then return end
        p:fill(x, y, w, h, C.black, 0.8)
        local scale = r.scale
        local iw = w - 2
        if (tonumber(scale) or 0) > 0 then
            local cx = x + 1
            for _, part in ipairs(r.parts or {}) do
                local pw = math.min(floor(iw * part.v / scale + 0.5), x + 1 + iw - cx)
                if pw > 0 then p:fill(cx, y + 1, pw, h - 2, partCol(part), 0.92) end
                cx = cx + math.max(0, pw)
            end
            if (r.outD or 0) > (r.inD or 0) then
                local tx = x + 1 + floor(iw * (r.inD or 0) / scale + 0.5)
                p:fill(math.max(x, tx - 1), y - 1, 2, h + 2, C.amberLine, 1)
            end
        end
        p:line(x, y, w, h, C.line, 0.8)
    end

    -- the bar's parts in words, for under it and its hover: "eaten 4, carpentry 2, banked 1"
    local function partWords(r, sep)
        local s = {}
        for _, part in ipairs(r.parts or {}) do s[#s + 1] = part.label .. " " .. T.num(part.v) end
        if (r.outD or 0) > (r.inD or 0) then s[#s + 1] = "from stock " .. T.num(r.outD - r.inD) end
        return table.concat(s, sep or ", ")
    end
    UI.partWords = partWords

    local function kcalWords(v) return (M.kcalText and tonumber(v)) and M.kcalText(v) or nil end
    -- the food row's second line: the meals a day (76's; by calories with realistic hunger, 84_CrewHunger); in a
    -- width, the longest of "16 meals a day (17,600 kcal)", "16 meals a day", "16 meals" that fits
    local function mealWords(r, font, w)
        if not (r.meals and r.meals.avg) then return nil end
        local k = r.kcal or {}
        local n = T.num(r.meals.avg)
        local kw = kcalWords(k.kcalAvg)
        local opts = { n .. " meals a day" .. (kw and (" (" .. kw .. ")") or ""), n .. " meals a day", n .. " meals" }
        if not (font and w) then return opts[1] end
        for _, s in ipairs(opts) do if T.w(font, s) <= w then return s end end
        return opts[#opts]
    end

    local function srcWords(r, font, w)
        if r.kind == "foodall" then return mealWords(r, font, w) or "all food the crew eat" end
        local s = {}
        for _, x in ipairs(r.src or {}) do s[#s + 1] = x.label end
        return table.concat(s, ", ")
    end

    local function L_days(v) return EmpireCrewLedger.daysWords(v) end

    local function rowTip(r)
        local s = r.label .. ": " .. T.num(r.inD) .. " a day comes in (" .. T.num(r.inT) .. " today)"
        if #(r.src or {}) > 0 and r.kind ~= "foodall" then
            local p = {}
            for _, x in ipairs(r.src) do p[#p + 1] = x.label .. " " .. T.num(x.v) end
            s = s .. " from " .. table.concat(p, ", ")
        end
        s = s .. ". Where it goes, a day: " .. ((#(r.parts or {}) > 0) and partWords(r) or "nothing yet") .. "."
        local k = r.kind == "foodall" and r.kcal or nil
        if k then
            s = s .. " Counted in pieces of food: a fish, an egg, a tin; a meal is " .. (kcalWords(k.meal) or "a meal's calories")
                .. ", so several pieces can make one, and one stew several."
            s = s .. " The crew eat by calories: " .. (mealWords(r) or "no meals on the books yet")
                .. ", " .. T.num((r.meals or {}).today or 0) .. " today."
        end
        if tonumber(r.stock) then
            s = s .. " In stock: " .. T.num(r.stock) .. ((k and kcalWords(k.stock)) and (" pieces, " .. kcalWords(k.stock)) or "")
            if r.kind == "foodall" and tonumber(r.cans) and M.cansWords then s = s .. ", " .. M.cansWords(r.cans) end
            if k and k.days then
                s = s .. ", about " .. L_days(k.days) .. " for the crew of " .. T.num(k.crew or 0)
                    .. ((k and kcalWords(k.need)) and (" (" .. kcalWords(k.need) .. " a day)") or "")
            end
            s = s .. "."
        end
        if r.state then s = s .. " " .. string.upper(EmpireCrewLedger.stateWords(r.state, r.days):sub(1, 1))
            .. EmpireCrewLedger.stateWords(r.state, r.days):sub(2) .. "." end
        return s .. " Click for who brings it in and where it goes."
    end
    -- the rows the columns are measured over: what comes in free, and the water row (so both sections line up)
    local function colRows(mdl)
        local rows = {}
        for _, r in ipairs(mdl.free or {}) do rows[#rows + 1] = r end
        if mdl.water then rows[#rows + 1] = mdl.water end
        return rows
    end

    function Pd:freeBlocks(blocks, d, mdl, W)
        local m = self.win.m
        local Lg = EmpireCrewLedger
        heading(blocks, m, W, "Comes in free", "what the crew gather and scavenge, and where it goes",
            "What the crew bring in without materials: fishing, logging, farming, animals, scavenging. Each bar is"
            .. " that good's own flow a day, split by where it goes: eaten, each bench, banked. An amber mark: more"
            .. " goes out than comes in, the rest comes out of stock.")
        local rows, more = Lg.fold(mdl.free, self.showAll)
        if #rows == 0 then
            local lines = T.wrap(m.F, "Nothing gathered yet. Fishers, foresters, farmers, animal keepers and scavengers"
                .. " bring goods in here.", W, 2)
            blocks[#blocks + 1] = { h = #lines * m.fh + m.gap, draw = function(p, y)
                for i, l in ipairs(lines) do p:text(l, 0, y + (i - 1) * m.fh, C.dim, m.F) end
            end }
            return
        end
        local c = self:cols(W, colRows(mdl))
        -- the column words, small, over their columns
        blocks[#blocks + 1] = { h = c.sh + 2, draw = function(p, y)
            local ad = "a day"
            p:text(ad, c.inR - T.w(c.small, ad), y, C.faint, c.small)
            p:text(T.fit(c.small, "where it goes", c.barW), c.barX, y, C.faint, c.small)
            p:text("stock", c.stockR - T.w(c.small, "stock"), y, C.faint, c.small)
            p:text("state", c.stateX, y, C.faint, c.small)
        end }
        for i, r in ipairs(rows) do
            blocks[#blocks + 1] = { h = c.rh, draw = function(p, y) p:freeRow(r, y, W, c, i) end }
        end
        if more or (self.showAll and #mdl.free > Lg.CFG.ROWS) then
            local label = more and "Show" or "Show fewer"
            local words = more and more.words or ""
            local bw = T.w(m.F, label) + 2 * m.pad
            blocks[#blocks + 1] = { h = m.btnH + m.gap, draw = function(p, y)
                local tip = nil
                if more then
                    local names = {}
                    for _, r in ipairs(more.rows) do names[#names + 1] = r.label end
                    tip = "Also coming in: " .. table.concat(names, ", ") .. "."
                end
                p:text(T.fit(m.F, words, W - bw - 2 * m.gap - c.P), c.P, y + floor((m.btnH - m.fh) / 2), C.dim, m.F)
                local bx = W - bw
                p:fill(bx, y, bw, m.btnH, C.tab, 0.95)
                p:line(bx, y, bw, m.btnH, C.line, 0.9)
                p:text(label, bx + m.pad, y + floor((m.btnH - m.fh) / 2), C.white, m.F)
                p:hit(bx, y, bw, m.btnH, "more", nil, tip)
            end }
        end
    end

    function Pd:freeRow(r, y, W, c, i)
        local m = self.win.m
        local bp = m.bp
        self:fill(0, y, W, c.rh - 2, (i % 2 == 0) and C.zebra or C.card, 0.92)
        if r.alarm then self:fill(0, y, 3, c.rh - 2, toneCol(r.tone), 0.95) end
        local y1 = y + bp
        local y2 = y1 + m.fh
        self:text(T.fit(m.F, r.label, c.nameW), c.nameX, y1, C.text, m.F)
        self:text(T.fit(c.small, srcWords(r, c.small, c.nameW), c.nameW), c.nameX, y2, C.faint, c.small)
        local v = plus(r.inD)
        self:text(v, c.inR - T.w(m.F, v), y1, ((r.inD or 0) > 0.05) and C.text or C.dim, m.F)
        local ts = "today " .. T.num(r.inT or 0)
        self:text(ts, c.inR - T.w(c.small, ts), y2, C.faint, c.small)
        bar(self, c.barX, y1 + 1, c.barW, m.fh - 2, r)
        local pw = (#(r.parts or {}) > 0) and partWords(r) or "nothing goes out yet"
        local pwW = c.barW
        -- (2 Dec 2026) the food figure leaves out sealed cans nobody can open: said under it, right-aligned
        local cn = (r.kind == "foodall") and tonumber(r.cans) or nil
        if cn then
            local cs = floor(cn) .. ((floor(cn) == 1) and " sealed can" or " sealed cans")
            local note = "not counting " .. cs .. ": no can opener"
            if T.w(c.small, note) > c.barW / 2 then note = "not counting " .. cs end
            local nw = T.w(c.small, note)
            self:text(note, c.stockR - nw, y2, C.warn, c.small)
            pwW = math.max(20, c.stockR - nw - m.gap - c.barX)
        end
        self:text(T.fit(c.small, pw, pwW), c.barX, y2, C.dim, c.small)
        local st = tonumber(r.stock) and T.num(r.stock) or "-"
        self:text(st, c.stockR - T.w(m.F, st), y1, tonumber(r.stock) and C.text or C.faint, m.F)
        if r.state then self:text(stateText(m, r, c.stateW, c.stateShort), c.stateX, y1, toneCol(r.tone), m.F) end
        self:hit(0, y, W, c.rh - 2, "good", r.key, rowTip(r))
    end

    -- the crew's water (2 Dec 2026): its own section after what comes in free, one row of what the crew drink a day
    -- (84_CrewLedger.waterRow, 76's one water figure: the Water tile and the Hands off card say the same)
    function Pd:waterBlocks(blocks, d, mdl, W)
        local r = mdl.water
        if not r then return end
        local m = self.win.m
        heading(blocks, m, W, "Water", "what the crew drink, a day",
            "What the whole crew drink: 2 l a member a day, the same as the Water tile and the Hands off tab. Today, small:"
            .. " the litres drunk so far today. Running taps and wells are free and endless; else the clean water in the"
            .. " base's barrels and in water bottles in storage is counted, and how long it lasts.", m.gap)
        local c = self:cols(W, colRows(mdl))
        blocks[#blocks + 1] = { h = c.rh, draw = function(p, y) p:waterRow(r, y, W, c) end }
    end

    function Pd:waterRow(r, y, W, c)
        local m = self.win.m
        self:fill(0, y, W, c.rh - 2, C.card, 0.92)
        if r.alarm then self:fill(0, y, 3, c.rh - 2, toneCol(r.tone), 0.95) end
        local y1 = y + m.bp
        local y2 = y1 + m.fh
        self:text(T.fit(m.F, r.label, c.nameW), c.nameX, y1, C.text, m.F)
        -- short, so it reads whole at 800 x 600 with large text: where the water comes from; who carries it is in the
        -- hover (and the row's page), named here only when nothing else is known
        local from = r.endless and ((r.endlessWhat == "well") and "from a well" or "from the taps")
            or (tonumber(r.stock) and "from storage") or ""
        if from == "" and #(r.src or {}) > 0 then from = r.src[1].label end
        self:text(T.fit(c.small, from, c.nameW), c.nameX, y2, C.faint, c.small)
        local v, ts = UI.waterDayText(r)
        self:text(v, c.inR - T.w(m.F, v), y1, ((r.dayL or 0) > 0.05) and C.text or C.dim, m.F)
        self:text(ts, c.inR - T.w(c.small, ts), y2, C.faint, c.small)
        bar(self, c.barX, y1 + 1, c.barW, m.fh - 2, { parts = r.parts, scale = r.scale })
        local pw = ((r.dayL or 0) > 0) and ("drunk " .. v) or "nothing drunk yet"
        self:text(T.fit(c.small, pw, c.barW), c.barX, y2, C.dim, c.small)
        local st = tonumber(r.stock) and litresOf(r.stock) or "-"
        self:text(st, c.stockR - T.w(m.F, st), y1, tonumber(r.stock) and C.text or C.faint, m.F)
        local sw, scol = UI.waterState(r)
        if sw ~= "" then self:text(T.fit(m.F, sw, c.stateW), c.stateX, y1, scol, m.F) end
        local crew = tonumber(r.crew)
        local tip = ((crew and crew > 0) and ("The crew of " .. crew) or "The crew") .. " drink " .. v .. " a day; "
            .. litresOf(r.todayL or 0) .. " so far today."
        if r.endless then tip = tip .. ((r.endlessWhat == "well") and " A well: free and endless." or " The taps run: free and endless.")
        elseif tonumber(r.stock) then tip = tip .. " Stored: " .. litresOf(r.stock)
            .. (r.days and (", " .. UI.daysText(r.days) .. " for the crew") or "") .. "." end
        if (r.inD or 0) > 0.05 then tip = tip .. " Someone carries water in: " .. litresOf(r.inD) .. " a day." end
        self:hit(0, y, W, c.rh - 2, "good", r.key, tip .. " Click for who carries it and where it goes.")
    end

    -- what the benches make, from what: stopped chains first (their reason and button), then a row per good made
    function Pd:benchBlocks(blocks, d, mdl, W)
        local m = self.win.m
        local G = m.gap
        heading(blocks, m, W, "Made at benches", "what each bench takes and makes, a day",
            "Each good a bench makes: the materials it took and what came out, a day. Its state is the good's own, or the"
            .. " state of a material that runs down first.", G)
        if d.mode ~= "on" then
            local s = (d.mode == "error") and "The production chains can't be shown right now: below, what each trade made."
                or "Production chains are off: below, what each trade made."
            local lines = T.wrap(m.F, s, W, 2)
            blocks[#blocks + 1] = { h = #lines * m.fh + G, draw = function(p, y)
                for i, l in ipairs(lines) do p:text(l, 0, y + (i - 1) * m.fh, C.dim, m.F) end
            end }
        end
        for _, s in ipairs(mdl.stopped or {}) do self:stoppedBlock(blocks, s, W) end
        local rows = mdl.bench or {}
        if #rows == 0 then
            blocks[#blocks + 1] = { h = m.fh + G, draw = function(p, y)
                p:text(T.fit(m.F, "Nothing made at benches yet.", W), 0, y, C.dim, m.F)
            end }
            return
        end
        local c = self:cols(W, rows)
        for i, b in ipairs(rows) do
            blocks[#blocks + 1] = { h = c.rh, draw = function(p, y) p:benchRow(b, y, W, c, i) end }
        end
    end

    -- "Logs 4, Nails 2 -> 8" (or "work points -> 8")
    -- what a bench takes -> what it makes a day; in a width, the materials are cut and "-> N" stays whole
    local function takesText(b, font, maxW)
        local parts = {}
        for _, i in ipairs(b.inputs or {}) do parts[#parts + 1] = i.label .. " " .. T.num(i.v) end
        local takes = (#parts > 0) and table.concat(parts, ", ") or "work points"
        local tail = " -> " .. T.num(b.madeD)
        if font and maxW and T.w(font, takes .. tail) > maxW then
            if T.w(font, tail) >= maxW then return T.fit(font, takes .. tail, maxW) end
            return T.fit(font, takes, maxW - T.w(font, tail)) .. tail
        end
        return takes .. tail
    end
    UI.takesText = takesText

    function Pd:benchRow(b, y, W, c, i)
        local m = self.win.m
        local bp = m.bp
        self:fill(0, y, W, c.rh - 2, (i % 2 == 0) and C.zebra or C.card, 0.92)
        if b.alarm then self:fill(0, y, 3, c.rh - 2, toneCol(b.alarmTone or b.tone), 0.95) end
        local y1 = y + bp
        local y2 = y1 + m.fh
        self:text(T.fit(m.F, b.label, c.nameW), c.nameX, y1, C.text, m.F)
        local tw = {}
        for _, st in ipairs(b.trades or {}) do tw[#tw + 1] = EmpireCrewLedger.tradeWord(st) end
        self:text(T.fit(c.small, table.concat(tw, ", "), c.nameW), c.nameX, y2, C.faint, c.small)
        local v = plus(b.madeD)
        self:text(v, c.inR - T.w(m.F, v), y1, ((b.madeD or 0) > 0.05) and C.text or C.dim, m.F)
        local ts = "today " .. T.num(b.madeT or 0)
        self:text(ts, c.inR - T.w(c.small, ts), y2, C.faint, c.small)
        self:text(takesText(b, m.F, c.barW), c.barX, y1, C.dim, m.F)
        if b.worst then
            local ws = b.worst.label .. ": " .. (EmpireCrewLedger.stateWords(b.worst.state, b.worst.days))
            self:text(T.fit(c.small, ws, c.barW), c.barX, y2, toneCol(EmpireCrewLedger.TONE[b.worst.state]), c.small)
        end
        local stock = b.row and b.row.stock
        local st = tonumber(stock) and T.num(stock) or "-"
        self:text(st, c.stockR - T.w(m.F, st), y1, tonumber(stock) and C.text or C.faint, m.F)
        if b.state then self:text(stateText(m, b, c.stateW, c.stateShort), c.stateX, y1, toneCol(b.tone), m.F) end
        local tip = b.label .. ": made " .. T.num(b.madeD) .. " a day (" .. T.num(b.madeT or 0) .. " today) from "
            .. ((#(b.inputs or {}) > 0) and takesText(b):gsub(" %->.*$", "") or "daily work points") .. "."
            .. (b.worst and (" " .. b.worst.label .. " runs down: " .. EmpireCrewLedger.stateWords(b.worst.state, b.worst.days) .. ".") or "")
            .. " Click for where it goes."
        self:hit(0, y, W, c.rh - 2, "good", b.key, tip)
    end

    -- a stopped chain: its name and the step it stopped at, the reason (up to two lines) and its button
    function Pd:stoppedBlock(blocks, s, W)
        local m = self.win.m
        local G, P = m.gap, m.pad
        local fixW = s.fix and (T.w(m.F, s.fix.label) + 2 * P) or 0
        local title = T.fit(m.F, tostring(s.label) .. ": stopped at " .. tostring(s.step), W - 2 * P)
        local why = T.wrap(m.F, tostring(s.why or "Holds the chain up"), W - 2 * P - ((fixW > 0) and (fixW + 2 * G) or 0), 2)
        local h = m.bp + m.fh + math.max(#why * m.fh, (fixW > 0) and m.btnH or 0) + m.bp + G
        blocks[#blocks + 1] = { h = h, draw = function(p, y)
            p:fill(0, y, W, h - G, C.card, 0.92)
            p:line(0, y, W, h - G, C.line, 0.7)
            p:fill(0, y, 3, h - G, C.bad, 0.95)
            local ty = y + m.bp
            p:text(title, P, ty, C.white, m.F)
            for i, l in ipairs(why) do p:text(l, P, ty + i * m.fh, C.bad, m.F) end
            p:hit(0, y, W - fixW - G, h - G, "chain", s.row and s.row.key, tostring(s.label) .. ": stopped at " .. tostring(s.step)
                .. ". " .. tostring(s.why or "") .. "." .. ((s.row and s.row.advice) and (" " .. s.row.advice) or ""))
            if fixW > 0 then
                local bx, by = W - P - fixW, ty + m.fh
                p:fill(bx, by, fixW, m.btnH, C.on, 0.95)
                p:line(bx, by, fixW, m.btnH, C.selLine, 0.9)
                p:text(s.fix.label, bx + P, by + floor((m.btnH - m.fh) / 2), C.white, m.F)
                p:hit(bx, by, fixW, m.btnH, "fix", s.row, s.fix.tip)
            end
        end }
    end

    -- a good's detail (it takes the list's place; Back returns): what comes in by job and who, You / other, what goes out
    -- and to which trade, the keep lines that pause a bench, and what to add when it runs down
    function Pd:detailBlocks(blocks, d, mdl, W)
        local win = self.win
        local m = win.m
        local G, P = m.gap, m.pad
        local Lg = EmpireCrewLedger
        if self.detFor ~= self.detailKey or not self.det then
            self.det = safe("good detail", nil, Lg.detail, mdl, self.detailKey, d, Lg.keepRows)
            self.detFor = self.detailKey
        end
        local det = self.det
        if not det then self.detailKey = nil; return end
        self:notice(blocks, d, W)
        -- Back, the good's name, its stock and state
        local backW = T.w(m.F, "< Back") + 2 * P
        local stateS = det.state and Lg.stateWords(det.state, det.days) or ""
        local netS = det.net and (" (" .. ((det.net > 0.05) and "+" or "") .. T.num(det.net) .. " a day)") or ""
        local right = ((tonumber(det.stock) and ("stock " .. T.num(det.stock))) or "not stored in crates")
            .. ((stateS ~= "") and ("   " .. stateS .. netS) or "")
        local x0 = backW + 2 * G
        local titleW = T.w(m.H, det.label)
        local oneLine = x0 + titleW + 2 * G + T.w(m.F, right) <= W
        local hh = math.max(m.btnH, m.hh) + (oneLine and 0 or m.fh) + G
        blocks[#blocks + 1] = { h = hh, draw = function(p, y)
            p:fill(0, y, backW, m.btnH, C.tab, 0.95)
            p:line(0, y, backW, m.btnH, C.line, 0.9)
            p:text("< Back", P, y + floor((m.btnH - m.fh) / 2), C.white, m.F)
            p:hit(0, y, backW, m.btnH, "back", nil, "Back to the list.")
            p:text(T.fit(m.H, string.upper(det.label), W - x0), x0, y, C.white, m.H)
            local ry = oneLine and (y + (m.hh - m.fh)) or (y + math.max(m.btnH, m.hh))
            local rx = oneLine and (W - T.w(m.F, right)) or x0
            p:text(T.fit(m.F, right, W - rx), rx, ry, toneCol(det.tone), m.F)
        end }
        local function section(title, total)
            blocks[#blocks + 1] = { h = m.hh + G, draw = function(p, y)
                p:fill(0, y + floor(G / 2), W, 1, C.line, 0.8)
                p:text(title, 0, y + G, C.white, m.H)
                if total then
                    local ts = T.num(total) .. " a day"
                    p:text(ts, W - P - T.w(m.F, ts), y + G + (m.hh - m.fh), C.dim, m.F)
                end
            end }
        end
        local lh = m.fh + 4
        local function line(l, i, valText, valCol, tip)
            blocks[#blocks + 1] = { h = lh, draw = function(p, y)
                p:fill(0, y, W, lh, (i % 2 == 0) and C.zebra or C.card, 0.92)
                local vs = valText or T.num(l.v)
                local vx = W - P - T.w(m.F, vs)
                p:text(vs, vx, y + 2, valCol or C.text, m.F)
                local labMax = vx - 2 * G - 2 * P
                local lab = T.fit(m.F, l.label, math.min(T.w(m.F, l.label), floor(labMax * 0.6)))
                if #(l.names or {}) == 0 then lab = T.fit(m.F, l.label, labMax) end
                p:text(lab, 2 * P, y + 2, C.text, m.F)
                if #(l.names or {}) > 0 then
                    local nx = 2 * P + T.w(m.F, lab) + 2 * G
                    p:text(UI.namesText(l.names, m, vx - 2 * G - nx), nx, y + 2, C.dim, m.F)
                end
                p:hit(0, y, W, lh, "dline", nil, tip or (l.label .. ((#(l.names or {}) > 0) and (": " .. table.concat(l.names, ", ")) or "")
                    .. ", " .. T.num(l.v) .. " a day."))
            end }
        end
        -- each section's total is the sum of its lines, You / other included where it is listed
        local otherOut = det.other and det.other < -0.05
        local otherIn = (det.other and det.other > 0.05) and det.other or 0
        section("Comes in", (det.inD or 0) + otherIn)
        if #det.ins == 0 then line({ label = "Nothing booked comes in" }, 1, "-", C.faint) end
        for i, l in ipairs(det.ins) do line(l, i) end
        local otherTip = "You / other: the change in stock since the day's first count, minus everything booked in and out."
            .. " It is what you haul in or take out, what spoils, and what nobody books."
        if det.other and not otherOut then
            local v = det.other
            line({ label = "You / other" }, #det.ins + 1, ((v > 0.05) and "+" or "") .. T.num(v), C.text,
                otherTip .. " Counted over " .. T.num(det.otherSpan) .. " days.")
        elseif otherOut then
            -- less in the base than booked: it went out unbooked, so it is listed with what goes out
        else
            line({ label = "You / other" }, #det.ins + 1, (det.stock == nil) and "not stored" or "not counted yet", C.faint,
                otherTip .. ((det.stock == nil) and " This good isn't kept in crates, so there is no count to compare."
                    or " The first count is taken on the next game hour; half a day after it, this line fills in."))
        end
        section("Goes out", (det.outD or 0) + (otherOut and -det.other or 0))
        if #det.outs == 0 and not otherOut then line({ label = "Nothing uses it yet" }, 1, "-", C.faint) end
        for i, l in ipairs(det.outs) do line(l, i) end
        if otherOut then
            line({ label = "You / other" }, #det.outs + 1, T.num(-det.other), C.warn,
                otherTip .. " Here it is less than was booked: taken out, spoiled or used where nobody books it. Counted over "
                .. T.num(det.otherSpan) .. " days.")
        end
        -- the keep lines: a bench pauses its line once the base holds its keep
        local function btnLine(text, col, label, kind, data, tip)
            local bw = T.w(m.F, label) + 2 * P
            local lines = T.wrap(m.F, text, W - bw - 3 * G, 2)
            local h = math.max(#lines * m.fh, m.btnH) + G
            blocks[#blocks + 1] = { h = h, draw = function(p, y)
                for i, l in ipairs(lines) do p:text(l, 0, y + (i - 1) * m.fh, col, m.F) end
                local bx = W - bw
                p:fill(bx, y, bw, m.btnH, C.on, 0.95)
                p:line(bx, y, bw, m.btnH, C.selLine, 0.9)
                p:text(label, bx + P, y + floor((m.btnH - m.fh) / 2), C.white, m.F)
                p:hit(bx, y, bw, m.btnH, kind, data, tip)
                p:hit(0, y, bx - G, #lines * m.fh, "dline", nil, text)
            end }
        end
        if #det.keeps > 0 then
            section("Standing orders")
            blocks[#blocks + 1] = { h = G, draw = function() end }
        end
        for _, k in ipairs(det.keeps) do
            btnLine(k.text .. " (" .. k.who .. "'s order)", C.text, "Set keep", "keep", k,
                "Opens " .. k.who .. "'s standing order on the Crew tab with this line picked.")
        end
        if det.short then
            btnLine(det.short, C.warn, "Best jobs", "best", nil, "The job planner: who would do best at which job.")
        end
    end

    function Pd:onHit(h, x, y)
        local win = self.win
        if h.kind == "fix" then
            win:onChainFix(h.data)
        elseif h.kind == "good" then
            self.detailKey, self.listFirst, self.first = h.data, self.first, 1
            self.det, self.detFor = nil, nil
            self:build()
        elseif h.kind == "back" then
            self.detailKey, self.first = nil, self.listFirst or 1
            self:build()
        elseif h.kind == "more" then
            self.showAll = not self.showAll
            self:build()
        elseif h.kind == "keep" then
            local k = h.data
            win:showTab("crew")
            win:select(k.uid)
            win.planSel = k.index
            local l = win.planRows and win.planRows[k.index]
            if l then pcall(function() win.keepEntry:setText(tostring(l.target or "")) end) end
            win.detail:build()
        elseif h.kind == "best" then
            win:onBestJobs()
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

-- ---------- Hands off tab (79_CrewHandsOff) ----------
-- King: "ok add the hands off section and switch now". Top: the switch (lit green when on) and one sentence on what it
-- does now. Then what only King can do, amber, each with the button that helps when there is one; then the crates,
-- the pens and what was filed lately, a label and its value a line. One list of whole blocks, scrolled a block at a
-- time like the Economy tab.
function UI.buildHands()
    local Hn = UI.Panel:derive("EmpireCrewEconHands")
    UI.Hands = Hn

    function Hn:build()
        self:begin()
        local win = self.win
        local m = win.m
        local G, P = m.gap, m.pad
        local W = self.width - m.sb - G
        local v = (win.data or {}).hands or { switch = false, notes = {}, needs = {}, sections = {},
            head = "Hands off can't be shown right now." }
        local blocks = {}
        -- the switch and its sentence (up to three lines beside it, the whole in the hover)
        local sw = v.switch and (math.max(T.w(m.F, "Hands off: OFF"), T.w(m.F, "Hands off: ON")) + 2 * P) or 0
        local tx = (sw > 0) and (sw + G) or 0
        local headLines = T.wrap(m.F, v.head or "", math.max(20, W - tx), 3)
        local below = 0
        if tx > 0 and table.concat(headLines, " ") ~= (v.head or "") then
            -- (1 Dec 2026) too long beside the switch at big text: the whole sentence under it, full width
            headLines = T.wrap(m.F, v.head or "", W, 6)
            below = m.btnH + G
            tx = 0
        end
        local topH = math.max((sw > 0) and m.btnH or 0, below + #headLines * m.fh)
        blocks[#blocks + 1] = { h = topH + G, draw = function(p, y)
            if sw > 0 then
                local on = v.on == true
                local col = on and C.on or C.tab
                p:fill(0, y, sw, m.btnH, col, 0.95)
                p:line(0, y, sw, m.btnH, on and C.selLine or C.line, 0.9)
                local s = on and "Hands off: ON" or "Hands off: OFF"
                p:text(s, floor((sw - T.w(m.F, s)) / 2), y + floor((m.btnH - m.fh) / 2), C.white, m.F)
                p:hit(0, y, sw, m.btnH, "toggle", nil, on and "Turn hands off OFF: the crew keep their goods in their own"
                    .. " crates and nothing is set up for you." or "Turn hands off ON: the crew's goods go into your storage,"
                    .. " and their crates and pens are set up for you.")
            end
            local hy = (below > 0) and (y + below) or (y + ((#headLines * m.fh < topH) and floor((topH - #headLines * m.fh) / 2) or 0))
            for i, l in ipairs(headLines) do p:text(l, tx, hy + (i - 1) * m.fh, (v.state == "on") and C.text or C.dim, m.F) end
            if #headLines > 0 then p:hit(tx, hy, W - tx, #headLines * m.fh, "head", nil, v.head) end
        end }
        -- the answer of a button pressed here
        local msg = win.handsMsg
        if msg and msg.text ~= "" then
            local lines = T.wrap(m.F, msg.text, W, 2)
            blocks[#blocks + 1] = { h = #lines * m.fh + G, draw = function(p, y)
                for i, l in ipairs(lines) do p:text(l, 0, y + (i - 1) * m.fh, msg.ok and C.ok or C.bad, m.F) end
            end }
        end
        for _, n in ipairs(v.notes or {}) do
            local lines = T.wrap(m.F, n, W, 2)
            blocks[#blocks + 1] = { h = #lines * m.fh + G, draw = function(p, y)
                for i, l in ipairs(lines) do p:text(l, 0, y + (i - 1) * m.fh, C.dim, m.F) end
            end }
        end
        -- what only King can do: an amber card each, its button at the right
        local needs = v.needs or {}
        if #needs > 0 then
            blocks[#blocks + 1] = { h = m.fh + G, draw = function(p, y)
                p:text("Needs you (" .. #needs .. ")", 0, y, C.warn, m.F)
            end }
        end
        for _, nd in ipairs(needs) do
            local fw = nd.fix and (T.w(m.F, nd.fix.label) + 2 * P) or 0
            local textW = W - 2 * m.bp - ((fw > 0) and (fw + G) or 0)
            local lines = T.wrap(m.F, nd.text, math.max(20, textW), 4)
            local cut = table.concat(lines, " ") ~= nd.text
            local ch = math.max(#lines * m.fh, (fw > 0) and m.btnH or 0) + 2 * m.bp
            blocks[#blocks + 1] = { h = ch + G, draw = function(p, y)
                local bad = nd.tone == "bad"
                p:fill(0, y, W, ch, bad and C.redRow or C.amberFill, bad and 0.95 or 0.55)
                p:line(0, y, W, ch, bad and C.bad or C.amberLine, 0.8)
                local ty = y + floor((ch - #lines * m.fh) / 2)
                for i, l in ipairs(lines) do p:text(l, m.bp, ty + (i - 1) * m.fh, C.text, m.F) end
                p:hit(0, y, W - ((fw > 0) and (fw + m.bp) or 0), ch, "need", nd, cut and (nd.text .. " " .. (nd.tip or "")) or nd.tip)
                if fw > 0 then
                    local bx, by = W - m.bp - fw, y + floor((ch - m.btnH) / 2)
                    p:fill(bx, by, fw, m.btnH, C.on, 0.95)
                    p:line(bx, by, fw, m.btnH, C.selLine, 0.9)
                    p:text(nd.fix.label, bx + floor((fw - T.w(m.F, nd.fix.label)) / 2), by + floor((m.btnH - m.fh) / 2), C.white, m.F)
                    p:hit(bx, by, fw, m.btnH, "fix", nd.fix, nd.fix.tip)
                end
            end }
        end
        -- the crates, the pens, what was filed: a heading, then a label and its value a line (one label column)
        local lw = 0
        for _, sec in ipairs(v.sections or {}) do
            for _, l in ipairs(sec.lines or {}) do lw = math.max(lw, T.w(m.F, l.label)) end
        end
        lw = math.min(lw, floor(W * 0.36))
        local vx = lw + 2 * P
        for k, sec in ipairs(v.sections or {}) do
            blocks[#blocks + 1] = { h = m.fh + G + ((k > 1 or #needs > 0) and G or 0), draw = function(p, y)
                local hy = y + ((k > 1 or #needs > 0) and G or 0)
                p:text(T.fit(m.F, sec.title, W), 0, hy, C.white, m.F)
                p:fill(0, hy + m.fh + 1, W, 1, C.line, 0.8)
            end }
            for i, l in ipairs(sec.lines or {}) do
                local vl = T.wrap(m.F, l.value or "", math.max(20, W - vx - P), 3)
                local rh = #vl * m.fh + 2 * m.bp
                blocks[#blocks + 1] = { h = rh, draw = function(p, y)
                    if i % 2 == 0 then p:fill(0, y, W, rh, C.zebra, 0.8) end
                    local ls = T.fit(m.F, l.label, lw)
                    p:text(ls, P, y + m.bp, C.dim, m.F)
                    for j, vs in ipairs(vl) do p:text(vs, vx, y + m.bp + (j - 1) * m.fh, (l.tone and C[l.tone]) or C.text, m.F) end
                    if ls ~= l.label or table.concat(vl, " ") ~= l.value then
                        p:hit(0, y, W, rh, "line", l, l.label .. ": " .. l.value .. ".")
                    end
                end }
            end
        end
        -- whole blocks, scrolled a block at a time
        local h = self.height
        local acc, lastFirst = 0, #blocks
        for k = #blocks, 1, -1 do
            if acc + blocks[k].h > h then break end
            acc = acc + blocks[k].h
            lastFirst = k
        end
        self.lastFirst = math.max(1, lastFirst)
        self.first = clamp(self.first or 1, 1, self.lastFirst)
        local y, fit = 0, 0
        for k = self.first, #blocks do
            if y + blocks[k].h > h then break end
            blocks[k].draw(self, y)
            y = y + blocks[k].h
            fit = fit + 1
        end
        self.fit, self.total = fit, #blocks
        D.scrollbar(self, self.width - m.sb, 0, m.sb, h, self.first, #blocks - self.lastFirst + 1, #blocks)
    end

    function Hn:onHit(h, x, y)
        local win = self.win
        if h.kind == "toggle" then
            win:onHandsToggle()
        elseif h.kind == "fix" then
            win:onHandsFix(h.data)
        elseif h.kind == "scroll" then
            local d = h.data
            if y < d.ty then self.first = clamp((self.first or 1) - math.max(1, (self.fit or 1) - 1), 1, self.lastFirst or 1)
            elseif y > d.ty + d.th then self.first = clamp((self.first or 1) + math.max(1, (self.fit or 1) - 1), 1, self.lastFirst or 1) end
            self:build()
        end
    end

    function Hn:onWheel(dir)
        self.first = clamp((self.first or 1) + dir, 1, self.lastFirst or 1)
        self:build()
    end
    return Hn
end

-- ---------- Work areas tab (1 Dec 2026) ----------
-- King: "like can you not mix the empire our own code wiht the original crew npc UIs? ... and of course we need zone
-- define inside the fucking UI....". Every work area the crew need, in our own window: on the left the kinds, each named
-- for what it does, with how many areas it has and whether anybody works them; on the right the picked kind: what it
-- does, its Draw button (NPC Crew's own drag tool; the window steps aside and opens again on the new area), and each
-- area as a card (name, size, where, who works it) with Who works it (the crew of that base, best fit first; a click
-- gives them the area and starts them) and Delete (asks once more). 63 holds the data and NPC Crew's calls.
function UI.buildAreas()
    local function button(p, x, y, w, label, col, kind, data, tip, m)
        p:fill(x, y, w, m.btnH, col, 0.95)
        p:line(x, y, w, m.btnH, (col == C.on or col == C.tabOn) and C.selLine or C.line, 0.9)
        local s = T.fit(m.F, label, w - 2 * m.bp)
        p:text(s, x + floor((w - T.w(m.F, s)) / 2), y + floor((m.btnH - m.fh) / 2), C.white, m.F)
        p:hit(x, y, w, m.btnH, kind, data, tip)
    end
    -- whole blocks, scrolled a block at a time (the Hands off tab's way); focus: a block to bring into view once
    local function scrollBlocks(p, blocks, m)
        local h = p.height
        local acc, lastFirst = 0, #blocks
        for k = #blocks, 1, -1 do
            if acc + blocks[k].h > h then break end
            acc = acc + blocks[k].h
            lastFirst = k
        end
        p.lastFirst = math.max(1, lastFirst)
        if p.focus ~= nil then
            for k, b in ipairs(blocks) do
                if b.focus == p.focus then p.first = k end
            end
            p.focus = nil
        end
        p.first = clamp(p.first or 1, 1, p.lastFirst)
        local y, fit = 0, 0
        for k = p.first, #blocks do
            if y + blocks[k].h > h then break end
            blocks[k].draw(p, y)
            y = y + blocks[k].h
            fit = fit + 1
        end
        p.fit, p.total = fit, #blocks
        D.scrollbar(p, p.width - m.sb, 0, m.sb, h, p.first, #blocks - p.lastFirst + 1, #blocks)
    end
    local function scrollHit(p, h, y)
        local d = h.data
        if y < d.ty then p.first = clamp((p.first or 1) - math.max(1, (p.fit or 1) - 1), 1, p.lastFirst or 1)
        elseif y > d.ty + d.th then p.first = clamp((p.first or 1) + math.max(1, (p.fit or 1) - 1), 1, p.lastFirst or 1) end
        p:build()
    end
    local function viewOf(win)
        return (win.data or {}).areas or { bases = {}, kinds = {}, why = "Work areas can't be shown right now." }
    end

    -- the left column: the bases (when more than one) and the kinds of area
    local Ak = UI.Panel:derive("EmpireCrewEconAreaKinds")
    UI.AreaKinds = Ak
    function Ak:build()
        self:begin()
        local win = self.win
        local m = win.m
        local G = m.gap
        local W = self.width - m.sb - G
        local v = viewOf(win)
        local blocks = {}
        if #(v.bases or {}) > 1 then
            blocks[#blocks + 1] = { h = m.fh + m.bp, draw = function(p, y) p:text("Base", 0, y, C.dim, m.F) end }
            for _, b in ipairs(v.bases) do
                local on = b.sk == v.sk
                local label = T.fit(m.F, tostring(b.name) .. " (" .. tostring(b.n) .. " crew)", W - 2 * m.bp)
                blocks[#blocks + 1] = { h = m.btnH + m.bp, draw = function(p, y)
                    p:fill(0, y, W, m.btnH, on and C.tabOn or C.tab, 0.92)
                    p:line(0, y, W, m.btnH, on and C.selLine or C.line, 0.8)
                    p:text(label, m.bp, y + floor((m.btnH - m.fh) / 2), on and C.white or C.text, m.F)
                    p:hit(0, y, W, m.btnH, "base", b.sk, "The work areas of " .. tostring(b.name) .. ".")
                end }
            end
            blocks[#blocks + 1] = { h = G, draw = function() end }
        end
        for _, k in ipairs(v.kinds or {}) do
            local on = k.key == win.areaKind
            local n, idle = #(k.areas or {}), 0
            if not k.shared then for _, a in ipairs(k.areas or {}) do if #(a.workers or {}) == 0 then idle = idle + 1 end end end
            local sub, short, tone
            if n == 0 then sub, tone = "None yet", C.faint
            elseif idle == n then
                sub, short, tone = (n == 1) and "1 area, nobody on it" or (n .. " areas, nobody on them"), n .. " with nobody", C.warn
            elseif idle > 0 then sub, short, tone = n .. " areas, " .. idle .. " with nobody", idle .. " of " .. n .. " with nobody", C.warn
            else sub, tone = (n == 1) and "1 area" or (n .. " areas"), C.dim end
            local ch = 2 * m.fh + 2 * m.bp
            local subW = (short and T.w(m.F, sub) > W - 2 * m.bp) and short or sub
            local title, subS = T.fit(m.F, k.title, W - 2 * m.bp), T.fit(m.F, subW, W - 2 * m.bp)
            blocks[#blocks + 1] = { h = ch + G, focus = k.key, draw = function(p, y)
                p:fill(0, y, W, ch, on and C.cardSel or C.card, 0.92)
                p:line(0, y, W, ch, on and C.selLine or C.line, 0.85)
                p:text(title, m.bp, y + m.bp, C.white, m.F)
                p:text(subS, m.bp, y + m.bp + m.fh, tone, m.F)
                p:hit(0, y, W, ch, "kind", k.key, k.title .. ": " .. tostring(k.line) .. ((subS ~= sub) and (" " .. sub .. ".") or ""))
            end }
        end
        scrollBlocks(self, blocks, m)
    end
    function Ak:onHit(h, x, y)
        local win = self.win
        if h.kind == "kind" then win:onAreaKind(h.data)
        elseif h.kind == "base" then win:onAreaBase(h.data)
        elseif h.kind == "scroll" then scrollHit(self, h, y) end
    end
    function Ak:onWheel(dir)
        self.first = clamp((self.first or 1) + dir, 1, self.lastFirst or 1)
        self:build()
    end

    -- the right side: the picked kind, its buttons, its areas and the worker pick
    local Al = UI.Panel:derive("EmpireCrewEconAreaList")
    UI.AreaList = Al
    function Al:build()
        self:begin()
        local win = self.win
        local m = win.m
        local G, P = m.gap, m.pad
        local W = self.width - m.sb - G
        local v = viewOf(win)
        local k = nil
        for _, x in ipairs(v.kinds or {}) do if x.key == win.areaKind then k = x end end
        k = k or (v.kinds or {})[1]
        local blocks = {}
        local function para(s, col, maxL, font, fh)
            s = tostring(s or "")
            font, fh = font or m.F, fh or m.fh
            local ls = T.wrap(font, s, W, maxL)
            local cut = table.concat(ls, " ") ~= s
            blocks[#blocks + 1] = { h = #ls * fh + G, draw = function(p, y)
                for i, l in ipairs(ls) do p:text(l, 0, y + (i - 1) * fh, col, font) end
                if cut then p:hit(0, y, W, #ls * fh, "line", nil, s) end
            end }
        end
        if not k then
            local why = v.why or "Work areas can't be shown right now."
            para("Work areas", C.white, 1, m.H, m.hh)
            para(why, C.warn, 4)
            if why == "Work areas can't be shown right now." then
                para("Close this window and open it again. If this stays, the game's console log says why.", C.dim, 3)
            end
            return scrollBlocks(self, blocks, m)
        end
        para(k.title, C.white, 1, m.H, m.hh)
        para(k.line, C.dim, 4)
        local msg = win.areasMsg
        if msg and msg.text ~= "" then para(msg.text, (msg.ok == true and C.ok) or (msg.ok == false and C.bad) or C.dim, 3) end
        if v.why then
            para(v.why, C.warn, 4)
            return scrollBlocks(self, blocks, m)
        end
        -- Draw (and NPC Crew's own pickers for this kind), as many to a row as fit
        local btns = { { label = k.draw.label, tip = k.draw.tip, kind = "draw", col = C.on } }
        for _, e in ipairs(k.extra or {}) do btns[#btns + 1] = { label = e.label, tip = e.tip, kind = "extra", data = e.key, col = C.tab } end
        local row, rx = {}, 0
        local function flush()
            local r = row
            blocks[#blocks + 1] = { h = m.btnH + G, draw = function(p, y)
                for _, b in ipairs(r) do button(p, b.x, y, b.w, b.label, b.col, b.kind, b.data, b.tip, m) end
            end }
            row, rx = {}, 0
        end
        for _, b in ipairs(btns) do
            b.w = math.min(T.w(m.F, b.label) + 2 * P, W)
            if #row > 0 and rx + G + b.w > W then flush() end
            b.x = (#row > 0) and (rx + G) or 0
            rx = b.x + b.w
            row[#row + 1] = b
        end
        if #row > 0 then flush() end
        if k.note then para(k.note, C.dim, 2) end
        local n = #(k.areas or {})
        blocks[#blocks + 1] = { h = m.fh + G + 2, draw = function(p, y)
            p:text((n == 0) and "No areas yet" or ("Areas here (" .. n .. ")"), 0, y, C.white, m.F)
            p:fill(0, y + m.fh + 1, W, 1, C.line, 0.8)
        end }
        if n == 0 then
            local how = "Use the button above to mark one out."
            if k.key == "pen" then how = "Draw a pen with the game's own animal zone tool; it shows here."
            elseif k.key == "water" then how = "Make a list in NPC Crew's water window; it shows here." end
            para(how, C.faint, 3)
        end
        local pickW = k.shared and 0 or (T.w(m.F, "Who works it") + 2 * P)
        local delW = k.noDelete and 0 or (math.max(T.w(m.F, "Delete"), T.w(m.F, "Really delete?")) + 2 * P)
        local bwAll = pickW + delW + ((pickW > 0 and delW > 0) and G or 0)
        local side = bwAll > 0 and (W - 2 * m.bp - bwAll - G) >= floor(W * 0.5)
        local tw = side and (W - 2 * m.bp - bwAll - G) or (W - 2 * m.bp)
        local gapX = math.max(2 * G, T.w(m.F, "  "))
        for _, ar in ipairs(k.areas or {}) do
            local lines = {}
            local sizeS = ar.size or ""
            local nameW = tw - ((sizeS ~= "") and (T.w(m.F, sizeS) + gapX) or 0)
            if nameW >= floor(tw * 0.5) then
                lines[1] = { T.fit(m.F, ar.name, nameW), C.white, right = (sizeS ~= "") and sizeS or nil }
            else
                lines[1] = { T.fit(m.F, ar.name, tw), C.white }
                if sizeS ~= "" then lines[#lines + 1] = { T.fit(m.F, sizeS, tw), C.dim } end
            end
            if ar.where then lines[#lines + 1] = { T.fit(m.F, ar.where, tw), C.dim } end
            local who, whoS
            local names = ar.workers or {}
            if #names == 0 then
                who = k.nobody or (k.shared and "No forester at this base yet" or "Nobody works it yet")
                whoS = who
            else
                local pre = k.whoPre or (k.shared and "Logs from: " or "Worked by: ")
                who = pre .. table.concat(names, ", ")
                whoS = who
                for keep = #names - 1, 1, -1 do
                    if table.concat(T.wrap(m.F, whoS, tw, 2), " ") == whoS then break end
                    local shown = {}
                    for i = 1, keep do shown[i] = names[i] end
                    whoS = pre .. table.concat(shown, ", ") .. " and " .. (#names - keep) .. " more"
                end
            end
            local whoL = T.wrap(m.F, whoS, tw, 2)
            for _, l in ipairs(whoL) do lines[#lines + 1] = { l, (#ar.workers > 0) and C.text or C.warn } end
            local full = ar.name .. (sizeS ~= "" and (", " .. sizeS) or "") .. (ar.where and (". " .. ar.where) or "") .. ". " .. who .. "."
            local cut = false
            for _, l in ipairs(lines) do if l[1]:find("...", 1, true) then cut = true end end
            if table.concat(whoL, " ") ~= who then cut = true end   -- the hover has every name
            local textH = #lines * m.fh
            local btnRow = (bwAll > 0 and not side) and (m.btnH + m.bp) or 0
            local ch = math.max(textH, side and m.btnH or 0) + btnRow + 2 * m.bp
            local armed = win.areaArm == ar.id
            local picking = win.areaPick == ar.id
            blocks[#blocks + 1] = { h = ch + G, focus = ar.id, draw = function(p, y)
                local sel = win.areaSel == ar.id
                p:fill(0, y, W, ch, sel and C.cardSel or C.card, 0.92)
                p:line(0, y, W, ch, sel and C.selLine or C.line, 0.85)
                local ty = side and (y + floor((ch - textH) / 2)) or (y + m.bp)
                for i, l in ipairs(lines) do
                    p:text(l[1], m.bp, ty + (i - 1) * m.fh, l[2], m.F)
                    if l.right then p:text(l.right, m.bp + tw - T.w(m.F, l.right), ty + (i - 1) * m.fh, C.dim, m.F) end
                end
                p:hit(0, y, side and (W - m.bp - bwAll - G) or W, side and ch or (m.bp + textH), "area", ar.id, cut and full or nil)
                local bx, by = W - m.bp - bwAll, y + floor((ch - m.btnH) / 2)
                if not side then bx, by = m.bp, y + 2 * m.bp + textH end
                if pickW > 0 then
                    button(p, bx, by, pickW, "Who works it", picking and C.tabOn or C.on, "pick", ar.id,
                        picking and "Close the list." or "Pick who works this area. They start right away.", m)
                    bx = bx + pickW + G
                end
                if delW > 0 then
                    button(p, bx, by, delW, armed and "Really delete?" or "Delete", armed and C.redBtn or C.tab, "delete", ar.id,
                        armed and "Press again to delete it. Trees, crops and logs stay where they are."
                        or "Delete this area. It asks once more.", m)
                end
            end }
            if picking then
                local list = (win.data or {}).pick or {}
                local head = (#list > 0) and "Who works it? Best fit first:" or "Nobody from the crew is at this base right now."
                local headS = T.fit(m.F, head, W - P)
                blocks[#blocks + 1] = { h = m.fh + m.bp, draw = function(p, y)
                    p:text(headS, P, y, (#list > 0) and C.text or C.warn, m.F)
                end }
                local gw = T.w(m.F, "Pick") + 2 * P
                local inner = W - P - 2 * m.bp - gw - G
                local whys = {}
                local nmW = 0
                for i, c in ipairs(list) do
                    nmW = math.max(nmW, T.w(m.F, c.name))
                    whys[i] = c.busy and (M.cap(c.busy) .. ". " .. tostring(c.why or "")) or tostring(c.why or "")
                end
                nmW = math.min(nmW, floor(inner * 0.45))
                local one = true
                for i, c in ipairs(list) do
                    if T.w(m.F, c.name) > nmW or T.w(m.F, whys[i]) > inner - nmW - gapX then one = false end
                end
                local rh = one and (m.btnH + 2) or math.max(m.btnH + 2, 2 * m.fh + 2 * m.bp)
                for i, c in ipairs(list) do
                    local why = whys[i]
                    local nmS = T.fit(m.F, c.name, one and nmW or inner)
                    local whyS = T.fit(m.F, why, one and (inner - nmW - gapX) or inner)
                    local col = c.works and C.ok or (c.busy and C.warn or C.dim)
                    blocks[#blocks + 1] = { h = rh, draw = function(p, y)
                        p:fill(P, y, W - P, rh, (i % 2 == 0) and C.zebra or C.tile, 0.9)
                        if one then
                            local tyy = y + floor((rh - m.fh) / 2)
                            p:text(nmS, P + m.bp, tyy, C.white, m.F)
                            p:text(whyS, P + m.bp + nmW + gapX, tyy, col, m.F)
                        else
                            local tyy = y + floor((rh - 2 * m.fh) / 2)
                            p:text(nmS, P + m.bp, tyy, C.white, m.F)
                            p:text(whyS, P + m.bp, tyy + m.fh, col, m.F)
                        end
                        local tip = "Give " .. c.name .. " this area. They start right away."
                        if nmS ~= c.name or whyS ~= why then tip = c.name .. ": " .. why .. ". " .. tip end
                        p:hit(P, y, W - P - gw - m.bp, rh, "assign", c.uid, tip)
                        button(p, W - m.bp - gw, y + floor((rh - m.btnH) / 2), gw, "Pick", C.on, "assign", c.uid, tip, m)
                    end }
                end
                blocks[#blocks + 1] = { h = G, draw = function() end }
            end
        end
        scrollBlocks(self, blocks, m)
    end
    function Al:onHit(h, x, y)
        local win = self.win
        if h.kind == "draw" then win:onAreaDraw()
        elseif h.kind == "extra" then win:onAreaExtra(h.data)
        elseif h.kind == "area" then win:onAreaSelect(h.data)
        elseif h.kind == "pick" then win:onAreaPick(h.data)
        elseif h.kind == "delete" then win:onAreaDelete(h.data)
        elseif h.kind == "assign" then win:onAreaAssign(h.data)
        elseif h.kind == "scroll" then scrollHit(self, h, y) end
    end
    function Al:onWheel(dir)
        self.first = clamp((self.first or 1) + dir, 1, self.lastFirst or 1)
        self:build()
    end
    return Ak, Al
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
        o.areaKind = UI.areaKind or "clear"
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
        -- (1 Dec 2026) Best jobs: the job planner (80), every member's job for the chains and what King must do first
        self.jobsBtn = ISButton:new(0, 0, 10, 10, "Best jobs", self, Win.onBestJobs)
        self.jobsBtn.font = self.m.F
        self.jobsBtn:initialise(); self.jobsBtn:instantiate()
        self:addChild(self.jobsBtn)
        self.crewView = ISPanel:new(0, 0, 10, 10)
        self.crewView:initialise()
        self.crewView:noBackground()
        self:addChild(self.crewView)
        self.roster = add(self.crewView, UI.Roster:new(0, 0, 10, 10, self))
        self.detail = add(self.crewView, UI.Detail:new(0, 0, 10, 10, self))
        self.detail:createWidgets()
        self.prodView = add(self, UI.Prod:new(0, 0, 10, 10, self))
        self.stockView = add(self, UI.Stock:new(0, 0, 10, 10, self))
        self.handsView = add(self, UI.Hands:new(0, 0, 10, 10, self))
        self.areasView = ISPanel:new(0, 0, 10, 10)
        self.areasView:initialise()
        self.areasView:noBackground()
        self:addChild(self.areasView)
        self.areaKinds = add(self.areasView, UI.AreaKinds:new(0, 0, 10, 10, self))
        self.areaList = add(self.areasView, UI.AreaList:new(0, 0, 10, 10, self))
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
        -- the tab row: tabs and hint on the left, Best jobs, Work days and Text size on the right. Smaller fonts, then
        -- short button words, then the buttons on a row of their own under the tabs: the tabs never run under them
        local ty = hy + hh + G
        local tabH = math.max(m.hh + 2 * m.bp + 2, m.btnH)
        local small = T.font(DOWN[m.key])
        local function tabsW(f)
            local s = 0
            for _, t in ipairs(UI.TABS) do s = s + T.w(f, t.label) + 2 * m.pad + T.w(m.F, "99") + 2 * m.bp + 2 * G end
            return s
        end
        local tf, bf, ww, tw, jw, short, fits
        for _, tr in ipairs({ { m.H, m.F }, { m.H, small }, { m.F, small }, { small, small }, { small, small, true } }) do
            tf, bf, short = tr[1], tr[2], tr[3] == true
            ww = T.w(bf, short and "Work: OFF" or "Work days: OFF") + 2 * m.pad
            tw = T.w(bf, short and "Text: Medium" or "Text size: Medium") + 2 * m.pad
            jw = T.w(bf, "Best jobs") + 2 * m.pad
            fits = tabsW(tf) + ww + tw + jw + 4 * G <= W - 2 * P
            if fits then break end
        end
        if not fits then tf, bf, short = m.H, m.F, false end
        if not fits then
            ww = T.w(bf, "Work days: OFF") + 2 * m.pad
            tw = T.w(bf, "Text size: Medium") + 2 * m.pad
            jw = T.w(bf, "Best jobs") + 2 * m.pad
            if ww + tw + jw + 2 * G > W - 2 * P then
                bf, short = small, true
                ww, tw, jw = T.w(bf, "Work: OFF") + 2 * m.pad, T.w(bf, "Text: Medium") + 2 * m.pad, T.w(bf, "Best jobs") + 2 * m.pad
            end
            if tabsW(tf) > W - 2 * P then tf = (tabsW(m.F) <= W - 2 * P) and m.F or small end
        end
        self.tabF, self.btnShort, self.btnRow = tf, short, not fits
        self.textBtn.font, self.workBtn.font, self.jobsBtn.font = bf, bf, bf
        self:btnTitles()
        local by = ty + floor((tabH - m.btnH) / 2)
        if not fits then by = ty + tabH + G end
        set(self.textBtn, W - P - tw, by, tw, m.btnH)
        set(self.workBtn, W - P - tw - G - ww, by, ww, m.btnH)
        set(self.jobsBtn, W - P - tw - ww - jw - 2 * G, by, jw, m.btnH)
        set(self.tabStrip, P, ty, fits and (W - 2 * P - tw - ww - jw - 4 * G) or (W - 2 * P), tabH)
        local cy = ty + tabH + G
        if not fits then cy = by + m.btnH + G end
        local ch = H - cy - P - rh
        for _, v in ipairs({ self.crewView, self.prodView, self.stockView, self.handsView, self.areasView }) do
            set(v, P, cy, W - 2 * P, ch)
        end
        self:layoutCrew()
        self:layoutAreas()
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

    -- the Work areas tab: the kinds on the left (wide enough for their names), the picked kind on the right
    function Win:layoutAreas()
        local m = self.m
        local G = m.gap
        local cw, ch = self.areasView.width, self.areasView.height
        local want = 0
        for _, s in ipairs({ "Clear trees", "Fishing spot", "2 areas, 1 with nobody" }) do want = math.max(want, T.w(m.F, s)) end
        local lw = clamp(want + 2 * m.bp + m.sb + 2 * G, floor(cw * 0.22), floor(cw * 0.36))
        set(self.areaKinds, 0, 0, lw, ch)
        set(self.areaList, lw + G, 0, cw - lw - G, ch)
    end

    function Win:rebuild()
        local on = false
        local W = EmpireCrewWork
        if type(W) == "table" and type(W.isOn) == "function" then pcall(function() on = W.isOn() == true end) end
        self.workOn = on
        self:btnTitles()
        local c = on and C.on or C.off
        self.workBtn.backgroundColor = { r = c[1], g = c[2], b = c[3], a = 0.9 }
        -- the header, the tab row and the shown tab only: a hidden tab is built when it is shown (showTab refreshes)
        local shown = { crew = { self.roster, self.detail }, production = { self.prodView }, stock = { self.stockView },
                        hands = { self.handsView }, areas = { self.areaKinds, self.areaList } }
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
        -- the Economy tab's stopped chains (84 builds its rows from the books, the econ numbers and these)
        d.chainRows = safe("chain rows", {}, M.chainRows, d.chains or d.fallback, d.rows, player) or {}
        -- the Hands off tab: what 79 has set up and what only King can do (its badge counts those)
        d.hands = safe("hands off", nil, M.handsOff, player, d.econ)
        -- the Work areas tab: the areas of a base (its badge counts the ones nobody works), and the worker pick when open
        local av, awhy = safe("work areas", nil, M.workAreas, player, self.areaSk)
        if type(av) ~= "table" then
            -- a plain reason (63 not loaded, multiplayer) as it is; an error (76 printed it to the console) in plain words
            local why = (type(awhy) == "string" and awhy ~= "" and not awhy:find("could not do that", 1, true)) and awhy or nil
            av = { bases = {}, kinds = {}, why = why or "Work areas can't be shown right now." }
        end
        d.areas = av
        if av.sk then self.areaSk = av.sk end
        local kind = nil
        for _, k in ipairs(av.kinds or {}) do if k.key == self.areaKind then kind = k end end
        if not kind and (av.kinds or {})[1] then kind = av.kinds[1]; self.areaKind = kind.key end
        local has = {}
        for _, ar in ipairs((kind or {}).areas or {}) do has[ar.id] = true end
        if self.areaSel ~= nil and not has[self.areaSel] then self.areaSel = nil end
        if self.areaPick ~= nil and not has[self.areaPick] then self.areaPick = nil end
        if self.areaArm ~= nil and not has[self.areaArm] then self.areaArm = nil end
        d.pick = nil
        if self.areaPick ~= nil and kind and not kind.shared then
            local list = safe("area workers", {}, M.areaWorkers, player, av.sk, kind.key, self.areaPick)
            list = type(list) == "table" and list or {}
            -- the member King asked for (a refusal's button) first
            for i, c in ipairs(list) do
                if self.areaPrefer ~= nil and c.uid == self.areaPrefer and i > 1 then
                    table.remove(list, i)
                    table.insert(list, 1, c)
                    break
                end
            end
            d.pick = list
        end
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
        if key ~= self.tab then self.prodMsg, self.handsMsg, self.areasMsg, self.areaArm = nil, nil, nil, nil end
        self.tab, UI.tab = key, key
        self.crewView:setVisible(key == "crew")
        self.prodView:setVisible(key == "production")
        self.stockView:setVisible(key == "stock")
        self.handsView:setVisible(key == "hands")
        self.areasView:setVisible(key == "areas")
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
        if ok and how == "areas" then return end
        if ok and how == "tool" then
            print(TAG .. tostring(msg))
            self:close()
            return
        end
        self:say(ok, msg, (not ok) and fix or nil)
        self:refresh(false)
    end

    -- a chain row's button (the Economy tab): NPC Crew's own tool or tab for the base, or the job planner. A drag tool
    -- needs the world in view, so the window steps aside; its answer comes back to this tab (M.showStep)
    function Win:onChainFix(row)
        local fix = type(row) == "table" and row.fix or nil
        if not fix then return end
        local ok, msg, how = M.runStep(player(self), fix)
        if ok and how == "areas" then return end
        if ok and how == "tool" then
            print(TAG .. tostring(msg))
            self:close()
            return
        end
        self.prodMsg = { ok = ok, text = tostring(msg or "") }
        self:refresh(false)
    end

    -- Best jobs: the job planner's window (80), when it is there
    function Win:onBestJobs()
        local P = EmpireCrewPlanner
        if not (type(P) == "table" and type(P.open) == "function") then return end
        local ok, err = pcall(P.open, player(self))
        if not ok then print(TAG .. "the job planner didn't open: " .. tostring(err)) end
    end

    -- the Hands off tab's switch (79's toggle, its halo says ON / OFF) and a need's button (the Animals tab, Best jobs)
    function Win:onHandsToggle()
        local ok, msg = M.handsOffToggle(player(self))
        self.handsMsg = (not ok) and { ok = false, text = tostring(msg or "") } or nil
        self:refresh(false)
    end

    function Win:onHandsFix(fix)
        if type(fix) ~= "table" then return end
        local ok, msg, how = M.runStep(player(self), fix)
        if ok and how == "areas" then return end
        if ok and how == "tool" then
            print(TAG .. tostring(msg))
            self:close()
            return
        end
        self.handsMsg = { ok = ok, text = tostring(msg or "") }
        self:refresh(false)
    end

    -- the Work areas tab (1 Dec 2026): a kind, a base, an area picked; Draw (NPC Crew's drag tool: the window steps
    -- aside and opens again on the new area, M.showAreas); Who works it; Delete, pressed twice
    local function areaReset(self)
        self.areaSel, self.areaPick, self.areaArm, self.areasMsg = nil, nil, nil, nil
        if self.areaList then self.areaList.first = 1 end
    end
    function Win:onAreaKind(key)
        if key ~= self.areaKind then areaReset(self) end
        self.areaKind, UI.areaKind = key, key
        self:refresh(false)
    end
    function Win:onAreaBase(sk)
        if sk ~= self.areaSk then areaReset(self) end
        self.areaSk = sk
        self:refresh(false)
    end
    local function areaSay(self, ok, msg)
        self.areasMsg = { ok = ok, text = tostring(msg or "") }
    end
    function Win:onAreaDraw()
        local ok, msg, how = M.areaDraw(player(self), self.areaSk, self.areaKind, self.areaPrefer)
        if ok and how == "tool" then
            print(TAG .. tostring(msg))
            self:close()
            return
        end
        areaSay(self, ok, msg)
        self:refresh(false)
    end
    function Win:onAreaExtra(key)
        local ok, msg = M.areaExtra(player(self), self.areaSk, self.areaKind, key)
        areaSay(self, ok, msg)
        self:refresh(false)
    end
    function Win:onAreaSelect(id)
        self.areaSel, self.areaArm = id, nil
        self.areaKinds:build()
        self.areaList:build()
    end
    function Win:onAreaPick(id)
        self.areaSel, self.areaArm = id, nil
        if self.areaPick == id then self.areaPick = nil else self.areaPick = id; self.areaList.focus = id end
        self:refresh(false)
    end
    function Win:onAreaAssign(uid)
        local id, sk, kind, pl = self.areaPick, self.areaSk, self.areaKind, player(self)
        if id == nil then return end
        local ok, msg = M.areaAssign(pl, sk, kind, id, uid, function(ok2, msg2)
            pcall(M.showAreas, pl, { sk = sk, kind = kind, id = id, ok = ok2 == true, msg = msg2 })
        end)
        areaSay(self, ok, msg)
        if ok then self.areaPick = nil end
        self.areaList.first = 1
        self:refresh(false)
    end
    function Win:onAreaDelete(id)
        if self.areaArm ~= id then
            self.areaArm, self.areaSel = id, id
            self.areaKinds:build()
            self.areaList:build()
            return
        end
        local ok, msg = M.areaDelete(player(self), self.areaSk, self.areaKind, id)
        self.areaArm = nil
        if ok then self.areaSel, self.areaPick = nil, nil end
        areaSay(self, ok, msg)
        self:refresh(false)
    end

    -- the right-hand buttons' words: whole, or short when the row is tight; Best jobs greyed (with why) without 80
    function Win:btnTitles()
        local short = self.btnShort
        local on = self.workOn
        self.workBtn:setTitle(short and (on and "Work: ON" or "Work: OFF") or (on and "Work days: ON" or "Work days: OFF"))
        self.textBtn:setTitle((short and "Text: " or "Text size: ") .. self.m.key)
        local P = EmpireCrewPlanner
        local has = type(P) == "table" and type(P.open) == "function"
        if type(self.jobsBtn.setEnable) == "function" then self.jobsBtn:setEnable(has) else self.jobsBtn.enable = has end
        self.jobsBtn.tooltip = has and "Best jobs: plans every crew member's job for the chains, bottom-up (water and food"
            .. " first), and lists what you must do for it (an area to draw, a bench to build). One click on Assign all moves everyone."
            or "Best jobs: the job planner isn't loaded (Empire QoL's 80_CrewPlanner)."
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
        UI.buildStock(); UI.buildHands(); UI.buildAreas(); UI.buildWindow()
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

-- the answer of a chain row's step that comes later (a drag tool's Finish, 76 runStep): the window (open again if it
-- stepped aside) on the Economy tab, with the answer above the ledger
function M.showStep(player, ok, msg)
    local win = UI.instance
    if not win then
        if not player then pcall(function() player = getSpecificPlayer(0) end) end
        if not M.open(player) then return false end
        win = UI.instance
    end
    if not win then return false end
    if win.tab ~= "production" then win:showTab("production") end
    win.prodMsg = { ok = ok == true, text = tostring(msg or "") }
    win:refresh(false)
    return true
end

-- (1 Dec 2026) the Work areas tab on a base, a kind and an area (o = { sk, kind, id, pick, prefer, ok, msg }): a
-- refusal's button (63 openAreas), or a drag tool's answer (the window opens again if it stepped aside). pick opens the
-- worker pick on that area, prefer puts that member first in it.
function M.showAreas(player, o)
    o = type(o) == "table" and o or {}
    local win = UI.instance
    if not win then
        if not player then pcall(function() player = getSpecificPlayer(0) end) end
        if not M.open(player) then return false end
        win = UI.instance
    end
    if not win then return false end
    if win.tab ~= "areas" then win:showTab("areas") end
    if o.sk then win.areaSk = o.sk end
    if o.kind then win.areaKind, UI.areaKind = o.kind, o.kind end
    win.areaSel = o.id
    win.areaPick = (o.pick and o.id ~= nil) and o.id or nil
    win.areaArm = nil
    win.areaPrefer = o.prefer
    win.areasMsg = (o.msg ~= nil) and { ok = o.ok, text = tostring(o.msg) } or nil
    if win.areaList then win.areaList.first = 1; win.areaList.focus = o.id end
    if win.areaKinds then win.areaKinds.focus = win.areaKind end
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

print("[EmpireQoL] Crew economy window: Crew | Work areas | Economy | Stock | Hands off (Empire menu > Crew economy)")
