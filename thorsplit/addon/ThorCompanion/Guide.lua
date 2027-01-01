-- Optional integration: read Polestar's engine and existing map layers.
-- No route generation, copied guide data, hooks, or edits to Polestar.
local _, C = ...
local function ps() return _G.Polestar end
-- Time to the current objective along Polestar's planned way. What its arrow
-- says while the arrow says it; else worked out from its route and the walk
-- it measured (the arrow says nothing while you stand still or fly).
local etaKey,etaArrive,etaAt,etaShown
local function etaSeconds(nav)
    local T=nav.travel
    local target=nav.GetTarget and nav.GetTarget()
    if not (target and nav.Sample) then return end
    local state,dist,_,_,_,measured=nav.Sample()
    dist=C.number(dist)
    local routed=T and T.Active and T.Active() and T.Remaining
    local leg=T and T.CurrentLeg and T.CurrentLeg()
    if state=="travel" and dist then
        local speed
        if GetUnitSpeed then speed=C.number((select(2,GetUnitSpeed("player")))) end
        speed=speed and speed>1 and speed or 7
        return C.number(routed and T.Remaining(dist,measured) or not routed and dist/speed),target,leg,speed
    elseif (state=="instruction" or state=="taxi") and routed and leg and leg.kind~="walk" then
        return C.number(T.Remaining(nil)),target,leg,0
    end
end
-- The flight you're on, as Polestar's flight timer knows it: where to, the
-- seconds left (nil: not known) and whether that's an estimate.
local function flightNow()
    local maps=ps() and ps().Maps
    if not (maps and maps.GetFlight) then return end
    local ok,to,left,source=pcall(maps.GetFlight)
    if not ok or (to==nil and left==nil and source==nil) then return end
    return true,C.number(left),source=="estimate"
end
function C.guideEta()
    local nav=ps() and ps().Nav
    if type(nav)~="table" then return end
    local flying,air,guess=flightNow()
    if flying and air then
        etaKey=nil
        air=math.floor(air+.5)
        if air<=0 then return "Landing","" end
        return ("%s%d:%02d"):format(guess and "~" or "",math.floor(air/60),air%60),"Flight "
    end
    local said=nav.arrow and nav.arrow.etaText
    local okA,text=pcall(function() return said and said:IsVisible() and C.text(said:GetText()):match("^%d+:%d%d") end)
    if okA and text then etaKey=nil return text end
    local ok,secs,target,leg,speed=pcall(etaSeconds,nav)
    if not (ok and secs) or secs<0 or secs>=36000 then etaKey=nil return end
    -- (calm: the arrival time is followed over a few seconds, and what's
    -- shown moves in steps)
    local now=GetTime()
    local key=tostring(target)..tostring(leg)..math.floor(speed*10+.5)
    if key~=etaKey then etaKey,etaArrive,etaShown=key,now+secs,nil
    else etaArrive=etaArrive+(now+secs-etaArrive)*math.min(1,(now-etaAt)/3) end
    etaAt=now
    local left=math.max(0,etaArrive-now)
    local step=left<60 and 1 or left<300 and 5 or left<900 and 15 or 30
    if not etaShown or math.abs(left-etaShown)>=.75*step then etaShown=math.floor(left/step+.5)*step end
    return ("%d:%02d"):format(math.floor(etaShown/60),etaShown%60)
end
function C.etaLabel(l,parent)
    local f=CreateFrame("Frame",nil,parent)
    local wait=0
    f:SetScript("OnUpdate",function(_,dt)
        wait=wait-dt
        if wait>0 then return end
        wait=.25
        local t,what=C.guideEta()
        t=t and (what or "ETA ")..t or ""
        if t~=f.said then f.said=t; l:SetText(t) end
    end)
end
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
              "nav.areas","nav.goalAreas","nav.hereAreas",
              "quests.turnin","quests.objectives","quests.available",
              "rares.rare","rares.treasure","maps.taxi","maps.docks","maps.inns","maps.dungeons","maps.services"}
local colors={
    ["nav.target"]={1,.8,.25,1}, ["nav.here"]={.45,1,.55,1},
    ["nav.hereAreas"]={.45,1,.55,.8}, ["nav.areas"]={1,.8,.25,.9},
}
local function color(layer,pin)
    local c=pin.color or colors[layer] or {.95,.84,.57,.9}
    return c[1] or c.r or 1,c[2] or c.g or 1,c[3] or c.b or 1,c[4] or c.a or 1
end
local function worldToMap(id,c,x,y)
    if not (c and x and y) then return end
    local api=ps() and ps().Compat
    if api and api.WorldToMap then
        local ok,a,b=pcall(api.WorldToMap,c,x,y,id)
        if ok and C.number(a) and C.number(b) then return C.number(a),C.number(b) end
    end
    -- The client's own conversion, e.g. onto a continent map.
    if C_Map and C_Map.GetMapPosFromWorldPos and CreateVector2D then
        local ok,_,pos=pcall(C_Map.GetMapPosFromWorldPos,c,CreateVector2D(x,y),id)
        if ok and pos and pos.GetXY then
            local u,v=pos:GetXY()
            u,v=C.number(u),C.number(v)
            if u and v then return u*100,v*100 end
        end
    end
end
local function pinPosition(id,pin)
    local x,y=C.number(pin.x),C.number(pin.y)
    if pin.map==id and pin.f~="e" and x and y then return x,y end
    local compat=ps() and ps().Compat
    if compat and compat.MapToWorld and pin.map and x and y then
        local ok,c,wx,wy=pcall(compat.MapToWorld,pin.map,x,y,pin.f)
        if ok then return worldToMap(id,c,wx,wy) end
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
-- Overlays are collected once per refresh as plain shapes in map percent
-- (lines, area polygons, pins), then drawn into whichever map shows them:
-- the small zone map or the continent map. Drawing alone runs while the
-- view pans or zooms.
local function stroke(m,x1,y1,x2,y2,r,g,b,a,size)
    if not m.art.CreateLine or m.lineCount>=512 then return end
    x1,y1=m:normalized(x1,y1)
    x2,y2=m:normalized(x2,y2)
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
-- Bounded horizontal bands shade only the known Polestar polygon, clipped
-- to the map viewport. Keep a crisp outline above the translucent fill.
local function shade(m,poly,r,g,b)
    if #poly<3 then return end
    local low,high=100,0
    for _,p in ipairs(poly) do low=math.min(low,p[2]); high=math.max(high,p[2]) end
    low,high=math.max(0,low),math.min(100,high)
    if high<=low then return end
    local bands=math.max(1,math.min(24,math.ceil((high-low)/3)))
    local dy=(high-low)/bands
    local w,h=m.art:GetWidth()/100,m.art:GetHeight()/100
    for i=0,bands-1 do
        if m.fillCount>=256 then return end
        local y=low+(i+.5)*dy
        local xs={}
        for j=1,#poly do
            local a1,a2=poly[j],poly[j%#poly+1]
            if (a1[2]<=y and a2[2]>y) or (a2[2]<=y and a1[2]>y) then
                xs[#xs+1]=a1[1]+(y-a1[2])*(a2[1]-a1[1])/(a2[2]-a1[2])
            end
        end
        table.sort(xs)
        for j=1,#xs-1,2 do
            local x0,x1=math.max(0,xs[j]),math.min(100,xs[j+1])
            if x1>x0 and m.fillCount<256 then
                m.fillCount=m.fillCount+1
                local t=m.fills[m.fillCount] or m.art:CreateTexture(nil,"ARTWORK",nil,3)
                m.fills[m.fillCount]=t
                t:SetColorTexture(r,g,b,.24)
                t:ClearAllPoints()
                t:SetPoint("TOPLEFT",m.art,"TOPLEFT",x0*w,-(y-dy/2)*h)
                t:SetSize((x1-x0)*w,dy*h)
                t:Show()
            end
        end
    end
end
local function addLine(P,x1,y1,x2,y2,r,g,b,a,size)
    if not (x1 and y1 and x2 and y2) or #P.lines>=2048 then return end
    P.lines[#P.lines+1]={x1,y1,x2,y2,r,g,b,a,size or 2}
end
local function outline(P,id,c,points,r,g,b,a)
    local n=math.min(#points,256)
    if n<6 or n%2~=0 then return end
    local poly={}
    local x,y=worldToMap(id,c,points[n-1],points[n])
    for i=1,n,2 do
        local nx,ny=worldToMap(id,c,points[i],points[i+1])
        if nx and ny then poly[#poly+1]={nx,ny} end
        addLine(P,x,y,nx,ny,r,g,b,a,2.5)
        x,y=nx,ny
    end
    if #poly==n/2 and #P.polys<128 then P.polys[#P.polys+1]={poly=poly,r=r,g=g,b=b} end
end
-- Semantic fallbacks for published pins without a texture. These only
-- affect the custom renderer. Docked Guide and Map keep provider artwork.
local pinArt={
    ["quests.available"]="Interface/GossipFrame/AvailableQuestIcon",
    ["quests.objectives"]="Interface/GossipFrame/IncompleteQuestIcon",
    ["quests.turnin"]="Interface/GossipFrame/ActiveQuestIcon",
    ["maps.taxi"]="Interface/TaxiFrame/UI-Taxi-Icon-Green",
    ["rares.rare"]="Interface/TargetingFrame/UI-TargetingFrame-Skull",
}
local PIN_LIMIT=3000
-- Collect one pin (and its area). True when a pin was kept.
local function drawPin(P,id,layer,pin,compact)
    local r,g,b,a=color(layer,pin)
    if pin.hull and pin.c then
        outline(P,id,pin.c,pin.hull,r,g,b,a)
    elseif C.number(pin.area) and pin.area>0 then
        local c,x,y=pin.c,C.number(pin.wx),C.number(pin.wy)
        local compat=ps() and ps().Compat
        if not (c and x and y) and compat and compat.MapToWorld and pin.map and pin.x and pin.y then
            c,x,y=compat.MapToWorld(pin.map,pin.x,pin.y,pin.f)
        end
        if c and x and y then
            local points={}
            for j=0,15 do
                local angle=j*math.pi/8
                points[#points+1]=x+math.cos(angle)*pin.area
                points[#points+1]=y+math.sin(angle)*pin.area
            end
            outline(P,id,c,points,r,g,b,a)
        end
    end
    if pin.areaOnly or #P.pins>=PIN_LIMIT then return end
    local x,y=pinPosition(id,pin)
    if not inside(x,y) then return end
    -- Reuse the installed artwork, including native atlas and sprite icons.
    local icon=type(pin.icon)=="string" and pin.icon:match("^map:([%w_-]+)$")
    local texture=pin.texture
    local atlas=C.text(pin.atlas)
    if icon then texture="Interface/AddOns/Polestar/Media/Map/icon-"..icon
    elseif type(pin.icon)=="string" and pin.icon:find("[/\\]") then texture=pin.icon
    elseif type(pin.icon)=="number" then texture=pin.icon
    elseif type(pin.icon)=="string" and pin.icon~="" then
        local p=ps()
        local ok,path
        if p and p.Theme and p.Theme.Media then ok,path=pcall(p.Theme.Media,pin.icon) end
        texture=ok and path or ("Interface/AddOns/Polestar/Media/Nav/"..pin.icon)
    end
    if not texture and pinArt[layer] then texture=pinArt[layer]; r,g,b=1,1,1 end
    if atlas~="" and C_Texture and C_Texture.GetAtlasInfo then
        local ok,info=pcall(C_Texture.GetAtlasInfo,atlas)
        if not (ok and info~=nil) then atlas="" end
    end
    if not (C.readable(texture) and (type(texture)=="string" or type(texture)=="number")) then texture=nil end
    local size=C.number(pin.size) or (layer=="nav.target" and 24 or layer=="nav.spots" and 10 or 16)
    if compact then size=math.max(7,math.min(19,size*.78))
    else size=math.max(8,math.min(26,size)) end
    P.pins[#P.pins+1]={x=x,y=y,atlas=atlas~="" and atlas or nil,texture=texture,uv=pin.uv,
        r=r,g=g,b=b,a=a,size=size,sub=layer=="gather" and 3 or 4,layer=layer,
        -- the steps after this one come as a number and a colour, no picture
        text=not texture and atlas=="" and C.text(pin.text)~="" and C.text(pin.text) or nil,
        onClick=(layer=="nav.spots" or layer=="nav.goals") and type(pin.onClick)=="function" and pin.onClick or nil}
    return true
end
-- A numbered pin: the disc with a dark rim, its number on top. i: the pin's
-- place in the pool; no p hides what an earlier pin left there.
local function paintNumber(m,i,t,p)
    m.numbers=m.numbers or {}
    local n=m.numbers[i]
    if not (p and p.text) then
        if n then n.rim:Hide(); n.label:Hide() end
        return
    end
    if not n then
        n={rim=m.art:CreateTexture(nil,"OVERLAY",nil,5),label=m.art:CreateFontString(nil,"OVERLAY")}
        n.rim:SetTexture("Interface/CharacterFrame/TempPortraitAlphaMask")
        n.label:SetDrawLayer("OVERLAY",7)
        m.numbers[i]=n
    end
    if t.SetDrawLayer then t:SetDrawLayer("OVERLAY",6) end
    n.rim:SetVertexColor(0,0,0,p.a)
    n.rim:SetSize(p.size+2,p.size+2)
    n.rim:ClearAllPoints(); n.rim:SetPoint("CENTER",t,"CENTER"); n.rim:Show()
    n.label:SetFont(STANDARD_TEXT_FONT,math.max(8,p.size*.65),"OUTLINE")
    n.label:SetText(p.text)
    n.label:SetTextColor(1,1,1,math.max(p.a,.75)) -- (readable on the faint far steps)
    n.label:ClearAllPoints(); n.label:SetPoint("CENTER",t,"CENTER"); n.label:Show()
end
local function paintPin(m,p)
    local x,y=m:normalized(p.x,p.y)
    if not inside(x,y) then return end
    m.pinCount=m.pinCount+1
    local t=m.pins[m.pinCount]
    if not t then t=m.art:CreateTexture(nil,"OVERLAY",nil,4); m.pins[m.pinCount]=t end
    local atlasOK=false
    if p.atlas and t.SetAtlas then
        local ok,result=pcall(t.SetAtlas,t,p.atlas)
        atlasOK=ok and result~=false
    end
    if not atlasOK then
        -- A plain round dot when the provider supplies only a color.
        t:SetTexture(p.texture or "Interface/CharacterFrame/TempPortraitAlphaMask")
        t:SetTexCoord(unpack(p.texture and p.uv or {0,1,0,1}))
    end
    t:SetVertexColor(p.r,p.g,p.b,p.a)
    if t.SetDrawLayer then t:SetDrawLayer("OVERLAY",p.sub) end
    -- Keep icon edges inside the image.
    local w,h=m.art:GetWidth(),m.art:GetHeight()
    local size=(atlasOK or p.texture or p.text) and p.size or p.size*.6
    t:SetSize(size,size)
    t:ClearAllPoints()
    t:SetPoint("CENTER",m.art,"TOPLEFT",math.max(size/2,math.min(w-size/2,x*w/100)),
        -math.max(size/2,math.min(h-size/2,y*h/100)))
    paintNumber(m,m.pinCount,t,p)
    t:Show()
end
local function paint(m,P)
    m.lines,m.pins,m.fills=m.lines or {},m.pins or {},m.fills or {}
    m.lineCount,m.pinCount,m.fillCount=0,0,0
    if m.drawn and P then
        for _,l in ipairs(P.lines) do
            if m.lineCount>=512 then break end
            stroke(m,l[1],l[2],l[3],l[4],l[5],l[6],l[7],l[8],l[9])
        end
        for _,q in ipairs(P.polys) do
            local poly={}
            for _,pt in ipairs(q.poly) do
                local x,y=m:normalized(pt[1],pt[2])
                poly[#poly+1]={x,y}
            end
            shade(m,poly,q.r,q.g,q.b)
        end
        local cap=m.compact and 192 or 512
        for _,p in ipairs(P.pins) do
            if m.pinCount>=cap then break end
            paintPin(m,p)
        end
    end
    for i=m.lineCount+1,#m.lines do m.lines[i]:Hide() end
    for i=m.pinCount+1,#m.pins do m.pins[i]:Hide(); paintNumber(m,i) end
    for i=m.fillCount+1,#m.fills do m.fills[i]:Hide() end
end
-- Cache the zone subset of larger Polestar layers. Camera movement should
-- not rescan all rare spawns or every quest across the entire continent.
local function zonePins(m,id,name,pins,viewportOnly)
    m.layerCache=m.layerCache or {}
    local old=m.layerCache[name]
    local now=GetTime and C.number(GetTime()) or 0
    if old and old.id==id and old.source==pins and
        (viewportOnly or (not name:match("^nav%.") and now<old.expires)) then return old.pins end
    local subset={}
    for i,pin in ipairs(pins or {}) do
        if i>10000 then break end
        if name:match("^nav%.") then
            subset[#subset+1]=pin
        else
            local x,y=pinPosition(id,pin)
            if inside(x,y) or ((pin.area or pin.hull) and (pin.map==id or (x and y and x>=-10 and x<=110 and y>=-10 and y<=110))) then
                subset[#subset+1]=pin
            end
        end
    end
    m.layerCache[name]={id=id,source=pins,pins=subset,expires=now+1.5}
    return subset
end
local function setting(p,key)
    if p and p.Get then
        local ok,v=pcall(p.Get,key)
        if ok and C.readable(v) then return v end
    end
end
local function routeVisible(p,m)
    if not p then return false end
    if p.Hidden then local ok,v=pcall(p.Hidden); if ok and v then return false end end
    if p.Nav and p.Nav.PinsHiddenWithGuide then
        local ok,v=pcall(p.Nav.PinsHiddenWithGuide); if ok and v then return false end
    end
    if setting(p,m.compact and "nav.minimapPins" or "nav.worldPins")==false then return false end
    if setting(p,m.compact and "nav.minimapRoute" or "nav.worldRoute")==false then return false end
    return not (setting(p,"nav.routeLines")==false and setting(p,"nav.trailDots")~=true)
end
local function surfaceVisible(p,m,name)
    if name:match("^nav%.") then
        if setting(p,m.compact and "nav.minimapPins" or "nav.worldPins")==false then return false end
        if m.compact and (name=="nav.route" or name=="nav.goals" or name=="nav.goalAreas") then return false end
    elseif name=="quests.objectives" then
        if setting(p,m.compact and "qol.minimapObjectives" or "qol.mapObjectives")==false then return false end
    elseif name=="quests.available" or name=="quests.turnin" then
        local key=name=="quests.available" and "qol.availableQuests" or "qol.turnInMarkers"
        if setting(p,key)==false or (m.compact and setting(p,"qol.minimapObjectives")==false) then return false end
    elseif name=="maps.services" then
        if m.compact and setting(p,"maps.serviceMinimap")==false then return false end
    elseif name=="maps.dungeons" then
        if m.compact then return false end
    elseif name:match("^maps%.") then
        if m.compact and setting(p,"maps.travelMinimap")==false then return false end
    elseif name:match("^rares%.") and p.Rares and p.Rares.Get then
        local key=(m.compact and "minimap" or "world")..(name=="rares.rare" and "Rares" or "Treasures")
        local ok,v=pcall(p.Rares.Get,key)
        if ok and v==false then return false end
    end
    return true
end
local function routePoint(pt)
    if type(pt)~="table" then return end
    -- Polestar publishes {continent, worldX, worldY}. Named fields appeared
    -- in older adapters and our first mock; accept either shape.
    return C.number(pt[1] or pt.c),C.number(pt[2] or pt.wx),C.number(pt[3] or pt.wy)
end
local function routeColor(p,kind)
    local rl=p.RouteLines
    local key=rl and rl.COLOR_KEYS and rl.COLOR_KEYS[kind]
    local own=key and setting(p,"nav."..key)
    if type(own)=="table" and C.number(own[1]) and C.number(own[2]) and C.number(own[3]) then return unpack(own) end
    if rl and rl.DefaultColor then
        local ok,r,g,b=pcall(rl.DefaultColor,kind)
        if ok and C.number(r) and C.number(g) and C.number(b) then return r,g,b end
    end
    return 1,.92,.57
end
-- Polestar's real route on map id (never an invented line): its lines in
-- map percent, kept on the map until Polestar has another path. Long paths
-- are thinned to about ROUTE_MAX pieces.
local ROUTE_MAX=300
-- A flight's points through these flight masters: along the curves it really
-- flies (Polestar's tracks, read at run time), straight where it has none.
local function flownPoints(p,nodes)
    local pts={}
    for i,node in ipairs(nodes) do
        local last=nodes[i-1]
        local from=last and last.id and node.id and last.c==node.c and type(p.FlightTracks)=="table" and p.FlightTracks[last.id]
        local track=from and from[node.id]
        for k=1,track and #track-1 or 0,2 do pts[#pts+1]={node.c,track[k],track[k+1]} end
        pts[#pts+1]={node.c,node.wx,node.wy}
    end
    return pts
end
-- The flight masters passed from one to another: the quickest way through
-- those you know.
local function hops(p,d,from,to)
    local maps,nav=p.Maps,p.Nav
    local okK,known=pcall(nav.GetKnownTaxiNodes)
    known=okK and type(known)=="table" and next(known) and known or nil
    local okF,side=pcall(maps.Faction)
    local function usable(id)
        local node=d.taxiById[id]
        if not node then return false end
        if id==to then return true end
        local ok,yes=pcall(maps.Allowed,node.faction,okF and side or 0)
        return ok and yes and (not known or known[id]) and true or false
    end
    local cost,back,queue={[from]=0},{},{from}
    local i=1
    while queue[i] and i<5000 do
        local at=queue[i]; i=i+1
        local legs=d.flights[at] or {}
        for k=1,#legs-1,2 do
            local nextID=legs[k]
            -- (each stop on the way costs a little)
            local c=cost[at]+legs[k+1]+60
            if usable(nextID) and c<(cost[nextID] or math.huge) then
                cost[nextID],back[nextID]=c,at
                if nextID~=to then queue[#queue+1]=nextID end
            end
        end
    end
    if not back[to] then return end
    local list,at={},to
    while at do table.insert(list,1,d.taxiById[at]); at=back[at] end
    return list
end
-- While you fly: {pts=the way flown}, the same table for the whole flight
-- (pts nil when Polestar doesn't know which flight it is).
local flown
local function flightWay(p)
    if not flightNow() then flown=nil return end
    local ok,s=pcall(function() return p.CharState().flightNow end)
    s=ok and type(s)=="table" and s or {}
    local from,to=s.from,s.to
    if flown and flown.from==from and flown.to==to then return flown end
    flown={from=from,to=to}
    if from and to then
        pcall(function()
            local list=hops(p,p.Nav.GetTravelData(),from,to)
            if list then
                local pts=flownPoints(p,list)
                flown.pts,flown.land=pts,pts[#pts]
            end
        end)
    end
    return flown
end
-- Where the flight lands, in percent of map id.
function C.flightLanding(id)
    local p=ps()
    local way=p and flightWay(p)
    if way and way.land then return worldToMap(id,way.land[1],way.land[2],way.land[3]) end
end
-- The legs to draw. In the air Polestar still has a walk from where you were;
-- the flight itself takes its place, with what follows a planned flight.
local function routeLegs(geom,way)
    local legs=geom and geom.legs or {}
    if not way then return legs end
    local cur
    for i,leg in ipairs(legs) do if leg.current then cur=i break end end
    local planned=cur and legs[cur].kind=="flight"
    if not way.pts then return planned and legs or {} end
    local out={{kind="flight",current=true,pts=way.pts,flown=true}}
    if planned then for i=cur+1,#legs do out[#out+1]=legs[i] end end
    return out
end
-- A planned flight's points are its flight masters: put the curves between.
local function plannedPoints(p,pts)
    local ok,got=pcall(function()
        local nodes={}
        for i,pt in ipairs(pts) do
            local c,wx,wy=routePoint(pt)
            nodes[i]={c=c,wx=wx,wy=wy}
            for _,node in ipairs(p.Nav.GetTravelData().taxi) do
                if node.c==c and math.abs(node.wx-wx)<5 and math.abs(node.wy-wy)<5 then nodes[i]=node break end
            end
        end
        return flownPoints(p,nodes)
    end)
    return ok and got or pts
end
local function routeOf(m,id)
    local p=ps()
    local geom,way
    if id and routeVisible(p,m) and p.Nav and p.Nav.GetRouteGeometry then
        local ok,got=pcall(p.Nav.GetRouteGeometry)
        geom=ok and type(got)=="table" and got or nil
        way=flightWay(p)
    end
    local old,now=m.route,GetTime and C.number(GetTime()) or 0
    if not geom and not way then m.route=nil return end
    -- (colours and such are read again now and then)
    if old and old.geom==geom and old.way==way and old.id==id and now<old.till then return old end
    local R={geom=geom,way=way,id=id,segs={},till=now+3,yx=400,yy=267}
    if C_Map and C_Map.GetMapWorldSize then
        local ok,w,h=pcall(C_Map.GetMapWorldSize,id)
        w,h=ok and C.number(w),ok and C.number(h)
        if w and h and w>0 and h>0 then R.yx,R.yy=w/100,h/100 end
    end
    local shown,total,leaps={},0,false
    for _,leg in ipairs(routeLegs(geom,way)) do
        if leg.kind~="hearth" and leg.kind~="teleport" and leg.kind~="portal" then
            local pts=leg.pts or {}
            if leg.kind=="flight" and not leg.flown then pts=plannedPoints(p,pts) end
            shown[#shown+1]={kind=leg.kind,current=leg.current,pts=pts,leapt=leaps}; total=total+#pts
        else
            -- (a Hearthstone or portal comes before the flight masters after it)
            leaps=true
        end
    end
    local every=math.max(1,math.ceil(total/ROUTE_MAX))
    for _,leg in ipairs(shown) do
        -- (the flight master the way goes to first, and the pieces up to there)
        if leg.kind=="flight" and not way and not R.board and not leg.leapt then
            local c,wx,wy=routePoint(leg.pts[1] or {})
            local x,y
            if c and wx and wy then x,y=worldToMap(id,c,wx,wy) end
            if inside(x,y) then
                R.board={x=x,y=y,n=#R.segs}
                c,wx,wy=routePoint(leg.pts[#leg.pts])
                if c and wx and wy then x,y=worldToMap(id,c,wx,wy) end
                if inside(x,y) then R.board.lx,R.board.ly=x,y end
            end
        end
        local r,g,b=routeColor(p,leg.kind)
        local alpha=C.number(setting(p,m.compact and "nav.minimapRouteAlpha" or "nav.worldRouteAlpha")) or 1
        local later=C.number(setting(p,"nav.laterAlpha")) or .55
        local pts=leg.pts or {}
        local lc,lx,ly
        for i,pt in ipairs(pts) do
            local c,wx,wy=routePoint(pt)
            local nextC=pts[i+1] and routePoint(pts[i+1])
            if i==1 or i==#pts or i%every==0 or c~=lc or nextC~=c then
                local x,y
                if c and wx and wy then x,y=worldToMap(id,c,wx,wy) end
                if x and y and lx and lc==c then
                    R.segs[#R.segs+1]={lx,ly,x,y,r,g,b,alpha*(leg.current and 1 or later),leg.current and 4 or 2.5,current=leg.current and true or false}
                end
                lc,lx,ly=c,x,y
            end
        end
    end
    if old and old.geom==geom and old.way==way and old.id==id and #old.segs==#R.segs then R.at,R.x,R.y=old.at,old.x,old.y end
    m.route=R
    return R
end
-- How far along it you are: R.at, the piece you're beside, and R.x, R.y, the
-- place on it. The way behind you isn't drawn.
local function routeProgress(R,px,py)
    if not (R and px and py) then return end
    local function near(i)
        local s=R.segs[i]
        local ax,ay=(s[1]-px)*R.yx,(s[2]-py)*R.yy
        local dx,dy=(s[3]-s[1])*R.yx,(s[4]-s[2])*R.yy
        local l=dx*dx+dy*dy
        local t=l>0 and math.max(0,math.min(1,-(ax*dx+ay*dy)/l)) or 0
        local ex,ey=ax+t*dx,ay+t*dy
        return math.sqrt(ex*ex+ey*ey),s[1]+t*(s[3]-s[1]),s[2]+t*(s[4]-s[2])
    end
    local best,at,x,y
    if R.at then
        for i=math.max(1,R.at-2),math.min(#R.segs,R.at+12) do
            if R.segs[i].current then
                local d,nx,ny=near(i)
                if not best or d<best then best,at,x,y=d,i,nx,ny end
            end
        end
    end
    if not best or best>50 then
        -- (new, or off the path: anywhere on it, the earliest place about as
        -- near, where it passes you twice)
        local low
        for i,s in ipairs(R.segs) do
            if s.current then local d=near(i); if not low or d<low then low=d end end
        end
        for i,s in ipairs(R.segs) do
            if s.current then
                local d,nx,ny=near(i)
                if d<=low+12 then best,at,x,y=d,i,nx,ny break end
            end
        end
    end
    R.at,R.x,R.y=at,x,y
    R.beside=best and best<=80 or false
end
local function drawRoute(m,R,px,py)
    m.routeLines=m.routeLines or {}
    local pool={art=m.art,lines=m.routeLines,lineCount=0,normalized=function(_,x,y) return m:normalized(x,y) end}
    if R then
        routeProgress(R,px,py)
        for i,s in ipairs(R.segs) do
            if not (s.current and R.at and i<R.at) then
                local x,y=s[1],s[2]
                if i==R.at then
                    if R.beside then x,y=px,py else x,y=R.x,R.y end
                end
                stroke(pool,x,y,s[3],s[4],s[5],s[6],s[7],s[8],s[9])
            end
        end
    end
    for i=pool.lineCount+1,#m.routeLines do m.routeLines[i]:Hide() end
end
-- The route alone, for the ten times a second between full refreshes.
function C.renderRoute(m,id)
    if m.bare or not (m.drawn and m.prims and m.primsId==id) then return end
    local px,py=C.playerPosition(id)
    drawRoute(m,routeOf(m,id),px,py)
end
-- The box around the way still ahead of you, for the Objective view. While
-- Polestar works out a new path, the last one's stays for a few seconds.
-- With toBoard only the way to the flight master.
function C.routeBox(m,id,px,py,key,toBoard)
    local R,now=routeOf(m,id),GetTime()
    local b
    if R and #R.segs>0 then
        routeProgress(R,px,py)
        local function add(x,y)
            if not inside(x,y) then return end
            b=b or {x0=x,x1=x,y0=y,y1=y}
            b.x0,b.x1=math.min(b.x0,x),math.max(b.x1,x)
            b.y0,b.y1=math.min(b.y0,y),math.max(b.y1,y)
        end
        for i=1,toBoard and R.board and R.board.n or #R.segs do
            local s=R.segs[i]
            if not (s.current and R.at and i<R.at) then
                if i==R.at then add(R.x,R.y) else add(s[1],s[2]) end
                add(s[3],s[4])
            end
        end
    end
    if b then m.lastBox={box=b,key=key,id=id,till=now+4} return b end
    local old=m.lastBox
    if old and old.key==key and old.id==id and now<old.till then return old.box end
end
-- The flight master to walk to when the way there has a flight in it (nil in
-- the air). Kept a few seconds too while Polestar works out a new path.
function C.routeBoard(m,id,key)
    local R,now=routeOf(m,id),GetTime()
    if R and #R.segs>0 then
        m.lastBoard=R.board and {x=R.board.x,y=R.board.y,lx=R.board.lx,ly=R.board.ly,key=key,id=id,till=now+4} or nil
    end
    local b=m.lastBoard
    if b and b.key==key and b.id==id and now<b.till and not flightNow() then return b.x,b.y,b.lx,b.ly end
end
-- The way to a goal on another continent: where you leave this one (the
-- dock, the zeppelin tower, the portal), in percent of map id. "here": it
-- starts where you stand (a Hearthstone, a teleport). Kept a few seconds
-- while Polestar works out a new path; nil: no such way known.
function C.routeCrossing(m,id,key)
    local p,now=ps(),GetTime()
    local ok,geom=pcall(p and p.Nav and p.Nav.GetRouteGeometry or function() end)
    local legs=ok and type(geom)=="table" and geom.legs
    local on=false
    for _,leg in ipairs(type(legs)=="table" and legs or {}) do
        on=on or leg.current
        local pts=leg.pts or {}
        local c,wx,wy=routePoint(pts[1])
        local to=routePoint(pts[#pts])
        if on and leg.kind~="walk" and c and to and c~=to then
            local found
            if leg.kind=="hearth" or leg.kind=="teleport" then found={here=true}
            else
                local x,y=worldToMap(id,c,wx,wy)
                if inside(x,y) then found={x=x,y=y} end
            end
            if found then found.key,found.id,found.till=key,id,now+4; m.lastCrossing=found end
            break
        end
    end
    local b=m.lastCrossing
    if b and b.key==key and b.id==id and now<b.till then return b.here and "here" or "way",b.x,b.y end
end
-- The whole trip is shown first, for a few seconds: once per flight, and
-- again when you tap Objective. True while it shows.
local OVERVIEW=3
function C.routeOverview(m,revision,bx,by,lx,ly)
    if not bx then
        -- (once you've flown it, the same flight is a new one)
        if flightNow() then m.tripKey=nil end
        return false
    end
    local key=("%s:%.2f:%.2f:%.2f:%.2f"):format(tostring(revision),bx,by,lx or 0,ly or 0)
    if m.tripKey~=key then m.tripKey,m.tripTill=key,GetTime()+OVERVIEW end
    return GetTime()<m.tripTill
end
local function collect(m,id,viewportOnly)
    local P={lines={},pins={},polys={}}
    local p=ps()
    routeOf(m,id)
    -- (the Death page: the way to your corpse, nothing else)
    if m.routeOnly then return P end
    -- (Quests' map of a quest that isn't the guide's: only its own place)
    if m.bare then return P end
    local seenQuests={}
    local hasTarget=false
    if p and p.Pins and p.Pins.GetLayer then
        for _,name in ipairs(layers) do
            -- Read the existing layer. Respect Polestar's own layer switches.
            if surfaceVisible(p,m,name) and (not p.Pins.IsLayerVisible or p.Pins.IsLayerVisible(name)) then
                for i,pin in ipairs(zonePins(m,id,name,p.Pins.GetLayer(name),viewportOnly)) do
                    if i>4000 or #P.pins>=PIN_LIMIT then break end
                    local kept=drawPin(P,id,name,pin,m.compact)
                    if name=="nav.target" and kept then hasTarget=true end
                    if kept and name:match("^quests%.") then
                        if C.number(pin.questID) then seenQuests[pin.questID]=true end
                        for _,qid in ipairs(type(pin.refs)=="table" and pin.refs or {}) do
                            if C.number(qid) then seenQuests[qid]=true end
                        end
                    end
                end
            end
        end
    end
    -- Older Polestar versions may not expose the layers; show known target.
    if not hasTarget and p and surfaceVisible(p,m,"nav.target") and p.Nav and p.Nav.GetTarget and not (p.Pins and p.Pins.GetLayer and p.Pins.GetLayer("nav.target")) then
        local t=p.Nav.GetTarget()
        if t then drawPin(P,id,"nav.target",t,m.compact) end
    end
    -- Native and gathering pins are read per zone. On the continent map,
    -- m.extraZones lists the zones to read (the player's and the goal's),
    -- each with its rectangle in continent percent.
    local function extras(holder,zone,place)
        local native,gather=C.mapExtraPins(holder,zone,viewportOnly)
        for _,pin in ipairs(native) do
            if not pin.questID or not seenQuests[pin.questID] then drawPin(P,id,"native",place(pin),m.compact) end
        end
        for _,pin in ipairs(gather) do
            if #P.pins>=PIN_LIMIT then break end
            drawPin(P,id,"gather",place(pin),m.compact)
        end
    end
    if C.mapExtraPins and m.extraZones then
        m.zoneHolders=m.zoneHolders or {}
        for _,z in ipairs(m.extraZones) do
            local holder=m.zoneHolders[z.id] or {compact=m.compact}
            m.zoneHolders[z.id]=holder
            extras(holder,z.id,function(pin)
                local q={}
                for k,v in pairs(pin) do q[k]=v end
                q.map=id
                q.x=z.x0+(C.number(pin.x) or 0)/100*(z.x1-z.x0)
                q.y=z.y0+(C.number(pin.y) or 0)/100*(z.y1-z.y0)
                return q
            end)
        end
    elseif C.mapExtraPins then
        extras(m,id,function(pin) return pin end)
    end
    return P
end
-- Collect (unless only the view moved) and draw.
local function renderOverlays(m,id,viewportOnly)
    if not m.drawn or not id then paint(m,nil); drawRoute(m,nil); return end
    if not (viewportOnly and m.prims and m.primsId==id) then
        m.prims,m.primsId=collect(m,id,viewportOnly),id
    end
    paint(m,m.prims)
    drawRoute(m,not m.bare and m.route and m.route.id==id and m.route or nil,C.playerPosition(id))
end


C.renderMapOverlays=renderOverlays
-- /thorcompanion guidedump: what Polestar's step view holds for the
-- current step (field names, short values), to see where text lives.
function C.dumpGuideStep()
    local say=function(t) DEFAULT_CHAT_FRAME:AddMessage("|cff7fd4f5ThorCompanion|r "..t) end
    local e=engine()
    local ok,idx=pcall(function() return e and e.GetStepIndex() end)
    local okv,view=pcall(function() return idx and e.GetStepView(idx,true) end)
    if not (okv and type(view)=="table") then say("No step view."); return end
    local function show(prefix,t,depth)
        local keys={}
        for k in pairs(t) do keys[#keys+1]=tostring(k) end
        table.sort(keys)
        for _,k in ipairs(keys) do
            local v=t[k] if v==nil then v=t[tonumber(k)] end
            local kind=type(v)
            if kind=="table" and depth<2 and k~="goals" then show(prefix..k..".",v,depth+1)
            elseif kind~="function" and kind~="table" then
                local text=tostring(v):gsub("|","||")
                say(prefix..k.." = "..text:sub(1,90))
            elseif kind=="table" then say(prefix..k.." = table") end
        end
    end
    show("",view,0)
    for i,goal in ipairs(view.goals or {}) do
        if i>6 then say("... "..#view.goals.." goals"); break end
        if type(goal)=="table" then show("goal"..i..".",goal,1) end
    end
end
local function label(parent,x,y,w,font,color)
    local l=C.label(parent,font,color)
    l:SetPoint("TOPLEFT",x,y)
    l:SetWidth(w)
    return l
end
local NO_COUNT_GOAL={accept=true,turnin=true,complete=true,talk=true,["goto"]=true,fly=true,hearth=true,home=true,boat=true,train=true,buy=true}
-- A quest goal's progress ("3/8") from the game's quest log, when Polestar
-- gives no count of its own: the objective whose words the goal names,
-- else the quest's only open objective. With several open and none named,
-- no count: which one is meant isn't known.
local function plainWords(s)
    -- (both sides alike: "Bingles' Wrench" is found as "bingles wrench")
    return (s:lower():gsub("\226\128[\152\153\156\157]",""):gsub("%p",""):gsub("%s+"," "):gsub("^ ",""):gsub(" $",""))
end
local function questCount(goal)
    local kind=C.text(goal and goal.t):lower():gsub("[%s_%-]+","")
    if NO_COUNT_GOAL[kind] then return nil end
    local said=C.text(goal and (goal.text or goal.t)):lower()
    if said:match("^accept%s") or said:match("^turn%s*in%s") then return nil end
    local q=tonumber(goal and goal.quest)
    if not q or goal.status=="done" or not (C_QuestLog and C_QuestLog.GetQuestObjectives) then return nil end
    local ok,objs=pcall(C_QuestLog.GetQuestObjectives,q)
    if not ok or type(objs)~="table" or #objs==0 then return nil end
    local function count(o)
        local have,need=tonumber(o.numFulfilled),tonumber(o.numRequired)
        if have and need and need>0 then return math.min(have,need).."/"..need end
    end
    said=plainWords(said)
    local open,best,bestLen={},nil,0
    for _,o in ipairs(objs) do
        if type(o)=="table" then
            -- its words, without the count ("Coyote slain: 3/8" -> "coyote")
            local words=plainWords((C.text(o.text):lower():gsub("%d+%s*/%s*%d+",""):gsub("slain","")))
            -- (the longest name wins: "Boar Meat" over "Boar")
            if words~="" and said~="" and #words>bestLen and (said:find(words,1,true) or words:find(said,1,true)) then best,bestLen=o,#words end
            if not o.finished then open[#open+1]=o end
        end
    end
    if best then return count(best) end
    return #open==1 and count(open[1]) or nil
end
C.questCount=questCount
local function limit(s)
    -- Avoid splitting UTF-8 bytes; WoW fontstring max lines handles long text.
    return (C.text(s):gsub("|H.-|h(.-)|h","%1"):gsub("|T.-|t",""):gsub("|A.-|a",""))
end
-- The way starts with a Hearthstone or a teleport: nothing to draw on the
-- map, so it's said first in the step list. What Polestar calls it, what it
-- saves or how long it isn't ready, and its icon.
function C.guideCast()
    local nav=ps() and ps().Nav
    local T=type(nav)=="table" and nav.travel
    if not (T and T.CurrentLeg) then return end
    local ok,row=pcall(function()
        if not (nav.GetTarget and nav.GetTarget()) then return end
        local leg=T.CurrentLeg()
        if type(leg)~="table" or leg.kind~="hearth" and leg.kind~="teleport" then return end
        local text=limit(leg.label)
        if text=="" then return end
        local what,saves=text:match("^(.-): (saves .+)$")
        local wait=T.WaitText and limit(T.WaitText(leg)) or ""
        return {status="cast",text=what or text,note=wait~="" and wait or saves,icon=T.LegIcon and T.LegIcon(leg) or nil}
    end)
    return ok and row or nil
end
local function twoLines(fs)
    if fs.SetMaxLines then fs:SetMaxLines(2) end
    if fs.SetWordWrap then fs:SetWordWrap(true) end
end
local guide={index=1,pages=1,follow=false,splitIndex=2,headingSize=20}
local splits={204,244,286}
-- Page height: down to eight units above the tabs.
local PAGE_H=C.PAGE_H or 396
-- The goal list runs from below the step line to just above the step
-- buttons; "While here" lines are rows at its end, so nothing is cut off.
local LIST_TOP=68
local function listHeight() return PAGE_H-LIST_TOP-46 end
function guide:layout()
    local lw=splits[self.splitIndex]
    self.extra=C.pageExtra and C.pageExtra() or 0
    local rw=(self.expanded and 576 or 570-lw)+self.extra
    self.left:SetShown(not self.expanded)
    self.left:SetSize(lw,PAGE_H)
    self.stepTitle:SetWidth(self.doneBtn and self.doneBtn:IsShown() and (lw-92) or (lw-16))
    self.step:SetWidth(lw-16)
    local lh=listHeight()
    self.scroll:SetSize(lw-16,lh)
    self.content:SetSize(lw-16,math.max(lh,self.content:GetHeight() or lh))
    self.track:SetHeight(lh)
    for _,q in ipairs(self.rows) do q[2]:SetWidth(lw-28) end
    for _,b in ipairs(self.stepButtons) do b:SetSize((lw-18)/2,34) end
    self.right:ClearAllPoints()
    self.right:SetPoint("TOPLEFT",self.frame,"TOPLEFT",self.expanded and 0 or lw+6,0)
    self.right:SetSize(rw,PAGE_H)
    self.zone:SetWidth(rw-12)
    -- A docked map shows the zone itself, so the zone line goes and the
    -- map fills the panel; controls float cleanly as overlays on the map.
    local top=4
    self.zone:SetShown(not self.dockedMap)
    if not self.dockedMap then top=34 end
    local height=PAGE_H-top-4
    self.holder:ClearAllPoints()
    self.holder:SetPoint("TOPLEFT",4,-top)
    self.holder:SetSize(rw-8,height)
    self.map:setSize(rw-8,height)
    if self.world then self.world:setSize(rw-8,height) end
    self.legend:ClearAllPoints()
    self.legend:SetPoint("BOTTOMLEFT",self.holder,"BOTTOMLEFT",6,8)
    self.legend:SetWidth(math.max(80,rw-156))
    self.expandLabel:SetText(self.expanded and "Back" or "Expand")
    self.splitButton:SetShown(not self.expanded)
end
function guide:styleMode()
    if not (self.playerBtn and self.targetBtn) then return end
    local f=self.follow
    self.playerBtn:SetAlpha(f and 1 or .92)
    C.chrome(self.playerBg,f and "active" or "choice")
    C.chrome(self.targetBg,f and "choice" or "active")
    self.playerBg:SetAlpha(f and .92 or .74)
    self.playerLabel:SetTextColor(f and .49 or .88,f and .84 or .91,f and .96 or .94)
    self.targetBtn:SetAlpha((not f) and 1 or .92)
    self.targetBg:SetAlpha((not f) and .92 or .74)
    self.targetLabel:SetTextColor((not f) and .49 or .88,(not f) and .84 or .91,(not f) and .96 or .94)
end
function guide:build(frame)
    if C.findButtons then self.findButtons=C.findButtons(frame) end
    self.pageFrame=frame
    local left=CreateFrame("Frame",nil,frame)
    self.left=left
    left:SetPoint("TOPLEFT",0,0); left:SetSize(244,360)
    C.fill(left,.06,.065,.075)
    self.stepTitle=label(left,8,-6,228,18,{.9,.8,.55}); twoLines(self.stepTitle)
    self.doneBtn,_,self.doneLabel=C.button(left,"Done",78,28,function()
        local show=not (C.db and C.db.guideShowDone==true)
        if C.db then C.db.guideShowDone=show end
        if show then self.scrollResetToTop=true else self.ensureActiveVisible=true end
        C.refresh()
    end)
    self.doneBtn:SetPoint("TOPRIGHT",-6,-6)
    self.doneBtn:Hide()
    self.step=label(left,8,-46,228,15,{.67,.76,.82})
    self.questTimer=C.label(left,17); self.questTimer:SetPoint("TOPRIGHT",-10,-44); self.questTimer:SetJustifyH("RIGHT")
    C.questTimerLabel(self.questTimer)
    self.eta=C.label(left,15,{.55,.85,.62}); self.eta:SetPoint("TOPRIGHT",self.questTimer,"TOPLEFT",0,-2); self.eta:SetJustifyH("RIGHT")
    C.etaLabel(self.eta,left)
    -- The goal list scrolls by the pixel: drag it with a finger (on a row
    -- too; a drag is not a tap) or turn the wheel. A thin bar on its right
    -- shows where you are and that there is more.
    self.scroll=CreateFrame("ScrollFrame",nil,left)
    self.scroll:SetPoint("TOPLEFT",6,-LIST_TOP)
    self.scroll:SetSize(228,listHeight())
    self.content=CreateFrame("Frame",nil,self.scroll)
    self.content:SetSize(228,listHeight())
    self.scroll:SetScrollChild(self.content)
    self.offset=0
    self.track=CreateFrame("Frame",nil,left)
    self.track:SetPoint("TOPRIGHT",-4,-LIST_TOP); self.track:SetSize(4,listHeight())
    C.fill(self.track,.12,.13,.15)
    self.thumb=self.track:CreateTexture(nil,"ARTWORK")
    C.chrome(self.thumb,"thumb"); self.thumb:SetWidth(4)
    self.scroll:EnableMouseWheel(true)
    self.scroll:SetScript("OnMouseWheel",function(_,d) self:scrollTo(self.offset-d*48) end)
    self.scroll:EnableMouse(true)
    self.scroll:SetScript("OnMouseDown",function() self:dragStart() end)
    self.scroll:SetScript("OnUpdate",function() self:dragMove() end)
    self.rows={}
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
    self.right=right
    C.fill(right,.06,.065,.075)
    self.zone=label(right,6,-4,310,18); twoLines(self.zone)
    self.holder=CreateFrame("Frame",nil,right)
    self.holder:SetPoint("TOPLEFT",4,-4); self.holder:SetSize(318,PAGE_H-8)
    self.map=C.newMap(self.holder,318,PAGE_H-8)
    if C.newWorldCanvas then
        self.world=C.newWorldCanvas(self.holder,318,PAGE_H-8)
        self.world.art:Hide()
    end
    C.createWorldMapDock(self.holder,self.map.art)
    if C.createMinimapDock then
        C.createMinimapDock(self.holder,function() return self.worldOn and self.world.art or self.map.art end,nil,"guide")
    end
    self.legend=label(self.holder,6,8,180,14,{.67,.76,.82}); twoLines(self.legend)
    self.legend:SetFont(STANDARD_TEXT_FONT,13,"OUTLINE")
    local level=math.max(self.map.art:GetFrameLevel(),self.world and self.world.art:GetFrameLevel() or 1)+10
    local player,pbg,pl=C.overlayButton(self.holder,"Player",62,28,level,13,function()
        self.follow=true; self.selectedGoal=nil; self.indoorOverride=nil; self.map:reset(); self.focusRevision=(self.focusRevision or 0)+1
        if self.world then self.world.handUntil=nil; self.world.zoomTo=nil end
        C.refresh()
    end)
    player:SetPoint("TOPRIGHT",self.holder,"TOPRIGHT",-91,-5)
    self.playerBtn,self.playerBg,self.playerLabel=player,pbg,pl
    local target,tbg,tl=C.overlayButton(self.holder,"Objective",82,28,level,13,function()
        self.follow=false; self.selectedGoal=nil; self.indoorOverride=true; self.map:reset(); self.focusRevision=(self.focusRevision or 0)+1
        if self.world then self.world.handUntil=nil; self.world.zoomTo=nil end
        C.refresh()
    end)
    target:SetPoint("TOPRIGHT",self.holder,"TOPRIGHT",-5,-5)
    self.targetBtn,self.targetBg,self.targetLabel=target,tbg,tl
    local plus=C.overlayButton(self.holder,"+",28,28,level,20,function()
        if self.indoorOn and C.zoomNativeMinimap and C.zoomNativeMinimap(1) then return end
        if self.worldOn then self.world:zoomBy(1.4) return end
        if not C.zoomNativeWorldMap(1) then self.map:changeZoom(1.4); C.refresh() end
    end,.7,.55)
    plus:SetPoint("TOPRIGHT",self.holder,"TOPRIGHT",-5,-38)
    local minus=C.overlayButton(self.holder,"-",28,28,level,20,function()
        if self.indoorOn and C.zoomNativeMinimap and C.zoomNativeMinimap(-1) then return end
        if self.worldOn then self.world:zoomBy(1/1.4) return end
        if not C.zoomNativeWorldMap(-1) then self.map:changeZoom(1/1.4); C.refresh() end
    end,.7,.55)
    minus:SetPoint("TOPRIGHT",self.holder,"TOPRIGHT",-5,-70)
    self.indoorBtn,self.indoorBg,self.indoorLabel=C.overlayButton(self.holder,"World",56,28,level,12,function()
        self.indoorOverride=self.indoorOn and true or false
        C.refresh()
    end)
    self.indoorBtn:SetPoint("TOPRIGHT",self.holder,"TOPRIGHT",-5,-102)
    self.indoorBtn:Hide()
    self.mapControls={player,target,plus,minus}
    self.spotBtn,self.spotBg,self.spotLabel=C.overlayButton(self.holder,"Area",92,28,level,13,function()
        local p=ps()
        if p and p.Nav and p.Nav.NextSpot then pcall(p.Nav.NextSpot) end
        if self.world then self.world.handUntil=nil; self.world.zoomTo=nil end
        C.refresh()
    end)
    self.spotBtn:SetPoint("BOTTOMLEFT",self.holder,"BOTTOMLEFT",5,5)
    self.spotBtn:Hide()
    local expand,bg,l=C.overlayButton(self.holder,"Expand",68,28,level,13,function()
        self.expanded=not self.expanded
        self:layout(); C.refresh()
    end)
    self.expandLabel=l
    expand:SetPoint("BOTTOMRIGHT",self.holder,"BOTTOMRIGHT",-5,5)
    local sbg,sl
    self.splitButton,sbg,sl=C.overlayButton(self.holder,"Split",56,28,level,13,function()
        self.splitIndex=self.splitIndex%#splits+1
        self.index=1
        self:layout(); C.refresh()
    end)
    self.splitButton:SetPoint("BOTTOMRIGHT",self.holder,"BOTTOMRIGHT",-77,5)
    self:styleMode()
    self:layout()
end
function guide:scrollTo(y)
    local lh=listHeight()
    local max=math.max(0,(self.contentH or lh)-lh)
    self.offset=math.max(0,math.min(max,y or 0))
    self.scroll:SetVerticalScroll(self.offset)
    self.track:SetShown(max>0)
    if max>0 then
        local th=math.max(24,lh*lh/(self.contentH or lh))
        self.thumb:ClearAllPoints()
        self.thumb:SetPoint("TOPLEFT",0,-(lh-th)*(self.offset/max))
        self.thumb:SetHeight(th)
    end
end
local function cursorY(f)
    local _,y=GetCursorPosition()
    return y/((f:GetEffectiveScale()) or 1)
end
function guide:dragStart()
    self.drag={y=cursorY(self.scroll),start=self.offset,moved=false}
end
function guide:dragMove()
    local d=self.drag
    if not d then return end
    if not IsMouseButtonDown("LeftButton") then self.drag=nil return end
    local dy=cursorY(self.scroll)-d.y
    if math.abs(dy)>6 then d.moved=true end
    if d.moved then self:scrollTo(d.start+dy) end
end
function guide:row(i)
    local r=self.rows[i]
    if r then return r end
    local row=CreateFrame("Button",nil,self.content)
    local bg=C.fill(row,.095,.105,.12)
    local l=label(row,6,-5,216,16)
    if l.SetWordWrap then l:SetWordWrap(true) end
    row:SetScript("OnMouseDown",function() self:dragStart() end)
    row:SetScript("OnClick",function()
        local d=self.drag
        if d and d.moved then return end
        if row.goal and row.goal.status=="trip" then
            local nav=ps() and ps().Nav
            if nav and nav.BackToGuide then pcall(nav.BackToGuide) end
            C.refresh()
            return
        end
        if row.goal and row.goal.map then
            self.follow=false
            self.selectedGoal=row.goal
            self.focusRevision=(self.focusRevision or 0)+1
            self.map:reset()
            C.refresh()
        end
    end)
    r={row,l,bg}; self.rows[i]=r
    return r
end
function guide:refresh()
    if self.findButtons then self.findButtons() end
    -- (inside a dungeon the dungeon view covers the guide)
    self.inDungeon=C.dungeonGuide and self.pageFrame and C.dungeonGuide(self.pageFrame) and true or false
    if self.inDungeon then return end
    if self.extra~=(C.pageExtra and C.pageExtra() or 0) then self:layout() end
    local e=engine()
    local g=C.guideReady() and e.GetGuide()
    self.displayTitle=g and limit(g.title or g.id) or "Guide"
    if self.displayTitle=="" then self.displayTitle="Guide" end
    local idx=g and C.number(e.GetStepIndex())
    local view=idx and e.GetStepView(idx,true)
    if idx~=self.lastStep or g~=self.lastGuide then
        self.index=1
        self.offset=0
        self.lastStep,self.lastGuide=idx,g
        self.selectedGoal=nil
        if not self.follow then self.map:reset() end
    end
    self.stepTitle:SetText(view and limit(view.title or g.title) or "No active Polestar guide")
    local step=idx and (e.StepNumber and e.StepNumber(idx) or idx)
    local count=idx and (e.StepTotal and e.StepTotal() or (e.GetStepCount and e.GetStepCount()))
    self.step:SetText(idx and ("Step "..C.text(step,"?").." / "..C.text(count,"?")) or "Open Polestar to select a guide")
    for _,b in ipairs(self.stepButtons) do b:SetShown(view~=nil) end
    local goals={}
    -- A place picked in Find or Training (or Polestar's own search) has the
    -- arrow until you're there: said first, and a tap gives it back.
    local nav=ps() and ps().Nav
    local okTrip,trip=pcall(function() return nav and nav.Trip and nav.Trip() end)
    if okTrip and type(trip)=="table" then
        local name,kind=limit(trip.name),limit(trip.label)
        local what=name
        if kind~="" and not name:lower():find(kind:lower(),1,true) then what=kind..(name~="" and " "..name or "") end
        goals[1]={status="trip",text="Navigating to "..(what~="" and what or "the place you picked"),note="Tap to go back to the guide"}
    end
    local cast=C.guideCast()
    if cast then
        -- (not when the step itself says so)
        for _,goal in ipairs(view and view.goals or {}) do
            if goal.t=="hearth" and goal.index==view.current then cast=nil break end
        end
    end
    if cast then
        goals[#goals+1]=cast
        if self.lastCast~=cast.text then self.scrollResetToTop=true end
    end
    self.lastCast=cast and cast.text or nil
    local extraRows=#goals
    local showDone=C.db and C.db.guideShowDone==true
    local doneCount=0
    for _,goal in ipairs(view and view.goals or {}) do
        if not goal.folded and goal.status~="na" then
            if goal.status=="done" then doneCount=doneCount+1 end
            if showDone or goal.status~="done" then goals[#goals+1]=goal end
        end
        if #goals>=96 then break end
    end
    if #goals==extraRows and doneCount>0 then
        goals[#goals+1]={status="note",text="All step objectives done"}
    end
    -- The step's instructions (Polestar's step note, its "author's tip")
    -- go below the goals, as Polestar's guide frame shows them.
    local note=view and C.text(view.note)
    if note and note~="" then goals[#goals+1]={status="note",text=note} end
    -- Polestar's "While here" list, every entry, at the end.
    local here=view and e.GetWhileHereList and e.GetWhileHereList()
    for _,h in ipairs(type(here)=="table" and here or {}) do
        if type(h)=="table" then
            local t=limit(h.text or h.title)
            if t~="" then goals[#goals+1]={status="here",text="While here: "..t,map=h.map,x=h.x,y=h.y} end
        end
    end
    local lw=splits[self.splitIndex]
    if self.doneBtn then
        self.doneBtn:SetShown(doneCount>0)
        if doneCount>0 then
            self.doneLabel:SetText(showDone and "Hide done" or ("Done ("..doneCount..")"))
        end
        self.stepTitle:SetWidth(doneCount>0 and (lw-92) or (lw-16))
    end
    local height=0
    local activeTop,activeBottom
    for i,goal in ipairs(goals) do
        local r=self:row(i)
        r[1].goal=goal
        r[1]:Show()
        r[2]:SetWidth(lw-28)
        local current=view and goal.index and goal.index==view.current
        -- ASCII prefixes also work with the client's limited game font.
        local whileHere=goal.status=="here"
        local info=goal.status=="note" or whileHere
        local onTrip=goal.status=="trip" or goal.status=="cast"
        local prefix=(info or onTrip) and "" or goal.status=="done" and "[Done] " or current and "> " or "- "
        local count=goal.countText and C.text(goal.countText) or questCount(goal)
        if goal.status=="cast" and goal.icon then prefix="|T"..tostring(goal.icon)..":18:18:0:0:64:64:5:59:5:59|t " end
        local message=prefix..limit(goal.text or goal.t)..(count and count~="" and ("  "..count) or "")
        -- A goal's own note (Polestar's goal.note), on the next line.
        local extra=not info and C.text(goal.note) or ""
        if extra~="" then message=message.."\n|cffc2b9a9"..limit(extra).."|r" end
        -- the font before measuring, so the row fits its text
        r[2]:SetFont(STANDARD_TEXT_FONT,goal.status=="note" and 13 or whileHere and 14 or 16,"")
        r[2]:SetText(message)
        local measured=r[2].GetStringHeight and r[2]:GetStringHeight()
        local rh=math.max(36,(measured and measured>0 and measured or 18)+12)
        local rowTop=height
        r[1]:ClearAllPoints()
        r[1]:SetPoint("TOPLEFT",self.content,"TOPLEFT",0,-height)
        r[1]:SetSize(lw-16,rh)
        height=height+rh+4
        if current and not activeTop then activeTop,activeBottom=rowTop,rowTop+rh end
        -- Instructions: a size smaller, in Polestar's dim text colour.
        if whileHere then r[2]:SetTextColor(.6,.87,.61)
        elseif info then r[2]:SetTextColor(.76,.73,.66)
        else r[2]:SetTextColor(goal.status=="done" and .55 or .92,goal.status=="done" and .8 or .94,.82) end
        if onTrip then r[2]:SetTextColor(1,.85,.4); r[3]:SetColorTexture(.2,.17,.07,1)
        elseif info then r[3]:SetColorTexture(.07,.075,.085,1)
        else r[3]:SetColorTexture(current and .15 or .095,current and .22 or .105,current and .26 or .12,1) end
    end
    for i=#goals+1,#self.rows do self.rows[i][1]:Hide(); self.rows[i][1].goal=nil end
    local total=math.max(listHeight(),height)
    self.contentH=total
    self.content:SetSize(lw-16,total)
    local activeKey=table.concat({tostring(idx),tostring(view and view.current)},":")
    if self.scrollResetToTop then
        self.offset=0
        self.scrollResetToTop=nil
    elseif activeTop and (activeKey~=self.lastActiveKey or self.ensureActiveVisible) then
        local lh=listHeight()
        if activeTop<self.offset or activeBottom>self.offset+lh then
            self.offset=math.max(0,activeTop-4)
        end
        self.ensureActiveVisible=nil
    end
    self.lastActiveKey=activeKey
    self:scrollTo(self.offset)
    local playerMap=C.playerMap()
    local target=ps() and ps().Nav and ps().Nav.GetTarget and ps().Nav.GetTarget()
    local waypoint=not target and view and e.GetWaypoint and e.GetWaypoint()
    target=self.selectedGoal or target or waypoint
    local id=self.follow and playerMap or (target and C.number(target.map)) or playerMap
    self:styleMode()
    local indoors=IsIndoors and IsIndoors() and true or false
    if not indoors then self.indoorOverride=nil end
    self.lastIndoors=indoors
    local wantIndoor=indoors and C.setGuideMinimap~=nil and C.db and C.db.minimapMode~="custom"
        and self.indoorOverride==false
    self.indoorOn=wantIndoor and true or false
    if C.setGuideMinimap then C.setGuideMinimap(self.indoorOn) end
    if self.indoorBtn then
        self.indoorBtn:SetShown(indoors and C.setGuideMinimap~=nil and C.db and C.db.minimapMode~="custom" and true or false)
        if self.indoorLabel then self.indoorLabel:SetText(self.indoorOn and "World" or "Indoor") end
    end
    local info=id and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(id)
    self.zone:SetText(info and C.text(info.name,"Map") or C.text(GetZoneText and GetZoneText(),"Map"))
    if self.indoorOn then
        if self.compactMap or not self.dockedMap then
            self.compactMap=false; self.dockedMap=true
            self:layout()
        end
        for _,button in ipairs(self.mapControls) do button:Show() end
        if self.spotBtn then self.spotBtn:Hide() end
        if self.world then self.world.art:Hide() end
        self.map.art:Hide()
        self.legend:SetText("")
        if C.syncMinimapDock then C.syncMinimapDock(true) end
        return
    end
    if C.guideMinimapActive and C.guideMinimapActive() and C.syncMinimapDock then
        C.syncMinimapDock(true)
    end
    -- The continent map (default; /thorcompanion mapsource native for the
    -- game's own map).
    if self.world and C.db and C.db.guideMap~="native" then
        self:worldMap(playerMap,target)
        return
    end
    if self.worldOn then
        self.worldOn=false
        self.world.art:Hide()
        self.map.art:Show()
    elseif not self.map.art:IsShown() then
        self.map.art:Show()
    end
    -- Native canvas receives the same objective/player target. Only refocus
    -- when the step, target, zone or explicit selection changes so touch
    -- panning and native zoom aren't overwritten by periodic refreshes.
    local px,py=C.playerPosition(id)
    local x,y,z
    if self.follow then x,y,z=px,py,1
    elseif target then
        x,y=pinPosition(id,target)
        if inside(x,y) then
            z=2.5
            if px then
                local extent=math.max(math.abs(x-px),math.abs(y-py))+18
                z=math.max(1,math.min(3.5,100/extent))
                x,y=(x+px)/2,(y+py)/2
            end
        else x,y=nil,nil end
    end
    local tx,ty
    if target then tx,ty=pinPosition(id,target) end
    local key=table.concat({tostring(id),tostring(idx),self.follow and "player" or "objective",
        tostring(self.lastGuide),tostring(self.focusRevision or 0),self.follow and "" or tostring(tx),
        self.follow and "" or tostring(ty)},":")
    local playerX,playerY=C.playerPosition(playerMap)
    -- ox/oy: the player and gx/gy: the goal, both in map id's own
    -- coordinates; the native map camera fits its zoom to them as you move.
    local tracking={playerMap=playerMap,px=playerX,py=playerY,
        targetMap=not self.follow and inside(tx,ty) and id or nil,tx=tx,ty=ty,
        map=id,objective=not self.follow,ox=px,oy=py,
        gx=not self.follow and inside(tx,ty) and tx or nil,gy=not self.follow and inside(tx,ty) and ty or nil}
    if C.syncWorldMap(id,x,y,z,key,"guide",tracking) then
        local provider,kind=C.worldMapProvider()
        local mode=self.follow and "Player" or "Objective"
        if kind=="pad" then mode=C.worldMapCameraMode() or "Touch to pan" end
        local compact=kind=="pad"
        if self.compactMap~=compact or not self.dockedMap then
            self.compactMap=compact
            self.dockedMap=true
            self:layout()
            C.syncWorldMap(id,x,y,z,key,"guide",tracking)
        end
        for _,button in ipairs(self.mapControls) do button:SetShown(kind~="pad") end
        self.legend:SetText(provider.." • "..mode)
        return
    end
    if self.compactMap or self.dockedMap then self.compactMap=false; self.dockedMap=false; self:layout() end
    if self.spotBtn then self.spotBtn:Hide() end
    for _,button in ipairs(self.mapControls) do button:Show() end
    self.map:prepare(id)
    if not self.map.manual then
        local px,py=C.playerPosition(id)
        if self.follow and px then
            self.map:focus(px,py,self.map.zoom,false)
        elseif not self.follow and target then
            local x,y=pinPosition(id,target)
            if inside(x,y) then
                local zoom=2.5
                if px then
                    local extent=math.max(math.abs(x-px),math.abs(y-py))+18
                    zoom=math.max(1,math.min(3.5,100/extent))
                    x,y=(x+px)/2,(y+py)/2
                end
                self.map:focus(x,y,zoom,false)
            end
        end
    end
    self.map:update(id)
    renderOverlays(self.map,id)
    local status=C.worldMapDockStatus()
    self.legend:SetText(status or string.format("%.1fx %s",self.map.zoom,self.map.manual and "Manual" or self.follow and "Player" or "Goal"))
end
-- Guide on the continent map. Objective: the camera fits player and goal
-- (zooming out across zones and in as the goal gets near); Player: it
-- follows the player. A goal on another continent shows that continent.
-- The view jumps only on first show and on the Player/Objective buttons;
-- step and goal changes ease there like any other move.
local function inPoly(x,y,poly)
    local insidePoly=false
    local j=#poly
    for i=1,#poly do
        local xi,yi=poly[i][1],poly[i][2]
        local xj,yj=poly[j][1],poly[j][2]
        if ((yi>y)~=(yj>y)) and (x<(xj-xi)*(y-yi)/(yj-yi)+xi) then insidePoly=not insidePoly end
        j=i
    end
    return insidePoly
end
local function polyBounds(cid,c,hull)
    if not (c and type(hull)=="table" and #hull>=6) then return end
    local n=math.min(#hull,256)
    local poly,x0,x1,y0,y1={},100,0,100,0
    for i=1,n-1,2 do
        local x,y=worldToMap(cid,c,hull[i],hull[i+1])
        if x and y then
            poly[#poly+1]={x,y}
            x0,x1=math.min(x0,x),math.max(x1,x)
            y0,y1=math.min(y0,y),math.max(y1,y)
        end
    end
    if #poly>=3 and x1>x0 and y1>y0 then return {x0=x0,x1=x1,y0=y0,y1=y1,poly=poly} end
end
local function circleBounds(cid,c,wx,wy,radius)
    if not (c and wx and wy and radius and radius>0) then return end
    local x0,x1,y0,y1=100,0,100,0
    local n=0
    for j=0,15 do
        local a=j*math.pi/8
        local x,y=worldToMap(cid,c,wx+math.cos(a)*radius,wy+math.sin(a)*radius)
        if x and y then
            n=n+1
            x0,x1=math.min(x0,x),math.max(x1,x)
            y0,y1=math.min(y0,y),math.max(y1,y)
        end
    end
    if n>=4 and x1>x0 and y1>y0 then return {x0=x0,x1=x1,y0=y0,y1=y1} end
end
local function rectDistSq(x,y,b)
    local dx=x<b.x0 and (b.x0-x) or (x>b.x1 and (x-b.x1) or 0)
    local dy=y<b.y0 and (b.y0-y) or (y>b.y1 and (y-b.y1) or 0)
    return dx*dx+dy*dy
end
-- The places a goal's mobs or objects are, as Polestar lists them: the
-- list, the one its arrow leads to, their map and frame. For a goal picked
-- from the step's list, from the guide's own step.
local function goalSpots(target,picked)
    if type(target.spots)=="table" then return target.spots,C.number(target.spot),target.map,target.f end
    local e=picked and ps() and ps().Engine
    if not (e and e.GetGuide and e.GetStepIndex and C.number(target.index)) then return end
    local ok,g=pcall(e.GetGuide)
    local fine,idx=pcall(e.GetStepIndex)
    local step=ok and fine and type(g)=="table" and type(g.steps)=="table" and g.steps[idx]
    local goal=type(step)=="table" and type(step.goals)=="table" and step.goals[target.index]
    if type(goal)=="table" and type(goal.spots)=="table" and goal.map==target.map then return goal.spots,nil,goal.map,goal.f end
end
-- The box around the places near the goal: from the one the arrow leads to,
-- each next one near enough to those joins, nearest first, while the whole
-- stays under a span. Camps (places with a radius) join as Polestar joins them
-- into one area: CAMP_GAP yards apart, CAMP_SPAN across. Exact points have no
-- area of their own, so they reach further, without the ones the arrow never
-- picks by itself. Kept until the arrow leads to another place.
local CAMP_GAP,CAMP_SPAN,SPOT_GAP,SPOT_SPAN,SPOT_PAD=90,700,200,1200,25
local spotsBox={}
local function spotArea(cid,gx,gy,target,picked)
    local spots,at,map,f=goalSpots(target,picked)
    local compat=ps() and ps().Compat
    if not (spots and #spots>0 and map and compat and compat.MapToWorld) then return end
    local o=spotsBox
    if o.spots==spots and o.cid==cid and o.at==at and o.gx==gx and o.gy==gy then return o.box end
    local list,seed,bestD={},nil,nil
    for i=1,math.min(#spots,500) do
        local s=spots[i]
        local x,y=C.number(s.x),C.number(s.y)
        local ok,c,wx,wy=pcall(compat.MapToWorld,map,x,y,f)
        local mx,my
        if ok and c and wx and wy then mx,my=worldToMap(cid,c,wx,wy) end
        if mx and my then
            local d=(mx-gx)^2+(my-gy)^2
            local p={c=c,x=wx,y=wy,r=C.number(s.r) or 0,alt=s.alt}
            if i==at then seed,bestD=p,-1
            elseif not bestD or d<bestD then seed,bestD=p,d end
            list[#list+1]=p
        end
    end
    if not seed then return end -- (not known yet: asked again)
    local x0,x1,y0,y1=seed.x-seed.r,seed.x+seed.r,seed.y-seed.r,seed.y+seed.r
    for _,p in ipairs(list) do p.gap=math.huge end
    local camp=seed.r>0
    local reach,span=camp and CAMP_GAP or SPOT_GAP,camp and CAMP_SPAN or SPOT_SPAN
    local last=seed; seed.done=true
    while last do
        local near
        for _,p in ipairs(list) do
            if not p.done and p.c==seed.c and (camp or not p.alt) then
                local gap=math.sqrt((p.x-last.x)^2+(p.y-last.y)^2)-p.r-last.r
                if gap<p.gap then p.gap=gap end
                if p.gap<=reach and (not near or p.gap<near.gap) then near=p end
            end
        end
        last=nil
        if near then
            near.done=true
            local a0,a1=math.min(x0,near.x-near.r),math.max(x1,near.x+near.r)
            local b0,b1=math.min(y0,near.y-near.r),math.max(y1,near.y+near.r)
            if a1-a0<=span and b1-b0<=span then x0,x1,y0,y1=a0,a1,b0,b1 end
            last=near
        end
    end
    local box=polyBounds(cid,seed.c,{x0-SPOT_PAD,y0-SPOT_PAD,x1+SPOT_PAD,y0-SPOT_PAD,x1+SPOT_PAD,y1+SPOT_PAD,x0-SPOT_PAD,y1+SPOT_PAD})
    spotsBox={spots=spots,cid=cid,at=at,gx=gx,gy=gy,box=box}
    return box
end
-- Connected objective region around (gx, gy) on continent cid: frames the
-- whole active spawn area without merging separated camps on the zone map.
local function activeAreaBox(cid,gx,gy,target,useNavAreas)
    if not (cid and gx and gy and target) then return end
    local around=spotArea(cid,gx,gy,target,not useNavAreas)
    local p=ps()
    local boxes={}
    if useNavAreas and p and p.Pins and p.Pins.GetLayer then
        for _,rg in ipairs(p.Pins.GetLayer("nav.areas") or {}) do
            local b=rg.hull and polyBounds(cid,rg.c,rg.hull)
            if not b and C.number(rg.area) and rg.area>0 then b=circleBounds(cid,rg.c,rg.wx,rg.wy,rg.area) end
            if b then boxes[#boxes+1]=b end
        end
    end
    if around then
        -- (the one area drawn round the goal, not the goal's other areas; of
        -- two that overlap there, the one most like the places' own box)
        local best,off
        for _,b in ipairs(boxes) do
            if b.poly and inPoly(gx,gy,b.poly) then
                local d=math.abs(b.x0-around.x0)+math.abs(b.x1-around.x1)+math.abs(b.y0-around.y0)+math.abs(b.y1-around.y1)
                if not off or d<off then best,off=b,d end
            end
        end
        return best or around
    end
    local seed,bestD
    if #boxes>0 then
        for i,b in ipairs(boxes) do
            if b.poly and inPoly(gx,gy,b.poly) then seed=i; break end
            local d=rectDistSq(gx,gy,b)
            if d<=4 and (not bestD or d<bestD) then seed,bestD=i,d end
        end
    end
    if seed then
        local seen={[seed]=true}
        local q={seed}
        local s0=boxes[seed]
        local ux0,ux1,uy0,uy1=s0.x0,s0.x1,s0.y0,s0.y1
        local head=1
        while q[head] do
            local cur=boxes[q[head]]; head=head+1
            for i,b in ipairs(boxes) do
                if not seen[i] and b.x0<=cur.x1+.15 and b.x1>=cur.x0-.15 and b.y0<=cur.y1+.15 and b.y1>=cur.y0-.15 then
                    seen[i]=true
                    q[#q+1]=i
                    ux0,ux1=math.min(ux0,b.x0),math.max(ux1,b.x1)
                    uy0,uy1=math.min(uy0,b.y0),math.max(uy1,b.y1)
                end
            end
        end
        return {x0=ux0,x1=ux1,y0=uy0,y1=uy1}
    end
    if target.hull and target.c then
        local b=polyBounds(cid,target.c,target.hull)
        if b then return b end
    end
    local r=C.number(target.area)
    if r and r>0 then
        local c,wx,wy=target.c,C.number(target.wx),C.number(target.wy)
        local compat=p and p.Compat
        if not (c and wx and wy) and compat and compat.MapToWorld and target.map and target.x and target.y then
            c,wx,wy=compat.MapToWorld(target.map,target.x,target.y,target.f)
        end
        return circleBounds(cid,c,wx,wy,r)
    end
end
function guide:worldMap(playerMap,target)
    local w=self.world
    if not self.worldOn then
        self.worldOn=true
        if C.releaseWorldMap then C.releaseWorldMap() end
        self.map.art:Hide()
        w.art:Show()
        w.snap=true
    elseif not w.art:IsShown() then
        self.map.art:Hide()
        w.art:Show()
    end
    if self.compactMap or not self.dockedMap then
        self.compactMap=false; self.dockedMap=true
        self:layout()
    end
    for _,button in ipairs(self.mapControls) do button:Show() end
    local cid=C.continentOf(playerMap)
    local goalCid=target and C.continentOf(target.map)
    -- (in the air, the continent you fly over)
    local flying=flightNow()
    -- (a flight on the way: you and the flight master, until you're in the air;
    -- on your own continent, wherever the objective is)
    local bx,by,lx,ly
    local crossing,cx,cy
    local boardKey=target and not self.follow and not self.selectedGoal
        and tostring(target.map)..":"..tostring(target.x)..":"..tostring(target.y)
    if boardKey and cid then bx,by,lx,ly=C.routeBoard(w,cid,boardKey) end
    if not self.follow and goalCid and goalCid~=cid and not (flying and cid) and not bx then
        -- (you and the boat, on this side, until you've crossed; a goal picked
        -- from the list, or no way known: the goal itself)
        if boardKey and cid then crossing,cx,cy=C.routeCrossing(w,cid,boardKey) end
        if not crossing then cid=goalCid end
    end
    cid=cid or goalCid
    w:setMap(cid)
    if not cid then
        if self.spotBtn then self.spotBtn:Hide() end
        w:update(); renderOverlays(w,nil)
        self.legend:SetText("World map: not on a continent")
        return
    end
    local px,py=C.playerPosition(cid)
    local gx,gy
    if target and not self.follow then
        gx,gy=pinPosition(cid,target)
        if crossing or not inside(gx,gy) then gx,gy=cx,cy end
    end
    w.playerZone=w:zoneFor(playerMap)
    w.goalZone=target and w:zoneFor(target.map) or nil
    local zones={}
    if w.playerZone then zones[1]=w.playerZone end
    if w.goalZone and w.goalZone~=w.playerZone then zones[#zones+1]=w.goalZone end
    w.extraZones=zones
    local spots=not self.selectedGoal and target and type(target.spots)=="table" and #target.spots>1 and target.spots or nil
    if self.spotBtn then
        local canCycle=spots and ps() and ps().Nav and ps().Nav.NextSpot
        self.spotBtn:SetShown(canCycle and true or false)
        if canCycle then
            local idx=C.number(target.spot) or 1
            self.spotLabel:SetText(string.format("Area %d/%d",math.max(1,math.min(#spots,idx)),#spots))
        end
    end
    local areaBox=(not self.follow) and not crossing and activeAreaBox(cid,gx,gy,target,not self.selectedGoal) or nil
    -- (flying with no objective on this continent: to where you land)
    if flying and not gx and not self.follow then
        gx,gy=C.flightLanding(cid)
        if not inside(gx,gy) then gx,gy=nil,nil end
    end
    if C.routeOverview(w,self.focusRevision or 0,bx,by,lx,ly) then
        -- (the whole trip first; to where you land if the goal isn't on this map)
        if not gx then gx,gy=lx,ly end
        bx=nil
    end
    if bx then gx,gy,areaBox=bx,by,nil end
    local key=tostring(self.focusRevision or 0)..":"..tostring(self.follow)
    local snap=w.aimKey~=key
    w.aimKey=key
    -- (the whole way there in view too: it may go round a lake)
    local way=gx and not self.selectedGoal and C.routeBox(w,cid,px,py,tostring(gx)..":"..tostring(gy),bx~=nil) or nil
    -- (clear of the buttons: a row along the top and the bottom, +/- on the right)
    w.pads=self.pads or {l=22,r=self.indoorBtn and self.indoorBtn:IsShown() and 74 or 46,t=48,b=48}
    w:aim(px,py,gx,gy,not self.follow,snap,areaBox,way)
    w:update()
    renderOverlays(w,cid)
    w.markerState=nil
    w:player()
    self.legend:SetText("")
end
function guide:live(dt)
    local indoors=IsIndoors and IsIndoors() and true or false
    if self.lastIndoors~=nil and indoors~=self.lastIndoors then
        self.lastIndoors=indoors
        if not indoors then self.indoorOverride=nil end
        if self.world then self.world.dirty=true end
        C.refresh()
        return
    end
    if self.indoorOn then return end
    if self.worldOn then self.world:live(dt)
    elseif not C.nativeWorldMapActive() then self.map:live(dt,self.follow) end
end
-- The same map standing alone, for the desktop layout: you and the goal or
-- you alone (follow), the zone, coordinates and the time to get there. Its
-- buttons only show while the mouse is over it.
function C.newGuideMap(parent,w,h,onFollow)
    local m={worldMap=guide.worldMap,worldOn=true,dockedMap=true,compactMap=false,follow=false,
        focusRevision=0,mapControls={},pads={l=26,r=26,t=34,b=34}}
    m.world=C.newWorldCanvas(parent,w,h)
    m.world.snap=true
    local art=m.world.art
    -- (the right button turns the camera, over the map too)
    if art.SetPassThroughButtons and not (InCombatLockdown and InCombatLockdown()) then pcall(art.SetPassThroughButtons,art,"RightButton") end
    local over=CreateFrame("Frame",nil,parent); over:SetAllPoints(art)
    over:SetFrameLevel(art:GetFrameLevel()+10)
    for i,e in ipairs({{"TOPLEFT","TOPRIGHT"},{"BOTTOMLEFT","BOTTOMRIGHT"},{"TOPLEFT","BOTTOMLEFT"},{"TOPRIGHT","BOTTOMRIGHT"}}) do
        local t=over:CreateTexture(nil,"BORDER"); t:SetPoint(e[1]); t:SetPoint(e[2])
        if i<3 then t:SetHeight(2) else t:SetWidth(2) end
        t:SetColorTexture(.02,.02,.03,.9)
    end
    local function text(point,x,y,color)
        local l=C.label(over,14,color); l:SetFont(STANDARD_TEXT_FONT,14,"OUTLINE"); l:SetPoint(point,x,y)
        return l
    end
    m.coords=text("BOTTOMLEFT",8,7,{.85,.9,.94})
    m.eta=text("BOTTOMRIGHT",-8,7,{.6,.95,.68}); m.eta:SetJustifyH("RIGHT")
    C.etaLabel(m.eta,over)
    m.legend=text("CENTER",0,0)
    local controls=CreateFrame("Frame",nil,over); controls:SetAllPoints(over); controls:SetAlpha(0)
    m.controls=controls
    local level=over:GetFrameLevel()+5
    local function button(name,bw,bh,fn)
        local b,bg,l=C.overlayButton(controls,name,bw,bh,level,#name==1 and 20 or 13,fn)
        b:SetFrameStrata(parent:GetFrameStrata()); b:SetFrameLevel(level)
        return b,bg,l
    end
    local function free() m.world.handUntil=nil; m.world.zoomTo=nil end
    -- (again on the lit one: the whole trip once more, and the view back)
    function m:look(follow)
        self.follow=follow and true or false
        self.focusRevision=self.focusRevision+1
        free(); self:refresh()
    end
    m.targetBtn,m.targetBg,m.targetLabel=button("Objective",82,26,function() m:look(false); if onFollow then onFollow(false) end end)
    m.targetBtn:SetPoint("TOPRIGHT",-5,-5)
    m.playerBtn,m.playerBg,m.playerLabel=button("Player",62,26,function() m:look(true); if onFollow then onFollow(true) end end)
    m.playerBtn:SetPoint("TOPRIGHT",-90,-5)
    local plus=button("+",26,26,function() m.world:zoomBy(1.4) end); plus:SetPoint("TOPRIGHT",-5,-35)
    local minus=button("-",26,26,function() m.world:zoomBy(1/1.4) end); minus:SetPoint("TOPRIGHT",-5,-64)
    m.spotBtn,m.spotBg,m.spotLabel=button("Area",92,26,function()
        local p=ps()
        if p and p.Nav and p.Nav.NextSpot then pcall(p.Nav.NextSpot) end
        free(); m:refresh()
    end)
    m.spotBtn:SetPoint("BOTTOM",0,5); m.spotBtn:Hide()
    -- false where there's nothing to show: a dungeon, a place without a map
    function m:refresh()
        local here=C.playerMap()
        local cid=C.continentOf(here)
        if not (cid and C.playerPosition(cid)) then return false end
        local p=ps()
        local nav,e=p and p.Nav,p and p.Engine
        local function ask(fn) local ok,v=pcall(fn or function() end); return ok and type(v)=="table" and v or nil end
        local target=ask(nav and nav.GetTarget) or ask(e and e.GetWaypoint)
        guide.styleMode(self)
        self:worldMap(here,target)
        local x,y=C.playerPosition(here)
        local at=x and y and ("%.1f, %.1f"):format(x,y) or ""
        if at~=self.at then self.at=at; self.coords:SetText(at) end
        return true
    end
    function m:setSize(nw,nh)
        if self.world.w==nw and self.world.h==nh then return end
        self.world:setSize(nw,nh); free()
    end
    -- How solid it is, 0 to 1. Faded, the canvas draws one picture where it
    -- can (canvas.single); the text stays easier to read than the map.
    function m:fade(a)
        art:SetAlpha(a); over:SetAlpha(math.sqrt(a))
        local w,single=self.world,a<1
        if (w.single or false)~=single then
            w.single=single; w.dirty=true
            if w.drawn then w:paint() end
        end
    end
    function m:live(dt)
        self.world:live(dt)
        local want=(self.keepControls or over:IsMouseOver()) and 1 or 0
        local now=controls:GetAlpha()
        if now~=want then
            local n=now+(want-now)*math.min(1,dt*10)
            controls:SetAlpha(math.abs(want-n)<.03 and want or n)
        end
    end
    return m
end
C.guidePage=guide
C.register("guide","Guide",guide)

