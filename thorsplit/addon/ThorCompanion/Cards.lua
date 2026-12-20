-- Cards on Home's pad panel: a 150-pixel card on the left and / or right
-- (the D-pad / face buttons slide toward the middle to make room) or one
-- 300-pixel card in the middle (both crosses slide out to the edges).
-- A card shows only while it has something to show (a pet, a target);
-- otherwise its cross slides back.
-- /thorcompanion card <left|right|center> <pet|target|none>
local _,C=...
local CARDS={}        -- id -> {title, build(parent,w,h), active(), update(obj), secure}
local ORDER={}
local function register(id,def) CARDS[id]=def; ORDER[#ORDER+1]=id end
C.registerCard=register

local SLOT={left={x=4,w=150},right={x=422,w=150},center={x=138,w=300}}
local H=148
local function combat() return InCombatLockdown and InCombatLockdown() end
local function settings()
    C.db.cards=C.db.cards or {left="pet",right="target",center="none"}
    return C.db.cards
end

---------------------------------------------------------------------------
-- Shared bits
---------------------------------------------------------------------------
local function statusBar(parent,r,g,b)
    local f=CreateFrame("StatusBar",nil,parent)
    f:SetStatusBarTexture("Interface/Buttons/WHITE8X8")
    f:SetStatusBarColor(r,g,b,1); f:SetMinMaxValues(0,1); f:SetValue(0)
    C.fill(f,.15,.19,.23)
    return f
end
local function text(parent,size,color)
    local t=C.label(parent,size,color)
    t:SetJustifyH("LEFT")
    if t.SetWordWrap then t:SetWordWrap(false) end
    return t
end
-- unit values go straight to the bars: in combat the game may hand
-- addons numbers they can't read, which bars still take
local function unitBar(bar,value,max)
    pcall(bar.SetMinMaxValues,bar,0,max or 1)
    pcall(bar.SetValue,bar,value or 0)
end
local function difficulty(level)
    local fn=GetQuestDifficultyColor or GetDifficultyColor
    local ok,c=pcall(fn or function() end,level or 1)
    if ok and type(c)=="table" and c.r then return c.r,c.g,c.b end
    return 1,.82,0
end

---------------------------------------------------------------------------
-- Pet card: portrait, name, level, happiness, health and power, the pet
-- bar's commands, stances and abilities as touch buttons (the game's own
-- pet actions; they work in combat). Shown by the game while a pet is out.
---------------------------------------------------------------------------
local PETROWS={{1,2,3},{8,9,10},{4,5,6,7}}
register("pet",{title="Pet",secure=true,visibility="[@pet,exists] show; hide",
    active=function() return UnitExists("pet") and true or false end,
    build=function(parent,w,h)
        local f=CreateFrame("Frame","ThorCompanionPetCard",parent,"SecureHandlerStateTemplate")
        f:SetSize(w,h)
        C.fill(f,.085,.115,.15)
        local o={frame=f,buttons={}}
        o.portrait=f:CreateTexture(nil,"ARTWORK")
        o.portrait:SetSize(30,30); o.portrait:SetPoint("TOPLEFT",6,-6)
        o.name=text(f,13,{.92,.95,.98}); o.name:SetPoint("TOPLEFT",42,-6); o.name:SetWidth(w-48)
        o.sub=text(f,11,{.5,.76,.42}); o.sub:SetPoint("TOPLEFT",42,-22); o.sub:SetWidth(w-48)
        o.hp=statusBar(f,.25,.64,.35); o.hp:SetPoint("TOPLEFT",6,-42); o.hp:SetSize(w-12,8)
        o.mp=statusBar(f,.48,.35,.85); o.mp:SetPoint("TOPLEFT",6,-52); o.mp:SetSize(w-12,5)
        local bw=math.floor((w-12-6)/3)
        local y=-64
        for row,slots in ipairs(PETROWS) do
            local n=#slots
            local width=row<3 and bw or math.floor((w-12-(n-1)*4)/n)
            local height=row<3 and 20 or 24
            for i,slot in ipairs(slots) do
                local b=CreateFrame("Button","ThorCompanionPet"..slot,f,"SecureActionButtonTemplate")
                b:SetSize(width,height)
                b:SetPoint("TOPLEFT",6+(i-1)*(width+(row<3 and 3 or 4)),y)
                b:SetAttribute("type","pet"); b:SetAttribute("action",slot)
                b:RegisterForClicks("AnyUp"); b:SetAttribute("useOnKeyDown",false)
                b.bg=C.fill(b,.15,.19,.23)
                b.icon=b:CreateTexture(nil,"ARTWORK"); b.icon:SetPoint("TOPLEFT",1,-1); b.icon:SetPoint("BOTTOMRIGHT",-1,1)
                b.icon:SetTexCoord(.08,.92,.08,.92)
                b.label=C.label(b,11,{.79,.83,.86}); b.label:SetPoint("CENTER")
                b.rim=b:CreateTexture(nil,"OVERLAY"); b.rim:SetAllPoints(b)
                b.rim:SetColorTexture(.91,.76,.29,.35); b.rim:Hide()
                b.slot=slot; b.ability=row==3
                o.buttons[#o.buttons+1]=b
            end
            y=y-height-4
        end
        -- Auto: while it's on, a tap on an ability switches its auto-cast
        -- instead of casting it (a secure switch, so it works in combat;
        -- a hold can't be timed by secure code)
        local auto=CreateFrame("Button","ThorCompanionPetAuto",f,"SecureHandlerClickTemplate")
        auto:SetSize(38,16); auto:SetPoint("TOPRIGHT",-4,-6)
        auto:RegisterForClicks("AnyUp")
        auto.bg=C.fill(auto,.15,.19,.23)
        auto.label=C.label(auto,10,{.79,.83,.86}); auto.label:SetPoint("CENTER"); auto.label:SetText("Auto")
        local n=0
        for _,b in ipairs(o.buttons) do
            if b.ability then n=n+1; auto:SetFrameRef("a"..n,b) end
        end
        auto:SetAttribute("count",n)
        auto:SetAttribute("_onclick",[[
            local on=not self:GetAttribute("on")
            self:SetAttribute("on",on)
            for i=1,(self:GetAttribute("count") or 0) do
                local b=self:GetFrameRef("a"..i)
                if b then b:SetAttribute("type",on and "macro" or "pet") end
            end
        ]])
        o.auto=auto
        o.name:SetWidth(w-48-42)
        return o
    end,
    update=function(o)
        if not UnitExists("pet") then return end
        pcall(SetPortraitTexture,o.portrait,"pet")
        o.name:SetText(C.text(UnitName("pet"),"Pet"))
        local parts={"Lvl "..tostring(C.number(UnitLevel("pet")) or "?")}
        if GetPetHappiness then
            local ok,h=pcall(GetPetHappiness)
            if ok and C.number(h) then parts[#parts+1]=({"Unhappy","Content","Happy"})[h] or nil end
        end
        o.sub:SetText(table.concat(parts," · "))
        unitBar(o.hp,UnitHealth("pet"),UnitHealthMax("pet"))
        unitBar(o.mp,UnitPower("pet"),UnitPowerMax("pet"))
        local autoOn=o.auto and o.auto:GetAttribute("on")
        if o.auto then
            o.auto.bg:SetColorTexture(autoOn and .35 or .15,autoOn and .29 or .19,autoOn and .12 or .23,1)
            o.auto.label:SetTextColor(autoOn and .94 or .79,autoOn and .85 or .83,autoOn and .54 or .86)
        end
        for _,b in ipairs(o.buttons) do
            local ok,name,tex,isToken,isActive,autoAllowed,autoOn=pcall(GetPetActionInfo,b.slot)
            if ok and name then
                if isToken then name=_G[name] or name; tex=_G[tex] or tex end
                if b.ability then
                    b.icon:SetTexture(tex); b.icon:Show(); b.label:SetText("")
                    -- (what a tap does in Auto mode: its name, set out of combat)
                    if not InCombatLockdown() and autoAllowed and b.autoName~=name then
                        b.autoName=name
                        b:SetAttribute("macrotext","/petautocasttoggle "..tostring(name))
                    end
                else
                    b.icon:Hide()
                    local short=tostring(name or ""):gsub("ressive$","r."):gsub("ensive$","."):gsub("ssive$","ss.")
                    b.label:SetText(short)
                end
                local lit=(C.readable(isActive) and isActive) or (C.readable(autoOn) and autoOn)
                b.rim:SetShown(lit and true or false)
                if isActive and not b.ability then b.bg:SetColorTexture(.35,.29,.12,1) else b.bg:SetColorTexture(.15,.19,.23,1) end
            else
                b.icon:Hide(); b.label:SetText(""); b.rim:Hide(); b.bg:SetColorTexture(.11,.14,.17,1)
            end
        end
    end,
})

---------------------------------------------------------------------------
-- Target card: name and level, health, its cast, your debuffs on it with
-- their time, and combo points (rogue, cat form).
---------------------------------------------------------------------------
register("target",{title="Target",
    active=function() return UnitExists("target") and true or false end,
    build=function(parent,w,h)
        local f=CreateFrame("Frame",nil,parent)
        f:SetSize(w,h)
        C.fill(f,.085,.115,.15)
        local o={frame=f,auras={}}
        o.name=text(f,13,{.92,.95,.98}); o.name:SetPoint("TOPLEFT",6,-6); o.name:SetWidth(w-12)
        o.hp=statusBar(f,.75,.27,.22); o.hp:SetPoint("TOPLEFT",6,-24); o.hp:SetSize(w-12,10)
        o.cast=statusBar(f,.79,.54,.18); o.cast:SetPoint("TOPLEFT",6,-40); o.cast:SetSize(w-12,8)
        o.castText=text(f,11,{.85,.7,.35}); o.castText:SetPoint("TOPLEFT",6,-50); o.castText:SetWidth(w-12)
        local n=math.max(4,math.floor((w-12)/32))
        for i=1,n do
            local a=CreateFrame("Frame",nil,f)
            a:SetSize(28,28); a:SetPoint("TOPLEFT",6+(i-1)*32,-68)
            a.icon=a:CreateTexture(nil,"ARTWORK"); a.icon:SetAllPoints(a); a.icon:SetTexCoord(.08,.92,.08,.92)
            a.cd=CreateFrame("Cooldown",nil,a,"CooldownFrameTemplate"); a.cd:SetAllPoints(a)
            if a.cd.SetHideCountdownNumbers then a.cd:SetHideCountdownNumbers(false) end
            a:Hide()
            o.auras[i]=a
        end
        -- combo points: one bar split in five (a count the addon can't
        -- read in combat still fills it)
        o.combo=CreateFrame("StatusBar",nil,f)
        o.combo:SetStatusBarTexture("Interface/Buttons/WHITE8X8")
        o.combo:SetStatusBarColor(.91,.69,.24,1); o.combo:SetMinMaxValues(0,5)
        o.combo:SetPoint("TOPLEFT",6,-104); o.combo:SetSize(w-12,10)
        C.fill(o.combo,.15,.19,.23)
        for i=1,4 do
            local d=o.combo:CreateTexture(nil,"OVERLAY"); d:SetColorTexture(.085,.115,.15,1)
            d:SetSize(2,10); d:SetPoint("LEFT",o.combo,"LEFT",(w-12)*i/5-1,0)
        end
        o.comboLabel=text(f,10,{.62,.69,.75}); o.comboLabel:SetPoint("TOPLEFT",6,-117); o.comboLabel:SetText("Combo points")
        return o
    end,
    update=function(o)
        if not UnitExists("target") then return end
        local level=C.number(UnitLevel("target"))
        local r,g,b=difficulty(level and level>0 and level or 99)
        o.name:SetText(string.format("%s |cff%02x%02x%02x%s|r",C.text(UnitName("target"),"Target"),r*255,g*255,b*255,
            (level and level>0) and level or "??"))
        unitBar(o.hp,UnitHealth("target"),UnitHealthMax("target"))
        -- its cast (or channel)
        local name,_,_,start,finish=UnitCastingInfo("target")
        if not name then name,_,_,start,finish=UnitChannelInfo("target") end
        if name then
            pcall(o.cast.SetMinMaxValues,o.cast,start,finish)
            pcall(o.cast.SetValue,o.cast,GetTime()*1000)
            o.castText:SetText(C.text(name)); o.cast:Show()
        else o.cast:Hide(); o.castText:SetText("") end
        -- your debuffs on it
        local get=C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
        local shown=0
        for i=1,40 do
            if shown>=#o.auras or not get then break end
            local ok,a=pcall(get,"target",i,"HARMFUL|PLAYER")
            if not ok or not a then break end
            shown=shown+1
            local f=o.auras[shown]
            pcall(f.icon.SetTexture,f.icon,a.icon)
            pcall(f.cd.SetCooldown,f.cd,(a.expirationTime or 0)-(a.duration or 0),a.duration or 0)
            f:Show()
        end
        for i=shown+1,#o.auras do o.auras[i]:Hide() end
        -- combo points for a rogue or a cat
        local _,class=UnitClass("player")
        local cat=C.pad and C.pad.currentForm and C.pad.currentForm()=="cat"
        local want=class=="ROGUE" or cat
        o.combo:SetShown(want and true or false); o.comboLabel:SetShown(want and true or false)
        if want then
            local cp=GetComboPoints and GetComboPoints("player","target")
            if cp==nil and Enum and Enum.PowerType then cp=UnitPower("player",Enum.PowerType.ComboPoints) end
            pcall(o.combo.SetValue,o.combo,cp or 0)
        end
    end,
})

---------------------------------------------------------------------------
-- Unit buttons (party, raid): a tap targets the member; secure, so they
-- work in combat; each shows only while its unit exists.
---------------------------------------------------------------------------
local CLASSCOL=RAID_CLASS_COLORS or {}
local function unitButton(parent,name,unit,w,h,small)
    local b=CreateFrame("Button",name,parent,"SecureActionButtonTemplate")
    b:SetSize(w,h)
    b:SetAttribute("type","target"); b:SetAttribute("unit",unit)
    b:RegisterForClicks("AnyUp"); b:SetAttribute("useOnKeyDown",false)
    C.fill(b,.11,.14,.17)
    b.hp=CreateFrame("StatusBar",nil,b)
    b.hp:SetStatusBarTexture("Interface/Buttons/WHITE8X8")
    b.hp:SetPoint("TOPLEFT",1,-1); b.hp:SetPoint("BOTTOMRIGHT",-1,1)
    b.hp:SetMinMaxValues(0,1); b.hp:SetValue(0)
    b.hp:SetStatusBarColor(.2,.5,.3,.85)
    b.name=C.label(b.hp,small and 9 or 12,{.95,.97,1})
    b.name:SetPoint(small and "CENTER" or "LEFT",small and 0 or 5,0)
    if b.name.SetWordWrap then b.name:SetWordWrap(false) end
    b.name:SetWidth(w-(small and 2 or 10))
    b.name:SetJustifyH(small and "CENTER" or "LEFT")
    b.status=C.label(b.hp,small and 8 or 10,{1,.55,.5}); b.status:SetPoint(small and "BOTTOM" or "RIGHT",small and 0 or -5,small and 1 or 0)
    b.unit=unit
    RegisterStateDriver(b,"visibility","[@"..unit..",exists] show; hide")
    return b
end
local function paintUnit(b,short)
    local u=b.unit
    if not UnitExists(u) then return end
    local n=C.text(UnitName(u),"?")
    if short then n=n:sub(1,6) end
    b.name:SetText(n)
    local _,class=UnitClass(u)
    local c=CLASSCOL[class or ""]
    if c then b.hp:SetStatusBarColor(c.r*.75,c.g*.75,c.b*.75,.9) end
    unitBar(b.hp,UnitHealth(u),UnitHealthMax(u))
    local st=""
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost(u) then st="dead"
    elseif UnitIsConnected and not UnitIsConnected(u) then st="off" end
    b.status:SetText(st)
    -- out of reach: dimmed
    local ok,inRange=pcall(UnitInRange,u)
    b:SetAlpha((ok and C.readable(inRange) and inRange==false) and .45 or 1)
end

-- Party card: your party, one row each; tap to target.
register("party",{title="Party",secure=true,visibility="[group:party,nogroup:raid] show; hide",
    active=function() return IsInGroup and IsInGroup() and not (IsInRaid and IsInRaid()) or false end,
    build=function(parent,w,h)
        local f=CreateFrame("Frame","ThorCompanionPartyCard",parent,"SecureHandlerStateTemplate")
        f:SetSize(w,h)
        C.fill(f,.085,.115,.15)
        local o={frame=f,rows={}}
        local rh=math.floor((h-8-3*4)/4)
        for i=1,4 do
            local b=unitButton(f,"ThorCompanionParty"..i,"party"..i,w-8,rh,false)
            b:SetPoint("TOPLEFT",4,-4-(i-1)*(rh+4))
            o.rows[i]=b
        end
        return o
    end,
    update=function(o) for _,b in ipairs(o.rows) do paintUnit(b,false) end end,
})

-- Raid card (experimental, middle only): 40 small cells, 8 x 5.
register("raid",{title="Raid",secure=true,center=true,visibility="[group:raid] show; hide",
    active=function() return IsInRaid and IsInRaid() or false end,
    build=function(parent,w,h)
        local f=CreateFrame("Frame","ThorCompanionRaidCard",parent,"SecureHandlerStateTemplate")
        f:SetSize(w,h)
        C.fill(f,.085,.115,.15)
        local o={frame=f,cells={}}
        local cw,ch=math.floor((w-4-7*2)/8),math.floor((h-4-4*2)/5)
        for i=1,40 do
            local col,row=(i-1)%8,math.floor((i-1)/8)
            local b=unitButton(f,"ThorCompanionRaid"..i,"raid"..i,cw,ch,true)
            b:SetPoint("TOPLEFT",2+col*(cw+2),-2-row*(ch+2))
            o.cells[i]=b
        end
        return o
    end,
    update=function(o) for _,b in ipairs(o.cells) do paintUnit(b,true) end end,
})

-- Cooldowns card: your spells with a long cooldown (20 s or more), the
-- ones cooling down with their swipe, ready ones bright.
local longSpells,longAt
local function longCooldowns()
    if longSpells and longAt and GetTime()-longAt<10 then return longSpells end
    local out,seen={},{}
    local SB=C_SpellBook
    local base=GetSpellBaseCooldown
    local function add(id)
        id=C.number(id)
        if not id or seen[id] or not base then return end
        local ok,ms=pcall(base,id)
        if ok and C.number(ms) and ms>=20000 then
            seen[id]=true
            out[#out+1]=id
        end
    end
    if SB and SB.GetNumSpellBookSkillLines and SB.GetSpellBookItemInfo then
        local bank=Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
        for t=1,(SB.GetNumSpellBookSkillLines() or 0) do
            local line=SB.GetSpellBookSkillLineInfo(t)
            if line and not line.shouldHide then
                local first=C.number(line.itemIndexOffset) or 0
                for i=first+1,first+(C.number(line.numSpellBookItems) or 0) do
                    local ok,info=pcall(SB.GetSpellBookItemInfo,i,bank)
                    if ok and type(info)=="table" and not info.isPassive then add(info.spellID) end
                end
            end
        end
    end
    longSpells,longAt=out,GetTime()
    return out
end
register("cooldowns",{title="Cooldowns",
    active=function() return #longCooldowns()>0 end,
    build=function(parent,w,h)
        local f=CreateFrame("Frame",nil,parent)
        f:SetSize(w,h)
        C.fill(f,.085,.115,.15)
        local o={frame=f,icons={}}
        local size=32
        local per=math.max(1,math.floor((w-8)/(size+4)))
        for i=1,per*4 do
            local a=CreateFrame("Frame",nil,f)
            a:SetSize(size,size)
            a:SetPoint("TOPLEFT",4+((i-1)%per)*(size+4),-4-math.floor((i-1)/per)*(size+4))
            a.icon=a:CreateTexture(nil,"ARTWORK"); a.icon:SetAllPoints(a); a.icon:SetTexCoord(.08,.92,.08,.92)
            a.cd=CreateFrame("Cooldown",nil,a,"CooldownFrameTemplate"); a.cd:SetAllPoints(a)
            a:Hide()
            o.icons[i]=a
        end
        return o
    end,
    update=function(o)
        local list=longCooldowns()
        for i,a in ipairs(o.icons) do
            local id=list[i]
            if id then
                local tex=(C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(id)) or (GetSpellTexture and GetSpellTexture(id))
                a.icon:SetTexture(tex)
                local start,dur
                if C_Spell and C_Spell.GetSpellCooldown then
                    local ok,info=pcall(C_Spell.GetSpellCooldown,id)
                    if ok and type(info)=="table" then start,dur=info.startTime,info.duration end
                elseif GetSpellCooldown then start,dur=GetSpellCooldown(id) end
                if start and dur then pcall(a.cd.SetCooldown,a.cd,start,dur) else a.cd:Clear() end
                a:Show()
            else a:Hide() end
        end
    end,
})

---------------------------------------------------------------------------
-- Slots
---------------------------------------------------------------------------
local built={}      -- card id -> instance
local placed={}     -- card id -> slot it was put in
local function instance(id,dock,slot)
    local def=CARDS[id]
    if not def then return end
    -- (the pet card's buttons are secure: built once, at 150, out of combat)
    local sw=def.secure and 150 or SLOT[slot].w
    local o=built[id]
    if o and o.width~=sw then o.frame:Hide(); o=nil end
    if not o then
        if def.secure and combat() then return end
        o=def.build(dock,sw,H); o.width=sw; built[id]=o; placed[id]=nil
        -- (a secure card is shown and hidden by the game itself, also in combat)
        if def.visibility then RegisterStateDriver(o.frame,"visibility",def.visibility) end
        -- (above the crosses while they slide)
        o.frame:SetFrameLevel(dock:GetFrameLevel()+6)
    end
    if placed[id]~=slot and not (def.secure and combat()) then
        o.frame:ClearAllPoints()
        o.frame:SetPoint("TOPLEFT",dock,"TOPLEFT",SLOT[slot].x+(SLOT[slot].w-sw)/2,-1)
        placed[id]=slot
    end
    return o
end
local function assigned()
    local s=settings()
    if s.center and s.center~="none" and CARDS[s.center] then return {center=s.center} end
    -- (in a group the "in a group" choice, when set, takes the side's place)
    local grouped=IsInGroup and IsInGroup()
    local left=(grouped and s.leftGroup) or s.left
    local right=(grouped and s.rightGroup) or s.right
    local out={}
    if left and left~="none" and CARDS[left] and not CARDS[left].center then out.left=left end
    if right and right~="none" and CARDS[right] and not CARDS[right].center and right~=left then out.right=right end
    return out
end
-- where the crosses go: (D-pad centre, face buttons centre)
function C.cardCrosses()
    if not C.db then return 150,426 end
    local a=assigned()
    local function on(id) return id and CARDS[id] and CARDS[id].active() end
    if a.center then
        if on(a.center) then return 66,510 end
        return 150,426
    end
    return on(a.left) and 222 or 150,on(a.right) and 354 or 426
end
local wait=0
function C.cardsTick(view)
    if not C.db or not view or not view.dock then return end
    local now=GetTime()
    if now<wait then return end
    wait=now+.1
    local a=assigned()
    local inUse={}
    for slot,id in pairs(a) do
        local o=instance(id,view.dock,slot)
        if o then
            inUse[id]=true
            local def=CARDS[id]
            local on=def.active()
            if not def.secure then o.frame:SetShown(on and view.holder:IsShown()) end
            if on then pcall(def.update,o) end
        end
    end
    -- cards not in a slot any more
    for id,o in pairs(built) do
        if not inUse[id] then
            if CARDS[id].secure then
                if not combat() then UnregisterStateDriver(o.frame,"visibility"); o.frame:Hide(); o.parked=true end
            else o.frame:Hide() end
        elseif CARDS[id].secure and o.parked and not combat() then
            RegisterStateDriver(o.frame,"visibility",CARDS[id].visibility); o.parked=nil
        end
    end
end

function C.cardCommand(arg)
    local slot,id=(arg or ""):lower():match("^(%S*)%s*(%S*)$")
    local s=settings()
    if SLOT[slot] and CARDS[id] and CARDS[id].center and slot~="center" then
        print("|cff66ccffThorCompanion|r: the "..id.." card only fits in the middle (card center "..id..")")
        return
    end
    if SLOT[slot] and (id=="none" or CARDS[id]) then
        if combat() then print("|cff66ccffThorCompanion|r: not in combat") return end
        s[slot]=id
        if slot=="center" and id~="none" then print("|cff66ccffThorCompanion|r: the middle card takes the whole panel; left / right are set aside while it's on") end
        print("|cff66ccffThorCompanion|r: "..slot.." card: "..id)
        return
    end
    print("|cff66ccffThorCompanion|r: cards left="..tostring(s.left).." right="..tostring(s.right).." center="..tostring(s.center)
        .."   (/thorcompanion card <left|right|center> <"..table.concat(ORDER,"|").."|none>)")
end
