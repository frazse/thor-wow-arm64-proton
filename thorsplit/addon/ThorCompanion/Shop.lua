-- Vendor and class trainer on the second screen. Each opens by itself
-- with the game's own window (talking to the NPC) and goes back to the
-- page you were on when it closes. They have no tab of their own.
--   Shop:    what's for sale (Buy / Buy back), Repair all, your bags.
--   Trainer: what you can learn (cost, level), Train.
local _,C=...
local function txt(v,f) return C.text(v,f) end
local function num(v) return C.number(v) end
local money=C.money
local function call(fn,...)
    if type(fn)~="function" then return end
    local r={pcall(fn,...)}
    if r[1] then return unpack(r,2,table.maxn(r)) end
end
local QUALITY={[0]={.62,.62,.62},{1,1,1},{.12,1,0},{0,.44,.87},{.64,.21,.93},{1,.5,0}}

-- A list of rows (two columns, three on a wide screen) on the left, a detail
-- panel on the right.
local LISTW,DETX,DETW,ROWH=372,380,196,44
local function listPage(spec)
    local page={offset=0,sel=nil,mode=spec.modes and spec.modes[1] and spec.modes[1][1] or nil}
    function page:build(frame)
        self.modeBtns={}
        local wide=C.pageExtra()
        local cols=wide>=189 and 3 or 2
        local more=(cols-2)*189
        local LISTW,DETX,DETW=LISTW+more,DETX+more,DETW+wide-more
        self.cols,self.per,self.detW=cols,cols*6,DETW
        local x=0
        if spec.dynamicModes then
            -- (tabs that change: up to 5, labelled at each redraw)
            self.dyn={}
            for i=1,5 do
                local b,bg,l=C.button(frame,"",88,26,function()
                    local m=self.dynList and self.dynList[i]
                    if m then self.mode=m[1]; self.offset=0; self.sel=nil; C.refresh() end
                end)
                b:SetPoint("TOPLEFT",(i-1)*92,0)
                l:SetFont(STANDARD_TEXT_FONT,12,"")
                self.dyn[i]={b=b,bg=bg,l=l}
            end
            x=5*92
        end
        for _,m in ipairs(spec.modes or {}) do
            local b,bg,l=C.button(frame,m[2],96,26,function() self.mode=m[1]; self.offset=0; self.sel=nil; C.refresh() end)
            b:SetPoint("TOPLEFT",x,0); x=x+100
            l:SetFont(STANDARD_TEXT_FONT,13,"")
            self.modeBtns[m[1]]=bg
        end
        for _,a in ipairs(spec.top or {}) do
            local b,bg,l=C.button(frame,a.label,a.w or 110,26,function() a.fn(self) C.refresh() end)
            b:SetPoint("TOPLEFT",x,0); x=x+(a.w or 110)+4
            l:SetFont(STANDARD_TEXT_FONT,12,"")
            a.labelFS=l
        end
        self.prev=C.button(frame,"Prev",54,26,function() self.offset=math.max(0,self.offset-self.per); C.refresh() end)
        self.prev:SetPoint("TOPRIGHT",-58,0)
        self.next=C.button(frame,"Next",54,26,function() self.offset=self.offset+self.per; C.refresh() end)
        self.next:SetPoint("TOPRIGHT",0,0)
        self.rows={}
        local cw=math.floor((LISTW-(cols-1)*6)/cols)
        self.cw=cw
        for i=1,self.per do
            local col,row=(i-1)%cols,math.floor((i-1)/cols)
            local r=CreateFrame("Button",nil,frame)
            r:SetSize(cw,ROWH); r:SetPoint("TOPLEFT",col*(cw+6),-32-row*(ROWH+4))
            r:RegisterForClicks("AnyUp")
            r.bg=C.chromeFill(r,"row")
            r.icon=r:CreateTexture(nil,"ARTWORK"); r.icon:SetSize(36,36); r.icon:SetPoint("LEFT",4,0)
            r.icon:SetTexCoord(.08,.92,.08,.92)
            r.name=C.label(r,12,{.92,.95,.98}); r.name:SetPoint("TOPLEFT",46,-5); r.name:SetWidth(cw-50); r.name:SetJustifyH("LEFT")
            if r.name.SetWordWrap then r.name:SetWordWrap(false) end
            r.sub=C.label(r,11,{.62,.69,.75}); r.sub:SetPoint("TOPLEFT",46,-24); r.sub:SetWidth(cw-50); r.sub:SetJustifyH("LEFT")
            if r.sub.SetWordWrap then r.sub:SetWordWrap(false) end
            r.count=C.label(r,10,{1,1,1}); r.count:SetPoint("BOTTOMRIGHT",r.icon,"BOTTOMRIGHT",-1,1)
            local index=i
            r:SetScript("OnClick",function() local e=self.entries and self.entries[self.offset+index]; if e then self.sel=e.key; C.refresh() end end)
            self.rows[i]=r
        end
        local d=CreateFrame("Frame",nil,frame)
        d:SetPoint("TOPLEFT",DETX,-32); d:SetSize(DETW,288)
        C.windowSection(d,51)
        self.dIcon=d:CreateTexture(nil,"ARTWORK"); self.dIcon:SetSize(40,40); self.dIcon:SetPoint("TOPLEFT",8,-8)
        self.dIcon:SetTexCoord(.08,.92,.08,.92)
        self.dName=C.label(d,13,{.92,.95,.98}); self.dName:SetPoint("TOPLEFT",54,-8); self.dName:SetWidth(DETW-62); self.dName:SetJustifyH("LEFT")
        if self.dName.SetMaxLines then self.dName:SetMaxLines(2) end
        self.dInfo=C.label(d,11,{.75,.8,.84}); self.dInfo:SetPoint("TOPLEFT",8,-56); self.dInfo:SetWidth(DETW-16); self.dInfo:SetJustifyH("LEFT")
        if self.dInfo.SetJustifyV then self.dInfo:SetJustifyV("TOP") end
        if self.dInfo.SetWordWrap then self.dInfo:SetWordWrap(true) end
        self.dActs={}
        for i,a in ipairs(spec.actions) do
            local b,bg,l
            if a.secure then
                -- (casting is only allowed from the game's secure buttons)
                b=CreateFrame("Button",a.secure,d,"SecureActionButtonTemplate")
                b:SetSize(DETW-16,30)
                b:RegisterForClicks("AnyUp"); b:SetAttribute("useOnKeyDown",false)
                bg=C.fill(b,.12,.29,.21)
                l=C.label(b,13,{.79,.96,.85}); l:SetPoint("CENTER"); l:SetJustifyH("CENTER"); l:SetText(a.label)
                C.dress(bg,"red",l); bg:SetColorTexture(.12,.29,.21,1)
                b:SetScript("OnEnter",function() bg:SetColorTexture(.17,.38,.28,1) end)
                b:SetScript("OnLeave",function() bg:SetColorTexture(.12,.29,.21,1) end)
                b:HookScript("OnClick",function()
                    local e=self:current()
                    if e and a.fn then self.msg=a.fn(e,self) end
                    C.refresh()
                end)
            else
                b,bg,l=C.button(d,a.label,DETW-16,30,function()
                    local e=self:current()
                    if e then self.msg=a.fn(e,self) end
                    C.refresh()
                end)
            end
            b:SetPoint("BOTTOMLEFT",8,8+(#spec.actions-i)*36)
            l:SetFont(STANDARD_TEXT_FONT,13,"")
            if a.color then bg:SetColorTexture(a.color[1],a.color[2],a.color[3],1) end
            self.dActs[i]={b=b,bg=bg,l=l,a=a,up=#spec.actions-i+1}
        end
        self.status=C.label(frame,12,{.75,.8,.84}); self.status:SetPoint("BOTTOMLEFT",2,2); self.status:SetWidth(LISTW); self.status:SetJustifyH("LEFT")
        -- drag the list up / down to scroll
        frame:EnableMouse(true)
        frame:SetScript("OnMouseWheel",function(_,delta) self.offset=math.max(0,self.offset-delta*2); C.refresh() end)
        if frame.EnableMouseWheel then frame:EnableMouseWheel(true) end
    end
    function page:current()
        for _,e in ipairs(self.entries or {}) do if e.key==self.sel then return e end end
    end
    function page:refresh()
        if self.dyn then
            self.dynList=spec.dynamicModes() or {}
            local known=false
            for _,m in ipairs(self.dynList) do if m[1]==self.mode then known=true end end
            if not known then self.mode=self.dynList[1] and self.dynList[1][1] or nil end
            for i,d in ipairs(self.dyn) do
                local m=self.dynList[i]
                if m then
                    d.l:SetText(m[2]); d.b:Show()
                    if m[1]==self.mode then C.chrome(d.bg,"active") else C.chrome(d.bg,"choice") end
                else d.b:Hide() end
            end
        end
        for m,bg in pairs(self.modeBtns) do
            if m==self.mode then C.chrome(bg,"active") else C.chrome(bg,"choice") end
        end
        for _,a in ipairs(spec.top or {}) do if a.text and a.labelFS then a.labelFS:SetText(a.text()) end end
        local entries=spec.read(self.mode) or {}
        self.entries=entries
        local per=self.per
        if self.offset>=#entries then self.offset=math.max(0,#entries-(#entries%per==0 and per or #entries%per)) end
        if self.offset<0 then self.offset=0 end
        if not self:current() then self.sel=entries[1] and entries[1].key or nil end
        for i,r in ipairs(self.rows) do
            local e=entries[self.offset+i]
            if e then
                r.icon:SetTexture(e.icon); r.icon:SetDesaturated(e.dim and true or false)
                local q=QUALITY[e.quality or 1] or QUALITY[1]
                r.name:SetText(e.name); r.name:SetTextColor(q[1],q[2],q[3])
                if e.dim then r.name:SetTextColor(.6,.6,.6) end
                r.sub:SetText(e.sub or "")
                r.count:SetText((e.count or 0)>1 and e.count or "")
                local s=e.key==self.sel
                C.chrome(r.bg,s and "rowSelected" or "row")
                r:Show()
            else r:Hide() end
        end
        self.prev:SetShown(self.offset>0)
        self.next:SetShown(self.offset+per<#entries)
        local e=self:current()
        self.dIcon:SetTexture(e and e.icon or nil)
        self.dName:SetText(e and e.name or (spec.empty or "Nothing here"))
        local shown=0
        for _,x in ipairs(self.dActs) do
            local show=e and (not x.a.show or x.a.show(e,self))
            -- (a secure button stays as it is in combat)
            if not x.a.secure then x.b:SetShown(show and true or false)
            elseif not InCombatLockdown() then
                if show then x.a.set(x.b,e) end
                x.b:SetShown(show and true or false)
            else show=x.b:IsShown() end
            -- (each button keeps its place, counted from the bottom)
            if show then shown=math.max(shown,x.up); if x.a.label2 then x.l:SetText(x.a.label2(e)) end end
        end
        -- what it does, in the game's words, as far as there's room
        local info=e and e.info or ""
        if e and e.tip and C.tooltipLines then
            local text,rank=C.tooltipLines(e.tip)
            if rank~="" and not info:find(rank,1,true) then info=rank.."\n"..info end
            if text~="" then info=info.."\n\n"..text
            elseif self.asked~=e.key..e.name and C_Timer then
                -- (the game may still be fetching it: one more look)
                self.asked=e.key..e.name
                C_Timer.After(.6,function() C.refresh() end)
            end
        end
        self.dInfo:SetHeight(288-56-10-shown*36)
        self.dInfo:SetText(info)
        self.status:SetText(self.msg or (spec.status and spec.status(self) or ""))
        self.msg=nil
    end
    return page
end

C.listPage=listPage

---------------------------------------------------------------------------
-- Vendor
---------------------------------------------------------------------------
local function merchantRead(mode)
    local out={}
    if mode=="buyback" then
        for i=1,(num(call(GetNumBuybackItems)) or 0) do
            local name,icon,price,qty=call(GetBuybackItemInfo,i)
            if name then
                out[#out+1]={key="b"..i,index=i,name=txt(name),icon=icon,count=num(qty),sub=money(price),
                    info="Buy it back for "..money(price),price=num(price),
                    tip=function(t) t:SetBuybackItem(i) end}
            end
        end
        return out
    end
    local M=C_MerchantFrame
    local count=num(call(GetMerchantNumItems)) or (M and num(call(M.GetNumItems))) or 0
    for i=1,count do
        local name,icon,price,stack,avail,purchasable,usable
        if M and M.GetItemInfo then
            local info=call(M.GetItemInfo,i)
            if type(info)=="table" then
                name,icon,price,stack,avail,purchasable,usable=info.name,info.texture,info.price,info.stackCount,info.numAvailable,info.isPurchasable,info.isUsable
            end
        end
        if not name and GetMerchantItemInfo then
            name,icon,price,stack,avail,purchasable,usable=call(GetMerchantItemInfo,i)
        end
        if name then
            local link=call(GetMerchantItemLink,i)
            local quality=link and select(3,call(C_Item and C_Item.GetItemInfo or GetItemInfo,link))
            local per=(num(stack) or 1)>1 and (" for "..stack) or ""
            local left=(num(avail) or -1)>=0 and ("  ·  "..avail.." left") or ""
            out[#out+1]={key="m"..i,index=i,name=txt(name),icon=icon,count=num(stack),quality=num(quality),
                sub=money(price)..per..left,price=num(price),stack=num(stack) or 1,
                dim=(usable==false) or (purchasable==false),
                info=money(price)..per..((usable==false) and "\n|cffff5050You can't use this.|r" or "")..left,link=link,
                tip=function(t) t:SetMerchantItem(i) end}
        end
    end
    return out
end
local function buy(e,n)
    if e.price and GetMoney and e.price*(n or 1)>GetMoney() then return "Not enough money." end
    call(BuyMerchantItem,e.index,n)
    return "Bought "..e.name..((n or 1)>1 and (" x"..n) or "")
end
local shop=listPage({
    modes={{"buy","For sale"},{"buyback","Buy back"}},
    top={
        {label="Repair all",w=120,fn=function(p)
            local cost,can=call(GetRepairAllCost)
            if not call(CanMerchantRepair) then p.msg="This vendor can't repair." return end
            if not (num(cost) and cost>0) then p.msg="Nothing to repair." return end
            call(RepairAllItems); p.msg="Repaired for "..money(cost)
        end,text=function()
            local cost=num(call(GetRepairAllCost)) or 0
            return (call(CanMerchantRepair) and cost>0) and ("Repair "..money(cost)) or "Repair all"
        end},
        {label="Your bags",w=96,fn=function() if C.selectPage then C.selectPage("bags",true) end end},
    },
    read=merchantRead,
    empty="This vendor sells nothing",
    actions={
        {label="Buy",label2=function(e) return e.index and e.key:sub(1,1)=="b" and "Buy back" or ("Buy  ·  "..money(e.price)) end,
            fn=function(e,p) if p.mode=="buyback" then call(BuybackItem,e.index) return "Bought back "..e.name end return buy(e,1) end},
        {label="Buy 5",show=function(e,p) return p.mode=="buy" and (e.stack or 1)==1 end,fn=function(e) return buy(e,5) end},
        {label="Buy a stack",show=function(e,p) return p.mode=="buy" and (e.stack or 1)==1 end,fn=function(e)
            local max=e.link and select(8,call(C_Item and C_Item.GetItemInfo or GetItemInfo,e.link))
            return buy(e,num(max) or 20)
        end},
    },
    status=function() return "Your gold: "..money(GetMoney and GetMoney() or 0) end,
})
C.register("shop","Vendor",shop,true)

---------------------------------------------------------------------------
-- Class and profession trainers
---------------------------------------------------------------------------
local STATE={available=true,unavailable=true,used=true,header=true}
local trainerResetting=false
local function ensureTrainerVisible()
    if trainerResetting then return end
    trainerResetting=true
    local changed=false
    if GetTrainerServiceTypeFilter and SetTrainerServiceTypeFilter then
        for _,f in ipairs({"available","unavailable","used"}) do
            local ok,on=pcall(GetTrainerServiceTypeFilter,f)
            if ok and (on==false or on==0) then
                pcall(SetTrainerServiceTypeFilter,f,1)
                changed=true
            end
        end
    end
    if ExpandTrainerSkillLine and GetNumTrainerServices and GetTrainerServiceInfo then
        for i=1,(num(call(GetNumTrainerServices)) or 0) do
            local _,rank,kind,expanded=call(GetTrainerServiceInfo,i)
            if STATE[rank] then kind,expanded=rank,kind end
            if kind=="header" and expanded==false then
                pcall(ExpandTrainerSkillLine,0)
                changed=true
                break
            end
        end
    end
    trainerResetting=false
    return changed
end
function C.dumpTrainerServices()
    local say=function(t) DEFAULT_CHAT_FRAME:AddMessage("|cff7fd4f5ThorCompanion|r "..t) end
    local n=num(call(GetNumTrainerServices)) or 0
    local fa=GetTrainerServiceTypeFilter and call(GetTrainerServiceTypeFilter,"available")
    local fu=GetTrainerServiceTypeFilter and call(GetTrainerServiceTypeFilter,"unavailable")
    local fk=GetTrainerServiceTypeFilter and call(GetTrainerServiceTypeFilter,"used")
    say(("Trainer services=%d filters(avail=%s unavail=%s used=%s)"):format(n,tostring(fa),tostring(fu),tostring(fk)))
    for i=1,n do
        local name,rank,kind,exp=call(GetTrainerServiceInfo,i)
        local cost=num(call(GetTrainerServiceCost,i)) or 0
        local req=num(call(GetTrainerServiceLevelReq,i)) or 0
        say(("%d: name=%s rank=%s kind=%s exp=%s cost=%d req=%d"):format(i,tostring(name),tostring(rank),tostring(kind),tostring(exp),cost,req))
    end
end
local function buyTrainer(index)
    if SelectTrainerService then call(SelectTrainerService,index) end
    return call(BuyTrainerService,index)
end
local function trainerRead(mode)
    local out={}
    local guide=C.professionGuideRecipes and C.professionGuideRecipes() or {}
    local level=UnitLevel("player") or 1
    for i=1,(num(call(GetNumTrainerServices)) or 0) do
        -- (older versions of the game: name, rank, state; newer: name, state)
        local name,rank,kind=call(GetTrainerServiceInfo,i)
        if STATE[rank] then rank,kind=nil,rank end
        if name and kind~="header" and (mode=="all" or kind=="available") then
            local cost=num(call(GetTrainerServiceCost,i)) or 0
            local req=num(call(GetTrainerServiceLevelReq,i)) or 0
            local icon=call(GetTrainerServiceIcon,i)
            local subName=txt(rank)
            local brackets=guide[txt(name):lower()]
            local marker=brackets and "|cff83dcf5Leveling guide|r" or nil
            local line=money(cost)..(req>level and ("  ·  |cffff5050level "..req.."|r") or (req>0 and ("  ·  level "..req) or ""))
            out[#out+1]={key="t"..i,index=i,name=txt(name)..(subName~="" and (" ("..subName..")") or ""),icon=icon,
                sub=marker and (marker.."  ·  "..line) or line,price=cost,dim=kind~="available",
                tip=function(t) t:SetTrainerService(i) end,
                info=(marker and (marker.."  ·  "..table.concat(brackets,", ").."\n") or "")
                    ..(kind=="available" and "You can learn this." or kind=="used" and "Already known." or "Not yet: "..(req>level and ("needs level "..req) or "needs an earlier rank or skill"))
                    .."\n"..money(cost)}
        end
    end
    return out
end
local trainer=listPage({
    modes={{"available","Can learn"},{"all","All"}},
    top={
        {label="Train all",w=110,fn=function(p)
            local avail=trainerRead("available")
            local n,spent=0,0
            for idx=#avail,1,-1 do
                local e=avail[idx]
                if GetMoney() >= spent+(e.price or 0) then buyTrainer(e.index); n=n+1; spent=spent+(e.price or 0) end
            end
            p.msg=n>0 and ("Learned "..n.." for "..money(spent)) or "Nothing you can afford."
        end},
    },
    read=trainerRead,
    empty="Nothing to learn here right now",
    actions={
        {label="Train",label2=function(e) return "Train  ·  "..money(e.price) end,show=function(e) return not e.dim end,
            fn=function(e)
                if e.price and GetMoney() < e.price then return "Not enough money." end
                buyTrainer(e.index); return "Learned "..e.name
            end},
    },
    status=function() return "Your gold: "..money(GetMoney and GetMoney() or 0) end,
})
C.register("trainer","Trainer",trainer,true)

---------------------------------------------------------------------------
-- Open with the game's windows, back to where you were when they close
---------------------------------------------------------------------------
local back
local ev=CreateFrame("Frame")
for _,e in ipairs({"MERCHANT_SHOW","MERCHANT_CLOSED","MERCHANT_UPDATE","TRAINER_SHOW","TRAINER_CLOSED","TRAINER_UPDATE","PLAYER_MONEY","BAG_UPDATE_DELAYED"}) do pcall(ev.RegisterEvent,ev,e) end
ev:SetScript("OnEvent",function(_,event)
    if event=="MERCHANT_SHOW" or event=="TRAINER_SHOW" then
        local id=event=="MERCHANT_SHOW" and "shop" or "trainer"
        local cur=C.currentPage and C.currentPage()
        if cur~="shop" and cur~="trainer" then back=cur end
        local p=id=="shop" and shop or trainer
        p.offset=0; p.sel=nil; p.mode=id=="shop" and "buy" or "available"
        if event=="TRAINER_SHOW" then
            ensureTrainerVisible()
            C_Timer.After(0,function()
                if ensureTrainerVisible() and C.refresh then C.refresh() end
            end)
            if C.hideGameFrames then
                C.hideGameFrames()
                C_Timer.After(0,C.hideGameFrames)
            end
        end
        C.openLater(id)
    elseif event=="MERCHANT_CLOSED" or event=="TRAINER_CLOSED" then
        C.cancelOpen(event=="MERCHANT_CLOSED" and "shop" or "trainer")
        if event=="TRAINER_CLOSED" and C.refreshProfessionsAfterTrainer then C.refreshProfessionsAfterTrainer() end
        local cur=C.currentPage and C.currentPage()
        if (cur=="shop" or cur=="trainer" or cur=="bags") and back and C.selectPage then C.selectPage(back,true) end
        back=nil
        if event=="TRAINER_CLOSED" and C.hideGameFrames then C_Timer.After(0,C.hideGameFrames) end
    else
        if event=="TRAINER_UPDATE" then
            ensureTrainerVisible()
            if C.hideGameFrames then
                C.hideGameFrames()
                C_Timer.After(0,C.hideGameFrames)
            end
        end
        if C.refresh then C.refresh() end
    end
end)
