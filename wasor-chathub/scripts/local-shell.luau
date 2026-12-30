local host = _G
if host.WASORLocalChatClose then host.WASORLocalChatClose() end
local _G: {[string]: any} = {}
local S = {EulaAccepted=false, ChatNameConsent=false, ChatActivityFor="", NetworkChat=false, NetworkTags=false, UIAnimations=true, PanelCarbonBg=true}
local UI: {[string]: any} = {moduleButtons={}}
local VH: {[string]: any} = {
    State={S=S, networkPaused=false, uiRunning=true, currentThemeColor=Color3.fromRGB(144,116,255)},
    Services={LP=game:GetService("Players").LocalPlayer,HttpService=game:GetService("HttpService")},
    UI=UI, Config={saveConfig=function() end}, Utils={}
}
_G.WASOR = VH
local cleanup, busy
local function create(kind,parent,properties)
    local item=Instance.new(kind)
    for k,v in pairs(properties) do item[k]=v end
    item.Parent=parent
    return item
end
local gui=create("ScreenGui",nil,{Name="WASORChatLocalConsent",ResetOnSpawn=false,DisplayOrder=500})
pcall(function() gui.Parent=game:GetService("CoreGui") end)
if not gui.Parent then gui.Parent=game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui") end
local panel=create("Frame",gui,{AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),
    Size=UDim2.fromOffset(446,334),BorderSizePixel=0,BackgroundColor3=Color3.fromRGB(11,12,17),Active=true})
local scale=create("UIScale",panel,{Scale=1})
local function resize()
    local v=gui.AbsoluteSize
    scale.Scale=math.clamp(math.min((v.X-24)/446,(v.Y-24)/334),.45,1)
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
resize()
create("UICorner",panel,{CornerRadius=UDim.new(0,5)})
create("UIStroke",panel,{Color=Color3.fromRGB(49,51,64)})
local function label(y,height,text,size,color)
    return create("TextLabel",panel,{Position=UDim2.fromOffset(20,y),Size=UDim2.new(1,-40,0,height),
        BackgroundTransparency=1,Text=text,TextWrapped=true,TextSize=size,Font=Enum.Font.Roboto,
        TextColor3=color,TextXAlignment=Enum.TextXAlignment.Left})
end
local light=Color3.fromRGB(239,240,248)
label(14,24,"WASOR   /   ChatHub",19,light).Font=Enum.Font.GothamBold
label(42,18,"Local build   •   Live chat",13,Color3.fromRGB(178,165,236))
label(63,76,"By default, members see your username, presence, executor, game and public messages. Your Roblox ID groups sessions. Hide name to join without sending it.",14,light)
label(187,56,"Shared activity stays in history. Sign-in is saved here. Using a modified client can lead to a game ban.",14,Color3.fromRGB(184,189,207))
local status=label(244,25,"No connection until you agree.",13,Color3.fromRGB(166,177,198))
local function button(x,width,text,color)
    local b=create("TextButton",panel,{Position=UDim2.fromOffset(x,280),Size=UDim2.fromOffset(width,36),
        Text=text,TextSize=15,Font=Enum.Font.GothamBold,TextColor3=light,BackgroundColor3=color,BorderSizePixel=0})
    create("UICorner",b,{CornerRadius=UDim.new(0,4)})
    return b
end
local cancel=button(20,112,"Cancel",Color3.fromRGB(178,48,61))
local join=button(141,285,"Agree & join",Color3.fromRGB(20,121,75))
local function privacy(x,caption,apply)
    local enabled=false
    local control=button(x,132,"",Color3.fromRGB(31,33,45))
    control.Position=UDim2.fromOffset(x,144)
    control.TextSize=12
    local function paint()
        control.Text=caption..(enabled and " • On" or " • Off")
        control.BackgroundColor3=enabled and Color3.fromRGB(70,57,122) or Color3.fromRGB(31,33,45)
        apply(enabled)
    end
    control.Activated:Connect(function()
        if busy then return end
        enabled=not enabled
        paint()
    end)
    paint()
end
privacy(20,"Hide name",function(v) S.ChatHideName=v end)
privacy(157,"Hide executor",function(v) S.ChatHideExecutor=v end)
privacy(294,"Hide game",function(v) S.ChatActivityFor=v and "" or VH.Services.LP.Name end)
local function close()
    if not VH.State.uiRunning then return end
    VH.State.uiRunning=false
    S.NetworkChat=false
    if cleanup then cleanup() end
    if host.WASORLocalChatClose==close then host.WASORLocalChatClose=nil end
    gui:Destroy()
end
host.WASORLocalChatClose=close
cancel.Activated:Connect(close)
function VH.Utils.registerCleanup(_,callback) cleanup=callback end
function UI.setChatStatus(text)
    if not VH.State.uiRunning then return end
    status.Text=text
    print("[ChatHub Local] "..text)
    if text:match("^Connected") then panel.Visible=false end
end
function UI.showToast(text, ...)
    if not VH.State.uiRunning then return end
    busy=false
    panel.Visible=true
    status.Text=text
    join.Text="Retry"
end
function UI.registerModule(_,name,_,_,_,_,toggle, ...)
    UI.moduleButtons[name]={SetActive=function(active)
        if active then toggle(true) else close() end
    end}
end
-- INSERT CLIENT
join.Activated:Connect(function()
    if busy or not VH.State.uiRunning then return end
    busy=true
    join.Text="Connecting..."
    S.EulaAccepted=true
    S.ChatNameConsent=true
    VH.launchNetworkChatHub(false)
end)

