local ENABLE_REMOTE_HISTORY = true

local VH = _G.WASOR
if not VH or not VH.State or VH.State.networkPaused ~= false then
    if type(_G.ChatHub_Cleanup) == "function" then pcall(_G.ChatHub_Cleanup) end
    return
end

if _G.ChatHub_Reloading then return end

if _G.ChatHub_Loaded or _G.ChatHub_Running or _G.ChatHub_Cleanup then
    _G.ChatHub_Reloading = true
    pcall(function()
        if _G.ChatHub_Cleanup then
            _G.ChatHub_Cleanup()
        end
    end)
    pcall(function()
        local CoreGui = game:GetService("CoreGui")
        local Players = game:GetService("Players")
        local lp = Players.LocalPlayer
        local old = CoreGui:FindFirstChild("ChatRoom") or (lp and lp:FindFirstChild("PlayerGui") and lp.PlayerGui:FindFirstChild("ChatRoom"))
        if old then old:Destroy() end
        local oldHud = CoreGui:FindFirstChild("SpectateHud") or (lp and lp:FindFirstChild("PlayerGui") and lp.PlayerGui:FindFirstChild("SpectateHud"))
        if oldHud then oldHud:Destroy() end
    end)
    _G.ChatHub_Loaded = nil
    _G.ChatHub_Running = nil
    _G.ChatHub_Reloading = nil
    print("[ChatHub] Existing session detected. Cleaned up and reloading...")
end

_G.ChatHub_Running = true

local chatRequest = (type(http) == "table" and http.request) or http_request
    or (type(syn) == "table" and syn.request) or request
if type(chatRequest) ~= "function" then
    _G.ChatHub_Running = false
    warn("Your executor does not support HTTP requests.")
    return
end

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local CoreGui = game:GetService("CoreGui")
local UserInputService = game:GetService("UserInputService")

local MarketplaceService = game:GetService("MarketplaceService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local LocalPlayer = Players.LocalPlayer

local HubTheme: {[string]: any} = {}

-- Explicit enrollment. Never embed a shared secret in a distributed script.
local WASOR_CHAT_V6 = ...
local Config = WASOR_CHAT_V6 or _G.WASOR_CHAT_CONFIG
if type(Config) ~= "table" or Config.consent ~= true or type(Config.url) ~= "string"
    or not Config.url:match("^https://[%w%.%-]+/?$") or type(Config.token) ~= "string"
    or (Config.room~=nil and (type(Config.room)~="string" or #Config.room<16 or #Config.room>80 or not Config.room:match("^[%w_%-]+$")))
    or #Config.token ~= 64 or not Config.token:match("^[a-f0-9]+$") then
    _G.ChatHub_Running = false
    warn("[ChatHub] Configure individual credentials and explicit consent before connecting.")
    return
end
local API_URL = Config.url:gsub("/$", "")
local TOKEN = Config.token

local JobId = game.JobId
local PlaceId = game.PlaceId
local Username = Config.hideName and Config.guestName or LocalPlayer.Name
local UserId = Config.guestId or LocalPlayer.UserId
local IsAdmin = false
local IsSubAdmin = false
local SelectedTarget = "none"

local lastChatTime = -math.huge
local running = true
local currentTab = "users"
local soundEnabled = true
local searchQuery = ""
local historyFilter = "ALL"
local currentHistorySubTab = "log"
local cachedUsersData = {}
local cachedAdminPool = {}
local cachedUserIds = {}
local cachedHistoryData = {}
local userExecutorsHistory = {}
local Net: {[string]: any} = {
    channels = {global={messages={}}, server={messages={}}},
    online={}, offline={}, frames={}, jobs={}, blocked={}, failures={}, untilTime=0,
    nextCount=0, nextHistory=0, offlineOffset=0, searchVersion=0,
}
function Net.spawn(fn)
    if not running then return end
    return task.spawn(function()
        local thread = coroutine.running()
        Net.jobs[thread] = true
        local ok = pcall(fn)
        Net.jobs[thread] = nil
        if not ok and running then warn("[ChatHub] Background task failed") end
    end)
end

-- WebSocket multiplexing, with HTTPS fallback. Never execute server responses.
Net.pending = {}
Net.sequence = 0
Net.wsRetry = 0
Net.wsDelay = 5
Net.chatDirty = true
function Net.dropSocket()
    local socket = Net.socket
    Net.socket = nil
    Net.wsReady = false
    Net.wsRetry = os.clock() + Net.wsDelay + math.random()
    Net.wsDelay = math.min(120, Net.wsDelay * 2)
    if socket then pcall(function() socket:Close() end) end
end
function Net.socketCall(data, authenticating)
    if not Net.socket or (not authenticating and not Net.wsReady) then return nil, "socket unavailable", true end
    Net.sequence += 1
    local id = tostring(Net.sequence)
    data.id = id
    local pending: {[string]: any} = {}
    Net.pending[id] = pending
    local socket = Net.socket
    local ok = pcall(function() socket:Send(HttpService:JSONEncode(data)) end)
    local deadline = os.clock() + 8
    while ok and running and socket == Net.socket and not pending.response and os.clock() < deadline do task.wait(0.05) end
    Net.pending[id] = nil
    data.id = nil
    if pending.response then
        local r = pending.response
        if r.error then if r.status==401 then Net.authRejected=true; Net.identityOK=false; IsAdmin=false; IsSubAdmin=false; if Net.connection then Net.connection("Reconnecting...") end end; return nil, tostring(r.error), false end
        if type(r.data) == "table" then return r.data end
    end
    if socket == Net.socket then Net.dropSocket() end
    return nil, "socket timeout", true
end
function Net.connectSocket()
    if Net.socket or Net.connecting or os.clock() < Net.wsRetry or Config.websocket == false then return end
    local api = WebSocket or (syn and syn.websocket)
    local connect = api and (api.connect or api.Connect)
    if type(connect) ~= "function" then Net.wsRetry = math.huge; return end
    Net.connecting = true
    local ok, socket = pcall(connect, API_URL:gsub("^https:", "wss:") .. "/ws")
    if not running then if ok and socket then pcall(function() socket:Close() end) end; Net.connecting=false; return end
    if not ok or not socket then Net.connecting=false; Net.dropSocket(); return end
    Net.socket = socket
    local bound = pcall(function()
        socket.OnMessage:Connect(function(raw)
            if not running or Net.socket ~= socket or type(raw) ~= "string" or #raw > 2000000 then return end
            local valid, response = pcall(HttpService.JSONDecode,HttpService,raw)
            if not valid or type(response) ~= "table" then return end
            if response.event == "chat_changed" then Net.chatDirty = true; return end
            local pending = Net.pending[tostring(response.id)]
            if pending then pending.response = response end
        end)
        socket.OnClose:Connect(function()
            if Net.socket == socket then Net.dropSocket() end
        end)
    end)
    if bound then
        local result = Net.socketCall({op="auth",token=TOKEN},true)
        if result and result.user and tonumber(result.user.user_id)==UserId and (Config.guestId or result.user.username==Username) then
            Net.wsReady=true; Net.wsDelay=5; Net.chatDirty=true
        else Net.dropSocket() end
    else Net.dropSocket() end
    Net.connecting=false
end
function Net.notifyAuthFailure()
    if running and VH == _G.WASOR and VH.onChatAuthFailed then
        VH.onChatAuthFailed(Net.onlineUsers)
    end
end
function Net.ensureAccess()
    if not Config.renew or (not Net.authRejected and Config.expiry>os.time()+300) then return true end
    if Net.renewing or Net.ended then return false end
    Net.renewing=true
    local value,_,code=Config.renew(Net.authRejected)
    Net.renewing=false
    if not running then return false end
    if not value then
        if code==401 then
            Net.ended=true
            task.defer(Net.notifyAuthFailure)
        end
        return false
    end
    if value.user_id~=UserId then return false end
    TOKEN,Config.expiry=value.access_token,value.access_expires_at
    Net.authRejected=false
    Net.dropSocket()
    Net.wsRetry=0
    Net.blocked={}
    return true
end
function Net.call(op, data)
    if not running or not Net.ensureAccess() then return nil,"closed" end
    local t=os.clock()
    if t < (Net.untilTime or 0) or t < (Net.blocked[op] or 0) then return nil,"retry later" end
    data=data or {}; data.op=op
    if Net.addActivity and (op=="hello" or op=="heartbeat" or op=="roster") then Net.addActivity(data) end
    if Net.wsReady and op ~= "delete" then
        local value,reason,transport=Net.socketCall(data)
        if value then return value end
        if not transport then
            Net.blocked[op]=os.clock()+5
            return nil,reason
        end
        -- Writes are never blindly replayed; explicit resend gets a new nonce.
        if op=="send" then return nil,"delivery uncertain; refresh before retrying" end
    end
    local ok,res=pcall(chatRequest,{Url=API_URL.."/rpc",Method="POST",Headers={
        ["User-Agent"]="WASOR-ChatHub/6.0",Authorization="Bearer "..TOKEN,["Content-Type"]="application/json"
    },Body=HttpService:JSONEncode(data),Timeout=12})
    local code=ok and type(res)=="table" and tonumber(res.StatusCode or res.Status or res.status_code or res.status)
    if code and code>=200 and code<300 then
        local valid,value=pcall(HttpService.JSONDecode,HttpService,res.Body or res.body or "")
        if valid and type(value)=="table" then Net.failures[op]=nil; Net.blocked[op]=nil; return value end
    end
    local n=math.min(6,(Net.failures[op] or 0)+1)
    Net.failures[op]=n
    local delay=math.min(300,4*2^(n-1))+math.random()
    if code==401 then Net.authRejected=true; Net.identityOK=false; IsAdmin=false; IsSubAdmin=false; if Net.connection then Net.connection("Reconnecting...") end end
    if code==401 or code==403 then delay=math.max(delay,60) end
    if code==429 then delay=math.max(delay,30); Net.untilTime=os.clock()+delay end
    Net.blocked[op]=os.clock()+delay
    return nil,code and ("HTTP "..code) or "transport failure"
end

function Net.channel()
    return Net.channels[currentTab]
end

local lastUsersSignature = ""
local pendingUsersRedraw = false
Net.listGeneration = 0

local spectatingPlayer = nil
local originalCameraSubject = nil

local gameName = "Place "..string.format("%.0f",PlaceId)
Net.gameResolved=false
local CUI: {[string]: any} = {
    BAO_URL = "https://media.discordapp.net/stickers/1499067663496777729.png",
    BAO_PATHS = { "WASOR_Assets/bao_sticker.png", "WASOR-main/WASOR_Assets/bao_sticker.png", "WASOR/WASOR_Assets/bao_sticker.png" },
    CARBON_URL = "https://i.imgur.com/y7SdbnI.png",
    CARBON_PATHS = { "WASOR/WASOR_Assets/carbon_bg.png", "WASOR-main/WASOR_Assets/carbon_bg.png", "WASOR_Assets/carbon_bg.png" },
    ICONS = {
        chat = "rbxassetid://7733993369",
        users = "rbxassetid://7743876054",
        globe = "rbxassetid://7733954760",
        clock = "rbxassetid://7733734848",
        sliders = "rbxassetid://7734058803",
        search = "rbxassetid://7734052925",
        trash = "rbxassetid://7743873772",
    },
    cache = {},
    scrollBars = {},
    carbonTargets = {},
    KNOWN_EXECUTORS = {
        { pattern = "potassium", official = "Potassium" },
        { pattern = "volt", official = "Volt" },
        { pattern = "wave", official = "Wave" },
        { pattern = "synapse", official = "SynapseZ" },
        { pattern = "solara", official = "Solara" },
        { pattern = "lucid", official = "Lucid" },
        { pattern = "lynx", official = "Lynx" },
        { pattern = "real", official = "Real" },
        { pattern = "madium", official = "Madium" },
        { pattern = "atomic", official = "Atomic" },
        { pattern = "isaeva", official = "Isaeva" },
        { pattern = "volcano", official = "Volcano" },
        { pattern = "athena", official = "Athena" },
        { pattern = "velocity", official = "Velocity" },
        { pattern = "sirhurt", official = "SirHurt" },
        { pattern = "xeno", official = "Xeno" },
        { pattern = "delta", official = "Delta" },
        { pattern = "codex", official = "Codex" },
        { pattern = "celery", official = "Celery" },
        { pattern = "fluxus", official = "Fluxus" },
        { pattern = "krnl", official = "KRNL" },
        { pattern = "electron", official = "Electron" },
        { pattern = "wearedevs", official = "WeAreDevs" },
        { pattern = "wrd", official = "WeAreDevs" }
    }
}

local function sanitizeExecutor(rawName, fallback)
    fallback = fallback or "Unknown"
    if not rawName or type(rawName) ~= "string" or rawName == "" then
        return fallback
    end

    local low = string.lower(rawName)
    if low=="participation" or low=="undisclosed" then return fallback end
    for _, item in ipairs(CUI.KNOWN_EXECUTORS) do
        if string.find(low, item.pattern, 1, true) then
            return item.official
        end
    end

    return fallback
end

local function trackUserExecutor(uname, execName)
    execName = sanitizeExecutor(execName)
    if not uname or uname == "" or not execName or execName == "" then return end
    if not userExecutorsHistory[uname] then
        userExecutorsHistory[uname] = {}
    end
    userExecutorsHistory[uname][execName] = (userExecutorsHistory[uname][execName] or 0) + 1
end

local function getUserExecutorsList(uname)
    local list = {}
    if userExecutorsHistory[uname] then
        for ex, cnt in pairs(userExecutorsHistory[uname]) do
            table.insert(list, { name = ex, count = cnt })
        end
        table.sort(list, function(a, b) return a.count > b.count end)
    end
    return list
end

local historySaveFile = "chatroom_exec_history.json"
local function loadLocalExecHistory()
    pcall(function()
        if isfile and readfile and isfile(historySaveFile) then
            local data = HttpService:JSONDecode(readfile(historySaveFile))
            if type(data) == "table" then
                for u, map in pairs(data) do
                    if type(map) == "table" then
                        userExecutorsHistory[u] = userExecutorsHistory[u] or {}
                        for ex, cnt in pairs(map) do
                            userExecutorsHistory[u][ex] = tonumber(cnt) or 1
                        end
                    end
                end
            end
        end
    end)
end

local function saveLocalExecHistory()
    pcall(function()
        if writefile then
            writefile(historySaveFile, HttpService:JSONEncode(userExecutorsHistory))
        end
    end)
end

local function getExecutor()
    local raw = nil
    if type(identifyexecutor) == "function" then
        local ok, res = pcall(identifyexecutor)
        if ok and res and type(res) == "string" and res ~= "" then
            raw = res
        end
    end
    if not raw and type(getexecutorname) == "function" then
        local ok, res = pcall(getexecutorname)
        if ok and res and type(res) == "string" and res ~= "" then
            raw = res
        end
    end
    if not raw and type(whoname) == "function" then
        local ok, res = pcall(whoname)
        if ok and res and type(res) == "string" and res ~= "" then
            raw = res
        end
    end

    if raw and type(raw) == "string" then
        local low = string.lower(raw)
        for _, item in ipairs(CUI.KNOWN_EXECUTORS) do
            if string.find(low, item.pattern, 1, true) then
                return item.official
            end
        end
    end

    local genv = (type(getgenv) == "function" and getgenv()) or _G
    if genv.volt or genv.VOLT or genv.Volt then return "Volt"
    elseif genv.potassium or genv.POTASSIUM or genv.Potassium then return "Potassium"
    elseif genv.wave or genv.WAVE or genv.Wave then return "Wave"
    elseif genv.SynapseZ or genv.synapsez or genv.Synapse_Z or genv.syn_z then return "SynapseZ"
    elseif genv.lucid or genv.LUCID or genv.Lucid then return "Lucid"
    elseif genv.lynx or genv.LYNX or genv.Lynx then return "Lynx"
    elseif genv.real or genv.REAL or genv.Real then return "Real"
    elseif genv.madium or genv.MADIUM or genv.Madium then return "Madium"
    elseif genv.atomic or genv.ATOMIC or genv.Atomic then return "Atomic"
    elseif genv.isaeva or genv.ISAEVA or genv.Isaeva then return "Isaeva"
    elseif genv.volcano or genv.VOLCANO or genv.Volcano then return "Volcano"
    elseif genv.athena or genv.ATHENA or genv.Athena then return "Athena"
    elseif genv.velocity or genv.VELOCITY or genv.Velocity then return "Velocity"
    elseif genv.SIRHURT_V4 or genv.sirhurt or genv.SirHurt then return "SirHurt"
    elseif genv.xeno or genv.XENO or genv.Xeno then return "Xeno"
    elseif genv.solara or genv.SOLARA or genv.Solara then return "Solara"
    elseif genv.delta or genv.DELTA then return "Delta"
    elseif genv.codex or genv.CODEX then return "Codex"
    elseif genv.celery or genv.CELERY then return "Celery"
    elseif genv.fluxus or genv.FLUXUS then return "Fluxus"
    end

    return "Unknown"
end
local myExecutor = getExecutor()
function Net.addActivity(data)
    if not Config.shareActivity or Config.shareActivity()~=true then Net.allowJoin=false;return end
    data.share_activity="v1"
    if myExecutor~="Unknown" and not (Config.hideExecutor and Config.hideExecutor()) then data.executor=myExecutor end
    if not Config.shareGame or Config.shareGame() then
        data.current_game=gameName
        if Net.allowJoin and Net.supportsJoin and JobId~="" then
            data.allow_join,data.job_id,data.place_id=true,JobId,PlaceId
        end
    else
        Net.allowJoin=false
    end
end
function Net.localDetails(user)
    if user.user_id==UserId then
        user.executor=myExecutor
        user.current_game=gameName
    elseif user.current_game=="Undisclosed" then
        user.current_game=nil
    end
    return user
end
loadLocalExecHistory()
trackUserExecutor(Username, myExecutor)
saveLocalExecHistory()

local function getExecutorBadgeColor(execName)
    local low = string.lower(tostring(execName or ""))
    local greenCol = (HubTheme and HubTheme.green) or Color3.fromRGB(46, 204, 113)

    if string.find(low, "potassium") then
        return greenCol
    elseif string.find(low, "volt") then
        return Color3.fromRGB(250, 204, 21)
    elseif string.find(low, "wave") then
        return Color3.fromRGB(14, 165, 233)
    elseif string.find(low, "synapse") then
        return Color3.fromRGB(249, 115, 22)
    elseif string.find(low, "solara") then
        return Color3.fromRGB(251, 191, 36)
    elseif string.find(low, "lucid") then
        return Color3.fromRGB(168, 85, 247)
    elseif string.find(low, "lynx") then
        return Color3.fromRGB(59, 130, 246)
    elseif string.find(low, "real") then
        return Color3.fromRGB(16, 185, 129)
    elseif string.find(low, "madium") then
        return Color3.fromRGB(236, 72, 153)
    elseif string.find(low, "atomic") then
        return Color3.fromRGB(132, 204, 22)
    elseif string.find(low, "isaeva") then
        return Color3.fromRGB(217, 70, 239)
    elseif string.find(low, "volcano") then
        return Color3.fromRGB(239, 68, 68)
    elseif string.find(low, "athena") then
        return Color3.fromRGB(6, 182, 212)
    elseif string.find(low, "velocity") then
        return Color3.fromRGB(245, 158, 11)
    elseif string.find(low, "sirhurt") then
        return Color3.fromRGB(190, 18, 60)
    elseif string.find(low, "xeno") then
        return Color3.fromRGB(147, 51, 234)
    elseif string.find(low, "delta") then
        return Color3.fromRGB(168, 85, 247)
    elseif string.find(low, "codex") then
        return Color3.fromRGB(236, 72, 153)
    elseif string.find(low, "celery") then
        return Color3.fromRGB(16, 185, 129)
    elseif string.find(low, "fluxus") then
        return Color3.fromRGB(6, 182, 212)
    elseif string.find(low, "wrd") or string.find(low, "wearedevs") then
        return Color3.fromRGB(239, 68, 68)
    end
    return Color3.fromRGB(110, 115, 125)
end


function CUI.getAsset(cacheKey, url, localPaths)
    if CUI.cache[cacheKey] then return CUI.cache[cacheKey] end
    local customAssetFn = getcustomasset or getsynasset or (syn and syn.cache_replace)
    if not customAssetFn then return nil end

    pcall(function()
        if makefolder and isfolder and not isfolder("WASOR_Assets") then
            makefolder("WASOR_Assets")
        end
    end)

    if isfile and type(localPaths) == "table" then
        for _, p in ipairs(localPaths) do
            if isfile(p) then
                local ok, asset = pcall(customAssetFn, p)
                if ok and asset then
                    CUI.cache[cacheKey] = asset
                    return asset
                end
            end
        end
    end

    local req = (syn and syn.request) or (http and http.request) or http_request or request
    local data = nil
    if req then
        local ok, res = pcall(req, { Url = url, Method = "GET", Headers = { ["User-Agent"] = "Mozilla/5.0" } })
        if ok and res and (res.StatusCode == 200 or res.Status == 200) and res.Body then
            data = res.Body
        end
    end
    if (not data or #data < 100) and game.HttpGet then
        local ok, res = pcall(function() return game:HttpGet(url) end)
        if ok and type(res) == "string" and #res > 100 then
            data = res
        end
    end

    if data and #data > 100 and writefile and type(localPaths) == "table" then
        local savePath = localPaths[#localPaths]
        pcall(writefile, savePath, data)
        if not isfile or isfile(savePath) then
            local ok, asset = pcall(customAssetFn, savePath)
            if ok and asset then
                CUI.cache[cacheKey] = asset
                return asset
            end
        end
    end

    return nil
end

CUI.assetQueue = {}
function CUI.requestAsset(key, url, paths, apply)
    if CUI.cache[key] then apply(CUI.cache[key]); return end
    local queue = CUI.assetQueue[key]
    if queue then table.insert(queue, apply); return end
    queue = {apply}
    CUI.assetQueue[key] = queue
    Net.spawn(function()
        task.wait()
        if not running then return end
        local ok, asset = pcall(CUI.getAsset, key, url, paths)
        CUI.assetQueue[key] = nil
        if not running or not ok or not asset then return end
        for _, callback in ipairs(queue) do pcall(callback, asset) end
    end)
end

function CUI.sticker(image, fallback)
    CUI.requestAsset("bao", CUI.BAO_URL, CUI.BAO_PATHS, function(asset)
        if image.Parent then
            image.Image = asset
            if fallback.Parent then fallback:Destroy() end
        end
    end)
end

local function parseIsoToUnix(iso)
    if type(iso) ~= "string" then return 0 end
    local date, zone = iso:match("^(%d%d%d%d%-%d%d%-%d%d[T ]%d%d:%d%d:%d%d)(.*)$")
    if not date then return 0 end
    zone = zone:gsub("^%.%d+", "")
    local delta = 0
    if zone ~= "" and zone ~= "Z" and zone ~= "z" then
        local sign,h,m = zone:match("^([+-])(%d%d):?(%d%d)$")
        local hours, minutes = tonumber(h), tonumber(m)
        if not sign or not hours or not minutes or hours > 23 or minutes > 59 then return 0 end
        delta = (sign=="-" and -1 or 1) * (hours*3600 + minutes*60)
    end
    local ok, value = pcall(DateTime.fromIsoDate, (date:gsub(" ", "T")).."Z")
    return ok and value and value.UnixTimestamp - delta or 0
end

local function formatIsoToTime(isoStr)
    if not isoStr or type(isoStr) ~= "string" then return "" end
    local unix = parseIsoToUnix(isoStr)
    if unix > 0 then
        local d = os.date("*t", unix)
        return string.format("%02d:%02d", d.hour, d.min)
    end
    local hour, min = isoStr:match("[T ](%d+):(%d+)")
    if hour and min then return hour .. ":" .. min end
    return ""
end

local function isUserOnline(isoStr)
    local userTime = parseIsoToUnix(isoStr)
    if userTime == 0 then return false end
    return math.abs(os.time() - userTime) <= 300
end

local deletedMessageIds = {}

local FilterWords: {string} = {
    "preto imundo", "preto fedorento", "negro imundo", "filho de macaco", "volta pra senzala", "macaco imundo",
    "filho da puta", "filha da puta", "filhos da puta", "filhas da puta", "filhodaputa", "filhadaputa",
    "vai tomar no seu cu", "vai tomar no cu", "tomar no seu cu", "tomar no cu", "vai se foder", "vai se fuder", "pau no cu",
    "motherfucker", "dickhead",
    "nigger", "niggers", "nigga", "niggas", "n1gger", "n1gga",
    "macaco", "macacos", "macaca", "macacas", "crioulo", "crioula", "crioulos",
    "chink", "gook", "kike", "wetback", "faggot", "faggots", "fag",
    "arrombado", "arrombada", "arrombados", "arrombadas",
    "desgraçado", "desgracado", "desgraçada", "desgracada",
    "vagabundo", "vagabunda", "vagabundos", "vagabundas",
    "vadia", "vadias", "piranha", "piranhas",
    "retardado", "retardada", "retarded", "retard",
    "buceta", "bucetas", "boceta",
    "caralho", "caralhos", "cacete",
    "viadinho", "viadão", "viadao", "traveco", "boiola", "viado", "bicha",
    "puta", "putas", "putaria",
    "merda", "merdas", "bosta", "bostas",
    "cuzão", "cuzao",
    "asshole", "bitch", "bitches", "fucking", "fucker", "fuck", "cunt", "stfu",
    "fdp", "vtnc", "vsf", "tmnc"
}

table.sort(FilterWords, function(a: string, b: string)
    return #a > #b
end)


local function filterProfanityAndSlurs(text: string): string
    if type(text) ~= "string" then return "" end
    local filtered: string = text
    for _, word in ipairs(FilterWords) do
        if #word>0 then
            local low = string.lower(filtered)
            local start = 1
            local parts = {}
            repeat
                local first, last = string.find(low, word, start, true)
                if not first or not last then break end
                table.insert(parts, filtered:sub(start, first-1))
                table.insert(parts, string.rep("*", #word))
                start = last+1
            until start>#low
            if start>1 then
                table.insert(parts, filtered:sub(start))
                filtered = table.concat(parts)
            end
        end
    end
    return filtered
end

local function sanitizeText(text)
    local clean = string.gsub(tostring(text or ""), "<[^>]*>", "")
    clean = filterProfanityAndSlurs(clean)
    if #clean > 1000 then clean = string.sub(clean, 1, 1000) end
    return clean
end

local function copyToClipboard(str)
    local fn = setclipboard or toclipboard or (Clipboard and Clipboard.set) or (syn and syn.write_clipboard)
    if fn then
        pcall(fn, tostring(str))
        return true
    end
    return false
end

local function playSound(soundId, volume)
    if not soundEnabled then return end
    Net.spawn(function()
        pcall(function()
            local s = Instance.new("Sound")
            s.SoundId = soundId
            s.Volume = volume or 0.4
            s.Parent = SoundService
            s:Play()
            s.Ended:Connect(function() s:Destroy() end)
            task.delay(3, function() if s and s.Parent then s:Destroy() end end)
        end)
    end)
end

Net.avatarPending={}
Net.avatarQueue={}
Net.avatarViews={}
function Net.cancelAvatar(view)
    local request=Net.avatarViews[view]
    if not request then return end
    Net.avatarViews[view]=nil
    request.batch[view]=nil
    request.connection:Disconnect()
end
function Net.clearAvatars()
    for view in pairs(Net.avatarViews) do Net.cancelAvatar(view) end
    table.clear(Net.avatarPending)
    table.clear(Net.avatarQueue)
    Net.avatarBusy=false
end
function Net.paintAvatar(view,id)
    local image=id and ("rbxthumb://type=AvatarHeadShot&id="..string.format("%.0f",id).."&w=150&h=150") or "rbxasset://textures/ui/GuiImagePlaceholder.png"
    if view.Image~=image then view.Image=image end
end
function Net.avatar(view,uid,name,profile)
    if not running then return end
    Net.cancelAvatar(view)
    if tonumber(uid)==UserId then Net.paintAvatar(view,LocalPlayer.UserId);return end
    if type(name)~="string" or name=="Unknown" or name:match("^Guest%d+$") or not name:match("^[%w_]+$") or #name>20 then Net.paintAvatar(view);return end
    local id=tonumber(profile)
    if not id or id<=0 then id=tonumber(cachedUserIds[name]) end
    if not id or id<=0 then
        local member=Players:FindFirstChild(name)
        if member and member:IsA("Player") then id=member.UserId end
    end
    if id and id>0 then cachedUserIds[name]=id;Net.paintAvatar(view,id);return end
    Net.paintAvatar(view)
    if not Net.avatarPending[name] then
        Net.avatarPending[name]={}
        table.insert(Net.avatarQueue,name)
    end
    local request={batch=Net.avatarPending[name]}
    Net.avatarViews[view]=request
    request.batch[view]=true
    request.connection=view.Destroying:Connect(function()
        if Net.avatarViews[view]==request then Net.cancelAvatar(view) end
    end)
    if Net.avatarBusy then return end
    Net.avatarBusy=true
    Net.spawn(function()
        local head=1
        while running and head<=#Net.avatarQueue do
            local key=Net.avatarQueue[head]
            head+=1
            local batch=Net.avatarPending[key]
            if next(batch) then task.wait(.15) end
            if not running then return end
            if next(batch) then
                local ok,result=pcall(function() return Players:GetUserIdFromNameAsync(key) end)
                if not running then return end
                local valid=ok and type(result)=="number" and result>0
                if valid then cachedUserIds[key]=result end
                for widget in pairs(batch) do
                    Net.cancelAvatar(widget)
                    if valid and widget.Parent then Net.paintAvatar(widget,result) end
                end
            end
            Net.avatarPending[key]=nil
        end
        table.clear(Net.avatarQueue)
        Net.avatarBusy=false
    end)
end

local function teleportToPlayerInServer(targetPlayer)
    if not targetPlayer or not targetPlayer.Character then return false end
    local targetHrp = targetPlayer.Character:FindFirstChild("HumanoidRootPart")
    local myChar = LocalPlayer.Character
    local myHrp = myChar and myChar:FindFirstChild("HumanoidRootPart")
    local myHum = myChar and myChar:FindFirstChildOfClass("Humanoid")
    if targetHrp and myHrp then
        if myHum then myHum.Sit = false end
        myHrp.CFrame = targetHrp.CFrame + Vector3.new(0, 3, 2)
        myHrp.AssemblyLinearVelocity = Vector3.zero
        return true
    end
    return false
end

local Camera = workspace.CurrentCamera
local function spectatePlayer(targetPlayer)
    if not targetPlayer or not targetPlayer.Character then return false end
    local hum = targetPlayer.Character:FindFirstChildOfClass("Humanoid")
    if hum then
        if not spectatingPlayer then
            originalCameraSubject = Camera.CameraSubject
        end
        spectatingPlayer = targetPlayer
        Camera.CameraSubject = hum
        return true
    end
    return false
end

local function stopSpectate()
    if spectatingPlayer then
        spectatingPlayer = nil
        local myChar = LocalPlayer.Character
        local myHum = myChar and myChar:FindFirstChildOfClass("Humanoid")
        Camera.CameraSubject = myHum or originalCameraSubject or Camera.CameraSubject
    end
end


do
    local isClassic = false
    if VH and VH.UI then
        if (VH.UI.themeColors and VH.UI.themeColors["Studio Classic"]) or (_G.WASOR_ScreenGui and _G.WASOR_ScreenGui:FindFirstChild("StudioTopRibbon")) then
            isClassic = true
        end
    end

    local wasorAccent1 = (VH and VH.State and VH.State.currentThemeColor)
        or (VH and VH.UI and VH.UI.themeColors and (VH.UI.themeColors["Red"] or VH.UI.themeColors["Galaxy"]))
        or Color3.fromRGB(218, 38, 38)
    local wasorAccent2 = (VH and VH.State and VH.State.currentThemeGradientColor) or wasorAccent1

    if isClassic then
        HubTheme = {
            isModern       = false,
            windowBg       = Color3.fromRGB(37, 37, 38),
            titleBg        = Color3.fromRGB(45, 45, 48),
            sidebarBg      = Color3.fromRGB(32, 32, 34),
            panelBg        = Color3.fromRGB(42, 42, 45),
            cardBg         = Color3.fromRGB(44, 44, 48),
            cardHover      = Color3.fromRGB(56, 56, 62),
            inputBg        = Color3.fromRGB(26, 26, 28),
            border         = Color3.fromRGB(20, 20, 22),
            borderSubtle   = Color3.fromRGB(55, 55, 58),
            text           = Color3.fromRGB(225, 225, 228),
            textMuted      = Color3.fromRGB(160, 160, 165),
            textDim        = Color3.fromRGB(115, 115, 120),
            accent         = wasorAccent1,
            accentGradient = wasorAccent2,
            accentHover    = Color3.fromRGB(28, 140, 224),
            green          = Color3.fromRGB(76, 175, 80),
            red            = Color3.fromRGB(215, 60, 60),
            yellow         = Color3.fromRGB(220, 170, 50),
            purple         = Color3.fromRGB(160, 120, 220),
            btnBg          = Color3.fromRGB(50, 50, 54),
            font           = Enum.Font.SourceSans,
            fontBold       = Enum.Font.SourceSansBold,
            fontSemibold   = Enum.Font.SourceSansSemibold,
            cornerRadius   = 0,
        }
    else
        HubTheme = {
            isModern       = true,
            windowBg       = Color3.fromRGB(7, 7, 10),
            titleBg        = Color3.fromRGB(10, 10, 14),
            sidebarBg      = Color3.fromRGB(7, 8, 12),
            panelBg        = Color3.fromRGB(10, 11, 16),
            cardBg         = Color3.fromRGB(15, 16, 22),
            cardHover      = Color3.fromRGB(24, 26, 36),
            inputBg        = Color3.fromRGB(9, 10, 14),
            border         = Color3.fromRGB(30, 32, 42),
            borderSubtle   = Color3.fromRGB(40, 42, 54),
            text           = Color3.fromRGB(240, 242, 248),
            textMuted      = Color3.fromRGB(160, 165, 178),
            textDim        = Color3.fromRGB(115, 120, 132),
            accent         = wasorAccent1,
            accentGradient = wasorAccent2,
            accentHover    = Color3.fromRGB(math.clamp(math.floor(wasorAccent1.R * 255 + 25), 0, 255), math.clamp(math.floor(wasorAccent1.G * 255 + 25), 0, 255), math.clamp(math.floor(wasorAccent1.B * 255 + 25), 0, 255)),
            green          = Color3.fromRGB(46, 204, 113),
            red            = Color3.fromRGB(218, 38, 38),
            yellow         = Color3.fromRGB(241, 196, 15),
            purple         = Color3.fromRGB(141, 47, 196),
            btnBg          = Color3.fromRGB(22, 24, 33),
            font           = Enum.Font.Gotham,
            fontBold       = Enum.Font.GothamBold,
            fontSemibold   = Enum.Font.GothamMedium,
            cornerRadius   = 6,
        }
    end
end

local Design = VH and VH.UI and VH.UI.Design
if Design then Design.palette(HubTheme) end

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "ChatRoom"
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.DisplayOrder = 999
pcall(function()
    ScreenGui.Parent = CoreGui
end)
if not ScreenGui.Parent then
    ScreenGui.Parent = LocalPlayer:WaitForChild("PlayerGui")
end

CUI.outlineLabels = {}
function CUI.refreshOutlines(settings)
    local mode = (settings and settings.UITextOutlineMode) or "Black Outline"
    if mode == CUI.lastOutline and mode ~= "Match Theme" and mode ~= "Match Menu Theme" then return end
    CUI.lastOutline = mode
    for label in pairs(CUI.outlineLabels) do
        if label.Parent then CUI.applyOutline(label) end
    end
end

function CUI.applyOutline(obj)
    if obj and (obj:IsA("TextLabel") or obj:IsA("TextButton")) then CUI.outlineLabels[obj] = true end
    if not obj or (not obj:IsA("TextLabel") and not obj:IsA("TextButton")) then return end
    local S = _G.WASOR and _G.WASOR.State and _G.WASOR.State.S
    local mode = (S and S.UITextOutlineMode) or "Black Outline"
    pcall(function()
        if mode == "None" or mode == "None (No Outline)" then
            obj.TextStrokeTransparency = 1
        elseif mode == "Match Theme" or mode == "Match Menu Theme" then
            obj.TextStrokeColor3 = (HubTheme and HubTheme.accent) or Color3.fromRGB(141, 47, 196)
            obj.TextStrokeTransparency = 0.42
        else
            obj.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
            obj.TextStrokeTransparency = 0.28
        end
    end)
end

for _, d in ipairs(ScreenGui:GetDescendants()) do CUI.applyOutline(d) end
ScreenGui.DescendantAdded:Connect(CUI.applyOutline)
ScreenGui.DescendantRemoving:Connect(function(obj) CUI.outlineLabels[obj] = nil end)
ScreenGui.Destroying:Connect(function() table.clear(CUI.outlineLabels) end)

function CUI.styleScrollBar(sf, thickness)
    if not sf then return end
    local baseT = thickness or 4
    sf.ScrollBarThickness = 0
    sf.TopImage = "rbxasset://textures/ui/Scroll/scroll-top.png"
    sf.MidImage = "rbxasset://textures/ui/Scroll/scroll-middle.png"
    sf.BottomImage = "rbxasset://textures/ui/Scroll/scroll-bottom.png"
    sf.ScrollBarImageColor3 = (HubTheme and HubTheme.accent) or Color3.fromRGB(141, 47, 196)
    sf.ScrollBarImageTransparency = 1
    sf.ScrollingEnabled = false
    pcall(function() sf.ElasticBehavior = Enum.ElasticBehavior.WhenScrollable end)

    local hovering = false
    local function syncBar()
        if not sf or not sf.Parent then return end
        local need = sf.AbsoluteCanvasSize.Y > (sf.AbsoluteWindowSize.Y + 4)
        sf.ScrollingEnabled = need
        sf.ScrollBarThickness = need and baseT or 0
        sf.ScrollBarImageTransparency = need and (hovering and 0.1 or 0.32) or 1
    end
    sf:GetPropertyChangedSignal("AbsoluteCanvasSize"):Connect(syncBar)
    sf:GetPropertyChangedSignal("AbsoluteWindowSize"):Connect(syncBar)
    sf.MouseEnter:Connect(function() hovering = true; syncBar() end)
    sf.MouseLeave:Connect(function() hovering = false; syncBar() end)
    table.insert(CUI.scrollBars, sf)
    task.defer(syncBar)
end

function CUI.attachCarbon(parent, yOffset, zIndex, imgTrans)
    if not parent then return nil end
    local img = Instance.new("ImageLabel")
    img.Name = "CarbonBg"
    img.Size = UDim2.new(1, 0, 1, -(yOffset or 0))
    img.Position = UDim2.new(0, 0, 0, yOffset or 0)
    img.BackgroundTransparency = 1
    img.BorderSizePixel = 0
    img.ScaleType = Enum.ScaleType.Crop
    img.ImageColor3 = Color3.fromRGB(255, 255, 255)
    img.ImageTransparency = imgTrans or 0.04
    img.ZIndex = zIndex or 1
    img.Visible = false
    img.Parent = parent
    table.insert(CUI.carbonTargets, img)
    CUI.requestAsset("carbon_bg", CUI.CARBON_URL, CUI.CARBON_PATHS, function(asset)
        if asset and img and img.Parent then
            img.Image = asset
            local S = _G.WASOR and _G.WASOR.State and _G.WASOR.State.S
            local isGlass = S and S.UITransparencyMode == "See-Through"
            img.Visible = (not S) or (S.PanelCarbonBg ~= false)
            img.ImageTransparency = isGlass and 0.24 or 0.03
        end
    end)
    return img
end

local SpectateHud = Instance.new("Frame")
SpectateHud.Name = "ChatRoomSpectateHud"
SpectateHud.Size = UDim2.new(0, 270, 0, 36)
SpectateHud.Position = UDim2.new(0.5, -135, 0, 15)
SpectateHud.BackgroundColor3 = HubTheme.titleBg
SpectateHud.BorderSizePixel = 0
SpectateHud.Visible = false
SpectateHud.Parent = ScreenGui
Instance.new("UICorner", SpectateHud).CornerRadius = UDim.new(0, 8)
do
    local s = Instance.new("UIStroke", SpectateHud)
    s.Color = HubTheme.accent
    s.Thickness = 1.5
end

local SpectateText = Instance.new("TextLabel")
SpectateText.Size = UDim2.new(1, -75, 1, 0)
SpectateText.Position = UDim2.new(0, 10, 0, 0)
SpectateText.BackgroundTransparency = 1
SpectateText.Text = "👁️ Spectating..."
SpectateText.TextColor3 = Color3.fromRGB(242, 243, 245)
SpectateText.Font = HubTheme.fontBold
SpectateText.TextSize = 12
SpectateText.TextXAlignment = Enum.TextXAlignment.Left
SpectateText.TextTruncate = Enum.TextTruncate.AtEnd
SpectateText.Parent = SpectateHud

local SpectateStopBtn = Instance.new("TextButton")
SpectateStopBtn.Size = UDim2.new(0, 60, 0, 24)
SpectateStopBtn.Position = UDim2.new(1, -68, 0, 6)
SpectateStopBtn.BackgroundColor3 = HubTheme.red
SpectateStopBtn.Text = "Stop X"
SpectateStopBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
SpectateStopBtn.Font = HubTheme.fontBold
SpectateStopBtn.TextSize = 11
SpectateStopBtn.Parent = SpectateHud
Instance.new("UICorner", SpectateStopBtn).CornerRadius = UDim.new(0, 4)

local WindowFrame = Instance.new("Frame")
WindowFrame.Name = "MainWindow"
WindowFrame.Size = UDim2.new(0, 780, 0, 500)
WindowFrame.Position = UDim2.new(0.5, -390, 0.5, -250)
WindowFrame.BackgroundColor3 = HubTheme.windowBg
WindowFrame.BorderSizePixel = 0
WindowFrame.ClipsDescendants = true
WindowFrame.Active = true
WindowFrame.Visible = VH.State.S.NetworkChat == true
local viewport=Instance.new("Frame")
viewport.BackgroundTransparency=1
viewport.Name="ChatViewport"
viewport.Size=UDim2.fromScale(1,1)
viewport.Parent=ScreenGui
local viewportScale=Instance.new("UIScale",viewport)
WindowFrame.Parent = viewport
function Net.fitWindow(position)
    local size=ScreenGui.AbsoluteSize
    if size.X<=0 or size.Y<=0 then return end
    local width,height=WindowFrame.Size.X.Offset,WindowFrame.Size.Y.Offset
    local scale=math.min(1,size.X/math.max(width,1),size.Y/math.max(height,500))
    viewportScale.Scale=scale
    local x,y=size.X/scale,size.Y/scale
    viewport.Size=UDim2.fromOffset(x,y)
    local pos=position or WindowFrame.Position
    WindowFrame.Position=UDim2.fromOffset(
        math.clamp(pos.X.Scale*x+pos.X.Offset,0,math.max(0,x-width)),
        math.clamp(pos.Y.Scale*y+pos.Y.Offset,0,math.max(0,y-height)))
end
ScreenGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() Net.fitWindow() end)
WindowFrame:GetPropertyChangedSignal("Size"):Connect(function() Net.fitWindow() end)
Net.fitWindow()
Instance.new("UICorner", WindowFrame).CornerRadius = UDim.new(0, 6)
do
    local s = Instance.new("UIStroke", WindowFrame)
    s.Color = HubTheme.border
    s.Thickness = 1.2
end
CUI.attachCarbon(WindowFrame, 28, 1, 0.03)

local animScale = Instance.new("UIScale")
animScale.Name = "AnimScale"
animScale.Parent = WindowFrame
local function motionEnabled()
    return not (VH and VH.State and VH.State.S and VH.State.S.UIAnimations == false)
end
if motionEnabled() then
    animScale.Scale = 0.96
    TweenService:Create(animScale, TweenInfo.new(0.22, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {Scale = 1}):Play()
end

local ResizeHandle = Instance.new("TextButton")
ResizeHandle.Name = "ResizeHandle"
ResizeHandle.Size = UDim2.new(0, 14, 0, 14)
ResizeHandle.Position = UDim2.new(1, -15, 1, -15)
ResizeHandle.BackgroundTransparency = 1
ResizeHandle.AutoButtonColor = false
ResizeHandle.Text = ""
ResizeHandle.ZIndex = 60
ResizeHandle.Parent = WindowFrame
for _, pt in ipairs({ {3,3},{5,5},{7,7}, {10,4},{10,7},{10,10}, {7,10},{4,10} }) do
    local sq = Instance.new("Frame")
    sq.Name = "ResizeDot"
    sq.Size = UDim2.new(0, 2, 0, 2)
    sq.Position = UDim2.new(0, pt[1], 0, pt[2])
    sq.BackgroundColor3 = Color3.fromRGB(120, 125, 134)
    sq.BackgroundTransparency = 0.2
    sq.BorderSizePixel = 0
    sq.ZIndex = 61
    sq.Parent = ResizeHandle
end

local TitleBar = Instance.new("Frame")
TitleBar.Name = "TitleBar"
TitleBar.Size = UDim2.new(1, 0, 0, 28)
TitleBar.BackgroundColor3 = HubTheme.titleBg
TitleBar.BorderSizePixel = 0
TitleBar.ZIndex = 3
TitleBar.ClipsDescendants = false
TitleBar.Parent = WindowFrame
if Design then Design.companion(WindowFrame, TitleBar, HubTheme, false) end
do
    local titleCorner = Instance.new("UICorner", TitleBar)
    titleCorner.CornerRadius = UDim.new(0, 6)
    local tg = Instance.new("UIGradient", TitleBar)
    tg.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(185, 190, 208))
    })
    tg.Rotation = 90

    local fillL = Instance.new("Frame")
    fillL.Name = "FillL"; fillL.Size = UDim2.new(0, 6, 0, 6); fillL.Position = UDim2.new(0, 0, 1, -6)
    fillL.BackgroundColor3 = HubTheme.titleBg; fillL.BorderSizePixel = 0; fillL.ZIndex = 1; fillL.Parent = TitleBar

    local fillR = Instance.new("Frame")
    fillR.Name = "FillR"; fillR.Size = UDim2.new(0, 6, 0, 6); fillR.Position = UDim2.new(1, -6, 1, -6)
    fillR.BackgroundColor3 = HubTheme.titleBg; fillR.BorderSizePixel = 0; fillR.ZIndex = 1; fillR.Parent = TitleBar
end

local OnlineCounterText = Instance.new("TextLabel")
do
    local icon = Instance.new("ImageLabel")
    icon.Size = UDim2.new(0, 14, 0, 14)
    icon.Position = UDim2.new(0, 10, 0.5, -7)
    icon.BackgroundTransparency = 1
    icon.Image = CUI.ICONS.chat
    icon.ScaleType = Enum.ScaleType.Fit
    icon.ImageColor3 = HubTheme.accent
    icon.ZIndex = 4
    icon.Parent = TitleBar

    local tt = Instance.new("TextLabel")
    tt.Size = UDim2.new(0, 210, 1, 0)
    tt.Position = UDim2.new(0, 30, 0, 0)
    tt.BackgroundTransparency = 1
    tt.Text = "WASOR Network Chat Hub v5.6"
    tt.TextColor3 = Color3.fromRGB(255, 255, 255)
    tt.Font = HubTheme.fontBold
    tt.TextSize = 11
    tt.TextXAlignment = Enum.TextXAlignment.Left
    tt.ZIndex = 4
    tt.Parent = TitleBar

    local pill = Instance.new("Frame")
    pill.Size = UDim2.new(0, 118, 0, 19)
    pill.Position = UDim2.new(0, 240, 0.5, -9.5)
    pill.BackgroundColor3 = Color3.fromRGB(16, 17, 24)
    pill.BackgroundTransparency = 0.2
    pill.BorderSizePixel = 0
    pill.ZIndex = 4
    pill.Parent = TitleBar
    Instance.new("UICorner", pill).CornerRadius = UDim.new(1, 0)
    local ps = Instance.new("UIStroke", pill)
    ps.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    ps.Color = Color3.fromRGB(36, 38, 48)
    ps.Thickness = 1

    OnlineCounterText.Size = UDim2.new(1, 0, 1, 0)
    OnlineCounterText.BackgroundTransparency = 1
    OnlineCounterText.Text = "Connecting..."
    OnlineCounterText.TextColor3 = Color3.fromRGB(140, 245, 170)
    OnlineCounterText.Font = HubTheme.fontBold
    OnlineCounterText.TextSize = 10
    OnlineCounterText.ZIndex = 5
    OnlineCounterText.Parent = pill
end

local SoundBtn = Instance.new("TextButton")
local MinBtn = Instance.new("TextButton")
local CloseBtn = Instance.new("TextButton")
do
    local c = Instance.new("Frame")
    c.Size = UDim2.new(0, 85, 1, 0)
    c.Position = UDim2.new(1, -90, 0, 0)
    c.BackgroundTransparency = 1
    c.ZIndex = 3
    c.Parent = TitleBar

    SoundBtn.Size = UDim2.new(0, 22, 0, 22)
    SoundBtn.Position = UDim2.new(0, 0, 0.5, -11)
    SoundBtn.BackgroundTransparency = 1
    SoundBtn.Text = "🔊"
    SoundBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    SoundBtn.Font = HubTheme.fontBold
    SoundBtn.TextSize = 12
    SoundBtn.ZIndex = 4
    SoundBtn.Parent = c

    MinBtn.Size = UDim2.new(0, 22, 0, 22)
    MinBtn.Position = UDim2.new(0, 28, 0.5, -11)
    MinBtn.BackgroundTransparency = 1
    MinBtn.Text = "-"
    MinBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    MinBtn.Font = HubTheme.fontBold
    MinBtn.TextSize = 13
    MinBtn.ZIndex = 4
    MinBtn.Parent = c
    Instance.new("UICorner", MinBtn).CornerRadius = UDim.new(0, 4)

    MinBtn.MouseEnter:Connect(function()
        MinBtn.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
        MinBtn.BackgroundTransparency = 0.6
    end)
    MinBtn.MouseLeave:Connect(function()
        MinBtn.BackgroundTransparency = 1
    end)

    CloseBtn.Size = UDim2.new(0, 22, 0, 22)
    CloseBtn.Position = UDim2.new(0, 56, 0.5, -11)
    CloseBtn.BackgroundTransparency = 1
    CloseBtn.Text = "X"
    CloseBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    CloseBtn.Font = HubTheme.fontBold
    CloseBtn.TextSize = 11
    CloseBtn.ZIndex = 4
    CloseBtn.Parent = c
    Instance.new("UICorner", CloseBtn).CornerRadius = UDim.new(0, 4)

    CloseBtn.MouseEnter:Connect(function()
        CloseBtn.BackgroundColor3 = HubTheme.red
        CloseBtn.BackgroundTransparency = 0
    end)
    CloseBtn.MouseLeave:Connect(function()
        CloseBtn.BackgroundTransparency = 1
    end)
end

local BodyFrame = Instance.new("Frame")
BodyFrame.Name = "BodyFrame"
BodyFrame.Size = UDim2.new(1, 0, 1, -28)
BodyFrame.Position = UDim2.new(0, 0, 0, 28)
BodyFrame.BackgroundTransparency = 1
BodyFrame.ZIndex = 2
BodyFrame.Parent = WindowFrame

local ToastLabel = Instance.new("TextLabel")
ToastLabel.Name = "ToastLabel"
ToastLabel.Size = UDim2.new(0, 340, 0, 32)
ToastLabel.Position = UDim2.new(0.5, -170, 1, -44)
ToastLabel.BackgroundColor3 = HubTheme.windowBg
ToastLabel.BorderSizePixel = 0
ToastLabel.Text = ""
ToastLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
ToastLabel.Font = HubTheme.fontBold
ToastLabel.TextSize = 12
ToastLabel.Visible = false
ToastLabel.ZIndex = 100
ToastLabel.Parent = WindowFrame
Instance.new("UICorner", ToastLabel).CornerRadius = UDim.new(0, 6)
do
    local s = Instance.new("UIStroke", ToastLabel)
    s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    s.Color = Color3.fromRGB(60, 63, 72)
    s.Thickness = 1
end

local function showToast(message, color)
    Net.spawn(function()
        ToastLabel.Text = message
        ToastLabel.TextColor3 = color or Color3.fromRGB(255, 255, 255)
        ToastLabel.Visible = true
        ToastLabel.BackgroundTransparency = 0.15
        ToastLabel.TextTransparency = 0
        task.wait(2.2)
        for i = 0, 1, 0.2 do
            ToastLabel.BackgroundTransparency = 0.15 + (i * 0.85)
            ToastLabel.TextTransparency = i
            task.wait(0.03)
        end
        ToastLabel.Visible = false
    end)
end

local Sidebar = Instance.new("Frame")
Sidebar.Name = "Sidebar"
Sidebar.Size = UDim2.new(0, 205, 1, 0)
Sidebar.BackgroundColor3 = HubTheme.sidebarBg
Sidebar.BackgroundTransparency = 0.36
Sidebar.BorderSizePixel = 0
Sidebar.Parent = BodyFrame

do
    local sdiv = Instance.new("Frame")
    sdiv.Size = UDim2.new(0, 1, 1, 0)
    sdiv.Position = UDim2.new(1, -1, 0, 0)
    sdiv.BackgroundColor3 = HubTheme.border
    sdiv.BackgroundTransparency = 0.25
    sdiv.BorderSizePixel = 0
    sdiv.Parent = Sidebar

    local c = Instance.new("TextLabel")
    c.Size = UDim2.new(1, -24, 0, 18)
    c.Position = UDim2.new(0, 12, 0, 10)
    c.BackgroundTransparency = 1
    c.Text = "COMMUNITY"
    c.TextColor3 = Color3.fromRGB(130, 136, 150)
    c.Font = HubTheme.fontBold
    c.TextSize = 10
    c.TextXAlignment = Enum.TextXAlignment.Left
    c.Parent = Sidebar
end

function CUI.decorateTab(btn, yPos, iconId, text, isVisible)
    btn.Size = UDim2.new(1, -16, 0, 32)
    btn.Position = UDim2.new(0, 8, 0, yPos)
    btn.BackgroundColor3 = HubTheme.cardHover
    btn.BackgroundTransparency = 1
    btn.BorderSizePixel = 0
    btn.AutoButtonColor = false
    btn.Text = ""
    btn.Visible = (isVisible ~= false)
    btn.Parent = Sidebar
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 5)

    local acc = Instance.new("Frame")
    acc.Name = "TabAccent"
    acc.Size = UDim2.new(0, 3, 0, 18)
    acc.Position = UDim2.new(0, 0, 0.5, -9)
    acc.BackgroundColor3 = HubTheme.accent
    acc.BorderSizePixel = 0
    acc.Visible = false
    acc.Parent = btn
    Instance.new("UICorner", acc).CornerRadius = UDim.new(1, 0)

    local ico = Instance.new("ImageLabel")
    ico.Name = "TabIcon"
    ico.Size = UDim2.new(0, 13, 0, 13)
    ico.Position = UDim2.new(0, 11, 0.5, -6.5)
    ico.BackgroundTransparency = 1
    ico.Image = iconId
    ico.ScaleType = Enum.ScaleType.Fit
    ico.ImageColor3 = Color3.fromRGB(148, 155, 168)
    ico.Parent = btn

    local lbl = Instance.new("TextLabel")
    lbl.Name = "TabLabel"
    lbl.Size = UDim2.new(1, -34, 1, 0)
    lbl.Position = UDim2.new(0, 30, 0, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text = text
    lbl.TextColor3 = Color3.fromRGB(148, 155, 168)
    lbl.Font = HubTheme.fontSemibold
    lbl.TextSize = 11.5
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.TextTruncate = Enum.TextTruncate.AtEnd
    lbl.Parent = btn
end

local ChannelUsers = Instance.new("TextButton")
CUI.decorateTab(ChannelUsers, 28, CUI.ICONS.users, "users-network", true)

local ChannelGlobalChat = Instance.new("TextButton")
CUI.decorateTab(ChannelGlobalChat, 64, CUI.ICONS.chat, "global-cross-chat", true)

local ChannelServerChat = Instance.new("TextButton")
CUI.decorateTab(ChannelServerChat, 100, CUI.ICONS.globe, "server-chat", true)

local ChannelHistory = Instance.new("TextButton")
CUI.decorateTab(ChannelHistory, 136, CUI.ICONS.clock, "executor-history", true)

local CatAdmin = Instance.new("TextLabel")
CatAdmin.Size = UDim2.new(1, -24, 0, 18)
CatAdmin.Position = UDim2.new(0, 12, 0, 176)
CatAdmin.BackgroundTransparency = 1
CatAdmin.Text = "ADMINISTRATION"
CatAdmin.TextColor3 = Color3.fromRGB(130, 136, 150)
CatAdmin.Font = HubTheme.fontBold
CatAdmin.TextSize = 10
CatAdmin.TextXAlignment = Enum.TextXAlignment.Left
CatAdmin.Visible = false
CatAdmin.Parent = Sidebar

local ChannelExecPanel = Instance.new("TextButton")
CUI.decorateTab(ChannelExecPanel, 196, CUI.ICONS.sliders, "executor-panel", false)
ChannelExecPanel.Visible, CatAdmin.Visible = false, false

do
    local bar = Instance.new("Frame")
    bar.Size = UDim2.new(1, 0, 0, 52)
    bar.Position = UDim2.new(0, 0, 1, -52)
    bar.BackgroundColor3 = HubTheme.inputBg
    bar.BackgroundTransparency = 0.30
    bar.BorderSizePixel = 0
    bar.Parent = Sidebar
    local barTop = Instance.new("Frame")
    barTop.Size = UDim2.new(1, 0, 0, 1); barTop.BackgroundColor3 = HubTheme.border
    barTop.BackgroundTransparency = 0.2; barTop.BorderSizePixel = 0; barTop.Parent = bar

    local av = Instance.new("ImageLabel")
    av.Size = UDim2.new(0, 34, 0, 34)
    av.Position = UDim2.new(0, 10, 0, 9)
    av.BackgroundColor3 = HubTheme.cardBg
    av.BorderSizePixel = 0
    Net.avatar(av, UserId, Username)
    av.Parent = bar
    Instance.new("UICorner", av).CornerRadius = UDim.new(1, 0)

    local dot = Instance.new("Frame")
    dot.Size = UDim2.new(0, 10, 0, 10)
    dot.Position = UDim2.new(1, -9, 1, -9)
    Net.statusDot=dot
    dot.BackgroundColor3 = Color3.fromRGB(149,155,171)
    dot.BorderSizePixel = 0
    dot.Parent = av
    Instance.new("UICorner", dot).CornerRadius = UDim.new(1, 0)

    local nameBox = Instance.new("Frame")
    nameBox.Size = UDim2.new(1, -56, 0, 18)
    nameBox.Position = UDim2.new(0, 50, 0, 8)
    nameBox.BackgroundTransparency = 1
    nameBox.Parent = bar

    local layout = Instance.new("UIListLayout", nameBox)
    layout.FillDirection = Enum.FillDirection.Horizontal
    layout.VerticalAlignment = Enum.VerticalAlignment.Center
    layout.Padding = UDim.new(0, 5)

    local nl = Instance.new("TextLabel")
    nl.Size = UDim2.new(0, 0, 1, 0)
    nl.AutomaticSize = Enum.AutomaticSize.X
    nl.BackgroundTransparency = 1
    nl.Text = Username
    nl.TextColor3 = Color3.fromRGB(242, 243, 245)
    nl.Font = HubTheme.fontBold
    nl.TextSize = 12
    nl.TextXAlignment = Enum.TextXAlignment.Left
    nl.Parent = nameBox

    local badge = Instance.new("Frame")
    badge.Size = UDim2.new(0, 0, 0, 16)
    badge.AutomaticSize = Enum.AutomaticSize.X
    badge.BackgroundColor3 = getExecutorBadgeColor(myExecutor)
    badge.BorderSizePixel = 0
    badge.Parent = nameBox
    Instance.new("UICorner", badge).CornerRadius = UDim.new(0, 4)

    local badgeTxt = Instance.new("TextLabel")
    badgeTxt.Size = UDim2.new(0, 0, 1, 0)
    badgeTxt.AutomaticSize = Enum.AutomaticSize.X
    badgeTxt.BackgroundTransparency = 1
    badgeTxt.Font = HubTheme.fontBold
    badgeTxt.TextSize = 9
    badgeTxt.TextColor3 = Color3.fromRGB(255, 255, 255)
    badgeTxt.Text = " ⚙️ " .. myExecutor .. " "
    badgeTxt.Parent = badge

    local sub = Instance.new("TextLabel")
    sub.Size = UDim2.new(1, -56, 0, 16)
    sub.Position = UDim2.new(0, 50, 0, 27)
    sub.BackgroundTransparency = 1
    sub.Text = "Connecting..."
    Net.localSubtitle=sub
    sub.TextColor3 = Color3.fromRGB(148, 155, 164)
    sub.Font = HubTheme.font
    sub.TextSize = 10
    sub.TextXAlignment = Enum.TextXAlignment.Left
    sub.TextTruncate = Enum.TextTruncate.AtEnd
    sub.Parent = bar
end

function Net.connection(state)
    Net.status=state
    local ready=state=="Online" and Net.identityOK
    local color=ready and HubTheme.green or Color3.fromRGB(177,181,199)
    Net.statusDot.BackgroundColor3=color
    Net.localSubtitle.Text=ready and ("Online • "..gameName) or state
    OnlineCounterText.TextColor3=ready and Color3.fromRGB(140,245,170) or color
    if not ready then OnlineCounterText.Text=state
    elseif not Net.rosterVersion then OnlineCounterText.Text="Syncing..." end
end
Net.connection("Connecting...")

local ViewContainer = Instance.new("Frame")
ViewContainer.Size = UDim2.new(1, -205, 1, 0)
ViewContainer.Position = UDim2.new(0, 205, 0, 0)
ViewContainer.BackgroundTransparency = 1
ViewContainer.Parent = BodyFrame

local UsersView = Instance.new("Frame")
UsersView.Size = UDim2.new(1, -20, 1, -16)
UsersView.Position = UDim2.new(0, 10, 0, 8)
UsersView.BackgroundTransparency = 1
UsersView.Parent = ViewContainer

local SearchBox = Instance.new("TextBox")
local SearchClearBtn = Instance.new("TextButton")
do
    local c = Instance.new("Frame")
    c.Size = UDim2.new(1, 0, 0, 32)
    c.BackgroundColor3 = Color3.fromRGB(13, 14, 20)
    c.BackgroundTransparency = 0.22
    c.BorderSizePixel = 0
    c.Parent = UsersView
    Instance.new("UICorner", c).CornerRadius = UDim.new(0, 6)
    local s = Instance.new("UIStroke", c)
    s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    s.Color = Color3.fromRGB(36, 38, 50)
    s.Thickness = 1

    local icon = Instance.new("ImageLabel")
    icon.Size = UDim2.new(0, 13, 0, 13)
    icon.Position = UDim2.new(0, 9, 0.5, -6.5)
    icon.BackgroundTransparency = 1
    icon.Image = CUI.ICONS.search
    icon.ScaleType = Enum.ScaleType.Fit
    icon.ImageColor3 = Color3.fromRGB(145, 152, 168)
    icon.Parent = c

    SearchBox.Size = UDim2.new(1, -62, 1, 0)
    SearchBox.Position = UDim2.new(0, 30, 0, 0)
    SearchBox.BackgroundTransparency = 1
    SearchBox.PlaceholderText = "Search network users or games in real-time..."
    SearchBox.PlaceholderColor3 = Color3.fromRGB(120, 125, 134)
    SearchBox.TextColor3 = Color3.fromRGB(242, 243, 245)
    SearchBox.Font = HubTheme.font
    SearchBox.TextSize = 12
    SearchBox.TextXAlignment = Enum.TextXAlignment.Left
    SearchBox.ClearTextOnFocus = true
    SearchBox.Text = ""
    SearchBox.Parent = c

    SearchClearBtn.Size = UDim2.new(0, 24, 0, 24)
    SearchClearBtn.Position = UDim2.new(1, -28, 0.5, -12)
    SearchClearBtn.BackgroundTransparency = 1
    SearchClearBtn.Text = "X"
    SearchClearBtn.TextColor3 = Color3.fromRGB(148, 155, 164)
    SearchClearBtn.Font = HubTheme.fontBold
    SearchClearBtn.TextSize = 12
    SearchClearBtn.Parent = c
end

function Net.installArchive()
    if Net.archiveInstalled then return end
    Net.archiveInstalled=true
    local function make(kind,parent,x,y,width,height,text)
        local obj=Instance.new(kind)
        obj.Size=UDim2.new(width<=0 and 1 or 0,width,height<=0 and 1 or 0,height)
        obj.Position=UDim2.new(x<0 and 1 or 0,x,y<0 and 1 or 0,y)
        obj.BorderSizePixel=0
        obj.BackgroundColor3=Color3.fromRGB(29,31,42)
        if text then
            obj.Font=HubTheme.fontSemibold
            obj.TextSize=12
            obj.TextColor3=Color3.fromRGB(228,231,245)
            obj.Text=text
            obj.TextTruncate=Enum.TextTruncate.AtEnd
        end
        obj.ZIndex=parent.ZIndex+1
        obj.Parent=parent
        return obj
    end
    SearchBox.Parent.Size=UDim2.new(1,-105,0,32)
    SearchBox.PlaceholderText="Search users..."
    local launch=make("TextButton",UsersView,-100,0,100,32,"Legacy users")
    launch.TextColor3=HubTheme.accent or Color3.fromRGB(188,178,255)
    local frame=make("Frame",UsersView,0,0,0,0)
    frame.Active=true
    frame.Visible=false
    frame.ZIndex=30
    frame.BackgroundColor3=Color3.fromRGB(11,12,18)
    local field=make("TextBox",frame,6,6,-130,30,"")
    field.PlaceholderText="Search legacy users"
    field.ClearTextOnFocus=false
    local search=make("TextButton",frame,-118,6,70,30,"Search")
    local exit=make("TextButton",frame,-42,6,36,30,"X")
    local scroll=make("ScrollingFrame",frame,6,42,-12,-84)
    scroll.ScrollBarThickness=4
    scroll.BackgroundTransparency=1
    local prev=make("TextButton",frame,6,-36,54,30,"Prev")
    local nextPage=make("TextButton",frame,-60,-36,54,30,"Next")
    local status=make("TextLabel",frame,64,-36,-128,30,"")
    status.BackgroundTransparency=1
    local page,total,query,loading=0,0,"",false
    local function loadPage(index,q)
        if loading or index<0 then return end
        q=q:match("^%s*@?([%w_]*)%s*$")
        if not q or #q>32 then status.Text="Enter a Roblox username";return end
        loading=true
        status.Text="Loading archive..."
        Net.spawn(function()
            local success,data,reason=pcall(Net.call,"legacy_directory",{q=q,page=index})
            loading=false
            if not running or not frame.Visible then return end
            if not success or type(data)~="table" or type(data.rows)~="table" or type(data.total)~="number" then
                status.Text=reason=="HTTP 429" and "Wait a minute and retry" or "Archive unavailable. Retry search."
                return
            end
            page,total,query=index,data.total,q
            scroll:ClearAllChildren()
            scroll.CanvasPosition=Vector2.zero
            scroll.CanvasSize=UDim2.fromOffset(0,#data.rows*28)
            status.Text=string.format("%d users   /   %d of %d",total,page+1,math.max(1,math.ceil(total/50)))
            for i,row in ipairs(data.rows) do
                local line=make("TextLabel",scroll,0,(i-1)*28,-6,27,"   @"..row.username)
                line.TextXAlignment=Enum.TextXAlignment.Left
                line.BackgroundTransparency=i%2==0 and .65 or .35
                local date=make("TextLabel",line,-103,0,100,27,tostring(row.last_seen or ""):sub(1,10))
                date.BackgroundTransparency=1
                date.TextColor3=Color3.fromRGB(154,161,182)
            end
        end)
    end
    launch.Activated:Connect(function() frame.Visible=true;loadPage(0,field.Text) end)
    exit.Activated:Connect(function() frame.Visible=false;scroll:ClearAllChildren() end)
    search.Activated:Connect(function() loadPage(0,field.Text) end)
    field.FocusLost:Connect(function(enter) if enter then loadPage(0,field.Text) end end)
    prev.Activated:Connect(function() loadPage(page-1,query) end)
    nextPage.Activated:Connect(function() if (page+1)*50<total then loadPage(page+1,query) end end)
end

local UsersScroller = Instance.new("ScrollingFrame")
UsersScroller.Size = UDim2.new(1, 0, 1, -40)
UsersScroller.Position = UDim2.new(0, 0, 0, 40)
UsersScroller.BackgroundTransparency = 1
UsersScroller.BorderSizePixel = 0
UsersScroller.Parent = UsersView
CUI.styleScrollBar(UsersScroller, 4)

do
    local layout = Instance.new("UIListLayout", UsersScroller)
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Padding = UDim.new(0, 4)
    layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
        UsersScroller.CanvasSize = UDim2.new(0, 0, 0, layout.AbsoluteContentSize.Y + 14)
    end)
end

local ChatView = Instance.new("Frame")
ChatView.Size = UDim2.new(1, -20, 1, -16)
ChatView.Position = UDim2.new(0, 10, 0, 8)
ChatView.BackgroundTransparency = 1
ChatView.Visible = false
ChatView.Parent = ViewContainer

local ChatChannelTitle = Instance.new("TextLabel")
local ChatChannelDesc = Instance.new("TextLabel")
do
    local h = Instance.new("Frame")
    h.Size = UDim2.new(1, 0, 0, 28)
    h.BackgroundTransparency = 1
    h.Parent = ChatView

    ChatChannelTitle.Size = UDim2.new(0.5, 0, 1, 0)
    ChatChannelTitle.BackgroundTransparency = 1
    ChatChannelTitle.Text = "💬 # global-cross-chat"
    ChatChannelTitle.TextColor3 = Color3.fromRGB(242, 243, 245)
    ChatChannelTitle.Font = HubTheme.fontBold
    ChatChannelTitle.TextSize = 13
    ChatChannelTitle.TextXAlignment = Enum.TextXAlignment.Left
    ChatChannelTitle.Parent = h

    ChatChannelDesc.Size = UDim2.new(0.5, -90, 1, 0)
    ChatChannelDesc.Position = UDim2.new(0.5, 0, 0, 0)
    ChatChannelDesc.BackgroundTransparency = 1
    ChatChannelDesc.Text = "Cross-game network communication"
    ChatChannelDesc.TextColor3 = Color3.fromRGB(120, 125, 134)
    ChatChannelDesc.Font = HubTheme.font
    ChatChannelDesc.TextSize = 11
    ChatChannelDesc.TextXAlignment = Enum.TextXAlignment.Right
    ChatChannelDesc.Parent = h

    local ClearAllBtn = Instance.new("TextButton")
    ClearAllBtn.Size = UDim2.new(0, 80, 0, 20)
    ClearAllBtn.Position = UDim2.new(1, -80, 0, 4)
    ClearAllBtn.BackgroundColor3 = Color3.fromRGB(36, 20, 26)
    ClearAllBtn.BackgroundTransparency = 0.16
    ClearAllBtn.BorderSizePixel = 0
    ClearAllBtn.Font = HubTheme.fontBold
    ClearAllBtn.Text = "    Clear view"
    ClearAllBtn.TextColor3 = Color3.fromRGB(240, 108, 118)
    ClearAllBtn.TextSize = 10.5
    ClearAllBtn.Parent = h
    local clrIcon = Instance.new("ImageLabel")
    clrIcon.Size = UDim2.new(0, 11, 0, 11); clrIcon.Position = UDim2.new(0, 10, 0.5, -5.5)
    clrIcon.BackgroundTransparency = 1; clrIcon.Image = CUI.ICONS.trash
    clrIcon.ScaleType = Enum.ScaleType.Fit; clrIcon.ImageColor3 = Color3.fromRGB(240, 108, 118)
    clrIcon.Parent = ClearAllBtn
    Instance.new("UICorner", ClearAllBtn).CornerRadius = UDim.new(0, 4)
    local cStroke = Instance.new("UIStroke", ClearAllBtn)
    cStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    cStroke.Color = Color3.fromRGB(70, 32, 40)
    cStroke.Thickness = 1

    ClearAllBtn.MouseEnter:Connect(function()
        ClearAllBtn.BackgroundColor3 = Color3.fromRGB(205, 42, 48)
        ClearAllBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
        clrIcon.ImageColor3 = Color3.fromRGB(255, 255, 255)
    end)
    ClearAllBtn.MouseLeave:Connect(function()
        ClearAllBtn.BackgroundColor3 = Color3.fromRGB(36, 20, 26)
        ClearAllBtn.TextColor3 = Color3.fromRGB(240, 108, 118)
        clrIcon.ImageColor3 = Color3.fromRGB(240, 108, 118)
    end)

    ClearAllBtn.MouseButton1Click:Connect(function()
        local channel=Net.channel()
        if not channel then return end
        for _,message in ipairs(channel.messages) do deletedMessageIds[tostring(message.id)]=true end
        table.clear(channel.messages)
        for _,frame in pairs(Net.frames) do frame:Destroy() end
        table.clear(Net.frames)
        Net.scroller.CanvasSize = UDim2.fromOffset(0,0)
        showToast("View cleared on this device only", HubTheme.accent)
    end)
end

local ChatScrolling = Instance.new("ScrollingFrame")
Net.scroller = ChatScrolling
ChatScrolling.Size = UDim2.new(1, 0, 1, -96)
ChatScrolling.Position = UDim2.new(0, 0, 0, 30)
ChatScrolling.BackgroundTransparency = 1
ChatScrolling.BorderSizePixel = 0
ChatScrolling.ClipsDescendants = true
ChatScrolling.Parent = ChatView
CUI.styleScrollBar(ChatScrolling, 4)

do
    local layout = Instance.new("UIListLayout", ChatScrolling)
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Padding = UDim.new(0, 4)
    layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
        ChatScrolling.CanvasSize = UDim2.new(0, 0, 0, layout.AbsoluteContentSize.Y + 8)
        ChatScrolling.CanvasPosition = Vector2.new(0, math.max(0, ChatScrolling.CanvasSize.Y.Offset - ChatScrolling.AbsoluteSize.Y))
    end)
end

local TextBox = Instance.new("TextBox")
local SendBtn = Instance.new("TextButton")
local sendChatMessage: (string) -> ()
local handleSendMessage: () -> ()

local activeReply = nil
local ReplyPreviewBar = nil
local ReplyPreviewText = nil
local replyAccentBar = nil

local function cancelReplying()
    activeReply = nil
    if ReplyPreviewBar then
        ReplyPreviewBar.Visible = false
    end
    if ChatScrolling then
        ChatScrolling.Size = UDim2.new(1, 0, 1, -96)
    end
end

local function setReplyingTo(targetUser, originalMsg)
    local cleanSnippet = string.gsub(tostring(originalMsg or ""), "<[^>]*>", "")
    cleanSnippet = string.gsub(cleanSnippet, "%[reply:@[^:]+:.-%]", "")
    cleanSnippet = string.gsub(cleanSnippet, "%[sticker:bao%]", "🥟 [Bao Sticker]")
    cleanSnippet = string.gsub(cleanSnippet, "[\r\n%c]", " ")
    cleanSnippet = string.gsub(cleanSnippet, "%]", "")
    cleanSnippet = string.gsub(cleanSnippet, "%[", "")
    cleanSnippet = string.match(cleanSnippet, "^%s*(.-)%s*$") or cleanSnippet
    if #cleanSnippet > 38 then
        cleanSnippet = string.sub(cleanSnippet, 1, 35) .. "..."
    end
    if cleanSnippet == "" then
        cleanSnippet = "Message"
    end

    activeReply = {
        username = targetUser,
        snippet = cleanSnippet
    }

    if ReplyPreviewBar and ReplyPreviewText then
        local accentCol = (HubTheme and HubTheme.accent) or Color3.fromRGB(0, 168, 255)
        local accentHex = string.format("#%02X%02X%02X",
            math.floor(accentCol.R * 255),
            math.floor(accentCol.G * 255),
            math.floor(accentCol.B * 255)
        )
        ReplyPreviewText.Text = string.format('Replying to <b><font color="%s">@%s</font></b>: <font color="#9aa0a6">"%s"</font>', accentHex, targetUser, cleanSnippet)
        ReplyPreviewBar.Visible = true
        if replyAccentBar then
            replyAccentBar.BackgroundColor3 = accentCol
        end
        if ChatScrolling then
            ChatScrolling.Size = UDim2.new(1, 0, 1, -122)
            ChatScrolling.CanvasPosition = Vector2.new(0, math.max(0, ChatScrolling.CanvasSize.Y.Offset - ChatScrolling.AbsoluteSize.Y))
        end
    end

    TextBox:CaptureFocus()
    pcall(function()
        TextBox.CursorPosition = #TextBox.Text + 1
    end)
    showToast("Replying to @" .. targetUser, HubTheme.accent)
end
do
    local bar = Instance.new("ScrollingFrame")
    bar.Size = UDim2.new(1, 0, 0, 24)
    bar.Position = UDim2.new(0, 0, 1, -62)
    bar.BackgroundTransparency = 1
    bar.BorderSizePixel = 0
    bar.ScrollBarThickness = 0
    bar.CanvasSize = UDim2.new(0, 480, 0, 0)
    bar.ScrollingDirection = Enum.ScrollingDirection.X
    bar.Parent = ChatView

    local layout = Instance.new("UIListLayout", bar)
    layout.FillDirection = Enum.FillDirection.Horizontal
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Padding = UDim.new(0, 4)

    local baoBarBtn = Instance.new("ImageButton")
    baoBarBtn.Size = UDim2.new(0, 28, 0, 22)
    baoBarBtn.BackgroundColor3 = HubTheme.cardBg
    baoBarBtn.BorderSizePixel = 0
    baoBarBtn.AutoButtonColor = true
    baoBarBtn.Parent = bar
    Instance.new("UICorner", baoBarBtn).CornerRadius = UDim.new(0, 4)
    local baoBStroke = Instance.new("UIStroke", baoBarBtn)
    baoBStroke.Color = Color3.fromRGB(50, 50, 60)
    baoBStroke.Thickness = 1

    local baoBarLbl = Instance.new("TextLabel", baoBarBtn)
    baoBarLbl.Size = UDim2.new(1, 0, 1, 0)
    baoBarLbl.BackgroundTransparency = 1
    baoBarLbl.Text = "🥟"
    baoBarLbl.TextSize = 14
    CUI.sticker(baoBarBtn, baoBarLbl)

    baoBarBtn.MouseEnter:Connect(function()
        baoBStroke.Color = HubTheme.accent
        baoBarBtn.BackgroundColor3 = HubTheme.cardHover or Color3.fromRGB(40, 40, 50)
    end)
    baoBarBtn.MouseLeave:Connect(function()
        baoBStroke.Color = Color3.fromRGB(50, 50, 60)
        baoBarBtn.BackgroundColor3 = HubTheme.cardBg
    end)

    baoBarBtn.MouseButton1Click:Connect(function()
        if TextBox.Text == "" then
            sendChatMessage("[sticker:bao]")
        else
            TextBox.Text = TextBox.Text .. "[sticker:bao] "
            TextBox:CaptureFocus()
            pcall(function() TextBox.CursorPosition = #TextBox.Text + 1 end)
        end
    end)

    local emojis = {"😀", "😂", "🔥", "❤️", "💀", "👑", "🚀", "👍", "🎮", "⚡", "👋", "🎉", "✨", "👀", "💯"}
    for _, em in ipairs(emojis) do
        local emBtn = Instance.new("TextButton")
        emBtn.Size = UDim2.new(0, 26, 0, 22)
        emBtn.BackgroundColor3 = HubTheme.cardBg
        emBtn.Text = em
        emBtn.TextSize = 12
        emBtn.Parent = bar
        Instance.new("UICorner", emBtn).CornerRadius = UDim.new(0, 4)
        emBtn.MouseButton1Click:Connect(function()
            TextBox.Text = TextBox.Text .. em .. " "
            TextBox:CaptureFocus()
        end)
    end

    local inputC = Instance.new("Frame")
    inputC.Size = UDim2.new(1, 0, 0, 34)
    inputC.Position = UDim2.new(0, 0, 1, -34)
    inputC.BackgroundTransparency = 1
    inputC.Parent = ChatView

    TextBox.Size = UDim2.new(1, -86, 1, 0)
    TextBox.Position = UDim2.new(0, 0, 0, 0)
    TextBox.BackgroundColor3 = Color3.fromRGB(11, 12, 18)
    TextBox.BackgroundTransparency = 0.16
    TextBox.TextColor3 = Color3.fromRGB(242, 243, 245)
    TextBox.PlaceholderColor3 = Color3.fromRGB(120, 125, 134)
    TextBox.PlaceholderText = "Message #global-cross-chat... (Press Enter)"
    TextBox.Font = HubTheme.font
    TextBox.TextSize = 11
    TextBox.TextXAlignment = Enum.TextXAlignment.Left
    TextBox.ClearTextOnFocus = false
    TextBox.Text = ""
    TextBox.Parent = inputC
    Instance.new("UIPadding", TextBox).PaddingLeft = UDim.new(0, 10)
    Instance.new("UICorner", TextBox).CornerRadius = UDim.new(0, 4)
    local tbStroke = Instance.new("UIStroke", TextBox)
    tbStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    tbStroke.Color = Color3.fromRGB(42, 42, 50)
    tbStroke.Thickness = 1

    TextBox.Focused:Connect(function()
        tbStroke.Color = HubTheme.accent
    end)
    TextBox.FocusLost:Connect(function(enterPressed)
        tbStroke.Color = Color3.fromRGB(42, 42, 50)
        if enterPressed then
            handleSendMessage()
        end
    end)

    SendBtn.Size = UDim2.new(0, 80, 1, 0)
    SendBtn.Position = UDim2.new(1, -80, 0, 0)
    SendBtn.BackgroundColor3 = Color3.fromRGB(46, 204, 113)
    SendBtn.BorderSizePixel = 0
    SendBtn.Text = "Send ⏎"
    SendBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    SendBtn.Font = HubTheme.fontBold
    SendBtn.TextSize = 12
    SendBtn.AutoButtonColor = false
    SendBtn.ZIndex = 5
    SendBtn.Visible = true
    SendBtn.Parent = inputC
    Instance.new("UICorner", SendBtn).CornerRadius = UDim.new(0, 4)

    local sendBorder = Instance.new("UIStroke", SendBtn)
    sendBorder.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    sendBorder.Color = Color3.fromRGB(130, 245, 175)
    sendBorder.Transparency = 0.65
    sendBorder.Thickness = 1

    local sendGrad = Instance.new("UIGradient", SendBtn)
    sendGrad.Name = "SendGradient"
    sendGrad.Color = ColorSequence.new(Color3.fromRGB(46, 204, 113), Color3.fromRGB(28, 155, 86))
    sendGrad.Rotation = 90

    SendBtn.MouseEnter:Connect(function()
        SendBtn.BackgroundColor3 = Color3.fromRGB(58, 218, 126)
        SendBtn.BackgroundTransparency = 0.08
    end)
    SendBtn.MouseLeave:Connect(function()
        SendBtn.BackgroundColor3 = Color3.fromRGB(46, 204, 113)
        SendBtn.BackgroundTransparency = 0
    end)
end

local HistoryView = Instance.new("Frame")
HistoryView.Name = "HistoryView"
HistoryView.Size = UDim2.new(1, -20, 1, -16)
HistoryView.Position = UDim2.new(0, 10, 0, 8)
HistoryView.BackgroundTransparency = 1
HistoryView.Visible = false
HistoryView.Parent = ViewContainer

local TabLogBtn = Instance.new("TextButton")
local TabChartBtn = Instance.new("TextButton")
do
    local h = Instance.new("Frame")
    h.Size = UDim2.new(1, 0, 0, 26)
    h.BackgroundTransparency = 1
    h.Parent = HistoryView

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(0.4, 0, 1, 0)
    title.BackgroundTransparency = 1
    Net.historyTitle=title
    title.Text = "📊 # executor-history"
    title.TextColor3 = Color3.fromRGB(242, 243, 245)
    title.Font = HubTheme.fontBold
    title.TextSize = 13
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Parent = h

    local subTabs = Instance.new("Frame")
    subTabs.Size = UDim2.new(0, 230, 0, 24)
    subTabs.Position = UDim2.new(1, -230, 0, 1)
    subTabs.BackgroundColor3 = HubTheme.sidebarBg
    subTabs.BorderSizePixel = 0
    subTabs.Parent = h
    Instance.new("UICorner", subTabs).CornerRadius = UDim.new(0, 6)

    TabLogBtn.Size = UDim2.new(1/3, -2, 1, -4)
    TabLogBtn.Position = UDim2.new(0, 2, 0, 2)
    TabLogBtn.BackgroundColor3 = HubTheme.accent
    TabLogBtn.Text = "History"
    TabLogBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    TabLogBtn.Font = HubTheme.fontBold
    TabLogBtn.TextSize = 10
    TabLogBtn.Parent = subTabs
    Instance.new("UICorner", TabLogBtn).CornerRadius = UDim.new(0, 4)

    TabChartBtn.Size = UDim2.new(1/3, -2, 1, -4)
    TabChartBtn.Position = UDim2.new(1/3, 0, 0, 2)
    TabChartBtn.BackgroundTransparency = 1
    TabChartBtn.Text = "Live stats"
    TabChartBtn.TextColor3 = Color3.fromRGB(148, 155, 164)
    TabChartBtn.Font = HubTheme.fontBold
    TabChartBtn.TextSize = 10
    TabChartBtn.Parent = subTabs
    Instance.new("UICorner", TabChartBtn).CornerRadius = UDim.new(0, 4)
    Net.recentTab=TabChartBtn:Clone()
    Net.recentTab.Text="Recent stats"
    Net.recentTab.Position=UDim2.new(2/3,0,0,2)
    Net.recentTab.Parent=subTabs
end

local StatUsersVal, StatTopExecVal, StatGamesVal
do
    local statFrame = Instance.new("Frame")
    statFrame.Size = UDim2.new(1, 0, 0, 52)
    statFrame.Position = UDim2.new(0, 0, 0, 28)
    statFrame.BackgroundTransparency = 1
    statFrame.Parent = HistoryView

    local function createStatCard(title, posScale, sizeScale)
        local card = Instance.new("Frame")
        card.Size = UDim2.new(sizeScale, -6, 1, 0)
        card.Position = UDim2.new(posScale, 0, 0, 0)
        card.BackgroundColor3 = HubTheme.cardBg
        card.BackgroundTransparency = 0.28
        card.BorderSizePixel = 0
        card.Parent = statFrame
        Instance.new("UICorner", card).CornerRadius = UDim.new(0, 6)
        local cg = Instance.new("UIGradient", card)
        cg.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(185, 190, 206))
        cg.Rotation = 90
        local cStroke = Instance.new("UIStroke", card)
        cStroke.Color = Color3.fromRGB(36, 38, 50)
        cStroke.Thickness = 1

        local tLabel = Instance.new("TextLabel")
        tLabel.Size = UDim2.new(1, -12, 0, 16)
        tLabel.Position = UDim2.new(0, 8, 0, 6)
        tLabel.BackgroundTransparency = 1
        tLabel.Text = title
        tLabel.TextColor3 = Color3.fromRGB(148, 155, 164)
        tLabel.Font = HubTheme.fontBold
        tLabel.TextSize = 9
        tLabel.TextXAlignment = Enum.TextXAlignment.Left
        tLabel.Parent = card

        local vLabel = Instance.new("TextLabel")
        vLabel.Size = UDim2.new(1, -12, 0, 22)
        vLabel.Position = UDim2.new(0, 8, 0, 22)
        vLabel.BackgroundTransparency = 1
        vLabel.Text = "0"
        vLabel.TextColor3 = Color3.fromRGB(242, 243, 245)
        vLabel.Font = HubTheme.fontBold
        vLabel.TextSize = 13
        vLabel.TextXAlignment = Enum.TextXAlignment.Left
        vLabel.TextTruncate = Enum.TextTruncate.AtEnd
        vLabel.Parent = card

        return vLabel,tLabel
    end

    StatUsersVal, Net.userCountTitle = createStatCard("👥 ONLINE USERS", 0, 0.33)
    StatTopExecVal = createStatCard("⚡ TOP KNOWN EXECUTOR", 0.335, 0.33)
    StatGamesVal = createStatCard("🎮 KNOWN GAMES", 0.67, 0.33)
end

local FilterContainer = Instance.new("Frame")
FilterContainer.Size = UDim2.new(1, 0, 0, 28)
FilterContainer.Position = UDim2.new(0, 0, 0, 86)
FilterContainer.BackgroundTransparency = 1
FilterContainer.Parent = HistoryView

local HistoryFilterBar = Instance.new("ScrollingFrame")
do
    local leftBtn = Instance.new("TextButton")
    leftBtn.Size = UDim2.new(0, 22, 1, 0)
    leftBtn.Position = UDim2.new(0, 0, 0, 0)
    leftBtn.BackgroundColor3 = HubTheme.cardBg
    leftBtn.Text = "<"
    leftBtn.TextColor3 = Color3.fromRGB(220, 222, 226)
    leftBtn.Font = HubTheme.fontBold
    leftBtn.TextSize = 13
    leftBtn.Parent = FilterContainer
    Instance.new("UICorner", leftBtn).CornerRadius = UDim.new(0, 4)

    leftBtn.MouseEnter:Connect(function()
        leftBtn.BackgroundColor3 = HubTheme.cardHover
    end)
    leftBtn.MouseLeave:Connect(function()
        leftBtn.BackgroundColor3 = HubTheme.cardBg
    end)

    HistoryFilterBar.Size = UDim2.new(1, -52, 1, 0)
    HistoryFilterBar.Position = UDim2.new(0, 26, 0, 0)
    HistoryFilterBar.BackgroundTransparency = 1
    HistoryFilterBar.BorderSizePixel = 0
    HistoryFilterBar.ScrollBarThickness = 4
    HistoryFilterBar.ScrollBarImageColor3 = HubTheme.accent
    HistoryFilterBar.AutomaticCanvasSize = Enum.AutomaticSize.X
    HistoryFilterBar.CanvasSize = UDim2.new(0, 0, 0, 0)
    HistoryFilterBar.ScrollingDirection = Enum.ScrollingDirection.X
    HistoryFilterBar.Parent = FilterContainer

    local layout = Instance.new("UIListLayout", HistoryFilterBar)
    layout.FillDirection = Enum.FillDirection.Horizontal
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Padding = UDim.new(0, 4)

    layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
        HistoryFilterBar.CanvasSize = UDim2.new(0, layout.AbsoluteContentSize.X + 20, 0, 0)
    end)

    local rightBtn = Instance.new("TextButton")
    rightBtn.Size = UDim2.new(0, 22, 1, 0)
    rightBtn.Position = UDim2.new(1, -22, 0, 0)
    rightBtn.BackgroundColor3 = HubTheme.cardBg
    rightBtn.Text = ">"
    rightBtn.TextColor3 = Color3.fromRGB(220, 222, 226)
    rightBtn.Font = HubTheme.fontBold
    rightBtn.TextSize = 13
    rightBtn.Parent = FilterContainer
    Instance.new("UICorner", rightBtn).CornerRadius = UDim.new(0, 4)

    rightBtn.MouseEnter:Connect(function()
        rightBtn.BackgroundColor3 = HubTheme.cardHover
    end)
    rightBtn.MouseLeave:Connect(function()
        rightBtn.BackgroundColor3 = HubTheme.cardBg
    end)

    leftBtn.MouseButton1Click:Connect(function()
        HistoryFilterBar.CanvasPosition = Vector2.new(math.max(0, HistoryFilterBar.CanvasPosition.X - 140), 0)
    end)

    rightBtn.MouseButton1Click:Connect(function()
        HistoryFilterBar.CanvasPosition = Vector2.new(HistoryFilterBar.CanvasPosition.X + 140, 0)
    end)
end

local HistoryScroller = Instance.new("ScrollingFrame")
HistoryScroller.Size = UDim2.new(1, 0, 1, -120)
HistoryScroller.Position = UDim2.new(0, 0, 0, 120)
HistoryScroller.BackgroundTransparency = 1
HistoryScroller.BorderSizePixel = 0
HistoryScroller.Parent = HistoryView
CUI.styleScrollBar(HistoryScroller, 4)

do
    local layout = Instance.new("UIListLayout", HistoryScroller)
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Padding = UDim.new(0, 4)

    layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
        HistoryScroller.CanvasSize = UDim2.new(0, 0, 0, layout.AbsoluteContentSize.Y + 10)
    end)
end

local ChartScroller = Instance.new("ScrollingFrame")
ChartScroller.Size = UDim2.new(1, 0, 1, -88)
ChartScroller.Position = UDim2.new(0, 0, 0, 88)
ChartScroller.BackgroundTransparency = 1
ChartScroller.BorderSizePixel = 0
ChartScroller.Visible = false
ChartScroller.Parent = HistoryView
CUI.styleScrollBar(ChartScroller, 4)

do
    local layout = Instance.new("UIListLayout", ChartScroller)
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Padding = UDim.new(0, 8)
    layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
        ChartScroller.CanvasSize = UDim2.new(0, 0, 0, layout.AbsoluteContentSize.Y + 20)
    end)
end

local openUserProfile: (any) -> ()

function Net.liveStats(events)
    local execs,games,seen={},{},{}
    local players,known=0,0
    local function add(user)
        local id=user.profile_id or user.user_id
        if not id or seen[id] then return end
        seen[id]=true
        players+=1
        local exec=sanitizeExecutor(user.executor)
        if exec~="Unknown" then
            execs[exec]=(execs[exec] or 0)+1
            known+=1
        end
        local title=user.current_game
        if title and title~="" and title~="Undisclosed" then games[title]=(games[title] or 0)+1 end
    end
    if events then
        for _,item in ipairs(events) do add(item) end
    else
        if Net.identityOK then add({user_id=UserId,profile_id=Net.profileId,executor=myExecutor,current_game=gameName}) end
        for _,user in ipairs(Net.onlineUsers()) do add(user) end
    end
    return execs,games,players,known
end
function Net.inArchive()
    return currentHistorySubTab=="archive" or currentHistorySubTab=="archiveStats"
end

local function refreshHistoryUI(historyData)
    if not WindowFrame.Visible or currentTab ~= "history" then
        return
    end
    for _, child in ipairs(HistoryScroller:GetChildren()) do
        if child:IsA("Frame") then child:Destroy() end
    end
    for _, child in ipairs(ChartScroller:GetChildren()) do
        if child:IsA("Frame") then child:Destroy() end
    end
    for _, child in ipairs(HistoryFilterBar:GetChildren()) do
        if child:IsA("TextButton") then child:Destroy() end
    end

    local archive=Net.inArchive()
    local snapshot=Net.snapshot or {}
    local summary=snapshot.summary or {}
    local entries=archive and (snapshot.rows or {}) or (historyData or {})
    if Net.archiveNav then
        Net.archiveNav.Visible=currentHistorySubTab=="archive"
        Net.archiveStatus.Text=Net.archiveBusy and "Loading..." or Net.archiveError or
            string.format("%d / %d", (snapshot.page or 0)+1,math.max(1,math.ceil((snapshot.total or 0)/50)))
    end
    local recent=currentHistorySubTab=="recent"
    Net.recentTab.Text=Net.historyBefore and "Page stats" or "Recent stats"
    local execCounts, gameCounts, uniqueUsersCount, totalEntries = Net.liveStats(recent and entries or nil)
    Net.userCountTitle.Text=recent and "RECENT USERS" or "ONLINE USERS"
    if archive then
        Net.userCountTitle.Text="ARCHIVED USERS"
        uniqueUsersCount=summary.total or 0
        totalEntries=uniqueUsersCount
    end
    local filters={}
    for _,item in ipairs(entries) do
        local label=sanitizeExecutor(item.executor,"Session")
        filters[label]=(filters[label] or 0)+1
    end
    if not filters[historyFilter] then historyFilter="ALL" end
    local topExecName = "None"
    local topExecCount = 0
    local sortedExecs = {}
    for name, count in pairs(execCounts) do
        table.insert(sortedExecs, { name = name, count = count })
        if count > topExecCount then
            topExecCount = count
            topExecName = name
        end
    end
    table.sort(sortedExecs, function(a, b) return a.count > b.count end)

    local sortedGames = {}
    for gName, gCount in pairs(gameCounts) do
        table.insert(sortedGames, { name = gName, count = gCount })
    end
    table.sort(sortedGames, function(a, b) return a.count > b.count end)

    if archive then
        sortedExecs=summary.executors or {}
        sortedGames=summary.games or {}
        topExecName=sortedExecs[1] and sortedExecs[1].name or "None"
        topExecCount=sortedExecs[1] and sortedExecs[1].count or 0
    end
    local topPercent = totalEntries > 0 and math.floor((topExecCount / totalEntries) * 100) or 0
    StatUsersVal.Text=tostring(uniqueUsersCount)
    StatTopExecVal.Text=totalEntries>0 and (topExecName.." ("..topPercent.."%)") or "—"
    StatGamesVal.Text=tostring(archive and (summary.game_count or 0) or #sortedGames)

    local function createFilterPill(label, targetFilter)
        if archive then return end
        local pill = Instance.new("TextButton")
        pill.Size = UDim2.new(0, 0, 1, 0)
        pill.AutomaticSize = Enum.AutomaticSize.X
        pill.BackgroundColor3 = (historyFilter == targetFilter) and HubTheme.accent or HubTheme.cardBg
        pill.Text = "  " .. label .. "  "
        pill.TextColor3 = Color3.fromRGB(242, 243, 245)
        pill.Font = HubTheme.fontBold
        pill.TextSize = 10
        pill.Parent = HistoryFilterBar
        Instance.new("UICorner", pill).CornerRadius = UDim.new(0, 4)
        pill.MouseButton1Click:Connect(function()
            historyFilter = targetFilter
            refreshHistoryUI(historyData)
        end)
    end

    createFilterPill("ALL (" .. #entries .. ")", "ALL")
    local names={}
    for name in pairs(filters) do table.insert(names,name) end
    table.sort(names)
    for _,name in ipairs(names) do createFilterPill(name.." ("..filters[name]..")",name) end

    for _, item in ipairs(currentHistorySubTab=="archiveStats" and {} or entries) do
        local uName = tostring(item.username or "Unknown")
        local uExec = archive and item.executor or sanitizeExecutor(item.executor,"Session")
        local uGame = (item.current_game~="Undisclosed" and item.current_game or "Not recorded")
        local uTime = formatIsoToTime(item.logged_at)
        if parseIsoToUnix(item.logged_at)>0 then
            uTime=os.date("%d %b",parseIsoToUnix(item.logged_at)).."\n"..uTime
        end

        if archive or historyFilter == "ALL" or historyFilter == uExec then
            local Row = Instance.new("Frame")
            Row.Size = UDim2.new(1, -6, 0, 44)
            Row.BackgroundColor3 = HubTheme.cardBg
            Row.BackgroundTransparency = 0.28
            Row.BorderSizePixel = 0
            Row.Parent = HistoryScroller
            Instance.new("UICorner", Row).CornerRadius = UDim.new(0, 6)
            local rStroke = Instance.new("UIStroke", Row)
            rStroke.Color = Color3.fromRGB(32, 34, 46); rStroke.Transparency = 0.35; rStroke.Thickness = 1

            if archive then
                local initial=Instance.new("TextLabel")
                initial.Position=UDim2.new(0,8,.5,-16)
                initial.Size=UDim2.fromOffset(32,32)
                initial.BackgroundColor3=HubTheme.inputBg
                initial.BorderSizePixel=0
                initial.Font=HubTheme.fontBold
                initial.TextSize=14
                initial.TextColor3=HubTheme.accent
                initial.Text=string.upper(uName:sub(1,1))
                initial.Parent=Row
            else
            local Av = Instance.new("ImageButton")
            Av.Size = UDim2.new(0, 32, 0, 32)
            Av.Position = UDim2.new(0, 8, 0.5, -16)
            Av.BackgroundColor3 = HubTheme.sidebarBg
            Av.BorderSizePixel = 0
            Net.avatar(Av, item.user_id, uName, item.profile_id)
            Av.Parent = Row
            Instance.new("UICorner", Av).CornerRadius = UDim.new(1, 0)

            Av.MouseButton1Click:Connect(function()
                local found = nil
                for _, u in ipairs(cachedUsersData) do
                    if u.user_id == item.user_id then
                        found = u
                        break
                    end
                end
                if not found then
                    found = {
                        username = uName,
                        user_id = item.user_id or 0,
                        is_admin = (item.role=="admin" or item.role=="moderator") or false,
                        updated_at = item.logged_at,
                        current_game = uGame,
                        executor = uExec,
                        job_id = item.job_id or "none",
                        place_id = item.place_id or PlaceId
                    }
                end
                openUserProfile(found)
            end)
            end

            local UserTagFrame = Instance.new("Frame")
            UserTagFrame.Size = UDim2.new(1, -120, 0, 22)
            UserTagFrame.Position = UDim2.new(0, 46, 0, 2)
            UserTagFrame.BackgroundTransparency = 1
            UserTagFrame.Parent = Row

            local UserTagLayout = Instance.new("UIListLayout", UserTagFrame)
            UserTagLayout.FillDirection = Enum.FillDirection.Horizontal
            UserTagLayout.VerticalAlignment = Enum.VerticalAlignment.Center
            UserTagLayout.Padding = UDim.new(0, 6)

            local NameLbl = Instance.new("TextLabel")
            NameLbl.Size = UDim2.new(0, 0, 1, 0)
            NameLbl.AutomaticSize = Enum.AutomaticSize.X
            NameLbl.TextTruncate=Enum.TextTruncate.AtEnd
            Instance.new("UISizeConstraint",NameLbl).MaxSize=Vector2.new(205,30)
            NameLbl.BackgroundTransparency = 1
            NameLbl.Font = HubTheme.fontBold
            NameLbl.TextSize = 12
            NameLbl.TextColor3 = (item.role=="admin" or item.role=="moderator") and Color3.fromRGB(255, 235, 59) or Color3.fromRGB(242, 243, 245)
            NameLbl.Text = ((item.role=="admin" or item.role=="moderator") and "👑 " or "") .. uName
            NameLbl.TextXAlignment = Enum.TextXAlignment.Left
            NameLbl.Parent = UserTagFrame

            local ExecPill = Instance.new("Frame")
            ExecPill.Size = UDim2.new(0, 0, 0, 18)
            ExecPill.AutomaticSize = Enum.AutomaticSize.X
            ExecPill.BackgroundColor3 = getExecutorBadgeColor(uExec)
            ExecPill.BorderSizePixel = 0
            ExecPill.Parent = UserTagFrame
            Instance.new("UICorner", ExecPill).CornerRadius = UDim.new(0, 4)

            local ExecLbl = Instance.new("TextLabel")
            ExecLbl.Size = UDim2.new(0, 0, 1, 0)
            ExecLbl.AutomaticSize = Enum.AutomaticSize.X
            ExecLbl.BackgroundTransparency = 1
            ExecLbl.Font = HubTheme.fontBold
            ExecLbl.TextSize = 9
            ExecLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
            ExecLbl.TextTruncate=Enum.TextTruncate.AtEnd
            Instance.new("UISizeConstraint",ExecLbl).MaxSize=Vector2.new(136,20)
            ExecLbl.Text = " ⚙️ " .. uExec .. " "
            ExecLbl.Parent = ExecPill

            local GameLbl = Instance.new("TextLabel")
            GameLbl.Size = UDim2.new(1, -120, 0, 17)
            GameLbl.Position = UDim2.fromOffset(46,24)
            GameLbl.BackgroundTransparency = 1
            GameLbl.Font = HubTheme.font
            GameLbl.TextSize = 11
            GameLbl.TextColor3 = Color3.fromRGB(148, 155, 164)
            GameLbl.Text = "🎮 " .. uGame
            GameLbl.TextXAlignment = Enum.TextXAlignment.Left
            GameLbl.TextTruncate = Enum.TextTruncate.AtEnd
            GameLbl.Parent = Row

            local TimeLbl = Instance.new("TextLabel")
            TimeLbl.Size = UDim2.new(0, 60, 1, 0)
            TimeLbl.Position = UDim2.new(1, -68, 0, 0)
            TimeLbl.BackgroundTransparency = 1
            TimeLbl.Font = HubTheme.font
            TimeLbl.TextSize = 10
            TimeLbl.TextColor3 = Color3.fromRGB(120, 125, 134)
            TimeLbl.Text = uTime ~= "" and uTime or "Recent"
            TimeLbl.TextXAlignment = Enum.TextXAlignment.Right
            TimeLbl.Parent = Row
        end
    end

    if archive and #entries==0 then
        local row=Instance.new("Frame")
        row.Size=UDim2.new(1,-6,0,38)
        row.BackgroundTransparency=1
        row.Parent=HistoryScroller
        local info=Instance.new("TextLabel")
        info.Size=UDim2.fromScale(1,1)
        info.BackgroundTransparency=1
        info.TextColor3=Color3.fromRGB(170,175,190)
        info.Font=HubTheme.font
        info.TextSize=12
        info.Text=Net.archiveBusy and "Loading archive..." or Net.archiveError or "No matches"
        info.Parent=row
    end
    if not archive and (Net.historyNext or Net.historyBefore) then
        local controls=Instance.new("Frame")
        controls.BackgroundTransparency=1
        controls.Size=UDim2.new(1,-6,0,30)
        controls.LayoutOrder=10000
        controls.Parent=HistoryScroller
        local function nav(text,x,enabled,before)
            local b=Instance.new("TextButton")
            b.BackgroundColor3=HubTheme.cardBg
            b.BorderSizePixel=0
            b.Font=HubTheme.fontSemibold
            b.TextSize=12
            b.Text=text
            b.TextColor3=enabled and HubTheme.accent or Color3.fromRGB(120,125,134)
            b.Size=UDim2.new(.5,-3,1,0)
            b.Position=UDim2.new(x,0,0,0)
            b.Parent=controls
            if enabled then b.Activated:Connect(function() Net.history(before) end) end
        end
        nav("Latest",0,Net.historyBefore~=nil,0)
        nav("Older entries",.5,Net.historyNext~=nil,Net.historyNext)
    end

    if currentHistorySubTab=="archiveStats" then
        local months=summary.months or {}
        local panel=Instance.new("Frame")
        panel.Size=UDim2.new(1,-6,0,34+20*#months)
        panel.BackgroundColor3=HubTheme.inputBg
        panel.BorderSizePixel=0
        panel.Parent=ChartScroller
        local function label(value,x,y,width)
            local l=Instance.new("TextLabel")
            l.Position=UDim2.new(x,8,y.Scale,y.Offset)
            l.Size=UDim2.new(width,-16,0,18)
            l.BackgroundTransparency=1
            l.Font=HubTheme.fontSemibold
            l.TextSize=11
            l.TextColor3=Color3.fromRGB(212,217,230)
            l.TextXAlignment=Enum.TextXAlignment.Left
            l.Text=value
            l.Parent=panel
        end
        label(Net.archiveBusy and "Loading archive..." or Net.archiveError or "LAST ACTIVITY  /  USERS BY MONTH (UTC)",0,UDim.new(0,6),1)
        local peak=1
        for _,m in ipairs(months) do peak=math.max(peak,m.count) end
        for i,m in ipairs(months) do
            local y=10+i*20
            label(m.name,0,UDim.new(0,y),.2)
            label(tostring(m.count),.84,UDim.new(0,y),.16)
            local bar=Instance.new("Frame")
            bar.Size=UDim2.new(.62*m.count/peak,0,0,6)
            bar.Position=UDim2.new(.20,0,0,y+6)
            bar.BackgroundColor3=HubTheme.accent
            bar.BorderSizePixel=0
            bar.Parent=panel
        end
    end
    if currentHistorySubTab=="archive" then sortedExecs={};sortedGames={} end
    local SectionHeader1 = Instance.new("Frame")
    SectionHeader1.Size = UDim2.new(1, 0, 0, 24)
    SectionHeader1.BackgroundTransparency = 1
    SectionHeader1.Parent = ChartScroller

    local SecTitle1 = Instance.new("TextLabel")
    SecTitle1.Size = UDim2.new(1, 0, 1, 0)
    SecTitle1.BackgroundTransparency = 1
    SecTitle1.Text = archive and "ARCHIVE  /  EXECUTORS" or recent and "EXECUTORS  /  LAST ENTRY PER USER ON THIS PAGE" or "LIVE EXECUTORS  /  KNOWN ONLY"
    SecTitle1.TextColor3 = Color3.fromRGB(148, 155, 164)
    SecTitle1.Font = HubTheme.fontBold
    SecTitle1.TextSize = 10
    SecTitle1.TextXAlignment = Enum.TextXAlignment.Left
    SecTitle1.Parent = SectionHeader1

    local medals = {"🥇 #1", "🥈 #2", "🥉 #3"}
    if #sortedExecs==0 then SecTitle1.Text="No executor details available" end
    for idx, item in ipairs(sortedExecs) do
        local sharePct = totalEntries > 0 and (item.count / totalEntries) or 0
        local sharePctText = string.format("%.1f%%", sharePct * 100)

        local BarCard = Instance.new("Frame")
        BarCard.Size = UDim2.new(1, -6, 0, 48)
        BarCard.BackgroundColor3 = HubTheme.inputBg
        BarCard.BorderSizePixel = 0
        BarCard.Parent = ChartScroller
        Instance.new("UICorner", BarCard).CornerRadius = UDim.new(0, 6)

        local InfoRow = Instance.new("Frame")
        InfoRow.Size = UDim2.new(1, -16, 0, 20)
        InfoRow.Position = UDim2.new(0, 8, 0, 6)
        InfoRow.BackgroundTransparency = 1
        InfoRow.Parent = BarCard

        local RankLbl = Instance.new("TextLabel")
        RankLbl.Size = UDim2.new(0, 36, 1, 0)
        RankLbl.BackgroundTransparency = 1
        RankLbl.Text = medals[idx] or ("#" .. idx)
        RankLbl.TextColor3 = (idx == 1 and Color3.fromRGB(255, 215, 0)) or (idx == 2 and Color3.fromRGB(192, 192, 192)) or (idx == 3 and Color3.fromRGB(205, 127, 50)) or Color3.fromRGB(148, 155, 164)
        RankLbl.Font = HubTheme.fontBold
        RankLbl.TextSize = 11
        RankLbl.TextXAlignment = Enum.TextXAlignment.Left
        RankLbl.Parent = InfoRow

        local ExecNameLbl = Instance.new("TextLabel")
        ExecNameLbl.Size = UDim2.new(0.5, 0, 1, 0)
        ExecNameLbl.Position = UDim2.new(0, 40, 0, 0)
        ExecNameLbl.BackgroundTransparency = 1
        ExecNameLbl.TextTruncate=Enum.TextTruncate.AtEnd
        ExecNameLbl.Text = "⚙️ " .. item.name
        ExecNameLbl.TextColor3 = Color3.fromRGB(242, 243, 245)
        ExecNameLbl.Font = HubTheme.fontBold
        ExecNameLbl.TextSize = 12
        ExecNameLbl.TextXAlignment = Enum.TextXAlignment.Left
        ExecNameLbl.Parent = InfoRow

        local ShareLbl = Instance.new("TextLabel")
        ShareLbl.Size = UDim2.new(0.4, 0, 1, 0)
        ShareLbl.Position = UDim2.new(0.6, 0, 0, 0)
        ShareLbl.BackgroundTransparency = 1
        ShareLbl.Text = string.format("%d %s  •  %s", item.count, item.count==1 and "user" or "users", sharePctText)
        ShareLbl.TextColor3 = Color3.fromRGB(219, 222, 225)
        ShareLbl.Font = HubTheme.fontSemibold
        ShareLbl.TextSize = 11
        ShareLbl.TextXAlignment = Enum.TextXAlignment.Right
        ShareLbl.Parent = InfoRow

        local TrackBar = Instance.new("Frame")
        TrackBar.Size = UDim2.new(1, -16, 0, 8)
        TrackBar.Position = UDim2.new(0, 8, 0, 30)
        TrackBar.BackgroundColor3 = Color3.fromRGB(22, 23, 26)
        TrackBar.BorderSizePixel = 0
        TrackBar.Parent = BarCard
        Instance.new("UICorner", TrackBar).CornerRadius = UDim.new(1, 0)

        local FillBar = Instance.new("Frame")
        FillBar.Size = UDim2.new(math.clamp(sharePct, 0.015, 1), 0, 1, 0)
        FillBar.BackgroundColor3 = getExecutorBadgeColor(item.name)
        FillBar.BorderSizePixel = 0
        FillBar.Parent = TrackBar
        Instance.new("UICorner", FillBar).CornerRadius = UDim.new(1, 0)
    end

    local SectionHeader2 = Instance.new("Frame")
    SectionHeader2.Size = UDim2.new(1, 0, 0, 30)
    SectionHeader2.BackgroundTransparency = 1
    SectionHeader2.Parent = ChartScroller

    local SecTitle2 = Instance.new("TextLabel")
    SecTitle2.Size = UDim2.new(1, 0, 1, 0)
    SecTitle2.Position = UDim2.new(0, 0, 0, 6)
    SecTitle2.BackgroundTransparency = 1
    SecTitle2.Text = archive and "ARCHIVE  /  TOP 25 GAMES BY PLACE" or recent and "GAMES  /  LAST ENTRY PER USER" or "LIVE GAMES  /  KNOWN ONLY"
    SecTitle2.TextColor3 = Color3.fromRGB(148, 155, 164)
    SecTitle2.Font = HubTheme.fontBold
    SecTitle2.TextSize = 10
    SecTitle2.TextXAlignment = Enum.TextXAlignment.Left
    SecTitle2.Parent = SectionHeader2

    if #sortedGames==0 then SecTitle2.Text="No game details available" end
    local topGameMax = (sortedGames[1] and sortedGames[1].count > 0) and sortedGames[1].count or 1
    for _, g in ipairs(sortedGames) do
        local gRatio = g.count / topGameMax

        local GCard = Instance.new("Frame")
        GCard.Size = UDim2.new(1, -6, 0, 42)
        GCard.BackgroundColor3 = HubTheme.panelBg
        GCard.BorderSizePixel = 0
        GCard.Parent = ChartScroller
        Instance.new("UICorner", GCard).CornerRadius = UDim.new(0, 6)

        local GName = Instance.new("TextLabel")
        GName.Size = UDim2.new(0.65, -12, 0, 18)
        GName.Position = UDim2.new(0, 8, 0, 4)
        GName.BackgroundTransparency = 1
        GName.Text = "🎮 " .. g.name
        GName.TextColor3 = Color3.fromRGB(242, 243, 245)
        GName.Font = HubTheme.fontSemibold
        GName.TextSize = 11
        GName.TextXAlignment = Enum.TextXAlignment.Left
        GName.TextTruncate = Enum.TextTruncate.AtEnd
        GName.Parent = GCard

        local GCount = Instance.new("TextLabel")
        GCount.Size = UDim2.new(0.35, -12, 0, 18)
        GCount.Position = UDim2.new(0.65, 0, 0, 4)
        GCount.BackgroundTransparency = 1
        GCount.Text = tostring(g.count) .. (g.count==1 and " player" or " players")
        GCount.TextColor3 = Color3.fromRGB(120, 125, 134)
        GCount.Font = HubTheme.font
        GCount.TextSize = 10
        GCount.TextXAlignment = Enum.TextXAlignment.Right
        GCount.Parent = GCard

        local GTrack = Instance.new("Frame")
        GTrack.Size = UDim2.new(1, -16, 0, 6)
        GTrack.Position = UDim2.new(0, 8, 0, 26)
        GTrack.BackgroundColor3 = Color3.fromRGB(20, 21, 24)
        GTrack.BorderSizePixel = 0
        GTrack.Parent = GCard
        Instance.new("UICorner", GTrack).CornerRadius = UDim.new(1, 0)

        local GFill = Instance.new("Frame")
        GFill.Size = UDim2.new(math.clamp(gRatio, 0.02, 1), 0, 1, 0)
        GFill.BackgroundColor3 = Color3.fromRGB(59, 130, 246)
        GFill.BorderSizePixel = 0
        GFill.Parent = GTrack
        Instance.new("UICorner", GFill).CornerRadius = UDim.new(1, 0)
    end

    for id,b in pairs({log=TabLogBtn,chart=TabChartBtn,recent=Net.recentTab,archive=Net.archiveTab,archiveStats=Net.archiveCharts}) do
        local active=id==currentHistorySubTab
        b.BackgroundColor3=HubTheme.accent
        b.BackgroundTransparency=active and 0 or 1
        b.TextColor3=active and Color3.fromRGB(255,255,255) or Color3.fromRGB(148,155,164)
    end
    FilterContainer.Visible=currentHistorySubTab=="log"
    HistoryScroller.Visible=FilterContainer.Visible or currentHistorySubTab=="archive"
    ChartScroller.Visible=not HistoryScroller.Visible
end

function Net.loadArchivePage(page,query)
    if Net.archiveBusy or not Net.archiveInstalled or not Net.identityOK or page<0 then return end
    Net.archiveBusy=true
    Net.archiveError=nil
    refreshHistoryUI(cachedHistoryData)
    Net.spawn(function()
        local ok,data=pcall(Net.call,"legacy_activity",{page=page,q=query})
        Net.archiveBusy=false
        if not running then return end
        if ok and type(data)=="table" and type(data.rows)=="table" and type(data.summary)=="table" then
            Net.snapshot=data
            Net.archiveQuery=query
        else
            Net.snapshot=nil
            Net.archiveError="Retry search"
        end
        if Net.inArchive() then
            HistoryScroller.CanvasPosition=Vector2.zero
            refreshHistoryUI(cachedHistoryData)
        end
    end)
end

function Net.chooseHistory(id)
    currentHistorySubTab=id
    ChartScroller.CanvasPosition=Vector2.zero
    HistoryScroller.CanvasPosition=Vector2.zero
    if Net.inArchive() and not Net.snapshot and not Net.archiveBusy then
        Net.loadArchivePage(0,Net.archiveQuery or "")
    else
        refreshHistoryUI(cachedHistoryData)
        if not Net.inArchive() then Net.history() end
    end
end
for id,b in pairs({log=TabLogBtn,chart=TabChartBtn,recent=Net.recentTab}) do
    b.Activated:Connect(function() Net.chooseHistory(id) end)
end

function Net.installArchiveHistory()
    if Net.archiveTab then return end
    Net.historyTitle.Visible=false
    local tabs=TabLogBtn.Parent
    tabs.Position=UDim2.fromOffset(0,1)
    tabs.Size=UDim2.new(1,0,0,24)
    Net.archiveTab=TabChartBtn:Clone()
    Net.archiveCharts=TabChartBtn:Clone()
    Net.archiveTab.Text="Archive"
    Net.archiveCharts.Text="Archive stats"
    Net.archiveTab.Parent=tabs
    Net.archiveCharts.Parent=tabs
    Net.archiveTab.Activated:Connect(function() Net.chooseHistory("archive") end)
    Net.archiveCharts.Activated:Connect(function() Net.chooseHistory("archiveStats") end)
    for i,tab in ipairs({TabLogBtn,TabChartBtn,Net.recentTab,Net.archiveTab,Net.archiveCharts}) do
        tab.Size=UDim2.new(.2,-4,1,-4)
        tab.Position=UDim2.new((i-1)*.2,2,0,2)
    end
    local nav=Instance.new("Frame")
    Net.archiveNav=nav
    nav.Size=FilterContainer.Size
    nav.Position=FilterContainer.Position
    nav.BackgroundTransparency=1
    nav.Visible=false
    nav.Parent=HistoryView
    local function control(kind,x,width,text)
        local c=Instance.new(kind)
        c.Size=UDim2.new(width,-4,1,0)
        c.Position=UDim2.new(x,0,0,0)
        c.Text=text
        c.BorderSizePixel=0
        c.Font=HubTheme.fontSemibold
        c.TextSize=11
        c.TextColor3=Color3.fromRGB(238,240,250)
        c.BackgroundColor3=HubTheme.cardBg
        c.Parent=nav
        Instance.new("UICorner",c).CornerRadius=UDim.new(0,4)
        return c
    end
    local field=control("TextBox",0,.45,"")
    field.PlaceholderText="User, game or executor"
    field.ClearTextOnFocus=false
    local function search()
        local q=field.Text:match("^%s*@?(.-)%s*$")
        Net.loadArchivePage(0,q)
    end
    field.FocusLost:Connect(function(enter) if enter then search() end end)
    control("TextButton",.45,.13,"Search").Activated:Connect(search)
    Net.archiveStatus=control("TextLabel",.69,.2,"")
    control("TextButton",.58,.11,"Prev").Activated:Connect(function()
        if Net.snapshot then Net.loadArchivePage(Net.snapshot.page-1,Net.archiveQuery) end
    end)
    control("TextButton",.89,.11,"Next").Activated:Connect(function()
        local v=Net.snapshot
        if v and (v.page+1)*50<v.total then Net.loadArchivePage(v.page+1,Net.archiveQuery) end
    end)
end

local ExecPanelFrame = Instance.new("Frame")
ExecPanelFrame.Size = UDim2.new(1, -20, 1, -20)
ExecPanelFrame.Position = UDim2.new(0, 10, 0, 10)
ExecPanelFrame.BackgroundTransparency = 1
ExecPanelFrame.Visible = false
ExecPanelFrame.Parent = ViewContainer

local TargetScroller = Instance.new("ScrollingFrame")
TargetScroller.Size = UDim2.new(0, 200, 1, 0)
TargetScroller.BackgroundColor3 = HubTheme.sidebarBg
TargetScroller.BackgroundTransparency = 0.34
TargetScroller.BorderSizePixel = 0
TargetScroller.Parent = ExecPanelFrame
CUI.styleScrollBar(TargetScroller, 4)
do
    local layout = Instance.new("UIListLayout", TargetScroller)
    layout.Padding = UDim.new(0, 4)
    Instance.new("UICorner", TargetScroller).CornerRadius = UDim.new(0, 6)
    layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
        TargetScroller.CanvasSize = UDim2.new(0, 0, 0, layout.AbsoluteContentSize.Y + 10)
    end)
end

local ActiveTargetTitle = Instance.new("TextLabel")
local BringBtn = Instance.new("TextButton")
local TeleportToMeBtn = Instance.new("TextButton")
local RemoteKillBtn = Instance.new("TextButton")
local RemoteExplodeBtn = Instance.new("TextButton")
local CodeBox = Instance.new("TextBox")
local RemoteExecuteCodeBtn = Instance.new("TextButton")
do
    local panel = Instance.new("Frame")
    panel.Size = UDim2.new(1, -210, 1, 0)
    panel.Position = UDim2.new(0, 210, 0, 0)
    panel.BackgroundColor3 = HubTheme.cardBg
    panel.BackgroundTransparency = 0.30
    panel.BorderSizePixel = 0
    panel.Parent = ExecPanelFrame
    Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 6)
    local pStroke = Instance.new("UIStroke", panel)
    pStroke.Color = Color3.fromRGB(34, 36, 48); pStroke.Thickness = 1

    local topAction = Instance.new("Frame")
    topAction.Size = UDim2.new(1, 0, 0, 140)
    topAction.BackgroundTransparency = 1
    topAction.Parent = panel

    ActiveTargetTitle.Size = UDim2.new(1, 0, 0, 25)
    ActiveTargetTitle.Position = UDim2.new(0, 10, 0, 5)
    ActiveTargetTitle.BackgroundTransparency = 1
    ActiveTargetTitle.Text = "Selected Target: none"
    ActiveTargetTitle.TextColor3 = Color3.fromRGB(255, 255, 255)
    ActiveTargetTitle.Font = HubTheme.fontBold
    ActiveTargetTitle.TextSize = 13
    ActiveTargetTitle.TextXAlignment = Enum.TextXAlignment.Left
    ActiveTargetTitle.Parent = topAction

    BringBtn.Size = UDim2.new(0, 115, 0, 28)
    BringBtn.Position = UDim2.new(0, 10, 0, 35)
    BringBtn.BackgroundColor3 = HubTheme.accent
    BringBtn.Text = "Bring User (Server)"
    BringBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    BringBtn.Font = HubTheme.fontBold
    BringBtn.TextSize = 10
    BringBtn.Parent = topAction
    Instance.new("UICorner", BringBtn).CornerRadius = UDim.new(0, 4)

    TeleportToMeBtn.Size = UDim2.new(1, -145, 0, 28)
    TeleportToMeBtn.Position = UDim2.new(0, 135, 0, 35)
    TeleportToMeBtn.BackgroundColor3 = HubTheme.green
    TeleportToMeBtn.Text = "Teleport User to Me"
    TeleportToMeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    TeleportToMeBtn.Font = HubTheme.fontBold
    TeleportToMeBtn.TextSize = 10
    TeleportToMeBtn.Parent = topAction
    Instance.new("UICorner", TeleportToMeBtn).CornerRadius = UDim.new(0, 4)

    RemoteKillBtn.Size = UDim2.new(0, 115, 0, 28)
    RemoteKillBtn.Position = UDim2.new(0, 10, 0, 70)
    RemoteKillBtn.BackgroundColor3 = HubTheme.red
    RemoteKillBtn.Text = "Remote Kill"
    RemoteKillBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    RemoteKillBtn.Font = HubTheme.fontBold
    RemoteKillBtn.TextSize = 11
    RemoteKillBtn.Parent = topAction
    Instance.new("UICorner", RemoteKillBtn).CornerRadius = UDim.new(0, 4)

    RemoteExplodeBtn.Size = UDim2.new(1, -145, 0, 28)
    RemoteExplodeBtn.Position = UDim2.new(0, 135, 0, 70)
    RemoteExplodeBtn.BackgroundColor3 = Color3.fromRGB(230, 126, 34)
    RemoteExplodeBtn.Text = "Remote Explode"
    RemoteExplodeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    RemoteExplodeBtn.Font = HubTheme.fontBold
    RemoteExplodeBtn.TextSize = 11
    RemoteExplodeBtn.Parent = topAction
    Instance.new("UICorner", RemoteExplodeBtn).CornerRadius = UDim.new(0, 4)

    local envLbl = Instance.new("TextLabel")
    envLbl.Size = UDim2.new(1, -20, 0, 20)
    envLbl.Position = UDim2.new(0, 10, 0, 110)
    envLbl.BackgroundTransparency = 1
    envLbl.Text = "Remote Environment Executor"
    envLbl.TextColor3 = Color3.fromRGB(181, 186, 193)
    envLbl.Font = HubTheme.fontBold
    envLbl.TextSize = 11
    envLbl.TextXAlignment = Enum.TextXAlignment.Left
    envLbl.Parent = topAction

    local scroller = Instance.new("ScrollingFrame")
    scroller.Size = UDim2.new(1, -20, 1, -185)
    scroller.Position = UDim2.new(0, 10, 0, 135)
    scroller.BackgroundColor3 = Color3.fromRGB(22, 23, 26)
    scroller.BorderSizePixel = 0
    scroller.ScrollBarThickness = 4
    scroller.CanvasSize = UDim2.new(2, 0, 5, 0)
    scroller.Parent = panel
    Instance.new("UICorner", scroller).CornerRadius = UDim.new(0, 5)

    CodeBox.Size = UDim2.new(1, -10, 1, -10)
    CodeBox.Position = UDim2.new(0, 8, 0, 8)
    CodeBox.BackgroundTransparency = 1
    CodeBox.TextColor3 = Color3.fromRGB(168, 228, 125)
    CodeBox.Font = Enum.Font.Code
    CodeBox.TextSize = 12
    CodeBox.TextXAlignment = Enum.TextXAlignment.Left
    CodeBox.TextYAlignment = Enum.TextYAlignment.Top
    CodeBox.ClearTextOnFocus = false
    CodeBox.MultiLine = true
    CodeBox.PlaceholderText = ""
    CodeBox.Text = ""
    CodeBox.Parent = scroller

    RemoteExecuteCodeBtn.Size = UDim2.new(1, -20, 0, 32)
    RemoteExecuteCodeBtn.Position = UDim2.new(0, 10, 1, -40)
    RemoteExecuteCodeBtn.BackgroundColor3 = HubTheme.green
    RemoteExecuteCodeBtn.Text = "Deploy Cross-Game Execution String"
    RemoteExecuteCodeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    RemoteExecuteCodeBtn.Font = HubTheme.fontBold
    RemoteExecuteCodeBtn.TextSize = 12
    RemoteExecuteCodeBtn.Parent = panel
    Instance.new("UICorner", RemoteExecuteCodeBtn).CornerRadius = UDim.new(0, 4)
end

local ProfileModal = Instance.new("Frame")
ProfileModal.Name = "UserProfileModal"
ProfileModal.Size = UDim2.new(0, 390, 0, 345)
ProfileModal.Position = UDim2.new(0.5, -195, 0.5, -172)
ProfileModal.BackgroundColor3 = HubTheme.panelBg
ProfileModal.BackgroundTransparency = 0.04
ProfileModal.ClipsDescendants = true
ProfileModal.BorderSizePixel = 0
ProfileModal.Visible = false
ProfileModal.ZIndex = 50
ProfileModal.Parent = ViewContainer
Instance.new("UICorner", ProfileModal).CornerRadius = UDim.new(0, 10)
CUI.attachCarbon(ProfileModal, 0, 50, 0.04)

do
    local s = Instance.new("UIStroke", ProfileModal)
    s.Color = Color3.fromRGB(56, 58, 68)
    s.Thickness = 1.5

    local closeBtn = Instance.new("TextButton")
    closeBtn.Size = UDim2.new(0, 26, 0, 26)
    closeBtn.Position = UDim2.new(1, -32, 0, 8)
    closeBtn.BackgroundTransparency = 1
    closeBtn.Text = "X"
    closeBtn.TextColor3 = Color3.fromRGB(181, 186, 193)
    closeBtn.Font = HubTheme.fontBold
    closeBtn.TextSize = 14
    closeBtn.ZIndex = 52
    closeBtn.Parent = ProfileModal
    closeBtn.MouseButton1Click:Connect(function() ProfileModal.Visible = false end)
end

local ProfileAvatar = Instance.new("ImageLabel")
ProfileAvatar.Size = UDim2.new(0, 56, 0, 56)
ProfileAvatar.Position = UDim2.new(0, 16, 0, 16)
ProfileAvatar.BackgroundColor3 = HubTheme.cardBg
ProfileAvatar.BorderSizePixel = 0
ProfileAvatar.ZIndex = 51
ProfileAvatar.Parent = ProfileModal
Instance.new("UICorner", ProfileAvatar).CornerRadius = UDim.new(1, 0)

local ProfileName = Instance.new("TextLabel")
local ProfileExecBadge = Instance.new("Frame")
local ProfileExecText = Instance.new("TextLabel")
do
    local nameC = Instance.new("Frame")
    nameC.Size = UDim2.new(1, -120, 0, 22)
    nameC.Position = UDim2.new(0, 82, 0, 16)
    nameC.BackgroundTransparency = 1
    nameC.ZIndex = 51
    nameC.Parent = ProfileModal

    local layout = Instance.new("UIListLayout", nameC)
    layout.FillDirection = Enum.FillDirection.Horizontal
    layout.VerticalAlignment = Enum.VerticalAlignment.Center
    layout.Padding = UDim.new(0, 6)

    ProfileName.Size = UDim2.new(0, 0, 1, 0)
    ProfileName.AutomaticSize = Enum.AutomaticSize.X
    ProfileName.BackgroundTransparency = 1
    ProfileName.Font = HubTheme.fontBold
    ProfileName.TextSize = 14
    ProfileName.TextXAlignment = Enum.TextXAlignment.Left
    ProfileName.TextColor3 = Color3.fromRGB(242, 243, 245)
    ProfileName.ZIndex = 51
    ProfileName.Parent = nameC

    ProfileExecBadge.Size = UDim2.new(0, 0, 0, 18)
    ProfileExecBadge.AutomaticSize = Enum.AutomaticSize.X
    ProfileExecBadge.BackgroundColor3 = HubTheme.green
    ProfileExecBadge.BorderSizePixel = 0
    ProfileExecBadge.ZIndex = 51
    ProfileExecBadge.Parent = nameC
    Instance.new("UICorner", ProfileExecBadge).CornerRadius = UDim.new(0, 4)

    ProfileExecText.Size = UDim2.new(0, 0, 1, 0)
    ProfileExecText.AutomaticSize = Enum.AutomaticSize.X
    ProfileExecText.BackgroundTransparency = 1
    ProfileExecText.Font = HubTheme.fontBold
    ProfileExecText.TextSize = 10
    ProfileExecText.TextColor3 = Color3.fromRGB(255, 255, 255)
    ProfileExecText.Text = " ⚙️ Exec "
    ProfileExecText.ZIndex = 52
    ProfileExecText.Parent = ProfileExecBadge
end

local ProfileRole = Instance.new("TextLabel")
ProfileRole.Size = UDim2.new(1, -120, 0, 18)
ProfileRole.Position = UDim2.new(0, 82, 0, 40)
ProfileRole.BackgroundTransparency = 1
ProfileRole.Font = HubTheme.fontSemibold
ProfileRole.TextSize = 11
ProfileRole.TextXAlignment = Enum.TextXAlignment.Left
ProfileRole.TextColor3 = Color3.fromRGB(148, 155, 164)
ProfileRole.ZIndex = 51
ProfileRole.Parent = ProfileModal

local ProfileDetailsText = Instance.new("TextLabel")
do
    local detailsF = Instance.new("Frame")
    detailsF.Size = UDim2.new(1, -32, 0, 78)
    detailsF.Position = UDim2.new(0, 16, 0, 80)
    detailsF.BackgroundColor3 = Color3.fromRGB(20, 21, 24)
    detailsF.BorderSizePixel = 0
    detailsF.ZIndex = 51
    detailsF.Parent = ProfileModal
    Instance.new("UICorner", detailsF).CornerRadius = UDim.new(0, 6)

    ProfileDetailsText.Size = UDim2.new(1, -16, 1, -6)
    ProfileDetailsText.Position = UDim2.new(0, 8, 0, 3)
    ProfileDetailsText.BackgroundTransparency = 1
    ProfileDetailsText.Font = HubTheme.font
    ProfileDetailsText.TextSize = 11
    ProfileDetailsText.TextXAlignment = Enum.TextXAlignment.Left
    ProfileDetailsText.TextYAlignment = Enum.TextYAlignment.Top
    ProfileDetailsText.TextColor3 = Color3.fromRGB(181, 186, 193)
    ProfileDetailsText.RichText = true
    ProfileDetailsText.ZIndex = 52
    ProfileDetailsText.Parent = detailsF
end

local ProfileUsedExecsScroller = Instance.new("ScrollingFrame")
do
    local usedC = Instance.new("Frame")
    usedC.Size = UDim2.new(1, -32, 0, 24)
    usedC.Position = UDim2.new(0, 16, 0, 164)
    usedC.BackgroundTransparency = 1
    usedC.ZIndex = 51
    usedC.Parent = ProfileModal

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(0, 84, 1, 0)
    lbl.Position = UDim2.new(0, 0, 0, 0)
    lbl.BackgroundTransparency = 1
    lbl.Font = HubTheme.fontBold
    lbl.TextSize = 9
    lbl.TextColor3 = Color3.fromRGB(148, 155, 164)
    lbl.Text = "EXECUTORES:"
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.ZIndex = 52
    lbl.Parent = usedC

    ProfileUsedExecsScroller.Size = UDim2.new(1, -88, 1, 0)
    ProfileUsedExecsScroller.Position = UDim2.new(0, 88, 0, 0)
    ProfileUsedExecsScroller.BackgroundTransparency = 1
    ProfileUsedExecsScroller.BorderSizePixel = 0
    ProfileUsedExecsScroller.ScrollBarThickness = 2
    ProfileUsedExecsScroller.ScrollBarImageColor3 = HubTheme.accent
    ProfileUsedExecsScroller.AutomaticCanvasSize = Enum.AutomaticSize.X
    ProfileUsedExecsScroller.ScrollingDirection = Enum.ScrollingDirection.X
    ProfileUsedExecsScroller.ZIndex = 52
    ProfileUsedExecsScroller.Parent = usedC

    local layout = Instance.new("UIListLayout", ProfileUsedExecsScroller)
    layout.FillDirection = Enum.FillDirection.Horizontal
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.VerticalAlignment = Enum.VerticalAlignment.Center
    layout.Padding = UDim.new(0, 4)

    layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
        ProfileUsedExecsScroller.CanvasSize = UDim2.new(0, layout.AbsoluteContentSize.X + 10, 0, 0)
    end)
end

local ProfileBtnMention = Instance.new("TextButton")
local ProfileBtnAction = Instance.new("TextButton")
local ProfileBtnSpectate = Instance.new("TextButton")
local ProfileBtnCopyLink = Instance.new("TextButton")
do
    local btnsF = Instance.new("Frame")
    btnsF.Size = UDim2.new(1, -32, 0, 110)
    btnsF.Position = UDim2.new(0, 16, 0, 196)
    btnsF.BackgroundTransparency = 1
    btnsF.ZIndex = 51
    btnsF.Parent = ProfileModal

    ProfileBtnMention.Size = UDim2.new(0.5, -4, 0, 32)
    ProfileBtnMention.Position = UDim2.new(0, 0, 0, 0)
    ProfileBtnMention.BackgroundColor3 = HubTheme.accent
    ProfileBtnMention.Text = "💬 Mention in Chat"
    ProfileBtnMention.TextColor3 = Color3.fromRGB(255, 255, 255)
    ProfileBtnMention.Font = HubTheme.fontBold
    ProfileBtnMention.TextSize = 11
    ProfileBtnMention.ZIndex = 52
    ProfileBtnMention.Parent = btnsF
    Instance.new("UICorner", ProfileBtnMention).CornerRadius = UDim.new(0, 4)

    ProfileBtnAction.Size = UDim2.new(0.5, -4, 0, 32)
    ProfileBtnAction.Position = UDim2.new(0.5, 4, 0, 0)
    ProfileBtnAction.BackgroundColor3 = HubTheme.green
    ProfileBtnAction.Text = "⚡ Teleport to User"
    ProfileBtnAction.TextColor3 = Color3.fromRGB(255, 255, 255)
    ProfileBtnAction.Font = HubTheme.fontBold
    ProfileBtnAction.TextSize = 11
    ProfileBtnAction.ZIndex = 52
    ProfileBtnAction.Parent = btnsF
    Instance.new("UICorner", ProfileBtnAction).CornerRadius = UDim.new(0, 4)

    ProfileBtnSpectate.Size = UDim2.new(0.5, -4, 0, 32)
    ProfileBtnSpectate.Position = UDim2.new(0, 0, 0, 38)
    ProfileBtnSpectate.BackgroundColor3 = Color3.fromRGB(43, 45, 49)
    ProfileBtnSpectate.Text = "👁️ Spectate"
    ProfileBtnSpectate.TextColor3 = Color3.fromRGB(220, 222, 226)
    ProfileBtnSpectate.Font = HubTheme.fontBold
    ProfileBtnSpectate.TextSize = 11
    ProfileBtnSpectate.ZIndex = 52
    ProfileBtnSpectate.Parent = btnsF
    Instance.new("UICorner", ProfileBtnSpectate).CornerRadius = UDim.new(0, 4)

    ProfileBtnCopyLink.Size = UDim2.new(0.5, -4, 0, 32)
    ProfileBtnCopyLink.Position = UDim2.new(0.5, 4, 0, 38)
    ProfileBtnCopyLink.BackgroundColor3 = Color3.fromRGB(43, 45, 49)
    ProfileBtnCopyLink.Text = "🔗 Copy Profile URL"
    ProfileBtnCopyLink.TextColor3 = Color3.fromRGB(220, 222, 226)
    ProfileBtnCopyLink.Font = HubTheme.fontBold
    ProfileBtnCopyLink.TextSize = 11
    ProfileBtnCopyLink.ZIndex = 52
    ProfileBtnCopyLink.Parent = btnsF
    Instance.new("UICorner", ProfileBtnCopyLink).CornerRadius = UDim.new(0, 4)

    local backBtn = Instance.new("TextButton")
    backBtn.Size = UDim2.new(1, 0, 0, 26)
    backBtn.Position = UDim2.new(0, 0, 0, 76)
    backBtn.BackgroundTransparency = 1
    backBtn.Text = "Close Profile"
    backBtn.TextColor3 = Color3.fromRGB(148, 155, 164)
    backBtn.Font = HubTheme.font
    backBtn.TextSize = 11
    backBtn.ZIndex = 52
    backBtn.Parent = btnsF
    backBtn.MouseButton1Click:Connect(function() ProfileModal.Visible = false end)
end

local selectTab: (string) -> ()
local currentProfileUser = nil

ProfileBtnMention.MouseButton1Click:Connect(function()
    if not currentProfileUser then return end
    local uName = tostring(currentProfileUser.username or "")
    ProfileModal.Visible = false
    selectTab("global")
    TextBox.Text = "@" .. uName .. " "
    TextBox:CaptureFocus()
end)

function Net.here(user)
    local id=tonumber(user and user.profile_id)
    if not id or id<=0 or not user.current_game then return false end
    local member=Players:GetPlayerByUserId(id)
    return member~=nil and member.Name==user.username
end
function Net.canJoin(user)
    local live=user and Net.rosterMap and Net.rosterMap[tostring(user.user_id)]
    return live and live.user_id~=UserId and live.join_place==PlaceId and live.current_game~=nil and not Net.here(live)
end
function Net.join(user)
    if Net.joining or not Net.canJoin(user) then return end
    local ticket={}
    Net.joining=ticket
    Net.spawn(function()
        local result=Net.call("join_session",{target=user.user_id,place_id=PlaceId})
        if not running or Net.joining~=ticket then return end
        if not result or not result.available or result.place_id~=PlaceId or not Net.canJoin(user)
            or type(result.job_id)~="string" or #result.job_id~=36 or not result.job_id:match("^[%x%-]+$") then
            Net.joining=nil
            showToast("This session is no longer available.",HubTheme.red)
            return
        end
        if result.job_id==JobId then
            Net.joining=nil
            showToast("You're already in this server.",HubTheme.green)
            return
        end
        showToast("Joining "..user.username.."...",HubTheme.green)
        local ok=pcall(function() game:GetService("TeleportService"):TeleportToPlaceInstance(PlaceId,result.job_id,LocalPlayer) end)
        if not ok and Net.joining==ticket then
            Net.joining=nil
            showToast("Could not join this server.",HubTheme.red)
        end
    end)
    task.delay(20,function() if Net.joining==ticket then Net.joining=nil end end)
end
Net.joinFailed=game:GetService("TeleportService").TeleportInitFailed:Connect(function(p,_,_,place)
    if p==LocalPlayer and place==PlaceId and Net.joining then
        Net.joining=nil
        showToast("Join failed. The server may be full or closed.",HubTheme.red)
    end
end)
ProfileBtnAction.Text="Join server"
ProfileBtnAction.Activated:Connect(function() Net.join(currentProfileUser) end)
ProfileBtnAction.Visible = false

ProfileBtnSpectate.MouseButton1Click:Connect(function()
    if not currentProfileUser then return end
    local uName = tostring(currentProfileUser.username or "")
    local p = Players:FindFirstChild(uName)
    if p and spectatePlayer(p) then
        SpectateText.Text = "👁️ Spectating: " .. uName
        SpectateHud.Visible = true
        ProfileModal.Visible = false
        showToast("Spectating " .. uName, HubTheme.accent)
    else
        showToast("Could not spectate target", HubTheme.red)
    end
end)

ProfileBtnCopyLink.MouseButton1Click:Connect(function()
    if not currentProfileUser then return end
    local uId = tonumber(currentProfileUser.user_id) or 0
    local profileUrl = "https://www.roblox.com/users/" .. tostring(uId > 0 and uId or "") .. "/profile"
    if copyToClipboard(profileUrl) then
        showToast("Roblox profile link copied!", HubTheme.green)
    else
        showToast("User ID: " .. tostring(uId), HubTheme.accent)
    end
end)

openUserProfile = function(user)
    if not user then return end
    user=(Net.rosterMap and Net.rosterMap[tostring(user.user_id)]) or user
    currentProfileUser = user
    local uName = tostring(user.username or "Unknown")
    local uId = tonumber(user.user_id) or 0
    local isOnline = isUserOnline(user.updated_at)
    local inSameServer = uId == UserId
    local uExec = uId==UserId and myExecutor or sanitizeExecutor(user.executor)

    Net.avatar(ProfileAvatar, uId, uName, user.profile_id)
    ProfileName.Text = uName

    ProfileExecBadge.Visible = uExec ~= "Unknown"
    ProfileExecBadge.BackgroundColor3 = getExecutorBadgeColor(uExec)
    ProfileExecText.Text = " ⚙️ " .. uExec .. " "

    if user.is_admin == true then
        ProfileRole.Text = "👑 Network Administrator"
        ProfileRole.TextColor3 = Color3.fromRGB(255, 235, 59)
    elseif user.is_sub_admin == true then
        ProfileRole.Text = "🛡️ Sub-Admin / Moderator"
        ProfileRole.TextColor3 = Color3.fromRGB(168, 85, 247)
    elseif uId == UserId then
        ProfileRole.Text = "👤 You (Current Client)"
        ProfileRole.TextColor3 = HubTheme.accent
    else
        ProfileRole.Text = isOnline and "🟢 Community Member" or "⚪ Offline User"
        ProfileRole.TextColor3 = isOnline and HubTheme.green or Color3.fromRGB(148, 155, 164)
    end

    for _, ch in ipairs(ProfileUsedExecsScroller:GetChildren()) do
        if ch:IsA("Frame") then ch:Destroy() end
    end

    local usedExecList = inSameServer and getUserExecutorsList(uName) or {}
    if #usedExecList == 0 and uExec ~= "Unknown" then
        table.insert(usedExecList, { name = uExec, count = 1 })
    end

    for _, it in ipairs(usedExecList) do
        local pill = Instance.new("Frame")
        pill.Size = UDim2.new(0, 0, 1, 0)
        pill.AutomaticSize = Enum.AutomaticSize.X
        pill.BackgroundColor3 = getExecutorBadgeColor(it.name)
        pill.BorderSizePixel = 0
        pill.ZIndex = 53
        pill.Parent = ProfileUsedExecsScroller
        Instance.new("UICorner", pill).CornerRadius = UDim.new(0, 4)

        local pillText = Instance.new("TextLabel")
        pillText.Size = UDim2.new(0, 0, 1, 0)
        pillText.AutomaticSize = Enum.AutomaticSize.X
        pillText.BackgroundTransparency = 1
        pillText.Font = HubTheme.fontBold
        pillText.TextSize = 9
        pillText.TextColor3 = Color3.fromRGB(255, 255, 255)
        local countStr = it.count > 1 and (" (" .. it.count .. "x)") or ""
        pillText.Text = " ⚙️ " .. it.name .. countStr .. " "
        pillText.ZIndex = 54
        pillText.Parent = pill
    end

    local execHistoryStrings = {}
    for _, it in ipairs(usedExecList) do
        table.insert(execHistoryStrings, it.name .. (it.count > 1 and (" (x" .. it.count .. ")") or ""))
    end
    local execHistoryStr = #execHistoryStrings>0 and table.concat(execHistoryStrings, ", ") or "Not recorded"

    local serverText = inSameServer and "<font color='rgb(88,101,242)'><b>In this server</b></font>" or "<font color='rgb(148,155,164)'>Not shared</font>"
    if Net.canJoin(user) then serverText="Join available" elseif isOnline and Net.here(user) then serverText="In this server" end
    ProfileDetailsText.Text = string.format(
        "<b>User ID:</b> %s\n<b>Game:</b> %s\n<b>Current Executor:</b> %s\n<b>Executor history:</b> %s\n<b>Location:</b> %s\n<b>Status:</b> %s",
        tostring(user.profile_id and user.profile_id > 0 and user.profile_id or uId > 0 and uId or "Not shared"),
        sanitizeText(inSameServer and gameName or user.current_game or "Game not shared"),
        uExec=="Unknown" and (isOnline and "Not shared" or "Offline") or sanitizeText(uExec),
        sanitizeText(execHistoryStr),
        serverText,
        isOnline and "<font color='rgb(35,165,90)'>Online</font>" or ("Last seen: " .. tostring(user.updated_at or "Unknown"))
    )

    ProfileBtnAction.Visible = Net.canJoin(user)==true
    ProfileBtnSpectate.Visible = false

    ProfileModal.Visible = true
end

local fetchChat: (boolean) -> ()
local fetchUsers: (boolean, boolean?) -> ()
local refreshUIList: (any) -> ()
local refreshChatUI: (any, any) -> ()
local isFetchingChat = false
local isFetchingUsers = false

selectTab = function(tab)
    currentTab = tab
    local allSideBtns = { ChannelUsers, ChannelServerChat, ChannelGlobalChat, ChannelHistory, ChannelExecPanel }
    for _, b in ipairs(allSideBtns) do
        b.BackgroundColor3 = Color3.fromRGB(22, 24, 33)
        b.BackgroundTransparency = 1
        local acc = b:FindFirstChild("TabAccent"); if acc then acc.Visible = false end
        local ico = b:FindFirstChild("TabIcon"); if ico then ico.ImageColor3 = Color3.fromRGB(148, 155, 168) end
        local lbl = b:FindFirstChild("TabLabel")
        if lbl then lbl.TextColor3 = Color3.fromRGB(148, 155, 168) else b.TextColor3 = Color3.fromRGB(148, 155, 168) end
    end
    UsersView.Visible = false; ChatView.Visible = false; HistoryView.Visible = false; ExecPanelFrame.Visible = false; ProfileModal.Visible = false

    local activeBtn = nil
    if tab == "users" then
        activeBtn = ChannelUsers
        UsersView.Visible = true
        refreshUIList(searchQuery~="" and Net.results or cachedUsersData)
        if fetchUsers then fetchUsers(true) end
    elseif tab == "server" then
        activeBtn = ChannelServerChat
        TextBox.PlaceholderText = "Message #server-chat... (Press Enter)"
        ChatChannelTitle.Text = "🎮 # server-chat"
        ChatChannelDesc.Text = "Private room • membership is not verified by Roblox"
        ChatView.Visible = true
        refreshChatUI(Net.channel().messages, cachedAdminPool)
        if fetchChat then fetchChat(true) end
    elseif tab == "global" then
        activeBtn = ChannelGlobalChat
        TextBox.PlaceholderText = "Message #global-cross-chat... (Press Enter)"
        ChatChannelTitle.Text = "💬 # global-cross-chat"
        ChatChannelDesc.Text = "Cross-game network communication"
        ChatView.Visible = true
        refreshChatUI(Net.channel().messages, cachedAdminPool)
        if fetchChat then fetchChat(true) end
    elseif tab == "history" then
        activeBtn = ChannelHistory
        HistoryView.Visible = true
        if Net.history then Net.history() end
    elseif tab == "exec" then
        activeBtn = ChannelExecPanel
        ExecPanelFrame.Visible = true
    end

    if activeBtn then
        activeBtn.BackgroundColor3 = Color3.fromRGB(26, 28, 38)
        activeBtn.BackgroundTransparency = 0.25
        local acc = activeBtn:FindFirstChild("TabAccent"); if acc then acc.BackgroundColor3 = HubTheme.accent; acc.Visible = true end
        local ico = activeBtn:FindFirstChild("TabIcon"); if ico then ico.ImageColor3 = HubTheme.accent end
        local lbl = activeBtn:FindFirstChild("TabLabel")
        if lbl then lbl.TextColor3 = Color3.fromRGB(255, 255, 255) else activeBtn.TextColor3 = Color3.fromRGB(255, 255, 255) end
    end
end

ChannelUsers.MouseButton1Click:Connect(function() selectTab("users") end)
ChannelServerChat.MouseButton1Click:Connect(function() selectTab("server") end)
ChannelGlobalChat.MouseButton1Click:Connect(function() selectTab("global") end)
ChannelHistory.MouseButton1Click:Connect(function() selectTab("history") end)
ChannelExecPanel.MouseButton1Click:Connect(function() selectTab("exec") end)

local function createCategoryHeader(titleText, color)
    local Header = Instance.new("Frame")
    Header.Size = UDim2.new(1, -6, 0, 22)
    Header.BackgroundTransparency = 1
    Header.Parent = UsersScroller

    local Label = Instance.new("TextLabel")
    Label.Size = UDim2.new(1, 0, 1, 0)
    Label.BackgroundTransparency = 1
    Label.Text = string.upper(titleText)
    Label.TextColor3 = color or Color3.fromRGB(148, 155, 164)
    Label.Font = HubTheme.fontBold
    Label.TextSize = 10
    Label.TextXAlignment = Enum.TextXAlignment.Left
    Label.Parent = Header
end

Net.publicSession=false
pcall(function() Net.publicSession=game.PrivateServerId=="" and JobId~="" end)
local function createUserRow(user, online)
    local uName = tostring(user.username or "Unknown")
    local uId = tonumber(user.user_id) or 0
    local uExec = uId==UserId and myExecutor or sanitizeExecutor(user.executor)
    if tonumber(user.profile_id) and user.profile_id>0 then cachedUserIds[uName]=user.profile_id end

    local inSameServer = uId == UserId
    local PlayerRow = Instance.new("Frame")
    PlayerRow.Size = UDim2.new(1, -6, 0, 48)
    PlayerRow.BackgroundColor3 = online and Color3.fromRGB(18, 20, 28) or Color3.fromRGB(11, 12, 16)
    PlayerRow.BackgroundTransparency = 0.25
    PlayerRow.BorderSizePixel = 0
    PlayerRow.Parent = UsersScroller
    Instance.new("UICorner", PlayerRow).CornerRadius = UDim.new(0, 6)
    do
        local pg = Instance.new("UIGradient", PlayerRow)
        pg.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(188, 192, 208))
        pg.Rotation = 90
        local ps = Instance.new("UIStroke", PlayerRow)
        ps.Color = inSameServer and HubTheme.accent or Color3.fromRGB(34, 36, 48)
        ps.Transparency = inSameServer and 0.35 or 0.25
        ps.Thickness = 1
        PlayerRow.MouseEnter:Connect(function()
            PlayerRow.BackgroundTransparency = 0.10
            ps.Transparency = 0.05
        end)
        PlayerRow.MouseLeave:Connect(function()
            PlayerRow.BackgroundTransparency = 0.25
            ps.Transparency = inSameServer and 0.35 or 0.25
        end)
    end

    local AvatarImg = Instance.new("ImageButton")
    AvatarImg.Size = UDim2.new(0, 34, 0, 34)
    AvatarImg.Position = UDim2.new(0, 8, 0, 7)
    AvatarImg.BackgroundColor3 = HubTheme.windowBg
    AvatarImg.BorderSizePixel = 0
    Net.avatar(AvatarImg, uId, uName, user.profile_id)
    AvatarImg.Parent = PlayerRow
    Instance.new("UICorner", AvatarImg).CornerRadius = UDim.new(1, 0)

    local StatusDot = Instance.new("Frame")
    StatusDot.Size = UDim2.new(0, 9, 0, 9)
    StatusDot.Position = UDim2.new(1, -8, 1, -8)
    StatusDot.BackgroundColor3 = online and HubTheme.green or Color3.fromRGB(120, 125, 134)
    StatusDot.BorderSizePixel = 0
    StatusDot.Parent = AvatarImg
    Instance.new("UICorner", StatusDot).CornerRadius = UDim.new(1, 0)

    AvatarImg.MouseButton1Click:Connect(function()
        openUserProfile(user)
    end)

    local NameContainer = Instance.new("Frame")
    NameContainer.Size = UDim2.new(0.6, -40, 0, 20)
    NameContainer.Position = UDim2.new(0, 50, 0, 4)
    NameContainer.BackgroundTransparency = 1
    NameContainer.Parent = PlayerRow

    local NameContLayout = Instance.new("UIListLayout", NameContainer)
    NameContLayout.FillDirection = Enum.FillDirection.Horizontal
    NameContLayout.VerticalAlignment = Enum.VerticalAlignment.Center
    NameContLayout.Padding = UDim.new(0, 6)

    local NameLabel = Instance.new("TextButton")
    NameLabel.Size = UDim2.new(0, 0, 1, 0)
    NameLabel.AutomaticSize = Enum.AutomaticSize.X
    NameLabel.BackgroundTransparency = 1
    NameLabel.Font = HubTheme.fontSemibold
    NameLabel.TextSize = 13
    NameLabel.TextXAlignment = Enum.TextXAlignment.Left
    NameLabel.AutoButtonColor = true

    if user.is_admin == true then
        NameLabel.TextColor3 = Color3.fromRGB(255, 235, 59)
        NameLabel.Text = "👑 " .. uName
    elseif user.is_sub_admin == true then
        NameLabel.TextColor3 = Color3.fromRGB(168, 85, 247)
        NameLabel.Text = "🛡️ " .. uName
    elseif uId == UserId then
        NameLabel.TextColor3 = HubTheme.accent
        NameLabel.Text = uName .. " (You)"
    else
        NameLabel.TextColor3 = online and Color3.fromRGB(242, 243, 245) or Color3.fromRGB(130, 135, 145)
        NameLabel.Text = uName
    end
    NameLabel.Parent = NameContainer

    NameLabel.MouseButton1Click:Connect(function()
        selectTab(currentTab == "users" and "global" or currentTab)
        local mention = "@" .. uName .. " "
        if string.find(TextBox.Text, mention, 1, true) == nil then
            if TextBox.Text == "" or string.sub(TextBox.Text, -1) == " " then
                TextBox.Text = TextBox.Text .. mention
            else
                TextBox.Text = TextBox.Text .. " " .. mention
            end
        end
        TextBox:CaptureFocus()
        pcall(function() TextBox.CursorPosition = #TextBox.Text + 1 end)
        showToast("Mentioning @" .. uName, HubTheme.accent)
    end)

    local RowExecBadge = Instance.new("Frame")
    RowExecBadge.Size = UDim2.new(0, 0, 0, 16)
    RowExecBadge.AutomaticSize = Enum.AutomaticSize.X
    RowExecBadge.Visible = uExec ~= "Unknown"
    RowExecBadge.BackgroundColor3 = getExecutorBadgeColor(uExec)
    RowExecBadge.BorderSizePixel = 0
    RowExecBadge.Parent = NameContainer
    Instance.new("UICorner", RowExecBadge).CornerRadius = UDim.new(0, 4)

    local RowExecText = Instance.new("TextLabel")
    RowExecText.Size = UDim2.new(0, 0, 1, 0)
    RowExecText.AutomaticSize = Enum.AutomaticSize.X
    RowExecText.BackgroundTransparency = 1
    RowExecText.Font = HubTheme.fontBold
    RowExecText.TextSize = 9
    RowExecText.TextColor3 = Color3.fromRGB(255, 255, 255)
    RowExecText.Text = " ⚙️ " .. uExec .. " "
    RowExecText.Parent = RowExecBadge

    local Subtitle = Instance.new("TextLabel")
    Subtitle.Size = UDim2.new(1, -118, 0, 16)
    Subtitle.Position = UDim2.new(0, 50, 0, 25)
    Subtitle.BackgroundTransparency = 1
    Subtitle.Font = HubTheme.font
    Subtitle.TextSize = 10
    Subtitle.TextXAlignment = Enum.TextXAlignment.Left
    Subtitle.TextTruncate = Enum.TextTruncate.AtEnd

    if online then
        if inSameServer then
            Subtitle.Text = gameName .. (JobId~="" and (" • Server "..JobId:sub(1,8)) or "")
            Subtitle.TextColor3 = HubTheme.accent
        else
            Subtitle.Text = Net.here(user) and ("In this server • "..gameName) or user.current_game and ("Playing • "..user.current_game) or "Game not shared"
            Subtitle.TextColor3 = Color3.fromRGB(120, 125, 134)
        end
    else
        Subtitle.Text = (not user.updated_at or user.updated_at=="1970-01-01T00:00:00Z") and "Offline" or "Last seen: "..user.updated_at
        Subtitle.TextColor3 = Color3.fromRGB(90, 94, 102)
    end
    Subtitle.Parent = PlayerRow

    if online and ((inSameServer and Net.supportsJoin and Net.publicSession) or Net.canJoin(user)) then
        local btn=Instance.new("TextButton")
        btn.Size=UDim2.fromOffset(92,26)
        btn.Position=UDim2.new(1,-102,0,11)
        btn.Font=HubTheme.fontBold
        btn.TextSize=11
        btn.TextColor3=Color3.new(1,1,1)
        btn.BorderSizePixel=0
        btn.Parent=PlayerRow
        Instance.new("UICorner",btn).CornerRadius=UDim.new(0,4)
        Subtitle.Size=UDim2.new(1,-158,0,16)
        local function refresh()
            btn.Text=inSameServer and (Net.allowJoin and "Stop joins" or "Allow joins") or "Join server"
            btn.BackgroundColor3=inSameServer and not Net.allowJoin and HubTheme.accent or HubTheme.green
        end
        refresh()
        btn.Activated:Connect(function()
            if not inSameServer then Net.join(user);return end
            if not Net.allowJoin and (not Config.shareGame or not Config.shareGame()) then
                showToast("Turn off Hide game in Chat first.",HubTheme.red)
                return
            end
            if not Net.allowJoin and (Net.confirmJoinUntil or 0)<os.clock() then
                Net.confirmJoinUntil=os.clock()+6
                showToast("Members can join this server and read server chat. Tap again to allow.",HubTheme.accent)
                return
            end
            Net.confirmJoinUntil=nil
            Net.allowJoin=not Net.allowJoin
            refresh()
            showToast(Net.allowJoin and "Members can join this server and access its server chat." or "Server joins turned off.",HubTheme.accent)
            if VH.refreshChatActivity then VH.refreshChatActivity() end
        end)
    end
end

function Net.buildRows(onlineList, offlineList, addOnline)
    Net.listGeneration += 1
    local generation = Net.listGeneration
    Net.spawn(function()
        local started, built = os.clock(), 0
        local function ready()
            if built >= 5 or (built > 0 and os.clock()-started >= 0.002) then
                task.wait()
                started, built = os.clock(), 0
            end
            if not running or generation ~= Net.listGeneration then return false end
            if not WindowFrame.Visible or not BodyFrame.Visible or not ScreenGui.Enabled or currentTab ~= "users" then
                pendingUsersRedraw = true
                return false
            end
            built += 1
            return true
        end
        for _, user in ipairs(onlineList) do
            if not ready() then return end
            addOnline(user)
        end
        if #offlineList > 0 then
            if not ready() then return end
            local title = (IsAdmin or IsSubAdmin) and "Offline Registry (Admin History)" or "Offline Registry"
            createCategoryHeader(title .. " — " .. #offlineList, Color3.fromRGB(110,115,122))
            for _, user in ipairs(offlineList) do
                if not ready() then return end
                createUserRow(user, false)
            end
        end
    end)
end

refreshUIList = function(data)
    if not data then return end
    if not WindowFrame.Visible or not BodyFrame.Visible or not ScreenGui.Enabled or currentTab ~= "users" then
        pendingUsersRedraw = true
        return
    end

    local onlineList = {}
    local offlineList = {}
    local seen = {}
    local q = string.lower(searchQuery)

    for _, user in ipairs(data) do
        local uName = tostring(user.username or "Unknown")
        local key=user.profile_id or user.user_id
        if not seen[key] then
            seen[key] = true
            local gameStr = string.lower(tostring(user.current_game or ""))
            local execStr = string.lower(tostring(user.executor or ""))
            local nameStr = string.lower(uName)

            local matches = (q == "") or string.find(nameStr, q, 1, true) or string.find(gameStr, q, 1, true) or string.find(execStr, q, 1, true)
            if matches then
                if isUserOnline(user.updated_at) then
                    table.insert(onlineList, user)
                else
                    table.insert(offlineList, user)
                end
            end
        end
    end

    local keys={searchQuery,tostring(IsAdmin or IsSubAdmin),tostring(Net.total),tostring(Net.onlineCount),tostring(Net.offlineDone)}
    for _,list in ipairs({onlineList,offlineList}) do
        table.insert(keys,tostring(#list))
        for _,u in ipairs(list) do
            table.insert(keys,table.concat({tostring(u.user_id),u.username,tostring(u.executor),tostring(u.current_game),tostring(u.join_place),tostring(u.join_place and Net.here(u)),tostring(u.profile_id),tostring(Net.supportsJoin),tostring(Net.allowJoin),tostring(u.is_admin),tostring(u.is_sub_admin)},"/"))
        end
    end
    local sig=table.concat(keys,"|")
    if sig == lastUsersSignature and not pendingUsersRedraw then
        return
    end
    lastUsersSignature = sig
    pendingUsersRedraw = false

    for _, child in ipairs(UsersScroller:GetChildren()) do if child:IsA("Frame") then child:Destroy() end end
    for _, child in ipairs(TargetScroller:GetChildren()) do if child:IsA("TextButton") then child:Destroy() end end

    if Net.more then Net.more:Destroy(); Net.more=nil end
    local online=Net.onlineCount or #onlineList
    OnlineCounterText.Text = not Net.identityOK and Net.status or not Net.rosterVersion and "Syncing..." or searchQuery~="" and (tostring(#onlineList+#offlineList).." matches")
        or string.format("● %d Online • %s Joined", online, tostring(Net.total or "—"))
    local usersLbl = ChannelUsers and ChannelUsers:FindFirstChild("TabLabel")
    if usersLbl then
        usersLbl.Text = string.format("users-network (%d)", online)
    end

    createCategoryHeader("Online Network — " .. #onlineList, HubTheme.green)
    Net.buildRows(onlineList, offlineList, function(user)
        createUserRow(user, true)

        local uName = tostring(user.username or "Unknown")
        if user.user_id ~= UserId then
            local TargetSelectorBtn = Instance.new("TextButton")
            TargetSelectorBtn.Size = UDim2.new(1, -10, 0, 34)
            TargetSelectorBtn.BackgroundColor3 = (SelectedTarget == uName) and HubTheme.cardHover or HubTheme.cardBg
            TargetSelectorBtn.Text = "      🟢 " .. uName
            TargetSelectorBtn.TextColor3 = Color3.fromRGB(219, 222, 225)
            TargetSelectorBtn.Font = HubTheme.fontSemibold
            TargetSelectorBtn.TextSize = 11
            TargetSelectorBtn.TextXAlignment = Enum.TextXAlignment.Left
            TargetSelectorBtn.Parent = TargetScroller
            Instance.new("UICorner", TargetSelectorBtn).CornerRadius = UDim.new(0, 4)

            local targetThumb = Instance.new("ImageLabel")
            targetThumb.Size = UDim2.new(0, 22, 0, 22)
            targetThumb.Position = UDim2.new(0, 6, 0.5, -11)
            targetThumb.BackgroundTransparency = 1
            Net.avatar(targetThumb, user.user_id, uName, user.profile_id)
            targetThumb.Parent = TargetSelectorBtn
            Instance.new("UICorner", targetThumb).CornerRadius = UDim.new(1, 0)

            TargetSelectorBtn.MouseButton1Click:Connect(function()
                SelectedTarget = uName
                ActiveTargetTitle.Text = "Selected Target: " .. uName
                for _, btn in ipairs(TargetScroller:GetChildren()) do
                    if btn:IsA("TextButton") then btn.BackgroundColor3 = HubTheme.cardBg end
                end
                TargetSelectorBtn.BackgroundColor3 = HubTheme.cardHover
            end)
        end
    end)
    if searchQuery=="" and not Net.offlineDone then
        local more=Instance.new("TextButton")
        more.Name="OfflinePage"
        more.Size=UDim2.new(1,-10,0,32)
        more.BackgroundColor3=HubTheme.cardBg
        more.BorderSizePixel=0
        more.TextColor3=Color3.fromRGB(217,220,230)
        more.Font=HubTheme.fontSemibold
        more.TextSize=12
        more.Text="Load Offline Users"
        more.LayoutOrder=1000000
        more.Parent=UsersScroller
        Instance.new("UICorner",more).CornerRadius=UDim.new(0,4)
        more.Activated:Connect(function()
            if not Net.queuedOffline then fetchUsers(true,true) end
        end)
        Net.more=more
    end
end

SearchBox:GetPropertyChangedSignal("Text"):Connect(function()
    searchQuery=SearchBox.Text:match("^%s*(.-)%s*$")
    Net.searchVersion+=1
    local version=Net.searchVersion
    pendingUsersRedraw=true
    Net.searchPending=searchQuery~=""
    Net.results={}
    if not Net.searchPending then
        refreshUIList(cachedUsersData)
        fetchUsers(true)
        return
    end
    Net.spawn(function()
        task.wait(1)
        if running and version==Net.searchVersion then
            Net.searchPending=false
            fetchUsers(true)
        end
    end)
end)
SearchClearBtn.MouseButton1Click:Connect(function() SearchBox.Text="" end)

function Net.canDelete(msg)
    return Net.identityOK==true and msg.can_delete==true and type(msg.id)=="number" and (IsAdmin or IsSubAdmin)
end

refreshChatUI = function(messages, adminPool)
    if not messages then return end
    cachedAdminPool = adminPool or cachedAdminPool
    if not WindowFrame.Visible or (currentTab ~= "server" and currentTab ~= "global") then
        return
    end

    local changed = Net.renderedChannel ~= currentTab
    local repaint = Net.repaintAuthors and not changed
    Net.repaintAuthors = false
    local scrollEnd = changed or ChatScrolling.AbsoluteCanvasSize.Y - ChatScrolling.AbsoluteWindowSize.Y - ChatScrolling.CanvasPosition.Y < 36
    local keep = {}
    for _, msg in ipairs(messages) do keep[tostring(msg.id)] = true end
    for key, frame in pairs(Net.frames) do
        if changed or repaint or not keep[key] or deletedMessageIds[key] or not frame.Parent then
            frame:Destroy()
            Net.frames[key] = nil
        end
    end
    Net.renderedChannel = currentTab
    local hasMention, added = false, false

    for _, msg in ipairs(messages) do
        local msgKey = tostring(msg.id or (tostring(msg.username or "") .. "_" .. tostring(msg.created_at or "") .. "_" .. tostring(msg.message or "")))
        if Net.frames[msgKey] or deletedMessageIds[msgKey] then
            continue
        end
        local uName = tostring(msg.username or "Unknown")
        local displayMsg = sanitizeText(msg.message)
        local timeStr = formatIsoToTime(msg.created_at)
        local isMentioned = string.find(string.lower(displayMsg), "@" .. string.lower(Username), 1, true) ~= nil
        if isMentioned and uName ~= Username then hasMention = true end

        local uExec = msg.user_id==UserId and myExecutor or sanitizeExecutor(msg.executor)

        local MsgFrame = Instance.new("Frame")
        MsgFrame.Size = UDim2.new(1, 0, 0, 0)
        MsgFrame.AutomaticSize = Enum.AutomaticSize.Y
        MsgFrame.BackgroundColor3 = isMentioned and Color3.fromRGB(48, 40, 24) or Color3.fromRGB(13, 14, 21)
        MsgFrame.BackgroundTransparency = isMentioned and 0.28 or 0.56
        MsgFrame.BorderSizePixel = 0
        MsgFrame.Parent = ChatScrolling
        Net.frames[msgKey] = MsgFrame
        added = true
        Instance.new("UICorner", MsgFrame).CornerRadius = UDim.new(0, 6)
        local ms = Instance.new("UIStroke", MsgFrame)
        ms.Color = isMentioned and HubTheme.yellow or Color3.fromRGB(30, 32, 44)
        ms.Transparency = isMentioned and 0.35 or 0.45
        ms.Thickness = 1

        local pad = Instance.new("UIPadding", MsgFrame)
        pad.PaddingTop = UDim.new(0, 4)
        pad.PaddingBottom = UDim.new(0, 4)
        pad.PaddingLeft = UDim.new(0, 6)
        pad.PaddingRight = UDim.new(0, 6)

        if isMentioned then
            local accent = Instance.new("Frame")
            accent.Size = UDim2.new(0, 3, 1, 0)
            accent.Position = UDim2.new(0, -6, 0, 0)
            accent.BackgroundColor3 = HubTheme.yellow
            accent.BorderSizePixel = 0
            accent.Parent = MsgFrame
        end

        local AvatarBtn = Instance.new("ImageButton")
        AvatarBtn.Size = UDim2.new(0, 32, 0, 32)
        AvatarBtn.Position = UDim2.new(0, 0, 0, 0)
        AvatarBtn.BackgroundColor3 = HubTheme.sidebarBg
        AvatarBtn.BorderSizePixel = 0
        Net.avatar(AvatarBtn, msg.user_id, uName, msg.profile_id)
        AvatarBtn.Parent = MsgFrame
        Instance.new("UICorner", AvatarBtn).CornerRadius = UDim.new(1, 0)

        AvatarBtn.MouseButton1Click:Connect(function()
            local found = nil
            for _, u in ipairs(cachedUsersData) do
                if u.user_id == msg.user_id then
                    found = u
                    break
                end
            end
            if not found then
                found = {
                    username = uName,
                    user_id = msg.user_id or 0,
                    is_admin = (msg.role=="admin" or msg.role=="moderator") or false,
                    updated_at = msg.created_at,
                    profile_id = msg.profile_id,
                    executor = uExec,
                    job_id = msg.job_id or "none",
                    place_id = PlaceId
                }
            end
            openUserProfile(found)
        end)

        local ContentFrame = Instance.new("Frame")
        ContentFrame.Size = UDim2.new(1, -40, 0, 0)
        ContentFrame.Position = UDim2.new(0, 40, 0, 0)
        ContentFrame.AutomaticSize = Enum.AutomaticSize.Y
        ContentFrame.BackgroundTransparency = 1
        ContentFrame.Parent = MsgFrame

        local contentLayout = Instance.new("UIListLayout", ContentFrame)
        contentLayout.SortOrder = Enum.SortOrder.LayoutOrder
        contentLayout.Padding = UDim.new(0, 2)

        local HeaderLine = Instance.new("Frame")
        HeaderLine.LayoutOrder = 1
        HeaderLine.Size = UDim2.new(1, 0, 0, 18)
        HeaderLine.BackgroundTransparency = 1
        HeaderLine.Parent = ContentFrame

        local HeaderLayout = Instance.new("UIListLayout", HeaderLine)
        HeaderLayout.FillDirection = Enum.FillDirection.Horizontal
        HeaderLayout.VerticalAlignment = Enum.VerticalAlignment.Center
        HeaderLayout.SortOrder = Enum.SortOrder.LayoutOrder
        HeaderLayout.Padding = UDim.new(0, 6)

        local NameBtn = Instance.new("TextButton")
        NameBtn.LayoutOrder = 1
        NameBtn.Size = UDim2.new(0, 0, 1, 0)
        NameBtn.AutomaticSize = Enum.AutomaticSize.X
        NameBtn.BackgroundTransparency = 1
        NameBtn.Font = HubTheme.fontBold
        NameBtn.TextSize = 12
        NameBtn.TextXAlignment = Enum.TextXAlignment.Left
        NameBtn.ZIndex = 4
        NameBtn.AutoButtonColor = true

        local originalNameCol = Color3.fromRGB(242, 243, 245)
        if (msg.role=="admin" or msg.role=="moderator") then
            originalNameCol = Color3.fromRGB(255, 235, 59)
            NameBtn.Text = "👑 " .. uName
        elseif msg.user_id == UserId then
            originalNameCol = HubTheme.accent
            NameBtn.Text = uName
        else
            NameBtn.Text = uName
        end
        NameBtn.TextColor3 = originalNameCol
        NameBtn.Parent = HeaderLine

        NameBtn.MouseEnter:Connect(function()
            NameBtn.TextColor3 = HubTheme.accent
        end)
        NameBtn.MouseLeave:Connect(function()
            NameBtn.TextColor3 = originalNameCol
        end)

        NameBtn.MouseButton1Click:Connect(function()
            local mention = "@" .. uName .. " "
            if string.find(TextBox.Text, mention, 1, true) == nil then
                if TextBox.Text == "" or string.sub(TextBox.Text, -1) == " " then
                    TextBox.Text = TextBox.Text .. mention
                else
                    TextBox.Text = TextBox.Text .. " " .. mention
                end
            end
            TextBox:CaptureFocus()
            pcall(function()
                TextBox.CursorPosition = #TextBox.Text + 1
            end)
            showToast("Mentioning @" .. uName, HubTheme.accent)
        end)

        local ChatExecBadge = Instance.new("Frame")
        ChatExecBadge.LayoutOrder = 2
        ChatExecBadge.Size = UDim2.new(0, 0, 0, 15)
        ChatExecBadge.AutomaticSize = Enum.AutomaticSize.X
        ChatExecBadge.Visible = uExec ~= "Unknown"
        ChatExecBadge.BackgroundColor3 = getExecutorBadgeColor(uExec)
        ChatExecBadge.BorderSizePixel = 0
        ChatExecBadge.Parent = HeaderLine
        Instance.new("UICorner", ChatExecBadge).CornerRadius = UDim.new(0, 3)

        local ChatExecText = Instance.new("TextLabel")
        ChatExecText.Size = UDim2.new(0, 0, 1, 0)
        ChatExecText.AutomaticSize = Enum.AutomaticSize.X
        ChatExecText.BackgroundTransparency = 1
        ChatExecText.Font = HubTheme.fontBold
        ChatExecText.TextSize = 9
        ChatExecText.TextColor3 = Color3.fromRGB(255, 255, 255)
        ChatExecText.Text = " ⚙️ " .. uExec .. " "
        ChatExecText.Parent = ChatExecBadge

        local TimeLabel = Instance.new("TextLabel")
        TimeLabel.LayoutOrder = 3
        TimeLabel.Size = UDim2.new(0, 0, 1, 0)
        TimeLabel.AutomaticSize = Enum.AutomaticSize.X
        TimeLabel.BackgroundTransparency = 1
        TimeLabel.Text = timeStr
        TimeLabel.TextColor3 = Color3.fromRGB(120, 125, 134)
        TimeLabel.Font = HubTheme.font
        TimeLabel.TextSize = 10
        TimeLabel.Parent = HeaderLine

        local ReplyBtn = Instance.new("TextButton")
        ReplyBtn.LayoutOrder = 4
        ReplyBtn.Size = UDim2.new(0, 48, 0, 16)
        ReplyBtn.BackgroundColor3 = Color3.fromRGB(24, 28, 38)
        ReplyBtn.BackgroundTransparency = 0.2
        ReplyBtn.BorderSizePixel = 0
        ReplyBtn.Font = HubTheme.fontBold
        ReplyBtn.TextSize = 10
        ReplyBtn.TextColor3 = Color3.fromRGB(160, 175, 205)
        ReplyBtn.Text = "↩ Reply"
        ReplyBtn.ZIndex = 5
        ReplyBtn.AutoButtonColor = true
        ReplyBtn.Parent = HeaderLine
        Instance.new("UICorner", ReplyBtn).CornerRadius = UDim.new(0, 3)

        ReplyBtn.MouseEnter:Connect(function()
            ReplyBtn.BackgroundColor3 = HubTheme.accent
            ReplyBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
            ReplyBtn.BackgroundTransparency = 0
        end)
        ReplyBtn.MouseLeave:Connect(function()
            ReplyBtn.BackgroundColor3 = Color3.fromRGB(24, 28, 38)
            ReplyBtn.TextColor3 = Color3.fromRGB(160, 175, 205)
            ReplyBtn.BackgroundTransparency = 0.2
        end)

        ReplyBtn.MouseButton1Click:Connect(function()
            setReplyingTo(uName, displayMsg)
        end)

        if Net.canDelete(msg) then
            local DelBtn = Instance.new("TextButton")
            DelBtn.LayoutOrder = 5
            DelBtn.Size = UDim2.new(0, 18, 0, 16)
            DelBtn.BackgroundColor3 = Color3.fromRGB(36, 20, 24)
            DelBtn.BackgroundTransparency = 0.3
            DelBtn.BorderSizePixel = 0
            DelBtn.Font = HubTheme.fontBold
            DelBtn.TextSize = 11
            DelBtn.TextColor3 = Color3.fromRGB(240, 96, 108)
            DelBtn.Text = "X"
            DelBtn.ZIndex = 5
            DelBtn.AutoButtonColor = true
            DelBtn.Parent = HeaderLine
            Instance.new("UICorner", DelBtn).CornerRadius = UDim.new(0, 3)

            DelBtn.MouseEnter:Connect(function()
                DelBtn.BackgroundColor3 = Color3.fromRGB(220, 38, 38)
                DelBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
                DelBtn.BackgroundTransparency = 0
            end)
            DelBtn.MouseLeave:Connect(function()
                DelBtn.BackgroundColor3 = Color3.fromRGB(36, 20, 24)
                DelBtn.TextColor3 = Color3.fromRGB(240, 96, 108)
                DelBtn.BackgroundTransparency = 0.3
            end)

            DelBtn.MouseButton1Click:Connect(function()
                if Net.deleting or not Net.canDelete(msg) then return end
                Net.deleting = true
                local result,reason = Net.call("delete",{id=msg.id})
                Net.deleting = false
                if not running then return end
                if not result or result.ok~=true then
                    showToast("Delete failed: "..tostring(reason or "Not confirmed"),HubTheme.red)
                    return
                end
                deletedMessageIds[msgKey] = true
                Net.frames[msgKey] = nil
                MsgFrame:Destroy()
                pcall(function()
                    local l = ChatScrolling:FindFirstChildOfClass("UIListLayout")
                    if l then
                        ChatScrolling.CanvasSize = UDim2.new(0, 0, 0, l.AbsoluteContentSize.Y + 8)
                    end
                end)
                showToast("Message deleted for everyone", HubTheme.accent)
            end)
        end

        local isReply, replyUser, replySnippet, msgBody = false, nil, nil, displayMsg
        local rUser, rSnip, rText = string.match(displayMsg, "^%[reply:@([^:]+):([^%]]-)%]%s*(.*)$")
        if rUser and rSnip then
            isReply = true
            replyUser = rUser
            replySnippet = rSnip
            msgBody = rText or ""
        end

        if isReply then
            local ReplyLine = Instance.new("Frame")
            ReplyLine.LayoutOrder = 2
            ReplyLine.Size = UDim2.new(1, 0, 0, 15)
            ReplyLine.BackgroundTransparency = 1
            ReplyLine.Parent = ContentFrame

            local ReplyLabel = Instance.new("TextLabel")
            ReplyLabel.Size = UDim2.new(1, 0, 1, 0)
            ReplyLabel.BackgroundTransparency = 1
            ReplyLabel.Font = HubTheme.font
            ReplyLabel.TextSize = 10
            ReplyLabel.TextXAlignment = Enum.TextXAlignment.Left
            ReplyLabel.RichText = true
            ReplyLabel.TextTruncate = Enum.TextTruncate.AtEnd

            local accentCol = (HubTheme and HubTheme.accent) or Color3.fromRGB(0, 168, 255)
            local accentHex = string.format("#%02X%02X%02X",
                math.floor(accentCol.R * 255),
                math.floor(accentCol.G * 255),
                math.floor(accentCol.B * 255)
            )

            ReplyLabel.Text = string.format(
                '<font color="#8c929d">⤷ <i>Replying to</i> </font><b><font color="%s">@%s</font></b> <font color="#6c727d">"%s"</font>',
                accentHex,
                replyUser,
                replySnippet
            )
            ReplyLabel.Parent = ReplyLine
        end

        local isBaoSticker = (msgBody == "[sticker:bao]")
            or (string.find(msgBody, "%[sticker:bao%]") ~= nil)
            or (string.find(msgBody, "1499067663496777729") ~= nil)
            or (string.find(string.lower(msgBody), ":bao:") ~= nil)

        if isBaoSticker then
            local stickerContainer = Instance.new("Frame")
            stickerContainer.LayoutOrder = 3
            stickerContainer.Size = UDim2.new(0, 85, 0, 85)
            stickerContainer.BackgroundTransparency = 1
            stickerContainer.BorderSizePixel = 0
            stickerContainer.Parent = ContentFrame

            local stickerImg = Instance.new("ImageLabel")
            stickerImg.Size = UDim2.new(1, 0, 1, 0)
            stickerImg.BackgroundTransparency = 1
            stickerImg.BorderSizePixel = 0

            stickerImg.Parent = stickerContainer
            local fallbackLbl = Instance.new("TextLabel")
            fallbackLbl.Size = UDim2.new(1, 0, 1, 0)
            fallbackLbl.BackgroundTransparency = 1
            fallbackLbl.Font = HubTheme.fontBold
            fallbackLbl.TextSize = 13
            fallbackLbl.TextColor3 = HubTheme.accent
            fallbackLbl.Text = "🥟 [Bao Sticker]"
            fallbackLbl.Parent = stickerContainer
            CUI.sticker(stickerImg, fallbackLbl)
        else
            local MsgText = Instance.new("TextLabel")
            MsgText.LayoutOrder = 3
            MsgText.Size = UDim2.new(1, 0, 0, 0)
            MsgText.AutomaticSize = Enum.AutomaticSize.Y
            MsgText.BackgroundTransparency = 1
            MsgText.Font = HubTheme.font
            MsgText.TextSize = 13
            MsgText.TextColor3 = Color3.fromRGB(219, 222, 225)
            MsgText.TextXAlignment = Enum.TextXAlignment.Left
            MsgText.TextWrapped = true
            MsgText.RichText = false
            MsgText.Text = msgBody
            MsgText.Parent = ContentFrame
        end
    end

    if added and not changed and not repaint and soundEnabled then
        playSound(hasMention and "rbxassetid://9114223177" or "rbxassetid://6895079853", hasMention and 0.6 or 0.35)
    end
    if not scrollEnd or not added then return end
    task.defer(function()
        if running and ChatScrolling and ChatScrolling.Parent then
            ChatScrolling.CanvasPosition = Vector2.new(0, math.max(0, ChatScrolling.CanvasSize.Y.Offset - ChatScrolling.AbsoluteSize.Y))
        end
    end)
end

local function updatePresence()
    if not Net.identityOK then return end
    local result=Net.call("heartbeat")
    if result and result.user then
        Net.connection("Online")
        Net.profileId=result.user.profile_id or UserId
        IsAdmin=result.user.is_admin==true
        IsSubAdmin=result.user.is_sub_admin==true
    elseif running then Net.connection("Reconnecting...") end
end

function Net.history(before)
    if Net.inArchive() then
        if before==nil and Net.visible() and currentTab=="history" and not Net.archiveBusy and not Net.snapshot and not Net.archiveError then Net.loadArchivePage(0,"") end
        return
    end
    if not Net.identityOK or Net.historyBusy or not Net.visible() or currentTab~="history" then return end
    Net.historyBusy=true
    if fetchUsers then fetchUsers(false) end
    Net.spawn(function()
        if ENABLE_REMOTE_HISTORY and (before~=nil or os.clock()>=Net.nextHistory) then
            Net.nextHistory=os.clock()+60
            local cursor=before
            if cursor==nil then cursor=Net.historyBefore end
            local result=Net.call("history",{before=cursor})
            if result and type(result.rows)=="table" then
                if cursor and cursor>0 and #result.rows==0 then
                    Net.historyNext=nil
                else
                    cachedHistoryData=result.rows
                    Net.historyNext=tonumber(result.next)
                    Net.historyBefore=cursor and cursor>0 and cursor or nil
                    if before~=nil then
                        HistoryScroller.CanvasPosition=Vector2.zero
                        historyFilter="ALL"
                    end
                end
            elseif before~=nil then
                showToast("Could not load history. Try again.",HubTheme.red)
            end
        elseif not ENABLE_REMOTE_HISTORY then
            cachedHistoryData={}
            local active={}
            for _,user in ipairs(Net.online) do
                if user.username then active[user.username]=user end
            end
            for name,counts in pairs(userExecutorsHistory) do
                for executor,count in pairs(counts) do
                    local user=active[name]
                    table.insert(cachedHistoryData,{username=name,user_id=cachedUserIds[name] or (user and user.user_id),
                        executor=executor,count=count,current_game=user and user.current_game,logged_at=user and user.updated_at})
                end
            end
            table.sort(cachedHistoryData,function(a,b)
                if a.username==b.username then return a.executor<b.executor end
                return a.username<b.username
            end)
        end
        Net.historyBusy=false
        if running and WindowFrame.Visible and currentTab=="history" then refreshHistoryUI(cachedHistoryData) end
    end)
end

sendChatMessage = function(text)
    if not running or not Net.channel() then return end
    if activeReply and activeReply.username then
        text = string.format("[reply:@%s:%s] %s", activeReply.username, activeReply.snippet, text)
        cancelReplying()
    end
    local cleanMsg = sanitizeText(text)
    if cleanMsg == "" then return end
    if #cleanMsg>500 then showToast("Message too long (500 bytes max)",HubTheme.red); return end
    if tick() - lastChatTime < 0.6 then
        showToast("Sending too fast, please wait...", HubTheme.red)
        return
    end
    lastChatTime = tick()

    if not Net.identityOK then showToast("Network authentication required",HubTheme.red); return end
    local targetPayload={message=cleanMsg,room=currentTab=="global" and "global" or (Config.room or JobId),nonce=HttpService:GenerateGUID(false)}

    local channel=currentTab
    Net.spawn(function()
        local ok,reason=Net.call("send",targetPayload)
        if not running then return end
        if not ok then showToast("Send failed: "..reason,HubTheme.red)
        elseif channel==currentTab then Net.chatDirty=true; fetchChat(true) end
    end)
end

function Net.visible()
    return running and WindowFrame.Visible and BodyFrame.Visible and ScreenGui.Enabled
end

fetchChat = function(force)
    local channel=Net.channel()
    if not Net.identityOK or not channel or not Net.visible() then return end
    local t=os.clock()
    if isFetchingChat or t<(channel.hardPoll or 0) then return end
    if not force and not Net.chatDirty and t<(channel.nextPoll or 0) then return end
    local name=currentTab
    channel.hardPoll=t+2
    channel.nextPoll=t+(Net.wsReady and 60 or (channel.idleDelay or 12))
    Net.chatDirty=false
    isFetchingChat=true
    Net.spawn(function()
        local ok=pcall(function()
            local result=Net.call("chat",{room=name=="global" and "global" or (Config.room or JobId),after=channel.lastChatId or 0})
            if not result or type(result.rows)~="table" or not running then return end
            local initial=not channel.lastChatId or channel.lastChatId==0
            for _,id in ipairs(result.deleted or {}) do deletedMessageIds[tostring(id)]=true end
            for i=1,#result.rows do
                local msg=result.rows[initial and #result.rows+1-i or i]
                if type(msg.message)=="string" and tonumber(msg.id) then table.insert(channel.messages,msg) end
            end
            channel.lastChatId=tonumber(result.cursor) or channel.lastChatId
            while #channel.messages>150 do table.remove(channel.messages,1) end
            if result.more then Net.chatDirty=true end
            if #result.rows==0 then channel.idleDelay=math.min(60,(channel.idleDelay or 12)*1.5) else channel.idleDelay=12 end
            if name==currentTab and Net.visible() then refreshChatUI(channel.messages,cachedAdminPool) end
        end)
        isFetchingChat=false
        if not ok then warn("[ChatHub] Invalid chat response") end
    end)
end

-- Directory snapshots contain data only. Never run commands from a response.
Net.columns="user_id,username,executor,is_admin,is_sub_admin,current_game,job_id,place_id,updated_at"
function Net.onlineUsers()
    local result={}
    if not Net.identityOK then return result end
    for _,u in ipairs(Net.online) do
        if isUserOnline(u.updated_at) then table.insert(result,table.clone(u)) end
    end
    return result
end
_G.ChatHub_GetOnlineUsers=Net.onlineUsers
if VH then VH.getCachedNetworkUsers=Net.onlineUsers end

-- Persistent cache holds directory identities only, never tokens, location or roles.
Net.cacheFile="wasor_chathub_directory_v1_"..tostring(UserId).."_"..API_URL:gsub("[^%w]","_")..".json"
Net.rosterMap={}
function Net.saveDirectory()
    if Config.cache~=true or not writefile then return end
    local rows,seen={},{}
    for _,list in ipairs({Net.online,Net.offline}) do
        for _,u in ipairs(list) do
            if #rows<2000 and tonumber(u.user_id) and not seen[u.user_id] then
                seen[u.user_id]=true
                table.insert(rows,{user_id=u.user_id,profile_id=u.profile_id,username=u.username,executor="Undisclosed",current_game="Undisclosed",updated_at="1970-01-01T00:00:00Z"})
            end
        end
    end
    pcall(function() writefile(Net.cacheFile,HttpService:JSONEncode({saved=os.time(),rows=rows})) end)
end
function Net.loadDirectory()
    if Config.cache~=true or not readfile or not isfile then return end
    pcall(function()
        if not isfile(Net.cacheFile) then return end
        local raw=readfile(Net.cacheFile)
        if #raw>500000 then return end
        local cache=HttpService:JSONDecode(raw)
        if type(cache.rows)~="table" or type(cache.saved)~="number" or os.time()-cache.saved>86400 then return end
        for _,u in ipairs(cache.rows) do
            if #Net.offline<2000 and type(u.username)=="string" and tonumber(u.user_id) then
                table.insert(Net.offline,{user_id=u.user_id,profile_id=u.profile_id,username=u.username,executor="Undisclosed",current_game="Undisclosed",updated_at="1970-01-01T00:00:00Z"})
            end
        end
    end)
end
function Net.syncAuthors(oldMap)
    local redraw=false
    for tab,channel in pairs(Net.channels) do
        for _,msg in ipairs(channel.messages) do
            local key=tostring(msg.user_id)
            local live=Net.rosterMap[key]
            local name,profile,executor=msg.username,msg.profile_id,msg.executor
            if live then
                name,profile,executor=live.username,live.profile_id,live.executor
            elseif oldMap[key] or msg.executor then
                executor=nil
            end
            if name~=msg.username or profile~=msg.profile_id or executor~=msg.executor then
                msg.username,msg.profile_id,msg.executor=name,profile,executor
                if tab==Net.renderedChannel then redraw=true end
            end
        end
    end
    if redraw then
        Net.repaintAuthors=true
        local channel=Net.channel()
        if channel and Net.visible() then refreshChatUI(channel.messages,cachedAdminPool) end
    end
end
function Net.page(query,offline)
    if not Net.identityOK then return nil,"not authenticated" end
    if query~="" or offline then
        local result,err=Net.call("directory",{q=query,after=offline and (Net.offlineCursor or 0) or 0})
        if not result or type(result.users)~="table" then return nil,err end
        if offline then Net.offlineCursor=result.next; Net.offlineDone=not result.next end
        for _,u in ipairs(result.users) do
            local live=(Net.liveByProfile or {})[u.profile_id or u.user_id] or Net.rosterMap[tostring(u.user_id)]
            if live then
                u.user_id,u.username=live.user_id,live.username
                u.is_admin,u.is_sub_admin=live.is_admin,live.is_sub_admin
                u.updated_at=live.updated_at
                u.executor,u.current_game=live.executor,live.current_game
                u.join_place=live.join_place
            else u.updated_at="1970-01-01T00:00:00Z" end
        end
        return result.users
    end
    local result,err=Net.call("roster",{after=Net.rosterVersion})
    if not result then return nil,err end
    local oldMap=table.clone(Net.rosterMap)
    if not Net.rosterVersion then Net.offline={}; Net.offlineCursor=nil; Net.offlineDone=false end
    if result.reset then
        Net.rosterMap={}
        for _,u in ipairs(result.users or {}) do Net.rosterMap[tostring(u.user_id)]=u end
    else
        for _,change in ipairs(result.changes or {}) do Net.rosterMap[tostring(change.user_id)]=change.user end
    end
    Net.syncAuthors(oldMap)
    local offlineMap={}
    for i=#Net.offline,1,-1 do
        local key=tostring(Net.offline[i].user_id)
        if Net.rosterMap[key] or offlineMap[key] then
            table.remove(Net.offline,i)
        else
            offlineMap[key]=Net.offline[i]
        end
    end
    for key,u in pairs(oldMap) do
        if not Net.rosterMap[key] and not offlineMap[key] then
            table.insert(Net.offline,{user_id=u.user_id,profile_id=u.profile_id,username=u.username,executor="Undisclosed",current_game="Undisclosed",updated_at="1970-01-01T00:00:00Z"})
        end
    end
    for _,u in ipairs(Net.offline) do if not Net.rosterMap[tostring(u.user_id)] then u.updated_at="1970-01-01T00:00:00Z" end end
    Net.rosterVersion=result.version; Net.onlineCount=result.online_count; Net.total=result.total_count
    local list={}
    local stamp=os.date("!%Y-%m-%dT%H:%M:%SZ")
    Net.liveByProfile={}
    for _,u in pairs(Net.rosterMap) do
        local key=u.profile_id or u.user_id
        local prev=Net.liveByProfile[key]
        if not prev or u.user_id==UserId or (prev.user_id~=UserId and u.user_id<prev.user_id) then
            Net.liveByProfile[key]=u
        end
    end
    for _,u in pairs(Net.liveByProfile) do u.updated_at=stamp; table.insert(list,u) end
    Net.onlineCount=#list
    table.sort(list,function(a,b) return a.user_id<b.user_id end)
    return list
end

function Net.publish(rows,query,offline)
    for _,u in ipairs(rows) do
        if type(u)~="table" or not u.user_id or type(u.username)~="string" or u.username=="" then return end
        Net.localDetails(u)
    end
    if query~="" then
        Net.results=rows
    elseif offline then
        Net.offlineOffset+=#rows
        -- cursor termination set by Net.page
        local known={}
        for _,u in ipairs(Net.offline) do known[tostring(u.user_id)]=true end
        for _,u in ipairs(rows) do if not known[tostring(u.user_id)] then table.insert(Net.offline,u) end end
    else
        Net.online=rows
        cachedAdminPool={}
        IsAdmin,IsSubAdmin=false,false
        for _,u in ipairs(rows) do
            if tonumber(u.profile_id) and u.profile_id>0 then cachedUserIds[u.username]=u.profile_id end
            if u.is_admin==true or u.is_sub_admin==true then cachedAdminPool[u.username]=true end
            if tostring(u.user_id)==tostring(UserId) then IsAdmin,IsSubAdmin=u.is_admin==true,u.is_sub_admin==true end
        end
        ChannelExecPanel.Visible,CatAdmin.Visible=false,false
        if VH and VH.forceRefreshNetworkUsers then pcall(VH.forceRefreshNetworkUsers) end
    end
    local merged=table.clone(Net.online)
    local seen={}
    for _,u in ipairs(merged) do seen[u.profile_id or u.user_id]=true end
    for _,u in ipairs(Net.offline) do
        local key=u.profile_id or u.user_id
        if not seen[key] then
            seen[key]=true
            table.insert(merged,u)
        end
    end
    cachedUsersData=merged
    if os.clock()>=(Net.nextCacheSave or 0) then Net.nextCacheSave=os.clock()+60; Net.saveDirectory() end
    if currentTab=="users" and WindowFrame.Visible and query==searchQuery then
        refreshUIList(query~="" and Net.results or merged)
    else
        if currentTab=="history" and not Net.inArchive() and Net.visible() and not Net.historyBusy then refreshHistoryUI(cachedHistoryData) end
    end
end

fetchUsers = function(force,offline)
    local needsRoster = (currentTab=="history" or currentTab=="global" or currentTab=="server") and Net.visible()
    local tagsOnly = not offline and (needsRoster or (VH.State.S.NetworkTags and (not Net.visible() or currentTab~="users" or searchQuery~="" or Net.searchPending)))
    if not Net.identityOK or (not tagsOnly and (not Net.visible() or currentTab~="users" or Net.searchPending)) then return end
    if offline and Net.offlineBusy then return end
    if isFetchingUsers then
        if force then Net.queuedUsersRefresh=true end
        if offline then Net.queuedOffline=true end
        return
    end
    local query,version=tagsOnly and "" or searchQuery,Net.searchVersion
    if query~="" and not force then return end
    if offline and (query~="" or Net.offlineDone) then return end
    if query=="" and not offline then
        if os.clock()<(Net.nextUsers or 0) then return end
        Net.nextUsers=os.clock()+(VH.State.S.NetworkTags and 15 or 60)
    end
    isFetchingUsers=true
    Net.offlineBusy=offline==true
    Net.spawn(function()
        local ok=pcall(function()
            local rows,reason=Net.page(query,offline)
            if not running or version~=Net.searchVersion then return end
            if rows then
                if query=="" and not offline then
                    for _,user in ipairs(rows) do
                        if user.user_id==UserId then Net.profileId=user.profile_id or UserId end
                    end
                    Net.connection("Online")
                end
                Net.publish(rows,query,offline)
            elseif currentTab=="users" and WindowFrame.Visible then
                if not offline and query=="" then Net.connection("Reconnecting..."); Net.nextUsers=os.clock()+15 end
                OnlineCounterText.Text="Cached  /  "..tostring(reason)
                pendingUsersRedraw=true
            end
        end)
        isFetchingUsers=false
        Net.offlineBusy=false
        if not ok and running then warn("[ChatHub] Directory update failed") end
        if Net.queuedUsersRefresh or Net.queuedOffline then
            local nextOffline=Net.queuedOffline and query==searchQuery
            Net.queuedUsersRefresh,Net.queuedOffline=false,false
            task.defer(fetchUsers,true,nextOffline)
        end
    end)
end

handleSendMessage = function()
    local text = TextBox.Text
    if text and text:match("%S") then
        TextBox.Text = ""
        sendChatMessage(text)
    end
end

SendBtn.MouseButton1Click:Connect(function()
    handleSendMessage()
end)

for _,button in ipairs({BringBtn,TeleportToMeBtn,RemoteKillBtn,RemoteExplodeBtn,RemoteExecuteCodeBtn}) do
    button.AutoButtonColor=false
    button.TextTransparency=0.45
    button.Activated:Connect(function() showToast("Remote actions are disabled", HubTheme.red) end)
end

local bindPointer = (VH and VH.UI and VH.UI.bindPointer) or function(handle, service, begin, move, finish)
    local owner, motion, release, blur
    local function stop(cancelled)
        if not owner then return end
        owner = nil
        motion:Disconnect()
        release:Disconnect()
        blur:Disconnect()
        if finish then finish(cancelled) end
    end
    handle.Destroying:Connect(function() stop(true) end)
    handle.InputBegan:Connect(function(input)
        local mouse = input.UserInputType == Enum.UserInputType.MouseButton1
        if owner or (not mouse and input.UserInputType ~= Enum.UserInputType.Touch) then return end
        owner = input
        local origin = input.Position
        motion = service.InputChanged:Connect(function(nextInput)
            if owner ~= input then return end
            if (mouse and nextInput.UserInputType == Enum.UserInputType.MouseMovement)
                or (not mouse and nextInput == input) then
                move(nextInput, nextInput.Position - origin)
            end
        end)
        release = service.InputEnded:Connect(function(ended)
            if owner == input and (ended == input or (mouse and ended.UserInputType == input.UserInputType)) then
                stop(ended.UserInputState == Enum.UserInputState.Cancel)
            end
        end)
        blur = service.WindowFocusReleased:Connect(function() stop(true) end)
        begin(input)
    end)
end

do
    local startPos
    bindPointer(TitleBar, UserInputService, function()
        startPos = WindowFrame.Position
    end, function(_, delta)
        Net.fitWindow(startPos + UDim2.fromOffset(delta.X/viewportScale.Scale, delta.Y/viewportScale.Scale))
    end)
end

local visibilityTween
local requestedVisible = WindowFrame.Visible
local function setVisible(visible, onDone)
    requestedVisible = visible
    if visibilityTween then
        local old = visibilityTween
        visibilityTween = nil
        old:Cancel()
    end
    local function finish()
        WindowFrame.Visible = visible
        animScale.Scale = 1
        if onDone then onDone() end
    end
    if not motionEnabled() or (not visible and not WindowFrame.Visible) then
        finish()
        return
    end
    if not WindowFrame.Visible then animScale.Scale = 0.96 end
    WindowFrame.Visible = true
    local tween = TweenService:Create(animScale,
        TweenInfo.new(visible and 0.23 or 0.14, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
        {Scale = visible and 1 or 0.96})
    visibilityTween = tween
    tween.Completed:Once(function(status)
        if visibilityTween ~= tween or status ~= Enum.PlaybackState.Completed then return end
        visibilityTween = nil
        finish()
    end)
    tween:Play()
end

local function animateOpen() setVisible(true) end
local function animateClose(onDone) setVisible(false, onDone) end
SoundBtn.MouseButton1Click:Connect(function()
    soundEnabled = not soundEnabled
    SoundBtn.Text = soundEnabled and "🔊" or "🔇"
    showToast(soundEnabled and "Chat sounds enabled" or "Chat sounds muted", Color3.fromRGB(148, 155, 164))
end)

do
    local lastUnminimizedSize = WindowFrame.Size
    local resizing = false
    local sizeTween
    local startSize = Vector2.zero
    local minimized = false

    local function colorResizeDots(col, trans)
        for _, ch in ipairs(ResizeHandle:GetChildren()) do
            if ch:IsA("Frame") then
                ch.BackgroundColor3 = col
                ch.BackgroundTransparency = trans
            end
        end
    end

    ResizeHandle.MouseEnter:Connect(function()
        colorResizeDots(HubTheme.accent, 0)
    end)
    ResizeHandle.MouseLeave:Connect(function()
        if not resizing then
            colorResizeDots(Color3.fromRGB(120, 125, 134), 0.2)
        end
    end)

    bindPointer(ResizeHandle, UserInputService, function()
        resizing = not minimized
        if not resizing then return end
        startSize = Vector2.new(WindowFrame.Size.X.Offset, WindowFrame.Size.Y.Offset)
        colorResizeDots(HubTheme.accent, 0)
    end, function(_, delta)
        if not resizing or minimized then return end
        local width = math.clamp(startSize.X + delta.X/viewportScale.Scale, 660, math.max(780, ScreenGui.AbsoluteSize.X))
        local height = math.clamp(startSize.Y + delta.Y/viewportScale.Scale, 360, math.max(500, ScreenGui.AbsoluteSize.Y))
        WindowFrame.Size = UDim2.fromOffset(width, height)
        lastUnminimizedSize = WindowFrame.Size
    end, function()
        resizing = false
        colorResizeDots(Color3.fromRGB(120, 125, 134), 0.2)
    end)

    MinBtn.MouseButton1Click:Connect(function()
        minimized = not minimized
        MinBtn.Text = minimized and "+" or "-"
        for _, name in ipairs({"FillL", "FillR"}) do
            local fill = TitleBar:FindFirstChild(name)
            if fill then fill.Visible = not minimized end
        end

        if sizeTween then sizeTween:Cancel() end
        resizing = false
        BodyFrame.Visible = false
        ResizeHandle.Visible = false
        local target = minimized and UDim2.fromOffset(lastUnminimizedSize.X.Offset, 28) or lastUnminimizedSize
        local function finish()
            BodyFrame.Visible = not minimized
            ResizeHandle.Visible = not minimized
        end
        if not motionEnabled() then
            WindowFrame.Size = target
            finish()
            return
        end
        sizeTween = TweenService:Create(WindowFrame,
            TweenInfo.new(0.21, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {Size = target})
        sizeTween.Completed:Once(function(status)
            if status == Enum.PlaybackState.Completed then finish() end
        end)
        sizeTween:Play()
    end)
end

SpectateStopBtn.MouseButton1Click:Connect(function()
    stopSpectate()
    SpectateHud.Visible = false
    showToast("Stopped spectating", HubTheme.red)
end)

local function cleanupSelf(skipGui)
    if not running then return end
    running=false
    table.clear(CUI.assetQueue)
    Net.clearAvatars()
    if Net.joinFailed then Net.joinFailed:Disconnect() end
    if Net.allowJoin and Net.supportsJoin then
        Net.allowJoin=false
        local auth=TOKEN
        task.spawn(function()
            pcall(chatRequest,{Url=API_URL.."/rpc",Method="POST",Timeout=5,
                Headers={Authorization="Bearer "..auth,["Content-Type"]="application/json"},
                Body=HttpService:JSONEncode({op="stop_join",job_id=JobId})})
        end)
    end
    Net.dropSocket()
    for thread in pairs(Net.jobs) do
        if thread~=coroutine.running() then pcall(task.cancel,thread) end
    end
    table.clear(Net.jobs)
    if Net.themeList then
        local index=table.find(Net.themeList,Net.themeHandler)
        if index then table.remove(Net.themeList,index) end
    end
    if _G.ChatHub_GetOnlineUsers==Net.onlineUsers then _G.ChatHub_GetOnlineUsers=nil end
    if VH and VH.getCachedNetworkUsers==Net.onlineUsers then
        VH.refreshChatRoster=nil
        VH.refreshChatActivity=nil
        VH.getCachedNetworkUsers=nil
        if VH.clearNetworkTags then pcall(VH.clearNetworkTags) end
    end
    _G.ChatHub_Cleanup=nil
    _G.ChatHub_Running = false
    _G.ChatHub_Loaded = false
    _G.ChatHub_SetVisible = nil
    _G.ChatHub_Window = nil
    _G.ChatHub_ScreenGui = nil
    stopSpectate()
    pcall(function() if SpectateHud and SpectateHud.Parent then SpectateHud:Destroy() end end)
    pcall(function() if not skipGui and ScreenGui and ScreenGui.Parent then ScreenGui:Destroy() end end)
end
_G.ChatHub_Cleanup = cleanupSelf
ScreenGui.Destroying:Connect(function() if running then cleanupSelf(true) end end)

_G.ChatHub_SetVisible = function(vis)
    if WindowFrame and WindowFrame.Parent then
        if vis then
            animateOpen()
        else
            animateClose()
        end
    end
end
_G.ChatHub_Window = WindowFrame
_G.ChatHub_ScreenGui = ScreenGui

CloseBtn.MouseButton1Click:Connect(function()
    local mod = VH.UI.moduleButtons["Network Chat Hub"]
    if mod then mod.SetActive(false, true) else animateClose() end
end)

function Net.refreshVisibleTab()
    if Net.visible() then
        if currentTab == "users" then
            refreshUIList(searchQuery~="" and Net.results or cachedUsersData)
            if fetchUsers then fetchUsers(true) end
        elseif currentTab == "server" or currentTab == "global" then
            refreshChatUI(Net.channel().messages, cachedAdminPool)
            if fetchChat then fetchChat(true) end
        elseif currentTab == "history" then
            if Net.history then Net.history() end
        end
    end
end
WindowFrame:GetPropertyChangedSignal("Visible"):Connect(Net.refreshVisibleTab)
BodyFrame:GetPropertyChangedSignal("Visible"):Connect(Net.refreshVisibleTab)
ScreenGui:GetPropertyChangedSignal("Enabled"):Connect(Net.refreshVisibleTab)

VH.refreshChatRoster = function() fetchUsers(false) end
VH.refreshChatActivity = function()
    if not running or not Net.identityOK then return end
    if Config.shareGame and not Config.shareGame() then Net.allowJoin=false end
    Net.spawn(function()
        updatePresence()
        Net.nextHistory=0
        if Net.visible() and currentTab=="history" then Net.history() end
    end)
end
Net.spawn(function()
    local ok,info=pcall(function() return MarketplaceService:GetProductInfoAsync(PlaceId) end)
    if not ok or type(info)~="table" or not info.Name then
        ok,info=pcall(function() return MarketplaceService["GetProductInfo"](MarketplaceService,PlaceId) end)
    end
    if not running then return end
    if ok and type(info)=="table" and type(info.Name)=="string" then
        local title=info.Name:gsub("[%c<>]"," "):gsub(utf8.char(0x200D),""):match("^%s*(.-)%s*$")
        if title~="" then
            local cut=#title>160 and utf8.offset(title,0,161)
            gameName=cut and title:sub(1,cut-1) or title
        end
    end
    Net.gameResolved=true
    if Net.identityOK and Config.shareActivity and Config.shareActivity() and (not Config.shareGame or Config.shareGame()) then VH.refreshChatActivity() end
    Net.connection(Net.status)
    for _,list in ipairs({Net.online,Net.offline,Net.results or {}}) do
        for _,user in ipairs(list) do Net.localDetails(user) end
    end
    if Net.identityOK and Net.visible() then
        if currentTab=="users" then refreshUIList(searchQuery~="" and Net.results or cachedUsersData)
        elseif currentTab=="history" and not Net.inArchive() then refreshHistoryUI(cachedHistoryData) end
    end
end)
Net.loadDirectory()
cachedUsersData=table.clone(Net.offline)
Net.spawn(function()
    while running do
        if not Net.ensureAccess() then
            Net.connection("Reconnecting...")
            if Net.ended then return end
            task.wait(10)
            continue
        end
        Net.connectSocket()
        if not Net.identityOK then
            if Config.shareActivity and Config.shareActivity() and (not Config.shareGame or Config.shareGame()) then
                local deadline=os.clock()+2
                while running and not Net.gameResolved and os.clock()<deadline do task.wait(.1) end
            end
            local identity={player_name=Username,hide_name=Config.hideName==true}
            if not identity.hide_name then identity.roblox_id=LocalPlayer.UserId end
            local hello,reason=Net.call("hello",identity)
            if hello and hello.user and tonumber(hello.user.user_id)==UserId and hello.user.username==Username then
                Net.authRejected=false
                Net.identityOK=true
                Net.supportsJoin=hello.supports_join==true
                Net.profileId=hello.user.profile_id or UserId
                Net.helloFailures=0
                Net.nextUsers=0
                Net.connection("Online")
                if hello.archive_access==true then Net.installArchive(); Net.installArchiveHistory() end
                if Config.shareActivity and Config.shareActivity() and (not Config.shareGame or Config.shareGame()) and Net.gameResolved and not hello.user.current_game then
                    VH.refreshChatActivity()
                end
                if VH.UI.setChatStatus then VH.UI.setChatStatus("Connected") end
                IsAdmin=hello.user.is_admin==true; IsSubAdmin=hello.user.is_sub_admin==true
                Net.refreshVisibleTab()
            else
                Net.connection("Reconnecting...")
                Net.helloFailures=(Net.helloFailures or 0)+1
                if VH.UI.setChatStatus then VH.UI.setChatStatus("Reconnecting") end
                if hello or (Net.authRejected and not Config.renew) then
                    task.defer(Net.notifyAuthFailure)
                    return
                end
                if reason~="retry later" and os.clock()>=(Net.nextLoginWarning or 0) then
                    Net.nextLoginWarning=os.clock()+120
                    warn("[ChatHub] Connection pending ("..tostring(reason or "no response").."). Retrying automatically.")
                end
            end
        else
            -- Roster refresh doubles as heartbeat when the directory is open.
            if not (Net.visible() and currentTab=="users" and searchQuery=="") then updatePresence() end
        end
        if Net.identityOK then
            local deadline=os.clock()+120+math.random(0,10)
            while running and Net.identityOK and os.clock()<deadline do task.wait(2) end
        else
            task.wait(math.max(5,math.min(60,5*2^math.min(4,(Net.helloFailures or 1)-1)),(Net.blocked.hello or 0)-os.clock()+0.2,(Net.untilTime or 0)-os.clock()+0.2))
        end
    end
end)
Net.spawn(function()
    while running do
        if VH.State.S.NetworkTags and Net.identityOK and os.clock()>=(Net.nextUsers or 0) then
            fetchUsers(false)
        end
        if VH.State.S.NetworkTags and VH.runNetworkTagsSync then pcall(VH.runNetworkTagsSync) end
        if Net.visible() and Net.identityOK then
            if Net.channel() then
                fetchChat(false)
                if not VH.State.S.NetworkTags and os.clock()>=(Net.nextUsers or 0) then fetchUsers(false) end
            elseif currentTab=="users" and os.clock()>=(Net.nextUsers or 0) then fetchUsers(false)
            elseif currentTab=="history" and os.clock()>=(Net.nextHistory or 0) then Net.history()
            end
        end
        task.wait(4)
    end
end)

local function syncWithWasorTheme()
    local currentVH = _G.WASOR
    local curS = currentVH and currentVH.State and currentVH.State.S
    local c1 = currentVH and currentVH.State and currentVH.State.currentThemeColor
    local c2 = (currentVH and currentVH.State and currentVH.State.currentThemeGradientColor) or c1

    if not c1 or (c1.R == 0 and c1.G == 0 and c1.B == 0) then
        if currentVH and currentVH.UI and currentVH.UI.themeColors then
            c1 = currentVH.UI.themeColors["Red"] or currentVH.UI.themeColors["Galaxy"] or Color3.fromRGB(218, 38, 38)
            c2 = c1
        else
            c1 = HubTheme.accent or Color3.fromRGB(218, 38, 38)
            c2 = HubTheme.accentGradient or Color3.fromRGB(180, 28, 28)
        end
    end

    HubTheme.accent = c1
    HubTheme.accentGradient = c2

    for _, b in ipairs({ ChannelUsers, ChannelServerChat, ChannelGlobalChat, ChannelHistory, ChannelExecPanel }) do
        local acc = b and b:FindFirstChild("TabAccent")
        if acc and acc.Visible then
            acc.BackgroundColor3 = c1
            local ico = b:FindFirstChild("TabIcon"); if ico then ico.ImageColor3 = c1 end
        end
    end
    for _, sf in ipairs(CUI.scrollBars) do
        if sf and sf.Parent then sf.ScrollBarImageColor3 = c1 end
    end
    local showCarb = (not curS) or (curS.PanelCarbonBg ~= false)
    local isGlass = curS and curS.UITransparencyMode == "See-Through"
    local carbTint = (currentVH and currentVH.UI and currentVH.UI.getCarbonTintColor) and currentVH.UI.getCarbonTintColor() or Color3.fromRGB(255, 255, 255)
    if WindowFrame and WindowFrame.Parent then
        WindowFrame.BackgroundTransparency = isGlass and (showCarb and 0.14 or 0.24) or 0
    end
    for _, img in ipairs(CUI.carbonTargets) do
        if img and img.Parent then
            img.Visible = showCarb and (img.Image ~= "")
            img.ImageTransparency = isGlass and 0.24 or 0.03
            img.ImageColor3 = carbTint
        end
    end
    if ScreenGui then
        CUI.refreshOutlines(curS)
    end

    if SendBtn and SendBtn.Parent then
        SendBtn.BackgroundColor3 = Color3.fromRGB(46, 204, 113)
        local sg = SendBtn:FindFirstChild("SendGradient")
        if sg then
            sg.Color = ColorSequence.new(Color3.fromRGB(46, 204, 113), Color3.fromRGB(28, 155, 86))
        end
    end

    if replyAccentBar and replyAccentBar.Parent then
        replyAccentBar.BackgroundColor3 = c1
    end

    if ResizeHandle and ResizeHandle.Parent then
        for _, ch in ipairs(ResizeHandle:GetChildren()) do
            if ch:IsA("Frame") then ch.BackgroundColor3 = c1 end
        end
    end

    if SpectateHud and SpectateHud.Parent then
        local st = SpectateHud:FindFirstChildOfClass("UIStroke")
        if st then st.Color = c1 end
    end

    local current=({users=ChannelUsers,global=ChannelGlobalChat,server=ChannelServerChat,history=ChannelHistory,exec=ChannelExecPanel})[currentTab]
    local accent=current and current:FindFirstChild("TabAccent")
    if accent then accent.BackgroundColor3=c1 end

    return true
end

pcall(function()
    local currentVH = _G.WASOR
    if currentVH and currentVH.UI and type(currentVH.UI.themeToggles) == "table" then
        Net.themeList=currentVH.UI.themeToggles
        Net.themeHandler=function()
            if running then pcall(syncWithWasorTheme) end
        end
        table.insert(Net.themeList,Net.themeHandler)
    end
end)

Net.spawn(function()
    local lastSig = ""
    while running do
        task.wait(0.25)
        if running and Net.visible() then
            local currentVH = _G.WASOR
            local st = currentVH and currentVH.State
            local curS = st and st.S
            local c = st and st.currentThemeColor
            local carbTint = (currentVH and currentVH.UI and currentVH.UI.getCarbonTintColor) and currentVH.UI.getCarbonTintColor() or Color3.fromRGB(255, 255, 255)
            local sig = tostring(c) .. "|" .. tostring(carbTint) .. "|" .. tostring((not curS) or (curS.PanelCarbonBg ~= false)) .. "|" .. tostring(curS and curS.UITransparencyMode or "Classic") .. "|" .. tostring(curS and curS.UITextOutlineMode or "Black Outline")
            if sig ~= lastSig then
                lastSig = sig
                pcall(syncWithWasorTheme)
            end
        end
    end
end)

pcall(syncWithWasorTheme)

_G.ChatHub_Loaded = true
