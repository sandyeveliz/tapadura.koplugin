--[[ What the reader chose to read next, in their order, and the reading orders they follow.
    An entry remembers a book whether there is a file or not: { file, id, title, author, again }. ]]
local Data = require("tapadura/data")
local Library = require("tapadura/library")
local Store = require("tapadura/store")
local text = require("tapadura/text")

local Path = {}

function Path.entry(x)
    if x.file then return { file = x.file, id = x.link and tonumber(x.link.id) or nil, title = x.title, author = text.firstAuthor(x.authors) } end
    return { id = x.id, title = x.title, author = x.author }
end

-- The book of an entry as it is now: the file, else what Hardcover says, else what was noted
function Path.book(e)
    local b = e.file and Library.by_file and Library.by_file[e.file]
    if not b and e.id then b = Data.owned()[e.id] or Data.book(e.id) end
    return b or { id = e.id, title = e.title or "", author = e.author or "", lost = true }
end

function Path.isRead(x)
    if x.file then return x.state == "read" end
    return x.status == Data.READ
end

-- Any list of entries -----------------------------------------------------------

function Path.find(list, x)
    local id = x.file and x.link and tonumber(x.link.id) or not x.file and x.id or nil
    for i, e in ipairs(list) do
        if (x.file and e.file == x.file) or (id and e.id == id) or (x.lost and e.title == x.title) then return i end
    end
end
function Path.move(list, i, by)
    local j = i + by
    if list[i] and list[j] then list[i], list[j] = list[j], list[i]; return true end
end

-- The path ------------------------------------------------------------------------

function Path.list() return Store.opt("path", {}) end
function Path.save(list) Store.setOpt("path", list) end
function Path.position(x) return Path.find(Path.list(), x) end
function Path.add(x)
    local l = Path.list()
    if Path.find(l, x) then return end
    local e = Path.entry(x)
    e.again = Path.isRead(x) or nil -- chosen to be read again: it does not leave by itself
    l[#l + 1] = e
    Path.save(l)
end
function Path.remove(x)
    local l = Path.list()
    local i = Path.find(l, x)
    if i then table.remove(l, i); Path.save(l) end
end
function Path.toggle(x) if Path.position(x) then Path.remove(x) else Path.add(x) end end

-- Read books leave the path. Returns them.
function Path.prune()
    local l, out = Path.list(), {}
    for i = #l, 1, -1 do
        local x = Path.book(l[i])
        if not l[i].again and Path.isRead(x) then table.insert(out, 1, x); table.remove(l, i) end
    end
    if #out > 0 then Path.save(l) end
    return out
end

-- Reading orders: { name, kind = "universe" | "series" | "mine", sort = "series" | "published" | "chrono" | "mine", mine = { entries } }

function Path.orders() return Store.opt("orders", {}) end
function Path.saveOrders() Store.setOpt("orders", Path.orders()) end
function Path.order(kind, name)
    for i, o in ipairs(Path.orders()) do if o.kind == kind and o.name == name then return o, i end end
end
function Path.follow(kind, name)
    local o = Path.order(kind, name)
    if o then return o end
    o = { kind = kind, name = name, sort = kind == "mine" and "mine" or kind == "series" and "series" or "published", mine = kind == "mine" and {} or nil }
    local l = Path.orders()
    l[#l + 1] = o
    Path.saveOrders()
    return o
end
function Path.unfollow(o)
    local l = Path.orders()
    for i, x in ipairs(l) do if x == o then table.remove(l, i); break end end
    Path.saveOrders()
end

-- When a book came out: "2010-08-31", "2010" or nil
function Path.published(x)
    local h = x.file and (x.link and Data.book(x.link.id)) or not x.file and x or nil
    return h and (h.date or h.year and tostring(h.year)) or nil
end
function Path.byPublished(books)
    local when = {}
    for _, x in ipairs(books) do when[x] = Path.published(x) or "9999" end
    table.sort(books, function(a, b)
        if when[a] ~= when[b] then return when[a] < when[b] end
        return a.title < b.title
    end)
    return books
end

return Path
