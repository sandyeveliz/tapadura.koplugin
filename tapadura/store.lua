--[[ Everything Tapadura keeps on disk.
    settings/tapadura.lua        options and links book <-> Hardcover (small, precious)
    cache/tapadura/hardcover.bin what Hardcover told us last time (can be rebuilt)
    cache/tapadura/library.bin   the local library as it was last time (can be rebuilt)
    settings/tapadura_queue.lua  changes waiting for a connection
]]
local DataStorage = require("datastorage")
local LuaSettings = require("luasettings")
local lfs = require("libs/libkoreader-lfs")

local Store = { session = { started = false } }
local dir = DataStorage:getSettingsDir()
local files = {}

local function open(name)
    if not files[name] then
        files[name] = LuaSettings:open(dir .. "/" .. name .. ".lua")
    end
    return files[name]
end

local function accessors(prefix, name)
    Store[prefix] = function(key, default)
        local v = open(name):readSetting(key)
        if v == nil then return default end
        return v
    end
    Store["set" .. prefix:gsub("^%l", string.upper)] = function(key, value, no_flush)
        local f = open(name)
        if value == nil then f:delSetting(key) else f:saveSetting(key, value) end
        if not no_flush then f:flush() end
    end
    Store["flush" .. prefix:gsub("^%l", string.upper)] = function() open(name):flush() end
end
accessors("opt", "tapadura")
accessors("queue", "tapadura_queue")

function Store.coversDir()
    local d = DataStorage:getDataDir() .. "/cache"
    if lfs.attributes(d, "mode") ~= "directory" then lfs.mkdir(d) end
    d = d .. "/tapadura"
    if lfs.attributes(d, "mode") ~= "directory" then lfs.mkdir(d) end
    return d
end

--[[ The cache is big, so it is binary and written a while after the last change, never while the
    reader waits. Store.saveNow() is for sleep and exit. ]]
local Persist = require("persist")
local UIManager = require("ui/uimanager")
local bins = {}
function Store.bin(name)
    if not bins[name] then bins[name] = Persist:new{ path = Store.coversDir() .. "/" .. name .. ".bin", codec = "zstd" } end
    return bins[name]
end
function Store.loadBin(name)
    local b = Store.bin(name)
    if not b:exists() then return end
    local ok, t = pcall(b.load, b)
    return ok and type(t) == "table" and t or nil
end

local cache, dirty
local function theCache()
    if not cache then
        cache = Store.loadBin("hardcover")
        if not cache then
            local old = dir .. "/tapadura_cache.lua" -- up to 0.1.0
            cache = lfs.attributes(old, "size") and LuaSettings:open(old).data or {}
            if next(cache) then dirty = true; os.remove(old); os.remove(old .. ".old"); UIManager:scheduleIn(20, Store.saveNow) end
        end
    end
    return cache
end
function Store.cache(key, default)
    local v = theCache()[key]
    if v == nil then
        if type(default) == "table" then theCache()[key] = default end
        return default
    end
    return v
end
function Store.setCache(key, value, no_flush)
    theCache()[key] = value
    if no_flush then dirty = true else Store.flushCache() end
end
function Store.saveNow()
    UIManager:unschedule(Store.saveNow)
    if not dirty or not cache then return end
    dirty = false
    local ok, err = pcall(function() local b = Store.bin("hardcover"); return b:save(cache) end)
    if not ok then require("logger").warn("Tapadura: cache not saved:", err) end
end
function Store.flushCache()
    dirty = true
    UIManager:unschedule(Store.saveNow)
    UIManager:scheduleIn(6, Store.saveNow)
end

-- The token: typed in the app, else the plugin's own config file.
function Store.token()
    local t = Store.opt("token")
    if not t then
        local ok, conf = pcall(require, "tapadura_config")
        t = ok and type(conf) == "table" and conf.token or nil
    end
    if type(t) ~= "string" then return nil end
    t = t:gsub("^%s+", ""):gsub("%s+$", ""):gsub("^[Bb]earer%s+", "")
    if t == "" or t:find("%s") then return nil end
    return t
end

return Store
