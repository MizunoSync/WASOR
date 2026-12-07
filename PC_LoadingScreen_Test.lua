--[[
    WASOR - Standalone Loading Screen Visual & Animation Tester
    ============================================================
    IMPORTANT:
    Completely separate from init.lua / github_loader.lua!
    Reproduces the exact reworked WASOR Loading Screen from github_loader.lua:
      - Immediate non-blocking ScreenGui mount + smooth entrance tweens
      - Async random wallpaper download/cache + 0.45s fade-in + 135-deg Vignette
      - Smooth RunService.RenderStepped progress bar interpolation + pulsing BarTip
      - Test all modes: Normal (Wallpaper), No Image, Transparent, Update Notice, Fast Cache
      - Clean smooth crossfade exit + interactive draggable WASOR tester bar
]]

local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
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

local PARENT = getSafeContainer()
for _, ch in ipairs(PARENT:GetChildren()) do
    if ch.Name == "WASOR_LoadingScreen_TestGui" or ch.Name == "WASOR_LoadingScreen_Preview" then
        pcall(function() ch:Destroy() end)
    end
end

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

local SAMPLE_STEPS = {
    { a = 0.06, txt = "Initializing WASOR..." },
    { a = 0.16, txt = "Loading Core/Services..." },
    { a = 0.28, txt = "Loading Core/Localization..." },
    { a = 0.42, txt = "Loading Core/UI..." },
    { a = 0.58, txt = "Loading Combat & Movement..." },
    { a = 0.74, txt = "Loading Render/OptifineZoom..." },
    { a = 0.89, txt = "Loading World/PlaceCheckpoints..." },
    { a = 1.00, txt = "WASOR Ready! Entering hub..." },
}

local function loadWallpaper(url)
    local hasFs = (writefile and readfile and isfile)
    local customAssetFn = getcustomasset or getsynasset or (syn and syn.cache_replace)
    if not customAssetFn then return nil end

    local folder = "WASOR_Assets"
    if makefolder and isfolder and not isfolder(folder) then
        pcall(makefolder, folder)
    end

    local imageHash = url:match("([^/]+)%.jpg$") or tostring(math.random(1000, 9999))
    local localPath = string.format("%s/wp_%s.jpg", folder, imageHash)

    if hasFs and isfile(localPath) then
        local ok, asset = pcall(customAssetFn, localPath)
        if ok and asset then return asset end
    end

    local data = nil
    local req = (syn and syn.request) or (http and http.request) or http_request or request
    if req then
        local ok, res = pcall(req, {
            Url = url,
            Method = "GET",
            Headers = { ["User-Agent"] = "Mozilla/5.0" }
        })
        if ok and res and type(res) == "table" then
            local body = res.Body or res.body or res.Data or res.data
            if type(body) == "string" and #body > 0 then data = body end
        end
    end

    if not data then
        local ok, res = pcall(function() return game:HttpGet(url) end)
        if ok and type(res) == "string" and #res > 0 then data = res end
    end

    if data and hasFs then
        pcall(writefile, localPath, data)
        local ok, asset = pcall(customAssetFn, localPath)
        if ok and asset then return asset end
    end

    return nil
end

local previewGui = nil
local renderConn = nil
local activeRunToken = 0
local showUpdateNotice = false
local conns = {}

local function stopPreview()
    activeRunToken = activeRunToken + 1
    if renderConn then
        pcall(function() renderConn:Disconnect() end)
        renderConn = nil
    end
    if previewGui and previewGui.Parent then
        pcall(function() previewGui:Destroy() end)
    end
    previewGui = nil
end

local function launchLoadingPreview(modeName, fastCache)
    stopPreview()
    activeRunToken = activeRunToken + 1
    local myToken = activeRunToken

    local loadingClosed = false
    local targetProgressAlpha = 0
    local displayedProgressAlpha = 0

    local chosenUrl = nil
    if modeName == "Normal" and #Wallpapers > 0 then
        local entropy = os.time() + math.floor(os.clock() * 1000000) + math.floor(tick() * 1000)
        local rng = Random.new(entropy)
        chosenUrl = Wallpapers[rng:NextInteger(1, #Wallpapers)]
    end

    previewGui = Instance.new("ScreenGui")
    previewGui.Name = "WASOR_LoadingScreen_Preview"
    previewGui.ResetOnSpawn = false
    previewGui.IgnoreGuiInset = true
    previewGui.DisplayOrder = 2147483640
    previewGui.ZIndexBehavior = Enum.ZIndexBehavior.Global
    pcall(function() previewGui.ScreenInsets = Enum.ScreenInsets.None end)
    pcall(function() previewGui.ClipToDeviceSafeArea = false end)

    local MainFrame = Instance.new("Frame")
    MainFrame.Name = "MainFrame"
    MainFrame.Size = UDim2.new(1, 0, 1, 0)
    MainFrame.Position = UDim2.new(0, 0, 0, 0)
    MainFrame.BorderSizePixel = 0
    MainFrame.ZIndex = 2147483640

    if modeName == "Transparent" then
        MainFrame.BackgroundTransparency = 1
        MainFrame.Active = false
    elseif modeName == "No Image" then
        MainFrame.BackgroundColor3 = Color3.fromRGB(12, 10, 16)
        MainFrame.BackgroundTransparency = 1
        MainFrame.Active = true
    else
        MainFrame.BackgroundColor3 = Color3.fromRGB(8, 8, 12)
        MainFrame.BackgroundTransparency = 1
        MainFrame.Active = true
    end
    MainFrame.Parent = previewGui

    local BgImage = nil
    if modeName == "Normal" then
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

    local RightContainer = Instance.new("Frame")
    RightContainer.Name = "RightContainer"
    RightContainer.AnchorPoint = Vector2.new(1, 1)
    RightContainer.Position = UDim2.new(1, -30, 1, -28)
    RightContainer.Size = UDim2.new(0, 360, 0, 122)
    RightContainer.BackgroundTransparency = 1
    RightContainer.ZIndex = 2147483644
    RightContainer.Parent = MainFrame

    local ContainerScale = Instance.new("UIScale")
    ContainerScale.Scale = 0.94
    ContainerScale.Parent = RightContainer

    local SizeConstraint = Instance.new("UISizeConstraint")
    SizeConstraint.MaxSize = Vector2.new(420, 135)
    SizeConstraint.MinSize = Vector2.new(260, 105)
    SizeConstraint.Parent = RightContainer

    local TitleLabel = Instance.new("TextLabel")
    TitleLabel.Name = "TitleLabel"
    TitleLabel.Size = UDim2.new(1, 0, 0, 30)
    TitleLabel.BackgroundTransparency = 1
    TitleLabel.Font = Enum.Font.GothamBold
    TitleLabel.Text = "W - A - S - O - R"
    TitleLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
    TitleLabel.TextTransparency = 1
    TitleLabel.TextSize = 24
    TitleLabel.TextXAlignment = Enum.TextXAlignment.Right
    TitleLabel.ZIndex = 2147483645
    TitleLabel.Parent = RightContainer

    local TitleStroke = Instance.new("UIStroke")
    TitleStroke.Color = Color3.fromRGB(0, 0, 0)
    TitleStroke.Thickness = 1.8
    TitleStroke.Transparency = 1
    TitleStroke.Parent = TitleLabel

    local SubtitleLabel = Instance.new("TextLabel")
    SubtitleLabel.Name = "SubtitleLabel"
    SubtitleLabel.Size = UDim2.new(1, 0, 0, 18)
    SubtitleLabel.Position = UDim2.new(0, 0, 0, 32)
    SubtitleLabel.BackgroundTransparency = 1
    SubtitleLabel.Font = Enum.Font.GothamMedium
    SubtitleLabel.Text = "We Are Skidding On Roblox"
    SubtitleLabel.TextColor3 = Color3.fromRGB(235, 235, 245)
    SubtitleLabel.TextTransparency = 1
    SubtitleLabel.TextSize = 13
    SubtitleLabel.TextXAlignment = Enum.TextXAlignment.Right
    SubtitleLabel.ZIndex = 2147483645
    SubtitleLabel.Parent = RightContainer

    local SubtitleStroke = Instance.new("UIStroke")
    SubtitleStroke.Color = Color3.fromRGB(0, 0, 0)
    SubtitleStroke.Thickness = 1.4
    SubtitleStroke.Transparency = 1
    SubtitleStroke.Parent = SubtitleLabel

    local StatusRow = Instance.new("Frame")
    StatusRow.Name = "StatusRow"
    StatusRow.Size = UDim2.new(1, 0, 0, 16)
    StatusRow.Position = UDim2.new(0, 0, 0, 60)
    StatusRow.BackgroundTransparency = 1
    StatusRow.ZIndex = 2147483645
    StatusRow.Parent = RightContainer

    local StatusText = Instance.new("TextLabel")
    StatusText.Name = "StatusText"
    StatusText.Size = UDim2.new(0.8, 0, 1, 0)
    StatusText.BackgroundTransparency = 1
    StatusText.Font = Enum.Font.Gotham
    StatusText.Text = "Initializing WASOR..."
    StatusText.TextColor3 = Color3.fromRGB(210, 210, 225)
    StatusText.TextTransparency = 1
    StatusText.TextSize = 11
    StatusText.TextTruncate = Enum.TextTruncate.AtEnd
    StatusText.TextXAlignment = Enum.TextXAlignment.Left
    StatusText.ZIndex = 2147483646
    StatusText.Parent = StatusRow

    local StatusStroke = Instance.new("UIStroke")
    StatusStroke.Color = Color3.fromRGB(0, 0, 0)
    StatusStroke.Thickness = 1.2
    StatusStroke.Transparency = 1
    StatusStroke.Parent = StatusText

    local PercentText = Instance.new("TextLabel")
    PercentText.Name = "PercentText"
    PercentText.Size = UDim2.new(0.2, 0, 1, 0)
    PercentText.Position = UDim2.new(0.8, 0, 0, 0)
    PercentText.BackgroundTransparency = 1
    PercentText.Font = Enum.Font.GothamBold
    PercentText.Text = "0%"
    PercentText.TextColor3 = Color3.fromRGB(255, 255, 255)
    PercentText.TextTransparency = 1
    PercentText.TextSize = 12
    PercentText.TextXAlignment = Enum.TextXAlignment.Right
    PercentText.ZIndex = 2147483646
    PercentText.Parent = StatusRow

    local PercentStroke = Instance.new("UIStroke")
    PercentStroke.Color = Color3.fromRGB(0, 0, 0)
    PercentStroke.Thickness = 1.2
    PercentStroke.Transparency = 1
    PercentStroke.Parent = PercentText

    local BarTrack = Instance.new("Frame")
    BarTrack.Name = "BarTrack"
    BarTrack.Size = UDim2.new(1, 0, 0, 4)
    BarTrack.Position = UDim2.new(0, 0, 0, 84)
    BarTrack.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    BarTrack.BackgroundTransparency = 1
    BarTrack.BorderSizePixel = 0
    BarTrack.ZIndex = 2147483645
    BarTrack.Parent = RightContainer
    Instance.new("UICorner", BarTrack).CornerRadius = UDim.new(1, 0)

    local BarFill = Instance.new("Frame")
    BarFill.Name = "BarFill"
    BarFill.Size = UDim2.new(0, 0, 1, 0)
    BarFill.BackgroundColor3 = Color3.fromRGB(165, 115, 255)
    BarFill.BorderSizePixel = 0
    BarFill.ZIndex = 2147483646
    BarFill.Parent = BarTrack
    Instance.new("UICorner", BarFill).CornerRadius = UDim.new(1, 0)

    local FillGrad = Instance.new("UIGradient")
    FillGrad.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(141, 47, 196)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(70, 210, 255))
    })
    FillGrad.Parent = BarFill

    local BarTip = Instance.new("Frame")
    BarTip.Name = "BarTip"
    BarTip.AnchorPoint = Vector2.new(1, 0.5)
    BarTip.Size = UDim2.new(0, 10, 2.4, 0)
    BarTip.Position = UDim2.new(1, 0, 0.5, 0)
    BarTip.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    BarTip.BackgroundTransparency = 0.2
    BarTip.BorderSizePixel = 0
    BarTip.ZIndex = 2147483647
    BarTip.Parent = BarFill
    Instance.new("UICorner", BarTip).CornerRadius = UDim.new(1, 0)

    local UpdateLabel = Instance.new("TextLabel")
    UpdateLabel.Name = "UpdateLabel"
    UpdateLabel.Size = UDim2.new(1, 0, 0, 16)
    UpdateLabel.Position = UDim2.new(0, 0, 0, 94)
    UpdateLabel.BackgroundTransparency = 1
    UpdateLabel.Font = Enum.Font.GothamMedium
    UpdateLabel.Text = showUpdateNotice and "Syncing GitHub Update (3/88 files changed)..." or ""
    UpdateLabel.TextColor3 = Color3.fromRGB(140, 205, 255)
    UpdateLabel.TextTransparency = 1
    UpdateLabel.TextSize = 11
    UpdateLabel.TextXAlignment = Enum.TextXAlignment.Right
    UpdateLabel.ZIndex = 2147483646
    UpdateLabel.Parent = RightContainer

    local UpdateStroke = Instance.new("UIStroke")
    UpdateStroke.Color = Color3.fromRGB(0, 0, 0)
    UpdateStroke.Thickness = 1.2
    UpdateStroke.Transparency = 1
    UpdateStroke.Parent = UpdateLabel

    previewGui.Parent = PARENT

    -- Smooth Entrance Tweens
    if modeName ~= "Transparent" then
        TweenService:Create(MainFrame, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
            BackgroundTransparency = 0
        }):Play()
    end
    TweenService:Create(RightContainer, TweenInfo.new(0.28, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
        Position = UDim2.new(1, -44, 1, -40)
    }):Play()
    TweenService:Create(ContainerScale, TweenInfo.new(0.28, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
        Scale = 1.0
    }):Play()
    TweenService:Create(BarTrack, TweenInfo.new(0.25, Enum.EasingStyle.Quad), { BackgroundTransparency = 0.78 }):Play()
    for _, lbl in ipairs({TitleLabel, SubtitleLabel, StatusText, PercentText, UpdateLabel}) do
        TweenService:Create(lbl, TweenInfo.new(0.24, Enum.EasingStyle.Quad), { TextTransparency = 0 }):Play()
    end
    TweenService:Create(TitleStroke, TweenInfo.new(0.24, Enum.EasingStyle.Quad), { Transparency = 0.3 }):Play()
    TweenService:Create(SubtitleStroke, TweenInfo.new(0.24, Enum.EasingStyle.Quad), { Transparency = 0.4 }):Play()
    for _, st in ipairs({StatusStroke, PercentStroke, UpdateStroke}) do
        TweenService:Create(st, TweenInfo.new(0.24, Enum.EasingStyle.Quad), { Transparency = 0.5 }):Play()
    end

    if BgImage and chosenUrl then
        task.spawn(function()
            local wpAsset = loadWallpaper(chosenUrl)
            if wpAsset and not loadingClosed and myToken == activeRunToken and BgImage and BgImage.Parent then
                BgImage.Image = wpAsset
                TweenService:Create(BgImage, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
                    ImageTransparency = 0
                }):Play()
            end
        end)
    end

    renderConn = RunService.RenderStepped:Connect(function(dt)
        if loadingClosed or myToken ~= activeRunToken or not previewGui or not previewGui.Parent then
            if renderConn then pcall(function() renderConn:Disconnect() end); renderConn = nil end
            return
        end
        local step = math.min(1, math.max(dt or 0.016, 0.008) * 14)
        displayedProgressAlpha = displayedProgressAlpha + (targetProgressAlpha - displayedProgressAlpha) * step
        if targetProgressAlpha >= 0.999 and displayedProgressAlpha > 0.992 then
            displayedProgressAlpha = 1
        end
        BarFill.Size = UDim2.new(math.clamp(displayedProgressAlpha, 0, 1), 0, 1, 0)
        BarTip.BackgroundTransparency = 0.15 + 0.25 * math.abs(math.sin(os.clock() * 5))
        PercentText.Text = string.format("%d%%", math.floor(displayedProgressAlpha * 100 + 0.5))
    end)

    -- Simulate module loading progression + crossfade exit
    task.spawn(function()
        for idx, s in ipairs(SAMPLE_STEPS) do
            if myToken ~= activeRunToken or not previewGui or not previewGui.Parent then return end
            targetProgressAlpha = s.a
            StatusText.Text = s.txt
            if showUpdateNotice and idx < #SAMPLE_STEPS then
                UpdateLabel.Text = string.format("Syncing Update... (%d/%d)", idx, #SAMPLE_STEPS)
            elseif idx == #SAMPLE_STEPS and showUpdateNotice then
                UpdateLabel.Text = "Update Complete!"
            end
            task.wait(fastCache and 0.14 or 0.42)
        end

        if myToken ~= activeRunToken then return end
        local waitStart = os.clock()
        while displayedProgressAlpha < 0.99 and (os.clock() - waitStart) < 0.30 do
            task.wait()
        end
        loadingClosed = true
        if renderConn then pcall(function() renderConn:Disconnect() end); renderConn = nil end
        BarFill.Size = UDim2.new(1, 0, 1, 0)
        PercentText.Text = "100%"

        task.wait(0.18)
        if myToken ~= activeRunToken or not previewGui or not previewGui.Parent then return end

        local fadeDur = fastCache and 0.16 or 0.24
        if BgImage and BgImage.Parent then
            TweenService:Create(BgImage, TweenInfo.new(fadeDur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { ImageTransparency = 1 }):Play()
        end
        for _, desc in ipairs(RightContainer:GetDescendants()) do
            if desc:IsA("TextLabel") then
                TweenService:Create(desc, TweenInfo.new(fadeDur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { TextTransparency = 1 }):Play()
            elseif desc:IsA("UIStroke") then
                TweenService:Create(desc, TweenInfo.new(fadeDur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Transparency = 1 }):Play()
            elseif desc:IsA("Frame") then
                TweenService:Create(desc, TweenInfo.new(fadeDur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 }):Play()
            end
        end
        for _, desc in ipairs(MainFrame:GetChildren()) do
            if desc.Name == "Vignette" then
                TweenService:Create(desc, TweenInfo.new(fadeDur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 }):Play()
            end
        end
        if MainFrame.BackgroundTransparency < 1 then
            TweenService:Create(MainFrame, TweenInfo.new(fadeDur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 }):Play()
        end
        task.wait(fadeDur + 0.04)
        if myToken == activeRunToken and previewGui and previewGui.Parent then
            previewGui:Destroy()
            previewGui = nil
        end
    end)
end

-- ============================================================================
-- SLEEK WASOR GALAXY TESTER MINI-BAR (DisplayOrder above preview)
-- ============================================================================
local controlGui = Instance.new("ScreenGui")
controlGui.Name = "WASOR_LoadingScreen_TestGui"
controlGui.ResetOnSpawn = false
controlGui.IgnoreGuiInset = true
controlGui.DisplayOrder = 2147483647
controlGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
pcall(function() controlGui.ScreenInsets = Enum.ScreenInsets.None end)
controlGui.Parent = PARENT

local panel = Instance.new("Frame")
panel.AnchorPoint = Vector2.new(0, 0)
panel.Position = UDim2.new(0, 24, 0, 82)
panel.Size = UDim2.fromOffset(312, 168)
panel.BackgroundColor3 = Color3.fromRGB(6, 6, 9)
panel.BorderSizePixel = 0
panel.Active = true
panel.Parent = controlGui
Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 6)
local pStroke = Instance.new("UIStroke", panel); pStroke.Color = Color3.fromRGB(38, 38, 46); pStroke.Thickness = 1

local header = Instance.new("Frame"); header.Size = UDim2.new(1, 0, 0, 28); header.BackgroundColor3 = Color3.fromRGB(10, 11, 16)
header.BorderSizePixel = 0; header.Parent = panel; Instance.new("UICorner", header).CornerRadius = UDim.new(0, 6)
local fL = Instance.new("Frame"); fL.Size = UDim2.fromOffset(6, 6); fL.Position = UDim2.new(0, 0, 1, -6); fL.BackgroundColor3 = Color3.fromRGB(10, 11, 16); fL.BorderSizePixel = 0; fL.Parent = header
local fR = Instance.new("Frame"); fR.Size = UDim2.fromOffset(6, 6); fR.Position = UDim2.new(1, -6, 1, -6); fR.BackgroundColor3 = Color3.fromRGB(10, 11, 16); fR.BorderSizePixel = 0; fR.Parent = header
local sep = Instance.new("Frame"); sep.Size = UDim2.new(1, 0, 0, 1); sep.Position = UDim2.new(0, 0, 1, 0); sep.BackgroundColor3 = Color3.fromRGB(38, 38, 46); sep.BorderSizePixel = 0; sep.Parent = header

local hTitle = Instance.new("TextLabel"); hTitle.Size = UDim2.new(1, -40, 1, 0); hTitle.Position = UDim2.new(0, 10, 0, 0); hTitle.BackgroundTransparency = 1
hTitle.Font = Enum.Font.GothamBold; hTitle.TextSize = 11; hTitle.TextColor3 = Color3.fromRGB(242, 244, 250)
hTitle.TextXAlignment = Enum.TextXAlignment.Left; hTitle.Text = "WASOR Loading Tester  [F6]"; hTitle.Parent = header

local closeBtn = Instance.new("TextButton"); closeBtn.Size = UDim2.fromOffset(26, 26); closeBtn.Position = UDim2.new(1, -28, 0, 1)
closeBtn.BackgroundTransparency = 1; closeBtn.Font = Enum.Font.GothamBold; closeBtn.TextSize = 11; closeBtn.TextColor3 = Color3.fromRGB(185, 190, 210)
closeBtn.Text = "X"; closeBtn.Parent = header
closeBtn.MouseButton1Click:Connect(function()
    stopPreview()
    for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
    conns = {}
    if controlGui and controlGui.Parent then controlGui:Destroy() end
end)

-- Draggable tester bar (clamps back inside screen on drag/drop/resize)
local function clampPanelToViewport(animate, slackPx)
    if not panel or not panel.Parent then return end
    local cam = game:GetService("Workspace").CurrentCamera
    local vp = (cam and cam.ViewportSize) or Vector2.new(1280, 720)
    local fw = math.max(40, (panel.AbsoluteSize.X > 4 and panel.AbsoluteSize.X) or panel.Size.X.Offset)
    local fh = math.max(24, (panel.AbsoluteSize.Y > 4 and panel.AbsoluteSize.Y) or panel.Size.Y.Offset)
    local pos = panel.Position
    local ap = panel.AnchorPoint
    local curL = pos.X.Scale * vp.X + pos.X.Offset - ap.X * fw
    local curT = pos.Y.Scale * vp.Y + pos.Y.Offset - ap.Y * fh
    local slack = slackPx or 0
    local minL = 6 - slack
    local maxL = math.max(6, vp.X - fw - 6) + slack
    local minT = 6 - slack
    local maxT = math.max(6, vp.Y - fh - 6) + slack
    local cL = math.clamp(curL, minL, math.max(minL, maxL))
    local cT = math.clamp(curT, minT, math.max(minT, maxT))
    local target = UDim2.new(pos.X.Scale, math.round(cL + ap.X * fw - pos.X.Scale * vp.X), pos.Y.Scale, math.round(cT + ap.Y * fh - pos.Y.Scale * vp.Y))
    if animate then
        pcall(function() TweenService:Create(panel, TweenInfo.new(0.18, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Position = target }):Play() end)
    else
        panel.Position = target
    end
end
clampPanelToViewport(false, 0)

local dragStart, startPos, dragging = nil, nil, false
header.InputBegan:Connect(function(inp)
    if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
        dragging = true; dragStart = inp.Position; startPos = panel.Position
    end
end)
table.insert(conns, UserInputService.InputChanged:Connect(function(inp)
    if dragging and (inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch) then
        local d = inp.Position - dragStart
        panel.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
        clampPanelToViewport(false, 12)
    end
end))
table.insert(conns, UserInputService.InputEnded:Connect(function(inp)
    if dragging and (inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch) then
        dragging = false
        clampPanelToViewport(true, 0)
    end
end))
table.insert(conns, UserInputService.InputBegan:Connect(function(inp, gpe)
    if not gpe and inp.KeyCode == Enum.KeyCode.F6 then
        panel.Visible = not panel.Visible
        if panel.Visible then clampPanelToViewport(false, 0) end
    end
end))
local testCam = game:GetService("Workspace").CurrentCamera
if testCam then
    table.insert(conns, testCam:GetPropertyChangedSignal("ViewportSize"):Connect(function()
        clampPanelToViewport(false, 0)
    end))
end

local grid = Instance.new("Frame"); grid.Size = UDim2.new(1, -16, 1, -38); grid.Position = UDim2.new(0, 8, 0, 34)
grid.BackgroundTransparency = 1; grid.Parent = panel
local lay = Instance.new("UIGridLayout", grid); lay.CellSize = UDim2.new(0.5, -3, 0, 36); lay.CellPadding = UDim2.new(0, 6, 0, 6)

local function addAction(lblText, accentCol, fn)
    local b = Instance.new("TextButton"); b.BackgroundColor3 = Color3.fromRGB(11, 11, 16); b.BorderSizePixel = 0
    b.Font = Enum.Font.GothamBold; b.TextSize = 10; b.TextColor3 = Color3.fromRGB(235, 238, 248); b.Text = lblText; b.Parent = grid
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 5)
    local st = Instance.new("UIStroke", b); st.Color = accentCol or Color3.fromRGB(38, 38, 46); st.Thickness = 1
    b.MouseButton1Click:Connect(function() fn(b, st) end)
    return b, st
end

addAction("Play Normal (Wallpaper)", Color3.fromRGB(130, 80, 255), function() launchLoadingPreview("Normal", false) end)
addAction("Play No Image", Color3.fromRGB(70, 210, 255), function() launchLoadingPreview("No Image", false) end)
addAction("Play Transparent", Color3.fromRGB(80, 175, 230), function() launchLoadingPreview("Transparent", false) end)
addAction("Fast Cache Load", Color3.fromRGB(72, 230, 138), function() launchLoadingPreview("Normal", true) end)
addAction("Update Notice: OFF", Color3.fromRGB(60, 64, 84), function(btn, st)
    showUpdateNotice = not showUpdateNotice
    btn.Text = showUpdateNotice and "Update Notice: ON" or "Update Notice: OFF"
    st.Color = showUpdateNotice and Color3.fromRGB(140, 205, 255) or Color3.fromRGB(60, 64, 84)
end)
addAction("Stop Current Preview", Color3.fromRGB(165, 55, 62), function() stopPreview() end)

-- Auto-play Normal once on start so user sees the loading screen immediately
task.defer(function()
    launchLoadingPreview("Normal", false)
end)
