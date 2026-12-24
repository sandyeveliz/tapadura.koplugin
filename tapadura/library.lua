--[[ The local library. No network here, ever.
    Metadata and covers come from CoverBrowser's database when it is there (it extracts them in
    the background); until then a book is shown by its file name. ]]
local BookList = require("ui/widget/booklist")
local DocSettings = require("docsettings")
local DocumentRegistry = require("document/documentregistry")
local ReadHistory = require("readhistory")
local UIManager = require("ui/uimanager")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local time = require("ui/time")
local util = require("util")
local Groups = require("tapadura/groups")
local Store = require("tapadura/store")
local text = require("tapadura/text")

local Library = { books = nil, by_file = {}, missing = {} }

local bim
function Library.bim()
    if bim == nil then
        local ok, m = pcall(require, "bookinfomanager")
        if not ok then -- CoverBrowser disabled: use its module anyway
            local saved = package.path
            package.path = "plugins/coverbrowser.koplugin/?.lua;" .. saved
            ok, m = pcall(require, "bookinfomanager")
            package.path = saved
        end
        bim = ok and type(m) == "table" and m or false
        if not bim then logger.warn("Tapadura: no CoverBrowser, books shown without covers") end
    end
    return bim or nil
end

function Library.home()
    return G_reader_settings:readSetting("home_dir") or require("apps/filemanager/filemanagerutil").getDefaultDir()
end

local function walk(dir, out, depth, rest)
    if depth > 12 or #out > 20000 then return end
    local ok, iter, obj = pcall(lfs.dir, dir)
    if not ok then return end
    for f in iter, obj do
        if f:sub(1, 1) ~= "." then
            local path = dir .. "/" .. f
            local attr = lfs.attributes(path)
            if attr and attr.mode == "directory" then
                if not f:match("%.sdr$") then walk(path, out, depth + 1, rest); if rest then rest() end end
            elseif attr and attr.mode == "file" and DocumentRegistry:hasProvider(path) and not util.getFileNameSuffix(path):lower():match("^[jpg][pni][gf]$") then
                out[#out + 1] = { file = path, name = f, mtime = attr.modification, size = attr.size }
            end
        end
    end
end

local function str(v) if type(v) == "string" and v ~= "" then return v end end

function Library.readState(b)
    local ok, info = pcall(BookList.getBookInfo, b.file)
    info = ok and info or {}
    b.pct = info.been_opened and tonumber(info.percent_finished) or nil
    b.rating = info.rating
    b.pages = tonumber(info.pages) or b.pages
    if info.status == "complete" or (b.pct and b.pct >= 0.995) then b.state = "read"
    elseif info.status == "abandoned" then b.state = "paused"
    elseif info.been_opened and (b.pct or 0) > 0 then b.state = "reading"
    else b.state = "new" end
end

local function describe(b, m)
    local info = m and m:getBookInfo(b.file, false)
    local fname = b.name:gsub("%.[^%.]+$", "")
    if info and info.has_meta then
        b.title, b.authors = str(info.title), str(info.authors)
        b.series, b.index = str(info.series), tonumber(info.series_index)
        b.lang, b.tags = str(info.language), str(info.keywords)
        b.original = text.originalTitle(info.description)
        b.pages = b.pages or tonumber(info.pages)
        b.description = str(info.description)
    end
    if b.series and not b.index then
        local n, i = b.series:match("^(.-)%s+#([%d%.]+)$")
        if n then b.series, b.index = n, tonumber(i) end
    end
    b.title = text.cleanTitle(info and info.has_meta and b.title or fname, b.authors)
    b._norm = nil
    b.has_cover = info and info.has_cover and true or false
    b.known = info ~= nil
end

--[[ The library on screen is the one saved last time: it is there at once. What changed on disk is
    looked for afterwards, a little at a time (see check). ]]
local FIELDS = { "file", "name", "mtime", "size", "title", "authors", "series", "index", "lang", "tags", "original", "pages", "description",
    "has_cover", "known", "pct", "rating", "state", "last", "side" }

local function save()
    local out = { home = Library.home(), v = 2, books = {} }
    for i, b in ipairs(Library.books) do
        local t = {}
        for _, f in ipairs(FIELDS) do t[f] = b[f] end
        if b.series_from_hc then t.series, t.index = nil, nil end
        out.books[i] = t
    end
    pcall(function() local p = Store.bin("library"); p:save(out) end)
end
function Library.saveSoon()
    UIManager:unschedule(save)
    UIManager:scheduleIn(5, save)
end

local function sidecarTime(file)
    local ok, path = pcall(DocSettings.findSidecarFile, DocSettings, file)
    return ok and path and lfs.attributes(path, "modification") or nil
end

local function index()
    local links = Store.opt("links", {})
    Library.by_file, Library.missing = {}, {}
    for _, b in ipairs(Library.books) do
        b.link = links[b.file]
        Library.by_file[b.file] = b
        if not b.known then Library.missing[#Library.missing + 1] = b end
    end
end

local function fill(b, m)
    local ok, err = pcall(describe, b, m)
    if not ok then
        logger.warn("Tapadura: metadata of", b.file, err)
        b.title = b.title or b.name
    end
end

local function load()
    local t = Store.loadBin("library")
    if not t or t.v ~= 2 or t.home ~= Library.home() or #t.books == 0 then return end
    Library.books = t.books
    index()
    return true
end

-- The first time, or when asked: everything at once
function Library.scan()
    local list = {}
    walk(Library.home(), list, 0)
    pcall(function() ReadHistory:reload() end)
    local last = {}
    for _, h in ipairs(ReadHistory.hist or {}) do last[h.file] = h.time end
    local m = Library.bim()
    for _, b in ipairs(list) do
        fill(b, m)
        Library.readState(b)
        b.side = sidecarTime(b.file)
        b.last = last[b.file] or 0
    end
    Library.books = list
    index()
    Library.regroup()
    Library.saveSoon()
    return list
end

--[[ check(alive, done(changed)): compares the disk with what is shown, in slices of a few hundredths
    of a second. alive() false stops it (the screen was left). ]]
function Library.check(alive, done)
    if Library.checking then return end
    Library.checking = true
    local co = coroutine.create(function()
        local started = time.now()
        local function rest()
            if time.to_ms(time.now() - started) > 25 then coroutine.yield(); started = time.now() end
        end
        local list = {}
        walk(Library.home(), list, 0, rest)
        local m, changed, books, seen = Library.bim(), false, {}, 0
        for _, f in ipairs(list) do
            local b = Library.by_file[f.file]
            if not b then
                b = f
                fill(b, m); b.last = 0
                Library.readState(b); b.side = sidecarTime(b.file)
                changed = true
            else
                seen = seen + 1
                if b.size ~= f.size then b.size, b.mtime = f.size, f.mtime; changed = true end
                local side = sidecarTime(b.file)
                if side ~= b.side then
                    b.side = side
                    BookList.resetBookInfoCache(b.file)
                    Library.readState(b)
                    changed = true
                end
                if not b.known then
                    fill(b, m)
                    if b.known then changed = true end
                end
            end
            books[#books + 1] = b
            rest()
        end
        if seen ~= #Library.books then changed = true end -- some are gone
        if changed then Library.books = books; index() end
        return changed
    end)
    local function step()
        if not alive() then Library.checking = false; return end
        local ok, r = coroutine.resume(co)
        if coroutine.status(co) ~= "dead" then return UIManager:scheduleIn(0.04, step) end
        Library.checking = false
        if not ok then logger.warn("Tapadura: checking the library:", r) end
        if ok and r then Library.saveSoon() end
        done(ok and r)
    end
    step()
end

function Library.regroup()
    Groups.markSubgroups(Library.books)
    Library.groups = Groups.build(Library.books, require("tapadura/i18n").spanish())
end

function Library.get()
    if not Library.books and not load() then Library.scan() end
    if not Library.groups then Library.regroup() end
    return Library.books
end

-- After reading: only this book's state may have changed
function Library.refreshBook(file)
    local b = Library.by_file[file]
    if not b then return end
    BookList.resetBookInfoCache(file)
    Library.readState(b)
    b.side = sidecarTime(file)
    b.last = os.time()
    Library.regroup()
    Library.saveSoon()
end

--[[ extract(size, first(), alive(), on_new(books)): titles and covers of the books CoverBrowser does
    not know yet, a few at a time and those on screen first. KOReader stops this work whenever it
    opens one of its own lists, so what was left undone is asked for again. ]]
function Library.extract(cover_w, cover_h, first, alive, on_new)
    local m = Library.bim()
    if not m or Library.extracting or not Library.missing or #Library.missing == 0 then return end
    Library.extracting = true
    local batch
    local function stop() Library.extracting = false end
    local function next_batch()
        if not alive() then return stop() end
        local wanted, rest = {}, {}
        local on_screen = first()
        for _, b in ipairs(Library.missing) do
            if (b.tries or 0) < 3 and not b.known then
                if on_screen[b.file] then wanted[#wanted + 1] = b else rest[#rest + 1] = b end
            end
        end
        batch = {}
        for _, l in ipairs({ wanted, rest }) do
            for _, b in ipairs(l) do if #batch < 8 then batch[#batch + 1] = b end end
        end
        if #batch == 0 then return stop() end
        local files = {}
        for i, b in ipairs(batch) do
            files[i] = { filepath = b.file, cover_specs = { max_cover_w = cover_w, max_cover_h = cover_h } }
        end
        if not m:extractInBackground(files) then return stop() end
        local function wait()
            -- asked to the database: KOReader itself only notices every ten seconds that the work ended
            local running, new, undone = m:isExtractingInBackground(), {}, 0
            for _, b in ipairs(batch) do
                if not b.known then
                    local ok, info = pcall(m.getBookInfo, m, b.file, false)
                    if ok and info then fill(b, m); new[#new + 1] = b else undone = undone + 1 end
                end
            end
            if #new > 0 then
                local left = {}
                for _, b in ipairs(Library.missing) do if not b.known then left[#left + 1] = b end end
                Library.missing = left
                Library.saveSoon()
                pcall(on_new, new, #left)
            end
            if undone > 0 and running then return UIManager:scheduleIn(0.6, wait) end
            for _, b in ipairs(batch) do if not b.known then b.tries = (b.tries or 0) + 1 end end
            UIManager:scheduleIn(0.1, next_batch)
        end
        UIManager:scheduleIn(0.6, wait)
    end
    next_batch()
end

-- Lists the screens ask for --------------------------------------------------

function Library.reading()
    local r = {}
    for _, b in ipairs(Library.get()) do
        if b.state == "reading" then r[#r + 1] = b end
    end
    table.sort(r, function(a, b) return a.last > b.last end)
    return r
end

function Library.recentFirst()
    local r = {}
    local key = {}
    for i, b in ipairs(Library.get()) do r[i] = b; key[b] = b._norm and b._norm[2] or text.norm(b.title) end
    table.sort(r, function(a, b)
        if a.last ~= b.last then return a.last > b.last end
        if key[a] ~= key[b] then return key[a] < key[b] end
        return a.file < b.file
    end)
    return r
end

-- { {book, after=book|nil, of=n} } what comes next in the series, started ones first
function Library.nextInSeries()
    local r = {}
    for _, s in ipairs(Library.get() and Library.groups.series) do
        local nxt, started = Groups.nextIn(s)
        if nxt then r[#r + 1] = { book = nxt, after = started, of = #s.books } end
    end
    table.sort(r, function(a, b)
        if (a.after ~= nil) ~= (b.after ~= nil) then return a.after ~= nil end
        if a.after and a.after.last ~= b.after.last then return a.after.last > b.after.last end
        return a.of > b.of
    end)
    return r
end

return Library
