local VH=_G.WASOR
local UI=VH.UI
local activeClose
local generation=0

local function syncOff()
    local button=UI.moduleButtons["Server Picker"]
    if button then button.SyncActive(false) end
end

local function openPicker(version)
    local Players = game:GetService("Players")
    if not game:IsLoaded() then game.Loaded:Wait() end
    if version~=generation then return end
    local owner=UI.GetScreenGui()
    if not owner or not owner.Parent then error("WASOR UI unavailable") end
    local player = Players.LocalPlayer
    local httpService = game:GetService("HttpService")
    local teleport = game:GetService("TeleportService")
    local input = game:GetService("UserInputService")
    local tween = game:GetService("TweenService")
    local place, current = game.PlaceId, game.JobId
    local placeKey=string.format("%.0f",place)
    local requestFn = (http and http.request) or http_request or (syn and syn.request) or request
    local host = (getgenv and getgenv()) or _G
    if type(host.WASORPickerClose) == "function" then host.WASORPickerClose() end

    local function create(kind, parent, props)
        local obj = Instance.new(kind)
        for k,v in pairs(props) do obj[k] = v end
        obj.Parent = parent
        return obj
    end

    local rgb, px = Color3.fromRGB, UDim2.fromOffset
    local white, muted, accent = rgb(242,243,249), rgb(164,172,191), rgb(159,133,255)
    local card, line, green = rgb(22,24,32), rgb(48,51,65), rgb(83,221,148)
    local gui = create("ScreenGui",nil,{Name="WASORServerPicker",ResetOnSpawn=false,
        DisplayOrder=owner.DisplayOrder+1,ZIndexBehavior=Enum.ZIndexBehavior.Sibling})
    pcall(function() gui.Parent = game:GetService("CoreGui") end)
    if not gui.Parent then gui.Parent = player:WaitForChild("PlayerGui") end

    local live, connections = true, {}
    local function listen(signal, callback)
        table.insert(connections, signal:Connect(callback))
    end
    local function close()
        if not live then return end
        live = false
        for _,c in ipairs(connections) do c:Disconnect() end
        if host.WASORPickerClose == close then host.WASORPickerClose = nil end
        if activeClose==close then
            activeClose=nil
            syncOff()
        end
        gui:Destroy()
    end
    activeClose=close
    host.WASORPickerClose = close
    listen(owner.Destroying,close)
    listen(gui.AncestryChanged,function(_,parent) if not parent then close() end end)

    local function box(parent,x,y,w,h,color)
        return create("Frame",parent,{Position=px(x,y),Size=px(w,h),BackgroundColor3=color,BorderSizePixel=0})
    end
    local function text(parent,x,y,w,h,value,size,color)
        return create("TextLabel",parent,{Position=px(x,y),Size=px(w,h),Text=value,Font=Enum.Font.Roboto,
            TextSize=size,TextColor3=color or white,BackgroundTransparency=1,TextTruncate=Enum.TextTruncate.AtEnd,
            TextXAlignment=Enum.TextXAlignment.Left})
    end
    local function button(parent,x,y,w,h,value,bg)
        local base = bg or card
        local b = create("TextButton",parent,{Position=px(x,y),Size=px(w,h),Text=value,Font=Enum.Font.Roboto,
            TextSize=13,TextColor3=white,BackgroundColor3=base,BorderSizePixel=0,AutoButtonColor=false})
        create("UICorner",b,{CornerRadius=UDim.new(0,4)})
        local function fade(c)
            tween:Create(b,TweenInfo.new(.12),{BackgroundColor3=c}):Play()
        end
        b.MouseEnter:Connect(function() fade(base:Lerp(white,.09)) end)
        b.MouseLeave:Connect(function() fade(base) end)
        return b
    end

    local panel = box(gui,0,0,520,528,rgb(10,11,16))
    panel.ClipsDescendants=true
    panel.Active=true
    create("UICorner",panel,{CornerRadius=UDim.new(0,6)})
    create("UIStroke",panel,{Color=line,Thickness=1})
    local scale = create("UIScale",panel,{Scale=1})
    pcall(function()
        local path="WASOR/WASOR_Assets/carbon_bg.png"
        local asset=getcustomasset or getsynasset
        if asset and isfile and isfile(path) then
            create("ImageLabel",panel,{Size=UDim2.fromScale(1,1),BackgroundTransparency=1,
                ScaleType=Enum.ScaleType.Crop,Image=asset(path),ImageTransparency=.63})
        end
    end)
    local header=box(panel,0,0,520,40,rgb(13,14,20))
    header.Active=true
    text(header,13,0,68,40,"WASOR",16,white).Font=Enum.Font.GothamBold
    box(header,83,14,1,12,line)
    text(header,95,0,240,40,"Public servers",14)
    local reload=button(header,391,6,80,28,"Refresh")
    local exit=button(header,478,6,30,28,"×")
    exit.TextSize=20
    exit.Activated:Connect(close)
    box(panel,0,40,520,1,line)
    local amber,red=rgb(249,192,106),rgb(255,132,123)
    local function quality(ms)
        if not ms then return muted end
        return ms<=80 and green or ms<=150 and amber or red
    end
    local function latency(ms)
        return ms and math.round(ms).." ms" or "—"
    end
    local summary=box(panel,12,49,496,51,card)
    summary.BackgroundTransparency=.25
    box(summary,0,9,2,33,accent)
    local title=text(panel,24,53,258,22,"Place "..place,15)
    title.Font=Enum.Font.GothamBold
    local here=text(panel,24,75,258,18,"",12,muted)
    local function population()
        here.Text=string.format("Current  •  %d / %d players  •  %s",#Players:GetPlayers(),Players.MaxPlayers,
            current~="" and current:sub(1,8) or "Local session")
    end
    population()
    listen(Players.PlayerAdded,population)
    listen(Players.PlayerRemoving,function() task.defer(function() if live then population() end end) end)
    local copy=button(panel,407,59,91,30,"Copy ID",line)
    local livePing=text(panel,284,54,68,21,"—",14)
    livePing.Font=Enum.Font.GothamBold
    text(panel,284,75,104,16,"YOUR PING",10,muted)
    local samples={}
    local graph={}
    for i=1,10 do graph[i]=box(summary,342+i*4,26,2,2,line) end
    local function samplePing()
        if not live then return end
        local ok,ms=pcall(function()
            return game:GetService("Stats").Network.ServerStatsItem["Data Ping"]:GetValue()
        end)
        if not ok or type(ms)~="number" or not (ms>0 and ms<math.huge) then
            ok,ms=pcall(function() return player:GetNetworkPing()*1000 end)
        end
        if not ok or type(ms)~="number" or not (ms>0 and ms<math.huge) then ms=nil end
        table.insert(samples,ms or false)
        if #samples>10 then table.remove(samples,1) end
        livePing.Text=latency(ms)
        livePing.TextColor3=quality(ms)
        for i,bar in ipairs(graph) do
            local v=samples[i+#samples-10]
            local h=v and math.clamp(math.round(v/10),3,18) or 2
            bar.Size=px(2,h)
            bar.Position=px(342+i*4,28-h)
            bar.BackgroundColor3=v and quality(v) or line
        end
        task.delay(1,samplePing)
    end
    local search=create("TextBox",panel,{Position=px(12,109),Size=px(174,32),Text="",PlaceholderText="Find ID or region",
        PlaceholderColor3=muted,TextColor3=white,TextSize=13,BackgroundColor3=card,BorderSizePixel=0,
        ClearTextOnFocus=false,Font=Enum.Font.Roboto,TextXAlignment=Enum.TextXAlignment.Left,ClipsDescendants=true})
    create("UICorner",search,{CornerRadius=UDim.new(0,4)})
    create("UIPadding",search,{PaddingLeft=UDim.new(0,9),PaddingRight=UDim.new(0,8)})
    local sort=button(panel,192,109,152,32,"Lowest ping")
    local filter=button(panel,350,109,158,32,"Include full servers")
    filter.TextColor3=white
    local capButton=button(panel,12,148,144,26,"Any ping")
    local seatsButton=button(panel,162,148,136,26,"Any party size")
    local savedButton=button(panel,304,148,98,26,"All servers")
    local resetButton=button(panel,408,148,100,26,"Reset filters")
    local caps={0,60,100,150,200}
    local seats={1,2,3,4,5,10}
    local capIndex,seatIndex,savedOnly=1,1,false
    local saved,regions={},{}
    for _,c in ipairs({{22,122,"SERVER / REGION"},{153,105,"PLAYERS"},{265,87,"LIST PING"},{353,48,"FPS"}}) do
        text(panel,c[1],180,c[2],22,c[3],11,muted).Font=Enum.Font.GothamBold
    end
    local list=create("ScrollingFrame",panel,{Position=px(12,204),Size=px(496,270),BackgroundTransparency=1,
        BorderSizePixel=0,ScrollBarThickness=3,ScrollBarImageColor3=accent,CanvasSize=px(0,0),
        ScrollingDirection=Enum.ScrollingDirection.Y})
    local empty=text(panel,12,211,496,72,"Loading public servers...",14,muted)
    empty.TextXAlignment=Enum.TextXAlignment.Center
    empty.TextWrapped=true
    local footer=box(panel,0,486,520,42,rgb(13,14,20))
    local status=text(footer,12,0,309,42,"",12,muted)
    local prev=button(footer,326,6,52,30,"Prev")
    local indicator=text(footer,380,0,62,42,"1 / 1",12,white)
    indicator.TextXAlignment=Enum.TextXAlignment.Center
    local nextBtn=button(footer,444,6,64,30,"Next")

    local moved,drag,start,origin=false
    local function move(x,y)
        local size=gui.AbsoluteSize
        panel.Position=px(math.clamp(x,0,math.max(0,size.X-520*scale.Scale)),
            math.clamp(y,0,math.max(0,size.Y-panel.Size.Y.Offset*scale.Scale)))
    end
    local function resize()
        local size=gui.AbsoluteSize
        if size.X<1 or size.Y<1 then return end
        scale.Scale=math.min(1,math.max(.1,(size.X-16)/520),math.max(.1,(size.Y-16)/370))
        local h=math.clamp(math.floor((size.Y-16)/scale.Scale),370,528)
        panel.Size=px(520,h)
        list.Size=px(496,h-258)
        footer.Position=px(0,h-42)
        move(moved and panel.Position.X.Offset or (size.X-520*scale.Scale)/2,
            moved and panel.Position.Y.Offset or (size.Y-h*scale.Scale)/2)
    end
    listen(gui:GetPropertyChangedSignal("AbsoluteSize"),resize)
    resize()
    header.InputBegan:Connect(function(io)
        if io.UserInputType==Enum.UserInputType.MouseButton1 or io.UserInputType==Enum.UserInputType.Touch then
            drag,start,origin=io,io.Position,panel.Position
        end
    end)
    listen(input.InputChanged,function(io)
        if not drag then return end
        if io==drag or (drag.UserInputType==Enum.UserInputType.MouseButton1 and io.UserInputType==Enum.UserInputType.MouseMovement) then
            local delta=io.Position-start
            moved=true
            move(origin.X.Offset+delta.X,origin.Y.Offset+delta.Y)
        end
    end)
    listen(input.InputEnded,function(io) if io==drag then drag=nil end end)
    listen(input.WindowFocusReleased,function() drag=nil end)

    local servers,seen,cursors={}, {}, {}
    local cursor,loading,joining,attempt,cooldown=nil,false,nil,0,0
    local page,mode,openOnly=1,3,false
    local modes={"Fewest players","Most players","Lowest ping","Highest FPS"}
    local perPage=20
    local render,fetch
    local function notify(value,errorState)
        status.Text=value
        status.TextColor3=errorState and rgb(255,153,142) or muted
    end
    local function number(value)
        local n=tonumber(value)
        return n and n>=0 and n<math.huge and n or nil
    end
    local function collect(data)
        local out={}
        for _,s in ipairs(data) do
            if type(s)=="table" and type(s.id)=="string" and s.id:match("^[%w%-]+$") and
                not seen[s.id] and number(s.playing) and number(s.maxPlayers) and tonumber(s.maxPlayers)>0 then
                seen[s.id]=true
                table.insert(out,{id=s.id,playing=tonumber(s.playing),max=tonumber(s.maxPlayers),
                    ping=number(s.ping) and tonumber(s.ping)>0 and tonumber(s.ping) or nil,
                    region=type(s.region)=="string" and s.region~="" and s.region or nil,
                    fps=number(s.fps)})
            end
        end
        return out
    end
    local function region(s)
        return s.region or regions[s.id]
    end
    local function filtered()
        local result={}
        local q=search.Text:lower():match("^%s*(.-)%s*$")
        for _,s in ipairs(servers) do
            local free=s.max-s.playing
            if (not openOnly or (free>0 and s.id~=current))
                and (seatIndex==1 or free>=seats[seatIndex])
                and (capIndex==1 or (s.ping and s.ping<=caps[capIndex]))
                and (not savedOnly or saved[s.id])
                and (s.id:lower():find(q,1,true) or (region(s) or ""):lower():find(q,1,true)) then
                table.insert(result,s)
            end
        end
        local function value(s)
            if mode==2 then return -s.playing end
            if mode==3 then return s.ping or math.huge end
            if mode==4 then return -(s.fps or -1) end
            return s.playing
        end
        table.sort(result,function(a,b)
            local x,y=value(a),value(b)
            if x==y then return a.id<b.id end
            return x<y
        end)
        return result
    end
    local function failed()
        joining=nil
        render()
        notify("Could not join. Refresh and try another server.",true)
    end
    listen(teleport.TeleportInitFailed,function(who,_,_,destination)
        if who==player and joining and destination==place then failed() end
    end)
    local function join(s)
        if not live or loading or joining or s.id==current or s.playing>=s.max then return end
        attempt+=1
        local ticket=attempt
        joining=s.id
        render()
        notify("Joining "..s.id:sub(1,8).." ...")
        task.delay(20,function() if live and joining and ticket==attempt then failed() end end)
        local ok=pcall(function() teleport:TeleportToPlaceInstance(place,s.id,player) end)
        if live and not ok and joining and ticket==attempt then failed() end
    end
    local compact=false
    local function draw()
        local items=filtered()
        local last=math.max(1,math.ceil(#items/perPage))
        page=math.clamp(page,1,last)
        list:ClearAllChildren()
        list.CanvasPosition=Vector2.zero
        local first=(page-1)*perPage+1
        local count=0
        for i=first,math.min(#items,first+perPage-1) do
            local s=items[i]
            local full=s.playing>=s.max
            local row=box(list,0,count*54,489,50,rgb(18,19,27))
            if compact then
                text(row,10,0,370,50,s.id:sub(1,8).."    "..s.playing.." / "..s.max.."    "..latency(s.ping),14)
                local action=button(row,396,9,86,32,s.id==current and "Current" or full and "Full" or "Join")
                if s.id~=current and not full then action.Activated:Connect(function() join(s) end) end
                count+=1
                continue
            end
            row.BackgroundTransparency=.16
            local ratio=math.clamp(s.playing/s.max,0,1)
            local color=full and muted or ratio>.8 and amber or green
            local pin=button(row,5,10,26,30,saved[s.id] and "★" or "☆")
            pin.TextColor3=saved[s.id] and amber or muted
            pin.TextSize=18
            pin.Activated:Connect(function()
                saved[s.id]=not saved[s.id] or nil
                if savedOnly then render() else
                    pin.Text=saved[s.id] and "★" or "☆"
                    pin.TextColor3=saved[s.id] and amber or muted
                end
            end)
            local id=button(row,36,3,96,21,"# "..s.id:sub(1,8))
            id.TextXAlignment=Enum.TextXAlignment.Left
            id.Activated:Connect(function()
                local ok=type(setclipboard)=="function" and pcall(setclipboard,s.id)
                notify(ok and "Server ID copied." or "Clipboard unavailable.",not ok)
            end)
            if s.region then
                text(row,36,24,96,21,s.region,11,muted)
            else
                local note=create("TextBox",row,{Position=px(36,24),Size=px(96,21),
                    Text=regions[s.id] or "",PlaceholderText="+ Region note",PlaceholderColor3=muted,
                    TextColor3=accent,TextSize=11,BackgroundTransparency=1,Font=Enum.Font.Roboto,
                    ClearTextOnFocus=false,TextXAlignment=Enum.TextXAlignment.Left,ClipsDescendants=true})
                note.FocusLost:Connect(function()
                    local value=note.Text:match("^%s*(.-)%s*$")
                    local cut=utf8.offset(value,17)
                    if cut then value=value:sub(1,cut-1) end
                    regions[s.id]=value~="" and value or nil
                    note.Text=value
                    notify(value~="" and "Region note saved for this session." or "Region note cleared.")
                end)
            end
            text(row,141,3,103,19,s.playing.." / "..s.max,13)
            box(row,141,24,92,3,line)
            box(row,141,24,math.floor(92*ratio),3,color)
            text(row,141,29,98,16,full and "Full" or (s.max-s.playing).." free",11,muted)
            for j=1,3 do
                local active=s.ping and (j==1 or (j==2 and s.ping<=150) or s.ping<=80)
                box(row,249+j*5,33-j*5,3,j*5,active and quality(s.ping) or line)
            end
            text(row,273,0,67,50,latency(s.ping),13,quality(s.ping))
            text(row,341,0,50,50,s.fps and math.round(s.fps).."" or "—",13,muted)
            local b=button(row,396,9,86,32,s.id==current and "Current" or full and "Full" or joining==s.id and "Joining..." or "Join",
                (s.id==current or full or joining or loading) and card or rgb(90,65,176))
            if s.id==current then b.TextColor3=green elseif full then b.TextColor3=muted else b.Activated:Connect(function() join(s) end) end
            count+=1
        end
        list.CanvasSize=px(0,count*54)
        empty.Visible=count==0
        empty.Text=loading and "Loading public servers..."
            or (#servers==0 and "Roblox listed no public servers for this place.")
            or (cursor and "No matches here. Try More or Reset filters.")
            or "No matches. Try Reset filters."
        indicator.Text=page.." / "..last
        prev.TextColor3=page>1 and white or muted
        nextBtn.Text=page==last and cursor and "More" or "Next"
        nextBtn.TextColor3=(page<last or cursor) and white or muted
        reload.Text=loading and "Loading..." or "Refresh"
        notify(loading and "Fetching servers from Roblox..." or
            string.format("%d matches  •  %d loaded%s",#items,#servers,cursor and "  •  More available" or ""))
    end

    render=function()
        if compact then return draw() end
        local ok,detail=pcall(draw)
        if not ok then
            compact=true
            warn("[Server Picker] Compact view: "..tostring(detail))
            draw()
        end
    end
    local function decode(body)
        if type(body)=="string" then
            local ok,parsed=pcall(function() return httpService:JSONDecode(body) end)
            if not ok then return end
            body=parsed
        end
        if type(body)=="table" and type(body.data)=="table" then return body end
    end
    local order,requestId="Asc",0
    local proxies={
        {"RoProxy",function(url) return "https://games.roproxy.com"..url:sub(#"https://games.roblox.com"+1) end},
        {"AllOrigins",function(url) return "https://api.allorigins.win/raw?url="..httpService:UrlEncode(url) end},
    }
    local function readList(url,viaProxy)
        local ok,r
        if type(requestFn)=="function" then
            ok,r=pcall(requestFn,{Url=url,Method="GET",Timeout=4})
        else
            ok,r=pcall(function() return game:HttpGet(url) end)
        end
        if not ok then
            local code=tostring(r):match("%f[%d](4%d%d)%f[%D]")
            if code then return nil,tonumber(code) end
            return nil
        end
        local code=type(r)=="table" and tonumber(r.StatusCode or r.Status or r.status_code)
        if code and code~=200 then return nil,code end
        local raw=type(r)=="table" and (r.Body or r.body or r) or r
        if type(raw)=="string" and #raw>2000000 then return nil end
        local result=decode(raw)
        if not result or not viaProxy then return result end
        local cursorValue=result.nextPageCursor
        if cursorValue~=nil and (type(cursorValue)~="string" or #cursorValue>2048) then return nil end
        local count=0
        for k,v in pairs(result.data) do
            count+=1
            if count>100 or type(k)~="number" or type(v)~="table" or type(v.id)~="string"
                or #v.id~=36 or not v.id:match("^%x+%-%x+%-%x+%-%x+%-%x+$")
                or not number(v.playing) or not number(v.maxPlayers) or v.maxPlayers==0 then return nil end
            v.region=nil
        end
        if count==0 or count~=#result.data then return nil end
        return result
    end
    local function download(url,ticket)
        for i=0,#proxies do
            if not live or ticket~=requestId then return end
            local target=url
            if i>0 then
                notify("Trying "..proxies[i][1].." ...")
                target=proxies[i][2](url)
            end
            local result,code=readList(target,i>0)
            if result then return result,nil,nil,i>0 and proxies[i][1] or nil end
            if code==429 then return nil,"Rate limited. Retry in 30 seconds.",30 end
            if i==0 and code and code>=400 and code<500 then return nil,"Roblox returned HTTP "..code.."." end
            if i==0 and not code and type(requestFn)=="function" then
                if not live or ticket~=requestId then return end
                local ok,raw=pcall(function() return game:HttpGet(url) end)
                if ok then
                    local direct=decode(raw)
                    if direct then return direct end
                elseif tostring(raw):match("%f[%d]4%d%d%f[%D]") then
                    return nil,"Roblox rejected the request. Try later.",30
                end
            end
        end
        return nil,"Roblox and fallback services unavailable."
    end
    local function report(reason)
        loading=false
        render()
        notify(reason,true)
        if #servers==0 then empty.Text=reason end
        warn("[Server Picker] "..placeKey.." - "..reason)
    end
    
    fetch=function(more)
        if not live or loading or joining or (more and not cursor) then return end
        if os.clock()<cooldown then notify("Retry in "..math.ceil(cooldown-os.clock()).."s",true);return end
        loading=true
        render()
        local before=more and cursor or nil
        local direction=more and order or (mode==2 and "Desc" or "Asc")
        local url="https://games.roblox.com/v1/games/"..placeKey.."/servers/Public?limit=100&excludeFullGames=false&sortOrder="..direction
        if before then url..="&cursor="..httpService:UrlEncode(before) end
        requestId+=1
        local ticket=requestId
        task.delay(16,function()
            if not live or not loading or requestId~=ticket then return end
            requestId+=1
            report("Request timed out. Press Refresh to retry.")
        end)
        task.spawn(function()
            local ok,response,err,waitFor,source=pcall(download,url,ticket)
            if not live or requestId~=ticket then return end
            loading=false
            cooldown=os.clock()+(waitFor or 2)
            if not ok or not response then
                report(err or "Request failed. Try Refresh.")
                return
            end
            if not more and not next(response.data) and #servers>0 then
                report("Empty response. Showing previous results.")
                return
            end
            if not more then servers,seen,cursors={},{},{} end
            if before then cursors[before]=true end
            order=direction
            local added={}
            for _,s in ipairs(collect(response.data)) do
                table.insert(servers,s)
                added[s.id]=true
            end
            cursor=response.nextPageCursor
            if type(cursor)~="string" or cursor=="" or cursors[cursor] then cursor=nil end
            if more then
                for i,s in ipairs(filtered()) do
                    if added[s.id] then page=math.ceil(i/perPage);break end
                end
            else
                page=1
            end
            local drawn,detail=pcall(render)
            if not drawn then
                warn("[Server Picker] "..tostring(detail))
                empty.Visible=true
                empty.Text="Display error. Check the console."
                reload.Text="Refresh"
            elseif #servers==0 and next(response.data) then
                report("Unknown server format. Try Refresh.")
            elseif source then
                notify(source.."  •  "..#servers.." servers loaded")
            end
        end)
    end
    local function updateFilters()
        capButton.Text=capIndex==1 and "Any ping" or "Up to "..caps[capIndex].." ms"
        seatsButton.Text=seatIndex==1 and "Any party size" or seats[seatIndex].."+ free slots"
        savedButton.Text=savedOnly and "Starred" or "All servers"
        savedButton.TextColor3=savedOnly and amber or white
        filter.Text=openOnly and "Open slots only" or "Include full servers"
        filter.TextColor3=openOnly and green or white
        page=1
        render()
    end
    capButton.Activated:Connect(function() capIndex=capIndex%#caps+1;updateFilters() end)
    seatsButton.Activated:Connect(function() seatIndex=seatIndex%#seats+1;if seatIndex>1 then openOnly=true end;updateFilters() end)
    savedButton.Activated:Connect(function() savedOnly=not savedOnly;updateFilters() end)
    resetButton.Activated:Connect(function()
        capIndex,seatIndex,savedOnly,openOnly,mode=1,1,false,false,3
        sort.Text=modes[mode]
        search.Text=""
        updateFilters()
    end)
    prev.Activated:Connect(function() if page>1 and not loading then page-=1;render() end end)
    nextBtn.Activated:Connect(function()
        if loading or joining then return end
        if page*perPage<#filtered() then page+=1;render()
        elseif cursor then fetch(true) end
    end)
    reload.Activated:Connect(function() fetch(false) end)
    sort.Activated:Connect(function()
        if loading or joining then return end
        mode=mode%#modes+1
        sort.Text=modes[mode]
        page=1
        render()
    end)
    filter.Activated:Connect(function()
        openOnly=not openOnly
        if not openOnly then seatIndex=1 end
        updateFilters()
    end)
    search:GetPropertyChangedSignal("Text"):Connect(function() page=1;render() end)
    copy.Activated:Connect(function()
        local ok=current~="" and type(setclipboard)=="function" and pcall(setclipboard,current)
        notify(ok and "Current Job ID copied." or "Clipboard unavailable.",not ok)
    end)
    task.spawn(function()
        local ok,info=pcall(function() return game:GetService("MarketplaceService"):GetProductInfoAsync(place) end)
        if live and ok and type(info)=="table" and type(info.Name)=="string" then title.Text=info.Name end
    end)
    fetch(false)
    task.defer(samplePing)
end

UI.registerModule("Misc","Server Picker",720,50,true,false,function(enabled)
    generation+=1
    if not enabled then
        if activeClose then activeClose() end
        return
    end
    if activeClose then return end
    local version=generation
    local ok,err=pcall(openPicker,version)
    if not ok and version==generation then
        if activeClose then activeClose() else syncOff() end
        warn("[Server Picker] "..tostring(err))
        VH.Utils.notify("Could not open Server Picker. Try again.",Color3.fromRGB(255,132,123))
    end
end)
