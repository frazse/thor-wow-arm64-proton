-- The auction house on the second screen. It opens by itself with the
-- game's own window and goes back to your page when it closes.
--   Buy:  search by name, a result's listings, buy the cheapest (an item)
--         or an amount (cloth, herbs... the game's "commodities").
--   Sell: what in your bags can go up, the cheapest price now, Post.
--   Mine: your auctions, Cancel.
-- The game lets a bid, a buy, a post and a cancel run only inside a real
-- tap: each is called straight from the button's click, one per tap,
-- never from a timer or an event. Paying always takes a second tap that
-- shows the price, like the game's own buy dialog. Searches are free to
-- send from anywhere. Nothing of the game's auction window is called.
local _,C=...
local AH=C_AuctionHouse
local function txt(v,f) return C.text(v,f) end
local function num(v) return C.number(v) end
local function call(fn,...)
    if type(fn)~="function" then return end
    local r={pcall(fn,...)}
    if r[1] then return unpack(r,2,table.maxn(r)) end
end
local money=C.money or function(c) return tostring(c) end
local function combat() return InCombatLockdown and InCombatLockdown() end
local function ah(name,...) return AH and call(AH[name],...) end
local itemInfoFn=(C_Item and C_Item.GetItemInfo) or GetItemInfo
local function itemInfo(...) return call(itemInfoFn,...) end
local itemInstantFn=(C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local function itemInstant(...) return call(itemInstantFn,...) end

-- (the house sorts its results; two sorts at most)
local function sorts()
    local so=Enum and Enum.AuctionHouseSortOrder
    if not so then return {} end
    return {{sortOrder=so.Price,reverseSort=false},{sortOrder=so.Name,reverseSort=false}}
end
-- (prices go up in whole silver)
local function silver(c) return math.max(100,math.floor((c or 0)/100+.5)*100) end
local DURATIONS={{1,"12 h"},{2,"24 h"},{3,"48 h"}}
local TIMELEFT={[0]="< 30 min","30 min - 2 h","2 - 12 h","12 - 48 h"}

local S={
    open=false,
    browse={},          -- the last browse, as the house gave it
    searched=nil,       -- the itemKey whose listings were last asked for
    query="",
    catIdx=1,           -- 1 = All
    subIdx=0,           -- 0 = All within selected category
    usable=false,       -- Usable items filter
    categories=nil,     -- cached AuctionCategories / fallback list
    want=nil,           -- a search waiting for the house to be ready
    buy=nil,            -- {itemID=,qty=,unit=,total=}: a quote for an amount
    armed=nil,          -- what the next tap on a pay / cancel button does
    post=nil,           -- {loc=,item=,duration=,qty=,price=}: waiting for a confirm
    duration=1,
    prices={},          -- sell price chosen per item key
    note=nil,           -- the house's last word (an error, "bought")
    upCache={},         -- cached fixed-item upgrade flags
}
local function keyString(k)
    if type(k)~="table" then return nil end
    return (num(k.itemID) or 0)..":"..(num(k.itemLevel) or 0)..":"..(num(k.itemSuffix) or 0)..":"..(num(k.battlePetSpeciesID) or 0)
end
local function usableFilterEnum()
    local F=Enum and Enum.AuctionHouseFilter
    return F and (F.UsableOnly or F.Usable) or nil
end
local function copyFilters(src)
    local out={}
    for _,f in ipairs(src or {}) do
        if type(f)=="table" then
            out[#out+1]={classID=f.classID,subClassID=f.subClassID,inventoryType=f.inventoryType}
        end
    end
    return out
end
local function buildCategories()
    local cats={{name="All",filters={},subs={}}}
    local raw=_G.AuctionCategories
    if type(raw)=="table" and #raw>0 then
        for _,cat in ipairs(raw) do
            if type(cat)=="table" and type(cat.name)=="string" and type(cat.filters)=="table" and #cat.filters>0 then
                local entry={name=cat.name,filters=copyFilters(cat.filters),subs={}}
                for _,sub in ipairs(type(cat.subCategories)=="table" and cat.subCategories or {}) do
                    if type(sub)=="table" and type(sub.name)=="string" and type(sub.filters)=="table" and #sub.filters>0 then
                        entry.subs[#entry.subs+1]={name=sub.name,filters=copyFilters(sub.filters)}
                    end
                end
                cats[#cats+1]=entry
            end
        end
    end
    if #cats==1 then
        local ic=Enum and Enum.ItemClass
        local fallbacks={
            {ic and ic.Weapon or 2,"Weapons"},
            {ic and ic.Armor or 4,"Armor"},
            {ic and ic.Container or 1,"Containers"},
            {ic and ic.Consumable or 0,"Consumables"},
            {ic and ic.Tradegoods or 7,"Trade Goods"},
            {ic and ic.Recipe or 9,"Recipes"},
            {ic and ic.Questitem or 12,"Quest Items"},
            {ic and ic.Miscellaneous or 15,"Miscellaneous"},
        }
        local getClass=(C_Item and C_Item.GetItemClassInfo) or GetItemClassInfo
        local getSub=(C_Item and C_Item.GetItemSubClassInfo) or GetItemSubClassInfo
        for _,pair in ipairs(fallbacks) do
            local cid,label=pair[1],pair[2]
            local cname=getClass and txt(call(getClass,cid),"") or ""
            if cname=="" then cname=label end
            local entry={name=cname,filters={{classID=cid}},subs={}}
            local subs=ah("GetAuctionItemSubClasses",cid)
            for _,sc in ipairs(type(subs)=="table" and subs or {}) do
                local sname=getSub and txt(call(getSub,cid,sc),"") or ""
                if sname~="" then
                    entry.subs[#entry.subs+1]={name=sname,filters={{classID=cid,subClassID=sc}}}
                end
            end
            cats[#cats+1]=entry
        end
    end
    return cats
end
local function getCategories()
    if not S.categories or (#S.categories<=1 and type(_G.AuctionCategories)=="table" and #_G.AuctionCategories>0) then
        S.categories=buildCategories()
    end
    return S.categories
end
local function activeCategory()
    local cats=getCategories()
    if S.catIdx<1 or S.catIdx>#cats then S.catIdx=1 end
    local cat=cats[S.catIdx]
    local subs=cat and cat.subs or {}
    if S.subIdx<0 or S.subIdx>#subs then S.subIdx=0 end
    local sub=S.subIdx>0 and subs[S.subIdx] or nil
    return cat,sub
end
local function ready() return AH and (not AH.IsThrottledMessageSystemReady or ah("IsThrottledMessageSystemReady")) end
-- send one search, or keep it for when the house is ready
local function send(job)
    if not AH then return end
    if ready() then S.want=nil; job() else S.want=job end
end
local function searchItem(itemKey)
    if not itemKey then return end
    S.searched=keyString(itemKey)
    send(function() ah("SendSearchQuery",itemKey,sorts(),true) end)
end
local function browse(text)
    S.query=text or ""
    S.browse={}
    S.moreAsked=nil
    local cat,sub=activeCategory()
    local classFilters=copyFilters((sub and sub.filters) or (cat and cat.filters) or {})
    local filters={}
    local uf=S.usable and usableFilterEnum() or nil
    if uf then filters[#filters+1]=uf end
    send(function()
        ah("SendBrowseQuery",{searchString=S.query,sorts=sorts(),filters=filters,itemClassFilters=classFilters})
    end)
end

-- the listings of one item: {price=, qty=, mine=, id=, timeLeft=}
local function listings(itemKey,commodity)
    local out={}
    if not itemKey then return out end
    if commodity then
        local id=itemKey.itemID
        for i=1,(num(ah("GetNumCommoditySearchResults",id)) or 0) do
            local r=ah("GetCommoditySearchResultInfo",id,i)
            if type(r)=="table" then
                out[#out+1]={price=num(r.unitPrice),qty=num(r.quantity) or 0,mine=(num(r.numOwnerItems) or 0)>0,id=r.auctionID}
            end
        end
    else
        for i=1,(num(ah("GetNumItemSearchResults",itemKey)) or 0) do
            local r=ah("GetItemSearchResultInfo",itemKey,i)
            if type(r)=="table" and num(r.buyoutAmount) then
                out[#out+1]={price=num(r.buyoutAmount),bid=num(r.bidAmount),qty=num(r.quantity) or 1,
                    mine=r.containsOwnerItem and true or false,id=r.auctionID,timeLeft=num(r.timeLeft),link=r.itemLink}
            end
        end
        table.sort(out,function(a,b) return (a.price or 0)<(b.price or 0) end)
    end
    return out
end
local function keyInfo(itemKey)
    local i=ah("GetItemKeyInfo",itemKey)
    return type(i)=="table" and i or {}
end
-- (from the item key's info, or from the item itself in your bags)
local function isCommodity(info,loc)
    if info and info.isCommodity~=nil then return info.isCommodity and true or false end
    if not loc then return false end
    local st=ah("GetItemCommodityStatus",loc)
    local E=Enum and Enum.ItemCommodityStatus
    return E and st==E.Commodity or false
end
-- a word from the house, shown for a few seconds
local function note(t) S.note={t,GetTime()} end

---------------------------------------------------------------------------
-- Buy
---------------------------------------------------------------------------
local function maxStack(id) return num(select(8,call(itemInfo,id))) or 20 end
local function rowBrowseUpgrade(k,id,lvl)
    if not (k and id and (num(k.itemSuffix) or 0)==0 and C.gearScore) then return false end
    local key=keyString(k)
    local cached=key and S.upCache[key]
    if cached~=nil then return cached end
    local _,_,_,_,_,classID=itemInstant(id)
    if classID~=2 and classID~=4 then
        if key then S.upCache[key]=false end
        return false
    end
    local _,link=itemInfo(id)
    if not link then return false end
    local up=C.gearScore(link,true)==true
    if key then S.upCache[key]=up end
    return up
end
local function itemDetailsText(id,link,itemKey,loc)
    if not (id or link) then return nil end
    local ref=link
    if not ref and id and (not itemKey or (num(itemKey.itemSuffix) or 0)==0) then
        ref=select(2,itemInfo(id)) or ("item:"..id)
    end
    local _,_,_,ilvl,minLevel,itemType,subType,_,equipLoc,_,_,classID=itemInfo(ref or id)
    if not classID and id then _,itemType,subType,equipLoc,_,classID=itemInstant(id) end
    local realLvl=num(C.itemLevel and ref and C.itemLevel(ref)) or num(itemKey and itemKey.itemLevel) or num(ilvl) or 0
    local isGear=classID==2 or classID==4
    local meta={}
    local slotName=equipLoc and equipLoc~="" and equipLoc~="INVTYPE_NON_EQUIP" and _G[equipLoc]
    if slotName and slotName~="" then meta[#meta+1]=slotName end
    if subType and subType~="" then meta[#meta+1]=subType
    elseif itemType and itemType~="" then meta[#meta+1]=itemType end
    if realLvl>1 then meta[#meta+1]="ilvl "..realLvl end
    local pLevel=UnitLevel and num(UnitLevel("player")) or 60
    if num(minLevel) and minLevel>1 then
        meta[#meta+1]=minLevel>pLevel and ("|cffff4545Req "..minLevel.."|r") or ("Req "..minLevel)
    end
    local blocks={}
    if #meta>0 then blocks[#blocks+1]="|cff9fc0dc"..table.concat(meta," · ").."|r" end
    -- Tooltip stats, weapon damage / speed / DPS, armor, Equip / Use effects
    local tipLines
    local TI=C_TooltipInfo
    if loc and loc.GetBagAndSlot and TI and TI.GetBagItem then
        local bag,slot=loc:GetBagAndSlot()
        if bag and slot then
            local data=call(TI.GetBagItem,bag,slot)
            if type(data)=="table" and C.readable(data.lines) then tipLines=data.lines end
        end
    elseif ref and TI and TI.GetHyperlink then
        local data=call(TI.GetHyperlink,ref)
        if type(data)=="table" and C.readable(data.lines) then tipLines=data.lines end
    end
    if tipLines then
        local sellWord=(ITEM_SELL_PRICE or "Sell Price"):gsub(":$","")
        local ilvlPat=(ITEM_LEVEL or "Item Level %d"):gsub("%%d","%%d+")
        local tlines={}
        for i,line in ipairs(tipLines) do
            if i>1 and C.readable(line) and type(line)=="table" then
                local left,right=txt(line.leftText,""),txt(line.rightText,"")
                local plain=left:gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r","")
                if plain~="" and not plain:match("^"..ilvlPat.."$") and not plain:find(sellWord,1,true)
                    and not (line.type and Enum and Enum.TooltipDataLineType and line.type==Enum.TooltipDataLineType.SellPrice) then
                    local col=line.leftColor
                    local isRed=C.readable(col) and type(col)=="table" and (num(col.r) or 0)>.8 and (num(col.g) or 1)<.35 and (num(col.b) or 1)<.35
                    local rowText=left..(right~="" and ("  "..right) or "")
                    if isRed and not rowText:find("|c",1,true) then rowText="|cffff4545"..rowText.."|r" end
                    tlines[#tlines+1]=rowText
                end
            end
        end
        if #tlines>0 then blocks[#blocks+1]=table.concat(tlines,"\n") end
    elseif ref then
        local statsFn=(C_Item and C_Item.GetItemStats) or GetItemStats
        local st=statsFn and call(statsFn,ref)
        if type(st)=="table" then
            local slines={}
            local vals,labels=C.normalizedStats and C.normalizedStats(st) or nil,nil
            if vals then
                for id,n in pairs(vals) do
                    slines[#slines+1]=(n>0 and "+" or "")..math.floor(n+.5).." "..tostring(labels[id] or id)
                end
            else
                for k,v in pairs(st) do
                    local n=num(v)
                    if n and n~=0 then
                        local label=(C.statName and C.statName(k)) or _G[k] or k
                        slines[#slines+1]=(n>0 and "+" or "")..math.floor(n+.5).." "..tostring(label)
                    end
                end
            end
            if #slines>0 then table.sort(slines); blocks[#blocks+1]=table.concat(slines,"\n") end
        end
    else
        blocks[#blocks+1]="|cff8a96a3Loading item stats...|r"
    end
    -- Gear comparison & ForeverLevelingBiS / Polestar score
    if isGear and ref and equipLoc and equipLoc~="" and equipLoc~="INVTYPE_NON_EQUIP" and equipLoc~="INVTYPE_BAG" then
        local cur=C.equippedFor and C.equippedFor(equipLoc)
        if cur and C.compareLines then
            blocks[#blocks+1]=C.compareLines(ref,cur,4)
        elseif C.gearScore then
            local _,delta,pct=C.gearScore(ref,true)
            if delta then
                local col=delta>0 and "|cff4de07a" or delta<0 and "|cfff07070" or "|cffc8ccd0"
                local by=C.gearScoredBy and C.gearScoredBy()
                blocks[#blocks+1]="Empty "..tostring(slotName or "gear").." slot\n"..col.."Score "
                    ..(C.gearPointsText and C.gearPointsText(delta,pct) or string.format("%+.1f",delta)).."|r"
                    ..(by and ("\n|cff8a96a3"..by.."|r") or "")
            end
        end
    end
    return #blocks>0 and table.concat(blocks,"\n\n") or nil
end
local function buyRead()
    local out={}
    for i,r in ipairs(S.browse) do
        local k=r.itemKey
        local info=keyInfo(k)
        local id=k and k.itemID
        local name=txt(info.itemName,nil) or (id and txt(call(itemInfo,id))) or "..."
        local icon=info.iconFileID or (id and C_Item and call(C_Item.GetItemIconByID,id))
        local commodity=isCommodity(info)
        local lvl=num(k and k.itemLevel) or 0
        local up=not commodity and rowBrowseUpgrade(k,id,lvl)
        local e={key=keyString(k) or ("r"..i),itemKey=k,itemID=id,commodity=commodity,name=name,icon=icon,
            quality=num(info.quality),count=num(r.totalQuantity),
            sub="from "..money(r.minPrice)..((not commodity and lvl>1) and ("  ·  ilvl "..lvl) or "")
                ..(up and "  ·  |cff4de07aUP|r" or "")
                ..(r.containsOwnerItem and "  ·  |cff80d5eeyours|r" or "")}
        if e.key==S.searched then
            e.list=listings(k,commodity)
            local lines={}
            if commodity then
                local n,first=0,e.list[1]
                for _,l in ipairs(e.list) do n=n+l.qty end
                lines[#lines+1]=n.." on sale"..(first and (", from "..money(first.price).." each") or "")
            end
            for j=1,math.min(4,#e.list) do
                local l=e.list[j]
                lines[#lines+1]=l.qty.." x "..money(l.price)..(commodity and "" or (l.qty>1 and " the lot" or ""))
                    ..(l.mine and "  |cff80d5ee(yours)|r" or "")
            end
            if #e.list==0 then lines[#lines+1]="Asking the house..." end
            local pick=(e.list and ((function() for _,l in ipairs(e.list) do if not l.mine then return l end end end)() or e.list[1]))
            local details=itemDetailsText(id,pick and pick.link,k,nil)
            e.info=details and (details.."\n\n|cff9fc0dcListings|r\n"..table.concat(lines,"\n")) or table.concat(lines,"\n")
        else
            e.info="Asking the house..."
        end
        out[#out+1]=e
    end
    return out
end
-- the cheapest listing that isn't yours
local function cheapest(e)
    for _,l in ipairs(e.list or {}) do if not l.mine then return l end end
end
local function buyAmount(e,qty)
    if combat() then return "Leave combat first." end
    local have=0
    for _,l in ipairs(e.list or {}) do if not l.mine then have=have+l.qty end end
    qty=math.min(qty,have)
    if qty<1 then return "None on sale from others." end
    -- (the house quotes the exact price; Confirm pays it)
    S.buy={itemID=e.itemID,qty=qty,name=e.name}
    S.armed=nil
    if AH.StartCommoditiesPurchase then
        local ok=pcall(AH.StartCommoditiesPurchase,e.itemID,qty)
        if not ok then S.buy=nil; return "The house didn't take that." end
    end
    return "Asking the price of "..qty.."..."
end
local buyActions={
    -- an item: tap once to see the price, again to pay
    {label="Buy",show=function(e) return not e.commodity and cheapest(e)~=nil end,
        label2=function(e)
            local l=cheapest(e)
            if S.armed=="buy:"..(l and l.id or "") then return "Pay "..money(l.price) end
            return "Buy  ·  "..money(l and l.price)
        end,
        color={.12,.29,.21},
        fn=function(e)
            local l=cheapest(e)
            if not l then return "None on sale from others." end
            if combat() then return "Leave combat first." end
            local tag="buy:"..(l.id or "")
            if S.armed~=tag then S.armed=tag; return "Tap again to pay "..money(l.price) end
            S.armed=nil
            if GetMoney() < l.price then return "Not enough money." end
            local ok=pcall(AH.PlaceBid,l.id,l.price)
            return ok and ("Buying "..e.name.."...") or "The house didn't take that."
        end},
    -- an amount: the house quotes first (one tap), the second pays
    {label="Buy 1",show=function(e) return e.commodity and not S.buy end,fn=function(e) return buyAmount(e,1) end},
    {label="Buy 5",show=function(e) return e.commodity and not S.buy end,fn=function(e) return buyAmount(e,5) end},
    {label="Buy a stack",show=function(e) return e.commodity and not S.buy end,
        label2=function(e) return "Buy a stack ("..maxStack(e.itemID)..")" end,
        fn=function(e) return buyAmount(e,maxStack(e.itemID)) end},
    {label="Pay",show=function(e) return e.commodity and S.buy and S.buy.itemID==e.itemID end,
        color={.12,.29,.21},
        label2=function() return S.buy.total and ("Pay "..money(S.buy.total).." for "..S.buy.qty) or "Waiting for the price..." end,
        fn=function()
            local b=S.buy
            if not (b and b.total) then return "Waiting for the house's price." end
            if GetMoney() < b.total then return "Not enough money." end
            local ok=pcall(AH.ConfirmCommoditiesPurchase,b.itemID,b.qty)
            return ok and ("Buying "..b.qty.." "..b.name.."...") or "The house didn't take that."
        end},
    {label="Cancel",show=function(e) return e.commodity and S.buy and S.buy.itemID==e.itemID end,
        fn=function() S.buy=nil; call(AH.CancelCommoditiesPurchase); return "Not bought." end},
}

---------------------------------------------------------------------------
-- Sell
---------------------------------------------------------------------------
local function bagItems()
    local out,seen={},{}
    if not (ItemLocation and C_Container) then return out end
    for bag=0,(NUM_BAG_SLOTS or 4) do
        for slot=1,(num(call(C_Container.GetContainerNumSlots,bag)) or 0) do
            local info=call(C_Container.GetContainerItemInfo,bag,slot)
            if type(info)=="table" and info.itemID and not info.isLocked then
                local loc=ItemLocation:CreateFromBagAndSlot(bag,slot)
                if loc and call(AH and AH.IsSellItemValid,loc,false) then
                    local itemKey=ah("GetItemKeyFromItem",loc)
                    local commodity=isCommodity(nil,loc)
                    -- (a commodity: one row for all you carry; an item: one per slot)
                    local key=commodity and ("c"..info.itemID) or ("s"..bag..":"..slot)
                    if not seen[key] then
                        seen[key]=true
                        local count=commodity and (num(call(C_Item and C_Item.GetItemCount or GetItemCount,info.itemID)) or info.stackCount)
                            or (num(info.stackCount) or 1)
                        out[#out+1]={key=key,loc=loc,itemKey=itemKey,itemID=info.itemID,commodity=commodity,
                            name=txt(info.itemName,nil) or txt(call(itemInfo,info.hyperlink),"?"),icon=info.iconFileID,
                            quality=num(info.quality),count=count,link=info.hyperlink}
                    end
                end
            end
        end
    end
    table.sort(out,function(a,b) return a.name<b.name end)
    return out
end
-- the price to post at: yours if you set one, else 1s under the cheapest
-- that isn't yours, else three times the vendor price
local function suggest(e)
    if S.prices[e.key] then return S.prices[e.key],"your price" end
    local l
    for _,x in ipairs(e.list or {}) do
        local unit=e.commodity and x.price or (x.price and x.price/math.max(1,x.qty))
        if unit and (not l or unit<l.unit) then l={unit=unit,mine=x.mine} end
    end
    if l then
        if l.mine then return silver(l.unit),"the same as yours, the cheapest" end
        return silver(l.unit-100),"1s under the cheapest ("..money(l.unit)..")"
    end
    local vendor=num(select(11,call(itemInfo,e.link or e.itemID))) or 0
    return silver(vendor*3),"no one else sells it: 3x the vendor price"
end
local function deposit(e,qty)
    if e.commodity then return num(ah("CalculateCommodityDeposit",e.itemID,S.duration,qty)) end
    return num(ah("CalculateItemDeposit",e.loc,S.duration,qty))
end
local function sellRead()
    local out=bagItems()
    for _,e in ipairs(out) do
        local k=keyString(e.itemKey)
        e.sub=(e.commodity and ("you have "..(e.count or 1)) or "")
        if k and k==S.searched then
            e.list=listings(e.itemKey,e.commodity)
            local price,why=suggest(e)
            e.price=price
            local qty=e.commodity and e.count or 1
            local dep=deposit(e,qty)
            local baseInfo=(e.commodity and (money(price).." each, "..qty.." = "..money(price*qty)) or money(price))
                .."\n|cff9aa5adi.e. "..why.."|r"
                ..(dep and ("\nDeposit "..money(dep)) or "")
                .."\n"..#e.list.." listing"..(#e.list==1 and "" or "s").." now"
            local details=itemDetailsText(e.itemID,e.link,e.itemKey,e.loc)
            e.info=details and (baseInfo.."\n\n"..details) or baseInfo
        else
            e.info="Asking the house for prices..."
        end
    end
    return out
end
local function step(e,dir)
    local p=e.price or suggest(e)
    local d=math.max(100,silver(p*.05))
    S.prices[e.key]=math.max(100,p+dir*d)
    S.post=nil
end
local function post(e,qty)
    if combat() then return "Leave combat first." end
    local price=e.price
    if not price then return "Waiting for prices." end
    local loc=e.loc
    if not (loc and loc.IsValid and loc:IsValid()) then return "That item moved; try again." end
    local ok,needs
    if e.commodity then ok,needs=pcall(AH.PostCommodity,loc,S.duration,qty,price)
    else ok,needs=pcall(AH.PostItem,loc,S.duration,qty,nil,price*qty) end
    if not ok then return "The house didn't take that." end
    if needs then
        -- (the house asks to be sure, e.g. far under the usual price)
        S.post={key=e.key,loc=loc,commodity=e.commodity,qty=qty,price=price}
        return "The house asks you to confirm."
    end
    S.prices[e.key]=nil
    return "Posting "..qty.." "..e.name.."..."
end
local sellActions={
    {label="Post",color={.12,.29,.21},show=function(e) return e.price and not (S.post and S.post.key==e.key) end,
        label2=function(e) return "Post"..(e.commodity and ((e.count or 1)>1 and (" all "..e.count) or "") or "").."  ·  "..money(e.price*(e.commodity and e.count or 1)) end,
        fn=function(e) return post(e,e.commodity and e.count or 1) end},
    {label="Post 1",show=function(e) return e.price and e.commodity and (e.count or 1)>1 and not S.post end,
        label2=function(e) return "Post 1  ·  "..money(e.price) end,
        fn=function(e) return post(e,1) end},
    {label="Confirm",color={.35,.26,.1},show=function(e) return S.post and S.post.key==e.key end,
        label2=function() return "Confirm  ·  "..money(S.post.price*S.post.qty) end,
        fn=function(e)
            local p=S.post; S.post=nil
            if combat() then return "Leave combat first." end
            local ok
            if p.commodity then ok=pcall(AH.ConfirmPostCommodity,p.loc,S.duration,p.qty,p.price)
            else ok=pcall(AH.ConfirmPostItem,p.loc,S.duration,p.qty,nil,p.price*p.qty) end
            S.prices[e.key]=nil
            return ok and ("Posting "..p.qty.." "..e.name.."...") or "The house didn't take that."
        end},
    {label="Cheaper",show=function(e) return e.price end,label2=function(e) return "Cheaper (-5%)" end,
        fn=function(e) step(e,-1) end},
    {label="Dearer",show=function(e) return e.price end,label2=function(e) return "Dearer (+5%)" end,
        fn=function(e) step(e,1) end},
    {label="Time",show=function(e) return e.price end,label2=function() return "Lasts "..DURATIONS[S.duration][2].." (tap to change)" end,
        fn=function() S.duration=S.duration%#DURATIONS+1; S.post=nil end},
}

---------------------------------------------------------------------------
-- Mine
---------------------------------------------------------------------------
local function mineRead()
    local out={}
    for i=1,(num(ah("GetNumOwnedAuctions")) or 0) do
        local r=ah("GetOwnedAuctionInfo",i)
        if type(r)=="table" then
            local k=r.itemKey
            local info=keyInfo(k)
            local id=k and k.itemID
            local sold=num(r.status)==1
            local buyout=num(r.buyoutAmount)
            local left=num(r.timeLeftSeconds)
            local when=left and (left>=3600 and (math.floor(left/3600).." h") or (math.ceil(left/60).." min")) or TIMELEFT[num(r.timeLeft) or -1] or ""
            local mineInfo=(sold and "Sold: the money comes by mail." or
                ((buyout and ("Buyout "..money(buyout)) or "No buyout")
                ..(num(r.bidAmount) and ("\nBid "..money(r.bidAmount)..(r.bidder and " (someone bid)" or "")) or "")
                ..(when~="" and ("\n"..when.." left") or "")))
            local details=itemDetailsText(id,r.itemLink,k,nil)
            out[#out+1]={key="o"..txt(r.auctionID,i),auctionID=r.auctionID,
                name=txt(info.itemName,nil) or (id and txt(call(itemInfo,id))) or "...",
                icon=info.iconFileID or (id and C_Item and call(C_Item.GetItemIconByID,id)),
                quality=num(info.quality),count=num(r.quantity),sold=sold,dim=sold,
                sub=(sold and "|cff60e080sold|r" or (buyout and money(buyout) or "bid only"))..(not sold and when~="" and ("  ·  "..when) or ""),
                info=details and (mineInfo.."\n\n"..details) or mineInfo}
        end
    end
    return out
end
local mineActions={
    {label="Cancel",show=function(e) return not e.sold end,color={.35,.12,.12},
        label2=function(e)
            if S.armed=="cancel:"..tostring(e.auctionID) then
                local cost=num(ah("GetCancelCost",e.auctionID))
                return "Sure? "..(cost and cost>0 and ("costs "..money(cost)) or "tap again")
            end
            return "Cancel auction"
        end,
        fn=function(e)
            if combat() then return "Leave combat first." end
            if AH.CanCancelAuction and not ah("CanCancelAuction",e.auctionID) then return "This one can't be cancelled." end
            local tag="cancel:"..tostring(e.auctionID)
            if S.armed~=tag then S.armed=tag; return "Tap again to cancel." end
            S.armed=nil
            local ok=pcall(AH.CancelAuction,e.auctionID)
            return ok and "Cancelling..." or "The house didn't take that."
        end},
}
local function queryOwned() send(function() ah("QueryOwnedAuctions",sorts()) end) end

---------------------------------------------------------------------------
-- The page: one list page, its rows and buttons by mode
---------------------------------------------------------------------------
local mode="buy"
local actions={}
local function pick(list)
    -- (the list page's buttons are made once: each mode's are mixed in,
    -- each shown only in its own mode)
    for _,a in ipairs(list) do
        local show=a.show
        a.mode=mode
        a.show=function(e,p) return p.mode==a.mode and (not show or show(e,p)) end
        actions[#actions+1]=a
    end
end
mode="buy"; pick(buyActions)
mode="sell"; pick(sellActions)
mode="mine"; pick(mineActions)
local page=C.listPage({
    modes={{"buy","Buy"},{"sell","Sell"},{"mine","Yours"}},
    read=function(m)
        if m=="sell" then return sellRead() elseif m=="mine" then return mineRead() end
        return buyRead()
    end,
    empty="Search the house for something",
    actions=actions,
    status=function(p)
        if S.note and GetTime()-S.note[2]<6 then return S.note[1] end
        if not ready() then return "The house is busy..." end
        if p.mode=="buy" and #S.browse==0 then
            local cat,sub=activeCategory()
            local scope=sub and sub.name or (S.catIdx>1 and cat and cat.name)
            if S.query~="" then return "Nothing found for \""..S.query.."\""..(scope and (" in "..scope) or "") end
            return scope and ("Nothing found in "..scope) or "Pick a category or type a name, then Search"
        end
        return "Your gold: "..money(GetMoney and GetMoney() or 0)
    end,
})
local function closeDrop(self)
    self.openMenu=nil
    if self.dropCatch then self.dropCatch:Hide() end
    if self.dropMenu then self.dropMenu:Hide() end
end
local function openDrop(self,which,anchor,items,curIdx,onPick)
    if self.openMenu==which then closeDrop(self); return end
    self.openMenu=which
    if not self.dropCatch then
        local catch=CreateFrame("Button",nil,self.host)
        catch:SetAllPoints(self.host); catch:SetFrameStrata("HIGH")
        catch:SetScript("OnClick",function() closeDrop(self) end)
        self.dropCatch=catch
    end
    if not self.dropMenu then
        local menu=CreateFrame("Frame",nil,self.host)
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
    local menu=self.dropMenu
    local cols=#items>20 and 3 or (#items>8 and 2 or 1)
    local iw,ih,pad,gap=cols==3 and 112 or (cols==2 and 146 or 174),22,4,3
    local rowsN=math.ceil(#items/cols)
    menu:SetSize(cols*iw+(cols-1)*gap+pad*2,rowsN*ih+(rowsN-1)*gap+pad*2)
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT",anchor,"BOTTOMLEFT",0,-2)
    for i,item in ipairs(items) do
        local it=menu.items[i]
        if not it then
            local b,bg,lab=C.button(menu,"",iw,ih)
            lab:SetFont(STANDARD_TEXT_FONT,12,"")
            it={b=b,bg=bg,lab=lab}
            menu.items[i]=it
        end
        local col,rIdx=(i-1)%cols,math.floor((i-1)/cols)
        it.b:SetSize(iw,ih); it.b:ClearAllPoints()
        it.b:SetPoint("TOPLEFT",menu,"TOPLEFT",pad+col*(iw+gap),-pad-rIdx*(ih+gap))
        it.lab:SetText(item.label)
        C.chrome(it.bg,item.idx==curIdx and "active" or "choice")
        it.b:SetScript("OnClick",function() closeDrop(self); onPick(item.idx) end)
        it.b:Show()
    end
    for i=#items+1,#menu.items do menu.items[i].b:Hide() end
    self.dropCatch:Show(); menu:Show()
end
local function scrollDetailTo(self,v)
    if not self.dScroll then return end
    local maxScroll=math.max(0,(self.dContent:GetHeight() or 0)-(self.dScroll:GetHeight() or 0))
    self.dScroll:SetVerticalScroll(math.max(0,math.min(maxScroll,v)))
end
-- (the selected row's prices are asked for as it's picked)
local baseRefresh=page.refresh
function page:refresh()
    baseRefresh(self)
    -- the shown buttons, stacked up from the panel's foot
    local n=0
    for i=#self.dActs,1,-1 do
        local x=self.dActs[i]
        if x.b:IsShown() then
            x.b:ClearAllPoints(); x.b:SetPoint("BOTTOMLEFT",8,8+n*34); n=n+1
        end
    end
    local buyMode=self.mode=="buy"
    -- Adjust row positions for the Buy filter strip vs Sell/Yours
    local cw,cols=self.cw,self.cols
    local rowH=buyMode and 40 or 44
    local rowGap=buyMode and 3 or 4
    local topY=buyMode and -58 or -32
    for i,r in ipairs(self.rows or {}) do
        local col,row=(i-1)%cols,math.floor((i-1)/cols)
        r:SetSize(cw,rowH)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT",col*(cw+6),topY-row*(rowH+rowGap))
        r.icon:SetSize(buyMode and 32 or 36,buyMode and 32 or 36)
        r.sub:ClearAllPoints()
        r.sub:SetPoint("TOPLEFT",46,buyMode and -22 or -24)
    end
    -- Size and scroll-fit the detail text above only the actually shown buttons
    if self.dScroll then
        local availH=math.max(40,288-56-10-n*34)
        self.dScroll:SetHeight(availH)
        local sh=(self.dInfo.GetStringHeight and num(self.dInfo:GetStringHeight()) or 0)+6
        local ch=math.max(availH,sh)
        self.dInfo:SetHeight(ch)
        self.dContent:SetHeight(ch)
        if self.dScroll.UpdateScrollChildRect then self.dScroll:UpdateScrollChildRect() end
        local e=self:current()
        local curKey=e and e.key or ""
        if curKey~=self.lastDetailKey then
            self.lastDetailKey=curKey
            scrollDetailTo(self,0)
        else
            scrollDetailTo(self,self.dScroll:GetVerticalScroll() or 0)
        end
    end
    if self.mode~=self.lastMode then
        self.lastMode=self.mode
        closeDrop(self)
        S.armed=nil; S.post=nil
        if self.mode=="mine" then queryOwned() end
        if self.search then self.search:SetShown(buyMode); self.go:SetShown(buyMode) end
        if self.catBtn then
            self.catBtn:SetShown(buyMode)
            self.subBtn:SetShown(buyMode)
            if self.usableBtn then self.usableBtn:SetShown(buyMode and usableFilterEnum()~=nil) end
        end
    end
    if buyMode and self.catLab then
        local cat,sub=activeCategory()
        self.catLab:SetText("Cat: "..(cat and cat.name or "All").." v")
        local hasSubs=cat and #(cat.subs or {})>0
        self.subBtn:SetAlpha(hasSubs and 1 or .45)
        self.subLab:SetText(sub and (sub.name.." v") or (hasSubs and "All sub v" or "All"))
        if self.usableBg then C.chrome(self.usableBg,S.usable and "active" or "choice") end
    end
    local e=self:current()
    local k=e and e.itemKey and keyString(e.itemKey)
    if k and k~=S.searched then
        S.armed=nil
        if S.buy and S.buy.itemID~=e.itemID then call(AH.CancelCommoditiesPurchase); S.buy=nil end
        searchItem(e.itemKey)
        C_Timer.After(0,C.refresh)
    end
    -- the house has more results: asked for as you page down to them
    if buyMode and self.offset+self.per>=#(self.entries or {}) and #S.browse>0
        and AH and AH.HasFullBrowseResults and not ah("HasFullBrowseResults") and S.moreAsked~=#S.browse then
        S.moreAsked=#S.browse
        send(function() ah("RequestMoreBrowseResults") end)
    end
end
local baseBuild=page.build
function page:build(frame)
    baseBuild(self,frame)
    self.host=frame
    -- Slim down mode tabs so Search & Prev/Next have plenty of room
    for idx,m in ipairs({"buy","sell","mine"}) do
        local bg=self.modeBtns and self.modeBtns[m]
        local b=bg and bg:GetParent()
        if b then
            b:SetSize(72,26); b:ClearAllPoints(); b:SetPoint("TOPLEFT",(idx-1)*76,0)
        end
    end
    -- Wrap dInfo in a scrollable area above the detail action buttons
    local detail=self.dInfo:GetParent()
    local sf=CreateFrame("ScrollFrame",nil,detail)
    sf:SetPoint("TOPLEFT",8,-56); sf:SetSize(self.detW-16,180)
    if sf.SetClipsChildren then sf:SetClipsChildren(true) end
    local content=CreateFrame("Frame",nil,sf)
    content:SetSize(self.detW-16,180)
    sf:SetScrollChild(content)
    self.dInfo:SetParent(content)
    self.dInfo:ClearAllPoints(); self.dInfo:SetPoint("TOPLEFT",0,0); self.dInfo:SetWidth(self.detW-16)
    sf:EnableMouse(true)
    if sf.EnableMouseWheel then sf:EnableMouseWheel(true) end
    sf:SetScript("OnMouseWheel",function(_,d) scrollDetailTo(self,(sf:GetVerticalScroll() or 0)-d*24) end)
    local dragY,startScroll
    sf:SetScript("OnMouseDown",function()
        local _,y=GetCursorPosition(); dragY=y/(sf:GetEffectiveScale() or 1); startScroll=sf:GetVerticalScroll() or 0
    end)
    sf:SetScript("OnMouseUp",function() dragY=nil end)
    sf:SetScript("OnUpdate",function()
        if not dragY then return end
        local _,y=GetCursorPosition(); y=y/(sf:GetEffectiveScale() or 1)
        scrollDetailTo(self,startScroll+(y-dragY))
    end)
    self.dScroll,self.dContent=sf,content
    -- Search box and Search button cleanly placed between tabs and Prev/Next
    local box=CreateFrame("EditBox",nil,frame,"InputBoxTemplate")
    box:SetSize(148+C.pageExtra(),24); box:SetPoint("TOPLEFT",232,-1)
    box:SetAutoFocus(false)
    box:SetFont(STANDARD_TEXT_FONT,13,"")
    local function go()
        box:ClearFocus(); C.hideKeyboard()
        closeDrop(self)
        page.offset=0; page.sel=nil; S.searched=nil
        browse(C.text(box:GetText()))
        C.refresh()
    end
    box:SetScript("OnEnterPressed",go)
    box:HookScript("OnEditFocusGained",function(f)
        C.showKeyboard(f,{word="Search",done=go,label=function() return "Search:" end})
    end)
    box:SetScript("OnEscapePressed",function(f) f:ClearFocus() end)
    local b,_,l=C.button(frame,"Search",62,26,go)
    b:SetPoint("TOPLEFT",386+C.pageExtra(),0)
    l:SetFont(STANDARD_TEXT_FONT,12,"")
    self.search,self.go=box,b
    -- Category, Subcategory, and Usable filter strip (Buy mode)
    local cb,_,cl=C.button(frame,"Cat: All v",160,24,function()
        local items={}
        for idx,c in ipairs(getCategories()) do items[#items+1]={idx=idx,label=c.name} end
        openDrop(self,"cat",self.catBtn,items,S.catIdx,function(idx)
            S.catIdx=idx; S.subIdx=0; page.offset=0; page.sel=nil; S.searched=nil
            browse(C.text(box:GetText())); C.refresh()
        end)
    end)
    cb:SetPoint("TOPLEFT",0,-30)
    cl:ClearAllPoints(); cl:SetPoint("LEFT",6,0); cl:SetPoint("RIGHT",-6,0); cl:SetJustifyH("LEFT"); cl:SetFont(STANDARD_TEXT_FONT,11,"")
    local sb,_,sl=C.button(frame,"All",116,24,function()
        local cat=activeCategory()
        local subs=cat and cat.subs or {}
        if #subs==0 then return end
        local items={{idx=0,label="All "..cat.name}}
        for idx,s in ipairs(subs) do items[#items+1]={idx=idx,label=s.name} end
        openDrop(self,"sub",self.subBtn,items,S.subIdx,function(idx)
            S.subIdx=idx; page.offset=0; page.sel=nil; S.searched=nil
            browse(C.text(box:GetText())); C.refresh()
        end)
    end)
    sb:SetPoint("TOPLEFT",164,-30)
    sl:ClearAllPoints(); sl:SetPoint("LEFT",6,0); sl:SetPoint("RIGHT",-6,0); sl:SetJustifyH("LEFT"); sl:SetFont(STANDARD_TEXT_FONT,11,"")
    local ub,ubg,ul=C.button(frame,"Usable",88,24,function()
        S.usable=not S.usable; page.offset=0; page.sel=nil; S.searched=nil
        browse(C.text(box:GetText())); C.refresh()
    end)
    ub:SetPoint("TOPLEFT",284,-30)
    ul:SetFont(STANDARD_TEXT_FONT,11,"")
    frame:HookScript("OnHide",function() closeDrop(self) end)
    self.catBtn,self.catLab,self.subBtn,self.subLab,self.usableBtn,self.usableBg=cb,cl,sb,sl,ub,ubg
end
C.register("auction","Auction House",page,true)
C.auctionPage=page

---------------------------------------------------------------------------
-- The house's answers, and following its window
---------------------------------------------------------------------------
local back
local ev=CreateFrame("Frame")
for _,e in ipairs({"AUCTION_HOUSE_SHOW","AUCTION_HOUSE_CLOSED","AUCTION_HOUSE_THROTTLED_SYSTEM_READY",
    "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED","AUCTION_HOUSE_BROWSE_RESULTS_ADDED","AUCTION_HOUSE_BROWSE_FAILURE",
    "ITEM_SEARCH_RESULTS_UPDATED","ITEM_SEARCH_RESULTS_ADDED","COMMODITY_SEARCH_RESULTS_UPDATED","COMMODITY_SEARCH_RESULTS_ADDED",
    "COMMODITY_PRICE_UPDATED","COMMODITY_PRICE_UNAVAILABLE","COMMODITY_PURCHASE_SUCCEEDED","COMMODITY_PURCHASE_FAILED",
    "AUCTION_HOUSE_PURCHASE_COMPLETED","OWNED_AUCTIONS_UPDATED","AUCTION_CANCELED","AUCTION_HOUSE_AUCTION_CREATED",
    "AUCTION_HOUSE_SHOW_ERROR","ITEM_KEY_ITEM_INFO_RECEIVED","GET_ITEM_INFO_RECEIVED","AUCTION_HOUSE_POST_ERROR","AUCTION_HOUSE_DISABLED","BAG_UPDATE_DELAYED","PLAYER_MONEY"}) do
    pcall(ev.RegisterEvent,ev,e)
end
local function again()
    -- the listings of what's picked, asked for again after a change
    local e=page.current and page:current()
    if e and e.itemKey then searchItem(e.itemKey) end
end
ev:SetScript("OnEvent",function(_,event,a1,a2)
    if event=="AUCTION_HOUSE_SHOW" then
        S.open=true; S.browse={}; S.searched=nil; S.buy=nil; S.armed=nil; S.post=nil; S.prices={}; S.upCache={}; S.categories=nil
        S.catIdx=1; S.subIdx=0; S.usable=false
        local cur=C.currentPage and C.currentPage()
        if cur~="auction" and cur~="bags" then back=cur end
        page.offset=0; page.sel=nil; page.mode="buy"; page.lastMode=nil
        C.openLater("auction")
        return
    elseif event=="AUCTION_HOUSE_CLOSED" then
        C.cancelOpen("auction")
        S.open=false; S.buy=nil; S.post=nil; S.armed=nil; S.want=nil
        local cur=C.currentPage and C.currentPage()
        if (cur=="auction" or cur=="bags") and back and C.selectPage then C.selectPage(back,true) end
        back=nil
        return
    end
    if not S.open then return end
    if event=="AUCTION_HOUSE_THROTTLED_SYSTEM_READY" then
        local job=S.want; S.want=nil
        if job then job() end
    elseif event=="AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event=="AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
        S.browse=ah("GetBrowseResults") or {}
    elseif event=="AUCTION_HOUSE_BROWSE_FAILURE" then
        note("The search failed; try again.")
    elseif event=="COMMODITY_PRICE_UPDATED" then
        -- (unit price, total price) for the amount asked
        if S.buy then S.buy.unit,S.buy.total=num(a1),num(a2) end
    elseif event=="COMMODITY_PRICE_UNAVAILABLE" then
        S.buy=nil; note("The house couldn't price that amount.")
    elseif event=="COMMODITY_PURCHASE_SUCCEEDED" or event=="AUCTION_HOUSE_PURCHASE_COMPLETED" then
        note("Bought."); S.buy=nil; S.armed=nil; again()
    elseif event=="COMMODITY_PURCHASE_FAILED" then
        note("Not bought: someone was quicker, or the price changed."); S.buy=nil; again()
    elseif event=="AUCTION_HOUSE_AUCTION_CREATED" then
        note("Posted."); S.post=nil; again()
    elseif event=="AUCTION_CANCELED" then
        note("Cancelled."); queryOwned()
    elseif event=="AUCTION_HOUSE_SHOW_ERROR" or event=="AUCTION_HOUSE_POST_ERROR" then
        note("The house said no."); S.buy=nil; S.post=nil
    elseif event=="AUCTION_HOUSE_DISABLED" then
        note("The auction house is closed right now.")
    elseif event=="BAG_UPDATE_DELAYED" and page.mode=="sell" then
        S.post=nil
    end
    if C.refresh then C.refresh() end
end)
