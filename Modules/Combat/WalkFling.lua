local VH = _G.VoidHub
local State = VH.State
local S = State.S
local Utils = VH.Utils
local UI = VH.UI

local moduleButtons = UI.moduleButtons

local getHRP = Utils.getHRP
local getHum = Utils.getHum
local registerModule = UI.registerModule
local addToggleOption = UI.addToggleOption
local addSliderOption = UI.addSliderOption
local addKeybindOption = UI.addKeybindOption

local saveConfig = VH.Config.saveConfig

registerModule("Combat", "Walk Fling", 20, 50, true, S.WalkFling, function(v)
    S.WalkFling = v
    if v then
        S.FlingActive = false
        S.FlingAllActive = false
        S.FlingTarget = nil
        local modPlayer = moduleButtons and moduleButtons["Fling Player"]
        if modPlayer and modPlayer.SetActive then modPlayer.SetActive(false) end
        local modAll = moduleButtons and moduleButtons["Fling All"]
        if modAll and modAll.SetActive then modAll.SetActive(false) end
    else
        task.spawn(function()
            local hrp = getHRP()
            if hrp then
                local g = hrp:FindFirstChild("_wasorWalkFlingGyro")
                if g then pcall(function() g:Destroy() end) end
                hrp.AssemblyLinearVelocity = Vector3.zero
                hrp.AssemblyAngularVelocity = Vector3.zero
            end
        end)
    end
    saveConfig()
end, function(drawer)
    addKeybindOption(drawer, "Walk Fling Bind", S.WalkFlingKey or Enum.KeyCode.Unknown, function(k)
        S.WalkFlingKey = k
        saveConfig()
    end)
    addSliderOption(drawer, "Gyro Spin Power", 16, 250, S.WalkFlingSpeed or 32, function(v)
        S.WalkFlingSpeed = v
        saveConfig()
    end, 32)
    addToggleOption(drawer, "Fling Noclip", S.FlingNoclip ~= false, function(v)
        S.FlingNoclip = v
        saveConfig()
    end)
end, false)
