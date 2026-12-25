-- More of the game's windows on the second screen, each opening by itself
-- with the game's own window and going back to your page when it closes:
--   Mail:      the inbox, a letter's money and items, Take, Take all.
--   Trade:     both sides, the money, Accept / Cancel (items go in from
--              the Bags page: its action button puts them in the trade).
--   Spellbook: your spells by tab; "Put on a button" sends one to the
--              Binds editor.
--   Talents:   the trees as grids, points left, tap to learn.
local _,C=...
local function txt(v,f) return C.text(v,f) end
local function num(v) return C.number(v) end
local function call(fn,...)
    if type(fn)~="function" then return end
    local r={pcall(fn,...)}
    if r[1] then return unpack(r,2,table.maxn(r)) end
end
local money=C.money or function(c) return tostring(c) end
local function combat() return InCombatLockdown and InCombatLockdown() end

-- open a page with a game window, back to where you were when it closes
local back={}
local function follow(page,openEvent,closeEvent,onOpen)
    local ev=CreateFrame("Frame")
    pcall(ev.RegisterEvent,ev,openEvent)
    pcall(ev.RegisterEvent,ev,closeEvent)
    ev:SetScript("OnEvent",function(_,event)
        if event==openEvent then
            local cur=C.currentPage and C.currentPage()
            if cur~=page then back[page]=cur end
            if onOpen then pcall(onOpen) end
            C.openLater(page)
        else
            C.cancelOpen(page)
            local cur=C.currentPage and C.currentPage()
            if cur==page and back[page] and C.selectPage then C.selectPage(back[page],true) end
            back[page]=nil
        end
    end)
end
-- the same for a game frame that has no events of its own (it shows and
-- hides: hooked once it exists)
local function followFrame(page,names,onOpen)
    local hooked={}
    local function hook()
        for _,n in ipairs(names) do
            -- ("A.B": a part of a frame)
            local f=_G
            for part in n:gmatch("[^%.]+") do f=type(f)=="table" and f[part] or nil end
            if f and not hooked[f] and f.HookScript then
                hooked[f]=true
                f:HookScript("OnShow",function()
                    local cur=C.currentPage and C.currentPage()
                    if cur~=page then back[page]=cur end
                    if onOpen then pcall(onOpen) end
                    if C.selectPage then C.selectPage(page,true) end
                end)
                f:HookScript("OnHide",function()
                    local cur=C.currentPage and C.currentPage()
                    if cur==page and back[page] and C.selectPage then C.selectPage(back[page],true) end
                    back[page]=nil
                end)
            end
        end
    end
    local ev=CreateFrame("Frame")
    ev:RegisterEvent("ADDON_LOADED"); ev:RegisterEvent("PLAYER_LOGIN")
    ev:SetScript("OnEvent",hook)
    hook()
end
local function redraw(...)
    local ev=CreateFrame("Frame")
    for _,e in ipairs({...}) do pcall(ev.RegisterEvent,ev,e) end
    ev:SetScript("OnEvent",function() if C.refresh then C.refresh() end end)
end

---------------------------------------------------------------------------
-- Mail
---------------------------------------------------------------------------
local function letter(i)
    local _,_,sender,subject,cash,cod,days,items,wasRead=call(GetInboxHeaderInfo,i)
    return {sender=txt(sender,"?"),subject=txt(subject),money=num(cash) or 0,cod=num(cod) or 0,days=num(days),items=num(items) or 0,read=wasRead}
end
local function mailRead()
    local out={}
    for i=1,(num(call(GetInboxNumItems)) or 0) do
        local m=letter(i)
        local icon=call(GetInboxHeaderInfo,i)
        local bits={}
        if m.money>0 then bits[#bits+1]=money(m.money) end
        if m.items>0 then bits[#bits+1]=m.items.." item"..(m.items>1 and "s" or "") end
        if m.cod>0 then bits[#bits+1]="|cffff5050COD "..money(m.cod).."|r" end
        if m.days then bits[#bits+1]=(m.days<1 and "|cffff5050" or "")..math.floor(m.days).."d left"..(m.days<1 and "|r" or "") end
        out[#out+1]={key="l"..i,index=i,name=m.sender..": "..m.subject,icon=icon,sub=table.concat(bits," · "),dim=m.read,
            info=m.sender.."\n"..m.subject.."\n\n"..table.concat(bits,"\n"),letter=m}
    end
    return out
end
local function takeLetter(i)
    local m=letter(i)
    if m.cod>0 then return "Pay the COD in the game's mailbox." end
    if m.money>0 then call(TakeInboxMoney,i) end
    if m.items>0 then
        if AutoLootMailItem then call(AutoLootMailItem,i)
        else for a=1,(ATTACHMENTS_MAX_RECEIVE or 12) do call(TakeInboxItem,i,a) end end
    end
    return nil
end
local takingAll
local function takeAll(page)
    if takingAll then return end
    takingAll=true
    local function step()
        local n=num(call(GetInboxNumItems)) or 0
        for i=n,1,-1 do
            local m=letter(i)
            if m.cod==0 and (m.money>0 or m.items>0) then
                takeLetter(i)
                C_Timer.After(.4,step)
                return
            end
        end
        takingAll=nil
        page.msg="Took everything (letters with COD left)."
        if C.refresh then C.refresh() end
    end
    step()
end
if C.listPage then
    local mail
    mail=C.listPage({
        top={{label="Take all",w=110,fn=function(p) takeAll(p); p.msg="Taking..." end}},
        read=mailRead,
        empty="Your inbox is empty",
        actions={
            {label="Take",show=function(e) return e.letter and (e.letter.money>0 or e.letter.items>0) end,
                fn=function(e) return takeLetter(e.index) or "Taken." end},
            {label="Read",fn=function(e) call(GetInboxText,e.index); return nil end},
        },
        status=function() return "Your gold: "..money(GetMoney and GetMoney() or 0) end,
    })
    C.register("mail","Mail",mail,true)
    follow("mail","MAIL_SHOW","MAIL_CLOSED",function() mail.offset=0; mail.sel=nil end)
    redraw("MAIL_INBOX_UPDATE","UPDATE_PENDING_MAIL")
end

---------------------------------------------------------------------------
-- Trade
---------------------------------------------------------------------------
local trade={}
function trade:build(frame)
    self.sides={}
    for s,who in ipairs({"You","Them"}) do
        local x=(s-1)*292
        local head=C.label(frame,14,{.85,.71,.35}); head:SetPoint("TOPLEFT",x+2,-2); head:SetJustifyH("LEFT")
        local cash=C.label(frame,12,{.92,.95,.98}); cash:SetPoint("TOPLEFT",x+2,-20); cash:SetJustifyH("LEFT")
        local rows={}
        for i=1,7 do
            local r=CreateFrame("Frame",nil,frame)
            r:SetSize(284,34); r:SetPoint("TOPLEFT",x,-40-(i-1)*38)
            r.bg=C.fill(r,.08,.11,.14)
            r.icon=r:CreateTexture(nil,"ARTWORK"); r.icon:SetSize(30,30); r.icon:SetPoint("LEFT",2,0); r.icon:SetTexCoord(.08,.92,.08,.92)
            r.name=C.label(r,12,{.92,.95,.98}); r.name:SetPoint("LEFT",38,0); r.name:SetWidth(240); r.name:SetJustifyH("LEFT")
            if r.name.SetWordWrap then r.name:SetWordWrap(false) end
            rows[i]=r
        end
        self.sides[s]={head=head,cash=cash,rows=rows,who=who}
    end
    local function act(label,x,fn,r,g,b)
        local btn,bg,l=C.button(frame,label,140,32,fn)
        btn:SetPoint("BOTTOMLEFT",x,0); l:SetFont(STANDARD_TEXT_FONT,13,"")
        if r then bg:SetColorTexture(r,g,b,1) end
        return btn,bg,l
    end
    self.accept,self.acceptBg,self.acceptLabel=act("Accept",0,function() call(AcceptTrade); C.refresh() end,.12,.29,.21)
    act("Cancel",146,function() call(CancelTrade) end,.23,.12,.13)
    act("Your bags",292,function() if C.selectPage then C.selectPage("bags",true) end end)
    self.status=C.label(frame,12,{.75,.8,.84}); self.status:SetPoint("BOTTOMLEFT",440,10); self.status:SetWidth(136); self.status:SetJustifyH("LEFT")
end
function trade:refresh()
    local readers={
        {info=GetTradePlayerItemInfo,cash=GetPlayerTradeMoney,name="You",accepted=self.youAccepted},
        {info=GetTradeTargetItemInfo,cash=GetTargetTradeMoney,name=txt(UnitName("NPC"),"Them"),accepted=self.theyAccepted},
    }
    for s,side in ipairs(self.sides) do
        local rd=readers[s]
        side.head:SetText(rd.name..(rd.accepted and "  |cff4de07a(accepted)|r" or ""))
        side.cash:SetText(money(num(call(rd.cash)) or 0))
        for i,r in ipairs(side.rows) do
            local name,icon,count=call(rd.info,i)
            if name then
                r.icon:SetTexture(icon); r.name:SetText(txt(name)..((num(count) or 1)>1 and (" x"..count) or ""))
                r.name:SetTextColor(.92,.95,.98)
            else
                r.icon:SetTexture(nil)
                r.name:SetText(i==7 and "|cff7f8a94(will not be traded)|r" or "|cff7f8a94empty|r")
            end
        end
    end
    self.status:SetText("Items go in from Bags: tap one, then its action button.")
end
C.register("trade","Trade",trade,true)
follow("trade","TRADE_SHOW","TRADE_CLOSED",function() trade.youAccepted=nil; trade.theyAccepted=nil end)
do
    local ev=CreateFrame("Frame")
    for _,e in ipairs({"TRADE_PLAYER_ITEM_CHANGED","TRADE_TARGET_ITEM_CHANGED","TRADE_MONEY_CHANGED","TRADE_ACCEPT_UPDATE"}) do pcall(ev.RegisterEvent,ev,e) end
    ev:SetScript("OnEvent",function(_,event,a,b)
        if event=="TRADE_ACCEPT_UPDATE" then trade.youAccepted=(a==1); trade.theyAccepted=(b==1) end
        if C.refresh then C.refresh() end
    end)
end

---------------------------------------------------------------------------
-- Spellbook
---------------------------------------------------------------------------
if C.listPage then
    local book
    local function groups()
        local seen,out={},{}
        for _,a in ipairs(C.bindsSpells and C.bindsSpells() or {}) do
            local g=a.group or "Spells"
            if not seen[g] then seen[g]=true; out[#out+1]={g,g} end
        end
        return out
    end
    book=C.listPage({
        modes={},
        dynamicModes=groups,
        read=function(mode)
            local list={}
            for _,a in ipairs(C.bindsSpells and C.bindsSpells() or {}) do
                if not mode or (a.group or "Spells")==mode then list[#list+1]=a end
            end
            local out={}
            -- by spellbook tab, then name
            table.sort(list,function(a,b)
                if (a.group or "")~=(b.group or "") then return (a.group or "")<(b.group or "") end
                return a.name<b.name
            end)
            for _,a in ipairs(list) do
                local ranks=a.ranks and #a.ranks or 1
                local rank=a.ranks and a.ranks[ranks] and a.ranks[ranks].sub or ""
                out[#out+1]={key="s"..a.v,name=a.name,icon=a.icon,sub=rank~="" and rank or (a.group or ""),
                    info=(rank~="" and rank..(ranks>1 and " (you know "..ranks..")" or "") or "")..(rank~="" and "  ·  " or "")..(a.group or ""),
                    tip=function(t) t:SetSpellByID(a.v) end,spell=a}
            end
            return out
        end,
        empty="No spells",
        actions={
            {label="Cast",secure="ThorCompanionBookCast",
                set=function(b,e) b:SetAttribute("type","spell"); b:SetAttribute("spell",e.spell.v) end},
            {label="Put on a button",fn=function(e)
                if C.bindSpell then C.bindSpell({t="spell",v=e.spell.v,name=e.spell.name}) end
                return nil
            end},
        },
        status=function() return "Tap a spell, then Cast it or put it on a button." end,
    })
    C.register("spellbook","Spellbook",book,true)
    -- (the newer client has talents and spellbook in one window: its
    -- spellbook part opens this page, its talents part the Talents page)
    followFrame("spellbook",{"SpellBookFrame","PlayerSpellsFrame.SpellBookFrame"},function() book.offset=0 end)
end

---------------------------------------------------------------------------
-- Talents: a tree at a time, 4 columns by its tiers
---------------------------------------------------------------------------
local talents={tab=1}
local CELL=40
function talents:build(frame)
    self.tabs={}
    for i=1,3 do
        local b,bg,l=C.button(frame,"",150,26,function() self.tab=i; C.refresh() end)
        b:SetPoint("TOPLEFT",(i-1)*154,0)
        l:SetFont(STANDARD_TEXT_FONT,12,"")
        self.tabs[i]={b=b,bg=bg,l=l}
    end
    self.points=C.label(frame,13,{.85,.71,.35}); self.points:SetPoint("TOPRIGHT",-4,-6)
    self.cells={}
    for i=1,40 do
        local b=CreateFrame("Button",nil,frame)
        b:SetSize(CELL-6,CELL-6)
        b:RegisterForClicks("AnyUp")
        b.bg=C.fill(b,.13,.16,.2)
        b.icon=b:CreateTexture(nil,"ARTWORK"); b.icon:SetPoint("TOPLEFT",2,-2); b.icon:SetPoint("BOTTOMRIGHT",-2,2); b.icon:SetTexCoord(.08,.92,.08,.92)
        b.rank=C.label(b,10,{.3,.95,.4}); b.rank:SetFont(STANDARD_TEXT_FONT,10,"OUTLINE"); b.rank:SetPoint("BOTTOMRIGHT",1,-1)
        b:SetScript("OnClick",function(btn) self.sel=btn.talent; C.refresh() end)
        b:Hide()
        self.cells[i]=b
    end
    local d=CreateFrame("Frame",nil,frame)
    d:SetPoint("TOPLEFT",200,-32); d:SetSize(376,290)
    C.fill(d,.07,.1,.125)
    self.dName=C.label(d,14,{.92,.95,.98}); self.dName:SetPoint("TOPLEFT",8,-8); self.dName:SetJustifyH("LEFT")
    self.dRank=C.label(d,12,{.85,.71,.35}); self.dRank:SetPoint("TOPLEFT",8,-28); self.dRank:SetJustifyH("LEFT")
    self.dText=C.label(d,12,{.78,.83,.88}); self.dText:SetPoint("TOPLEFT",8,-50); self.dText:SetWidth(360); self.dText:SetJustifyH("LEFT")
    if self.dText.SetWordWrap then self.dText:SetWordWrap(true) end
    local learn,bg,l=C.button(d,"Learn",160,32,function() self:learn() end)
    learn:SetPoint("BOTTOMLEFT",8,8); l:SetFont(STANDARD_TEXT_FONT,13,"")
    bg:SetColorTexture(.12,.29,.21,1)
    self.learnBtn=learn
    self.status=C.label(d,11,{.75,.8,.84}); self.status:SetPoint("BOTTOMLEFT",176,18); self.status:SetWidth(190); self.status:SetJustifyH("LEFT")
    -- (the trait tree: a learned rank waits as a change until Apply)
    local apply,abg=C.button(d,"Apply",86,28,function() self:apply() end)
    apply:SetPoint("TOPRIGHT",-8,-8); abg:SetColorTexture(.12,.29,.21,1)
    local undo=C.button(d,"Undo",70,28,function() self:undo() end)
    undo:SetPoint("TOPRIGHT",-100,-8)
    self.applyBtn,self.undoBtn=apply,undo
    apply:Hide(); undo:Hide()
    self.tip=CreateFrame("GameTooltip","ThorCompanionTalentTip",UIParent,"GameTooltipTemplate")
    local ev=CreateFrame("Frame",nil,frame)
    for _,e in ipairs({"TRAIT_CONFIG_UPDATED","TRAIT_NODE_CHANGED","TRAIT_TREE_CURRENCY_INFO_UPDATED","PLAYER_TALENT_UPDATE","CHARACTER_POINTS_CHANGED"}) do
        pcall(ev.RegisterEvent,ev,e)
    end
    ev:SetScript("OnEvent",function() self.trait=nil; if frame:IsVisible() then C.refresh() end end)
end
-- Forever's talents are a trait tree (C_Traits): one tree for the class,
-- its three spec trees as groups, each talent a node placed by posX / posY.
-- The classic calls (GetNumTalents...) answer nothing there.
--   config: the active spec group's, else C_ClassTalents' active one
--   tabs: the tree's groups in their order; a node's tier / column: its
--     place among the distinct heights / widths of its group's nodes
local function traitConfig()
    local CS,CC=rawget(_G,"C_SpecializationInfo"),rawget(_G,"C_ClassTalents")
    local config
    if CS and CS.GetCombatConfigIDForSpecGroup then
        local g=num(call(CS.GetActiveSpecGroup)) or 1
        config=num(call(CS.GetCombatConfigIDForSpecGroup,g))
    end
    if not config and CC and CC.GetActiveConfigID then config=num(call(CC.GetActiveConfigID)) end
    return config
end
function talents:readTrait()
    local T=rawget(_G,"C_Traits")
    if not (T and T.GetConfigInfo and T.GetTreeNodes and T.GetNodeInfo) then return nil end
    local config=traitConfig()
    if not config then return nil end
    local info=call(T.GetConfigInfo,config)
    local tree=type(info)=="table" and type(info.treeIDs)=="table" and num(info.treeIDs[1])
    if not tree then return nil end
    local out={config=config,tree=tree,tabs={},byTab={}}
    local tabOf={}
    local groups=call(T.GetGroupDisplayInfoByTreeID,tree)
    local list={}
    for k,g in ipairs(type(groups)=="table" and groups or {}) do
        if type(g)=="table" and g.groupID then list[#list+1]={id=g.groupID,name=txt(g.displayName,"Tree "..k),order=num(g.orderIndex) or k,k=k} end
    end
    table.sort(list,function(a,b) if a.order~=b.order then return a.order<b.order end return a.k<b.k end)
    for i,g in ipairs(list) do tabOf[g.id]=i; out.tabs[i]={name=g.name,spent=0}; out.byTab[i]={} end
    if #list==0 then out.tabs[1]={name="Talents",spent=0}; out.byTab[1]={} end
    for _,id in ipairs(call(T.GetTreeNodes,tree) or {}) do
        local n=call(T.GetNodeInfo,config,id)
        if type(n)=="table" and num(n.ID) and num(n.ID)~=0 and n.isVisible~=false then
            local tab
            for _,gid in ipairs(type(n.groupIDs)=="table" and n.groupIDs or {}) do if tabOf[gid] then tab=tabOf[gid] end end
            if not tab and #list==0 then tab=1 end
            local entry=(type(n.activeEntry)=="table" and n.activeEntry.entryID) or (type(n.entryIDs)=="table" and n.entryIDs[1])
            local e=entry and call(T.GetEntryInfo,config,entry)
            local def=type(e)=="table" and e.definitionID and call(T.GetDefinitionInfo,e.definitionID)
            local spell=type(def)=="table" and num(def.spellID)
            local name=type(def)=="table" and txt(def.overrideName)~="" and txt(def.overrideName)
                or (spell and C_Spell and C_Spell.GetSpellName and txt(call(C_Spell.GetSpellName,spell)))
            if tab and name and name~="" then
                local rank=num(n.currentRank) or num(n.activeRank) or 0
                local canBuy=T.CanPurchaseRank and call(T.CanPurchaseRank,config,id,entry)
                local t={tab=tab,node=id,entry=entry,spell=spell,name=name,
                    icon=(type(def)=="table" and def.overrideIcon) or (spell and C_Spell and C_Spell.GetSpellTexture and call(C_Spell.GetSpellTexture,spell)),
                    rank=rank,max=num(n.maxRanks) or 1,meets=(n.meetsEdgeRequirements~=false and n.isAvailable~=false) or rank>0,
                    canBuy=canBuy==true,x=num(n.posX) or 0,y=num(n.posY) or 0,choice=type(n.entryIDs)=="table" and #n.entryIDs>1 and not n.activeEntry}
                local r=out.byTab[tab]; r[#r+1]=t
                out.tabs[tab].spent=out.tabs[tab].spent+rank
            end
        end
    end
    for _,r in pairs(out.byTab) do
        local ys,xs,yi,xi={},{},{},{}
        for _,t in ipairs(r) do
            if not yi[t.y] then yi[t.y]=true; ys[#ys+1]=t.y end
            if not xi[t.x] then xi[t.x]=true; xs[#xs+1]=t.x end
        end
        table.sort(ys); table.sort(xs)
        for k,v in ipairs(ys) do yi[v]=k end
        for k,v in ipairs(xs) do xi[v]=k end
        table.sort(r,function(a,b) if a.y~=b.y then return a.y<b.y end return a.x<b.x end)
        for i,t in ipairs(r) do t.tier,t.column,t.index=yi[t.y],xi[t.x],i end
    end
    local cur=T.GetTreeCurrencyInfo and call(T.GetTreeCurrencyInfo,config,tree,false)
    local c=type(cur)=="table" and cur[1]
    out.unspent=type(c)=="table" and num(c.quantity) or nil
    out.staged=T.ConfigHasStagedChanges and call(T.ConfigHasStagedChanges,config)==true
    return out
end
function talents:unspent()
    if self.trait and self.trait.unspent then return math.max(0,self.trait.unspent) end
    local n=num(call(UnitCharacterPoints,"player"))
    if not n and GetUnspentTalentPoints then n=num(call(GetUnspentTalentPoints)) end
    return n or 0
end
function talents:learn()
    local t=self.sel
    if not t then return end
    if combat() then self.msg="Not in combat." C.refresh() return end
    if self:unspent()<1 then self.msg="No talent points left." C.refresh() return end
    if t.node and self.trait then
        local T=C_Traits
        local ok
        if t.choice and T.SetSelection then ok=call(T.SetSelection,self.trait.config,t.node,t.entry)
        else ok=call(T.PurchaseRank,self.trait.config,t.node) end
        self.msg=ok==false and ("Can't learn "..t.name.." yet.") or ("A rank of "..t.name..": tap Apply to keep it.")
        self.trait=nil
        C.refresh()
        return
    end
    call(LearnTalent,t.tab,t.index)
    self.msg="Learned a rank of "..t.name
    C.refresh()
end
function talents:apply()
    local tr=self.trait
    if not tr then return end
    if combat() then self.msg="Not in combat." C.refresh() return end
    local CC=rawget(_G,"C_ClassTalents")
    local ok
    if CC and CC.CommitConfig then ok=call(CC.CommitConfig,tr.config) end
    if ok==nil and C_Traits.CommitConfig then ok=call(C_Traits.CommitConfig,tr.config) end
    self.msg=ok==false and "The game didn't take the changes." or "Talents applied."
    self.trait=nil
    C.refresh()
end
function talents:undo()
    local tr=self.trait
    if tr and C_Traits.RollbackConfig then call(C_Traits.RollbackConfig,tr.config) end
    self.msg="Changes undone."
    self.trait=nil
    C.refresh()
end
-- A trait talent's text at one rank, as the game's tooltip has it (its
-- numbers for that rank): the tooltip data for the entry, else our hidden
-- tooltip filled the same way. nil: the client can't say.
function talents:rankText(entry,rank)
    local lines
    local TI=rawget(_G,"C_TooltipInfo")
    if TI and TI.GetTraitEntry then
        local data=call(TI.GetTraitEntry,entry,rank)
        if type(data)=="table" and type(data.lines)=="table" then
            lines={}
            for i,l in ipairs(data.lines) do
                local s=type(l)=="table" and txt(l.leftText) or ""
                if i>1 and s~="" then lines[#lines+1]=s end
            end
        end
    end
    if (not lines or #lines==0) and self.tip.AppendInfo then
        local tip=self.tip
        tip:SetOwner(UIParent,"ANCHOR_NONE"); tip:ClearLines()
        if pcall(tip.AppendInfo,tip,"GetTraitEntry",entry,rank) and tip:NumLines()>0 then
            lines={}
            for i=2,tip:NumLines() do
                local fs=_G["ThorCompanionTalentTipTextLeft"..i]
                local s=fs and txt(fs:GetText()) or ""
                if s~="" then lines[#lines+1]=s end
            end
        end
        tip:Hide()
    end
    if not lines or #lines==0 then return nil end
    -- (no "Rank 3/5" line: the rank is shown above)
    local out={}
    for _,s in ipairs(lines) do if not s:match("^Rank %d+ */ *%d+$") then out[#out+1]=s end end
    return table.concat(out,"\n")
end
-- the talent's description: this rank's, and the next rank's
function talents:describe(t)
    if t.entry then
        local now=t.rank>0 and self:rankText(t.entry,t.rank)
        local nxt=t.rank<t.max and self:rankText(t.entry,t.rank+1)
        if now or nxt then
            local parts={}
            if now then parts[#parts+1]=now end
            if nxt then parts[#parts+1]=(now and "|cffd9b55aNext rank:|r\n" or "")..nxt end
            return table.concat(parts,"\n\n")
        end
    end
    if t.spell then
        local d=C_Spell and C_Spell.GetSpellDescription and txt(call(C_Spell.GetSpellDescription,t.spell))
        if d and d~="" then return d end
    end
    local tip=self.tip
    tip:SetOwner(UIParent,"ANCHOR_NONE"); tip:ClearLines()
    if not pcall(tip.SetTalent,tip,t.tab,t.index) then return "" end
    local lines={}
    for i=2,tip:NumLines() do
        local fs=_G["ThorCompanionTalentTipTextLeft"..i]
        local s=fs and txt(fs:GetText())
        if s and s~="" then lines[#lines+1]=s end
    end
    tip:Hide()
    return table.concat(lines,"\n")
end
function talents:refresh()
    -- the classic calls when they answer, else the trait tree
    local classic=(num(call(GetNumTalents,1)) or 0)>0
    if not classic then self.trait=self.trait or self:readTrait() else self.trait=nil end
    local tr=self.trait
    local tabs=tr and #tr.tabs or num(call(GetNumTalentTabs)) or 0
    for i,t in ipairs(self.tabs) do
        if i<=tabs then
            local name,spent
            if tr then name,spent=tr.tabs[i].name,tr.tabs[i].spent
            else
                local _
                name,_,spent=call(GetTalentTabInfo,i)
                -- (newer clients give id first, then name)
                if type(name)=="number" then local _,n2,_,_,sp=call(GetTalentTabInfo,i); name,spent=n2,sp end
            end
            t.l:SetText(txt(name,"Tree "..i).."  "..tostring(num(spent) or 0))
            if i==self.tab then t.bg:SetColorTexture(.13,.27,.35,1) else t.bg:SetColorTexture(.105,.13,.16,1) end
            t.b:Show()
        else t.b:Hide() end
    end
    self.points:SetText(self:unspent().." points left")
    local tab=math.min(self.tab,math.max(1,tabs))
    local shown=0
    local found
    local rows={}
    if tr then
        for i,t in ipairs(tr.byTab[tab] or {}) do rows[i]={t.name,t.icon,t.tier,t.column,t.rank,t.max,nil,t.meets,t} end
    else
        for i=1,(num(call(GetNumTalents,tab)) or 0) do rows[i]={call(GetTalentInfo,tab,i)} end
    end
    if tr then self.applyBtn:SetShown(tr.staged); self.undoBtn:SetShown(tr.staged)
    else self.applyBtn:Hide(); self.undoBtn:Hide() end
    for i,row in ipairs(rows) do
        local name,icon,tier,column,rank,maxRank,_,meets,node=unpack(row,1,9)
        if name and shown<#self.cells then
            shown=shown+1
            local b=self.cells[shown]
            b:ClearAllPoints(); b:SetPoint("TOPLEFT",(num(column) or 1)*CELL-CELL+4,-32-((num(tier) or 1)-1)*CELL)
            b.icon:SetTexture(icon)
            local r,m=num(rank) or 0,num(maxRank) or 1
            b.icon:SetDesaturated(r==0 and not meets)
            b.rank:SetText(r.."/"..m)
            b.rank:SetTextColor(r>=m and .91 or .3,r>=m and .76 or .95,r>=m and .29 or .4)
            b.talent={tab=tab,index=i,name=txt(name),rank=r,max=m,meets=meets,
                node=node and node.node,entry=node and node.entry,spell=node and node.spell,choice=node and node.choice}
            if self.sel and self.sel.tab==tab and self.sel.index==i then found=b.talent end
            b.bg:SetColorTexture((self.sel and self.sel.index==i and self.sel.tab==tab) and .4 or .13,(self.sel and self.sel.index==i and self.sel.tab==tab) and .33 or .16,.2,1)
            b:Show()
        end
    end
    for i=shown+1,#self.cells do self.cells[i]:Hide() end
    self.sel=found
    local t=self.sel
    if t then
        self.dName:SetText(t.name); self.dRank:SetText("Rank "..t.rank.." / "..t.max..((t.node and not t.meets) and "  ·  locked" or ""))
        self.dText:SetText(self:describe(t))
        self.learnBtn:SetShown(t.rank<t.max)
    else
        self.dName:SetText("Tap a talent"); self.dRank:SetText(""); self.dText:SetText(""); self.learnBtn:Hide()
    end
    self.status:SetText(self.msg or "")
    self.msg=nil
end
C.register("talents","Talents",talents,true)
followFrame("talents",{"TalentFrame","PlayerTalentFrame","ClassTalentFrame","PlayerSpellsFrame.TalentsFrame"})
redraw("CHARACTER_POINTS_CHANGED","PLAYER_TALENT_UPDATE","SPELLS_CHANGED")

-- The Character tab's header: Talents and Spellbook open straight away,
-- without the game's window (any tab takes you back)
function C.windowButtons(frame)
    for i,d in ipairs({{"Professions","professions"},{"Spellbook","spellbook"},{"Talents","talents"}}) do
        local b,_,l=C.button(frame,d[1],i==1 and 104 or 96,26,function()
            local cur=C.currentPage and C.currentPage()
            if cur~=d[2] then back[d[2]]=cur end
            if C.selectPage then C.selectPage(d[2],true) end
        end)
        b:SetPoint("BOTTOMRIGHT",frame,"TOPRIGHT",-(3-i)*100-50,14)
        l:SetFont(STANDARD_TEXT_FONT,13,"")
    end
end
