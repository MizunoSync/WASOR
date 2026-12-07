local VH = _G.VoidHub
local Utils = {}

local Services = VH.Services
local State = VH.State

Utils.getChar = function() return Services.LP.Character end
Utils.getHRP = function() local c = Utils.getChar(); return c and (c:FindFirstChild("HumanoidRootPart") or c:FindFirstChild("Torso") or c.PrimaryPart) end
Utils.getHum = function() local c = Utils.getChar(); return c and c:FindFirstChildOfClass("Humanoid") end

Utils.restoreCharacterCollisions = function(char)
    char = char or Utils.getChar()
    if not char then return end
    for _, part in ipairs(char:GetDescendants()) do
        if part:IsA("BasePart") then
            if part.Name == "HumanoidRootPart" then
                part.CanCollide = false
            elseif not part:IsA("Accessory") and not part:FindFirstAncestorOfClass("Accessory") and not part:FindFirstAncestorOfClass("Tool") then
                if part.Name == "Torso" or part.Name == "UpperTorso" or part.Name == "LowerTorso" or part.Name == "Head" then
                    part.CanCollide = true
                end
            end
        end
    end
end

Utils.registerCleanup = function(key, fn)
    VH.CleanupCallbacks = VH.CleanupCallbacks or {}
    VH.CleanupCallbacks[key] = fn
end

Utils.getClosestPlayer = function(maxDist)
    local myHRP = Utils.getHRP()
    if not myHRP then return nil end
    local best, bestDist = nil, maxDist or math.huge
    for _, p in ipairs(Services.Players:GetPlayers()) do
        if p ~= Services.LP and p.Character then
            local hrp = p.Character:FindFirstChild("HumanoidRootPart") or p.Character:FindFirstChild("Torso") or p.Character.PrimaryPart
            local hum = p.Character:FindFirstChildOfClass("Humanoid")
            if hrp and hum and hum.Health > 0 then
                local d = (hrp.Position - myHRP.Position).Magnitude
                if d < bestDist then
                    bestDist = d
                    best = p
                end
            end
        end
    end
    return best
end

Utils.findPlayer = function(query, allowClosestFallback)
    if type(query) ~= "string" then
        return allowClosestFallback and Utils.getClosestPlayer() or nil
    end
    local q = query:gsub("^%s+", ""):gsub("%s+$", ""):lower()
    if q == "" then
        return allowClosestFallback and Utils.getClosestPlayer() or nil
    end
    for _, p in ipairs(Services.Players:GetPlayers()) do
        if p ~= Services.LP then
            if p.Name:lower() == q or p.DisplayName:lower() == q then
                return p
            end
        end
    end
    for _, p in ipairs(Services.Players:GetPlayers()) do
        if p ~= Services.LP then
            if p.Name:lower():sub(1, #q) == q or p.DisplayName:lower():sub(1, #q) == q then
                return p
            end
        end
    end
    for _, p in ipairs(Services.Players:GetPlayers()) do
        if p ~= Services.LP then
            if p.Name:lower():find(q, 1, true) or p.DisplayName:lower():find(q, 1, true) then
                return p
            end
        end
    end
    return allowClosestFallback and Utils.getClosestPlayer() or nil
end

local repHolder = nil
local function getRepHolder()
    if repHolder and repHolder.Parent then return repHolder end
    local p = Instance.new("Part")
    p.Name = "WASOR_RepHolder"
    p.Size = Vector3.new(0.2, 0.2, 0.2)
    p.Transparency = 1
    p.Anchored = true
    p.CanCollide = false
    p.CanQuery = false
    p.CanTouch = false
    p.CFrame = CFrame.new(0, -1e6, 0)
    p.Parent = Services.Workspace
    repHolder = p
    return p
end

Utils.setRepRoot = function(root, target)
    if not root or type(sethiddenproperty) ~= "function" then return false end
    if target ~= nil then
        local okHandle, handle = pcall(function()
            local box = getRepHolder()
            box:SetAttribute("r", target)
            return box:GetAttribute("r")
        end)
        if okHandle and handle ~= nil then
            local okRef = pcall(sethiddenproperty, root, "PhysicsRepRootRef", handle)
            if okRef then return true end
        end
    else
        pcall(sethiddenproperty, root, "PhysicsRepRootRef", nil)
    end
    local okPart = pcall(sethiddenproperty, root, "PhysicsRepRootPart", target)
    return okPart
end

local activeWeldRide = nil
Utils.stopWeldRide = function(key)
    if not activeWeldRide then return end
    if key and activeWeldRide.key ~= key then return end
    local ride = activeWeldRide
    activeWeldRide = nil
    if ride.jumpConn then pcall(function() ride.jumpConn:Disconnect() end) end
    if ride.physConn then pcall(function() ride.physConn:Disconnect() end) end
    if ride.followConn then pcall(function() ride.followConn:Disconnect() end) end
    local r = Utils.getHRP()
    if r then Utils.setRepRoot(r, nil) end
    local hum = Utils.getHum()
    if hum then pcall(function() hum.Sit = false end) end
    if ride.onStop then pcall(ride.onStop) end
end

Utils.startWeldRide = function(opts)
    Utils.stopWeldRide()
    local target = opts and opts.target
    if not target or target == Services.LP or not target.Character then return false end
    local hum = Utils.getHum()
    local root = Utils.getHRP()
    if not hum or not root then return false end

    hum.Sit = true
    local ride = { key = opts.key, onStop = opts.onStop }
    activeWeldRide = ride

    ride.physConn = Services.RunService.Heartbeat:Connect(function()
        if activeWeldRide ~= ride or not State.uiRunning then return end
        local myR = Utils.getHRP()
        local tChar = target.Parent == Services.Players and target.Character
        if myR and tChar then
            local repTarget = opts.getRepTarget and opts.getRepTarget(tChar) or (tChar:FindFirstChild("HumanoidRootPart") or tChar.PrimaryPart)
            if repTarget then
                Utils.setRepRoot(myR, repTarget)
            end
        end
    end)

    ride.followConn = Services.RunService.PreSimulation:Connect(function()
        if activeWeldRide ~= ride or not State.uiRunning then return end
        local curHum = Utils.getHum()
        local curRoot = Utils.getHRP()
        local tChar = target.Parent == Services.Players and target.Character
        if not curHum or not curHum.Sit or not curRoot or not tChar then
            task.defer(Utils.stopWeldRide, ride.key)
            return
        end
        local goalCF = opts.getGoalCFrame and opts.getGoalCFrame(tChar)
        if not goalCF then
            task.defer(Utils.stopWeldRide, ride.key)
            return
        end
        curRoot.CFrame = goalCF
        curRoot.AssemblyLinearVelocity = Vector3.zero
        curRoot.AssemblyAngularVelocity = Vector3.zero
    end)

    ride.jumpConn = Services.UserInputService.JumpRequest:Connect(function()
        if activeWeldRide == ride then
            Utils.stopWeldRide(ride.key)
        end
    end)

    return true
end

Utils.notify = function(msg, color, iconOrUserId)
    if VH.UI and VH.UI.showToast then
        VH.UI.showToast(msg, color, iconOrUserId)
    else
        print("[WASOR] Notification:", tostring(msg))
    end
end

Utils.updateLocalNametag = function()
    local char = Services.LP.Character; if not char then return end
    local head = char:FindFirstChild("Head"); if not head then return end
    local hum = char:FindFirstChildOfClass("Humanoid")
    local bill = head:FindFirstChild("VoidCustomNametag")
    local S = State.S

    if S.HideDefaultNametag then
        if hum then pcall(function() hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None end) end
    else
        if hum and not S.HideNametags then pcall(function() hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer end) end
    end

    if S.CustomNametag then
        local offsetStuds = (S.NametagOffsetY or 25) / 10
        local textSize = S.NametagTextSize or 22
        local nameText = (S.CustomNametagText and S.CustomNametagText ~= "") and S.CustomNametagText or "WeAreSkidding"
        local subText = S.CustomNametagSubText or ""
        local showBadge = S.NametagShowBadge
        local showHealth = S.NametagShowHealth
        local colorStyle = S.NametagColorStyle or "Wasor Theme"

        local baseColor = State.currentThemeColor or Color3.fromRGB(141, 47, 196)
        if colorStyle == "Gold Luxury" or colorStyle == "Gold" then
            baseColor = Color3.fromRGB(255, 215, 0)
        elseif colorStyle == "Neon Crimson" or colorStyle == "Crimson" then
            baseColor = Color3.fromRGB(255, 60, 70)
        elseif colorStyle == "Cyan Neon" or colorStyle == "Cyan" then
            baseColor = Color3.fromRGB(0, 230, 255)
        elseif colorStyle == "Emerald Neon" or colorStyle == "Emerald" then
            baseColor = Color3.fromRGB(50, 255, 120)
        elseif colorStyle == "Pure White" or colorStyle == "White" then
            baseColor = Color3.fromRGB(255, 255, 255)
        end

        if not bill then
            bill = Instance.new("BillboardGui")
            bill.Name = "VoidCustomNametag"
            bill.Size = UDim2.new(0, 260, 0, 70)
            bill.StudsOffset = Vector3.new(0, offsetStuds, 0)
            bill.AlwaysOnTop = true
            bill.ClipsDescendants = false
            bill.Parent = head

            local container = Instance.new("Frame")
            container.Name = "Container"
            container.Size = UDim2.new(1, 0, 1, 0)
            container.BackgroundTransparency = 1
            container.BorderSizePixel = 0
            container.Parent = bill

            local listLayout = Instance.new("UIListLayout")
            listLayout.SortOrder = Enum.SortOrder.LayoutOrder
            listLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
            listLayout.VerticalAlignment = Enum.VerticalAlignment.Center
            listLayout.Padding = UDim.new(0, 2)
            listLayout.Parent = container

            local topRow = Instance.new("Frame")
            topRow.Name = "TopRow"
            topRow.LayoutOrder = 1
            topRow.Size = UDim2.new(1, 0, 0, textSize + 4)
            topRow.BackgroundTransparency = 1
            topRow.BorderSizePixel = 0
            topRow.Parent = container

            local rowLayout = Instance.new("UIListLayout")
            rowLayout.FillDirection = Enum.FillDirection.Horizontal
            rowLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
            rowLayout.VerticalAlignment = Enum.VerticalAlignment.Center
            rowLayout.Padding = UDim.new(0, 4)
            rowLayout.Parent = topRow

            local badge = Instance.new("ImageLabel")
            badge.Name = "VerifiedBadge"
            badge.Size = UDim2.new(0, textSize - 4, 0, textSize - 4)
            badge.BackgroundTransparency = 1
            badge.Image = "rbxassetid://10888373651"
            badge.Visible = showBadge == true
            badge.Parent = topRow

            local lbl = Instance.new("TextLabel")
            lbl.Name = "NameLabel"
            lbl.BackgroundTransparency = 1
            lbl.Font = Enum.Font.GothamBold
            lbl.TextColor3 = baseColor
            lbl.TextSize = textSize
            lbl.TextStrokeTransparency = 0.4
            lbl.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
            lbl.Text = nameText
            lbl.AutomaticSize = Enum.AutomaticSize.X
            lbl.Size = UDim2.new(0, 0, 1, 0)
            lbl.Parent = topRow

            local subLbl = Instance.new("TextLabel")
            subLbl.Name = "SubLabel"
            subLbl.LayoutOrder = 2
            subLbl.BackgroundTransparency = 1
            subLbl.Font = Enum.Font.GothamMedium
            subLbl.TextColor3 = Color3.fromRGB(220, 220, 230)
            subLbl.TextSize = math.max(10, textSize - 10)
            subLbl.TextStrokeTransparency = 0.5
            subLbl.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
            subLbl.Text = subText
            subLbl.Size = UDim2.new(1, 0, 0, 14)
            subLbl.Visible = (subText ~= "")
            subLbl.Parent = container

            local hpLbl = Instance.new("TextLabel")
            hpLbl.Name = "HpLabel"
            hpLbl.LayoutOrder = 3
            hpLbl.BackgroundTransparency = 1
            hpLbl.Font = Enum.Font.GothamBold
            hpLbl.TextColor3 = Color3.fromRGB(76, 217, 100)
            hpLbl.TextSize = 10
            hpLbl.TextStrokeTransparency = 0.5
            hpLbl.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
            hpLbl.Size = UDim2.new(1, 0, 0, 12)
            hpLbl.Visible = showHealth == true
            hpLbl.Text = hum and string.format("%.0f / %.0f HP", hum.Health, hum.MaxHealth) or ""
            hpLbl.Parent = container

            bill.AncestryChanged:Connect(function(_, parent)
                if not parent and S.CustomNametag and char and char.Parent then
                    task.wait(0.1)
                    if S.CustomNametag and head and head.Parent then bill.Parent = head end
                end
            end)
        else
            bill.StudsOffset = Vector3.new(0, offsetStuds, 0)
            local container = bill:FindFirstChild("Container")
            if container then
                local topRow = container:FindFirstChild("TopRow")
                if topRow then
                    local badge = topRow:FindFirstChild("VerifiedBadge")
                    if badge then badge.Visible = (showBadge == true) end
                    local lbl = topRow:FindFirstChild("NameLabel")
                    if lbl then
                        lbl.Text = nameText
                        lbl.TextSize = textSize
                        lbl.TextColor3 = baseColor
                    end
                end
                local subLbl = container:FindFirstChild("SubLabel")
                if subLbl then
                    subLbl.Text = subText
                    subLbl.Visible = (subText ~= "")
                    subLbl.TextSize = math.max(10, textSize - 10)
                end
                local hpLbl = container:FindFirstChild("HpLabel")
                if hpLbl then
                    hpLbl.Visible = (showHealth == true)
                    if showHealth and hum then
                        hpLbl.Text = string.format("%.0f / %.0f HP", hum.Health, hum.MaxHealth)
                    end
                end
            end
        end

        if colorStyle == "Rainbow / Chroma" or colorStyle == "Rainbow" or colorStyle == "Chroma" then
            if not State.nametagRainbowConn then
                State.nametagRainbowConn = Services.RunService.RenderStepped:Connect(function()
                    if not S.CustomNametag or (S.NametagColorStyle ~= "Rainbow / Chroma" and S.NametagColorStyle ~= "Rainbow" and S.NametagColorStyle ~= "Chroma") then
                        if State.nametagRainbowConn then
                            State.nametagRainbowConn:Disconnect()
                            State.nametagRainbowConn = nil
                        end
                        return
                    end
                    local col = Color3.fromHSV((tick() * 0.4) % 1, 0.85, 1)
                    local curBill = head and head:FindFirstChild("VoidCustomNametag")
                    local c = curBill and curBill:FindFirstChild("Container")
                    local tr = c and c:FindFirstChild("TopRow")
                    local l = tr and tr:FindFirstChild("NameLabel")
                    if l then l.TextColor3 = col end
                end)
            end
        else
            if State.nametagRainbowConn then
                State.nametagRainbowConn:Disconnect()
                State.nametagRainbowConn = nil
            end
        end
    else
        if State.nametagRainbowConn then
            State.nametagRainbowConn:Disconnect()
            State.nametagRainbowConn = nil
        end
        if bill then bill:Destroy() end
        if hum and not S.HideNametags then
            pcall(function() hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer end)
        end
    end
end

local function replaceCaseInsensitiveFast(str, lowerStr, lowerTarget, replacement)
    if not lowerTarget or lowerTarget == "" then return str, lowerStr end
    local firstS, firstE = lowerStr:find(lowerTarget, 1, true)
    if not firstS then return str, lowerStr end

    local parts = {}
    local lowerRep = string.lower(replacement)
    local lowerParts = {}
    local lastEnd = 1
    local s, e = firstS, firstE
    while s do
        if s > lastEnd then
            table.insert(parts, str:sub(lastEnd, s - 1))
            table.insert(lowerParts, lowerStr:sub(lastEnd, s - 1))
        end
        table.insert(parts, replacement)
        table.insert(lowerParts, lowerRep)
        lastEnd = e + 1
        s, e = lowerStr:find(lowerTarget, lastEnd, true)
    end
    if lastEnd <= #str then
        table.insert(parts, str:sub(lastEnd))
        table.insert(lowerParts, lowerStr:sub(lastEnd))
    end
    return table.concat(parts), table.concat(lowerParts)
end

local spoofCache = {
    username = nil,
    displayName = nil,
    targets = {}
}

local function getCachedSpoofTargets()
    local lp = Services.LP or Services.Players.LocalPlayer
    local username = (lp and lp.Name) or ""
    local displayName = (lp and lp.DisplayName) or ""
    if spoofCache.username ~= username or spoofCache.displayName ~= displayName then
        spoofCache.username = username
        spoofCache.displayName = displayName
        local targets = {}
        if displayName ~= "" then
            table.insert(targets, { raw = displayName, lower = string.lower(displayName) })
        end
        if username ~= "" and string.lower(username) ~= string.lower(displayName) then
            table.insert(targets, { raw = username, lower = string.lower(username) })
        end
        table.sort(targets, function(a, b) return #a.raw > #b.raw end)
        spoofCache.targets = targets
    end
    return spoofCache.targets
end

local function readObjTextSafe(o) return o.Text end
local function writeObjTextSafe(o, v) o.Text = v end

Utils.processUISpoofText = function(obj)
    if not obj then return end
    local S = State.S
    local data = S.UISpoofObjects and S.UISpoofObjects[obj]
    local okTxt, txt = pcall(readObjTextSafe, obj)
    if not okTxt or type(txt) ~= "string" or txt == "" then return end

    if data and data.OriginalText == nil then
        data.OriginalText = txt
    end
    local sourceText = (data and data.OriginalText) or txt
    if sourceText == "" then return end

    local targets = getCachedSpoofTargets()
    if #targets == 0 then return end

    local lowerSource = string.lower(sourceText)
    local hasMatch = false
    for i = 1, #targets do
        if lowerSource:find(targets[i].lower, 1, true) then
            hasMatch = true
            break
        end
    end

    local result = sourceText
    if hasMatch then
        local newName = (S.CustomUIText and S.CustomUIText ~= "") and S.CustomUIText or S.SessionSpoofName or State.SessionSpoofName or "Guest_1337"
        local curLower = lowerSource
        for i = 1, #targets do
            result, curLower = replaceCaseInsensitiveFast(result, curLower, targets[i].lower, newName)
        end
    end

    if result ~= txt then
        if data then
            data.Updating = true
            data.LastSpoofedText = result
        end
        pcall(writeObjTextSafe, obj, result)
        if data then data.Updating = false end
    end
end

Utils.applyTallAnimations = function(char)
    local S = State.S
    local hum = char:WaitForChild("Humanoid", 5); if not hum then return end
    if S.TallWalkTrack then S.TallWalkTrack:Stop() end; if S.TallIdleTrack then S.TallIdleTrack:Stop() end
    if S.TallRunningConn then S.TallRunningConn:Disconnect() end

    hum.WalkSpeed = 34; hum.UseJumpPower = true; hum.JumpPower = 75; hum.JumpHeight = 7.2
    local walkAnim = Instance.new("Animation"); walkAnim.AnimationId = "rbxassetid://128769966446762"
    S.TallWalkTrack = hum:LoadAnimation(walkAnim); S.TallWalkTrack.Looped = true
    local idleAnim = Instance.new("Animation"); idleAnim.AnimationId = "rbxassetid://87574253549013"
    S.TallIdleTrack = hum:LoadAnimation(idleAnim); S.TallIdleTrack.Looped = true

    S.TallRunningConn = hum.Running:Connect(function(speedVal)
        if speedVal > 0 then
            if S.TallIdleTrack then S.TallIdleTrack:Stop() end
            if S.TallWalkTrack and not S.TallWalkTrack.IsPlaying then S.TallWalkTrack:Play() end
        else
            if S.TallWalkTrack then S.TallWalkTrack:Stop() end
            if S.TallIdleTrack and not S.TallIdleTrack.IsPlaying then S.TallIdleTrack:Play() end
        end
    end)
    S.TallIdleTrack:Play()
end

Utils.revertTallAnimations = function(char)
    local S = State.S
    if not char then return end; local hum = char:FindFirstChildOfClass("Humanoid"); if not hum then return end
    if S.TallWalkTrack then S.TallWalkTrack:Stop() S.TallWalkTrack = nil end
    if S.TallIdleTrack then S.TallIdleTrack:Stop() S.TallIdleTrack = nil end
    if S.TallRunningConn then S.TallRunningConn:Disconnect() S.TallRunningConn = nil end
    local resetSpeed = (S.ForceWalkSpeed and S.WalkSpeed) or State.gameDefaultSpeed or 16
    local resetJump = (S.ForceJumpPower and S.JumpPower) or State.gameDefaultJumpPower or 50
    local resetUseJump = S.ForceJumpPower and true or ((State.gameDefaultUseJumpPower ~= nil) and State.gameDefaultUseJumpPower or true)

    hum.WalkSpeed = resetSpeed
    hum.JumpPower = resetJump
    hum.UseJumpPower = resetUseJump
end

Utils.applyCustomIdle = function(char)
    local S = State.S
    if not char then return end; local hum = char:FindFirstChildOfClass("Humanoid"); if not hum then return end
    if S.CustomIdleTrack then pcall(function() S.CustomIdleTrack:Stop() end); S.CustomIdleTrack = nil end

    if S.CustomIdleAnim then
        local animId = tostring(S.CustomIdleID or "")
        if animId:match("^%d+$") then animId = "rbxassetid://" .. animId end
        if animId == "" then animId = State.animPresets[math.random(1, #State.animPresets)]; S.CustomIdleID = animId end
        local anim = Instance.new("Animation"); anim.AnimationId = animId
        local animator = hum:FindFirstChildOfClass("Animator") or hum
        local success, track = pcall(function() return animator:LoadAnimation(anim) end)
        if success and track then
            S.CustomIdleTrack = track; S.CustomIdleTrack.Looped = true
            S.CustomIdleTrack.Priority = Enum.AnimationPriority.Action; S.CustomIdleTrack:Play()
        else
            Utils.notify("Failed to load animation. Fallback applied.", Color3.fromRGB(218, 38, 38))
            S.CustomIdleID = "rbxassetid://507766666"
            local fallbackAnim = Instance.new("Animation"); fallbackAnim.AnimationId = S.CustomIdleID
            local fbSuccess, fbTrack = pcall(function() return animator:LoadAnimation(fallbackAnim) end)
            if fbSuccess and fbTrack then S.CustomIdleTrack = fbTrack; S.CustomIdleTrack.Looped = true; S.CustomIdleTrack.Priority = Enum.AnimationPriority.Action; S.CustomIdleTrack:Play() end
        end
    end
end

Utils.applyGodMode = function(character)
    local S = State.S
    if not character then return end; local humanoid = character:WaitForChild("Humanoid", 3)
    if humanoid then
        humanoid:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
        if S.GodModeConn then S.GodModeConn:Disconnect() end
        S.GodModeConn = Services.RunService.Heartbeat:Connect(function()
            if humanoid and humanoid.Parent and humanoid.Health > 0 then humanoid.MaxHealth = math.huge; humanoid.Health = math.huge end
        end)
    end
end

Utils.disableGodMode = function()
    local S = State.S
    if S.GodModeConn then S.GodModeConn:Disconnect(); S.GodModeConn = nil end
    local char = Services.LP.Character; local humanoid = char and char:FindFirstChildOfClass("Humanoid")
    if humanoid then humanoid:SetStateEnabled(Enum.HumanoidStateType.Dead, true); humanoid.MaxHealth = 100; humanoid.Health = 100 end
end

Utils.toggleFloat = function(v)
    local S = State.S
    S.Float = v; local char = Services.LP.Character; local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if v and hrp then
        if not S.FloatBody then
            S.FloatBody = Instance.new("BodyVelocity"); S.FloatBody.Name = "VoidFloatBody"
            S.FloatBody.Velocity = Vector3.new(0, 0, 0); S.FloatBody.MaxForce = Vector3.new(0, math.huge, 0); S.FloatBody.Parent = hrp
        end
    else
        if S.FloatBody then S.FloatBody:Destroy(); S.FloatBody = nil end
    end
end

Utils.toggleWaterWalk = function(v)
    local S = State.S
    S.WaterWalk = v
    if not v and S.WaterPlat then pcall(function() S.WaterPlat:Destroy() end); S.WaterPlat = nil end
end

Utils.updateMapXrayTransparency = function(percent)
    local S = State.S
    local targetTrans = math.clamp((percent or 50) / 100, 0.01, 0.99)
    for part, origTrans in pairs(S.OriginalPartTransparencies) do
        if part and part.Parent and part:IsA("BasePart") then
            part.Transparency = targetTrans
        end
    end
end

Utils.toggleMapXray = function(v)
    local S = State.S
    S.MapXray = v
    if State.mapXrayAddedConn then
        pcall(function() State.mapXrayAddedConn:Disconnect() end)
        State.mapXrayAddedConn = nil
    end

    local targetTrans = math.clamp((S.MapXrayTransparency or 50) / 100, 0.01, 0.99)

    if v then
        local function applyXray(part)
            if not part:IsA("BasePart") then return end
            if part.Name == "Terrain" or part.Name == "HumanoidRootPart" then return end
            if part.Parent and part.Parent:FindFirstChildOfClass("Humanoid") then return end
            if part.Transparency >= 0.9 or part.Material == Enum.Material.ForceField then return end
            if S.OriginalPartTransparencies[part] == nil then
                S.OriginalPartTransparencies[part] = part.Transparency
            end
            part.Transparency = targetTrans
        end

        for _, part in ipairs(Services.Workspace:GetDescendants()) do
            applyXray(part)
        end

        State.mapXrayAddedConn = Services.Workspace.DescendantAdded:Connect(function(desc)
            if S.MapXray then
                applyXray(desc)
            end
        end)
    else
        for part, trans in pairs(S.OriginalPartTransparencies) do
            if part and part.Parent then
                pcall(function() part.Transparency = trans end)
            end
        end
        S.OriginalPartTransparencies = {}
    end
end

Utils.toggleNoFog = function(v)
    local S = State.S
    S.NoFog = v
    S.ClearVision = v
    if v then
        if Services.Lighting then
            if Services.Lighting.FogEnd < 1e9 then
                State.latestFogState = {
                    FogStart = Services.Lighting.FogStart,
                    FogEnd = Services.Lighting.FogEnd,
                    FogColor = Services.Lighting.FogColor
                }
                S.LatestFogState = State.latestFogState
            end
        end

        if not State.latestAtmospheres then State.latestAtmospheres = {} end
        local function recordAtmos(obj)
            if obj:IsA("Atmosphere") then
                State.latestAtmospheres[obj] = {
                    Density = obj.Density,
                    Haze = obj.Haze,
                    Color = obj.Color,
                    Decay = obj.Decay,
                    Glare = obj.Glare
                }
            end
        end
        if Services.Lighting then
            for _, descendant in ipairs(Services.Lighting:GetDescendants()) do
                recordAtmos(descendant)
            end
        end
        pcall(function()
            if Services.Workspace then
                for _, descendant in ipairs(Services.Workspace:GetDescendants()) do
                    recordAtmos(descendant)
                end
            end
        end)

        if Services.Lighting then
            Services.Lighting.FogStart = 9e9
            Services.Lighting.FogEnd = 9e9
        end

        local function clearAtmos(obj)
            if obj:IsA("Atmosphere") then
                pcall(function() obj.Density = 0; obj.Haze = 0 end)
            end
        end
        if Services.Lighting then
            for _, descendant in ipairs(Services.Lighting:GetDescendants()) do
                clearAtmos(descendant)
            end
        end
        pcall(function()
            if Services.Workspace then
                for _, descendant in ipairs(Services.Workspace:GetDescendants()) do
                    clearAtmos(descendant)
                end
            end
        end)
    else
        local latest = State.latestFogState or S.LatestFogState
        if latest and Services.Lighting then
            if latest.FogStart ~= nil then Services.Lighting.FogStart = latest.FogStart end
            if latest.FogEnd ~= nil then Services.Lighting.FogEnd = latest.FogEnd end
            if latest.FogColor ~= nil then Services.Lighting.FogColor = latest.FogColor end
        elseif Services.Lighting then
            local origEnd = State.originalFogEnd or S.OriginalFogEnd
            local origStart = State.originalFogStart or S.OriginalFogStart
            if origEnd and origEnd < 100000 and origEnd > 0 then
                Services.Lighting.FogStart = origStart or 0
                Services.Lighting.FogEnd = origEnd
            else
                Services.Lighting.FogStart = 9e9
                Services.Lighting.FogEnd = 9e9
            end
        end

        local restoredAtmos = State.latestAtmospheres or State.originalAtmospheres or S.OriginalAtmospheres
        if restoredAtmos then
            for atmos, props in pairs(restoredAtmos) do
                pcall(function()
                    if atmos and atmos.Parent then
                        atmos.Density = props.Density
                        atmos.Haze = props.Haze
                        if props.Color then atmos.Color = props.Color end
                        if props.Decay then atmos.Decay = props.Decay end
                        if props.Glare then atmos.Glare = props.Glare end
                    end
                end)
            end
        end
        State.latestFogState = nil
        S.LatestFogState = nil
        State.latestAtmospheres = nil
        S.OriginalAtmospheres = {}
    end
end
Utils.toggleClearVision = Utils.toggleNoFog

State.originalBlurs = State.originalBlurs or setmetatable({}, { __mode = "k" })
State.noBlurConns = State.noBlurConns or {}

Utils.toggleNoBlur = function(v)
    local S = State.S
    S.NoBlur = v
    for _, con in ipairs(State.noBlurConns) do
        pcall(function() con:Disconnect() end)
    end
    State.noBlurConns = {}

    local function isBlurFx(obj)
        return obj and (obj:IsA("BlurEffect") or obj:IsA("DepthOfFieldEffect")) and obj.Name ~= "WeAreSkiddingBlur"
    end

    local function suppressBlurObj(obj)
        if not isBlurFx(obj) then return end
        pcall(function()
            if State.originalBlurs[obj] == nil then
                State.originalBlurs[obj] = obj.Enabled
            end
            obj.Enabled = false
        end)
    end

    if v then
        if Services.Lighting then
            for _, d in ipairs(Services.Lighting:GetDescendants()) do suppressBlurObj(d) end
            table.insert(State.noBlurConns, Services.Lighting.DescendantAdded:Connect(function(d)
                if S.NoBlur then suppressBlurObj(d) end
            end))
        end
        pcall(function()
            local cam = Services.Camera
            if cam then
                for _, d in ipairs(cam:GetDescendants()) do suppressBlurObj(d) end
            end
        end)
        if Services.Workspace then
            for _, d in ipairs(Services.Workspace:GetDescendants()) do suppressBlurObj(d) end
            table.insert(State.noBlurConns, Services.Workspace.DescendantAdded:Connect(function(d)
                if S.NoBlur then suppressBlurObj(d) end
            end))
        end
    else
        for obj, wasEnabled in pairs(State.originalBlurs) do
            pcall(function()
                if obj and obj.Parent then
                    obj.Enabled = wasEnabled
                end
            end)
        end
        State.originalBlurs = setmetatable({}, { __mode = "k" })
    end
end

Utils.isMouseOverHubUI = function()
    local UI = VH.UI
    local State = VH.State
    local Services = VH.Services
    if not State or not State.uiVisible then
        return false
    end
    if not UI or not UI.GetScreenGui then
        return false
    end
    local gui = UI.GetScreenGui()
    if not gui then
        return false
    end
    local UserInputService = Services.UserInputService
    if not UserInputService then
        return false
    end
    local mousePos = UserInputService:GetMouseLocation()
    local objects = {}
    pcall(function()
        objects = UserInputService:GetGuiObjectsAtPosition(mousePos.X, mousePos.Y)
    end)
    for _, obj in ipairs(objects) do
        if obj:IsDescendantOf(gui) then
            return true
        end
    end
    return false
end

local function getLagReducerStore()
    if not State.lagReducerOriginals then
        State.lagReducerOriginals = {
            instances = setmetatable({}, { __mode = "k" }),
            effects = setmetatable({}, { __mode = "k" }),
            lighting = nil
        }
    end
    return State.lagReducerOriginals
end

local function isLagReducerParticle(inst)
    return inst:IsA("ParticleEmitter") or inst:IsA("Fire") or inst:IsA("Smoke")
        or inst:IsA("Sparkles") or inst:IsA("Trail") or inst:IsA("Beam")
end

local function isLagReducerLightingFX(inst)
    return inst:IsA("BlurEffect") or inst:IsA("BloomEffect") or inst:IsA("ColorCorrectionEffect")
        or inst:IsA("SunRaysEffect") or inst:IsA("DepthOfFieldEffect") or inst:IsA("Atmosphere")
end

local function restoreSingleLagInstance(obj, saved)
    if not obj or not obj.Parent or type(saved) ~= "table" then return end
    pcall(function()
        if saved.Material ~= nil and obj:IsA("BasePart") then
            obj.Material = saved.Material
            saved.Material = nil
        end
        if saved.CastShadow ~= nil and obj:IsA("BasePart") then
            obj.CastShadow = saved.CastShadow
            saved.CastShadow = nil
        end
        if saved.Transparency ~= nil and (obj:IsA("Decal") or obj:IsA("Texture")) then
            obj.Transparency = saved.Transparency
            saved.Transparency = nil
        end
        if saved.Enabled ~= nil and isLagReducerParticle(obj) then
            obj.Enabled = saved.Enabled
            saved.Enabled = nil
        end
    end)
end

local function optimizeSingleInstance(descendant, S, store)
    if not descendant or not descendant.Parent then return end
    pcall(function()
        local instances = store.instances
        if descendant:IsA("BasePart") then
            if descendant.Transparency >= 0.95 or descendant.LocalTransparencyModifier >= 0.95 then
                return
            end
            if descendant.Material == Enum.Material.ForceField then
                return
            end
            if descendant.Name == "HumanoidRootPart" or (descendant.Parent and descendant.Parent:FindFirstChildOfClass("Humanoid")) then
                return
            end
            local entry = instances[descendant]
            if S.LagReducePotatoMode and descendant.Material ~= Enum.Material.SmoothPlastic then
                if not entry then entry = {}; instances[descendant] = entry end
                if entry.Material == nil then entry.Material = descendant.Material end
                descendant.Material = Enum.Material.SmoothPlastic
            end
            if S.LagReduceShadows and descendant.CastShadow then
                if not entry then entry = {}; instances[descendant] = entry end
                if entry.CastShadow == nil then entry.CastShadow = true end
                descendant.CastShadow = false
            end
        elseif (descendant:IsA("Decal") or descendant:IsA("Texture")) and S.LagReduceDecals then
            if descendant.Transparency >= 0.95 then
                return
            end
            if descendant.Parent and descendant.Parent:IsA("BasePart") and descendant.Parent.Transparency >= 0.95 then
                return
            end
            local entry = instances[descendant]
            if not entry then entry = {}; instances[descendant] = entry end
            if entry.Transparency == nil then entry.Transparency = descendant.Transparency end
            descendant.Transparency = 1
        elseif isLagReducerParticle(descendant) and S.LagReduceParticles then
            if not descendant.Enabled then
                return
            end
            local entry = instances[descendant]
            if not entry then entry = {}; instances[descendant] = entry end
            if entry.Enabled == nil then entry.Enabled = true end
            descendant.Enabled = false
        end
    end)
end

Utils.toggleGraphicsReducer = function(v)
    local S = State.S
    S.GraphicsReducer = v
    State.lagReducerToken = (State.lagReducerToken or 0) + 1
    local myToken = State.lagReducerToken

    if State.lagReducerAddedConn then
        pcall(function() State.lagReducerAddedConn:Disconnect() end)
        State.lagReducerAddedConn = nil
    end
    if State.lagReducerLightingConn then
        pcall(function() State.lagReducerLightingConn:Disconnect() end)
        State.lagReducerLightingConn = nil
    end

    local store = getLagReducerStore()

    if v then
        pcall(function()
            if not store.lighting then
                local terrain = Services.Workspace:FindFirstChildOfClass("Terrain") or Services.Workspace.Terrain
                local savedQuality = nil
                if settings and settings().Rendering then
                    pcall(function() savedQuality = settings().Rendering.QualityLevel end)
                end
                store.lighting = {
                    GlobalShadows = Services.Lighting.GlobalShadows,
                    QualityLevel = savedQuality,
                    Terrain = terrain and {
                        WaterWaveSize = terrain.WaterWaveSize,
                        WaterWaveSpeed = terrain.WaterWaveSpeed,
                        WaterReflectance = terrain.WaterReflectance
                    } or nil
                }
            end

            if S.LagReduceShadows then
                Services.Lighting.GlobalShadows = false
            elseif store.lighting and store.lighting.GlobalShadows ~= nil then
                Services.Lighting.GlobalShadows = store.lighting.GlobalShadows
            end

            if S.LagReduceEffects then
                for _, effect in ipairs(Services.Lighting:GetChildren()) do
                    if isLagReducerLightingFX(effect) and effect.Enabled then
                        if store.effects[effect] == nil then
                            store.effects[effect] = true
                        end
                        effect.Enabled = false
                    end
                end
            else
                for effect, wasEnabled in pairs(store.effects) do
                    pcall(function()
                        if effect and effect.Parent and wasEnabled then
                            if not (S.NoBlur and (effect:IsA("BlurEffect") or effect:IsA("DepthOfFieldEffect"))) then
                                effect.Enabled = true
                            end
                        end
                    end)
                    store.effects[effect] = nil
                end
            end

            local terrain = Services.Workspace:FindFirstChildOfClass("Terrain") or Services.Workspace.Terrain
            if terrain then
                terrain.WaterWaveSize = 0
                terrain.WaterWaveSpeed = 0
                terrain.WaterReflectance = 0
            end
            if settings and settings().Rendering then
                pcall(function() settings().Rendering.QualityLevel = Enum.QualityLevel.Level01 end)
            end
        end)

        -- Restore any specific property categories that were unchecked while Lag Reducer stays active.
        for obj, saved in pairs(store.instances) do
            if not obj or not obj.Parent then
                store.instances[obj] = nil
            else
                pcall(function()
                    if not S.LagReducePotatoMode and saved.Material ~= nil and obj:IsA("BasePart") then
                        obj.Material = saved.Material
                        saved.Material = nil
                    end
                    if not S.LagReduceShadows and saved.CastShadow ~= nil and obj:IsA("BasePart") then
                        obj.CastShadow = saved.CastShadow
                        saved.CastShadow = nil
                    end
                    if not S.LagReduceDecals and saved.Transparency ~= nil and (obj:IsA("Decal") or obj:IsA("Texture")) then
                        obj.Transparency = saved.Transparency
                        saved.Transparency = nil
                    end
                    if not S.LagReduceParticles and saved.Enabled ~= nil and isLagReducerParticle(obj) then
                        obj.Enabled = saved.Enabled
                        saved.Enabled = nil
                    end
                end)
                if next(saved) == nil then
                    store.instances[obj] = nil
                end
            end
        end

        task.spawn(function()
            local all = Services.Workspace:GetDescendants()
            local batchSize = 400
            for i = 1, #all do
                if not S.GraphicsReducer or State.lagReducerToken ~= myToken then break end
                optimizeSingleInstance(all[i], S, store)
                if i % batchSize == 0 then
                    task.wait()
                end
            end
        end)

        State.lagReducerAddedConn = Services.Workspace.DescendantAdded:Connect(function(desc)
            if S.GraphicsReducer and State.lagReducerToken == myToken then
                optimizeSingleInstance(desc, S, store)
            end
        end)
        if Services.Lighting then
            State.lagReducerLightingConn = Services.Lighting.ChildAdded:Connect(function(child)
                if S.GraphicsReducer and S.LagReduceEffects and State.lagReducerToken == myToken then
                    pcall(function()
                        if isLagReducerLightingFX(child) and child.Enabled then
                            if store.effects[child] == nil then
                                store.effects[child] = true
                            end
                            child.Enabled = false
                        end
                    end)
                end
            end)
        end
    else
        pcall(function()
            local savedLighting = store.lighting
            if savedLighting then
                if savedLighting.GlobalShadows ~= nil then
                    Services.Lighting.GlobalShadows = savedLighting.GlobalShadows
                end
                local terrain = Services.Workspace:FindFirstChildOfClass("Terrain") or Services.Workspace.Terrain
                if terrain and savedLighting.Terrain then
                    terrain.WaterWaveSize = savedLighting.Terrain.WaterWaveSize
                    terrain.WaterWaveSpeed = savedLighting.Terrain.WaterWaveSpeed
                    terrain.WaterReflectance = savedLighting.Terrain.WaterReflectance
                end
                if savedLighting.QualityLevel ~= nil and settings and settings().Rendering then
                    pcall(function() settings().Rendering.QualityLevel = savedLighting.QualityLevel end)
                end
                store.lighting = nil
            end

            for effect, wasEnabled in pairs(store.effects) do
                pcall(function()
                    if effect and effect.Parent and wasEnabled then
                        if not (S.NoBlur and (effect:IsA("BlurEffect") or effect:IsA("DepthOfFieldEffect"))) then
                            effect.Enabled = true
                        end
                    end
                end)
                store.effects[effect] = nil
            end
        end)

        local function restoreInstances()
            local processed = 0
            local toRestore = {}
            for obj, _ in pairs(store.instances) do
                table.insert(toRestore, obj)
            end
            for _, obj in ipairs(toRestore) do
                if S.GraphicsReducer or State.lagReducerToken ~= myToken then
                    return
                end
                local saved = store.instances[obj]
                if saved then
                    restoreSingleLagInstance(obj, saved)
                    store.instances[obj] = nil
                end
                processed = processed + 1
                if State.uiRunning and processed % 400 == 0 then
                    task.wait()
                end
            end
            if not S.GraphicsReducer and State.lagReducerToken == myToken and next(store.instances) == nil and next(store.effects) == nil and store.lighting == nil then
                State.lagReducerOriginals = nil
            end
        end

        if State.uiRunning then
            task.spawn(restoreInstances)
        else
            restoreInstances()
        end
    end
end

Utils.registerCleanup("LagReducer", function()
    if State.S.GraphicsReducer or State.lagReducerOriginals then
        Utils.toggleGraphicsReducer(false)
    end
end)

local function lookupPathInEnv(root, path)
    if type(root) ~= "table" then return nil end
    if type(root[path]) == "function" then
        return root[path]
    end
    local cur = root
    for seg in string.gmatch(path, "[^%.]+") do
        if type(cur) ~= "table" then return nil end
        cur = cur[seg]
        if cur == nil then return nil end
    end
    return (type(cur) == "function") and cur or nil
end

local function resolveExecutorFunc(...)
    local genv = (type(getgenv) == "function") and getgenv() or nil
    local fenv = (type(getfenv) == "function") and getfenv(0) or nil
    local count = select("#", ...)
    for i = 1, count do
        local path = select(i, ...)
        if type(path) == "function" then
            return path
        elseif type(path) == "string" then
            local fn = (genv and lookupPathInEnv(genv, path))
                or lookupPathInEnv(_G, path)
                or (fenv and lookupPathInEnv(fenv, path))
                or (type(shared) == "table" and lookupPathInEnv(shared, path))
            if type(fn) == "function" then
                return fn
            end
        end
    end
    return nil
end

local function resolveQueueOnTeleport()
    return resolveExecutorFunc(
        queue_on_teleport, queueteleport, queueonteleport, queue_to_teleport, queue_for_teleport, syn_queue_on_teleport,
        "queue_on_teleport", "queueteleport", "queueonteleport", "queue_to_teleport", "queue_for_teleport", "syn_queue_on_teleport",
        syn and syn.queue_on_teleport,
        fluxus and fluxus.queue_on_teleport,
        KRNL and KRNL.queue_on_teleport,
        "syn.queue_on_teleport",
        "fluxus.queue_on_teleport",
        "KRNL.queue_on_teleport",
        "Krnl.queue_on_teleport",
        "krnl.queue_on_teleport",
        "Delta.queue_on_teleport",
        "delta.queue_on_teleport",
        "electron.queue_on_teleport",
        "arceus.queue_on_teleport",
        "codex.queue_on_teleport",
        "Codex.queue_on_teleport",
        "vegax.queue_on_teleport",
        "VegaX.queue_on_teleport",
        "seliware.queue_on_teleport",
        "awp.queue_on_teleport",
        "zenith.queue_on_teleport",
        "Sentinel.queue_on_teleport",
        "Sirhurt.queue_on_teleport",
        "http.queue_on_teleport",
        "solara.queue_on_teleport",
        "wave.queue_on_teleport",
        "shared.queue_on_teleport"
    )
end

local function resolveClearTeleportQueue()
    return resolveExecutorFunc(
        clear_teleport_queue, clearteleportqueue, clear_teleport_queues,
        "clear_teleport_queue", "clearteleportqueue", "clear_teleport_queues",
        syn and syn.clear_teleport_queue,
        fluxus and fluxus.clear_teleport_queue,
        "syn.clear_teleport_queue",
        "fluxus.clear_teleport_queue"
    )
end

Utils.clearTeleportQueue = function()
    pcall(function()
        if delfile and isfile then
            if isfile("autoexec/WASOR.lua") then delfile("autoexec/WASOR.lua") end
            if isfile("wasor_reinject.lua") then delfile("wasor_reinject.lua") end
        end
    end)
    local clearFn = resolveClearTeleportQueue()
    if clearFn then
        pcall(clearFn)
    end
end

Utils.loadDeltaKeyboard = function()
    if _G.WASOR_DeltaKeyboardLoaded then
        return true
    end
    local ok, err = pcall(function()
        loadstring(game:HttpGet(("https://raw.githubusercontent.com/VenezzaX/MobileKeyboard/refs/heads/main/Keyboard.lua"), true))()
    end)
    if ok then
        _G.WASOR_DeltaKeyboardLoaded = true
        return true
    else
        warn("[WASOR Mobile] Failed to load Delta Keyboard: " .. tostring(err))
        return false
    end
end

Utils.registerTeleportRestore = function(key, fn)
    State.teleportRestoreCallbacks = State.teleportRestoreCallbacks or {}
    State.teleportRestoreCallbacks[key] = fn
end

Utils.restoreTeleportControls = function(reason)
    State.isTeleporting = false
    State.teleportQueued = false
    State.teleportToken = (State.teleportToken or 0) + 1
    State.lastTeleportError = reason

    local cfg = VH.Config
    if cfg and cfg.clearPendingTeleportFlag then
        pcall(cfg.clearPendingTeleportFlag)
    end

    pcall(function()
        if delfile and isfile and isfile("autoexec/WASOR.lua") then
            delfile("autoexec/WASOR.lua")
        end
    end)

    if State.teleportPendingRestores then
        local pending = State.teleportPendingRestores
        State.teleportPendingRestores = {}
        for _, fn in ipairs(pending) do
            pcall(fn, reason)
        end
    end

    if State.teleportRestoreCallbacks then
        for _, fn in pairs(State.teleportRestoreCallbacks) do
            pcall(fn, reason)
        end
    end

    if VH.UI and VH.UI.restoreAfterTeleportFailure then
        pcall(VH.UI.restoreAfterTeleportFailure)
    end

    local S = State.S
    if S and S.AutoReinject and State.uiRunning ~= false then
        task.delay(0.25, function()
            if State.S and State.S.AutoReinject and State.uiRunning ~= false and not State.isTeleporting then
                Utils.setupAutoReinject(true)
            end
        end)
    end
end

local function classifyGuiError(errMsg, errCodeVal, errCodeName, errTypeName)
    local lowMsg = tostring(errMsg or ""):lower()
    local lowCode = tostring(errCodeName or ""):lower()
    local lowType = tostring(errTypeName or ""):lower()

    if lowCode == "ok" or (lowMsg == "" and (errCodeVal or 0) == 0) then
        return "none"
    end

    local looksLikeDisconnect = lowCode:find("disconnect", 1, true) ~= nil
        or lowType:find("disconnect", 1, true) ~= nil
        or lowMsg:find("disconnected", 1, true) ~= nil
        or lowMsg:find("kicked", 1, true) ~= nil
        or lowMsg:find("connection lost", 1, true) ~= nil
        or lowMsg:find("lost connection", 1, true) ~= nil
        or lowMsg:find("same account", 1, true) ~= nil
        or lowMsg:find("shut down", 1, true) ~= nil

    if looksLikeDisconnect then
        return "disconnect"
    end

    local recentTp = State.isTeleporting == true
        or (State.lastTeleportAttemptTime and (os.clock() - State.lastTeleportAttemptTime) < 15)

    local looksLikeTeleport = lowType:find("teleport", 1, true) ~= nil
        or lowCode:find("teleport", 1, true) ~= nil
        or (type(errCodeVal) == "number" and errCodeVal >= 768 and errCodeVal < 800)
        or lowMsg:find("teleport", 1, true) ~= nil
        or recentTp

    if looksLikeTeleport then
        return "teleport"
    end

    return "disconnect"
end

Utils.setupAutoRejoin = function()
    local S = State.S
    if State.rejoinHooked then return end; State.rejoinHooked = true
    pcall(function()
        local conn = Services.GuiService.ErrorMessageChanged:Connect(function()
            local errMsg = ""
            local errCodeVal = 0
            local errCodeName = ""
            local errTypeName = ""
            pcall(function() errMsg = Services.GuiService:GetErrorMessage() or "" end)
            pcall(function()
                local c = Services.GuiService:GetErrorCode()
                if c then
                    errCodeVal = c.Value or 0
                    errCodeName = c.Name or tostring(c)
                end
            end)
            pcall(function()
                local t = Services.GuiService:GetErrorType()
                if t then
                    errTypeName = t.Name or tostring(t)
                end
            end)

            local kind = classifyGuiError(errMsg, errCodeVal, errCodeName, errTypeName)
            if kind == "none" then
                return
            end
            if kind == "teleport" then
                Utils.restoreTeleportControls(errMsg ~= "" and errMsg or errCodeName)
                local displayMsg = (errMsg ~= "" and errMsg) or (errCodeName ~= "" and errCodeName) or "Teleport error"
                Utils.notify("[WASOR 5.2] Teleport message: " .. displayMsg .. " (UI preserved)", Color3.fromRGB(218, 170, 42))
                return
            end

            Utils.restoreTeleportControls(errMsg)
            local cfg = VH.Config
            if cfg and cfg.saveTeleportSession then
                pcall(cfg.saveTeleportSession, "auto_rejoin", S.AutoRejoin == true)
            end
            if S.AutoRejoin and S.AutoReinject then
                pcall(Utils.setupAutoReinject, true)
            end
            pcall(function()
                if VH.Cleanup and VH.Cleanup.cleanupAll then
                    VH.Cleanup.cleanupAll()
                end
            end)
            if S.AutoRejoin then
                task.spawn(function()
                    task.wait(5)
                    if S.AutoReinject then
                        pcall(Utils.setupAutoReinject, true)
                    end
                    pcall(function() Services.TeleportService:Teleport(game.PlaceId, Services.LP) end)
                end)
            end
        end)
        table.insert(S.Connections, conn)
    end)
    pcall(function()
        local tpFailConn = Services.TeleportService.TeleportInitFailed:Connect(function(player, result, err)
            if Services.LP and player and player ~= Services.LP then return end
            local detail = tostring((err and err ~= "" and err) or result or "Unknown error")
            Utils.restoreTeleportControls(detail)
            Utils.notify("[WASOR 5.2] Teleport Failed: " .. detail .. " (UI preserved)", Color3.fromRGB(218, 38, 38))
        end)
        table.insert(S.Connections, tpFailConn)
    end)
    pcall(function()
        if Services.LP and Services.LP.OnTeleport then
            local onTpConn = Services.LP.OnTeleport:Connect(function(tpState)
                if tpState == Enum.TeleportState.Started or tpState == Enum.TeleportState.InProgress or tpState == Enum.TeleportState.WaitingForServer then
                    State.isTeleporting = true
                    State.lastTeleportAttemptTime = os.clock()
                    local cfg = VH.Config
                    if cfg and cfg.saveTeleportSession then
                        pcall(cfg.saveTeleportSession, "teleport_event", true)
                    end
                    if S.AutoReinject and (not State.teleportQueued or (os.clock() - (State.lastAutoReinjectTime or 0)) > 0.75) then
                        Utils.setupAutoReinject(true)
                    end
                elseif tpState == Enum.TeleportState.Failed then
                    Utils.restoreTeleportControls("Teleport failed")
                    Utils.notify("[WASOR 5.2] Teleport Failed (UI preserved)", Color3.fromRGB(218, 38, 38))
                end
            end)
            table.insert(S.Connections, onTpConn)
        end
    end)
end

local function buildAutoReinjectPayload(loaderUrl, preferLocalDev)
    local urlStr = tostring(loaderUrl or "https://raw.githubusercontent.com/MizunoSync/WASOR/main/github_loader.lua")
    local altUrlStr = urlStr:gsub("/main/github_loader%.lua", "/refs/heads/main/github_loader.lua")
    if altUrlStr == urlStr then
        altUrlStr = "https://raw.githubusercontent.com/MizunoSync/WASOR/refs/heads/main/github_loader.lua"
    end
    local localFlag = (preferLocalDev == true) and "true" or "false"
    return string.format([[
        local waitFn = (task and task.wait) or wait
        local startClock = os.clock()
        while not game:IsLoaded() and (os.clock() - startClock) < 30 do
            waitFn(0.05)
        end
        local plrs = game:GetService("Players")
        local pClock = os.clock()
        while not plrs.LocalPlayer and (os.clock() - pClock) < 15 do
            waitFn(0.05)
        end
        waitFn(0.35)
        local shouldAbort = false
        pcall(function()
            if readfile and isfile and isfile("utility_hub_config.json") then
                local cfg = game:GetService("HttpService"):JSONDecode(readfile("utility_hub_config.json"))
                if type(cfg) == "table" and cfg.AutoReinject == false then
                    shouldAbort = true
                end
            end
        end)
        if shouldAbort then
            _G.WASOR_QRun = nil
            _G.WASOR_QRunAt = nil
            return
        end
        local hasLiveGui = (_G.WASOR_ScreenGui and _G.WASOR_ScreenGui.Parent ~= nil)
            and (_G.VoidHub and _G.VoidHub.UI and _G.VoidHub.UI.GetMainContainer and _G.VoidHub.UI.GetMainContainer() and _G.VoidHub.UI.GetMainContainer().Parent ~= nil)
        if (_G.WASOR_Loaded and hasLiveGui) or _G.WASOR_Loading or _G.WASOR_QueueRunning then
            _G.WASOR_QRun = nil
            _G.WASOR_QRunAt = nil
            return
        end
        _G.WASOR_QueueRunning = true
        _G.WASOR_FromAutoReinject = true
        local preferLocal = %s
        local body = nil
        local chunkName = "WASOR_AutoReinject"
        if preferLocal and isfile and readfile and isfile("WASOR/init.lua") then
            local okRead, localCode = pcall(readfile, "WASOR/init.lua")
            if okRead and type(localCode) == "string" and #localCode > 50 then
                body = localCode
                chunkName = "WASOR/init.lua"
            end
        end
        if not body then
            local genv = (type(getgenv) == "function") and getgenv() or nil
            local reqFn = (type(syn) == "table" and syn.request) or (type(http) == "table" and http.request) or http_request or request or (genv and (genv.request or genv.http_request or (type(genv.syn) == "table" and genv.syn.request) or (type(genv.http) == "table" and genv.http.request)))
            local urls = { %q, %q }
            for attempt = 1, 4 do
                for _, u in ipairs(urls) do
                    local okGet, res = pcall(function() return game:HttpGet(u, true) end)
                    if not (okGet and type(res) == "string" and #res > 50) then
                        okGet, res = pcall(function() return game:HttpGet(u) end)
                    end
                    if okGet and type(res) == "string" and #res > 50 then
                        body = res
                        break
                    end
                    if reqFn then
                        local okReq, reqRes = pcall(reqFn, { Url = u, Method = "GET" })
                        if okReq and type(reqRes) == "table" and type(reqRes.Body) == "string" and #reqRes.Body > 50 then
                            body = reqRes.Body
                            break
                        end
                    end
                end
                if body then break end
                waitFn(0.75)
            end
        end
        if not body and isfile and readfile then
            for _, fallbackPath in ipairs({ "WASOR/init.lua", "WASOR_Cache/github_loader.lua" }) do
                if isfile(fallbackPath) then
                    local okFb, fbCode = pcall(readfile, fallbackPath)
                    if okFb and type(fbCode) == "string" and #fbCode > 50 then
                        body = fbCode
                        chunkName = fallbackPath
                        break
                    end
                end
            end
        end
        if not body then
            _G.WASOR_QueueRunning = nil
            _G.WASOR_QRun = nil
            _G.WASOR_QRunAt = nil
            _G.WASOR_FromAutoReinject = nil
            warn("[WASOR Auto-Reinject] Failed to retrieve loader after teleport.")
            return
        end
        local fn, parseErr = loadstring(body, chunkName)
        if not fn then
            _G.WASOR_QueueRunning = nil
            _G.WASOR_QRun = nil
            _G.WASOR_QRunAt = nil
            _G.WASOR_FromAutoReinject = nil
            warn("[WASOR Auto-Reinject] Parse error: " .. tostring(parseErr))
            return
        end
        local runOk, runErr = pcall(fn)
        _G.WASOR_QueueRunning = nil
        _G.WASOR_QRun = nil
        _G.WASOR_QRunAt = nil
        if not runOk then
            _G.WASOR_FromAutoReinject = nil
            warn("[WASOR Auto-Reinject] Runtime error: " .. tostring(runErr))
        end
    ]], localFlag, urlStr, altUrlStr)
end

local function buildCompactAutoReinjectPayload(loaderUrl, preferLocalDev)
    local urlStr = tostring(loaderUrl or "https://raw.githubusercontent.com/MizunoSync/WASOR/main/github_loader.lua")
    local fbExpr = (preferLocalDev == true)
        and string.format("(isfile and readfile and isfile('WASOR/init.lua') and readfile('WASOR/init.lua')) or game:HttpGet(%q,true)", urlStr)
        or string.format("game:HttpGet(%q,true)", urlStr)
    return "if _G.WASOR_QRun and _G.WASOR_QRunAt and (os.clock()-_G.WASOR_QRunAt)<15 then return end;local g=_G.WASOR_ScreenGui and _G.WASOR_ScreenGui.Parent;if (_G.WASOR_Loaded and g) or _G.WASOR_Loading then return end;_G.WASOR_QRun=true;_G.WASOR_QRunAt=os.clock();task.spawn(function() local w=(task and task.wait) or wait;local t=os.clock();while not game:IsLoaded() and os.clock()-t<30 do w(0.1) end;local p=game:GetService('Players');local t2=os.clock();while not p.LocalPlayer and os.clock()-t2<15 do w(0.1) end;w(0.35);_G.WASOR_FromAutoReinject=true;local ok=false;if isfile and readfile and isfile('wasor_reinject.lua') then local f=loadstring(readfile('wasor_reinject.lua'),'WASOR_Reinject');if f then ok=pcall(f) end end;if not ok then local okh,c=pcall(function() return " .. fbExpr .. " end);if okh and type(c)=='string' and #c>50 and loadstring then local f=loadstring(c,'WASOR_FB');if f then ok=pcall(f) end end end;_G.WASOR_QRun=nil;_G.WASOR_QRunAt=nil end)"
end

Utils.setupAutoReinject = function(force)
    local S = State.S
    if not S then return false end

    if not S.AutoReinject then
        State.teleportQueued = false
        Utils.clearTeleportQueue()
        return false
    end

    local now = os.clock()
    if State.teleportQueued and not force then
        return true
    end
    if force and State.teleportQueued and State.lastAutoReinjectTime and (now - State.lastAutoReinjectTime) < 0.75 then
        return true
    end

    if State.isTeleporting then
        local cfg = VH.Config
        if cfg and cfg.saveTeleportSession then
            pcall(cfg.saveTeleportSession, "auto_reinject", true)
        end
    end

    local qot = resolveQueueOnTeleport()
    local isLocalDev = (_G.WASOR_LocalDevBuild == true)
    local loaderUrl = _G.WASOR_QueueLoaderUrl or "https://raw.githubusercontent.com/MizunoSync/WASOR/main/github_loader.lua"
    local fullCode = buildAutoReinjectPayload(loaderUrl, isLocalDev)
    local singleLineCode = buildCompactAutoReinjectPayload(loaderUrl, isLocalDev)

    if writefile then
        pcall(writefile, "wasor_reinject.lua", fullCode)
    end

    if qot then
        -- Never call clear_teleport_queue while AutoReinject is ON so in-flight OnTeleport queues cannot be wiped
        local okQueue = pcall(qot, singleLineCode)
        if not okQueue then
            okQueue = pcall(qot, fullCode)
        end
        if okQueue then
            pcall(function()
                if delfile and isfile and isfile("autoexec/WASOR.lua") then
                    delfile("autoexec/WASOR.lua")
                end
            end)
            State.teleportQueued = true
            State.lastAutoReinjectTime = os.clock()
            return true
        end
    end

    if writefile then
        local okWrite = pcall(function()
            if makefolder and isfolder and not isfolder("autoexec") then
                makefolder("autoexec")
            end
            writefile("autoexec/WASOR.lua", fullCode)
        end)
        State.teleportQueued = okWrite == true
        if okWrite then
            State.lastAutoReinjectTime = os.clock()
        end
        return okWrite == true
    else
        State.teleportQueued = false
        return false
    end
end

Utils.executeTeleport = function(opts)
    opts = opts or {}
    local placeId = tonumber(opts.placeId)
    local jobId = opts.jobId
    local btn = opts.button

    if not placeId or placeId <= 0 then
        Utils.notify("Invalid Place ID for teleport!", Color3.fromRGB(218, 38, 38))
        if opts.onRestore then pcall(opts.onRestore, "Invalid Place ID") end
        return false
    end

    if State.isTeleporting and State.lastTeleportAttemptTime and (os.clock() - State.lastTeleportAttemptTime) < 15 then
        Utils.notify("A teleport attempt is already in progress...", Color3.fromRGB(218, 170, 42))
        if opts.onRestore then pcall(opts.onRestore, "Teleport already in progress") end
        return false
    end

    State.teleportPendingRestores = State.teleportPendingRestores or {}
    if btn or opts.onRestore then
        local origText, origActive, origAuto, origColor
        if btn then
            pcall(function()
                origText = btn.Text
                origActive = btn.Active
                origAuto = btn.AutoButtonColor
                origColor = btn.BackgroundColor3
                btn.Active = false
                btn.AutoButtonColor = false
                if opts.pendingText then
                    btn.Text = opts.pendingText
                end
            end)
        end
        table.insert(State.teleportPendingRestores, function(reason)
            if btn and btn.Parent then
                pcall(function()
                    btn.Text = opts.restoreText or origText or btn.Text
                    btn.Active = (origActive ~= nil) and origActive or true
                    btn.AutoButtonColor = (origAuto ~= nil) and origAuto or true
                    if origColor then
                        btn.BackgroundColor3 = origColor
                    end
                end)
            end
            if opts.onRestore then
                pcall(opts.onRestore, reason)
            end
        end)
    end

    State.isTeleporting = true
    State.lastTeleportAttemptTime = os.clock()
    State.teleportToken = (State.teleportToken or 0) + 1
    local myToken = State.teleportToken

    if opts.notifyText then
        Utils.notify(opts.notifyText, opts.notifyColor or Color3.fromRGB(218, 170, 42))
    end
    local cfg = VH.Config
    if cfg and cfg.saveTeleportSession then
        pcall(cfg.saveTeleportSession, "execute_teleport", true)
    end
    Utils.setupAutoReinject(true)

    local function dispatchTeleport()
        local lp = Services.LP or Services.Players.LocalPlayer
        local ok, err = pcall(function()
            if jobId and jobId ~= "" then
                Services.TeleportService:TeleportToPlaceInstance(placeId, jobId, lp)
            else
                Services.TeleportService:Teleport(placeId, lp)
            end
        end)
        if not ok then
            Utils.restoreTeleportControls(tostring(err))
            Utils.notify("[WASOR 5.2] Teleport Failed: " .. tostring(err) .. " (UI preserved)", Color3.fromRGB(218, 38, 38))
            return false
        end
        task.delay(15, function()
            if State.isTeleporting and State.teleportToken == myToken then
                Utils.restoreTeleportControls("Teleport timed out")
                Utils.notify("[WASOR 5.2] Teleport timed out — controls restored (UI preserved)", Color3.fromRGB(218, 170, 42))
            end
        end)
        return true
    end

    if opts.delaySeconds and opts.delaySeconds > 0 then
        task.delay(opts.delaySeconds, function()
            if State.isTeleporting and State.teleportToken == myToken then
                dispatchTeleport()
            end
        end)
        return true
    end

    return dispatchTeleport()
end

Utils.teleportToPlace = function(placeId, opts)
    local cfg = {}
    if type(opts) == "table" then
        for k, v in pairs(opts) do cfg[k] = v end
    end
    cfg.placeId = placeId
    if not cfg.notifyText then
        cfg.notifyText = "Teleporting to Place " .. tostring(placeId) .. "..."
    end
    return Utils.executeTeleport(cfg)
end

Utils.teleportToPlaceInstance = function(placeId, jobId, opts)
    local cfg = {}
    if type(opts) == "table" then
        for k, v in pairs(opts) do cfg[k] = v end
    end
    cfg.placeId = placeId
    cfg.jobId = jobId
    return Utils.executeTeleport(cfg)
end

Utils.robloxGet = function(url)
    local proxies = { "roproxy.com", "roproxy.link", "setup.roproxy.com" }
    if url:find("roblox%.com") then
        for _, proxy in ipairs(proxies) do
            local cleanUrl = url:gsub("roblox%.com", proxy)
            local ok, res = pcall(function() return game:HttpGet(cleanUrl) end)
            if ok and res and type(res) == "string" and res ~= "" then
                local low = res:lower()
                if not low:find("access denied") and not low:find("too many requests") then return res end
            end
        end
    end
    local ok, res = pcall(function() return game:HttpGet(url) end)
    if ok and res then return res end
    return nil
end

local friendshipCache = {}
Utils.checkFriendship = function(userId)
    if friendshipCache[userId] ~= nil then return friendshipCache[userId] end
    local isFr = false; pcall(function() isFr = Services.LP:IsFriendsWith(userId) end)
    friendshipCache[userId] = isFr; return isFr
end

Utils.tweenTeleport = function(targetCFrame, speed, callback)
    local myChar = Services.LP.Character
    local myHRP = Utils.getHRP()
    local myHum = myChar and myChar:FindFirstChildOfClass("Humanoid")
    if not myHRP or not targetCFrame then return false end
    if myHum then myHum.Sit = false end

    local TweenService = Services.TweenService or game:GetService("TweenService")
    local distance = (targetCFrame.Position - myHRP.Position).Magnitude
    local tpSpeed = math.max(tonumber(speed) or 100, 10)
    local duration = math.clamp(distance / tpSpeed, 0.1, 15)

    if State.activeTeleportCleanup then
        pcall(State.activeTeleportCleanup, false)
        State.activeTeleportCleanup = nil
    elseif State.activeTeleportTween then
        pcall(function() State.activeTeleportTween:Cancel() end)
        State.activeTeleportTween = nil
    end

    local bv = Instance.new("BodyVelocity")
    bv.Name = "WASOR_TweenTP_BV"
    bv.MaxForce = Vector3.new(9e9, 9e9, 9e9)
    bv.Velocity = Vector3.zero
    bv.Parent = myHRP

    myHRP.Anchored = false
    myHRP.AssemblyLinearVelocity = Vector3.zero
    myHRP.AssemblyAngularVelocity = Vector3.zero

    local tweenInfo = TweenInfo.new(duration, Enum.EasingStyle.Linear, Enum.EasingDirection.Out)
    local tween = TweenService:Create(myHRP, tweenInfo, { CFrame = targetCFrame })
    State.activeTeleportTween = tween

    local noclipConn = nil
    local completedConn = nil
    local cleaned = false

    local function cleanup(success)
        if cleaned then return end
        cleaned = true
        if State.activeTeleportCleanup == cleanup then
            State.activeTeleportCleanup = nil
        end
        if State.activeTeleportTween == tween then
            State.activeTeleportTween = nil
        end
        if completedConn then
            pcall(function() completedConn:Disconnect() end)
            completedConn = nil
        end
        if noclipConn then
            pcall(function() noclipConn:Disconnect() end)
            noclipConn = nil
        end
        pcall(function() tween:Cancel() end)
        if bv and bv.Parent then
            pcall(function() bv:Destroy() end)
            bv = nil
        end
        pcall(function()
            if myHRP and myHRP.Parent then
                myHRP.Anchored = false
                myHRP.AssemblyLinearVelocity = Vector3.zero
                myHRP.AssemblyAngularVelocity = Vector3.zero
            end
            if myHum and myHum.Parent then
                myHum.PlatformStand = false
                myHum.Sit = false
                pcall(function()
                    myHum:ChangeState(Enum.HumanoidStateType.GettingUp)
                    task.defer(function()
                        if myHum and myHum.Parent then
                            myHum:ChangeState(Enum.HumanoidStateType.Running)
                        end
                    end)
                end)
            end
        end)
        if callback then pcall(callback, success == true) end
    end

    State.activeTeleportCleanup = cleanup

    noclipConn = Services.RunService.Stepped:Connect(function()
        if not State.activeTeleportTween or State.activeTeleportTween ~= tween then
            if noclipConn then noclipConn:Disconnect(); noclipConn = nil end
            return
        end
        if myChar and myChar.Parent then
            for _, part in ipairs(myChar:GetDescendants()) do
                if part:IsA("BasePart") then
                    part.CanCollide = false
                end
            end
        end
    end)

    completedConn = tween.Completed:Connect(function(playbackState)
        cleanup(playbackState == Enum.PlaybackState.Completed)
    end)

    tween:Play()
    return true
end

Utils.teleportToCFrame = function(targetCFrame, method, speed, callback)
    if method == "Tween TP" then
        return Utils.tweenTeleport(targetCFrame, speed, callback)
    end
    local myChar = Services.LP.Character; local myHRP = Utils.getHRP(); local myHum = myChar and myChar:FindFirstChildOfClass("Humanoid")
    if myHRP and targetCFrame then
        if myHum then myHum.Sit = false end
        myHRP.CFrame = targetCFrame
        myHRP.AssemblyLinearVelocity = Vector3.zero
        if callback then pcall(callback, true) end
        return true
    end
    return false
end

Utils.teleportToHRP = function(targetHRP, method, speed, callback)
    if not targetHRP then return false end
    local targetCF = targetHRP.CFrame + Vector3.new(0, 3, 0)
    return Utils.teleportToCFrame(targetCF, method, speed, callback)
end

Utils.spectatePlayer = function(target)
    if target and State.isFreecam and Utils.disableFreecam then
        Utils.disableFreecam()
    end
    State.currentSpectateTarget = target
    local CoreGui = (type(gethui) == "function" and gethui()) or Services.CoreGui or (Services.LP and Services.LP:FindFirstChild("PlayerGui"))
    local oldHud = CoreGui and CoreGui:FindFirstChild("WasorSpectateHud")
    if oldHud then oldHud:Destroy() end
    State.spectateHudSubLabel = nil

    if target and target.Character then
        local hum = target.Character:FindFirstChildOfClass("Humanoid")
        if hum then
            local cam = Services.Camera or (Services.Workspace and Services.Workspace.CurrentCamera)
            if cam then
                cam.CameraType = Enum.CameraType.Custom
                cam.CameraSubject = hum
            end

            local hud = Instance.new("ScreenGui")
            hud.Name = "WasorSpectateHud"
            hud.ResetOnSpawn = false
            hud.DisplayOrder = 998
            hud.Parent = CoreGui

            local frame = Instance.new("Frame")
            frame.Size = UDim2.new(0, 340, 0, 48)
            frame.Position = UDim2.new(0.5, -170, 1, -80)
            frame.BackgroundColor3 = Color3.fromRGB(20, 20, 24)
            frame.BorderSizePixel = 0
            frame.Parent = hud
            Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 8)
            local s = Instance.new("UIStroke")
            s.Color = State.currentThemeColor or Color3.fromRGB(141, 47, 196)
            s.Thickness = 1.5
            s.Parent = frame

            local av = Instance.new("ImageLabel")
            av.Size = UDim2.new(0, 36, 0, 36)
            av.Position = UDim2.new(0, 6, 0.5, -18)
            av.BackgroundColor3 = Color3.fromRGB(14, 14, 18)
            av.BorderSizePixel = 0
            av.Image = "rbxthumb://type=AvatarHeadShot&id=" .. tostring(target.UserId) .. "&w=150&h=150"
            av.Parent = frame
            Instance.new("UICorner", av).CornerRadius = UDim.new(0, 6)

            local info = Instance.new("Frame")
            info.Size = UDim2.new(1, -162, 1, 0)
            info.Position = UDim2.new(0, 48, 0, 0)
            info.BackgroundTransparency = 1
            info.Parent = frame

            local titleL = Instance.new("TextLabel")
            titleL.Size = UDim2.new(1, 0, 0, 16)
            titleL.Position = UDim2.new(0, 0, 0, 6)
            titleL.BackgroundTransparency = 1
            titleL.Font = Enum.Font.GothamBold
            titleL.Text = "SPECTATING: " .. target.DisplayName
            titleL.TextSize = 11
            titleL.TextColor3 = Color3.fromRGB(240, 240, 245)
            titleL.TextXAlignment = Enum.TextXAlignment.Left
            titleL.TextTruncate = Enum.TextTruncate.AtEnd
            titleL.Parent = info

            local subL = Instance.new("TextLabel")
            subL.Size = UDim2.new(1, 0, 0, 14)
            subL.Position = UDim2.new(0, 0, 0, 24)
            subL.BackgroundTransparency = 1
            subL.Font = Enum.Font.Gotham
            local tName = target.Team and target.Team.Name or "Neutral"
            subL.Text = string.format("@%s • %d/%d HP • %s", target.Name, math.floor(hum.Health), math.floor(hum.MaxHealth), tName)
            subL.TextSize = 9
            subL.TextColor3 = Color3.fromRGB(46, 204, 113)
            subL.TextXAlignment = Enum.TextXAlignment.Left
            subL.TextTruncate = Enum.TextTruncate.AtEnd
            subL.Parent = info
            State.spectateHudSubLabel = subL

            local btnPrev = Instance.new("TextButton")
            btnPrev.Size = UDim2.new(0, 26, 0, 26)
            btnPrev.Position = UDim2.new(1, -100, 0.5, -13)
            btnPrev.BackgroundColor3 = Color3.fromRGB(36, 36, 44)
            btnPrev.BorderSizePixel = 0
            btnPrev.Font = Enum.Font.GothamBold
            btnPrev.Text = "<"
            btnPrev.TextColor3 = Color3.fromRGB(255, 255, 255)
            btnPrev.TextSize = 12
            btnPrev.Parent = frame
            Instance.new("UICorner", btnPrev).CornerRadius = UDim.new(0, 4)

            local btnNext = Instance.new("TextButton")
            btnNext.Size = UDim2.new(0, 26, 0, 26)
            btnNext.Position = UDim2.new(1, -70, 0.5, -13)
            btnNext.BackgroundColor3 = Color3.fromRGB(36, 36, 44)
            btnNext.BorderSizePixel = 0
            btnNext.Font = Enum.Font.GothamBold
            btnNext.Text = ">"
            btnNext.TextColor3 = Color3.fromRGB(255, 255, 255)
            btnNext.TextSize = 12
            btnNext.Parent = frame
            Instance.new("UICorner", btnNext).CornerRadius = UDim.new(0, 4)

            local btnStop = Instance.new("TextButton")
            btnStop.Size = UDim2.new(0, 32, 0, 26)
            btnStop.Position = UDim2.new(1, -38, 0.5, -13)
            btnStop.BackgroundColor3 = Color3.fromRGB(218, 38, 38)
            btnStop.BorderSizePixel = 0
            btnStop.Font = Enum.Font.GothamBold
            btnStop.Text = "X"
            btnStop.TextColor3 = Color3.fromRGB(255, 255, 255)
            btnStop.TextSize = 11
            btnStop.Parent = frame
            Instance.new("UICorner", btnStop).CornerRadius = UDim.new(0, 4)

            local function cycleSpectate(dir)
                local plrs = Services.Players:GetPlayers()
                local otherPlrs = {}
                local curIdx = 1
                for _, p in ipairs(plrs) do
                    if p ~= Services.LP then
                        table.insert(otherPlrs, p)
                        if p == target then curIdx = #otherPlrs end
                    end
                end
                if #otherPlrs == 0 then return end
                local nextIdx = curIdx + dir
                if nextIdx < 1 then nextIdx = #otherPlrs end
                if nextIdx > #otherPlrs then nextIdx = 1 end
                Utils.spectatePlayer(otherPlrs[nextIdx])
            end

            btnPrev.MouseButton1Click:Connect(function() cycleSpectate(-1) end)
            btnNext.MouseButton1Click:Connect(function() cycleSpectate(1) end)
            btnStop.MouseButton1Click:Connect(function() Utils.spectatePlayer(nil) end)

            if VH.UI and VH.UI.refreshSpectateSelector then
                task.defer(VH.UI.refreshSpectateSelector)
            end
            return
        end
    end

    local cam = Services.Camera or (Services.Workspace and Services.Workspace.CurrentCamera)
    if cam then
        cam.CameraType = Enum.CameraType.Custom
        local myChar = Services.LP.Character
        local myHum = myChar and myChar:FindFirstChildOfClass("Humanoid")
        if myHum then cam.CameraSubject = myHum end
    end
    State.currentSpectateTarget = nil
    if VH.UI and VH.UI.refreshSpectateSelector then
        task.defer(VH.UI.refreshSpectateSelector)
    end
end

Utils.resetCameraToSelf = function() Utils.spectatePlayer(nil) end

Utils.enableFreecam = function()
    local S = State.S
    if State.isFreecam then return end
    if State.currentSpectateTarget then
        Utils.spectatePlayer(nil)
    end
    State.isFreecam = true
    if VH.UI and VH.UI.syncFreecamToggle then pcall(VH.UI.syncFreecamToggle, true) end

    local hrp = Utils.getHRP()
    if hrp then hrp.Anchored = true end

    local camera = Services.Camera or (Services.Workspace and Services.Workspace.CurrentCamera)
    if not camera then State.isFreecam = false; return end
    camera.CameraType = Enum.CameraType.Scriptable

    local rx, ry, _ = camera.CFrame:ToOrientation()
    local pitch = rx
    local yaw = ry
    local camPos = camera.CFrame.Position

    local moveInputs = { W = 0, S = 0, A = 0, D = 0, Space = 0, Ctrl = 0, Shift = 0 }

    local CoreGui = (type(gethui) == "function" and gethui()) or Services.CoreGui or (Services.LP and Services.LP:FindFirstChild("PlayerGui"))
    local oldHud = CoreGui and CoreGui:FindFirstChild("WasorFreecamHud")
    if oldHud then oldHud:Destroy() end

    local fHud = Instance.new("ScreenGui")
    fHud.Name = "WasorFreecamHud"
    fHud.ResetOnSpawn = false
    fHud.DisplayOrder = 999
    fHud.Parent = CoreGui

    local banner = Instance.new("Frame")
    banner.Size = UDim2.new(0, 390, 0, 36)
    banner.Position = UDim2.new(0.5, -195, 0, 16)
    banner.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
    banner.BorderSizePixel = 0
    banner.Parent = fHud
    Instance.new("UICorner", banner).CornerRadius = UDim.new(0, 6)
    local bStroke = Instance.new("UIStroke")
    bStroke.Color = State.currentThemeColor or Color3.fromRGB(141, 47, 196)
    bStroke.Thickness = 1.5
    bStroke.Parent = banner

    local bannerText = Instance.new("TextLabel")
    bannerText.Size = UDim2.new(1, -150, 1, 0)
    bannerText.Position = UDim2.new(0, 12, 0, 0)
    bannerText.BackgroundTransparency = 1
    bannerText.Font = Enum.Font.GothamBold
    bannerText.TextSize = 10
    bannerText.TextColor3 = Color3.fromRGB(240, 240, 245)
    bannerText.TextXAlignment = Enum.TextXAlignment.Left
    bannerText.Text = "FREECAM [WASD • RMB: Look • Shift: Boost]"
    bannerText.Parent = banner

    local tpBtn = Instance.new("TextButton")
    tpBtn.Size = UDim2.new(0, 64, 0, 24)
    tpBtn.Position = UDim2.new(1, -132, 0.5, -12)
    tpBtn.BackgroundColor3 = Color3.fromRGB(46, 204, 113)
    tpBtn.BorderSizePixel = 0
    tpBtn.Font = Enum.Font.GothamBold
    tpBtn.Text = "TP HERE"
    tpBtn.TextSize = 9
    tpBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    tpBtn.Parent = banner
    Instance.new("UICorner", tpBtn).CornerRadius = UDim.new(0, 4)

    tpBtn.MouseButton1Click:Connect(function()
        local myRoot = Utils.getHRP()
        local curCam = Services.Camera or (Services.Workspace and Services.Workspace.CurrentCamera)
        if myRoot and curCam then
            myRoot.CFrame = curCam.CFrame
            Utils.notify("Teleported character to camera position!", Color3.fromRGB(46, 204, 113))
        end
    end)

    local exitBtn = Instance.new("TextButton")
    exitBtn.Size = UDim2.new(0, 56, 0, 24)
    exitBtn.Position = UDim2.new(1, -62, 0.5, -12)
    exitBtn.BackgroundColor3 = Color3.fromRGB(218, 38, 38)
    exitBtn.BorderSizePixel = 0
    exitBtn.Font = Enum.Font.GothamBold
    exitBtn.Text = "EXIT"
    exitBtn.TextSize = 9
    exitBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    exitBtn.Parent = banner
    Instance.new("UICorner", exitBtn).CornerRadius = UDim.new(0, 4)

    exitBtn.MouseButton1Click:Connect(function()
        Utils.disableFreecam()
    end)

    local UIS = Services.UserInputService

    State.freecamInputBeganConn = UIS.InputBegan:Connect(function(input, gpe)
        if gpe then return end
        local key = input.KeyCode
        if key == Enum.KeyCode.W then moveInputs.W = 1
        elseif key == Enum.KeyCode.S then moveInputs.S = 1
        elseif key == Enum.KeyCode.A then moveInputs.A = 1
        elseif key == Enum.KeyCode.D then moveInputs.D = 1
        elseif key == Enum.KeyCode.Space then moveInputs.Space = 1
        elseif key == Enum.KeyCode.LeftControl or key == Enum.KeyCode.Q then moveInputs.Ctrl = 1
        elseif key == Enum.KeyCode.LeftShift then moveInputs.Shift = 1
        end
    end)

    State.freecamInputEndedConn = UIS.InputEnded:Connect(function(input)
        local key = input.KeyCode
        if key == Enum.KeyCode.W then moveInputs.W = 0
        elseif key == Enum.KeyCode.S then moveInputs.S = 0
        elseif key == Enum.KeyCode.A then moveInputs.A = 0
        elseif key == Enum.KeyCode.D then moveInputs.D = 0
        elseif key == Enum.KeyCode.Space then moveInputs.Space = 0
        elseif key == Enum.KeyCode.LeftControl or key == Enum.KeyCode.Q then moveInputs.Ctrl = 0
        elseif key == Enum.KeyCode.LeftShift then moveInputs.Shift = 0
        end
    end)

    State.freecamTouchConn = UIS.TouchMoved:Connect(function(touch, gpe)
        if gpe or not State.isFreecam then return end
        local curCam = Services.Camera or (Services.Workspace and Services.Workspace.CurrentCamera)
        local vpX = curCam and curCam.ViewportSize.X or 1000
        if touch.Position.X > (vpX * 0.35) then
            local sens = 0.0045
            yaw = yaw - touch.Delta.X * sens
            pitch = math.clamp(pitch - touch.Delta.Y * sens, -math.rad(88), math.rad(88))
        end
    end)

    local lastTick = os.clock()
    pcall(function() Services.RunService:UnbindFromRenderStep("VoidFreecamUpdate") end)
    Services.RunService:BindToRenderStep("VoidFreecamUpdate", Enum.RenderPriority.Camera.Value + 1, function()
        if not State.isFreecam or not State.uiRunning then return end
        local nowT = os.clock()
        local dt = math.clamp(nowT - lastTick, 0.001, 0.05)
        lastTick = nowT

        local curCam = Services.Camera or (Services.Workspace and Services.Workspace.CurrentCamera)
        if not curCam then return end
        if curCam.CameraType ~= Enum.CameraType.Scriptable then
            curCam.CameraType = Enum.CameraType.Scriptable
        end

        local isRmbDown = UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
        if isRmbDown then
            UIS.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
            local delta = UIS:GetMouseDelta()
            local sens = 0.003
            yaw = yaw - delta.X * sens
            pitch = math.clamp(pitch - delta.Y * sens, -math.rad(88), math.rad(88))
        else
            UIS.MouseBehavior = Enum.MouseBehavior.Default
        end

        local rotCFrame = CFrame.fromOrientation(pitch, yaw, 0)
        local upIn = (moveInputs.Space == 1 or State.mobileFlyUp) and 1 or 0
        local dnIn = (moveInputs.Ctrl == 1 or State.mobileFlyDown) and 1 or 0
        local rawX = moveInputs.D - moveInputs.A
        local rawZ = moveInputs.S - moveInputs.W
        if rawX == 0 and rawZ == 0 then
            local myHum = Utils.getHum()
            if myHum and myHum.MoveDirection.Magnitude > 0.05 then
                local flatLook = Vector3.new(curCam.CFrame.LookVector.X, 0, curCam.CFrame.LookVector.Z)
                local flatRight = Vector3.new(curCam.CFrame.RightVector.X, 0, curCam.CFrame.RightVector.Z)
                if flatLook.Magnitude > 0.01 and flatRight.Magnitude > 0.01 then
                    rawX = myHum.MoveDirection:Dot(flatRight.Unit)
                    rawZ = -myHum.MoveDirection:Dot(flatLook.Unit)
                end
            end
        end
        local rawMove = Vector3.new(rawX, upIn - dnIn, rawZ)
        if rawMove.Magnitude > 0 then
            rawMove = rawMove.Unit
        end

        local baseSpeed = S.FreecamSpeed or 60
        if moveInputs.Shift == 1 or State.mobileSprintHold then
            baseSpeed = baseSpeed * 2.2
        end

        local worldMove = (rotCFrame.RightVector * rawMove.X) + (Vector3.new(0, 1, 0) * rawMove.Y) + (rotCFrame.LookVector * (-rawMove.Z))
        camPos = camPos + worldMove * (baseSpeed * dt)

        curCam.CFrame = CFrame.new(camPos) * rotCFrame
    end)
end

Utils.disableFreecam = function()
    if not State.isFreecam then return end
    State.isFreecam = false
    if VH.UI and VH.UI.syncFreecamToggle then pcall(VH.UI.syncFreecamToggle, false) end

    pcall(function() Services.RunService:UnbindFromRenderStep("VoidFreecamUpdate") end)
    if State.freecamConnection then State.freecamConnection:Disconnect(); State.freecamConnection = nil end
    if State.freecamInputBeganConn then State.freecamInputBeganConn:Disconnect(); State.freecamInputBeganConn = nil end
    if State.freecamInputEndedConn then State.freecamInputEndedConn:Disconnect(); State.freecamInputEndedConn = nil end
    if State.freecamTouchConn then State.freecamTouchConn:Disconnect(); State.freecamTouchConn = nil end

    Services.UserInputService.MouseBehavior = Enum.MouseBehavior.Default
    local cam = Services.Camera or (Services.Workspace and Services.Workspace.CurrentCamera)
    if cam then
        cam.CameraType = Enum.CameraType.Custom
        local char = Services.LP.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if hum then cam.CameraSubject = hum end
    end

    local hrp = Utils.getHRP()
    if hrp then hrp.Anchored = false end

    local CoreGui = (type(gethui) == "function" and gethui()) or Services.CoreGui or (Services.LP and Services.LP:FindFirstChild("PlayerGui"))
    local oldHud = CoreGui and CoreGui:FindFirstChild("WasorFreecamHud")
    if oldHud then oldHud:Destroy() end
end

Utils.serverHop = function(sortOrder)
    local S = State.S
    Utils.notify("Fetching servers list...", Color3.fromRGB(218, 170, 42))
    task.spawn(function()
        local placeId = game.PlaceId
        local url = string.format("https://games.roblox.com/v1/games/%s/servers/Public?sortOrder=%s&limit=100", tostring(placeId), sortOrder or "Asc")
        local res = Utils.robloxGet(url)
        if res then
            local data = Services.HttpService:JSONDecode(res)
            if data and data.data then
                local possibleServers = {}
                for _, srv in ipairs(data.data) do
                    if srv.id ~= game.JobId and srv.playing and srv.playing < srv.maxPlayers then table.insert(possibleServers, srv) end
                end
                if #possibleServers > 0 then
                    local chosen = possibleServers[math.random(1, #possibleServers)]
                    Utils.teleportToPlaceInstance(placeId, chosen.id, {
                        notifyText = "Found server! Teleporting...",
                        notifyColor = Color3.fromRGB(50, 195, 75),
                        delaySeconds = 0.5
                    })
                else Utils.notify("No suitable server found!", Color3.fromRGB(218, 38, 38)) end
            else Utils.notify("No server data in list!", Color3.fromRGB(218, 38, 38)) end
        else Utils.notify("Failed to query Roblox servers proxy!", Color3.fromRGB(218, 38, 38)) end
    end)
end

Utils.teleportToRandom = function() Utils.serverHop("Asc") end
Utils.teleportToLowestPop = function() Utils.serverHop("Asc") end
Utils.teleportToHighestPop = function() Utils.serverHop("Desc") end

Utils.runExternalScript = function(name, url, optionalPlaceId)
    if optionalPlaceId and game.PlaceId ~= optionalPlaceId then Utils.notify("This script requires PlaceId " .. tostring(optionalPlaceId), Color3.fromRGB(218, 38, 38)); return end
    Utils.notify("Loading script: " .. name .. "...", Color3.fromRGB(218, 170, 42))
    task.spawn(function()
        local ok, err = pcall(function() loadstring(game:HttpGet(url))() end)
        if ok then Utils.notify("Loaded " .. name .. " successfully!", Color3.fromRGB(50, 195, 75))
        else Utils.notify("Failed to load " .. name .. ": " .. tostring(err), Color3.fromRGB(218, 38, 38)) end
    end)
end

Utils.removeOverhead = function(p)
    local S = State.S
    if S.OverheadPool and S.OverheadPool[p] then
        pcall(function() S.OverheadPool[p]:Destroy() end)
        S.OverheadPool[p] = nil
    end
    pcall(function()
        if p and p.Character then
            local head = p.Character:FindFirstChild("Head")
            if head then
                local tag = head:FindFirstChild("VoidOverheadTag")
                if tag then tag:Destroy() end
            end
        end
    end)
end

State.origDisplayDistTypes = State.origDisplayDistTypes or setmetatable({}, { __mode = "k" })

Utils.syncRobloxNametagVisibility = function()
    local S = State.S
    local hideForNames = (S.ESPNames == true) and (S.ShowNamesHideRoblox ~= false)
    local hideForOverheads = (S.OverheadInfo == true)
    local hideAllOthers = (S.HideNametags == true)

    for _, p in ipairs(Services.Players:GetPlayers()) do
        if p ~= Services.LP and p.Character then
            local hum = p.Character:FindFirstChildOfClass("Humanoid")
            if hum then
                local isTeammate = Services.LP and p.Team and Services.LP.Team and p.Team == Services.LP.Team
                local teamBlockedOver = hideForOverheads and S.OverheadTeamCheck and isTeammate
                local teamBlockedNames = hideForNames and S.ESPTeamCheck and isTeammate
                local shouldHide = hideAllOthers
                    or (hideForOverheads and not teamBlockedOver and hum.Health > 0)
                    or (hideForNames and not teamBlockedNames)
                pcall(function()
                    if shouldHide then
                        if State.origDisplayDistTypes[hum] == nil and hum.DisplayDistanceType ~= Enum.HumanoidDisplayDistanceType.None then
                            State.origDisplayDistTypes[hum] = hum.DisplayDistanceType
                        elseif State.origDisplayDistTypes[hum] == nil then
                            State.origDisplayDistTypes[hum] = Enum.HumanoidDisplayDistanceType.Viewer
                        end
                        if hum.DisplayDistanceType ~= Enum.HumanoidDisplayDistanceType.None then
                            hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
                        end
                    elseif State.origDisplayDistTypes[hum] ~= nil then
                        hum.DisplayDistanceType = State.origDisplayDistTypes[hum]
                        State.origDisplayDistTypes[hum] = nil
                    end
                end)
            end
        end
    end
end

Utils.createOverhead = function(p)
    local S = State.S
    if not S.OverheadInfo then return end
    if not p or p == Services.LP then return end
    local isTeammate = Services.LP and p.Team and Services.LP.Team and p.Team == Services.LP.Team
    if S.OverheadTeamCheck and isTeammate then
        Utils.removeOverhead(p)
        return
    end
    local char = p.Character
    if not char then return end
    local head = char:FindFirstChild("Head")
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not head or not hum or hum.Health <= 0 then
        Utils.removeOverhead(p)
        return
    end

    local maxDist = S.OverheadMaxDistance or 300
    local myRef = Utils.getHRP() or (Services.LP and Services.LP.Character and Services.LP.Character:FindFirstChild("Head"))
    local cam = Services.Camera or (Services.Workspace and Services.Workspace.CurrentCamera)
    local refPos = myRef and myRef.Position or (cam and cam.CFrame.Position)
    local playerDist = refPos and (head.Position - refPos).Magnitude or 0
    local withinRange = (playerDist <= maxDist)

    local bill = head:FindFirstChild("VoidOverheadTag")
    if not bill then
        bill = Instance.new("BillboardGui")
        bill.Name = "VoidOverheadTag"
        bill.Size = UDim2.new(0, 140, 0, 36)
        bill.StudsOffset = Vector3.new(0, 3, 0)
        bill.AlwaysOnTop = true
        bill.MaxDistance = math.huge
        bill.Enabled = withinRange
        bill.Adornee = head

        local bg = Instance.new("Frame")
        bg.Name = "BG"
        bg.Size = UDim2.new(1, 0, 1, 0)
        bg.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
        bg.BackgroundTransparency = 0.25
        bg.BorderSizePixel = 0
        bg.Parent = bill

        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(0, 4)
        corner.Parent = bg

        local stroke = Instance.new("UIStroke")
        stroke.Color = Color3.fromRGB(45, 45, 52)
        stroke.Thickness = 1
        stroke.Parent = bg

        local nameLbl = Instance.new("TextLabel")
        nameLbl.Name = "NameLbl"
        nameLbl.Size = UDim2.new(1, -8, 0, 16)
        nameLbl.Position = UDim2.new(0, 4, 0, 2)
        nameLbl.BackgroundTransparency = 1
        nameLbl.Font = Enum.Font.GothamBold
        nameLbl.TextSize = 10
        nameLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
        nameLbl.TextXAlignment = Enum.TextXAlignment.Center
        nameLbl.Text = p.DisplayName
        nameLbl.Parent = bg

        local barBg = Instance.new("Frame")
        barBg.Name = "BarBG"
        barBg.Size = UDim2.new(1, -8, 0, 4)
        barBg.Position = UDim2.new(0, 4, 0, 18)
        barBg.BackgroundColor3 = Color3.fromRGB(35, 35, 40)
        barBg.BorderSizePixel = 0
        barBg.Parent = bg

        local barCorner = Instance.new("UICorner")
        barCorner.CornerRadius = UDim.new(0, 2)
        barCorner.Parent = barBg

        local barFill = Instance.new("Frame")
        barFill.Name = "BarFill"
        barFill.Size = UDim2.new(math.clamp(hum.Health / math.max(1, hum.MaxHealth), 0, 1), 0, 1, 0)
        barFill.BackgroundColor3 = Color3.fromRGB(46, 204, 113)
        barFill.BorderSizePixel = 0
        barFill.Parent = barBg

        local fillCorner = Instance.new("UICorner")
        fillCorner.CornerRadius = UDim.new(0, 2)
        fillCorner.Parent = barFill

        local subLbl = Instance.new("TextLabel")
        subLbl.Name = "SubLbl"
        subLbl.Size = UDim2.new(1, -8, 0, 12)
        subLbl.Position = UDim2.new(0, 4, 0, 22)
        subLbl.BackgroundTransparency = 1
        subLbl.Font = Enum.Font.Gotham
        subLbl.TextSize = 9
        subLbl.TextColor3 = Color3.fromRGB(180, 180, 190)
        subLbl.TextXAlignment = Enum.TextXAlignment.Center
        subLbl.Text = string.format("%d HP | %d studs", math.floor(hum.Health), math.round(playerDist))
        subLbl.Parent = bg

        bill.Parent = head
        S.OverheadPool[p] = bill
    else
        local now = tick()
        local lastUp = bill:GetAttribute("LastUpdate") or 0
        if (now - lastUp) >= 0.1 then
            bill:SetAttribute("LastUpdate", now)
            bill.MaxDistance = math.huge
            bill.Enabled = withinRange
            local bg = bill:FindFirstChild("BG")
            if bg then
                local barBg = bg:FindFirstChild("BarBG")
                local barFill = barBg and barBg:FindFirstChild("BarFill")
                local hpPct = math.clamp(hum.Health / math.max(1, hum.MaxHealth), 0, 1)
                if barFill then
                    barFill.Size = UDim2.new(hpPct, 0, 1, 0)
                    barFill.BackgroundColor3 = Color3.fromRGB(math.floor(255 * (1 - hpPct)), math.floor(255 * hpPct), 0)
                end
                local subLbl = bg:FindFirstChild("SubLbl")
                if subLbl then
                    subLbl.Text = string.format("%d HP | %d studs", math.floor(hum.Health), math.round(playerDist))
                end
            end
        end
    end
end

Utils.refreshOverheads = function()
    local S = State.S
    if not S.OverheadInfo then
        if S.OverheadPool then
            for p, bill in pairs(S.OverheadPool) do
                pcall(function() bill:Destroy() end)
            end
            S.OverheadPool = {}
        end
        for _, p in ipairs(Services.Players:GetPlayers()) do
            pcall(function()
                if p.Character then
                    local head = p.Character:FindFirstChild("Head")
                    if head then
                        local tag = head:FindFirstChild("VoidOverheadTag")
                        if tag then tag:Destroy() end
                    end
                end
            end)
        end
    else
        for _, p in ipairs(Services.Players:GetPlayers()) do
            if p ~= Services.LP then
                Utils.createOverhead(p)
            end
        end
    end
    Utils.syncRobloxNametagVisibility()
end

Utils.updateFlyVelocity = function()
    local S = State.S
    local hrp = Utils.getHRP(); if not hrp then return end
    local hum = Utils.getHum()
    local bv = hrp:FindFirstChild("VoidFlyBV"); local bg = hrp:FindFirstChild("VoidFlyBG")
    if not bv or not bg then return end
    pcall(function() hrp.AssemblyAngularVelocity = Vector3.zero end)
    local dir = Vector3.zero; local cf = Services.Camera.CFrame; local fwd = cf.LookVector; local right = cf.RightVector
    if Services.UserInputService:IsKeyDown(Enum.KeyCode.W) then dir = dir + fwd end
    if Services.UserInputService:IsKeyDown(Enum.KeyCode.S) then dir = dir - fwd end
    if Services.UserInputService:IsKeyDown(Enum.KeyCode.A) then dir = dir - right end
    if Services.UserInputService:IsKeyDown(Enum.KeyCode.D) then dir = dir + right end
    if dir.Magnitude == 0 and hum and hum.MoveDirection.Magnitude > 0.05 then
        local flatLook = Vector3.new(fwd.X, 0, fwd.Z)
        local flatRight = Vector3.new(right.X, 0, right.Z)
        if flatLook.Magnitude > 0.01 and flatRight.Magnitude > 0.01 then
            dir = (fwd * hum.MoveDirection:Dot(flatLook.Unit)) + (right * hum.MoveDirection:Dot(flatRight.Unit))
        end
    end
    if Services.UserInputService:IsKeyDown(Enum.KeyCode.Space) or State.mobileFlyUp then dir = dir + Vector3.new(0, 1, 0) end
    if Services.UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or State.mobileFlyDown then dir = dir - Vector3.new(0, 1, 0) end
    bv.Velocity = (dir.Magnitude > 0) and (dir.Unit * S.FlySpeed) or Vector3.zero; bg.CFrame = cf
end

Utils.flyOn = function()
    local char = Utils.getChar(); local hrp = Utils.getHRP(); local hum = Utils.getHum()
    if not char or not hrp or not hum then return end
    hum.PlatformStand = true
    pcall(function() if hrp:FindFirstChild("VoidFlyBV") then hrp.VoidFlyBV:Destroy() end; if hrp:FindFirstChild("VoidFlyBG") then hrp.VoidFlyBG:Destroy() end end)
    local bv = Instance.new("BodyVelocity"); bv.Name = "VoidFlyBV"; bv.MaxForce = Vector3.new(9e9, 9e9, 9e9); bv.Velocity = Vector3.zero; bv.Parent = hrp
    local bg = Instance.new("BodyGyro"); bg.Name = "VoidFlyBG"; bg.MaxTorque = Vector3.new(9e9, 9e9, 9e9); bg.D = 100; bg.Parent = hrp
end

Utils.flyOff = function()
    local char = Utils.getChar(); local hrp = Utils.getHRP(); local hum = Utils.getHum()
    if hum then hum.PlatformStand = false end
    if hrp then pcall(function() if hrp:FindFirstChild("VoidFlyBV") then hrp.VoidFlyBV:Destroy() end; if hrp:FindFirstChild("VoidFlyBG") then hrp.VoidFlyBG:Destroy() end end) end
end

Utils.enableGhostMode = function()
    local S = State.S
    local myChar = Services.LP.Character
    local myHRP = myChar and (myChar:FindFirstChild("HumanoidRootPart") or myChar:FindFirstChild("Torso") or myChar.PrimaryPart)
    local myHum = myChar and myChar:FindFirstChildOfClass("Humanoid")
    if not myHRP or not myHum then return end

    S.GhostParkedCFrame = myHRP.CFrame

    myHRP.Anchored = true
    myHRP.AssemblyLinearVelocity = Vector3.zero
    myHRP.AssemblyAngularVelocity = Vector3.zero

    pcall(function()
        myChar.Archivable = true
        local ghost = myChar:Clone()
        ghost.Name = "WASOR_GhostAvatar"

        for _, desc in ipairs(ghost:GetDescendants()) do
            if desc:IsA("LuaSourceContainer") or desc:IsA("Script") or desc:IsA("LocalScript") then
                desc:Destroy()
            elseif desc:IsA("BodyMover") or desc:IsA("Constraint") or desc:IsA("Attachment") then
                pcall(function() desc:Destroy() end)
            elseif desc:IsA("BasePart") then
                desc.Anchored = true
                desc.CanCollide = false
                desc.CanTouch = false
                desc.CanQuery = false
                desc.Transparency = 0.5
                desc.Material = Enum.Material.Neon
            elseif desc:IsA("Decal") then
                desc.Transparency = 0.5
            elseif desc:IsA("Humanoid") then
                desc.PlatformStand = true
                pcall(function() desc.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None end)
                pcall(function() desc.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff end)
            end
        end

        local ghostHRP = ghost:FindFirstChild("HumanoidRootPart") or ghost.PrimaryPart or ghost:FindFirstChild("Torso")
        local ghostHum = ghost:FindFirstChildOfClass("Humanoid")
        if ghostHRP then
            ghostHRP.CFrame = S.GhostParkedCFrame
            ghostHRP.Anchored = true
        end

        ghost.Parent = Services.Workspace
        State.activeGhostModel = ghost

        if ghostHum then
            Services.Camera.CameraSubject = ghostHum
        elseif ghostHRP then
            Services.Camera.CameraSubject = ghostHRP
        end

        local UIS = Services.UserInputService
        State.ghostStepConn = Services.RunService.RenderStepped:Connect(function(dt)
            if not S.GhostMode or not State.activeGhostModel or not State.activeGhostModel.Parent then
                return
            end
            local gHRP = State.activeGhostModel:FindFirstChild("HumanoidRootPart") or State.activeGhostModel.PrimaryPart
            if not gHRP then return end

            local camCF = Services.Camera.CFrame
            local moveDir = Vector3.zero
            if UIS:IsKeyDown(Enum.KeyCode.W) then moveDir = moveDir + camCF.LookVector end
            if UIS:IsKeyDown(Enum.KeyCode.S) then moveDir = moveDir - camCF.LookVector end
            if UIS:IsKeyDown(Enum.KeyCode.A) then moveDir = moveDir - camCF.RightVector end
            if UIS:IsKeyDown(Enum.KeyCode.D) then moveDir = moveDir + camCF.RightVector end
            if moveDir.Magnitude == 0 and myHum and myHum.MoveDirection.Magnitude > 0.05 then
                local flatLook = Vector3.new(camCF.LookVector.X, 0, camCF.LookVector.Z)
                local flatRight = Vector3.new(camCF.RightVector.X, 0, camCF.RightVector.Z)
                if flatLook.Magnitude > 0.01 and flatRight.Magnitude > 0.01 then
                    moveDir = (camCF.LookVector * myHum.MoveDirection:Dot(flatLook.Unit)) + (camCF.RightVector * myHum.MoveDirection:Dot(flatRight.Unit))
                end
            end
            if UIS:IsKeyDown(Enum.KeyCode.Space) or State.mobileFlyUp then moveDir = moveDir + Vector3.new(0, 1, 0) end
            if UIS:IsKeyDown(Enum.KeyCode.LeftShift) or UIS:IsKeyDown(Enum.KeyCode.LeftControl) or State.mobileFlyDown then moveDir = moveDir - Vector3.new(0, 1, 0) end

            if moveDir.Magnitude > 0.01 then
                local speed = (S.GhostSpeed or 60) * (State.mobileSprintHold and 1.8 or 1)
                gHRP.CFrame = gHRP.CFrame + (moveDir.Unit * (speed * dt))
            end
        end)
    end)

    Utils.notify("Ghost Mode ON: Body stationary, control ghost!", Color3.fromRGB(50, 195, 75))
end

Utils.disableGhostMode = function()
    local S = State.S
    local myChar = Services.LP.Character
    local myHRP = myChar and (myChar:FindFirstChild("HumanoidRootPart") or myChar:FindFirstChild("Torso") or myChar.PrimaryPart)
    local myHum = myChar and myChar:FindFirstChildOfClass("Humanoid")

    if State.ghostStepConn then
        pcall(function() State.ghostStepConn:Disconnect() end)
        State.ghostStepConn = nil
    end

    local ghostEndCF = nil
    if State.activeGhostModel and State.activeGhostModel.Parent then
        local gHRP = State.activeGhostModel:FindFirstChild("HumanoidRootPart") or State.activeGhostModel.PrimaryPart
        if gHRP then
            ghostEndCF = gHRP.CFrame
        end
        pcall(function() State.activeGhostModel:Destroy() end)
        State.activeGhostModel = nil
    end

    if myHum then
        Services.Camera.CameraSubject = myHum
        myHum.PlatformStand = false
        if State.ghostOriginalDisplayNameType then
            myHum.DisplayDistanceType = State.ghostOriginalDisplayNameType
        else
            myHum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
        end
        State.ghostOriginalDisplayNameType = nil
    end

    if myHRP then
        myHRP.Anchored = false
        if (S.GhostTeleportToEnd ~= false) and ghostEndCF then
            myHRP.CFrame = ghostEndCF
            myHRP.AssemblyLinearVelocity = Vector3.zero
            myHRP.AssemblyAngularVelocity = Vector3.zero
            Utils.notify("Ghost Mode OFF: Teleported to ghost location!", Color3.fromRGB(50, 195, 75))
        elseif S.GhostParkedCFrame then
            myHRP.CFrame = S.GhostParkedCFrame
            myHRP.AssemblyLinearVelocity = Vector3.zero
            myHRP.AssemblyAngularVelocity = Vector3.zero
            Utils.notify("Ghost Mode OFF: Returned to origin", Color3.fromRGB(218, 170, 42))
        else
            Utils.notify("Ghost Mode OFF", Color3.fromRGB(218, 170, 42))
        end
        S.GhostParkedCFrame = nil
    end
    S.Fly = false; Utils.flyOff(); S.NoClip = false
end

local visRaycastParams = RaycastParams.new()
visRaycastParams.FilterType = Enum.RaycastFilterType.Exclude
visRaycastParams.IgnoreWater = true

Utils.isPartVisible = function(part, char)
    if not part or not part.Parent then return false end
    local cam = Services.Camera or (Services.Workspace and Services.Workspace.CurrentCamera)
    if not cam then return false end
    local origin = cam.CFrame.Position
    local destination = part.Position
    local direction = destination - origin
    if direction.Magnitude == 0 then return true end

    local filterList = {}
    if Services.LP and Services.LP.Character then
        table.insert(filterList, Services.LP.Character)
    end
    if char then
        table.insert(filterList, char)
    end
    visRaycastParams.FilterDescendantsInstances = filterList
    local result = Services.Workspace:Raycast(origin, direction, visRaycastParams)
    return result == nil
end

Utils.getAimbotTargetPart = function(char)
    if not char then return nil end
    local S = State.S
    if S.AimbotPart == "Head" then return char:FindFirstChild("Head")
    elseif S.AimbotPart == "Torso" then return char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")
    elseif S.AimbotPart == "Random" then
        local parts = {}
        local head = char:FindFirstChild("Head")
        local torso = char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")
        if head then table.insert(parts, head) end
        if torso then table.insert(parts, torso) end
        if #parts > 0 then return parts[math.random(1, #parts)] end
    end
    return char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart")
end

Utils.getAimbotTarget = function()
    local S = State.S
    local cam = Services.Camera or (Services.Workspace and Services.Workspace.CurrentCamera)
    if not cam then return nil end
    local bestTarget = nil
    local closestDist = S.AimbotFOV
    local center = Vector2.new(cam.ViewportSize.X / 2, cam.ViewportSize.Y / 2)

    for _, p in ipairs(Services.Players:GetPlayers()) do
        if p == Services.LP then continue end
        if S.AimbotTeamCheck and p.Team == Services.LP.Team then continue end
        if S.AimbotIgnoreFriends and Utils.checkFriendship(p.UserId) then continue end
        local char = p.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if not char or not hum or hum.Health <= 0 then continue end
        local part = Utils.getAimbotTargetPart(char)
        if not part or not part.Parent then continue end
        if S.AimbotVisibility and not Utils.isPartVisible(part, char) then continue end
        local sp, onScreen = cam:WorldToViewportPoint(part.Position)
        if not onScreen or sp.Z <= 0 then continue end
        local dist = (Vector2.new(sp.X, sp.Y) - center).Magnitude
        if dist < closestDist then
            closestDist = dist
            bestTarget = part
        end
    end
    return bestTarget
end

Utils.getBoundingBox = function(char)
    if not char then return nil end
    local hrp = char.PrimaryPart or char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso")
    if not hrp then return nil end
    local cam = Services.Camera or (Services.Workspace and Services.Workspace.CurrentCamera)
    if not cam then return nil end
    local hrPos = hrp.Position
    local topSp, topOnScreen = cam:WorldToViewportPoint(hrPos + Vector3.new(0, 3, 0))
    if topSp.Z <= 0 then return nil end
    local botSp, botOnScreen = cam:WorldToViewportPoint(hrPos - Vector3.new(0, 3.5, 0))
    local height = math.abs(topSp.Y - botSp.Y)
    local width = height * 0.6
    return { Vector2.new(topSp.X - width/2, topSp.Y), Vector2.new(topSp.X + width/2, botSp.Y) }
end

Utils.toggleNo3DRenderCover = function(enable)
    local S = State.S
    local CoreGui = Services.CoreGui or Services.LP:WaitForChild("PlayerGui")

    if not enable then
        pcall(function() Services.RunService:Set3dRenderingEnabled(true) end)

        if State.previousFPSCap and setfpscap then
            pcall(function() setfpscap(State.previousFPSCap) end)
            State.previousFPSCap = nil
        end

        if State.previousQualityLevel then
            pcall(function() settings().Rendering.QualityLevel = State.previousQualityLevel end)
            State.previousQualityLevel = nil
        end

        if State.previousGlobalShadows ~= nil then
            pcall(function() Services.Lighting.GlobalShadows = State.previousGlobalShadows end)
            State.previousGlobalShadows = nil
        end

        if State.disabledLightingFX then
            for fx, wasEnabled in pairs(State.disabledLightingFX) do
                pcall(function() if fx and fx.Parent then fx.Enabled = wasEnabled end end)
            end
            State.disabledLightingFX = nil
        end

        if State.previousTerrainWater then
            local terrain = Services.Workspace:FindFirstChildOfClass("Terrain") or Services.Workspace.Terrain
            if terrain then
                pcall(function()
                    terrain.WaterWaveSize = State.previousTerrainWater.WaveSize or 0.15
                    terrain.WaterWaveSpeed = State.previousTerrainWater.WaveSpeed or 10
                    terrain.WaterReflectance = State.previousTerrainWater.Reflectance or 1
                end)
            end
            State.previousTerrainWater = nil
        end

        if State.no3DCoverGui then
            pcall(function() State.no3DCoverGui:Destroy() end)
            State.no3DCoverGui = nil
        end
        State.no3DStatsRunning = false
        return
    end

    pcall(function() Services.RunService:Set3dRenderingEnabled(false) end)

    if setfpscap then
        local currentCap = (getfpscap and getfpscap()) or S.FPSCap or 60
        if currentCap > 20 then
            State.previousFPSCap = currentCap
        end
        if S.No3DRenderCapFPS then
            pcall(function() setfpscap(S.No3DRenderTargetFPS or 15) end)
        end
    end

    if S.No3DRenderReduceQuality then
        pcall(function()
            State.previousQualityLevel = settings().Rendering.QualityLevel
            settings().Rendering.QualityLevel = 1
        end)
    end

    pcall(function()
        if State.previousGlobalShadows == nil then
            State.previousGlobalShadows = Services.Lighting.GlobalShadows
        end
        Services.Lighting.GlobalShadows = false

        State.disabledLightingFX = {}
        for _, fx in ipairs(Services.Lighting:GetChildren()) do
            if fx:IsA("PostEffect") or fx:IsA("BlurEffect") or fx:IsA("BloomEffect") or fx:IsA("ColorCorrectionEffect") or fx:IsA("SunRaysEffect") or fx:IsA("DepthOfFieldEffect") or fx:IsA("Atmosphere") then
                State.disabledLightingFX[fx] = fx.Enabled
                fx.Enabled = false
            end
        end

        local terrain = Services.Workspace:FindFirstChildOfClass("Terrain") or Services.Workspace.Terrain
        if terrain and not State.previousTerrainWater then
            State.previousTerrainWater = {
                WaveSize = terrain.WaterWaveSize,
                WaveSpeed = terrain.WaterWaveSpeed,
                Reflectance = terrain.WaterReflectance
            }
            terrain.WaterWaveSize = 0
            terrain.WaterWaveSpeed = 0
            terrain.WaterReflectance = 0
        end
    end)

    if State.no3DCoverGui then
        pcall(function() State.no3DCoverGui:Destroy() end)
        State.no3DCoverGui = nil
    end

    if S.No3DRenderDisableCover then
        return
    end

    local gui = Instance.new("ScreenGui")
    gui.Name = "VoidNo3DCoverGui"
    gui.DisplayOrder = -100
    gui.IgnoreGuiInset = true
    gui.ResetOnSpawn = false

    local bgFrame = Instance.new("Frame")
    bgFrame.Name = "BlackBackground"
    bgFrame.Size = UDim2.new(1, 0, 1, 0)
    bgFrame.Position = UDim2.new(0, 0, 0, 0)
    bgFrame.BackgroundColor3 = Color3.fromRGB(8, 8, 12)
    bgFrame.BackgroundTransparency = 0
    bgFrame.BorderSizePixel = 0
    bgFrame.Parent = gui

    local rawAssetId = (S.No3DRenderCustomCover and S.No3DRenderCustomCover ~= "") and S.No3DRenderCustomCover or "6723684726"
    local assetId = rawAssetId:match("%d+") or "6723684726"
    local imgLabel = Instance.new("ImageLabel")
    imgLabel.Name = "CoverImage"
    imgLabel.Size = UDim2.new(1, 0, 1, 0)
    imgLabel.Position = UDim2.new(0, 0, 0, 0)
    imgLabel.BackgroundTransparency = 1
    imgLabel.Image = "rbxassetid://" .. assetId
    imgLabel.ScaleType = Enum.ScaleType.Fit
    imgLabel.Parent = bgFrame

    local statusLabel = Instance.new("TextLabel")
    statusLabel.Name = "StatusText"
    statusLabel.Size = UDim2.new(1, 0, 0, 30)
    statusLabel.Position = UDim2.new(0, 0, 1, -40)
    statusLabel.BackgroundTransparency = 1
    statusLabel.Font = Enum.Font.GothamBold
    statusLabel.TextSize = 13
    statusLabel.TextColor3 = Color3.fromRGB(150, 150, 160)
    statusLabel.Text = "3D Rendering Paused (No 3D Rendering)"
    statusLabel.Parent = bgFrame

    pcall(function()
        if gethui then
            gui.Parent = gethui()
        elseif syn and syn.protect_gui then
            syn.protect_gui(gui)
            gui.Parent = CoreGui
        else
            gui.Parent = CoreGui
        end
    end)

    State.no3DCoverGui = gui
    State.no3DStatsRunning = true

    task.spawn(function()
        local startTime = os.time()
        while State.no3DStatsRunning and State.no3DCoverGui and S.No3DRender do
            task.wait(1)
            pcall(function()
                if not statusLabel or not statusLabel.Parent then return end
                local elapsed = os.time() - startTime
                local mins = math.floor(elapsed / 60)
                local secs = elapsed % 60
                local mem = 0
                if Services.Stats and Services.Stats.GetTotalMemoryUsageMb then
                    mem = math.floor(Services.Stats:GetTotalMemoryUsageMb())
                end
                statusLabel.Text = string.format("3D Rendering Paused | FPS Cap: %d | Mem: %d MB | Active: %02d:%02d", S.No3DRenderTargetFPS or 15, mem, mins, secs)
            end)
        end
    end)
end

VH.Utils = Utils
return Utils
