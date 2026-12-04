local VH = _G.VoidHub
local State = VH.State
local S = State.S
local Utils = VH.Utils
local UI = VH.UI

local toggleNoBlur = Utils.toggleNoBlur or Utils.toggleClearVision

local registerModule = UI.registerModule

local saveConfig = VH.Config.saveConfig

registerModule("Render", "No Blur", 440, 50, true, S.NoBlur, function(v)
    S.NoBlur = v
    if toggleNoBlur then toggleNoBlur(v) end
    saveConfig()
end)
