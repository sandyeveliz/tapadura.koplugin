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

-- days(from, to) -> { ["2026-09-13"] = { pages, secs } }
function Stats.days(from, to)
    local path = DataStorage:getSettingsDir() .. "/statistics.sqlite3"
    local r = {}
    if not lfs.attributes(path, "size") then return r, false end
    local ok = pcall(function()
        local db = require("lua-ljsqlite3/init").open(path, "ro")
        local res = db:exec(string.format([[SELECT date(start_time, 'unixepoch', 'localtime'), count(DISTINCT id_book || '-' || page), sum(duration)
            FROM page_stat_data WHERE start_time >= %d AND start_time < %d GROUP BY 1]], from, to))
        for i = 1, res and #res[1] or 0 do r[tostring(res[1][i])] = { pages = tonumber(res[2][i]), secs = tonumber(res[3][i]) } end
        db:close()
    end)
    return r, ok
end

local today_at, today_pages = 0, 0
function Stats.changed() today_at = 0 end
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
