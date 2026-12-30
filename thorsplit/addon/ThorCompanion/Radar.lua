-- Radars: one button each that acts on the next player near you who needs
-- it, and the quest item button.
--   Rez:      rezzes the next dead player (your group, your friendly
--             target), with your class's rez; in a fight only a battle rez.
--   Dispel:   removes a debuff you can remove from the next player who has
--             one, with the right spell for its kind.
--   Quest:    uses the quest item of Polestar's current step, else the
--             sole usable quest item, or opens a picker when ambiguous.
--   BestFood: uses the best usable food in your bags (stat food first
--             when not Well Fed, conjured first on a tie).
--   BestDrink: uses the best usable drink in your bags (conjured first on a tie).
-- Out of a fight our code picks the player (or item) a few times a second
-- and aims a secure button at them. In a fight nothing may be re-aimed from
-- here, so the button's own secure code picks at the press: the first dead
-- group member for a battle rez, your friendly target (else you) for a
-- dispel. Put one on a pad key with /thorcompanion pad set <set> <key>
-- <layer> rez|dispel|quest|bestfood|bestdrink; the key runs "/click ThorRadar_<name>".
local _,C=...
local R={}
C.radar=R

local function combat() return InCombatLockdown and InCombatLockdown() end
local function known(id)
    return (IsPlayerSpell and IsPlayerSpell(id)) or (IsSpellKnown and IsSpellKnown(id)) or false
end
local function spellName(id)
    return (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)) or (GetSpellInfo and GetSpellInfo(id))
end
local function spellIcon(id)
    if not id then return end -- (the game raises an error for no spell)
    return (C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(id)) or (GetSpellTexture and GetSpellTexture(id))
end
local function readable(v) return not (issecretvalue and issecretvalue(v)) end

-- Rank 1 spell IDs; cast by name, which takes your highest rank.
local REZ={PRIEST=2006,PALADIN=7328,SHAMAN=2008,DRUID=50769}
local BATTLEREZ={DRUID=20484}
-- Dispels per class, best first, with the kinds each removes.
local DISPEL={
    PALADIN={{4987,{Magic=1,Poison=1,Disease=1}},{1152,{Poison=1,Disease=1}}},
    PRIEST={{527,{Magic=1}},{552,{Disease=1}},{528,{Disease=1}}},
    DRUID={{2782,{Curse=1}},{2893,{Poison=1}},{8946,{Poison=1}}},
    SHAMAN={{526,{Poison=1}},{2870,{Disease=1}}},
    MAGE={{475,{Curse=1}}},
}
-- Rezzers first: they bring the rest back.
local HEALERS={PRIEST=1,PALADIN=1,SHAMAN=1,DRUID=1}

local function group()
    local out,seen={},{}
    local function add(u)
        if UnitExists(u) and UnitIsPlayer(u) then
            local g=UnitGUID(u)
            if g and not seen[g] then seen[g]=true; out[#out+1]=u end
        end
    end
    add("player")
    if IsInRaid and IsInRaid() then
        for i=1,40 do add("raid"..i) end
    else
        for i=1,4 do add("party"..i) end
    end
    if UnitExists("target") and UnitCanAssist("player","target") then add("target") end
    return out
end
local function inRange(spell,u)
    local r=(C_Spell and C_Spell.IsSpellInRange and C_Spell.IsSpellInRange(spell,u))
    if r==nil and IsSpellInRange then r=IsSpellInRange(spell,u) end
    if r==nil then return UnitIsVisible(u) end
    return r==true or r==1
end

-- A unit just acted on is passed over for a while (a rez waits for its
-- answer; a dispel is on its way).
local recent={}
local function fresh(u,wait)
    local g=UnitGUID(u)
    return not (g and recent[g] and GetTime()-recent[g]<wait)
end

local function pickRez(spell)
    local best,bestScore
    for _,u in ipairs(group()) do
        if u~="player" and UnitIsDeadOrGhost(u) and UnitIsConnected(u)
            and not (UnitHasIncomingResurrection and UnitHasIncomingResurrection(u))
            and fresh(u,60) and inRange(spell,u) then
            local _,class=UnitClass(u)
            local score=(HEALERS[class] and 0 or 2)+(UnitIsGhost(u) and 1 or 0)
            if not bestScore or score<bestScore then best,bestScore=u,score end
        end
    end
    return best
end
local function debuffKinds(u)
    local kinds={}
    for i=1,40 do
        local kind
        if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
            local ok,aura=pcall(C_UnitAuras.GetAuraDataByIndex,u,i,"HARMFUL")
            if not ok or not aura then break end
            kind=aura.dispelName
        elseif UnitDebuff then
            local name,_,_,k=UnitDebuff(u,i)
            if not name then break end
            kind=k
        else break end
        if kind and readable(kind) and kind~="" then kinds[kind]=true end
    end
    return kinds
end
local function pickDispel(spells)
    for _,u in ipairs(group()) do
        if not UnitIsDeadOrGhost(u) and UnitIsConnected(u) and fresh(u,1.5) then
            local kinds=debuffKinds(u)
            for _,s in ipairs(spells) do
                for kind in pairs(s.kinds) do
                    if kinds[kind] and inRange(s.name,u) then return u,s,kind end
                end
            end
        end
    end
end
local function bagCount(id)
    local count=(C_Item and C_Item.GetItemCount and C_Item.GetItemCount(id)) or (GetItemCount and GetItemCount(id)) or 0
    return tonumber(count) or 0
end
local function validQuestItemID(id)
    id=tonumber(id)
    if not id or id==6948 or bagCount(id)<1 then return nil end
    local icon=(C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or nil
    return id,icon
end
local function buttonAttrID(frameName)
    local b=rawget(_G,frameName)
    if type(b)~="table" then return nil end
    local id
    if b.GetAttribute then
        local ok,item=pcall(b.GetAttribute,b,"item")
        id=ok and type(item)=="string" and tonumber(item:match("item:(%d+)")) or (ok and tonumber(item))
    end
    return tonumber(id or b.wantID or b.itemID)
end
local function buttonQuestItem(frameName)
    return validQuestItemID(buttonAttrID(frameName))
end
local cachedGuide,cachedStepIdx,cachedStepItem,stepDirty=nil,nil,nil,true
local function polestarSig()
    local ps=rawget(_G,"Polestar")
    local e=type(ps)=="table" and ps.Engine
    local g,idx=nil,nil
    if type(e)=="table" and e.GetGuide and e.GetStepIndex then
        local okG,gv=pcall(e.GetGuide); if okG then g=gv end
        local okI,iv=pcall(e.GetStepIndex); if okI then idx=iv end
    end
    return (buttonAttrID("PolestarQuestItemButton") or 0)..":"..(buttonAttrID("PolestarStepButton") or 0)..":"..tostring(g)..":"..tostring(idx)
end
local function stepQuestItem()
    local ps=rawget(_G,"Polestar")
    local e=type(ps)=="table" and ps.Engine
    if type(e)~="table" or not (e.GetGuide and e.GetStepIndex and e.GetStepView) then return end
    local okG,g=pcall(e.GetGuide)
    if not okG or not g then cachedGuide,cachedStepIdx,cachedStepItem=nil,nil,nil; return end
    local okI,idx=pcall(e.GetStepIndex)
    if not okI or not idx then cachedGuide,cachedStepIdx,cachedStepItem=g,nil,nil; return end
    if g==cachedGuide and idx==cachedStepIdx and not stepDirty then
        return validQuestItemID(cachedStepItem)
    end
    cachedGuide,cachedStepIdx,stepDirty=g,idx,false
    cachedStepItem=nil
    local raw=g.steps and g.steps[idx]
    local rawGoals=raw and raw.goals
    local okV,view=pcall(e.GetStepView,idx,true,true)
    local goals=(okV and type(view)=="table" and view.goals) or rawGoals or {}
    local starter,openQuests=nil,{}
    for gi,gv in ipairs(goals) do
        if type(gv)=="table" and not gv.folded and gv.status~="done" and gv.status~="na" then
            local rg=rawGoals and rawGoals[gi]
            if gv.t=="use" or gv.t=="accept" then
                local id,icon=validQuestItemID(gv.item or (rg and rg.item))
                if id then
                    if gv.t=="use" then cachedStepItem=id; return id,icon end
                    starter=starter or id
                end
            end
            if gv.quest and gv.t~="accept" then openQuests[#openQuests+1]=gv.quest end
        end
    end
    if starter then cachedStepItem=starter; return validQuestItemID(starter) end
    local log=C_QuestLog
    if log and log.GetLogIndexForQuestID and GetQuestLogSpecialItemInfo then
        for _,questID in ipairs(openQuests) do
            local okL,qidx=pcall(log.GetLogIndexForQuestID,questID)
            local link=okL and qidx and GetQuestLogSpecialItemInfo(qidx)
            local qitem=type(link)=="string" and tonumber(link:match("item:(%d+)"))
            local id,icon=validQuestItemID(qitem)
            if id then cachedStepItem=id; return id,icon end
        end
    end
    local qdb=type(ps)=="table" and ps.QuestDB
    if #openQuests>0 and type(qdb)=="table" and qdb.HandsOver and C_Container and C_Container.GetContainerNumSlots then
        for bag=0,(NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) do
            for slot=1,C_Container.GetContainerNumSlots(bag) do
                local info=C_Container.GetContainerItemInfo(bag,slot)
                local bid=info and C.number(info.itemID)
                local use=bid and ((C_Item and C_Item.GetItemSpell and C_Item.GetItemSpell(bid)) or (GetItemSpell and GetItemSpell(bid)))
                if bid and use then
                    for _,questID in ipairs(openQuests) do
                        local okH,hands=pcall(qdb.HandsOver,questID,bid)
                        if okH and hands then
                            local id,icon=validQuestItemID(bid)
                            if id then cachedStepItem=id; return id,icon end
                        end
                    end
                end
            end
        end
    end
    if e.GetWhileHere then
        local okH,here=pcall(e.GetWhileHere)
        if okH and type(here)=="table" and here.t=="use" then
            local id,icon=validQuestItemID(here.item)
            if id then cachedStepItem=id; return id,icon end
        end
    end
end
-- Polestar's own quest item for the current guide step: from its quest item
-- button, its active guide step goals, or its step action button.
local function polestarItem()
    local id,icon=buttonQuestItem("PolestarQuestItemButton")
    if id then return id,icon end
    id,icon=stepQuestItem()
    if id then return id,icon end
    return buttonQuestItem("PolestarStepButton")
end
local questItems,selectedItem,lastGuideID={},nil,nil
local guideQuestCacheGuide,guideQuestCacheMap=nil,nil
local function activeGuideQuests()
    local ps=rawget(_G,"Polestar")
    local e=type(ps)=="table" and ps.Engine
    if type(e)~="table" or not e.GetGuide then return nil end
    local ok,g=pcall(e.GetGuide)
    if not ok or type(g)~="table" or type(g.steps)~="table" then return nil end
    if g~=guideQuestCacheGuide then
        guideQuestCacheGuide=g
        guideQuestCacheMap={}
        for _,step in ipairs(g.steps) do
            for _,goal in ipairs(type(step)=="table" and step.goals or {}) do
                local q=type(goal)=="table" and tonumber(goal.quest)
                if q then guideQuestCacheMap[q]=true end
            end
        end
    end
    return guideQuestCacheMap
end
local function currentZoneSet()
    local zones={}
    local function addName(n)
        n=C.text(n)
        if n~="" then zones[n:lower()]=true end
    end
    if GetRealZoneText then addName(GetRealZoneText()) end
    if GetZoneText then addName(GetZoneText()) end
    if C_Map and C_Map.GetBestMapForUnit and C_Map.GetMapInfo then
        local okM,mapID=pcall(C_Map.GetBestMapForUnit,"player")
        local okI,info=okM and mapID and pcall(C_Map.GetMapInfo,mapID)
        if okI and type(info)=="table" then addName(info.name) end
    end
    return zones
end
local function soleMatch(items,pred)
    local hit=nil
    for _,item in ipairs(items) do
        if pred(item) then
            if hit then return nil end
            hit=item.id
        end
    end
    return hit
end
local function itemName(id)
    return (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or ("Item "..id)
end

---------------------------------------------------------------------------
-- Best Food & Best Drink
---------------------------------------------------------------------------
local FALLBACK_FOOD="Interface/Icons/INV_Misc_Food_11"
local FALLBACK_DRINK="Interface/Icons/INV_Drink_07"
local FOOD_F,FOOD_D,FOOD_B=1,2,3
local FOOD_KNOWN={
    [117]={FOOD_F,1},[4540]={FOOD_F,1},[2070]={FOOD_F,1},[4536]={FOOD_F,1},[4604]={FOOD_F,1},[787]={FOOD_F,1},
    [4541]={FOOD_F,5},[2287]={FOOD_F,5},[414]={FOOD_F,5},[4537]={FOOD_F,5},[4605]={FOOD_F,5},[4592]={FOOD_F,5},
    [4542]={FOOD_F,15},[3770]={FOOD_F,15},[422]={FOOD_F,15},[4538]={FOOD_F,15},[4606]={FOOD_F,15},[4593]={FOOD_F,15},
    [4544]={FOOD_F,25},[3771]={FOOD_F,25},[1707]={FOOD_F,25},[4539]={FOOD_F,25},[4607]={FOOD_F,25},[4594]={FOOD_F,25},
    [4601]={FOOD_F,35},[4599]={FOOD_F,35},[3927]={FOOD_F,35},[4602]={FOOD_F,35},[4608]={FOOD_F,35},[21552]={FOOD_F,35},
    [8950]={FOOD_F,45},[8952]={FOOD_F,45},[8932]={FOOD_F,45},[8953]={FOOD_F,45},[8948]={FOOD_F,45},[8957]={FOOD_F,45},
    [5349]={FOOD_F,1,true},[1113]={FOOD_F,5,true},[1114]={FOOD_F,15,true},[1487]={FOOD_F,25,true},
    [8075]={FOOD_F,35,true},[8076]={FOOD_F,45,true},[22895]={FOOD_F,55,true},
    [159]={FOOD_D,1},[1179]={FOOD_D,5},[1205]={FOOD_D,15},[1708]={FOOD_D,25},[1645]={FOOD_D,35},[8766]={FOOD_D,45},
    [5350]={FOOD_D,1,true},[2288]={FOOD_D,5,true},[2136]={FOOD_D,15,true},[3772]={FOOD_D,25,true},
    [8077]={FOOD_D,35,true},[8078]={FOOD_D,45,true},[8079]={FOOD_D,55,true},
    [13724]={FOOD_B,45},[19301]={FOOD_B,51},
}
local FOOD_SPELL_IDS={food={433,1248380},drink={430,1249914}}
local FOOD_BUFF_SPELLS={
    [18191]=true,[18192]=true,[18193]=true,[18194]=true,[19705]=true,[19706]=true,
    [19708]=true,[19709]=true,[19710]=true,[19711]=true,[24799]=true,[24870]=true,
    [25661]=true,[25941]=true,
}
local STAT_FOOD_LEVELS=25
local STAT_WORD_DEFS={
    {"str",{"SPELL_STAT1_NAME","ITEM_MOD_STRENGTH_SHORT"},"strength"},
    {"agi",{"SPELL_STAT2_NAME","ITEM_MOD_AGILITY_SHORT"},"agility"},
    {"sta",{"SPELL_STAT3_NAME","ITEM_MOD_STAMINA_SHORT"},"stamina"},
    {"int",{"SPELL_STAT4_NAME","ITEM_MOD_INTELLECT_SHORT"},"intellect"},
    {"spi",{"SPELL_STAT5_NAME","ITEM_MOD_SPIRIT_SHORT"},"spirit"},
    {"ap",{"ITEM_MOD_ATTACK_POWER_SHORT"},"attack power"},
    {"spellDmg",{"ITEM_MOD_SPELL_DAMAGE_DONE_SHORT","ITEM_MOD_SPELL_POWER_SHORT"},"spell damage"},
    {"heal",{"ITEM_MOD_SPELL_HEALING_DONE_SHORT"},"healing power"},
    {"crit",{"ITEM_MOD_CRIT_RATING_SHORT"},"critical strike"},
    {"armor",{"RESISTANCE0_NAME"},"armor"},
}
local foodWordsCache,statWordsCache,wellFedCache
local foodStatCache,wellFedNow={},false

local function foodSpellWords()
    if foodWordsCache then return foodWordsCache end
    local words={food={food=true,["nutritious food"]=true},drink={drink=true,["nutritious drink"]=true},
        both={refreshment=true,["food & drink"]=true}}
    local complete=C_Spell and type(C_Spell.GetSpellName)=="function"
    for kind,ids in pairs(FOOD_SPELL_IDS) do
        for _,id in ipairs(ids) do
            local name=complete and spellName(id) or nil
            if type(name)=="string" and readable(name) and name~="" then words[kind][name:lower()]=true
            else complete=false end
        end
    end
    if complete then foodWordsCache=words end
    return words
end

function R.classifyFood(itemID,info)
    local known=FOOD_KNOWN[itemID]
    local what,level,conjured
    if known then
        what,level,conjured=known[1],known[2],known[3]
    elseif type(info)=="table" and info.classID==0 and info.subclassID==5 then
        local spell=type(info.spellName)=="string" and info.spellName:lower() or nil
        local words=foodSpellWords()
        if spell and words.food[spell] then what=FOOD_F
        elseif spell and words.drink[spell] then what=FOOD_D
        elseif spell and words.both[spell] then what=FOOD_B
        else return nil end
        level=tonumber(info.minLevel) or 1
        conjured=type(info.name)=="string" and info.name:find("Conjured",1,true)~=nil
    else
        return nil
    end
    local req=math.max(tonumber(info and info.minLevel) or 1,tonumber(level) or 1)
    local rank=req*100+(conjured and 1 or 0)
    return what~=FOOD_D,what~=FOOD_F,rank,req
end

local function statWords()
    if statWordsCache then return statWordsCache end
    local words={stats={},mana={"mana"}}
    local function add(list,text)
        if type(text)~="string" or #text<3 then return end
        text=text:lower()
        for _,have in ipairs(list) do if have==text then return end end
        list[#list+1]=text
    end
    local notStats={"health","mana"}
    add(notStats,rawget(_G,"HEALTH"))
    add(notStats,rawget(_G,"MANA"))
    local function clash(text)
        if type(text)~="string" then return true end
        text=text:lower()
        for _,word in ipairs(notStats) do
            if word:find(text,1,true) or text:find(word,1,true) then return true end
        end
        return false
    end
    for _,st in ipairs(STAT_WORD_DEFS) do
        local list={st[3]}
        for _,gname in ipairs(st[2]) do
            local t=rawget(_G,gname)
            if not clash(t) then add(list,t) end
        end
        words.stats[#words.stats+1]={key=st[1],words=list}
    end
    add(words.mana,rawget(_G,"MANA"))
    statWordsCache=words
    return words
end

function R.foodStats(text,foodOnly)
    if type(text)~="string" or text=="" then return nil end
    local lower=text:lower()
    local ends={}
    for at in text:gmatch("()[%.!?]%s+%u") do ends[#ends+1]=at end
    local function amountAt(first,last)
        local from,to=1,#lower
        for _,at in ipairs(ends) do
            if at<first then from=at+1 elseif at>last then to=at break end
        end
        local before,after
        for s,num in lower:sub(from,to):gmatch("()(%d+[%.,]?%d*)") do
            local at=from+s-1
            local value=tonumber((num:gsub(",",".")))
            if value then
                if at+#num-1<first then before=value
                elseif at>last and not after then after=value end
            end
        end
        return before or after or 1
    end
    local function findWord(list)
        for _,w in ipairs(list) do
            local s,e=lower:find(w,1,true)
            if s then return s,e end
        end
    end
    local words=statWords()
    local stats,any={},false
    for _,st in ipairs(words.stats) do
        local s,e=findWord(st.words)
        if s then stats[st.key]=amountAt(s,e); any=true end
    end
    if foodOnly then
        local s,e=findWord(words.mana)
        if s then stats.mp5=amountAt(s,e); any=true end
    end
    if any then return stats end
    return false
end

local CLASS_FOOD_WEIGHTS={
    WARRIOR={str=1.2,ap=.6,agi=.7,sta=1.0,crit=1.1,armor=.04},
    ROGUE={agi=1.2,str=.8,ap=.6,sta=.9,crit=1.1},
    HUNTER={agi=1.2,ap=.6,sta=.9,int=.5,spi=.3,crit=1.1,mp5=.5},
    MAGE={spellDmg=1.4,int=1.1,spi=.8,sta=.9,crit=1.1,mp5=1.1},
    WARLOCK={spellDmg=1.4,int=1.0,sta=1.0,spi=.8,crit=1.1,mp5=1.0},
    PRIEST={heal=1.3,spellDmg=1.2,spi=1.1,int=1.0,sta=.9,crit=1.0,mp5=1.2},
    PALADIN={str=1.0,sta=1.0,int=.9,heal=.9,spellDmg=.8,ap=.5,spi=.6,crit=1.0,mp5=1.0},
    SHAMAN={int=1.0,spi=.8,sta=.9,str=.8,agi=.7,ap=.4,spellDmg=1.0,heal=1.0,crit=1.0,mp5=1.0},
    DRUID={agi=1.0,str=.9,int=1.0,spi=.9,sta=.9,ap=.5,spellDmg=1.0,heal=1.0,crit=1.0,mp5=1.0},
}
function R.foodStatScore(stats,classFile)
    if type(stats)~="table" then return nil end
    local w=classFile and CLASS_FOOD_WEIGHTS[classFile] or nil
    local score=0
    for k,amount in pairs(stats) do
        local wt=w and (w[k] or 0) or 1
        score=score+(tonumber(amount) or 1)*wt
    end
    return math.floor(score*10+.5)/10
end

local function isPlayerWellFed()
    local getAura=C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    if type(getAura)~="function" or combat() then return nil end
    if not wellFedCache then
        local names={["well fed"]=true}
        for _,id in ipairs({19705,18191,24799}) do
            local n=spellName(id)
            if type(n)=="string" and readable(n) and n~="" then names[n:lower()]=true end
        end
        wellFedCache=names
    end
    for i=1,80 do
        local ok,aura=pcall(getAura,"player",i,"HELPFUL")
        if not ok or type(aura)~="table" then break end
        local sid=aura.spellId
        if sid~=nil and not readable(sid) then return nil end
        if type(sid)=="number" and FOOD_BUFF_SPELLS[sid] then return true end
        local nm=aura.name
        if nm~=nil and not readable(nm) then return nil end
        if type(nm)=="string" and wellFedCache[nm:lower()] then return true end
    end
    return false
end

local function foodDescription(itemID,spellID,bag,slot)
    local cached=foodStatCache[itemID]
    if cached~=nil then return cached end
    local text
    if spellID and C_Spell and C_Spell.GetSpellDescription then
        local ok,desc=pcall(C_Spell.GetSpellDescription,spellID)
        if ok and type(desc)=="string" and readable(desc) and desc~="" then text=desc end
    end
    if not text and C_TooltipInfo and C_TooltipInfo.GetBagItem and bag~=nil and slot~=nil then
        local ok,data=pcall(C_TooltipInfo.GetBagItem,bag,slot)
        if ok and readable(data) and type(data)=="table" and readable(data.lines) then
            local parts={}
            for i,line in ipairs(data.lines) do
                if i>1 and readable(line) and type(line)=="table" and readable(line.leftText) and type(line.leftText)=="string" then
                    parts[#parts+1]=line.leftText
                end
            end
            if #parts>0 then text=table.concat(parts," ") end
        end
    end
    if not text and spellID and C_Spell and C_Spell.RequestLoadSpellData then pcall(C_Spell.RequestLoadSpellData,spellID) end
    return nil,text
end

function R.pickBestFood(entries,statFirst,fedNow)
    local list={}
    for _,e in ipairs(entries or {}) do list[#list+1]=e end
    if #list==0 then return nil end
    table.sort(list,function(a,b)
        if statFirst then
            local sa,sb=a.statScore,b.statScore
            local saveA=(fedNow and sa and sa>0) and true or false
            local saveB=(fedNow and sb and sb>0) and true or false
            if saveA~=saveB then return not saveA end
            local hasA,hasB=(sa and sa>0) and true or false,(sb and sb>0) and true or false
            if hasA~=hasB then return hasA end
            if sa and sb and sa~=sb then return sa>sb end
        end
        if a.rank~=b.rank then return a.rank>b.rank end
        if (a.count or 0)~=(b.count or 0) then return (a.count or 0)<(b.count or 0) end
        return a.id<b.id
    end)
    return list[1]
end

function R.pickBestDrink(entries)
    local list={}
    for _,e in ipairs(entries or {}) do list[#list+1]=e end
    if #list==0 then return nil end
    table.sort(list,function(a,b)
        if a.rank~=b.rank then return a.rank>b.rank end
        if (a.count or 0)~=(b.count or 0) then return (a.count or 0)<(b.count or 0) end
        return a.id<b.id
    end)
    return list[1]
end

local function scanFoodAndDrink(statFirst,fedNow,classFile)
    local bags=C_Container
    if not (bags and bags.GetContainerNumSlots) then return nil,nil end
    local level=(UnitLevel and C.number(UnitLevel("player"))) or 60
    local byID={}
    local itemInfoFn=(C_Item and C_Item.GetItemInfo) or GetItemInfo
    local itemInstantFn=(C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local itemSpellFn=(C_Item and C_Item.GetItemSpell) or GetItemSpell
    for bag=0,(NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) do
        for slot=1,(C.number(bags.GetContainerNumSlots(bag)) or 0) do
            local slotInfo=bags.GetContainerItemInfo(bag,slot)
            local id=slotInfo and C.number(slotInfo.itemID)
            if id then
                local rec=byID[id]
                if rec then
                    rec.count=rec.count+(C.number(slotInfo.stackCount) or 1)
                else
                    byID[id]={id=id,bag=bag,slot=slot,count=C.number(slotInfo.stackCount) or 1,
                        icon=slotInfo.iconFileID,link=C.text(slotInfo.hyperlink)}
                end
            end
        end
    end
    local foods,drinks={},{}
    for id,rec in pairs(byID) do
        local info
        if not FOOD_KNOWN[id] then
            local classID,subclassID
            if itemInstantFn then
                local okI,_,_,_,_,_,cID,scID=pcall(itemInstantFn,id)
                if okI then classID,subclassID=C.number(cID),C.number(scID) end
            end
            if classID==0 and subclassID==5 then
                local name,minLevel,spellNameStr,spellID
                if itemInfoFn then
                    local okG,n,_,_,_,minL=pcall(itemInfoFn,rec.link~="" and rec.link or id)
                    if okG then name,minLevel=C.text(n),C.number(minL) end
                end
                if name=="" then name=rec.link:match("|h%[(.-)%]|h") or "" end
                if itemSpellFn then
                    local okS,sn,sid=pcall(itemSpellFn,id)
                    if okS then spellNameStr,spellID=C.text(sn),C.number(sid) end
                end
                info={classID=classID,subclassID=subclassID,name=name,minLevel=minLevel,spellName=spellNameStr,spellID=spellID}
            end
        elseif itemInfoFn then
            local okG,n,_,_,_,minL=pcall(itemInfoFn,rec.link~="" and rec.link or id)
            if okG then info={name=C.text(n),minLevel=C.number(minL)} end
        end
        local isFood,isDrink,rank,reqLevel=R.classifyFood(id,info)
        if (isFood or isDrink) and (reqLevel or 1)<=level then
            local name=(info and info.name and info.name~="" and info.name)
                or rec.link:match("|h%[(.-)%]|h") or itemName(id)
            local icon=rec.icon or (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id))
            local statScore
            if isFood and statFirst and (reqLevel or 1)>=level-STAT_FOOD_LEVELS then
                local spellID=info and info.spellID
                if not spellID and itemSpellFn then
                    local okS,_,sid=pcall(itemSpellFn,id)
                    if okS then spellID=C.number(sid) end
                end
                local cached,rawText=foodDescription(id,spellID,rec.bag,rec.slot)
                local stats=cached
                if stats==nil and rawText then
                    stats=R.foodStats(rawText,not isDrink)
                    if stats~=nil then foodStatCache[id]=stats end
                end
                if type(stats)=="table" then
                    local s=R.foodStatScore(stats,classFile)
                    if s and s>0 then statScore=s end
                end
            end
            local entry={id=id,name=name,icon=icon,count=rec.count,rank=rank,statScore=statScore}
            if isFood then foods[#foods+1]=entry end
            if isDrink then drinks[#drinks+1]=entry end
        end
    end
    return R.pickBestFood(foods,statFirst,fedNow),R.pickBestDrink(drinks)
end

local function scanQuestItems()
    local items,seen,titles,questTitles,questZones,itemZones={},{},{},{},{},{}
    local log=C_QuestLog
    if log and log.GetNumQuestLogEntries and log.GetInfo then
        local header=""
        for index=1,log.GetNumQuestLogEntries() or 0 do
            local q=log.GetInfo(index)
            if q and q.isHeader then
                header=C.text(q.title)
            elseif q then
                local title=C.text(q.title)
                local questID=C.number(q.questID)
                if questID then
                    questTitles[questID]=title
                    if header~="" then questZones[questID]=header end
                end
                local link=GetQuestLogSpecialItemInfo and GetQuestLogSpecialItemInfo(index)
                local id=tonumber(C.text(link):match("item:(%d+)"))
                if id then
                    titles[id]=title
                    if header~="" then itemZones[id]=header end
                end
            end
        end
    end
    local function add(id,icon,questID)
        if seen[id] then return end
        seen[id]=true
        items[#items+1]={
            id=id,
            icon=icon,
            questID=questID,
            name=itemName(id),
            quest=titles[id] or questTitles[questID],
            zone=itemZones[id] or (questID and questZones[questID]) or nil,
        }
    end
    local guideID,guideIcon=polestarItem()
    if guideID then add(guideID,guideIcon) end
    local bags=C_Container
    if bags and bags.GetContainerNumSlots then
        for bag=0,(NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) do
            for slot=1,bags.GetContainerNumSlots(bag) do
                local info=bags.GetContainerItemInfo(bag,slot)
                local id=info and C.number(info.itemID)
                if id and not seen[id] then
                    local q=bags.GetContainerItemQuestInfo and bags.GetContainerItemQuestInfo(bag,slot)
                    local questID=q and C.number(q.questID)
                    if titles[id] or questID or (q and C.readable(q.isQuestItem) and q.isQuestItem) then
                        local use=(C_Item and C_Item.GetItemSpell and C_Item.GetItemSpell(id)) or (GetItemSpell and GetItemSpell(id))
                        if use or titles[id] then add(id,info.iconFileID,questID) end
                    end
                end
            end
        end
    end
    if guideID~=lastGuideID then
        lastGuideID=guideID
        selectedItem=nil
    end
    if selectedItem and not seen[selectedItem] then selectedItem=nil end
    local picked=selectedItem or guideID or (#items==1 and items[1].id or nil)
    if not picked and #items>1 then
        local gQuests=activeGuideQuests()
        if gQuests then
            picked=soleMatch(items,function(item) return item.questID and gQuests[item.questID] end)
        end
        if not picked then
            local zones=currentZoneSet()
            picked=soleMatch(items,function(item) return item.zone and zones[item.zone:lower()] end)
        end
        if not picked then
            picked=soleMatch(items,function(item) return item.quest and item.quest~="" end)
        end
    end
    return items,picked
end

local picker
local updateQuest
local PAGE_SIZE=5
local function drawPicker()
    local last=math.max(1,math.ceil(#questItems/PAGE_SIZE))
    picker.page=math.min(picker.page,last)
    picker.prev:SetShown(picker.page>1)
    picker.next:SetShown(picker.page<last)
    picker.title:SetText(#questItems>0 and "Choose a quest item" or "No usable quest items")
    C.chrome(picker.autoBg,selectedItem and "choice" or "active")
    for i,row in ipairs(picker.rows) do
        local item=questItems[(picker.page-1)*PAGE_SIZE+i]
        row.button:SetShown(item~=nil)
        row.id=item and item.id
        if item then
            row.icon:SetTexture(item.icon or "Interface/Icons/INV_Misc_Bag_08")
            row.name:SetText(item.name)
            row.quest:SetText(item.quest or "")
            C.chrome(row.bg,item.id==selectedItem and "active" or "choice")
        end
    end
    picker:SetHeight(76+math.min(PAGE_SIZE,math.max(1,#questItems-(picker.page-1)*PAGE_SIZE))*38)
end

function R.openQuestPicker()
    local parent=C.questPickerParent
    if combat() or not (parent and parent:IsVisible()) then return end
    if picker and picker:IsShown() then picker:Hide(); return end
    if not picker then
        picker=CreateFrame("Frame",nil,parent)
        picker:SetWidth(390)
        picker:SetPoint("CENTER",parent,"CENTER",0,20)
        picker:SetFrameStrata("DIALOG")
        picker:EnableMouse(true)
        C.fill(picker,.06,.09,.13,.98)
        picker.title=C.label(picker,17)
        picker.title:SetPoint("TOPLEFT",12,-12)
        local close=C.button(picker,"Close",62,26,function() picker:Hide() end)
        close:SetPoint("TOPRIGHT",-8,-7)
        local auto,bg=C.button(picker,"Auto",72,26,function()
            if combat() then return end
            selectedItem=nil
            picker:Hide()
            updateQuest()
            C.refresh()
        end)
        auto:SetPoint("BOTTOMLEFT",8,8)
        picker.autoBg=bg
        picker.prev=C.button(picker,"Prev",60,26,function() picker.page=picker.page-1; drawPicker() end)
        picker.prev:SetPoint("BOTTOMRIGHT",-74,8)
        picker.next=C.button(picker,"Next",60,26,function() picker.page=picker.page+1; drawPicker() end)
        picker.next:SetPoint("BOTTOMRIGHT",-8,8)
        picker.rows={}
        for i=1,PAGE_SIZE do
            local row={}
            local b,background=C.button(picker,"",374,34,function()
                if combat() or not row.id then return end
                selectedItem=row.id
                picker:Hide()
                updateQuest()
                C.refresh()
            end)
            b:SetPoint("TOPLEFT",8,-38-(i-1)*38)
            local icon=b:CreateTexture(nil,"ARTWORK")
            icon:SetSize(26,26)
            icon:SetPoint("LEFT",6,0)
            local name=C.label(b,13)
            name:SetPoint("TOPLEFT",38,-4)
            local quest=C.label(b,11,{.73,.79,.86})
            quest:SetPoint("BOTTOMLEFT",38,4)
            row.button,row.bg,row.icon,row.name,row.quest=b,background,icon,name,quest
            picker.rows[i]=row
        end
    end
    picker.page=1
    updateQuest()
    drawPicker()
    picker:Show()
end

---------------------------------------------------------------------------
-- The buttons
---------------------------------------------------------------------------
-- In a fight: a unit picked by the game's own conditions at the press.
local FIGHT=[[
if PlayerInCombat() then
    local cond=self:GetAttribute("fightcond")
    local spell=self:GetAttribute("fightspell")
    if not (cond and spell) then return false end
    local u=SecureCmdOptionParse(cond)
    if not u or u=="" then return false end
    self:SetAttribute("type","spell")
    self:SetAttribute("spell",spell)
    self:SetAttribute("unit",u)
end
]]
local buttons={}
local function button(name,label)
    local b=buttons[name]
    if b then return b end
    b=CreateFrame("Button","ThorRadar_"..name,UIParent,"SecureActionButtonTemplate,SecureHandlerBaseTemplate")
    b:SetSize(1,1); b:SetPoint("TOPLEFT",-50,50); b:Hide()
    -- pressed by a pad key's "/click ThorRadar_<name>", which arrives as a
    -- release: the button acts on that
    b:RegisterForClicks("AnyDown","AnyUp")
    b:SetAttribute("useOnKeyDown",false)
    if name=="quest" then b:SetAttribute("type2","none") end
    -- the picture shown for this button on Home
    b.icon=b:CreateTexture(nil,"ARTWORK")
    b.label=label
    SecureHandlerWrapScript(b,"OnClick",b,FIGHT)
    b:HookScript("OnClick",function(self,mouseButton,down)
        if name=="quest" and not down and not combat()
            and (mouseButton=="RightButton" or self:GetAttribute("type")==nil) then
            R.openQuestPicker()
        elseif (name=="bestfood" or name=="bestdrink") and not down and self:GetAttribute("type")==nil
            and UIErrorsFrame and UIErrorsFrame.AddMessage then
            UIErrorsFrame:AddMessage(name=="bestfood" and "No usable food in your bags." or "No usable drink in your bags.",1,.3,.3)
        end
        local u=self:GetAttribute("unit")
        local g=u and UnitGUID(u)
        if g and self:GetAttribute("type")=="spell" then recent[g]=GetTime() end
        R.dirty=true
    end)
    buttons[name]=b
    return b
end
R.button=button

local function aim(b,kind,value,unit,icon,itemID,count)
    b:SetAttribute("type",kind)
    b:SetAttribute("spell",kind=="spell" and value or nil)
    b:SetAttribute("item",kind=="item" and value or nil)
    b:SetAttribute("unit",unit)
    b.icon:SetTexture(icon)
    b.target=unit and UnitName(unit) or nil
    b.itemID=itemID
    b.count=count
end

updateQuest=function()
    local id
    questItems,id=scanQuestItems()
    local qb=button("quest","Quest Item")
    for _,item in ipairs(questItems) do
        if item.id==id then
            local cnt=(C_Item and C_Item.GetItemCount and C.number(C_Item.GetItemCount(id)))
                or (GetItemCount and C.number(GetItemCount(id))) or 1
            aim(qb,"item","item:"..id,nil,item.icon or (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)),id,cnt)
            qb.target=item.name
            return
        end
    end
    aim(qb,nil,nil,nil,"Interface/Icons/INV_Misc_Bag_08",nil,0)
    qb.target=#questItems>1 and "Choose item" or nil
end

local function updateFoodAndDrink(classFile)
    local statFirst=not (C.db and C.db.bestFoodStatFirst=="level")
    if statFirst then
        local fed=isPlayerWellFed()
        if fed~=nil then wellFedNow=fed end
    end
    local bestFood,bestDrink=scanFoodAndDrink(statFirst,wellFedNow,classFile)
    local fb=button("bestfood","Best Food")
    if bestFood then
        aim(fb,"item","item:"..bestFood.id,nil,bestFood.icon or FALLBACK_FOOD,bestFood.id,bestFood.count)
        fb.target=bestFood.name
    else
        aim(fb,nil,nil,nil,FALLBACK_FOOD,nil,0)
    end
    local db=button("bestdrink","Best Drink")
    if bestDrink then
        aim(db,"item","item:"..bestDrink.id,nil,bestDrink.icon or FALLBACK_DRINK,bestDrink.id,bestDrink.count)
        db.target=bestDrink.name
    else
        aim(db,nil,nil,nil,FALLBACK_DRINK,nil,0)
    end
end

local questDirty,foodDirty,lastPolestarSig,lastWellFed=true,true,nil,nil
-- Who the rez or dispel radar would act on now: kept for Home's health bar
-- and the pads, and told once in a toast when it's someone new.
local ready,told={},{}
local QUIET={rez=60,dispel=8} -- (seconds before the same player is told again)
local function setReady(name,u,icon,kind)
    local old=ready[name]
    if not u then ready[name]=nil return end
    local id=(UnitGUID(u) or u)..(kind or "")
    if old and old.id==id then return end
    local who=C.text(UnitName(u),"?")
    ready[name]={id=id,icon=icon,kind=kind,target=who}
    local at,now=told[name..id],GetTime()
    if at and now-at<QUIET[name] then return end
    told[name..id]=now
    if not (C.toastOn and C.toastOn(name)) then return end
    if UnitIsUnit and UnitIsUnit(u,"player") then who="you" end
    local c=name=="rez" and {1,.82,.25} or C.DISPELCOL and C.DISPELCOL[kind] or {.2,.6,1}
    C.toast((name=="rez" and "Can rez: " or "Can dispel: ").."|cffffffff"..who.."|r"..(kind and "  |cff9fb3c4"..kind.."|r" or ""),
        icon,c[1],c[2],c[3],{key="radar:"..name})
end
-- (in a fight nobody can be picked ahead of the press: nil)
function R.ready(name)
    if combat() then return end
    return ready[name]
end
-- whether a press could do anything in a fight
function R.fights(name)
    local b=buttons[name]
    return b and b:GetAttribute("fightspell")~=nil or false
end

local function updateUnitRadars(class)
    -- rez
    local rb=button("rez","Rez Radar")
    local rid=REZ[class] and known(REZ[class]) and REZ[class]
    local bid=BATTLEREZ[class] and known(BATTLEREZ[class]) and BATTLEREZ[class]
    local rname=rid and spellName(rid)
    local u=rname and pickRez(rname)
    if u then aim(rb,"spell",rname,u,spellIcon(rid))
    else aim(rb,nil,nil,nil,spellIcon(rid or bid or 2006)) end
    setReady("rez",u,spellIcon(rid))
    if bid then
        local parts={"[@target,help,dead] target"}
        for i=1,4 do parts[#parts+1]="[@party"..i..",dead] party"..i end
        rb:SetAttribute("fightcond",table.concat(parts,"; "))
        rb:SetAttribute("fightspell",spellName(bid))
    else
        rb:SetAttribute("fightcond",nil); rb:SetAttribute("fightspell",nil)
    end
    -- dispel
    local db=button("dispel","Dispel Radar")
    local spells={}
    for _,s in ipairs(DISPEL[class] or {}) do
        if known(s[1]) then spells[#spells+1]={id=s[1],name=spellName(s[1]),kinds=s[2]} end
    end
    local du,ds,kind=pickDispel(spells)
    if du then aim(db,"spell",ds.name,du,spellIcon(ds.id))
    else aim(db,nil,nil,nil,spells[1] and spellIcon(spells[1].id) or spellIcon(527)) end
    setReady("dispel",du,ds and spellIcon(ds.id),kind)
    if spells[1] then
        db:SetAttribute("fightcond","[@target,help,nodead] target; player")
        db:SetAttribute("fightspell",spells[1].name)
    else
        db:SetAttribute("fightcond",nil); db:SetAttribute("fightspell",nil)
    end
end

local function tickUpdate()
    if combat() then return end
    local _,class=UnitClass("player")
    updateUnitRadars(class)
    local sig=polestarSig()
    if sig~=lastPolestarSig then
        lastPolestarSig=sig
        questDirty=true
        stepDirty=true
    end
    if questDirty then
        questDirty=false
        updateQuest()
        if picker and picker:IsShown() then drawPicker() end
    end
    if foodDirty then
        foodDirty=false
        updateFoodAndDrink(class)
    end
end

function R.update()
    if combat() then return end
    questDirty,foodDirty,stepDirty=true,true,true
    lastPolestarSig=nil
    tickUpdate()
end

-- What a radar would do now, for Home: picture, label, target, itemID, count.
function R.info(name)
    local b=buttons[name]
    if not b then return end
    return b.icon:GetTexture(),b.label,b.target,b.itemID,b.count
end

local tick=CreateFrame("Frame")
local wait=0
for _,e in ipairs({"PLAYER_REGEN_DISABLED","PLAYER_REGEN_ENABLED","BAG_UPDATE_DELAYED","QUEST_LOG_UPDATE","ZONE_CHANGED","ZONE_CHANGED_NEW_AREA","PLAYER_LEVEL_UP","PLAYER_ENTERING_WORLD","SPELL_DATA_LOAD_RESULT","GET_ITEM_INFO_RECEIVED"}) do
    pcall(tick.RegisterEvent,tick,e)
end
if tick.RegisterUnitEvent then pcall(tick.RegisterUnitEvent,tick,"UNIT_AURA","player")
else pcall(tick.RegisterEvent,tick,"UNIT_AURA") end
tick:SetScript("OnEvent",function(_,event,unit)
    if event=="PLAYER_REGEN_DISABLED" then
        if picker then picker:Hide() end
        return
    elseif event=="PLAYER_LEVEL_UP" then
        foodStatCache={}
        foodDirty=true
    elseif event=="UNIT_AURA" then
        if unit~="player" then return end
        local fed=isPlayerWellFed()
        if fed~=lastWellFed then
            lastWellFed=fed
            foodDirty=true
        else
            return
        end
    elseif event=="BAG_UPDATE_DELAYED" or event=="PLAYER_ENTERING_WORLD" or event=="GET_ITEM_INFO_RECEIVED" or event=="SPELL_DATA_LOAD_RESULT" then
        questDirty=true; foodDirty=true; stepDirty=true
    elseif event=="QUEST_LOG_UPDATE" or event=="ZONE_CHANGED" or event=="ZONE_CHANGED_NEW_AREA" then
        questDirty=true; stepDirty=true
    elseif event=="PLAYER_REGEN_ENABLED" then
        questDirty=true; foodDirty=true; stepDirty=true
        wait=0; R.dirty=false; tickUpdate()
        return
    end
    R.dirty=true
end)
tick:SetScript("OnUpdate",function(_,dt)
    wait=wait-dt
    if wait>0 and not R.dirty then return end
    wait=.25; R.dirty=false
    tickUpdate()
end)

-- Pad actions for the radars
R.NAMES={rez="Rez Radar",dispel="Dispel Radar",quest="Quest Item",bestfood="Best Food",bestdrink="Best Drink"}
function R.action(name)
    if not R.NAMES[name] then return end
    button(name,R.NAMES[name])
    if name=="bestfood" or name=="bestdrink" then
        local b=buttons[name]
        if b and not b.icon:GetTexture() then b.icon:SetTexture(name=="bestfood" and FALLBACK_FOOD or FALLBACK_DRINK) end
    end
    return {t="macro",v="/click ThorRadar_"..name,name=R.NAMES[name],radar=name}
end
