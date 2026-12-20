-- Binds tab on the second screen: change what a controller button does.
-- Pick the set (always / friendly target / hostile / a form / hold LB...),
-- the layer (plain, LT, RT, LT + RT) and a button, then tap a spell, item,
-- macro or one of the extras to put it there. Out of combat only; saved
-- in the character's controller profile like the imported binds.
local _,C=...
local binds={set="base",layer="bare",key=nil,cat="spells",offset=0}
local ROWS=7
local KEYORDER={"A","B","X","Y","Up","Down","Left","Right","LB","RB","L3","R3","SE","ST"}
local KEYNAME={SE="Select",ST="Start"}
local LAYERS={{"bare","Plain"},{"lt","LT"},{"rt","RT"},{"ltrt","LT+RT"}}
local CATS={{"spells","Spells"},{"items","Items"},{"macros","Macros"},{"extra","Extras"}}

local function combat() return InCombatLockdown and InCombatLockdown() end
local function txt(v,f) return C.text(v,f) end
local function cap(s) return (s or ""):sub(1,1):upper()..(s or ""):sub(2) end

---------------------------------------------------------------------------
-- Sets
---------------------------------------------------------------------------
local function setList()
    local out={"base","friendly","hostile"}
    local P=C.pad
    local forms=P and P.forms and P.forms() or {}
    for _,f in ipairs(forms) do out[#out+1]="form:"..f; out[#out+1]="hostile:"..f end
    out[#out+1]="holdlb"; out[#out+1]="holdrb"; out[#out+1]="lbrb"
    return out
end
local function setName(s)
    if s=="base" then return "Always" end
    if s=="friendly" then return "Friendly target" end
    if s=="hostile" then return "Hostile / in combat" end
    if s=="holdlb" then return "Hold LB" end
    if s=="holdrb" then return "Hold RB" end
    if s=="lbrb" then return "Hold LB + RB" end
    local f=s:match("^form:(.+)$")
    if f then return cap(f).." form" end
    f=s:match("^hostile:(.+)$")
    if f then return cap(f).." form, hostile" end
    return s
end

---------------------------------------------------------------------------
-- What can be put on a button
---------------------------------------------------------------------------
local function spellName(id)
    return (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)) or (GetSpellInfo and (GetSpellInfo(id)))
end
local function spellIcon(id)
    return (C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(id)) or (GetSpellTexture and GetSpellTexture(id))
end
-- Your spellbook's active spells, one per name (the highest rank).
local function spells()
    local out,at={},{}
    local function add(id,name,icon)
        id=C.number(id); name=txt(name)
        if not id or name=="" then return end
        local a={t="spell",v=id,name=name,icon=icon or spellIcon(id)}
        if at[name] then out[at[name]]=a else out[#out+1]=a; at[name]=#out end
    end
    local SB=C_SpellBook
    if SB and SB.GetNumSpellBookSkillLines and SB.GetSpellBookItemInfo then
        local bank=Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
        local spellType=Enum and Enum.SpellBookItemType and Enum.SpellBookItemType.Spell
        for t=1,(SB.GetNumSpellBookSkillLines() or 0) do
            local line=SB.GetSpellBookSkillLineInfo(t)
            if line and not line.shouldHide then
                local first=C.number(line.itemIndexOffset) or 0
                for i=first+1,first+(C.number(line.numSpellBookItems) or 0) do
                    local ok,info=pcall(SB.GetSpellBookItemInfo,i,bank)
                    if ok and type(info)=="table" and not info.isPassive and (spellType==nil or info.itemType==spellType) then
                        add(info.spellID or info.actionID,info.name,info.iconID)
                    end
                end
            end
        end
    elseif GetNumSpellTabs then
        for t=1,GetNumSpellTabs() do
            local _,_,first,count=GetSpellTabInfo(t)
            for i=(first or 0)+1,(first or 0)+(count or 0) do
                local kind,id=GetSpellBookItemInfo(i,"spell")
                local passive=IsPassiveSpell and IsPassiveSpell(i,"spell")
                if kind=="SPELL" and not passive then add(id,GetSpellBookItemName(i,"spell")) end
            end
        end
    end
    table.sort(out,function(a,b) return a.name<b.name end)
    return out
end
-- Items in your bags that do something when used.
local function items()
    local out,seen={},{}
    if not (C_Container and C_Container.GetContainerNumSlots) then return out end
    local itemSpell=(C_Item and C_Item.GetItemSpell) or GetItemSpell
    for bag=0,4 do
        for slot=1,(C_Container.GetContainerNumSlots(bag) or 0) do
            local info=C_Container.GetContainerItemInfo(bag,slot)
            local id=info and C.number(info.itemID)
            if id and not seen[id] and itemSpell and itemSpell(id) then
                seen[id]=true
                local name=info.hyperlink and info.hyperlink:match("|h%[(.-)%]|h") or ("Item "..id)
                out[#out+1]={t="item",v=id,name=name,icon=info.iconFileID}
            end
        end
    end
    table.sort(out,function(a,b) return a.name<b.name end)
    return out
end
-- Your account and character macros, by their text.
local function macros()
    local out={}
    if not (GetNumMacros and GetMacroInfo) then return out end
    local global,char=GetNumMacros()
    local function add(i)
        local name,icon,body=GetMacroInfo(i)
        if name and body and body~="" then out[#out+1]={t="macro",v=body,name=name,icon=icon} end
    end
    for i=1,(global or 0) do add(i) end
    local first=(MAX_ACCOUNT_MACROS or 120)
    for i=first+1,first+(char or 0) do add(i) end
    return out
end
local function extras()
    local out={}
    local R=C.radar
    for _,w in ipairs({"rez","dispel","quest"}) do
        local a=R and R.action(w)
        if a then out[#out+1]=a end
    end
    out[#out+1]={t="bind",v="TOGGLEAUTORUN",name="Auto Run"}
    out[#out+1]={t="macro",v="/targetenemy",name="Target Enemy"}
    out[#out+1]={t="macro",v="/targetfriend",name="Target Friend"}
    out[#out+1]={t="macro",v="/target player",name="Target self"}
    out[#out+1]={t="macro",v="#showtooltip item:6948\n/use item:6948",name="Hearthstone",icon="Interface\\Icons\\INV_Misc_Rune_01"}
    out[#out+1]={t="clear",name="Nothing (block the game's)",icon="Interface\\Buttons\\UI-GroupLoot-Pass-Up"}
    out[#out+1]={t="remove",name="Remove (back to the default)",icon="Interface\\Buttons\\UI-StopButton"}
    return out
end
local SOURCES={spells=spells,items=items,macros=macros,extra=extras}

local function iconOf(a)
    if not a then return nil end
    if C.padIcon then local ok,i=pcall(C.padIcon,a); if ok and i then return i end end
    return a.icon
end
local function titleOf(a)
    if not a then return "" end
    if a.t=="clear" then return "Nothing" end
    if C.padTitle then local ok,t=pcall(C.padTitle,a); if ok and t and t~="" then return t end end
    if a.name then return a.name end
    if a.t=="spell" then return spellName(a.v) or "Spell" end
    return a.t or ""
end

---------------------------------------------------------------------------
-- Building blocks
---------------------------------------------------------------------------
local function entry(parent,w,h,iconSize)
    local b=CreateFrame("Button",nil,parent)
    b:SetSize(w,h)
    b.bg=C.fill(b,.105,.13,.16)
    b:RegisterForClicks("AnyUp")
    b.icon=b:CreateTexture(nil,"ARTWORK")
    b.icon:SetSize(iconSize,iconSize); b.icon:SetPoint("LEFT",4,0)
    b.icon:SetTexCoord(.08,.92,.08,.92)
    b.key=C.label(b,12,{.62,.78,.9})
    b.key:SetPoint("TOPLEFT",b.icon,"TOPRIGHT",6,-1)
    b.text=C.label(b,13,{.92,.94,.82})
    b.text:SetPoint("LEFT",b.icon,"RIGHT",6,0); b.text:SetPoint("RIGHT",-4,0)
    b.text:SetJustifyH("LEFT")
    if b.text.SetMaxLines then b.text:SetMaxLines(1) end
    return b
end
local function paint(b,on)
    if on then b.bg:SetColorTexture(.19,.32,.40,1) else b.bg:SetColorTexture(.105,.13,.16,1) end
end
local function notice(msg) binds.status:SetText(msg or "") end

---------------------------------------------------------------------------
-- Panel
---------------------------------------------------------------------------
function binds:build(frame)
    -- set: ◀ name ▶
    self.prev=C.button(frame,"<",34,30,function() self:stepSet(-1) end)
    self.prev:SetPoint("TOPLEFT",0,0)
    local setBtn,_,setLabel=C.button(frame,"",186,30,function() self:stepSet(1) end)
    self.setBtn=setBtn
    setBtn:SetPoint("TOPLEFT",38,0)
    self.setLabel=setLabel
    setLabel:SetFont(STANDARD_TEXT_FONT,14,"")
    self.next=C.button(frame,">",34,30,function() self:stepSet(1) end)
    self.next:SetPoint("TOPLEFT",228,0)
    -- layer
    self.layerBtns={}
    for i,l in ipairs(LAYERS) do
        local b,bg,lab=C.button(frame,l[2],68,30,function() self.layer=l[1]; C.refresh() end)
        b:SetPoint("TOPLEFT",290+(i-1)*72,0)
        lab:SetFont(STANDARD_TEXT_FONT,14,"")
        self.layerBtns[l[1]]=bg
    end
    -- the buttons: two columns of seven
    self.keyRows={}
    for i,key in ipairs(KEYORDER) do
        local b=entry(frame,134,40,32)
        local col=(i-1)>=7 and 1 or 0
        b:SetPoint("TOPLEFT",col*140,-38-((i-1)%7)*44)
        b.text:ClearAllPoints()
        b.text:SetPoint("TOPLEFT",b.key,"BOTTOMLEFT",0,-1); b.text:SetPoint("RIGHT",-4,0)
        b.text:SetFont(STANDARD_TEXT_FONT,11,"")
        b.key:SetText(KEYNAME[key] or key)
        b:SetScript("OnClick",function() self.key=key; notice(nil); C.refresh() end)
        self.keyRows[key]=b
    end
    -- what to put there
    self.catBtns={}
    for i,c in ipairs(CATS) do
        local b,bg,lab=C.button(frame,c[2],68,28,function() self.cat=c[1]; self.offset=0; C.refresh() end)
        b:SetPoint("TOPLEFT",290+(i-1)*72,-38)
        lab:SetFont(STANDARD_TEXT_FONT,13,"")
        self.catBtns[c[1]]=bg
    end
    self.listRows={}
    for i=1,ROWS do
        local b=entry(frame,284,32,26)
        b:SetPoint("TOPLEFT",290,-70-(i-1)*35)
        b.key:Hide()
        local index=i
        b:SetScript("OnClick",function() self:pick(index) end)
        self.listRows[i]=b
    end
    self.up=C.button(frame,"▲",50,28,function() self.offset=math.max(0,self.offset-ROWS); C.refresh() end)
    self.up:SetPoint("TOPLEFT",290,-320)
    self.down=C.button(frame,"▼",50,28,function() self.offset=self.offset+ROWS; C.refresh() end)
    self.down:SetPoint("TOPLEFT",344,-320)
    self.status=C.label(frame,12,{.75,.8,.84})
    self.status:SetPoint("TOPLEFT",400,-322); self.status:SetWidth(176)
    if self.status.SetMaxLines then self.status:SetMaxLines(2) end
end
function binds:stepSet(d)
    local list=setList()
    local at=1
    for i,s in ipairs(list) do if s==self.set then at=i end end
    at=((at-1+d)%#list)+1
    self.set=list[at]
    C.refresh()
end
function binds:pick(i)
    local a=self.entries and self.entries[self.offset+i]
    if not a then return end
    if not self.key then return notice("Tap a button on the left first.") end
    if combat() then return notice("Leave combat to change binds.") end
    local P=C.pad
    if not (P and P.put and P.profile) then return notice("Controller bar not loaded.") end
    local stored
    if a.t~="remove" then
        stored={t=a.t,v=a.v,name=(a.t=="macro" or a.t=="bind") and a.name or nil,radar=a.radar,
            icon=(a.t=="macro") and a.icon or nil}
    end
    P.put(P.profile(),self.set,self.key,self.layer,stored)
    if P.apply then P.apply() end
    local where=(KEYNAME[self.key] or self.key)..((self.layer=="bare") and "" or (" + "..self.layer:upper()))
    notice(where..": "..(stored and titleOf(stored) or "default"))
    C.refresh()
end
function binds:refresh()
    local P=C.pad
    local list=setList()
    local known=false
    for _,s in ipairs(list) do if s==self.set then known=true end end
    if not known then self.set="base" end
    self.setLabel:SetText(setName(self.set))
    for l,bg in pairs(self.layerBtns) do
        if l==self.layer then bg:SetColorTexture(.19,.32,.40,1) else bg:SetColorTexture(.105,.13,.16,1) end
    end
    local p=P and P.profile and P.profile()
    for key,b in pairs(self.keyRows) do
        local a=p and P.get(p,self.set,key,self.layer)
        b.icon:SetTexture(iconOf(a) or "Interface\\Buttons\\UI-EmptySlot-Disabled")
        b.text:SetText(a and titleOf(a) or "|cff7f8a94default|r")
        paint(b,key==self.key)
    end
    for c,bg in pairs(self.catBtns) do
        if c==self.cat then bg:SetColorTexture(.19,.32,.40,1) else bg:SetColorTexture(.105,.13,.16,1) end
    end
    local ok,entries=pcall(SOURCES[self.cat])
    self.entries=ok and entries or {}
    if self.offset>=#self.entries then self.offset=math.max(0,#self.entries-ROWS) end
    for i,b in ipairs(self.listRows) do
        local a=self.entries[self.offset+i]
        if a then
            b.icon:SetTexture(iconOf(a) or "Interface\\Icons\\INV_Misc_QuestionMark")
            b.text:SetText(titleOf(a))
            b:Show()
        else b:Hide() end
    end
    self.up:SetShown(self.offset>0)
    self.down:SetShown(self.offset+ROWS<#self.entries)
    if self.status:GetText()==nil or self.status:GetText()=="" then
        notice(combat() and "In combat: binds can't change." or (self.key and "Tap what to put on "..(KEYNAME[self.key] or self.key)) or "Tap a button on the left.")
    end
end
C.register("binds","Binds",binds)
