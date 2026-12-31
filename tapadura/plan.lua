-- How much to read each day to finish on time. Pure Lua: covered by spec/run.lua
local M = {}

-- "2026-12-28" -> a number that grows by one each day, and back
function M.day(s)
    local y, m, d = s:match("^(%d+)-(%d+)-(%d+)")
    y, m, d = tonumber(y), tonumber(m), tonumber(d)
    if m <= 2 then y = y - 1 end
    local era = math.floor(y / 400)
    local yoe = y - era * 400
    local doy = math.floor((153 * (m + (m > 2 and -3 or 9)) + 2) / 5) + d - 1
    return era * 146097 + yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy
end
function M.date(n)
    local era = math.floor(n / 146097)
    local doe = n - era * 146097
    local yoe = math.floor((doe - math.floor(doe / 1460) + math.floor(doe / 36524) - math.floor(doe / 146096)) / 365)
    local doy = doe - (365 * yoe + math.floor(yoe / 4) - math.floor(yoe / 100))
    local mp = math.floor((5 * doy + 2) / 153)
    local d = doy - math.floor((153 * mp + 2) / 5) + 1
    local m = mp + (mp < 10 and 3 or -9)
    return string.format("%04d-%02d-%02d", yoe + era * 400 + (m <= 2 and 1 or 0), m, d)
end

--[[ need(items, today): items = { { left = pages left when today began, by = day } }, any order.
    What ends first is read first, so the need is the steepest stretch and not the sum of all.
    Sets item.rate: its own pages a day once its turn comes. Late items do not count. ]]
function M.need(items, today)
    local list = {}
    for _, it in ipairs(items) do
        it.rate = nil
        if it.by >= today and it.left > 0 then list[#list + 1] = it end
    end
    table.sort(list, function(a, b) if a.by ~= b.by then return a.by < b.by end; return a.left < b.left end)
    local need, all, before = 0, 0, today - 1
    for _, it in ipairs(list) do
        all = all + it.left
        need = math.max(need, math.ceil(all / (it.by - today + 1) - 1e-6))
        local span = it.by - before
        if span < 1 then span = it.by - today + 1 end
        it.rate = math.ceil(it.left / span - 1e-6)
        before = it.by
    end
    return need
end

-- Days behind the plan (negative: ahead). total: pages when it was set; left: when today began
function M.behind(total, left, start, by, today)
    local days = by - start + 1
    if total <= 0 or days <= 0 then return 0 end
    local rate = total / days
    local d = (left - (total - rate * math.min(days, today - start))) / rate
    return d >= 0 and math.floor(d + 0.1) or -math.floor(-d + 0.1)
end

-- The first day by which `left` pages are done at `rate` a day, starting today
function M.ends(left, rate, today) return today + math.max(1, math.ceil(left / math.max(rate, 0.1) - 1e-6)) - 1 end

return M
