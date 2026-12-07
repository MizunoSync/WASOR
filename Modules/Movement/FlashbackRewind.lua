local VH = _G.VoidHub
local Services = VH.Services
local State = VH.State
local S = State.S
local Utils = VH.Utils
local UI = VH.UI

local Players = Services.Players
local RunService = Services.RunService
local UserInputService = Services.UserInputService
local LP = Services.LP

local notify = Utils.notify
local registerModule = UI.registerModule
local addToggleOption = UI.addToggleOption
local addSliderOption = UI.addSliderOption
local addKeybindOption = UI.addKeybindOption
local addButtonOption = UI.addButtonOption
local addInfoRowOption = UI.addInfoRowOption
local saveConfig = VH.Config.saveConfig

local BIND_NAME = "WASOR_FlashbackStep"
local GUI_NAME = "WASOR_RewindGui"

local frames = {}
local maxFrames = math.max(1, math.floor((S.RewindLength or 60) * 60))
local flashback = {
    rewinding = false,
    lastInput = false,
    canRevert = true
}

local keyConn = nil
local rewindGui = nil
local rewindBtnRef = nil
local statusRowRef = nil
local rewindStateToggle = nil

local function getHrp(char)
    if not char then return nil end
    return char:FindFirstChild("HumanoidRootPart")
        or char:FindFirstChild("RootPart")
        or char.PrimaryPart
        or char:FindFirstChild("Torso")
        or char:FindFirstChild("UpperTorso")
        or char:FindFirstChildWhichIsA("BasePart")
end

local function getVelocity(part)
    local ok, vel = pcall(function() return part.AssemblyLinearVelocity end)
    if ok and typeof(vel) == "Vector3" then return vel end
    return part.Velocity
end

local function setVelocity(part, vel)
    local ok = pcall(function() part.AssemblyLinearVelocity = vel end)
    if not ok then part.Velocity = vel end
end

local function isToolAvailable(tool, char)
    if not tool or not tool:IsA("Tool") or not tool.Parent then return false end
    local bp = LP and LP:FindFirstChild("Backpack")
    return tool.Parent == char or (bp ~= nil and tool.Parent == bp)
end

local function advanceFrame(char, hrp, hum, allowInput)
    if allowInput and not flashback.canRevert then
        flashback.canRevert = true
    end
    if flashback.lastInput then
        hum.PlatformStand = false
        flashback.lastInput = false
    end

    local tool = char:FindFirstChildOfClass("Tool")
    frames[#frames + 1] = {
        hrp.CFrame,
        getVelocity(hrp),
        hum:GetState(),
        hum.PlatformStand,
        tool
    }

    local overflow = #frames - maxFrames
    if overflow > 0 then
        if overflow == 1 then
            table.remove(frames, 1)
        else
            local trimmed = table.create(maxFrames)
            for i = overflow + 1, #frames do
                trimmed[#trimmed + 1] = frames[i]
            end
            frames = trimmed
        end
    end
end

local function revertFrame(char, hrp, hum)
    local num = #frames
    if num == 0 or not flashback.canRevert then
        flashback.canRevert = false
        flashback.rewinding = false
        if rewindBtnRef then rewindBtnRef.Text = "Rewind" end
        if rewindStateToggle then rewindStateToggle.Set(false) end
        advanceFrame(char, hrp, hum, false)
        return
    end

    local skips = math.max(0, math.floor(S.RewindSpeed or 1))
    for _ = 1, skips do
        if num <= 1 then break end
        table.remove(frames, num)
        num = num - 1
    end

    local lastFrame = frames[num]
    if not lastFrame then
        flashback.rewinding = false
        if rewindBtnRef then rewindBtnRef.Text = "Rewind" end
        if rewindStateToggle then rewindStateToggle.Set(false) end
        return
    end

    table.remove(frames, num)
    flashback.lastInput = true

    hrp.CFrame = lastFrame[1]
    setVelocity(hrp, -lastFrame[2])
    pcall(function() hum:ChangeState(lastFrame[3]) end)
    hum.PlatformStand = lastFrame[4]

    local targetTool = lastFrame[5]
    local currentTool = char:FindFirstChildOfClass("Tool")
    if isToolAvailable(targetTool, char) then
        if currentTool ~= targetTool then
            pcall(function() hum:EquipTool(targetTool) end)
        end
    elseif currentTool then
        pcall(function() hum:UnequipTools() end)
    end
end

local function updateButtonVisual()
    if rewindBtnRef then
        rewindBtnRef.Text = flashback.rewinding and "Stop Rewind" or "Rewind"
        rewindBtnRef.BackgroundColor3 = flashback.rewinding and (State.currentThemeColor or Color3.fromRGB(130, 80, 255)) or Color3.fromRGB(28, 28, 36)
    end
    if statusRowRef then
        statusRowRef:SetValue(string.format("%d frames", #frames))
    end
end

local function setRewinding(on)
    flashback.rewinding = (on == true)
    if rewindStateToggle then rewindStateToggle.Set(flashback.rewinding) end
    updateButtonVisual()
end

State.triggerRewindHold = function(on)
    if not S.RewindActive and on then
        local mod = UI.moduleButtons and UI.moduleButtons["Rewind (Flashback)"]
        if mod and mod.SetActive then mod.SetActive(true) end
    end
    if S.RewindActive then setRewinding(on == true) end
end

State.triggerRewindReset = function()
    table.clear(frames)
    flashback.rewinding = false
    flashback.lastInput = false
    flashback.canRevert = true
    if rewindStateToggle then rewindStateToggle.Set(false) end
    updateButtonVisual()
end

local function destroyFloatingGui()
    if rewindGui and rewindGui.Parent then
        pcall(function() rewindGui:Destroy() end)
    end
    rewindGui = nil
    rewindBtnRef = nil
end

local function ensureFloatingGui()
    destroyFloatingGui()
    if not S.RewindActive or S.RewindShowButtons == false then return end

    local parentGui = nil
    pcall(function()
        parentGui = (gethui and gethui()) or (get_hidden_gui and get_hidden_gui()) or Services.CoreGui
    end)
    if not parentGui and LP then
        parentGui = LP:FindFirstChild("PlayerGui")
    end
    if not parentGui then return end

    local old = parentGui:FindFirstChild(GUI_NAME)
    if old then pcall(function() old:Destroy() end) end

    local gui = Instance.new("ScreenGui")
    gui.Name = GUI_NAME
    gui.ResetOnSpawn = false
    gui.DisplayOrder = 500
    gui.Parent = parentGui

    local isGlass = (S.UITransparencyMode == "See-Through")
    local bar = Instance.new("Frame")
    bar.Size = UDim2.new(0, 214, 0, 38)
    bar.Position = UDim2.new(0.5, -107, 0.88, -19)
    bar.BackgroundColor3 = Color3.fromRGB(11, 12, 18)
    bar.BackgroundTransparency = isGlass and 0.28 or 0.04
    bar.BorderSizePixel = 0
    bar.ClipsDescendants = true
    bar.ZIndex = 2
    bar.Parent = gui

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 8)
    corner.Parent = bar

    if UI._attachCarbonBg then
        UI._attachCarbonBg(bar, 2, 0.14, 0.34, 0)
    end

    local stroke = Instance.new("UIStroke")
    stroke.Color = State.currentThemeColor or Color3.fromRGB(130, 80, 255)
    stroke.Thickness = 1.4
    stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    stroke.Parent = bar

    local rewindBtn = Instance.new("TextButton")
    rewindBtn.Size = UDim2.new(0, 118, 0, 26)
    rewindBtn.Position = UDim2.new(0, 6, 0.5, -13)
    rewindBtn.BackgroundColor3 = Color3.fromRGB(28, 28, 36)
    rewindBtn.BorderSizePixel = 0
    rewindBtn.Font = Enum.Font.GothamBold
    rewindBtn.TextSize = 11
    rewindBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    rewindBtn.Text = flashback.rewinding and "Stop Rewind" or "Rewind"
    rewindBtn.ZIndex = 4
    rewindBtn.Parent = bar

    local rc = Instance.new("UICorner")
    rc.CornerRadius = UDim.new(0, 6)
    rc.Parent = rewindBtn

    local resetBtn = Instance.new("TextButton")
    resetBtn.Size = UDim2.new(0, 78, 0, 26)
    resetBtn.Position = UDim2.new(1, -84, 0.5, -13)
    resetBtn.BackgroundColor3 = Color3.fromRGB(36, 36, 44)
    resetBtn.BorderSizePixel = 0
    resetBtn.Font = Enum.Font.GothamBold
    resetBtn.TextSize = 11
    resetBtn.TextColor3 = Color3.fromRGB(235, 235, 240)
    resetBtn.Text = "Reset"
    resetBtn.ZIndex = 4
    resetBtn.Parent = bar

    local function syncRewindTheme()
        if not gui or not gui.Parent then return end
        local col = (State and State.currentThemeColor) or Color3.fromRGB(130, 80, 255)
        stroke.Color = col
        bar.BackgroundTransparency = (S.UITransparencyMode == "See-Through") and 0.28 or 0.04
        if flashback.rewinding then
            rewindBtn.BackgroundColor3 = col
        end
    end
    if type(UI.themeToggles) == "table" then
        table.insert(UI.themeToggles, syncRewindTheme)
    end
    syncRewindTheme()

    local rsc = Instance.new("UICorner")
    rsc.CornerRadius = UDim.new(0, 6)
    rsc.Parent = resetBtn

    rewindBtn.MouseButton1Click:Connect(function()
        if UI.playSound then UI.playSound("click") end
        setRewinding(not flashback.rewinding)
    end)

    resetBtn.MouseButton1Click:Connect(function()
        if UI.playSound then UI.playSound("click") end
        table.clear(frames)
        flashback.rewinding = false
        flashback.lastInput = false
        flashback.canRevert = true
        if rewindStateToggle then rewindStateToggle.Set(false) end
        updateButtonVisual()
    end)

    rewindGui = gui
    rewindBtnRef = rewindBtn
end

local lastStatusUpdate = 0
local function stepRewind(dt)
    if not S.RewindActive or not State.uiRunning then return end
    local lenSec = S.RewindLength or 60
    if dt > 0 then
        local estFps = math.clamp(1 / dt, 15, 240)
        maxFrames = math.max(1, math.floor(lenSec * estFps))
    end

    local char = LP and LP.Character
    if not char or not char.Parent then return end
    local hrp = getHrp(char)
    local hum = char:FindFirstChildWhichIsA("Humanoid")
    if not hrp or not hum or hum.Health <= 0 then return end

    if flashback.rewinding then
        revertFrame(char, hrp, hum)
    else
        advanceFrame(char, hrp, hum, true)
    end

    local now = tick()
    if now - lastStatusUpdate >= 0.25 then
        lastStatusUpdate = now
        if statusRowRef then
            statusRowRef:SetValue(string.format("%d frames", #frames))
        end
    end
end

local function stopRewind()
    pcall(function() RunService:UnbindFromRenderStep(BIND_NAME) end)
    if keyConn then
        pcall(function() keyConn:Disconnect() end)
        keyConn = nil
    end
    flashback.rewinding = false
    if flashback.lastInput then
        local hum = Utils.getHum()
        if hum then pcall(function() hum.PlatformStand = false end) end
        flashback.lastInput = false
    end
    destroyFloatingGui()
    if rewindStateToggle then rewindStateToggle.Set(false) end
end

local function startRewind()
    stopRewind()
    table.clear(frames)
    flashback.canRevert = true
    RunService:BindToRenderStep(BIND_NAME, Enum.RenderPriority.Character.Value + 1, stepRewind)
    ensureFloatingGui()
    keyConn = UserInputService.InputBegan:Connect(function(inp, gpe)
        if gpe or not S.RewindActive or not State.uiRunning then return end
        if UserInputService:GetFocusedTextBox() then return end
        if S.RewindKey and S.RewindKey ~= Enum.KeyCode.Unknown and inp.KeyCode == S.RewindKey then
            setRewinding(not flashback.rewinding)
        end
    end)
end

Utils.registerCleanup("FlashbackRewind", stopRewind)

registerModule("Movement", "Rewind (Flashback)", 300, 50, true, S.RewindActive, function(v)
    S.RewindActive = v
    if v then
        startRewind()
        notify("Rewind (Flashback) recording started!", Color3.fromRGB(50, 195, 75))
    else
        stopRewind()
    end
    saveConfig()
end, function(drawer)
    statusRowRef = UI.addInfoRowOption(drawer, "Buffered History", string.format("%d frames", #frames))
    rewindStateToggle = addToggleOption(drawer, "Rewind Time Active", flashback.rewinding, function(v)
        if not S.RewindActive and v then
            local mod = UI.moduleButtons["Rewind (Flashback)"]
            if mod then mod.SetActive(true) end
        end
        setRewinding(v)
    end)
    addKeybindOption(drawer, "Rewind Toggle Key", S.RewindKey or Enum.KeyCode.Unknown, function(k)
        S.RewindKey = k
        saveConfig()
    end)
    addSliderOption(drawer, "Rewind Speed (Skip)", 0, 6, S.RewindSpeed or 1, function(v)
        S.RewindSpeed = v
        saveConfig()
    end)
    addSliderOption(drawer, "Buffer Length (sec)", 10, 120, S.RewindLength or 60, function(v)
        S.RewindLength = v
        saveConfig()
    end)
    addToggleOption(drawer, "Show Floating Controls", S.RewindShowButtons ~= false, function(v)
        S.RewindShowButtons = v
        if S.RewindActive then ensureFloatingGui() end
        saveConfig()
    end)
    addButtonOption(drawer, "Clear History Buffer", function()
        table.clear(frames)
        flashback.rewinding = false
        flashback.lastInput = false
        flashback.canRevert = true
        updateButtonVisual()
        notify("Flashback buffer cleared!", Color3.fromRGB(241, 196, 15))
    end)
end, false)
