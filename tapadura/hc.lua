--[[ Hardcover client.
    Every request runs in a child process and is polled from the UI loop: the screen never waits.
    One request at a time, paced by the limits Hardcover reports. It never turns Wi-Fi on. ]]
local NetworkMgr = require("ui/network/manager")
local UIManager = require("ui/uimanager")
local ffiutil = require("ffi/util")
local logger = require("logger")
local rapidjson = require("rapidjson")
local Store = require("tapadura/store")

local HC = {
    -- "unknown" | "ok" | "offline" | "no_token" | "bad_token" | "limited" | "error"
    status = "unknown",
    listeners = {},
}
local URL = "https://api.hardcover.app/v1/graphql"
local AGENT = "tapadura.koplugin/0.2 (KOReader plugin)"
local CONNECT, TOTAL = 10, 25
local waiting, busy, next_at = {}, false, 0

local function setStatus(s)
    if s == "ok" then Store.setCache("last_ok", os.time(), true) end
    if HC.status ~= s then
        HC.status = s
        for _, f in pairs(HC.listeners) do pcall(f, s) end
    end
end
HC.setStatus = setStatus

-- Is it worth trying now? Cheap: no request is made.
function HC.available()
    if not Store.token() then setStatus("no_token"); return false end
    local ok, on = pcall(NetworkMgr.isConnected, NetworkMgr)
    if ok and not on then HC.no_wifi = true; setStatus("offline"); return false end
    -- "offline" because a request failed stays until one works; trying again is allowed
    if HC.status == "no_token" or (HC.status == "offline" and HC.no_wifi) then HC.status = "unknown" end
    HC.no_wifi = nil
    return HC.status ~= "bad_token"
end

-- After the user types a new token or asks to retry
function HC.reset()
    HC.status = "unknown"
    next_at = 0
end

-- In the child: JSON to Lua without the nulls, packed in LuaJIT's own format. Unpacking that takes
-- the screen a fraction of what parsing the JSON would.
local function strip(t)
    for k, x in pairs(t) do
        if x == rapidjson.null then t[k] = nil elseif type(x) == "table" then strip(x) end
    end
    return t
end
local function pack(code, body)
    if code ~= 200 then return body:sub(1, 400) end
    local ok, js = pcall(rapidjson.decode, body)
    if not ok or type(js) ~= "table" then return "" end
    return require("string.buffer").encode({ data = type(js.data) == "table" and strip(js.data) or nil, err = js.data == nil and rapidjson.encode(js.errors or js.error or "?") or nil })
end

local function fetch(body, token)
    local http = require("socket.http")
    local ltn12 = require("ltn12")
    local socketutil = require("socketutil")
    local sink = {}
    socketutil:set_timeout(CONNECT, TOTAL)
    local _, code, headers = http.request{
        url = os.getenv("TAPADURA_API") or Store.opt("api_url") or URL,
        method = "POST",
        headers = {
            ["Content-Type"] = "application/json", ["Content-Length"] = tostring(#body),
            ["User-Agent"] = AGENT, ["Authorization"] = "Bearer " .. token,
        },
        source = ltn12.source.string(body),
        sink = socketutil.table_sink(sink),
    }
    socketutil:reset_timeout()
    headers = type(headers) == "table" and headers or {}
    return table.concat({ tostring(code), tostring(headers["x-ratelimit-remaining"] or ""), tostring(headers["retry-after"] or ""), "" }, "|") .. pack(code, table.concat(sink))
end

local pump

local function finish(req, data, err)
    busy = false
    local ok, e = pcall(req.done, data, err)
    if not ok then logger.warn("Tapadura: handler failed:", e) end
    UIManager:nextTick(pump)
end

local function answer(req, raw)
    local code, left, after, body = (raw or ""):match("^([^|]*)|([^|]*)|([^|]*)|(.*)$")
    local n = tonumber(code)
    left, after = tonumber(left), tonumber(after)
    next_at = os.time() + ((left and left <= 2) and 2 or 0)
    if not n then
        logger.info("Tapadura: no answer from Hardcover:", code or "child died")
        setStatus("offline")
        return finish(req, nil, "offline")
    elseif n == 401 then
        setStatus("bad_token")
        return finish(req, nil, "bad_token")
    elseif n == 429 then
        req.tries = (req.tries or 0) + 1
        next_at = os.time() + math.min(after or 20, 120)
        if req.tries <= 3 and (after or 0) <= 120 then -- wait and go on
            busy = false
            table.insert(waiting, 1, req)
            return UIManager:scheduleIn(1, pump)
        end
        setStatus("limited")
        return finish(req, nil, "limited")
    end
    local ok, js
    if n == 200 then ok, js = pcall(require("string.buffer").decode, body) end
    if n ~= 200 or not ok or type(js) ~= "table" then
        logger.warn("Tapadura: Hardcover answered", n, n ~= 200 and (body or ""):sub(1, 200) or "something unreadable")
        setStatus("error")
        return finish(req, nil, "error")
    end
    if type(js.data) ~= "table" then
        local m = js.err or "?"
        logger.warn("Tapadura: query refused:", tostring(m):sub(1, 300))
        if tostring(m):lower():find("jwt") or tostring(m):lower():find("invalid.token") then setStatus("bad_token") end
        return finish(req, nil, "refused")
    end
    setStatus("ok")
    finish(req, js.data)
end

pump = function()
    if busy or #waiting == 0 then return end
    local wait = next_at - os.time()
    if wait > 0 then
        UIManager:unschedule(pump)
        return UIManager:scheduleIn(wait, pump)
    end
    local req = table.remove(waiting, 1)
    busy = true
    if not HC.available() then return finish(req, nil, HC.status) end
    local body = rapidjson.encode({ query = req.query, variables = req.vars })
    local token = Store.token()
    local pid, fd = ffiutil.runInSubProcess(function(_, wfd)
        local ok, out = pcall(fetch, body, token)
        ffiutil.writeToFD(wfd, ok and out or ("crash|||" .. tostring(out)), true)
    end, true)
    if not pid then return finish(req, nil, "error") end
    local started, step = os.time(), 0.15
    local function poll()
        if ffiutil.getNonBlockingReadSize(fd) ~= 0 or ffiutil.isSubProcessDone(pid) then
            local raw = ffiutil.readAllFromFD(fd)
            local function reap()
                if not ffiutil.isSubProcessDone(pid) then UIManager:scheduleIn(2, reap) end
            end
            reap()
            return answer(req, raw)
        end
        if os.time() - started > TOTAL + 8 then -- stuck child: drop it
            ffiutil.terminateSubProcess(pid)
            UIManager:scheduleIn(3, function() ffiutil.isSubProcessDone(pid); ffiutil.readAllFromFD(fd) end)
            setStatus("offline")
            return finish(req, nil, "offline")
        end
        step = math.min(step * 1.3, 0.8)
        UIManager:scheduleIn(step, poll)
    end
    UIManager:scheduleIn(step, poll)
end

-- query(q, vars, done(data, err)[, first])
function HC.query(q, vars, done, first)
    local req = { query = q, vars = vars or rapidjson.object({}), done = done }
    if first then table.insert(waiting, 1, req) else waiting[#waiting + 1] = req end
    pump()
end

-- Drop what has not started (connection lost, screen closed)
function HC.dropPending()
    local w = waiting
    waiting = {}
    for _, r in ipairs(w) do pcall(r.done, nil, "dropped") end
end

function HC.busy() return busy or #waiting > 0 end

-- download(url, path, done(ok), after(file)): a cover, in a child process as well; after() runs there
function HC.download(url, path, done, after)
    local pid = ffiutil.runInSubProcess(function()
        local http, ltn12, socketutil = require("socket.http"), require("ltn12"), require("socketutil")
        local f = io.open(path .. ".tmp", "wb")
        if not f then return end
        socketutil:set_timeout(CONNECT, TOTAL)
        local _, code = http.request{ url = url, headers = { ["User-Agent"] = AGENT }, sink = ltn12.sink.file(f) }
        if code == 200 then
            if after then pcall(after, path .. ".tmp") end
            os.rename(path .. ".tmp", path)
        else os.remove(path .. ".tmp") end
    end)
    if not pid then return done(false) end
    local started = os.time()
    local function poll()
        if ffiutil.isSubProcessDone(pid) then
            return done(require("libs/libkoreader-lfs").attributes(path, "size") ~= nil)
        end
        if os.time() - started > TOTAL + 8 then ffiutil.terminateSubProcess(pid) end
        UIManager:scheduleIn(0.3, poll)
    end
    UIManager:scheduleIn(0.3, poll)
end

return HC
