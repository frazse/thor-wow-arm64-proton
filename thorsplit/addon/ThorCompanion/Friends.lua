-- Friends page (from the Chat page's Friends button): your friends, your
-- Battle.net friends in this game, and your guild - online ones first -
-- with where they are and their level. Tap one, then Whisper (the game's
-- chat box) or Invite.
local _, C = ...
local page={view="friends",offset=0}
local ROWS=8
local function call(fn,...)
    if type(fn)~="function" then return end
    local ok,a,b,c,d,e,f,g,h,i,j=pcall(fn,...)
    if ok then return a,b,c,d,e,f,g,h,i,j end
end
local function txt(v,f) return C.text(v,f) end
local function short(name)
    local ok,n=pcall(function() return Ambiguate and Ambiguate(name,"short") or name end)
    return ok and n or name
end
local CLASSCOL=RAID_CLASS_COLORS or {}
local function classColour(file)
    local c=file and CLASSCOL[file]
    return c and {c.r,c.g,c.b} or {.85,.88,.9}
end

local function friends()
    local out={}
    local F=C_FriendList
    if F and F.GetNumFriends and F.GetFriendInfoByIndex then
        for i=1,(call(F.GetNumFriends) or 0) do
            local f=call(F.GetFriendInfoByIndex,i)
            if type(f)=="table" and f.name then
                out[#out+1]={name=short(f.name),whisper=f.name,level=f.level,class=f.className,classFile=f.classFile or f.className and f.className:upper(),
                    area=f.area,online=f.connected and true or false,note=f.notes}
            end
        end
    end
    -- Battle.net friends playing this game
    local B=C_BattleNet
    if B and B.GetFriendAccountInfo and BNGetNumFriends then
        for i=1,(call(BNGetNumFriends) or 0) do
            local a=call(B.GetFriendAccountInfo,i)
            local g=type(a)=="table" and a.gameAccountInfo
            if type(g)=="table" and g.isOnline and g.characterName and g.clientProgram==(BNET_CLIENT_WOW or "WoW") then
                out[#out+1]={name=g.characterName,bnet=a.accountName,whisper=g.characterName..(g.realmName and ("-"..g.realmName) or ""),
                    level=g.characterLevel,class=g.className,area=g.areaName,online=true}
            end
        end
    end
    return out
end
local function guild()
    local out={}
    if not (IsInGuild and IsInGuild() and GetNumGuildMembers and GetGuildRosterInfo) then return out end
    if C_GuildInfo and C_GuildInfo.GuildRoster then call(C_GuildInfo.GuildRoster) end
    for i=1,(call(GetNumGuildMembers) or 0) do
        local name,rank,_,level,class,zone,note,_,online,_,classFile=call(GetGuildRosterInfo,i)
        if name then
            out[#out+1]={name=short(name),whisper=name,level=level,class=class,classFile=classFile,area=zone,online=online and true or false,note=rank}
        end
    end
    return out
end

function page:build(frame)
    local wide=C.pageExtra()
    self.tabs={}
    for i,v in ipairs({{"friends","Friends"},{"guild","Guild"}}) do
        local b,bg,l=C.button(frame,v[2],140,30,function() self.view=v[1]; self.offset=0; self.sel=nil; C.refresh() end)
        b:SetPoint("TOPLEFT",(i-1)*144,0)
        l:SetFont(STANDARD_TEXT_FONT,14,"")
        self.tabs[v[1]]=bg
    end
    self.showAll,self.showAllBg,self.showAllLabel=C.button(frame,"Online only",130,30,function()
        self.all=not self.all; self.offset=0; C.refresh()
    end)
    self.showAll:SetPoint("TOPLEFT",292,0)
    local back=C.button(frame,"< Chat",80,30,function() C.selectPage("chat") end)
    back:SetPoint("TOPRIGHT",0,0)
    self.rows={}
    for i=1,ROWS do
        local r=CreateFrame("Button",nil,frame)
        r:SetSize(576+wide,36); r:SetPoint("TOPLEFT",0,-36-(i-1)*38)
        r:RegisterForClicks("AnyUp")
        r.bg=C.fill(r,.08,.1,.12)
        r.name=C.label(r,14,{.92,.95,.98}); r.name:SetPoint("TOPLEFT",8,-3); r.name:SetWidth(300+wide); r.name:SetJustifyH("LEFT")
        r.sub=C.label(r,11,{.62,.69,.75}); r.sub:SetPoint("TOPLEFT",8,-20); r.sub:SetWidth(380+wide); r.sub:SetJustifyH("LEFT")
        if r.sub.SetWordWrap then r.sub:SetWordWrap(false) end
        r.level=C.label(r,14,{.85,.71,.35}); r.level:SetPoint("RIGHT",-8,0); r.level:SetJustifyH("RIGHT")
        local index=i
        r:SetScript("OnClick",function()
            local e=self.list and self.list[self.offset+index]
            if e then self.sel=e.whisper; C.refresh() end
        end)
        self.rows[i]=r
    end
    local y=-36-ROWS*38-4
    self.prev=C.button(frame,"Prev",70,30,function() self.offset=math.max(0,self.offset-ROWS); C.refresh() end)
    self.prev:SetPoint("TOPLEFT",0,y)
    self.next=C.button(frame,"Next",70,30,function() self.offset=self.offset+ROWS; C.refresh() end)
    self.next:SetPoint("TOPLEFT",74,y)
    self.whisper=C.button(frame,"Whisper",120,30,function()
        if self.sel then C.chatEntry("WHISPER",self.sel) end
    end)
    self.whisper:SetPoint("TOPLEFT",160,y)
    self.invite,self.inviteBg=C.button(frame,"Invite",120,30,function()
        if not self.sel then return end
        local inv=(C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
        call(inv,self.sel)
        self.msg="Invited "..short(self.sel)
        C.refresh()
    end)
    self.invite:SetPoint("TOPLEFT",284,y)
    self.inviteBg:SetColorTexture(.16,.36,.2,1)
    self.status=C.label(frame,12,{.75,.8,.84}); self.status:SetPoint("TOPLEFT",410,y-8); self.status:SetWidth(166+wide); self.status:SetJustifyH("LEFT")
    frame:EnableMouseWheel(true)
    frame:SetScript("OnMouseWheel",function(_,d) self.offset=math.max(0,self.offset-d*2); C.refresh() end)
    local ev=CreateFrame("Frame",nil,frame)
    for _,e in ipairs({"FRIENDLIST_UPDATE","GUILD_ROSTER_UPDATE","BN_FRIEND_INFO_CHANGED"}) do pcall(ev.RegisterEvent,ev,e) end
    ev:SetScript("OnEvent",function() if frame:IsVisible() then C.refresh() end end)
    self.frame=frame
end
function page:refresh()
    for id,bg in pairs(self.tabs) do
        local on=id==self.view
        bg:SetColorTexture(on and .13 or .105,on and .27 or .13,on and .35 or .16,1)
    end
    self.showAllLabel:SetText(self.all and "Everyone" or "Online only")
    local all=self.view=="guild" and guild() or friends()
    local list={}
    for _,e in ipairs(all) do if self.all or e.online then list[#list+1]=e end end
    table.sort(list,function(a,b)
        if a.online~=b.online then return a.online end
        return (a.name or "")<(b.name or "")
    end)
    self.list=list
    self.offset=math.max(0,math.min(self.offset,math.max(0,#list-ROWS)))
    for i,r in ipairs(self.rows) do
        local e=list[self.offset+i]
        if e then
            local c=e.online and classColour(e.classFile) or {.5,.55,.6}
            r.name:SetText((e.name or "?")..(e.bnet and ("  |cff6fb7e0("..txt(e.bnet)..")|r") or ""))
            r.name:SetTextColor(c[1],c[2],c[3])
            local sub={}
            if e.class then sub[#sub+1]=txt(e.class) end
            if e.online then sub[#sub+1]=txt(e.area,"") else sub[#sub+1]="offline" end
            if e.note and e.note~="" then sub[#sub+1]=txt(e.note) end
            r.sub:SetText(table.concat(sub,"  ·  "))
            r.level:SetText(e.level and C.number(e.level) and C.number(e.level)>0 and tostring(e.level) or "")
            local on=self.sel and self.sel==e.whisper
            r.bg:SetColorTexture(on and .13 or .08,on and .27 or .1,on and .35 or .12,1)
            r:Show()
        else r:Hide() end
    end
    self.prev:SetShown(self.offset>0)
    self.next:SetShown(self.offset+ROWS<#list)
    self.whisper:SetShown(self.sel~=nil)
    self.invite:SetShown(self.sel~=nil)
    local s=self.msg
    if not s then
        if #list==0 then s=self.view=="guild" and ((IsInGuild and IsInGuild()) and "Nobody online." or "You're not in a guild.") or "No friends online."
        elseif not self.sel then s="Tap someone." end
    end
    self.status:SetText(s or ""); self.msg=nil
end
C.register("friends","Friends",page,true)
function C.openFriends() C.selectPage("friends") end
