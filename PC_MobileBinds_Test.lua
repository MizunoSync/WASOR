--[[
    WASOR - Standalone PC Experience for Mobile Floating Binds
    ==========================================================
    IMPORTANT:
    Completely separate from init.lua / github_loader.lua!
    Provides the full native WASOR Mobile Menu UI experience on PC:
      - Compact centered floating Pill Dock Bar with Lucide icons
      - Pop-up Sheet matching WASOR Galaxy / Carbon / See-Through aesthetic
      - Tabs: Home / Modules / Style / Themes
      - Button Shapes (Pill, Square Card, Circle, Sharp Edge), Scale, Opacity, Drag Lock
      - Real working actions standalone (Fly, Noclip, WalkSpeed, InfJump, JumpPower, Dash, Optifine Zoom, FullBright, ESP)
        OR auto-connects directly to _G.VoidHub when WASOR is running!
      - Press [F4] anytime to open/collapse the menu sheet cleanly.
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")
local StarterGui = game:GetService("StarterGui")
local LP = Players.LocalPlayer or Players.PlayerAdded:Wait()
local dockUserDragged, dockDragSuppressClick = false, false
local lastMeasuredDockOffY = nil

local function getGuiParent()
    if gethui then local ok, hui = pcall(gethui); if ok and hui then return hui end end
    if get_hidden_gui then local ok, hg = pcall(get_hidden_gui); if ok and hg then return hg end end
    local ok, cg = pcall(function() return game:GetService("CoreGui") end)
    if ok and cg then return cg end
    return LP:WaitForChild("PlayerGui")
end

local PARENT = getGuiParent()
local prev = PARENT:FindFirstChild("WASOR_MobileBinds_PCTest")
if prev then prev:Destroy() end

local PALETTE = {
    BgWindow = Color3.fromRGB(6, 6, 9),
    BgSidebar = Color3.fromRGB(5, 5, 8),
    BgPanel = Color3.fromRGB(8, 8, 12),
    BgSurface = Color3.fromRGB(11, 11, 16),
    BgElevated = Color3.fromRGB(16, 17, 23),
    Border = Color3.fromRGB(38, 38, 46),
    BorderSoft = Color3.fromRGB(26, 28, 38),
    TextPrimary = Color3.fromRGB(242, 244, 250),
    TextSecondary = Color3.fromRGB(165, 170, 185),
    TextMuted = Color3.fromRGB(108, 112, 128),
}

local LUCIDE = {
    home     = "rbxassetid://7733960981",
    Modules  = "rbxassetid://7733970390",
    sliders  = "rbxassetid://7734058803",
    palette  = "rbxassetid://7734021595",
    eyeOff   = "rbxassetid://7733774495",
    lock     = "rbxassetid://7733992528",
    unlock   = "rbxassetid://7743875263",
    search   = "rbxassetid://7734052925",
    check    = "rbxassetid://7733715400",
    pin      = "rbxassetid://8997386648",
    trash2   = "rbxassetid://7743873772",
    Combat   = "rbxassetid://7733765307",
    Player   = "rbxassetid://7743875962",
    Movement = "rbxassetid://7743878264",
    Render   = "rbxassetid://7733774602",
    World    = "rbxassetid://7733954760",
    Misc     = "rbxassetid://7743868936"
}

local THEME_NAMES = {
    "Galaxy", "Purple", "Red", "Green", "Blue", "Yellow", "Cyan",
    "Pink", "Orange", "Sunset", "Emerald", "Midnight", "Gold Rush", "Rainbow"
}

local THEME_COLORS = {
    ["Purple"] = Color3.fromRGB(141, 47, 196), ["Red"] = Color3.fromRGB(218, 38, 38),
    ["Green"] = Color3.fromRGB(46, 204, 113), ["Blue"] = Color3.fromRGB(41, 128, 185),
    ["Yellow"] = Color3.fromRGB(241, 196, 15), ["Cyan"] = Color3.fromRGB(26, 188, 156),
    ["Pink"] = Color3.fromRGB(232, 44, 154), ["Orange"] = Color3.fromRGB(230, 126, 34),
    ["Sunset"] = Color3.fromRGB(255, 90, 0), ["Emerald"] = Color3.fromRGB(10, 180, 100),
    ["Midnight"] = Color3.fromRGB(60, 40, 180), ["Gold Rush"] = Color3.fromRGB(255, 215, 0),
    ["Galaxy"] = Color3.fromRGB(128, 90, 245), ["Rainbow"] = Color3.fromRGB(141, 47, 196)
}

local THEME_GRADIENTS = {
    ["Purple"] = {Color3.fromRGB(141, 47, 196), Color3.fromRGB(75, 0, 130)},
    ["Red"] = {Color3.fromRGB(218, 38, 38), Color3.fromRGB(255, 99, 71)},
    ["Green"] = {Color3.fromRGB(46, 204, 113), Color3.fromRGB(26, 188, 156)},
    ["Blue"] = {Color3.fromRGB(41, 128, 185), Color3.fromRGB(0, 191, 255)},
    ["Yellow"] = {Color3.fromRGB(241, 196, 15), Color3.fromRGB(243, 156, 18)},
    ["Cyan"] = {Color3.fromRGB(26, 188, 156), Color3.fromRGB(52, 152, 219)},
    ["Pink"] = {Color3.fromRGB(232, 44, 154), Color3.fromRGB(155, 89, 182)},
    ["Orange"] = {Color3.fromRGB(230, 126, 34), Color3.fromRGB(211, 84, 0)},
    ["Sunset"] = {Color3.fromRGB(255, 90, 0), Color3.fromRGB(130, 0, 180)},
    ["Emerald"] = {Color3.fromRGB(10, 180, 100), Color3.fromRGB(140, 240, 80)},
    ["Midnight"] = {Color3.fromRGB(60, 40, 180), Color3.fromRGB(180, 60, 255)},
    ["Gold Rush"] = {Color3.fromRGB(255, 215, 0), Color3.fromRGB(184, 115, 51)},
    ["Galaxy"] = {Color3.fromRGB(130, 80, 255), Color3.fromRGB(0, 210, 255)},
    ["Rainbow"] = {Color3.fromRGB(141, 47, 196), Color3.fromRGB(0, 255, 255)}
}

local BUTTON_SHAPES = { "Pill", "Square Card", "Circle", "Sharp Edge" }
local CATEGORIES = { "All", "Actions", "Movement", "Combat", "Render", "Player", "World", "Misc" }
local STANDALONE_ACTIONS = {
    { name = "Action: Dash Forward", label = "Dash!", cat = "Actions", hold = false },
    { name = "Action: Blink Forward", label = "Blink", cat = "Actions", hold = false },
    { name = "Action: Fly / Swim Up", label = "Up", cat = "Actions", hold = true },
    { name = "Action: Fly / Swim Down", label = "Down", cat = "Actions", hold = true },
    { name = "Action: Sprint Boost", label = "Sprint", cat = "Actions", hold = true },
    { name = "Action: Optifine Zoom", label = "Zoom", cat = "Actions", hold = true },
    { name = "Action: Toggle WASOR UI", label = "WASOR", cat = "Actions", hold = false },
}
local STANDALONE_CATALOG = {
    { name = "Fly Mode", cat = "Movement" },
    { name = "Noclip", cat = "Movement" },
    { name = "WalkSpeed", cat = "Movement" },
    { name = "Infinite Jump", cat = "Movement" },
    { name = "Jump Power", cat = "Movement" },
    { name = "Dash", cat = "Movement" },
    { name = "Fling Player", cat = "Combat" },
    { name = "Optifine Zoom", cat = "Render" },
    { name = "FullBright Mode", cat = "Render" },
    { name = "ESP Box Outlines", cat = "Render" },
    { name = "Nametag Customizer", cat = "Player" },
    { name = "Place Checkpoints", cat = "World" },
    { name = "Reset Character", cat = "Player" }
}

local DEFAULT_PACK = {
    { target = "Fly Mode", label = "Fly", x = 0.88, y = 0.38, hold = false },
    { target = "Action: Fly / Swim Up", label = "Up", x = 0.77, y = 0.38, hold = true },
    { target = "Action: Fly / Swim Down", label = "Down", x = 0.77, y = 0.48, hold = true },
    { target = "Action: Dash Forward", label = "Dash!", x = 0.88, y = 0.48, hold = false },
    { target = "Optifine Zoom", label = "Zoom", x = 0.77, y = 0.58, hold = true },
    { target = "Infinite Jump", label = "InfJump", x = 0.88, y = 0.58, hold = false }
}

local function hasLiveWasor()
    local vh = _G.VoidHub
    return vh ~= nil and vh.UI ~= nil and vh.UI.moduleButtons ~= nil and vh.State ~= nil
end

local localState = {
    theme = (hasLiveWasor() and _G.VoidHub.State.S.ThemeColor) or "Galaxy",
    transparencyMode = (hasLiveWasor() and _G.VoidHub.State.S.UITransparencyMode) or "Classic",
    shape = (hasLiveWasor() and _G.VoidHub.State.S.MobileBindShape) or "Pill",
    scale = (hasLiveWasor() and _G.VoidHub.State.S.MobileBindScale) or 1.0,
    opacity = (hasLiveWasor() and _G.VoidHub.State.S.MobileBindOpacity) or 0.88,
    optionOpacity = (hasLiveWasor() and _G.VoidHub.State.S.MobileOptionOpacity) or 0.48,
    dragLocked = (hasLiveWasor() and _G.VoidHub.State.S.MobileBindLock == true) or false,
    autoOpenFields = (hasLiveWasor() and _G.VoidHub.State.S.MobileAutoOpenFieldUI ~= false) or true,
    inputMode = (hasLiveWasor() and _G.VoidHub.State.S.MobileInputMode) or "modules",
    bindsEnabled = true,
    sheetOpen = true,
    activeTab = "Home",
    activeCat = "All",
    searchQuery = "",
    configuredFields = {},
    toggles = {},
    binds = {},
    flyUp = false,
    flyDown = false,
    sprintHold = false
}

-- Carbon Texture Loader (uses WASOR's cached carbon_bg.png or fetches async once)
local CARBON_URL = "https://i.imgur.com/y7SdbnI.png"
local carbonAssetCache = nil
local carbonImgRefs = {}

local function getCustomAssetFn()
    return getcustomasset or getsynasset or (syn and syn.cache_replace)
end

local function isGlass()
    if hasLiveWasor() and _G.VoidHub.State.S then
        return _G.VoidHub.State.S.UITransparencyMode == "See-Through"
    end
    return localState.transparencyMode == "See-Through"
end

local function getGalaxyColor()
    if hasLiveWasor() and _G.VoidHub.UI and _G.VoidHub.UI.getGalaxyBgColor then
        return _G.VoidHub.UI.getGalaxyBgColor()
    end
    return Color3.fromRGB(10, 11, 16)
end

local function attachCarbon(parent, z, classicTrans, glassTrans, topY)
    local img = Instance.new("ImageLabel")
    img.Name = "CarbonBg"
    img.Size = UDim2.new(1, 0, 1, -(topY or 0))
    img.Position = UDim2.new(0, 0, 0, topY or 0)
    img.BackgroundTransparency = 1
    img.ScaleType = Enum.ScaleType.Crop
    img.ImageTransparency = isGlass() and (glassTrans or 0.42) or (classicTrans or 0.16)
    img.Visible = false
    img.ZIndex = z or 2
    img.Parent = parent
    local pc = parent:FindFirstChildOfClass("UICorner")
    if pc then Instance.new("UICorner", img).CornerRadius = pc.CornerRadius end
    table.insert(carbonImgRefs, { img = img, classic = classicTrans or 0.16, glass = glassTrans or 0.42 })

    local fn = getCustomAssetFn()
    if not fn then return img end
    if carbonAssetCache then
        img.Image = carbonAssetCache
        img.Visible = true
        return img
    end
    for _, p in ipairs({ "WASOR/WASOR_Assets/carbon_bg.png", "WASOR-main/WASOR_Assets/carbon_bg.png", "WASOR_Assets/carbon_bg.png" }) do
        if isfile and isfile(p) then
            local ok, asset = pcall(fn, p)
            if ok and asset then
                carbonAssetCache = asset
                img.Image = asset
                img.Visible = true
                return img
            end
        end
    end
    task.spawn(function()
        local data = nil
        local req = (syn and syn.request) or (http and http.request) or http_request or request
        if req then
            local ok, res = pcall(req, { Url = CARBON_URL, Method = "GET", Headers = { ["User-Agent"] = "Mozilla/5.0" } })
            if ok and type(res) == "table" then data = res.Body or res.body end
        end
        if (not data or #data < 100) and game and game.HttpGet then
            local ok, res = pcall(function() return game:HttpGet(CARBON_URL) end)
            if ok and type(res) == "string" and #res > 100 then data = res end
        end
        if data and #data > 100 and writefile then
            pcall(function()
                if makefolder and isfolder and not isfolder("WASOR_Assets") then makefolder("WASOR_Assets") end
                writefile("WASOR_Assets/carbon_bg.png", data)
                local okA, resA = pcall(fn, "WASOR_Assets/carbon_bg.png")
                if okA and resA then
                    carbonAssetCache = resA
                    for _, ref in ipairs(carbonImgRefs) do
                        if ref.img and ref.img.Parent then ref.img.Image = resA; ref.img.Visible = true end
                    end
                end
            end)
        end
    end)
    return img
end

local conns = {}
local function track(c) table.insert(conns, c); return c end

local function getThemeColors()
    local themeName = hasLiveWasor() and (_G.VoidHub.State.S.ThemeColor or localState.theme) or localState.theme
    if themeName == "Rainbow" then
        local h = (tick() * 0.22) % 1
        return Color3.fromHSV(h, 0.82, 1), Color3.fromHSV((h + 0.28) % 1, 0.82, 1), themeName
    end
    if hasLiveWasor() and _G.VoidHub.State.currentThemeColor then
        return _G.VoidHub.State.currentThemeColor, _G.VoidHub.State.currentThemeGradientColor or _G.VoidHub.State.currentThemeColor, themeName
    end
    local pair = THEME_GRADIENTS[themeName] or THEME_GRADIENTS.Galaxy
    return pair[1] or THEME_COLORS.Galaxy, pair[2] or THEME_COLORS.Galaxy, themeName
end

-- ============================================================================
-- STANDALONE REAL MECHANICS (when _G.VoidHub is not loaded)
-- ============================================================================
local flyBV, flyBG = nil, nil
local savedLights = {}
local espHighlights = {}
local optZoomHeld = false
local optOrigSens = nil

local function stopStandaloneFly()
    if flyBV then pcall(function() flyBV:Destroy() end); flyBV = nil end
    if flyBG then pcall(function() flyBG:Destroy() end); flyBG = nil end
    local char = LP.Character; local hum = char and char:FindFirstChildOfClass("Humanoid")
    if hum then pcall(function() hum.PlatformStand = false end) end
end

local function setStandaloneFullBright(on)
    if on then
        savedLights.Brightness = Lighting.Brightness; savedLights.ClockTime = Lighting.ClockTime; savedLights.Ambient = Lighting.Ambient
        Lighting.Brightness = 2; Lighting.ClockTime = 14; Lighting.Ambient = Color3.fromRGB(190, 190, 190)
    elseif savedLights.Brightness ~= nil then
        Lighting.Brightness = savedLights.Brightness; Lighting.ClockTime = savedLights.ClockTime; Lighting.Ambient = savedLights.Ambient
        savedLights = {}
    end
end

local function setStandaloneESP(on)
    for _, h in ipairs(espHighlights) do pcall(function() h:Destroy() end) end
    espHighlights = {}
    if not on then return end
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LP and plr.Character then
            local hl = Instance.new("Highlight"); hl.Name = "WASOR_PCTestESP"
            hl.FillColor = getThemeColors(); hl.FillTransparency = 0.65; hl.OutlineColor = Color3.fromRGB(255, 255, 255)
            hl.Parent = plr.Character; table.insert(espHighlights, hl)
        end
    end
end

local function getCatIconForModule(name)
    if hasLiveWasor() and _G.VoidHub.UI.moduleCategories then
        local cat = _G.VoidHub.UI.moduleCategories[name]
        return LUCIDE[cat] or LUCIDE.Modules
    end
    for _, item in ipairs(STANDALONE_CATALOG) do
        if item.name == name then return LUCIDE[item.cat] or LUCIDE.Modules end
    end
    return LUCIDE.Modules
end

local function getModuleState(name, forHoldPill)
    if hasLiveWasor() then
        local st = _G.VoidHub.State
        local ui = _G.VoidHub.UI
        if ui.isModuleDisabled and ui.isModuleDisabled(name) then return false end
        if name == "Action: Fly / Swim Up" then return st.mobileFlyUp == true
        elseif name == "Action: Fly / Swim Down" then return st.mobileFlyDown == true
        elseif name == "Action: Sprint Boost" then return st.mobileSprintHold == true
        elseif name == "Action: Toggle WASOR UI" then return st.uiVisible == true
        elseif name == "Optifine Zoom" or name == "Action: Optifine Zoom" then
            if forHoldPill then return st.optifineZoomWanted == true end
            local m = ui.moduleButtons["Optifine Zoom"]
            return ((m and m.IsActive and m.IsActive()) == true) or (st.optifineZoomWanted == true)
        end
        local mod = ui.moduleButtons[name]
        return (mod and mod.IsActive and mod.IsActive()) == true
    end
    if name == "Action: Fly / Swim Up" then return localState.flyUp == true
    elseif name == "Action: Fly / Swim Down" then return localState.flyDown == true
    elseif name == "Action: Sprint Boost" then return localState.sprintHold == true
    elseif name == "Optifine Zoom" or name == "Action: Optifine Zoom" then
        if forHoldPill then return optZoomHeld == true or (localState.toggles["Optifine Zoom"] == true) end
        return optZoomHeld == true or (localState.toggles["Optifine Zoom"] == true)
    end
    return localState.toggles[name] == true
end

local PREVIEW_FIELD_MODULES = {
    ["Fling Player"] = true,
    ["Head Sit"] = true,
    ["UI Name Spoof"] = true
}

local function isFieldInputModule(name)
    if hasLiveWasor() and _G.VoidHub.UI.moduleHasInputFields then
        return _G.VoidHub.UI.moduleHasInputFields(name) == true
    end
    return PREVIEW_FIELD_MODULES[name] == true
end

local function isFieldConfigured(name)
    if hasLiveWasor() and _G.VoidHub.UI.isModuleFieldConfigured then
        if _G.VoidHub.UI.isModuleFieldConfigured(name) then return true end
    end
    return localState.configuredFields[name] == true
end

local function openModuleOptions(name)
    localState.configuredFields[name] = true
    if hasLiveWasor() then
        local ui = _G.VoidHub.UI
        if name == "Player Logs" and ui.openPlayerLogsViewer then
            ui.openPlayerLogsViewer(); return
        elseif name == "Place Checkpoints" and ui.openPlaceCheckpointsWindow then
            ui.openPlaceCheckpointsWindow(); return
        elseif name == "ESP Preview" and _G.VoidHub.openESPPreview then
            _G.VoidHub.openESPPreview(); return
        elseif ui.openModuleSettingsInUI then
            ui.openModuleSettingsInUI(name, true); return
        end
    else
        warn(string.format("[WASOR Mobile Test] '%s' requires field/name input -> opens UI directly to option in live WASOR.", tostring(name)))
    end
end

local function setModuleState(name, val, isHold, directToggleOnly)
    if hasLiveWasor() then
        local st = _G.VoidHub.State
        local ui = _G.VoidHub.UI
        if val == true and ui.isModuleDisabled and ui.isModuleDisabled(name) then return end
        if name == "Action: Fly / Swim Up" then st.mobileFlyUp = (val == true); return
        elseif name == "Action: Fly / Swim Down" then st.mobileFlyDown = (val == true); return
        elseif name == "Action: Sprint Boost" then st.mobileSprintHold = (val == true); return
        elseif name == "Action: Dash Forward" and val and st.triggerDashNow then st.triggerDashNow(); return
        elseif name == "Action: Blink Forward" and val and st.triggerBlinkNow then st.triggerBlinkNow(); return
        elseif name == "Action: Toggle WASOR UI" and val and st.triggerToggleMenu then st.triggerToggleMenu(); return
        elseif (name == "Optifine Zoom" or name == "Action: Optifine Zoom") then
            local m = ui.moduleButtons["Optifine Zoom"]
            if isHold and st.triggerOptifineZoomHold then
                st.triggerOptifineZoomHold(val == true)
                if not val and m and m.IsActive and m.IsActive() and st.S.OptifineZoomMode ~= "Hold Key" and m.SetActive then
                    m.SetActive(false)
                end
                return
            end
            if not val then
                if st.triggerOptifineZoomHold then st.triggerOptifineZoomHold(false) end
                if m and m.SetActive then m.SetActive(false) end
                return
            end
            if m and m.SetActive then m.SetActive(true) end
            return
        end
        local mod = ui.moduleButtons[name]
        if mod then
            if mod.IsToggle == false then
                local hasField = isFieldInputModule(name)
                if (not directToggleOnly) and localState.autoOpenFields and ((not mod.SetActive) or (hasField and not isFieldConfigured(name))) then
                    openModuleOptions(name)
                elseif mod.SetActive then
                    mod.SetActive(true)
                else
                    openModuleOptions(name)
                end
                return
            end
            if val and not directToggleOnly and localState.autoOpenFields and isFieldInputModule(name) and not isFieldConfigured(name) then
                if not (ui.isModuleMenuOpen and ui.isModuleMenuOpen(name)) then
                    openModuleOptions(name)
                    return
                end
            end
            if mod.SetActive then mod.SetActive(val) end
        end
        return
    end

    if (name == "Optifine Zoom" or name == "Action: Optifine Zoom") then
        if val == false then
            optZoomHeld = false
            if not isHold then localState.toggles["Optifine Zoom"] = false end
            return
        end
        if isHold then optZoomHeld = true; return end
        localState.toggles["Optifine Zoom"] = true
        return
    end
    if name == "Action: Fly / Swim Up" then localState.flyUp = (val == true); return
    elseif name == "Action: Fly / Swim Down" then localState.flyDown = (val == true); return end

    if val and not directToggleOnly and localState.autoOpenFields and isFieldInputModule(name) and not isFieldConfigured(name) then
        openModuleOptions(name)
        return
    end

    local char = LP.Character; local hum = char and char:FindFirstChildOfClass("Humanoid"); local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if name == "Action: Sprint Boost" then
        localState.sprintHold = (val == true)
        if hum then hum.WalkSpeed = localState.sprintHold and 42 or 16 end
        return
    elseif name == "Reset Character" then
        if hum then hum.Health = 0 end; return
    elseif name == "Action: Blink Forward" and val and hrp then
        local cam = Workspace.CurrentCamera
        local dir = (cam and cam.CFrame.LookVector) or hrp.CFrame.LookVector
        hrp.CFrame = CFrame.new(hrp.Position + dir.Unit * 25) * hrp.CFrame.Rotation
        return
    elseif name == "Dash" or name == "Action: Dash Forward" then
        if hrp and val then
            local cam = Workspace.CurrentCamera
            local dir = (cam and cam.CFrame.LookVector * Vector3.new(1, 0, 1)).Unit
            if dir.Magnitude > 0.1 then hrp.AssemblyLinearVelocity = dir * 95 + Vector3.new(0, 18, 0) end
        end
        if not isHold then return end
    end

    localState.toggles[name] = (val == true)
    if name == "Fly Mode" then if not val then stopStandaloneFly() end
    elseif name == "WalkSpeed" and hum then hum.WalkSpeed = val and 48 or 16
    elseif name == "Jump Power" and hum then hum.UseJumpPower = true; hum.JumpPower = val and 95 or 50
    elseif name == "FullBright Mode" then setStandaloneFullBright(val)
    elseif name == "ESP Box Outlines" then setStandaloneESP(val)
    elseif name == "Noclip" and not val and char then
        for _, p in ipairs(char:GetDescendants()) do
            if p:IsA("BasePart") and p.Name ~= "HumanoidRootPart" then p.CanCollide = true end
        end
    end
end

track(UserInputService.JumpRequest:Connect(function()
    if hasLiveWasor() or not localState.toggles["Infinite Jump"] then return end
    local hum = LP.Character and LP.Character:FindFirstChildOfClass("Humanoid")
    if hum then hum:ChangeState(Enum.HumanoidStateType.Jumping) end
end))

track(RunService.Stepped:Connect(function()
    if hasLiveWasor() or not localState.toggles["Noclip"] then return end
    local char = LP.Character
    if char then
        for _, p in ipairs(char:GetDescendants()) do if p:IsA("BasePart") and p.CanCollide then p.CanCollide = false end end
    end
end))

track(RunService.RenderStepped:Connect(function(dt)
    if hasLiveWasor() then return end
    local char = LP.Character; local hrp = char and char:FindFirstChild("HumanoidRootPart"); local hum = char and char:FindFirstChildOfClass("Humanoid"); local cam = Workspace.CurrentCamera
    if localState.toggles["Fly Mode"] and hrp and hum and cam then
        hum.PlatformStand = true
        if not flyBV or not flyBV.Parent then flyBV = Instance.new("BodyVelocity"); flyBV.MaxForce = Vector3.new(1e6, 1e6, 1e6); flyBV.Parent = hrp end
        if not flyBG or not flyBG.Parent then flyBG = Instance.new("BodyGyro"); flyBG.MaxTorque = Vector3.new(1e6, 1e6, 1e6); flyBG.P = 9e4; flyBG.Parent = hrp end
        local move = Vector3.zero
        if UserInputService:IsKeyDown(Enum.KeyCode.W) then move = move + cam.CFrame.LookVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.S) then move = move - cam.CFrame.LookVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.D) then move = move + cam.CFrame.RightVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.A) then move = move - cam.CFrame.RightVector end
        if move.Magnitude == 0 and hum.MoveDirection.Magnitude > 0.05 then
            local fl = Vector3.new(cam.CFrame.LookVector.X, 0, cam.CFrame.LookVector.Z)
            local fr = Vector3.new(cam.CFrame.RightVector.X, 0, cam.CFrame.RightVector.Z)
            if fl.Magnitude > 0.01 and fr.Magnitude > 0.01 then
                move = (cam.CFrame.LookVector * hum.MoveDirection:Dot(fl.Unit)) + (cam.CFrame.RightVector * hum.MoveDirection:Dot(fr.Unit))
            end
        end
        if UserInputService:IsKeyDown(Enum.KeyCode.Space) or localState.flyUp then move = move + Vector3.yAxis end
        if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or localState.flyDown then move = move - Vector3.yAxis end
        flyBV.Velocity = (move.Magnitude > 0 and move.Unit * 55) or Vector3.zero
        flyBG.CFrame = cam.CFrame
    elseif flyBV then
        stopStandaloneFly()
    end

    if cam then
        local zooming = optZoomHeld or (localState.toggles["Optifine Zoom"] == true)
        local target = zooming and 18 or 70
        if math.abs(cam.FieldOfView - target) > 0.08 then
            cam.FieldOfView = cam.FieldOfView + (target - cam.FieldOfView) * math.min(1, (dt or 0.016) * 14)
        elseif not zooming and optOrigSens ~= nil then
            UserInputService.MouseDeltaSensitivity = optOrigSens; optOrigSens = nil
        end
        if zooming then
            if optOrigSens == nil then optOrigSens = UserInputService.MouseDeltaSensitivity end
            UserInputService.MouseDeltaSensitivity = (optOrigSens or 1) * math.clamp(cam.FieldOfView / 70, 0.1, 1)
        end
    end
end))

-- ============================================================================
-- COMPACT CENTERED PILL DOCK + WASOR GALAXY/CARBON POP-UP SHEET
-- ============================================================================
local gui = Instance.new("ScreenGui")
gui.Name = "WASOR_MobileBinds_PCTest"
gui.ResetOnSpawn = false; gui.IgnoreGuiInset = true; gui.DisplayOrder = 999991
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
pcall(function() gui.ScreenInsets = Enum.ScreenInsets.None end)
gui.Parent = PARENT

local bindsLayer = Instance.new("Frame"); bindsLayer.Name = "FloatingBindsOverlay"; bindsLayer.Size = UDim2.fromScale(1, 1); bindsLayer.BackgroundTransparency = 1; bindsLayer.Parent = gui
local pillConns = {}

local function getViewportSize()
    local c = Workspace.CurrentCamera
    return (c and c.ViewportSize.X > 10 and c.ViewportSize) or Vector2.new(1280, 720)
end

local function computeScale()
    local vp = getViewportSize()
    return math.clamp(math.clamp(math.min(vp.X / 1366, vp.Y / 768), 0.78, 1.28) * localState.scale, 0.60, 1.85)
end

local liveButtons, dockItems = {}, {}
local galaxyContainers, galaxyStars = {}, {}
local dockBar, dockBgGrad, dockItemsHolder, sheetPanel, sheetScale, pageScroll, sheetHeader, fillL, fillR, hIcon, shTitle, sheetStroke, sheetGrad, dockStroke

local DOCK_EXPANDED_WIDTH = {
    Home = 84,
    Modules = 98,
    Style = 84,
    Themes = 92
}

local function getCardTrans(boost)
    local op = math.clamp(localState.optionOpacity or 0.48, 0.10, 0.90)
    local eff = isGlass() and (op * 0.70) or op
    return math.clamp(1 - eff - (boost or 0), 0.12, 0.92)
end

local function attachGalaxyStars(parent, count, bgTrans, zIndex)
    local c = Instance.new("Frame")
    c.Name = "GalaxyStarContainer"
    c.Size = UDim2.fromScale(1, 1)
    c.BackgroundColor3 = getGalaxyColor()
    c.BackgroundTransparency = bgTrans or 0.25
    c.BorderSizePixel = 0
    c.ClipsDescendants = true
    c.ZIndex = zIndex or 41
    c.Parent = parent
    local pc = parent:FindFirstChildOfClass("UICorner")
    if pc then Instance.new("UICorner", c).CornerRadius = pc.CornerRadius end
    table.insert(galaxyContainers, { frame = c, bgTrans = bgTrans or 0.25 })

    local starCols = { Color3.fromRGB(255, 255, 255), Color3.fromRGB(165, 220, 255), Color3.fromRGB(190, 155, 255) }
    for i = 1, (count or 14) do
        local st = Instance.new("Frame")
        local sz = (i % 3 == 0) and 2 or 1
        local sx, sy = math.random(), math.random()
        st.Size = UDim2.fromOffset(sz, sz)
        st.Position = UDim2.fromScale(sx, sy)
        st.BackgroundColor3 = starCols[(i % #starCols) + 1]
        st.BackgroundTransparency = 0.25 + math.random() * 0.45
        st.BorderSizePixel = 0
        Instance.new("UICorner", st).CornerRadius = UDim.new(1, 0)
        st.Parent = c
        table.insert(galaxyStars, {
            frame = st, x = sx, y = sy,
            speed = 0.001 + math.random() * 0.003,
            twinkle = 2 + math.random() * 3,
            seed = math.random() * 10
        })
    end
    return c
end

local function syncAll()
    local col1, col2, themeName = getThemeColors()
    local glass = isGlass()
    local isGalaxy = (themeName == "Galaxy")
    local inactiveTrans = glass and math.clamp(1 - localState.opacity * 0.65, 0.25, 0.85) or math.clamp(1 - localState.opacity, 0.04, 0.72)
    local activeTrans = glass and math.clamp(inactiveTrans - 0.14, 0.10, 0.68) or math.clamp(inactiveTrans, 0.02, 0.65)

    for _, ref in ipairs(carbonImgRefs) do
        if ref.img and ref.img.Parent then
            ref.img.ImageTransparency = glass and ref.glass or ref.classic
        end
    end

    for _, gc in ipairs(galaxyContainers) do
        if gc.frame and gc.frame.Parent then
            gc.frame.Visible = isGalaxy
            if isGalaxy then
                gc.frame.BackgroundColor3 = getGalaxyColor()
                gc.frame.BackgroundTransparency = gc.bgTrans
            end
        end
    end

    for _, b in ipairs(liveButtons) do
        local on = getModuleState(b.entry.target, b.entry.hold == true)
        b.frame.BackgroundTransparency = on and activeTrans or inactiveTrans
        b.stroke.Color = on and col1 or PALETTE.Border
        b.stroke.Thickness = on and 1.6 or 1.0
        b.grad.Color = on
            and ColorSequence.new({ ColorSequenceKeypoint.new(0, col1:Lerp(Color3.fromRGB(16, 17, 26), 0.35)), ColorSequenceKeypoint.new(1, col2:Lerp(Color3.fromRGB(10, 11, 18), 0.58)) })
            or ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(18, 20, 29)), ColorSequenceKeypoint.new(1, Color3.fromRGB(9, 10, 15)) })
        b.icon.ImageColor3 = on and Color3.fromRGB(255, 255, 255) or col1:Lerp(Color3.fromRGB(195, 200, 218), 0.58)
        b.indicator.BackgroundColor3 = on and Color3.fromRGB(72, 238, 138) or Color3.fromRGB(78, 84, 102)
        b.title.TextColor3 = on and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(218, 222, 236)
        if b.badge then
            b.badge.Text = b.entry.hold and "HOLD" or "TAP"
            b.badge.TextColor3 = on and Color3.fromRGB(230, 238, 255) or (b.entry.hold and Color3.fromRGB(235, 182, 72) or PALETTE.TextMuted)
        end
        if b.sharpH and b.sharpV then
            b.sharpH.BackgroundColor3 = on and Color3.fromRGB(255, 255, 255) or col1
            b.sharpV.BackgroundColor3 = on and Color3.fromRGB(255, 255, 255) or col2
        end
    end

    if sheetPanel then
        sheetPanel.BackgroundColor3 = PALETTE.BgWindow
        sheetPanel.BackgroundTransparency = glass and 0.34 or 0.14
        sheetStroke.Color = PALETTE.Border
        local hdrCol = isGalaxy and getGalaxyColor() or Color3.fromRGB(255, 255, 255)
        sheetHeader.BackgroundColor3 = hdrCol
        if fillL then fillL.BackgroundColor3 = isGalaxy and hdrCol or col1 end
        if fillR then fillR.BackgroundColor3 = isGalaxy and hdrCol or col2 end
        if hIcon then hIcon.ImageColor3 = col1 end
        sheetGrad.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, col1), ColorSequenceKeypoint.new(1, col2) })
        if modulesSearchWrap and modulesSearchWrap.Parent then
            modulesSearchWrap.BackgroundColor3 = PALETTE.BgPanel
            modulesSearchWrap.BackgroundTransparency = getCardTrans(0)
            if modulesSearchIcon then modulesSearchIcon.ImageColor3 = col1 end
            if modulesSearchStroke then
                modulesSearchStroke.Color = (localState.searchQuery ~= "") and col1 or PALETTE.BorderSoft
            end
        end
    end
    if dockBar then
        dockBar.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
        dockBar.BackgroundTransparency = glass and 0.28 or 0.08
        if dockBgGrad then
            dockBgGrad.Color = isGalaxy
                and ColorSequence.new({
                    ColorSequenceKeypoint.new(0, Color3.fromRGB(16, 13, 30)),
                    ColorSequenceKeypoint.new(0.5, Color3.fromRGB(10, 12, 22)),
                    ColorSequenceKeypoint.new(1, Color3.fromRGB(10, 18, 32))
                })
                or ColorSequence.new({
                    ColorSequenceKeypoint.new(0, col1:Lerp(PALETTE.BgWindow, 0.84)),
                    ColorSequenceKeypoint.new(1, col2:Lerp(PALETTE.BgWindow, 0.88))
                })
        end
        dockStroke.Color = PALETTE.Border
    end
end

local function updateDockVisuals()
    local col1, col2, themeName = getThemeColors()
    local isGalaxy = (themeName == "Galaxy")
    local padSide, gapW, closedItemW = 6, 5, 34
    local totalW = padSide * 2

    for idx, item in ipairs(dockItems) do
        local isSel = localState.sheetOpen and (item.id == localState.activeTab)
        local targetW = isSel and (DOCK_EXPANDED_WIDTH[item.id] or 88) or closedItemW
        totalW = totalW + targetW + (idx > 1 and gapW or 0)

        pcall(function()
            if item.grad then
                item.grad.Color = isGalaxy
                    and ColorSequence.new({
                        ColorSequenceKeypoint.new(0, Color3.fromRGB(36, 26, 68)),
                        ColorSequenceKeypoint.new(1, Color3.fromRGB(16, 36, 58))
                    })
                    or ColorSequence.new({
                        ColorSequenceKeypoint.new(0, col1:Lerp(Color3.fromRGB(24, 26, 36), 0.65)),
                        ColorSequenceKeypoint.new(1, col2:Lerp(Color3.fromRGB(16, 18, 28), 0.72))
                    })
                item.grad.Enabled = isSel
            end
            TweenService:Create(item.btn, TweenInfo.new(0.20, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
                Size = UDim2.fromOffset(targetW, 32),
                BackgroundColor3 = isSel and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(20, 22, 32),
                BackgroundTransparency = isSel and 0.14 or 1
            }):Play()
            item.icon.ImageColor3 = isSel and PALETTE.TextPrimary or PALETTE.TextSecondary
            TweenService:Create(item.icon, TweenInfo.new(0.18, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
                Position = isSel and UDim2.new(0, 10, 0.5, -8) or UDim2.new(0.5, -8, 0.5, -8)
            }):Play()
            item.lbl.Visible = isSel
            item.stroke.Transparency = isSel and 0.25 or 1
            item.stroke.Color = isGalaxy and col1:Lerp(col2, 0.35) or col1
        end)
    end

    if dockBar then
        pcall(function()
            TweenService:Create(dockBar, TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
                Size = UDim2.fromOffset(totalW, 44)
            }):Play()
        end)
    end
end

local function computeDockBottomOffset()
    local backpackEnabled = true
    pcall(function() backpackEnabled = StarterGui:GetCoreGuiEnabled(Enum.CoreGuiType.Backpack) end)
    local liveHotbarH = 0
    local hotbarVisible = false
    pcall(function()
        local cg = game:GetService("CoreGui")
        local rg = cg and cg:FindFirstChild("RobloxGui")
        local bp = rg and rg:FindFirstChild("Backpack")
        local hb = bp and bp:FindFirstChild("Hotbar")
        if hb and hb.Visible and hb.AbsoluteSize.Y > 10 then
            hotbarVisible = true
            local vp = getViewportSize()
            local distBottom = vp.Y - hb.AbsolutePosition.Y
            if distBottom > 20 and distBottom < 200 then liveHotbarH = distBottom end
        end
    end)
    if not backpackEnabled and not hotbarVisible then return -18 end
    local minClear = hotbarVisible and (liveHotbarH + 14) or (UserInputService.TouchEnabled and 92 or 84)
    return -math.clamp(math.ceil(minClear), 78, 150)
end

local function clampPosFrac(x, y, bw, bh)
    local sc = computeScale()
    local vp = getViewportSize()
    local vw, vh = math.max(200, vp.X), math.max(200, vp.Y)
    local effW, effH = bw * sc, bh * sc
    local bottomReserve = math.max(66, math.abs(computeDockBottomOffset()) + 12)
    local minX = math.clamp((effW * 0.5 + 8) / vw, 0.04, 0.45)
    local maxX = math.clamp(1 - minX, 0.55, 0.96)
    local minY = math.clamp((effH * 0.5 + 36) / vh, 0.08, 0.45)
    local maxY = math.clamp((vh - effH * 0.5 - bottomReserve) / vh, 0.45, 0.88)
    return math.clamp(x, minX, maxX), math.clamp(y, minY, maxY)
end

local function getShapeDims(shape, txt)
    local len = math.max(3, #txt)
    if shape == "Circle" then return 64, 64, UDim.new(1, 0)
    elseif shape == "Square Card" then return math.clamp(len * 6.5 + 34, 78, 122), 56, UDim.new(0, 8)
    elseif shape == "Sharp Edge" then return math.clamp(len * 7 + 44, 98, 164), 42, UDim.new(0, 4) end
    return math.clamp(len * 7 + 44, 96, 162), 42, UDim.new(1, 0)
end

local function syncLiveWasorFromTest()
    if not hasLiveWasor() then return end
    local S = _G.VoidHub.State and _G.VoidHub.State.S
    if not S then return end
    S.MobileBindShape = localState.shape
    S.MobileBindScale = localState.scale
    S.MobileBindOpacity = localState.opacity
    S.MobileOptionOpacity = localState.optionOpacity
    S.MobileBindLock = localState.dragLocked
    S.MobileAutoOpenFieldUI = localState.autoOpenFields
    if _G.VoidHub.Config and _G.VoidHub.Config.saveConfig then pcall(_G.VoidHub.Config.saveConfig) end
    if _G.VoidHub.UI._syncMobileAllControls then pcall(_G.VoidHub.UI._syncMobileAllControls) end
    if _G.VoidHub.UI.refreshMobileFloatingBinds then pcall(_G.VoidHub.UI.refreshMobileFloatingBinds) end
end

local function clampSheetToViewport(animate, slackPx)
    local vp = getViewportSize()
    local dockOffY = computeDockBottomOffset()
    lastMeasuredDockOffY = dockOffY
    if dockBar and dockBar.Parent then
        if not dockUserDragged then
            dockBar.Position = UDim2.new(0.5, 0, 1, dockOffY)
        end
        local dw = dockBar.AbsoluteSize.X > 10 and dockBar.AbsoluteSize.X or 168
        local dh = 44
        local dpos = dockBar.Position
        local dap = dockBar.AnchorPoint
        local dL = math.clamp(dpos.X.Scale * vp.X + dpos.X.Offset - dap.X * dw, 8, math.max(8, vp.X - dw - 8))
        local dT = math.clamp(dpos.Y.Scale * vp.Y + dpos.Y.Offset - dap.Y * dh, 40, math.max(40, vp.Y - dh - 8))
        dockBar.Position = UDim2.new(dpos.X.Scale, math.round(dL + dap.X * dw - dpos.X.Scale * vp.X), dpos.Y.Scale, math.round(dT + dap.Y * dh - dpos.Y.Scale * vp.Y))
    end
    if not sheetPanel or not sheetPanel.Parent then return end
    local anchorBottomY = dockOffY - 52
    local sw = math.min(440, math.max(288, math.floor(vp.X - 18)))
    local maxFitH = math.max(176, math.floor(vp.Y + anchorBottomY - 40))
    local sh = math.min(308, maxFitH)
    sheetPanel.Size = UDim2.fromOffset(sw, sh)
    local pos = sheetPanel.Position
    local ap = sheetPanel.AnchorPoint
    local curL = pos.X.Scale * vp.X + pos.X.Offset - ap.X * sw
    local curT = pos.Y.Scale * vp.Y + pos.Y.Offset - ap.Y * sh
    local slack = slackPx or 0
    local minL = 6 - slack
    local maxL = math.max(6, vp.X - sw - 6) + slack
    local minT = 36 - slack
    local maxT = math.max(36, vp.Y - sh - 6) + slack
    local cL = math.clamp(curL, minL, math.max(minL, maxL))
    local cT = math.clamp(curT, minT, math.max(minT, maxT))
    local nOffX = math.round(cL + ap.X * sw - pos.X.Scale * vp.X)
    local nOffY = math.round(cT + ap.Y * sh - pos.Y.Scale * vp.Y)
    local target = UDim2.new(pos.X.Scale, nOffX, pos.Y.Scale, nOffY)
    if animate then
        pcall(function() TweenService:Create(sheetPanel, TweenInfo.new(0.18, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Position = target }):Play() end)
    else
        sheetPanel.Position = target
    end
end

local function rebuildButtons()
    for _, c in ipairs(pillConns) do pcall(function() c:Disconnect() end) end
    pillConns = {}
    for _, ch in ipairs(bindsLayer:GetChildren()) do ch:Destroy() end
    liveButtons = {}
    local effScale = computeScale()

    local shape = localState.shape
    for _, entry in ipairs(localState.binds) do
        local labelTxt = (entry.label ~= "" and entry.label) or entry.target
        local bw, bh, rad = getShapeDims(shape, labelTxt)
        entry.x, entry.y = clampPosFrac(entry.x, entry.y, bw, bh)

        local pill = Instance.new("TextButton")
        pill.AnchorPoint = Vector2.new(0.5, 0.5); pill.Size = UDim2.fromOffset(bw, bh); pill.Position = UDim2.fromScale(entry.x, entry.y)
        pill.BackgroundColor3 = Color3.fromRGB(255, 255, 255); pill.BorderSizePixel = 0; pill.AutoButtonColor = false
        pill.Text = ""; pill.ClipsDescendants = true; pill.ZIndex = 10; pill.Parent = bindsLayer
        Instance.new("UIScale", pill).Scale = effScale
        Instance.new("UICorner", pill).CornerRadius = rad
        local grad = Instance.new("UIGradient", pill); grad.Rotation = 35
        local stroke = Instance.new("UIStroke", pill); stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        attachCarbon(pill, 9, 0.36, 0.56, 0)

        local iconImg, indicator, titleLbl, badgeLbl, sharpH, sharpV
        local catIcon = getCatIconForModule(entry.target)

        if shape == "Circle" then
            iconImg = Instance.new("ImageLabel"); iconImg.Size = UDim2.fromOffset(16, 16); iconImg.AnchorPoint = Vector2.new(0.5, 0); iconImg.Position = UDim2.new(0.5, 0, 0, 8)
            iconImg.BackgroundTransparency = 1; iconImg.Image = catIcon; iconImg.ScaleType = Enum.ScaleType.Fit; iconImg.ZIndex = 12; iconImg.Parent = pill
            titleLbl = Instance.new("TextLabel"); titleLbl.Size = UDim2.new(1, -10, 0, 18); titleLbl.Position = UDim2.new(0, 5, 0, 26); titleLbl.BackgroundTransparency = 1
            titleLbl.Font = Enum.Font.GothamBold; titleLbl.TextSize = 9; titleLbl.TextTruncate = Enum.TextTruncate.AtEnd; titleLbl.Text = labelTxt; titleLbl.ZIndex = 12; titleLbl.Parent = pill
            indicator = Instance.new("Frame"); indicator.Size = UDim2.fromOffset(6, 6); indicator.AnchorPoint = Vector2.new(0.5, 1); indicator.Position = UDim2.new(0.5, 0, 1, -6)
            indicator.BorderSizePixel = 0; indicator.ZIndex = 12; indicator.Parent = pill; Instance.new("UICorner", indicator).CornerRadius = UDim.new(1, 0)
        elseif shape == "Square Card" then
            iconImg = Instance.new("ImageLabel"); iconImg.Size = UDim2.fromOffset(14, 14); iconImg.Position = UDim2.new(0, 8, 0, 7)
            iconImg.BackgroundTransparency = 1; iconImg.Image = catIcon; iconImg.ScaleType = Enum.ScaleType.Fit; iconImg.ZIndex = 12; iconImg.Parent = pill
            indicator = Instance.new("Frame"); indicator.Size = UDim2.fromOffset(7, 7); indicator.Position = UDim2.new(1, -14, 0, 10)
            indicator.BorderSizePixel = 0; indicator.ZIndex = 12; indicator.Parent = pill; Instance.new("UICorner", indicator).CornerRadius = UDim.new(1, 0)
            titleLbl = Instance.new("TextLabel"); titleLbl.Size = UDim2.new(1, -12, 0, 18); titleLbl.Position = UDim2.new(0, 6, 0, 23); titleLbl.BackgroundTransparency = 1
            titleLbl.Font = Enum.Font.GothamBold; titleLbl.TextSize = 9.5; titleLbl.TextTruncate = Enum.TextTruncate.AtEnd; titleLbl.Text = labelTxt; titleLbl.ZIndex = 12; titleLbl.Parent = pill
            badgeLbl = Instance.new("TextLabel"); badgeLbl.Size = UDim2.new(1, -12, 0, 11); badgeLbl.Position = UDim2.new(0, 6, 1, -14); badgeLbl.BackgroundTransparency = 1
            badgeLbl.Font = Enum.Font.GothamBold; badgeLbl.TextSize = 8; badgeLbl.ZIndex = 12; badgeLbl.Parent = pill
        else
            iconImg = Instance.new("ImageLabel"); iconImg.Size = UDim2.fromOffset(14, 14); iconImg.Position = UDim2.new(0, 11, 0.5, -7)
            iconImg.BackgroundTransparency = 1; iconImg.Image = catIcon; iconImg.ScaleType = Enum.ScaleType.Fit; iconImg.ZIndex = 12; iconImg.Parent = pill
            titleLbl = Instance.new("TextLabel"); titleLbl.Size = UDim2.new(1, -44, 0, 18); titleLbl.Position = UDim2.new(0, 30, 0, 5); titleLbl.BackgroundTransparency = 1
            titleLbl.Font = Enum.Font.GothamBold; titleLbl.TextSize = 10.5; titleLbl.TextXAlignment = Enum.TextXAlignment.Left; titleLbl.TextTruncate = Enum.TextTruncate.AtEnd; titleLbl.Text = labelTxt; titleLbl.ZIndex = 12; titleLbl.Parent = pill
            badgeLbl = Instance.new("TextLabel"); badgeLbl.Size = UDim2.new(1, -44, 0, 12); badgeLbl.Position = UDim2.new(0, 30, 1, -16); badgeLbl.BackgroundTransparency = 1
            badgeLbl.Font = Enum.Font.GothamBold; badgeLbl.TextSize = 8; badgeLbl.TextXAlignment = Enum.TextXAlignment.Left; badgeLbl.ZIndex = 12; badgeLbl.Parent = pill
            indicator = Instance.new("Frame"); indicator.Size = UDim2.fromOffset(5, 16); indicator.Position = UDim2.new(1, -11, 0.5, -8)
            indicator.BorderSizePixel = 0; indicator.ZIndex = 12; indicator.Parent = pill; Instance.new("UICorner", indicator).CornerRadius = UDim.new(1, 0)
            if shape == "Sharp Edge" then
                sharpH = Instance.new("Frame"); sharpH.Size = UDim2.new(0, 10, 0, 2); sharpH.AnchorPoint = Vector2.new(1, 1); sharpH.Position = UDim2.new(1, 0, 1, 0); sharpH.BorderSizePixel = 0; sharpH.ZIndex = 13; sharpH.Parent = pill
                sharpV = Instance.new("Frame"); sharpV.Size = UDim2.new(0, 2, 0, 10); sharpV.AnchorPoint = Vector2.new(1, 1); sharpV.Position = UDim2.new(1, 0, 1, 0); sharpV.BorderSizePixel = 0; sharpV.ZIndex = 13; sharpV.Parent = pill
            end
        end

        table.insert(liveButtons, {
            frame = pill, stroke = stroke, grad = grad, icon = iconImg, indicator = indicator,
            title = titleLbl, badge = badgeLbl, sharpH = sharpH, sharpV = sharpV, entry = entry
        })

        local activeInp, pressPos, origX, origY, dragged, heldNow = nil, Vector3.zero, entry.x, entry.y, false, false
        local stateConn = nil
        local function endPillPress(wasCancelled)
            if not activeInp then return end
            activeInp = nil
            if stateConn then pcall(function() stateConn:Disconnect() end); stateConn = nil end
            pcall(function() TweenService:Create(pill, TweenInfo.new(0.10, Enum.EasingStyle.Quad), { Size = UDim2.fromOffset(bw, bh) }):Play() end)
            if dragged and not wasCancelled then return end
            if heldNow then
                heldNow = false
                setModuleState(entry.target, false, true)
                syncAll()
            elseif not wasCancelled then
                setModuleState(entry.target, not getModuleState(entry.target, entry.hold == true), entry.hold == true, entry.hold ~= true)
                syncAll()
                if localState.sheetOpen then pcall(renderSheetPage) end
            end
        end

        pill.InputBegan:Connect(function(inp)
            if inp.UserInputType ~= Enum.UserInputType.MouseButton1 and inp.UserInputType ~= Enum.UserInputType.Touch then return end
            if activeInp then endPillPress(true) end
            activeInp = inp; pressPos = inp.Position; origX, origY = entry.x, entry.y; dragged = false; heldNow = false
            pcall(function() TweenService:Create(pill, TweenInfo.new(0.08, Enum.EasingStyle.Quad), { Size = UDim2.fromOffset(bw * 0.94, bh * 0.94) }):Play() end)
            stateConn = inp:GetPropertyChangedSignal("UserInputState"):Connect(function()
                if inp.UserInputState == Enum.UserInputState.Cancel then endPillPress(true)
                elseif inp.UserInputState == Enum.UserInputState.End then endPillPress(false) end
            end)
            table.insert(pillConns, stateConn)
            if entry.hold and localState.dragLocked then
                heldNow = true; setModuleState(entry.target, true, true); syncAll()
            end
        end)

        pill.Destroying:Connect(function()
            if stateConn then pcall(function() stateConn:Disconnect() end); stateConn = nil end
            if heldNow then heldNow = false; pcall(setModuleState, entry.target, false, true) end
        end)

        table.insert(pillConns, UserInputService.InputChanged:Connect(function(inp)
            if not activeInp then return end
            local same = (inp == activeInp) or (activeInp.UserInputType == Enum.UserInputType.MouseButton1 and inp.UserInputType == Enum.UserInputType.MouseMovement)
            if not same then return end
            local d = inp.Position - pressPos
            if not localState.dragLocked and d.Magnitude >= 8 then
                dragged = true
                local vp = getViewportSize()
                local cx, cy = clampPosFrac(origX + d.X / vp.X, origY + d.Y / vp.Y, bw, bh)
                entry.x, entry.y = cx, cy
                pill.Position = UDim2.fromScale(cx, cy)
            end
        end))

        table.insert(pillConns, UserInputService.InputEnded:Connect(function(inp)
            if not activeInp then return end
            local match = (inp == activeInp) or (activeInp.UserInputType == Enum.UserInputType.MouseButton1 and inp.UserInputType == Enum.UserInputType.MouseButton1)
            if not match then return end
            endPillPress(inp.UserInputState == Enum.UserInputState.Cancel)
        end))
    end
    syncAll()
end

-- ============================================================================
-- POP-UP SHEET (WASOR GALAXY / CARBON NATIVE STYLE)
-- ============================================================================
sheetPanel = Instance.new("Frame")
sheetPanel.Name = "MobileSheet"; sheetPanel.AnchorPoint = Vector2.new(0.5, 1); sheetPanel.Position = UDim2.new(0.5, 0, 1, computeDockBottomOffset() - 52)
sheetPanel.Size = UDim2.fromOffset(440, 308); sheetPanel.BackgroundColor3 = PALETTE.BgWindow
sheetPanel.BackgroundTransparency = isGlass() and 0.34 or 0.14
sheetPanel.BorderSizePixel = 0; sheetPanel.ClipsDescendants = true; sheetPanel.Visible = true; sheetPanel.Active = true
sheetPanel.ZIndex = 40; sheetPanel.Parent = gui
Instance.new("UICorner", sheetPanel).CornerRadius = UDim.new(0, 6)
sheetStroke = Instance.new("UIStroke", sheetPanel); sheetStroke.Color = PALETTE.Border; sheetStroke.Thickness = 1
sheetScale = Instance.new("UIScale", sheetPanel); sheetScale.Scale = 1
attachCarbon(sheetPanel, 40, 0.10, 0.28, 32)
attachGalaxyStars(sheetPanel, 20, 0.65, 41)

-- Signature WASOR bottom-right L-corner bracket
local cornerH = Instance.new("Frame"); cornerH.Size = UDim2.new(0, 10, 0, 2); cornerH.AnchorPoint = Vector2.new(1, 1); cornerH.Position = UDim2.new(1, 0, 1, 0)
cornerH.BackgroundColor3 = Color3.fromRGB(220, 224, 240); cornerH.BackgroundTransparency = 0.25; cornerH.BorderSizePixel = 0; cornerH.ZIndex = 48; cornerH.Parent = sheetPanel
local cornerV = Instance.new("Frame"); cornerV.Size = UDim2.new(0, 2, 0, 10); cornerV.AnchorPoint = Vector2.new(1, 1); cornerV.Position = UDim2.new(1, 0, 1, 0)
cornerV.BackgroundColor3 = Color3.fromRGB(220, 224, 240); cornerV.BackgroundTransparency = 0.25; cornerV.BorderSizePixel = 0; cornerV.ZIndex = 48; cornerV.Parent = sheetPanel

sheetHeader = Instance.new("Frame"); sheetHeader.Size = UDim2.new(1, 0, 0, 32); sheetHeader.BackgroundColor3 = getGalaxyColor()
sheetHeader.BorderSizePixel = 0; sheetHeader.ZIndex = 42; sheetHeader.Parent = sheetPanel
Instance.new("UICorner", sheetHeader).CornerRadius = UDim.new(0, 6)
sheetGrad = Instance.new("UIGradient", sheetHeader)

fillL = Instance.new("Frame"); fillL.Size = UDim2.fromOffset(6, 6); fillL.Position = UDim2.new(0, 0, 1, -6); fillL.BackgroundColor3 = getGalaxyColor(); fillL.BorderSizePixel = 0; fillL.ZIndex = 42; fillL.Parent = sheetHeader
fillR = Instance.new("Frame"); fillR.Size = UDim2.fromOffset(6, 6); fillR.Position = UDim2.new(1, -6, 1, -6); fillR.BackgroundColor3 = getGalaxyColor(); fillR.BorderSizePixel = 0; fillR.ZIndex = 42; fillR.Parent = sheetHeader

local hdrLine = Instance.new("Frame"); hdrLine.Size = UDim2.new(1, 0, 0, 1); hdrLine.Position = UDim2.new(0, 0, 1, 0)
hdrLine.BackgroundColor3 = PALETTE.Border; hdrLine.BorderSizePixel = 0; hdrLine.ZIndex = 43; hdrLine.Parent = sheetHeader

hIcon = Instance.new("ImageLabel"); hIcon.Size = UDim2.fromOffset(14, 14); hIcon.Position = UDim2.new(0, 11, 0.5, -7)
hIcon.BackgroundTransparency = 1; hIcon.Image = LUCIDE.Modules; hIcon.ImageColor3 = THEME_COLORS.Galaxy; hIcon.ZIndex = 43; hIcon.Parent = sheetHeader

shTitle = Instance.new("TextLabel"); shTitle.Size = UDim2.new(1, -130, 1, 0); shTitle.Position = UDim2.new(0, 31, 0, 0); shTitle.BackgroundTransparency = 1
shTitle.Font = Enum.Font.GothamBold; shTitle.TextSize = 11.5; shTitle.TextColor3 = PALETTE.TextPrimary
shTitle.TextXAlignment = Enum.TextXAlignment.Left; shTitle.Text = "WASOR Mobile  •  Home"; shTitle.ZIndex = 43; shTitle.Parent = sheetHeader

local unloadBtn = Instance.new("TextButton"); unloadBtn.Size = UDim2.fromOffset(52, 22); unloadBtn.Position = UDim2.new(1, -86, 0.5, -11)
unloadBtn.BackgroundColor3 = Color3.fromRGB(36, 16, 20); unloadBtn.BorderSizePixel = 0; unloadBtn.Font = Enum.Font.GothamBold; unloadBtn.TextSize = 9.5
unloadBtn.TextColor3 = Color3.fromRGB(235, 115, 120); unloadBtn.Text = "Unload"; unloadBtn.ZIndex = 43; unloadBtn.Parent = sheetHeader
Instance.new("UICorner", unloadBtn).CornerRadius = UDim.new(0, 5)
Instance.new("UIStroke", unloadBtn).Color = Color3.fromRGB(130, 40, 46)

local closeSheetBtn = Instance.new("TextButton"); closeSheetBtn.Size = UDim2.fromOffset(26, 26); closeSheetBtn.Position = UDim2.new(1, -30, 0, 3)
closeSheetBtn.BackgroundTransparency = 1; closeSheetBtn.Font = Enum.Font.GothamBold; closeSheetBtn.TextSize = 12; closeSheetBtn.TextColor3 = PALETTE.TextSecondary
closeSheetBtn.Text = "X"; closeSheetBtn.ZIndex = 43; closeSheetBtn.Parent = sheetHeader

do
    local sDrag, sInp, sStartPos, sDragStart = false, nil, UDim2.new(), Vector3.zero
    sheetHeader.InputBegan:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
            sDrag = true; sInp = inp; sStartPos = sheetPanel.Position; sDragStart = inp.Position
        end
    end)
    track(UserInputService.InputChanged:Connect(function(inp)
        if not sDrag then return end
        local ok = (inp == sInp) or (sInp.UserInputType == Enum.UserInputType.MouseButton1 and inp.UserInputType == Enum.UserInputType.MouseMovement)
        if ok then
            local d = inp.Position - sDragStart
            sheetPanel.Position = UDim2.new(sStartPos.X.Scale, sStartPos.X.Offset + d.X, sStartPos.Y.Scale, sStartPos.Y.Offset + d.Y)
            clampSheetToViewport(false, 12)
        end
    end))
    track(UserInputService.InputEnded:Connect(function(inp)
        if sDrag and (inp == sInp or inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch) then
            sDrag = false; sInp = nil; clampSheetToViewport(true, 0)
        end
    end))
end
clampSheetToViewport(false)

pageScroll = Instance.new("ScrollingFrame"); pageScroll.Size = UDim2.new(1, -14, 1, -42); pageScroll.Position = UDim2.new(0, 7, 0, 37)
pageScroll.BackgroundTransparency = 1; pageScroll.BorderSizePixel = 0; pageScroll.ScrollBarThickness = 3
pageScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y; pageScroll.CanvasSize = UDim2.new(0, 0, 0, 0); pageScroll.ZIndex = 43; pageScroll.Parent = sheetPanel
local pLay = Instance.new("UIListLayout", pageScroll); pLay.Padding = UDim.new(0, 7)
local pPad = Instance.new("UIPadding", pageScroll); pPad.PaddingTop = UDim.new(0, 4); pPad.PaddingBottom = UDim.new(0, 6); pPad.PaddingRight = UDim.new(0, 5)

local function makeSectionHeader(parent, titleText, rightText)
    local row = Instance.new("Frame"); row.Size = UDim2.new(1, 0, 0, 20); row.BackgroundTransparency = 1; row.ZIndex = 44; row.Parent = parent
    local col1 = getThemeColors()
    local accent = Instance.new("Frame"); accent.Size = UDim2.fromOffset(3, 12); accent.Position = UDim2.new(0, 0, 0.5, -6)
    accent.BackgroundColor3 = col1; accent.BorderSizePixel = 0; accent.ZIndex = 45; accent.Parent = row
    Instance.new("UICorner", accent).CornerRadius = UDim.new(1, 0)

    local lbl = Instance.new("TextLabel"); lbl.Size = UDim2.new(1, -80, 1, 0); lbl.Position = UDim2.new(0, 9, 0, 0); lbl.BackgroundTransparency = 1
    lbl.Font = Enum.Font.GothamBold; lbl.TextSize = 10; lbl.TextColor3 = PALETTE.TextSecondary
    lbl.TextXAlignment = Enum.TextXAlignment.Left; lbl.Text = string.upper(titleText); lbl.ZIndex = 45; lbl.Parent = row

    if rightText and rightText ~= "" then
        local rl = Instance.new("TextLabel"); rl.Size = UDim2.new(0, 80, 1, 0); rl.Position = UDim2.new(1, -80, 0, 0); rl.BackgroundTransparency = 1
        rl.Font = Enum.Font.GothamMedium; rl.TextSize = 9.5; rl.TextColor3 = PALETTE.TextMuted
        rl.TextXAlignment = Enum.TextXAlignment.Right; rl.Text = rightText; rl.ZIndex = 45; rl.Parent = row
    end
end

local function makeCard(parent, h)
    local f = Instance.new("Frame"); f.Size = UDim2.new(1, 0, 0, h)
    f.BackgroundColor3 = PALETTE.BgSurface; f.BackgroundTransparency = getCardTrans(0)
    f.BorderSizePixel = 0; f.ZIndex = 44; f.Parent = parent
    Instance.new("UICorner", f).CornerRadius = UDim.new(0, 6)
    local st = Instance.new("UIStroke", f); st.Color = PALETTE.BorderSoft; st.Transparency = 0.20; st.Thickness = 1
    return f
end

local function findBind(target)
    for idx, b in ipairs(localState.binds) do if b.target == target then return b, idx end end
    return nil, nil
end

local renderSheetPage
local modulesTopStrip, modulesSearchWrap, modulesSearchIcon, modulesSearchStroke, modulesSearchBox, modulesSearchClear, modulesCatBar

modulesTopStrip = Instance.new("Frame"); modulesTopStrip.Name = "ModulesTopStrip"
modulesTopStrip.Size = UDim2.new(1, -14, 0, 62); modulesTopStrip.Position = UDim2.new(0, 7, 0, 37)
modulesTopStrip.BackgroundTransparency = 1; modulesTopStrip.Visible = false; modulesTopStrip.ZIndex = 44; modulesTopStrip.Parent = sheetPanel

modulesSearchWrap = Instance.new("Frame"); modulesSearchWrap.Name = "SearchTopBar"
modulesSearchWrap.Size = UDim2.new(1, 0, 0, 28); modulesSearchWrap.Position = UDim2.new(0, 0, 0, 0)
modulesSearchWrap.BackgroundColor3 = PALETTE.BgPanel; modulesSearchWrap.BackgroundTransparency = getCardTrans(0)
modulesSearchWrap.BorderSizePixel = 0; modulesSearchWrap.ZIndex = 45; modulesSearchWrap.Parent = modulesTopStrip
Instance.new("UICorner", modulesSearchWrap).CornerRadius = UDim.new(0, 6)
modulesSearchStroke = Instance.new("UIStroke", modulesSearchWrap); modulesSearchStroke.Color = PALETTE.BorderSoft

local topSearchBtn = Instance.new("TextButton"); topSearchBtn.Name = "SearchBtn"
topSearchBtn.Size = UDim2.fromOffset(26, 28); topSearchBtn.Position = UDim2.new(0, 2, 0, 0)
topSearchBtn.BackgroundTransparency = 1; topSearchBtn.Text = ""; topSearchBtn.ZIndex = 46; topSearchBtn.Parent = modulesSearchWrap
modulesSearchIcon = Instance.new("ImageLabel"); modulesSearchIcon.Size = UDim2.fromOffset(14, 14)
modulesSearchIcon.Position = UDim2.new(0.5, -7, 0.5, -7); modulesSearchIcon.BackgroundTransparency = 1
modulesSearchIcon.Image = LUCIDE.search; modulesSearchIcon.ImageColor3 = THEME_COLORS.Galaxy; modulesSearchIcon.ScaleType = Enum.ScaleType.Fit
modulesSearchIcon.ZIndex = 46; modulesSearchIcon.Parent = topSearchBtn

modulesSearchBox = Instance.new("TextBox"); modulesSearchBox.Name = "SearchBox"
modulesSearchBox.Size = UDim2.new(1, -56, 1, 0); modulesSearchBox.Position = UDim2.new(0, 28, 0, 0)
modulesSearchBox.BackgroundTransparency = 1; modulesSearchBox.BorderSizePixel = 0
modulesSearchBox.Font = Enum.Font.Gotham; modulesSearchBox.TextSize = 11; modulesSearchBox.TextColor3 = PALETTE.TextPrimary
modulesSearchBox.PlaceholderColor3 = PALETTE.TextMuted; modulesSearchBox.PlaceholderText = "Search module to pin / toggle..."
modulesSearchBox.TextXAlignment = Enum.TextXAlignment.Left; modulesSearchBox.Text = localState.searchQuery; modulesSearchBox.ClearTextOnFocus = false
modulesSearchBox.ZIndex = 46; modulesSearchBox.Parent = modulesSearchWrap
topSearchBtn.MouseButton1Click:Connect(function() if modulesSearchBox then modulesSearchBox:CaptureFocus() end end)

modulesSearchClear = Instance.new("TextButton"); modulesSearchClear.Name = "ClearSearch"
modulesSearchClear.Size = UDim2.fromOffset(20, 20); modulesSearchClear.Position = UDim2.new(1, -24, 0.5, -10)
modulesSearchClear.BackgroundColor3 = PALETTE.BgElevated; modulesSearchClear.BorderSizePixel = 0
modulesSearchClear.Font = Enum.Font.GothamBold; modulesSearchClear.TextSize = 9.5; modulesSearchClear.TextColor3 = PALETTE.TextSecondary
modulesSearchClear.Text = "X"; modulesSearchClear.Visible = (localState.searchQuery ~= ""); modulesSearchClear.ZIndex = 46; modulesSearchClear.Parent = modulesSearchWrap
Instance.new("UICorner", modulesSearchClear).CornerRadius = UDim.new(0, 4)
modulesSearchClear.MouseButton1Click:Connect(function()
    localState.searchQuery = ""
    modulesSearchBox.Text = ""
    modulesSearchClear.Visible = false
    renderSheetPage()
end)

modulesSearchBox:GetPropertyChangedSignal("Text"):Connect(function()
    if modulesSearchBox.Text == localState.searchQuery then return end
    localState.searchQuery = modulesSearchBox.Text
    if modulesSearchClear then modulesSearchClear.Visible = (localState.searchQuery ~= "") end
    if localState.activeTab == "Modules" and localState.sheetOpen then renderSheetPage() end
end)

modulesCatBar = Instance.new("ScrollingFrame"); modulesCatBar.Name = "CategoryStrip"
modulesCatBar.Size = UDim2.new(1, 0, 0, 27); modulesCatBar.Position = UDim2.new(0, 0, 0, 33)
modulesCatBar.BackgroundTransparency = 1; modulesCatBar.ScrollBarThickness = 0
modulesCatBar.ScrollingDirection = Enum.ScrollingDirection.X; modulesCatBar.AutomaticCanvasSize = Enum.AutomaticSize.X
modulesCatBar.CanvasSize = UDim2.new(0, 0, 0, 0); modulesCatBar.ZIndex = 45; modulesCatBar.Parent = modulesTopStrip
local mcLay = Instance.new("UIListLayout", modulesCatBar); mcLay.FillDirection = Enum.FillDirection.Horizontal; mcLay.Padding = UDim.new(0, 5)

renderSheetPage = function()
    local isMods = (localState.activeTab == "Modules")
    modulesTopStrip.Visible = isMods
    if isMods then
        pageScroll.Position = UDim2.new(0, 7, 0, 102)
        pageScroll.Size = UDim2.new(1, -14, 1, -107)
    else
        pageScroll.Position = UDim2.new(0, 7, 0, 37)
        pageScroll.Size = UDim2.new(1, -14, 1, -42)
    end
    for _, ch in ipairs(pageScroll:GetChildren()) do if ch:IsA("GuiObject") then ch:Destroy() end end
    local col1, _, themeName = getThemeColors()
    local isGalaxy = (themeName == "Galaxy")
    shTitle.Text = "WASOR Mobile  •  " .. localState.activeTab .. "  [F4]"

    if localState.activeTab == "Home" then
        local topCard = makeCard(pageScroll, 42)
        local lIc = Instance.new("ImageLabel"); lIc.Size = UDim2.fromOffset(15, 15); lIc.Position = UDim2.new(0, 10, 0.5, -7.5)
        lIc.BackgroundTransparency = 1; lIc.Image = localState.dragLocked and LUCIDE.lock or LUCIDE.unlock
        lIc.ImageColor3 = localState.dragLocked and Color3.fromRGB(235, 175, 65) or col1; lIc.ZIndex = 45; lIc.Parent = topCard

        local lTx = Instance.new("TextLabel"); lTx.Size = UDim2.new(1, -210, 1, 0); lTx.Position = UDim2.new(0, 31, 0, 0); lTx.BackgroundTransparency = 1
        lTx.Font = Enum.Font.GothamBold; lTx.TextSize = 11; lTx.TextColor3 = PALETTE.TextPrimary; lTx.TextXAlignment = Enum.TextXAlignment.Left
        lTx.Text = localState.dragLocked and "Drag Locked: ON" or "Drag Locked: OFF"; lTx.ZIndex = 45; lTx.Parent = topCard

        local lockBtn = Instance.new("TextButton"); lockBtn.Size = UDim2.fromOffset(66, 26); lockBtn.Position = UDim2.new(1, -182, 0.5, -13)
        lockBtn.BackgroundColor3 = localState.dragLocked and Color3.fromRGB(64, 46, 18) or PALETTE.BgElevated
        lockBtn.BorderSizePixel = 0; lockBtn.Font = Enum.Font.GothamBold; lockBtn.TextSize = 9.5; lockBtn.TextColor3 = PALETTE.TextPrimary
        lockBtn.Text = localState.dragLocked and "Unlock" or "Lock"; lockBtn.ZIndex = 45; lockBtn.Parent = topCard
        Instance.new("UICorner", lockBtn).CornerRadius = UDim.new(0, 5)
        Instance.new("UIStroke", lockBtn).Color = localState.dragLocked and Color3.fromRGB(220, 155, 45) or PALETTE.Border
        lockBtn.MouseButton1Click:Connect(function() localState.dragLocked = not localState.dragLocked; syncLiveWasorFromTest(); renderSheetPage() end)

        local alignBtn = Instance.new("TextButton"); alignBtn.Size = UDim2.fromOffset(52, 26); alignBtn.Position = UDim2.new(1, -112, 0.5, -13)
        alignBtn.BackgroundColor3 = PALETTE.BgElevated; alignBtn.BorderSizePixel = 0; alignBtn.Font = Enum.Font.GothamBold; alignBtn.TextSize = 9.5
        alignBtn.TextColor3 = PALETTE.TextSecondary; alignBtn.Text = "Align"; alignBtn.ZIndex = 45; alignBtn.Parent = topCard
        Instance.new("UICorner", alignBtn).CornerRadius = UDim.new(0, 5)
        Instance.new("UIStroke", alignBtn).Color = PALETTE.Border
        alignBtn.MouseButton1Click:Connect(function()
            for idx, item in ipairs(localState.binds) do
                local col = (idx - 1) % 2; local r = math.floor((idx - 1) / 2)
                item.x = math.clamp(0.88 - col * 0.13, 0.12, 0.90)
                item.y = math.clamp(0.32 + r * 0.11, 0.16, 0.86)
            end
            rebuildButtons()
        end)

        local defBtn = Instance.new("TextButton"); defBtn.Size = UDim2.fromOffset(52, 26); defBtn.Position = UDim2.new(1, -56, 0.5, -13)
        defBtn.BackgroundColor3 = PALETTE.BgElevated; defBtn.BorderSizePixel = 0; defBtn.Font = Enum.Font.GothamBold; defBtn.TextSize = 9.5
        defBtn.TextColor3 = Color3.fromRGB(220, 110, 115); defBtn.Text = "Clear"; defBtn.ZIndex = 45; defBtn.Parent = topCard
        Instance.new("UICorner", defBtn).CornerRadius = UDim.new(0, 5)
        Instance.new("UIStroke", defBtn).Color = Color3.fromRGB(85, 38, 42)
        defBtn.MouseButton1Click:Connect(function()
            for _, item in ipairs(localState.binds) do
                if item.hold then pcall(setModuleState, item.target, false, true) end
            end
            localState.flyUp = false; localState.flyDown = false; localState.sprintHold = false; optZoomHeld = false
            localState.binds = {}
            rebuildButtons(); syncAll(); renderSheetPage()
        end)

        -- Notice Banner (Built for Mobile & Experimental)
        local expBanner = Instance.new("Frame"); expBanner.Size = UDim2.new(1, 0, 0, 22)
        expBanner.BackgroundColor3 = Color3.fromRGB(36, 26, 12); expBanner.BackgroundTransparency = math.max(0.35, getCardTrans(0))
        expBanner.BorderSizePixel = 0; expBanner.ZIndex = 44; expBanner.Parent = pageScroll
        Instance.new("UICorner", expBanner).CornerRadius = UDim.new(0, 5)
        Instance.new("UIStroke", expBanner).Color = Color3.fromRGB(165, 115, 38)
        local expTx = Instance.new("TextLabel"); expTx.Size = UDim2.new(1, -12, 1, 0); expTx.Position = UDim2.new(0, 8, 0, 0)
        expTx.BackgroundTransparency = 1; expTx.Font = Enum.Font.GothamBold; expTx.TextSize = 9
        expTx.TextColor3 = Color3.fromRGB(245, 192, 80); expTx.TextXAlignment = Enum.TextXAlignment.Left; expTx.TextTruncate = Enum.TextTruncate.AtEnd
        expTx.Text = "⚠ Built for Mobile (Experimental)  •  Active on PC for testing (Keyboard recommended)"; expTx.ZIndex = 45; expTx.Parent = expBanner

        -- 3-Way Input Mode Selector (Keyboard | Modules Only | Both)
        local curMode = localState.inputMode or (hasLiveWasor() and _G.VoidHub.State.S.MobileInputMode) or (localState.bindsEnabled and "modules" or "keyboard")
        local modeCard = makeCard(pageScroll, 50)
        local mHdr = Instance.new("TextLabel"); mHdr.Size = UDim2.new(1, -110, 0, 16); mHdr.Position = UDim2.new(0, 10, 0, 3)
        mHdr.BackgroundTransparency = 1; mHdr.Font = Enum.Font.GothamBold; mHdr.TextSize = 9.5; mHdr.TextColor3 = PALETTE.TextSecondary
        mHdr.TextXAlignment = Enum.TextXAlignment.Left; mHdr.Text = "Input Mode"; mHdr.ZIndex = 45; mHdr.Parent = modeCard

        local mCurLbl = Instance.new("TextLabel"); mCurLbl.Size = UDim2.new(0, 100, 0, 16); mCurLbl.Position = UDim2.new(1, -108, 0, 3)
        mCurLbl.BackgroundTransparency = 1; mCurLbl.Font = Enum.Font.GothamBold; mCurLbl.TextSize = 9
        mCurLbl.TextColor3 = col1; mCurLbl.TextXAlignment = Enum.TextXAlignment.Right
        mCurLbl.Text = curMode == "both" and "Both" or (curMode == "modules" and "Modules Only" or "Keyboard")
        mCurLbl.ZIndex = 45; mCurLbl.Parent = modeCard

        local mRow = Instance.new("Frame"); mRow.Size = UDim2.new(1, -16, 0, 24); mRow.Position = UDim2.new(0, 8, 0, 21)
        mRow.BackgroundTransparency = 1; mRow.ZIndex = 45; mRow.Parent = modeCard
        local mLay = Instance.new("UIListLayout", mRow); mLay.FillDirection = Enum.FillDirection.Horizontal; mLay.Padding = UDim.new(0, 5)
        for _, md in ipairs({
            { id = "keyboard", lbl = "Keyboard", col = Color3.fromRGB(46, 204, 113) },
            { id = "modules", lbl = "Modules Only", col = col1 },
            { id = "both", lbl = "Both", col = Color3.fromRGB(52, 152, 219) }
        }) do
            local sel = (curMode == md.id)
            local mb = Instance.new("TextButton"); mb.Size = UDim2.new(0.333, -4, 1, 0)
            mb.BackgroundColor3 = sel and md.col:Lerp(PALETTE.BgSurface, 0.72) or PALETTE.BgElevated
            mb.BackgroundTransparency = getCardTrans(sel and 0.08 or 0); mb.BorderSizePixel = 0
            mb.Font = Enum.Font.GothamBold; mb.TextSize = 8.8; mb.TextColor3 = sel and PALETTE.TextPrimary or PALETTE.TextSecondary
            mb.Text = md.lbl; mb.ZIndex = 46; mb.Parent = mRow
            Instance.new("UICorner", mb).CornerRadius = UDim.new(0, 4)
            local ms = Instance.new("UIStroke", mb); ms.Color = sel and md.col or PALETTE.BorderSoft; ms.Thickness = sel and 1.3 or 1
            mb.MouseButton1Click:Connect(function()
                localState.inputMode = md.id
                localState.bindsEnabled = (md.id ~= "keyboard")
                bindsLayer.Visible = localState.bindsEnabled
                if not localState.bindsEnabled then
                    localState.flyUp = false; localState.flyDown = false; localState.sprintHold = false; optZoomHeld = false
                end
                if hasLiveWasor() and _G.VoidHub.UI.applyMobileInputMode then
                    _G.VoidHub.UI.applyMobileInputMode(md.id, true)
                end
                syncAll(); renderSheetPage()
            end)
        end

        -- Enable / Disable Toggles (Matches live Mobile Menu)
        local ctrlRow = Instance.new("Frame"); ctrlRow.Size = UDim2.new(1, 0, 0, 30); ctrlRow.BackgroundTransparency = 1; ctrlRow.ZIndex = 44; ctrlRow.Parent = pageScroll
        local ctrlLay = Instance.new("UIListLayout", ctrlRow); ctrlLay.FillDirection = Enum.FillDirection.Horizontal; ctrlLay.Padding = UDim.new(0, 6)

        local aoBtn = Instance.new("TextButton"); aoBtn.Size = UDim2.new(0.56, -3, 1, 0)
        aoBtn.BackgroundColor3 = localState.autoOpenFields and (isGalaxy and Color3.fromRGB(22, 28, 36) or col1:Lerp(PALETTE.BgSurface, 0.72)) or PALETTE.BgSurface
        aoBtn.BackgroundTransparency = getCardTrans(localState.autoOpenFields and 0.08 or 0); aoBtn.BorderSizePixel = 0; aoBtn.Font = Enum.Font.GothamBold; aoBtn.TextSize = 9.2
        aoBtn.TextColor3 = localState.autoOpenFields and Color3.fromRGB(95, 235, 155) or PALETTE.TextMuted
        aoBtn.Text = "Auto-Open UI Fields: " .. (localState.autoOpenFields and "ON" or "OFF")
        aoBtn.TextTruncate = Enum.TextTruncate.AtEnd; aoBtn.ZIndex = 45; aoBtn.Parent = ctrlRow
        Instance.new("UICorner", aoBtn).CornerRadius = UDim.new(0, 5)
        Instance.new("UIStroke", aoBtn).Color = localState.autoOpenFields and Color3.fromRGB(46, 175, 105) or PALETTE.BorderSoft
        aoBtn.MouseButton1Click:Connect(function()
            localState.autoOpenFields = not localState.autoOpenFields
            syncLiveWasorFromTest()
            renderSheetPage()
        end)

        local enBtn = Instance.new("TextButton"); enBtn.Size = UDim2.new(hasLiveWasor() and 0.24 or 0.44, -3, 1, 0)
        enBtn.BackgroundColor3 = localState.bindsEnabled and Color3.fromRGB(48, 22, 26) or Color3.fromRGB(22, 56, 36)
        enBtn.BackgroundTransparency = getCardTrans(0.08); enBtn.BorderSizePixel = 0; enBtn.Font = Enum.Font.GothamBold; enBtn.TextSize = 9.0
        enBtn.TextColor3 = localState.bindsEnabled and Color3.fromRGB(245, 130, 135) or Color3.fromRGB(115, 240, 165)
        enBtn.Text = localState.bindsEnabled and "Disable" or "Enable"
        enBtn.ZIndex = 45; enBtn.Parent = ctrlRow
        Instance.new("UICorner", enBtn).CornerRadius = UDim.new(0, 5)
        Instance.new("UIStroke", enBtn).Color = localState.bindsEnabled and Color3.fromRGB(130, 48, 56) or Color3.fromRGB(52, 165, 100)
        enBtn.MouseButton1Click:Connect(function()
            localState.bindsEnabled = not localState.bindsEnabled
            localState.inputMode = localState.bindsEnabled and "modules" or "keyboard"
            bindsLayer.Visible = localState.bindsEnabled
            if not localState.bindsEnabled then
                localState.flyUp = false; localState.flyDown = false; localState.sprintHold = false; optZoomHeld = false
            end
            if hasLiveWasor() and _G.VoidHub.UI.setMobileFloatingBindsEnabled then
                _G.VoidHub.UI.setMobileFloatingBindsEnabled(localState.bindsEnabled, true)
            end
            syncAll(); renderSheetPage()
        end)

        if hasLiveWasor() then
            aoBtn.Size = UDim2.new(0.46, -3, 1, 0)
            local wsBtn = Instance.new("TextButton"); wsBtn.Size = UDim2.new(0.30, -3, 1, 0)
            wsBtn.BackgroundColor3 = PALETTE.BgSurface; wsBtn.BackgroundTransparency = getCardTrans(0.06); wsBtn.BorderSizePixel = 0
            wsBtn.Font = Enum.Font.GothamBold; wsBtn.TextSize = 9.0; wsBtn.TextColor3 = Color3.fromRGB(165, 215, 255)
            wsBtn.Text = _G.VoidHub.State.uiVisible and "Hide WASOR" or "Show WASOR"
            wsBtn.ZIndex = 45; wsBtn.Parent = ctrlRow
            Instance.new("UICorner", wsBtn).CornerRadius = UDim.new(0, 5)
            Instance.new("UIStroke", wsBtn).Color = col1:Lerp(PALETTE.Border, 0.45)
            wsBtn.MouseButton1Click:Connect(function()
                if _G.VoidHub.State.triggerToggleMenu then _G.VoidHub.State.triggerToggleMenu() end
                renderSheetPage()
            end)
        end

        makeSectionHeader(pageScroll, "Pinned Controls", tostring(#localState.binds) .. " active")

        local gWrap = Instance.new("Frame"); gWrap.Size = UDim2.new(1, 0, 0, 0); gWrap.AutomaticSize = Enum.AutomaticSize.Y; gWrap.BackgroundTransparency = 1; gWrap.ZIndex = 44; gWrap.Parent = pageScroll
        local grid = Instance.new("UIGridLayout", gWrap); grid.CellSize = UDim2.new(0.5, -4, 0, 46); grid.CellPadding = UDim2.new(0, 6, 0, 6)

        if #localState.binds == 0 then
            local empty = makeCard(pageScroll, 48)
            local el = Instance.new("TextLabel"); el.Size = UDim2.fromScale(1, 1); el.BackgroundTransparency = 1; el.Font = Enum.Font.Gotham; el.TextSize = 11
            el.TextColor3 = PALETTE.TextMuted; el.Text = "No floating binds pinned. Open Modules tab to add."; el.ZIndex = 45; el.Parent = empty
        else
            for i, entry in ipairs(localState.binds) do
                local on = getModuleState(entry.target, entry.hold == true)
                local card = Instance.new("Frame")
                card.BackgroundColor3 = on and (isGalaxy and Color3.fromRGB(19, 21, 32) or col1:Lerp(PALETTE.BgSurface, 0.78)) or PALETTE.BgSurface
                card.BackgroundTransparency = getCardTrans(on and 0.06 or 0)
                card.BorderSizePixel = 0; card.ZIndex = 44; card.Parent = gWrap
                Instance.new("UICorner", card).CornerRadius = UDim.new(0, 6)
                Instance.new("UIStroke", card).Color = on and col1 or PALETTE.BorderSoft

                local bar = Instance.new("Frame"); bar.Size = UDim2.fromOffset(3, 24); bar.Position = UDim2.new(0, 6, 0.5, -12)
                bar.BackgroundColor3 = on and Color3.fromRGB(72, 238, 138) or Color3.fromRGB(48, 52, 68); bar.BorderSizePixel = 0; bar.ZIndex = 45; bar.Parent = card
                Instance.new("UICorner", bar).CornerRadius = UDim.new(1, 0)

                local ic = Instance.new("ImageLabel"); ic.Size = UDim2.fromOffset(14, 14); ic.Position = UDim2.new(0, 14, 0.5, -7)
                ic.BackgroundTransparency = 1; ic.Image = getCatIconForModule(entry.target)
                ic.ImageColor3 = on and PALETTE.TextPrimary or col1:Lerp(PALETTE.TextSecondary, 0.5); ic.ZIndex = 45; ic.Parent = card

                local tp = Instance.new("TextButton"); tp.Size = UDim2.new(1, -64, 1, 0); tp.Position = UDim2.new(0, 34, 0, 0); tp.BackgroundTransparency = 1; tp.Text = ""; tp.ZIndex = 45; tp.Parent = card
                local mName = Instance.new("TextLabel"); mName.Size = UDim2.new(1, 0, 0, 18); mName.Position = UDim2.new(0, 0, 0, 6); mName.BackgroundTransparency = 1
                mName.Font = Enum.Font.GothamBold; mName.TextSize = 10.5; mName.TextColor3 = on and PALETTE.TextPrimary or PALETTE.TextSecondary
                mName.TextXAlignment = Enum.TextXAlignment.Left; mName.TextTruncate = Enum.TextTruncate.AtEnd; mName.Text = entry.target; mName.ZIndex = 46; mName.Parent = tp
                local mSub = Instance.new("TextLabel"); mSub.Size = UDim2.new(1, 0, 0, 14); mSub.Position = UDim2.new(0, 0, 0, 23); mSub.BackgroundTransparency = 1
                mSub.Font = Enum.Font.GothamBold; mSub.TextSize = 8.5; mSub.TextColor3 = on and Color3.fromRGB(72, 238, 138) or PALETTE.TextMuted
                mSub.TextXAlignment = Enum.TextXAlignment.Left; mSub.Text = (on and "ACTIVE" or "STANDBY") .. "  •  " .. (entry.hold and "HOLD" or "TAP"); mSub.ZIndex = 46; mSub.Parent = tp
                tp.MouseButton1Click:Connect(function() setModuleState(entry.target, not on, entry.hold == true, entry.hold ~= true); syncAll(); renderSheetPage() end)

                local del = Instance.new("TextButton"); del.Size = UDim2.fromOffset(24, 24); del.Position = UDim2.new(1, -30, 0.5, -12)
                del.BackgroundColor3 = PALETTE.BgElevated; del.BorderSizePixel = 0; del.Text = ""; del.ZIndex = 46; del.Parent = card
                Instance.new("UICorner", del).CornerRadius = UDim.new(0, 5)
                Instance.new("UIStroke", del).Color = Color3.fromRGB(62, 34, 40)
                local ti = Instance.new("ImageLabel"); ti.Size = UDim2.fromOffset(12, 12); ti.Position = UDim2.new(0.5, -6, 0.5, -6)
                ti.BackgroundTransparency = 1; ti.Image = LUCIDE.trash2; ti.ImageColor3 = Color3.fromRGB(220, 95, 105); ti.ZIndex = 47; ti.Parent = del
                del.MouseButton1Click:Connect(function()
                    if entry.hold then pcall(setModuleState, entry.target, false, true) end
                    table.remove(localState.binds, i); rebuildButtons(); renderSheetPage()
                end)
            end
        end

    elseif localState.activeTab == "Modules" then
        if modulesSearchBox.Text ~= localState.searchQuery then modulesSearchBox.Text = localState.searchQuery end
        modulesSearchClear.Visible = (localState.searchQuery ~= "")
        modulesSearchWrap.BackgroundTransparency = getCardTrans(0)
        modulesSearchIcon.ImageColor3 = col1
        modulesSearchStroke.Color = (localState.searchQuery ~= "") and col1 or PALETTE.BorderSoft

        for _, ch in ipairs(modulesCatBar:GetChildren()) do if ch:IsA("GuiObject") then ch:Destroy() end end
        for _, cName in ipairs(CATEGORIES) do
            local sel = (localState.activeCat == cName)
            local cb = Instance.new("TextButton"); cb.Size = UDim2.fromOffset(68, 25)
            cb.BackgroundColor3 = sel and (isGalaxy and Color3.fromRGB(24, 26, 38) or col1:Lerp(PALETTE.BgElevated, 0.65)) or PALETTE.BgSurface
            cb.BackgroundTransparency = getCardTrans(sel and 0.08 or 0)
            cb.BorderSizePixel = 0; cb.Font = Enum.Font.GothamBold; cb.TextSize = 9.5; cb.TextColor3 = sel and PALETTE.TextPrimary or PALETTE.TextSecondary
            cb.Text = cName; cb.ZIndex = 46; cb.Parent = modulesCatBar
            Instance.new("UICorner", cb).CornerRadius = UDim.new(0, 5)
            Instance.new("UIStroke", cb).Color = sel and col1 or PALETTE.BorderSoft
            cb.MouseButton1Click:Connect(function() localState.activeCat = cName; renderSheetPage() end)
        end

        local list = {}
        local q = localState.searchQuery:lower()
        if localState.activeCat == "All" or localState.activeCat == "Actions" then
            for _, act in ipairs(STANDALONE_ACTIONS) do
                if q == "" or act.name:lower():find(q, 1, true) or act.label:lower():find(q, 1, true) then
                    table.insert(list, act)
                end
            end
        end
        if localState.activeCat ~= "Actions" then
            if hasLiveWasor() then
                for mName, _ in pairs(_G.VoidHub.UI.moduleButtons) do
                    if mName ~= "Mobile Floating Binds" and not (_G.VoidHub.UI.isModuleDisabled and _G.VoidHub.UI.isModuleDisabled(mName)) then
                        local c = (_G.VoidHub.UI.moduleCategories and _G.VoidHub.UI.moduleCategories[mName]) or "Misc"
                        if (localState.activeCat == "All" or c == localState.activeCat) and (q == "" or mName:lower():find(q, 1, true)) then
                            table.insert(list, { name = mName, cat = c })
                        end
                    end
                end
            else
                for _, item in ipairs(STANDALONE_CATALOG) do
                    if (localState.activeCat == "All" or item.cat == localState.activeCat) and (q == "" or item.name:lower():find(q, 1, true)) then
                        table.insert(list, item)
                    end
                end
            end
        end
        table.sort(list, function(a, b)
            local pa, pb = findBind(a.name) ~= nil, findBind(b.name) ~= nil
            if pa ~= pb then return pa end
            local aa, ab = (a.cat == "Actions"), (b.cat == "Actions")
            if aa ~= ab then return aa end
            return a.name < b.name
        end)

        local gWrap = Instance.new("Frame"); gWrap.Size = UDim2.new(1, 0, 0, 0); gWrap.AutomaticSize = Enum.AutomaticSize.Y; gWrap.BackgroundTransparency = 1; gWrap.ZIndex = 44; gWrap.Parent = pageScroll
        local grid = Instance.new("UIGridLayout", gWrap); grid.CellSize = UDim2.new(0.5, -4, 0, 54); grid.CellPadding = UDim2.new(0, 6, 0, 6)

        for _, item in ipairs(list) do
            local existing, exIdx = findBind(item.name)
            local pinned = existing ~= nil
            local on = getModuleState(item.name)
            local isFieldMod = isFieldInputModule(item.name)

            local card = Instance.new("Frame")
            card.BackgroundColor3 = pinned and (isGalaxy and Color3.fromRGB(16, 18, 28) or col1:Lerp(PALETTE.BgSurface, 0.80)) or PALETTE.BgSurface
            card.BackgroundTransparency = getCardTrans(pinned and 0.05 or 0)
            card.BorderSizePixel = 0; card.ZIndex = 44; card.Parent = gWrap
            Instance.new("UICorner", card).CornerRadius = UDim.new(0, 6)
            local cst = Instance.new("UIStroke", card)
            cst.Color = on and Color3.fromRGB(72, 238, 138) or (pinned and col1:Lerp(PALETTE.Border, 0.35) or PALETTE.BorderSoft)

            local stPill = Instance.new("TextButton"); stPill.Size = UDim2.fromOffset(38, 18); stPill.Position = UDim2.new(1, -44, 0, 6)
            stPill.BackgroundColor3 = on and Color3.fromRGB(28, 86, 52) or Color3.fromRGB(30, 33, 46); stPill.BorderSizePixel = 0
            stPill.Font = Enum.Font.GothamBold; stPill.TextSize = 8.5; stPill.TextColor3 = on and Color3.fromRGB(115, 245, 165) or PALETTE.TextMuted
            stPill.Text = on and "ON" or "OFF"; stPill.ZIndex = 46; stPill.Parent = card
            Instance.new("UICorner", stPill).CornerRadius = UDim.new(0, 4)
            Instance.new("UIStroke", stPill).Color = on and Color3.fromRGB(60, 205, 120) or PALETTE.BorderSoft
            stPill.MouseButton1Click:Connect(function() setModuleState(item.name, not on, false, true); syncAll(); renderSheetPage() end)

            local tb = Instance.new("TextButton"); tb.Size = UDim2.new(1, -54, 0, 22); tb.Position = UDim2.new(0, 7, 0, 4); tb.BackgroundTransparency = 1
            tb.Font = Enum.Font.GothamBold; tb.TextSize = 10.5; tb.TextColor3 = on and Color3.fromRGB(80, 240, 145) or PALETTE.TextPrimary
            tb.TextXAlignment = Enum.TextXAlignment.Left; tb.TextTruncate = Enum.TextTruncate.AtEnd; tb.Text = item.name; tb.ZIndex = 45; tb.Parent = card
            tb.MouseButton1Click:Connect(function()
                if isFieldMod and localState.autoOpenFields and not isFieldConfigured(item.name) then
                    openModuleOptions(item.name)
                else
                    setModuleState(item.name, not on, false, true); syncAll(); renderSheetPage()
                end
            end)

            if pinned then
                if isFieldMod then
                    local mBtn = Instance.new("TextButton"); mBtn.Size = UDim2.new(0.28, -4, 0, 20); mBtn.Position = UDim2.new(0, 7, 1, -25)
                    mBtn.BackgroundColor3 = PALETTE.BgElevated; mBtn.BackgroundTransparency = getCardTrans(0.10); mBtn.BorderSizePixel = 0; mBtn.Font = Enum.Font.GothamBold; mBtn.TextSize = 8.5
                    mBtn.TextColor3 = existing.hold and Color3.fromRGB(235, 182, 72) or Color3.fromRGB(130, 185, 255)
                    mBtn.Text = existing.hold and "HOLD" or "TAP"; mBtn.ZIndex = 45; mBtn.Parent = card; Instance.new("UICorner", mBtn).CornerRadius = UDim.new(0, 4)
                    Instance.new("UIStroke", mBtn).Color = existing.hold and Color3.fromRGB(145, 105, 38) or Color3.fromRGB(55, 85, 140)
                    mBtn.MouseButton1Click:Connect(function()
                        if existing.hold then pcall(setModuleState, item.name, false, true) end
                        existing.hold = not existing.hold; rebuildButtons(); renderSheetPage()
                    end)

                    local oBtn = Instance.new("TextButton"); oBtn.Size = UDim2.new(0.36, -4, 0, 20); oBtn.Position = UDim2.new(0.29, 4, 1, -25)
                    oBtn.BackgroundColor3 = PALETTE.BgElevated; oBtn.BackgroundTransparency = getCardTrans(0.10); oBtn.BorderSizePixel = 0; oBtn.Font = Enum.Font.GothamBold; oBtn.TextSize = 8.5
                    oBtn.TextColor3 = Color3.fromRGB(150, 210, 255); oBtn.Text = "Edit Field"; oBtn.ZIndex = 45; oBtn.Parent = card
                    Instance.new("UICorner", oBtn).CornerRadius = UDim.new(0, 4); Instance.new("UIStroke", oBtn).Color = Color3.fromRGB(52, 86, 130)
                    oBtn.MouseButton1Click:Connect(function() openModuleOptions(item.name) end)

                    local rBtn = Instance.new("TextButton"); rBtn.Size = UDim2.new(0.32, -5, 0, 20); rBtn.Position = UDim2.new(0.67, 0, 1, -25)
                    rBtn.BackgroundColor3 = PALETTE.BgElevated; rBtn.BackgroundTransparency = getCardTrans(0.10); rBtn.BorderSizePixel = 0; rBtn.Font = Enum.Font.GothamBold; rBtn.TextSize = 8.5
                    rBtn.TextColor3 = Color3.fromRGB(220, 105, 112); rBtn.Text = "Remove"; rBtn.ZIndex = 45; rBtn.Parent = card; Instance.new("UICorner", rBtn).CornerRadius = UDim.new(0, 4)
                    Instance.new("UIStroke", rBtn).Color = Color3.fromRGB(85, 38, 42)
                    rBtn.MouseButton1Click:Connect(function()
                        if existing.hold then pcall(setModuleState, item.name, false, true) end
                        table.remove(localState.binds, exIdx); rebuildButtons(); renderSheetPage()
                    end)
                else
                    local mBtn = Instance.new("TextButton"); mBtn.Size = UDim2.new(0.46, 0, 0, 20); mBtn.Position = UDim2.new(0, 7, 1, -25)
                    mBtn.BackgroundColor3 = PALETTE.BgElevated; mBtn.BackgroundTransparency = getCardTrans(0.10); mBtn.BorderSizePixel = 0; mBtn.Font = Enum.Font.GothamBold; mBtn.TextSize = 9
                    mBtn.TextColor3 = existing.hold and Color3.fromRGB(235, 182, 72) or Color3.fromRGB(130, 185, 255)
                    mBtn.Text = existing.hold and "HOLD" or "TAP"; mBtn.ZIndex = 45; mBtn.Parent = card; Instance.new("UICorner", mBtn).CornerRadius = UDim.new(0, 4)
                    Instance.new("UIStroke", mBtn).Color = existing.hold and Color3.fromRGB(145, 105, 38) or Color3.fromRGB(55, 85, 140)
                    mBtn.MouseButton1Click:Connect(function()
                        if existing.hold then pcall(setModuleState, item.name, false, true) end
                        existing.hold = not existing.hold; rebuildButtons(); renderSheetPage()
                    end)

                    local rBtn = Instance.new("TextButton"); rBtn.Size = UDim2.new(0.46, 0, 0, 20); rBtn.Position = UDim2.new(0.54, -7, 1, -25)
                    rBtn.BackgroundColor3 = PALETTE.BgElevated; rBtn.BackgroundTransparency = getCardTrans(0.10); rBtn.BorderSizePixel = 0; rBtn.Font = Enum.Font.GothamBold; rBtn.TextSize = 9
                    rBtn.TextColor3 = Color3.fromRGB(220, 105, 112); rBtn.Text = "Remove"; rBtn.ZIndex = 45; rBtn.Parent = card; Instance.new("UICorner", rBtn).CornerRadius = UDim.new(0, 4)
                    Instance.new("UIStroke", rBtn).Color = Color3.fromRGB(85, 38, 42)
                    rBtn.MouseButton1Click:Connect(function()
                        if existing.hold then pcall(setModuleState, item.name, false, true) end
                        table.remove(localState.binds, exIdx); rebuildButtons(); renderSheetPage()
                    end)
                end
            else
                if isFieldMod then
                    local oBtn = Instance.new("TextButton"); oBtn.Size = UDim2.new(0.46, -4, 0, 20); oBtn.Position = UDim2.new(0, 7, 1, -25)
                    oBtn.BackgroundColor3 = PALETTE.BgElevated; oBtn.BackgroundTransparency = getCardTrans(0.10); oBtn.BorderSizePixel = 0; oBtn.Font = Enum.Font.GothamBold; oBtn.TextSize = 8.8
                    oBtn.TextColor3 = Color3.fromRGB(150, 210, 255); oBtn.Text = "Edit Field"; oBtn.ZIndex = 45; oBtn.Parent = card
                    Instance.new("UICorner", oBtn).CornerRadius = UDim.new(0, 4); Instance.new("UIStroke", oBtn).Color = Color3.fromRGB(52, 86, 130)
                    oBtn.MouseButton1Click:Connect(function() openModuleOptions(item.name) end)

                    local pBtn = Instance.new("TextButton"); pBtn.Size = UDim2.new(0.46, -4, 0, 20); pBtn.Position = UDim2.new(0.52, -3, 1, -25)
                    pBtn.BackgroundColor3 = PALETTE.BgElevated; pBtn.BackgroundTransparency = getCardTrans(0.10); pBtn.BorderSizePixel = 0; pBtn.Font = Enum.Font.GothamBold; pBtn.TextSize = 9
                    pBtn.TextColor3 = PALETTE.TextPrimary; pBtn.Text = "+ Button"; pBtn.ZIndex = 45; pBtn.Parent = card; Instance.new("UICorner", pBtn).CornerRadius = UDim.new(0, 4)
                    Instance.new("UIStroke", pBtn).Color = col1:Lerp(PALETTE.Border, 0.45)
                    pBtn.MouseButton1Click:Connect(function()
                        local idx = #localState.binds
                        table.insert(localState.binds, {
                            target = item.name, label = item.label or item.name,
                            x = math.clamp(0.88 - (idx % 2) * 0.13, 0.12, 0.90),
                            y = math.clamp(0.32 + math.floor(idx / 2) * 0.11, 0.16, 0.86),
                            hold = (item.hold == true) or (item.name == "Optifine Zoom")
                        })
                        rebuildButtons(); renderSheetPage()
                    end)
                else
                    local pBtn = Instance.new("TextButton"); pBtn.Size = UDim2.new(1, -14, 0, 20); pBtn.Position = UDim2.new(0, 7, 1, -25)
                    pBtn.BackgroundColor3 = PALETTE.BgElevated; pBtn.BackgroundTransparency = getCardTrans(0.10); pBtn.BorderSizePixel = 0; pBtn.Font = Enum.Font.GothamBold; pBtn.TextSize = 9.5
                    pBtn.TextColor3 = PALETTE.TextPrimary; pBtn.Text = "+ Add Button"; pBtn.ZIndex = 45; pBtn.Parent = card; Instance.new("UICorner", pBtn).CornerRadius = UDim.new(0, 4)
                    Instance.new("UIStroke", pBtn).Color = col1:Lerp(PALETTE.Border, 0.45)
                    pBtn.MouseButton1Click:Connect(function()
                        local idx = #localState.binds
                        table.insert(localState.binds, {
                            target = item.name, label = item.label or item.name,
                            x = math.clamp(0.88 - (idx % 2) * 0.13, 0.12, 0.90),
                            y = math.clamp(0.32 + math.floor(idx / 2) * 0.11, 0.16, 0.86),
                            hold = (item.hold == true) or (item.name == "Optifine Zoom")
                        })
                        rebuildButtons(); renderSheetPage()
                    end)
                end
            end
        end

    elseif localState.activeTab == "Style" then
        makeSectionHeader(pageScroll, "Button Geometry", localState.shape)

        local shapeGrid = Instance.new("Frame"); shapeGrid.Size = UDim2.new(1, 0, 0, 102); shapeGrid.BackgroundTransparency = 1; shapeGrid.ZIndex = 44; shapeGrid.Parent = pageScroll
        local sg = Instance.new("UIGridLayout", shapeGrid); sg.CellSize = UDim2.new(0.5, -4, 0, 46); sg.CellPadding = UDim2.new(0, 6, 0, 6)
        for _, sh in ipairs(BUTTON_SHAPES) do
            local sel = (localState.shape == sh)
            local b = Instance.new("TextButton")
            b.BackgroundColor3 = sel and (isGalaxy and Color3.fromRGB(22, 24, 36) or col1:Lerp(PALETTE.BgSurface, 0.72)) or PALETTE.BgSurface
            b.BackgroundTransparency = getCardTrans(sel and 0.08 or 0)
            b.BorderSizePixel = 0; b.Text = ""; b.AutoButtonColor = false; b.ZIndex = 45; b.Parent = shapeGrid
            Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
            Instance.new("UIStroke", b).Color = sel and col1 or PALETTE.BorderSoft

            local prevShape = Instance.new("Frame"); prevShape.BackgroundColor3 = sel and col1 or PALETTE.BgElevated; prevShape.BorderSizePixel = 0; prevShape.ZIndex = 46; prevShape.Parent = b
            if sh == "Circle" then
                prevShape.Size = UDim2.fromOffset(18, 18); prevShape.Position = UDim2.new(0, 12, 0.5, -9)
                Instance.new("UICorner", prevShape).CornerRadius = UDim.new(1, 0)
            elseif sh == "Square Card" then
                prevShape.Size = UDim2.fromOffset(20, 18); prevShape.Position = UDim2.new(0, 11, 0.5, -9)
                Instance.new("UICorner", prevShape).CornerRadius = UDim.new(0, 4)
            elseif sh == "Sharp Edge" then
                prevShape.Size = UDim2.fromOffset(22, 14); prevShape.Position = UDim2.new(0, 10, 0.5, -7)
                Instance.new("UICorner", prevShape).CornerRadius = UDim.new(0, 2)
                local lh = Instance.new("Frame"); lh.Size = UDim2.fromOffset(6, 1); lh.AnchorPoint = Vector2.new(1, 1); lh.Position = UDim2.new(1, 0, 1, 0); lh.BackgroundColor3 = Color3.fromRGB(255, 255, 255); lh.BorderSizePixel = 0; lh.ZIndex = 47; lh.Parent = prevShape
                local lv = Instance.new("Frame"); lv.Size = UDim2.fromOffset(1, 6); lv.AnchorPoint = Vector2.new(1, 1); lv.Position = UDim2.new(1, 0, 1, 0); lv.BackgroundColor3 = Color3.fromRGB(255, 255, 255); lv.BorderSizePixel = 0; lv.ZIndex = 47; lv.Parent = prevShape
            else
                prevShape.Size = UDim2.fromOffset(24, 13); prevShape.Position = UDim2.new(0, 10, 0.5, -6.5)
                Instance.new("UICorner", prevShape).CornerRadius = UDim.new(1, 0)
            end
            Instance.new("UIStroke", prevShape).Color = sel and Color3.fromRGB(255, 255, 255) or PALETTE.Border

            local slbl = Instance.new("TextLabel"); slbl.Size = UDim2.new(1, -66, 1, 0); slbl.Position = UDim2.new(0, 40, 0, 0)
            slbl.BackgroundTransparency = 1; slbl.Font = Enum.Font.GothamBold; slbl.TextSize = 10.5
            slbl.TextColor3 = sel and PALETTE.TextPrimary or PALETTE.TextSecondary; slbl.TextXAlignment = Enum.TextXAlignment.Left; slbl.Text = sh; slbl.ZIndex = 46; slbl.Parent = b

            if sel then
                local chk = Instance.new("ImageLabel"); chk.Size = UDim2.fromOffset(13, 13); chk.Position = UDim2.new(1, -21, 0.5, -6.5)
                chk.BackgroundTransparency = 1; chk.Image = LUCIDE.check; chk.ImageColor3 = col1; chk.ZIndex = 46; chk.Parent = b
            end

            b.MouseButton1Click:Connect(function() localState.shape = sh; syncLiveWasorFromTest(); rebuildButtons(); renderSheetPage() end)
        end

        makeSectionHeader(pageScroll, "Size & Visibility")

        local function makeStepper(lblStr, valStr, ratio, onM, onP)
            local c = makeCard(pageScroll, 48)
            local l = Instance.new("TextLabel"); l.Size = UDim2.new(1, -138, 0, 22); l.Position = UDim2.new(0, 12, 0, 5); l.BackgroundTransparency = 1
            l.Font = Enum.Font.GothamBold; l.TextSize = 10.5; l.TextColor3 = PALETTE.TextPrimary; l.TextXAlignment = Enum.TextXAlignment.Left; l.Text = lblStr .. ":  " .. valStr; l.ZIndex = 45; l.Parent = c

            local trackBar = Instance.new("Frame"); trackBar.Size = UDim2.new(1, -142, 0, 4); trackBar.Position = UDim2.new(0, 12, 1, -12)
            trackBar.BackgroundColor3 = PALETTE.BgElevated; trackBar.BorderSizePixel = 0; trackBar.ZIndex = 45; trackBar.Parent = c; Instance.new("UICorner", trackBar).CornerRadius = UDim.new(1, 0)
            local fill = Instance.new("Frame"); fill.Size = UDim2.fromScale(math.clamp(ratio, 0.04, 1), 1); fill.BackgroundColor3 = col1; fill.BorderSizePixel = 0; fill.ZIndex = 46; fill.Parent = trackBar; Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)

            local bm = Instance.new("TextButton"); bm.Size = UDim2.fromOffset(42, 28); bm.Position = UDim2.new(1, -96, 0.5, -14); bm.BackgroundColor3 = PALETTE.BgElevated
            bm.BorderSizePixel = 0; bm.Font = Enum.Font.GothamBold; bm.TextSize = 13; bm.TextColor3 = PALETTE.TextPrimary; bm.Text = "-"; bm.ZIndex = 45; bm.Parent = c
            Instance.new("UICorner", bm).CornerRadius = UDim.new(0, 5); Instance.new("UIStroke", bm).Color = PALETTE.Border
            bm.MouseButton1Click:Connect(onM)

            local bp = Instance.new("TextButton"); bp.Size = UDim2.fromOffset(42, 28); bp.Position = UDim2.new(1, -48, 0.5, -14); bp.BackgroundColor3 = PALETTE.BgElevated
            bp.BorderSizePixel = 0; bp.Font = Enum.Font.GothamBold; bp.TextSize = 13; bp.TextColor3 = PALETTE.TextPrimary; bp.Text = "+"; bp.ZIndex = 45; bp.Parent = c
            Instance.new("UICorner", bp).CornerRadius = UDim.new(0, 5); Instance.new("UIStroke", bp).Color = col1:Lerp(PALETTE.Border, 0.4)
            bp.MouseButton1Click:Connect(onP)
        end

        makeStepper("Button Scale", math.round(localState.scale * 100) .. "%", (localState.scale - 0.65) / 1.10, function()
            localState.scale = math.clamp(math.round((localState.scale - 0.1) * 10) / 10, 0.65, 1.75); syncLiveWasorFromTest(); rebuildButtons(); renderSheetPage()
        end, function()
            localState.scale = math.clamp(math.round((localState.scale + 0.1) * 10) / 10, 0.65, 1.75); syncLiveWasorFromTest(); rebuildButtons(); renderSheetPage()
        end)
        makeStepper("Opacity", math.round(localState.opacity * 100) .. "%", (localState.opacity - 0.30) / 0.70, function()
            localState.opacity = math.clamp(math.round((localState.opacity - 0.1) * 10) / 10, 0.30, 1.0); syncLiveWasorFromTest(); syncAll(); renderSheetPage()
        end, function()
            localState.opacity = math.clamp(math.round((localState.opacity + 0.1) * 10) / 10, 0.30, 1.0); syncLiveWasorFromTest(); syncAll(); renderSheetPage()
        end)
        makeStepper("Option Card Opacity", math.round(localState.optionOpacity * 100) .. "%", (localState.optionOpacity - 0.10) / 0.80, function()
            localState.optionOpacity = math.clamp(math.round((localState.optionOpacity - 0.08) * 100) / 100, 0.10, 0.90); syncLiveWasorFromTest(); renderSheetPage()
        end, function()
            localState.optionOpacity = math.clamp(math.round((localState.optionOpacity + 0.08) * 100) / 100, 0.10, 0.90); syncLiveWasorFromTest(); renderSheetPage()
        end)

    elseif localState.activeTab == "Themes" then
        local trCard = makeCard(pageScroll, 42)
        local trL = Instance.new("TextLabel"); trL.Size = UDim2.new(1, -172, 1, 0); trL.Position = UDim2.new(0, 12, 0, 0); trL.BackgroundTransparency = 1
        trL.Font = Enum.Font.GothamBold; trL.TextSize = 10.5; trL.TextColor3 = PALETTE.TextPrimary; trL.TextXAlignment = Enum.TextXAlignment.Left; trL.Text = "Transparency Style"; trL.ZIndex = 45; trL.Parent = trCard

        local glassActive = isGlass()
        local btnClassic = Instance.new("TextButton"); btnClassic.Size = UDim2.fromOffset(72, 26); btnClassic.Position = UDim2.new(1, -154, 0.5, -13)
        btnClassic.BackgroundColor3 = (not glassActive) and (isGalaxy and Color3.fromRGB(24, 26, 38) or col1:Lerp(PALETTE.BgElevated, 0.6)) or PALETTE.BgElevated
        btnClassic.BorderSizePixel = 0; btnClassic.Font = Enum.Font.GothamBold; btnClassic.TextSize = 9.5
        btnClassic.TextColor3 = (not glassActive) and PALETTE.TextPrimary or PALETTE.TextSecondary; btnClassic.Text = "Carbon"; btnClassic.ZIndex = 45; btnClassic.Parent = trCard
        Instance.new("UICorner", btnClassic).CornerRadius = UDim.new(0, 5)
        Instance.new("UIStroke", btnClassic).Color = (not glassActive) and col1 or PALETTE.BorderSoft
        btnClassic.MouseButton1Click:Connect(function()
            localState.transparencyMode = "Classic"
            if hasLiveWasor() and _G.VoidHub.UI.applyTransparencyMode then _G.VoidHub.UI.applyTransparencyMode("Classic") end
            syncAll(); renderSheetPage()
        end)

        local btnGlass = Instance.new("TextButton"); btnGlass.Size = UDim2.fromOffset(72, 26); btnGlass.Position = UDim2.new(1, -78, 0.5, -13)
        btnGlass.BackgroundColor3 = glassActive and (isGalaxy and Color3.fromRGB(24, 26, 38) or col1:Lerp(PALETTE.BgElevated, 0.6)) or PALETTE.BgElevated
        btnGlass.BorderSizePixel = 0; btnGlass.Font = Enum.Font.GothamBold; btnGlass.TextSize = 9.5
        btnGlass.TextColor3 = glassActive and PALETTE.TextPrimary or PALETTE.TextSecondary; btnGlass.Text = "Glass"; btnGlass.ZIndex = 45; btnGlass.Parent = trCard
        Instance.new("UICorner", btnGlass).CornerRadius = UDim.new(0, 5)
        Instance.new("UIStroke", btnGlass).Color = glassActive and col1 or PALETTE.BorderSoft
        btnGlass.MouseButton1Click:Connect(function()
            localState.transparencyMode = "See-Through"
            if hasLiveWasor() and _G.VoidHub.UI.applyTransparencyMode then _G.VoidHub.UI.applyTransparencyMode("See-Through") end
            syncAll(); renderSheetPage()
        end)

        local _, _, curThemeNow = getThemeColors()
        makeSectionHeader(pageScroll, "WASOR Theme Presets", curThemeNow or "Galaxy")

        local thGrid = Instance.new("Frame"); thGrid.Size = UDim2.new(1, 0, 0, 0); thGrid.AutomaticSize = Enum.AutomaticSize.Y; thGrid.BackgroundTransparency = 1; thGrid.ZIndex = 44; thGrid.Parent = pageScroll
        local tg = Instance.new("UIGridLayout", thGrid); tg.CellSize = UDim2.new(0.333, -4, 0, 36); tg.CellPadding = UDim2.new(0, 5, 0, 5)
        for _, tName in ipairs(THEME_NAMES) do
            local _, _, curTheme = getThemeColors()
            local sel = (curTheme == tName)
            local pair = THEME_GRADIENTS[tName] or { col1, col1 }
            local sw1, sw2 = THEME_COLORS[tName] or pair[1], pair[2] or pair[1]

            local tb = Instance.new("TextButton")
            tb.BackgroundColor3 = sel and (isGalaxy and Color3.fromRGB(20, 22, 34) or sw1:Lerp(PALETTE.BgSurface, 0.78)) or PALETTE.BgSurface
            tb.BackgroundTransparency = getCardTrans(sel and 0.08 or 0)
            tb.BorderSizePixel = 0; tb.Text = ""; tb.AutoButtonColor = false; tb.ZIndex = 45; tb.Parent = thGrid
            Instance.new("UICorner", tb).CornerRadius = UDim.new(0, 6)
            Instance.new("UIStroke", tb).Color = sel and sw1 or PALETTE.BorderSoft

            local swatch = Instance.new("Frame"); swatch.Size = UDim2.fromOffset(16, 16); swatch.Position = UDim2.new(0, 8, 0.5, -8)
            swatch.BackgroundColor3 = (tName == "Galaxy") and Color3.fromRGB(25, 28, 46) or Color3.fromRGB(255, 255, 255); swatch.BorderSizePixel = 0; swatch.ZIndex = 46; swatch.Parent = tb
            Instance.new("UICorner", swatch).CornerRadius = UDim.new(1, 0)
            local sg = Instance.new("UIGradient", swatch); sg.Rotation = 35
            sg.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, sw1), ColorSequenceKeypoint.new(1, sw2) })
            if tName == "Galaxy" then Instance.new("UIStroke", swatch).Color = sw1 end

            local tn = Instance.new("TextLabel"); tn.Size = UDim2.new(1, -32, 1, 0); tn.Position = UDim2.new(0, 29, 0, 0)
            tn.BackgroundTransparency = 1; tn.Font = sel and Enum.Font.GothamBold or Enum.Font.GothamMedium; tn.TextSize = 10
            tn.TextColor3 = sel and PALETTE.TextPrimary or PALETTE.TextSecondary; tn.TextXAlignment = Enum.TextXAlignment.Left; tn.TextTruncate = Enum.TextTruncate.AtEnd
            tn.Text = tName; tn.ZIndex = 46; tn.Parent = tb

            tb.MouseButton1Click:Connect(function()
                localState.theme = tName
                if hasLiveWasor() and _G.VoidHub.UI.applyThemeColor then _G.VoidHub.UI.applyThemeColor(tName) end
                syncAll(); updateDockVisuals(); renderSheetPage()
            end)
        end
    end
end

local function setSheetOpen(open, tabName)
    if tabName then localState.activeTab = tabName end
    localState.sheetOpen = open
    updateDockVisuals()
    if open then
        renderSheetPage()
        sheetPanel.Visible = true
        sheetScale.Scale = 0.93
        TweenService:Create(sheetScale, TweenInfo.new(0.20, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Scale = 1.0 }):Play()
    else
        local tw = TweenService:Create(sheetScale, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 0.93 })
        tw:Play()
        tw.Completed:Connect(function() if not localState.sheetOpen and sheetPanel then sheetPanel.Visible = false end end)
    end
end

-- Compact Horizontally Centered Floating Pill Dock (NO AutomaticSize.X!)
dockBar = Instance.new("Frame")
dockBar.Name = "MobilePillDock"; dockBar.AnchorPoint = Vector2.new(0.5, 1); dockBar.Position = UDim2.new(0.5, 0, 1, computeDockBottomOffset())
dockBar.Size = UDim2.fromOffset(168, 44); dockBar.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
dockBar.BorderSizePixel = 0; dockBar.ClipsDescendants = true; dockBar.ZIndex = 60; dockBar.Parent = gui
Instance.new("UICorner", dockBar).CornerRadius = UDim.new(1, 0)
dockBgGrad = Instance.new("UIGradient", dockBar); dockBgGrad.Rotation = 15
dockStroke = Instance.new("UIStroke", dockBar); dockStroke.Color = PALETTE.Border; dockStroke.Thickness = 1
attachCarbon(dockBar, 60, 0.32, 0.50, 0)
attachGalaxyStars(dockBar, 14, 0.62, 61)

dockItemsHolder = Instance.new("Frame")
dockItemsHolder.Name = "DockItems"
dockItemsHolder.Size = UDim2.fromScale(1, 1)
dockItemsHolder.BackgroundTransparency = 1
dockItemsHolder.ZIndex = 62
dockItemsHolder.Parent = dockBar

local dockLay = Instance.new("UIListLayout", dockItemsHolder)
dockLay.FillDirection = Enum.FillDirection.Horizontal
dockLay.HorizontalAlignment = Enum.HorizontalAlignment.Center
dockLay.VerticalAlignment = Enum.VerticalAlignment.Center
dockLay.Padding = UDim.new(0, 5)

for _, td in ipairs({
    { id = "Home", icon = LUCIDE.home },
    { id = "Modules", icon = LUCIDE.Modules },
    { id = "Style", icon = LUCIDE.sliders },
    { id = "Themes", icon = LUCIDE.palette }
}) do
    local b = Instance.new("TextButton"); b.Size = UDim2.fromOffset(34, 32); b.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    b.BackgroundTransparency = 1; b.BorderSizePixel = 0; b.AutoButtonColor = false; b.Text = ""; b.ClipsDescendants = true; b.ZIndex = 63; b.Parent = dockItemsHolder
    Instance.new("UICorner", b).CornerRadius = UDim.new(1, 0)
    local bGrad = Instance.new("UIGradient", b); bGrad.Rotation = 15; bGrad.Enabled = false
    local bSt = Instance.new("UIStroke", b); bSt.Color = PALETTE.Border; bSt.Thickness = 1; bSt.Transparency = 1

    local ic = Instance.new("ImageLabel"); ic.Size = UDim2.fromOffset(16, 16); ic.Position = UDim2.new(0.5, -8, 0.5, -8)
    ic.BackgroundTransparency = 1; ic.Image = td.icon; ic.ImageColor3 = PALETTE.TextSecondary; ic.ScaleType = Enum.ScaleType.Fit; ic.ZIndex = 64; ic.Parent = b
    local lb = Instance.new("TextLabel"); lb.Size = UDim2.new(1, -33, 1, 0); lb.Position = UDim2.new(0, 30, 0, 0); lb.BackgroundTransparency = 1
    lb.Font = Enum.Font.GothamBold; lb.TextSize = 10.5; lb.TextColor3 = PALETTE.TextPrimary; lb.TextXAlignment = Enum.TextXAlignment.Left
    lb.Text = td.id; lb.Visible = false; lb.ZIndex = 64; lb.Parent = b

    table.insert(dockItems, { id = td.id, btn = b, icon = ic, lbl = lb, stroke = bSt, grad = bGrad })
    b.MouseButton1Click:Connect(function()
        if dockDragSuppressClick then dockDragSuppressClick = false; return end
        if localState.sheetOpen and localState.activeTab == td.id then setSheetOpen(false) else setSheetOpen(true, td.id) end
    end)
end

do
    local dDrag, dInp, dStartPos, dDragStart, dMoved = false, nil, UDim2.new(), Vector3.zero, false
    dockBar.InputBegan:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
            dDrag = true; dInp = inp; dStartPos = dockBar.Position; dDragStart = inp.Position; dMoved = false; dockDragSuppressClick = false
        end
    end)
    track(UserInputService.InputChanged:Connect(function(inp)
        if not dDrag then return end
        local same = (inp == dInp) or (dInp.UserInputType == Enum.UserInputType.MouseButton1 and inp.UserInputType == Enum.UserInputType.MouseMovement)
        if not same then return end
        local d = inp.Position - dDragStart
        if d.Magnitude >= 8 then
            dMoved = true; dockUserDragged = true; dockDragSuppressClick = true
            dockBar.Position = UDim2.new(dStartPos.X.Scale, dStartPos.X.Offset + d.X, dStartPos.Y.Scale, dStartPos.Y.Offset + d.Y)
            clampSheetToViewport(false, 8)
        end
    end))
    track(UserInputService.InputEnded:Connect(function(inp)
        if dDrag and (inp == dInp or inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch) then
            dDrag = false; dInp = nil
            clampSheetToViewport(true, 0)
            if dMoved then task.delay(0.05, function() dockDragSuppressClick = false end) end
        end
    end))
end

track(UserInputService.WindowFocusReleased:Connect(function()
    localState.flyUp = false; localState.flyDown = false; localState.sprintHold = false; optZoomHeld = false
    syncAll()
end))

closeSheetBtn.MouseButton1Click:Connect(function() setSheetOpen(false) end)
track(UserInputService.InputBegan:Connect(function(inp, gpe)
    if not gpe and inp.UserInputType == Enum.UserInputType.Keyboard and inp.KeyCode == Enum.KeyCode.F4 then
        setSheetOpen(not localState.sheetOpen)
    end
end))

unloadBtn.MouseButton1Click:Connect(function()
    stopStandaloneFly(); setStandaloneFullBright(false); setStandaloneESP(false)
    if optOrigSens ~= nil then UserInputService.MouseDeltaSensitivity = optOrigSens end
    for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
    conns = {}
    if gui and gui.Parent then gui:Destroy() end
end)

local cam = Workspace.CurrentCamera
if cam then
    track(cam:GetPropertyChangedSignal("ViewportSize"):Connect(function()
        rebuildButtons()
        clampSheetToViewport(false, 0)
    end))
end

task.spawn(function()
    local lastDockCheck = os.clock()
    while gui and gui.Parent do
        local now = tick()
        for _, s in ipairs(galaxyStars) do
            if s.frame and s.frame.Parent then
                s.y = s.y - s.speed
                if s.y < 0 then s.y = 1; s.x = math.random() end
                pcall(function()
                    s.frame.Position = UDim2.fromScale(s.x, s.y)
                    s.frame.BackgroundTransparency = 0.20 + 0.50 * math.abs(math.sin(now * s.twinkle + s.seed))
                end)
            end
        end
        if os.clock() - lastDockCheck >= 0.45 then
            lastDockCheck = os.clock()
            local curOff = computeDockBottomOffset()
            if lastMeasuredDockOffY ~= curOff and not dockUserDragged then
                clampSheetToViewport(false, 0)
            end
        end
        syncAll()
        task.wait(0.08)
    end
end)

clampSheetToViewport(false, 0)
rebuildButtons()
setSheetOpen(true, "Home")
