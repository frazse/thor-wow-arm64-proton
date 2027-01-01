-- Death page: opens when you die and stays while you're a ghost.
--   Dead: Release spirit, and what the spirit healer costs.
--   Ghost: the continent map with you and your corpse both in view and
--     Polestar's walking route between them, an
--     arrow to the corpse (turned with you) and how far it is;
--     Retrieve corpse once you're close enough and the wait is over; the
--     spirit healer's offer (its XP-loss question) with an Accept button.
--   Back alive: with worn gear, Find repair (Polestar's nearest repair
--     vendor); otherwise the page you were on comes back.
local _, C = ...
local page={}
local function call(fn,...)
    if type(fn)~="function" then return end
    local ok,a,b,c=pcall(fn,...)
    if ok then return a,b,c end
end
local function num(v) return C.number(v) end
local function dead() return (call(UnitIsDeadOrGhost,"player")) and true or false end
local function ghost() return (call(UnitIsGhost,"player")) and true or false end
-- the lowest durability of what you wear (0..1), nil when nothing has any
local function lowest()
    local low
    for slot=1,18 do
        local c,m=GetInventoryItemDurability(slot)
        local cur,max=num(c),num(m)
        if cur and max and max>0 then low=math.min(low or 1,cur/max) end
    end
    return low
end
-- your corpse: its place on a map (0..1 vector) and that map. The map you
-- are on first, then the continent (the corpse can be in the next zone).
local function corpsePlace()
    local M=C_Map
    if not (M and M.GetBestMapForUnit and C_DeathInfo and C_DeathInfo.GetCorpseMapPosition) then return end
    local map=num(call(M.GetBestMapForUnit,"player"))
    if not map then return end
    local pos=call(C_DeathInfo.GetCorpseMapPosition,map)
    if pos then return pos,map end
    local cid=C.continentOf and C.continentOf(map)
    pos=cid and cid~=map and call(C_DeathInfo.GetCorpseMapPosition,cid)
    if pos then return pos,cid end
end
-- from where you stand: yards, and the angle to turn (radians,
-- counter-clockwise from straight ahead); nil when the game won't say
local function corpse()
    local M=C_Map
    local cp,map=corpsePlace()
    if not (cp and M.GetWorldPosFromMapPos) then return end
    local pp=call(M.GetPlayerMapPosition,map,"player")
    if not pp then return end
    local ci,cw=call(M.GetWorldPosFromMapPos,map,cp)
    local pi,pw=call(M.GetWorldPosFromMapPos,map,pp)
    if not (cw and pw) or num(ci)~=num(pi) then return end
    local ok,dx,dy=pcall(function() return cw.x-pw.x,cw.y-pw.y end)
    if not ok or not num(dx) or not num(dy) then return end
    local dist=math.sqrt(dx*dx+dy*dy)
    -- (world x is north, y is west: the bearing counter-clockwise from north)
    local bearing=math.atan2(dy,dx)
    local facing=num(call(GetPlayerFacing))
    return dist,facing and (bearing-facing) or nil
end
-- its place on the continent map, in percent
local function corpseOn(cid)
    local M=C_Map
    local pos,map=corpsePlace()
    if not pos then return end
    if map~=cid then
        if not (M.GetWorldPosFromMapPos and M.GetMapPosFromWorldPos) then return end
        local inst,wp=call(M.GetWorldPosFromMapPos,map,pos)
        if not (inst and wp) then return end
        local _,p=call(M.GetMapPosFromWorldPos,inst,wp,cid)
        pos=p
    end
    if not pos then return end
    local ok,x,y=pcall(function() return pos:GetXY() end)
    x,y=ok and num(x),ok and num(y)
    if x and y and x>=0 and x<=1 and y>=0 and y<=1 then return x*100,y*100 end
end
local function sickness()
    local s=call(GetResSicknessDuration)
    return C.readable(s) and s and tostring(s) or nil
end

local TOP,MAPW,MAPH,SIDEX,SIDEW=74,360,230,372,200

function page:build(frame)
    self.frame=frame
    MAPW,SIDEX=360+C.pageExtra(),372+C.pageExtra()
    self.title=C.label(frame,22,{.92,.95,.98}); self.title:SetPoint("TOPLEFT",4,-4); self.title:SetWidth(560); self.title:SetJustifyH("LEFT")
    self.sub=C.label(frame,14,{.75,.8,.84}); self.sub:SetPoint("TOPLEFT",4,-36); self.sub:SetWidth(560); self.sub:SetJustifyH("LEFT")
    if self.sub.SetWordWrap then self.sub:SetWordWrap(true) end
    -- the map: you and your corpse
    if C.newWorldCanvas then
        local holder=CreateFrame("Frame",nil,frame)
        holder:SetPoint("TOPLEFT",4,-TOP); holder:SetSize(MAPW,MAPH)
        self.world=C.newWorldCanvas(holder,MAPW,MAPH)
        self.world.routeOnly=true -- (Polestar's route, no pins)
        self.world.pads={l=24,r=24,t=24,b=50} -- (+/- and the corpse's name at the bottom)
        local over=CreateFrame("Frame",nil,self.world.art)
        over:SetAllPoints(self.world.art); over:SetFrameLevel(self.world.art:GetFrameLevel()+5)
        self.pin=over:CreateTexture(nil,"OVERLAY",nil,2)
        self.pin:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_8")
        self.pin:SetSize(26,26); self.pin:Hide()
        self.pinName=C.label(over,13,{1,1,1}); self.pinName:SetFont(STANDARD_TEXT_FONT,13,"OUTLINE")
        self.pinName:SetText("Corpse"); self.pinName:SetPoint("TOP",self.pin,"BOTTOM",0,1); self.pinName:Hide()
        local function zoom(t,x,f)
            local b,_,l=C.button(over,t,34,30,function() self.world:zoomBy(f) end)
            b:SetPoint("BOTTOMRIGHT",x,4); l:SetFont(STANDARD_TEXT_FONT,16,"")
        end
        zoom("+",-4,1.4); zoom("-",-42,1/1.4)
    end
    -- the arrow and the distance
    local box=CreateFrame("Frame",nil,frame)
    box:SetPoint("TOPLEFT",SIDEX,-TOP); box:SetSize(SIDEW,88)
    C.fill(box,.06,.075,.09)
    self.arrow=box:CreateTexture(nil,"ARTWORK")
    self.arrow:SetTexture("Interface\\Minimap\\MinimapArrow")
    self.arrow:SetSize(80,80); self.arrow:SetPoint("LEFT",6,0)
    self.dist=C.label(box,20,{.92,.95,.98}); self.dist:SetPoint("LEFT",96,0)
    self.box=box
    -- what you can do
    local function act(label,fn,y)
        local b,bg,l=C.button(frame,label,SIDEW,36,fn)
        b:SetPoint("TOPLEFT",SIDEX,-TOP-94-y)
        l:SetFont(STANDARD_TEXT_FONT,15,"")
        return b,bg,l
    end
    self.release,self.releaseBg=act("Release spirit",function() call(RepopMe); C.refresh() end,0)
    self.retrieve,self.retrieveBg,self.retrieveLabel=act("Retrieve corpse",function() call(RetrieveCorpse); C.refresh() end,0)
    self.healer,self.healerBg=act("Accept the spirit healer",function()
        call(AcceptXPLoss)
        self.xpLoss=nil
        pcall(function() if StaticPopup_Hide then StaticPopup_Hide("XP_LOSS") end end)
        C.refresh()
    end,40)
    self.repair=act("Find repair",function() if C.findKind then C.findKind("repair") end end,80)
    self.done=act("Back",function() self.closed=true; self:leave() end,120)
    for _,b in ipairs({self.releaseBg,self.retrieveBg,self.healerBg}) do b:SetColorTexture(.16,.36,.2,1) end
    self.info=C.label(frame,12,{.75,.8,.84}); self.info:SetPoint("TOPLEFT",4,-TOP-MAPH-6); self.info:SetWidth(MAPW); self.info:SetJustifyH("LEFT")
    if self.info.SetWordWrap then self.info:SetWordWrap(true) end
    -- the arrow turns with you
    frame:SetScript("OnUpdate",function(_,dt)
        self:mapLive(dt)
        self.tick=(self.tick or 0)+dt
        if self.tick<.1 then return end
        self.tick=0
        self:point()
    end)
end
function page:point()
    if not ghost() then self.box:Hide() return end
    self.box:Show()
    local d,turn=corpse()
    if d then
        self.dist:SetText(string.format("%d yd",d))
        self.lastDist=d
    else
        self.dist:SetText("?")
        self.lastDist=nil
    end
    if turn then self.arrow:SetRotation(turn); self.arrow:SetVertexColor(1,1,1,1)
    else self.arrow:SetRotation(0); self.arrow:SetVertexColor(.4,.4,.4,1) end
end
-- the map: which continent, and the view that holds you and your corpse
function page:aimMap()
    local w=self.world
    if not w then return end
    local map=C.playerMap and C.playerMap()
    local cid=map and C.continentOf(map)
    w:setMap(cid)
    self.gx,self.gy=nil,nil
    if cid then
        local px,py=C.playerPosition(cid)
        if dead() then self.gx,self.gy=corpseOn(cid) end
        w.playerZone=w:zoneFor(map)
        w.goalZone=nil
        -- (jump there when the page opens and when the corpse is first known)
        local key=tostring(cid)..":"..tostring(self.gx~=nil)
        local way=self.gx and C.routeBox and C.routeBox(w,cid,px,py,key) or nil
        w:aim(px,py,self.gx,self.gy,self.gx~=nil,w.aimKey~=key,nil,way)
        w.aimKey=key
    end
    w:update()
    if C.renderMapOverlays then C.renderMapOverlays(w,cid) end
    w.markerState=nil
    w:player()
    self:placePin()
end
function page:placePin()
    local w=self.world
    local x,y
    if self.gx and w.drawn then x,y=w:normalized(self.gx,self.gy) end
    local on=x and x>=0 and x<=100 and y>=0 and y<=100 and true or false
    self.pin:SetShown(on); self.pinName:SetShown(on)
    if on then
        self.pin:ClearAllPoints()
        self.pin:SetPoint("CENTER",w.art,"TOPLEFT",x/100*w.w,-y/100*w.h)
    end
end
function page:mapLive(dt)
    if not self.world then return end
    self.mapTick=(self.mapTick or 0)+dt
    self.aimTick=(self.aimTick or 0)+dt
    if self.aimTick>=.5 then self.aimTick=0; self:aimMap() end
    if self.mapTick<1/15 then return end
    self.world:live(self.mapTick)
    self.mapTick=0
    self:placePin()
end
function page:leave()
    local back=self.back
    self.back=nil
    if C.currentPage and C.currentPage()=="death" then C.selectPage((back and back~="death") and back or "home",true) end
end
function page:refresh()
    local isDead,isGhost=dead(),ghost()
    local low=lowest()
    local sick=sickness()
    self.release:SetShown(isDead and not isGhost)
    local delay=num(call(GetCorpseRecoveryDelay)) or 0
    local near=self.lastDist and self.lastDist<=39
    self.retrieve:SetShown(isGhost and near and true or false)
    self.retrieveLabel:SetText(delay>0 and string.format("Retrieve corpse (%ds)",delay) or "Retrieve corpse")
    self.healer:SetShown(isGhost and self.xpLoss and true or false)
    self.repair:SetShown(not isDead or (low and low<.6) or false)
    local lines={}
    if isDead and not isGhost then
        self.title:SetText("You died")
        self.sub:SetText("Release your spirit, then run back to your corpse - or take the spirit healer's resurrection there.")
    elseif isGhost then
        self.title:SetText("Run back to your corpse")
        self.sub:SetText(near and "You're close enough: retrieve your corpse." or "Follow the map or the arrow. Talk to the spirit healer to come back where you are instead.")
    else
        self.title:SetText("You're back")
        self.sub:SetText(low and low<.6 and "Your gear is worn. Find a repair vendor?" or "")
    end
    lines[#lines+1]="Spirit healer: your gear loses 25% durability"..(sick and (", and Resurrection Sickness for "..sick) or ", and Resurrection Sickness")
    if low then lines[#lines+1]=string.format("Worn gear: the lowest piece is at %d%%",low*100+.5) end
    self.info:SetText(table.concat(lines,"\n"))
    self:point()
    self:aimMap()
end
C.register("death","Death",page,true)

do
    local ev=CreateFrame("Frame")
    for _,e in ipairs({"PLAYER_DEAD","PLAYER_ALIVE","PLAYER_UNGHOST","CONFIRM_XP_LOSS","PLAYER_ENTERING_WORLD","UPDATE_INVENTORY_DURABILITY"}) do
        pcall(ev.RegisterEvent,ev,e)
    end
    ev:SetScript("OnEvent",function(_,event)
        if event=="CONFIRM_XP_LOSS" then page.xpLoss=true; if C.refresh then C.refresh() end return end
        if event=="UPDATE_INVENTORY_DURABILITY" then return end
        local on=C.currentPage and C.currentPage()=="death"
        if event=="PLAYER_DEAD" then page.closed=nil end
        if not dead() and not on then C.cancelOpen("death") end
        if dead() then
            -- (closed with Back: not again until the next death)
            if not on and not page.closed then
                page.back=C.currentPage and C.currentPage() or "home"
                page.closed=nil
                C.openLater("death")
            end
        elseif on and (event=="PLAYER_ALIVE" or event=="PLAYER_UNGHOST") then
            page.xpLoss=nil
            -- (worn gear: the page stays, with Find repair)
            local low=lowest()
            if not (low and low<.6) then page:leave() elseif C.refresh then C.refresh() end
        end
    end)
end
