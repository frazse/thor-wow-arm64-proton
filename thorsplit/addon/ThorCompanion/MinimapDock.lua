-- Optional native Home minimap experiment. Move the entire ordinary cluster
-- as a unit so the game renderer, existing masks, tracking UI and addon
-- overlays remain theirs. Never move a protected cluster or descendants.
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
        if i>512 or not safe(queue[i]) then return false end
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
        f:SetShown(old.shown)
    end)
    if ok then state=nil; presentation(false) end
    return ok
end
function C.nativeMinimapActive() return state~=nil end
function C.minimapDockStatus()
    if state then return "Native minimap docked." end
    return failure or "Custom map active."
end
function C.setMinimapMode(mode)
    if combat() then return false,"Leave combat to change the minimap layout." end
    if mode~="native" and mode~="custom" then return false,"Use minimap native or minimap custom." end
    C.db.minimapMode=mode
    failure=nil
    if mode=="custom" and not restore() then return false,"Native minimap restore deferred." end
    return true
end
function C.syncMinimapDock(enabled)
    if not holder then return end
    local on=enabled and C.db and C.db.minimapMode=="native"
    if not on then restore(); return end
    if combat() or failure then return end
    if state then
        -- A competing addon or Edit Mode moved the cluster: don't fight it.
        local p,rel=state.f:GetPoint()
        if state.f:GetParent()~=holder or p~="CENTER" or rel~=holder then
            if restore() then failure="Native minimap layout changed externally; using custom preview." end
        end
        return
    end
    local f,m=_G.MinimapCluster,_G.Minimap
    if not (f and m) then failure="Native minimap not available; using custom preview."; return end
    if not m:IsShown() or (f.GetAlpha and C.number(f:GetAlpha())==0) then
        failure="Native minimap is hidden by the current UI; using custom preview."
        return
    end
    local checked,ordinary=pcall(ordinaryTree,f)
    if not checked or not ordinary or not childOf(m,f) then
        failure="Native minimap is protected or managed by another addon; using custom preview."
        return
    end
    local w,h=C.number(f:GetWidth()),C.number(f:GetHeight())
    if not w or not h or w<1 or h<1 then failure="Native minimap size unavailable; using custom preview."; return end
    local scale=math.min(holder:GetWidth()/w,holder:GetHeight()/h,2)
    if scale<.2 then failure="Native minimap cannot fit safely; using custom preview."; return end
    local points={}
    for i=1,f:GetNumPoints() do points[i]={f:GetPoint(i)} end
    state={f=f,parent=f:GetParent(),points=points,scale=f:GetScale(),strata=f:GetFrameStrata(),
        level=f:GetFrameLevel(),shown=f:IsShown()}
    local ok=pcall(function()
        f:SetParent(holder)
        f:SetScale(scale)
        f:ClearAllPoints(); f:SetPoint("CENTER",holder,"CENTER",0,0)
        f:SetFrameStrata("MEDIUM"); f:SetFrameLevel(holder:GetFrameLevel()+1)
        f:Show()
    end)
    if ok then presentation(true)
    else
        restore()
        failure="Native minimap docking was rejected; using custom preview."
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
