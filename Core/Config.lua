local VH = _G.VoidHub or {}
local Config = {}

local Services = VH.Services or {
    HttpService = game:GetService("HttpService")
}
local State = VH.State or {}

Config.saveFavorites = function()
    pcall(function()
        if writefile and State.S then
            writefile("utility_hub_favorites.json", Services.HttpService:JSONEncode(State.S.FavoriteMaps or {}))
        end
    end)
end

Config.loadFavorites = function()
    pcall(function()
        if readfile and isfile and isfile("utility_hub_favorites.json") and State.S then
            local data = readfile("utility_hub_favorites.json")
            State.S.FavoriteMaps = Services.HttpService:JSONDecode(data) or {}
        end
    end)
end

Config.saveMobileBinds = function()
    pcall(function()
        if writefile and State.S then
            writefile("utility_hub_mobile_binds.json", Services.HttpService:JSONEncode(State.S.MobileBinds or {}))
        end
    end)
end

Config.loadMobileBinds = function()
    pcall(function()
        if readfile and isfile and isfile("utility_hub_mobile_binds.json") and State.S then
            local data = readfile("utility_hub_mobile_binds.json")
            local decoded = Services.HttpService:JSONDecode(data)
            if type(decoded) == "table" then
                State.S.MobileBinds = decoded
            end
        end
    end)
end

Config.saveCheckpoints = function()
    pcall(function()
        if writefile and State.S and State.S.CheckpointsData then
            writefile("wasor_checkpoints.json", Services.HttpService:JSONEncode(State.S.CheckpointsData))
        end
    end)
end

Config.loadCheckpoints = function()
    local loaded = nil
    pcall(function()
        if readfile and isfile and isfile("wasor_checkpoints.json") then
            local data = readfile("wasor_checkpoints.json")
            local decoded = Services.HttpService:JSONDecode(data)
            if type(decoded) == "table" then
                loaded = decoded
            end
        end
    end)
    if State.S then
        State.S.CheckpointsData = loaded or State.S.CheckpointsData or { places = {}, spawnPlaces = {} }
    end
    return State.S and State.S.CheckpointsData
end

Config.saveConfig = function()
    pcall(function()
        if writefile and State.S then
            local configData = {}
            for k, v in pairs(State.S) do
                if type(v) == "boolean" or type(v) == "number" or type(v) == "string" then
                    configData[k] = v
                elseif type(v) == "table" and (k == "DisabledModules" or k == "ModuleBinds") then
                    configData[k] = v
                elseif typeof(v) == "EnumItem" then
                    configData[k] = {__type = "EnumItem", Value = tostring(v)}
                end
            end
            writefile("utility_hub_config.json", Services.HttpService:JSONEncode(configData))
        end
    end)
end

Config.resetTogglesForTeleport = function()
    local S = State.S
    if not S then return end
    if S.SaveConfigBetweenTeleports ~= true then
        S.Fly = false; S.NoClip = false; S.BHop = false; S.AirWalk = false; S.GhostMode = false
        S.Float = false; S.WaterWalk = false; S.TallAnim = false; S.Spin = false; S.GravityEnabled = false
        S.GodMode = false; S.KillAura = false; S.AutoClicker = false; S.FlingActive = false; S.FlingAllActive = false; S.WalkFling = false
        S.FollowActive = false; S.AntiAnchor = false; S.No3DRender = false; S.ClickTeleport = false; S.SprintEnabled = false
        S.GraphicsReducer = false; S.ForceWalkSpeed = false; S.ForceJumpPower = false; S.Climb = false
        S.AimbotActive = false; S.AimlockActive = false; S.SilentAim = false; S.TriggerbotActive = false; S.AutoplayBot = false; S.NoBlur = false
        S.WallRun = false; S.WallWalk = false; S.FlyBypass = false; S.PathfindingWalk = false
        S.MinimapActive = false; S.OutOfViewIndicators = false; S.ESPPreviewActive = false
        S.ClickDelete = false; S.CameraMaxZoomEnabled = false
        S.RewindActive = false; S.UltraShadersActive = false; S.SkyPushActive = false
        S.AnnoyActive = false; S.AntiKnockbackActive = false; S.AntiTripActive = false
        S.BackpackCarryActive = false; S.BlackholeActive = false
        S.DashActive = false; S.DriftActive = false; S.NilCharActive = false
        S.NPCESPActive = false; S.ShoulderSit2Active = false; S.VCBoosterActive = false
    end
end

local VALID_THEME_NAMES = {
    ["Purple"] = true, ["Red"] = true, ["Green"] = true, ["Blue"] = true,
    ["Yellow"] = true, ["Cyan"] = true, ["Pink"] = true, ["Orange"] = true,
    ["Sunset"] = true, ["Emerald"] = true, ["Midnight"] = true, ["Gold Rush"] = true,
    ["Galaxy"] = true, ["Custom"] = true, ["Rainbow"] = true
}

local function migrateLegacyConfig(rawConfig)
    local S = State and State.S
    if not S then return end

    if type(S.ModuleBinds) ~= "table" then S.ModuleBinds = {} end
    if type(S.DisabledModules) ~= "table" then S.DisabledModules = {} end

    -- Migrate renamed/removed module keys from v4.9 -> v5.0
    if S.ModuleBinds["BlackHole"] ~= nil then
        if S.ModuleBinds["Part Orbit"] == nil then
            S.ModuleBinds["Part Orbit"] = S.ModuleBinds["BlackHole"]
        end
        S.ModuleBinds["BlackHole"] = nil
    end
    if S.DisabledModules["BlackHole"] ~= nil then
        if S.DisabledModules["Part Orbit"] == nil then
            S.DisabledModules["Part Orbit"] = S.DisabledModules["BlackHole"]
        end
        S.DisabledModules["BlackHole"] = nil
    end
    S.ModuleBinds["Carpet"] = nil
    S.DisabledModules["Carpet"] = nil
    S.ModuleBinds["Touch Aura"] = nil
    S.DisabledModules["Touch Aura"] = nil
    if S.ModuleBinds["Kill Aura"] ~= nil then
        if S.ModuleBinds["Tool Kill Aura"] == nil then
            S.ModuleBinds["Tool Kill Aura"] = S.ModuleBinds["Kill Aura"]
        end
        S.ModuleBinds["Kill Aura"] = nil
    end
    if S.DisabledModules["Kill Aura"] ~= nil then
        if S.DisabledModules["Tool Kill Aura"] == nil then
            S.DisabledModules["Tool Kill Aura"] = S.DisabledModules["Kill Aura"]
        end
        S.DisabledModules["Kill Aura"] = nil
    end
    if S.ModuleBinds["Clear Vision"] ~= nil then
        if S.ModuleBinds["No Blur"] == nil then
            S.ModuleBinds["No Blur"] = S.ModuleBinds["Clear Vision"]
        end
        S.ModuleBinds["Clear Vision"] = nil
    end
    if S.DisabledModules["Clear Vision"] ~= nil then
        if S.DisabledModules["No Blur"] == nil then
            S.DisabledModules["No Blur"] = S.DisabledModules["Clear Vision"]
        end
        S.DisabledModules["Clear Vision"] = nil
    end

    local prevVer = tonumber(rawConfig and rawConfig.ConfigSchemaVersion) or 0
    if prevVer < 5 then
        -- v4.9 defaulted WallWalkKey to V and PaperDollX/Y to top-left (20, 60)
        if S.WallWalkKey == Enum.KeyCode.V then
            S.WallWalkKey = Enum.KeyCode.Unknown
        end
        if S.PaperDollX == 20 and S.PaperDollY == 60 then
            S.PaperDollX = 16
            S.PaperDollY = -20
        end
        if type(S.ThemeColor) ~= "string" or not VALID_THEME_NAMES[S.ThemeColor] then
            S.ThemeColor = "Galaxy"
        end
        if S.UITransparencyMode ~= "Classic" and S.UITransparencyMode ~= "See-Through" then
            S.UITransparencyMode = "Classic"
        end
        S.ConfigSchemaVersion = 5
        Config.saveConfig()
    end

    -- Safety clamps so an old/corrupt key can never lock out the UI
    if typeof(S.UIToggleKey) ~= "EnumItem" or S.UIToggleKey == Enum.KeyCode.Unknown then
        S.UIToggleKey = Enum.KeyCode.RightControl
    end
    if type(S.UIScale) ~= "number" or S.UIScale < 0.5 or S.UIScale > 2.0 then
        S.UIScale = 1.0
    end
    local okFont, validFont = pcall(function() return Enum.Font[tostring(S.UIFont or "")] end)
    if not okFont or not validFont then
        S.UIFont = "Gotham"
    end
end

Config.loadConfig = function(isStartupLoad)
    pcall(function()
        if readfile and isfile and isfile("utility_hub_config.json") then
            local data = readfile("utility_hub_config.json")
            local configData = Services.HttpService:JSONDecode(data)
            if type(configData) == "table" and State.S then
                for k, v in pairs(configData) do
                    if type(v) == "table" and v.__type == "EnumItem" then
                        local enumType, enumName = tostring(v.Value or ""):match("^Enum%.([^%.]+)%.([^%.]+)$")
                        if enumType and enumName and Enum[enumType] and Enum[enumType][enumName] then
                            State.S[k] = Enum[enumType][enumName]
                        end
                    else
                        State.S[k] = v
                    end
                end
                migrateLegacyConfig(configData)
                if isStartupLoad == true then
                    Config.resetTogglesForTeleport()
                end
                if VH.UI and VH.UI.updateAllModuleVisuals then
                    pcall(VH.UI.updateAllModuleVisuals)
                end
            end
        end
    end)

    local S = State.S or {}
    pcall(function()
        if setfpscap and S.FPSCap then
            setfpscap(S.FPSCap)
        end
    end)
end

Config.loadConfig(true)
Config.loadFavorites()
Config.loadMobileBinds()
Config.loadCheckpoints()

VH.Config = Config
return Config