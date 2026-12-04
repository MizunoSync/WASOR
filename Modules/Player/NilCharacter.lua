local VH = _G.VoidHub
local Services = VH.Services
local State = VH.State
local S = State.S
local Utils = VH.Utils
local UI = VH.UI

local Workspace = Services.Workspace
local LP = Services.LP
local notify = Utils.notify
local registerModule = UI.registerModule
local saveConfig = VH.Config.saveConfig

local nilledCharRef = nil

local function restoreNilChar()
    S.NilCharActive = false
    local char = nilledCharRef or (LP and LP.Character)
    if char and char.Parent == nil then
        pcall(function() char.Parent = Workspace end)
    end
    nilledCharRef = nil
end

Utils.registerCleanup("NilCharacter", restoreNilChar)

registerModule("Player", "Nil Character", 160, 50, true, S.NilCharActive, function(v)
    S.NilCharActive = v
    local char = LP and LP.Character
    if v then
        if char then
            nilledCharRef = char
            pcall(function() char.Parent = nil end)
            notify("Character nilled from Workspace!", Color3.fromRGB(50, 195, 75))
        else
            S.NilCharActive = false
            notify("No character to nil!", Color3.fromRGB(218, 38, 38))
        end
    else
        restoreNilChar()
        notify("Character restored to Workspace!", Color3.fromRGB(241, 196, 15))
    end
    saveConfig()
end)
