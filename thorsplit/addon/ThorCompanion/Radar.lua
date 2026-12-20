-- Radars: one button each that acts on the next player near you who needs
-- it, and the quest item button.
--   Rez:      rezzes the next dead player (your group, your friendly
--             target), with your class's rez; in a fight only a battle rez.
--   Dispel:   removes a debuff you can remove from the next player who has
--             one, with the right spell for its kind.
--   Quest:    uses the quest item of Polestar's current step, else the
--             first quest item in your bags that has a use.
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
local function questItem()
    local pid,picon=polestarItem()
    if pid then return pid,picon end
    if not (C_Container and C_Container.GetContainerNumSlots) then return end
    for bag=0,4 do
        for slot=1,C_Container.GetContainerNumSlots(bag) do
            local info=C_Container.GetContainerItemInfo(bag,slot)
            local id=info and info.itemID
            if id then
                local q=C_Container.GetContainerItemQuestInfo and C_Container.GetContainerItemQuestInfo(bag,slot)
                local isQuest=q and (q.isQuestItem or q.questID)
                local use=(C_Item and C_Item.GetItemSpell and C_Item.GetItemSpell(id)) or (GetItemSpell and GetItemSpell(id))
                if isQuest and use then return id,info.iconFileID end
            end
        end
    end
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
    -- the picture shown for this button on Home
    b.icon=b:CreateTexture(nil,"ARTWORK")
    b.label=label
    SecureHandlerWrapScript(b,"OnClick",b,FIGHT)
    b:HookScript("OnClick",function(self)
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
    -- quest item
    local qb=button("quest","Quest Item")
    local id,icon=questItem()
    if id then aim(qb,"item","item:"..id,nil,icon or (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)))
    else aim(qb,nil,nil,nil,"Interface/Icons/INV_Misc_Bag_08") end
    qb.target=id and ((C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or ("item "..id)) or nil
end

-- What a radar would do now, for Home: picture and who / what.
function R.info(name)
    local b=buttons[name]
    if not b then return end
    return b.icon:GetTexture(),b.label,b.target
end

local tick=CreateFrame("Frame")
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
