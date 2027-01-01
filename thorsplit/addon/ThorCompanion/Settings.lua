-- Settings tab: what goes where, by tapping. Cards on the pad panel
-- (alone and in a group), the game's frames hidden on the main screen,
-- and which cast bar to use. (Binds keep their own tab for now.)
local _,C=...
local settings={}
local LABELW,ROWH=112,28
local COLW,DROPW=278,156

local function combat() return InCombatLockdown and InCombatLockdown() end
local SIDE={{"none","None"},{"pet","Pet"},{"party","Party"},{"target","Target"},{"cooldowns","Cooldowns"},
    {"status","Status"},{"buffs","Buffs"},{"tick","Tick"},{"totems","Totems"},{"dungeon","Dungeon"},{"nearby","Nearby"}}
local CARDS=SIDE
local GROUPCARDS={{"same","Same"}}
for _,c in ipairs(SIDE) do GROUPCARDS[#GROUPCARDS+1]=c end
local MIDDLE={{"none","None"},{"target","Target"},{"cooldowns","Cooldowns"},{"raid","Raid"},{"status","Status"},{"buffs","Buffs"},{"dungeon","Dungeon"}}
local HIDES={{"pad","Controller bar"},{"player","Player frame"},{"xp","XP bar"},{"auras","Buffs"},
    {"pet","Pet frame"},{"swing","Swing timers"},{"minimap","Minimap"}}

local function cardsDb()
    C.db.cards=C.db.cards or {left="pet",right="target",center="none"}
    return C.db.cards
end
local function cardGet(field,inherit)
    local v=cardsDb()[field]
    if inherit and v==nil then return "same" end
    if C.cardSlotList then
        local list=C.cardSlotList(v,field=="center")
        return #list==0 and "none" or list
    end
    return v or "none"
end
local function cardToggle(field,val,inherit)
    local d=cardsDb()
    if val=="same" and inherit then d[field]=nil; return true end
    if val=="none" then d[field]="none"; return true end
    local cur=C.cardSlotList and C.cardSlotList(d[field],field=="center") or {}
    local out,removed={},false
    for _,id in ipairs(cur) do
        if id==val then removed=true else out[#out+1]=id end
    end
    if not removed then out[#out+1]=val end
    if #out==0 then d[field]="none"
    elseif #out==1 then d[field]=out[1]
    else d[field]=out end
    return false
end
local function cardSelected(cur,key)
    if type(cur)=="table" then
        for _,id in ipairs(cur) do if id==key then return true end end
        return false
    end
    return cur==key
end
-- each row: a label and its pills; get() the value, set(v) to change it
local ROWS={
    {label="Theme",choices={{"cool","Thor"},{"warm","Warcraft"},{"night","Celestial"}},
        get=function() return C.db.theme or "cool" end,set=C.setTheme},
    {label="Ranged on X",choices={{"auto","Auto"},{"manual","Manual"}},
        get=function() return C.pad.smartRangedEnabled() and "auto" or "manual" end,
        set=function(v) C.pad.setSmartRangedEnabled(v=="auto") end,
        combatAllowed=true},
    {label="Auto-open",choices={{"off","Off"},{"on","On"}},
        get=function() return C.db.autoOpen and "on" or "off" end,
        set=function(v) C.db.autoOpen=v=="on"; if C.syncAutoOpen then C.syncAutoOpen() end end,
        combatAllowed=true},
    {label="Sell junk",choices={{"off","By hand"},{"marked","Marked items"},{"all","Marked + grey"}},
        get=C.junkMode,set=function(v) C.db.sellJunk=v end,combatAllowed=true},
    {label="Equip upgrades",choices={{"ask","Ask"},{"off","Off"}},
        get=function() return C.db.equipPrompt==false and "off" or "ask" end,
        set=function(v) C.db.equipPrompt=v=="ask"; if C.syncEquipPrompt then C.syncEquipPrompt() end end,
        combatAllowed=true},
    {label="Touch keyboard",choices={{"auto","Auto"},{"on","On"},{"off","Off"}},
        get=function() local k=C.db.keyboard if k==nil then return "auto" end return k and "on" or "off" end,
        set=function(v) if v=="auto" then C.db.keyboard=nil else C.db.keyboard=v=="on" end end},
    {label="Zoom detail",choices={{"minimap","Terrain"},{"off","Off"}},
        get=function() return C.db.detailMap==false and "off" or "minimap" end,
        set=function(v) C.db.detailMap=v=="minimap"; if C.redrawWorldMaps then C.redrawWorldMaps() end end},
    {label="Stat food",choices={{"first","Stat first"},{"level","By level"}},
        get=function() return C.db.bestFoodStatFirst=="level" and "level" or "first" end,
        set=function(v) C.db.bestFoodStatFirst=v; if C.radar then C.radar.dirty=true; C.radar.update() end end,
        combatAllowed=true},
    {head="Cards on the pad panel"},
    {label="Left",multi=true,choices=CARDS,get=function() return cardGet("left") end,set=function(v) return cardToggle("left",v) end},
    {label="Left in a group",multi=true,choices=GROUPCARDS,get=function() return cardGet("leftGroup",true) end,set=function(v) return cardToggle("leftGroup",v,true) end},
    {label="Right",multi=true,choices=CARDS,get=function() return cardGet("right") end,set=function(v) return cardToggle("right",v) end},
    {label="Right in a group",multi=true,choices=GROUPCARDS,get=function() return cardGet("rightGroup",true) end,set=function(v) return cardToggle("rightGroup",v,true) end},
    {label="Middle",multi=true,choices=MIDDLE,get=function() return cardGet("center") end,set=function(v) return cardToggle("center",v) end},
    {label="Chat",choices={{"right","Right"},{"left","Left"},{"middle","Middle"},{"off","Off"}},
        get=function() local c=cardsDb().chat return c and c.side or "right" end,
        set=function(v) local d=cardsDb(); d.chat=d.chat or {side="right",whisper=true,party=true,raid=true,guild=false}; d.chat.side=v end},
    {label="Loot rolls",choices={{"right","Right"},{"left","Left"},{"off","Off"}},get=function() return cardsDb().rolls or "right" end,set=function(v) cardsDb().rolls=v end},
    {label="Group requests",choices={{"right","Right"},{"left","Left"},{"off","Off"}},get=function() return cardsDb().group or "right" end,set=function(v) cardsDb().group=v end},
    {label="Chat shows",toggles={{"whisper","Whispers"},{"party","Party"},{"raid","Raid"},{"guild","Guild"}},
        get=function(k) local c=cardsDb().chat if not c then return k~="guild" end return c[k] and true or false end,
        set=function(k) local d=cardsDb(); d.chat=d.chat or {side="right",whisper=true,party=true,raid=true,guild=false}; d.chat[k]=not d.chat[k] end},
}
-- Main screen: what the game still draws up there. A lit pill is hidden.
local function hideGet(k) return C.db.hideGame and C.db.hideGame[k] and true or false end
local function hideSet(k)
    C.db.hideGame=C.db.hideGame or {}
    C.db.hideGame[k]=not C.db.hideGame[k]
    if C.hideGameFrames then C.hideGameFrames() end
end
local LAYOUTROW={label="Layout",choices={{"box","Window"},{"loose","Loose"}},
    get=function() return C.desktopPrefs().on and "loose" or "box" end,set=function(v) C.setDesktop(v=="loose") end}
-- (the game's own setting, for the whole account)
local function bubbles(v)
    if v then
        pcall(SetCVar,"chatBubbles",v=="off" and "0" or "1")
        pcall(SetCVar,"chatBubblesParty",v=="all" and "1" or "0")
    end
    local function on(k) local ok,s=pcall(GetCVar,k) return ok and s=="1" end
    return on("chatBubbles") and (on("chatBubblesParty") and "all" or "on") or "off"
end
local SCREENROWS={
    {head="Hide on the main screen (lit = hidden)"},
    {label="Always",toggles=HIDES,get=hideGet,set=hideSet},
    {label="Windows",toggles={{"vendor","Vendor"},{"trainer","Trainer"},{"talk","NPC & quests"},{"mail","Mail"},
        {"trade","Trade"},{"flights","Flights"},{"loot","Loot"},{"auction","Auction"},{"professions","Professions"},{"books","Spells & talents"}},get=hideGet,set=hideSet},
    {label="Popups",toggles={{"rolls","Loot rolls"},{"requests","Invites etc."}},get=hideGet,set=hideSet},
    {label="Frames",toggles={{"target","Target"},{"party","Party"},{"raid","Raid"},{"chat","Chat"},{"tracker","Quest tracker"}},get=hideGet,set=hideSet},
    {label="Cast bar",choices={{"ours","Home's"},{"game","The game's"}},get=function() return C.db.gameCastbar=="show" and "game" or "ours" end,
        set=function(v) C.db.gameCastbar=v=="game" and "show" or nil; if C.syncGameCastbar then C.syncGameCastbar() end end},
    {label="Speech bubbles",choices={{"off","Off"},{"on","On"},{"all","+ Group"}},get=function() return bubbles() end,set=function(v) bubbles(v) end,
        combatAllowed=true},
    {head="On a desktop, with one screen"},
    LAYOUTROW,
}
-- (this tab while the desktop layout is on: what counts there)
local DESKROWS={
    {head="Loose pieces on the one screen (move them in the game's Edit Mode)"},
    {label="Layout",choices=LAYOUTROW.choices,get=LAYOUTROW.get,set=LAYOUTROW.set},
    {label="Pads show",choices={{"one","One set"},{"three","Three"},{"four","Four"},{"seven","All seven"}},
        get=function() return C.desktopPads() end,set=function(v) C.setDesktopPads(v) end},
    {label="Empty ones",choices={{0,"Hidden"},{.1,"10%"},{.2,"20%"},{.3,"30%"},{.5,"50%"},{1,"Solid"}},
        get=function() return C.desktopEmpty() end,set=function(v) C.setDesktopEmpty(v) end},
    {label="Map shows",choices={{"goal","Objective"},{"you","You"}},
        get=function() return C.desktopMapFollow() and "you" or "goal" end,set=function(v) C.desktopMapFollow(v=="you") end},
    {label="Map solid",choices={{0,"Hidden"},{.2,"20%"},{.4,"40%"},{.6,"60%"},{.8,"80%"},{1,"Solid"}},
        get=function() return C.desktopMapSolid(false) end,set=function(v) C.desktopMapSolid(false,v) end},
    {label="... in combat",choices={{0,"Hidden"},{.2,"20%"},{.4,"40%"},{.6,"60%"},{.8,"80%"},{1,"Solid"}},
        get=function() return C.desktopMapSolid(true) end,set=function(v) C.desktopMapSolid(true,v) end},
    {label="Pieces",toggles={{"pads","Pads"},{"map","Guide map"},{"xp","XP bar"},{"cast","Cast bar"},{"swing","Swing timers"},{"cooldowns","Cooldowns"},{"procs","Procs"}},
        get=function(k) if k=="swing" then return C.desktopSwing() and C.desktopPiece("cast") end return C.desktopPiece(k) end,
        set=function(k)
            if k=="swing" then
                local on=not (C.desktopSwing() and C.desktopPiece("cast"))
                if on then C.setDesktopPiece("cast",true) end
                C.desktopSwing(on) return
            end
            C.setDesktopPiece(k,not C.desktopPiece(k))
        end},
    {label="Also hide",toggles={{"xp","The game's XP"},{"swing","Game's swings"},{"tracker","Quest tracker"}},
        get=function(k)
            if k=="xp" then return not C.desktopPrefs().keepXP end
            if k=="swing" then return C.desktopHides("swing") end return hideGet(k) end,
        set=function(k)
            if k=="tracker" then return hideSet(k) end
            local d=C.desktopPrefs()
            if k=="xp" then d.keepXP=not d.keepXP or nil else d.hideSwing=not d.hideSwing or nil end
            if C.hideGameFrames then C.hideGameFrames() end
        end},
}
local TOASTROWS={
    {head="Toast messages (lit = shown)"},
    {label="Screen",choices={{"main","Top"},{"second","Bottom"}},combatAllowed=true,
        get=function() return C.db.toastPlace=="second" and "second" or "main" end,
        set=function(v) C.db.toastPlace=v=="second" and "second" or nil; if C.layoutToasts then C.layoutToasts() end end},
    {label="Show",toggles=C.TOASTS,get=C.toastOn,set=function(k) C.setToast(k,not C.toastOn(k)) end},
}

function settings:closeDropdown()
    self.openRow=nil
    if self.dropCatch then self.dropCatch:Hide() end
    if self.dropMenu then self.dropMenu:Hide() end
end
function settings:openDropdown(row,anchor,anchorX,anchorY)
    if self.openRow==row then self:closeDropdown(); self:refresh(); return end
    self.openRow=row
    local catch=self.dropCatch
    if not catch then
        catch=CreateFrame("Button",nil,self.general)
        catch:SetAllPoints(self.general)
        catch:SetFrameStrata("HIGH")
        catch:SetScript("OnClick",function() self:closeDropdown(); self:refresh() end)
        self.dropCatch=catch
    end
    local menu=self.dropMenu
    if not menu then
        menu=CreateFrame("Frame",nil,self.general)
        menu:SetFrameStrata("DIALOG")
        C.chromeFill(menu,"panel")
        for _,e in ipairs({{"TOPLEFT","TOPRIGHT",true},{"BOTTOMLEFT","BOTTOMRIGHT",true},
            {"TOPLEFT","BOTTOMLEFT",false},{"TOPRIGHT","BOTTOMRIGHT",false}}) do
            local t=menu:CreateTexture(nil,"BORDER")
            t:SetPoint(e[1]); t:SetPoint(e[2])
            if e[3] then t:SetHeight(1) else t:SetWidth(1) end
            t:SetColorTexture(.35,.48,.60,.95)
        end
        menu.items={}
        self.dropMenu=menu
    end
    local items=row.choices or {}
    local cols=#items>6 and 2 or 1
    local iw,ih,pad,gap=cols==2 and 118 or DROPW,22,4,3
    local rowsN=math.ceil(#items/cols)+(row.multi and 1 or 0)
    local mw,mh=cols*iw+(cols-1)*gap+pad*2,rowsN*ih+(rowsN-1)*gap+pad*2
    menu:SetSize(mw,mh)
    menu:ClearAllPoints()
    local rightCol=(anchorX or 0)>200
    local openUp=(anchorY or 0)+mh>370
    local vMenu=openUp and "BOTTOM" or "TOP"
    local vAnchor=openUp and "TOP" or "BOTTOM"
    local hSide=rightCol and "RIGHT" or "LEFT"
    menu:SetPoint(vMenu..hSide,anchor,vAnchor..hSide,0,openUp and 2 or -2)
    local function paintMenu()
        local cur=row.get()
        for i,c in ipairs(items) do
            local it=menu.items[i]
            if it then C.chrome(it.bg,cardSelected(cur,c[1]) and "active" or "choice") end
        end
    end
    for i,c in ipairs(items) do
        local it=menu.items[i]
        if not it then
            local b,bg,lab=C.button(menu,"",iw,ih)
            lab:SetFont(STANDARD_TEXT_FONT,12,"")
            it={b=b,bg=bg,lab=lab}
            menu.items[i]=it
        end
        local col,rIdx=(i-1)%cols,math.floor((i-1)/cols)
        it.b:SetSize(iw,ih)
        it.b:ClearAllPoints()
        it.b:SetPoint("TOPLEFT",menu,"TOPLEFT",pad+col*(iw+gap),-pad-rIdx*(ih+gap))
        it.lab:SetText(c[2])
        it.b:SetScript("OnClick",function()
            if combat() and not row.combatAllowed then self:closeDropdown(); self.msg="Leave combat to move cards."; C.refresh(); return end
            local close=row.set(c[1])
            self.msg=nil
            if not row.multi or close then
                self:closeDropdown()
            else
                paintMenu()
            end
            C.refresh()
        end)
        it.b:Show()
    end
    local total=#items
    if row.multi then
        total=total+1
        local it=menu.items[total]
        if not it then
            local b,bg,lab=C.button(menu,"Done",mw-pad*2,ih)
            lab:SetFont(STANDARD_TEXT_FONT,12,"")
            it={b=b,bg=bg,lab=lab}
            menu.items[total]=it
        end
        it.b:SetSize(mw-pad*2,ih)
        it.b:ClearAllPoints()
        it.b:SetPoint("TOPLEFT",menu,"TOPLEFT",pad,-pad-(rowsN-1)*(ih+gap))
        it.lab:SetText("Done")
        C.chrome(it.bg,"button")
        it.b:SetScript("OnClick",function() self:closeDropdown(); C.refresh() end)
        it.b:Show()
    end
    for i=total+1,#menu.items do menu.items[i].b:Hide() end
    paintMenu()
    catch:Show(); menu:Show()
    self:refresh()
end
function settings:build(frame)
    -- General | Binds
    self.view="general"
    self.tabs={}
    for i,v in ipairs({{"general","General"},{"screen","Main screen"},{"toasts","Toasts"},{"cooldowns","Cooldowns"},{"binds","Binds"}}) do
        local b,bg,lab=C.button(frame,v[2],82,26,function() self:closeDropdown(); self.view=v[1]; C.refresh() end)
        -- (up in the page's header)
        b:SetPoint("BOTTOMRIGHT",frame,"TOPRIGHT",-(5-i)*86-10,14)
        lab:SetFont(STANDARD_TEXT_FONT,13,"")
        self.tabs[v[1]]=bg
    end
    -- (both views also use the strip below the page: no Prev / Next here)
    self.general=CreateFrame("Frame",nil,frame)
    self.general:SetPoint("TOPLEFT"); self.general:SetPoint("BOTTOMRIGHT",0,-36)
    self.general:SetScript("OnHide",function() self:closeDropdown() end)
    self.bindsFrame=CreateFrame("Frame",nil,frame)
    self.bindsFrame:SetPoint("TOPLEFT",0,0); self.bindsFrame:SetPoint("BOTTOMRIGHT",0,-36)
    if C.bindsPanel then C.bindsPanel.frame=self.bindsFrame; C.bindsPanel:build(self.bindsFrame) end
    self.screen=CreateFrame("Frame",nil,frame)
    self.screen:SetPoint("TOPLEFT"); self.screen:SetPoint("BOTTOMRIGHT",0,-36)
    self.rows={}
    self:rowsIn(self.general,ROWS,true)
    self:rowsIn(self.screen,SCREENROWS,false)
    self.desk=CreateFrame("Frame",nil,frame)
    self.desk:SetPoint("TOPLEFT"); self.desk:SetPoint("BOTTOMRIGHT",0,-36)
    self:rowsIn(self.desk,DESKROWS,false)
    self.toasts=CreateFrame("Frame",nil,frame)
    self.toasts:SetPoint("TOPLEFT"); self.toasts:SetPoint("BOTTOMRIGHT",0,-36)
    local y=self:rowsIn(self.toasts,TOASTROWS,false)
    local try=C.button(self.toasts,"Show examples",150,30,function()
        self.toastNote:SetText(C.toastExamples() and (C.toastsOnMain and C.toastsOnMain() and "One after the other, on the top screen." or "One after the other, down here.") or "Everything is switched off.")
    end)
    try:SetPoint("TOPLEFT",LABELW,-y-12)
    self.toastNote=C.label(self.toasts,12,{.62,.69,.75})
    self.toastNote:SetPoint("LEFT",try,"RIGHT",12,0)
    self:buildCooldowns(frame)
    self.status=C.label(self.general,12,{.9,.75,.45})
    self.status:SetPoint("BOTTOMLEFT",4,4)
    self.status:SetWidth(568)
end
-- Cooldowns: which show in the row on the main screen, and when
local CDPAGE,CDROW=11,28
local WHEN={{"always","Always"},{"combat","In combat"},{"calm","Out of combat"},{"cool","On cooldown"},{"off","Never"}}
local WHENW={52,68,88,80,48}
function settings:buildCooldowns(frame)
    local f=CreateFrame("Frame",nil,frame)
    f:SetPoint("TOPLEFT"); f:SetPoint("BOTTOMRIGHT",0,-36)
    self.cds=f; self.cdPage=1; self.cdRows={}
    local wide=C.pageExtra()
    local more=math.floor(wide/2/#WHEN)
    local t=C.label(f,14,{.85,.71,.35}); t:SetPoint("TOPLEFT",2,-6)
    self.cdHead=t
    for i=1,CDPAGE do
        local y=26+(i-1)*CDROW
        local r={pills={}}
        r.f=CreateFrame("Frame",nil,f); r.f:SetPoint("TOPLEFT",0,-y); r.f:SetSize(576+wide,CDROW)
        r.icon=r.f:CreateTexture(nil,"ARTWORK"); r.icon:SetPoint("LEFT",4,0); r.icon:SetSize(22,22); r.icon:SetTexCoord(.08,.92,.08,.92)
        r.name=C.label(r.f,13,{.85,.89,.93}); r.name:SetPoint("LEFT",32,0); r.name:SetWidth(188+wide-more*#WHEN)
        if r.name.SetMaxLines then r.name:SetMaxLines(1) end
        local x=224+wide-more*#WHEN
        for k,w in ipairs(WHEN) do
            local b,bg,lab=C.button(r.f,w[2],WHENW[k]+more,22,function()
                if not r.spell then return end
                C.setCooldownWhen(r.spell,w[1]); C.refresh()
            end)
            b:SetPoint("LEFT",x,0); x=x+WHENW[k]+more+4
            lab:SetFont(STANDARD_TEXT_FONT,11,"")
            r.pills[k]={bg=bg,key=w[1]}
        end
        self.cdRows[i]=r
    end
    local function turn(d) self.cdPage=self.cdPage+d; C.refresh() end
    local y=26+CDPAGE*CDROW+6
    self.cdPrev=C.button(f,"Previous",90,26,function() turn(-1) end); self.cdPrev:SetPoint("TOPLEFT",4,-y)
    self.cdNext=C.button(f,"Next",90,26,function() turn(1) end); self.cdNext:SetPoint("TOPLEFT",100,-y)
    self.cdNote=C.label(f,12,{.62,.69,.75}); self.cdNote:SetPoint("TOPLEFT",200,-y-6); self.cdNote:SetWidth(372)
end
function settings:refreshCooldowns()
    local list=C.cooldownChoices()
    local pages=math.max(1,math.ceil(#list/CDPAGE))
    self.cdPage=math.max(1,math.min(pages,self.cdPage))
    self.cdHead:SetText("Cooldowns of 20 seconds or more, and when they show")
    for i,r in ipairs(self.cdRows) do
        local c=list[(self.cdPage-1)*CDPAGE+i]
        r.spell=c and c.name or nil
        r.f:SetShown(c~=nil)
        if c then
            r.icon:SetTexture((C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(c.id)) or "Interface/Icons/INV_Misc_QuestionMark")
            r.name:SetText(c.name)
            for _,p in ipairs(r.pills) do C.chrome(p.bg,p.key==c.when and "active" or "choice") end
        end
    end
    self.cdPrev:SetShown(pages>1); self.cdNext:SetShown(pages>1)
    self.cdNote:SetText(C.db.mainCooldowns==false and "The row is switched off: /thorcompanion cooldowns on"
        or #list==0 and "No spells with a long cooldown yet." or pages>1 and ("Page "..self.cdPage.." of "..pages..". The row holds 10 at a time.") or "The row holds 10 at a time.")
end
function settings:rowsIn(frame,list,useDrops)
    local y,col=0,0
    -- (two dropdowns on a line; three on a wide screen)
    local cols=math.floor((584+C.pageExtra())/292)
    for _,r in ipairs(list) do
        if r.head then
            if col>0 then y=y+ROWH; col=0 end
            local t=C.label(frame,14,{.85,.71,.35})
            t:SetPoint("TOPLEFT",2,-y-6)
            t:SetText(r.head)
            y=y+24
        elseif useDrops and r.choices then
            local x=col*292
            local t=C.label(frame,12,{.78,.83,.88})
            t:SetPoint("TOPLEFT",x+4,-y-7); t:SetWidth(LABELW-6); t:SetJustifyH("LEFT")
            if t.SetMaxLines then t:SetMaxLines(1) end
            t:SetText(r.label)
            local b,bg,lab=C.button(frame,"",DROPW,ROWH-6)
            b:SetPoint("TOPLEFT",x+LABELW,-y-2)
            lab:ClearAllPoints(); lab:SetPoint("LEFT",8,0); lab:SetPoint("RIGHT",-18,0); lab:SetJustifyH("LEFT")
            lab:SetFont(STANDARD_TEXT_FONT,12,"")
            local arrow=b:CreateTexture(nil,"OVERLAY")
            arrow:SetSize(13,13); arrow:SetPoint("RIGHT",-5,0)
            arrow:SetTexture("Interface/ChatFrame/ChatFrameExpandArrow")
            arrow:SetRotation(-math.pi/2); arrow:SetVertexColor(.72,.8,.88)
            local rowY=y
            b:SetScript("OnClick",function() self:openDropdown(r,b,x+LABELW,rowY+ROWH) end)
            r.drop={b=b,bg=bg,lab=lab}
            self.rows[#self.rows+1]=r
            if col==cols-1 then y=y+ROWH; col=0 else col=col+1 end
        else
            if col>0 then y=y+ROWH; col=0 end
            local t=C.label(frame,13,{.78,.83,.88})
            t:SetPoint("TOPLEFT",4,-y-8); t:SetWidth(LABELW-8); t:SetJustifyH("LEFT")
            t:SetText(r.label)
            local items=r.choices or r.toggles
            local w=r.toggles and 108 or 66
            -- (as many pills as fit on a line; the rest on the next)
            local perLine=math.max(1,math.floor((576+C.pageExtra()-LABELW)/w))
            r.pills={}
            for i,c in ipairs(items) do
                local b,bg,lab=C.button(frame,c[2],w-4,20,function()
                    if combat() and r.choices and list==ROWS and not r.combatAllowed then self.msg="Leave combat to move cards." C.refresh() return end
                    r.set(c[1]); self.msg=nil; C.refresh()
                end)
                local line=math.floor((i-1)/perLine)
                b:SetPoint("TOPLEFT",LABELW+((i-1)%perLine)*w,-y-2-line*22)
                lab:SetFont(STANDARD_TEXT_FONT,11,"")
                r.pills[i]={bg=bg,key=c[1]}
            end
            y=y+22*math.ceil(#items/perLine)+2
            self.rows[#self.rows+1]=r
        end
    end
    return y
end
function settings:refresh()
    for k,bg in pairs(self.tabs) do
        if k==self.view then C.chrome(bg,"active") else C.chrome(bg,"choice") end
    end
    local binds=self.view=="binds"
    self.general:SetShown(self.view=="general"); local loose=C.desktopOn and C.desktopOn() or false
    self.screen:SetShown(self.view=="screen" and not loose); self.desk:SetShown(self.view=="screen" and loose); self.toasts:SetShown(self.view=="toasts"); self.bindsFrame:SetShown(binds)
    self.cds:SetShown(self.view=="cooldowns")
    if self.view=="cooldowns" then self:refreshCooldowns() return end
    if binds then
        if C.bindsPanel then C.bindsPanel:refresh() end
        return
    end
    for _,r in ipairs(self.rows) do
        if r.drop then
            local cur=r.get()
            local function nameOf(id)
                for _,c in ipairs(r.choices) do if c[1]==id then return c[2] end end
                return tostring(id or "")
            end
            local label
            if type(cur)=="table" then
                if #cur==1 then label=nameOf(cur[1])
                elseif #cur==2 then label=nameOf(cur[1]).."+"..nameOf(cur[2])
                else label=nameOf(cur[1]).." +"..(#cur-1) end
            else
                label=nameOf(cur)
            end
            r.drop.lab:SetText(label)
            C.chrome(r.drop.bg,self.openRow==r and "active" or "choice")
        else
            for _,p in ipairs(r.pills) do
                local on
                if r.toggles then on=r.get(p.key) else on=r.get()==p.key end
                if on then C.chrome(p.bg,"active") else C.chrome(p.bg,"choice") end
            end
        end
    end
    self.status:SetText(self.msg or "")
end
C.settingsPanel=settings
C.register("settings","Settings",settings)
