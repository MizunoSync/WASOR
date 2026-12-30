local VH = _G.WASOR
local State = VH.State
local S = State.S
local Utils = VH.Utils
local UI = VH.UI

local registerModule = UI.registerModule

local addSliderOption = UI.addSliderOption

local saveConfig = VH.Config.saveConfig

local owner, before, applied
function Utils.sprintSpeedBefore(hum)
    if owner == hum and hum.WalkSpeed == applied then return before end
end

function Utils.releaseSprint()
    if owner and owner.Parent and owner.WalkSpeed == applied and not S.DriftActive then
        owner.WalkSpeed = (S.ForceWalkSpeed and S.WalkSpeed) or (S.TallAnim and 34) or before
    end
    owner, before, applied = nil, nil, nil
    State.sprintApplied = false
end

function Utils.updateSprint(hum)
    if owner ~= hum then
        Utils.releaseSprint()
        owner, before = hum, (Utils.baseWalkSpeed and Utils.baseWalkSpeed(hum)) or (State.bhopSpeedBefore and State.bhopSpeedBefore(hum)) or hum.WalkSpeed
    end
    State.sprintApplied = true
    applied = S.SprintSpeed
    if hum.WalkSpeed ~= applied then hum.WalkSpeed = applied end
end
function Utils.beginSprintHold(key)
    if not S.SprintEnabled or State.shiftSprintHeld or State.isBindingKey or not State.uiRunning then return end
    if key == Enum.KeyCode.Unknown or key ~= S.SprintKey then return end
    if VH.Services.UserInputService:GetFocusedTextBox() or UI.isModuleDisabled("Sprint Speed Boost") then return end
    State.shiftSprintHeld, State.sprintHeldKey = true, key
end

function Utils.endSprintHold()
    State.shiftSprintHeld, State.sprintHeldKey = false, nil
    if not (S.SprintEnabled and State.mobileSprintHold) then Utils.releaseSprint() end
end

local function stopSprint()
    State.mobileSprintHold = false
    Utils.endSprintHold()
end
Utils.registerCleanup("Sprint", stopSprint)

registerModule("Movement", "Sprint Speed Boost", 300, 50, true, S.SprintEnabled, function(v)
    S.SprintEnabled = v
    if not v then stopSprint() end
    saveConfig()
end, function(drawer)
    UI.addKeybindOption(drawer, "Sprint Speed Boost", S.SprintKey or Enum.KeyCode.LeftShift, function(key)
        Utils.endSprintHold()
        S.SprintKey, S.SprintKeyConfigured = key, true
        saveConfig()
    end)
    addSliderOption(drawer, "Sprint speed (studs/s)", 20, 150, S.SprintSpeed, function(v)
        S.SprintSpeed = v
        saveConfig()
    end)
end, false)
