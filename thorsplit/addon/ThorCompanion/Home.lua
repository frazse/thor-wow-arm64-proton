-- Home is an ordinary addon panel. The optional dock moves only CF's
-- non-secure picture holder and mirrors the six separate secure buttons.
-- Native action frames and bindings stay put.
local _, C = ...
local home={}
local function combat() return InCombatLockdown and InCombatLockdown() end
local function safe(f)
    return f and not (f.IsForbidden and f:IsForbidden()) and not (f.IsProtected and f:IsProtected())
end
local function cf()
    local a=_G.ControllerForever
    return a and a.PadDisplay,a and a.RowBar,a and a.RuleBar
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
    f:SetStatusBarTexture("Interface/Buttons/WHITE8X8")
    f:SetMinMaxValues(0,1); f:SetValue(0)
    local text=C.label(f,16); text:SetPoint("CENTER")
    -- Outline keeps values readable on bright classes (e.g. Priest).
    text:SetFont(STANDARD_TEXT_FONT,16,"OUTLINE")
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
local function healthColor()
    local _,class=call(UnitClass,"player")
    if type(class)=="string" and C.readable(class) then
        local color=RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
        if not color and C_ClassColor then color=call(C_ClassColor.GetClassColor,class) end
        if color and C.number(color.r) and C.number(color.g) and C.number(color.b) then
            return color.r,color.g,color.b
        end
    end
    return .19,.56,.33 -- fallback if class information is not ready
end
local powerColors={MANA={.12,.38,.76},RAGE={.72,.18,.18},ENERGY={.75,.58,.13},FOCUS={.72,.43,.14},RUNIC_POWER={.2,.65,.82}}
-- Shapeshifted druids keep their underlying mana pool. Use an ordinary
-- nested statusbar so even secret power values go straight to native setters.
local function updateManaStrip(b,token)
    local _,class=call(UnitClass,"player")
    local shown=C.text(class)=="DRUID" and (token=="ENERGY" or token=="RAGE")
    if shown then
        local mana=(Enum and Enum.PowerType and Enum.PowerType.Mana) or 0
        local v,m=call(UnitPower,"player",mana),call(UnitPowerMax,"player",mana)
        local function present(n) return not C.readable(n) or type(n)=="number" end
        shown=present(v) and present(m) and (not C.readable(m) or m>0)
        if shown then
            shown=pcall(b.mana.SetMinMaxValues,b.mana,0,m) and pcall(b.mana.SetValue,b.mana,v)
        end
    end
    if b.mana:IsShown()~=shown then
        b.mana:SetShown(shown)
        b.text:ClearAllPoints(); b.text:SetPoint("CENTER",b.f,"CENTER",0,shown and 2 or 0)
    end
end
-- Polestar owns its quest calculation (including quests excluded in its
-- own menu). Read that result; never scan or mutate its quest list or frames.
local function pendingQuestXP()
    local ps=_G.Polestar
    local qol=ps and ps.QoL
    local q=qol and qol.QuestXP
    if not q then return nil end
    if type(qol.On)=="function" and not call(qol.On,"questXPOverlay") then return nil end
    local total=C.number(q.total)
    if total and total>=0 then return total end
end
local function xpSegment(texture,parent,start,finish,width,height,y)
    if finish<=start then texture:Hide(); return end
    texture:ClearAllPoints()
    texture:SetPoint("BOTTOMLEFT",parent,"BOTTOMLEFT",width*start,y)
    texture:SetSize(width*(finish-start),height)
    texture:Show()
end
local function updateXP(b)
    local xp,max=C.number(call(UnitXP,"player")),C.number(call(UnitXPMax,"player"))
    local level=C.number(call(UnitLevel,"player"))
    local cap=C.number(call(GetMaxPlayerLevel))
    b.f:SetStatusBarColor(.12,.63,.83,1)
    if not xp or not max or max<=0 or (level and cap and cap>0 and level>=cap) then
        b.f:SetMinMaxValues(0,1); b.f:SetValue(0)
        b.text:SetText(level and cap and cap>0 and level>=cap and "Max level" or "XP unavailable")
        b.rested:Hide(); b.quest:Hide()
        b.restText:SetText(""); b.questText:SetText("")
        return
    end
    xp=math.max(0,math.min(max,xp))
    local rested=math.max(0,C.number(call(GetXPExhaustion)) or 0)
    local pending=pendingQuestXP()
    local start=xp/max
    b.f:SetMinMaxValues(0,max); b.f:SetValue(xp)
    b.text:SetText(string.format("%s%.1f%% XP",level and ("Lv "..level.."  •  ") or "",start*100))
    -- Rested and completed-quest rewards are independent, not a sum.
    -- A thin lower stripe lets the rested span stay visible underneath
    -- the quest projection even when both extend beyond the earned fill.
    local restEnd=math.min(1,(xp+rested)/max)
    local questEnd=math.min(1,(xp+(pending or 0))/max)
    xpSegment(b.rested,b.f,start,restEnd,b.w,5,0)
    xpSegment(b.quest,b.f,start,questEnd,b.w,restEnd>start and b.h-5 or b.h,restEnd>start and 5 or 0)
    local resting=call(IsResting)
    b.restText:SetText(rested>0 and string.format("Rested +%.1f%%%s",rested/max*100,resting and " · resting" or "") or (resting and "Resting" or ""))
    b.questText:SetText(pending and pending>0 and string.format("Turn-ins +%.1f%%%s",pending/max*100,xp+pending>=max and " · level up" or "") or "")
end
-- These six live outside the compact picture holder. Never reparent or
-- reposition their secure action buttons. Mirror their artwork and suppress
-- only the original presentation, not the controller bindings.
local extraKeys={{"L3","L3"},{"LB","LB"},{"SE","View"},{"ST","Start"},{"RB","RB"},{"R3","R3"}}
local function copyIcon(dst,src)
    local atlas=call(src.GetAtlas,src)
    local file=call(src.GetTexture,src)
    if C.readable(atlas) and type(atlas)=="string" and atlas~="" then
        if dst.mirrorAtlas~=atlas then
            call(dst.SetAtlas,dst,atlas)
            dst.mirrorAtlas,dst.mirrorFile=atlas,nil
        end
    elseif C.readable(file) and (type(file)=="string" or type(file)=="number") then
        if dst.mirrorFile~=file or dst.mirrorAtlas then
            dst:SetTexture(file)
            dst.mirrorAtlas,dst.mirrorFile=nil,file
        end
    elseif dst.mirrorAtlas or dst.mirrorFile then
        dst:SetTexture(nil)
        dst.mirrorAtlas,dst.mirrorFile=nil,nil
    end
    local r,g,b,a=call(src.GetVertexColor,src)
    if C.number(r) and C.number(g) and C.number(b) then
        dst:SetVertexColor(r,g,b,C.number(a) or 1)
    else dst:SetVertexColor(1,1,1,1) end
    dst:SetAlpha(C.number(call(src.GetAlpha,src)) or 1)
    local desaturated=call(src.IsDesaturated,src)
    if C.readable(desaturated) and type(desaturated)=="boolean" then
        call(dst.SetDesaturated,dst,desaturated)
    end
    dst:SetShown(call(src.IsShown,src)~=false)
end
local watched={}
local function suppressExtra(slot)
    local old=slot.original
    if not old then return end
    if C.number(call(old.f.GetAlpha,old.f))~=0 then
        old.suppressing=true
        call(old.f.SetAlpha,old.f,0)
        old.suppressing=nil
    end
end
local function watchExtra(source,slot)
    if watched[source] or not hooksecurefunc then return end
    watched[source]=pcall(hooksecurefunc,source,"SetAlpha",function(_,alpha)
        local old=slot.original
        if not old or old.f~=source or old.suppressing then return end
        local n=C.number(alpha)
        if n then
            old.alpha=n
            if n>0 then suppressExtra(slot) end
        end
    end)
end
local function releaseExtra(slot)
    local old=slot.original
    if not old then return end
    if combat() then return end
    slot.original=nil -- disable our alpha post-hook before restoring
    call(old.f.SetAlpha,old.f,old.alpha)
    if old.mouse~=nil then call(old.f.EnableMouse,old.f,old.mouse) end
    slot.start,slot.duration=nil,nil
    call(slot.cooldown.Clear,slot.cooldown)
    slot.frame:Hide()
end
local function syncExtras(on)
    if not home.extras then return end
    for _,slot in ipairs(home.extras) do
        local source=on and _G["ControllerForeverShoulder"..slot.key]
        if source and (call(source.IsForbidden,source) or not source.icon) then source=nil end
        if slot.original and slot.original.f~=source then releaseExtra(slot) end
        if source and (not slot.original or slot.original.f==source) then
            local shown=call(source.IsShown,source)
            if not slot.original and shown and not combat() then
                local alpha=C.number(call(source.GetAlpha,source))
                -- Wait for CF to leave its own hidden Trigger Bar state.
                if alpha and alpha>0 then
                    local mouse=call(source.IsMouseEnabled,source)
                    slot.original={f=source,alpha=alpha}
                    if C.readable(mouse) and type(mouse)=="boolean" then slot.original.mouse=mouse end
                    watchExtra(source,slot)
                end
            end
            if slot.original then
                -- CF can update the action on any modifier change, even in combat.
                if shown and home.dock:IsVisible() then
                    copyIcon(slot.icon,source.icon)
                    local start,duration
                    if source.cooldown then start,duration=call(source.cooldown.GetCooldownTimes,source.cooldown) end
                    start,duration=C.number(start),C.number(duration)
                    if start and duration and duration>0 then
                        if slot.start~=start or slot.duration~=duration then
                            call(slot.cooldown.SetCooldown,slot.cooldown,start/1000,duration/1000)
                        end
                    elseif slot.duration then call(slot.cooldown.Clear,slot.cooldown) end
                    slot.start,slot.duration=start,duration
                end
                -- Respect CF's requested dim/hidden state (e.g. hold sets).
                slot.frame:SetAlpha(slot.original.alpha)
                slot.frame:SetShown(shown==true)
                suppressExtra(slot)
                if not combat() and call(source.IsMouseEnabled,source) then call(source.EnableMouse,source,false) end
            end
        elseif not slot.original then slot.frame:Hide() end
    end
end
local function restore()
    syncExtras(false)
    local state=home.attached
    if not state then return end
    if combat() or not safe(state.f) then return end
    local f=state.f
    state.restoring=true
    local ok=pcall(function()
        f:SetParent(state.parent)
        f:SetScale(state.scale)
        f:ClearAllPoints()
        for _,p in ipairs(state.points) do f:SetPoint(unpack(p)) end
        if state.strata then f:SetFrameStrata(state.strata) end
        if state.level then f:SetFrameLevel(state.level) end
        if state.visualAlpha~=nil then f:SetAlpha(state.visualAlpha) end
    end)
    if ok then
        home.attached=nil
        home.wasCFVisible=false
        local pd=cf()
        if pd then pd.placed=nil; call(pd.redrawSoon) end
    else state.restoring=false end
end
-- Persist the original layout across reloads while docked. Only the
-- visual settings we touch are restored, never binding or per-slot data.
local options={
    {"compact","setCompact"}, {"compactInline","setCompactInline"},
    {"compactSymbolsOn","setCompactSymbols"}, {"compactEmptyOn","setCompactEmpty"},
    {"compactNameOn","setCompactName"}, {"compactFadeSaved","setCompactFade"},
}
local function saveSettings(pd,row,rule)
    local result={layout=call(pd.layout),arrangement=call(pd.arrangement),symbols=rule and call(rule.symbolSetting)}
    for _,pair in ipairs(options) do
        local v=call(row[pair[1]])
        if type(v)=="boolean" then result[pair[1]]=v end
    end
    return result
end
local function restoreSettings()
    if not C.db or not C.db.cfPrevious or combat() or home.attached then return end
    local pd,row,rule=cf()
    if not pd or not row then return end
    local settings=C.db.cfPrevious
    if settings.layout then call(pd.setLayout,settings.layout) end
    if settings.arrangement then call(pd.setArrangement,settings.arrangement) end
    if rule and settings.symbols then call(rule.setPadStyle,settings.symbols) end
    for _,pair in ipairs(options) do
        local v=settings[pair[1]]
        if type(v)=="boolean" then call(row[pair[2]],v) end
    end
    C.db.cfPrevious=nil; C.db.cfDockVersion=nil
    call(pd.redrawSoon)
end
-- CF has two different "compact" modes: the compact Trigger Bar is
-- still a row layout; Compact Mode = On is the native D-pad/ABXY crosses.
local function setMode(pd,mode)
    if type(pd.setMode)=="function" then call(pd.setMode,mode=="cross" and "ff" or "on")
    else call(pd.setLayout,mode=="cross" and "cross" or "compact") end
    call(pd.setArrangement,"standard")
    pd.placed,pd.spotStamp=nil,nil
    call(pd.redrawSoon)
end
local function configureDock(pd,row,rule)
    if combat() then return end
    -- Alpha.2 saved the layout but did not change these two options.
    -- Preserve their current values when migrating an existing dock.
    local prev=C.db.cfPrevious
    if prev then
        if prev.arrangement==nil then prev.arrangement=call(pd.arrangement) end
        if prev.symbols==nil and rule then prev.symbols=call(rule.symbolSetting) end
    end
    setMode(pd,"compact")
    if rule and call(rule.symbolSetting)=="hidden" then call(rule.setPadStyle,"auto") end
    C.db.cfDockVersion=3
end
function C.resetControllerLayout(mode)
    if combat() then return false,"Leave combat to change ControllerForever." end
    local pd,row=cf()
    if not pd or not row then return false,"ControllerForever not loaded." end
    -- Explicit recovery for alpha.1, which did not save the old layout.
    C.db.dockCF=false; restore(); restoreSettings()
    if home.attached then return false,"Could not restore the visual holder." end
    call(row.setCompact,false)
    setMode(pd,mode)
    C.refresh()
    return true
end
-- Measure the eight genuine compact visual slots in local holder
-- coordinates. rowRect is retained by CF even after leaving Trigger Bar
-- mode, so it must never be used to size a compact cross.
local function compactBounds(pd,holder)
    if not pd.placed or not pd.spotStamp then return end
    local cluster=call(pd.clusterFrame,"top")
    if not cluster or cluster:GetParent()~=holder then return end
    local cp,cr,crp,cx,cy=cluster:GetPoint()
    local cs=C.number(cluster:GetScale())
    if cp~="CENTER" or cr~=holder or crp~="CENTER" or not cs or cs<=0 then return end
    cx,cy=C.number(cx) or 0,C.number(cy) or 0
    local l,r,b,t
    for i=1,8 do
        local slot=_G["ControllerForeverPad"..i]
        if not slot or slot:GetParent()~=cluster then return end
        local p,rel,rp,x,y=slot:GetPoint()
        local k=C.number(slot:GetScale())
        local w,h=C.number(slot:GetWidth()),C.number(slot:GetHeight())
        if p~="CENTER" or rel~=cluster or rp~="CENTER" or not k or k<=0 or not w or w<=0 or not h or h<=0 then return end
        x,y=(C.number(x) or 0)*k*cs+cx*cs,(C.number(y) or 0)*k*cs+cy*cs
        w,h=w*k*cs,h*k*cs
        l=math.min(l or x-w/2,x-w/2); r=math.max(r or x+w/2,x+w/2)
        b=math.min(b or y-h/2,y-h/2); t=math.max(t or y+h/2,y+h/2)
    end
    return {l-4,r+4,b-4,t+4}
end
-- CF reanchors its ordinary visual holder during place(), including while
-- running. A synchronous post-hook keeps it docked before the next render.
-- No secure buttons, attributes, or CF layout functions are replaced.
local watchedHolders=setmetatable({},{__mode="k"})
local function visualWanted(pd,rule)
    if not home.dock or not home.dock:IsVisible() then return false end
    if call(pd.isEnabled)==false or (rule and call(rule.isPaused)==true)
        or (rule and call(rule.isGamepadOn)==false) then return false end
    return true
end
-- CF copies the original gamepad actionbar's alpha into its ordinary
-- picture holder on each redraw. Keep our detached visual visible on Home,
-- but never change the underlying native secure bar's alpha or bindings.
local function keepPictureVisible(state,pd,rule)
    if not state or state.restoring or state.visualApplying or not safe(state.f)
        or not visualWanted(pd,rule) then return end
    local f=state.f
    state.visualApplying=true
    local a=C.number(call(f.GetAlpha,f))
    if a and a<.05 then pcall(f.SetAlpha,f,1) end
    -- Do not show cached buttons if CF intentionally paused. On the active
    -- dashboard, an ordinary hidden picture can be recovered independently.
    local native=_G.GamepadMainActionBarFrame
    if (not native or call(native.IsVisible,native)==true) and not f:IsShown() then pcall(f.Show,f) end
    state.visualApplying=false
end
function C.requestControllerRefresh()
    home.refreshCF=true
end
local function recoverPicture(state,pd,rule)
    if not visualWanted(pd,rule) then
        home.wasCFVisible=false
        return
    end
    local transition=home.refreshCF or not home.wasCFVisible
    home.wasCFVisible=true
    local native=_G.GamepadMainActionBarFrame
    local cluster=call(pd.clusterFrame,"top")
    local missing=not state.f:IsShown() or (cluster and not cluster:IsShown())
        or (C.number(call(state.f.GetAlpha,state.f)) or 1)<.05
    if transition or (missing and not home.cfWasMissing) then
        home.recoveryBudget=3; home.recoveryWait=0
    end
    home.cfWasMissing=missing
    home.refreshCF=false
    -- CF's own safe helper restores the native bar only when gamepad is
    -- enabled, not paused, not editing, and outside combat.
    local attempt=transition or (missing and (home.recoveryBudget or 0)>0 and (home.recoveryWait or 0)<=0)
    if attempt and not combat() and native and not native:IsShown()
        and (not rule or call(rule.isGameWindowOpen)~=true) then call(pd.showBarNow) end
    if attempt then
        home.recoveryBudget=math.max(0,(home.recoveryBudget or 0)-1)
        home.recoveryWait=15 -- 30 Hz dock loop: at most twice a second
        pd.spotStamp=nil
        call(pd.redrawSoon)
        -- Redraw just the currently selected visual set now; CF owns all
        -- secure actions and its normal deferred full redraw.
        call(pd.setNow)
    else home.recoveryWait=math.max(0,(home.recoveryWait or 0)-1) end
    keepPictureVisible(state,pd,rule)
end
local function anchorDock(state)
    if state.restoring or state.applying or not state.target or not safe(state.f) or not safe(home.dock) then return true end
    local f,t=state.f,state.target
    state.applying=true
    local ok=pcall(function()
        if f:GetParent()~=home.dock then
            if combat() then return end
            f:SetParent(home.dock)
        end
        if math.abs(f:GetScale()-t.scale)>.001 then f:SetScale(t.scale) end
        local p,rel,rp,x,y=f:GetPoint()
        if f:GetNumPoints()~=1 or p~="CENTER" or rel~=home.dock or rp~="CENTER" or x~=t.cx or y~=t.cy then
            f:ClearAllPoints(); f:SetPoint("CENTER",home.dock,"CENTER",t.cx,t.cy)
        end
    end)
    state.applying=false
    return ok
end
local function watchHolder(f)
    if watchedHolders[f] or not hooksecurefunc then return end
    local ok=pcall(hooksecurefunc,f,"SetPoint",function()
        local state=home.attached
        if state and state.f==f and C.db and C.db.dockCF then anchorDock(state) end
    end)
    if ok then
        watchedHolders[f]=true
        pcall(hooksecurefunc,f,"SetAlpha",function(_,alpha)
            local state=home.attached
            if state and state.f==f and C.db and C.db.dockCF and not state.restoring and not state.visualApplying then
                local a=C.number(alpha)
                if a then state.visualAlpha=a end
                local pd,_,rule=cf()
                if pd then keepPictureVisible(state,pd,rule) end
            end
        end)
    end
end
function C.syncControllerDock(enabled)
    if C.pad and C.pad.applied then enabled=false end
    if not home.dock then return end
    local pd,row,rule=cf()
    local on=enabled and C.db and C.db.dockCF
    local f=_G.ControllerForeverPadDisplay
    if on and pd and row and C.db.cfDockVersion~=3 and not combat() then configureDock(pd,row,rule) end
    if not on or not pd or not row or not safe(f) or call(pd.layout)~="compact" then
        restore()
        if C.db and not C.db.dockCF then restoreSettings() end
        return
    end
    if home.attached then recoverPicture(home.attached,pd,rule) end
    if combat() then
        if home.attached then syncExtras(true) end
        return
    end
    if home.attached and home.attached.f~=f then restore() end
    local rect=compactBounds(pd,f)
    if not rect then
        if home.attached then syncExtras(true) end
        return
    end
    local w,h=rect[2]-rect[1],rect[4]-rect[3]
    if w<=0 or h<=0 or not (f.GetParent and f.GetNumPoints and f.SetParent) then return end
    local scale=math.min(1.7,home.dock:GetWidth()/w,home.dock:GetHeight()/h)
    if not home.attached then
        local points={}
        for i=1,f:GetNumPoints() do points[i]={f:GetPoint(i)} end
        home.attached={f=f,parent=f:GetParent(),points=points,scale=f:GetScale(),
            strata=f.GetFrameStrata and f:GetFrameStrata(),level=f.GetFrameLevel and f:GetFrameLevel(),visualAlpha=C.number(call(f.GetAlpha,f))}
    end
    local state=home.attached
    if state.f~=f then return end
    state.target={scale=scale,cx=-(rect[1]+rect[2])/2,cy=-(rect[3]+rect[4])/2}
    watchHolder(f)
    local anchored=anchorDock(state)
    local ok=anchored and pcall(function()
        if f.GetFrameStrata and f:GetFrameStrata()~="HIGH" then f:SetFrameStrata("HIGH") end
        if f.GetFrameLevel and f:GetFrameLevel()<home.dock:GetFrameLevel()+2 then f:SetFrameLevel(home.dock:GetFrameLevel()+2) end
    end)
    if ok then home.dockText:Hide(); syncExtras(true); keepPictureVisible(state,pd,rule) end
    if not ok then
        C.db.dockCF=false
        restore()
    end
end
local function toggleDock()
    if combat() then home.dockText:SetText("Leave combat to change the controller dock."); return end
    if C.db.dockCF then C.db.dockCF=false; restore(); restoreSettings(); C.refresh(); return end
    local pd,row,rule=cf()
    if not (pd and row and pd.setLayout) then return end
    if not C.db.cfPrevious then C.db.cfPrevious=saveSettings(pd,row,rule) end
    configureDock(pd,row,rule)
    C.db.dockCF=true
    C.refresh()
end
-- Swing timers: main hand, off hand and ranged (Auto Shot / Shoot),
-- from the combat log and the player's attack speeds.
local swing={mh={},oh={},rg={}}
local NEXTSWING={}   -- spells that replace a melee swing (by name)
for _,id in ipairs({78,845,6807,2973}) do  -- Heroic Strike, Cleave, Maul, Raptor Strike
    local nm=(C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)) or (GetSpellInfo and GetSpellInfo(id))
    if nm then NEXTSWING[nm]=true end
end
local RANGED={[75]=true,[5019]=true}       -- Auto Shot, Shoot (wands)
-- (in combat the game hands addons attack speeds it won't let them read:
-- the last readable ones, kept from out of combat, are used then)
local speedCache={}
local function speeds()
    local mh,oh=UnitAttackSpeed("player")
    local rg=UnitRangedDamage and UnitRangedDamage("player")
    mh,oh,rg=C.number(mh),C.number(oh),C.number(rg)
    if mh then speedCache.mh,speedCache.oh=mh,oh end
    if rg then speedCache.rg=rg end
    return mh or speedCache.mh,(mh and oh) or speedCache.oh,rg or speedCache.rg
end
local swingLog
local function slog(text)
    if swingLog and #swingLog<300 then swingLog[#swingLog+1]=string.format("%.1f %s",GetTime()-swingLog.t0,text) end
end
function C.swingDebug()
    ThorCompanionAccountDB=ThorCompanionAccountDB or {}
    swingLog={t0=GetTime()}
    ThorCompanionAccountDB.log=swingLog
    swingLog[1]="swing "..date("%Y-%m-%d %H:%M:%S").." speeds "..tostring(speedCache.mh).."/"..tostring(speedCache.oh).."/"..tostring(speedCache.rg)
        .." combatlog="..tostring(C.swingCLEU)
    -- the range answers too, once a second
    local n=0
    local function probe()
        if not swingLog or n>=20 then return end
        n=n+1
        if C.padRangeProbe then slog(C.padRangeProbe()) end
        C_Timer.After(1,probe)
    end
    probe()
    print("|cff66ccffThorCompanion|r: swing log for 20 s: attack something, then /reload and send the file")
    C_Timer.After(20,function() slog("done"); swingLog=nil end)
end
local function startSwing(t,dur)
    if not dur or dur<=0 then slog("no readable speed") return end
    t.start,t.dur=GetTime(),dur
end
local swingEvents=CreateFrame("Frame")
local cleuOK=pcall(swingEvents.RegisterEvent,swingEvents,"COMBAT_LOG_EVENT_UNFILTERED")
C.swingCLEU=cleuOK
-- Without the combat log (addons can't have it here): auto attack's own
-- start, then one swing per attack speed while it stays on, kept in step
-- with your target being hit or missed (UNIT_COMBAT) where it lines up.
swingEvents:RegisterEvent("PLAYER_ENTER_COMBAT")
swingEvents:RegisterEvent("PLAYER_LEAVE_COMBAT")
swingEvents:RegisterUnitEvent("UNIT_COMBAT","target")
swingEvents:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
swingEvents:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
swingEvents:RegisterEvent("PLAYER_ENTERING_WORLD")
swingEvents:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
swingEvents:RegisterEvent("UNIT_ATTACK_SPEED")
swingEvents:RegisterEvent("PLAYER_REGEN_ENABLED")
swingEvents:SetScript("OnEvent",function(_,event,...)
    local unit,_,spellID=...
    if event=="COMBAT_LOG_EVENT_UNFILTERED" then
        if not CombatLogGetCurrentEventInfo then return end
        local info={CombatLogGetCurrentEventInfo()}
        local sub,src=info[2],info[4]
        if not (C.readable(sub) and C.readable(src)) then slog("unreadable combat log event") return end
        if src~=UnitGUID("player") then return end
        C.swingSawLog=true
        slog(tostring(sub).." 13="..tostring(C.readable(info[13]) and info[13]).." 21="..tostring(C.readable(info[21]) and info[21]))
        local mh,oh=speeds()
        if sub=="SWING_DAMAGE" then
            if info[21] then startSwing(swing.oh,oh) else startSwing(swing.mh,mh) end
        elseif sub=="SWING_MISSED" then
            if info[13] then startSwing(swing.oh,oh) else startSwing(swing.mh,mh) end
        elseif (sub=="SPELL_DAMAGE" or sub=="SPELL_MISSED") and NEXTSWING[info[13] or ""] then
            startSwing(swing.mh,mh)
        end
    elseif event=="PLAYER_ENTER_COMBAT" then
        slog("auto attack on")
        swing.auto=true
        local mh,oh=speeds()
        startSwing(swing.mh,mh)
        if oh then startSwing(swing.oh,oh) end
    elseif event=="PLAYER_LEAVE_COMBAT" then
        slog("auto attack off")
        swing.auto=false
    elseif event=="UNIT_COMBAT" then
        if cleuOK and C.swingSawLog then return end
        local a=select(2,...)
        slog("target "..tostring(C.readable(a) and a or "?"))
        local t=swing.mh
        if swing.auto and t.start and t.dur and C.readable(a) and a~="HEAL" then
            local now=GetTime()
            local due=t.start+t.dur
            if math.abs(now-due)<.35 then t.start=now end
        end
    elseif event=="PLAYER_EQUIPMENT_CHANGED" or event=="UPDATE_SHAPESHIFT_FORM" or event=="PLAYER_ENTERING_WORLD" then
        speeds()
    elseif event=="UNIT_SPELLCAST_SUCCEEDED" then
        if unit=="player" then slog("cast "..tostring(C.readable(spellID) and spellID)) end
        if unit=="player" and C.readable(spellID) and RANGED[spellID] then
            local _,_,rg=speeds()
            startSwing(swing.rg,rg)
        end
    elseif event=="UNIT_ATTACK_SPEED" then
        -- a haste change: what's left of each swing scales with the speed
        if unit~="player" then return end
        local mh,oh=speeds()
        slog("speed "..tostring(mh).."/"..tostring(oh))
        for t,new in pairs({[swing.mh]=mh,[swing.oh]=oh}) do
            if t.start and new and t.dur and t.dur>0 then
                local done=(GetTime()-t.start)/t.dur
                if done<1 then t.dur=new; t.start=GetTime()-done*new end
            end
        end
    elseif event=="PLAYER_REGEN_ENABLED" then
        swing.mh.start,swing.oh.start,swing.rg.start=nil,nil,nil
    end
end)
-- 0..1 of a running swing (nil: none to show); 1 = ready
local function swingAt(t,now)
    if not t.start then return nil end
    local f=(now-t.start)/t.dur
    if f>=1 and swing.auto and not C.swingSawLog and (t==swing.mh or t==swing.oh) then
        -- (no combat log: the next swing is assumed to follow at once)
        local n=math.floor(f)
        t.start=t.start+n*t.dur
        f=(now-t.start)/t.dur
    end
    if f>=1 then
        -- kept full while still attacking, dropped a moment after otherwise
        local attacking=false
        pcall(function()
            attacking=IsCurrentSpell(6603) or IsCurrentSpell(75) or IsCurrentSpell(5019)
                or (IsAutoRepeatSpell and (IsAutoRepeatSpell(C_Spell.GetSpellName(75) or "") or IsAutoRepeatSpell(C_Spell.GetSpellName(5019) or "")))
        end)
        if not attacking and now-t.start>t.dur+1.5 then t.start=nil return nil end
        return 1,0
    end
    return f,t.dur-(now-t.start)
end
function home:build(frame)
    self.health=bar(frame,0,0,285,26)
    self.power=bar(frame,291,0,285,26)
    local mana=CreateFrame("StatusBar",nil,self.power.f)
    mana:SetPoint("BOTTOMLEFT",self.power.f,"BOTTOMLEFT",0,0)
    mana:SetSize(self.power.w,4)
    mana:SetFrameLevel(self.power.f:GetFrameLevel()+1)
    C.fill(mana,.045,.085,.15)
    mana:SetStatusBarTexture("Interface/Buttons/WHITE8X8")
    mana:SetStatusBarColor(.20,.56,1,1)
    mana:SetMinMaxValues(0,1); mana:SetValue(0)
    mana:Hide()
    self.power.mana=mana
    self.dock=box(frame,0,-33,576,151)
    self.dockText=label(self.dock,12,-51,552,18)
    self.extraRow=box(frame,0,-187,576,46)
    if C.newPadView then self.padView=C.newPadView(self.dock,self.extraRow) end
    self.extras={}
    for i,entry in ipairs(extraKeys) do
        local slot=CreateFrame("Frame",nil,self.extraRow)
        slot:SetSize(92,46); slot:SetPoint("TOPLEFT",(i-1)*96+2,0)
        local disc=CreateFrame("Frame",nil,slot)
        disc:SetSize(38,38); disc:SetPoint("LEFT",3,0)
        local icon=disc:CreateTexture(nil,"ARTWORK")
        icon:SetAllPoints(disc)
        if disc.CreateMaskTexture and icon.AddMaskTexture then
            local mask=disc:CreateMaskTexture()
            mask:SetTexture("Interface/CharacterFrame/TempPortraitAlphaMask","CLAMPTOBLACKADDITIVE","CLAMPTOBLACKADDITIVE")
            mask:SetAllPoints(icon); icon:AddMaskTexture(mask)
            disc.mask=mask
        end
        local rim=disc:CreateTexture(nil,"OVERLAY")
        rim:SetAllPoints(disc)
        local _,_,rule=cf()
        if not (rule and rule.ringAtlas and pcall(rim.SetAtlas,rim,rule.ringAtlas)) then
            rim:SetTexture("Interface/Buttons/UI-Quickslot2")
        end
        local cd=CreateFrame("Cooldown",nil,disc,"CooldownFrameTemplate")
        cd:SetAllPoints(icon); cd:EnableMouse(false)
        call(cd.SetDrawEdge,cd,false)
        call(cd.SetSwipeTexture,cd,"Interface/CharacterFrame/TempPortraitAlphaMask")
        call(cd.SetUseCircularEdge,cd,true)
        local key=C.label(slot,14)
        key:SetPoint("LEFT",disc,"RIGHT",3,0)
        slot:Hide()
        self.extras[i]={key=entry[1],frame=slot,icon=icon,cooldown=cd}
        key:SetText(entry[2])
    end
    -- Cast bar: the spell's icon, then the bar across the rest of the row,
    -- with how much it has been pushed back (+0.5s) on the right.
    local castIcon=CreateFrame("Frame",nil,frame)
    castIcon:SetSize(27,27); castIcon:SetPoint("TOPLEFT",0,-236)
    C.fill(castIcon,.12,.15,.18)
    self.castIcon=castIcon:CreateTexture(nil,"ARTWORK")
    self.castIcon:SetPoint("TOPLEFT",1,-1); self.castIcon:SetPoint("BOTTOMRIGHT",-1,1)
    self.castIcon:SetTexCoord(.08,.92,.08,.92)
    self.cast=bar(frame,31,-236,545,27)
    self.castDelay=C.label(self.cast.f,15)
    self.castDelay:SetFont(STANDARD_TEXT_FONT,15,"OUTLINE")
    self.castDelay:SetPoint("RIGHT",-8,0)
    self.castDelay:SetTextColor(1,.35,.3)
    -- swing timers: in the cast row when nothing is being cast (main hand
    -- / off hand, or ranged), and a thin main-hand strip under a cast
    local row=CreateFrame("Frame",nil,frame)
    row:SetPoint("TOPLEFT",0,-236); row:SetSize(576,27); row:Hide()
    self.swingRow=row
    local function swingBar(y,h,r,g,b)
        local f=CreateFrame("StatusBar",nil,row)
        f:SetPoint("TOPLEFT",0,y); f:SetSize(576,h)
        C.fill(f,.12,.15,.18)
        f:SetStatusBarTexture("Interface/Buttons/WHITE8X8")
        f:SetStatusBarColor(r,g,b,1); f:SetMinMaxValues(0,1)
        local t=C.label(f,12); t:SetFont(STANDARD_TEXT_FONT,12,"OUTLINE"); t:SetPoint("LEFT",6,0)
        f.text=t
        return f
    end
    self.swingMH=swingBar(0,13,.80,.78,.70)
    self.swingOH=swingBar(-14,13,.55,.58,.62)
    local strip=CreateFrame("StatusBar",nil,self.cast.f)
    strip:SetPoint("BOTTOMLEFT"); strip:SetPoint("BOTTOMRIGHT"); strip:SetHeight(3)
    strip:SetStatusBarTexture("Interface/Buttons/WHITE8X8")
    strip:SetStatusBarColor(.95,.92,.8,.9); strip:SetMinMaxValues(0,1); strip:Hide()
    self.swingStrip=strip
    -- The current Polestar step in the Guide tab's style: gold step title,
    -- then goal rows from the current one on (current row highlighted,
    -- finished ones dimmed), as many as fit.
    local objective=box(frame,0,-272,305,106)
    self.objectiveBox=objective
    self.objective=label(objective,9,-6,287,17)
    self.objective:SetTextColor(.9,.8,.55)
    if self.objective.SetMaxLines then self.objective:SetMaxLines(1) end
    self.goalRows={}
    for i=1,4 do
        local row=CreateFrame("Frame",nil,objective)
        local bg=C.fill(row,.095,.105,.12)
        local text=label(row,6,-4,275,14)
        if text.SetMaxLines then text:SetMaxLines(2) end
        row:Hide()
        self.goalRows[i]={row,text,bg}
    end
    local mapBox=box(frame,312,-272,264,151)
    self.map=C.newMap(mapBox,258,145)
    self.map.compact=true
    self.map.maxZoom=24
    -- Separate button covers the map: a tap opens the full view; no duplicate
    -- live Minimap frame or mouse/secure manipulation.
    -- The continent map as the minimap: only with /thorcompanion homemap
    -- world. Default: the game's own minimap, docked.
    if C.newWorldCanvas then
        self.world=C.newWorldCanvas(mapBox,258,145)
        self.world.compact=true
        self.world.noName=true
        self.world.art:Hide()
    end
    local mapTap=CreateFrame("Button",nil,mapBox); mapTap:SetAllPoints(mapBox)
    if mapTap.SetFrameLevel and self.map.art.GetFrameLevel then
        local top=self.map.art:GetFrameLevel()
        if self.world then top=math.max(top,self.world.art:GetFrameLevel()) end
        mapTap:SetFrameLevel(top+1)
    end
    mapTap:SetScript("OnClick",function() C.selectPage("map") end)
    C.createMinimapDock(mapBox,self.map.art,mapTap)
    local level=mapTap:GetFrameLevel()+2
    self.auras=C.newHomeAuras(mapBox,level)
    local function zoomButton(text,y,factor)
        local b,bg,l=C.button(mapBox,text,28,28,function()
            if self.worldOn then
                local w=self.world
                C.db.homeWorldZoom=math.max(1,math.min(40,(C.number(C.db.homeWorldZoom) or w.z)*factor))
                w.target={x=w.cx,y=w.cy,z=C.db.homeWorldZoom}
                return
            end
            if C.zoomNativeMinimap(factor>1 and 1 or -1) then return end
            local z=C.number(C.db.homeZoom) or 4
            C.db.homeZoom=math.max(1,math.min(self.map.maxZoom,z*factor))
            C.refresh()
        end)
        b:SetPoint("BOTTOMRIGHT",mapBox,"BOTTOMRIGHT",-3,y)
        b:SetFrameLevel(level+5)
        b:SetFrameStrata("HIGH")
        b:SetAlpha(.7)
        bg:SetAlpha(.55)
        l:SetFont(STANDARD_TEXT_FONT,20,"OUTLINE")
    end
    zoomButton("+",34,1.4); zoomButton("-",3,1/1.4)
    self.zone=label(frame,0,-387,305,15)
    self.mapStatus=label(frame,0,-407,305,13)
    -- Home body ends at y=450 and the tabs start six units below it.
    self.xp=bar(frame,0,-428,576,22)
    local b=self.xp
    b.h=22
    b.rested=b.f:CreateTexture(nil,"ARTWORK",nil,2)
    b.rested:SetColorTexture(.38,.76,.95,1)
    b.quest=b.f:CreateTexture(nil,"ARTWORK",nil,3)
    b.quest:SetColorTexture(91/255,149/255,80/255,1)
    b.restText=C.label(b.f,13); b.restText:SetFont(STANDARD_TEXT_FONT,13,"OUTLINE")
    b.restText:SetPoint("LEFT",6,0); b.restText:SetWidth(198)
    b.questText=C.label(b.f,13); b.questText:SetFont(STANDARD_TEXT_FONT,13,"OUTLINE")
    b.questText:SetPoint("RIGHT",-6,0); b.questText:SetWidth(198); b.questText:SetJustifyH("RIGHT")
end
function home:live(dt)
    if self.padOn then self.padView:update(false) end
    local h,m=call(UnitHealth,"player"),call(UnitHealthMax,"player")
    updateBar(self.health,h,m,"Health",healthColor())
    local power,token=call(UnitPowerType,"player")
    power=C.number(power)
    local color=powerColors[C.text(token)] or {.4,.48,.72}
    local name=C.text(token,"Resource")
    name=name:sub(1,1)..name:sub(2):lower()
    updateBar(self.power,call(UnitPower,"player",power),call(UnitPowerMax,"player",power),name,unpack(color))
    updateManaStrip(self.power,C.text(token))
    local cast,_,texture,startMS,endMS=call(UnitCastingInfo,"player")
    local channel=false
    if not cast then cast,_,texture,startMS,endMS=call(UnitChannelInfo,"player"); channel=true end
    local start,finish,now=C.number(startMS),C.number(endMS),C.number(call(GetTime))
    if C.text(cast)~="" and start and finish and finish>start and now then
        -- pushback: how far the end has moved since the cast began (later
        -- for a cast, earlier for a channel)
        local key=C.text(cast)..":"..start..(channel and ":c" or "")
        if self.castKey~=key then self.castKey,self.castEnd=key,finish end
        local moved=(finish-self.castEnd)/1000
        local duration=finish-start
        local value=math.max(0,math.min(duration,channel and finish-now*1000 or now*1000-start))
        self.cast.f:SetMinMaxValues(0,duration); self.cast.f:SetValue(value)
        self.cast.f:SetStatusBarColor(.75,.53,.2,1)
        self.cast.text:SetText(C.text(cast).."  "..string.format("%.1fs",math.max(0,finish-now*1000)/1000))
        if math.abs(moved)>=.05 then
            self.castDelay:SetText(string.format("%+.1fs",moved))
        else self.castDelay:SetText("") end
        if pcall(self.castIcon.SetTexture,self.castIcon,texture) then self.castIcon:Show() end
    else
        self.castKey=nil
        self.cast.f:SetMinMaxValues(0,1); self.cast.f:SetValue(0); self.cast.text:SetText("No cast")
        self.castDelay:SetText("")
        self.castIcon:SetTexture(nil); self.castIcon:Hide()
    end
    self:swingLive(self.castKey~=nil)
    if self.worldOn then self:followWorld(dt)
    elseif not C.nativeMinimapActive() then self.map:live(dt,true) end
end
function home:swingLive(casting)
    if not self.swingRow then return end
    local now=GetTime()
    local mf,ml=swingAt(swing.mh,now)
    local of,ol=swingAt(swing.oh,now)
    local rf,rl=swingAt(swing.rg,now)
    -- (a ranged swing more recent than the melee one wins the row)
    local ranged=rf and (not mf or (swing.rg.start or 0)>(swing.mh.start or 0))
    local first,firstLeft,second,secondLeft,a,b
    if ranged then first,firstLeft,a=rf,rl,"Ranged"
    elseif mf then first,firstLeft,a=mf,ml,"Main hand"; second,secondLeft,b=of,ol,"Off hand" end
    if casting or not first then
        self.swingRow:Hide()
        if casting and first then self.swingStrip:SetValue(first); self.swingStrip:Show() else self.swingStrip:Hide() end
        return
    end
    self.swingStrip:Hide()
    local function fill(bar,f,left,name,y,h)
        bar:ClearAllPoints(); bar:SetPoint("TOPLEFT",0,y); bar:SetHeight(h)
        bar:SetValue(f)
        bar.text:SetText(f>=1 and (name.."  ready") or string.format("%s  %.1fs",name,left))
        bar:Show()
    end
    if second then
        fill(self.swingMH,first,firstLeft,a,0,13)
        fill(self.swingOH,second,secondLeft,b,-14,13)
    else
        fill(self.swingMH,first,firstLeft,a,0,27)
        self.swingMH:SetStatusBarColor(ranged and .45 or .80,ranged and .78 or .78,ranged and .45 or .70,1)
        self.swingOH:Hide()
    end
    if second then self.swingMH:SetStatusBarColor(.80,.78,.70,1) end
    self.swingRow:Show()
end
-- Minimap on the continent map: centred on the player at the Home zoom
-- (+/-; first time: twice the zone's own zoom). The view eases along
-- with the player; redrawn at most 15 times a second.
function home:followWorld(dt)
    local w=self.world
    local x,y=C.playerPosition(w.cid)
    if x then
        local z=C.number(C.db.homeWorldZoom)
        if not z then
            z=w.playerZone and w:zoneZoom(w.playerZone)*2 or 8
            C.db.homeWorldZoom=z
        end
        w.target={x=x,y=y,z=z}
    end
    self.worldElapsed=(self.worldElapsed or 0)+(dt or 0)
    if dt and dt>0 and self.worldElapsed<1/15 then return end
    w:live(self.worldElapsed)
    self.worldElapsed=0
end
-- Goal text without links or inline icons (as in the Guide tab).
local function plain(s)
    return (C.text(s):gsub("|H.-|h(.-)|h","%1"):gsub("|T.-|t",""):gsub("|A.-|a",""))
end
function home:goalList(view)
    local goals={}
    local started=false
    for _,goal in ipairs(view and view.goals or {}) do
        if not goal.folded and goal.status~="na" then
            if goal.index==view.current then started=true end
            if started then goals[#goals+1]=goal end
        end
    end
    -- No current goal marked: show the step's goals from the top.
    if #goals==0 and view then
        for _,goal in ipairs(view.goals or {}) do
            if not goal.folded and goal.status~="na" then goals[#goals+1]=goal end
        end
    end
    local top,bottom=28,self.objectiveBox:GetHeight()-4
    for i,r in ipairs(self.goalRows) do
        local goal=goals[i]
        local shown=false
        if goal then
            local current=goal.index==view.current
            -- ASCII prefixes also work with the client's limited game font.
            local info=false
            local prefix=info and "" or goal.status=="done" and "[Done] " or current and "> " or "- "
            r[2]:SetText(prefix..plain(goal.text or goal.t)..(goal.countText and ("  "..C.text(goal.countText)) or ""))
            if info then r[2]:SetTextColor(.62,.78,.9)
            else r[2]:SetTextColor(goal.status=="done" and .55 or .92,goal.status=="done" and .8 or .94,.82) end
            r[3]:SetColorTexture(current and .15 or .095,current and .22 or .105,current and .26 or .12,1)
            local measured=r[2].GetStringHeight and r[2]:GetStringHeight()
            local rh=(measured and measured>0 and measured or 16)+8
            if top+rh<=bottom or i==1 then
                r[1]:ClearAllPoints()
                r[1]:SetPoint("TOPLEFT",self.objectiveBox,"TOPLEFT",4,-top)
                r[1]:SetSize(self.objectiveBox:GetWidth()-8,math.min(rh,bottom-top))
                top=top+rh+3
                shown=true
            end
        end
        r[1]:SetShown(shown)
    end
end
function home:refresh()
    -- Our controller bar, when it runs, in place of ControllerForever's
    local ours=self.padView and C.pad and C.pad.applied and true or false
    if self.padView then
        if self.padOn~=ours then self.padOn=ours; self.padView:SetShown(ours) end
        if ours then self.padView:update(true) end
    end
    local pd,row=cf()
    local configured=C.db and C.db.dockCF

    self.dockText:SetShown(not home.attached and not ours)
    self.dockText:SetText(not pd and "ControllerForever not loaded" or configured and "Waiting for ControllerForever compact crosses" or "Dock ControllerForever's compact bar here")
    local p=_G.Polestar
    local e=p and p.Engine
    local t="No active Polestar guide"
    local view
    if C.guideReady and C.guideReady() and e then
        local g=call(e.GetGuide)
        local idx=call(e.GetStepIndex)
        view=idx and call(e.GetStepView,idx,true)
        if view then t=C.text(view.title,g and C.text(g.title) or "Guide") end
    end
    self.objective:SetText(plain(t))
    self:goalList(view)
    local id=C.playerMap()
    local x,y=C.playerPosition(id)
    local cid=self.world and C.db.homeMap=="world" and C.continentOf(id)
    if cid then
        local w=self.world
        if not self.worldOn then
            self.worldOn=true
            self.map.art:Hide()
            w.art:Show()
            w.snap=true
        end
        w:setMap(cid)
        w.playerZone=w:zoneFor(id)
        w.extraZones=w.playerZone and {w.playerZone} or {}
        if w.snap then
            w.snap=nil
            local px,py=C.playerPosition(cid)
            local z=C.number(C.db.homeWorldZoom) or (w.playerZone and w:zoneZoom(w.playerZone)*2) or 8
            if px then w:setView(px,py,z) end
        end
        w:update()
        if C.renderMapOverlays then C.renderMapOverlays(w,cid) end
        w.markerState=nil
        w:player()
    elseif self.worldOn then
        self.worldOn=false
        self.world.art:Hide()
        self.map.art:Show()
    end
    if not cid and not C.nativeMinimapActive() then
        self.map:prepare(id)
        if x then self.map:focus(x,y,C.number(C.db.homeZoom) or 4,false) end
        self.map:update(id)
        if C.renderMapOverlays then C.renderMapOverlays(self.map,id) end
    end
    self.zone:SetText(C.text(call(GetZoneText),"Nearby map")..(x and string.format("  %.1f, %.1f",x,y) or ""))
    self.mapStatus:SetText(cid and "" or (C.minimapDockSummary and C.minimapDockSummary() or ""))
    updateXP(self.xp)
    self.auras:refresh()
    self:live(0)
end
C.register("home","Home",home)
