-- Optional native Home minimap. Prefer the whole ordinary cluster, then
-- try the ordinary map renderer alone if the cluster cannot be moved.
local _, C = ...
local holder,preview,tap,state,failure,box
local failureShort,retryTicks,retries,styleBlocked
local MAX_RETRIES=2
local function combat() return InCombatLockdown and InCombatLockdown() end
local function safe(f)
    return f and not (f.IsForbidden and f:IsForbidden()) and not (f.IsProtected and f:IsProtected())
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
local function childOf(f,parent)
    for i=1,32 do
        if f==parent then return true end
        if not (f and f.GetParent) then return false end
        f=f:GetParent()
    end
    return false
end
-- OpenMap MiniMap owns a painted body sibling of the native renderer.
-- Recognize its live anchor only when the separately installed addon
-- is loaded; never infer its body from a generic skin when absent.
local function openmapBody()
    local loaded=C_AddOns and C_AddOns.IsAddOnLoaded or _G.IsAddOnLoaded
    if not loaded then return end
    local ok,on=pcall(loaded,"OpenMap_MiniMap")
    if not ok or not on then return end
    local m,cluster=_G.Minimap,_G.MinimapCluster
    if not m or not cluster or not childOf(m,cluster) then return end
    local p,body,rp=m:GetPoint()
    if p=="CENTER" and rp=="CENTER" and body and body~=cluster and body~=m
        and body:GetParent()==m:GetParent() and childOf(body,cluster)
        and safe(body) and body.GetScript and body:GetScript("OnMouseWheel") then
        return body,cluster
    end
end
-- Rectangular view needs an opaque mask, not simply a resized circular
-- renderer. These are the stock textures used by ControllerForever too.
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
local function cfSkins()
    return _G.ControllerForever and _G.ControllerForever.Skins
end
local function originalMask(m)
    local current=readMask(m)
    if current then return current end
    if maskHistory[m] then return maskHistory[m] end
    -- Most clients have no mask getter. Use the installed CF skin plan
    -- when available; otherwise restore the client's known round mask.
    local skins=cfSkins()
    if skins and skins.settings and skins.planMinimap then
        local ok,plan=pcall(function() return skins.planMinimap(skins.settings("minimap")) end)
        if ok and plan and plan.mask then return plan.mask end
    end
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
        app.maskApplied=setMask(app,SQUARE_MASK)
        app.masked=app.masked or app.maskApplied
        app.dirty=false
    end
    local cluster,backdrop=_G.MinimapCluster,_G.MinimapBackdrop
    local skins=cfSkins()
    local mm=skins and skins.minimapState
    -- Only known decorative regions, never the map/backdrop containers,
    -- native tracking pins, quest blobs or addon marker textures.
    for _,name in ipairs({"MinimapCompassTexture","MinimapCompassTextureUnderlay","MinimapBorder","MinimapBorderTop"}) do
        suppressDecoration(app,_G[name])
    end
    if mm then suppressDecoration(app,mm.edge) end
    local xp=_G.ControllerForever and _G.ControllerForever.XPRing
    if xp then suppressDecoration(app,xp.ring) end
    for _,parent in pairs({m,backdrop,cluster,cluster and cluster.MinimapContainer}) do
        if parent and childOf(parent,state.f) and parent.GetRegions then
            for _,r in ipairs({parent:GetRegions()}) do
                local file=r.GetTexture and r:GetTexture()
                if C.readable(file) and file~=nil and decorationIDs[file] then suppressDecoration(app,r) end
            end
        end
    end

end
-- The native day/night badge is not needed in Home's map viewport.
-- Keep it reversible and independent of the experimental mask/style modes.
local function suppressDayNight()
    if not state or not holder:IsVisible() or combat() then return end
    local cluster=_G.MinimapCluster
    local diel=cluster and cluster.DielFrame
    if not diel or not safe(diel) or not childOf(diel,state.f) or childOf(_G.Minimap,diel) then return end
    local alpha=C.number(diel:GetAlpha())
    if not alpha then return end
    if not state.dayNight or alpha~=0 then state.dayNight={f=diel,alpha=alpha} end
    if alpha~=0 then pcall(diel.SetAlpha,diel,0) end
end
local function restoreDayNight(old)
    local badge=old.dayNight
    if badge and safe(badge.f) then pcall(badge.f.SetAlpha,badge.f,badge.alpha) end
    old.dayNight=nil
end
local function restoreAppearance(old)
    local app=old.appearance
    if not app then return true end
    -- Mask restore can be rejected by the client; don't strand the
    -- renderer in the dock because restoration of a cosmetic failed.
    if app.masked and not setMask(app,app.original) then
        styleBlocked="mask restore rejected"
    end
    for r,alpha in pairs(app.art) do
        if safe(r) then pcall(r.SetAlpha,r,alpha) end
    end
    old.appearance=nil
    return true
end
local function presentation(active)
    if not holder then return end
    holder:SetShown(active)
    preview:SetShown(not active)
    tap:SetShown(not active)
end
function C.createMinimapDock(parent,art,button)
    preview,tap,box=art,button,parent
    holder=CreateFrame("Frame",nil,parent)
    -- Leave a touch-sized lane for Home's translucent zoom controls.
    holder:SetSize(parent:GetWidth()-36,parent:GetHeight()-8)
    holder:SetPoint("CENTER",parent,"CENTER",-14,0)
    holder:SetFrameLevel(parent:GetFrameLevel()+1)
    -- Resolve stock file names to actual texture IDs on this client.
    pcall(function()
        local probe=holder:CreateTexture(nil,"ARTWORK")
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
    holder:Hide()
end
-- Rectangular native mode uses the whole Home map box; the old
-- aspect-preserving mode keeps its separate zoom lane as a fallback.
local function layoutHolder(rectangle)
    holder:SetSize(box:GetWidth()-(rectangle and 8 or 36),box:GetHeight()-8)
    holder:ClearAllPoints()
    holder:SetPoint("CENTER",box,"CENTER",rectangle and 0 or -14,0)
    if holder.SetClipsChildren then pcall(holder.SetClipsChildren,holder,rectangle) end
end
local function restoreRenderer(old)
    local map=old.renderer
    if not map then return true end
    if not safe(map.f) then return false end
    local ok=pcall(function()
        map.f:SetSize(map.w,map.h)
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
    restoreDayNight(old)
    if not restoreAppearance(old) or not restoreRenderer(old) then return false end
    local ok=pcall(function()
        if old.omm then
            local body=old.omm.body
            if not safe(body) then error("OpenMap body protected") end
            body:ClearAllPoints()
            for _,p in ipairs(old.omm.points) do body:SetPoint(unpack(p)) end
        end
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
        if state.omm then return "OpenMap MiniMap docked (provider-owned shape)." end
        local shape=state.rectangle and (state.rectW and string.format("rectangle %.0fx%.0f",state.rectW,state.rectH) or "rectangle pending") or "aspect fit"
        local mask=state.appearance and (state.appearance.maskApplied and "; square mask" or "; mask not applied") or ""
        if C.db.minimapMode=="plain" then mask="; plain" end
        if styleBlocked then mask=mask.."; style skipped: "..styleBlocked end
        return "Native minimap docked ("..state.name.."; "..shape..mask..")."
    end
    if failure then return failure end
    if C.db and (C.db.minimapMode=="native" or C.db.minimapMode=="fit" or C.db.minimapMode=="plain" or C.db.minimapMode=="openmap") then return "Native minimap requested; waiting for canvas or combat to end." end
    return "Custom map active."
end
function C.minimapDockSummary()
    if state then
        if state.omm then return "OpenMap MiniMap" end
        if state.rectangle then
            if C.db.minimapMode=="plain" then return "Native map: plain rectangle" end
            return styleBlocked and "Native map: plain (style skipped)" or state.appearance and state.appearance.maskApplied and "Native map: rectangle + mask" or "Native map: rectangle"
        end
        return "Native map: aspect fit"
    end
    if not C.db or (C.db.minimapMode~="native" and C.db.minimapMode~="fit" and C.db.minimapMode~="plain" and C.db.minimapMode~="openmap") then return "" end
    return failure and ("Native blocked: "..(failureShort or "dock rejected")) or "Native minimap pending"
end
function C.setMinimapMode(mode)
    if combat() then return false,"Leave combat to change the minimap layout." end
    if mode~="native" and mode~="plain" and mode~="fit" and mode~="custom" and mode~="openmap" then return false,"Use minimap native, plain, fit, openmap, custom or status." end
    if state and (mode=="custom" or C.db.minimapMode~=mode or (mode=="native" and not state.rectangle)) and not restore() then return false,"Native minimap restore deferred." end
    C.db.minimapMode=mode
    failure,failureShort,retryTicks,retries,styleBlocked=nil,nil,nil,0,nil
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
    local w,h=holder:GetWidth()*hs/ms,holder:GetHeight()*hs/ms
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
    elseif state.rectW then
        state.overrides=(state.overrides or 0)+1
    end
    local ok=false
    if (state.overrides or 0)<3 then
        ok=pcall(function()
            m:ClearAllPoints(); m:SetPoint("CENTER",holder,"CENTER",0,0)
            m:SetSize(w,h)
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
local cfFadeHooked=setmetatable({},{__mode="k"})
local function maintainDockVisibility()
    if not state or not state.fade then return end
    local f,m=state.f,_G.Minimap
    if not safe(f) or not safe(m) or not childOf(m,f) then return end
    local alpha=C.number(f:GetAlpha())
    if alpha and alpha<1 then
        state.fade.externalAlpha=alpha
        pcall(f.SetAlpha,f,1)
    end
    -- CF hides the renderer at 0% cluster opacity. OpenMap intentionally
    -- sets terrain alpha to zero itself, so never touch the renderer alpha.
    if state.fade.externalAlpha==0 and not m:IsShown() then
        local ok=pcall(m.Show,m)
        if ok then state.fade.forcedShown=true end
    end
    -- Inherited OnHide can leave the painted sibling explicitly hidden.
    -- Only reveal it on the visible dock, including an auto-Home in combat.
    local body=state.omm and state.omm.body
    if body and holder:IsVisible() and f:GetParent()==holder and m:IsShown()
        and safe(body) and not body:IsShown() then pcall(body.Show,body) end
end
local function watchClusterFade()
    local skins=cfSkins()
    if not skins or not skins.minimapAlpha or not hooksecurefunc or cfFadeHooked[skins] then return end
    local ok=pcall(hooksecurefunc,skins,"minimapAlpha",function(alpha)
        if not state or not state.fade then return end
        local a=C.number(alpha)
        if a then state.fade.externalAlpha=a end
        maintainDockVisibility()
    end)
    if ok then cfFadeHooked[skins]=true end
end
local function invalidDock()
    local f,m=state.f,_G.Minimap
    if f:GetParent()~=holder then return "parent changed" end
    local p,rel,rp,x,y=f:GetPoint()
    if p~="CENTER" or rel~=holder or rp~="CENTER" or (state.rectangle and ((x or 0)~=0 or (y or 0)~=0)) or f:GetNumPoints()~=1 then return "anchor changed" end
    if not f:IsShown() then return "cluster hidden" end
    if not m then return "renderer missing" end
    if state.omm then
        if not state.omm.body:IsShown() then return "OpenMap body hidden" end
        return -- OpenMap terrain alpha, CF cluster opacity are not dock failures
    end
    if f:GetAlpha()==0 then return "cluster transparent" end
    if not m:IsShown() then return "renderer hidden" end
    if m:GetAlpha()==0 then return "renderer transparent" end
    if holder:IsVisible() and not m:IsVisible() then return "renderer not visible" end
    if holder:IsVisible() and m.GetEffectiveAlpha and m:GetEffectiveAlpha()==0 then return "renderer inherited transparency" end
end
local function fitOpenMap()
    local body=state.omm.body
    if combat() or not safe(body) or not safe(state.f) then return false end
    local root=state.f
    if not childOf(body,root) or not childOf(_G.Minimap,root) then return false end
    -- Edit Mode / CF can reset the cluster after a fight; repair it in
    -- place rather than releasing and losing our OpenMap body snapshot.
    if root.IsClampedToScreen and root.SetClampedToScreen and root:IsClampedToScreen() then
        root:SetClampedToScreen(false)
    end
    if root:GetParent()~=holder then root:SetParent(holder) end
    local p,r,rp,x,y=root:GetPoint()
    if p~="CENTER" or r~=holder or rp~="CENTER" or (x or 0)~=0 or (y or 0)~=0 or root:GetNumPoints()~=1 then
        root:ClearAllPoints(); root:SetPoint("CENTER",holder,"CENTER",0,0)
    end
    if not root:IsShown() then root:Show() end
    -- OpenMap can reposition its body while Home is hidden. Repair the
    -- anchor before combat can lock layout and auto-select Home.
    local p,r,rp,x,y=body:GetPoint()
    if p~="CENTER" or r~=holder or rp~="CENTER" or (x or 0)~=0 or (y or 0)~=0 or body:GetNumPoints()~=1 then
        body:ClearAllPoints(); body:SetPoint("CENTER",holder,"CENTER",0,0)
    end
    -- OpenMap hides its painted body on an inherited Minimap OnHide.
    -- Hidden Home is not a failed dock, and its geometry need not be fitted.
    if not holder:IsVisible() then return true end
    if not body:IsShown() and _G.Minimap:IsShown() then body:Show() end
    if not body:IsShown() then return false end
    local w,h,bs,hs=C.number(body:GetWidth()),C.number(body:GetHeight()),C.number(body:GetEffectiveScale()),C.number(holder:GetEffectiveScale())
    if not w or not h or not bs or not hs or w<=0 or h<=0 or bs<=0 or hs<=0 then return false end
    local wanted=root:GetScale()*math.min(holder:GetWidth()*hs/(w*bs),holder:GetHeight()*hs/(h*bs))
    if wanted<.05 or wanted>5 then return false end
    if math.abs(wanted-root:GetScale())>.003 then root:SetScale(wanted) end
    return true
end
-- A provider relayout can land just after the regular half-second sync.
-- Check only anchors here. Leave mask scans and retries to the slow sync.
local function centeredOnDock(f)
    local p,r,rp,x,y=f:GetPoint()
    return p=="CENTER" and r==holder and rp=="CENTER" and (x or 0)==0 and (y or 0)==0 and f:GetNumPoints()==1
end
function C.checkMinimapAnchor()
    if not state or not state.omm or combat() or not safe(state.f) or not safe(state.omm.body) then return end
    if state.f:GetParent()~=holder or not centeredOnDock(state.f) or not centeredOnDock(state.omm.body) then
        pcall(fitOpenMap)
    end
end
local function applyFit(allowStyle)
    if state.omm then
        watchClusterFade()
        maintainDockVisibility()
        local ok,fitted=pcall(fitOpenMap)
        return ok and fitted
    end
    if state.rectangle then
        fitRectangle()
        if allowStyle and state.rectangle and C.db.minimapMode=="native" and not styleBlocked then
            local ok,err=pcall(refreshAppearance)
            local reason=invalidDock()
            if not ok or reason then
                styleBlocked=reason or tostring(err)
                pcall(restoreAppearance,state)
            end
        end
    else fit() end
    if allowStyle then pcall(suppressDayNight) end
end
local function attempt(f,name,body)
    if not f then return false,name.." unavailable" end
    local checked,ordinary,reason=pcall(ordinaryTree,f)
    if not checked or not ordinary then return false,name..": "..(reason or "frame safety check failed") end
    local w,h=C.number(f:GetWidth()),C.number(f:GetHeight())
    if not w or not h or w<1 or h<1 then return false,name..": size unavailable" end
    local rectangle=not body and (C.db.minimapMode=="native" or C.db.minimapMode=="plain")
    layoutHolder(rectangle or body~=nil)
    local scale=math.min(holder:GetWidth()/w,holder:GetHeight()/h,2)
    if scale<.2 then return false,name..": cannot fit safely" end
    local points={}
    for i=1,f:GetNumPoints() do points[i]={f:GetPoint(i)} end
    state={f=f,name=name,rectangle=rectangle,parent=f:GetParent(),points=points,scale=f:GetScale(),strata=f:GetFrameStrata(),
        level=f:GetFrameLevel(),shown=f:IsShown(),alpha=f:GetAlpha()}
    if f==_G.MinimapCluster then state.fade={externalAlpha=state.alpha} end
    if f.IsClampedToScreen and f.SetClampedToScreen then state.clamped=f:IsClampedToScreen() end
    if body then
        local original={}
        for i=1,body:GetNumPoints() do original[i]={body:GetPoint(i)} end
        state.omm={body=body,points=original}
    end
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
        watchClusterFade()
        maintainDockVisibility()
        if body then
            watchClusterFade()
            maintainDockVisibility()
            local fitted,result=pcall(fitOpenMap)
            if fitted and result then return true end
            restore()
            return false,"OpenMap body fit rejected"
        end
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
function C.syncMinimapDock(enabled)
    if not holder then return end
    local on=enabled and C.db and (C.db.minimapMode=="native" or C.db.minimapMode=="fit" or C.db.minimapMode=="plain" or C.db.minimapMode=="openmap")
    if not on then restore(); return end
    -- When OpenMap owns the renderer it can legitimately fade it to zero.
    -- Use its visible body even for a saved native preference.
    local provider=on and C.db.minimapMode~="fit" and openmapBody()
    if state and not state.omm and provider and not combat() then
        if not restore() then return end
        failure,retryTicks,retries=nil,nil,0
    end
    if state and state.fade then
        watchClusterFade()
        maintainDockVisibility()
    end
    if state and state.omm then
        if combat() then return end
        if applyFit(true) then
            state.omm.failed=0
            retries=0
            return
        end
        state.omm.failed=(state.omm.failed or 0)+1
        if state.omm.failed<4 then return end
        if restore() then
            failure="OpenMap layout changed; retrying."
            failureShort="OpenMap layout changed"
            if (retries or 0)<MAX_RETRIES then retryTicks=3 end
        end
        return
    end
    if combat() then return end
    if state then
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
                failureShort=reason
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
        failure,failureShort,retryTicks=nil,nil,nil
    end
    local f,m=_G.MinimapCluster,_G.Minimap
    if C.db.minimapMode=="openmap" or provider then
        local body,cluster=openmapBody()
        local ok,reason=false,"OpenMap body not ready"
        if body then ok,reason=attempt(cluster,"OpenMap MiniMap",body) end
        if ok then retries=0; return end
        failure=reason; failureShort=reason
        if (retries or 0)<MAX_RETRIES then retryTicks=3 end
        return
    end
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
        failureShort=reason and reason:gsub("^Minimap: ","") or "dock rejected"
        if #failureShort>35 then failureShort=failureShort:sub(1,32).."..." end
        if (retries or 0)<MAX_RETRIES then retryTicks=3 end
    end
end
function C.zoomNativeMinimap(delta)
    if not state then return false end
    if state.omm then
        local body=state.omm.body
        local wheel=body:GetScript("OnMouseWheel")
        if wheel then pcall(wheel,body,delta) end
        return true
    end
    local m=_G.Minimap
    if m and m.GetZoom and m.GetZoomLevels and m.SetZoom then
        local ok,z,n=pcall(function() return m:GetZoom(),m:GetZoomLevels() end)
        z,n=C.number(z),C.number(n)
        if ok and z and n and n>0 then pcall(m.SetZoom,m,math.max(0,math.min(n-1,z+delta))) end
    end
    return true
end
