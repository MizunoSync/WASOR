local VH = _G.VoidHub
local State = VH.State
local S = State.S
local Utils = VH.Utils
local UI = VH.UI

local notify = Utils.notify
local registerModule = UI.registerModule
local addTextboxOption = UI.addTextboxOption
local addInfoRowOption = UI.addInfoRowOption
local saveConfig = VH.Config.saveConfig

local targetRow = nil

local function stopShoulderSit()
    S.ShoulderSit2Active = false
    Utils.stopWeldRide("shouldersit2")
    local mod = UI.moduleButtons and UI.moduleButtons["Shoulder Sit"]
    if mod and mod.IsActive() then
        mod.SetActive(false)
    end
    if targetRow then targetRow:SetValue("None") end
end

local function startShoulderSit()
    local target = Utils.findPlayer(S.ShoulderSit2TargetName or "", true)
    if not target or not target.Character then
        notify("Shoulder Sit: No valid target player!", Color3.fromRGB(218, 38, 38))
        S.ShoulderSit2Active = false
        local mod = UI.moduleButtons and UI.moduleButtons["Shoulder Sit"]
        if mod then mod.SetActive(false) end
        return
    end

    local ok = Utils.startWeldRide({
        key = "shouldersit2",
        target = target,
        getRepTarget = function(tChar)
            return tChar:FindFirstChild("UpperTorso") or tChar:FindFirstChild("Torso") or tChar:FindFirstChild("HumanoidRootPart") or tChar.PrimaryPart
        end,
        getGoalCFrame = function(tChar)
            local tp = tChar:FindFirstChild("UpperTorso") or tChar:FindFirstChild("Torso") or tChar:FindFirstChild("HumanoidRootPart") or tChar.PrimaryPart
            if not (tp and tp:IsA("BasePart")) then return nil end
            local rightArm = tChar:FindFirstChild("RightUpperArm") or tChar:FindFirstChild("Right Arm")
            local armW = (rightArm and rightArm:IsA("BasePart")) and rightArm.Size.X or 1.0
            local shoulderX = (tp.Size.X * 0.5) + (armW * 0.5)
            local shoulderY = (tp.Size.Y * 0.5) + 0.85
            return tp.CFrame * CFrame.new(shoulderX, shoulderY, 0)
        end,
        onStop = function()
            S.ShoulderSit2Active = false
            local mod = UI.moduleButtons and UI.moduleButtons["Shoulder Sit"]
            if mod and mod.IsActive() then mod.SetActive(false) end
            if targetRow then targetRow:SetValue("None") end
            saveConfig()
        end
    })

    if ok then
        S.ShoulderSit2Active = true
        if targetRow then targetRow:SetValue(target.DisplayName) end
        notify("Sitting on " .. target.DisplayName .. "'s shoulder! (Jump to detach)", Color3.fromRGB(50, 195, 75))
    end
end

Utils.registerCleanup("ShoulderSit2", function() Utils.stopWeldRide("shouldersit2") end)

registerModule("Movement", "Shoulder Sit", 300, 50, true, S.ShoulderSit2Active, function(v)
    S.ShoulderSit2Active = v
    if v then
        startShoulderSit()
    else
        stopShoulderSit()
    end
    saveConfig()
end, function(drawer)
    targetRow = addInfoRowOption(drawer, "Target", "None")
    addTextboxOption(drawer, "Target Player (Blank = Closest)", S.ShoulderSit2TargetName or "", function(txt)
        S.ShoulderSit2TargetName = txt or ""
        saveConfig()
        if S.ShoulderSit2Active then startShoulderSit() end
    end)
end, false)
