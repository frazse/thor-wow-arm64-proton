-- Optional native Home minimap. Prefer the whole ordinary cluster, then
-- try the ordinary map renderer alone if the cluster cannot be moved.
local _, C = ...
local holder,preview,tap,state,failure,box
local slots={}
local activeSlotName="home"
local guideWanted=false
local retryTicks,retries,styleBlocked
local MAX_RETRIES=2
local function combat() return InCombatLockdown and InCombatLockdown() end
local function safe(f)
    local t=type(f)
    return (t=="table" or t=="userdata") and not (f.IsForbidden and f:IsForbidden()) and not (f.IsProtected and f:IsProtected())
end
local function ordinaryTree(f)
    local queue={f}
    local i=1
    while queue[i] do
        if i>4096 then return false,"too many descendants" end
        if not safe(queue[i]) then
            local name=queue[i].GetName and queue[i]:GetName()
            return false,"protected/forbidden "..(name or "unnamed frame")
        end
        local n=queue[i]
        if n.GetChildren then
            local children={n:GetChildren()}
            for _,child in ipairs(children) do queue[#queue+1]=child end
        end
        i=i+1
    end
    return true
end
local function nativeMode(mode) return mode=="native" or mode=="fit" or mode=="plain" end
local function childOf(f,parent)
    for i=1,32 do
        if f==parent then return true end
        local t=type(f)
        if (t~="table" and t~="userdata") or not f.GetParent then return false end
        f=f:GetParent()
    end
    return false
end
-- Rectangular view needs an opaque mask, not simply a resized circular
-- renderer. Both are stock client textures.
local SQUARE_MASK="Interface\\BUTTONS\\WHITE8X8"
local ROUND_MASK="Interface\\CharacterFrame\\TempPortraitAlphaMask"
local maskHistory=setmetatable({},{__mode="k"})
local watchedMasks=setmetatable({},{__mode="k"})
local decorationIDs={}
local decorationPaths={
    "Interface\\Minimap\\UI-Minimap-Border",
    "Interface\\Minimap\\UI-Minimap-Background",
    "Interface\\Minimap\\CompassRing",
}
local function readMask(m)
    if m.GetMaskTexture then
        local ok,asset=pcall(m.GetMaskTexture,m)
        if ok and C.readable(asset) and asset~=nil then return asset end
    end
end
local function originalMask(m)
    local current=readMask(m)
    if current then return current end
    if maskHistory[m] then return maskHistory[m] end
    -- Most clients have no mask getter: restore the client's round mask.
    return ROUND_MASK
end
local function watchMask(m)
    if not m or not m.SetMaskTexture or not hooksecurefunc or watchedMasks[m] then return end
    local ok=pcall(hooksecurefunc,m,"SetMaskTexture",function(self,asset)
        local app=state and state.appearance
        if app and app.map==self and app.applying then return end
        if C.readable(asset) and asset~=nil then
            maskHistory[self]=asset
            if app and app.map==self then
                app.original=asset; app.dirty=true
            end
        end
    end)
    if ok then watchedMasks[m]=true end
end
-- Pin and route addons (HereBeDragons, Polestar, LibDBIcon) ask the
-- global GetMinimapShape() how far out they may draw: round by default,
-- so they stop at a circle. While the square mask is on, it answers
-- "SQUARE"; on undock the earlier function (or none) comes back.
local shapeSaved,oldShape
local function squareShape(on)
    if on and not shapeSaved then
        shapeSaved,oldShape=true,rawget(_G,"GetMinimapShape")
        _G.GetMinimapShape=function() return "SQUARE" end
    elseif not on and shapeSaved then
        _G.GetMinimapShape=oldShape
        shapeSaved,oldShape=nil,nil
    end
end
local function setMask(app,asset)
    if not safe(app.map) or not app.map.SetMaskTexture then return false end
    app.applying=true
    local ok=pcall(app.map.SetMaskTexture,app.map,asset)
    app.applying=false
    return ok
end
local function suppressDecoration(app,r)
    if not r or not safe(r) or not childOf(r,state.f) or not r.GetAlpha or not r.SetAlpha then return end
    -- Never suppress a frame that owns the actual renderer, even if an
    -- addon has reused one of the familiar border names for a container.
    if r==state.f or childOf(_G.Minimap,r) then return end
    local alpha=C.number(r:GetAlpha())
    if not alpha then return end
    if app.art[r]==nil or alpha~=0 then app.art[r]=alpha end
    if alpha~=0 then pcall(r.SetAlpha,r,0) end
end
-- The hatched rings the round minimap draws round quest, task and dig
-- areas at its edge: inside a square view they cut through the map, so
-- they're off while it's square (and back as they were after).
local RINGS={"QuestBlobRing","TaskBlobRing","ArchBlobRing"}
local function blobRings(m,on)
    for _,n in ipairs(RINGS) do
        local sc,al=m["Set"..n.."Scalar"],m["Set"..n.."Alpha"]
        if sc then pcall(sc,m,on and 1 or 0) end
        if al then pcall(al,m,on and 1 or 0) end
    end
end
-- The renderer always draws a square piece of the world, so a wide frame
-- stretches it: buildings skew as the map turns and marks miss their spot.
-- WideMask keeps only the middle band of a square renderer as wide as the
-- box. It fits one box shape only; elsewhere, or if the file isn't loaded
-- yet (new files need a game restart), the map is stretched as before.
local WIDE_MASK="Interface\\AddOns\\ThorCompanion\\Media\\MinimapWide.tga"
local WIDE_BAND=143/256 -- the box (256 x 143)
local wideLoaded
local function wideFits()
    if wideLoaded==nil then
        local probe=holder:CreateTexture(nil,"ARTWORK"); probe:Hide()
        local ok,loaded=pcall(probe.SetTexture,probe,WIDE_MASK)
        wideLoaded=ok and loaded==true
        probe:SetTexture(nil)
    end
    local w,h=holder:GetWidth(),holder:GetHeight()
    return wideLoaded and w>0 and math.abs(h/w-WIDE_BAND)<.01
end
local function refreshAppearance()
    if not state or not state.rectangle or combat() or not holder:IsVisible() then return end
    local m=_G.Minimap
    if not safe(m) or not childOf(m,state.f) then return end
    local app=state.appearance
    if not app then
        watchMask(m)
        app={map=m,original=originalMask(m),art={},dirty=true}
        state.appearance=app
    end
    if app.dirty then
        app.wide=wideFits() and setMask(app,WIDE_MASK)
        app.maskApplied=app.wide or setMask(app,SQUARE_MASK)
        squareShape(app.maskApplied)
        if app.maskApplied then blobRings(m,false); app.rings=true end
        app.masked=app.masked or app.maskApplied
        app.dirty=false
    end
    local cluster,backdrop=_G.MinimapCluster,_G.MinimapBackdrop
    -- Only known decorative regions, never the map/backdrop containers,
    -- native tracking pins, quest blobs or addon marker textures.
    for _,name in ipairs({"MinimapCompassTexture","MinimapCompassTextureUnderlay","MinimapBorder","MinimapBorderTop"}) do
        suppressDecoration(app,_G[name])
    end
    for _,parent in pairs({m,backdrop,cluster,cluster and cluster.MinimapContainer}) do
        if parent and childOf(parent,state.f) and parent.GetRegions then
            for _,r in ipairs({parent:GetRegions()}) do
                local file=r.GetTexture and r:GetTexture()
                if C.readable(file) and file~=nil and decorationIDs[file] then suppressDecoration(app,r) end
            end
        end
    end

end
-- The day/night badge and the game's small bar (zone, clock, calendar)
-- would sit under Home's own zone text. Kept reversible and independent of
-- the mask/style modes. So is the tracking button, too small for a finger.
local function addBadge(list,seen,f)
    if safe(f) and not seen[f] then seen[f]=true; list[#list+1]=f end
end
local function badges()
    local cluster,m,backdrop=_G.MinimapCluster,_G.Minimap,_G.MinimapBackdrop
    local list,seen={},{}
    for _,k in ipairs({"DielFrame","BorderTop","ZoneTextButton"}) do
        addBadge(list,seen,cluster and cluster[k])
    end
    addBadge(list,seen,_G.TimeManagerClockButton)
    addBadge(list,seen,_G.GameTimeFrame)
    if activeSlotName=="guide" then
        for _,k in ipairs({"Tracking","TrackingFrame","ZoomIn","ZoomOut","InstanceDifficulty"}) do
            local obj=cluster and cluster[k]
            addBadge(list,seen,obj)
            if type(obj)=="table" and obj.Button then addBadge(list,seen,obj.Button) end
            if cluster and type(cluster.MinimapContainer)=="table" then
                local cobj=cluster.MinimapContainer[k]
                addBadge(list,seen,cobj)
                if type(cobj)=="table" and cobj.Button then addBadge(list,seen,cobj.Button) end
            end
        end
        for _,k in ipairs({"ZoomIn","ZoomOut","Tracking"}) do
            addBadge(list,seen,m and m[k])
            addBadge(list,seen,backdrop and backdrop[k])
        end
        for _,g in ipairs({
            "MiniMapTracking","MiniMapTrackingFrame","MiniMapTrackingButton","MiniMapTrackingIcon",
            "MiniMapWorldMapButton","MinimapZoomIn","MinimapZoomOut",
            "MiniMapMailFrame","MiniMapBattlefieldFrame","QueueStatusMinimapButton",
            "AddonCompartmentFrame","ExpansionLandingPageMinimapButton","GarrisonLandingPageMinimapButton",
            "MiniMapInstanceDifficulty","GuildInstanceDifficulty","MiniMapChallengeMode",
            "MinimapCompassTexture","MinimapBorder","MinimapBorderTop","MinimapNorthTag",
        }) do
            addBadge(list,seen,_G[g])
        end
    end
    return list
end
local function suppressBadgeObj(f,disableMouse)
    if not (safe(f) and f.GetAlpha and f.SetAlpha) then return end
    local alpha=C.number(f:GetAlpha())
    if alpha then
        state.badges=state.badges or {}
        if state.badges[f]==nil or alpha~=0 then state.badges[f]=alpha end
        if alpha~=0 then pcall(f.SetAlpha,f,0) end
    end
    if disableMouse and f.IsMouseEnabled and f.EnableMouse then
        local ok,en=pcall(f.IsMouseEnabled,f)
        if ok and en then
            state.badgeMouse=state.badgeMouse or {}
            if state.badgeMouse[f]==nil then state.badgeMouse[f]=true end
            pcall(f.EnableMouse,f,false)
        end
    end
end
local function isCoordRegion(r)
    if not (safe(r) and r.GetText) then return false end
    local ok,t=pcall(r.GetText,r)
    return ok and type(t)=="string" and t:match("^%s*%(?%s*%d+%.%d+%s*,%s*%d+%.%d+%s*%)?%s*$")~=nil
end
local function scanCoordRegions(f)
    if not (safe(f) and f.GetRegions) then return end
    for _,r in ipairs({f:GetRegions()}) do
        if isCoordRegion(r) then suppressBadgeObj(r,false) end
    end
end
local function suppressBadges()
    if not state or not holder:IsVisible() or combat() then return end
    local cluster,m=_G.MinimapCluster,_G.Minimap
    local tracking=cluster and cluster.Tracking
    local guideMode=activeSlotName=="guide"
    if not guideMode and activeSlotName=="home" and type(tracking)=="table" then
        -- (not only unseen: a tap there would still open its menu)
        for _,f in ipairs({tracking,tracking.Button or nil}) do
            if safe(f) and childOf(f,state.f) then suppressBadgeObj(f,true) end
        end
    end
    for _,f in ipairs(badges()) do
        if safe(f) and f.GetAlpha and childOf(f,state.f)
            and (guideMode or (not childOf(m,f) and not (tracking and childOf(tracking,f)))) then
            suppressBadgeObj(f,guideMode)
        end
    end
    if guideMode then
        local ldb=_G.LibStub and _G.LibStub("LibDBIcon-1.0",true)
        if type(ldb)=="table" and type(ldb.objects)=="table" then
            for _,btn in pairs(ldb.objects) do
                if safe(btn) and childOf(btn,state.f) then suppressBadgeObj(btn,true) end
            end
        end
        for _,container in ipairs({m or false,_G.MinimapBackdrop or false,cluster or false,(cluster and cluster.MinimapContainer) or false}) do
            if safe(container) and childOf(container,state.f) then
                scanCoordRegions(container)
                if container.GetChildren then
                    for _,child in ipairs({container:GetChildren()}) do
                        if safe(child) and child~=state.f and child~=m and not childOf(m,child) then
                            local cname=child.GetName and child:GetName() or ""
                            local isPin=(type(child.pinTemplate)=="string") or
                                (type(cname)=="string" and (cname:match("^Questie") or cname:match("^HBD") or cname:match("^HereBeDragons")))
                            if not isPin and type(cname)=="string" and (
                                cname:match("^LibDBIcon") or cname:match("Tracking")
                                or cname:match("MinimapButton") or cname:match("MiniMapButton")
                                or cname:match("MinimapIcon") or cname:match("Coord")
                            ) then
                                suppressBadgeObj(child,true)
                            elseif not isPin then
                                scanCoordRegions(child)
                            end
                        end
                    end
                end
            end
        end
    end
end
local function restoreBadges(old)
    for f,alpha in pairs(old.badges or {}) do
        if safe(f) then pcall(f.SetAlpha,f,alpha) end
    end
    for f in pairs(old.badgeMouse or {}) do
        if safe(f) and f.EnableMouse then pcall(f.EnableMouse,f,true) end
    end
    old.badges=nil
    old.badgeMouse=nil
end
local function restoreAppearance(old)
    local app=old.appearance
    squareShape(false)
    if not app then return true end
    -- Mask restore can be rejected by the client; don't strand the
    -- renderer in the dock because restoration of a cosmetic failed.
    if app.masked and not setMask(app,app.original) then
        styleBlocked="mask restore rejected"
    end
    if app.rings and safe(app.map) then blobRings(app.map,true) end
    for r,alpha in pairs(app.art) do
        if safe(r) then pcall(r.SetAlpha,r,alpha) end
    end
    old.appearance=nil
    return true
end
local function slotPreview(s)
    if not s then return nil end
    return type(s.preview)=="function" and s.preview() or s.preview
end
local function presentation(active)
    for name,s in pairs(slots) do
        local on=active and name==activeSlotName
        if s.holder then s.holder:SetShown(on) end
        local p=slotPreview(s)
        if p and p.SetShown then p:SetShown(not on) end
        if s.tap and s.tap.SetShown then s.tap:SetShown(not on) end
    end
end
local decorationsResolved=false
function C.createMinimapDock(parent,art,button,slotName)
    local name=slotName or "home"
    local h=CreateFrame("Frame",nil,parent)
    h:SetSize(math.max(1,parent:GetWidth()-(name=="guide" and 4 or 36)),math.max(1,parent:GetHeight()-(name=="guide" and 4 or 8)))
    h:SetPoint("CENTER",parent,"CENTER",name=="guide" and 0 or -14,0)
    h:SetFrameLevel(parent:GetFrameLevel()+1)
    -- Resolve stock file names to actual texture IDs on this client.
    if not decorationsResolved then
        decorationsResolved=true
        pcall(function()
            local probe=h:CreateTexture(nil,"ARTWORK")
            probe:Hide()
            for _,path in ipairs(decorationPaths) do
                decorationIDs[path]=true
                if pcall(probe.SetTexture,probe,path) then
                    local file=probe:GetTexture()
                    if C.readable(file) and file~=nil then decorationIDs[file]=true end
                end
            end
            probe:SetTexture(nil)
        end)
    end
    h:Hide()
    slots[name]={box=parent,preview=art,tap=button,holder=h}
    if name=="home" or not holder then
        preview,tap,box,holder=art,button,parent,h
    end
end
-- Rectangular native mode uses the whole Home map box; the old
-- aspect-preserving mode keeps its separate zoom lane as a fallback.
local function layoutHolder(rectangle)
    if not (holder and box) then return end
    if activeSlotName=="guide" then
        holder:SetSize(math.max(1,box:GetWidth()-4),math.max(1,box:GetHeight()-4))
        holder:ClearAllPoints()
        holder:SetPoint("CENTER",box,"CENTER",0,0)
    else
        holder:SetSize(box:GetWidth()-(rectangle and 8 or 36),box:GetHeight()-8)
        holder:ClearAllPoints()
        holder:SetPoint("CENTER",box,"CENTER",rectangle and 0 or -14,0)
    end
    if holder.SetClipsChildren then pcall(holder.SetClipsChildren,holder,rectangle) end
end
local function restoreRenderer(old)
    local map=old.renderer
    if not map then return true end
    if not safe(map.f) then return false end
    local ok=pcall(function()
        map.f:SetSize(map.w,map.h)
        if map.hit and map.f.SetHitRectInsets then map.f:SetHitRectInsets(unpack(map.hit)) end
        map.f:ClearAllPoints()
        for _,p in ipairs(map.points) do map.f:SetPoint(unpack(p)) end
    end)
    if ok then old.renderer=nil end
    return ok
end
local function restore()
    if not state then return true end
    if combat() or not safe(state.f) then return false end
    local old=state
    restoreBadges(old)
    if not restoreAppearance(old) or not restoreRenderer(old) then return false end
    local ok=pcall(function()
        local f=old.f
        f:SetParent(old.parent)
        if old.clamped and f.SetClampedToScreen then f:SetClampedToScreen(true) end
        f:SetScale(old.scale)
        f:ClearAllPoints()
        for _,p in ipairs(old.points) do f:SetPoint(unpack(p)) end
        f:SetFrameStrata(old.strata)
        f:SetFrameLevel(old.level)
        local alpha=old.fade and old.fade.externalAlpha or old.alpha
        if alpha~=nil then f:SetAlpha(alpha) end
        if old.fade and old.fade.forcedShown and alpha==0 and safe(_G.Minimap) then
            _G.Minimap:Hide()
        end
        f:SetShown(old.shown)
    end)
    if ok then state=nil; presentation(false) end
    return ok
end
function C.nativeMinimapActive() return state~=nil end
function C.minimapDockStatus()
    if state then
        local shape=state.rectangle and (state.rectW and string.format("rectangle %.0fx%.0f",state.rectW,state.rectH) or "rectangle pending") or "aspect fit"
        local mask=state.appearance and (state.appearance.maskApplied and "; square mask" or "; mask not applied") or ""
        if C.db.minimapMode=="plain" then mask="; plain" end
        if styleBlocked then mask=mask.."; style skipped: "..styleBlocked end
        return "Native minimap docked ("..state.name.."; "..shape..mask..")."
    end
    if failure then return failure end
    if C.db and nativeMode(C.db.minimapMode) then return "Native minimap requested; waiting for canvas or combat to end." end
    return "Custom map active."
end
function C.setMinimapMode(mode)
    if combat() then return false,"Leave combat to change the minimap layout." end
    if mode~="custom" and not nativeMode(mode) then return false,"Use minimap native, plain, fit, custom or status." end
    if state and (mode=="custom" or C.db.minimapMode~=mode or (mode=="native" and not state.rectangle)) and not restore() then return false,"Native minimap restore deferred." end
    C.db.minimapMode=mode
    failure,retryTicks,retries,styleBlocked=nil,nil,0,nil
    return true
end
-- Frame sizes alone are misleading: the native cluster can have a small
-- layout rectangle while its independently scaled Minimap, header, clock
-- and coordinate text extend beyond it. Measure the visible footprint in
-- the docked root's own units, preserving the original child layout.
local function localBounds(f)
    local fs=C.number(f:GetEffectiveScale())
    local fx,fy
    if f.GetCenter then fx,fy=f:GetCenter() end
    fx,fy=C.number(fx),C.number(fy)
    if not fs or fs<=0 or not fx or not fy then return end
    local left,right,bottom,top
    local function add(r,padding,parent)
        if not r.GetRect then return end
        local x,y,w,h=r:GetRect()
        x,y,w,h=C.number(x),C.number(y),C.number(w),C.number(h)
        local k=C.number(r.GetEffectiveScale and r:GetEffectiveScale() or parent:GetEffectiveScale())
        if not x or not y or not w or not h or w<=0 or h<=0 or not k or k<=0 then return end
        local x1,y1=(x*k-fx*fs)/fs,(y*k-fy*fs)/fs
        local x2,y2=x1+w*k/fs,y1+h*k/fs
        local pad=padding and math.min(w,h)*k/fs*.09 or 0
        left=math.min(left or x1-pad,x1-pad); right=math.max(right or x2+pad,x2+pad)
        bottom=math.min(bottom or y1-pad,y1-pad); top=math.max(top or y2+pad,y2+pad)
    end
    local m=_G.Minimap
    if not m or not childOf(m,f) then return end
    add(m,true,m)
    if not left then return end
    local queue={f}
    local i=1
    while queue[i] and i<=512 do
        local n=queue[i]; i=i+1
        if safe(n) and n:IsShown() and (not n.GetAlpha or n:GetAlpha()>0) then
            -- Root cluster is an anchor, not the visible content rectangle.
            if n~=f and n~=m then add(n,false,n) end
            if n.GetRegions then
                for _,r in ipairs({n:GetRegions()}) do
                    if r:IsShown() and (not r.GetAlpha or r:GetAlpha()>0) then add(r,false,n) end
                end
            end
            if n.GetChildren then
                for _,c in ipairs({n:GetChildren()}) do queue[#queue+1]=c end
            end
        end
    end
    return left,right,bottom,top
end
local function fit()
    if not state or combat() or not holder:IsVisible() or not safe(state.f) then return end
    local f=state.f
    local ok,l,r,b,t=pcall(localBounds,f)
    if not ok or not l or r<=l or t<=b then return end
    local scale=math.min(holder:GetWidth()/(r-l),holder:GetHeight()/(t-b),2)
    if scale<.05 then return end
    local x,y=-(l+r)/2,-(b+t)/2
    -- Ignore fractional pixel changes to avoid needless layout churn.
    local _,_,_,px,py=f:GetPoint()
    if math.abs(f:GetScale()-scale)<.003 and math.abs((px or 0)-x)<.5 and math.abs((py or 0)-y)<.5 then return end
    pcall(function()
        f:SetScale(scale)
        f:ClearAllPoints()
        f:SetPoint("CENTER",holder,"CENTER",x,y)
    end)
end
-- Resize the *renderer*, not just its cluster. Effective scales translate
-- the Home rectangle into Minimap's own coordinate system, including skins
-- that set independent child scale. Native pins remain untouched.
local function fitRectangle()
    if not state or not state.rectangle or combat() or not holder:IsVisible() then return end
    local m=_G.Minimap
    if not safe(m) or not childOf(m,state.f) then return end
    local ms,hs=C.number(m:GetEffectiveScale()),C.number(holder:GetEffectiveScale())
    if not ms or not hs or ms<=0 or hs<=0 then return end
    -- The renderer is not clipped by its parent: on Home it stays box-sized
    -- (or uses WideMask for the wide band); on Guide it stays a centered
    -- 1:1 square inside the panel so indoor walls never skew or bleed.
    local w,h=holder:GetWidth()*hs/ms,holder:GetHeight()*hs/ms
    local wide=state.appearance and state.appearance.wide
    local cut=wide and (w-h)/2 or 0
    if activeSlotName=="guide" then
        local side=math.min(w,h)
        w,h,cut=side,side,0
    elseif wide then h=w end
    local mw,mh=C.number(m:GetWidth()),C.number(m:GetHeight())
    if not mw or not mh or mw<=0 or mh<=0 then return end
    local point,relative,rp,x,y=m:GetPoint()
    local positioned=point=="CENTER" and relative==holder and rp=="CENTER" and (x or 0)==0 and (y or 0)==0 and m:GetNumPoints()==1
    if positioned and math.abs(mw-w)<.5 and math.abs(mh-h)<.5 then
        state.rectW,state.rectH=holder:GetWidth(),holder:GetHeight()
        state.overrides=0
        return
    end
    if not state.renderer then
        local points={}
        for i=1,m:GetNumPoints() do points[i]={m:GetPoint(i)} end
        state.renderer={f=m,w=mw,h=mh,points=points}
        if m.GetHitRectInsets then state.renderer.hit={m:GetHitRectInsets()} end
    elseif state.rectW then
        state.overrides=(state.overrides or 0)+1
    end
    local ok=false
    if (state.overrides or 0)<3 then
        ok=pcall(function()
            m:ClearAllPoints(); m:SetPoint("CENTER",holder,"CENTER",0,0)
            m:SetSize(w,h)
            -- (touches on what's above and below the box aren't the map's)
            if m.SetHitRectInsets then m:SetHitRectInsets(0,0,cut,cut) end
        end)
    end
    local actualW,actualH=C.number(m:GetWidth()),C.number(m:GetHeight())
    if ok and actualW and actualH and math.abs(actualW-w)<1 and math.abs(actualH-h)<1 then
        state.rectW,state.rectH=holder:GetWidth(),holder:GetHeight()
        return
    end
    -- Do not keep fighting a minimap skin which insists on its own size.
    if restoreAppearance(state) and restoreRenderer(state) then
        state.rectangle=false
        layoutHolder(false)
        fit()
    end
end
-- Keep cosmetic work separate from the proven rectangle layout. If a
-- cosmetic operation throws or causes the native map to disappear, undo
-- only the styling and continue with the renderer whenever possible.
local function maintainDockVisibility()
    if not state or not state.fade then return end
    local f,m=state.f,_G.Minimap
    if not safe(f) or not safe(m) or not childOf(m,f) then return end
    local alpha=C.number(f:GetAlpha())
    if alpha and alpha<1 then
        state.fade.externalAlpha=alpha
        pcall(f.SetAlpha,f,1)
    end
    -- A fade to 0% cluster opacity can also hide the renderer; show it
    -- again in the dock and hide it on restore. Renderer alpha stays put.
    if state.fade.externalAlpha==0 and not m:IsShown() then
        local ok=pcall(m.Show,m)
        if ok then state.fade.forcedShown=true end
    end
end
local function invalidDock()
    local f,m=state.f,_G.Minimap
    if f:GetParent()~=holder then return "parent changed" end
    local p,rel,rp,x,y=f:GetPoint()
    if p~="CENTER" or rel~=holder or rp~="CENTER" or (state.rectangle and ((x or 0)~=0 or (y or 0)~=0)) or f:GetNumPoints()~=1 then return "anchor changed" end
    if not f:IsShown() then return "cluster hidden" end
    if not m then return "renderer missing" end
    if f:GetAlpha()==0 then return "cluster transparent" end
    if not m:IsShown() then return "renderer hidden" end
    if m:GetAlpha()==0 then return "renderer transparent" end
    if holder:IsVisible() and not m:IsVisible() then return "renderer not visible" end
    if holder:IsVisible() and m.GetEffectiveAlpha and m:GetEffectiveAlpha()==0 then return "renderer inherited transparency" end
end
local function applyFit(allowStyle)
    if state.rectangle then
        fitRectangle()
        if allowStyle and state.rectangle and C.db.minimapMode=="native" and not styleBlocked then
            local ok,err=pcall(refreshAppearance)
            local reason=invalidDock()
            if not ok or reason then
                styleBlocked=reason or tostring(err)
                pcall(restoreAppearance,state)
            end
            -- the mask decides the renderer's shape
            fitRectangle()
        end
    else fit() end
    if allowStyle or activeSlotName=="guide" then pcall(suppressBadges) end
end
local function attempt(f,name)
    if not f then return false,name.." unavailable" end
    -- (Hide.lua may have hidden the minimap while it was off Home)
    if C.minimapRelease then C.minimapRelease() end
    local checked,ordinary,reason=pcall(ordinaryTree,f)
    if not checked or not ordinary then return false,name..": "..(reason or "frame safety check failed") end
    local w,h=C.number(f:GetWidth()),C.number(f:GetHeight())
    if not w or not h or w<1 or h<1 then return false,name..": size unavailable" end
    local rectangle=C.db.minimapMode=="native" or C.db.minimapMode=="plain"
    layoutHolder(rectangle)
    local scale=math.min(holder:GetWidth()/w,holder:GetHeight()/h,2)
    if scale<.2 then return false,name..": cannot fit safely" end
    local points={}
    for i=1,f:GetNumPoints() do points[i]={f:GetPoint(i)} end
    state={f=f,name=name,slot=activeSlotName,rectangle=rectangle,parent=f:GetParent(),points=points,scale=f:GetScale(),strata=f:GetFrameStrata(),
        level=f:GetFrameLevel(),shown=f:IsShown(),alpha=f:GetAlpha()}
    if f==_G.MinimapCluster then state.fade={externalAlpha=state.alpha} end
    if f.IsClampedToScreen and f.SetClampedToScreen then state.clamped=f:IsClampedToScreen() end
    local ok,err=pcall(function()
        if state.clamped then f:SetClampedToScreen(false) end
        f:SetParent(holder)
        f:SetScale(scale)
        f:ClearAllPoints(); f:SetPoint("CENTER",holder,"CENTER",0,0)
        f:SetFrameStrata("MEDIUM"); f:SetFrameLevel(holder:GetFrameLevel()+1)
        if state.alpha==0 then f:SetAlpha(1) end
        f:Show()
    end)
    if ok then
        presentation(true)
        maintainDockVisibility()
        -- First prove the renderer works; style only on subsequent sync.
        applyFit(false)
        local m=_G.Minimap
        if not holder:IsVisible() or (m and m:IsVisible() and (not m.GetEffectiveAlpha or m:GetEffectiveAlpha()>0)) then
            return true
        end
        err="renderer still hidden after docking"
    end
    local restored=restore()
    return false,name..": docking rejected ("..tostring(err)..")"..(restored and "" or "; restore pending")
end
function C.setGuideMinimap(on)
    guideWanted=not not on
end
function C.guideMinimapActive()
    return state~=nil and state.slot=="guide"
end
local function pickSlot()
    if not (C.db and nativeMode(C.db.minimapMode)) then return nil end
    local gs=slots.guide
    if gs and gs.box and gs.box:IsVisible() and guideWanted then return "guide",gs end
    local hs=slots.home
    if hs and hs.box and hs.box:IsVisible() and C.db.homeMap~="world" then return "home",hs end
end
function C.syncMinimapDock(enabled)
    -- (an old saved MiniMap mode becomes native)
    if C.db and C.db.minimapMode=="openmap" then C.db.minimapMode="native" end
    local wantName,wantSlot
    if enabled then wantName,wantSlot=pickSlot() end
    if not wantSlot then restore(); return end
    if state and state.slot~=wantName then
        if not restore() then return end
    end
    activeSlotName=wantName
    box,preview,tap,holder=wantSlot.box,wantSlot.preview,wantSlot.tap,wantSlot.holder
    if not holder then return end
    if state and state.fade then maintainDockVisibility() end
    if combat() then return end
    if state then
        layoutHolder(state.rectangle)
        local reason=invalidDock()
        if not holder:IsVisible() and reason~="parent changed" and reason~="anchor changed" and reason~="cluster hidden" then return end
        if (reason=="parent changed" or reason=="anchor changed" or reason=="cluster hidden") and safe(state.f) then
            local f=state.f
            local repaired=pcall(function()
                if f:GetParent()~=holder then f:SetParent(holder) end
                f:ClearAllPoints(); f:SetPoint("CENTER",holder,"CENTER",0,0)
                if not f:IsShown() then f:Show() end
            end)
            if repaired then reason=invalidDock() end
        end
        if not holder:IsVisible() then return end
        if reason then
            -- Login/skin initialization can move a frame after first dock.
            -- Restore then retry a bounded number of times, without styling.
            if state.appearance then styleBlocked=reason end
            if restore() then
                failure="Native minimap "..reason.."; using custom preview."
                if (retries or 0)<MAX_RETRIES then retryTicks=3 end
            end
        else
            applyFit(true)
        end
        return
    end
    if failure then
        if not box:IsVisible() then return end
        if not retryTicks then
            -- Late login and combat layout changes can outlast fast retries.
            -- Probe at low frequency until the requested dock is available.
            retryTicks=10
        end
        retryTicks=retryTicks-1
        if retryTicks>0 then return end
        retries=(retries or 0)+1
        failure,retryTicks=nil,nil
    end
    local f,m=_G.MinimapCluster,_G.Minimap
    local clusterReason="MinimapCluster unavailable or does not contain Minimap"
    if f and m and childOf(m,f) then
        if (not m:IsShown() and f:GetAlpha()~=0) or m:GetAlpha()==0 then
            clusterReason="Minimap hidden inside cluster"
        else
            local ok,reason=attempt(f,"MinimapCluster")
            if ok then return end
            clusterReason=reason
        end
    end
    if state then failure=clusterReason; return end
    local ok,reason=attempt(m,"Minimap")
    if not ok then
        failure=clusterReason.."; "..reason.."; using custom preview."
        if (retries or 0)<MAX_RETRIES then retryTicks=3 end
    end
end
function C.zoomNativeMinimap(delta)
    if not state then return false end
    local m=_G.Minimap
    if m and m.GetZoom and m.GetZoomLevels and m.SetZoom then
        local ok,z,n=pcall(function() return m:GetZoom(),m:GetZoomLevels() end)
        z,n=C.number(z),C.number(n)
        if ok and z and n and n>0 then pcall(m.SetZoom,m,math.max(0,math.min(n-1,z+delta))) end
    end
    return true
end
