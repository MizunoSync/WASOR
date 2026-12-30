local VH = _G.WASOR
local UI, State = VH.UI, VH.State
local PALETTE = UI.PALETTE
local registerTransparencyTarget, styleScrollBar = UI.registerTransparencyTarget, UI.styleScrollBar

UI.addScrollFeedOption = function(parent, height)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, -8, 0, height); row.Position = UDim2.new(0, 4, 0, 0)
    row.BackgroundColor3 = Color3.fromRGB(10, 11, 16); registerTransparencyTarget(row, 0.34, 0.50); row.BorderSizePixel = 0; row.Parent = parent
    local rc = Instance.new("UICorner"); rc.CornerRadius = UDim.new(0, 5); rc.Parent = row
    local stroke = Instance.new("UIStroke"); stroke.Color = PALETTE.Border; stroke.Parent = row

    local scroll = Instance.new("ScrollingFrame")
    scroll.Size = UDim2.new(1, -6, 1, -6); scroll.Position = UDim2.new(0, 3, 0, 3)
    scroll.BackgroundTransparency = 1; scroll.BorderSizePixel = 0
    scroll.CanvasSize = UDim2.new(0, 0, 0, 0); scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y; scroll.Parent = row
    styleScrollBar(scroll, 4)
    local layout = Instance.new("UIListLayout"); layout.Padding = UDim.new(0, 2); layout.Parent = scroll

    layout.SortOrder = Enum.SortOrder.LayoutOrder
    local revision = 0
    local acquire, finish = VH.UILists.newRowPool(function(index)
        local label = Instance.new("TextLabel")
        label.Size = UDim2.new(1, -8, 0, 16)
        label.AutomaticSize = Enum.AutomaticSize.Y
        label.BackgroundTransparency = 1
        label.Font = Enum.Font.Code
        label.TextSize = 11
        label.TextXAlignment = Enum.TextXAlignment.Left
        label.TextWrapped = true
        label.LayoutOrder = index
        label.Parent = scroll
        return {root = label}
    end)
    local feed = {Row = row}
    function feed:Replace(lines, colors, reset)
        if not row.Parent then return end
        local tail = scroll.AbsoluteCanvasSize.Y - scroll.AbsoluteWindowSize.Y - scroll.CanvasPosition.Y <= 16
        revision += 1
        local request = revision
        for i, text in ipairs(lines) do
            local label = acquire().root
            if label.Text ~= text then label.Text = text end
            local color = colors[i] or PALETTE.TextSecondary
            if label.TextColor3 ~= color then label.TextColor3 = color end
        end
        finish()
        if reset or tail then
            task.defer(function()
                if request ~= revision or not scroll.Parent then return end
                scroll.CanvasPosition = Vector2.new(0, reset and 0 or scroll.AbsoluteCanvasSize.Y)
            end)
        end
    end
    return feed
end

function UI.historyLines(history, query, format)
    local lines, colors = {}, {}
    local filter = query:lower():match("^%s*(.-)%s*$")
    for _, entry in ipairs(history) do
        local line, color = format(entry)
        if line and (filter == "" or line:lower():find(filter, 1, true)) then
            local count = entry.count or 1
            table.insert(lines, count > 1 and (line .. " (x" .. count .. ")") or line)
            colors[#lines] = color
        end
    end
    return lines, colors
end

function UI.historyPanel(parent, slot, history, format, clear, filterLabel, copyLabel, clearLabel)
    local search = UI.addTextboxOption(parent, filterLabel, "Search…", function() end)
    local status = UI.addInfoRowOption(parent, "Results", "")
    local feed = UI.addScrollFeedOption(parent, 174)
    local queued, reset, destroyed = nil, false, false
    local function redraw()
        queued = nil
        if destroyed or not State.uiRunning then return end
        local logs = history()
        local lines, colors = UI.historyLines(logs, search.Box.Text, format)
        status:SetValue(string.format("%d / %d", #lines, #logs))
        if #lines == 0 then lines[1] = #logs == 0 and "No entries yet" or "No matches" end
        feed:Replace(lines, colors, reset)
        reset = false
    end
    function feed:AddEntry()
        if queued or destroyed then return end
        queued = task.delay(0.1, redraw)
    end
    function feed:Clear()
        reset = true
        self:AddEntry()
    end
    State[slot] = feed
    feed.Row.Destroying:Connect(function()
        destroyed = true
        if queued then task.cancel(queued); queued = nil end
        if State[slot] == feed then State[slot] = nil end
    end)
    search.Box:GetPropertyChangedSignal("Text"):Connect(function() feed:Clear() end)
    if slot == "activeConsoleFeed" then
        UI.addButtonOption(parent, "Export filtered log", function()
            local lines = UI.historyLines(history(), search.Box.Text, format)
            if #lines == 0 then UI.showToast("No matches", PALETTE.TextMuted); return end
            local file = "WASOR-console-" .. os.date("%Y%m%d-%H%M%S") .. ".txt"
            local ok, result = pcall(writefile, file, table.concat(lines, "\n"))
            UI.showToast(ok and result ~= false and ("Saved " .. file) or "Export unavailable", PALETTE.TextPrimary)
        end)
    end
    UI.addButtonOption(parent, copyLabel, function()
        local lines = UI.historyLines(history(), search.Box.Text, format)
        if #lines == 0 then VH.Utils.notify("No entries to copy", PALETTE.TextMuted); return end
        local write = setclipboard or writeclipboard or toclipboard
        local ok, result = pcall(function() return write(table.concat(lines, "\n")) end)
        if ok and result ~= false then
            VH.Utils.notify("Copied " .. #lines .. " entries", Color3.fromRGB(50, 195, 75))
        else
            VH.Utils.notify("Clipboard unavailable", Color3.fromRGB(235, 100, 105))
        end
    end)
    UI.addButtonOption(parent, clearLabel, function()
        clear()
        feed:Clear()
    end)
    redraw()
    return feed
end

local function noticeLines()
    local lines = {}
    for i, entry in ipairs(UI.noticeHistory or {}) do
        lines[i] = entry.stamp .. "  " .. entry.message .. (entry.count > 1 and " (x" .. entry.count .. ")" or "")
    end
    return lines
end

function UI.addNotificationHistory(parent, tr)
    local feed = UI.addScrollFeedOption(parent, 100)
    UI.addButtonOption(parent, "Refresh notification history", function()
        local lines = noticeLines()
        if #lines == 0 then lines[1] = tr("No entries yet") end
        feed:Replace(lines, table.create(#lines, PALETTE.TextPrimary), true)
    end)
    UI.addButtonOption(parent, "Copy notification history", function()
        local lines = noticeLines()
        if #lines == 0 then UI.showToast("No entries yet", PALETTE.TextMuted); return end
        local ok, result = pcall(setclipboard or writeclipboard, table.concat(lines, "\n"))
        UI.showToast(ok and result ~= false and "History copied" or "Clipboard unavailable", State.currentThemeColor)
    end)
end

return UI
