-- An independent touchscreen inventory. Only explicitly clicked, unprotected
-- pickup/split operations are performed here. Use and equip go through the
-- game's own secure buttons.
local _, C = ...
local inv={index=1,pages=1,filter=1,sort=1,query="",amount=1,offset=0}
local filters={"All","Gear","Usable","Quest","Trade","Junk","Other","Empty"}
local sections={[2]="Equipment",[3]="Consumables",[4]="Quest items",[5]="Trade goods",[6]="Junk",[7]="Other items",[8]="Empty slots"}
local tagColors={[2]={.52,.72,.95},[3]={.64,.86,.48},[4]={1,.78,.34},[5]={.79,.66,.92},[6]={.68,.7,.74},[7]={.71,.78,.83},[8]={.5,.55,.6}}
local sorts={"Sections","Name","Quality","Bag"}
local VIEW_HEIGHT=324
local SLOT,STEP,COLS,GRID_W=44,49,6,294
-- Wide screen: how much more room the grid has (set by build); the sections
-- stand in two columns then, one section alone fills the width.
local EXTRA=0
local SWIPE_GAIN=1.65
local typeCache={}
local function clamp(v,low,high) return math.max(low,math.min(high,v)) end
local fallbackColors={
    [0]={.55,.55,.55},[1]={.86,.86,.86},[2]={.2,.8,.25},
    [3]={.25,.5,1},[4]={.65,.3,.92},[5]={1,.55,.12},[6]={.9,.8,.55},
}
local function color(q)
    local r=ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if r then return r.r,r.g,r.b end
    return unpack(fallbackColors[q] or fallbackColors[1])
end
-- Class/subclass IDs are the client's taxonomy (KroGamepadBags 5.2.1
-- uses the same IDs). Keep the touch filters broad, with detailed sections.
local usableGroups={[1]="Potions",[2]="Elixirs & flasks",[3]="Elixirs & flasks",[4]="Scrolls",
    [5]="Food & drink",[6]="Enhancements",[7]="Bandages",[15]="Enhancements"}
local tradeGroups={[1]="Engineering",[2]="Engineering",[3]="Engineering",[5]="Cloth",
    [6]="Leather",[7]="Metal & stone",[8]="Cooking",[9]="Herbs",[10]="Elemental",[12]="Enchanting"}
local function questAPI(id)
    local ps=_G.Polestar
    local fn=ps and ((ps.API and ps.API.IsItemNeeded) or (ps.QuestDB and ps.QuestDB.IsItemNeeded))
    if id and type(fn)=="function" then
        local ok,needed=pcall(fn,id)
        return ok and C.readable(needed) and needed==true
    end
    return false
end
local objectiveIDs,objectiveNames,objectivesAt={},{}
local function scanObjectives()
    objectivesAt=GetTime and GetTime() or 0
    objectiveIDs,objectiveNames={},{}
    local q=C_QuestLog
    if not (q and q.GetNumQuestLogEntries and q.GetInfo) then return end
    local ok,n=pcall(q.GetNumQuestLogEntries)
    n=ok and C.number(n) or 0
    for i=1,n or 0 do
        local success,info=pcall(q.GetInfo,i)
        if success and C.readable(info) and type(info)=="table" and not info.isHeader then
            local id=C.number(info.questID)
            if GetQuestLogSpecialItemInfo then
                local good,link=pcall(GetQuestLogSpecialItemInfo,i)
                local itemID=good and tonumber(C.text(link):match("item:(%d+)"))
                if itemID then objectiveIDs[itemID]=true end
            end
            if id and q.GetQuestObjectives then
                local good,goals=pcall(q.GetQuestObjectives,id)
                if good and C.readable(goals) and type(goals)=="table" then
                    for _,goal in ipairs(goals) do
                        if C.text(goal.type)=="item" then
                            local itemID=C.number(goal.itemID)
                            if itemID then objectiveIDs[itemID]=true end
                            local str=C.text(goal.text):gsub("%s*%b()%s*$","")
                            local name=str:match("^(.-):%s*%d+%s*/%s*%d+%s*$") or str:match("^%s*%d+%s*/%s*%d+%s+(.+)$")
                            if name and name~="" then objectiveNames[name:lower()]=true end
                        end
                    end
                end
            end
        end
    end
end
local function readSlot(bag,slot)
    local api=C_Container
    local item=api and api.GetContainerItemInfo and api.GetContainerItemInfo(bag,slot)
    local o={bag=bag,slot=slot,key=bag..":"..slot}
    if not item then return o end
    o.link=C.text(item.hyperlink)
    o.id=C.number(item.itemID) or tonumber(o.link:match("item:(%d+)"))
    o.count=C.number(item.stackCount) or 1
    o.quality=C.number(item.quality) or 1
    o.icon=item.iconFileID
    o.locked=item.isLocked
    o.occupied=true
    o.name=o.link:match("|h%[(.-)%]|h") or ("Item "..C.text(o.id,"?"))
    -- The link/ID can arrive before the item cache. Avoid permanently caching
    -- an unresolved type; use the full API as a fallback on older clients.
    local meta=o.id and typeCache[o.id]
    if (not meta or meta.bind==nil) and o.id then
        local instant=C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
        local ok,_,kind,sub,equip,icon,class,subclass
        if instant then ok,_,kind,sub,equip,icon,class,subclass=pcall(instant,o.id) end
        meta={kind=ok and C.text(kind) or "",sub=ok and C.text(sub) or "",
              equip=ok and C.text(equip) or "",class=ok and C.number(class) or nil,subclass=ok and C.number(subclass) or nil,icon=ok and icon or nil}
        do
            local full=C_Item and C_Item.GetItemInfo or GetItemInfo
            if full then
                local good,name,_,_,_,_,k,s,_,e,i,_,c,sc,bind=pcall(full,o.id)
                if good then
                    meta.name=C.text(name); meta.class=meta.class or C.number(c)
                    meta.subclass=meta.subclass or C.number(sc); meta.bind=C.number(bind)
                    if meta.kind=="" then meta.kind=C.text(k) end
                    if meta.sub=="" then meta.sub=C.text(s) end
                    if meta.equip=="" then meta.equip=C.text(e) end
                    meta.icon=meta.icon or i
                end
            end
        end
        if meta.class~=nil then typeCache[o.id]=meta end
    end
    if meta then
        o.kind,o.sub,o.equip,o.class,o.subclass,o.bind=meta.kind,meta.sub,meta.equip,meta.class,meta.subclass,meta.bind
        o.icon=o.icon or meta.icon
        if o.link=="" and meta.name and meta.name~="" then o.name=meta.name end
    end
    local quest=api.GetContainerItemQuestInfo
    if quest then
        local ok,q,id=pcall(quest,bag,slot)
        if ok and C.readable(q) then
            if type(q)=="table" then
                o.quest=C.readable(q.isQuestItem) and q.isQuestItem==true
                o.quest=o.quest or (C.number(q.questID) or 0)>0
            else o.quest=q==true or (C.number(id) or 0)>0 end
        end
    end
    o.needed=questAPI(o.id) or (o.id and objectiveIDs[o.id]) or objectiveNames[o.name:lower()] or false
    o.questIcon=o.needed or o.quest==true or o.class==12 or o.bind==4
    return o
end
local function keepSet()
    if not C.db then return nil end
    C.db.keepItems=C.db.keepItems or {}
    return C.db.keepItems
end
-- Polestar has junk and keep marks of its own (by item id) and sells its
-- junk and the greys at a vendor. Ours and its are kept the same, through
-- its functions while the game runs: Marks.Get / Set / Protected.
local function polestar(part,fn,...)
    local ps=rawget(_G,"Polestar")
    local q=type(ps)=="table" and rawget(ps,"QoL")
    local t=type(q)=="table" and (part and q[part] or not part and q)
    if type(t)~="table" or type(t[fn])~="function" then return nil end
    local ok,v=pcall(t[fn],...)
    if ok then return v end
end
local function isKeep(id)
    local s=id and keepSet()
    return (s and (s[id]==true or polestar("Marks","Get",id)=="keep")) or false
end
local function toggleKeep(o)
    if not (o and o.occupied and o.id) then return false end
    local s=keepSet()
    if not s then return false end
    local on=not isKeep(o.id)
    s[o.id]=on or nil
    polestar("Marks","Set",o.id,on and "keep" or nil)
    return on
end
C.isKeepItem=isKeep
-- Marked as junk. "of the Bear" and "of the Owl" share an item id, so the
-- suffix counts too: marking one doesn't sell the other.
local function junkKey(o)
    -- (second result: it has a suffix, which Polestar's marks can't tell)
    local suffix=(o.link or ""):match("item:%d+:[^:]*:[^:]*:[^:]*:[^:]*:[^:]*:(%-?%d+)")
    if suffix and suffix~="0" then return o.id..":"..suffix,true end
    return tostring(o.id),false
end
-- nil, "once" (what's in the bags now: the mark goes with the last of it) or
-- "always" (new ones too). Polestar's own junk mark is an "always".
local function markOf(o)
    if not o.id then return nil end
    local v=C.db and C.db.junkItems and C.db.junkItems[(junkKey(o))]
    if v==true or polestar("Marks","Get",o.id)=="junk" then return "always" end
    return v=="once" and "once" or nil
end
local function isMarked(o) return markOf(o)~=nil end
local function setMarked(o,mode)
    C.db.junkItems=C.db.junkItems or {}
    local key,suffixed=junkKey(o)
    local on=mode=="always"
    C.db.junkItems[key]=on and true or mode=="once" and "once" or nil
    if on and not suffixed then polestar("Marks","Set",o.id,"junk")
    elseif not on and polestar("Marks","Get",o.id)=="junk" then polestar("Marks","Set",o.id,nil) end
end
-- "Once" marks whose items have left the bags, however they went. (Not
-- while nothing can be read: the bags are empty for a moment at login.)
local bagsReady=false
local function dropSpentMarks()
    local marks=C.db and C.db.junkItems
    local any=false
    for _,v in pairs(marks or {}) do if v=="once" then any=true break end end
    local api=C_Container
    if not (any and bagsReady and api and api.GetContainerItemInfo) then return end
    local have,seen={},false
    for bag=0,(NUM_BAG_SLOTS or 4)+(NUM_REAGENTBAG_SLOTS or 0) do
        for slot=1,(C.number(api.GetContainerNumSlots(bag)) or 0) do
            local info=api.GetContainerItemInfo(bag,slot)
            if info then
                seen=true
                local id=C.number(info.itemID)
                if id then have[(junkKey({id=id,link=C.text(info.hyperlink)}))]=true end
            end
        end
    end
    if not seen then return end
    for key,v in pairs(marks) do if v=="once" and not have[key] then marks[key]=nil end end
end
-- a later step of Polestar's guide needs it
local function guideNeeds(id) return polestar("Marks","Protected",id)==true end
-- Marks made here before Polestar had them (or before it was installed).
local function shareMarks()
    if not C.db then return end
    for id in pairs(C.db.keepItems or {}) do
        if polestar("Marks","Get",id)==nil then polestar("Marks","Set",id,"keep") end
    end
    for key,v in pairs(C.db.junkItems or {}) do
        local id=v==true and tonumber(key)
        if id and polestar("Marks","Get",id)==nil then polestar("Marks","Set",id,"junk") end
    end
end
local function isQuestItem(id,name,class,bind)
    if id and questAPI(id) then return true end
    if class==12 or bind==4 then return true end
    if not objectivesAt or (GetTime and GetTime()-objectivesAt>2) then scanObjectives() end
    if id and objectiveIDs[id] then return true end
    local low=name and name~="" and name:lower()
    return (low and objectiveNames[low]) and true or false
end
local function category(o)
    if not o.occupied then return 8 end
    if o.needed or o.quest or o.bind==4 or o.class==12 then return 4 end
    if o.quality==0 or isMarked(o) then return 6 end
    local class=o.class
    -- Do not use equipLoc as an equipment signal: INVTYPE_NON_EQUIP
    -- and other non-equippable strings are not empty in this client.
    if class~=nil then
        if class==2 or class==4 then return 2 end
        if class==0 then return 3 end
        if class==3 or class==5 or class==7 or class==8 or class==9 then return 5 end
        return 7
    end
    local kind=(o.kind or ""):lower()
    if kind:find("quest",1,true) then return 4 end
    if kind=="weapon" or kind=="armor" or kind=="armour" then return 2 end
    if kind:find("consum",1,true) then return 3 end
    if kind:find("trade",1,true) or kind=="reagent" or kind=="recipe" or kind=="gem" then return 5 end
    return 7
end
local function detail(o)
    local cat=category(o)
    if cat==3 then return usableGroups[o.subclass] or sections[cat] end
    if cat==5 then
        if o.class==9 then return "Recipes" end
        if o.class==7 then return tradeGroups[o.subclass] or sections[cat] end
    end
    if cat==7 and o.class==6 then return "Ammunition" end
    return sections[cat]
end
local function combat() return InCombatLockdown and InCombatLockdown() end
local function cursorItem() return CursorHasItem and CursorHasItem() end
local function cursorBusy()
    return cursorItem() or (GetCursorInfo and GetCursorInfo()~=nil)
        or (SpellIsTargeting and SpellIsTargeting())
end
local function notice(self,msg)
    self.message=msg
    C.refresh()
end
local function same(a,b)
    return a and b and a.key==b.key and a.occupied==b.occupied
        and a.id==b.id and a.link==b.link and a.count==b.count
end
local function useSlot(self,split)
    if combat() then return notice(self,"Leave combat to move items.") end
    if cursorBusy() then return notice(self,"Finish the current cursor action first.") end
    local o=self.selected
    if not o or not o.occupied then return end
    local live=readSlot(o.bag,o.slot)
    if not same(o,live) or live.locked then return notice(self,"Slot changed or locked. Select again.") end
    local api=C_Container
    local fn=split and api.SplitContainerItem or api.PickupContainerItem
    if not fn then return notice(self,"Item movement is unavailable in this client.") end
    if split and (self.amount<1 or self.amount>=live.count) then return notice(self,"Choose a smaller stack amount.") end
    local ok
    if split then ok=pcall(fn,o.bag,o.slot,self.amount)
    else ok=pcall(fn,o.bag,o.slot) end
    self.carrying=ok and not not cursorItem()
    self.message=self.carrying and "Tap a destination slot, or Cancel." or "No item picked up."
    self:stopScroll()
    if self.carrying then self.filter=1; self.query=""; self.offset=0; self.search:SetText("") end
    C.refresh()
end
function inv:tap(o)
    if not o then return end
    if self.carrying and cursorItem() then
        if combat() then return notice(self,"Leave combat to move items.") end
        if not same(o,readSlot(o.bag,o.slot)) or o.locked then
            return notice(self,"Destination changed or locked.")
        end
        if not C_Container.PickupContainerItem then return notice(self,"Move unavailable.") end
        local ok=pcall(C_Container.PickupContainerItem,o.bag,o.slot)
        self.carrying=ok and not not cursorItem()
        self.message=self.carrying and "Still holding an item. Tap a slot or Cancel." or "Cursor cleared."
        self.selected=nil
    elseif cursorBusy() then
        return notice(self,"Finish the current cursor action in the game.")
    else
        self.selected=o
        self.amount=math.max(1,math.floor((o.count or 1)/2))
        self.message=""
    end
    C.refresh()
end
local function text(parent,x,y,w,font)
    local f=C.label(parent,font)
    f:SetPoint("TOPLEFT",x,y); f:SetWidth(w)
    if f.SetWordWrap then f:SetWordWrap(true) end
    return f
end
local function box(parent,x,y,w,h)
    local f=CreateFrame("Frame",nil,parent)
    f:SetPoint("TOPLEFT",x,y); f:SetSize(w,h)
    C.fill(f,.06,.065,.075)
    return f
end
local function control(parent,title,w,h,x,y,fn)
    local b,bg,l=C.button(parent,title,w,h,fn)
    b:SetPoint("TOPLEFT",x,y)
    return b,l
end
function inv:setOffset(y)
    self.offset=clamp(y,0,math.max(0,(self.contentHeight or 0)-VIEW_HEIGHT))
    if self.appliedOffset~=self.offset then
        self.scroll:SetVerticalScroll(self.offset); self.appliedOffset=self.offset
    end
    if self.scrollThumb then
        local total=math.max(VIEW_HEIGHT,self.contentHeight or 0)
        local thumb=math.max(24,VIEW_HEIGHT*VIEW_HEIGHT/total)
        local travel=VIEW_HEIGHT-thumb
        local range=total-VIEW_HEIGHT
        self.scrollThumb:SetSize(5,thumb)
        self.scrollThumb:ClearAllPoints()
        self.scrollThumb:SetPoint("TOPLEFT",self.scrollTrack,"TOPLEFT",0,-(range>0 and travel*self.offset/range or 0))
        self.scrollTrack:SetShown(range>0)
    end
end
---------------------------------------------------------------------------
-- Holding an item: a quick look at it. Moving on from there carries it:
-- down uses, equips or hands it to the open window, left splits the stack,
-- right destroys, and another slot moves it there. The sides are as wide
-- as the filters and the details they cover while an item is carried.
---------------------------------------------------------------------------
local HOLD,CARRY=.35,10
local function at(f,parent)
    local x,y=GetCursorPosition()
    local s=parent:GetEffectiveScale()
    f:ClearAllPoints()
    f:SetPoint("CENTER",parent,"BOTTOMLEFT",x/s-(parent:GetLeft() or 0),y/s-(parent:GetBottom() or 0))
end
function inv:buildCarry(frame)
    local function layer(w,h)
        local f=CreateFrame("Frame",nil,frame)
        f:SetSize(w,h); f:SetFrameLevel(frame:GetFrameLevel()+50); f:Hide()
        return f
    end
    self.zones={}
    for _,z in ipairs({{"use",0,-306,576+EXTRA,90,{.13,.42,.24}},{"split",0,-36,94,266,{.42,.36,.12}},{"destroy",400+EXTRA,-36,176,266,{.5,.15,.15}}}) do
        local f=layer(z[4],z[5])
        f:SetPoint("TOPLEFT",z[2],z[3])
        f.bg=C.fill(f,.1,.1,.1); f.rgb=z[6]
        f.label=C.label(f,z[1]=="split" and 14 or 18); f.label:SetPoint("CENTER"); f.label:SetWidth(z[4]-10); f.label:SetJustifyH("CENTER")
        self.zones[z[1]]=f
    end
    local g=layer(56,56); g:SetFrameLevel(frame:GetFrameLevel()+55)
    g.icon=g:CreateTexture(nil,"OVERLAY"); g.icon:SetAllPoints(g); g.icon:SetTexCoord(.07,.93,.07,.93)
    self.ghost=g
    local t=layer(268,60); t:SetFrameLevel(frame:GetFrameLevel()+55)
    C.fill(t,.02,.03,.045,.97)
    t.name=C.label(t,16); t.name:SetPoint("TOPLEFT",8,-7); t.name:SetWidth(252)
    t.body=C.label(t,13); t.body:SetPoint("TOPLEFT",t.name,"BOTTOMLEFT",0,-4); t.body:SetWidth(252)
    self.look=t
    -- after a drop: the tap that does it. Using and equipping is the game's
    -- to do, from a tap on a secure button; destroying asks first.
    local function ask(kind,r,gr,b)
        local f=CreateFrame("Button",kind=="use" and "ThorCompanionBagQuick" or nil,frame,kind=="use" and "SecureActionButtonTemplate" or nil)
        f:SetSize(480,80); f:SetPoint("TOPLEFT",0,-312); f:SetFrameLevel(frame:GetFrameLevel()+52)
        f:RegisterForClicks("AnyUp")
        C.fill(f,r,gr,b)
        f.label=C.label(f,19); f.label:SetPoint("CENTER"); f.label:SetWidth(460); f.label:SetJustifyH("CENTER")
        f:Hide()
        return f
    end
    self.askUse=ask("use",.12,.36,.22)
    self.askUse:SetAttribute("useOnKeyDown",false)
    self.askUse:HookScript("OnClick",function() self:endAsk(); C.refresh() end)
    self.askNo=C.button(frame,"No",92,80,function() self:endAsk() end)
    self.askNo:SetPoint("TOPLEFT",484,-312); self.askNo:SetFrameLevel(frame:GetFrameLevel()+52); self.askNo:Hide()
    local confirm=layer(480,80)
    confirm:SetPoint("TOPLEFT",0,-312)
    confirm:SetFrameLevel(frame:GetFrameLevel()+52)
    C.fill(confirm,.44,.13,.11)
    confirm.label=C.label(confirm,17)
    confirm.label:SetPoint("CENTER")
    confirm.label:SetWidth(452)
    confirm.label:SetJustifyH("CENTER")
    self.destroyConfirm=confirm
    if confirm.EnableGamePadButton then
        confirm:SetScript("OnGamePadButtonDown",function(_,key)
            if key=="PAD1" then self.destroyPressed=true end
            if key=="PAD2" then self:endAsk() end
        end)
        confirm:SetScript("OnGamePadButtonUp",function(_,key)
            if key=="PAD1" and self.destroyPressed then self:confirmDestroy() end
        end)
    end
    -- (just before a fight, the last moment a secure button can be hidden)
    local ev=CreateFrame("Frame"); ev:RegisterEvent("PLAYER_REGEN_DISABLED")
    ev:SetScript("OnEvent",function() self:endCarry(); self:endAsk() end)
    frame:HookScript("OnHide",function() self:endCarry(); self:endAsk() end)
end
function inv:endAsk()
    self.asking=nil
    self.pendingDestroy,self.destroyPressed=nil,nil
    if self.destroyConfirm then
        local confirm=self.destroyConfirm
        if confirm.EnableGamePadButton then pcall(confirm.EnableGamePadButton,confirm,false) end
        confirm:Hide()
    end
    self.askNo:Hide()
    if not combat() then self.askUse:Hide() end
end
function inv:endCarry()
    if self.look then self.look:Hide(); self.ghost:Hide() end
    for _,z in pairs(self.zones or {}) do z:Hide() end
end
function inv:lift(d)
    local o=d.owner.slotData
    if not o or not o.occupied or self.carrying then return end
    d.lifted=o
    d.liftX,d.liftY=GetCursorPosition()
    self:endAsk()
    local t=self.look
    t.name:SetText(o.name); t.name:SetTextColor(color(o.quality or 1))
    local lines=C.tooltipLines and C.tooltipLines(function(tip) tip:SetBagItem(o.bag,o.slot) end)
    t.body:SetText(lines and lines~="" and lines or self.describe(o))
    local h=math.min(390,(t.name:GetStringHeight() or 16)+(t.body:GetStringHeight() or 14)+20)
    t:SetHeight(h)
    -- beside the item, on the side with room
    local frame,b=self.frame,d.owner
    local x=(b:GetLeft() or 0)-(frame:GetLeft() or 0)
    local top=math.max(-(396-h),math.min(0,(b:GetTop() or 0)-(frame:GetTop() or 0)))
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT",frame,"TOPLEFT",x+SLOT/2<245+EXTRA and x+SLOT+8 or x-276,top)
    t:Show()
end
function inv:zoneUnder()
    for _,k in ipairs({"use","split","destroy"}) do
        local z=self.zones[k]
        if z.can and z:IsMouseOver() then return k end
    end
end
function inv:carry(d)
    local s=self.scroll:GetEffectiveScale()
    local x,y=GetCursorPosition()
    if not d.carried then
        if math.abs(x-d.liftX)/s<=CARRY and math.abs(y-d.liftY)/s<=CARRY then return end
        d.owner.suppressTap=true
        if combat() or cursorBusy() or d.lifted.locked then self.look:Hide(); return end
        d.carried=true
        self.look:Hide()
        self.ghost.icon:SetTexture(d.lifted.icon); self.ghost:Show()
        local o,z=d.lifted,self.zones
        local ctx,verb=self:context()
        local kept=isKeep(o.id)
        z.use.can=not (kept and ctx=="merchant")
        z.use.label:SetText(verb or self.isGear(o) and "Equip" or "Use")
        z.split.can=o.count>1; z.split.label:SetText(z.split.can and "Split in half" or "")
        z.destroy.can=not kept; z.destroy.label:SetText("Destroy")
        for _,f in pairs(z) do f:SetShown(f.can) end
    end
    at(self.ghost,self.frame)
    local over=self:zoneUnder()
    for k,z in pairs(self.zones) do
        local m=k==over and 1.35 or .75
        z.bg:SetColorTexture(z.rgb[1]*m,z.rgb[2]*m,z.rgb[3]*m,k==over and .97 or .82)
    end
end
function inv:askToDestroy(o)
    if combat() or self.carrying or cursorBusy() or not (o and o.occupied and not o.locked) then return end
    if isKeep(o.id) then return notice(self,"Marked as Keep - unmark to destroy.") end
    local live=readSlot(o.bag,o.slot)
    if not same(o,live) or live.locked then return notice(self,"Slot changed or locked. Try again.") end
    self:endAsk()
    self.selected=live
    local confirm=self.destroyConfirm
    if (live.quality or 0)>=3 or not (confirm.EnableGamePadButton and DeleteCursorItem) then
        self.nativeDestroy=live
    else
        local ok=pcall(confirm.EnableGamePadButton,confirm,true)
        if ok then
            self.nativeDestroy=nil
            self.pendingDestroy=live
            confirm.label:SetText(("Destroy %s%s?\nA: Confirm   B: Cancel"):format(live.name,live.count>1 and (" ×"..live.count) or ""))
            confirm:Show()
            self.askNo:Show()
        else
            self.nativeDestroy=live
        end
    end
    C.refresh()
end

function inv:confirmDestroy()
    local item=self.pendingDestroy
    if not item or combat() or cursorBusy() then self:endAsk(); return end
    local live=readSlot(item.bag,item.slot)
    if not same(item,live) or live.locked or (live.quality or 0)>=3 then
        self:endAsk()
        return notice(self,"Item changed or locked. Try again.")
    end
    local pickup=C_Container.PickupContainerItem
    local kind,id
    if pickup and GetCursorInfo and pcall(pickup,item.bag,item.slot) then
        kind,id=GetCursorInfo()
    end
    local attempted=kind=="item" and id==item.id
    if attempted then pcall(DeleteCursorItem) end
    self:endAsk()
    if not attempted or cursorItem() then
        if cursorItem() and ClearCursor then pcall(ClearCursor) end
        return notice(self,"WoW kept the item.")
    end
    local check=CreateFrame("Frame")
    local function finish(timeout)
        local remains=same(item,readSlot(item.bag,item.slot))
        if remains and not timeout then return end
        check:UnregisterAllEvents()
        if check.done then return end
        check.done=true
        notice(self,remains and "Item still in bag." or "Item destroyed.")
    end
    check:RegisterEvent("BAG_UPDATE_DELAYED")
    check:SetScript("OnEvent",function() finish(false) end)
    C_Timer.After(1,function() finish(true) end)
end

function inv:drop(d)
    local o=d.lifted
    local over=self:zoneUnder()
    self:endCarry()
    if combat() then return notice(self,"Leave combat to move items.") end
    if cursorBusy() then return notice(self,"Finish the current cursor action first.") end
    local live=readSlot(o.bag,o.slot)
    if not same(o,live) or live.locked then return notice(self,"Slot changed or locked. Try again.") end
    self.selected,self.message=live,""
    if over=="use" then
        if self:context() then
            if self:context()=="merchant" and isKeep(live.id) then return notice(self,"Marked as Keep - unmark to sell.") end
            local use=C_Container.UseContainerItem or UseContainerItem
            if not (use and pcall(use,o.bag,o.slot)) then return notice(self,"The game didn't take that.") end
        else
            local id=o.link and o.link:match("item:(%d+)")
            local gear=self.isGear(o) and id
            self.askUse:SetAttribute("type",gear and "macro" or "item")
            self.askUse:SetAttribute("macrotext",gear and "/equip item:"..id or nil)
            self.askUse:SetAttribute("item",not gear and o.bag.." "..o.slot or nil)
            self.askUse.label:SetText("Tap to "..(gear and "equip " or "use ")..o.name)
            self.asking=o; self.askUse:Show(); self.askNo:Show()
        end
    elseif over=="destroy" then
        self:askToDestroy(o)
    elseif over=="split" then
        self:splitHalf(o)
    elseif self.scroll:IsMouseOver() then
        for _,r in ipairs(self.slots) do
            local to=r.button.slotData
            if r.button:IsShown() and to and to.key~=o.key and r.button:IsMouseOver() then self:moveTo(o,to) break end
        end
    end
    C.refresh()
end
function inv:moveTo(o,to)
    -- (sorted by kind, places mean nothing: only stacks are joined)
    if self.sort~=4 and to.occupied and to.id~=o.id then self.message="Sort by Bag to swap places."; return end
    if to.locked or not same(to,readSlot(to.bag,to.slot)) then self.message="Destination changed or locked."; return end
    pcall(C_Container.PickupContainerItem,o.bag,o.slot)
    if cursorItem() then pcall(C_Container.PickupContainerItem,to.bag,to.slot) end
    self.selected=nil
    -- (what didn't fit, or was swapped out, goes back where it came from)
    if cursorItem() and ClearCursor then pcall(ClearCursor) end
end
function inv:splitHalf(o)
    local api=C_Container
    -- (its own bag first: whatever kind that is, it takes this item)
    local order={o.bag}
    for bag=0,(NUM_BAG_SLOTS or 4) do if bag~=o.bag then order[#order+1]=bag end end
    for _,bag in ipairs(order) do
        -- (quivers and the like take only their own kind)
        local ok,_,family
        if bag~=o.bag and api.GetContainerNumFreeSlots then ok,_,family=pcall(api.GetContainerNumFreeSlots,bag) end
        if not ok or (C.number(family) or 0)==0 then
            for slot=1,(C.number(api.GetContainerNumSlots(bag)) or 0) do
                if not api.GetContainerItemInfo(bag,slot) then
                    pcall(api.SplitContainerItem,o.bag,o.slot,math.floor(o.count/2))
                    if cursorItem() then pcall(api.PickupContainerItem,bag,slot) end
                    if cursorItem() and ClearCursor then pcall(ClearCursor) end
                    self.message="Stack split."
                    return
                end
            end
        end
    end
    self.message="No free slot to split into."
end
function inv:startDrag(owner,button)
    if button~="LeftButton" or not GetCursorPosition then return end
    local x,y=GetCursorPosition()
    self.velocity=0
    self.drag={owner=owner,x=x,y=y,lastY=y,offset=self.offset,slot=owner.slotData and owner.slotData.key,moved=false,velocity=0,held=0}
    owner.suppressTap=false
    owner.downSlot=self.drag.slot
    self.scroll:SetScript("OnUpdate",function(_,dt)
        if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then self:endDrag(true); return end
        self:updateDrag(dt)
    end)
end
function inv:updateDrag(dt)
    local d=self.drag
    if not d or not GetCursorPosition then return end
    local x,y=GetCursorPosition()
    local scale=self.scroll:GetEffectiveScale()
    if scale<=0 then return end
    if d.lifted then return self:carry(d) end
    local dy=(y-d.y)/scale
    if math.abs(dy)>7 or math.abs(x-d.x)/scale>7 then d.moved=true end
    if not d.moved then
        d.held=d.held+(dt or 0)
        if d.held>=HOLD then self:lift(d); d.held=-1e9 end
    end
    if d.moved then
        d.owner.suppressTap=true
        self:setOffset(d.offset+dy*SWIPE_GAIN)
        if dt and dt>0 then
            local speed=clamp((y-d.lastY)/scale*SWIPE_GAIN/dt,-1800,1800)
            d.velocity=d.velocity*.55+speed*.45
        end
    end
    d.lastY=y
end
function inv:stopScroll()
    self.drag=nil; self.velocity=0
    self.scroll:SetScript("OnUpdate",nil)
    self:endCarry()
end
-- lost: the lift was only noticed afterwards, so nothing is done with the
-- item (the game wants a real touch behind it)
function inv:endDrag(lost)
    local d=self.drag
    if not d then return end
    self:updateDrag()
    if d.lifted then
        self:stopScroll()
        if d.carried and not lost then self:drop(d) end
        return
    end
    self.drag=nil
    self.velocity=d.moved and d.velocity or 0
    if math.abs(self.velocity)<60 then self:stopScroll(); return end
    self.scroll:SetScript("OnUpdate",function(_,dt)
        dt=math.min(dt,.05)
        local old=self.offset
        self:setOffset(old+self.velocity*dt)
        self.velocity=self.velocity*math.exp(-7*dt)
        if self.offset==old or math.abs(self.velocity)<25 then self:stopScroll() end
    end)
end
function inv:bindDrag(frame)
    frame:EnableMouse(true)
    frame:EnableMouseWheel(true)
    frame:SetScript("OnMouseWheel",function(_,d) self:stopScroll(); self:setOffset(self.offset-d*174) end)
    frame:SetScript("OnMouseDown",function(f,b) self:startDrag(f,b) end)
    frame:SetScript("OnMouseUp",function() self:endDrag() end)
end
function inv:slot(i)
    local r=self.slots[i]
    if r then return r end
    local b=CreateFrame("Button",nil,self.content)
    b:SetSize(SLOT,SLOT)
    local bg=C.fill(b,.18,.19,.21)
    local icon=b:CreateTexture(nil,"ARTWORK")
    icon:SetPoint("TOPLEFT",2,-2); icon:SetPoint("BOTTOMRIGHT",-2,2)
    icon:SetTexCoord(.07,.93,.07,.93)
    local count=C.label(b,13); count:SetPoint("BOTTOMRIGHT",-3,3)
    count:SetFont(STANDARD_TEXT_FONT,13,"OUTLINE")
    local questMark=b:CreateTexture(nil,"OVERLAY",nil,3)
    questMark:SetSize(14,14); questMark:SetPoint("TOPLEFT",1,-1)
    questMark:SetTexture("Interface/GossipFrame/ActiveQuestIcon"); questMark:Hide()
    local keepMark=b:CreateTexture(nil,"OVERLAY",nil,3)
    keepMark:SetSize(13,13); keepMark:SetPoint("BOTTOMLEFT",1,1)
    keepMark:SetTexture("Interface/TargetingFrame/UI-RaidTargetingIcon_1"); keepMark:Hide()
    local junkMark=b:CreateTexture(nil,"OVERLAY",nil,3)
    junkMark:SetSize(13,13); junkMark:SetPoint("BOTTOMLEFT",1,1)
    junkMark:SetTexture("Interface/MoneyFrame/UI-GoldIcon"); junkMark:Hide()
    local selected=b:CreateTexture(nil,"OVERLAY")
    selected:SetColorTexture(.3,.85,1,.3); selected:SetAllPoints(b); selected:Hide()
    -- better than what you wear (Character tab)
    local up=C.label(b,15,{.2,1,.3}); up:SetPoint("TOPLEFT",2,0); up:SetText("+"); up:Hide()
    up:SetFont(STANDARD_TEXT_FONT,15,"OUTLINE")
    local unusable=C.label(b,14,{1,.22,.22}); unusable:SetPoint("TOPLEFT",3,0); unusable:SetText("x"); unusable:Hide()
    unusable:SetFont(STANDARD_TEXT_FONT,14,"OUTLINE")
    self:bindDrag(b)
    b:SetScript("OnClick",function()
        if self.drag then self:endDrag() end
        local key=b.slotData and b.slotData.key
        if not b.suppressTap and (not b.downSlot or b.downSlot==key) then self:tap(b.slotData) end
        b.downSlot=nil
    end)
    r={button=b,bg=bg,icon=icon,count=count,selected=selected,questMark=questMark,keepMark=keepMark,junkMark=junkMark,up=up,unusable=unusable}
    self.slots[i]=r
    return r
end
function inv:section(i,title,y,colour,x,w)
    local f=self.headers[i]
    if not f then
        f=CreateFrame("Frame",nil,self.content); f:SetSize(GRID_W,20)
        f.label=C.label(f,14,{.91,.78,.42}); f.label:SetPoint("LEFT",2,0)
        self.headers[i]=f
        self:bindDrag(f)
    end
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT",self.content,"TOPLEFT",x or 0,-y)
    f:SetWidth(w or GRID_W)
    f.label:SetText(title)
    f.label:SetTextColor(unpack(colour or {.91,.78,.42}))
    f:Show()
end
local function money(c) return C.money(c,true) end
inv.money=money
local function sellPrice(o)
    if not (o and o.id) then return 0 end
    local full=C_Item and C_Item.GetItemInfo or GetItemInfo
    local ok,_,_,_,_,_,_,_,_,_,_,price=pcall(full,o.id)
    return (ok and C.number(price) or 0)*(o.count or 1)
end
inv.sellPrice=sellPrice
function inv.isGear(o)
    return o.equip and o.equip:match("^INVTYPE") and o.equip~="INVTYPE_NON_EQUIP_IGNORE" and o.equip~="INVTYPE_NON_EQUIP" and true or false
end
local function pill(parent,x,w)
    local f=CreateFrame("Frame",nil,parent)
    f:SetPoint("TOPLEFT",x,0); f:SetSize(w,28)
    f.bg=C.chromeFill(f,"row")
    f.text=C.label(f,14); f.text:SetPoint("LEFT",8,0); f.text:SetWidth(w-12); f.text:SetWordWrap(false)
    return f
end
-- The reagent bag is the slot after the ordinary bags (5), where the
-- client has one.
local REAGENT_BAG=(NUM_REAGENTBAG_SLOTS or 0)>0 and (NUM_BAG_SLOTS or 4)+1 or nil
local LAST_BAG=REAGENT_BAG or NUM_BAG_SLOTS or 4
local function bagName(bag)
    return bag==0 and "Backpack" or bag==REAGENT_BAG and "Reagent bag" or ("Bag "..bag)
end
local function replaceableBag(item)
    return item and item.occupied and (item.equip=="INVTYPE_BAG" or item.equip=="INVTYPE_QUIVER")
end

local function inventoryBagSlot(bag)
    local convert=C_Container and C_Container.ContainerIDToInventoryID or ContainerIDToInventoryID
    local id=convert and C.number(convert(bag))
    if id and id>0 then return id end
    if bag==REAGENT_BAG then return end
    return GetInventorySlotInfo and C.number(GetInventorySlotInfo("Bag"..(bag-1).."Slot"))
end

function inv:replaceBag(bag)
    if combat() or self:context() or cursorItem() or self.carrying then return end
    local item=self.selected
    if not self.bagSlotsOpen or not replaceableBag(item) or item.bag==bag then return end
    local slot=inventoryBagSlot(bag)
    local pickup=C_Container and C_Container.PickupContainerItem
    local live=readSlot(item.bag,item.slot)
    if not (slot and pickup and PutItemInBag and ClearCursor and same(item,live)) or live.locked then return end
    if pcall(pickup,item.bag,item.slot) and cursorItem() then
        local ok=pcall(PutItemInBag,slot)
        -- Return an item left on the cursor to inventory after a swap or rejection.
        if cursorItem() then pcall(ClearCursor) end
        if not ok then
            self.bagSwapMessage="WoW could not equip this bag."
        end
    end
    C.refresh()
end

function inv:buildBagSlots(frame)
    local panel=CreateFrame("Frame",nil,frame)
    -- (down to the tabs, so the item's buttons don't show under it)
    panel:SetPoint("TOPLEFT"); panel:SetPoint("TOPRIGHT"); panel:SetHeight(C.PAGE_H)
    panel:SetFrameLevel(frame:GetFrameLevel()+30)
    panel:EnableMouse(true)
    C.chromeFill(panel,"panel")
    self.bagSlotsTitle=text(panel,12,-8,445+EXTRA,18)
    control(panel,"Back",86,28,478+EXTRA,-8,function()
        if combat() then return end
        self.bagSlotsOpen=false
        C.refresh()
    end)
    self.bagSlotsHint=text(panel,12,-42,550+EXTRA,13)
    self.bagSlots={}
    for bag=1,LAST_BAG do
        local button=CreateFrame("Button",nil,panel)
        button:SetSize(552+EXTRA,50)
        button:SetPoint("TOPLEFT",12,-76-(bag-1)*58)
        button:SetScript("OnClick",function() self:replaceBag(bag) end)
        C.chromeFill(button,"row")
        local icon=button:CreateTexture(nil,"ARTWORK")
        icon:SetPoint("LEFT",8,0); icon:SetSize(34,34)
        local title=text(button,50,-7,360+EXTRA,15)
        local status=text(button,50,-28,470+EXTRA,12)
        self.bagSlots[bag]={icon=icon,title=title,status=status}
    end
    panel:Hide()
    self.bagSlotsFrame=panel
end

function inv:refreshBagSlots()
    if not combat() then self.bagSlotsFrame:SetShown(self.bagSlotsOpen==true) end
    if not self.bagSlotsFrame:IsShown() then return end
    local item=self.selected
    local replacing=replaceableBag(item) and not self:context() and not self.carrying
    self.bagSlotsTitle:SetText(replacing and ("Equip "..item.name) or "Equipped bags")
    self.bagSlotsHint:SetText(self.bagSwapMessage or (replacing and "Tap a bag slot to equip this bag there." or
        "Select a bag in your inventory to replace an equipped bag."))
    self.bagSwapMessage=nil
    for bag,row in ipairs(self.bagSlots) do
        local id=inventoryBagSlot(bag)
        local link=id and GetInventoryItemLink and C.text(GetInventoryItemLink("player",id)) or ""
        local icon=id and GetInventoryItemTexture and GetInventoryItemTexture("player",id)
        local count=C.number(C_Container.GetContainerNumSlots(bag)) or 0
        local name=link:match("|h%[(.-)%]|h") or (count>0 and "Equipped bag" or "Empty")
        row.icon:SetTexture(icon or 133633)
        row.icon:SetDesaturated(not icon)
        row.title:SetText(bagName(bag).."  ·  "..name)
        local status=count>0 and (count.." slots") or "Empty slot"
        if replacing then
            if item.bag==bag then status=status.."  ·  Move the replacement to another bag first"
            elseif id then status=status.."  ·  "..(count>0 and "Replace this bag" or "Equip here") end
            if bag==REAGENT_BAG then status=status.." (reagent bags only)" end
        end
        row.status:SetText(status)
    end
end

function inv:build(frame)
    EXTRA=C.pageExtra(); GRID_W=294+EXTRA
    -- top bar: slots, money, search, sort, what's open
    self.slotsPill=pill(frame,0,104)
    self.moneyPill=pill(frame,108,112)
    self.search=CreateFrame("EditBox",nil,frame,"InputBoxTemplate")
    self.search:SetSize(150+EXTRA,26); self.search:SetPoint("TOPLEFT",232,-1)
    self.search:SetAutoFocus(false)
    self.search:SetFont(STANDARD_TEXT_FONT,14,"")
    self.search:SetScript("OnEnterPressed",function(f) f:ClearFocus() end)
    self.search:SetScript("OnEscapePressed",function(f) f:ClearFocus() end)
    self.searchHint=C.label(frame,14,{.5,.57,.62})
    self.searchHint:SetPoint("TOPLEFT",236,-7)
    self.searchHint:SetText("Search items")
    self.search:SetScript("OnEditFocusGained",function(f)
        self.searchHint:Hide()
        C.showKeyboard(f,{label=function() return "Search:" end})
    end)
    self.search:SetScript("OnEditFocusLost",function() self.searchHint:SetShown(self.query=="") end)
    self.search:SetScript("OnTextChanged",function(f)
        self.query=C.text(f:GetText()):lower(); self.offset=0; if self.scroll then self:stopScroll() end
        self.searchHint:SetShown(self.query=="" and not (f.HasFocus and f:HasFocus()))
        C.refresh()
    end)
    local _,sort=control(frame,"Sections",80,28,388+EXTRA,0,function()
        if self.carrying then return end
        self.sort=self.sort%#sorts+1; self.offset=0; self:stopScroll(); C.refresh()
    end)
    self.sortLabel=sort; sort:SetFont(STANDARD_TEXT_FONT,14,"")
    self.bagSlotsButton=control(frame,"Bag slots",104,28,472+EXTRA,0,function()
        if combat() or self.carrying then return end
        self.bagSlotsOpen=true
        C.refresh()
    end)
    self.ctxPill=pill(frame,472+EXTRA,104)
    C.dress(self.ctxPill.bg,"dark",self.ctxPill.text) -- (this one can be tapped)
    self.ctxPill.bg:SetColorTexture(.23,.2,.12,1)
    self.ctxPill.text:SetTextColor(.95,.85,.54)
    -- a tap goes back to that window's page
    self.ctxPill:EnableMouse(true)
    self.ctxPill:SetScript("OnMouseUp",function()
        local pages={merchant="shop",mail="mail",trade="trade",auction="auction"}
        local id=self.ctxNow and pages[self.ctxNow]
        if id and C.selectPage then C.selectPage(id,true) end
    end)
    -- category rail
    self.tags={}
    for i,name in ipairs(filters) do
        local id=i
        local b,bg,l=C.button(frame,"",92,33,function()
            if self.carrying then return end
            self.filter=id; self.offset=0; self:stopScroll(); C.refresh()
        end)
        b:SetPoint("TOPLEFT",0,-36-(i-1)*36.5)
        l:ClearAllPoints(); l:SetPoint("LEFT",8,0); l:SetFont(STANDARD_TEXT_FONT,14,""); l:SetText(name)
        local n=C.label(b,14,{.75,.8,.84}); n:SetPoint("RIGHT",-7,0); n:SetJustifyH("RIGHT")
        b:SetScript("OnLeave",function()
            local active=self.filter==id
            bg:SetColorTexture(active and .15 or .085,active and .25 or .11,active and .29 or .13,1)
        end)
        self.tags[i]={button=b,bg=bg,label=l,count=n}
    end
    -- the grid
    self.scroll=CreateFrame("ScrollFrame",nil,frame)
    self.scroll:SetPoint("TOPLEFT",98,-36); self.scroll:SetSize(GRID_W,VIEW_HEIGHT)
    self.content=CreateFrame("Frame",nil,self.scroll); self.content:SetSize(GRID_W,VIEW_HEIGHT)
    self.scroll:SetScrollChild(self.content)
    self:bindDrag(self.scroll); self:bindDrag(self.content)
    self.scroll:SetScript("OnHide",function() self:stopScroll() end)
    self.scrollTrack=box(frame,395+EXTRA,-36,4,VIEW_HEIGHT)
    self.scrollThumb=self.scrollTrack:CreateTexture(nil,"OVERLAY")
    C.chrome(self.scrollThumb,"thumb")
    self.slots,self.headers={},{}
    -- the selected item: name, compare / details, actions
    local detail=box(frame,404+EXTRA,-36,172,C.PAGE_H-36)
    self.itemName=text(detail,7,-6,158,15)
    if self.itemName.SetMaxLines then self.itemName:SetMaxLines(2) end
    self.itemTag=text(detail,7,-42,158,13)
    local details=CreateFrame("ScrollFrame",nil,detail)
    details:SetPoint("TOPLEFT",self.itemTag,"BOTTOMLEFT",0,-5)
    details:SetPoint("BOTTOMRIGHT",detail,"TOPRIGHT",-7,-180)
    details:EnableMouse(true)
    details:EnableMouseWheel(true)
    local body=CreateFrame("Frame",nil,details)
    body:SetSize(154,1)
    details:SetScrollChild(body)
    self.itemInfo=text(body,0,0,154,13)
    self.detailScroll,self.detailBody=details,body
    local function scroll(y)
        details:SetVerticalScroll(clamp(y,0,math.max(0,body:GetHeight()-details:GetHeight())))
    end
    details:SetScript("OnMouseWheel",function(_,d) scroll(details:GetVerticalScroll()-d*40) end)
    details:SetScript("OnMouseDown",function(f,button)
        if button~="LeftButton" then return end
        local _,y=GetCursorPosition()
        local start=f:GetVerticalScroll()
        f:SetScript("OnUpdate",function()
            local _,now=GetCursorPosition()
            scroll(start+(now-y)/f:GetEffectiveScale())
        end)
    end)
    local function stopDetails(f) f:SetScript("OnUpdate",nil) end
    details:SetScript("OnMouseUp",stopDetails)
    details:SetScript("OnHide",stopDetails)
    self.keepBtn,self.keepLabel=control(detail,"Keep",77,22,7,-183,function()
        local o=self.selected
        if self.carrying or not (o and o.occupied and o.id) then return end
        local on=toggleKeep(o)
        if on then setMarked(o,nil) end
        notice(self,on and "Kept: won't be sold." or "Not kept any more.")
    end)
    self.keepLabel:SetFont(STANDARD_TEXT_FONT,12,"")
    self.junkBtn,self.junkMark=control(detail,"Junk",77,22,88,-183,function()
        local o=self.selected
        if self.carrying or not (o and o.occupied and o.id) then return end
        -- once, always, not
        local mark=markOf(o)
        if mark=="once" then setMarked(o,"always"); return notice(self,"Always junk, new ones too.") end
        if mark then setMarked(o,nil); return notice(self,"Not junk any more.") end
        if category(o)==4 then return notice(self,"Quest items can't be junk.") end
        if not isKeep(o.id) and guideNeeds(o.id) then return notice(self,"Your guide needs this.") end
        if o.quality==0 and not isKeep(o.id) then return notice(self,"Grey: already junk.") end
        local info=C_Container.GetContainerItemInfo(o.bag,o.slot)
        if info and info.hasNoValue then return notice(self,"Vendors don't buy this.") end
        if isKeep(o.id) then toggleKeep(o) end
        if o.quality==0 then return notice(self,"Grey: junk again.") end
        setMarked(o,"once")
        notice(self,"Junk once: only these.")
    end)
    self.junkMark:SetFont(STANDARD_TEXT_FONT,12,"")
    self.status=text(detail,7,-210,158,12)
    if self.status.SetMaxLines then self.status:SetMaxLines(1) end
    -- the main action follows what's open (see updateAction): a secure
    -- button doing the game's item action on the slot, aimed out of combat
    local act=CreateFrame("Button","ThorCompanionBagAction",detail,"SecureActionButtonTemplate")
    act:SetSize(158,28); act:SetPoint("TOPLEFT",7,-228)
    act:RegisterForClicks("AnyUp")
    act:SetAttribute("useOnKeyDown",false)
    local abg=C.fill(act,.12,.29,.21)
    local alab=C.label(act,15,{.79,.96,.85}); alab:SetPoint("CENTER"); alab:SetJustifyH("CENTER")
    C.dress(abg,"red",alab); abg:SetColorTexture(.12,.29,.21,1)
    act:SetScript("OnEnter",function() abg:SetColorTexture(.17,.38,.28,1) end)
    act:SetScript("OnLeave",function() abg:SetColorTexture(.12,.29,.21,1) end)
    act:HookScript("OnClick",function()
        -- a vendor, bank, mail, trade or auction window: the tap hands the
        -- item to it (the game's container use, from this tap)
        local slotRef=self.actSlot
        if self.actVerb=="Choose bag slot" and not combat() then
            self.bagSlotsOpen=true
        elseif self.actCtx=="merchant" and isKeep(self.selected and self.selected.id) then
            return notice(self,"Marked as Keep - unmark to sell.")
        elseif self.actCtx and slotRef and not combat() then
            local use=C_Container.UseContainerItem or UseContainerItem
            local ok=use and pcall(use,slotRef[1],slotRef[2])
            if not ok then notice(self,"The game didn't take that.") end
        end
        C.refresh()
    end)
    self.act,self.actLabel=act,alab
    -- Equip: secure, the game's /equip (equipping from addon code is blocked)
    local eb=CreateFrame("Button","ThorCompanionBagEquip",detail,"SecureActionButtonTemplate")
    eb:SetSize(158,26); eb:SetPoint("TOPLEFT",7,-260)
    eb:RegisterForClicks("AnyUp")
    eb:SetAttribute("useOnKeyDown",false)
    local ebg=C.chromeFill(eb,"button")
    local elab=C.label(eb,15); elab:SetPoint("CENTER"); elab:SetJustifyH("CENTER"); elab:SetText("Equip")
    C.dress(ebg,"red",elab); C.chrome(ebg,"button")
    eb:SetScript("OnEnter",function() ebg:SetColorTexture(.19,.28,.34,1) end)
    eb:SetScript("OnLeave",function() C.chrome(ebg,"button") end)
    eb:HookScript("OnClick",function() C.refresh() end)
    eb:SetAttribute("type","macro")
    self.equipBtn=eb
    self.pick=control(detail,"Move",158,26,7,-290,function() useSlot(self,false) end)
    self.cancel=control(detail,"Cancel move",158,26,7,-290,function()
        if combat() then return notice(self,"Leave combat to cancel.") end
        if self.carrying and cursorItem() and ClearCursor then pcall(ClearCursor) end
        self.carrying=not not cursorItem()
        notice(self,self.carrying and "Finish the cursor action in the game." or "Move cancelled.")
    end)
    self.minus=control(detail,"-",30,24,7,-320,function() self.amount=math.max(1,self.amount-1); C.refresh() end)
    self.split,self.splitLabel=control(detail,"Split",90,24,41,-320,function() useSlot(self,true) end)
    self.plus=control(detail,"+",30,24,135,-320,function()
        self.amount=math.min(math.max(1,(self.selected and self.selected.count or 1)-1),self.amount+1); C.refresh()
    end)
    self.junk,self.junkLabel=control(detail,"Sell all junk",158,16,7,-344,function() self:sellJunk() end)
    self.junkLabel:SetFont(STANDARD_TEXT_FONT,12,"")
    self.destroyBtn=control(detail,"Destroy",158,26,7,-319,function() self:askToDestroy(self.selected) end)
    C.chrome(self.destroyBtn.face,"danger")
    self:buildCarry(frame)
    self:buildBagSlots(frame)
end
local STAT_NAMES={
    ITEM_MOD_STRENGTH_SHORT="Strength",
    ITEM_MOD_AGILITY_SHORT="Agility",
    ITEM_MOD_STAMINA_SHORT="Stamina",
    ITEM_MOD_INTELLECT_SHORT="Intellect",
    ITEM_MOD_SPIRIT_SHORT="Spirit",
    ITEM_MOD_HEALTH_SHORT="Health",
    ITEM_MOD_MANA_SHORT="Mana",
    ITEM_MOD_ARMOR_SHORT="Armor",
    ITEM_MOD_BLOCK_VALUE_SHORT="Block Value",
    ITEM_MOD_BLOCK_RATING_SHORT="Block Rating",
    ITEM_MOD_DEFENSE_SKILL_RATING_SHORT="Defense",
    ITEM_MOD_DODGE_RATING_SHORT="Dodge",
    ITEM_MOD_PARRY_RATING_SHORT="Parry",
    ITEM_MOD_RESILIENCE_RATING_SHORT="Resilience",
    ITEM_MOD_CRIT_RATING_SHORT="Critical Strike",
    ITEM_MOD_CRIT_MELEE_RATING_SHORT="Melee Critical Strike",
    ITEM_MOD_CRIT_RANGED_RATING_SHORT="Ranged Critical Strike",
    ITEM_MOD_CRIT_SPELL_RATING_SHORT="Spell Critical Strike",
    ITEM_MOD_SPELL_CRIT_RATING_SHORT="Spell Critical Strike",
    ITEM_MOD_HIT_RATING_SHORT="Hit",
    ITEM_MOD_HIT_MELEE_RATING_SHORT="Melee Hit",
    ITEM_MOD_HIT_RANGED_RATING_SHORT="Ranged Hit",
    ITEM_MOD_HIT_SPELL_RATING_SHORT="Spell Hit",
    ITEM_MOD_SPELL_HIT_RATING_SHORT="Spell Hit",
    ITEM_MOD_HASTE_RATING_SHORT="Haste",
    ITEM_MOD_HASTE_SPELL_RATING_SHORT="Spell Haste",
    ITEM_MOD_SPELL_HASTE_RATING_SHORT="Spell Haste",
    ITEM_MOD_EXPERTISE_RATING_SHORT="Expertise",
    ITEM_MOD_ATTACK_POWER_SHORT="Attack Power",
    ITEM_MOD_RANGED_ATTACK_POWER_SHORT="Ranged Attack Power",
    ITEM_MOD_FERAL_ATTACK_POWER_SHORT="Feral Attack Power",
    ITEM_MOD_SPELL_POWER_SHORT="Spell Power",
    ITEM_MOD_SPELL_DAMAGE_DONE_SHORT="Spell Damage",
    ITEM_MOD_SPELL_HEALING_DONE_SHORT="Healing Power",
    ITEM_MOD_SPELL_PENETRATION_SHORT="Spell Penetration",
    ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT="Armor Penetration",
    ITEM_MOD_MANA_REGENERATION_SHORT="Mana per 5 Sec",
    ITEM_MOD_HEALTH_REGEN_SHORT="Health per 5 Sec",
    ITEM_MOD_DAMAGE_PER_SECOND_SHORT="Damage Per Second",
    ITEM_MOD_HOLY_RESISTANCE_SHORT="Holy Resistance",
    ITEM_MOD_FIRE_RESISTANCE_SHORT="Fire Resistance",
    ITEM_MOD_NATURE_RESISTANCE_SHORT="Nature Resistance",
    ITEM_MOD_FROST_RESISTANCE_SHORT="Frost Resistance",
    ITEM_MOD_SHADOW_RESISTANCE_SHORT="Shadow Resistance",
    ITEM_MOD_ARCANE_RESISTANCE_SHORT="Arcane Resistance",
    RESISTANCE0_NAME="Armor",
    RESISTANCE1_NAME="Holy Resistance",
    RESISTANCE2_NAME="Fire Resistance",
    RESISTANCE3_NAME="Nature Resistance",
    RESISTANCE4_NAME="Frost Resistance",
    RESISTANCE5_NAME="Shadow Resistance",
    RESISTANCE6_NAME="Arcane Resistance",
    EMPTY_SOCKET_RED="Red Socket",
    EMPTY_SOCKET_BLUE="Blue Socket",
    EMPTY_SOCKET_YELLOW="Yellow Socket",
    EMPTY_SOCKET_META="Meta Socket",
}
function C.statName(key)
    local k=tostring(key or "")
    local g=rawget(_G,k)
    if type(g)=="string" and g~="" then return g end
    if STAT_NAMES[k] then return STAT_NAMES[k] end
    local clean=k:gsub("^ITEM_MOD_",""):gsub("^EMPTY_",""):gsub("_SHORT$",""):gsub("_"," "):lower()
    clean=clean:gsub("(%a)([%w']*)",function(a,b) return a:upper()..b end)
    return clean~="" and clean or k
end
function C.normalizedStats(t)
    local vals,labels={},{}
    if type(t)~="table" then return vals,labels end
    local keys={}
    for k in pairs(t) do keys[#keys+1]=k end
    table.sort(keys,function(a,b) return tostring(a)<tostring(b) end)
    for _,k in ipairs(keys) do
        local v=C.number(t[k])
        if v and v~=0 then
            local name=C.statName(k)
            local id=name:lower()
            if vals[id]==nil then vals[id]=v; labels[id]=name end
        end
    end
    return vals,labels
end
-- One item against another (what you wear): item levels, Polestar's score
-- for your spec where it gives one, and the stat differences (the game's
-- own item stats), biggest first. -> text, item level difference
function C.compareLines(link,cur,most)
    local stats=(C_Item and C_Item.GetItemStats) or GetItemStats
    local lines={}
    local ilA=C.itemLevel and C.itemLevel(link) or 0
    local ilB=C.itemLevel and C.itemLevel(cur) or 0
    lines[#lines+1]="vs "..(cur:match("|h%[(.-)%]|h") or "worn").." (ilvl "..ilB..")"
    local up,delta,pct
    if C.gearScore then up,delta,pct=C.gearScore(link) end
    if delta then
        local col=delta>0 and "|cff4de07a" or delta<0 and "|cfff07070" or "|cffc8ccd0"
        lines[#lines+1]=col.."Score "..C.gearPointsText(delta,pct).."|r"
    end
    if stats then
        local okA,rawA=pcall(stats,link)
        local okB,rawB=pcall(stats,cur)
        local a,labA=C.normalizedStats(okA and rawA or nil)
        local b,labB=C.normalizedStats(okB and rawB or nil)
        local diffs={}
        local seen={}
        for id in pairs(a) do seen[id]=true end
        for id in pairs(b) do seen[id]=true end
        for id in pairs(seen) do
            local d=(a[id] or 0)-(b[id] or 0)
            if d~=0 then diffs[#diffs+1]={name=labA[id] or labB[id] or id,d=d} end
        end
        table.sort(diffs,function(x,y) return math.abs(x.d)>math.abs(y.d) end)
        for n=1,math.min(most or 5,#diffs) do
            local d=diffs[n]
            lines[#lines+1]=(d.d>0 and "|cff4de07a+" or "|cfff07070")..math.floor(d.d+.5).." "..tostring(d.name):lower().."|r"
        end
        if #diffs==0 then lines[#lines+1]="Same stats" end
    end
    local by=delta and C.gearScoredBy and C.gearScoredBy()
    if by then lines[#lines+1]="|cff8a96a3"..by.."|r" end
    return table.concat(lines,"\n"),ilA-ilB
end
-- Bag gear against what you wear in that slot: item level and stat
-- differences (the game's own item stats).
local function compare(o)
    if not (o and o.link and o.link~="" and C.equippedFor) then return end
    local cur=C.equippedFor(o.equip)
    if not cur then
        -- nothing worn there: only the score, if there is one
        local up,delta,pct
        if C.gearScore then up,delta,pct=C.gearScore(o.link) end
        if not delta then return end
        local by=C.gearScoredBy and C.gearScoredBy()
        return "Nothing worn there\n|cff4de07aScore "..C.gearPointsText(delta,pct).."|r"..(by and ("\n|cff8a96a3"..by.."|r") or ""),0
    end
    return C.compareLines(o.link,cur,5)
end
local function bagTooltip(o)
    local api=C_TooltipInfo and C_TooltipInfo.GetBagItem
    if not api then return end
    local ok,data=pcall(api,o.bag,o.slot)
    if ok and C.readable(data) and type(data)=="table" and C.readable(data.lines) then return data.lines end
end
local function tooltipPattern(format)
    local pattern="^"
    for char in format:gsub("%%(%d+)%$([sd])","%%%2"):gmatch(".") do
        pattern=pattern..(char:match("[%(%)%.%%%+%-%*%?%[%]%^%$]") and "%"..char or char)
    end
    return pattern:gsub("%%%%s","(.+)"):gsub("%%%%d","(%%d+)").."$"
end
local function recipeDetails(o,lines)
    local profession=o.subclass and o.subclass>0 and o.sub~="" and o.sub or nil
    local skillName,minSkill,known,blocked
    local full=(C_Item and C_Item.GetItemInfo) or GetItemInfo
    local ok,_,_,_,_,level=pcall(full,o.link~="" and o.link or o.id)
    local minLevel=ok and C.number(level) or nil
    local playerLevel=UnitLevel and C.number(UnitLevel("player"))
    local skillPattern=tooltipPattern(ITEM_MIN_SKILL or "Requires %s (%d)")
    local usePrefix=(ITEM_SPELL_TRIGGER_ONUSE or "Use:"):match("^(.-)%%s") or ITEM_SPELL_TRIGGER_ONUSE or "Use:"
    local afterUse=false
    local preview={}
    local itemLevelPattern=tooltipPattern(ITEM_MIN_LEVEL or "Requires Level %d")
    for i,line in ipairs(lines or {}) do
        if i>1 and C.readable(line) and type(line)=="table" then
            local text=C.text(line.leftText):gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r","")
            local already=text==(ITEM_SPELL_KNOWN or "Already known")
            if already then known=true end
            local first,second=text:match(skillPattern)
            if text~="" and not already and not first then
                local right=C.text(line.rightText)
                preview[#preview+1]=text..(right~="" and ("  "..right) or "")
            end
            if usePrefix~="" and text:sub(1,#usePrefix)==usePrefix then afterUse=true end
            if not afterUse then
                if first then
                    if tonumber(first) then first,second=second,first end
                    skillName,minSkill=first,tonumber(second)
                    profession=profession or first
                end
                local color=line.leftColor
                if text~="" and not text:match(itemLevelPattern) and (not first or first~=profession) and not blocked and C.readable(color) and color
                    and (C.number(color.r) or 0)>.8 and (C.number(color.g) or 1)<.35 and (C.number(color.b) or 1)<.35 then
                    blocked=text
                end
            end
        end
    end
    local skill,hasProfession
    if profession and C.professionSkill then skill,hasProfession=C.professionSkill(profession) end
    local unlearned=profession and C.professionSkill and not hasProfession
    local noSkill=minSkill and skill and skill<minSkill
    local unknownSkill=minSkill and not skill and not unlearned
    local lowLevel=minLevel and minLevel>1 and playerLevel and playerLevel<minLevel
    local info={}
    if minSkill then
        local progress=skill and (skill.." / "..minSkill) or ("Requires "..minSkill)
        info[#info+1]=(skillName~=profession and skillName or "Skill")..": "..progress
    end
    if minLevel and minLevel>1 then
        info[#info+1]="Level: "..(playerLevel and (playerLevel.." / "..minLevel) or ("Requires "..minLevel))
    end
    if known then
        info[#info+1]="|cffffd27aAlready known|r"
    elseif unlearned then
        info[#info+1]="|cffff7777Profession not learned|r"
    elseif noSkill or lowLevel then
        info[#info+1]="|cffff7777Requirements unmet|r"
    elseif blocked then
        info[#info+1]="|cffff7777"..blocked.."|r"
    elseif not lines or not next(lines) or minLevel==nil or unknownSkill then
        info[#info+1]="Requirements loading…"
    else
        info[#info+1]="|cff79dc9bReady to learn|r"
    end
    if #preview>0 then
        info[#info+1]=""
        for _,line in ipairs(preview) do info[#info+1]=line end
    end
    return table.concat(info,"\n"),profession
end
function C.itemTooltipText(data)
    local lines={}
    for i,line in ipairs(data or {}) do
        if i>1 and C.readable(line) and type(line)=="table" then
            local left,right=C.text(line.leftText),C.text(line.rightText)
            if left~="" then lines[#lines+1]=left..(right~="" and ("  "..right) or "") end
        end
    end
    return table.concat(lines,"\n")
end
local function getTooltip(o)
    if not (o and o.occupied) then return "" end
    local data=bagTooltip(o)
    if o.class==9 then return recipeDetails(o,data) end
    local contents=C.itemTooltipText(data)
    if contents~="" then return contents end
    return (o.kind or "").." "..(o.sub or "").."\nStack: "..o.count.."\nBag "..o.bag.." • Slot "..o.slot
end
inv.describe=getTooltip
local unusableCache,unusableLevel={},nil
function C.clearInventoryUsableCache() unusableCache={} end
local function itemUnusable(o,cat)
    if not (o and o.occupied) then return false end
    if cat~=2 and cat~=3 and o.class~=9 then return false end
    local lvl=UnitLevel and C.number(UnitLevel("player")) or 1
    if unusableLevel~=lvl then unusableCache={}; unusableLevel=lvl end
    local key=o.id
    if key and unusableCache[key]~=nil then return unusableCache[key] end
    local cant=false
    if C.bagItemUsable then
        local can=C.bagItemUsable(o.bag,o.slot,o.sub)
        if can==false then cant=true end
    else
        local full=(C_Item and C_Item.GetItemInfo) or GetItemInfo
        if full then
            local ok,_,_,_,_,minLevel=pcall(full,o.link~="" and o.link or o.id)
            if ok and (C.number(minLevel) or 0)>lvl then cant=true end
        end
    end
    if key then unusableCache[key]=cant end
    return cant
end
function inv:refresh()
    local items,byKey,total,used={}, {},0,0
    local totals={0,0,0,0,0,0,0,0}
    local api=C_Container
    if not (api and api.GetContainerNumSlots and api.GetContainerItemInfo) then
        self.slotsPill.text:SetText("Bags unavailable"); return
    end
    if self.carrying and not cursorItem() then self.carrying=false end
    scanObjectives()
    local upgrades=C.gearUpgrades and C.gearUpgrades() or {}
    local junkValue=0
    for bag=0,LAST_BAG do
        local n=C.number(api.GetContainerNumSlots(bag)) or 0
        for slot=1,n do
            local o=readSlot(bag,slot)
            -- (the count is of ordinary room: loot can't use the reagent bag)
            if bag~=REAGENT_BAG then total=total+1; if o.occupied then used=used+1 end end
            o.up=upgrades[o.key]==true
            byKey[o.key]=o
            local cat=category(o)
            o.unusable=not o.up and itemUnusable(o,cat)
            if cat==6 and not isKeep(o.id) then junkValue=junkValue+sellPrice(o) end
            local matches=self.query=="" or (o.name and o.name:lower():find(self.query,1,true))
            if matches then
                if cat~=8 then totals[1]=totals[1]+1 end
                totals[cat]=totals[cat]+1
            end
            if self.carrying or (matches and ((self.filter==1 and cat~=8) or cat==self.filter)) then items[#items+1]=o end
        end
    end
    self.junkValue=junkValue
    local byBag=self.carrying or self.sort==4
    local function group(o) return byBag and tostring(o.bag) or (category(o)..":"..detail(o)) end
    table.sort(items,function(a,b)
        local ga,gb=group(a),group(b)
        if ga~=gb then return ga<gb end
        if not byBag and a.up~=b.up then return a.up end
        if not byBag and self.sort==3 and a.quality~=b.quality then return (a.quality or -1)>(b.quality or -1) end
        if not byBag and self.sort~=1 and (a.name or "")~=(b.name or "") then return (a.name or "")<(b.name or "") end
        return a.bag==b.bag and a.slot<b.slot or a.bag<b.bag
    end)
    self.slotsPill.text:SetText(used.." / "..total.." slots")
    self.moneyPill.text:SetText(money(GetMoney and GetMoney()))
    local ctx,verb=self:context()
    local ctxNames={merchant="< Back to vendor",bank="Bank open",mail="< Back to mail",trade="< Back to trade",auction="< Back to auction"}
    self.ctxNow=ctx
    self.ctxPill:SetShown(ctx~=nil)
    self.bagSlotsButton:SetShown(ctx==nil)
    self.ctxPill.text:SetText(ctx and ctxNames[ctx] or "")
    self.sortLabel:SetText(self.carrying and "Bag" or sorts[self.sort])
    for i,t in ipairs(self.tags) do
        local active=self.filter==i
        local r,g,b=unpack(tagColors[i] or {.75,.88,.95})
        if totals[i]==0 and not active then r,g,b=.45,.49,.53 end
        t.label:SetTextColor(r,g,b)
        t.count:SetText(totals[i])
        t.bg:SetColorTexture(active and .15 or .085,active and .25 or .11,active and .29 or .13,1)
    end
    local pending=self.asking or self.pendingDestroy
    if pending and not same(pending,byKey[pending.key]) then self:endAsk() end
    if self.selected then
        if same(self.selected,byKey[self.selected.key]) then self.selected=byKey[self.selected.key] else self.selected=nil end
    end
    local y,col,header,lastGroup=0,0,0,nil
    local counts,values={},{}
    for _,o in ipairs(items) do
        local k=group(o); counts[k]=(counts[k] or 0)+1
        if category(o)==6 and not isKeep(o.id) then values[k]=(values[k] or 0)+sellPrice(o) end
    end
    -- (wide: two columns of sections, the next one where there's more room)
    local groups=0
    for _ in pairs(counts) do groups=groups+1 end
    local two=EXTRA>0 and groups>1
    local cols=two and math.floor((GRID_W-16)/2/STEP) or EXTRA>0 and math.floor(GRID_W/STEP) or COLS
    local x0,colW,other=0,two and math.floor((GRID_W-16)/2) or GRID_W,0
    for i,o in ipairs(items) do
        local key=group(o)
        if key~=lastGroup then
            if col>0 then y=y+STEP end
            if two and other<y then
                y,other=other,y
                x0=x0==0 and colW+16 or 0
            end
            col=0; header=header+1
            local name=byBag and bagName(o.bag) or detail(o)
            local extra=values[key] and ("  ·  "..money(values[key])) or ""
            if not byBag and category(o)==2 then extra="  ·  upgrades first" end
            self:section(header,name.."  ("..counts[key]..")"..extra,y,not byBag and tagColors[category(o)] or nil,x0,colW)
            y=y+22; lastGroup=key
        end
        local r=self:slot(i)
        r.button.slotData=o
        r.button:ClearAllPoints()
        r.button:SetPoint("TOPLEFT",self.content,"TOPLEFT",x0+col*STEP,-y)
        r.button:Show()
        -- (plain items get a quiet frame, so green and better stand out)
        local red,green,blue=color(o.quality or 0)
        if o.quality==1 then red,green,blue=.4,.44,.49 elseif o.quality==0 then red,green,blue=.24,.25,.27 end
        r.bg:SetColorTexture(red,green,blue,o.occupied and 1 or .3)
        r.icon:SetShown(o.occupied==true)
        if o.occupied then
            r.icon:SetTexture(o.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            r.icon:SetVertexColor(o.locked and .5 or 1,o.locked and .5 or 1,o.locked and .5 or 1,1)
        end
        r.questMark:SetShown(o.questIcon==true and not o.up and not o.unusable)
        r.keepMark:SetShown(o.occupied==true and isKeep(o.id))
        local mark=o.occupied==true and not isKeep(o.id) and markOf(o)
        r.junkMark:SetShown(mark and true or false)
        if mark then r.junkMark:SetTexture(mark=="once" and "Interface/MoneyFrame/UI-SilverIcon" or "Interface/MoneyFrame/UI-GoldIcon") end
        r.up:SetShown(o.up==true)
        r.unusable:SetShown(o.unusable==true)
        r.count:SetText(o.occupied and o.count>1 and tostring(o.count) or "")
        r.selected:SetShown(self.selected~=nil and self.selected.key==o.key)
        col=col+1
        if col==cols then col=0; y=y+STEP end
    end
    if col>0 then y=y+STEP end
    y=math.max(y,other)
    for i=#items+1,#self.slots do self.slots[i].button:Hide(); self.slots[i].button.slotData=nil end
    for i=header+1,#self.headers do self.headers[i]:Hide() end
    self.contentHeight=math.max(VIEW_HEIGHT,y)
    if #items==0 then self:section(1,"No matching items",0) end
    self.content:SetSize(GRID_W,self.contentHeight)
    self.appliedOffset=nil
    if self.scroll.UpdateScrollChildRect then self.scroll:UpdateScrollChildRect() end
    self:setOffset(self.offset)
    -- the selected item
    local o=self.selected
    self.itemName:SetText(o and (o.name or "Empty slot") or "Select an item")
    self.itemName:SetTextColor(color(o and o.quality or 1))
    -- gear: slot · armour / weapon type · item level
    local tagText=o and (detail(o)..(o.needed and " - Needed" or "")) or ""
    if o and o.occupied and category(o)==2 then
        local slotName=o.equip and o.equip~="" and _G[o.equip] or nil
        local parts={}
        if slotName and slotName~="" then parts[#parts+1]=slotName end
        if o.sub and o.sub~="" then
            -- red when you lack the skill for it (as the game's tooltip shows)
            -- (two results: called on its own, "x and f()" keeps only the first)
            local typeRed=false
            if C.bagItemUsable then
                local _,red=C.bagItemUsable(o.bag,o.slot,o.sub)
                typeRed=red
            end
            parts[#parts+1]=typeRed and ("|cffff3030"..o.sub.."|r") or o.sub
        end
        local il=C.itemLevel and o.link and C.itemLevel(o.link)
        if il and il>0 then parts[#parts+1]="ilvl "..il end
        local full=(C_Item and C_Item.GetItemInfo) or GetItemInfo
        local okL,_,_,_,_,minLevel=pcall(full,o.link~="" and o.link or o.id)
        minLevel=okL and C.number(minLevel) or 0
        if minLevel>1 then
            local low=minLevel>(UnitLevel("player") or 1)
            parts[#parts+1]=low and ("|cffff3030req "..minLevel.."|r") or ("req "..minLevel)
        end
        if #parts>0 then tagText=table.concat(parts," · ") end
    end
    local tooltip,recipeProfession=getTooltip(o)
    if recipeProfession then tagText=recipeProfession.." recipe" end
    local kept=o and o.occupied and isKeep(o.id) or false
    if kept and tagText~="" then tagText=tagText.." · Keep" elseif kept then tagText="Keep" end
    self.itemTag:SetText(tagText)
    local tr,tg,tb=unpack(tagColors[o and category(o) or 7])
    self.itemTag:SetTextColor(tr,tg,tb)
    local cmp=o and category(o)==2 and compare(o)
    if self.nativeDestroy and not same(self.nativeDestroy,o) then self.nativeDestroy=nil end
    if self.nativeDestroy then
        local bag=bagName(o.bag)
        self.itemInfo:SetText(("Open WoW’s bags with your normal bag control. Select the item in %s, slot %d, and use WoW’s Destroy action."):format(bag,o.slot))
    else
        self.itemInfo:SetText(cmp or tooltip)
    end
    self.detailBody:SetHeight(math.max(1,self.itemInfo:GetStringHeight()))
    if self.detailScroll.UpdateScrollChildRect then self.detailScroll:UpdateScrollChildRect() end
    local detailKey=o and (o.key..":"..tostring(o.id)..":"..tostring(self.nativeDestroy~=nil)) or ""
    if detailKey~=self.detailKey then
        self.detailKey=detailKey
        self.detailScroll:SetVerticalScroll(0)
    else
        local max=math.max(0,self.detailBody:GetHeight()-self.detailScroll:GetHeight())
        self.detailScroll:SetVerticalScroll(math.min(max,self.detailScroll:GetVerticalScroll()))
    end
    self.status:SetText(self.message or "")
    local enabled=o and o.occupied and not self.carrying and not combat() and not o.locked
    local canSplit=enabled and o.count>1
    local gear=o and o.occupied and category(o)==2
    self.keepBtn:SetShown(not not (o and o.occupied and o.id and not self.carrying))
    self.junkBtn:SetShown(self.keepBtn:IsShown())
    self.keepLabel:SetText(kept and "Kept" or "Keep")
    local junked=o and o.occupied and not kept and category(o)==6 or false
    local mark=junked and markOf(o)
    self.junkMark:SetText(mark=="once" and "Junk once" or mark and "Junk always" or "Junk")
    C.chrome(self.keepBtn.face,kept and "active" or "choice")
    C.chrome(self.junkBtn.face,junked and "active" or "choice")
    self.pick:SetShown(not not enabled)
    self.minus:SetShown(not not canSplit); self.plus:SetShown(not not canSplit); self.split:SetShown(not not canSplit)
    self.splitLabel:SetText("Split "..self.amount)
    -- With no window open there's no Equip row, so Move and Split go up
    -- into its place and Destroy stays inside the box.
    local up=ctx and 0 or 30
    self.pick:SetPoint("TOPLEFT",7,-290+up); self.cancel:SetPoint("TOPLEFT",7,-290+up)
    self.minus:SetPoint("TOPLEFT",7,-320+up); self.split:SetPoint("TOPLEFT",41,-320+up); self.plus:SetPoint("TOPLEFT",135,-320+up)
    self.destroyBtn:SetPoint("TOPLEFT",7,-319)
    self.destroyBtn:SetShown(not not (enabled and not ctx and not kept))
    self.cancel:SetShown(not not self.carrying)
    -- Equip as its own button when the main one sells / deposits
    if not combat() then
        local id=o and o.link and o.link:match("item:(%d+)")
        self.equipBtn:SetAttribute("macrotext",id and ("/equip item:"..id) or nil)
        self.equipBtn:SetShown(not not (enabled and gear and ctx))
    end
    self:updateAction(o)
    self:refreshBagSlots()
end
local function shown(name) local f=_G[name]; return f and f.IsShown and f:IsShown() end
function inv:context()
    if shown("MerchantFrame") then return "merchant","Sell" end
    if shown("BankFrame") then return "bank","Put in bank" end
    if shown("SendMailFrame") then return "mail","Attach to mail" end
    if shown("TradeFrame") then return "trade","Add to trade" end
    if shown("AuctionFrame") or shown("AuctionHouseFrame") then return "auction","Put up for auction" end
end
function inv:updateAction(o)
    local ctx,verb=self:context()
    local item=o and o.occupied and not self.carrying and not o.locked
    if not verb and item then
        if replaceableBag(o) then verb="Choose bag slot"
        elseif self.isGear(o) then verb="Equip"
        else verb="Use" end
    end
    -- Sell junk instead, at a vendor with nothing picked
    local junk=ctx=="merchant" and (self.junkValue or 0)>0
    self.junk:SetShown(junk)
    if junk then
        self.junkLabel:SetText("Sell all junk"..((self.junkValue or 0)>0 and ("  ·  "..money(self.junkValue)) or ""))
    end
    if combat() then
        -- can't re-aim in a fight: shows what it's aimed at
        self.actLabel:SetText(self.actKey and ((self.actVerb or "Use").." (aimed before combat)") or "Leave combat")
        return
    end
    local key=item and (o.bag.." "..o.slot) or nil
    local keepLocked=ctx=="merchant" and item and isKeep(o.id)
    -- (with a window open the click itself moves the item: see build)
    self.actCtx=ctx
    self.actSlot=(item and not keepLocked) and {o.bag,o.slot} or nil
    local bindKey=(not keepLocked) and key or nil
    if bindKey~=self.actKey or verb~=self.actVerb then
        -- gear with nothing open: the game's /equip; else its item use
        local id=o and o.link and o.link:match("item:(%d+)")
        if bindKey and not ctx and verb=="Equip" and id then
            self.act:SetAttribute("type","macro")
            self.act:SetAttribute("macrotext","/equip item:"..id)
            self.act:SetAttribute("item",nil)
        else
            self.act:SetAttribute("type",(bindKey and not ctx and verb~="Choose bag slot") and "item" or nil)
            self.act:SetAttribute("item",bindKey)
            self.act:SetAttribute("macrotext",nil)
        end
        self.actKey,self.actVerb=bindKey,verb
    end
    self.act:SetShown(key~=nil)
    local label=verb or ""
    if ctx=="merchant" and item then
        if keepLocked then
            label="Kept (won't sell)"
        else
            local price=sellPrice(o)
            label=price>0 and ("Sell  ·  "..money(price)) or "Can't be sold"
        end
    end
    self.actLabel:SetText(label)
end
-- Selling junk: what's marked, and grey items unless kept. Quest items never.
-- UseContainerItem sells only while a vendor is open and USES the item
-- otherwise, so the vendor is looked for again before each one.
local merchantOpen=false
local function vendorUp() return merchantOpen and shown("MerchantFrame") and not combat() and not cursorBusy() end
-- (byItself: what Polestar is selling at the same moment is left to it)
local function junkSlots(greys,byItself)
    local api,list=C_Container,{}
    local theirs=byItself and polestar(nil,"On","sellJunk")==true
    scanObjectives()
    for bag=0,LAST_BAG do
        for slot=1,(C.number(api.GetContainerNumSlots(bag)) or 0) do
            local info=api.GetContainerItemInfo(bag,slot)
            if info and not info.hasNoValue and not info.isLocked then
                local o=readSlot(bag,slot)
                if o.occupied and category(o)==6 and not isKeep(o.id) and not guideNeeds(o.id) and (greys or isMarked(o))
                    and not (theirs and polestar("Vendor","JunkAt",bag,slot)) then
                    o.value=sellPrice(o)
                    list[#list+1]=o
                end
            end
        end
    end
    return list
end
local selling
local function endSelling()
    local s=selling
    selling=nil
    if not s then return end
    if s.n>0 then
        local msg="Sold "..s.n.." junk item"..(s.n==1 and "" or "s")
        if C.toastOn("junk") and C.toast then
            C.toast(msg..(s.value>0 and (" for "..C.money(s.value)) or ""),"Interface/Icons/INV_Misc_Coin_01",.95,.82,.25,{key="junk",secs=6})
        end
        if s.byHand then return notice(inv,msg..".") end
    elseif s.byHand then return notice(inv,s.tried and "The vendor didn't take them." or "No junk to sell.") end
    if C.refresh then C.refresh() end
end
local function sellStep()
    local s=selling
    if not s then return end
    -- (sold is what has left its slot, not what was asked for)
    local waiting={}
    for _,o in ipairs(s.sent) do
        local now=readSlot(o.bag,o.slot)
        if now.occupied and now.link==o.link and now.count==o.count then waiting[#waiting+1]=o
        else s.n=s.n+1; s.value=s.value+o.value; s.idle=0 end
    end
    s.idle=s.idle+1
    if not vendorUp() or s.idle>4 then return endSelling() end
    s.sent=waiting
    local left={}
    for _,o in ipairs(waiting) do left[o.key]=true end
    local use=C_Container.UseContainerItem or UseContainerItem
    local sent=#waiting
    for _,o in ipairs(junkSlots(s.greys,not s.byHand)) do
        if sent>=8 or not vendorUp() then break end
        -- (each is asked for twice at most)
        local tries=s.tries[o.key..o.link] or 0
        if tries<2 then
            s.tries[o.key..o.link]=tries+1
            if not left[o.key] then s.sent[#s.sent+1]=o; sent=sent+1 end
            s.tried=true
            pcall(use,o.bag,o.slot)
        end
    end
    if #s.sent==0 then return endSelling() end
    C_Timer.After(.4,sellStep)
end
local function startSelling(greys,byHand)
    if selling then return end
    selling={sent={},tries={},n=0,value=0,idle=0,greys=greys,byHand=byHand}
    sellStep()
end
function inv:sellJunk()
    if combat() then return notice(self,"Leave combat first.") end
    startSelling(true,true)
end
-- Settings > Sell junk: by itself when a vendor opens
function C.junkMode() return C.db and C.db.sellJunk or "marked" end
do
    local visit=0
    local vendor=CreateFrame("Frame")
    vendor:RegisterEvent("MERCHANT_SHOW"); vendor:RegisterEvent("MERCHANT_CLOSED"); vendor:RegisterEvent("PLAYER_ENTERING_WORLD"); vendor:RegisterEvent("BAG_UPDATE_DELAYED")
    vendor:SetScript("OnEvent",function(_,event)
        if event=="PLAYER_ENTERING_WORLD" then C_Timer.After(5,function() bagsReady=true; shareMarks(); dropSpentMarks() end) return end
        if event=="BAG_UPDATE_DELAYED" then dropSpentMarks() return end
        merchantOpen=event=="MERCHANT_SHOW"
        visit=visit+1
        local this=visit
        if merchantOpen and C.junkMode()~="off" then
            C_Timer.After(.4,function()
                if visit==this and vendorUp() then startSelling(C.junkMode()=="all",false) end
            end)
        end
    end)
end
function inv:capacity()
    local api=C_Container
    if not (api and api.GetContainerNumSlots and api.GetContainerNumFreeSlots) then return end
    local used,total=0,0
    for bag=0,(NUM_BAG_SLOTS or 4) do
        local slots=C.number(api.GetContainerNumSlots(bag)) or 0
        if slots>0 then
            local free=C.number(api.GetContainerNumFreeSlots(bag))
            if not free then return end
            used=used+slots-free
            total=total+slots
        end
    end
    if total>0 then return used.."/"..total end
end
C.register("bags","Bags",inv)
local opener=CreateFrame("Frame")
-- (a vendor, the mailbox, a trade and the auction house open their own
-- pages: Shop.lua, Windows.lua, Auction.lua)
for _,e in ipairs({"BANKFRAME_OPENED"}) do pcall(opener.RegisterEvent,opener,e) end
opener:SetScript("OnEvent",function()
    if C.db and C.db.gameBags=="show" then return end
    -- (the game's bags are left as they are: closing them from here ran
    -- the game's window code as ours and tainted the gamepad UI's
    -- window controls and Interact)
    C_Timer.After(0,function()
        if C.selectPage then pcall(C.selectPage,"bags",true) end
    end)
end)

---------------------------------------------------------------------------
-- Auto-open lootable containers & loot notifications
---------------------------------------------------------------------------
do
    local STEP,RETRY=0.4,{20,120,600}
    local WINDOWS={"MerchantFrame","MailFrame","BankFrame","GuildBankFrame","AuctionHouseFrame",
        "AuctionFrame","TradeFrame","GossipFrame","QuestFrame","ClassTrainerFrame"}
    local BUSY_FRAMES={vendor={"MerchantFrame"},mail={"MailFrame"},bank={"BankFrame"},
        guildbank={"GuildBankFrame"},auction={"AuctionHouseFrame","AuctionFrame"},
        trade={"TradeFrame"},gossip={"GossipFrame"},quest={"QuestFrame"}}
    local BUSY_OPEN={MERCHANT_SHOW="vendor",MAIL_SHOW="mail",BANKFRAME_OPENED="bank",
        GUILDBANKFRAME_OPENED="guildbank",AUCTION_HOUSE_SHOW="auction",TRADE_SHOW="trade",
        GOSSIP_SHOW="gossip",QUEST_DETAIL="quest",QUEST_GREETING="quest",
        QUEST_PROGRESS="quest",QUEST_COMPLETE="quest"}
    local BUSY_CLOSE={MERCHANT_CLOSED="vendor",MAIL_CLOSED="mail",BANKFRAME_CLOSED="bank",
        GUILDBANKFRAME_CLOSED="guildbank",AUCTION_HOUSE_CLOSED="auction",TRADE_CLOSED="trade",
        GOSSIP_CLOSED="gossip",QUEST_FINISHED="quest"}
    local SELF_LOOT_GLOBALS={
        {"LOOT_ITEM_SELF","^You receive loot: (.+)$"},
        {"LOOT_ITEM_SELF_MULTIPLE","^You receive loot: (.+)[x×]%d+%.?$"},
        {"LOOT_ITEM_PUSHED_SELF","^You receive item: (.+)$"},
        {"LOOT_ITEM_PUSHED_SELF_MULTIPLE","^You receive item: (.+)[x×]%d+%.?$"},
        {"LOOT_ITEM_CREATED_SELF","^You create: (.+)$"},
        {"LOOT_ITEM_CREATED_SELF_MULTIPLE","^You create: (.+)[x×]%d+%.?$"},
        {"LOOT_ITEM_BONUS_ROLL_SELF","^You receive bonus loot: (.+)$"},
        {"LOOT_ITEM_BONUS_ROLL_SELF_MULTIPLE","^You receive bonus loot: (.+)[x×]%d+%.?$"},
        {"LOOT_ROLL_YOU_WON","^You won: (.+)$"},
    }
    local SELF_MONEY_GLOBALS={
        {"YOU_LOOT_MONEY","^You loot (.+)$"},
        {"LOOT_MONEY_SPLIT","^Your share of the loot is (.+)$"},
    }
    local busy,lootOpen,lootOpenAt,blocked={},false,0,false
    local skip,rounds,tipOpen,dead={},{},{},{}
    local queued,using,lastKey,tries,lastUse=false,false,nil,0,nil
    local pendingOpens,pendingGear,upgradeQueue,promptedLinks,activeUpgrade={},{},{},{},nil
    local equippedBySlot,equippedReady={},false
    local schedule,selfLootPats,selfMoneyPats,pumpUpgradePrompt,scanLootedGear
    local function clear(t) for k in pairs(t) do t[k]=nil end end
    -- (one of the game's message texts as a pattern)
    local function fmtPattern(fmt)
        if type(fmt)~="string" then return nil end
        local out=fmt:gsub("%%%d?%$?s","\1"):gsub("%%%d?%$?d","\2")
        out=out:gsub("[%(%)%.%+%-%*%?%[%]%^%$%%]","%%%0")
        out=out:gsub("\1","(.+)"):gsub("\2","(%%d+)")
        return "^"..out.."$"
    end
    C.messagePattern=fmtPattern
    local function isSelfLootMsg(msg)
        if not selfLootPats then
            selfLootPats={}
            for _,pair in ipairs(SELF_LOOT_GLOBALS) do
                selfLootPats[#selfLootPats+1]=fmtPattern(_G[pair[1]]) or pair[2]
            end
        end
        for _,pat in ipairs(selfLootPats) do if msg:match(pat) then return true end end
        return false
    end
    local function matchSelfMoney(msg)
        if not selfMoneyPats then
            selfMoneyPats={}
            for _,pair in ipairs(SELF_MONEY_GLOBALS) do
                selfMoneyPats[#selfMoneyPats+1]=fmtPattern(_G[pair[1]]) or pair[2]
            end
        end
        for _,pat in ipairs(selfMoneyPats) do
            local coin=msg:match(pat)
            if coin and coin~="" then return coin:gsub("%.$","") end
        end
    end
    local function extractLinkAndQty(msg)
        local link=msg:match("(|c%x+|Hitem:[^|]+|h%[.-%]|h|r)")
            or msg:match("(|cn[^:]+:|Hitem:[^|]+|h%[.-%]|h|r)")
            or msg:match("(|Hitem:[^|]+|h%[.-%]|h)")
        if not link then return end
        local qty=tonumber(msg:match("|h|r%s*[x×](%d+)")) or tonumber(msg:match("%]%s*[x×](%d+)")) or 1
        return link,qty
    end
    local function itemVisual(linkOrId,fallbackQuality)
        local icon=(C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(linkOrId))
            or (GetItemIcon and GetItemIcon(linkOrId))
        if not icon and C_Item and C_Item.GetItemInfoInstant then
            local ok,_,_,_,_,tex=pcall(C_Item.GetItemInfoInstant,linkOrId)
            if ok and tex then icon=tex end
        end
        local q=fallbackQuality
        if not q and C_Item and C_Item.GetItemInfo then
            local ok,_,_,quality=pcall(C_Item.GetItemInfo,linkOrId)
            if ok then q=C.number(quality) end
        elseif not q and GetItemInfo then
            local ok,_,_,quality=pcall(GetItemInfo,linkOrId)
            if ok then q=C.number(quality) end
        end
        if not q and type(linkOrId)=="string" then
            q=tonumber(linkOrId:match("^|cnIQ(%d+):"))
            local hr,hg,hb=linkOrId:match("^|c%x%x(%x%x)(%x%x)(%x%x)")
            if not q and hr then return icon,tonumber(hr,16)/255,tonumber(hg,16)/255,tonumber(hb,16)/255 end
        end
        local c=q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
        if c and C.number(c.r) then return icon,c.r,c.g,c.b,q end
        return icon,nil,nil,nil,q
    end
    -- "Your skill in Mining has increased to 45.": professions with their
    -- icon and cap, weapon skills and Defense too.
    local skillUpPat,skillNewPat
    local SKILLICON={wand="INV_Wand_01",bow="INV_Weapon_Bow_05",gun="INV_Weapon_Rifle_01",crossbow="INV_Weapon_Crossbow_01",
        thrown="INV_ThrowingKnife_02",stave="INV_Staff_08",dagger="INV_Weapon_ShortBlade_05",sword="INV_Sword_04",mace="INV_Mace_01",
        axe="INV_Axe_01",polearm="INV_Spear_06",["fist weapon"]="INV_Gauntlets_04",defense="Ability_Defend"}
    local function skillToast(msg)
        skillUpPat=skillUpPat or fmtPattern(_G.ERR_SKILL_UP_SI) or "^Your skill in (.+) has increased to (%d+)%.?$"
        skillNewPat=skillNewPat or fmtPattern(_G.ERR_SKILL_GAINED_S) or "^You have gained the (.+) skill%.?$"
        local name,rank=msg:match(skillUpPat)
        -- (some languages put the number first)
        if name and not tonumber(rank) and tonumber(name) then name,rank=rank,name end
        if not name then name=msg:match(skillNewPat) end
        if not name then return end
        local icon,cap
        if GetProfessions and GetProfessionInfo then
            local list={pcall(GetProfessions)}
            for i=2,8 do
                if C.number(list[i]) then
                    local ok,pname,tex,_,max=pcall(GetProfessionInfo,list[i])
                    if ok and C.text(pname)==name then icon,cap=tex,C.number(max) end
                end
            end
        end
        if not cap and C.skillCap then cap=C.skillCap(name) end
        local pic=not icon and SKILLICON[(name:lower():gsub("^two%-handed ",""):gsub("s$",""))]
        if pic then icon="Interface/Icons/"..pic end
        local text=rank and ("Skill up: |cffffffff"..name.." "..rank.."|r"..(cap and cap>0 and ("|cff9fb3c4 / "..cap.."|r") or "")) or ("New skill: |cffffffff"..name.."|r")
        C.toast(text,icon or "Interface/Icons/Ability_MeleeDamage",.45,.62,1,{key="skill:"..name})
    end
    local function snapshotEquipped()
        for slot=1,19 do
            local link=GetInventoryItemLink and C.text(GetInventoryItemLink("player",slot)) or ""
            equippedBySlot[slot]=link~="" and link or nil
        end
        equippedReady=true
    end
    local function checkEquippedToast(slotArg)
        if not equippedReady then snapshotEquipped(); return end
        if type(slotArg)=="number" and (slotArg<1 or slotArg>19) then return end
        local lo,hi=type(slotArg)=="number" and slotArg or 1,type(slotArg)=="number" and slotArg or 19
        for slot=lo,hi do
            local cur=GetInventoryItemLink and C.text(GetInventoryItemLink("player",slot)) or ""
            local prev=equippedBySlot[slot]
            equippedBySlot[slot]=cur~="" and cur or nil
            if cur~="" and cur~=prev and C.toastOn("equip") and C.toast then
                local icon,r,g,b=itemVisual(cur)
                local slotName=C.slotLabel and C.slotLabel(slot)
                C.toast("Equipped "..cur..(slotName and ("  |cff9fb3c4("..slotName..")|r") or ""),icon,r,g,b)
            end
        end
    end
    local function isQuestLoot(linkOrId)
        local id=type(linkOrId)=="number" and linkOrId or tonumber(C.text(linkOrId):match("item:(%d+)"))
        local name=type(linkOrId)=="string" and linkOrId:match("|h%[(.-)%]|h") or nil
        local class,bind
        local inst=C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
        if inst and (id or linkOrId) then
            local ok,_,_,_,_,_,c=pcall(inst,id or linkOrId)
            if ok then class=C.number(c) end
        end
        local full=C_Item and C_Item.GetItemInfo or GetItemInfo
        if full and (id or linkOrId) then
            local ok,n,_,_,_,_,_,_,_,_,_,_,c,_,b=pcall(full,id or linkOrId)
            if ok then
                if not name and C.text(n)~="" then name=C.text(n) end
                class=class or C.number(c); bind=C.number(b)
            end
        end
        return isQuestItem(id,name,class,bind)
    end
    local function addLoot(cur,label,qty,dedupeKey,itemRef)
        if not cur or not label or label=="" then return end
        local k=dedupeKey or label
        if cur.seen[k] then return end
        cur.seen[k]=true
        local quest=isQuestLoot(itemRef or label)
        if quest then cur.hasQuest=true end
        cur.items[#cur.items+1]=((qty and qty>1) and (label.." x"..qty) or label)..(quest and " |cffffd100[Quest]|r" or "")
    end
    local function activeOpen()
        local now=GetTime()
        for i=#pendingOpens,1,-1 do
            local cur=pendingOpens[i]
            if now-cur.at>3 and cur.flushed then table.remove(pendingOpens,i) end
        end
        for i=#pendingOpens,1,-1 do
            local cur=pendingOpens[i]
            if not cur.flushed and cur.confirmed and now-cur.at<2.5 then return cur end
        end
        for i=#pendingOpens,1,-1 do
            local cur=pendingOpens[i]
            if not cur.flushed and now-cur.at<2.5 then return cur end
        end
    end
    local function collectLootSlots()
        local cur=activeOpen()
        if not cur or not GetNumLootItems then return end
        for i=1,(C.number(GetNumLootItems()) or 0) do
            local _,name,qty=GetLootSlotInfo(i)
            local link=GetLootSlotLink and GetLootSlotLink(i)
            local label=C.text(link)
            if label=="" then label=C.text(name) end
            if label~="" then addLoot(cur,label,C.number(qty),link and link:match("item:(%d+)") or label,link or label) end
        end
    end
    local function flushOpen(cur)
        if not cur or cur.flushed then return end
        if not cur.confirmed and #cur.items==0 then return end
        cur.flushed=true
        local msg="Opened "..(cur.link or cur.name or "container")
            ..(#cur.items>0 and (" -> "..table.concat(cur.items,", ")) or "")
        if DEFAULT_CHAT_FRAME then
            DEFAULT_CHAT_FRAME:AddMessage("|cff7fd4f5ThorCompanion|r "..msg)
        end
        if C.toastOn("open") and C.toast then
            C.toast(msg,cur.icon,cur.hasQuest and 1 or .95,cur.hasQuest and .82 or .78,cur.hasQuest and .18 or .32,cur.hasQuest and {quest=true} or nil)
        end
        if C.currentPage and C.currentPage()=="bags" then
            inv.message=msg:gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|cn[^:]+:",""):gsub("|H[^|]*|h",""):gsub("|h",""):gsub("|r","")
            if C.refresh then C.refresh() end
        end
    end
    local function confirmPendingOpens()
        local api=C_Container
        if not (api and api.GetContainerItemInfo) then return end
        local now=GetTime()
        for _,cur in ipairs(pendingOpens) do
            if not cur.confirmed and now-cur.at<=3 then
                local nowInfo=api.GetContainerItemInfo(cur.bag,cur.slot)
                if not nowInfo or nowInfo.itemID~=cur.id or (nowInfo.stackCount or 1)<cur.count then
                    cur.confirmed=true
                    if C_Timer and C_Timer.After then
                        C_Timer.After(0.45,function() flushOpen(cur) end)
                    else
                        flushOpen(cur)
                    end
                end
            end
        end
    end

    local function autoOpenOn()
        return C.db and C.db.autoOpen==true and not blocked
    end
    local function anyFrameShown(names)
        for _,name in ipairs(names) do
            local w=_G[name]
            if type(w)=="table" and w.IsShown then
                local ok,shown=pcall(w.IsShown,w)
                if ok and shown then return name end
            end
        end
        return nil
    end
    local function windowOpen()
        return anyFrameShown(WINDOWS)~=nil
    end
    local function pruneStaleState()
        local now=GetTime()
        for k,at in pairs(busy) do
            local frames=BUSY_FRAMES[k]
            if frames and (type(at)~="number" or now-at>1.5) and not anyFrameShown(frames) then
                busy[k]=nil
            end
        end
        if lootOpen and now-lootOpenAt>1.0 then
            local n=GetNumLootItems and (C.number(GetNumLootItems()) or 0) or 0
            local lfShown=LootFrame and LootFrame.IsShown and select(2,pcall(LootFrame.IsShown,LootFrame))
            if n==0 and not lfShown then lootOpen=false end
        end
    end
    local function freeBagSlots()
        local api=C_Container
        if not (api and api.GetContainerNumFreeSlots) then return 1 end
        local free=0
        for bag=0,(NUM_BAG_SLOTS or 4) do
            local n=C.number(api.GetContainerNumFreeSlots(bag)) or 0
            free=free+n
        end
        return free
    end
    local function canOpenNow()
        if not autoOpenOn() then return false end
        pruneStaleState()
        if InCombatLockdown and InCombatLockdown() then return false end
        if UnitAffectingCombat and UnitAffectingCombat("player") then return false end
        if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return false end
        if (UnitCastingInfo and UnitCastingInfo("player")) or (UnitChannelInfo and UnitChannelInfo("player")) then return false end
        if lootOpen or next(busy) or windowOpen() then return false end
        if (CursorHasItem and CursorHasItem()) or (SpellIsTargeting and SpellIsTargeting()) then return false end
        return freeBagSlots()>=1
    end
    local function cleanTipText(s)
        if type(s)~="string" then return "" end
        return s:gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|cn[^:]+:",""):gsub("|r",""):match("^%s*(.-)%s*$") or ""
    end
    local function tipScan(bag,slot,needle)
        if type(needle)~="string" or needle=="" or not (C_TooltipInfo and C_TooltipInfo.GetBagItem) then return false,false end
        local ok,found,hasLines=pcall(function()
            local data=C_TooltipInfo.GetBagItem(bag,slot)
            local lines=type(data)=="table" and C.readable(data) and C.readable(data.lines) and data.lines
            if type(lines)~="table" or #lines==0 then return false,false end
            for _,line in ipairs(lines) do
                local txt=cleanTipText(line and line.leftText)
                if txt==needle then return true,true end
            end
            return false,true
        end)
        return ok and found or false, ok and hasLines or false
    end
    local function isOpenable(bag,slot)
        local api=C_Container
        local info=api and api.GetContainerItemInfo and api.GetContainerItemInfo(bag,slot)
        if type(info)~="table" or not info.itemID or info.isLocked then return nil end
        local id=info.itemID
        if dead[id] or (info.quality or 0)>=4 then return nil end
        local inst=C_Item and C_Item.GetItemInfoInstant
        if inst then
            local ok,_,_,_,_,_,classID=pcall(inst,id)
            if ok and classID==12 then return nil end -- quest item
        end
        local hasTipApi=C_TooltipInfo and C_TooltipInfo.GetBagItem~=nil
        local locked,hasLines=false,false
        if type(LOCKED)=="string" and LOCKED~="" and hasTipApi then
            locked,hasLines=tipScan(bag,slot,LOCKED)
            if locked then return nil end
        end
        if type(ITEM_OPENABLE)=="string" and ITEM_OPENABLE~="" and hasTipApi then
            if tipOpen[id]==false and not info.hasLoot then return nil end
            local openText,linesReady=tipScan(bag,slot,ITEM_OPENABLE)
            hasLines=hasLines or linesReady
            if openText then
                tipOpen[id]=true
                return info
            end
            if info.hasLoot and hasLines then
                return info
            end
            local cached=not (C_Item and C_Item.IsItemDataCachedByID) or C_Item.IsItemDataCachedByID(id)
            if hasLines and cached and not info.hasLoot then tipOpen[id]=false end
            return nil
        end
        return info.hasLoot and info or nil
    end
    local function keyFor(bag,slot,info)
        return bag..":"..slot..":"..tostring(info.itemID)..":"..tostring(info.stackCount)
    end
    local function coolingDown(key)
        local s=skip[key]
        return s~=nil and GetTime()-s.at<s.wait
    end
    local function findNext()
        local api=C_Container
        if not (api and api.GetContainerNumSlots) then return end
        for bag=0,(NUM_BAG_SLOTS or 4) do
            for slot=1,(C.number(api.GetContainerNumSlots(bag)) or 0) do
                local ok,info=pcall(isOpenable,bag,slot)
                if ok and info and not coolingDown(keyFor(bag,slot,info)) then return bag,slot,info end
            end
        end
    end
    local function step()
        queued=false
        if not canOpenNow() then return end
        if lastUse then
            local prev=C_Container.GetContainerItemInfo(lastUse.bag,lastUse.slot)
            if not prev or prev.itemID~=lastUse.id or (prev.stackCount or 1)<lastUse.count then
                lastKey,tries=nil,0
            end
            lastUse=nil
        end
        local bag,slot,info=findNext()
        if not bag then return end
        local key=keyFor(bag,slot,info)
        if key==lastKey then
            tries=tries+1
            if tries>=2 then
                local n=(rounds[key] or 0)+1
                rounds[key]=n
                local wait=RETRY[n] or RETRY[#RETRY]
                skip[key]={at=GetTime(),wait=wait}
                lastKey,tries=nil,0
                if C_Timer and C_Timer.After then C_Timer.After(wait+0.5,schedule) end
                schedule()
                return
            end
        else
            lastKey,tries=key,0
        end
        local use=(C_Container and C_Container.UseContainerItem) or UseContainerItem
        if not use then return end
        local name=C.text(info.hyperlink):match("|h%[(.-)%]|h") or C.text(info.itemName) or ("Item "..info.itemID)
        local entry={bag=bag,slot=slot,id=info.itemID,count=info.stackCount or 1,
            link=C.text(info.hyperlink)~="" and info.hyperlink or nil,name=name,icon=info.iconFileID,
            at=GetTime(),items={},seen={},confirmed=false,flushed=false}
        pendingOpens[#pendingOpens+1]=entry
        while #pendingOpens>8 do table.remove(pendingOpens,1) end
        lastUse={bag=bag,slot=slot,id=info.itemID,count=info.stackCount or 1}
        using=true
        local ok=pcall(use,bag,slot)
        using=false
        if not ok then
            table.remove(pendingOpens)
        elseif C_Timer and C_Timer.After then
            C_Timer.After(0.9,function() flushOpen(entry) end)
        end
        if not blocked and C_Timer and C_Timer.After then C_Timer.After(STEP,schedule) end
    end
    schedule=function()
        if queued or not autoOpenOn() then return end
        queued=true
        if C_Timer and C_Timer.After then C_Timer.After(STEP,step) else step() end
    end
    local function equipPromptOn()
        return not (C.db and C.db.equipPrompt==false)
    end
    local function summarizeUpgrade(up)
        if not up.curLink then return ("Empty %s slot"):format(up.slotName or "gear") end
        if C.compareLines then
            local text=C.compareLines(up.link,up.curLink,2)
            if text and text~="" then
                local parts={}
                for line in text:gmatch("[^\n]+") do
                    if not line:find("Scored by",1,true) then parts[#parts+1]=line end
                end
                return table.concat(parts,"  ·  ")
            end
        end
        return ("vs %s (ilvl %d)"):format(up.curLink:match("|h%[(.-)%]|h") or "worn",up.curIlvl or 0)
    end
    local function dismissUpgrade()
        activeUpgrade=nil
        if C.hideUpgradePrompt then C.hideUpgradePrompt() end
        pumpUpgradePrompt()
    end
    local function stillValidUpgrade(up)
        if not up then return false end
        local cur=GetInventoryItemLink and GetInventoryItemLink("player",up.targetSlot)
        if cur and cur==up.link then return false end
        local info=C_Container and C_Container.GetContainerItemInfo and C_Container.GetContainerItemInfo(up.bag,up.slot)
        return type(info)=="table" and info.itemID==up.itemID and not info.isLocked
    end
    pumpUpgradePrompt=function()
        if not equipPromptOn() then
            clear(upgradeQueue); activeUpgrade=nil
            if C.hideUpgradePrompt then C.hideUpgradePrompt() end
            return
        end
        if InCombatLockdown and InCombatLockdown() then return end
        if activeUpgrade and not stillValidUpgrade(activeUpgrade) then
            activeUpgrade=nil
            if C.hideUpgradePrompt then C.hideUpgradePrompt() end
        end
        while not activeUpgrade and #upgradeQueue>0 do
            local cand=table.remove(upgradeQueue,1)
            local fresh=C.inspectBagUpgrade and C.inspectBagUpgrade(cand.bag,cand.slot)
            if fresh then
                fresh.summary=summarizeUpgrade(fresh)
                if C.showUpgradePrompt and C.showUpgradePrompt(fresh,function()
                    if C_Timer and C_Timer.After then
                        C_Timer.After(0.2,function() pumpUpgradePrompt() end)
                    end
                end,dismissUpgrade) then
                    activeUpgrade=fresh
                end
            end
        end
        if not activeUpgrade and C.hideUpgradePrompt then C.hideUpgradePrompt() end
    end
    local function queueGearCheck(link)
        if not equipPromptOn() or not link then return end
        local id=tonumber(link:match("item:(%d+)"))
        if not id then return end
        local inst=(C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
        if inst then
            local ok,_,_,_,_,_,classID=pcall(inst,id)
            if ok and classID and classID~=2 and classID~=4 then return end
        end
        pendingGear[id]={at=GetTime(),link=link}
    end
    scanLootedGear=function()
        if not (equipPromptOn() and C.inspectBagUpgrade and C_Container and C_Container.GetContainerNumSlots) then
            clear(pendingGear); return
        end
        local now=GetTime()
        for id,p in pairs(pendingGear) do if now-p.at>8 then pendingGear[id]=nil end end
        if not next(pendingGear) then pumpUpgradePrompt(); return end
        local full=(C_Item and C_Item.GetItemInfo) or GetItemInfo
        for bag=0,(NUM_BAG_SLOTS or 4) do
            for slot=1,(C.number(C_Container.GetContainerNumSlots(bag)) or 0) do
                local info=C_Container.GetContainerItemInfo(bag,slot)
                local p=type(info)=="table" and info.itemID and pendingGear[info.itemID]
                if p and info.hyperlink then
                    if not full or full(info.hyperlink) then
                        pendingGear[info.itemID]=nil
                        if not promptedLinks[info.hyperlink] or now-promptedLinks[info.hyperlink]>30 then
                            local up=C.inspectBagUpgrade(bag,slot)
                            if up then
                                promptedLinks[info.hyperlink]=now
                                upgradeQueue[#upgradeQueue+1]=up
                            end
                        end
                    end
                end
            end
        end
        pumpUpgradePrompt()
    end
    C.syncEquipPrompt=pumpUpgradePrompt

    function C.syncAutoOpen()
        clear(skip); clear(rounds); clear(tipOpen); clear(busy)
        lootOpen,lootOpenAt,queued,lastKey,tries,lastUse=false,0,false,nil,0,nil
        if C.db and C.db.autoOpen then blocked=false; schedule() end
    end
    function C.autoOpenCommand(mode)
        if not C.db then return end
        if mode=="status" then
            pruneStaleState()
            local bkeys={}
            for k in pairs(busy) do bkeys[#bkeys+1]=k end
            local win=anyFrameShown(WINDOWS)
            local nb,ns,ni=findNext()
            local nextStr=ni and (tostring(ni.itemID).." ("..nb..":"..ns..")") or "none"
            if DEFAULT_CHAT_FRAME then
                DEFAULT_CHAT_FRAME:AddMessage(("|cff7fd4f5ThorCompanion|r Auto-open: %s | blocked=%s | loot=%s | busy=%s | win=%s | free=%d | next=%s")
                    :format(C.db.autoOpen and "on" or "off",tostring(blocked),tostring(lootOpen),
                        #bkeys>0 and table.concat(bkeys,",") or "none",tostring(win or "none"),freeBagSlots(),nextStr))
            end
            return
        end
        if mode=="on" then C.db.autoOpen=true elseif mode=="off" then C.db.autoOpen=false
        else C.db.autoOpen=not C.db.autoOpen end
        C.syncAutoOpen()
        if DEFAULT_CHAT_FRAME then
            DEFAULT_CHAT_FRAME:AddMessage("|cff7fd4f5ThorCompanion|r Auto-open containers: "..(C.db.autoOpen and "on" or "off"))
        end
    end
    local f=CreateFrame("Frame")
    for _,e in ipairs({"BAG_UPDATE_DELAYED","LOOT_READY","LOOT_OPENED","LOOT_CLOSED","CHAT_MSG_LOOT",
        "CHAT_MSG_MONEY","CHAT_MSG_SKILL","PLAYER_REGEN_ENABLED","PLAYER_EQUIPMENT_CHANGED","GET_ITEM_INFO_RECEIVED",
        "PLAYER_ENTERING_WORLD","PLAYER_ALIVE","PLAYER_UNGHOST","PLAYER_LEVEL_UP","SPELLS_CHANGED",
        "SKILL_LINES_CHANGED","QUEST_LOG_UPDATE","UNIT_SPELLCAST_STOP","UPDATE_SHAPESHIFT_FORM",
        "ADDON_ACTION_BLOCKED","ADDON_ACTION_FORBIDDEN"}) do
        pcall(f.RegisterEvent,f,e)
    end
    for e in pairs(BUSY_OPEN) do pcall(f.RegisterEvent,f,e) end
    for e in pairs(BUSY_CLOSE) do pcall(f.RegisterEvent,f,e) end
    f:SetScript("OnEvent",function(_,event,arg1)
        if (event=="ADDON_ACTION_BLOCKED" or event=="ADDON_ACTION_FORBIDDEN") and using then
            using=false
            if #pendingOpens>0 then table.remove(pendingOpens) end
            if not (InCombatLockdown and InCombatLockdown()) then
                blocked=true
                if DEFAULT_CHAT_FRAME then
                    DEFAULT_CHAT_FRAME:AddMessage("|cff7fd4f5ThorCompanion|r Auto-open containers was blocked by the client.")
                end
            end
            return
        elseif event=="QUEST_LOG_UPDATE" then
            objectivesAt=nil
            return
        elseif event=="PLAYER_LEVEL_UP" or event=="SPELLS_CHANGED" or event=="SKILL_LINES_CHANGED" then
            if C.clearInventoryUsableCache then C.clearInventoryUsableCache() end
            return
        elseif BUSY_OPEN[event] then busy[BUSY_OPEN[event]]=GetTime(); return
        elseif BUSY_CLOSE[event] then busy[BUSY_CLOSE[event]]=nil
        elseif event=="BAG_UPDATE_DELAYED" or event=="GET_ITEM_INFO_RECEIVED" then
            if event=="BAG_UPDATE_DELAYED" then confirmPendingOpens() end
            scanLootedGear()
        elseif event=="PLAYER_EQUIPMENT_CHANGED" then
            checkEquippedToast(arg1)
            pumpUpgradePrompt()
            return
        elseif event=="LOOT_READY" or event=="LOOT_OPENED" then
            if event=="LOOT_OPENED" then lootOpen=true; lootOpenAt=GetTime() end
            local cur=activeOpen()
            if cur and not cur.flushed and GetTime()-cur.at<2.5 then
                cur.confirmed=true
                collectLootSlots()
            end
            if event=="LOOT_OPENED" then return end
        elseif event=="LOOT_CLOSED" then
            lootOpen=false
            local cur=activeOpen()
            if cur and not cur.flushed and GetTime()-cur.at<2.5 then
                if C_Timer and C_Timer.After then
                    C_Timer.After(0.3,function() flushOpen(cur) end)
                else
                    flushOpen(cur)
                end
            end
        elseif event=="CHAT_MSG_LOOT" then
            local msg=C.text(arg1)
            if msg=="" or not isSelfLootMsg(msg) then return end
            local link,qty=extractLinkAndQty(msg)
            if not link then return end
            queueGearCheck(link)
            local cur=activeOpen()
            if cur and not cur.flushed and GetTime()-cur.at<2.5 then
                cur.confirmed=true
                addLoot(cur,link,qty,link:match("item:(%d+)") or link)
                return
            end
            local quest=isQuestLoot(link)
            if C.toastOn(quest and "quest" or "loot") and C.toast then
                local icon,r,g,b,q=itemVisual(link)
                if quest and (not q or q<2) then r,g,b=1,.82,.18 end
                local text="Looted "..link..(qty>1 and (" x"..qty) or "")
                local key=quest and "quest:"..(link:match("item:(%d+)") or link) or nil
                C.toast(text..(quest and "  |cffffd100[Quest]|r" or ""),icon,r,g,b,quest and {quest=true,key=key} or nil)
                if quest then C.toastQuestCount(key,text,link) end
            end
            return
        elseif event=="CHAT_MSG_SKILL" then
            local msg=C.text(arg1)
            if msg~="" and C.toastOn("skill") and C.toast then skillToast(msg) end
            return
        elseif event=="CHAT_MSG_MONEY" then
            local msg=C.text(arg1)
            local coin=msg~="" and matchSelfMoney(msg)
            if not coin then return end
            local cur=activeOpen()
            if cur and not cur.flushed and GetTime()-cur.at<2.5 then
                cur.confirmed=true
                addLoot(cur,coin,1,"money:"..coin)
                return
            end
            if C.toastOn("coin") and C.toast then
                C.toast("Looted "..coin,"Interface/Icons/INV_Misc_Coin_01",.95,.82,.25)
            end
            return
        elseif event=="PLAYER_ENTERING_WORLD" then clear(busy); lootOpen=false; blocked=false; clear(pendingOpens); clear(pendingGear); clear(upgradeQueue); activeUpgrade=nil; snapshotEquipped()
        elseif event=="PLAYER_ALIVE" or event=="PLAYER_UNGHOST" then clear(busy); lootOpen=false; clear(skip); clear(rounds)
        elseif event=="PLAYER_REGEN_ENABLED" then clear(skip); clear(rounds); scanLootedGear()
        elseif event=="UPDATE_SHAPESHIFT_FORM" then clear(skip); clear(rounds)
        elseif event=="UNIT_SPELLCAST_STOP" and arg1~="player" then return end
        schedule()
    end)
end

-- Toast messages. Loot, coins, containers, gear and skills are sent from the
-- code above; the rest from here. Settings > Toasts picks which ones show.
C.TOASTS={
    {"loot","Loot"},{"quest","Quest items"},{"coin","Coins"},{"junk","Junk sold"},{"open","Containers"},
    {"equip","Gear equipped"},{"skill","Skill-ups"},{"level","Level up"},{"rep","Reputation"},
    {"mail","New mail"},{"timer","Quest timers"},{"rested","Rested used up"},{"worn","Worn gear"},{"friend","Friends online"},
    {"rez","Can rez"},{"dispel","Can dispel"},
}
local TOAST_OFF={worn=true,friend=true} -- (until picked)
function C.toastOn(kind)
    local db=C.db
    if not db then return false end
    local set=db.toasts
    if set and set[kind]~=nil then return set[kind] end
    -- (the earlier "Loot alerts" choice: all, containers only, none)
    local old=db.lootAlerts
    if old=="off" or old=="open" then
        if kind=="open" then return old=="open" end
        if kind=="loot" or kind=="quest" or kind=="coin" or kind=="equip" or kind=="skill" then return false end
    end
    return not TOAST_OFF[kind]
end
function C.setToast(kind,on)
    C.db.toasts=C.db.toasts or {}
    C.db.toasts[kind]=on and true or false
end
do
    local function later(s,fn) if C_Timer and C_Timer.After then C_Timer.After(s,fn) else fn() end end
    local function show(kind,...) if C.toastOn(kind) and C.toast then C.toast(...) end end

    -- "3/8" of the quest objective an item counts for. The quest log is a
    -- moment behind the loot message, so it's asked twice, a little later.
    local function questCount(id,name)
        local q=C_QuestLog
        if not (q and q.GetNumQuestLogEntries and q.GetInfo and q.GetQuestObjectives) then return end
        local ok,n=pcall(q.GetNumQuestLogEntries)
        for i=1,ok and C.number(n) or 0 do
            local good,info=pcall(q.GetInfo,i)
            local quest=good and C.readable(info) and type(info)=="table" and not info.isHeader and C.number(info.questID)
            local fine,goals
            if quest then fine,goals=pcall(q.GetQuestObjectives,quest) end
            if fine and C.readable(goals) and type(goals)=="table" then
                for _,goal in ipairs(goals) do
                    if C.text(goal.type)=="item" then
                        local text=C.text(goal.text):gsub("%s*%b()%s*$","")
                        local label=text:match("^(.-):%s*%d+%s*/%s*%d+%s*$") or text:match("^%s*%d+%s*/%s*%d+%s+(.+)$")
                        if (id and C.number(goal.itemID)==id) or (name and label and label:lower()==name:lower()) then
                            local have,need=C.number(goal.numFulfilled),C.number(goal.numRequired)
                            if have and need and need>0 then return math.min(have,need),need end
                        end
                    end
                end
            end
        end
    end
    function C.toastQuestCount(key,text,link)
        local id,name=tonumber(link:match("item:(%d+)")),link:match("|h%[(.-)%]|h")
        local function put()
            local have,need=questCount(id,name)
            if have then
                C.retoast(key,text..(have>=need and "  |cff66dd77" or "  |cffffd100")..have.."/"..need..(have>=need and " done" or "").."|r")
            end
        end
        later(.4,put); later(1.2,put)
    end

    -- Reputation: "Reputation with Ironforge increased by 75.". A turn-in
    -- sends several at once, shown together; a single one with its standing.
    local repUp,repDown,repNew
    local gained,order
    local function standing(name)
        local R=C_Reputation
        if not (R and R.GetNumFactions and R.GetFactionDataByIndex) then return end
        local ok,n=pcall(R.GetNumFactions)
        for i=1,ok and C.number(n) or 0 do
            local good,d=pcall(R.GetFactionDataByIndex,i)
            if good and C.readable(d) and type(d)=="table" and C.text(d.name)==name then
                local reaction,cur=C.number(d.reaction),C.number(d.currentStanding)
                local lo,hi=C.number(d.currentReactionThreshold),C.number(d.nextReactionThreshold)
                local label=reaction and C.text(_G["FACTION_STANDING_LABEL"..reaction]) or ""
                if label=="" then return end
                if cur and lo and hi and hi>lo then return label.." "..(cur-lo).." / "..(hi-lo) end
                return label
            end
        end
    end
    local REP="Interface/Icons/INV_Misc_Note_02"
    local function flushRep()
        local list,parts,sum=order,{},gained
        order,gained=nil,nil
        for _,name in ipairs(list or {}) do parts[#parts+1]=name.." "..(sum[name]>0 and "+" or "")..sum[name] end
        if #parts==0 then return end
        local extra=#parts==1 and standing(list[1])
        local down=sum[list[1]]<0
        show("rep",table.concat(parts,", ")..(extra and ("  |cff9fb3c4"..extra.."|r") or ""),REP,down and .9 or .35,down and .35 or .75,down and .3 or .55,
            {key="rep:"..table.concat(list,",")})
    end
    local function reputation(msg)
        if not repUp then
            local P=C.messagePattern or function() end
            repUp={P(_G.FACTION_STANDING_INCREASED) or "^Reputation with (.+) increased by (%d+)%.$"}
            repDown={P(_G.FACTION_STANDING_DECREASED) or "^Reputation with (.+) decreased by (%d+)%.$"}
            for _,g in ipairs({"FACTION_STANDING_INCREASED_ACCOUNT_WIDE"}) do repUp[#repUp+1]=P(_G[g]) end
            for _,g in ipairs({"FACTION_STANDING_DECREASED_ACCOUNT_WIDE"}) do repDown[#repDown+1]=P(_G[g]) end
        end
        for sign,list in pairs({[1]=repUp,[-1]=repDown}) do
            for _,pat in ipairs(list) do
                local name,n=msg:match(pat)
                -- (some languages put the number first)
                if name and not tonumber(n) and tonumber(name) then name,n=n,name end
                if name and tonumber(n) then
                    if not order then order,gained={},{}; later(.25,flushRep) end
                    if not gained[name] then order[#order+1]=name; gained[name]=0 end
                    gained[name]=gained[name]+sign*tonumber(n)
                    return
                end
            end
        end
    end
    -- "You are now Honored with Ironforge."
    local function newStanding(msg)
        repNew=repNew or (C.messagePattern and C.messagePattern(_G.FACTION_STANDING_CHANGED)) or "^You are now (.+) with (.+)%.$"
        local a,b=msg:match(repNew)
        if a and b then show("rep",msg,REP,1,.82,.25,{key="standing:"..b,secs=8}); return true end
    end

    -- New mail: told once, and again when somebody else has written.
    local mailSeen,mailOpen
    local function mail(quiet)
        local ok,has=pcall(HasNewMail or function() end)
        if not (ok and C.readable(has) and has) then mailSeen=nil return end
        local from={}
        if GetLatestThreeSenders then
            local got={pcall(GetLatestThreeSenders)}
            for i=2,4 do local who=C.text(got[i]); if got[1] and who~="" then from[#from+1]=who end end
        end
        local who=table.concat(from,", ")
        local old=mailSeen
        mailSeen=who
        if quiet or mailOpen or old==who or (old and who=="") then return end
        show("mail",who~="" and ("New mail from "..who) or "You have new mail","Interface/Icons/INV_Letter_15",.45,.75,1,{key="mail",secs=8})
    end

    -- The rested bonus gone.
    local rested
    local function restedCheck()
        local ok,v=pcall(GetXPExhaustion or function() end)
        if not ok or not C.readable(v) then return end
        v=C.number(v) or 0
        if rested and rested>0 and v<=0 then
            show("rested","Rested XP used up","Interface/Icons/Spell_Nature_Sleep",.65,.5,.95,{key="rested",secs=6})
        end
        rested=v
    end

    -- Worn gear: when something falls below 30%, and again when it breaks.
    local wear={}
    local function durability(quiet)
        local low,broken={},{}
        for slot=1,18 do
            local ok,cur,max=pcall(GetInventoryItemDurability or function() end,slot)
            cur,max=ok and C.number(cur),ok and C.number(max)
            local state=cur and max and max>0 and (cur<=0 and 2 or cur/max<.3 and 1 or 0) or 0
            if state>(wear[slot] or 0) then
                local t=state==2 and broken or low
                t[#t+1]=C.slotLabel and C.slotLabel(slot) or "An item"
            end
            wear[slot]=state
        end
        if quiet then return end
        local icon="Interface/Icons/Trade_BlackSmithing"
        if #broken>0 then show("worn","Broken: "..table.concat(broken,", "),icon,.95,.25,.2,{key="broken",secs=8}) end
        if #low>0 then show("worn","Below 30%: "..table.concat(low,", "),icon,1,.65,.2,{key="worn",secs=6}) end
    end

    local friendOn
    local function friend(msg)
        friendOn=friendOn or (C.messagePattern and C.messagePattern(_G.ERR_FRIEND_ONLINE_SS)) or "^|Hplayer:(.-)|h%[(.-)%]|h has come online%.$"
        local a,b=msg:match(friendOn)
        if a then show("friend",(b or a).." is online","Interface/Icons/INV_Misc_GroupLooking",.4,.85,.5,{key="friend:"..(b or a)}) end
    end
    local function bnFriend(id)
        local B=C_BattleNet
        local ok,info=pcall(B and B.GetAccountInfoByID or function() end,id)
        local game=ok and C.readable(info) and type(info)=="table" and info.gameAccountInfo
        if type(game)~="table" or C.text(game.clientProgram)~=(_G.BNET_CLIENT_WOW or "WoW") then return end
        local name,char=C.text(info.accountName),C.text(game.characterName)
        if name=="" then name,char=char,"" end
        if name~="" then show("friend",name..(char~="" and (" ("..char..")") or "").." is online","Interface/Icons/INV_Misc_GroupLooking",.4,.85,.5,{key="friend:"..(char~="" and char or name)}) end
    end

    local entered
    local ev=CreateFrame("Frame")
    for _,e in ipairs({"PLAYER_ENTERING_WORLD","PLAYER_LEVEL_UP","CHAT_MSG_COMBAT_FACTION_CHANGE","CHAT_MSG_SYSTEM","UPDATE_PENDING_MAIL","MAIL_SHOW","MAIL_CLOSED",
        "UPDATE_EXHAUSTION","PLAYER_XP_UPDATE","UPDATE_INVENTORY_DURABILITY","BN_FRIEND_ACCOUNT_ONLINE"}) do
        pcall(ev.RegisterEvent,ev,e)
    end
    ev:SetScript("OnEvent",function(_,event,arg)
        if event=="PLAYER_ENTERING_WORLD" then
            -- (what's true already isn't news; the game's numbers settle first)
            entered=GetTime(); rested=nil
            later(3,function() restedCheck(); durability(true); mail() end)
        elseif event=="PLAYER_LEVEL_UP" then
            local level=C.number(arg)
            show("level",level and ("Level "..level.."!") or "Level up!","Interface/Icons/Spell_ChargePositive",1,.82,.25,{key="level",secs=8})
        elseif event=="CHAT_MSG_COMBAT_FACTION_CHANGE" or event=="CHAT_MSG_SYSTEM" then
            local msg=C.text(arg)
            if msg=="" or newStanding(msg) then return end
            if event=="CHAT_MSG_SYSTEM" then friend(msg) else reputation(msg) end
        elseif event=="MAIL_SHOW" then mailOpen=true
        elseif event=="MAIL_CLOSED" then later(2,function() mail(true); mailOpen=false end)
        elseif not entered or GetTime()-entered<3 then return
        elseif event=="UPDATE_PENDING_MAIL" then later(.5,mail)
        elseif event=="UPDATE_EXHAUSTION" or event=="PLAYER_XP_UPDATE" then restedCheck()
        elseif event=="UPDATE_INVENTORY_DURABILITY" then durability()
        elseif event=="BN_FRIEND_ACCOUNT_ONLINE" and GetTime()-entered>10 then
            -- (which game they're in is known a moment later)
            local id=C.number(arg)
            if id then later(2,function() bnFriend(id) end) end
        end
    end)

    -- Settings > Toasts > Show examples: the ones switched on, one by one.
    local EXAMPLES={
        loot={"Looted |cffffffff[Linen Cloth]|r x2","INV_Fabric_Linen_01",.8,.8,.8},
        quest={"Looted |cffffffff[Carved Stone Idol]|r  |cffffd1003/8|r","INV_Misc_StoneTablet_05",1,.82,.18},
        coin={"Looted "..(C.money and C.money(1234) or "12s 34c"),"INV_Misc_Coin_01",.95,.82,.25},
        junk={"Sold 5 junk items for "..(C.money and C.money(462) or "4s 62c"),"INV_Misc_Coin_01",.95,.82,.25},
        open={"Opened Small Chest -> |cffffffff[Linen Cloth]|r","INV_Box_01",.95,.78,.32},
        equip={"Equipped |cff1eff00[Green Cloak]|r  |cff9fb3c4(Back)|r","INV_Misc_Cape_01",.12,1,0},
        skill={"Skill up: |cffffffffTailoring 57|r|cff9fb3c4 / 150|r","Trade_Tailoring",.45,.62,1},
        level={"Level 20!","Spell_ChargePositive",1,.82,.25},
        rep={"Ironforge +75  |cff9fb3c4Friendly 1275 / 6000|r","INV_Misc_Note_02",.35,.75,.55},
        mail={"New mail from Auction House","INV_Letter_15",.45,.75,1},
        timer={"5 minutes left: Bingles' Missing Supplies","INV_Misc_PocketWatch_01",1,.65,.2},
        rested={"Rested XP used up","Spell_Nature_Sleep",.65,.5,.95},
        worn={"Below 30%: Chest, Feet","Trade_BlackSmithing",1,.65,.2},
        friend={"A friend is online","INV_Misc_GroupLooking",.4,.85,.5},
        rez={"Can rez: |cffffffffA friend|r","Spell_Holy_Resurrection",1,.82,.25},
        dispel={"Can dispel: |cffffffffA friend|r  |cff9fb3c4Magic|r","Spell_Holy_DispelMagic",.2,.6,1},
    }
    function C.toastExamples()
        local at=0
        for _,t in ipairs(C.TOASTS) do
            local e=EXAMPLES[t[1]]
            if e and C.toastOn(t[1]) then
                later(at,function() C.toast(e[1],"Interface/Icons/"..e[2],e[3],e[4],e[5],{key="example:"..t[1],quest=t[1]=="quest"}) end)
                at=at+1.2
            end
        end
        return at>0
    end
end
