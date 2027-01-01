-- Quests tab on the second screen: your quest log grouped by zone, with
-- difficulty colours, objectives, progress, "Ready" and "Polestar" badges,
-- filters, and a detail panel (objectives, XP / money, rewards with
-- upgrade scores) with Show on map, Track, Share and Abandon.
local _,C=...
local quests={filter="all",offset=0,sel=nil}
local LISTW,DETX,DETW=330,338,238
local LISTH=326

local function txt(v,f) return C.text(v,f) end
local function num(v) return C.number(v) end
local function combat() return InCombatLockdown and InCombatLockdown() end
local QL=C_QuestLog

---------------------------------------------------------------------------
-- Reading the log
---------------------------------------------------------------------------
local function difficulty(level)
    local fn=GetQuestDifficultyColor or GetDifficultyColor
    local ok,c=pcall(fn or function() end,level or 1)
    if ok and type(c)=="table" and c.r then return c.r,c.g,c.b end
    return 1,.82,0
end
-- Polestar's current guide step: the quests its goals name
local function polestarQuests()
    local out={}
    local P=rawget(_G,"Polestar")
    local E=type(P)=="table" and P.Engine
    if type(E)~="table" or type(E.GetStepIndex)~="function" or type(E.GetGuide)~="function" then return out end
    pcall(function()
        local g=E.GetGuide()
        local step=g and g.steps and g.steps[E.GetStepIndex()]
        for _,goal in ipairs(step and step.goals or {}) do
            local q=tonumber(goal.quest)
            if q then out[q]=true end
        end
    end)
    return out
end
local function objectives(id)
    local out={}
    if not (QL and QL.GetQuestObjectives) then return out end
    local ok,list=pcall(QL.GetQuestObjectives,id)
    for _,o in ipairs(ok and list or {}) do
        local t=txt(o.text)
        if t~="" then
            out[#out+1]={text=t,done=o.finished and true or false,have=num(o.numFulfilled),need=num(o.numRequired)}
        end
    end
    return out
end
local function progress(objs)
    local have,need=0,0
    for _,o in ipairs(objs) do
        if o.need and o.need>0 then have=have+math.min(o.have or 0,o.need); need=need+o.need
        else need=need+1; if o.done then have=have+1 end end
    end
    return need>0 and have/need or nil
end
-- The zone you're in, as the quest log names it: the zone map you're on
-- (from a building, cave or sub-area its parent zone), not the area text,
-- which inside an inn is the inn.
local function currentZone()
    local M=C_Map
    if M and M.GetBestMapForUnit and M.GetMapInfo then
        local ok,name=pcall(function()
            local id=M.GetBestMapForUnit("player")
            local zoneType=(Enum and Enum.UIMapType and Enum.UIMapType.Zone) or 3
            for _=1,6 do
                local info=id and M.GetMapInfo(id)
                if not info then return end
                if (info.mapType or 0)<=zoneType then return info.name end
                id=info.parentMapID
            end
        end)
        if ok and type(name)=="string" and name~="" then return name end
    end
    return txt((GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()))
end
local function readLog()
    local list,zone={},nil
    if not (QL and QL.GetNumQuestLogEntries and QL.GetInfo) then return list end
    local step=polestarQuests()
    local here=currentZone()
    local n=num(QL.GetNumQuestLogEntries()) or 0
    for i=1,math.min(n,200) do
        local q=QL.GetInfo(i)
        if q and C.readable(q.isHeader) then
            if q.isHeader then zone=txt(q.title,"Other")
            else
                local id=num(q.questID)
                local objs=id and objectives(id) or {}
                local ready=(q.isComplete==1 or q.isComplete==true)
                if not ready and id and QL.IsComplete then local ok,v=pcall(QL.IsComplete,id); ready=ok and v and true or false end
                list[#list+1]={index=i,id=id,title=txt(q.title,"Quest"),level=num(q.level) or 0,zone=zone or "Other",
                    objs=objs,ready=ready,failed=(q.isComplete==-1),group=num(q.suggestedGroup) or 0,
                    step=id and step[id] or false,here=(zone==here)}
            end
        end
    end
    return list
end
local function filtered(list,filter)
    if filter=="all" then return list end
    local out={}
    for _,q in ipairs(list) do
        if (filter=="here" and q.here) or (filter=="ready" and q.ready) or (filter=="step" and q.step) then out[#out+1]=q end
    end
    return out
end

---------------------------------------------------------------------------
-- The selected quest: rewards and actions (the game's API works on its
-- selected quest, set first)
---------------------------------------------------------------------------
local function selectQuest(q)
    if QL and QL.SetSelectedQuest and q.id then pcall(QL.SetSelectedQuest,q.id)
    elseif SelectQuestLogEntry then pcall(SelectQuestLogEntry,q.index) end
end
local function call(fn,...)
    if type(fn)~="function" then return end
    local r={pcall(fn,...)}
    if r[1] then return unpack(r,2,table.maxn(r)) end
end
local function rewards(q)
    selectQuest(q)
    local out={choices={},fixed={}}
    out.xp=num(call(GetQuestLogRewardXP,q.id)) or num(call(GetQuestLogRewardXP))
    out.money=num(call(GetQuestLogRewardMoney,q.id)) or num(call(GetQuestLogRewardMoney))
    local nc=num(call(GetNumQuestLogChoices,q.id,true)) or num(call(GetNumQuestLogChoices)) or 0
    for i=1,math.min(nc,6) do
        local name,icon,count=call(GetQuestLogChoiceInfo,i)
        out.choices[#out.choices+1]={name=txt(name),icon=icon,count=num(count),link=call(GetQuestLogItemLink,"choice",i)}
    end
    local nr=num(call(GetNumQuestLogRewards,q.id)) or num(call(GetNumQuestLogRewards)) or 0
    for i=1,math.min(nr,6) do
        local name,icon,count=call(GetQuestLogRewardInfo,i)
        out.fixed[#out.fixed+1]={name=txt(name),icon=icon,count=num(count),link=call(GetQuestLogItemLink,"reward",i)}
    end
    -- the choice that scores best for your spec (Forever Leveling BiS, via
    -- the gear check the Bags use)
    local best,bestGain
    for _,r in ipairs(out.choices) do
        if r.link and C.gearScore then
            local up,gain=C.gearScore(r.link,true)
            r.gain=gain
            if gain and (not bestGain or gain>bestGain) then best,bestGain=r,gain end
        end
    end
    if best and bestGain and bestGain>0 then best.best=true end
    return out
end
local money=C.money
local function watched(q)
    if QL and QL.GetQuestWatchType and q.id then return call(QL.GetQuestWatchType,q.id)~=nil end
    if IsQuestWatched then return call(IsQuestWatched,q.index) and true or false end
    return false
end
local function toggleWatch(q)
    if watched(q) then
        if QL and QL.RemoveQuestWatch and q.id then call(QL.RemoveQuestWatch,q.id) else call(RemoveQuestWatch,q.index) end
    else
        if QL and QL.AddQuestWatch and q.id then call(QL.AddQuestWatch,q.id) else call(AddQuestWatch,q.index) end
    end
end
local function share(q)
    selectQuest(q)
    if QL and QL.IsPushableQuest and q.id and not call(QL.IsPushableQuest,q.id) then return false end
    call(QuestLogPushQuest)
    return true
end
local function abandon(q)
    selectQuest(q)
    if QL and QL.SetAbandonQuest then call(QL.SetAbandonQuest) else call(SetAbandonQuest) end
    if QL and QL.AbandonQuest then call(QL.AbandonQuest) else call(AbandonQuest) end
end

---------------------------------------------------------------------------
-- Building blocks
---------------------------------------------------------------------------
local function label(parent,size,color,w)
    local f=C.label(parent,size,color)
    if w then f:SetWidth(w) end
    f:SetJustifyH("LEFT")
    if f.SetWordWrap then f:SetWordWrap(false) end
    return f
end
local function bar(parent)
    local b=CreateFrame("StatusBar",nil,parent)
    b:SetStatusBarTexture("Interface/Buttons/WHITE8X8")
    b:SetStatusBarColor(.31,.68,.42,1); b:SetMinMaxValues(0,1)
    C.fill(b,.15,.19,.23)
    return b
end
local function badge(parent)
    local f=CreateFrame("Frame",nil,parent)
    f:SetSize(54,14)
    f.bg=C.fill(f,.16,.23,.35)
    f.text=C.label(f,10,{.61,.77,1}); f.text:SetPoint("CENTER")
    f:Hide()
    return f
end
local function setBadge(b,text,bg,fg)
    if not text then b:Hide() return end
    b.text:SetText(text); b.text:SetTextColor(unpack(fg)); b.bg:SetColorTexture(bg[1],bg[2],bg[3],1)
    b:SetWidth(math.max(40,b.text:GetStringWidth()+12)); b:Show()
end

---------------------------------------------------------------------------
-- Quests on a timer: the time left, for this page, Home, Guide and the
-- toasts. C.onQuestTimers(fn): fn(list) twice a second while there is one,
-- and once with an empty list when the last is gone; soonest first,
-- { id, left (seconds) }.
---------------------------------------------------------------------------
local endsAt,warned,timerList={},{},{}
local listeners={}
function C.onQuestTimers(fn) listeners[#listeners+1]=fn end
function C.questTimeLeft(id)
    for _,t in ipairs(timerList) do if t.id==id then return t.left end end
end
-- "12:34", "1:02:03", with its colour: calm, orange under 5 min, red under 1
function C.questClock(left)
    local s=math.max(0,math.ceil(left))
    local h,m=math.floor(s/3600),math.floor(s/60)%60
    local text=h>0 and ("%d:%02d:%02d"):format(h,m,s%60) or ("%d:%02d"):format(m,s%60)
    if s<60 then return text,1,.36,.32 elseif s<300 then return text,1,.65,.2 end
    return text,.62,.86,.98
end
local function readTimers()
    local now=GetTime()
    local ok,got=pcall(QL and QL.GetQuestTimers or function() end)
    if ok and C.readable(got) and type(got)=="table" then
        local seen={}
        for _,t in ipairs(got) do
            local id,left=num(t.questID),num(t.questTimer)
            if id then
                seen[id]=true
                -- (whole seconds from the game: ours runs on between them)
                if left and (not endsAt[id] or math.abs(endsAt[id]-now-left)>1.2) then endsAt[id]=now+left end
            end
        end
        for id in pairs(endsAt) do if not seen[id] then endsAt[id]=nil; warned[id]=nil end end
    end
    local list={}
    for id,at in pairs(endsAt) do
        if at>now then list[#list+1]={id=id,left=at-now} end
    end
    table.sort(list,function(a,b) if a.left~=b.left then return a.left<b.left end return a.id<b.id end)
    return list
end
local function warnTimers(list)
    for _,t in ipairs(list) do
        local stage=t.left<=60 and 2 or t.left<=300 and 1 or 0
        -- (one that starts below a mark isn't warned about at that mark)
        if warned[t.id] and stage>warned[t.id] and C.toastOn and C.toastOn("timer") and C.toast then
            local title=QL.GetTitleForQuestID and call(QL.GetTitleForQuestID,t.id)
            local _,r,g,b=C.questClock(stage==2 and 59 or 299)
            C.toast((stage==2 and "1 minute" or "5 minutes").." left: "..txt(title,"timed quest"),"Interface/Icons/INV_Misc_PocketWatch_01",r,g,b,{key="timer:"..t.id,secs=8})
        end
        warned[t.id]=math.max(stage,warned[t.id] or 0)
    end
end
local timerWait,hadTimers=0,false
local timerFrame=CreateFrame("Frame")
timerFrame:SetScript("OnUpdate",function(_,dt)
    timerWait=timerWait-dt
    if timerWait>0 then return end
    timerWait=.5
    timerList=readTimers()
    if #timerList==0 and not hadTimers then return end
    hadTimers=#timerList>0
    warnTimers(timerList)
    for _,fn in ipairs(listeners) do pcall(fn,timerList) end
end)
-- a label for the soonest one; its colour is the hurry
function C.questTimerLabel(l)
    l:SetText("")
    C.onQuestTimers(function(list)
        if not list[1] then l:SetText("") return end
        local text,r,g,b=C.questClock(list[1].left)
        l:SetText(text); l:SetTextColor(r,g,b)
    end)
end

---------------------------------------------------------------------------
-- Panel
---------------------------------------------------------------------------
local FILTERS={{"all","All"},{"here","This zone"},{"ready","Ready"},{"step","Polestar step"}}
function quests:build(frame)
    self.pills={}
    local x=0
    for _,f in ipairs(FILTERS) do
        local b,bg,lab=C.button(frame,f[2],f[1]=="step" and 96 or 74,24,function() self.filter=f[1]; self.offset=0; C.refresh() end)
        b:SetPoint("TOPLEFT",x,0); x=x+(f[1]=="step" and 100 or 78)
        lab:SetFont(STANDARD_TEXT_FONT,12,"")
        self.pills[f[1]]={bg=bg,label=lab,title=f[2]}
    end
    self.prev=C.button(frame,"Prev",50,24,function() self.offset=math.max(0,self.offset-(self.lastCount or 6)); C.refresh() end)
    self.prev:SetPoint("TOPRIGHT",-56,0)
    self.next=C.button(frame,"Next",50,24,function() self.offset=self.offset+(self.lastCount or 6); C.refresh() end)
    self.next:SetPoint("TOPRIGHT",0,0)
    -- list rows (zone headings use a row too)
    self.list=CreateFrame("Frame",nil,frame)
    self.list:SetPoint("TOPLEFT",0,-30); self.list:SetSize(LISTW,LISTH)
    self.rows={}
    for i=1,10 do
        local r=CreateFrame("Button",nil,self.list)
        r:SetSize(LISTW,42)
        r.bg=C.fill(r,.08,.11,.14)
        r:RegisterForClicks("AnyUp")
        r.title=label(r,13,{.9,.93,.96},LISTW-80); r.title:SetPoint("TOPLEFT",8,-5)
        r.sub=label(r,11,{.62,.69,.75},LISTW-16); r.sub:SetPoint("TOPLEFT",8,-22)
        r.bar=bar(r); r.bar:SetPoint("BOTTOMLEFT",8,4); r.bar:SetPoint("BOTTOMRIGHT",-8,4); r.bar:SetHeight(3)
        r.badge=badge(r); r.badge:SetPoint("TOPRIGHT",-6,-5)
        r.zone=label(r,12,{.85,.71,.35},LISTW-8); r.zone:SetPoint("BOTTOMLEFT",2,3)
        local index=i
        r:SetScript("OnClick",function()
            -- (a drag that scrolled the list isn't a tap)
            if self.dragMoved then self.dragMoved=false return end
            local q=self.shown and self.shown[index]
            if q then self.sel=q.id or q.index; self.confirm=nil; C.refresh() end
        end)
        r:HookScript("OnMouseDown",function() self:dragStart() end)
        self.rows[i]=r
    end
    -- touch: drag the list up / down; mouse wheel too
    self.list:EnableMouse(true)
    self.list:SetScript("OnMouseDown",function() self:dragStart() end)
    if self.list.EnableMouseWheel then self.list:EnableMouseWheel(true) end
    self.list:SetScript("OnMouseWheel",function(_,delta) self:scroll(-delta) end)
    self.list:SetScript("OnUpdate",function() self:dragUpdate() end)
    -- detail panel
    local d=CreateFrame("Frame",nil,frame)
    d:SetPoint("TOPLEFT",DETX,-30); d:SetSize(DETW,LISTH)
    C.fill(d,.07,.1,.125)
    self.det=d
    self.dTitle=label(d,14,{.94,.96,.98},DETW-16); self.dTitle:SetPoint("TOPLEFT",8,-8)
    if self.dTitle.SetWordWrap then self.dTitle:SetWordWrap(true) end
    if self.dTitle.SetMaxLines then self.dTitle:SetMaxLines(2) end
    self.dSub=label(d,11,{.62,.69,.75},DETW-16); self.dSub:SetPoint("TOPLEFT",self.dTitle,"BOTTOMLEFT",0,-3)
    self.dObjs={}
    -- what to do, in the quest's own words (its short objective line)
    self.dGoal=label(d,12,{.93,.86,.62},DETW-16)
    if self.dGoal.SetWordWrap then self.dGoal:SetWordWrap(true) end
    if self.dGoal.SetMaxLines then self.dGoal:SetMaxLines(3) end
    for i=1,5 do
        local l=label(d,12,{.86,.9,.93},DETW-70); local rgt=label(d,12,{.86,.9,.93},60)
        rgt:SetJustifyH("RIGHT")
        -- (long objectives wrap onto a second line)
        if l.SetWordWrap then l:SetWordWrap(true) end
        if l.SetMaxLines then l:SetMaxLines(2) end
        self.dObjs[i]={l,rgt}
    end
    -- the quest's story text, in the room left above the buttons
    self.dStory=label(d,11,{.66,.71,.76},DETW-16)
    if self.dStory.SetWordWrap then self.dStory:SetWordWrap(true) end
    self.dStory:SetJustifyV("TOP")
    self.dRewardHead=label(d,11,{.62,.69,.75},DETW-16)
    self.dRewards={}
    for i=1,6 do
        local b=CreateFrame("Button",nil,d)
        b:SetSize(32,32)
        b.bg=C.fill(b,.15,.19,.23)
        b.icon=b:CreateTexture(nil,"ARTWORK"); b.icon:SetPoint("TOPLEFT",1,-1); b.icon:SetPoint("BOTTOMRIGHT",-1,1)
        b.icon:SetTexCoord(.08,.92,.08,.92)
        b.mark=C.label(b,14,{.3,.88,.48}); b.mark:SetPoint("TOPLEFT",1,2); b.mark:SetText("+")
        b.count=C.label(b,10,{.95,.95,.95}); b.count:SetPoint("BOTTOMRIGHT",-1,1)
        b:SetScript("OnEnter",function(btn)
            if btn.link and GameTooltip then GameTooltip:SetOwner(btn,"ANCHOR_RIGHT"); pcall(GameTooltip.SetHyperlink,GameTooltip,btn.link); GameTooltip:Show() end
        end)
        b:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
        b:Hide()
        self.dRewards[i]=b
    end
    self.dScore=label(d,11,{.3,.88,.48},DETW-16)
    -- actions
    local function act(text,x,y,fn,r,g,b)
        local btn,bg,lab=C.button(d,text,(DETW-22)/2,28,fn)
        btn:SetPoint("BOTTOMLEFT",x,y)
        lab:SetFont(STANDARD_TEXT_FONT,12,"")
        if r then bg:SetColorTexture(r,g,b,1) end
        return btn,bg,lab
    end
    local half=(DETW-22)/2
    self.mapBtn=act("Show on map",8,42,function() self:showMap() end)
    self.trackBtn,_,self.trackLabel=act("Track",14+half,42,function() self:track() end)
    self.shareBtn=act("Share",8,8,function() self:share() end)
    self.dropBtn,self.dropBg,self.dropLabel=act("Abandon",14+half,8,function() self:abandon() end,.23,.12,.13)
    self.status=label(d,11,{.75,.8,.84},DETW-16); self.status:SetPoint("BOTTOMLEFT",8,74)
    self:buildMap(frame)
end
-- zone name (as the log heads its quests) -> zone map id
local zoneIds
local function zoneId(name)
    if not zoneIds then
        zoneIds={}
        local zoneType=(Enum and Enum.UIMapType and Enum.UIMapType.Zone) or 3
        for _,cont in ipairs({1414,1415,1945,113,1455}) do
            local ok,kids=pcall(C_Map.GetMapChildrenInfo,cont,zoneType,true)
            for _,k in ipairs(ok and kids or {}) do
                if k.name and not zoneIds[k.name] then zoneIds[k.name]=k.mapID end
            end
        end
    end
    return zoneIds[name]
end
-- where the game's map marks the quest (its objective or turn-in) on a map
local function questSpot(questID,map)
    if not (questID and map) then return end
    if QL and QL.GetQuestsOnMap then
        local ok,list=pcall(QL.GetQuestsOnMap,map)
        for _,p in ipairs(ok and list or {}) do
            if p.questID==questID and C.number(p.x) and C.number(p.y) then return p.x*100,p.y*100 end
        end
    end
end
-- Who takes a quest and where, from Polestar's quest data (at run time):
-- map, x, y, name. Of several places, one on the map you're on.
local function turnIn(id)
    local P=rawget(_G,"Polestar")
    local db=type(P)=="table" and P.QuestDB
    if not (id and type(db)=="table" and db.GetQuest and db.GetNpc and db.GetObject) then return end
    local ok,map,x,y,name=pcall(function()
        local quest=db.GetQuest(id)
        local finish=quest and quest.finish
        if not finish then return end
        local here=C.playerMap and C.playerMap()
        local best,who
        local function look(taker)
            for _,s in ipairs(taker and taker.spawns or {}) do
                if s.map and s.x and s.y and (not best or (s.map==here and best.map~=here)) then best,who=s,taker.name end
            end
        end
        for _,npc in ipairs(finish.npc or {}) do look(db.GetNpc(npc)) end
        for _,object in ipairs(finish.object or {}) do look(db.GetObject(object)) end
        if not best then return end
        local bx,by=best.x,best.y
        if best.f=="e" then
            -- (measured on Classic Era's map of the zone)
            local c,wx,wy=P.Compat.MapToWorld(best.map,bx,by,"e")
            local _,pos=C_Map.GetMapPosFromWorldPos(c,CreateVector2D(wx,wy),best.map)
            local u,v=pos:GetXY()
            bx,by=u*100,v*100
        end
        return best.map,bx,by,who
    end)
    if ok and map then return map,x,y,C.text(name) end
end
local function findPlace(q)
    if q.ready then
        local map,x,y,name=turnIn(q.id)
        if map then return map,x,y,name end
    end
    local map=zoneId(q.zone)
    local x,y=questSpot(q.id,map)
    if x then return map,x,y end
    -- (not marked in its log zone: maybe on the one you're in, or any other)
    local here=C.playerMap and C.playerMap()
    x,y=questSpot(q.id,here)
    if x then return here,x,y end
    for _,other in pairs(zoneIds or {}) do
        x,y=questSpot(q.id,other)
        if x then return other,x,y end
    end
    return map
end
-- Where a quest is: a map, its place there if known, and who takes it if it's
-- ready. Kept for a few seconds, as the last resort asks for every zone.
local placeKey,placeAt,place
local function questPlace(q)
    local key=table.concat({tostring(q.id),tostring(q.ready),tostring(q.zone),tostring(C.playerMap and C.playerMap())},":")
    local now=GetTime()
    if key~=placeKey or now-placeAt>5 then
        placeKey,placeAt,place=key,now,{findPlace(q)}
    end
    return place[1],place[2],place[3],place[4]
end
local function zoneName(map,fallback)
    local info=map and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(map)
    return C.text(info and info.name,fallback)
end
-- Wide: the selected quest's place, in the room right of the details.
function quests:buildMap(frame)
    local extra=C.pageExtra()
    if extra==0 or not C.newPlaceMap then return end
    local box=CreateFrame("Frame",nil,frame)
    local h=C.PAGE_H-30
    box:SetPoint("TOPLEFT",584,-30); box:SetSize(extra-8,h)
    C.fill(box,.07,.1,.125)
    self.noMap=C.label(box,13,{.62,.69,.75}); self.noMap:SetPoint("CENTER"); self.noMap:SetWidth(extra-40)
    self.place=C.newPlaceMap(box,extra-8,h)
end
function quests:syncMap()
    if not self.place then return end
    local q=self:current()
    local shown=false
    if q then
        local map,x,y,who=questPlace(q)
        shown=self.place:show(map,x,y,q.title,q.step)
        local zone=zoneName(map,q.zone)
        if not shown then
        elseif not x then self.place:say(q.title.."\nSomewhere in "..zone)
        elseif q.ready then self.place:say("Turn in"..(who and who~="" and " to "..who or "").."\n"..zone)
        else self.place:say(q.title.."\n"..zone) end
    else self.place:show() end
    self.noMap:SetText(shown and "" or q and "No map for "..q.zone or "")
end
function quests:live(dt) if self.place then self.place:live(dt) end end
local STEP=46   -- one row's worth of finger movement
function quests:scroll(n)
    local max=math.max(0,(self.listCount or 0)-1)
    local new=math.max(0,math.min(max,self.offset+n))
    if new~=self.offset then self.offset=new; C.refresh() return true end
end
local function cursorY(f)
    local _,y=GetCursorPosition()
    return (y or 0)/((f:GetEffectiveScale()) or 1)
end
function quests:dragStart()
    self.dragY=cursorY(self.list)
    self.dragOffset=self.offset
    self.dragMoved=false
end
function quests:dragUpdate()
    if not self.dragY then return end
    if not IsMouseButtonDown("LeftButton") then self.dragY=nil return end
    -- finger up: the list moves up, later quests come into view
    local dy=cursorY(self.list)-self.dragY
    if math.abs(dy)<12 and not self.dragMoved then return end
    local steps=dy>0 and math.floor(dy/STEP+.5) or -math.floor(-dy/STEP+.5)
    local max=math.max(0,(self.listCount or 0)-1)
    local want=math.max(0,math.min(max,(self.dragOffset or 0)+steps))
    self.dragMoved=true
    if want~=self.offset then self.offset=want; C.refresh() end
end
function quests:current()
    for _,q in ipairs(self.all or {}) do if (q.id or q.index)==self.sel then return q end end
end
function quests:say(msg) self.message=msg; C.refresh() end
function quests:showMap()
    local q=self:current(); if not q then return end
    selectQuest(q)
    local map,x,y=questPlace(q)
    if not map then
        if C.selectPage then pcall(C.selectPage,"map") end
        return self:say("No map for "..q.zone..".")
    end
    if C.showOnMap then C.showOnMap(map,x or 50,y or 50,q.title..(x and "" or " (zone)")) end
end
function quests:track()
    local q=self:current(); if not q then return end
    toggleWatch(q)
    self:say(watched(q) and "Tracking." or "No longer tracked.")
end
function quests:share()
    local q=self:current(); if not q then return end
    if not (IsInGroup and IsInGroup()) then return self:say("Not in a group.") end
    self:say(share(q) and "Shared with your group." or "This quest can't be shared.")
end
function quests:abandon()
    local q=self:current(); if not q then return end
    if combat() then return self:say("Not in combat.") end
    -- (a second tap to confirm, on our own button: no game popup)
    if self.confirm~=(q.id or q.index) then
        self.confirm=q.id or q.index
        return self:say("Tap Abandon again to drop it.")
    end
    self.confirm=nil
    abandon(q)
    self.sel=nil
    self:say("Abandoned "..q.title..".")
end
-- (a quest on a timer shows its time, ready or not: it still has to be
-- handed in before it runs out)
function quests:rowBadge(r,q)
    local left=q.id and not q.failed and C.questTimeLeft(q.id)
    if left then
        local text,cr,cg,cb=C.questClock(left)
        setBadge(r.badge,(q.ready and "Ready " or "")..text,{.13,.15,.18},{cr,cg,cb})
    elseif q.ready then setBadge(r.badge,"Ready",{.2,.32,.16},{.72,.94,.63})
    elseif q.failed then setBadge(r.badge,"Failed",{.35,.13,.13},{1,.6,.6})
    elseif q.step then setBadge(r.badge,"Polestar",{.16,.23,.35},{.61,.77,1})
    else setBadge(r.badge,nil) end
end
C.onQuestTimers(function()
    if not (quests.list and quests.list:IsVisible()) then return end
    for i,q in pairs(quests.shown or {}) do quests:rowBadge(quests.rows[i],q) end
end)
function quests:refresh()
    local all=readLog()
    self.all=all
    -- pills with counts
    local counts={all=#all,here=0,ready=0,step=0}
    for _,q in ipairs(all) do
        if q.here then counts.here=counts.here+1 end
        if q.ready then counts.ready=counts.ready+1 end
        if q.step then counts.step=counts.step+1 end
    end
    for k,p in pairs(self.pills) do
        p.label:SetText(p.title.." "..counts[k])
        if k==self.filter then p.bg:SetColorTexture(.13,.27,.35,1) else p.bg:SetColorTexture(.105,.13,.16,1) end
    end
    local list=filtered(all,self.filter)
    self.listCount=#list
    if self.offset>=#list then self.offset=math.max(0,#list-1) end
    if not self:current() then
        -- the Polestar step's quest first, else the first one
        self.sel=nil
        for _,q in ipairs(list) do if q.step then self.sel=q.id or q.index break end end
        if not self.sel and list[1] then self.sel=list[1].id or list[1].index end
    end
    -- lay out: a zone heading before each new zone, as many as fit
    self.shown={}
    local y,ri,lastZone,count=0,0,nil,0
    for i=self.offset+1,#list do
        local q=list[i]
        local needZone=q.zone~=lastZone
        local h=42+(needZone and 18 or 0)
        if y+h>LISTH or ri>=#self.rows then break end
        ri=ri+1
        local r=self.rows[ri]
        r:ClearAllPoints(); r:SetPoint("TOPLEFT",0,-(y+(needZone and 18 or 0)))
        r.zone:ClearAllPoints(); r.zone:SetPoint("BOTTOMLEFT",r,"TOPLEFT",2,3)
        r.zone:SetText(needZone and q.zone or ""); r.zone:SetShown(needZone)
        lastZone=q.zone
        local cr,cg,cb=difficulty(q.level)
        r.title:SetText(string.format("|cff%02x%02x%02x[%d]|r %s",cr*255,cg*255,cb*255,q.level,q.title))
        local parts={}
        for _,o in ipairs(q.objs) do
            parts[#parts+1]=(o.need and o.need>0) and ((o.text:gsub("^%s*%d+%s*/%s*%d+%s*",""):gsub(":%s*%d+%s*/%s*%d+$","")).." "..(o.have or 0).."/"..o.need) or o.text
        end
        if q.ready then parts={"Ready to turn in"} end
        if q.group>1 then parts[#parts+1]="group "..q.group end
        r.sub:SetText(#parts>0 and table.concat(parts," · ") or "")
        local p=progress(q.objs)
        r.bar:SetShown(p~=nil and not q.ready)
        if p then r.bar:SetValue(p) end
        self:rowBadge(r,q)
        local selected=(q.id or q.index)==self.sel
        r.bg:SetColorTexture(selected and .12 or .08,selected and .21 or .11,selected and .27 or .14,1)
        r:Show()
        self.shown[ri]=q
        y=y+h+4; count=count+1
    end
    for i=ri+1,#self.rows do self.rows[i]:Hide() end
    self.lastCount=math.max(1,count)
    self.prev:SetShown(self.offset>0)
    self.next:SetShown(self.offset+count<#list)
    self:detail()
    self:syncMap()
end
function quests:detail()
    local q=self:current()
    local d=self.det
    if not q then
        self.dTitle:SetText(#(self.all or {})==0 and "Your quest log is empty" or "Tap a quest")
        self.dSub:SetText("")
        for _,o in ipairs(self.dObjs) do o[1]:Hide(); o[2]:Hide() end
        for _,b in ipairs(self.dRewards) do b:Hide() end
        self.dRewardHead:Hide(); self.dScore:Hide(); self.dGoal:Hide(); self.dStory:Hide()
        self.status:SetText(self.message or "")
        return
    end
    self.dTitle:SetText(q.title)
    local rw=rewards(q)
    local sub={"Level "..q.level,q.zone}
    if rw.xp and rw.xp>0 then sub[#sub+1]=rw.xp.." XP" end
    if rw.money and rw.money>0 then sub[#sub+1]=money(rw.money) end
    self.dSub:SetText(table.concat(sub," · "))
    -- the quest's texts (story, then what to do), from the game
    selectQuest(q)
    local story,goal=call(GetQuestLogQuestText,q.index)
    if not story and not goal then story,goal=call(GetQuestLogQuestText) end
    story,goal=txt(story),txt(goal)
    local anchor=self.dSub
    self.dGoal:ClearAllPoints(); self.dGoal:SetPoint("TOPLEFT",anchor,"BOTTOMLEFT",0,-6)
    self.dGoal:SetText(goal); self.dGoal:SetShown(goal~="")
    if goal~="" then anchor=self.dGoal end
    -- objectives
    for i,o in ipairs(self.dObjs) do
        local ob=q.objs[i]
        if ob then
            local name=ob.text:gsub(":%s*%d+%s*/%s*%d+$",""):gsub("^%s*%d+%s*/%s*%d+%s*","")
            local col=ob.done and {.45,.85,.5} or {.86,.9,.93}
            o[1]:SetTextColor(unpack(col)); o[2]:SetTextColor(unpack(col))
            o[1]:SetText(name)
            o[2]:SetText((ob.need and ob.need>0) and ((ob.have or 0).." / "..ob.need) or (ob.done and "done" or ""))
            o[1]:ClearAllPoints(); o[1]:SetPoint("TOPLEFT",anchor,"BOTTOMLEFT",0,i==1 and -8 or -3)
            o[2]:ClearAllPoints(); o[2]:SetPoint("TOPRIGHT",d,"TOPRIGHT",-8,0); o[2]:SetPoint("TOP",o[1],"TOP",0,0)
            o[1]:Show(); o[2]:Show()
            anchor=o[1]
        else o[1]:Hide(); o[2]:Hide() end
    end
    if q.ready and #q.objs==0 then
        local o=self.dObjs[1]
        o[1]:SetText("Ready to turn in"); o[1]:SetTextColor(.45,.85,.5); o[2]:SetText("")
        o[1]:ClearAllPoints(); o[1]:SetPoint("TOPLEFT",anchor,"BOTTOMLEFT",0,-8); o[1]:Show()
        anchor=o[1]
    end
    -- rewards: the choices if there are any, else the fixed ones
    local items=#rw.choices>0 and rw.choices or rw.fixed
    self.dRewardHead:SetText(#rw.choices>0 and "Choose a reward" or (#items>0 and "You will receive" or ""))
    self.dRewardHead:ClearAllPoints(); self.dRewardHead:SetPoint("TOPLEFT",anchor,"BOTTOMLEFT",0,-10)
    self.dRewardHead:SetShown(#items>0)
    local bestText
    for i,b in ipairs(self.dRewards) do
        local it=items[i]
        if it then
            b:ClearAllPoints(); b:SetPoint("TOPLEFT",self.dRewardHead,"BOTTOMLEFT",(i-1)*36,-4)
            b.icon:SetTexture(it.icon); b.link=it.link
            b.count:SetText((it.count or 0)>1 and it.count or "")
            b.mark:SetShown(it.best and true or false)
            if it.best then bestText="Best: "..it.name..(C.gearPointsText and it.gain and (" "..C.gearPointsText(it.gain)) or "") end
            b:Show()
        else b:Hide() end
    end
    self.dScore:ClearAllPoints(); self.dScore:SetPoint("TOPLEFT",self.dRewardHead,"BOTTOMLEFT",0,-40)
    self.dScore:SetText(bestText or ""); self.dScore:SetShown(bestText~=nil)
    -- story text: whatever fits between the last line and the buttons
    local below=(bestText and self.dScore) or (#items>0 and self.dRewards[1]) or anchor
    -- (every line above starts at the panel's left edge + 8, so the story
    -- hangs from the last one's bottom-left)
    self.dStory:ClearAllPoints()
    self.dStory:SetPoint("TOPLEFT",below,"BOTTOMLEFT",0,-8)
    self.dStory:SetWidth(DETW-16)
    local top,bottom=below:GetBottom(),d:GetBottom()
    local room=(top and bottom) and (top-8-(bottom+88)) or 78
    local lines=math.floor(room/13)
    if self.dStory.SetMaxLines then self.dStory:SetMaxLines(math.max(1,lines)) end
    if lines<1 then story="" end
    self.dStory:SetText(story); self.dStory:SetShown(story~="")
    -- actions
    self.trackLabel:SetText(watched(q) and "Untrack" or "Track")
    local confirming=self.confirm==(q.id or q.index)
    self.dropLabel:SetText(confirming and "Tap again" or "Abandon")
    self.dropBg:SetColorTexture(confirming and .45 or .23,.12,.13,1)
    self.status:SetText(self.message or "")
    self.message=nil
end
-- the log changes: redraw while the tab is up
local ev=CreateFrame("Frame")
for _,e in ipairs({"QUEST_LOG_UPDATE","QUEST_WATCH_LIST_CHANGED","QUEST_ACCEPTED","QUEST_REMOVED","QUEST_TURNED_IN"}) do pcall(ev.RegisterEvent,ev,e) end
ev:SetScript("OnEvent",function() if C.refresh then C.refresh() end end)
C.register("quests","Quests",quests)
