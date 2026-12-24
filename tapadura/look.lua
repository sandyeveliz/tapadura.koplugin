--[[ The look of the text, the same in every book.
    KOReader keeps font, size, spacing and margins in each book; its defaults only reach books that
    were never opened. With this on, a book gets the common look when it opens, and what is changed
    while reading becomes the common look. Any book can be left out. Only for books with flowing
    text (EPUB, FB2...), never PDF or comics. ]]
local Store = require("tapadura/store")
local Look = {}

local TWEAK = "lineheight_all_inherit" -- KOReader's own "Ignore publisher line heights"
local KEYS = { "font_size", "line_spacing", "h_page_margins", "t_page_margin", "b_page_margin", "word_spacing", "word_expansion", "font_base_weight" }

local function clone(v)
    if type(v) ~= "table" then return v end
    local t = {}
    for k, x in pairs(v) do t[k] = x end
    return t
end

local function default(key)
    for _, panel in ipairs(require("ui/data/creoptions")) do
        for _, o in ipairs(panel.options or {}) do if o.name == key then return o.default_value end end
    end
end

function Look.on() return Store.opt("same_look", false) end
function Look.setOn(v) Store.setOpt("same_look", v) end

function Look.get(key)
    if key == "font_face" then return G_reader_settings:readSetting("cre_font") or "Noto Serif" end
    local v = G_reader_settings:readSetting("copt_" .. key)
    if v == nil then v = default(key) end
    return clone(v)
end
function Look.set(key, value)
    G_reader_settings:saveSetting(key == "font_face" and "cre_font" or "copt_" .. key, clone(value))
end

function Look.ignoresLineHeight()
    local t = G_reader_settings:readSetting("style_tweaks")
    return t ~= nil and t[TWEAK] == true
end
function Look.setIgnoreLineHeight(v)
    local t = clone(G_reader_settings:readSetting("style_tweaks") or require("ui/data/css_tweaks").DEFAULT_GLOBAL_STYLE_TWEAKS or {})
    t[TWEAK] = v and true or nil
    G_reader_settings:saveSetting("style_tweaks", t)
end

function Look.ownLook(doc_settings) return doc_settings:isTrue("tapadura_own_look") end
function Look.setOwnLook(doc_settings, v)
    if v then doc_settings:makeTrue("tapadura_own_look") else doc_settings:delSetting("tapadura_own_look") end
end

-- Before KOReader reads the settings of the book being opened
function Look.apply(doc_settings)
    if not Look.on() or Look.ownLook(doc_settings) then return end
    for _, k in ipairs(KEYS) do
        local v = Look.get(k)
        if v ~= nil then doc_settings:saveSetting("copt_" .. k, v) end
    end
    doc_settings:saveSetting("font_face", Look.get("font_face"))
end

-- What the open book looks like becomes the common look
function Look.learn(ui)
    if not Look.on() or not ui.rolling or Look.ownLook(ui.doc_settings) then return end
    local c = ui.document.configurable
    for _, k in ipairs(KEYS) do if c[k] ~= nil then Look.set(k, c[k]) end end
    if ui.font and ui.font.font_face then Look.set("font_face", ui.font.font_face) end
end

-- Fonts -----------------------------------------------------------------------------

-- file of a font by its name, to draw the sample
function Look.file(name)
    local FontList = require("fontlist")
    FontList:getFontList()
    local best
    for file, faces in pairs(FontList.fontinfo or {}) do
        local f = faces[1]
        if f and f.name == name then
            if not f.bold and not f.italic then return file end
            best = best or file
        end
    end
    return best
end

function Look.fonts()
    local names, seen = {}, {}
    local ok, faces = pcall(function() return require("document/credocument"):engineInit().getFontFaces() end)
    for _, n in ipairs(ok and faces or {}) do if not seen[n] then seen[n] = true; names[#names + 1] = n end end
    table.sort(names, function(a, b) return a:lower() < b:lower() end)
    return names
end

return Look
