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
-- where a side's strip goes: on the card's inner edge while the crosses
-- have stepped aside for a card there, else at the dock's outer edge (a
-- strip left where the card was would sit over the face buttons)
local function stripX(side)
    local dcx,fcx=150,426
    if C.cardCrosses then dcx,fcx=C.cardCrosses() end
    if side=="right" then
        if fcx<426 then return SLOT.right.x-6 end
        return SLOT.right.x+SLOT.right.w-18
    end
    if dcx>150 then return SLOT.left.x+SLOT.left.w-12 end
    return SLOT.left.x
end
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
-- A mob's level colour: red 5 or more above you, orange 3-4 above, yellow
-- within 2, green below that, grey once it gives no experience. (The game's
-- GetQuestDifficultyColor is for quests: yellow down to 4 below.)
local LEVELCOL={impossible={1,.1,.1},verydifficult={1,.5,.25},difficult={1,.82,0},standard={.25,.75,.25},trivial={.5,.5,.5}}
local function difficulty(level)
    local fn=UnitEffectiveLevel or UnitLevel
    local ok,mine=pcall(fn,"player")
    mine=ok and C.number(mine)
    if not (mine and level) then return 1,.82,0 end
    local d,kind=level-mine
    if d>=5 then kind="impossible" elseif d>=3 then kind="verydifficult" elseif d>=-2 then kind="difficult"
    else
        -- (how far below still counts: what the game's nameplates ask;
        -- UnitQuestTrivialLevelRange is a level or more shorter here)
        local okR,range=pcall(C_QuestLog and C_QuestLog.GetTrivialRange or function() end)
        range=okR and C.number(range) or math.min(8,4+math.floor(mine/10))
        kind=-d<=range and "standard" or "trivial"
    end
    local c=LEVELCOL[kind]
    return c[1],c[2],c[3]
end
C.levelColor=difficulty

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
                -- (cropped to the button's shape, so a wide button shows the
                -- icon's middle band rather than a stretched icon)
                do
                    local iw,ih=width-2,height-2
                    if iw>=ih then
                        local v=.84*ih/iw
                        b.icon:SetTexCoord(.08,.92,.5-v/2,.5+v/2)
                    else
                        local u=.84*iw/ih
                        b.icon:SetTexCoord(.5-u/2,.5+u/2,.08,.92)
                    end
                end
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
-- their time, and combo points (rogue, cat form). A friendly target: a
-- green bar, and your buffs on it (HoTs...) instead, drawn by the game.
---------------------------------------------------------------------------
local auraContainer,sortMethod -- (below, with the party rows)
local function friendlyTarget()
    local ok,v=pcall(function()
        if not UnitExists("target") then return false end
        if UnitCanAttack("player","target") then return false end
        return UnitIsFriend("player","target") and true or false
    end)
    return ok and v==true
end
-- The tracking "buffs" (Find Herbs...) left out: on yourself they're
-- always there and say nothing.
local TRACKING={}
for _,id in ipairs({2383,2580,2481,1494,5225,19878,19879,19880,19882,19883,19884,19885,5500,5502,43308,
    -- forms (on yourself they're the form you're in, shown on the pads)
    768,5487,9634,783,1066,24858,33891,2645}) do TRACKING[id]=true end
-- Your buffs on a friendly target or your debuffs on an enemy target in
-- combat, with their time (numbers shown), drawn by the game's aura
-- container so it keeps working when combat hides aura APIs.
local function targetAuraContainer(o,w,groupKey,filter,candidateFilters)
    local c=auraContainer(o.frame)
    if not c then return end
    local n=#o.auras
    local opts={maxFrameCount=n,sortMethod=sortMethod("Expiration"),
        layout={elementSpacing=4,groupSpacing=4,elementWidth=28,elementHeight=28,layoutIndex=1},
        initializeFrame=function(slot)
            -- (the layout's element size doesn't reach the slot: 0 wide)
            pcall(slot.SetSize,slot,28,28)
            pcall(slot.EnableMouse,slot,false)
            local icon=slot:CreateTexture(nil,"ARTWORK"); icon:SetAllPoints(); icon:SetTexCoord(.08,.92,.08,.92)
            pcall(slot.SetIcon,slot,icon)
            local okC,cd=pcall(CreateFrame,"Cooldown",nil,slot,"CooldownFrameTemplate")
            if okC and cd then
                cd:SetAllPoints(icon)
                pcall(cd.SetReverse,cd,true); pcall(cd.SetDrawEdge,cd,false); pcall(cd.EnableMouse,cd,false)
                pcall(cd.SetHideCountdownNumbers,cd,false)
                pcall(slot.SetDurationCooldown,slot,cd)
            end
        end}
    if candidateFilters then opts.candidateFilters=candidateFilters end
    local ok=pcall(c.AddAuraGroup,c,groupKey,filter,opts)
    if not ok then pcall(c.Hide,c) return end
    c:ClearAllPoints(); c:SetPoint("TOPLEFT",o.frame,"TOPLEFT",6,-68)
    pcall(c.SetSize,c,w-12,28)
    pcall(c.SetFrameLevel,c,o.frame:GetFrameLevel()+5)
    pcall(c.SetUnit,c,"target")
    c:SetAlpha(0); c:Show()
    return c
end
-- (the same unit token again may be taken as no change: off, then target)
local function retarget(c)
    if not c then return end
    pcall(c.SetUnit,c,nil)
    pcall(c.SetUnit,c,"target")
    if c.UpdateAllAuras then pcall(c.UpdateAllAuras,c) end
end
-- Your debuffs on the target. The "HARMFUL|PLAYER" filter first; if it
-- finds nothing, every debuff checked for its caster; the old UnitAura
-- last. (Logged by /thorcompanion targetauras.)
local function auraAt(unit,i,filter)
    local get=C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    if get then
        local ok,a=pcall(get,unit,i,filter)
        if ok and type(a)=="table" then return a end
        if ok then return nil end
    end
    local ua=UnitAura or UnitDebuff
    if ua then
        local ok,name,icon,count,_,duration,expires,source=pcall(ua,unit,i,filter)
        if ok and name then return {name=name,icon=icon,applications=count,duration=duration,expirationTime=expires,sourceUnit=source} end
    end
end
local function mine(a)
    local ok,yes=pcall(function()
        return a.isFromPlayerOrPlayerPet==true or a.sourceUnit=="player" or a.sourceUnit=="pet"
    end)
    return ok and yes
end
-- By aura instance: the IDs are given out in combat, and each aura's data
-- and its duration object are passed on to the icon and cooldown widgets
-- without being read.
local function byInstance(max,log)
    local U=C_UnitAuras
    if not (U and U.GetUnitAuraInstanceIDs and U.GetAuraDataByAuraInstanceID) then return nil end
    local ok,ids=pcall(U.GetUnitAuraInstanceIDs,"target","HARMFUL|PLAYER")
    if log then log("instanceIDs ok="..tostring(ok).." "..tostring(ok and type(ids)=="table" and #ids or ids)) end
    if not ok or type(ids)~="table" then return nil end
    local out={}
    for _,id in ipairs(ids) do
        if #out>=max then break end
        local okD,a=pcall(U.GetAuraDataByAuraInstanceID,"target",id)
        local okT,icon=false,nil
        if okD and a then okT,icon=pcall(function() return a.icon end) end
        local okR,dur=false,nil
        if U.GetAuraDuration then okR,dur=pcall(U.GetAuraDuration,"target",id) end
        if log then log(("  id data=%s icon=%s duration=%s"):format(tostring(okD and a~=nil),tostring(okT),tostring(okR and dur~=nil))) end
        if okD and a then out[#out+1]={instance=true,icon=okT and icon or nil,durationObject=okR and dur or nil,data=a} end
    end
    return out
end
local durations={}
local function lasts(id)
    if durations[id]~=nil then return durations[id] or nil end
    local d=false
    pcall(function()
        local text=(C_Spell and C_Spell.GetSpellDescription and C_Spell.GetSpellDescription(id)) or (GetSpellDescription and GetSpellDescription(id))
        if not (C.readable(text) and type(text)=="string") then return end
        text=text:lower()
        for _,pat in ipairs({"over (%d+%.?%d*) sec","for up to (%d+%.?%d*) sec","for (%d+%.?%d*) sec","over (%d+%.?%d*) min","for (%d+%.?%d*) min"}) do
            local n=tonumber(text:match(pat))
            if n then d=pat:find("min") and n*60 or n; return end
        end
    end)
    durations[id]=d
    return d or nil
end
local targetCasts,targetEffects={},{}
local function targetIdentity()
    local guid=UnitGUID("target")
    if C.readable(guid) and guid then return guid end
    return "current"
end
local function targetAttackable()
    local ok,attack=pcall(UnitCanAttack,"player","target")
    return ok and C.readable(attack) and attack==true
end
local function isHarmfulSpell(id)
    if not id or (C.padToggle and C.padToggle[id]) then return false end
    local harmFn=(C_Spell and C_Spell.IsSpellHarmful) or IsHarmfulSpell
    if harmFn then
        local ok,harm=pcall(harmFn,id)
        if ok and C.readable(harm) and harm==false then return false end
    end
    return true
end
do
    local f=CreateFrame("Frame")
    f:RegisterUnitEvent("UNIT_SPELLCAST_SENT","player")
    f:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED","player")
    f:RegisterEvent("PLAYER_TARGET_CHANGED")
    f:SetScript("OnEvent",function(_,event,_,a,b)
        if event=="PLAYER_TARGET_CHANGED" then
            targetEffects.current=nil
            return
        end
        if event=="UNIT_SPELLCAST_SENT" then
            -- In combat targetName or UnitName("target") may be secret; only
            -- drop the cast if both are readable and name a different unit.
            if not (C.readable(b) and type(b)=="string") then return end
            if not targetAttackable() then return end
            local tName=C.text(UnitName("target"))
            if C.readable(a) and type(a)=="string" and a~="" and tName~="" and a~=tName then return end
            local now=GetTime()
            for cast,pending in pairs(targetCasts) do
                if now-pending.at>60 then targetCasts[cast]=nil end
            end
            targetCasts[b]={guid=targetIdentity(),at=now}
            return
        end
        local pending=C.readable(a) and type(a)=="string" and targetCasts[a] or nil
        if C.readable(a) and type(a)=="string" then targetCasts[a]=nil end
        if not pending and not targetAttackable() then return end
        local id=C.number(b)
        local duration=id and isHarmfulSpell(id) and lasts(id)
        if not duration then return end
        local guid=(pending and pending.guid) or targetIdentity()
        local effects=targetEffects[guid] or {}
        local texture=C_Spell and C_Spell.GetSpellTexture or GetSpellTexture
        local icon=texture and texture(id)
        if not icon then return end
        effects[id]={estimated=true,icon=icon,start=GetTime(),duration=duration}
        targetEffects[guid]=effects
    end)
end
local function estimatedDebuffs(max)
    local guid=targetIdentity()
    local effects=targetEffects[guid]
    local now,out=GetTime(),{}
    for key,auras in pairs(targetEffects) do
        for id,a in pairs(auras) do
            if a.start+a.duration<=now then auras[id]=nil end
        end
        if not next(auras) then targetEffects[key]=nil end
    end
    for _,a in pairs(effects or {}) do
        if a.start+a.duration>now then out[#out+1]=a end
    end
    table.sort(out,function(a,b) return a.start<b.start end)
    while #out>max do table.remove(out) end
    return out
end
function C.targetDebuffs(max)
    if InCombatLockdown and InCombatLockdown() then
        local list=byInstance(max)
        if list and #list>0 then return list end
        return estimatedDebuffs(max)
    end
    local out={}
    for i=1,40 do
        if #out>=max then break end
        local a=auraAt("target",i,"HARMFUL|PLAYER")
        if not a then break end
        out[#out+1]=a
    end
    if #out==0 then
        for i=1,40 do
            if #out>=max then break end
            local a=auraAt("target",i,"HARMFUL")
            if not a then break end
            if mine(a) then out[#out+1]=a end
        end
    end
    return out
end
function C.targetAurasLog()
    ThorCompanionAccountDB=ThorCompanionAccountDB or {}
    local log={}; ThorCompanionAccountDB.log=log
    local function say(t)
        log[#log+1]=t
        if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cff7fd4f5ThorCompanion|r "..t) end
    end
    say("targetauras "..date("%Y-%m-%d %H:%M:%S").." "..tostring(UnitName("target")).." combat="..tostring(InCombatLockdown()))
    say("C_UnitAuras="..tostring(C_UnitAuras~=nil).." byIndex="..tostring(C_UnitAuras and C_UnitAuras.GetAuraDataByIndex~=nil)
        .." UnitAura="..tostring(UnitAura~=nil).." UnitDebuff="..tostring(UnitDebuff~=nil))
    for _,filter in ipairs({"HARMFUL|PLAYER","HARMFUL"}) do
        for i=1,8 do
            local get=C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
            local ok,a=true,nil
            if get then ok,a=pcall(get,"target",i,filter) end
            if not ok then say(filter.." "..i.." error "..tostring(a)) break end
            if not a then say(filter.." "..i.." none") break end
            local fields={}
            for _,k in ipairs({"name","spellId","icon","duration","expirationTime","sourceUnit","isFromPlayerOrPlayerPet"}) do
                local okv,v=pcall(function() return tostring(a[k]) end)
                fields[#fields+1]=k.."="..(okv and v or "secret")
            end
            say(filter.." "..i.." "..table.concat(fields," "))
        end
    end
    byInstance(8,say)
    local n=#C.targetDebuffs(8)
    say("card would show "..n)
    local bc=C.targetBuffContainer
    -- (each value on its own: any of them can be secret)
    local function safe(fn)
        local ok,v=pcall(fn)
        if not ok then return "error" end
        if issecretvalue and issecretvalue(v) then return "<secret>" end
        return tostring(v)
    end
    for i=1,8 do
        local okA,a=pcall(C_UnitAuras.GetAuraDataByIndex,"target",i,"HELPFUL|PLAYER")
        if not okA then say("HELPFUL|PLAYER "..i.." error") break end
        if not a then say("HELPFUL|PLAYER "..i.." none") break end
        say("HELPFUL|PLAYER "..i.." "..safe(function() return a.name end).." id="..safe(function() return a.spellId end))
    end
    if bc then
        say("buff container: shown="..safe(function() return bc:IsShown() end).." visible="..safe(function() return bc:IsVisible() end)
            .." alpha="..safe(function() return bc:GetAlpha() end).." size="..safe(function() return bc:GetWidth() end).."x"..safe(function() return bc:GetHeight() end)
            .." unit="..safe(function() return bc.GetUnit and bc:GetUnit() end).." unitField="..safe(function() return bc.unit end))
        local kids={bc:GetChildren()}
        say("children="..#kids)
        for k,ch in ipairs(kids) do
            if k>6 then break end
            say("  child "..k.." shown="..safe(function() return ch:IsShown() end).." w="..safe(function() return ch:GetWidth() end)
                .." alpha="..safe(function() return ch:GetAlpha() end))
        end
        local own={}
        for k,v in pairs(bc) do own[#own+1]=tostring(k)..":"..type(v) end
        table.sort(own); say("container fields: "..table.concat(own,","))
    else say("buff container: none (made at build: AddAuraGroup failed or no AuraContainer)") end
    local tf=_G.TargetFrame
    say("TargetFrame="..tostring(tf~=nil).." visible="..tostring(tf and tf:IsVisible()).." pools="..tostring(tf and tf.auraPools~=nil))
    local keys={}
    if C_UnitAuras then for k in pairs(C_UnitAuras) do keys[#keys+1]=k end end
    table.sort(keys); say("C_UnitAuras: "..table.concat(keys,","))
end
local function targetLevelColor(level)
    -- (someone you can't attack: plain gold, as the game's target frame)
    local ok,foe=pcall(UnitCanAttack,"player","target")
    if ok and C.readable(foe) and not foe then return 1,.82,0 end
    -- (-1: ten or more above you, the game's skull)
    if level and level<1 then return difficulty(999) end
    return difficulty(level)
end
-- (its cast bar runs on the game's clock, every frame)
local function clockStep(b) b:SetValue(GetTime()*1000) end
register("target",{title="Target",
    active=function() return UnitExists("target") and true or false end,
    build=function(parent,w,h)
        local f=CreateFrame("Frame",nil,parent)
        f:SetSize(w,h)
        C.fill(f,.085,.115,.15)
        local o={frame=f,auras={}}
        o.level=text(f,13); o.level:SetPoint("TOPRIGHT",-6,-6); o.level:SetJustifyH("RIGHT")
        o.name=text(f,13,{.92,.95,.98}); o.name:SetPoint("TOPLEFT",6,-6)
        o.name:SetPoint("TOPRIGHT",o.level,"TOPLEFT",-6,0)
        if o.name.SetMaxLines then o.name:SetMaxLines(1) end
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
        -- who your target is on (target of target), and your threat on it
        o.tot=text(f,11,{.8,.84,.88}); o.tot:SetPoint("TOPLEFT",6,-130); o.tot:SetWidth(w-12)
        if o.tot.SetWordWrap then o.tot:SetWordWrap(false) end
        o.totHp=statusBar(f,.75,.27,.22); o.totHp:SetPoint("TOPLEFT",6,-143); o.totHp:SetSize(w-12,3)
        o.buffs=targetAuraContainer(o,w,"tcTargetBuffs","HELPFUL|PLAYER",{excludeSpellIDs=TRACKING})
        o.debuffs=targetAuraContainer(o,w,"tcTargetDebuffs","HARMFUL|PLAYER")
        C.targetBuffContainer=o.buffs
        C.targetDebuffContainer=o.debuffs
        -- (a new target: the containers told again, in case they keep the old one)
        local ev=CreateFrame("Frame",nil,f)
        ev:RegisterEvent("PLAYER_TARGET_CHANGED")
        ev:SetScript("OnEvent",function() retarget(o.buffs); retarget(o.debuffs) end)
        return o
    end,
    update=function(o)
        if not UnitExists("target") then return end
        local level=C.number(UnitLevel("target"))
        o.name:SetText(C.text(UnitName("target"),"Target"))
        o.level:SetText(level and level>0 and tostring(level) or "??")
        o.level:SetTextColor(targetLevelColor(level))
        unitBar(o.hp,UnitHealth("target"),UnitHealthMax("target"))
        local friend=friendlyTarget()
        if friend then o.hp:SetStatusBarColor(.25,.75,.3,1) else o.hp:SetStatusBarColor(.75,.27,.22,1) end
        if o.buffs then
            o.buffs:SetAlpha(friend and 1 or 0)
            -- (a friend newly shown: the container told once more)
            if friend and not o.wasFriend then retarget(o.buffs) end
        end
        local combatDebuffs=not friend and o.debuffs and (InCombatLockdown and InCombatLockdown()) and true or false
        if o.debuffs then
            o.debuffs:SetAlpha(combatDebuffs and 1 or 0)
            if combatDebuffs and not o.wasCombatDebuffs then retarget(o.debuffs) end
        end
        o.wasFriend=friend
        o.wasCombatDebuffs=combatDebuffs
        -- its cast (or channel)
        local name,_,_,start,finish=UnitCastingInfo("target")
        if not name then name,_,_,start,finish=UnitChannelInfo("target") end
        if name then
            pcall(o.cast.SetMinMaxValues,o.cast,start,finish)
            o.castText:SetText(C.text(name)); o.cast:Show()
            pcall(clockStep,o.cast); C.animate(o.cast,clockStep)
        else o.cast:Hide(); o.castText:SetText("") end
        -- your debuffs on it (a friend: your buffs above; in combat: the
        -- game's debuff container when available)
        local list=((friend and o.buffs) or combatDebuffs) and {} or C.targetDebuffs(#o.auras)
        local shown=#list
        for i,a in ipairs(list) do
            local f=o.auras[i]
            if a.estimated then
                pcall(f.icon.SetTexture,f.icon,a.icon)
                f.cd:SetCooldown(a.start,a.duration)
            elseif a.instance then
                if a.icon then pcall(f.icon.SetTexture,f.icon,a.icon) end
                local okS=false
                if a.durationObject and f.cd.SetCooldownFromDurationObject then
                    okS=pcall(f.cd.SetCooldownFromDurationObject,f.cd,a.durationObject)
                end
                if not okS then
                    okS=pcall(function() f.cd:SetCooldown(a.data.expirationTime-a.data.duration,a.data.duration) end)
                end
                if not okS then f.cd:Clear() end
            else
                pcall(f.icon.SetTexture,f.icon,a.icon)
                local okS=pcall(function()
                    f.cd:SetCooldown(a.expirationTime-a.duration,a.duration)
                end)
                if not okS then f.cd:Clear() end
            end
            f:Show()
        end
        for i=shown+1,#o.auras do o.auras[i]:Hide() end
        -- target of target and threat
        local totName=UnitExists("targettarget") and C.text(UnitName("targettarget"),"") or ""
        -- (each answer can be secret in a fight: tested inside a pcall)
        local okM,me=pcall(function() return UnitIsUnit("targettarget","player")==true end)
        me=okM and me
        local parts={}
        if totName~="" then parts[#parts+1]=(me and "|cffff5040On you|r" or ("> "..totName)) end
        if not friend then
            local okT,_,status,pct=pcall(UnitDetailedThreatSituation,"player","target")
            pct=okT and C.number(pct)
            if pct then
                local col=pct>=100 and "|cffff5040" or pct>=80 and "|cffffb030" or "|cff8a96a3"
                parts[#parts+1]=col..string.format("threat %d%%",pct+.5).."|r"
            end
        end
        o.tot:SetText(table.concat(parts,"  "))
        if totName~="" then
            unitBar(o.totHp,UnitHealth("targettarget"),UnitHealthMax("targettarget"))
            local okF,totFriend=pcall(function() return UnitIsFriend("player","targettarget")==true end)
            if okF and totFriend then o.totHp:SetStatusBarColor(.25,.75,.3,1) else o.totHp:SetStatusBarColor(.75,.27,.22,1) end
            o.totHp:Show()
        else o.totHp:Hide() end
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
-- What a row shows besides health: heals on their way, heals over time
-- and a debuff you can remove.
--   Incoming heals: the game's prediction (UnitGetIncomingHeals), drawn
--     from the end of the health fill. Health is secret in combat, so the
--     values go to the bars as they are, never added up here.
--   Your buffs on the member (HoTs, Mark of the Wild...), then other
--     players' heals over time (greyed). Out of combat from its auras; in
--     combat the aura APIs are closed, so yours only: what was on it as
--     the fight began, and what you cast on it since, timed from each
--     spell's description ("... over 12 sec", "for 30 min").
--   Dispel: out of combat the auras you can remove (the game's
--     HARMFUL|RAID filter); in combat what the game's own party / raid
--     frames mark (their dispel icons and overlay, drawn by its own code).
local DISPELCOL={Magic={.2,.6,1},Curse={.64,.2,.93},Disease={.6,.4,0},Poison={0,.6,.1}}
C.DISPELCOL=DISPELCOL
local hotCastByName,hotScanned={},false
local isHot,myHots
isHot=function(id)
    if not id then return false end
    local d=lasts(id)
    if not d then return false end
    local ok,yes=pcall(function()
        local t=(C_Spell and C_Spell.GetSpellDescription and C_Spell.GetSpellDescription(id)) or (GetSpellDescription and GetSpellDescription(id))
        if not (C.readable(t) and type(t)=="string") then return false end
        local low=t:lower()
        return low:find("heal",1,true) and (low:find("over",1,true) or low:find("every",1,true)) and true or false
    end)
    return ok and yes
end
-- your buffs per member (GUID -> spell ID -> {start,dur,icon}): read out
-- of combat, carried into it and added to by your casts there
local yours,sentTo,playerGUID={},{}
local function unitKey(u)
    local ok,g=pcall(UnitGUID,u)
    if ok and C.readable(g) and g then
        if u=="player" then playerGUID=g end
        return g
    end
    if u=="player" then return playerGUID or "player" end
end
local function unitByName(name)
    if not name or name=="" then return end
    local short=name:match("^([^%-]+)") or name
    local units={"player","party1","party2","party3","party4"}
    if IsInRaid and IsInRaid() then for i=1,40 do units[#units+1]="raid"..i end end
    for _,u in ipairs(units) do
        local ok,n=pcall(UnitName,u)
        if ok and C.readable(n) and (n==name or n==short) then return u end
    end
end
local function assistTargetNamed(name)
    local okA,friend=pcall(UnitCanAssist,"player","target")
    if not (okA and C.readable(friend) and friend==true) then return false end
    local tn=C.text(UnitName("target"))
    if tn=="" then return true end
    local short=name:match("^([^%-]+)") or name
    return tn==name or tn==short
end
do
    local f=CreateFrame("Frame")
    f:RegisterUnitEvent("UNIT_SPELLCAST_SENT","player")
    f:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED","player")
    f:SetScript("OnEvent",function(_,event,_,a2,a3,a4)
        if event=="UNIT_SPELLCAST_SENT" then
            -- (unit, target's name, cast GUID, spell ID)
            if C.readable(a2) and type(a2)=="string" and C.readable(a3) and a3 then sentTo[a3]=a2 end
            return
        end
        -- (unit, cast GUID, spell ID)
        local guid,sid=a2,C.number(a3)
        local name=C.readable(guid) and guid and sentTo[guid]
        if C.readable(guid) and guid then sentTo[guid]=nil end
        local sName=sid and C.text((C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(sid)) or (GetSpellInfo and GetSpellInfo(sid))) or ""
        local effId=(sid and lasts(sid)) and sid or (sName~="" and hotCastByName[sName]) or nil
        if not (effId and lasts(effId)) then return end
        local hot=isHot(effId) or (sName~="" and hotCastByName[sName]~=nil)
        if hot and sName~="" then hotCastByName[sName]=effId end
        local u=unitByName(name) or ((not name or name=="") and "player")
            or (hot and not assistTargetNamed(name) and "player") or nil
        if not u then return end
        if u~="player" then
            local okA,friend=pcall(UnitCanAssist,"player",u)
            if not (okA and friend==true) then return end
        end
        local g=unitKey(u)
        if not g then return end
        yours[g]=yours[g] or {}
        if sName~="" then
            for existingId,row in pairs(yours[g]) do
                if row.name==sName and existingId~=effId then yours[g][existingId]=nil end
            end
        end
        yours[g][effId]={name=sName,hot=hot,start=GetTime(),dur=lasts(effId),icon=(C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(effId)) or nil}
    end)
end
local function unitBuffs(u,max,onlyHots)
    local out={}
    local g=unitKey(u)
    if not (InCombatLockdown and InCombatLockdown()) then
        local now={}
        for i=1,40 do
            local a=auraAt(u,i,"HELPFUL")
            if not a then break end
            local ok,row,id=pcall(function()
                if (a.duration or 0)<=0 then return end
                local nm=C.text(a.name)
                local own,hot=mine(a),isHot(a.spellId) or (nm~="" and (hotCastByName[nm]~=nil or isHot(nm)))
                if own or hot then
                    return {id=a.spellId,name=nm~="" and nm or nil,icon=a.icon,start=a.expirationTime-a.duration,dur=a.duration,own=own,hot=hot},a.spellId
                end
            end)
            if ok and row then
                if not onlyHots or row.hot then out[#out+1]=row end
                if row.own and id then now[id]=row end
            end
        end
        if g then yours[g]=now end
    else
        local list=g and yours[g]
        local t0=GetTime()
        for id,t in pairs(list or {}) do
            if t0>=t.start+t.dur then list[id]=nil
            elseif not onlyHots or t.hot or isHot(id) then out[#out+1]={id=id,name=t.name,icon=t.icon,start=t.start,dur=t.dur,own=true} end
        end
    end
    -- yours first, then the soonest to end
    table.sort(out,function(a,b)
        if a.own~=b.own then return a.own and true or false end
        return a.start+a.dur<b.start+b.dur
    end)
    while #out>max do table.remove(out) end
    return out
end
-- Absorbs and direct incoming heals come from WoW; HoT totals are
-- estimated from each spell's description because the client omits HoTs
-- from UnitGetIncomingHeals.
local hotTotals={}
local function hotTotal(id,durHint)
    if not id then return nil end
    if hotTotals[id]~=nil then return hotTotals[id] or nil end
    local text
    pcall(function()
        local t=(C_Spell and C_Spell.GetSpellDescription and C_Spell.GetSpellDescription(id)) or (GetSpellDescription and GetSpellDescription(id))
        if C.readable(t) and type(t)=="string" and t~="" then text=t end
    end)
    if not text then return nil end
    local s=text:gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|cn[^:]+:",""):gsub("|r",""):gsub("|n"," ")
    s=s:gsub("(%d)\194\160(%d%d%d)%f[%D]","%1%2"):gsub("(%d)\226\128\175(%d%d%d)%f[%D]","%1%2")
    s=s:gsub("(%d)[,%. ](%d%d%d)%f[%D]","%1%2"):gsub(",",""):lower()
    local amount=false
    local tick,iv,dur=s:match("(%d+%.?%d*)[^%d]+every%s+(%d+%.?%d*)%s+sec[^%d]+for%s+(%d+%.?%d*)%s+sec")
    if not tick then
        tick,iv,dur=s:match("(%d+%.?%d*)[^%d]+every%s+(%d+%.?%d*)%s+sec[^%d]+over%s+(%d+%.?%d*)%s+sec")
    end
    if tick and tonumber(iv) and tonumber(iv)>0 then
        amount=tonumber(tick)*(tonumber(dur)/tonumber(iv))
    else
        local over=s:match("another%s+(%d+%.?%d*)[^%d]+over%s+%d")
            or s:match("over%s+%d+%.?%d*%s+sec[^%d]+for%s+(%d+%.?%d*)")
            or s:match("(%d+%.?%d*)%s*%b()%s+over%s+%d")
            or s:match("(%d+%.?%d*)%s+damage%s+over%s+%d")
            or s:match("(%d+%.?%d*)%s+health%s+over%s+%d")
            or s:match("for%s+(%d+%.?%d*)%s+over%s+%d")
            or s:match("(%d+%.?%d*)%s+over%s+%d")
        if over then
            amount=tonumber(over)
        else
            local durVal=durHint or lasts(id)
            local picked
            for digits,tail in s:gmatch("(%d+%.?%d*)([^%d]?[^%d]?)") do
                local v=tonumber(digits)
                if v and v>0 and v~=durVal and v~=3 and not tail:find("%%",1,true) then picked=v end
            end
            if picked then amount=picked end
        end
    end
    hotTotals[id]=amount
    return amount or nil
end
local function estimatedHotHeal(unit)
    if not hotScanned and myHots then hotScanned=true; myHots() end
    local list=unitBuffs(unit,8,true)
    local now,sum=GetTime(),0
    for _,h in ipairs(list) do
        local total=h.dur and h.dur>0 and (hotTotal(h.id,h.dur)
            or (h.name and hotTotal(hotCastByName[h.name] or h.name,h.dur)))
        if total and total>0 then
            local left=math.max(0,math.min(h.dur,(h.start+h.dur)-now))
            sum=sum+total*(left/h.dur)
        end
    end
    return sum
end
local function unitValue(fn,...)
    if not fn then return end
    local ok,value,token=pcall(fn,...)
    if ok then return value,token end
end
local function paintAmount(bar,value,max,keepShown)
    local plainValue,plainMax=C.readable(value),C.readable(max)
    local shown=(not plainValue or (C.number(value) or 0)>0)
        and (not plainMax or (C.number(max) or 0)>0)
    if shown then
        shown=pcall(bar.SetMinMaxValues,bar,0,max) and pcall(bar.SetValue,bar,value)
    end
    if keepShown then
        bar:Show()
        if not shown then pcall(bar.SetMinMaxValues,bar,0,1); pcall(bar.SetValue,bar,0) end
    else
        bar:SetShown(shown)
    end
end
local function strip(parent,height,level,r,g,b)
    local bar=CreateFrame("StatusBar",nil,parent)
    bar:SetHeight(height)
    bar:SetFrameLevel(parent:GetFrameLevel()+level)
    bar:SetStatusBarTexture("Interface/Buttons/WHITE8X8")
    bar:SetStatusBarColor(r,g,b,1)
    bar:SetMinMaxValues(0,1); bar:SetValue(0); bar:Hide()
    return bar
end

function C.healthExtras(hp,player,healBar)
    local shield=strip(hp,hp:GetHeight(),2,.75,.80,1)
    shield:SetStatusBarColor(.75,.80,1,.65)
    shield:SetAllPoints(hp)
    local fill=hp:GetStatusBarTexture()
    local parent=healBar and healBar:GetParent()
    local ownHeal=false
    if player and not healBar then
        local clip=CreateFrame("Frame",nil,hp)
        clip:SetAllPoints(hp)
        clip:SetClipsChildren(true)
        parent=clip
        healBar=strip(clip,hp:GetHeight(),1,.45,1,.55)
        healBar:SetStatusBarColor(.45,1,.55,.45)
        if fill then
            healBar:SetPoint("TOPLEFT",fill,"TOPRIGHT")
            healBar:SetPoint("BOTTOMLEFT",fill,"BOTTOMRIGHT")
        end
        healBar:SetWidth(hp:GetWidth())
        healBar:Show()
        ownHeal=true
    end
    local hotHeal
    if parent then
        hotHeal=strip(parent,hp:GetHeight(),1,.38,.95,.52)
        hotHeal:SetStatusBarColor(.38,.95,.52,.55)
        if fill then
            hotHeal:SetPoint("TOPLEFT",fill,"TOPRIGHT")
            hotHeal:SetPoint("BOTTOMLEFT",fill,"BOTTOMRIGHT")
        end
        hotHeal:SetWidth(hp:GetWidth())
    end
    return {hp=hp,fill=fill,hotAnchor=fill,shield=shield,heal=healBar,ownHeal=ownHeal,hotHeal=hotHeal}
end

function C.paintHealthExtras(extra,unit,max)
    if C.readable(max) and (C.number(max) or 0)>0 then extra.plainMax=max end
    paintAmount(extra.shield,unitValue(UnitGetTotalAbsorbs,unit),max)
    if extra.ownHeal and extra.heal then
        extra.heal:SetWidth(extra.hp:GetWidth())
        paintAmount(extra.heal,unitValue(UnitGetIncomingHeals,unit),max)
    end
    if extra.hotHeal then
        local now=GetTime()
        if extra.unit~=unit or not extra.nextHot or now>=extra.nextHot then
            extra.unit,extra.nextHot=unit,now+.1
            extra.hotAmount=estimatedHotHeal(unit)
        end
        local anchor=extra.fill
        if extra.heal and extra.heal:IsShown() then
            local htex=extra.heal:GetStatusBarTexture()
            local okW,hw=pcall(function() return htex and htex:GetWidth() end)
            if okW and C.readable(hw) and hw>0.5 then anchor=htex end
        end
        if anchor and anchor~=extra.hotAnchor then
            extra.hotAnchor=anchor
            extra.hotHeal:ClearAllPoints()
            extra.hotHeal:SetPoint("TOPLEFT",anchor,"TOPRIGHT")
            extra.hotHeal:SetPoint("BOTTOMLEFT",anchor,"BOTTOMRIGHT")
        end
        extra.hotHeal:SetWidth(extra.hp:GetWidth())
        local hotMax=(C.readable(max) and (C.number(max) or 0)>0) and max or extra.plainMax or max
        paintAmount(extra.hotHeal,extra.hotAmount or 0,hotMax)
    end
end
function C.hotsLog()
    ThorCompanionAccountDB=ThorCompanionAccountDB or {}
    local log={}; ThorCompanionAccountDB.log=log
    local function say(t)
        log[#log+1]=t
        if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cff7fd4f5ThorCompanion|r "..t) end
    end
    local h,m=unitValue(UnitHealth,"player"),unitValue(UnitHealthMax,"player")
    local inc=unitValue(UnitGetIncomingHeals,"player")
    local key=unitKey("player")
    local tracked=0
    for _ in pairs((key and yours[key]) or {}) do tracked=tracked+1 end
    say(("hots hp=%s/%s maxRead=%s inc=%s combat=%s tracked=%d"):format(
        tostring(C.number(h)),tostring(C.number(m)),tostring(C.readable(m)),
        tostring(C.number(inc)),tostring(InCombatLockdown()),tracked))
    local list=unitBuffs("player",8,true)
    say("unitBuffs(player,8,true)="..#list)
    for i,b in ipairs(list) do
        local tot=hotTotal(b.id,b.dur) or (b.name and hotTotal(hotCastByName[b.name] or b.name,b.dur))
        local desc
        pcall(function() desc=C_Spell and C_Spell.GetSpellDescription and C_Spell.GetSpellDescription(b.id) end)
        say(("  #%d id=%s name=%s dur=%s total=%s desc=%s"):format(i,tostring(b.id),tostring(b.name),tostring(b.dur),tostring(tot),tostring(C.text(desc))))
    end
    say("estimatedHotHeal="..tostring(estimatedHotHeal("player")))
end

local POWER={MANA={.2,.53,1},RAGE={.9,.26,.23},ENERGY={.95,.74,.24},FOCUS={.86,.52,.21},RUNIC_POWER={.24,.72,.90}}
local function paintPower(row,unit,class)
    local _,kind=unitValue(UnitPowerType,unit)
    kind=C.text(kind)
    local color=POWER[kind]
    if color then
        row.resource:SetStatusBarColor(unpack(color))
        paintAmount(row.resource,unitValue(UnitPower,unit),unitValue(UnitPowerMax,unit))
    else
        row.resource:Hide()
    end
    if C.text(class)=="DRUID" and (kind=="RAGE" or kind=="ENERGY") then
        paintAmount(row.formMana,unitValue(UnitPower,unit,0),unitValue(UnitPowerMax,unit,0))
    else
        row.formMana:Hide()
    end
end

-- the game's own frame for a unit (compact party / raid frames, then the
-- old party frames): its dispel marks are drawn by the game's code
local GAMEFRAMES={}
for i=1,5 do GAMEFRAMES[#GAMEFRAMES+1]="CompactPartyFrameMember"..i end
for i=1,40 do GAMEFRAMES[#GAMEFRAMES+1]="CompactRaidFrame"..i end
local function gameDispel(u)
    for _,n in ipairs(GAMEFRAMES) do
        local f=_G[n]
        if f then
            local ok,yes=pcall(function()
                -- (shown, even while kept see-through by Hide.lua)
                if f.unit~=u or not f:IsShown() then return false end
                for _,d in ipairs(f.dispelDebuffFrames or {}) do if d:IsShown() then return true end end
                for _,k in ipairs({"DispelOverlay","dispelOverlay"}) do if f[k] and f[k]:IsShown() then return true end end
                return false
            end)
            if ok and yes then return "any" end
        end
    end
end
local function unitDispel(u)
    if InCombatLockdown and InCombatLockdown() then return gameDispel(u) end
    local a=auraAt(u,1,"HARMFUL|RAID")
    if not a then return end
    local ok,kind=pcall(function() return C.readable(a.dispelName) and a.dispelName end)
    return ok and kind or "any"
end
-- The game's own aura containers (CustomAuraContainerTemplate): made out
-- of combat and aimed at a unit, the game then fills, times and empties
-- them itself - in combat too, where no aura can be read here. Nothing of
-- what they show is ever asked. Made with no parent, then moved onto the
-- row (so the controller cursor's CreateFrame hook never sees them made
-- inside a secure frame).
function auraContainer(parent)
    if not CreateFrame then return end
    local ok,c=pcall(CreateFrame,"AuraContainer",nil,nil,"CustomAuraContainerTemplate")
    if not (ok and type(c)=="table" and type(c.AddAuraGroup)=="function") then return end
    c:SetParent(parent)
    pcall(c.EnableMouse,c,false)
    pcall(c.SetEditModePreviewEnabled,c,false)
    return c
end
function sortMethod(name)
    local s=rawget(_G,"AuraContainerSortMethod")
    return type(s)=="table" and s[name] or nil
end
-- Your heals over time, from your spellbook: name -> every spell ID with
-- that name (its ranks), in spellbook order. Each gets an orb colour.
local ORBCOL={{.3,1,.4},{.25,.85,1},{1,.85,.3},{1,.5,1},{1,.6,.25}}
myHots=function()
    local byName,order={},{}
    local SB=C_SpellBook
    if not (SB and SB.GetNumSpellBookSkillLines and SB.GetSpellBookItemInfo) then return order end
    local bank=Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
    for t=1,(SB.GetNumSpellBookSkillLines() or 0) do
        local line=SB.GetSpellBookSkillLineInfo(t)
        if line and not line.shouldHide then
            local first=C.number(line.itemIndexOffset) or 0
            for i=first+1,first+(C.number(line.numSpellBookItems) or 0) do
                local ok,info=pcall(SB.GetSpellBookItemInfo,i,bank)
                local id=ok and type(info)=="table" and not info.isPassive and C.number(info.spellID)
                if id and isHot(id) then
                    local nm=C.text((C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)) or "",tostring(id))
                    hotCastByName[nm]=id
                    if not byName[nm] then byName[nm]={name=nm,ids={}}; order[#order+1]=byName[nm] end
                    local list=byName[nm].ids
                    list[#list+1]=id
                end
            end
        end
    end
    for i,h in ipairs(order) do h.color=ORBCOL[(i-1)%#ORBCOL+1] end
    return order
end
local function idSet(list) local t={} for _,id in ipairs(list) do t[id]=true end return t end
-- an icon the game fills: its picture and its time (the game's own swipe)
local function dressIcon(slot)
    pcall(slot.EnableMouse,slot,false)
    local bg=slot:CreateTexture(nil,"BACKGROUND"); bg:SetPoint("TOPLEFT",-1,1); bg:SetPoint("BOTTOMRIGHT",1,-1); bg:SetColorTexture(0,0,0,.9)
    local icon=slot:CreateTexture(nil,"ARTWORK"); icon:SetAllPoints(); icon:SetTexCoord(.08,.92,.08,.92)
    pcall(slot.SetIcon,slot,icon)
    local ok,cd=pcall(CreateFrame,"Cooldown",nil,slot,"CooldownFrameTemplate")
    if ok and cd then
        cd:SetAllPoints(icon)
        pcall(cd.SetReverse,cd,true); pcall(cd.SetDrawEdge,cd,false); pcall(cd.SetHideCountdownNumbers,cd,true); pcall(cd.EnableMouse,cd,false)
        pcall(slot.SetDurationCooldown,slot,cd)
    end
end
-- A row of a unit's auras drawn by the game, for where none can be read
function C.auraRow(parent,unit,filter,max,size)
    if InCombatLockdown and InCombatLockdown() then return end
    local c=auraContainer(parent)
    if not c then return end
    local ok=pcall(c.AddAuraGroup,c,"tcRow",filter,{maxFrameCount=max,sortMethod=sortMethod("ExpirationOnly") or sortMethod("Expiration"),
        sortDirection=(AuraContainerSortDirection and AuraContainerSortDirection.Reverse) or 1,
        layout={elementSpacing=2,groupSpacing=2,elementWidth=size,elementHeight=size,layoutIndex=1},
        initializeFrame=function(slot)
            pcall(slot.SetSize,slot,size,size)
            pcall(dressIcon,slot)
            if slot.SetDurationText then
                local timer=slot:CreateFontString(nil,"OVERLAY")
                timer:SetFont(STANDARD_TEXT_FONT,10,"OUTLINE")
                timer:SetPoint("TOP",0,-1)
                pcall(slot.SetDurationText,slot,timer)
            end
        end})
    if not ok then pcall(c.Hide,c) return end
    pcall(c.SetSize,c,max*(size+2),size)
    pcall(c.SetUnit,c,unit)
    c:SetAlpha(0); c:Show()
    return c
end
-- an orb: a dot in its heal's colour, its time a dark swipe over it
local function dressOrb(slot,c)
    pcall(slot.EnableMouse,slot,false)
    local ring=slot:CreateTexture(nil,"BACKGROUND"); ring:SetPoint("TOPLEFT",-1,1); ring:SetPoint("BOTTOMRIGHT",1,-1)
    ring:SetAtlas("WhiteCircle-RaidBlips"); ring:SetVertexColor(0,0,0,.9)
    local dot=slot:CreateTexture(nil,"ARTWORK"); dot:SetAllPoints()
    dot:SetAtlas("WhiteCircle-RaidBlips"); dot:SetVertexColor(c[1],c[2],c[3],1)
    local ok,cd=pcall(CreateFrame,"Cooldown",nil,slot,"CooldownFrameTemplate")
    if ok and cd then
        cd:SetAllPoints(dot)
        pcall(cd.SetSwipeTexture,cd,"Interface/CHARACTERFRAME/TempPortraitAlphaMask")
        pcall(cd.SetSwipeColor,cd,0,0,0,.65)
        pcall(cd.SetReverse,cd,true); pcall(cd.SetDrawEdge,cd,false); pcall(cd.SetHideCountdownNumbers,cd,true); pcall(cd.EnableMouse,cd,false)
        pcall(slot.SetDurationCooldown,slot,cd)
    end
end
-- An edge round b in the colour of a debuff you can remove from the
-- container's unit, and the kind's mark at one side (one group per kind:
-- the game shows the one there is).
local function dispelMarks(c,b,side,x)
    local ok=true
    local function add(...) local okA=pcall(c.AddAuraGroup,c,...) ok=ok and okA end
    for i,kind in ipairs({"Magic","Curse","Disease","Poison"}) do
        local col=DISPELCOL[kind]
        add("tcDispel"..kind,"HARMFUL|RAID",{maxFrameCount=1,candidateFilters={includeDispelTypes={[kind]=true}},
            layout={elementSpacing=0,groupSpacing=0,elementWidth=1,elementHeight=1,layoutIndex=i},
            initializeFrame=function(slot)
                pcall(slot.SetSize,slot,1,1)
                pcall(slot.EnableMouse,slot,false)
                -- (the edge hangs from the game's frame, round the whole row:
                -- its colour, then a black line inside it, so it shows on
                -- any class colour - a poison's green on a hunter's)
                local function edge(inset,thick,r,g,bl,layer)
                    for _,pt in ipairs({{"TOPLEFT","TOPRIGHT",1,-1,-1,-1},{"BOTTOMLEFT","BOTTOMRIGHT",1,1,-1,1},
                            {"TOPLEFT","BOTTOMLEFT",1,-1,1,1,true},{"TOPRIGHT","BOTTOMRIGHT",-1,-1,-1,1,true}}) do
                        local t=slot:CreateTexture(nil,"OVERLAY",nil,layer)
                        t:SetPoint(pt[1],b,pt[1],pt[3]*inset,pt[4]*inset)
                        t:SetPoint(pt[2],b,pt[2],pt[5]*inset,pt[6]*inset)
                        if pt[7] then t:SetWidth(thick) else t:SetHeight(thick) end
                        t:SetColorTexture(r,g,bl,1)
                    end
                end
                edge(0,3,col[1],col[2],col[3],2)
                edge(3,1,0,0,0,1)
                -- the game's own mark for the kind, beside the auras
                local mark=slot:CreateTexture(nil,"OVERLAY",nil,3)
                mark:SetSize(16,16); mark:SetPoint(side,b,side,x,0)
                local okA,set=false,false
                if mark.SetAtlas then okA,set=pcall(mark.SetAtlas,mark,"RaidFrame-Icon-Debuff"..kind) end
                if not okA or set==false then
                    mark:SetTexture("Interface\\RaidFrame\\Raid-Icon-Debuff"..kind)
                end
                local back=slot:CreateTexture(nil,"OVERLAY",nil,2)
                back:SetPoint("TOPLEFT",mark,"TOPLEFT",-1,1); back:SetPoint("BOTTOMRIGHT",mark,"BOTTOMRIGHT",1,-1)
                back:SetColorTexture(0,0,0,.85)
            end})
    end
    return ok
end
-- The same round your own health bar on Home, in combat too. False when
-- this client has no aura containers, nil when it has to wait (combat).
function C.healthDispel(hp)
    if InCombatLockdown and InCombatLockdown() then return end
    local c=auraContainer(hp)
    if not c then return false end
    if not dispelMarks(c,hp,"LEFT",7) then pcall(c.Hide,c) return false end
    c:ClearAllPoints(); c:SetPoint("TOPLEFT",hp,"TOPLEFT",0,0)
    pcall(c.SetFrameLevel,c,hp:GetFrameLevel()+4)
    pcall(c.SetUnit,c,"player")
    c:Show()
    return c
end
-- A party row's auras, drawn by the game: your HoTs as orbs (top right),
-- your other buffs as icons (bottom right), and an edge in the colour of a
-- debuff you can remove (one group per kind: the game shows the one there
-- is). true when they're up.
local function buildRowAuras(b,unit)
    if b.auras then for _,c in pairs(b.auras) do pcall(c.Hide,c) end end
    b.auras=nil
    local hots=myHots()
    local all={}
    for _,h in ipairs(hots) do for _,id in ipairs(h.ids) do all[#all+1]=id end end
    local orbs,buffs,disp=auraContainer(b.top),auraContainer(b.top),auraContainer(b.top)
    if not (orbs and buffs and disp) then return false end
    local ok=true
    local function add(c,...) local okA=pcall(c.AddAuraGroup,c,...) ok=ok and okA end
    for i,h in ipairs(hots) do
        add(orbs,"tcHot"..i,"HELPFUL|PLAYER",{maxFrameCount=1,candidateFilters={includeSpellIDs=idSet(h.ids)},
            layout={elementSpacing=2,groupSpacing=2,elementWidth=10,elementHeight=10,layoutIndex=i},
            initializeFrame=function(slot) pcall(slot.SetSize,slot,10,10); pcall(dressOrb,slot,h.color) end})
    end
    add(buffs,"tcBuffs","HELPFUL|PLAYER",{maxFrameCount=3,sortMethod=sortMethod("Expiration"),
        candidateFilters=#all>0 and {excludeSpellIDs=idSet(all)} or nil,
        layout={elementSpacing=2,groupSpacing=2,elementWidth=12,elementHeight=12,layoutIndex=1},
        initializeFrame=function(slot) pcall(slot.SetSize,slot,12,12); pcall(dressIcon,slot) end})
    if not dispelMarks(disp,b,"RIGHT",-54) then ok=false end
    if not ok then for _,c in ipairs({orbs,buffs,disp}) do pcall(c.Hide,c) end return false end
    orbs:ClearAllPoints(); orbs:SetPoint("TOPRIGHT",b.top,"TOPRIGHT",-3,-3)
    buffs:ClearAllPoints(); buffs:SetPoint("BOTTOMRIGHT",b.top,"BOTTOMRIGHT",-3,3)
    disp:ClearAllPoints(); disp:SetPoint("TOPLEFT",b.top,"TOPLEFT",0,0)
    for _,c in ipairs({orbs,buffs,disp}) do
        pcall(c.SetFrameLevel,c,b.top:GetFrameLevel()+1)
        pcall(c.SetUnit,c,unit)
        c:Show()
    end
    b.auras={orbs=orbs,buffs=buffs,disp=disp}
    b.hotKey=table.concat(all,",")
    return true
end
C.partyAuraRows={}
-- (a new rank or HoT learned: the rows again, out of combat)
do
    local f=CreateFrame("Frame")
    f:RegisterEvent("SPELLS_CHANGED")
    f:RegisterEvent("PLAYER_REGEN_ENABLED")
    local wanted=false
    f:SetScript("OnEvent",function(_,event)
        if event=="SPELLS_CHANGED" then wanted=true end
        if not wanted or (InCombatLockdown and InCombatLockdown()) then return end
        wanted=false
        local all={}
        for _,h in ipairs(myHots()) do for _,id in ipairs(h.ids) do all[#all+1]=id end end
        local key=table.concat(all,",")
        for _,b in ipairs(C.partyAuraRows) do
            if b.auras and b.hotKey~=key then buildRowAuras(b,b.unit) end
        end
    end)
end
local function unitButton(parent,name,unit,w,h,small)
    local b=CreateFrame("Button",name,parent,"SecureActionButtonTemplate")
    b:SetSize(w,h)
    b:SetAttribute("type","target"); b:SetAttribute("unit",unit)
    b:RegisterForClicks("AnyUp"); b:SetAttribute("useOnKeyDown",false)
    -- (a black outline round each row: the frame's own edge, the bar 1 in)
    C.fill(b,0,0,0,1)
    b.hp=CreateFrame("StatusBar",nil,b)
    b.hp:SetStatusBarTexture("Interface/Buttons/WHITE8X8")
    b.hp:SetPoint("TOPLEFT",1,-1); b.hp:SetPoint("BOTTOMRIGHT",-1,1)
    b.hp:SetMinMaxValues(0,1); b.hp:SetValue(0)
    b.hp:SetStatusBarColor(.2,.5,.3,.85)
    local empty=b.hp:CreateTexture(nil,"BACKGROUND"); empty:SetAllPoints(); empty:SetColorTexture(.11,.14,.17,1)
    if b.SetClipsChildren then pcall(b.SetClipsChildren,b,true) end
    -- heals on their way: from the end of the health fill, the full width
    b.heal=CreateFrame("StatusBar",nil,b)
    b.heal:SetStatusBarTexture("Interface/Buttons/WHITE8X8")
    b.heal:SetStatusBarColor(.45,1,.55,.45)
    b.heal:SetFrameLevel(b.hp:GetFrameLevel()+1)
    local fill=b.hp:GetStatusBarTexture()
    b.heal:SetPoint("TOPLEFT",fill,"TOPRIGHT"); b.heal:SetPoint("BOTTOMLEFT",fill,"BOTTOMRIGHT")
    b.heal:SetWidth(w-2)
    b.heal:SetMinMaxValues(0,1); b.heal:SetValue(0)
    if not small then
        b.healthExtras=C.healthExtras(b.hp,false,b.heal)
        b.resource=strip(b.hp,3,2,.2,.53,1)
        b.resource:SetPoint("BOTTOMLEFT"); b.resource:SetPoint("BOTTOMRIGHT")
        b.formMana=strip(b.hp,2,2,.2,.53,1)
        b.formMana:SetPoint("BOTTOMLEFT",0,3); b.formMana:SetPoint("BOTTOMRIGHT",0,3)
    end
    -- (the name, status, HoTs and dispel mark above the bars)
    b.top=CreateFrame("Frame",nil,b)
    b.top:SetAllPoints(b); b.top:SetFrameLevel(b.hp:GetFrameLevel()+3)
    b.disp={}
    for i,pt in ipairs({{"TOPLEFT","TOPRIGHT",nil,2},{"BOTTOMLEFT","BOTTOMRIGHT",nil,2},{"TOPLEFT","BOTTOMLEFT",2},{"TOPRIGHT","BOTTOMRIGHT",2}}) do
        local t=b.top:CreateTexture(nil,"OVERLAY")
        t:SetPoint(pt[1]); t:SetPoint(pt[2])
        if pt[3] then t:SetWidth(small and 2 or 3) else t:SetHeight(small and 2 or 3) end
        t:Hide(); b.disp[i]=t
    end
    if not small then
        b.hots={}
        for i=1,4 do
            local ic=CreateFrame("Frame",nil,b.top)
            ic:SetSize(14,14); ic:SetPoint("RIGHT",b.top,"RIGHT",-4-(i-1)*16,0)
            ic.t=ic:CreateTexture(nil,"ARTWORK"); ic.t:SetAllPoints(); ic.t:SetTexCoord(.08,.92,.08,.92)
            ic.cd=CreateFrame("Cooldown",nil,ic,"CooldownFrameTemplate"); ic.cd:SetAllPoints()
            if ic.cd.SetHideCountdownNumbers then ic.cd:SetHideCountdownNumbers(true) end
            ic:Hide(); b.hots[i]=ic
        end
    end
    -- (party rows: the game's aura containers instead, when this client has them)
    if not small and buildRowAuras(b,unit) then
        for _,ic in ipairs(b.hots) do ic:Hide() end
        b.hots=nil
        C.partyAuraRows[#C.partyAuraRows+1]=b
    end
    b.name=C.label(b.top,small and 9 or 12,{.95,.97,1})
    b.name:SetFont(STANDARD_TEXT_FONT,small and 9 or 12,"OUTLINE")
    b.name:SetPoint(small and "CENTER" or "LEFT",small and 0 or 5,0)
    if b.name.SetWordWrap then b.name:SetWordWrap(false) end
    b.name:SetWidth(w-(small and 2 or 10))
    b.name:SetJustifyH(small and "CENTER" or "LEFT")
    b.status=C.label(b.top,small and 8 or 10,{1,.55,.5}); b.status:SetFont(STANDARD_TEXT_FONT,small and 8 or 10,"OUTLINE"); b.status:SetPoint(small and "BOTTOM" or "RIGHT",small and 0 or -5,small and 1 or 0)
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
    local maxHealth=UnitHealthMax(u)
    unitBar(b.hp,UnitHealth(u),maxHealth)
    -- (straight from the game to the bar: secret in combat)
    local inc=unitValue(UnitGetIncomingHeals,u)
    b.heal:SetWidth(b.hp:GetWidth())
    paintAmount(b.heal,inc,maxHealth)
    if b.healthExtras then
        C.paintHealthExtras(b.healthExtras,u,maxHealth)
        paintPower(b,u,class)
    end
    local kind=not b.auras and unitDispel(u)
    local dc=kind and (DISPELCOL[kind] or {1,.85,.2})
    for _,t in ipairs(b.disp) do
        if dc then t:SetColorTexture(dc[1],dc[2],dc[3],1); t:Show() else t:Hide() end
    end
    if b.hots then
        local list=unitBuffs(u,#b.hots)
        for i,ic in ipairs(b.hots) do
            local h=list[i]
            if h then
                ic.t:SetTexture(h.icon); ic.t:SetDesaturated(not h.own)
                pcall(ic.cd.SetCooldown,ic.cd,h.start,h.dur)
                ic:Show()
            else ic:Hide() end
        end
        -- (the name stops before the icons)
        b.name:SetWidth(math.max(30,(b:GetWidth() or 100)-10-#list*16))
    end
    if b.auras then b.name:SetWidth(math.max(30,(b:GetWidth() or 100)-10-48-18)) end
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
        local o={frame=f,rows={},pets={}}
        local rh=math.floor((h-8-3*4)/4)
        -- a member with a pet: the row narrows and the pet's own button
        -- (tap to target it) sits beside it. The game's state driver says
        -- when; the secure snippet sizes the row, so in combat too.
        local full,petW=w-8,52
        for i=1,4 do
            local b=unitButton(f,"ThorCompanionParty"..i,"party"..i,full,rh,false)
            b:SetPoint("TOPLEFT",4,-4-(i-1)*(rh+4))
            o.rows[i]=b
            local p=unitButton(f,"ThorCompanionPartyPet"..i,"partypet"..i,petW,rh,true)
            p:SetPoint("TOPRIGHT",-4,-4-(i-1)*(rh+4))
            o.pets[i]=p
            SecureHandlerSetFrameRef(f,"row"..i,b)
            f:SetAttribute("_onstate-pet"..i,string.format([[
                local row=self:GetFrameRef("row%d")
                if row then row:SetWidth(tostring(newstate)=="1" and %d or %d) end
            ]],i,full-petW-2,full))
            RegisterStateDriver(f,"pet"..i,"[@partypet"..i..",exists] 1; 0")
        end
        return o
    end,
    update=function(o)
        for _,b in ipairs(o.rows) do paintUnit(b,false) end
        for _,p in ipairs(o.pets) do paintUnit(p,false) end
    end,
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
    local out,seen,byName={},{},{}
    local SB=C_SpellBook
    local base=GetSpellBaseCooldown
    -- (one icon a spell: its ranks share a name and a cooldown; the later
    -- one in the spellbook, the higher rank, takes the place)
    local function add(id)
        id=C.number(id)
        if not id or seen[id] or not base then return end
        local ok,ms=pcall(base,id)
        if ok and C.number(ms) and ms>=20000 then
            seen[id]=true
            local nm=C.text((C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)) or (GetSpellInfo and GetSpellInfo(id)) or "")
            local at=nm~="" and byName[nm]
            if at then out[at]=id
            else
                out[#out+1]=id
                if nm~="" then byName[nm]=#out end
            end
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
                C.spellCooldown(a.cd,id)
                a:Show()
            else a:Hide() end
        end
    end,
})


---------------------------------------------------------------------------
-- Status: free bag slots, lowest durability, ammo / soul shards, gold.
---------------------------------------------------------------------------
local function rowPair(f,y,w)
    local l=text(f,11,{.62,.69,.75}); l:SetPoint("TOPLEFT",8,y); l:SetWidth(w*.5)
    local r=text(f,12,{.92,.95,.98}); r:SetPoint("TOPLEFT",w*.55,y-1); r:SetWidth(w*.45-6)
    return l,r
end
register("status",{title="Status",
    active=function() return true end,
    build=function(parent,w,h)
        local f=CreateFrame("Frame",nil,parent); f:SetSize(w,h); C.fill(f,.085,.115,.15)
        local o={frame=f,rows={}}
        local head=text(f,13,{.92,.95,.98}); head:SetPoint("TOPLEFT",8,-6); head:SetText("Status")
        for i=1,4 do local l,r=rowPair(f,-28-(i-1)*22,w); o.rows[i]={l,r} end
        o.note=text(f,11,{.88,.75,.25}); o.note:SetPoint("TOPLEFT",8,-122); o.note:SetWidth(w-16)
        return o
    end,
    update=function(o)
        local free=0
        if C_Container and C_Container.GetContainerNumFreeSlots then
            for bag=0,4 do local ok,n=pcall(C_Container.GetContainerNumFreeSlots,bag); free=free+((ok and C.number(n)) or 0) end
        end
        local low
        for slot=1,18 do
            local cur,max=GetInventoryItemDurability(slot)
            cur,max=C.number(cur),C.number(max)
            if cur and max and max>0 then low=math.min(low or 1,cur/max) end
        end
        local _,class=UnitClass("player")
        local extraName,extra
        if class=="WARLOCK" then
            extraName="Soul shards"; extra=(C_Item and C_Item.GetItemCount and C_Item.GetItemCount(6265)) or (GetItemCount and GetItemCount(6265)) or 0
        elseif class=="HUNTER" or class=="ROGUE" or class=="WARRIOR" then
            local n=GetInventoryItemCount and GetInventoryItemCount("player",0)
            if C.number(n) and n>0 then extraName="Ammo"; extra=n end
        end
        local money=GetMoney and GetMoney() or 0
        local data={{"Bags",free.." free"},{"Durability",low and (math.floor(low*100+.5).."%") or "-"}}
        if extraName then data[#data+1]={extraName,tostring(extra)} end
        data[#data+1]={"Gold",C.money(money>=100 and money-money%100 or money)}
        for i,r in ipairs(o.rows) do
            local d=data[i]
            r[1]:SetText(d and d[1] or ""); r[2]:SetText(d and d[2] or "")
            r[2]:SetTextColor(.92,.95,.98)
            if d and d[1]=="Durability" and low then
                if low<.25 then r[2]:SetTextColor(1,.35,.3) elseif low<.5 then r[2]:SetTextColor(.95,.8,.3) end
            end
            if d and d[1]=="Bags" and free<=2 then r[2]:SetTextColor(1,.35,.3) end
        end
        local notes={}
        if low and low<.5 then notes[#notes+1]="Repair soon" end
        if free<=2 then notes[#notes+1]="Bags full" end
        o.note:SetText(table.concat(notes," · "))
    end,
})

---------------------------------------------------------------------------
-- Buffs: procs (short) first, then your long buffs, and your own class
-- buffs that have run out.
---------------------------------------------------------------------------
local OWNBUFFS={DRUID={1126,467},PRIEST={1243,588},MAGE={1459,168},WARLOCK={687,706},WARRIOR={6673},SHAMAN={324}}
local function spellName(id) return (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)) or (GetSpellInfo and GetSpellInfo(id)) end
register("buffs",{title="Buffs",
    active=function() return true end,
    build=function(parent,w,h)
        local f=CreateFrame("Frame",nil,parent); f:SetSize(w,h); C.fill(f,.085,.115,.15)
        local o={frame=f,rows={}}
        for i=1,4 do
            local r=CreateFrame("Frame",nil,f); r:SetSize(w-12,30); r:SetPoint("TOPLEFT",6,-6-(i-1)*34)
            r.icon=r:CreateTexture(nil,"ARTWORK"); r.icon:SetSize(28,28); r.icon:SetPoint("LEFT")
            r.icon:SetTexCoord(.08,.92,.08,.92)
            r.cd=CreateFrame("Cooldown",nil,r,"CooldownFrameTemplate"); r.cd:SetAllPoints(r.icon)
            if r.cd.SetHideCountdownNumbers then r.cd:SetHideCountdownNumbers(true) end
            r.text=text(r,11,{.86,.9,.93}); r.text:SetPoint("LEFT",r.icon,"RIGHT",6,0); r.text:SetWidth(w-52)
            r.rim=r:CreateTexture(nil,"OVERLAY"); r.rim:SetPoint("TOPLEFT",r.icon,-2,2); r.rim:SetPoint("BOTTOMRIGHT",r.icon,2,-2)
            r.rim:SetColorTexture(.91,.76,.29,.45); r.rim:Hide()
            r:Hide()
            o.rows[i]=r
        end
        return o
    end,
    update=function(o)
        local list={}
        local get=C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
        local now=GetTime()
        for i=1,40 do
            if not get then break end
            local ok,a=pcall(get,"player",i,"HELPFUL")
            if not ok or not a then break end
            local dur=C.number(a.duration)
            local left=dur and dur>0 and C.number(a.expirationTime) and (a.expirationTime-now) or nil
            list[#list+1]={icon=a.icon,name=C.text(a.name),dur=dur,start=dur and C.number(a.expirationTime) and a.expirationTime-dur,
                left=left,proc=dur and dur>0 and dur<=60}
        end
        -- (in combat your buffs can't be read: the ones you went in with, as
        -- long as they last)
        if #list>0 or not (InCombatLockdown and InCombatLockdown()) then o.known=list
        else
            for _,a in ipairs(o.known or {}) do
                local ends=a.start and a.dur and a.dur>0 and a.start+a.dur
                if not ends or ends>now then a.left=ends and ends-now or nil; list[#list+1]=a end
            end
        end
        -- procs first, then the rest by time left (longest last)
        table.sort(list,function(x,y)
            if x.proc~=y.proc then return x.proc and true or false end
            return (x.left or 1e9)<(y.left or 1e9)
        end)
        local rows={}
        local _,class=UnitClass("player")
        -- your class buffs that are missing
        for _,id in ipairs(OWNBUFFS[class] or {}) do
            local known=(IsPlayerSpell and IsPlayerSpell(id)) or (IsSpellKnown and IsSpellKnown(id))
            local name=spellName(id)
            if known and name then
                local have=false
                for _,a in ipairs(list) do if a.name==name then have=true end end
                if not have then
                    local tex=(C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(id)) or (GetSpellTexture and GetSpellTexture(id))
                    rows[#rows+1]={icon=tex,name=name,missing=true}
                end
            end
        end
        for _,a in ipairs(list) do if #rows<4 then rows[#rows+1]=a end end
        for i,r in ipairs(o.rows) do
            local a=rows[i]
            if a then
                r.icon:SetTexture(a.icon); r.icon:SetDesaturated(a.missing and true or false)
                local t=a.name
                if a.missing then t="|cffe07060"..t.." missing|r"
                elseif a.left then
                    local l=a.left
                    t=t.."  "..(l>=60 and (math.floor(l/60).."m") or (math.floor(l).."s"))
                end
                r.text:SetText(t)
                r.rim:SetShown(a.proc and true or false)
                if a.start and a.dur then pcall(r.cd.SetCooldown,r.cd,a.start,a.dur) else r.cd:Clear() end
                r:Show()
            else r:Hide() end
        end
    end,
})

---------------------------------------------------------------------------
-- Tick: the 2 s energy tick (rogue, cat) or the 5 s mana rule (casters).
---------------------------------------------------------------------------
local tick={energyAt=nil,energy=nil,manaSpent=nil,mana=nil}
local tickEvents=CreateFrame("Frame")
tickEvents:RegisterUnitEvent("UNIT_POWER_UPDATE","player")
tickEvents:SetScript("OnEvent",function(_,_,_,kind)
    local now=GetTime()
    if kind=="ENERGY" then
        local e=C.number(UnitPower("player",3))
        if e and tick.energy and e>tick.energy then tick.energyAt=now end
        tick.energy=e
    elseif kind=="MANA" then
        local m=C.number(UnitPower("player",0))
        if m and tick.mana and m<tick.mana then tick.manaSpent=now end
        tick.mana=m
    end
end)
local function usesEnergy()
    local _,class=UnitClass("player")
    if class=="ROGUE" then return true end
    return C.pad and C.pad.currentForm and C.pad.currentForm()=="cat"
end
local function usesMana()
    local _,class=UnitClass("player")
    if class=="WARRIOR" or class=="ROGUE" then return false end
    return (C.number(UnitPowerMax("player",0)) or 0)>0
end
local function energyStep(b) b:SetValue(((GetTime()-tick.energyAt)%2)/2) end
local function manaStep(b) b:SetValue(math.min(1,(GetTime()-tick.manaSpent)/5)) end
register("tick",{title="Tick",
    active=function() return usesEnergy() or usesMana() end,
    build=function(parent,w,h)
        local f=CreateFrame("Frame",nil,parent); f:SetSize(w,h); C.fill(f,.085,.115,.15)
        local o={frame=f}
        o.head=text(f,13,{.92,.95,.98}); o.head:SetPoint("TOPLEFT",8,-8)
        o.bar=statusBar(f,.89,.76,.29); o.bar:SetPoint("TOPLEFT",8,-30); o.bar:SetSize(w-16,12)
        o.sub=text(f,11,{.62,.69,.75}); o.sub:SetPoint("TOPLEFT",8,-46); o.sub:SetWidth(w-16)
        o.head2=text(f,13,{.92,.95,.98}); o.head2:SetPoint("TOPLEFT",8,-72)
        o.bar2=statusBar(f,.37,.56,.82); o.bar2:SetPoint("TOPLEFT",8,-94); o.bar2:SetSize(w-16,12)
        o.sub2=text(f,11,{.62,.69,.75}); o.sub2:SetPoint("TOPLEFT",8,-110); o.sub2:SetWidth(w-16)
        return o
    end,
    update=function(o)
        local now=GetTime()
        local e,m=usesEnergy(),usesMana()
        local function show(head,bar,sub,on) head:SetShown(on); bar:SetShown(on); sub:SetShown(on) end
        show(o.head,o.bar,o.sub,e)
        if e then
            o.head:SetText("Energy tick")
            local t=tick.energyAt and ((now-tick.energyAt)%2)/2 or 0
            o.bar:SetValue(t); C.animate(o.bar,tick.energyAt and energyStep or nil)
            o.sub:SetText(tick.energyAt and string.format("next in %.1fs",2-t*2) or "waiting for a tick")
        end
        show(o.head2,o.bar2,o.sub2,m)
        if m then
            o.head2:SetText("Mana (5 s rule)")
            local since=tick.manaSpent and now-tick.manaSpent
            if since and since<5 then
                o.bar2:SetValue(since/5); C.animate(o.bar2,manaStep); o.sub2:SetText(string.format("regen in %.1fs",5-since))
            else C.animate(o.bar2,nil); o.bar2:SetValue(1); o.sub2:SetText("regenerating") end
        end
    end,
})

---------------------------------------------------------------------------
-- Totems (shaman): each element's totem with time left.
---------------------------------------------------------------------------
local ELEMENT={"Fire","Earth","Water","Air"}
register("totems",{title="Totems",
    active=function() local _,c=UnitClass("player"); return c=="SHAMAN" end,
    build=function(parent,w,h)
        local f=CreateFrame("Frame",nil,parent); f:SetSize(w,h); C.fill(f,.085,.115,.15)
        local o={frame=f,rows={}}
        for i=1,4 do
            local r=CreateFrame("Frame",nil,f); r:SetSize(w-12,30); r:SetPoint("TOPLEFT",6,-6-(i-1)*34)
            r.icon=r:CreateTexture(nil,"ARTWORK"); r.icon:SetSize(28,28); r.icon:SetPoint("LEFT"); r.icon:SetTexCoord(.08,.92,.08,.92)
            r.cd=CreateFrame("Cooldown",nil,r,"CooldownFrameTemplate"); r.cd:SetAllPoints(r.icon)
            if r.cd.SetReverse then r.cd:SetReverse(true) end
            r.text=text(r,11,{.86,.9,.93}); r.text:SetPoint("LEFT",r.icon,"RIGHT",6,0); r.text:SetWidth(w-52)
            o.rows[i]=r
        end
        return o
    end,
    update=function(o)
        local now=GetTime()
        for i,r in ipairs(o.rows) do
            local ok,have,name,start,dur,icon=pcall(GetTotemInfo,i)
            if ok and have and C.text(name)~="" then
                r.icon:SetTexture(icon); r.icon:SetAlpha(1)
                local left=C.number(start) and C.number(dur) and (start+dur-now)
                r.text:SetText(C.text(name)..(left and left>0 and (left>=60 and string.format("  %d:%02d",left/60,left%60) or string.format("  %ds",left)) or ""))
                pcall(r.cd.SetCooldown,r.cd,start,dur)
            else
                r.icon:SetTexture("Interface/Buttons/UI-EmptySlot-Disabled"); r.icon:SetAlpha(.4)
                r.text:SetText("|cff6a7680"..ELEMENT[i]..": none|r"); r.cd:Clear()
            end
        end
    end,
})

---------------------------------------------------------------------------
-- Slots
---------------------------------------------------------------------------
local built={}      -- card id -> instance
local placed={}     -- card id -> slot it was put in
local function slotList(raw,centerOnly)
    local out,seen={},{}
    local function add(id)
        if type(id)~="string" or id=="" or id=="none" or id=="same" or seen[id] then return end
        local def=CARDS[id]
        if not def or (def.center and not centerOnly) then return end
        seen[id]=true
        out[#out+1]=id
    end
    if type(raw)=="table" then
        for _,id in ipairs(raw) do add(id) end
    else
        add(raw)
    end
    return out
end
C.cardSlotList=slotList
local slotHolders,slotSwaps={},{}
local SWAP_ATLASES={"common-icon-rotate-right","Glue-RefreshIcon","transmog-icon-revert"}
local function applySwapIcon(tex)
    if C_Texture and C_Texture.GetAtlasInfo then
        for _,atlas in ipairs(SWAP_ATLASES) do
            local ok,info=pcall(C_Texture.GetAtlasInfo,atlas)
            if ok and info and (not info.width or info.width>0) and tex.SetAtlas then
                tex:SetAtlas(atlas); tex:SetVertexColor(.82,.91,1,1); return
            end
        end
    end
    tex:SetTexture("Interface/Buttons/UI-RefreshButton")
    tex:SetVertexColor(.82,.91,1,1)
end
local function ensureSwapButton(dock,slot)
    if slotSwaps[slot] then return slotSwaps[slot] end
    local sw=CreateFrame("Button","ThorCompanionCardSwap_"..slot,dock,"SecureHandlerClickTemplate")
    sw:SetSize(22,22)
    local x=slot=="left" and 156 or slot=="right" and 398 or 440
    sw:SetPoint("TOPLEFT",dock,"TOPLEFT",x,-2)
    sw:SetFrameLevel(dock:GetFrameLevel()+16)
    sw:RegisterForClicks("AnyUp")
    local bg=C.fill(sw,.11,.16,.22,.94)
    for _,e in ipairs({{"TOPLEFT","TOPRIGHT",true},{"BOTTOMLEFT","BOTTOMRIGHT",true},
        {"TOPLEFT","BOTTOMLEFT",false},{"TOPRIGHT","BOTTOMRIGHT",false}}) do
        local t=sw:CreateTexture(nil,"BORDER")
        t:SetPoint(e[1]); t:SetPoint(e[2])
        if e[3] then t:SetHeight(1) else t:SetWidth(1) end
        t:SetColorTexture(.32,.46,.60,.95)
    end
    local icon=sw:CreateTexture(nil,"ARTWORK")
    icon:SetSize(16,16); icon:SetPoint("CENTER")
    applySwapIcon(icon)
    sw:SetAttribute("_onclick",[[
        local n=self:GetAttribute("count") or 0
        if n<=1 then return end
        local idx=(self:GetAttribute("idx") or 1)%n+1
        self:SetAttribute("idx",idx)
        for i=1,n do
            local h=self:GetFrameRef("h"..i)
            if h then if i==idx then h:Show() else h:Hide() end end
        end
    ]])
    sw:Hide()
    sw.bg,sw.icon=bg,icon
    slotHolders[slot]={}
    slotSwaps[slot]=sw
    return sw
end
local function slotHolder(dock,slot,i)
    slotHolders[slot]=slotHolders[slot] or {}
    local h=slotHolders[slot][i]
    if not h then
        h=CreateFrame("Frame",nil,dock)
        h:SetSize(SLOT[slot].w,H)
        h:SetPoint("TOPLEFT",dock,"TOPLEFT",SLOT[slot].x,-1)
        h:SetFrameLevel(dock:GetFrameLevel()+6)
        h:Hide()
        slotHolders[slot][i]=h
    end
    return h
end
local function instance(id,dock,slot,parent)
    local def=CARDS[id]
    if not def then return end
    -- (the pet and party cards' buttons are secure: built once, at 150, out of combat)
    local sw=(def.secure and not def.center) and 150 or SLOT[slot].w
    local o=built[id]
    if o and o.width~=sw then o.frame:Hide(); o=nil end
    if not o then
        if def.secure and combat() then return end
        o=def.build(parent or dock,sw,H); o.width=sw; built[id]=o; placed[id]=nil
        -- (a secure card is shown and hidden by the game itself, also in combat)
        if def.visibility then RegisterStateDriver(o.frame,"visibility",def.visibility) end
    end
    local host=parent or dock
    local placeKey=slot..":"..tostring(parent)
    if placed[id]~=placeKey and not (def.secure and combat()) then
        if o.frame:GetParent()~=host then o.frame:SetParent(host) end
        o.frame:SetFrameLevel(host:GetFrameLevel()+1)
        o.frame:ClearAllPoints()
        if parent then
            o.frame:SetPoint("TOPLEFT",host,"TOPLEFT",(SLOT[slot].w-sw)/2,0)
        else
            o.frame:SetPoint("TOPLEFT",dock,"TOPLEFT",SLOT[slot].x+(SLOT[slot].w-sw)/2,-1)
        end
        placed[id]=placeKey
    end
    return o
end
local function assigned()
    local s=settings()
    local center=slotList(s.center,true)
    if #center>0 then return {center=center} end
    -- (in a group the "in a group" choice, when set, takes the side's place)
    local grouped=IsInGroup and IsInGroup()
    local left=slotList((grouped and s.leftGroup~=nil) and s.leftGroup or s.left,false)
    local right=slotList((grouped and s.rightGroup~=nil) and s.rightGroup or s.right,false)
    local seen,cleanRight={},{}
    for _,id in ipairs(left) do seen[id]=true end
    for _,id in ipairs(right) do if not seen[id] then cleanRight[#cleanRight+1]=id end end
    local out={}
    if #left>0 then out.left=left end
    if #cleanRight>0 then out.right=cleanRight end
    return out
end
---------------------------------------------------------------------------
-- Rolls card: group loot rolls on one side (Settings: right by default).
-- Out of combat it takes that side while a roll is open; in combat the card
-- already there stays and the Rolls card peeks out beside it (a glowing
-- strip with the count) - tap it to open the rolls over that card.
---------------------------------------------------------------------------
local rolls={expanded=false}
local function rollsSide()
    local s=settings()
    local side=s.rolls or "right"
    if side~="left" and side~="right" then return nil end
    -- (a middle card holds the whole panel: rolls go over it on that side)
    return side
end
-- "full", "peek" or nil
local function rollsMode(a)
    local side=rollsSide()
    if not side or not C.lootRolls then return nil end
    local list=C.lootRolls()
    rolls.list=list
    if #list==0 then rolls.expanded=false return nil end
    local open=false
    for _,r in ipairs(list) do if r.open then open=true end end
    local id=a and (a[side] or a.center)
    local busy=id and CARDS[id] and CARDS[id].active()
    if not combat() or rolls.expanded or not busy then return "full",side end
    if not open then return nil end
    return "peek",side
end
local function buildRolls(dock)
    local f=CreateFrame("Frame",nil,dock)
    f:SetSize(150,H)
    f:SetFrameLevel(dock:GetFrameLevel()+12)
    f:EnableMouse(true)
    C.fill(f,.085,.11,.135)
    local head=CreateFrame("Button",nil,f); head:SetPoint("TOPLEFT",4,-2); head:SetSize(142,16)
    head.t=text(head,11,{.85,.71,.35}); head.t:SetPoint("LEFT")
    head.n=text(head,11,{.62,.69,.75}); head.n:SetPoint("RIGHT")
    head:SetScript("OnClick",function() if combat() then rolls.expanded=false end end)
    f.head=head
    f.rows={}
    for i=1,3 do
        local r=CreateFrame("Frame",nil,f); r:SetSize(142,40); r:SetPoint("TOPLEFT",4,-20-(i-1)*42)
        r.iconBtn=CreateFrame("Button",nil,r); r.iconBtn:SetSize(32,32); r.iconBtn:SetPoint("TOPLEFT",0,0)
        r.border=C.fill(r.iconBtn,1,1,1)
        r.icon=r.iconBtn:CreateTexture(nil,"ARTWORK"); r.icon:SetPoint("TOPLEFT",1,-1); r.icon:SetPoint("BOTTOMRIGHT",-1,1)
        r.icon:SetTexCoord(.08,.92,.08,.92)
        r.iconBtn:SetScript("OnClick",function() if r.id and C.openRollDetail then C.openRollDetail(r.id) end end)
        r.btn={}
        local x=35
        for _,v in ipairs({{1,"Need",{.16,.29,.18},{.75,.87,.59}},{2,"Greed",{.29,.26,.13},{.98,.78,.46}},{0,"Pass",{.27,.13,.12},{.97,.76,.76}}}) do
            local b=CreateFrame("Button",nil,r); b:SetSize(34,32); b:SetPoint("TOPLEFT",x,0); x=x+36
            b.bg=C.fill(b,v[3][1],v[3][2],v[3][3])
            b.t=C.label(b,10,v[4]); b.t:SetPoint("CENTER"); b.t:SetText(v[2])
            b:SetScript("OnClick",function() if r.id and C.lootRoll then C.lootRoll(r.id,v[1]) end end)
            r.btn[v[1]]=b
        end
        r.res=text(r,11,{.85,.88,.9}); r.res:SetPoint("TOPLEFT",37,-2); r.res:SetWidth(105)
        r.res2=text(r,10,{.55,.62,.68}); r.res2:SetPoint("TOPLEFT",37,-17); r.res2:SetWidth(105)
        r.timer=r:CreateTexture(nil,"ARTWORK"); r.timer:SetColorTexture(.78,.64,.35,1)
        r.timer:SetPoint("TOPLEFT",0,-35); r.timer:SetHeight(2)
        f.rows[i]=r
    end
    f.more=text(f,10,{.55,.62,.68}); f.more:SetPoint("BOTTOMRIGHT",-5,3)
    -- the peek: a strip with a pulsing glow and the count
    local p=CreateFrame("Button",nil,dock)
    p:SetSize(18,H); p:SetFrameLevel(dock:GetFrameLevel()+12)
    p.bg=C.fill(p,.36,.28,.1)
    p.glow=p:CreateTexture(nil,"OVERLAY"); p.glow:SetAllPoints(); p.glow:SetColorTexture(.95,.78,.35,.55)
    local ag=p.glow:CreateAnimationGroup(); ag:SetLooping("BOUNCE")
    local al=ag:CreateAnimation("Alpha"); al:SetFromAlpha(.15); al:SetToAlpha(1); al:SetDuration(.6)
    ag:Play(); p.anim=ag
    p.n=C.label(p,13,{1,.95,.8}); p.n:SetPoint("CENTER")
    p:SetScript("OnClick",function() rolls.expanded=true end)
    rolls.frame,rolls.peek=f,p
end
local function rollsTick(view)
    local a=assigned()
    local mode,side=rollsMode(a)
    if mode and not rolls.frame then buildRolls(view.dock) end
    if not rolls.frame then return end
    local f,p=rolls.frame,rolls.peek
    local shown=view.holder:IsShown()
    f:SetShown(shown and mode=="full")
    p:SetShown(shown and mode=="peek")
    if not mode then return end
    local slot=SLOT[side]
    if mode=="peek" then
        -- (on the card's inner edge, about a tenth of it)
        p:ClearAllPoints()
        p:SetPoint("TOPLEFT",view.dock,"TOPLEFT",stripX(side),-1)
        local n=0 for _,r in ipairs(rolls.list) do if r.open then n=n+1 end end
        p.n:SetText(n)
        return
    end
    f:ClearAllPoints(); f:SetPoint("TOPLEFT",view.dock,"TOPLEFT",slot.x,-1)
    local list=rolls.list
    local open=0 for _,r in ipairs(list) do if r.open then open=open+1 end end
    f.head.t:SetText(combat() and rolls.expanded and "Rolls  (tap to hide)" or "Rolls")
    f.head.n:SetText(open>0 and open or "")
    for i,row in ipairs(f.rows) do
        local e=list[i]
        if e then
            local r=e.roll
            row.id=r.id
            row.icon:SetTexture(e.icon)
            local q=C.lootQuality and C.lootQuality(e.quality) or {1,1,1}
            row.border:SetColorTexture(q[1],q[2],q[3],1)
            for k,b in pairs(row.btn) do
                local want=e.open and (k~=1 or e.canNeed) and (k~=2 or e.canGreed~=false)
                b:SetShown(want and true or false)
            end
            -- (no Need: Greed takes its place)
            if e.open and not e.canNeed then row.btn[2]:SetPoint("TOPLEFT",35,0); row.btn[2]:SetWidth(70); row.btn[0]:SetPoint("TOPLEFT",107,0)
            else row.btn[2]:SetPoint("TOPLEFT",71,0); row.btn[2]:SetWidth(34); row.btn[0]:SetPoint("TOPLEFT",107,0) end
            if e.open then row.res:SetText(""); row.res2:SetText("")
            else
                row.res:SetText((r.chose or "?")..(r.myRoll and (" roll "..r.myRoll) or ""))
                row.res2:SetText(r.winner and ((r.winner=="You" and "You won") or (r.winner=="nobody" and "Everyone passed") or ("Won by "..r.winner)) or "Waiting for others")
            end
            row.timer:SetShown(e.open)
            row.timer:SetWidth(math.max(1,142*e.left))
            row:Show()
        else row.id=nil; row:Hide() end
    end
    f.more:SetText(#list>3 and ("+"..(#list-3).." more") or "")
end
---------------------------------------------------------------------------
-- Chat card: whispers, party, raid (and guild, if chosen) messages. A new
-- message lights a strip on the card's side (or along the top, in the
-- middle) with the unread count; a tap opens the chat over that side - or
-- across the middle, wider - with Reply / Party / Raid buttons; a tap on
-- its header hides it again.
---------------------------------------------------------------------------
local chat={open=false,unread=0,last=nil,lines={}}
local KINDS={
    WHISPER={"whisper",{1,.5,1},"W"},WHISPER_INFORM={"whisper",{1,.5,1},"To"},
    BN_WHISPER={"whisper",{.25,.78,.92},"W"},BN_WHISPER_INFORM={"whisper",{.25,.78,.92},"To"},
    PARTY={"party",{.67,.67,1},"P"},PARTY_LEADER={"party",{.46,.78,1},"P"},
    RAID={"raid",{1,.5,0},"R"},RAID_LEADER={"raid",{1,.28,.04},"R"},RAID_WARNING={"raid",{1,.28,0},"RW"},
    INSTANCE_CHAT={"party",{1,.5,0},"I"},INSTANCE_CHAT_LEADER={"party",{1,.28,.04},"I"},
    GUILD={"guild",{.25,1,.25},"G"},OFFICER={"guild",{.25,.75,.25},"O"},
}
local function chatSettings()
    local s=settings()
    s.chat=s.chat or {side="right",whisper=true,party=true,raid=true,guild=false}
    return s.chat
end
local function short(name)
    local ok,n=pcall(function() return Ambiguate and Ambiguate(name,"short") or name end)
    return ok and n or name
end
local function addLine(event,msg,author)
    local k=KINDS[event:gsub("^CHAT_MSG_","")]
    if not k then return end
    local cs=chatSettings()
    if not cs[k[1]] then return end
    local who=C.readable(author) and short(author) or "?"
    local text=C.readable(msg) and msg or "(hidden by the game)"
    local line={kind=k[1],color=k[2],tag=k[3],who=who,text=text,mine=event:find("INFORM") or (C.readable(author) and short(author)==UnitName("player"))}
    chat.lines[#chat.lines+1]=line
    if #chat.lines>60 then table.remove(chat.lines,1) end
    if k[1]=="whisper" and not event:find("INFORM") then chat.last=who end
    if not line.mine and not chat.open then chat.unread=chat.unread+1; chat.newest=k[1] end
    if chat.smf then chat.add(line) end
end
do
    local ev=CreateFrame("Frame")
    for e in pairs(KINDS) do pcall(ev.RegisterEvent,ev,"CHAT_MSG_"..e) end
    ev:SetScript("OnEvent",function(_,event,msg,author) pcall(addLine,event,msg,author) end)
end
local function buildChat(dock)
    local f=CreateFrame("Frame",nil,dock)
    f:SetFrameLevel(dock:GetFrameLevel()+14)
    f:EnableMouse(true)
    C.fill(f,.085,.11,.135)
    local head=CreateFrame("Button",nil,f); head:SetPoint("TOPLEFT",4,-2); head:SetPoint("TOPRIGHT",-4,-2); head:SetHeight(16)
    head.t=text(head,11,{.85,.71,.35}); head.t:SetPoint("LEFT"); head.t:SetText("Chat  (tap to hide)")
    head:SetScript("OnClick",function() chat.open=false end)
    local smf=CreateFrame("ScrollingMessageFrame",nil,f)
    smf:SetPoint("TOPLEFT",4,-20); smf:SetPoint("BOTTOMRIGHT",-4,32)
    smf:SetFontObject(GameFontHighlightSmall)
    smf:SetJustifyH("LEFT"); smf:SetFading(false); smf:SetMaxLines(120)
    if smf.SetInsertMode then pcall(smf.SetInsertMode,smf,"BOTTOM") end
    smf:EnableMouseWheel(true)
    smf:SetScript("OnMouseWheel",function(self,d) if d>0 then self:ScrollUp() else self:ScrollDown() end end)
    -- (drag to scroll as well)
    smf:EnableMouse(true)
    smf:SetScript("OnMouseDown",function(self) local _,y=GetCursorPosition(); self.dragY=y end)
    smf:SetScript("OnMouseUp",function(self) self.dragY=nil end)
    smf:SetScript("OnUpdate",function(self)
        if not self.dragY then return end
        local _,y=GetCursorPosition()
        local step=14*(self:GetEffectiveScale() or 1)
        while y-self.dragY>step do self:ScrollDown(); self.dragY=self.dragY+step end
        while self.dragY-y>step do self:ScrollUp(); self.dragY=self.dragY-step end
    end)
    chat.smf=smf
    function chat.add(l)
        local name=l.mine and ("|cff9aa6b0"..l.tag.." "..l.who..":|r ") or (l.tag.." |cffffffff"..l.who..":|r ")
        pcall(smf.AddMessage,smf,name..l.text,l.color[1],l.color[2],l.color[3])
    end
    for _,l in ipairs(chat.lines) do chat.add(l) end
    f.btns={}
    for i,v in ipairs({{"Reply",function() if chat.last then C.chatEntry("WHISPER",chat.last) end end},
            {"Party",function() C.chatEntry("PARTY") end},{"Raid",function() C.chatEntry("RAID") end}}) do
        local b=CreateFrame("Button",nil,f); b:SetHeight(26)
        b.bg=C.fill(b,.105,.13,.16)
        b.t=C.label(b,11,{.85,.88,.9}); b.t:SetPoint("CENTER"); b.t:SetText(v[1])
        b:SetScript("OnClick",v[2])
        f.btns[i]=b
    end
    -- the strip
    local p=CreateFrame("Button",nil,dock)
    p:SetFrameLevel(dock:GetFrameLevel()+13)
    p.bg=C.fill(p,.3,.16,.3)
    p.glow=p:CreateTexture(nil,"OVERLAY"); p.glow:SetAllPoints(); p.glow:SetColorTexture(1,.5,1,.55)
    local ag=p.glow:CreateAnimationGroup(); ag:SetLooping("BOUNCE")
    local al=ag:CreateAnimation("Alpha"); al:SetFromAlpha(.15); al:SetToAlpha(1); al:SetDuration(.6)
    ag:Play()
    p.n=C.label(p,13,{1,.95,1}); p.n:SetPoint("CENTER")
    p:SetScript("OnClick",function() chat.open=true end)
    chat.frame,chat.peek=f,p
end
local function chatTick(view)
    local cs=chatSettings()
    local side=cs.side
    if side~="left" and side~="right" and side~="middle" then
        if chat.frame then chat.frame:Hide(); chat.peek:Hide() end
        return
    end
    if not chat.frame then buildChat(view.dock) end
    local f,p=chat.frame,chat.peek
    local shown=view.holder:IsShown()
    if chat.open then chat.unread=0 end
    f:SetShown(shown and chat.open)
    p:SetShown(shown and not chat.open and chat.unread>0)
    local d=view.dock
    if chat.open then
        f:ClearAllPoints()
        local w=side=="middle" and 300 or 150
        f:SetSize(w,H)
        local slot=side=="middle" and SLOT.center or SLOT[side]
        f:SetPoint("TOPLEFT",d,"TOPLEFT",slot.x,-1)
        local bw=(w-8-8)/3
        for i,b in ipairs(f.btns) do
            b:ClearAllPoints(); b:SetWidth(bw); b:SetPoint("BOTTOMLEFT",4+(i-1)*(bw+4),4)
        end
        f.btns[1]:SetAlpha(chat.last and 1 or .4)
        return
    end
    if not p:IsShown() then return end
    p.n:SetText(chat.unread)
    local c=({whisper={1,.5,1},party={.67,.67,1},raid={1,.5,0},guild={.25,1,.25}})[chat.newest or "whisper"]
    p.glow:SetColorTexture(c[1],c[2],c[3],.6)
    p:ClearAllPoints()
    if side=="middle" then
        -- (a small button under the D-pad's Right and the face buttons'
        -- X, in the corner gaps beside Down and B)
        local dcx,fcx=C.cardCrosses()
        local w=math.max(48,math.min(120,(fcx-dcx)-52))
        p:SetSize(w,28)
        p:SetPoint("CENTER",d,"TOPLEFT",(dcx+fcx)/2,-110)
        p.n:SetText("Chat "..chat.unread)
        return
    end
    -- (beside the rolls strip, when both are on: each takes half)
    local rp=rolls.peek
    local both=rp and rp:IsShown() and (settings().rolls or "right")==side
    local h=both and H/2-1 or H
    p:SetSize(18,h)
    p:SetPoint("TOPLEFT",d,"TOPLEFT",stripX(side),both and -(H/2+1) or -1)
    if both then rp:SetHeight(H/2-1) end
end
function C.chatOpen(v) chat.open=v end
-- the chat open across the middle: side cards step aside, pads to the edges
function C.chatWide()
    local cs=C.db and chatSettings()
    return chat.open and cs and cs.side=="middle" or false
end

---------------------------------------------------------------------------
-- Group card: party invites, ready checks, summons and resurrects waiting
-- for an answer (Settings: right by default). It takes its side straight
-- away - these time out - in combat too; a tap on its header tucks it into
-- a blue strip on the card's inner edge, a tap on the strip brings it back.
-- Answered on the game's own popup instead, it clears as well.
---------------------------------------------------------------------------
local group={list={},tucked=false}
local function groupSide()
    local s=settings()
    local side=s.group or "right"
    return (side=="left" or side=="right") and side or nil
end
local function addRequest(r)
    for i=#group.list,1,-1 do if group.list[i].kind==r.kind then table.remove(group.list,i) end end
    group.list[#group.list+1]=r
    group.tucked=false
end
local function dropRequest(kind)
    for i=#group.list,1,-1 do if group.list[i].kind==kind then table.remove(group.list,i) end end
end
local function gcall(fn,...) if type(fn)=="function" then pcall(fn,...) end end
do
    local ev=CreateFrame("Frame")
    for _,e in ipairs({"PARTY_INVITE_REQUEST","PARTY_INVITE_CANCEL","GROUP_ROSTER_UPDATE","GROUP_JOINED",
        "READY_CHECK","READY_CHECK_CONFIRM","READY_CHECK_FINISHED","CONFIRM_SUMMON","CANCEL_SUMMON",
        "RESURRECT_REQUEST","PLAYER_ALIVE","PLAYER_UNGHOST"}) do pcall(ev.RegisterEvent,ev,e) end
    ev:SetScript("OnEvent",function(_,event,a1,a2)
        local now=GetTime()
        if event=="PARTY_INVITE_REQUEST" then
            addRequest({kind="invite",title="Party invite",text=(C.readable(a1) and a1 or "Someone").." invites you",
                ends=now+60,len=60,yes="Accept",no="Decline",
                accept=function() gcall(AcceptGroup) end,decline=function() gcall(DeclineGroup) end})
        elseif event=="PARTY_INVITE_CANCEL" or ((event=="GROUP_ROSTER_UPDATE" or event=="GROUP_JOINED") and IsInGroup and IsInGroup()) then
            dropRequest("invite")
        elseif event=="READY_CHECK" then
            local len=C.number(a2) or 35
            local me=UnitName("player")
            addRequest({kind="ready",title="Ready check",text=(C.readable(a1) and a1 or "Leader")..": ready?",
                ends=now+len,len=len,yes="Ready",no="Not ready",dots=true,
                answered=C.readable(a1) and a1==me or false,
                accept=function() gcall(ConfirmReadyCheck,true) end,decline=function() gcall(ConfirmReadyCheck,false) end})
        elseif event=="READY_CHECK_FINISHED" then
            for _,r in ipairs(group.list) do if r.kind=="ready" then r.finished=now end end
        elseif event=="CONFIRM_SUMMON" then
            local S=C_SummonInfo
            local who=S and S.GetSummonConfirmSummoner and S.GetSummonConfirmSummoner()
            local where=S and S.GetSummonConfirmAreaName and S.GetSummonConfirmAreaName()
            local left=C.number(S and S.GetSummonConfirmTimeLeft and S.GetSummonConfirmTimeLeft()) or 120
            addRequest({kind="summon",title="Summon",text=(C.readable(who) and who or "Someone").." summons you",
                sub=C.readable(where) and ("to "..where) or nil,ends=now+left,len=left,yes="Accept",no="Decline",
                accept=function() gcall(S and S.ConfirmSummon) end,decline=function() gcall(S and S.CancelSummon) end})
        elseif event=="CANCEL_SUMMON" then
            dropRequest("summon")
        elseif event=="RESURRECT_REQUEST" then
            addRequest({kind="rez",title="Resurrect",text=(C.readable(a1) and a1 or "Someone").." wants to resurrect you",
                ends=now+60,len=60,yes="Accept",no="Decline",
                accept=function() gcall(AcceptResurrect) end,decline=function() gcall(DeclineResurrect) end})
        elseif event=="PLAYER_ALIVE" or event=="PLAYER_UNGHOST" then
            if not UnitIsDeadOrGhost("player") then dropRequest("rez") end
        end
    end)
end
-- the ready check's answers: { name, state ("ready", "notready", "waiting") }
local function readyDots()
    local out={}
    local raid=IsInRaid and IsInRaid()
    local n=raid and (GetNumGroupMembers() or 0) or ((GetNumSubgroupMembers and GetNumSubgroupMembers()) or 0)
    local units={}
    if raid then for i=1,n do units[#units+1]="raid"..i end
    else units[1]="player"; for i=1,n do units[#units+1]="party"..i end end
    for _,u in ipairs(units) do
        local ok,st=pcall(GetReadyCheckStatus,u)
        local nm=UnitName(u)
        if ok and C.readable(st) and st and C.readable(nm) then out[#out+1]={nm,st} end
    end
    return out
end
local function buildGroup(dock)
    local f=CreateFrame("Frame",nil,dock)
    f:SetSize(150,H); f:SetFrameLevel(dock:GetFrameLevel()+15); f:EnableMouse(true)
    C.fill(f,.08,.105,.14)
    local head=CreateFrame("Button",nil,f); head:SetPoint("TOPLEFT",5,-3); head:SetSize(140,16)
    head.t=text(head,11,{.52,.72,.92}); head.t:SetPoint("LEFT")
    head.r=text(head,10,{.52,.72,.92}); head.r:SetPoint("RIGHT")
    head:SetScript("OnClick",function() group.tucked=true end)
    f.head=head
    f.big=C.label(f,13,{1,1,1}); f.big:SetPoint("TOPLEFT",6,-22); f.big:SetWidth(138); f.big:SetJustifyH("LEFT")
    if f.big.SetWordWrap then f.big:SetWordWrap(true) end
    f.sub=text(f,10,{.55,.62,.68}); f.sub:SetPoint("TOPLEFT",6,-56); f.sub:SetWidth(138)
    f.timer=f:CreateTexture(nil,"ARTWORK"); f.timer:SetColorTexture(.22,.54,.87,1); f.timer:SetPoint("TOPLEFT",6,-72); f.timer:SetHeight(3)
    f.dots={}
    for i=1,6 do
        local col,row=(i-1)%2,math.floor((i-1)/2)
        local d=f:CreateTexture(nil,"ARTWORK"); d:SetSize(8,8); d:SetPoint("TOPLEFT",6+col*70,-60-row*13)
        local t=text(f,10,{.66,.71,.74}); t:SetPoint("LEFT",d,"RIGHT",3,0); t:SetWidth(56)
        f.dots[i]={d=d,t=t}
    end
    f.yes=CreateFrame("Button",nil,f); f.yes:SetSize(67,32); f.yes:SetPoint("BOTTOMLEFT",5,14)
    C.fill(f.yes,.16,.29,.18); f.yes.t=C.label(f.yes,12,{.75,.87,.59}); f.yes.t:SetPoint("CENTER")
    f.no=CreateFrame("Button",nil,f); f.no:SetSize(67,32); f.no:SetPoint("BOTTOMRIGHT",-5,14)
    C.fill(f.no,.27,.13,.12); f.no.t=C.label(f.no,12,{.97,.76,.76}); f.no.t:SetPoint("CENTER")
    local function answer(yes)
        local r=group.list[#group.list]
        if not r then return end
        if yes then r.accept() else r.decline() end
        if r.dots then r.answered=true else dropRequest(r.kind) end
    end
    f.yes:SetScript("OnClick",function() answer(true) end)
    f.no:SetScript("OnClick",function() answer(false) end)
    f.more=text(f,10,{.55,.62,.68}); f.more:SetPoint("BOTTOMRIGHT",-6,2)
    local p=CreateFrame("Button",nil,dock)
    p:SetSize(18,H); p:SetFrameLevel(dock:GetFrameLevel()+13)
    C.fill(p,.05,.17,.3)
    p.glow=p:CreateTexture(nil,"OVERLAY"); p.glow:SetAllPoints(); p.glow:SetColorTexture(.22,.54,.87,.6)
    local ag=p.glow:CreateAnimationGroup(); ag:SetLooping("BOUNCE")
    local al=ag:CreateAnimation("Alpha"); al:SetFromAlpha(.15); al:SetToAlpha(1); al:SetDuration(.6)
    ag:Play()
    p.n=C.label(p,12,{1,1,1}); p.n:SetPoint("CENTER")
    p:SetScript("OnClick",function() group.tucked=false end)
    group.frame,group.peek=f,p
end
local function groupTick(view)
    local now=GetTime()
    -- (gone when timed out, or a finished ready check after a moment)
    for i=#group.list,1,-1 do
        local r=group.list[i]
        if now>r.ends+1 or (r.finished and now-r.finished>3) then table.remove(group.list,i) end
    end
    -- (a summon answered on the game's popup)
    for i=#group.list,1,-1 do
        local r=group.list[i]
        if r.kind=="summon" and C_SummonInfo and C_SummonInfo.GetSummonConfirmSummoner and not C_SummonInfo.GetSummonConfirmSummoner() then table.remove(group.list,i) end
    end
    local side=groupSide()
    local r=group.list[#group.list]
    if not group.frame then if not (side and r) then return end buildGroup(view.dock) end
    local f,p=group.frame,group.peek
    local shown=view.holder:IsShown() and side and r and true or false
    f:SetShown(shown and not group.tucked)
    p:SetShown(shown and group.tucked)
    if not shown then group.tucked=false return end
    local slot=SLOT[side]
    if group.tucked then
        p:ClearAllPoints()
        p:SetPoint("TOPLEFT",view.dock,"TOPLEFT",stripX(side),-1)
        p.n:SetText(#group.list>1 and #group.list or "!")
        return
    end
    f:ClearAllPoints(); f:SetPoint("TOPLEFT",view.dock,"TOPLEFT",slot.x,-1)
    f.head.t:SetText(r.title)
    local left=math.max(0,r.ends-now)
    f.head.r:SetText(r.finished and "done" or (left>=60 and string.format("%d:%02d",math.floor(left/60),left%60) or (math.ceil(left).."s")))
    f.big:SetText(r.text)
    f.sub:SetText(r.sub or "")
    f.sub:SetShown(not r.dots)
    f.timer:SetShown(not r.dots and not r.finished)
    f.timer:SetWidth(math.max(1,138*left/(r.len or 60)))
    local dots=r.dots and readyDots() or {}
    for i,d in ipairs(f.dots) do
        local x=dots[i]
        if x then
            local c=x[2]=="ready" and {.39,.6,.13} or (x[2]=="notready" and {.89,.29,.29} or {.37,.37,.37})
            d.d:SetColorTexture(c[1],c[2],c[3],1); d.t:SetText(x[1]); d.d:Show(); d.t:Show()
        else d.d:Hide(); d.t:Hide() end
    end
    local ask=not r.answered and not r.finished
    f.yes:SetShown(ask); f.no:SetShown(ask)
    f.yes.t:SetText(r.yes or "Accept"); f.no.t:SetText(r.no or "Decline")
    f.more:SetText(#group.list>1 and ("+"..(#group.list-1).." more") or "")
end
function C.groupShowing()
    local side=groupSide()
    return group.frame and group.frame:IsShown() and side or nil
end

function C.rollsShowing()
    local mode,side=rollsMode(C.db and assigned() or nil)
    return mode=="full" and side or nil
end

-- can this slot's card come up during a fight? (a pet only for a class
-- that has one, or while one is out)
local PETS={HUNTER=true,WARLOCK=true,MAGE=true}
local function mayShow(id)
    if not id then return false end
    if id~="pet" then return true end
    local _,class=UnitClass("player")
    return PETS[class] or CARDS.pet.active()
end
-- where the crosses go: (D-pad centre, face buttons centre)
-- fight: where they have to be when a fight starts (see below)
function C.cardCrosses(fight)
    if not C.db then return 150,426 end
    if C.chatWide and C.chatWide() then return 66,510 end
    local a=assigned()
    local rs=C.rollsShowing and C.rollsShowing()
    local gs=C.groupShowing and C.groupShowing()
    local function on(id) return id and CARDS[id] and CARDS[id].active() end
    local function anyOn(list)
        for _,id in ipairs(list or {}) do if on(id) then return true end end
        return false
    end
    local function anyMay(list)
        for _,id in ipairs(list or {}) do if mayShow(id) then return true end end
        return false
    end
    -- tap to cast: the crosses can't move in combat, so as it starts
    -- (PadView.lua) they go where no card can cover them, and stay there;
    -- out of combat they follow the cards that show, as below
    if (fight or combat()) and C.tapCastOn and C.tapCastOn() then
        if anyMay(a.center) then return 66,510 end
        return anyMay(a.left) and 222 or 150,anyMay(a.right) and 354 or 426
    end
    if (rs or gs) and not a.center then
        local l=anyOn(a.left) or rs=="left" or gs=="left"
        local r=anyOn(a.right) or rs=="right" or gs=="right"
        return l and 222 or 150,r and 354 or 426
    end
    if a.center then
        if anyOn(a.center) then return 66,510 end
        return 150,426
    end
    return anyOn(a.left) and 222 or 150,anyOn(a.right) and 354 or 426
end
local wait=0
function C.cardsTick(view)
    if not C.db or not view or not view.dock then return end
    local now=GetTime()
    if now<wait then return end
    wait=now+.1
    local a=assigned()
    local inUse={}
    for _,slot in ipairs({"left","right","center"}) do
        local list=a[slot]
        local sw=ensureSwapButton(view.dock,slot)
        if list and #list>0 then
            local sig=table.concat(list,",")
            local curIdx=sw:GetAttribute("idx") or 1
            if curIdx<1 or curIdx>#list then curIdx=1 end
            if not combat() and sw.sig~=sig then
                sw.sig=sig
                sw:SetAttribute("count",#list)
                sw:SetAttribute("idx",curIdx)
                for i,id in ipairs(list) do
                    local h=slotHolder(view.dock,slot,i)
                    SecureHandlerSetFrameRef(sw,"h"..i,h)
                    h:SetShown(i==curIdx)
                end
                for i=#list+1,#(slotHolders[slot] or {}) do slotHolders[slot][i]:Hide() end
                sw:SetShown(#list>1 and view.holder:IsShown())
            elseif not combat() then
                sw:SetShown(#list>1 and view.holder:IsShown())
            end
            for i,id in ipairs(list) do
                local h=slotHolder(view.dock,slot,i)
                local o=instance(id,view.dock,slot,h)
                if o then
                    inUse[id]=true
                    local def=CARDS[id]
                    local on=def.active()
                    if not def.secure then o.frame:SetShown(on and view.holder:IsShown()) end
                    if on and i==curIdx then pcall(def.update,o) end
                end
            end
        elseif not combat() then
            sw.sig=nil
            sw:SetAttribute("count",0)
            sw:Hide()
            for _,h in ipairs(slotHolders[slot] or {}) do h:Hide() end
        end
    end
    -- (the wide chat: the side cards fade out of the way - secure ones only
    -- see-through in combat, where they can't be hidden)
    local wide=C.chatWide()
    for _,o in pairs(built) do pcall(o.frame.SetAlpha,o.frame,wide and 0 or 1) end
    for _,sw in pairs(slotSwaps) do pcall(sw.SetAlpha,sw,wide and 0 or 1) end
    if rolls.frame then rolls.frame:SetAlpha(wide and 0 or 1); rolls.peek:SetAlpha(wide and 0 or 1) end
    -- (the rolls strip back to full height; the chat strip halves it again)
    if rolls.peek then rolls.peek:SetHeight(H) end
    pcall(rollsTick,view)
    pcall(chatTick,view)
    pcall(groupTick,view)
    -- (the strips on one side share its edge, in equal parts)
    for _,side in ipairs({"left","right"}) do
        local strips={}
        local function add(p,sd) if p and p:IsShown() and sd==side and p:GetWidth()<30 then strips[#strips+1]=p end end
        add(rolls.peek,rollsSide()); add(chat.peek,C.db and chatSettings().side); add(group.peek,groupSide())
        if #strips>1 then
            local h=(H-(#strips-1)*2)/#strips
            local x=stripX(side)
            for i,p in ipairs(strips) do
                p:ClearAllPoints(); p:SetSize(18,h)
                p:SetPoint("TOPLEFT",view.dock,"TOPLEFT",x,-1-(i-1)*(h+2))
            end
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
    local slot,raw=(arg or ""):lower():match("^(%S*)%s*(.-)%s*$")
    local s=settings()
    if SLOT[slot] and raw~="" then
        if combat() then print("|cff66ccffThorCompanion|r: not in combat") return end
        if raw=="none" then s[slot]="none"; print("|cff66ccffThorCompanion|r: "..slot.." card: none") return end
        local list,bad={}
        for id in raw:gmatch("[^,%s]+") do
            if not CARDS[id] then bad=id break end
            if CARDS[id].center and slot~="center" then
                print("|cff66ccffThorCompanion|r: the "..id.." card only fits in the middle (card center "..id..")")
                return
            end
            list[#list+1]=id
        end
        if not bad and #list>0 then
            s[slot]=#list==1 and list[1] or list
            if slot=="center" then print("|cff66ccffThorCompanion|r: the middle card takes the whole panel; left / right are set aside while it's on") end
            print("|cff66ccffThorCompanion|r: "..slot.." card: "..table.concat(list,", "))
            return
        end
    end
    local function fmt(v) return type(v)=="table" and table.concat(v,",") or tostring(v) end
    print("|cff66ccffThorCompanion|r: cards left="..fmt(s.left).." right="..fmt(s.right).." center="..fmt(s.center)
        .."   (/thorcompanion card <left|right|center> <"..table.concat(ORDER,"|").."|none>)")
end

---------------------------------------------------------------------------
-- Procs on the main screen: Clearcasting and the like, big, under the
-- middle of the game's screen, with their time. Drawn by the game (an aura
-- container on you, filtered to the proc spells), so in combat too.
-- /thorcompanion procs on | off
---------------------------------------------------------------------------
local PROCS={
    16870,16886,                               -- druid: Clearcasting, Nature's Grace
    12536,                                     -- mage: Clearcasting
    15271,34754,                               -- priest: Spirit Tap, Clearcasting (Holy Concentration)
    16246,16257,16277,16278,16279,16280,       -- shaman: Clearcasting, Flurry
    12880,14201,14202,14203,14204,             -- warrior: Enrage
    12966,12967,12968,12969,12970,             -- warrior: Flurry
    14143,14149,                               -- rogue: Remorseless
    17941,34936,                               -- warlock: Shadow Trance, Backlash
    6150,                                      -- hunter: Quick Shots
    20050,20052,20053,20054,20055,             -- paladin: Vengeance
}
local procFrame
local function buildProcs()
    if procFrame or not auraContainer then return end
    local holder=CreateFrame("Frame","ThorCompanionProcs",UIParent)
    holder:SetSize(6*48,44)
    holder:SetPoint("CENTER",UIParent,"CENTER",0,-150)
    holder:SetFrameStrata("MEDIUM")
    local c=auraContainer(holder)
    if not c then return end
    local ids={}
    for _,id in ipairs(PROCS) do ids[id]=true end
    local ok=pcall(c.AddAuraGroup,c,"tcProcs","HELPFUL",{maxFrameCount=6,sortMethod=sortMethod("Expiration"),
        candidateFilters={includeSpellIDs=ids},
        layout={elementSpacing=6,groupSpacing=6,elementWidth=42,elementHeight=42,layoutIndex=1},
        initializeFrame=function(slot)
            pcall(slot.SetSize,slot,42,42)
            pcall(slot.EnableMouse,slot,false)
            local rim=slot:CreateTexture(nil,"BACKGROUND"); rim:SetPoint("TOPLEFT",-2,2); rim:SetPoint("BOTTOMRIGHT",2,-2)
            rim:SetColorTexture(.91,.76,.29,.9)
            local icon=slot:CreateTexture(nil,"ARTWORK"); icon:SetAllPoints(); icon:SetTexCoord(.08,.92,.08,.92)
            pcall(slot.SetIcon,slot,icon)
            local okC,cd=pcall(CreateFrame,"Cooldown",nil,slot,"CooldownFrameTemplate")
            if okC and cd then
                cd:SetAllPoints(icon)
                pcall(cd.SetReverse,cd,true); pcall(cd.SetDrawEdge,cd,false); pcall(cd.EnableMouse,cd,false)
                pcall(cd.SetHideCountdownNumbers,cd,false)
                pcall(slot.SetDurationCooldown,slot,cd)
            end
        end})
    if not ok then pcall(c.Hide,c) return end
    c:ClearAllPoints(); c:SetPoint("TOP",holder,"TOP",0,0)
    pcall(c.SetSize,c,6*48,44)
    pcall(c.SetUnit,c,"player")
    c:Show()
    procFrame=holder
    if C.placePiece then C.placePiece("procs",holder) end
end
local function syncProcs()
    local on=C.db and C.db.mainProcs~=false
    if on then buildProcs() end
    if procFrame and not combat() then procFrame:SetShown(on) end
end
do
    local f=CreateFrame("Frame")
    f:RegisterEvent("PLAYER_LOGIN")
    f:SetScript("OnEvent",function() syncProcs() end)
end
function C.procsCommand(arg)
    arg=(arg or ""):lower()
    if arg=="on" then C.db.mainProcs=nil elseif arg=="off" then C.db.mainProcs=false end
    syncProcs()
    print("|cff66ccffThorCompanion|r: procs on the main screen "..(C.db.mainProcs==false and "off" or "on").."  (/thorcompanion procs on | off)")
end

---------------------------------------------------------------------------
-- Cooldowns on the main screen, under the procs: the spells on your pads
-- (every layer: plain, LT, RT, LT + RT) with a cooldown of 20 s or more,
-- for all your forms, whatever you target. Which spells: from the binds, never from what
-- the game hides in combat; the timers go straight to the swipes.
-- /thorcompanion cooldowns on | off
---------------------------------------------------------------------------
local CDMAX,CDSIZE=10,34
local baseCd={}
local baseSecs={}
local function longSpell(id)
    if baseCd[id]~=nil then return baseCd[id] end
    if not GetSpellBaseCooldown then return false end
    local ok,ms=pcall(GetSpellBaseCooldown,id)
    ms=ok and C.number(ms)
    if ms==nil then return false end          -- (unreadable now: asked again later)
    baseCd[id]=ms>=20000; baseSecs[id]=ms/1000
    return baseCd[id]
end
local function spellOfSlot(slot)
    if not (slot and GetActionInfo) then return end
    local kind,id=GetActionInfo(slot)
    if kind=="spell" then return C.number(id) end
end
-- the long-cooldown spells on the pads, in pad order, one a name: those of
-- every kind of target (none, hostile, friendly) and every form, so a
-- cooldown still running doesn't go away with the target or the form
local CONDS={"N","H","F"}
local function padCooldownSpells()
    local P=C.pad
    if not (P and P.applied and P.profile) then return {} end
    local p=P.profile()
    local now=P.currentForm()
    local out,seen,formOf,short={},{},{},{}
    local forms={"none"}
    for _,f in ipairs(P.forms()) do forms[#forms+1]=f end
    local bars=P.gameButtons and P.gameButtons()
    for _,form in ipairs(forms) do for _,key in ipairs({"A","B","X","Y","Up","Down","Left","Right","LB","RB","L3","R3"}) do
        for _,layer in ipairs(P.LAYERS) do for _,cond in ipairs(CONDS) do
            local a,set=P.resolve(p,key,layer,cond,form)
            local id
            if a and a.t=="spell" then id=C.number(tonumber(a.v)) end
            if not a and not set then
                -- the game's own bar slot (or a form's bleed-through)
                local slot=form~="none" and P.bleed and P.bleed[form] and P.bleed[form][key] and P.bleed[form][key][layer]
                -- (the bar shows the form you're in; another form's as learned)
                if not slot and form~=now then slot=P.gameSlot and P.gameSlot(key,layer,form)
                elseif not slot then
                    local i=P.keyIndex and P.keyIndex()[key]
                    local btn=bars and bars[layer] and i and bars[layer][i]
                    slot=btn and P.slotOf(btn)
                end
                id=spellOfSlot(slot)
            end
            if id and not longSpell(id) then short[id]=form
            elseif id then
                local nm=C.text((C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)) or "",tostring(id))
                if not seen[nm] then seen[nm]=true; out[#out+1]=id; formOf[id]=form end
            end
        end end
    end end
    return out,formOf,short
end
-- When each shows, by the spell's name (C.db.cdWhen, Settings > Cooldowns):
-- "always", "combat", "calm" (out of combat), "cool" (while it's on cooldown)
-- or "off". Without a choice of
-- yours: always if it's on a pad, else off.
local function cdName(id) return C.text((C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)) or "","") end
-- "Feral Charge (Cat)", "Feral Charge - Cat" in a druid's bar: one spell with
-- a version for each form. The name without the form, and the form.
local function cdFamily(name,forms)
    local base,word=name:match("^(.-)%s*%(([^()]+)%)$")
    if not base then base,word=name:match("^(.-)%s+%-%s+(.+)$") end
    word=word and word:lower():gsub("^dire ",""):gsub(" form$","")
    if base and base~="" and word and forms[word] then return base,word end
    return name
end
-- Every long cooldown you have: those on the pads, then the rest of the
-- spellbook. {id,name,when,pad,versions={{id,form}}}
function C.cooldownChoices()
    local out,at={},{}
    local forms={}
    for _,f in ipairs(C.pad and C.pad.forms and C.pad.forms() or {}) do forms[f]=true end
    -- (known: only as one more version of a spell that's already here)
    local function add(id,onPad,form,known)
        local name=cdName(id)
        if name=="" then return end
        local base,own=cdFamily(name,forms)
        local c=at[base]
        if known and not (c and own) then return end
        if not c then
            c={id=id,name=base,pad=onPad,versions={},names={}}
            at[base]=c; out[#out+1]=c
        end
        if c.names[name] then return end
        c.names[name]=true
        c.versions[#c.versions+1]={id=id,form=own or form}
    end
    local ids,formOf,short=padCooldownSpells()
    short=short or {}
    for _,id in ipairs(ids) do add(id,true,formOf and formOf[id]) end
    local ok,book=pcall(function() return C.bookSpells and C.bookSpells() end)
    for _,a in ipairs(ok and type(book)=="table" and book or {}) do
        local id=a.t=="spell" and C.number(a.v)
        if id and longSpell(id) then add(id,false) elseif id then short[id]=short[id] or "none" end
    end
    -- Feral Charge (Bear) has 15 seconds, the cat's 30: both are the row's
    for id,form in pairs(short) do add(id,false,form,true) end
    local set=C.db.cdWhen or {}
    for _,c in ipairs(out) do
        local when=set[c.name]
        -- (chosen while each version still had a line of its own)
        for _,v in ipairs(c.versions) do when=when or set[cdName(v.id)] end
        c.when=when or (c.pad and "always" or "off")
    end
    return out
end
-- The version for the form you're in; without one, the last one shown.
local cdLast={}
local function cdVersion(c,form)
    if #c.versions<2 then return c.id end
    for _,v in ipairs(c.versions) do if v.form==form then cdLast[c.name]=v.id return v.id end end
    for _,v in ipairs(c.versions) do if v.id==cdLast[c.name] then return v.id end end
    return c.id
end
local cdChoices,cdChoicesAt
function C.setCooldownWhen(name,when)
    C.db.cdWhen=C.db.cdWhen or {}
    C.db.cdWhen[name]=when
    cdChoicesAt=nil
end
-- Is it on cooldown now (the global one doesn't count)? In combat the times
-- are secret, but isActive and isOnGCD never are. isActive alone is also true
-- in every global cooldown; then: what the game said when the cooldowns last
-- changed (isOnGCD is only good within that event), your own cast of it, or
-- what it was before.
local cdRun={cast={},gcd={},was={}}
local function cdInfo(id)
    local ok,info=pcall(C_Spell.GetSpellCooldown or function() end,id)
    if ok and type(info)=="table" then return info end
end
local function yes(v) return C.readable(v) and v==true end
local function cdRunning(id)
    local info=cdInfo(id)
    local name=cdName(id)
    local on
    local dur=info and C.number(info.duration)
    if not info or C.readable(info.isEnabled) and info.isEnabled==false then on=false
    elseif dur then on=dur>1.5
    elseif not yes(info.isActive) then on=false
    else
        local now=GetTime()
        local gcd=cdInfo(61304)
        local busy
        if gcd then busy=yes(gcd.isActive) else busy=now-(cdRun.last or 0)<1.6 end
        local ago=cdRun.cast[name] and now-cdRun.cast[name]
        if not busy then cdRun.was[id],cdRun.gcd[id]=true,false return true end
        if cdRun.gcd[id]==false then on=true
        elseif cdRun.gcd[id] and not (ago and ago<2) then on=false
        elseif ago then on=ago<(baseSecs[id] or 0)
        else on=cdRun.was[id] or false end
        cdRun.was[id]=on
        return on
    end
    cdRun.was[id]=on
    if not on and not (cdRun.cast[name] and GetTime()-cdRun.cast[name]<.5) then cdRun.cast[name]=nil end
    return on
end
-- What the row shows now. The choices are read again every 5 seconds.
local function rowCooldowns(fight)
    local now=GetTime()
    if not cdChoicesAt or now-cdChoicesAt>5 then cdChoices,cdChoicesAt=C.cooldownChoices(),now end
    local out={}
    local form=C.pad and C.pad.currentForm and C.pad.currentForm() or "none"
    for _,c in ipairs(cdChoices) do
        local id=c.when~="off" and cdVersion(c,form)
        if id and (c.when=="always" or c.when==(fight and "combat" or "calm") or c.when=="cool" and cdRunning(id)) then
            out[#out+1]=id
            if #out>=CDMAX then break end
        end
    end
    return out
end
-- (within the game's event: is what each is waiting for only the global one?)
local function cdChanged()
    for _,c in ipairs(cdChoices or {}) do
        if c.when=="cool" then
            for _,v in ipairs(c.versions) do
                local info=cdInfo(v.id)
                local g=info and info.isOnGCD
                if info and C.readable(g) then cdRun.gcd[v.id]=g else cdRun.gcd[v.id]=nil end
            end
        end
    end
end
local function cdCast(id)
    id=C.number(id)
    if not id then return end
    cdRun.last=GetTime()
    cdRun.cast[cdName(id)]=cdRun.last
end
local cdFrame
local function buildCooldownRow()
    if cdFrame then return end
    local f=CreateFrame("Frame","ThorCompanionMainCooldowns",UIParent)
    f:SetSize(CDMAX*(CDSIZE+4),CDSIZE)
    f:SetPoint("CENTER",UIParent,"CENTER",0,-200)
    f:SetFrameStrata("MEDIUM")
    f.icons={}
    for i=1,CDMAX do
        local a=CreateFrame("Frame",nil,f)
        a:SetSize(CDSIZE,CDSIZE)
        local bg=a:CreateTexture(nil,"BACKGROUND"); bg:SetPoint("TOPLEFT",-1,1); bg:SetPoint("BOTTOMRIGHT",1,-1); bg:SetColorTexture(0,0,0,.85)
        a.icon=a:CreateTexture(nil,"ARTWORK"); a.icon:SetAllPoints(); a.icon:SetTexCoord(.08,.92,.08,.92)
        a.cd=CreateFrame("Cooldown",nil,a,"CooldownFrameTemplate"); a.cd:SetAllPoints()
        pcall(a.cd.SetDrawEdge,a.cd,false); pcall(a.cd.SetHideCountdownNumbers,a.cd,false)
        a:Hide()
        f.icons[i]=a
    end
    local list,listAt,fought={},0,nil
    f:RegisterEvent("SPELL_UPDATE_COOLDOWN")
    f:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED","player")
    f:SetScript("OnEvent",function(_,event,_,_,id)
        if event=="SPELL_UPDATE_COOLDOWN" then cdChanged() else cdCast(id) end
        listAt=math.min(listAt,GetTime()-.45)          -- (soon, once for a burst of these)
    end)
    f:SetScript("OnUpdate",function(self)
        local now=GetTime()
        local fight=InCombatLockdown() and true or false
        if now-listAt>.5 or fight~=fought then
            listAt,fought=now,fight
            list=rowCooldowns(fight)
            -- (centred: the row as wide as its icons)
            local n=#list
            for i,a in ipairs(self.icons) do
                a:ClearAllPoints()
                a:SetPoint("LEFT",self,"CENTER",(i-1)*(CDSIZE+4)-(n*(CDSIZE+4)-4)/2,0)
                local id=list[i]
                if id then
                    a.icon:SetTexture((C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(id)) or "Interface/Icons/INV_Misc_QuestionMark")
                    a.id=id; a:Show()
                else a.id=nil; a:Hide() end
            end
        end
        if (self.cdAt or 0)>now-.25 then return end
        self.cdAt=now
        for _,a in ipairs(self.icons) do
            if a.id then C.spellCooldown(a.cd,a.id) end
        end
    end)
    cdFrame=f
    if C.placePiece then C.placePiece("cooldowns",f) end
end
local function syncCooldownRow()
    local on=C.db and C.db.mainCooldowns~=false
    if on then buildCooldownRow() end
    if cdFrame then cdFrame:SetShown(on) end
end
do
    local f=CreateFrame("Frame")
    f:RegisterEvent("PLAYER_LOGIN")
    f:SetScript("OnEvent",function() syncCooldownRow() end)
end
function C.cooldownsCommand(arg)
    arg=(arg or ""):lower()
    if arg=="on" then C.db.mainCooldowns=nil elseif arg=="off" then C.db.mainCooldowns=false end
    syncCooldownRow()
    print("|cff66ccffThorCompanion|r: cooldowns on the main screen "..(C.db.mainCooldowns==false and "off" or "on").."  (/thorcompanion cooldowns on | off)")
end

---------------------------------------------------------------------------
-- Dispel from the party rows: hold LB and tap a row to dispel anything -
-- your dispels one after the other on that member (the game's mark shows
-- which kind is there, but the addon can't read it in a fight, so the
-- first that has something to remove is the one that goes off); RB for
-- the second dispel alone; a plain tap still targets. The
-- row reads the shoulders at the tap (secure, so in combat too); the
-- spells are set out of combat, the highest rank by name.
---------------------------------------------------------------------------
local DISPELS={
    DRUID={{2782},{2893,8946}},PRIEST={{527},{552,528}},PALADIN={{4987,1152},{}},
    SHAMAN={{526},{2870}},MAGE={{475},{}},
}
local DISPELTAP=[[
local pad=GetGamePadState and GetGamePadState()
local held=pad and pad.buttons
local li,ri=owner:GetAttribute("lbidx"),owner:GetAttribute("rbidx")
local lb=held and li and held[li]
local rb=held and ri and held[ri]
local a,b=owner:GetAttribute("disp1"),owner:GetAttribute("disp2")
local unit=self:GetAttribute("unit")
if lb and (a or b) and unit then
    local text=""
    if a then text="/cast [@"..unit.."] "..a end
    if b then text=text..(a and "\n" or "").."/cast [@"..unit.."] "..b end
    self:SetAttribute("type","macro")
    self:SetAttribute("macrotext",text)
    return
end
local spell=(rb and b) or nil
if spell then
    self:SetAttribute("type","spell")
    self:SetAttribute("spell",spell)
else
    self:SetAttribute("type","target")
end
]]
local dispelWrapped={}
local function firstKnown(list)
    for _,id in ipairs(list or {}) do
        if IsPlayerSpell and IsPlayerSpell(id) then
            return C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)
        end
    end
end
local function syncDispelTaps()
    if combat() then return end
    local card=_G.ThorCompanionPartyCard
    if not card then return end
    local _,class=UnitClass("player")
    local d=DISPELS[class] or {}
    card:SetAttribute("disp1",firstKnown(d[1]))
    card:SetAttribute("disp2",firstKnown(d[2]))
    local h=C.pad and C.pad.header and C.pad.header()
    card:SetAttribute("lbidx",h and h:GetAttribute("lbidx") or nil)
    card:SetAttribute("rbidx",h and h:GetAttribute("rbidx") or nil)
    for i=1,4 do
        local b=_G["ThorCompanionParty"..i]
        if b and not dispelWrapped[b] then
            dispelWrapped[b]=true
            SecureHandlerWrapScript(b,"OnClick",card,DISPELTAP)
        end
    end
end
do
    local f=CreateFrame("Frame")
    for _,e in ipairs({"PLAYER_LOGIN","SPELLS_CHANGED","PLAYER_REGEN_ENABLED","GROUP_ROSTER_UPDATE"}) do f:RegisterEvent(e) end
    f:SetScript("OnEvent",function() pcall(syncDispelTaps) end)
end

---------------------------------------------------------------------------
-- Nearby card: the enemies around you, from the game's nameplates (they
-- need to be on): how many, how many are on you, and up to five with their
-- level, health and "On you". Display only - the list changes in a fight,
-- and secure buttons can't follow it there.
---------------------------------------------------------------------------
local function nearbyEnemies()
    local out={}
    local NP=C_NamePlate
    if not (NP and NP.GetNamePlates) then return out end
    for _,p in ipairs(NP.GetNamePlates() or {}) do
        local unit=p.namePlateUnitToken or (p.UnitFrame and p.UnitFrame.unit)
        if unit then
            local okE,enemy=pcall(function() return UnitCanAttack("player",unit) and not UnitIsDead(unit) and true or false end)
            if okE and enemy then
                local okM,onMe=pcall(function() return UnitIsUnit(unit.."target","player")==true end)
                out[#out+1]={unit=unit,onMe=okM and onMe or false}
            end
        end
    end
    table.sort(out,function(a,b) if a.onMe~=b.onMe then return a.onMe end return a.unit<b.unit end)
    return out
end
register("nearby",{title="Nearby",
    active=function() return #nearbyEnemies()>0 end,
    build=function(parent,w,h)
        local f=CreateFrame("Frame",nil,parent); f:SetSize(w,h); C.fill(f,.085,.115,.15)
        local o={frame=f,rows={}}
        o.head=text(f,12,{.92,.95,.98}); o.head:SetPoint("TOPLEFT",6,-5); o.head:SetWidth(w-12)
        for i=1,5 do
            local r={}
            r.name=text(f,11,{.86,.9,.93}); r.name:SetPoint("TOPLEFT",6,-22-(i-1)*25); r.name:SetWidth(w-12)
            if r.name.SetWordWrap then r.name:SetWordWrap(false) end
            r.hp=statusBar(f,.75,.27,.22); r.hp:SetPoint("TOPLEFT",6,-36-(i-1)*25); r.hp:SetSize(w-12,5)
            o.rows[i]=r
        end
        return o
    end,
    update=function(o)
        local list=nearbyEnemies()
        local onMe=0
        for _,e in ipairs(list) do if e.onMe then onMe=onMe+1 end end
        o.head:SetText(#list.." near"..(onMe>0 and ("  |cffff5040"..onMe.." on you|r") or ""))
        for i,r in ipairs(o.rows) do
            local e=list[i]
            if e then
                local level=C.number(UnitLevel(e.unit))
                local r2,g2,b2=difficulty(level and level>0 and level or 99)
                r.name:SetText(string.format("|cff%02x%02x%02x%s|r %s%s",r2*255,g2*255,b2*255,(level and level>0) and level or "??",
                    C.text(UnitName(e.unit),"?"),e.onMe and "  |cffff5040On you|r" or ""))
                unitBar(r.hp,UnitHealth(e.unit),UnitHealthMax(e.unit))
                r.name:Show(); r.hp:Show()
            else r.name:Hide(); r.hp:Hide() end
        end
    end,
})
