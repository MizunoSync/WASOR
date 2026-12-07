local VH = _G.VoidHub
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
local currentWalkSession = 0

local function walkToWorldPos(targetPos)
    if not targetPos then return end
    currentWalkSession = currentWalkSession + 1
    local session = currentWalkSession
    task.spawn(function()
        local hum = getHum(); local hrp = getHRP(); if not hum or not hrp then return end
        local path = PathfindingService:CreatePath({ AgentRadius = 2, AgentHeight = 5, AgentCanJump = true })
        local ok = pcall(function() path:ComputeAsync(hrp.Position, targetPos) end)
        if ok and path.Status == Enum.PathStatus.Success then
            local waypoints = path:GetWaypoints()
            for _, wp in ipairs(waypoints) do
                if currentWalkSession ~= session or not S.PathfindingWalk then break end
                if wp.Action == Enum.PathWaypointAction.Jump then hum.Jump = true end
                hum:MoveTo(wp.Position); local timeout = tick() + 1
                repeat task.wait() if not hrp or not hrp.Parent or (hrp.Position - wp.Position).Magnitude < 4 or tick() > timeout then break end until currentWalkSession ~= session or not S.PathfindingWalk
            end
        else
            hum:MoveTo(targetPos)
        end
    end)
end

registerModule("Movement", "Auto-Walk to Mouse", 300, 50, true, S.PathfindingWalk, function(v)
    S.PathfindingWalk = v
    if v then
        walkConn = UserInputService.InputBegan:Connect(function(input, gpe)
            if gpe then return end
            if input.UserInputType == Enum.UserInputType.MouseButton1 and Mouse and Mouse.Hit then
                walkToWorldPos(Mouse.Hit.Position)
            end
        end)
        table.insert(S.Connections, walkConn)
        if UserInputService.TouchTapInWorld then
            touchWalkConn = UserInputService.TouchTapInWorld:Connect(function(touchPosList, processedByUI)
                if processedByUI or not S.PathfindingWalk then return end
                local tapPos = touchPosList and touchPosList[1]
                local cam = Services.Workspace and Services.Workspace.CurrentCamera
                if not tapPos or not cam then return end
                local ray = cam:ViewportPointToRay(tapPos.X, tapPos.Y)
                local rp = RaycastParams.new(); rp.FilterType = Enum.RaycastFilterType.Exclude
                local char = Services.LP and Services.LP.Character
                if char then rp.FilterDescendantsInstances = {char} end
                local res = Services.Workspace:Raycast(ray.Origin, ray.Direction * 1200, rp)
                if res then walkToWorldPos(res.Position) end
            end)
            table.insert(S.Connections, touchWalkConn)
        end
    else
        currentWalkSession = currentWalkSession + 1
        if walkConn then pcall(function() walkConn:Disconnect() end) walkConn = nil end
        if touchWalkConn then pcall(function() touchWalkConn:Disconnect() end) touchWalkConn = nil end
        local hum = getHum(); local hrp = getHRP()
        if hum and hrp then hum:MoveTo(hrp.Position) end
    end
    saveConfig()
end)
