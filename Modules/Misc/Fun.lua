local VH = _G.VoidHub
local Utils = VH.Utils
local UI = VH.UI

local notify = Utils.notify
local registerModule = UI.registerModule

local addButtonOption = UI.addButtonOption
local addInfoRowOption = UI.addInfoRowOption

local runExternalScript = Utils.runExternalScript

local WASOR_COMPAT_RAW_BASE = "https://raw.githubusercontent.com/MizunoSync/WASOR/main/CompatibleScripts/"

local function loadCompatibleOrRemote(name, fileName, fallbackUrl)
    local loaded = false
    if isfile and readfile and loadstring then
        local candidates = {
            "CompatibleScripts/" .. fileName,
            "WASOR/CompatibleScripts/" .. fileName,
            "WASORCLASSIC/CompatibleScripts/" .. fileName,
            fileName
        }
        for _, path in ipairs(candidates) do
            if isfile(path) then
                local code = readfile(path)
                if code and #code > 50 then
                    local fn, parseErr = loadstring(code, path)
                    if fn then
                        task.spawn(fn)
                        loaded = true
                        notify("Loaded " .. name .. "!", Color3.fromRGB(50, 195, 75))
                        break
                    else
                        warn("[WASOR Fun] Error parsing " .. path .. ": " .. tostring(parseErr))
                    end
                end
            end
        end
    end
    if not loaded then
        local primaryUrl = WASOR_COMPAT_RAW_BASE .. fileName
        notify("Loading script: " .. name .. "...", Color3.fromRGB(218, 170, 42))
        task.spawn(function()
            local urls = { primaryUrl .. "?t=" .. tostring(os.time()) }
            if fallbackUrl and fallbackUrl ~= "" then
                table.insert(urls, fallbackUrl)
            end
            for _, u in ipairs(urls) do
                local okHttp, body = pcall(function() return game:HttpGet(u) end)
                if okHttp and type(body) == "string" and #body > 50 then
                    local fn = loadstring(body, fileName)
                    if fn then
                        local okRun, runErr = pcall(fn)
                        if okRun then
                            notify("Loaded " .. name .. " successfully!", Color3.fromRGB(50, 195, 75))
                            return
                        else
                            warn("[WASOR Fun] Runtime error in " .. name .. ": " .. tostring(runErr))
                        end
                    end
                end
            end
            notify("Failed to load " .. name .. "!", Color3.fromRGB(218, 38, 38))
        end)
    end
end

local UIS = VH.Services.UserInputService
local S = VH.State.S
local saveConfig = VH.Config.saveConfig

local function formatShortKey(k)
    if not k or k == Enum.KeyCode.Unknown then return "[none]" end
    if k == Enum.KeyCode.Comma then return "," end
    if k == Enum.KeyCode.Period then return "." end
    return k.Name
end

local funBindUpdaters = {}
UI.syncFunBindButtons = function()
    for _, fn in ipairs(funBindUpdaters) do
        pcall(fn)
    end
end

local function simulateVirtualKey(keyEnum)
    if not keyEnum or keyEnum == Enum.KeyCode.Unknown then return end
    local okVim, vim = pcall(function() return game:GetService("VirtualInputManager") end)
    if okVim and vim then
        pcall(function()
            vim:SendKeyEvent(true, keyEnum, false, game)
            task.delay(0.05, function()
                pcall(function() vim:SendKeyEvent(false, keyEnum, false, game) end)
            end)
        end)
    end
end

VH.State.triggerEmoteHubKey = function()
    simulateVirtualKey(S.EmoteHubKey or Enum.KeyCode.Comma)
end
VH.State.triggerAnimPickerKey = function()
    simulateVirtualKey(S.AnimPickerKey or Enum.KeyCode.Comma)
end

local function addInlineKeybindBadge(btnObj, bindLabel, getKeyFn, setKeyFn)
    if not btnObj or not btnObj.Button then return end
    local btn = btnObj.Button
    local badge = Instance.new("TextButton")
    badge.Name = "ShortcutBadge"
    badge.Size = UDim2.new(0, 44, 0, 16)
    badge.Position = UDim2.new(1, -48, 0.5, -8)
    badge.BackgroundColor3 = Color3.fromRGB(14, 16, 24)
    badge.BackgroundTransparency = 0.1
    badge.BorderSizePixel = 0
    badge.AutoButtonColor = false
    badge.Font = Enum.Font.GothamBold
    badge.TextSize = 9.5
    badge.TextColor3 = Color3.fromRGB(220, 226, 245)
    badge.ZIndex = (btn.ZIndex or 2) + 3
    badge.Parent = btn
    local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, 4); c.Parent = badge
    local st = Instance.new("UIStroke"); st.Color = Color3.fromRGB(72, 78, 104); st.Thickness = 1; st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border; st.Parent = badge

    local listening = false
    local function refreshText()
        local k = getKeyFn()
        badge.Text = formatShortKey(k)
        local has = (k and k ~= Enum.KeyCode.Unknown)
        badge.TextColor3 = has and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(155, 162, 184)
        st.Color = has and (VH.State.currentThemeColor or Color3.fromRGB(130, 80, 255)) or Color3.fromRGB(72, 78, 104)
    end
    refreshText()
    table.insert(funBindUpdaters, refreshText)

    badge.MouseButton1Click:Connect(function()
        if listening then return end
        listening = true
        if VH.State then VH.State.isBindingKey = true end
        UI.playSound("click")
        badge.Text = "..."
        st.Color = Color3.fromRGB(241, 196, 15)
        local con
        con = UIS.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.Keyboard then
                local chosen = input.KeyCode
                if chosen == Enum.KeyCode.Unknown then return end
                listening = false
                if con then con:Disconnect(); con = nil end
                if VH.State then
                    VH.State.lastKeybindCaptureTick = tick()
                    task.defer(function() if VH.State then VH.State.isBindingKey = false end end)
                end
                if chosen == Enum.KeyCode.Escape then
                    refreshText()
                    return
                elseif chosen == Enum.KeyCode.Backspace or chosen == Enum.KeyCode.Delete then
                    chosen = Enum.KeyCode.Unknown
                end
                setKeyFn(chosen)
                saveConfig()
                if UI.syncCustomBindDisplay then pcall(UI.syncCustomBindDisplay, bindLabel, chosen) end
                refreshText()
            end
        end)
    end)

    badge.MouseButton2Click:Connect(function()
        listening = false
        if VH.State then VH.State.isBindingKey = false end
        UI.playSound("click")
        setKeyFn(Enum.KeyCode.Unknown)
        saveConfig()
        if UI.syncCustomBindDisplay then pcall(UI.syncCustomBindDisplay, bindLabel, Enum.KeyCode.Unknown) end
        refreshText()
    end)
end

registerModule("Misc", "Fun", 720, 50, false, false, nil, function(drawer)
    table.clear(funBindUpdaters)
    addInfoRowOption(drawer, "Fun & Vanity", "Original Scripts")

    local feBtn = addButtonOption(drawer, "Load FE Emotes", function()
        loadCompatibleOrRemote("FE Emotes", "FeEmotes.lua", "https://raw.githubusercontent.com/VenezzaX/Usefulthings/refs/heads/main/FeEmotes.lua")
    end)
    addInlineKeybindBadge(feBtn, "FE Emotes Hub", function() return S.EmoteHubKey or Enum.KeyCode.Comma end, function(k) S.EmoteHubKey = k end)

    local animBtn = addButtonOption(drawer, "Load AnimPicker", function()
        loadCompatibleOrRemote("AnimPicker", "AnimationPicker.lua", "https://raw.githubusercontent.com/VenezzaX/Usefulthings/refs/heads/main/AnimationPicker.lua")
    end)
    addInlineKeybindBadge(animBtn, "AnimPicker Menu", function() return S.AnimPickerKey or Enum.KeyCode.Comma end, function(k) S.AnimPickerKey = k end)

    addButtonOption(drawer, "Load Gamepass Bypass", function()
        loadCompatibleOrRemote("Gamepass Bypass", "gamepassbypass.lua", "https://raw.githubusercontent.com/VenezzaX/Usefulthings/refs/heads/main/gamepassbypass.lua")
    end)

    addButtonOption(drawer, "Load Coordinate UI", function()
        loadCompatibleOrRemote("Coordinate UI", "CoordinateUI.lua", "https://raw.githubusercontent.com/VenezzaX/Usefulthings/refs/heads/main/CoordinateUI.lua")
    end)

    addButtonOption(drawer, "Load Outfit Copier", function()
        loadCompatibleOrRemote("Outfit Copier", "OutfitCopier.lua", "https://raw.githubusercontent.com/MizunoSync/CAGOutfitIDManager/refs/heads/main/pib.lua")
    end)
end, true, 340, 236)
