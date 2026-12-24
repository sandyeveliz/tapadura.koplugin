--[[ Covers. Each one is a slot that looks for its picture when it is painted:
    1. in memory, 2. as a small file already at that size (a couple of milliseconds),
    3. otherwise the slot shows the title and the picture is prepared in the background; then only
    the screen is painted again, nothing is rebuilt. ]]
local Blitbuffer = require("ffi/blitbuffer")
local Geom = require("ui/geometry")
local RenderImage = require("ui/renderimage")
local UIManager = require("ui/uimanager")
local Widget = require("ui/widget/widget")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local md5 = require("ffi/sha2").md5
local time = require("ui/time")
local HC = require("tapadura/hc")
local Kit = require("tapadura/kit")
local Library = require("tapadura/library")
local Store = require("tapadura/store")
local S = Kit.S

local Covers = { on_screen = {}, failed = {} }
local memory, order, MAX = {}, {}, 140
local todo, wanted = {}, {}

local function remember(key, bb)
    if not memory[key] then order[#order + 1] = key end
    memory[key] = bb
    while #order > MAX do memory[table.remove(order, 1)] = nil end -- freed by the garbage collector
end

function Covers.clear() memory, order = {}, {} end

local thumbs
local function thumbPath(key)
    if not thumbs then
        thumbs = Store.coversDir() .. "/thumbs"
        if lfs.attributes(thumbs, "mode") ~= "directory" then lfs.mkdir(thumbs) end
    end
    return thumbs .. "/" .. md5(key)
end

local function readThumb(key, w, h)
    local f = io.open(thumbPath(key), "rb")
    if not f then return end
    local head, data = f:read(16), f:read("*a")
    f:close()
    local tw, th, tt, stride = (head or ""):match("^(%d+) (%d+) (%d+) (%d+)")
    if tonumber(tw) ~= w or tonumber(th) ~= h or not data or #data ~= tonumber(stride) * h then return end
    local ok, bb = pcall(Blitbuffer.fromstring, w, h, tonumber(tt), data, tonumber(stride))
    return ok and bb or nil
end

local function writeThumb(key, bb)
    local head = string.format("%d %d %d %d", bb:getWidth(), bb:getHeight(), bb:getType(), tonumber(bb.stride))
    if #head > 16 then return end
    local path = thumbPath(key)
    local f = io.open(path .. ".t", "wb")
    if not f then return end
    f:write(head .. string.rep(" ", 16 - #head), require("ffi").string(bb.data, bb.stride * bb:getHeight()))
    f:close()
    os.rename(path .. ".t", path)
end

-- Fill w x h without distorting: scale, then crop the middle. Frees the original.
local function fit(bb, w, h)
    local bw, bh = bb:getWidth(), bb:getHeight()
    local k = math.max(w / bw, h / bh)
    local sw, sh = math.max(w, math.floor(bw * k + 0.5)), math.max(h, math.floor(bh * k + 0.5))
    local scaled = RenderImage:scaleBlitBuffer(bb, sw, sh, true)
    if sw == w and sh == h then return scaled end
    local out = Blitbuffer.new(w, h, scaled:getType())
    out:blitFrom(scaled, 0, 0, math.floor((sw - w) / 2), math.floor((sh - h) / 2), w, h)
    scaled:free()
    return out
end

function Covers.path(h) return Store.coversDir() .. "/" .. tostring(h.id) .. ".img" end

-- The Hardcover book whose cover can stand in for x
local function online(x)
    if not x.file then return x end
    if x.has_cover or not x.known then return end -- its own is there, or may still come
    return x.link and require("tapadura/data").book(x.link.id) or nil
end

-- The full picture of x, or nil (and why)
local function original(x)
    if x.file and x.has_cover then
        local m = Library.bim()
        local ok, info = pcall(function() return m and m:getBookInfo(x.file, true) end)
        if ok and info and info.cover_bb then return info.cover_bb end
    end
    local h = online(x)
    if not h or not h.id then return end
    local path = Covers.path(h)
    if lfs.attributes(path, "size") then
        local ok, bb = pcall(RenderImage.renderImageFile, RenderImage, path, false)
        if ok and bb then return bb end
        os.remove(path)
        Covers.failed[h.id] = true
    elseif h.img and not Covers.failed[h.id] then
        wanted[h.id] = h
    end
end

-- Slot ---------------------------------------------------------------------------

local Slot = Widget:extend{}
function Slot:getSize() return Geom:new{ w = self.w, h = self.h } end

-- A cover made of words, for books without one (yet)
function Slot:words()
    if self.text then return end
    local w, h, pad = self.w, self.h, S(6)
    local size = w > S(85) and 13 or w > S(50) and 10 or 7
    self.text = Kit.para(self.x.title, size, w - 2 * pad, { serif = true, max_h = math.floor(h * 0.6), lh = 0.15 })
    if w > S(50) then
        self.foot = Kit.para((self.x.authors or self.x.author or ""):gsub("\n", ", "), size - 1, w - 2 * pad, { gray = true, max_h = math.floor(h * 0.25), lh = 0.1 })
    end
end

function Slot:paintTo(bb, x, y)
    if self.ghost then self.ghost:paintTo(bb, x, y)
    else
        bb:paintRect(x, y, self.w, self.h, Kit.BLACK)
        bb:paintRect(x + self.b, y + self.b, self.w - 2 * self.b, self.h - 2 * self.b, Kit.WHITE)
    end
    local pic = memory[self.key]
    if pic then
        bb:blitFrom(pic, x + self.inset, y + self.inset, 0, 0, pic:getWidth(), pic:getHeight())
    else
        self:words()
        local pad = S(6)
        self.text:paintTo(bb, x + pad, y + pad)
        if self.foot then self.foot:paintTo(bb, x + pad, y + self.h - pad - self.foot:getSize().h) end
    end
end
function Slot:free()
    if self.text then self.text:free(); self.text = nil end
    if self.foot then self.foot:free(); self.foot = nil end
end
function Slot:onCloseWidget() self:free() end

-- any(x, w): x is a local book or a Hardcover one; the one you do not have gets a dashed frame
function Covers.any(x, w)
    local h, b = math.floor(w * 1.5), math.max(1, S(1))
    local inset = x.file and b or S(5)
    local pw, ph = w - 2 * inset, h - 2 * inset
    local key
    if x.file then key = x.file .. "|" .. tostring(x.size) .. "|" .. pw .. (x.has_cover and "" or "|hc")
    else key = "hc" .. tostring(x.id) .. "|" .. pw end
    if x.file then Covers.on_screen[x.file] = true end
    if not memory[key] then
        local bb = readThumb(key, pw, ph)
        if bb then remember(key, bb) else todo[key] = { x = x, w = pw, h = ph } end
    end
    return Slot:new{ x = x, w = w, h = h, b = b, inset = inset, key = key, ghost = not x.file and Kit.Dashed:new{ w = w, h = h } or nil }
end
Covers.own, Covers.ghost = Covers.any, Covers.any

-- Called before a screen is built: forget what the previous one was missing
function Covers.begin() Covers.on_screen, todo, wanted = {}, {}, {} end

--[[ work(repaint): prepares what the current screen lacks, a few hundredths of a second at a time so
    taps are answered meanwhile, and paints every so often. ]]
local job = 0
function Covers.work(repaint)
    job = job + 1
    local mine, fresh, painted = job, 0, time.now()
    local function step()
        if mine ~= job then return end
        local started = time.now()
        while time.to_ms(time.now() - started) < 60 do
            local key, t = next(todo)
            if not key then break end
            todo[key] = nil
            local ok, err = pcall(function()
                local bb = original(t.x)
                if not bb then return end
                bb = fit(bb, t.w, t.h)
                remember(key, bb)
                writeThumb(key, bb)
                fresh = fresh + 1
            end)
            if not ok then logger.warn("Tapadura: cover of", t.x.file or t.x.id, err) end
        end
        local more = next(todo) ~= nil
        if fresh > 0 and (not more or time.to_ms(time.now() - painted) > 900) then
            fresh, painted = 0, time.now()
            repaint()
        end
        if more then UIManager:scheduleIn(0.03, step) else Covers.fetch(repaint) end
    end
    if next(todo) then UIManager:scheduleIn(0.05, step) end
end

-- Some covers are several megabytes: they are made small in the child process, never here
local function shrink(file)
    local bb = RenderImage:renderImageFile(file, false)
    local max = math.floor(math.min(require("device").screen:getWidth(), require("device").screen:getHeight()) / 3)
    if not bb or bb:getWidth() <= max * 1.2 then return end
    RenderImage:scaleBlitBuffer(bb, max, math.floor(bb:getHeight() * max / bb:getWidth())):writePNG(file)
end

-- Download the covers this screen wants, then prepare and paint them
local running = false
function Covers.fetch(repaint)
    if running or not next(wanted) or not HC.available() then return end
    local list, left, got = {}, 0, {}
    for _, h in pairs(wanted) do list[#list + 1] = h; left = left + 1 end
    wanted = {}
    running = true
    local function worker()
        local h = table.remove(list)
        if not h then return end
        HC.download(h.img, Covers.path(h), function(ok)
            if ok then got[#got + 1] = h else Covers.failed[h.id] = true end
            left = left - 1
            if left == 0 then
                running = false
                if #got > 0 then repaint(true) end
            else worker() end
        end, shrink)
    end
    for _ = 1, 2 do worker() end
end

return Covers
