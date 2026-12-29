local addon, C = ...
local W,H = 576,502
local root, host, heading, body, homeBody, buttons, prev, nextButton, counter, close
local combatReturn,combatWasActive
local db, page, elapsed, dirty = nil,nil,0,true
local liveElapsed=0
C.explorationRevision=0
local nativeButton, nativeLabel, nativeFrame, nativeWasShown, nativeWanted
local modules, order = {}, {}
local function say(msg) print("|cff80d5eeThorCompanion:|r "..msg) end
function C.readable(value)
    return not issecretvalue or not issecretvalue(value)
end
function C.text(v, fallback)
    if C.readable(v) and (type(v)=="string" or type(v)=="number") then return tostring(v) end
    return fallback or ""
end
function C.number(v)
    if C.readable(v) and type(v)=="number" and v==v and v~=math.huge and v~=-math.huge then return v end
end
-- Cooldown swipes. In combat the times are secret, and SetCooldown refuses
-- secret values from an addon; a duration object is the way the game allows.
-- When includeGCD is omitted/false, the global cooldown is left out.
local function swipe(cd,okD,object,okT,start,dur,includeGCD)
    if okD and object and cd.SetCooldownFromDurationObject
        and pcall(cd.SetCooldownFromDurationObject,cd,object) then return end
    if not okT or start==nil or dur==nil then cd:Clear() return end
    local d=C.number(dur)
    if d and d<=0 then cd:Clear() return end
    if not includeGCD and d and d<=1.5 then cd:Clear() return end
    if not pcall(cd.SetCooldown,cd,start,dur) then cd:Clear() end
end
local function times(modern,old,id)
    if modern then
        local ok,info=pcall(modern,id)
        if ok and type(info)=="table" then return true,info.startTime,info.duration end
    end
    if old then return pcall(old,id) end
    return false
end
function C.spellCooldown(cd,id,includeGCD)
    local S=C_Spell
    local okD,object=false,nil
    if S and S.GetSpellCooldownDuration then okD,object=pcall(S.GetSpellCooldownDuration,id,not includeGCD) end
    local okT,start,dur=times(S and S.GetSpellCooldown,GetSpellCooldown,id)
    swipe(cd,okD,object,okT,start,dur,includeGCD)
end
function C.slotCooldown(cd,slot,includeGCD)
    local A=C_ActionBar
    local okD,object=false,nil
    if A and A.GetActionCooldownDuration then okD,object=pcall(A.GetActionCooldownDuration,slot,not includeGCD) end
    local okT,start,dur=times(A and A.GetActionCooldown,GetActionCooldown,slot)
    swipe(cd,okD,object,okT,start,dur,includeGCD)
end
function C.label(parent,size,color)
    local f=parent:CreateFontString(nil,"OVERLAY","GameFontNormal")
    f:SetFont(STANDARD_TEXT_FONT,size,"")
    f:SetTextColor(unpack(color or {0.89,0.93,0.96}))
    f:SetJustifyH("LEFT")
    f:SetJustifyV("TOP")
    return f
end
function C.fill(parent,r,g,b,a)
    local t=parent:CreateTexture(nil,"BACKGROUND")
    t:SetAllPoints(parent)
    t:SetColorTexture(r,g,b,a or 1)
    return t
end
-- Dashboard chrome only. Item quality, craft difficulty and combat colors
-- are owned by their respective panels.
local chrome={
    backdrop={{.035,.04,.05},{.075,.055,.04}},
    panel={{.07,.1,.125},{.135,.098,.065}},
    row={{.08,.11,.14},{.17,.12,.075}},
    rowSelected={{.12,.21,.27},{.35,.235,.105}},
    button={{.105,.13,.16},{.21,.145,.09}},
    hover={{.19,.28,.34},{.34,.235,.12}},
    active={{.13,.27,.35},{.39,.245,.09}},
    craft={{.16,.36,.2},{.16,.36,.2}},
    bevel={{0,0,0,0},{.57,.41,.23,1}},
    shadow={{0,0,0,0},{.055,.035,.022,1}},
    titleBar={{0,0,0,0},{.22,.13,.073,1}},
    titleInset={{0,0,0,0},{.155,.085,.045,1}},
    well={{0,0,0,0},{.093,.065,.044,1}},
    stud={{0,0,0,0},{.77,.57,.32,1}},
    tabRail={{0,0,0,0},{.30,.19,.09,1}},
}
local surfaces=setmetatable({},{__mode="k"})
local function themeIndex()
    return db and db.theme=="warm" and 2 or 1
end
local function paintChrome(texture,role)
    local color=chrome[role][themeIndex()]
    texture:SetColorTexture(color[1],color[2],color[3],color[4] or 1)
end
function C.chrome(texture,role)
    surfaces[texture]=role
    paintChrome(texture,role)
end
function C.chromeFill(parent,role)
    local texture=parent:CreateTexture(nil,"BACKGROUND")
    texture:SetAllPoints(parent)
    C.chrome(texture,role)
    return texture
end
local function band(parent,role,left,top,right,bottom)
    local texture=parent:CreateTexture(nil,"BACKGROUND",nil,2)
    texture:SetPoint("TOPLEFT",parent,"TOPLEFT",left,top)
    texture:SetPoint("BOTTOMRIGHT",parent,"TOPRIGHT",right,bottom)
    C.chrome(texture,role)
end

-- Original raised frame built from light and shadow edges; all pieces
-- are decorative textures so they cannot intercept touch.
function C.windowFrame(parent,inset,weight)
    for _,edge in ipairs({"TOP","BOTTOM","LEFT","RIGHT"}) do
        local texture=parent:CreateTexture(nil,"ARTWORK")
        if edge=="TOP" or edge=="BOTTOM" then
            local y=edge=="TOP" and -inset or inset
            texture:SetPoint(edge.."LEFT",parent,edge.."LEFT",inset,y)
            texture:SetPoint(edge.."RIGHT",parent,edge.."RIGHT",-inset,y)
            texture:SetHeight(weight)
        else
            local x=edge=="LEFT" and inset or -inset
            texture:SetPoint("TOP"..edge,parent,"TOP"..edge,x,-inset)
            texture:SetPoint("BOTTOM"..edge,parent,"BOTTOM"..edge,x,inset)
            texture:SetWidth(weight)
        end
        C.chrome(texture,(edge=="TOP" or edge=="LEFT") and "bevel" or "shadow")
    end
end

function C.windowSection(parent,headerHeight)
    C.chromeFill(parent,"panel")
    band(parent,"titleInset",2,-2,-2,-headerHeight)
    band(parent,"tabRail",2,-headerHeight,-2,-headerHeight-1)
    C.windowFrame(parent,1,1)
end

local function styleTab(name,tab)
    local active=name==page
    if themeIndex()==2 then
        C.chrome(tab[2],active and "active" or "button")
        if active then tab[3]:SetTextColor(1,.82,.46)
        else tab[3]:SetTextColor(.95,.88,.76) end
    else
        C.chrome(tab[2],"button")
        tab[3]:SetTextColor(active and .49 or .89,active and .84 or .93,.96)
    end
end
local function applyTheme()
    for texture,role in pairs(surfaces) do paintChrome(texture,role) end
    for name,tab in pairs(buttons or {}) do styleTab(name,tab) end
    if heading then
        if themeIndex()==2 then heading:SetTextColor(1,.82,.46)
        else heading:SetTextColor(.49,.84,.96) end
    end
end
function C.setTheme(theme)
    db.theme=theme=="warm" and "warm" or nil
    applyTheme()
end
local function button(parent,title,w,h,callback)
    local b=CreateFrame("Button",nil,parent)
    b:SetSize(w,h)
    local bg=C.chromeFill(b,"button")
    local label=C.label(b,18)
    label:SetPoint("CENTER")
    label:SetText(title)
    b:SetScript("OnClick",callback)
    b:SetScript("OnEnter",function() paintChrome(bg,"hover") end)
    b:SetScript("OnLeave",function() paintChrome(bg,surfaces[bg]) end)
    return b,bg,label
end
C.button=button
function C.overlayButton(parent,title,w,h,level,size,callback,alpha,bgAlpha)
    local b,bg,l=button(parent,title,w,h,callback)
    b:SetFrameStrata("HIGH")
    b:SetFrameLevel(level)
    b:SetAlpha(alpha or .78)
    bg:SetAlpha(bgAlpha or .58)
    l:SetFont(STANDARD_TEXT_FONT,size or 13,"OUTLINE")
    return b,bg,l
end
-- hidden: a page with no tab of its own, opened by the game's windows
-- (the vendor, the trainer)
local extra={}
function C.register(id,title,panel,hidden)
    assert(not modules[id], "duplicate panel")
    modules[id]=panel
    assert(type(title)=="string", "panel title must be text")
    panel.tabTitle=title
    if hidden then extra[#extra+1]=id; return end
    if id=="home" then table.insert(order,1,id)
    elseif id=="guide" then table.insert(order,2,id)
    elseif id=="bags" then
        local pos=#order+1
        for i,name in ipairs(order) do if name=="character" then pos=i; break end end
        table.insert(order,pos,id)
    else order[#order+1]=id end
end
-- A page with secure buttons on it (the pet and party cards, the bag
-- action) can't be shown or hidden in combat: the game refuses, and the
-- page was left blank. Only changed when it may be.
local function locked(f)
    return InCombatLockdown and InCombatLockdown() and f.IsProtected and f:IsProtected() and true or false
end
local function setShown(f,v)
    v=v and true or false
    if f:IsShown()==v then return true end
    if locked(f) then return false end
    f:SetShown(v)
    return true
end
local function updateBagTab()
    local tab=buttons and buttons.bags
    if not (tab and tab.capacity) then return end
    local count=modules.bags:capacity()
    tab.capacity:SetText(count or "")
    tab[3]:SetPoint("CENTER",tab[1],"CENTER",0,count and 7 or 0)
end
local function refresh()
    if not root or not root:IsVisible() or not page then return end
    local panel=modules[page]
    local ok,err=pcall(panel.refresh,panel)
    if not ok then
        setShown(panel.frame,false)
        heading:SetText(panel.tabTitle.." — data unavailable")
        if panel.lastError~=tostring(err) then
            panel.lastError=tostring(err)
            say(panel.tabTitle.." data unavailable; "..panel.lastError)
        end
    else
        setShown(panel.frame,true)
        heading:SetFont(STANDARD_TEXT_FONT,panel.headingSize or 26,"")
        heading:SetText(panel.displayTitle or panel.tabTitle)
        panel.lastError=nil
    end
    heading:SetShown(page~="home" or not ok)
    local total=ok and (panel.pages or 1) or 1
    prev:SetShown(total>1)
    nextButton:SetShown(total>1)
    counter:SetText(total>1 and ((panel.index or 1).." / "..total) or "")
end
C.refresh=refresh
C.dashboard=function() return root end
local waitingPage -- asked for before the dashboard was built
local function selectPage(id,automatic)
    if not modules[id] then return false end
    -- (logging in as a ghost asks for the Death page before anything is
    -- built: remembered, and opened by build)
    if not root or not heading then
        if automatic then waitingPage=id elseif db then db.page=id end
        return false
    end
    -- (in combat, only between pages without secure buttons: see locked)
    local from=page and modules[page]
    if id~=page and ((from and from.frame and locked(from.frame)) or (modules[id].frame and locked(modules[id].frame))) then
        if not automatic then say("Leave combat to change to that tab.") end
        return false
    end
    local dismiss=not automatic and id~=page and C.ownsDismissibleWindow
        and C.ownsDismissibleWindow(page) and page
    if not automatic then combatReturn=nil end
    if id~=page and C.releaseWorldMap then C.releaseWorldMap() end
    if id~=page then C.leaveKeyboard() end
    page=id
    -- Close events see the user's new page and cannot send them back.
    if dismiss then C.dismissNativeWindow(dismiss) end
    if not automatic then db.page=id end
    -- Both bodies have fixed geometry; combat only switches ordinary panels.
    local isHome=id=="home"
    heading:SetShown(not isHome)
    close:Hide()
    nativeButton:SetShown(not isHome and nativeFrame~=nil)
    for name,p in pairs(modules) do
        setShown(p.frame,name==page)
        if buttons[name] then styleTab(name,buttons[name]) end
    end
    refresh()
    if (toastDriver and toastDriver:IsShown()) or (upgradeBox and upgradeBox:IsShown()) then C.layoutToasts() end
    if C.syncMinimapDock then C.syncMinimapDock(true) end
    return true
end
C.selectPage=selectPage
-- A page opened by a game window, one frame later (after the window's own
-- code has run). A window that closes before then (a loot window with
-- auto loot) cancels it, so the page doesn't open after its window.
-- stillUp (optional): asked then; the page opens only while it says so
-- (a window closed by another addon in the same moment, its close
-- event coming first).
local pendingOpen={}
function C.openLater(id,stillUp)
    local t=(pendingOpen[id] or 0)+1
    pendingOpen[id]=t
    C_Timer.After(0,function()
        if pendingOpen[id]~=t then return end
        pendingOpen[id]=nil
        if stillUp and not stillUp() then return end
        selectPage(id,true)
    end)
end
function C.cancelOpen(id)
    if waitingPage==id then waitingPage=nil end
    if pendingOpen[id] then pendingOpen[id]=pendingOpen[id]+1 end
end
function C.closeTemporaryPage(id,back)
    C.cancelOpen(id)
    local fallback=(buttons and buttons[db and db.page]) and db.page or "home"
    local restore=back and back~=id and modules[back] and back or fallback
    if combatReturn==id then combatReturn=restore end
    return page~=id or selectPage(restore,true)
end
-- Temporary combat page is never written to SavedVariables. Manual tab
-- navigation during combat takes precedence and cancels auto-return.
-- event: PLAYER_REGEN_DISABLED comes just before the lockdown starts, the
-- last moment the pages can still be switched, so Home is put up then.
local function syncCombat(event)
    if not db then return end
    local active=InCombatLockdown and InCombatLockdown() or false
    if event=="PLAYER_REGEN_DISABLED" then active=true elseif event=="PLAYER_REGEN_ENABLED" then active=false end
    if not active or db.combatHome==false then
        local back=combatReturn
        combatReturn,combatWasActive=nil,nil
        if back and root and modules[back] then selectPage(back,true) end
    elseif not combatWasActive and db.enabled and root and root:IsVisible() then
        combatWasActive=true
        if page and page~="home" then
            combatReturn=page
            if not selectPage("home",true) then combatReturn=nil end
        end
    end
end
-- Hide only the live guide frame, not Polestar's engine, arrow or settings.
-- Do not change third-party SavedVariables, reparent or move its frames.
local function canChange(f)
    return f and not (InCombatLockdown and InCombatLockdown())
        and not (f.IsForbidden and f:IsForbidden())
        and not (f.IsProtected and f:IsProtected())
end
local nativeHooked,nativeFaded={},nil
local function releaseNative()
    if nativeFrame and canChange(nativeFrame) then
        nativeFrame:SetShown(nativeWasShown)
        nativeFrame,nativeWasShown,nativeWanted=nil,nil,nil
    end
end
local function updateNative()
    local f=_G.PolestarGuideFrame
    local usable=C.guideReady and C.guideReady() and modules.guide and not modules.guide.lastError
    if not usable or not f then
        releaseNative()
        if nativeButton then nativeButton:Hide() end
        return
    end
    nativeButton:SetShown(page~="home")
    if nativeFrame~=f and canChange(f) then
        nativeFrame,nativeWasShown,nativeWanted=f,f:IsShown(),false
    end
    -- Polestar shows its window again around combat: hidden the moment it
    -- shows (see-through while in combat, where it can't be hidden), so it
    -- doesn't flash up on the main screen
    if not nativeHooked[f] then
        nativeHooked[f]=true
        f:HookScript("OnShow",function(self)
            if nativeFrame~=self or nativeWanted then pcall(self.SetAlpha,self,1) return end
            if canChange(self) then self:Hide()
            else pcall(self.SetAlpha,self,0); nativeFaded=true end
        end)
    end
    if nativeFaded and canChange(f) then
        nativeFaded=nil
        if not nativeWanted then f:Hide() end
        pcall(f.SetAlpha,f,1)
    end
    if nativeFrame==f and canChange(f) and not nativeWanted and f:IsShown() then f:Hide() end
    nativeLabel(nativeWanted)
end
-- Map pages put their buttons in the title row: left of "Show PS" when
-- it shows, else left of "Hide". Pages may also use the space down to
-- C.PAGE_H (eight units above the tabs), past the body's own 360.
C.PAGE_H=396
function C.headerAnchor()
    if nativeButton and nativeButton:IsShown() then return nativeButton end
    return close
end
local function build()
    root=CreateFrame("Frame","ThorCompanionDashboard",host)
    root:SetSize(W,H)
    root:SetPoint("CENTER",host,"CENTER")
    root:SetFrameStrata("MEDIUM")
    root:EnableMouse(true)
    root:Hide()
    C.chromeFill(root,"backdrop")
    band(root,"titleBar",2,-2,-2,-49)
    band(root,"titleInset",7,-7,-7,-44)
    band(root,"bevel",2,-49,-2,-51)
    band(root,"well",2,-51,-2,-447)
    band(root,"shadow",2,-447,-2,-451)
    band(root,"tabRail",2,-451,-2,-462)
    C.windowFrame(root,1,2)
    for _,corner in ipairs({"TOPLEFT","TOPRIGHT"}) do
        local stud=root:CreateTexture(nil,"ARTWORK")
        stud:SetSize(5,5)
        stud:SetPoint(corner,root,corner,corner=="TOPLEFT" and 5 or -5,-5)
        stud:SetRotation(math.pi/4)
        C.chrome(stud,"stud")
    end
    heading=C.label(root,26,{.49,.84,.96})
    applyTheme()
    heading:SetPoint("TOPLEFT",16,-10)
    heading:SetWidth(W-290)
    if heading.SetWordWrap then heading:SetWordWrap(true) end
    if heading.SetMaxLines then heading:SetMaxLines(2) end
    -- (no Hide button any more: /thorcompanion hides and shows the panel)
    close=button(root,"Hide",80,36,function() db.enabled=false; root:Hide(); releaseNative() end)
    close:SetPoint("TOPRIGHT",-12,-9)
    close:Hide()
    -- Polestar's own window: its logo in the top-right corner, a tap shows
    -- or hides it (the logo is the installed Polestar's own texture)
    nativeButton=CreateFrame("Button",nil,root)
    nativeButton:SetSize(40,40)
    nativeButton:SetPoint("TOPRIGHT",-10,-7)
    nativeButton:RegisterForClicks("AnyUp")
    local logo=nativeButton:CreateTexture(nil,"ARTWORK")
    logo:SetAllPoints(nativeButton)
    logo:SetTexture("Interface\\AddOns\\Polestar\\Media\\UI\\logo")
    nativeLabel=function(on)
        logo:SetDesaturated(not on)
        logo:SetAlpha(on and 1 or .55)
    end
    nativeLabel(false)
    nativeButton:SetScript("OnClick",function()
        if not canChange(nativeFrame) then return end
        nativeWanted=not nativeWanted
        pcall(nativeFrame.SetAlpha,nativeFrame,1)
        nativeFrame:SetShown(nativeWanted)
        nativeLabel(nativeWanted)
    end)
    nativeButton:Hide()
    body=CreateFrame("Frame",nil,root)
    body:SetPoint("TOPLEFT",0,-54)
    body:SetSize(W,360)
    homeBody=CreateFrame("Frame",nil,root)
    homeBody:SetPoint("TOPLEFT")
    homeBody:SetSize(W,450)
    buttons={}
    for i,id in ipairs(order) do
        local p=modules[id]
        local container=id=="home" and homeBody or body
        p.frame=CreateFrame("Frame",nil,container)
        p.frame:SetAllPoints(container)
        p:build(p.frame)
        p.frame:Hide()
        local w=(W-(#order-1)*6)/#order
        local b,bg,l=button(root,p.tabTitle,w,48,function() selectPage(id) end)
        b:SetPoint("BOTTOMLEFT",(i-1)*(w+6),0)
        b:SetFrameLevel(root:GetFrameLevel()+80) -- (over Home's minimap marks)
        C.windowFrame(b,1,2)
        buttons[id]={b,bg,l}
        if id=="bags" and p.capacity then
            local capacity=C.label(b,12,{.71,.78,.85})
            capacity:SetPoint("TOP",l,"BOTTOM",0,-1)
            buttons[id].capacity=capacity
            updateBagTab()
        end
    end
    for _,id in ipairs(extra) do
        local p=modules[id]
        p.frame=CreateFrame("Frame",nil,body)
        p.frame:SetAllPoints(body)
        p:build(p.frame)
        p.frame:Hide()
    end
    C.questPickerParent=root
    C.currentPage=function() return page end
    local function step(delta)
        local p=modules[page]
        p.index=math.max(1,math.min(p.pages or 1,(p.index or 1)+delta))
        refresh()
    end
    prev=button(root,"Previous",110,34,function() step(-1) end)
    prev:SetPoint("BOTTOMLEFT",12,66)
    nextButton=button(root,"Next",110,34,function() step(1) end)
    nextButton:SetPoint("BOTTOMRIGHT",-12,66)
    counter=C.label(root,17)
    counter:SetPoint("CENTER",root,"BOTTOM",0,83)
    body:EnableMouseWheel(true)
    body:SetScript("OnMouseWheel",function(_,d) step(d>0 and -1 or 1) end)
    selectPage(modules[db.page] and db.page or order[1])
    local waiting=waitingPage
    waitingPage=nil
    if waiting then selectPage(waiting,true) end
end
local toastRows,toastFeed,toastDriver={},{}
local upgradeBox,upgradePendingHide
local MAX_TOASTS,TOAST_H,TOAST_GAP=4,26,4
local PROMPT_H=56
local function upgradeOffset()
    return (upgradeBox and upgradeBox:IsShown() and not upgradePendingHide) and (PROMPT_H+4) or 0
end
local function craftTopOffset()
    local p=modules.professions
    return (page=="professions" and p and p.progress and p.progress:IsShown()) and 28 or 0
end
local function layoutToasts()
    local now=GetTime()
    local kept=false
    for i=#toastFeed,1,-1 do
        if toastFeed[i].untilAt<=now then table.remove(toastFeed,i) else kept=true end
    end
    local craftY=craftTopOffset()
    if upgradeBox and upgradeBox:IsShown() and not (InCombatLockdown and InCombatLockdown()) then
        upgradeBox:ClearAllPoints()
        upgradeBox:SetPoint("BOTTOM",root,"BOTTOM",0,76+craftY)
    end
    local baseY=76+craftY+upgradeOffset()
    for i=1,MAX_TOASTS do
        local row=toastRows[i]
        local item=toastFeed[i]
        if row and item then
            row:ClearAllPoints()
            row:SetPoint("BOTTOM",root,"BOTTOM",0,baseY+(i-1)*(TOAST_H+TOAST_GAP))
            row.accent:SetColorTexture(item.r,item.g,item.b,1)
            row.icon:SetShown(item.icon~=nil)
            if item.icon then row.icon:SetTexture(item.icon) end
            if row.questMark then row.questMark:SetShown(item.quest==true) end
            row.text:ClearAllPoints()
            row.text:SetPoint("LEFT",item.icon and row.icon or row,item.icon and "RIGHT" or "LEFT",item.icon and 6 or 10,0)
            row.text:SetPoint("RIGHT",item.quest and -26 or -8,0)
            row.text:SetText(item.msg)
            row:Show()
        elseif row then
            row:Hide()
        end
    end
    if toastDriver and not kept then toastDriver:Hide() end
end
C.layoutToasts=layoutToasts
function C.hideUpgradePrompt()
    if not upgradeBox then return end
    if InCombatLockdown and InCombatLockdown() then
        upgradePendingHide=true
        upgradeBox:SetAlpha(0)
        layoutToasts()
        return
    end
    upgradePendingHide=false
    upgradeBox:SetAlpha(1)
    upgradeBox:Hide()
    layoutToasts()
end
function C.showUpgradePrompt(up,onEquip,onSkip)
    if not root or not up or (InCombatLockdown and InCombatLockdown()) then return false end
    if not upgradeBox then
        local f=CreateFrame("Frame",nil,root)
        f:SetFrameStrata("DIALOG")
        f:SetSize(520,PROMPT_H)
        f:SetPoint("BOTTOM",root,"BOTTOM",0,76)
        C.fill(f,.06,.09,.13,.96)
        for _,e in ipairs({{"TOPLEFT","TOPRIGHT",true},{"BOTTOMLEFT","BOTTOMRIGHT",true},{"TOPRIGHT","BOTTOMRIGHT",false}}) do
            local t=f:CreateTexture(nil,"BORDER")
            t:SetPoint(e[1]); t:SetPoint(e[2])
            if e[3] then t:SetHeight(1) else t:SetWidth(1) end
            t:SetColorTexture(.28,.40,.52,.95)
        end
        local accent=f:CreateTexture(nil,"ARTWORK"); accent:SetPoint("TOPLEFT"); accent:SetPoint("BOTTOMLEFT"); accent:SetWidth(3)
        local ic=f:CreateTexture(nil,"ARTWORK"); ic:SetSize(34,34); ic:SetPoint("LEFT",10,0); ic:SetTexCoord(.08,.92,.08,.92)
        local title=C.label(f,13,{.94,.97,1})
        title:SetPoint("TOPLEFT",ic,"TOPRIGHT",8,-8); title:SetPoint("RIGHT",-148,0); title:SetJustifyH("LEFT")
        if title.SetMaxLines then title:SetMaxLines(1) end
        local sub=C.label(f,11,{.75,.82,.88})
        sub:SetPoint("TOPLEFT",title,"BOTTOMLEFT",0,-4); sub:SetPoint("RIGHT",-148,0); sub:SetJustifyH("LEFT")
        if sub.SetMaxLines then sub:SetMaxLines(1) end
        local equip=CreateFrame("Button","ThorCompanionUpgradeEquip",f,"SecureActionButtonTemplate")
        equip:SetSize(72,28); equip:SetPoint("RIGHT",-68,0)
        equip:RegisterForClicks("AnyUp"); equip:SetAttribute("useOnKeyDown",false)
        equip:SetAttribute("type","macro")
        local ebg=C.fill(equip,.14,.34,.22)
        local el=C.label(equip,13,{.84,.98,.88}); el:SetPoint("CENTER"); el:SetText("Equip")
        equip:SetScript("OnEnter",function() ebg:SetColorTexture(.20,.45,.29,1) end)
        equip:SetScript("OnLeave",function() ebg:SetColorTexture(.14,.34,.22,1) end)
        equip:HookScript("OnClick",function() if f.onEquip then f.onEquip() end end)
        local skip=button(f,"Skip",54,28,function() if f.onSkip then f.onSkip() end end)
        skip:SetPoint("RIGHT",-8,0)
        f:Hide()
        f.accent,f.icon,f.title,f.sub,f.equip=accent,ic,title,sub,equip
        upgradeBox=f
    end
    local qc=up.quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[up.quality]
    if qc and C.number(qc.r) then upgradeBox.accent:SetColorTexture(qc.r,qc.g,qc.b,1) else upgradeBox.accent:SetColorTexture(.25,.85,.45,1) end
    upgradeBox.icon:SetShown(up.icon~=nil)
    if up.icon then upgradeBox.icon:SetTexture(up.icon) end
    upgradeBox.title:SetText(("Equip %s upgrade?  %s (ilvl %d)"):format(up.slotName or "gear",up.link or up.name or "?",up.ilvl or 0))
    upgradeBox.sub:SetText(up.summary or "")
    local suffix=type(up.link)=="string" and up.link:match("item:%d+:[^:]*:[^:]*:[^:]*:[^:]*:[^:]*:([^:]+)")
    local target=(suffix and suffix~="" and suffix~="0" and up.name) or ("item:"..tostring(up.itemID))
    upgradeBox.equip:SetAttribute("macrotext","/equipslot "..tostring(up.targetSlot).." "..tostring(target))
    upgradeBox.onEquip,upgradeBox.onSkip=onEquip,onSkip
    upgradePendingHide=false
    upgradeBox:SetAlpha(1)
    upgradeBox:Show()
    layoutToasts()
    return true
end
local function makeToastRow()
    local f=CreateFrame("Frame",nil,root)
    f:SetFrameStrata("DIALOG")
    f:SetSize(520,TOAST_H)
    if f.EnableMouse then pcall(f.EnableMouse,f,false) end
    C.fill(f,.06,.09,.13,.95)
    local bTop=f:CreateTexture(nil,"BORDER"); bTop:SetPoint("TOPLEFT"); bTop:SetPoint("TOPRIGHT"); bTop:SetHeight(1); bTop:SetColorTexture(.25,.35,.45,.9)
    local bBot=f:CreateTexture(nil,"BORDER"); bBot:SetPoint("BOTTOMLEFT"); bBot:SetPoint("BOTTOMRIGHT"); bBot:SetHeight(1); bBot:SetColorTexture(.25,.35,.45,.9)
    local bRight=f:CreateTexture(nil,"BORDER"); bRight:SetPoint("TOPRIGHT"); bRight:SetPoint("BOTTOMRIGHT"); bRight:SetWidth(1); bRight:SetColorTexture(.25,.35,.45,.9)
    local accent=f:CreateTexture(nil,"ARTWORK"); accent:SetPoint("TOPLEFT"); accent:SetPoint("BOTTOMLEFT"); accent:SetWidth(3)
    local ic=f:CreateTexture(nil,"ARTWORK"); ic:SetSize(18,18); ic:SetPoint("LEFT",9,0); ic:SetTexCoord(.08,.92,.08,.92)
    local qm=f:CreateTexture(nil,"OVERLAY"); qm:SetSize(14,14); qm:SetPoint("RIGHT",-8,0)
    qm:SetTexture("Interface/GossipFrame/ActiveQuestIcon"); qm:Hide()
    local t=C.label(f,12,{.92,.95,.99})
    t:SetJustifyV("MIDDLE"); t:SetHeight(TOAST_H)
    if t.SetMaxLines then t:SetMaxLines(1) end
    f:Hide()
    f.accent,f.icon,f.questMark,f.text=accent,ic,qm,t
    return f
end
function C.toast(msg,icon,r,g,b,opts)
    if not root or not msg or msg=="" then return end
    if not toastDriver then
        toastDriver=CreateFrame("Frame",nil,root)
        toastDriver:SetScript("OnUpdate",layoutToasts)
        toastDriver:Hide()
    end
    while #toastRows<MAX_TOASTS do toastRows[#toastRows+1]=makeToastRow() end
    table.insert(toastFeed,1,{msg=msg,icon=icon,r=r or .49,g=g or .84,b=b or .96,quest=type(opts)=="table" and opts.quest==true or false,untilAt=GetTime()+4})
    while #toastFeed>MAX_TOASTS do table.remove(toastFeed) end
    toastDriver:Show()
    layoutToasts()
end
-- Window mode: no second screen (ThorSplit not loaded, or chosen with
-- /thorcompanion window on), so the dashboard is a window of its own on
-- the main screen, dragged by its title strip. The game's own frames are
-- left as they are then (Hide.lua, the cast bar).
local win
local function windowMode()
    if not db then return false end
    if db.window~=nil then return db.window end
    return _G.ThorSplitBottom==nil
end
C.windowMode=windowMode
local function placeWindow()
    win:ClearAllPoints()
    local p=db.windowPos
    if p then win:SetPoint(p[1],UIParent,p[2],p[3],p[4]) else win:SetPoint("RIGHT",UIParent,"RIGHT",-40,0) end
    win:SetScale(db.windowScale or .7)
end
local function window()
    if win then return win end
    win=CreateFrame("Frame","ThorCompanionWindow",UIParent)
    win:SetSize(W,H+22)
    win:SetFrameStrata("MEDIUM")
    win:SetClampedToScreen(true)
    win:SetMovable(true)
    -- (the area the dashboard is drawn in, under the title strip)
    win.area=CreateFrame("Frame",nil,win)
    win.area:SetPoint("BOTTOMLEFT"); win.area:SetSize(W,H)
    local bar=CreateFrame("Frame",nil,win)
    bar:SetPoint("TOPLEFT"); bar:SetSize(W,22)
    C.fill(bar,.09,.13,.17)
    local t=C.label(bar,13,{.49,.84,.96}); t:SetPoint("LEFT",8,0); t:SetText("ThorCompanion  ·  drag to move")
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart",function() win:StartMoving() end)
    bar:SetScript("OnDragStop",function()
        win:StopMovingOrSizing()
        local a,_,b,x,y=win:GetPoint(1)
        db.windowPos={a,b,x,y}
    end)
    local function size(d)
        db.windowScale=math.max(.4,math.min(1.6,(db.windowScale or .7)+d))
        placeWindow()
    end
    local x=button(bar,"x",22,20,function() db.enabled=false; win:Hide() end)
    x:SetPoint("RIGHT",-2,0)
    local plus=button(bar,"+",22,20,function() size(.1) end)
    plus:SetPoint("RIGHT",x,"LEFT",-4,0)
    local minus=button(bar,"-",22,20,function() size(-.1) end)
    minus:SetPoint("RIGHT",plus,"LEFT",-2,0)
    placeWindow()
    return win
end
-- The dashboard holds secure buttons, so in combat the game lets nobody
-- resize, move, show or hide it.
local function rootFree()
    return not InCombatLockdown() or not (root.IsProtected and root:IsProtected())
end
local function sync()
    local candidate=_G.ThorSplitBottom
    if windowMode() then
        if db and db.enabled then window():Show(); candidate=win.area
        else candidate=nil; if win then win:Hide() end end
    elseif win then win:Hide() end
    if not db or not db.enabled or not candidate or not candidate:IsVisible() then
        if root and rootFree() then root:Hide() end
        if C.syncMinimapDock then C.syncMinimapDock(false) end
        if C.releaseWorldMap then C.releaseWorldMap() end
        releaseNative()
        return
    end
    local w,h=candidate:GetWidth(),candidate:GetHeight()
    if not w or not h or w<1 or h<1 then
        if root and rootFree() then root:Hide() end
        if C.syncMinimapDock then C.syncMinimapDock(false) end
        if C.releaseWorldMap then C.releaseWorldMap() end
        releaseNative()
        return
    end
    if root and host~=candidate and rootFree() then
        -- (switched between the second screen and window mode)
        root:SetParent(candidate)
        root:ClearAllPoints(); root:SetPoint("CENTER",candidate,"CENTER")
        if C.syncGameCastbar then C.syncGameCastbar() end
        if C.hideGameFrames then C.hideGameFrames() end
    end
    if not root or rootFree() then host=candidate end
    if not root then build() end
    local k=math.min(w/W,h/H)
    -- (the scale read back is rounded, so never exactly k)
    if math.abs(root:GetScale()-k)>.001 and rootFree() then root:SetScale(k) end
    if not root:IsShown() and rootFree() then root:Show(); dirty=true end
    syncCombat()
    if C.syncMinimapDock then C.syncMinimapDock(true) end
    if page~="guide" and page~="map" and C.releaseWorldMap then C.releaseWorldMap() end
    if dirty then dirty=false; refresh() end
    updateNative()
end
local subscribedPS
local function subscribePolestar()
    local ps=_G.Polestar
    if not ps or ps==subscribedPS or type(ps.On)~="function" then return end
    subscribedPS=ps
    for _,message in ipairs({"STEP_CHANGED","GUIDE_CHANGED","QUESTDB_UPDATED","QUESTDB_STARTED","QUESTDB_ITEM_QUESTS"}) do
        pcall(ps.On,message,function() if page=="bags" then dirty=true end end)
    end
end
local events=CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
for _,e in ipairs({"QUEST_LOG_UPDATE","MINIMAP_UPDATE_TRACKING","BAG_UPDATE_DELAYED","PLAYER_EQUIPMENT_CHANGED","PLAYER_LEVEL_UP","ZONE_CHANGED_NEW_AREA","ZONE_CHANGED","ZONE_CHANGED_INDOORS","PLAYER_MONEY","PLAYER_AVG_ITEM_LEVEL_UPDATE","MAP_EXPLORATION_UPDATED","GET_ITEM_INFO_RECEIVED","SKILL_LINES_CHANGED","SPELLS_CHANGED","ITEM_LOCK_CHANGED","CURSOR_CHANGED","PLAYER_REGEN_ENABLED","PLAYER_REGEN_DISABLED"}) do
    -- Different client branches may not implement every event.
    pcall(events.RegisterEvent,events,e)
end
-- The game's own cast bars, hidden while Home has ours (default), put
-- back with /thorcompanion castbar game. They are moved onto a hidden
-- parent (not protected frames, so this is fine in combat too).
local castHide=CreateFrame("Frame"); castHide:Hide()
local castParents={}
function C.syncGameCastbar()
    local hide=db and db.gameCastbar~="show" and not windowMode()
    for _,name in ipairs({"PlayerCastingBarFrame","CastingBarFrame","PetCastingBarFrame"}) do
        local f=_G[name]
        if f and f.SetParent then
            if hide then
                if not castParents[name] then castParents[name]=f:GetParent() or UIParent end
                if f:GetParent()~=castHide then f:SetParent(castHide) end
            elseif castParents[name] then
                f:SetParent(castParents[name])
                castParents[name]=nil
            end
        end
    end
end
-- Tooltips stay on the main screen: the game keeps them on the window,
-- which spans both screens, so one near the edge could land on the second
-- screen. Their clamp area is grown by the second screen's size on that
-- side, which pushes them back up (or left).
local function keepOnMain(tt)
    if not (tt and tt.SetClampRectInsets) then return end
    local b=_G.ThorSplitBottom
    if not (b and b:IsShown() and UIParent) then tt:SetClampRectInsets(0,0,0,0) return end
    local bs,us,ts=b:GetEffectiveScale(),UIParent:GetEffectiveScale(),tt:GetEffectiveScale()
    local bl,bb,bw,bh=b:GetRect()
    local ul,ub=UIParent:GetRect()
    if not (bl and ul and bw and bh) then return end
    if bb*bs<ub*us-1 then
        tt:SetClampRectInsets(0,0,0,-bh*bs/ts)     -- second screen below
    else
        tt:SetClampRectInsets(0,bw*bs/ts,0,0)      -- second screen to the right
    end
end
C.keepOnMain=keepOnMain
local tipsHooked={}
local function hookTooltips()
    for _,name in ipairs({"GameTooltip","ItemRefTooltip","ShoppingTooltip1","ShoppingTooltip2","EmbeddedItemTooltip","NamePlateTooltip"}) do
        local tt=_G[name]
        if tt and not tipsHooked[name] and tt.HookScript then
            tipsHooked[name]=true
            tt:HookScript("OnShow",keepOnMain)
        end
    end
end
-- The cards and screen settings every character shares (saved with the
-- shared binds, Settings > Binds).
local LOOK={"theme","cards","hideGame","minimapMode","gameCastbar","fog","guideMap","detailMap","bestFoodStatFirst","homeMap","homeZoom","homeWorldZoom",
    "worldMapFollow","worldMapMode","combatHome","tapCast","gameBags","window","windowPos","windowScale","mainCooldowns","mainProcs"}
local function copied(v)
    if type(v)~="table" then return v end
    local o={}
    for k,x in pairs(v) do o[k]=copied(x) end
    return o
end
function C.saveLook()
    ThorCompanionAccountDB=ThorCompanionAccountDB or {}
    local look={}
    for _,k in ipairs(LOOK) do look[k]=copied(db[k]) end
    ThorCompanionAccountDB.look=look
end
function C.takeLook()
    local look=ThorCompanionAccountDB and ThorCompanionAccountDB.look
    if not look then return false end
    for _,k in ipairs(LOOK) do db[k]=copied(look[k]) end
    applyTheme()
    return true
end
-- Shared binds saved before the look was part of them: added when that
-- character is next here.
local function addLook()
    local a=ThorCompanionAccountDB
    local d=a and a.pad and a.pad.default
    if not d or not d.stamp or not d.class or a.look then return end
    local _,class=UnitClass("player")
    if class==d.class and UnitName("player")==d.from then C.saveLook() end
end
-- (The game's ping frame, PingListenerFrame, is a forbidden frame: no
-- addon may touch it, so where the ping aims can't be changed from here.)
events:SetScript("OnEvent",function(_,event,name)
    if event=="PLAYER_ENTERING_WORLD" then addLook(); C.syncGameCastbar(); hookTooltips() end
    if event=="ADDON_LOADED" then hookTooltips() end
    if event=="BAG_UPDATE_DELAYED" or event=="PLAYER_ENTERING_WORLD" then updateBagTab() end
    if event=="ADDON_LOADED" and name==addon then
        ThorCompanionDB=ThorCompanionDB or {}
        db=ThorCompanionDB
        C.db=db
        -- a character that never used the dashboard (a page is saved as soon
        -- as one is opened): on, with the shared cards and screen settings
        if not db.enabled and db.page==nil then
            db.enabled=true
            C.takeLook()
            db.minimapMode=db.minimapMode or "native"
        end
    end
    if event=="ADDON_LOADED" or event=="PLAYER_ENTERING_WORLD" then subscribePolestar() end
    if event=="PLAYER_REGEN_DISABLED" or event=="PLAYER_REGEN_ENABLED" then
        syncCombat(event)
    end
    if event=="MAP_EXPLORATION_UPDATED" then
        C.explorationRevision=C.explorationRevision+1
    end
    dirty=true
end)
-- Timed bars (casts, swings, ticks) move every frame: step(bar) only sets
-- the bar's value. Texts, colours and what to show stay on the slower
-- ticks. Nothing runs while no bar is moving.
local moving={}
local mover=CreateFrame("Frame"); mover:Hide()
function C.animate(bar,step)
    if moving[bar]==step then return end
    moving[bar]=step
    if step then mover:Show() end
end
mover:SetScript("OnUpdate",function(self)
    if not next(moving) then self:Hide() return end
    for bar,step in pairs(moving) do
        -- (one that fails or isn't seen stops; its slower tick starts it again)
        if not bar:IsVisible() or not pcall(step,bar) then moving[bar]=nil end
    end
end)
-- Keep expensive guide/route reads at 2 Hz; player position and facing
-- alone run up to 30 Hz on the visible map. No extra work on other tabs.
events:SetScript("OnUpdate",function(_,dt)
    if C.worldMapCameraTick then C.worldMapCameraTick() end
    elapsed=elapsed+dt
    liveElapsed=liveElapsed+dt
    if elapsed<.5 then
        if liveElapsed>=1/30 then
            local interval=liveElapsed
            liveElapsed=liveElapsed%(1/30)
            local p=modules[page]
            if root and root:IsVisible() and p and p.live and p.frame:IsVisible() then
                local ok=pcall(p.live,p,interval)
                if not ok then dirty=true end
            end
        end
        return
    end
    elapsed=0
    liveElapsed=0
    if (page=="map" or page=="guide" or page=="home") and root and root:IsVisible() then dirty=true end
    sync()
end)
-- What the game blocked and which addon it blames, kept for looking into
-- (ThorCompanionAccountDB.blocked, the last 20)
local guard=CreateFrame("Frame")
for _,e in ipairs({"ADDON_ACTION_BLOCKED","ADDON_ACTION_FORBIDDEN","MACRO_ACTION_BLOCKED","MACRO_ACTION_FORBIDDEN"}) do pcall(guard.RegisterEvent,guard,e) end
guard:SetScript("OnEvent",function(_,event,who,what)
    ThorCompanionAccountDB=ThorCompanionAccountDB or {}
    local list=ThorCompanionAccountDB.blocked or {}
    ThorCompanionAccountDB.blocked=list
    list[#list+1]=table.concat({date("%Y-%m-%d %H:%M:%S"),event,C.text(who,"?"),C.text(what,"?"),
        "page="..tostring(page),"combat="..tostring(InCombatLockdown() and true or false),
        C.text(debugstack and debugstack(2,8,0))}," | ")
    while #list>20 do table.remove(list,1) end
end)
SLASH_THORCOMPANION1="/thorcompanion"
SlashCmdList.THORCOMPANION=function(arg)
    if not db then return end
    local cmd=(arg or ""):lower():match("^%s*(%S*)")
    if cmd=="off" then db.enabled=false; sync()
    elseif cmd=="on" or cmd=="" then
        db.enabled=true; dirty=true; sync()
        if not root or not root:IsVisible() then say("Waiting for the v2 bottom canvas. Use /thorsplit mode v2.") end
    elseif cmd=="combat" then
        local mode=(arg or ""):lower():match("^%s*%S+%s+(%S+)")
        if mode=="on" or mode=="off" then
            db.combatHome=mode=="on"; syncCombat(); dirty=true
        end
        say("Combat Home: "..(db.combatHome==false and "off" or "on"))
    elseif cmd=="worldmap" and C.setWorldMapMode then
        local mode=(arg or ""):lower():match("^%s*%S+%s+(%S+)")
        if not mode or mode=="status" then say(C.worldMapDockStatus() or "Custom map active."); return end
        if mode=="follow" then
            local value=(arg or ""):lower():match("^%s*%S+%s+%S+%s+(%S+)")
            if value=="on" or value=="off" then
                db.worldMapFollow=value=="on"
                if C.invalidateWorldMapCamera then C.invalidateWorldMapCamera() end
                dirty=true; sync()
            end
            say("Guide auto-follow: "..(db.worldMapFollow==false and "off" or "on"))
            return
        end
        if mode=="debug" then
            db.worldMapDebug=not db.worldMapDebug
            if C.worldMapDebug then C.worldMapDebug() end
            return
        end
        local ok,msg=C.setWorldMapMode(mode)
        if ok then dirty=true; sync() else say(msg) end
    elseif cmd=="mapsource" or cmd=="guidemap" then
        -- One switch for the Map and Guide tabs (guidemap: the old name).
        local mode=(arg or ""):lower():match("^%s*%S+%s+(%S+)")
        if mode=="world" or mode=="native" then db.guideMap=mode; dirty=true; sync() end
        say("Map source: "..(db.guideMap=="native" and "native (the game's world map)" or "world (ThorCompanion's continent map)"))
    elseif cmd=="pad" and C.pad then
        C.pad.command((arg or ""):match("^%s*%S+%s*(.*)$"))
    elseif cmd=="guidedump" and C.dumpGuideStep then
        C.dumpGuideStep()
    elseif cmd=="trainerdump" and C.dumpTrainerServices then
        C.dumpTrainerServices()
    elseif cmd=="homemap" then
        local mode=(arg or ""):lower():match("^%s*%S+%s+(%S+)")
        if mode=="world" then db.homeMap="world" elseif mode=="native" then db.homeMap=nil end
        if mode then dirty=true; sync() end
        say("Home minimap: "..(db.homeMap=="world" and "world (ThorCompanion's continent map)" or "native (the game's minimap)"))
    elseif cmd=="card" and C.cardCommand then
        C.cardCommand((arg or ""):match("^%s*%S+%s*(.-)%s*$"))
    elseif cmd=="hide" and C.hideCommand then
        C.hideCommand((arg or ""):match("^%s*%S+%s*(.-)%s*$"))
    elseif cmd=="frames" and C.framesLog then
        C.framesLog((arg or ""):match("^%s*%S+%s*(.-)%s*$"))
    elseif cmd=="tapcast" then
        local mode=(arg or ""):lower():match("^%s*%S+%s+(%S+)")
        if InCombatLockdown() then say("Leave combat first.") return end
        if mode=="on" then db.tapCast=nil elseif mode=="off" then db.tapCast=false end
        if C.padView then C.padView:syncTaps() end
        say("Tap the pads to cast: "..(db.tapCast==false and "off" or "on").."  (/thorcompanion tapcast on | off)")
    elseif cmd=="cooldowns" and C.cooldownsCommand then
        C.cooldownsCommand((arg or ""):match("^%s*%S+%s*(.-)%s*$"))
    elseif cmd=="procs" and C.procsCommand then
        C.procsCommand((arg or ""):match("^%s*%S+%s*(.-)%s*$"))
    elseif cmd=="targetauras" and C.targetAurasLog then
        C.targetAurasLog()
    elseif cmd=="hots" and C.hotsLog then
        C.hotsLog()
    elseif cmd=="open" and C.autoOpenCommand then
        C.autoOpenCommand((arg or ""):lower():match("^%s*%S+%s+(%S+)"))
    elseif cmd=="smart" and C.smartLog then
        C.smartLog()
    elseif cmd=="bagcheck" and C.bagCheck then
        C.bagCheck()
    elseif cmd=="keyboard" then
        C.keyboardCommand((arg or ""):lower():match("^%s*%S+%s+(%S+)"))
    elseif cmd=="window" then
        local mode=(arg or ""):lower():match("^%s*%S+%s+(%S+)")
        if mode=="on" then db.window=true elseif mode=="off" then db.window=false
        elseif mode=="auto" then db.window=nil
        elseif mode=="reset" then db.windowPos=nil; db.windowScale=nil; if win then placeWindow() end end
        if mode then db.enabled=true; dirty=true; sync() end
        say("Window mode: "..(windowMode() and "on" or "off")..(db.window==nil and " (auto: on without ThorSplit)" or "")
            .."  -  /thorcompanion window on | off | auto | reset")
    elseif cmd=="castbar" then
        local mode=(arg or ""):lower():match("^%s*%S+%s+(%S+)")
        if mode=="game" or mode=="show" then db.gameCastbar="show" elseif mode=="ours" or mode=="hide" then db.gameCastbar=nil end
        C.syncGameCastbar()
        say("Game cast bar: "..(db.gameCastbar=="show" and "shown (/thorcompanion castbar ours to hide it)" or "hidden, Home's is used (/thorcompanion castbar game to show it)"))
    elseif cmd=="fog" then
        -- Unexplored areas on the continent map: tinted (on), hidden (off)
        -- or tinted with a colour: /thorcompanion fog .6 .8 1
        local rest=(arg or ""):lower():match("^%s*%S+%s+(.+)$") or ""
        local r,g,b=rest:match("^([%d.]+)%s+([%d.]+)%s+([%d.]+)")
        r,g,b=tonumber(r),tonumber(g),tonumber(b)
        if r and g and b then db.fog={math.min(1,r),math.min(1,g),math.min(1,b)}
        elseif rest:match("^off") then db.fog="off"
        elseif rest:match("^on") then db.fog=nil end
        if C.redrawWorldMaps then C.redrawWorldMaps() end
        local f=db.fog
        say("Fog: "..(f=="off" and "off (unexplored areas hidden)" or type(f)=="table" and string.format("tint %.2f %.2f %.2f",f[1],f[2],f[3]) or "on (unexplored areas tinted)")
            ..(C.OVERLAYS and "" or " - no area data installed, explored areas only"))
    elseif cmd=="minimap" and C.setMinimapMode then
        local mode=(arg or ""):lower():match("^%s*%S+%s+(%S+)")
        if mode=="status" or not mode then say(C.minimapDockStatus()); return end
        local ok,msg=C.setMinimapMode(mode)
        if ok then dirty=true; sync(); say(C.minimapDockStatus()) else say(msg) end
    elseif modules[cmd] then
        db.enabled=true; dirty=true; sync()
        db.page=cmd
        if root then selectPage(cmd) end
    else say("on | off | home | map | guide | quests | bags | character | pad | mapsource world/native | homemap native/world | fog on/off/r g b | minimap native/plain/fit/custom/status | worldmap native/custom/status/debug | combat on/off/status") end
end

