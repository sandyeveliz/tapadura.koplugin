--[[ What Hardcover says, kept on disk so the screens always have something to show.
    cache.books[id] = { id, title, author, img, year, date, pages, status, rating, series = {{id,name,pos,count}}, similar = {ids} } ]]
local UIManager = require("ui/uimanager")
local logger = require("logger")
local HC = require("tapadura/hc")
local Library = require("tapadura/library")
local Match = require("tapadura/match")
local Store = require("tapadura/store")
local text = require("tapadura/text")

local Data = { ASKED = 2, STALE = 6 * 3600, WANT = 1, READING = 2, READ = 3, PAUSED = 4, DNF = 5, IGNORED = 6 }

local null = require("rapidjson").null
local function v(x) if x ~= null then return x end end

local function lang() return require("tapadura/i18n").spanish() and "es" or (G_reader_settings:readSetting("language") or "en"):sub(1, 2) end

local function bookFields()
    local own = ""
    if lang() ~= "en" and lang():match("^%l%l$") then
        own = ' local: editions(where: {language: {code2: {_eq: "' .. lang() .. '"}}}, order_by: {users_count: desc}, limit: 1) { title }'
    end
    return "id title release_year release_date pages cached_image contributions(limit: 6) { contribution author { name } }" .. own
end
local SERIES = " book_series { position featured series { id name primary_books_count } }"

local function books() local b = Store.cache("books"); if not b then b = {}; Store.setCache("books", b, true) end; return b end
function Data.book(id) return books()[tostring(id)] end

local function keep(j)
    if type(j) ~= "table" or not v(j.id) then return end
    local all, key = books(), tostring(j.id)
    local b = all[key] or { id = j.id }
    all[key] = b
    local own = v(j["local"])
    b.original = v(j.title) or b.original
    b.title = own and own[1] and v(own[1].title) or v(j.title) or b.title
    b.year, b.pages = v(j.release_year) or b.year, v(j.pages) or b.pages
    b.date = v(j.release_date) or b.date
    local img = v(j.cached_image)
    b.img = img and v(img.url) or b.img
    local c = v(j.contributions)
    local people = {}
    for _, p in ipairs(c or {}) do if v(p.author) then people[#people + 1] = { role = v(p.contribution), name = p.author.name } end end
    b.author = text.writer(people) or b.author or ""
    if v(j.book_series) then
        b.series = {}
        for _, s in ipairs(j.book_series) do
            local se = v(s.series)
            if se then b.series[#b.series + 1] = { id = se.id, name = se.name, pos = v(s.position), count = v(se.primary_books_count) or 0, featured = v(s.featured) and true or false } end
        end
    end
    if v(j.cached_similar_book_ids) then
        b.similar = {}
        for i = 1, math.min(#j.cached_similar_book_ids, 30) do b.similar[i] = j.cached_similar_book_ids[i] end
    end
    return b
end
Data.keep = keep

-- true: out; false: announced for later; nil: no date
function Data.isOut(h) return text.isOut(h.date, h.year, os.date("%Y-%m-%d")) end

function Data.links() return Store.opt("links", {}) end

-- hardcover id -> local book
local owned, owned_of
function Data.owned()
    if owned and owned_of == Library.groups then return owned end -- the groups are made again after any change
    local r = {}
    for _, b in ipairs(Library.get()) do
        if b.link then r[tonumber(b.link.id)] = b end
    end
    owned, owned_of = r, Library.groups
    return r
end

function Data.link(file, id, edition, pages, how)
    local links = Data.links()
    links[file] = id and { id = id, edition = edition, pages = pages, how = how } or nil
    Store.setOpt("links", links)
    if Library.by_file[file] then Library.by_file[file].link = links[file] end
    owned = nil
end

-- Links made with hardcoverapp.koplugin are taken as they are
function Data.importLinks()
    local DataStorage = require("datastorage")
    local path = DataStorage:getSettingsDir() .. "/hardcoversync_settings.lua"
    if not require("libs/libkoreader-lfs").attributes(path) then return 0 end
    local ok, s = pcall(function() return require("luasettings"):open(path):readSetting("books") end)
    local links, n = Data.links(), 0
    for file, l in pairs(ok and type(s) == "table" and s or {}) do
        if type(l) == "table" and l.book_id and not links[file] then
            links[file] = { id = l.book_id, edition = l.edition_id, pages = l.pages, how = "import" }
            n = n + 1
        end
    end
    if n > 0 then
        Store.setOpt("links", links)
        for _, b in ipairs(Library.books or {}) do b.link = links[b.file] end
    end
    return n
end

-- Universe and trilogy names Hardcover gives to a linked book
local function clean(name)
    return (name:gsub("%s*[%(%-:]*%s*[Pp]ublication [Oo]rder.*$", ""):gsub("%s*[%(%-:]*%s*[Cc]hronological.*$", ""):gsub("%s+[Uu]niverse$", ""):gsub("[%s%(%-:]+$", ""))
end
function Data.annotate()
    for _, b in ipairs(Library.get()) do
        b.hc_series, b.hc_universe = nil, nil
        local h = b.link and Data.book(b.link.id)
        if h and h.series and #h.series > 0 then
            local small, big
            for _, s in ipairs(h.series) do
                local n = s.name:lower()
                local real = not (n:find("order") or n:find("chronolog") or n:find("omnibus") or n:find("collection"))
                if real and s.count >= 2 and (not small or s.count < small.count) then small = s end
                if not big or s.count > big.count then big = s end
            end
            if small and big and small ~= big and big.count >= 3 * small.count and big.count >= 12 then
                b.hc_universe = clean(big.name)
                b.hc_series = small.name:gsub("^" .. b.hc_universe:gsub("%p", "%%%1") .. "%s*:%s*", "")
            end
            if not b.series and small then b.series, b.index, b.series_from_hc = small.name, small.pos, true end
        end
    end
    Library.regroup()
end

-- Refresh --------------------------------------------------------------------

local function me(done)
    local id = Store.cache("me")
    if id then return done(id) end
    HC.query("{ me { id username account_privacy_setting_id } }", nil, function(d, err)
        local m = d and v(d.me) and d.me[1]
        if not m then return done(nil, err or "error") end
        Store.setCache("me", m.id, true)
        Store.setCache("username", v(m.username), true)
        Store.setCache("privacy", v(m.account_privacy_setting_id) or 1, true)
        done(m.id)
    end)
end
Data.me = me

local function shelf(id, done)
    HC.query("query($u: Int!) { user_books(where: {user_id: {_eq: $u}}, order_by: {date_added: desc}, limit: 500) { id book_id status_id rating edition_id book { " .. bookFields() .. " } } }", { u = id }, function(d, err)
        if not d then return done(err) end
        for _, b in pairs(books()) do b.status, b.rating, b.user_book = nil, nil, nil end
        local want = {}
        for _, u in ipairs(d.user_books) do
            local b = keep(u.book)
            if b then
                b.status, b.rating, b.user_book = v(u.status_id), v(u.rating), u.id
                if b.status == Data.WANT then want[#want + 1] = b.id end
            end
        end
        Store.setCache("want", want, true)
        done()
    end)
end

local function details(ids, done)
    if #ids == 0 then return done() end
    HC.query("query($i: [Int!]) { books(where: {id: {_in: $i}}) { " .. bookFields() .. " cached_similar_book_ids" .. SERIES .. " } }", { i = ids }, function(d, err)
        if not d then return done(err) end
        for _, j in ipairs(d.books) do
            local b = keep(j)
            if b then b.detailed = os.time() end
        end
        done()
    end)
end
Data.details = details

-- What a book is about. Only asked for when someone looks at it: it is long, and most are never opened.
function Data.describe(id, done)
    HC.query("query($i: Int!) { books(where: {id: {_eq: $i}}) { description } }", { i = id }, function(d, err)
        local b = Data.book(id)
        if not d or not b then return done(err) end
        local t = d.books[1] and v(d.books[1].description) or ""
        if #t > 700 then t = t:sub(1, 700):gsub("[\192-\255][\128-\191]*$", "") .. "…" end
        b.about = t
        Store.flushCache()
        done()
    end)
end

local function seriesBooks(ids, done)
    if #ids == 0 then return done() end
    HC.query("query($i: [Int!]) { series(where: {id: {_in: $i}}) { id name primary_books_count author { name } book_series(where: {position: {_is_null: false}, compilation: {_eq: false}, book: {canonical_id: {_is_null: true}, compilation: {_eq: false}}}, order_by: [{position: asc}, {book: {users_count: desc}}], limit: 80) { position book { users_count " .. bookFields() .. " } } } }", { i = ids }, function(d, err)
        if not d then return done(err) end
        local all = Store.cache("series", {})
        for _, s in ipairs(d.series) do
            local list, seen = {}, {}
            for _, x in ipairs(s.book_series) do
                local pos, b = v(x.position), v(x.book)
                -- one book for each whole position: the most read one comes first
                if b and pos and pos >= 1 and pos == math.floor(pos) and not seen[pos] then
                    seen[pos] = true
                    keep(b)
                    list[#list + 1] = { id = b.id, pos = pos }
                end
            end
            all[tostring(s.id)] = { id = s.id, name = s.name, author = v(s.author) and s.author.name, books = list, at = os.time() }
        end
        Store.setCache("series", all, true)
        done()
    end)
end
Data.seriesBooks = seriesBooks

local function chunks(list, n)
    local r = {}
    for i, x in ipairs(list) do
        if (i - 1) % n == 0 then r[#r + 1] = {} end
        table.insert(r[#r], x)
    end
    return r
end

local function each(list, step, done)
    local i = 0
    local function nxt(err)
        if err then return done(err) end
        i = i + 1
        if not list[i] then return done() end
        step(list[i], nxt)
    end
    nxt()
end

--[[ refresh(force, done(err)): shelf, linked books, their series, similar books.
    About 5 to 10 small requests, each saved as it comes. ]]
function Data.refresh(force, done)
    done = done or function() end
    if Data.refreshing then return end
    if not HC.available() then return done(HC.status) end
    local old = Store.cache("asked") ~= Data.ASKED
    if not force and not old and os.time() - Store.cache("at", 0) < Data.STALE then return done(nil, false) end
    if old then -- saved by a version that asked for less: once more
        for _, b in pairs(books()) do b.detailed = nil end
        for _, s in pairs(Store.cache("series", {})) do s.at = 0 end
        Store.setCache("asked", Data.ASKED, true) -- now: if the connection drops, what already came is not asked for again
    end
    Data.refreshing = true
    local function stop(err)
        Data.refreshing = false
        if not err then Store.setCache("at", os.time(), true) end
        Store.flushCache()
        pcall(Data.annotate)
        done(err, true)
    end
    me(function(id, err)
        if not id then return stop(err) end
        shelf(id, function(e)
            if e then return stop(e) end
            local need, now = {}, os.time()
            for _, b in ipairs(Library.get()) do
                local h = b.link and Data.book(b.link.id)
                if b.link and (not h or not h.detailed or now - h.detailed > 14 * 86400) then need[#need + 1] = b.link.id end
            end
            each(chunks(need, 40), details, function(e2)
                if e2 then return stop(e2) end
                local sids, seen, have = {}, {}, Store.cache("series", {})
                for _, b in ipairs(Library.get()) do
                    local h = b.link and Data.book(b.link.id)
                    for _, s in ipairs(h and h.series or {}) do
                        local old = have[tostring(s.id)]
                        if not seen[s.id] and s.count >= 2 and s.count <= 60 and (not old or now - old.at > 14 * 86400) then
                            seen[s.id] = true
                            sids[#sids + 1] = s.id
                        end
                    end
                end
                each(chunks(sids, 8), seriesBooks, function(e3)
                    if e3 then return stop(e3) end
                    local sim, had = {}, {}
                    for _, seed in ipairs(Data.seeds()) do
                        for i = 1, math.min(16, #(seed.h.similar or {})) do
                            local sid = seed.h.similar[i]
                            if not Data.book(sid) and not had[sid] then had[sid] = true; sim[#sim + 1] = sid end
                        end
                    end
                    each(chunks(sim, 50), function(ids, nxt)
                        HC.query("query($i: [Int!]) { books(where: {id: {_in: $i}}) { " .. bookFields() .. SERIES .. " } }", { i = ids }, function(d, e4)
                            for _, j in ipairs(d and d.books or {}) do keep(j) end
                            nxt(e4)
                        end)
                    end, stop)
                end)
            end)
        end)
    end)
end

-- Lists for the screens --------------------------------------------------------

-- Books to base "similar to" on: being read, then read, then the rest
function Data.seeds()
    local r = {}
    for _, b in ipairs(Library.recentFirst()) do
        local h = b.link and Data.book(b.link.id)
        if h and h.similar and #h.similar > 0 then
            local rank = b.state == "read" and 1 or b.state == "reading" and 2 or 3
            r[#r + 1] = { book = b, h = h, rank = rank }
        end
    end
    table.sort(r, function(a, b)
        if a.rank ~= b.rank then return a.rank < b.rank end
        return a.book.last > b.book.last
    end)
    local out, series = {}, {}
    for _, s in ipairs(r) do -- one a series, or they all suggest the same
        local k = s.book.series or s.book.file
        if not series[k] and #out < 4 then series[k] = true; out[#out + 1] = s end
    end
    return out
end

local function usable(h) return h and h.status ~= Data.IGNORED and h.status ~= Data.READ and h.status ~= Data.DNF and not Store.opt("hidden", {})[tostring(h.id)] end

function Data.similarTo(h, max, skip_series)
    local r = {}
    local same = {}
    for _, s in ipairs(h.series or {}) do same[s.id] = true end
    for _, id in ipairs(h.similar or {}) do
        local b = Data.book(id)
        local mine = false
        for _, s in ipairs(b and b.series or {}) do if same[s.id] then mine = true end end
        if usable(b) and not (skip_series and mine) then r[#r + 1] = b end
        if #r >= max then break end
    end
    return r
end

function Data.want()
    local r = {}
    for _, id in ipairs(Store.cache("want", {})) do
        local b = Data.book(id)
        if b and b.status == Data.WANT then r[#r + 1] = b end
    end
    return r
end

-- Series with owned books and gaps: { series, missing = {h}, next = h, pos }
function Data.incomplete()
    local owned, r, taken = Data.owned(), {}, {}
    for _, s in pairs(Store.cache("series", {})) do
        local have, missing, last = 0, {}, 0
        for _, x in ipairs(s.books) do
            local h = Data.book(x.id)
            if owned[x.id] or (h and h.status == Data.READ) then
                have = have + 1
                if owned[x.id] then last = math.max(last, owned[x.id].last or 0) end
            elseif h and Data.isOut(h) then missing[#missing + 1] = { h = h, pos = x.pos } end
        end
        if have > 0 and #missing > 0 and #s.books <= 60 then
            r[#r + 1] = { series = s, have = have, missing = missing, last = last }
        end
    end
    table.sort(r, function(a, b)
        if a.last ~= b.last then return a.last > b.last end
        local ra, rb = a.have / #a.series.books, b.have / #b.series.books
        if ra ~= rb then return ra > rb end
        return a.series.name < b.series.name
    end)
    local out = {} -- the same book may close two overlapping series
    for _, x in ipairs(r) do
        local first
        for _, m in ipairs(x.missing) do if usable(m.h) then first = m; break end end
        if first and not taken[first.h.id] then
            taken[first.h.id] = true
            x.next = first
            out[#out + 1] = x
        end
    end
    return out
end

-- The Hardcover series that fits a local one: the one most of its books share
function Data.seriesFor(group)
    local votes, best = {}, nil
    for _, b in ipairs(group.books) do
        local h = b.link and Data.book(b.link.id)
        for _, s in ipairs(h and h.series or {}) do
            local v2 = votes[s.id] or { id = s.id, n = 0, count = s.count }
            votes[s.id] = v2
            v2.n = v2.n + 1
        end
    end
    for _, x in pairs(votes) do
        if x.count >= 2 and x.count <= 60 and (not best or x.n > best.n or (x.n == best.n and x.count < best.count)) then best = x end
    end
    return best and Store.cache("series", {})[tostring(best.id)]
end

-- Search ------------------------------------------------------------------------

function Data.search(q, done)
    HC.query('query($q: String!) { search(query: $q, query_type: "Book", per_page: 20, page: 1) { results } }', { q = q }, function(d, err)
        local res = d and v(d.search) and v(d.search.results)
        if not res then return done(nil, err or "error") end
        local r = {}
        for _, hit in ipairs(v(res.hits) or {}) do r[#r + 1] = hit.document end
        done(r)
    end, true)
end

-- A search hit as a cached book
function Data.fromDoc(doc)
    local id = tonumber(doc.id)
    local all = books()
    local b = all[tostring(id)] or { id = id }
    b.title = b.title or v(doc.title)
    b.author = b.author or (v(doc.author_names) or {})[1] or ""
    b.year = b.year or v(doc.release_year)
    local img = v(doc.image)
    b.img = b.img or (img and v(img.url))
    all[tostring(id)] = b
    return b
end

-- Bulk link ----------------------------------------------------------------------

Data.job = nil -- { total, done, linked, unsure, stop }

--[[ linkAll(on_step(job), on_end(job, err)): one search a book, in the background. Sure matches
    are linked; the others are kept for review with their candidates. Can be stopped and resumed. ]]
function Data.linkAll(on_step, on_end)
    if Data.job then return end
    local todo, review = {}, Store.opt("review", {})
    for _, b in ipairs(Library.recentFirst()) do
        if not b.link and not review[b.file] then todo[#todo + 1] = b end
    end
    local job = { total = #todo, done = 0, linked = 0, unsure = 0, started = os.time() }
    Data.job = job
    local links = Data.links()
    local function finish(err)
        Data.job = nil
        Store.setOpt("links", links, true)
        Store.setOpt("review", review)
        Store.flushCache()
        pcall(on_end, job, err)
    end
    local function step()
        if job.stop then return finish("stopped") end
        local b = todo[job.done + 1]
        if not b then return finish() end
        local judge
        judge = function(docs, second)
            local doc, score, ranked = Match.pick(b, docs)
            -- some famous books only show up when the author is left out
            if score < Match.SURE and not second and not Match.anonymous(b.authors) then
                return Data.search(Match.searchText(b, true), function(more, err)
                    if not more then return finish(err) end
                    local seen = {}
                    for _, d in ipairs(docs) do seen[d.id] = true end
                    for _, d in ipairs(more) do if not seen[d.id] then docs[#docs + 1] = d end end
                    judge(docs, true)
                end)
            end
            if doc and score >= Match.SURE then
                Data.fromDoc(doc)
                links[b.file] = { id = tonumber(doc.id), how = "auto", score = math.floor(score * 100) }
                b.link = links[b.file]
                job.linked = job.linked + 1
            else
                local c = {}
                for i = 1, math.min(5, #ranked) do
                    if ranked[i].score > 0.25 then c[#c + 1] = Data.fromDoc(ranked[i].doc).id end
                end
                review[b.file] = c
                job.unsure = job.unsure + 1
            end
            job.done = job.done + 1
            if job.done % 10 == 0 then
                Store.setOpt("links", links, true)
                Store.setOpt("review", review)
            end
            pcall(on_step, job)
            UIManager:scheduleIn(0.2, step) -- the client keeps to the limits Hardcover reports
        end
        Data.search(Match.searchText(b), function(docs, err)
            if not docs then return finish(err) end
            judge(docs)
        end)
    end
    step()
end

function Data.toReview()
    local review, r = Store.opt("review", {}), {}
    for _, b in ipairs(Library.recentFirst()) do
        if not b.link and review[b.file] then r[#r + 1] = b end
    end
    return r
end

return Data
