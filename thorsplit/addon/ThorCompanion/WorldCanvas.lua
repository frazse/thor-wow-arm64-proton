-- ThorCompanion's own continent map for the Guide: every zone of the
-- continent drawn in one picture, so the view can zoom smoothly from a few
-- yards to the whole continent with no map switches.
--
-- Picture: the continent's own art underneath; on top of it each zone's
-- own map art (its base art, which shows unexplored ground fogged, as the
-- game's map does) and its explored-area art, placed at the zone's
-- rectangle on the continent (C_Map.GetMapRectOnMap). Zone art fades in
-- as a zone grows on screen. Positions are continent map
-- coordinates in percent (0..100), the same units as the Guide's overlays,
-- so its pins, areas and route draw here unchanged.
--
-- Like the small map in Panels.lua, textures are cropped to the viewport
-- with texture coordinates; no frame larger than the viewport is made.
local _, C = ...
local canvas={}
canvas.__index=canvas

local CONTINENT=Enum and Enum.UIMapType and Enum.UIMapType.Continent or 2
local ZONE=Enum and Enum.UIMapType and Enum.UIMapType.Zone or 3
local DETAIL_FROM,DETAIL_FULL=140,260 -- zone width on screen where its art fades in
local CITY_AREA=30   -- zones smaller than this (percent^2 of continent) draw above others
local MARGIN=48      -- screen units kept clear around player and goal
local SPEED=3        -- higher: the view catches up faster
local ZOOM_SPEED=14  -- snappy log-space glide for wheel / +/- zoom
local ZOOM_MAX=220   -- 1 = whole continent width in the box
local HAND=4         -- seconds a touch or +/- holds the view
local TILE_YARDS=1600/3
local CONT_INST={[1415]=0,[1414]=1}
local UNDERGROUND={[1455]=true,[1458]=true}
local MINI_TINT={.98,.95,.88}
canvas.MARGIN,canvas.SPEED=MARGIN,SPEED

local function clamp(v,lo,hi) return math.max(lo,math.min(hi,v)) end
local function now() return GetTime and C.number(GetTime()) or 0 end

-- The continent a map belongs to (itself, or a parent), or nil for maps
-- above continents and maps not placed on one.
function C.continentOf(id)
    for _=1,10 do
        id=C.number(id)
        local info=id and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(id)
        if not info then return end
        local kind=C.number(info.mapType)
        if kind==CONTINENT then return id end
        if not kind or kind<CONTINENT then return end
        id=info.parentMapID
    end
end

local function artLayer(id)
    local layers=C_Map and C_Map.GetMapArtLayers and C_Map.GetMapArtLayers(id)
    local L=layers and layers[1]
    if not L then return end
    local w,h,tw,th=C.number(L.layerWidth),C.number(L.layerHeight),C.number(L.tileWidth),C.number(L.tileHeight)
    if not (w and h and tw and th) or math.min(w,h,tw,th)<=0 then return end
    return {w=w,h=h,tw=tw,th=th}
end
local function baseArt(id)
    local d=artLayer(id)
    if not d then return end
    d.cols,d.rows=math.ceil(d.w/d.tw),math.ceil(d.h/d.th)
    if d.cols*d.rows>64 then return end
    local files=C_Map.GetMapArtLayerTextures and C_Map.GetMapArtLayerTextures(id,1)
    if not files or #files<d.cols*d.rows then return end
    d.files=files
    return d
end
-- The last texture of a row or column may be padded to a power of two.
local function padded(n)
    local p=16
    while p<n do p=p*2 end
    return p
end
-- Explored areas from the game; seen: every texture file among them, to
-- tell which areas of the full table (Overlays.lua) are explored.
local function exploredArt(id,d)
    local out,seen={},{}
    local api=C_MapExplorationInfo and C_MapExplorationInfo.GetExploredMapTextures
    if not api then return out,seen end
    local ok,regions=pcall(api,id)
    if not ok or type(regions)~="table" or not C.readable(regions) then return out,seen end
    for _,region in ipairs(regions) do
        local w,h,x,y=C.number(region.textureWidth),C.number(region.textureHeight),
            C.number(region.offsetX),C.number(region.offsetY)
        local files=region.fileDataIDs
        if type(files)=="table" then
            for _,file in ipairs(files) do if C.number(file) then seen[file]=true end end
        end
        if w and h and x and y and w>0 and h>0 and type(files)=="table" and not region.isShownByMouseOver then
            local cols,rows=math.ceil(w/d.tw),math.ceil(h/d.th)
            for j=0,rows-1 do
                for i=0,cols-1 do
                    if #out>=512 then return out,seen end
                    local file=files[j*cols+i+1]
                    local pw,ph=math.min(d.tw,w-i*d.tw),math.min(d.th,h-j*d.th)
                    if file and pw>0 and ph>0 then
                        out[#out+1]={file=file,x=x+i*d.tw,y=y+j*d.th,w=pw,h=ph,
                            fw=i==cols-1 and padded(pw) or d.tw,fh=j==rows-1 and padded(ph) or d.th,
                            top=region.isDrawOnTopLayer and 1 or 0}
                    end
                end
            end
        end
    end
    return out,seen
end
-- Every area of a zone from the game's own data (Overlays.lua), with the
-- explored ones marked. nil when there is no data for this zone's art.
local function allAreas(id,d,seen)
    local data=C.OVERLAYS
    if not data then return end
    local art
    if C_Map.GetMapArtID then
        local ok,value=pcall(C_Map.GetMapArtID,id)
        art=ok and C.number(value) or nil
    end
    art=art or (C.OVERLAY_ART and C.OVERLAY_ART[id])
    local list=art and data[art]
    if not list then return end
    local out={}
    for _,o in ipairs(list) do
        local x,y,w,h,cols,rows,files=o[1],o[2],o[3],o[4],o[5],o[6],o[7]
        local explored=files[1] and seen[files[1]] or false
        for j=0,rows-1 do
            for i=0,cols-1 do
                local file=files[j*cols+i+1]
                local pw,ph=math.min(d.tw,w-i*d.tw),math.min(d.th,h-j*d.th)
                if file and file~=0 and pw>0 and ph>0 and #out<1024 then
                    out[#out+1]={file=file,x=x+i*d.tw,y=y+j*d.th,w=pw,h=ph,
                        fw=i==cols-1 and padded(pw) or d.tw,fh=j==rows-1 and padded(ph) or d.th,
                        top=0,fog=not explored}
                end
            end
        end
    end
    return out
end
-- Unexplored areas: drawn with this tint, or hidden ("off").
-- /thorcompanion fog on|off|<r> <g> <b>
local FOG={.5,.5,.5}
local function fogColor()
    local f=C.db and C.db.fog
    if f=="off" then return end
    if type(f)=="table" and C.number(f[1]) and C.number(f[2]) and C.number(f[3]) then return f end
    return FOG
end
local function rectOn(zone,cid)
    local fn=C_Map and C_Map.GetMapRectOnMap
    if not fn then return end
    local ok,x0,x1,y0,y1=pcall(fn,zone,cid)
    x0,x1,y0,y1=C.number(x0),C.number(x1),C.number(y0),C.number(y1)
    if not ok or not (x0 and x1 and y0 and y1) or x1<=x0 or y1<=y0 then return end
    return x0*100,x1*100,y0*100,y1*100
end

local all={}
-- After a fog setting change: draw every continent map again.
function C.redrawWorldMaps()
    for _,m in ipairs(all) do
        m.dirty=true
        if m.art:IsVisible() then m:paint() end
    end
end
function C.newWorldCanvas(parent,w,h)
    local self=setmetatable({w=w,h=h,cx=50,cy=50,z=1,zones={},basePool={},miniPool={},indoorPool={},dirty=true,arrow={}},canvas)
    all[#all+1]=self
    local art=CreateFrame("Frame",nil,parent)
    self.art=art
    art:SetPoint("CENTER",parent,"CENTER")
    art:SetSize(w,h)
    if art.SetClipsChildren then pcall(art.SetClipsChildren,art,true) end
    self.back=C.fill(art,.075,.08,.09)
    self.caveDim=art:CreateTexture(nil,"ARTWORK",nil,4)
    self.caveDim:SetColorTexture(.05,.035,.02,1)
    self.caveDim:SetAllPoints(art)
    self.caveDim:Hide()
    self.note=C.label(art,15)
    self.note:SetPoint("CENTER")
    self.note:SetText("Map unavailable")
    -- Zone under the middle of the view, top left.
    self.nameBg=art:CreateTexture(nil,"OVERLAY",nil,6)
    self.nameBg:SetColorTexture(0,0,0,.55)
    self.name=C.label(art,15,{.92,.86,.66})
    self.name:SetPoint("TOPLEFT",art,"TOPLEFT",8,-6)
    self.name:SetDrawLayer("OVERLAY",7)
    self.nameBg:SetPoint("TOPLEFT",self.name,"TOPLEFT",-5,4)
    self.nameBg:SetPoint("BOTTOMRIGHT",self.name,"BOTTOMRIGHT",5,-4)
    -- Optional line bottom left (the Map tab's player position).
    self.infoBg=art:CreateTexture(nil,"OVERLAY",nil,6)
    self.infoBg:SetColorTexture(0,0,0,.55)
    self.info=C.label(art,14,{.80,.86,.90})
    self.info:SetPoint("BOTTOMLEFT",art,"BOTTOMLEFT",8,6)
    self.info:SetDrawLayer("OVERLAY",7)
    self.infoBg:SetPoint("TOPLEFT",self.info,"TOPLEFT",-5,4)
    self.infoBg:SetPoint("BOTTOMRIGHT",self.info,"BOTTOMRIGHT",5,-4)
    self.infoBg:Hide()
    self.marker=art:CreateTexture(nil,"OVERLAY",nil,7)
    self.marker:SetColorTexture(.3,.88,1,1)
    self.marker:SetSize(9,9)
    self.marker:Hide()
    art:EnableMouse(true)
    art:EnableMouseWheel(true)
    art:SetScript("OnMouseWheel",function(_,d) self:zoomBy(d>0 and 1.4 or 1/1.4) end)
    local function stop(f) f:SetScript("OnUpdate",nil) end
    local downX,downY,moved
    art:SetScript("OnHide",stop)
    art:SetScript("OnMouseUp",function(f,button)
        stop(f)
        if button=="LeftButton" and moved and moved<=10 and GetCursorPosition and f.GetLeft and f.GetTop then
            local scale=f:GetEffectiveScale()
            local cx,cy=GetCursorPosition()
            if scale and scale>0 and cx and cy then
                self:tap(cx/scale-f:GetLeft(),f:GetTop()-cy/scale)
            end
        end
        downX,downY,moved=nil,nil,nil
    end)
    art:SetScript("OnMouseDown",function(f,button)
        if button~="LeftButton" or not GetCursorPosition then return end
        local x,y=GetCursorPosition()
        downX,downY,moved=x,y,0
        f:SetScript("OnUpdate",function()
            if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then stop(f); return end
            local nx,ny=GetCursorPosition()
            local scale=f:GetEffectiveScale()
            if scale>0 and (nx~=x or ny~=y) then
                moved=(moved or 0)+(math.abs(nx-x)+math.abs(ny-y))/scale
                if moved>4 then self:pan((nx-x)/scale,(ny-y)/scale) end
            end
            x,y=nx,ny
        end)
    end)
    return self
end

-- Size of the continent picture in its own pixels (the aspect for spans).
function canvas:dims()
    local b=self.base
    if b then return b.w,b.h end
    return 1002,668
end
function canvas:spans(z)
    local lw,lh=self:dims()
    z=z or self.z
    local sx=100/z
    return sx,(lw/z*self.h/self.w)/lh*100
end
-- The part of the continent the view may show: the zones' rectangles
-- (plus a small margin), so the continent picture's parchment frame stays
-- out of sight. The whole continent when it has no zones.
function canvas:area()
    return self.box or {x0=0,x1=100,y0=0,y1=100}
end
function canvas:zoomRange()
    local b=self:area()
    local lw,lh=self:dims()
    local bw,bh=(b.x1-b.x0)/100*lw,(b.y1-b.y0)/100*lh
    return math.min(lw/bw,lw*self.h/(self.w*bh)),ZOOM_MAX
end
function canvas:clampView(x,y,z)
    local lo,hi=self:zoomRange()
    z=clamp(z,lo,hi)
    local sx,sy=self:spans(z)
    local b=self:area()
    x=sx>=b.x1-b.x0 and (b.x0+b.x1)/2 or clamp(x,b.x0+sx/2,b.x1-sx/2)
    y=sy>=b.y1-b.y0 and (b.y0+b.y1)/2 or clamp(y,b.y0+sy/2,b.y1-sy/2)
    return x,y,z
end
function canvas:bounds()
    local sx,sy=self:spans()
    return self.cx-sx/2,self.cy-sy/2,sx,sy
end
-- Continent percent -> percent of the viewport (what the overlays use).
function canvas:normalized(x,y)
    if not x or not y then return end
    local l,t,sx,sy=self:bounds()
    return (x-l)*100/sx,(y-t)*100/sy
end
function canvas:setView(x,y,z)
    x,y,z=self:clampView(x,y,z)
    if x~=self.cx or y~=self.cy or z~=self.z then
        self.cx,self.cy,self.z=x,y,z
        self.dirty=true
    end
end
function canvas:setSize(w,h)
    if w~=self.w or h~=self.h then
        self.w,self.h=w,h
        self.art:SetSize(w,h)
        self.dirty=true
    end
end
-- Hand input: pan, wheel and +/- hold the view for HAND seconds.
function canvas:hold() self.handUntil=now()+HAND end
function canvas:pan(dx,dy)
    local sx,sy=self:spans()
    self:hold()
    self:setView(self.cx-dx/self.w*sx,self.cy+dy/self.h*sy,self.z)
    self:paint()
end
function canvas:zoomBy(f)
    self:hold()
    local lo,hi=self:zoomRange()
    self.zoomTo=clamp((self.zoomTo or self.z)*f,lo,hi)
end
-- The terrain whenever it can be: the painted maps only show while a whole
-- zone (not a city) is in view. Once it's the terrain, zooming in never
-- brings them back: a flight crosses borders, and a small zone may fit where
-- a big one didn't. Zooming out past where it came does, and so does framing
-- a zone on the Map tab. TERRAIN_MAX: tiles in view, beyond it too many.
local TERRAIN_MAX=150
local function terrain(w)
    local mg=w.mini
    if not (C.db and C.db.detailMap~=false and w.cid and CONT_INST[w.cid] and mg and mg.tiles) then w.terrainZ=nil return false end
    local l,t,sx,sy=w:bounds()
    if sx/mg.tw*sy/mg.th>TERRAIN_MAX then w.terrainZ=nil return false end
    local whole=false
    for _,zone in ipairs(w.zones) do
        if zone.area>=CITY_AREA and zone.x0>=l and zone.x1<=l+sx and zone.y0>=t and zone.y1<=t+sy then whole=true break end
    end
    if whole and (w.mode=="Zone" or not w.terrainZ or w.z<w.terrainZ*.95) then w.terrainZ=nil return false end
    if not whole then w.terrainZ=math.min(w.terrainZ or w.z,w.z) end
    return true
end
-- How much of the terrain shows, 0 to .92: faded over by canvas:live, at
-- once on a map that isn't moving by itself.
function C.worldDetailAlpha(w)
    w.wantMix=terrain(w) and 1 or 0
    if not (w.mix and w.liveAt and now()-w.liveAt<.5) or w.single then w.mix=w.wantMix end
    return w.mix*.92
end

function canvas:setInfo(text)
    text=text or ""
    if self.info:GetText()~=text then self.info:SetText(text) end
    self.infoBg:SetShown(text~="")
end
function canvas:hideZone(zone)
    for _,t in ipairs(zone.pool) do t:Hide() end
    for _,t in ipairs(zone.basePool) do t:Hide() end
end
local function miniGrid(cid)
    local inst=CONT_INST[cid]
    local tiles=inst and C.MINIMAP_TILES and C.MINIMAP_TILES[inst]
    if not (inst and C_Map and C_Map.GetMapPosFromWorldPos and CreateVector2D) then return nil end
    if not tiles and not (C.CAVE_MINIMAP and C.CAVE_MINIMAP[inst]) and not C.CITY_MINIMAP then return nil end
    local fn=C_Map.GetMapPosFromWorldPos
    local ok0,_,p0=pcall(fn,inst,CreateVector2D(0,0),cid)
    local ok1,_,p1=pcall(fn,inst,CreateVector2D(-TILE_YARDS,-TILE_YARDS),cid)
    if not (ok0 and ok1 and p0 and p1 and p0.GetXY and p1.GetXY) then return nil end
    local u0,v0=p0:GetXY()
    local u1,v1=p1:GetXY()
    u0,v0,u1,v1=C.number(u0),C.number(v0),C.number(u1),C.number(v1)
    if not (u0 and v0 and u1 and v1) then return nil end
    local tw,th=(u1-u0)*100,(v1-v0)*100
    if tw<=0 or th<=0 then return nil end
    return {inst=inst,tiles=tiles,ox=u0*100,oy=v0*100,tw=tw,th=th,ku=tw/TILE_YARDS,kv=th/TILE_YARDS}
end
local function convertPics(mg,pics)
    if type(pics)~="table" then return {} end
    local out={}
    for i=1,#pics,7 do
        local file,cx,cy,side,rot,u1,v0=pics[i],pics[i+1],pics[i+2],pics[i+3],pics[i+4],pics[i+5],pics[i+6]
        if file and cx and cy and side and side>0 then
            out[#out+1]={
                file=file,
                cu=mg.ox-cy*mg.ku,
                cv=mg.oy-cx*mg.kv,
                hu=(side/2)*mg.ku,
                hv=(side/2)*mg.kv,
                rot=rot or 0,
                u1=u1 or 1,
                v0=v0 or 0,
            }
        end
    end
    return out
end
local function buildGroups(mg,list)
    if type(list)~="table" then return nil end
    local out={}
    for _,e in ipairs(list) do
        local x0,x1=mg.ox-e[4]*mg.ku,mg.ox-e[2]*mg.ku
        local y0,y1=mg.oy-e[3]*mg.kv,mg.oy-e[1]*mg.kv
        if x1>x0 and y1>y0 then
            out[#out+1]={x0=x0,x1=x1,y0=y0,y1=y1,pics=convertPics(mg,e[5])}
        end
    end
    return out
end
local function buildIndoor(mg)
    if not mg then return nil,nil,nil end
    local caves=buildGroups(mg,C.CAVE_MINIMAP and C.CAVE_MINIMAP[mg.inst])
    local buildings=buildGroups(mg,C.BUILDING_MINIMAP and C.BUILDING_MINIMAP[mg.inst])
    local cities
    if type(C.CITY_MINIMAP)=="table" then
        for mapID,e in pairs(C.CITY_MINIMAP) do
            if e[1]==mg.inst then
                cities=cities or {}
                local x0,x1=mg.ox-e[5]*mg.ku,mg.ox-e[3]*mg.ku
                local y0,y1=mg.oy-e[4]*mg.kv,mg.oy-e[2]*mg.kv
                cities[mapID]={x0=x0,x1=x1,y0=y0,y1=y1,pics=convertPics(mg,e[6])}
            end
        end
    end
    return caves,buildings,cities
end
local function indoorHit(b,px,py,pad)
    if not (px and py) or px<b.x0-pad or px>b.x1+pad or py<b.y0-pad or py>b.y1+pad then return nil end
    local bestD2
    for _,p in ipairs(b.pics) do
        local dx,dy=px-p.cu,py-p.cv
        local rx,ry=p.hu*1.05+pad,p.hv*1.05+pad
        if math.abs(dx)<=rx and math.abs(dy)<=ry then
            local d2=dx*dx+dy*dy
            if not bestD2 or d2<bestD2 then bestD2=d2 end
        end
    end
    return bestD2
end
local function matchIndoor(self,px,py)
    if not (px and py and self.mini) then return nil end
    local pad=4*self.mini.ku
    local best,bestD2
    for _,list in ipairs({self.caves,self.buildings}) do
        if list then
            for _,b in ipairs(list) do
                local d2=indoorHit(b,px,py,pad)
                if d2 and (not bestD2 or d2<bestD2) then best,bestD2=b,d2 end
            end
        end
    end
    return best
end
-- Does the game's minimap draw an indoor map now? It keeps one zoom for
-- indoors and one for outdoors, so whichever its zoom follows is where it
-- thinks you are. IsIndoors alone misses tunnels you can ride through.
local mapInside
local areaStamp=0 -- (goes up with every new area name)
local function cvarNumber(name)
    local get=C_CVar and C_CVar.GetCVar or GetCVar
    local ok,v=pcall(get,name)
    return ok and tonumber(C.text(v)) or nil
end
local function readInside()
    local m=_G.Minimap
    if not (m and m.GetZoom and m.SetZoom) then return end
    local ok,zoom=pcall(m.GetZoom,m)
    zoom=ok and C.number(zoom)
    local out,inn=cvarNumber("minimapZoom"),cvarNumber("minimapInsideZoom")
    if not (zoom and out and inn) then return end
    if out~=inn then
        mapInside=zoom==inn
        return
    end
    -- both alike: move the zoom one step, see which one follows, put it back
    local step=zoom>0 and zoom-1 or zoom+1
    if not pcall(m.SetZoom,m,step) then return end
    local inn2,out2=cvarNumber("minimapInsideZoom"),cvarNumber("minimapZoom")
    pcall(m.SetZoom,m,zoom)
    if inn2~=out2 then mapInside=inn2==step end
end
C.readMapInside=readInside
do
    local ev=CreateFrame("Frame")
    for _,e in ipairs({"MINIMAP_UPDATE_ZOOM","ZONE_CHANGED","ZONE_CHANGED_INDOORS","PLAYER_ENTERING_WORLD"}) do pcall(ev.RegisterEvent,ev,e) end
    ev:SetScript("OnEvent",function(_,event)
        if event=="PLAYER_ENTERING_WORLD" then mapInside=nil end
        if event~="MINIMAP_UPDATE_ZOOM" then areaStamp=areaStamp+1 end
        readInside()
    end)
end
-- Indoors for this map: the game says so, or you stand on a place we have
-- a floor plan of and the minimap is drawing an indoor map. The hidden
-- minimap may not keep up, so it's let out for a moment to be asked: at once
-- when something changed (onto a floor plan, out of "indoors", a new area
-- name), about once a second while you walk there, seldom while you stand.
-- Until it answers the map stays as it is.
local PEEK_MIN,PEEK_WALK,PEEK_REST,WALKED=.3,1,5,3
function canvas:inside()
    if IsIndoors and IsIndoors() then self.wasIn=true; self.insideNow=true; return true end
    if not (self.mini and C.db and C.db.detailMap~=false) then self.wasIn=nil; self.insideNow=false; return false end
    local n=now()
    if self.insideAt and n-self.insideAt<.1 and not self.wasIn and self.insideNow~=nil then return self.insideNow end
    self.insideAt=n
    local px,py=C.playerPosition(self.cid)
    local hit=matchIndoor(self,px,py)
    if not hit then self.wasIn=nil; self.askedHit=nil; self.insideNow=false; return false end
    local m=_G.Minimap
    if m and m.IsVisible and m:IsVisible() and not self.peeking then
        -- (reading may take a step of its zoom and back: on a change, else
        -- once a second, not on every look)
        if hit~=self.askedHit or areaStamp~=self.askedStamp or self.wasIn or n-(self.readAt or -9)>=1 then
            readInside(); self.readAt=n
        end
        self.wasIn=nil; self.askedHit=hit; self.askedStamp=areaStamp; self.insideNow=mapInside==true
        return self.insideNow
    end
    local since=n-(self.peekAt or -PEEK_REST)
    local changed=self.wasIn or hit~=self.askedHit or areaStamp~=self.askedStamp
    local ax,ay=self.askedX,self.askedY
    local walked=not ax or ((px-ax)/self.mini.ku)^2+((py-ay)/self.mini.kv)^2>=WALKED*WALKED
    if (changed and since>=PEEK_MIN) or (walked and since>=PEEK_WALK) or since>=PEEK_REST then
        self.peeking=true
        if C.peekMinimap and C.peekMinimap(function()
            self.peeking=nil
            readInside(); self.insideNow=mapInside==true
        end) then
            self.peekAt=n; self.askedX,self.askedY=px,py
            self.askedHit=hit; self.askedStamp=areaStamp; self.wasIn=nil
        else
            -- (it can't be asked in combat: then the game's own word counts)
            self.peeking=nil
            if self.wasIn then self.insideNow=false; self.wasIn=nil end
        end
    end
    return self.insideNow==true
end
-- /thorcompanion indoor: what decides the indoor map here, to the log
function C.indoorLog()
    ThorCompanionAccountDB=ThorCompanionAccountDB or {}
    local log={}; ThorCompanionAccountDB.log=log
    local function say(t)
        log[#log+1]=t
        if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cff7fd4f5ThorCompanion|r "..t) end
    end
    local function try(f) local ok,v=pcall(f); return ok and tostring(v) or "?" end
    say("indoor "..date("%Y-%m-%d %H:%M:%S").." "..C.text(GetZoneText and GetZoneText()).." / "..C.text(GetSubZoneText and GetSubZoneText()))
    readInside()
    say("IsIndoors="..try(function() return IsIndoors() end).." IsOutdoors="..try(function() return IsOutdoors() end)
        .." minimap="..tostring(mapInside).." visible="..try(function() return Minimap:IsVisible() end)
        .." zoom="..try(function() return Minimap:GetZoom() end).." out="..tostring(cvarNumber("minimapZoom")).." in="..tostring(cvarNumber("minimapInsideZoom")))
    if UnitPosition then
        local ok,a,b,_,inst=pcall(UnitPosition,"player")
        say("world="..(ok and C.number(a) and C.number(b) and ("%.0f, %.0f inst %s"):format(a,b,tostring(inst)) or "?"))
    end
    for i,w in ipairs(all) do
        if w.cid and w.mini then
            local px,py=C.playerPosition(w.cid)
            local hit=matchIndoor(w,px,py)
            local sx,sy=w:spans()
            say(("map %d: cid=%s plan=%s far=%s drawn=%s"):format(i,tostring(w.cid),hit and #hit.pics or "none",
                hit and ("%.1f"):format(math.min(sx/(hit.x1-hit.x0),sy/(hit.y1-hit.y0))) or "-",tostring(w.activeIndoor~=nil)))
        end
    end
end
function canvas:setMap(cid)
    if cid==self.cid and self.explorationRevision==C.explorationRevision then return end
    if cid~=self.cid then
        for _,zone in ipairs(self.zones) do self:hideZone(zone) end
        self.cid=cid
        self.terrainZ,self.mix=nil,nil
        self.base=cid and baseArt(cid)
        self.mini=cid and miniGrid(cid)
        self.caves,self.buildings,self.cityMinimap=buildIndoor(self.mini)
        self.activeIndoor=nil
        self.lastIndoors=nil
        self.zones={}
        local kids=cid and C_Map.GetMapChildrenInfo and C_Map.GetMapChildrenInfo(cid,ZONE,false)
        for _,kid in ipairs(type(kids)=="table" and kids or {}) do
            local id=C.number(kid.mapID)
            local x0,x1,y0,y1
            if id then x0,x1,y0,y1=rectOn(id,cid) end
            local d=x0 and artLayer(id)
            if d then
                self.zones[#self.zones+1]={id=id,name=C.text(kid.name),x0=x0,x1=x1,y0=y0,y1=y1,d=d,
                    base=baseArt(id),area=(x1-x0)*(y1-y0),pool={},basePool={}}
            end
        end
        -- Big zones first; cities and other small maps above them.
        table.sort(self.zones,function(a,b) return a.area>b.area end)
        local box
        for _,z in ipairs(self.zones) do
            box=box or {x0=z.x0,x1=z.x1,y0=z.y0,y1=z.y1}
            box.x0,box.x1=math.min(box.x0,z.x0),math.max(box.x1,z.x1)
            box.y0,box.y1=math.min(box.y0,z.y0),math.max(box.y1,z.y1)
        end
        if box then
            box.x0,box.x1=math.max(0,box.x0-2),math.min(100,box.x1+2)
            box.y0,box.y1=math.max(0,box.y0-2),math.min(100,box.y1+2)
        end
        self.box=box
        self.snap=true
    end
    for _,zone in ipairs(self.zones) do
        local seen
        zone.explored,seen=exploredArt(zone.id,zone.d)
        zone.areas=allAreas(zone.id,zone.d,seen)
    end
    self.explorationRevision=C.explorationRevision
    self.dirty=true
end
-- The zone entry a map belongs to (the map itself or a parent).
function canvas:zoneFor(id)
    for _=1,6 do
        id=C.number(id)
        if not id then return end
        for _,zone in ipairs(self.zones) do if zone.id==id then return zone end end
        local info=C_Map.GetMapInfo and C_Map.GetMapInfo(id)
        id=info and info.parentMapID
    end
end
-- The view that frames the zone with a little room around it.
function canvas:zoneZoom(zone)
    local lw,lh=self:dims()
    local zw=(zone.x1-zone.x0)/100*lw
    local zh=(zone.y1-zone.y0)/100*lh
    local s=math.min(self.w*.9/zw,self.h*.9/zh)
    return s*lw/self.w
end

-- Map tab: frame a whole zone (snap: jump there, else ease there).
function canvas:frameZone(zone,snap)
    if not zone then return end
    local x,y,z=(zone.x0+zone.x1)/2,(zone.y0+zone.y1)/2,self:zoneZoom(zone)
    self.snap=nil
    self.mode="Zone"
    if snap then
        self.target=nil
        self.zoomTo=nil
        self.handUntil=nil
        self:setView(x,y,z)
    else
        self.target={x=x,y=y,z=z,mode="Zone"}
    end
end
-- Handle a tap on the canvas: fire the closest clickable Polestar pin
-- (e.g. nav.spots to search another spawn area) within finger reach.
function canvas:tap(lx,ly)
    local pins=self.prims and self.prims.pins
    if not (pins and self.drawn) then return false end
    local best,bestD,bestSpot
    for _,p in ipairs(pins) do
        if p.onClick then
            local nx,ny=self:normalized(p.x,p.y)
            if nx and ny and nx>=0 and nx<=100 and ny>=0 and ny<=100 then
                local tx,ty=nx/100*self.w,ny/100*self.h
                local dx,dy=lx-tx,ly-ty
                local d=dx*dx+dy*dy
                local r=math.max(22,p.size or 16)
                local isSpot=p.layer=="nav.spots"
                if d<=r*r and (not best or (isSpot and not bestSpot) or (isSpot==bestSpot and d<bestD)) then
                    best,bestD,bestSpot=p,d,isSpot
                end
            end
        end
    end
    if not best then return false end
    self.handUntil=nil
    self.zoomTo=nil
    pcall(best.onClick,"LeftButton")
    if C.refresh then C.refresh() end
    return true
end
-- The view that holds a box of the map (percent), clear of the edges by
-- pad, or by self.pads (l, r, t, b: where buttons lie on the map).
function canvas:frameBox(x0,x1,y0,y1,pad,mode)
    local lw,lh=self:dims()
    local P=self.pads or {l=pad,r=pad,t=pad,b=pad}
    local s=math.min(math.max(32,self.w-P.l-P.r)/math.max((x1-x0)/100*lw,1),
        math.max(32,self.h-P.t-P.b)/math.max((y1-y0)/100*lh,1))
    local lo,hi=self:zoomRange()
    local z=clamp(s*lw/self.w,lo,hi)
    s=z*self.w/lw
    -- (off centre by what one side needs more than the other)
    return {x=(x0+x1)/2+(P.r-P.l)/2/s/lw*100,y=(y0+y1)/2+(P.b-P.t)/2/s/lh*100,z=z,mode=mode}
end
-- Where the camera should go. Objective: player and goal (or the full
-- connected objective area when known) just inside the box; goal alone:
-- its area or zone; Player: the player at the current zoom. way: the box
-- around the route there, kept in view with you and the goal.
function canvas:aim(px,py,gx,gy,objective,snap,area,way)
    if not self.cid then return end
    snap=snap or self.snap
    self.snap=nil
    local target
    if objective and gx and gy and px and py then
        local fx0,fx1=math.min(gx,px),math.max(gx,px)
        local fy0,fy1=math.min(gy,py),math.max(gy,py)
        local pad=MARGIN
        if area then
            fx0,fx1=math.min(fx0,area.x0),math.max(fx1,area.x1)
            fy0,fy1=math.min(fy0,area.y0),math.max(fy1,area.y1)
            pad=28
        end
        if way then
            fx0,fx1=math.min(fx0,way.x0),math.max(fx1,way.x1)
            fy0,fy1=math.min(fy0,way.y0),math.max(fy1,way.y1)
        end
        target=self:frameBox(fx0,fx1,fy0,fy1,pad,"Player + goal")
    elseif objective and gx and gy then
        if area then
            local fx0,fx1=math.min(gx,area.x0),math.max(gx,area.x1)
            local fy0,fy1=math.min(gy,area.y0),math.max(gy,area.y1)
            target=self:frameBox(fx0,fx1,fy0,fy1,28,"Objective")
        else
            local zone=self.goalZone
            target={x=gx,y=gy,z=zone and self:zoneZoom(zone) or 8,mode="Objective"}
        end
    elseif px and py then
        local zone=self.playerZone
        target={x=px,y=py,z=(snap or not self.followZoom) and zone and self:zoneZoom(zone) or nil,mode="Following player"}
        if target.z then self.followZoom=true end
    end
    self.target=target
    self.mode=target and target.mode or nil
    if target and snap then
        self:setView(target.x,target.y,target.z or self.z)
        self.target=nil
        self.zoomTo=nil
    end
end

-- Ease toward the target; true when the view moved.
function canvas:ease(dt)
    local t=self.target
    if not t then return false end
    local n=now()
    if (self.handUntil and n<self.handUntil) or (IsMouseButtonDown and IsMouseButtonDown("LeftButton")) then return false end
    local tx,ty,tz=self:clampView(t.x,t.y,t.z or self.z)
    local k=1-math.exp(-math.min(dt,.1)*SPEED)
    local x=self.cx+(tx-self.cx)*k
    local y=self.cy+(ty-self.cy)*k
    local z=self.z*(tz/self.z)^k -- zoom in log space: in and out feel the same
    if math.abs(tx-x)<.002 and math.abs(ty-y)<.002 and math.abs(z/tz-1)<.002 then
        x,y,z=tx,ty,tz
        self.target=nil
    end
    self:setView(x,y,z)
    return true
end

local function place(self,tex,file,layer,px,py,pw,ph,fw,fh,alpha,draw,sub,tint)
    -- clip the tile to its layer, then to the view, in the layer's pixels
    -- layer.cx0..cx1/cy0..cy1: optional crop inside the layer
    local l,t,sx,sy=self:bounds()
    local x0=math.max(px,layer.cx0 or 0,(l-layer.ox)/layer.sx)
    local y0=math.max(py,layer.cy0 or 0,(t-layer.oy)/layer.sy)
    local x1=math.min(px+pw,layer.cx1 or layer.w,(l+sx-layer.ox)/layer.sx)
    local y1=math.min(py+ph,layer.cy1 or layer.h,(t+sy-layer.oy)/layer.sy)
    if x1<=x0 or y1<=y0 then tex:Hide(); return end
    if tex.file~=file then tex:SetTexture(file); tex.file=file end
    tex:SetDrawLayer(draw,sub)
    local W,H=self.w,self.h
    tex:ClearAllPoints()
    tex:SetPoint("TOPLEFT",self.art,"TOPLEFT",(layer.ox+x0*layer.sx-l)/sx*W,-(layer.oy+y0*layer.sy-t)/sy*H)
    tex:SetSize((x1-x0)*layer.sx/sx*W,(y1-y0)*layer.sy/sy*H)
    tex:SetTexCoord((x0-px)/fw,(x1-px)/fw,(y0-py)/fh,(y1-py)/fh)
    tex:SetAlpha(alpha)
    if tint then tex:SetVertexColor(tint[1],tint[2],tint[3],1)
    else tex:SetVertexColor(1,1,1,1) end
    tex:Show()
end
local function texture(self,pool,i)
    local t=pool[i]
    if not t then
        t=self.art:CreateTexture(nil,"ARTWORK")
        if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false); t:SetTexelSnappingBias(0) end
        pool[i]=t
    end
    return t
end
local function placeIndoor(self,tex,p,l,t,sx,sy,alpha,sub,tint)
    local pad=1.45
    local rpu,rpv=p.hu*pad,p.hv*pad
    if p.cu+rpu<=l or p.cu-rpu>=l+sx or p.cv+rpv<=t or p.cv-rpv>=t+sy then return false end
    if tex.file~=p.file then
        tex:SetTexture(p.file,"CLAMPTOBLACKADDITIVE","CLAMPTOBLACKADDITIVE","TRILINEAR")
        tex.file=p.file
    end
    tex:SetTexCoord(0,p.u1,p.v0,1)
    if tex.SetRotation then tex:SetRotation(p.rot) end
    if tex.SetDesaturation then tex:SetDesaturation(.1) end
    tex:SetDrawLayer("ARTWORK",sub)
    local W,H=self.w,self.h
    tex:ClearAllPoints()
    tex:SetPoint("CENTER",self.art,"TOPLEFT",(p.cu-l)/sx*W,-(p.cv-t)/sy*H)
    tex:SetSize((p.hu*2)/sx*W,(p.hv*2)/sy*H)
    tex:SetAlpha(alpha)
    if tint then tex:SetVertexColor(tint[1],tint[2],tint[3],1)
    else tex:SetVertexColor(1,1,1,1) end
    tex:Show()
    return true
end
-- A city's own map also covers land around it, so from a neighbouring zone
-- it would hide the ground you stand on. It shows while you're in the city,
-- or when you look at it from outside its rectangle.
function canvas:showsZone(zone)
    if zone.area>=CITY_AREA or zone==self.playerZone then return true end
    local function within(x,y) return x>=zone.x0 and x<=zone.x1 and y>=zone.y0 and y<=zone.y1 end
    if not within(self.cx,self.cy) then return false end
    local x,y=C.playerPosition(self.cid)
    return not (x and y and within(x,y))
end
function canvas:zoneAt(x,y)
    local fn=C_Map and C_Map.GetMapInfoAtPosition
    if fn and self.cid and x and y then
        local ok,info=pcall(fn,self.cid,x/100,y/100)
        local id=ok and type(info)=="table" and C.number(info.mapID)
        local z=id and id~=self.cid and self:zoneFor(id)
        if z and self:showsZone(z) then return z end
    end
    local pz=self.playerZone
    if pz and pz.x0<=x and pz.x1>=x and pz.y0<=y and pz.y1>=y and self:showsZone(pz) then
        local px,py=C.playerPosition(self.cid)
        if px and py then
            local l,t,sx,sy=self:bounds()
            if px>=l and px<=l+sx and py>=t and py<=t+sy then return pz end
        end
    end
    local named
    for _,zone in ipairs(self.zones) do
        if zone.x0<=x and zone.x1>=x and zone.y0<=y and zone.y1>=y
            and self:showsZone(zone) and (not named or zone.area<named.area) then named=zone end
    end
    return named
end
function canvas:draw()
    self.dirty=false
    self.drawnZone=self.playerZone
    local b=self.base
    if not b then
        for _,t in ipairs(self.basePool) do t:Hide() end
        for _,t in ipairs(self.miniPool) do t:Hide() end
        for _,t in ipairs(self.indoorPool) do t:Hide() end
        if self.caveDim then self.caveDim:Hide() end
        for _,zone in ipairs(self.zones) do self:hideZone(zone) end
        self.note:SetText(self.cid and "Map artwork unavailable" or "Map unavailable")
        self.name:SetText(""); self.nameBg:Hide()
        self.drawn=false
        return
    end
    self.note:SetText("")
    local base={ox=0,oy=0,sx=100/b.w,sy=100/b.h,w=b.w,h=b.h}
    local bn=0
    local function drawBase(layer)
        for j=0,b.rows-1 do
            for i=0,b.cols-1 do
                bn=bn+1
                place(self,texture(self,self.basePool,bn),b.files[j*b.cols+i+1],layer,i*b.tw,j*b.th,b.tw,b.th,b.tw,b.th,1,"BACKGROUND",0)
            end
        end
    end
    local l,t,sx,sy=self:bounds()
    -- The zone under the middle of the view: Blizzard's exact map polygon
    -- first, then the player's zone when standing in overlapping bounds,
    -- else the smallest zone rectangle there.
    local named=self:zoneAt(self.cx,self.cy)
    -- Close up, the game's minimap terrain replaces the painted maps; in a
    -- city that map's parchment, frame and name banner go altogether.
    local mg=self.mini
    local detailOn=C.db and C.db.detailMap~=false
    local detailAlpha=C.worldDetailAlpha(self)
    local detail=clamp(detailAlpha/.92,0,1)
    -- See-through (the loose map, faded): every picture lets the one below
    -- shine through, names painted on it too. So it's the terrain or the
    -- painted maps, not one fading into the other.
    if self.single then detail=detail>=.5 and 1 or 0; detailAlpha=detail end
    local tx0,tx1,ty0,ty1
    if mg and mg.tiles and detailAlpha>.01 then
        tx0=math.max(0,math.floor((l-mg.ox)/mg.tw)+32)
        tx1=math.min(63,math.floor((l+sx-mg.ox)/mg.tw)+32)
        ty0=math.max(0,math.floor((t-mg.oy)/mg.th)+32)
        ty1=math.min(63,math.floor((t+sy-mg.oy)/mg.th)+32)
        if tx1<tx0 or ty1<ty0 or (tx1-tx0+1)*(ty1-ty0+1)>TERRAIN_MAX*2 then tx0=nil end
    end
    -- (then the continent's picture only where there's no terrain: the sea)
    local alone=self.single and tx0 and true or false
    if self.back then self.back:SetShown(not self.single) end
    if not alone then drawBase(base) end
    for _,zone in ipairs(self.zones) do
        local width=(zone.x1-zone.x0)/sx*self.w
        local alpha=clamp((width-DETAIL_FROM)/(DETAIL_FULL-DETAIL_FROM),0,1)
        local visible=zone.x1>l and zone.x0<l+sx and zone.y1>t and zone.y0<t+sy
            and self:showsZone(zone)
        if tx0 and (alone or zone.area<CITY_AREA) then alpha=alpha*(1-detail) end
        local n,m=0,0
        if alpha>0 and visible then
            local d=zone.d
            local layer={ox=zone.x0,oy=zone.y0,sx=(zone.x1-zone.x0)/d.w,sy=(zone.y1-zone.y0)/d.h,w=d.w,h=d.h}
            local city=zone.area<CITY_AREA
            -- Layers, low to high: zone base art (neighbours -8, the named
            -- zone -7; cities 0), then explored art (-4/-3; cities 2/3).
            -- Zones with the full area table need no base art: its parchment
            -- frame would only cover neighbours. Others keep it for fog.
            local zb=not (zone.areas and fogColor()) and zone.base
            if zb then
                local baseSub=city and 0 or zone==named and -7 or -8
                for j=0,zb.rows-1 do
                    for i=0,zb.cols-1 do
                        m=m+1
                        place(self,texture(self,zone.basePool,m),zb.files[m],layer,i*zb.tw,j*zb.th,zb.tw,zb.th,zb.tw,zb.th,alpha,"ARTWORK",baseSub)
                    end
                end
            end
            local sub=city and 2 or -4
            -- With the full table: every area, unexplored ones tinted (or
            -- left out with fog off). Without it: the explored ones only.
            local fog=zone.areas and fogColor()
            for _,r in ipairs(zone.areas or zone.explored or {}) do
                if not r.fog or fog then
                    n=n+1
                    place(self,texture(self,zone.pool,n),r.file,layer,r.x,r.y,r.w,r.h,r.fw,r.fh,alpha,"ARTWORK",sub+r.top,r.fog and fog or nil)
                end
            end
        end
        for i=n+1,#zone.pool do zone.pool[i]:Hide() end
        for i=m+1,#zone.basePool do zone.basePool[i]:Hide() end
    end
    local mk=0
    if tx0 then
        for tx=tx0,tx1 do
            local x0=mg.ox+(tx-32)*mg.tw
            for ty=ty0,ty1 do
                local fid=mg.tiles[tx*64+ty]
                if fid then
                    mk=mk+1
                    local y0=mg.oy+(ty-32)*mg.th
                    local layer={ox=x0,oy=y0,sx=mg.tw,sy=mg.th,w=1,h=1}
                    place(self,texture(self,self.miniPool,mk),fid,layer,0,0,1,1,1,1,detailAlpha,"ARTWORK",1,MINI_TINT)
                elseif alone and bn<200 then
                    local x,y=x0/base.sx,(mg.oy+(ty-32)*mg.th)/base.sy
                    drawBase({ox=0,oy=0,sx=base.sx,sy=base.sy,w=b.w,h=b.h,
                        cx0=math.max(0,x),cy0=math.max(0,y),cx1=math.min(b.w,x+mg.tw/base.sx),cy1=math.min(b.h,y+mg.th/base.sy)})
                end
            end
        end
    end
    for i=bn+1,#self.basePool do self.basePool[i]:Hide() end
    for i=mk+1,#self.miniPool do self.miniPool[i]:Hide() end
    local ik,focus=0,0
    local function drawIndoorPics(pics,alpha)
        local n=#pics
        for idx,p in ipairs(pics) do
            local sub=math.min(7,math.max(5,5+math.floor((idx-1)*3/math.max(1,n))))
            local tex=texture(self,self.indoorPool,ik+1)
            if placeIndoor(self,tex,p,l,t,sx,sy,alpha,sub,MINI_TINT) then ik=ik+1 end
        end
    end
    local indoors=self:inside()
    self.lastIndoors=indoors
    if detailOn and mg then
        local cityID=(named and UNDERGROUND[named.id] and named.id)
            or (self.playerZone and UNDERGROUND[self.playerZone.id] and self:showsZone(self.playerZone) and self.playerZone.id)
            or (self.goalZone and UNDERGROUND[self.goalZone.id] and self.goalZone.id)
        local city=cityID and self.cityMinimap and self.cityMinimap[cityID]
        if city and detailAlpha>.01 and city.x1>l and city.x0<l+sx and city.y1>t and city.y0<t+sy then
            drawIndoorPics(city.pics,detail)
            -- (the mountain or ruins above it, darkened: more while you're in there)
            focus=detail*(self.playerZone and self.playerZone.id==cityID and .95 or .55)
        end
        local px,py
        if indoors then px,py=C.playerPosition(self.cid) end
        local active=indoors and px and py and matchIndoor(self,px,py) or nil
        self.activeIndoor=active
        if active and active.x1>l and active.x0<l+sx and active.y1>t and active.y0<t+sy then
            local fill=math.min(sx/(active.x1-active.x0),sy/(active.y1-active.y0))
            -- (seen from far off it's drawn small, without darkening the rest)
            if fill<=40 then
                local tz=clamp((15-fill)/3,.82,1)
                if fill<=14 then focus=math.max(focus,tz) end
                drawIndoorPics(active.pics,tz*.96)
            end
        end
    else
        self.activeIndoor=nil
    end
    self.indoorCaveActive=focus>.01
    if self.caveDim then
        if focus>.01 then self.caveDim:SetAlpha(.55*focus); self.caveDim:Show()
        else self.caveDim:Hide() end
    end
    for i=ik+1,#self.indoorPool do self.indoorPool[i]:Hide() end
    local info=not named and C_Map.GetMapInfo and C_Map.GetMapInfo(self.cid)
    local text=not self.noName and (named and named.name or (info and C.text(info.name))) or ""
    self.name:SetText(text)
    self.nameBg:SetShown(text~="")
    self.drawn=true
end
function canvas:player()
    local px,py=C.playerPosition(self.cid)
    local indoors=self:inside()
    local changed=false
    if self.drawn and self.mini and C.db and C.db.detailMap~=false then
        if indoors~=self.lastIndoors or (indoors and matchIndoor(self,px,py)~=self.activeIndoor) then
            self.dirty=true; changed=true
        end
    end
    if C.mapPlayer then C.mapPlayer(self,px,py) end
    return changed
end
-- Redraw the art and the Guide's overlays (cached, viewport only).
function canvas:paint()
    local indoors=self:inside()
    if self.dirty or self.drawnZone~=self.playerZone or indoors~=self.lastIndoors then self:draw() end
    if C.renderMapOverlays then C.renderMapOverlays(self,self.cid,true) end
    self.markerState=nil
    self:player()
end
function canvas:update()
    local indoors=self:inside()
    if self.dirty or self.drawnZone~=self.playerZone or indoors~=self.lastIndoors then self:draw() end
    self:player()
end
function canvas:live(dt)
    local moved=false
    self.routeWait=(self.routeWait or 0)-dt
    if self.routeWait<=0 then
        self.routeWait=.1
        if C.renderRoute and self.cid then C.renderRoute(self,self.cid) end
    end
    if self.zoomTo then
        local k=1-math.exp(-math.min(dt,.1)*ZOOM_SPEED)
        local z=self.z*(self.zoomTo/self.z)^k
        if math.abs(z/self.zoomTo-1)<.002 then z=self.zoomTo; self.zoomTo=nil end
        self:setView(self.cx,self.cy,z)
        moved=true
    end
    if self:ease(dt) then moved=true end
    self.liveAt=now()
    if self.mix and self.wantMix and self.mix~=self.wantMix then
        local d=math.min(1,dt*4)
        self.mix=self.mix<self.wantMix and math.min(1,self.mix+d) or math.max(0,self.mix-d)
        self.dirty=true; moved=true
    end
    if moved and self.dirty then
        self:paint()
        if self.onStep then self:onStep() end
    elseif self:player() then
        -- (in or out of a building or cave: drawn now, not at the next refresh)
        self:paint()
        if self.onStep then self:onStep() end
    end
end
