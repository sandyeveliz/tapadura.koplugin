-- Is this search hit the book? Pure Lua: covered by spec/run.lua
local text = require("tapadura/text")
local M = { SURE = 0.86, MAYBE = 0.55 }

local JUNK = { "dramatized", "graphic novel", "boxed set", "box set", "collection set", "summary of", "study guide", "sparknotes", "coloring", "omnibus", "part 1 of", "part 2 of", "books set" }

local function number(s) return tonumber((s or ""):match("(%d+)%D*$")) end

-- Without words that only say how the book is sold
function M.plain(t)
    local n = " " .. text.norm(t) .. " "
    for _, w in ipairs({ " light novel ", " novel ", " vol ", " volume ", " volumen ", " a novel " }) do n = n:gsub(w, " ") end
    return (n:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""))
end

function M.anonymous(authors)
    local a = text.norm(authors)
    return a == "" or a:match("^vari") ~= nil or a:match("^aa vv") ~= nil or a == "unknown" or a == "anonimo" or a == "anonymous"
end

--[[ score(book, doc) -> 0..1
    book: title, original, authors, index    doc: title, alternative_titles, author_names, compilation ]]
function M.score(book, doc)
    local author = text.surname(text.firstAuthor(book.authors))
    local unknown = author == "" or M.anonymous(book.authors)
    local author_ok = false
    for _, a in ipairs(doc.author_names or {}) do
        if not unknown and (" " .. text.norm(a) .. " "):find(" " .. author .. " ", 1, true) then author_ok = true end
    end
    -- each wanted title keeps the volume number of the whole title, also in its short form
    local wanted = {}
    local function want(t, num, short) t = M.plain(t); if t ~= "" then wanted[#wanted + 1] = { t = t, num = num, short = short } end end
    for _, t in ipairs({ book.original or false, book.title or false }) do
        if t then
            local num = number(text.norm(t))
            want(t, num)
            local short = t:match("^(.-)%s*[:%(]")
            if short and #short > 5 then want(short, num, true) end
        end
    end
    -- cut: how much a match counts when the hit's title had to be shortened ("Dune: Messiah" is not "Dune")
    local function compare(t, weight, cut)
        local best = 0
        local n, num = M.plain(t), number(text.norm(t))
        local ns = M.plain((t or ""):match("^(.-)%s*[:%(,]") or "")
        for _, w in ipairs(wanted) do
            local s = text.similar(w.t, n)
            if #ns > 3 then s = math.max(s, text.similar(w.t, ns) * (w.short and 0.8 or cut)) end
            if w.num and num and w.num ~= num then s = s * 0.4 -- another volume
            elseif (w.num == nil) ~= (num == nil) then s = s * 0.8 end
            if s * weight > best then best = s * weight end
        end
        return best
    end
    local best = compare(doc.title, 1, 0.95)
    local by_title = best
    for _, t in ipairs(doc.alternative_titles or {}) do best = math.max(best, compare(t, 0.96, 0.7)) end
    -- Other titles are typed by readers and some belong to another book of the series. When we
    -- know the original title and the hit is called something else, it is not a sure match.
    if book.original and book.original ~= book.title and by_title < 0.5 then best = best * 0.85 end
    if unknown then -- "Various": sure only for the exact title of a book by several authors
        best = best * ((by_title >= 0.99 and #(doc.author_names or {}) >= 2) and 0.95 or 0.7)
    elseif not author_ok then best = best * 0.6 end
    local nt = text.norm(doc.title)
    local mine = text.norm((book.title or "") .. " " .. (book.original or ""))
    for _, j in ipairs(JUNK) do
        if nt:find(j, 1, true) and not mine:find(j, 1, true) then best = best * 0.7 end
    end
    if doc.compilation == true and by_title < 0.99 and not mine:find("omnibus") and not mine:find("trilog") then best = best * 0.93 end
    return best
end

-- pick(book, docs) -> best doc, score, ranked list
function M.pick(book, docs)
    local r = {}
    for i, d in ipairs(docs) do r[#r + 1] = { doc = d, score = M.score(book, d), pop = tonumber(d.users_count) or 0, i = i } end
    table.sort(r, function(a, b)
        if math.abs(a.score - b.score) > 0.015 then return a.score > b.score end
        if a.pop ~= b.pop then return a.pop > b.pop end
        return a.i < b.i
    end)
    if r[1] then return r[1].doc, r[1].score, r end
    return nil, 0, r
end

function M.searchText(book, title_only)
    local author = text.firstAuthor(book.authors)
    if title_only or M.anonymous(book.authors) then author = "" end
    author = author:gsub("(%u)%. (%u)%.", "%1.%2."):gsub("(%u)%. (%u)%.", "%1.%2.") -- "J. R. R." is searched as "J.R.R."
    local t = (book.original or book.title or ""):gsub("%b()", ""):gsub("%s+$", "")
    return (t .. " " .. author):gsub("%s+$", "")
end

return M
