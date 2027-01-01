-- Chat page: everything said around you, kept for the session (the last
-- 300 lines), with a filter per kind - whispers, party / raid, guild, say /
-- yell, the numbered channels (General, Trade, LookingForGroup...) and the
-- game's system lines. Drag (or turn the wheel) to scroll; it follows the
-- newest line unless you've scrolled back. Tap a line to whisper its
-- sender; the buttons open a line to type in on the main screen for Reply / Say / Party / Guild / Whisper. The Chat
-- card (Cards.lua) stays the alert for new whispers and party lines.
local _, C = ...
local page={filter="all",lines={},offset=0,follow=true}
local MAXLINES=300
local KIND={
    WHISPER="whisper",WHISPER_INFORM="whisper",BN_WHISPER="whisper",BN_WHISPER_INFORM="whisper",
    PARTY="party",PARTY_LEADER="party",RAID="party",RAID_LEADER="party",RAID_WARNING="party",
    INSTANCE_CHAT="party",INSTANCE_CHAT_LEADER="party",
    GUILD="guild",OFFICER="guild",
    SAY="say",YELL="say",EMOTE="say",TEXT_EMOTE="say",
    MONSTER_SAY="say",MONSTER_YELL="say",MONSTER_EMOTE="say",MONSTER_WHISPER="say",MONSTER_PARTY="say",
    RAID_BOSS_EMOTE="say",RAID_BOSS_WHISPER="say",
    CHANNEL="channel",
    SYSTEM="system",
}
local COLOR={
    WHISPER={1,.5,1},WHISPER_INFORM={1,.5,1},BN_WHISPER={.25,.78,.92},BN_WHISPER_INFORM={.25,.78,.92},
    PARTY={.67,.67,1},PARTY_LEADER={.46,.78,1},RAID={1,.5,0},RAID_LEADER={1,.28,.04},RAID_WARNING={1,.28,0},
    INSTANCE_CHAT={1,.5,0},INSTANCE_CHAT_LEADER={1,.28,.04},GUILD={.25,1,.25},OFFICER={.25,.75,.25},
    SAY={1,1,1},YELL={1,.25,.25},EMOTE={1,.5,.25},TEXT_EMOTE={1,.5,.25},CHANNEL={1,.75,.75},SYSTEM={1,1,0},
    MONSTER_SAY={1,1,.62},MONSTER_YELL={1,.25,.25},MONSTER_EMOTE={1,.5,.25},MONSTER_WHISPER={1,.71,.92},MONSTER_PARTY={.67,.67,1},
    RAID_BOSS_EMOTE={1,.87,0},RAID_BOSS_WHISPER={1,.87,0},
}
local TAG={WHISPER="From",WHISPER_INFORM="To",BN_WHISPER="From",BN_WHISPER_INFORM="To",PARTY="Party",PARTY_LEADER="Party",
    RAID="Raid",RAID_LEADER="Raid",RAID_WARNING="Warning",INSTANCE_CHAT="Instance",INSTANCE_CHAT_LEADER="Instance",
    GUILD="Guild",OFFICER="Officer",YELL="Yell",MONSTER_YELL="Yell",MONSTER_WHISPER="Whispers"}
local FILTERS={{"all","All"},{"whisper","Whisper"},{"party","Group"},{"guild","Guild"},{"say","Say"},{"channel","Channels"},{"system","System"}}

local peers={} -- name shown -> the full name, or a Battle.net friend's id
local function readable(v) return C.readable(v) and v end
local function short(name)
    local ok,n=pcall(function() return Ambiguate and Ambiguate(name,"short") or name end)
    return ok and n or name
end
-- (links stay as their names; textures go)
local function clean(s)
    return (tostring(s):gsub("|T.-|t",""):gsub("|A.-|a",""))
end
local function add(event,msg,author,_,channelName)
    local key=event:gsub("^CHAT_MSG_","")
    local kind=KIND[key]
    if not kind then return end
    local who=readable(author) and short(author) or nil
    local text=readable(msg) and clean(msg) or "(hidden by the game)"
    local tag=TAG[key]
    local npc=key:find("^MONSTER_") or key:find("^RAID_BOSS_")
    -- (an NPC's emote has its name in the words: "%s attempts to run away")
    if npc and text:find("%%s") then text=text:gsub("%%s",function() return who or "Someone" end); who=nil end
    if key=="CHANNEL" then
        local ch=readable(channelName)
        -- "2. Trade - City" -> "Trade"
        tag=ch and (ch:match("^%d+%.%s*([^%-]+)") or ch):gsub("%s+$","") or "Channel"
    end
    local mine=key:find("INFORM") or (who and who==UnitName("player"))
    local line={kind=kind,key=key,who=who,npc=npc and true or nil,text=text,tag=tag,mine=mine and true or false,at=date("%H:%M"),
        color=COLOR[key] or {1,1,1}}
    local list=page.lines
    list[#list+1]=line
    if #list>MAXLINES then table.remove(list,1) end
    if kind=="whisper" and who and not key:find("INFORM") then page.lastWhisper=who end
    page.dirty=true
    if page.frame and page.frame:IsVisible() then C.refresh() end
end
do
    local ev=CreateFrame("Frame")
    for key in pairs(KIND) do pcall(ev.RegisterEvent,ev,"CHAT_MSG_"..key) end
    ev:SetScript("OnEvent",function(_,event,msg,author,lang,channelName,...)
        page.heard=(page.heard or 0)+1
        -- (an error is shown in the status line, not lost)
        local ok,err=pcall(add,event,msg,author,lang,channelName)
        -- (who a reply goes to: the full name, or the Battle.net friend)
        if C.readable(author) and type(author)=="string" and KIND[event:gsub("^CHAT_MSG_","")]=="whisper" then
            local id=select(9,...)
            if event:find("BN_") then
                if C.readable(id) and type(id)=="number" then peers[short(author)]=id end
            else peers[short(author)]=author end
        end
        if not ok then page.err=C.text(err,"error"); page.dirty=true end
    end)
end
-- Our own line to type in, on the main screen where the game's chat box
-- sits (typing often needs the second screen for the keyboard). The game's
-- box is never opened from here: once an addon has, closing it is blocked
-- ("only available to the Blizzard UI").
local entry={}
local ENTRY={SAY={"Say",COLOR.SAY},PARTY={"Party",COLOR.PARTY},RAID={"Raid",COLOR.RAID},INSTANCE_CHAT={"Instance",COLOR.INSTANCE_CHAT},
    GUILD={"Guild",COLOR.GUILD},WHISPER={"To",COLOR.WHISPER}}
local function note(s) page.note=s; if page.frame and page.frame:IsVisible() then C.refresh() end end
local function entryLabel()
    local e=ENTRY[entry.kind]
    local s=entry.kind=="WHISPER" and (entry.to and "To "..entry.to..":" or "Whisper to (name):") or e[1]..":"
    entry.label:SetText(s); entry.label:SetTextColor(e[2][1],e[2][2],e[2][3])
    entry.box:SetTextColor(e[2][1],e[2][2],e[2][3])
end
local function closeEntry()
    if not (entry.f and entry.f:IsShown()) then return end
    entry.box:SetText(""); entry.box:ClearFocus(); entry.f:Hide()
    C.hideKeyboard()
    note(nil)
end
local function sendEntry()
    local s=(entry.box:GetText() or ""):gsub("^%s+",""):gsub("%s+$","")
    if s=="" then closeEntry() return end
    if entry.kind=="WHISPER" and not entry.to then
        entry.to=s; entry.box:SetText(""); entryLabel(); C.keyboardLabel()
        return
    end
    if s:sub(1,1)=="/" then entry.hint:SetText("Commands only work in the game's own chat (Enter)") return end
    local ok
    local peer=entry.kind=="WHISPER" and peers[entry.to]
    if type(peer)=="number" then
        local send=C_BattleNet and C_BattleNet.SendWhisper or BNSendWhisper
        ok=send and pcall(send,peer,s)
    else
        local send=C_ChatInfo and C_ChatInfo.SendChatMessage or SendChatMessage
        ok=send and pcall(send,s,entry.kind,nil,entry.kind=="WHISPER" and (peer or entry.to) or nil)
    end
    if ok then closeEntry() else entry.hint:SetText("The game didn't take that") end
end
local function buildEntry()
    local f=CreateFrame("Frame",nil,UIParent)
    f:SetFrameStrata("DIALOG"); f:SetSize(440,34); f:Hide()
    C.fill(f,.03,.04,.05,.94)
    entry.f=f
    entry.label=C.label(f,14); entry.label:SetPoint("LEFT",8,0)
    if entry.label.SetWordWrap then entry.label:SetWordWrap(false) end
    entry.hint=C.label(f,11,{.95,.75,.4}); entry.hint:SetPoint("BOTTOMLEFT",f,"TOPLEFT",4,3)
    local b=CreateFrame("EditBox",nil,f)
    b:SetAutoFocus(false); b:SetFont(STANDARD_TEXT_FONT,14,""); b:SetMaxLetters(255); b:SetHeight(24)
    b:SetPoint("LEFT",entry.label,"RIGHT",6,0); b:SetPoint("RIGHT",f,"RIGHT",-8,0)
    b:SetScript("OnEnterPressed",sendEntry)
    b:SetScript("OnEscapePressed",closeEntry)
    b:SetScript("OnTextChanged",function() entry.hint:SetText("") end)
    entry.box=b
    -- the controller: A sends, B closes; not in a fight, where the buttons
    -- stay the game's
    if f.EnableGamePadButton then
        f:SetScript("OnGamePadButtonDown",function(_,key)
            if key=="PAD1" then sendEntry() elseif key=="PAD2" then closeEntry() end
        end)
        f:RegisterEvent("PLAYER_REGEN_DISABLED")
        f:SetScript("OnEvent",function(self) pcall(self.EnableGamePadButton,self,false) end)
    end
end
function C.chatEntry(kind,to)
    if not entry.f then buildEntry() end
    local f=entry.f
    entry.kind,entry.to=kind,to
    entryLabel(); entry.hint:SetText("")
    f:ClearAllPoints()
    local chat=_G.ChatFrame1
    if not (chat and pcall(f.SetPoint,f,"BOTTOMLEFT",chat,"BOTTOMLEFT",0,-22)) then
        f:ClearAllPoints(); f:SetPoint("BOTTOMLEFT",UIParent,"BOTTOMLEFT",80,20)
    end
    if f.EnableGamePadButton then pcall(f.EnableGamePadButton,f,not (InCombatLockdown and InCombatLockdown())) end
    f:Show(); entry.box:SetFocus()
    C.showKeyboard(entry.box,{word="Send",done=sendEntry,close=closeEntry,capital=true,keep=true,
        label=function() return C.text(entry.label:GetText()) end})
    note("Typing on the main screen: Enter sends, Esc or B closes.")
end
function C.chatGroup() C.chatEntry(IsInGroup and LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) and "INSTANCE_CHAT"
    or IsInRaid and IsInRaid() and "RAID" or "PARTY") end

local LIST_TOP,ROWGAP=36,2
function page:build(frame)
    self.frame=frame
    local H=C.PAGE_H or 396
    local wide=C.pageExtra()
    self.rowW=560+wide
    -- (the page is taller than its frame: the buttons sit at the page's own
    -- bottom, the status line between them and the list)
    local drop=H-360
    self.listH=H-LIST_TOP-52
    self.tabs={}
    local w=(576+wide-(#FILTERS-1)*4)/#FILTERS
    for i,f in ipairs(FILTERS) do
        local b,bg,l=C.button(frame,f[2],w,30,function()
            self.filter=f[1]; self.follow=true; self.dirty=true; C.refresh()
        end)
        b:SetPoint("TOPLEFT",(i-1)*(w+4),0)
        l:SetFont(STANDARD_TEXT_FONT,13,"")
        self.tabs[i]={id=f[1],bg=bg}
    end
    local sf=CreateFrame("ScrollFrame",nil,frame)
    sf:SetPoint("TOPLEFT",0,-LIST_TOP); sf:SetSize(568+wide,self.listH)
    C.fill(sf,.06,.075,.09)
    local content=CreateFrame("Frame",nil,sf); content:SetSize(568+wide,self.listH)
    sf:SetScrollChild(content)
    self.scroll,self.content=sf,content
    -- the bar on the right: where you are
    local track=CreateFrame("Frame",nil,frame)
    track:SetPoint("TOPRIGHT",0,-LIST_TOP); track:SetSize(4,self.listH)
    C.fill(track,.12,.13,.15)
    self.thumb=track:CreateTexture(nil,"ARTWORK"); C.chrome(self.thumb,"thumb"); self.thumb:SetWidth(4)
    self.track=track
    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel",function(_,d) self:scrollTo(self.offset-d*48) end)
    sf:EnableMouse(true)
    sf:SetScript("OnMouseDown",function() self:dragStart() end)
    sf:SetScript("OnUpdate",function() self:dragMove() end)
    self.rows={}
    -- the game's chat box for each kind of message
    local acts={
        {"Reply",function() if self.lastWhisper then C.chatEntry("WHISPER",self.lastWhisper) else self.note="No whisper to answer yet."; C.refresh() end end},
        {"Say",function() C.chatEntry("SAY") end},
        {"Group",function() C.chatGroup() end},
        {"Guild",function() C.chatEntry("GUILD") end},
        {"Whisper...",function() C.chatEntry("WHISPER") end},
        {"Friends",function() if C.openFriends then C.openFriends() end end},
    }
    for i,a in ipairs(acts) do
        local b,bg,l=C.button(frame,a[1],92,32,a[2])
        b:SetPoint("BOTTOMLEFT",(i-1)*96,-drop)
        l:SetFont(STANDARD_TEXT_FONT,13,"")
    end
    self.status=C.label(frame,11,{.62,.69,.75}); self.status:SetPoint("BOTTOMRIGHT",-4,36-drop); self.status:SetJustifyH("RIGHT"); self.status:SetWidth(400)
    self.offset=0
end
local function cursorY(f)
    local _,y=GetCursorPosition()
    return y/((f:GetEffectiveScale()) or 1)
end
function page:dragStart()
    self.drag={y=cursorY(self.scroll),start=self.offset,moved=false}
end
function page:dragMove()
    local d=self.drag
    if not d then return end
    if not IsMouseButtonDown("LeftButton") then self.drag=nil return end
    local dy=cursorY(self.scroll)-d.y
    if math.abs(dy)>6 then d.moved=true end
    if d.moved then self:scrollTo(d.start+dy) end
end
function page:maxScroll() return math.max(0,(self.contentH or 0)-self.listH) end
function page:scrollTo(y)
    local max=self:maxScroll()
    self.offset=math.max(0,math.min(max,y or 0))
    -- (at the bottom: new lines keep it there)
    self.follow=self.offset>=max-2
    self.scroll:SetVerticalScroll(self.offset)
    self.track:SetShown(max>0)
    if max>0 then
        local th=math.max(24,self.listH*self.listH/self.contentH)
        self.thumb:ClearAllPoints()
        self.thumb:SetPoint("TOPLEFT",0,-(self.listH-th)*(self.offset/max))
        self.thumb:SetHeight(th)
    end
end
function page:row(i)
    local r=self.rows[i]
    if r then return r end
    r=CreateFrame("Button",nil,self.content)
    r:RegisterForClicks("AnyUp")
    r.bg=C.fill(r,.08,.095,.11)
    r.text=C.label(r,13,{.9,.92,.94}); r.text:SetPoint("TOPLEFT",6,-3); r.text:SetWidth(self.rowW-12); r.text:SetJustifyH("LEFT")
    if r.text.SetWordWrap then r.text:SetWordWrap(true) end
    r:SetScript("OnMouseDown",function() self:dragStart() end)
    r:SetScript("OnClick",function()
        if self.drag and self.drag.moved then return end
        local l=r.line
        if l and l.who and not l.mine and not l.npc and l.kind~="system" then C.chatEntry("WHISPER",l.who) end
    end)
    self.rows[i]=r
    return r
end
local function hex(c) return string.format("|cff%02x%02x%02x",c[1]*255,c[2]*255,c[3]*255) end
function page:refresh()
    for _,t in ipairs(self.tabs) do
        local on=t.id==self.filter
        t.bg:SetColorTexture(on and .13 or .105,on and .27 or .13,on and .35 or .16,1)
    end
    self.status:SetText(self.note or (#self.lines.." lines"..((self.heard or 0)>#self.lines and #self.lines<MAXLINES and (" of "..self.heard) or "")
        ..(self.err and ("  ·  "..self.err) or ""))); self.note=nil
    if not self.dirty and self.builtFilter==self.filter then return end
    self.dirty=false; self.builtFilter=self.filter
    local shown={}
    for _,l in ipairs(self.lines) do
        if self.filter=="all" or l.kind==self.filter then shown[#shown+1]=l end
    end
    local y=0
    for i,l in ipairs(shown) do
        local r=self:row(i)
        r.line=l
        local head="|cff8a96a3"..l.at.."|r "
        if l.tag then head=head..hex(l.color).."["..l.tag.."]|r " end
        if l.who then head=head..hex(l.color)..l.who..":|r " end
        r.text:SetText(head..hex(l.color)..l.text.."|r")
        local h=math.max(20,(r.text:GetStringHeight() or 14)+6)
        r:ClearAllPoints(); r:SetPoint("TOPLEFT",0,-y); r:SetSize(self.rowW,h)
        r.bg:SetColorTexture(l.mine and .1 or .08,l.mine and .11 or .095,l.mine and .14 or .11,1)
        r:Show()
        y=y+h+ROWGAP
    end
    for i=#shown+1,#self.rows do self.rows[i]:Hide(); self.rows[i].line=nil end
    if #shown==0 then
        local r=self:row(1); r.line=nil
        r.text:SetText("|cff8a96a3Nothing here yet. Lines said from now on are kept here for this session.|r")
        r:ClearAllPoints(); r:SetPoint("TOPLEFT",0,0); r:SetSize(self.rowW,24); r:Show()
        y=24
    end
    self.contentH=y
    self.content:SetHeight(math.max(self.listH,y))
    self:scrollTo(self.follow and self:maxScroll() or self.offset)
end
C.register("chat","Chat",page)
