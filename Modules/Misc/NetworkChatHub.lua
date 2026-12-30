local VH = _G.WASOR
local State, UI = VH.State, VH.UI
local S = State.S
if State.networkPaused then
    S.NetworkChat = false
    if type(_G.ChatHub_Cleanup) == "function" then pcall(_G.ChatHub_Cleanup) end
    UI.registerModule("Misc", "Network Chat Hub", 720, 50, false, false, function()
        UI.warnNetworkPaused("Network Chat Hub")
    end)
    return
end

local endpoint = "https://wasor-chathub.wasor-network-07c0bf.workers.dev"
local requestFn = (type(http)=="table" and http.request) or http_request or (type(syn)=="table" and syn.request) or request
local HttpService = VH.Services.HttpService
local session, loading, closed, refreshing, retryAt, failures
local path = "WASOR_Private/chat-guest-v1.json"
local playerName = VH.Services.LP.Name
local function enabled()
    return not closed and State.uiRunning and S.EulaAccepted == true and S.ChatNameConsent == true and (S.NetworkChat or S.NetworkTags)
end
local function validToken(token)
    return type(token)=="string" and #token==64 and token:match("^[a-f0-9]+$")~=nil
end
local function valid(value)
    return type(value)=="table" and validToken(value.request_id)
        and validToken(value.access_token) and validToken(value.refresh_token)
        and type(value.user_id)=="number" and value.user_id<0
        and type(value.guest_name)=="string" and value.guest_name:match("^Guest%d+$")
        and type(value.access_expires_at)=="number" and type(value.refresh_expires_at)=="number"
end
local function read(name)
    local ok,raw=pcall(readfile,name)
    if not ok or type(raw)~="string" or #raw>4096 then return end
    local decoded,v=pcall(HttpService.JSONDecode,HttpService,raw)
    if decoded and type(v)=="table" and validToken(v.request_id) and (v.pending==true or valid(v)) then return v end
    return nil
end
local function save(value)
    if not writefile or not readfile then return false end
    if makefolder then pcall(makefolder,"WASOR_Private") end
    value.playerName=playerName
    local raw=HttpService:JSONEncode(value)
    for _,name in ipairs({path..".backup",path}) do
        if not pcall(writefile,name,raw) then return false end
        local check=read(name)
        if not check or check.request_id~=value.request_id then return false end
    end
    return true
end
local function authCall(route,payload)
    if type(requestFn)~="function" then return nil,"HTTP unsupported by executor" end
    local ok, res=pcall(requestFn,{
        Url=endpoint..route,Method="POST",Headers={["Content-Type"]="application/json"},
        Body=HttpService:JSONEncode(payload),Timeout=15
    })
    if not ok or type(res)~="table" then return nil,"network unavailable" end
    local code=tonumber(res.StatusCode or res.Status or res.status_code or res.status)
    local decoded, data=pcall(HttpService.JSONDecode,HttpService,res.Body or res.body or "")
    if code==200 and decoded and valid(data) then return data end
    if code==400 or code==403 or code==404 then return nil,"Chat service unavailable",code end
    return nil,code==401 and "Session unavailable" or "Chat connection failed",code
end

local function obtain(force)
    if not enabled() then return nil,"Offline" end
    if type(requestFn)~="function" then return nil,"HTTP unavailable" end
    if not session then
        local testPath="WASOR_Private/chat-local-test-v1.json"
        local prior=read(testPath..".backup") or read(testPath)
        if prior and prior.playerName==playerName and valid(prior) and prior.refresh_expires_at>os.time() then
            path=testPath
        end
    end
    session=session or read(path..".backup") or read(path)
    if session and session.playerName and session.playerName~=playerName then
        path=path:gsub("%.json$","-"..playerName..".json")
        session=read(path..".backup") or read(path)
    end
    if session and session.playerName and session.playerName~=playerName then return nil,"Account mismatch" end
    if session and not session.playerName then save(session) end
    if not session then
        if type(isfile)=="function" and (isfile(path) or isfile(path..".backup")) then
            return nil,"Session damaged. Restore your backup."
        end
        session={pending=true,request_id=(HttpService:GenerateGUID(false)..HttpService:GenerateGUID(false)):gsub("-",""):lower()}
        if not save(session) then warn("[ChatHub] Session storage unavailable. This guest is temporary.") end
    end
    if not force and valid(session) and session.access_expires_at>os.time()+300 then return session end
    if retryAt and os.clock()<retryAt then return nil,"Waiting to reconnect" end
    local fresh,reason,code
    if session.pending then
        fresh,reason,code=authCall("/auth/enroll",{consent=true,request_id=session.request_id})
    else
        fresh,reason,code=authCall("/auth/refresh",{refresh_token=session.refresh_token,request_id=session.request_id})
    end
    if not fresh then
        if code==400 or code==403 or code==404 then retryAt=nil; return nil,reason,code end
        if code==401 then retryAt=nil; return nil,"Session expired or revoked",401 end
        failures=math.min((failures or 0)+1,6)
        retryAt=os.clock()+math.max(code==429 and 60 or 0,2^failures)+math.random()
        return nil,reason
    end
    retryAt,failures=nil,0
    session=fresh
    if not save(fresh) then warn("[ChatHub] Could not persist updated session.") end
    return fresh
end
local function renew(force)
    if refreshing then return nil,"Connecting" end
    refreshing=true
    local ok,value,reason,code=pcall(obtain,force)
    refreshing=false
    if not ok then return nil,"Session storage unavailable" end
    return value,reason,code
end
local retryJob
local function cancelRetry()
    if retryJob then pcall(task.cancel, retryJob); retryJob = nil end
end
local function stop()
    cancelRetry()
    if _G.ChatHub_Cleanup then pcall(_G.ChatHub_Cleanup) end
    if VH.clearNetworkTags then VH.clearNetworkTags() end
    if UI.setChatStatus then UI.setChatStatus("Offline") end
end

local function synced()
    if UI.syncNetworkModuleControls then UI.syncNetworkModuleControls() end
    VH.Config.saveConfig()
end

local function failed(reason)
    stop()
    S.NetworkChat, S.NetworkTags = false, false
    for _, name in ipairs({"Network Chat Hub", "Network User Tags"}) do
        local mod = UI.moduleButtons[name]
        if mod and mod.SyncActive then mod.SyncActive(false) end
    end
    if UI.networkUsersHUD then UI.networkUsersHUD.Visible = false end
    if UI.setChatStatus then UI.setChatStatus(reason) end
    UI.showToast(reason, Color3.fromRGB(245,184,76), nil, true)
    synced()
end

function VH.onChatAuthFailed(reader)
    if VH.getCachedNetworkUsers ~= reader then return end
    failed("Session expired or revoked")
end

function VH.syncChatSession(reload)
    if not S.NetworkChat and not S.NetworkTags then stop(); return end
    if loading then return end
    if not enabled() then failed("Accept the WASOR network terms first"); return end
    if reload then stop() end
    if _G.ChatHub_Loaded and _G.ChatHub_SetVisible then
        _G.ChatHub_SetVisible(S.NetworkChat == true)
        if VH.refreshChatRoster and S.NetworkTags then VH.refreshChatRoster() end
        return
    end
    cancelRetry()
    loading = true
    if UI.setChatStatus then UI.setChatStatus("Connecting") end
    task.spawn(function()
        local current,reason,code=renew(false)
        if not enabled() then loading=false; return end
        if not current then
            loading=false
            if retryAt and code~=401 then
                if UI.setChatStatus then UI.setChatStatus("Reconnecting") end
                local ticket=retryAt
                retryJob = task.delay(math.max(1,ticket-os.clock()+0.2),function()
                    retryJob = nil
                    if enabled() and ticket==retryAt then VH.syncChatSession() end
                end)
            else failed(reason) end
            return
        end
        local config={url=endpoint,token=current.access_token,consent=true,websocket=true,
            hideName=S.ChatHideName==true,
            hideExecutor=function() return S.ChatHideExecutor==true end,
            shareGame=function() return S.ChatActivityFor==playerName end,
            shareActivity=function() return enabled() and (not S.ChatHideExecutor or S.ChatActivityFor==playerName) end,
            guestName=current.guest_name,guestId=current.user_id,renew=renew,expiry=current.access_expires_at}
        local ok = pcall(function()
            local source = VH.readChatHub()
            if not enabled() then return end
            assert(type(source)=="string" and source:find("WASOR_CHAT_V6",1,true))
            task.wait()
            if not enabled() then return end
            local run = assert(loadstring(source, "WASOR ChatHub v6"))
            task.wait()
            if not enabled() then return end
            config.hideName = S.ChatHideName == true
            run(config)
            assert(_G.ChatHub_Loaded)
        end)
        loading = false
        if not State.uiRunning or (not S.NetworkChat and not S.NetworkTags) then stop()
        elseif not ok then failed("ChatHub v6 could not load") end
    end)
end

function VH.launchNetworkChatHub(reload)
    local mod = UI.moduleButtons["Network Chat Hub"]
    if not S.NetworkChat then mod.SetActive(true,true) else VH.syncChatSession(reload) end
end

VH.Utils.registerCleanup("ChatHubV6", function()
    closed=true
    session=nil
    stop()
end)

UI.registerModule("Misc", "Network Chat Hub", 720, 50, true, S.NetworkChat, function(v)
    if v and (S.EulaAccepted ~= true or S.ChatNameConsent ~= true) then
        S.NetworkChat = false
        local mod = UI.moduleButtons["Network Chat Hub"]
        if mod and mod.SyncActive then mod.SyncActive(false) end
        if UI.openNetworkTerms then
            UI.openNetworkTerms(function()
                local m = UI.moduleButtons["Network Chat Hub"]
                if m and m.SetActive then m.SetActive(true) end
            end)
        else
            failed("Accept the WASOR network terms first")
        end
        return
    end
    S.NetworkChat = v
    VH.syncChatSession()
    synced()
end, function(drawer)
    UI.addSectionHeader(drawer, "Chat window")
    UI.addButtonOption(drawer, "Open Chat Window", function() VH.launchNetworkChatHub(false) end)
    UI.addButtonOption(drawer, "Reload Chat", function() VH.launchNetworkChatHub(true) end)
end)
