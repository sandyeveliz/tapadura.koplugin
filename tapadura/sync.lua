--[[ Progress and changes on their way to Hardcover.
    Everything is written to the queue on disk first and sent when there is a connection, so
    nothing is lost without Wi-Fi, on sleep, or when a book is closed. Only the newest progress
    of each book is kept. ]]
local UIManager = require("ui/uimanager")
local logger = require("logger")
local HC = require("tapadura/hc")
local Store = require("tapadura/store")
local null = require("rapidjson").null
local function v(x) if x ~= null then return x end end

local Sync = { sending = false, on_change = nil }

local function items() return Store.queue("items", {}) end
function Sync.pending() local n = 0; for _ in pairs(items()) do n = n + 1 end; return n end

local function put(key, item)
    local q = items()
    item.at = os.time()
    item.rev = (q[key] and q[key].rev or 0) + 1
    q[key] = item
    Store.setQueue("items", q)
end

-- progress(link, pct, finished): called when a book is closed, finished, or the reader sleeps
function Sync.progress(link, pct, finished)
    if not Store.opt("send_progress", true) or not link or not link.id then return end
    if not finished and (pct or 0) < 0.005 then return end -- opened by mistake
    local sent = Store.queue("sent", {})[tostring(link.id)]
    if not finished and sent and math.abs(sent - pct) < 0.002 then return end
    put("p" .. link.id, { kind = "progress", id = link.id, edition = link.edition, pages = link.pages, pct = pct, finished = finished or nil, day = os.date("%Y-%m-%d") })
end

function Sync.status(id, status) put("s" .. id, { kind = "status", id = id, status = status }) end
function Sync.rating(id, rating) put("r" .. id, { kind = "rating", id = id, rating = rating }) end

-- The requests ------------------------------------------------------------------

local UB = "id status_id edition_id edition { id pages } book { pages } user_book_reads(order_by: {id: desc}, limit: 1) { id started_at finished_at edition_id progress_pages }"

local function userBook(id, done)
    require("tapadura/data").me(function(me, err)
        if not me then return done(nil, err) end
        HC.query("query($b: Int!, $u: Int!) { user_books(where: {book_id: {_eq: $b}, user_id: {_eq: $u}}, limit: 1) { " .. UB .. " } }", { b = id, u = me }, function(d, e)
            if not d then return done(nil, e) end
            done(d.user_books[1] or false)
        end)
    end)
end

local function setStatus(id, status, edition, done)
    HC.query("mutation($o: UserBookCreateInput!) { insert_user_book(object: $o) { error user_book { " .. UB .. " } } }",
        { o = { book_id = id, status_id = status, edition_id = edition, privacy_setting_id = Store.cache("privacy", 1) } }, function(d, e)
            local r = d and v(d.insert_user_book)
            if not r then return done(nil, e or "refused") end
            if v(r.error) then return done(nil, "refused") end
            local b = require("tapadura/data").book(id)
            if b then b.status = status end
            done(v(r.user_book) or false)
        end)
end

local function sendProgress(it, done)
    userBook(it.id, function(ub, err)
        if ub == nil then return done(err) end
        -- Already read there, and this is not a new end: leave the user's history alone
        if ub and ub.status_id == 3 and not it.finished then return done() end
        if ub and ub.status_id == 3 and it.finished then
            local last = ub.user_book_reads[1]
            if last and v(last.finished_at) then return done() end
        end
        local function withBook(u)
            local edition = v(u.edition)
            local pages = it.pages or edition and v(edition.pages) or v(u.book) and v(u.book.pages)
            local edition_id = it.edition or v(u.edition_id)
            local read = u.user_book_reads and u.user_book_reads[1]
            if read and v(read.finished_at) then read = nil end
            local o = { edition_id = edition_id, started_at = read and v(read.started_at) or it.day }
            if pages then o.progress_pages = it.finished and pages or math.floor(pages * it.pct + 0.5) end
            if it.finished then o.finished_at = it.day end
            local function ended(d, e)
                if not d then return done(e) end
                local r = v(d.update_user_book_read) or v(d.insert_user_book_read)
                if r and v(r.error) then logger.warn("Tapadura: progress refused:", r.error); return done("refused") end
                if it.finished then
                    return setStatus(it.id, 3, edition_id, function(ok, e2) done(ok == nil and e2 or nil) end)
                end
                done()
            end
            if read then
                HC.query("mutation($i: Int!, $o: DatesReadInput!) { update_user_book_read(id: $i, object: $o) { error } }", { i = read.id, o = o }, ended)
            else
                HC.query("mutation($i: Int!, $o: DatesReadInput!) { insert_user_book_read(user_book_id: $i, user_book_read: $o) { error } }", { i = u.id, o = o }, ended)
            end
        end
        if ub and ub.status_id == 2 then return withBook(ub) end
        setStatus(it.id, 2, it.edition or (ub and v(ub.edition_id)) or nil, function(u, e)
            if not u then return done(e or "refused") end
            withBook(u)
        end)
    end)
end

local function sendRating(it, done)
    userBook(it.id, function(ub, err)
        if ub == nil then return done(err) end
        local function rate(u)
            HC.query("mutation($i: Int!, $o: UserBookUpdateInput!) { update_user_book(id: $i, object: $o) { error } }", { i = u.id, o = { rating = it.rating } }, function(d, e) done(not d and e or nil) end)
        end
        if ub then return rate(ub) end
        setStatus(it.id, 3, nil, function(u, e) if u then rate(u) else done(e or "refused") end end)
    end)
end

--[[ flush(done(sent, err)): one item after the other. An item leaves the queue once sent, or when
    Hardcover refuses it three times; without a connection it just waits. ]]
function Sync.flush(done)
    done = done or function() end
    if Sync.sending then return end
    if Sync.pending() == 0 then return done(0) end
    if not HC.available() then return done(0, HC.status) end
    Sync.sending = true
    local sent = 0
    local function stop(err)
        Sync.sending = false
        if Sync.on_change then pcall(Sync.on_change) end
        done(sent, err)
    end
    local function step()
        local key, it
        for k, x in pairs(items()) do if not it or x.at < it.at then key, it = k, x end end
        if not it then
            Store.setQueue("last_sent", os.time())
            return stop()
        end
        local rev = it.rev
        local function ended(err)
            local q = items()
            if err == "refused" then
                it.bad = (it.bad or 0) + 1
                if it.bad >= 3 then q[key] = nil else it.at = os.time() end
                Store.setQueue("items", q)
                return stop(err)
            elseif err then return stop(err) end
            sent = sent + 1
            if q[key] and q[key].rev == rev then q[key] = nil end -- unless it changed meanwhile
            if it.kind == "progress" then
                local s = Store.queue("sent", {})
                s[tostring(it.id)] = it.finished and 1 or it.pct
                Store.setQueue("sent", s, true)
            end
            Store.setQueue("items", q)
            UIManager:scheduleIn(0.5, step)
        end
        if it.kind == "progress" then sendProgress(it, ended)
        elseif it.kind == "rating" then sendRating(it, ended)
        else setStatus(it.id, it.status, nil, function(ok, e) ended(ok == nil and (e or "refused") or nil) end) end
    end
    step()
end

return Sync
