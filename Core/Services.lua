local session = _G.WASOR_LoaderSession
local VH = (session and session.hub) or _G.WASOR
if VH and _G.WASOR ~= VH then _G.WASOR = VH end
local Services = {}

Services.Players            = game:GetService("Players")
Services.RunService         = game:GetService("RunService")
Services.UserInputService   = game:GetService("UserInputService")
Services.HttpService        = game:GetService("HttpService")
Services.TeleportService    = game:GetService("TeleportService")
Services.Workspace          = game:GetService("Workspace")
Services.MarketplaceService = game:GetService("MarketplaceService")
Services.Lighting           = game:GetService("Lighting")
Services.TweenService       = game:GetService("TweenService")
Services.TextService        = game:GetService("TextService")
Services.PathfindingService = game:GetService("PathfindingService")
Services.GuiService         = game:GetService("GuiService")
Services.SoundService       = game:GetService("SoundService")
Services.Debris             = game:GetService("Debris")
Services.LocalizationService = game:GetService("LocalizationService")
pcall(function() Services.TextChatService = game:GetService("TextChatService") end)

Services.LP = Services.Players.LocalPlayer

setmetatable(Services, {
    __index = function(t, key)
        if key == "Camera" then
            return t.Workspace.CurrentCamera or t.Workspace:FindFirstChildOfClass("Camera")
        elseif key == "LP" then
            local player = t.Players.LocalPlayer
            if player then rawset(t, key, player) end
            return player
        elseif key == "Mouse" then
            local player = t.LP
            if player then
                local ok, mouse = pcall(function() return player:GetMouse() end)
                if ok then return mouse end
            end
        elseif key == "VirtualUser" or key == "CoreGui" then
            local ok, svc = pcall(function() return game:GetService(key) end)
            if ok and svc then rawset(t, key, svc); return svc end
        end
        return nil
    end
})

VH.Services = Services
return Services
