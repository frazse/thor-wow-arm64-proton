-- The desktop layout: on a computer with one screen the pads, the cast bar,
-- the procs, the cooldowns and the toasts stand loose on the game's screen
-- instead of in the window. They're moved and sized while the game's own
-- Edit Mode is open. Its list of frames is fixed, so ours have handles of
-- their own there, and their places are kept here (every character shares
-- them), not in its layouts.
-- /thorcompanion desktop on | off | one | three | four | seven | edit | reset
local _,C=...
local function combat() return InCombatLockdown and InCombatLockdown() end
local function clamp(v,lo,hi) return math.max(lo,math.min(hi,v)) end

function C.desktopPrefs()
    ThorCompanionAccountDB=ThorCompanionAccountDB or {}
    local d=ThorCompanionAccountDB.desktop or {}
    ThorCompanionAccountDB.desktop=d
    d.pieces=d.pieces or {}
    return d
end
-- (never with a second screen: that has the dashboard)
function C.desktopOn()
    return C.db and C.db.enabled and C.windowMode and C.windowMode() and C.desktopPrefs().on and true or false
end

-- x, y: the middle of the piece from the middle of the screen; s its size,
-- a how solid it is. set / get: whether it shows, where that's kept elsewhere.
local ORDER={"pads","map","xp","cast","cooldowns","procs","toasts"}
local PIECES={
    pads={title="Pads",w=576,h=202,x=0},
    -- (the guide's map, at the left side)
    map={title="Guide map",w=380,h=290,left=20,y=30,s=.8},
    -- (along the lower edge of the screen)
    xp={title="XP bar",w=900,h=22,x=0,s=.8,edge=4},
    -- (above: over the pads' top)
    cast={title="Cast bar and swings",w=400,h=27,x=0,above=17,s=.8},
    cooldowns={title="Cooldowns",x=0,above=49,s=.9,
        get=function() return C.db.mainCooldowns~=false end,set=function(on) C.cooldownsCommand(on and "on" or "off") end},
    procs={title="Procs",x=0,above=94,s=.9,
        get=function() return C.db.mainProcs~=false end,set=function(on) C.procsCommand(on and "on" or "off") end},
    toasts={title="Toasts",w=650,h=146,x=0,y=190,s=1,fixed=true},
}
-- How many button sets the pads show: the one you hold; three groups, where
-- LB / RB take the place of LT / RT while held, and LT + RT / LB + RB that of
-- the plain ones; four, with a place of their own for those; or all seven.
-- col, row: where.
local GW,GH,GAP=268,198,24
local MODES={
    one={s=.75},
    three={s=.6,cols=3,rows=1,{layer="lt",hold="lb|",col=0,row=0},{layer="bare",both=true,col=1,row=0},{layer="rt",hold="rb|",col=2,row=0}},
    four={s=.6,cols=3,rows=2,{layer="lt",hold="lb|",col=0,row=0},{layer="bare",col=1,row=0},{layer="rt",hold="rb|",col=2,row=0},
        {layer="ltrt",hold="lbrb|",col=1,row=1}},
    seven={s=.5,cols=3,rows=3,{layer="lt",col=0,row=0},{layer="bare",col=1,row=0},{layer="rt",col=2,row=0},
        {hold="lb|",col=0,row=1},{layer="ltrt",col=1,row=1},{hold="rb|",col=2,row=1},{hold="lbrb|",col=1,row=2}},
}
local MODEORDER={"one","three","four","seven"}
local MODENAME={one="One set",three="Three groups",four="Four groups",seven="All seven"}
local BOTTOM=-351 -- (the pads' lower edge, from the middle of the screen)
function C.desktopPads() local m=C.desktopPrefs().pads return MODES[m] and m or "one" end
local function padSize(mode)
    local m=MODES[mode]
    if not m.cols then return 576,202 end
    return m.cols*GW+(m.cols-1)*GAP,m.rows*GH+(m.rows-1)*8
end
local MINS,MAXS=.3,2.5
local editing=false
local driver=CreateFrame("Frame")
driver.castHidden,driver.padHidden=false,0

local function pref(id)
    local all=C.desktopPrefs().pieces
    all[id]=all[id] or {}
    return all[id]
end
local value
function value(id,k)
    local v=pref(id)[k]
    if v==nil then v=PIECES[id][k] end
    if v==nil and k=="y" and PIECES[id].edge then
        return math.floor(-UIParent:GetHeight()/2+PIECES[id].edge+PIECES[id].h*value(id,"s")/2+.5)
    end
    if v==nil and k=="x" and PIECES[id].left then
        return math.floor(-UIParent:GetWidth()/2+PIECES[id].left+PIECES[id].w*value(id,"s")/2+.5)
    end
    if v==nil and (k=="s" or k=="y") then
        local mode=C.desktopPads()
        local s=MODES[mode].s
        if k=="s" then return s end
        local _,h=padSize(mode)
        return math.floor(BOTTOM+(id=="pads" and h*s/2 or h*s+(PIECES[id].above or 0))+.5)
    end
    if v==nil and k=="a" then v=1 end
    return v
end
-- How solid the buttons with nothing on them are (0: not there).
function C.desktopEmpty() return C.desktopPrefs().empty or .3 end
function C.setDesktopEmpty(v)
    C.desktopPrefs().empty=clamp(math.floor(v*20+.5)/20,0,1)
    if C.desktopSync then C.desktopSync() end
end
local function shown(id)
    local p=PIECES[id]
    if p.get then return p.get() end
    return not pref(id).off
end
C.desktopShown=function(id) return C.desktopOn() and shown(id) end

-- Puts a piece where it belongs. The procs and cooldowns are made by
-- Cards.lua with a place of their own, used when this layout is off.
local function place(id)
    local p=PIECES[id]
    local f=p.f
    if not f then return end
    -- (one that can't be moved in a fight gets there after it)
    if combat() and f.IsProtected and f:IsProtected() then p.late=true return end
    p.late=nil
    if not C.desktopOn() then
        if p.home then
            f:SetScale(1); f:SetAlpha(1)
            f:ClearAllPoints(); f:SetPoint(unpack(p.home))
        end
        return
    end
    local s=value(id,"s")
    f:SetScale(s)
    if id~="cast" and id~="map" then f:SetAlpha(value(id,"a")) end
    f:ClearAllPoints()
    f:SetPoint("CENTER",UIParent,"CENTER",value(id,"x")/s,value(id,"y")/s)
end
function C.placePiece(id,f)
    local p=PIECES[id]
    p.f=f
    p.home=p.home or {f:GetPoint(1)}
    place(id)
end

---------------------------------------------------------------------------
-- The pieces of our own
---------------------------------------------------------------------------
local xp,map
local pads,cast -- pads: the views that show now
local made={}
local function views(mode)
    if made[mode] then return made[mode] end
    local f,list=PIECES.pads.f,{}
    if mode=="one" then
        local dock=CreateFrame("Frame",nil,f); dock:SetPoint("TOPLEFT"); dock:SetSize(576,151)
        local row=CreateFrame("Frame",nil,f); row:SetPoint("TOPLEFT",0,-154); row:SetSize(576,46)
        list[1]=C.newPadView(dock,row,true)
    else
        for i,g in ipairs(MODES[mode]) do
            local x,y=g.col*(GW+GAP),-g.row*(GH+8)
            local dock=CreateFrame("Frame",nil,f); dock:SetPoint("TOPLEFT",x,y); dock:SetSize(GW,151)
            local row=CreateFrame("Frame",nil,f); row:SetPoint("TOPLEFT",x,y-154); row:SetSize(GW,44)
            list[i]=C.newPadView(dock,row,true,g)
        end
    end
    made[mode]=list
    return list
end
local function eachPad(method,arg) for _,v in ipairs(pads) do pcall(v[method],v,arg) end end
local function showMode()
    local mode=C.desktopPads()
    local want=views(mode)
    local f=PIECES.pads.f
    if pads==want then return end
    if pads then eachPad("SetShown",false) end
    pads=want
    f.ours=nil
    f:SetSize(padSize(mode))
end
local function newPiece(id)
    local p=PIECES[id]
    local f=CreateFrame("Frame",nil,UIParent)
    f:SetSize(p.w,p.h)
    f:SetFrameStrata("LOW")
    p.f=f
    place(id)
    return f
end
local function build()
    if pads then return end
    local f=newPiece("pads")
    showMode()
    f:Hide()
    cast={frame=newPiece("cast")}
    C.castBar.build(cast,cast.frame,0,PIECES.cast.w)
    cast.cast.f.idle:SetText("")
    cast.frame:SetAlpha(0)
    newPiece("toasts")
    map=C.newGuideMap and C.newGuideMap(newPiece("map"),PIECES.map.w,PIECES.map.h,function(on) C.desktopPrefs().mapFollow=on or nil end)
    if map then map.follow=C.desktopPrefs().mapFollow or false; PIECES.map.f:Hide() end
    xp=C.xpBar.build(newPiece("xp"),0,0,PIECES.xp.w,PIECES.xp.h)
end
function C.toastAnchor() return C.desktopOn() and PIECES.toasts.f or nil end
function C.desktopCast()
    if not (cast and cast.frame:IsShown()) then return end
    if C.desktopPrefs().noSwing then C.castBar.noSwing(cast); pcall(C.castBar.cast,cast)
    else pcall(C.castBar.live,cast) end
end
-- Our swing timers, in the cast bar's place while you fight and don't cast.
function C.desktopSwing(on)
    if on~=nil then C.desktopPrefs().noSwing=not on or nil; C.desktopSync() end
    return not C.desktopPrefs().noSwing
end
-- Which of the game's own frames are hidden (Hide.lua, the cast bar): only
-- those a piece that shows now stands in for.
function C.desktopHides(group)
    if not C.desktopOn() then return false end
    if group=="pad" then return shown("pads") and C.pad and C.pad.applied and true or false end
    if group=="cast" then return shown("cast") end
    -- (at the highest level there's no XP bar of ours, so theirs stays)
    if group=="xp" then return shown("xp") and driver.xpUp and not C.desktopPrefs().keepXP or false end
    -- (ours show them, or by choice)
    if group=="swing" then return shown("cast") and C.desktopSwing() or C.desktopPrefs().hideSwing or false end
    return false
end

-- (the lower edge stays where it is when they grow or shrink)
function C.setDesktopPads(mode)
    if not MODES[mode] then return end
    local q=pref("pads")
    if q.y then
        local _,was=padSize(C.desktopPads())
        local s=value("pads","s")
        C.desktopPrefs().pads=mode
        local _,h=padSize(mode)
        q.y=math.floor(q.y+(h*value("pads","s")-was*s)/2+.5)
    else C.desktopPrefs().pads=mode end
    if pads then showMode(); for _,id in ipairs(ORDER) do place(id) end end
    if C.desktopSync then C.desktopSync() end
end
-- What shows, twice a second and after every change.
local wasOn
local mapWant
local sync
function sync()
    local on=C.desktopOn()
    if on then build() end
    if on~=wasOn then
        wasOn=on
        for _,id in ipairs(ORDER) do place(id) end
        if not on then C.desktopEdit(false) end
        if C.layoutToasts then C.layoutToasts() end
    end
    if not combat() then for _,id in ipairs(ORDER) do if PIECES[id].late then place(id) end end end
    if pads then
        local ours=C.pad and C.pad.applied and true or false
        local p=PIECES.pads.f
        p:SetShown(on and (editing or shown("pads") and ours))
        if p.ours~=ours then p.ours=ours; eachPad("SetShown",ours) end
        PIECES.cast.f:SetShown(on and (editing or shown("cast")))
        if p:IsShown() and ours then eachPad("update",true) end
        if map then
            -- (nowhere to be seen in a dungeon)
            local f=PIECES.map.f
            local up=on and (editing or shown("map") and (mapWant()>0 or f:IsShown() and (map.solid or 0)>0))
            local ok,any=pcall(function() return up and map:refresh() end)
            up=up and (editing or ok and any) and true or false
            if up and not f:IsShown() then map.solid=0; map:fade(0) end
            f:SetShown(up)
        end
        driver.xpUp=on and C.xpBar.update(xp) or false
        PIECES.xp.f:SetShown(on and (editing or shown("xp") and driver.xpUp))
    end
    local hide=C.desktopHides("cast")
    if driver.castHidden~=hide then driver.castHidden=hide; if C.syncGameCastbar then C.syncGameCastbar() end end
    local pad=(C.desktopHides("pad") and 1 or 0)+(C.desktopHides("xp") and 2 or 0)+(C.desktopHides("swing") and 4 or 0)
    if driver.padHidden~=pad then driver.padHidden=pad; if C.hideGameFrames then C.hideGameFrames() end end
end
C.desktopSync=sync
-- How solid the map is, out of combat and in it (0: not there, and the mouse
-- goes to the world). Without a level of its own, combat follows the other.
function C.desktopMapSolid(fight,v)
    local q=pref("map")
    if v~=nil then q[fight and "fight" or "a"]=clamp(math.floor(v*10+.5)/10,0,1); sync() end
    if fight and q.fight~=nil then return q.fight end
    return value("map","a")
end
local mapFight=false -- (Edit Mode: the combat level was the last one changed)
function mapWant()
    if editing then return math.max(.1,C.desktopMapSolid(mapFight)) end
    local a=C.desktopMapSolid(combat() and true or false)
    -- (solid while you use it with the mouse)
    if a>0 and PIECES.map.f:IsMouseOver() then return 1 end
    return a
end
local function fadeMap(dt)
    if not PIECES.map.f:IsShown() then return end
    local want,now=mapWant(),map.solid or 0
    if now~=want then
        local n=now+(want-now)*math.min(1,dt*10)
        if math.abs(want-n)<.02 then n=want end
        map.solid=n; map:fade(n)
    end
end
-- What the map keeps in view: you alone, or you and the objective.
function C.desktopMapFollow(on)
    if on~=nil then
        C.desktopPrefs().mapFollow=on or nil
        if map then pcall(map.look,map,on) end
    end
    return C.desktopPrefs().mapFollow or false
end
function C.setDesktopPiece(id,on)
    if PIECES[id].set then PIECES[id].set(on) else pref(id).off=not on or nil end
    sync()
end
C.desktopPiece=shown
local slow,live=0,0
driver:SetScript("OnUpdate",function(_,dt)
    if not C.db then return end
    slow=slow+dt
    if slow>=.5 then slow=0; sync() end
    if not (wasOn and pads) then return end
    live=live+dt
    if live>=1/30 then
        live=live%(1/30)
        if PIECES.pads.f:IsShown() and PIECES.pads.f.ours then eachPad("update",false) end
        C.desktopCast()
        if map and PIECES.map.f:IsShown() then pcall(map.live,map,1/30) end
    end
    if map then fadeMap(dt) end
    -- the cast bar is only there while you cast or swing (and in Edit Mode)
    local f=cast.frame
    if f:IsShown() then
        local want=(editing or cast.castKey or cast.swingRow:IsShown()) and value("cast","a") or 0
        local now=f:GetAlpha()
        if now~=want then
            local n=now+(want-now)*math.min(1,dt*14)
            if math.abs(want-n)<.02 then n=want end
            f:SetAlpha(n)
        end
    end
end)

---------------------------------------------------------------------------
-- Edit Mode: a frame round every piece. Drag it to move, its corner (or
-- the mouse wheel) to size; a click opens a small panel.
---------------------------------------------------------------------------
local selected,panel
local SNAP=6
local function cursor()
    local x,y=GetCursorPosition()
    local s=UIParent:GetEffectiveScale()
    return x/s,y/s
end
local function changed(id)
    place(id)
    if panel and selected==id then panel:paint() end
end
local function size(id,s)
    pref(id).s=clamp(math.floor(s*100+.5)/100,MINS,MAXS)
    changed(id)
end
local function move(id,x,y)
    local w,h=UIParent:GetWidth()/2,UIParent:GetHeight()/2
    -- (to the middle, when it's nearly there)
    if math.abs(x)<SNAP then x=0 end
    local q=pref(id)
    q.x,q.y=clamp(math.floor(x+.5),-w,w),clamp(math.floor(y+.5),-h,h)
    changed(id)
end
local function paintHandle(id)
    local h=PIECES[id].handle
    if not h then return end
    local on,mine=shown(id),selected==id
    local r,g,b=.2,.62,1
    if mine then r,g,b=1,.82,.2 elseif not on then r,g,b=.5,.5,.5 end
    h.bg:SetColorTexture(r,g,b,mine and .22 or .16)
    for _,e in ipairs(h.edges) do e:SetColorTexture(r,g,b,.9) end
    h.name:SetText(PIECES[id].title..(on and "" or " (off)"))
    h.grip:SetShown(mine)
end
local function buildPanel()
    local f=CreateFrame("Frame","ThorCompanionEditPanel",UIParent)
    f:SetFrameStrata("DIALOG"); f:SetClampedToScreen(true); f:EnableMouse(true)
    C.fill(f,.06,.08,.12,.96)
    f.title=C.label(f,15,{.95,.82,.4}); f.title:SetPoint("TOPLEFT",12,-10)
    local function step(y,name,less,more)
        local t=C.label(f,13); t:SetPoint("TOPLEFT",12,-y-5); t:SetText(name)
        local minus=C.button(f,"-",28,24,less); minus:SetPoint("TOPLEFT",112,-y)
        local v=C.label(f,13); v.row={t,minus}; v:SetPoint("TOP",f,"TOPLEFT",170,-y-5); v:SetWidth(52); v:SetJustifyH("CENTER")
        local plus=C.button(f,"+",28,24,more); plus:SetPoint("TOPLEFT",200,-y)
        v.row[3]=plus
        return v
    end
    f.size=step(36,"Size",function() size(selected,value(selected,"s")-.05) end,function() size(selected,value(selected,"s")+.05) end)
    local function solid(d)
        if selected=="map" then mapFight=false; C.desktopMapSolid(false,value("map","a")+d); changed("map") return end
        pref(selected).a=clamp(math.floor((value(selected,"a")+d)*10+.5)/10,.2,1); changed(selected)
    end
    f.solid=step(66,"Opacity",function() solid(-.1) end,function() solid(.1) end)
    f.show=C.label(f,13); f.show:SetPoint("TOPLEFT",12,-101); f.show:SetText("Show")
    local b,_,lab=C.button(f,"On",116,24,function()
        local id=selected
        local on=not shown(id)
        C.setDesktopPiece(id,on)
        changed(id); paintHandle(id)
    end)
    b:SetPoint("TOPLEFT",112,-96)
    f.toggle,f.toggleText=b,lab
    local r=C.button(f,"Reset",116,24,function()
        local q=pref(selected)
        q.x,q.y,q.s,q.a,q.fight=nil,nil,nil,nil,nil
        changed(selected)
    end)
    r:SetPoint("TOPLEFT",112,-126)
    local o=C.button(f,"All options",216,24,function() if C.openWindow then C.openWindow("settings") end end)
    o:SetPoint("TOPLEFT",12,-156)
    f.sets=C.label(f,13); f.sets:SetPoint("TOPLEFT",12,-191); f.sets:SetText("Buttons")
    f.mode,_,f.modeText=C.button(f,"Sets",116,24,function()
        local now=C.desktopPads()
        for i,m in ipairs(MODEORDER) do if m==now then C.setDesktopPads(MODEORDER[i%#MODEORDER+1]) break end end
        f:paint()
    end)
    f.mode:SetPoint("TOPLEFT",112,-186)
    function f:paint()
        local p=PIECES[selected]
        self.title:SetText(p.title)
        local isPads,isMap=selected=="pads",selected=="map"
        self:SetSize(240,isPads and 250 or isMap and 220 or 190)
        self.fight:SetShown(isMap); for _,o in ipairs(self.fight.row) do o:SetShown(isMap) end
        self.fight:SetText(("%d%%"):format(C.desktopMapSolid(true)*100+.5))
        self.sets:SetShown(isPads); self.mode:SetShown(isPads)
        self.empty:SetShown(isPads); for _,o in ipairs(self.empty.row) do o:SetShown(isPads) end
        self.empty:SetText(("%d%%"):format(C.desktopEmpty()*100+.5))
        self.modeText:SetText(MODENAME[C.desktopPads()])
        self.size:SetText(("%d%%"):format(value(selected,"s")*100+.5))
        self.solid:SetText(("%d%%"):format(value(selected,"a")*100+.5))
        self.show:SetShown(not p.fixed); self.toggle:SetShown(not p.fixed)
        self.toggleText:SetText(shown(selected) and "On" or "Off")
    end
    local function inFight(d) mapFight=true; C.desktopMapSolid(true,C.desktopMapSolid(true)+d); f:paint() end
    f.fight=step(186,"In combat",function() inFight(-.1) end,function() inFight(.1) end)
    f.empty=step(216,"Empty ones",function() C.setDesktopEmpty(C.desktopEmpty()-.1); f:paint() end,
        function() C.setDesktopEmpty(C.desktopEmpty()+.1); f:paint() end)
    f:Hide()
    return f
end
local function choose(id)
    local was=selected
    selected=id
    if was then paintHandle(was) end
    if not id then if panel then panel:Hide() end return end
    paintHandle(id)
    panel=panel or buildPanel()
    panel:ClearAllPoints()
    -- (above it, or below when it's high up)
    local up=value(id,"y")<100
    panel:SetPoint(up and "BOTTOM" or "TOP",PIECES[id].handle,up and "TOP" or "BOTTOM",0,up and 8 or -8)
    panel:paint(); panel:Show()
end
local function stopDrag(h) h.drag=nil; h:SetScript("OnUpdate",nil) end
local function buildHandle(id)
    local p=PIECES[id]
    if p.handle or not p.f then return end
    local h=CreateFrame("Frame",nil,UIParent)
    h:SetFrameStrata("HIGH"); h:SetFrameLevel(600)
    h:SetAllPoints(p.f)
    h:EnableMouse(true); h:EnableMouseWheel(true)
    h.bg=h:CreateTexture(nil,"BACKGROUND"); h.bg:SetAllPoints()
    h.edges={}
    for i,e in ipairs({{"TOPLEFT","TOPRIGHT"},{"BOTTOMLEFT","BOTTOMRIGHT"},{"TOPLEFT","BOTTOMLEFT"},{"TOPRIGHT","BOTTOMRIGHT"}}) do
        local t=h:CreateTexture(nil,"BORDER"); t:SetPoint(e[1]); t:SetPoint(e[2])
        if i<3 then t:SetHeight(2) else t:SetWidth(2) end
        h.edges[i]=t
    end
    h.name=C.label(h,14,{1,1,1}); h.name:SetFont(STANDARD_TEXT_FONT,14,"OUTLINE"); h.name:SetPoint("CENTER")
    h:SetScript("OnMouseDown",function(self,button)
        if button~="LeftButton" then return end
        choose(id)
        local cx,cy=cursor()
        self.drag={cx=cx,cy=cy,x=value(id,"x"),y=value(id,"y")}
        self:SetScript("OnUpdate",function(me)
            local g=me.drag
            if not g or not IsMouseButtonDown("LeftButton") then stopDrag(me) return end
            local nx,ny=cursor()
            -- (a click isn't a move)
            if not g.moved and math.abs(nx-g.cx)+math.abs(ny-g.cy)<4 then return end
            g.moved=true
            move(id,g.x+nx-g.cx,g.y+ny-g.cy)
        end)
    end)
    h:SetScript("OnMouseUp",stopDrag)
    h:SetScript("OnHide",stopDrag)
    h:SetScript("OnMouseWheel",function(_,d) choose(id); size(id,value(id,"s")+d*.05) end)
    local grip=CreateFrame("Frame",nil,h)
    grip:SetSize(16,16); grip:SetPoint("BOTTOMRIGHT",4,-4); grip:SetFrameLevel(h:GetFrameLevel()+5)
    grip:EnableMouse(true)
    local gt=grip:CreateTexture(nil,"OVERLAY"); gt:SetAllPoints(); gt:SetColorTexture(1,.82,.2,1)
    -- (as far from the piece's middle as the cursor is)
    grip:SetScript("OnMouseDown",function(self)
        local cx,cy=cursor()
        local mx,my=UIParent:GetWidth()/2+value(id,"x"),UIParent:GetHeight()/2+value(id,"y")
        local from=math.max(10,math.sqrt((cx-mx)^2+(cy-my)^2))
        local s0=value(id,"s")
        self:SetScript("OnUpdate",function(me)
            if not IsMouseButtonDown("LeftButton") then me:SetScript("OnUpdate",nil) return end
            local nx,ny=cursor()
            size(id,s0*math.sqrt((nx-mx)^2+(ny-my)^2)/from)
        end)
    end)
    grip:SetScript("OnHide",function(self) self:SetScript("OnUpdate",nil) end)
    h.grip=grip
    h:Hide()
    p.handle=h
end
function C.desktopEdit(on)
    on=on and C.desktopOn() or false
    if on==editing then return end
    editing=on
    if on then sync() end
    for _,id in ipairs(ORDER) do
        if on then buildHandle(id) end
        local h=PIECES[id].handle
        if h then
            if on then paintHandle(id) end
            h:SetShown(on)
        end
    end
    if not on then choose(nil); if pads then sync() end end
end
if EventRegistry and EventRegistry.RegisterCallback then
    local me={}
    pcall(EventRegistry.RegisterCallback,EventRegistry,"EditMode.Enter",function() C.desktopEdit(true) end,me)
    pcall(EventRegistry.RegisterCallback,EventRegistry,"EditMode.Exit",function() C.desktopEdit(false) end,me)
end

---------------------------------------------------------------------------
function C.setDesktop(on)
    C.desktopPrefs().on=on and true or nil
    if on then C.db.enabled=true end
    sync()
    if C.syncDashboard then C.syncDashboard() end
end
function C.desktopCommand(mode)
    local function say(t) print("|cff80d5eeThorCompanion:|r "..t) end
    if mode=="on" or mode=="off" then
        C.setDesktop(mode=="on")
        if mode=="on" and not C.desktopOn() then say("The desktop layout is for one screen: /thorcompanion window on first.") return end
    elseif MODES[mode or ""] then C.setDesktopPads(mode)
    elseif mode=="edit" and C.desktopOn() then C.desktopEdit(not editing)
    elseif mode=="reset" then
        C.desktopPrefs().pieces={}
        for _,id in ipairs(ORDER) do changed(id); paintHandle(id) end
        sync()
    end
    say("Desktop layout: "..(C.desktopOn() and "on. Move and size the pieces in the game's Edit Mode; /thorcompanion opens the settings." or "off")
        .."  (/thorcompanion desktop on | off | one | three | four | seven | edit | reset)")
end
-- A page in the game's own Options > AddOns, to get to ours without typing.
do
    local ev=CreateFrame("Frame")
    ev:RegisterEvent("PLAYER_LOGIN")
    ev:SetScript("OnEvent",function()
        local S=_G.Settings
        if not (S and S.RegisterCanvasLayoutCategory and S.RegisterAddOnCategory) then return end
        pcall(function()
            local f=CreateFrame("Frame"); f:Hide()
            local t=C.label(f,14); t:SetPoint("TOPLEFT",16,-16); t:SetText("ThorCompanion's settings and binds are in a window of its own.")
            local b=C.button(f,"Open settings",180,30,function()
                if combat() then return end
                if HideUIPanel and SettingsPanel then pcall(HideUIPanel,SettingsPanel) end
                C.openWindow("settings")
            end)
            b:SetPoint("TOPLEFT",16,-44)
            S.RegisterAddOnCategory((S.RegisterCanvasLayoutCategory(f,"ThorCompanion")))
        end)
    end)
end
