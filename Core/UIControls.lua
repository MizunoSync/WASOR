local VH = _G.WASOR
local State, Services = VH.State, VH.Services
local playTween = VH.UIAnimations.play

local function install(UI, context)
    local PALETTE = UI.PALETTE
    local registerTransparencyTarget, isClassicOpaque = UI.registerTransparencyTarget, UI.isClassicOpaque
    local bindTr, styleCardRow = context.bindTr, context.styleCardRow
    local isMobileDevice, getAncestorUIScale = context.isMobileDevice, context.getAncestorUIScale
    local themeFills, themeToggles = context.themeFills, context.themeToggles

    local function formatVal(val)
        if type(val) == "number" then
            local str = string.format("%.2f", val):gsub("%.00$", "")
            if str:find("%.") then str = str:gsub("0+$", "") end
            return str
        end
        return tostring(val)
    end

    UI.addToggleOption = function(parent, name, defaultVal, callback)
        local isCard = (parent and parent:GetAttribute("UseCardSurface") == true)
        local row = Instance.new("Frame")
        styleCardRow(row, parent, isCard and 30 or 20)

        local label = Instance.new("TextLabel")
        label.Size = UDim2.new(1, -46, 1, 0)
        label.Position = UDim2.new(0, isCard and 10 or 4, 0, 0)
        label.BackgroundTransparency = 1
        label.Font = Enum.Font.GothamMedium
        label.TextSize = isCard and 11 or 10
        label.TextColor3 = PALETTE.TextMain
        label.TextXAlignment = Enum.TextXAlignment.Left
        label.TextTruncate = Enum.TextTruncate.AtEnd
        bindTr(label, "Text", name)
        label.Parent = row

        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(0, 30, 0, 16)
        btn.Position = UDim2.new(1, isCard and -38 or -34, 0.5, -8)
        btn.BackgroundColor3 = defaultVal and State.currentThemeColor or Color3.fromRGB(48, 50, 62)
        btn.BorderSizePixel = 0
        btn.AutoButtonColor = false
        btn.Text = ""
        btn.Parent = row
        local btnCorner = Instance.new("UICorner"); btnCorner.CornerRadius = UDim.new(1, 0); btnCorner.Parent = btn
        local btnStroke = Instance.new("UIStroke"); btnStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border; btnStroke.Thickness = 1; btnStroke.Color = defaultVal and State.currentThemeColor or Color3.fromRGB(70, 74, 92); btnStroke.Parent = btn

        local knob = Instance.new("Frame")
        knob.Size = UDim2.new(0, 12, 0, 12)
        knob.Position = defaultVal and UDim2.new(1, -14, 0.5, -6) or UDim2.new(0, 2, 0.5, -6)
        knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
        knob.BorderSizePixel = 0
        knob.Parent = btn
        local knobCorner = Instance.new("UICorner"); knobCorner.CornerRadius = UDim.new(1, 0); knobCorner.Parent = knob

        local active = defaultVal
        local function updateToggle(animate)
            local targetPos = active and UDim2.new(1, -14, 0.5, -6) or UDim2.new(0, 2, 0.5, -6)
            local targetCol = active and State.currentThemeColor or Color3.fromRGB(48, 50, 62)
            local targetStrokeCol = active and State.currentThemeColor or Color3.fromRGB(70, 74, 92)
            if animate then
                playTween(knob, 0.16, {Position = targetPos}, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
                playTween(btn, 0.16, {BackgroundColor3 = targetCol}, Enum.EasingStyle.Quad)
                playTween(btnStroke, 0.16, {Color = targetStrokeCol}, Enum.EasingStyle.Quad)
            else
                knob.Position = targetPos; btn.BackgroundColor3 = targetCol; btnStroke.Color = targetStrokeCol
            end
        end
        local function repaint() updateToggle(false) end
        table.insert(themeToggles, repaint)
        btn.Destroying:Connect(function()
            local index = table.find(themeToggles, repaint)
            if index then table.remove(themeToggles, index) end
        end)

        label.Size = UDim2.new(1, isCard and -56 or -44, 1, 0)
        local hit = Instance.new("TextButton")
        hit.Name = "ToggleHitArea"
        hit.BackgroundTransparency = 1
        hit.Text = ""
        hit.Size = UDim2.fromScale(1, 1)
        hit.ZIndex = btn.ZIndex + 1
        hit.Parent = row
        btn.Selectable = false
        hit.Activated:Connect(function()
            active = not active
            UI.playSound(active and "toggle_on" or "toggle_off")
            updateToggle(true)
            callback(active)
        end)
        return { Row = row, Set = function(val) active = val; updateToggle(false) end }
    end

    UI.bindPointer = function(handle, service, begin, move, finish)
        local owner, motion, release, blur
        local function stop(cancelled)
            if not owner then return end
            owner = nil
            motion:Disconnect()
            release:Disconnect()
            blur:Disconnect()
            if finish then finish(cancelled) end
        end
        handle.Destroying:Connect(function() stop(true) end)
        handle.InputBegan:Connect(function(input)
            local mouse = input.UserInputType == Enum.UserInputType.MouseButton1
            if owner or (not mouse and input.UserInputType ~= Enum.UserInputType.Touch) then return end
            owner = input
            local origin = input.Position
            motion = service.InputChanged:Connect(function(nextInput)
                if owner ~= input then return end
                if (mouse and nextInput.UserInputType == Enum.UserInputType.MouseMovement)
                    or (not mouse and nextInput == input) then
                    move(nextInput, nextInput.Position - origin)
                end
            end)
            release = service.InputEnded:Connect(function(ended)
                if owner == input and (ended == input or (mouse and ended.UserInputType == input.UserInputType)) then
                    stop(ended.UserInputState == Enum.UserInputState.Cancel)
                end
            end)
            blur = service.WindowFocusReleased:Connect(function() stop(true) end)
            begin(input)
        end)
        return stop
    end

    -- Floating ScreenGui tools use screen-space deltas and one active pointer.
    UI.bindOverlayDrag = function(win, handle)
        local start
        UI.bindPointer(handle, Services.UserInputService, function()
            start = win.Position
        end, function(_, delta)
            if not win.Visible then return end
            win.Position = UDim2.new(start.X.Scale, start.X.Offset + delta.X, start.Y.Scale, start.Y.Offset + delta.Y)
            UI.clampFrameToViewport(win, false, 1, 12)
        end, function(cancelled)
            if win.Parent and win.Visible then UI.clampFrameToViewport(win, not cancelled, 1, 0) end
        end)
    end

    UI.addSliderOption = function(parent, name, min, max, defaultVal, callback, defaultDotVal)
        local isCard = (parent and parent:GetAttribute("UseCardSurface") == true)
        local row = Instance.new("Frame")
        styleCardRow(row, parent, isCard and 38 or 28)

        local padX = isCard and 10 or 4
        local label = Instance.new("TextLabel")
        label.Size = UDim2.new(0.7, -padX, 0, 14)
        label.Position = UDim2.new(0, padX, 0, isCard and 4 or 1)
        label.BackgroundTransparency = 1
        label.Font = Enum.Font.GothamMedium
        label.TextSize = isCard and 11 or 10
        label.TextColor3 = PALETTE.TextMain
        label.TextXAlignment = Enum.TextXAlignment.Left
        label.TextTruncate = Enum.TextTruncate.AtEnd
        bindTr(label, "Text", name)
        label.Parent = row

        local valLabel = Instance.new("TextLabel")
        valLabel.Size = UDim2.new(0.3, -padX, 0, 14)
        valLabel.Position = UDim2.new(0.7, 0, 0, isCard and 4 or 1)
        valLabel.BackgroundTransparency = 1
        valLabel.Font = Enum.Font.GothamBold
        valLabel.TextSize = isCard and 11 or 10
        valLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
        valLabel.TextXAlignment = Enum.TextXAlignment.Right
        valLabel.Text = formatVal(defaultVal)
        valLabel.Parent = row

        local slideBg = Instance.new("Frame")
        slideBg.Size = UDim2.new(1, -(padX * 2), 0, 6)
        slideBg.Position = UDim2.new(0, padX, 0, isCard and 24 or 18)
        slideBg.BackgroundColor3 = Color3.fromRGB(45, 48, 62)
        slideBg.BorderSizePixel = 0
        slideBg.Parent = row
        local bgCorner = Instance.new("UICorner"); bgCorner.CornerRadius = UDim.new(1, 0); bgCorner.Parent = slideBg

        local startPct = math.clamp((defaultVal - min) / math.max(1e-6, (max - min)), 0, 1)
        local slideFill = Instance.new("Frame")
        slideFill.Size = UDim2.new(startPct, 0, 1, 0)
        slideFill.BackgroundColor3 = State.currentThemeColor
        slideFill.BorderSizePixel = 0
        slideFill.Parent = slideBg
        table.insert(themeFills, slideFill)
        slideFill.Destroying:Connect(function()
            local index = table.find(themeFills, slideFill)
            if index then table.remove(themeFills, index) end
        end)
        local fillCorner = Instance.new("UICorner"); fillCorner.CornerRadius = UDim.new(1, 0); fillCorner.Parent = slideFill

        local slideKnob = Instance.new("Frame")
        slideKnob.Size = UDim2.new(0, 11, 0, 11)
        slideKnob.AnchorPoint = Vector2.new(0.5, 0.5)
        slideKnob.Position = UDim2.fromScale(1, 0.5)
        slideKnob.BackgroundColor3 = Color3.fromRGB(250, 250, 255)
        slideKnob.BorderSizePixel = 0
        slideKnob.Parent = slideFill
        local knobCorner = Instance.new("UICorner"); knobCorner.CornerRadius = UDim.new(1, 0); knobCorner.Parent = slideKnob

        local dotMarker = nil
        if defaultDotVal and defaultDotVal >= min and defaultDotVal <= max then
            local dotPct = math.clamp((defaultDotVal - min) / math.max(1e-6, (max - min)), 0, 1)
            dotMarker = Instance.new("Frame")
            dotMarker.Name = "DefaultDotMarker"
            dotMarker.Size = UDim2.new(0, 7, 0, 7)
            dotMarker.AnchorPoint = Vector2.new(0.5, 0.5)
            dotMarker.Position = UDim2.new(dotPct, 0, 0.5, 0)
            dotMarker.BackgroundColor3 = Color3.fromRGB(255, 215, 0)
            dotMarker.BorderSizePixel = 0
            dotMarker.ZIndex = 4
            dotMarker.Parent = slideBg
            local dotCorner = Instance.new("UICorner"); dotCorner.CornerRadius = UDim.new(1, 0); dotCorner.Parent = dotMarker
        end

        local slideBtn = Instance.new("TextButton")
        slideBtn.Size = UDim2.new(1, 0, 1, 10)
        slideBtn.Position = UDim2.new(0, 0, 0, -5)
        slideBtn.BackgroundTransparency = 1
        slideBtn.Text = ""
        slideBtn.Parent = slideBg

        local lastVal = defaultVal
        local function updateSlider(input)
            local width = slideBg.AbsoluteSize.X
            if width <= 0 then return end
            local pct = math.clamp((input.Position.X - slideBg.AbsolutePosition.X) / width, 0, 1)
            local val = math.clamp(math.floor(min + (max - min) * pct + 0.5), min, max)
            slideFill.Size = UDim2.fromScale((val - min) / math.max(1e-6, max - min), 1)
            if val ~= lastVal then
                lastVal = val
                valLabel.Text = formatVal(val)
                callback(val)
            end
        end

        UI.bindPointer(slideBtn, Services.UserInputService, function(input)
            UI.playSound("click")
            playTween(slideKnob, 0.11, {Size = UDim2.fromOffset(15, 15)})
            playTween(valLabel, 0.11, {TextColor3 = State.currentThemeColor})
            updateSlider(input)
        end, updateSlider, function()
            if not row.Parent then return end
            playTween(slideKnob, 0.16, {Size = UDim2.fromOffset(11, 11)})
            playTween(valLabel, 0.16, {TextColor3 = Color3.new(1, 1, 1)})
        end)

        return {
            Row = row,
            Set = function(val)
                local pct = math.clamp((val - min) / math.max(1e-6, (max - min)), 0, 1)
                slideFill.Size = UDim2.new(pct, 0, 1, 0)
                valLabel.Text = formatVal(val)
                lastVal = val
            end,
            SetDefaultDot = function(dotVal)
                if not dotVal or dotVal < min or dotVal > max then
                    if dotMarker then dotMarker:Destroy(); dotMarker = nil end
                else
                    local dotPct = math.clamp((dotVal - min) / math.max(1e-6, (max - min)), 0, 1)
                    if not dotMarker then
                        dotMarker = Instance.new("Frame"); dotMarker.Name = "DefaultDotMarker"; dotMarker.Size = UDim2.new(0, 7, 0, 7)
                        dotMarker.AnchorPoint = Vector2.new(0.5, 0.5); dotMarker.BackgroundColor3 = Color3.fromRGB(255, 215, 0)
                        dotMarker.BorderSizePixel = 0; dotMarker.ZIndex = 4; dotMarker.Parent = slideBg
                        local dotCorner = Instance.new("UICorner"); dotCorner.CornerRadius = UDim.new(1, 0); dotCorner.Parent = dotMarker
                    end
                    dotMarker.Position = UDim2.new(dotPct, 0, 0.5, 0)
                end
            end
        }
    end

    function UI.capturePanel(panel)
        panel.Active = true
        local surface = Instance.new("TextButton")
        surface.Name = "InputSurface"
        surface.Text = ""
        surface.Size = UDim2.fromScale(1,1)
        surface.BackgroundTransparency = 1
        surface.AutoButtonColor = false
        surface.Active = true
        surface.Selectable = false
        surface.ZIndex = 0
        surface.Parent = panel
        return surface
    end

    function UI.popupShield(parent, z, dismiss)
        local shield = Instance.new("TextButton")
        shield.Name = "PopupDismiss"
        shield.Text = ""
        shield.Active = true
        shield.Selectable = false
        shield.AutoButtonColor = false
        shield.BackgroundTransparency = 1
        shield.Size = UDim2.fromScale(1,1)
        shield.ZIndex = z
        shield.Parent = parent
        shield.Activated:Connect(dismiss)
        shield.MouseButton2Click:Connect(dismiss)
        return shield
    end

    do
    local spareMenu
    function UI.clearDropdownCache()
        if spareMenu then
            spareMenu.popup:Destroy()
            spareMenu = nil
        end
    end

    local function takeMenu()
        if spareMenu then
            local menu = spareMenu
            spareMenu = nil
            return menu
        end
        local popup = Instance.new("ScrollingFrame")
        popup.Name = "DropdownOptions"
        Instance.new("UICorner", popup).CornerRadius = UDim.new(0, 5)
        local stroke = Instance.new("UIStroke", popup)
        stroke.Thickness = 1
        return {popup=popup, stroke=stroke, items={}}
    end

    local function optionAt(menu, i)
        local item = menu.items[i]
        if item then return item end
        local btn = Instance.new("TextButton")
        item = {button=btn}
        menu.items[i] = item
        btn.TextXAlignment = Enum.TextXAlignment.Center
        Instance.new("UICorner",btn).CornerRadius = UDim.new(0,3)
        btn.BorderSizePixel = 0
        btn.AutoButtonColor = false
        btn.Font = Enum.Font.GothamMedium
        btn.TextSize = 10
        btn.TextTruncate = Enum.TextTruncate.AtEnd
        btn.MouseEnter:Connect(function()
            btn.BackgroundColor3 = PALETTE.BgHover
            btn.TextColor3 = Color3.fromRGB(255,255,255)
        end)
        btn.MouseLeave:Connect(function()
            btn.BackgroundColor3 = item.surface
            btn.TextColor3 = PALETTE.TextMain
        end)
        btn.Activated:Connect(function()
            if menu.choose and btn.Visible then menu.choose(i, item.value) end
        end)
        btn.Parent = menu.popup
        return item
    end

    UI.addDropdownOption = function(parent, name, optionsList, defaultValIndex, callback)
        local isCard = (parent and parent:GetAttribute("UseCardSurface") == true)
        local baseH = isCard and 44 or 34
        local padX = isCard and 10 or 4
        local row = Instance.new("Frame")
        styleCardRow(row, parent, baseH)

        local label = Instance.new("TextLabel")
        label.Size = UDim2.new(1, -(padX * 2), 0, 14)
        label.Position = UDim2.new(0, padX, 0, isCard and 4 or 1)
        label.BackgroundTransparency = 1
        label.Font = Enum.Font.GothamMedium
        label.TextSize = isCard and 11 or 10
        label.TextColor3 = PALETTE.TextMain
        label.TextXAlignment = Enum.TextXAlignment.Left
        label.TextTruncate = Enum.TextTruncate.AtEnd
        bindTr(label, "Text", name)
        label.Parent = row

        local buttonY, buttonH = isCard and 20 or 16, isCard and 20 or 16
        local dropBtn = Instance.new("TextButton")
        dropBtn.Size = UDim2.new(1, -(padX * 2), 0, buttonH)
        dropBtn.Position = UDim2.new(0, padX, 0, buttonY)
        dropBtn.BackgroundColor3 = PALETTE.BgElevated
        dropBtn.BorderSizePixel = 0
        dropBtn.AutoButtonColor = false
        dropBtn.Font = Enum.Font.GothamBold
        dropBtn.TextSize = 10
        dropBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
        dropBtn.TextTruncate = Enum.TextTruncate.AtEnd
        dropBtn.Text = optionsList[defaultValIndex] or "(none)"
        dropBtn.Parent = row
        local dropCorner = Instance.new("UICorner"); dropCorner.CornerRadius = UDim.new(0, 5); dropCorner.Parent = dropBtn
        local stroke = Instance.new("UIStroke"); stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border; stroke.Color = PALETTE.Border; stroke.Thickness = 1; stroke.Transparency = 0.35; stroke.Parent = dropBtn

        local arrow = Instance.new("TextLabel")
        arrow.Size = UDim2.new(0, 16, 1, 0); arrow.Position = UDim2.new(1, -18, 0, 0)
        arrow.BackgroundTransparency = 1; arrow.Font = Enum.Font.GothamBold; arrow.TextSize = 9
        arrow.TextColor3 = PALETTE.TextMuted; arrow.Text = "v"; arrow.Parent = dropBtn

        dropBtn.MouseEnter:Connect(function() playTween(dropBtn, 0.12, {BackgroundColor3 = PALETTE.BgHover}, Enum.EasingStyle.Quad) end)
        dropBtn.MouseLeave:Connect(function() playTween(dropBtn, 0.12, {BackgroundColor3 = PALETTE.BgElevated}, Enum.EasingStyle.Quad) end)

        local open = false
        local menu
        local watches = {}
        local function dispose(recycle)
            for _, conn in ipairs(watches) do conn:Disconnect() end
            table.clear(watches)
            if not menu then return end
            menu.choose = nil
            if recycle and not spareMenu and #menu.items <= 32 then
                menu.popup.Parent = nil
                spareMenu = menu
            else
                menu.popup:Destroy()
            end
            menu = nil
        end
        dropBtn.Destroying:Connect(function() dispose(false) end)
        local function toggleDropdown()
            open = not open
            playTween(arrow, 0.16, {
                Rotation = open and 180 or 0,
                TextColor3 = open and State.currentThemeColor or PALETTE.TextMuted
            })
            playTween(stroke, 0.16, {Transparency = open and 0 or 0.35})
            if open then
                local itemH = isMobileDevice() and 34 or (isCard and 24 or 21)
                local visible = math.clamp(#optionsList,1,6)
                local inset = 5
                local listH = visible * itemH + 2*inset
                local listTop = buttonY + buttonH + 5
                menu = takeMenu()
                local popup = menu.popup
                menu.stroke.Color = PALETTE.Border
                local function choose(i, opt)
                    UI.playSound("click")
                    dropBtn.Text = opt
                    toggleDropdown()
                    callback(i, opt)
                end
                menu.choose = choose
                popup.CanvasPosition = Vector2.new(0,0)
                popup.Active = true
                popup.BackgroundColor3 = PALETTE.BgPanel
                popup.BackgroundTransparency = isClassicOpaque() and 0.02 or 0.16
                popup.BorderSizePixel = 0
                popup.ClipsDescendants = true
                popup.Position = UDim2.fromOffset(padX,listTop)
                popup.Size = UDim2.new(1,-2*padX,0,listH)
                popup.ScrollingDirection = Enum.ScrollingDirection.Y
                popup.ScrollBarImageColor3 = State.currentThemeColor or PALETTE.TextMuted
                popup.VerticalScrollBarInset = Enum.ScrollBarInset.None
                popup.CanvasSize = UDim2.fromOffset(0,#optionsList*itemH + 2*inset)
                popup.ScrollingEnabled = #optionsList > visible
                popup.ScrollBarThickness = popup.ScrollingEnabled and 3 or 0
                row.Size = UDim2.new(1,0,0,listTop+listH+6)
                popup.Parent = row

                local screenGui = UI.GetScreenGui()
                local ancestor = row
                local scroll
                while ancestor and ancestor ~= screenGui do
                    if ancestor:IsA("GuiObject") then
                        local watched = ancestor
                        if not scroll and watched:IsA("ScrollingFrame") then scroll = watched end
                        table.insert(watches,watched:GetPropertyChangedSignal("Visible"):Connect(function()
                            if not watched.Visible and menu and menu.choose == choose then toggleDropdown() end
                        end))
                    end
                    ancestor = ancestor.Parent
                end
                if scroll then
                    task.defer(function()
                        task.wait()
                        if not menu or menu.choose ~= choose or not row.Parent or not scroll.Parent then return end
                        local scale = getAncestorUIScale(scroll)
                        local top = (row.AbsolutePosition.Y-scroll.AbsolutePosition.Y)/scale
                        local bottom = top + row.Size.Y.Offset
                        local overflow = bottom - scroll.AbsoluteWindowSize.Y/scale + 4
                        local shift = math.min(top-4, math.max(0,overflow))
                        if shift > 0 then
                            scroll.CanvasPosition += Vector2.new(0,math.ceil(shift))
                        end
                    end)
                end
                local normal = PALETTE.BgPanel
                local highlight = normal:Lerp(State.currentThemeColor, 0.18)
                local transparency = isClassicOpaque() and 0.02 or 0.12
                for i, opt in ipairs(optionsList) do
                    local item = optionAt(menu, i)
                    local btn = item.button
                    item.value = opt
                    item.surface = opt == dropBtn.Text and highlight or normal
                    btn.Position = UDim2.fromOffset(inset, inset + (i-1)*itemH)
                    btn.Size = UDim2.new(1, -2*inset, 0, itemH)
                    btn.BackgroundColor3 = item.surface
                    btn.BackgroundTransparency = transparency
                    btn.TextColor3 = PALETTE.TextMain
                    btn.Text = opt
                    btn.Visible = true
                end
                for i = #optionsList + 1, #menu.items do
                    local item = menu.items[i]
                    item.value = nil
                    item.button.Visible = false
                    item.button.Text = ""
                end
            else
                dispose(true)
                row.Size = UDim2.new(1,0,0,baseH)
            end
        end
        dropBtn.Activated:Connect(function()
            UI.playSound("click")
            toggleDropdown()
        end)
        return {
            Row = row,
            Set = function(valText) dropBtn.Text = valText end,
            SetOptions = function(newList)
                optionsList = newList
                if open then toggleDropdown(); toggleDropdown() end
            end
        }
    end

    end

    UI.addTextboxOption = function(parent, name, placeholder, callback, initialText)
        local isCard = (parent and parent:GetAttribute("UseCardSurface") == true)
        local padX = isCard and 10 or 4
        local row = Instance.new("Frame")
        styleCardRow(row, parent, isCard and 42 or 32)

        local label = Instance.new("TextLabel")
        label.Size = UDim2.new(1, -(padX * 2), 0, 14)
        label.Position = UDim2.new(0, padX, 0, isCard and 3 or 1)
        label.BackgroundTransparency = 1
        label.Font = Enum.Font.GothamMedium
        label.TextSize = isCard and 11 or 10
        label.TextColor3 = PALETTE.TextMain
        label.TextXAlignment = Enum.TextXAlignment.Left
        label.TextTruncate = Enum.TextTruncate.AtEnd
        bindTr(label, "Text", name)
        label.Parent = row

        local box = Instance.new("TextBox")
        box:SetAttribute("WASOR_InputField", true)
        box.Size = UDim2.new(1, -(padX * 2), 0, isCard and 19 or 15)
        box.Position = UDim2.new(0, padX, 0, isCard and 19 or 15)
        box.BackgroundColor3 = Color3.fromRGB(20, 22, 32)
        box.BorderSizePixel = 0
        box.Font = Enum.Font.Gotham
        box.TextSize = 10
        box.TextColor3 = Color3.fromRGB(255, 255, 255)
        box.PlaceholderColor3 = Color3.fromRGB(152, 160, 184)
        bindTr(box, "PlaceholderText", placeholder)
        box.Text = initialText or ""
        box.ClearTextOnFocus = false
        box.Parent = row
        local boxCorner = Instance.new("UICorner"); boxCorner.CornerRadius = UDim.new(0, 4); boxCorner.Parent = box
        local stroke = Instance.new("UIStroke"); stroke.Color = Color3.fromRGB(76, 82, 108); stroke.Thickness = 1; stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border; stroke.Parent = box
        local boxPad = Instance.new("UIPadding"); boxPad.PaddingLeft = UDim.new(0, 6); boxPad.PaddingRight = UDim.new(0, 6); boxPad.Parent = box

        local function resolveOwningModuleName()
            local cur = row
            while cur do
                if cur:IsA("Frame") and cur.Name:sub(1, 4) == "Mod_" then
                    return cur.Name:sub(5)
                end
                cur = cur.Parent
            end
            return nil
        end

        box.Focused:Connect(function() playTween(stroke, 0.14, {Color = State.currentThemeColor}, Enum.EasingStyle.Quad) end)
        box:GetPropertyChangedSignal("Text"):Connect(function()
            if box.Text ~= "" then
                local mName = resolveOwningModuleName()
                if mName then
                    State.mobileFieldConfigured = State.mobileFieldConfigured or {}
                    State.mobileFieldConfigured[mName] = true
                end
            end
        end)
        box.FocusLost:Connect(function()
            local mName = resolveOwningModuleName()
            if mName then
                State.mobileFieldConfigured = State.mobileFieldConfigured or {}
                State.mobileFieldConfigured[mName] = true
            end
            pcall(callback, box.Text)
            playTween(stroke, 0.14, {Color = Color3.fromRGB(46, 204, 113)}, Enum.EasingStyle.Quad)
            task.delay(0.65, function()
                if stroke and stroke.Parent and not box:IsFocused() then
                    playTween(stroke, 0.18, {Color = Color3.fromRGB(76, 82, 108)}, Enum.EasingStyle.Quad)
                end
            end)
        end)
        return { Box = box, Set = function(valText) box.Text = valText end }
    end

    UI.addButtonOption = function(parent, name, callback)
        local isCard = (parent and parent:GetAttribute("UseCardSurface") == true)
        local padX = isCard and 0 or 4
        local touch = isMobileDevice()
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, touch and 38 or isCard and 28 or 22)
        row.BackgroundTransparency = 1
        row.Parent = parent

        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(1, -(padX * 2), 0, touch and 34 or isCard and 26 or 19)
        btn.Position = UDim2.new(0, padX, 0.5, touch and -17 or isCard and -13 or -9)
        btn.BackgroundColor3 = Color3.fromRGB(30, 33, 45)
        registerTransparencyTarget(btn, 0.18, 0.36)
        btn.BorderSizePixel = 0
        btn.AutoButtonColor = false
        btn.Font = Enum.Font.GothamBold
        btn.TextSize = isCard and 11 or 10
        btn.TextColor3 = Color3.fromRGB(248, 249, 255)
        bindTr(btn, "Text", name)
        btn.Parent = row
        local btnGrad = Instance.new("UIGradient")
        btnGrad.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
            ColorSequenceKeypoint.new(0.55, Color3.fromRGB(210, 214, 228)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(165, 170, 188))
        })
        btnGrad.Rotation = 90
        btnGrad.Parent = btn
        local btnCorner = Instance.new("UICorner"); btnCorner.CornerRadius = UDim.new(0, 5); btnCorner.Parent = btn
        local btnStroke = Instance.new("UIStroke"); btnStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border; btnStroke.Color = PALETTE.Border; btnStroke.Thickness = 1; btnStroke.Transparency = 0.48; btnStroke.Parent = btn

        UI.Design.button(btn, btn.BackgroundColor3, Color3.fromRGB(44, 48, 66))
        local function rim(active)
            playTween(btnStroke, 0.12, {Transparency = active and 0.1 or 0.48})
        end
        btn.MouseEnter:Connect(function() rim(true) end)
        btn.MouseLeave:Connect(function() rim(false) end)
        btn.SelectionGained:Connect(function() rim(true) end)
        btn.SelectionLost:Connect(function() rim(false) end)
        btn.Activated:Connect(function()
            UI.playSound("click")
            callback()
        end)
        return { Row = row, Button = btn, SetText = function(str) bindTr(btn, "Text", str) end }
    end

    UI.addSectionHeader = function(parent, title)
        local row = Instance.new("Frame"); row.Size = UDim2.new(1, 0, 0, 22); row.BackgroundTransparency = 1; row.Parent = parent
        row.Size = UDim2.new(1, 0, 0, 28)
        local text = Instance.new("TextLabel")
        text.Size = UDim2.new(1, -12, 1, 0)
        text.Position = UDim2.fromOffset(6, 0)
        text.BackgroundTransparency = 1
        text.Font = Enum.Font.GothamBold
        text.TextSize = 12
        text.TextTruncate = Enum.TextTruncate.AtEnd
        text.TextColor3 = PALETTE.TextPrimary
        text.TextXAlignment = Enum.TextXAlignment.Left
        bindTr(text, "Text", title)
        text.Parent = row
    end

    UI.addInfoRowOption = function(parent, name, initialValue)
        local isCard = (parent and parent:GetAttribute("UseCardSurface") == true)
        local padX = isCard and 10 or 4
        local row = Instance.new("Frame")
        styleCardRow(row, parent, isCard and 26 or 17)

        local label = Instance.new("TextLabel")
        label.Size = UDim2.new(0.55, -padX, 1, 0); label.Position = UDim2.new(0, padX, 0, 0)
        label.BackgroundTransparency = 1; label.Font = Enum.Font.GothamMedium; label.TextSize = isCard and 11 or 10
        label.TextColor3 = PALETTE.TextMuted; label.TextXAlignment = Enum.TextXAlignment.Left; bindTr(label, "Text", name); label.Parent = row

        local valLabel = Instance.new("TextLabel")
        valLabel.Size = UDim2.new(0.45, -padX, 1, 0); valLabel.Position = UDim2.new(0.55, 0, 0, 0)
        valLabel.BackgroundTransparency = 1; valLabel.Font = Enum.Font.GothamBold; valLabel.TextSize = isCard and 11 or 10
        valLabel.TextColor3 = Color3.fromRGB(255, 255, 255); valLabel.TextXAlignment = Enum.TextXAlignment.Right
        valLabel.Text = initialValue; valLabel.Parent = row
        return { Label = valLabel, SetValue = function(_, val) valLabel.Text = tostring(val) end, SetColor = function(_, color) valLabel.TextColor3 = color end }
    end

    UI.addCustomFrameOption = function(parent, height)
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, height); row.BackgroundColor3 = PALETTE.BgSurface; row.BackgroundTransparency = 1
        row.BorderSizePixel = 0; row.Parent = parent
        return row
    end
end

VH.UIControls = install
return install
