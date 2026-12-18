-- Optional native world map for Guide and Map. Reuse the live singleton and its
-- registered providers; never copy pins, providers, or secure controls.
local _, C = ...
local box,preview,clip,state,failure,activeSlot
local slots={}
local function combat() return InCombatLockdown and InCombatLockdown() end
local function safe(f)
    return f and not (f.IsForbidden and f:IsForbidden()) and not (f.IsProtected and f:IsProtected())
end
local function ordinaryTree(f)
    local queue={f}
    local i=1
    while queue[i] do
        if i>4096 then return false,"too many frames" end
        local n=queue[i]; i=i+1
        if not safe(n) then return false,"protected/forbidden "..(n.GetName and n:GetName() or "frame") end
        if n.GetChildren then
            for _,child in ipairs({n:GetChildren()}) do queue[#queue+1]=child end
        end
    end
    return true
end
local function points(f)
    local out={}
    for i=1,f:GetNumPoints() do out[i]={f:GetPoint(i)} end
    return out
end
local function presentation(active)
    if not clip then return end
    clip:SetShown(active)
    preview:SetShown(not active)
end
function C.createWorldMapDock(parent,art,surface)
    local frame=CreateFrame("Frame",nil,parent)
    frame:SetPoint("CENTER",parent,"CENTER",0,0)
    frame:SetSize(parent:GetWidth(),parent:GetHeight())
    if frame.SetClipsChildren then frame:SetClipsChildren(true) end
    frame:Hide()
    slots[surface or "guide"]={box=parent,preview=art,clip=frame}
end
local function restore()
    if not state then return true end
    if combat() or not safe(state.f) then return false end
    local old=state
    local f=old.f
    local ok=pcall(function()
        f:Hide()
        if old.blackout and safe(old.blackout) then old.blackout:SetShown(old.blackoutShown) end
        f:SetParent(old.parent)
        f:SetScale(old.scale)
        f:ClearAllPoints()
        for _,p in ipairs(old.points) do f:SetPoint(unpack(p)) end
        f:SetFrameStrata(old.strata)
        f:SetFrameLevel(old.level)
        f:SetAlpha(old.alpha)
        if old.canvas and safe(old.canvas) then
            local s=old.canvas
            s:ClearAllPoints()
            s:SetSize(old.canvasW,old.canvasH)
            for _,p in ipairs(old.canvasPoints) do s:SetPoint(unpack(p)) end
        end
        if old.map and f.SetMapID then pcall(f.SetMapID,f,old.map) end
        if old.canvas and old.canvas.OnCanvasSizeChanged then pcall(old.canvas.OnCanvasSizeChanged,old.canvas) end
    end)
    if ok then state=nil; presentation(false) end
    return ok
end
function C.releaseWorldMap()
    if restore() then failure=nil; return true end
    return false
end
function C.nativeWorldMapActive()
    return state~=nil and clip and clip:IsVisible() and state.f:IsVisible()
end
function C.worldMapDockStatus()
    if state then return "Native world map" end
    if C.db and C.db.worldMapMode=="custom" then return nil end
    if failure then
        local short=failure
        if #short>34 then short=short:sub(1,31).."..." end
        return "Native blocked: "..short
    end
    return "Native map pending"
end
function C.setWorldMapMode(mode)
    if mode~="native" and mode~="custom" then return false,"Use worldmap native or worldmap custom." end
    if combat() then return false,"Leave combat to change the world map." end
    if not restore() then return false,"World map restore deferred." end
    C.db.worldMapMode=mode; failure=nil
    return true
end
-- The scroll container, not the outer window, owns the rendered map.
-- Resize it explicitly in its own effective-scale units. This also handles
-- skins which ignore parent scale or relayout the window after OnShow.
local function fit()
    if not state or combat() then return false,"not docked" end
    local f,s=state.f,state.canvas
    if not safe(f) or not safe(s) then return false,"protected canvas" end
    local hs,ss=C.number(clip:GetEffectiveScale()),C.number(s:GetEffectiveScale())
    if not hs or not ss or hs<=0 or ss<=0 then return false,"canvas geometry pending" end
    local vw,vh=box:GetWidth(),box:GetHeight()
    local w,h=vw*hs/ss,vh*hs/ss
    local mw,mh=C.number(s:GetWidth()),C.number(s:GetHeight())
    if not mw or not mh or w<1 or h<1 then return false,"canvas geometry unavailable" end
    local p,rel,rp,x,y=s:GetPoint()
    local centered=p=="CENTER" and rel==clip and rp=="CENTER" and (x or 0)==0 and (y or 0)==0 and s:GetNumPoints()==1
    local changed=not centered or math.abs(mw-w)>.5 or math.abs(mh-h)>.5
    if clip:GetWidth()~=vw or clip:GetHeight()~=vh then clip:SetSize(vw,vh) end
    if changed then
        s:ClearAllPoints(); s:SetPoint("CENTER",clip,"CENTER",0,0)
        s:SetSize(w,h)
        -- Native MapCanvas rebuilds its zoom levels from its viewport.
        if s.OnCanvasSizeChanged then pcall(s.OnCanvasSizeChanged,s) end
        state.key=nil
    end
    state.w,state.h=vw,vh
    return true
end
local function noFade()
    if not state then return end
    local f=state.f
    local fader=_G.PlayerMovementFrameFader
    if fader and fader.RemoveFrame then
        pcall(fader.RemoveFrame,f)
    end
    if safe(f) and C.number(f:GetAlpha())~=1 then pcall(f.SetAlpha,f,1) end
end
local function attempt()
    local f=_G.WorldMapFrame
    if not f then
        local loadAddon=C_AddOns and C_AddOns.LoadAddOn or _G.LoadAddOn
        if loadAddon then pcall(loadAddon,"Blizzard_WorldMap"); f=_G.WorldMapFrame end
    end
    if not f or not f.ScrollContainer or not f.SetMapID or not f.GetMapID then return false,"world map unavailable" end
    if f:IsShown() then return false,"close normal world map" end
    if not clip.SetClipsChildren then return false,"canvas clipping unavailable" end
    local ok,ordinary,why=pcall(ordinaryTree,f)
    if not ok or not ordinary then return false,why or "world map safety check failed" end
    local old={f=f,canvas=f.ScrollContainer,parent=f:GetParent(),points=points(f),scale=f:GetScale(),
        strata=f:GetFrameStrata(),level=f:GetFrameLevel(),alpha=f:GetAlpha(),map=C.number(f:GetMapID()),
        blackout=f.BlackoutFrame,blackoutShown=f.BlackoutFrame and f.BlackoutFrame:IsShown(),
        canvasPoints=points(f.ScrollContainer),canvasW=f.ScrollContainer:GetWidth(),canvasH=f.ScrollContainer:GetHeight()}
    state=old
    local moved,err=pcall(function()
        clip:SetSize(box:GetWidth(),box:GetHeight())
        f:SetParent(clip)
        f:SetScale(1)
        f:ClearAllPoints(); f:SetPoint("CENTER",clip,"CENTER",0,0)
        f:SetFrameStrata("MEDIUM"); f:SetFrameLevel(clip:GetFrameLevel()+1)
        presentation(true)
        f:Show()
        if old.blackout and safe(old.blackout) then old.blackout:Hide() end
        -- OnShow may initialize the map and reset its anchors. Refit once.
        if f:GetParent()~=clip then error("native window moved on show") end
        noFade()
        local fitted,reason=fit()
        if not fitted then error(reason) end
    end)
    if moved then return true end
    restore()
    return false,tostring(err)
end
local function focus(id,x,y,zoom,key)
    local f=state.f
    if state.key==key then return true end
    local ok,err=pcall(function()
        if f:GetMapID()~=id then f:SetMapID(id) end
        if f:GetMapID()~=id then error("map ID rejected") end
        if f.ResetZoom then f:ResetZoom(true) end
        if x and y then
            if f.InstantPanAndZoom and f.GetScaleForMinZoom and f.GetScaleForMaxZoom then
                local min,max=C.number(f:GetScaleForMinZoom()),C.number(f:GetScaleForMaxZoom())
                if min and max and min>0 and max>=min then
                    f:InstantPanAndZoom(math.min(max,min*(zoom or 1)),x/100,y/100,true)
                elseif f.PanTo then f:PanTo(x/100,y/100) end
            elseif f.PanTo then f:PanTo(x/100,y/100) end
        end
    end)
    if ok then state.key=key; return true end
    failure="map navigation rejected"
    restore()
    return false
end
function C.syncWorldMap(id,x,y,zoom,key,surface)
    local slot=slots[surface or "guide"]
    if not slot then return false end
    if slot~=activeSlot then
        if not restore() then return false end
        activeSlot=slot
        box,preview,clip=slot.box,slot.preview,slot.clip
        failure=nil
    end
    if not box or not C.db or C.db.worldMapMode=="custom" or not id then restore(); return false end
    if not box:IsVisible() then return false end
    if combat() then return C.nativeWorldMapActive() end
    if state then
        local f=state.f
        local p,relative=f:GetPoint()
        if f:GetParent()~=clip or p~="CENTER" or relative~=clip or not f:IsShown() then
            failure="window changed externally"
            restore()
            return false
        end
        if state.blackout and safe(state.blackout) and state.blackout:IsShown() then pcall(state.blackout.Hide,state.blackout) end
        noFade()
        local ok,fitted=pcall(fit)
        if not ok or not fitted then failure="canvas resize rejected"; restore(); return false end
    elseif failure then return false
    else
        local checked,ok,reason=pcall(attempt)
        if not checked then reason,ok=ok,false; restore() end
        if not ok then
            failure=C.text(reason,"dock rejected"):gsub("^.-:%d+: ","")
            return false
        end
    end
    if not state then return false end
    state.w,state.h=box:GetWidth(),box:GetHeight()
    return focus(id,x,y,zoom,key) and C.nativeWorldMapActive()
end
function C.zoomNativeWorldMap(delta)
    if not C.nativeWorldMapActive() then return false end
    if combat() then return true end
    local f=state.f
    local fn=delta>0 and f.ZoomIn or f.ZoomOut
    if fn then pcall(fn,f) end
    return true
end
