-- ThorCompanion's controller bar: actions on the controller's buttons that
-- change with the layer (LT / RT held), the form or stance, and the target
-- (a hostile or a friendly one), plus hold-LB / hold-RB / LB+RB sets.
--
-- Profile (one per character, all kept account-wide by GUID):
--   sets[set][key][layer] = action
--     set:   "base", "form:<form>", "hostile", "hostile:<form>",
--            "friendly", "holdlb", "holdrb", "lbrb"
--     key:   A B X Y Up Down Left Right LB RB L3 R3 SE ST
--     layer: bare lt rt ltrt   (hold sets use bare only)
--   action = {t="spell"|"item"|"macro"|"bind"|"clear", v=value, name=, icon=}
--     bind: a game binding command (TOGGLEAUTORUN ...)
--     clear: nothing here, and no fallback to a lower set
--   hostileMode = "target" (hostile target), "combat" (in combat) or "off"
--
-- A key with nothing in the current sets is not bound by us at all: the
-- game's own binding (its controller bars, Jump, Interact...) stays.
--
-- Secure side: one SecureActionButton per key and layer, bound by a secure
-- header. A state driver gives the header the current condition and form;
-- the header's own code picks the first set with an action for each button
-- and sets or clears its override binding, in combat too. Holding LB / RB
-- (our own buttons when a hold set has actions) switches to the hold sets
-- the same way; LB / RB's own action runs on release if nothing else was
-- pressed while held.
local _, C = ...
local P={}
C.pad=P

P.KEYS={A="PAD1",B="PAD2",X="PAD3",Y="PAD4",Up="PADDUP",Down="PADDDOWN",Left="PADDLEFT",Right="PADDRIGHT",
    LB="PADLSHOULDER",RB="PADRSHOULDER",L3="PADLSTICK",R3="PADRSTICK",SE="PADBACK",ST="PADFORWARD"}
P.ORDER={"Up","Down","Left","Right","A","B","X","Y","LB","RB","L3","R3","SE","ST"}
P.LAYERS={"bare","lt","rt","ltrt"}
P.HOLD={["lb|"]="holdlb",["rb|"]="holdrb",["lbrb|"]="lbrb"}

local function combat() return InCombatLockdown and InCombatLockdown() end
local function say(t) if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cff7fd4f5ThorCompanion|r "..t) end end
local function copy(t)
    if type(t)~="table" then return t end
    local o={}
    for k,v in pairs(t) do o[k]=copy(v) end
    return o
end
P.copy=copy

---------------------------------------------------------------------------
-- Storage
---------------------------------------------------------------------------
local function account()
    ThorCompanionAccountDB=ThorCompanionAccountDB or {}
    local a=ThorCompanionAccountDB
    a.pad=a.pad or {chars={}}
    a.pad.chars=a.pad.chars or {}
    return a.pad
end
function P.newProfile() return {version=1,sets={},hostileMode="target"} end
local function guid() return UnitGUID and UnitGUID("player") end
-- This character's profile; a new character starts from the default.
function P.profile()
    local a=account()
    local id=guid()
    if not id then return P.newProfile() end
    local p=a.chars[id]
    if not p then
        p=a.default and copy(a.default.profile) or P.newProfile()
        p.fromDefault=a.default and a.default.from or nil
        a.chars[id]=p
    end
    p.sets=p.sets or {}
    p.name=UnitName and UnitName("player") or p.name
    local _,class=UnitClass and UnitClass("player")
    p.class=class or p.class
    return p
end
function P.get(p,set,key,layer)
    local s=p.sets[set]
    local k=s and s[key]
    return k and k[layer]
end
function P.put(p,set,key,layer,action)
    p.sets[set]=p.sets[set] or {}
    p.sets[set][key]=p.sets[set][key] or {}
    p.sets[set][key][layer]=action
end

---------------------------------------------------------------------------
-- Forms and stances: index -> key ("bear", "cat", "battle"...)
---------------------------------------------------------------------------
local function formKey(name)
    name=tostring(name or ""):lower():gsub("^dire ",""):gsub(" form$",""):gsub(" stance$",""):gsub(" presence$","")
    return name~="" and name or nil
end
function P.forms()
    local out={}
    local n=GetNumShapeshiftForms and GetNumShapeshiftForms() or 0
    for i=1,n do
        local _,_,_,spell=GetShapeshiftFormInfo(i)
        local name=spell and (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spell) or (GetSpellInfo and GetSpellInfo(spell)))
        out[i]=formKey(name) or ("form"..i)
    end
    return out
end
function P.currentForm()
    local i=GetShapeshiftForm and GetShapeshiftForm() or 0
    return i>0 and P.forms()[i] or "none"
end

---------------------------------------------------------------------------
-- Which sets are tried, in order, for a condition, form and hold
---------------------------------------------------------------------------
-- cond: "F" friendly target, "H" hostile target / in combat, "N" neither
function P.order(cond,form,hold)
    local list={}
    if hold and P.HOLD[hold] then list[#list+1]=P.HOLD[hold] end
    if cond=="F" then list[#list+1]="friendly" end
    if cond=="H" then
        if form~="none" then list[#list+1]="hostile:"..form end
        list[#list+1]="hostile"
    end
    if form~="none" then list[#list+1]="form:"..form end
    list[#list+1]="base"
    return list
end
-- The action a key and layer has right now (display, and tests).
function P.resolve(p,key,layer,cond,form,hold)
    for _,set in ipairs(P.order(cond,form,hold)) do
        local a=P.get(p,set,key,layer)
        if a then
            if a.t=="clear" then return nil,set end
            return a,set
        end
    end
end
-- The current condition as the state driver sees it.
function P.condition(p)
    if UnitExists and UnitExists("target") then
        if UnitCanAssist and UnitCanAssist("player","target") then return "F" end
        if p.hostileMode=="target" and UnitCanAttack and UnitCanAttack("player","target") and not UnitIsDead("target") then return "H" end
    end
    if p.hostileMode=="combat" and combat() then return "H" end
    return "N"
end

---------------------------------------------------------------------------
-- Layers -> binding keys (LT / RT act as the modifiers the game's
-- GamePadEmulate* settings give them)
---------------------------------------------------------------------------
local MODRANK={ALT=1,CTRL=2,SHIFT=3}
function P.triggerMods()
    local m={}
    local cvar=C_CVar and C_CVar.GetCVar or GetCVar
    for mod,name in pairs({SHIFT="GamePadEmulateShift",CTRL="GamePadEmulateCtrl",ALT="GamePadEmulateAlt"}) do
        local v=cvar and cvar(name)
        if v=="PADLTRIGGER" then m.lt=mod elseif v=="PADRTRIGGER" then m.rt=mod end
    end
    return m
end
function P.combo(key,layer,mods)
    local list={}
    if layer=="lt" or layer=="ltrt" then if not mods.lt then return end; list[#list+1]=mods.lt end
    if layer=="rt" or layer=="ltrt" then if not mods.rt then return end; list[#list+1]=mods.rt end
    table.sort(list,function(a,b) return MODRANK[a]<MODRANK[b] end)
    return (#list>0 and table.concat(list,"-").."-" or "")..P.KEYS[key]
end

---------------------------------------------------------------------------
-- Secure side
---------------------------------------------------------------------------
-- Runs in the header's restricted environment. For every button and layer
-- it stores the action the current sets give ("r:<layer>:k" / ":v") and
-- binds the button's keys while it has anything (or must stay ours: hold
-- shoulders, or a layer action over the game's own button). A button with
-- only a game binding command (Auto Run) on its plain layer gets that
-- command bound straight.
local RESOLVE=[[
local st=self:GetAttribute("pad-state") or "N:none"
local list="order:"..(self:GetAttribute("hold") or "")..st
local n=self:GetAttribute(list.."#") or 0
for i=1,(self:GetAttribute("count") or 0) do
    local b=self:GetFrameRef("b"..i)
    local any,cmd=false,nil
    for li=1,4 do
        local layer=li==1 and "bare" or li==2 and "lt" or li==3 and "rt" or "ltrt"
        local kind,val
        for j=1,n do
            local set=self:GetAttribute(list..":"..j)
            kind=b:GetAttribute("k:"..set..":"..layer)
            if kind then val=b:GetAttribute("v:"..set..":"..layer) break end
        end
        if kind=="clear" then kind,val=nil,nil end
        b:SetAttribute("r:"..layer..":k",kind)
        b:SetAttribute("r:"..layer..":v",val)
        local m
        if kind then
            for j=1,n do
                local set=self:GetAttribute(list..":"..j)
                if b:GetAttribute("k:"..set..":"..layer) then m=b:GetAttribute("m:"..set..":"..layer) break end
            end
        end
        b:SetAttribute("r:"..layer..":m",m)
        -- a game binding command can't be clicked: on the plain layer it is
        -- bound straight (the trigger layers then press the same command)
        if kind=="bind" then if layer=="bare" then cmd=val end
        elseif kind then any=true end
    end
    if b:GetAttribute("hasbleed") then any=true end
    local combos=b:GetAttribute("combos") or 0
    for c=1,combos do
        local combo=b:GetAttribute("combo"..c)
        if cmd and not any and not b:GetAttribute("always") then
            self:SetBinding(true,combo,cmd)
        elseif b:GetAttribute("always") or b:GetAttribute("r:bare:k") or (any and b:GetAttribute("native")) then
            self:SetBindingClick(true,combo,b:GetAttribute("bname"),"LeftButton")
        else
            self:ClearBinding(combo)
        end
    end
end
]]
local SETHOLD=[[
local lb,rb=self:GetAttribute("lbheld"),self:GetAttribute("rbheld")
self:SetAttribute("hold",(lb and rb) and "lbrb|" or lb and "lb|" or rb and "rb|" or "")
self:RunAttribute("resolve")
]]
-- Every press of one of our buttons: which layer is held (the game's own
-- trigger state, or emulated Shift / Ctrl / Alt), then that layer's action,
-- else the game's own button for this key. Hold shoulders (LB / RB with a
-- hold set) switch sets while held on their plain layer, and run their own
-- action on release when nothing else was pressed.
local PRESS=[[
local lt,rt
local pad=GetGamePadState and GetGamePadState()
local li,ri=owner:GetAttribute("ltidx"),owner:GetAttribute("rtidx")
if pad and pad.buttons then
    lt=li and pad.buttons[li] or false
    rt=ri and pad.buttons[ri] or false
end
local lm,rm=owner:GetAttribute("ltmod"),owner:GetAttribute("rtmod")
if (lm=="SHIFT" and IsShiftKeyDown()) or (lm=="CTRL" and IsControlKeyDown()) or (lm=="ALT" and IsAltKeyDown()) then lt=true end
if (rm=="SHIFT" and IsShiftKeyDown()) or (rm=="CTRL" and IsControlKeyDown()) or (rm=="ALT" and IsAltKeyDown()) then rt=true end
local layer=(lt and rt) and "ltrt" or lt and "lt" or rt and "rt" or "bare"
owner:SetAttribute("lastpress",(self:GetAttribute("bname") or "?").." "..layer.." pad="..(pad and "yes" or "no").." lt="..tostring(lt).." rt="..tostring(rt).." kind="..tostring(self:GetAttribute("r:"..layer..":k")))
local which=self:GetAttribute("holdkey")
if which and layer=="bare" then
    -- The game's own LB / RB gets the press and the release (its right
    -- stick targeting while held); a tap also runs our action. The secure
    -- button acts on whichever phase useOnKeyDown names, so it is set for
    -- this phase.
    local nd,nu=self:GetAttribute("nativedown"),self:GetAttribute("nativeup")
    if down then
        owner:SetAttribute(which.."held",1)
        owner:SetAttribute(which.."used",nil)
        owner:RunAttribute("sethold")
        if not nd then return false end
        self:SetAttribute("useOnKeyDown",true)
        self:SetAttribute("type","macro")
        self:SetAttribute("macrotext",nd)
        return
    end
    owner:SetAttribute(which.."held",nil)
    owner:RunAttribute("sethold")
    local text=nu
    if not owner:GetAttribute(which.."used") then
        local m=self:GetAttribute("r:bare:m")
        if m then text=text and (text.."\n"..m) or m end
    end
    if not text then return false end
    self:SetAttribute("useOnKeyDown",false)
    self:SetAttribute("type","macro")
    self:SetAttribute("macrotext",text)
    return
elseif which then
    self:SetAttribute("useOnKeyDown",true)
    if not down then return false end
elseif not which and down then
    if owner:GetAttribute("lbheld") then owner:SetAttribute("lbused",1) end
    if owner:GetAttribute("rbheld") then owner:SetAttribute("rbused",1) end
end
local kind=self:GetAttribute("r:"..layer..":k")
if kind=="spell" or kind=="item" or kind=="macro" then
    self:SetAttribute("type",kind)
    self:SetAttribute(kind=="macro" and "macrotext" or kind,self:GetAttribute("r:"..layer..":v"))
    return
end
local form=owner:GetAttribute("pad-form") or "none"
local slot=form~="none" and self:GetAttribute("bleed:"..form..":"..layer)
if slot then
    self:SetAttribute("type","action")
    self:SetAttribute("action",slot)
    return
end
local nat=self:GetAttribute("native")
if nat then
    self:SetAttribute("type","macro")
    self:SetAttribute("macrotext",nat)
    return
end
return false
]]

local header
local buttons={}
local function button(key)
    local name="ThorPad_"..key
    local b=buttons[name]
    if b then return b end
    b=CreateFrame("Button",name,UIParent,"SecureActionButtonTemplate")
    b:Hide()
    b:SetAttribute("bname",name)
    b.key=key
    buttons[name]=b
    return b
end
local function ensureHeader()
    if header then return header end
    header=CreateFrame("Frame","ThorPadHeader",UIParent,"SecureHandlerStateTemplate")
    header:SetAttribute("resolve",RESOLVE)
    header:SetAttribute("sethold",SETHOLD)
    header:SetAttribute("_onstate-pad",[[self:SetAttribute("pad-state",newstate) self:RunAttribute("resolve")]])
    header:SetAttribute("_onstate-padform",[[self:SetAttribute("pad-form",newstate)]])
    return header
end
P.header=function() return header end

-- The macro condition string for the state driver.
function P.driver(p)
    local forms=P.forms()
    local parts={}
    local friendly=p.sets.friendly~=nil
    local hostile=p.hostileMode=="target" and "harm,nodead" or p.hostileMode=="combat" and "combat" or nil
    for i,key in ipairs(forms) do
        if friendly then parts[#parts+1]="[form:"..i..",help]F:"..key end
        if hostile then parts[#parts+1]="[form:"..i..","..hostile.."]H:"..key end
        parts[#parts+1]="[form:"..i.."]N:"..key
    end
    if friendly then parts[#parts+1]="[help]F:none" end
    if hostile then parts[#parts+1]="["..hostile.."]H:none" end
    parts[#parts+1]="N:none"
    return table.concat(parts,";"),forms
end

-- Where LT / RT are in the game's controller button list (the list
-- GetGamePadState() gives, counted from 1).
function P.triggerIndex()
    local pad=C_GamePad
    local function at(name)
        if pad and pad.ButtonBindingToIndex then
            local ok,i=pcall(pad.ButtonBindingToIndex,name)
            if ok and type(i)=="number" then return i+1 end
        end
    end
    return at("PADLTRIGGER"),at("PADRTRIGGER")
end
-- The game's own action on a key, as a /click that presses it (down).
-- P.natives[key]: the game's own button there, for the Home display.
P.natives={}
-- The game's own handling of a controller key: its input button for the
-- key (InputFunctionBindingButton_PAD1 ...), which picks its own page and
-- layer, Jump / Interact, and LB / RB's right-stick targeting. Pressed
-- down, then up. (Its controller bar buttons as a last resort for faces.)
local FACEBUTTON={A=8,B=7,X=5,Y=6}
local function inputButton(key)
    local name="InputFunctionBindingButton_"..key
    return _G[name] and name or nil
end
P.inputButton=inputButton
local function nativeClick(key,name)
    local frame,btn=inputButton(key),"LeftButton"
    if not frame then
        local action=GetBindingAction and GetBindingAction(key,true)
        frame,btn=tostring(action or ""):match("^CLICK ([^:]+):?(.*)$")
        if frame and frame:match("^ThorPad_") then frame=nil end
        if not (frame and _G[frame]) and FACEBUTTON[name] then
            frame,btn="GamepadMainActionBarFramePageUnitTopCenteredAnchorTopBarActionButton"..FACEBUTTON[name],"LeftButton"
        end
    end
    P.natives[name]=frame and _G[frame] and frame or nil
    if frame and _G[frame] then
        btn=(btn and btn~="") and btn or "LeftButton"
        return "/click "..frame.." "..btn.." 1\n/click "..frame.." "..btn.." 0",frame
    end
end

-- The game's own controller bar: one bar per layer (Top: plain, Left:
-- LT, Right: RT, Bottom: LT + RT), each with the face buttons at 5 - 8
-- (X Y B A). Every form or stance shows its own page of slots there; a
-- key a form leaves empty "bleeds through" to the caster page's slot.
local BARLAYER={TopBar="bare",LeftBar="lt",RightBar="rt",BottomBar="ltrt"}
P.FACEINDEX={X=5,Y=6,B=7,A=8}
local gameButtons
function P.gameButtons()
    if gameButtons then return gameButtons end
    local out={bare={},lt={},rt={},ltrt={}}
    local found=0
    for name,f in pairs(_G) do
        if type(name)=="string" and name:sub(1,33)=="GamepadMainActionBarFramePageUnit" then
            local bar,i=name:match("(%u%l+Bar)ActionButton(%d+)$")
            local layer=bar and BARLAYER[bar]
            if layer and type(f)=="table" then out[layer][tonumber(i)]=f; found=found+1 end
        end
    end
    if found>0 then gameButtons=out end
    return out
end
-- Which game bar button is which key: faces at 5 - 8 (X Y B A), the
-- D-pad at 1 - 4, ordered by where they sit.
function P.keyIndex()
    if P.keyIdx then return P.keyIdx end
    local map={X=5,Y=6,B=7,A=8}
    local top=P.gameButtons().bare
    local pos={}
    for i=1,4 do
        local b=top[i]
        local x,y
        if b and b.GetCenter then x,y=b:GetCenter() end
        if not (x and y) then pos=nil break end
        pos[i]={i=i,x=x,y=y}
    end
    if pos then
        table.sort(pos,function(a,b) return a.y>b.y end)
        map.Up,map.Down=pos[1].i,pos[4].i
        local mid={pos[2],pos[3]}
        table.sort(mid,function(a,b) return a.x<b.x end)
        map.Left,map.Right=mid[1].i,mid[2].i
        P.keyIdx=map
    end
    return map
end
-- The action slot a game bar button holds now.
function P.slotOf(btn)
    if not btn then return end
    local s=tonumber(btn.action) or (btn.GetAttribute and tonumber(btn:GetAttribute("action")))
    if not s and btn.GetID then local ok,id=pcall(btn.GetID,btn) s=ok and tonumber(id) or nil end
    return s and s>0 and s or nil
end
-- The slots the game's bar buttons hold in the form you are in, learned
-- out of combat: a form's empty key then bleeds through to the caster's.
function P.noteSlots()
    if combat() then return end
    local a=account()
    local _,class=UnitClass("player")
    a.slots=a.slots or {}
    a.slots[class]=a.slots[class] or {}
    local form=P.currentForm()
    local now={}
    local changed=false
    local old=a.slots[class][form] or {}
    for layer,list in pairs(P.gameButtons()) do
        now[layer]={}
        for i,b in pairs(list) do
            now[layer][i]=P.slotOf(b)
            if not old[layer] or old[layer][i]~=now[layer][i] then changed=true end
        end
    end
    a.slots[class][form]=now
    return changed
end
-- bleed[form][key][layer] = the caster's slot, where the form's own slot
-- for that key and layer is empty and the caster's is not.
function P.bleedSlots(forms)
    local a=account()
    local _,class=UnitClass("player")
    local learned=a.slots and a.slots[class] or {}
    local caster=learned.none
    local out={}
    if caster then
        local idx=P.keyIndex()
        for _,form in ipairs(forms) do
            local own=learned[form]
            if own then
                for key,i in pairs(idx) do
                    for layer,slots in pairs(own) do
                        local o,c=slots[i],caster[layer] and caster[layer][i]
                        if o and c and o~=c and not HasAction(o) and HasAction(c) then
                            out[form]=out[form] or {}
                            out[form][key]=out[form][key] or {}
                            out[form][key][layer]=c
                        end
                    end
                end
            end
        end
    end
    P.bleed=out
    return out
end

local wrapped={}
local pending
-- Builds everything from the profile. Out of combat only.
function P.apply()
    if combat() then pending=true; return false,"waiting for the fight to end" end
    pending=false
    local h=ensureHeader()
    UnregisterStateDriver(h,"pad")
    ClearOverrideBindings(h)
    if not P.enabled() then return false,P.blocked() end
    local p=P.profile()
    local mods=P.triggerMods()
    local li,ri=P.triggerIndex()
    h:SetAttribute("ltidx",li); h:SetAttribute("rtidx",ri)
    h:SetAttribute("ltmod",mods.lt); h:SetAttribute("rtmod",mods.rt)
    local hasHold={LB=false,RB=false}
    for _,set in ipairs({"holdlb","lbrb"}) do if p.sets[set] and next(p.sets[set]) then hasHold.LB=true end end
    for _,set in ipairs({"holdrb","lbrb"}) do if p.sets[set] and next(p.sets[set]) then hasHold.RB=true end end
    local driver,forms=P.driver(p)
    local bleed=P.bleedSlots(forms)
    local count=0
    for _,key in ipairs(P.ORDER) do
        local used=false
        for _,keys in pairs(bleed) do if keys[key] then used=true end end
        for name in pairs(p.sets) do
            for _,layer in ipairs(P.LAYERS) do if P.get(p,name,key,layer) then used=true end end
        end
        local always=hasHold[key]
        if used or always then
            local b=button(key)
            count=count+1
            h:SetFrameRef("b"..count,b)
            -- the plain key, and the trigger layers' keys where LT / RT are
            -- emulated modifiers
            local combos={}
            for _,layer in ipairs(P.LAYERS) do
                local c=P.combo(key,layer,mods)
                if c then local dup=false for _,x in ipairs(combos) do if x==c then dup=true end end if not dup then combos[#combos+1]=c end end
            end
            for i,c in ipairs(combos) do b:SetAttribute("combo"..i,c) end
            b:SetAttribute("combos",#combos)
            local nat,frame=nativeClick(P.KEYS[key],key)
            b:SetAttribute("native",nat)
            b:SetAttribute("nativedown",always and frame and ("/click "..frame.." LeftButton 1") or nil)
            b:SetAttribute("nativeup",always and frame and ("/click "..frame.." LeftButton 0") or nil)
            b:SetAttribute("always",always or nil)
            b:SetAttribute("holdkey",always and key:lower() or nil)
            for name in pairs(p.sets) do
                for _,layer in ipairs(P.LAYERS) do
                    local a=P.get(p,name,key,layer)
                    b:SetAttribute("k:"..name..":"..layer,a and a.t or nil)
                    b:SetAttribute("v:"..name..":"..layer,a and a.t~="clear" and (a.t=="item" and ("item:"..a.v) or a.v) or nil)
                    local m
                    if a and a.t=="spell" then
                        local sn=(C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(a.v)) or (GetSpellInfo and GetSpellInfo(a.v))
                        m=sn and ("/cast "..sn) or nil
                    elseif a and a.t=="item" then m="/use item:"..a.v
                    elseif a and a.t=="macro" then m=a.v end
                    b:SetAttribute("m:"..name..":"..layer,m)
                end
            end
            local hasbleed=false
            for _,form in ipairs(forms) do
                for _,layer in ipairs(P.LAYERS) do
                    local slot=bleed[form] and bleed[form][key] and bleed[form][key][layer] or nil
                    b:SetAttribute("bleed:"..form..":"..layer,slot)
                    if slot then hasbleed=true end
                end
            end
            b:SetAttribute("hasbleed",hasbleed or nil)
            -- Press and release both reach the button: the game's secure
            -- button acts on one of them for a key press (useOnKeyDown, or
            -- its ActionButtonUseKeyDown setting). Ours act on the press;
            -- hold shoulders on the release.
            b:RegisterForClicks("AnyDown","AnyUp")
            b:SetAttribute("useOnKeyDown",true)
            if not wrapped[b] then
                wrapped[b]=true
                SecureHandlerWrapScript(b,"OnClick",h,PRESS)
            end
        end
    end
    h:SetAttribute("count",count)
    local formList={"none"}
    for _,f in ipairs(forms) do formList[#formList+1]=f end
    for _,hold in ipairs({"","lb|","rb|","lbrb|"}) do
        for _,cond in ipairs({"F","H","N"}) do
            for _,f in ipairs(formList) do
                local base="order:"..hold..cond..":"..f
                local list=P.order(cond,f,hold~="" and hold or nil)
                h:SetAttribute(base.."#",#list)
                for j,set in ipairs(list) do h:SetAttribute(base..":"..j,set) end
            end
        end
    end
    h:SetAttribute("hold","")
    h:SetAttribute("lbheld",nil); h:SetAttribute("rbheld",nil)
    RegisterStateDriver(h,"pad",driver)
    -- the form alone, for bleed-through at the press
    local fparts={}
    for i,f in ipairs(forms) do fparts[#fparts+1]="[form:"..i.."]"..f end
    fparts[#fparts+1]="none"
    RegisterStateDriver(h,"padform",table.concat(fparts,";"))
    h:Execute([[self:RunAttribute("resolve")]])
    P.applied={count=count,mods=mods,forms=forms,lt=li,rt=ri}
    if C.refresh then C.refresh() end
    return true
end
function P.disable()
    if combat() then pending=true; return end
    if header then UnregisterStateDriver(header,"pad"); ClearOverrideBindings(header) end
    P.applied=nil
end

-- Off while ControllerForever runs (both would bind the same keys).
function P.blocked()
    local a=account()
    if a.off then return "off (/thorcompanion pad on)" end
    local loaded=C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    if loaded and loaded("ControllerForever") then return "ControllerForever is enabled: import, then disable it" end
end
function P.enabled() return P.blocked()==nil end

---------------------------------------------------------------------------
-- Import from ControllerForever (while it is enabled: its saved tables are
-- loaded then)
---------------------------------------------------------------------------
-- ControllerForever's hold slots, by index.
local HOLDKEYS={"Left","Up","Right","Down","X","Y","B","A","L3","R3"}
local function cfAction(slot,report)
    if type(slot)~="table" then return end
    if slot.cleared and not slot.spellID and not slot.macroText then return {t="clear"} end
    if slot.actionType~="macro" then
        local id=tonumber(slot.spellID)
        return id and {t="spell",v=id} or nil
    end
    local text=tostring(slot.macroText or "")
    local name=slot.macroName
    local n=text:match("ControllerForeverHealPickParty(%d)")
    if n then return {t="macro",v="/target party"..n,name="Party "..n} end
    if text:find("ControllerForeverHealPickYou",1,true) then return {t="macro",v="/target player",name="Target self"} end
    if text:match("^/cr autorun") then return {t="bind",v="TOGGLEAUTORUN",name="Auto Run"} end
    -- The game's own face actions (Jump, Interact...) stay the game's.
    if text:find("GamepadMainActionBarFramePageUnitTopCentered",1,true) then return end
    if text:find("ControllerForever",1,true) or text:match("^/cr ") then
        report[#report+1]=tostring(name or text:sub(1,40))
        return
    end
    return {t="macro",v=text,name=name,icon=slot.macroIcon}
end
local function setFrom(p,set,key,layer,slot,report)
    if not P.KEYS[key] then return end
    local a=cfAction(slot,report)
    if a then P.put(p,set,key,layer,a) end
end
-- One character's ControllerForever binds -> our profile.
function P.fromCF(c,report)
    local p=P.newProfile()
    report=report or {}
    for face,slot in pairs(type(c.slots)=="table" and c.slots or {}) do setFrom(p,"base",face,"bare",slot,report) end
    for key,layers in pairs(type(c.shoulders)=="table" and c.shoulders or {}) do
        for layer,slot in pairs(layers) do setFrom(p,"base",key,layer,slot,report) end
    end
    for form,layers in pairs(type(c.formBinds)=="table" and c.formBinds or {}) do
        for layer,keys in pairs(layers) do
            for key,slot in pairs(keys) do setFrom(p,"form:"..form,key,layer,slot,report) end
        end
    end
    for form,keys in pairs(type(c.formShoulders)=="table" and c.formShoulders or {}) do
        local set=form=="heal" and "friendly" or "form:"..form
        for key,layers in pairs(keys) do
            for layer,slot in pairs(layers) do setFrom(p,set,key,layer,slot,report) end
        end
    end
    -- per-form face sets and combat sets ("cfcombat", "cfcombat-cat")
    for form,faces in pairs(type(c.formSlots)=="table" and c.formSlots or {}) do
        local set=form=="cfcombat" and "hostile" or form:match("^cfcombat%-(.+)$") and ("hostile:"..form:match("^cfcombat%-(.+)$"))
            or form=="cfheal" and "friendly" or ("form:"..form)
        for face,slot in pairs(faces) do setFrom(p,set,face,"bare",slot,report) end
    end
    for store,set in pairs({holdLb="holdlb",holdRb="holdrb",lbLayer="lbrb"}) do
        for i,slot in pairs(type(c[store])=="table" and c[store] or {}) do
            local key=HOLDKEYS[tonumber(i) or 0]
            if key then setFrom(p,set,key,"bare",slot,report) end
        end
    end
    return p,report
end
function P.importCF()
    local S=_G.ControllerForeverSlotsDB
    local D=_G.ControllerForeverDB
    if type(S)~="table" then return false,"ControllerForever's saved binds are not loaded: enable ControllerForever, /reload, then import." end
    -- While playing, ControllerForever points its saved table at this
    -- character's own set (all characters' sets are only there at login
    -- and logout): then this character is the one imported.
    local chars=S.__chars
    if type(chars)~="table" then
        if not (S.slots or S.shoulders or S.formBinds or S.formShoulders or S.holdLb) then
            return false,"ControllerForever's binds for this character were not found."
        end
        chars={S}
        S.__guid=S.__guid or (guid() and guid():gsub("^Player%-",""))
    end
    local a=account()
    local mode=type(D)=="table" and D.abxyMode or nil
    local done,report=0,{}
    for _,c in pairs(chars) do
        local id=type(c)=="table" and c.__guid
        if id then
            local p=P.fromCF(c,report)
            p.hostileMode=(mode=="combat" or mode=="off") and mode or "target"
            p.name,p.class=c.__name,c.__class
            p.importedFrom="ControllerForever"
            a.chars["Player-"..tostring(id):gsub("^Player%-","")]=p
            done=done+1
        end
    end
    local def=type(D)=="table" and D.__defaultBinds
    if type(def)=="table" and type(def.binds)=="table" then
        local p=P.fromCF(def.binds,report)
        a.default={profile=P.withoutClass(p),from=tostring(def.from or "ControllerForever"),time=date and date("%Y-%m-%d %H:%M") or nil}
    end
    local seen,dropped={},{}
    for _,n in ipairs(report) do if not seen[n] then seen[n]=true; dropped[#dropped+1]=n end end
    return true,done,dropped
end

---------------------------------------------------------------------------
-- The default profile: everything but class spells
---------------------------------------------------------------------------
function P.withoutClass(p)
    local o=P.newProfile()
    o.hostileMode=p.hostileMode
    for set,keys in pairs(p.sets) do
        -- form sets are the class's own
        if not set:match("^form:") and not set:match("^hostile:") then
            for key,layers in pairs(keys) do
                for layer,a in pairs(layers) do
                    if a.t~="spell" then P.put(o,set,key,layer,copy(a)) end
                end
            end
        end
    end
    return o
end
function P.makeDefault()
    local p=P.profile()
    account().default={profile=P.withoutClass(p),from=p.name or "?",time=date and date("%Y-%m-%d %H:%M") or nil}
end
-- replace: this character's binds become the default's (its class spells
-- go); fill: only empty places are filled from the default.
function P.loadDefault(mode)
    local a=account()
    if not a.default then return false end
    local id=guid()
    local p=P.profile()
    if mode=="replace" then
        local n=copy(a.default.profile)
        n.name,n.class=p.name,p.class
        a.chars[id]=n
    else
        for set,keys in pairs(a.default.profile.sets) do
            for key,layers in pairs(keys) do
                for layer,act in pairs(layers) do
                    if not P.get(p,set,key,layer) then P.put(p,set,key,layer,copy(act)) end
                end
            end
        end
    end
    return true
end
function P.defaultInfo() return account().default end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local ev=CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:RegisterEvent("UPDATE_SHAPESHIFT_FORMS")
ev:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
ev:RegisterEvent("ACTIONBAR_SLOT_CHANGED")
ev:RegisterEvent("CVAR_UPDATE")
ev:SetScript("OnEvent",function(_,event,arg)
    if event=="UPDATE_SHAPESHIFT_FORM" then
        -- a form's page seen for the first time: its bleed-through changes
        if C_Timer then C_Timer.After(.3,function() if P.noteSlots() and P.applied then P.apply() end end) end
        return
    elseif event=="ACTIONBAR_SLOT_CHANGED" then
        if P.applied and not combat() and C_Timer and not P.slotTimer then
            P.slotTimer=true
            C_Timer.After(1,function() P.slotTimer=nil; P.noteSlots(); P.apply() end)
        end
        return
    end
    if event=="PLAYER_LOGIN" then
        if C_Timer then C_Timer.After(1,function() if P.noteSlots() then P.apply() end end) end
        P.apply()
    elseif event=="PLAYER_REGEN_ENABLED" then if pending then P.apply() end
    elseif event=="UPDATE_SHAPESHIFT_FORMS" then
        -- a new form learned: its index list changed
        if P.applied then local now=table.concat(P.forms(),",") if now~=table.concat(P.applied.forms,",") then P.apply() end end
    elseif event=="CVAR_UPDATE" and type(arg)=="string" and arg:match("^GamePadEmulate") then P.apply() end
end)

-- /thorcompanion pad debug: what this client binds and reports, then 20 s
-- of controller presses (which button, what the pad state shows, what our
-- secure press code read).
local watch
function P.debug()
    local cvar=C_CVar and C_CVar.GetCVar or GetCVar
    say("Emulate Shift="..tostring(cvar("GamePadEmulateShift")).." Ctrl="..tostring(cvar("GamePadEmulateCtrl")).." Alt="..tostring(cvar("GamePadEmulateAlt")))
    local li,ri=P.triggerIndex()
    say("Trigger index LT="..tostring(li).." RT="..tostring(ri).."  GetGamePadState="..tostring(GetGamePadState~=nil))
    for _,k in ipairs({"PAD1","PAD2","PAD3","PAD4","PADDUP","PADDDOWN","PADDLEFT","PADDRIGHT","PADLTRIGGER","PADRTRIGGER","PADLSHOULDER","PADRSHOULDER","PADRSTICK"}) do
        local own=GetBindingAction(k,true)
        local game=GetBindingAction(k)
        say(k..": "..tostring(game)..(own~=game and ("  (now: "..tostring(own)..")") or ""))
    end
    for k,f in pairs(P.natives) do say("fallback "..k.." -> "..tostring(f)) end
    local bars=P.gameButtons()
    for _,layer in ipairs(P.LAYERS) do
        local idx={}
        for i,b in pairs(bars[layer]) do
            local hk=b.HotKey and b.HotKey.GetText and b.HotKey:GetText()
            idx[#idx+1]=i..(hk and hk~="" and ("="..hk) or "")..(b.pageUnitSlotID and ("#"..b.pageUnitSlotID) or "")
        end
        table.sort(idx)
        say("game bar "..layer..": "..(#idx>0 and table.concat(idx," ") or "not found"))
    end
    local idx=P.keyIndex()
    local parts={}
    for _,k in ipairs({"Up","Down","Left","Right","X","Y","B","A"}) do
        local i=idx[k]
        parts[#parts+1]=k.."="..tostring(i)..":"..tostring(i and P.slotOf(bars.bare[i]))..(i and bars.rt[i] and ("/rt "..tostring(P.slotOf(bars.rt[i]))) or "")
    end
    say("keys -> button:slot now ("..P.currentForm().."): "..table.concat(parts," "))
    local _,class=UnitClass("player")
    local learned={}
    for f in pairs(account().slots and account().slots[class] or {}) do learned[#learned+1]=f end
    say("forms learned: "..(#learned>0 and table.concat(learned,", ") or "none"))
    if header then
        header:Execute([[self:SetAttribute("dbg-secure",GetGamePadState and "yes" or "no")]])
        say("GetGamePadState in secure code: "..tostring(header:GetAttribute("dbg-secure")))
    end
    say("Press buttons for 20 s (try RT + A, LT + A, plain A)...")
    -- Every frame: which controller buttons are held (as GetGamePadState
    -- lists them), printed when that changes, and our secure press code's
    -- last reading.
    watch=watch or CreateFrame("Frame")
    local last,held
    watch:SetScript("OnUpdate",function()
        local pad=GetGamePadState and GetGamePadState()
        local on={}
        if pad and pad.buttons then
            for i,v in pairs(pad.buttons) do if v then on[#on+1]=tostring(i) end end
            table.sort(on)
        end
        local now=table.concat(on,",")
        if now~=held then held=now; say("held index: "..(now~="" and now or "none")) end
        local lp=header and header:GetAttribute("lastpress")
        if lp and lp~=last then last=lp; say("our press: "..lp) end
    end)
    C_Timer.After(20,function() watch:SetScript("OnUpdate",nil); say("Debug done.") end)
end

-- /thorcompanion pad ...
function P.command(rest)
    local cmd,arg=(rest or ""):lower():match("^%s*(%S*)%s*(.-)%s*$")
    if cmd=="import" then
        local ok,n,dropped=P.importCF()
        if not ok then say(n) return end
        say(string.format("Imported %d characters from ControllerForever%s.",n,P.defaultInfo() and " and its default profile" or ""))
        if dropped and #dropped>0 then say("Not imported (ControllerForever's own functions): "..table.concat(dropped,", ")) end
        P.apply()
    elseif cmd=="on" then account().off=nil; P.apply(); say("Controller bar on. "..(P.blocked() or ""))
    elseif cmd=="off" then account().off=true; P.disable(); say("Controller bar off.")
    elseif cmd=="default" then
        if arg=="make" then P.makeDefault(); say("This character's binds (without class spells) are now the default for new characters.")
        elseif arg=="load" or arg=="fill" then
            if P.loadDefault(arg=="load" and "replace" or "fill") then P.apply(); say(arg=="load" and "Binds replaced with the default." or "Empty places filled from the default.")
            else say("No default profile yet: /thorcompanion pad default make") end
        else
            local d=P.defaultInfo()
            say(d and ("Default profile from "..tostring(d.from)..(d.time and (", "..d.time) or "")) or "No default profile.")
            say("default make | default load | default fill")
        end
    elseif cmd=="debug" then P.debug()
    elseif cmd=="mode" and (arg=="target" or arg=="combat" or arg=="off") then
        P.profile().hostileMode=arg; P.apply(); say("Hostile set: "..arg)
    else
        local p=P.profile()
        local n=0
        for _,keys in pairs(p.sets) do for _,layers in pairs(keys) do for _ in pairs(layers) do n=n+1 end end end
        say(string.format("Controller bar: %s. %d binds, hostile set: %s.",P.applied and "on" or (P.blocked() or "off"),n,p.hostileMode))
        local m=P.triggerMods()
        if not (m.lt and m.rt) then say("LT / RT are not set as modifiers in the game's controller settings: LT and RT layers can't bind.") end
        say("pad import | on | off | default | mode target/combat/off")
    end
end
