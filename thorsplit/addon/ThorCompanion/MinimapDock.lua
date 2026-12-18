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
    holder:SetSize(parent:GetWidth()-4,parent:GetHeight()-4)
    holder:SetPoint("CENTER",parent,"CENTER")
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
