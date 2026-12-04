local VH = _G.VoidHub
local Services = VH.Services
local State = VH.State
local S = State.S
local Utils = VH.Utils
local UI = VH.UI

local RunService = Services.RunService
local UserInputService = Services.UserInputService
local LP = Services.LP
local getHRP = Utils.getHRP
local getHum = Utils.getHum
local notify = Utils.notify
local registerModule = UI.registerModule
local addSliderOption = UI.addSliderOption
local saveConfig = VH.Config.saveConfig

local driftState = {
    on = false,
    hb = nil,
    died = nil,
    charAdded = nil,
    walkSpeed = nil,
    max = 78,
    accel = 52
}

local function stopDrift(silent)
    driftState.on = false
    S.DriftActive = false
    if driftState.hb then pcall(function() driftState.hb:Disconnect() end); driftState.hb = nil end
    if driftState.died then pcall(function() driftState.died:Disconnect() end); driftState.died = nil end
    if driftState.charAdded then pcall(function() driftState.charAdded:Disconnect() end); driftState.charAdded = nil end

    local root = getHRP()
    if root then
        local g = root:FindFirstChild("_wasorDriftGyro")
        local v = root:FindFirstChild("_wasorDriftVel")
        if g then pcall(function() g:Destroy() end) end
        if v then pcall(function() v:Destroy() end) end
    end

    local hum = getHum()
    if hum then
        pcall(function()
            hum.Sit = false
            hum.AutoRotate = true
            if driftState.walkSpeed then hum.WalkSpeed = driftState.walkSpeed end
        end)
    end
    driftState.walkSpeed = nil

    if not silent then
        notify("Drift disabled.", Color3.fromRGB(241, 196, 15))
    end
end

local function startDrift()
    stopDrift(true)

    local hum = getHum()
    local root = getHRP()
    if not hum or not root or hum.Health <= 0 then
        S.DriftActive = false
        local mod = UI.moduleButtons and UI.moduleButtons["Drift"]
        if mod then mod.SetActive(false) end
        return
    end

    if S.Fly then
        S.Fly = false
        if Utils.flyOff then pcall(Utils.flyOff) end
        local flyMod = UI.moduleButtons and UI.moduleButtons["Fly Mode"]
        if flyMod then flyMod.SetActive(false) end
    end

    if S.NoClip then
        S.NoClip = false
        local ncMod = UI.moduleButtons and UI.moduleButtons["Noclip"]
        if ncMod and ncMod.IsActive and ncMod.IsActive() then
            ncMod.SetActive(false)
        end
        saveConfig()
    end

    local spdMul = math.clamp(S.DriftSpeed or 1.0, 0.2, 8.0)
    driftState.walkSpeed = hum.WalkSpeed
    driftState.on = true
    S.DriftActive = true
    driftState.max = 78 * spdMul
    driftState.accel = 52 * spdMul

    hum.Sit = true
    hum.AutoRotate = false
    hum.WalkSpeed = 0

    local _, yaw, _ = root.CFrame:ToOrientation()
    local bg = Instance.new("BodyGyro")
    bg.Name = "_wasorDriftGyro"
    bg.MaxTorque = Vector3.new(8e5, 8e5, 8e5)
    bg.P = 2e4
    bg.D = 800
    bg.CFrame = CFrame.Angles(0, yaw, 0)
    bg.Parent = root

    local initV = root.AssemblyLinearVelocity
    local vel = Vector3.new(initV.X, 0, initV.Z)
    local bv = Instance.new("BodyVelocity")
    bv.Name = "_wasorDriftVel"
    bv.MaxForce = Vector3.new(6e4, 0, 6e4)
    bv.Velocity = vel
    bv.Parent = root

    driftState.died = hum.Died:Connect(function()
        stopDrift(true)
        local mod = UI.moduleButtons and UI.moduleButtons["Drift"]
        if mod and mod.IsActive() then mod.SetActive(false) end
    end)

    if LP then
        driftState.charAdded = LP.CharacterAdded:Connect(function()
            stopDrift(true)
            local mod = UI.moduleButtons and UI.moduleButtons["Drift"]
            if mod and mod.IsActive() then mod.SetActive(false) end
        end)
    end

    driftState.hb = RunService.Heartbeat:Connect(function(dt)
        if not driftState.on or not S.DriftActive or not State.uiRunning then
            stopDrift(true)
            return
        end
        if S.NoClip then
            S.NoClip = false
            local ncMod = UI.moduleButtons and UI.moduleButtons["Noclip"]
            if ncMod and ncMod.IsActive and ncMod.IsActive() then
                ncMod.SetActive(false)
            end
        end
        local curHum = getHum()
        local curRoot = getHRP()
        if not curHum or not curRoot or not bg.Parent or not bv.Parent then
            stopDrift(true)
            return
        end

        local curMul = math.clamp(S.DriftSpeed or 1.0, 0.2, 8.0)
        driftState.max = 78 * curMul
        driftState.accel = 52 * curMul

        curHum.Sit = true
        curHum.AutoRotate = false
        dt = math.clamp(dt, 0.001, 0.05)

        local throttle, steer = 0, 0
        if not UserInputService:GetFocusedTextBox() then
            if UserInputService:IsKeyDown(Enum.KeyCode.W) then throttle = throttle + 1 end
            if UserInputService:IsKeyDown(Enum.KeyCode.S) then throttle = throttle - 1 end
            if UserInputService:IsKeyDown(Enum.KeyCode.A) then steer = steer + 1 end
            if UserInputService:IsKeyDown(Enum.KeyCode.D) then steer = steer - 1 end

            if throttle == 0 and steer == 0 and curHum.MoveDirection.Magnitude > 0.1 then
                local fwdTmp = Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
                local rightTmp = Vector3.new(math.cos(yaw), 0, -math.sin(yaw))
                local md = Vector3.new(curHum.MoveDirection.X, 0, curHum.MoveDirection.Z).Unit
                throttle = md:Dot(fwdTmp)
                steer = -md:Dot(rightTmp)
            end
        end

        local speed = vel.Magnitude
        local turn = 2.35 * (0.32 + 0.68 * (1 - math.clamp(speed / math.max(driftState.max, 1), 0, 1)))
        yaw = yaw + steer * turn * dt

        local fwd = Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
        if throttle > 0.05 then
            vel = vel + fwd * (driftState.accel * throttle * dt)
        elseif throttle < -0.05 then
            vel = vel + fwd * (driftState.accel * 0.55 * throttle * dt)
        end

        local along = fwd * vel:Dot(fwd)
        local side = (vel - along) * math.exp(-1.05 * dt)
        vel = (along + side) * math.exp(-0.16 * dt)
        if vel.Magnitude > driftState.max then
            vel = vel.Unit * driftState.max
        end

        bv.Velocity = Vector3.new(vel.X, 0, vel.Z)
        bg.CFrame = CFrame.Angles(0, yaw, 0)
    end)

    notify("Drift enabled! WASD / Stick to ice-slide.", Color3.fromRGB(50, 195, 75))
end

Utils.registerCleanup("Drift", function() stopDrift(true) end)

registerModule("Movement", "Drift", 300, 50, true, S.DriftActive, function(v)
    S.DriftActive = v
    if v then
        startDrift()
    else
        stopDrift(false)
    end
    saveConfig()
end, function(drawer)
    addSliderOption(drawer, "Drift Speed (x10)", 2, 80, math.round((S.DriftSpeed or 1.0) * 10), function(v)
        S.DriftSpeed = v / 10
        saveConfig()
    end)
end, false)
