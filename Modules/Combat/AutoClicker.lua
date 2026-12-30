local VH = _G.WASOR
local Services = VH.Services
local State = VH.State
local S = State.S
local UI = VH.UI
local Utils = VH.Utils


local registerModule = UI.registerModule
local addSliderOption = UI.addSliderOption
local addKeybindOption = UI.addKeybindOption

local saveConfig = VH.Config.saveConfig

local clickerSession = 0
local held, focused = false, true
local input = Services.UserInputService
local function release()
    if held then
        held = false
        pcall(mouse1release)
    end
end
local lost, gained, worker
local function stopClicker()
    clickerSession += 1
    if lost then lost:Disconnect(); lost = nil end
    if gained then gained:Disconnect(); gained = nil end
    if worker and worker ~= coroutine.running() then pcall(task.cancel, worker) end
    worker = nil
    release()
end
Utils.registerCleanup("ClickerInput", stopClicker)

registerModule("Combat", "Auto Clicker", 20, 50, true, S.AutoClicker, function(v)
    S.AutoClicker = v
    stopClicker()
    local currentSession = clickerSession
    if v then
        focused = true
        lost = input.WindowFocusReleased:Connect(function()
            focused = false
            release()
        end)
        gained = input.WindowFocused:Connect(function() focused = true end)
        worker = task.spawn(function()
            local delayTime = S.AutoClickerDelay or 2
            if delayTime > 0 then
                task.wait(delayTime)
            end
            while S.AutoClicker and State.uiRunning and clickerSession == currentSession do
                if focused and not State.isBindingKey and not input:GetFocusedTextBox() and not Utils.isMouseOverHubUI() then
                    if mouse1press and mouse1release then
                        held = true
                        mouse1press()
                        task.wait(0.01)
                        if currentSession == clickerSession then release() end
                        task.wait(S.AutoClickerInterval or 0.1)
                    elseif mouse1click then
                        mouse1click()
                        task.wait(S.AutoClickerInterval or 0.1)
                    else
                        pcall(function()
                            local Mouse = Services.Mouse
                            if not Mouse then return end
                            local VirtualUser = Services.VirtualUser
                            VirtualUser:CaptureController()
                            VirtualUser:ClickButton1(Vector2.new(Mouse.X, Mouse.Y))
                        end)
                        task.wait(S.AutoClickerInterval or 0.1)
                    end
                else
                    task.wait(0.1)
                end
            end
        end)
    end
    saveConfig()
end, function(drawer)
    UI.addSectionHeader(drawer, "Input & timing")
    addKeybindOption(drawer, "Auto Clicker Bind", S.AutoClickerKey or Enum.KeyCode.Unknown, function(k) S.AutoClickerKey = k; saveConfig() end)
    addSliderOption(drawer, "Start Delay (sec)", 0, 5, S.AutoClickerDelay or 2, function(v) S.AutoClickerDelay = v; saveConfig() end)
    addSliderOption(drawer, "Click interval (ms)", 10, 1000, math.round((S.AutoClickerInterval or 0.1) * 1000), function(v) S.AutoClickerInterval = v / 1000; saveConfig() end)
end, false)
