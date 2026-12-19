-- Optional native world map for Guide and Map. Reuse the live singleton and its
-- registered providers; never copy pins, providers, or secure controls.
local _, C = ...
local box,preview,clip,state,failure,activeSlot,pendingCamera
local slots={}
local OWNER="ThorCompanion"
local MAX_REPAIRS=4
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
    local debug=CreateFrame("Frame",nil,parent)
    debug:SetPoint("TOPLEFT",parent,"TOPLEFT",0,0)
    debug:SetSize(parent:GetWidth(),88)
    debug:SetFrameStrata("TOOLTIP")
    C.fill(debug,0,0,0,.82)
    local label=C.label(debug,13)
    label:SetPoint("TOPLEFT",4,-4); label:SetPoint("BOTTOMRIGHT",-4,4)
    label:SetJustifyH("LEFT"); label:SetJustifyV("TOP")
    debug:Hide()
    slots[surface or "guide"]={box=parent,preview=art,clip=frame,debug=debug,debugText=label}
end
-- Hide navigation/toolbar chrome only on the small Guide viewport.
-- Keep pins, quest areas, route lines, player arrow and map interaction.
local function openMapModule()
    local om=_G.OpenMap
    if om and type(om.GetModule)=="function" then
        local ok,mod=pcall(om.GetModule,om,"worldmap")
        if ok then return mod end
    end
end
local function guideChrome()
    if not state or activeSlot~=slots.guide or combat() then return end
    local f=state.f
    state.guideChrome=state.guideChrome or {}
    local function hide(frame)
        if safe(frame) and frame.IsShown and frame.Hide and frame:IsShown() then
            local ok=pcall(frame.Hide,frame)
            if ok then state.guideChrome[frame]=true end
        end
    end
    hide(f.NavBar)
    hide(f.WorldMapTrackingOptionsButton or _G.WorldMapTrackingOptionsButton)
    hide(f.WorldMapTrackingPinButton or _G.WorldMapTrackingPinButton)
    hide(f.SidePanelToggle)
    for _,overlay in ipairs(f.overlayFrames or {}) do
        -- Native pin-placement control is an overlay, not a data-provider pin.
        if (overlay.SetActive and overlay.ActiveTexture) or (overlay.IsObjectType and overlay:IsObjectType("Button")) then hide(overlay) end
    end
    local border=f.BorderFrame
    if border then
        hide(border.CloseButton)
        hide(border.MaximizeMinimizeFrame)
    end
    local mod=openMapModule()
    if mod and type(mod.padRoots)=="table" then
            for i,frame in ipairs(mod.padRoots) do
                if frame.GetParent and frame:GetParent()==f then
                    if frame.main and frame.arrow and frame.favs then hide(frame) end
                    if frame==_G.OpenMapMenu and i>=4 then
                        -- Panel.lua registers toggle, tray arrow, favorites and menu together.
                        for j=i-3,i do
                            local button=mod.padRoots[j]
                            if button.GetParent and button:GetParent()==f then hide(button) end
                        end
                    end
                end
            end
    end
    -- Direct map chrome, not canvas pins. The controller crosshair's
    -- four line textures and the quest-spawn legend are separate widgets.
    local api=_G.OpenMapAPI
    local canvas=api and api.GetPadMap and api.GetPadMap()
    local function scan(parent,depth)
        if not parent or not parent.GetChildren or depth>2 then return end
        for _,child in ipairs({parent:GetChildren()}) do
            if child~=f.ScrollContainer and child~=(f.ScrollContainer and f.ScrollContainer.Child) and child~=canvas and safe(child) then
                if child.diamond and type(child.lines)=="table" and #child.lines==4 then
                    for _,line in ipairs(child.lines) do hide(line) end
                end
                local legend=false
                if child.GetRegions then
                    for _,r in ipairs({child:GetRegions()}) do
                        if r.GetText and C.text(r:GetText()):gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r",""):lower():match("^%s*quest spawns%s*$") then legend=true; break end
                    end
                end
                if legend then hide(child)
                else
                    local name=child.GetName and child:GetName() or ""
                    local button=child.IsObjectType and child:IsObjectType("Button")
                    local point,relative,rp
                    if button and child.GetPoint then point,relative,rp=child:GetPoint() end
                    local corner=relative==f or relative==f.ScrollContainer or relative==f.NavBar
                    if button and depth==0
                        and (name:lower():find("map",1,true) or name:lower():find("questie",1,true)
                        or (corner and (point=="TOPLEFT" or rp=="TOPLEFT"))) then
                        hide(child)
                    end
                    -- Never traverse the provider's painted canvas.
                    if depth<2 and not (child.IsObjectType and child:IsObjectType("Button")) then scan(child,depth+1) end
                end
            end
        end
    end
    scan(f,0)
    -- Blizzard attaches some overlay widgets to the ScrollContainer itself.
    scan(f.ScrollContainer,0)
end
local function restore()
    pendingCamera=nil
    if not state then return true end
    if combat() or not safe(state.f) then return false end
    local old=state
    local f=old.f
    local ok=pcall(function()
        f:Hide()
        if old.guideChrome then
            for frame in pairs(old.guideChrome) do
                if safe(frame) then pcall(frame.Show,frame) end
            end
        end
        if old.bufferChanged and f.SetIsFrameBuffer then pcall(f.SetIsFrameBuffer,f,old.buffer) end
        if old.blackout and safe(old.blackout) then old.blackout:SetShown(old.blackoutShown) end
        f:SetParent(old.parent)
        f:SetScale(old.scale)
        f:SetSize(old.width,old.height)
        if old.clamped~=nil and f.SetClampedToScreen then f:SetClampedToScreen(old.clamped) end
        f:ClearAllPoints()
        for _,p in ipairs(old.points) do f:SetPoint(unpack(p)) end
        f:SetFrameStrata(old.strata)
        f:SetFrameLevel(old.level)
        f:SetAlpha(old.alpha)
        if old.hitInsets and f.SetHitRectInsets then pcall(f.SetHitRectInsets,f,unpack(old.hitInsets)) end
        if old.mouse~=nil and f.EnableMouse then pcall(f.EnableMouse,f,old.mouse) end
        if old.canvas and safe(old.canvas) then
            local s=old.canvas
            s:ClearAllPoints()
            s:SetSize(old.canvasW,old.canvasH)
            for _,p in ipairs(old.canvasPoints) do s:SetPoint(unpack(p)) end
        end
        if old.map and f.SetMapID then pcall(f.SetMapID,f,old.map) end
        if old.canvas and old.canvas.OnCanvasSizeChanged then pcall(old.canvas.OnCanvasSizeChanged,old.canvas) end
    end)
    if ok then
        if activeSlot then activeSlot.debug:Hide() end
        if old.hold then pcall(old.hold,OWNER,false) end
        state=nil; presentation(false)
    end
    return ok
end
function C.releaseWorldMap()
    if restore() then failure=nil; return true end
    return false
end
function C.nativeWorldMapActive()
    return state~=nil and clip and clip:IsVisible() and state.f:IsVisible()
end
local function geometry(f)
    if not f then return "-" end
    local ok,w,h,s,x,y=pcall(function()
        local x,y
        if f.GetCenter then x,y=f:GetCenter() end
        return C.number(f:GetWidth()),C.number(f:GetHeight()),C.number(f:GetEffectiveScale()),C.number(x),C.number(y)
    end)
    if not ok or not w or not h or not s then return "?" end
    return string.format("%.0fx%.0f s%.2f @%.0f,%.0f",w*s,h*s,s,(x or 0)*s,(y or 0)*s)
end
function C.worldMapDebug()
    if not activeSlot then return end
    local enabled=C.db and C.db.worldMapDebug==true
    activeSlot.debug:SetShown(enabled)
    if enabled then
        local f=state and state.f
        local buffer="?"
        if f and f.IsFrameBuffer then
            local ok,v=pcall(f.IsFrameBuffer,f)
            if ok then buffer=tostring(v) end
        end
        activeSlot.debug:SetWidth(box:GetWidth())
        activeSlot.debugText:SetText("Slot "..geometry(clip).."\nMap "..geometry(f).."\nCanvas "..geometry(state and state.canvas).."\nBuffer "..buffer.." | "..(failure or "live"))
    end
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
local function holdOpenMap()
    local api=_G.OpenMapAPI
    if not state.hold and api and type(api.HoldWindow)=="function" then
        local ok=pcall(api.HoldWindow,OWNER,true)
        if ok then state.hold=api.HoldWindow end
    end
end
local function centered(f,rel)
    local p,r,rp,x,y=f:GetPoint()
    return f:GetNumPoints()==1 and p=="CENTER" and r==rel and rp=="CENTER"
        and (x or 0)==0 and (y or 0)==0
end
-- Blizzard's frame buffer and window manager also need a correctly sized
-- outer window. Keep the viewport and window in the same coordinate space.
local function placeWindow()
    local f=state.f
    if not safe(f) or not safe(state.canvas) then return false,"protected map" end
    if state.bufferChanged and f.IsFrameBuffer and f:IsFrameBuffer() then pcall(f.SetIsFrameBuffer,f,false) end
    local changed=f:GetParent()~=clip or not centered(f,clip) or math.abs(f:GetScale()-1)>.001
    if f:GetParent()~=clip then f:SetParent(clip) end
    if f:GetScale()~=1 then f:SetScale(1) end
    if f.IsClampedToScreen and f.SetClampedToScreen and f:IsClampedToScreen() then
        f:SetClampedToScreen(false); changed=true
    end
    if not centered(f,clip) then f:ClearAllPoints(); f:SetPoint("CENTER",clip,"CENTER",0,0) end
    local hs,fs=C.number(clip:GetEffectiveScale()),C.number(f:GetEffectiveScale())
    if not hs or not fs or hs<=0 or fs<=0 then return false,"window scale unavailable" end
    local w,h=box:GetWidth()*hs/fs,box:GetHeight()*hs/fs
    if w<1 or h<1 then return false,"window size unavailable" end
    -- Give the frame room for its canvas plus native title/side chrome;
    -- the clipped scroll container below gets the exact viewport size.
    w,h=w+6,h+70
    if math.abs(f:GetWidth()-w)>.5 or math.abs(f:GetHeight()-h)>.5 then
        f:SetSize(w,h); changed=true
    end
    -- Clip the outer shell's hit rectangle to the real canvas, rather than
    -- giving decorative title/resize chrome a hit surface beyond the dock.
    if state.hitInsets and f.SetHitRectInsets then pcall(f.SetHitRectInsets,f,3,3,35,35) end
    -- The native canvas and OpenMap's own view still accept input themselves.
    -- The outer window is just a docked shell, not a draggable mouse target.
    if state.mouse~=nil and f.IsMouseEnabled and f:IsMouseEnabled() then pcall(f.EnableMouse,f,false) end
    if f:GetFrameStrata()~="MEDIUM" then f:SetFrameStrata("MEDIUM") end
    if f:GetFrameLevel()~=clip:GetFrameLevel()+1 then f:SetFrameLevel(clip:GetFrameLevel()+1) end
    return true,changed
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
    local changed=not centered(s,clip) or math.abs(mw-w)>.5 or math.abs(mh-h)>.5
    if clip:GetWidth()~=vw or clip:GetHeight()~=vh then clip:SetSize(vw,vh) end
    if changed then
        s:ClearAllPoints(); s:SetPoint("CENTER",clip,"CENTER",0,0)
        s:SetSize(w,h)
        -- Native MapCanvas rebuilds its zoom levels from its viewport.
        if s.OnCanvasSizeChanged then
            local ok=pcall(s.OnCanvasSizeChanged,s)
            if not ok then return false,"native zoom refit failed" end
        end
        state.key=nil
    end
    state.w,state.h=vw,vh
    return true,changed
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
        width=f:GetWidth(),height=f:GetHeight(),clamped=f.IsClampedToScreen and f:IsClampedToScreen(),repairs=0,
        blackout=f.BlackoutFrame,blackoutShown=f.BlackoutFrame and f.BlackoutFrame:IsShown(),
        canvasPoints=points(f.ScrollContainer),canvasW=f.ScrollContainer:GetWidth(),canvasH=f.ScrollContainer:GetHeight()}
    if f.GetHitRectInsets and f.SetHitRectInsets then
        local ok,l,r,t,b=pcall(f.GetHitRectInsets,f)
        if ok and C.number(l) and C.number(r) and C.number(t) and C.number(b) then old.hitInsets={l,r,t,b} end
    end
    if f.IsMouseEnabled and f.EnableMouse then
        local ok,v=pcall(f.IsMouseEnabled,f)
        if ok and type(v)=="boolean" then old.mouse=v end
    end
    state=old
    local moved,err=pcall(function()
        clip:SetSize(box:GetWidth(),box:GetHeight())
        holdOpenMap()
        -- WorldMapFrame is declared frameBuffer="true" in Blizzard's XML.
        -- Its independent compositor can retain the original viewport when
        -- the map is moved outside UIParent's primary-screen rectangle.
        -- Opt out only while docked; keep all native providers/rendering.
        if f.IsFrameBuffer and f.SetIsFrameBuffer then
            local ok,original=pcall(f.IsFrameBuffer,f)
            if ok and original==true then
                old.buffer=true
                old.bufferChanged=pcall(f.SetIsFrameBuffer,f,false)
            end
        end
        -- OnShow sizes the maximized map against its parent and may call the
        -- UI panel manager. Let that finish with the original parent first.
        f:Show()
        if old.blackout and safe(old.blackout) then old.blackout:Hide() end
        presentation(true)
        local placed,reason=placeWindow()
        if not placed then error(reason) end
        noFade()
        local fitted,reason=fit()
        if not fitted then error(reason) end
    end)
    if moved then return true end
    restore()
    return false,tostring(err)
end
local function openMapKind()
    local api=_G.OpenMapAPI
    if api and type(api.Showing)=="function" then
        local ok,kind=pcall(api.Showing)
        if ok and (kind=="stitched" or kind=="pad") then return kind end
    end
end
function C.worldMapProvider()
    local kind=openMapKind()
    local mod=kind=="pad" and openMapModule()
    return kind and "OpenMap" or "Native",kind,mod and type(mod.ShowNow)=="function" and C.db.worldMapFollow==true
end
-- OpenMap 0.8.19.1 exposes the controller view's own ShowNow, FitZoom
-- and ViewHalfExtents on its worldmap module. These never write Blizzard's
-- hidden gamepad canvas. Guard them so other versions can keep manual pan.
local function focusOpenMap(kind,id,x,y,zoom,tracking)
    local api=_G.OpenMapAPI
    if not api or not api.WorldFromMap then return false end
    local mod=openMapModule()
    local function world(mid,mx,my)
        if not mid or not mx or not my then return end
        local u,v=api.WorldFromMap(mid,mx/100,my/100)
        return C.number(u),C.number(v)
    end
    local u,v=world(id,x or 50,y or 50)
    local l,t=world(id,0,0)
    local r,b=world(id,100,100)
    if not (u and v and l and t and r and b) and tracking then
        id=tracking.playerMap
        u,v=world(id,tracking.px,tracking.py)
        l,t=world(id,0,0)
        r,b=world(id,100,100)
    end
    if not (u and v and l and t and r and b) then return false end
    local extent=math.max(math.abs(r-l),math.abs(b-t))
    if extent<=0 then return false end
    local fit=mod and mod.FitZoom and C.number(mod.FitZoom(id))
    local z=(fit and fit>0 and fit or 1/extent)*(zoom or 1)
    if tracking then
        local pu,pv=world(tracking.playerMap,tracking.px,tracking.py)
        local tu,tv=world(tracking.targetMap,tracking.tx,tracking.ty)
        if pu and pv then
            u,v=pu,pv
            if tu and tv and mod and mod.ViewHalfExtents then
                u,v=(pu+tu)/2,(pv+tv)/2
                local hu,hv=mod.ViewHalfExtents(1)
                hu,hv=C.number(hu),C.number(hv)
                if hu and hv and hu>0 and hv>0 then
                    -- Fit both points, with 20% breathing room on every edge.
                    local dx,dy=math.abs(pu-tu),math.abs(pv-tv)
                    z=math.min(z,dx>0 and 1.6*hu/dx or z,dy>0 and 1.6*hv/dy or z)
                end
            end
        end
    end
    z=math.max(1,z)
    if kind=="pad" then
        if mod and type(mod.ShowNow)=="function" then mod.ShowNow(u,v,z); return true end
        return false
    end
    if api.ShowWorld then return api.ShowWorld(u,v,z) end
    return false
end
-- Programmatic pad-camera changes are deferred to an ordinary OnUpdate.
-- Never run unfamiliar third-party view mutations inside a hardware tap.
function C.invalidateWorldMapCamera()
    pendingCamera=nil
    if state then state.key=nil end
end
function C.worldMapCameraTick()
    local request=pendingCamera
    pendingCamera=nil
    if not request or state~=request.owner or combat() or not C.nativeWorldMapActive()
        or C.db.worldMapFollow~=true or openMapKind()~="pad" then return end
    pcall(focusOpenMap,"pad",request.id,request.x,request.y,request.zoom,request.tracking)
end
local function focus(id,x,y,zoom,key,tracking)
    local f=state.f
    local kind=openMapKind()
    key=key..":"..tostring(kind)
    if state.key==key then return true end
    local ok,err=pcall(function()
        if kind=="pad" then
            if C.db.worldMapFollow==true then
                pendingCamera={owner=state,id=id,x=x,y=y,zoom=zoom,tracking=tracking}
            end
            return -- never mutate hidden Blizzard map
        end
        if kind=="stitched" then
            local worked,result=pcall(focusOpenMap,kind,id,x,y,zoom,tracking)
            if worked and result then return end
        end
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
function C.syncWorldMap(id,x,y,zoom,key,surface,tracking)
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
        if not f:IsShown() then
            failure="native window closed"; restore(); return false
        end
        holdOpenMap()
        local viewportChanged=state.w~=box:GetWidth() or state.h~=box:GetHeight()
        local ok,placed,moved=pcall(placeWindow)
        if not ok or not placed then
            failure=ok and moved or "window placement rejected"; restore(); return false
        end
        if state.blackout and safe(state.blackout) and state.blackout:IsShown() then pcall(state.blackout.Hide,state.blackout) end
        noFade()
        local ok,fitted,resized=pcall(fit)
        if not ok or not fitted then failure=ok and resized or "canvas resize rejected"; restore(); return false end
        if (moved or resized) and not viewportChanged then
            state.repairs=state.repairs+1
            if state.repairs>MAX_REPAIRS then
                failure="another addon keeps resizing map"; restore(); return false
            end
        else
            state.repairs=0
        end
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
    local active=focus(id,x,y,zoom,key,tracking) and C.nativeWorldMapActive()
    if active then pcall(guideChrome) end
    C.worldMapDebug()
    return active
end
function C.zoomNativeWorldMap(delta)
    if not C.nativeWorldMapActive() then return false end
    if combat() then return true end
    local api=_G.OpenMapAPI
    local kind=openMapKind()
    if kind=="stitched" and api.GetView and api.ShowWorld then
        local ok,u,v,z=pcall(api.GetView)
        if ok and C.number(u) and C.number(v) and C.number(z) then
            local moved,yes=pcall(api.ShowWorld,u,v,math.max(1,z*(delta>0 and 1.4 or 1/1.4)))
            if moved and yes then return true end
        end
    elseif kind=="pad" then
        -- No public programmatic pad-view zoom. Touch/scroll on the actual map.
        return true
    end
    local f=state.f
    local fn=delta>0 and f.ZoomIn or f.ZoomOut
    if fn then pcall(fn,f) end
    return true
end
