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
-- and binds only the keys (plain, or with LT's emulated modifier) that have
-- something to do then, in combat too; the rest stay the game's. LB / RB
-- are never ours (the game's right-stick targeting): holding them is read
-- at the other buttons' press for the hold sets. A layer with nothing of
-- ours uses what the game's own bar button there holds now.
local _, C = ...
local P={}
C.pad=P

P.KEYS={A="PAD1",B="PAD2",X="PAD3",Y="PAD4",Up="PADDUP",Down="PADDDOWN",Left="PADDLEFT",Right="PADDRIGHT",
    LB="PADLSHOULDER",RB="PADRSHOULDER",L3="PADLSTICK",R3="PADRSTICK",SE="PADBACK",ST="PADFORWARD"}
P.ORDER={"Up","Down","Left","Right","A","B","X","Y","LB","RB","L3","R3","SE","ST"}
P.LAYERS={"bare","lt","rt","ltrt"}
P.HOLD={["lb|"]="holdlb",["rb|"]="holdrb",["lbrb|"]="lbrb"}

local function combat() return InCombatLockdown and InCombatLockdown() end
-- Debug output also goes to ThorCompanionAccountDB.log (written to the
-- SavedVariables file on /reload or logout), to share it as a file.
local logLines
local function say(t)
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cff7fd4f5ThorCompanion|r "..t) end
    if logLines and #logLines<2000 then logLines[#logLines+1]=t end
end
local function startLog(what)
    ThorCompanionAccountDB=ThorCompanionAccountDB or {}
    logLines={}
    ThorCompanionAccountDB.log=logLines
    local _,class=UnitClass("player")
    logLines[1]=what.." "..date("%Y-%m-%d %H:%M:%S").." "..tostring(UnitName("player")).." "..tostring(class)
end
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
-- Auto Run with a trigger, on a key that has it plain already: not needed
-- (the old default had both).
local function dropDoubleRun(p)
    for _,keys in pairs(p.sets or {}) do
        for _,layers in pairs(keys) do
            local plain=layers.bare
            if plain and plain.t=="bind" and plain.v=="TOGGLEAUTORUN" then
                for _,l in ipairs({"lt","rt","ltrt"}) do
                    local a=layers[l]
                    if a and a.t=="bind" and a.v==plain.v then layers[l]=nil end
                end
            end
        end
    end
end
local function account()
    ThorCompanionAccountDB=ThorCompanionAccountDB or {}
    local a=ThorCompanionAccountDB
    a.pad=a.pad or {chars={}}
    a.pad.chars=a.pad.chars or {}
    if not a.pad.runCleaned then
        a.pad.runCleaned=true
        for _,p in pairs(a.pad.chars) do dropDoubleRun(p) end
        if a.pad.default and a.pad.default.profile then dropDoubleRun(a.pad.default.profile) end
    end
    if not a.pad.shoulderChordCleaned then
        local default=a.pad.default and a.pad.default.profile
        if default and default.sets then default.sets.lbrb=nil end
        for _,profile in pairs(a.pad.chars) do
            if profile.sets then profile.sets.lbrb=nil end
        end
        a.pad.shoulderChordCleaned=true
    end
    return a.pad
end
function P.newProfile() return {version=1,sets={},hostileMode="target"} end
local function guid() return UnitGUID and UnitGUID("player") end

-- Keep character preferences separate from imported and shared bind sets.
function P.smartRangedEnabled()
    local manual=account().manualRanged
    return not (manual and manual[guid()])
end

function P.setSmartRangedEnabled(enabled)
    local id=guid()
    if not id then return end
    local a=account()
    a.manualRanged=a.manualRanged or {}
    a.manualRanged[id]=not enabled or nil
    P.apply()
end
-- This character's profile; a new character starts from the default.
function P.profile()
    local a=account()
    local id=guid()
    if not id then return P.newProfile() end
    local p=a.chars[id]
    if not p then
        p=a.default and copy(a.default.profile) or P.newProfile()
        p.fromDefault=a.default and a.default.from or nil
        p.defaultStamp=a.default and a.default.stamp or nil
        a.chars[id]=p
    end
    p.sets=p.sets or {}
    -- a default saved since this character was last here
    if a.default and a.default.stamp and p.defaultStamp~=a.default.stamp then
        p.defaultStamp=a.default.stamp
        local n=P.fillFrom(p,a.default.profile)
        if n>0 and DEFAULT_CHAT_FRAME then
            DEFAULT_CHAT_FRAME:AddMessage("|cff7fd4f5ThorCompanion|r "..n.." shared binds from "..tostring(a.default.from).." put on empty buttons.")
        end
    end
    p.name=UnitName and UnitName("player") or p.name
    local _,class=UnitClass and UnitClass("player")
    p.class=class or p.class
    return p
end
function P.isStick(key) return key=="L3" or key=="R3" end
local function autoRun(action)
    return action and (action.t=="bind" and action.v=="TOGGLEAUTORUN"
        or action.t=="macro" and type(action.v)=="string" and action.v:lower():match("^%s*/cr%s+autorun"))
end
function P.get(p,set,key,layer)
    local s=p.sets[set]
    local k=s and s[key]
    local action=k and k[layer]
    if P.isStick(key) and layer~="bare" and autoRun(action) then return end
    return action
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
-- A rogue's Stealth is a form here even where the game lists no form for
-- it ([stealth] then, after the real forms).
local extraForms={}
local function stealthExtra(out)
    local _,class=UnitClass("player")
    if class~="ROGUE" then return end
    for i,f in ipairs(out) do if f=="stealth" then extraForms[i]="stealth" return end end
    out[#out+1]="stealth"
    extraForms[#out]="stealth"
end
function P.forms()
    local out={}
    local n=GetNumShapeshiftForms and GetNumShapeshiftForms() or 0
    for i=1,n do
        local _,_,_,spell=GetShapeshiftFormInfo(i)
        local name=spell and (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spell) or (GetSpellInfo and GetSpellInfo(spell)))
        out[i]=formKey(name) or ("form"..i)
    end
    for k in pairs(extraForms) do extraForms[k]=nil end
    stealthExtra(out)
    return out
end
function P.formCond(i)
    return extraForms[i] or ("form:"..i)
end
function P.currentForm()
    local i=GetShapeshiftForm and GetShapeshiftForm() or 0
    local forms=P.forms()
    for n,cond in pairs(extraForms) do
        if cond=="stealth" and IsStealthed and IsStealthed() then return forms[n] end
    end
    if i>0 and forms[i] and not extraForms[i] then return forms[i] end
    for n,cond in pairs(extraForms) do
        if cond=="stealth" and IsStealthed and IsStealthed() then return forms[n] end
    end
    return "none"
end
-- spell -> the /cast macro for each form's own spell (in that form it
-- shifts back out).
function P.formSpells()
    local out={}
    local n=GetNumShapeshiftForms and GetNumShapeshiftForms() or 0
    for i=1,n do
        local _,_,_,spell=GetShapeshiftFormInfo(i)
        local name=spell and ((C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spell)) or (GetSpellInfo and GetSpellInfo(spell)))
        if name then out[spell]="/cancelform [form:"..i.."]\n/cast [noform:"..i.."] "..name end
    end
    return out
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
function P.combo(key,layer,mods,share)
    local list={}
    if layer=="lt" or layer=="ltrt" then if mods.lt then list[#list+1]=mods.lt elseif not share then return end end
    if layer=="rt" or layer=="ltrt" then if mods.rt then list[#list+1]=mods.rt elseif not share then return end end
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
-- pad-mod: a trigger held, from the emulated modifiers (trig-m) or the
-- controller (trig-p); Start / Select / sticks / LB / RB follow it.
local SETTRIG=[[
local held=(self:GetAttribute("trig-m") or self:GetAttribute("trig-p")) and "1" or "0"
if self:GetAttribute("pad-mod")~=held then
    self:SetAttribute("pad-mod",held)
    self:RunAttribute("resolve")
end
]]
local READ_SHOULDERS=[[
local pad=GetGamePadState and GetGamePadState()
local b=pad and pad.buttons
local li,ri=self:GetAttribute("lbidx"),self:GetAttribute("rbidx")
local lt,rt=self:GetAttribute("ltidx"),self:GetAttribute("rtidx")
local held=b and li and ri and b[li] and b[ri] and not ((lt and b[lt]) or (rt and b[rt])
    or IsShiftKeyDown() or IsControlKeyDown() or IsAltKeyDown())
local want=held and 1 or nil
if self:GetAttribute("pad-lbrb")~=want then
    self:SetAttribute("pad-lbrb",want)
    self:RunAttribute("resolve")
end
]]
local RESOLVE=[[
-- a game window with its own controller navigation is open (talents,
-- vendor, quest, popups...): every key is the game's while it's up
if self:GetAttribute("pad-ui")=="1" then
    self:ClearBindings()
    return
end
local st=self:GetAttribute("pad-state") or "N:none"
local form=self:GetAttribute("pad-form") or "none"
local list="order:"..st
local n=self:GetAttribute(list.."#") or 0
for i=1,(self:GetAttribute("count") or 0) do
    local b=self:GetFrameRef("b"..i)
    local need=newtable()
    local cmd=newtable()
    for li=1,4 do
        local layer=li==1 and "bare" or li==2 and "lt" or li==3 and "rt" or "ltrt"
        local kind,val
        for j=1,n do
            local set=self:GetAttribute(list..":"..j)
            kind=b:GetAttribute("k:"..set..":"..layer)
            if kind then
                val=b:GetAttribute("v:"..set..":"..layer)
                break
            end
        end
        if layer=="bare" and not kind and b:GetAttribute("smart-x-enabled") then kind="smart-x" end
        -- (blocked: the key is ours and does nothing. Start / Select, the
        -- sticks and LB / RB have no spell of the game's to block)
        if kind=="clear" and (b:GetAttribute("own") or b:GetAttribute("menukey")) then kind,val=nil,nil end
        b:SetAttribute("r:"..layer..":k",kind)
        b:SetAttribute("r:"..layer..":v",val)
        local c=b:GetAttribute("L:"..layer)
        if c then
            if kind=="bind" then
                if not cmd[c] then cmd[c]=val end
            elseif kind or b:GetAttribute("hold:"..layer)
                or (form~="none" and b:GetAttribute("bleed:"..form..":"..layer)) then
                need[c]=true
            end
        end
    end
    -- Start / Select: the game opens its Start menu for an unbound Start
    -- whatever the modifier, so their keys with nothing of ours are bound
    -- to the game's own input button (a binding: a /click of it does
    -- nothing).
    -- Start / Select, the sticks and LB / RB: the game acts on its plain
    -- key whatever the modifier, so while a trigger is held the plain key
    -- is ours too when any of the key's layers is; plain LB / RB are never
    -- ours without a trigger (the game's targeting).
    if b:GetAttribute("own") then
        -- (trigger held: LB / RB are ours only where LT / RT / both have an
        -- action of ours on them; otherwise the key is left to the game,
        -- which has its own LT+LB pet commands and so on)
        local mine=true
        if self:GetAttribute("pad-mod")=="1" then
            mine=(b:GetAttribute("r:lt:k") or b:GetAttribute("r:rt:k") or b:GetAttribute("r:ltrt:k")) and true or false
        end
        b:SetAttribute("ours",mine and 1 or nil)
        for c=1,(b:GetAttribute("combos") or 0) do if mine and not cmd[c] then need[c]=true end end
    elseif b:GetAttribute("menukey") then
        local nb=b:GetAttribute("nativebind")
        local plain=b:GetAttribute("L:bare")
        local run=b:GetAttribute("stickautorun") or (b:GetAttribute("stick") and b:GetAttribute("r:bare:v")=="TOGGLEAUTORUN")
        local any=false
        for c=1,(b:GetAttribute("combos") or 0) do if need[c] then any=true end end
        if plain then
            -- (RT isn't a modifier: its layer shares the plain key, so it only
            -- counts while a trigger is held)
            if self:GetAttribute("pad-mod")=="1" then
                if any then need[plain]=true end
            else
                local bk=b:GetAttribute("r:bare:k")
                need[plain]=((bk and bk~="bind") or b:GetAttribute("hold:bare")) and true or nil
            end
        end
        for c=1,(b:GetAttribute("combos") or 0) do
            if run and not cmd[c] and (c~=plain or self:GetAttribute("pad-mod")=="1") then need[c]=true end
            if not need[c] and not cmd[c] then cmd[c]=nb end
        end
        if run and plain and self:GetAttribute("pad-mod")=="1" then
            need[plain]=true
        end
    end
    if self:GetAttribute("pad-lbrb") and not b:GetAttribute("shoulder") then
        local plain=b:GetAttribute("L:bare")
        if plain then need[plain]=true end
    end
    -- A binding key of ours only while it has something to do in the
    -- current state; otherwise the game's own binding is left alone.
    for c=1,(b:GetAttribute("combos") or 0) do
        local combo=b:GetAttribute("combo"..c)
        if need[c] then
            self:SetBindingClick(true,combo,b:GetAttribute("bname"),"LeftButton")
        elseif cmd[c] then
            self:SetBinding(true,combo,cmd[c])
        else
            self:ClearBinding(combo)
        end
    end
end
]]
-- Every press of one of our buttons: the layer held (the game's trigger
-- state, or emulated Shift / Ctrl / Alt) and whether LB / RB is held (the
-- hold sets: LB / RB themselves stay the game's, so its right-stick
-- targeting keeps working), then that layer's action, else what the
-- game's own bar has on this key and layer.
local PRESS=[[
local own=self:GetAttribute("own")
if self:GetAttribute("shoulder") then owner:RunAttribute("read-shoulders") end
if not own and not down then
    -- the jump key (A): the game's button was pressed down with the key
    -- and is let go with it, so Jump is held (swim up, fly up)
    local up=self:GetAttribute("jumpup")
    if up then
        self:SetAttribute("jumpup",nil)
        self:SetAttribute("useOnKeyDown",false)
        self:SetAttribute("type","macro")
        self:SetAttribute("macrotext",up)
        return
    end
    return false
end
if not own then self:SetAttribute("useOnKeyDown",true) end
local lt,rt,lb,rb
local pad=GetGamePadState and GetGamePadState()
local held=pad and pad.buttons
if held then
    local li,ri=owner:GetAttribute("ltidx"),owner:GetAttribute("rtidx")
    local bi,ci=owner:GetAttribute("lbidx"),owner:GetAttribute("rbidx")
    lt=li and held[li] or false
    rt=ri and held[ri] or false
    lb=bi and held[bi] or false
    rb=ci and held[ci] or false
end
local lm,rm=owner:GetAttribute("ltmod"),owner:GetAttribute("rtmod")
if (lm=="SHIFT" and IsShiftKeyDown()) or (lm=="CTRL" and IsControlKeyDown()) or (lm=="ALT" and IsAltKeyDown()) then lt=true end
if (rm=="SHIFT" and IsShiftKeyDown()) or (rm=="CTRL" and IsControlKeyDown()) or (rm=="ALT" and IsAltKeyDown()) then rt=true end
local layer=(lt and rt) and "ltrt" or lt and "lt" or rt and "rt" or "bare"
local kind,val
-- (with LT / RT held, LB / RB are plain keys of that layer: no hold set)
local hold=layer=="bare" and ((lb and rb) and "lbrb" or lb and "holdlb" or rb and "holdrb") or nil
if hold and not own then
    kind=self:GetAttribute("k:"..hold..":"..layer)
    val=self:GetAttribute("v:"..hold..":"..layer)
    if hold=="lbrb" and (not kind or kind=="clear") then return false end
    if kind=="clear" then kind,val=nil,nil end
end
if not kind then
    kind=self:GetAttribute("r:"..layer..":k")
    val=self:GetAttribute("r:"..layer..":v")
end
owner:SetAttribute("lastpress",(self:GetAttribute("bname") or "?").." "..layer.." hold="..tostring(hold).." pad="..(pad and "yes" or "no").." kind="..tostring(kind).." down="..tostring(down))
if not own then
    if down then
        if lb then owner:SetAttribute("lb-used",1) end
        if rb then owner:SetAttribute("rb-used",1) end
    end
else
    -- Wait for release on plain LB / RB: only fire target/action if no
    -- chord button, LB+RB zoom, or right-stick targeting happened while held.
    local tk=self:GetAttribute("tapkey")
    local pfx=tk=="LB" and "lb-" or tk=="RB" and "rb-" or nil
    if pfx and layer=="bare" then
        local s2=pad and pad.sticks and pad.sticks[2]
        if down then
            owner:SetAttribute(pfx.."down",1)
            owner:SetAttribute(pfx.."used",(lb and rb) and 1 or nil)
            if lb and rb then owner:SetAttribute((tk=="LB" and "rb-" or "lb-").."used",1) end
            owner:SetAttribute(pfx.."sx",s2 and s2.x or 0)
            owner:SetAttribute(pfx.."sy",s2 and s2.y or 0)
            return false
        end
        local wasDown=owner:GetAttribute(pfx.."down")
        local usedChord=owner:GetAttribute(pfx.."used")
        owner:SetAttribute(pfx.."down",nil)
        owner:SetAttribute(pfx.."used",nil)
        if s2 and not usedChord then
            local dx=(s2.x or 0)-(owner:GetAttribute(pfx.."sx") or 0)
            local dy=(s2.y or 0)-(owner:GetAttribute(pfx.."sy") or 0)
            if dx*dx+dy*dy>.0025 then usedChord=1 end
        end
        if not wasDown or usedChord or kind=="clear" then return false end
        self:SetAttribute("useOnKeyDown",false)
        if kind=="spell" or kind=="item" or kind=="macro" then
            self:SetAttribute("type",kind)
            self:SetAttribute(kind=="macro" and "macrotext" or kind,val)
            return
        end
        self:SetAttribute("type","macro")
        self:SetAttribute("macrotext",tk=="LB" and "/targetfriend" or "/targetenemy")
        return
    end
    if pfx then owner:SetAttribute(pfx.."down",nil) end
    local acts=kind=="spell" or kind=="item" or kind=="macro"
    if acts then
        if not down then return false end
        self:SetAttribute("useOnKeyDown",true)
        self:SetAttribute("type",kind)
        self:SetAttribute(kind=="macro" and "macrotext" or kind,val)
        return
    end
    -- nothing of ours here: Start / Select press the game's own button
    -- down and up with the key (its Start menu); trigger+shoulder forwards
    -- to the game's input button.
    local ib=self:GetAttribute("inputbtn") or (layer~="bare" and self:GetAttribute("inputbtnmod")) or nil
    if ib then
        self:SetAttribute("useOnKeyDown",down and true or false)
        self:SetAttribute("type","macro")
        self:SetAttribute("macrotext","/click "..ib.." LeftButton "..(down and "1" or "0"))
        return
    end
    return false
end
if kind=="smart-x" then
    local fighting=SecureCmdOptionParse("[combat] 1; 0")=="1"
    local interact
    if fighting then
        interact=SecureCmdOptionParse(owner:GetAttribute("smart-x-soft-condition"))=="1"
    else
        interact=owner:GetAttribute("smart-x-interact")
    end
    local macro
    if interact then
        macro=self:GetAttribute("native:bare") or self:GetAttribute("native")
    elseif SecureCmdOptionParse(owner:GetAttribute("smart-x-target-condition"))=="1" then
        local shoot=self:GetAttribute("smart-x-shoot")
        if not shoot or (not fighting and owner:GetAttribute("smart-x-out-of-range")) then
            macro="/startattack [@target,harm,nodead]"
        elseif fighting then
            macro=self:GetAttribute("smart-x-combat")
        else
            macro=shoot
        end
    elseif SecureCmdOptionParse(owner:GetAttribute("smart-x-melee-condition"))=="1" then
        local softShoot=self:GetAttribute("smart-x-soft-shoot")
        if not softShoot or (not fighting and owner:GetAttribute("smart-x-soft-out-of-range")) then
            macro="/startattack [@softenemy,exists,harm,nodead]"
        elseif fighting then
            macro=self:GetAttribute("smart-x-soft-combat")
        else
            macro=softShoot
        end
    end
    if macro then
        self:SetAttribute("type","macro")
        self:SetAttribute("macrotext",macro)
        return
    end
end
if kind=="clear" then return false end
if kind=="spell" or kind=="item" or kind=="macro" then
    self:SetAttribute("type",kind)
    self:SetAttribute(kind=="macro" and "macrotext" or kind,val)
    return
end
local form=owner:GetAttribute("pad-form") or "none"
local slot=form~="none" and self:GetAttribute("bleed:"..form..":"..layer)
-- the game's own button for this key and layer: the action it holds now
-- (paged by the game for forms and stealth), or a press of the button
-- itself where it holds none (Jump, Interact...). Plain A / B / X / Y are
-- always pressed as the game's button.
local nb=self:GetFrameRef("nb:"..layer)
local plainFace=layer=="bare" and self:GetAttribute("face")
if not slot and not plainFace then slot=self:GetAttribute("gs:"..form..":"..layer) end
if not slot and nb and not plainFace then
    local a=tonumber(nb:GetAttribute("action"))
    if a and a>0 then slot=a end
end
if slot then
    self:SetAttribute("type","action")
    self:SetAttribute("action",slot)
    return
end
if layer~="bare" and (self:GetAttribute("stickautorun")
    or (self:GetAttribute("stick") and self:GetAttribute("r:bare:v")=="TOGGLEAUTORUN")) then return false end
if layer~="bare" and self:GetAttribute("shoulder") then return false end
if layer=="bare" and self:GetAttribute("menukey") and owner:GetAttribute("pad-mod")=="1" and held then
    owner:SetAttribute("trig-p",nil); owner:SetAttribute("trig-m",nil)
    owner:RunAttribute("settrig")
end
local nat=self:GetAttribute("native:"..layer) or self:GetAttribute("native")
local natDown=self:GetAttribute("jumpkey") and layer=="bare"
    and (self:GetAttribute("native:"..layer) and self:GetAttribute("nativedn:"..layer) or self:GetAttribute("nativedn"))
if natDown then
    -- down now, up on the release (above)
    self:SetAttribute("jumpup",self:GetAttribute("native:"..layer) and self:GetAttribute("nativeup:"..layer) or self:GetAttribute("nativeup"))
    self:SetAttribute("type","macro")
    self:SetAttribute("macrotext",natDown)
    return
end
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
    header:SetAttribute("read-shoulders",READ_SHOULDERS)
    header:SetAttribute("smart-x-soft-condition","[@softinteract,exists,dead][@softinteract,exists,noharm] 1; 0")
    header:SetAttribute("smart-x-target-condition","[@target,harm,nodead] 1; 0")
    header:SetAttribute("smart-x-melee-condition","[@softenemy,exists,harm,nodead] 1; 0")
    header:SetAttribute("_onstate-pad",[[self:SetAttribute("pad-state",newstate) self:RunAttribute("resolve")]])
    header:SetAttribute("_onstate-padform",[[self:SetAttribute("pad-form",newstate) self:RunAttribute("resolve")]])
    header:SetAttribute("settrig",SETTRIG)
    header:SetAttribute("_onstate-padmodkey",[[self:SetAttribute("trig-m",tostring(newstate)=="1" and 1 or nil) self:RunAttribute("settrig")]])
    return header
end
P.header=function() return header end

local function targetInMelee(unit)
    unit=unit or "target"
    local ok,r=pcall(function()
        if C_Spell and C_Spell.IsSpellInRange then
            local v=C_Spell.IsSpellInRange(6603,unit)
            if C.readable(v) and v~=nil then return v==true or v==1 end
        end
        if CheckInteractDistance then
            local v=CheckInteractDistance(unit,3)
            if C.readable(v) and v~=nil then return v==true or v==1 end
        end
    end)
    return ok and r==true
end

function P.smartXAction()
    local b=buttons.ThorPad_X
    if not (P.applied and b and b:GetAttribute("smart-x-enabled") and header:GetAttribute("pad-ui")~="1"
        and b:GetAttribute("r:bare:k")=="smart-x") then return end
    local interact
    if SecureCmdOptionParse("[combat] 1; 0")=="1" then
        interact=SecureCmdOptionParse(header:GetAttribute("smart-x-soft-condition"))=="1"
    else
        interact=header:GetAttribute("smart-x-interact")
    end
    if interact then return "interact" end
    local targetMatch=SecureCmdOptionParse(header:GetAttribute("smart-x-target-condition"))=="1"
    local softMatch=not targetMatch and SecureCmdOptionParse(header:GetAttribute("smart-x-melee-condition"))=="1"
    if targetMatch or softMatch then
        local unit=targetMatch and "target" or "softenemy"
        local id=P.applied.rangedSpell
        if id and (id==5019 or not (P.rangedOutOfRange(id,unit) and targetInMelee(unit))) then return "shoot",unit end
        return "melee",unit
    end
    return "idle"
end

-- The macro condition string for the state driver.
function P.driver(p)
    local forms=P.forms()
    local parts={}
    local friendly=p.sets.friendly~=nil
    local hostile=p.hostileMode=="target" and "harm,nodead" or p.hostileMode=="combat" and "combat" or nil
    for i,key in ipairs(forms) do
        local fc=P.formCond(i)
        if friendly then parts[#parts+1]="["..fc..",help]F:"..key end
        if hostile then parts[#parts+1]="["..fc..","..hostile.."]H:"..key end
        parts[#parts+1]="["..fc.."]N:"..key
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
    return at("PADLTRIGGER"),at("PADRTRIGGER"),at("PADLSHOULDER"),at("PADRSHOULDER")
end
-- The game's own action on a key, as a /click that presses it (down).
-- P.natives[key]: the game's own button there, for the Home display.
P.natives={}
-- The game's own handling of a controller key: its input button for the
-- key (InputFunctionBindingButton_PAD1 ...), which picks its own page and
-- layer, Jump / Interact, and LB / RB's right-stick targeting. Pressed
-- down, then up. (Its controller bar buttons as a last resort for faces.)
local FACEBUTTON={A=8,B=7,X=5,Y=6}
-- spells that a second press takes off (all ranks of Prowl and Stealth)
local TOGGLE={[5215]=1,[6783]=1,[9913]=1,[1784]=1,[1785]=1,[1786]=1,[1787]=1}
C.padToggle=TOGGLE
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
-- The game bar's slot on a key and layer in a form ("none": no form), as
-- learned; an empty form slot gives the caster's.
function P.gameSlot(key,layer,form)
    local _,class=UnitClass("player")
    local learned=account().slots and account().slots[class] or {}
    local i=P.keyIndex()[key]
    for _,f in ipairs({form,"none"}) do
        local s=i and learned[f] and learned[f][layer] and learned[f][layer][i]
        if s and HasAction(s) then return s end
    end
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
local RANGED_ATTACK={[2]=2480,[3]=7918,[18]=7919,[16]=2764,[19]=5019}
local RANGED_NAME={[75]="Auto Shot",[2480]="Shoot Bow",[7918]="Shoot Gun",
    [7919]="Shoot Crossbow",[2764]="Throw",[5019]="Shoot"}
local function spellKnown(id)
    return (IsPlayerSpell and IsPlayerSpell(id)) or (IsSpellKnown and IsSpellKnown(id))
end

local function equippedRangedAttack()
    local id=GetInventoryItemID("player",18)
    local info=GetItemInfoInstant or (C_Item and C_Item.GetItemInfoInstant)
    if not id or not info then return end
    local _,_,_,_,_,class,subclass=info(id)
    local attack=class==2 and RANGED_ATTACK[subclass]
    if not attack or attack==5019 then return attack or nil end
    if subclass~=16 and spellKnown(75) then return 75 end
    if spellKnown(attack) then return attack end
end

function P.rangedOutOfRange(id,unit)
    if not id or id==5019 then return false end
    local check=C_Spell and C_Spell.IsSpellInRange
    if not check then return false end
    local ok,inRange=pcall(check,id,unit or "target")
    return ok and C.readable(inRange) and (inRange==false or inRange==0)
end

local function canInteract(fn,unit)
    if not fn then return false end
    local ok,value=pcall(fn,unit)
    return ok and not (issecretvalue and issecretvalue(value)) and value==true
end

local function updateSmartX(h,rangedSpell)
    local picked=(
        ((canInteract(UnitExists,"softinteract") or canInteract(UnitIsGameObject,"softinteract"))
            and canInteract(UnitIsInInteractRange,"softinteract"))
        or canInteract(UnitHasLootInteraction,"target")
        or canInteract(UnitIsInteractable,"target")) or nil
    picked=picked or nil
    if h:GetAttribute("smart-x-interact")~=picked then h:SetAttribute("smart-x-interact",picked) end
    local outOfRange=(P.rangedOutOfRange(rangedSpell,"target") and targetInMelee("target")) or nil
    if h:GetAttribute("smart-x-out-of-range")~=outOfRange then h:SetAttribute("smart-x-out-of-range",outOfRange) end
    local softOutOfRange=(P.rangedOutOfRange(rangedSpell,"softenemy") and targetInMelee("softenemy")) or nil
    if h:GetAttribute("smart-x-soft-out-of-range")~=softOutOfRange then h:SetAttribute("smart-x-soft-out-of-range",softOutOfRange) end
end

function P.apply()
    if combat() then pending=true; return false,"waiting for the fight to end" end
    pending=false
    local h=ensureHeader()
    UnregisterStateDriver(h,"pad")
    ClearOverrideBindings(h)
    if not P.enabled() then return false,P.blocked() end
    local p=P.profile()
    local rangedSpell=P.smartRangedEnabled() and equippedRangedAttack() or nil
    local shoot=rangedSpell and ((C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(rangedSpell))
        or (GetSpellInfo and GetSpellInfo(rangedSpell)) or RANGED_NAME[rangedSpell])
    local rangedMacro=shoot and ("/cast [@target,harm,nodead] "..((rangedSpell==5019 or rangedSpell==75) and "!" or "")..shoot)
    updateSmartX(h,rangedSpell)
    local mods=P.triggerMods()
    local li,ri=P.triggerIndex()
    h:SetAttribute("ltidx",li); h:SetAttribute("rtidx",ri)
    h:SetAttribute("ltmod",mods.lt); h:SetAttribute("rtmod",mods.rt)
    local _,_,lbi,rbi=P.triggerIndex()
    h:SetAttribute("lbidx",lbi); h:SetAttribute("rbidx",rbi)
    local driver,forms=P.driver(p)
    local bleed=P.bleedSlots(forms)
    local formSpell=P.formSpells()
    local formList={"none"}
    for _,f in ipairs(forms) do formList[#formList+1]=f end
    local bars=P.gameButtons()
    local idx=P.keyIndex()
    local count=0
    for _,key in ipairs(P.ORDER) do
        -- LB / RB stay the game's (its right-stick targeting): their hold
        -- sets are read at the other buttons' press.
        -- LB / RB: only their trigger layers are ours; plain LB / RB stay
        -- the game's (its right-stick targeting)
        local shoulder=key=="LB" or key=="RB"
        local stick=P.isStick(key)
        local nativeRun=false
        if stick and GetBindingAction then
            for _,layer in ipairs(P.LAYERS) do
                local combo=P.combo(key,layer,mods,true)
                if GetBindingAction(combo,true)=="TOGGLEAUTORUN" then nativeRun=true; break end
            end
        end
        local smartKey=key=="X"
        local used=true
        for _,keys in pairs(bleed) do if keys[key] then used=true end end
        for name in pairs(p.sets) do
            for _,layer in ipairs(P.LAYERS) do
                if P.get(p,name,key,layer) then used=true end
            end
        end
        if used then
            local b=button(key)
            count=count+1
            h:SetFrameRef("b"..count,b)
            -- binding keys: the plain key, and a modifier key for the trigger
            -- layers where LT / RT are emulated modifiers; each layer is on one
            local combos,of={},{}
            for _,layer in ipairs(P.LAYERS) do
                local c=P.combo(key,layer,{lt=mods.lt,rt=mods.rt},true)
                local at
                for n,x in ipairs(combos) do if x==c then at=n end end
                if not at then combos[#combos+1]=c; at=#combos end
                b:SetAttribute("L:"..layer,at)
            end
            for n,c in ipairs(combos) do b:SetAttribute("combo"..n,c) end
            b:SetAttribute("combos",#combos)
            b:SetAttribute("face",(key=="A" or key=="B" or key=="X" or key=="Y") or nil)
            b:SetAttribute("stick",stick or nil)
            b:SetAttribute("stickautorun",nativeRun or nil)
            b:SetAttribute("menukey",(key=="L3" or key=="R3" or key=="ST" or key=="SE") or nil)
            b:SetAttribute("shoulder",shoulder or nil)
            -- Start / Select / LB / RB are ours on every key (LB / RB: a tap
            -- runs the plain bind, a hold is for the hold sets and the
            -- right-stick targeting below; Start / Select with nothing of
            -- ours press the game's own button with the key)
            local ownKey=shoulder or nil
            b:SetAttribute("own",ownKey)
            b:SetAttribute("tapkey",shoulder and key or nil)
            b:SetAttribute("inputbtn",(key=="ST" or key=="SE") and inputButton(P.KEYS[key]) or nil)
            -- LB / RB with LT / RT held and nothing of ours there: the
            -- game's own button (LT+LB: its pet command shortcut...)
            b:SetAttribute("inputbtnmod",shoulder and inputButton(P.KEYS[key]) or nil)
            -- the game's own binding for the key (none: it handles the key itself)
            local own=GetBindingAction and GetBindingAction(P.KEYS[key],false)
            if nativeRun and GetBindingAction(P.KEYS[key],true)=="TOGGLEAUTORUN" then own="TOGGLEAUTORUN" end
            if own and own:match("^CLICK ThorPad_") then own=nil end
            -- (Start / Select alone: unbound, the game opens its own menu)
            if key=="ST" or key=="SE" then own=nil end
            b:SetAttribute("nativebind",(own and own~="") and own or nil)
            -- the key that jumps (and swims up when held): A, or whatever
            -- key the game binds Jump to
            b:SetAttribute("jumpkey",(key=="A" or own=="JUMP") or nil)
            -- the game's own button per layer, and a press of it
            local gi=idx[key]
            local nat,natFrame=nativeClick(P.KEYS[key],key)
            b:SetAttribute("native",nat)
            b:SetAttribute("smart-x-enabled",smartKey or nil)
            b:SetAttribute("smart-x-shoot",smartKey and rangedMacro or nil)
            b:SetAttribute("smart-x-soft-shoot",smartKey and rangedMacro and rangedMacro:gsub("@target","@softenemy,exists") or nil)
            -- Range cannot be used to select secure actions during combat.
            -- Start melee and let the client accept the ranged cast when in range.
            local combatMacro=rangedMacro and (rangedSpell==5019 and rangedMacro
                or "/startattack [@target,harm,nodead]\n"..rangedMacro)
            b:SetAttribute("smart-x-combat",smartKey and combatMacro or nil)
            b:SetAttribute("smart-x-soft-combat",smartKey and combatMacro and combatMacro:gsub("@target","@softenemy,exists") or nil)
            -- (the press split in two, for the jump key's hold)
            local nb=natFrame and P.natives[key] and nat:match("^/click (%S+ %S+) 1")
            b:SetAttribute("nativedn",nb and ("/click "..nb.." 1") or nil)
            b:SetAttribute("nativeup",nb and ("/click "..nb.." 0") or nil)
            for _,layer in ipairs(P.LAYERS) do
                local gb=gi and bars[layer] and bars[layer][gi]
                if gb then
                    SecureHandlerSetFrameRef(b,"nb:"..layer,gb)
                    local name=gb:GetName()
                    b:SetAttribute("native:"..layer,name and ("/click "..name.." LeftButton 1\n/click "..name.." LeftButton 0") or nil)
                    b:SetAttribute("nativedn:"..layer,name and ("/click "..name.." LeftButton 1") or nil)
                    b:SetAttribute("nativeup:"..layer,name and ("/click "..name.." LeftButton 0") or nil)
                else
                    b:SetAttribute("native:"..layer,nil)
                    b:SetAttribute("nativedn:"..layer,nil)
                    b:SetAttribute("nativeup:"..layer,nil)
                end
                local holdAny=false
                for _,set in ipairs({"holdlb","holdrb","lbrb"}) do
                    local a=P.get(p,set,key,layer)
                    if a and a.t~="clear" then holdAny=true end
                end
                b:SetAttribute("hold:"..layer,holdAny or nil)
            end
            for name in pairs(p.sets) do
                for _,layer in ipairs(P.LAYERS) do
                    local a=P.get(p,name,key,layer)
                    if a and a.t=="macro" and type(a.v)=="string" and a.v:match("^/click InputFunctionBindingButton_[%u]+%s*$") then a=nil end
                    local t,v=a and a.t,a and a.t~="clear" and (a.t=="item" and ("item:"..a.v) or a.v) or nil
                    if stick and layer=="bare" and autoRun(a) then t,v="bind","TOGGLEAUTORUN" end
                    -- Smart attack: rebuilt from what you know now
                    if a and a.t=="macro" and (a.smart or a.name=="Smart attack") and C.smartAttack then v=C.smartAttack().v end
                    -- a form's own spell is cast as /cast (and /cancelform
                    -- in that form), so it shifts in and out like the bar
                    if t=="spell" and formSpell[tonumber(v) or v] then
                        t,v="macro",formSpell[tonumber(v) or v]
                    elseif t=="spell" and TOGGLE[tonumber(v) or 0] then
                        -- Prowl / Stealth: a second press takes it off, as
                        -- on the game's bar
                        local nm=(C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(tonumber(v)))
                            or (GetSpellInfo and GetSpellInfo(tonumber(v)))
                        if nm then t,v="macro","#showtooltip "..nm.."\n/cancelaura [stealth] "..nm.."\n/cast [nostealth] "..nm end
                    elseif t=="spell" and not a.pin then
                        -- cast by name (the highest rank you know): an ID from
                        -- another version or rank of the spell (Feral
                        -- Charge...) is otherwise not cast. A rank picked in
                        -- the Binds tab (pin) is cast by its own ID.
                        local nm=(C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(tonumber(v) or 0))
                            or (GetSpellInfo and GetSpellInfo(tonumber(v) or 0))
                        if nm and nm~="" then v=nm end
                    end
                    if smartKey and layer=="bare" and name~="holdlb" and name~="holdrb" and name~="lbrb"
                        and ((t=="spell" and (rangedSpell and (tonumber(a.v)==rangedSpell or v==shoot)))
                            or (t=="macro" and (a.smart or a.name=="Smart attack" or a.name==shoot))) then
                        t,v="smart-x",nil
                    end
                    b:SetAttribute("k:"..name..":"..layer,t)
                    b:SetAttribute("v:"..name..":"..layer,v)
                end
            end
            local _,class=UnitClass("player")
            local learned=account().slots and account().slots[class] or {}
            for _,form in ipairs(formList) do
                for _,layer in ipairs(P.LAYERS) do
                    local slot=bleed[form] and bleed[form][key] and bleed[form][key][layer] or nil
                    b:SetAttribute("bleed:"..form..":"..layer,slot)
                    -- the slot the game's bar has on this key, layer and form
                    local own=gi and learned[form] and learned[form][layer] and learned[form][layer][gi]
                    b:SetAttribute("gs:"..form..":"..layer,own and HasAction(own) and own or nil)
                end
            end
            -- acts on the press (the release is let through and ignored)
            b:RegisterForClicks("AnyDown","AnyUp")
            b:SetAttribute("useOnKeyDown",true)
            if not wrapped[b] then
                wrapped[b]=true
                SecureHandlerWrapScript(b,"OnClick",h,PRESS)
            end
        end
    end
    h:SetAttribute("count",count)
    for _,cond in ipairs({"F","H","N"}) do
        for _,f in ipairs(formList) do
            local base="order:"..cond..":"..f
            local list=P.order(cond,f)
            h:SetAttribute(base.."#",#list)
            for j,set in ipairs(list) do h:SetAttribute(base..":"..j,set) end
        end
    end
    RegisterStateDriver(h,"pad",driver)
    -- the form alone, for bleed-through at the press
    local fparts={}
    for i,f in ipairs(forms) do fparts[#fparts+1]="["..P.formCond(i).."]"..f end
    fparts[#fparts+1]="none"
    RegisterStateDriver(h,"padform",table.concat(fparts,";"))
    h:SetAttribute("pad-mod","0")
    RegisterStateDriver(h,"padmodkey","[mod:shift][mod:ctrl][mod:alt] 1; 0")
    h:Execute([[self:RunAttribute("resolve")]])
    P.applied={count=count,mods=mods,forms=forms,rangedSpell=rangedSpell,lt=li,rt=ri,lb=lbi,rb=rbi}
    if C.refresh then C.refresh() end
    return true
end
local CAM_SPEED_CVARS={"GamePadCameraYawSpeed","GamePadCameraPitchSpeed","cameraYawMoveSpeed","cameraPitchMoveSpeed"}
local CAM_LOCK_VALS={"0","0.001","0.01","0.05","0.1"}
local savedCamCvars={}
local zoomCamLocked=false
local function setZoomCamLock(on)
    on=not not on
    if on==zoomCamLocked then return end
    local get=C_CVar and C_CVar.GetCVar or GetCVar
    local set=C_CVar and C_CVar.SetCVar or SetCVar
    if not (get and set) then zoomCamLocked=on return end
    if on then
        for _,k in ipairs(CAM_SPEED_CVARS) do
            local ok,v=pcall(get,k)
            local n0=ok and tonumber(v)
            if n0 and n0>0 then
                for _,tryVal in ipairs(CAM_LOCK_VALS) do
                    pcall(set,k,tryVal)
                    local ok2,v2=pcall(get,k)
                    local n2=ok2 and tonumber(v2)
                    if n2 and n2<n0 then
                        savedCamCvars[k]=v
                        break
                    end
                end
            end
        end
    else
        for k,v in pairs(savedCamCvars) do
            pcall(set,k,v)
            savedCamCvars[k]=nil
        end
    end
    zoomCamLocked=on
end
function P.disable()
    setZoomCamLock(false)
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
    if text:find("ControllerForeverBestFood",1,true) and C.radar then return C.radar.action("bestfood") end
    if text:find("ControllerForeverBestWater",1,true) and C.radar then return C.radar.action("bestdrink") end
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
    for store,set in pairs({holdLb="holdlb",holdRb="holdrb"}) do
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
    local chars=S.__chars or (P.cfChars and next(P.cfChars) and P.cfChars)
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
        a.default={profile=P.withoutClass(p),from=tostring(def.from or "ControllerForever"),time=date and date("%Y-%m-%d %H:%M") or nil,stamp=a.default and a.default.stamp or nil}
    end
    local seen,dropped={},{}
    for _,n in ipairs(report) do if not seen[n] then seen[n]=true; dropped[#dropped+1]=n end end
    return true,done,dropped
end

---------------------------------------------------------------------------
-- The default profile: every bind another class can use too
---------------------------------------------------------------------------
-- A class spell, or a macro that casts one, is this character's own. Smart
-- attack is built anew for each character, so it carries over.
function P.shared(a)
    if a.t=="spell" then return false end
    if a.t~="macro" or a.smart or a.name=="Smart attack" then return true end
    for line in tostring(a.v or ""):lower():gmatch("[^\n]+") do
        local cmd,rest=line:match("^%s*/(%S+)%s*(.*)$")
        if cmd=="cast" or cmd=="castsequence" or cmd=="castrandom" or cmd=="cancelaura" or cmd=="cancelform" then return false end
        -- (/use of an item ID or an equipment slot is fine, a name may be a spell)
        if cmd=="use" and not rest:gsub("%b[]",""):match("^%s*item:%d") and not rest:gsub("%b[]",""):match("^%s*%d") then return false end
    end
    return true
end
function P.withoutClass(p)
    local o=P.newProfile()
    o.hostileMode=p.hostileMode
    for set,keys in pairs(p.sets) do
        -- form sets are the class's own
        if not set:match("^form:") and not set:match("^hostile:") then
            for key,layers in pairs(keys) do
                for layer,a in pairs(layers) do
                    if P.shared(a) then P.put(o,set,key,layer,copy(a)) end
                end
            end
        end
    end
    dropDoubleRun(o)
    return o
end
local function count(p)
    local n=0
    for _,keys in pairs(p.sets) do for _,layers in pairs(keys) do for _ in pairs(layers) do n=n+1 end end end
    return n
end
-- Saves this character's shared binds. Characters you already have get
-- them once, at their next login (P.profile), new ones start from them.
function P.makeDefault()
    local p=P.profile()
    local a=account()
    local o=P.withoutClass(p)
    local stamp=((a.default and a.default.stamp) or 0)+1
    a.default={profile=o,from=p.name or "?",class=p.class,time=date and date("%Y-%m-%d %H:%M") or nil,stamp=stamp}
    p.defaultStamp=stamp
    return count(o)
end
-- Only empty places are filled, and nothing the set already has elsewhere.
function P.fillFrom(p,default)
    local n=0
    for set,keys in pairs(default.sets) do
        local has={}
        for _,layers in pairs(p.sets[set] or {}) do
            for _,a in pairs(layers) do if a.v then has[a.t..":"..tostring(a.v)]=true end end
        end
        for key,layers in pairs(keys) do
            for layer,act in pairs(layers) do
                if not P.get(p,set,key,layer) and not (act.v and has[act.t..":"..tostring(act.v)]) then
                    P.put(p,set,key,layer,copy(act)); n=n+1
                end
            end
        end
    end
    return n
end
-- replace: this character's binds become the default's (its class spells
-- go); fill: only empty places are filled from the default.
function P.loadDefault(mode)
    local a=account()
    if not a.default then return false end
    local p=P.profile()
    p.defaultStamp=a.default.stamp
    if mode=="replace" then
        p.sets=copy(a.default.profile.sets)
        p.hostileMode=a.default.profile.hostileMode
        return true,count(p)
    end
    return true,P.fillFrom(p,a.default.profile)
end
function P.defaultInfo() return account().default end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local ev=CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:RegisterEvent("UPDATE_SHAPESHIFT_FORMS")
ev:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
ev:RegisterEvent("ACTIONBAR_SLOT_CHANGED")
ev:RegisterEvent("CVAR_UPDATE")
ev:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
ev:RegisterEvent("SPELLS_CHANGED")
ev:RegisterEvent("PLAYER_LOGOUT")
-- The game's own LT / RT buttons going down and up, watched by the header's
-- secure code (in combat too): a trigger down points Start / Select, the
-- sticks and LB / RB at our buttons straight away, before the next key
-- arrives; both up hands them back. The game makes these buttons a while
-- after login, so this is tried until both are there.
-- A trigger the game treats as Shift / Ctrl / Alt never clicks its own
-- button: it is followed through that modifier (the padmodkey driver).
-- The other is read from the controller itself whenever its button is
-- clicked (down or up), so a missed release can't leave it marked held.
local TRIGWATCH=[[
local pad=GetGamePadState and GetGamePadState()
local b=pad and pad.buttons
local li,ri=owner:GetAttribute("ltidx"),owner:GetAttribute("rtidx")
local held=b and ((li and b[li]) or (ri and b[ri]))
if not b then
    local n=self:GetName() or ""
    held=down
end
owner:SetAttribute("trig-p",held and 1 or nil)
owner:RunAttribute("settrig")
owner:RunAttribute("read-shoulders")
]]
local watched={}
function P.watchTriggers()
    local h=P.header()
    if not h or combat() then return false end
    local all=true
    for _,k in ipairs({"PADLTRIGGER","PADRTRIGGER","PADLSHOULDER","PADRSHOULDER"}) do
        local f=_G["InputFunctionBindingButton_"..k]
        if f and not watched[k] then
            local shoulder=k=="PADLSHOULDER" or k=="PADRSHOULDER"
            local snippet=shoulder and [[owner:RunAttribute("read-shoulders")]] or TRIGWATCH
            local ok=pcall(SecureHandlerWrapScript,f,"OnClick",h,snippet)
            watched[k]=ok and "wrapped" or "failed"
        end
        if not f then all=false end
    end
    return all
end
-- The game puts its own bindings back on some keys now and then (LB / RB
-- went back to its InputFunctionBindingButton): whenever bindings change,
-- and twice a second, ours are put back where they've been taken.
local function reclaim()
    if not P.applied or combat() then return end
    local h=P.header()
    if not h or h:GetAttribute("pad-ui")=="1" then return end
    for _,key in ipairs({"LB","RB"}) do
        local b=_G["ThorPad_"..key]
        if b and b:GetAttribute("own") and b:GetAttribute("ours") then
            local want="CLICK ThorPad_"..key..":LeftButton"
            local now=GetBindingAction and GetBindingAction(P.KEYS[key],true)
            if now~=want then h:Execute([[self:RunAttribute("resolve")]]); return end
        end
    end
end
P.reclaim=reclaim
-- The game's windows that the gamepad UI navigates with the D-pad and
-- A / B / X / Y: while one is open our binds stand aside (checked out of
-- combat; a window opened in combat waits for its end).
local UIWINDOWS={"GamepadRadial","SocialUIFrame","MerchantFrame","GossipFrame","QuestFrame","TaxiFrame","FlightMapFrame","ClassTrainerFrame",
    "PlayerTalentFrame","ClassTalentFrame","TalentFrame","PlayerSpellsFrame","SpellBookFrame",
    "CharacterFrame","FriendsFrame","GuildFrame","CommunitiesFrame","PVEFrame","LootFrame",
    "GameMenuFrame","SettingsPanel","BankFrame","MailFrame","OpenMailFrame","AuctionHouseFrame",
    "TradeFrame","ProfessionsFrame","TradeSkillFrame","CraftFrame","QuestLogFrame","WorldMapFrame",
    "ItemTextFrame","PetStableFrame","TabardFrame","GuildRegistrarFrame","PetitionFrame",
    "StaticPopup1","StaticPopup2","StaticPopup3","StaticPopup4","ContainerFrameCombinedBags",
    "ContainerFrame1","ContainerFrame2","ContainerFrame3","ContainerFrame4","ContainerFrame5",
    "MacroFrame","AddonList","KeyBindingFrame","LFGListFrame","DressUpFrame","InspectFrame"}
local function windowNames()
    local extra=account().windows
    if type(extra)~="table" or not next(extra) then return UIWINDOWS end
    local all={}
    for _,n in ipairs(UIWINDOWS) do all[#all+1]=n end
    for n in pairs(extra) do all[#all+1]=n end
    return all
end
-- The game's own answer, from its controller input stack
-- (GamepadSharedUtility.InputBindingManager): while only its "core" set is
-- up the player has the controller; a window, the Start wheel or a popup
-- pushes a set of its own. Sets the game can leave behind after a window
-- has gone (its window-focus and cursor sets) don't count by themselves.
local function bindingManager()
    local shared=rawget(_G,"GamepadSharedUtility")
    local m=type(shared)=="table" and shared.InputBindingManager
    return type(m)=="table" and m or nil
end
local LEFTBEHIND={"^FrameControlsManager","^SmartNavigation"}
local function setName(set)
    local n=type(set)=="table" and (set.name or (set.GetName and set:GetName())) or nil
    return type(n)=="string" and n or "?"
end
local function stackWindow()
    local m=bindingManager()
    if not (m and type(m.IsOnlyCoreBindingSetActive)=="function") then return nil end
    local ok,onlyCore=pcall(m.IsOnlyCoreBindingSetActive,m)
    if not ok or onlyCore then return nil end
    local stack=rawget(m,"bindingSetStack")
    if type(stack)~="table" then return "binding stack" end
    -- (the window-focus and cursor sets are real while the game's cursor
    -- is on screen: SmartNavigation shown, as with the Friends window)
    local nav=rawget(_G,"SmartNavigation")
    local navOn=false
    if type(nav)=="table" and nav.IsVisible then
        local ok,v=pcall(function() return nav:IsVisible() and (nav:GetAlpha() or 0)>0 end)
        navOn=ok and v or false
    end
    for _,set in ipairs(stack) do
        if type(set)=="table" and not rawget(set,"treatBindsAsCore") then
            local name=setName(set)
            local behind=false
            for _,pat in ipairs(LEFTBEHIND) do if name:find(pat) then behind=true end end
            if not behind or navOn then return name end
        end
    end
end
P.bindingSets=function()
    local m=bindingManager()
    local stack=m and rawget(m,"bindingSetStack")
    local out={}
    if type(stack)=="table" then
        for _,set in ipairs(stack) do out[#out+1]=setName(set)..(type(set)=="table" and rawget(set,"treatBindsAsCore") and "(core)" or "") end
    end
    local okC,onlyCore=false,nil
    if m and type(m.IsOnlyCoreBindingSetActive)=="function" then okC,onlyCore=pcall(m.IsOnlyCoreBindingSetActive,m) end
    return "onlyCore="..tostring(okC and onlyCore).." stack: "..table.concat(out,", ")
end
local function gameWindowOpen()
    local byStack=stackWindow()
    if byStack then return byStack end
    for _,name in ipairs(windowNames()) do
        local f=_G[name]
        if type(f)=="table" and f.IsShown then
            -- (visible and not see-through: the Start wheel's frame may stay
            -- shown at alpha 0 while closed)
            local ok,shown=pcall(function() return f:IsVisible() and (f:GetAlpha() or 0)>0 end)
            if ok and shown then
                -- (the docked world map on our second screen isn't a window)
                if not (name=="WorldMapFrame" and C.nativeWorldMapActive and C.nativeWorldMapActive()) then return name end
            end
        end
    end
end
P.gameWindowOpen=gameWindowOpen
local uiWatch=CreateFrame("Frame")
local uiWait=0
uiWatch:SetScript("OnUpdate",function(_,dt)
    uiWait=uiWait-dt
    if uiWait>0 then return end
    uiWait=.15
    if not P.applied or combat() then return end
    local h=P.header()
    if not h then return end
    local want=gameWindowOpen() and "1" or "0"
    if (h:GetAttribute("pad-ui") or "0")~=want then
        h:SetAttribute("pad-ui",want)
        h:Execute([[self:RunAttribute("resolve")]])
    end
end)
local rec=CreateFrame("Frame")
rec:RegisterEvent("UPDATE_BINDINGS")
local recWait=0
rec:SetScript("OnEvent",function() if C_Timer then C_Timer.After(.05,reclaim) end end)
rec:SetScript("OnUpdate",function(_,dt) recWait=recWait-dt; if recWait<=0 then recWait=.5; reclaim() end end)
-- LB / RB held (no trigger) and the right stick pushed: the game's own
-- target picking, begun here (LB friendly, RB hostile) since LB / RB are
-- our buttons; ended when the button comes up, marked as used so the
-- game doesn't also take it as a tap.
local swing=CreateFrame("Frame")
local swingWhich,swingActive,swingBX,swingBY
local zoomCapture=CreateFrame("Frame",nil,UIParent)
zoomCapture:Hide()
if zoomCapture.EnableGamePadStick then
    zoomCapture:EnableGamePadStick(true)
    zoomCapture:SetScript("OnGamePadStick",function(_,stick)
        return stick~="Camera" and stick~="Right"
    end)
end
swing:SetScript("OnUpdate",function(_,dt)
    local A=P.applied
    local api=C_GamePad
    if not (A and api and api.GetDeviceMappedState and api.GetActiveDeviceID) then setZoomCamLock(false); zoomCapture:Hide(); return end
    local ok,st=pcall(api.GetDeviceMappedState,api.GetActiveDeviceID())
    local b=ok and st and st.buttons
    if not b then setZoomCamLock(false); zoomCapture:Hide(); return end
    local lb=A.lb and b[A.lb]
    local rb=A.rb and b[A.rb]
    local trig=(A.lt and b[A.lt]) or (A.rt and b[A.rt]) or IsShiftKeyDown() or IsControlKeyDown() or IsAltKeyDown()
    local which=(not trig) and ((lb and not rb) and 1 or (rb and not lb) and 0) or nil
    local stick=st.sticks and st.sticks[2]
    local sx,sy=stick and stick.x or 0,stick and stick.y or 0
    local h=P.header()
    local chord=lb and rb and not trig
    local state=chord and 1 or nil
    if h and not combat() and h:GetAttribute("pad-lbrb")~=state then
        h:SetAttribute("pad-lbrb",state)
        h:Execute([[self:RunAttribute("resolve")]])
    end
    local uiOpen=h and h:GetAttribute("pad-ui")=="1"
    local zoom=chord and not uiOpen and math.abs(sy)>.25
    local move=st.sticks and st.sticks[1]
    local walking=move and ((move.x or 0)^2+(move.y or 0)^2)>.04
    -- While running, zoomCapture must stay hidden so Left stick keeps walking;
    -- lock camera stick speed CVars for the whole LB+RB chord so the stick
    -- ramp below the zoom threshold cannot tilt the camera a few degrees.
    setZoomCamLock(chord and not uiOpen)
    zoomCapture:SetShown(zoom and not walking and zoomCapture.EnableGamePadStick~=nil or false)
    if zoom then
        local cameraZoom=sy>0 and CameraZoomIn or CameraZoomOut
        if cameraZoom then cameraZoom((math.abs(sy)-.2)*12*math.min(dt,.05)) end
    end
    local logic=_G.GamepadTargetLogic
    if which~=swingWhich then
        if swingActive~=nil and type(logic)=="table" then
            pcall(function() logic.wasModifierUsed=true end)
            pcall(logic.EndTargeting,logic)
        end
        swingActive=nil
        swingWhich=which
        swingBX,swingBY=sx,sy
    end
    if which~=nil and swingActive==nil and type(logic)=="table" then
        local dx,dy=sx-(swingBX or 0),sy-(swingBY or 0)
        if dx*dx+dy*dy>.0025 then
            if pcall(logic.BeginTargeting,logic,which) then
                swingActive=which
                if h and not combat() then h:SetAttribute(which==1 and "lb-used" or "rb-used",1) end
            end
        end
    end
end)
-- LT / RT held: Start and Select become ours on every key (the game opens
-- its Start menu for Start whenever its plain key is the game's). Read
-- from the controller each frame; changed out of combat only.
local trig=CreateFrame("Frame")
local trigHeld=false
local tries=0
local smartPoll=0
trig:SetScript("OnUpdate",function(_,dt)
    if not P.applied or not C.padHeldLayer or combat() then return end
    if tries<120 and not (watched.PADLTRIGGER and watched.PADRTRIGGER and watched.PADLSHOULDER and watched.PADRSHOULDER) then
        tries=tries+dt
        P.watchTriggers()
    end
    local layer=C.padHeldLayer(P.applied)
    local held=layer~="bare"
    local h=P.header()
    smartPoll=smartPoll-dt
    if h and smartPoll<=0 then
        smartPoll=.05
        updateSmartX(h,P.applied.rangedSpell)
    end
    local want=held and "1" or "0"
    if h and h:GetAttribute("pad-mod")~=want then
        trigHeld=held
        h:SetAttribute("trig-p",held and 1 or nil)
        h:SetAttribute("trig-m",nil)
        h:Execute([[self:RunAttribute("settrig")]])
    end
end)
ev:SetScript("OnEvent",function(_,event,arg)
    if event=="ADDON_LOADED" then
        -- ControllerForever's saved binds right after they load: all
        -- characters are still there (it narrows them to this one later)
        local S=_G.ControllerForeverSlotsDB
        if type(S)=="table" and type(S.__chars)=="table" then P.cfChars=S.__chars end
        return
    end
    if event=="SPELLS_CHANGED" then
        if P.applied then P.apply() end
        return
    end
    if event=="PLAYER_EQUIPMENT_CHANGED" then
        if arg==18 then P.apply() end
        return
    end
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
    elseif event=="PLAYER_LOGOUT" then setZoomCamLock(false)
    elseif event=="CVAR_UPDATE" and type(arg)=="string" and arg:match("^GamePadEmulate") then P.apply() end
end)

-- /thorcompanion pad debug: what this client binds and reports, then 20 s
-- of controller presses (which button, what the pad state shows, what our
-- secure press code read).
local watch
function P.debug()
    startLog("debug")
    local cvar=C_CVar and C_CVar.GetCVar or GetCVar
    say("Emulate Shift="..tostring(cvar("GamePadEmulateShift")).." Ctrl="..tostring(cvar("GamePadEmulateCtrl")).." Alt="..tostring(cvar("GamePadEmulateAlt")))
    local li,ri=P.triggerIndex()
    say("Trigger index LT="..tostring(li).." RT="..tostring(ri).."  GetGamePadState="..tostring(GetGamePadState~=nil))
    for _,k in ipairs({"PAD1","PAD2","PAD3","PAD4","PADDUP","PADDDOWN","PADDLEFT","PADDRIGHT","PADLTRIGGER","PADRTRIGGER","PADLSHOULDER","PADRSHOULDER","PADRSTICK","PADFORWARD","SHIFT-PADFORWARD","SHIFT-PAD1","SHIFT-PAD2"}) do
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
    local fl={}
    for i,f in ipairs(P.forms()) do fl[#fl+1]=i.."="..f.."["..P.formCond(i).."]" end
    say("forms: "..(#fl>0 and table.concat(fl,", ") or "none").."  shapeshift="..tostring(GetShapeshiftForm and GetShapeshiftForm()).." stealthed="..tostring(IsStealthed and IsStealthed())
        .."  state="..tostring(P.header() and P.header():GetAttribute("pad-state")).." form="..tostring(P.header() and P.header():GetAttribute("pad-form")))
    local pf=P.profile()
    local ra,rset=P.resolve(pf,"A","rt",P.condition(pf),P.currentForm())
    local sets={}
    for k in pairs(pf.sets or {}) do sets[#sets+1]=k end
    say("RT+A resolves to "..tostring(ra and (ra.name or ra.v)).." from "..tostring(rset).."  sets: "..table.concat(sets,",").."  ThorPad_A r:rt="..tostring(_G.ThorPad_A and _G.ThorPad_A:GetAttribute("r:rt:k")).."/"..tostring(_G.ThorPad_A and _G.ThorPad_A:GetAttribute("r:rt:v")))
    local rb=bars.rt and bars.rt[P.keyIndex().A]
    if rb then say("RT+A game button: field="..tostring(rb.action).." attr="..tostring(rb.GetAttribute and rb:GetAttribute("action"))) end
    local _,class=UnitClass("player")
    local learned={}
    for f in pairs(account().slots and account().slots[class] or {}) do learned[#learned+1]=f end
    say("trigger watch: LT="..tostring(watched.PADLTRIGGER).." RT="..tostring(watched.PADRTRIGGER).." pad-mod="..tostring(P.header() and P.header():GetAttribute("pad-mod")))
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
    C_Timer.After(20,function() watch:SetScript("OnUpdate",nil); say("Debug done. Saved to the log: /reload, then send WTF/Account/<account>/SavedVariables/ThorCompanion.lua"); logLines=nil end)
end

-- /thorcompanion pad ...
-- The game's own LB / RB targeting art: every texture of a Gamepad... frame
-- whose picture looks like a target / crosshair / reticle / shoulder.
function P.dumpTargets()
    local seen,n={},0
    local words={"target","crosshair","reticle","shoulder","bumper","friend","enemy"}
    local function look(f,path,depth)
        if n>150 or not f or seen[f] then return end
        seen[f]=true
        local ok,regions=pcall(function() return {f:GetRegions()} end)
        for _,r in ipairs(ok and regions or {}) do
            if r.IsObjectType and r:IsObjectType("Texture") then
                local atlas=r.GetAtlas and r:GetAtlas() or ""
                local tex=tostring(r:GetTexture() or "")
                local hay=(atlas..tex..(r.GetParentKey and (r:GetParentKey() or "") or "")):lower()
                for _,w in ipairs(words) do
                    if hay:find(w,1,true) then
                        n=n+1
                        say(path.." "..tostring(r.GetParentKey and r:GetParentKey() or "?").." shown="..tostring(r:IsVisible()).." atlas="..atlas.." tex="..tex)
                        break
                    end
                end
            end
        end
        if depth<4 then
            local okc,kids=pcall(function() return {f:GetChildren()} end)
            for _,c in ipairs(okc and kids or {}) do
                look(c,path.."/"..tostring(c:GetName() or c.GetParentKey and c:GetParentKey() or "?"),depth+1)
            end
        end
    end
    for name,f in pairs(_G) do
        if type(name)=="string" and name:match("^Gamepad") and type(f)=="table" and f.GetRegions and not name:match("ActionButton%d+$") then
            look(f,name,0)
        end
    end
    say(n.." found")
end
-- What the game's own face buttons draw (to check the Home mirror).
function P.dumpIcons(only)
    local bars=P.gameButtons()
    for _,k in ipairs({"A","B","X","Y"}) do
      if not only or only==k then
        local b=bars.bare and bars.bare[P.keyIndex()[k]]
        say(k..": "..tostring(b and b:GetName()))
        local function look(f,ind,depth)
            for _,r in ipairs({f:GetRegions()}) do
                if r.IsObjectType and r:IsObjectType("Texture") then
                    say(ind..tostring(r:GetDebugName() or "?"):gsub("^.*%.","").." shown="..tostring(r:IsShown()).." layer="..tostring((r:GetDrawLayer()))
                        .." atlas="..tostring(r.GetAtlas and r:GetAtlas()).." tex="..tostring(r:GetTexture()))
                end
            end
            if depth<2 then for _,c in ipairs({f:GetChildren()}) do look(c,ind.."  ",depth+1) end end
        end
        if b then pcall(look,b,"  ",0) end
        local m=C.padMirror and C.padMirror(b)
        say("  -> shown on Home: "..tostring(m and (m.atlas or m.file)))
      end
    end
end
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
        if arg=="make" then P.makeDefault(); say("This character's binds (without class spells) are now the default for all characters.")
        elseif arg=="load" or arg=="fill" then
            if P.loadDefault(arg=="load" and "replace" or "fill") then P.apply(); say(arg=="load" and "Binds replaced with the default." or "Empty places filled from the default.")
            else say("No default profile yet: /thorcompanion pad default make") end
        else
            local d=P.defaultInfo()
            say(d and ("Default profile from "..tostring(d.from)..(d.time and (", "..d.time) or "")) or "No default profile.")
            say("default make | default load | default fill")
        end
    elseif cmd=="icons" and arg=="targets" then startLog("targets"); P.dumpTargets(); say("Saved to the log: /reload, then send the file")
    elseif cmd=="icons" then startLog("icons"); P.dumpIcons(arg~="" and arg:upper() or nil); say("Saved to the log: /reload, then send WTF/Account/<account>/SavedVariables/ThorCompanion.lua")
    elseif cmd=="keys" then
        -- what each of these keys is bound to right now, and the trigger
        -- state, printed whenever it changes for 15 s (into the log)
        startLog("keys")
        local list={"PADLSHOULDER","SHIFT-PADLSHOULDER","PADRSHOULDER","SHIFT-PADRSHOULDER","PADFORWARD","SHIFT-PADFORWARD","PADBACK"}
        local last
        local f=CreateFrame("Frame")
        local t=0
        -- who switches the game's bar to its targeting bars, and who starts
        -- its target picking (read-only hooks, once)
        local unit=_G.GamepadMainActionBarFrame and _G.GamepadMainActionBarFrame.PageUnit
        local logic=_G.GamepadTargetLogic
        if not P.barHooked then
            P.barHooked=true
            local function where()
                local st=debugstack and debugstack(3,8,0) or ""
                return (st:gsub("Interface/AddOns/",""):gsub("\n"," < "):sub(1,400))
            end
            if unit and unit.SetActiveActionBar then
                hooksecurefunc(unit,"SetActiveActionBar",function(_,bar)
                    if logLines then say(string.format("%.1f BAR -> %s  by %s",t,tostring(bar and bar.GetName and bar:GetName() or bar),where())) end
                end)
            end
            if type(logic)=="table" then
                for _,m in ipairs({"BeginTargeting","EndTargeting"}) do
                    if logic[m] then hooksecurefunc(logic,m,function(_,a)
                        if logLines then say(string.format("%.1f %s(%s)  by %s",t,m,tostring(a),where())) end
                    end) end
                end
            end
        end
        say("Hold LT, RT, LB, RB and press Start for 15 s...")
        f:SetScript("OnUpdate",function(_,dt)
            t=t+dt
            local h=P.header()
            local parts={}
            for _,k in ipairs(list) do parts[#parts+1]=k.."="..tostring(GetBindingAction(k,true)):gsub("InputFunctionBindingButton_","IFB_") end
            local line=table.concat(parts,"  ").."  | pad-mod="..tostring(h and h:GetAttribute("pad-mod")).." trig-m="..tostring(h and h:GetAttribute("trig-m"))
                .." trig-p="..tostring(h and h:GetAttribute("trig-p")).." shift="..tostring(IsShiftKeyDown()).." | last: "..tostring(h and h:GetAttribute("lastpress"))
            if line~=last then last=line; say(string.format("%.1f ",t)..line) end
            if t>15 then f:SetScript("OnUpdate",nil); say("Done. /reload, then send the file"); logLines=nil end
        end)
    elseif cmd=="swim" then
        -- 30 s: A's state and bindings each time they change (swim, hold A)
        startLog("swim")
        local f=CreateFrame("Frame")
        local t,last=0,nil
        say("Get in the water and hold A for 30 s...")
        f:SetScript("OnUpdate",function(_,dt)
            t=t+dt
            local h=P.header()
            local b=_G.ThorPad_A
            local parts={"swimming="..tostring(IsSwimming and IsSwimming()),
                "jumpup="..tostring(b and b:GetAttribute("jumpup")),
                "pad-mod="..tostring(h and h:GetAttribute("pad-mod")),
                "pad-ui="..tostring(h and h:GetAttribute("pad-ui"))}
            if b then
                parts[#parts+1]="jumpkey="..tostring(b:GetAttribute("jumpkey")).." dn="..tostring(b:GetAttribute("nativedn:bare") or b:GetAttribute("nativedn")).." r:bare:k="..tostring(b:GetAttribute("r:bare:k"))
                    .." L:bare="..tostring(b:GetAttribute("L:bare")).." nativebind="..tostring(b:GetAttribute("nativebind"))
                for c=1,(b:GetAttribute("combos") or 0) do
                    local combo=b:GetAttribute("combo"..c)
                    parts[#parts+1]=tostring(combo).."="..tostring(GetBindingAction(combo,true)).."/"..tostring(GetBindingAction(combo,false))
                end
            else parts[#parts+1]="no ThorPad_A" end
            parts[#parts+1]="PAD1 down="..tostring(IsKeyDown and IsKeyDown("PAD1"))
            local line=table.concat(parts,"  ")
            if line~=last then last=line; say(string.format("%.1f ",t)..line) end
            if t>30 then f:SetScript("OnUpdate",nil); say("Done. /reload, then tell me"); logLines=nil end
        end)
    elseif cmd=="windows" then
        -- in 3 s: every shown frame straight under the game's UI with a
        -- name (open the window that our binds get in the way of first)
        startLog("windows")
        say("Open the window now (Start wheel...): listing in 3 s")
        C_Timer.After(3,function()
            local out={}
            for _,f in ipairs({UIParent:GetChildren()}) do
                local ok,name=pcall(f.GetName,f)
                if ok and name and f:IsVisible() and (f:GetAlpha() or 0)>0 then out[#out+1]=name end
            end
            -- (and the windows we look for, wherever they're parented)
            for _,n in ipairs(windowNames()) do
                local f=_G[n]
                if type(f)=="table" and f.IsVisible then
                    local ok,v,a=pcall(function() return f:IsVisible(),f:GetAlpha() end)
                    if ok and v then out[#out+1]="["..n.." alpha "..tostring(a).."]" end
                end
            end
            table.sort(out)
            if logLines then
                logLines[#logLines+1]="shown: "..table.concat(out,", ")
                logLines[#logLines+1]="input stack: "..P.bindingSets()
                logLines[#logLines+1]="stand aside for: "..tostring((P.gameWindowOpen()))
                local h=P.header()
                local keys={}
                for _,k in ipairs({"PAD1","PAD2","PADDUP","PADDDOWN","PADLSHOULDER","PADRSHOULDER"}) do
                    keys[#keys+1]=k.."="..tostring(GetBindingAction(k,true))
                end
                logLines[#logLines+1]="pad-ui="..tostring(h and h:GetAttribute("pad-ui")).." applied="..tostring(P.applied~=nil).." combat="..tostring(combat()).." | "..table.concat(keys,"  ")
            end
            say(#out.." shown frames saved to the log: /reload, then send the file")
        end)
    elseif cmd=="window" then
        -- /thorcompanion pad window <FrameName>: our binds stand aside
        -- while it's shown too (again to remove it)
        local name=(rest or ""):match("^%s*%S+%s+(%S+)")
        if not name then
            local list={}
            for n in pairs(account().windows or {}) do list[#list+1]=n end
            say("Extra windows: "..(#list>0 and table.concat(list,", ") or "none").."   (/thorcompanion pad window <FrameName>)")
            return
        end
        local a=account()
        a.windows=a.windows or {}
        if a.windows[name] then a.windows[name]=nil; say(name.." removed") else a.windows[name]=true; say(name.." added: binds stand aside while it's shown") end
    elseif cmd=="apis" then
        -- every global function (and C_ namespace function) whose name has
        -- the word: /thorcompanion pad apis skill (added to the log)
        if not logLines then startLog("apis") end
        local word=(arg or ""):lower()
        local found={}
        for name,v in pairs(_G) do
            if type(name)=="string" then
                if type(v)=="function" and name:lower():find(word,1,true) then found[#found+1]=name
                elseif type(v)=="table" and name:match("^C_") then
                    for k,f in pairs(v) do
                        if type(f)=="function" and (name..k):lower():find(word,1,true) then found[#found+1]=name.."."..k end
                    end
                end
            end
        end
        table.sort(found)
        say(#found.." matching '"..word.."': "..table.concat(found,", "))
        say("Saved to the log: /reload, then send the file")
    elseif cmd=="debug" then P.debug()
    elseif cmd=="rtctrl" and (arg=="on" or arg=="off") then
        -- RT as the game's emulated Ctrl: RT + key is then a key of its
        -- own, so RT + LB / RB can be ours in combat too
        if combat() then say("Not in combat.") return end
        local set=C_CVar and C_CVar.SetCVar or SetCVar
        set("GamePadEmulateCtrl",arg=="on" and "PADRTRIGGER" or "none")
        say("RT as Ctrl: "..arg..".")
    elseif cmd=="set" then
        -- /thorcompanion pad set <set> <key> <layer> <rez|dispel|quest|clear|none>
        local set,key,layer,what=arg:match("^(%S+)%s+(%S+)%s+(%S+)%s+(%S+)$")
        local keys={}
        for k in pairs(P.KEYS) do keys[k:lower()]=k end
        key=key and keys[key]
        local layers={bare=1,lt=1,rt=1,ltrt=1}
        if not (set and key and layer and layers[layer] and what) then
            say("Usage: /thorcompanion pad set <set> <key> <layer> <what>")
            say("  set: base, friendly, hostile, holdlb, holdrb, lbrb, form:<form>   key: A B X Y Up Down Left Right LB RB L3 R3 SE ST")
            say("  layer: bare lt rt ltrt   what: rez, dispel, quest, bestfood, bestdrink, clear (nothing, not even the game's), none (remove)")
            return
        end
        if combat() then say("Not in combat.") return end
        local p=P.profile()
        local a
        if what=="clear" then a={t="clear"}
        elseif what~="none" then
            a=C.radar and C.radar.action(what)
            if not a then say("Unknown action: "..what) return end
        end
        P.put(p,set,key,layer,a)
        P.apply()
        say(string.format("%s %s %s: %s",set,key,layer,a and (a.name or a.t) or "removed"))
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
