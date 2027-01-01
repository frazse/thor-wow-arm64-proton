-- Experimental opt-in mode. Keep the base UI at its normal size and origin,
-- and move only explicitly managed frames. No global method replacement.
local _, bootstrap = ...
function bootstrap.StartSelective(...)
local _, ns = ...
local db = ThorSplitDB
local V = db.mode=="v2" and ns.V2
local canvas = V and V.initialize() or UIParent
local key = V and "v2" or "selective"
db[key] = db[key] or {}
local cfg = db[key]
cfg.profiles = cfg.profiles or { Default = {} }
cfg.active = cfg.active or "Default"
if not cfg.profiles[cfg.active] then cfg.profiles[cfg.active] = {} end
if cfg.enabled == nil then cfg.enabled = true end
if V then V.screens = cfg.screens end
local function profile() return cfg.profiles[cfg.active] end
local function say(msg) print((V and "|cff66ccffThorSplit v2:|r " or "|cff66ccffThorSplit Selective:|r ")..msg) end
local function combat() return InCombatLockdown() end
local function safeNumber(n, fallback, low, high)
    n = tonumber(n)
    if not n or n ~= n or n == math.huge or n == -math.huge then return fallback end
    return math.max(low, math.min(high, n))
end

-- Bounds use UIParent units with bottom-left origin. Both boxes match viewer's crop.
local function bounds(w, h, physicalW, physicalH, screen)
    if physicalW / physicalH > 2 then
        local split = w * (physicalH * 16 / 9 / physicalW)
        if screen == "top" then return 0, split, 0, h end
        return split, w, 0, h
    end
    local split = h * (1 - physicalW * 9 / 16 / physicalH)
    if screen == "top" then return 0, w, split, h end
    return 0, w, 0, split
end
ns.SelectiveBounds = bounds
local function screenBounds(screen)
    if V then return V.rect(screen) end
    local pw, ph = GetPhysicalScreenSize()
    if not pw or not ph or pw <= 0 or ph <= 0 then return end
    return bounds(UIParent:GetWidth(), UIParent:GetHeight(), pw, ph, screen)
end

-- Keep the marker in the actual full-size UIParent, not an implicitly
-- anchored parentless frame. Use the measured canvas-to-pixel ratio.
local marker, markerLeft, markerRight
local function mark(on)
    if not on then
        if marker then marker:Hide() end
        return true
    end
    local pw,ph = GetPhysicalScreenSize()
    local uw,uh = canvas:GetWidth(),canvas:GetHeight()
    if not pw or not ph or pw<=0 or ph<=0 or not uw or not uh or uw<=0 or uh<=0 then
        if marker then marker:Hide() end
        return false
    end
    if not marker then
        marker = CreateFrame("Frame", "ThorSplitSelectiveMarker", canvas)
        marker:SetFrameStrata("TOOLTIP")
        markerLeft = marker:CreateTexture(nil, "OVERLAY")
        markerLeft:SetColorTexture(1, 0, 1, 1)
        markerLeft:SetPoint("TOPLEFT")
        markerRight = marker:CreateTexture(nil, "OVERLAY")
        markerRight:SetColorTexture(0, 1, 0, 1)
        markerRight:SetPoint("TOPRIGHT")
        marker:Hide()
    end
    local x,y=4*uw/pw,4*uh/ph
    marker:SetScale(1)
    marker:SetSize(2*x,y)
    markerLeft:SetSize(x,y)
    markerRight:SetSize(x,y)
    marker:ClearAllPoints()
    marker:SetPoint("BOTTOMRIGHT", canvas, "BOTTOMRIGHT", 0, 0)
    marker:SetShown(true)
    return true
end

local worldResult="not applied yet"
local function world()
    if combat() then return false,"combat" end
    if V then
        if not cfg.enabled then V.reset(); mark(false); return true,"off" end
        local ok,reason=V.layout()
        if not ok then return false,reason end
        if not mark(true) then return false,"marker not ready" end
        return true,"split"
    end
    if not cfg.enabled then
        WorldFrame:ClearAllPoints()
        WorldFrame:SetAllPoints()
        mark(false)
        return true,"off"
    end
    local pw, ph = GetPhysicalScreenSize()
    if not pw or not ph or pw <= 0 or ph <= 0 then return false,"physical screen not ready" end
    -- Derive the original full canvas without first resetting WorldFrame.
    -- Its size may still reflect the previous anchors immediately after a reload.
    local uw,uh=UIParent:GetWidth(),UIParent:GetHeight()
    local ue,we=UIParent:GetEffectiveScale(),WorldFrame:GetEffectiveScale()
    if not uw or not uh or uw<=0 or uh<=0 or not ue or not we or ue<=0 or we<=0 then
        return false,"UI canvas not ready"
    end
    local w,h=uw*ue/we,uh*ue/we
    local l,r,b,t=bounds(w,h,pw,ph,"top")
    WorldFrame:ClearAllPoints()
    WorldFrame:SetPoint("TOPLEFT", UIParent, "TOPLEFT",0,0)
    WorldFrame:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT",r-w,b)
    if not mark(true) then return false,"marker not ready" end
    return true,"split"
end

local function applyWorld()
    local ok,done,reason=pcall(world)
    if not ok then
        worldResult=tostring(done)
    else
        worldResult=reason or "unknown"
    end
    if not ok or not done then
        mark(false)
        if V and not combat() then pcall(V.reset) end
        return false
    end
    return true
end

local function eligible(name)
    local f = type(name) == "string" and _G[name]
    if not f or f == UIParent or f == WorldFrame or f == marker or name:find("^ThorSplit") then
        return nil, "not available (or a root frame)"
    end
    if type(f) ~= "table" or not f.GetObjectType or not f.SetPoint or not f.GetEffectiveScale
        or not f.GetScale or not f.SetScale or not f.GetNumPoints or not f.GetWidth then
        return nil, "not a movable frame"
    end
    if f.IsForbidden and f:IsForbidden() then return nil, "forbidden frame" end
    if f.IsProtected and f:IsProtected() then return nil, "protected frame; use WoW Edit Mode" end
    if not f.GetParent then return nil, "not a frame" end
    local p = f
    for _=1,30 do
        if p == UIParent then return f end
        if p == WorldFrame or not p or not p.GetParent then break end
        p = p:GetParent()
    end
    return nil, "not a UIParent descendant"
end

local original, applied, pending = {}, {}, false
local function snapshot(f)
    local points = {}
    for i=1,f:GetNumPoints() do points[i] = {f:GetPoint(i)} end
    local state={ points=points, scale=f:GetScale() }
    if V and f.IsClampedToScreen then state.clamped=f:IsClampedToScreen() end
    return state
end
local function restore(name)
    local f, prev = eligible(name), original[name]
    if not f or not prev or combat() then return end
    local ok = pcall(function()
        if prev.clamped~=nil then f:SetClampedToScreen(prev.clamped) end
        f:SetScale(prev.scale)
        f:ClearAllPoints()
        for _, p in ipairs(prev.points) do f:SetPoint(unpack(p)) end
    end)
    if ok then original[name], applied[name] = nil, nil end
end
local function restoreAll()
    for name in pairs(original) do restore(name) end
end

-- A requested scale is relative to the frame's native scale. Fit oversized
-- frames to the chosen display, and clamp the center using physical dimensions.
local function centerIn(l,r,b,t,x,y,w,h)
    local hw, hh = math.min(w/2,(r-l)/2), math.min(h/2,(t-b)/2)
    return math.max(l+hw,math.min(r-hw,l+x*(r-l))),
           math.max(b+hh,math.min(t-hh,b+y*(t-b)))
end
ns.SelectiveCenter = centerIn
local function place(name, entry)
    if combat() or not cfg.enabled then return false, "not available now" end
    local f, err = eligible(name)
    if not f then return false, err end
    local l,r,b,t = screenBounds(entry.screen)
    if not l or r<=l or t<=b then return false, "display not ready" end
    local fw, fh = f:GetWidth(), f:GetHeight()
    if not fw or not fh or fw<=0 or fh<=0 then return false, "frame size not ready" end
    local home = original[name] or snapshot(f)
    original[name] = home
    local before = snapshot(f)
    if V then V.writing=true end
    local ok, problem = pcall(function()
        local ue = UIParent:GetEffectiveScale()
        f:SetScale(home.scale * safeNumber(entry.scale,1,.25,3))
        local k = f:GetEffectiveScale()/ue
        local fit = math.min(1,(r-l)/(fw*k),(t-b)/(fh*k))
        if fit < 1 then f:SetScale(f:GetScale()*fit); k=f:GetEffectiveScale()/ue end
        if V then V.position(f,entry,k,fw,fh); return end
        local cx,cy = centerIn(l,r,b,t,safeNumber(entry.x,.5,0,1),safeNumber(entry.y,.5,0,1),fw*k,fh*k)
        f:ClearAllPoints()
        f:SetPoint("CENTER", UIParent, "BOTTOMLEFT", cx/k, cy/k)
    end)
    if not ok then
        pcall(function()
            if before.clamped~=nil then f:SetClampedToScreen(before.clamped) end
            f:SetScale(before.scale); f:ClearAllPoints()
            for _, p in ipairs(before.points) do f:SetPoint(unpack(p)) end
        end)
        if V then V.writing=false end
        return false, tostring(problem)
    end
    if V then
        V.writing=false
        pcall(V.watch,f,name,function(n)
            local e=profile()[n]
            if not e or not cfg.enabled or _G[n]~=f then return end
            if combat() then pending=true; return end
            pcall(place,n,e)
        end)
    end
    applied[name]=true
    return true
end
local function applyNew(force)
    if combat() then pending = true; return end
    if not cfg.enabled then return end
    for name, entry in pairs(profile()) do
        if type(entry)=="table" and (entry.screen=="top" or entry.screen=="bottom") and (force or not applied[name]) then
            pcall(place,name,entry)
        end
    end
end
local function assign(name, screen, x, y, scale, point, dx, dy)
    if combat() then say("leave combat first"); return end
    local f, err = eligible(name)
    if not f then say(name..": "..err); return end
    local prev = profile()[name]
    local entry = {screen=screen,x=safeNumber(x,.5,0,1),y=safeNumber(y,.5,0,1),scale=safeNumber(scale,prev and prev.scale or 1,.25,3)}
    if point then entry.point,entry.dx,entry.dy=point,dx,dy end
    local ok, reason = place(name,entry)
    if not ok then say(name..": "..tostring(reason)); return end
    profile()[name]=entry
    say(name.." → "..screen)
end
local function remove(name)
    if combat() then say("leave combat first"); return end
    restore(name)
    profile()[name]=nil
    say(name.." returned to addon control; /reload if needed")
end

-- Explicit selection and a small in-game panel. The panel never overlaps or
-- hooks the selected addon's input handlers. Use normal addon/Edit Mode for
-- unmanaged frames and the controls below for managed ones.
local panel, nameBox, xBox, yBox, scaleBox, profileBox, status
local mover
local function selectedName() return nameBox:GetText():match("^%s*(.-)%s*$") end
local function refreshPanel()
    if not panel then return end
    local name=selectedName()
    local e=profile()[name]
    status:SetText("Profile: "..cfg.active.."  |  "..(e and e.screen or "native"))
    xBox:SetText(tostring(e and e.x or .5))
    yBox:SetText(tostring(e and e.y or .5))
    scaleBox:SetText(tostring(e and e.scale or 1))
end
local function changeProfile(name)
    if combat() then say("leave combat first"); return end
    if not name or not name:match("^[%w_%-]+$") or #name>32 then say("profile: use 1–32 letters, numbers, underscores or hyphens"); return end
    restoreAll()
    cfg.profiles[name]=cfg.profiles[name] or {}
    cfg.active=name
    applyNew(true)
    refreshPanel()
    say("profile "..name)
end

local function pick()
    if combat() then say("leave combat first"); return end
    if panel then panel:Hide() end
    say("Hover the desired frame (mouse or touch cursor) in 4 seconds.")
    C_Timer.After(4,function()
        if combat() then return end
        local f
        if GetMouseFoci then
            local a={GetMouseFoci()}
            f=type(a[1])=="table" and not a[1].GetObjectType and a[1][1] or a[1]
        elseif GetMouseFocus then f=GetMouseFocus() end
        local picked
        for _=1,25 do
            if not f or f==UIParent or f==WorldFrame then break end
            local n=f.GetName and f:GetName()
            if n and eligible(n) then picked=n; break end
            f=f.GetParent and f:GetParent()
        end
        if panel then panel:Show() end
        if picked then
            nameBox:SetText(picked); refreshPanel(); say("selected "..picked)
        else say("no eligible named frame under cursor; try /fstack or enter its name") end
    end)
end

-- Drag a temporary outline, not the underlying addon's frame. No persistent
-- mouse capture, no hooks on other addons, no drag allowed in combat.
local function dragSelected()
    if combat() then say("leave combat first"); return end
    local name=selectedName()
    local f, err=eligible(name)
    if not f then say(name..": "..err); return end
    if not f:IsVisible() then say("show the frame first"); return end
    local cx,cy=f:GetCenter()
    if not cx then say("frame position not ready"); return end
    local ue=UIParent:GetEffectiveScale()
    local k=f:GetEffectiveScale()/ue
    cx,cy=cx*k-(UIParent:GetLeft() or 0),cy*k-(UIParent:GetBottom() or 0)
    if not mover then
        mover=CreateFrame("Frame","ThorSplitSelectiveMover",UIParent,"BackdropTemplate")
        mover:SetFrameStrata("TOOLTIP"); mover:EnableMouse(true)
        mover:SetBackdrop({bgFile="Interface/Buttons/WHITE8X8",edgeFile="Interface/Buttons/WHITE8X8",edgeSize=2})
        mover:SetBackdropColor(.1,.4,.7,.25); mover:SetBackdropBorderColor(.3,.8,1,1)
        local label=mover:CreateFontString(nil,"OVERLAY","GameFontNormalLarge")
        label:SetPoint("CENTER"); label:SetText("Drag • right-click to cancel")
        mover:SetClampedToScreen(not V)
    end
    local w,h=f:GetWidth()*k,f:GetHeight()*k
    mover:SetSize(math.max(30,w),math.max(24,h))
    local function position()
        mover:ClearAllPoints()
        mover:SetPoint("CENTER",UIParent,"BOTTOMLEFT",cx,cy)
    end
    local function close(save)
        mover:SetScript("OnUpdate",nil); mover:Hide()
        if save and not combat() then
            local l,r,b,t=screenBounds("top")
            if l then
                local screen=(cx>=l and cx<=r and cy>=b and cy<=t) and "top" or "bottom"
                l,r,b,t=screenBounds(screen)
                if r>l and t>b then
                    local e=profile()[name]
                    assign(name,screen,(cx-l)/(r-l),(cy-b)/(t-b),e and e.scale or 1)
                end
            end
        end
        panel:Show(); refreshPanel()
    end
    mover:SetScript("OnMouseDown",function(_,button)
        if button=="RightButton" then close(false); return end
        if button~="LeftButton" or combat() then return end
        local x0,y0=GetCursorPosition()
        local startX,startY=cx,cy
        mover:SetScript("OnUpdate",function()
            if combat() then close(false); return end
            local x,y=GetCursorPosition()
            cx,cy=startX+(x-x0)/ue,startY+(y-y0)/ue
            position()
            if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then close(true) end
        end)
    end)
    mover:SetScript("OnMouseUp",function(_,button)
        if button=="LeftButton" then close(true) end
    end)
    panel:Hide(); position(); mover:Show()
    say("Drag the blue outline; right-click it to cancel.")
end

local function buildPanel()
    if panel then panel:Show(); return end
    panel=CreateFrame("Frame","ThorSplitSelectivePanel",UIParent,"BackdropTemplate")
    panel:SetSize(380,310); panel:SetPoint("TOPLEFT",WorldFrame,"TOPLEFT",12,-12)
    panel:SetFrameStrata("DIALOG"); panel:EnableMouse(true)
    panel:SetBackdrop({bgFile="Interface/Buttons/WHITE8X8",edgeFile="Interface/Buttons/WHITE8X8",edgeSize=1})
    panel:SetBackdropColor(.045,.065,.09,.97); panel:SetBackdropBorderColor(.3,.55,.72,1)
    local function label(s,x,y)
        local f=panel:CreateFontString(nil,"OVERLAY","GameFontNormal")
        f:SetPoint("TOPLEFT",x,y); f:SetText(s); return f
    end
    local function input(x,y,w,initial)
        local f=CreateFrame("EditBox",nil,panel,"InputBoxTemplate")
        f:SetSize(w,26); f:SetPoint("TOPLEFT",x,y); f:SetAutoFocus(false); f:SetText(initial)
        f:SetScript("OnEscapePressed",function(self) self:ClearFocus() end)
        f:SetScript("OnEnterPressed",function(self) self:ClearFocus() end)
        return f
    end
    local function button(s,x,y,w,fn)
        local f=CreateFrame("Button",nil,panel,"UIPanelButtonTemplate")
        f:SetSize(w,28); f:SetPoint("TOPLEFT",x,y); f:SetText(s); f:SetScript("OnClick",fn); return f
    end
    label(V and "ThorSplit v2" or "ThorSplit — Selective layout",14,-12)
    button("Close",302,-6,66,function() panel:Hide() end)
    label("Frame name",14,-43)
    nameBox=input(18,-63,250,"PolestarGuideFrame")
    nameBox:SetScript("OnEditFocusLost",refreshPanel)
    button("Pick",280,-62,86,pick)
    label("X (0–1)",14,-99); label("Y (0–1)",112,-99); label("Scale",211,-99)
    xBox=input(18,-119,80,"0.5"); yBox=input(116,-119,80,"0.5"); scaleBox=input(214,-119,80,"1")
    local function move(screen)
        local n=selectedName()
        assign(n,screen,xBox:GetText(),yBox:GetText(),scaleBox:GetText()); refreshPanel()
    end
    button("Top screen",12,-155,113,function() move("top") end)
    button("Bottom screen",132,-155,116,function() move("bottom") end)
    button("Native",255,-155,112,function() remove(selectedName()); refreshPanel() end)
    status=label("",14,-197)
    label("Profile name",14,-220)
    profileBox=input(18,-240,220,cfg.active)
    button("Use / create",251,-240,116,function() changeProfile(profileBox:GetText()) end)
    button("Reapply",12,-278,113,function() applyNew(true); refreshPanel() end)
    button("Legacy mode",132,-278,116,function() SlashCmdList.THORSPLIT("mode legacy") end)
    button("Drag frame",255,-278,112,dragSelected)
    refreshPanel()
end

SLASH_THORSPLIT1="/thorsplit"
SlashCmdList.THORSPLIT=function(arg)
    local cmd, rest=(arg or ""):match("^%s*(%S*)%s*(.-)%s*$")
    cmd=cmd:lower()
    if cmd=="mode" and (rest=="selective" or rest=="v2") then
        if combat() then say("leave combat first"); return end
        if V then V.reset() end
        db.mode=rest
        ReloadUI()
    elseif cmd=="mode" and rest=="legacy" then
        if combat() then say("leave combat first"); return end
        if V then V.reset() end
        db.mode=nil
        db.on=db.legacyWasOn~=false
        ReloadUI()
    elseif cmd=="on" or cmd=="off" then
        if combat() then say("leave combat first"); return end
        if cmd=="off" then restoreAll() end
        cfg.enabled=cmd=="on"
        if applyWorld() and cfg.enabled then applyNew(true) end
    elseif V and cmd=="screens" then
        -- The screens' own sizes, for a pair V2.lua doesn't know.
        if combat() then say("leave combat first"); return end
        local a,b,c,d=rest:match("^(%d+)x(%d+)%s+(%d+)x(%d+)$")
        a,b,c,d=tonumber(a),tonumber(b),tonumber(c),tonumber(d)
        if a and a>0 and b>0 and c>0 and d>0 then cfg.screens={a/b,c/d}
        elseif rest=="auto" then cfg.screens=nil
        else say("screens 2400x1504 1920x1080 (top, bottom) | screens auto"); return end
        V.screens=cfg.screens
        if applyWorld() then applyNew(true) else say(worldResult) end
    elseif V and cmd=="probe" then
        if not combat() then V.probe(say) end
    elseif V and cmd=="pin" then
        local n,screen,point,dx,dy,scale=rest:match("^(%S+)%s+(%S+)%s+(%S+)%s+(%S+)%s+(%S+)%s*(%S*)$")
        point=point and point:upper()
        if not n or (screen~="top" and screen~="bottom") or not V.valid(point)
            or not tonumber(dx) or not tonumber(dy) then
            say("pin NAME top|bottom TOPRIGHT -10 -10 [scale]"); return
        end
        assign(n,screen,.5,.5,scale,point,tonumber(dx),tonumber(dy))
    elseif cmd=="frame" then
        local name,screen,x,y,scale=rest:match("^(%S+)%s+(%S+)%s*(%S*)%s*(%S*)%s*(%S*)$")
        if not name then say("frame NAME top|bottom [x y scale] or frame NAME native"); return end
        if screen=="native" then remove(name)
        elseif screen=="top" or screen=="bottom" then assign(name,screen,x,y,scale)
        else say("screen must be top, bottom or native") end
    elseif cmd=="profile" then changeProfile(rest)
    elseif cmd=="list" then
        for name, e in pairs(profile()) do
            local pos=e.point and (e.point.." "..e.dx.." "..e.dy) or (e.x.." "..e.y)
            say(name.." "..e.screen.." "..pos.." "..e.scale)
        end
    elseif cmd=="options" or cmd=="" then buildPanel()
    elseif cmd=="reapply" then
        if combat() then say("leave combat first"); return end
        if applyWorld() then applyNew(true) else say(worldResult) end
    elseif cmd=="status" then
        local pw,ph=GetPhysicalScreenSize()
        say("enabled="..tostring(cfg.enabled).." layout="..worldResult.." marker="..tostring(marker and marker:IsShown() or false))
        say(string.format("physical %sx%s, UIParent %.1fx%.1f, WorldFrame %.1fx%.1f",
            tostring(pw),tostring(ph),UIParent:GetWidth(),UIParent:GetHeight(),WorldFrame:GetWidth(),WorldFrame:GetHeight()))
    else
        if V then say("probe | screens WxH WxH|auto | pin NAME top|bottom TOPRIGHT -10 -10 [scale] | mode selective") end
        say("options | frame NAME top|bottom [x y scale] | frame NAME native | profile NAME | list | reapply | status | mode legacy | on | off")
        say("Protected Blizzard frames: use Edit Mode. X/Y are normalized (0–1), Y increases upward.")
    end
end

local event=CreateFrame("Frame")
for _,e in ipairs({"PLAYER_LOGIN","PLAYER_ENTERING_WORLD","ADDON_LOADED","DISPLAY_SIZE_CHANGED","UI_SCALE_CHANGED","PLAYER_REGEN_ENABLED","PLAYER_REGEN_DISABLED"}) do event:RegisterEvent(e) end
local ready=false
local generation=0
local function settleWorld()
    generation=generation+1
    local token=generation
    local function run()
        if token~=generation then return end
        if combat() then pending=true; return end
        if applyWorld() then applyNew(V and true or false) end
    end
    run()
    -- The game may restore its own anchors after login, reload or zoning.
    C_Timer.After(.25,run)
    C_Timer.After(1,run)
    C_Timer.After(3,function()
        run()
        if token==generation and cfg.enabled and worldResult~="split" and not combat() then
            say("layout could not be applied: "..worldResult.."; use /thorsplit status")
        end
    end)
end
local function filmPlaying()
    for _,n in ipairs({"CinematicFrame","MovieFrame"}) do
        local f=_G[n]
        if f and f:IsShown() then return true end
    end
    return false
end
if V and C_Timer.NewTicker then
    C_Timer.NewTicker(1,function()
        if ready and cfg.enabled and not combat() and not filmPlaying() and not V.intact() then
            if applyWorld() then applyNew(true) end
        end
    end)
end
event:SetScript("OnEvent",function(_,e)
    if e=="PLAYER_LOGIN" then
        ready=true
        settleWorld()
        say("experimental mode active; /thorsplit options or /thorsplit mode legacy")
    elseif not ready then return
    elseif e=="PLAYER_REGEN_DISABLED" then
        if mover and mover:IsShown() then mover:SetScript("OnUpdate",nil); mover:Hide() end
        if panel then panel:Hide() end
    elseif e=="PLAYER_REGEN_ENABLED" then
        if pending then pending=false; settleWorld(); applyNew(true) end
    elseif e=="PLAYER_ENTERING_WORLD" then
        settleWorld()
    elseif e=="DISPLAY_SIZE_CHANGED" or e=="UI_SCALE_CHANGED" then
        C_Timer.After(0,function()
            if combat() then pending=true; return end
            settleWorld()
            applyNew(true)
        end)
    else
        C_Timer.After(.5,function() applyNew(false) end)
    end
end)

end -- StartSelective
