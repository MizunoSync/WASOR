local VH = _G.WASOR
local Services = VH.Services
local State = VH.State
local S = State.S
local Utils = VH.Utils
local UI = VH.UI

local Mouse = Services.Mouse
local PathfindingService = Services.PathfindingService

local getHRP = Utils.getHRP
local getHum = Utils.getHum
local registerModule = UI.registerModule

local saveConfig = VH.Config.saveConfig

local UserInputService = Services.UserInputService
local walkConn, touchWalkConn
local route
local function cancelRoute()
    local old = route
    route = nil
    if not old then return end
    if old.thread and old.thread ~= coroutine.running() then pcall(task.cancel, old.thread) end
    if old.path then pcall(function() old.path:Destroy() end) end
    if old.goal and old.hum.Parent and old.root.Parent and old.hum.WalkToPoint == old.goal then
        old.hum:MoveTo(old.root.Position)
    end
end

State.cancelAutoWalk = cancelRoute

local function stopWalk()
    if walkConn then walkConn:Disconnect(); walkConn = nil end
    if touchWalkConn then touchWalkConn:Disconnect(); touchWalkConn = nil end
    cancelRoute()
end
Utils.registerCleanup("AutoWalk", stopWalk)

local function walkToWorldPos(targetPos)
    if not targetPos or not S.PathfindingWalk or not State.uiRunning then return end
    cancelRoute()
    local hum, root = getHum(), getHRP()
    if not hum or not root then return end
    local job = {hum=hum, root=root}
    route = job
    local function current()
        return route == job and S.PathfindingWalk and State.uiRunning and hum == getHum()
            and root == getHRP() and root.Parent and hum.Health > 0
    end
    local function move(position)
        hum:MoveTo(position)
        job.goal = hum.WalkToPoint
    end
    job.thread = task.defer(function()
        if not current() then
            if route == job then cancelRoute() end
            return
        end
        local path = PathfindingService:CreatePath({AgentRadius=2, AgentHeight=5, AgentCanJump=true})
        job.path = path
        local ok = pcall(function() path:ComputeAsync(root.Position, targetPos) end)
        if not current() then
            if route == job then cancelRoute() end
            return
        end
        local points = ok and path.Status == Enum.PathStatus.Success and path:GetWaypoints()
        job.path = nil
        path:Destroy()
        if points then
            for _, wp in ipairs(points) do
                if not current() then break end
                if wp.Action == Enum.PathWaypointAction.Jump then hum.Jump = true end
                move(wp.Position)
                local timeout = os.clock() + 1
                repeat task.wait() until not current() or (root.Position - wp.Position).Magnitude < 4 or os.clock() > timeout
            end
        else
            move(targetPos)
        end
        job.thread = nil
    end)
end

registerModule("Movement", "Auto-Walk to Mouse", 300, 50, true, S.PathfindingWalk, function(v)
    stopWalk()
    S.PathfindingWalk = v
    if v then
        walkConn = UserInputService.InputBegan:Connect(function(input, gpe)
            if gpe then return end
            if input.UserInputType == Enum.UserInputType.MouseButton1 and Mouse and Mouse.Hit then
                walkToWorldPos(Mouse.Hit.Position)
            end
        end)
        if UserInputService.TouchTapInWorld then
            touchWalkConn = UserInputService.TouchTapInWorld:Connect(function(touchPosList, processedByUI)
                if processedByUI or not S.PathfindingWalk then return end
                local tapPos = typeof(touchPosList) == "Vector2" and touchPosList or (touchPosList and touchPosList[1])
                local cam = Services.Workspace and Services.Workspace.CurrentCamera
                if not tapPos or not cam then return end
                local ray = cam:ViewportPointToRay(tapPos.X, tapPos.Y)
                local rp = RaycastParams.new(); rp.FilterType = Enum.RaycastFilterType.Exclude
                local char = Services.LP and Services.LP.Character
                if char then rp.FilterDescendantsInstances = {char} end
                local res = Services.Workspace:Raycast(ray.Origin, ray.Direction * 1200, rp)
                if res then walkToWorldPos(res.Position) end
            end)
        end
    end
    saveConfig()
end)
