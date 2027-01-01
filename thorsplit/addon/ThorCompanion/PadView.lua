-- Home's picture of the controller bar: the D-pad and A / B / X / Y as two
-- crosses and the shoulder row, showing what each button does right now
-- (layer held, form, target, hold LB / RB). Party targets show the party
-- member's portrait, name and health. Display only: nothing here is secure.
local _, C = ...
local view={}
view.__index=view

local SIZE=40
local CROSS={Up={0,1},Down={0,-1},Left={-1,0},Right={1,0},Y={0,1},A={0,-1},X={-1,0},B={1,0}}
local SHOULDERS={"L3","LB","SE","ST","RB","R3"}
local LABEL={A="A",B="B",X="X",Y="Y",Up="Up",Down="Down",Left="Left",Right="Right",LB="LB",RB="RB",L3="L3",R3="R3",SE="Select",ST="Start"}
local BINDICON={TOGGLEAUTORUN="Interface/Icons/Ability_Rogue_Sprint",JUMP="Interface/Icons/Ability_Rogue_Sprint",
    INTERACTTARGET="Interface/Icons/INV_Misc_Bag_08",INTERACTMOUSEOVER="Interface/Icons/INV_Misc_Bag_08",
    TARGETNEARESTENEMY="Interface/Icons/Ability_Hunter_MarkedForDeath",TARGETNEARESTFRIEND="Interface/Icons/Spell_Holy_PrayerOfHealing",
    TOGGLEPINGLISTENER="Interface/Minimap/Ping/ping5",PING="Interface/Minimap/Ping/ping5"}
-- Macros without a picture of their own: one by what they do.
local MACROICON={
    {"^/targetenemy","Interface/Icons/Ability_Hunter_MarkedForDeath"},
    {"^/targetfriend","Interface/Icons/Spell_Holy_PrayerOfHealing"},
    {"^/target","Interface/Icons/Ability_Hunter_SniperShot"},
    {"WorldMap","Interface/Icons/INV_Misc_Map_01"},{"QuestLog","Interface/Icons/INV_Misc_Map_01"},
    {"Profession","Interface/Icons/Trade_Engineering"},
    {"CycleActionBarPage","Interface/Icons/INV_Misc_Gear_01"},
    {"InputFunctionBindingButton","Interface/Icons/INV_Misc_GroupNeedMore"},
}
local QUESTION="Interface/Icons/INV_Misc_QuestionMark"
-- (nil for a secret value: C.number checks; never the value itself)
local function number(v) return C.number(v) end

local function slot(parent,size,label)
    local f=CreateFrame("Frame",nil,parent)
    f:SetSize(size,size)
    local icon=f:CreateTexture(nil,"ARTWORK")
    icon:SetAllPoints(f)
    if f.CreateMaskTexture and icon.AddMaskTexture then
        local mask=f:CreateMaskTexture()
        mask:SetTexture("Interface/CharacterFrame/TempPortraitAlphaMask","CLAMPTOBLACKADDITIVE","CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(icon); icon:AddMaskTexture(mask)
    end
    local rim=f:CreateTexture(nil,"OVERLAY")
    rim:SetPoint("TOPLEFT",-3,3); rim:SetPoint("BOTTOMRIGHT",3,-3)
    rim:SetTexture("Interface/Buttons/UI-Quickslot2")
    rim:SetTexCoord(.2,.8,.2,.8)
    rim:SetAlpha(.6)
    local cd=CreateFrame("Cooldown",nil,f,"CooldownFrameTemplate")
    cd:SetAllPoints(icon)
    if cd.SetDrawEdge then cd:SetDrawEdge(false) end
    if cd.SetSwipeTexture then pcall(cd.SetSwipeTexture,cd,"Interface/CharacterFrame/TempPortraitAlphaMask") end
    if cd.SetUseCircularEdge then pcall(cd.SetUseCircularEdge,cd,true) end
    -- the button's name as a small badge inside the icon's top corner, the
    -- action's name under it, no wider than the gap to its neighbours
    local key=C.label(f,10,{.78,.85,.9})
    key:SetFont(STANDARD_TEXT_FONT,10,"OUTLINE")
    key:SetPoint("TOPLEFT",f,"TOPLEFT",1,-1)
    key:SetText(label)
    f.keyLabel=key
    local name=C.label(f,10,{.92,.94,.82})
    name:SetFont(STANDARD_TEXT_FONT,10,"OUTLINE")
    name:SetPoint("TOP",f,"BOTTOM",0,-1)
    name:SetWidth(size+8)
    name:SetJustifyH("CENTER")
    if name.SetMaxLines then name:SetMaxLines(1) end
    local hp=CreateFrame("StatusBar",nil,f)
    hp:SetStatusBarTexture("Interface/Buttons/WHITE8X8")
    hp:SetPoint("BOTTOMLEFT",f,"BOTTOMLEFT",4,1); hp:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-4,1)
    hp:SetHeight(4); hp:SetMinMaxValues(0,1); hp:Hide()
    -- red pulse while the game's own button flashes (auto attack, wand)
    local flash=f:CreateTexture(nil,"OVERLAY")
    flash:SetAllPoints(icon)
    flash:SetColorTexture(1,.1,.1,.4)
    if f.CreateMaskTexture and flash.AddMaskTexture then
        local m=f:CreateMaskTexture()
        m:SetTexture("Interface/CharacterFrame/TempPortraitAlphaMask","CLAMPTOBLACKADDITIVE","CLAMPTOBLACKADDITIVE")
        m:SetAllPoints(icon); flash:AddMaskTexture(m)
    end
    flash:Hide()
    -- gold "on" look, as the game's bar marks a running ability (Prowl,
    -- Stealth, a form, a queued attack): its checked glow and a gold rim
    local on=f:CreateTexture(nil,"OVERLAY",nil,2)
    on:SetAllPoints(icon)
    on:SetTexture("Interface/Buttons/CheckButtonHilight")
    on:SetBlendMode("ADD")
    if f.CreateMaskTexture and on.AddMaskTexture then
        local m=f:CreateMaskTexture()
        m:SetTexture("Interface/CharacterFrame/TempPortraitAlphaMask","CLAMPTOBLACKADDITIVE","CLAMPTOBLACKADDITIVE")
        m:SetAllPoints(icon); on:AddMaskTexture(m)
    end
    on:Hide()
    local onRim=f:CreateTexture(nil,"OVERLAY",nil,3)
    onRim:SetPoint("TOPLEFT",-3,3); onRim:SetPoint("BOTTOMRIGHT",3,-3)
    onRim:SetTexture("Interface/Buttons/UI-Quickslot2")
    onRim:SetTexCoord(.2,.8,.2,.8)
    onRim:SetVertexColor(1,.8,.2)
    onRim:SetBlendMode("ADD")
    onRim:Hide()
    -- pressed: the icon shrinks a little under a bright rim and glow
    -- (view:pressTick), while the controller's button is down
    local press=f:CreateTexture(nil,"OVERLAY",nil,4)
    press:SetAllPoints(f)
    press:SetColorTexture(.75,.93,1,.38)
    press:SetBlendMode("ADD")
    if f.CreateMaskTexture and press.AddMaskTexture then
        local m=f:CreateMaskTexture()
        m:SetTexture("Interface/CharacterFrame/TempPortraitAlphaMask","CLAMPTOBLACKADDITIVE","CLAMPTOBLACKADDITIVE")
        m:SetAllPoints(f); press:AddMaskTexture(m)
    end
    press:Hide()
    local pressRim=f:CreateTexture(nil,"OVERLAY",nil,5)
    pressRim:SetPoint("TOPLEFT",-5,5); pressRim:SetPoint("BOTTOMRIGHT",5,-5)
    pressRim:SetTexture("Interface/Buttons/UI-Quickslot2")
    pressRim:SetTexCoord(.2,.8,.2,.8)
    pressRim:SetVertexColor(.55,.9,1)
    pressRim:SetBlendMode("ADD")
    pressRim:Hide()
    -- (the badge above the cooldown swipe and glows)
    local top=CreateFrame("Frame",nil,f)
    top:SetAllPoints(f); top:SetFrameLevel(cd:GetFrameLevel()+2)
    key:SetParent(top)
    local count=C.label(top,10,{1,1,1})
    count:SetFont(STANDARD_TEXT_FONT,10,"OUTLINE")
    count:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-1,1)
    return {f=f,icon=icon,cd=cd,name=name,hp=hp,flash=flash,on=on,onRim=onRim,count=count,press=press,pressRim=pressRim}
end

-- loose: on the desktop, without the cards beside it and without the secure
-- tap buttons (so it can be moved, shown and hidden at any time)
-- group: one of several shown at once: {layer="lt",hold="lb|"} shows LT, and
-- LB's set instead while LB is held; one of the two alone shows just that.
-- Smaller, and lit while it's the one the buttons do now.
local looseViews={}
function C.newPadView(dock,row,loose,group)
    local self=setmetatable({slots={},dock=dock,row=row,loose=loose,group=group},view)
    if loose then
        looseViews[#looseViews+1]=self
        C.loosePads=C.loosePads or self
    else C.padView=self end
    local holder=CreateFrame("Frame",nil,dock)
    holder:SetAllPoints(dock)
    holder:SetFrameLevel(dock:GetFrameLevel()+3)
    self.holder=holder
    for key,pos in pairs(CROSS) do
        local s=slot(holder,SIZE,LABEL[key])
        s.pos=pos
        s.dpad=(key=="Up" or key=="Down" or key=="Left" or key=="Right")
        self.slots[key]=s
    end
    -- the crosses' centres: slid in or out by the cards (Cards.lua)
    self.dcx,self.fcx=150,426
    if group then self.dcx,self.fcx=66,202 end
    self.state=C.label(holder,14,{.62,.78,.9})
    self.state:SetJustifyH("CENTER")
    if self.state.SetMaxLines then self.state:SetMaxLines(3) end
    self.layer=C.label(holder,20,{.9,.8,.55})
    self.layer:SetFont(STANDARD_TEXT_FONT,20,"OUTLINE")
    self.layer:SetJustifyH("CENTER")
    if self.layer.SetWordWrap then self.layer:SetWordWrap(false) end
    -- (both placed by placeCrosses, between the crosses)
    self:placeCrosses(self.dcx,self.fcx)
    local band=CreateFrame("Frame",nil,row)
    band:SetAllPoints(row)
    band:SetFrameLevel(row:GetFrameLevel()+3)
    self.band=band
    for i,key in ipairs(SHOULDERS) do
        local s=slot(band,loose and SIZE or 36,LABEL[key])
        s.f:SetPoint("LEFT",band,"LEFT",group and (i-1)*44+4 or (i-1)*96+(loose and 4 or 8),0)
        if not group then
            s.text=C.label(band,13,{.92,.94,.82})
            s.text:SetPoint("LEFT",s.f,"RIGHT",6,0)
            s.text:SetWidth(loose and 48 or 50)
            if s.text.SetMaxLines then s.text:SetMaxLines(2) end
            if loose then s.text:SetFont(STANDARD_TEXT_FONT,13,"OUTLINE") end
        end
        s.name:Hide()
        self.slots[key]=s
    end
    holder:Hide(); band:Hide()
    return self
end
local STEP=SIZE+4
function view:placeCrosses(dcx,fcx)
    for _,s in pairs(self.slots) do
        if s.pos then
            local cx=s.dpad and dcx or fcx
            s.f:ClearAllPoints()
            s.f:SetPoint("CENTER",self.holder,"TOPLEFT",cx+s.pos[1]*STEP,-66+s.pos[2]*STEP)
        end
    end
    -- the texts go midway between the crosses: the state between Up and Y,
    -- the layer between Down and A (the middle row has no room for them
    -- when both crosses are slid in); smaller while the gap is narrow
    local mid,gap=(dcx+fcx)/2,fcx-dcx-SIZE-8
    local narrow=gap<120
    local w=math.max(60,math.min(gap,160))
    if self.textNarrow~=narrow then
        self.textNarrow=narrow
        self.state:SetFont(STANDARD_TEXT_FONT,narrow and 12 or 14,self.loose and "OUTLINE" or "")
        self.layer:SetFont(STANDARD_TEXT_FONT,narrow and 17 or 20,"OUTLINE")
    end
    self.state:SetWidth(w)
    self.state:ClearAllPoints()
    self.state:SetPoint("CENTER",self.holder,"TOPLEFT",mid,-66+STEP)
    self.layer:SetWidth(w)
    self.layer:ClearAllPoints()
    self.layer:SetPoint("CENTER",self.holder,"TOPLEFT",mid,-66-STEP)
end
-- ease the crosses toward where the cards want them (a quick slide)
-- Tap to cast: a secure button over each cross button that does what
-- the pad shows - the layer held at the tap (LT / RT from the controller),
-- the form's own slot, else the game's own button. While it's on, the
-- crosses never move in combat (a frame holding secure buttons can't be
-- moved then): the cards keep their room (Cards.lua cardCrosses), and the
-- buttons follow the crosses out of combat. /thorcompanion tapcast on | off
local TAP=[[
local b=self:GetFrameRef("pad")
if not b then return false end
local pad=GetGamePadState and GetGamePadState()
local held=pad and pad.buttons
local lt,rt=false,false
if held then
    local li,ri=owner:GetAttribute("ltidx"),owner:GetAttribute("rtidx")
    lt=li and held[li] or false
    rt=ri and held[ri] or false
end
local lm,rm=owner:GetAttribute("ltmod"),owner:GetAttribute("rtmod")
if (lm=="SHIFT" and IsShiftKeyDown()) or (lm=="CTRL" and IsControlKeyDown()) or (lm=="ALT" and IsAltKeyDown()) then lt=true end
if (rm=="SHIFT" and IsShiftKeyDown()) or (rm=="CTRL" and IsControlKeyDown()) or (rm=="ALT" and IsAltKeyDown()) then rt=true end
local layer=(lt and rt) and "ltrt" or lt and "lt" or rt and "rt" or "bare"
local li,ri=owner:GetAttribute("lbidx"),owner:GetAttribute("rbidx")
if layer=="bare" and held and li and ri and held[li] and held[ri] then return false end
local kind=b:GetAttribute("r:"..layer..":k")
local val=b:GetAttribute("r:"..layer..":v")
if kind=="spell" or kind=="item" or kind=="macro" then
    self:SetAttribute("type",kind)
    if kind=="macro" and val=="/click ThorRadar_quest" and button=="RightButton" then
        val="/click ThorRadar_quest RightButton"
    end
    self:SetAttribute(kind=="macro" and "macrotext" or kind,val)
    return
end
local form=owner:GetAttribute("pad-form") or "none"
local slot=form~="none" and b:GetAttribute("bleed:"..form..":"..layer)
if not slot then slot=b:GetAttribute("gs:"..form..":"..layer) end
if slot then
    self:SetAttribute("type","action")
    self:SetAttribute("action",slot)
    return
end
local nat=b:GetAttribute("native:"..layer) or b:GetAttribute("native")
if nat then
    self:SetAttribute("type","macro")
    self:SetAttribute("macrotext",nat)
    return
end
return false
]]
function C.tapCastOn() return C.db and C.db.tapCast~=false or false end
local function combat() return InCombatLockdown and InCombatLockdown() end
-- (made, linked to the bar's buttons and placed: out of combat only)
function view:syncTaps()
    if combat() or self.loose then return end
    local P=C.pad
    local h=P and P.header and P.header()
    local on=C.tapCastOn() and h and P.applied
    if not on then
        for _,t in pairs(self.taps or {}) do t:Hide() end
        return
    end
    self.taps=self.taps or {}
    for key,s in pairs(self.slots) do
        if s.pos then
            local t=self.taps[key]
            if not t then
                t=CreateFrame("Button","ThorCompanionTap"..key,self.holder,"SecureActionButtonTemplate")
                t:SetSize(SIZE,SIZE)
                t:RegisterForClicks("AnyUp")
                t:SetAttribute("useOnKeyDown",false)
                t:SetFrameLevel(s.f:GetFrameLevel()+6)
                self.taps[key]=t
            end
            if t.header~=h then
                SecureHandlerWrapScript(t,"OnClick",h,TAP)
                t.header=h
            end
            local b=_G["ThorPad_"..key]
            if b then SecureHandlerSetFrameRef(t,"pad",b) end
            t:ClearAllPoints(); t:SetPoint("CENTER",s.f,"CENTER")
            -- (not anchored to the picture: placed where it is now)
            local x,y=s.f:GetCenter()
            local hx,hy=self.holder:GetLeft(),self.holder:GetTop()
            if x and hx then
                t:ClearAllPoints(); t:SetPoint("CENTER",self.holder,"TOPLEFT",x-hx,y-hy)
            end
            t:SetShown(b~=nil)
        end
    end
end
function view:slide(dt)
    -- (tap to cast: the crosses stay put in combat)
    if C.tapCastOn() and combat() then return end
    -- (the tap buttons: made / linked once a second out of combat, as the
    -- bar's buttons are made by its first apply)
    local now=GetTime()
    if not combat() and now-(self.tapAt or 0)>1 then self.tapAt=now; self:syncTaps() end
    local want=C.cardCrosses and {C.cardCrosses()} or {150,426}
    local wd,wf=want[1] or 150,want[2] or 426
    if self.dcx==wd and self.fcx==wf then return end
    local k=math.min(1,(dt or .016)*12)
    local function step(a,b) local n=a+(b-a)*k; if math.abs(b-n)<.5 then n=b end return n end
    self.dcx,self.fcx=step(self.dcx,wd),step(self.fcx,wf)
    self:placeCrosses(self.dcx,self.fcx)
    self:syncTaps()
end
-- a fight starts: straight to where they stay (this event is the last
-- moment frames with secure buttons can still be moved)
do
    local ev=CreateFrame("Frame")
    ev:RegisterEvent("PLAYER_REGEN_DISABLED")
    ev:SetScript("OnEvent",function()
        local self=C.padView
        if not (self and self.holder and C.db and C.cardCrosses and C.tapCastOn()) or combat() then return end
        local d,f=C.cardCrosses(true)
        if self.dcx==d and self.fcx==f then return end
        self.dcx,self.fcx=d,f
        self:placeCrosses(d,f)
        self:syncTaps()
    end)
end
function view:SetShown(on)
    -- (the holder carries the secure tap buttons: not in combat)
    if combat() and self.holder:IsProtected() then return end
    self.holder:SetShown(on); self.band:SetShown(on)
    self.sig=nil
end

local function padState()
    -- (GetGamePadState reads nothing held outside secure code here)
    local pad
    local G=C_GamePad
    if G and G.GetActiveDeviceID and G.GetDeviceMappedState then
        local ok,id=pcall(G.GetActiveDeviceID)
        if ok and id then local ok2,st=pcall(G.GetDeviceMappedState,id); if ok2 then pad=st end end
    end
    return pad or (GetGamePadState and GetGamePadState())
end
-- Buttons held on the controller (or tapped on this screen) look pressed;
-- the glow fades over FADE seconds so a quick press is seen too.
local FADE=.18
local padIndex={}
function view:pressTick(now)
    local P=C.pad
    local pad=padState()
    local held=pad and pad.buttons
    local toIndex=C_GamePad and C_GamePad.ButtonBindingToIndex
    for key,s in pairs(self.slots) do
        local i=padIndex[key]
        if not i and toIndex and P.KEYS[key] then
            local ok,n=pcall(toIndex,P.KEYS[key])
            if ok and type(n)=="number" then i=n+1; padIndex[key]=i end
        end
        local tap=self.taps and self.taps[key]
        local down=held and i and held[i] or false
        if not down and tap and tap.GetButtonState then down=tap:GetButtonState()=="PUSHED" end
        if self.group and not self.active then down=false end
        if down then s.pressAt=now end
        if down~=s.pressed then
            s.pressed=down
            s.icon:ClearAllPoints()
            if down then s.icon:SetPoint("TOPLEFT",3,-3); s.icon:SetPoint("BOTTOMRIGHT",-3,3)
            else s.icon:SetAllPoints(s.f) end
        end
        local a=s.pressAt and (down and 1 or 1-(now-s.pressAt)/FADE) or 0
        if a>0 then
            s.press:SetAlpha(a); s.pressRim:SetAlpha(a)
            s.press:Show(); s.pressRim:Show()
        elseif s.pressAt then
            s.pressAt=nil; s.press:Hide(); s.pressRim:Hide()
        end
    end
end
-- The layer held now: the game's own trigger state (as the bar's secure
-- press code reads it), or LT / RT as emulated modifiers.
local function heldLayer(applied)
    local function down(m) return m=="SHIFT" and IsShiftKeyDown() or m=="CTRL" and IsControlKeyDown() or m=="ALT" and IsAltKeyDown() end
    local mods=applied.mods or {}
    local lt=mods.lt and down(mods.lt) or false
    local rt=mods.rt and down(mods.rt) or false
    local pad=padState()
    if pad and pad.buttons then
        lt=lt or (applied.lt and pad.buttons[applied.lt]) or false
        rt=rt or (applied.rt and pad.buttons[applied.rt]) or false
    end
    local lb=pad and pad.buttons and applied.lb and pad.buttons[applied.lb] or false
    local rb=pad and pad.buttons and applied.rb and pad.buttons[applied.rb] or false
    -- (with LT / RT held, LB / RB are keys of that layer, not hold sets)
    local hold=""
    if not (lt or rt) then hold=(lb and rb) and "lbrb|" or lb and "lb|" or rb and "rb|" or "" end
    return lt and rt and "ltrt" or lt and "lt" or rt and "rt" or "bare",hold
end
local smartIcon
local function partyUnit(a)
    if not a or a.t~="macro" then return end
    local text=tostring(a.v or "")
    return text:match("^/target (party%d)%s*$") or (text:match("^/target player%s*$") and "player")
end
-- Smart attack's picture: what it will do now - the wand's Shoot, the
-- ranged attack when the target is out of melee range, else the main
-- hand weapon (as the game's own attack button shows)
local RANGEDSPELL={[2]=2480,[3]=7918,[18]=7919,[16]=2764}
local TYPEEN={[19]="Wands",[2]="Bows",[3]="Guns",[18]="Crossbows",[16]="Thrown"}
function C.equippedType(sub)
    -- (C_Item's on this client; the old global on others)
    local IsEquippedItemType=(C_Item and C_Item.IsEquippedItemType) or IsEquippedItemType
    if not IsEquippedItemType then return false end
    local n=GetItemSubClassInfo and GetItemSubClassInfo(2,sub)
    for _,name in ipairs({type(n)=="string" and n~="" and n or TYPEEN[sub],TYPEEN[sub]}) do
        local ok,on=pcall(IsEquippedItemType,name)
        if ok and on then return true end
    end
    return false
end
local function spellTex(id)
    return (C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(id)) or (GetSpellTexture and GetSpellTexture(id))
end
local function known(id) return (IsPlayerSpell and IsPlayerSpell(id)) or (IsSpellKnown and IsSpellKnown(id)) end
local function inMelee()
    local r
    pcall(function()
        if C_Spell and C_Spell.IsSpellInRange then r=C_Spell.IsSpellInRange(6603,"target") end
        if not C.readable(r) or r==nil then r=nil; r=CheckInteractDistance and CheckInteractDistance("target",3) end
    end)
    if not C.readable(r) or r==nil then return true end   -- unknown: melee
    return r and r~=0 and true or false
end
function smartIcon()
    -- (in a druid's forms: always claws, whatever is worn)
    local claw,formed=C.meleeIcon()
    -- (the same test as the bind's [equipped:...]: the game's type names)
    -- (shooting the wand right now counts too)
    local wand=C.equippedType(19)
    if not wand then wand=C.autoRepeat(5019) end
    local ranged
    for sub in pairs(RANGEDSPELL) do if C.equippedType(sub) then ranged=sub break end end
    local function nameOf(id,en)
        local n=(C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)) or (GetSpellInfo and (GetSpellInfo(id)))
        return (type(n)=="string" and n~="" and n) or en
    end
    if wand and not formed then return spellTex(5019) or GetInventoryItemTexture("player",18),nameOf(5019,"Shoot"),5019 end
    if ranged and not formed and UnitExists("target") and UnitCanAttack("player","target") and not UnitIsDead("target") and not inMelee() then
        local id=(ranged~=16 and known(75)) and 75 or RANGEDSPELL[ranged]
        local EN={[75]="Auto Shot",[2480]="Shoot Bow",[7918]="Shoot Gun",[7919]="Shoot Crossbow",[2764]="Throw"}
        return spellTex(id) or GetInventoryItemTexture("player",18),nameOf(id,EN[id]),id
    end
    return claw or spellTex(6603) or "Interface\\Icons\\Ability_SteelMelee",nameOf(6603,"Attack"),6603
end
local function iconOf(a)
    if a.t=="spell" then
        return (C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(a.v)) or (GetSpellTexture and GetSpellTexture(a.v)) or QUESTION
    elseif a.t=="item" then
        return (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(a.v)) or (GetItemIcon and GetItemIcon(a.v)) or QUESTION
    elseif a.t=="bind" then return BINDICON[a.v] or "Interface/Icons/INV_Misc_Gear_01"
    end
    if a.t=="macro" and (a.smart or a.name=="Smart attack") then return smartIcon() end
    if a.icon then return a.icon end
    -- /click on one of the game's buttons: that button's own picture
    local frame=tostring(a.v or ""):match("^/click%s+([%w_]+)")
    local f=frame and _G[frame]
    local t=f and (f.icon or f.Icon)
    local tex=t and t.GetTexture and t:GetTexture()
    if tex then return tex end
    for _,m in ipairs(MACROICON) do if tostring(a.v or ""):find(m[1]) then return m[2] end end
    local item=tostring(a.v or ""):match("item:(%d+)")
    if item then return (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(tonumber(item))) or QUESTION end
    local spell=tostring(a.v or ""):match("^#showtooltip%s+([^\n]+)") or tostring(a.v or ""):match("/cast%s+([^\n;]+)")
    if spell then
        local t=spellTex(spell)
        -- ("Healing Touch(Rank 1)": the plain name's picture, without conditions)
        if not t then
            local plain=spell:gsub("%b[]",""):gsub("%s*%(.-%)",""):match("^%s*([^;]-)%s*$") or ""
            t=plain~="" and spellTex(plain)
        end
        if t then return t end
    end
    return QUESTION
end
local function titleOf(a)
    if a and a.t=="macro" and (a.smart or a.name=="Smart attack") then return (select(2,smartIcon())) end
    -- a radar: who (or what) it would act on now
    if a.radar and C.radar then
        local _,label,target=C.radar.info(a.radar)
        return target or label or a.name or ""
    end
    if a.t=="spell" then
        return (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(a.v)) or (GetSpellInfo and GetSpellInfo(a.v)) or ""
    end
    return tostring(a.name or (a.t=="bind" and a.v) or "")
end
-- The spell a macro would cast now: its #showtooltip or first cast line,
-- with the [conditions] worked out by the game.
local function macroSpell(a)
    local body=tostring(a.v or "")
    local line=body:match("#showtooltip[ \t]+([^\n]+)") or body:match("/cast[ \t]+([^\n]+)")
    if not line or line:find("item:",1,true) then return end
    if SecureCmdOptionParse then
        local ok,v=pcall(SecureCmdOptionParse,line)
        line=ok and C.text(v) or ""
    else line=line:gsub("%b[]",""):match("^[^;]+") or "" end
    line=line:gsub("^%s*!?",""):gsub("%s+$","")
    return line~="" and line or nil
end
-- The item a macro would use now ("/use item:6948", "/use Healing Potion",
-- "/use 13" for a trinket): its id, or nil and the equipment slot.
local function macroItem(a)
    local body=tostring(a.v or "")
    local line=body:match("#showtooltip[ \t]+([^\n]+)") or body:match("/use[ \t]+([^\n]+)") or body:match("/cast[ \t]+([^\n]+)")
    if not line then return end
    if SecureCmdOptionParse then
        local ok,v=pcall(SecureCmdOptionParse,line)
        line=ok and C.text(v) or ""
    else line=line:gsub("%b[]",""):match("^[^;]+") or "" end
    line=line:match("^%s*(.-)%s*$")
    local id=tonumber(line:match("^item:(%d+)"))
    if id then return id end
    local slot=tonumber(line)
    if slot then return nil,slot>=1 and slot<=19 and slot or nil end
    -- (a name: only what you carry, as spells are written the same way)
    if line=="" or not body:find("/use",1,true) then return end
    local get=(C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local ok,found=pcall(get or function() end,line)
    found=ok and C.number(found)
    local count=(C_Item and C_Item.GetItemCount) or GetItemCount
    if found and count and (C.number(count(found)) or 0)>0 then return found end
end
local function itemTimes(id,slot)
    if slot then
        if GetInventoryItemCooldown then return GetInventoryItemCooldown("player",slot) end
        return
    end
    local fn=(C_Container and C_Container.GetItemCooldown) or GetItemCooldown
    if fn and tonumber(id) then return fn(tonumber(id)) end
end
-- (items: the game gives them no duration object, only times)
local function setCooldown(s,start,dur)
    if start==nil or dur==nil then s.cd:Clear() return end
    local d=C.number(dur)
    if d and d<=0 then s.cd:Clear() return end
    if not pcall(s.cd.SetCooldown,s.cd,start,dur) then s.cd:Clear() end
end
-- Short of mana / rage / energy (blue), can't be used now (grey: Judgement
-- without a seal, a spell for another form) or out of range (red). Read
-- safely: in combat some answers may come back unreadable, and then the
-- icon is left as it is.
local function plain(v) if C.readable(v) then return v end end
local function rawRange(id,unit)
    local S=C_Spell
    local target=unit or "target"
    local r=S and S.IsSpellInRange and S.IsSpellInRange(id,target)
    if r==nil and IsSpellInRange then
        local nm=(S and S.GetSpellName and S.GetSpellName(id)) or (type(id)=="string" and id)
        if nm then r=IsSpellInRange(nm,target) end
    end
    return r
end
local function spellState(v,unit)
    local id=tonumber(v) or v
    local range,usable,noPower,raw
    local S=C_Spell
    pcall(function()
        raw=rawRange(id,unit)
        local r=raw
        if r==1 then r=true elseif r==0 then r=false end
        range=plain(r)
    end)
    pcall(function()
        local u,n
        if S and S.IsSpellUsable then u,n=S.IsSpellUsable(id) elseif IsUsableSpell then u,n=IsUsableSpell(id) end
        usable,noPower=plain(u),plain(n)
    end)
    return range,usable,noPower,raw
end
local function slotState(slot)
    local range,usable,noPower,raw
    pcall(function()
        local f=(C_ActionBar and C_ActionBar.IsActionInRange) or IsActionInRange
        local r=f and f(slot)
        raw=r
        if r==1 then r=true elseif r==0 then r=false end
        range=plain(r)
    end)
    pcall(function()
        local u,n=((C_ActionBar and C_ActionBar.IsUsableAction) or IsUsableAction)(slot)
        usable,noPower=plain(u),plain(n)
    end)
    return range,usable,noPower,raw
end
local WHITE,RED
local function grey(s,on)
    if (s.grey or false)~=on then s.grey=on; s.icon:SetDesaturated(on) end
end
local function itemCount(id)
    if not id then return nil end
    local c=(C_Item and C_Item.GetItemCount and C_Item.GetItemCount(id)) or (GetItemCount and GetItemCount(id))
    return number(c)
end
local function setSlotCount(s,n)
    if not s.count then return end
    local t=(n and n>0) and tostring(n) or ""
    if s.countText~=t then s.countText=t; s.count:SetText(t) end
end
local function tint(s)
    local range,usable,noPower,raw
    local unit=s.spellUnit or "target"
    if s.gslot then range,usable,noPower,raw=slotState(s.gslot)
    elseif s.spell then range,usable,noPower,raw=spellState(s.spell,unit)
    elseif s.act and s.act.t=="spell" then range,usable,noPower,raw=spellState(s.act.v)
    elseif s.act and s.act.t=="item" then
        local empty=(itemCount(s.act.v) or 0)<=0
        grey(s,empty); s.icon:SetVertexColor(empty and .45 or 1,empty and .45 or 1,empty and .45 or 1); return
    elseif s.act and s.act.t=="macro" then
        if s.act.radar and (s.act.radar=="bestfood" or s.act.radar=="bestdrink" or s.act.radar=="quest") then
            local empty=true
            if C.radar then local _,_,_,itemID=C.radar.info(s.act.radar); empty=itemID==nil end
            grey(s,empty); s.icon:SetVertexColor(empty and .45 or 1,empty and .45 or 1,empty and .45 or 1); return
        end
        if (s.act.radar=="rez" or s.act.radar=="dispel") and C.radar then
            -- grey with nobody to act on; in a fight only when it can't work there
            local able=C.radar.ready(s.act.radar)
            if not able and InCombatLockdown and InCombatLockdown() then able=C.radar.fights(s.act.radar) end
            grey(s,not able)
            local v=able and 1 or .45
            s.icon:SetVertexColor(v,v,v) return
        end
        local sp=(s.act.smart or s.act.name=="Smart attack") and select(3,smartIcon()) or macroSpell(s.act)
        if sp then range,usable,noPower,raw=spellState(sp)
        else s.grey=nil; s.icon:SetVertexColor(1,1,1) return end
    else s.grey=nil; s.icon:SetVertexColor(1,1,1) return end
    local unusable=usable==false and not noPower
    grey(s,unusable)
    if unusable then s.icon:SetVertexColor(.45,.45,.45) return end
    local hasTarget=UnitExists(unit)
    -- (an answer the addon can't read: the game paints it itself)
    if hasTarget and range==nil and raw~=nil and not noPower and s.icon.SetVertexColorFromBoolean and CreateColor then
        WHITE=WHITE or CreateColor(1,1,1,1); RED=RED or CreateColor(.95,.25,.25,1)
        if pcall(s.icon.SetVertexColorFromBoolean,s.icon,raw,WHITE,RED) then return end
    end
    if hasTarget and range==false then s.icon:SetVertexColor(.95,.25,.25)
    elseif noPower then s.icon:SetVertexColor(.35,.45,1)
    else s.icon:SetVertexColor(1,1,1) end
end
C.padTint=tint
-- what the range checks answer, for /thorcompanion swing
function C.padRangeProbe()
    local out={"target="..tostring(UnitExists("target"))}
    local v=C.padView or C.loosePads
    for key,sl in pairs((v and v.slots) or {}) do
        if sl.act and sl.act.t=="spell" then
            local r,_,_,raw=spellState(sl.act.v)
            out[#out+1]=key..":"..tostring(sl.act.v).."="..tostring(r).."/"..(raw==nil and "nil" or (C.readable(raw) and tostring(raw) or "secret"))
        elseif sl.gslot then
            local r,_,_,raw=slotState(sl.gslot)
            out[#out+1]=key..":slot"..sl.gslot.."="..tostring(r).."/"..(raw==nil and "nil" or (C.readable(raw) and tostring(raw) or "secret"))
        end
    end
    return table.concat(out," ")
end
-- auto attack or a repeating ranged attack (wand, Auto Shot...) running
local REPEAT={5019,75,2480,7918,7919}
local attackOn,attacks
-- (this client keeps these under C_Spell; the old globals on others)
function C.autoRepeat(id)
    local f=(C_Spell and C_Spell.IsAutoRepeatSpell) or IsAutoRepeatSpell
    if not f then return false end
    local n=(C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id))
    for _,x in ipairs({id,n}) do
        local ok,on=pcall(f,x)
        if ok and C.readable(on) and on then return true end
    end
    return false
end
function attackOn()
    local cur=(C_Spell and C_Spell.IsCurrentSpell) or IsCurrentSpell
    if cur then
        local ok,on=pcall(cur,6603)
        if ok and C.readable(on) and on then return true end
    end
    for _,id in ipairs(REPEAT) do if C.autoRepeat(id) then return true end end
    -- (a wand shot in the last moment: shooting)
    if C.wandShot and GetTime()-C.wandShot.at<C.wandShot.dur+.5 then return true end
    return false
end
-- a bind of ours that attacks
function attacks(a)
    if type(a)~="table" then return false end
    if a.t=="macro" then
        local v=tostring(a.v or "")
        return a.name=="Smart attack" or v:find("/startattack") or v:find("!Shoot") or v:find("Auto Shot") and true or false
    end
    if a.t=="spell" then
        local id=tonumber(a.v)
        if id==6603 then return true end
        for _,r in ipairs(REPEAT) do if r==id then return true end end
    end
    return false
end
local function spellOn(id)
    id=tonumber(id)
    if not id then return false end
    if C.padToggle and C.padToggle[id] then return (IsStealthed and IsStealthed()) and true or false end
    local cur=(C_Spell and C_Spell.IsCurrentSpell) or IsCurrentSpell
    if cur then local ok,v=pcall(cur,id); if ok and v then return true end end
    if GetNumShapeshiftForms and GetShapeshiftFormInfo then
        for i=1,(GetNumShapeshiftForms() or 0) do
            local _,active,_,sid=GetShapeshiftFormInfo(i)
            if active and sid==id then return true end
        end
    end
    return false
end
local function setOn(s,on)
    if not s.on then return end
    s.on:SetShown(on and true or false); s.onRim:SetShown(on and true or false)
end
local function cooldown(s,a)
    s.act,s.gslot=a,nil
    -- (the rez and dispel radars glow while there's someone to act on)
    setOn(s,a and (a.t=="spell" and spellOn(a.v)
        or (a.radar=="rez" or a.radar=="dispel") and C.radar and C.radar.ready(a.radar)))
    local start,dur
    -- (Prowl / Stealth while on: the game restarts its cooldown all the
    -- time; its bar shows none)
    if a and a.t=="spell" and C.padToggle and C.padToggle[tonumber(a.v) or 0] and IsStealthed and IsStealthed() then
        s.cd:Clear() return
    end
    if a and a.t=="spell" then
        C.spellCooldown(s.cd,a.v,true) return
    elseif a and a.t=="macro" and a.radar and C.radar then
        local _,_,_,itemID=C.radar.info(a.radar)
        if itemID then start,dur=itemTimes(itemID) end
    elseif a and a.t=="macro" and not a.radar then
        local id,slot=macroItem(a)
        if id or slot then start,dur=itemTimes(id,slot)
        else
            local spell=macroSpell(a)
            if spell then C.spellCooldown(s.cd,spell,true) return end
        end
    elseif a and a.t=="item" then start,dur=itemTimes(a.v) end
    setCooldown(s,start,dur)
end
local PING_ICON="Interface/Minimap/Ping/ping5"
local PING_ATLASES={"Ping_Marker_Icon_NonThreat","Ping_Wheel_Icon_OnMyWay","Ping_Marker_Icon_Assist","Ping_Chat_Assist"}
local function pingVisual()
    if C_Texture and C_Texture.GetAtlasInfo then
        for _,atlas in ipairs(PING_ATLASES) do
            local ok,info=pcall(C_Texture.GetAtlasInfo,atlas)
            if ok and info and (not info.width or info.width>0) then return {native=true,art={atlas=atlas},icon=PING_ICON,name="Ping"} end
        end
    end
    return {native=true,icon=PING_ICON,name="Ping"}
end
local P_mirror
-- What the game's own binding on a key does (for keys we leave alone).
local function native(combo,key,layer)
    if not (combo and GetBindingAction) then return end
    local action=GetBindingAction(combo,true)
    if (not action or action=="") and key=="R3" and layer=="bare" then
        return pingVisual()
    end
    if not action or action=="" then return end
    if layer~="bare" and C.pad.isStick(key) and action=="TOGGLEAUTORUN" then return end
    local slot=tonumber(action:match("^ACTIONBUTTON(%d+)$"))
    local name=action:match("^CLICK ([^:]+)")
    -- our own button on the key: the game's button it falls back to
    if name and name:match("^ThorPad_") then
        name=C.pad and C.pad.natives[key]
        if not name then return end
    end
    local f=name and _G[name]
    if f then slot=tonumber(f.action or (f.GetAttribute and f:GetAttribute("action"))) end
    if slot and GetActionTexture then
        local tex=GetActionTexture(slot)
        if not tex then return end
        local kind,id=GetActionInfo(slot)
        local title=kind=="spell" and ((C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)) or (GetSpellInfo and GetSpellInfo(id)))
            or kind=="item" and (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id))
            or kind=="macro" and GetActionText and GetActionText(slot) or ""
        return {native=true,icon=tex,name=title,slot=slot}
    end
    if name then
        local art=f and P_mirror and P_mirror(f)
        if art and (art.atlas or (art.file and art.file~=0)) then
            return {native=true,art=art,name=(key=="R3" and layer=="bare") and "Ping" or ""}
        end
        if key=="R3" and layer=="bare" then return pingVisual() end
        return
    end
    if action=="TOGGLEPINGLISTENER" or action=="PING" then return pingVisual() end
    local text=_G["BINDING_NAME_"..action] or (GetBindingText and GetBindingText(action,"BINDING_NAME_")) or action
    return {native=true,icon=BINDICON[action] or "Interface/Icons/INV_Misc_Gear_01",name=text}
end
-- The game's own action on a key and layer: what its controller bar
-- button there holds now (the game pages it for the form and layer).
-- What the game's own button draws right now (the native controller UI's
-- art): its SpecialActionIcon for Jump / Back / Inspect and Interact's
-- context picture (attack, wand, loot...), else its spell icon.
P_mirror=function(btn)
    if not btn then return end
    for _,t in ipairs({btn.SpecialActionIcon,btn.icon or btn.Icon}) do
        if type(t)=="table" and t.IsShown and t:IsShown() then
            local atlas=t.GetAtlas and t:GetAtlas()
            local file=t.GetTexture and t:GetTexture()
            -- Interact's context picture comes as a cursor name
            -- ("Cursor Crosshair_UnablePickup_64"): the atlas of that name
            if type(file)=="string" and file:match("^Cursor ") then
                local base=file:gsub("^Cursor ","")
                local stem=base:gsub("_%d+$","")
                for _,name in ipairs({base,stem.."_64",stem.."_48",stem.."_32",stem}) do
                    local ok,info=pcall(C_Texture.GetAtlasInfo,name)
                    if ok and info then return {atlas=name} end
                end
                return {file="Interface/Cursor/"..stem:gsub("^Crosshair_","")}
            end
            if (atlas and atlas~="") or file then
                return {atlas=atlas~="" and atlas or nil,file=file,coords={t:GetTexCoord()}}
            end
        end
    end
end
local mirror=P_mirror
C.padMirror=mirror
C.padHeldLayer=function(applied) return heldLayer(applied) end
local FACENAME={A="Jump",B="Back",X="Interact",Y="Inspect"}
-- the game's own keys that aren't on its bar
local GAMEKEY={
    ST={"Start menu","Interface/Icons/INV_Misc_Gear_01"},
    SE={"Select","Interface/Icons/INV_Misc_GroupNeedMore"},
}
local function slotAction(slot)
    local tex=slot and GetActionTexture and GetActionTexture(slot)
    if not tex then return end
    local kind,id=GetActionInfo(slot)
    local title=kind=="spell" and ((C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)) or (GetSpellInfo and GetSpellInfo(id)))
        or kind=="item" and (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id))
        or GetActionText and GetActionText(slot) or ""
    return {native=true,icon=tex,name=title,slot=slot,spell=kind=="spell" and id or nil}
end
local function gameAction(key,layer)
    local P=C.pad
    local i=P and P.keyIndex and P.keyIndex()[key]
    local bars=i and P.gameButtons()
    local btn=bars and bars[layer] and bars[layer][i]
    local slot=btn and P.slotOf(btn)
    local tex=slot and GetActionTexture and GetActionTexture(slot)
    if not tex then
        local art=mirror(btn)
        if art then return {native=true,art=art,name=layer=="bare" and FACENAME[key] or ""} end
        local g=GAMEKEY[key]
        if g and layer=="bare" and not btn then return {native=true,icon=g[2],name=g[1]} end
        if key=="R3" and layer=="bare" and not btn then return native(P and P.KEYS and P.KEYS.R3 or "PADRSTICK",key,layer) end
        return
    end
    return slotAction(slot)
end
-- (for the Binds tab: the game's own action in a given form)
function C.gameAction(key,layer,form)
    local P=C.pad
    local a=slotAction(P.gameSlot(key,layer,form))
    if a then return a end
    -- (what the bar draws now is only right for the form you're in)
    if layer=="bare" or P.currentForm()==form then return gameAction(key,layer) end
end
-- Portraits: the game paints them on a background thread, so each slot has a
-- texture of its own for them (no mask: they come round, and nothing else is
-- ever put in it), painted again only when the unit or its looks changed.
local looks={}
do
    local ev=CreateFrame("Frame")
    for _,e in ipairs({"UNIT_PORTRAIT_UPDATE","PORTRAITS_UPDATED","GROUP_ROSTER_UPDATE","PLAYER_ENTERING_WORLD"}) do pcall(ev.RegisterEvent,ev,e) end
    ev:SetScript("OnEvent",function(_,e,unit)
        if e=="UNIT_PORTRAIT_UPDATE" and C.readable(unit) and type(unit)=="string" then looks[unit]=(looks[unit] or 0)+1
        else looks.all=(looks.all or 0)+1 end
    end)
end
local function portrait(s,unit)
    if not s.face then
        s.face=s.f:CreateTexture(nil,"ARTWORK",nil,1)
        s.face:SetAllPoints(s.icon)
    end
    local id=UnitGUID and UnitGUID(unit)
    id=C.readable(id) and id or ""
    local is=unit..":"..id..":"..(looks[unit] or 0)..":"..(looks.all or 0)
    if s.faceIs~=is then s.faceIs=is; SetPortraitTexture(s.face,unit) end
    s.face:Show()
end
local function fill(s,a,combo,key,layer)
    s.hp:Hide()
    if s.face and not partyUnit(a) then s.face:Hide() end
    s.f:SetAlpha(1)
    s.empty=nil
    s.spell,s.spellUnit=nil,nil
    if a==false then a=nil elseif not a then a=gameAction(key,layer) or native(combo,key,layer) end
    s.tip=a
    if a and a.native then
        s.icon:SetDesaturated(s.grey or false)
        if a.art and a.art.atlas then
            s.icon:SetAtlas(a.art.atlas)
        elseif a.art then
            s.icon:SetTexture(a.art.file)
            local c=a.art.coords
            if c and #c==8 then s.icon:SetTexCoord(unpack(c)) end
        else
            s.icon:SetTexture(a.icon)
            s.icon:SetTexCoord(0,1,0,1)
        end
        s.name:SetTextColor(.7,.74,.78)
        s.name:SetText(a.name or "")
        if s.text then s.text:SetText(a.name or "") end
        s.f:SetAlpha(.75)
        setSlotCount(s,nil)
        if a.slot then C.slotCooldown(s.cd,a.slot,true)
        elseif a.spell then C.spellCooldown(s.cd,a.spell,true)
        else s.cd:Clear() end
        setOn(s,a.slot and IsCurrentAction and IsCurrentAction(a.slot))
        s.act,s.gslot,s.spell,s.spellUnit=nil,a.slot,a.spell,a.spellUnit
        return
    end
    if not a then
        s.empty=true
        -- An empty slot may have just shown a range- or power-tinted spell.
        s.grey=nil
        s.icon:SetDesaturated(false)
        s.icon:SetTexCoord(0,1,0,1)
        s.icon:SetColorTexture(.12,.14,.17,1)
        s.icon:SetVertexColor(1,1,1,1)
        if s.flash then s.flash:Hide() end
        s.name:SetText(""); if s.text then s.text:SetText("") end
        setSlotCount(s,nil)
        s.cd:Clear(); setOn(s,false); s.act,s.gslot=nil,nil
        return
    end
    local unit=partyUnit(a)
    if unit then
        if UnitExists(unit) then
            s.icon:SetTexCoord(0,1,0,1)
            s.icon:SetColorTexture(.12,.14,.17,1)
            s.icon:SetVertexColor(1,1,1,1)
            portrait(s,unit)
            local _,class=UnitClass(unit)
            local c=RAID_CLASS_COLORS and class and RAID_CLASS_COLORS[class]
            s.name:SetText(UnitName(unit) or "")
            if c then s.name:SetTextColor(c.r,c.g,c.b) end
            local dead=UnitIsDeadOrGhost(unit)
            s.face:SetDesaturated(dead and true or false)
            local rawHp,rawMax=UnitHealth(unit),UnitHealthMax(unit)
            local hp,max=number(rawHp),number(rawMax)
            if hp and max and max>0 then
                s.hp:SetMinMaxValues(0,max); s.hp:SetValue(hp)
                if c then s.hp:SetStatusBarColor(c.r,c.g,c.b) end
                s.hp:Show()
            elseif not (hp and max) then
                -- secret in combat: unreadable here, but the bar takes them as they are
                if pcall(s.hp.SetMinMaxValues,s.hp,0,rawMax) and pcall(s.hp.SetValue,s.hp,rawHp) then
                    if c then s.hp:SetStatusBarColor(c.r,c.g,c.b) end
                    s.hp:Show()
                end
            end
        else
            if s.face then s.face:Hide() end
            s.icon:SetColorTexture(.12,.14,.17,1)
            s.empty=true
            s.name:SetText(""); s.icon:SetDesaturated(false)
        end
        if s.text then s.text:SetText(UnitName(unit) or "") end
        setSlotCount(s,nil)
        s.cd:Clear(); setOn(s,false); s.act,s.gslot=nil,nil
        return
    end
    s.icon:SetDesaturated(s.grey or false)
    s.icon:SetTexture(iconOf(a))
    s.icon:SetTexCoord(0,1,0,1)
    s.name:SetTextColor(.92,.94,.82)
    s.name:SetText(titleOf(a))
    if s.text then s.text:SetText(titleOf(a)) end
    if a.t=="item" then setSlotCount(s,itemCount(a.v))
    elseif a.radar and C.radar then
        local _,_,_,itemID,cnt=C.radar.info(a.radar)
        setSlotCount(s,itemID and cnt or nil)
    else setSlotCount(s,nil) end
    cooldown(s,a)
end

-- Tooltips on the desktop's loose pads: what the button does now, as the
-- mouse rests on it. Only hovering: clicks go through to the game, and an
-- empty place doesn't take the mouse at all.
local function spellId(v)
    if tonumber(v) then return tonumber(v) end
    if not v then return end
    local ok,info=pcall(function() return C_Spell.GetSpellInfo(v) end)
    return ok and type(info)=="table" and C.number(info.spellID) or nil
end
-- what a tooltip shows: one of the game's own ("spell", "item", "action",
-- "unit" and its id), or none; and the button's name
local function tipOf(s)
    local a=s.tip
    if not a then return end
    local title=C.text(a.native and a.name or titleOf(a),"")
    local unit=partyUnit(a)
    if unit then
        if UnitExists(unit) then return "unit",unit,title end
        return
    end
    if a.t=="spell" or a.spell then
        local id=spellId(a.spell or a.v)
        if id then return "spell",id,title end
    end
    if a.t=="item" then return "item",tonumber(a.v),title end
    if a.slot then return "action",a.slot,title end
    if a.t=="macro" then
        if a.smart or a.name=="Smart attack" then return "spell",(select(3,smartIcon())),title end
        if a.radar and C.radar then
            local _,_,_,itemID=C.radar.info(a.radar)
            if itemID then return "item",itemID,title end
            return nil,nil,title
        end
        local id=spellId(macroSpell(a))
        if id then return "spell",id,title end
        local item=tostring(a.v or ""):match("item:(%d+)")
        if item then return "item",tonumber(item),title end
    end
    return nil,nil,title
end
local TIPCALL={spell="SetSpellByID",item="SetItemByID",action="SetAction",unit="SetUnit"}
local function hideTip(s)
    s.tipIs=nil
    if GameTooltip and GameTooltip:GetOwner()==s.f then GameTooltip:Hide() end
end
local function showTip(s)
    if not GameTooltip then return end
    local kind,id,title=tipOf(s)
    if not kind and (title or "")=="" then return hideTip(s) end
    local is=table.concat({tostring(kind),tostring(id),title,s.keys or ""},"|")
    if s.tipIs==is and GameTooltip:GetOwner()==s.f then return end
    s.tipIs=is
    GameTooltip:SetOwner(s.f,"ANCHOR_RIGHT")
    local call=kind and GameTooltip[TIPCALL[kind]]
    if not (call and id and pcall(call,GameTooltip,id)) then GameTooltip:SetText(title,1,.82,0) end
    if s.keys then GameTooltip:AddLine(s.keys,.55,.8,1) end
    GameTooltip:Show()
end
local function hoverable(s)
    s.f:SetScript("OnEnter",function() s.over=true; showTip(s) end)
    s.f:SetScript("OnLeave",function() s.over=nil; hideTip(s) end)
    -- (OnEnter turns the mouse on: both off again, hovering as slots fill)
    if s.f.SetMouseClickEnabled then s.f:SetMouseClickEnabled(false); s.f:SetMouseMotionEnabled(false) end
    s.hovers=false
end
local KEYNAME={[""]="",["lb|"]="LB + ",["rb|"]="RB + ",["lbrb|"]="LB + RB + "}
local LAYERKEY={bare="",lt="LT + ",rt="RT + ",ltrt="LT + RT + "}
local function syncTip(s,key,layer,hold)
    if s.hovers==nil then hoverable(s) end
    local pre=hold~="" and KEYNAME[hold] or LAYERKEY[layer] or ""
    s.keys=pre..LABEL[key]
    local on=not s.empty and s.tip~=nil
    if on~=s.hovers and s.f.SetMouseMotionEnabled then
        s.hovers=on
        s.f:SetMouseMotionEnabled(on)
        if not on and s.over then s.over=nil; hideTip(s) end
    end
    if s.over then showTip(s) end
end

local LAYERNAME={bare="",lt="LT",rt="RT",ltrt="LT + RT"}
local CONDNAME={F="Friendly target",H="Hostile",N=""}
-- What a group shows while layer and hold are held, and if that's what the
-- buttons do now.
local function groupShows(g,layer,hold)
    -- (both: the plain set gives its place to LT + RT and LB + RB)
    if g.both and hold=="lbrb|" then return "bare",hold,true end
    if g.both and hold=="" and layer=="ltrt" then return layer,"",true end
    if g.hold and (hold==g.hold or not g.layer) then return "bare",g.hold,hold==g.hold end
    return g.layer,"",hold=="" and layer==g.layer
end
C.padGroupShows=groupShows
-- Redraws when what is held, the form, the target or the party changed
-- (force: also every refresh, for cooldowns and health).
function view:update(force)
    local now=GetTime()
    if not self.loose then
        self:slide(self.lastSlide and now-self.lastSlide or .016)
        self.lastSlide=now
        if C.cardsTick then C.cardsTick(self) end
    end
    local P=C.pad
    if not (P and P.applied) then return end
    self:pressTick(now)
    local p=P.profile()
    local layer,hold=heldLayer(P.applied)
    -- A single shoulder often arrives just before the second half of a chord.
    -- Wait briefly before drawing that intermediate layer. Binds stay immediate.
    if hold~=self.rawHold then self.rawHold,self.rawHoldAt=hold,now end
    if (hold=="lb|" or hold=="rb|") and now-self.rawHoldAt<.075 then
        hold=self.realHold=="lbrb|" and "lbrb|" or ""
    end
    self.realHold=hold
    if self.group then
        local on
        layer,hold,on=groupShows(self.group,layer,hold)
        if on~=self.active then
            self.active=on
            self.holder:SetAlpha(on and 1 or .6); self.band:SetAlpha(on and 1 or .6)
        end
    end
    -- Triggers and the completed chord show immediately.
    if not force and layer==self.lastLayer and hold==self.lastHold and self.lookAt and now-self.lookAt<.095 then return end
    self.lastLayer,self.lastHold,self.lookAt=layer,hold,now
    local solo=not (IsInGroup and IsInGroup())
    local cond=P.condition(p)
    local form=P.currentForm()
    local smartX,smartUnit
    if layer=="bare" and hold=="" then smartX,smartUnit=P.smartXAction() end
    local sig=layer..hold..cond..form..(smartX or "")..(smartUnit or "")..(solo and ":solo" or ":group")
    -- the game's own face art changes with what's in front of you
    local bars=P.gameButtons and P.gameButtons()
    for _,k in ipairs({"A","B","X","Y"}) do
        local i=P.keyIndex()[k]
        local art=bars and bars[layer] and i and mirror(bars[layer][i])
        sig=sig..(art and tostring(art.atlas or art.file) or "-")
    end
    -- the game's own button flashing: copied every tick; a bind of ours
    -- that attacks (Smart attack, /startattack, Shoot / Auto Shot) flashes
    -- the same way while auto attack or the ranged attack is on
    local attacking=attackOn()
    for key,sl in pairs(self.slots) do
        local i=P.keyIndex()[key]
        local gb=bars and bars[layer] and i and bars[layer][i]
        local fl=gb and gb.GetName and _G[(gb:GetName() or "").."Flash"]
        local mine=P.resolve(P.profile(),key,layer,P.condition(P.profile()),P.currentForm())
        local on
        -- (ours blinks like the game's button: on and off every 0.4 s)
        if key=="X" and smartX then on=(smartX=="shoot" and C.autoRepeat(P.applied.rangedSpell) or smartX=="melee" and attacking) and (now%.8)<.4
        elseif mine then on=hold=="" and attacking and attacks(mine) and (GetTime()%.8)<.4
        elseif key~="LB" or not solo then on=hold=="" and fl and fl.IsShown and fl:IsShown() end
        if sl.flash then sl.flash:SetShown(on and true or false) end
    end
    -- range / power tints, the "on" glow and the cooldowns, five times a
    -- second (a cooldown started while the layer is held shows at once)
    local now=GetTime()
    if not self.tintAt or now-self.tintAt>.2 then
        self.tintAt=now
        for _,sl in pairs(self.slots) do
            if sl.icon then tint(sl) end
            if sl.act then cooldown(sl,sl.act)
            elseif sl.gslot then C.slotCooldown(sl.cd,sl.gslot,true)
            elseif sl.spell then C.spellCooldown(sl.cd,sl.spell,true) end
            -- Smart attack's picture follows what it will do
            local a=sl.act
            if sl.icon and a and a.t=="macro" and (a.smart or a.name=="Smart attack") then
                local tex,label=smartIcon()
                if tex~=sl.smartTex then sl.smartTex=tex; sl.icon:SetTexture(tex) end
                if label~=sl.smartLabel then
                    sl.smartLabel=label
                    if sl.name then sl.name:SetText(label) end
                    if sl.text then sl.text:SetText(label) end
                end
            elseif a and a.t=="item" then
                setSlotCount(sl,itemCount(a.v))
            elseif a and a.radar and C.radar then
                local tex,label,target,itemID,cnt=C.radar.info(a.radar)
                local title=target or label or a.name or ""
                if tex and sl.icon and tex~=sl.radarTex then sl.radarTex=tex; sl.icon:SetTexture(tex) end
                if title~=sl.radarTitle then
                    sl.radarTitle=title
                    if sl.name then sl.name:SetText(title) end
                    if sl.text then sl.text:SetText(title) end
                end
                setSlotCount(sl,itemID and cnt or nil)
            end
        end
    end
    if not force and sig==self.sig then return end
    self.sig=sig
    for key,s in pairs(self.slots) do
        -- shoulders show their own bare action while a hold set is up
        local l=layer
        local a
        if hold~="" then
            -- holding LB / RB: only that hold set
            local h=P.get(p,P.HOLD[hold],key,l)
            a=h and h.t~="clear" and h or nil
            if not h and hold=="lb|" and solo and key=="LB" then
                a={native=true,art={atlas="gamepad-targeting-friendly"},name="Target friend"}
            end
            fill(s,a or false,nil,key,l)
            if s.icon then tint(s) end
        elseif key=="X" and smartX then
            if smartX=="shoot" then
                local id=P.applied.rangedSpell
                local label=(C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id))
                    or (GetSpellInfo and GetSpellInfo(id)) or "Shoot"
                a={native=true,icon=spellTex(id) or GetInventoryItemTexture("player",18) or QUESTION,name=label,spell=id,spellUnit=smartUnit}
            else
                local i=P.keyIndex().X
                local btn=bars and bars.bare and i and bars.bare[i]
                local interacting=smartX=="interact"
                local icon=interacting and BINDICON.INTERACTTARGET
                    or C.meleeIcon() or spellTex(6603)
                a={native=true,art=interacting and mirror(btn) or nil,
                    icon=icon,name=interacting and "Interact" or smartX=="melee" and "Attack" or "",
                    spell=smartX=="melee" and 6603 or nil,spellUnit=smartX=="melee" and smartUnit or nil}
            end
        elseif (key=="LB" or key=="RB") and l=="bare" then
            -- the game's own targeting art (its shoulder icons)
            local unit=_G.GamepadMainActionBarFramePageUnit
            local t=unit and unit[key=="LB" and "LeftShoulderIcon" or "RightShoulderIcon"]
            local atlas=t and t.GetAtlas and t:GetAtlas()
            if not atlas or atlas=="" or (key=="LB" and solo) then
                atlas=key=="LB" and "gamepad-targeting-friendly" or "gamepad-targeting-hostile"
            end
            a={native=true,art={atlas=atlas},name=key=="LB" and "Target friend" or "Target enemy"}
        else
            local set
            a,set=P.resolve(p,key,l,cond,form)
            -- (blocked: nothing, not the game's; those keys have none to block)
            if not a and set and P.keyIndex()[key] then a=false end
        end
        local slot=hold=="" and a==nil and form~="none" and P.bleed and P.bleed[form] and P.bleed[form][key] and P.bleed[form][key][l]
        if slot and GetActionTexture and GetActionTexture(slot) then
            local kind,id=GetActionInfo(slot)
            a={native=true,icon=GetActionTexture(slot),slot=slot,
                name=kind=="spell" and ((C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)) or (GetSpellInfo and GetSpellInfo(id))) or (GetActionText and GetActionText(slot)) or ""}
        end
        if hold=="" then
            fill(s,a,P.combo(key,l,P.applied.mods) or P.KEYS[key],key,l)
            if s.icon then tint(s) end
        end
        if self.loose then syncTip(s,key,layer,hold) end
        -- (nothing on it: as faint as you want it)
        if self.loose and s.empty then s.f:SetAlpha(C.desktopEmpty()) end
    end
    local parts={}
    if form~="none" then parts[#parts+1]=form:sub(1,1):upper()..form:sub(2) end
    if CONDNAME[cond]~="" then parts[#parts+1]=CONDNAME[cond] end
    self.state:SetText((not self.group or self.group.layer=="bare") and table.concat(parts," • ") or "")
    self.layer:SetText(hold=="lb|" and "LB" or hold=="rb|" and "RB" or hold=="lbrb|" and "LB+RB" or LAYERNAME[layer])
end
do
    local ev=CreateFrame("Frame")
    for _,e in ipairs({"SPELL_UPDATE_COOLDOWN","ACTIONBAR_UPDATE_COOLDOWN"}) do pcall(ev.RegisterEvent,ev,e) end
    ev:SetScript("OnEvent",function()
        if C.padView then C.padView.tintAt=nil end
        for _,v in ipairs(looseViews) do v.tintAt=nil end
    end)
end
-- (for the Binds tab)
C.padTitle=titleOf
C.padIcon=iconOf
