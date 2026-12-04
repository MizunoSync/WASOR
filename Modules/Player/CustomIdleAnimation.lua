local VH = _G.VoidHub
local Services = VH.Services
local State = VH.State
local S = State.S
local Utils = VH.Utils
local UI = VH.UI

local applyCustomIdle = Utils.applyCustomIdle
local animPresets = State.animPresets

local LP = Services.LP

local notify = Utils.notify
local registerModule = UI.registerModule

local addTextboxOption = UI.addTextboxOption
local addButtonOption = UI.addButtonOption

local saveConfig = VH.Config.saveConfig

registerModule("Player", "Custom Idle Animation", 160, 50, true, S.CustomIdleAnim, function(v) S.CustomIdleAnim = v; if LP.Character then applyCustomIdle(LP.Character) end; saveConfig() end, function(drawer)
    local idBox = addTextboxOption(drawer, "Animation ID", "rbxassetid://507766666", function(txt)
        local cleaned = tostring(txt or ""):gsub("%s+", "")
        if cleaned:match("^%d+$") then cleaned = "rbxassetid://" .. cleaned end
        S.CustomIdleID = cleaned
        if S.CustomIdleAnim and LP.Character then applyCustomIdle(LP.Character) end
        saveConfig()
    end, S.CustomIdleID or "")
    addButtonOption(drawer, "Load Random Preset", function()
        S.CustomIdleID = animPresets[math.random(1, #animPresets)]
        if idBox and idBox.Set then idBox.Set(S.CustomIdleID) end
        if S.CustomIdleAnim and LP.Character then applyCustomIdle(LP.Character) end
        saveConfig()
        notify("Loaded random animation preset!", Color3.fromRGB(50, 195, 75))
    end)
end, false)
