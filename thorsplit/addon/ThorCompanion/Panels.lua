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
    z=clamp(z or self.zoom,1,self.maxZoom or 6)
    if self.cx~=x or self.cy~=y or self.zoom~=z then
        local l,t,s=self:bounds()
        self.cx,self.cy,self.zoom=x,y,z
        local nl,nt,ns=self:bounds()
        if l~=nl or t~=nt or s~=ns then self.dirty=true end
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
    local self=setmetatable({tiles={},exploredTiles={},maxW=maxW,maxH=maxH,zoom=1,cx=50,cy=50,dirty=true},{__index=map})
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
                self:refreshViewport()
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
-- Exploration overlays are separate from base zone art. The final texture
-- in each row/column can be padded to a power of two by the client.
local function padded(n)
    local p=16
    while p<n do p=p*2 end
    return p
end
function map:loadExploration(id)
    self.explored={}
    self.explorationRevision=C.explorationRevision
    local d=self.data
    local api=C_MapExplorationInfo and C_MapExplorationInfo.GetExploredMapTextures
    if not (id and d and api) then return end
    local ok,regions=pcall(api,id)
    if not ok or type(regions)~="table" or not C.readable(regions) then return end
    for _,region in ipairs(regions) do
        local w,h,x,y=C.number(region.textureWidth),C.number(region.textureHeight),
            C.number(region.offsetX),C.number(region.offsetY)
        local files=region.fileDataIDs
        if w and h and x and y and w>0 and h>0 and type(files)=="table" and not region.isShownByMouseOver then
            local cols,rows=math.ceil(w/d.tw),math.ceil(h/d.th)
            if cols*rows<=512 then
                for j=0,rows-1 do
                    for i=0,cols-1 do
                        if #self.explored>=512 then return end
                        local file=files[j*cols+i+1]
                        local pw,ph=math.min(d.tw,w-i*d.tw),math.min(d.th,h-j*d.th)
                        if file and pw>0 and ph>0 then
                            self.explored[#self.explored+1]={file=file,x=x+i*d.tw,y=y+j*d.th,w=pw,h=ph,
                                fw=i==cols-1 and padded(pw) or d.tw,fh=j==rows-1 and padded(ph) or d.th,
                                layer=region.isDrawOnTopLayer and 2 or 1}
                        end
                    end
                end
            end
        end
    end
end
function map:draw()
    for _,tile in pairs(self.tiles) do tile:Hide() end
    for _,tile in pairs(self.exploredTiles) do tile:Hide() end
    self.markerState=nil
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
    local function drawTile(pool,i,file,px,py,pw,ph,fw,fh,sublevel)
        local x0,y0=math.max(px,vx,0),math.max(py,vy,0)
        local x1,y1=math.min(px+pw,w,vx+vw),math.min(py+ph,h,vy+vh)
        if x1<=x0 or y1<=y0 then return end
        local tile=pool[i] or self.art:CreateTexture(nil,"ARTWORK",nil,sublevel)
        pool[i]=tile
        if tile.SetDrawLayer then tile:SetDrawLayer("ARTWORK",sublevel) end
        tile:SetTexture(file)
        tile:ClearAllPoints()
        tile:SetPoint("TOPLEFT",self.art,"TOPLEFT",(x0-vx)*aw/vw,-(y0-vy)*ah/vh)
        tile:SetSize((x1-x0)*aw/vw,(y1-y0)*ah/vh)
        tile:SetTexCoord((x0-px)/fw,(x1-px)/fw,(y0-py)/fh,(y1-py)/fh)
        tile:Show()
    end
    for y=0,d.rows-1 do
        for x=0,d.cols-1 do
            local i=y*d.cols+x+1
            drawTile(self.tiles,i,d.files[i],x*tw,y*th,tw,th,tw,th,0)
        end
    end
    for i,region in ipairs(self.explored or {}) do
        drawTile(self.exploredTiles,i,region.file,region.x,region.y,region.w,region.h,region.fw,region.fh,region.layer)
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
        self:loadExploration(id)
        self:reset()
        self.dirty=true
        self.attempted=true
    elseif self.explorationRevision~=C.explorationRevision then
        self:loadExploration(id)
        self.dirty=true
    end
end
function map:player(x,y)
    local nx,ny=self:normalized(x,y)
    local valid=self.drawn and nx and ny and nx>=0 and nx<=100 and ny>=0 and ny<=100
    local w,h=self.art:GetWidth(),self.art:GetHeight()
    local facing
    if GetPlayerFacing then
        local ok,value=pcall(GetPlayerFacing)
        if ok then facing=C.number(value) end
    end
    local last=self.markerState
    if last and last.valid==valid and last.x==nx and last.y==ny and last.w==w and last.h==h and last.facing==facing then return end
    self.markerState={valid=valid,x=nx,y=ny,w=w,h=h,facing=facing}
    self.marker:Hide()
    for _,line in ipairs(self.arrow) do line:Hide() end
    if not valid then return end
    local px,py=nx*w/100,ny*h/100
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
-- Shared with the continent map (WorldCanvas.lua): the player arrow.
C.mapPlayer=map.player
function map:update(id)
    self:prepare(id)
    if self.dirty then self:draw() end
    local x,y=C.playerPosition(id)
    self:player(x,y)
    return x,y
end
-- Repaint only viewport/marker geometry during interaction; no guide reads.
function map:refreshViewport()
    local changed=self.dirty
    if changed then self:draw() end
    local x,y=C.playerPosition(self.lastID)
    self:player(x,y)
    if changed and C.renderMapOverlays then C.renderMapOverlays(self,self.lastID,true) end
end
function map:live(dt,follow)
    local x,y=C.playerPosition(self.lastID)
    self.cameraElapsed=(self.cameraElapsed or 0)+dt
    -- At 1x, focusing changes only the desired zoom center, not the artwork.
    -- When zoomed, cap costly tile/route repositioning at 10 Hz.
    if follow and not self.manual and x and self.cameraElapsed>=.1 then
        self.cameraElapsed=0
        self:focus(x,y,self.zoom,false)
    end
    if self.dirty then self:refreshViewport() else self:player(x,y) end
end
function C.playerMap()
    return C_Map and C_Map.GetBestMapForUnit and C.number(C_Map.GetBestMapForUnit("player"))
end
local mapPage={}
function mapPage:build(frame)
    self.zone=textAt(frame,20,6,-2,300)
    self.coords=textAt(frame,16,6,-30,300,{.66,.74,.80})
    local holder=CreateFrame("Frame",nil,frame)
    self.holder=holder
    holder:SetPoint("TOPLEFT",6,-64)
    holder:SetSize(564,290)
    self.map=C.newMap(holder,564,290)
    self.map.maxZoom=24
    C.createWorldMapDock(holder,self.map.art,"map")
    if C.newWorldCanvas then
        self.world=C.newWorldCanvas(holder,564,290)
        self.world.art:Hide()
    end
    local level=math.max(self.map.art:GetFrameLevel(),self.world and self.world.art:GetFrameLevel() or 1)+10
    self.mapControls={}
    local function control(text,w,y,size,alpha,bgAlpha,fn)
        local b=C.overlayButton(holder,text,w,28,level,size,fn,alpha,bgAlpha)
        b:SetPoint("TOPRIGHT",holder,"TOPRIGHT",-5,-y)
        self.mapControls[#self.mapControls+1]=b
        return b
    end
    control("Center",76,5,13,nil,nil,function()
        C.mapFocus=nil
        self.map:reset(); self.focusRevision=(self.focusRevision or 0)+1
        if self.worldOn then self.world:frameZone(self.world:zoneFor(C.playerMap()),true); self.world:paint() end
        C.refresh()
    end)
    control("+",28,38,20,.7,.55,function()
        if self.worldOn then self.world:zoomBy(1.4) return end
        if not C.zoomNativeWorldMap(1) then self.map:changeZoom(1.4) end
        C.refresh()
    end)
    control("-",28,70,20,.7,.55,function()
        if self.worldOn then self.world:zoomBy(1/1.4) return end
        if not C.zoomNativeWorldMap(-1) then self.map:changeZoom(1/1.4) end
        C.refresh()
    end)
    self.zoomText=textAt(frame,14,300,-30,270,{.68,.76,.80})
    self:fullMap(false)
end
-- Fill mode (a map that shows its own zone and position): the tab's own
-- lines and buttons make room, leaving eight units clear of the tabs.
-- A docked map ("docked") shows the zone and position itself: drop the
-- tab's own two lines and give the map their room, keeping the buttons.
function mapPage:fullMap(full)
    local extra=C.pageExtra and C.pageExtra() or 0
    if self.full==full and self.extra==extra then return end
    self.full,self.extra=full,extra
    local docked=full=="docked"
    full=full==true
    local H=C.PAGE_H or 396
    self.zone:SetShown(not full and not docked)
    self.coords:SetShown(not full and not docked)
    self.zoomText:SetShown(not full and not docked)
    for _,button in ipairs(self.mapControls) do button:SetShown(not full) end
    -- docked: the map's own window shows zone and position; custom map:
    -- the tab's two lines stay above it.
    local top=(full or docked) and 0 or 58
    self.holder:ClearAllPoints()
    self.holder:SetPoint("TOPLEFT",full and 0 or 6,-top)
    local w=(full and 576 or 564)+extra
    self.holder:SetSize(w,H-top)
    self.map:setSize(w,H-top)
    if self.world then self.world:setSize(w,H-top) end
end
-- The continent map (default; /thorcompanion mapsource native for the
-- game's own map). It shows the whole zone you are in, eases to the next
-- zone when you cross into it, and Center frames your zone again.
-- A place to show instead of following you (Quests > Show on map):
-- C.mapFocus={map=<zone map id>,x=,y= (percent of that map),title=}.
-- Center goes back to following you.
local function zoneToContinent(map,x,y,cid)
    if not (C_Map and C_Map.GetWorldPosFromMapPos and C_Map.GetMapPosFromWorldPos and CreateVector2D) then return end
    local ok,u,v=pcall(function()
        local c,world=C_Map.GetWorldPosFromMapPos(map,CreateVector2D(x/100,y/100))
        if not (c and world) then return end
        local _,pos=C_Map.GetMapPosFromWorldPos(c,world,cid)
        if not pos then return end
        local a,b=pos:GetXY()
        return a*100,b*100
    end)
    if ok then return C.number(u),C.number(v) end
end
function C.showOnMap(map,x,y,title)
    C.mapFocus={map=map,x=x or 50,y=y or 50,title=title,fresh=true}
    if C.selectPage then pcall(C.selectPage,"map") end
end
function mapPage:focusMarker(w,gx,gy,title)
    local t=self.focusPin
    if not t then
        t=w.art:CreateTexture(nil,"OVERLAY",nil,7)
        t:SetTexture("Interface/GossipFrame/ActiveQuestIcon")
        t:SetSize(24,24)
        self.focusPin=t
    end
    local nx,ny=w:normalized(gx,gy)
    if not (nx and ny and nx>=0 and nx<=100 and ny>=0 and ny<=100) then t:Hide() return end
    local aw,ah=w.art:GetWidth(),w.art:GetHeight()
    t:ClearAllPoints()
    t:SetPoint("CENTER",w.art,"TOPLEFT",nx*aw/100,-ny*ah/100)
    t:Show()
end
-- A map of one quest's place, beside the list on a wide screen
-- (Quests.lua): its zone with a mark, and you if you're in that zone.
function C.newPlaceMap(parent,w,h)
    if not C.newWorldCanvas then return end
    local m={world=C.newWorldCanvas(parent,w,h)}
    -- false: a place no continent map has (a dungeon). x, y nil: only the zone.
    function m:show(map,x,y,title,guided)
        local wc=self.world
        local cid=map and C.continentOf(map)
        if not cid then wc.art:Hide() self.key=nil return false end
        wc.art:Show()
        wc:setMap(cid)
        wc.bare=not guided
        local here=C.playerMap()
        wc.playerZone=C.continentOf(here)==cid and wc:zoneFor(here) or nil
        wc.goalZone=wc:zoneFor(map)
        wc.extraZones=wc.goalZone and {wc.goalZone} or {}
        local gx,gy
        if x then gx,gy=zoneToContinent(map,x,y,cid) end
        local key=table.concat({map,tostring(x),tostring(y),title or ""},":")
        local fresh=key~=self.key
        -- (another quest: the view goes there; otherwise it stays as you left it)
        if fresh then
            self.key=key; wc.handUntil=nil; wc.zoomTo=nil
            local px,py
            if wc.playerZone and wc.playerZone==wc.goalZone then px,py=C.playerPosition(cid) end
            if gx and px then wc:aim(px,py,gx,gy,true,true) else wc:frameZone(wc.goalZone,true) end
        end
        self.gx,self.gy,self.title=gx,gy,title
        wc:update()
        C.renderMapOverlays(wc,cid)
        wc.markerState=nil
        wc:player()
        self:mark()
        return true
    end
    -- (the line at the bottom left, wrapped where the map ends)
    function m:say(text)
        local info=self.world.info
        if self.said==text then return end
        self.said=text
        info:SetWidth(0); info:SetWordWrap(true); info:SetJustifyH("LEFT")
        self.world:setInfo(text)
        if info:GetStringWidth()>w-24 then info:SetWidth(w-24) end
    end
    function m:mark()
        if self.gx and self.gy then mapPage.focusMarker(self,self.world,self.gx,self.gy,self.title)
        elseif self.focusPin then self.focusPin:Hide() end
    end
    m.world.onStep=function() m:mark() end
    function m:live(dt) if self.key then self.world:live(dt); self:mark() end end
    return m
end
function mapPage:worldMap(id)
    local w=self.world
    if not self.worldOn then
        self.worldOn=true
        if C.releaseWorldMap then C.releaseWorldMap() end
        self.map.art:Hide()
        w.art:Show()
        self.shownZone=nil
    end
    self:fullMap("docked")
    for _,button in ipairs(self.mapControls) do button:Show() end
    local f=C.mapFocus
    local cid=C.continentOf(id)
    local fcid=f and C.continentOf(f.map)
    if f and fcid then
        -- a quest's place: its continent, framed with you if you're there
        w:setMap(fcid)
        local gx,gy=zoneToContinent(f.map,f.x,f.y,fcid)
        local px,py
        if cid==fcid then px,py=C.playerPosition(fcid) end
        w.playerZone=w:zoneFor(id)
        w.goalZone=w:zoneFor(f.map)
        local zones={}
        if w.playerZone and cid==fcid then zones[1]=w.playerZone end
        if w.goalZone and w.goalZone~=zones[1] then zones[#zones+1]=w.goalZone end
        w.extraZones=zones
        local snap=f.fresh; f.fresh=nil
        w:aim(px,py,gx,gy,true,snap)
        w:update()
        C.renderMapOverlays(w,fcid)
        w.markerState=nil
        w:player()
        if gx and gy then self:focusMarker(w,gx,gy,f.title) end
        w:setInfo((f.title or "Quest").."  ·  Center: back to you")
        self.shownZone=nil
        return
    end
    if self.focusPin then self.focusPin:Hide() end
    w:setMap(cid)
    local zone=cid and w:zoneFor(id)
    w.playerZone=zone
    w.extraZones=zone and {zone} or {}
    if zone and zone~=self.shownZone then
        -- first show (or another continent): jump; walking into a zone: ease
        w:frameZone(zone,self.shownZone==nil or w.snap)
        self.shownZone=zone
    elseif not zone and cid and w.snap then
        w.snap=nil; w:setView(50,50,1)
    end
    w:update()
    C.renderMapOverlays(w,cid)
    w.markerState=nil
    w:player()
    local x,y=C.playerPosition(id)
    w:setInfo(x and string.format("%.1f, %.1f",x,y) or "")
end
function mapPage:refresh()
    self.zone:SetText(C.text(GetZoneText and GetZoneText(),"Unknown zone"))
    local id=C.playerMap()
    if self.world and C.db and C.db.guideMap~="native" and C.continentOf(id) then
        self:worldMap(id)
        return
    end
    if self.worldOn then
        self.worldOn=false
        self.world.art:Hide()
        self.map.art:Show()
    end
    local x,y=C.playerPosition(id)
    local key="map:"..tostring(id)..":"..tostring(self.focusRevision or 0)
    if C.syncWorldMap(id,x,y,1,key,"map") then
        self.coords:SetText(x and string.format("Player position: %.1f, %.1f",x,y) or "Player position unavailable")
        local provider,kind=C.worldMapProvider()
        local full=kind=="pad" or "docked"
        local changed=self.full~=full
        self:fullMap(full)
        self.zoomText:SetText(full and "" or provider.." world map")
        if not changed or C.syncWorldMap(id,x,y,1,key,"map") then return end
    end
    self:fullMap(false)
    self.map:prepare(id)
    if x and not self.map.manual then self.map:focus(x,y,self.map.zoom,false) end
    x,y=self.map:update(id)
    if C.renderMapOverlays then C.renderMapOverlays(self.map,id) end
    self.coords:SetText(x and string.format("Player position: %.1f, %.1f",x,y) or "Player position unavailable")
    self.zoomText:SetText(C.worldMapDockStatus() or string.format("%.1fx  •  Drag to pan",self.map.zoom))
end
function mapPage:live(dt)
    if self.worldOn then self.world:live(dt)
    elseif not C.nativeWorldMapActive() then self.map:live(dt,true) end
end
C.register("map","Map",mapPage)

-- (The Quests tab is Quests.lua.)

-- (The Character tab is Character.lua.)

