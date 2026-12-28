-- Radars: one button each that acts on the next player near you who needs
-- it, and the quest item button.
--   Rez:      rezzes the next dead player (your group, your friendly
--             target), with your class's rez; in a fight only a battle rez.
--   Dispel:   removes a debuff you can remove from the next player who has
--             one, with the right spell for its kind.
--   Quest:    uses the quest item of Polestar's current step, else the
--             sole usable quest item, or opens a picker when ambiguous.
-- Out of a fight our code picks the player (or item) a few times a second
-- and aims a secure button at them. In a fight nothing may be re-aimed from
-- here, so the button's own secure code picks at the press: the first dead
-- group member for a battle rez, your friendly target (else you) for a
-- dispel. Put one on a pad key with /thorcompanion pad set <set> <key>
-- <layer> rez|dispel|quest; the key runs "/click ThorRadar_<name>".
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
                    if kinds[kind] and inRange(s.name,u) then return u,s end
                end
            end
        end
    end
end
-- Polestar's own quest item button holds the item for the current guide
-- step ("item:<id>" on it): that one first, so the bind matches the step.
local function polestarItem()
    local b=rawget(_G,"PolestarQuestItemButton")
    if type(b)~="table" or not b.GetAttribute then return end
    local ok,item=pcall(b.GetAttribute,b,"item")
    local id=ok and type(item)=="string" and tonumber(item:match("item:(%d+)")) or (ok and tonumber(item))
    if not id then return end
    -- (only while it's in your bags)
    local count=(C_Item and C_Item.GetItemCount and C_Item.GetItemCount(id)) or (GetItemCount and GetItemCount(id)) or 0
    if (tonumber(count) or 0)<1 then return end
    local icon=(C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or nil
    return id,icon
end
local questItems,selectedItem={},nil
local function itemName(id)
    return (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or ("Item "..id)
end

local function scanQuestItems()
    local items,seen,titles,questTitles={},{},{},{}
    local log=C_QuestLog
    if log and log.GetNumQuestLogEntries and log.GetInfo then
        for index=1,log.GetNumQuestLogEntries() or 0 do
            local q=log.GetInfo(index)
            if q and not q.isHeader then
                local title=C.text(q.title)
                local questID=C.number(q.questID)
                if questID then questTitles[questID]=title end
                local link=GetQuestLogSpecialItemInfo and GetQuestLogSpecialItemInfo(index)
                local id=tonumber(C.text(link):match("item:(%d+)"))
                if id then titles[id]=title end
            end
        end
    end
    local function add(id,icon,questID)
        if seen[id] then return end
        seen[id]=true
        items[#items+1]={id=id,icon=icon,name=itemName(id),quest=titles[id] or questTitles[questID]}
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
    if selectedItem and not seen[selectedItem] then selectedItem=nil end
    return items,selectedItem or guideID or (#items==1 and items[1].id or nil)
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
    C.chrome(picker.autoBg,selectedItem and "button" or "active")
    for i,row in ipairs(picker.rows) do
        local item=questItems[(picker.page-1)*PAGE_SIZE+i]
        row.button:SetShown(item~=nil)
        row.id=item and item.id
        if item then
            row.icon:SetTexture(item.icon or "Interface/Icons/INV_Misc_Bag_08")
            row.name:SetText(item.name)
            row.quest:SetText(item.quest or "")
            C.chrome(row.bg,item.id==selectedItem and "active" or "button")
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

local function aim(b,kind,value,unit,icon)
    b:SetAttribute("type",kind)
    b:SetAttribute("spell",kind=="spell" and value or nil)
    b:SetAttribute("item",kind=="item" and value or nil)
    b:SetAttribute("unit",unit)
    b.icon:SetTexture(icon)
    b.target=unit and UnitName(unit) or nil
end

updateQuest=function()
    local id
    questItems,id=scanQuestItems()
    local qb=button("quest","Quest Item")
    for _,item in ipairs(questItems) do
        if item.id==id then
            aim(qb,"item","item:"..id,nil,item.icon or (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)))
            qb.target=item.name
            return
        end
    end
    aim(qb,nil,nil,nil,"Interface/Icons/INV_Misc_Bag_08")
    qb.target=#questItems>1 and "Choose item" or nil
end

function R.update()
    if combat() then return end
    local _,class=UnitClass("player")
    -- rez
    local rb=button("rez","Rez Radar")
    local rid=REZ[class] and known(REZ[class]) and REZ[class]
    local bid=BATTLEREZ[class] and known(BATTLEREZ[class]) and BATTLEREZ[class]
    local rname=rid and spellName(rid)
    local u=rname and pickRez(rname)
    if u then aim(rb,"spell",rname,u,spellIcon(rid))
    else aim(rb,nil,nil,nil,spellIcon(rid or bid or 2006)) end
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
    local du,ds=pickDispel(spells)
    if du then aim(db,"spell",ds.name,du,spellIcon(ds.id))
    else aim(db,nil,nil,nil,spells[1] and spellIcon(spells[1].id) or spellIcon(527)) end
    if spells[1] then
        db:SetAttribute("fightcond","[@target,help,nodead] target; player")
        db:SetAttribute("fightspell",spells[1].name)
    else
        db:SetAttribute("fightcond",nil); db:SetAttribute("fightspell",nil)
    end
    updateQuest()
    if picker and picker:IsShown() then drawPicker() end
end

-- What a radar would do now, for Home: picture and who / what.
function R.info(name)
    local b=buttons[name]
    if not b then return end
    return b.icon:GetTexture(),b.label,b.target
end

local tick=CreateFrame("Frame")
tick:RegisterEvent("PLAYER_REGEN_DISABLED")
tick:SetScript("OnEvent",function() if picker then picker:Hide() end end)
local wait=0
tick:SetScript("OnUpdate",function(_,dt)
    wait=wait-dt
    if wait>0 and not R.dirty then return end
    wait=.25; R.dirty=false
    R.update()
end)

-- Pad actions for the radars
R.NAMES={rez="Rez Radar",dispel="Dispel Radar",quest="Quest Item"}
function R.action(name)
    if not R.NAMES[name] then return end
    button(name,R.NAMES[name])
    return {t="macro",v="/click ThorRadar_"..name,name=R.NAMES[name],radar=name}
end
