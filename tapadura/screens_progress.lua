-- Progress: today, every goal, the month; and behind it the goals one by one and the statistics.
local Geom = require("ui/geometry")
local UIManager = require("ui/uimanager")
local Widget = require("ui/widget/widget")
local _ = require("tapadura/i18n")
local Covers = require("tapadura/covers")
local Goals = require("tapadura/goals")
local Kit = require("tapadura/kit")
local Library = require("tapadura/library")
local Path = require("tapadura/path")
local Plan = require("tapadura/plan")
local Sheet = require("tapadura/sheet")
local Stats = require("tapadura/stats")
local Store = require("tapadura/store")
local Sync = require("tapadura/sync")
local S = Kit.S

local MONTHS = { es = { "enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre" },
    en = { "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" } }
local DAYS = { es = { "D", "L", "M", "M", "J", "V", "S" }, en = { "S", "M", "T", "W", "T", "F", "S" } }
local function lang(t) return t[_.spanish() and "es" or "en"] end
local function monthName(m, start) -- start: at the start of a line
    local n = lang(MONTHS)[m]
    return start and n:sub(1, 1):upper() .. n:sub(2) or n
end

-- Paper: many thin bars. A filled one met the goal, a hollow one did not.
local Bars = Widget:extend{ w = 0, h = 0 }
function Bars:getSize() return Geom:new{ w = self.w, h = self.h } end
function Bars:paintTo(bb, x, y)
    local n, max = #self.list, 1
    for _i, b in ipairs(self.list) do max = math.max(max, b.v) end
    if self.goal then max = math.max(max, self.goal) end
    local slot = self.w / n
    local bw = math.max(S(3), math.floor(slot * (n > 12 and 0.72 or 0.6)))
    local t = math.max(1, S(1))
    for i, b in ipairs(self.list) do
        local h = b.v > 0 and math.max(t * 2, math.floor(self.h * b.v / max)) or 0
        local bx, by = x + math.floor((i - 1) * slot + (slot - bw) / 2), y + self.h - h
        if h > 0 then
            bb:paintRect(bx, by, bw, h, Kit.BLACK)
            if b.hollow and h > 2 * t and bw > 2 * t then bb:paintRect(bx + t, by + t, bw - 2 * t, h - t, Kit.WHITE) end
        end
    end
    if self.goal and self.goal > 0 then
        local gy = y + self.h - math.floor(self.h * self.goal / max)
        for i = 0, self.w - 1, S(8) do bb:paintRect(x + i, gy, math.min(S(4), self.w - i), t, Kit.GRAY) end
    end
    bb:paintRect(x, y + self.h - math.max(1, S(2)), self.w, math.max(1, S(2)), Kit.BLACK)
end

return function(Home)

function Home:dateText(n)
    local y, m, d = Plan.date(n):match("(%d+)-(%d+)-(%d+)")
    y, m, d = tonumber(y), tonumber(m), tonumber(d)
    local t = _.spanish() and d .. " de " .. monthName(m) or monthName(m) .. " " .. d
    if math.abs(n - Goals.now()) > 300 then t = t .. (_.spanish() and " de " or ", ") .. y end
    return t
end

-- Boxes in a line, one for each book of the year
local function cells(w, n, done)
    if n > 24 or n < 1 then return Kit.bar(w, S(9), n > 0 and math.min(1, done / n) or 0) end
    local gap = S(3)
    local cw = math.floor((w - gap * (n - 1)) / n)
    local h = Kit.h{}
    for i = 1, n do
        if i > 1 then h[#h + 1] = Kit.space(gap) end
        h[#h + 1] = Kit.bar(cw, S(9), i <= done and 1 or 0)
    end
    return h
end

-- One goal in the list: picture or number, name, how far, and how much a day
function Home:goalRow(o)
    local h, pw = S(62), S(32)
    local w = self.cw - pw - S(12) - S(26)
    local right = Kit.text(o.right or "", 14, { bold = true })
    local pic = o.x and Covers.any(o.x, pw) or Kit.center(pw, h - S(8), Kit.text(tostring(o.number), 20, { serif = true }))
    local v = Kit.v{ Kit.spread(w, Kit.text(o.title, 15, { bold = true, w = w - right:getSize().w - S(10) }), right), Kit.gap(S(4)), o.bar(w), Kit.gap(S(3)), Kit.text(o.sub, 13, { gray = true, w = w }) }
    local t = self:touch(Kit.left(self.cw, h - 1, Kit.h{ pic, Kit.space(S(12)), v, Kit.space(S(6)), Kit.icon("right", S(20)) }), o.tap, o.x and function() self:actions(o.x) end)
    self:newLine()
    return Kit.v{ t, Kit.rule(self.cw, 1, Kit.LINE) }
end

function Home:goalStatus(s)
    if s.late then return _("the date has passed") end
    if s.behind >= 1 then return s.behind == 1 and _("1 day behind") or _("%1 days behind", s.behind) end
    if s.behind <= -1 then return s.behind == -1 and _("1 day ahead") or _("%1 days ahead", -s.behind) end
    return _("on track")
end

function Home:goalRows()
    local rows, today = {}, Goals.today()
    for _i, it in ipairs(today.items) do
        if it.goal then
            local s = it
            rows[#rows + 1] = { x = s.x, title = s.x.title, bar = function(w) return Kit.bar(w, S(9), Goals.share(s.x)) end, right = s.rate and _("%1 a day", s.rate) or _("Late"),
                sub = _("By %1", self:dateText(s.by)) .. " · " .. self:goalStatus(s), tap = function() self:push{ view = "goal", goal = s.goal } end }
        end
    end
    local now = tonumber(os.date("%Y"))
    for _i, y in ipairs({ now, now + 1 }) do
        local g = Goals.years()[tostring(y)] or y == now and Goals.year(y)
        if g and g.n and g.n > 0 then
            local done = #Goals.readIn(y)
            local left, pages = Goals.yearLeft(y)
            local days = Plan.day(y .. "-12-31") - math.max(Goals.now(), Plan.day(y .. "-01-01")) + 1
            local rate = pages > 0 and _("%1 a day", math.ceil(pages / days)) or nil
            local sub = y > now and _("Starts on January 1") or days == 1 and _("Last day") or _("%1 days left", days)
            if #g.books > 0 then sub = sub .. " · " .. (#left == 1 and _("1 book chosen") or _("%1 books chosen", #left)) .. (y == now and rate and ", " .. rate or "") else sub = sub .. " · " .. _("choose which ones") end
            rows[#rows + 1] = { number = g.n, title = _("Books in %1", y), bar = function(w) return cells(w, g.n, done) end, right = y > now and rate or _("%1 of %2", done, g.n), sub = sub, tap = function() self:push{ view = "year", year = y } end }
        end
    end
    local month = Stats.range("month", 0)
    local gone = tonumber(os.date("%d"))
    local met = Goals.daysMet(month.from, month.to)
    rows[#rows + 1] = { number = Stats.dayGoal(), title = Goals.unit() == "minutes" and _("Minutes a day, at least") or _("Pages a day, at least"), bar = function(w) return Kit.bar(w, S(9), met / gone) end,
        right = _("%1 of %2 days", met, gone), sub = _("This month"), tap = function() self:askDaily() end }
    return rows, today, month
end

function Home:view_progress()
    local rows, today, month = self:goalRows()
    local read = Stats.today()
    local sections = {}
    -- today
    local card_h = S(122)
    sections[1] = { h = card_h, build = function()
        local b, pad = S(2), S(12)
        local rw = math.min(S(190), math.floor(self.cw * 0.36))
        local lw = self.cw - rw - 2 * b - 1
        local iw = lw - 2 * pad
        local left = today.target - read
        local pace = Stats.pace()
        local say = left <= 0 and _("Done for today") or pace and _("%1 left, about %2", left, self:span(left / pace * 3600)) or _("%1 left", left)
        local a = Kit.v{ Kit.text(_("Today"), 14, { bold = true }), Kit.h{ align = "bottom", Kit.text(tostring(read), 32, { serif = true }), Kit.space(S(8)), Kit.text(_("of %1 pages", today.target), 17, { serif = true }) }, Kit.gap(S(2)), Kit.bar(iw, S(12), read / today.target, S(2)), Kit.gap(S(5)), Kit.text(say, 13, { w = iw }) }
        local streak = Stats.streak()
        local from = Stats.midnight(os.time())
        local d = os.date("*t")
        local days = Stats.days(from - 7 * 86400, from + 2 * 86400)
        local list, names = {}, Kit.h{}
        local cw = rw - 2 * pad
        for i = 6, 0, -1 do
            local t = os.date("*t", os.time{ year = d.year, month = d.month, day = d.day - i, hour = 12 })
            local x = days[string.format("%04d-%02d-%02d", t.year, t.month, t.day)]
            local ok = x and (Goals.unit() == "minutes" and x.secs >= Stats.dayGoal() * 60 or Goals.unit() ~= "minutes" and x.pages >= Stats.dayGoal())
            list[#list + 1] = { v = x and x.pages or 0, hollow = not ok }
            names[#names + 1] = Kit.center(math.floor(cw / 7), S(16), Kit.text(lang(DAYS)[t.wday], 11, { bold = i == 0 }))
        end
        local r = Kit.v{ Kit.text(streak == 1 and _("1 day in a row") or streak == 0 and _("Last 7 days") or _("%1 days in a row", streak), 14, { bold = true, w = cw }), Kit.gap(S(6)), Bars:new{ w = math.floor(cw / 7) * 7, h = S(50), list = list }, names }
        local inner = card_h - 2 * b
        local t = self:touch(Kit.box(Kit.h{ Kit.space(pad), Kit.left(iw + pad, inner, a), Kit.rule(1, inner), Kit.space(pad), Kit.left(cw + pad, inner, r) }, { border = b }), function() self:push{ view = "stats" } end)
        self:newLine()
        return t
    end }
    sections[2] = { h = S(44), build = function()
        local add = self:button{ text = _("Add a goal"), on = true, h = S(40), tap = function() self:addGoal() end }
        self:newLine()
        return Kit.left(self.cw, S(44), Kit.spread(self.cw, Kit.text(_("My goals"), 18, { bold = true }), add))
    end }
    for _i, r in ipairs(rows) do sections[#sections + 1] = { h = S(62), build = function() return self:goalRow(r) end } end
    local chart = S(66)
    sections[#sections + 1] = { h = S(30) + chart + S(10) + S(48), build = function()
        local list = {}
        for i, b in ipairs(month.bars) do list[i] = { v = b.pages, hollow = b.pages < Stats.dayGoal() } end
        local stats = Kit.h{}
        local pace = Stats.pace()
        for _i, x in ipairs({ { tostring(month.pages), _("pages") }, { self:hours(month.secs), _("of reading") }, pace and { tostring(math.floor(pace + 0.5)), _("pages an hour") } or nil }) do
            if #stats > 0 then stats[#stats + 1] = Kit.space(S(20)) end
            stats[#stats + 1] = Kit.v{ Kit.text(x[1], 19, { serif = true }), Kit.text(x[2], 12, { gray = true }) }
        end
        local more = self:button{ text = _("Statistics"), h = S(42), tap = function() self:push{ view = "stats" } end }
        self:newLine()
        return Kit.v{ Kit.left(self.cw, S(30), Kit.spread(self.cw, Kit.text(monthName(tonumber(os.date("%m")), true), 18, { bold = true }), Kit.text(_("You read %1 of %2 days", month.active, tonumber(os.date("%d"))), 13, { gray = true }))),
            Bars:new{ w = self.cw, h = chart, list = list }, Kit.gap(S(10)), Kit.left(self.cw, S(48), Kit.spread(self.cw, stats, more)) }
    end }
    local body, n = self:flow(sections, "progress", nil, S(8))
    return { title = _("Progress"), body = body, pages = n, key = "progress" }
end

function Home:hours(secs)
    local m = math.floor(secs / 60 + 0.5)
    if m >= 600 then return _("%1 h", math.floor(m / 60 + 0.5)) end
    return m < 60 and _("%1 min", m) or m % 60 == 0 and _("%1 h", m / 60) or _("%1 h %2", math.floor(m / 60), m % 60)
end

-- Numbers without a keyboard ---------------------------------------------------------

function Home:stepper(host, w, value, unit, less, more, less7, more7)
    local bw, h = S(54), S(52)
    local l = Kit.h{ host:button{ icon = "minus", w = bw, h = h, tap = less } }
    local r = Kit.h{ host:button{ icon = "plus", w = bw, h = h, tap = more } }
    if less7 and w > 4 * bw + S(180) then
        table.insert(l, 1, host:button{ text = "-7", w = bw, h = h, tap = less7 }); table.insert(l, 2, Kit.space(S(6)))
        r[2] = Kit.space(S(6)); r[3] = host:button{ text = "+7", w = bw, h = h, tap = more7 }
    end
    host:newLine()
    local mid = w - l:getSize().w - r:getSize().w
    return Kit.h{ l, Kit.center(mid, S(64), Kit.v{ align = "center", Kit.text(value, 27, { serif = true, w = mid - S(8) }), Kit.text(unit, 14, { w = mid - S(8) }) }), r }
end

function Home:dailyBox(sh, w)
    local pad = S(12)
    local iw = w - 2 * pad - 2 * S(2)
    local minutes = Goals.unit() == "minutes"
    local n = Stats.dayGoal()
    local function set(unit, to) return function() Store.setOpt("goal_unit", unit); Store.setOpt("goal_day", math.max(5, to)); self:update(); sh:update() end end
    local units = Kit.h{ sh:button{ text = _("Pages"), on = not minutes, h = S(38), size = 14, tap = set("pages", minutes and 20 or n) }, sh:button{ text = _("Minutes"), on = minutes, h = S(38), size = 14, tap = set("minutes", minutes and n or 30) } }
    sh:newLine()
    local tw = iw - units:getSize().w - S(8)
    local words = Kit.v{ Kit.text(_("Read every day"), 17, { bold = true, w = tw }), Kit.para(_("At least this, even if your books ask for less."), 13, tw, { gray = true, lh = 0.15 }) }
    local by = n % 5 == 0 and 5 or 1
    return Kit.box(Kit.v{ Kit.spread(iw, words, units), Kit.gap(S(8)), self:stepper(sh, iw, tostring(n), minutes and _("minutes a day") or _("pages a day"), set(Goals.unit(), n - by), set(Goals.unit(), n + by)) }, { border = S(2), pad = pad })
end

function Home:askDaily()
    Sheet.show(self, function(sh, w)
        local cross = sh:closeButton()
        sh:newLine()
        return Kit.v{ Kit.spread(w, Kit.text(_("Daily goal"), 22, { serif = true }), cross), Kit.gap(S(8)), self:dailyBox(sh, w) }
    end)
end

function Home:addGoal()
    local function kind(sh, icon, title, sub, w, go)
        local h = S(66)
        local b = S(2)
        local inner = Kit.h{ Kit.center(S(56), h, Kit.icon(icon, S(28))), Kit.v{ Kit.text(title, 17, { bold = true, w = w - S(100) }), Kit.text(sub, 13, { gray = true, w = w - S(100) }) } }
        local t = sh:touch(Kit.box(Kit.left(w - 2 * b, h - 2 * b, inner), { border = b }), function() sh:onClose(); go() end)
        sh:newLine()
        return t
    end
    Sheet.show(self, function(sh, w)
        local cross = sh:closeButton()
        sh:newLine()
        return Kit.v{ Kit.spread(w, Kit.text(_("Add a goal"), 22, { serif = true }), cross), Kit.gap(S(8)),
            kind(sh, "home", _("Finish a book"), _("You choose the book and by when"), w, function() self:push{ view = "goal_pick" } end), Kit.gap(S(8)),
            kind(sh, "library", _("Books of the year"), _("How many and which ones"), w, function() self:push{ view = "year", year = tonumber(os.date("%Y")) + (os.date("%m") == "12" and 1 or 0) } end), Kit.gap(S(8)),
            self:dailyBox(sh, w) }
    end)
end

-- A book and a date ----------------------------------------------------------------------

function Home:view_goal_pick()
    local list, seen = {}, {}
    local function add(x)
        local k = x.file or x.id or x.title
        if not seen[k] and not Path.isRead(x) and not Goals.find(x) then seen[k] = true; list[#list + 1] = x end
    end
    for _i, b in ipairs(Library.reading()) do add(b) end
    for _i, e in ipairs(Path.list()) do add(Path.book(e)) end
    for _i, x in ipairs(self:suggestions(12)) do add(x.x) end
    local function choose(x) return function() self.stack[#self.stack] = { view = "goal_book", entry = Path.entry(x) }; self:update() end end
    local search = self:button{ text = _("Search for another book"), h = S(46), tap = function()
        self:askAdd(_("Finish a book"), function() return false end, function(x) self.stack[#self.stack] = nil; choose(x)() end)
    end }
    self:newLine()
    local head = Kit.v{ search, Kit.gap(S(10)) }
    local avail = self.body_h - head:getSize().h
    head:resetLayout() -- it was measured before it was complete
    local per = math.max(1, math.floor(avail / S(46)))
    local n = math.max(1, math.ceil(#list / per))
    local p = self:page("goal_pick", n)
    for i = (p - 1) * per + 1, math.min(#list, p * per) do
        local x = list[i]
        local st, strong = self:stateOf(x)
        head[#head + 1] = self:line_item(x, x.title, self:metaOf(x), st, nil, strong, choose(x))
    end
    return { title = _("Which book?"), back = true, body = head, pages = n, key = "goal_pick" }
end

function Home:bookHead(x, sub, bar)
    local cw = S(74)
    local w = self.cw - cw - S(16)
    local v = Kit.v{ Kit.para(x.title, 21, w, { serif = true, max_h = S(58), lh = 0.1 }), Kit.gap(S(3)), Kit.text(self:author(x), 15, { w = w }) }
    if bar then v[#v + 1] = Kit.gap(S(6)); v[#v + 1] = Kit.bar(w, S(12), bar, S(2)) end
    v[#v + 1] = Kit.gap(S(4)); v[#v + 1] = Kit.text(sub, 14, { gray = not bar, w = w })
    local t = self:touch(Covers.any(x, cw), function() self:open(x) end, function() self:actions(x) end)
    self:newLine()
    return Kit.v{ Kit.h{ t, Kit.space(S(16)), v }, Kit.gap(S(12)), Kit.rule(self.cw, 1, Kit.LINE), Kit.gap(S(12)) }
end

function Home:view_goal_book(v)
    local x, today = Path.book(v.entry), Goals.now()
    local g = Goals.find(x)
    if not v.by then
        v.by = g and math.max(Plan.day(g.by), today + 1)
        if not v.by then -- the end of this month, or of the next if it is close
            local d = os.date("*t")
            local e = os.date("*t", os.time{ year = d.year, month = d.month + 1, day = 0, hour = 12 })
            if e.day - d.day < 10 then e = os.date("*t", os.time{ year = d.year, month = d.month + 2, day = 0, hour = 12 }) end
            v.month_end = Plan.day(string.format("%04d-%02d-%02d", e.year, e.month, e.day))
            v.by = v.month_end
        end
    end
    local all = Goals.today{ x = x, by = v.by }
    local mine
    for _i, it in ipairs(all.items) do if it.extra then mine = it end end
    local days = v.by - today + 1
    local rate = math.ceil(mine.left / days - 1e-6)
    local pace, average = Stats.pace(), Stats.average(30)
    local pages = math.floor(Goals.pages(x) * (1 - Goals.share(x)) + 0.5)
    local go = function(by) return function() v.by = math.max(today, math.min(today + 730, by)); self:update() end end
    local body = self:bookHead(x, Goals.known(x) and (Goals.share(x) > 0 and _("%1 pages left", pages) or _("%1 pages", pages)) or _("about %1 pages, nobody knows for sure", pages))
    body[#body + 1] = Kit.text(_("I want to finish it by"), 18, { bold = true })
    body[#body + 1] = Kit.gap(S(8))
    local opts = { { _("2 weeks"), today + 13 }, { _("1 month"), today + 29 }, { _("2 months"), today + 60 }, { _("3 months"), today + 91 } }
    if v.month_end then
        local m = tonumber(Plan.date(v.month_end):sub(6, 7))
        opts[2] = { _("End of %1", monthName(m)), v.month_end }
    end
    local gap = S(8)
    local bw = math.floor((self.cw - 3 * gap) / 4)
    local chips = Kit.h{}
    for i, o in ipairs(opts) do
        if i > 1 then chips[#chips + 1] = Kit.space(gap) end
        chips[#chips + 1] = self:button{ text = o[1], w = bw, h = S(44), size = 13, on = v.by == o[2], tap = go(o[2]) }
    end
    self:newLine()
    body[#body + 1] = chips
    body[#body + 1] = Kit.gap(S(12))
    body[#body + 1] = self:stepper(self, self.cw, self:dateText(v.by), days == 1 and _("today") or _("in %1 days", days - 1), go(v.by - 1), go(v.by + 1), go(v.by - 7), go(v.by + 7))
    body[#body + 1] = Kit.gap(S(14))
    -- what it takes
    local iw = self.cw - 2 * S(14) - 2 * S(2)
    local box = Kit.v{ Kit.text(_("You have to read"), 15, { bold = true }), Kit.h{ align = "bottom", Kit.text(tostring(rate), 34, { serif = true }), Kit.space(S(8)), Kit.text(_("pages a day"), 18, { serif = true }) } }
    local words = {}
    if pace then words[1] = _("About %1 at your pace.", self:span(rate / pace * 3600)) end
    if #all.items > 1 or all.min > rate then words[#words + 1] = _("With your other goals, %1 a day in total.", all.target) end
    if #words > 0 then box[#box + 1] = Kit.para(table.concat(words, " "), 15, iw, { lh = 0.3 }) end
    local easier
    if average >= 1 then
        local a = math.floor(average + 0.5)
        local fits = math.max(average * 1.1, all.min)
        local say
        if all.target <= fits then say = _("It fits: you have been reading %1 a day.", a)
        else
            for by = v.by + 1, today + 365 do
                mine.by = by
                if Plan.need(all.items, today) <= fits then easier = by; break end
            end
            say = all.target <= average * 1.6 and _("It is more than the %1 a day you have been reading.", a) or _("It is a lot more than the %1 a day you have been reading.", a)
        end
        box[#box + 1] = Kit.gap(S(6))
        box[#box + 1] = Kit.para(say, 16, iw, { bold = true, lh = 0.25 })
    end
    body[#body + 1] = Kit.box(box, { border = S(2), pad = S(14), w = self.cw })
    body[#body + 1] = Kit.gap(S(14))
    local foot = Kit.h{ self:button{ text = _("Save the goal"), on = true, size = 16, h = S(48), padx = S(20), tap = function()
        Goals.set(x, v.by)
        self.stack = {}
        self.tab = "progress"
        self:tell(_("Goal saved: %1", x.title))
        self:update()
    end } }
    if easier then foot[2] = Kit.space(S(10)); foot[3] = self:button{ text = _("By %1 instead", self:dateText(easier)), h = S(48), tap = go(easier) } end
    self:newLine()
    body[#body + 1] = foot
    return { title = _("Finish it by a date"), back = true, body = body }
end

function Home:view_goal(v)
    local g = v.goal
    local s = Goals.state(g)
    local x, today = s.x, Goals.now()
    local all = Goals.today()
    local rate
    for _i, it in ipairs(all.items) do if it.goal == g then rate = it.rate end end
    local pace = Stats.pace()
    local at = math.max(1, math.floor(s.pages * Goals.share(x) + 0.5))
    local body = self:bookHead(x, (Goals.share(x) > 0 and _("Page %1 of %2", at, s.pages) or _("%1 pages", s.pages)) .. " · " .. _("by %1", self:dateText(s.by)), Goals.share(x))
    local status = self:goalStatus(s)
    body[#body + 1] = Kit.text(s.late and _("The date has passed") or s.behind >= 1 and _("You are %1", status) or s.behind <= -1 and _("You are %1", status) or _("You are on track"), 20, { bold = true })
    body[#body + 1] = Kit.gap(S(4))
    local left = math.floor(s.now + 0.5)
    local days = s.by - today + 1
    body[#body + 1] = Kit.para(s.late and _("%1 pages left.", left) or days == 1 and _("%1 pages left, and it is the last day.", left) or _("%1 pages left and %2 days to go.", left, days) .. (rate and " " .. _("That is %1 a day.", rate) or ""), 15, self.cw, { lh = 0.3 })
    body[#body + 1] = Kit.gap(S(14))
    -- what was left each morning, against the plan
    local span = math.max(1, s.by - s.start + 1)
    local list, last = {}, 1 - (g.from or 0)
    local step = math.max(1, math.ceil(span / 40))
    for i = 0, span - 1, step do
        local day = s.start + i
        if day <= today then
            for k = math.max(0, i - step + 1), i do local p = g.log and g.log[Plan.date(s.start + k)]; if p then last = 1 - p end end
            if day == today then last = math.min(last, 1 - Goals.share(x)) end
            list[#list + 1] = { v = last }
        else list[#list + 1] = { v = math.max(0, (1 - (g.from or 0)) * (1 - i / span)), hollow = true } end
    end
    if #list >= 3 then
        body[#body + 1] = Bars:new{ w = self.cw, h = S(110), list = list }
        body[#body + 1] = Kit.gap(S(3))
        body[#body + 1] = Kit.spread(self.cw, Kit.text(self:dateText(s.start), 12), Kit.text(self:dateText(s.by), 12))
        body[#body + 1] = Kit.gap(S(2))
        body[#body + 1] = Kit.para(_("What was left each day. Hollow bars are the plan."), 13, self.cw, { gray = true })
        body[#body + 1] = Kit.gap(S(14))
    end
    if s.late or s.behind >= 3 then
        body[#body + 1] = Kit.text(_("What now?"), 18, { bold = true })
        body[#body + 1] = Kit.gap(S(8))
        local gap = S(10)
        local bw = math.floor((self.cw - gap) / 2)
        local function option(top, big, sub, on, tap)
            local iw = bw - 2 * S(12) - 2 * S(2)
            local c = Kit.box(Kit.left(bw - 2 * S(2), S(92), Kit.h{ Kit.space(S(12)), Kit.v{ Kit.text(top, 13, { bold = true, w = iw }), Kit.text(big, 21, { serif = true, w = iw }), Kit.text(sub, 13, { w = iw }) } }), { border = S(2) })
            return self:touch(c, tap, nil, on)
        end
        local ends = Plan.ends(s.left, s.pace, today)
        local steady = math.ceil(s.pace - 1e-6)
        local h = Kit.h{}
        if not s.late then
            local more = math.ceil(s.left / days - 1e-6)
            h[1] = option(_("Keep the date"), _("%1 a day", more), pace and _("about %1", self:span(more / pace * 3600)) or "", true, function() Goals.set(x, s.by); self:tell(_("Goal saved: %1", x.title)); self:update() end)
            h[2] = Kit.space(gap)
        end
        h[#h + 1] = option(_("Keep the pace"), self:dateText(ends), _("%1 a day", steady) .. (pace and ", " .. _("about %1", self:span(steady / pace * 3600)) or ""), s.late, function() Goals.set(x, ends); self:tell(_("Goal saved: %1", x.title)); self:update() end)
        self:newLine()
        body[#body + 1] = h
        body[#body + 1] = Kit.gap(S(12))
    end
    body[#body + 1] = Kit.h{ self:button{ text = _("Choose another date"), h = S(46), tap = function() self:push{ view = "goal_book", entry = Path.entry(x) } end }, Kit.space(S(10)),
        self:button{ text = _("Remove the goal"), h = S(46), tap = function() Goals.remove(g); self:onGoBack() end } }
    self:newLine()
    return { title = _("Book goal"), back = true, body = body }
end

-- The books of a year ------------------------------------------------------------------------

function Home:view_year(v)
    local y, now = v.year, tonumber(os.date("%Y"))
    local g = Goals.year(y)
    local list = g.books
    local done = Goals.readIn(y)
    local left, pages = Goals.yearLeft(y)
    if not g.n then g.n = 12 end
    local function save() Goals.saveYears(); self:update() end
    local start = math.max(Goals.now(), Plan.day(y .. "-01-01"))
    local days = Plan.day(y .. "-12-31") - start + 1
    local pace = Stats.pace()
    local years = Kit.h{ self:button{ text = tostring(now), on = y == now, h = S(40), tap = function() v.year = now; self:update() end }, self:button{ text = tostring(now + 1), on = y == now + 1, h = S(40), tap = function() v.year = now + 1; self:update() end } }
    -- how many
    years = Kit.spread(self.cw, years, self:button{ text = _("Search for books"), h = S(40), size = 14, tap = function()
        self:askAdd(_("My books for %1", y), function(x) return Path.find(list, x) end, function(x)
            local k = Path.find(list, x)
            if k then table.remove(list, k) else list[#list + 1] = Path.entry(x); g.n = math.max(g.n, #list) end
            Goals.saveYears()
        end)
    end })
    self:newLine()
    local body = Kit.v{ years, Kit.gap(S(8)), self:stepper(self, self.cw, tostring(g.n), y == now and _("books, and you have read %1", #done) or _("books"), function() g.n = math.max(1, g.n - 1); save() end, function() g.n = g.n + 1; save() end), Kit.gap(S(6)), cells(self.cw, g.n, #done), Kit.gap(S(10)) }
    local rate = days > 0 and math.ceil(pages / days - 1e-6) or 0
    local say
    if #left == 0 then say = _("Choose the books and you will see how much to read each day.")
    else
        say = (#left == 1 and _("%1 pages in 1 book: %2 a day", math.floor(pages + 0.5), rate) or _("%1 pages in %2 books: %3 a day", math.floor(pages + 0.5), #left, rate)) .. (pace and ", " .. _("about %1", self:span(rate / pace * 3600)) or "") .. "."
        local short = g.n - #left - (y == now and #done or 0)
        if short > 0 then say = say .. " " .. (short == 1 and _("1 book still to choose.") or _("%1 books still to choose.", short)) end
    end
    body[#body + 1] = Kit.para(say, 15, self.cw, { lh = 0.3 })
    body[#body + 1] = Kit.gap(S(8))
    -- which ones: chosen first, in the order of the path; then what is on the path and started
    local rows, seen = {}, {}
    table.sort(list, function(a, b)
        local pa, pb = Path.find(Path.list(), Path.book(a)) or 1e6, Path.find(Path.list(), Path.book(b)) or 1e6
        if pa ~= pb then return pa < pb end
        return (a.title or "") < (b.title or "")
    end)
    local function key(x) return x.file or x.id or x.title end
    for _i, e in ipairs(list) do local x = Path.book(e); if not seen[key(x)] then seen[key(x)] = true; rows[#rows + 1] = { x = x, on = true } end end
    local function offer(x) if not seen[key(x)] and not Path.isRead(x) then seen[key(x)] = true; rows[#rows + 1] = { x = x } end end
    for _i, e in ipairs(Path.list()) do offer(Path.book(e)) end
    for _i, b in ipairs(Library.reading()) do offer(b) end
    local h = S(44)
    local avail = self.body_h - body:getSize().h
    body:resetLayout()
    local per = math.max(1, math.floor(avail / h))
    local n = math.max(1, math.ceil(#rows / per))
    local p = self:page("year", n)
    local sum = 0
    for i, r in ipairs(rows) do
        local size = Goals.pages(r.x) * (1 - Goals.share(r.x))
        if r.on and not Path.isRead(r.x) then sum = sum + size end
        if i > (p - 1) * per and i <= p * per then
            local when = ""
            if r.on then when = Path.isRead(r.x) and _("Read") or monthName(tonumber(Plan.date(start + math.max(0, math.ceil(sum / math.max(1, pages) * days) - 1)):sub(6, 7))) end
            local bx = S(18)
            local right = Kit.h{ Kit.text(Goals.known(r.x) and _("%1 pages", Goals.known(r.x)) or "", 13, { gray = true }), Kit.space(S(8)), Kit.left(S(84), h - 1, Kit.text(when, 14, { bold = true, w = S(84) })) }
            local tw = self.cw - bx - S(12) - right:getSize().w - S(10)
            local t = Kit.v{ Kit.text(r.x.title, 15, { bold = r.on, w = tw }), Kit.text(self:author(r.x) .. (r.x.file and "" or " · " .. _("Missing")), 12, { gray = true, w = tw }) }
            body[#body + 1] = self:touch(Kit.left(self.cw, h - 1, Kit.h{ Kit.bar(bx, bx, r.on and 1 or 0, S(2)), Kit.space(S(12)), Kit.spread(self.cw - bx - S(12), t, right) }), function()
                local k = Path.find(list, r.x)
                if k then table.remove(list, k) else list[#list + 1] = Path.entry(r.x); g.n = math.max(g.n, #list) end
                save()
            end, function() self:actions(r.x) end)
            self:newLine()
            body[#body + 1] = Kit.rule(self.cw, 1, Kit.LINE)
        end
    end
    return { title = _("My books for %1", y), back = true, body = body, pages = n, key = "year" }
end

-- Statistics -----------------------------------------------------------------------------------

function Home:view_stats()
    local kind, back = self.range or "month", self.back or 0
    local r = Stats.range(kind, back)
    local chips = Kit.h{}
    for _i, x in ipairs({ { "week", _("Week") }, { "month", _("Month") }, { "year", _("Year") } }) do
        if #chips > 0 then chips[#chips + 1] = Kit.space(S(8)) end
        chips[#chips + 1] = self:button{ text = x[2], on = kind == x[1], tap = function() self.range, self.back = x[1], 0; self:update() end }
    end
    local move = function(by) return function() self.back = math.max(0, back + by); self:update() end end
    local function named(range)
        local m, y = tonumber(os.date("%m", range.from)), os.date("%Y", range.from)
        if kind == "year" then return y end
        if kind == "week" then return os.date("%d/%m", range.from) .. " - " .. os.date("%d/%m", range.to - 43200) end
        return monthName(m, true) .. (y ~= os.date("%Y") and " " .. y or "")
    end
    local ar = Kit.h{ Kit.text(named(r), 15, { bold = true }), Kit.space(S(8)), self:button{ icon = "left", w = S(46), h = S(40), tap = move(1) }, Kit.space(S(8)), self:button{ icon = "right", w = S(46), h = S(40), tap = move(-1) } }
    self:newLine()
    local head = Kit.spread(self.cw, chips, ar)
    if chips:getSize().w + ar:getSize().w > self.cw then head = Kit.v{ chips, Kit.gap(S(8)), ar } end
    local wide = self.dimen.w > self.dimen.h
    local W = wide and math.floor((self.cw - S(30)) * 0.55) or self.cw
    local W2 = wide and self.cw - W - S(30) or self.cw
    -- days gone by, and the same stretch of the time before to compare with
    local till = math.min(os.time(), r.to)
    local gone = math.max(1, math.ceil((till - r.from) / 86400 - 0.05))
    local before = Stats.range(kind, back + 1)
    local bp, bs = 0, 0
    for _k, d in pairs(Stats.days(before.from, math.min(before.to, before.from + (till - r.from)))) do bp, bs = bp + d.pages, bs + d.secs end
    local function versus(a, b)
        if b <= 0 or a <= 0 then return "" end
        local p = math.floor((a / b - 1) * 100 + 0.5)
        if p == 0 then return _("same as before") end
        if p > 300 then return _("much more than before") end
        return p > 0 and _("%1 more than before", p .. "%") or _("%1 less than before", -p .. "%")
    end
    local met = kind ~= "year" and Goals.daysMet(r.from, r.to)
    local chart_h = wide and self.body_h - S(190) or math.min(S(210), math.floor(self.body_h * 0.30))
    local goal = Goals.minimum()
    local list, names = {}, Kit.h{}
    local slot = W / #r.bars
    for i, b in ipairs(r.bars) do
        list[i] = { v = b.pages, hollow = kind ~= "year" and b.pages < goal }
        local label = kind == "week" and lang(DAYS)[b.wday] .. " " .. b.day or kind == "month" and ((b.day == 1 or b.day % 5 == 0) and tostring(b.day) or "") or monthName(b.month, true):sub(1, 1)
        local cw = math.floor(i * slot) - math.floor((i - 1) * slot)
        names[i] = Kit.center(cw, S(18), Kit.text(label, kind == "month" and 11 or 13))
    end
    local a = Kit.v{ Kit.para(met and _("You read %1 of %2 days, and met your goal on %3", r.active, gone, met) or _("You read %1 of %2 days", r.active, gone), 18, W, { bold = true, lh = 0.2 }), Kit.gap(S(8)),
        Bars:new{ w = W, h = chart_h, list = list, goal = kind ~= "year" and goal or nil }, names, Kit.gap(S(3)),
        Kit.para(kind == "year" and _("Pages a month.") or _("Pages a day. Filled bars: days you met your goal."), 13, W, { gray = true }) }
    local cw = math.floor(W2 / 4)
    local function stat(big, small, sub) return Kit.v{ Kit.text(big, 21, { serif = true, w = cw - S(6) }), Kit.text(small, 13, { w = cw - S(6) }), Kit.para(sub or "", 11, cw - S(8), { gray = true, lh = 0.1 }), Kit.rule(cw, 0) } end
    local speed = r.secs > 0 and math.floor(r.pages / r.secs * 3600 + 0.5) or 0
    local four = Kit.h{ align = "top", stat(tostring(r.pages), _("pages"), versus(r.pages, bp)), stat(self:hours(r.secs), _("of reading"), versus(r.secs, bs)), stat(tostring(speed), _("pages an hour")), stat(tostring(r.best), _("your best day")) }
    local half = math.floor((W2 - S(20)) / 2)
    local function title(t) return Kit.text(t, 16, { bold = true, w = half }) end
    local books = Kit.v{ title(_("What you read")), Kit.gap(S(6)) }
    local rows = wide and 6 or 4
    for i, b in ipairs(Stats.byBook(r.from, r.to)) do
        if i > rows then break end
        local n = Kit.text(tostring(b.pages), 13, { bold = true })
        books[#books + 1] = Kit.left(half, S(22), Kit.spread(half, Kit.text(b.title, 13, { w = half - n:getSize().w - S(8) }), n))
    end
    books[#books + 1] = Kit.rule(half, 0)
    local times = Kit.v{}
    local t = Stats.byTime(r.from, r.to)
    if t then
        times[1] = title(_("When you read")); times[2] = Kit.gap(S(6))
        local max = math.max(unpack(t))
        for _i, x in ipairs({ { _("Morning"), t[2] }, { _("Afternoon"), t[3] }, { _("Evening"), t[4] }, { _("Night"), t[1] } }) do
            local lw, pw = math.min(S(88), math.floor(half * 0.42)), S(38)
            local full = half - lw - pw
            times[#times + 1] = Kit.left(half, S(22), Kit.h{ Kit.left(lw, S(22), Kit.text(x[1], 13, { w = lw - S(4) })), Kit.left(full, S(22), Kit.rule(math.floor(full * x[2] / max), S(9))), Kit.center(pw, S(22), Kit.text(math.floor(x[2] * 100 + 0.5) .. "%", 13, { bold = true })) })
        end
    end
    local b = Kit.v{ four, Kit.gap(S(8)), Kit.rule(W2, 1, Kit.LINE), Kit.gap(S(8)), Kit.h{ align = "top", books, Kit.space(S(20)), times }, Kit.gap(S(8)), Kit.rule(W2, 1, Kit.LINE), Kit.gap(S(8)) }
    local _streak, best = Stats.streak()
    local words = { best > 1 and _("Your longest streak: %1 days.", best) or nil }
    local goals_met = Store.opt("goals_met", {})
    if goals_met[1] then words[#words + 1] = _("Goals met: %1. The last one, %2.", #goals_met, goals_met[1].title) end
    local pend = Sync.pending()
    words[#words + 1] = (not Store.token() or not Store.opt("send_progress", true)) and _("Without Hardcover: your progress stays on this device.")
        or pend == 1 and _("1 change waiting for a connection.") or pend > 1 and _("%1 changes waiting for a connection.", pend) or _("Hardcover up to date.") .. " " .. _("Last sent: %1.", self:when(Store.queue("last_sent")))
    b[#b + 1] = Kit.para(table.concat(words, " "), 13, W2, { lh = 0.3, max_h = S(60) })
    local body = wide and Kit.h{ align = "top", a, Kit.space(S(30)), b } or Kit.v{ a, Kit.gap(S(8)), Kit.rule(W, 1, Kit.LINE), Kit.gap(S(8)), b }
    return { title = _("Statistics"), back = true, body = Kit.v{ head, Kit.gap(S(12)), body } }
end

end
