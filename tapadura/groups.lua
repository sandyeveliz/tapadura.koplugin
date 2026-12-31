-- Series and universes from the local library, plus what Hardcover knows about linked books.
local Match = require("tapadura/match")
local text = require("tapadura/text")
local universes = require("tapadura/universes")

local Groups = {}

local function any(list, s)
    for _, p in ipairs(list or {}) do
        if s:find(p, 1, true) then return true end
    end
end

function Groups.universeOf(book, spanish)
    local k = book._norm -- kept: this runs for every book each time the library is grouped
    if not k or k.series ~= book.series or k.title ~= book.title then
        k = { series = book.series, title = book.title, text.norm(book.series), text.norm(book.title), text.norm(book.authors), text.norm(book.tags), text.norm(book.original) }
        book._norm = k
    end
    local ns, nt, na, nk, no = k[1], k[2], k[3], k[4], k[5]
    for _, u in ipairs(universes) do
        local by = not u.author or na:find(u.author, 1, true)
        if by and ((ns ~= "" and any(u.series, ns)) or any(u.titles, nt) or any(u.titles, no) or any(u.tags, nk)) then
            return spanish and u.name or u.en or u.name
        end
    end
    return book.hc_universe
end

local function byIndex(a, b)
    local ia, ib = a.index or 1e6, b.index or 1e6
    if ia ~= ib then return ia < ib end
    return a.title < b.title
end

--[[ build(books) -> { series = {list}, universes = {list}, loose = {books} }
    A group: { name, books (sorted), read, author, universe, groups (universes and authors) }
    Also az = { universe, series, author, title }: the same in alphabetical order, with keys[x] to sort by. ]]
function Groups.build(books, spanish)
    local series, universe, loose = {}, {}, {}
    local slist, ulist = {}, {}
    for _, b in ipairs(books) do
        b.universe = Groups.universeOf(b, spanish)
        if b.series and b.series ~= "" then
            local s = series[b.series]
            if not s then
                s = { kind = "series", name = b.series, books = {}, read = 0, authors = {}, nauthors = 0, universe = b.universe }
                series[b.series] = s
                slist[#slist + 1] = s
            end
            s.books[#s.books + 1] = b
            if b.state == "read" then s.read = s.read + 1 end
            local a = text.firstAuthor(b.authors)
            if a ~= "" and not s.authors[a] then s.authors[a] = true; s.nauthors = s.nauthors + 1; s.author = a end
        elseif not b.universe then
            loose[#loose + 1] = b
        end
        if b.universe then
            local u = universe[b.universe]
            if not u then
                u = { kind = "universe", name = b.universe, books = {}, read = 0, sub = {}, groups = {} }
                universe[b.universe] = u
                ulist[#ulist + 1] = u
            end
            u.books[#u.books + 1] = b
            if b.state == "read" then u.read = u.read + 1 end
            -- inside a universe: what the file says (its series, or a tag naming the trilogy)
            -- and only then Hardcover, which may split one trilogy under two names
            local g = b.series
            if not g or g == "" or text.norm(g) == text.norm(b.universe) or b.series_from_hc then
                g = nil
                for tag in (b.subgroup_tags and b.tags or ""):gmatch("[^\n,;]+") do
                    tag = tag:gsub("^%s+", ""):gsub("%s+$", "")
                    if b.subgroup_tags[tag] then g = tag; break end
                end
                g = g or b.hc_series
            end
            local key = g or ""
            if not u.sub[key] then
                u.sub[key] = { name = key, books = {} }
                u.groups[#u.groups + 1] = u.sub[key]
            end
            local list = u.sub[key].books
            list[#list + 1] = b
        end
    end
    for _, s in ipairs(slist) do table.sort(s.books, byIndex) end
    for _, u in ipairs(ulist) do
        table.sort(u.books, function(a, b)
            if (a.series or "") ~= (b.series or "") then return (a.series or "\255") < (b.series or "\255") end
            return byIndex(a, b)
        end)
        for _, g in ipairs(u.groups) do table.sort(g.books, byIndex) end
        table.sort(u.groups, function(a, b)
            if (a.name == "") ~= (b.name == "") then return b.name == "" end
            local ia, ib = a.books[1].index or 0, b.books[1].index or 0
            if a.books[1].series == b.books[1].series and ia ~= ib then return ia < ib end
            return a.name < b.name
        end)
    end
    local function bigFirst(a, b)
        local la, lb = 0, 0
        for _, x in ipairs(a.books) do la = math.max(la, x.last or 0) end
        for _, x in ipairs(b.books) do lb = math.max(lb, x.last or 0) end
        if la ~= lb then return la > lb end
        if #a.books ~= #b.books then return #a.books > #b.books end
        return a.name < b.name
    end
    table.sort(slist, bigFirst)
    table.sort(ulist, bigFirst)
    table.sort(loose, function(a, b) return a.title < b.title end)
    local authors, by_author = Groups.authors(books)
    local az = { universe = {}, series = {}, author = {}, title = {}, keys = {} }
    local function fill(kind, list, key)
        for i, x in ipairs(list) do az[kind][i] = x; az.keys[x] = key(x) end
        table.sort(az[kind], function(a, b)
            local ka, kb = az.keys[a], az.keys[b]
            if ka ~= kb then return ka < kb end
            return (a.file or a.name) < (b.file or b.name)
        end)
    end
    local function byName(g) return text.sortKey(text.norm(g.name)) end
    fill("universe", ulist, byName)
    fill("series", slist, byName)
    fill("author", authors, function(g)
        local n = text.norm(g.name)
        return Match.anonymous(g.name) and n or text.surname(g.name) .. " " .. n
    end)
    fill("title", books, function(b) return text.sortKey(b._norm and b._norm[2] or text.norm(b.title)) end)
    return { series = slist, universes = ulist, loose = loose, by_series = series, by_universe = universe, by_author = by_author, az = az }
end

-- By first author, each with its series and then the rest. The same name may be written in several ways.
local first = {}
function Groups.authors(books)
    local list, by_key, by_name = {}, {}, {}
    for _, b in ipairs(books) do
        local raw = b.authors or ""
        local seen = first[raw] -- kept: this runs each time the library is grouped
        if not seen then
            local n = text.firstAuthor(raw)
            seen = { n, text.norm(n) }
            first[raw] = seen
        end
        local name, key = seen[1], seen[2]
        local a = by_key[key]
        if not a then
            a = { kind = "author", name = name, books = {}, read = 0, sub = {}, groups = {} }
            by_key[key], by_name[name] = a, a
            list[#list + 1] = a
        end
        a.books[#a.books + 1] = b
        if b.state == "read" then a.read = a.read + 1 end
        local s = b.series or ""
        if not a.sub[s] then a.sub[s] = { name = s, books = {} }; a.groups[#a.groups + 1] = a.sub[s] end
        table.insert(a.sub[s].books, b)
    end
    for _, a in ipairs(list) do
        table.sort(a.groups, function(x, y)
            if (x.name == "") ~= (y.name == "") then return y.name == "" end
            return x.name < y.name
        end)
        a.books = {}
        for _, g in ipairs(a.groups) do
            table.sort(g.books, byIndex)
            for _, b in ipairs(g.books) do a.books[#a.books + 1] = b end
        end
    end
    return list, by_name
end

-- Tags shared by 2+ books of one series but not by all of it name a sub-series.
function Groups.markSubgroups(books)
    local by = {}
    for _, b in ipairs(books) do
        if b.series and b.tags then
            local s = by[b.series] or { n = 0, tags = {} }
            by[b.series] = s
            s.n = s.n + 1
            for tag in b.tags:gmatch("[^\n,;]+") do
                tag = tag:gsub("^%s+", ""):gsub("%s+$", "")
                s.tags[tag] = (s.tags[tag] or 0) + 1
            end
        end
    end
    for _, b in ipairs(books) do
        local s = b.series and by[b.series]
        if s and s.n >= 6 then
            b.subgroup_tags = {}
            for tag, n in pairs(s.tags) do
                if n >= 2 and n <= s.n / 2 then b.subgroup_tags[tag] = true end
            end
        end
    end
end

-- The next unread book of a series after what was read or is being read
function Groups.nextIn(s)
    local started, nxt
    for _, b in ipairs(s.books) do
        if b.state == "read" or b.state == "reading" then started = b; nxt = nil
        elseif not nxt then nxt = b end
    end
    return nxt, started
end

return Groups
