local VH = _G.WASOR
local State = VH.State
local S = State.S
local UI = VH.UI

local registerModule = UI.registerModule

local addToggleOption = UI.addToggleOption

local saveConfig = VH.Config.saveConfig

registerModule("Movement", "Auto Bunnyhop", 300, 50, true, S.BHop, function(v)
    S.BHop = v
    if State.syncJumpListener then State.syncJumpListener() end
    if not v and State.resetBHopSurface then State.resetBHopSurface() end
    saveConfig()
end, function(drawer)
    addToggleOption(drawer, "Auto-Strafe (Momentum)", S.BHopAutoStrafe, function(v) S.BHopAutoStrafe = v; saveConfig() end)
end, false)
