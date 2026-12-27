--[[ The screen. One full-screen widget, rebuilt for each view; rows and pages are computed from
    the space there is, so the same code serves a phone, a 6" reader or a 13" one, either way up. ]]
local Device = require("device")
local Event = require("ui/event")
local FocusManager = require("ui/widget/focusmanager")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local OverlapGroup = require("ui/widget/overlapgroup")
local UIManager = require("ui/uimanager")
local logger = require("logger")
local _ = require("tapadura/i18n")
local Covers = require("tapadura/covers")
local Data = require("tapadura/data")
local HC = require("tapadura/hc")
local Kit = require("tapadura/kit")
local Library = require("tapadura/library")
local Stats = require("tapadura/stats")
local Store = require("tapadura/store")
local Sync = require("tapadura/sync")
local text = require("tapadura/text")
local Screen, S = Device.screen, Kit.S

local Home = FocusManager:extend{ name = "tapadura", covers_fullscreen = true, tab = "home",
    stop_events_propagation = true } -- a tap on an empty spot must not reach the file browser below
Home.instance = nil
Home.CAPTION = 24 -- height of the line under a cover

local TABS = { { "home", "home", "Home" }, { "favorites", "star", "Favorites" }, { "library", "library", "Library" }, { "discover", "discover", "Discover" }, { "progress", "progress", "Progress" } }

function Home:init()
    self.pages, self.stack = {}, {}
    self.lib_view = Store.opt("lib_view", "universe")
    self.key_events = self.key_events or {}
    if Device:hasKeys() then
        self.key_events.GoBack = { { Device.input.group.Back } }
        self.key_events.ShowKoMenu = { { "Menu" } }
        self.key_events.PageFwd = { { Device.input.group.PgFwd } }
        self.key_events.PageBack = { { Device.input.group.PgBack } }
    end
    self:measure()
    self:build()
end

function Home:measure()
    local W, H = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = W, h = H }
    if Device:isTouchDevice() then
        self.ges_events = { SwipeAnywhere = { GestureRange:new{ ges = "swipe", range = self.dimen } } }
    end
    self.m = math.min(S(28), math.floor(W * 0.05))
    self.cw = W - 2 * self.m
    self.top_h, self.nav_h = S(56), S(64)
    self.body_h = H - self.top_h - self.nav_h - S(6)
    self.gap = S(12)
    -- covers as big as lets the home show what is being read and two rows, if that is not too small
    local two = math.floor(((self.body_h - S(200) - 2 * self.gap) / 2 - S(40) - S(6) - S(Home.CAPTION)) / 1.5)
    local max_w = math.floor(self.body_h * 0.42 / 1.5)
    if two >= S(62) then max_w = math.min(max_w, two) end
    self.big = self:columns(S(96), S(13), 3, max_w)
    self.small = self:columns(S(66), S(12), 4, math.floor(self.body_h * 0.30 / 1.5))
end

-- How many covers of about `target` fit, and their exact width
function Home:columns(target, gap, min, max_w)
    max_w = math.max(max_w, S(40))
    target = math.min(target, max_w)
    local n = math.max(min, math.floor((self.cw + gap) / (target + gap)))
    local w = math.floor((self.cw - gap * (n - 1)) / n)
    if w > max_w then
        w = max_w
        if n > 1 then gap = math.min(math.floor((self.cw - n * w) / (n - 1)), gap * 2) end
    end
    return { n = n, w = w, gap = gap, h = math.floor(w * 1.5) }
end

-- Pieces ----------------------------------------------------------------------

function Home:touch(child, tap, hold, invert)
    local t = Kit.Touch:new{ child, tap = tap, hold = hold, invert = invert }
    self.line[#self.line + 1] = t
    return t
end
function Home:button(o)
    local b = Kit.button(o)
    self.line[#self.line + 1] = b
    return b
end
-- keys move over self.layout: one table for each visual line
function Home:newLine() if #self.line > 0 then self.layout[#self.layout + 1] = self.line; self.line = {} end end

function Home:page(key, n)
    local p = self.pages[key] or 1
    if p > n then p = n end
    if p < 1 then p = 1 end
    self.pages[key] = p
    return p
end
function Home:turn(key, n, by)
    local p = (self.pages[key] or 1) + by
    if p > n then p = 1 elseif p < 1 then p = n end
    self.pages[key] = p
    self:build()
    for _i, r in ipairs(self.rows) do
        if r.key == key then -- only that row changed: only that part of the screen is refreshed
            return UIManager:setDirty(self, function() return "ui", r.widget.dimen end)
        end
    end
    UIManager:setDirty(self, "ui")
end
function Home:arrows(key, n)
    local p = self:page(key, n)
    self.pagers[#self.pagers + 1] = { key = key, n = n }
    local w, h = S(46), S(40)
    return Kit.h{ Kit.text(_("%1 of %2", p, n), 14), Kit.space(S(8)),
        self:button{ icon = "left", w = w, h = h, tap = function() self:turn(key, n, -1) end }, Kit.space(S(8)),
        self:button{ icon = "right", w = w, h = h, tap = function() self:turn(key, n, 1) end } }
end

function Home:top(title, right, back)
    local parts = {}
    if back then
        parts[1] = self:button{ icon = "left", icon_size = S(26), w = S(40), plain = true, tap = function() self:onGoBack() end }
    end
    local r = Kit.h{}
    if right then r[#r + 1] = right; r[#r + 1] = Kit.space(S(6)) end
    r[#r + 1] = self:button{ icon = "search", icon_size = S(25), w = S(42), plain = true, tap = function() self:askSearch() end }
    r[#r + 1] = self:button{ icon = "menu", icon_size = S(25), w = S(42), plain = true, tap = function() self:showMenu() end }
    r:resetLayout()
    local lw = back and S(40) or 0
    local t = Kit.text(title, 26, { serif = true, w = self.cw - r:getSize().w - lw - S(8) })
    parts[#parts + 1] = t
    self:newLine()
    return Kit.left(self.cw, self.top_h, Kit.spread(self.cw, Kit.h(parts), r))
end

function Home:nav()
    local n, w = #TABS, math.floor(self.dimen.w / #TABS)
    local g = Kit.h{}
    for i, t in ipairs(TABS) do
        local cw = i == n and self.dimen.w - w * (n - 1) or w
        g[i] = self:touch(Kit.box(Kit.center(cw, self.nav_h, Kit.v{ align = "center", Kit.icon(t[2], S(23)), Kit.gap(S(2)), Kit.text(_(t[3]), 13, { bold = true, w = cw - S(4) }) })),
            function() self:go(t[1]) end, nil, self.tab == t[1])
    end
    self:newLine()
    return Kit.v{ Kit.rule(self.dimen.w, math.max(1, S(2))), g }
end

local function pct(b)
    local p = math.floor((b.pct or 0) * 100)
    return (p < 1 and 1 or p) .. "%"
end

-- For a book the reader does not have. short: under a small cover there is only room for the year
local function lack(h, short)
    if Data.isOut(h) == false then
        local year = tostring(h.year or h.date:sub(1, 4))
        return short and year or _("Out in %1", year)
    end
    return _("Missing")
end

local function wantText(n) return n == 1 and _("Want the missing one") or _("Want the %1 missing", n) end

function Home:stateOf(x)
    if not x.file then return lack(x), true end
    if x.state == "reading" then return pct(x), true end
    if x.state == "read" then return _("Read") end
    if x.state == "paused" then return _("Paused") end
    return _("Not started")
end

-- A cover with its caption. x: local book or Hardcover book. own: the local file of x, if any
function Home:cell(x, col, caption, strong, bar)
    local w = col.w
    local c = Kit.v{ Covers.any(x, w) }
    if bar then c[#c + 1] = Kit.gap(S(3)); c[#c + 1] = Kit.bar(w, S(6), x.pct) end
    if caption then
        c[#c + 1] = Kit.gap(S(3))
        c[#c + 1] = Kit.text(caption, col.w > S(85) and 14 or 13, { bold = strong, gray = not strong, w = w })
    end
    return self:touch(c, function() self:open(x) end, function() self:actions(x) end)
end

function Home:rowHeight(col, bar) return S(40) + S(6) + col.h + S(Home.CAPTION) + (bar and S(9) or 0) end

-- items: list of { x, caption, strong, bar }; only the visible page is built
function Home:row(title, sub, items, col, key, o)
    o = o or {}
    local n = math.max(1, math.ceil(#items / col.n))
    local right = n > 1 and self:arrows(key, n) or Kit.space(0)
    local tw = self.cw - right:getSize().w - S(10)
    local t = Kit.text(title, 18, { bold = true, w = sub and math.floor(tw * 0.75) or tw })
    if o.tap then t = Kit.v{ t, Kit.rule(t:getSize().w, S(2)) } end
    local head = Kit.h{ o.tap and self:touch(t, o.tap) or t }
    if sub and sub ~= "" then
        local rest = tw - t:getSize().w - S(10)
        if rest > S(40) then head[2] = Kit.space(S(10)); head[3] = Kit.text(sub, 14, { gray = true, w = rest }) end
    end
    self:newLine()
    local p, line = self:page(key, n), Kit.h{ align = "top" }
    for i = (p - 1) * col.n + 1, math.min(#items, p * col.n) do
        local it = items[i]
        if #line > 0 then line[#line + 1] = Kit.space(col.gap) end
        line[#line + 1] = it.widget and it.widget() or self:cell(it.x, col, it.caption, it.strong, it.bar)
    end
    self:newLine()
    local group = Kit.box(Kit.v{ Kit.left(self.cw, S(40), Kit.spread(self.cw, head, right)), Kit.gap(S(6)), line }) -- a frame knows where it was painted
    self.rows[#self.rows + 1] = { widget = group, key = key, n = n, h = self:rowHeight(col, o.bar) }
    return group
end

--[[ flow(sections, key): sections = { { h =, build = } }. Puts as many as fit on each page.
    Returns the widgets of the current page and the number of pages. ]]
function Home:flow(sections, key, avail, gap)
    avail, gap = avail or self.body_h, gap or self.gap
    local pages, used = { {} }, 0
    for _i, s in ipairs(sections) do
        local need = s.h + (#pages[#pages] > 0 and gap or 0)
        if #pages[#pages] > 0 and used + need > avail then pages[#pages + 1] = {}; used = 0; need = s.h end
        table.insert(pages[#pages], s)
        used = used + need
    end
    local n = #pages
    local out = Kit.v{}
    for i, s in ipairs(pages[self:page(key, n)]) do
        if i > 1 then out[#out + 1] = Kit.gap(gap) end
        out[#out + 1] = s.build()
    end
    return out, n
end

function Home:message(title, body, buttons, sub)
    local v = Kit.v{ Kit.gap(math.floor(self.body_h * 0.10)), Kit.para(title, 25, self.cw, { serif = true, lh = 0.15 }), Kit.gap(S(16)), Kit.para(body, 17, self.cw, { lh = 0.4 }) }
    if sub then v[#v + 1] = Kit.gap(S(12)); v[#v + 1] = Kit.para(sub, 17, self.cw, { lh = 0.4 }) end
    for i, b in ipairs(buttons or {}) do
        v[#v + 1] = Kit.gap(S(i == 1 and 22 or 12))
        v[#v + 1] = self:button{ text = b[1], size = 16, h = S(48), padx = S(20), on = i == 1, tap = b[2], max_w = self.cw - S(44) }
        self:newLine()
    end
    return v
end

local ERRORS = { offline = "You are offline", bad_token = "Hardcover did not accept your key", no_token = "Connect Hardcover to discover books" }
function Home:errorText(err) return ERRORS[err] or "Hardcover is not answering" end

function Home:when(t)
    if not t or t == 0 then return _("never") end
    local hm = os.date("%H:%M", t)
    local today = Stats.midnight(os.time())
    if t >= today then return _("today at %1", hm) elseif t >= today - 86400 then return _("yesterday at %1", hm) end
    return os.date("%d/%m", t)
end

-- Views -------------------------------------------------------------------------

function Home:seriesLine(b)
    local s = b.series and Library.groups.by_series[b.series]
    if not s or #s.books < 2 then return b.series and b.series ~= b.title and _("Series: %1", b.series) or nil end
    local nxt
    for i, x in ipairs(s.books) do if x == b then nxt = s.books[i + 1] end end
    return nxt and _("Next: %1", nxt.title) or _("Series: %1", b.series)
end

function Home:view_home()
    local reading = Library.reading()
    local goal_day = Stats.dayGoal()
    local ok, today = pcall(Stats.today)
    today = ok and today or 0
    local gw = S(150)
    local gt = Kit.text(_("Today: %1 of %2 pages", today, goal_day), 13, { bold = true })
    gw = math.max(gw, gt:getSize().w)
    local goal = self:touch(Kit.v{ align = "right", gt, Kit.gap(S(3)), Kit.bar(gw, S(8), today / math.max(1, goal_day)) }, function() self:go("progress") end)
    local show_goal = self.cw > S(420)
    local books = Library.get()
    if #books == 0 then
        return { title = _("Tapadura"), body = self:message(_("No books in %1", Library.home()), _("Copy some to that folder, or choose another one in the file browser."), { { _("Open the file browser"), function() self:toFiles() end } }) }
    end
    local sections = {}
    local b = reading[1]
    if b then
        local cover_w = math.min(S(132), math.floor(self.body_h * 0.36 / 1.5), math.floor(self.cw * 0.34))
        local h = math.floor(cover_w * 1.5)
        sections[1] = { h = h, build = function()
            local w = self.cw - cover_w - S(20)
            local info = Kit.v{ Kit.para(b.title, 24, w, { serif = true, max_h = math.floor(h * 0.36), lh = 0.1 }), Kit.gap(S(4)), Kit.text((b.authors or ""):gsub("\n", ", "), 16, { w = w }) }
            local sl = self:seriesLine(b)
            if sl then info[#info + 1] = Kit.gap(S(2)); info[#info + 1] = Kit.text(sl, 15, { gray = true, w = w }) end
            local pages = b.pages
            local pos = pages and pages > 0 and _("Page %1 of %2 (%3)", math.max(1, math.floor(pages * b.pct + 0.5)), pages, pct(b)) or pct(b)
            local btn = self:button{ text = _("Keep reading"), size = 16, h = S(46), padx = S(20), on = true, tap = function() self:open(b) end }
            local low = Kit.v{ Kit.bar(w, S(12), b.pct, S(2)), Kit.gap(S(4)), Kit.text(pos, 15, { w = w }), Kit.gap(S(8)), btn }
            local free = math.max(S(4), h - info:getSize().h - low:getSize().h)
            local cover = self:touch(Covers.own(b, cover_w), function() self:open(b) end, function() self:actions(b) end)
            self:newLine()
            return Kit.h{ align = "top", cover, Kit.space(S(20)), Kit.v{ info, Kit.gap(free), low } }
        end }
        sections[1].h = math.max(h, S(190))
    else
        sections[1] = { h = S(150), build = function()
            local v = Kit.v{ Kit.para(_("Nothing started yet"), 24, self.cw, { serif = true }), Kit.gap(S(6)), Kit.para(_("Choose one from your library."), 16, self.cw), Kit.gap(S(12)), self:button{ text = _("Go to my library"), size = 16, h = S(46), on = true, tap = function() self:go("library") end } }
            self:newLine()
            return v
        end }
    end
    local rh = self:rowHeight(self.big)
    if #reading > 1 then
        local items = {}
        for i = 2, #reading do items[#items + 1] = { x = reading[i], caption = pct(reading[i]) } end
        sections[#sections + 1] = { h = rh, build = function() return self:row(_("Also started"), nil, items, self.big, "h_started") end }
    end
    local want = Data.want()
    if #want > 0 then
        local owned, items = Data.owned(), {}
        for _i, h in ipairs(want) do
            local own = owned[h.id]
            if not own or own.state == "new" then items[#items + 1] = { x = own or h, caption = own and _("You have it") or lack(h), strong = not own } end
        end
        if #items > 0 then sections[#sections + 1] = { h = rh, build = function() return self:row(_("To read next"), _("your Hardcover list"), items, self.big, "h_want") end } end
    end
    local nxt = {}
    for _i, x in ipairs(Library.nextInSeries()) do
        local cap = x.after and (x.after.index and _("After %1", (tostring(x.after.index):gsub("%.0$", ""))) or _("Next")) or _("First of %1", x.of)
        nxt[#nxt + 1] = { x = x.book, caption = cap }
    end
    if #nxt > 0 then sections[#sections + 1] = { h = rh, build = function() return self:row(_("Next in your series"), nil, nxt, self.big, "h_next") end } end
    local body, n = self:flow(sections, "home")
    return { title = _("Reading"), right = show_goal and goal or nil, body = body, pages = n, key = "home" }
end

function Home:favorites()
    local RC = require("readcollection")
    local list, seen = {}, {}
    for _i, it in ipairs(RC:getOrderedCollection(RC.default_collection_name or "favorites") or {}) do
        local b = Library.by_file[it.file]
        if b and not seen[b.file] then seen[b.file] = true; list[#list + 1] = b end
    end
    local owned = Data.owned()
    for id in pairs(Store.opt("fav_missing", {})) do
        local h = Data.book(id)
        local own = h and owned[h.id]
        if own then if not seen[own.file] then list[#list + 1] = own end elseif h then list[#list + 1] = h end
    end
    return list
end

function Home:toggle(key)
    local list = Store.opt("list_" .. key, key == "all")
    local set = function(v) return function() Store.setOpt("list_" .. key, v); self:update() end end
    return Kit.h{ self:button{ icon = "library", icon_size = S(20), w = S(44), h = S(42), on = not list, tap = set(false) }, self:button{ icon = "list", icon_size = S(20), w = S(44), h = S(42), on = list, tap = set(true) } }, list
end

-- list line: tiny cover, title, state / metadata, file name
function Home:line_item(x, title, meta, right, file, strong, tap, hold)
    local h, cw = S(46), S(27)
    local w = self.cw - cw - S(12)
    local r = Kit.text(right or "", 14, { bold = strong })
    local t = Kit.text(title, 16, { bold = true, w = w - r:getSize().w - S(12) })
    local m = Kit.text(meta or "", 13, { w = file and math.floor(w * 0.6) or w })
    local low = m
    if file then
        local f = Kit.text(file, 11, { gray = true, w = math.max(S(20), w - m:getSize().w - S(14)) })
        low = Kit.spread(w, m, f)
    end
    local c = Kit.v{ Kit.left(self.cw, h - 1, Kit.h{ Covers.any(x, cw), Kit.space(S(12)), Kit.v{ Kit.spread(w, t, r), Kit.gap(S(1)), low } }), Kit.rule(self.cw, 1, Kit.LINE) }
    local ti = self:touch(c, tap or function() self:open(x) end, hold or function() self:actions(x) end)
    self:newLine()
    return ti
end

function Home:metaOf(b)
    local a = b.file and text.firstAuthor(b.authors) or b.author or ""
    local s
    if b.series and b.file then s = b.series .. (b.index and " " .. (tostring(b.index):gsub("%.0$", "")) or "")
    elseif b.series and b.series[1] then s = b.series[1].name end
    if s then return a ~= "" and a .. " · " .. s or s end
    return a .. (b.universe and " · " .. b.universe or "")
end

-- a page of books, as covers or as a list
function Home:shelf(books, key, list, avail)
    avail = avail or self.body_h
    local per
    if list then per = math.max(1, math.floor(avail / S(46)))
    else
        local rh = self.big.h + S(Home.CAPTION) + S(10)
        per = self.big.n * math.max(1, math.floor((avail + S(10)) / rh))
    end
    local n = math.max(1, math.ceil(#books / per))
    local p = self:page(key, n)
    local v, line = Kit.v{}, nil
    for i = (p - 1) * per + 1, math.min(#books, p * per) do
        local b = books[i]
        local st, strong = self:stateOf(b)
        if list then
            v[#v + 1] = self:line_item(b, b.title, self:metaOf(b), st, b.name, strong)
        else
            if not line or #line >= self.big.n * 2 - 1 then
                if line then v[#v + 1] = Kit.gap(S(10)); self:newLine() end
                line = Kit.h{ align = "top" }
                v[#v + 1] = line
            end
            if #line > 0 then line[#line + 1] = Kit.space(self.big.gap) end
            line[#line + 1] = self:cell(b, self.big, st, strong)
        end
    end
    self:newLine()
    return v, n
end

function Home:view_favorites()
    local tg, list = self:toggle("fav")
    local books = self:favorites()
    local hint = Kit.para(_("To add or remove one, press and hold any book. You can also mark the ones you don't have yet."), 15, self.cw, { gray = true, lh = 0.35 })
    local hh = hint:getSize().h + S(14)
    local body, n = self:shelf(books, "fav", list, self.body_h - hh)
    local v = Kit.v{ body, Kit.gap(#books > 0 and S(14) or 0), hint }
    return { title = _("Favorites"), right = tg, body = v, pages = n, key = "fav" }
end

function Home:booksLabel(g)
    if #g.books == 1 then return _("1 book") end
    if g.read == 0 then return _("%1 books, none read", #g.books) end
    return _("%1 books, %2 read", #g.books, g.read)
end

-- The books of a series in reading order, with the gaps Hardcover knows about
function Home:withGaps(g)
    local hs = Data.seriesFor(g)
    local items, missing = {}, {}
    local col = self.small
    local by_pos, used = {}, {}
    for _i, b in ipairs(g.books) do if b.index then by_pos[b.index] = by_pos[b.index] or b end end
    local owned = Data.owned()
    local function add(b)
        used[b] = true
        local i = b.index and (tostring(b.index):gsub("%.0$", "")) .. " · " or ""
        local st = b.state == "reading" and pct(b) or b.state == "read" and _("Read") or _("Have")
        items[#items + 1] = { x = b, caption = i .. st, strong = b.state == "reading", pos = b.index or 1e6 }
    end
    for _i, b in ipairs(g.books) do add(b) end
    if hs then
        for _i, x in ipairs(hs.books) do
            local h = Data.book(x.id)
            if h and Data.isOut(h) and not owned[x.id] and not by_pos[x.pos] then
                missing[#missing + 1] = h
                items[#items + 1] = { x = h, caption = x.pos .. " · " .. _("Missing"), strong = true, pos = x.pos }
            end
        end
        table.sort(items, function(a, b) return a.pos < b.pos end)
    end
    return items, missing, hs and #g.books + #missing or #g.books, col
end

function Home:groupRow(g, key)
    local items, missing, total = {}, {}, #g.books
    if g.kind == "series" then items, missing, total = self:withGaps(g)
    else
        -- a universe shows the start of each of its series first
        local seen = {}
        for _i, s in ipairs(g.groups) do seen[s.books[1]] = true; items[#items + 1] = { x = s.books[1] } end
        for _i, b in ipairs(g.books) do if not seen[b] then items[#items + 1] = { x = b } end end
        for _i, it in ipairs(items) do
            it.caption, it.strong = self:stateOf(it.x)
            if it.x.state == "new" then it.caption = _("You have it") end
        end
    end
    -- open the row where the reader is
    if not self.pages[key] and g.kind == "series" then
        for i, it in ipairs(items) do if it.x.state == "reading" then self.pages[key] = math.ceil(i / self.small.n) end end
    end
    local sub = #missing > 0 and _("have %1 of %2", #g.books, total) or self:booksLabel(g)
    if #missing > 0 and #items % self.small.n ~= 0 then
        local w, h = self.small.w, self.small.h
        items[#items + 1] = { widget = function()
            return self:touch(Kit.box(Kit.center(w - 2 * S(2), h - 2 * S(2), Kit.para(wantText(#missing), 12, w - S(12), { bold = true, align = "center" })), { border = S(2) }), function() self:wantAll(missing) end)
        end }
    end
    return self:row(g.name, sub, items, self.small, key, { tap = function() self:push{ view = "group", group = g.name, kind = g.kind } end })
end

function Home:view_library()
    local G = Library.get() and Library.groups
    local names = { { "universe", _("Universes"), G.universes }, { "series", _("Series"), G.series }, { "loose", _("Loose"), G.loose }, { "all", _("All"), nil } }
    local view = self.lib_view
    if view == "universe" and #G.universes == 0 then view = "series" end
    local chips, data = Kit.h{}, nil
    for _i, x in ipairs(names) do
        if #chips > 0 then chips[#chips + 1] = Kit.space(S(7)) end
        chips[#chips + 1] = self:button{ text = x[2], on = view == x[1], padx = S(11), size = 14, tap = function() self.lib_view = x[1]; Store.setOpt("lib_view", x[1]); self:update() end }
        if x[1] == view then data = x[3] end
    end
    local filter = Store.opt("filter", "all")
    local tg, list = self:toggle(view)
    local right = Kit.h{ self:button{ icon = "filter", icon_size = S(22), w = S(42), plain = filter == "all", on = filter ~= "all", tap = function() self:askFilter() end }, Kit.space(S(4)), tg }
    local bar
    local bar_h = S(44)
    if chips:getSize().w + right:getSize().w > self.cw then
        bar = Kit.v{ chips, Kit.gap(S(6)), right }
        bar_h = S(94)
    else bar = Kit.spread(self.cw, chips, right) end
    self:newLine()
    local avail = self.body_h - bar_h - S(10)
    local function pass(b)
        return filter == "all" or (filter == "unread" and b.state == "new") or (filter == "reading" and b.state == "reading") or (filter == "read" and b.state == "read")
    end
    local body, n
    if view == "all" or view == "loose" then
        local books = {}
        for _i, b in ipairs(view == "all" and Library.recentFirst() or data) do if pass(b) then books[#books + 1] = b end end
        body, n = self:shelf(books, "lib_" .. view, list, avail)
    else
        local groups = {}
        for _i, g in ipairs(data) do
            local hit = filter == "all"
            if not hit then for _j, b in ipairs(g.books) do if pass(b) then hit = true; break end end end
            if hit then groups[#groups + 1] = g end
        end
        if list then
            local per = math.max(1, math.floor(avail / S(46)))
            n = math.max(1, math.ceil(#groups / per))
            local p = self:page("lib_" .. view, n)
            body = Kit.v{}
            for i = (p - 1) * per + 1, math.min(#groups, p * per) do
                local g = groups[i]
                local meta
                if g.kind == "universe" then
                    local t = {}
                    for _j, s in ipairs(g.groups) do if s.name ~= "" and #t < 4 then t[#t + 1] = s.name end end
                    meta = table.concat(t, ", ")
                else meta = (g.nauthors > 1 and "" or g.author or "") .. (g.universe and ((g.nauthors > 1 or not g.author) and "" or " · ") .. g.universe or "") end
                local r = #g.books == 1 and _("1 book") or _("%1 books", #g.books)
                if g.kind == "series" then
                    local _i2, missing, total = self:withGaps(g)
                    if #missing > 0 then r = #missing == 1 and _("%1 of %2, 1 missing", #g.books, total) or _("%1 of %2, %3 missing", #g.books, total, #missing) end
                end
                local go = function() self:push{ view = "group", group = g.name, kind = g.kind } end
                body[#body + 1] = self:line_item(g.books[1], g.name, meta, r, nil, false, go, go)
            end
        else
            local sections, h = {}, self:rowHeight(self.small)
            for _i, g in ipairs(groups) do sections[#sections + 1] = { h = h, build = function() return self:groupRow(g, "g_" .. g.kind .. g.name) end } end
            body, n = self:flow(sections, "lib_" .. view, avail, S(8))
        end
    end
    return { title = _("Library"), body = Kit.v{ bar, Kit.gap(S(10)), body }, pages = n, key = "lib_" .. view }
end

-- Series of the same universe the reader has nothing of, from what Hardcover already told us
function Home:universeIdeas(name)
    local Groups = require("tapadura/groups")
    local owned, by, out = Data.owned(), {}, {}
    local mine, want = {}, nil
    for _i, b in ipairs(Library.get()) do
        local h = b.link and Data.book(b.link.id)
        for _j, s in ipairs(h and h.series or {}) do mine[s.id] = true end
    end
    for _k, h in pairs(Store.cache("books", {})) do
        if not owned[h.id] and h.series and Data.isOut(h) ~= false and h.status ~= Data.READ and h.status ~= Data.IGNORED then
            for _j, s in ipairs(h.series) do
                if not mine[s.id] and s.count >= 2 and Groups.universeOf({ series = s.name, title = "", authors = h.author }, _.spanish()) == name then
                    if not by[s.id] then by[s.id] = { id = s.id, name = s.name, books = {} }; out[#out + 1] = by[s.id] end
                    table.insert(by[s.id].books, { h = h, pos = s.pos or 99 })
                end
            end
        end
    end
    for _i, u in ipairs(require("tapadura/universes")) do
        if u.name == name or u.en == name then
            for _j, id in ipairs(u.suggest or {}) do
                local s = Store.cache("series", {})[tostring(id)]
                if s and not (by[id] and #by[id].books >= #s.books) then
                    local list = {}
                    for _k, x in ipairs(s.books) do
                        local h = Data.book(x.id)
                        if h and Data.isOut(h) and not owned[x.id] and h.status ~= Data.READ and h.status ~= Data.IGNORED then list[#list + 1] = { h = h, pos = x.pos } end
                    end
                    if by[id] then if #list > 0 then by[id].books = list end elseif #list > 0 then by[id] = { id = id, name = s.name, books = list }; out[#out + 1] = by[id] end
                elseif not s then want = want or {}; want[#want + 1] = id end
            end
        end
    end
    for _i, s in ipairs(out) do table.sort(s.books, function(a, b) return a.pos < b.pos end) end
    table.sort(out, function(a, b) if #a.books ~= #b.books then return #a.books > #b.books end; return a.name < b.name end)
    return out, want
end

function Home:view_group(v)
    local G = Library.get() and Library.groups
    local g = (v.kind == "universe" and G.by_universe or G.by_series)[v.group]
    if not g then return { title = v.group, back = true, body = Kit.v{} } end
    local col = self.small
    local sections = {}
    local line_h = col.h + S(22)
    local function books_line(items)
        local l = Kit.h{ align = "top" }
        for i, it in ipairs(items) do
            if i > 1 then l[#l + 1] = Kit.space(col.gap) end
            l[#l + 1] = self:cell(it.x, col, it.caption, it.strong)
        end
        return l
    end
    local function block(name, items, w) -- a titled group of covers
        if name == "" then return books_line(items) end -- the group goes on from the line above
        return Kit.v{ Kit.text(name, 15, { bold = true, w = w }), Kit.gap(S(2)), Kit.rule(w, 1), Kit.gap(S(4)), books_line(items) }
    end
    local blocks = {}
    local function add(name, items)
        for i = 1, #items, col.n do
            local part = {}
            for j = i, math.min(#items, i + col.n - 1) do part[#part + 1] = items[j] end
            local bl = { name = i == 1 and name or "", items = part, w = #part * (col.w + col.gap) - col.gap }
            if bl.name ~= "" then -- wide enough for its name
                local t = Kit.text(bl.name, 15, { bold = true })
                bl.w = math.max(bl.w, math.min(t:getSize().w, self.cw))
                t:free()
            end
            blocks[#blocks + 1] = bl
        end
    end
    if g.kind == "universe" then
        for _i, s in ipairs(g.groups) do
            local items, whole = {}, G.by_series[s.name]
            if whole and #whole.books == #s.books then items = self:withGaps(whole) -- with what is missing
            else
                for i, b in ipairs(s.books) do
                    local st, strong = self:stateOf(b)
                    items[i] = { x = b, caption = b.state == "new" and tostring(i) or st, strong = strong }
                end
            end
            add(s.name == "" and _("Standalone") or s.name, items)
        end
    else
        local items, missing = self:withGaps(g)
        add(self:booksLabel(g), items)
        if #missing > 0 then
            sections[1] = { h = S(48), build = function() local b = self:button{ text = wantText(#missing), tap = function() self:wantAll(missing) end }; self:newLine(); return b end }
        end
    end
    -- short groups share a line
    local sep = S(26)
    local i = 1
    while blocks[i] do
        local line, used = { blocks[i] }, blocks[i].w
        while blocks[i + 1] and used + sep + blocks[i + 1].w <= self.cw do
            i = i + 1
            line[#line + 1] = blocks[i]
            used = used + sep + blocks[i].w
        end
        i = i + 1
        sections[#sections + 1] = { h = line_h + (line[1].name == "" and #line == 1 and 0 or S(28)), build = function()
            local h = Kit.h{ align = "top" }
            for k, b in ipairs(line) do
                if k > 1 then h[#h + 1] = Kit.space(sep) end
                h[#h + 1] = block(b.name, b.items, b.w)
            end
            self:newLine()
            return h
        end }
    end
    if g.kind == "universe" then
        local ideas, want = self:universeIdeas(g.name)
        if want and not v.asked then
            v.asked = true
            Data.seriesBooks(want, function(err) if not err then Store.flushCache(); self:updateIf(v) end end)
        end
        for k, s in ipairs(ideas) do
            if k > 4 then break end
            local items = {}
            for _i, x in ipairs(s.books) do items[#items + 1] = { x = x.h, caption = (x.pos < 99 and (tostring(x.pos):gsub("%.0$", "")) .. " · " or "") .. _("Missing"), strong = true } end
            sections[#sections + 1] = { h = self:rowHeight(col), build = function() return self:row(_("Not in your library: %1", s.name), nil, items, col, "idea" .. s.id) end }
        end
    end
    local body, n = self:flow(sections, "group" .. g.name, nil, S(10))
    return { title = g.name, back = true, body = body, pages = n, key = "group" .. g.name, note = _("%1 of %2 read", g.read, #g.books) }
end

function Home:notice(t, label, tap)
    local b = label and self:button{ text = label, tap = tap }
    local w = self.cw - 2 * S(14) - (b and b:getSize().w + S(12) or 0)
    local p = Kit.para(t, 15, w, { lh = 0.3 })
    local h = Kit.h{ p }
    if b then h[2] = Kit.space(S(12)); h[3] = b end
    self:newLine()
    return Kit.box(h, { border = S(2), pad = S(12) })
end

function Home:jobNotice()
    local j = Data.job
    if j then return self:notice(_("Linking %1 of %2", math.min(j.done + 1, j.total), j.total), _("Stop"), function() j.stop = true end) end
    local r = Data.toReview()
    if #r > 0 then return self:notice(_("Review %1 books", #r), _("Open"), function() self:push{ view = "review" } end) end
end

function Home:unlinked()
    local n = 0
    for _i, b in ipairs(Library.get()) do if not b.link then n = n + 1 end end
    return n
end

function Home:view_discover()
    local st = HC.status
    if not Store.token() then
        return { title = _("Discover"), body = self:message(_("Connect Hardcover to discover books"), _("With your account you will see similar books, what is missing in your series and your reading list. Your progress is saved there too.\n\nYour library works the same without it."),
            { { _("Connect my account"), function() self:askToken() end }, { _("Go to my library"), function() self:go("library") end } }) }
    elseif st == "bad_token" then
        local p = Sync.pending()
        return { title = _("Discover"), body = self:message(_("Hardcover did not accept your key"), _("It may have expired. Create a new one at hardcover.app/account/api and paste it here."),
            { { _("Paste a new key"), function() self:askToken() end }, { _("Go to my library"), function() self:go("library") end } }, p > 0 and _("%1 changes are saved. They will be sent as soon as you connect.", p) or nil) }
    end
    local owned, sections = Data.owned(), {}
    local rh = self:rowHeight(self.big)
    local function item(h, cap)
        local own = owned[h.id]
        return { x = own or h, caption = own and _("You have it") or cap or lack(h), strong = not own }
    end
    local sims = {}
    for _i, s in ipairs(Data.seeds()) do
        local items = {}
        for _j, h in ipairs(Data.similarTo(s.h, 10, true)) do items[#items + 1] = item(h) end
        if #items > 0 then sims[#sims + 1] = { h = rh, build = function() return self:row(_("Similar to %1", s.book.title), nil, items, self.big, "sim" .. s.h.id) end } end
    end
    local inc = {}
    for _i, x in ipairs(Data.incomplete()) do inc[#inc + 1] = item(x.next.h) end
    if sims[1] then sections[#sections + 1] = sims[1] end
    if #inc > 0 then sections[#sections + 1] = { h = rh, build = function() return self:row(_("Complete your series"), nil, inc, self.big, "inc") end } end
    for i = 2, #sims do sections[#sections + 1] = sims[i] end
    local offline = st == "offline" or st == "error" or st == "limited"
    if #sections == 0 then
        if offline then
            return { title = _("Discover"), body = self:message(_(st == "offline" and "You are offline" or "Hardcover is not answering"), _("Discover needs a connection the first time. Your library, favorites and progress work as always."), { { _("Retry"), function() self:refresh(true) end } }) }
        end
        if Data.refreshing or Data.job then
            local j = Data.job
            return { title = _("Discover"), body = self:message(j and _("Linking %1 of %2", math.min(j.done + 1, j.total), j.total) or _("Updating…"), _("Linking them is what makes suggestions possible. It takes about two seconds a book and you can keep reading meanwhile."), j and { { _("Stop"), function() j.stop = true end } } or nil) }
        end
        return { title = _("Discover"), body = self:message(_("Your books are not linked with Hardcover yet"), _("Linking them is what makes suggestions possible. It takes about two seconds a book and you can keep reading meanwhile."), { { _("Link my library"), function() self:linkAll() end } }) }
    end
    local head
    if offline then
        head = self:notice(_(st == "offline" and "You are offline. This is the last thing saved, %1." or "Hardcover is not answering. This is the last thing saved, %1.", self:when(Store.cache("at"))), _("Retry"), function() self:refresh(true) end)
    else
        head = self:jobNotice()
        if not head and self:unlinked() > 5 then head = self:notice(_("Your books are not linked with Hardcover yet"), _("Link my library"), function() self:linkAll() end) end
    end
    local hh = head and head:getSize().h + self.gap or 0
    local body, n = self:flow(sections, "disc", self.body_h - hh, S(10))
    local v = Kit.v{}
    if head then v[1] = head; v[2] = Kit.gap(self.gap) end
    v[#v + 1] = body
    local note = Data.refreshing and _("Updating…") or offline and _("Offline") or nil
    return { title = _("Discover"), body = v, pages = n, key = "disc", note = note }
end

local MONTHS = { "E", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D" }
local MONTHS_EN = { "J", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D" }
local DAYS = { "D", "L", "M", "M", "J", "V", "S" }
local DAYS_EN = { "S", "M", "T", "W", "T", "F", "S" }

function Home:chart(r, w, h)
    local max = math.max(1, r.kind == "year" and 1 or Stats.dayGoal())
    for _i, b in ipairs(r.bars) do max = math.max(max, b.pages) end
    local n = #r.bars
    local slot = math.floor(w / n)
    local bw = math.max(S(3), math.floor(slot * (n > 12 and 0.7 or 0.6)))
    local lab, num = S(20), n <= 12 and S(20) or 0
    local g = Kit.h{ align = "bottom" }
    local es = _.spanish()
    for i, b in ipairs(r.bars) do
        local bh = b.pages > 0 and math.max(S(2), math.floor((h - lab - num) * b.pages / max)) or math.max(1, S(1))
        local label = ""
        if r.kind == "week" then label = (es and DAYS or DAYS_EN)[b.wday] .. " " .. b.day
        elseif r.kind == "month" then label = (i == 1 or i % 5 == 0) and tostring(b.day) or ""
        else label = (es and MONTHS or MONTHS_EN)[b.month] end
        local c = Kit.v{ align = "center" }
        if num > 0 then c[1] = Kit.center(slot, num, Kit.text(b.future and "" or tostring(b.pages), 14, { bold = true })) end
        c[#c + 1] = Kit.rule(bw, bh)
        c[#c + 1] = Kit.center(slot, lab, Kit.text(label, n > 12 and 11 or 13))
        g[#g + 1] = c
    end
    return require("ui/widget/container/bottomcontainer"):new{ dimen = Geom:new{ w = w, h = h }, g }
end

function Home:view_progress()
    local kind = self.range or "week"
    local back = self.back or 0
    local r = Stats.range(kind, back)
    local chips = Kit.h{}
    for _i, x in ipairs({ { "week", _("Week") }, { "month", _("Month") }, { "year", _("Year") } }) do
        if #chips > 0 then chips[#chips + 1] = Kit.space(S(8)) end
        chips[#chips + 1] = self:button{ text = x[2], on = kind == x[1], tap = function() self.range, self.back = x[1], 0; self:update() end }
    end
    local move = function(by) return function() self.back = math.max(0, back + by); self:update() end end
    local label = kind == "week" and os.date("%d/%m", r.from) .. " - " .. os.date("%d/%m", r.to - 43200) or kind == "month" and os.date("%m/%Y", r.from) or os.date("%Y", r.from)
    local ar = Kit.h{ Kit.text(label, 15), Kit.space(S(8)), self:button{ icon = "left", w = S(46), h = S(40), tap = move(1) }, Kit.space(S(8)), self:button{ icon = "right", w = S(46), h = S(40), tap = move(-1) } }
    self:newLine()
    local wide = self.dimen.w > self.dimen.h
    local W = wide and math.floor((self.cw - S(30)) * 0.55) or self.cw
    local W2 = wide and self.cw - W - S(30) or self.cw
    local chart_h = wide and self.body_h - S(150) or math.min(S(240), math.floor(self.body_h * 0.36))
    local a = Kit.v{ Kit.text(_("You read %1 of %2 days", r.active, r.days), 20, { bold = true, w = W }), Kit.gap(S(8)), self:chart(r, W, chart_h), Kit.rule(W, S(2)), Kit.gap(S(6)),
        Kit.para(kind == "year" and _("Pages a month.") or _("Pages a day. Your goal is %1, and you met it on %2 days.", Stats.dayGoal(), r.met), 15, W, { lh = 0.3 }) }
    local mins = math.floor(r.secs / 60 + 0.5)
    local time = mins >= 60 and string.format("%d h %d min", math.floor(mins / 60), mins % 60) or mins .. " min"
    local cell_w = math.floor(W2 / 3)
    local function stat(big, small) return Kit.v{ Kit.text(big, 26, { serif = true, w = cell_w - S(6) }), Kit.text(small, 15, { gray = true, w = cell_w - S(6) }), Kit.rule(cell_w, 0) } end
    local year = os.date("%Y")
    local done, goal = 0, Stats.yearGoal()
    for _i, b in ipairs(Library.get()) do if b.state == "read" and b.last > 0 and os.date("%Y", b.last) == year then done = done + 1 end end
    local bx = math.min(S(28), math.floor(W2 * 0.45 / math.min(goal, 12)) - S(6))
    local boxes = Kit.h{}
    if goal <= 12 then
        for i = 1, goal do
            if i > 1 then boxes[#boxes + 1] = Kit.space(S(6)) end
            boxes[#boxes + 1] = i <= done and Kit.rule(bx, math.floor(bx * 1.45)) or Kit.Dashed:new{ w = bx, h = math.floor(bx * 1.45), pad = 0 }
        end
    else boxes[1] = Kit.bar(math.floor(W2 * 0.4), S(12), done / goal, S(2)) end
    local pend = Sync.pending()
    local note = (not Store.token() or not Store.opt("send_progress", true)) and _("Without Hardcover: your progress stays on this device.")
        or pend == 1 and _("1 change waiting for a connection.") or pend > 1 and _("%1 changes waiting for a connection.", pend) or _("Hardcover up to date.") .. " " .. _("Last sent: %1.", self:when(Store.queue("last_sent")))
    local gb = self:button{ text = _("Change goals"), size = 16, h = S(46), tap = function() self:askGoals() end }
    self:newLine()
    local bt = Kit.text(_("%1 of %2 books in %3", done, goal, year), 19, { bold = true, w = W2 - boxes:getSize().w - S(8) })
    local b = Kit.v{ Kit.h{ stat(time, _("of reading")), stat(tostring(r.pages), _("pages")), stat(tostring(r.best), _("your best day")) }, Kit.gap(S(12)), Kit.rule(W2, 1, Kit.LINE), Kit.gap(S(12)),
        Kit.spread(W2, Kit.v{ bt, Kit.text(_("Your yearly goal"), 15, { gray = true }) }, boxes), Kit.gap(S(12)), Kit.rule(W2, 1, Kit.LINE), Kit.gap(S(12)),
        Kit.h{ gb, Kit.space(S(14)), Kit.para(note, 14, W2 - gb:getSize().w - S(14), { lh = 0.25 }) } }
    local head = Kit.spread(self.cw, chips, ar)
    if chips:getSize().w + ar:getSize().w > self.cw then head = Kit.v{ chips, Kit.gap(S(8)), ar } end
    local body = wide and Kit.h{ align = "top", a, Kit.space(S(30)), b } or Kit.v{ a, Kit.gap(S(12)), Kit.rule(W, 1, Kit.LINE), Kit.gap(S(12)), b }
    return { title = _("Progress"), body = Kit.v{ head, Kit.gap(S(14)), body } }
end

-- The look of the text, for every book, with a sample
local SAMPLE_ES = "La transformación tuvo lugar sobre las dos y veintitrés de la mañana. Hasta donde yo sé, nadie estaba despierto para verla. Cuando salió el sol, la ciudad entera había cambiado de lugar."
local SAMPLE_EN = "It happened a little after two in the morning. As far as I know, nobody was awake to see it. By the time the sun came up, the whole city had changed places."

function Home:view_look()
    local Look = require("tapadura/look")
    local on = Look.on()
    local v = Kit.v{}
    local label_w = math.floor(self.cw * 0.5)
    local function line(name, right, sub)
        local l = Kit.v{ Kit.text(name, 16, { bold = true, w = label_w }) }
        if sub then l[2] = Kit.para(sub, 13, self.cw - right:getSize().w - S(14), { gray = true, lh = 0.2 }) end
        v[#v + 1] = Kit.left(self.cw, math.max(S(56), l:getSize().h + S(12)), Kit.spread(self.cw, l, right))
        v[#v + 1] = Kit.rule(self.cw, 1, Kit.LINE)
        self:newLine()
    end
    local function switch(state, set)
        return Kit.h{ self:button{ text = _("No"), w = S(56), h = S(42), on = not state, tap = function() set(false); self:update() end },
            self:button{ text = _("Yes"), w = S(56), h = S(42), on = state, tap = function() set(true); self:update() end } }
    end
    local function stepper(shown, less, more)
        local go = function(f) return function() f(); G_reader_settings:flush(); self:update() end end
        return Kit.h{ self:button{ icon = "left", w = S(48), h = S(42), tap = go(less) }, Kit.center(S(76), S(42), Kit.text(shown, 16, { bold = true })), self:button{ icon = "right", w = S(48), h = S(42), tap = go(more) } }
    end
    local function number(key, step, min, max, fmt)
        local x = Look.get(key)
        local cur = type(x) == "table" and x[1] or x
        local set = function(by) return function()
            local n = math.max(min, math.min(max, cur + by))
            Look.set(key, type(x) == "table" and { n, n } or n)
            if key == "t_page_margin" then Look.set("b_page_margin", n) end
        end end
        return stepper(string.format(fmt, cur), set(-step), set(step))
    end
    line(_("Same look in every book"), switch(on, Look.setOn), _("What you change here or while reading applies to all of them. A book can keep its own look, from its menu."))
    line(_("Ignore the book's line spacing"), switch(Look.ignoresLineHeight(), function(x) Look.setIgnoreLineHeight(x); G_reader_settings:flush() end), _("Fixes books whose lines overlap."))
    local face = Look.get("font_face")
    line(_("Font"), self:button{ text = face, max_w = math.floor(self.cw * 0.42), h = S(42), tap = function() self:askFont() end })
    line(_("Size"), number("font_size", 1, 12, 60, "%g"))
    line(_("Line spacing"), number("line_spacing", 5, 70, 200, "%d%%"))
    line(_("Side margins"), number("h_page_margins", 5, 0, 140, "%d"))
    line(_("Top and bottom margins"), number("t_page_margin", 5, 0, 140, "%d"))
    line(_("Weight"), number("font_base_weight", 0.5, -1, 3, "%+g"))
    -- sample, drawn with the real font, size, spacing and margin
    local free = self.body_h - v:getSize().h - S(14)
    v:resetLayout() -- it was measured before it was complete
    if free > S(70) then
        local ok, box = pcall(function()
            local m = S(Look.get("h_page_margins")[1] or 10)
            local Font = require("ui/font")
            local f = Font:getFace(Look.file(face) or "NotoSerif-Regular.ttf", Look.get("font_size"))
            local TextBoxWidget = require("ui/widget/textboxwidget")
            local w, h = self.cw - 2 * S(1), free - 2 * S(1)
            local t = TextBoxWidget:new{ text = _.spanish() and SAMPLE_ES or SAMPLE_EN, face = f, width = math.max(S(80), w - 2 * m), height = h - S(16), height_adjust = true,
                line_height = math.max(0, 1.36 * Look.get("line_spacing") / 100 - 1), justified = true }
            return Kit.box(Kit.center(w, h, t), { border = S(1) })
        end)
        if ok then v[#v + 1] = Kit.gap(S(14)); v[#v + 1] = box else logger.warn("Tapadura: sample:", box) end
    end
    return { title = _("Reading look"), back = true, body = v }
end

function Home:askFont()
    local Look = require("tapadura/look")
    local items, current = {}, Look.get("font_face")
    local menu
    for _i, n in ipairs(Look.fonts()) do
        items[#items + 1] = { text = n, bold = n == current, callback = function()
            UIManager:close(menu)
            Look.set("font_face", n)
            G_reader_settings:flush()
            self:update()
        end }
    end
    menu = require("ui/widget/menu"):new{ title = _("Font"), item_table = items, covers_fullscreen = true, is_borderless = true, is_popout = false, width = self.dimen.w, height = self.dimen.h, close_callback = function() UIManager:close(menu) end }
    UIManager:show(menu)
end

-- A book: yours or not
function Home:view_book(v)
    local b = v.file and Library.by_file[v.file]
    local h = b and b.link and Data.book(b.link.id) or v.id and Data.book(v.id)
    if not b and h then b = Data.owned()[h.id] end
    local x = b or h
    if not x then return { title = _("Book"), back = true, body = Kit.v{} } end
    local wide = self.dimen.w > self.dimen.h
    local cw = math.min(S(140), math.floor(self.body_h * (wide and 0.4 or 0.3) / 1.5))
    local ch = math.floor(cw * 1.5)
    local sections = {}
    local head_h = math.max(ch, S(216))
    sections[1] = { h = head_h, build = function()
        local w = self.cw - cw - S(22)
        local author = b and (b.authors or ""):gsub("\n", ", ") or h.author
        local i = Kit.v{ Kit.para(x.title, 24, w, { serif = true, max_h = S(66), lh = 0.1 }), Kit.gap(S(3)), Kit.text(author, 16, { w = w }) }
        local sl
        if b and b.series then sl = b.series .. (b.index and " · " .. (tostring(b.index):gsub("%.0$", "")) or "")
        elseif h and h.series and type(h.series) == "table" and h.series[1] then local s = h.series[1]; sl = s.name .. (s.pos and s.count > 0 and " · " .. _("%1 of %2", (tostring(s.pos):gsub("%.0$", "")), s.count) or "") end
        if sl then i[#i + 1] = Kit.gap(S(2)); i[#i + 1] = Kit.text(sl, 15, { gray = true, w = w }) end
        if b then
            local st = self:stateOf(b)
            i[#i + 1] = Kit.gap(S(6)); i[#i + 1] = Kit.text(st .. (b.pages and " · " .. _("%1 pages", b.pages) or ""), 15, { bold = true, w = w })
            i[#i + 1] = Kit.gap(S(2)); i[#i + 1] = Kit.text(_("File: %1", b.name), 12, { gray = true, w = w })
            i[#i + 1] = Kit.gap(S(10)); i[#i + 1] = self:button{ text = b.state == "reading" and _("Keep reading") or _("Open"), size = 16, h = S(46), on = true, tap = function() self:open(b) end }
            self:newLine()
        else
            i[#i + 1] = Kit.gap(S(6)); i[#i + 1] = Kit.text(_("You don't have this book."), 15, { bold = true, w = w })
            i[#i + 1] = Kit.gap(S(8))
            local want = h.status == Data.WANT
            i[#i + 1] = self:button{ text = want and _("On your list") or _("I want to read it"), size = 16, h = S(44), w = math.min(w, S(300)), on = want, tap = function() self:setStatus(h, want and Data.IGNORED or Data.WANT, want) end }
            self:newLine()
            i[#i + 1] = Kit.gap(S(8))
            i[#i + 1] = self:button{ text = _("Link one of my files"), size = 16, h = S(44), w = math.min(w, S(300)), tap = function() self:push{ view = "attach", id = h.id } end }
            self:newLine()
        end
        return Kit.h{ align = "top", self:touch(Covers.any(x, cw), function() if b then self:open(b) end end, function() self:actions(x) end), Kit.space(S(22)), i }
    end }
    if b and b.description then
        local plain = require("util").htmlToPlainTextIfHtml(b.description):gsub("%s*T[ií\195\173]+tulo original:.*$", "")
        if #plain > 20 then
            sections[#sections + 1] = { h = S(96), build = function() return Kit.para(plain, 15, self.cw, { max_h = S(94), lh = 0.3 }) end }
        end
    end
    local rh = self:rowHeight(self.small)
    local g = b and b.series and Library.groups.by_series[b.series]
    if g and #g.books > 1 then sections[#sections + 1] = { h = rh, build = function() return self:groupRow(g, "bk" .. g.name) end }
    elseif h and type(h.series) == "table" then
        for _i, s in ipairs(h.series) do
            local hs = Store.cache("series", {})[tostring(s.id)]
            if hs and #hs.books > 1 then
                local owned, items = Data.owned(), {}
                for _j, y in ipairs(hs.books) do
                    local o, hb = owned[y.id], Data.book(y.id)
                    if o or hb then items[#items + 1] = { x = o or hb, caption = y.pos .. " · " .. (o and _("Have") or lack(hb, true)), strong = not o } end
                end
                sections[#sections + 1] = { h = rh, build = function() return self:row(_("The series"), hs.name, items, self.small, "bs" .. s.id) end }
                break
            elseif not hs and s.count >= 2 and s.count <= 60 and not v.asked then
                v.asked = true
                Data.seriesBooks({ s.id }, function(err) if not err then self:updateIf(v) end end)
            end
        end
    end
    if h then
        local owned, items = Data.owned(), {}
        for _i, y in ipairs(Data.similarTo(h, 12, true)) do local o = owned[y.id]; items[#items + 1] = { x = o or y, caption = o and _("You have it") or lack(y, true), strong = not o } end
        if #items > 0 then sections[#sections + 1] = { h = rh, build = function() return self:row(_("Similar"), _("according to Hardcover"), items, self.small, "sm" .. h.id) end } end
        if not h.detailed and not v.asked2 then
            v.asked2 = true
            Data.details({ h.id }, function(err)
                if err then return end
                local need = {}
                for i = 1, math.min(16, #(h.similar or {})) do if not Data.book(h.similar[i]) then need[#need + 1] = h.similar[i] end end
                Data.details(need, function() v.asked = nil; Store.flushCache(); self:updateIf(v) end)
            end)
        end
    end
    local body, n = self:flow(sections, "book" .. (x.file or x.id))
    return { title = _("Book"), back = true, body = body, pages = n, key = "book" .. (x.file or x.id) }
end

function Home:view_search(v)
    local sections = {}
    if v.loading then return { title = v.q, back = true, body = self:message(_("Searching…"), "") } end
    local rh = self:rowHeight(self.big)
    local mine, nq = {}, text.norm(v.q)
    for _i, b in ipairs(Library.recentFirst()) do
        local hay = text.norm(b.title .. " " .. (b.authors or "") .. " " .. (b.series or "") .. " " .. (b.original or "") .. " " .. (b.universe or "") .. " " .. b.name)
        local all = nq ~= ""
        for w in nq:gmatch("%S+") do if not hay:find(w, 1, true) then all = false; break end end
        if all then local st, strong = self:stateOf(b); mine[#mine + 1] = { x = b, caption = st, strong = strong } end
    end
    if #mine > 0 then sections[1] = { h = rh, build = function() return self:row(_("In your library"), nil, mine, self.big, "s_mine") end } end
    local owned, items = Data.owned(), {}
    for _i, id in ipairs(v.ids or {}) do
        local o, h = owned[id], Data.book(id)
        if h then items[#items + 1] = { x = o or h, caption = o and _("You have it") or Data.isOut(h) ~= false and h.year and tostring(h.year) or lack(h), strong = not o } end
    end
    local per = self.big.n
    if #items > 0 then
        sections[#sections + 1] = { h = rh, build = function() return self:row(_("In Hardcover"), nil, items, self.big, "s_hc") end }
    end
    if v.err then sections[#sections + 1] = { h = S(70), build = function() return self:notice(_(self:errorText(v.err)), _("Retry"), function() self:search(v.q, true) end) end } end
    if #sections == 0 then return { title = v.q, back = true, body = self:message(_("No results"), "", { { _("Search"), function() self:askSearch(v.q) end } }) } end
    local body, n = self:flow(sections, "search")
    return { title = v.q, back = true, body = body, pages = n, key = "search" }
end

-- Unsure matches: choose one
function Home:view_review()
    local list = Data.toReview()
    local b = list[1]
    if not b then return { title = _("To review"), back = true, body = self:message(_("Nothing here yet"), "", { { _("Go to my library"), function() self:go("library") end } }) } end
    local cands, items = Store.opt("review", {})[b.file] or {}, {}
    for _i, id in ipairs(cands) do
        local h = Data.book(id)
        if h then items[#items + 1] = h end
    end
    local v = Kit.v{ self:line_item(b, b.title, self:metaOf(b), "", b.name), Kit.gap(S(14)), Kit.text(_("Which one is it?"), 20, { serif = true }), Kit.gap(S(6)) }
    for _i, h in ipairs(items) do
        v[#v + 1] = self:line_item(h, h.title, h.author, h.year and tostring(h.year) or "", nil, false, function() self:linkTo(b, h) end, function() self:push{ view = "book", id = h.id } end)
    end
    v[#v + 1] = Kit.gap(S(16))
    local none = self:button{ text = _("None of these"), tap = function()
        local r = Store.opt("review", {}); r[b.file] = nil
        local sk = Store.opt("links", {}); sk[b.file] = nil
        local no = Store.opt("no_match", {}); no[b.file] = true
        Store.setOpt("no_match", no, true); Store.setOpt("review", r); self:update()
    end }
    local hand = self:button{ text = _("Search by hand"), tap = function() self:askLink(b) end }
    self:newLine()
    v[#v + 1] = Kit.h{ none, Kit.space(S(10)), hand }
    return { title = _("To review"), back = true, body = v, note = _("%1 books", #list) }
end

-- Choose a Hardcover book for a local one
function Home:view_pick(v)
    local b = Library.by_file[v.file]
    if v.loading then return { title = v.q, back = true, body = self:message(_("Searching…"), "") } end
    if v.err or #(v.ids or {}) == 0 then return { title = v.q, back = true, body = self:message(_(v.err and self:errorText(v.err) or "No results"), "", { { _("Search by hand"), function() self:onGoBack(); self:askLink(b, v.q) end } }) } end
    local list = Kit.v{ Kit.text(_("Which one is it?"), 20, { serif = true }), Kit.gap(S(6)) }
    for i = 1, math.min(#v.ids, math.floor(self.body_h / S(46)) - 1) do
        local h = Data.book(v.ids[i])
        list[#list + 1] = self:line_item(h, h.title, h.author, h.year and tostring(h.year) or "", nil, false, function() self:linkTo(b, h); self:onGoBack() end, function() self:push{ view = "book", id = h.id } end)
    end
    return { title = b and b.title or "", back = true, body = list }
end

-- A file for a book you wanted
function Home:view_attach(v)
    local h = Data.book(v.id)
    local Match = require("tapadura/match")
    local r = {}
    for _i, b in ipairs(Library.get()) do
        if not b.link then
            local doc = { title = h.title, alternative_titles = { h.original }, author_names = { h.author } }
            r[#r + 1] = { b = b, s = math.max(Match.score(b, doc), Match.score({ title = text.cleanTitle(b.name:gsub("%.[^%.]+$", "")), authors = b.authors }, doc)) }
        end
    end
    table.sort(r, function(a, b) return a.s > b.s end)
    local list = Kit.v{ self:line_item(h, h.title, h.author, ""), Kit.gap(S(12)), Kit.text(_("Which of these files is it?"), 20, { serif = true, w = self.cw }), Kit.gap(S(6)) }
    for i = 1, math.min(#r, math.max(3, math.floor(self.body_h / S(46)) - 5)) do
        local b = r[i].b
        if r[i].s < 0.2 and i > 5 then break end
        list[#list + 1] = self:line_item(b, b.title, self:metaOf(b), r[i].s >= Match.SURE and _("Title and author match") or r[i].s > 0.6 and _("Looks alike") or "", b.name, true, function() self:linkTo(b, h); self:onGoBack() end)
    end
    list[#list + 1] = Kit.gap(S(14))
    list[#list + 1] = self:button{ text = _("Choose from a folder"), tap = function()
        UIManager:show(require("ui/widget/pathchooser"):new{ select_directory = false, path = Library.home(), onConfirm = function(path)
            path = require("ffi/util").realpath(path) or path
            if not Library.by_file[path] then Library.scan(); Data.annotate() end
            Data.link(path, h.id, nil, h.pages, "file")
            Data.annotate()
            self:onGoBack()
            self:tell(_("Linked: %1", h.title))
        end })
    end }
    self:newLine()
    return { title = _("Link a file"), back = true, body = list }
end

-- Build and move ------------------------------------------------------------------------

function Home:build()
    if self[1] and self[1].free then self[1]:free() end
    self.layout, self.line, self.rows, self.pagers = {}, {}, {}, {}
    Covers.begin()
    local v = self.stack[#self.stack] or { view = self.tab }
    local ok, r = xpcall(function() return self["view_" .. v.view](self, v) end, debug.traceback)
    if not ok then
        logger.err("Tapadura: view", v.view, r)
        self.layout, self.line, self.rows = {}, {}, {}
        r = { title = _(TABS[1][3]), back = #self.stack > 0, body = self:message(_("Tapadura could not be shown. The file browser works as always."), "", { { _("Open the file browser"), function() self:toFiles() end } }) }
    end
    self:newLine()
    local body_lines = self.layout
    self.layout = {}
    self.current = r
    local right = r.right
    if (r.pages or 1) > 1 then
        local a = self:arrows(r.key, r.pages)
        right = right and Kit.h{ right, Kit.space(S(10)), a } or a
    elseif not right and r.note then right = Kit.text(r.note, 14, { gray = true, w = math.floor(self.cw * 0.4) }) end
    local head = self:top(r.title, right, r.back)
    for _i, l in ipairs(body_lines) do self.layout[#self.layout + 1] = l end
    local TopContainer = require("ui/widget/container/topcontainer")
    local m = self.m
    local body = Kit.v{ head, TopContainer:new{ dimen = Geom:new{ w = self.cw, h = self.dimen.h - self.top_h - self.nav_h - S(2) }, Kit.v{ r.body } } }
    local nav = self:nav()
    self[1] = Kit.box(Kit.v{ Kit.h{ Kit.space(m), body }, nav }, { w = self.dimen.w, h = self.dimen.h })
    self.selected = { x = 1, y = math.min(2, #self.layout) }
    if not Device:isTouchDevice() and self.layout[self.selected.y] then self.layout[self.selected.y][1]:onFocus() end
    Covers.work(function(downloaded)
        if self.closed then return end
        if downloaded then self:update() else UIManager:setDirty(self, "ui") end
    end)
end

-- An error while painting would end KOReader: leave to the file browser instead
function Home:paintTo(bb, x, y)
    local ok, err = xpcall(function() FocusManager.paintTo(self, bb, x, y) end, debug.traceback)
    if ok then return end
    logger.err("Tapadura: painting", self.tab, err)
    bb:paintRect(x, y, self.dimen.w, self.dimen.h, Kit.WHITE)
    if self.broken then return end
    self.broken = true
    UIManager:nextTick(function()
        self:shut()
        UIManager:show(require("ui/widget/infomessage"):new{ text = _("Tapadura could not be shown. The file browser works as always."), timeout = 6 })
    end)
end

function Home:update(kind)
    if self.closed then return end
    self:build()
    UIManager:setDirty(self, kind or "ui")
end
function Home:updateIf(v) if self.stack[#self.stack] == v then self:update() end end

function Home:go(tab)
    if self.tab == tab and #self.stack == 0 then -- again: back to the first page
        self.pages = {}
    end
    self.tab, self.stack = tab, {}
    -- a flash now and then takes away the shadows electronic ink leaves
    self.moves = (self.moves or 0) + 1
    self:update(self.moves % 6 == 0 and "flashui" or "ui")
end
function Home:push(v) self.stack[#self.stack + 1] = v; self:update() end
function Home:onGoBack()
    if #self.stack > 0 then table.remove(self.stack); self:update()
    elseif self.tab ~= "home" then self:go("home")
    else self:toFiles() end
    return true
end
Home.onClose = Home.onGoBack

function Home:onSwipeAnywhere(_arg, ges)
    local dir, pos = ges.direction, ges.pos
    if dir == "south" and pos.y < self.dimen.h / 8 then return self:onShowKoMenu() end
    if dir ~= "west" and dir ~= "east" then return self:forward(ges) end
    if pos.x < S(14) or pos.x > self.dimen.w - S(14) then if self:forward(ges) then return true end end
    local by = dir == "west" and 1 or -1
    for _i, r in ipairs(self.rows) do -- over a row: only that row moves
        local d = r.widget.dimen
        if d and r.n > 1 and pos.y >= d.y and pos.y < d.y + r.h then self:turn(r.key, r.n, by); return true end
    end
    return self:turnPage(by)
end
function Home:turnPage(by)
    local r = self.current
    if r and (r.pages or 1) > 1 then self:turn(r.key, r.pages, by) end
    return true
end
function Home:onPageFwd() return self:turnPage(1) end
function Home:onPageBack() return self:turnPage(-1) end

-- Edge gestures the user set in KOReader (light, warmth...) keep working
function Home:forward(ges)
    local fm = require("apps/filemanager/filemanager").instance
    if fm and fm.gestures and fm._ordered_touch_zones then
        for _i, z in ipairs(fm._ordered_touch_zones) do
            if z.def and z.def.id ~= "filemanager_swipe" and z.gs_range:match({ handler = "onGesture", args = { ges } }) and z.handler({ args = { ges } }) then return true end
        end
    end
    return false
end

function Home:onShowKoMenu()
    local fm = require("apps/filemanager/filemanager").instance
    if fm and fm.menu then fm.menu:onShowMenu() else self:shut() end
    return true
end

function Home:toFiles() self:shut() end

function Home:shut()
    if self.closed then return end
    self.closed = true
    Home.instance = nil
    HC.listeners.home = nil
    Sync.on_change = nil
    UIManager:close(self, "partial")
end
function Home:onCloseWidget() self.closed = true; if Home.instance == self then Home.instance = nil end; if self[1] and self[1].free then self[1]:free() end end
function Home:onShowingReader() self:shut() end
function Home:onSuspend() Store.saveNow() end
function Home:onSetRotationMode() return false end
function Home:onScreenResize() self:measure(); self:update("full") end
Home.onSetDimensions = Home.onScreenResize

function Home:tell(t, s) UIManager:show(require("ui/widget/notification"):new{ text = t, timeout = s or 3 }) end

function Home:open(x)
    if not x.file then return self:push{ view = "book", id = x.id } end
    if require("libs/libkoreader-lfs").attributes(x.file, "mode") ~= "file" then
        self:tell(_("File not found: %1", x.name))
        Library.scan(); Data.annotate(); return self:update()
    end
    local fm = require("apps/filemanager/filemanager").instance
    if fm then fm:openFile(x.file) else require("apps/reader/readerui"):showReader(x.file) end
end

-- Network, always behind what is already on screen -------------------------------------------

function Home:refresh(force)
    if force then HC.reset() end
    if not HC.available() then
        if force or self.tab == "discover" then self:update() end
        return
    end
    Data.refresh(force, function(_err, changed) if changed and not self.closed then self:update() end end)
    Sync.flush()
    if force then self:update() end
end

function Home:linkAll()
    if not HC.available() then return self:update() end
    local last = 0
    Data.linkAll(function(job)
        if not self.closed and os.time() - last >= 10 and self.tab == "discover" and #self.stack == 0 then last = os.time(); self:update() end
    end, function(job, err)
        local home = Home.instance
        if home then home:tell(_("Linked: %1. To review: %2.", job.linked, job.unsure) .. (err and " " .. _("Stopped.") or ""), 5) end
        Data.refresh(true, function() if Home.instance then Home.instance:update() end end)
    end)
    self:go("discover")
end

function Home:linkTo(b, h)
    Data.link(b.file, h.id, nil, nil, "hand")
    local r = Store.opt("review", {}); r[b.file] = nil; Store.setOpt("review", r)
    Data.annotate()
    self:tell(_("Linked: %1", h.title))
    Data.details({ h.id }, function() Store.flushCache(); Data.annotate() end)
    self:update()
end

function Home:setStatus(h, status, undo)
    h.status = not undo and status or nil
    local want = Store.cache("want", {})
    for i = #want, 1, -1 do if want[i] == h.id then table.remove(want, i) end end
    if status == Data.WANT and not undo then table.insert(want, 1, h.id) end
    Store.setCache("want", want)
    if undo then status = 6 end
    Sync.status(h.id, status)
    Sync.flush()
    if not HC.available() then self:tell(_("Saved. It will be sent when you are online.")) end
    self:update()
end

function Home:wantAll(list)
    for _i, h in ipairs(list) do
        if h.status ~= Data.WANT then
            h.status = Data.WANT
            local want = Store.cache("want", {}); want[#want + 1] = h.id; Store.setCache("want", want, true)
            Sync.status(h.id, Data.WANT)
        end
    end
    Store.flushCache()
    Sync.flush()
    self:tell(HC.available() and _("On your list") or _("Saved. It will be sent when you are online."))
    self:update()
end

-- Dialogs: KOReader's own, so they behave as everywhere else ------------------------------------

function Home:menuDialog(title, list)
    local ButtonDialog = require("ui/widget/buttondialog")
    local d
    local rows = {}
    for _i, x in ipairs(list) do
        if x then rows[#rows + 1] = { { text = x[1], align = "left", font_bold = false, callback = function() UIManager:close(d); x[2]() end } } end
    end
    d = ButtonDialog:new{ title = title, title_align = "left", buttons = rows, width = math.min(math.floor(self.dimen.w * 0.8), S(460)) }
    UIManager:show(d)
end

function Home:isFavorite(x)
    if x.file then return require("readcollection"):isFileInCollection(x.file, require("readcollection").default_collection_name or "favorites") end
    return Store.opt("fav_missing", {})[tostring(x.id)] ~= nil
end
function Home:setFavorite(x, on)
    if x.file then
        local RC = require("readcollection")
        local name = RC.default_collection_name or "favorites"
        if on then RC:addItem(x.file, name) else RC:removeItem(x.file, name, true) end
        RC:write({ [name] = true })
    else
        local f = Store.opt("fav_missing", {}); f[tostring(x.id)] = on or nil; Store.setOpt("fav_missing", f)
        Store.flushCache()
    end
    self:update()
end

function Home:setRead(b, read)
    local ok, err = pcall(function()
        local ds = require("docsettings"):open(b.file)
        local s = ds:readSetting("summary") or {}
        s.status = read and "complete" or "reading"
        s.modified = os.date("%Y-%m-%d")
        ds:saveSetting("summary", s)
        if not read and (ds:readSetting("percent_finished") or 0) >= 0.995 then ds:saveSetting("percent_finished", 0) end
        ds:flush()
    end)
    if not ok then logger.warn("Tapadura:", err) end
    Library.refreshBook(b.file)
    if read and b.link then Sync.progress(b.link, 1, true); Sync.flush() end
    self:update()
end

function Home:actions(x)
    local fav = self:isFavorite(x)
    local favorite = { fav and _("Remove from favorites") or _("Add to favorites"), function() self:setFavorite(x, not fav) end }
    if x.file then
        return self:menuDialog(x.title .. "\n" .. self:metaOf(x), {
            { _("Open"), function() self:open(x) end },
            { _("Information"), function() self:push{ view = "book", file = x.file } end },
            favorite,
            { x.state == "read" and _("Mark as not read") or _("Mark as read"), function() self:setRead(x, x.state ~= "read") end },
            { _("Rate"), function() self:askRating(x) end },
            (x.universe or x.series) and { _("See its series or universe"), function() self:push{ view = "group", group = x.universe or x.series, kind = x.universe and "universe" or "series" } end } or false,
            { x.link and _("Change Hardcover link") or _("Link with Hardcover"), function() self:askLink(x) end },
        })
    end
    local want = x.status == Data.WANT
    self:menuDialog(x.title .. "\n" .. (x.author or ""), {
        { _("Link one of my files"), function() self:push{ view = "attach", id = x.id } end },
        { _("Information"), function() self:push{ view = "book", id = x.id } end },
        favorite,
        { want and _("Remove from my list") or _("I want to read it"), function() self:setStatus(x, Data.WANT, want) end },
        { _("Not interested"), function() local hd = Store.opt("hidden", {}); hd[tostring(x.id)] = true; Store.setOpt("hidden", hd); self:update() end },
    })
end

function Home:askRating(b)
    local list = {}
    for _i, n in ipairs({ 5, 4.5, 4, 3.5, 3, 2.5, 2, 1.5, 1 }) do
        list[#list + 1] = { string.rep("★", math.floor(n)) .. (n % 1 > 0 and "½" or ""), function()
            pcall(function()
                local ds = require("docsettings"):open(b.file)
                local s = ds:readSetting("summary") or { status = b.state == "read" and "complete" or "reading" }
                s.rating = math.floor(n + 0.5); ds:saveSetting("summary", s); ds:flush()
            end)
            Library.refreshBook(b.file)
            if b.link then Sync.rating(b.link.id, n); Sync.flush() end
            self:update()
        end }
    end
    self:menuDialog(b.title, list)
end

function Home:input(o)
    local InputDialog = require("ui/widget/inputdialog")
    local d
    d = InputDialog:new{ title = o.title, input = o.value or "", input_hint = o.hint, input_type = o.number and "number" or nil, description = o.description, buttons = { {
        { text = _("Cancel"), id = "close", callback = function() UIManager:close(d) end },
        { text = o.ok or _("Save"), is_enter_default = true, callback = function() local t = d:getInputText(); UIManager:close(d); o.done(t) end },
    } } }
    UIManager:show(d)
    d:onShowKeyboard()
end

function Home:askSearch(q)
    self:input{ title = _("Search"), hint = _("Book, author or series"), value = q, ok = _("Search"), done = function(t) if t:match("%S") then self:search(t) end end }
end
function Home:search(q, again)
    if again then HC.reset(); table.remove(self.stack) end
    local v = { view = "search", q = q, loading = false }
    self.pages.s_mine, self.pages.s_hc = nil, nil
    if HC.available() then v.loading = #q > 1 else v.err = HC.status end
    self:push(v)
    if v.loading then
        Data.search(q, function(docs, err)
            v.loading, v.err, v.ids = false, err, {}
            for _i, doc in ipairs(docs or {}) do v.ids[#v.ids + 1] = Data.fromDoc(doc).id end
            self:updateIf(v)
        end)
    end
end

function Home:askLink(b, q)
    local Match = require("tapadura/match")
    self:input{ title = _("Link with Hardcover"), value = q or Match.searchText(b), ok = _("Search"), done = function(t)
        local v = { view = "pick", file = b.file, q = t, loading = true }
        if not HC.available() then v.loading, v.err = false, HC.status end
        self:push(v)
        if v.loading then
            Data.search(t, function(docs, err)
                v.loading, v.err, v.ids = false, err, {}
                local _d, _s, ranked = Match.pick(b, docs or {})
                for _i, r in ipairs(ranked) do v.ids[#v.ids + 1] = Data.fromDoc(r.doc).id end
                self:updateIf(v)
            end)
        end
    end }
end

function Home:askToken()
    self:input{ title = _("Hardcover account"), hint = _("Key"), description = _("Paste your Hardcover key. You get it at hardcover.app/account/api"), done = function(t)
        if not t:match("%S") then return end
        Store.setOpt("token", t)
        Store.setCache("me", nil)
        HC.reset()
        self:tell(_("Checking the key…"))
        Data.me(function(id)
            if id then self:tell(_("Connected as %1", Store.cache("username", ""))); Data.importLinks(); self:refresh(true) else self:update() end
        end)
    end }
end

function Home:askGoals()
    self:input{ title = _("Pages a day"), number = true, value = tostring(Stats.dayGoal()), done = function(t)
        local n = tonumber(t); if n and n >= 1 then Store.setOpt("goal_day", math.floor(n)) end
        self:input{ title = _("Books a year"), number = true, value = tostring(Stats.yearGoal()), done = function(y)
            local m = tonumber(y); if m and m >= 1 then Store.setOpt("goal_year", math.floor(m)) end
            self:update()
        end }
    end }
end

function Home:askFilter()
    local set = function(f) return function() Store.setOpt("filter", f); self.pages = {}; self:update() end end
    self:menuDialog(_("Filter"), { { _("Everything"), set("all") }, { _("Unread"), set("unread") }, { _("Being read"), set("reading") }, { _("Read"), set("read") } })
end

function Home:showMenu()
    local n = #Data.toReview()
    self:menuDialog(_("Tapadura"), {
        { _("Update now"), function() Library.scan(); Data.importLinks(); Data.annotate(); self:refresh(true) end },
        Store.token() and { _("Link my library"), function() self:linkAll() end } or false,
        n > 0 and { _("Review %1 books", n), function() self:push{ view = "review" } end } or false,
        { _("Reading look"), function() self:push{ view = "look" } end },
        { _("Hardcover account"), function() self:askToken() end },
        { _("File browser"), function() self:toFiles() end },
        { _("KOReader menu"), function() self:onShowKoMenu() end },
        { _("Exit KOReader"), function() Store.saveNow(); UIManager:broadcastEvent(Event:new("Exit")) end },
    })
end

--[[ show(): what was saved last time, at once. Then, without stopping the screen: what changed on
    disk, missing covers, and Hardcover if there is a connection. ]]
function Home.show()
    if Home.instance then return Home.instance end
    if not Library.books or Library.stale then
        Library.stale = nil
        Library.get()
        pcall(Data.importLinks)
        Data.annotate()
    end
    local h = Home:new{}
    Home.instance = h
    UIManager:show(h, "full")
    local function alive() return Home.instance == h end
    HC.listeners.home = function() UIManager:nextTick(function() if alive() and h.tab == "discover" then h:update() end end) end
    Sync.on_change = function() if alive() and h.tab == "progress" then h:update() end end
    local regroup_at = 0
    local function look()
        Library.extract(h.big.w * 2, h.big.h * 2, function() return Covers.on_screen end, alive, function(new, left)
            local seen = false
            for _i, b in ipairs(new) do if Covers.on_screen[b.file] then seen = true end end
            if left == 0 or os.time() - regroup_at > 20 then regroup_at = os.time(); Data.annotate() end
            if alive() and (seen or left == 0) then h:update() end
        end)
    end
    UIManager:scheduleIn(1, function()
        if not alive() then return end
        Library.check(alive, function(changed)
            if changed then Data.annotate(); h:update() end
            look()
            if HC.available() then h:refresh(false) end
        end)
    end)
    return h
end

return Home
