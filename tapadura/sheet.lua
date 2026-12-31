--[[ A panel over the lower part of the screen: a book's sheet, a new goal. What is behind stays in view.
    Sheet.show(home, build): build(sheet, w) returns the content and is called again by sheet:update(). ]]
local BottomContainer = require("ui/widget/container/bottomcontainer")
local Device = require("device")
local FocusManager = require("ui/widget/focusmanager")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local UIManager = require("ui/uimanager")
local logger = require("logger")
local Covers = require("tapadura/covers")
local Kit = require("tapadura/kit")
local S = Kit.S

local Sheet = FocusManager:extend{ name = "tapadura_sheet", stop_events_propagation = true }

function Sheet:init()
    self.dimen = Geom:new{ x = 0, y = 0, w = self.home.dimen.w, h = self.home.dimen.h }
    if Device:isTouchDevice() then
        local function anywhere(ges) return { GestureRange:new{ ges = ges, range = self.dimen } } end
        self.ges_events = { TapOutside = anywhere("tap"), SwipeAway = anywhere("swipe"), HoldNothing = anywhere("hold") }
    end
    if Device:hasKeys() then
        self.key_events = self.key_events or {}
        self.key_events.Close = { { Device.input.group.Back } }
    end
    self:rebuild()
end

function Sheet:touch(child, tap, hold, invert)
    local t = Kit.Touch:new{ child, tap = tap, hold = hold, invert = invert }
    self.line[#self.line + 1] = t
    return t
end
function Sheet:button(o)
    local b = Kit.button(o)
    self.line[#self.line + 1] = b
    return b
end
function Sheet:newLine() if #self.line > 0 then self.layout[#self.layout + 1] = self.line; self.line = {} end end

-- Buttons in two columns: { { text, tap, on } }
function Sheet:grid(list, w)
    local gap = S(10)
    local bw = math.floor((w - gap) / 2)
    local v = Kit.v{}
    for i = 1, #list, 2 do
        if #v > 0 then v[#v + 1] = Kit.gap(S(8)) end
        local h = Kit.h{}
        for k = i, math.min(i + 1, #list) do
            if #h > 0 then h[#h + 1] = Kit.space(gap) end
            h[#h + 1] = self:button{ text = list[k][1], on = list[k][3], w = bw, h = S(42), size = 14, tap = list[k][2] }
        end
        self:newLine()
        v[#v + 1] = h
    end
    return v
end

function Sheet:closeButton()
    return self:button{ icon = "close", icon_size = S(24), w = S(42), h = S(42), plain = true, tap = function() self:onClose() end }
end

function Sheet:rebuild()
    if self[1] and self[1].free then self[1]:free() end
    self.layout, self.line = {}, {}
    local m = self.home.m
    local content = self.build(self, self.home.cw)
    self:newLine()
    self.frame = Kit.box(Kit.v{ Kit.rule(self.dimen.w, S(3)), Kit.gap(S(16)), Kit.h{ Kit.space(m), content, Kit.space(self.dimen.w - m - content:getSize().w) }, Kit.gap(S(18)) })
    if not self.tight and self.frame:getSize().h > self.dimen.h * 0.96 then -- small or lying down: without what can be left out
        self.frame:free()
        self.tight = true
        return self:rebuild()
    end
    self[1] = BottomContainer:new{ dimen = self.dimen:copy(), self.frame }
    self.selected = { x = 1, y = 1 }
    if not Device:isTouchDevice() and self.layout[1] then self.layout[1][1]:onFocus() end
    Covers.work(function() if not self.closed then self:repaint() end end)
end

function Sheet:repaint()
    UIManager:setDirty(self.home, "ui")
    UIManager:setDirty(self, function() return "ui", self.frame.dimen end)
end
function Sheet:update()
    if self.closed then return end
    self:rebuild()
    self:repaint() -- it may be shorter now
end

function Sheet:onClose()
    if self.closed then return true end
    self.closed = true
    UIManager:close(self, "ui", self.frame.dimen)
    return true
end
function Sheet:onTapOutside(_arg, ges)
    if self.frame.dimen and ges.pos:notIntersectWith(self.frame.dimen) then self:onClose() end
    return true
end
function Sheet:onSwipeAway(_arg, ges) if ges.direction == "south" then self:onClose() end; return true end
function Sheet:onHoldNothing() return true end
function Sheet:onScreenResize() self:onClose() end
Sheet.onSetDimensions = Sheet.onScreenResize
function Sheet:onCloseWidget() self.closed = true; if self[1] and self[1].free then self[1]:free() end end

-- A sheet that cannot be drawn must not end KOReader
function Sheet.show(home, build)
    local ok, s = xpcall(function() return Sheet:new{ home = home, build = build } end, debug.traceback)
    if not ok then return logger.err("Tapadura: sheet:", s) end
    UIManager:show(s, function() return "ui", s.frame.dimen end) -- where it is is known once painted
    return s
end

return Sheet
