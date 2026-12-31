-- Building blocks. Every size goes through S(), so it follows the screen's size and density.
local Blitbuffer = require("ffi/blitbuffer")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device = require("device")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local ImageWidget = require("ui/widget/imagewidget")
local InputContainer = require("ui/widget/container/inputcontainer")
local LeftContainer = require("ui/widget/container/leftcontainer")
local TextBoxWidget = require("ui/widget/textboxwidget")
local TextWidget = require("ui/widget/textwidget")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local UIManager = require("ui/uimanager")
local Widget = require("ui/widget/widget")
local Screen = Device.screen

local Kit = {}

function Kit.S(px) return Screen:scaleBySize(px) end
local S = Kit.S

local BLACK, WHITE, GRAY, LINE = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE, Blitbuffer.COLOR_GRAY_3 or Blitbuffer.gray(0.7), Blitbuffer.COLOR_GRAY_9 or Blitbuffer.COLOR_DARK_GRAY
Kit.BLACK, Kit.WHITE, Kit.GRAY, Kit.LINE = BLACK, WHITE, GRAY, LINE

function Kit.face(size, serif)
    if serif then
        local ok, f = pcall(Font.getFace, Font, "NotoSerif-Bold.ttf", size)
        if ok and f then return f end
        return Font:getFace("tfont", size)
    end
    return Font:getFace("cfont", size)
end

-- one line of text, cut with an ellipsis
function Kit.text(t, size, o)
    o = o or {}
    return TextWidget:new{ text = t or "", face = Kit.face(size, o.serif), bold = o.bold and not o.serif or false, max_width = o.w and math.max(o.w, 1) or nil,
        fgcolor = o.gray and GRAY or BLACK, padding = o.padding or 0 }
end

function Kit.lineHeight(size)
    local t = Kit.text("Ag", size)
    local h = t:getSize().h
    t:free()
    return h
end

-- a paragraph, at most o.lines lines
function Kit.para(t, size, w, o)
    o = o or {}
    local face = Kit.face(size, o.serif)
    local args = { text = t or "", face = face, bold = o.bold and not o.serif or false, width = math.max(w, 1), fgcolor = o.gray and GRAY or BLACK, line_height = o.lh or 0.25, alignment = o.align or "left" }
    local box = TextBoxWidget:new(args)
    if o.max_h and box:getSize().h > o.max_h then
        box:free()
        args.height, args.height_adjust, args.height_overflow_show_ellipsis = o.max_h, true, true
        box = TextBoxWidget:new(args)
    end
    return box
end

function Kit.v(list) list.align = list.align or "left"; return VerticalGroup:new(list) end
function Kit.h(list) list.align = list.align or "center"; return HorizontalGroup:new(list) end
function Kit.gap(px) return VerticalSpan:new{ width = px } end
function Kit.space(px) return HorizontalSpan:new{ width = math.max(px, 0) } end
function Kit.center(w, h, child) return CenterContainer:new{ dimen = Geom:new{ w = w, h = h }, child } end
function Kit.left(w, h, child) return LeftContainer:new{ dimen = Geom:new{ w = w, h = h }, child } end

-- left ... right, on a line of width w
function Kit.spread(w, l, r)
    return Kit.h{ l, Kit.space(w - l:getSize().w - r:getSize().w), r }
end

function Kit.box(child, o)
    o = o or {}
    return FrameContainer:new{ bordersize = o.border or 0, padding = o.pad or 0, padding_left = o.padx, padding_right = o.padx, margin = 0, radius = 0, background = o.bg or WHITE, color = BLACK, width = o.w, height = o.h, child }
end

-- The same, white on black
local Inverted = Widget:extend{}
function Inverted:getSize() return self.child:getSize() end
function Inverted:paintTo(bb, x, y)
    local s = self.child:getSize()
    self.child:paintTo(bb, x, y)
    bb:invertRect(x, y, s.w, s.h)
end
function Inverted:free() if self.child.free then self.child:free() end end
function Kit.inverted(child) return Inverted:new{ child = child } end

-- Rule ----------------------------------------------------------------------
local Rule = Widget:extend{ w = 0, h = 1, color = BLACK }
function Rule:getSize() return Geom:new{ w = self.w, h = self.h } end
function Rule:paintTo(bb, x, y) bb:paintRect(x, y, self.w, self.h, self.color) end
function Kit.rule(w, h, color) return Rule:new{ w = w, h = h or 1, color = color or BLACK } end

-- Progress bar ----------------------------------------------------------------
local Bar = Widget:extend{ w = 0, h = 0, pct = 0, line = 1 }
function Bar:getSize() return Geom:new{ w = self.w, h = self.h } end
function Bar:paintTo(bb, x, y)
    local l = self.line
    bb:paintRect(x, y, self.w, self.h, BLACK)
    bb:paintRect(x + l, y + l, self.w - 2 * l, self.h - 2 * l, WHITE)
    local fill = math.floor((self.w - 2 * l) * math.max(0, math.min(1, self.pct or 0)) + 0.5)
    if (self.pct or 0) > 0 then fill = math.max(fill, l) end
    if fill > 0 then bb:paintRect(x + l, y + l, fill, self.h - 2 * l, BLACK) end
end
function Kit.bar(w, h, pct, line) return Bar:new{ w = w, h = h, pct = pct, line = line or math.max(1, S(1)) } end

-- Dashed frame: a book you do not have -------------------------------------------
local Dashed = Widget:extend{ w = 0, h = 0 }
function Dashed:getSize() return Geom:new{ w = self.w, h = self.h } end
function Dashed:paintTo(bb, x, y)
    bb:paintRect(x, y, self.w, self.h, WHITE)
    local t, d = math.max(1, S(2)), S(6)
    for i = 0, self.w - 1, d * 2 do
        local n = math.min(d, self.w - i)
        bb:paintRect(x + i, y, n, t, GRAY); bb:paintRect(x + i, y + self.h - t, n, t, GRAY)
    end
    for i = 0, self.h - 1, d * 2 do
        local n = math.min(d, self.h - i)
        bb:paintRect(x, y + i, t, n, GRAY); bb:paintRect(x + self.w - t, y + i, t, n, GRAY)
    end
    if self.child then self.child:paintTo(bb, x + self.pad, y + self.pad) end
    if self.foot then self.foot:paintTo(bb, x + self.pad, y + self.h - self.pad - self.foot:getSize().h) end
end
function Dashed:free() if self.child and self.child.free then self.child:free() end; if self.foot and self.foot.free then self.foot:free() end end
function Dashed:onCloseWidget() self:free() end
Kit.Dashed = Dashed

-- Something to tap, hold, or reach with the keys ---------------------------------------
local Touch = InputContainer:extend{ tap = nil, hold = nil, invert = false }
function Touch:init()
    local size = self[1]:getSize()
    self.dimen = Geom:new{ x = 0, y = 0, w = size.w, h = size.h }
    -- also without a touch screen: KOReader turns the select key into a tap on the focused item
    self.ges_events = {}
    local range = function() return self.dimen end
    if self.tap then self.ges_events.TapIt = { GestureRange:new{ ges = "tap", range = range } } end
    if self.hold then self.ges_events.HoldIt = { GestureRange:new{ ges = "hold", range = range } } end
end
function Touch:getSize() return self.dimen end
function Touch:paintTo(bb, x, y)
    self.dimen.x, self.dimen.y = x, y
    self[1]:paintTo(bb, x, y)
    if self.invert then bb:invertRect(x, y, self.dimen.w, self.dimen.h) end
    if self.focused then
        local t = S(4)
        local d = self.dimen
        bb:invertRect(x, y, d.w, t); bb:invertRect(x, y + d.h - t, d.w, t)
        bb:invertRect(x, y + t, t, d.h - 2 * t); bb:invertRect(x + d.w - t, y + t, t, d.h - 2 * t)
    end
end
-- The answer to a tap is seen at once, before the work it asks for: electronic ink and small
-- processors make a silent wait look like a tap that was lost.
function Touch:onTapIt()
    if G_reader_settings:isFalse("flash_ui") then self.tap(); return true end
    local d = self.dimen
    Screen.bb:invertRect(d.x, d.y, d.w, d.h)
    UIManager:setDirty(nil, "fast", d)
    UIManager:forceRePaint()
    UIManager:yieldToEPDC()
    Screen.bb:invertRect(d.x, d.y, d.w, d.h)
    UIManager:setDirty(nil, "ui", d)
    self.tap()
    return true
end
function Touch:onHoldIt() self.hold(); return true end
function Touch:onFocus() self.focused = true; return true end
function Touch:onUnfocus() self.focused = false; return true end
Kit.Touch = Touch

local plugin_dir = debug.getinfo(1, "S").source:match("^@(.*)/tapadura/kit%.lua$") or "plugins/tapadura.koplugin"
function Kit.icon(name, size)
    return ImageWidget:new{ file = plugin_dir .. "/icons/" .. name .. ".svg", width = size, height = size, alpha = true, is_icon = true }
end

-- Button: { text | icon, on = pressed look, tap, w, h, inset = room kept at the sides when w is given }
function Kit.button(o)
    local h = o.h or S(44)
    local inner = o.icon and Kit.icon(o.icon, o.icon_size or S(22)) or Kit.text(o.text, o.size or 15, { bold = true, w = o.w and o.w - (o.inset or S(12)) or o.max_w })
    local w = o.w or inner:getSize().w + 2 * (o.padx or S(14))
    local b = o.border or math.max(1, S(2))
    if o.plain or o.on then b = 0 end -- the pressed look is the whole button inverted
    local body = FrameContainer:new{ bordersize = b, padding = 0, margin = 0, radius = 0, background = WHITE, color = BLACK,
        CenterContainer:new{ dimen = Geom:new{ w = w - 2 * b, h = h - 2 * b }, inner } }
    return Touch:new{ body, tap = o.tap, hold = o.hold, invert = o.on }
end

return Kit
