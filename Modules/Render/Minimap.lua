local VH = _G.VoidHub
local State = VH.State
local S = State.S
local Utils = VH.Utils
local UI = VH.UI

local notify = Utils.notify
local registerModule = UI.registerModule
local addKeybindOption = UI.addKeybindOption
local saveConfig = VH.Config.saveConfig

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local localPlayer = Players.LocalPlayer

local CONFIG = {
    SizeSmall = UDim2.new(0, 260, 0, 260),
    SizeLarge = UDim2.new(0, 480, 0, 480),
    SizeFull = UDim2.new(0, 850, 0, 850),

    PosNormal = UDim2.new(1, -30, 0, 30),
    PosFull = UDim2.new(0.5, 0, 0.5, 0),

    MinZoomScale = 40,
    MaxZoomScale = 1200,
    ZoomIncrement = 30,

    UI_BackgroundColor = Color3.fromRGB(18, 20, 26),
    UI_StrokeColor = Color3.fromRGB(55, 60, 75),
    UI_ZIndex_Map = 1,
    UI_ZIndex_Controls = 100,

    ScanFolder = Workspace,
}

local currentMapState = "Small"
local mapPerspectiveMode = "2D"
local targetScale = 180
local actualLerpedScale = 180
local orbitAngleX = 0
local orbitAngleY = 45
local isDraggingAxis = false

local mapFrame = nil
local viewport = nil
local mapWorld = nil
local entitiesFolder = nil
local mapCamera = nil
local nameLabel = nil
local controlFrame = nil
local toggleBtn = nil
local maxBtn = nil
local perspectiveBtn = nil

local activeCharacterClones = {}
local minimapInitialized = false
local mapGui
local session, connections, mirrors = 0, {}, {}
local function watch(signal, fn)
    local token = session
    local conn = signal:Connect(function(...)
        if token == session then fn(...) end
    end)
    connections[conn] = true
    return conn
end

local function stopMap()
    session = session + 1
    minimapInitialized, isDraggingAxis = false, false
    for conn in pairs(connections) do conn:Disconnect() end
    table.clear(connections)
    table.clear(mirrors)
    for _, entry in pairs(activeCharacterClones) do entry.model:Destroy() end
    table.clear(activeCharacterClones)
    if mapFrame then mapFrame:Destroy() end
    if mapGui then mapGui:Destroy() end
    mapGui = nil
    mapFrame, viewport, mapWorld, entitiesFolder = nil, nil, nil, nil
end
Utils.registerCleanup("Minimap", stopMap)

local materialColors = {
    [Enum.Material.Grass] = Color3.fromRGB(75, 145, 90),
    [Enum.Material.Sand] = Color3.fromRGB(225, 195, 150),
    [Enum.Material.Concrete] = Color3.fromRGB(140, 140, 145),
    [Enum.Material.Rock] = Color3.fromRGB(115, 105, 100),
    [Enum.Material.Asphalt] = Color3.fromRGB(55, 55, 65),
    [Enum.Material.Water] = Color3.fromRGB(50, 130, 210),
}

local function deepSanitizeAndClone(object)
    if object:IsA("BasePart") then
        if object.Transparency >= 1 or object.Name == "Terrain" then return end
        if object:FindFirstAncestorOfClass("Accessory") or object:FindFirstAncestorOfClass("Tool")
            or object:FindFirstAncestorOfClass("Camera") then return end
        if object:IsDescendantOf(Workspace) and object:FindFirstAncestorOfClass("Model") and Players:GetPlayerFromCharacter(object:FindFirstAncestorOfClass("Model")) then return end

        if not object.Archivable or mirrors[object] then return end
        local shadowCopy = object:Clone()
        if not shadowCopy then return end
        mirrors[object] = shadowCopy
        shadowCopy:ClearAllChildren()
        shadowCopy.LocalTransparencyModifier = 0
        shadowCopy.Anchored = true
        shadowCopy.CanCollide = false
        shadowCopy.CanTouch = false
        shadowCopy.CanQuery = false
        shadowCopy.CastShadow = false

        if not object:IsA("MeshPart") and not object:IsA("UnionOperation") then
            shadowCopy.Material = Enum.Material.SmoothPlastic
            shadowCopy.Color = materialColors[object.Material] or object.Color
        end

        shadowCopy.Parent = mapWorld


    elseif object:IsA("Model") or object:IsA("Folder") or object == CONFIG.ScanFolder then
        for _, node in ipairs(object:GetChildren()) do
            deepSanitizeAndClone(node)
        end
    end
end

local function removeAvatar(player)
    local entry = activeCharacterClones[player]
    if entry then entry.model:Destroy(); activeCharacterClones[player] = nil end
end

local function cleanAndMirrorCharacter(player, character)
    removeAvatar(player)
    local wasArchivable = character.Archivable
    character.Archivable = true
    local ok, charClone = pcall(function() return character:Clone() end)
    character.Archivable = wasArchivable
    if not ok or not charClone then return end
    local pose = {}
    Utils.linkAvatarParts(character, charClone, pose)
    charClone.Name = "RenderEntity_" .. player.Name

    for _, desc in ipairs(charClone:GetDescendants()) do
        if desc:IsA("LocalScript") or desc:IsA("Script") or desc:IsA("Sound") then
            desc:Destroy()
        elseif desc:IsA("BasePart") then
            desc.Anchored = true
            desc.CanCollide = false
            desc.CanTouch = false
            desc.CanQuery = false
        end
    end

    charClone.Parent = entitiesFolder
    activeCharacterClones[player] = {model = charClone, pose = pose, character = character}
end

local function syncAvatar(entry, root, focus, scale, isLocal)
    local model = entry.model
    local distance = root and (root.Position - focus).Magnitude
    if not distance or (not isLocal and distance > scale * 1.5 + 40) then
        if model.Parent then model.Parent = nil end
        return
    end
    if not model.Parent then model.Parent = entitiesFolder end
    if not isLocal and distance > 140 then
        local pivot = model:FindFirstChild("HumanoidRootPart")
        if pivot then model:PivotTo(root.CFrame * pivot.CFrame:ToObjectSpace(model:GetPivot())) end
        return
    end
    for part, copy in pairs(entry.pose) do
        if part.Parent and copy.Parent then
            if copy.CFrame ~= part.CFrame then copy.CFrame = part.CFrame end
            if copy.Transparency ~= part.Transparency then copy.Transparency = part.Transparency end
        else
            entry.pose[part] = nil
        end
    end
end

local function updateLayoutVisuals(keepZoom)
    local previousScale = targetScale
    local targetSize, targetPos, targetAnchor
    if currentMapState == "Small" then
        targetSize = CONFIG.SizeSmall; targetPos = CONFIG.PosNormal; targetAnchor = Vector2.new(1, 0); targetScale = 180
        toggleBtn.Text = "[+]"; maxBtn.Text = "[M]"
    elseif currentMapState == "Large" then
        targetSize = CONFIG.SizeLarge; targetPos = CONFIG.PosNormal; targetAnchor = Vector2.new(1, 0); targetScale = 360
        toggleBtn.Text = "[-]"; maxBtn.Text = "[M]"
    elseif currentMapState == "Full" then
        targetSize = CONFIG.SizeFull; targetPos = CONFIG.PosFull; targetAnchor = Vector2.new(0.5, 0.5); targetScale = 800
        toggleBtn.Text = "[+]"; maxBtn.Text = "[X]"
    end

    if keepZoom then targetScale = previousScale end
    if not mapFrame then return end
    local camera = Workspace.CurrentCamera
    if camera then
        local size = camera.ViewportSize
        local side = math.max(80, math.min(targetSize.X.Offset, size.X - (currentMapState == "Full" and 136 or 104), size.Y - 60))
        targetSize = UDim2.fromOffset(side, side)
        local height = math.clamp(math.floor((size.Y - 76) / 5), 20, 36)
        for _, button in ipairs(controlFrame:GetChildren()) do
            if button:IsA("TextButton") then button.Size = UDim2.fromOffset(44, height) end
        end
    end
    UI.Design.motion(mapFrame, 0.2, {Size = targetSize, Position = targetPos, AnchorPoint = targetAnchor})
end

local function styleButton(btn, text, order)
    btn.Size = UDim2.new(0, 44, 0, 36)
    btn.BackgroundColor3 = Color3.fromRGB(32, 36, 48)
    btn.TextColor3 = Color3.fromRGB(240, 245, 255)
    btn.Text = text
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = 13
    btn.LayoutOrder = order
    btn.ZIndex = CONFIG.UI_ZIndex_Controls
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 4)
    local line = Instance.new("UIStroke", btn)
    line.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    line.Color = UI.PALETTE.Border
    btn.AutoButtonColor = false
    UI.Design.button(btn, btn.BackgroundColor3, UI.PALETTE.BgHover)
    btn.Parent = controlFrame
end

local function initMinimap()
    if minimapInitialized then return end
    minimapInitialized = true

    local token = session
    local playerGui = localPlayer:WaitForChild("PlayerGui", 10)
    if session ~= token then return end
    if not playerGui then minimapInitialized = false; return end
    local parentGui = Instance.new("ScreenGui", playerGui)
    mapGui = parentGui
    parentGui.Name = "WASOR_MinimapGui"
    parentGui.ResetOnSpawn = false

    mapFrame = Instance.new("Frame")
    mapFrame.Name = "MinimapContainer"
    mapFrame.Size = CONFIG.SizeSmall
    mapFrame.Position = CONFIG.PosNormal
    mapFrame.AnchorPoint = Vector2.new(1, 0)
    mapFrame.BackgroundColor3 = CONFIG.UI_BackgroundColor
    mapFrame.BorderSizePixel = 0
    mapFrame.Visible = false
    mapFrame.Parent = parentGui

    Instance.new("UICorner", mapFrame).CornerRadius = UDim.new(0, 6)
    local mainStroke = Instance.new("UIStroke", mapFrame); mainStroke.Color = CONFIG.UI_StrokeColor; mainStroke.Thickness = 1

    viewport = Instance.new("ViewportFrame")
    viewport.Size = UDim2.new(1, -12, 1, -12)
    viewport.Position = UDim2.new(0, 6, 0, 6)
    viewport.BackgroundTransparency = 1
    viewport.BorderSizePixel = 0
    viewport.ClipsDescendants = true
    viewport.ZIndex = CONFIG.UI_ZIndex_Map
    viewport.Parent = mapFrame
    Instance.new("UICorner", viewport).CornerRadius = UDim.new(0, 4)

    mapWorld = Instance.new("Folder", viewport)
    mapWorld.Name = "MapWorld"

    entitiesFolder = Instance.new("Folder", viewport)
    entitiesFolder.Name = "RenderedEntities"

    mapCamera = Instance.new("Camera")
    mapCamera.CameraType = Enum.CameraType.Scriptable
    mapCamera.FieldOfView = 50
    viewport.CurrentCamera = mapCamera
    mapCamera.Parent = mapWorld

    nameLabel = Instance.new("TextLabel")
    nameLabel.Size = UDim2.new(1, -20, 0, 30)
    nameLabel.Position = UDim2.new(0, 16, 1, -40)
    nameLabel.BackgroundTransparency = 1
    nameLabel.TextColor3 = Color3.fromRGB(255, 235, 60)
    nameLabel.TextXAlignment = Enum.TextXAlignment.Left
    nameLabel.Font = Enum.Font.GothamMedium
    nameLabel.TextSize = 14
    nameLabel.TextStrokeTransparency = 0.5
    nameLabel.Text = localPlayer.DisplayName or localPlayer.Name
    nameLabel.ZIndex = CONFIG.UI_ZIndex_Controls
    nameLabel.Parent = mapFrame

    controlFrame = Instance.new("Frame")
    controlFrame.Size = UDim2.new(0, 50, 0, 200)
    controlFrame.Position = UDim2.new(0, -65, 0, 0)
    controlFrame.BackgroundTransparency = 1
    controlFrame.Parent = mapFrame

    local controlLayout = Instance.new("UIListLayout", controlFrame)
    controlLayout.Padding = UDim.new(0, 4)
    controlLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center

    toggleBtn = Instance.new("TextButton"); styleButton(toggleBtn, "[+]", 1)
    maxBtn = Instance.new("TextButton"); styleButton(maxBtn, "[M]", 2)
    perspectiveBtn = Instance.new("TextButton"); styleButton(perspectiveBtn, mapPerspectiveMode, 3)
    local function zoom(direction)
        targetScale = math.clamp(targetScale + direction * CONFIG.ZoomIncrement, CONFIG.MinZoomScale, CONFIG.MaxZoomScale)
    end
    local closer, farther = Instance.new("TextButton"), Instance.new("TextButton")
    styleButton(closer, "+", 4)
    styleButton(farther, "-", 5)
    closer.Activated:Connect(function() zoom(-1) end)
    farther.Activated:Connect(function() zoom(1) end)

    local resize
    local function watchCamera(initial)
        if resize then resize:Disconnect(); connections[resize] = nil; resize = nil end
        if Workspace.CurrentCamera then
            resize = watch(Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"), function() updateLayoutVisuals(true) end)
            if not initial then updateLayoutVisuals(true) end
        end
    end
    watch(Workspace:GetPropertyChangedSignal("CurrentCamera"), watchCamera)
    updateLayoutVisuals()
    watchCamera(true)
    watch(CONFIG.ScanFolder.DescendantRemoving, function(obj)
        if mirrors[obj] then mirrors[obj]:Destroy(); mirrors[obj] = nil end
    end)
    watch(CONFIG.ScanFolder.DescendantAdded, function(obj)
        if obj:IsA("BasePart") then deepSanitizeAndClone(obj) end
    end)
    Utils.visitScene(CONFIG.ScanFolder, function()
        return session == token and State.uiRunning and S.MinimapActive
    end, function(obj)
        if obj:IsA("Camera") or obj:IsA("Accessory") or obj:IsA("Tool") then return false end
        if obj:IsA("BasePart") then deepSanitizeAndClone(obj) end
    end)

    toggleBtn.Activated:Connect(function()
        currentMapState = (currentMapState == "Large") and "Small" or "Large"
        updateLayoutVisuals()
    end)

    maxBtn.Activated:Connect(function()
        currentMapState = (currentMapState == "Full") and "Small" or "Full"
        updateLayoutVisuals()
    end)

    perspectiveBtn.Activated:Connect(function()
        mapPerspectiveMode = (mapPerspectiveMode == "2D") and "3D" or "2D"
        perspectiveBtn.Text = mapPerspectiveMode
        orbitAngleX = 0
    end)

    viewport.InputChanged:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseWheel then
            zoom(input.Position.Z > 0 and -1 or 1)
        elseif isDraggingAxis and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            if mapPerspectiveMode == "3D" then
                orbitAngleX = orbitAngleX - (input.Delta.X * 0.4)
                orbitAngleY = math.clamp(orbitAngleY + (input.Delta.Y * 0.4), 10, 80)
            end
        end
    end)

    viewport.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton2 or input.UserInputType == Enum.UserInputType.Touch then
            isDraggingAxis = true
        end
    end)

    watch(UserInputService.InputEnded, function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton2 or input.UserInputType == Enum.UserInputType.Touch then
            isDraggingAxis = false
        end
    end)

    local watchers = {}
    local function onPlayerAdded(player)
        if watchers[player] then return end
        local function refresh(char)
            if char and char == player.Character and player.Parent then cleanAndMirrorCharacter(player, char) end
        end
        watchers[player] = {
            watch(player.CharacterRemoving, function() removeAvatar(player) end),
            watch(player.CharacterAdded, refresh),
            watch(player.CharacterAppearanceLoaded, refresh),
        }
        refresh(player.Character)
    end

    watch(Players.PlayerAdded, onPlayerAdded)
    watch(Players.PlayerRemoving, function(player)
        for _, conn in ipairs(watchers[player] or {}) do
            conn:Disconnect()
            connections[conn] = nil
        end
        watchers[player] = nil
        removeAvatar(player)
    end)
    for _, p in ipairs(Players:GetPlayers()) do onPlayerAdded(p) end

    local remoteElapsed = 0
    local elapsed, budget = 0, 0
    watch(RunService.RenderStepped, function(deltaTime)
        if not S.MinimapActive or not mapFrame or not mapFrame.Visible then return end
        elapsed += deltaTime
        budget += deltaTime
        local interval = 1 / math.clamp(tonumber(S.MinimapFPS) or 60, 15, 60)
        if budget + 0.000001 < interval then return end
        budget = math.clamp(budget - interval, 0, interval)
        deltaTime = elapsed
        elapsed = 0

        local localCharacter = localPlayer.Character
        local localRootPart = localCharacter and localCharacter:FindFirstChild("HumanoidRootPart")
        if not localRootPart then return end

        local currentFocusPosition = localRootPart.Position
        local mainCamera = Workspace.CurrentCamera
        if not mainCamera then return end

        actualLerpedScale = actualLerpedScale + (targetScale - actualLerpedScale) * (S.UIAnimations == false and 1 or 1 - math.exp(-12 * deltaTime))

        if mapPerspectiveMode == "2D" then
            local cameraHeight = (actualLerpedScale / 2) / math.tan(math.rad(mapCamera.FieldOfView / 2))
            mapCamera.CFrame = CFrame.new(currentFocusPosition + Vector3.new(0, cameraHeight, 0)) * CFrame.Angles(-math.pi / 2, 0, 0)
        else
            local _, mainCamYaw, _ = mainCamera.CFrame:ToOrientation()
            local combinedYaw = mainCamYaw + math.rad(orbitAngleX)
            local radY = math.rad(orbitAngleY)
            local cameraDistance = (actualLerpedScale / 1.6)

            local offsetVector = Vector3.new(
                cameraDistance * math.cos(radY) * math.sin(combinedYaw),
                cameraDistance * math.sin(radY),
                cameraDistance * math.cos(radY) * math.cos(combinedYaw)
            )

            mapCamera.CFrame = CFrame.new(currentFocusPosition + offsetVector, currentFocusPosition)
        end

        local own = activeCharacterClones[localPlayer]
        if own then syncAvatar(own, localRootPart, currentFocusPosition, actualLerpedScale, true) end
        remoteElapsed += deltaTime
        if remoteElapsed < 1 / 20 then return end
        remoteElapsed %= 1 / 20
        for player, entry in pairs(activeCharacterClones) do
            if player ~= localPlayer then
                local char = player.Character
                local hum = char and char:FindFirstChildOfClass("Humanoid")
                local root = char == entry.character and hum and hum.Health > 0 and char:FindFirstChild("HumanoidRootPart")
                syncAvatar(entry, root, currentFocusPosition, actualLerpedScale, false)
            end
        end
    end)
end

registerModule("Render", "Minimap", 440, 50, true, S.MinimapActive, function(v)
    S.MinimapActive = v
    saveConfig()
    if v then
        initMinimap()
        if mapFrame then mapFrame.Visible = true end
    else
        stopMap()
    end
end, function(drawer)
    UI.addSliderOption(drawer, "Refresh limit (FPS)", 15, 60, S.MinimapFPS or 60, function(v)
        S.MinimapFPS = v
        saveConfig()
    end)
    addKeybindOption(drawer, "Minimap Bind", S.MinimapKey or Enum.KeyCode.Unknown, function(k) S.MinimapKey = k; saveConfig() end)
end, false)
