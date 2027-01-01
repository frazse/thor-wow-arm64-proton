-- Polestar's helpers on the second screen, through its own functions at run
-- time (nothing of Polestar is copied here):
--   Find:     the nearest class trainer, vendor, flight master... with the
--             zone and travel time; a tap points Polestar's arrow there.
--   Training: what your trainer has for you after a level-up (Polestar's
--             own level-up notice), the cost, where to train, and the
--             spells of the next few levels.
--   Guides:   the guides you have installed; a tap switches to one.
-- They have no tab of their own: the Guide tab's header opens them, and
-- Training opens by itself after a level-up (out of combat).
-- Polestar keeps only a few functions stable between versions and these
-- aren't among them, so each one is looked up when used: anything missing
-- hides its button instead of failing.
local _,C=...
local function PS() return _G.Polestar end
local function call(fn,...)
    if type(fn)~="function" then return end
    local r={pcall(fn,...)}
    if r[1] then return unpack(r,2,table.maxn(r)) end
end
local function txt(v,f) return C.text(v,f) end
local function zoneName(map)
    local info=map and C_Map and C_Map.GetMapInfo and call(C_Map.GetMapInfo,map)
    return info and txt(info.name) or nil
end
local function travel(seconds)
    local s=C.number(seconds)
    if not s then return nil end
    local g=PS() and PS().GoTo
    local t=g and call(g.FormatTime,s)
    if t then return txt(t) end
    s=math.floor(s+.5)
    if s>=3600 then return string.format("%dh %02dm",math.floor(s/3600),math.floor(s/60)%60) end
    if s>=60 then return string.format("%dm",math.floor(s/60)) end
    return s.."s"
end
local function spellIcon(id) return (C_Spell and C_Spell.GetSpellTexture and call(C_Spell.GetSpellTexture,id)) or (GetSpellTexture and call(GetSpellTexture,id)) end
local function spellName(id) return (C_Spell and C_Spell.GetSpellName and call(C_Spell.GetSpellName,id)) or (GetSpellInfo and (call(GetSpellInfo,id))) end
-- back to where you were
local backTo
local function open(id)
    local cur=C.currentPage and C.currentPage()
    if cur~="find" and cur~="training" and cur~="guides" then backTo=cur end
    if C.selectPage then C.selectPage(id,true) end
end
local function goBack()
    if C.selectPage then C.selectPage(backTo or "guide",true) end
end
-- point Polestar's arrow at a place
local function goTo(place)
    local g=PS() and PS().GoTo
    if g and g.Go and call(g.Go,place) then return true end
    return false
end

---------------------------------------------------------------------------
-- Find
---------------------------------------------------------------------------
local KINDS={
    {"class trainer","Class trainer","Interface\\Icons\\INV_Misc_Book_09"},
    {"vendor","Vendor","Interface\\Icons\\INV_Misc_Bag_10"},
    {"repair","Repair","Interface\\Icons\\Trade_BlackSmithing"},
    {"flight master","Flight master","Interface\\Icons\\Ability_Mount_Gryphon_01"},
    {"innkeeper","Innkeeper","Interface\\Icons\\INV_Misc_Rune_01"},
    {"mailbox","Mailbox","Interface\\Icons\\INV_Letter_15"},
    {"bank","Bank","Interface\\Icons\\INV_Misc_Coin_02"},
    {"food","Food & drink","Interface\\Icons\\INV_Misc_Food_15"},
    {"trainer","Profession trainer","Interface\\Icons\\Trade_Engineering"},
    {"weapon master","Weapon master","Interface\\Icons\\INV_Sword_04"},
}
-- What a profession trainer teaches: { name, icon } for each, from the
-- skill lines Polestar lists for them ("trainer:<skill line>").
local LINES={
    [171]={"Alchemy","Trade_Alchemy"},[164]={"Blacksmithing","Trade_BlackSmithing"},[333]={"Enchanting","Trade_Engraving"},
    [202]={"Engineering","Trade_Engineering"},[182]={"Herbalism","Spell_Nature_NatureTouchGrow"},[165]={"Leatherworking","INV_Misc_ArmorKit_17"},
    [186]={"Mining","Trade_Mining"},[393]={"Skinning","INV_Misc_Pelt_Wolf_01"},[197]={"Tailoring","Trade_Tailoring"},
    [185]={"Cooking","INV_Misc_Food_15"},[129]={"First Aid","Spell_Holy_SealOfSacrifice"},[356]={"Fishing","Trade_Fishing"},
}
local function teaches(p)
    local X=PS() and PS().Codex
    local npc=X and p.kind=="npc" and p.id and call(X.Npc,p.id)
    local out={}
    for _,role in ipairs(type(npc)=="table" and type(npc.roles)=="table" and npc.roles or {}) do
        local line=type(role)=="string" and tonumber(role:match("^trainer:(%d+)$"))
        if line then
            local own=LINES[line]
            local name=txt(call(C_TradeSkillUI and C_TradeSkillUI.GetTradeSkillDisplayName,line))
            if name=="" then name=own and own[1] or "" end
            if name~="" then out[#out+1]={name,own and "Interface\\Icons\\"..own[2] or nil} end
        end
    end
    return out
end
local find={}
local ROWS=6
function find:build(frame)
    self.kind=nil; self.results={}; self.offset=0
    self.kindBtns={}
    for i,k in ipairs(KINDS) do
        local col,row=(i-1)%2,math.floor((i-1)/2)
        local b,bg,l=C.button(frame,k[2],112,34,function()
            self.kind=k; self.offset=0; self:search()
            C.refresh()
        end)
        b:SetPoint("TOPLEFT",col*116,-row*38)
        l:SetFont(STANDARD_TEXT_FONT,12,"")
        self.kindBtns[i]=bg
    end
    local back=C.button(frame,"< Back",112,30,goBack)
    back:SetPoint("TOPLEFT",0,-5*38-4)
    self.rows={}
    for i=1,ROWS do
        local r=CreateFrame("Button",nil,frame)
        r:SetSize(338+C.pageExtra(),46); r:SetPoint("TOPLEFT",238,-(i-1)*50)
        r:RegisterForClicks("AnyUp")
        r.bg=C.fill(r,.08,.11,.14)
        r.icon=r:CreateTexture(nil,"ARTWORK"); r.icon:SetSize(34,34); r.icon:SetPoint("LEFT",6,0)
        r.icon:SetTexCoord(.08,.92,.08,.92)
        r.name=C.label(r,13,{.92,.95,.98}); r.name:SetPoint("TOPLEFT",48,-6); r.name:SetWidth(210+C.pageExtra()); r.name:SetJustifyH("LEFT")
        if r.name.SetWordWrap then r.name:SetWordWrap(false) end
        r.sub=C.label(r,11,{.62,.69,.75}); r.sub:SetPoint("TOPLEFT",48,-25); r.sub:SetWidth(210+C.pageExtra()); r.sub:SetJustifyH("LEFT")
        if r.sub.SetWordWrap then r.sub:SetWordWrap(false) end
        r.time=C.label(r,13,{.6,.87,.61}); r.time:SetPoint("RIGHT",-8,0); r.time:SetJustifyH("RIGHT")
        local index=i
        r:SetScript("OnClick",function()
            local p=self.results[self.offset+index]
            if not p then return end
            if goTo(p) then self.msg="Arrow set: "..txt(p.label or p.name,"there") else self.msg="Polestar couldn't set the arrow there." end
            C.refresh()
        end)
        self.rows[i]=r
    end
    self.prev=C.button(frame,"Prev",80,26,function() self.offset=math.max(0,self.offset-ROWS); C.refresh() end)
    self.prev:SetPoint("TOPLEFT",238,-ROWS*50-2)
    self.next=C.button(frame,"Next",80,26,function() self.offset=self.offset+ROWS; C.refresh() end)
    self.next:SetPoint("TOPLEFT",322,-ROWS*50-2)
    self.status=C.label(frame,12,{.75,.8,.84}); self.status:SetPoint("BOTTOMLEFT",2,2); self.status:SetWidth(560); self.status:SetJustifyH("LEFT")
    frame:EnableMouseWheel(true)
    frame:SetScript("OnMouseWheel",function(_,d) self.offset=math.max(0,self.offset-d*ROWS); C.refresh() end)
end
function find:search()
    self.results={}
    local g=PS() and PS().GoTo
    if not (g and g.Search and self.kind) then return end
    local list,reason=call(g.Search,self.kind[1],{limit=24})
    if type(list)=="table" then self.results=list end
    self.reason=reason and txt(reason) or nil
    self.searched=GetTime()
end
function find:refresh()
    for i,bg in ipairs(self.kindBtns) do
        local on=self.kind==KINDS[i]
        bg:SetColorTexture(on and .13 or .105,on and .27 or .13,on and .35 or .16,1)
    end
    -- (travel times change as you move: searched again every few seconds)
    if self.kind and (not self.searched or GetTime()-self.searched>5) then self:search() end
    local list=self.results or {}
    if self.offset>=#list then self.offset=math.max(0,#list-ROWS) end
    for i,r in ipairs(self.rows) do
        local p=list[self.offset+i]
        if p then
            r.icon:SetTexture(self.kind and self.kind[3] or nil)
            local title,sub=txt(p.label or p.name,"?"),{}
            local prof=self.kind and self.kind[1]=="trainer" and teaches(p) or {}
            if #prof>0 then
                -- the professions first, the trainer's name under them
                sub[1]=title
                local names={}
                for _,x in ipairs(prof) do names[#names+1]=x[1] end
                title=table.concat(names,", ")
                if prof[1][2] then r.icon:SetTexture(prof[1][2]) end
            end
            r.name:SetText(title)
            if p.sub and txt(p.sub)~="" then sub[#sub+1]=txt(p.sub) end
            local z=zoneName(p.map)
            if z then sub[#sub+1]=z end
            r.sub:SetText(table.concat(sub,"  ·  "))
            local t=travel(p.seconds)
            r.time:SetText(t and (p.via=="hearth" and ("Hearth "..t) or t) or "")
            r:Show()
        else r:Hide() end
    end
    self.prev:SetShown(self.offset>0)
    self.next:SetShown(self.offset+ROWS<#list)
    local s=self.msg
    if not s then
        if not (PS() and PS().GoTo and PS().GoTo.Search) then s="Polestar's search isn't available."
        elseif not self.kind then s="Pick what to look for. A tap on a result points Polestar's arrow there."
        elseif #list==0 then s="Nothing found"..(self.reason and (": "..self.reason) or ".")
        else s=#list.." found, nearest first. A tap points Polestar's arrow there." end
    end
    self.status:SetText(s); self.msg=nil
end
C.register("find","Find",find,true)

---------------------------------------------------------------------------
-- Training
---------------------------------------------------------------------------
local training={}
local notice        -- Polestar's last level-up notice { level, spells, cost }
local function spellsAt(level)
    local q=PS() and PS().QoL
    local s=q and q.Spells
    if not (s and s.NewAt) then return nil end
    local _,class=UnitClass("player")
    local list=call(s.NewAt,level,class)
    return type(list)=="table" and list or nil
end
local function advice()
    local e=PS() and PS().Engine
    local a=e and call(e.TrainingAdvice)
    return type(a)=="table" and a or nil
end
function training:build(frame)
    self.title=C.label(frame,16,{.9,.8,.55}); self.title:SetPoint("TOPLEFT",2,0); self.title:SetWidth(560); self.title:SetJustifyH("LEFT")
    self.where=C.label(frame,12,{.6,.87,.61}); self.where:SetPoint("TOPLEFT",2,-24); self.where:SetWidth(400); self.where:SetJustifyH("LEFT")
    if self.where.SetWordWrap then self.where:SetWordWrap(true) end
    self.showMe=C.button(frame,"Show me",110,30,function()
        local a=advice()
        local t=a and a.trainer
        if t and goTo({map=t.map,x=t.x,y=t.y,f=t.f,z=t.z,label=t.npcName or "Class trainer",kind="trainer",kindLabel="Class trainer"}) then
            self.msg="Arrow set to "..txt(t.npcName,"the class trainer").."."
        else self.msg="No trainer to point at." end
        C.refresh()
    end)
    self.showMe:SetPoint("TOPRIGHT",-118,-22)
    local back=C.button(frame,"< Back",110,30,goBack)
    back:SetPoint("TOPRIGHT",0,-22)
    -- levels: now and the next ones
    self.levels={}
    for i=1,5 do
        local b,bg,l=C.button(frame,"",104,26,function() self.level=self.levelList[i]; C.refresh() end)
        b:SetPoint("TOPLEFT",(i-1)*108,-62)
        l:SetFont(STANDARD_TEXT_FONT,12,"")
        self.levels[i]={b=b,bg=bg,l=l}
    end
    self.cells={}
    local cols=math.floor((582+C.pageExtra())/290)
    for i=1,6*cols do
        local col,row=(i-1)%cols,math.floor((i-1)/cols)
        local r=CreateFrame("Frame",nil,frame)
        r:SetSize(284,40); r:SetPoint("TOPLEFT",col*290,-96-row*44)
        r.bg=C.fill(r,.08,.11,.14)
        r.icon=r:CreateTexture(nil,"ARTWORK"); r.icon:SetSize(32,32); r.icon:SetPoint("LEFT",4,0)
        r.icon:SetTexCoord(.08,.92,.08,.92)
        r.name=C.label(r,12,{.92,.95,.98}); r.name:SetPoint("TOPLEFT",42,-4); r.name:SetWidth(170); r.name:SetJustifyH("LEFT")
        if r.name.SetWordWrap then r.name:SetWordWrap(false) end
        r.rank=C.label(r,11,{.62,.69,.75}); r.rank:SetPoint("TOPLEFT",42,-22)
        r.cost=C.label(r,11,{1,1,1}); r.cost:SetPoint("RIGHT",-6,0); r.cost:SetJustifyH("RIGHT")
        self.cells[i]=r
    end
    self.status=C.label(frame,12,{.75,.8,.84}); self.status:SetPoint("BOTTOMLEFT",2,2); self.status:SetWidth(560); self.status:SetJustifyH("LEFT")
end
function training:refresh()
    local now=C.number(UnitLevel("player")) or 1
    -- the levels shown: the notice's (or yours) and the next four with spells
    local first=notice and notice.level or now
    self.levelList={}
    local l=first
    while #self.levelList<5 and l<=first+12 do
        local s=spellsAt(l)
        if l==first or (s and #s>0) then self.levelList[#self.levelList+1]=l end
        l=l+1
    end
    if not self.level or not tContains(self.levelList,self.level) then self.level=self.levelList[1] end
    for i,b in ipairs(self.levels) do
        local lv=self.levelList[i]
        if lv then
            b.l:SetText("Level "..lv..(lv>now and "" or (lv==now and "  (now)" or "")))
            local on=lv==self.level
            b.bg:SetColorTexture(on and .13 or .105,on and .27 or .13,on and .35 or .16,1)
            b.b:Show()
        else b.b:Hide() end
    end
    local list=(notice and self.level==notice.level and notice.spells) or spellsAt(self.level) or {}
    local total=0
    for i,r in ipairs(self.cells) do
        local s=list[i]
        if s then
            local id=C.number(s.id or s[1])
            r.icon:SetTexture(id and spellIcon(id) or nil)
            r.name:SetText(txt(id and spellName(id),"Spell"))
            local rank=C.number(s.rank)
            r.rank:SetText(rank and ("Rank "..rank) or "")
            local cost=C.number(s.cost) or 0
            total=total+cost
            r.cost:SetText(cost>0 and C.money(cost) or "")
            r:Show()
        else r:Hide() end
    end
    for i=#self.cells+1,#list do total=total+(C.number(list[i].cost) or 0) end
    local money=C.number(GetMoney()) or 0
    -- (the total in gold digits; "can't afford" said in red)
    self.title:SetText(#list==0 and ("Level "..(self.level or now)..": nothing new to train")
        or string.format("Level %d: %d new spell%s, %s%s",self.level,#list,#list==1 and "" or "s",C.money(total),
            total>money and "  |cffe06050(more than you have)|r" or ""))
    local a=advice()
    local where
    if a and a.guide and a.steps then where="Your guide trains you in "..a.steps.." step"..(a.steps==1 and "" or "s")..(a.title and (" ("..txt(a.title)..")") or "").."."
    elseif a and a.trainer then where="Nearest class trainer: "..txt(a.trainer.npcName,"trainer")..(zoneName(a.trainer.map) and (", "..zoneName(a.trainer.map)) or "").."."
    else where="" end
    self.where:SetText(where)
    self.showMe:SetShown(a and a.trainer and true or false)
    self.status:SetText(self.msg or (self.level and self.level>now and "Spells you can train when you reach this level." or "")); self.msg=nil
end
C.register("training","Training",training,true)
-- Polestar's level-up notice: kept, and the page opens by itself (after the
-- fight, if you're in one)
local waiting
local function showNotice()
    if InCombatLockdown and InCombatLockdown() then waiting=true return end
    waiting=nil
    if C.db and C.db.trainingPopup==false then return end
    training.level=notice and notice.level
    open("training")
end
local subscribed
local function subscribe()
    local p=PS()
    if subscribed or not (p and type(p.On)=="function") then return end
    subscribed=true
    pcall(p.On,"LEVELUP_SPELLS",function(n)
        if type(n)=="table" and type(n.spells)=="table" and #n.spells>0 then
            notice=n
            C_Timer.After(.5,showNotice)
        end
    end)
end
local ev=CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:SetScript("OnEvent",function(_,event)
    if event=="PLAYER_LOGIN" then subscribe()
    elseif waiting then showNotice() end
end)

---------------------------------------------------------------------------
-- Guides
---------------------------------------------------------------------------
local function guideTitle(h)
    local t=txt(h.title,txt(h.id,"Guide"))
    t=t:gsub("{zone:(%d+)}",function(id) return zoneName(tonumber(id)) or "Zone "..id end)
    return t
end
local guides=C.listPage({
    modes={{"leveling","Leveling"},{"all","All"}},
    read=function(mode)
        local p=PS()
        local G=p and p.Guides
        local list=G and call(G.List)
        local cur=p and p.Engine and call(p.Engine.GetGuide)
        local curId=type(cur)=="table" and cur.id or cur
        local out={}
        local faction=UnitFactionGroup("player")
        local level=C.number(UnitLevel("player")) or 1
        for _,h in ipairs(type(list)=="table" and list or {}) do
            local cat=txt(h.category,"")
            if (mode=="all" or cat=="" or cat=="Leveling") and (not h.faction or h.faction==faction) then
                local lo,hi=C.number(h.minLevel),C.number(h.maxLevel)
                local range=lo and hi and (lo.."-"..hi) or ""
                local fits=lo and hi and level>=lo-1 and level<=hi
                out[#out+1]={key=h.id,id=h.id,name=(h.id==curId and "> " or "")..guideTitle(h),
                    icon=h.id==curId and "Interface\\Icons\\INV_Misc_Map_01" or "Interface\\Icons\\INV_Misc_Book_08",
                    sub=range..(cat~="" and ("  ·  "..cat) or "")..(fits and "  ·  your level" or ""),
                    dim=lo and level<lo-3 or nil,quality=fits and 2 or 1,current=h.id==curId,lo=lo or 0,
                    info=(range~="" and ("Levels "..range..". ") or "")..(cat~="" and (cat..". ") or "")
                        ..(C.number(h.stepCount) and (h.stepCount.." steps.") or "")..(h.id==curId and "\n\nThis is your guide now." or "")}
            end
        end
        table.sort(out,function(a,b) if a.lo~=b.lo then return a.lo<b.lo end return a.name<b.name end)
        return out
    end,
    top={{label="< Back",w=90,fn=function() goBack() end}},
    actions={
        {label="Use this guide",show=function(e) return not e.current end,fn=function(e)
            local en=PS() and PS().Engine
            if en and en.SetGuide and call(en.SetGuide,e.id)~=false then return "Switched to "..e.name.."." end
            return "Polestar couldn't switch guides."
        end},
    },
    empty="No guides",
    status=function() return "Your guides, by level. Green: your level." end,
})
C.register("guides","Guides",guides,true)

-- The Guide tab's header buttons
function C.findButtons(frame)
    local defs={{"Guides","guides",function() local p=PS() return p and p.Guides and p.Guides.List and p.Engine and p.Engine.SetGuide end},
        {"Training","training",function() local p=PS() return p and p.QoL and p.QoL.Spells and p.QoL.Spells.NewAt end},
        {"Find","find",function() local p=PS() return p and p.GoTo and p.GoTo.Search end}}
    local made={}
    for i,d in ipairs(defs) do
        local b,_,l=C.button(frame,d[1],86,26,function() if d[2]=="training" then training.level=nil end open(d[2]) end)
        b:SetPoint("BOTTOMRIGHT",frame,"TOPRIGHT",-(3-i)*90-50,14)
        l:SetFont(STANDARD_TEXT_FONT,13,"")
        made[#made+1]={b=b,ok=d[3]}
    end
    return function() for _,m in ipairs(made) do m.b:SetShown(m.ok() and true or false) end end
end
-- Open Find on one kind ("repair", "innkeeper"...), searched straight away.
function C.findKind(id)
    for _,k in ipairs(KINDS) do
        if k[1]==id then find.kind=k; find.offset=0; find.searched=nil end
    end
    C.selectPage("find")
end
