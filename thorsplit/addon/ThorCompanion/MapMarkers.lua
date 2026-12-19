-- Read coordinates that the client/addons actually publish. Native minimap
-- tracking blips (e.g. a currently spawned herb) are not exposed as positions.
local _, C = ...
local function read(fn,...)
    if type(fn)~="function" then return end
    local ok,a,b,c=pcall(fn,...)
    if ok and C.readable(a) then return a,b,c end
end
local function rows(x) return type(x)=="table" and C.readable(x) and x or {} end
local function coords(x,y)
    x,y=C.number(x),C.number(y)
    if x and y and x>=0 and x<=1 and y>=0 and y<=1 then return x*100,y*100 end
end
local function pos(v)
    if not v or not C.readable(v) then return end
    if v.GetXY then return coords(read(v.GetXY,v)) end
    return coords(v.x,v.y)
end
-- Move a 0..1 position on one zone map onto another zone map of the same
-- continent with the client's own C_Map conversion (no addon library).
-- Returns 0..100 coordinates, or nothing if the point is off that map.
local function vec(x,y)
    if CreateVector2D then return CreateVector2D(x,y) end
    return {x=x,y=y,GetXY=function(v) return v.x,v.y end}
end
local function remap(from,x,y,to)
    local M=C_Map
    from,to,x,y=C.number(from),C.number(to),C.number(x),C.number(y)
    if not (M and M.GetWorldPosFromMapPos and M.GetMapPosFromWorldPos and from and to and x and y) then return end
    local continent,world=read(M.GetWorldPosFromMapPos,from,vec(x,y))
    if not C.number(continent) or not world then return end
    local _,point=read(M.GetMapPosFromWorldPos,continent,world,to)
    return pos(point)
end
-- Read active tracking spells, never enable tracking on the player's behalf.
-- Both modern structured and older tuple APIs are supported.
local function tracking()
    local active={}
    local count=C_Minimap and C_Minimap.GetNumTrackingTypes or GetNumTrackingTypes
    local info=C_Minimap and C_Minimap.GetTrackingInfo or GetTrackingInfo
    if type(info)~="function" then return active end
    local n=math.min(C.number(read(count)) or 0,128)
    local herb=C.text(read(C_Spell and C_Spell.GetSpellName or GetSpellInfo,2383),"Find Herbs")
    local ore=C.text(read(C_Spell and C_Spell.GetSpellName or GetSpellInfo,2580),"Find Minerals")
    local fish=C.text(read(C_Spell and C_Spell.GetSpellName or GetSpellInfo,43308),"Find Fish")
    for i=1,n do
        local ok,a,_,on,_,_,spell=pcall(info,i)
        if ok and C.readable(a) then
            local name=a
            if type(a)=="table" then name,on,spell=a.name,a.active,a.spellID end
            if C.readable(on) and (on==true or on==1) then
                name=C.text(name)
                spell=C.number(spell)
                if spell==2383 or name==herb or name=="Find Herbs" then active[182]=true end
                if spell==2580 or name==ore or name=="Find Minerals" then active[186]=true end
                if spell==43308 or name==fish or name=="Find Fish" then active[356]=true end
            end
        end
    end
    return active
end
local function nativePins(id)
    local out={}
    local function add(x,y,data)
        if not (x and y) or #out>=256 then return end
        data.map,data.x,data.y=id,x,y
        out[#out+1]=data
    end
    local point=read(C_Map and C_Map.GetUserWaypoint)
    if point and C.number(point.uiMapID)==id then
        local x,y=pos(point.position)
        add(x,y,{atlas="Waypoint-MapPin-Tracked",texture="Interface/Minimap/Ping/ping5",color={1,1,1,1},size=22})
    end
    local count=math.min(40,C.number(read(GetNumGroupMembers)) or 0)
    local raid=count>0 and read(IsInRaid)
    for i=1,raid and count or count-1 do
        local unit=(raid and "raid" or "party")..i
        if read(UnitExists,unit) and not read(UnitIsUnit,unit,"player") then
            local x,y=pos(read(C_Map and C_Map.GetPlayerMapPosition,id,unit))
            local _,class=read(UnitClass,unit)
            local c=RAID_CLASS_COLORS and RAID_CLASS_COLORS[C.text(class)]
            add(x,y,{atlas="WhiteCircle-RaidBlips",texture="Interface/Minimap/Ping/ping5",
                color=c and {c.r,c.g,c.b,1} or {.5,.8,1,1},size=12})
        end
    end
    local offered={}
    local Q=C_QuestLog
    if Q then
        for _,q in ipairs(rows(read(Q.GetQuestsOnMap,id))) do
            local x,y=coords(q.x,q.y)
            local qid=C.number(q.questID)
            local ready=qid and read(Q.ReadyForTurnIn,qid)
            local start=C.readable(q.isQuestStart) and q.isQuestStart
            -- Native quest markers supplement Polestar, with duplicate
            -- quest IDs removed by the shared painter.
            if x and y and qid then offered[qid]=true end
            add(x,y,{questID=qid,atlas=start and "QuestNormal" or ready and "UI-QuestIcon-TurnIn-Normal" or "Quest-In-Progress-Icon-yellow",
                texture="Interface/GossipFrame/"..(start and "AvailableQuestIcon" or ready and "ActiveQuestIcon" or "IncompleteQuestIcon"),
                color={1,1,1,1},size=14})
        end
    end
    local floor=Enum and Enum.QuestLineFloorLocation and Enum.QuestLineFloorLocation.Same or 2
    for _,q in ipairs(rows(read(C_QuestLine and C_QuestLine.GetAvailableQuestLines,id))) do
        local qid=C.number(q.questID)
        if qid and not offered[qid] and not q.isHidden and not q.inProgress
            and (q.floorLocation==nil or q.floorLocation==floor) then
            local x,y=coords(q.x,q.y)
            add(x,y,{questID=qid,atlas="QuestNormal",texture="Interface/GossipFrame/AvailableQuestIcon",
                color={1,1,1,1},size=16})
            if x and y then offered[qid]=true end
        end
    end
    local A=C_AreaPoiInfo
    if A then
        for _,pid in ipairs(rows(read(A.GetAreaPOIForMap,id))) do
            local p=read(A.GetAreaPOIInfo,id,pid)
            if p then
                local x,y=pos(p.position)
                local texture,uv
                local index=C.number(p.textureIndex)
                if index and GetPOITextureCoords then
                    local a,b,c,d
                    local ok
                    ok,a,b,c,d=pcall(GetPOITextureCoords,index)
                    if ok and C.number(a) and C.number(b) and C.number(c) and C.number(d) then
                        texture,uv="Interface/Minimap/POIIcons",{a,b,c,d}
                    end
                end
                add(x,y,{atlas=C.text(p.atlasName),texture=texture,uv=uv,color={1,1,1,1},size=15})
            end
        end
    end
    local V=C_VignetteInfo
    if V then
        for _,guid in ipairs(rows(read(V.GetVignettes))) do
            local v=read(V.GetVignetteInfo,guid)
            local x,y=pos(read(V.GetVignettePosition,guid,id))
            if v then add(x,y,{atlas=C.text(v.atlasName),color={1,.8,.2,1},size=16}) end
        end
    end
    return out
end

-- Read saved pins from the separately installed OpenMap. It stores
-- normalized zone coordinates, unlike Polestar's percentages.
local function openMapPins(id,out)
    local om=_G.OpenMap
    local mod=om and read(om.GetModule,om,"worldmap")
    local db=mod and mod.db
    if not db or db.pinsHidden or not db.pins then return end
    local colors={{1,1,1,1},{1,.38,.32,1},{.5,.95,.4,1},{.45,.72,1,1},{.82,.55,1,1}}
    for _,pin in ipairs(rows(db.pins.list)) do
        if #out>=512 then break end
        local zone=C.number(pin.map)
        local x,y=coords(pin.x,pin.y)
        if zone and x and y then
            if zone~=id then x,y=remap(zone,pin.x,pin.y,id) end
            if x and y then
                out[#out+1]={map=id,x=x,y=y,atlas="Waypoint-MapPin-Untracked",
                    texture="Interface/Minimap/Ping/ping5",color=colors[C.number(pin.color)] or colors[1],size=18}
            end
        end
    end
end

-- Some third-party map addons register icons with HereBeDragons. Its
-- current library keeps registrations in these tables. Feature detect the
-- optional bridge; do not move icons, run callbacks or hook the library.
local function addonPins(id,out,compact)
    local lib=LibStub and LibStub.GetLibrary
    local h=read(lib,LibStub,"HereBeDragons-2.0",true)
    local seen,visited,scanned={},0,{}
    local function image(f)
        local function art(t)
            if not t or not C.readable(t) or type(t)~="table" then return end
            local file=read(t.GetTexture,t)
            local atlas=C.text(read(t.GetAtlas,t))
            if atlas~="" or type(file)=="number" or type(file)=="string" then
                local uv
                if atlas=="" and t.GetTexCoord then
                    local ok,a,b,c,d,e,g,i,j=pcall(t.GetTexCoord,t)
                    if ok and C.number(a) and C.number(b) and C.number(c) and C.number(d) then
                        if C.number(e) and C.number(g) and C.number(i) and C.number(j) then
                            uv={math.min(a,c,e,i),math.max(a,c,e,i),math.min(b,d,g,j),math.max(b,d,g,j)}
                        else uv={a,b,c,d} end
                    end
                end
                return file,atlas,uv
            end
        end
        local file,atlas,uv=art(f)
        if file or atlas then return file,atlas,uv end
        for _,field in ipairs({"icon","Icon","texture","Texture"}) do
            file,atlas,uv=art(f[field])
            if file or atlas then return file,atlas,uv end
        end
        file,atlas,uv=art(read(f.GetNormalTexture,f))
        if file or atlas then return file,atlas,uv end
        if f.GetRegions then
            for _,r in ipairs({f:GetRegions()}) do
                if r.GetTexture and (not r.IsShown or read(r.IsShown,r)) then
                    file,atlas,uv=art(r)
                    if file or atlas then return file,atlas,uv end
                end
            end
        end
    end
    local function location(f,d)
        -- Questie records percentages on the icon. The library stores yards.
        local zone=C.number(d.uiMapID)
        local x,y=C.number(f.x),C.number(f.y)
        if zone and zone==C.number(f.UiMapID) and x and y then
            if zone==id then return coords(x/100,y/100) end
            local rx,ry=remap(zone,x/100,y/100,id)
            if rx then return rx,ry end
        end
        local dx,dy,instance=C.number(d.x),C.number(d.y),C.number(d.instanceID)
        if h and dx and dy and instance then
            local convert=h.GetZoneCoordinatesFromWorldInstance or h.GetZoneCoordinatesFromWorld
            return coords(read(convert,h,dx,dy,instance,id))
        end
    end
    local function scan(p,questie)
        if type(p)~="table" or scanned[p] then return end
        if questie and Questie and Questie.db and Questie.db.profile and Questie.db.profile.enabled==false then return end
        scanned[p]=true
        local reg
        if compact then
            reg=p.activeMinimapPins or p.minimapPins
        else
            reg=p.worldmapPins
            if not reg and p.EnumerateRegisteredWorldMapIcons then
                local _,list=read(p.EnumerateRegisteredWorldMapIcons)
                reg=list
            end
        end
        for f,d in pairs(rows(reg)) do
            visited=visited+1
            if visited>10000 or #out>=512 then return end
            if type(f)=="table" and type(d)=="table" and not read(f.IsForbidden,f) and f.type~="line" then
                local x,y=location(f,d)
                if x and y then
                    local file,atlas,uv=image(f)
                    if file or atlas then
                        local key=string.format("%.3f:%.3f:%s:%s",x,y,tostring(file),atlas or "")
                        if not seen[key] then
                            seen[key]=true
                            out[#out+1]={map=id,x=x,y=y,texture=file,atlas=atlas,uv=uv,color={1,1,1,1},size=14}
                        end
                    end
                end
            end
        end
    end
    local modules=type(QuestieLoader)=="table" and rawget(QuestieLoader,"_modules")
    if type(modules)=="table" then pcall(scan,rawget(modules,"HBDPins"),true) end
    for _,name in ipairs({"HereBeDragonsQuestie-Pins-2.0","HereBeDragons-Pins-2.0","HereBeDragons-Pins-ZGV"}) do
        pcall(scan,read(lib,LibStub,name,true),name:find("Questie",1,true))
    end
    if LibStub and LibStub.IterateLibraries then
        for name,p in LibStub:IterateLibraries() do
            if type(name)=="string" and name:match("^HereBeDragons.*%-Pins%-2%.0$") then
                pcall(scan,p,name:find("Questie",1,true))
            end
        end
    end
end

-- Polestar's gathering guide renders known spawn locations using its own
-- node index rather than Pins.SetLayer. Ask that index for the zone polygon
-- and keep the result cached; no copied database, decoding or live scanning.
local function gatheringPins(m,id)
    local p=_G.Polestar
    local n=p and p.Nodes
    local compat=p and p.Compat
    if not (n and compat and n.Selected and n.Kinds and n.SpawnsIn and compat.MapToWorld and compat.WorldToMap) then return {} end
    if read(p.Get,"nav.gatherNodes")==false then return {} end
    if read(p.Get,m.compact and "nav.minimapPins" or "nav.worldPins")==false then return {} end
    local selected=rows(read(n.Selected))
    local kinds=rows(read(n.Kinds))
    local tracked=tracking()
    local key={}
    for i,k in ipairs(selected) do
        if i>32 then break end
        local kind=C.number(k) and k>0 and kinds[k]
        if kind and tracked[kind.line] then key[#key+1]=k end
    end
    table.sort(key)
    local stamp=id..":"..table.concat(key,",")
    local now=C.number(read(GetTime)) or 0
    if m.nodeStamp==stamp and now<(m.nodeNext or 0) then return m.nodePins or {} end
    m.nodeStamp,m.nodeNext,m.nodePins=stamp,now+3,{}
    if #key==0 then return m.nodePins end
    local c,x1,y1=read(compat.MapToWorld,id,0,0)
    local c2,x2,y2=read(compat.MapToWorld,id,100,100)
    x1,y1,x2,y2=C.number(x1),C.number(y1),C.number(x2),C.number(y2)
    if not (C.number(c) and C.number(c2) and c==c2 and x1 and y1 and x2 and y2 and x1~=x2 and y1~=y2) then return m.nodePins end
    -- Avoid huge continent scans: this dashboard uses local zone maps.
    if math.abs(x1-x2)>30000 or math.abs(y1-y2)>30000 then return m.nodePins end
    local polygon={c=c,pts={x1,y1,x1,y2,x2,y2,x2,y1}}
    local seen={}
    for _,k in ipairs(key) do
        local kind=kinds[k]
        if kind and C.text(kind.name)~="" then
            local points=read(n.SpawnsIn,{line=kind.line,kinds={kind.name}},polygon)
            if type(points)=="table" and type(points.x)=="table" and type(points.y)=="table" then
                local icon=kind.icon and (read(compat.ItemIcon,kind.icon) or read(C_Item and C_Item.GetItemIconByID,kind.icon))
                local count=math.min(C.number(points.n) or 0,2000)
                for i=1,count do
                    local wx,wy=C.number(points.x[i]),C.number(points.y[i])
                    if wx and wy then
                        local x,y=read(compat.WorldToMap,c,wx,wy,id)
                        x,y=C.number(x),C.number(y)
                        local hash=string.format("%.1f:%.1f",wx,wy)
                        if x and y and x>=0 and x<=100 and y>=0 and y<=100 and not seen[hash] then
                            seen[hash]=true
                            m.nodePins[#m.nodePins+1]={map=id,x=x,y=y,texture=icon,color=icon and {1,1,1,1} or kind.color,size=11}
                            if #m.nodePins>=2000 then return m.nodePins end
                        end
                    end
                end
            end
        end
    end
    return m.nodePins
end
function C.mapExtraPins(m,id,viewportOnly)
    if viewportOnly and m.extraMapId==id then return m.nativePins or {},m.gatherPins or {} end
    m.extraMapId=id
    -- Failure of one optional integration must never hide the dashboard.
    m.nativePins=read(nativePins,id) or {}
    pcall(openMapPins,id,m.nativePins)
    pcall(addonPins,id,m.nativePins,m.compact)
    m.gatherPins=read(gatheringPins,m,id) or {}
    return m.nativePins,m.gatherPins
end
