-- The sheet of a book: what it is, where one is with it, and what can be done.
local Device = require("device")
local UIManager = require("ui/uimanager")
local _ = require("tapadura/i18n")
local Covers = require("tapadura/covers")
local Data = require("tapadura/data")
local HC = require("tapadura/hc")
local Kit = require("tapadura/kit")
local Library = require("tapadura/library")
local Path = require("tapadura/path")
local Sheet = require("tapadura/sheet")
local Stats = require("tapadura/stats")
local Store = require("tapadura/store")
local text = require("tapadura/text")
local S = Kit.S

return function(Home)

local function num(n) return (tostring(n):gsub("%.0$", "")) end

function Home:author(x) return x.file and (x.authors or ""):gsub("\n", ", ") or x.author or "" end

-- "The Stormlight Archive · 2 of 5 · Cosmere"
function Home:placeOf(x)
    local t = {}
    if x.file and x.series then
        local g = Library.groups.by_series[x.series]
        local hs = g and Data.seriesFor(g)
        t[1] = x.series
        if x.index then t[2] = hs and _("%1 of %2", num(x.index), #hs.books) or num(x.index) end
    elseif type(x.series) == "table" and x.series[1] then
        local s = x.series[1]
        t[1] = s.name
        if s.pos then t[2] = s.count > 0 and _("%1 of %2", num(s.pos), s.count) or num(s.pos) end
    end
    if x.file and x.universe and x.universe ~= x.series then t[#t + 1] = x.universe end
    return table.concat(t, " · ")
end

-- How long is left at the reader's pace, or nil
function Home:timeLeft(b)
    local pace = Stats.pace()
    local pages = require("tapadura/goals").known(b)
    if not pace or not pages then return end
    return self:span(pages * (1 - (b.pct or 0)) / pace * 3600)
end
function Home:span(secs)
    local m = math.max(1, math.floor(secs / 60 + 0.5))
    if m < 60 then return _("%1 min", m) end
    if m >= 120 then m = math.floor(m / 10 + 0.5) * 10 end -- it is an estimate
    if m >= 600 then return _("%1 h", math.floor(m / 60 + 0.5)) end
    return m % 60 == 0 and _("%1 h", m / 60) or _("%1 h %2 min", math.floor(m / 60), m % 60)
end
function Home:daysAgo(t)
    local d = math.floor((Stats.midnight(os.time()) - Stats.midnight(t)) / 86400 + 0.5)
    return d <= 0 and _("today") or d == 1 and _("yesterday") or _("%1 days ago", d)
end

local STATUS = { "I want to read it", "Being read", "Read", "Paused", "Not finished" }

function Home:copy(t)
    Device.input.setClipboardText(t)
    return t
end


function Home:actions(x, why)
    if x.lost then
        return self:menuDialog(x.title .. "\n" .. (x.author or ""), { { _("Copy title and author"), function() self:tell(_("Copied: %1", self:copy(x.title .. " " .. x.author))) end },
            Path.position(x) and { _("Remove from my path"), function() Path.remove(x); self:update() end } or false })
    end
    local h = x.file and x.link and Data.book(x.link.id) or not x.file and x or nil
    local copied
    local s
    local function close(f) return function() s:onClose(); f() end end
    local about = x.file and x.description or h and h.about
    s = Sheet.show(self, function(sh, w)
        local cw = math.min(S(112), math.floor(w * 0.28))
        local tw = w - cw - S(16)
        local cross = sh:closeButton()
        local v = Kit.v{ Kit.h{ align = "top", Kit.para(x.title, 21, tw - S(48), { serif = true, max_h = S(80), lh = 0.1 }), Kit.space(0) }, Kit.gap(S(3)), Kit.text(self:author(x), 16, { w = tw }) }
        local head = v[1]
        head[2] = Kit.space(tw - head[1]:getSize().w - cross:getSize().w); head[3] = cross
        head:resetLayout()
        sh:newLine()
        local place = self:placeOf(x)
        if place ~= "" then v[#v + 1] = Kit.gap(S(2)); v[#v + 1] = Kit.text(place, 14, { gray = true, w = tw }) end
        -- in words what the frame of the cover says
        local tags = { x.file and _("You have it") or (Data.isOut(x) == false and _("Not out yet") or _("Missing")) }
        if x.file and x.state == "reading" then tags[#tags + 1] = _("%1 read", math.max(1, math.floor((x.pct or 0) * 100)) .. "%") elseif Path.isRead(x) then tags[#tags + 1] = _("Read") end
        local pos = Path.position(x)
        if pos then tags[#tags + 1] = _("No. %1 on your path", pos) end
        local line, used = Kit.h{}, 0
        for i, t in ipairs(tags) do
            local b = Kit.box(Kit.text(t, 12, { bold = true }), { border = math.max(1, S(1)), pad = S(3), padx = S(8) })
            if used + b:getSize().w > tw then b:free(); break end
            used = used + b:getSize().w + S(6)
            if i > 1 then line[#line + 1] = Kit.space(S(6)) end
            line[#line + 1] = i == 1 and Kit.inverted(b) or b
        end
        v[#v + 1] = Kit.gap(S(8)); v[#v + 1] = line
        local cover = Covers.any(x, cw)
        local out = Kit.v{ Kit.h{ align = "top", cover, Kit.space(S(16)), v }, Kit.gap(S(12)) }
        local plain = about and not sh.tight and self:plain(about)
        if plain and #plain > 20 then
            out[#out + 1] = Kit.para(plain, 14, w, { max_h = 3 * S(22), lh = 0.3 })
            out[#out + 1] = Kit.gap(S(10))
        end
        local function fact(k, t)
            if not t or t == "" then return end
            local kw = math.min(S(120), math.floor(w * 0.3))
            out[#out + 1] = Kit.rule(w, 1, Kit.LINE)
            out[#out + 1] = Kit.left(w, S(31), Kit.h{ Kit.text(k, 14, { gray = true, w = kw - S(6) }), Kit.space(0), Kit.text(t, 14, { bold = true, w = w - kw }) })
            local l = out[#out][1]
            l[2] = Kit.space(kw - l[1]:getSize().w)
            l:resetLayout()
        end
        if x.file and x.state == "reading" then
            local p = x.pages and x.pages > 0 and _("page %1 of %2", math.max(1, math.floor(x.pages * (x.pct or 0) + 0.5)), x.pages) or math.floor((x.pct or 0) * 100) .. "%"
            fact(_("You are on"), p .. ((x.last or 0) > 0 and ", " .. self:daysAgo(x.last) or ""))
            local left = self:timeLeft(x)
            fact(_("Time left"), left and _("about %1 at your pace", left))
        else
            local pages = require("tapadura/goals").known(x)
            pages = pages and _("%1 pages", pages)
            local when = Path.published(x)
            local year = when and when:sub(1, 4)
            fact(_("Published"), year and pages and year .. ", " .. pages or year or pages)
            local left = x.file and x.state == "new" and self:timeLeft(x)
            if left then fact(_("Takes"), _("about %1 at your pace", left)) end
        end
        fact(_("Shown because"), why)
        if Store.token() then
            local st = h and STATUS[h.status or 0]
            fact("Hardcover", x.file and not x.link and _("not linked") or st and _(st) or x.file and _("linked") or nil)
        end
        out[#out + 1] = Kit.gap(S(8))
        local full = x.title .. " " .. (x.file and text.firstAuthor(x.authors) or x.author or "")
        local on_path = { pos and _("Remove from my path") or _("Add to my path"), function() Path.toggle(x); self:update(); sh:update() end }
        if x.file then
            out[#out + 1] = sh:button{ text = x.state == "reading" and _("Keep reading") or _("Open"), size = 16, w = w, h = S(48), on = true, tap = close(function() self:open(x) end) }
            sh:newLine()
            out[#out + 1] = Kit.gap(S(8))
            local fav = self:isFavorite(x)
            out[#out + 1] = sh:grid({ on_path,
                { x.state == "read" and _("Mark as not read") or _("Mark as read"), close(function() self:setRead(x, x.state ~= "read") end) },
                x.state ~= "read" and { _("Finish it by a date"), close(function() self:push{ view = "goal_book", entry = Path.entry(x) } end) } or { _("Rate"), close(function() self:askRating(x) end) },
                { _("More actions"), close(function()
                    self:menuDialog(x.title, {
                        { _("Information"), function() self:push{ view = "book", file = x.file } end },
                        { _("Copy title and author"), function() self:tell(_("Copied: %1", self:copy(full))) end },
                        { fav and _("Remove from favorites") or _("Add to favorites"), function() self:setFavorite(x, not fav) end },
                        x.state ~= "read" and { _("Rate"), function() self:askRating(x) end } or false,
                        (x.universe or x.series) and { _("See its series or universe"), function() self:push{ view = "group", group = x.universe or x.series, kind = x.universe and "universe" or "series" } end } or false,
                        { x.link and _("Change Hardcover link") or _("Link with Hardcover"), function() self:askLink(x) end },
                    })
                end) } }, w)
        else
            local want = x.status == Data.WANT
            out[#out + 1] = sh:button{ text = copied and _("Copied: %1", copied) or _("Copy title and author"), size = 16, w = w, h = S(48), on = true, tap = function() copied = self:copy(full); sh:update() end }
            sh:newLine()
            out[#out + 1] = Kit.gap(S(8))
            out[#out + 1] = sh:grid({ { _("Copy the title only"), function() copied = self:copy(x.title); sh:update() end }, on_path,
                { want and _("Remove from my list") or _("I want to read it"), function() self:setStatus(x, Data.WANT, want); sh:update() end },
                { _("Link one of my files"), close(function() self:push{ view = "attach", id = x.id } end) },
                { _("Information"), close(function() self:push{ view = "book", id = x.id } end) },
                { _("Not interested"), close(function() local hd = Store.opt("hidden", {}); hd[tostring(x.id)] = true; Store.setOpt("hidden", hd); self:update() end) } }, w)
        end
        return out
    end)
    -- what it is about, the first time it is asked for
    if s and not about and h and h.id and h.about == nil and HC.available() then
        Data.describe(h.id, function() about = h.about; if about and about ~= "" then s:update() end end)
    end
end

function Home:plain(html)
    local p = require("util").htmlToPlainTextIfHtml(html):gsub("%s*T[ií\195\173]+tulo original:.*$", "")
    return (p:gsub("%s*\n%s*", " "):gsub("^%s+", ""))
end

end
