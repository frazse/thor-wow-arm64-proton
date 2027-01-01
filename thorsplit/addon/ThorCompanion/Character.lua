-- Character tab on the second screen: your gear (with upgrades from your
-- bags), your stats, reputations and skills. Gear is swapped by tapping a
-- slot and then one of the bag items that fit it (out of combat).
local _,C=...
local char={view="gear",offset=0}
local W,H=576,360
local ROW=29

local function combat() return InCombatLockdown and InCombatLockdown() end
local function try(fn,...)
    local r={pcall(fn,...)}
    if r[1] then return select(2,unpack(r,1,(table.maxn and table.maxn(r)) or #r)) end
end
local function num(v) return C.number(v) end
local function txt(v,fallback) return C.text(v,fallback) end

---------------------------------------------------------------------------
-- Gear
---------------------------------------------------------------------------
local SLOTS={
    {1,"Head"},{2,"Neck"},{3,"Shoulder"},{15,"Back"},{5,"Chest"},{4,"Shirt"},{19,"Tabard"},{9,"Wrist"},
    {10,"Hands"},{6,"Waist"},{7,"Legs"},{8,"Feet"},{11,"Ring"},{12,"Ring"},{13,"Trinket"},{14,"Trinket"},
    {16,"Main hand"},{17,"Off hand"},{18,"Ranged"},
}
local SLOT_LABEL={}
for _,entry in ipairs(SLOTS) do SLOT_LABEL[entry[1]]=entry[2] end
function C.slotLabel(slot) return SLOT_LABEL[slot] end
local FITS={
    INVTYPE_HEAD={1},INVTYPE_NECK={2},INVTYPE_SHOULDER={3},INVTYPE_BODY={4},INVTYPE_CHEST={5},INVTYPE_ROBE={5},
    INVTYPE_WAIST={6},INVTYPE_LEGS={7},INVTYPE_FEET={8},INVTYPE_WRIST={9},INVTYPE_HAND={10},INVTYPE_FINGER={11,12},
    INVTYPE_TRINKET={13,14},INVTYPE_CLOAK={15},INVTYPE_WEAPON={16,17},INVTYPE_2HWEAPON={16},INVTYPE_WEAPONMAINHAND={16},
    INVTYPE_WEAPONOFFHAND={17},INVTYPE_SHIELD={17},INVTYPE_HOLDABLE={17},INVTYPE_RANGED={18},INVTYPE_RANGEDRIGHT={18},
    INVTYPE_THROWN={18},INVTYPE_RELIC={18},INVTYPE_TABARD={19},
}
local QUALITY={[0]={.62,.62,.62},{1,1,1},{.12,1,0},{0,.44,.87},{.64,.21,.93},{1,.5,0},{.9,.8,.5},{0,.8,1}}
local function qcolor(q) return QUALITY[q or 1] or QUALITY[1] end

local function itemInfo(link)
    if not link then return end
    local name,_,quality,ilvl,minLevel,_,_,_,equipLoc,icon,_,classID,subclassID
    if C_Item and C_Item.GetItemInfo then
        name,_,quality,ilvl,minLevel,_,_,_,equipLoc,icon,_,classID,subclassID=C_Item.GetItemInfo(link)
    else
        name,_,quality,ilvl,minLevel,_,_,_,equipLoc,icon,_,classID,subclassID=GetItemInfo(link)
    end
    if not name then return end
    local real=(C_Item and C_Item.GetDetailedItemLevelInfo and C_Item.GetDetailedItemLevelInfo(link))
        or (GetDetailedItemLevelInfo and GetDetailedItemLevelInfo(link))
    return {name=name,quality=quality,ilvl=num(real) or num(ilvl) or 0,minLevel=num(minLevel) or 0,
        equipLoc=equipLoc,icon=icon,classID=classID,subclassID=subclassID,link=link}
end
local function equipped(slot)
    local link=GetInventoryItemLink("player",slot)
    local o=itemInfo(link)
    if o then
        local cur,max=GetInventoryItemDurability(slot)
        o.durability=(num(cur) and num(max) and max>0) and cur/max or nil
    end
    return o
end
-- Whether you can use a bag item, the way the game shows it: its tooltip
-- paints what you lack (armour / weapon type, level, class) red. Returns
-- usable, and whether its type line (sub) is the red one.
local function isRed(c) return type(c)=="table" and (c.r or 0)>.9 and (c.g or 1)<.3 and (c.b or 1)<.3 end
-- The lines of a bag item's tooltip with their colours: read from a
-- hidden tooltip of our own (the game's tooltip data doesn't always carry
-- the colours).
local scan
-- (method: SetBagItem (bag, slot) or SetInventoryItem ("player", slot))
local function scanLines(method,...)
    if not scan then
        scan=CreateFrame("GameTooltip","ThorCompanionScanTip",UIParent,"GameTooltipTemplate")
        scan:SetOwner(UIParent,"ANCHOR_NONE")
    end
    scan:ClearLines()
    scan:SetOwner(UIParent,"ANCHOR_NONE")
    local ok=pcall(scan[method],scan,...)
    if not ok then return end
    local out={}
    for i=2,scan:NumLines() do
        for _,side in ipairs({"Left","Right"}) do
            local fs=_G["ThorCompanionScanTipText"..side..i]
            if fs and fs:IsShown() then
                local text=C.text(fs:GetText())
                local r,g,b=fs:GetTextColor()
                out[#out+1]={text=text,c={r=r,g=g,b=b}}
            end
        end
    end
    scan:Hide()
    return out
end
local function tipLines(bag,slot) return scanLines("SetBagItem",bag,slot) end
-- an item's tooltip as text with its colours, its name first
local function itemText(o,lines)
    local function hex(c) return string.format("|cff%02x%02x%02x",(c.r or 1)*255,(c.g or 1)*255,(c.b or 1)*255) end
    local out={}
    if o then
        local q=o.quality and qcolor(o.quality) or {1,1,1}
        out[1]=hex({r=q[1],g=q[2],b=q[3]})..(o.name or "?").."|r"
    end
    for _,l in ipairs(lines or {}) do
        if l.text and l.text~="" then out[#out+1]=hex(l.c)..l.text.."|r" end
    end
    return table.concat(out,"\n")
end
-- The proficiency each armour / weapon type needs: its spell, known or
-- not (by class and subclass ID, so it doesn't depend on the language).
local PROF
PROF={
    [4]={[1]=9078,[2]=9077,[3]=8737,[4]=750,[6]=9116},
    [2]={[0]=196,[1]=197,[2]=264,[3]=266,[4]=198,[5]=199,[6]=200,[7]=201,[8]=202,[10]=227,[13]=15590,[15]=1180,[16]=2567,[18]=5011,[19]=5009},
}
local function profIds() return PROF end
function C.hasProficiency(classID,subclassID)
    local id=PROF[classID or -1] and PROF[classID][subclassID or -1]
    if not id then return true end
    if IsPlayerSpell then return IsPlayerSpell(id) and true or false end
    if IsSpellKnown then return IsSpellKnown(id) and true or false end
    return true
end
local function itemClass(bag,slot)
    local info=C_Container and C_Container.GetContainerItemInfo(bag,slot)
    local id=info and info.itemID
    if not id then return end
    local instant=(C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local _,_,_,_,_,classID,subclassID=instant(id)
    local full=(C_Item and C_Item.GetItemInfo) or GetItemInfo
    local _,_,_,_,minLevel=full(id)
    return classID,subclassID,C.number(minLevel) or 0
end
function C.bagItemUsable(bag,slot,sub)
    -- the type's proficiency and the level first (always readable)
    local okC,classID,subclassID,minLevel=pcall(itemClass,bag,slot)
    if okC and classID then
        local knows=C.knowsItemType and C.knowsItemType(classID,subclassID,sub)
        if knows==nil then knows=C.hasProficiency(classID,subclassID) end
        if not knows then return false,true end
        if minLevel>(UnitLevel("player") or 1) then return false,false end
    end
    local lines=tipLines(bag,slot)
    if not lines then return (okC and classID) and true or nil end
    local usable,typeRed,levelRed=true,false,false
    local want=sub and sub:lower() or nil
    for _,l in ipairs(lines) do
        if l.text~="" and isRed(l.c) then
            usable=false
            local t=l.text:lower()
            if want and (t==want or t:find(want,1,true) or want:find(t,1,true)) then typeRed=true end
            if t:find("%d") then levelRed=true end
        end
    end
    -- (red but not on a line naming the type: the type unless it's a level
    -- or other numbered requirement)
    if not usable and not typeRed and not levelRed then typeRed=true end
    return usable,typeRed
end
-- The heaviest armour you wear now: bag items heavier than that aren't
-- offered as upgrades (you may not be able to wear them).
local function heaviestArmour()
    local best=0
    for _,s in ipairs(SLOTS) do
        local o=equipped(s[1])
        if o and o.classID==4 and (o.subclassID or 0)>=1 and o.subclassID<=4 and s[1]~=2 and s[1]~=11 and s[1]~=12 and s[1]~=13 and s[1]~=14 and s[1]~=15 then
            best=math.max(best,o.subclassID)
        end
    end
    return best
end
-- Bag items that fit each slot, best item level first.
local function bagCandidates()
    local out={}
    if not (C_Container and C_Container.GetContainerNumSlots) then return out end
    local level=UnitLevel("player") or 1
    local heavy=heaviestArmour()
    for bag=0,4 do
        for slot=1,C_Container.GetContainerNumSlots(bag) do
            local info=C_Container.GetContainerItemInfo(bag,slot)
            local o=info and itemInfo(info.hyperlink)
            local fits=o and FITS[o.equipLoc or ""]
            if fits then
                o.bag,o.slot=bag,slot
                local can=C.bagItemUsable(bag,slot)
                if can==nil then
                    can=o.minLevel<=level and not (o.classID==4 and (o.subclassID or 0)>heavy and o.subclassID<=4 and heavy>0)
                end
                o.usable=can
                for _,s in ipairs(fits) do
                    out[s]=out[s] or {}
                    table.insert(out[s],o)
                end
            end
        end
    end
    for _,list in pairs(out) do table.sort(list,function(a,b) return a.ilvl>b.ilvl end) end
    return out
end

-- For the Bags tab's compare: an item's level, and what you wear where an
-- item of that equip type goes (the weaker one for rings / trinkets /
-- one-hand weapons).
function C.itemLevel(link)
    local o=itemInfo(link)
    return o and o.ilvl or 0
end
function C.equippedFor(equipLoc)
    local best,bestL
    for _,slot in ipairs(FITS[equipLoc or ""] or {}) do
        local link=GetInventoryItemLink("player",slot)
        if link then
            local l=C.itemLevel(link)
            if not bestL or l<bestL then best,bestL=link,l end
        end
    end
    return best
end
-- Bag items that are upgrades ("bag:slot" keys), for the Bags tab.
local upCache,upTime
-- Polestar's gear advice, where it gives one: its answer (per spec, from
-- the stat weights it gets from Forever Leveling BiS) decides upgrades;
-- otherwise item level does. Only Polestar's own functions are called.
local function polestarGear()
    local P=_G.Polestar
    local G=type(P)=="table" and P.Gear
    if type(G)=="table" and type(G.CanScore)=="function" and type(G.IsUpgrade)=="function" then
        local ok,can=pcall(G.CanScore)
        if ok and can then return G end
    end
end
-- Forever Leveling BiS's public API (ForeverLevelingBiS_API), asked
-- directly: the gain of a bag item for your main spec, as its bag arrows
-- and tooltip give it. Nothing of that addon is copied here.
local function flbGain(link,new)
    local F=_G.ForeverLevelingBiS_API
    if type(F)~="table" or type(F.GetGain)~="function" or (tonumber(F.version) or 1)<4 then return end
    -- (bag items are "carried"; a quest reward is a new copy)
    local ok,gain,loading=pcall(F.GetGain,link,nil,not new and {carried=true} or nil)
    if not ok or loading or type(gain)~="number" then return end
    local min=tonumber(F.UPGRADE_GAIN) or 0.05
    return gain>=min,gain
end
function C.gearScoredBy()
    local F=_G.ForeverLevelingBiS_API
    if type(F)=="table" and type(F.GetGain)=="function" then
        local label
        if type(F.GetSpec)=="function" then
            local ok,spec=pcall(F.GetSpec)
            if ok and type(spec)=="string" then label=spec:sub(1,1):upper()..spec:sub(2) end
        end
        return "Scored by Forever Leveling BiS"..(label and (" ("..label..")") or "")
    end
    return C.polestarScoredBy and C.polestarScoredBy() or nil
end
-- true / false, and its gain (points, %); nil when neither can say
function C.gearScore(link,new)
    if not link then return nil end
    local up,gain=flbGain(link,new)
    if up~=nil then return up,gain,nil end
    local G=polestarGear()
    if not G then return nil end
    local ok,up,delta,pct=pcall(G.IsUpgrade,link)
    if not ok or up==nil then return nil end
    if type(delta)~="number" then return nil end
    return up and true or false,delta,type(pct)=="number" and pct or nil
end
-- "Scored by ... (spec)" for the compare panel, nil without Polestar's scoring
function C.polestarScoredBy()
    local G=polestarGear()
    if not (G and type(G.ScoredFor)=="function") then return nil end
    local ok,t=pcall(G.ScoredFor,false)
    return ok and type(t)=="string" and t or nil
end
function C.gearPointsText(delta,pct)
    local G=polestarGear()
    if G and type(G.PointsText)=="function" then
        local ok,t=pcall(G.PointsText,delta,pct)
        if ok and type(t)=="string" then return t end
    end
    return string.format("%+.1f",delta)
end
local CASTER_CLASSES={PRIEST=true,MAGE=true,WARLOCK=true}
local PHYS_CLASSES={WARRIOR=true,ROGUE=true}
local function fallbackScore(o)
    if not (o and o.link) then return nil,false end
    local stats=(C_Item and C_Item.GetItemStats) or GetItemStats
    if not stats then return nil,false end
    local ok,t=pcall(stats,o.link)
    if not ok or type(t)~="table" then return nil,false end
    local okClass,_,classFile
    if UnitClass then okClass,_,classFile=pcall(UnitClass,"player") end
    if not okClass then classFile=nil end
    local caster=CASTER_CLASSES[classFile]
    local phys=PHYS_CLASSES[classFile]
    local isHunter=classFile=="HUNTER"
    local w={
        ITEM_MOD_STAMINA_SHORT=caster and 0.9 or 1.0,
        ITEM_MOD_INTELLECT_SHORT=caster and 1.1 or isHunter and 0.5 or phys and 0.05 or 1.0,
        ITEM_MOD_SPIRIT_SHORT=caster and 0.9 or phys and 0.05 or 0.7,
        ITEM_MOD_STRENGTH_SHORT=caster and 0.05 or isHunter and 0.3 or 1.2,
        ITEM_MOD_AGILITY_SHORT=caster and 0.05 or (isHunter or phys) and 1.2 or 0.9,
        ITEM_MOD_SPELL_POWER_SHORT=caster and 1.5 or phys and 0 or 1.1,
        ITEM_MOD_SPELL_DAMAGE_DONE_SHORT=caster and 1.5 or phys and 0 or 1.1,
        ITEM_MOD_SPELL_HEALING_DONE_SHORT=caster and 1.4 or phys and 0 or 1.1,
        ITEM_MOD_MANA_REGENERATION_SHORT=caster and 1.2 or phys and 0 or 1.0,
        ITEM_MOD_HEALTH_REGEN_SHORT=0.3,
        ITEM_MOD_ATTACK_POWER_SHORT=caster and 0 or 0.5,
        ITEM_MOD_RANGED_ATTACK_POWER_SHORT=isHunter and 0.5 or 0.1,
        ITEM_MOD_FERAL_ATTACK_POWER_SHORT=classFile=="DRUID" and 0.5 or 0,
        ITEM_MOD_CRIT_RATING_SHORT=caster and 1.1 or 1.2,
        ITEM_MOD_SPELL_CRIT_RATING_SHORT=caster and 1.2 or phys and 0 or 1.0,
        ITEM_MOD_HIT_RATING_SHORT=caster and 1.2 or 1.2,
        ITEM_MOD_SPELL_HIT_RATING_SHORT=caster and 1.3 or phys and 0 or 1.0,
        ITEM_MOD_HASTE_RATING_SHORT=1.1,
        ITEM_MOD_SPELL_HASTE_RATING_SHORT=caster and 1.2 or phys and 0 or 1.0,
        ITEM_MOD_DEFENSE_SKILL_RATING_SHORT=caster and 0.1 or 0.6,
        ITEM_MOD_DODGE_RATING_SHORT=caster and 0.2 or 0.7,
        ITEM_MOD_PARRY_RATING_SHORT=0.7,
        ITEM_MOD_BLOCK_RATING_SHORT=0.6,
        ITEM_MOD_BLOCK_VALUE_SHORT=0.4,
        ITEM_MOD_EXPERTISE_RATING_SHORT=caster and 0 or 1.2,
        RESISTANCE0_NAME=phys and 0.04 or 0.025,
    }
    if o.classID==2 then
        local isWand=o.subclassID==19
        local isRanged=o.subclassID==2 or o.subclassID==3 or o.subclassID==18 or o.subclassID==16
        w.ITEM_MOD_DAMAGE_PER_SECOND_SHORT=(isWand and caster and 1.4)
            or (isRanged and isHunter and 2.2)
            or (caster and 0.02)
            or (isRanged and 0.3)
            or 2.0
    end
    local total,hasStat=0,false
    for k,val in pairs(t) do
        local n=num(val) or 0
        if n~=0 then
            hasStat=true
            local wt=w[k]
            if wt==nil then wt=k:match("^RESISTANCE%d") and 0.03 or 0.5 end
            total=total+n*wt
        end
    end
    return total,hasStat
end
local function baselineFor(o,slot,cur)
    if not cur then
        -- an off-hand while holding a 2H weapon isn't filling an "empty" slot
        if slot==17 then
            local mh=equipped(16)
            if mh and mh.equipLoc=="INVTYPE_2HWEAPON" then return mh,nil end
        end
        return nil,nil
    end
    if o.equipLoc=="INVTYPE_2HWEAPON" and slot==16 then
        return cur,equipped(17)
    end
    return cur,nil
end
local function better(o,cur,slot)
    local up=C.gearScore(o.link)
    if up~=nil then return up end
    local base,extra=baselineFor(o,slot,cur)
    if not base then return true end
    local newScore,newHas=fallbackScore(o)
    local baseScore,baseHas=fallbackScore(base)
    if not (newScore and baseScore) then return false end
    if extra then
        local exScore,exHas=fallbackScore(extra)
        if not exScore then return false end
        baseScore=baseScore+exScore
        baseHas=baseHas or exHas
    end
    if not (newHas or baseHas) then return false end
    return newScore>baseScore+0.1
end
local SLOTNAME={}
for _,s in ipairs(SLOTS) do SLOTNAME[s[1]]=s[2] end
local function canDualWield()
    return (IsDualWielding and IsDualWielding())
        or (IsPlayerSpell and IsPlayerSpell(674))
        or (IsSpellKnown and IsSpellKnown(674))
        or false
end
function C.inspectBagUpgrade(bag,slot)
    local api=C_Container
    local info=api and api.GetContainerItemInfo and api.GetContainerItemInfo(bag,slot)
    if type(info)~="table" or not info.hyperlink or info.isLocked then return nil end
    local o=itemInfo(info.hyperlink)
    local fits=o and FITS[o.equipLoc or ""]
    if not fits or fits[1]==4 or fits[1]==19 then return nil end
    local heavy=heaviestArmour()
    local can=C.bagItemUsable(bag,slot)
    if can==nil then
        can=o.minLevel<=(UnitLevel("player") or 1)
            and not (o.classID==4 and (o.subclassID or 0)>heavy and o.subclassID<=4 and heavy>0)
    end
    if not can then return nil end
    local slots=(o.equipLoc=="INVTYPE_WEAPON" and not canDualWield()) and {16} or fits
    local bestSlot,bestCur,bestScore
    for _,s in ipairs(slots) do
        local cur=equipped(s)
        local base=baselineFor(o,s,cur)
        if not base then bestSlot,bestCur=s,nil; break end
        local sc=fallbackScore(base) or base.ilvl or 0
        if not bestScore or sc<bestScore then bestSlot,bestCur,bestScore=s,base,sc end
    end
    if not (bestSlot and better(o,bestCur,bestSlot)) then return nil end
    upCache=nil
    return {
        bag=bag,slot=slot,targetSlot=bestSlot,slotName=SLOTNAME[bestSlot] or "Gear",
        itemID=info.itemID,link=o.link,name=o.name,quality=o.quality,icon=o.icon,ilvl=o.ilvl,
        curLink=bestCur and bestCur.link or nil,curIlvl=bestCur and bestCur.ilvl or 0,
    }
end
function C.gearUpgrades()
    local now=GetTime()
    if upCache and now-(upTime or 0)<2 then return upCache end
    local out={}
    for slot,list in pairs(bagCandidates()) do
        local cur=equipped(slot)
        for _,o in ipairs(list) do
            if o.usable and better(o,cur,slot) then out[o.bag..":"..o.slot]=true end
        end
    end
    upCache,upTime=out,now
    return out
end

---------------------------------------------------------------------------
-- Stats, reputation, skills
---------------------------------------------------------------------------
local function pct(v) v=num(v); return v and string.format("%.2f%%",v) or "-" end
local function int(v) v=num(v); return v and tostring(math.floor(v+.5)) or "-" end
local function stats()
    local rows={}
    local function add(name,value) rows[#rows+1]={name=name,value=value} end
    local function head(name) rows[#rows+1]={name=name,head=true} end
    head("Attributes")
    for i,name in ipairs({"Strength","Agility","Stamina","Intellect","Spirit"}) do
        local _,eff=try(UnitStat,"player",i); add(name,int(eff))
    end
    if GetUnitSpeed then
        local _,run=try(GetUnitSpeed,"player")
        if num(run) and run>0 then add("Movement speed",string.format("%d%%",run/7*100+.5)) end
    end
    head("Defence")
    add("Health",int(UnitHealthMax("player")))
    local _,armor=try(UnitArmor,"player"); add("Armor",int(armor))
    if GetDodgeChance then add("Dodge",pct(try(GetDodgeChance))) end
    if GetParryChance then add("Parry",pct(try(GetParryChance))) end
    if GetBlockChance then add("Block",pct(try(GetBlockChance))) end
    head("Melee and ranged")
    local base,pos,neg=try(UnitAttackPower,"player"); add("Attack power",int((num(base) or 0)+(num(pos) or 0)+(num(neg) or 0)))
    local rb,rp,rn=try(UnitRangedAttackPower,"player"); add("Ranged attack power",int((num(rb) or 0)+(num(rp) or 0)+(num(rn) or 0)))
    if GetCritChance then add("Crit",pct(try(GetCritChance))) end
    if GetRangedCritChance then add("Ranged crit",pct(try(GetRangedCritChance))) end
    if GetHitModifier then add("Hit",pct(try(GetHitModifier))) end
    head("Spells")
    local pm=UnitPowerMax("player",0); if num(pm) and pm>0 then add("Mana",int(pm)) end
    if GetSpellBonusDamage then
        local best=0
        for school=2,7 do best=math.max(best,num(try(GetSpellBonusDamage,school)) or 0) end
        add("Spell power",int(best))
    end
    if GetSpellBonusHealing then add("Healing",int(try(GetSpellBonusHealing))) end
    if GetSpellCritChance then add("Spell crit",pct(try(GetSpellCritChance,2))) end
    if GetManaRegen then
        local _,casting=try(GetManaRegen)
        local base=try(GetManaRegen)
        add("Mana regen (5 s)",num(base) and string.format("%d / %d casting",(base or 0)*5,(num(casting) or 0)*5) or "-")
    end
    head("Resistances")
    for i,name in ipairs({"Fire","Nature","Frost","Shadow","Arcane"}) do
        local _,total=try(UnitResistance,"player",i+1); add(name,int(total))
    end
    return rows
end
local STANDING={"Hated","Hostile","Unfriendly","Neutral","Friendly","Honored","Revered","Exalted"}
local STANDCOLOR={{.8,.13,.13},{.8,.25,0},{.75,.27,0},{.9,.7,0},{0,.6,.1},{0,.6,.1},{0,.6,.1},{0,.6,.1}}
local function reputations()
    local rows={}
    local R=C_Reputation
    if R and R.GetNumFactions and R.GetFactionDataByIndex then
        for i=1,(try(R.GetNumFactions) or 0) do
            local d=try(R.GetFactionDataByIndex,i)
            if d and d.name then
                if d.isHeader and not d.isHeaderWithRep then rows[#rows+1]={name=txt(d.name),head=true}
                else
                    local lo,hi,v=num(d.currentReactionThreshold) or 0,num(d.nextReactionThreshold) or 1,num(d.currentStanding) or 0
                    local st=num(d.reaction) or 4
                    rows[#rows+1]={name=txt(d.name),value=(STANDING[st] or "")..string.format("  %d / %d",v-lo,math.max(0,hi-lo)),
                        bar=(hi>lo) and (v-lo)/(hi-lo) or 1,color=STANDCOLOR[st]}
                end
            end
        end
        if #rows>0 then return rows end
    end
    local n=try(GetNumFactions) or 0
    for i=1,n do
        local name,_,standing,low,high,value,_,_,isHeader,_,hasRep=try(GetFactionInfo,i)
        if name then
            if isHeader and not hasRep then rows[#rows+1]={name=txt(name),head=true}
            else
                local lo,hi,v=num(low) or 0,num(high) or 1,num(value) or 0
                rows[#rows+1]={name=txt(name),value=(STANDING[standing] or "")..string.format("  %d / %d",v-lo,hi-lo),
                    bar=(hi>lo) and (v-lo)/(hi-lo) or 1,color=STANDCOLOR[standing]}
            end
        end
    end
    return rows
end
-- The skill list: the old globals, or this client's C_SkillInfo (a table
-- per line, or the old list of values).
local function skillLine(i)
    local S=C_SkillInfo
    local get=(S and S.GetSkillLineInfo) or GetSkillLineInfo
    local r={try(get,i)}
    if type(r[1])=="table" then
        local t=r[1]
        return t.skillName or t.name,t.isHeader,t.isExpanded,t.skillRank or t.rank or t.currentRank,nil,nil,t.skillMaxRank or t.maxRank or t.max
    end
    return unpack(r,1,7)
end
-- How high a skill can go for now (nil: not in the list as it's open now).
function C.skillCap(name)
    local S=C_SkillInfo
    local count=(S and S.GetNumSkillLines) or GetNumSkillLines
    for i=1,count and C.number(try(count)) or 0 do
        local n,isHeader,_,_,_,_,max=skillLine(i)
        if n and not isHeader and C.text(n)==name then return C.number(max) end
    end
end
-- The armour / weapon types you know, from your skill list (the same
-- list the game's Skills window shows: Cloth, Leather, Staves, Maces...).
local TYPESKILL={cloth=1,leather=1,mail=1,plate=1,shield=1,
    axes=2,["two-handed axes"]=2,maces=2,["two-handed maces"]=2,swords=2,["two-handed swords"]=2,
    daggers=2,staves=2,polearms=2,bows=2,guns=2,crossbows=2,thrown=2,wands=2,["fist weapons"]=2}
local skillSet,skillAt
local function knownSkillSet()
    if skillSet and skillAt and GetTime()-skillAt<5 then return skillSet end
    local S=C_SkillInfo
    local expand=(S and S.ExpandSkillHeader) or ExpandSkillHeader
    local count=(S and S.GetNumSkillLines) or GetNumSkillLines
    if not count then return nil end
    if expand and not combat() then
        for pass=1,20 do
            local opened=false
            for i=1,(try(count) or 0) do
                local name,isHeader,isExpanded=skillLine(i)
                if name and isHeader and not isExpanded then try(expand,i); opened=true; break end
            end
            if not opened then break end
        end
    end
    local set,has={},{}
    for i=1,(try(count) or 0) do
        local name,isHeader=skillLine(i)
        name=name and txt(name):lower()
        if name and not isHeader then
            set[name]=true
            if TYPESKILL[name] then has[TYPESKILL[name]]=true end
        end
    end
    set._has=has
    skillSet,skillAt=set,GetTime()
    return set
end
local function typeSkillName(sub)
    local t=C.text(sub):lower():gsub("^one%-handed%s+","")
    if t=="shields" then t="shield" end
    return t
end
-- true / false when the skill list says, nil when it can't tell
function C.knowsItemType(classID,subclassID,sub)
    if classID~=2 and classID~=4 then return true end
    if not sub or sub=="" then return nil end
    local name=typeSkillName(sub)
    local group=TYPESKILL[name]
    if not group then return true end
    local ok,set=pcall(knownSkillSet)
    if not ok or not set or not set._has[group] then return nil end
    return set[name]==true
end
-- /thorcompanion bagcheck: every check, for each piece of gear in your bags
function C.bagCheck()
    ThorCompanionAccountDB=ThorCompanionAccountDB or {}
    local log={"bagcheck "..date("%Y-%m-%d %H:%M:%S").." level "..tostring(UnitLevel("player"))}
    ThorCompanionAccountDB.log=log
    local ok,set=pcall(knownSkillSet)
    local names={}
    if ok and set then for k in pairs(set) do if k~="_has" then names[#names+1]=k end end end
    table.sort(names)
    log[#log+1]="skills: "..table.concat(names,", ")
    local F=_G.ForeverLevelingBiS_API
    local spec="-"
    if type(F)=="table" and type(F.GetSpec)=="function" then local ok,sp,setup=pcall(F.GetSpec); spec=tostring(ok and sp).."/"..tostring(ok and setup) end
    log[#log+1]="flb: "..(type(F)=="table" and ("version "..tostring(F.version).." gain-min "..tostring(F.UPGRADE_GAIN).." spec "..spec) or "not loaded")
        .." | polestar: "..tostring(type(_G.Polestar)=="table")
    for bag=0,4 do
        for slot=1,(C_Container.GetContainerNumSlots(bag) or 0) do
            local info=C_Container.GetContainerItemInfo(bag,slot)
            if info and info.itemID then
                local _,_,subName,equip,_,classID,subclassID=C_Item.GetItemInfoInstant(info.itemID)
                if classID==2 or classID==4 then
                    local P_=profIds(); local id=P_[classID] and P_[classID][subclassID]
                    local line=("%s | %s c%s/%s | skill=%s | spell %s known=%s/%s"):format(
                        tostring(info.hyperlink),tostring(subName),tostring(classID),tostring(subclassID),
                        tostring(C.knowsItemType(classID,subclassID,subName)),tostring(id),
                        tostring(id and IsPlayerSpell and IsPlayerSpell(id)),tostring(id and IsSpellKnown and IsSpellKnown(id)))
                    local lines=tipLines(bag,slot) or {}
                    local red={}
                    for _,l in ipairs(lines) do
                        if isRed(l.c) then red[#red+1]=l.text end
                    end
                    local u,t=C.bagItemUsable(bag,slot,subName)
                    -- Forever Leveling BiS / Polestar answers
                    local F=_G.ForeverLevelingBiS_API
                    local fg="none"
                    if type(F)=="table" and type(F.GetGain)=="function" then
                        local okG,g,loading=pcall(F.GetGain,info.hyperlink,nil,{carried=true})
                        fg=okG and (tostring(g)..(loading and " loading" or "")) or ("error "..tostring(g))
                    end
                    local up,d=C.gearScore(info.hyperlink)
                    log[#log+1]=line.." | red: "..table.concat(red," / ").." | result usable="..tostring(u).." typeRed="..tostring(t)
                        .." | flb gain="..fg.." | score up="..tostring(up).." delta="..tostring(d)
                end
            end
        end
    end
    print("|cff66ccffThorCompanion|r: bag check saved to the log: /reload, then send the file")
end
local function skills()
    local rows={}
    local S=C_SkillInfo
    local expand=(S and S.ExpandSkillHeader) or ExpandSkillHeader
    local count=(S and S.GetNumSkillLines) or GetNumSkillLines
    -- every collapsed group opened, one at a time (indexes move as they open)
    if expand and not combat() then
        try(expand,0)
        for pass=1,20 do
            local opened=false
            for i=1,(try(count) or 0) do
                local name,isHeader,isExpanded=skillLine(i)
                if name and isHeader and not isExpanded then try(expand,i); opened=true; break end
            end
            if not opened then break end
        end
    end
    local n=try(count) or 0
    local seen,skipping={},false
    for i=1,n do
        local name,isHeader,_,rank,_,_,max=skillLine(i)
        name=name and txt(name)
        if name then
            -- (the class's talent trees are listed as skills: left out)
            if isHeader then skipping=name:lower():find("class",1,true)~=nil end
            if skipping then
            elseif isHeader then rows[#rows+1]={name=name,head=true}
            elseif seen[name] then
            else
                seen[name]=true
                local r,m=num(rank) or 0,num(max) or 0
                rows[#rows+1]={name=txt(name),value=m>0 and string.format("%d / %d",r,m) or tostring(r),bar=m>0 and r/m or nil,color={.27,.53,.8}}
            end
        end
    end
    if #rows==0 and GetProfessions and GetProfessionInfo then
        local list={try(GetProfessions)}
        if next(list) then rows[#rows+1]={name="Professions",head=true} end
        for _,index in pairs(list) do
            local name,icon,rank,max=try(GetProfessionInfo,index)
            if name then
                local r,m=num(rank) or 0,num(max) or 0
                rows[#rows+1]={name=txt(name),icon=icon,value=m>0 and string.format("%d / %d",r,m) or tostring(r),bar=m>0 and r/m or nil,color={.27,.53,.8}}
            end
        end
    end
    if #rows==0 then rows[1]={name="This client gives no skill list to addons.",value=""} end
    if n==0 then rows[#rows+1]={name="(skill list: 0 lines)",value=""} end
    return rows
end

---------------------------------------------------------------------------
-- UI
---------------------------------------------------------------------------
local function notice(msg) char.msg=msg; char.msgUntil=GetTime()+4 end

local rowCount=0
local function rowFrame(parent,w)
    rowCount=rowCount+1
    -- secure, so a picked bag item is equipped by the game's /equipslot
    -- (equipping from addon code is blocked)
    local r=CreateFrame("Button","ThorCompanionCharRow"..rowCount,parent,"SecureActionButtonTemplate")
    r:RegisterForClicks("AnyUp")
    r:SetAttribute("useOnKeyDown",false)
    r:SetSize(w,ROW-2)
    r.bg=C.fill(r,.08,.1,.12,1)
    r.icon=r:CreateTexture(nil,"ARTWORK"); r.icon:SetSize(24,24); r.icon:SetPoint("LEFT",3,0)
    r.icon:SetTexCoord(.08,.92,.08,.92)
    r.name=C.label(r,14); r.name:SetPoint("LEFT",32,0); r.name:SetWidth(w-110); r.name:SetWordWrap(false)
    r.value=C.label(r,14,{.75,.8,.84}); r.value:SetPoint("RIGHT",-6,0); r.value:SetJustifyH("RIGHT")
    r.bar=r:CreateTexture(nil,"BORDER"); r.bar:SetPoint("BOTTOMLEFT",0,0); r.bar:SetHeight(3)
    r.up=C.label(r,15,{.2,1,.3}); r.up:SetPoint("RIGHT",r.value,"LEFT",-6,0)
    return r
end

---------------------------------------------------------------------------
-- Wide screen: your character beside the gear, all stats on one page, and
-- reputation and skills beside each other
---------------------------------------------------------------------------
local LROW,LROWS=27,13
-- a list of plain rows; longer ones scroll with a drag or the wheel
local function sideList(frame,x,w)
    local l={offset=0,items={},rows={}}
    local f=CreateFrame("Frame",nil,frame)
    f:SetPoint("TOPLEFT",x,-38); f:SetSize(w,LROW*LROWS)
    l.f=f
    for i=1,LROWS do
        local b=CreateFrame("Frame",nil,f); b:SetSize(w-8,LROW-2); b:SetPoint("TOPLEFT",0,-(i-1)*LROW)
        local o={f=b,bg=C.fill(b,.08,.1,.12,1)}
        o.name=C.label(b,14); o.name:SetPoint("LEFT",8,0); o.name:SetWidth(w-150); o.name:SetJustifyH("LEFT")
        if o.name.SetWordWrap then o.name:SetWordWrap(false) end
        o.value=C.label(b,14,{.75,.8,.84}); o.value:SetPoint("RIGHT",-6,0); o.value:SetJustifyH("RIGHT")
        o.bar=b:CreateTexture(nil,"BORDER"); o.bar:SetPoint("BOTTOMLEFT"); o.bar:SetHeight(3)
        l.rows[i]=o
    end
    l.thumb=f:CreateTexture(nil,"ARTWORK"); C.chrome(l.thumb,"thumb"); l.thumb:SetWidth(4)
    function l:draw()
        local most=math.max(0,#self.items-LROWS)
        self.offset=math.max(0,math.min(most,self.offset))
        for i,o in ipairs(self.rows) do
            local it=self.items[self.offset+i]
            o.f:SetShown(it~=nil)
            if it then
                o.name:SetText(it.name or ""); o.value:SetText(it.value or "")
                if it.head then o.name:SetTextColor(1,.82,0); o.bg:SetColorTexture(.04,.05,.06,1)
                else o.name:SetTextColor(.89,.93,.96); o.bg:SetColorTexture(.08,.1,.12,1) end
                o.bar:SetShown(it.bar~=nil)
                if it.bar then
                    local c=it.color or {.3,.6,.9}
                    o.bar:SetColorTexture(c[1],c[2],c[3],.9)
                    o.bar:SetWidth(math.max(1,(w-8)*math.max(0,math.min(1,it.bar))))
                end
            end
        end
        self.thumb:SetShown(most>0)
        if most>0 then
            local h=LROW*LROWS
            local th=math.max(24,h*LROWS/#self.items)
            self.thumb:SetHeight(th); self.thumb:ClearAllPoints()
            self.thumb:SetPoint("TOPRIGHT",0,-(h-th)*self.offset/most)
        end
    end
    function l:show(items) self.items=items; self:draw(); f:Show() end
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel",function(_,d) l.offset=l.offset-d*2; l:draw() end)
    f:EnableMouse(true)
    local function y() local _,v=GetCursorPosition() return v/(f:GetEffectiveScale() or 1) end
    local from,start
    f:SetScript("OnMouseDown",function() from,start=y(),l.offset end)
    f:SetScript("OnMouseUp",function() from=nil end)
    f:SetScript("OnHide",function() from=nil end)
    f:SetScript("OnUpdate",function()
        if not from then return end
        if not IsMouseButtonDown("LeftButton") then from=nil return end
        local want=math.max(0,math.min(math.max(0,#l.items-LROWS),start+math.floor((y()-from)/LROW+.5)))
        if want~=l.offset then l.offset=want; l:draw() end
    end)
    f:Hide()
    return l
end
-- the groups of the stats list, as many whole ones in a column as fit
local function statColumns(rows)
    local groups={}
    for _,it in ipairs(rows) do
        if it.head or #groups==0 then groups[#groups+1]={} end
        table.insert(groups[#groups],it)
    end
    local cols,c={{},{},{}},1
    for _,g in ipairs(groups) do
        if c<3 and #cols[c]>0 and #cols[c]+#g>LROWS then c=c+1 end
        for _,it in ipairs(g) do table.insert(cols[c],it) end
    end
    return cols
end
-- your character as it looks now; drag to turn it. While you pick an item
-- for a slot it wears the one you tapped.
local function buildModel(frame,x,w)
    local box=CreateFrame("Frame",nil,frame)
    box:SetPoint("TOPLEFT",x,0); box:SetSize(w,C.PAGE_H)
    C.fill(box,.045,.055,.07)
    local o={box=box}
    local ok,m=pcall(CreateFrame,"DressUpModel",nil,box)
    if not ok or not m then ok,m=pcall(CreateFrame,"PlayerModel",nil,box) end
    o.line=C.label(box,14,{.8,.86,.9}); o.line:SetPoint("BOTTOM",0,8); o.line:SetWidth(w-12); o.line:SetJustifyH("CENTER")
    if not ok or not m then return o end
    o.model=m
    m:SetPoint("TOPLEFT",2,-2); m:SetPoint("BOTTOMRIGHT",-2,30)
    local facing=0
    function o:wear(link)
        if link==self.worn then return end
        self.worn=link
        if m.Dress then pcall(m.Dress,m) end
        if link and m.TryOn then pcall(m.TryOn,m,link) end
    end
    local function fresh()
        if not m:IsVisible() then return end
        pcall(m.SetUnit,m,"player"); pcall(m.SetFacing,m,facing)
        local link=o.worn; o.worn=nil; o:wear(link)
    end
    m:SetScript("OnShow",fresh)
    for _,e in ipairs({"PLAYER_EQUIPMENT_CHANGED","UNIT_MODEL_CHANGED"}) do pcall(m.RegisterEvent,m,e) end
    m:SetScript("OnEvent",function(_,event,unit)
        if event=="UNIT_MODEL_CHANGED" and not (C.readable(unit) and unit=="player") then return end
        fresh()
    end)
    m:EnableMouse(true)
    local last
    m:SetScript("OnMouseDown",function() last=GetCursorPosition() end)
    m:SetScript("OnMouseUp",function() last=nil end)
    m:SetScript("OnHide",function() last=nil end)
    m:SetScript("OnUpdate",function()
        if not last then return end
        if not IsMouseButtonDown("LeftButton") then last=nil return end
        local now=GetCursorPosition()
        facing=facing+(now-last)*.012; last=now
        pcall(m.SetFacing,m,facing)
    end)
    return o
end
function char:buildWide(frame,wide)
    self.wide=true
    local all=576+wide
    local third=math.floor((all-20)/3)
    self.statLists={}
    for i=1,3 do self.statLists[i]=sideList(frame,(i-1)*(third+10),third) end
    local half=math.floor((all-10)/2)
    self.repList,self.skillList=sideList(frame,0,half),sideList(frame,half+10,half)
    self.figure=buildModel(frame,584,wide-8)
end
-- true: the page is shown this way, and the rows of ten aren't needed
function char:refreshWide()
    local gear=self.view=="gear"
    self.figure.box:SetShown(gear)
    local st=self.view=="stats"
    for _,l in ipairs(self.statLists) do l.f:SetShown(st) end
    self.repList.f:SetShown(self.view=="rep"); self.skillList.f:SetShown(self.view=="rep")
    if gear then
        local _,ilvl=try(GetAverageItemLevel)
        ilvl=num(ilvl)
        self.figure.line:SetText(txt(UnitName("player")).."  ·  level "..(num(UnitLevel("player")) or "?").." "..txt(UnitClass("player"))
            ..(ilvl and ilvl>0 and ("  ·  ilvl "..math.floor(ilvl+.5)) or ""))
        return false
    end
    if st then
        for i,c in ipairs(statColumns(stats())) do self.statLists[i]:show(c) end
    else
        self.repList:show(reputations()); self.skillList:show(skills())
    end
    if not combat() then for _,row in ipairs(self.rows) do row:Hide() end end
    self.upBtn:Hide(); self.downBtn:Hide(); self.back:Hide(); self.info:Hide()
    self.status:SetText("")
    return true
end

function char:build(frame)
    if C.windowButtons then C.windowButtons(frame) end
    self.tabs={}
    local wide=C.pageExtra()
    local names={{"gear","Gear"},{"stats","Stats"},{"rep","Reputation"},{"skills","Skills"}}
    if wide>0 then names={{"gear","Gear"},{"stats","Stats"},{"rep","Reputation and skills"}} end
    for i,v in ipairs(names) do
        local b,bg,l=C.button(frame,v[2],wide>0 and 186 or 139,30,function()
            self.view=v[1]; self.offset=0; self.pick=nil; C.refresh()
        end)
        b:SetPoint("TOPLEFT",(i-1)*(wide>0 and 192 or 145),0)
        l:SetFont(STANDARD_TEXT_FONT,15,"")
        self.tabs[v[1]]={bg=bg}
    end
    -- two columns of rows (gear) or one list (the rest)
    self.rows={}
    local colW=283
    for i=1,20 do
        local col=(i-1)>=10 and 1 or 0
        local r=rowFrame(frame,colW)
        r:SetPoint("TOPLEFT",col*(colW+10),-38-((i-1)%10)*ROW)
        local index=i
        r:HookScript("OnClick",function() self:tapRow(index) end)
        self.rows[i]=r
    end
    -- list paging
    self.upBtn=C.button(frame,"Prev",60,28,function() self.offset=math.max(0,self.offset-(self.per or 18)); C.refresh() end)
    self.upBtn:SetPoint("BOTTOMLEFT",0,0)
    self.downBtn=C.button(frame,"Next",60,28,function() self.offset=self.offset+(self.per or 18); C.refresh() end)
    self.downBtn:SetPoint("BOTTOMLEFT",66,0)
    -- picking a slot: the right column shows the items (the one tapped,
    -- then what you wear there), scrolled with a drag or the wheel
    local info=CreateFrame("ScrollFrame",nil,frame)
    info:SetPoint("TOPLEFT",colW+10,-38); info:SetSize(colW,10*ROW-2)
    C.fill(info,.06,.075,.09)
    local body=CreateFrame("Frame",nil,info); body:SetSize(colW,10*ROW)
    info:SetScrollChild(body)
    local txt=C.label(body,12,{.85,.88,.9}); txt:SetPoint("TOPLEFT",6,-6); txt:SetWidth(colW-12); txt:SetJustifyH("LEFT")
    if txt.SetWordWrap then txt:SetWordWrap(true) end
    if txt.SetSpacing then txt:SetSpacing(2) end
    local function scrollTo(y)
        local max=math.max(0,(txt:GetStringHeight() or 0)+12-(10*ROW-2))
        info:SetVerticalScroll(math.max(0,math.min(max,y)))
    end
    info:EnableMouseWheel(true)
    info:SetScript("OnMouseWheel",function(_,d) scrollTo(info:GetVerticalScroll()-d*40) end)
    info:EnableMouse(true)
    local dragY,start
    info:SetScript("OnMouseDown",function() local _,y=GetCursorPosition(); dragY=y/(info:GetEffectiveScale() or 1); start=info:GetVerticalScroll() end)
    info:SetScript("OnMouseUp",function() dragY=nil end)
    info:SetScript("OnUpdate",function()
        if not dragY then return end
        if not IsMouseButtonDown("LeftButton") then dragY=nil return end
        local _,y=GetCursorPosition(); y=y/(info:GetEffectiveScale() or 1)
        scrollTo(start+(y-dragY))
    end)
    self.info,self.infoText=info,txt
    self.infoSet=function(text)
        if text~=self.infoShown then
            self.infoShown=text
            txt:SetText(text or "")
            body:SetHeight(math.max(10*ROW,(txt:GetStringHeight() or 0)+12))
            info:SetVerticalScroll(0)
        end
    end
    info:Hide()
    self.back=C.button(frame,"Back to gear",140,28,function() self.pick=nil; self.look=nil; C.refresh() end)
    self.back:SetPoint("BOTTOMRIGHT",frame,"BOTTOMLEFT",576,0)
    self.status=C.label(frame,14,{.75,.8,.84})
    self.status:SetPoint("BOTTOMLEFT",140,8); self.status:SetWidth(280)
    if wide>0 then self:buildWide(frame,wide) end
end

local function sameItem(a,b)
    return a~=nil and b~=nil and a.bag==b.bag and a.slot==b.slot and a.link==b.link
end
local function equipTarget(o)
    local id=o and o.link and o.link:match("item:(%d+)")
    if not id then return nil end
    local suffix=o.link:match("item:%d+:[^:]*:[^:]*:[^:]*:[^:]*:[^:]*:([^:]+)")
    return (suffix and suffix~="" and suffix~="0" and o.name) or ("item:"..id)
end

function char:tapRow(i)
    local item=self.items and self.items[i]
    if not item then return end
    if self.view~="gear" then return end
    if not self.pick then
        if item.slot then self.pick=item.slot; self.look=nil; self.offset=0; C.refresh() end
        return
    end
    -- picking: the first tap shows the item; the second is the row's own
    -- secure /equipslot (set on the row shown), which did the equipping
    if item.equipFrom then
        if not sameItem(self.look,item.equipFrom) then
            self.look=item.equipFrom
            C.refresh()
            return
        end
        if combat() then return notice("Leave combat to change gear.") end
        notice("Equipping "..item.equipFrom.name)
        self.pick=nil; self.look=nil
        C.refresh()
    end
end

function char:gearItems()
    local cands=bagCandidates()
    local items={}
    if self.pick then
        -- the bag items that fit the picked slot
        local cur=equipped(self.pick)
        for _,o in ipairs(cands[self.pick] or {}) do
            if o.usable then items[#items+1]={icon=o.icon,name=o.name,quality=o.quality,
                value="ilvl "..o.ilvl,
                up=better(o,cur) and "+" or nil,equipFrom=o} end
        end
        if #items==0 then items[1]={name="No bag items you can use fit this slot.",value=""} end
        return items
    end
    for _,s in ipairs(SLOTS) do
        local o=equipped(s[1])
        local found
        for _,c in ipairs(cands[s[1]] or {}) do
            if c.usable and better(c,o) then found=c break end
        end
        local value=o and ("ilvl "..o.ilvl) or ""
        if o and o.durability and o.durability<1 then value=string.format("%d%%  ",o.durability*100)..value end
        items[#items+1]={slot=s[1],icon=o and o.icon or nil,name=o and o.name or (s[2].." (empty)"),
            quality=o and o.quality or nil,empty=not o,value=value,up=found and "+" or nil,
            low=o and o.durability and o.durability<.25}
    end
    return items
end

function char:refresh()
    for id,t in pairs(self.tabs) do
        local on=self.view==id
        t.bg:SetColorTexture(on and .23 or .105,on and .29 or .13,on and .33 or .16,1)
    end
    if self.wide and self:refreshWide() then return end
    local gear=self.view=="gear"
    local items
    if gear then items=self:gearItems()
    elseif self.view=="stats" then items=stats()
    elseif self.view=="rep" then items=reputations()
    else items=skills() end
    -- gear: two columns of ten; lists: two columns, paged
    local per=gear and (self.pick and 10 or 20) or 18
    self.per=per
    if not gear or self.pick then
        self.offset=math.max(0,math.min(self.offset,math.max(0,#items-per)))
    else self.offset=0 end
    if not gear then
        local laid={}
        for _,it in ipairs(items) do
            -- (a column is ten rows: a heading on its last row moves down)
            local at=#laid%18
            if it.head and (at==9 or at==17) then laid[#laid+1]={name=""} end
            laid[#laid+1]=it
        end
        items=laid
        self.offset=math.max(0,math.min(self.offset,math.max(0,#items-per)))
    end
    self.items={}
    for i,r in ipairs(self.rows) do
        local it=(not gear or self.pick) and (i<=per and items[self.offset+i]) or (gear and items[i])
        if i>per then it=nil end
        self.items[i]=it
        if not combat() then
            local o=it and it.equipFrom
            local target=self.pick and sameItem(o,self.look) and equipTarget(o) or nil
            r:SetAttribute("type",target and "macro" or nil)
            r:SetAttribute("macrotext",target and ("/equipslot "..self.pick.." "..target) or nil)
        end
        if it then
            r:Show()
            r.icon:SetTexture(it.icon)
            r.icon:SetShown(it.icon~=nil)
            r.name:ClearAllPoints()
            r.name:SetPoint("LEFT",it.icon and 32 or 8,0)
            r.name:SetText(it.name or "")
            if it.head then
                r.name:SetTextColor(1,.82,0)
                r.bg:SetColorTexture(.04,.05,.06,1)
            else
                local c=it.quality and qcolor(it.quality) or (it.empty and {.45,.5,.55}) or {.89,.93,.96}
                r.name:SetTextColor(c[1],c[2],c[3])
                r.bg:SetColorTexture(it.low and .25 or .08,it.low and .08 or .1,it.low and .08 or .12,1)
            end
            r.value:SetText(it.value or "")
            r.up:SetText(it.up or "")
            -- (the item tapped while picking: lit, a second tap equips it)
            if it.equipFrom and sameItem(it.equipFrom,self.look) then r.bg:SetColorTexture(.13,.27,.35,1) end
            if it.bar then
                local c=it.color or {.3,.6,.9}
                r.bar:SetColorTexture(c[1],c[2],c[3],.9)
                r.bar:SetWidth(math.max(1,(r:GetWidth())*math.max(0,math.min(1,it.bar))))
                r.bar:Show()
            else r.bar:Hide() end
        else r:Hide() end
    end
    local paged=not gear or self.pick
    self.upBtn:SetShown(paged and self.offset>0)
    self.downBtn:SetShown(paged and self.offset+per<#items)
    self.back:SetShown(gear and self.pick~=nil)
    -- the item details while picking
    local picking=gear and self.pick~=nil
    self.info:SetShown(picking)
    if picking then
        local parts={}
        -- (the tapped item still in the list: it may have gone)
        local look
        for _,it in ipairs(items) do if it.equipFrom and sameItem(it.equipFrom,self.look) then look=it.equipFrom end end
        self.look=look
        if look then
            local wornLink=GetInventoryItemLink("player",self.pick)
            local cmp=wornLink and C.compareLines and C.compareLines(look.link,wornLink,12)
            parts[#parts+1]="|cff8fd18fSelected|r  (tap again to equip)\n"..(cmp and (cmp.."\n\n") or "")..itemText(look,tipLines(look.bag,look.slot))
        end
        local cur=equipped(self.pick)
        if cur then
            parts[#parts+1]="|cffd9b55aWearing|r\n"..itemText(cur,scanLines("SetInventoryItem","player",self.pick))
        else
            parts[#parts+1]="|cffd9b55aWearing|r\nNothing in this slot."
        end
        self.infoSet(table.concat(parts,"\n\n"))
    end
    if self.wide and self.figure.wear then self.figure:wear(picking and self.look and self.look.link or nil) end
    local msg=(self.msg and GetTime()<(self.msgUntil or 0)) and self.msg or nil
    if gear and self.pick and not msg then
        for _,s in ipairs(SLOTS) do if s[1]==self.pick then msg=(self.look and "Tap it again to equip" or "Tap an item for "..s[2])..(combat() and " (after combat)" or "") end end
    elseif gear and not msg then
        msg="Tap a slot to swap it.  green + = better item in your bags"
    end
    self.status:SetText(msg or "")
end

C.register("character","Character",char)
