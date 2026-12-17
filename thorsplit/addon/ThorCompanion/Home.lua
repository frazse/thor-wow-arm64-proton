-- Home is an ordinary addon panel. The optional dock moves only CF's
-- non-secure picture holder; the native action frames and bindings stay put.
local _, C = ...
local home={}
local function combat() return InCombatLockdown and InCombatLockdown() end
local function safe(f)
    return f and not (f.IsForbidden and f:IsForbidden()) and not (f.IsProtected and f:IsProtected())
end
local function cf()
    local a=_G.ControllerForever
    return a and a.PadDisplay,a and a.RowBar
end
local function call(fn,...)
    if type(fn)~="function" then return end
    local ok,a,b,c,d,e,f,g,h=pcall(fn,...)
    if ok then return a,b,c,d,e,f,g,h end
end
local function label(parent,x,y,w,font)
    local f=C.label(parent,font)
    f:SetPoint("TOPLEFT",x,y); f:SetWidth(w)
    if f.SetWordWrap then f:SetWordWrap(true) end
    return f
end
local function box(parent,x,y,w,h)
    local f=CreateFrame("Frame",nil,parent)
    f:SetPoint("TOPLEFT",x,y); f:SetSize(w,h)
    C.fill(f,.07,.095,.12)
    return f
end
local function bar(parent,x,y,w,h)
    local f=CreateFrame("StatusBar",nil,parent)
    f:SetSize(w,h); f:SetPoint("TOPLEFT",x,y)
    C.fill(f,.12,.15,.18)
    f:SetStatusBarTexture("Interface/TargetingFrame/UI-StatusBar")
    f:SetMinMaxValues(0,1); f:SetValue(0)
    local text=C.label(f,16); text:SetPoint("CENTER")
    return {f=f,text=text,w=w}
end
-- Forever can return secret health/power numbers. Pass them straight to
-- native statusbar and font-string setters, never compare or calculate them.
local function updateBar(b,value,maxValue,name,r,g,blue)
    local function present(v)
        return not C.readable(v) or type(v)=="number"
    end
    b.f:SetStatusBarColor(r,g,blue,1)
    if present(value) and present(maxValue) and (not C.readable(maxValue) or maxValue>0) then
        local ok=pcall(b.f.SetMinMaxValues,b.f,0,maxValue)
        if ok then ok=pcall(b.f.SetValue,b.f,value) end
        local formatted=pcall(b.text.SetFormattedText,b.text,"%s  %.0f / %.0f",name,value,maxValue)
        if ok and formatted then return end
        -- If only the count format is rejected, try the current value alone.
        if ok and pcall(b.text.SetFormattedText,b.text,"%.0f",value) then return end
        if ok then b.text:SetText(name); return end
    end
    b.f:SetMinMaxValues(0,1); b.f:SetValue(0)
    b.text:SetText(name)
end
local powerColors={MANA={.12,.38,.76},RAGE={.72,.18,.18},ENERGY={.75,.58,.13},FOCUS={.72,.43,.14},RUNIC_POWER={.2,.65,.82}}
local function restore()
    local state=home.attached
    if not state then return end
    if combat() or not safe(state.f) then return end
    local f=state.f
    local ok=pcall(function()
        f:SetParent(state.parent)
        f:SetScale(state.scale)
        f:ClearAllPoints()
        for _,p in ipairs(state.points) do f:SetPoint(unpack(p)) end
        if state.strata then f:SetFrameStrata(state.strata) end
        if state.level then f:SetFrameLevel(state.level) end
    end)
    if ok then
        home.attached=nil
        local pd=cf()
        if pd then pd.placed=nil; call(pd.redrawSoon) end
    end
end
-- Persist the original layout across reloads while docked. Only the
-- visual settings we touch are restored, never binding or per-slot data.
local options={
    {"compact","setCompact"}, {"compactInline","setCompactInline"},
    {"compactSymbolsOn","setCompactSymbols"}, {"compactEmptyOn","setCompactEmpty"},
    {"compactNameOn","setCompactName"}, {"compactFadeSaved","setCompactFade"},
}
local function saveSettings(pd,row)
    local result={layout=call(pd.layout)}
    for _,pair in ipairs(options) do
        local v=call(row[pair[1]])
        if type(v)=="boolean" then result[pair[1]]=v end
    end
    return result
end
local function restoreSettings()
    if not C.db or not C.db.cfPrevious or combat() or home.attached then return end
    local pd,row=cf()
    if not pd or not row then return end
    local settings=C.db.cfPrevious
    if settings.layout then call(pd.setLayout,settings.layout) end
    for _,pair in ipairs(options) do
        local v=settings[pair[1]]
        if type(v)=="boolean" then call(row[pair[2]],v) end
    end
    C.db.cfPrevious=nil; C.db.cfDockVersion=nil
    call(pd.redrawSoon)
end
local function configureDock(pd,row)
    if combat() then return end
    call(pd.setLayout,"row"); call(row.setCompact,true)
    call(row.setCompactInline,false)
    -- Compact Trigger Bar defaults hide both glyphs and empty slots.
    -- Explicit labels and a stable eight-slot layout make it readable.
    call(row.setCompactSymbols,true); call(row.setCompactEmpty,true)
    call(row.setCompactName,true); call(row.setCompactFade,false)
    call(pd.redrawSoon)
    C.db.cfDockVersion=2
end
function C.resetControllerLayout(mode)
    if combat() then return false,"Leave combat to change ControllerForever." end
    local pd,row=cf()
    if not pd or not row then return false,"ControllerForever not loaded." end
    -- Explicit recovery for alpha.1, which did not save the old layout.
    C.db.dockCF=false; restore(); restoreSettings()
    if home.attached then return false,"Could not restore the visual holder." end
    call(row.setCompact,false)
    call(pd.setLayout,mode=="cross" and "cross" or "compact")
    call(pd.redrawSoon)
    C.refresh()
    return true
end
-- Do not hook or replace CF functions. Its layout may redraw after world
-- changes; reapply only to the known, verified ordinary picture holder.
function C.syncControllerDock(enabled)
    if not home.dock then return end
    local pd,row=cf()
    local on=enabled and C.db and C.db.dockCF
    local f=_G.ControllerForeverPadDisplay
    if on and pd and row and C.db.cfDockVersion~=2 and not combat() then configureDock(pd,row) end
    if not on or not pd or not row or not safe(f) or not (call(row.compact) and call(pd.layout)=="row") then
        restore()
        if C.db and not C.db.dockCF then restoreSettings() end
        return
    end
    if combat() then return end
    if home.attached and home.attached.f~=f then restore() end
    local rect=pd.rowRect
    if type(rect)~="table" or not C.number(rect[1]) or not C.number(rect[2]) or not C.number(rect[3]) or not C.number(rect[4]) then return end
    local w,h=rect[2]-rect[1],rect[4]-rect[3]
    if w<=0 or h<=0 or not (f.GetParent and f.GetNumPoints and f.SetParent) then return end
    local scale=math.min(1.7,home.dock:GetWidth()/w,home.dock:GetHeight()/h)
    if not home.attached then
        local points={}
        for i=1,f:GetNumPoints() do points[i]={f:GetPoint(i)} end
        home.attached={f=f,parent=f:GetParent(),points=points,scale=f:GetScale(),
            strata=f.GetFrameStrata and f:GetFrameStrata(),level=f.GetFrameLevel and f:GetFrameLevel()}
    end
    local cx,cy=-(rect[1]+rect[2])/2,-(rect[3]+rect[4])/2
    local p,rel,rp,x,y=f:GetPoint()
    local ok=pcall(function()
        if f:GetParent()~=home.dock then f:SetParent(home.dock) end
        if math.abs(f:GetScale()-scale)>.001 then f:SetScale(scale) end
        if p~="CENTER" or rel~=home.dock or rp~="CENTER" or x~=cx or y~=cy then
            f:ClearAllPoints(); f:SetPoint("CENTER",home.dock,"CENTER",cx,cy)
        end
        if f.GetFrameStrata and f:GetFrameStrata()~="HIGH" then f:SetFrameStrata("HIGH") end
        if f.GetFrameLevel and f:GetFrameLevel()<home.dock:GetFrameLevel()+2 then f:SetFrameLevel(home.dock:GetFrameLevel()+2) end
    end)
    if ok then home.dockText:Hide() end
    if not ok then
        C.db.dockCF=false
        restore()
    end
end
local function toggleDock()
    if combat() then home.dockText:SetText("Leave combat to change the controller dock."); return end
    if C.db.dockCF then C.db.dockCF=false; restore(); restoreSettings(); C.refresh(); return end
    local pd,row=cf()
    if not (pd and row and pd.setLayout and row.setCompact) then return end
    if not C.db.cfPrevious then C.db.cfPrevious=saveSettings(pd,row) end
    configureDock(pd,row)
    C.db.dockCF=true
    C.refresh()
end
function home:build(frame)
    self.health=bar(frame,0,0,285,26)
    self.power=bar(frame,291,0,285,26)
    self.dock=box(frame,0,-33,576,104)
    self.dockText=label(self.dock,12,-27,552,18)
    self.dockButton,_,self.dockLabel=C.button(frame,"Dock CF",110,27,toggleDock)
    self.dockButton:SetPoint("TOPRIGHT",frame,"TOPRIGHT",0,-142)
    self.cast=bar(frame,0,-142,458,27)
    local objective=box(frame,0,-178,305,147)
    self.objective=label(objective,9,-7,287,17)
    if self.objective.SetMaxLines then self.objective:SetMaxLines(5) end
    local guide=C.button(objective,"Open Guide",287,31,function() C.selectPage("guide") end)
    guide:SetPoint("BOTTOM",0,6)
    local mapBox=box(frame,312,-178,264,172)
    self.map=C.newMap(mapBox,258,166)
    -- Separate button covers the map: a tap opens the full view; no duplicate
    -- live Minimap frame or mouse/secure manipulation.
    local mapTap=CreateFrame("Button",nil,mapBox); mapTap:SetAllPoints(mapBox)
    if mapTap.SetFrameLevel and self.map.art.GetFrameLevel then mapTap:SetFrameLevel(self.map.art:GetFrameLevel()+1) end
    mapTap:SetScript("OnClick",function() C.selectPage("map") end)
    self.zone=label(frame,0,-333,305,15)
    self.xp=bar(frame,0,-352,305,7); self.xp.text:Hide()
end
function home:live(dt)
    local h,m=call(UnitHealth,"player"),call(UnitHealthMax,"player")
    updateBar(self.health,h,m,"Health",.19,.56,.33)
    local power,token=call(UnitPowerType,"player")
    power=C.number(power)
    local color=powerColors[C.text(token)] or {.4,.48,.72}
    local name=C.text(token,"Resource")
    name=name:sub(1,1)..name:sub(2):lower()
    updateBar(self.power,call(UnitPower,"player",power),call(UnitPowerMax,"player",power),name,unpack(color))
    local cast,_,_,startMS,endMS=call(UnitCastingInfo,"player")
    local channel=false
    if not cast then cast,_,_,startMS,endMS=call(UnitChannelInfo,"player"); channel=true end
    local start,finish,now=C.number(startMS),C.number(endMS),C.number(call(GetTime))
    if C.text(cast)~="" and start and finish and finish>start and now then
        local duration=finish-start
        local value=math.max(0,math.min(duration,channel and finish-now*1000 or now*1000-start))
        self.cast.f:SetMinMaxValues(0,duration); self.cast.f:SetValue(value)
        self.cast.f:SetStatusBarColor(.75,.53,.2,1)
        self.cast.text:SetText(C.text(cast).."  "..string.format("%.1fs",math.max(0,finish-now*1000)/1000))
    else self.cast.f:SetMinMaxValues(0,1); self.cast.f:SetValue(0); self.cast.text:SetText("No cast") end
    updateBar(self.xp,call(UnitXP,"player"),call(UnitXPMax,"player"),"XP",.51,.35,.76)
    self.map:live(dt,true)
end
function home:refresh()
    local pd,row=cf()
    local configured=C.db and C.db.dockCF
    self.dockLabel:SetText(configured and "Undock CF" or "Dock CF")
    self.dockButton:SetShown(pd~=nil and row~=nil)
    self.dockText:SetShown(not home.attached)
    self.dockText:SetText(not pd and "ControllerForever not loaded" or configured and "Waiting for compact ControllerForever bar" or "Dock ControllerForever's compact bar here")
    local p=_G.Polestar
    local e=p and p.Engine
    local t="No active Polestar guide"
    if C.guideReady and C.guideReady() and e then
        local g=call(e.GetGuide)
        local idx=call(e.GetStepIndex)
        local view=idx and call(e.GetStepView,idx,true)
        if view then
            t=C.text(view.title,g and C.text(g.title) or "Guide")
            for _,goal in ipairs(view.goals or {}) do
                if not goal.folded and goal.index==view.current then
                    t=t.."\n"..C.text(goal.text or goal.t).." "..C.text(goal.countText); break
                end
            end
        end
    end
    self.objective:SetText(t)
    local id=C.playerMap()
    self.map:prepare(id)
    local x,y=C.playerPosition(id)
    if x then self.map:focus(x,y,4,false) end
    self.map:update(id)
    if C.renderMapOverlays then C.renderMapOverlays(self.map,id) end
    self.zone:SetText(C.text(call(GetZoneText),"Nearby map")..(x and string.format("  %.1f, %.1f",x,y) or ""))
    self:live(0)
end
C.register("home","Home",home)
