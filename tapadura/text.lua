-- Text helpers shared by grouping and matching. Pure Lua: covered by spec/run.lua
local M = {}

local fold = {}
for plain, list in pairs({
    a = "á à â ä ã å ā Á À Â Ä Ã Å Ā", e = "é è ê ë ē É È Ê Ë Ē", i = "í ì î ï ī Í Ì Î Ï Ī",
    o = "ó ò ô ö õ ø ō Ó Ò Ô Ö Õ Ø Ō", u = "ú ù û ü ū Ú Ù Û Ü Ū", n = "ñ Ñ ń", c = "ç Ç ć č", s = "ś š Š", z = "ž ź ż", l = "ł Ł", y = "ý ÿ",
}) do
    for ch in list:gmatch("%S+") do fold[ch] = plain end
end

-- lower case, no accents, only letters, digits and single spaces.
-- Letters of other scripts are kept as they are.
function M.norm(s)
    if type(s) ~= "string" then return "" end
    s = s:gsub("[\204\205][\128-\191]", "") -- combining accents
    s = s:gsub("[%z\1-\127\194-\244][\128-\191]*", function(ch)
        if #ch == 1 then return nil end
        if fold[ch] then return fold[ch] end
        local b = ch:byte()
        if b == 226 or b == 194 then return " " end -- punctuation
    end)
    s = s:lower():gsub("['`]", ""):gsub("[%z\1-\47\58-\96\123-\127]", " ")
    return (s:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""))
end

-- For alphabetical order, from normalised text: "the expanse" goes under E
local articles = { the = true, a = true, an = true, el = true, la = true, los = true, las = true, un = true, una = true }
function M.sortKey(n)
    local first, rest = n:match("^(%S+) (.+)$")
    return first and articles[first] and rest or n
end

-- The letter a sort key is filed under. Numbers, and what has no letters, go together.
function M.initial(key)
    local ch = key:match("^[%z\1-\127\194-\244][\128-\191]*") or ""
    if ch == "" or ch:match("^%d") then return "#" end
    return ch:upper()
end

--[[ The letters for an index with room for `max`: { { label, first = position, last } }. keys: sorted.
    With more letters than room, the neighbours with the fewest books share a place: "X-Z". ]]
function M.letters(keys, max)
    local all = {}
    for i, k in ipairs(keys) do
        local l = M.initial(k)
        if not all[#all] or all[#all].label ~= l then all[#all + 1] = { label = l, first = i } end
        all[#all].last = i
    end
    while #all > math.max(1, max) do
        local at, least
        for i = 1, #all - 1 do
            local n = all[i + 1].last - all[i].first
            if not least or n < least then at, least = i, n end
        end
        local a, z = all[at], table.remove(all, at + 1)
        a.from, a.last = a.from or a.label, z.last
        a.label = a.from .. "-" .. (z.to or z.label)
        a.to = z.to or z.label
    end
    return all
end

-- Titles that are really file names: "02 - Luna_llena_Jim_Butcher (Z-Library)"
function M.cleanTitle(title, author)
    local t = (title or ""):gsub("_", " ")
    t = t:gsub("%b[]", " "):gsub("%(%s*[Zz]%-?[Ll]ibrary%s*%)", " ")
    if author and author ~= "" then
        local plain = author:gsub("%p", "%%%1")
        t = t:gsub("%s*%(?" .. plain .. "%)?%s*$", "")
    end
    t = t:gsub("^%s*%d+[%.%d]*%s*[%-–%.]%s+", "")
    t = t:gsub("%s+", " "):gsub("^%s", ""):gsub("%s$", "")
    return t ~= "" and t or (title or "")
end

local function bigrams(s)
    local t, n = {}, 0
    for i = 1, #s - 1 do
        local b = s:sub(i, i + 1)
        t[b] = (t[b] or 0) + 1
        n = n + 1
    end
    return t, n
end

-- 0..1, on already normalised strings
function M.similar(a, b)
    if a == "" or b == "" then return 0 end
    if a == b then return 1 end
    local ta, na = bigrams(a)
    local tb, nb = bigrams(b)
    if na == 0 or nb == 0 then return 0 end
    local common = 0
    for k, v in pairs(ta) do common = common + math.min(v, tb[k] or 0) end
    return 2 * common / (na + nb)
end

-- First author, "Last, First" put right
function M.firstAuthor(authors)
    local a = (authors or ""):match("^[^\n;&]+") or ""
    local last, first = a:match("^%s*([^,]+),%s*(.+)$")
    if last then a = first .. " " .. last end
    return (a:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- Who wrote it, among everybody who worked on it: { { role, name } }. Illustrators may come first.
function M.writer(people)
    for _, p in ipairs(people) do
        local r = type(p.role) == "string" and p.role:lower() or ""
        if r == "" or r == "author" or r == "writer" then return p.name end
    end
    return people[1] and people[1].name
end

function M.surname(author)
    local n = M.norm(author)
    return n:match("(%S+)$") or ""
end

function M.originalTitle(description)
    if type(description) ~= "string" then return end
    local t = description:match("T[ií]tulo original:%s*([^<\n]+)") or description:match("T\195\173tulo original:%s*([^<\n]+)")
        or description:match("[Oo]riginal title:%s*([^<\n]+)")
    if t then
        t = t:gsub("&amp;", "&"):gsub("&#39;", "'"):gsub("&quot;", '"'):gsub("%s+$", "")
        if #t < 120 then return t end
    end
end

-- Is the book out? Hardcover also lists announced ones, with the date they are expected.
-- date "2031-12-01" or nil, year or nil, today "2026-12-27". nil: nobody knows.
function M.isOut(date, year, today)
    if type(date) == "string" and date:match("^%d%d%d%d%-%d%d%-%d%d") then return date:sub(1, 10) <= today end
    if tonumber(year) then return tonumber(year) <= tonumber(today:sub(1, 4)) end
end

return M
