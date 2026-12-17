-- Optional integration: read Polestar's engine and existing map layers.
-- No route generation, copied guide data, hooks, or edits to Polestar.
local _, C = ...
local function ps() return _G.Polestar end
local function engine() return ps() and ps().Engine end
function C.guideReady()
    local e=engine()
    if not (e and e.GetGuide and e.GetStepIndex and e.GetStepView) then return false end
    local ok,g=pcall(e.GetGuide)
    if not ok or type(g)~="table" then return false end
    local ready,idx=pcall(e.GetStepIndex)
    return ready and C.number(idx)~=nil
end
local layers={"nav.target","nav.route","nav.goals","nav.spots","nav.here","nav.upcoming",
              "nav.areas","nav.goalAreas","nav.hereAreas"}
local colors={
    ["nav.target"]={1,.8,.25,1}, ["nav.here"]={.45,1,.55,1},
    ["nav.hereAreas"]={.45,1,.55,.8}, ["nav.areas"]={1,.8,.25,.9},
}
local function color(layer,pin)
    local c=pin.color or colors[layer] or {.95,.84,.57,.9}
    return c[1] or 1,c[2] or 1,c[3] or 1,c[4] or 1
end
local function worldToMap(id,c,x,y)
    local api=ps() and ps().Compat
    if not (api and api.WorldToMap and c and x and y) then return end
    local a,b=api.WorldToMap(c,x,y,id)
    return C.number(a),C.number(b)
end
local function pinPosition(id,pin)
    local x,y=C.number(pin.x),C.number(pin.y)
    if pin.map==id and pin.f~="e" and x and y then return x,y end
    local compat=ps() and ps().Compat
    if compat and compat.MapToWorld and pin.map and x and y then
        local c,wx,wy=compat.MapToWorld(pin.map,x,y,pin.f)
        return worldToMap(id,c,wx,wy)
    end
    return worldToMap(id,pin.c,pin.wx,pin.wy)
end
local function inside(x,y) return x and y and x>=0 and x<=100 and y>=0 and y<=100 end
-- Clip line segments to the artwork, so cross-zone routes never spill into
-- other panels. Coordinates in Polestar's public model are percentages.
local function clip(x1,y1,x2,y2)
    if not (x1 and y1 and x2 and y2) then return end
    local dx,dy=x2-x1,y2-y1
    local a,b=0,1
    local function edge(p,q)
        if p==0 then return q>=0 end
        local r=q/p
        if p<0 then if r>b then return false end; a=math.max(a,r)
        else if r<a then return false end; b=math.min(b,r) end
        return true
    end
    if edge(-dx,x1) and edge(dx,100-x1) and edge(-dy,y1) and edge(dy,100-y1) then
        return x1+a*dx,y1+a*dy,x1+b*dx,y1+b*dy
    end
end
local function stroke(m,x1,y1,x2,y2,r,g,b,a,size)
    if not m.art.CreateLine or m.lineCount>=512 then return end
    x1,y1,x2,y2=clip(x1,y1,x2,y2)
    if not x1 or (x1==x2 and y1==y2) then return end
    m.lineCount=m.lineCount+1
    local line=m.lines[m.lineCount]
    if not line then
        line=m.art:CreateLine(nil,"OVERLAY",nil,1)
        m.lines[m.lineCount]=line
    end
    local w,h=m.art:GetWidth()/100,m.art:GetHeight()/100
    line:SetStartPoint("TOPLEFT",m.art,x1*w,-y1*h)
    line:SetEndPoint("TOPLEFT",m.art,x2*w,-y2*h)
    line:SetThickness(size or 2)
    line:SetColorTexture(r,g,b,a)
    line:Show()
end
local function outline(m,id,c,points,r,g,b,a)
    local n=math.min(#points,256)
    if n<6 or n%2~=0 then return end
    local x,y=worldToMap(id,c,points[n-1],points[n])
    for i=1,n,2 do
        local nx,ny=worldToMap(id,c,points[i],points[i+1])
        stroke(m,x,y,nx,ny,r,g,b,a,2)
        x,y=nx,ny
    end
end
local function drawPin(m,id,layer,pin)
    local r,g,b,a=color(layer,pin)
    if pin.hull and pin.c then
        outline(m,id,pin.c,pin.hull,r,g,b,a)
    elseif pin.area and pin.area>0 and pin.map and pin.x and pin.y then
        local compat=ps() and ps().Compat
        if compat and compat.MapToWorld then
            local c,x,y=compat.MapToWorld(pin.map,pin.x,pin.y,pin.f)
            if c and x and y then
                local points={}
                for j=0,15 do
                    local angle=j*math.pi/8
                    points[#points+1]=x+math.cos(angle)*pin.area
                    points[#points+1]=y+math.sin(angle)*pin.area
                end
                outline(m,id,c,points,r,g,b,a)
            end
        end
    end
    if pin.areaOnly or m.pinCount>=256 then return end
    local x,y=pinPosition(id,pin)
    if not inside(x,y) then return end
    m.pinCount=m.pinCount+1
    local t=m.pins[m.pinCount]
    if not t then t=m.art:CreateTexture(nil,"OVERLAY",nil,4); m.pins[m.pinCount]=t end
    -- Use Polestar's installed glyphs when supplied, no assets bundled.
    local icon=type(pin.icon)=="string" and pin.icon:match("^map:([%w_-]+)$")
    if icon then
        t:SetTexture("Interface\\AddOns\\Polestar\\Media\\Map\\icon-"..icon)
        t:SetVertexColor(r,g,b,a)
    else
        t:SetColorTexture(r,g,b,a)
        t:SetVertexColor(1,1,1,1)
    end
    local size=layer=="nav.target" and 20 or layer=="nav.spots" and 8 or 13
    -- Keep icon edges inside the image.
    local w,h=m.art:GetWidth(),m.art:GetHeight()
    t:SetSize(size,size)
    t:ClearAllPoints()
    t:SetPoint("CENTER",m.art,"TOPLEFT",math.max(size/2,math.min(w-size/2,x*w/100)),
        -math.max(size/2,math.min(h-size/2,y*h/100)))
    t:Show()
end
local function renderOverlays(m,id)
    m.lines,m.pins=m.lines or {},m.pins or {}
    m.lineCount,m.pinCount=0,0
    for _,t in ipairs(m.lines) do t:Hide() end
    for _,t in ipairs(m.pins) do t:Hide() end
    if not m.drawn or not id then return end
    local p=ps()
    if not p then return end
    -- Render Polestar's real route, never invent a straight line or walk path.
    local route=p.Nav and p.Nav.GetRouteGeometry and p.Nav.GetRouteGeometry()
    for _,leg in ipairs(route and route.legs or {}) do
        if leg.kind~="hearth" and leg.kind~="teleport" and leg.kind~="portal" then
            local last
            for i,pt in ipairs(leg.pts or {}) do
                if i>2048 or m.lineCount>=384 then break end
                if last and last.c==pt.c then
                    local x,y=worldToMap(id,last.c,last.wx,last.wy)
                    local nx,ny=worldToMap(id,pt.c,pt.wx,pt.wy)
                    stroke(m,x,y,nx,ny,1,.92,.57,leg.current and 1 or .55,leg.current and 3 or 2)
                end
                last=pt
            end
        end
    end
    if p.Pins and p.Pins.GetLayer then
        for _,name in ipairs(layers) do
            -- Read the existing layer. Respect Polestar's own layer switches.
            if not p.Pins.IsLayerVisible or p.Pins.IsLayerVisible(name) then
                for i,pin in ipairs(p.Pins.GetLayer(name) or {}) do
                    if i>1024 then break end
                    drawPin(m,id,name,pin)
                end
            end
        end
    end
    -- Older Polestar versions may not expose the layers; show known target.
    if m.pinCount==0 and p.Nav and p.Nav.GetTarget then
        local t=p.Nav.GetTarget()
        if t then drawPin(m,id,"nav.target",t) end
    end
end

local function label(parent,x,y,w,font,color)
    local l=C.label(parent,font,color)
    l:SetPoint("TOPLEFT",x,y)
    l:SetWidth(w)
    return l
end
local function limit(s)
    -- Avoid splitting UTF-8 bytes; WoW fontstring max lines handles long text.
    return (C.text(s):gsub("|H.-|h(.-)|h","%1"):gsub("|T.-|t",""):gsub("|A.-|a",""))
end
local function twoLines(fs)
    if fs.SetMaxLines then fs:SetMaxLines(2) end
    if fs.SetWordWrap then fs:SetWordWrap(true) end
end
local guide={index=1,pages=1,follow=true}
function guide:build(frame)
    local left=CreateFrame("Frame",nil,frame)
    left:SetPoint("TOPLEFT",0,0); left:SetSize(244,360)
    C.fill(left,.085,.12,.16)
    self.stepTitle=label(left,8,-6,228,18,{.9,.8,.55}); twoLines(self.stepTitle)
    self.step=label(left,8,-46,228,15,{.67,.76,.82})
    self.rows={}
    for i=1,4 do
        local row=CreateFrame("Button",nil,left)
        row:SetPoint("TOPLEFT",6,-68-(i-1)*47); row:SetSize(232,44)
        local bg=C.fill(row,.12,.18,.23)
        local l=label(row,6,-3,220,15); twoLines(l)
        row:SetScript("OnClick",function()
            if row.map then self.follow=false; self.selectedMap=row.map; C.refresh() end
        end)
        self.rows[i]={row,l,bg}
    end
    self.here=label(left,8,-260,228,14,{.6,.87,.61}); twoLines(self.here)
    local prev=C.button(left,"< Step",108,34,function()
        local e=engine()
        if e and e.Prev then e.Prev(); C.refresh() end
    end)
    prev:SetPoint("BOTTOMLEFT",6,6)
    local next=C.button(left,"Step >",108,34,function()
        local e=engine()
        if e and e.Next then e.Next(); C.refresh() end
    end)
    next:SetPoint("BOTTOMRIGHT",-6,6)
    self.stepButtons={prev,next}
    local right=CreateFrame("Frame",nil,frame)
    right:SetPoint("TOPLEFT",250,0); right:SetSize(326,360)
    C.fill(right,.085,.12,.16)
    self.zone=label(right,5,-4,316,18); twoLines(self.zone)
    local player=C.button(right,"Player",96,33,function() self.follow=true; C.refresh() end)
    player:SetPoint("TOPLEFT",5,-40)
    local target=C.button(right,"Objective",116,33,function()
        self.follow=false; self.selectedMap=nil; C.refresh()
    end)
    target:SetPoint("TOPRIGHT",-5,-40)
    local holder=CreateFrame("Frame",nil,right)
    holder:SetPoint("TOPLEFT",4,-78); holder:SetSize(318,246)
    self.map=C.newMap(holder,318,246)
    self.legend=label(right,6,-328,314,14,{.67,.76,.82})
end
function guide:refresh()
    local e=engine()
    local g=C.guideReady() and e.GetGuide()
    local idx=g and C.number(e.GetStepIndex())
    local view=idx and e.GetStepView(idx,true)
    if idx~=self.lastStep or g~=self.lastGuide then
        self.index=1
        self.lastStep,self.lastGuide=idx,g
        self.selectedMap=nil
    end
    self.stepTitle:SetText(view and limit(view.title or g.title) or "No active Polestar guide")
    local step=idx and (e.StepNumber and e.StepNumber(idx) or idx)
    local count=idx and (e.StepTotal and e.StepTotal() or (e.GetStepCount and e.GetStepCount()))
    self.step:SetText(idx and ("Step "..C.text(step,"?").." / "..C.text(count,"?")) or "Open Polestar to select a guide")
    for _,b in ipairs(self.stepButtons) do b:SetShown(view~=nil) end
    local goals={}
    for _,goal in ipairs(view and view.goals or {}) do
        if not goal.folded and goal.status~="na" then goals[#goals+1]=goal end
    end
    self.pages=math.max(1,math.ceil(#goals/4))
    self.index=math.min(self.index,self.pages)
    for i,r in ipairs(self.rows) do
        local goal=goals[(self.index-1)*4+i]
        r[1]:SetShown(goal~=nil)
        r[1].map=goal and C.number(goal.map)
        if goal then
            local current=goal.index==view.current
            local prefix=goal.status=="done" and "✓ " or current and "▶ " or "• "
            r[2]:SetText(prefix..limit(goal.text or goal.t)..(goal.countText and ("  "..C.text(goal.countText)) or ""))
            r[2]:SetTextColor(goal.status=="done" and .55 or .92,goal.status=="done" and .8 or .94,.82)
            r[3]:SetColorTexture(current and .22 or .12,current and .32 or .18,current and .4 or .23,1)
        end
    end
    local here=view and e.GetWhileHereList and e.GetWhileHereList()
    local first=here and here[1]
    self.here:SetText(first and ("While here: "..limit(first.text or first.title)..(#here>1 and (" (+"..(#here-1)..")") or "")) or "")
    local playerMap=C.playerMap()
    local target=ps() and ps().Nav and ps().Nav.GetTarget and ps().Nav.GetTarget()
    local waypoint=not target and view and e.GetWaypoint and e.GetWaypoint()
    target=target or waypoint
    local id=self.follow and playerMap or self.selectedMap or (target and C.number(target.map)) or playerMap
    local info=id and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(id)
    self.zone:SetText(info and C.text(info.name,"Map") or C.text(GetZoneText and GetZoneText(),"Map"))
    self.map:update(id)
    renderOverlays(self.map,id)
    self.legend:SetText(self.follow and "Player zone • Polestar route & areas" or "Objective zone • tap Player to follow")
end
C.register("guide","Guide",guide)
