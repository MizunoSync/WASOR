local VH = _G.WASOR
local UI, S = VH.UI, VH.State.S

UI.registerModule("Misc", "Chat Logger", 720, 50, false, false, nil, function(drawer)
    UI.historyPanel(drawer, "activeChatFeed", function() return S.ChatHistory or {} end, function(log)
        return string.format("[%s] [%s]: %s", log.Timestamp or "--:--:--", log.Speaker or "Unknown", log.Message or ""), log.Color
    end, function()
        S.ChatHistory = {}
    end, "Filter Chat Logs", "Copy Filtered Chat Logs", "Clear Chat History")
    UI.addToggleOption(drawer, "Toast notifications on chat", S.ToastChatEnabled, function(v)
        S.ToastChatEnabled = v
        VH.Config.saveConfig()
    end)
    VH.Logger.bindPanel(drawer, "chat")
end, true, 380, 400)
