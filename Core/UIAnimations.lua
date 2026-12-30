local VH = _G.WASOR
local State, Services = VH.State, VH.Services
local activeTweens = {}

local function cancelTween(obj)
    if not obj then return end
    local current = activeTweens[obj]
    if not current then return end
    activeTweens[obj] = nil
    current.removed:Disconnect()
    current.completed:Disconnect()
    pcall(function() current.tween:Cancel() end)
end

local function playTween(obj, duration, props, style, dir)
    if not obj or not obj.Parent then return nil end
    cancelTween(obj)
    if State.S and State.S.UIAnimations == false or not Services.TweenService then
        for k, v in pairs(props) do
            pcall(function() obj[k] = v end)
        end
        return nil
    end
    local info = TweenInfo.new(
        duration or 0.22,
        style or Enum.EasingStyle.Quint,
        dir or Enum.EasingDirection.Out
    )
    local tw = Services.TweenService:Create(obj, info, props)
    local current = {tween = tw}
    activeTweens[obj] = current
    current.removed = obj.Destroying:Connect(function()
        if activeTweens[obj] == current then cancelTween(obj) end
    end)
    current.completed = tw.Completed:Once(function()
        if activeTweens[obj] ~= current then return end
        activeTweens[obj] = nil
        current.removed:Disconnect()
    end)
    local ok, err = pcall(function() tw:Play() end)
    if not ok then
        if activeTweens[obj] == current then cancelTween(obj) end
        error(err, 0)
    end
    return tw
end

local animation = {cancel = cancelTween, play = playTween}

function animation.isPlaying(target)
    return activeTweens[target] ~= nil
end

function animation.clear()
    for target in pairs(activeTweens) do cancelTween(target) end
end

VH.UIAnimations = animation
return animation
