-- Talking to NPCs, loot and flights on the second screen. Each page opens
-- by itself with the game's own window and goes back to the page you were
-- on when it closes; none has a tab.
--   Talk:    an NPC's chat options and quests, a quest's text with Accept /
--            Decline, hand-in (Continue / Complete) and the reward choice,
--            the upgrade for your spec marked.
--   Loot:    the loot window (one item, or all) and group rolls (Need /
--            Greed / Pass with the time left).
--   Flights: the flight master's destinations and costs; Fly here.
local _,C=...
local function txt(v,f) return C.text(v,f) end
local function num(v) return C.number(v) end
local function call(fn,...)
    if type(fn)~="function" then return end
    local r={pcall(fn,...)}
    if r[1] then return unpack(r,2,table.maxn(r)) end
end
local QUALITY={[0]={.62,.62,.62},{1,1,1},{.12,1,0},{0,.44,.87},{.64,.21,.93},{1,.5,0}}
local function qcolor(q) return QUALITY[num(q) or 1] or QUALITY[1] end
local function on(bg,yes) bg:SetColorTexture(yes and .13 or .105,yes and .27 or .13,yes and .35 or .16,1) end

-- open with an event, back to where you were when the window closes
local back={}
-- isUp (optional): is the game's window really up? Asked before the page
-- opens, and every half second while it's up (back to your page when
-- it isn't: a close that came before its open).
local function opener(page,opens,closes,onOpen,onClose,isUp)
    local ev=CreateFrame("Frame")
    for _,e in ipairs(opens) do pcall(ev.RegisterEvent,ev,e) end
    for _,e in ipairs(closes) do pcall(ev.RegisterEvent,ev,e) end
    local isOpen={} for _,e in ipairs(opens) do isOpen[e]=true end
    ev:SetScript("OnEvent",function(_,event,...)
        if isOpen[event] then
            local cur=C.currentPage and C.currentPage()
            if cur~=page then back[page]=cur end
            if onOpen then pcall(onOpen,event,...) end
            C.openLater(page,isUp)
        else
            -- (onClose may keep the page: true)
            if onClose and onClose(event,...) then if C.refresh then C.refresh() end return end
            C.cancelOpen(page)
            local cur=C.currentPage and C.currentPage()
            if cur==page and back[page] and C.selectPage then C.selectPage(back[page],true) end
            back[page]=nil
        end
    end)
    if isUp then
        local wait=0
        ev:SetScript("OnUpdate",function(_,dt)
            wait=wait+dt
            if wait<.5 then return end
            wait=0
            if C.currentPage and C.currentPage()==page and not isUp() then
                if onClose then pcall(onClose,"gone") end
                if C.selectPage then C.selectPage(back[page] or "home",true) end
                back[page]=nil
            end
        end)
    end
end

---------------------------------------------------------------------------
-- Talk: gossip and quests
---------------------------------------------------------------------------
local talk={view=nil,sel=nil}
local OPTS=6
-- a text box that scrolls with the wheel or a drag
local function textBox(parent,w,h)
    local sf=CreateFrame("ScrollFrame",nil,parent)
    sf:SetSize(w,h)
    local content=CreateFrame("Frame",nil,sf); content:SetSize(w,h)
    sf:SetScrollChild(content)
    local fs=C.label(content,13,{.85,.88,.9}); fs:SetPoint("TOPLEFT",0,0); fs:SetWidth(w-6); fs:SetJustifyH("LEFT")
    if fs.SetWordWrap then fs:SetWordWrap(true) end
    if fs.SetSpacing then fs:SetSpacing(2) end
    local function scrollTo(y)
        local max=math.max(0,(fs:GetStringHeight() or 0)-h+8)
        sf:SetVerticalScroll(math.max(0,math.min(max,y)))
    end
    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel",function(_,d) scrollTo(sf:GetVerticalScroll()-d*40) end)
    sf:EnableMouse(true)
    local dragY,startScroll
    sf:SetScript("OnMouseDown",function() local _,y=GetCursorPosition(); dragY=y/(sf:GetEffectiveScale() or 1); startScroll=sf:GetVerticalScroll() end)
    sf:SetScript("OnMouseUp",function() dragY=nil end)
    sf:SetScript("OnUpdate",function()
        if not dragY then return end
        local _,y=GetCursorPosition(); y=y/(sf:GetEffectiveScale() or 1)
        scrollTo(startScroll+(y-dragY))
    end)
    return {frame=sf,text=fs,set=function(s) fs:SetText(s or ""); content:SetHeight(math.max(h,(fs:GetStringHeight() or 0)+8)); sf:SetVerticalScroll(0) end}
end
function talk:build(frame)
    self.title=C.label(frame,16,{.9,.8,.55}); self.title:SetPoint("TOPLEFT",2,0); self.title:SetWidth(340); self.title:SetJustifyH("LEFT")
    if self.title.SetWordWrap then self.title:SetWordWrap(false) end
    self.body=textBox(frame,340,262)
    self.body.frame:SetPoint("TOPLEFT",2,-26)
    -- options / rewards on the right
    self.opts={}
    for i=1,OPTS do
        local b=CreateFrame("Button",nil,frame)
        b:SetSize(226,40); b:SetPoint("TOPLEFT",350,-(i-1)*44)
        b:RegisterForClicks("AnyUp")
        b.bg=C.fill(b,.08,.11,.14)
        b.icon=b:CreateTexture(nil,"ARTWORK"); b.icon:SetSize(30,30); b.icon:SetPoint("LEFT",5,0)
        b.icon:SetTexCoord(.08,.92,.08,.92)
        b.name=C.label(b,12,{.92,.95,.98}); b.name:SetPoint("TOPLEFT",42,-4); b.name:SetWidth(178); b.name:SetJustifyH("LEFT")
        if b.name.SetMaxLines then b.name:SetMaxLines(2) end
        b.sub=C.label(b,10,{.6,.87,.61}); b.sub:SetPoint("BOTTOMLEFT",42,3)
        b.count=C.label(b,10,{1,1,1}); b.count:SetPoint("BOTTOMRIGHT",b.icon,"BOTTOMRIGHT",-1,1)
        local index=i
        b:SetScript("OnClick",function() local o=self.list and self.list[index]; if o and o.fn then o.fn(o) end; C.refresh() end)
        self.opts[i]=b
    end
    self.a1,self.a1bg,self.a1l=C.button(frame,"",110,34,function() if self.act1 then self.act1() end C.refresh() end)
    self.a1:SetPoint("TOPLEFT",350,-OPTS*44-2)
    self.a2,self.a2bg,self.a2l=C.button(frame,"",110,34,function() if self.act2 then self.act2() end C.refresh() end)
    self.a2:SetPoint("TOPLEFT",466,-OPTS*44-2)
    self.status=C.label(frame,12,{.75,.8,.84}); self.status:SetPoint("BOTTOMLEFT",2,2); self.status:SetWidth(560); self.status:SetJustifyH("LEFT")
end
local function money(c) return C.money and C.money(c) or tostring(c) end
-- the quest's rewards: { kind ("choice"/"reward"), index, name, icon, count, quality, link }
local function rewards(kind)
    local out={}
    local n=num(call(kind=="choice" and GetNumQuestChoices or GetNumQuestRewards)) or 0
    for i=1,n do
        local name,icon,count,quality=call(GetQuestItemInfo,kind,i)
        if name then
            local link=call(GetQuestItemLink,kind,i)
            out[#out+1]={kind=kind,index=i,name=txt(name),icon=icon,count=num(count),quality=num(quality),link=link}
        end
    end
    return out
end
-- the reward choice your spec scores best
local function bestChoice(list)
    local best,bestGain
    for _,r in ipairs(list) do
        if r.link and C.gearScore then
            local up,gain=C.gearScore(r.link,true)
            r.up=up
            local g=type(gain)=="number" and gain or (up and 0) or nil
            if up and (not bestGain or (g or 0)>bestGain) then best,bestGain=r,g or 0 end
        end
    end
    return best
end
local function questLines()
    local list={}
    local G=C_GossipInfo
    if talk.view=="gossip" and G then
        for _,q in ipairs(call(G.GetActiveQuests) or {}) do
            list[#list+1]={name=txt(q.title),icon=q.isComplete and "Interface\\GossipFrame\\ActiveQuestIcon" or "Interface\\GossipFrame\\IncompleteQuestIcon",
                sub=q.isComplete and "Ready to hand in" or "In progress",fn=function() call(G.SelectActiveQuest,q.questID) end}
        end
        for _,q in ipairs(call(G.GetAvailableQuests) or {}) do
            list[#list+1]={name=txt(q.title),icon="Interface\\GossipFrame\\AvailableQuestIcon",
                sub=q.questLevel and ("Level "..q.questLevel) or "New quest",fn=function() call(G.SelectAvailableQuest,q.questID) end}
        end
        for _,o in ipairs(call(G.GetOptions) or {}) do
            list[#list+1]={name=txt(o.name),icon=o.icon or "Interface\\GossipFrame\\GossipGossipIcon",fn=function() call(G.SelectOption,o.gossipOptionID) end}
        end
    elseif talk.view=="greeting" then
        for i=1,(num(call(GetNumActiveQuests)) or 0) do
            list[#list+1]={name=txt(call(GetActiveTitle,i)),icon="Interface\\GossipFrame\\ActiveQuestIcon",sub="Hand in",fn=function() call(SelectActiveQuest,i) end}
        end
        for i=1,(num(call(GetNumAvailableQuests)) or 0) do
            list[#list+1]={name=txt(call(GetAvailableTitle,i)),icon="Interface\\GossipFrame\\AvailableQuestIcon",sub="New quest",fn=function() call(SelectAvailableQuest,i) end}
        end
    end
    return list
end
function talk:refresh()
    local v=self.view
    local title,body,list,status="","",{},""
    self.act1,self.act2=nil,nil
    local l1,l2
    if v=="gossip" or v=="greeting" then
        title=txt(call(UnitName,"npc"),"")
        body=v=="gossip" and txt(C_GossipInfo and call(C_GossipInfo.GetText)) or txt(call(GetGreetingText))
        list=questLines()
        status=#list==0 and "Nothing to talk about." or "Tap a quest or an option."
        l1,self.act1="Goodbye",function() if C_GossipInfo and C_GossipInfo.CloseGossip then call(C_GossipInfo.CloseGossip) end; call(CloseQuest) end
    elseif v=="detail" then
        title=txt(call(GetTitleText),"Quest")
        body=txt(call(GetQuestText)).."\n\n|cffe0c060Objectives|r\n"..txt(call(GetObjectiveText))
        for _,r in ipairs(rewards("choice")) do r.sub="Choose one"; list[#list+1]=r end
        for _,r in ipairs(rewards("reward")) do r.sub="You get"; list[#list+1]=r end
        local m=num(call(GetRewardMoney)) or 0
        local xp=num(call(GetRewardXP)) or 0
        status=(m>0 and ("Reward: "..money(m).."  ") or "")..(xp>0 and (xp.." XP") or "")
        l1,self.act1="Accept",function() call(AcceptQuest) end
        l2,self.act2="Decline",function() call(DeclineQuest) end
    elseif v=="progress" then
        title=txt(call(GetTitleText),"Quest")
        body=txt(call(GetProgressText))
        for i=1,(num(call(GetNumQuestItems)) or 0) do
            local name,icon,count=call(GetQuestItemInfo,"required",i)
            if name then list[#list+1]={name=txt(name),icon=icon,count=num(count),sub="Needed"} end
        end
        local ready=call(IsQuestCompletable)
        status=ready and "You have everything." or "Not done yet."
        if ready then l1,self.act1="Continue",function() call(CompleteQuest) end end
        l2,self.act2="Goodbye",function() call(CloseQuest) end
    elseif v=="complete" then
        title=txt(call(GetTitleText),"Quest")
        body=txt(call(GetRewardText))
        local choices=rewards("choice")
        local best=bestChoice(choices)
        if #choices>0 and not self.sel then self.sel=(best or choices[1]).index end
        for _,r in ipairs(choices) do
            r.sub=(r.up and "Upgrade" or "")..(r==best and " (best)" or "")
            r.selected=r.index==self.sel
            r.fn=function() self.sel=r.index end
            list[#list+1]=r
        end
        for _,r in ipairs(rewards("reward")) do r.sub="You get"; list[#list+1]=r end
        local m=num(call(GetRewardMoney)) or 0
        local xp=num(call(GetRewardXP)) or 0
        status=(#choices>1 and "Pick your reward, then Complete. " or "")..(m>0 and (money(m).."  ") or "")..(xp>0 and (xp.." XP") or "")
        l1,self.act1="Complete",function()
            local n=#choices
            if n>1 and not self.sel then return end
            call(GetQuestReward,n>0 and self.sel or 0)
        end
        if C.gearScoredBy and #choices>1 then status=status.."  "..(C.gearScoredBy() or "") end
    else
        status="Talk to someone."
    end
    self.title:SetText(title)
    if body~=self.lastBody then self.body.set(body); self.lastBody=body end
    self.list=list
    for i,b in ipairs(self.opts) do
        local o=list[i]
        if o then
            b.icon:SetTexture(o.icon)
            local c=o.quality and qcolor(o.quality) or {.92,.95,.98}
            b.name:SetText(o.name or ""); b.name:SetTextColor(c[1],c[2],c[3])
            b.sub:SetText(o.sub or "")
            b.count:SetText((o.count or 0)>1 and o.count or "")
            b.bg:SetColorTexture(o.selected and .12 or .08,o.selected and .21 or .11,o.selected and .27 or .14,1)
            b:Show()
        else b:Hide() end
    end
    self.a1:SetShown(l1~=nil); if l1 then self.a1l:SetText(l1) end
    self.a2:SetShown(l2~=nil); if l2 then self.a2l:SetText(l2) end
    if v=="detail" then self.a1bg:SetColorTexture(.16,.36,.2,1) else self.a1bg:SetColorTexture(.105,.13,.16,1) end
    self.status:SetText(status)
end
C.register("talk","Talk",talk,true)
local VIEWS={GOSSIP_SHOW="gossip",QUEST_GREETING="greeting",QUEST_DETAIL="detail",QUEST_PROGRESS="progress",QUEST_COMPLETE="complete"}
opener("talk",{"GOSSIP_SHOW","QUEST_GREETING","QUEST_DETAIL","QUEST_PROGRESS","QUEST_COMPLETE"},{"GOSSIP_CLOSED","QUEST_FINISHED"},
    function(event) talk.view=VIEWS[event]; talk.sel=nil; talk.lastBody=nil end,
    function(event)
        -- (one closes as the next opens: stay while either is still up)
        local gossip=GossipFrame and GossipFrame:IsShown()
        local quest=QuestFrame and QuestFrame:IsShown()
        if event=="QUEST_FINISHED" and gossip then talk.view="gossip"; talk.lastBody=nil return true end
        if event=="GOSSIP_CLOSED" and quest then return true end
        talk.view=nil
        return false
    end,
    function()
        -- (a client without these frames: taken as up, events only)
        if not (GossipFrame or QuestFrame) then return true end
        local function up(f) return f and f:IsShown() end
        return up(GossipFrame) or up(QuestFrame)
    end)

---------------------------------------------------------------------------
-- Loot and rolls
---------------------------------------------------------------------------
local loot={rolls={},open=false}
local leaveDetail
local LROWS=6
function loot:build(frame)
    self.heading=C.label(frame,14,{.85,.71,.35}); self.heading:SetPoint("TOPLEFT",2,0)
    self.rows={}
    for i=1,LROWS do
        local r=CreateFrame("Button",nil,frame)
        r:SetSize(576,44); r:SetPoint("TOPLEFT",0,-22-(i-1)*48)
        r:RegisterForClicks("AnyUp")
        r.bg=C.fill(r,.08,.11,.14)
        r.icon=r:CreateTexture(nil,"ARTWORK"); r.icon:SetSize(36,36); r.icon:SetPoint("LEFT",4,0)
        r.icon:SetTexCoord(.08,.92,.08,.92)
        r.count=C.label(r,10,{1,1,1}); r.count:SetPoint("BOTTOMRIGHT",r.icon,"BOTTOMRIGHT",-1,1)
        r.name=C.label(r,13,{.92,.95,.98}); r.name:SetPoint("TOPLEFT",48,-6); r.name:SetWidth(250); r.name:SetJustifyH("LEFT")
        if r.name.SetWordWrap then r.name:SetWordWrap(false) end
        r.sub=C.label(r,11,{.62,.69,.75}); r.sub:SetPoint("TOPLEFT",48,-25); r.sub:SetWidth(250); r.sub:SetJustifyH("LEFT")
        r.bar=CreateFrame("StatusBar",nil,r); r.bar:SetPoint("BOTTOMLEFT",48,3); r.bar:SetSize(250,3)
        r.bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8"); r.bar:SetStatusBarColor(.85,.71,.35,1)
        r.btn={}
        for j,v in ipairs({{1,"Need",{.16,.36,.2}},{2,"Greed",{.3,.27,.12}},{0,"Pass",{.25,.12,.12}}}) do
            local b,bg,l=C.button(r,v[2],80,34,function()
                local roll=r.roll
                if roll then call(RollOnLoot,roll.id,v[1]); roll.chose=v[2] end
                C.refresh()
            end)
            b:SetPoint("RIGHT",-(3-j)*84-4,0)
            bg:SetColorTexture(v[3][1],v[3][2],v[3][3],1)
            l:SetFont(STANDARD_TEXT_FONT,13,"")
            r.btn[v[1]]=b
        end
        local index=i
        r:SetScript("OnClick",function()
            local e=self.entries and self.entries[index]
            if e and e.slot then call(LootSlot,e.slot)
            elseif e and e.roll then self.detail=e.roll.id end
            C.refresh()
        end)
        self.rows[i]=r
    end
    -- a roll's full tooltip: stats, type, binding
    local d=CreateFrame("Frame",nil,frame)
    d:SetPoint("TOPLEFT",0,-22); d:SetPoint("BOTTOMRIGHT",0,20)
    C.fill(d,.07,.1,.125)
    self.dIcon=d:CreateTexture(nil,"ARTWORK"); self.dIcon:SetSize(40,40); self.dIcon:SetPoint("TOPLEFT",8,-8)
    self.dIcon:SetTexCoord(.08,.92,.08,.92)
    self.dUp=C.label(d,13,{.6,.87,.61}); self.dUp:SetPoint("TOPLEFT",56,-12); self.dUp:SetWidth(300); self.dUp:SetJustifyH("LEFT")
    self.dText=textBox(d,350,250); self.dText.frame:SetPoint("TOPLEFT",8,-54)
    self.dBtn={}
    for j,v in ipairs({{1,"Need",{.16,.36,.2}},{2,"Greed",{.3,.27,.12}},{0,"Pass",{.25,.12,.12}}}) do
        local b,bg,l=C.button(d,v[2],190,40,function()
            if self.detail then C.lootRoll(self.detail,v[1]) end
            self.detail=nil; C.refresh()
        end)
        b:SetPoint("TOPRIGHT",-8,-8-(j-1)*46)
        bg:SetColorTexture(v[3][1],v[3][2],v[3][3],1)
        l:SetFont(STANDARD_TEXT_FONT,14,"")
        self.dBtn[v[1]]=b
    end
    local bk=C.button(d,"< Back",190,34,function() self.detail=nil; leaveDetail(); C.refresh() end)
    bk:SetPoint("BOTTOMRIGHT",-8,8)
    self.dFrame=d
    d:Hide()
    self.all=C.button(frame,"Loot all",120,34,function()
        for i=1,(num(call(GetNumLootItems)) or 0) do call(LootSlot,i) end
        C.refresh()
    end)
    self.all:SetPoint("BOTTOMRIGHT",0,22)
    self.status=C.label(frame,12,{.75,.8,.84}); self.status:SetPoint("BOTTOMLEFT",2,2); self.status:SetWidth(560); self.status:SetJustifyH("LEFT")
end
local tip
local function tooltipLines(setup)
    if not tip then
        tip=CreateFrame("GameTooltip","ThorCompanionLootTip",UIParent,"GameTooltipTemplate")
    end
    tip:SetOwner(UIParent,"ANCHOR_NONE")
    tip:ClearLines()
    if not pcall(setup,tip) then return "" end
    local out={}
    for i=2,tip:NumLines() do
        local l=_G["ThorCompanionLootTipTextLeft"..i]
        local r=_G["ThorCompanionLootTipTextRight"..i]
        local lt=l and txt(l:GetText()) or ""
        local rt=r and r:IsShown() and txt(r:GetText()) or ""
        if lt~="" or rt~="" then
            local cr,cg,cb=1,1,1
            if l then cr,cg,cb=l:GetTextColor() end
            local hex=string.format("|cff%02x%02x%02x",math.floor((C.number(cr) or 1)*255),math.floor((C.number(cg) or 1)*255),math.floor((C.number(cb) or 1)*255))
            out[#out+1]=hex..lt..(rt~="" and ("    "..rt) or "").."|r"
        end
    end
    tip:Hide()
    return table.concat(out,"\n")
end
-- "Mail · Chest  ·  Upgrade" for a link
local function itemLine(link)
    if not link then return "" end
    local parts={}
    local _,_,sub,loc=call(C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant,link)
    if sub and txt(sub)~="" then parts[#parts+1]=txt(sub) end
    if loc and loc~="" and _G[loc] then parts[#parts+1]=txt(_G[loc]) end
    if C.gearScore then
        local up=C.gearScore(link,true)
        if up then parts[#parts+1]="|cff70d070Upgrade|r" end
    end
    return table.concat(parts," · ")
end
function loot:refresh()
    -- a roll's details, while it's still open
    local det=self.detail and self.rolls[self.detail]
    if det and not det.chose then
        self.dFrame:Show()
        local id=det.id
        local icon,name,_,quality,_,canNeed,canGreed=call(GetLootRollItemInfo,id)
        local link=call(GetLootRollItemLink,id)
        local c=qcolor(quality)
        self.dIcon:SetTexture(icon)
        local up=C.gearScore and link and C.gearScore(link,true)
        self.dUp:SetText(up and "Upgrade for your spec" or (up==false and "|cffa0a0a0Not an upgrade|r" or ""))
        local body=string.format("|cff%02x%02x%02x%s|r\n",c[1]*255,c[2]*255,c[3]*255,txt(name,"?"))..tooltipLines(function(t) t:SetLootRollItem(id) end)
        if body~=self.lastDet then self.dText.set(body); self.lastDet=body end
        self.dBtn[1]:SetShown(canNeed and true or false)
        self.dBtn[2]:SetShown(canGreed~=false)
        self.heading:SetText(math.ceil(det.ends-GetTime()).."s left to roll")
        self.status:SetText("")
        for _,r in ipairs(self.rows) do r:Hide() end
        self.all:Hide()
        return
    end
    self.detail=nil; self.lastDet=nil
    self.dFrame:Hide()
    local e={}
    local now=GetTime()
    for id,roll in pairs(self.rolls) do
        if now>roll.ends then self.rolls[id]=nil
        else
            local icon,name,count,quality,bop,canNeed,canGreed=call(GetLootRollItemInfo,id)
            if name then
                local what=itemLine(call(GetLootRollItemLink,id))
                e[#e+1]={roll=roll,icon=icon,name=txt(name),count=num(count),quality=num(quality),
                    sub=roll.chose and ("You chose "..roll.chose) or ((what~="" and (what.."  ·  ") or "")..(bop and "BoP · " or "")..math.ceil(roll.ends-now).."s · tap for stats"),
                    canNeed=canNeed,canGreed=canGreed,left=(roll.ends-now)/roll.len}
            end
        end
    end
    local rolls=#e
    if self.open then
        for i=1,(num(call(GetNumLootItems)) or 0) do
            local icon,name,count,_,quality,locked=call(GetLootSlotInfo,i)
            if name or icon then
                local what=itemLine(call(GetLootSlotLink,i))
                e[#e+1]={slot=i,icon=icon,name=txt(name,"Coins"),count=num(count),quality=num(quality),
                    sub=(what~="" and (what.."  ·  ") or "")..(locked and "Can't loot" or "Tap to loot")}
            end
        end
    end
    self.entries=e
    for i,r in ipairs(self.rows) do
        local x=e[i]
        if x then
            r.roll=x.roll
            r.icon:SetTexture(x.icon)
            r.count:SetText((x.count or 0)>1 and x.count or "")
            local c=qcolor(x.quality)
            r.name:SetText(x.name); r.name:SetTextColor(c[1],c[2],c[3])
            r.sub:SetText(x.sub or "")
            local isRoll=x.roll~=nil and not x.roll.chose
            r.btn[1]:SetShown(isRoll and x.canNeed and true or false)
            r.btn[2]:SetShown(isRoll and x.canGreed~=false)
            r.btn[0]:SetShown(isRoll)
            r.bar:SetShown(x.roll~=nil); if x.roll then r.bar:SetMinMaxValues(0,1); r.bar:SetValue(x.left) end
            r:Show()
        else r:Hide() end
    end
    self.all:SetShown(self.open and #e>rolls)
    self.heading:SetText(rolls>0 and (rolls.." roll"..(rolls==1 and "" or "s")..(self.open and " and your loot" or "")) or "Loot")
    self.status:SetText(#e==0 and "Nothing left." or (rolls>0 and "Need, Greed or Pass on each roll." or "Tap an item to take it."))
end
C.register("loot","Loot",loot,true)
-- (rolls tick down: refreshed while any is open)
local tick=CreateFrame("Frame")
tick:SetScript("OnUpdate",function(self,dt)
    self.t=(self.t or 0)+dt
    if self.t<.5 then return end
    self.t=0
    if next(loot.rolls) and C.currentPage and C.currentPage()=="loot" and C.refresh then C.refresh() end
end)
-- the loot window opens the page; rolls go to the Rolls card instead
opener("loot",{"LOOT_OPENED"},{"LOOT_CLOSED"},
    function() loot.open=true end,
    function()
        loot.open=false
        -- (stay while a roll's details are open)
        return loot.detail~=nil and loot.rolls[loot.detail]~=nil
    end)
-- the full details of one roll on the Loot page (from the card's icon)
function C.openRollDetail(id)
    if not loot.rolls[id] then return end
    loot.detail=id
    local cur=C.currentPage and C.currentPage()
    if cur~="loot" and not back.loot then back.loot=cur end
    if C.selectPage then C.selectPage("loot",true) end
end
function leaveDetail()
    if C.currentPage and C.currentPage()=="loot" and not loot.open and back.loot and C.selectPage then
        C.selectPage(back.loot,true); back.loot=nil
    end
end

---------------------------------------------------------------------------
-- Rolls: kept here, shown by the Rolls card (Cards.lua). Results come from
-- the game's loot messages ("Need Roll - 84 for [item] by You", "X won:
-- [item]"), matched with the game's own wording.
---------------------------------------------------------------------------
local function pattern(fmt)
    if type(fmt)~="string" then return nil end
    local out=fmt:gsub("%%%d?%$?s","\1"):gsub("%%%d?%$?d","\2")
    out=out:gsub("[%(%)%.%+%-%*%?%[%]%^%$%%]","%%%0")
    out=out:gsub("\1","(.+)"):gsub("\2","(%%d+)")
    return "^"..out.."$"
end
local function pat(name,english)
    local p=pattern(_G[name])
    return p or english
end
local P
local function patterns()
    if P then return P end
    P={
        need=pat("LOOT_ROLL_ROLLED_NEED","^Need Roll %- (%d+) for (.+) by (.+)$"),
        greed=pat("LOOT_ROLL_ROLLED_GREED","^Greed Roll %- (%d+) for (.+) by (.+)$"),
        de=pat("LOOT_ROLL_ROLLED_DE","^Disenchant Roll %- (%d+) for (.+) by (.+)$"),
        youWon=pat("LOOT_ROLL_YOU_WON","^You won: (.+)$"),
        won=pat("LOOT_ROLL_WON","^(.+) won: (.+)$"),
        allPassed=pat("LOOT_ROLL_ALL_PASSED","^Everyone passed on: (.+)$"),
    }
    return P
end
local function itemName(link) return link and txt(link):match("%[(.-)%]") end
local function rollFor(itemText)
    local n=itemName(itemText) or itemText
    local best
    for _,r in pairs(loot.rolls) do
        if r.name==n and (not best or (best.result and not r.result)) then best=r end
    end
    return best
end
local me=UnitName("player")
local rev=CreateFrame("Frame")
for _,e in ipairs({"START_LOOT_ROLL","CANCEL_LOOT_ROLL","CHAT_MSG_LOOT","PLAYER_LOGIN"}) do pcall(rev.RegisterEvent,rev,e) end
rev:SetScript("OnEvent",function(_,event,a1,a2)
    if event=="PLAYER_LOGIN" then me=UnitName("player") return end
    if event=="START_LOOT_ROLL" then
        local len=(num(a2) or 60000)/1000
        local link=call(GetLootRollItemLink,a1)
        local _,name=call(GetLootRollItemInfo,a1)
        loot.rolls[a1]={id=a1,ends=GetTime()+len,len=len,link=link,name=txt(name) ~="" and txt(name) or itemName(link)}
    elseif event=="CANCEL_LOOT_ROLL" then
        local r=loot.rolls[a1]
        -- (the roll is over: kept a few seconds if there's a result to show)
        if r and (r.chose=="Pass" or not r.chose) then loot.rolls[a1]=nil
        elseif r then r.over=GetTime() end
        if loot.detail==a1 then loot.detail=nil; leaveDetail() end
    elseif event=="CHAT_MSG_LOOT" then
        local msg=txt(a1)
        local p=patterns()
        for kind,label in pairs({need="Need",greed="Greed",de="Disenchant"}) do
            local n,item,who=msg:match(p[kind])
            if n then
                local r=rollFor(item)
                if r and (who==me or who==YOU or who=="You") then r.myRoll=tonumber(n); r.chose=r.chose or label end
                return
            end
        end
        local item=msg:match(p.youWon)
        if item then local r=rollFor(item); if r then r.winner="You"; r.over=r.over or GetTime() end return end
        local who
        who,item=msg:match(p.won)
        if who and item then local r=rollFor(item); if r then r.winner=who; r.over=r.over or GetTime() end return end
        item=msg:match(p.allPassed)
        if item then local r=rollFor(item); if r then r.winner="nobody"; r.over=r.over or GetTime() end end
    end
end)
-- the rolls to show, oldest first: { roll, icon, quality, canNeed, canGreed, left (0-1) }
function C.lootRolls()
    local now,out=GetTime(),{}
    for id,r in pairs(loot.rolls) do
        -- (results stay 8 s; a roll nobody reports on goes 10 s after its time)
        if (r.over and now-r.over>8) or now>r.ends+10 then loot.rolls[id]=nil
        else
            local icon,name,_,quality,_,canNeed,canGreed=call(GetLootRollItemInfo,id)
            out[#out+1]={roll=r,icon=icon or r.icon,quality=num(quality) or r.quality,canNeed=canNeed,canGreed=canGreed,
                left=math.max(0,(r.ends-now)/r.len),open=not r.chose and now<r.ends}
            r.icon=r.icon or icon; r.quality=r.quality or num(quality)
        end
    end
    table.sort(out,function(a,b) return a.roll.ends<b.roll.ends end)
    return out
end
function C.lootRoll(id,choice)
    local r=loot.rolls[id]
    if not r then return end
    call(RollOnLoot,id,choice)
    if choice==0 then loot.rolls[id]=nil
    else r.chose=choice==1 and "Need" or (choice==2 and "Greed" or "Disenchant") end
    if loot.detail==id then loot.detail=nil; leaveDetail() end
end
C.lootQuality=qcolor

---------------------------------------------------------------------------
-- Flights
---------------------------------------------------------------------------
local flights
flights=C.listPage({
    read=function()
        local out={}
        local here
        for i=1,(num(call(NumTaxiNodes)) or 0) do
            local kind=txt(call(TaxiNodeGetType,i))
            local name=txt(call(TaxiNodeName,i),"?")
            if kind=="CURRENT" then here=name
            elseif kind=="REACHABLE" then
                local cost=num(call(TaxiNodeCost,i)) or 0
                local town,zone=name:match("^(.-),%s*(.+)$")
                out[#out+1]={key=i,index=i,name=town or name,sub=(zone or "").."  ·  "..money(cost),
                    icon="Interface\\Icons\\Ability_Mount_Gryphon_01",cost=cost,
                    info=name.."\n\nCost: "..money(cost)..((num(GetMoney()) or 0)<cost and "\n|cffe06050More than you have.|r" or "")}
            end
        end
        table.sort(out,function(a,b) return a.name<b.name end)
        flights.here=here
        return out
    end,
    actions={
        {label="Fly here",color={.16,.36,.2},fn=function(e) call(TakeTaxiNode,e.index) return "Flying to "..e.name.."." end},
    },
    empty="No flights from here",
    status=function() return flights.here and ("You're at "..flights.here..".") or "" end,
})
C.register("flights","Flights",flights,true)
opener("flights",{"TAXIMAP_OPENED"},{"TAXIMAP_CLOSED"},function() flights.offset=0; flights.sel=nil end)
