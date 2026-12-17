-- An independent touchscreen inventory. Only explicitly clicked, unprotected
-- pickup/split operations are performed here. Use/equip remains in the game's
-- bags (or ControllerForever's replacement), not on the shared canvas.
local _, C = ...
local inv={index=1,pages=1,filter=1,sort=1,query="",amount=1}
local filters={"All","Gear","Usable","Quest","Trade","Junk"}
local sorts={"Slots","Name","Quality"}
local fallbackColors={
    [0]={.55,.55,.55},[1]={.86,.86,.86},[2]={.2,.8,.25},
    [3]={.25,.5,1},[4]={.65,.3,.92},[5]={1,.55,.12},[6]={.9,.8,.55},
}
local function color(q)
    local r=ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if r then return r.r,r.g,r.b end
    return unpack(fallbackColors[q] or fallbackColors[1])
end
local function readSlot(bag,slot)
    local api=C_Container
    local item=api and api.GetContainerItemInfo and api.GetContainerItemInfo(bag,slot)
    local o={bag=bag,slot=slot,key=bag..":"..slot}
    if not item then return o end
    o.id=C.number(item.itemID)
    o.link=C.text(item.hyperlink)
    o.count=C.number(item.stackCount) or 1
    o.quality=C.number(item.quality) or 1
    o.icon=item.iconFileID
    o.locked=item.isLocked
    o.occupied=true
    o.name=o.link:match("|h%[(.-)%]|h") or ("Item "..C.text(o.id,"?"))
    local instant=C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
    if instant and o.id then
        local ok,_,kind,sub,equip,icon,class=pcall(instant,o.id)
        if ok then
            o.kind,o.sub,o.equip,o.class=C.text(kind),C.text(sub),C.text(equip),C.number(class)
            o.icon=o.icon or icon
        end
    end
    return o
end
local function category(o)
    if not o.occupied then return 0 end
    if o.quality==0 then return 6 end
    if o.class==2 or o.class==4 or (o.equip and o.equip~="") then return 2 end
    if o.class==0 then return 3 end
    if o.class==12 then return 4 end
    if o.class==7 then return 5 end
    return 0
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
    if self.carrying then self.filter=1; self.query=""; self.index=1; self.search:SetText("") end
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
function inv:build(frame)
    self.summary=text(frame,0,0,330,16)
    self.search=CreateFrame("EditBox",nil,frame,"InputBoxTemplate")
    self.search:SetSize(174,30); self.search:SetPoint("TOPLEFT",0,-24)
    self.search:SetAutoFocus(false)
    self.search:SetFont(STANDARD_TEXT_FONT,16,"")
    self.search:SetScript("OnEnterPressed",function(f) f:ClearFocus() end)
    self.search:SetScript("OnEscapePressed",function(f) f:ClearFocus() end)
    self.searchHint=C.label(frame,15,{.5,.57,.62})
    self.searchHint:SetPoint("TOPLEFT",8,-31)
    self.searchHint:SetText("Search items")
    self.search:SetScript("OnEditFocusGained",function() self.searchHint:Hide() end)
    self.search:SetScript("OnEditFocusLost",function() self.searchHint:SetShown(self.query=="") end)
    self.search:SetScript("OnTextChanged",function(f)
        self.query=C.text(f:GetText()):lower(); self.index=1
        self.searchHint:SetShown(self.query=="" and not (f.HasFocus and f:HasFocus()))
        C.refresh()
    end)
    local _,filter=control(frame,"All",84,30,180,-24,function()
        if self.carrying then return end
        self.filter=self.filter%#filters+1; self.index=1; C.refresh()
    end)
    self.filterLabel=filter
    local _,sort=control(frame,"Slots",88,30,269,-24,function()
        self.sort=self.sort%#sorts+1; self.index=1; C.refresh()
    end)
    self.sortLabel=sort
    self.slots={}
    for i=1,30 do
        local b=CreateFrame("Button",nil,frame)
        local x,y=(i-1)%6,math.floor((i-1)/6)
        b:SetPoint("TOPLEFT",x*59,-60-y*58); b:SetSize(55,54)
        local bg=C.fill(b,.18,.19,.21)
        local icon=b:CreateTexture(nil,"ARTWORK")
        icon:SetPoint("TOPLEFT",b,"TOPLEFT",3,-3); icon:SetSize(49,48)
        local count=C.label(b,15); count:SetPoint("BOTTOMRIGHT",-4,4)
        local selected=b:CreateTexture(nil,"OVERLAY")
        selected:SetColorTexture(.3,.85,1,.28); selected:SetAllPoints(b); selected:Hide()
        b:SetScript("OnClick",function() self:tap(b.slotData) end)
        self.slots[i]={button=b,bg=bg,icon=icon,count=count,selected=selected}
    end
    local detail=box(frame,363,0,213,350)
    self.itemName=text(detail,8,-8,197,17)
    if self.itemName.SetMaxLines then self.itemName:SetMaxLines(3) end
    self.itemInfo=text(detail,8,-64,197,14)
    if self.itemInfo.SetMaxLines then self.itemInfo:SetMaxLines(7) end
    self.status=text(detail,8,-172,197,14)
    if self.status.SetMaxLines then self.status:SetMaxLines(3) end
    self.pick=control(detail,"Pick up",197,32,8,-216,function() useSlot(self,false) end)
    self.minus=control(detail,"-",36,30,8,-252,function() self.amount=math.max(1,self.amount-1); C.refresh() end)
    self.plus=control(detail,"+",36,30,169,-252,function()
        self.amount=math.min(math.max(1,(self.selected and self.selected.count or 1)-1),self.amount+1); C.refresh()
    end)
    self.split,self.splitLabel=control(detail,"Split",116,30,48,-252,function() useSlot(self,true) end)
    self.cancel=control(detail,"Cancel move",197,32,8,-216,function()
        if combat() then return notice(self,"Leave combat to cancel.") end
        if self.carrying and cursorItem() and ClearCursor then pcall(ClearCursor) end
        self.carrying=not not cursorItem()
        notice(self,self.carrying and "Finish the cursor action in the game." or "Move cancelled.")
    end)
    self.native=control(detail,"Game / CF bags",197,36,8,-306,function()
        if combat() or cursorBusy() then return notice(self,"Finish combat / cursor action first.") end
        if OpenAllBags then
            local ok=pcall(OpenAllBags)
            if not ok then notice(self,"Use your normal bag binding.") end
        else notice(self,"Use your normal bag binding.") end
    end)
end
local function getTooltip(o)
    if not (o and o.occupied) then return "" end
    local api=C_TooltipInfo and C_TooltipInfo.GetBagItem
    if api then
        local ok,data=pcall(api,o.bag,o.slot)
        if ok and data and C.readable(data) and data.lines then
            local lines={}
            for i,line in ipairs(data.lines) do
                local s=C.text(line.leftText)
                local r=C.text(line.rightText)
                if i>1 and s~="" then lines[#lines+1]=s..(r~="" and ("  "..r) or "") end
                if #lines>=7 then break end
            end
            if #lines>0 then return table.concat(lines,"\n") end
        end
    end
    return (o.kind or "").." "..(o.sub or "").."\nStack: "..o.count.."\nBag "..o.bag.." • Slot "..o.slot
end
function inv:refresh()
    local items,byKey,total,used={}, {},0,0
    local api=C_Container
    if not (api and api.GetContainerNumSlots and api.GetContainerItemInfo) then
        self.summary:SetText("Bags unavailable"); return
    end
    if self.carrying and not cursorItem() then self.carrying=false end
    for bag=0,(NUM_BAG_SLOTS or 4) do
        local n=C.number(api.GetContainerNumSlots(bag)) or 0
        for slot=1,n do
            local o=readSlot(bag,slot)
            total=total+1; if o.occupied then used=used+1 end
            byKey[o.key]=o
            if self.carrying or ((self.filter==1 or category(o)==self.filter)
                and (self.query=="" or (o.name and o.name:lower():find(self.query,1,true)))) then items[#items+1]=o end
        end
    end
    if self.sort~=1 and not self.carrying then
        table.sort(items,function(a,b)
            if a.occupied~=b.occupied then return a.occupied end
            if self.sort==3 and a.quality~=b.quality then return (a.quality or -1)>(b.quality or -1) end
            if (a.name or "")~=(b.name or "") then return (a.name or "")<(b.name or "") end
            return a.bag==b.bag and a.slot<b.slot or a.bag<b.bag
        end)
    end
    self.summary:SetText(used.." / "..total.." slots  •  "..#items.." shown")
    self.filterLabel:SetText(filters[self.filter])
    self.sortLabel:SetText(sorts[self.sort])
    self.pages=math.max(1,math.ceil(#items/#self.slots))
    self.index=math.min(self.index,self.pages)
    if self.selected and not same(self.selected,byKey[self.selected.key]) then self.selected=nil end
    for i,r in ipairs(self.slots) do
        local o=items[(self.index-1)*#self.slots+i]
        r.button.slotData=o
        r.button:SetShown(o~=nil)
        if o then
            local red,green,blue=color(o.quality or 0)
            r.bg:SetColorTexture(red,green,blue,o.occupied and 1 or .35)
            r.icon:SetShown(o.occupied==true)
            if o.occupied then
                r.icon:SetTexture(o.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
                r.icon:SetVertexColor(o.locked and .5 or 1,o.locked and .5 or 1,o.locked and .5 or 1,1)
            end
            r.count:SetText(o.occupied and o.count>1 and tostring(o.count) or "")
            r.selected:SetShown(self.selected~=nil and self.selected.key==o.key)
        end
    end
    local o=self.selected
    self.itemName:SetText(o and (o.name or "Empty slot") or "Select an item")
    self.itemName:SetTextColor(color(o and o.quality or 1))
    self.itemInfo:SetText(getTooltip(o))
    self.status:SetText(self.message or "")
    local enabled=o and o.occupied and not self.carrying and not combat() and not o.locked
    local canSplit=enabled and o.count>1
    self.pick:SetShown(not not enabled)
    self.minus:SetShown(not not canSplit); self.plus:SetShown(not not canSplit); self.split:SetShown(not not canSplit)
    self.splitLabel:SetText("Split "..self.amount)
    self.cancel:SetShown(not not self.carrying)
end
C.register("bags","Bags",inv)
