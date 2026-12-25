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
local function rankText(id)
    local sub=C_Spell and C_Spell.GetSpellSubtext and C_Spell.GetSpellSubtext(id)
    if (not sub or sub=="") and GetSpellSubtext then sub=GetSpellSubtext(id) end
    return C.readable(sub) and sub or ""
end
local function rankNumber(sub) return tonumber((sub or ""):match("(%d+)")) end
local function spells()
    local out,at={},{}
    local function add(id,name,icon,group,rank)
        id=C.number(id); name=txt(name)
        if not id or name=="" then return end
        local sub=rankText(id)
        if sub=="" then sub=txt(rank) end
        local a=at[name] and out[at[name]]
        if not a then
            a={t="spell",v=id,name=name,icon=icon or spellIcon(id),ranks={},group=group}
            out[#out+1]=a; at[name]=#out
        end
        a.ranks[#a.ranks+1]={id=id,sub=sub}
        -- the highest rank is the one shown and bound by default
        table.sort(a.ranks,function(x,y)
            local nx,ny=rankNumber(x.sub),rankNumber(y.sub)
            if nx and ny and nx~=ny then return nx<ny end
            return x.id<y.id
        end)
        a.v=a.ranks[#a.ranks].id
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
                        local rank=info.subName
                        if (not rank or rank=="") and SB.GetSpellBookItemName then
                            local got,_,s=pcall(SB.GetSpellBookItemName,i,bank)
                            rank=got and s or nil
                        end
                        add(info.spellID or info.actionID,info.name,info.iconID,C.text(line.name),rank)
                    end
                end
            end
        end
    elseif GetNumSpellTabs then
        for t=1,GetNumSpellTabs() do
            local tabName,_,first,count=GetSpellTabInfo(t)
            for i=(first or 0)+1,(first or 0)+(count or 0) do
                local kind,id=GetSpellBookItemInfo(i,"spell")
                local passive=IsPassiveSpell and IsPassiveSpell(i,"spell")
                if kind=="SPELL" and not passive then local name,rank=GetSpellBookItemName(i,"spell"); add(id,name,nil,C.text(tabName),rank) end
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
    local function add(i,group)
        local name,icon,body=GetMacroInfo(i)
        if name and body and body~="" then out[#out+1]={t="macro",v=body,name=name,icon=icon,group=group} end
    end
    for i=1,(global or 0) do add(i,"Account") end
    local first=(MAX_ACCOUNT_MACROS or 120)
    for i=first+1,first+(char or 0) do add(i,"Character") end
    return out
end
-- Smart attack: a wand first (Shoot), else melee, and the ranged weapon
-- when the target is too far for melee (a ranged attack fails when you're
-- too close, so melee carries on there). Built from what this character
-- knows and the game's own names for the weapon types.
local function smartAttack()
    -- (known by this ID, or by its name in the spellbook: some ranks and
    -- versions of these spells have other IDs here)
    local function known(id)
        if (IsPlayerSpell and IsPlayerSpell(id)) or (IsSpellKnown and IsSpellKnown(id)) then return true end
        local n=spellName(id)
        if n and C_Spell and C_Spell.GetSpellInfo then
            local ok,info=pcall(C_Spell.GetSpellInfo,n)
            if ok and info then return true end
        end
        return false
    end
    -- (the game's own names, else the English ones)
    local EN={[19]="Wands",[2]="Bows",[3]="Guns",[18]="Crossbows",[16]="Thrown"}
    local SPELLEN={[5019]="Shoot",[75]="Auto Shot",[2480]="Shoot Bow",[7918]="Shoot Gun",[7919]="Shoot Crossbow",[2764]="Throw"}
    local function weapon(sub)
        local n=GetItemSubClassInfo and GetItemSubClassInfo(2,sub)
        return (type(n)=="string" and n~="" and n) or EN[sub]
    end
    local spellName=function(id) local n=spellName(id); return (type(n)=="string" and n~="" and n) or SPELLEN[id] end
    local lines={"#showtooltip"}
    -- (a wand's Shoot: any class that can use wands has it)
    local _,class=UnitClass("player")
    local wandClass=class=="MAGE" or class=="PRIEST" or class=="WARLOCK"
    local wands,shoot=weapon(19),(wandClass or known(5019)) and spellName(5019)
    if wands and shoot then
        lines[#lines+1]="/cast [equipped:"..wands..",harm,nodead] !"..shoot
        lines[#lines+1]="/stopmacro [equipped:"..wands.."]"
    end
    lines[#lines+1]="/startattack [harm,nodead]"
    -- the ranged attack each weapon type uses: Auto Shot (hunter), or the
    -- Shoot Bow / Gun / Crossbow and Throw that others learn
    local ranged={}
    local auto=known(75) and spellName(75)
    for _,w in ipairs({{2,2480},{3,7918},{18,7919},{16,2764}}) do
        local name=weapon(w[1])
        local spell=(w[1]~=16 and auto) or (known(w[2]) and spellName(w[2]))
        if name and spell then ranged[#ranged+1]="[equipped:"..name..",harm,nodead] !"..spell end
    end
    if #ranged>0 then lines[#lines+1]="/cast "..table.concat(ranged,"; ") end
    local text=table.concat(lines,"\n")
    if #text>255 then
        -- (too long for a macro: drop Throw, the least used)
        lines[#lines]=lines[#lines]:gsub(";%s*%[equipped:[^%]]*%][^;]*$","")
        text=table.concat(lines,"\n")
    end
    return {t="macro",v=text,name="Smart attack",smart=true}
end
C.smartAttack=smartAttack
-- /thorcompanion smart: what Smart attack is built from, to the log
function C.smartLog()
    ThorCompanionAccountDB=ThorCompanionAccountDB or {}
    local log={}; ThorCompanionAccountDB.log=log
    local function say(t)
        log[#log+1]=t
        if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cff7fd4f5ThorCompanion|r "..t) end
    end
    local _,class=UnitClass("player")
    say("smart "..date("%Y-%m-%d %H:%M:%S").." "..tostring(UnitName("player")).." "..tostring(class))
    for _,id in ipairs({5019,75,2480,7918,7919,2764,6603}) do
        local n=C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)
        local ps=IsPlayerSpell and IsPlayerSpell(id)
        local info=n and C_Spell and C_Spell.GetSpellInfo and select(2,pcall(C_Spell.GetSpellInfo,n))
        say(("spell %d name=%s player=%s byname=%s"):format(id,tostring(n),tostring(ps),tostring(info and (info.spellID or "yes"))))
    end
    for _,sub in ipairs({19,2,3,18,16}) do
        local n=GetItemSubClassInfo and GetItemSubClassInfo(2,sub)
        local eq=(C_Item and C_Item.IsEquippedItemType) or IsEquippedItemType
        say(("type %d name=%s equipped=%s ours=%s"):format(sub,tostring(n),tostring(n and eq and eq(n)),tostring(C.equippedType and C.equippedType(sub))))
    end
    for _,slot in ipairs({16,17,18}) do
        local link=GetInventoryItemLink("player",slot)
        local sub=link and select(7,C_Item and C_Item.GetItemInfo and C_Item.GetItemInfo(link) or GetItemInfo(link))
        say(("slot %d %s type=%s"):format(slot,tostring(link),tostring(sub)))
    end
    for line in smartAttack().v:gmatch("[^\n]+") do say("macro: "..line) end
    say("autorepeat shoot="..tostring(C.autoRepeat and C.autoRepeat(5019)).." C_Spell="..tostring(C_Spell and C_Spell.IsAutoRepeatSpell~=nil).." global="..tostring(IsAutoRepeatSpell~=nil))
    local rg=_G.SwingTimerRangedFrame
    say("cast="..tostring((UnitCastingInfo("player")))..","..tostring((UnitChannelInfo("player"))).." rangedbar="..tostring(rg and rg:IsShown()).." home="..tostring(C.homeSwingDebug and C.homeSwingDebug()))
    say("wand shot="..tostring(C.wandShot and (GetTime()-C.wandShot.at)).." casts="..table.concat(C.lastCast or {},","))
end
local function extras()
    local out={}
    out[#out+1]=smartAttack()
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
-- the ranks of one spell: Highest (follows new ranks), then each rank
local function rankChoices(a)
    local out={{t="back",name="< All spells",icon="Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Up"},
        {t="spell",v=a.v,name=a.name.." (highest)",icon=a.icon}}
    for i=#a.ranks,1,-1 do
        local r=a.ranks[i]
        out[#out+1]={t="spell",v=r.id,pin=true,name=a.name.." ("..(r.sub~="" and r.sub or ("#"..i))..")",icon=a.icon}
    end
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
    if a.t=="spell" and a.pin then
        local sub=rankText(a.v)
        return (spellName(a.v) or "Spell")..(sub~="" and (" ("..sub..")") or "")
    end
    if C.padTitle then local ok,t=pcall(C.padTitle,a); if ok and t and t~="" then return t end end
    if a.name then return a.name end
    if a.t=="spell" then return spellName(a.v) or "Spell" end
    return a.t or ""
end

---------------------------------------------------------------------------
-- Building blocks
---------------------------------------------------------------------------
local function fill(f,r,g,b) return C.fill(f,r,g,b) end
local function iconButton(parent,size,round)
    local b=CreateFrame("Button",nil,parent)
    b:SetSize(size,size)
    b:RegisterForClicks("AnyUp")
    b.bg=fill(b,.13,.16,.2)
    b.icon=b:CreateTexture(nil,"ARTWORK")
    b.icon:SetPoint("TOPLEFT",2,-2); b.icon:SetPoint("BOTTOMRIGHT",-2,2)
    b.icon:SetTexCoord(.08,.92,.08,.92)
    if round and b.CreateMaskTexture and b.icon.AddMaskTexture then
        local m=b:CreateMaskTexture()
        m:SetTexture("Interface/CharacterFrame/TempPortraitAlphaMask","CLAMPTOBLACKADDITIVE","CLAMPTOBLACKADDITIVE")
        m:SetAllPoints(b.icon); b.icon:AddMaskTexture(m)
    end
    b.sel=b:CreateTexture(nil,"OVERLAY"); b.sel:SetAllPoints(b); b.sel:SetColorTexture(.91,.76,.29,.35); b.sel:Hide()
    b.key=C.label(b,10,{.78,.85,.9}); b.key:SetFont(STANDARD_TEXT_FONT,10,"OUTLINE"); b.key:SetPoint("TOPLEFT",1,-1)
    return b
end
local function textButton(parent,label,w,h,fn)
    local b,bg,l=C.button(parent,label,w,h,fn)
    l:SetFont(STANDARD_TEXT_FONT,12,"")
    return b,bg,l
end
local function lit(bg,on) if on then bg:SetColorTexture(.13,.27,.35,1) else bg:SetColorTexture(.105,.13,.16,1) end end
local function notice(msg) binds.msg=msg end

-- where each button sits in the controller picture (centre x, y)
local PIC={Up={-1,0,-1},Down={-1,0,1},Left={-1,-1,0},Right={-1,1,0},Y={1,0,-1},A={1,0,1},X={1,-1,0},B={1,1,0}}
local SHOULDERS={"L3","LB","SE","ST","RB","R3"}

---------------------------------------------------------------------------
-- Panel: main view (sets, controller, the button's card) and the picker
---------------------------------------------------------------------------
function binds:build(frame)
    self.main=CreateFrame("Frame",nil,frame); self.main:SetAllPoints(frame)
    self.picker=CreateFrame("Frame",nil,frame); self.picker:SetAllPoints(frame); self.picker:Hide()
    self.undo={}
    local m=self.main
    -- sets down the left, with how many binds each has
    self.setRows={}
    for i=1,12 do
        local b,bg,l=textButton(m,"",128,22,function() local s=self.setRowsData and self.setRowsData[i]; if s then self.set=s; C.refresh() end end)
        b:SetPoint("TOPLEFT",0,-(i-1)*24)
        l:ClearAllPoints(); l:SetPoint("LEFT",6,0); l:SetJustifyH("LEFT"); l:SetFont(STANDARD_TEXT_FONT,11,"")
        b.count=C.label(b,11,{.62,.69,.75}); b.count:SetPoint("RIGHT",-6,0)
        self.setRows[i]={b=b,bg=bg,l=l}
    end
    self.undoBtn=textButton(m,"Undo",128,24,function() self:undoLast() end)
    self.undoBtn:SetPoint("TOPLEFT",0,-12*24-4)
    -- the binds every character shares
    self.shareBtn=textButton(m,"Shared setup",128,24,function() self.sharing=true; self.sure=nil; C.refresh() end)
    self.shareBtn:SetPoint("TOPLEFT",0,-13*24-8)
    self:buildShare(frame)
    -- layers along the top
    self.layerBtns={}
    for i,l in ipairs(LAYERS) do
        local b,bg=textButton(m,l[2],62,22,function() self.layer=l[1]; C.refresh() end)
        b:SetPoint("TOPLEFT",138+(i-1)*66,0)
        self.layerBtns[l[1]]=bg
    end
    self.hint=C.label(m,10,{.62,.69,.75}); self.hint:SetPoint("TOPLEFT",404,-6); self.hint:SetText("faded: the game's own")
    -- the controller picture
    self.keys={}
    local function place(key,x,y,size)
        local b=iconButton(m,size,true)
        b:SetPoint("CENTER",m,"TOPLEFT",x,y)
        b.key:SetText(KEYNAME[key] or key)
        b:SetScript("OnClick",function() self:tapKey(key) end)
        self.keys[key]=b
    end
    for key,p in pairs(PIC) do
        local cx=p[1]<0 and 230 or 430
        -- (Up / Y on top: y grows downward as a negative offset)
        place(key,cx+p[2]*40,-88-p[3]*38,34)
    end
    for i,key in ipairs(SHOULDERS) do place(key,170+(i-1)*52+(i>3 and 32 or 0),-170,30) end
    -- the selected button's card
    local card=CreateFrame("Frame",nil,m)
    card:SetPoint("TOPLEFT",138,-194); card:SetPoint("BOTTOMRIGHT",m,"BOTTOMRIGHT",0,0)
    fill(card,.07,.1,.125)
    self.card=card
    self.cIcon=iconButton(card,44,false); self.cIcon:SetPoint("TOPLEFT",8,-8); self.cIcon:EnableMouse(false)
    self.cTitle=C.label(card,14,{.92,.95,.98}); self.cTitle:SetPoint("TOPLEFT",60,-9); self.cTitle:SetJustifyH("LEFT")
    self.cWhat=C.label(card,12,{.75,.8,.84}); self.cWhat:SetPoint("TOPLEFT",60,-29); self.cWhat:SetWidth(370); self.cWhat:SetJustifyH("LEFT")
    self.cAlso=C.label(card,11,{.62,.69,.75}); self.cAlso:SetPoint("TOPLEFT",8,-60); self.cAlso:SetWidth(420); self.cAlso:SetJustifyH("LEFT")
    if self.cAlso.SetMaxLines then self.cAlso:SetMaxLines(2) end
    self.cMsg=C.label(card,11,{.88,.75,.35}); self.cMsg:SetPoint("TOPLEFT",8,-90); self.cMsg:SetWidth(420); self.cMsg:SetJustifyH("LEFT")
    local acts={{"Change",function() self:openPicker() end},{"Move",function() self:startMove() end},
        {"Rank",function() self:openPicker(true) end},{"Clear",function() self:clearKey() end}}
    self.actBg={}
    for i,a in ipairs(acts) do
        local b,bg=textButton(card,a[1],100,30,a[2])
        b:SetPoint("BOTTOMLEFT",8+(i-1)*106,8)
        if a[1]=="Clear" then bg:SetColorTexture(.23,.12,.13,1) end
        self.actBg[a[1]]=bg
    end
    -- the picker: categories, groups, a grid of icons with names
    local p=self.picker
    self.back=textButton(p,"< Back",76,24,function() self:closePicker() end); self.back:SetPoint("TOPLEFT",0,0)
    self.catBtns={}
    for i,c in ipairs(CATS) do
        local b,bg=textButton(p,c[2],78,24,function() self.cat=c[1]; self.group=nil; self.offset=0; self.rankOf=nil; C.refresh() end)
        b:SetPoint("TOPLEFT",84+(i-1)*82,0)
        self.catBtns[c[1]]=bg
    end
    self.pTitle=C.label(p,12,{.88,.75,.35}); self.pTitle:SetPoint("TOPLEFT",416,-6); self.pTitle:SetWidth(160); self.pTitle:SetJustifyH("LEFT")
    self.groupRows={}
    for i=1,11 do
        local b,bg,l=textButton(p,"",112,22,function() local g=self.groupData and self.groupData[i]; if g then self.group=g; self.offset=0; C.refresh() end end)
        b:SetPoint("TOPLEFT",0,-30-(i-1)*24)
        l:SetFont(STANDARD_TEXT_FONT,11,"")
        self.groupRows[i]={b=b,bg=bg,l=l}
    end
    self.cells={}
    local CW,CH=64,62
    for i=1,28 do
        local col,row=(i-1)%7,math.floor((i-1)/7)
        local b=iconButton(p,40,false)
        b:SetPoint("TOPLEFT",120+col*CW+12,-30-row*CH)
        b.name=C.label(p,10,{.86,.9,.93}); b.name:SetPoint("TOP",b,"BOTTOM",0,-2); b.name:SetWidth(CW-2)
        if b.name.SetMaxLines then b.name:SetMaxLines(1) end
        local index=i
        b:SetScript("OnClick",function() self:pick(index) end)
        self.cells[i]=b
    end
    self.pPrev=textButton(p,"Prev",60,24,function() self.offset=math.max(0,(self.offset or 0)-28); C.refresh() end)
    self.pPrev:SetPoint("BOTTOMLEFT",120,0)
    self.pNext=textButton(p,"Next",60,24,function() self.offset=(self.offset or 0)+28; C.refresh() end)
    self.pNext:SetPoint("BOTTOMLEFT",184,0)
    self.pMsg=C.label(p,11,{.75,.8,.84}); self.pMsg:SetPoint("BOTTOMLEFT",252,6); self.pMsg:SetWidth(320); self.pMsg:SetJustifyH("LEFT")
end

-- Shared binds: what this character would share, saving it, and taking it
function binds:buildShare(frame)
    local s=CreateFrame("Frame",nil,frame); s:SetAllPoints(frame); s:Hide()
    self.share=s
    textButton(s,"< Back",76,24,function() self.sharing=false; self.sure=nil; C.refresh() end):SetPoint("TOPLEFT",0,0)
    local title=C.label(s,14,{.92,.95,.98}); title:SetPoint("TOPLEFT",90,-5); title:SetText("Shared setup")
    local function text(y,h,size,color)
        local t=C.label(s,size,color); t:SetPoint("TOPLEFT",0,y); t:SetWidth(570); t:SetHeight(h)
        t:SetJustifyH("LEFT"); if t.SetJustifyV then t:SetJustifyV("TOP") end
        return t
    end
    self.sInfo=text(-36,34,12,{.75,.8,.84})
    self.sList=text(-76,150,11,{.62,.69,.75})
    self.sMsg=text(-232,30,12,{.88,.75,.35})
    local function act(label,x,w,fn)
        local b,bg,l=textButton(s,label,w,32,function()
            if combat() then self.sMsgText="Leave combat to change binds." else fn() end
            C.refresh()
        end)
        b:SetPoint("TOPLEFT",x,-268)
        return b,bg,l
    end
    act("Save from this character",0,190,function()
        self.sure=nil
        C.saveLook()
        self.sMsgText=C.pad.makeDefault().." binds, the cards and the screen settings saved. Your other characters get the binds when they log in."
    end)
    act("Fill empty buttons",198,160,function() self:takeDefault("fill") end)
    local _,bg,l=act("Replace all my binds",366,190,function()
        if self.sure then self:takeDefault("replace") else self.sure=true end
    end)
    bg:SetColorTexture(.23,.12,.13,1)
    self.sReplace=l
    local cards=act("Use the shared cards and screen settings",0,358,function()
        self.sure=nil
        self.sMsgText=C.takeLook() and "Cards and screen settings put on." or "None saved yet: save from a character first."
        if C.hideGameFrames then C.hideGameFrames() end
        if C.syncGameCastbar then C.syncGameCastbar() end
    end)
    cards:SetPoint("TOPLEFT",0,-308)
end
function binds:takeDefault(mode)
    local P=C.pad
    self.sure=nil
    local before=P.copy(P.profile().sets)
    local ok,n=P.loadDefault(mode)
    if not ok then self.sMsgText="Nothing saved yet." return end
    self.undo[#self.undo+1]={sets=before}
    P.apply()
    self.sMsgText=(mode=="fill" and n==0) and "Nothing to fill: you have them all." or n.." binds put on. Undo is on the Binds page."
end
function binds:refreshShare()
    local P=C.pad
    local d=P.defaultInfo()
    self.sInfo:SetText(d and ("Saved from "..tostring(d.from)..(d.class and (" ("..d.class:sub(1,1)..d.class:sub(2):lower()..")") or "")..(d.time and (", "..d.time) or "")..". New characters start with these binds, cards and screen settings; class spells never carry over.")
        or "Nothing saved yet. Save from the character whose radars, Auto Run, Hearthstone and so on every character should have.")
    local lines={}
    if d then
        for _,set in ipairs({"base","friendly","hostile","holdlb","holdrb","lbrb"}) do
            local parts={}
            for _,key in ipairs(P.ORDER) do
                for _,l in ipairs(LAYERS) do
                    local a=P.get(d.profile,set,key,l[1])
                    if a then parts[#parts+1]=(l[1]=="bare" and "" or l[2].." + ")..(KEYNAME[key] or key).." "..titleOf(a) end
                end
            end
            if #parts>0 then lines[#lines+1]="|cffe8c24a"..setName(set).."|r  "..table.concat(parts,",  ") end
        end
    end
    self.sList:SetText(table.concat(lines,"\n"))
    self.sReplace:SetText(self.sure and "Tap again to replace" or "Replace all my binds")
    self.sMsg:SetText(self.sMsgText or (self.sure and "This character's own spells go off its buttons too." or ""))
    self.sMsgText=nil
end

-- What an empty place does: the next set's bind, else the game's own
-- action. (A hold set has nothing behind it.)
local function behind(p,set,key,layer)
    local P=C.pad
    if not (p and P and P.order) or set:match("^hold") or set=="lbrb" then return end
    local form=set:match("^form:(.+)$") or set:match("^hostile:(.+)$") or "none"
    local cond=set=="friendly" and "F" or set:match("^hostile") and "H" or "N"
    local past=false
    for _,s in ipairs(P.order(cond,form)) do
        if past then
            local a=P.get(p,s,key,layer)
            if a then return a.t~="clear" and a or nil,s end
        elseif s==set then past=true end
    end
    local ok,a=pcall(C.gameAction,key,layer,form)
    return ok and a or nil,"game"
end
local function draw(tex,a)
    tex:SetTexCoord(.08,.92,.08,.92)
    if a and a.art and a.art.atlas then tex:SetAtlas(a.art.atlas)
    elseif a and a.art then
        tex:SetTexture(a.art.file)
        local c=a.art.coords
        if c and #c==8 then tex:SetTexCoord(unpack(c)) end
    elseif a and a.native then tex:SetTexture(a.icon)
    else tex:SetTexture(a and (iconOf(a) or "Interface/Icons/INV_Misc_QuestionMark") or nil) end
end
local function nameOf(a) return a.native and (a.name~="" and a.name or "the game's action") or titleOf(a) end

local function bindAt(p,at) return C.pad.get(p,at.set,at.key,at.layer) end
-- The game's own spell (item, macro) showing on an empty place, if it's
-- on the bar itself there
local function onGameBar(p,at)
    if bindAt(p,at) then return end
    local g,where=behind(p,at.set,at.key,at.layer)
    return where=="game" and g and g.slot and g or nil
end
-- everything as it is now, for Undo: the binds, and game bar slots emptied
function binds:remember(what)
    local u={sets=C.pad.copy(C.pad.profile().sets),what=what,slots={}}
    self.undo[#self.undo+1]=u
    if #self.undo>30 then table.remove(self.undo,1) end
    return u
end
-- Takes an action off the game's bar
local function emptySlot(slot,u)
    local kind,id=GetActionInfo(slot)
    local ok=pcall(function() ClearCursor(); PickupAction(slot); ClearCursor() end)
    ok=ok and not HasAction(slot)
    if ok then u.slots[#u.slots+1]={slot=slot,kind=kind,id=id} end
    return ok
end
local function fillSlot(s)
    pcall(function()
        ClearCursor()
        if s.kind=="spell" then ((C_Spell and C_Spell.PickupSpell) or PickupSpell)(s.id)
        elseif s.kind=="item" then ((C_Item and C_Item.PickupItem) or PickupItem)(s.id)
        elseif s.kind=="macro" then PickupMacro(s.id) end
        if GetCursorInfo() then PlaceAction(s.slot) end
        ClearCursor()
    end)
end
local function later() if C_Timer then C_Timer.After(.4,function() C.refresh() end) end end
-- the layer shown: a trigger held on the controller wins while it's held
function binds:shownLayer()
    local P=C.pad
    if P and P.applied and C.padHeldLayer then
        local ok,l=pcall(C.padHeldLayer,P.applied)
        if ok and l and l~="bare" then return l end
    end
    return self.layer
end
local function keyName(key) return KEYNAME[key] or key end
local function layerName(l) for _,x in ipairs(LAYERS) do if x[1]==l then return x[2] end end return l end
function binds:put(set,key,layer,action)
    local P=C.pad
    if not (P and P.put and P.profile) then return end
    local old=P.get(P.profile(),set,key,layer)
    self.undo[#self.undo+1]={set=set,key=key,layer=layer,old=old}
    if #self.undo>30 then table.remove(self.undo,1) end
    P.put(P.profile(),set,key,layer,action)
    if P.apply then P.apply() end
end
function binds:undoLast()
    if combat() then return notice("Leave combat to change binds.") end
    local u=table.remove(self.undo)
    if not u then notice("Nothing to undo.") C.refresh() return end
    local P=C.pad
    if u.sets then
        P.profile().sets=u.sets
        for _,sl in ipairs(u.slots or {}) do fillSlot(sl) end
        P.apply()
        notice("Undone: "..(u.what or "the shared binds"))
        later()
        C.refresh()
        return
    end
    P.put(P.profile(),u.set,u.key,u.layer,u.old)
    if P.apply then P.apply() end
    notice("Undone: "..keyName(u.key).." "..setName(u.set))
    C.refresh()
end
function binds:tapKey(key)
    -- a spell sent here from the Spellbook page: it goes on this button
    if self.pending then
        local a=self.pending
        self.pending=nil
        if combat() then notice("Leave combat to change binds.") C.refresh() return end
        local layer=self:shownLayer()
        self:put(self.set,key,layer,{t=a.t,v=a.v,pin=a.pin or nil})
        self.key=key
        notice(keyName(key).." · "..layerName(layer)..": "..titleOf(a))
        C.refresh()
        return
    end
    if self.moving then
        local from=self.moving
        self.moving=nil
        local to={set=self.set,key=key,layer=self:shownLayer()}
        if from.set~=to.set or from.key~=key or from.layer~=to.layer then
            if combat() then notice("Leave combat to change binds.") C.refresh() return end
            self:moveBind(from,to)
        end
    end
    self.key=key
    C.refresh()
end
-- one bind to another button, trigger or set; what was there comes back
function binds:moveBind(from,to)
    local P=C.pad
    local p=P.profile()
    local a,b=bindAt(p,from),bindAt(p,to)
    local g=onGameBar(p,from)
    if not a and g then
        local kind,id=GetActionInfo(g.slot)
        if kind=="spell" or kind=="item" then a={t=kind,v=id} end
    end
    if not a then notice("Nothing of its own there to move.") return end
    local u=self:remember("the move")
    -- (its own place on the game's bar is emptied: the spell moved)
    if g then emptySlot(g.slot,u) end
    P.put(p,from.set,from.key,from.layer,b)
    P.put(p,to.set,to.key,to.layer,a)
    P.apply()
    notice(titleOf(a)..": now on "..keyName(to.key).." · "..layerName(to.layer).." · "..setName(to.set)..(b and ", swapped with "..titleOf(b) or ""))
    later()
end
function binds:startMove()
    if not self.key then notice("Tap a button first.") C.refresh() return end
    self.moving={set=self.set,key=self.key,layer=self:shownLayer()}
    C.refresh()
end
function binds:clearKey()
    if not self.key then notice("Tap a button first.") C.refresh() return end
    if combat() then notice("Leave combat to change binds.") C.refresh() return end
    local p=C.pad.profile()
    local at={set=self.set,key=self.key,layer=self:shownLayer()}
    local g=onGameBar(p,at)
    if bindAt(p,at) then
        self:put(at.set,at.key,at.layer,nil)
        notice(keyName(self.key).." cleared (back to the default)")
    elseif g then
        local u=self:remember("the clearing")
        if emptySlot(g.slot,u) then notice(nameOf(g).." taken off the game's bar.")
        else table.remove(self.undo); notice("The game didn't let go of it.") end
        later()
    else
        notice("Nothing of its own here. To block it: Change, Extras, Nothing.")
    end
    C.refresh()
end
function binds:openPicker(rank)
    if not self.key then notice("Tap a button first.") C.refresh() return end
    self.picking=true
    self.cat=self.cat or "spells"
    self.offset=0
    self.rankOf=nil
    if rank then
        -- straight to the rank choice of the spell on this button
        local P=C.pad
        local a=P.get(P.profile(),self.set,self.key,self:shownLayer())
        if a and a.t=="spell" then
            local name=spellName(tonumber(a.v) or 0)
            for _,s in ipairs(spells()) do if s.name==name then self.rankOf=s end end
        end
        if not self.rankOf then self.picking=false; notice("No spell with ranks on this button.") end
    end
    C.refresh()
end
function binds:closePicker() self.picking=false; self.rankOf=nil; C.refresh() end
function binds:pick(i)
    local a=self.entries and self.entries[(self.offset or 0)+i]
    if not a then return end
    if a.t=="back" then self.rankOf=nil; self.offset=0; C.refresh() return end
    if a.t=="spell" and a.ranks and #a.ranks>1 and not self.rankOf then
        self.rankOf=a; self.offset=0; C.refresh() return
    end
    if combat() then self.pMsgText="Leave combat to change binds." C.refresh() return end
    local stored
    if a.t~="remove" then
        stored={t=a.t,v=a.v,name=(a.t=="macro" or a.t=="bind") and a.name or nil,radar=a.radar,
            icon=(a.t=="macro") and a.icon or nil,pin=a.pin or nil}
    end
    local layer=self:shownLayer()
    self:put(self.set,self.key,layer,stored)
    notice(keyName(self.key).." · "..layerName(layer)..": "..(stored and titleOf(stored) or "default"))
    self.picking=false; self.rankOf=nil
    C.refresh()
end

function binds:refresh()
    local P=C.pad
    local p=P and P.profile and P.profile()
    local list=setList()
    local known=false
    for _,s in ipairs(list) do if s==self.set then known=true end end
    if not known then self.set="base" end
    if self.pending then self.sharing=false end
    local sharing=self.sharing and P and P.defaultInfo and true or false
    self.share:SetShown(sharing)
    self.main:SetShown(not self.picking and not sharing); self.picker:SetShown(self.picking and not sharing and true or false)
    if sharing then return self:refreshShare() end
    if self.picking then return self:refreshPicker() end
    -- sets with their bind counts
    self.setRowsData=list
    for i,r in ipairs(self.setRows) do
        local s=list[i]
        if s then
            local n=0
            for _,layers in pairs((p and p.sets[s]) or {}) do for _ in pairs(layers) do n=n+1 end end
            r.l:SetText(setName(s)); r.b.count:SetText(n>0 and n or "")
            lit(r.bg,s==self.set); r.b:Show()
        else r.b:Hide() end
    end
    local layer=self:shownLayer()
    for l,bg in pairs(self.layerBtns) do lit(bg,l==layer) end
    -- the picture: each button's bind in this set and layer
    for key,b in pairs(self.keys) do
        local a=p and P.get(p,self.set,key,layer)
        if a and a.t~="clear" then
            draw(b.icon,a); b.icon:SetAlpha(1); b.bg:SetColorTexture(.13,.16,.2,1)
        elseif a then
            draw(b.icon,nil); b.icon:SetTexture("Interface/Buttons/UI-GroupLoot-Pass-Up"); b.icon:SetAlpha(.8)
        else
            draw(b.icon,(behind(p,self.set,key,layer))); b.icon:SetAlpha(.5); b.bg:SetColorTexture(.08,.1,.12,1)
        end
        b.sel:SetShown(key==self.key or (self.moving and key==self.moving.key and self.set==self.moving.set and layer==self.moving.layer))
    end
    -- the card
    local key=self.key
    if not key then
        self.cTitle:SetText("Tap a button"); self.cWhat:SetText("Its bind in this set and layer shows here.")
        self.cIcon.icon:SetTexture(nil); self.cAlso:SetText("")
    else
        local a=p and P.get(p,self.set,key,layer)
        self.cTitle:SetText(keyName(key).."  ·  "..setName(self.set).."  ·  "..layerName(layer))
        local g,where
        if not a then g,where=behind(p,self.set,key,layer) end
        self.cWhat:SetText(g and nameOf(g).."  |cff7f8a94("..(where=="game" and "on the game's own bar" or "from "..setName(where))..")|r" or a and (a.t=="clear" and "Nothing (the game's own action blocked)" or titleOf(a)..((a.t=="spell" and not a.pin) and " (highest rank)" or ""))
            or "|cff7f8a94Nothing of its own here: the next set, or the game|r")
        draw(self.cIcon.icon,a and a.t~="clear" and a or g)
        -- the same button in the other sets and layers
        local also={}
        for _,s in ipairs(list) do
            for _,l in ipairs(LAYERS) do
                if not (s==self.set and l[1]==layer) then
                    local o=p and P.get(p,s,key,l[1])
                    if o and o.t~="clear" then also[#also+1]=setName(s).." "..l[2]..": "..titleOf(o) end
                end
            end
        end
        self.cAlso:SetText(#also>0 and ("Also on "..keyName(key)..": "..table.concat(also,"  ·  ")) or "")
    end
    local mv=self.moving
    self.cMsg:SetText(self.msg or (mv and "Moving "..keyName(mv.key).." · "..layerName(mv.layer).." · "..setName(mv.set)..": tap where it goes. You can pick another trigger or set first.") or (self.pending and ("Tap the button to put "..titleOf(self.pending).." on.")) or (combat() and "In combat: binds can't change." or ""))
    self.msg=nil
end
function binds:refreshPicker()
    for c,bg in pairs(self.catBtns) do lit(bg,c==self.cat) end
    self.pTitle:SetText("for "..keyName(self.key).." · "..layerName(self:shownLayer()))
    local all
    if self.rankOf then all=rankChoices(self.rankOf)
    else local ok,e=pcall(SOURCES[self.cat]); all=ok and e or {} end
    -- groups: the spellbook's lines (spells), account / character (macros)
    local groups,seen={},{}
    if not self.rankOf then
        for _,a in ipairs(all) do
            if a.group and not seen[a.group] then seen[a.group]=true; groups[#groups+1]=a.group end
        end
    end
    self.groupData=groups
    if self.group and not seen[self.group] then self.group=nil end
    for i,r in ipairs(self.groupRows) do
        local g=groups[i]
        if g then r.l:SetText(g); lit(r.bg,g==self.group); r.b:Show() else r.b:Hide() end
    end
    local entries={}
    for _,a in ipairs(all) do if not self.group or a.group==self.group or a.t=="back" then entries[#entries+1]=a end end
    self.entries=entries
    if (self.offset or 0)>=#entries then self.offset=0 end
    for i,b in ipairs(self.cells) do
        local a=entries[(self.offset or 0)+i]
        if a then
            b.icon:SetTexture(iconOf(a) or "Interface/Icons/INV_Misc_QuestionMark")
            b.name:SetText(titleOf(a)); b:Show(); b.name:Show()
        else b:Hide(); b.name:Hide() end
    end
    self.pPrev:SetShown((self.offset or 0)>0)
    self.pNext:SetShown((self.offset or 0)+#self.cells<#entries)
    self.pMsg:SetText(self.pMsgText or (self.rankOf and "Highest follows new ranks; a rank stays fixed." or ""))
    self.pMsgText=nil
end

---------------------------------------------------------------------------
-- A new rank learned: offer to put it where an older rank sits (binds
-- fixed to a rank, and the game's own action bars). Binds left on
-- "highest" follow new ranks by themselves.
---------------------------------------------------------------------------
local function olderRanks(newId)
    local name=spellName(newId)
    if not name then return end
    local P=C.pad
    local found={binds={},slots={}}
    local p=P and P.profile and P.profile()
    if p then
        for set,keys in pairs(p.sets or {}) do
            for key,layers in pairs(keys) do
                for layer,a in pairs(layers) do
                    if a.t=="spell" and a.pin and tonumber(a.v)~=newId and spellName(tonumber(a.v))==name then
                        found.binds[#found.binds+1]=a
                    end
                end
            end
        end
    end
    for slot=1,180 do
        local kind,id=GetActionInfo(slot)
        if kind=="spell" and C.number(id) and id~=newId and spellName(id)==name then found.slots[#found.slots+1]=slot end
    end
    if #found.binds==0 and #found.slots==0 then return end
    return found,name
end
local pending={}
local function replaceRanks(newId,found)
    if combat() then pending[newId]=found return end
    for _,a in ipairs(found.binds) do a.v=newId end
    local pickup=(C_Spell and C_Spell.PickupSpell) or PickupSpell
    for _,slot in ipairs(found.slots) do
        pcall(function()
            ClearCursor(); pickup(newId); PlaceAction(slot); ClearCursor()
        end)
    end
    local P=C.pad
    if P and P.apply and #found.binds>0 then P.apply() end
    C.refresh()
end
-- (only our own key is added: assigning the StaticPopupDialogs global
-- itself taints every game popup and, through them, the gamepad UI)
StaticPopupDialogs.THORCOMPANION_NEWRANK={
    text="You learned %s.\nUse it in place of the older rank (%s)?",
    button1=YES or "Yes",button2=NO or "No",
    OnAccept=function(_,data) if data then replaceRanks(data.id,data.found) end end,
    timeout=0,whileDead=true,hideOnEscape=true,preferredIndex=3,
}
local function offer(newId)
    local found,name=olderRanks(newId)
    if not found then return end
    local sub=rankText(newId)
    local where={}
    if #found.binds>0 then where[#where+1]=#found.binds.." controller bind"..(#found.binds>1 and "s" or "") end
    if #found.slots>0 then where[#where+1]=#found.slots.." action bar slot"..(#found.slots>1 and "s" or "") end
    StaticPopup_Show("THORCOMPANION_NEWRANK",name..(sub~="" and (" ("..sub..")") or ""),table.concat(where,", "),{id=newId,found=found})
end
local learn=CreateFrame("Frame")
for _,e in ipairs({"LEARNED_SPELL_IN_TAB","LEARNED_SPELL_IN_SKILL_LINE","PLAYER_REGEN_ENABLED"}) do pcall(learn.RegisterEvent,learn,e) end
learn:SetScript("OnEvent",function(_,event,id)
    if event=="PLAYER_REGEN_ENABLED" then
        for newId,found in pairs(pending) do pending[newId]=nil; replaceRanks(newId,found) end
        return
    end
    id=C.number(id)
    -- (just after learning, the spellbook may not list it yet)
    if id then C_Timer.After(.5,function() pcall(offer,id) end) end
end)
-- (shown inside the Settings tab)
C.bindsPanel=binds
C.bindsSpells=spells
-- the Spellbook page hands a spell over: Settings > Binds, then a tap on
-- a button puts it there
function C.bindSpell(a)
    binds.pending=a
    binds.picking=false
    if C.settingsPanel then C.settingsPanel.view="binds" end
    if C.selectPage then C.selectPage("settings") end
end
