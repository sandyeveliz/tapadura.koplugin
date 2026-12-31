-- My path: what the reader chose to read next, in their order, and the reading orders they follow.
local UIManager = require("ui/uimanager")
local _ = require("tapadura/i18n")
local Covers = require("tapadura/covers")
local Data = require("tapadura/data")
local Kit = require("tapadura/kit")
local Library = require("tapadura/library")
local Path = require("tapadura/path")
local Store = require("tapadura/store")
local text = require("tapadura/text")
local S = Kit.S

return function(Home)

function Home:pathTabs(on, right)
    local t = Kit.h{ self:button{ text = _("What's next"), on = on == 1, tap = function() self.path_tab = 1; self:update() end },
        self:button{ text = _("Reading orders"), on = on == 2, tap = function() self.path_tab = 2; self.path_edit = nil; self:update() end } }
    self.line[#self.line + 1] = right
    self:newLine()
    if right and t:getSize().w + right:getSize().w > self.cw then return Kit.v{ t, Kit.gap(S(6)), right } end
    return Kit.spread(self.cw, t, right or Kit.space(0))
end

--[[ A numbered list of books. row: { x, n, meta, right, strong, buttons = { { icon, tap } }, tap }
    Returns the widget, the number of pages and the height used. ]]
function Home:numbered(rows, key, avail, big)
    local h = big and S(68) or S(46)
    local cw = big and S(36) or S(27)
    local per = math.max(1, math.floor(avail / h))
    local n = math.max(1, math.ceil(#rows / per))
    local p = self:page(key, n)
    local v = Kit.v{}
    for i = (p - 1) * per + 1, math.min(#rows, p * per) do
        local r = rows[i]
        local side = Kit.h{}
        for _k, b in ipairs(r.buttons or {}) do
            if #side > 0 then side[#side + 1] = Kit.space(S(6)) end
            side[#side + 1] = Kit.button{ icon = b[1], icon_size = S(20), w = S(42), h = S(40), tap = b[2] }
        end
        local w = self.cw - (#side > 0 and side:getSize().w + S(8) or 0)
        local nw = S(28)
        local tw = w - nw - cw - 2 * S(10)
        local rt = Kit.text(r.right or "", 14, { bold = r.strong })
        local lw = tw - rt:getSize().w - S(10)
        local info = Kit.v{ Kit.text(r.x.title, 16, { bold = true, w = lw }) }
        if r.meta and r.meta ~= "" then info[2] = Kit.gap(S(1)); info[3] = Kit.text(r.meta, 13, { gray = true, w = lw }) end
        local cell = Kit.left(w, h - 1, Kit.h{ Kit.center(nw, h - 1, Kit.text(tostring(r.n), big and 20 or 16, { serif = true })), Kit.space(S(10)), Covers.any(r.x, cw), Kit.space(S(10)), Kit.spread(tw, info, rt) })
        local line = Kit.h{ self:touch(cell, r.tap or function() if r.x.lost then self:actions(r.x) else self:open(r.x) end end, function() self:actions(r.x) end) }
        if #side > 0 then
            line[2] = Kit.space(S(8)); line[3] = side
            for _k, b in ipairs(side) do if b.tap then self.line[#self.line + 1] = b end end
        end
        self:newLine()
        v[#v + 1] = line
        v[#v + 1] = Kit.rule(self.cw, 1, Kit.LINE)
    end
    return v, n, math.min(per, #rows) * h
end

-- up, down, out: moving books in a list of entries. Dragging does not work well on electronic ink.
local function editButtons(self, list, i, save)
    local function go(f) return function() f(); save(); self:update() end end
    return { { "up", go(function() Path.move(list, i, -1) end) }, { "down", go(function() Path.move(list, i, 1) end) }, { "close", go(function() table.remove(list, i) end) } }
end

function Home:view_path()
    if self.path_tab == 2 then return self:view_orders() end
    local list = Path.list()
    local edit = self.path_edit and #list > 0
    local right = #list > 1 and Kit.button{ text = edit and _("Done") or _("Sort"), on = edit, tap = function() self.path_edit = not edit; self:update() end } or nil
    local head = self:pathTabs(1, right)
    local hh = head:getSize().h + S(10)
    local add = function() self:askAdd(_("Add to my path"), Path.position, Path.toggle) end
    if #list == 0 then
        local favs = self:favorites()
        return { title = _("My path"), body = Kit.v{ head, self:message(_("What do you want to read next?"), _("Put books here in the order you want to read them, from any series, whether you have them or not. They will be waiting on the home screen."),
            { { _("Add a book"), add }, { _("Take them from a reading order"), function() self.path_tab = 2; self:update() end },
              #favs > 0 and { _("Start with my %1 favorites", #favs), function() for _i, x in ipairs(favs) do if not Path.isRead(x) then Path.add(x) end end; self:update() end } or nil }) } }
    end
    local rows = {}
    for i, e in ipairs(list) do
        local x = Path.book(e)
        local st, strong = self:stateOf(x)
        rows[i] = { x = x, n = i, meta = self:metaOf(x), right = not edit and (x.file and x.state == "new" and _("You have it") or st) or nil, strong = strong,
            buttons = edit and editButtons(self, list, i, function() Path.save(list) end) or nil }
    end
    local foot_h = S(60)
    local body, n = self:numbered(rows, "path", self.body_h - hh - foot_h, true)
    local foot = Kit.h{ self:button{ text = _("Add a book"), h = S(46), tap = add }, Kit.space(S(10)),
        self:button{ text = _("Add from an order"), h = S(46), tap = function() self.path_tab, self.path_edit = 2, nil; self:update() end } }
    self:newLine()
    return { title = _("My path"), body = Kit.v{ head, Kit.gap(S(10)), body, Kit.gap(S(12)), foot }, pages = n, key = "path" }
end

-- Search for a book to put in a list. has(x), toggle(x): whether it is in, and in or out
function Home:askAdd(title, has, toggle)
    self:input{ title = title, hint = _("Book, author or series"), ok = _("Search"), done = function(t)
        if t:match("%S") then self:search(t, false, { title = title, has = has, toggle = toggle }) end
    end }
end

-- Reading orders ------------------------------------------------------------------

local function groupOf(o)
    local G = Library.get() and Library.groups
    return o.kind == "universe" and G.by_universe[o.name] or o.kind == "series" and G.by_series[o.name] or nil
end

-- The Hardcover series that has this universe or series by story time, if there is one
local function chronological(g)
    local votes, best = {}, nil
    for _i, b in ipairs(g and g.books or {}) do
        local h = b.link and Data.book(b.link.id)
        for _j, s in ipairs(h and h.series or {}) do
            if s.name:lower():find("chronolog", 1, true) and s.count >= 2 and s.count <= 60 then
                votes[s.id] = (votes[s.id] or 0) + 1
                if not best or votes[s.id] > votes[best] then best = s.id end
            end
        end
    end
    return best
end

function Home:orderSorts(o)
    if o.kind == "mine" then return { { "mine", _("My order") } } end
    local r = {}
    if o.kind == "series" then r[1] = { "series", _("The series") } end
    r[#r + 1] = { "published", _("Publication") }
    if chronological(groupOf(o)) then r[#r + 1] = { "chrono", _("Chronological") } end
    r[#r + 1] = { "mine", _("My order") }
    return r
end

-- The books of an order: yours, and the ones Hardcover knows and you do not have
function Home:orderBooks(o, sort)
    sort = sort or o.sort
    if sort == "mine" and o.mine then
        local r = {}
        for i, e in ipairs(o.mine) do r[i] = Path.book(e) end
        return r
    end
    local g = groupOf(o)
    if not g then return {} end
    if sort == "chrono" then
        local id = chronological(g)
        local hs = id and Store.cache("series", {})[tostring(id)]
        if not hs then return {}, id end
        local r, owned = {}, Data.owned()
        for _i, x in ipairs(hs.books) do
            local h = Data.book(x.id)
            if owned[x.id] or h and Data.isOut(h) ~= false then r[#r + 1] = owned[x.id] or h end
        end
        return r
    end
    local r, seen = {}, {}
    local function add(x)
        local k = x.file and (x.link and tonumber(x.link.id) or x.file) or x.id
        if not seen[k] then seen[k] = true; r[#r + 1] = x end
    end
    if o.kind == "series" then
        for _i, it in ipairs((self:withGaps(g))) do add(it.x) end
    else
        for _i, b in ipairs(g.books) do add(b) end
        for _i, s in ipairs(g.groups) do
            local whole = Library.groups.by_series[s.name]
            if whole then for _j, it in ipairs((self:withGaps(whole))) do add(it.x) end end
        end
        for _i, s in ipairs((self:universeIdeas(g.name))) do for _j, x in ipairs(s.books) do add(x.h) end end
    end
    if sort ~= "series" then Path.byPublished(r) end
    return r
end

local function readOf(books)
    local n, nxt = 0, nil
    for _i, x in ipairs(books) do if Path.isRead(x) then n = n + 1 elseif not nxt then nxt = x end end
    return n, nxt
end

local SORTS = { series = "The series", published = "Publication", chrono = "Chronological", mine = "My order" }

function Home:askOrder()
    local G = Library.get() and Library.groups
    local items, menu = {}, nil
    for _i, kind in ipairs({ "universe", "series" }) do
        for _j, g in ipairs(G.az[kind]) do
            if #g.books > 1 or Data.seriesFor(g) then
                items[#items + 1] = { text = g.name, mandatory = kind == "universe" and _("Universe") or _("%1 books", #g.books), callback = function()
                    UIManager:close(menu)
                    local o = Path.follow(kind, g.name)
                    self:push{ view = "order", order = o }
                end }
            end
        end
    end
    menu = require("ui/widget/menu"):new{ title = _("Start from a series"), item_table = items, covers_fullscreen = true, is_borderless = true, is_popout = false, width = self.dimen.w, height = self.dimen.h, close_callback = function() UIManager:close(menu) end }
    UIManager:show(menu)
end

function Home:newOrder()
    self:input{ title = _("New reading order"), hint = _("Its name"), done = function(t)
        t = t:gsub("^%s+", ""):gsub("%s+$", "")
        if t == "" then return end
        self:push{ view = "order", order = Path.follow("mine", t) }
    end }
end

function Home:view_orders()
    local head = self:pathTabs(2)
    local hh = head:getSize().h + S(10)
    local orders = Path.orders()
    if #orders == 0 then
        return { title = _("My path"), body = Kit.v{ head, self:message(_("Follow a reading order"), _("Follow a series or a universe by publication or chronologically, or write down an order you found and liked. From there you send books to your path."),
            { { _("Start from a series"), function() self:askOrder() end }, { _("Create an order"), function() self:newOrder() end } }) } }
    end
    local h, foot_h = S(82), S(60)
    local per = math.max(1, math.floor((self.body_h - hh - foot_h) / h))
    local n = math.max(1, math.ceil(#orders / per))
    local p = self:page("orders", n)
    local v = Kit.v{ head, Kit.gap(S(10)) }
    for i = (p - 1) * per + 1, math.min(#orders, p * per) do
        local o = orders[i]
        local books = self:orderBooks(o)
        local read, nxt = readOf(books)
        local cw = S(44)
        local w = self.cw - cw - S(14) - S(30)
        local count = Kit.text(_("%1 of %2", read, #books), 14, { bold = true })
        local sort = Kit.text(_(SORTS[o.sort]), 13, { gray = true })
        local line = Kit.v{ Kit.spread(w, Kit.text(o.name, 17, { bold = true, w = w - count:getSize().w - S(10) }), count), Kit.gap(S(5)), Kit.bar(w, S(9), #books > 0 and read / #books or 0), Kit.gap(S(4)),
            Kit.spread(w, Kit.text(nxt and _("Next: %1", nxt.title) or #books > 0 and _("All read") or _("No books yet"), 13, { gray = true, w = w - sort:getSize().w - S(10) }), sort) }
        local cover = (nxt or books[1]) and Covers.any(nxt or books[1], cw) or Kit.Dashed:new{ w = cw, h = math.floor(cw * 1.5), pad = 0 }
        v[#v + 1] = self:touch(Kit.left(self.cw, h - 1, Kit.h{ cover, Kit.space(S(14)), line, Kit.space(S(10)), Kit.icon("right", S(20)) }), function() self:push{ view = "order", order = o } end)
        self:newLine()
        v[#v + 1] = Kit.rule(self.cw, 1, Kit.LINE)
    end
    v[#v + 1] = Kit.gap(S(12))
    v[#v + 1] = Kit.h{ self:button{ text = _("Start from a series"), h = S(46), tap = function() self:askOrder() end }, Kit.space(S(10)), self:button{ text = _("Create an order"), h = S(46), tap = function() self:newOrder() end } }
    self:newLine()
    return { title = _("My path"), body = v, pages = n, key = "orders" }
end

function Home:view_order(v)
    local o = v.order
    local sorts, known = self:orderSorts(o), false
    for _i, s in ipairs(sorts) do if s[1] == o.sort then known = true end end
    if not known then o.sort = sorts[1][1] end
    local followed = Path.order(o.kind, o.name) == o
    local books, ask = self:orderBooks(o)
    if ask and not v.asked then
        v.asked = true
        Data.seriesBooks({ ask }, function(err) if not err then Store.flushCache(); self:updateIf(v) else v.err = err; self:updateIf(v) end end)
    end
    local edit = v.edit and o.sort == "mine"
    local function save() if followed then Path.saveOrders() end end
    local head = Kit.v{}
    if #sorts > 1 then
        local h = Kit.h{}
        for _i, s in ipairs(sorts) do
            h[#h + 1] = self:button{ text = s[2], on = o.sort == s[1], w = math.floor(self.cw / #sorts), tap = function()
                if s[1] == "mine" and not o.mine then -- one's own starts as the one on screen
                    o.mine = {}
                    for i, x in ipairs(books) do o.mine[i] = Path.entry(x) end
                end
                o.sort, v.edit = s[1], nil
                self.pages["order"] = nil
                save(); self:update()
            end }
        end
        self:newLine()
        head[1] = h; head[2] = Kit.gap(S(8))
    end
    local read, nxt = readOf(books)
    local count = Kit.text(_("%1 of %2 read", read, #books), 14, { bold = true })
    head[#head + 1] = Kit.h{ Kit.bar(self.cw - count:getSize().w - S(12), S(12), #books > 0 and read / #books or 0, S(2)), Kit.space(S(12)), count }
    head[#head + 1] = Kit.gap(S(6))
    local rows, to_add = {}, {}
    local list = o.mine or {}
    for i, x in ipairs(books) do
        local on_path = Path.position(x)
        local st, strong = self:stateOf(x)
        local done = Path.isRead(x)
        if not done and not on_path then to_add[#to_add + 1] = x end
        local year = Path.published(x)
        rows[i] = { x = x, n = i, meta = year and year:sub(1, 4) .. (self:author(x) ~= "" and " · " .. text.firstAuthor(self:author(x)) or "") or self:author(x), right = not edit and (on_path and _("On your path") or done and _("Read") or x.file and x.state == "new" and _("You have it") or st) or nil, strong = on_path or strong and not done,
            buttons = edit and editButtons(self, list, i, save) or not done and not on_path and { { "plus", function() Path.add(x); self:update() end } } or nil }
    end
    local foot_h = S(60)
    local avail = self.body_h - head:getSize().h - foot_h
    head:resetLayout()
    local body, n
    if #books == 0 then
        body = self:message(ask and (v.err and _(self:errorText(v.err)) or _("Updating…")) or _("No books yet"), o.sort == "mine" and _("Add them in the order you want to read them.") or "")
    else body, n = self:numbered(rows, "order", avail) end
    local foot = Kit.h{}
    local function put(b) if #foot > 0 then foot[#foot + 1] = Kit.space(S(8)) end; foot[#foot + 1] = self:button(b) end
    if o.sort == "mine" then
        put{ text = _("Add a book"), h = S(46), size = 14, on = #books == 0, tap = function()
            self:askAdd(o.name, function(x) return Path.find(o.mine, x) end, function(x)
                local i = Path.find(o.mine, x)
                if i then table.remove(o.mine, i) else o.mine[#o.mine + 1] = Path.entry(x) end
                save()
            end)
        end }
        if #books > 1 then put{ text = edit and _("Done") or _("Sort"), h = S(46), size = 14, on = edit, tap = function() v.edit = not edit; self:update() end } end
    end
    if #to_add > 0 and not edit then
        put{ text = _("Add the next one"), h = S(46), size = 14, on = true, tap = function() Path.add(to_add[1]); self:tell(_("On your path: %1", to_add[1].title)); self:update() end }
        if #to_add > 1 and o.sort ~= "mine" then put{ text = _("Add them all"), h = S(46), size = 14, tap = function() for _i, x in ipairs(to_add) do Path.add(x) end; self:tell(_("%1 books on your path", #Path.list())); self:update() end } end
    end
    put{ text = followed and _("Remove") or _("Follow"), h = S(46), size = 14, tap = function()
        if not followed then
            local f = Path.follow(o.kind, o.name)
            f.sort, f.mine, v.order = o.sort, o.mine, f
            Path.saveOrders()
            return self:update()
        end
        local ConfirmBox = require("ui/widget/confirmbox")
        UIManager:show(ConfirmBox:new{ text = _("Remove this reading order?\n\nYour books and your path stay as they are."), ok_text = _("Remove"), cancel_text = _("Cancel"), ok_callback = function() Path.unfollow(o); self:onGoBack() end })
    end }
    self:newLine()
    return { title = o.name, back = true, body = Kit.v{ head, body, Kit.gap(S(10)), foot }, pages = n, key = "order" }
end

-- Home ----------------------------------------------------------------------------

--[[ Books that may be next and are not on the path: what follows in the series being read, the ones
    that are missing, the Hardcover list and books like the last ones. One of each in turns. ]]
function Home:suggestions(max)
    local owned, lists, out, seen = Data.owned(), { {}, {}, {}, {} }, {}, {}
    for _i, x in ipairs(Library.nextInSeries()) do
        if x.after then lists[1][#lists[1] + 1] = { x = x.book, caption = _("Your series"), why = _("it follows %1", x.after.title) } end
    end
    for _i, x in ipairs(Data.incomplete()) do lists[2][#lists[2] + 1] = { x = x.next.h, caption = _("Your series"), why = _("you have %1 of %2 of %3", x.have, #x.series.books, x.series.name) } end
    for _i, h in ipairs(Data.want()) do lists[3][#lists[3] + 1] = { x = owned[h.id] or h, caption = _("On your list"), why = _("it is on your Hardcover list") } end
    for _i, s in ipairs(Data.seeds()) do
        for _j, h in ipairs(Data.similarTo(s.h, 6, true)) do lists[4][#lists[4] + 1] = { x = owned[h.id] or h, caption = _("Similar one"), why = _("similar to %1", s.book.title) } end
    end
    local at, left = 1, true
    while left and #out < max do
        left = false
        for _i, l in ipairs(lists) do
            local it = l[at]
            if it then
                left = true
                local key = it.x.file or it.x.id
                if not seen[key] and not Path.isRead(it.x) and it.x.state ~= "reading" and Data.isOut(it.x.file and {} or it.x) ~= false and not Path.position(it.x) then
                    seen[key] = true
                    it.strong = not it.x.file
                    out[#out + 1] = it
                end
            end
        end
        at = at + 1
    end
    return out
end

-- Back from a book that was finished: what is next
function Home:offerNext(done)
    local nxt = Path.list()[1]
    if #done == 0 or not nxt then return end
    local x = Path.book(nxt)
    local ConfirmBox = require("ui/widget/confirmbox")
    if x.file then
        UIManager:show(ConfirmBox:new{ text = _("You finished %1.\n\nNext on your path: %2.", done[#done].title, x.title), ok_text = _("Start it"), cancel_text = _("Not now"), ok_callback = function() self:open(x) end })
    else
        UIManager:show(ConfirmBox:new{ text = _("You finished %1.\n\nNext on your path: %2. You don't have it yet.", done[#done].title, x.title), ok_text = _("See it"), cancel_text = _("Not now"), ok_callback = function() self:actions(x) end })
    end
end

function Home:view_started()
    local reading = Library.reading()
    local per = math.max(1, math.floor(self.body_h / S(46)))
    local n = math.max(1, math.ceil(#reading / per))
    local p = self:page("started", n)
    local v = Kit.v{}
    for i = (p - 1) * per + 1, math.min(#reading, p * per) do
        local b = reading[i]
        local st, strong = self:stateOf(b)
        v[#v + 1] = self:line_item(b, b.title, self:metaOf(b), st, nil, strong)
    end
    return { title = _("Started"), back = true, body = v, pages = n, key = "started", note = _("%1 books", #reading) }
end

end
