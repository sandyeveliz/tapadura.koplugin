--[[ Tapadura: home, library and reading progress for KOReader, backed by Hardcover.
    This file only decides when to show the home and listens to the reader. ]]
local InfoMessage = require("ui/widget/infomessage")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local logger = require("logger")
local _ = require("tapadura/i18n")
local Store = require("tapadura/store")

local Tapadura = WidgetContainer:extend{ name = "tapadura", is_doc_only = false }

-- KOReader may run this file more than once: what lasts for the session lives in a shared module
local session = Store.session

function Tapadura:init()
    self.ui.menu:registerToMainMenu(self)
    local ok, Dispatcher = pcall(require, "dispatcher")
    if ok then Dispatcher:registerAction("tapadura_show", { category = "none", event = "TapaduraShow", title = _("Show Tapadura"), general = true }) end
    self.in_reader = self.ui.document ~= nil -- asked now: when a book is closed its document is gone before we are
    if not self.in_reader then
        -- KOReader opened its file browser again by itself (to show a folder, say): that is what was asked for
        local moved = session.files_closed
        session.files_closed = nil
        local asked = session.go_home
        session.go_home = nil
        if asked then UIManager:nextTick(function() self:start(true) end)
        elseif Store.opt("autostart", true) and not moved then UIManager:nextTick(function() self:start() end) end
        if Store.opt("autostart", true) then
            -- the house in the file browser comes back here: there is always a way home
            self.ui.onHome = function() UIManager:nextTick(function() self:start(true) end); return true end
        end
    end
end

--[[ The home lives on top of KOReader's file browser and cannot outlive it. "Exit" closes the file
    browser and expects nothing else to be left: a home still there would have no menu, and the next
    thing closed would end the program. ]]
function Tapadura:onShowingReader() session.to_reader = true end
function Tapadura:onCloseWidget()
    if self.in_reader then session.to_reader = nil; return end
    local H = package.loaded["tapadura/home"]
    if H and H.instance then H.instance:shut() end
    if not session.to_reader then session.files_closed = true end
    session.to_reader = nil
    pcall(Store.saveNow)
end

--[[ A home screen that breaks must never lock the reader out of the books. A mark is written
    before drawing and removed once the screen is up: if it is still there at the next start,
    something went wrong and the file browser is left alone. ]]
function Tapadura:start(force)
    if self.ui.document then return end
    if not force and not session.started and Store.opt("starting") then
        session.started = true
        Store.setOpt("starting", nil)
        local ConfirmBox = require("ui/widget/confirmbox")
        UIManager:show(ConfirmBox:new{
            text = _("Tapadura did not close properly last time.\n\nJust in case, it was not opened by itself. Your books are here, in the usual file browser."),
            ok_text = _("Open anyway"), cancel_text = _("Not now"),
            ok_callback = function() self:start(true) end,
        })
        return
    end
    -- Another home screen is set to open at startup: the reader chooses, once
    if not force and G_reader_settings:readSetting("start_with") == "homescreen_simpleui" and not Store.opt("asked_simpleui") then
        session.started = true
        local ConfirmBox = require("ui/widget/confirmbox")
        UIManager:show(ConfirmBox:new{
            text = _("Another home screen, SimpleUI, is set to open at startup.\n\nUse Tapadura instead? SimpleUI will be turned off. You can turn it on again in Tools, Plugin management."),
            ok_text = _("Use Tapadura"), cancel_text = _("Not now"),
            ok_callback = function()
                Store.setOpt("asked_simpleui", true)
                -- it takes its place back at every start, so it has to be off, not just second
                local off = G_reader_settings:readSetting("plugins_disabled") or {}
                off.simpleui = true
                G_reader_settings:saveSetting("plugins_disabled", off)
                G_reader_settings:saveSetting("start_with", "filemanager")
                G_reader_settings:flush()
                UIManager:askForRestart()
            end,
            cancel_callback = function() Store.setOpt("asked_simpleui", true); Store.setOpt("autostart", false) end,
        })
        return
    end
    local first = not session.started
    session.started = true
    if first then Store.setOpt("starting", true) end
    local ok, err = xpcall(function() return require("tapadura/home").show() end, debug.traceback)
    if not ok then
        logger.err("Tapadura: could not start:", err)
        Store.setOpt("starting", nil)
        UIManager:show(InfoMessage:new{ text = _("Tapadura could not be shown. The file browser works as always."), timeout = 6 })
        return
    end
    if first then UIManager:scheduleIn(3, function() Store.setOpt("starting", nil) end) end
end

function Tapadura:goHome()
    if not self.in_reader then return self:start(true) end
    session.go_home = true
    self.ui:onHome() -- closes the book, keeping its progress, and opens the file browser with the home on top
end
function Tapadura:onTapaduraShow() UIManager:nextTick(function() self:goHome() end); return true end

function Tapadura:addToMainMenu(items)
    if self.in_reader then -- in the main tab, where one looks for a way out
        items.tapadura_home = { text = _("Back to home"), sorting_hint = "main", callback = function() UIManager:nextTick(function() self:goHome() end) end }
    end
    items.tapadura = {
        text = _("Tapadura"), sorting_hint = "tools",
        sub_item_table = {
            { text = self.in_reader and _("Back to home") or _("Show Tapadura"), callback = function() UIManager:nextTick(function() self:goHome() end) end },
            { text = _("Open Tapadura at startup"), checked_func = function() return Store.opt("autostart", true) end, callback = function() Store.setOpt("autostart", not Store.opt("autostart", true)) end },
            { text = _("Send my progress to Hardcover"), checked_func = function() return Store.opt("send_progress", true) end, callback = function() Store.setOpt("send_progress", not Store.opt("send_progress", true)) end },
            { text = _("Same look in every book"), checked_func = function() return require("tapadura/look").on() end, callback = function()
                local Look = require("tapadura/look")
                Look.setOn(not Look.on())
                self:learnLook() -- turned on while reading: this book is the model
            end },
            { text = _("Language"), sub_item_table = {
                { text = _("Automatic"), checked_func = function() return Store.opt("language", "auto") == "auto" end, callback = function() Store.setOpt("language", "auto") end },
                { text = "English", checked_func = function() return Store.opt("language") == "en" end, callback = function() Store.setOpt("language", "en") end },
                { text = "Español", checked_func = function() return Store.opt("language") == "es" end, callback = function() Store.setOpt("language", "es") end },
            } },
            self.ui.rolling and { text = _("This book keeps its own look"), enabled_func = function() return require("tapadura/look").on() end,
                checked_func = function() return require("tapadura/look").ownLook(self.ui.doc_settings) end,
                callback = function() local Look = require("tapadura/look"); Look.setOwnLook(self.ui.doc_settings, not Look.ownLook(self.ui.doc_settings)) end } or nil,
        },
    }
end

-- The reader side: keep the progress of linked books -----------------------------------------------

function Tapadura:progressNow()
    if not self.ui.document then return end
    local link = Store.opt("links", {})[self.ui.document.file]
    local pages = self.ui.document:getPageCount()
    local page = self.ui:getCurrentPage()
    if not pages or pages == 0 or not page then return link, nil end
    return link, math.min(1, page / pages)
end

function Tapadura:keep(finished)
    if not self.ui.document then return end
    local ok, err = pcall(function()
        local link, pct = self:progressNow()
        if link and pct then require("tapadura/sync").progress(link, pct, finished or pct >= 0.999) end
    end)
    if not ok then logger.warn("Tapadura:", err) end
end

local function flushSoon(delay)
    UIManager:scheduleIn(delay, function()
        local ok, Sync = pcall(require, "tapadura/sync")
        if ok and Sync.pending() > 0 then Sync.flush() end
    end)
end

-- Sent by KOReader after the plugins are loaded and before a book's settings are read
function Tapadura:onDocSettingsLoad(doc_settings)
    if self.ui.rolling then
        local ok, err = pcall(function() require("tapadura/look").apply(doc_settings) end)
        if not ok then logger.warn("Tapadura: common look:", err) end
    end
end
function Tapadura:learnLook()
    if self.ui.document and self.ui.rolling then pcall(function() require("tapadura/look").learn(self.ui) end) end
end

function Tapadura:onCloseDocument()
    self:learnLook()
    self:keep()
    local file = self.ui.document and self.ui.document.file
    UIManager:nextTick(function()
        local L = package.loaded["tapadura/library"]
        if L and L.books and file then
            require("tapadura/stats").changed()
            if L.by_file[file] then pcall(L.refreshBook, file) else L.stale = true end
            local H = package.loaded["tapadura/home"]
            if H and H.instance then H.instance:update() end
        end
    end)
    flushSoon(2)
end
function Tapadura:onSuspend() self:keep(); pcall(Store.saveNow) end
function Tapadura:onEndOfBook() self:keep(true); flushSoon(2) end
function Tapadura:onResume() flushSoon(8) end
function Tapadura:onNetworkConnected()
    if session.net and os.time() - session.net < 5 then return end
    session.net = os.time()
    local HC = package.loaded["tapadura/hc"]
    if HC and HC.status == "offline" then HC.reset() end
    flushSoon(3)
    UIManager:scheduleIn(4, function()
        local H = package.loaded["tapadura/home"]
        if H and H.instance then H.instance:refresh(false) end
    end)
end

return Tapadura
