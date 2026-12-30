-- The game's own frames that the second screen now shows: its controller
-- bar, the player frame, the XP / reputation bar, and buffs / debuffs.
-- They're only made see-through (alpha 0, kept there): nothing is moved,
-- reparented, unregistered or written onto them, so the game's own code
-- (the controller bar's buttons our binds press, Interact, the window
-- navigation) runs exactly as before.
-- /thorcompanion hide <pad|player|xp|auras|swing|pet|minimap> on|off
local _,C=...
local GROUPS={
    pad={"GamepadMainActionBarFrame"},
    player={"PlayerFrame"},
    xp={"MainStatusTrackingBarContainer","SecondaryStatusTrackingBarContainer","StatusTrackingBarManager",
        "MainMenuExpBar","ReputationWatchBar"},
    auras={"BuffFrame","DebuffFrame","TemporaryEnchantFrame"},
    -- (Home draws the swing timers: the game's own are kept see-through on
    -- every page, not only while Home is up)
    swing={"SwingTimerMainHandFrame","SwingTimerOffHandFrame","SwingTimerRangedFrame"},
    -- (the pet card shows your pet)
    pet={"PetFrame"},
    -- (the minimap: only while it isn't docked on Home, where it's shown)
    minimap={"MinimapCluster"},
    -- the game's windows that have a page on the second screen (kept open,
    -- since closing one ends the talk with the NPC - only see-through)
    vendor={"MerchantFrame"},
    trainer={"ClassTrainerFrame","TrainerFrame"},
    talk={"GossipFrame","QuestFrame"},
    mail={"MailFrame","OpenMailFrame"},
    trade={"TradeFrame"},
    flights={"TaxiFrame","FlightMapFrame"},
    loot={"LootFrame"},
    auction={"AuctionHouseFrame","AuctionFrame"},
    professions={"ProfessionsFrame","TradeSkillFrame","CraftFrame"},
    books={"SpellBookFrame","PlayerSpellsFrame","TalentFrame","PlayerTalentFrame","ClassTalentFrame"},
    -- popups the Rolls and Group cards answer
    rolls={"GroupLootContainer","GroupLootFrame1","GroupLootFrame2","GroupLootFrame3","GroupLootFrame4"},
    requests={"ReadyCheckFrame","StaticPopup1","StaticPopup2","StaticPopup3","StaticPopup4"},
    -- frames the second screen shows too, off unless chosen
    target={"TargetFrame","TargetFrameToT","FocusFrame"},
    party={"PartyFrame","PartyMemberFrame1","PartyMemberFrame2","PartyMemberFrame3","PartyMemberFrame4","CompactPartyFrame"},
    raid={"CompactRaidFrameContainer","CompactRaidFrameManager"},
    chat={"GeneralDockManager","ChatFrameMenuButton","ChatFrameChannelButton","QuickJoinToastButton",
        "ChatFrameToggleVoiceDeafenButton","ChatFrameToggleVoiceMuteButton"},
    tracker={"ObjectiveTrackerFrame","QuestWatchFrame","WatchFrame","QuestTimerFrame"},
}
for i=1,10 do
    GROUPS.chat[#GROUPS.chat+1]="ChatFrame"..i
    GROUPS.chat[#GROUPS.chat+1]="ChatFrame"..i.."Tab"
    GROUPS.chat[#GROUPS.chat+1]="ChatFrame"..i.."ButtonFrame"
end
local ORDER={"pad","player","xp","auras","swing","pet","minimap",
    "vendor","trainer","talk","mail","trade","flights","loot","auction","professions","books","rolls","requests",
    "target","party","raid","chat","tracker"}
-- (these start shown; the rest start hidden)
local DEFAULT_SHOWN={target=true,party=true,raid=true,chat=true,tracker=true}
-- the popups the Group card answers; other popups (deleting an item...) stay
local REQUESTS={PARTY_INVITE=true,PARTY_INVITE_XREALM=true,CONFIRM_SUMMON=true,CONFIRM_SUMMON_SCENARIO=true,
    CONFIRM_SUMMON_STARTING_AREA=true,RESURRECT=true,RESURRECT_NO_SICKNESS=true,RESURRECT_NO_TIMER=true}
-- a frame hidden only some of the time
local FRAMEWHEN={}
for i=1,4 do FRAMEWHEN["StaticPopup"..i]=function(f) local ok,w=pcall(function() return f.which end) return ok and REQUESTS[w] end end
local NAMES={pad="the game's controller bar",player="the player frame",xp="the XP / reputation bar",auras="buffs and debuffs",
    swing="the game's swing timers",pet="the pet frame",minimap="the minimap (while it isn't on Home)",
    vendor="the vendor window",trainer="the trainer window",talk="NPC chat and quest windows",mail="the mailbox",
    trade="the trade window",flights="the flight map",loot="the loot window",auction="the auction house",professions="the profession window",
    books="the spellbook and talents",rolls="the loot roll popups",requests="invite, ready check, summon and resurrect popups",
    target="the target frame",party="the party frames",raid="the raid frames",chat="the chat window",tracker="the quest tracker"}
-- a group that's hidden only some of the time
-- the game's chat box, while it's open for typing
local function chatTyping()
    local get=ChatFrameUtil and ChatFrameUtil.GetActiveWindow or ChatEdit_GetActiveWindow
    if get then
        local ok,on=pcall(function() local e=get() return e and e:IsShown() end)
        if ok and on then return true end
    end
    for i=1,10 do
        local e=_G["ChatFrame"..i.."EditBox"]
        local ok,on=pcall(function() return e and e:IsShown() and e:HasFocus() end)
        if ok and on then return true end
    end
    return false
end
local function cardSide(k) local c=C.db and C.db.cards return not c or c[k]~="off" end
local WHEN={minimap=function() return not (C.nativeMinimapActive and C.nativeMinimapActive()) end,
    -- (only while the card that answers them is on)
    rolls=function() return cardSide("rolls") end,
    requests=function() return cardSide("group") end,
    -- (the chat box stays visible while you type)
    chat=function() return not chatTyping() end}

local function settings()
    C.db.hideGame=C.db.hideGame or {}
    local h=C.db.hideGame
    for _,g in ipairs(ORDER) do if h[g]==nil then h[g]=not DEFAULT_SHOWN[g] end end
    return h
end
-- frame -> its group; the alpha the game last asked for (given back when shown again)
local owner,gameAlpha,busy,hooked,names={},{},{},{},{}
local redirectingBooks={}
-- (window mode, one screen: the game's frames all stay as they are)
local function oneScreen() return C.windowMode and C.windowMode() end
local function redirectWindow(group)
    local dashboard=C.dashboard and C.dashboard()
    return C.db and C.db.enabled and dashboard and dashboard:IsVisible()
        and not oneScreen() and settings()[group]
end
function C.redirectBooks()
    return redirectWindow("books")
end
-- Native sessions still supply crafting and flight data.
local function companionCrafting()
    return C.professionsOwnNative and C.professionsOwnNative() and redirectWindow("professions")
end
local function companionFlights()
    return redirectWindow("flights") and C.flightsOwnNative and C.flightsOwnNative()
end
local handoffs={}
local windowInput={professions={},flights={},trainer={}}
local windowAlpha={professions={},flights={},trainer={}}
local windowBuffer={professions={},flights={},trainer={}}
local windowChildAlpha={professions={},flights={},trainer={}}
local REDIRECT_INPUT={books=true,professions=true,flights=true,trainer=true}
local mouseMethods={
    {"IsMouseClickEnabled","SetMouseClickEnabled"},
    {"IsMouseMotionEnabled","SetMouseMotionEnabled"},
    {"IsMouseWheelEnabled","EnableMouseWheel"},
}
local function muteWindowMouse(frame,input,ignoreAlpha,frameBuffer,childAlpha,isRoot)
    if (frame.IsForbidden and frame:IsForbidden()) or not frame:IsVisible() then return end
    for _,methods in ipairs(mouseMethods) do
        local get,set=frame[methods[1]],frame[methods[2]]
        if get and set then
            local ok,enabled=pcall(get,frame)
            if ok and enabled and pcall(set,frame,false) then
                local restore=input[frame] or {}
                restore[set]=true
                input[frame]=restore
            end
        end
    end
    if ignoreAlpha and frame.IsIgnoringParentAlpha and frame.SetIgnoreParentAlpha then
        local ok,ig=pcall(frame.IsIgnoringParentAlpha,frame)
        if ok and ig and pcall(frame.SetIgnoreParentAlpha,frame,false) then ignoreAlpha[frame]=true end
    end
    if frameBuffer and frame.IsFrameBuffer and frame.SetIsFrameBuffer then
        local ok,buf=pcall(frame.IsFrameBuffer,frame)
        if ok and buf==true and pcall(frame.SetIsFrameBuffer,frame,false) then frameBuffer[frame]=true end
    end
    if not isRoot and childAlpha and frame.GetAlpha and frame.SetAlpha then
        local ok,a=pcall(frame.GetAlpha,frame)
        a=ok and (C.number and C.number(a) or (type(a)=="number" and a or nil))
        if a and a>0 and pcall(frame.SetAlpha,frame,0) then childAlpha[frame]=a end
    end
    if (ignoreAlpha or childAlpha) and frame.GetRegions then
        for _,r in ipairs({frame:GetRegions()}) do
            if ignoreAlpha and r.IsIgnoringParentAlpha and r.SetIgnoreParentAlpha then
                local ok,ig=pcall(r.IsIgnoringParentAlpha,r)
                if ok and ig and pcall(r.SetIgnoreParentAlpha,r,false) then ignoreAlpha[r]=true end
            end
            if childAlpha and r.GetAlpha and r.SetAlpha then
                local ok,a=pcall(r.GetAlpha,r)
                a=ok and (C.number and C.number(a) or (type(a)=="number" and a or nil))
                if a and a>0 and pcall(r.SetAlpha,r,0) then childAlpha[r]=a end
            end
        end
    end
    if frame.GetChildren then
        for _,child in ipairs({frame:GetChildren()}) do
            muteWindowMouse(child,input,ignoreAlpha,frameBuffer,childAlpha,false)
        end
    end
end
local function syncWindowInput(group,active)
    local input,ignoreAlpha,frameBuffer,childAlpha=windowInput[group],windowAlpha[group],windowBuffer[group],windowChildAlpha[group]
    if not input or (InCombatLockdown and InCombatLockdown()) then return end
    local anyShown=false
    if active then
        for _,name in ipairs(GROUPS[group]) do
            local f=_G[name]
            if f and f:IsVisible() then anyShown=true break end
        end
    end
    if active and anyShown then
        for _,name in ipairs(GROUPS[group]) do
            local f=_G[name]
            if f and f:IsVisible() then muteWindowMouse(f,input,ignoreAlpha,frameBuffer,childAlpha,true) end
        end
    else
        for frame,methods in pairs(input) do
            for set in pairs(methods) do pcall(set,frame,true) end
            input[frame]=nil
        end
        for obj in pairs(ignoreAlpha or {}) do
            pcall(obj.SetIgnoreParentAlpha,obj,true)
            ignoreAlpha[obj]=nil
        end
        for frame in pairs(frameBuffer or {}) do
            pcall(frame.SetIsFrameBuffer,frame,true)
            frameBuffer[frame]=nil
        end
        for obj,a in pairs(childAlpha or {}) do
            pcall(obj.SetAlpha,obj,a)
            childAlpha[obj]=nil
        end
    end
end
local function wanted(f)
    local g=owner[f]
    if g=="books" then return redirectingBooks[f] and C.redirectBooks() end
    if g=="professions" or g=="flights" then
        if handoffs[g] and redirectWindow(g) then return true end
        if g=="professions" then return companionCrafting() end
        return companionFlights()
    end
    -- (the quest tracker is only ever hidden by choice, so there too)
    -- (the desktop layout replaces some of them)
    if oneScreen() and g~="tracker" and not (C.desktopHides and C.desktopHides(g)) then return false end
    if not (g and C.db and settings()[g]) then return false end
    if WHEN[g] and not WHEN[g]() then return false end
    local fw=FRAMEWHEN[names and names[f] or ""]
    return not fw or fw(f) and true or false
end
local handledTooltips={}
local function hideRedirectedTooltip(tip)
    if InCombatLockdown and InCombatLockdown() then return end
    local frame=tip:GetOwner()
    while frame do
        local group=owner[frame]
        if group and REDIRECT_INPUT[group] and wanted(frame) then
            tip:Hide()
            return
        end
        frame=frame.GetParent and frame:GetParent()
    end
end
local function syncRedirectedTooltips()
    for _,name in ipairs({"GameTooltip","GamepadTooltip"}) do
        local tip=_G[name]
        if tip and tip.GetOwner and tip.HookScript then
            if not handledTooltips[tip] then
                handledTooltips[tip]=true
                tip:HookScript("OnShow",hideRedirectedTooltip)
            end
            if tip:IsShown() then hideRedirectedTooltip(tip) end
        end
    end
end
local syncSmartNav
local function apply(f)
    if busy[f] then return end
    busy[f]=true
    local hidden=wanted(f)
    pcall(f.SetAlpha,f,hidden and 0 or (gameAlpha[f] or 1))
    busy[f]=nil
    local group=owner[f]
    if hidden and group and REDIRECT_INPUT[group] and f:IsShown() then
        syncRedirectedTooltips()
        if windowInput[group] then syncWindowInput(group,true) end
    end
    if syncSmartNav and group and group~="tracker" then
        syncSmartNav()
        if hidden and C_Timer and C_Timer.After then C_Timer.After(0,syncSmartNav) end
    end
end
local function take(f,group,name)
    owner[f]=group; names[f]=name
    if not hooked[f] then
        hooked[f]=true
        local ok,a=pcall(f.GetAlpha,f)
        gameAlpha[f]=ok and a or 1
        pcall(hooksecurefunc,f,"SetAlpha",function(self,a)
            if busy[self] then return end
            gameAlpha[self]=a
            if wanted(self) and a~=0 then apply(self) end
        end)
        -- (a popup reused for something else: decided again as it shows)
        if f.HookScript then pcall(f.HookScript,f,"OnShow",function(self) apply(self) end) end
    end
    apply(f)
end
-- Suppress the visual frame immediately while its OnShow hands off to
-- the bottom screen. The usual close still runs after WoW's show stack.
function C.setBookRedirect(frame,on)
    if not (frame and frame.SetAlpha and frame.GetAlpha) then return end
    redirectingBooks[frame]=on and true or nil
    if owner[frame]~="books" then take(frame,"books",frame:GetName())
    else apply(frame) end
end
-- Mute the native window before the deferred lower-screen refresh. A
-- failed or delayed refresh gives the native window back automatically.
function C.beginNativeHandoff(group)
    if not redirectWindow(group) or (InCombatLockdown and InCombatLockdown()) then return end
    local token={}
    handoffs[group]=token
    for _,name in ipairs(GROUPS[group]) do
        local f=_G[name]
        if f and f.SetAlpha and f.GetAlpha then take(f,group,name) end
    end
    C_Timer.After(.5,function()
        if handoffs[group]~=token then return end
        handoffs[group]=nil
        if C.hideGameFrames then C.hideGameFrames() end
    end)
end
function C.finishNativeHandoff(group)
    if handoffs[group] then handoffs[group]=nil end
    if C.hideGameFrames then C.hideGameFrames() end
end
-- Only these pages own sessions that should close on manual tab changes.
function C.ownsDismissibleWindow(page)
    if InCombatLockdown and InCombatLockdown() then return false end
    if page=="flights" then return companionFlights() end
    if page=="professions" then return companionCrafting() end
    return false
end

function C.dismissNativeWindow(group)
    handoffs[group]=nil
    if group=="flights" then
        if CloseTaxiMap then pcall(CloseTaxiMap) end
    elseif group=="professions" then
        if C_TradeSkillUI and C_TradeSkillUI.CloseTradeSkill then pcall(C_TradeSkillUI.CloseTradeSkill)
        elseif CloseTradeSkill then pcall(CloseTradeSkill) end
    end
    if C.hideGameFrames then C.hideGameFrames() end
end

-- The game's chat box keeps its own alpha, so it can be read at once; the
-- window follows with the next look
-- (not in the "im" style, where the box is always up).
local boxOwn={}
local function chatBoxes()
    local get=GetCVar or C_CVar and C_CVar.GetCVar
    local ok,style=pcall(function() return get("chatStyle") end)
    local own=settings().chat and not oneScreen() and not (ok and style=="im")
    for i=1,10 do
        local e=_G["ChatFrame"..i.."EditBox"]
        if type(e)=="table" then
            if e.SetIgnoreParentAlpha and (boxOwn[e] or false)~=own then
                if pcall(e.SetIgnoreParentAlpha,e,own) then boxOwn[e]=own end
            end
        end
    end
end
-- The see-through controller bar (and XP bar) doesn't answer the mouse (or a finger)
-- either: every button in it, also those not up now. Our binds press them by
-- /click, which needs no mouse. Out of combat only; walked again now and
-- then for buttons made later, and given back when the bar is shown.
local barMouse,barAt={},{}
local function muteBar(f,root)
    if f.IsForbidden and f:IsForbidden() then return end
    for _,m in ipairs(mouseMethods) do
        local get,set=f[m[1]],f[m[2]]
        if get and set then
            local ok,on=pcall(get,f)
            if ok and on and pcall(set,f,false) then
                barMouse[root]=barMouse[root] or {}
                barMouse[root][f]=barMouse[root][f] or {}
                barMouse[root][f][set]=true
            end
        end
    end
    if f.GetChildren then for _,child in ipairs({f:GetChildren()}) do muteBar(child,root) end end
end
local function syncBarMouse()
    if InCombatLockdown and InCombatLockdown() then return end
    for f,group in pairs(owner) do
        if group=="pad" or group=="xp" then
            if wanted(f) then
                if not barAt[f] or GetTime()-barAt[f]>=10 then
                    barAt[f]=GetTime()
                    muteBar(f,f)
                end
            elseif barAt[f] then
                barAt[f]=nil
                for frame,sets in pairs(barMouse[f] or {}) do
                    for set in pairs(sets) do pcall(set,frame,true) end
                end
                barMouse[f]=nil
            end
        end
    end
end
local navAlpha,navHooked,navBusy
local function smartNavHidden()
    local gm=_G.GamepadMode and _G.GamepadMode.FrameControlsManager
    local f=type(gm)=="table" and gm.focusedFrame or nil
    while f do
        local g=owner[f]
        if g and g~="tracker" and wanted(f) then return true end
        f=f.GetParent and f:GetParent()
    end
    return false
end
syncSmartNav=function()
    local nav=_G.SmartNavigation
    if not (nav and nav.SetAlpha and nav.GetAlpha) then return end
    if not navHooked then
        navHooked=true
        local ok,a=pcall(nav.GetAlpha,nav)
        navAlpha=ok and a or 1
        pcall(hooksecurefunc,nav,"SetAlpha",function(_,a)
            if navBusy then return end
            navAlpha=a
            if smartNavHidden() and a~=0 then syncSmartNav() end
        end)
        if nav.HookScript then pcall(nav.HookScript,nav,"OnShow",function() syncSmartNav() end) end
    end
    if navBusy then return end
    navBusy=true
    pcall(nav.SetAlpha,nav,smartNavHidden() and 0 or (navAlpha or 1))
    navBusy=false
end
local function scan()
    if not C.db then return end
    settings()
    chatBoxes()
    for group,names in pairs(GROUPS) do
        for _,name in ipairs(names) do
            local f=_G[name]
            if type(f)=="table" and f.SetAlpha and f.GetAlpha then take(f,group,name) end
        end
    end
    syncWindowInput("professions",companionCrafting())
    syncWindowInput("flights",companionFlights())
    syncWindowInput("trainer",redirectWindow("trainer"))
    syncBarMouse()
    syncSmartNav()
end
-- frames that load later (the controller bar, the status bars) are taken
-- up when they appear
local watch=CreateFrame("Frame")
watch:RegisterEvent("PLAYER_LOGIN")
watch:RegisterEvent("ADDON_LOADED")
watch:RegisterEvent("PLAYER_ENTERING_WORLD")
watch:SetScript("OnEvent",function(_,event)
    if event=="ADDON_LOADED" then scan()
    else C_Timer.After(.2,scan) end
end)
-- The minimap's player arrow, quest arrow and area markers are drawn by
-- the game whatever the alpha, so while it's hidden (and not docked on
-- Home) the minimap itself is also hidden, out of combat; shown again
-- before Home docks it, or when the setting is off.
local hidMap=false
local function syncMinimap()
    local m=_G.Minimap
    if not (C.db and m and m.Hide) or (InCombatLockdown and InCombatLockdown()) then return end
    local want=settings().minimap and WHEN.minimap() and not oneScreen()
    if want and m:IsShown() then
        if pcall(m.Hide,m) then hidMap=true end
    elseif not want and hidMap then
        pcall(m.Show,m); hidMap=false
    end
end
-- Shown for a moment so the game brings it up to date (the maps ask it
-- whether you're indoors), then hidden again.
function C.peekMinimap(read)
    local m=_G.Minimap
    if not (hidMap and m and C_Timer) or (InCombatLockdown and InCombatLockdown()) then return end
    if not pcall(m.Show,m) then return end
    C_Timer.After(.1,function() read(); syncMinimap() end)
    return true
end
function C.minimapRelease()
    local m=_G.Minimap
    if hidMap and m and not (InCombatLockdown and InCombatLockdown()) then pcall(m.Show,m); hidMap=false end
end
-- A see-through quest tracker would still take the mouse, so out of
-- combat it's hidden as well (in combat it stays see-through).
local hidTracker={}
local function syncTracker()
    if not C.db or (InCombatLockdown and InCombatLockdown()) then return end
    local want=settings().tracker
    for _,name in ipairs(GROUPS.tracker) do
        local f=_G[name]
        if type(f)=="table" and f.Hide and f.IsShown then
            if want and f:IsShown() then
                if pcall(f.Hide,f) then hidTracker[f]=true end
            elseif not want and hidTracker[f] then
                pcall(f.Show,f); hidTracker[f]=nil
            end
        end
    end
end
-- Other swing displays the game draws (the controller UI's ring): any
-- named frame with "Swing" in its name joins the swing group; looked for
-- now and then, not every scan.
local lookAt=0
local function findSwing()
    if not EnumerateFrames then return end
    local seen={}
    for _,n in ipairs(GROUPS.swing) do seen[n]=true end
    local f=EnumerateFrames()
    while f do
        local ok,name=pcall(f.GetName,f)
        if ok and type(name)=="string" and name:find("Swing") and not name:find("^Thor") and not seen[name] then
            seen[name]=true
            GROUPS.swing[#GROUPS.swing+1]=name
        end
        f=EnumerateFrames(f)
    end
end
C.hideGameFrames=function() scan(); syncTracker() end
local wait=0
watch:SetScript("OnUpdate",function(_,dt)
    wait=wait-dt
    if wait>0 then return end
    -- (often enough to catch the minimap leaving Home's dock)
    wait=.5
    lookAt=lookAt-1
    if lookAt<=0 then lookAt=20; pcall(findSwing) end
    scan()
    syncMinimap()
    syncTracker()
end)
-- /thorcompanion frames <text>: named frames containing <text>, shown or not, to the log
function C.framesLog(text)
    ThorCompanionAccountDB=ThorCompanionAccountDB or {}
    local log={}; ThorCompanionAccountDB.log=log
    local function say(t)
        log[#log+1]=t
        if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cff7fd4f5ThorCompanion|r "..t) end
    end
    text=(text or ""):lower()
    say("frames '"..text.."' "..date("%Y-%m-%d %H:%M:%S"))
    local f=EnumerateFrames and EnumerateFrames()
    while f do
        local ok,name=pcall(f.GetName,f)
        if ok and type(name)=="string" and name:lower():find(text,1,true) then
            local okS,shown=pcall(f.IsVisible,f)
            local okA,a=pcall(f.GetAlpha,f)
            local okP,p=pcall(function() local x=f:GetParent() return x and x:GetName() end)
            say(("%s visible=%s alpha=%s parent=%s"):format(name,tostring(okS and shown),tostring(okA and a),tostring(okP and p)))
        end
        f=EnumerateFrames(f)
    end
    say("swing group: "..table.concat(GROUPS.swing,", "))
end

function C.hideCommand(arg)
    local group,state=(arg or ""):lower():match("^(%S*)%s*(%S*)$")
    local h=settings()
    if GROUPS[group] and (state=="on" or state=="off") then
        h[group]=state=="on"
        scan(); syncMinimap(); syncTracker()
        print("|cff66ccffThorCompanion|r: "..NAMES[group]..(h[group] and " hidden" or " shown"))
        return
    end
    local parts={}
    for _,g in ipairs(ORDER) do parts[#parts+1]=g.."="..(h[g] and "hidden" or "shown") end
    print("|cff66ccffThorCompanion|r: "..table.concat(parts,"  ").."   (/thorcompanion hide <"..table.concat(ORDER,"|").."> on|off)")
end
