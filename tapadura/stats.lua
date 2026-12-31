-- Reading statistics, from KOReader's own database (read only).
local DataStorage = require("datastorage")
local lfs = require("libs/libkoreader-lfs")
local Store = require("tapadura/store")
local Stats = {}

local function goals() return G_reader_settings:readSetting("reading_goal_settings") or {} end

function Stats.dayGoal()
    local g = Store.opt("goal_day")
    if g then return g end
    local d = goals().global_daily
    return type(d) == "table" and tonumber(d.target_pages) or 10
end

function Stats.yearGoal()
    local g = Store.opt("goal_year")
    if g then return g end
    for _, y in pairs(goals()) do
        if type(y) == "table" and tonumber(y.target_books) then return tonumber(y.target_books) end
    end
    return 12
end

local function midnight(t)
    local d = os.date("*t", t)
    return os.time{ year = d.year, month = d.month, day = d.day, hour = 0 }
end
Stats.midnight = midnight

local function query(sql)
    local path = DataStorage:getSettingsDir() .. "/statistics.sqlite3"
    if not lfs.attributes(path, "size") then return nil, false end
    local res
    local ok = pcall(function()
        local db = require("lua-ljsqlite3/init").open(path, "ro")
        res = db:exec(sql)
        db:close()
    end)
    return res, ok
end
local PAGES = "count(DISTINCT id_book || '-' || page), sum(duration)"

-- days(from, to) -> { ["2026-09-13"] = { pages, secs } }
function Stats.days(from, to)
    local r = {}
    local res, ok = query(string.format("SELECT date(start_time, 'unixepoch', 'localtime'), %s FROM page_stat_data WHERE start_time >= %d AND start_time < %d GROUP BY 1", PAGES, from, to))
    for i = 1, res and #res[1] or 0 do r[tostring(res[1][i])] = { pages = tonumber(res[2][i]), secs = tonumber(res[3][i]) } end
    return r, ok
end

-- What was read: { { title, pages, secs } }, the most first
function Stats.byBook(from, to)
    local r = {}
    local res = query(string.format("SELECT b.title, %s FROM page_stat_data p JOIN book b ON b.id = p.id_book WHERE start_time >= %d AND start_time < %d GROUP BY id_book ORDER BY 3 DESC", PAGES, from, to))
    for i = 1, res and #res[1] or 0 do r[i] = { title = tostring(res[1][i]), pages = tonumber(res[2][i]), secs = tonumber(res[3][i]) } end
    return r
end

-- When: share (0..1) of the time read at night until 6, in the morning until 12, in the afternoon until 19, in the evening
function Stats.byTime(from, to)
    local r, all = { 0, 0, 0, 0 }, 0
    local res = query(string.format("SELECT CAST(strftime('%%H', start_time, 'unixepoch', 'localtime') AS INTEGER), sum(duration) FROM page_stat_data WHERE start_time >= %d AND start_time < %d GROUP BY 1", from, to))
    for i = 1, res and #res[1] or 0 do
        local h, secs = tonumber(res[1][i]), tonumber(res[2][i])
        local k = h < 6 and 1 or h < 12 and 2 or h < 19 and 3 or 4
        r[k], all = r[k] + secs, all + secs
    end
    if all == 0 then return end
    for k = 1, 4 do r[k] = r[k] / all end
    return r
end

-- Pages an hour lately, or nil with too little to say
local pace, pace_day
function Stats.pace()
    local day = os.date("%Y-%m-%d")
    if pace_day == day then return pace or nil end
    pace_day, pace = day, false
    for _, back in ipairs({ 60, 730 }) do
        local pages, secs = 0, 0
        for _k, d in pairs(Stats.days(os.time() - back * 86400, os.time() + 3600)) do pages, secs = pages + d.pages, secs + d.secs end
        if pages >= 30 and secs > 0 then pace = pages / secs * 3600; break end
    end
    return pace or nil
end

-- Pages a day over the last n days, counting the ones without reading
function Stats.average(n)
    local pages, from = 0, midnight(os.time()) - n * 86400
    for _k, d in pairs(Stats.days(from, from + n * 86400)) do pages = pages + d.pages end
    return pages / n
end

-- Days in a row with some reading, up to today (today may still come), and the longest ever
function Stats.streak()
    local days = Stats.days(0, os.time() + 86400)
    local function key(back) local d = os.date("*t"); return os.date("%Y-%m-%d", os.time{ year = d.year, month = d.month, day = d.day - back, hour = 12 }) end
    local n, i = 0, days[key(0)] and 0 or 1
    while days[key(i)] do n, i = n + 1, i + 1 end
    local list, best, run, last = {}, 0, 0, nil
    for k in pairs(days) do list[#list + 1] = k end
    table.sort(list)
    for _k, k in ipairs(list) do
        local y, m, d = k:match("(%d+)-(%d+)-(%d+)")
        local t = os.time{ year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = 12 }
        run = last and math.floor((t - last) / 86400 + 0.5) == 1 and run + 1 or 1
        best, last = math.max(best, run), t
    end
    return n, math.max(best, n)
end

local today_at, today_pages = 0, 0
function Stats.changed() today_at, pace_day = 0, nil end
function Stats.today()
    if os.time() - today_at < 60 and os.date("%d", today_at) == os.date("%d") then return today_pages end
    local t = midnight(os.time())
    local d = Stats.days(t, t + 86400 + 3600)[os.date("%Y-%m-%d")]
    today_at, today_pages = os.time(), d and d.pages or 0
    return today_pages
end

--[[ range(kind, back): "week" | "month" | "year", back periods before now
    -> { from, to, bars = { { label, pages, secs } }, pages, secs, active, best, days } ]]
function Stats.range(kind, back)
    local now = os.date("*t")
    local r = { kind = kind, bars = {}, pages = 0, secs = 0, active = 0, best = 0, days = 0, met = 0 }
    if kind == "week" then
        local monday = now.day - ((now.wday + 5) % 7) - 7 * back
        r.from = os.time{ year = now.year, month = now.month, day = monday, hour = 0 }
        r.to = os.time{ year = now.year, month = now.month, day = monday + 7, hour = 0 }
    elseif kind == "month" then
        r.from = os.time{ year = now.year, month = now.month - back, day = 1, hour = 0 }
        r.to = os.time{ year = now.year, month = now.month - back + 1, day = 1, hour = 0 }
    else
        r.from = os.time{ year = now.year - back, month = 1, day = 1, hour = 0 }
        r.to = os.time{ year = now.year - back + 1, month = 1, day = 1, hour = 0 }
    end
    local days = Stats.days(r.from, r.to)
    local goal, f = Stats.dayGoal(), os.date("*t", r.from)
    local bar
    for i = 0, 366 do
        local t = os.time{ year = f.year, month = f.month, day = f.day + i, hour = 12 }
        if t >= r.to then break end
        local d = os.date("*t", t)
        local x = days[os.date("%Y-%m-%d", t)] or { pages = 0, secs = 0 }
        if kind ~= "year" or not bar or bar.month ~= d.month then
            bar = { day = d.day, wday = d.wday, month = d.month, pages = 0, secs = 0, future = t > os.time() + 43200 }
            r.bars[#r.bars + 1] = bar
        end
        bar.pages, bar.secs = bar.pages + x.pages, bar.secs + x.secs
        r.pages, r.secs = r.pages + x.pages, r.secs + x.secs
        r.days = r.days + 1
        if x.pages > 0 then r.active = r.active + 1 end
        if x.pages >= goal then r.met = r.met + 1 end
        r.best = math.max(r.best, x.pages)
    end
    return r
end

return Stats
