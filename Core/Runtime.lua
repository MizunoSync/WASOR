local VH = _G.WASOR
local Services = VH.Services
local State = VH.State
local S = State.S
local Utils = VH.Utils
local UI = VH.UI

local applyGodMode = Utils.applyGodMode
local applyCustomIdle = Utils.applyCustomIdle
local updateLocalNametag = Utils.updateLocalNametag
local toggleFloat = Utils.toggleFloat
local enableGhostMode = Utils.enableGhostMode
local disableGhostMode = Utils.disableGhostMode
local applyTallAnimations = Utils.applyTallAnimations
local toggleNoFog = Utils.toggleNoFog or Utils.toggleClearVision
local toggleClearVision = toggleNoFog
local Lighting = Services.Lighting
local Workspace = Services.Workspace

local toggleGraphicsReducer = Utils.toggleGraphicsReducer
local toggleMapXray = Utils.toggleMapXray
local moduleButtons = UI.moduleButtons
local setupAutoReinject = Utils.setupAutoReinject
local TeleportService = Services.TeleportService
local HttpService = Services.HttpService
local UserInputService = Services.UserInputService
local MarketplaceService = Services.MarketplaceService
local VirtualUser = Services.VirtualUser
local RunService = Services.RunService

local Players = Services.Players
local LP = Services.LP or Players.LocalPlayer
local Mouse = Services.Mouse
local Camera = Services.Camera

local getChar = Utils.getChar
local getHRP = Utils.getHRP
local getHum = Utils.getHum
local notify = Utils.notify
local updateHUDArrayList = UI.updateHUDArrayList

local saveConfig = VH.Config.saveConfig

local checkFriendship = Utils.checkFriendship
local teleportToHRP = Utils.teleportToHRP
local spectatePlayer = Utils.spectatePlayer
local teleportToPlace = Utils.teleportToPlace

local specNameRow = State.specNameRow
local specHpRow = State.specHpRow
local specTeamRow = State.specTeamRow

local fovCircle = State.fovCircle
local function ensureFovCircle()
    if fovCircle then return fovCircle end
    pcall(function()
        if Drawing and Drawing.new then
            fovCircle = Drawing.new("Circle")
            fovCircle.Thickness = 1
            fovCircle.Color = Color3.fromRGB(218, 38, 38)
            fovCircle.Filled = false
            fovCircle.Transparency = 1
            getgenv().VoidFOVCircle = fovCircle
            State.fovCircle = fovCircle
        end
    end)
    return fovCircle
end

local bonesR15 = {
    { {"Head", nil}, {"UpperTorso", "NeckAttachment"} },
    { {"UpperTorso", "NeckAttachment"}, {"UpperTorso", "WaistAttachment"} },
    { {"UpperTorso", "NeckAttachment"}, {"UpperTorso", "LeftShoulderAttachment"} },
    { {"UpperTorso", "LeftShoulderAttachment"}, {"LeftUpperArm", "LeftElbowAttachment"} },
    { {"LeftUpperArm", "LeftElbowAttachment"}, {"LeftLowerArm", "LeftWristAttachment"} },
    { {"LeftLowerArm", "LeftWristAttachment"}, {"LeftHand", nil} },
    { {"UpperTorso", "NeckAttachment"}, {"UpperTorso", "RightShoulderAttachment"} },
    { {"UpperTorso", "RightShoulderAttachment"}, {"RightUpperArm", "RightElbowAttachment"} },
    { {"RightUpperArm", "RightElbowAttachment"}, {"RightLowerArm", "RightWristAttachment"} },
    { {"RightLowerArm", "RightWristAttachment"}, {"RightHand", nil} },
    { {"UpperTorso", "WaistAttachment"}, {"LowerTorso", "WaistAttachment"} },
    { {"LowerTorso", "WaistAttachment"}, {"LowerTorso", "LeftHipAttachment"} },
    { {"LowerTorso", "LeftHipAttachment"}, {"LeftUpperLeg", "LeftKneeAttachment"} },
    { {"LeftUpperLeg", "LeftKneeAttachment"}, {"LeftLowerLeg", "LeftAnkleAttachment"} },
    { {"LeftLowerLeg", "LeftAnkleAttachment"}, {"LeftFoot", nil} },
    { {"LowerTorso", "WaistAttachment"}, {"LowerTorso", "RightHipAttachment"} },
    { {"LowerTorso", "RightHipAttachment"}, {"RightUpperLeg", "RightKneeAttachment"} },
    { {"RightUpperLeg", "RightKneeAttachment"}, {"RightLowerLeg", "RightAnkleAttachment"} },
    { {"RightLowerLeg", "RightAnkleAttachment"}, {"RightFoot", nil} }
}
local bonesR6 = {
    { {"Head", nil}, {"Torso", "NeckAttachment"} },
    { {"Torso", "NeckAttachment"}, {"Left Arm", nil} },
    { {"Torso", "NeckAttachment"}, {"Right Arm", nil} },
    { {"Torso", "NeckAttachment"}, {"Left Leg", nil} },
    { {"Torso", "NeckAttachment"}, {"Right Leg", nil} }
}

local rigAttachmentNames = {
    ["NeckAttachment"] = "NeckRigAttachment",
    ["WaistAttachment"] = "WaistRigAttachment",
    ["LeftShoulderAttachment"] = "LeftShoulderRigAttachment",
    ["LeftElbowAttachment"] = "LeftElbowRigAttachment",
    ["LeftWristAttachment"] = "LeftWristRigAttachment",
    ["RightShoulderAttachment"] = "RightShoulderRigAttachment",
    ["RightElbowAttachment"] = "RightElbowRigAttachment",
    ["RightWristAttachment"] = "RightWristRigAttachment",
    ["LeftHipAttachment"] = "LeftHipRigAttachment",
    ["LeftKneeAttachment"] = "LeftKneeRigAttachment",
    ["LeftAnkleAttachment"] = "LeftAnkleRigAttachment",
    ["RightHipAttachment"] = "RightHipRigAttachment",
    ["RightKneeAttachment"] = "RightKneeRigAttachment",
    ["RightAnkleAttachment"] = "RightAnkleRigAttachment"
}

local function getNodePosition(char, node)
    if not char or not char.Parent or not char:IsDescendantOf(Workspace) then return nil end
    local partName, attachmentName = node[1], node[2]
    local part = char:FindFirstChild(partName)
    if not part or not part:IsDescendantOf(char) or not part:IsDescendantOf(Workspace) then return nil end
    if attachmentName then
        local attach = part:FindFirstChild(attachmentName)
        if not attach then
            local rigName = rigAttachmentNames[attachmentName]
            if rigName then attach = part:FindFirstChild(rigName) end
        end
        if attach and attach:IsA("Attachment") then
            return attach.WorldPosition
        end
    end
    return part.Position
end

if not _G.WASOR_ActiveDrawings then
    _G.WASOR_ActiveDrawings = {}
end

local drawingRetry = {}
local function newDrawing(dtype)
    if drawingRetry[dtype] and os.clock() < drawingRetry[dtype] then return nil end
    local ok, d = pcall(function() return Drawing.new(dtype) end)
    if not ok or not d then
        if not drawingRetry[dtype] then warn("[WASOR ESP] Drawing unavailable: " .. dtype) end
        drawingRetry[dtype] = os.clock() + 3
        return nil
    end
    drawingRetry[dtype] = nil
    if not _G.WASOR_ActiveDrawings then
        _G.WASOR_ActiveDrawings = {}
    end
    _G.WASOR_ActiveDrawings[d] = true
    return d
end

local function checkDrawingVisible(d)
    local _ = d.Visible
end

local function isDrawingValid(d)
    if not d then return false end
    return pcall(checkDrawingVisible, d)
end

local function setInvisible(d)
    if d.Visible then
        d.Visible = false
    end
end

local function safeHideDrawing(d)
    if d then
        pcall(setInvisible, d)
    end
end

local function espPart(pool, key, kind, enabled)
    local part = pool[key]
    if not enabled then
        safeHideDrawing(part)
        return nil
    end
    if not isDrawingValid(part) then
        if part then
            _G.WASOR_ActiveDrawings[part] = nil
            pcall(function() part:Remove() end)
        end
        part = newDrawing(kind)
        pool[key] = part
        if part and kind == "Text" then
            pcall(function() part.Font = key == "nameTag" and 2 or 3 end)
        end
    end
    return part
end

local function setESPText(label, text, size, color, position)
    label.Text, label.Size = text, size
    label.Center, label.Outline = true, true
    label.Color, label.Position = color, position
    label.Visible = true
end

local lastESPWarning = -math.huge
local function reportESPError(err)
    local now = os.clock()
    if now - lastESPWarning < 15 then return end
    lastESPWarning = now
    warn("[WASOR ESP] " .. tostring(err):sub(1, 240))
end

local lastTriggerFire = 0

local bhopBaseSpeed = 16
local bhopSpeedCap = 100
local bhopDecelRate = 50
local bhopLowFriction = 0.01
local bhopCurrSpeed = bhopBaseSpeed
local bhopLastHzSpeed = 0
local bhopLastDir = Vector3.new(0, 0, 0)
local bhopSliding = false

local bhopJumpBoostWeights = {
    [2.3] = 30, [2.4] = 30, [2.5] = 30,
    [2.6] = 5, [2.7] = 5
}
local bhopWeightedJumpBoosts = {}
for boost, weight in pairs(bhopJumpBoostWeights) do
    for i = 1, weight do
        table.insert(bhopWeightedJumpBoosts, boost)
    end
end

local bhopOrigProps, bhopRoot, bhopSlipProps
local bhop = {}
function State.bhopSpeedBefore(hum)
    if bhop.hum == hum and bhop.applied == hum.WalkSpeed then return bhop.before end
end

local function resetBHopSurface()
    local hum, root, before, applied = bhop.hum, bhopRoot, bhop.before, bhop.applied
    local sliding, beforeProps = bhopSliding, bhopOrigProps
    table.clear(bhop)
    bhopRoot, bhopOrigProps, bhopSlipProps, bhopSliding = nil, nil, nil, false
    bhopCurrSpeed, bhopLastHzSpeed, bhopLastDir = bhopBaseSpeed, 0, Vector3.zero
    if sliding and root and root.Parent then
        root.CustomPhysicalProperties = beforeProps
    end
    if not hum or not hum.Parent or not applied or hum.WalkSpeed ~= applied then return end
    if S.DriftActive or S.WalkFling then return end
    local speed = (State.sprintApplied and S.SprintSpeed) or (S.ForceWalkSpeed and S.WalkSpeed)
        or (S.TallAnim and 34) or before
    hum.WalkSpeed = speed
    if root and root.Parent and speed and speed >= 0 then
        local v = root.AssemblyLinearVelocity
        local horizontal = Vector3.new(v.X, 0, v.Z)
        local limit = sliding and 0 or speed
        if horizontal.Magnitude > limit and horizontal.Magnitude <= math.max(applied, bhopBaseSpeed) + 1 then
            root.AssemblyLinearVelocity = horizontal.Unit * limit + Vector3.new(0, v.Y, 0)
        end
    end
end
State.resetBHopSurface = resetBHopSurface
Utils.registerCleanup("BHopSurface", resetBHopSurface)

local function bindBHopRoot(root, hum)
    if bhopRoot == root and bhop.hum == hum then return end
    resetBHopSurface()
    local props = root.CustomPhysicalProperties or root.CurrentPhysicalProperties
    bhopSlipProps = PhysicalProperties.new(props.Density, bhopLowFriction, props.Elasticity, 100, props.ElasticityWeight)
    bhopRoot, bhopOrigProps, bhop.hum = root, root.CustomPhysicalProperties, hum
    bhop.before = (Utils.baseWalkSpeed and Utils.baseWalkSpeed(hum)) or (Utils.sprintSpeedBefore and Utils.sprintSpeedBefore(hum)) or hum.WalkSpeed
end

local function applyBHopSpeed(speed)
    if bhop.hum.WalkSpeed ~= speed then bhop.hum.WalkSpeed = speed end
    -- WalkSpeed may round fractional boosts on assignment.
    bhop.applied = bhop.hum.WalkSpeed
end

local bhopJumpConn
local function updateBHop(myHRP, myHum, dt)
    bindBHopRoot(myHRP, myHum)
    local horizVel = myHRP.Velocity * Vector3.new(1, 0, 1)
    local hzSpeedNow = horizVel.Magnitude

    if hzSpeedNow < bhopLastHzSpeed * 0.5 and bhopLastHzSpeed > bhopBaseSpeed * 1.5 then
        bhopCurrSpeed = bhopBaseSpeed
        applyBHopSpeed(bhopBaseSpeed)
        if bhopSliding then myHRP.CustomPhysicalProperties = bhopOrigProps end
        bhopSliding = false
    end
    bhopLastHzSpeed = hzSpeedNow

    if S.BHopAutoStrafe and myHum.FloorMaterial == Enum.Material.Air and myHum.MoveDirection.Magnitude > 0 then
        local airAccel = 20
        local wishDir = myHum.MoveDirection.Unit
        local projSpeed = horizVel:Dot(wishDir)
        local addSpeed = airAccel - projSpeed
        if addSpeed > 0 then
            local accelSpeed = math.min(addSpeed, airAccel * dt)
            horizVel = horizVel + wishDir * accelSpeed
        end
        myHRP.Velocity = Vector3.new(horizVel.X, myHRP.Velocity.Y, horizVel.Z)
    end

    if myHum.MoveDirection.Magnitude > 0 then
        bhopLastDir = myHum.MoveDirection.Unit
        if bhopSliding then myHRP.CustomPhysicalProperties = bhopOrigProps end
        bhopSliding = false
    elseif myHum.MoveDirection.Magnitude == 0 and bhopCurrSpeed > bhopBaseSpeed then
        if not bhopSliding then
            bhopSliding = true
            myHRP.CustomPhysicalProperties = bhopSlipProps
            myHRP.Velocity = Vector3.new(bhopLastDir.X * bhopCurrSpeed, myHRP.Velocity.Y, bhopLastDir.Z * bhopCurrSpeed)
        end

        bhopCurrSpeed = math.max(bhopBaseSpeed, bhopCurrSpeed - bhopDecelRate * dt)
        applyBHopSpeed(bhopCurrSpeed)

        local velHz = myHRP.Velocity * Vector3.new(1, 0, 1)
        if velHz.Magnitude > bhopBaseSpeed and bhopCurrSpeed > bhopBaseSpeed then
            myHRP.Velocity = Vector3.new(bhopLastDir.X * bhopCurrSpeed, myHRP.Velocity.Y, bhopLastDir.Z * bhopCurrSpeed)
        else
            bhopSliding = false
            myHRP.CustomPhysicalProperties = bhopOrigProps
            applyBHopSpeed(bhopBaseSpeed)
            bhopCurrSpeed = bhopBaseSpeed
        end
    else
        applyBHopSpeed(bhopCurrSpeed)
    end
end

local function getBoundingBox(char)
    return Utils.getBoundingBox(char)
end

local function getAimbotTarget()
    return Utils.getAimbotTarget()
end

local function destroyESP(p)
    return VH.Cleanup.destroyESP(p)
end

local function hideESP(p)
    return VH.Cleanup.hideESP(p)
end

local function hideAllESP()
    return VH.Cleanup.hideAllESP()
end

local function updateFlyVelocity()
    return Utils.updateFlyVelocity()
end

local function flyOn()
    return Utils.flyOn()
end

local function flyOff()
    return Utils.flyOff()
end

local function enableGhostMode()
    return Utils.enableGhostMode()
end

local function disableGhostMode()
    return Utils.disableGhostMode()
end

local function checkFriendship(userId)
    return Utils.checkFriendship(userId)
end

local function applyThemeColor(col)
    return UI.applyThemeColor(col)
end

local function toggleMapXray(v)
    return Utils.toggleMapXray(v)
end

local function toggleNoFog(v)
    if Utils.toggleNoFog then return Utils.toggleNoFog(v) end
    return Utils.toggleClearVision(v)
end
local function toggleClearVision(v)
    return toggleNoFog(v)
end

local function toggleGraphicsReducer(v)
    return Utils.toggleGraphicsReducer(v)
end

local function setupAutoReinject()
    return Utils.setupAutoReinject()
end

local function teleportToPlace(placeId)
    return Utils.teleportToPlace(placeId)
end

local function runNetworkTagsSync()
    return VH.State.runNetworkTagsSync()
end

local networkTagsPool = State.networkTagsPool

local espColorMapping = {
    ["Red"] = Color3.fromRGB(220, 40, 40), ["Green"] = Color3.fromRGB(55, 200, 80), ["Blue"] = Color3.fromRGB(40, 120, 220),
    ["Yellow"] = Color3.fromRGB(220, 175, 45), ["Cyan"] = Color3.fromRGB(45, 200, 220), ["White"] = Color3.fromRGB(255, 255, 255)
}
-- Never yield inside the render callback. Failed requests retry after a short delay.
local friendStates = {}
local function espFriend(player, now)
    local userId = player.UserId
    local entry = friendStates[userId]
    if not entry then
        entry = {expires = 0}
        friendStates[userId] = entry
    end
    if now >= entry.expires then
        entry.expires = math.huge
        task.defer(function()
            local ok, result = pcall(function() return Services.LP:IsFriendsWith(userId) end)
            if ok then entry.value = result end
            entry.expires = os.clock() + (ok and 60 or 8)
        end)
    end
    return entry.value
end

local function updateESPAndAimbot()
    if not State.uiRunning then return end
    Camera = Services.Camera or Workspace.CurrentCamera or Workspace:FindFirstChildOfClass("Camera") or Camera
    if S.NoFog or S.ClearVision then
        if Lighting.FogStart ~= 9e9 then Lighting.FogStart = 9e9 end
        if Lighting.FogEnd ~= 9e9 then Lighting.FogEnd = 9e9 end
    end
    local showFov = (S.AimbotActive == true) and (S.AimbotShowFOV == true)
    if showFov then
        local circle = ensureFovCircle()
        if circle then
            circle.Visible = true
            if Camera then local vp = Camera.ViewportSize; circle.Position = Vector2.new(vp.X / 2, vp.Y / 2); circle.Radius = S.AimbotFOV end
        end
    elseif fovCircle and fovCircle.Visible then
        fovCircle.Visible = false
    end

    local isMobileTouchOnly = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
    local aimbotPressed = State.mobileAimbotHold == true
    if not aimbotPressed then
        if isMobileTouchOnly and S.AimbotActive and S.AimbotHoldMode ~= "Keyboard" and S.AimbotMobileAutoLock ~= false then
            aimbotPressed = true
        elseif S.AimbotHoldMode == "Keyboard" then
            if S.AimbotHoldKey and S.AimbotHoldKey ~= Enum.KeyCode.Unknown then aimbotPressed = UserInputService:IsKeyDown(S.AimbotHoldKey) end
        else
            aimbotPressed = UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
        end
    end

    if S.AimbotActive and aimbotPressed then
        local targetPart = getAimbotTarget()
        if targetPart then local goalCF = CFrame.new(Camera.CFrame.Position, targetPart.Position); local sm = math.max(S.AimbotSmooth, 1); Camera.CFrame = Camera.CFrame:Lerp(goalCF, 1 / sm) end
    end
    if S.AimlockActive then
        local targetPart = getAimbotTarget()
        if targetPart then local goalCF = CFrame.new(Camera.CFrame.Position, targetPart.Position); local sm = math.max(S.AimlockSmooth, 1); Camera.CFrame = Camera.CFrame:Lerp(goalCF, 1 / sm) end
    end

    pcall(function()
        if S.TriggerbotActive and not UserInputService:GetFocusedTextBox() and not Utils.isMouseOverHubUI() then
            local target = Mouse and Mouse.Target or nil
            if isMobileTouchOnly and Camera then
                local vp = Camera.ViewportSize
                local ray = Camera:ViewportPointToRay(vp.X * 0.5, vp.Y * 0.5)
                local rp = RaycastParams.new(); rp.FilterType = Enum.RaycastFilterType.Exclude
                if LP and LP.Character then rp.FilterDescendantsInstances = {LP.Character} end
                local hit = Workspace:Raycast(ray.Origin, ray.Direction * 1200, rp)
                target = hit and hit.Instance or nil
            end
            if target then
                local current = target; local char, hum = nil, nil
                while current and current ~= game do if current:IsA("Model") then local h = current:FindFirstChildOfClass("Humanoid"); if h then char = current; hum = h; break end end; current = current.Parent end
                if hum and hum.Health > 0 and char then
                    local p = Players:GetPlayerFromCharacter(char)
                    if p and p ~= LP then
                        if (not S.TriggerbotTeamCheck or p.Team ~= LP.Team) and (not S.TriggerbotIgnoreFriends or not checkFriendship(p.UserId)) then
                            local now = tick()
                            if not lastTriggerFire or (now - lastTriggerFire) >= (S.TriggerbotDelay or 0.05) then
                                lastTriggerFire = now
                                pcall(function()
                                    if mouse1press and mouse1release then task.spawn(function() mouse1press(); task.wait(0.01); mouse1release() end)
                                    elseif mouse1click then mouse1click()
                                    else VirtualUser:CaptureController(); VirtualUser:ClickButton1(Vector2.new(Mouse.X, Mouse.Y)) end
                                end)
                            end
                        end
                    end
                end
            end
        end
    end)

    local localPlayer = Services.LP or Players.LocalPlayer
    local activePlayers = Players:GetPlayers()
    local activeSet = {}
    for _, ap in ipairs(activePlayers) do
        activeSet[ap] = true
    end

    local toClean = {}
    for p, _ in pairs(S.ESPPool) do
        local inServer = activeSet[p]
        if not inServer and type(p) == "userdata" then
            pcall(function()
                for _, ap in ipairs(activePlayers) do
                    if (p.UserId and ap.UserId and p.UserId == ap.UserId) or (p.Name and ap.Name and p.Name == ap.Name) then
                        inServer = true
                        break
                    end
                end
            end)
        end
        local isLocal = false
        pcall(function()
            if p == localPlayer or (localPlayer and p.UserId and localPlayer.UserId and p.UserId == localPlayer.UserId) or (localPlayer and p.Name and localPlayer.Name and p.Name == localPlayer.Name) then
                isLocal = true
            end
        end)
        local isDescendant = false
        pcall(function()
            if type(p) == "userdata" and p.IsDescendantOf and p:IsDescendantOf(Players) then
                isDescendant = true
            end
        end)
        if not inServer or isLocal or not isDescendant then
            table.insert(toClean, p)
        end
    end
    for _, p in ipairs(toClean) do
        destroyESP(p)
    end

    if S.Chams and State.chamsByPlayer then
        State.chamsActive = true
        for _, p in ipairs(activePlayers) do
            local char = p.Character
            local hl = State.chamsByPlayer[p]
            if hl and (not char or hl.Parent ~= char) then
                VH.releaseChams(p)
                hl = nil
            end
            if p ~= LP and char then
                local color = p.Team and p.Team.TeamColor.Color or Color3.fromRGB(218, 38, 38)
                local opt = S.ChamsColor
                if opt == "Red" then color = Color3.fromRGB(218, 38, 38)
                elseif opt == "Green" then color = Color3.fromRGB(38, 218, 38)
                elseif opt == "Blue" then color = Color3.fromRGB(38, 38, 218)
                elseif opt == "Yellow" then color = Color3.fromRGB(218, 218, 38)
                elseif opt == "Cyan" then color = Color3.fromRGB(38, 218, 218)
                elseif opt == "White" then color = Color3.fromRGB(255, 255, 255)
                end
                if not hl then
                    hl = Instance.new("Highlight")
                    hl.Name = "VoidChams"
                    hl.FillTransparency = 0.5
                    hl.OutlineColor = Color3.new(1, 1, 1)
                    hl.Parent = char
                    State.chamsByPlayer[p] = hl
                end
                if hl.FillColor ~= color then hl.FillColor = color end
            end
        end
    elseif State.chamsActive then
        VH.clearChams()
    end

    if State.updateCameraFOV then State.updateCameraFOV() end

    local espEnabled = (S.ESPBoxes or S.ESPTracers or S.ESPNames or S.ESPHealth or S.ESPDistances or S.SkeletonESP or S.LineOfSight or S.OutOfViewIndicators)
    if espEnabled then
        local now = os.clock()
        local needsFriend = S.ESPFriendsOnly or S.ESPUseFriendColor or S.ESPIgnoreFriends or (S.LineOfSight and S.LineOfSightFriendCheck)
        for _, p in ipairs(activePlayers) do
            if p == localPlayer or (localPlayer and p.UserId and localPlayer.UserId and p.UserId == localPlayer.UserId) or (localPlayer and p.Name and localPlayer.Name and p.Name == localPlayer.Name) then
                if S.ESPPool[p] then
                    destroyESP(p)
                end
                continue
            end
            local success, err = pcall(function()
                local char = p.Character
                local inWs = char and char.Parent and char:IsDescendantOf(Workspace)
                local hrp = inWs and (char.PrimaryPart or char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso"))
                local hum = inWs and char:FindFirstChildOfClass("Humanoid")
                local head = inWs and char:FindFirstChild("Head")
                local valid = inWs and hrp and hum and head and hrp:IsDescendantOf(Workspace) and head:IsDescendantOf(char) and hum:IsDescendantOf(char) and hum.Health > 0 and (hum:GetState() ~= Enum.HumanoidStateType.Dead)
                if valid then
                    local isTeammate = localPlayer and p.Team and localPlayer.Team and p.Team == localPlayer.Team
                    local isFriend = needsFriend and espFriend(p, now)
                    if S.ESPFriendsOnly and not isFriend then
                        if S.ESPPool[p] then hideESP(p) end
                        return
                    end

                    local espAllowed = true
                    if S.ESPTeamCheck and isTeammate then espAllowed = false end
                    if S.ESPIgnoreFriends and isFriend then espAllowed = false end

                    local dist = math.round((hrp.Position - Camera.CFrame.Position).Magnitude)

                    local oodAllowed = S.OutOfViewIndicators
                    if S.OutOfViewTeamCheck and isTeammate then oodAllowed = false end
                    if S.ESPIgnoreFriends and isFriend then oodAllowed = false end
                    if oodAllowed and dist > (S.OutOfViewMaxDistance or 300) then oodAllowed = false end

                    local losAllowed = S.LineOfSight
                    if losAllowed then
                        if S.LineOfSightTeamCheck and isTeammate then losAllowed = false end
                        if S.LineOfSightFriendCheck and isFriend then losAllowed = false end
                    end

                    if not espAllowed and not losAllowed and not oodAllowed then
                        hideESP(p)
                        return
                    end

                    local teamCol = p.Team and p.Team.TeamColor.Color or Color3.fromRGB(218, 38, 38)
                    local espDrawCol = espColorMapping[S.ESPColor] or teamCol
                    if isFriend and S.ESPUseFriendColor then
                        espDrawCol = espColorMapping[S.ESPFriendColor] or espColorMapping.Cyan
                    elseif S.ESPDistanceColor then local pct = math.clamp(dist / 500, 0, 1); espDrawCol = Color3.fromRGB(255 * pct, 255 * (1 - pct), 0) end

                    local pool = S.ESPPool[p]
                    if not pool then
                        pool = {skeleton = {}, corners = {}, lines3D = {}}
                        S.ESPPool[p] = pool
                    end

                    local box = getBoundingBox(char)
                    local sp, onScreen = Camera:WorldToViewportPoint(hrp.Position)
                    local showIndicator = oodAllowed and (not onScreen or sp.Z <= 0)

                    if showIndicator then
                        safeHideDrawing(pool.boxOutline)
                        safeHideDrawing(pool.boxFill)
                        safeHideDrawing(pool.tracer)
                        safeHideDrawing(pool.nameTag)
                        safeHideDrawing(pool.healthText)
                        safeHideDrawing(pool.distText)
                        safeHideDrawing(pool.healthBarOutline)
                        safeHideDrawing(pool.healthBarFill)
                        for _, line in ipairs(pool.skeleton) do safeHideDrawing(line) end
                        for _, line in ipairs(pool.corners) do safeHideDrawing(line) end
                        if pool.lines3D then for _, line in ipairs(pool.lines3D) do safeHideDrawing(line) end end
                        if pool.losLine then safeHideDrawing(pool.losLine) end

                        local dir = (hrp.Position - Camera.CFrame.Position).Unit
                        local camSpaceDir = Camera.CFrame:VectorToObjectSpace(dir)
                        local angle = math.atan2(camSpaceDir.Y, camSpaceDir.X)

                        local center = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
                        local radius = S.OutOfViewIndicatorRadius or 200
                        local size = S.OutOfViewSize or 10

                        local pointA = center + Vector2.new(math.cos(angle), -math.sin(angle)) * (radius + size)
                        local pointB = center + Vector2.new(math.cos(angle + 0.15), -math.sin(angle + 0.15)) * radius
                        local pointC = center + Vector2.new(math.cos(angle - 0.15), -math.sin(angle - 0.15)) * radius

                        if espPart(pool, "indicator", "Triangle", true) then
                            pool.indicator.PointA = pointA
                            pool.indicator.PointB = pointB
                            pool.indicator.PointC = pointC
                            pool.indicator.Color = espDrawCol
                            pool.indicator.Filled = S.OutOfViewFilled ~= false
                            pool.indicator.Transparency = 1
                            pool.indicator.Visible = true
                        end
                    else
                        if pool.indicator then pool.indicator.Visible = false end

                        if box and sp.Z > 0 then
                            local topLeft, bottomRight = box[1], box[2]
                            local width, height = bottomRight.X - topLeft.X, bottomRight.Y - topLeft.Y

                            local boxStyle = S.ESPBoxStyle or "Full"
                            local isBrackets = (boxStyle == "Bracket" or boxStyle == "Brackets")
                            local isTechHex = (boxStyle == "Tech Hex" or boxStyle == "Diamond")
                            local showFull = espAllowed and S.ESPBoxes and boxStyle == "Full"
                            local showCorners = espAllowed and S.ESPBoxes and boxStyle == "Corners"
                            local show3D = espAllowed and S.ESPBoxes and boxStyle == "3D Box"
                            local showBracket = espAllowed and S.ESPBoxes and isBrackets
                            local showTechHex = espAllowed and S.ESPBoxes and isTechHex
                            local showTopBottom = espAllowed and S.ESPBoxes and boxStyle == "Top-Bottom"

                            local outline = espPart(pool, "boxOutline", "Square", showFull)
                            if outline then
                                outline.Position, outline.Size = topLeft, Vector2.new(width, height)
                                outline.Color, outline.Thickness = espDrawCol, 1.5
                                outline.Transparency, outline.Filled, outline.Visible = 1, false, true
                            end
                            local alpha = math.clamp(1 - (tonumber(S.ESPTransparency) or 0.8), 0, 1)
                            local fill = espPart(pool, "boxFill", "Square", alpha > 0.01 and (showFull or showCorners or showBracket or showTechHex or showTopBottom))
                            if fill then
                                fill.Position, fill.Size = topLeft, Vector2.new(width, height)
                                fill.Color, fill.Transparency = espDrawCol, alpha
                                fill.Filled, fill.Visible = true, true
                            end

                            local customFrame = espAllowed and S.ESPBoxes and VH.boxFrames and VH.boxFrames.custom[boxStyle]
                            if customFrame or showCorners or showBracket or showTechHex or showTopBottom then
                                if not pool.corners then pool.corners = {} end
                                if #pool.corners < 8 then
                                    for i = #pool.corners + 1, 8 do table.insert(pool.corners, newDrawing("Line")) end
                                end
                            end

                            if #pool.corners < 8 then
                                for _, line in ipairs(pool.corners) do safeHideDrawing(line) end
                            elseif customFrame then
                                VH.boxFrames.draw(boxStyle, topLeft.X, topLeft.Y, width, height, espDrawCol, pool.corners, VH.boxFrames.paintStroke)
                            elseif showCorners then
                                local len = math.clamp(math.min(width, height) * 0.22, 6, 18)
                                local c = pool.corners
                                local tr = Vector2.new(bottomRight.X, topLeft.Y)
                                local bl = Vector2.new(topLeft.X, bottomRight.Y)
                                local br = bottomRight

                                c[1].From = topLeft; c[1].To = topLeft + Vector2.new(len, 0)
                                c[2].From = topLeft; c[2].To = topLeft + Vector2.new(0, len)

                                c[3].From = tr; c[3].To = tr - Vector2.new(len, 0)
                                c[4].From = tr; c[4].To = tr + Vector2.new(0, len)

                                c[5].From = bl; c[5].To = bl + Vector2.new(len, 0)
                                c[6].From = bl; c[6].To = bl - Vector2.new(0, len)

                                c[7].From = br; c[7].To = br - Vector2.new(len, 0)
                                c[8].From = br; c[8].To = br - Vector2.new(0, len)

                                for i = 1, 8 do
                                    c[i].Color = espDrawCol; c[i].Thickness = 1.5; c[i].Transparency = 1; c[i].Visible = true
                                end
                            elseif showBracket then
                                local capLen = math.clamp(width * 0.18, 4, 14)
                                local c = pool.corners
                                local tr = Vector2.new(bottomRight.X, topLeft.Y)
                                local bl = Vector2.new(topLeft.X, bottomRight.Y)
                                local br = bottomRight

                                c[1].From = topLeft; c[1].To = bl
                                c[2].From = topLeft; c[2].To = topLeft + Vector2.new(capLen, 0)
                                c[3].From = bl; c[3].To = bl + Vector2.new(capLen, 0)

                                c[4].From = tr; c[4].To = br
                                c[5].From = tr; c[5].To = tr - Vector2.new(capLen, 0)
                                c[6].From = br; c[6].To = br - Vector2.new(capLen, 0)
                                c[7].Visible = false; c[8].Visible = false
                                for i = 1, 6 do
                                    c[i].Color = espDrawCol; c[i].Thickness = 1.5; c[i].Transparency = 1; c[i].Visible = true
                                end
                            elseif showTechHex then
                                local chamfer = math.clamp(math.min(width, height) * 0.16, 4, 14)
                                local c = pool.corners
                                local tr = Vector2.new(bottomRight.X, topLeft.Y)
                                local bl = Vector2.new(topLeft.X, bottomRight.Y)
                                local br = bottomRight

                                c[1].From = topLeft + Vector2.new(chamfer, 0); c[1].To = tr - Vector2.new(chamfer, 0)
                                c[2].From = tr - Vector2.new(chamfer, 0); c[2].To = tr + Vector2.new(0, chamfer)
                                c[3].From = tr + Vector2.new(0, chamfer); c[3].To = br - Vector2.new(0, chamfer)
                                c[4].From = br - Vector2.new(0, chamfer); c[4].To = br - Vector2.new(chamfer, 0)
                                c[5].From = br - Vector2.new(chamfer, 0); c[5].To = bl + Vector2.new(chamfer, 0)
                                c[6].From = bl + Vector2.new(chamfer, 0); c[6].To = bl - Vector2.new(0, chamfer)
                                c[7].From = bl - Vector2.new(0, chamfer); c[7].To = topLeft + Vector2.new(0, chamfer)
                                c[8].From = topLeft + Vector2.new(0, chamfer); c[8].To = topLeft + Vector2.new(chamfer, 0)
                                for i = 1, 8 do
                                    c[i].Color = espDrawCol; c[i].Thickness = 1.5; c[i].Transparency = 1; c[i].Visible = true
                                end
                            elseif showTopBottom then
                                local tickLen = math.clamp(height * 0.12, 3, 10)
                                local c = pool.corners
                                local tr = Vector2.new(bottomRight.X, topLeft.Y)
                                local bl = Vector2.new(topLeft.X, bottomRight.Y)
                                local br = bottomRight

                                c[1].From = topLeft; c[1].To = tr
                                c[2].From = topLeft; c[2].To = topLeft + Vector2.new(0, tickLen)
                                c[3].From = tr; c[3].To = tr + Vector2.new(0, tickLen)

                                c[4].From = bl; c[4].To = br
                                c[5].From = bl; c[5].To = bl - Vector2.new(0, tickLen)
                                c[6].From = br; c[6].To = br - Vector2.new(0, tickLen)
                                c[7].Visible = false; c[8].Visible = false
                                for i = 1, 6 do
                                    c[i].Color = espDrawCol; c[i].Thickness = 1.5; c[i].Transparency = 1; c[i].Visible = true
                                end
                            else
                                for _, line in ipairs(pool.corners) do
                                    line.Visible = false
                                end
                            end

                            if show3D then
                                if not pool.lines3D then pool.lines3D = {} end
                                if #pool.lines3D < 12 then
                                    for i = #pool.lines3D + 1, 12 do table.insert(pool.lines3D, newDrawing("Line")) end
                                end
                                local rootPart = char:FindFirstChild("HumanoidRootPart") or hrp
                                local cf = rootPart.CFrame
                                local sz = Vector3.new(4, 5, 2)
                                local hw, hh, hd = sz.X / 2, sz.Y / 2, sz.Z / 2
                                local v3D = {
                                    cf * Vector3.new(-hw, hh, -hd),  cf * Vector3.new(hw, hh, -hd),
                                    cf * Vector3.new(hw, -hh, -hd), cf * Vector3.new(-hw, -hh, -hd),
                                    cf * Vector3.new(-hw, hh, hd),   cf * Vector3.new(hw, hh, hd),
                                    cf * Vector3.new(hw, -hh, hd),  cf * Vector3.new(-hw, -hh, hd)
                                }
                                local sPoints = {}
                                local ok3D = true
                                for i = 1, 8 do
                                    local pScreen, onS = Camera:WorldToViewportPoint(v3D[i])
                                    if pScreen.Z <= 0 then ok3D = false break end
                                    sPoints[i] = Vector2.new(pScreen.X, pScreen.Y)
                                end
                                if ok3D then
                                    local edges = {
                                        {1, 2}, {2, 3}, {3, 4}, {4, 1},
                                        {5, 6}, {6, 7}, {7, 8}, {8, 5},
                                        {1, 5}, {2, 6}, {3, 7}, {4, 8}
                                    }
                                    for idx, edge in ipairs(edges) do
                                        local l = pool.lines3D[idx]
                                        if l then
                                            l.From = sPoints[edge[1]]
                                            l.To = sPoints[edge[2]]
                                            l.Color = espDrawCol
                                            l.Thickness = 1.5
                                            l.Transparency = 1
                                            l.Visible = true
                                        end
                                    end
                                else
                                    for _, l in ipairs(pool.lines3D) do l.Visible = false end
                                end
                            else
                                if pool.lines3D then
                                    for _, l in ipairs(pool.lines3D) do l.Visible = false end
                                end
                            end

                            local tracer = espPart(pool, "tracer", "Line", espAllowed and S.ESPTracers)
                            if tracer then
                                local vp = Camera.ViewportSize; local originX, originY = vp.X / 2, vp.Y
                                if S.TracerOrigin == "Center" then
                                    originY = vp.Y / 2
                                elseif S.TracerOrigin == "Top" then
                                    originY = 0
                                elseif S.TracerOrigin == "Mouse" then
                                    local mouseLoc = UserInputService:GetMouseLocation()
                                    originX = mouseLoc.X; originY = mouseLoc.Y
                                end
                                tracer.From = Vector2.new(originX, originY); tracer.To = Vector2.new(sp.X, sp.Y); tracer.Color = espDrawCol; tracer.Thickness = 1.5; tracer.Transparency = 0.8
                                tracer.Visible = true
                            end
                            local health = espAllowed and S.ESPHealth
                            local bar = espPart(pool, "healthBarOutline", "Square", health)
                            local inner = espPart(pool, "healthBarFill", "Square", health)
                            local healthText = espPart(pool, "healthText", "Text", health)
                            if health then
                                local ratio = math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)
                                local color = Color3.fromRGB(255 * (1 - ratio), 255 * ratio, 0)
                                if bar and inner then
                                    bar.Position, bar.Size = Vector2.new(topLeft.X - 5, topLeft.Y), Vector2.new(2, height)
                                    bar.Color, bar.Thickness, bar.Filled = Color3.new(0, 0, 0), 1, true
                                    inner.Position = Vector2.new(topLeft.X - 4, topLeft.Y + 1)
                                    inner.Size = Vector2.new(1, math.max(0, height - 2) * ratio)
                                    inner.Color, inner.Filled = color, true
                                    bar.Visible, inner.Visible = true, true
                                end
                                if healthText then
                                    local ok, err = pcall(setESPText, healthText, string.format("%d HP", math.floor(hum.Health)), 11, color, Vector2.new(topLeft.X + width / 2, bottomRight.Y + 2))
                                    if not ok then safeHideDrawing(healthText); reportESPError(err) end
                                end
                            end
                            local nameTag = espPart(pool, "nameTag", "Text", espAllowed and S.ESPNames)
                            if nameTag then
                                local formatMode = S.ESPNameFormat or "Both"
                                local nameText = p.DisplayName
                                if formatMode == "Both" or formatMode == "Both (Display & User)" then
                                    if p.DisplayName ~= p.Name then
                                        nameText = string.format("%s (@%s)", p.DisplayName, p.Name)
                                    else
                                        nameText = "@" .. p.Name
                                    end
                                elseif formatMode == "Username Only" then
                                    nameText = "@" .. p.Name
                                else
                                    nameText = p.DisplayName
                                end
                                local ok, err = pcall(setESPText, nameTag, nameText, 13, Color3.new(1, 1, 1), Vector2.new(topLeft.X + width / 2, topLeft.Y - 16))
                                if not ok then safeHideDrawing(nameTag); reportESPError(err) end
                            end
                            local distText = espPart(pool, "distText", "Text", espAllowed and S.ESPDistances)
                            if distText then
                                local ok, err = pcall(setESPText, distText, string.format("%d studs", dist), 10, Color3.fromRGB(200, 200, 200), Vector2.new(topLeft.X + width / 2, bottomRight.Y + (health and 15 or 2)))
                                if not ok then safeHideDrawing(distText); reportESPError(err) end
                            end
                            if S.SkeletonESP and espAllowed then
                                local useBones = char:FindFirstChild("UpperTorso") and bonesR15 or bonesR6
                                if not pool.skeleton then pool.skeleton = {} end
                                if #pool.skeleton < #useBones then
                                    for i = #pool.skeleton + 1, #useBones do table.insert(pool.skeleton, newDrawing("Line")) end
                                end
                                for i, bone in ipairs(useBones) do
                                    local line = pool.skeleton[i]
                                    if line then
                                        local pos1 = getNodePosition(char, bone[1])
                                        local pos2 = getNodePosition(char, bone[2])
                                        if pos1 and pos2 then
                                            local sp1, on1 = Camera:WorldToViewportPoint(pos1)
                                            local sp2, on2 = Camera:WorldToViewportPoint(pos2)
                                            if sp1.Z > 0 and sp2.Z > 0 and (on1 or on2) then
                                                line.Visible = true
                                                line.From = Vector2.new(sp1.X, sp1.Y)
                                                line.To = Vector2.new(sp2.X, sp2.Y)
                                                line.Color = espDrawCol
                                                line.Thickness = 1
                                            else
                                                line.Visible = false
                                            end
                                        else
                                            line.Visible = false
                                        end
                                    end
                                end
                                for i = #useBones + 1, #pool.skeleton do
                                    pool.skeleton[i].Visible = false
                                end
                            else
                                if pool.skeleton then
                                    for _, line in ipairs(pool.skeleton) do line.Visible = false end
                                end
                            end

                            local losLine = espPart(pool, "losLine", "Line", losAllowed)
                            if losLine then
                                local head = char:FindFirstChild("Head") or hrp
                                local startPos = head.Position
                                local endPos = startPos + (head.CFrame.LookVector * (S.LineOfSightLength or 30))

                                local startScreen, startOnScreen = Camera:WorldToViewportPoint(startPos)
                                local endScreen, endOnScreen = Camera:WorldToViewportPoint(endPos)

                                if startOnScreen and endOnScreen and startScreen.Z > 0 and endScreen.Z > 0 then
                                    losLine.From = Vector2.new(startScreen.X, startScreen.Y)
                                    losLine.To = Vector2.new(endScreen.X, endScreen.Y)
                                    losLine.Color = espDrawCol
                                    losLine.Thickness = 1.5
                                    losLine.Transparency = 0.8
                                    losLine.Visible = true
                                else
                                    losLine.Visible = false
                                end
                            end
                        else
                            hideESP(p)
                        end
                    end
                else
                    hideESP(p)
                end
            end)
            if not success then
                reportESPError(err)
                hideESP(p)
            end
        end
    else
        if next(S.ESPPool) ~= nil then
            if VH.Cleanup and VH.Cleanup.destroyAllESP then
                VH.Cleanup.destroyAllESP()
            else
                hideAllESP()
            end
        end
    end

    if S.OverheadInfo and Utils.createOverhead then
        for _, p in ipairs(activePlayers) do
            if p ~= localPlayer then
                pcall(Utils.createOverhead, p)
            end
        end
    end
end
pcall(function() RunService:UnbindFromRenderStep("VoidESPUpdate") end)
RunService:BindToRenderStep("VoidESPUpdate", Enum.RenderPriority.Camera.Value + 1, updateESPAndAimbot)

local updateCoordinates = VH.HUDStats.start()

local flingAllTarget, flingAllTime = nil, 0
local lastFireTouchTime = 0

function State.releaseWallRun()
    local hum = State.wallHum
    State.wasWallRunning, State.wallHum = false, nil
    if hum and hum.Parent and hum.PlatformStand then
        hum.PlatformStand = State.wallPrevious
    end
end
Utils.registerCleanup("WallRun", State.releaseWallRun)

State.changedAnchors = setmetatable({}, {__mode = "k"})
function State.releaseAnchors()
    for part in pairs(State.changedAnchors) do
        if State.anchorCharacter and part:IsDescendantOf(State.anchorCharacter) then part.Anchored = true end
    end
    table.clear(State.changedAnchors)
    State.anchorCharacter = nil
end
Utils.registerCleanup("AntiAnchor", State.releaseAnchors)

local autoInteractPrompts
local autoInteractConn = nil
local autoInteractToken = 0
local autoInteractActive = false

local function stopAutoInteractCache()
    autoInteractActive = false
    autoInteractToken = autoInteractToken + 1
    if autoInteractConn then
        pcall(function() autoInteractConn:Disconnect() end)
        autoInteractConn = nil
    end
    autoInteractPrompts = nil
end

local function startAutoInteractCache()
    stopAutoInteractCache()
    autoInteractPrompts = setmetatable({}, { __mode = "k" })
    autoInteractActive = true
    local myToken = autoInteractToken
    if Workspace then
        autoInteractConn = Workspace.DescendantAdded:Connect(function(desc)
            if autoInteractActive and autoInteractToken == myToken and desc.ClassName == "ProximityPrompt" then
                autoInteractPrompts[desc] = true
            end
        end)
        task.spawn(function()
            local stack = Workspace:GetChildren()
            local sp = #stack
            local steps = 0
            local sliceStart = os.clock()
            while sp > 0 do
                if not autoInteractActive or autoInteractToken ~= myToken or not State.uiRunning then return end
                local node = stack[sp]
                stack[sp] = nil
                sp = sp - 1
                if node and node.Parent and not node:IsA("Terrain") then
                    if node.ClassName == "ProximityPrompt" then
                        autoInteractPrompts[node] = true
                    else
                        local children = node:GetChildren()
                        for i = 1, #children do
                            sp = sp + 1
                            stack[sp] = children[i]
                        end
                    end
                end
                steps = steps + 1
                if steps % 128 == 0 and (os.clock() - sliceStart) >= 0.0015 then
                    RunService.Heartbeat:Wait()
                    sliceStart = os.clock()
                end
            end
        end)
    end
end
if Utils.registerCleanup then
    Utils.registerCleanup("AutoInteractCache", stopAutoInteractCache)
end

local function getNextFlingAllTarget(currentTarget)
    local candidates = {}
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LP and p.Character then
            local hrp = p.Character:FindFirstChild("HumanoidRootPart") or p.Character:FindFirstChild("Torso") or p.Character.PrimaryPart
            local hum = p.Character:FindFirstChildOfClass("Humanoid")
            if hrp and hum and hum.Health > 0 then table.insert(candidates, p) end
        end
    end
    if #candidates == 0 then return nil end
    local currentIndex = 0
    if currentTarget then for idx, p in ipairs(candidates) do if p == currentTarget then currentIndex = idx; break end end end
    local nextIndex = currentIndex + 1
    if nextIndex > #candidates then nextIndex = 1 end
    return candidates[nextIndex]
end

local lastCameraYaw = nil

local lastSpectateUpdate, lastSpectateTarget = 0, nil
local hadFlyState = false
table.insert(S.Connections, RunService.Heartbeat:Connect(function(dt)
    if not State.uiRunning then return end
    pcall(function()
        if Utils and Utils.syncRobloxNametagVisibility then
            pcall(Utils.syncRobloxNametagVisibility)
        end
    end)

    local myChar = getChar(); local myHRP = getHRP(); local myHum = getHum()

    local currentCameraCFrame = Camera.CFrame
    local _, currentYaw, _ = currentCameraCFrame:ToEulerAnglesYXZ()
    local deltaYaw = 0
    if lastCameraYaw then
        deltaYaw = currentYaw - lastCameraYaw
        if deltaYaw > math.pi then deltaYaw = deltaYaw - 2 * math.pi
        elseif deltaYaw < -math.pi then deltaYaw = deltaYaw + 2 * math.pi
        end
    end
    lastCameraYaw = currentYaw

    if not S.AntiAnchor or State.anchorCharacter ~= myChar or S.GhostMode then
        if State.anchorCharacter then State.releaseAnchors() end
    end
    if S.AntiAnchor and not S.GhostMode and myChar then
        State.anchorCharacter = myChar
        for _, part in ipairs(myChar:GetDescendants()) do
            if part:IsA("BasePart") and part.Anchored then
                State.changedAnchors[part] = true
                part.Anchored = false
            end
        end
    end
    if S.AntiSit and not S.DriftActive and myHum and myHum.Sit then pcall(function() myHum.Sit = false end) end
    if S.NoRecoil and myHum then pcall(function() myHum.CameraOffset = Vector3.zero end) end
    if S.Fly then pcall(updateFlyVelocity) end

    if S.InstantRespawn and myHum and myHum.Health <= 0 and Utils.requestRespawnOnce then Utils.requestRespawnOnce(myHum) end

    if S.Fly or S.FlyBypass then
        hadFlyState = true
    end
    if S.FlyBypass and (S.FlyBypassVersion == "V1") and myHum and myHRP then
        if State.rememberFlightStand then State.rememberFlightStand(myHum) end
        myHum.PlatformStand = true
        pcall(function()
            myHRP.AssemblyLinearVelocity = Vector3.zero
            myHRP.AssemblyAngularVelocity = Vector3.zero
        end)
        if myHRP:FindFirstChild("VoidBypassFly") then myHRP.VoidBypassFly:Destroy() end
        if myHRP:FindFirstChild("VoidBypassBG") then myHRP.VoidBypassBG:Destroy() end

        local speed = S.FlySpeed or 60
        local moveDir = Vector3.zero
        local cameraCF = Camera.CFrame
        local lookVec = cameraCF.LookVector
        local rightVec = cameraCF.RightVector

        if UserInputService:IsKeyDown(Enum.KeyCode.W) then moveDir = moveDir + lookVec end
        if UserInputService:IsKeyDown(Enum.KeyCode.S) then moveDir = moveDir - lookVec end
        if UserInputService:IsKeyDown(Enum.KeyCode.A) then moveDir = moveDir - rightVec end
        if UserInputService:IsKeyDown(Enum.KeyCode.D) then moveDir = moveDir + rightVec end
        if moveDir.Magnitude == 0 and myHum and myHum.MoveDirection.Magnitude > 0.05 then
            local flatLook = Vector3.new(lookVec.X, 0, lookVec.Z)
            local flatRight = Vector3.new(rightVec.X, 0, rightVec.Z)
            if flatLook.Magnitude > 0.01 and flatRight.Magnitude > 0.01 then
                moveDir = (lookVec * myHum.MoveDirection:Dot(flatLook.Unit)) + (rightVec * myHum.MoveDirection:Dot(flatRight.Unit))
            end
        end
        if UserInputService:IsKeyDown(Enum.KeyCode.Space) or State.mobileFlyUp then moveDir = moveDir + Vector3.new(0, 1, 0) end
        if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or State.mobileFlyDown then moveDir = moveDir - Vector3.new(0, 1, 0) end

        local frameDelta = dt or 0.016
        if moveDir.Magnitude > 0 then
            moveDir = moveDir.Unit
            local newPos = myHRP.Position + (moveDir * (speed * frameDelta))
            myHRP.CFrame = CFrame.new(newPos, newPos + lookVec)
        else
            myHRP.CFrame = CFrame.new(myHRP.Position, myHRP.Position + lookVec)
        end
    elseif hadFlyState and not S.FlyBypass and myHRP then
        if myHRP:FindFirstChild("VoidBypassFly") then myHRP.VoidBypassFly:Destroy() end
        if myHRP:FindFirstChild("VoidBypassBG") then myHRP.VoidBypassBG:Destroy() end
        if not S.Fly then
            if myHRP:FindFirstChild("VoidFlyBV") then myHRP.VoidFlyBV:Destroy() end
            if myHRP:FindFirstChild("VoidFlyBG") then myHRP.VoidFlyBG:Destroy() end
            hadFlyState = false
        end
    end

    pcall(function()
        if State.updateClimb and (S.Climb or State.wasClimbing) then
            State.updateClimb(myChar, myHRP, myHum)
        end
    end)

    pcall(function()
        if State.wallHum and State.wallHum ~= myHum then State.releaseWallRun() end
        if S.WallRun and myChar and myHRP and myHum and not S.Fly and not S.FlyBypass
            and not State.wasClimbing and (not myHum.PlatformStand or State.wallHum == myHum)
            and not State.isBindingKey and not UserInputService:GetFocusedTextBox() then
            local flatMove = Vector3.new(myHum.MoveDirection.X, 0, myHum.MoveDirection.Z)
            local stickForward = (flatMove.Magnitude > 0.15) and (myHRP.CFrame.LookVector:Dot(flatMove.Unit) > 0.20)
            if (UserInputService:IsKeyDown(Enum.KeyCode.W) or stickForward) and myHum.FloorMaterial == Enum.Material.Air then
                local rayParams = RaycastParams.new(); rayParams.FilterType = Enum.RaycastFilterType.Exclude; rayParams.FilterDescendantsInstances = {myChar}
                local rightRay = Workspace:Raycast(myHRP.Position, myHRP.CFrame.RightVector * 3, rayParams)
                local leftRay = Workspace:Raycast(myHRP.Position, -myHRP.CFrame.RightVector * 3, rayParams)
                if rightRay or leftRay then
                    if not State.wallHum then State.wallHum, State.wallPrevious = myHum, myHum.PlatformStand end
                    myHum.PlatformStand = true
                    local upVel = Vector3.new(0, 5, 0)
                    local fwdVel = myHRP.CFrame.LookVector * 25
                    myHRP.AssemblyLinearVelocity = Vector3.new(fwdVel.X, upVel.Y, fwdVel.Z)
                    State.wasWallRunning = true
                else
                    if State.wasWallRunning then
                        State.releaseWallRun()
                        myHRP.AssemblyLinearVelocity = (myHRP.CFrame.LookVector * 15) + Vector3.new(0, 40, 0)
                        myHum:ChangeState(Enum.HumanoidStateType.Jumping)
                    end
                end
            elseif State.wallHum then
                State.releaseWallRun()
            end
        elseif State.wallHum then
            State.releaseWallRun()
        end
    end)

    pcall(function()
        if myHum then
            if not S.DriftActive then
                local isSprinting = S.SprintEnabled and (State.shiftSprintHeld or State.mobileSprintHold)
                if isSprinting then
                    Utils.updateSprint(myHum)
                else
                    if State.sprintApplied then Utils.releaseSprint() end
                    if S.ForceWalkSpeed then Utils.applyWalkSpeed(myHum) end
                end
            end
            if S.ForceJumpPower then Utils.applyJumpPower(myHum) end
        end
    end)

    if S.BHop and myHRP and myHum then
        pcall(updateBHop, myHRP, myHum, dt)
    elseif bhopRoot or (not S.BHop and bhopJumpConn) then
        if not S.BHop then State.syncJumpListener() end
        resetBHopSurface()
    end

    pcall(function()
        if S.AirWalk then
            if myHRP then
                local vSpeed = S.AirWalkVerticalSpeed or 10
                local deltaY = vSpeed * (dt or (1 / 60))
                if not S.AirWalkPlat or not S.AirWalkPlat.Parent then
                    local plat = Instance.new("Part")
                    plat.Name = "VoidAirWalkPlat"
                    plat.Size = Vector3.new(10, 1, 10)
                    plat.Anchored = true
                    plat.CanCollide = true
                    plat.Transparency = 1
                    plat.Parent = Workspace
                    local initY = myHRP.Position.Y - 3.5
                    plat.CFrame = CFrame.new(myHRP.Position.X, initY, myHRP.Position.Z)
                    S.AirWalkPlat = plat
                else
                    local targetY = S.AirWalkPlat.Position.Y
                    local airUp = UserInputService:IsKeyDown(Enum.KeyCode.Space) or State.mobileFlyUp
                    local airDn = UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or UserInputService:IsKeyDown(Enum.KeyCode.C) or State.mobileFlyDown
                    if airUp then
                        targetY = targetY + deltaY
                    elseif airDn then
                        targetY = targetY - deltaY
                    end
                    if math.abs(myHRP.Position.Y - targetY) > 50 and not airUp and not airDn then
                        targetY = myHRP.Position.Y - 3.5
                    end
                    S.AirWalkPlat.CFrame = CFrame.new(myHRP.Position.X, targetY, myHRP.Position.Z)
                end
            end
        else
            if S.AirWalkPlat then
                pcall(function() S.AirWalkPlat:Destroy() end)
                S.AirWalkPlat = nil
            end
        end
    end)

    pcall(function()
        if S.WaterWalk and myHRP and myChar then
            if not S.WaterRaycastParams then S.WaterRaycastParams = RaycastParams.new(); S.WaterRaycastParams.FilterType = Enum.RaycastFilterType.Exclude; S.WaterRaycastParams.IgnoreWater = false end
            S.WaterRaycastParams.FilterDescendantsInstances = {myChar, S.WaterPlat}
            local raycastResult = Workspace:Raycast(myHRP.Position + Vector3.new(0, 2, 0), Vector3.new(0, -10, 0), S.WaterRaycastParams)
            if raycastResult and raycastResult.Material == Enum.Material.Water then
                if not S.WaterPlat then local plat = Instance.new("Part"); plat.Name = "VoidWaterPlat"; plat.Size = Vector3.new(100, 1, 100); plat.Anchored = true; plat.Transparency = 1; plat.CanCollide = true; plat.Parent = Workspace; S.WaterPlat = plat end
                S.WaterPlat.CFrame = CFrame.new(myHRP.Position.X, raycastResult.Position.Y - 0.5, myHRP.Position.Z)
            else
                if S.WaterPlat then S.WaterPlat:Destroy(); S.WaterPlat = nil end
            end
        else
            if S.WaterPlat then S.WaterPlat:Destroy(); S.WaterPlat = nil end
        end
    end)

    pcall(function()
        if S.AntiVoid and myHRP and myHum and myHum.Health > 0 then
            local isGrounded = (myHum.FloorMaterial ~= Enum.Material.Air) and math.abs(myHRP.AssemblyLinearVelocity.Y) < 3
            if isGrounded and myHRP.Position.Y > (S.AntiVoidY or -500) then
                S.LastSafePosition = myHRP.CFrame
            elseif myHRP.Position.Y <= (S.AntiVoidY or -500) then
                if not S.LastAntiVoidTime or (tick() - S.LastAntiVoidTime) > 1.2 then
                    S.LastAntiVoidTime = tick()
                    myHRP.AssemblyLinearVelocity = Vector3.zero
                    myHRP.AssemblyAngularVelocity = Vector3.zero
                    if typeof(S.LastSafePosition) == "CFrame" and S.LastSafePosition.Position.Y > (S.AntiVoidY or -500) then
                        myHRP.CFrame = S.LastSafePosition + Vector3.new(0, 3, 0)
                    else
                        myHRP.CFrame = CFrame.new(myHRP.Position.X, (S.AntiVoidY or -500) + 40, myHRP.Position.Z)
                    end
                    notify("Anti-Void pulled you back to safety!", Color3.fromRGB(218, 170, 42))
                end
            end
        end
    end)

    pcall(function()
        if S.FollowActive and S.FollowTarget and S.FollowTarget == State.currentSpectateTarget and not State.activeTeleportTween then
            local tgtHRP = S.FollowTarget.Character and (S.FollowTarget.Character:FindFirstChild("HumanoidRootPart") or S.FollowTarget.Character:FindFirstChild("Torso") or S.FollowTarget.Character.PrimaryPart)
            if tgtHRP then teleportToHRP(tgtHRP) end
        end
    end)

    if S.GravityEnabled and State.applyGravity then State.applyGravity() end

    pcall(function()
        if S.FullBright then
            Lighting.Ambient = Color3.new(1, 1, 1)
            Lighting.OutdoorAmbient = Color3.new(1, 1, 1)
            Lighting.ClockTime = 14
        elseif S.TimeCycle then
            S.TimeOfDay = ((S.TimeOfDay or Lighting.ClockTime) + dt * S.TimeCycleSpeed * 0.1) % 24
            Lighting.ClockTime = S.TimeOfDay
        end
    end)

    pcall(function() if S.Spin and myHRP then myHRP.CFrame = myHRP.CFrame * CFrame.Angles(0, math.rad(S.SpinSpeed) * math.min(dt, 0.1) * 60, 0) end end)

    pcall(function()
        if S.AutoInteract and myHRP then
            if State.isBindingKey or UserInputService:GetFocusedTextBox() then return end
            if not autoInteractActive then
                startAutoInteractCache()
            end
            local now = tick()
            if not State.lastAutoInteractTick or (now - State.lastAutoInteractTick) >= 0.1 then
                State.lastAutoInteractTick = now
                local radius = S.AutoInteractRadius or 15
                local myPos = myHRP.Position
                for prompt, _ in pairs(autoInteractPrompts) do
                    if not prompt or not prompt.Parent then
                        autoInteractPrompts[prompt] = nil
                    elseif prompt.Enabled then
                        local pParent = prompt.Parent
                        local pos = nil
                        if pParent:IsA("BasePart") then
                            pos = pParent.Position
                        elseif pParent:IsA("Attachment") then
                            pos = pParent.WorldPosition
                        end
                        if pos and (myPos - pos).Magnitude <= radius then
                            pcall(fireproximityprompt, prompt)
                        end
                    end
                end
            end
        elseif autoInteractActive then
            stopAutoInteractCache()
        end
    end)

    pcall(function()
        if S.FireTouchinterestsActive and myHRP then
            local now = tick()
            if now - lastFireTouchTime >= 0.3 then
                lastFireTouchTime = now
                local filter = (S.FireTouchFilter or ""):lower()
                local maxDist = S.FireTouchDistance or 100
                for _, descendant in ipairs(Workspace:GetDescendants()) do
                    if descendant:IsA("TouchTransmitter") then
                        local part = descendant.Parent
                        if part and part:IsA("BasePart") then
                            local matches = (filter == "") or part.Name:lower():find(filter, 1, true)
                            if matches then
                                local dist = (part.Position - myHRP.Position).Magnitude
                                if dist <= maxDist then
                                    task.spawn(function()
                                        firetouchinterest(myHRP, part, 0)
                                        task.wait(0.01)
                                        firetouchinterest(myHRP, part, 1)
                                    end)
                                end
                            end
                        end
                    end
                end
            end
        end
    end)

    pcall(function()
        if S.ToolMagnet and myHRP and not State.isBindingKey and not UserInputService:GetFocusedTextBox() then
            local now = tick()
            if not State.lastToolMagnetTick or (now - State.lastToolMagnetTick) >= 0.2 then
                State.lastToolMagnetTick = now
                for _, item in ipairs(Workspace:GetDescendants()) do
                    if item:IsA("Tool") and item.Parent == Workspace and item:FindFirstChild("Handle") then item.Handle.CFrame = myHRP.CFrame end
                end
            end
        end
    end)

    pcall(function()
        if S.AutoJump and myHum and myHRP and not State.isBindingKey and not UserInputService:GetFocusedTextBox() and myHum.FloorMaterial ~= Enum.Material.Air then
            local edgeRay = Ray.new(myHRP.Position + (myHRP.CFrame.LookVector * 2), Vector3.new(0, -5, 0))
            local hit = Workspace:FindPartOnRay(edgeRay, myChar)
            if not hit then myHum:ChangeState(Enum.HumanoidStateType.Jumping) end
        end
    end)

    pcall(function()
        if S.KillAura and myChar and myHRP then
            local tool = myChar:FindFirstChildOfClass("Tool")
            if tool and tool:FindFirstChild("Handle") then
                for _, p in ipairs(Players:GetPlayers()) do
                    local root = p.Character and (p.Character:FindFirstChild("HumanoidRootPart") or p.Character:FindFirstChild("Torso") or p.Character.PrimaryPart)
                    if p ~= LP and p.Character and root and p.Character:FindFirstChild("Humanoid") and p.Character.Humanoid.Health > 0 then
                        if (root.Position - myHRP.Position).Magnitude <= S.KillAuraRange then
                            firetouchinterest(tool.Handle, root, 0); firetouchinterest(tool.Handle, root, 1)
                        end
                    end
                end
            end
        end
    end)

    pcall(function()
        local targetPlayer = State.currentSpectateTarget
        if targetPlayer == lastSpectateTarget and (not targetPlayer or os.clock() - lastSpectateUpdate < 0.15) then return end
        lastSpectateTarget, lastSpectateUpdate = targetPlayer, os.clock()
        if targetPlayer then
            if not targetPlayer.Parent then
                if Utils.resetCameraToSelf then Utils.resetCameraToSelf() end
                specNameRow:SetValue("--"); specHpRow:SetValue("--"); specTeamRow:SetValue("--")
            else
                local targetChar = targetPlayer.Character
                local targetHum = targetChar and targetChar:FindFirstChildOfClass("Humanoid")
                local teamCol = targetPlayer.Team and targetPlayer.Team.TeamColor.Color or Color3.fromRGB(200, 200, 200)
                local teamName = (targetPlayer.Team and targetPlayer.Team.Name) or "Neutral"
                specNameRow:SetValue(targetPlayer.DisplayName); specNameRow:SetColor(teamCol)
                if targetHum then
                    specHpRow:SetValue(string.format("%d HP / %d", math.floor(targetHum.Health), math.floor(targetHum.MaxHealth)))
                    if State.spectateHudSubLabel and State.spectateHudSubLabel.Parent then
                        State.spectateHudSubLabel.Text = string.format("@%s • %d/%d HP • %s", targetPlayer.Name, math.floor(targetHum.Health), math.floor(targetHum.MaxHealth), teamName)
                    end
                else
                    specHpRow:SetValue("Spawning...")
                end
                specTeamRow:SetValue(teamName)
            end
        else
            specNameRow:SetColor(Color3.new(1, 1, 1))
            specNameRow:SetValue("--"); specHpRow:SetValue("--"); specTeamRow:SetValue("--")
        end
    end)

    updateCoordinates(dt, myHRP)

    pcall(function()
        if S.FlingActive and S.FlingTarget and myHRP then
            if not S.FlingTarget:IsDescendantOf(Players) then
                S.FlingActive = false
                local mod = moduleButtons and moduleButtons["Fling Player"]
                if mod and mod.SetActive then mod.SetActive(false) end
                notify("Fling target left the game!", Color3.fromRGB(218, 38, 38))
            else
                local targetChar = S.FlingTarget.Character
                local targetHRP = targetChar and (targetChar:FindFirstChild("HumanoidRootPart") or targetChar:FindFirstChild("Torso") or targetChar.PrimaryPart)
                local targetHum = targetChar and targetChar:FindFirstChildOfClass("Humanoid")
                if targetHRP and targetHum and targetHum.Health > 0 then
                    myHRP.CFrame = targetHRP.CFrame * CFrame.new(0, 0, 0.5)
                    myHRP.AssemblyLinearVelocity = Vector3.new(0, 25000, 0)
                    myHRP.AssemblyAngularVelocity = Vector3.new(0, 75000, 0)
                else
                    if S.FlingContinuous ~= false then
                        myHRP.AssemblyLinearVelocity = Vector3.zero
                        myHRP.AssemblyAngularVelocity = Vector3.zero
                    else
                        S.FlingActive = false
                        local mod = moduleButtons and moduleButtons["Fling Player"]
                        if mod and mod.SetActive then mod.SetActive(false) end
                        notify("Fling target lost or dead!", Color3.fromRGB(218, 38, 38))
                    end
                end
            end
        elseif S.FlingAllActive and myHRP then
            local now = tick()
            local targetChar = flingAllTarget and flingAllTarget.Character
            local targetHRP = targetChar and (targetChar:FindFirstChild("HumanoidRootPart") or targetChar:FindFirstChild("Torso") or targetChar.PrimaryPart)
            local targetHum = targetChar and targetChar:FindFirstChildOfClass("Humanoid")
            if not targetHRP or not targetHum or targetHum.Health <= 0 or (now - flingAllTime) >= 0.5 then
                flingAllTarget = getNextFlingAllTarget(flingAllTarget); flingAllTime = now
                if flingAllTarget then targetChar = flingAllTarget.Character; targetHRP = targetChar and (targetChar:FindFirstChild("HumanoidRootPart") or targetChar:FindFirstChild("Torso") or targetChar.PrimaryPart)
                else targetHRP = nil end
            end
            if targetHRP then
                myHRP.CFrame = targetHRP.CFrame * CFrame.new(0, 0, 1)
                myHRP.AssemblyLinearVelocity = Vector3.new(0, 1000, 0); myHRP.AssemblyAngularVelocity = Vector3.new(0, 50000, 0)
            end
        end
    end)
end))

local function walkWorker()
    local movelFling = 0.1
    local wasWalkFling = false
    while State.uiRunning and S.WalkFling do
        RunService.Heartbeat:Wait()
        if S.WalkFling and State.uiRunning then
            local character = LP.Character
            local root = character and (character:FindFirstChild("HumanoidRootPart") or character:FindFirstChild("Torso") or character.PrimaryPart)
            local hum = character and character:FindFirstChildOfClass("Humanoid")

            while State.uiRunning and S.WalkFling and not (character and character.Parent and root and root.Parent and hum and hum.Health > 0) do
                RunService.Heartbeat:Wait()
                character = LP.Character
                root = character and (character:FindFirstChild("HumanoidRootPart") or character:FindFirstChild("Torso") or character.PrimaryPart)
                hum = character and character:FindFirstChildOfClass("Humanoid")
            end

            if S.WalkFling and State.uiRunning and character and character.Parent and root and root.Parent and hum and hum.Health > 0 then
                if not wasWalkFling then
                    wasWalkFling = true
                    if not State.walkFlingPreviousSpeed and not S.ForceWalkSpeed and not S.TallAnim and not State.sprintApplied and not S.BHop and not S.DriftActive and hum.WalkSpeed > 0 then
                        State.walkFlingPreviousSpeed = hum.WalkSpeed
                    end
                end

                local oldGyro = root:FindFirstChild("_wasorWalkFlingGyro")
                if oldGyro then pcall(function() oldGyro:Destroy() end) end

                if not S.ForceWalkSpeed and not S.TallAnim and not S.DriftActive and not State.sprintApplied then
                    if S.WalkFlingSpeed and hum.WalkSpeed ~= S.WalkFlingSpeed then
                        hum.WalkSpeed = S.WalkFlingSpeed
                    end
                end

                if root.AssemblyAngularVelocity.Magnitude > 25 then
                    root.AssemblyAngularVelocity = Vector3.zero
                end

                local vel = root.AssemblyLinearVelocity
                if vel.Magnitude > 500 or vel.X ~= vel.X or vel.Y ~= vel.Y or vel.Z ~= vel.Z then
                    vel = Vector3.zero
                end

                root.AssemblyLinearVelocity = vel * 10000 + Vector3.new(0, 10000, 0)

                RunService.RenderStepped:Wait()
                if S.WalkFling and State.uiRunning then
                    if character and character.Parent and root and root.Parent then
                        root.AssemblyLinearVelocity = vel
                        if root.AssemblyAngularVelocity.Magnitude > 25 then
                            root.AssemblyAngularVelocity = Vector3.zero
                        end
                    end

                    RunService.Stepped:Wait()
                    if S.WalkFling and State.uiRunning then
                        if character and character.Parent and root and root.Parent then
                            root.AssemblyLinearVelocity = vel + Vector3.new(0, movelFling, 0)
                            movelFling = movelFling * -1
                        end
                    else
                        wasWalkFling = false
                        if Utils.stopWalkFling then pcall(Utils.stopWalkFling) end
                    end
                else
                    wasWalkFling = false
                    if Utils.stopWalkFling then pcall(Utils.stopWalkFling) end
                end
            end
        else
            if wasWalkFling then
                wasWalkFling = false
                if Utils.stopWalkFling then
                    pcall(Utils.stopWalkFling)
                else
                    local root = getHRP()
                    if root then
                        local g = root:FindFirstChild("_wasorWalkFlingGyro")
                        if g then pcall(function() g:Destroy() end) end
                        root.AssemblyLinearVelocity = Vector3.zero
                        root.AssemblyAngularVelocity = Vector3.zero
                    end
                end
            end
        end
    end
end

do
    local job
    local function stop()
        if job and job ~= coroutine.running() then pcall(task.cancel, job) end
        job = nil
    end
    function State.syncWalkWorker()
        if not S.WalkFling or not State.uiRunning then stop(); return end
        if not job or coroutine.status(job) == "dead" then job = task.spawn(walkWorker) end
    end
    Utils.registerCleanup("WalkWorker", stop)
    State.syncWalkWorker()
end

local wasNoclipping = false
local noclipOrigCanCollide = setmetatable({}, {__mode = "k"})
local function releaseCollisions()
    for part, original in pairs(noclipOrigCanCollide) do
        if part.Parent and not part.CanCollide then part.CanCollide = original end
    end
    table.clear(noclipOrigCanCollide)
    wasNoclipping = false
end
Utils.registerCleanup("NoclipCollision", releaseCollisions)
local lastNoclipChar = nil

local function needsNoclip()
    local menuNoclip = (S.NoClip == true) and not S.DriftActive
    local isFlingActive = (S.WalkFling == true or S.FlingActive == true or S.FlingAllActive == true)
    local flingNoclip = isFlingActive and (S.FlingNoclip ~= false) and not S.DriftActive
    return menuNoclip or flingNoclip or State.activeTeleportTween ~= nil
end

function State.releaseNoclipIfIdle()
    if needsNoclip() or S.HeadSitActive or
        (S.FlyBypass and S.FlyBypassVersion ~= "V1" and S.FlyBypassAutoNoclip ~= false) then return end
    releaseCollisions()
    lastNoclipChar = nil
end

table.insert(S.Connections, RunService.Stepped:Connect(function()
    if not State.uiRunning then return end
    if not needsNoclip() then
        if wasNoclipping then State.releaseNoclipIfIdle() end
        return
    end
    local char = getChar()
    if char ~= lastNoclipChar then
        releaseCollisions()
        lastNoclipChar = char
    end

    if char then
        for _, p in ipairs(char:GetDescendants()) do
            if p:IsA("BasePart") then
                if noclipOrigCanCollide[p] == nil then
                    noclipOrigCanCollide[p] = p.CanCollide
                end
                p.CanCollide = false
            end
        end
    end
    wasNoclipping = true
end))

local function toggleUIVisibility()
    State.uiVisible = not State.uiVisible
    if UI and UI.animateToggleUI then
        UI.animateToggleUI(State.uiVisible)
    else
        local container = UI and UI.GetMainContainer and UI.GetMainContainer()
        if not container or not container.Parent then
            local sg = UI and UI.GetScreenGui and UI.GetScreenGui()
            if sg and sg.Parent then
                container = sg:FindFirstChild("MainUIContainer")
            end
        end
        if container then
            container.Visible = State.uiVisible
            local animScale = container:FindFirstChild("AnimScale")
            if animScale then animScale.Scale = 1.0 end
        end
    end
    updateHUDArrayList()
    if UI and UI.updateMenuBlur then
        pcall(UI.updateMenuBlur)
    end
end

local function isModDisabled(...)
    if not UI or not UI.isModuleDisabled then return false end
    for i = 1, select("#", ...) do
        local name = select(i, ...)
        if UI.isModuleDisabled(name) then return true end
    end
    return false
end

local function performClickDeletePart(target)
    if not target or isModDisabled("Click-Delete", "Click Delete") then return end
    if target.Parent and not target.Parent:FindFirstChildOfClass("Humanoid") and (not LP.Character or not target:IsDescendantOf(LP.Character)) then
        local delName = target.Name
        local s = pcall(function() target:Destroy() end)
        if not s or (target and target.Parent) then
            pcall(function() target.Parent = nil end)
        end
        if not target.Parent then
            notify("Deleted: " .. delName, Color3.fromRGB(50, 195, 75))
        else
            notify("Could not remove " .. delName, UI.PALETTE.TextMuted)
        end
    end
end

local function performClickTeleportPos(pos)
    if not pos or isModDisabled("Click-Teleport", "Click Teleport") then return end
    local hrp = getHRP(); local hum = getHum()
    if hrp then
        if hum then hum.Sit = false end
        hrp.CFrame = CFrame.new(pos + Vector3.new(0, 3, 0)) * hrp.CFrame.Rotation
        hrp.AssemblyLinearVelocity = Vector3.zero
        notify("Teleported!", Color3.fromRGB(50, 195, 75))
    end
end

State.triggerToggleMenu = toggleUIVisibility

State.triggerBlinkNow = function()
    if isModDisabled("Blink Teleport", "Blink") then return end
    local hrp = getHRP(); local hum = getHum()
    if hrp and hum and Camera then
        local dir
        if S.BlinkDirection == "Camera Look" then dir = Camera.CFrame.LookVector else dir = hum.MoveDirection.Magnitude > 0 and hum.MoveDirection or hrp.CFrame.LookVector end
        local targetPos = hrp.Position + dir.Unit * (S.BlinkDistance or 25)
        if not S.Fly then
            local raycastParams = RaycastParams.new(); raycastParams.FilterType = Enum.RaycastFilterType.Exclude; raycastParams.FilterDescendantsInstances = {LP.Character}
            local rayResult = Workspace:Raycast(targetPos + Vector3.new(0, 2, 0), Vector3.new(0, -15, 0), raycastParams)
            if rayResult then targetPos = Vector3.new(targetPos.X, rayResult.Position.Y + 3.0, targetPos.Z) end
        end
        hrp.CFrame = CFrame.new(targetPos) * hrp.CFrame.Rotation
        notify("Blinked forward safely!", Color3.fromRGB(50, 195, 75))
    end
end

State.triggerToggleFreecam = function()
    if State.isFreecam then
        if Utils.disableFreecam then Utils.disableFreecam() end
    elseif Utils.enableFreecam then
        Utils.enableFreecam()
    end
    notify("Freecam " .. (State.isFreecam and "ON" or "OFF"), Color3.fromRGB(218, 170, 42))
end

State.triggerToggleGhost = function()
    if isModDisabled("Ghost Mode") then return end
    local mod = moduleButtons["Ghost Mode"]
    if mod and mod.SetActive then
        mod.SetActive(not S.GhostMode)
    else
        S.GhostMode = not S.GhostMode
        if S.GhostMode then enableGhostMode() else disableGhostMode() end
    end
end

State.triggerChatMacro = function()
    if S.MacroText and S.MacroText ~= "" then
        pcall(function()
            local chatService = game:GetService("TextChatService")
            if chatService and chatService.ChatVersion == Enum.ChatVersion.TextChatService then
                local textChannel = chatService.TextChannels:FindFirstChild("RBXGeneral")
                if textChannel then textChannel:SendAsync(S.MacroText) end
            else
                local sayMsg = game:GetService("ReplicatedStorage"):FindFirstChild("DefaultChatSystemChatEvents")
                sayMsg = sayMsg and sayMsg:FindFirstChild("SayMessageRequest")
                if sayMsg then sayMsg:FireServer(S.MacroText, "All") end
            end
        end)
        notify("Chat macro sent!", Color3.fromRGB(50, 195, 75))
    else
        notify("Set Macro Text in Settings first!", Color3.fromRGB(241, 196, 15))
    end
end

State.triggerPanicDisableAll = function()
    if UI and UI.ResetAllToggles then UI:ResetAllToggles() end
    State.mobileFlyUp = false; State.mobileFlyDown = false
    State.mobileSprintHold = false; State.mobileAimbotHold = false
    State.mobileClickTpMode = false; State.mobileClickDelMode = false
    updateHUDArrayList()
    notify("PANIC! All modules disabled.", Color3.fromRGB(218, 38, 38))
end

State.triggerGrabUserIdCrosshair = function()
    local targetPart = Mouse and Mouse.Target
    if not targetPart and Camera then
        local vp = Camera.ViewportSize
        local ray = Camera:ViewportPointToRay(vp.X * 0.5, vp.Y * 0.5)
        local rp = RaycastParams.new(); rp.FilterType = Enum.RaycastFilterType.Exclude; rp.FilterDescendantsInstances = {LP.Character}
        local res = Workspace:Raycast(ray.Origin, ray.Direction * 500, rp)
        if res then targetPart = res.Instance end
    end
    local model = targetPart and targetPart:FindFirstAncestorOfClass("Model")
    local p = model and Players:GetPlayerFromCharacter(model)
    if p then
        if setclipboard then pcall(setclipboard, tostring(p.UserId)) end
        notify("Copied UserID: " .. p.UserId .. " (" .. p.DisplayName .. ")", Color3.fromRGB(50, 195, 75))
    else
        notify("Look/hover at a player first.", Color3.fromRGB(218, 38, 38))
    end
end

if UserInputService.TouchTapInWorld then
    table.insert(S.Connections, UserInputService.TouchTapInWorld:Connect(function(touchPosList, processedByUI)
        if not State.uiRunning or processedByUI or not Camera then return end
        if S.SilentAim and not isModDisabled("Silent Aim") then
            local target = getAimbotTarget()
            if target then
                task.spawn(function()
                    local oldCF = Camera.CFrame
                    Camera.CFrame = CFrame.new(oldCF.Position, target.Position)
                    RunService.RenderStepped:Wait()
                    Camera.CFrame = oldCF
                end)
            end
        end
        local isTouchMobile = UserInputService.TouchEnabled and (not UserInputService.KeyboardEnabled or State.S.MobileFloatingBindsEnabled)
        local delActive = State.mobileClickDelMode or (S.ClickDelete and (S.ClickDeleteModifier == "None" or isTouchMobile))
        local tpActive = State.mobileClickTpMode or (S.ClickTeleport and isTouchMobile)
        if not (delActive or tpActive) then return end
        local tapPos = touchPosList and touchPosList[1]
        if not tapPos then return end
        local unitRay = Camera:ViewportPointToRay(tapPos.X, tapPos.Y)
        local rp = RaycastParams.new()
        rp.FilterType = Enum.RaycastFilterType.Exclude
        if LP and LP.Character then rp.FilterDescendantsInstances = {LP.Character} end
        local hit = Workspace:Raycast(unitRay.Origin, unitRay.Direction * 1200, rp)
        if hit then
            if delActive then
                performClickDeletePart(hit.Instance)
            elseif tpActive then
                performClickTeleportPos(hit.Position)
            end
        end
    end))
end

table.insert(S.Connections, UserInputService.InputBegan:Connect(function(inp, gpe)
    if not State.uiRunning then return end
    if S.SilentAim and inp.UserInputType == Enum.UserInputType.MouseButton1 and not UserInputService:GetFocusedTextBox() then
        if not isModDisabled("Silent Aim") then
            local target = getAimbotTarget()
            if target then
                task.spawn(function()
                    local oldCF = Camera.CFrame
                    Camera.CFrame = CFrame.new(oldCF.Position, target.Position)
                    RunService.RenderStepped:Wait()
                    Camera.CFrame = oldCF
                end)
            end
        end
    end
    if State.isBindingKey or (State.lastKeybindCaptureTick and (tick() - State.lastKeybindCaptureTick) < 0.25) then
        return
    end
    local activeToggleKey = (S.UIToggleKey and S.UIToggleKey ~= Enum.KeyCode.Unknown) and S.UIToggleKey or Enum.KeyCode.RightControl
    if inp.KeyCode == activeToggleKey then toggleUIVisibility(); return end
    if S.PanicKey and S.PanicKey ~= Enum.KeyCode.Unknown and inp.KeyCode == S.PanicKey and not UserInputService:GetFocusedTextBox() then
        UI:ResetAllToggles()
        State.uiVisible = false
        if UI and UI.animateToggleUI then
            UI.animateToggleUI(false)
        else
            local container = UI.GetMainContainer()
            if container then container.Visible = false end
        end
        updateHUDArrayList()
        if UI.updateMenuBlur then UI.updateMenuBlur() end
        notify("PANIC! All modules disabled.", Color3.fromRGB(218, 38, 38))
        return
    end
    if not gpe and not UserInputService:GetFocusedTextBox() and S.UserIDGrabKey and S.UserIDGrabKey ~= Enum.KeyCode.Unknown and inp.KeyCode == S.UserIDGrabKey then
        local mouseHit = Mouse.Target; local char = mouseHit and mouseHit.Parent; local p = char and Players:GetPlayerFromCharacter(char)
        if p then if setclipboard then setclipboard(tostring(p.UserId)) end; notify("Copied UserID: " .. p.UserId .. " (" .. p.DisplayName .. ")", Color3.fromRGB(50, 195, 75))
        else notify("No player found under mouse.", Color3.fromRGB(218, 38, 38)) end
        return
    end
    if gpe then return end
    if inp.UserInputType == Enum.UserInputType.MouseButton1 then
        local modKey = S.ClickDeleteModifier or "LeftAlt"
        local altDown = UserInputService:IsKeyDown(Enum.KeyCode.LeftAlt) or UserInputService:IsKeyDown(Enum.KeyCode.RightAlt)
        if modKey == "LeftControl" then
            altDown = UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or UserInputService:IsKeyDown(Enum.KeyCode.RightControl)
        elseif modKey == "LeftShift" then
            altDown = UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)
        elseif modKey == "None" then
            altDown = true
        end
        if (S.ClickDelete and altDown) or State.mobileClickDelMode then
            performClickDeletePart(Mouse.Target)
        elseif (S.ClickTeleport and UserInputService:IsKeyDown(Enum.KeyCode.LeftControl)) or State.mobileClickTpMode then
            if Mouse.Hit then performClickTeleportPos(Mouse.Hit.Position) end
        end
    end
    if UserInputService:GetFocusedTextBox() then return end
    if inp.UserInputType ~= Enum.UserInputType.Keyboard then return end
    local k = inp.KeyCode; if k == Enum.KeyCode.Unknown then return end

    if S.MacroKey and S.MacroKey ~= Enum.KeyCode.Unknown and k == S.MacroKey and S.MacroText and S.MacroText ~= "" then
        pcall(function()
            local chatService = game:GetService("TextChatService")
            if chatService and chatService.ChatVersion == Enum.ChatVersion.TextChatService then local textChannel = chatService.TextChannels:FindFirstChild("RBXGeneral"); if textChannel then textChannel:SendAsync(S.MacroText) end
            else local sayMsg = game:GetService("ReplicatedStorage"):FindFirstChild("DefaultChatSystemChatEvents"); sayMsg = sayMsg and sayMsg:FindFirstChild("SayMessageRequest"); if sayMsg then sayMsg:FireServer(S.MacroText, "All") end end
        end)
    end

    local handledByKey = false
    if S.SprintEnabled and k ~= Enum.KeyCode.Unknown and k == S.SprintKey then
        handledByKey = true
        Utils.beginSprintHold(k)
    elseif S.FlyKey and S.FlyKey ~= Enum.KeyCode.Unknown and k == S.FlyKey then
        handledByKey = true
        if not isModDisabled("Fly Mode", "Fly") then
            local mod = moduleButtons["Fly Mode"]
            if mod and mod.SetActive then
                mod.SetActive(not S.Fly, true)
                notify("Fly Mode " .. (S.Fly and "ON" or "OFF"), Color3.fromRGB(218, 170, 42))
            end
        end
    elseif S.NoClipKey and S.NoClipKey ~= Enum.KeyCode.Unknown and k == S.NoClipKey then
        handledByKey = true
        if not isModDisabled("Noclip", "NoClip") then
            local mod = moduleButtons["Noclip"]
            if mod and mod.SetActive then
                mod.SetActive(not S.NoClip, true)
                notify("Noclip " .. (S.NoClip and "ON" or "OFF"), Color3.fromRGB(218, 170, 42))
            end
        end
    elseif S.BHopKey and S.BHopKey ~= Enum.KeyCode.Unknown and k == S.BHopKey then
        handledByKey = true
        if not isModDisabled("Auto Bunnyhop", "Bunnyhop") then
            local mod = moduleButtons["Auto Bunnyhop"]
            if mod and mod.SetActive then
                mod.SetActive(not S.BHop, true)
                notify("Bunnyhop " .. (S.BHop and "ON" or "OFF"), Color3.fromRGB(218, 170, 42))
            end
        end
    elseif S.InfJumpKey and S.InfJumpKey ~= Enum.KeyCode.Unknown and k == S.InfJumpKey then
        handledByKey = true
        if not isModDisabled("Infinite Jump") then
            local mod = moduleButtons["Infinite Jump"]
            if mod and mod.SetActive then
                mod.SetActive(not S.InfJump, true)
                notify("Infinite Jump " .. (S.InfJump and "ON" or "OFF"), Color3.fromRGB(218, 170, 42))
            end
        end
    elseif S.JumpStrengthKey and S.JumpStrengthKey ~= Enum.KeyCode.Unknown and k == S.JumpStrengthKey then
        handledByKey = true
        if not isModDisabled("Jump Power") then
            local mod = moduleButtons["Jump Power"]
            if mod and mod.SetActive then
                mod.SetActive(not S.ForceJumpPower, true)
                notify("Jump Power " .. (S.ForceJumpPower and "ON" or "OFF"), Color3.fromRGB(218, 170, 42))
            end
        end
    elseif S.GhostKey and S.GhostKey ~= Enum.KeyCode.Unknown and k == S.GhostKey then
        handledByKey = true
        State.triggerToggleGhost()
    elseif S.BlinkKey and S.BlinkKey ~= Enum.KeyCode.Unknown and k == S.BlinkKey then
        handledByKey = true
        if not isModDisabled("Blink Teleport", "Blink") then
            local hrp = getHRP(); local hum = getHum()
            if hrp and hum then
                local dir
                if S.BlinkDirection == "Camera Look" then dir = Camera.CFrame.LookVector else dir = hum.MoveDirection.Magnitude > 0 and hum.MoveDirection or hrp.CFrame.LookVector end
                local targetPos = hrp.Position + dir.Unit * S.BlinkDistance
                if not S.Fly then
                    local raycastParams = RaycastParams.new(); raycastParams.FilterType = Enum.RaycastFilterType.Exclude; raycastParams.FilterDescendantsInstances = {LP.Character}
                    local rayResult = Workspace:Raycast(targetPos + Vector3.new(0, 2, 0), Vector3.new(0, -15, 0), raycastParams)
                    if rayResult then targetPos = Vector3.new(targetPos.X, rayResult.Position.Y + 3.0, targetPos.Z) end
                end
                hrp.CFrame = CFrame.new(targetPos) * hrp.CFrame.Rotation; notify("Blinked forward safely!", Color3.fromRGB(50, 195, 75))
            end
        end
    elseif S.AutoClickerKey and S.AutoClickerKey ~= Enum.KeyCode.Unknown and k == S.AutoClickerKey then
        handledByKey = true
        if not isModDisabled("Auto Clicker") then
            S.AutoClicker = not S.AutoClicker; notify("Auto Clicker " .. (S.AutoClicker and "ON" or "OFF"), Color3.fromRGB(218, 170, 42)); local mod = moduleButtons["Auto Clicker"]; if mod then mod.SetActive(S.AutoClicker) end
        end
    elseif S.WalkFlingKey and S.WalkFlingKey ~= Enum.KeyCode.Unknown and k == S.WalkFlingKey then
        handledByKey = true
        if not isModDisabled("Walk Fling") then
            local mod = moduleButtons["Walk Fling"]
            if mod and mod.SetActive then
                mod.SetActive(not S.WalkFling)
            else
                S.WalkFling = not S.WalkFling
                State.syncWalkWorker()
                if not S.WalkFling then
                    if Utils.stopWalkFling then
                        pcall(Utils.stopWalkFling)
                    else
                        local root = getHRP()
                        if root then
                            local g = root:FindFirstChild("_wasorWalkFlingGyro")
                            if g then pcall(function() g:Destroy() end) end
                            root.AssemblyLinearVelocity = Vector3.zero
                            root.AssemblyAngularVelocity = Vector3.zero
                        end
                    end
                end
            end
            notify("Walk Fling " .. (S.WalkFling and "ON" or "OFF"), Color3.fromRGB(218, 170, 42))
        end
    elseif S.MinimapKey and S.MinimapKey ~= Enum.KeyCode.Unknown and k == S.MinimapKey then
        handledByKey = true
        if not isModDisabled("Minimap") then
            S.MinimapActive = not S.MinimapActive; notify("Minimap " .. (S.MinimapActive and "ON" or "OFF"), Color3.fromRGB(218, 170, 42)); local mod = moduleButtons["Minimap"]; if mod then mod.SetActive(S.MinimapActive) end
        end
    elseif S.AutoplayBotKey and S.AutoplayBotKey ~= Enum.KeyCode.Unknown and k == S.AutoplayBotKey then
        handledByKey = true
        if not isModDisabled("Autoplay Bot") then
            S.AutoplayBot = not S.AutoplayBot; notify("Autoplay Bot " .. (S.AutoplayBot and "ON" or "OFF"), Color3.fromRGB(218, 170, 42)); local mod = moduleButtons["Autoplay Bot"]; if mod then mod.SetActive(S.AutoplayBot) end
        end
    elseif S.ViewportESPKey and S.ViewportESPKey ~= Enum.KeyCode.Unknown and k == S.ViewportESPKey then
        handledByKey = true
        if not isModDisabled("Viewport ESP") then
            S.ViewportESP = not S.ViewportESP
            notify("Viewport ESP " .. (S.ViewportESP and "ON" or "OFF"), Color3.fromRGB(218, 170, 42))
            local mod = moduleButtons["Viewport ESP"]
            if mod and mod.SetActive then mod.SetActive(S.ViewportESP) end
        end
    elseif S.WallWalkKey and S.WallWalkKey ~= Enum.KeyCode.Unknown and k == S.WallWalkKey then
        handledByKey = true
        if not isModDisabled("Wall Walk") then
            local mod = moduleButtons["Wall Walk"]
            if mod and mod.SetActive then
                mod.SetActive(not S.WallWalk)
            else
                S.WallWalk = not S.WallWalk
            end
            notify("Wall Walk " .. (S.WallWalk and "ON" or "OFF"), Color3.fromRGB(218, 170, 42))
        end
    elseif S.FreecamKey and S.FreecamKey ~= Enum.KeyCode.Unknown and k == S.FreecamKey then
        handledByKey = true
        if State.isFreecam then
            if Utils.disableFreecam then Utils.disableFreecam() end
        elseif Utils.enableFreecam then
            Utils.enableFreecam()
        end
        notify("Freecam " .. (State.isFreecam and "ON" or "OFF"), Color3.fromRGB(218, 170, 42))
    elseif S.FlyBypassKey and S.FlyBypassKey ~= Enum.KeyCode.Unknown and k == S.FlyBypassKey then
        handledByKey = true
        if not isModDisabled("Fly Bypass") then
            local mod = moduleButtons["Fly Bypass"]
            if mod and mod.SetActive then
                mod.SetActive(not S.FlyBypass)
            else
                S.FlyBypass = not S.FlyBypass
                if S.FlyBypass then
                    if S.FlyBypassVersion ~= "V1" and VH.startFlyBypass then
                        pcall(VH.startFlyBypass)
                    end
                else
                    if VH.FlyBypassCleanup then
                        pcall(VH.FlyBypassCleanup)
                    end
                end
            end
            notify("Fly Bypass " .. (S.FlyBypass and "ON" or "OFF"), Color3.fromRGB(218, 170, 42))
        end
    elseif S.KillAuraKey and S.KillAuraKey ~= Enum.KeyCode.Unknown and k == S.KillAuraKey then
        handledByKey = true
        if not isModDisabled("Tool Kill Aura", "Kill Aura") then
            local mod = moduleButtons["Tool Kill Aura"]
            if mod and mod.SetActive then
                mod.SetActive(not S.KillAura)
            else
                S.KillAura = not S.KillAura
            end
            notify("Tool Kill Aura " .. (S.KillAura and "ON" or "OFF"), Color3.fromRGB(218, 170, 42))
        end
    end

    if not handledByKey and S.ModuleBinds and type(S.ModuleBinds) == "table" then
        for modName, bindKeyName in pairs(S.ModuleBinds) do
            if bindKeyName and k.Name == bindKeyName then
                local btn = UI.moduleButtons and UI.moduleButtons[modName]
                if btn and btn.TriggerBind and not UI.isModuleDisabled(modName) then
                    btn.TriggerBind()
                elseif btn and btn.SetActive and btn.IsActive then
                    local newState = not btn.IsActive()
                    btn.SetActive(newState)
                    notify(modName .. " " .. (newState and "ON" or "OFF"), Color3.fromRGB(218, 170, 42))
                end
            end
        end
    end
end))

table.insert(S.Connections, UserInputService.InputEnded:Connect(function(inp)
    if inp.KeyCode == State.sprintHeldKey then Utils.endSprintHold() end
end))

table.insert(S.Connections, UserInputService.WindowFocusReleased:Connect(function()
    State.mobileSprintHold = false
    Utils.endSprintHold()
end))

table.insert(S.Connections, UserInputService.JumpRequest:Connect(function()
    if not State.uiRunning or State.isBindingKey or UserInputService:GetFocusedTextBox() then return end
    if S.InfJump and not isModDisabled("Infinite Jump") then local hum = getHum(); if hum then hum:ChangeState(Enum.HumanoidStateType.Jumping) end end
    if S.AirWalk and S.AirWalkPlat then S.AirWalkPlat:Destroy(); S.AirWalkPlat = nil end
end))

local function disconnectJump()
    if bhopJumpConn then bhopJumpConn:Disconnect(); bhopJumpConn = nil end
end
Utils.registerCleanup("LocalJumpListener", disconnectJump)
table.insert(S.Connections, LP.CharacterRemoving:Connect(function()
    disconnectJump()
    if State.cancelAutoWalk then State.cancelAutoWalk() end
    Utils.releaseWalkSpeed()
    Utils.releaseJumpPower()
    resetBHopSurface()
    State.mobileSprintHold = false
    if Utils.endSprintHold then Utils.endSprintHold() end
    if Utils.cancelSpectateTeleport then Utils.cancelSpectateTeleport() end
    if State.isFreecam then Utils.disableFreecam() end
    if S.AirWalkPlat then S.AirWalkPlat:Destroy(); S.AirWalkPlat = nil end
    if S.FloatBody then S.FloatBody:Destroy(); S.FloatBody = nil end
    if S.WaterPlat then S.WaterPlat:Destroy(); S.WaterPlat = nil end
    S.LastSafePosition, S.LastAntiVoidTime = nil, nil
    Utils.stopCustomIdle()
end))

function State.syncJumpListener(char, hum)
    disconnectJump()
    if not S.BHop or not State.uiRunning then return end
    char = char or LP.Character
    hum = hum or (char and char:FindFirstChildOfClass("Humanoid"))
    if not hum or char ~= LP.Character then return end
    local connection
    connection = hum.Jumping:Connect(function(active)
        if not active or connection ~= bhopJumpConn or not S.BHop or not State.uiRunning or char ~= LP.Character then return end
        local curHrp = getHRP()
        if not curHrp or hum ~= getHum() then return end
        bindBHopRoot(curHrp, hum)
        local chosenBoost = bhopWeightedJumpBoosts[math.random(1, #bhopWeightedJumpBoosts)]
        bhopCurrSpeed = math.min(bhopCurrSpeed + chosenBoost, bhopSpeedCap)
        applyBHopSpeed(bhopCurrSpeed)
        if bhopSliding then curHrp.CustomPhysicalProperties = bhopOrigProps end
        bhopSliding = false
        if S.BHopAutoStrafe then
            local airAccel = 25
            local horizVel = curHrp.Velocity * Vector3.new(1, 0, 1)
            if hum.MoveDirection.Magnitude > 0 then
                local wishDir = hum.MoveDirection.Unit
                local projSpeed = horizVel:Dot(wishDir)
                local addSpeed = airAccel - projSpeed
                if addSpeed > 0 then
                    local accelSpeed = math.min(addSpeed, airAccel)
                    horizVel = horizVel + wishDir * accelSpeed
                end
                curHrp.Velocity = Vector3.new(horizVel.X, curHrp.Velocity.Y, horizVel.Z)
            end
        end
    end)
    bhopJumpConn = connection
end

local function onCharSpawn(char)
    local function current()
        return State.uiRunning and char.Parent and LP.Character == char
    end
    task.wait(0.5)
    if not current() then return end
    local hum = char:WaitForChild("Humanoid", 5)
    local hrp = char:WaitForChild("HumanoidRootPart", 5)
    if not current() then return end
    if hum then
        if not S.ForceWalkSpeed and not S.TallAnim and not State.sprintApplied and not S.BHop and not S.WalkFling and not S.DriftActive then
            State.gameDefaultSpeed = hum.WalkSpeed
        end
        if not S.ForceJumpPower and not S.TallAnim then
            State.gameDefaultJumpPower = hum.JumpPower
            State.gameDefaultUseJumpPower = hum.UseJumpPower
        end
        local gDefSpeed = State.gameDefaultSpeed or hum.WalkSpeed or 16
        local gDefJumpPower = State.gameDefaultJumpPower or hum.JumpPower or 50
        local gDefUseJumpPower = State.gameDefaultUseJumpPower
        if gDefUseJumpPower == nil then gDefUseJumpPower = hum.UseJumpPower end
        if S.ForceJumpPower then Utils.applyJumpPower(hum) end
        if S.ForceWalkSpeed then Utils.applyWalkSpeed(hum) end

        State.syncJumpListener(char, hum)
    end
    if S.Fly then
        task.wait(0.1)
        if not current() then return end
        if S.Fly then flyOn() end
    end
    if S.Float then
        task.wait(0.1)
        if not current() then return end
        if S.Float then toggleFloat(true) end
    end
    if S.TallAnim then applyTallAnimations(char) end
    if S.CustomIdleAnim then applyCustomIdle(char) end
    if S.GodMode then applyGodMode(char) end
    if S.ForceShiftLock then pcall(function() LP.DevEnableMouseLock = true end) end
    updateLocalNametag()
end

if LP.Character then task.spawn(onCharSpawn, LP.Character) end
table.insert(S.Connections, LP.CharacterAdded:Connect(onCharSpawn))

local playerHooks = {}
local function unhookPlayer(p)
    friendStates[p.UserId] = nil
    local hooks = playerHooks[p]
    if not hooks then return end
    playerHooks[p] = nil
    for _, connection in pairs(hooks) do connection:Disconnect() end
end
Utils.registerCleanup("PlayerCharacterEvents", function()
    for p in pairs(playerHooks) do unhookPlayer(p) end
    table.clear(friendStates)
end)

local function hookPlayerCharacter(p)
    if p == LP or playerHooks[p] then return end
    local hooks = {}
    playerHooks[p] = hooks
    local function clearDeath()
        if hooks.died then hooks.died:Disconnect(); hooks.died = nil end
    end
    local function setupChar(char)
        clearDeath()
        task.spawn(function()
            local hum = char:FindFirstChildOfClass("Humanoid") or char:WaitForChild("Humanoid", 3)
            if not hum or not State.uiRunning or playerHooks[p] ~= hooks or p.Character ~= char or not char.Parent then return end
            if State.currentSpectateTarget == p and not State.isFreecam then
                Utils.spectatePlayer(p)
            end
            hooks.died = hum.Died:Connect(function()
                hideESP(p)
                destroyESP(p)
            end)
        end)
    end
    hooks.removing = p.CharacterRemoving:Connect(function()
        local tag=networkTagsPool[p.Name]
        if tag then tag:Destroy(); networkTagsPool[p.Name]=nil end
        clearDeath()
        hideESP(p)
        destroyESP(p)
        if Utils.removeOverhead then pcall(Utils.removeOverhead, p) end
    end)
    hooks.added = p.CharacterAdded:Connect(function(char)
        if S.NetworkTags and VH.runNetworkTagsSync then task.defer(VH.runNetworkTagsSync) end
        hideESP(p)
        destroyESP(p)
        setupChar(char)
    end)
    if p.Character then setupChar(p.Character) end
end

for _, p in ipairs(Players:GetPlayers()) do
    hookPlayerCharacter(p)
end

table.insert(S.Connections, Players.PlayerAdded:Connect(function(p)
    hookPlayerCharacter(p)
    if S.NetworkTags and VH.runNetworkTagsSync then task.defer(VH.runNetworkTagsSync) end
    if S.JoinLeaveToasts then notify(p.DisplayName .. " joined the server.", Color3.fromRGB(50, 195, 75), p.UserId) end
end))

table.insert(S.Connections, Players.PlayerRemoving:Connect(function(p)
    if p == LP then
        pcall(function()
            if VH.Config and VH.Config.saveTeleportSession and State.uiRunning then
                VH.Config.saveTeleportSession("player_leaving", State.isTeleporting == true)
            end
        end)
        return
    end
    unhookPlayer(p)
    if S.JoinLeaveToasts then notify(p.DisplayName .. " left the server.", Color3.fromRGB(218, 38, 38), p.UserId) end
    pcall(function()
        hideESP(p)
        destroyESP(p)
        if VH.Utils and VH.Utils.removeOverhead then
            pcall(VH.Utils.removeOverhead, p)
        end
        if State.playerCards and State.playerCards[p] then
            if State.playerCards[p].HPConn then State.playerCards[p].HPConn:Disconnect() end
            if State.playerCards[p].CharConn then State.playerCards[p].CharConn:Disconnect() end
            State.playerCards[p] = nil
        end
        if State.currentSpectateTarget == p then spectatePlayer(nil) end
    end)
end))

do
    local idle
    local function stop()
        if idle then idle:Disconnect(); idle = nil end
    end
    function State.syncIdleListener()
        if not State.uiRunning or not S.AntiAFK then stop(); return end
        if idle then return end
        idle = LP.Idled:Connect(function()
            if State.uiRunning and S.AntiAFK then pcall(function() VirtualUser:CaptureController(); VirtualUser:ClickButton2(Vector2.new()) end) end
        end)
    end
    Utils.registerCleanup("IdleListener", stop)
    State.syncIdleListener()
end

pcall(function() applyThemeColor(S.ThemeColor or "Purple"); updateHUDArrayList() end)

local toggleKeyName = S.UIToggleKey and S.UIToggleKey.Name or "RCtrl"
notify("WASOR v5.6 loaded! [" .. toggleKeyName .. "] to toggle UI", Color3.fromRGB(50, 195, 75))
print("자유롭게 스스로 선택을 내리십시오(현명한 판단을 내리는 것 또한 그중 하나입니다). 그리고 인내심이야말로 우리 삶의 핵심이라는 사실을 기억하십시오.")

    local request = (http and http.request) or http_request or (syn and syn.request)

    VH.clearNetworkTags = function()
        for p, bill in pairs(networkTagsPool) do
            pcall(function() bill:Destroy() end)
        end
        table.clear(networkTagsPool)
        State.activeNetworkUsersInServer = {}
        pcall(function() UI.updateNetworkUsersHUD({}) end)
        pcall(function() if UI.refreshChatPanelUsers then UI.refreshChatPanelUsers() end end)
    end

    State.clearNetworkTags = VH.clearNetworkTags

    local function updateNetworkTags(activeUsers)
        local activeInServer = {}
        for _, u in ipairs(activeUsers) do
            local sessionId = tonumber(u.user_id)
            local id = tonumber(u.profile_id) or sessionId
            local name = u.username
            if id and type(name)=="string" and name~="" then
                local player
                if id>0 then
                    player=Players:GetPlayerByUserId(id)
                elseif sessionId and sessionId<0 and not name:match("^Guest%d+$") then
                    -- A pending public lookup may only supply the exact Roblox username.
                    local candidate=Players:FindFirstChild(name)
                    if candidate and candidate:IsA("Player") then player=candidate end
                end
                if player and player~=LP and player.Name==name then
                    if id>0 then
                        activeInServer[name]=u
                    elseif not activeInServer[name] then
                        activeInServer[name]={username=name,user_id=sessionId}
                    end
                end
            end
        end

        State.activeNetworkUsersInServer = activeInServer
        pcall(function() UI.updateNetworkUsersHUD(activeInServer) end)
        for username, bill in pairs(networkTagsPool) do
            if not activeInServer[username] or not S.NetworkTags or not S.ShowNetworkHeadTags then
                pcall(function() bill:Destroy() end)
                networkTagsPool[username] = nil
            end
        end

        if UI.refreshChatPanelUsers then pcall(UI.refreshChatPanelUsers) end
        if not S.NetworkTags or not S.ShowNetworkHeadTags then return end

        for username, userData in pairs(activeInServer) do
            local p = Players:FindFirstChild(username)
            if not (p and p.Character and p.Character:FindFirstChild("Head")) then
                if networkTagsPool[username] then
                    networkTagsPool[username]:Destroy()
                    networkTagsPool[username] = nil
                end
            else
                local head = p.Character.Head
                local bill = networkTagsPool[username]
                if not bill or bill.Parent ~= head then
                    if bill then pcall(function() bill:Destroy() end) end

                    bill = Instance.new("BillboardGui")
                    bill.Name = "NetworkUserTag"
                    bill.Size = UDim2.new(0, 150, 0, 30)
                    bill.Adornee = head
                    bill.AlwaysOnTop = true
                    bill.StudsOffset = Vector3.new(0, 2.5, 0)

                    local frame = Instance.new("Frame")
                    frame.Size = UDim2.new(1, 0, 1, 0)
                    frame.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
                    frame.BackgroundTransparency = 0.3
                    frame.BorderSizePixel = 0
                    frame.Parent = bill

                    local corner = Instance.new("UICorner")
                    corner.CornerRadius = UDim.new(0, 4)
                    corner.Parent = frame

                    local stroke = Instance.new("UIStroke")
                    stroke.Color = userData.is_admin and Color3.fromRGB(255, 235, 59) or State.currentThemeColor
                    stroke.Thickness = 1
                    stroke.Parent = frame

                    local label = Instance.new("TextLabel")
                    label.Size = UDim2.new(1, 0, 1, 0)
                    label.BackgroundTransparency = 1
                    label.Name = "Identity"
                    label.TextColor3 = Color3.fromRGB(255, 255, 255)
                    label.Font = Enum.Font.GothamBold
                    label.TextSize = 10
                    label.RichText = true
                    label.Parent = frame

                    bill.Parent = head
                    networkTagsPool[username] = bill
                end
                local label = bill:FindFirstChild("Identity", true)
                if label then
                    local role = userData.is_admin and "Admin" or (userData.is_sub_admin and "Moderator" or "WASOR")
                    local function escape(value)
                        return (value:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
                    end
                    label.Text = string.format("%s\n<font color='#9ba3af'>[%s]</font>", escape(p.DisplayName), escape(role:sub(1, 40)))
                end
            end
        end
    end

    -- ChatHub owns the network snapshot. Tags only consume the local cache.
    runNetworkTagsSync = function()
        if State.networkPaused or not State.uiRunning or not S.NetworkTags or not S.EulaAccepted then
            VH.clearNetworkTags()
            return
        end
        local reader = VH.getCachedNetworkUsers or _G.ChatHub_GetOnlineUsers
        updateNetworkTags(reader and reader() or {})
    end
    VH.forceRefreshNetworkUsers = runNetworkTagsSync
    VH.runNetworkTagsSync = runNetworkTagsSync

    table.insert(S.Connections, Players.PlayerRemoving:Connect(function(player)
        local bill = networkTagsPool[player.Name]
        if bill then bill:Destroy(); networkTagsPool[player.Name] = nil end
        if State.activeNetworkUsersInServer[player.Name] then
            State.activeNetworkUsersInServer[player.Name] = nil
            pcall(UI.updateNetworkUsersHUD,State.activeNetworkUsersInServer)
            if UI.refreshChatPanelUsers then pcall(UI.refreshChatPanelUsers) end
        end
    end))
    if S.EulaAccepted and (S.NetworkChat or S.NetworkTags) and VH.syncChatSession then
        task.defer(VH.syncChatSession)
    end
    State.networkTagsRunning = not State.networkPaused
    if S.EulaAccepted then
        runNetworkTagsSync()
    end

    pcall(setupAutoReinject)
    pcall(function() Utils.setupAutoRejoin() end)

    if UI and UI.updateAllModuleVisuals then
        pcall(UI.updateAllModuleVisuals)
    end
