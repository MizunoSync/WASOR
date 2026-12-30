local VH = _G.WASOR
local Logger = {}

local Services = VH.Services
local State = VH.State

Logger.logCrash = function(context, err, stack)
    local timestamp = os.date("%Y-%m-%d %H:%M:%S")
    local crashHeader = string.format("==================== CRASH LOG [%s] ====================\nContext: %s\nError: %s\nTraceback:\n%s\n=================================================================\n\n", timestamp, tostring(context), tostring(err), tostring(stack or "N/A"))

    warn(string.format("[WASOR CRASH] [%s] Error: %s\nTraceback: %s", tostring(context), tostring(err), tostring(stack or "")))

    pcall(function()
        if writefile then
            local filename = "WASOR_crash.log"
            if isfile and isfile(filename) then
                if appendfile then
                    appendfile(filename, crashHeader)
                else
                    local cur = readfile(filename)
                    writefile(filename, cur .. crashHeader)
                end
            else
                writefile(filename, crashHeader)
            end
        end
    end)
end

local function appendLog(message, kind, timestamp, color)
    local key = kind.Value .. "_" .. message
    local history, index = State.consoleLogs, State.consoleLogsMap
    local entry = index[key]
    if entry then
        entry.count += 1
        if history[#history] ~= entry then
            local position = table.find(history, entry)
            if position then table.remove(history, position) end
            table.insert(history, entry)
        end
    else
        entry = {message = message, messageType = kind, count = 1}
        index[key] = entry
        table.insert(history, entry)
        if #history > 500 then
            local old = table.remove(history, 1)
            index[old.messageType.Value .. "_" .. old.message] = nil
        end
    end
    entry.timestamp = timestamp
    entry.color = color
    if State.activeConsoleFeed then State.activeConsoleFeed:AddEntry() end
end

local panels = {}

local function appendToChatLogFile(timestamp, speaker, message)
    pcall(function()
        if writefile and readfile then
            local filename = "utility_hub_chat_logs.txt"
            local logLine = string.format("[%s] [%s]: %s\n", timestamp, speaker, message)
            if isfile(filename) then
                if appendfile then appendfile(filename, logLine)
                else local current = readfile(filename); writefile(filename, current .. logLine) end
            else writefile(filename, logLine) end
        end
    end)
end

local function startConsole(session)
    session.connections.output = game:GetService("LogService").MessageOut:Connect(function(message, kind)
        if session.live() then appendLog(message, kind, os.date("%H:%M:%S")) end
    end)
end

local function startChat(session)
    local players, S = Services.Players, State.S
    local lastChats = {}
    local function receive(id, speaker, text)
        if not session.live() or type(text) ~= "string" then return end
        local now, last = tick(), lastChats[id]
        if last and last.message == text and now - last.time < 0.2 then return end
        lastChats[id] = {message = text, time = now}
        local timestamp = os.date("%H:%M:%S")
        table.insert(S.ChatHistory, {
            Speaker = speaker, Message = text, Timestamp = timestamp, Color = Color3.fromRGB(200, 200, 200)
        })
        if #S.ChatHistory > 200 then table.remove(S.ChatHistory, 1) end
        if State.activeChatFeed then State.activeChatFeed:AddEntry() end
        appendToChatLogFile(timestamp, speaker, text)
        if session.live() and S.ToastChatEnabled and id ~= Services.LP.UserId and VH.UI and VH.UI.showToast then
            VH.UI.showToast(speaker .. ": " .. text, State.currentThemeColor)
        end
    end
    local chat = game:GetService("TextChatService")
    local modern = false
    pcall(function() modern = chat.ChatVersion == Enum.ChatVersion.TextChatService end)
    session.connections.left = players.PlayerRemoving:Connect(function(player)
        lastChats[player.UserId] = nil
        if session.connections[player] then session.connections[player]:Disconnect(); session.connections[player] = nil end
    end)
    if modern then
        session.connections.messages = chat.MessageReceived:Connect(function(msg)
            if not session.live() then return end
            local id = msg.TextSource and msg.TextSource.UserId
            local player = id and players:GetPlayerByUserId(id)
            receive(id or "system", player and player.DisplayName or (id and tostring(id)) or "System", msg.Text)
        end)
    else
        local function attach(player)
            if not session.live() or session.connections[player] then return end
            session.connections[player] = player.Chatted:Connect(function(text)
                receive(player.UserId, player.DisplayName, text)
            end)
        end
        session.connections.joined = players.PlayerAdded:Connect(attach)
        for _, player in ipairs(players:GetPlayers()) do attach(player) end
    end
end

function Logger.bindPanel(drawer, kind)
    if panels[kind] then panels[kind]() end
    local window = drawer.Parent
    local container = window.Parent
    local session, disposed
    local watchers = {}
    local function visible()
        return not disposed and State.uiRunning and window.Parent == container
            and not window:GetAttribute("Folded")
            and container.Visible and window.Visible and window:GetAttribute("UserOpen") == true
    end
    local function stop()
        local old = session
        session = nil
        if old then
            for _, conn in pairs(old.connections) do conn:Disconnect() end
            table.clear(old.connections)
        end
    end
    local function sync()
        if not visible() then stop(); return end
        if session then return end
        local current = {connections = {}}
        current.live = function() return session == current and visible() end
        session = current
        local ok, err = pcall(kind == "chat" and startChat or startConsole, current)
        if not ok then
            stop()
            warn("[WASOR] Cannot start " .. kind .. " logger: " .. tostring(err))
        end
    end
    local function dispose()
        if disposed then return end
        disposed = true
        stop()
        for _, conn in ipairs(watchers) do conn:Disconnect() end
        table.clear(watchers)
        panels[kind] = nil
    end
    panels[kind] = dispose
    watchers[1] = window:GetAttributeChangedSignal("UserOpen"):Connect(sync)
    watchers[2] = window:GetPropertyChangedSignal("Visible"):Connect(sync)
    watchers[3] = container:GetPropertyChangedSignal("Visible"):Connect(sync)
    watchers[4] = drawer.Destroying:Connect(dispose)
    watchers[5] = window:GetAttributeChangedSignal("Folded"):Connect(sync)
    sync()
end

function Logger.shutdown()
    for _, dispose in pairs(panels) do dispose() end
end

VH.Logger = Logger
return Logger
