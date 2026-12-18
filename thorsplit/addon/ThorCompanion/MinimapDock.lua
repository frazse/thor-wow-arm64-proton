-- Optional native Home minimap. Prefer the whole ordinary cluster, then
-- try the ordinary map renderer alone if the cluster cannot be moved.
local _, C = ...
local holder,preview,tap,state,failure
local function combat() return InCombatLockdown and InCombatLockdown() end
local function safe(f)
    return f and not (f.IsForbidden and f:IsForbidden()) and not (f.IsProtected and f:IsProtected())
end
local function ordinaryTree(f)
    local queue={f}
    local i=1
    while queue[i] do
        if i>512 then return false,"too many descendants" end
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
local function presentation(active)
    if not holder then return end
    holder:SetShown(active)
    preview:SetShown(not active)
    tap:SetShown(not active)
end
function C.createMinimapDock(parent,art,button)
    preview,tap=art,button
    holder=CreateFrame("Frame",nil,parent)
    -- Leave a touch-sized lane for Home's translucent zoom controls.
    holder:SetSize(parent:GetWidth()-36,parent:GetHeight()-8)
    holder:SetPoint("CENTER",parent,"CENTER",-14,0)
    holder:SetFrameLevel(parent:GetFrameLevel()+1)
    holder:Hide()
end
local function restore()
    if not state then return true end
    if combat() or not safe(state.f) then return false end
    local old=state
    local ok=pcall(function()
        local f=old.f
        f:SetParent(old.parent)
        f:SetScale(old.scale)
        f:ClearAllPoints()
        for _,p in ipairs(old.points) do f:SetPoint(unpack(p)) end
        f:SetFrameStrata(old.strata)
        f:SetFrameLevel(old.level)
        if old.alpha~=nil then f:SetAlpha(old.alpha) end
        f:SetShown(old.shown)
    end)
    if ok then state=nil; presentation(false) end
    return ok
end
function C.nativeMinimapActive() return state~=nil end
function C.minimapDockStatus()
    if state then return "Native minimap docked ("..state.name..")." end
    if failure then return failure end
    if C.db and C.db.minimapMode=="native" then return "Native minimap requested; waiting for canvas or combat to end." end
    return "Custom map active."
end
function C.minimapDockSummary()
    if state then return "Native: "..state.name end
    if not C.db or C.db.minimapMode~="native" then return "" end
    return failure and "Native blocked (see chat status)" or "Native minimap pending"
end
function C.setMinimapMode(mode)
    if combat() then return false,"Leave combat to change the minimap layout." end
    if mode~="native" and mode~="custom" then return false,"Use minimap native, custom or status." end
    C.db.minimapMode=mode
    failure=nil
    if mode=="custom" and not restore() then return false,"Native minimap restore deferred." end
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
local function attempt(f,name)
    if not f then return false,name.." unavailable" end
    local checked,ordinary,reason=pcall(ordinaryTree,f)
    if not checked or not ordinary then return false,name..": "..(reason or "frame safety check failed") end
    local w,h=C.number(f:GetWidth()),C.number(f:GetHeight())
    if not w or not h or w<1 or h<1 then return false,name..": size unavailable" end
    local scale=math.min(holder:GetWidth()/w,holder:GetHeight()/h,2)
    if scale<.2 then return false,name..": cannot fit safely" end
    local points={}
    for i=1,f:GetNumPoints() do points[i]={f:GetPoint(i)} end
    state={f=f,name=name,parent=f:GetParent(),points=points,scale=f:GetScale(),strata=f:GetFrameStrata(),
        level=f:GetFrameLevel(),shown=f:IsShown(),alpha=f:GetAlpha()}
    local ok,err=pcall(function()
        f:SetParent(holder)
        f:SetScale(scale)
        f:ClearAllPoints(); f:SetPoint("CENTER",holder,"CENTER",0,0)
        f:SetFrameStrata("MEDIUM"); f:SetFrameLevel(holder:GetFrameLevel()+1)
        if state.alpha==0 then f:SetAlpha(1) end
        f:Show()
    end)
    if ok then
        presentation(true)
        fit()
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
    local on=enabled and C.db and C.db.minimapMode=="native"
    if not on then restore(); return end
    if combat() then return end
    if state then
        local p,rel=state.f:GetPoint()
        local m=_G.Minimap
        if state.f:GetParent()~=holder or p~="CENTER" or rel~=holder or not state.f:IsShown()
            or state.f:GetAlpha()==0 or (m and (not m:IsShown() or m:GetAlpha()==0
                or (holder:IsVisible() and not m:IsVisible()))) then
            if restore() then failure="Native minimap changed or hidden externally; using custom preview." end
        else
            fit()
        end
        return
    end
    if failure then return end
    local f,m=_G.MinimapCluster,_G.Minimap
    local clusterReason="MinimapCluster unavailable or does not contain Minimap"
    if f and m and childOf(m,f) then
        if not m:IsShown() or m:GetAlpha()==0 then
            clusterReason="Minimap hidden inside cluster"
        else
            local ok,reason=attempt(f,"MinimapCluster")
            if ok then return end
            clusterReason=reason
        end
    end
    if state then failure=clusterReason; return end
    local ok,reason=attempt(m,"Minimap")
    if not ok then failure=clusterReason.."; "..reason.."; using custom preview." end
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
