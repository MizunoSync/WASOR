local VH = _G.VoidHub
local Services = VH.Services
local State = VH.State
local S = State.S
local Utils = VH.Utils
local UI = VH.UI

local Players = Services.Players
local RunService = Services.RunService
local UserInputService = Services.UserInputService
local Workspace = Services.Workspace
local LP = Services.LP

local getHRP = Utils.getHRP
local getHum = Utils.getHum
local notify = Utils.notify
local registerModule = UI.registerModule
local addToggleOption = UI.addToggleOption
local addDropdownOption = UI.addDropdownOption
local addTextboxOption = UI.addTextboxOption
local addKeybindOption = UI.addKeybindOption
local addButtonOption = UI.addButtonOption
local addInfoRowOption = UI.addInfoRowOption
local saveConfig = VH.Config.saveConfig

local APPROACH_SPEED = 105.0
local UNDERGROUND_DEPTH = 4.2
local CLOSE_RANGE_STUDS = 6.5
local PLATFORM_PROPS = PhysicalProperties.new(2.5, 2.0, 0.0, 100.0, 100.0)

local SPEED_MODES = {
    { label = "Fast (34)", speed = 34.0, height = 36.0 },
    { label = "Turbo (60)", speed = 60.0, height = 55.0 },
    { label = "Ultra (105)", speed = 105.0, height = 90.0 },
    { label = "Smooth (18)", speed = 18.0, height = 25.0 }
}

local isBusy = false
local isLaidDown = false
local isHoldingLift = false
local isSolidPlatform = false
local smoothGoalPos = Vector3.zero
local lockedTargetPlayer = nil

local flyPosition = nil
local flyGyro = nil
local skypushConns = {}
local originalProps = setmetatable({}, { __mode = "k" })
local statusRow = nil
local hudGui = nil

local function getTargetSoleY(targetHum, targetHRP)
    local legOffset = 3.0
    if targetHum.RigType ~= Enum.HumanoidRigType.R6 then
        local hipHeight = targetHum.HipHeight
        if hipHeight > 0 then
            legOffset = hipHeight + (targetHRP.Size.Y * 0.5)
        end
    end
    return targetHRP.Position.Y - legOffset
end

local function getFloorY(pos, targetChar)
    local char = Utils.getChar()
    local rayParams = RaycastParams.new()
    rayParams.FilterType = Enum.RaycastFilterType.Exclude
    rayParams.FilterDescendantsInstances = { char, targetChar }
    local result = Workspace:Raycast(pos + Vector3.new(0, 3, 0), Vector3.new(0, -85, 0), rayParams)
    if result then return result.Position.Y end
    return pos.Y - 3.0
end

local function getTargetProximity(hrp, targetHRP, targetHum)
    local myPos = hrp.Position
    local targetPos = targetHRP.Position
    local soleY = getTargetSoleY(targetHum, targetHRP)
    local myBackTopY = myPos.Y + (hrp.Size.Z * 0.5)
    local dx = targetPos.X - myPos.X
    local dy = targetPos.Y - myPos.Y
    local dz = targetPos.Z - myPos.Z
    local dist3D = math.sqrt(dx * dx + dy * dy + dz * dz)
    local horizDist = math.sqrt(dx * dx + dz * dz)
    local verticalGap = soleY - myBackTopY
    return dist3D, horizDist, verticalGap, soleY
end

local function applyPlatformPhysics(enable)
    local char = Utils.getChar()
    if not char then return end
    for _, desc in ipairs(char:GetDescendants()) do
        if desc:IsA("BasePart") then
            if enable then
                if originalProps[desc] == nil then
                    originalProps[desc] = desc.CustomPhysicalProperties or PhysicalProperties.new(desc.Material)
                end
                desc.CustomPhysicalProperties = PLATFORM_PROPS
            else
                local saved = originalProps[desc]
                if saved then
                    desc.CustomPhysicalProperties = saved
                end
            end
        end
    end
    if not enable then table.clear(originalProps) end
end

local function setAnimateEnabled(enabled)
    local char = Utils.getChar()
    local hum = getHum()
    if not char or not hum then return end
    local animateScript = char:FindFirstChild("Animate")
    if animateScript and animateScript:IsA("LocalScript") then
        animateScript.Enabled = enabled
    end
    local animator = hum:FindFirstChildOfClass("Animator")
    if animator and not enabled then
        for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
            pcall(function() track:Stop(0) end)
        end
    end
end

local function setProneHumanoidStates(active)
    local hum = getHum()
    if not hum then return end
    local disabledStates = {
        Enum.HumanoidStateType.FallingDown,
        Enum.HumanoidStateType.Ragdoll,
        Enum.HumanoidStateType.Freefall,
        Enum.HumanoidStateType.Climbing,
        Enum.HumanoidStateType.Swimming
    }
    for _, st in ipairs(disabledStates) do
        pcall(function() hum:SetStateEnabled(st, not active) end)
    end
    if active then
        hum.PlatformStand = true
        hum.AutoRotate = false
        pcall(function() hum:ChangeState(Enum.HumanoidStateType.Physics) end)
    else
        hum.PlatformStand = false
        hum.AutoRotate = true
        pcall(function() hum:ChangeState(Enum.HumanoidStateType.GettingUp) end)
    end
end

local function detachFlyControllers()
    if flyPosition then pcall(function() flyPosition:Destroy() end); flyPosition = nil end
    if flyGyro then pcall(function() flyGyro:Destroy() end); flyGyro = nil end
end

local function attachFlyControllers()
    local hrp = getHRP()
    if not hrp then return end
    if not flyPosition or flyPosition.Parent ~= hrp then
        flyPosition = Instance.new("BodyPosition")
        flyPosition.Name = "WASOR_SkyPush_BP"
        flyPosition.MaxForce = Vector3.new(9e9, 9e9, 9e9)
        flyPosition.P = 55000
        flyPosition.D = 1850
        flyPosition.Position = hrp.Position
        flyPosition.Parent = hrp
    end
    if not flyGyro or flyGyro.Parent ~= hrp then
        flyGyro = Instance.new("BodyGyro")
        flyGyro.Name = "WASOR_SkyPush_BG"
        flyGyro.MaxTorque = Vector3.new(9e9, 9e9, 9e9)
        flyGyro.P = 65000
        flyGyro.D = 1600
        flyGyro.Parent = hrp
    end
end

local function getTargetPlayer()
    local query = (S.SkyPushTargetName or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if query ~= "" then
        local direct = Players:FindFirstChild(query)
        if direct and direct ~= LP and direct.Parent == Players then
            lockedTargetPlayer = direct
            return direct
        end
        local explicit = Utils.findPlayer(query, false)
        if explicit and explicit ~= LP and explicit.Parent == Players then
            lockedTargetPlayer = explicit
            return explicit
        end
        lockedTargetPlayer = nil
        return nil
    end
    if lockedTargetPlayer and lockedTargetPlayer ~= LP and lockedTargetPlayer.Parent == Players and lockedTargetPlayer.Character then
        local hrp = lockedTargetPlayer.Character:FindFirstChild("HumanoidRootPart")
        local hum = lockedTargetPlayer.Character:FindFirstChildOfClass("Humanoid")
        if hrp and hum and hum.Health > 0 then
            return lockedTargetPlayer
        end
    end
    local closest = Utils.getClosestPlayer()
    lockedTargetPlayer = closest
    return closest
end

local function setLayProne(enable)
    local char, hum, hrp = Utils.getChar(), getHum(), getHRP()
    if not char or not hum or not hrp then
        isLaidDown = false
        isBusy = false
        detachFlyControllers()
        return
    end

    if enable then
        isLaidDown = true
        isSolidPlatform = true
        smoothGoalPos = hrp.Position
        hrp.Anchored = false
        setProneHumanoidStates(true)
        setAnimateEnabled(false)
        applyPlatformPhysics(true)
        attachFlyControllers()
        local _, yaw, _ = hrp.CFrame:ToOrientation()
        local proneRot = CFrame.Angles(0, yaw, 0) * CFrame.Angles(math.rad(-90), 0, 0)
        if flyGyro then flyGyro.CFrame = proneRot end
        if flyPosition then flyPosition.Position = smoothGoalPos end
    else
        isLaidDown = false
        isBusy = false
        isHoldingLift = false
        isSolidPlatform = false
        detachFlyControllers()
        applyPlatformPhysics(false)
        for _, desc in ipairs(char:GetDescendants()) do
            if desc:IsA("BasePart") then desc.CanCollide = true end
        end
        hrp.Anchored = false
        hrp.AssemblyLinearVelocity = Vector3.zero
        hrp.AssemblyAngularVelocity = Vector3.zero
        local _, yaw, _ = hrp.CFrame:ToOrientation()
        hrp.CFrame = CFrame.new(hrp.Position) * CFrame.Angles(0, yaw, 0)
        setProneHumanoidStates(false)
        setAnimateEnabled(true)
        lockedTargetPlayer = nil
        if statusRow then
            statusRow:SetValue((S.SkyPushTargetName and S.SkyPushTargetName ~= "") and ("@" .. S.SkyPushTargetName) or "Closest")
        end
    end
end

local function runFlyLift()
    local char, hum, hrp = Utils.getChar(), getHum(), getHRP()
    if isBusy or not char or not hum or not hrp or hum.Health <= 0 then return end
    local targetPlayer = getTargetPlayer()
    if not targetPlayer or not targetPlayer.Character then
        if S.SkyPushTargetName and S.SkyPushTargetName ~= "" then
            notify("Sky Push: Target '" .. S.SkyPushTargetName .. "' not found or has no character!", Color3.fromRGB(241, 196, 15))
        else
            notify("Sky Push: No valid target player nearby!", Color3.fromRGB(241, 196, 15))
        end
        return
    end

    local targetChar = targetPlayer.Character
    local targetHRP = targetChar:FindFirstChild("HumanoidRootPart")
    local targetHum = targetChar:FindFirstChildOfClass("Humanoid")
    if not targetHRP or not targetHum then return end

    isBusy = true
    if not isLaidDown then setLayProne(true) end
    attachFlyControllers()

    local bp, bg = flyPosition, flyGyro
    if not bp or not bg then isBusy = false; return end

    local halfThickness = hrp.Size.Z * 0.5
    local _, horizDist, verticalGap, _ = getTargetProximity(hrp, targetHRP, targetHum)
    local alreadyCarryingAbove = (horizDist <= CLOSE_RANGE_STUDS) and (verticalGap >= -1.8 and verticalGap <= 4.2)
    smoothGoalPos = hrp.Position

    task.spawn(function()
        if not alreadyCarryingAbove then
            isSolidPlatform = false
            while S.SkyPushActive and isBusy and isLaidDown and Utils.getChar() == char and hum.Health > 0 do
                local liveHRP = targetChar:FindFirstChild("HumanoidRootPart")
                if not liveHRP then break end
                local targetVel = liveHRP.AssemblyLinearVelocity
                local predX = liveHRP.Position.X + targetVel.X * 0.1
                local predZ = liveHRP.Position.Z + targetVel.Z * 0.1
                local floorY = getFloorY(liveHRP.Position, targetChar)
                local underGoal = Vector3.new(predX, floorY - UNDERGROUND_DEPTH, predZ)
                local delta = underGoal - smoothGoalPos
                if delta.Magnitude <= 1.2 then
                    smoothGoalPos = underGoal
                    bp.Position = smoothGoalPos
                    break
                end
                local dt = RunService.Heartbeat:Wait()
                local step = math.min(APPROACH_SPEED * dt, delta.Magnitude)
                smoothGoalPos = smoothGoalPos + delta.Unit * step
                bp.Position = smoothGoalPos
                local _, yaw, _ = liveHRP.CFrame:ToOrientation()
                bg.CFrame = CFrame.Angles(0, yaw, 0) * CFrame.Angles(math.rad(-90), 0, 0)
            end

            while S.SkyPushActive and isBusy and isLaidDown and Utils.getChar() == char and hum.Health > 0 do
                local liveHRP = targetChar:FindFirstChild("HumanoidRootPart")
                local liveHum = targetChar:FindFirstChildOfClass("Humanoid")
                if not liveHRP or not liveHum then break end
                local soleY = getTargetSoleY(liveHum, liveHRP)
                local contactGoal = Vector3.new(liveHRP.Position.X, soleY - halfThickness - 0.08, liveHRP.Position.Z)
                local delta = contactGoal - smoothGoalPos
                if delta.Magnitude <= 0.55 then
                    smoothGoalPos = contactGoal
                    bp.Position = smoothGoalPos
                    break
                end
                local dt = RunService.Heartbeat:Wait()
                local step = math.min(APPROACH_SPEED * dt, delta.Magnitude)
                smoothGoalPos = smoothGoalPos + delta.Unit * step
                bp.Position = smoothGoalPos
                local _, yaw, _ = liveHRP.CFrame:ToOrientation()
                bg.CFrame = CFrame.Angles(0, yaw, 0) * CFrame.Angles(math.rad(-90), 0, 0)
            end
        end

        isSolidPlatform = true
        applyPlatformPhysics(true)

        local liftSpeed = S.SkyPushSpeed or 34.0
        local cycleHeight = S.SkyPushHeight or 36.0
        local minTargetY = smoothGoalPos.Y + cycleHeight
        local currentSpeed = 0.0

        while S.SkyPushActive and isBusy and isLaidDown and Utils.getChar() == char and hum.Health > 0 do
            local liveHRP = targetChar:FindFirstChild("HumanoidRootPart")
            local dt = RunService.Heartbeat:Wait()
            liftSpeed = S.SkyPushSpeed or 34.0
            currentSpeed = currentSpeed + (liftSpeed - currentSpeed) * math.clamp(dt * 9, 0, 1)
            local nextY = smoothGoalPos.Y + (currentSpeed * dt)
            local nextX = smoothGoalPos.X
            local nextZ = smoothGoalPos.Z

            if liveHRP then
                local _, yaw, _ = liveHRP.CFrame:ToOrientation()
                bg.CFrame = CFrame.Angles(0, yaw, 0) * CFrame.Angles(math.rad(-90), 0, 0)
                if S.SkyPushFollow ~= false then
                    local tVel = liveHRP.AssemblyLinearVelocity
                    local gX = liveHRP.Position.X + tVel.X * 0.08
                    local gZ = liveHRP.Position.Z + tVel.Z * 0.08
                    local alpha = math.clamp(dt * 18, 0, 1)
                    nextX = nextX + (gX - nextX) * alpha
                    nextZ = nextZ + (gZ - nextZ) * alpha
                end
            end

            smoothGoalPos = Vector3.new(nextX, nextY, nextZ)
            bp.Position = smoothGoalPos
            hrp.AssemblyLinearVelocity = Vector3.new(0, currentSpeed, 0)

            if smoothGoalPos.Y >= minTargetY and not isHoldingLift and not S.SkyPushContinuous then
                break
            end
        end

        if bp and bp.Parent then bp.Position = smoothGoalPos end
        if hrp and hrp.Parent then
            hrp.AssemblyLinearVelocity = Vector3.zero
            hrp.AssemblyAngularVelocity = Vector3.zero
        end
        isBusy = false
    end)
end

local function destroyMiniHUD()
    if hudGui and hudGui.Parent then
        pcall(function() hudGui:Destroy() end)
    end
    hudGui = nil
end

local function ensureMiniHUD()
    destroyMiniHUD()
    if not S.SkyPushActive or not S.SkyPushShowHUD then return end

    local parentGui = nil
    pcall(function() parentGui = (gethui and gethui()) or (get_hidden_gui and get_hidden_gui()) or Services.CoreGui end)
    if not parentGui and LP then parentGui = LP:FindFirstChild("PlayerGui") end
    if not parentGui then return end

    local gui = Instance.new("ScreenGui")
    gui.Name = "WASOR_SkyPushHUD"
    gui.ResetOnSpawn = false
    gui.DisplayOrder = 500
    gui.Parent = parentGui

    local frame = Instance.new("Frame")
    frame.Size = UDim2.new(0, 224, 0, 40)
    frame.Position = UDim2.new(0.5, -112, 0.82, -20)
    frame.BackgroundColor3 = Color3.fromRGB(16, 17, 23)
    frame.BackgroundTransparency = 0.08
    frame.BorderSizePixel = 0
    frame.Parent = gui

    local fc = Instance.new("UICorner"); fc.CornerRadius = UDim.new(0, 8); fc.Parent = frame
    local fs = Instance.new("UIStroke"); fs.Color = State.currentThemeColor or Color3.fromRGB(130, 80, 255); fs.Thickness = 1.2; fs.Parent = frame

    local liftBtn = Instance.new("TextButton")
    liftBtn.Size = UDim2.new(0, 114, 0, 28)
    liftBtn.Position = UDim2.new(0, 6, 0.5, -14)
    liftBtn.BackgroundColor3 = State.currentThemeColor or Color3.fromRGB(130, 80, 255)
    liftBtn.BorderSizePixel = 0
    liftBtn.Font = Enum.Font.GothamBold
    liftBtn.TextSize = 10
    liftBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    liftBtn.Text = "Hold: Push Up"
    liftBtn.Parent = frame
    local lc = Instance.new("UICorner"); lc.CornerRadius = UDim.new(0, 6); lc.Parent = liftBtn

    local proneBtn = Instance.new("TextButton")
    proneBtn.Size = UDim2.new(0, 92, 0, 28)
    proneBtn.Position = UDim2.new(1, -98, 0.5, -14)
    proneBtn.BackgroundColor3 = Color3.fromRGB(34, 35, 44)
    proneBtn.BorderSizePixel = 0
    proneBtn.Font = Enum.Font.GothamBold
    proneBtn.TextSize = 10
    proneBtn.TextColor3 = Color3.fromRGB(240, 240, 245)
    proneBtn.Text = "Lay Prone"
    proneBtn.Parent = frame
    local pc = Instance.new("UICorner"); pc.CornerRadius = UDim.new(0, 6); pc.Parent = proneBtn

    liftBtn.MouseButton1Down:Connect(function()
        isHoldingLift = true
        runFlyLift()
    end)
    liftBtn.MouseButton1Up:Connect(function()
        isHoldingLift = false
    end)
    proneBtn.MouseButton1Click:Connect(function()
        setLayProne(not isLaidDown)
        proneBtn.Text = isLaidDown and "Stand Up" or "Lay Prone"
    end)

    hudGui = gui
end

local function stopSkyPush()
    setLayProne(false)
    for _, c in ipairs(skypushConns) do
        pcall(function() c:Disconnect() end)
    end
    table.clear(skypushConns)
    destroyMiniHUD()
end

local function startSkyPush()
    stopSkyPush()
    ensureMiniHUD()

    table.insert(skypushConns, RunService.Stepped:Connect(function()
        local char = Utils.getChar()
        if not S.SkyPushActive or not char or not isLaidDown then return end
        for _, desc in ipairs(char:GetDescendants()) do
            if desc:IsA("BasePart") then desc.CanCollide = isSolidPlatform end
        end
    end))

    table.insert(skypushConns, RunService.Heartbeat:Connect(function(dt)
        if not S.SkyPushActive or not State.uiRunning then
            stopSkyPush()
            return
        end
        local char, hrp = Utils.getChar(), getHRP()
        if not char or not hrp then return end

        local targetPlayer = getTargetPlayer()
        local targetChar = targetPlayer and targetPlayer.Character
        local targetHRP = targetChar and targetChar:FindFirstChild("HumanoidRootPart")
        local targetHum = targetChar and targetChar:FindFirstChildOfClass("Humanoid")

        if targetPlayer and targetHRP and targetHum and targetHum.Health > 0 then
            local dist3D, horizDist, verticalGap = getTargetProximity(hrp, targetHRP, targetHum)
            local tag = "FAR"
            if horizDist <= CLOSE_RANGE_STUDS and math.abs(verticalGap) <= 5.0 then tag = "CLOSE"
            elseif dist3D <= 25.0 then tag = "MID" end
            if statusRow then
                statusRow:SetValue(string.format("%s [%s %.1fm]", targetPlayer.DisplayName, tag, dist3D))
            end

            if isLaidDown and not isBusy and flyPosition and flyGyro then
                isSolidPlatform = true
                local _, yaw, _ = targetHRP.CFrame:ToOrientation()
                flyGyro.CFrame = CFrame.Angles(0, yaw, 0) * CFrame.Angles(math.rad(-90), 0, 0)
                if S.SkyPushFollow ~= false then
                    local tVel = targetHRP.AssemblyLinearVelocity
                    local gX = targetHRP.Position.X + tVel.X * 0.08
                    local gZ = targetHRP.Position.Z + tVel.Z * 0.08
                    local alpha = math.clamp(dt * 15, 0, 1)
                    smoothGoalPos = Vector3.new(
                        smoothGoalPos.X + (gX - smoothGoalPos.X) * alpha,
                        smoothGoalPos.Y,
                        smoothGoalPos.Z + (gZ - smoothGoalPos.Z) * alpha
                    )
                end
                flyPosition.Position = smoothGoalPos
                hrp.AssemblyAngularVelocity = Vector3.zero
            end
        else
            if statusRow then
                if S.SkyPushTargetName and S.SkyPushTargetName ~= "" then
                    statusRow:SetValue("Waiting: @" .. S.SkyPushTargetName)
                else
                    statusRow:SetValue("No Target")
                end
            end
            if isLaidDown and not isBusy and flyPosition then
                flyPosition.Position = smoothGoalPos
            end
        end
    end))

    if LP then
        table.insert(skypushConns, LP.CharacterAdded:Connect(function()
            setLayProne(false)
        end))
    end

    table.insert(skypushConns, UserInputService.InputBegan:Connect(function(inp, gpe)
        if gpe or not S.SkyPushActive or not State.uiRunning then return end
        if UserInputService:GetFocusedTextBox() then return end
        if S.SkyPushLiftKey and S.SkyPushLiftKey ~= Enum.KeyCode.Unknown and inp.KeyCode == S.SkyPushLiftKey then
            isHoldingLift = true
            runFlyLift()
        elseif S.SkyPushProneKey and S.SkyPushProneKey ~= Enum.KeyCode.Unknown and inp.KeyCode == S.SkyPushProneKey then
            setLayProne(not isLaidDown)
        end
    end))

    table.insert(skypushConns, UserInputService.InputEnded:Connect(function(inp)
        if S.SkyPushLiftKey and inp.KeyCode == S.SkyPushLiftKey then
            isHoldingLift = false
        end
    end))
end

Utils.registerCleanup("SkyPush", stopSkyPush)

State.triggerSkyPushLiftHold = function(down)
    if down then
        if not S.SkyPushActive then
            local mod = UI.moduleButtons and UI.moduleButtons["Sky Push"]
            if mod and mod.SetActive then mod.SetActive(true) end
        end
        isHoldingLift = true
        runFlyLift()
    else
        isHoldingLift = false
    end
end

State.triggerSkyPushProneToggle = function()
    if not S.SkyPushActive then
        local mod = UI.moduleButtons and UI.moduleButtons["Sky Push"]
        if mod and mod.SetActive then mod.SetActive(true) end
    end
    setLayProne(not isLaidDown)
end

registerModule("Movement", "Sky Push", 300, 50, true, S.SkyPushActive, function(v)
    S.SkyPushActive = v
    if v then
        startSkyPush()
        local kLift = (S.SkyPushLiftKey and S.SkyPushLiftKey.Name) or "E"
        notify("Sky Push active! [" .. kLift .. "] Lift | Prone Toggle", Color3.fromRGB(50, 195, 75))
    else
        stopSkyPush()
    end
    saveConfig()
end, function(drawer)
    local initLabel = (S.SkyPushTargetName and S.SkyPushTargetName ~= "") and ("@" .. S.SkyPushTargetName) or "Closest"
    statusRow = addInfoRowOption(drawer, "Target", initLabel)

    local optionToPlayer = {}
    local function formatPlayerOption(p)
        if p.DisplayName ~= p.Name then
            return p.DisplayName .. " (@" .. p.Name .. ")"
        end
        return "@" .. p.Name
    end
    local function buildPlayerOptions()
        table.clear(optionToPlayer)
        local opts = { "[Closest Player]" }
        optionToPlayer["[Closest Player]"] = ""
        local others = {}
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= LP then table.insert(others, p) end
        end
        table.sort(others, function(a, b) return a.Name:lower() < b.Name:lower() end)
        local selIdx = 1
        local saved = (S.SkyPushTargetName or ""):lower()
        for _, p in ipairs(others) do
            local lbl = formatPlayerOption(p)
            table.insert(opts, lbl)
            optionToPlayer[lbl] = p.Name
            if saved ~= "" and p.Name:lower() == saved then
                selIdx = #opts
            end
        end
        return opts, selIdx
    end

    local targetDropdown, targetTextbox = nil, nil
    local initOpts, initIdx = buildPlayerOptions()
    local function applyTargetSelection(playerName, notifyUser)
        S.SkyPushTargetName = playerName or ""
        lockedTargetPlayer = nil
        if playerName == "" then
            if targetDropdown and targetDropdown.Set then targetDropdown.Set("[Closest Player]") end
            if targetTextbox and targetTextbox.Set then targetTextbox.Set("") end
            if statusRow then statusRow:SetValue("Closest") end
            if notifyUser then notify("Sky Push: Target set to Closest Player", Color3.fromRGB(50, 195, 75)) end
        else
            local pObj = Players:FindFirstChild(playerName) or Utils.findPlayer(playerName, false)
            local resolvedName = (pObj and pObj ~= LP) and pObj.Name or playerName
            S.SkyPushTargetName = resolvedName
            if pObj and pObj ~= LP then
                lockedTargetPlayer = pObj
                if targetDropdown and targetDropdown.Set then targetDropdown.Set(formatPlayerOption(pObj)) end
                if statusRow then statusRow:SetValue("@" .. resolvedName) end
                if notifyUser then notify("Sky Push: Target -> " .. formatPlayerOption(pObj), Color3.fromRGB(50, 195, 75)) end
            else
                if statusRow then statusRow:SetValue("Waiting: @" .. resolvedName) end
                if notifyUser then notify("Sky Push: Player '" .. resolvedName .. "' not in server yet", Color3.fromRGB(241, 196, 15)) end
            end
            if targetTextbox and targetTextbox.Set then targetTextbox.Set(resolvedName) end
        end
        saveConfig()
    end

    targetDropdown = addDropdownOption(drawer, "Select Target Player", initOpts, initIdx, function(_, opt)
        local chosen = optionToPlayer[opt] or opt:match("@([^%)]+)") or ""
        applyTargetSelection(chosen, true)
    end)

    targetTextbox = addTextboxOption(drawer, "Or Type Target Name", "Blank = Closest Player", function(txt)
        local q = (txt or ""):gsub("^%s+", ""):gsub("%s+$", "")
        if q == "" then
            applyTargetSelection("", true)
            return
        end
        local match = Players:FindFirstChild(q) or Utils.findPlayer(q, false)
        if match and match ~= LP then
            applyTargetSelection(match.Name, true)
        else
            applyTargetSelection(q, true)
        end
    end, S.SkyPushTargetName or "")

    local function syncPlayerDropdown()
        if not drawer or not drawer.Parent or not targetDropdown or not targetDropdown.SetOptions then return end
        local opts, _ = buildPlayerOptions()
        targetDropdown.SetOptions(opts)
        if (S.SkyPushTargetName or "") == "" then
            if targetDropdown.Set then targetDropdown.Set("[Closest Player]") end
        else
            local cur = Players:FindFirstChild(S.SkyPushTargetName)
            if cur and targetDropdown.Set then
                targetDropdown.Set(formatPlayerOption(cur))
            end
        end
    end
    table.insert(S.Connections, Players.PlayerAdded:Connect(syncPlayerDropdown))
    table.insert(S.Connections, Players.PlayerRemoving:Connect(function() task.defer(syncPlayerDropdown) end))
    addButtonOption(drawer, "Pull Below & Lift Once", function()
        if not S.SkyPushActive then
            local mod = UI.moduleButtons["Sky Push"]
            if mod then mod.SetActive(true) end
        end
        runFlyLift()
    end)
    addButtonOption(drawer, "Toggle Lay Prone", function()
        if not S.SkyPushActive then
            local mod = UI.moduleButtons["Sky Push"]
            if mod then mod.SetActive(true) end
        end
        setLayProne(not isLaidDown)
    end)
    addToggleOption(drawer, "Continuous Rise", S.SkyPushContinuous == true, function(v)
        S.SkyPushContinuous = v
        if v and S.SkyPushActive then runFlyLift() end
        saveConfig()
    end)
    addToggleOption(drawer, "Follow Target Smoothly", S.SkyPushFollow ~= false, function(v)
        S.SkyPushFollow = v
        saveConfig()
    end)
    local modeNames = {}
    for _, m in ipairs(SPEED_MODES) do table.insert(modeNames, m.label) end
    addDropdownOption(drawer, "Lift Speed Preset", modeNames, 1, function(idx)
        local m = SPEED_MODES[idx]
        if m then
            S.SkyPushSpeed = m.speed
            S.SkyPushHeight = m.height
            saveConfig()
        end
    end)
    addKeybindOption(drawer, "Lift Target Key", S.SkyPushLiftKey or Enum.KeyCode.E, function(k)
        S.SkyPushLiftKey = k
        saveConfig()
    end)
    addKeybindOption(drawer, "Lay Prone Key", S.SkyPushProneKey or Enum.KeyCode.X, function(k)
        S.SkyPushProneKey = k
        saveConfig()
    end)
    addToggleOption(drawer, "Show Floating Controls", S.SkyPushShowHUD == true, function(v)
        S.SkyPushShowHUD = v
        if S.SkyPushActive then ensureMiniHUD() end
        saveConfig()
    end)
end, false)
