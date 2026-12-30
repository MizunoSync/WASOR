local VH = _G.WASOR
local HUDStats = {}

function HUDStats.start()
    local UI, State = VH.UI, VH.State
    local S = State.S
    local RunService, Players = VH.Services.RunService, VH.Services.Players
    local workspace = VH.Services.Workspace
    local hudCoords, hudServerAge = UI.hudCoords, UI.hudServerAge
    local rowPing, rowPlayers, rowAge = State.rowPing, State.rowPlayers, State.rowAge
    local bar = UI.HUDLabel
    local container = UI.GetMainContainer()
    local render, timer, closed
    local frames, elapsed = 0, 0

    local function updateAge()
        if not State.uiRunning or not hudServerAge.Visible then return end
        local age = math.floor(workspace.DistributedGameTime)
        local text = string.format("Server Age: %dh %02dm %02ds", math.floor(age / 3600), math.floor(age / 60) % 60, age % 60)
        if hudServerAge.Text ~= text then hudServerAge.Text = text end
    end

    local function sample(dt)
        if not State.uiRunning then return end
        frames, elapsed = frames + 1, elapsed + dt
        if elapsed < 1 then return end
        local fps = math.floor(frames / elapsed + 0.5)
        frames, elapsed = 0, 0
        local ok, seconds = pcall(function() return Players.LocalPlayer:GetNetworkPing() end)
        local ping = ok and type(seconds) == "number" and seconds > 0 and seconds < math.huge
            and (tostring(math.floor(seconds * 1000 + 0.5)) .. " ms") or "—"
        local text = string.format("FPS: %d | PING: %s", fps, (ping:gsub(" ms", "ms")))
        if bar.Text ~= text then bar.Text = text end
        updateAge()
        local labels = State.serverStatsLabels
        if labels.ping and labels.ping.Text ~= ping then rowPing:SetValue(ping) end
        if labels.players then
            local count = string.format("%d / %d", #Players:GetPlayers(), Players.MaxPlayers)
            if labels.players.Text ~= count then rowPlayers:SetValue(count) end
        end
        if labels.age then
            local age = string.format("%.2f hours", workspace.DistributedGameTime / 3600)
            if labels.age.Text ~= age then rowAge:SetValue(age) end
        end
    end

    local function stop()
        if render then render:Disconnect(); render = nil end
        if timer then task.cancel(timer); timer = nil end
        frames, elapsed = 0, 0
    end

    local function sync()
        if closed then return end
        if not State.uiRunning then stop(); return end
        if render and container.Visible then updateAge(); return end
        stop()
        if container.Visible then
            render = RunService.RenderStepped:Connect(sample)
            updateAge()
        elseif hudServerAge.Visible then
            timer = task.spawn(function()
                while State.uiRunning and hudServerAge.Visible do
                    updateAge()
                    task.wait(1)
                end
            end)
        end
    end
    local menuChanged = container:GetPropertyChangedSignal("Visible"):Connect(sync)
    local ageChanged = hudServerAge:GetPropertyChangedSignal("Visible"):Connect(sync)
    VH.Utils.registerCleanup("HUDStats", function()
        closed = true
        menuChanged:Disconnect()
        ageChanged:Disconnect()
        stop()
    end)
    sync()

    local elapsedCoords = 0
    local x, y, z, lastText
    return function(dt, root)
        if closed or not S.HUDCoords or not hudCoords.Visible or not root then return end
        elapsedCoords += dt
        if elapsedCoords < 1 / 20 then return end
        elapsedCoords %= 1 / 20
        local pos = root.Position
        if pos.X ~= x or pos.Y ~= y or pos.Z ~= z then
            x, y, z = pos.X, pos.Y, pos.Z
            lastText = string.format("XYZ: %.1f, %.1f, %.1f", pos.X, pos.Y, pos.Z)
        end
        if hudCoords.Text ~= lastText then hudCoords.Text = lastText end
    end
end

VH.HUDStats = HUDStats
return HUDStats
