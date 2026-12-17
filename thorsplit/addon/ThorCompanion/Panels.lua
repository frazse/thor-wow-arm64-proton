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

-- Shared map renderer: both tabs own their own artwork and player marker.
local map={}
function C.newMap(parent,maxW,maxH)
    local self=setmetatable({tiles={},maxW=maxW,maxH=maxH},{__index=map})
    self.art=CreateFrame("Frame",nil,parent)
    self.art:SetPoint("CENTER",parent,"CENTER")
    self.art:SetSize(maxW,maxH)
    C.fill(self.art,.085,.12,.16)
    self.note=C.label(self.art,15)
    self.note:SetPoint("CENTER")
    self.note:SetText("Map unavailable")
    self.marker=self.art:CreateTexture(nil,"OVERLAY",nil,7)
    self.marker:SetColorTexture(.3,.88,1,1)
    self.marker:SetSize(9,9)
    self.marker:Hide()
    return self
end
function map:draw(id)
    for _,tile in ipairs(self.tiles) do tile:Hide() end
    self.marker:Hide()
    self.drawn=false
    self.note:SetText("Map artwork unavailable")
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
    local k=math.min(self.maxW/w,self.maxH/h)
    self.art:SetSize(w*k,h*k)
    for y=0,rows-1 do
        for x=0,cols-1 do
            local i=y*cols+x+1
            local tile=self.tiles[i] or self.art:CreateTexture(nil,"ARTWORK")
            self.tiles[i]=tile
            local cw,ch=math.min(tw,w-x*tw),math.min(th,h-y*th)
            tile:SetTexture(files[i])
            tile:ClearAllPoints()
            tile:SetPoint("TOPLEFT",self.art,"TOPLEFT",x*tw*k,-y*th*k)
            tile:SetSize(cw*k,ch*k)
            tile:SetTexCoord(0,cw/tw,0,ch/th)
            tile:Show()
        end
    end
    self.note:SetText("")
    self.drawn=true
end
function map:update(id)
    if id~=self.lastID or not self.attempted then
        self.lastID=id
        self.attempted=false
        self:draw(id)
        self.attempted=true
    end
    self.marker:Hide()
    local pos=id and C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(id,"player")
    if pos and C.readable(pos) then
        local x,y=pos:GetXY()
        x,y=C.number(x),C.number(y)
        if x and y and x>=0 and x<=1 and y>=0 and y<=1 then
            if self.drawn then
                self.marker:ClearAllPoints()
                self.marker:SetPoint("CENTER",self.art,"TOPLEFT",x*self.art:GetWidth(),-y*self.art:GetHeight())
                self.marker:Show()
            end
            return x*100,y*100
        end
    end
end
function C.playerMap()
    return C_Map and C_Map.GetBestMapForUnit and C.number(C_Map.GetBestMapForUnit("player"))
end
local mapPage={}
function mapPage:build(frame)
    self.zone=textAt(frame,20,6,-2,564)
    self.coords=textAt(frame,16,6,-30,564,{.66,.74,.80})
    local holder=CreateFrame("Frame",nil,frame)
    holder:SetPoint("TOPLEFT",6,-64)
    holder:SetSize(564,290)
    self.map=C.newMap(holder,564,290)
end
function mapPage:refresh()
    self.zone:SetText(C.text(GetZoneText and GetZoneText(),"Unknown zone"))
    local x,y=self.map:update(C.playerMap())
    self.coords:SetText(x and string.format("Player position: %.1f, %.1f",x,y) or "Player position unavailable")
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
