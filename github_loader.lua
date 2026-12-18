local _loaderNow = tick()
if _G.WASOR_Loading == true and _G.WASOR_LoadingTime and (_loaderNow - _G.WASOR_LoadingTime) < 15 then
    warn("[WASOR 5.5] Injection already in progress. Aborting duplicate execution.")
    return
end

local _hasLiveGui = (_G.WASOR_ScreenGui and _G.WASOR_ScreenGui.Parent ~= nil)
    and (_G.VoidHub and _G.VoidHub.UI and _G.VoidHub.UI.GetMainContainer and _G.VoidHub.UI.GetMainContainer() and _G.VoidHub.UI.GetMainContainer().Parent ~= nil)
if _G.WASOR_Loaded == true and _hasLiveGui and not _G.WASOR_IsReloading then
    pcall(function()
        if _G.VoidHub and _G.VoidHub.UI then
            local c = _G.VoidHub.UI.GetMainContainer and _G.VoidHub.UI.GetMainContainer()
            if c then
                c.Visible = true
                if _G.VoidHub.State then _G.VoidHub.State.uiVisible = true end
            end
            if _G.VoidHub.Utils and _G.VoidHub.Utils.notify then
                _G.VoidHub.Utils.notify("WASOR is already running! (UI Shown)", Color3.fromRGB(141, 47, 196))
            end
        end
    end)
    return
end

_G.WASOR_Loading = true
_G.WASOR_LoadingTime = _loaderNow

task.spawn(function()
    pcall(function()
        local s = Instance.new("Sound")
        s.Name = "WASOR_StartupSound"
        s.SoundId = "rbxassetid://92927842693188"
        s.Volume = 1
        s.Parent = game:GetService("SoundService") or workspace
        if not s.IsLoaded then
            pcall(function() s.Loaded:Wait() end)
        end
        s:Play()
        s.Ended:Connect(function()
            pcall(function() s:Destroy() end)
        end)
        task.delay(15, function()
            if s and s.Parent then
                pcall(function() s:Destroy() end)
            end
        end)
    end)
end)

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
        if _G.VoidHub and type(_G.VoidHub) == "table" and _G.VoidHub.Cleanup and _G.VoidHub.Cleanup.cleanupAll then
            _G.VoidHub.Cleanup.cleanupAll()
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
    pcall(function()
        if cleardrawcache then
            cleardrawcache()
        end
    end)
    _G.VoidHub = nil
    _G.WASOR_Loaded = nil
    _G.WASOR_Reloading = nil
    _G.WASOR_IsReloading = nil
    print("[WASOR 5.5] Existing instance detected. Cleaned up and reloading...")
end

if _G.VoidHub and type(_G.VoidHub) == "table" and _G.VoidHub.Cleanup and _G.VoidHub.Cleanup.cleanupAll then
    pcall(_G.VoidHub.Cleanup.cleanupAll)
end

pcall(function()
    if cleardrawcache then
        cleardrawcache()
    end
end)

pcall(function()
    if delfile and isfile and isfile("autoexec/WASOR.lua") then
        delfile("autoexec/WASOR.lua")
    end
end)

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
        local hrp = char:FindFirstChild("HumanoidRootPart")
        if hrp then hrp.CanCollide = false end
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
    for _, parent in ipairs(containers) do
        pcall(function()
            for _, child in ipairs(parent:GetChildren()) do
                if child.Name == "MeteorRobloxGUI" or child.Name == "WallWalkToggleUI" or child.Name == "DiscordNetworkHub" or child.Name == "MinimapGui" or child.Name == "VoidCustomNametag" or child.Name == "EulaFrame" or child.Name == "WASOR_PaperDollHUD" or child.Name == "WASOR_ESPPreviewGui" or child.Name == "MinimalVisualizerGui" or child.Name == "VoidNo3DCoverGui" or child.Name == "TranscendingViewportGui" or child.Name == "xzypMusicPlayer" or child.Name == "WASOR_MobileFloatingBinds" or child.Name == "WASOR_PlaceCheckpointsGui" or child.Name == "WASOR_PlayerLogsGui" or child.Name == "WASOR_DeltaKeyboardPrompt" or child:FindFirstChild("MainUIContainer") or child:FindFirstChild("StudioTopRibbon") then
                    pcall(function() child:Destroy() end)
                end
            end
        end)
    end
end)

_G.VoidHub = {}
if getgenv then pcall(function() getgenv().VoidHub = _G.VoidHub end) end

local Wallpapers = {
    "https://i.pinimg.com/736x/3d/60/f1/3d60f1d1d3d16d222b0e9944cc26c631.jpg",
    "https://i.pinimg.com/1200x/28/e2/57/28e257b746182ca3b70ce04f2785a35f.jpg",
    "https://i.pinimg.com/736x/7f/17/d8/7f17d86c487a8a1072122d3a084d7e6f.jpg",
    "https://i.pinimg.com/1200x/3a/b9/fe/3ab9febe374d7adde7f69464df9129c8.jpg",
    "https://i.pinimg.com/736x/e6/29/a7/e629a7903924beb41bd1586255502667.jpg",
    "https://i.pinimg.com/736x/a4/50/8b/a4508bab44e95df8b5bf7a6bab405d77.jpg",
    "https://i.pinimg.com/736x/30/50/4c/30504cd470176b3b369b80aa52750de3.jpg",
    "https://i.pinimg.com/736x/f8/dc/d4/f8dcd4d0bf9c7f4452052d319c913b2a.jpg",
    "https://i.pinimg.com/1200x/3e/1d/84/3e1d84ed48093d0960d50afc8165004e.jpg",
    "https://i.pinimg.com/736x/d5/4e/d3/d54ed3a47092eedef1e80791f7b202ea.jpg",
}

local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer or Players.PlayerAdded:Wait()

local function getSafeContainer()
    if gethui then
        local ok, hui = pcall(gethui)
        if ok and hui then return hui end
    end
    if get_hidden_gui then
        local ok, hg = pcall(get_hidden_gui)
        if ok and hg then return hg end
    end
    local ok, coreGui = pcall(function() return game:GetService("CoreGui") end)
    if ok and coreGui then return coreGui end
    return LocalPlayer:WaitForChild("PlayerGui")
end

local function getGuiContainers()
    local containers = {}
    if gethui then
        local ok, hui = pcall(gethui)
        if ok and hui then table.insert(containers, hui) end
    end
    if get_hidden_gui then
        local ok, hg = pcall(get_hidden_gui)
        if ok and hg then table.insert(containers, hg) end
    end
    local ok, coreGui = pcall(function() return game:GetService("CoreGui") end)
    if ok and coreGui then table.insert(containers, coreGui) end
    if LocalPlayer and LocalPlayer:FindFirstChild("PlayerGui") then
        table.insert(containers, LocalPlayer.PlayerGui)
    end
    return containers
end

local ScreenContainer = getSafeContainer()

for _, child in ipairs(ScreenContainer:GetChildren()) do
    if child.Name == "WASOR_Minimal_LoadingScreen" or (not isReloadingSession and (child.Name == "WASOR_UpdateWarning" or child.Name == "WASOR_ReloadWarning")) then
        pcall(function() child:Destroy() end)
    end
end

local loadingScreenMode = "Normal"
local loaderMotion = true
local loaderAccent = Color3.fromRGB(161, 108, 255)
pcall(function()
    if readfile and isfile then
        if isfile("WASOR_Cache/loading_mode.txt") then
            local mode = readfile("WASOR_Cache/loading_mode.txt")
            if mode and #mode > 0 then loadingScreenMode = mode end
        end
        if isfile("utility_hub_config.json") then
            local HttpService = game:GetService("HttpService")
            local cfg = HttpService:JSONDecode(readfile("utility_hub_config.json"))
            if type(cfg) ~= "table" then return end
            loaderMotion = cfg.UIAnimations ~= false
            local colors = {
                Purple = Color3.fromRGB(171, 92, 226), Red = Color3.fromRGB(251, 86, 98),
                Green = Color3.fromRGB(46, 204, 113), Blue = Color3.fromRGB(72, 157, 240),
                Yellow = Color3.fromRGB(241, 196, 15), Cyan = Color3.fromRGB(26, 188, 156),
                Pink = Color3.fromRGB(232, 80, 166), Orange = Color3.fromRGB(243, 144, 64),
                Sunset = Color3.fromRGB(255, 116, 70), Emerald = Color3.fromRGB(19, 206, 139),
                ["Gold Rush"] = Color3.fromRGB(255, 215, 0)
            }
            loaderAccent = colors[cfg.ThemeColor] or loaderAccent
            if not isfile("WASOR_Cache/loading_mode.txt") and cfg.LoadingScreenMode then
                loadingScreenMode = cfg.LoadingScreenMode
            end
        end
    end
end)

local function validWallpaper(data)
    return type(data) == "string" and #data > 256 and
        (data:sub(1,3) == "\255\216\255" or data:sub(1,8) == "\137PNG\r\n\26\n")
end

local function loadWallpaper(url, cachedOnly)
    local asset = getcustomasset or getsynasset
    if not asset or not isfile or not readfile then return end
    local path = "WASOR_Assets/wp_" .. url:match("([^/]+)%.jpg$") .. ".jpg"
    local function cached(file)
        local ok, result = pcall(function()
            if isfile(file) and validWallpaper(readfile(file)) then return asset(file) end
        end)
        if ok and type(result) == "string" and result ~= "" then return result end
    end
    local hit = cached(path)
    if hit or cachedOnly or not writefile then return hit end
    local req = (syn and syn.request) or (http and http.request) or http_request or request
    local data
    if req then
        local ok,res = pcall(req,{Url=url, Method="GET", Headers={["User-Agent"]="Mozilla/5.0"}})
        if ok and type(res)=="table" and tonumber(res.StatusCode or res.status_code or 200)==200 then
            data=res.Body or res.body or res.Data or res.data
        end
    end
    if not validWallpaper(data) then
        local ok,body = pcall(function() return game:HttpGet(url) end)
        if not ok or not validWallpaper(body) then return end
        data=body
    end
    if makefolder then pcall(makefolder,"WASOR_Assets") end
    if pcall(writefile,path,data) then return cached(path) end
end

local LoadingScreenGui = nil
local MainFrame = nil
local BgImage = nil
local RightContainer = nil
local BarFill = nil
local BarTip = nil
local StatusText = nil
local PercentText = nil
local UpdateLabel = nil
local loadingClosed = false
local targetProgressAlpha = 0
local displayedProgressAlpha = 0
local loadingRenderConn = nil

local function setLoaderTargetAlpha(alpha, statusMsg)
    targetProgressAlpha = math.clamp(alpha or targetProgressAlpha, targetProgressAlpha, 1)
    if StatusText and statusMsg then
        StatusText.Text = statusMsg
    end
end

local function stopLoadingRenderLoop()
    if loadingRenderConn then
        pcall(function() loadingRenderConn:Disconnect() end)
        loadingRenderConn = nil
    end
end

loadingScreenMode = tostring(loadingScreenMode):match("^%s*(.-)%s*$")
if not table.find({"Fully Hidden", "No Image", "Transparent", "Normal"}, loadingScreenMode) then loadingScreenMode = "Normal" end
if loadingScreenMode ~= "Fully Hidden" then
    local chosenUrl = nil
    if loadingScreenMode == "Normal" and #Wallpapers > 0 then
        local entropy = os.time() + math.floor(os.clock() * 1000000) + math.floor(tick() * 1000)
        local rng = Random.new(entropy)
        chosenUrl = Wallpapers[rng:NextInteger(1, #Wallpapers)]
    end

    LoadingScreenGui = Instance.new("ScreenGui")
    LoadingScreenGui.Name = "WASOR_Minimal_LoadingScreen"
    LoadingScreenGui.ResetOnSpawn = false
    LoadingScreenGui.IgnoreGuiInset = true
    LoadingScreenGui.DisplayOrder = 2147483647
    LoadingScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Global

    pcall(function() LoadingScreenGui.ScreenInsets = Enum.ScreenInsets.None end)
    pcall(function() LoadingScreenGui.ClipToDeviceSafeArea = false end)

    MainFrame = Instance.new("Frame")
    MainFrame.Name = "MainFrame"
    MainFrame.Size = UDim2.new(1, 0, 1, 0)
    MainFrame.Position = UDim2.new(0, 0, 0, 0)
    MainFrame.BorderSizePixel = 0
    MainFrame.ZIndex = 2147483640

    if loadingScreenMode == "Transparent" then
        MainFrame.BackgroundTransparency = 1
        MainFrame.Active = false
    elseif loadingScreenMode == "No Image" then
        MainFrame.BackgroundColor3 = Color3.fromRGB(12, 10, 16)
        MainFrame.BackgroundTransparency = 1
        MainFrame.Active = true
    else
        MainFrame.BackgroundColor3 = Color3.fromRGB(8, 8, 12)
        MainFrame.BackgroundTransparency = 1
        MainFrame.Active = true
    end
    MainFrame.Parent = LoadingScreenGui

    if loadingScreenMode == "Normal" then
        BgImage = Instance.new("ImageLabel")
        BgImage.Name = "BgImage"
        BgImage.Size = UDim2.new(1, 0, 1, 0)
        BgImage.Position = UDim2.new(0, 0, 0, 0)
        BgImage.BackgroundTransparency = 1
        BgImage.ScaleType = Enum.ScaleType.Crop
        BgImage.ImageTransparency = 1
        BgImage.ZIndex = 2147483641
        BgImage.Parent = MainFrame

        local Vignette = Instance.new("Frame")
        Vignette.Name = "Vignette"
        Vignette.Size = UDim2.new(1, 0, 1, 0)
        Vignette.BackgroundColor3 = Color3.fromRGB(6, 7, 12)
        Vignette.BackgroundTransparency = 0.55
        Vignette.BorderSizePixel = 0
        Vignette.ZIndex = 2147483642
        Vignette.Parent = MainFrame
        local VigGrad = Instance.new("UIGradient")
        VigGrad.Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.72),
            NumberSequenceKeypoint.new(0.65, 0.45),
            NumberSequenceKeypoint.new(1, 0.12)
        })
        VigGrad.Rotation = 135
        VigGrad.Parent = Vignette
    end

    -- The loader runs before Core.UI. Keep its layout independent of the module cache.
    local function reveal(object, seconds, properties)
        if not loaderMotion then
            for property, value in pairs(properties) do object[property] = value end
            return
        end
        TweenService:Create(object, TweenInfo.new(seconds, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), properties):Play()
    end

    RightContainer = Instance.new("Frame")
    RightContainer.Name = "LaunchCard"
    RightContainer.AnchorPoint = Vector2.new(1, 1)
    RightContainer.Position = UDim2.new(1, -20, 1, -10)
    RightContainer.Size = UDim2.new(1, -40, 0, 148)
    RightContainer.BackgroundColor3 = Color3.fromRGB(13, 15, 22)
    RightContainer.BackgroundTransparency = 1
    RightContainer.BorderSizePixel = 0
    RightContainer.ZIndex = 2147483644
    RightContainer.Parent = MainFrame
    Instance.new("UISizeConstraint", RightContainer).MaxSize = Vector2.new(396, 148)
    Instance.new("UICorner", RightContainer).CornerRadius = UDim.new(0, 6)
    local edge = Instance.new("UIStroke", RightContainer)
    edge.Color = Color3.fromRGB(66, 70, 84)
    edge.Transparency = 1
    local tint = Instance.new("UIGradient", RightContainer)
    tint.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(175, 183, 216))
    tint.Rotation = 48

    local function label(name, text, x, y, width, height, size, color, bold)
        local node = Instance.new("TextLabel")
        node.Name = name
        node.Position = UDim2.fromOffset(x, y)
        node.Size = UDim2.new(1, -width, 0, height)
        node.Font = bold and Enum.Font.GothamBold or Enum.Font.GothamMedium
        pcall(function()
            node.FontFace = Font.new("rbxasset://fonts/families/Roboto.json", Enum.FontWeight.Bold, Enum.FontStyle.Normal)
        end)
        node.TextSize = size
        node.TextColor3 = color
        node.TextXAlignment = Enum.TextXAlignment.Left
        node.TextTruncate = Enum.TextTruncate.AtEnd
        node.BackgroundTransparency = 1
        node.TextTransparency = 1
        node.Text = text
        node.ZIndex = 2147483646
        node.Parent = RightContainer
        return node
    end
    local white = Color3.fromRGB(245, 247, 255)
    local muted = Color3.fromRGB(175, 182, 202)
    local title = label("TitleLabel", "WASOR", 20, 14, 106, 30, 24, white, true)
    local version = label("Version", "v5.5", 0, 19, 0, 21, 11, white, true)
    version.Position = UDim2.new(1, -66, 0, 19)
    version.Size = UDim2.fromOffset(46, 21)
    version.TextXAlignment = Enum.TextXAlignment.Center
    version.BackgroundColor3 = Color3.fromRGB(80, 85, 102)
    Instance.new("UICorner", version).CornerRadius = UDim.new(0, 7)
    local subtitle = label("SubtitleLabel", "We Are Skidding On Roblox", 20, 44, 40, 17, 12, muted)
    StatusText = label("StatusText", "Initializing WASOR…", 20, 74, 100, 19, 12, white)
    PercentText = label("PercentText", "0%", 0, 74, 20, 19, 13, loaderAccent:Lerp(white, 0.42), true)
    PercentText.TextXAlignment = Enum.TextXAlignment.Right
    UpdateLabel = label("UpdateLabel", "", 20, 115, 40, 18, 11, muted)

    local track = Instance.new("Frame")
    track.Name = "Progress"
    track.Size = UDim2.new(1, -40, 0, 5)
    track.Position = UDim2.fromOffset(20, 101)
    track.BackgroundColor3 = Color3.fromRGB(52, 56, 74)
    track.BorderSizePixel = 0
    track.ZIndex = 2147483645
    track.Parent = RightContainer
    Instance.new("UICorner", track).CornerRadius = UDim.new(1, 0)
    BarFill = Instance.new("Frame")
    BarFill.Size = UDim2.fromScale(0, 1)
    BarFill.BackgroundColor3 = white
    BarFill.BorderSizePixel = 0
    BarFill.ZIndex = 2147483646
    BarFill.Parent = track
    Instance.new("UICorner", BarFill).CornerRadius = UDim.new(1, 0)
    local gradient = Instance.new("UIGradient", BarFill)
    gradient.Color = ColorSequence.new(loaderAccent, PercentText.TextColor3)
    BarTip = Instance.new("Frame")
    BarTip.AnchorPoint = Vector2.new(0.5, 0.5)
    BarTip.Position = UDim2.fromScale(1, 0.5)
    BarTip.Size = UDim2.fromOffset(7, 7)
    BarTip.BackgroundColor3 = white
    BarTip.BorderSizePixel = 0
    BarTip.ZIndex = 2147483647
    BarTip.Parent = BarFill
    Instance.new("UICorner", BarTip).CornerRadius = UDim.new(1, 0)

    LoadingScreenGui.Parent = ScreenContainer
    if loadingScreenMode ~= "Transparent" then reveal(MainFrame, 0.22, {BackgroundTransparency = 0}) end
    reveal(RightContainer, 0.32, {Position = UDim2.new(1, -20, 1, -24)})
    reveal(RightContainer, 0.32, {
        BackgroundTransparency = loadingScreenMode == "Transparent" and 0.21 or 0.05
    })
    reveal(edge, 0.28, {Transparency = 0.47})
    reveal(version, 0.26, {BackgroundTransparency = 0.76})
    for i, item in ipairs({title, version, subtitle, StatusText, PercentText, UpdateLabel}) do
        reveal(item, 0.14 + i * 0.03, {TextTransparency = 0})
    end

    -- Non-blocking asynchronous wallpaper hydration & fade-in
    if BgImage and chosenUrl then
        task.spawn(function()
            local function active()
                return not loadingClosed and BgImage.Parent
            end
            local start = table.find(Wallpapers, chosenUrl) or 1
            -- Use bundled artwork while the selected wallpaper is in flight.
            local asset = getcustomasset or getsynasset
            if asset and isfile then
                for _,base in ipairs({"WASOR_Assets/","WASOR/WASOR_Assets/","WASOR-main/WASOR_Assets/"}) do
                    local ok,texture=pcall(function()
                        local path=base.."carbon_bg.png"
                        return isfile(path) and asset(path)
                    end)
                    if ok and texture and active() then
                        local fallback=Instance.new("ImageLabel")
                        fallback.Name="CarbonFallback"
                        fallback.Size=UDim2.fromScale(1,1)
                        fallback.BackgroundTransparency=1
                        fallback.ScaleType=Enum.ScaleType.Crop
                        fallback.ZIndex=BgImage.ZIndex-1
                        fallback.Image=texture
                        fallback.Parent=MainFrame
                        break
                    end
                end
            end
            -- Try the actual draw first. A previous cache hit must not pin one wallpaper forever.
            local function show(url, cachedOnly)
                if not active() then return true end
                local uri = loadWallpaper(url, cachedOnly)
                if not active() then return true end
                if not uri then return false end
                BgImage.Image = uri
                local deadline = os.clock() + 1.25
                repeat task.wait(0.05) until not active() or BgImage.IsLoaded or os.clock() >= deadline
                return not active() or BgImage.IsLoaded
            end
            if show(chosenUrl, false) then return end
            for pass = 1, 2 do
                for offset = 1, (pass == 1 and #Wallpapers - 1 or math.min(2, #Wallpapers - 1)) do
                    if show(Wallpapers[(start + offset - 1) % #Wallpapers + 1], pass == 1) then return end
                end
            end
            if active() and not BgImage.IsLoaded and UpdateLabel.Text == "" then
                UpdateLabel.Text = "Wallpaper unavailable"
            end
        end)
    end

    -- Keep the dark fallback until the wallpaper can actually be drawn.
    local waitingForImage = BgImage ~= nil and chosenUrl ~= nil
    local function revealWallpaper()
        if not BgImage.Parent or BgImage.Image == "" or not BgImage.IsLoaded then return end
        waitingForImage = false
        reveal(BgImage, 0.45, {ImageTransparency = 0.12})
        reveal(RightContainer, 0.32, {BackgroundTransparency = 1})
        reveal(edge, 0.24, {Transparency = 1})
        for _, text in ipairs({title, version, subtitle, StatusText, PercentText, UpdateLabel}) do
            reveal(text, 0.24, {TextStrokeTransparency = 0.62})
        end
    end

    local lastPercent = -1
    loadingRenderConn = RunService.RenderStepped:Connect(function(dt)
        if loadingClosed or not LoadingScreenGui or not LoadingScreenGui.Parent then
            stopLoadingRenderLoop()
            return
        end
        local step = loaderMotion and (1 - math.exp(-15 * dt)) or 1
        if waitingForImage then revealWallpaper() end
        displayedProgressAlpha = displayedProgressAlpha + (targetProgressAlpha - displayedProgressAlpha) * step
        if targetProgressAlpha >= 0.999 and displayedProgressAlpha > 0.992 then
            displayedProgressAlpha = 1
        end
        if BarFill and BarFill.Parent then
            BarFill.Size = UDim2.new(math.clamp(displayedProgressAlpha, 0, 1), 0, 1, 0)
        end
        if loaderMotion and BarTip and BarTip.Parent then
            BarTip.BackgroundTransparency = 0.15 + 0.25 * math.abs(math.sin(os.clock() * 5))
        end
        if PercentText and PercentText.Parent then
            local percent = math.floor(displayedProgressAlpha * 100 + 0.5)
            if percent ~= lastPercent then
                lastPercent = percent
                PercentText.Text = tostring(percent) .. "%"
            end
        end
    end)

    -- Allow first frame of loading screen to paint immediately before blocking HTTP/cache work
    task.wait()
end

local GITHUB_USERNAME = "MizunoSync"
local GITHUB_REPO = "WASOR"
local GITHUB_BRANCH = "main"

local BASE_URL = string.format("https://raw.githubusercontent.com/%s/%s/%s/", GITHUB_USERNAME, GITHUB_REPO, GITHUB_BRANCH)
_G.WASOR_LocalDevBuild = false
_G.WASOR_QueueLoaderUrl = BASE_URL .. "github_loader.lua"
if getgenv then
    pcall(function()
        getgenv().WASOR_LocalDevBuild = false
        getgenv().WASOR_QueueLoaderUrl = _G.WASOR_QueueLoaderUrl
    end)
end

local CoreModules = {
    "Core/Services",
    "Core/State",
    "Core/Utils",
    "Core/Config",
    "Core/Localization",
    "Core/Logger",
    "Core/Cleanup",
    "Core/UI"
}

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
    "Modules/Player/PlayerChecker",
    "Modules/Player/HatDrop",
    "Modules/Player/ReturnByDeath",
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

local hasFileSystem = (writefile and readfile and isfile and makefolder and isfolder)

local function writeCrashLog(context, err, stack)
    local timestamp = os.date("%Y-%m-%d %H:%M:%S")
    local crashMsg = string.format("==================== CRASH LOG [%s] ====================\nContext: %s\nError: %s\nTraceback:\n%s\n=================================================================\n\n", timestamp, tostring(context), tostring(err), tostring(stack or "N/A"))
    warn(string.format("[WASOR CRASH] [%s] Error: %s\nTraceback:\n%s", tostring(context), tostring(err), tostring(stack or "")))
    pcall(function()
        if writefile then
            local filename = "WASOR_crash.log"
            if isfile and isfile(filename) then
                if appendfile then
                    appendfile(filename, crashMsg)
                else
                    local cur = readfile(filename)
                    writefile(filename, cur .. crashMsg)
                end
            else
                writefile(filename, crashMsg)
            end
        end
    end)
end

local function httpRequest(url)
    local reqFn = (syn and syn.request) or (http and http.request) or http_request or request
    if reqFn then
        local ok, res = pcall(reqFn, {
            Url = url,
            Method = "GET",
            Headers = {
                ["User-Agent"] = "Mozilla/5.0 (Windows NT 10.0; Win64; x64)",
                ["Cache-Control"] = "no-cache",
                ["Pragma"] = "no-cache"
            }
        })
        if ok and res and type(res) == "table" then
            local body = res.Body or res.body or res.data or res.Data
            local status = res.StatusCode or res.status_code or res.Status or res.status or 200
            if (status == 200 or status == "OK") and type(body) == "string" and #body > 0 then
                return body
            end
        end
    end
    local ok, res = pcall(function()
        return game:HttpGet(url)
    end)
    if ok and type(res) == "string" and #res > 0 then
        return res
    end
    return nil
end

local function getLatestCommitSHA()
    local atomUrl = string.format("https://github.com/%s/%s/commits/%s.atom", GITHUB_USERNAME, GITHUB_REPO, GITHUB_BRANCH)
    local atomRes = httpRequest(atomUrl)
    if atomRes and type(atomRes) == "string" then
        local sha = atomRes:match("Commit/(%w+)")
        if sha and #sha == 40 then
            return sha
        end
    end

    local patchUrl = string.format("https://github.com/%s/%s/commit/%s.patch", GITHUB_USERNAME, GITHUB_REPO, GITHUB_BRANCH)
    local patchRes = httpRequest(patchUrl)
    if patchRes and type(patchRes) == "string" then
        local sha = patchRes:match("From%s+(%w+)")
        if sha and #sha == 40 then
            return sha
        end
    end

    local apiUrl = string.format("https://api.github.com/repos/%s/%s/commits/%s", GITHUB_USERNAME, GITHUB_REPO, GITHUB_BRANCH)
    local response = httpRequest(apiUrl)
    if response and type(response) == "string" then
        local sha = response:match('"sha"%s*:%s*"([^"]+)"')
        if sha and #sha == 40 then
            return sha
        end
    end

    return nil
end

local forceUpdate = (_G.WASOR_FORCE_UPDATE == true or _G.WASOR_NO_CACHE == true)
local cachedSHA = nil
local latestSHA = nil
local useCache = false

if hasFileSystem then
    if not isfolder("WASOR_Cache") then
        pcall(makefolder, "WASOR_Cache")
    end
    if forceUpdate then
        pcall(delfile, "WASOR_Cache/commit_sha.txt")
    elseif isfile("WASOR_Cache/commit_sha.txt") then
        local success, val = pcall(readfile, "WASOR_Cache/commit_sha.txt")
        if success and val and type(val) == "string" and #val >= 7 then
            cachedSHA = val:gsub("%s+", "")
        end
    end
    if not forceUpdate then
        setLoaderTargetAlpha(0.05, "Checking repository...")
        task.wait()
        latestSHA = getLatestCommitSHA()
        if latestSHA and type(latestSHA) == "string" then
            latestSHA = latestSHA:gsub("%s+", "")
        end
        if latestSHA and cachedSHA and latestSHA == cachedSHA then
            useCache = true
        elseif not latestSHA and cachedSHA then
            useCache = true
        end
        setLoaderTargetAlpha(0.08, useCache and "Using cached build..." or "Preparing update...")
    else
        setLoaderTargetAlpha(0.06, "Refreshing files...")
    end
end

local isUpdatingRepo = (not useCache)
if hasFileSystem and delfile and isfile and (forceUpdate or (latestSHA and cachedSHA ~= latestSHA)) then
    if isfile("chatroom_cache.lua") then pcall(delfile, "chatroom_cache.lua") end
    if isfile("Betterfilter.lua") then pcall(delfile, "Betterfilter.lua") end
end
local commitDisplay = (latestSHA and #latestSHA >= 7 and latestSHA:sub(1, 7)) or (latestSHA or "latest")

local UpdateWarningGui = nil
local showWarning = isReloadingSession or (isUpdatingRepo and (loadingScreenMode == "Fully Hidden" or not LoadingScreenGui))
if showWarning then
    UpdateWarningGui = ScreenContainer:FindFirstChild("WASOR_ReloadWarning") or ScreenContainer:FindFirstChild("WASOR_UpdateWarning")
    if not UpdateWarningGui then
        pcall(function()
            for _, parent in ipairs(getGuiContainers()) do
                local old = parent:FindFirstChild("WASOR_ReloadWarning") or parent:FindFirstChild("WASOR_UpdateWarning")
                if old then UpdateWarningGui = old; break end
            end
        end)
    end
    local warnText
    if isReloadingSession then
        if isUpdatingRepo then
            warnText = "W-A-S-O-R Currently reloading to commit : " .. commitDisplay .. " (0%)"
        else
            warnText = "W-A-S-O-R Currently reloading... (0%)"
        end
    else
        warnText = "W-A-S-O-R Currently updating to commit : " .. commitDisplay .. " (0%)"
    end
    if not UpdateWarningGui then
        UpdateWarningGui = Instance.new("ScreenGui")
        UpdateWarningGui.Name = isReloadingSession and "WASOR_ReloadWarning" or "WASOR_UpdateWarning"
        UpdateWarningGui.ResetOnSpawn = false
        UpdateWarningGui.IgnoreGuiInset = true
        UpdateWarningGui.DisplayOrder = 2147483647
        UpdateWarningGui.ZIndexBehavior = Enum.ZIndexBehavior.Global
        pcall(function() UpdateWarningGui.ScreenInsets = Enum.ScreenInsets.None end)

        local WarnLabel = Instance.new("TextLabel")
        WarnLabel.Name = "UpdateWarningText"
        WarnLabel.Size = UDim2.new(1, 0, 0, 50)
        WarnLabel.Position = UDim2.new(0.5, 0, 0.5, 0)
        WarnLabel.AnchorPoint = Vector2.new(0.5, 0.5)
        WarnLabel.BackgroundTransparency = 1
        WarnLabel.BorderSizePixel = 0
        WarnLabel.Text = warnText
        WarnLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
        WarnLabel.Font = Enum.Font.GothamBold
        WarnLabel.TextSize = 18
        WarnLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
        WarnLabel.TextStrokeTransparency = 0.3
        WarnLabel.Parent = UpdateWarningGui

        UpdateWarningGui.Parent = ScreenContainer
    else
        local wl = UpdateWarningGui:FindFirstChild("UpdateWarningText") or UpdateWarningGui:FindFirstChild("ReloadWarningText")
        if wl then wl.Text = warnText end
    end
end

if isReloadingSession then
    if UpdateLabel then UpdateLabel.Text = "Reloading WASOR..." end
    if StatusText then StatusText.Text = "Reloading..." end
elseif isUpdatingRepo then
    local updateMsg = "Updating to commit " .. commitDisplay
    if UpdateLabel then
        UpdateLabel.Text = updateMsg .. "..."
    end
    if StatusText then
        StatusText.Text = updateMsg .. "..."
    end
end

local downloadFailed = false

-- Keep playback on the same revision as the overlay, even after a branch update.
_G.VoidHub.readMusicPlayer = function()
    local url = latestSHA and string.format("https://raw.githubusercontent.com/%s/%s/%s/musicplayer.lua",
        GITHUB_USERNAME, GITHUB_REPO, latestSHA) or (BASE_URL .. "musicplayer.lua")
    return httpRequest(url)
end

local function runFile(path)
    local content = nil
    local cachePath = "WASOR_Cache/" .. path .. ".lua"

    if useCache and hasFileSystem and isfile(cachePath) then
        local success, cachedCode = pcall(readfile, cachePath)
        if success and cachedCode and #cachedCode > 0 then
            content = cachedCode
        end
    end

    if not content then
        local url
        if latestSHA then
            url = string.format("https://raw.githubusercontent.com/%s/%s/%s/%s.lua", GITHUB_USERNAME, GITHUB_REPO, latestSHA, path)
        else
            url = BASE_URL .. path .. ".lua?t=" .. tostring(os.time())
        end
        local result = httpRequest(url)
        if not result and latestSHA then
            result = httpRequest(BASE_URL .. path .. ".lua")
        end

        if result and #result > 0 then
            content = result
            if hasFileSystem then
                local folderPath = cachePath:match("(.+)/[^/]+$")
                if folderPath and not isfolder(folderPath) then
                    pcall(makefolder, folderPath)
                end
                pcall(writefile, cachePath, result)
            end
        else
            downloadFailed = true
            if hasFileSystem and isfile(cachePath) then
                local success, cachedCode = pcall(readfile, cachePath)
                if success and cachedCode and #cachedCode > 0 then
                    content = cachedCode
                end
            end
        end
    end

    if content then
        local func, err = loadstring(content, path)
        if func then
            local errTrace = nil
            local runSuccess, runErr = xpcall(func, function(e)
                errTrace = debug.traceback(tostring(e), 2)
                return e
            end)
            if not runSuccess then
                writeCrashLog("Runtime Error in " .. path, runErr, errTrace)
            end
        else
            writeCrashLog("Parse Error in " .. path, err, debug.traceback())
        end
    else
        writeCrashLog("Download Failed", "Failed to retrieve " .. path, debug.traceback())
    end
end

local totalModules = #CoreModules + #Modules + 3
local currentLoaded = 0

local function updateLoaderProgress(name)
    currentLoaded = currentLoaded + 1
    local rawRatio = math.clamp(currentLoaded / totalModules, 0, 1)
    local alpha = 0.08 + rawRatio * 0.90
    local statusMsg
    if isReloadingSession then
        statusMsg = name or "Reloading..."
    elseif isUpdatingRepo then
        statusMsg = name or ("Updating " .. commitDisplay .. "...")
    else
        statusMsg = name or "Loading..."
    end
    setLoaderTargetAlpha(alpha, statusMsg)
    local pct = math.floor(alpha * 100)
    if UpdateWarningGui and UpdateWarningGui.Parent then
        local wl = UpdateWarningGui:FindFirstChild("UpdateWarningText") or UpdateWarningGui:FindFirstChild("ReloadWarningText")
        if wl then
            if isReloadingSession then
                if isUpdatingRepo then
                    wl.Text = string.format("W-A-S-O-R Currently reloading to commit : %s (%d%%)", commitDisplay, pct)
                else
                    wl.Text = string.format("W-A-S-O-R Currently reloading... (%d%%)", pct)
                end
            else
                wl.Text = string.format("W-A-S-O-R Currently updating to commit : %s (%d%%)", commitDisplay, pct)
            end
        end
    end
    -- Yield briefly on cached batches so Roblox renders smooth progress without freezing frames
    if useCache and (currentLoaded % 8 == 0) then
        task.wait()
    end
end

local initSuccess, initErr = pcall(function()
    for _, modulePath in ipairs(CoreModules) do
        updateLoaderProgress(modulePath)
        runFile(modulePath)
    end

    if _G.VoidHub and _G.VoidHub.UI and _G.VoidHub.UI.InitializeUI then
        updateLoaderProgress("Core/UI")
        _G.VoidHub.UI.InitializeUI()
        local c = _G.VoidHub.UI.GetMainContainer and _G.VoidHub.UI.GetMainContainer()
        if c then c.Visible = false end
        task.wait()
    end

    for _, modulePath in ipairs(Modules) do
        updateLoaderProgress(modulePath)
        runFile(modulePath)
    end

    updateLoaderProgress("Core/Runtime")
    runFile("Core/Runtime")

    updateLoaderProgress("Finalizing...")

    if _G.VoidHub and _G.VoidHub.Config and _G.VoidHub.Config.restoreTeleportSession then
        pcall(_G.VoidHub.Config.restoreTeleportSession)
    end

    if _G.VoidHub and _G.VoidHub.UI and _G.VoidHub.UI.selectTab then
        pcall(_G.VoidHub.UI.selectTab, "Modules")
    end
    if _G.VoidHub and _G.VoidHub.UI and _G.VoidHub.UI.updateAllModuleVisuals then
        pcall(_G.VoidHub.UI.updateAllModuleVisuals)
    end
end)

setLoaderTargetAlpha(1, "Ready!")
if UpdateLabel then
    if isReloadingSession then
        if isUpdatingRepo then
            UpdateLabel.Text = "Reloaded and updated to commit " .. commitDisplay .. " (100%)!"
        else
            UpdateLabel.Text = "Reloaded WASOR (100%)!"
        end
    elseif isUpdatingRepo then
        UpdateLabel.Text = "Updated to commit " .. commitDisplay .. " (100%)!"
    end
end

if UpdateWarningGui and UpdateWarningGui.Parent then
    task.spawn(function()
        pcall(function()
            local wl = UpdateWarningGui:FindFirstChild("UpdateWarningText") or UpdateWarningGui:FindFirstChild("ReloadWarningText")
            if wl then
                local finMsg
                if isReloadingSession then
                    if isUpdatingRepo then
                        finMsg = "W-A-S-O-R Reload finished to commit : " .. commitDisplay .. " (100%)"
                    else
                        finMsg = "W-A-S-O-R Reload finished (100%)"
                    end
                else
                    finMsg = "W-A-S-O-R Update finished to commit : " .. commitDisplay .. " (100%)"
                end
                wl.Text = finMsg
                task.wait(0.65)
                local tw = TweenService:Create(wl, TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { TextTransparency = 1, TextStrokeTransparency = 1 })
                tw:Play()
                tw.Completed:Wait()
            end
            if UpdateWarningGui and UpdateWarningGui.Parent then
                UpdateWarningGui:Destroy()
            end
            UpdateWarningGui = nil
        end)
    end)
end

pcall(function()
    if _G.VoidHub and _G.VoidHub.Utils and _G.VoidHub.Utils.notify then
        if isReloadingSession then
            if isUpdatingRepo then
                _G.VoidHub.Utils.notify("W-A-S-O-R: Reload and update finished to commit " .. commitDisplay .. " (100%)", Color3.fromRGB(50, 195, 75))
            else
                _G.VoidHub.Utils.notify("W-A-S-O-R: Reload finished (100%)", Color3.fromRGB(50, 195, 75))
            end
        elseif isUpdatingRepo then
            _G.VoidHub.Utils.notify("W-A-S-O-R: Update finished to commit " .. commitDisplay .. " (100%)", Color3.fromRGB(50, 195, 75))
        end
    end
end)

local function finishLoadingAndStartUI()
    loadingClosed = true
    stopLoadingRenderLoop()
    _G.WASOR_Loading = false
    if _G.VoidHub and _G.VoidHub.UI and _G.VoidHub.UI.startPostLoadSequence then
        pcall(_G.VoidHub.UI.startPostLoadSequence)
    end
end

if LoadingScreenGui and LoadingScreenGui.Parent then
    task.spawn(function()
        pcall(function()
            local waitStart = os.clock()
            while displayedProgressAlpha < 0.99 and (os.clock() - waitStart) < 0.28 do
                task.wait()
            end
            displayedProgressAlpha = 1
            if BarFill and BarFill.Parent then BarFill.Size = UDim2.new(1, 0, 1, 0) end
            if PercentText and PercentText.Parent then PercentText.Text = "100%" end

            stopLoadingRenderLoop()
            if not loaderMotion then return end
            local fadeDur = useCache and 0.16 or 0.24
            if BgImage and BgImage.Parent then
                TweenService:Create(BgImage, TweenInfo.new(fadeDur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { ImageTransparency = 1 }):Play()
            end
            if RightContainer and RightContainer.Parent then
                TweenService:Create(RightContainer, TweenInfo.new(fadeDur, Enum.EasingStyle.Quad), {
                    BackgroundTransparency = 1, Position = UDim2.new(1, -20, 1, -12)
                }):Play()
                for _, desc in ipairs(RightContainer:GetDescendants()) do
                    if desc:IsA("TextLabel") then
                        TweenService:Create(desc, TweenInfo.new(fadeDur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { TextTransparency = 1, TextStrokeTransparency = 1, BackgroundTransparency = 1 }):Play()
                    elseif desc:IsA("UIStroke") then
                        TweenService:Create(desc, TweenInfo.new(fadeDur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Transparency = 1 }):Play()
                    elseif desc:IsA("Frame") then
                        TweenService:Create(desc, TweenInfo.new(fadeDur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 }):Play()
                    end
                end
            end
            if MainFrame and MainFrame.Parent then
                for _, desc in ipairs(MainFrame:GetChildren()) do
                    if desc.Name == "Vignette" then
                        TweenService:Create(desc, TweenInfo.new(fadeDur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 }):Play()
                    end
                end
                if MainFrame.BackgroundTransparency < 1 then
                    TweenService:Create(MainFrame, TweenInfo.new(fadeDur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 }):Play()
                end
            end
            task.wait(fadeDur + 0.03)
        end)
        if LoadingScreenGui then LoadingScreenGui:Destroy(); LoadingScreenGui = nil end
        finishLoadingAndStartUI()
    end)
else
    finishLoadingAndStartUI()
end

_G.WASOR_Loading = false
_G.WASOR_Loaded = true
_G.WASOR_IsReloading = nil
_G.WASOR_LoadingTime = nil

if not initSuccess then
    _G.WASOR_Loaded = nil
    writeCrashLog("Loader Initialization", initErr, debug.traceback())
else
    print("[WASOR] Loader: FileBuild (GitHub)")
end

if not useCache and hasFileSystem and latestSHA and not downloadFailed then
    pcall(writefile, "WASOR_Cache/commit_sha.txt", latestSHA)
end
