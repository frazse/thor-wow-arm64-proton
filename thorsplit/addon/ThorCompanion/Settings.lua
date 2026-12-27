-- Settings tab: what goes where, by tapping. Cards on the pad panel
-- (alone and in a group), the game's frames hidden on the main screen,
-- and which cast bar to use. (Binds keep their own tab for now.)
local _,C=...
local settings={}
local LABELW,PILLW,ROWH=104,66,24

local function combat() return InCombatLockdown and InCombatLockdown() end
local SIDE={{"none","None"},{"pet","Pet"},{"party","Party"},{"target","Target"},{"cooldowns","Cooldowns"},
    {"status","Status"},{"buffs","Buffs"},{"tick","Tick"},{"totems","Totems"},{"dungeon","Dungeon"},{"nearby","Nearby"}}
local CARDS=SIDE
local GROUPCARDS={{"same","Same"}}
for _,c in ipairs(SIDE) do GROUPCARDS[#GROUPCARDS+1]=c end
local MIDDLE={{"none","None"},{"target","Target"},{"cooldowns","Cooldowns"},{"raid","Raid"},{"status","Status"},{"buffs","Buffs"},{"dungeon","Dungeon"}}
local HIDES={{"pad","Controller bar"},{"player","Player frame"},{"xp","XP bar"},{"auras","Buffs"},
    {"pet","Pet frame"},{"swing","Swing timers"},{"minimap","Minimap"}}

local function cardsDb()
    C.db.cards=C.db.cards or {left="pet",right="target",center="none"}
    return C.db.cards
end
-- each row: a label and its pills; get() the value, set(v) to change it
local ROWS={
    {label="Theme",choices={{"cool","Thor"},{"warm","Warcraft"}},
        get=function() return C.db.theme or "cool" end,set=C.setTheme},
    {head="Cards on the pad panel"},
    {label="Left",choices=CARDS,get=function() return cardsDb().left or "none" end,set=function(v) cardsDb().left=v end},
    {label="Left in a group",choices=GROUPCARDS,get=function() return cardsDb().leftGroup or "same" end,set=function(v) cardsDb().leftGroup=v~="same" and v or nil end},
    {label="Right",choices=CARDS,get=function() return cardsDb().right or "none" end,set=function(v) cardsDb().right=v end},
    {label="Right in a group",choices=GROUPCARDS,get=function() return cardsDb().rightGroup or "same" end,set=function(v) cardsDb().rightGroup=v~="same" and v or nil end},
    {label="Middle",choices=MIDDLE,get=function() return cardsDb().center or "none" end,set=function(v) cardsDb().center=v end},
    {label="Loot rolls",choices={{"right","Right"},{"left","Left"},{"off","Off"}},get=function() return cardsDb().rolls or "right" end,set=function(v) cardsDb().rolls=v end},
    {label="Group requests",choices={{"right","Right"},{"left","Left"},{"off","Off"}},get=function() return cardsDb().group or "right" end,set=function(v) cardsDb().group=v end},
    {label="Chat",choices={{"right","Right"},{"left","Left"},{"middle","Middle"},{"off","Off"}},
        get=function() local c=cardsDb().chat return c and c.side or "right" end,
        set=function(v) local d=cardsDb(); d.chat=d.chat or {side="right",whisper=true,party=true,raid=true,guild=false}; d.chat.side=v end},
    {label="Touch keyboard",choices={{"auto","Auto"},{"on","On"},{"off","Off"}},
        get=function() local k=C.db.keyboard if k==nil then return "auto" end return k and "on" or "off" end,
        set=function(v) if v=="auto" then C.db.keyboard=nil else C.db.keyboard=v=="on" end end},
    {label="Chat shows",toggles={{"whisper","Whispers"},{"party","Party"},{"raid","Raid"},{"guild","Guild"}},
        get=function(k) local c=cardsDb().chat if not c then return k~="guild" end return c[k] and true or false end,
        set=function(k) local d=cardsDb(); d.chat=d.chat or {side="right",whisper=true,party=true,raid=true,guild=false}; d.chat[k]=not d.chat[k] end},
}
-- Main screen: what the game still draws up there. A lit pill is hidden.
local function hideGet(k) return C.db.hideGame and C.db.hideGame[k] and true or false end
local function hideSet(k)
    C.db.hideGame=C.db.hideGame or {}
    C.db.hideGame[k]=not C.db.hideGame[k]
    if C.hideGameFrames then C.hideGameFrames() end
end
local SCREENROWS={
    {head="Hide on the main screen (lit = hidden)"},
    {label="Always",toggles=HIDES,get=hideGet,set=hideSet},
    {label="Windows",toggles={{"vendor","Vendor"},{"trainer","Trainer"},{"talk","NPC & quests"},{"mail","Mail"},
        {"trade","Trade"},{"flights","Flights"},{"loot","Loot"},{"auction","Auction"},{"professions","Professions"},{"books","Spells & talents"}},get=hideGet,set=hideSet},
    {label="Popups",toggles={{"rolls","Loot rolls"},{"requests","Invites etc."}},get=hideGet,set=hideSet},
    {label="Frames",toggles={{"target","Target"},{"party","Party"},{"raid","Raid"},{"chat","Chat"},{"tracker","Quest tracker"}},get=hideGet,set=hideSet},
    {label="Cast bar",choices={{"ours","Home's"},{"game","The game's"}},get=function() return C.db.gameCastbar=="show" and "game" or "ours" end,
        set=function(v) C.db.gameCastbar=v=="game" and "show" or nil; if C.syncGameCastbar then C.syncGameCastbar() end end},
}

function settings:build(frame)
    -- General | Binds
    self.view="general"
    self.tabs={}
    for i,v in ipairs({{"general","General"},{"screen","Main screen"},{"binds","Binds"}}) do
        local b,bg,lab=C.button(frame,v[2],100,26,function() self.view=v[1]; C.refresh() end)
        -- (up in the page's header, left of Hide)
        -- (left of Polestar's logo in the corner)
        b:SetPoint("BOTTOMRIGHT",frame,"TOPRIGHT",-(3-i)*104-50,14)
        lab:SetFont(STANDARD_TEXT_FONT,13,"")
        self.tabs[v[1]]=bg
    end
    -- (both views also use the strip below the page: no Prev / Next here)
    self.general=CreateFrame("Frame",nil,frame)
    self.general:SetPoint("TOPLEFT"); self.general:SetPoint("BOTTOMRIGHT",0,-36)
    self.bindsFrame=CreateFrame("Frame",nil,frame)
    self.bindsFrame:SetPoint("TOPLEFT",0,0); self.bindsFrame:SetPoint("BOTTOMRIGHT",0,-36)
    if C.bindsPanel then C.bindsPanel.frame=self.bindsFrame; C.bindsPanel:build(self.bindsFrame) end
    self.screen=CreateFrame("Frame",nil,frame)
    self.screen:SetPoint("TOPLEFT"); self.screen:SetPoint("BOTTOMRIGHT",0,-36)
    self.rows={}
    self.status=self:rowsIn(self.general,ROWS)
    self.screenStatus=self:rowsIn(self.screen,SCREENROWS)
end
function settings:rowsIn(frame,list)
    local y=0
    for _,r in ipairs(list) do
        if r.head then
            local t=C.label(frame,14,{.85,.71,.35})
            t:SetPoint("TOPLEFT",2,-y-6)
            t:SetText(r.head)
            y=y+22
        else
            local t=C.label(frame,13,{.78,.83,.88})
            t:SetPoint("TOPLEFT",4,-y-8); t:SetWidth(LABELW-8); t:SetJustifyH("LEFT")
            t:SetText(r.label)
            local items=r.choices or r.toggles
            local w=r.toggles and 108 or PILLW
            -- (as many pills as fit on a line; the rest on the next)
            local perLine=math.max(1,math.floor((576-LABELW)/w))
            r.pills={}
            for i,c in ipairs(items) do
                local b,bg,lab=C.button(frame,c[2],w-4,ROWH-6,function()
                    if combat() and r.choices and list==ROWS then self.msg="Leave combat to move cards." C.refresh() return end
                    r.set(c[1]); self.msg=nil; C.refresh()
                end)
                local line=math.floor((i-1)/perLine)
                b:SetPoint("TOPLEFT",LABELW+((i-1)%perLine)*w,-y-2-line*(ROWH-2))
                lab:SetFont(STANDARD_TEXT_FONT,11,"")
                r.pills[i]={bg=bg,key=c[1]}
            end
            y=y+(ROWH-2)*math.ceil(#items/perLine)+4
            self.rows[#self.rows+1]=r
        end
    end
    local st=C.label(frame,12,{.75,.8,.84})
    st:SetPoint("TOPLEFT",4,-y-10); st:SetWidth(560); st:SetJustifyH("LEFT")
    return st
end
function settings:refresh()
    for k,bg in pairs(self.tabs) do
        if k==self.view then C.chrome(bg,"active") else C.chrome(bg,"button") end
    end
    local binds=self.view=="binds"
    self.general:SetShown(self.view=="general"); self.screen:SetShown(self.view=="screen"); self.bindsFrame:SetShown(binds)
    if binds then
        if C.bindsPanel then C.bindsPanel:refresh() end
        return
    end
    for _,r in ipairs(self.rows) do
        for _,p in ipairs(r.pills) do
            local on
            if r.toggles then on=r.get(p.key) else on=r.get()==p.key end
            if on then C.chrome(p.bg,"active") else C.chrome(p.bg,"button") end
        end
    end
    self.status:SetText(self.msg or "Cards show only while they have something to show. The middle card sets the side cards aside. Raid fits only in the middle.")
    self.screenStatus:SetText(self.msg or "Hidden frames are only made see-through: the game keeps running them. Windows stay open while their page is up.")
end
C.settingsPanel=settings
C.register("settings","Settings",settings)
