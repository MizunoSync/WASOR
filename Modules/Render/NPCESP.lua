local VH = _G.VoidHub
local Services = VH.Services
local State = VH.State
local S = State.S
local Utils = VH.Utils
local UI = VH.UI

local Players = Services.Players
local RunService = Services.RunService
local Workspace = Services.Workspace

local notify = Utils.notify
local registerModule = UI.registerModule
local addToggleOption = UI.addToggleOption
local addSliderOption = UI.addSliderOption
local saveConfig = VH.Config.saveConfig

local MAX_TRACKED_NPCS = 300
local npcTags = {}
local npcConns = {}
local npcFolder = nil

local function getGuiParent()
    local ok, p = pcall(function()
        return (gethui and gethui()) or (get_hidden_gui and get_hidden_gui()) or Services.CoreGui
    end)
    if ok and p then return p end
    return Services.LP and Services.LP:FindFirstChild("PlayerGui")
end

local function isValidNpcHumanoid(hum)
    if not hum or not hum:IsA("Humanoid") then return false end
    local model = hum.Parent
    if not model or not model:IsA("Model") then return false end
    if Players:GetPlayerFromCharacter(model) then return false end
    return hum.Health > 0
end

local function getSpotPart(hum)
    local model = hum and hum.Parent
    if not model then return nil end
    return hum.RootPart or model:FindFirstChild("Head") or model:FindFirstChild("HumanoidRootPart") or model:FindFirstChildWhichIsA("BasePart")
end

local function removeNpcEntry(hum)
    local entry = npcTags[hum]
    if not entry then return end
    if entry.bill then pcall(function() entry.bill:Destroy() end) end
    if entry.glow then pcall(function() entry.glow:Destroy() end) end
    npcTags[hum] = nil
end

local function createNpcEntry(hum)
    if npcTags[hum] or not isValidNpcHumanoid(hum) then return end
    local count = 0
    for _ in pairs(npcTags) do count = count + 1 end
    if count >= MAX_TRACKED_NPCS then return end

    local spot = getSpotPart(hum)
    local model = hum.Parent
    if not spot or not model or not npcFolder then return end

    local bill = Instance.new("BillboardGui")
    bill.Name = "WASOR_NPCTag"
    bill.Adornee = spot
    bill.AlwaysOnTop = true
    bill.LightInfluence = 0
    bill.Size = UDim2.fromOffset(220, 26)
    bill.StudsOffsetWorldSpace = Vector3.new(0, 2.6, 0)
    bill.Parent = npcFolder

    local pill = Instance.new("Frame")
    pill.Size = UDim2.new(1, 0, 1, 0)
    pill.BackgroundColor3 = Color3.fromRGB(16, 17, 23)
    pill.BackgroundTransparency = 0.16
    pill.BorderSizePixel = 0
    pill.Parent = bill

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 6)
    corner.Parent = pill

    local stroke = Instance.new("UIStroke")
    stroke.Color = State.currentThemeColor or Color3.fromRGB(130, 80, 255)
    stroke.Thickness = 1
    stroke.Transparency = 0.25
    stroke.Parent = pill

    local scale = Instance.new("UIScale")
    scale.Scale = 1
    scale.Parent = pill

    local dot = Instance.new("Frame")
    dot.Size = UDim2.fromOffset(6, 6)
    dot.Position = UDim2.new(0, 8, 0.5, -3)
    dot.BackgroundColor3 = State.currentThemeColor or Color3.fromRGB(130, 80, 255)
    dot.BorderSizePixel = 0
    dot.Parent = pill
    local dotC = Instance.new("UICorner"); dotC.CornerRadius = UDim.new(1, 0); dotC.Parent = dot

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -22, 1, 0)
    lbl.Position = UDim2.new(0, 18, 0, 0)
    lbl.BackgroundTransparency = 1
    lbl.Font = Enum.Font.GothamBold
    lbl.TextSize = 10
    lbl.TextColor3 = Color3.fromRGB(242, 244, 250)
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.TextTruncate = Enum.TextTruncate.AtEnd
    lbl.Text = model.Name
    lbl.Parent = pill

    npcTags[hum] = {
        hum = hum,
        model = model,
        spot = spot,
        bill = bill,
        pill = pill,
        stroke = stroke,
        dot = dot,
        lbl = lbl,
        scale = scale,
        glow = nil
    }
end

local function stopNPCESP()
    for _, c in ipairs(npcConns) do
        pcall(function() c:Disconnect() end)
    end
    table.clear(npcConns)

    for hum, _ in pairs(npcTags) do
        removeNpcEntry(hum)
    end
    table.clear(npcTags)

    if npcFolder and npcFolder.Parent then
        pcall(function() npcFolder:Destroy() end)
    end
    npcFolder = nil
end

local function startNPCESP()
    stopNPCESP()
    local parentGui = getGuiParent()
    if not parentGui then return end

    local existing = parentGui:FindFirstChild("WASOR_NPCESP")
    if existing then pcall(function() existing:Destroy() end) end

    npcFolder = Instance.new("Folder")
    npcFolder.Name = "WASOR_NPCESP"
    npcFolder.Parent = parentGui

    for _, d in ipairs(Workspace:GetDescendants()) do
        if d:IsA("Humanoid") then
            createNpcEntry(d)
        end
    end

    table.insert(npcConns, Workspace.DescendantAdded:Connect(function(d)
        if not S.NPCESPActive or not State.uiRunning then return end
        if d:IsA("Humanoid") then
            task.defer(createNpcEntry, d)
        end
    end))

    table.insert(npcConns, Workspace.DescendantRemoving:Connect(function(d)
        if npcTags[d] then
            removeNpcEntry(d)
        end
    end))

    local accum = 0
    table.insert(npcConns, RunService.Heartbeat:Connect(function(dt)
        if not S.NPCESPActive or not State.uiRunning then
            stopNPCESP()
            return
        end
        accum = accum + dt
        if accum < 0.25 then return end
        accum = 0

        local cam = Services.Camera or Workspace.CurrentCamera
        if not cam then return end
        local camPos = cam.CFrame.Position
        local maxDist = S.NPCESPMaxDistance or 450
        local maxGlow = S.NPCESPGlowCount or 12
        local showHp = (S.NPCESPShowHealth ~= false)
        local col = State.currentThemeColor or Color3.fromRGB(130, 80, 255)

        local ranked = {}
        local toRemove = {}
        for hum, entry in pairs(npcTags) do
            if not isValidNpcHumanoid(hum) or not entry.model.Parent then
                toRemove[#toRemove + 1] = hum
            else
                local spot = entry.spot
                if not spot or not spot.Parent then
                    spot = getSpotPart(hum)
                    entry.spot = spot
                    if entry.bill then entry.bill.Adornee = spot end
                end
                if spot and spot.Parent then
                    local dist = (spot.Position - camPos).Magnitude
                    if dist <= maxDist then
                        entry.bill.Enabled = true
                        entry.scale.Scale = math.clamp(1 - (dist - 40) / 500, 0.6, 1)
                        entry.dot.BackgroundColor3 = col
                        entry.stroke.Color = col
                        if showHp then
                            entry.lbl.Text = string.format("%s | %d HP | %dm", entry.model.Name, math.floor(hum.Health), math.floor(dist))
                        else
                            entry.lbl.Text = string.format("%s | %dm", entry.model.Name, math.floor(dist))
                        end
                        ranked[#ranked + 1] = { entry = entry, dist = dist }
                    else
                        entry.bill.Enabled = false
                        if entry.glow then
                            pcall(function() entry.glow:Destroy() end)
                            entry.glow = nil
                        end
                    end
                else
                    entry.bill.Enabled = false
                end
            end
        end

        for _, hum in ipairs(toRemove) do
            removeNpcEntry(hum)
        end

        table.sort(ranked, function(a, b) return a.dist < b.dist end)
        for idx, item in ipairs(ranked) do
            local entry = item.entry
            if idx <= maxGlow then
                if not entry.glow or entry.glow.Parent ~= entry.model then
                    if entry.glow then pcall(function() entry.glow:Destroy() end) end
                    local hl = Instance.new("Highlight")
                    hl.Name = "WASOR_NPCGlow"
                    hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                    hl.FillTransparency = 0.7
                    hl.OutlineTransparency = 0
                    hl.Parent = entry.model
                    entry.glow = hl
                end
                entry.glow.FillColor = col
                entry.glow.OutlineColor = col:Lerp(Color3.new(1, 1, 1), 0.55)
            else
                if entry.glow then
                    pcall(function() entry.glow:Destroy() end)
                    entry.glow = nil
                end
            end
        end
    end))
end

Utils.registerCleanup("NPCESP", stopNPCESP)

registerModule("Render", "NPC ESP", 440, 50, true, S.NPCESPActive, function(v)
    S.NPCESPActive = v
    if v then
        startNPCESP()
        notify("NPC ESP enabled!", Color3.fromRGB(50, 195, 75))
    else
        stopNPCESP()
    end
    saveConfig()
end, function(drawer)
    addToggleOption(drawer, "Show NPC Health", S.NPCESPShowHealth ~= false, function(v)
        S.NPCESPShowHealth = v
        saveConfig()
    end)
    addSliderOption(drawer, "Max Distance (studs)", 50, 1500, S.NPCESPMaxDistance or 450, function(v)
        S.NPCESPMaxDistance = v
        saveConfig()
    end)
    addSliderOption(drawer, "Closest Glow Highlights", 0, 25, S.NPCESPGlowCount or 12, function(v)
        S.NPCESPGlowCount = v
        saveConfig()
    end)
end, false)
