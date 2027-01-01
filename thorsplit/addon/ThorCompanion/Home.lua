-- Home is an ordinary addon panel: health / power / XP, our controller
-- bar's picture (PadView), the cast and swing row, the Polestar step and
-- the map.
local _, C = ...
local home={}
local function combat() return InCombatLockdown and InCombatLockdown() end
local function safe(f)
    return f and not (f.IsForbidden and f:IsForbidden()) and not (f.IsProtected and f:IsProtected())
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
        -- (the bar follows every tick, its numbers ten times a second)
        local now=GetTime()
        if ok and b.textAt and now-b.textAt<.095 and now>=b.textAt then return end
        b.textAt=now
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
            -- (toned down for the bright classes: white numbers on a
            -- priest's white bar couldn't be read)
            local light=.3*color.r+.59*color.g+.11*color.b
            local k=light>.6 and .6/light or 1
            return color.r*k,color.g*k,color.b*k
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
        return false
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
    return true
end
local function buildXP(frame,x,y,w,h)
    local b=bar(frame,x,y,w,h)
    b.h=h
    b.rested=b.f:CreateTexture(nil,"ARTWORK",nil,2)
    b.rested:SetColorTexture(.38,.76,.95,1)
    b.quest=b.f:CreateTexture(nil,"ARTWORK",nil,3)
    b.quest:SetColorTexture(91/255,149/255,80/255,1)
    b.restText=C.label(b.f,13); b.restText:SetFont(STANDARD_TEXT_FONT,13,"OUTLINE")
    b.restText:SetPoint("LEFT",6,0); b.restText:SetWidth(198)
    b.questText=C.label(b.f,13); b.questText:SetFont(STANDARD_TEXT_FONT,13,"OUTLINE")
    b.questText:SetPoint("RIGHT",-6,0); b.questText:SetWidth(198); b.questText:SetJustifyH("RIGHT")
    return b
end
-- (the desktop layout has one too; update says false with no XP to show)
C.xpBar={build=buildXP,update=updateXP}
-- Swing timers: the game times swings itself (its own swing bars,
-- SwingTimerMainHandFrame / OffHand / Ranged, switched on by the
-- showSwingTimer setting). Its bars are only read and kept see-through;
-- ours, on Home, show the same value (a number the addon can't read in
-- combat goes on to our bar as it is: bars take one).
local GAMESWING={mh="SwingTimerMainHandFrame",oh="SwingTimerOffHandFrame",rg="SwingTimerRangedFrame"}
local function gameSwing(kind)
    local f=_G[GAMESWING[kind]]
    return type(f)=="table" and f.StatusBar and f or nil
end
-- the game's bars held see-through while ours show them
-- (state kept in our own table: nothing is written onto the game's frames)
local swingHooked,swingBusy={},{}
local function hideGameSwing(f)
    if swingHooked[f] then return end
    swingHooked[f]=true
    pcall(f.SetAlpha,f,0)
    pcall(hooksecurefunc,f,"SetAlpha",function(self,a)
        if swingBusy[self] or a==0 then return end
        swingBusy[self]=true; pcall(self.SetAlpha,self,0); swingBusy[self]=nil
    end)
end
-- each wand Shot: when, and the wand's speed
do
    local f=CreateFrame("Frame")
    f:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED","player")
    -- (by ID, or by name: this client may use another ID for Shoot)
    local shoot
    f:SetScript("OnEvent",function(_,_,_,_,id)
        shoot=shoot or (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(5019)) or "Shoot"
        local ok,isShoot=pcall(function()
            if id==5019 then return true end
            local n=C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)
            return n==shoot
        end)
        C.lastCast=C.lastCast or {}
        if #C.lastCast<20 then C.lastCast[#C.lastCast+1]=tostring(id) end
        if not (ok and isShoot) then return end
        local speed=UnitRangedDamage and UnitRangedDamage("player")
        if not (C.readable(speed) and type(speed)=="number" and speed>0) then speed=1.5 end
        C.wandShot={at=GetTime(),dur=speed}
    end)
end
local swingSetup
local function setupSwing()
    if swingSetup then return end
    if InCombatLockdown and InCombatLockdown() then return end
    swingSetup=true
    local ok,v=pcall(GetCVar,"showSwingTimer")
    if ok and v~=nil and v~="1" then pcall(SetCVar,"showSwingTimer","1") end
end
C.swingSetup=setupSwing
-- (into self: Home, or the desktop layout's loose cast bar)
local function buildCast(self,frame,y,w)
    -- Cast bar: the spell's icon, then the bar across the rest of the row,
    -- with how much it has been pushed back (+0.5s) on the right.
    local mid=(w-62)/2
    local castIcon=CreateFrame("Frame",nil,frame)
    castIcon:SetSize(27,27); castIcon:SetPoint("TOPLEFT",0,y)
    C.fill(castIcon,.12,.15,.18)
    self.castIcon=castIcon:CreateTexture(nil,"ARTWORK")
    self.castIcon:SetPoint("TOPLEFT",1,-1); self.castIcon:SetPoint("BOTTOMRIGHT",-1,1)
    self.castIcon:SetTexCoord(.08,.92,.08,.92)
    self.cast=bar(frame,31,y,w-31,27)
    local cb=self.cast.f
    cb.icon=self.castIcon
    cb.fill=cb:GetStatusBarTexture()
    cb.idle=C.label(cb,14,{.42,.48,.54}) -- (quiet: nothing is happening)
    cb.idle:SetPoint("CENTER",cb,"LEFT",mid,0)
    cb.idle:SetText("No cast")
    local top=CreateFrame("Frame",nil,cb); top:SetAllPoints(cb)
    top:SetFrameLevel(cb:GetFrameLevel()+3)
    cb.words=top
    top:SetAlpha(0)
    cb.fill:SetAlpha(0)
    self.cast.text:SetParent(top); self.cast.text:ClearAllPoints(); self.cast.text:SetPoint("CENTER",cb,"LEFT",mid,0)
    self.cast.text:SetWidth(w-216); self.cast.text:SetJustifyH("CENTER")
    if self.cast.text.SetMaxLines then self.cast.text:SetMaxLines(1) end
    self.castTime=C.label(top,16); self.castTime:SetFont(STANDARD_TEXT_FONT,16,"OUTLINE")
    self.castTime:SetPoint("RIGHT",cb,"RIGHT",-8,0); self.castTime:SetJustifyH("RIGHT")
    self.castDelay=C.label(top,15)
    self.castDelay:SetFont(STANDARD_TEXT_FONT,15,"OUTLINE")
    self.castDelay:SetPoint("RIGHT",cb,"RIGHT",-62,0); self.castDelay:SetJustifyH("RIGHT")
    self.castDelay:SetTextColor(1,.35,.3)
end
-- (after buildCast, over the same place)
local function buildSwing(self,frame,y,w)
    -- swing timers: in the cast row when nothing is being cast (main hand
    -- / off hand, or ranged), and a thin main-hand strip under a cast
    local row=CreateFrame("Frame",nil,frame)
    row:SetPoint("TOPLEFT",0,y); row:SetSize(w,27); row:Hide()
    self.swingRow,self.swingW=row,w
    local sIconBox=CreateFrame("Frame",nil,row)
    sIconBox:SetSize(27,27); sIconBox:SetPoint("TOPLEFT",0,0); sIconBox:Hide()
    C.fill(sIconBox,.12,.15,.18)
    self.swingIconBox=sIconBox
    self.swingIcon=sIconBox:CreateTexture(nil,"ARTWORK")
    self.swingIcon:SetPoint("TOPLEFT",1,-1); self.swingIcon:SetPoint("BOTTOMRIGHT",-1,1)
    self.swingIcon:SetTexCoord(.08,.92,.08,.92)
    local function swingBar(top,h,r,g,b)
        local f=CreateFrame("StatusBar",nil,row)
        f:SetPoint("TOPLEFT",0,top); f:SetSize(w,h)
        C.fill(f,.12,.15,.18)
        f:SetStatusBarTexture("Interface/Buttons/WHITE8X8")
        f:SetStatusBarColor(r,g,b,1); f:SetMinMaxValues(0,1)
        local t=C.label(f,12); t:SetFont(STANDARD_TEXT_FONT,12,"OUTLINE"); t:SetPoint("LEFT",6,0)
        f.text=t
        local tm=C.label(f,12); tm:SetFont(STANDARD_TEXT_FONT,12,"OUTLINE"); tm:SetPoint("RIGHT",-6,0)
        f.time=tm
        return f
    end
    self.swingMH=swingBar(0,13,.80,.78,.70)
    self.swingOH=swingBar(-14,13,.55,.58,.62)
    local strip=CreateFrame("StatusBar",nil,self.cast.f)
    strip:SetPoint("BOTTOMLEFT"); strip:SetPoint("BOTTOMRIGHT"); strip:SetHeight(3)
    strip:SetStatusBarTexture("Interface/Buttons/WHITE8X8")
    strip:SetStatusBarColor(.95,.92,.8,.9); strip:SetMinMaxValues(0,1); strip:Hide()
    self.swingStrip=strip
end
-- (into self: Home, or the column beside the pages on a wide screen)
local function buildObjective(self,frame,x,y,w,h,rows)
    -- The current Polestar step in the Guide tab's style: gold step title,
    -- then goal rows from the current one on (current row highlighted,
    -- finished ones dimmed), as many as fit.
    local objective=box(frame,x,y,w,h)
    self.objectiveBox=objective
    self.objective=label(objective,9,-6,w-18,17)
    self.objective:SetTextColor(.9,.8,.55)
    if self.objective.SetMaxLines then self.objective:SetMaxLines(1) end
    -- (a quest on a timer: its time, in the corner; the title makes room)
    self.questTimer=C.label(objective,17); self.questTimer:SetPoint("TOPRIGHT",-9,-6); self.questTimer:SetJustifyH("RIGHT")
    C.questTimerLabel(self.questTimer)
    C.onQuestTimers(function(list) self.objective:SetWidth(list[1] and w-88 or w-18) end)
    self.goalRows={}
    for i=1,rows do
        local row=CreateFrame("Frame",nil,objective)
        local bg=C.fill(row,.095,.105,.12)
        local text=label(row,6,-4,w-30,14)
        if text.SetMaxLines then text:SetMaxLines(2) end
        row:Hide()
        self.goalRows[i]={row,text,bg}
    end
    -- the step's instructions, in the space the goals leave
    self.note=C.label(objective,12,{.76,.73,.66}); self.note:SetWidth(w-20); self.note:Hide()
    if self.note.SetWordWrap then self.note:SetWordWrap(true) end
end
function home:build(frame)
    self.health=bar(frame,0,0,285,26)
    if C.healthExtras then self.health.extras=C.healthExtras(self.health.f,true) end
    -- rested: the game's own "zzz" in the health bar's top-left corner
    -- while you're somewhere that gives rested XP (inn, city)
    local rest=CreateFrame("Frame",nil,self.health.f)
    rest:SetSize(26,26); rest:SetPoint("TOPLEFT",self.health.f,"TOPLEFT",-6,8)
    rest:SetFrameLevel(self.health.f:GetFrameLevel()+5)
    local zzz=rest:CreateTexture(nil,"OVERLAY")
    zzz:SetAllPoints(rest)
    zzz:SetTexture("Interface/CharacterFrame/UI-StateIcon")
    zzz:SetTexCoord(0,.5,0,.421875)
    rest:Hide()
    self.rested=rest
    -- the rez and dispel radars, at the right end while they have someone
    -- to act on: the spell's picture in a coloured rim, gently pulsing
    self.radarMarks={}
    for i,name in ipairs({"dispel","rez"}) do
        local m=CreateFrame("Frame",nil,self.health.f)
        m:SetSize(24,24); m:SetPoint("RIGHT",self.health.f,"RIGHT",-1-(i-1)*26,0)
        m:SetFrameLevel(self.health.f:GetFrameLevel()+6)
        m.rim=m:CreateTexture(nil,"BACKGROUND"); m.rim:SetAllPoints()
        m.icon=m:CreateTexture(nil,"ARTWORK")
        m.icon:SetPoint("TOPLEFT",2,-2); m.icon:SetPoint("BOTTOMRIGHT",-2,2)
        m.icon:SetTexCoord(.08,.92,.08,.92)
        m:Hide()
        self.radarMarks[name]=m
    end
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
    self.extraRow=box(frame,0,-187,576,46)
    if C.newPadView then self.padView=C.newPadView(self.dock,self.extraRow) end
    -- (why the pads are off, in their place)
    self.padNote=C.label(self.dock,15,{.62,.69,.75})
    self.padNote:SetPoint("CENTER"); self.padNote:SetWidth(520); self.padNote:SetJustifyH("CENTER")
    buildCast(self,frame,-236,576)
    buildSwing(self,frame,-236,576)
    -- (wide: the guide's big map is beside all this, Side.lua, and the step
    -- gets the small map's room)
    if C.pageExtra()>0 then
        buildObjective(self,frame,0,-272,576,151,6)
        self.xp=buildXP(frame,0,-428,576,22)
        self.swingRow:SetFrameLevel(self.cast.f:GetFrameLevel()+10) -- (over "No cast")
        self.wide=true
        return
    end
    buildObjective(self,frame,0,-272,305,151,6)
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
    -- where you are, over the map's top right (buffs and debuffs keep the left)
    local place=CreateFrame("Frame",nil,mapBox)
    place:SetPoint("TOPRIGHT",-6,-5); place:SetSize(108,60)
    place:SetFrameLevel(level+3); place:SetFrameStrata("HIGH")
    self.zone=C.label(place,13); self.zone:SetFont(STANDARD_TEXT_FONT,13,"OUTLINE")
    self.zone:SetPoint("TOPRIGHT"); self.zone:SetWidth(108); self.zone:SetJustifyH("RIGHT")
    if self.zone.SetMaxLines then self.zone:SetMaxLines(2) end
    self.coords=C.label(place,12,{.8,.86,.9}); self.coords:SetFont(STANDARD_TEXT_FONT,12,"OUTLINE")
    self.coords:SetPoint("TOPRIGHT",self.zone,"BOTTOMRIGHT",0,-2); self.coords:SetJustifyH("RIGHT")
    self.clock=C.label(place,12,{.8,.86,.9}); self.clock:SetFont(STANDARD_TEXT_FONT,12,"OUTLINE")
    self.clock:SetPoint("TOPRIGHT",self.coords,"BOTTOMRIGHT",0,-2); self.clock:SetJustifyH("RIGHT")
    -- how long to the current objective (Polestar's way there), lower left
    local way=CreateFrame("Frame",nil,mapBox)
    way:SetPoint("BOTTOMLEFT",6,5); way:SetSize(100,18)
    way:SetFrameLevel(level+3); way:SetFrameStrata("HIGH")
    self.eta=C.label(way,14,{.6,.95,.68}); self.eta:SetFont(STANDARD_TEXT_FONT,14,"OUTLINE")
    self.eta:SetPoint("BOTTOMLEFT"); self.eta:SetJustifyH("LEFT")
    if C.etaLabel then C.etaLabel(self.eta,way) end
    self.xp=buildXP(frame,0,-428,576,22)
    -- The game's own marks on the square minimap aren't cut by its mask:
    -- what's above and below the map's box lies over them (the tabs too,
    -- raised in Core.lua).
    local over=frame:GetFrameLevel()+60
    for _,c in ipairs({{-233,39},{-423,33}}) do
        local cover=CreateFrame("Frame",nil,frame)
        cover:SetPoint("TOPLEFT",308,c[1]); cover:SetSize(272,c[2])
        cover:SetFrameLevel(over)
        C.fill(cover,.035,.04,.05)
    end
    for _,f in ipairs({self.extraRow,self.castIcon:GetParent(),self.cast.f,self.xp.f}) do
        f:SetFrameLevel(over+5)
    end
    self.swingRow:SetFrameLevel(over+10) -- (over the cast bar's "No cast")
end
local function castOpacity(b,alpha)
    b.fill:SetAlpha(alpha)
    b.icon:SetAlpha(alpha)
    b.words:SetAlpha(alpha)
    b.idle:SetAlpha(1-alpha)
end
local function castStep(b)
    local now=GetTime()*1000
    if b.ended then
        local t=math.min(1,math.max(0,(now-b.ended)/140))
        castOpacity(b,b.endAlpha*(1-t*t*(3-2*t)))
        if t==1 then
            b.ended=nil
            b:SetValue(0)
            b.icon:Hide()
            C.animate(b,nil)
        end
        return
    end
    b:SetValue(math.max(0,math.min(b.finish-b.start,b.channel and b.finish-now or now-b.start)))
    local t=math.min(1,math.max(0,(now-b.appeared)/90))
    b.castAlpha=t*t*(3-2*t)
    castOpacity(b,b.castAlpha)
end
local function copySwing(to,from)
    local sb=from.StatusBar
    local okM,lo,hi=pcall(sb.GetMinMaxValues,sb)
    if okM and lo~=nil and hi~=nil then pcall(to.SetMinMaxValues,to,lo,hi) end
    local okV,v=pcall(sb.GetValue,sb)
    if okV and v~=nil then pcall(to.SetValue,to,v) end
end
local function swingStep(b) copySwing(b,b.from) end
local function wandStep(b)
    local w=C.wandShot
    if not w then b:SetMinMaxValues(0,1); b:SetValue(0) return end
    b:SetMinMaxValues(0,w.dur); b:SetValue(math.min(w.dur,GetTime()-w.at))
end
local function setText(f,s) if f.was~=s then f.was=s; f:SetText(s) end end
local castEpoch,castGuid,castSpellID=0,nil,nil
do
    local f=CreateFrame("Frame")
    for _,e in ipairs({"UNIT_SPELLCAST_START","UNIT_SPELLCAST_STOP","UNIT_SPELLCAST_FAILED",
        "UNIT_SPELLCAST_INTERRUPTED","UNIT_SPELLCAST_DELAYED","UNIT_SPELLCAST_CHANNEL_START",
        "UNIT_SPELLCAST_CHANNEL_UPDATE","UNIT_SPELLCAST_CHANNEL_STOP"}) do
        pcall(f.RegisterUnitEvent,f,e,"player")
    end
    f:SetScript("OnEvent",function(_,event,_,guid,evSpell)
        if event=="UNIT_SPELLCAST_START" or event=="UNIT_SPELLCAST_CHANNEL_START" then
            castEpoch=castEpoch+1
            castGuid=(event=="UNIT_SPELLCAST_START" and C.readable(guid) and type(guid)=="string") and guid or nil
            castSpellID=C.number(evSpell)
        elseif event=="UNIT_SPELLCAST_STOP" or event=="UNIT_SPELLCAST_FAILED" or event=="UNIT_SPELLCAST_INTERRUPTED" then
            if castGuid and C.readable(guid) and type(guid)=="string" and guid~=castGuid then return end
            castEpoch=castEpoch+1
            castGuid,castSpellID=nil,nil
        elseif event=="UNIT_SPELLCAST_CHANNEL_STOP" then
            castEpoch=castEpoch+1
            castGuid,castSpellID=nil,nil
        elseif event=="UNIT_SPELLCAST_DELAYED" or event=="UNIT_SPELLCAST_CHANNEL_UPDATE" then
            if home.frame and home.frame:IsVisible() then pcall(home.live,home,0) end
            if C.desktopCast then C.desktopCast() end
        end
    end)
end
local SCHOOL_COLORS={
    [2]={.96,.80,.24},  -- Holy
    [4]={.92,.34,.14},  -- Fire
    [8]={.24,.76,.34},  -- Nature
    [16]={.22,.68,.96}, -- Frost
    [32]={.56,.28,.82}, -- Shadow
    [64]={.86,.46,.95}, -- Arcane
}
local function spellSchoolColor(spellID,rawName)
    local mask
    if spellID then
        local fn=(C_Spell and C_Spell.GetSpellSchoolMask) or GetSpellSchoolMask
        if type(fn)=="function" then mask=C.number(call(fn,spellID)) end
    end
    if mask and mask>1 then
        for _,bit in ipairs({2,4,8,16,32,64}) do
            if math.floor(mask/bit)%2==1 then return unpack(SCHOOL_COLORS[bit]) end
        end
    end
    local _,class=call(UnitClass,"player")
    if spellID then
        local descFn=(C_Spell and C_Spell.GetSpellDescription) or GetSpellDescription
        local desc=type(descFn)=="function" and C.text(call(descFn,spellID)):lower() or ""
        if desc~="" then
            if desc:find("holy damage",1,true) then return unpack(SCHOOL_COLORS[2])
            elseif desc:find("fire damage",1,true) then return unpack(SCHOOL_COLORS[4])
            elseif desc:find("nature damage",1,true) then return unpack(SCHOOL_COLORS[8])
            elseif desc:find("frost damage",1,true) then return unpack(SCHOOL_COLORS[16])
            elseif desc:find("shadow damage",1,true) then return unpack(SCHOOL_COLORS[32])
            elseif desc:find("arcane damage",1,true) then return unpack(SCHOOL_COLORS[64])
            elseif desc:find("heals ",1,true) or desc:find("restores ",1,true) and desc:find("health",1,true) then
                return unpack(SCHOOL_COLORS[(class=="DRUID" or class=="SHAMAN") and 8 or 2])
            end
        end
    end
    local low=C.text(rawName):lower()
    if low:find("holy",1,true) or low:find("smite",1,true) or low:find("heal",1,true) or low:find("renew",1,true) then return unpack(SCHOOL_COLORS[2])
    elseif low:find("fire",1,true) or low:find("flame",1,true) or low:find("pyro",1,true) or low:find("scorch",1,true) or low:find("immolate",1,true) then return unpack(SCHOOL_COLORS[4])
    elseif low:find("frost",1,true) or low:find("ice",1,true) or low:find("blizzard",1,true) then return unpack(SCHOOL_COLORS[16])
    elseif low:find("shadow",1,true) or low:find("mind ",1,true) or low:find("drain ",1,true) or low:find("curse ",1,true) then return unpack(SCHOOL_COLORS[32])
    elseif low:find("arcane",1,true) or low:find("polymorph",1,true) then return unpack(SCHOOL_COLORS[64])
    elseif low:find("wrath",1,true) or low:find("lightning",1,true) or low:find("rejuvenation",1,true) or low:find("regrowth",1,true) then return unpack(SCHOOL_COLORS[8]) end
    local cc=class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if cc and C.number(cc.r) then
        -- keep outlined castbar text readable on bright class colours (e.g. Priest white)
        local scale=(cc.r>.9 and cc.g>.9 and cc.b>.9) and .84 or 1
        return cc.r*scale,cc.g*scale,cc.b*scale
    end
    return .75,.53,.2
end
local function softInteractObject()
    if not (UnitExists and UnitExists("softinteract")) then return end
    if call(UnitCanAttack,"player","softinteract") or call(UnitIsPlayer,"softinteract") or call(UnitIsFriend,"player","softinteract") then return end
    local guid=C.text(call(UnitGUID,"softinteract"))
    if guid~="" and not guid:match("^GameObject%-") then return end
    local obj=C.text(call(UnitName,"softinteract"))
    return obj~="" and obj or nil
end
local function castLabel(raw)
    local t=C.text(raw):gsub("%s*%-%s*[Nn][Oo]%s+[Tt][Ee][Xx][Tt]%s*$",""):gsub("%s+$","")
    local low=t:lower()
    if low=="opening" or low=="opening container" then
        local obj=softInteractObject()
        if obj then return "Opening "..obj end
        return "Opening"
    end
    return t~="" and t or C.text(raw)
end
local function liveCast(self)
    local cast,_,texture,startMS,endMS,_,castID,_,spellID=call(UnitCastingInfo,"player")
    local channel=false
    if not cast then cast,_,texture,startMS,endMS,_,_,spellID=call(UnitChannelInfo,"player"); channel=true end
    spellID=C.number(spellID) or castSpellID
    local start,finish,now=C.number(startMS),C.number(endMS),C.number(call(GetTime))
    if C.text(cast)~="" and start and finish and finish>start and now then
        -- pushback: how far the end has moved since the cast began (later
        -- for a cast, earlier for a channel); keyed without startMS so
        -- pushback keeps the cast's original end time instead of resetting it
        local cid=(not channel and C.readable(castID) and type(castID)=="string") and castID or ""
        local key=castEpoch..":"..C.text(cast)..(channel and ":c:" or ":")..cid
        local b=self.cast.f
        if self.castKey~=key then
            self.castKey,self.castEnd=key,finish
            self.castTitle=castLabel(cast)
            b.appeared,b.ended=now*1000,nil
            local cr,cg,cb=spellSchoolColor(spellID,cast)
            b:SetStatusBarColor(cr,cg,cb,1)
            if pcall(self.castIcon.SetTexture,self.castIcon,texture) then self.castIcon:Show() end
        end
        local moved=(finish-self.castEnd)/1000
        if b.start~=start or b.finish~=finish then b:SetMinMaxValues(0,finish-start) end
        b.start,b.finish,b.channel=start,finish,channel
        castStep(b)
        C.animate(b,castStep)
        setText(self.cast.text,self.castTitle or castLabel(cast))
        setText(self.castTime,string.format("%.1fs",math.max(0,finish-now*1000)/1000))
        if math.abs(moved)>=.05 then
            setText(self.castDelay,string.format("%+.1fs",moved))
        else setText(self.castDelay,"") end
    elseif self.castKey then
        self.castKey=false
        self.castTitle=nil
        local b=self.cast.f
        local ended=GetTime()*1000
        if ended>=b.finish-45 then
            b:SetValue(b.channel and 0 or b.finish-b.start)
            setText(self.castTime,"0.0s")
        end
        b.ended,b.endAlpha=ended,b.castAlpha
        C.animate(b,castStep)
    end
end
local swingLive
local function castRow(self)
    liveCast(self)
    -- (which swing bars show, and their texts: ten times a second, or at
    -- once when a cast begins or ends)
    local casting,t=(self.castKey or self.cast.f.ended) and true or false,GetTime()
    if casting~=self.swingCasting or not self.swingAt or t-self.swingAt>=.095 then
        self.swingCasting,self.swingAt=casting,t
        swingLive(self,casting)
    end
end
function home:live(dt)
    if self.padOn then self.padView:update(false) end
    local h,m=call(UnitHealth,"player"),call(UnitHealthMax,"player")
    updateBar(self.health,h,m,"Health",healthColor())
    if self.health.extras then C.paintHealthExtras(self.health.extras,"player",m) end
    if self.rested then self.rested:SetShown(IsResting and IsResting() and true or false) end
    -- (your own removable debuff: an edge the game draws, in combat too)
    if self.dispelEdge==nil and C.healthDispel then self.dispelEdge=C.healthDispel(self.health.f) end
    for name,m in pairs(self.radarMarks or {}) do
        local r=C.radar and C.radar.ready and C.radar.ready(name)
        if r then
            if m.id~=r.id then
                m.id=r.id
                local c=name=="rez" and {1,.82,.25} or C.DISPELCOL and C.DISPELCOL[r.kind] or {.2,.6,1}
                m.icon:SetTexture(r.icon); m.rim:SetColorTexture(c[1],c[2],c[3],1)
            end
            m:SetAlpha(.8+.2*math.sin(GetTime()*5))
        end
        m:SetShown(r and true or false)
    end
    local power,token=call(UnitPowerType,"player")
    power=C.number(power)
    local color=powerColors[C.text(token)] or {.4,.48,.72}
    local name=C.text(token,"Resource")
    name=name:sub(1,1)..name:sub(2):lower()
    updateBar(self.power,call(UnitPower,"player",power),call(UnitPowerMax,"player",power),name,unpack(color))
    updateManaStrip(self.power,C.text(token))
    castRow(self)
    if self.wide then return end
    if self.worldOn then self:followWorld(dt)
    elseif not C.nativeMinimapActive() then self.map:live(dt,true) end
end
function C.homeSwingDebug()
    local h=home
    return ("casting=%s row=%s mh=%s strip=%s"):format(tostring(h.castKey),tostring(h.swingRow and h.swingRow:IsShown()),
        tostring(h.swingMH and h.swingMH:IsShown()),tostring(h.swingStrip and h.swingStrip:IsShown()))
end
function swingLive(self,casting)
    if not self.swingRow then return end
    setupSwing()
    local mh,oh,rg=gameSwing("mh"),gameSwing("oh"),gameSwing("rg")
    local function on(f) return f and f:IsShown() and true or false end
    -- (only in a fight or while attacking: otherwise the row is the cast bar)
    local fighting=(UnitAffectingCombat and UnitAffectingCombat("player")) or false
    if not fighting then pcall(function() fighting=IsCurrentSpell(6603) or false end) end
    local first,second
    if not fighting then first=nil
    elseif on(rg) and not on(mh) then first=rg
    elseif on(mh) then first=mh; second=on(oh) and oh or nil end
    local function copy(to,from)
        to.from=from
        copySwing(to,from); C.animate(to,swingStep)
    end
    -- (moved only when the layout changes)
    local function put(bar,y,h,hasIcon)
        local x=hasIcon and 31 or 0
        local w=self.swingW-x
        if bar.x==x and bar.y==y and bar.high==h then return end
        bar.x,bar.y,bar.high=x,y,h
        bar:ClearAllPoints(); bar:SetPoint("TOPLEFT",x,y); bar:SetSize(w,h)
    end
    local function setSwingIcon(tex)
        local show=tex and pcall(self.swingIcon.SetTexture,self.swingIcon,tex) or false
        if self.swingIconBox then self.swingIconBox:SetShown(show and true or false) end
        return show and true or false
    end
    -- the wand: the game has no swing bar for it; timed here from each
    -- Shoot that goes off and the wand's speed
    local wandName=(C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(5019)) or "Shoot"
    local wanding=C.autoRepeat and C.autoRepeat(5019) or false
    local now=GetTime()
    -- (shooting but no shot seen yet: the bar shows, waiting for one)
    -- (the game's ranged bar shows while wanding but isn't timed for it,
    -- and its melee bar stays up beside it: ours is used instead)
    if wanding or (C.wandShot and now-C.wandShot.at<C.wandShot.dur) then
        local w=C.wandShot or {at=now,dur=1}
        local left=math.max(0,w.dur-(now-w.at))
        local bar=casting and self.swingStrip or self.swingMH
        wandStep(bar); C.animate(bar,wandStep)
        if casting then self.swingRow:Hide(); bar:Show() return end
        self.swingStrip:Hide()
        local icon=(GetInventoryItemTexture and GetInventoryItemTexture("player",18))
            or (C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(5019))
            or (GetSpellTexture and GetSpellTexture(5019))
        put(bar,0,27,setSwingIcon(icon))
        bar:SetStatusBarColor(.62,.48,.85,1)
        bar.text:SetText(wandName)
        if bar.time then bar.time:SetText(("%.1f"):format(left)) end
        bar:Show(); self.swingOH:Hide(); self.swingRow:Show()
        return
    end
    if casting or not first then
        self.swingRow:Hide()
        if casting and first then copy(self.swingStrip,first); self.swingStrip:Show() else self.swingStrip:Hide() end
        return
    end
    self.swingStrip:Hide()
    local function fill(bar,f,name,y,h,r,g,b,hasIcon)
        put(bar,y,h,hasIcon)
        copy(bar,f)
        -- out of range: the game dims its bar; ours goes red
        local far=false
        pcall(function() far=f.StatusBar:GetAlpha()<.99 end)
        if far then bar:SetStatusBarColor(.8,.25,.22,1) else bar:SetStatusBarColor(r,g,b,1) end
        -- the game's own word for the swing ("Main Hand", "Off Hand",
        -- "Ranged"...), ours if it has none
        local tl=f.StatusBar.TypeLabel
        local okN,word=pcall(tl and tl.GetText or function() end,tl)
        if not (okN and pcall(bar.text.SetText,bar.text,word or name)) then bar.text:SetText(name) end
        local tl=f.StatusBar.TimeLabel
        if bar.time then
            local okT,t=pcall(tl and tl.GetText or function() end,tl)
            pcall(bar.time.SetText,bar.time,okT and t or "")
        end
        bar:Show()
    end
    if second then
        setSwingIcon(nil)
        fill(self.swingMH,first,"Main hand",0,13,.80,.78,.70,false)
        fill(self.swingOH,second,"Off hand",-14,13,.55,.58,.62,false)
    else
        local ranged=first==rg
        local icon=(ranged and GetInventoryItemTexture and GetInventoryItemTexture("player",18)) or (not ranged and C.meleeIcon())
            or (C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(ranged and 75 or 6603))
            or (GetSpellTexture and GetSpellTexture(ranged and 75 or 6603))
        fill(self.swingMH,first,ranged and "Ranged" or "Main hand",0,27,ranged and .45 or .80,.78,ranged and .45 or .70,setSwingIcon(icon))
        self.swingOH:Hide()
    end
    self.swingRow:Show()
end

-- (for the desktop layout's cast bar)
C.castBar={build=function(self,frame,y,w) buildCast(self,frame,y,w); buildSwing(self,frame,y,w); self.swingRow:SetFrameLevel(self.cast.f:GetFrameLevel()+10) end,
    live=castRow,cast=liveCast,noSwing=function(self) self.swingRow:Hide(); self.swingStrip:Hide() end}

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
            local count=goal.countText and C.text(goal.countText) or (C.questCount and C.questCount(goal))
            r[2]:SetText(prefix..plain(goal.text or goal.t)..(count and count~="" and ("  "..count) or ""))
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
    -- The current goal's own note, then the step's (as in the Guide tab):
    -- as many lines as fit, cut with dots; the Guide tab has it all.
    local notes={}
    for _,goal in ipairs(goals) do
        if goal.index==view.current then
            local t=plain(goal.note)
            if t~="" then notes[1]=t end
            break
        end
    end
    local t=view and plain(view.note) or ""
    if t~="" then notes[#notes+1]=t end
    local lh=self.note.GetLineHeight and C.number(self.note:GetLineHeight()) or 14
    local lines=math.floor((bottom-top-2)/math.max(12,lh+.2))
    if #notes>0 and lines>=1 then
        if self.note.SetMaxLines then self.note:SetMaxLines(lines) end
        self.note:ClearAllPoints()
        self.note:SetPoint("TOPLEFT",self.objectiveBox,"TOPLEFT",10,-top-2)
        self.note:SetText(table.concat(notes,"\n"))
        self.note:Show()
    else self.note:Hide() end
end
local function showObjective(self)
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
    home.goalList(self,view)
end
C.objective={build=buildObjective,show=showObjective}
function home:refresh()
    -- our controller bar's picture, while it runs
    local ours=self.padView and C.pad and C.pad.applied and true or false
    if self.padView then
        if self.padOn~=ours then self.padOn=ours; self.padView:SetShown(ours) end
        if ours then self.padView:update(true) end
    end
    if self.padNote then
        local why=not ours and C.pad and C.pad.blocked and C.pad.blocked()
        self.padNote:SetText(why and ("Pads off: "..why) or "")
    end
    showObjective(self)
    if self.wide then updateXP(self.xp); self:live(0) return end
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
    self.zone:SetText(C.text(call(GetZoneText),""))
    self.coords:SetText(x and string.format("%.1f, %.1f",x,y) or "")
    self.clock:SetText(C.text(call(date,"%H:%M"),""))
    updateXP(self.xp)
    self.auras:refresh()
    self:live(0)
end
C.register("home","Home",home)
