local VH = _G.VoidHub
local Services = VH.Services
local State = VH.State
local S = State.S
local Utils = VH.Utils
local UI = VH.UI

local RunService = Services.RunService
local getHum = Utils.getHum
local notify = Utils.notify
local registerModule = UI.registerModule
local saveConfig = VH.Config.saveConfig

local TRIP_STATES = {
    Enum.HumanoidStateType.FallingDown,
    Enum.HumanoidStateType.Ragdoll
}

local antiTripConn = nil

local function stopAntiTrip()
    if antiTripConn then
        pcall(function() antiTripConn:Disconnect() end)
        antiTripConn = nil
    end
    local hum = getHum()
    if hum then
        for _, st in ipairs(TRIP_STATES) do
            pcall(function() hum:SetStateEnabled(st, true) end)
        end
    end
end

local function startAntiTrip()
    stopAntiTrip()
    antiTripConn = RunService.Heartbeat:Connect(function()
        if not S.AntiTripActive or not State.uiRunning then
            stopAntiTrip()
            return
        end
        local hum = getHum()
        if not hum then return end
        for _, st in ipairs(TRIP_STATES) do
            pcall(function() hum:SetStateEnabled(st, false) end)
        end
        local cur = hum:GetState()
        if cur == Enum.HumanoidStateType.FallingDown or cur == Enum.HumanoidStateType.Ragdoll then
            pcall(function() hum:ChangeState(Enum.HumanoidStateType.GettingUp) end)
        end
    end)
end

Utils.registerCleanup("AntiTrip", stopAntiTrip)

registerModule("Player", "Anti-Trip", 160, 50, true, S.AntiTripActive, function(v)
    S.AntiTripActive = v
    if v then
        startAntiTrip()
        notify("Anti-Trip enabled!", Color3.fromRGB(50, 195, 75))
    else
        stopAntiTrip()
    end
    saveConfig()
end)
