local VH = _G.WASOR
local State = VH.State
local playTween, cancelTween = VH.UIAnimations.play, VH.UIAnimations.cancel

local function install(UI, themeToggles, themeHeaders, themeLeftCornerFills, themeRightCornerFills, themeGradientsList)
    local PALETTE = UI.PALETTE

    UI.Design = { motion = playTween, settingsHeight = 560 }
    do
        local Design = UI.Design
        local roles = {
            windowBg = "BgWindow", headerBg = "BgTopBar", titleBg = "BgTopBar",
            panelBg = "BgPanel", sidebarBg = "BgSidebar", surfaceBg = "BgSurface",
            panelAlt = "BgSurface", listBg = "BgPanel", categoryBg = "BgElevated",
            cardBg = "BgElevated", cardHover = "BgHover", btnBg = "BgElevated",
            btnHover = "BgHover", insetBg = "BgSidebar", inputBg = "BgSidebar",
            tabInactive = "BgPanel", tabActive = "BgElevated", border = "Border",
            borderSubtle = "BorderSoft", text = "TextMain", textMuted = "TextMuted", textDim = "TextDim"
        }

        function Design.palette(theme)
            if not theme.isModern then return end
            for key, role in pairs(roles) do
                if theme[key] ~= nil then theme[key] = PALETTE[role] end
            end
        end

        function Design.header(header, window, bright)
            local line = Instance.new("Frame")
            line.Name = "WASORTrim"
            line.BorderSizePixel = 0
            line.Position = UDim2.new(0, 0, 1, -1)
            line.Size = UDim2.new(1, 0, 0, 1)
            line.ZIndex = header.ZIndex + 2
            line.BackgroundColor3 = Color3.new(1, 1, 1)
            line.Parent = header
            local gradient = Instance.new("UIGradient", line)
            gradient.Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0.85), NumberSequenceKeypoint.new(0.18, 0),
                NumberSequenceKeypoint.new(0.65, 0.35), NumberSequenceKeypoint.new(1, 1)
            })
            local function refresh()
                if not bright then
                    local accent = State.currentThemeColor or PALETTE.TextMuted
                    gradient.Color = ColorSequence.new(accent, State.currentThemeGradientColor or accent)
                end
            end
            refresh()
            if not bright then
                table.insert(themeToggles, refresh)
                line.Destroying:Connect(function()
                    local i = table.find(themeToggles, refresh)
                    if i then table.remove(themeToggles, i) end
                end)
            end
            local idle = bright and 0.85 or 0.54
            line.BackgroundTransparency = idle
            header.MouseEnter:Connect(function()
                playTween(line, 0.13, {BackgroundTransparency = bright and 0.45 or 0})
            end)
            header.MouseLeave:Connect(function()
                playTween(line, 0.22, {BackgroundTransparency = idle})
            end)
            local function reveal()
                if not window.Visible then return end
                cancelTween(gradient)
                gradient.Offset = Vector2.new(-1, 0)
                playTween(gradient, 0.42, {Offset = Vector2.zero}, Enum.EasingStyle.Quart)
            end
            window:GetPropertyChangedSignal("Visible"):Connect(reveal)
            reveal()
        end

        function Design.companion(window, header, theme, fit)
            if not theme.isModern then return end
            local rim = window:FindFirstChildOfClass("UIStroke")
            if rim then rim.Color = PALETTE.Border end
            local corner = window:FindFirstChildOfClass("UICorner")
            if corner then corner.CornerRadius = UDim.new(0, 5) end
            Design.header(header, window, false)
            local root = window.Parent
            if root:IsA("ScreenGui") then
                root:GetPropertyChangedSignal("Enabled"):Connect(function()
                    if root.Enabled then
                        local trim = header:FindFirstChild("WASORTrim")
                        if trim then
                            trim.BackgroundTransparency = 1
                            playTween(trim, 0.24, {BackgroundTransparency = 0.27})
                        end
                    end
                end)
            end
            if not fit or window:FindFirstChildOfClass("UIScale") then return end
            local scale = Instance.new("UIScale")
            scale.Name = "ViewportFit"
            scale.Parent = window
            local function resize()
                local viewport, size = root.AbsoluteSize, window.Size
                if viewport.X <= 24 or viewport.Y <= 24 then return end
                local w, h = size.X.Offset, math.max(size.Y.Offset, tonumber(fit) or 0)
                if w <= 0 or h <= 0 then return end
                local factor = math.min(1, (viewport.X - 24) / w, (viewport.Y - 24) / h)
                scale.Scale = factor
                local pos = window.Position
                local ax, ay = window.AnchorPoint.X * w * factor, window.AnchorPoint.Y * h * factor
                local left = math.clamp(pos.X.Scale * viewport.X + pos.X.Offset - ax, 12, math.max(12, viewport.X - w * factor - 12))
                local top = math.clamp(pos.Y.Scale * viewport.Y + pos.Y.Offset - ay, 12, math.max(12, viewport.Y - h * factor - 12))
                window.Position = UDim2.new(pos.X.Scale, left + ax - pos.X.Scale * viewport.X, pos.Y.Scale, top + ay - pos.Y.Scale * viewport.Y)
            end
            root:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
            window:GetPropertyChangedSignal("Size"):Connect(resize)
            resize()
        end

        function Design.tab(button, indicator, selected, theme)
            playTween(button, 0.16, {
                TextColor3 = selected and theme.text or theme.textMuted,
                BackgroundColor3 = selected and theme.tabActive or theme.tabInactive
            })
            indicator.Visible = true
            indicator.AnchorPoint = Vector2.new(0.5, 1)
            indicator.Position = UDim2.fromScale(0.5, 1)
            playTween(indicator, 0.2, {
                Size = UDim2.new(selected and 0.84 or 0, 0, 0, 2),
                BackgroundTransparency = selected and 0 or 1
            })
        end

        function Design.button(button, idle, hover)
            local over, focused, down = false, false, nil
            local function paint()
                local color = (over or focused) and hover or idle
                if down then color = color:Lerp(Color3.new(1, 1, 1), 0.16) end
                playTween(button, down and 0.07 or 0.16, {BackgroundColor3 = color})
            end
            button.MouseEnter:Connect(function() over = true; paint() end)
            button.MouseLeave:Connect(function() over = false; down = nil; paint() end)
            button.SelectionGained:Connect(function() focused = true; paint() end)
            button.SelectionLost:Connect(function() focused = false; paint() end)
            button.InputBegan:Connect(function(input)
                if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                    down = input
                    paint()
                end
            end)
            button.InputEnded:Connect(function(input)
                if input == down then down = nil; paint() end
            end)
        end

        function Design.search(wrap, box, icon, stroke)
            local clear = Instance.new("TextButton")
            clear.Name = "ClearSearch"
            clear.Size = UDim2.new(0, 20, 1, 0)
            clear.Position = UDim2.new(1, -20, 0, 0)
            clear.BackgroundTransparency = 1
            clear.Text = "×"
            clear.TextSize = 16
            clear.Font = Enum.Font.GothamMedium
            clear.TextColor3 = PALETTE.TextSecondary
            clear.ZIndex = box.ZIndex + 1
            clear.Visible = false
            clear.Parent = wrap
            local count = Instance.new("TextLabel")
            count.Name = "MatchCount"
            count.BackgroundTransparency = 1
            count.Size = UDim2.new(0, 26, 1, 0)
            count.Position = UDim2.new(1, -45, 0, 0)
            count.Text = ""
            count.TextSize = 10
            count.Font = Enum.Font.GothamBold
            count.ZIndex = box.ZIndex + 1
            count.Parent = wrap
            local function focus(on)
                playTween(stroke, 0.16, {Color = on and State.currentThemeColor or PALETTE.Border})
                playTween(icon, 0.16, {ImageColor3 = on and State.currentThemeColor or PALETTE.TextMuted})
                playTween(wrap, 0.16, {BackgroundColor3 = on and PALETTE.BgHover or PALETTE.BgElevated})
            end
            box.Focused:Connect(function() focus(true) end)
            box.FocusLost:Connect(function() focus(false) end)
            icon.Activated:Connect(function() box:CaptureFocus() end)
            clear.Activated:Connect(function() box.Text = "" end)
            return function(total)
                local active = box.Text ~= ""
                clear.Visible = active
                count.Text = active and tostring(total) or ""
                count.TextColor3 = total == 0 and Color3.fromRGB(255, 157, 138) or PALETTE.TextSecondary
                box.Size = UDim2.new(1, active and -67 or -24, 1, 0)
            end
        end
    end

    local function getGradientAngle(angleStr)
        if angleStr == "Horizontal (0°)" then return 0
        elseif angleStr == "Diagonal (45°)" then return 45
        elseif angleStr == "Vertical (90°)" then return 90
        elseif angleStr == "Reverse Diagonal (135°)" then return 135
        end
        return 0
    end

    UI.getGradientSequence = function(col1, col2, style)
        col1 = col1 or State.currentThemeColor
        col2 = col2 or State.currentThemeGradientColor or col1
        style = style or State.S.ThemeGradientStyle or "Linear Gradient"
        if style == "Solid Color" then
            return ColorSequence.new({ ColorSequenceKeypoint.new(0, col1), ColorSequenceKeypoint.new(1, col1) })
        elseif style == "Glow Accent" then
            return ColorSequence.new({ ColorSequenceKeypoint.new(0, col1), ColorSequenceKeypoint.new(0.5, col2), ColorSequenceKeypoint.new(1, col1) })
        elseif style == "Rainbow Animated" then
            local t = tick() * 0.2
            return ColorSequence.new({
                ColorSequenceKeypoint.new(0, Color3.fromHSV(t % 1, 0.85, 1)),
                ColorSequenceKeypoint.new(0.5, Color3.fromHSV((t + 0.33) % 1, 0.85, 1)),
                ColorSequenceKeypoint.new(1, Color3.fromHSV((t + 0.66) % 1, 0.85, 1))
            })
        else
            return ColorSequence.new({ ColorSequenceKeypoint.new(0, col1), ColorSequenceKeypoint.new(1, col2) })
        end
    end

    local function paintGradient(grad, angle, sequence)
        grad.Rotation = angle
        grad.Color = sequence
    end

    UI.updateSingleGradient = function(grad)
        if not grad or not grad.Parent then return end
        pcall(paintGradient, grad, getGradientAngle(State.S.ThemeGradientAngle), UI.getGradientSequence())
    end

    UI.updateAllGradients = function()
        local angle = getGradientAngle(State.S.ThemeGradientAngle)
        local sequence
        for i = #themeGradientsList, 1, -1 do
            local grad = themeGradientsList[i]
            if grad and grad.Parent then
                sequence = sequence or UI.getGradientSequence()
                pcall(paintGradient, grad, angle, sequence)
            else
                table.remove(themeGradientsList, i)
            end
        end
    end

    local function addHeaderGradient(obj)
        if not obj then return end
        local grad = obj:FindFirstChildOfClass("UIGradient")
        if not grad then grad = Instance.new("UIGradient"); grad.Parent = obj end
        if not table.find(themeGradientsList, grad) then table.insert(themeGradientsList, grad) end
        UI.updateSingleGradient(grad)
        return grad
    end
    UI.addHeaderGradient = addHeaderGradient

    UI.registerThemeHeader = function(headerObj, fillL, fillR)
        if headerObj and not table.find(themeHeaders, headerObj) then
            table.insert(themeHeaders, headerObj)
            addHeaderGradient(headerObj)
        end
        if fillL and not table.find(themeLeftCornerFills, fillL) then
            table.insert(themeLeftCornerFills, fillL)
        end
        if fillR and not table.find(themeRightCornerFills, fillR) then
            table.insert(themeRightCornerFills, fillR)
        end
    end

    UI.parseHexColor = function(hexStr)
        if not hexStr or typeof(hexStr) ~= "string" then return nil end
        hexStr = hexStr:gsub("#", ""):gsub("%s+", "")
        if #hexStr == 6 then
            local r = tonumber(hexStr:sub(1, 2), 16)
            local g = tonumber(hexStr:sub(3, 4), 16)
            local b = tonumber(hexStr:sub(5, 6), 16)
            if r and g and b then return Color3.fromRGB(r, g, b) end
        end
        local ok, col = pcall(function() return Color3.fromHex(hexStr) end)
        if ok and col then return col end
        return nil
    end
end

VH.UITheme = install
return install
