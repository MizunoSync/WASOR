local VH = _G.VoidHub
local Services = VH.Services
local State = VH.State
local S = State.S
local Utils = VH.Utils
local UI = VH.UI

local Players = Services.Players
local LP = Services.LP

local getHRP = Utils.getHRP
local notify = Utils.notify
local registerModule = UI.registerModule

local addToggleOption = UI.addToggleOption
local addSliderOption = UI.addSliderOption
local addButtonOption = UI.addButtonOption
local addInfoRowOption = UI.addInfoRowOption
local addCustomFrameOption = UI.addCustomFrameOption

local saveConfig = VH.Config.saveConfig

local teleportToCFrame = Utils.teleportToCFrame
local spectatePlayer = Utils.spectatePlayer
local resetCameraToSelf = Utils.resetCameraToSelf
local enableFreecam = Utils.enableFreecam
local disableFreecam = Utils.disableFreecam

local spectateStatsLabels = State.spectateStatsLabels

local pending
local function cancelPending()
    local job = pending
    pending = nil
    if job and job.thread then pcall(task.cancel, job.thread) end
end
Utils.registerCleanup("SpectateTeleport", cancelPending)

local function loadedRoot(char)
    if not char or not char:IsDescendantOf(workspace) then return end
    local root = char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso") or char.PrimaryPart
    if root and root:IsA("BasePart") and root:IsDescendantOf(char) then return root end
end

local function readPivot(char)
    if not char then return end
    local ok, cf = pcall(char.GetPivot, char)
    if ok and cf and cf.Position.Magnitude > 0.01 and cf.Position.Magnitude < math.huge then
        return cf
    end
end

local function requestTeleport(player, label, suffix)
    if pending and pending.target == player then return end
    cancelPending()
    local source = LP.Character
    if not source or not getHRP() then
        notify("Self root part not found!", Color3.fromRGB(218, 38, 38))
        return
    end
    local function move(cf)
        if player.Parent ~= Players or LP.Character ~= source or not getHRP() then return end
        local method = S.SpectateTPMethod or "Normal TP"
        if teleportToCFrame(cf + Vector3.new(0, 3, 0), method, S.SpectateTweenSpeed or 100) then
            local action = method == "Tween TP" and "Tweening to " or "Teleported to "
            notify(action .. label .. player.DisplayName .. (suffix or ""), Color3.fromRGB(50, 195, 75))
        end
    end
    local root = loadedRoot(player.Character)
    if root then return move(root.CFrame) end

    local job = {target = player}
    pending = job
    job.thread = task.defer(function()
        local deadline = os.clock() + 3
        local requested = false
        while pending == job do
            if not State.uiRunning or player.Parent ~= Players or LP.Character ~= source then
                pending = nil
                return
            end
            local char = player.Character
            local part = loadedRoot(char)
            if part then
                pending = nil
                return move(part.CFrame)
            end
            local remaining = deadline - os.clock()
            if remaining <= 0 then
                pending = nil
                local pivot = readPivot(char)
                if pivot and char:IsDescendantOf(workspace) and char:FindFirstChildWhichIsA("BasePart") then
                    return move(pivot)
                end
                notify("Target character not loaded", Color3.fromRGB(218, 38, 38))
                return
            end
            local pivot = not requested and workspace.StreamingEnabled and readPivot(char)
            if pivot then
                requested = true
                pcall(function()
                    LP:RequestStreamAroundAsync(pivot.Position, math.min(1, remaining))
                end)
            else
                task.wait(math.min(0.15, remaining))
            end
        end
    end)
end

registerModule("Player", "Spectate & Freecam", 160, 50, false, false, nil, function(drawer)
    local rName = addInfoRowOption(drawer, "Viewing Target Name", State.currentSpectateTarget and State.currentSpectateTarget.DisplayName or "--")
    local rHp = addInfoRowOption(drawer, "Target Health", "--")
    local rTeam = addInfoRowOption(drawer, "Target Team", "--")
    spectateStatsLabels.name = rName.Label
    spectateStatsLabels.hp = rHp.Label
    spectateStatsLabels.team = rTeam.Label

    local selector = addCustomFrameOption(drawer, 32)
    local buttons = {}
    local function selectMethod(method)
        S.SpectateTPMethod = method
        for name, button in pairs(buttons) do
            local active = name == method
            button.Text = (active and "[X] " or "[ ] ") .. name
            button.BackgroundColor3 = active and (State.currentThemeColor or Color3.fromRGB(141, 47, 196)) or Color3.fromRGB(45, 45, 54)
        end
    end

    local function addMethod(method, x)
        local button = Instance.new("TextButton")
        button.Name = method
        button.Size = UDim2.new(0.5, -6, 0, 26)
        button.Position = UDim2.new(x, x == 0 and 4 or 2, 0, 3)
        button.BorderSizePixel = 0
        button.Font = Enum.Font.GothamBold
        button.TextSize = 11
        button.TextColor3 = Color3.fromRGB(255, 255, 255)
        button.ZIndex = selector.ZIndex + 2
        button.Parent = selector
        Instance.new("UICorner", button).CornerRadius = UDim.new(0, 4)
        buttons[method] = button
        button.Activated:Connect(function()
            selectMethod(method)
            saveConfig()
        end)
    end

    addMethod("Normal TP", 0)
    addMethod("Tween TP", 0.5)
    selectMethod(S.SpectateTPMethod == "Tween TP" and "Tween TP" or "Normal TP")

    addSliderOption(drawer, "Tween TP Speed", 25, 300, S.SpectateTweenSpeed or 100, function(v)
        S.SpectateTweenSpeed = v
        saveConfig()
    end)

    local freecamToggle = addToggleOption(drawer, "Freecam Mode [Scriptable]", State.isFreecam or false, function(v)
        if v then
            enableFreecam()
        else
            disableFreecam()
        end
    end)
    UI.syncFreecamToggle = function(val)
        if freecamToggle and freecamToggle.Set then
            freecamToggle.Set(val == true)
        end
    end

    addSliderOption(drawer, "Freecam Speed", 10, 300, S.FreecamSpeed or 60, function(v)
        S.FreecamSpeed = v
        saveConfig()
    end)

    addButtonOption(drawer, "Teleport Character to Freecam", function()
        cancelPending()
        local hrp = getHRP()
        if hrp and Services.Camera then
            hrp.CFrame = Services.Camera.CFrame
            notify("Teleported character to camera position!", Color3.fromRGB(50, 195, 75))
        end
    end)

    addButtonOption(drawer, "Reset Camera to Character", function()
        cancelPending()
        resetCameraToSelf()
        notify("Camera reset to local character", Color3.fromRGB(50, 195, 75))
    end)

    addButtonOption(drawer, "Teleport to Nearest Player", function()
        cancelPending()
        local myHRP = getHRP()
        if not myHRP then notify("Self root part not found!", Color3.fromRGB(218, 38, 38)); return end
        local nearest, shortestDist = nil, math.huge
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= LP and p.Character then
                local target = loadedRoot(p.Character) or readPivot(p.Character)
                if target then
                    local dist = (target.Position - myHRP.Position).Magnitude
                    if dist < shortestDist then
                        shortestDist = dist
                        nearest = p
                    end
                end
            end
        end
        if nearest then
            requestTeleport(nearest, "nearest: ", string.format(" (%.1f studs)", shortestDist))
        else
            notify("No other players found nearby", Color3.fromRGB(218, 38, 38))
        end
    end)

    addButtonOption(drawer, "Teleport to Random Player", function()
        local ready, other = {}, {}
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= LP then table.insert(loadedRoot(p.Character) and ready or other, p) end
        end
        local list = #ready > 0 and ready or other
        if #list > 0 then
            requestTeleport(list[math.random(1, #list)], "random: ")
        else
            cancelPending()
            notify("No alternative player found to teleport to", Color3.fromRGB(218, 38, 38))
        end
    end)

    addToggleOption(drawer, "Auto Follow Target", S.FollowActive, function(v)
        S.FollowActive = v
        S.FollowTarget = State.currentSpectateTarget
        saveConfig()
    end)

    local frame = addCustomFrameOption(drawer, 240)

    local box = Instance.new("TextBox")
    box.Size = UDim2.new(1, -8, 0, 24)
    box.Position = UDim2.new(0, 4, 0, 2)
    box.BackgroundColor3 = Color3.fromRGB(24, 24, 28)
    box.BorderSizePixel = 0
    box.Font = Enum.Font.GothamMedium
    box.TextSize = 10
    box.TextColor3 = Color3.fromRGB(240, 240, 245)
    box.PlaceholderText = "Search player to view / teleport..."
    box.PlaceholderColor3 = Color3.fromRGB(120, 120, 130)
    box.Text = ""
    box.ClearTextOnFocus = false
    box.TextXAlignment = Enum.TextXAlignment.Left
    box.ZIndex = frame.ZIndex + 2
    box.Parent = frame
    Instance.new("UICorner", box).CornerRadius = UDim.new(0, 4)
    local bStroke = Instance.new("UIStroke")
    bStroke.Color = Color3.fromRGB(38, 38, 46)
    bStroke.Thickness = 1
    bStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    bStroke.Parent = box
    local bPad = Instance.new("UIPadding", box)
    bPad.PaddingLeft = UDim.new(0, 8)
    bPad.PaddingRight = UDim.new(0, 8)

    local scroll = Instance.new("ScrollingFrame")
    scroll.Size = UDim2.new(1, -8, 1, -30)
    scroll.Position = UDim2.new(0, 4, 0, 28)
    scroll.BackgroundTransparency = 1
    scroll.BorderSizePixel = 0
    scroll.ScrollBarThickness = 3
    scroll.ScrollBarImageColor3 = Color3.fromRGB(60, 60, 70)
    scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
    scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
    scroll.ClipsDescendants = true
    scroll.ScrollingDirection = Enum.ScrollingDirection.Y
    scroll.Parent = frame

    local layout = Instance.new("UIListLayout")
    layout.Padding = UDim.new(0, 4)
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Parent = scroll

    local function renderPlayers()
        for _, child in ipairs(scroll:GetChildren()) do
            if child:IsA("Frame") then child:Destroy() end
        end

        local filter = box.Text:lower()
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= LP then
                local formatted = p.DisplayName .. " @" .. p.Name
                if filter == "" or formatted:lower():find(filter, 1, true) then
                    local isViewing = (State.currentSpectateTarget == p)

                    local card = Instance.new("Frame")
                    card.Size = UDim2.new(1, -2, 0, 36)
                    card.BackgroundColor3 = isViewing and Color3.fromRGB(36, 36, 48) or Color3.fromRGB(24, 24, 28)
                    card.BorderSizePixel = 0
                    card.Parent = scroll
                    Instance.new("UICorner", card).CornerRadius = UDim.new(0, 4)

                    local cStroke = Instance.new("UIStroke")
                    cStroke.Color = isViewing and (State.currentThemeColor or Color3.fromRGB(141, 47, 196)) or Color3.fromRGB(38, 38, 46)
                    cStroke.Thickness = 1
                    cStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
                    cStroke.Parent = card

                    local pThumb = Instance.new("ImageLabel")
                    pThumb.Size = UDim2.new(0, 28, 0, 28)
                    pThumb.Position = UDim2.new(0, 4, 0.5, -14)
                    pThumb.BackgroundColor3 = Color3.fromRGB(16, 16, 20)
                    pThumb.BorderSizePixel = 0
                    pThumb.Image = "rbxthumb://type=AvatarHeadShot&id=" .. tostring(p.UserId) .. "&w=150&h=150"
                    pThumb.ScaleType = Enum.ScaleType.Fit
                    pThumb.Parent = card
                    Instance.new("UICorner", pThumb).CornerRadius = UDim.new(0, 4)

                    local info = Instance.new("Frame")
                    info.Size = UDim2.new(1, -140, 1, 0)
                    info.Position = UDim2.new(0, 36, 0, 0)
                    info.BackgroundTransparency = 1
                    info.BorderSizePixel = 0
                    info.Parent = card

                    local nameL = Instance.new("TextLabel")
                    nameL.Size = UDim2.new(1, 0, 0, 14)
                    nameL.Position = UDim2.new(0, 0, 0, 4)
                    nameL.BackgroundTransparency = 1
                    nameL.Font = Enum.Font.GothamBold
                    nameL.TextSize = 10
                    nameL.TextColor3 = Color3.fromRGB(240, 240, 245)
                    nameL.TextXAlignment = Enum.TextXAlignment.Left
                    nameL.TextTruncate = Enum.TextTruncate.AtEnd
                    nameL.Text = p.DisplayName
                    nameL.Parent = info

                    local userL = Instance.new("TextLabel")
                    userL.Size = UDim2.new(1, 0, 0, 12)
                    userL.Position = UDim2.new(0, 0, 0, 18)
                    userL.BackgroundTransparency = 1
                    userL.Font = Enum.Font.Gotham
                    userL.TextSize = 8
                    userL.TextColor3 = isViewing and (State.currentThemeColor or Color3.fromRGB(141, 47, 196)) or Color3.fromRGB(150, 150, 160)
                    userL.TextXAlignment = Enum.TextXAlignment.Left
                    userL.TextTruncate = Enum.TextTruncate.AtEnd
                    userL.Text = "@" .. p.Name
                    userL.Parent = info

                    local tp = Instance.new("TextButton")
                    tp.Size = UDim2.new(0, 32, 0, 22)
                    tp.Position = UDim2.new(1, -88, 0.5, -11)
                    tp.BackgroundColor3 = Color3.fromRGB(46, 204, 113)
                    tp.BorderSizePixel = 0
                    tp.Font = Enum.Font.GothamBold
                    tp.TextSize = 9
                    tp.TextColor3 = Color3.fromRGB(255, 255, 255)
                    tp.Text = "TP"
                    tp.Parent = card
                    Instance.new("UICorner", tp).CornerRadius = UDim.new(0, 4)

                    tp.Activated:Connect(function()
                        requestTeleport(p, "")
                    end)

                    local view = Instance.new("TextButton")
                    view.Size = UDim2.new(0, 50, 0, 22)
                    view.Position = UDim2.new(1, -52, 0.5, -11)
                    view.BackgroundColor3 = isViewing and Color3.fromRGB(218, 38, 38) or Color3.fromRGB(45, 45, 54)
                    view.BorderSizePixel = 0
                    view.Font = Enum.Font.GothamBold
                    view.TextSize = 9
                    view.TextColor3 = Color3.fromRGB(255, 255, 255)
                    view.Text = isViewing and "UNVIEW" or "VIEW"
                    view.Parent = card
                    Instance.new("UICorner", view).CornerRadius = UDim.new(0, 4)

                    view.Activated:Connect(function()
                        if State.currentSpectateTarget == p then
                            spectatePlayer(nil)
                        else
                            spectatePlayer(p)
                        end
                        renderPlayers()
                    end)
                end
            end
        end
    end

    UI.refreshSpectateSelector = renderPlayers
    local revision = 0
    box:GetPropertyChangedSignal("Text"):Connect(function()
        revision = revision + 1
        local current = revision
        task.delay(0.12, function()
            if current == revision and box.Parent then renderPlayers() end
        end)
    end)

    local addedCon = Players.PlayerAdded:Connect(renderPlayers)
    local removedCon = Players.PlayerRemoving:Connect(function(p)
        if pending and pending.target == p then cancelPending() end
        if State.currentSpectateTarget == p then
            spectatePlayer(nil)
        end
        renderPlayers()
    end)

    box.Destroying:Connect(function()
        cancelPending()
        addedCon:Disconnect(); removedCon:Disconnect()
        if UI.refreshSpectateSelector == renderPlayers then UI.refreshSpectateSelector = nil end
    end)
    table.insert(S.Connections, addedCon)
    table.insert(S.Connections, removedCon)
    renderPlayers()
end, true, 340, 480)