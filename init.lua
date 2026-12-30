local previous = _G.WASOR_LoaderSession
if type(previous) == "table" and type(previous.owner) == "thread" then
    if coroutine.status(previous.owner) ~= "dead" then
        warn("[WASOR] Already loading.")
        return
    end
    if previous.close then pcall(previous.close) end
    _G.WASOR_Loaded = false
    _G.WASOR_LoaderSession = nil
    _G.WASOR_Loading = false
end

local legacy = _G.VoidHub
if type(legacy) ~= "table" or not (legacy.UI and legacy.State and legacy.Cleanup)
    or (_G.WASOR ~= nil and legacy ~= _G.WASOR) then
    legacy = nil
end
if legacy then _G.WASOR = legacy end

local hasContainer, container = pcall(function()
    local ui = _G.WASOR and _G.WASOR.UI
    return ui and ui.GetMainContainer and ui.GetMainContainer()
end)
local _hasLiveGui = _G.WASOR_ScreenGui and _G.WASOR_ScreenGui.Parent and hasContainer and container and container.Parent
if _G.WASOR_Loaded == true and _hasLiveGui and not _G.WASOR_IsReloading then
    pcall(function()
        if _G.WASOR and _G.WASOR.UI then
            local c = container
            if c then
                c.Visible = true
                if _G.WASOR.State then _G.WASOR.State.uiVisible = true end
            end
            if _G.WASOR.Utils and _G.WASOR.Utils.notify then
                _G.WASOR.Utils.notify("WASOR is already running! (UI Shown)", Color3.fromRGB(141, 47, 196))
            end
        end
    end)
    return
end

local session = {owner = coroutine.running()}
_G.WASOR_LoaderSession = session
_G.WASOR_Loaded = false
_G.WASOR_Loading = true
_G.WASOR_LoadingTime = tick()

local function rollback(hub)
    if not hub or _G.WASOR ~= hub then return end
    if hub.Cleanup and hub.Cleanup.cleanupAll then pcall(hub.Cleanup.cleanupAll) end
    local state = hub.State
    if state then
        state.uiRunning = false
        if state.releaseHumanoidWatchers then pcall(state.releaseHumanoidWatchers) end
        for _, conn in pairs(state.S and state.S.Connections or {}) do
            pcall(function() conn:Disconnect() end)
        end
    end
    for _, fn in pairs(hub.CleanupCallbacks or {}) do pcall(fn) end
    hub.CleanupCallbacks = {}
    if _G.WASOR == hub then _G.WASOR = nil end
    if _G.VoidHub == hub then _G.VoidHub = nil end
    if getgenv then pcall(function()
        if getgenv().WASOR == hub then getgenv().WASOR = nil end
        if getgenv().VoidHub == hub then getgenv().VoidHub = nil end
    end) end
end

local function runLoader()
if type(previous) == "table" and previous.hub then rollback(previous.hub) end
previous = nil
if not _G.WASOR_ActiveDrawings then _G.WASOR_ActiveDrawings = {} end
local isReloadingSession = (_G.WASOR_IsReloading == true)
if isReloadingSession then
    pcall(function()
        if _G.ChatHub_Cleanup then _G.ChatHub_Cleanup() end
        _G.ChatHub_Loaded = nil
        _G.ChatHub_Running = nil
        _G.WASOR_ChatHub_LoadedCode = nil
    end)
    pcall(function()
        if _G.WASOR and type(_G.WASOR) == "table" and _G.WASOR.Cleanup and _G.WASOR.Cleanup.cleanupAll then
            _G.WASOR.Cleanup.cleanupAll()
        end
    end)
    pcall(function()
        if _G.WASOR_ActiveDrawings then
            for d, _ in pairs(_G.WASOR_ActiveDrawings) do
                pcall(function()
                    d.Visible = false
                    if d.Remove then d:Remove()
                    elseif d.Destroy then d:Destroy() end
                end)
            end
            _G.WASOR_ActiveDrawings = {}
        end
    end)
    _G.WASOR = nil
    _G.WASOR_Loaded = nil
    _G.WASOR_Reloading = nil
    _G.WASOR_IsReloading = nil
    print("[WASOR 5.6] Existing instance detected. Cleaned up and reloading...")
end

if _G.WASOR and type(_G.WASOR) == "table" and _G.WASOR.Cleanup and _G.WASOR.Cleanup.cleanupAll then
    pcall(_G.WASOR.Cleanup.cleanupAll)
end

_G.WASOR_Loading = true

pcall(function()
    local RunService = game:GetService("RunService")
    RunService:UnbindFromRenderStep("VoidESPUpdate")
    RunService:UnbindFromRenderStep("VoidAimbotUpdate")
    RunService:UnbindFromRenderStep("VoidFlyUpdate")
    RunService:UnbindFromRenderStep("VoidFreecamUpdate")
    pcall(function() RunService:UnbindFromRenderStep("WallWalkCameraRenderUpdate") end)
    pcall(function() RunService:UnbindFromRenderStep("WallWalkControlStep") end)
    pcall(function() RunService:UnbindFromRenderStep("WallWalkGravityStep") end)
end)

pcall(function()
    local Players = game:GetService("Players")
    local lp = Players.LocalPlayer
    local char = lp and lp.Character
    if char then
        for _, d in ipairs(char:GetDescendants()) do
            if d:IsA("Sound") and string.sub(d.Name, 1, 3) == "WW_" then
                pcall(function() d:Destroy() end)
            end
        end
    end
end)

pcall(function()
    if _G.WASOR_ScreenGui and _G.WASOR_ScreenGui.Parent then
        pcall(function() _G.WASOR_ScreenGui:Destroy() end)
        _G.WASOR_ScreenGui = nil
    end
    local containers = {}
    if gethui then pcall(function() table.insert(containers, gethui()) end) end
    if get_hidden_gui then pcall(function() table.insert(containers, get_hidden_gui()) end) end
    pcall(function()
        local CoreGui = game:GetService("CoreGui")
        if CoreGui then table.insert(containers, CoreGui) end
    end)
    pcall(function()
        local Players = game:GetService("Players")
        if Players.LocalPlayer and Players.LocalPlayer:FindFirstChild("PlayerGui") then
            table.insert(containers, Players.LocalPlayer.PlayerGui)
        end
    end)
    pcall(function()
        local sound = game:GetService("SoundService"):FindFirstChild("xzypAudio")
        if sound then sound:Destroy() end
    end)
    for _, parent in ipairs(containers) do
        pcall(function()
            for _, child in ipairs(parent:GetChildren()) do
                if child.Name == "WASOR_UI" or child.Name == "MeteorRobloxGUI" or child.Name == "WallWalkToggleUI" or child.Name == "DiscordNetworkHub" or child.Name == "MinimapGui" or child.Name == "VoidCustomNametag" or child.Name == "EulaFrame" or child.Name == "WASOR_PaperDollHUD" or child.Name == "WASOR_ESPPreviewGui" or child.Name == "MinimalVisualizerGui" or child.Name == "VoidNo3DCoverGui" or child.Name == "TranscendingViewportGui" or child.Name == "xzypMusicPlayer" or child.Name == "WASOR_MobileFloatingBinds" or child.Name == "WASOR_PlaceCheckpointsGui" or child.Name == "WASOR_PlayerLogsGui" then
                    pcall(function() child:Destroy() end)
                end
            end
        end)
    end
end)

_G.WASOR_LocalDevBuild = true
if legacy and legacy == _G.VoidHub then
    _G.VoidHub = nil
    if getgenv then pcall(function()
        if getgenv().VoidHub == legacy then getgenv().VoidHub = nil end
    end) end
end
legacy = nil
_G.WASOR = {}
session.hub = _G.WASOR
local VH = _G.WASOR
if getgenv then pcall(function() getgenv().WASOR = VH; getgenv().WASOR_LocalDevBuild = true end) end

local CoreModules = {
    "Core/Services",
    "Core/State",
    "Core/Utils",
    "Core/Config",
    "Core/Localization",
    "Core/Logger",
    "Core/Cleanup",
    "Core/UILists",
    "Core/UIAnimations",
    "Core/UITheme",
    "Core/UINotifications",
    "Core/UIControls",
    "Core/UI",
    "Core/UIHistory",
    "Core/HUDStats"
}

local function logInitCrash(context, err, stack)
    if VH.Logger and VH.Logger.logCrash then
        VH.Logger.logCrash(context, err, stack)
    else
        local timestamp = os.date("%Y-%m-%d %H:%M:%S")
        local crashMsg = string.format("==================== CRASH LOG [%s] ====================\nContext: %s\nError: %s\nTraceback:\n%s\n=================================================================\n\n", timestamp, tostring(context), tostring(err), tostring(stack or "N/A"))
        warn(string.format("[WASOR CRASH] [%s] Error: %s\nTraceback:\n%s", tostring(context), tostring(err), tostring(stack or "")))
        pcall(function()
            if writefile then
                local filename = "WASOR_crash.log"
                if isfile and isfile(filename) then
                    if appendfile then appendfile(filename, crashMsg)
                    else writefile(filename, readfile(filename) .. crashMsg) end
                else writefile(filename, crashMsg) end
            end
        end)
    end
end

local function prepareSource(content)
    if type(content) == "string" and _G.WASOR == session.hub and _G.VoidHub == nil
        and content:find("_G.VoidHub", 1, true) then
        _G.VoidHub = session.hub
    end
    return content
end

_G.WASOR.readMusicPlayer = function()
    return prepareSource(readfile("WASOR/musicplayer.lua"))
end

_G.WASOR.readChatHub = function()
    return prepareSource(readfile("WASOR/CompatibleScripts/Chathub.lua"))
end

local function executeFile(path)
    if readfile and isfile and loadstring then
        local fullPath = "WASOR/" .. path .. ".lua"
        if not isfile(fullPath) then error("Missing " .. fullPath, 0) end
        local content = readfile(fullPath)
        local fn, parseErr = loadstring(prepareSource(content), fullPath)
        if not fn then error(parseErr, 0) end
        return fn()
    end
    local target = script
    for segment in path:gmatch("[^/]+") do
        target = target and target:FindFirstChild(segment)
    end
    if not target or not target:IsA("ModuleScript") then error("Missing " .. path, 0) end
    return require(target)
end

VH.moduleErrors = {}
local function runFile(path)
    local ok, trace = xpcall(function() executeFile(path) end, function(e)
        return debug.traceback(tostring(e), 2)
    end)
    if ok then return end
    logInitCrash(path, trace:match("^[^\n]+") or path, trace)
    if path:sub(1, 5) == "Core/" then error("Failed to load " .. path .. ": " .. tostring(trace), 0) end
    table.insert(VH.moduleErrors, path)
end

local Modules = {
    "Modules/Combat/GodMode",
    "Modules/Combat/AutoplayBot",
    "Modules/Combat/KillAura",
    "Modules/Combat/SilentAim",
    "Modules/Combat/NoRecoil",
    "Modules/Combat/AutoClicker",
    "Modules/Combat/Aimbot",
    "Modules/Combat/Aimlock",
    "Modules/Combat/Triggerbot",
    "Modules/Combat/FlingPlayer",
    "Modules/Combat/FlingAll",
    "Modules/Combat/WalkFling",
    "Modules/Combat/AnnoyPlayer",
    "Modules/Combat/AntiKnockback",

    "Modules/Player/ResetCharacter",
    "Modules/Player/InstantRespawn",
    "Modules/Player/NametagCustomizer",
    "Modules/Player/UINameSpoof",
    "Modules/Player/CustomIdleAnimation",
    "Modules/Player/ForceShiftLock",
    "Modules/Player/UnlockMaxZoom",
    "Modules/Player/GiveBTools",
    "Modules/Player/ClickDelete",
    "Modules/Player/ClickTeleport",
    "Modules/Player/AntiAFK",
    "Modules/Player/AutoRejoin",
    "Modules/Player/SpectateFreecam",
    "Modules/Player/HatDrop",
    "Modules/Player/ReturnByDeath",
    "Modules/Player/PlayerChecker",
    "Modules/Player/AntiTrip",
    "Modules/Player/Fakeout",
    "Modules/Player/NilCharacter",
    "Modules/Player/PlayerLogs",

    "Modules/Movement/SpeedModification",
    "Modules/Movement/SprintSpeedBoost",
    "Modules/Movement/JumpHackStrength",
    "Modules/Movement/Climb",
    "Modules/Movement/WallRun",
    "Modules/Movement/WallWalk",
    "Modules/Movement/FlyMode",
    "Modules/Movement/FlyBypass",
    "Modules/Movement/InfiniteJump",
    "Modules/Movement/AutoBunnyhop",
    "Modules/Movement/AutoWalktoMouse",
    "Modules/Movement/AirWalkPlatform",
    "Modules/Movement/NoClipPasses",
    "Modules/Movement/BlinkTeleport",
    "Modules/Movement/GhostStateMode",
    "Modules/Movement/FloatMode",
    "Modules/Movement/WaterWalk",
    "Modules/Movement/TallAnimations",
    "Modules/Movement/PlayerSpin",
    "Modules/Movement/UltraInstinct",
    "Modules/Movement/GravityModifier",
    "Modules/Movement/AntiAnchor",
    "Modules/Movement/AntiSit",
    "Modules/Movement/HeadSit",
    "Modules/Movement/AirSwim",
    "Modules/Movement/FlashbackRewind",
    "Modules/Movement/SkyPush",
    "Modules/Movement/BackpackCarry",
    "Modules/Movement/ShoulderSit",
    "Modules/Movement/Dash",
    "Modules/Movement/Drift",

    "Modules/Render/ESPBoxOutlines",
    "Modules/Render/ESPPreview",
    "Modules/Render/PaperDollHUD",
    "Modules/Render/ESPTracerLines",
    "Modules/Render/ShowPlayerNames",
    "Modules/Render/ShowHealthText",
    "Modules/Render/ShowDistanceText",
    "Modules/Render/DistanceBasedESP",
    "Modules/Render/SkeletonESP",
    "Modules/Render/Chams",
    "Modules/Render/SkipTeammates",
    "Modules/Render/LineOfSight",
    "Modules/Render/NetworkUserTags",
    "Modules/Render/MapXRay",
    "Modules/Render/NoFog",
    "Modules/Render/ClearVision",
    "Modules/Render/No3DRendering",
    "Modules/Render/LagReducer",
    "Modules/Render/FullBrightMode",
    "Modules/Render/TimeofDayCycle",
    "Modules/Render/FieldofView",
    "Modules/Render/OptifineZoom",
    "Modules/Render/OutOfViewIndicators",
    "Modules/Render/Minimap",
    "Modules/Render/Radar",
    "Modules/Render/SkyboxChanger",
    "Modules/Render/AudioVisualizer",
    "Modules/Render/ViewportESP",
    "Modules/Render/HeadsUpOverheads",
    "Modules/Render/UltraShaders",
    "Modules/Render/NPCESP",

    "Modules/World/InstantPrompts",
    "Modules/World/FireAllPrompts",
    "Modules/World/FireCDDetectors",
    "Modules/World/AutoTriggerPrompts",
    "Modules/World/ToolMagnet",
    "Modules/World/AutoJumpEdges",
    "Modules/World/AntiFlingSystem",
    "Modules/World/SaveCurrentLocation",
    "Modules/World/WarptoSavedLocation",
    "Modules/World/PlaceCheckpoints",
    "Modules/World/DestroyKillbricks",
    "Modules/World/DestroySeats",
    "Modules/World/AntiVoidNet",
    "Modules/World/FireTouchinterests",
    "Modules/World/Blackhole",

    "Modules/Misc/ServerControls",
    "Modules/Misc/ServerPicker",
    "Modules/Misc/FavoritesManager",
    "Modules/Misc/OnlineFriends",
    "Modules/Misc/ChatLogger",
    "Modules/Misc/ExternalScriptsHub",
    "Modules/Misc/Fun",
    "Modules/Misc/UNCcomplianceAudits",
    "Modules/Misc/ConsoleLogViewer",
    "Modules/Misc/SettingsKeybinds",
    "Modules/Misc/HideLoadingScreen",
    "Modules/Misc/NetworkChatHub",
    "Modules/Misc/SaveGame",
    "Modules/Misc/MusicPlayer",
    "Modules/Misc/RobloxVersion",
    "Modules/Misc/AdonisBypass",
    "Modules/Misc/ChatEdit",
    "Modules/Misc/VCBooster",
    "Modules/Misc/MobileFloatingBinds"
}

local success, err = pcall(function()
    for _, modulePath in ipairs(CoreModules) do
        runFile(modulePath)
    end

    if VH.UI and VH.UI.InitializeUI then
        VH.UI.InitializeUI()
        local c = VH.UI.GetMainContainer and VH.UI.GetMainContainer()
        if c then c.Visible = false end
    end

    for _, modulePath in ipairs(Modules) do
        runFile(modulePath)
    end

    runFile("Core/Runtime")

    if VH.Config and VH.Config.restoreTeleportSession then
        pcall(VH.Config.restoreTeleportSession)
    end

    if VH.UI and VH.UI.selectTab then
        pcall(VH.UI.selectTab, "Modules")
    end
    if VH.UI and VH.UI.updateAllModuleVisuals then
        pcall(VH.UI.updateAllModuleVisuals)
    end
end)

if not success then
    warn("[WASOR Loader] Initialization error: " .. tostring(err))
else
    if #VH.moduleErrors > 0 then
        warn("[WASOR] Modules unavailable: " .. table.concat(VH.moduleErrors, ", "))
    else
        print("[WASOR] Loader: FileBuild")
    end
end

session.ready = success
end

local ok, err = xpcall(runLoader, function(reason)
    return debug.traceback(tostring(reason), 2)
end)
if session.close then pcall(session.close) end
if _G.WASOR_LoaderSession ~= session then return end
local hub = session.hub
local ready = ok and session.ready and hub and _G.WASOR == hub and not hub.cleanupStarted
if not ready then pcall(rollback, hub) end
_G.WASOR_Loaded = ready == true
_G.WASOR_Loading = false
_G.WASOR_IsReloading = nil
_G.WASOR_LoadingTime = nil
_G.WASOR_LoaderSession = nil
if not ok then
    warn("[WASOR] Startup failed: " .. tostring(err))
elseif ready and hub.UI and hub.UI.startPostLoadSequence then
    local started, reason = pcall(hub.UI.startPostLoadSequence)
    if not started and _G.WASOR == hub then
        _G.WASOR_Loaded = false
        pcall(rollback, hub)
        warn("[WASOR] UI startup failed: " .. tostring(reason))
    end
end
