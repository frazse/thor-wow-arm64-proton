-- More of the game's windows on the second screen, each opening by itself
-- with the game's own window and going back to your page when it closes:
--   Mail:      the inbox, a letter's money and items, Take, Take all.
--   Trade:     both sides, the money, Accept / Cancel (items go in from
--              the Bags page: its action button puts them in the trade).
--   Spellbook: your spells by tab; "Put on a button" sends one to the
--              Binds editor.
--   Talents:   the trees as grids, points left, tap to learn.
local _,C=...
local function txt(v,f) return C.text(v,f) end
local function num(v) return C.number(v) end
local function call(fn,...)
    if type(fn)~="function" then return end
    local r={pcall(fn,...)}
    if r[1] then return unpack(r,2,table.maxn(r)) end
end
local money=C.money or function(c) return tostring(c) end
local function combat() return InCombatLockdown and InCombatLockdown() end

-- open a page with a game window, back to where you were when it closes
local back={}
local function follow(page,openEvent,closeEvent,onOpen)
    local ev=CreateFrame("Frame")
    pcall(ev.RegisterEvent,ev,openEvent)
    pcall(ev.RegisterEvent,ev,closeEvent)
    ev:SetScript("OnEvent",function(_,event)
        if event==openEvent then
            local cur=C.currentPage and C.currentPage()
            if cur~=page then back[page]=cur end
            if onOpen then pcall(onOpen) end
            C.openLater(page)
        else
            C.cancelOpen(page)
            local cur=C.currentPage and C.currentPage()
            if cur==page and back[page] and C.selectPage then C.selectPage(back[page],true) end
            back[page]=nil
        end
    end)
end
local closingBooks,pendingBooks={},{}
local function closeBookWindow(root)
    if combat() or not (C.redirectBooks and C.redirectBooks()) or not root:IsShown() then return end
    closingBooks[root]=true
    if HideUIPanel then pcall(HideUIPanel,root) end
    if root:IsShown() then pcall(root.Hide,root) end
    closingBooks[root]=nil
end
local function followFrame(page,names,onOpen)
    local hooked={}
    local function hook()
        for _,n in ipairs(names) do
            local rootName=n:match("^[^.]+")
            local root=_G[rootName]
            local f=root
            for part in n:sub(#rootName+1):gmatch("[^%.]+") do f=type(f)=="table" and f[part] or nil end
            if f and not hooked[f] and f.HookScript then
                hooked[f]=true
                f:HookScript("OnShow",function()
                    pendingBooks[root]=page
                    local redirectNow=not combat() and C.redirectBooks and C.redirectBooks()
                    if redirectNow and C.setBookRedirect then C.setBookRedirect(root,true) end
                    local cur=C.currentPage and C.currentPage()
                    if cur~=page then back[page]=cur end
                    if onOpen then pcall(onOpen) end
                    if C.selectPage then C.selectPage(page,true) end
                    C_Timer.After(0,function()
                        if pendingBooks[root]~=page then return end
                        if combat() then
                            if C.setBookRedirect then C.setBookRedirect(root,false) end
                            return
                        end
                        pendingBooks[root]=nil
                        if C.currentPage and C.currentPage()==page then closeBookWindow(root) end
                        if C.setBookRedirect then C.setBookRedirect(root,false) end
                    end)
                end)
                f:HookScript("OnHide",function()
                    if closingBooks[root] then return end
                    if C.setBookRedirect then C.setBookRedirect(root,false) end
                    if pendingBooks[root]==page then pendingBooks[root]=nil end
                    local cur=C.currentPage and C.currentPage()
                    if cur==page and back[page] and C.selectPage then C.selectPage(back[page],true) end
                    back[page]=nil
                end)
            end
        end
    end
    local ev=CreateFrame("Frame")
    ev:RegisterEvent("ADDON_LOADED"); ev:RegisterEvent("PLAYER_LOGIN"); ev:RegisterEvent("PLAYER_REGEN_ENABLED")
    ev:SetScript("OnEvent",function(_,event)
        if event~="PLAYER_REGEN_ENABLED" then hook(); return end
        for root,requested in pairs(pendingBooks) do
            if requested==page then
                pendingBooks[root]=nil
                if C.currentPage and C.currentPage()==page then closeBookWindow(root) end
                if C.setBookRedirect then C.setBookRedirect(root,false) end
            end
        end
    end)
    hook()
end
local function redraw(...)
    local ev=CreateFrame("Frame")
    for _,e in ipairs({...}) do pcall(ev.RegisterEvent,ev,e) end
    ev:SetScript("OnEvent",function() if C.refresh then C.refresh() end end)
end

---------------------------------------------------------------------------
-- Mail
---------------------------------------------------------------------------
local function letter(i)
    local _,_,sender,subject,cash,cod,days,items,wasRead=call(GetInboxHeaderInfo,i)
    return {sender=txt(sender,"?"),subject=txt(subject),money=num(cash) or 0,cod=num(cod) or 0,days=num(days),items=num(items) or 0,read=wasRead}
end
local function mailRead()
    local out={}
    for i=1,(num(call(GetInboxNumItems)) or 0) do
        local m=letter(i)
        local icon=call(GetInboxHeaderInfo,i)
        local bits={}
        if m.money>0 then bits[#bits+1]=money(m.money) end
        if m.items>0 then bits[#bits+1]=m.items.." item"..(m.items>1 and "s" or "") end
        if m.cod>0 then bits[#bits+1]="|cffff5050COD "..money(m.cod).."|r" end
        if m.days then bits[#bits+1]=(m.days<1 and "|cffff5050" or "")..math.floor(m.days).."d left"..(m.days<1 and "|r" or "") end
        out[#out+1]={key="l"..i,index=i,name=m.sender..": "..m.subject,icon=icon,sub=table.concat(bits," · "),dim=m.read,
            info=m.sender.."\n"..m.subject.."\n\n"..table.concat(bits,"\n"),letter=m}
    end
    return out
end
local function takeLetter(i)
    local m=letter(i)
    if m.cod>0 then return "Pay the COD in the game's mailbox." end
    if m.money>0 then call(TakeInboxMoney,i) end
    if m.items>0 then
        if AutoLootMailItem then call(AutoLootMailItem,i)
        else for a=1,(ATTACHMENTS_MAX_RECEIVE or 12) do call(TakeInboxItem,i,a) end end
    end
    return nil
end
local takingAll,mailSession
local function followMail(mail)
    local events=CreateFrame("Frame")
    events:RegisterEvent("MAIL_SHOW")
    events:RegisterEvent("MAIL_CLOSED")
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    local previous,closing,checkAt
    local function close()
        mailSession=nil
        takingAll=nil
        events:SetScript("OnUpdate",nil)
        closing=not C.closeTemporaryPage("mail",previous)
        if not closing then previous=nil end
    end
    local function check(_,dt)
        checkAt=checkAt-dt
        if checkAt>0 then return end
        checkAt=.2
        local native=_G.MailFrame
        if native and not native:IsShown() then close() end
    end
    events:SetScript("OnEvent",function(_,event)
        if event=="MAIL_SHOW" then
            if mailSession then return end
            local page=C.currentPage and C.currentPage()
            if page~="mail" then previous=page end
            closing=false
            mailSession={}
            checkAt=.3
            mail.offset,mail.sel=0,nil
            C.openLater("mail")
            events:SetScript("OnUpdate",check)
        elseif event=="MAIL_CLOSED" or closing then
            close()
        end
    end)
end
local function takeAll(page)
    if takingAll or not mailSession then return end
    local session=mailSession
    takingAll=true
    local function step()
        if mailSession~=session then return end
        local n=num(call(GetInboxNumItems)) or 0
        for i=n,1,-1 do
            local m=letter(i)
            if m.cod==0 and (m.money>0 or m.items>0) then
                takeLetter(i)
                C_Timer.After(.4,step)
                return
            end
        end
        takingAll=nil
        page.msg="Took everything (letters with COD left)."
        if C.refresh then C.refresh() end
    end
    step()
end
if C.listPage then
    local mail
    mail=C.listPage({
        top={{label="Take all",w=110,fn=function(p) takeAll(p); p.msg="Taking..." end}},
        read=mailRead,
        empty="Your inbox is empty",
        actions={
            {label="Take",show=function(e) return e.letter and (e.letter.money>0 or e.letter.items>0) end,
                fn=function(e) return takeLetter(e.index) or "Taken." end},
            {label="Read",fn=function(e) call(GetInboxText,e.index); return nil end},
        },
        status=function() return "Your gold: "..money(GetMoney and GetMoney() or 0) end,
    })
    C.register("mail","Mail",mail,true)
    followMail(mail)
    redraw("MAIL_INBOX_UPDATE","UPDATE_PENDING_MAIL")
end

---------------------------------------------------------------------------
-- Trade
---------------------------------------------------------------------------
local trade={}
function trade:build(frame)
    self.sides={}
    local half=(576+C.pageExtra()-8)/2
    for s,who in ipairs({"You","Them"}) do
        local x=(s-1)*(half+8)
        local head=C.label(frame,14,{.85,.71,.35}); head:SetPoint("TOPLEFT",x+2,-2); head:SetJustifyH("LEFT")
        local cash=C.label(frame,12,{.92,.95,.98}); cash:SetPoint("TOPLEFT",x+2,-20); cash:SetJustifyH("LEFT")
        local rows={}
        for i=1,7 do
            local r=CreateFrame("Frame",nil,frame)
            r:SetSize(half,34); r:SetPoint("TOPLEFT",x,-40-(i-1)*38)
            r.bg=C.fill(r,.08,.11,.14)
            r.icon=r:CreateTexture(nil,"ARTWORK"); r.icon:SetSize(30,30); r.icon:SetPoint("LEFT",2,0); r.icon:SetTexCoord(.08,.92,.08,.92)
            r.name=C.label(r,12,{.92,.95,.98}); r.name:SetPoint("LEFT",38,0); r.name:SetWidth(half-44); r.name:SetJustifyH("LEFT")
            if r.name.SetWordWrap then r.name:SetWordWrap(false) end
            rows[i]=r
        end
        self.sides[s]={head=head,cash=cash,rows=rows,who=who}
    end
    local function act(label,x,fn,r,g,b)
        local btn,bg,l=C.button(frame,label,140,32,fn)
        btn:SetPoint("BOTTOMLEFT",x,0); l:SetFont(STANDARD_TEXT_FONT,13,"")
        if r then bg:SetColorTexture(r,g,b,1) end
        return btn,bg,l
    end
    self.accept,self.acceptBg,self.acceptLabel=act("Accept",0,function() call(AcceptTrade); C.refresh() end,.12,.29,.21)
    act("Cancel",146,function() call(CancelTrade) end,.23,.12,.13)
    act("Your bags",292,function() if C.selectPage then C.selectPage("bags",true) end end)
    self.status=C.label(frame,12,{.75,.8,.84}); self.status:SetPoint("BOTTOMLEFT",440,10); self.status:SetWidth(136+C.pageExtra()); self.status:SetJustifyH("LEFT")
end
function trade:refresh()
    local readers={
        {info=GetTradePlayerItemInfo,cash=GetPlayerTradeMoney,name="You",accepted=self.youAccepted},
        {info=GetTradeTargetItemInfo,cash=GetTargetTradeMoney,name=txt(UnitName("NPC"),"Them"),accepted=self.theyAccepted},
    }
    for s,side in ipairs(self.sides) do
        local rd=readers[s]
        side.head:SetText(rd.name..(rd.accepted and "  |cff4de07a(accepted)|r" or ""))
        side.cash:SetText(money(num(call(rd.cash)) or 0))
        for i,r in ipairs(side.rows) do
            local name,icon,count=call(rd.info,i)
            if name then
                r.icon:SetTexture(icon); r.name:SetText(txt(name)..((num(count) or 1)>1 and (" x"..count) or ""))
                r.name:SetTextColor(.92,.95,.98)
            else
                r.icon:SetTexture(nil)
                r.name:SetText(i==7 and "|cff7f8a94(will not be traded)|r" or "|cff7f8a94empty|r")
            end
        end
    end
    self.status:SetText("Items go in from Bags: tap one, then its action button.")
end
C.register("trade","Trade",trade,true)
follow("trade","TRADE_SHOW","TRADE_CLOSED",function() trade.youAccepted=nil; trade.theyAccepted=nil end)
do
    local ev=CreateFrame("Frame")
    for _,e in ipairs({"TRADE_PLAYER_ITEM_CHANGED","TRADE_TARGET_ITEM_CHANGED","TRADE_MONEY_CHANGED","TRADE_ACCEPT_UPDATE"}) do pcall(ev.RegisterEvent,ev,e) end
    ev:SetScript("OnEvent",function(_,event,a,b)
        if event=="TRADE_ACCEPT_UPDATE" then trade.youAccepted=(a==1); trade.theyAccepted=(b==1) end
        if C.refresh then C.refresh() end
    end)
end

---------------------------------------------------------------------------
-- Spellbook
---------------------------------------------------------------------------
if C.listPage then
    local book
    local function groups()
        local seen,out={},{}
        for _,a in ipairs(C.bindsSpells and C.bindsSpells() or {}) do
            local g=a.group or "Spells"
            if not seen[g] then seen[g]=true; out[#out+1]={g,g} end
        end
        return out
    end
    book=C.listPage({
        modes={},
        dynamicModes=groups,
        read=function(mode)
            local list={}
            for _,a in ipairs(C.bindsSpells and C.bindsSpells() or {}) do
                if not mode or (a.group or "Spells")==mode then list[#list+1]=a end
            end
            local out={}
            -- by spellbook tab, then name
            table.sort(list,function(a,b)
                if (a.group or "")~=(b.group or "") then return (a.group or "")<(b.group or "") end
                return a.name<b.name
            end)
            for _,a in ipairs(list) do
                local ranks=a.ranks and #a.ranks or 1
                local rank=a.ranks and a.ranks[ranks] and a.ranks[ranks].sub or ""
                out[#out+1]={key="s"..a.v,name=a.name,icon=a.icon,sub=rank~="" and rank or (a.group or ""),
                    info=(rank~="" and rank..(ranks>1 and " (you know "..ranks..")" or "") or "")..(rank~="" and "  ·  " or "")..(a.group or ""),
                    tip=function(t) t:SetSpellByID(a.v) end,spell=a}
            end
            return out
        end,
        empty="No spells",
        actions={
            {label="Cast",secure="ThorCompanionBookCast",
                set=function(b,e) b:SetAttribute("type","spell"); b:SetAttribute("spell",e.spell.v) end},
            {label="Put on a button",fn=function(e)
                if C.bindSpell then C.bindSpell({t="spell",v=e.spell.v,name=e.spell.name}) end
                return nil
            end},
        },
        status=function() return "Tap a spell, then Cast it or put it on a button." end,
    })
    C.register("spellbook","Spellbook",book,true)
    -- (the newer client has talents and spellbook in one window: its
    -- spellbook part opens this page, its talents part the Talents page)
    followFrame("spellbook",{"SpellBookFrame","PlayerSpellsFrame.SpellBookFrame"},function() book.offset=0 end)
end

---------------------------------------------------------------------------
-- Talents: a tree at a time, 4 columns by its tiers
---------------------------------------------------------------------------
local talents={tab=1}
-- Point order checked against WoW Forever 1.60.1: https://foreverbase.org/en/classes/priest-leveling/
local priestRoute={
    {"Wand Specialization",2,"Use a wand to finish enemies and save mana."},
    {"Spirit Tap",5,"Kills on experience-granting enemies help recover mana between pulls."},
    {"Improved Shadow Word: Pain",2,"Keep your main damage-over-time spell active longer."},
    {"Shadow Reach",2,"Start fights farther away and leave more time to cast."},
    {"Shadow Focus",1,"Reduce Shadow spell misses while opening the next tier."},
    {"Mind Flay",1,"Gain a channeled attack that slows enemies."},
    {"Improved Mind Flay",2,"Strengthen your Mind Flay channel."},
    {"Shadow Focus",3,"Make Shadow spells land more reliably."},
    {"Vampiric Embrace",1,"Recover health as you deal Shadow damage."},
    {"Shadow Weaving",3,"Build up Shadow damage on longer fights."},
    {"Shadow Focus",4,"Put another point into Shadow spell hit."},
    {"Silence",1,"Stop enemy spellcasts."},
    {"Devouring Contagion",2,"Improve your damage-over-time setup."},
    {"Shadow Focus",5,"Finish investing in Shadow spell hit."},
    {"Improved Mind Blast",1,"Make Mind Blast available sooner."},
    {"Early Demise",2,"Improve your finishing damage."},
    {"Darkness",3,"Increase Shadow damage on the way to Shadowform."},
    {"Shadowform",1,"Improve Shadow efficiency and reduce physical damage taken."},
    {"Darkness",5,"Finish the Shadow damage bonus."},
    {"Twilight Focus",3,"Reduce cast pushback while leveling solo."},
    {"Twin Disciplines",5,"Strengthen your instant spells."},
    {"Mental Strength",3,"Build a larger mana pool."},
    {"Meditation",3,"Keep more mana regeneration while casting."},
    {"Inner Focus",1,"Save mana on a cast when it matters."},
    {"Mental Strength",4,"Add another point to your mana pool."},
}
-- Leveling point orders from https://foreverbase.org/en/classes/
local talentGuides={
    PRIEST={id="shadow",title="Shadow leveling",route=priestRoute},
    WARRIOR={id="protection",title="Protection leveling",route={
        {"Shield Specialization",5},
        {"Improved Revenge",3},
        {"Improved Thunder Clap",2},
        {"Master of Defense",2},
        {"Last Stand",1},
        {"Improved Thunder Clap",3},
        {"Improved Bloodrage",1},
        {"Vanguard",1},
        {"Improved Bloodrage",2},
        {"Anticipation",3},
        {"Concussion Blow",1},
        {"Focused Rage",3},
        {"Anticipation",4},
        {"Bastion",5},
        {"Shield Slam",1},
        {"Cruelty",5},
        {"Unbridled Wrath",5},
        {"Enrage",5},
        {"Deflection",5},
    }},
    PALADIN={id="retribution",title="Retribution leveling",route={
        {"Benediction",5},
        {"Sanctified Judgement",3},
        {"Improved Judgement",2},
        {"Pursuit of Justice",2},
        {"Seal of Command",1},
        {"Conviction",3},
        {"Sacred Arbiter",1},
        {"Two-Handed Weapon Specialization",3},
        {"Vengeance",3},
        {"Repentance",1},
        {"Unyielding Faith",1},
        {"Champion of the Light",5},
        {"Unsealed Wrath",1},
        {"Divine Strength",5},
        {"Improved Seals",5},
        {"Holy Conduit",2},
        {"Divine Intellect",5},
        {"Precision",3},
    }},
    HUNTER={id="beast-mastery",title="Beast Mastery leveling",route={
        {"Deadly Aspects",5},
        {"Thick Hide",3},
        {"Improved Aspect of the Monkey",2},
        {"Unleashed Fury",5},
        {"Ferocity",5},
        {"Intimidation",1},
        {"Spirit Bond",2},
        {"Bestial Swiftness",1},
        {"Pathfinding",1},
        {"Frenzy",5},
        {"Bestial Wrath",1},
        {"Efficiency",5},
        {"Lethal Attacks",5},
        {"Aimed Shot",1},
        {"Improved Arcane Shot",4},
        {"Mortal Shots",5},
    }},
    ROGUE={id="combat",title="Combat leveling",route={
        {"Remorseless Attacks",2},
        {"Efficient Strikes",2},
        {"Coup de Grace",3},
        {"Deflection",3},
        {"Precision",2},
        {"Riposte",1},
        {"Precision",3},
        {"Endurance",2},
        {"Lightning Reflexes",1},
        {"Flawless Execution",1},
        {"Aggression",3},
        {"Weapon Expertise",1},
        {"Blade Flurry",1},
        {"Weapon Expertise",2},
        {"Dual Wield Specialization",2},
        {"Hack and Slash",5},
        {"Flash of Steel",1},
        {"Adrenaline Rush",1},
        {"Malice",3},
        {"Improved Slice and Dice",3},
        {"Ruthlessness",2},
        {"Malice",5},
        {"Lethality",2},
        {"Ruthlessness",3},
        {"Cold Blood",1},
        {"Flash of Steel",5},
    }},
    SHAMAN={id="enhancement",title="Enhancement leveling",route={
        {"Thundering Strikes",5},
        {"Mental Dexterity",3},
        {"Ancestral Knowledge",2},
        {"Shamanistic Focus",1},
        {"Elemental Weapons",3},
        {"Ancestral Knowledge",3},
        {"Stormstrike",1},
        {"Improved Ghost Wolf",2},
        {"Flurry",2},
        {"Improved Stormstrike",2},
        {"Mental Quickness",2},
        {"Flurry",3},
        {"Maelstrom Weapon",5},
        {"Rage of the Farseer",1},
        {"Flurry",5},
        {"Spirit Weapons",1},
        {"Concussion",5},
        {"Elemental Devastation",3},
        {"Convection",2},
        {"Elemental Focus",1},
        {"Convection",5},
        {"Reverberation",1},
        {"Earthbound",1},
        {"Trial by Fire",1},
    }},
    MAGE={id="frost",title="Frost leveling",route={
        {"Improved Frostbolt",5},
        {"Precision",3},
        {"Frostbite",3},
        {"Ice Lance",1},
        {"Ice Shards",3},
        {"Ice Block",1},
        {"Shatter",3},
        {"Ice Shards",4},
        {"Fingers of Frost",2},
        {"Cold Snap",1},
        {"Improved Cone of Cold",2},
        {"Winter's Chill",5},
        {"Ice Barrier",1},
        {"Improved Cone of Cold",3},
        {"Ice Shards",5},
        {"Improved Channeling",5},
        {"Arcane Concentration",5},
        {"Missile Barrage",2},
        {"Arcane Subtlety",2},
        {"Arcane Blast",1},
        {"Arcane Meditation",3},
    }},
    WARLOCK={id="affliction",title="Affliction leveling",route={
        {"Improved Corruption",5},
        {"Improved Life Tap",2},
        {"Improved Drains",3},
        {"Fel Concentration",3},
        {"Improved Bane of Agony",2},
        {"Malevolence",5},
        {"Siphon Life",1},
        {"Soul Siphon",3},
        {"Nightfall",2},
        {"Shadow Mastery",5},
        {"Wrack",1},
        {"Pandemic",3},
        {"Suppression",5},
        {"Demonic Embrace",5},
        {"Fel Vitality",3},
        {"Demonic Energies",2},
        {"Improved Health Funnel",1},
    }},
    DRUID={id="feral",title="Feral leveling",route={
        {"Ferocity",5},
        {"Furor",3},
        {"Feral Swiftness",2},
        {"Sharpened Claws",2},
        {"Savage Fury",2},
        {"Feral Charge",1},
        {"Blood Frenzy",2},
        {"Predatory Strikes",3},
        {"Leader of the Pack",1},
        {"Predatory Discipline",1},
        {"Natural Instinct",2},
        {"Furor",4},
        {"Rend and Tear",5},
        {"Shifting Power",1},
        {"Furor",5},
        {"Genesis",5},
        {"Nature's Reach",2},
        {"Nature's Majesty",2},
        {"Heart of the Wild",5},
        {"Naturalist",5},
    }},
}
-- Alternate leveling routes: https://foreverguide.app/guides/leveling/
local alternateTalentGuides={
    DRUID={
        {id="balance",title="Balance leveling",route={
            {"Improved Wrath",5},
            {"Improved Moonfire",2},
            {"Nature's Majesty",2},
            {"Nature's Reach",1},
            {"Nature's Splendor",1},
            {"Balance of Nature",4},
            {"Insect Swarm",1},
            {"Improved Starfire",5},
            {"Nature's Grace",1},
            {"Eclipse",3},
            {"Moonfury",5},
            {"Moonkin Form",1},
            {"Vengeance",5},
            {"Moonglow",3},
            {"Balance of Nature",5},
            {"Nature's Reach",2},
            {"Nature's Focus",5},
            {"Naturalist",5},
        }},
        {id="restoration",title="Restoration leveling",route={
            {"Nature's Focus",5},
            {"Naturalist",5},
            {"Reflection",3},
            {"Gift of Nature",2},
            {"Swiftmend",1},
            {"Improved Rejuvenation",3},
            {"Gift of the Earthmother",1},
            {"Nature's Swiftness",1},
            {"Living Spirit",3},
            {"Gift of Nature",3},
            {"Improved Regrowth",5},
            {"Wild Growth",1},
            {"Gift of Nature",5},
            {"Improved Wrath",5},
            {"Improved Moonfire",2},
            {"Nature's Majesty",2},
            {"Nature's Reach",1},
            {"Nature's Splendor",1},
            {"Balance of Nature",4},
            {"Insect Swarm",1},
            {"Improved Starfire",2},
        }},
    },
    HUNTER={
        {id="marksmanship",title="Marksmanship leveling",route={
            {"Careful Aim",5},
            {"Lethal Attacks",5},
            {"Improved Arcane Shot",3},
            {"Rapid Killing",2},
            {"Trueshot Aura",1},
            {"Mortal Shots",5},
            {"Barrage",3},
            {"Scatter Shot",1},
            {"Ranged Weapon Specialization",5},
            {"Sniper Shot",1},
            {"Efficiency",5},
            {"Rapid Recuperation",2},
            {"Endurance Training",5},
            {"Focused Fire",2},
            {"Pathfinding",2},
            {"Improved Revive Pet",1},
            {"Unleashed Fury",3},
        }},
        {id="survival",title="Survival leveling",route={
            {"Improved Tracking",5},
            {"Survivalist",5},
            {"Surefooted",3},
            {"Deterrence",1},
            {"Savage Strikes",1},
            {"Counterattack",1},
            {"Savage Strikes",2},
            {"Predator's Edge",3},
            {"Expose Prey",2},
            {"Strider Kick",1},
            {"Resourcefulness",2},
            {"Lightning Reflexes",5},
            {"Lacerating Strikes",1},
            {"Predator's Edge",5},
            {"Careful Aim",5},
            {"Lethal Attacks",5},
            {"Efficiency",5},
            {"Mortal Shots",3},
        }},
    },
    MAGE={
        {id="arcane",title="Arcane leveling",route={
            {"Wand Specialization",2},
            {"Improved Channeling",3},
            {"Arcane Concentration",5},
            {"Arcane Blast",1},
            {"Arcane Impact",3},
            {"Arcane Subtlety",1},
            {"Missile Barrage",1},
            {"Arcane Meditation",3},
            {"Arcane Subtlety",2},
            {"Presence of Mind",1},
            {"Arcane Mind",5},
            {"Arcane Instability",3},
            {"Arcane Focus",1},
            {"Arcane Power",1},
            {"Arcane Focus",5},
            {"Improved Frostbolt",5},
            {"Frostbite",3},
            {"Improved Frost Nova",2},
            {"Piercing Ice",3},
            {"Frost Channeling",3},
        }},
        {id="fire",title="Fire leveling",route={
            {"Improved Fireball",5},
            {"Ignite",5},
            {"Pyroblast",1},
            {"Burning Soul",3},
            {"Impact",1},
            {"Hot Streak",1},
            {"Master of Elements",3},
            {"Impact",2},
            {"Critical Mass",3},
            {"Blast Wave",1},
            {"Impact",3},
            {"Fire Power",5},
            {"Combustion",1},
            {"Improved Scorch",3},
            {"Incineration",3},
            {"Flame Throwing",2},
            {"Elemental Precision",5},
            {"Improved Frost Nova",2},
            {"Frostbite",3},
            {"Frost Warding",2},
        }},
    },
    PALADIN={
        {id="holy",title="Holy leveling",route={
            {"Divine Strength",5},
            {"Improved Seals",3},
            {"Improved Holy Strike",2},
            {"Reverence",3},
            {"Purifying Power",2},
            {"Divine Favor",1},
            {"Divine Intellect",5},
            {"Holy Shock",1},
            {"Consecrated Ground",2},
            {"Divine Precision",1},
            {"Holy Power",5},
            {"Light's Vigil",1},
            {"Illumination",5},
            {"Healing Light",3},
            {"Benediction",5},
            {"Conviction",5},
            {"Seal of Command",1},
            {"Pursuit of Justice",1},
        }},
        {id="protection",title="Protection leveling",route={
            {"Redoubt",5},
            {"Precision",3},
            {"Toughness",2},
            {"Improved Seal of Fury",1},
            {"Shield Specialization",3},
            {"Sacred Duty",1},
            {"Swift Judgement",1},
            {"One-Handed Weapon Specialization",3},
            {"Sacred Duty",2},
            {"Templar's Bulwark",1},
            {"Reckoning",5},
            {"Iron Creed",4},
            {"Holy Shield",1},
            {"Iron Creed",5},
            {"Toughness",5},
            {"Improved Righteous Fury",3},
            {"Benediction",5},
            {"Conviction",5},
            {"Improved Judgement",2},
            {"Holy Conduit",1},
        }},
    },
    PRIEST={
        {id="discipline",title="Discipline leveling",route={
            {"Wand Specialization",2},
            {"Twin Disciplines",3},
            {"Improved Power Word: Shield",3},
            {"Holy Precision",2},
            {"Meditation",3},
            {"Inner Focus",1},
            {"Mental Agility",1},
            {"Soul Warding",1},
            {"Mental Strength",4},
            {"Penance",1},
            {"Mental Strength",5},
            {"Mental Agility",3},
            {"Power in Light",5},
            {"Holy Precision",3},
            {"Power Infusion",1},
            {"Twin Disciplines",5},
            {"Holy Specialization",5},
            {"Divine Fury",5},
            {"Twilight Focus",3},
            {"Improved Renew",2},
            {"Searing Light",2},
            {"Holy Reach",1},
        }},
        {id="holy",title="Holy leveling",route={
            {"Holy Specialization",5},
            {"Divine Fury",5},
            {"Holy Nova",1},
            {"Twilight Focus",3},
            {"Blessed Recovery",1},
            {"Binding Heal",1},
            {"Searing Light",2},
            {"Holy Reach",2},
            {"Spiritual Guidance",5},
            {"Spirit of Redemption",1},
            {"Spiritual Healing",3},
            {"Improved Healing",1},
            {"Prayer of Mending",1},
            {"Improved Healing",3},
            {"Wand Specialization",2},
            {"Twin Disciplines",3},
            {"Holy Precision",3},
            {"Improved Power Word: Shield",2},
            {"Meditation",3},
            {"Inner Focus",1},
            {"Mental Agility",1},
            {"Mental Strength",3},
        }},
    },
    ROGUE={
        {id="assassination",title="Assassination leveling",route={
            {"Malice",5},
            {"Ruthlessness",3},
            {"Murder",2},
            {"Relentless Strikes",1},
            {"Lethality",4},
            {"Cold Blood",1},
            {"Lethality",5},
            {"Remorseless Attacks",2},
            {"Improved Slice and Dice",1},
            {"Venom",1},
            {"Vigor",2},
            {"Improved Poisons",2},
            {"Seal Fate",5},
            {"Mutilate",1},
            {"Improved Poisons",5},
            {"Vile Poisons",5},
            {"Improved Sinister Strike",2},
            {"Improved Eviscerate",3},
            {"Puncturing Wounds",3},
            {"Precision",3},
            {"Deflection",1},
        }},
        {id="subtlety",title="Subtlety leveling",route={
            {"Opportunity",2},
            {"Camouflage",3},
            {"Improved Ambush",3},
            {"Elusiveness",2},
            {"Ghostly Strike",1},
            {"Initiative",3},
            {"Camouflage",4},
            {"Premeditation",1},
            {"Serrated Blades",3},
            {"Camouflage",5},
            {"Hemorrhage",1},
            {"Preparation",1},
            {"Dirty Deeds",2},
            {"Heightened Senses",1},
            {"Quietus",5},
            {"Thousand Cuts",1},
            {"Malice",5},
            {"Ruthlessness",3},
            {"Murder",2},
            {"Relentless Strikes",1},
            {"Lethality",5},
            {"Cold Blood",1},
            {"Remorseless Attacks",2},
            {"Improved Slice and Dice",1},
        }},
    },
    SHAMAN={
        {id="elemental",title="Elemental leveling",route={
            {"Concussion",5},
            {"Convection",5},
            {"Elemental Fury",5},
            {"Call of Thunder",1},
            {"Elemental Focus",1},
            {"Call of Flame",3},
            {"Lightning Overload",3},
            {"Elemental Reach",2},
            {"Elemental Alacrity",3},
            {"Eye of the Storm",2},
            {"Lava Burst",1},
            {"Eye of the Storm",3},
            {"Reverberation",5},
            {"Earthbound",1},
            {"Thundering Strikes",5},
            {"Ancestral Knowledge",3},
            {"Improved Ghost Wolf",2},
            {"Shamanistic Focus",1},
            {"Ancestral Knowledge",5},
        }},
        {id="restoration",title="Restoration leveling",route={
            {"Tidal Mastery",5},
            {"Tidal Focus",5},
            {"Water Shield",1},
            {"Mindfulness",3},
            {"Healing Focus",1},
            {"Mana Tide Totem",1},
            {"Totemic Focus",5},
            {"Healing Way",3},
            {"Nature's Swiftness",1},
            {"Purification",5},
            {"Riptide",1},
            {"Improved Healing Wave",5},
            {"Thundering Strikes",5},
            {"Ancestral Knowledge",5},
            {"Shamanistic Focus",1},
            {"Elemental Weapons",3},
            {"Anticipation",1},
        }},
    },
    WARLOCK={
        {id="demonology",title="Demonology leveling",route={
            {"Demonic Embrace",5},
            {"Improved Voidwalker",3},
            {"Fel Vitality",2},
            {"Master Summoner",2},
            {"Demonic Sacrifice",1},
            {"Fel Vitality",3},
            {"Improved Health Funnel",1},
            {"Fel Domination",1},
            {"Unholy Power",5},
            {"Soul Link",1},
            {"Demonic Knowledge",3},
            {"Master Demonologist",5},
            {"Demonic Pact",1},
            {"Demonic Energies",2},
            {"Improved Health Funnel",2},
            {"Improved Corruption",5},
            {"Improved Life Tap",2},
            {"Improved Drains",3},
            {"Fel Concentration",3},
            {"Amplify Curse",1},
            {"Improved Bane of Agony",1},
            {"Nightfall",2},
        }},
        {id="destruction",title="Destruction leveling",route={
            {"Improved Shadow Bolt",5},
            {"Bane",5},
            {"Shadowburn",1},
            {"Ruin",4},
            {"Conflagrate",1},
            {"Ruin",5},
            {"Intensity",3},
            {"Bane of Havoc",1},
            {"Shadow and Flame",4},
            {"Agonizing Flames",3},
            {"Shadow and Flame",5},
            {"Cataclysm",1},
            {"Incinerate",1},
            {"Aftermath",5},
            {"Fire and Brimstone",3},
            {"Cataclysm",3},
            {"Molten Skin",5},
            {"Demonic Embrace",5},
        }},
    },
    WARRIOR={
        {id="arms",title="Arms leveling",route={
            {"Improved Rend",3},
            {"Improved Heroic Strike",2},
            {"Improved Charge",2},
            {"Improved Tactical Mastery",5},
            {"Anger Management",1},
            {"Improved Overpower",2},
            {"Spearing Strike",1},
            {"Deep Wounds",3},
            {"Impale",2},
            {"Sweeping Strikes",1},
            {"Two-Handed Weapon Specialization",3},
            {"Weaponmaster",5},
            {"Mortal Strike",1},
            {"Cruelty",5},
            {"Unbridled Wrath",5},
            {"Blood Craze",3},
            {"Piercing Howl",1},
            {"Boundless Rage",1},
            {"Enrage",5},
        }},
        {id="fury",title="Fury leveling",route={
            {"Cruelty",5},
            {"Unbridled Wrath",5},
            {"Blood Craze",3},
            {"Piercing Howl",1},
            {"Boundless Rage",1},
            {"Raging Blows",1},
            {"Enrage",5},
            {"Death Wish",1},
            {"Precision",3},
            {"Flurry",5},
            {"Bloodthirst",1},
            {"Dual Wield Specialization",5},
            {"Improved Heroic Strike",3},
            {"Deflection",2},
            {"Improved Charge",2},
            {"Improved Tactical Mastery",5},
            {"Anger Management",1},
            {"Improved Overpower",2},
        }},
    },
}
local function talentTimeline(route,byName)
    local points,ranks={},{}
    local nextPoint,completed=nil,0
    for _,step in ipairs(route) do
        local name,goal,reason=unpack(step)
        local talent=byName[name]
        for rank=(ranks[name] or 0)+1,goal do
            local known=talent and talent.max>=rank
            local done=known and talent.rank>=rank
            local point={name=name,rank=rank,level=10+#points,reason=reason,icon=talent and talent.icon,talent=known and talent or nil,done=done}
            points[#points+1]=point
            if done then completed=completed+1 elseif not nextPoint then nextPoint=#points end
        end
        ranks[name]=goal
    end
    return points,nextPoint,completed
end
local CELL=40
local LANE=200 -- (one tree's width)
local TIMELINE_ROWS=8
function talents:showGuideTalent(talent)
    if not talent then return end
    self.timeline:Hide()
    self.tab,self.sel=talent.tab,talent
    C.refresh()
end
function talents:buildTimeline(frame)
    local panel=CreateFrame("Frame",nil,frame)
    panel:SetPoint("TOPLEFT"); panel:SetSize(576+C.pageExtra(),396)
    panel:SetFrameLevel(frame:GetFrameLevel()+15)
    panel:EnableMouse(true)
    C.fill(panel,.035,.04,.05)
    self.timeline=panel
    local heading=C.label(panel,17)
    self.timelineHeading=heading
    heading:SetPoint("TOPLEFT",6,-9)
    self.timelineProgress=C.label(panel,13,{.71,.78,.85})
    self.timelineProgress:SetPoint("LEFT",heading,"RIGHT",12,0)
    local back=C.button(panel,"Back to tree",126,32,function() panel:Hide() end)
    back:SetPoint("TOPRIGHT",-4,-1)
    self.timelineRows={}
    -- (wide: a second column, filled after the first)
    local cols=C.pageExtra()>=240 and 2 or 1
    local rowW=(568+C.pageExtra()-(cols-1)*8)/cols
    self.timelineSize=TIMELINE_ROWS*cols
    for i=1,self.timelineSize do
        local col=math.floor((i-1)/TIMELINE_ROWS)
        local row=CreateFrame("Button",nil,panel)
        row:SetPoint("TOPLEFT",4+col*(rowW+8),-40-(i-1-col*TIMELINE_ROWS)*38)
        row:SetSize(rowW,35)
        row.bg=C.fill(row,.08,.105,.13)
        row.level=C.label(row,12,{.71,.78,.85})
        row.level:SetPoint("LEFT",8,0)
        row.icon=row:CreateTexture(nil,"ARTWORK")
        row.icon:SetPoint("LEFT",58,0)
        row.icon:SetSize(26,26)
        row.icon:SetTexCoord(.08,.92,.08,.92)
        row.name=C.label(row,14)
        row.name:SetPoint("TOPLEFT",92,-3)
        row.reason=C.label(row,11,{.71,.78,.85})
        row.reason:SetPoint("TOPLEFT",92,-19)
        row.status=C.label(row,12)
        if cols==2 then
            -- (up beside the name, so the line below has the row's width)
            row.status:SetPoint("TOPRIGHT",-8,-4)
            row.reason:SetWidth(rowW-98); row.reason:SetWordWrap(false)
        else row.status:SetPoint("RIGHT",-8,0) end
        row:SetScript("OnClick",function() self:showGuideTalent(row.point and row.point.talent) end)
        self.timelineRows[i]=row
    end
    self.timelinePrev=C.button(panel,"Previous",110,34,function() self:pageTimeline(-1) end)
    self.timelinePrev:SetPoint("BOTTOMLEFT",4,6)
    self.timelineNext=C.button(panel,"Next",110,34,function() self:pageTimeline(1) end)
    self.timelineNext:SetPoint("BOTTOMRIGHT",-4,6)
    self.timelinePageText=C.label(panel,13,{.71,.78,.85})
    self.timelinePageText:SetPoint("BOTTOM",0,16)
    panel:EnableMouseWheel(true)
    panel:SetScript("OnMouseWheel",function(_,delta) self:pageTimeline(delta>0 and -1 or 1) end)
    panel:Hide()
end
function talents:pageTimeline(delta)
    local points=self.guidePoints
    if not points or #points==0 then return end
    local pages=math.ceil(#points/self.timelineSize)
    local page=math.max(1,math.min(pages,(self.timelinePage or 1)+delta))
    self.timelinePage=page
    self.timelinePageText:SetText(page.." / "..pages)
    self.timelinePrev:SetEnabled(page>1)
    self.timelineNext:SetEnabled(page<pages)
    self.timelineHeading:SetText(self.activeGuide.title)
    self.timelineProgress:SetText(self.guideCompleted.." / "..#points.." points")
    for i,row in ipairs(self.timelineRows) do
        local index=(page-1)*self.timelineSize+i
        local point=points[index]
        row.point=point
        row:SetShown(point~=nil)
        if point then
            local nextUp=index==self.guideNext
            row.bg:SetColorTexture(nextUp and .12 or .08,nextUp and .27 or .105,nextUp and .34 or .13,1)
            row.level:SetText("Lv "..point.level)
            row.icon:SetTexture(point.icon or 134400)
            row.name:SetText(point.name.."  "..point.rank..(point.talent and "/"..point.talent.max or ""))
            row.reason:SetText(point.reason or (point.talent and self.tabs[point.talent.tab].l:GetText():gsub("  %d+$","")) or "")
            row.status:SetText(point.done and "Learned" or not point.talent and "Unavailable" or nextUp and "Next point" or "")
            if point.done then row.status:SetTextColor(.43,.85,.58)
            elseif nextUp then row.status:SetTextColor(.55,.88,1)
            else row.status:SetTextColor(.71,.78,.85) end
        end
    end
end
function talents:build(frame)
    self.tabs={}
    -- wide: the three trees beside each other, each under its name
    local wide=C.pageExtra()
    local all=576+wide-3*LANE-4>=240
    self.all=all
    for i=1,3 do
        local b,bg,l=C.button(frame,"",all and LANE-8 or 150,26,function() self.tab=i; C.refresh() end)
        b:SetPoint("TOPLEFT",(i-1)*(all and LANE or 154),0)
        if all then
            b:EnableMouse(false)
            local lane=CreateFrame("Frame",nil,frame)
            lane:SetPoint("TOPLEFT",(i-1)*LANE,-28); lane:SetSize(LANE-8,294)
            C.fill(lane,.06,.08,.1)
        end
        l:SetFont(STANDARD_TEXT_FONT,12,"")
        self.tabs[i]={b=b,bg=bg,l=l}
    end
    self.points=C.label(frame,13,{.85,.71,.35}); self.points:SetPoint("TOPRIGHT",-4,-6)
    self.cells={}
    for i=1,all and 120 or 40 do
        local b=CreateFrame("Button",nil,frame)
        b:SetSize(CELL-6,CELL-6)
        b:RegisterForClicks("AnyUp")
        b.bg=C.fill(b,.13,.16,.2)
        b.icon=b:CreateTexture(nil,"ARTWORK"); b.icon:SetPoint("TOPLEFT",2,-2); b.icon:SetPoint("BOTTOMRIGHT",-2,2); b.icon:SetTexCoord(.08,.92,.08,.92)
        b.rank=C.label(b,10,{.3,.95,.4}); b.rank:SetFont(STANDARD_TEXT_FONT,10,"OUTLINE"); b.rank:SetPoint("BOTTOMRIGHT",1,-1)
        b:SetScript("OnClick",function(btn) self.sel=btn.talent; C.refresh() end)
        b:Hide()
        self.cells[i]=b
    end
    local d=CreateFrame("Frame",nil,frame)
    local dx=all and 3*LANE+4 or 200
    local dw=576+wide-dx
    d:SetPoint("TOPLEFT",dx,-32); d:SetSize(dw,290)
    C.fill(d,.07,.1,.125)
    self.dName=C.label(d,14,{.92,.95,.98}); self.dName:SetPoint("TOPLEFT",8,-8); self.dName:SetJustifyH("LEFT")
    self.dRank=C.label(d,12,{.85,.71,.35}); self.dRank:SetPoint("TOPLEFT",8,-28); self.dRank:SetJustifyH("LEFT")
    self.dText=C.label(d,12,{.78,.83,.88}); self.dText:SetPoint("TOPLEFT",8,-50); self.dText:SetWidth(dw-16); self.dText:SetJustifyH("LEFT")
    if self.dText.SetWordWrap then self.dText:SetWordWrap(true) end
    local learn,bg,l=C.button(d,"Learn",160,32,function() self:learn() end)
    learn:SetPoint("BOTTOMLEFT",8,8); l:SetFont(STANDARD_TEXT_FONT,13,"")
    bg:SetColorTexture(.12,.29,.21,1)
    self.learnBtn=learn
    self.status=C.label(d,11,{.75,.8,.84}); self.status:SetPoint("BOTTOMLEFT",176,18); self.status:SetWidth(dw-186); self.status:SetJustifyH("LEFT")
    -- (the trait tree: a learned rank waits as a change until Apply)
    local apply,abg=C.button(d,"Apply",86,28,function() self:apply() end)
    apply:SetPoint("TOPRIGHT",-8,-8); abg:SetColorTexture(.12,.29,.21,1)
    local undo=C.button(d,"Undo",70,28,function() self:undo() end)
    undo:SetPoint("TOPRIGHT",-100,-8)
    self.applyBtn,self.undoBtn=apply,undo
    -- (all trees shown: the panel is too narrow for them beside the name)
    if all then
        apply:ClearAllPoints(); apply:SetPoint("BOTTOMLEFT",8,48)
        undo:ClearAllPoints(); undo:SetPoint("BOTTOMLEFT",98,48)
        self.status:ClearAllPoints(); self.status:SetPoint("BOTTOMLEFT",8,84); self.status:SetWidth(dw-16)
    end
    apply:Hide(); undo:Hide()
    self.guideText=C.label(frame,13,{.76,.86,.92})
    self.guideText:SetPoint("TOPLEFT",4,-333)
    self.guideText:SetWidth(252+C.pageExtra())
    self.guideText:SetWordWrap(true)
    self.guideButton=C.button(frame,"Show talent",98,36,function() self:showGuideTalent(self.guideTarget) end)
    self.guideButton:SetPoint("TOPRIGHT",-102,-337)
    self.timelineButton=C.button(frame,"Timeline",92,36,function()
        self.timelinePage=math.ceil((self.guideNext or #self.guidePoints)/self.timelineSize)
        self.timeline:Show()
        self:pageTimeline(0)
    end)
    self.timelineButton:SetPoint("TOPRIGHT",-4,-337)
    local chooser,_,chooserLabel=C.button(frame,"Guide",116,36,function()
        self.guideMenu:SetShown(not self.guideMenu:IsShown())
    end)
    chooser:SetPoint("TOPRIGHT",-206,-337)
    chooserLabel:SetFont(STANDARD_TEXT_FONT,13,"")
    self.guideChooser,self.guideChooserLabel=chooser,chooserLabel
    local menu=CreateFrame("Frame",nil,frame)
    menu:SetSize(190,148)
    menu:SetPoint("BOTTOMRIGHT",chooser,"TOPRIGHT",0,3)
    menu:SetFrameLevel(frame:GetFrameLevel()+16)
    C.fill(menu,.07,.095,.12)
    menu:Hide()
    self.guideMenu=menu
    self.guideOptions={}
    for i=1,4 do
        local button,bg,label=C.button(menu,"",182,32,function()
            local option=self.guideOptions[i]
            if C.db then C.db.talentGuide=option.id end
            menu:Hide()
            C.refresh()
        end)
        button:SetPoint("TOPLEFT",4,-4-(i-1)*36)
        label:SetFont(STANDARD_TEXT_FONT,13,"")
        self.guideOptions[i]={button=button,bg=bg,label=label}
    end
    self:buildTimeline(frame)
    self.tip=CreateFrame("GameTooltip","ThorCompanionTalentTip",UIParent,"GameTooltipTemplate")
    self.tip:SetAlpha(0)
    local ev=CreateFrame("Frame",nil,frame)
    for _,e in ipairs({"TRAIT_CONFIG_UPDATED","TRAIT_NODE_CHANGED","TRAIT_TREE_CURRENCY_INFO_UPDATED","PLAYER_TALENT_UPDATE","CHARACTER_POINTS_CHANGED","CONFIG_COMMIT_FAILED"}) do
        pcall(ev.RegisterEvent,ev,e)
    end
    ev:SetScript("OnEvent",function(_,event)
        if event=="TRAIT_CONFIG_UPDATED" then self.applying=nil
        elseif event=="CONFIG_COMMIT_FAILED" then
            if not self.applying then return end
            self.applying=nil; self.msg="The game didn't take the changes."
        end
        self.trait=nil; if frame:IsVisible() then C.refresh() end end)
end
-- Forever's talents are a trait tree (C_Traits): one tree for the class,
-- its three spec trees as groups, each talent a node placed by posX / posY.
-- The classic calls (GetNumTalents...) answer nothing there.
--   config: the active spec group's, else C_ClassTalents' active one
--   tabs: the tree's groups in their order; a node's tier / column: its
--     place among the distinct heights / widths of its group's nodes
local function traitConfig()
    local CS,CC=rawget(_G,"C_SpecializationInfo"),rawget(_G,"C_ClassTalents")
    local config
    if CS and CS.GetCombatConfigIDForSpecGroup then
        local g=num(call(CS.GetActiveSpecGroup)) or 1
        config=num(call(CS.GetCombatConfigIDForSpecGroup,g))
    end
    if not config and CC and CC.GetActiveConfigID then config=num(call(CC.GetActiveConfigID)) end
    return config
end
function talents:readTrait()
    local T=rawget(_G,"C_Traits")
    if not (T and T.GetConfigInfo and T.GetTreeNodes and T.GetNodeInfo) then return nil end
    local config=traitConfig()
    if not config then return nil end
    local info=call(T.GetConfigInfo,config)
    local tree=type(info)=="table" and type(info.treeIDs)=="table" and num(info.treeIDs[1])
    if not tree then return nil end
    local out={config=config,tree=tree,tabs={},byTab={}}
    local tabOf={}
    local groups=call(T.GetGroupDisplayInfoByTreeID,tree)
    local list={}
    for k,g in ipairs(type(groups)=="table" and groups or {}) do
        if type(g)=="table" and g.groupID then list[#list+1]={id=g.groupID,name=txt(g.displayName,"Tree "..k),order=num(g.orderIndex) or k,k=k} end
    end
    table.sort(list,function(a,b) if a.order~=b.order then return a.order<b.order end return a.k<b.k end)
    for i,g in ipairs(list) do tabOf[g.id]=i; out.tabs[i]={name=g.name,spent=0}; out.byTab[i]={} end
    if #list==0 then out.tabs[1]={name="Talents",spent=0}; out.byTab[1]={} end
    for _,id in ipairs(call(T.GetTreeNodes,tree) or {}) do
        local n=call(T.GetNodeInfo,config,id)
        if type(n)=="table" and num(n.ID) and num(n.ID)~=0 and n.isVisible~=false then
            local tab
            for _,gid in ipairs(type(n.groupIDs)=="table" and n.groupIDs or {}) do if tabOf[gid] then tab=tabOf[gid] end end
            if not tab and #list==0 then tab=1 end
            local entry=(type(n.activeEntry)=="table" and n.activeEntry.entryID) or (type(n.entryIDs)=="table" and n.entryIDs[1])
            local e=entry and call(T.GetEntryInfo,config,entry)
            local def=type(e)=="table" and e.definitionID and call(T.GetDefinitionInfo,e.definitionID)
            local spell=type(def)=="table" and num(def.spellID)
            local name=type(def)=="table" and txt(def.overrideName)~="" and txt(def.overrideName)
                or (spell and C_Spell and C_Spell.GetSpellName and txt(call(C_Spell.GetSpellName,spell)))
            if tab and name and name~="" then
                local rank=num(n.currentRank) or num(n.activeRank) or 0
                local canBuy=T.CanPurchaseRank and call(T.CanPurchaseRank,config,id,entry)
                local t={tab=tab,node=id,entry=entry,spell=spell,name=name,
                    icon=(type(def)=="table" and def.overrideIcon) or (spell and C_Spell and C_Spell.GetSpellTexture and call(C_Spell.GetSpellTexture,spell)),
                    rank=rank,max=num(n.maxRanks) or 1,meets=(n.meetsEdgeRequirements~=false and n.isAvailable~=false) or rank>0,
                    canBuy=canBuy==true,x=num(n.posX) or 0,y=num(n.posY) or 0,choice=type(n.entryIDs)=="table" and #n.entryIDs>1 and not n.activeEntry}
                local r=out.byTab[tab]; r[#r+1]=t
                out.tabs[tab].spent=out.tabs[tab].spent+rank
            end
        end
    end
    for _,r in pairs(out.byTab) do
        local ys,xs,yi,xi={},{},{},{}
        for _,t in ipairs(r) do
            if not yi[t.y] then yi[t.y]=true; ys[#ys+1]=t.y end
            if not xi[t.x] then xi[t.x]=true; xs[#xs+1]=t.x end
        end
        table.sort(ys); table.sort(xs)
        for k,v in ipairs(ys) do yi[v]=k end
        for k,v in ipairs(xs) do xi[v]=k end
        table.sort(r,function(a,b) if a.y~=b.y then return a.y<b.y end return a.x<b.x end)
        for i,t in ipairs(r) do t.tier,t.column,t.index=yi[t.y],xi[t.x],i end
    end
    local cur=T.GetTreeCurrencyInfo and call(T.GetTreeCurrencyInfo,config,tree,false)
    local c=type(cur)=="table" and cur[1]
    out.unspent=type(c)=="table" and num(c.quantity) or nil
    out.staged=T.ConfigHasStagedChanges and call(T.ConfigHasStagedChanges,config)==true
    return out
end
function talents:unspent()
    if self.trait and self.trait.unspent then return math.max(0,self.trait.unspent) end
    local n=num(call(UnitCharacterPoints,"player"))
    if not n and GetUnspentTalentPoints then n=num(call(GetUnspentTalentPoints)) end
    return n or 0
end
function talents:learn()
    local t=self.sel
    if not t then return end
    if combat() then self.msg="Not in combat." C.refresh() return end
    if self:unspent()<1 then self.msg="No talent points left." C.refresh() return end
    if t.node and self.trait then
        local T=C_Traits
        local ok
        if t.choice and T.SetSelection then ok=call(T.SetSelection,self.trait.config,t.node,t.entry)
        else ok=call(T.PurchaseRank,self.trait.config,t.node) end
        self.msg=ok==false and ("Can't learn "..t.name.." yet.") or ("A rank of "..t.name..": tap Apply to keep it.")
        self.trait=nil
        C.refresh()
        return
    end
    call(LearnTalent,t.tab,t.index)
    self.msg="Learned a rank of "..t.name
    C.refresh()
end
function talents:apply()
    local tr=self.trait
    if not tr then return end
    if combat() then self.msg="Not in combat." C.refresh() return end
    -- (one at a time: the game answers a second one with an error)
    local now=GetTime()
    if self.applying and now<self.applying then return end
    self.applying=now+5
    local CC=rawget(_G,"C_ClassTalents")
    local ok
    -- It takes a saved loadout to save to as well, not the active config:
    -- given that, it applied them and said "Unable to learn talent".
    if CC and CC.CommitConfig then ok=call(CC.CommitConfig,nil) end
    if ok==nil and C_Traits.CommitConfig then ok=call(C_Traits.CommitConfig,tr.config) end
    if ok==false then self.applying=nil end
    self.msg=ok==false and "The game didn't take the changes." or "Talents applied."
    self.trait=nil
    C.refresh()
end
function talents:undo()
    local tr=self.trait
    if tr and C_Traits.RollbackConfig then call(C_Traits.RollbackConfig,tr.config) end
    self.msg="Changes undone."
    self.trait=nil
    C.refresh()
end
-- A trait talent's text at one rank, as the game's tooltip has it (its
-- numbers for that rank): the tooltip data for the entry, else our hidden
-- tooltip filled the same way. nil: the client can't say.
function talents:rankText(entry,rank)
    local lines
    local TI=rawget(_G,"C_TooltipInfo")
    if TI and TI.GetTraitEntry then
        local data=call(TI.GetTraitEntry,entry,rank)
        if type(data)=="table" and type(data.lines)=="table" then
            lines={}
            for i,l in ipairs(data.lines) do
                local s=type(l)=="table" and txt(l.leftText) or ""
                if i>1 and s~="" then lines[#lines+1]=s end
            end
        end
    end
    if (not lines or #lines==0) and self.tip.AppendInfo then
        local tip=self.tip
        tip:SetOwner(UIParent,"ANCHOR_NONE"); tip:ClearLines()
        if pcall(tip.AppendInfo,tip,"GetTraitEntry",entry,rank) and tip:NumLines()>0 then
            lines={}
            for i=2,tip:NumLines() do
                local fs=_G["ThorCompanionTalentTipTextLeft"..i]
                local s=fs and txt(fs:GetText()) or ""
                if s~="" then lines[#lines+1]=s end
            end
        end
        tip:Hide()
    end
    if not lines or #lines==0 then return nil end
    -- (no "Rank 3/5" line: the rank is shown above)
    local out,hasDescription={},false
    for _,line in ipairs(lines) do
        if not line:match("^Rank %d+ */ *%d+$") then
            out[#out+1]=line
            if line~="Passive" and line~="Instant" then hasDescription=true end
        end
    end
    if hasDescription then return table.concat(out,"\n") end
end
-- the talent's description: this rank's, and the next rank's
function talents:describe(t)
    if t.entry then
        local now=t.rank>0 and self:rankText(t.entry,t.rank)
        local nxt=t.rank<t.max and self:rankText(t.entry,t.rank+1)
        if now or nxt then
            local parts={}
            if now then parts[#parts+1]=now end
            if nxt then parts[#parts+1]=(now and "|cffd9b55aNext rank:|r\n" or "")..nxt end
            return table.concat(parts,"\n\n"),(t.rank==0 or now~=nil) and (t.rank>=t.max or nxt~=nil)
        end
    end
    if t.spell then
        local d=C_Spell and C_Spell.GetSpellDescription and txt(call(C_Spell.GetSpellDescription,t.spell))
        if d and d~="" then return d,not t.entry end
    end
    local tip=self.tip
    tip:SetOwner(UIParent,"ANCHOR_NONE"); tip:ClearLines()
    local ok=pcall(tip.SetTalent,tip,t.tab,t.index)
    local lines={}
    for i=2,ok and tip:NumLines() or 0 do
        local fs=_G["ThorCompanionTalentTipTextLeft"..i]
        local s=fs and txt(fs:GetText())
        if s and s~="" then lines[#lines+1]=s end
    end
    tip:Hide()
    return table.concat(lines,"\n"),not t.entry and #lines>0
end
function talents:inspect(talent)
    local job={}
    self.descriptionJob=job
    local tries=0
    local function update()
        if self.descriptionJob~=job or (tries>0 and not self.dText:IsVisible()) then return end
        local text,ready=self:describe(talent)
        if text~="" then self.dText:SetText(text) end
        if ready then return end
        if tries==0 and talent.spell and C_Spell then
            call(C_Spell.RequestLoadSpellData,talent.spell)
        end
        tries=tries+1
        if tries<=8 then C_Timer.After(.15,update)
        elseif text=="" then self.dText:SetText("Description unavailable.") end
    end
    self.dText:SetText("Loading description…")
    update()
end
function talents:updateGuide(tr,tabs)
    local _,class=UnitClass("player")
    local guide=talentGuides[class]
    local saved=C.db and C.db.talentGuide
    local choices={}
    self.activeGuide=nil
    if guide then
        choices[1]=guide
        for _,alternate in ipairs(alternateTalentGuides[class] or {}) do choices[#choices+1]=alternate end
        for _,choice in ipairs(choices) do
            if choice.id==saved then self.activeGuide=choice; break end
        end
        if not self.activeGuide and saved~="none" then self.activeGuide=guide end
        choices[#choices+1]={id="none",title="None"}
        self.guideMenu:SetHeight(4+#choices*36)
    else
        self.guideMenu:Hide()
    end
    for i,option in ipairs(self.guideOptions) do
        local choice=choices[i]
        option.button:SetShown(choice~=nil)
        if choice then
            option.id=choice.id
            option.label:SetText(choice.title)
            local selected=choice==self.activeGuide or (not self.activeGuide and choice.id=="none")
            option.bg:SetColorTexture(selected and .13 or .105,selected and .27 or .13,selected and .35 or .16,1)
        end
    end
    self.guideTarget=nil
    self.guideChooser:SetShown(guide~=nil)
    self.guideChooserLabel:SetText(self.activeGuide and "Guide" or "Guide: None")
    self.guideText:SetShown(self.activeGuide~=nil)
    self.guideButton:Hide()
    self.timelineButton:SetShown(self.activeGuide~=nil and tabs>0)
    if not self.activeGuide or tabs==0 then
        self.timeline:Hide()
        if self.activeGuide then self.guideText:SetText("Open your talent tree to see the next point.") end
        return
    end
    local byName={}
    for tab=1,tabs do
        if tr then
            for _,t in ipairs(tr.byTab[tab] or {}) do byName[t.name]=t end
        else
            for index=1,(num(call(GetNumTalents,tab)) or 0) do
                local name,icon,_,_,rank,max,_,meets=call(GetTalentInfo,tab,index)
                if name then
                    byName[name]={tab=tab,index=index,name=name,icon=icon,rank=num(rank) or 0,max=num(max) or 1,meets=meets}
                end
            end
        end
    end
    self.guidePoints,self.guideNext,self.guideCompleted=talentTimeline(self.activeGuide.route,byName)
    if self.timeline:IsShown() then self:pageTimeline(0) end
    local nextPoint=self.guideNext and self.guidePoints[self.guideNext]
    local target=nextPoint and nextPoint.talent
    self.guideTarget=target
    if not target then
        local message=nextPoint and ("Can't match "..nextPoint.name.." to this talent tree.") or "All guide points allocated."
        self.guideText:SetText(message)
        return
    end
    local status=self:unspent()==0 and "No points available"
        or ((tr and not target.canBuy or not tr and target.meets==false) and "Requirements pending")
    self.guideText:SetText(("Lv %d: %s %d/%d\n%s"):format(
        nextPoint.level,target.name,nextPoint.rank,target.max,status or nextPoint.reason or self.activeGuide.title))
    self.guideButton:Show()
end
function talents:refresh()
    -- the classic calls when they answer, else the trait tree
    local classic=(num(call(GetNumTalents,1)) or 0)>0
    if not classic then self.trait=self.trait or self:readTrait() else self.trait=nil end
    local tr=self.trait
    local tabs=tr and #tr.tabs or num(call(GetNumTalentTabs)) or 0
    for i,t in ipairs(self.tabs) do
        if i<=tabs then
            local name,spent
            if tr then name,spent=tr.tabs[i].name,tr.tabs[i].spent
            else
                local _
                name,_,spent=call(GetTalentTabInfo,i)
                -- (newer clients give id first, then name)
                if type(name)=="number" then local _,n2,_,_,sp=call(GetTalentTabInfo,i); name,spent=n2,sp end
            end
            t.l:SetText(txt(name,"Tree "..i).."  "..tostring(num(spent) or 0))
            if i==self.tab and not self.all then t.bg:SetColorTexture(.13,.27,.35,1) else t.bg:SetColorTexture(.105,.13,.16,1) end
            t.b:Show()
        else t.b:Hide() end
    end
    self.points:SetText(self:unspent().." points left")
    self:updateGuide(tr,tabs)
    local shown=0
    local found
    local rows={}
    local function read(tab)
        if tr then
            for i,t in ipairs(tr.byTab[tab] or {}) do rows[#rows+1]={t.name,t.icon,t.tier,t.column,t.rank,t.max,nil,t.meets,t,tab,i} end
        else
            for i=1,(num(call(GetNumTalents,tab)) or 0) do
                local row={call(GetTalentInfo,tab,i)}
                row[9],row[10],row[11]=nil,tab,i
                rows[#rows+1]=row
            end
        end
    end
    if self.all then for tab=1,math.min(3,tabs) do read(tab) end
    else read(math.min(self.tab,math.max(1,tabs))) end
    if tr then self.applyBtn:SetShown(tr.staged); self.undoBtn:SetShown(tr.staged)
    else self.applyBtn:Hide(); self.undoBtn:Hide() end
    for _,row in ipairs(rows) do
        local name,icon,tier,column,rank,maxRank,_,meets,node,tab,i=unpack(row,1,11)
        if name and shown<#self.cells then
            shown=shown+1
            local b=self.cells[shown]
            b:ClearAllPoints(); b:SetPoint("TOPLEFT",(self.all and (tab-1)*LANE+12 or 4)+((num(column) or 1)-1)*CELL,-32-((num(tier) or 1)-1)*CELL)
            b.icon:SetTexture(icon)
            local r,m=num(rank) or 0,num(maxRank) or 1
            b.icon:SetDesaturated(r==0 and not meets)
            b.rank:SetText(r.."/"..m)
            b.rank:SetTextColor(r>=m and .91 or .3,r>=m and .76 or .95,r>=m and .29 or .4)
            b.talent={tab=tab,index=i,name=txt(name),rank=r,max=m,meets=meets,
                node=node and node.node,entry=node and node.entry,spell=node and node.spell,choice=node and node.choice}
            if self.sel and self.sel.tab==tab and self.sel.index==i then found=b.talent end
            local selected=self.sel and self.sel.index==i and self.sel.tab==tab
            local recommended=self.guideTarget and self.guideTarget.tab==tab and self.guideTarget.index==i
            if selected then b.bg:SetColorTexture(.4,.33,.2,1)
            elseif recommended then b.bg:SetColorTexture(.25,.68,.78,1)
            else b.bg:SetColorTexture(.13,.16,.2,1) end
            b:Show()
        end
    end
    for i=shown+1,#self.cells do self.cells[i]:Hide() end
    self.sel=found
    local t=self.sel
    if t then
        self.dName:SetText(t.name); self.dRank:SetText("Rank "..t.rank.." / "..t.max..((t.node and not t.meets) and "  ·  locked" or ""))
        self:inspect(t)
        self.learnBtn:SetShown(t.rank<t.max and self:unspent()>0)
    else
        self.descriptionJob=nil
        self.dName:SetText("Tap a talent"); self.dRank:SetText(""); self.dText:SetText(""); self.learnBtn:Hide()
    end
    self.status:SetText(self.msg or "")
    self.msg=nil
end
C.register("talents","Talents",talents,true)
followFrame("talents",{"TalentFrame","PlayerTalentFrame","ClassTalentFrame","PlayerSpellsFrame.TalentsFrame"})
redraw("CHARACTER_POINTS_CHANGED","PLAYER_TALENT_UPDATE","SPELLS_CHANGED")

-- The Character tab's header: Talents and Spellbook open straight away,
-- without the game's window (any tab takes you back)
function C.windowButtons(frame)
    for i,d in ipairs({{"Professions","professions"},{"Spellbook","spellbook"},{"Talents","talents"}}) do
        local b,_,l=C.button(frame,d[1],i==1 and 104 or 96,26,function()
            local cur=C.currentPage and C.currentPage()
            if cur~=d[2] then back[d[2]]=cur end
            if d[2]=="professions" and C.openProfession then C.openProfession()
            elseif C.selectPage then C.selectPage(d[2],true) end
        end)
        b:SetPoint("BOTTOMRIGHT",frame,"TOPRIGHT",-(3-i)*100-10,14)
        l:SetFont(STANDARD_TEXT_FONT,13,"")
    end
end
