-- Inside a dungeon: the Guide tab turns into a dungeon view, and a Dungeon
-- card can go on the pad panel. Both read Polestar's record of the run at
-- run time (Polestar.Dungeons: the quests you hold here with live counts,
-- loot reminders, the bosses), nothing of Polestar copied here.
--   Guide tab: the bosses in order, ticked as they die, the next one marked;
--              your quests here with their objectives; a loot reminder at
--              the top; the quest item to use.
--   Card:      the next boss, your open objectives, the loot reminder.
-- Kills: Polestar's own record when it can be read, else the game's
-- "encounter ended" events, kept per run here.
local _,C=...
local function txt(v,f) return C.text(v,f) end
local function call(fn,...)
    if type(fn)~="function" then return end
    local r={pcall(fn,...)}
    if r[1] then return unpack(r,2,table.maxn(r)) end
end
local function D() local p=_G.Polestar return p and p.Dungeons end

-- our own record of kills this run
local function runDb()
    C.db.dungeonRun=C.db.dungeonRun or {}
    return C.db.dungeonRun
end
local ev=CreateFrame("Frame")
ev:RegisterEvent("ENCOUNTER_END")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:SetScript("OnEvent",function(_,event,_,name,_,_,success)
    if not C.db then return end
    local d=D()
    local key=d and d.Run and call(d.Run.Key)
    local r=runDb()
    if event=="PLAYER_ENTERING_WORLD" then
        -- (a different dungeon, or the same one an hour later: a new run)
        if key and (r.key~=key or (r.at and time()-r.at>3600)) then C.db.dungeonRun={key=key,at=time(),dead={}} end
        return
    end
    local ok,won=pcall(function() return success==1 or success==true end)
    if ok and won and C.readable(name) and type(name)=="string" then
        if r.key~=key then C.db.dungeonRun={key=key,at=time(),dead={}}; r=C.db.dungeonRun end
        r.dead=r.dead or {}
        r.dead[name]=true; r.at=time()
    end
end)

-- the run as one table, or nil outside a dungeon
function C.dungeonModel()
    local d=D()
    if not (d and d.Run and d.Run.Key) then return nil end
    local key=call(d.Run.Key)
    if not key then return nil end
    local m=call(d.Run.Model) or {}
    local page=call(d.Get,key)
    local out={key=key,name=txt(m.name or (type(page)=="table" and page.name),"Dungeon"),quests={},loot={},use={},bosses={}}
    -- kills: Polestar's own, else ours
    local psDead
    local p=_G.Polestar
    if p and type(p.CharState)=="function" then
        local st=call(p.CharState)
        local run=type(st)=="table" and st.dungeonRun
        if type(run)=="table" and run.key==key and type(run.dead)=="table" then psDead=run.dead end
    end
    local mine=C.db and C.db.dungeonRun
    local ourDead=mine and mine.key==key and mine.dead or {}
    local nextFound=false
    for i,b in ipairs(call(d.Bosses,key) or {}) do
        local name=txt(type(b)=="table" and b.name or b,"?")
        local dead=(psDead and type(b)=="table" and psDead[b.order]) or ourDead[name] or false
        local e={name=name,dead=dead and true or false,order=type(b)=="table" and b.order or i}
        if not e.dead and not nextFound then e.next=true; nextFound=true; out.nextBoss=name end
        out.bosses[#out.bosses+1]=e
    end
    for _,q in ipairs(type(m.quests)=="table" and m.quests or {}) do
        local objs={}
        for _,o in ipairs(type(q.objectives)=="table" and q.objectives or {}) do
            objs[#objs+1]={text=txt(o.text),cur=C.number(o.cur),max=C.number(o.max),done=o.done and true or false,boss=o.boss and txt(o.boss) or nil}
        end
        out.quests[#out.quests+1]={id=q.id,title=txt(q.title,"Quest"),done=q.done and true or false,objectives=objs}
    end
    -- (bosses your quests ask for)
    local wanted={}
    for _,q in ipairs(out.quests) do for _,o in ipairs(q.objectives) do if o.boss and not o.done then wanted[o.boss]=true end end end
    for _,b in ipairs(out.bosses) do b.quest=wanted[b.name] end
    for _,l in ipairs(type(m.loot)=="table" and m.loot or {}) do
        out.loot[#out.loot+1]={item=l.item,name=txt(l.itemName,"an item"),boss=l.boss and txt(l.boss) or nil,quest=l.questTitle and txt(l.questTitle) or nil}
    end
    for _,u in ipairs(type(m.use)=="table" and m.use or {}) do out.use[#out.use+1]={item=u.item,quest=u.quest} end
    local dead=0 for _,b in ipairs(out.bosses) do if b.dead then dead=dead+1 end end
    out.dead=dead
    return out
end
local function objLine(o)
    if o.cur and o.max and o.max>0 then
        local label=o.text:gsub("%s*:?%s*%d+%s*/%s*%d+%s*$","")
        return label,o.cur.."/"..o.max
    end
    return o.text,o.done and "done" or ""
end

---------------------------------------------------------------------------
-- The Guide tab's dungeon view
---------------------------------------------------------------------------
local view
local function label(parent,size,color)
    local t=C.label(parent,size,color); t:SetJustifyH("LEFT")
    if t.SetWordWrap then t:SetWordWrap(false) end
    return t
end
local function buildView(frame)
    local v=CreateFrame("Frame",nil,frame)
    v:SetAllPoints(frame)
    local wide=C.pageExtra()
    v.half=math.floor(wide/2)
    v:SetFrameLevel(frame:GetFrameLevel()+20)
    v:EnableMouse(true)
    C.fill(v,.06,.065,.075)
    v.title=label(v,16,{.9,.78,.46}); v.title:SetPoint("TOPLEFT",4,-2); v.title:SetWidth(330+wide)
    v.tag=label(v,11,{.55,.62,.68}); v.tag:SetPoint("TOPRIGHT",-4,-6); v.tag:SetJustifyH("RIGHT")
    v.rem=CreateFrame("Frame",nil,v); v.rem:SetPoint("TOPLEFT",0,-26); v.rem:SetSize(576+wide,30)
    C.fill(v.rem,.23,.18,.07)
    v.remIcon=v.rem:CreateTexture(nil,"ARTWORK"); v.remIcon:SetSize(24,24); v.remIcon:SetPoint("LEFT",6,0)
    v.remText=label(v.rem,12,{.98,.78,.46}); v.remText:SetPoint("LEFT",36,0); v.remText:SetWidth(530+wide)
    -- bosses
    v.left=CreateFrame("Frame",nil,v); v.left:SetSize(236+v.half,10)
    C.fill(v.left,.085,.11,.135)
    local h=label(v.left,11,{.78,.64,.35}); h:SetPoint("TOPLEFT",8,-5); h:SetText("Bosses")
    v.bosses={}
    for i=1,9 do
        local t=label(v.left,12,{.85,.88,.9}); t:SetPoint("TOPLEFT",22,-22-(i-1)*21); t:SetWidth(150+v.half)
        local mark=label(v.left,12,{.6,.87,.61}); mark:SetPoint("TOPLEFT",8,-22-(i-1)*21)
        local sub=label(v.left,10,{.55,.62,.68}); sub:SetPoint("TOPRIGHT",-8,-24-(i-1)*21); sub:SetJustifyH("RIGHT")
        v.bosses[i]={t=t,mark=mark,sub=sub}
    end
    -- quests
    v.right=CreateFrame("Frame",nil,v); v.right:SetSize(332+v.half,10)
    C.fill(v.right,.085,.11,.135)
    local q=label(v.right,11,{.78,.64,.35}); q:SetPoint("TOPLEFT",8,-5); q:SetText("Your quests here")
    v.lines={}
    for i=1,12 do
        local l=label(v.right,12,{.92,.95,.98}); l:SetPoint("TOPLEFT",8,-22-(i-1)*18); l:SetWidth(260+v.half)
        local r=label(v.right,12,{.92,.95,.98}); r:SetPoint("TOPRIGHT",-8,-22-(i-1)*18); r:SetJustifyH("RIGHT")
        v.lines[i]={l=l,r=r}
    end
    v.qOffset=0
    v.right:EnableMouseWheel(true)
    v.right:SetScript("OnMouseWheel",function(_,d) v.qOffset=math.max(0,v.qOffset-d*3); C.refresh() end)
    v.qMore=label(v.right,10,{.55,.62,.68}); v.qMore:SetPoint("BOTTOMRIGHT",-8,4); v.qMore:SetJustifyH("RIGHT")
    -- the quest item: a secure button (using an item needs one)
    local use=CreateFrame("Button","ThorCompanionDungeonUse",v.right,"SecureActionButtonTemplate")
    use:SetSize(150,30); use:SetPoint("BOTTOMLEFT",8,6)
    use:RegisterForClicks("AnyUp","AnyDown")
    C.fill(use,.105,.13,.16)
    use.icon=use:CreateTexture(nil,"ARTWORK"); use.icon:SetSize(24,24); use.icon:SetPoint("LEFT",4,0)
    use.icon:SetTexCoord(.08,.92,.08,.92)
    use.t=label(use,12,{.85,.88,.9}); use.t:SetPoint("LEFT",32,0); use.t:SetText("Use quest item")
    v.use=use
    return v
end
-- shows the dungeon view over the Guide tab inside a dungeon: true if shown
function C.dungeonGuide(frame)
    local m=C.dungeonModel()
    if not m then if view then view:Hide() end return false end
    if not view then view=buildView(frame) end
    view:Show()
    view.title:SetText(m.name)
    local open=0 for _,q in ipairs(m.quests) do if not q.done then open=open+1 end end
    view.tag:SetText(m.dead.." of "..#m.bosses.." bosses down"..(#m.quests>0 and ("  ·  "..open.." quest"..(open==1 and "" or "s").." open") or ""))
    local l=m.loot[1]
    local top=-26
    if l then
        view.rem:Show()
        view.remIcon:SetTexture(l.item and C_Item and C_Item.GetItemIconByID and call(C_Item.GetItemIconByID,l.item) or "Interface\\Icons\\INV_Misc_Bag_10")
        view.remText:SetText("Loot "..l.name..(l.boss and (" from "..l.boss) or "")..(l.quest and (" for "..l.quest) or ""))
        top=-60
    else view.rem:Hide() end
    local h=318+top+26
    view.left:ClearAllPoints(); view.left:SetPoint("TOPLEFT",0,top); view.left:SetHeight(h)
    view.right:ClearAllPoints(); view.right:SetPoint("TOPLEFT",244+view.half,top); view.right:SetHeight(h)
    for i,row in ipairs(view.bosses) do
        local b=m.bosses[i]
        if b then
            row.t:SetText(b.name)
            if b.dead then row.t:SetTextColor(.45,.5,.55); row.mark:SetText("|cff70d070x|r")
            elseif b.next then row.t:SetTextColor(1,1,1); row.mark:SetText("|cffe6c776>|r")
            else row.t:SetTextColor(.85,.88,.9); row.mark:SetText("|cff55606a-|r") end
            row.sub:SetText(b.next and "next" or (b.quest and not b.dead and "quest" or ""))
            row.t:Show(); row.mark:Show(); row.sub:Show()
        else row.t:Hide(); row.mark:Hide(); row.sub:Hide() end
    end
    -- quests: a title line, then its objectives
    local lines={}
    for _,q in ipairs(m.quests) do
        lines[#lines+1]={q.title,q.done and "|cff70d070done|r" or "",title=true,done=q.done}
        for _,o in ipairs(q.objectives) do
            local a,b=objLine(o)
            lines[#lines+1]={"   "..a,(o.done and "|cff70d070" or "")..b..(o.done and "|r" or ""),done=o.done}
        end
    end
    if #lines==0 then lines[1]={"|cff8b98a3No quests for this dungeon in your log.|r",""} end
    local rows=#m.use>0 and 10 or 12
    if view.qOffset>math.max(0,#lines-rows) then view.qOffset=math.max(0,#lines-rows) end
    for i,row in ipairs(view.lines) do
        local x=i<=rows and lines[view.qOffset+i]
        if x then
            row.l:SetText(x[1]); row.r:SetText(x[2])
            if x.title then row.l:SetTextColor(x.done and .44 or .92,x.done and .82 or .95,x.done and .44 or .98)
            else row.l:SetTextColor(.66,.71,.74) end
            row.l:Show(); row.r:Show()
        else row.l:Hide(); row.r:Hide() end
    end
    view.qMore:SetText(#lines>rows and ("scroll for more ("..(#lines-rows)..")") or "")
    -- (attributes only out of combat)
    local u=m.use[1]
    if not (InCombatLockdown and InCombatLockdown()) then
        if u and u.item then
            view.use:SetAttribute("type","item"); view.use:SetAttribute("item","item:"..u.item)
            view.use.icon:SetTexture(C_Item and C_Item.GetItemIconByID and call(C_Item.GetItemIconByID,u.item))
            view.use:Show()
        else view.use:Hide() end
    end
    return true
end

---------------------------------------------------------------------------
-- Dungeon card
---------------------------------------------------------------------------
if C.registerCard then
    C.registerCard("dungeon",{title="Dungeon",
        active=function() return C.db and C.dungeonModel()~=nil or false end,
        build=function(parent,w,h)
            local f=CreateFrame("Frame",nil,parent); f:SetSize(w,h); C.fill(f,.085,.115,.15)
            local o={frame=f,rows={},w=w}
            o.head=label(f,11,{.78,.64,.35}); o.head:SetPoint("TOPLEFT",6,-5); o.head:SetWidth(w-40)
            o.count=label(f,11,{.78,.64,.35}); o.count:SetPoint("TOPRIGHT",-6,-5); o.count:SetJustifyH("RIGHT")
            o.next=label(f,12,{1,1,1}); o.next:SetPoint("TOPLEFT",6,-22); o.next:SetWidth(w-12)
            for i=1,6 do
                local l=label(f,11,{.66,.71,.74}); l:SetPoint("TOPLEFT",6,-40-(i-1)*15); l:SetWidth(w-50)
                local r=label(f,11,{.92,.95,.98}); r:SetPoint("TOPRIGHT",-6,-40-(i-1)*15); r:SetJustifyH("RIGHT")
                o.rows[i]={l=l,r=r}
            end
            o.loot=CreateFrame("Frame",nil,f); o.loot:SetPoint("BOTTOMLEFT",4,4); o.loot:SetPoint("BOTTOMRIGHT",-4,4); o.loot:SetHeight(20)
            C.fill(o.loot,.23,.18,.07)
            o.lootT=label(o.loot,11,{.98,.78,.46}); o.lootT:SetPoint("LEFT",5,0); o.lootT:SetWidth(w-18)
            return o
        end,
        update=function(o)
            local m=C.dungeonModel()
            if not m then return end
            o.head:SetText(m.name); o.count:SetText(m.dead.."/"..#m.bosses)
            o.next:SetText(m.nextBoss and ("Next: "..m.nextBoss) or "All bosses down")
            local list={}
            for _,q in ipairs(m.quests) do
                for _,ob in ipairs(q.objectives) do
                    if not ob.done then local a,b=objLine(ob); list[#list+1]={a,b} end
                end
            end
            local hasLoot=m.loot[1]~=nil
            local max=(hasLoot and 4 or 6)
            for i,row in ipairs(o.rows) do
                local x=i<=max and list[i]
                if x then row.l:SetText(x[1]); row.r:SetText(x[2]); row.l:Show(); row.r:Show()
                else row.l:Hide(); row.r:Hide() end
            end
            if #list==0 and #o.rows>0 then o.rows[1].l:SetText(#m.quests>0 and "|cff70d070Quests done here|r" or "No quests here"); o.rows[1].r:SetText(""); o.rows[1].l:Show(); o.rows[1].r:Show() end
            o.loot:SetShown(hasLoot)
            if hasLoot then o.lootT:SetText("Loot: "..m.loot[1].name) end
        end,
    })
end
