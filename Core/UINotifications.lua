local VH = _G.WASOR
local State, Services = VH.State, VH.Services
local playTween, cancelTween = VH.UIAnimations.play, VH.UIAnimations.cancel

local function install(UI, getUIScale, getContainer)
    local PALETTE, LUCIDE_ICONS = UI.PALETTE, UI.LUCIDE_ICONS
    local activeToasts = {}

    local function forgetToast(item)
        if item.timer then task.cancel(item.timer); item.timer = nil end
        cancelTween(item.progressBar)
        local index = table.find(activeToasts, item)
        if index then table.remove(activeToasts, index) end
    end

    local function dismissToast(item, immediate)
        if item.closed then return end
        item.closed = true
        forgetToast(item)
        local frame = item.frame
        if immediate or not frame.Parent or State.S.UIAnimations == false then
            frame:Destroy()
            return
        end
        playTween(item.label, 0.11, {TextTransparency = 1})
        playTween(item.stroke, 0.12, {Transparency = 1})
        playTween(frame, 0.18, {Size = UDim2.new(1, 0, 0, 0), BackgroundTransparency = 1}, Enum.EasingStyle.Quad)
        task.delay(0.19, function() frame:Destroy() end)
    end

    function UI.fitSupportToasts()
        local toastContainer = getContainer()
        if not UI.supportHeight or not toastContainer then return end
        local room = toastContainer.AbsoluteSize.Y / getUIScale() - UI.supportHeight
        local used = 0
        for _, item in ipairs(activeToasts) do used += (item.height or 44) + 7 end
        while #activeToasts > 1 and used > room do
            local oldest = activeToasts[1]
            used -= (oldest.height or 44) + 7
            dismissToast(oldest, true)
        end
    end

    local function resumeToast(item)
        if item.closed or item.timer or not item.frame.Parent then return end
        item.paused = false
        item.started = os.clock()
        if State.S.UIAnimations ~= false then
            playTween(item.progressBar, item.remaining, {Size = UDim2.fromScale(0, 1)}, Enum.EasingStyle.Linear)
        end
        item.timer = task.delay(item.remaining, function()
            item.timer = nil
            dismissToast(item)
        end)
    end

    local function pauseToast(item)
        if item.closed or not item.timer then return end
        item.paused = true
        item.remaining = math.max(0.6, item.remaining - (os.clock() - item.started))
        task.cancel(item.timer)
        item.timer = nil
        cancelTween(item.progressBar)
    end

    local function restartToast(item)
        local toastContainer = getContainer()
        if item.timer then task.cancel(item.timer); item.timer = nil end
        local label = item.label
        label.Text = item.message .. (item.count > 1 and ("  ×" .. item.count) or "")
        local width = math.max(80, toastContainer.AbsoluteSize.X / getUIScale() + label.Size.X.Offset)
        local bounds = game:GetService("TextService"):GetTextSize(label.ContentText, label.TextSize, (label.Font and label.Font == Enum.Font.Unknown) and Enum.Font.GothamBold or label.Font, Vector2.new(width, 1000))
        local height = math.clamp(bounds.Y + 20, 44, 108)
        item.height = height
        UI.fitSupportToasts()
        if item.closed then return end
        local duration = math.clamp(3.5 + (height - 44) / 16, 3.5, 7)
        playTween(item.frame, 0.22, {Size = UDim2.new(1, 0, 0, height)}, Enum.EasingStyle.Quart)
        cancelTween(item.progressBar)
        item.progressBar.Size = UDim2.fromScale(1, 1)
        item.remaining, item.timer = duration, nil
        if not item.paused then resumeToast(item) end
    end

    function UI.clearToasts()
        while #activeToasts > 0 do dismissToast(activeToasts[1], true) end
    end

    UI.warnNetworkPaused = function(name)
        UI.showToast(name .. " - Disabled temporarily", Color3.fromRGB(241, 196, 15), nil, true)
    end

    UI.showToast = function(message, color, iconOrUserId, directFeedback)
        local S = State.S
        local toastContainer = getContainer()
        if not S.ToastEnabled and directFeedback ~= true then return end
        if not toastContainer or not toastContainer.Parent then return end

        local i18n = VH and VH.I18n
        if i18n and i18n.translateDynamic and type(message) == "string" then
            message = i18n.translateDynamic(message)
        end

        local toastColor = color or State.currentThemeColor or Color3.fromRGB(141, 47, 196)
        local msgStr = tostring(message or "")
        UI.noticeHistory = UI.noticeHistory or {}
        local history = UI.noticeHistory
        local recent = history[#history]
        if recent and recent.message == msgStr and os.clock() - recent.at < 5 then
            recent.count += 1
            recent.at = os.clock()
            if recent.count > 4 and not directFeedback then return end
        else
            table.insert(history, {at=os.clock(), stamp=os.date("%H:%M:%S"), message=msgStr, count=1})
            if #history > 50 then table.remove(history, 1) end
        end
        local isJoinLeave = (iconOrUserId ~= nil)
            or (msgStr:find("joined the server", 1, true) ~= nil)
            or (msgStr:find("left the server", 1, true) ~= nil)

        for _, item in ipairs(activeToasts) do
            if item.frame.Parent and item.message == msgStr and item.icon == iconOrUserId and item.color == toastColor then
                item.count = item.count + 1
                restartToast(item)
                return
            end
        end
        local limit = math.clamp(math.floor(toastContainer.AbsoluteSize.Y / 115), 1, 4)
        while #activeToasts >= limit do dismissToast(activeToasts[1], true) end

        local toast = Instance.new("Frame")
        toast.Size = UDim2.new(1, 0, 0, 0)
        toast.BackgroundColor3 = PALETTE.BgPanel
        toast.BackgroundTransparency = (S.UITransparencyMode == "See-Through") and 0.14 or 0.04
        toast.BorderSizePixel = 0
        toast.ClipsDescendants = true
        toast.Parent = toastContainer
        toast.Name = "Notification"
        toast.ZIndex = 3
        toast.LayoutOrder = activeToasts[#activeToasts] and activeToasts[#activeToasts].frame.LayoutOrder + 1 or 1
        local corner = Instance.new("UICorner"); corner.CornerRadius = UDim.new(0, 5); corner.Parent = toast
        local grad = Instance.new("UIGradient", toast)
        grad.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(195, 198, 215))
        grad.Rotation = 135
        local stroke = Instance.new("UIStroke"); stroke.Color = PALETTE.Border; stroke.Thickness = 1; stroke.Transparency = 1; stroke.Parent = toast

        if S.PanelCarbonBg ~= false and UI._attachCarbonBg then
            local cbg = UI._attachCarbonBg(toast, 1, 0.22, 0.45, 0)
            if cbg then cbg.ImageTransparency = 1; playTween(cbg, 0.2, {ImageTransparency = (S.UITransparencyMode == "See-Through") and 0.45 or 0.22}, Enum.EasingStyle.Quad) end
        end

        local accentRail = Instance.new("Frame")
        accentRail.Size = UDim2.new(0, 3, 1, -12)
        accentRail.Position = UDim2.new(0, 5, 0, 6)
        accentRail.BackgroundColor3 = toastColor
        accentRail.BorderSizePixel = 0
        accentRail.ZIndex = 3
        accentRail.Parent = toast
        Instance.new("UICorner", accentRail).CornerRadius = UDim.new(1, 0)

        local iconImg = nil
        if isJoinLeave then
            local hasUid = (type(iconOrUserId) == "number" and iconOrUserId > 0)
            local iconBadge = Instance.new("Frame")
            iconBadge.Size = UDim2.new(0, 26, 0, 26)
            iconBadge.Position = UDim2.new(0, 14, 0.5, -13)
            iconBadge.BackgroundColor3 = toastColor
            iconBadge.BackgroundTransparency = hasUid and 0.65 or 0.84
            iconBadge.BorderSizePixel = 0
            iconBadge.ZIndex = 3
            iconBadge.Parent = toast
            Instance.new("UICorner", iconBadge).CornerRadius = hasUid and UDim.new(1, 0) or UDim.new(0, 6)
            if hasUid then
                local bStroke = Instance.new("UIStroke", iconBadge)
                bStroke.Color = toastColor; bStroke.Thickness = 1.2
            end

            iconImg = Instance.new("ImageLabel")
            if hasUid then
                iconImg.Size = UDim2.new(1, -2, 1, -2)
                iconImg.Position = UDim2.new(0, 1, 0, 1)
                iconImg.Image = "rbxthumb://type=AvatarHeadShot&id=" .. tostring(iconOrUserId) .. "&w=100&h=100"
                iconImg.ImageColor3 = Color3.fromRGB(255, 255, 255)
                Instance.new("UICorner", iconImg).CornerRadius = UDim.new(1, 0)
            else
                iconImg.Size = UDim2.new(0, 14, 0, 14)
                iconImg.Position = UDim2.new(0.5, -7, 0.5, -7)
                iconImg.Image = (type(iconOrUserId) == "string" and iconOrUserId) or LUCIDE_ICONS.users or ""
                iconImg.ImageColor3 = toastColor
            end
            iconImg.BackgroundTransparency = 1
            iconImg.ScaleType = Enum.ScaleType.Fit
            iconImg.ImageTransparency = 1
            iconImg.ZIndex = 4
            iconImg.Parent = iconBadge
        end

        local lbl = Instance.new("TextLabel")
        lbl.Size = UDim2.new(1, isJoinLeave and -83 or -52, 1, -12)
        lbl.TextTruncate = Enum.TextTruncate.AtEnd
        lbl.Position = isJoinLeave and UDim2.new(0, 47, 0, 3) or UDim2.new(0, 15, 0, 3)
        lbl.BackgroundTransparency = 1; lbl.Font = Enum.Font.GothamMedium; lbl.TextSize = 11
        lbl.TextColor3 = Color3.fromRGB(246, 248, 255); lbl.Text = msgStr; lbl.RichText = true; lbl.TextSize = 11
        lbl.TextWrapped = true; lbl.TextXAlignment = Enum.TextXAlignment.Left; lbl.TextTransparency = 1; lbl.ZIndex = 3; lbl.Parent = toast

        local progressBg = Instance.new("Frame")
        progressBg.Size = UDim2.new(1, -12, 0, 2); progressBg.Position = UDim2.new(0, 6, 1, -4)
        progressBg.BackgroundColor3 = Color3.fromRGB(32, 34, 46); progressBg.BorderSizePixel = 0; progressBg.ZIndex = 3; progressBg.Parent = toast
        Instance.new("UICorner", progressBg).CornerRadius = UDim.new(1, 0)

        local progressBar = Instance.new("Frame")
        progressBar.Size = UDim2.new(1, 0, 1, 0)
        progressBar.BackgroundColor3 = toastColor; progressBar.BorderSizePixel = 0; progressBar.ZIndex = 4; progressBar.Parent = progressBg
        Instance.new("UICorner", progressBar).CornerRadius = UDim.new(1, 0)

        local close = Instance.new("TextButton")
        close.Name = "Dismiss"
        close.Size = UDim2.new(0, 34, 1, -6)
        close.Position = UDim2.new(1, -34, 0, 0)
        close.BackgroundTransparency = 1
        close.Text = "×"
        close.Font = Enum.Font.GothamMedium
        close.TextSize = 13
        close.TextColor3 = PALETTE.TextDim
        close.ZIndex = 5
        close.Parent = toast
        close.MouseEnter:Connect(function() playTween(close, 0.12, {TextColor3 = PALETTE.TextPrimary}) end)
        close.MouseLeave:Connect(function() playTween(close, 0.16, {TextColor3 = PALETTE.TextMuted}) end)
        playTween(lbl, 0.19, {TextTransparency = 0})
        if iconImg then playTween(iconImg, 0.18, {ImageTransparency = 0}) end
        playTween(stroke, 0.2, {Transparency = 0.58})
        local item = {
            message = msgStr, icon = iconOrUserId, color = toastColor, count = 1,
            frame = toast, label = lbl, stroke = stroke, progressBar = progressBar
        }
        table.insert(activeToasts, item)
        close.Activated:Connect(function() dismissToast(item) end)
        toast.MouseEnter:Connect(function()
            if Services.UserInputService.MouseEnabled then pauseToast(item) end
        end)
        toast.MouseLeave:Connect(function()
            if item.paused then resumeToast(item) end
        end)
        toast.Destroying:Connect(function() forgetToast(item) end)
        restartToast(item)
    end
end

VH.UINotifications = install
return install
