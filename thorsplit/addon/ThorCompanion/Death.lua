-- Death page: opens when you die and stays while you're a ghost.
--   Dead: Release spirit, and what the spirit healer costs.
--   Ghost: a big arrow to your corpse (turned with you) and how far it is;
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
-- your corpse from where you stand: yards, and the angle to turn (radians,
-- counter-clockwise from straight ahead); nil when the game won't say
local function corpse()
    local M=C_Map
    if not (M and M.GetBestMapForUnit and C_DeathInfo and C_DeathInfo.GetCorpseMapPosition) then return end
    local map=num(call(M.GetBestMapForUnit,"player"))
    if not map then return end
    local cp=call(C_DeathInfo.GetCorpseMapPosition,map)
    local pp=call(M.GetPlayerMapPosition,map,"player")
    if not (cp and pp and M.GetWorldPosFromMapPos) then return end
    local _,cw=call(M.GetWorldPosFromMapPos,map,cp)
    local _,pw=call(M.GetWorldPosFromMapPos,map,pp)
    if not (cw and pw) then return end
    local ok,dx,dy=pcall(function() return cw.x-pw.x,cw.y-pw.y end)
    if not ok or not num(dx) or not num(dy) then return end
    local dist=math.sqrt(dx*dx+dy*dy)
    -- (world x is north, y is west: the bearing counter-clockwise from north)
    local bearing=math.atan2(dy,dx)
    local facing=num(call(GetPlayerFacing))
    return dist,facing and (bearing-facing) or nil
end
local function sickness()
    local s=call(GetResSicknessDuration)
    return C.readable(s) and s and tostring(s) or nil
end

function page:build(frame)
    self.frame=frame
    self.title=C.label(frame,22,{.92,.95,.98}); self.title:SetPoint("TOPLEFT",4,-4); self.title:SetWidth(560); self.title:SetJustifyH("LEFT")
    self.sub=C.label(frame,14,{.75,.8,.84}); self.sub:SetPoint("TOPLEFT",4,-36); self.sub:SetWidth(560); self.sub:SetJustifyH("LEFT")
    if self.sub.SetWordWrap then self.sub:SetWordWrap(true) end
    -- the arrow and the distance
    local box=CreateFrame("Frame",nil,frame)
    box:SetPoint("TOPLEFT",4,-84); box:SetSize(200,200)
    C.fill(box,.06,.075,.09)
    self.arrow=box:CreateTexture(nil,"ARTWORK")
    self.arrow:SetTexture("Interface\\Minimap\\MinimapArrow")
    self.arrow:SetSize(120,120); self.arrow:SetPoint("CENTER",0,8)
    self.dist=C.label(box,20,{.92,.95,.98}); self.dist:SetPoint("BOTTOM",0,10)
    self.box=box
    -- what you can do
    local x=216
    local function act(label,fn,y)
        local b,bg,l=C.button(frame,label,250,40,fn)
        b:SetPoint("TOPLEFT",x,-84-y)
        l:SetFont(STANDARD_TEXT_FONT,16,"")
        return b,bg,l
    end
    self.release,self.releaseBg=act("Release spirit",function() call(RepopMe); C.refresh() end,0)
    self.retrieve,self.retrieveBg,self.retrieveLabel=act("Retrieve corpse",function() call(RetrieveCorpse); C.refresh() end,0)
    self.healer,self.healerBg=act("Accept the spirit healer",function()
        call(AcceptXPLoss)
        self.xpLoss=nil
        pcall(function() if StaticPopup_Hide then StaticPopup_Hide("XP_LOSS") end end)
        C.refresh()
    end,46)
    self.repair=act("Find repair",function() if C.findKind then C.findKind("repair") end end,92)
    self.done=act("Back",function() self.closed=true; self:leave() end,138)
    for _,b in ipairs({self.releaseBg,self.retrieveBg,self.healerBg}) do b:SetColorTexture(.16,.36,.2,1) end
    self.info=C.label(frame,13,{.75,.8,.84}); self.info:SetPoint("TOPLEFT",x,-84-188); self.info:SetWidth(350); self.info:SetJustifyH("LEFT")
    if self.info.SetWordWrap then self.info:SetWordWrap(true) end
    -- the arrow turns with you
    frame:SetScript("OnUpdate",function(_,dt)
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
        self.sub:SetText(near and "You're close enough: retrieve your corpse." or "Follow the arrow. Talk to the spirit healer to come back where you are instead.")
    else
        self.title:SetText("You're back")
        self.sub:SetText(low and low<.6 and "Your gear is worn. Find a repair vendor?" or "")
    end
    lines[#lines+1]="Spirit healer: your gear loses 25% durability"..(sick and (", and Resurrection Sickness for "..sick) or ", and Resurrection Sickness")
    if low then lines[#lines+1]=string.format("Worn gear: the lowest piece is at %d%%",low*100+.5) end
    self.info:SetText(table.concat(lines,"\n"))
    self:point()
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
