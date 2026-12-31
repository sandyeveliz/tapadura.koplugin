--[[ Goals: books with a date, the books of a year and a daily minimum.
    settings: goal_books = { { file, id, title, author, by, start, from, log = { [date] = share read } } },
    goal_years = { ["2027"] = { n, books = { entries } } }, goal_day, goal_unit = "pages" | "minutes", goals_met. ]]
local Data = require("tapadura/data")
local Library = require("tapadura/library")
local Path = require("tapadura/path")
local Plan = require("tapadura/plan")
local Stats = require("tapadura/stats")
local Store = require("tapadura/store")

local Goals = {}

function Goals.now() return Plan.day(os.date("%Y-%m-%d")) end

-- Pages of a book: on this device if it was opened here, else what Hardcover says. nil: nobody knows
function Goals.known(x)
    if x.pages and x.pages > 0 then return x.pages end
    local h = x.file and x.link and Data.book(x.link.id)
    return h and h.pages and h.pages > 0 and h.pages or nil
end
function Goals.pages(x) return Goals.known(x) or 350 end -- an average novel
local function share(x) return Path.isRead(x) and 1 or x.file and math.min(1, x.pct or 0) or 0 end
Goals.share = share

--[[ The share read when today began, noted the first time it is asked for each day: what is read during
    the day must not lower what was asked for that day. ]]
local function atDawn(e, x)
    local today = os.date("%Y-%m-%d")
    local snap = Store.opt("goal_dawn")
    if not snap or snap.day ~= today then snap = { day = today, share = {} } end
    local key = e.file or tostring(e.id or e.title)
    if not snap.share[key] then
        snap.share[key] = share(x)
        if e.by then e.log = e.log or {}; e.log[today] = snap.share[key] end
        Store.setOpt("goal_dawn", snap)
    end
    return math.min(snap.share[key], share(x))
end

function Goals.books() return Store.opt("goal_books", {}) end
function Goals.save() Store.setOpt("goal_books", Goals.books()) end
function Goals.find(x) local i = Path.find(Goals.books(), x); return i and Goals.books()[i], i end

function Goals.set(x, by)
    local l = Goals.books()
    local g = Goals.find(x)
    if not g then g = Path.entry(x); l[#l + 1] = g end
    g.by, g.start = Plan.date(by), os.date("%Y-%m-%d")
    g.from = atDawn(g, x)
    g.log = g.log or {}
    g.log[g.start] = g.from
    table.sort(l, function(a, b) return a.by < b.by end)
    Goals.save()
    return g
end
function Goals.remove(g)
    local l = Goals.books()
    for i, x in ipairs(l) do if x == g then table.remove(l, i); break end end
    Goals.save()
end

-- Finished books leave the list and are remembered
function Goals.prune()
    local l, met = Goals.books(), nil
    for i = #l, 1, -1 do
        if Path.isRead(Path.book(l[i])) then
            met = met or Store.opt("goals_met", {})
            table.insert(met, 1, { title = l[i].title, by = l[i].by, day = os.date("%Y-%m-%d") })
            table.remove(l, i)
        end
    end
    if met then
        while #met > 20 do table.remove(met) end
        Store.setOpt("goals_met", met)
        Goals.save()
    end
end

-- One goal as it is: { x, pages, left (when today began), now, by, start, behind, late }
function Goals.state(g)
    local x, today = Path.book(g), Goals.now()
    local pages = Goals.pages(x)
    local s = { goal = g, x = x, pages = pages, left = pages * (1 - atDawn(g, x)), now = pages * (1 - share(x)), by = Plan.day(g.by), start = Plan.day(g.start) }
    s.total = pages * (1 - (g.from or 0))
    s.late = s.by < today
    s.behind = Plan.behind(s.total, s.left, s.start, s.by, today)
    s.pace = s.total / math.max(1, s.by - s.start + 1) -- the pages a day it was set at
    return s
end

function Goals.years() return Store.opt("goal_years", {}) end
function Goals.year(y)
    local t = Goals.years()[tostring(y)]
    if not t then
        t = { books = {}, n = tostring(y) == os.date("%Y") and Stats.yearGoal() or nil }
        Goals.years()[tostring(y)] = t
    end
    return t
end
function Goals.saveYears() Store.setOpt("goal_years", Goals.years()) end

function Goals.readIn(y)
    local r = {}
    for _, b in ipairs(Library.get()) do if b.state == "read" and b.last > 0 and os.date("%Y", b.last) == tostring(y) then r[#r + 1] = b end end
    return r
end

-- The chosen books of a year still to read: { entry, x, left }
function Goals.yearLeft(y)
    local r, all = {}, 0
    for _, e in ipairs(Goals.year(y).books) do
        local x = Path.book(e)
        local left = Goals.pages(x) * (1 - atDawn(e, x))
        if not Path.isRead(x) then r[#r + 1] = { entry = e, x = x, left = left }; all = all + left end
    end
    return r, all
end

--[[ today(extra): { target, need, min, items }. extra: { x, by }, a goal being thought about.
    target: what the books ask for or the daily minimum, whichever is more. ]]
function Goals.today(extra)
    local today, items, dated = Goals.now(), {}, {}
    for _, g in ipairs(Goals.books()) do
        if not (extra and Path.find({ g }, extra.x)) then items[#items + 1] = Goals.state(g); dated[#dated + 1] = g end
    end
    if extra then
        local e = Path.entry(extra.x)
        items[#items + 1] = { x = extra.x, left = Goals.pages(extra.x) * (1 - atDawn(e, extra.x)), by = extra.by, extra = true }
        dated[#dated + 1] = e
    end
    local y = os.date("%Y")
    for _, l in ipairs((Goals.yearLeft(y))) do
        if not Path.find(dated, l.x) then items[#items + 1] = { x = l.x, left = l.left, by = Plan.day(y .. "-12-31"), year = true } end
    end
    local r = { items = items, need = Plan.need(items, today), min = Goals.minimum() }
    r.target = math.max(r.need, r.min, 1)
    return r
end

-- The daily minimum, in pages
function Goals.minimum()
    local n = Stats.dayGoal()
    if Goals.unit() == "minutes" then return math.ceil(n / 60 * (Stats.pace() or 40)) end
    return n
end
function Goals.unit() return Store.opt("goal_unit", "pages") end

-- Days with the minimum met, out of those gone by in a range from Stats
function Goals.daysMet(from, to)
    local n, minutes, goal = 0, Goals.unit() == "minutes", Stats.dayGoal()
    for _, d in pairs(Stats.days(from, to)) do
        if minutes and d.secs >= goal * 60 or not minutes and d.pages >= goal then n = n + 1 end
    end
    return n
end

return Goals
