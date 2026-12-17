local _, C = ...
local function textAt(parent,size,x,y,width,color)
    local f=C.label(parent,size,color)
    f:SetPoint("TOPLEFT",x,y)
    f:SetWidth(width)
    return f
end

-- List views reuse a fixed row pool; nothing outside the dashboard is moved.
local function list(id,title,collect)
    local p={index=1,pages=1}
    function p:build(frame)
        self.rows={}
        self.summary=textAt(frame,17,6,-3,564,{.66,.74,.80})
        for i=1,7 do
            local row=CreateFrame("Frame",nil,frame)
            row:SetPoint("TOPLEFT",0,-32-(i-1)*46)
            row:SetSize(576,43)
            C.fill(row,.085,.12,.16)
            local main=textAt(row,18,8,-4,560)
            local sub=textAt(row,14,8,-25,560,{.67,.76,.82})
            self.rows[i]={row,main,sub}
        end
    end
    function p:refresh()
        local items,summary=collect()
        self.pages=math.max(1,math.ceil(#items/#self.rows))
        self.index=math.min(self.index,self.pages)
        self.summary:SetText(summary or (#items.." entries"))
        for i,r in ipairs(self.rows) do
            local data=items[(self.index-1)*#self.rows+i]
            r[1]:SetShown(data~=nil)
            if data then r[2]:SetText(data[1]); r[3]:SetText(data[2] or "") end
        end
    end
    C.register(id,title,p)
end

-- Shared bounded map viewport. Crop each texture mathematically instead of
-- resizing a large child frame beyond the second screen's hit-test bounds.
local map={}
local function clamp(v,lo,hi) return math.max(lo,math.min(hi,v)) end
function map:bounds()
    local span=100/self.zoom
    local left=clamp(self.cx-span/2,0,100-span)
    local top=clamp(self.cy-span/2,0,100-span)
    return left,top,span
end
function map:normalized(x,y)
    if not x or not y then return end
    local l,t,s=self:bounds()
    return (x-l)*100/s,(y-t)*100/s
end
function map:focus(x,y,z,manual)
    if not (x and y) then return end
    z=clamp(z or self.zoom,1,6)
    if self.cx~=x or self.cy~=y or self.zoom~=z then
        self.cx,self.cy,self.zoom=x,y,z
        self.dirty=true
    end
    if manual~=nil then self.manual=manual end
end
function map:changeZoom(delta)
    self:focus(self.cx,self.cy,self.zoom*delta,true)
end
function map:reset()
    self:focus(50,50,1,false)
end
function map:setSize(w,h)
    if w~=self.maxW or h~=self.maxH then
        self.maxW,self.maxH=w,h
        self.dirty=true
    end
end
function map:pan(dx,dy)
    local _,_,span=self:bounds()
    local l,t=self:bounds()
    self:focus(clamp(l+span/2-dx/self.art:GetWidth()*span,span/2,100-span/2),
        clamp(t+span/2+dy/self.art:GetHeight()*span,span/2,100-span/2),self.zoom,true)
end
function C.newMap(parent,maxW,maxH)
    local self=setmetatable({tiles={},maxW=maxW,maxH=maxH,zoom=1,cx=50,cy=50,dirty=true},{__index=map})
    self.art=CreateFrame("Frame",nil,parent)
    self.art:SetPoint("CENTER",parent,"CENTER")
    self.art:SetSize(maxW,maxH)
    C.fill(self.art,.075,.08,.09)
    self.note=C.label(self.art,15)
    self.note:SetPoint("CENTER")
    self.note:SetText("Map unavailable")
    self.marker=self.art:CreateTexture(nil,"OVERLAY",nil,7)
    self.marker:SetColorTexture(.3,.88,1,1)
    self.marker:SetSize(9,9)
    self.marker:Hide()
    self.arrow={}
    self.art:EnableMouse(true)
    self.art:EnableMouseWheel(true)
    self.art:SetScript("OnMouseWheel",function(_,d) self:changeZoom(d>0 and 1.4 or 1/1.4); C.refresh() end)
    local function stop(f) f:SetScript("OnUpdate",nil) end
    self.art:SetScript("OnMouseUp",stop)
    self.art:SetScript("OnHide",stop)
    self.art:SetScript("OnMouseDown",function(f,button)
        if button~="LeftButton" or not GetCursorPosition then return end
        local x,y=GetCursorPosition()
        local elapsed=0
        f:SetScript("OnUpdate",function(_,dt)
            if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then stop(f); return end
            elapsed=elapsed+dt
            if elapsed<.05 then return end
            elapsed=0
            local nx,ny=GetCursorPosition()
            local scale=f:GetEffectiveScale()
            if scale>0 and (nx~=x or ny~=y) then
                self:pan((nx-x)/scale,(ny-y)/scale)
                C.refresh()
            end
            x,y=nx,ny
        end)
    end)
    return self
end
function map:load(id)
    self.data=nil
    if not id or not C_Map or not C_Map.GetMapArtLayers or not C_Map.GetMapArtLayerTextures then return end
    local layers=C_Map.GetMapArtLayers(id)
    local layer=layers and layers[1]
    if not layer then return end
    local w,h,tw,th=layer.layerWidth,layer.layerHeight,layer.tileWidth,layer.tileHeight
    if not w or not h or not tw or not th or math.min(w,h,tw,th)<=0 then return end
    local cols,rows=math.ceil(w/tw),math.ceil(h/th)
    if cols*rows>64 then return end
    local files=C_Map.GetMapArtLayerTextures(id,1)
    if not files or #files<cols*rows then return end
    self.data={w=w,h=h,tw=tw,th=th,cols=cols,rows=rows,files=files}
end
function map:draw()
    for _,tile in pairs(self.tiles) do tile:Hide() end
    self.drawn=false
    self.dirty=false
    self.note:SetText("Map artwork unavailable")
    local d=self.data
    if not d then self.art:SetSize(self.maxW,self.maxH); return end
    local w,h,tw,th=d.w,d.h,d.tw,d.th
    local k=math.min(self.maxW/w,self.maxH/h)
    local aw,ah=w*k,h*k
    self.art:SetSize(aw,ah)
    local l,t,s=self:bounds()
    local vx,vy,vw,vh=l*w/100,t*h/100,s*w/100,s*h/100
    for y=0,d.rows-1 do
        for x=0,d.cols-1 do
            local px,py=x*tw,y*th
            local x0,y0=math.max(px,vx),math.max(py,vy)
            local x1,y1=math.min(px+tw,w,vx+vw),math.min(py+th,h,vy+vh)
            if x1>x0 and y1>y0 then
                local i=y*d.cols+x+1
                local tile=self.tiles[i] or self.art:CreateTexture(nil,"ARTWORK")
                self.tiles[i]=tile
                tile:SetTexture(d.files[i])
                tile:ClearAllPoints()
                tile:SetPoint("TOPLEFT",self.art,"TOPLEFT",(x0-vx)*aw/vw,-(y0-vy)*ah/vh)
                tile:SetSize((x1-x0)*aw/vw,(y1-y0)*ah/vh)
                tile:SetTexCoord((x0-px)/tw,(x1-px)/tw,(y0-py)/th,(y1-py)/th)
                tile:Show()
            end
        end
    end
    self.note:SetText("")
    self.drawn=true
end
function C.playerPosition(id)
    local pos=id and C_Map and C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(id,"player")
    if pos and C.readable(pos) then
        local x,y=pos:GetXY()
        x,y=C.number(x),C.number(y)
        if x and y and x>=0 and x<=1 and y>=0 and y<=1 then return x*100,y*100 end
    end
end
function map:prepare(id)
    if id~=self.lastID or not self.attempted then
        self.lastID=id
        self.attempted=false
        self:load(id)
        self:reset()
        self.dirty=true
        self.attempted=true
    end
end
function map:player(x,y)
    self.marker:Hide()
    for _,line in ipairs(self.arrow) do line:Hide() end
    local nx,ny=self:normalized(x,y)
    if not (self.drawn and nx and ny and nx>=0 and nx<=100 and ny>=0 and ny<=100) then return end
    local w,h=self.art:GetWidth(),self.art:GetHeight()
    local px,py=nx*w/100,ny*h/100
    local facing
    if GetPlayerFacing then
        local ok,value=pcall(GetPlayerFacing)
        if ok then facing=C.number(value) end
    end
    if facing and self.art.CreateLine and px>=10 and py>=10 and px<=w-10 and py<=h-10 then
        local dx,dy=-math.sin(facing),-math.cos(facing)
        local sx,sy=-dy,dx
        local points={{px+dx*10,py+dy*10},{px-dx*7+sx*6,py-dy*7+sy*6},{px-dx*3,py-dy*3},{px-dx*7-sx*6,py-dy*7-sy*6}}
        for i=1,4 do
            local a,b=points[i],points[i%4+1]
            for j=1,2 do
                local n=(i-1)*2+j
                local line=self.arrow[n] or self.art:CreateLine(nil,"OVERLAY",nil,j==1 and 5 or 6)
                self.arrow[n]=line
                line:SetStartPoint("TOPLEFT",self.art,a[1],-a[2])
                line:SetEndPoint("TOPLEFT",self.art,b[1],-b[2])
                line:SetThickness(j==1 and 5 or 2.5)
                if j==1 then line:SetColorTexture(.02,.05,.07,1) else line:SetColorTexture(.3,.92,1,1) end
                line:Show()
            end
        end
    else
        self.marker:ClearAllPoints()
        self.marker:SetPoint("CENTER",self.art,"TOPLEFT",clamp(px,4.5,w-4.5),-clamp(py,4.5,h-4.5))
        self.marker:Show()
    end
end
function map:update(id)
    self:prepare(id)
    if self.dirty then self:draw() end
    local x,y=C.playerPosition(id)
    self:player(x,y)
    return x,y
end
function C.playerMap()
    return C_Map and C_Map.GetBestMapForUnit and C.number(C_Map.GetBestMapForUnit("player"))
end
local mapPage={}
function mapPage:build(frame)
    self.zone=textAt(frame,20,6,-2,300)
    self.coords=textAt(frame,16,6,-30,300,{.66,.74,.80})
    local holder=CreateFrame("Frame",nil,frame)
    holder:SetPoint("TOPLEFT",6,-64)
    holder:SetSize(564,290)
    self.map=C.newMap(holder,564,290)
    local function control(text,w,offset,fn)
        local b=C.button(frame,text,w,36,function() fn(); C.refresh() end)
        b:SetPoint("TOPRIGHT",-offset,-7)
    end
    control("+",40,6,function() self.map:changeZoom(1.4) end)
    control("-",40,50,function() self.map:changeZoom(1/1.4) end)
    control("Center",84,94,function() self.map:reset() end)
    self.zoomText=textAt(frame,14,350,-46,220,{.68,.76,.80})
end
function mapPage:refresh()
    self.zone:SetText(C.text(GetZoneText and GetZoneText(),"Unknown zone"))
    local id=C.playerMap()
    self.map:prepare(id)
    local x,y=C.playerPosition(id)
    if x and not self.map.manual then self.map:focus(x,y,self.map.zoom,false) end
    x,y=self.map:update(id)
    if C.renderMapOverlays then C.renderMapOverlays(self.map,id) end
    self.coords:SetText(x and string.format("Player position: %.1f, %.1f",x,y) or "Player position unavailable")
    self.zoomText:SetText(string.format("%.1fx  •  Drag to pan",self.map.zoom))
end
C.register("map","Map",mapPage)

list("quests","Quests",function()
    local items={}
    if not C_QuestLog or not C_QuestLog.GetNumQuestLogEntries or not C_QuestLog.GetInfo then return items,"Quest API unavailable" end
    local n=C.number(C_QuestLog.GetNumQuestLogEntries()) or 0
    for i=1,math.min(n,200) do
        local q=C_QuestLog.GetInfo(i)
        if q and C.readable(q.isHeader) and not q.isHeader then
            local details={}
            local questID=C.number(q.questID)
            if questID and C_QuestLog.GetQuestObjectives then
                local objectives=C_QuestLog.GetQuestObjectives(questID) or {}
                for _,obj in ipairs(objectives) do
                    local t=C.text(obj.text)
                    if t~="" then details[#details+1]=t end
                end
            end
            items[#items+1]={C.text(q.title,"Quest"),table.concat(details,"  •  ")}
        end
    end
    return items,#items.." quests • read-only"
end)

list("bags","Bags",function()
    local items,used,total={},0,0
    if not C_Container or not C_Container.GetContainerNumSlots or not C_Container.GetContainerItemInfo then return items,"Bag API unavailable" end
    for bag=0,(NUM_BAG_SLOTS or 4) do
        local n=C.number(C_Container.GetContainerNumSlots(bag)) or 0
        total=total+n
        for slot=1,n do
            local item=C_Container.GetContainerItemInfo(bag,slot)
            if item then
                used=used+1
                local link=C.text(item.hyperlink)
                local name=link:match("|h%[(.-)%]|h") or ("Item "..C.text(item.itemID,"?"))
                items[#items+1]={name.."  ×"..C.text(item.stackCount,"?"),"Bag "..bag.." • Slot "..slot}
            end
        end
    end
    return items,used.." / "..total.." slots • view only; use ControllerForever to manage items"
end)

list("character","Character",function()
    local items={}
    local name=UnitName and UnitName("player")
    local race=UnitRace and UnitRace("player")
    local class=UnitClass and UnitClass("player")
    local level=UnitLevel and UnitLevel("player")
    items[#items+1]={C.text(name,"Character"),"Level "..C.text(level,"?").." "..C.text(race).." "..C.text(class)}
    if GetAverageItemLevel then
        local overall,equipped=GetAverageItemLevel()
        local ilvl=C.number(equipped) or C.number(overall)
        if ilvl then items[#items+1]={"Item level",string.format("%.1f",ilvl)} end
    end
    if GetMoney then
        local copper=C.number(GetMoney())
        if copper then items[#items+1]={"Money",string.format("%dg %ds %dc",math.floor(copper/10000),math.floor(copper/100)%100,copper%100)} end
    end
    for slot=1,19 do
        if slot~=4 and slot~=19 and GetInventoryItemLink then
            local link=C.text(GetInventoryItemLink("player",slot))
            if link~="" then
                items[#items+1]={link:match("|h%[(.-)%]|h") or link,"Equipment slot "..slot}
            end
        end
    end
    local cf=C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("ControllerForever")
    return items,cf and "ControllerForever loaded • controller UI untouched" or "ControllerForever not detected"
end)
