-- Settings tab: what goes where, by tapping. Cards on the pad panel
-- (alone and in a group), the game's frames hidden on the main screen,
-- and which cast bar to use. (Binds keep their own tab for now.)
local _,C=...
local settings={}
local LABELW,PILLW,ROWH=118,72,30

local function combat() return InCombatLockdown and InCombatLockdown() end
local CARDS={{"none","None"},{"pet","Pet"},{"party","Party"},{"target","Target"},{"cooldowns","Cooldowns"}}
local GROUPCARDS={{"same","Same"},{"none","None"},{"pet","Pet"},{"party","Party"},{"target","Target"},{"cooldowns","Cooldowns"}}
local MIDDLE={{"none","None"},{"target","Target"},{"cooldowns","Cooldowns"},{"raid","Raid"}}
local HIDES={{"pad","Controller bar"},{"player","Player frame"},{"xp","XP bar"},{"auras","Buffs"}}

local function cardsDb()
    C.db.cards=C.db.cards or {left="pet",right="target",center="none"}
    return C.db.cards
end
-- each row: a label and its pills; get() the value, set(v) to change it
local ROWS={
    {head="Cards on the pad panel"},
    {label="Left",choices=CARDS,get=function() return cardsDb().left or "none" end,set=function(v) cardsDb().left=v end},
    {label="Left in a group",choices=GROUPCARDS,get=function() return cardsDb().leftGroup or "same" end,set=function(v) cardsDb().leftGroup=v~="same" and v or nil end},
    {label="Right",choices=CARDS,get=function() return cardsDb().right or "none" end,set=function(v) cardsDb().right=v end},
    {label="Right in a group",choices=GROUPCARDS,get=function() return cardsDb().rightGroup or "same" end,set=function(v) cardsDb().rightGroup=v~="same" and v or nil end},
    {label="Middle",choices=MIDDLE,get=function() return cardsDb().center or "none" end,set=function(v) cardsDb().center=v end},
    {head="Hide on the main screen"},
    {label="Hide",toggles=HIDES,get=function(k) return C.db.hideGame and C.db.hideGame[k]~=false end,
        set=function(k) C.db.hideGame=C.db.hideGame or {}; C.db.hideGame[k]=not (C.db.hideGame[k]~=false); if C.hideGameFrames then C.hideGameFrames() end end},
    {head="Cast bar"},
    {label="Use",choices={{"ours","Home's"},{"game","The game's"}},get=function() return C.db.gameCastbar=="show" and "game" or "ours" end,
        set=function(v) C.db.gameCastbar=v=="game" and "show" or nil; if C.syncGameCastbar then C.syncGameCastbar() end end},
}

function settings:build(frame)
    -- General | Binds
    self.view="general"
    self.tabs={}
    for i,v in ipairs({{"general","General"},{"binds","Binds"}}) do
        local b,bg,lab=C.button(frame,v[2],100,26,function() self.view=v[1]; C.refresh() end)
        b:SetPoint("TOPRIGHT",-(2-i)*104,0)
        lab:SetFont(STANDARD_TEXT_FONT,13,"")
        self.tabs[v[1]]=bg
    end
    self.general=CreateFrame("Frame",nil,frame); self.general:SetAllPoints(frame)
    self.bindsFrame=CreateFrame("Frame",nil,frame)
    self.bindsFrame:SetPoint("TOPLEFT",0,-32); self.bindsFrame:SetPoint("BOTTOMRIGHT")
    if C.bindsPanel then C.bindsPanel.frame=self.bindsFrame; C.bindsPanel:build(self.bindsFrame) end
    frame=self.general
    self.rows={}
    local y=0
    for _,r in ipairs(ROWS) do
        if r.head then
            local t=C.label(frame,14,{.85,.71,.35})
            t:SetPoint("TOPLEFT",2,-y-6)
            t:SetText(r.head)
            y=y+26
        else
            local t=C.label(frame,13,{.78,.83,.88})
            t:SetPoint("TOPLEFT",4,-y-8); t:SetWidth(LABELW-8); t:SetJustifyH("LEFT")
            t:SetText(r.label)
            local items=r.choices or r.toggles
            local w=r.toggles and 108 or PILLW
            r.pills={}
            for i,c in ipairs(items) do
                local b,bg,lab=C.button(frame,c[2],w-4,ROWH-4,function()
                    if combat() and r.choices then self.msg="Leave combat to move cards." C.refresh() return end
                    r.set(c[1]); self.msg=nil; C.refresh()
                end)
                b:SetPoint("TOPLEFT",LABELW+(i-1)*w,-y-2)
                lab:SetFont(STANDARD_TEXT_FONT,12,"")
                r.pills[i]={bg=bg,key=c[1]}
            end
            y=y+ROWH+2
            self.rows[#self.rows+1]=r
        end
    end
    self.status=C.label(frame,12,{.75,.8,.84})
    self.status:SetPoint("TOPLEFT",4,-y-10); self.status:SetWidth(560); self.status:SetJustifyH("LEFT")
end
function settings:refresh()
    for k,bg in pairs(self.tabs) do
        if k==self.view then bg:SetColorTexture(.13,.27,.35,1) else bg:SetColorTexture(.105,.13,.16,1) end
    end
    local binds=self.view=="binds"
    self.general:SetShown(not binds); self.bindsFrame:SetShown(binds)
    if binds then
        if C.bindsPanel then C.bindsPanel:refresh() end
        return
    end
    for _,r in ipairs(self.rows) do
        for _,p in ipairs(r.pills) do
            local on
            if r.toggles then on=r.get(p.key) else on=r.get()==p.key end
            if on then p.bg:SetColorTexture(.13,.27,.35,1) else p.bg:SetColorTexture(.105,.13,.16,1) end
        end
    end
    self.status:SetText(self.msg or "Cards show only while they have something to show. The middle card sets the side cards aside. Raid fits only in the middle.")
end
C.register("settings","Settings",settings)
