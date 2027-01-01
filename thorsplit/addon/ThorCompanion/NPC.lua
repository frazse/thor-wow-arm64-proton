-- Talking to NPCs, loot and flights on the second screen. Each page opens
-- by itself with the game's own window and goes back to the page you were
-- on when it closes; none has a tab.
--   Talk:    an NPC's chat options and quests, a quest's text with Accept /
--            Decline, hand-in (Continue / Complete) and the reward choice,
--            the upgrade for your spec marked.
--   Loot:    the loot window (one item, or all) and group rolls (Need /
--            Greed / Pass with the time left).
--   Flights: the flight master's map: its points, Polestar's pick, Fly here.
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
    local half=math.floor(C.pageExtra()/2)
    self.title=C.label(frame,16,{.9,.8,.55}); self.title:SetPoint("TOPLEFT",2,0); self.title:SetWidth(340+half); self.title:SetJustifyH("LEFT")
    if self.title.SetWordWrap then self.title:SetWordWrap(false) end
    self.body=textBox(frame,340+half,262)
    self.body.frame:SetPoint("TOPLEFT",2,-26)
    -- options / rewards on the right
    self.opts={}
    for i=1,OPTS do
        local b=CreateFrame("Button",nil,frame)
        b:SetSize(226+half,40); b:SetPoint("TOPLEFT",350+half,-(i-1)*44)
        b:RegisterForClicks("AnyUp")
        b.bg=C.fill(b,.08,.11,.14)
        b.icon=b:CreateTexture(nil,"ARTWORK"); b.icon:SetSize(30,30); b.icon:SetPoint("LEFT",5,0)
        b.icon:SetTexCoord(.08,.92,.08,.92)
        b.name=C.label(b,12,{.92,.95,.98}); b.name:SetPoint("TOPLEFT",42,-4); b.name:SetWidth(178+half); b.name:SetJustifyH("LEFT")
        if b.name.SetMaxLines then b.name:SetMaxLines(2) end
        b.sub=C.label(b,10,{.6,.87,.61}); b.sub:SetPoint("BOTTOMLEFT",42,3)
        b.count=C.label(b,10,{1,1,1}); b.count:SetPoint("BOTTOMRIGHT",b.icon,"BOTTOMRIGHT",-1,1)
        local index=i
        b:SetScript("OnClick",function() local o=self.list and self.list[index]; if o and o.fn then o.fn(o) end; C.refresh() end)
        self.opts[i]=b
    end
    self.a1,self.a1bg,self.a1l=C.button(frame,"",110,34,function() if self.act1 then self.act1() end C.refresh() end)
    self.a1:SetPoint("TOPLEFT",350+half,-OPTS*44-2)
    self.a2,self.a2bg,self.a2l=C.button(frame,"",110,34,function() if self.act2 then self.act2() end C.refresh() end)
    self.a2:SetPoint("TOPLEFT",466+half,-OPTS*44-2)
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
    local wide=C.pageExtra()
    self.heading=C.label(frame,14,{.85,.71,.35}); self.heading:SetPoint("TOPLEFT",2,0)
    self.rows={}
    for i=1,LROWS do
        local r=CreateFrame("Button",nil,frame)
        r:SetSize(576+wide,44); r:SetPoint("TOPLEFT",0,-22-(i-1)*48)
        r:RegisterForClicks("AnyUp")
        r.bg=C.fill(r,.08,.11,.14)
        r.icon=r:CreateTexture(nil,"ARTWORK"); r.icon:SetSize(36,36); r.icon:SetPoint("LEFT",4,0)
        r.icon:SetTexCoord(.08,.92,.08,.92)
        r.count=C.label(r,10,{1,1,1}); r.count:SetPoint("BOTTOMRIGHT",r.icon,"BOTTOMRIGHT",-1,1)
        r.name=C.label(r,13,{.92,.95,.98}); r.name:SetPoint("TOPLEFT",48,-6); r.name:SetWidth(250+wide); r.name:SetJustifyH("LEFT")
        if r.name.SetWordWrap then r.name:SetWordWrap(false) end
        r.sub=C.label(r,11,{.62,.69,.75}); r.sub:SetPoint("TOPLEFT",48,-25); r.sub:SetWidth(250+wide); r.sub:SetJustifyH("LEFT")
        r.bar=CreateFrame("StatusBar",nil,r); r.bar:SetPoint("BOTTOMLEFT",48,3); r.bar:SetSize(250+wide,3)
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
    self.dUp=C.label(d,13,{.6,.87,.61}); self.dUp:SetPoint("TOPLEFT",56,-12); self.dUp:SetWidth(300+wide); self.dUp:SetJustifyH("LEFT")
    self.dText=textBox(d,350+wide,250); self.dText.frame:SetPoint("TOPLEFT",8,-54)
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
    -- (the rank stands right of the name)
    local rf=_G.ThorCompanionLootTipTextRight1
    local rank=rf and rf:IsShown() and txt(rf:GetText()) or ""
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
    return table.concat(out,"\n"),rank
end
C.tooltipLines=tooltipLines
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
        local body=string.format("|cff%02x%02x%02x%s|r\n",c[1]*255,c[2]*255,c[3]*255,txt(name,"?"))..(tooltipLines(function(t) t:SetLootRollItem(id) end))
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
-- The flight master's map: the continent (the Map tab's own picture) with
-- every flight point on it - where you are (blue), where you can fly
-- (green), known but not from here (grey) - and the one Polestar's guide
-- wants (gold, named). Tap a point for its cost and the route; Fly here.
-- Polestar's choice is read at run time (Polestar.QoL.Flight, and its
-- FLIGHT_MARK_CHANGED message), never copied.
local MAPW,MAPH,SIDEX,SIDEW=392,378,400,176
local flights={sel=nil,nodes={},bySlot={},mark=nil}
local function psFlight()
    local ps=_G.Polestar
    return type(ps)=="table" and type(ps.QoL)=="table" and type(ps.QoL.Flight)=="table" and ps.QoL.Flight or nil
end
-- the slot Polestar wants: its own mark, else worked out from its step
local function polestarSlot()
    local F=psFlight()
    if not F then return end
    local slot=num(F.node)
    if slot then return slot end
    local dest,id=call(F.Destination)
    if id then
        local s,listed=call(F.SlotOf,id)
        if s or listed then return num(s) end
    end
    if dest then return num(call(F.FindNode,dest)) end
end
-- every flight point of this map, at continent percent
local function readLegacyTaxiNodes()
    local nodes,bySlot={},{}
    local count=num(call(NumTaxiNodes)) or 0
    for slot=1,count do
        local x,y=call(TaxiNodePosition,slot)
        x,y=num(x),num(y)
        local e={slot=slot,name=txt(call(TaxiNodeName,slot),"?"),
            kind=txt(call(TaxiNodeGetType,slot),"NONE"),cost=num(call(TaxiNodeCost,slot)) or 0}
        bySlot[slot]=e
        if x and y then
            e.x,e.y=x*100,y*100
            nodes[#nodes+1]=e
        end
    end
    return nodes,bySlot
end
local function readNodes()
    local nodes,bySlot=readLegacyTaxiNodes()
    local mapID=num(call(GetTaxiMapID))
    local cid=mapID and C.continentOf and call(C.continentOf,mapID) or mapID
    if not cid and C.continentOf and C_Map then
        cid=call(C.continentOf,call(C_Map.GetBestMapForUnit,"player"))
    end
    if _G.TaxiFrame and _G.TaxiFrame:IsShown() and next(bySlot) then
        return nodes,bySlot,cid
    end
    -- (a taxi map below the continent: its rectangle on it)
    local x0,x1,y0,y1=0,1,0,1
    if mapID and cid and mapID~=cid and C_Map and C_Map.GetMapRectOnMap then
        local a,b,c,d=call(C_Map.GetMapRectOnMap,mapID,cid)
        if num(a) and num(b) and num(c) and num(d) then x0,x1,y0,y1=a,b,c,d end
    end
    local list=mapID and C_TaxiMap and call(C_TaxiMap.GetAllTaxiNodes,mapID)
    if C.readable(list) and type(list)=="table" and #list>0 then
        nodes={}
        for _,n in ipairs(list) do
            local slot=num(n.slotIndex)
            local pos=n.position
            local x,y
            if pos then x,y=call(pos.GetXY,pos) end
            x,y=num(x),num(y)
            local state=Enum and Enum.FlightPathState
            local kind=state and num(n.state)
            local e={slot=slot,name=txt(n.name,"?"),
                kind=kind and (kind==state.Current and "CURRENT" or kind==state.Reachable and "REACHABLE" or "NONE")}
            if x and y then
                e.x,e.y=(x0+x*(x1-x0))*100,(y0+y*(y1-y0))*100
                nodes[#nodes+1]=e
            end
            if slot and slot>=1 then bySlot[slot]=e end
        end
    end
    for slot,e in pairs(bySlot) do
        e.kind=txt(call(TaxiNodeGetType,slot),e.kind or "NONE")
        e.cost=num(call(TaxiNodeCost,slot)) or e.cost or 0
        e.name=txt(call(TaxiNodeName,slot),e.name or "?")
    end
    for _,e in ipairs(nodes) do e.kind=e.kind or "NONE" end
    return nodes,bySlot,cid
end
-- the hops from here to a slot: pairs of slots (or nil: one straight line)
local function hops(slot)
    local n=num(call(GetNumRoutes,slot))
    if not (n and n>0 and TaxiGetNodeSlot) then return end
    local out={}
    for h=1,n do
        local a,b=num(call(TaxiGetNodeSlot,slot,h,true)),num(call(TaxiGetNodeSlot,slot,h,false))
        if not (a and b) then return end
        out[#out+1]={a,b}
    end
    return out
end
local FLIGHT_ROWS=6
local function sorted()
    local list={}
    for _,e in pairs(flights.bySlot) do
        if e.kind=="REACHABLE" then list[#list+1]=e end
    end
    table.sort(list,function(a,b)
        if a.name~=b.name then return a.name<b.name end
        return a.slot<b.slot
    end)
    return list
end
local PIN={CURRENT={.3,.75,1},REACHABLE={.3,.85,.4},NONE={.45,.48,.5},DISTANT={.45,.48,.5}}

function flights:build(frame)
    MAPW,SIDEX=392+C.pageExtra(),400+C.pageExtra()
    local box=CreateFrame("Frame",nil,frame)
    box:SetPoint("TOPLEFT",0,0); box:SetSize(MAPW,MAPH)
    self.box=box
    if C.newWorldCanvas then
        self.world=C.newWorldCanvas(box,MAPW,MAPH)
        self.world.noName=false
    end
    local classic=CreateFrame("Frame",nil,box)
    classic:SetAllPoints(box)
    classic.texture=classic:CreateTexture(nil,"BACKGROUND")
    classic.texture:SetAllPoints(classic)
    classic:Hide()
    self.classicArt=classic
    local art=self.world and self.world.art or box
    -- (pins and lines over the map's art, clipped with it)
    local over=CreateFrame("Frame",nil,art)
    over:SetAllPoints(art); over:SetFrameLevel(art:GetFrameLevel()+5)
    self.over=over
    self.pins={}
    self.lines={}
    self.markName=C.label(over,13,{1,.85,.35}); self.markName:SetFont(STANDARD_TEXT_FONT,13,"OUTLINE")
    self.selName=C.label(over,13,{1,1,1}); self.selName:SetFont(STANDARD_TEXT_FONT,13,"OUTLINE")
    -- zoom and "fit" buttons in the map's corner
    self.zoomButtons={}
    local function zb(t,x,fn)
        local b,_,l=C.button(over,t,30,26,fn); b:SetPoint("BOTTOMRIGHT",x,4); l:SetFont(STANDARD_TEXT_FONT,15,"")
        b:SetFrameLevel(over:GetFrameLevel()+4)
        self.zoomButtons[#self.zoomButtons+1]=b
    end
    zb("+",-4,function() if self.world then self.world:zoomBy(1.4) end self:place() end)
    zb("-",-38,function() if self.world then self.world:zoomBy(1/1.4) end self:place() end)
    zb("All",-72,function() self:fit(true) end)
    -- the side: where you are, the pick, Fly
    local side=CreateFrame("Frame",nil,frame)
    side:SetPoint("TOPLEFT",SIDEX,0); side:SetSize(SIDEW,MAPH)
    C.fill(side,.07,.1,.125)
    self.hereLabel=C.label(side,12,{.62,.78,.9}); self.hereLabel:SetPoint("TOPLEFT",8,-8); self.hereLabel:SetWidth(SIDEW-16)
    self.rows={}
    for i=1,FLIGHT_ROWS do
        local row,bg=C.button(side,"",SIDEW-16,34,function()
            local e=self.entries[(self.listOffset or 0)+i]
            if e and e.kind=="REACHABLE" then
                self.sel=e.slot
                self:focus(e.slot)
                C.refresh()
            end
        end)
        row:SetPoint("TOPLEFT",8,-40-(i-1)*38)
        row.name=C.label(row,12)
        row.name:SetPoint("TOPLEFT",5,-3)
        row.name:SetWidth(SIDEW-26)
        row.name:SetWordWrap(false)
        row.detail=C.label(row,10)
        row.detail:SetPoint("BOTTOMLEFT",5,3)
        row.bg=bg
        self.rows[i]=row
    end
    self.info=C.label(side,12,{.75,.8,.84})
    self.info:SetPoint("TOPLEFT",8,-292)
    self.info:SetWidth(SIDEW-16)
    local fly,flyBg,flyL=C.button(side,"Fly here",SIDEW-16,40,function()
        local e=self.sel and flights.bySlot[self.sel]
        if not (e and e.kind=="REACHABLE") then return end
        if (num(GetMoney()) or 0)<e.cost then self.msg="Not enough money." C.refresh() return end
        call(TakeTaxiNode,e.slot)
    end)
    fly:SetPoint("BOTTOMLEFT",8,8); flyBg:SetColorTexture(.16,.36,.2,1); flyL:SetFont(STANDARD_TEXT_FONT,15,"")
    self.fly,self.flyL=fly,flyL
    self.prevList=C.button(side,"<",38,24,function()
        self.listOffset=math.max(0,(self.listOffset or 0)-FLIGHT_ROWS)
        C.refresh()
    end)
    self.prevList:SetPoint("TOPLEFT",8,-268)
    self.nextList=C.button(side,">",38,24,function()
        self.listOffset=(self.listOffset or 0)+FLIGHT_ROWS
        C.refresh()
    end)
    self.nextList:SetPoint("TOPRIGHT",-8,-268)
    self.listRange=C.label(side,11)
    self.listRange:SetPoint("TOP",0,-273)
    self.status=C.label(frame,12,{.75,.8,.84}); self.status:SetPoint("TOPLEFT",0,-MAPH-8); self.status:SetWidth(576)
end
-- the view: every point that matters (here, reachable, Polestar's)
function flights:fit(snap)
    local w=self.world
    if not w then return end
    local x0,x1,y0,y1
    for _,e in pairs(flights.bySlot) do
        if e.x and e.y and (e.kind=="REACHABLE" or e.kind=="CURRENT") then
            x0,x1=math.min(x0 or e.x,e.x),math.max(x1 or e.x,e.x)
            y0,y1=math.min(y0 or e.y,e.y),math.max(y1 or e.y,e.y)
        end
    end
    if not x0 then return end
    local lw,lh=w:dims()
    local M=34
    local dx,dy=math.max((x1-x0)/100*lw,1),math.max((y1-y0)/100*lh,1)
    local s=math.min((w.w-2*M)/dx,(w.h-2*M)/dy)
    w.target=nil; w.handUntil=nil
    w:setView((x0+x1)/2,(y0+y1)/2,math.min(s*lw/w.w,12))
    w:paint(); self:place()
end
-- bring a point into view (the zoom as it is)
function flights:focus(slot)
    local w,e=self.world,flights.bySlot[slot]
    if self.classic or not (w and e and e.x and e.y) then return end
    local l,t,sx,sy=w:bounds()
    if e.x<l+sx*.1 or e.x>l+sx*.9 or e.y<t+sy*.1 or e.y>t+sy*.9 then
        w.target={x=e.x,y=e.y,z=w.z}
    end
end
local function pinButton(self,i)
    local b=self.pins[i]
    if b then return b end
    b=CreateFrame("Button",nil,self.over)
    b:SetFrameLevel(self.over:GetFrameLevel()+2)
    b:RegisterForClicks("AnyUp")
    b.ring=b:CreateTexture(nil,"ARTWORK",nil,1); b.ring:SetAllPoints(); b.ring:SetColorTexture(0,0,0,1)
    b.dot=b:CreateTexture(nil,"ARTWORK",nil,2); b.dot:SetPoint("TOPLEFT",2,-2); b.dot:SetPoint("BOTTOMRIGHT",-2,2)
    b:SetScript("OnClick",function(f) if f.slot then self.sel=f.slot; C.refresh() end end)
    self.pins[i]=b
    return b
end
local function line(self,i)
    local l=self.lines[i]
    if not l then
        l=self.over:CreateLine(nil,"OVERLAY",nil,i%2==1 and 3 or 4)
        self.lines[i]=l
    end
    return l
end
-- pins, names and the route at the view as it is now
function flights:place()
    local w=self.world
    if not w and not self.classic then return end
    local W,H=MAPW,MAPH
    local function at(e)
        if self.classic and e.x and e.y then return e.x/100*W,e.y/100*H end
        if not w then return end
        local nx,ny=w:normalized(e.x,e.y)
        if not nx then return end
        return nx/100*W,ny/100*H
    end
    local i=0
    self.markName:Hide(); self.selName:Hide()
    for _,e in ipairs(flights.nodes) do
        local px,py=at(e)
        if (e.kind=="CURRENT" or e.kind=="REACHABLE") and px and px>=-8 and px<=W+8 and py>=-8 and py<=H+8 then
            i=i+1
            local b=pinButton(self,i)
            local mark=e.slot and e.slot==flights.mark
            local sel=e.slot and e.slot==self.sel
            local size=(mark or sel) and 18 or (e.kind=="REACHABLE" or e.kind=="CURRENT") and 13 or 9
            b:SetSize(size,size)
            b:ClearAllPoints(); b:SetPoint("CENTER",self.over,"TOPLEFT",px,-py)
            local c=mark and {1,.82,.25} or PIN[e.kind] or PIN.NONE
            b.dot:SetColorTexture(c[1],c[2],c[3],1)
            b.ring:SetColorTexture(sel and 1 or 0,sel and 1 or 0,sel and 1 or 0,1)
            b.slot=(e.kind=="REACHABLE") and e.slot or nil
            b:EnableMouse(b.slot~=nil)
            b:Show()
            if mark then
                self.markName:ClearAllPoints(); self.markName:SetPoint("BOTTOM",self.over,"TOPLEFT",px,-py+11)
                self.markName:SetText((e.name:match("^(.-),") or e.name)); self.markName:Show()
            end
            if sel and not mark then
                self.selName:ClearAllPoints(); self.selName:SetPoint("BOTTOM",self.over,"TOPLEFT",px,-py+11)
                self.selName:SetText((e.name:match("^(.-),") or e.name)); self.selName:Show()
            end
        end
    end
    for k=i+1,#self.pins do self.pins[k]:Hide() end
    -- the route to the pick: its hops, else a straight line
    local n=0
    local function seg(a,b)
        if not (a and b) then return end
        local ax,ay=at(a); local bx,by=at(b)
        if not (ax and bx) then return end
        for j=1,2 do
            n=n+1
            local l=line(self,n)
            l:SetStartPoint("TOPLEFT",self.over,ax,-ay); l:SetEndPoint("TOPLEFT",self.over,bx,-by)
            l:SetThickness(j==1 and 5 or 2.5)
            if j==1 then l:SetColorTexture(0,0,0,.8) else l:SetColorTexture(1,.9,.5,1) end
            l:Show()
        end
    end
    if self.sel and flights.bySlot[self.sel] then
        local route=hops(self.sel)
        if route then for _,h in ipairs(route) do seg(flights.bySlot[h[1]],flights.bySlot[h[2]]) end
        else seg(flights.here,flights.bySlot[self.sel]) end
    end
    for k=n+1,#self.lines do self.lines[k]:Hide() end
end
function C.flightsOwnNative()
    return flights.open and flights.frame and flights.frame:IsVisible()
end
function flights:refreshList()
    local entries=sorted()
    self.entries=entries
    if self.lastListedSelection~=self.sel then
        for i,e in ipairs(entries) do
            if e.slot==self.sel then self.listOffset=math.floor((i-1)/FLIGHT_ROWS)*FLIGHT_ROWS; break end
        end
        self.lastListedSelection=self.sel
    end
    local maxOffset=math.floor(math.max(0,#entries-1)/FLIGHT_ROWS)*FLIGHT_ROWS
    local offset=math.min(self.listOffset or 0,maxOffset)
    self.listOffset=offset
    for i,row in ipairs(self.rows) do
        local e=entries[offset+i]
        row:SetShown(e~=nil)
        if e then
            local marked=e.slot==self.mark
            row.name:SetText(e.name)
            row.name:SetTextColor(marked and 1 or .92,marked and .82 or .95,marked and .35 or .98)
            local state=money(e.cost)
            row.detail:SetText(marked and ("|cffffd659Polestar|r  ·  "..state) or state)
            C.chrome(row.bg,e.slot==self.sel and "active" or "choice")
        end
    end
    self.prevList:SetShown(offset>0)
    self.nextList:SetShown(offset<maxOffset)
    self.listRange:SetText(#entries>0 and ("%d–%d / %d"):format(offset+1,math.min(offset+FLIGHT_ROWS,#entries),#entries) or "")
end

function flights:syncTaxiArt()
    local taxi=_G.TaxiFrame
    local art=taxi and taxi:IsShown() and taxi.InsetBg
    local texture=art and call(art.GetTexture,art)
    self.classic=not not (texture and C.readable(texture))
    if self.classic then
        self.classicArt.texture:SetTexture(texture)
        self.classicArt.texture:SetTexCoord(art:GetTexCoord())
    end
    self.classicArt:SetShown(self.classic)
    local overParent=self.classic and self.classicArt or (self.world and self.world.art) or self.box
    if self.over:GetParent()~=overParent then
        self.over:SetParent(overParent)
        self.over:ClearAllPoints()
        self.over:SetAllPoints(overParent)
        self.over:SetFrameLevel(overParent:GetFrameLevel()+5)
    end
    for _,button in ipairs(self.zoomButtons) do button:SetShown(not self.classic) end
end

function flights:refresh()
    self.ready=false
    local ok,nodes,bySlot,cid=pcall(readNodes)
    if not ok then
        self.mapFailed=true
        nodes,bySlot=readLegacyTaxiNodes()
        cid=nil
    end
    flights.nodes,flights.bySlot=nodes,bySlot
    flights.here=nil
    for _,e in pairs(bySlot) do if e.kind=="CURRENT" then flights.here=e end end
    flights.mark=num(call(polestarSlot))
    if flights.mark and not (bySlot[flights.mark] and bySlot[flights.mark].kind=="REACHABLE") then flights.mark=nil end
    if self.sel and not (bySlot[self.sel] and bySlot[self.sel].kind=="REACHABLE") then self.sel=nil end
    if not self.sel and flights.mark then self.sel=flights.mark end
    local destinations=sorted()
    local mapOK=false
    if not self.mapFailed then
        local okMap,shown=pcall(function()
            self:syncTaxiArt()
            if not self.classic then
                if not (self.world and cid) then return false end
                self.world:setMap(cid)
                if self.fresh then self.fresh=nil; self:fit(true) end
                self.world:update()
            end
            self:place()
            return true
        end)
        mapOK=okMap and shown
        self.mapFailed=not okMap
    end
    self.box:SetShown(not not mapOK)
    if not mapOK and not self.sel and destinations[1] then self.sel=destinations[1].slot end
    self.hereLabel:SetText(flights.here and ("You're at\n|cffffffff"..flights.here.name.."|r") or "")
    local e=self.sel and bySlot[self.sel]
    if e then
        local poor=(num(GetMoney()) or 0)<e.cost
        local route=hops(e.slot)
        self.info:SetText((e.slot==self.mark and "|cffffd659Polestar’s route|r\n" or "")
            ..(route and #route>1 and (#route.." hops") or "")
            ..(poor and "\n|cffe06050Not enough money.|r" or ""))
        self.flyL:SetText("Fly here  ·  "..money(e.cost))
        self.fly:Show()
    else
        self.info:SetText(#destinations>0 and "Select a destination" or "No reachable flights")
        self.fly:Hide()
    end
    self:refreshList()
    local help=mapOK and (self.classic and "tap a pin or choose from the list" or "drag the map or tap a pin") or "choose a destination from the list"
    self.status:SetText(self.msg or (tostring(#destinations).." reachable  ·  "..help))
    self.msg=nil
    self.ready=#destinations>0
    if C.finishNativeHandoff then C.finishNativeHandoff("flights")
    elseif C.hideGameFrames then C.hideGameFrames() end
end
function flights:live(dt)
    if self.classic or not (self.world and self.box:IsShown()) then return end
    local ok=pcall(function()
        self.world:live(dt)
        self:place()
    end)
    if not ok then
        self.mapFailed=true
        C.refresh()
    end
end
C.register("flights","Flights",flights,true)
opener("flights",{"TAXIMAP_OPENED"},{"TAXIMAP_CLOSED"},function()
    flights.sel=nil
    flights.listOffset,flights.lastListedSelection=0,nil
    flights.open=true
    flights.mapFailed=nil
    flights.fresh=true
    if C.beginNativeHandoff then C.beginNativeHandoff("flights") end
end,function()
    flights.open,flights.ready=false,false
    if C.finishNativeHandoff then C.finishNativeHandoff("flights")
    elseif C.hideGameFrames then C_Timer.After(0,C.hideGameFrames) end
end)
-- Polestar marks its node a moment after the map opens
do
    local hooked
    local function hook()
        local ps=_G.Polestar
        if hooked or type(ps)~="table" or type(ps.On)~="function" then return end
        hooked=true
        pcall(ps.On,"FLIGHT_MARK_CHANGED",function()
            if C.currentPage and C.currentPage()=="flights" and C.refresh then C.refresh() end
        end)
    end
    local ev=CreateFrame("Frame")
    ev:RegisterEvent("PLAYER_LOGIN")
    ev:SetScript("OnEvent",hook)
end
