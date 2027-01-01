-- Home on a wide second screen (16:9): the guide's map fills the room to the
-- right of the pads, with your buffs and debuffs, the zone and the clock on
-- it, in place of the small minimap. Where that map has nothing to show (a
-- dungeon), the game's own minimap is docked there. The other pages use the
-- room themselves; on the Thor's own second screen there is none.
local _,C=...
local S={}
local X,BOTTOM=584,450
local function text(parent,size,point,x,y,color)
    local l=C.label(parent,size,color); l:SetFont(STANDARD_TEXT_FONT,size,"OUTLINE"); l:SetPoint(point,x,y)
    return l
end
function C.buildSide(root)
    if C.side==0 or not C.newGuideMap then return end
    local w=C.side
    local f=CreateFrame("Frame",nil,root)
    f:SetPoint("TOPLEFT",X,0); f:SetSize(w,BOTTOM); f:Hide()
    S.f=f
    local holder=CreateFrame("Frame",nil,f); holder:SetAllPoints(f)
    S.holder=holder
    S.map=C.newGuideMap(holder,w,BOTTOM,function(on) C.db.sideFollow=on or nil end)
    S.map.follow=C.db.sideFollow or false
    -- (no mouse to move over it: the buttons always show)
    S.map.controls:SetAlpha(1)
    S.map.keepControls=true
    -- the game's minimap: a square as wide as the room, the text below it
    local mini=CreateFrame("Frame",nil,f); mini:SetPoint("TOPLEFT"); mini:SetSize(w,w); mini:Hide()
    C.fill(mini,.075,.08,.09)
    S.mini=mini
    local tap=CreateFrame("Button",nil,mini); tap:SetAllPoints(mini)
    tap:SetScript("OnClick",function() C.selectPage("map") end)
    C.createMinimapDock(mini,nil,tap)
    local over=CreateFrame("Frame",nil,f)
    over:SetPoint("TOPLEFT"); over:SetPoint("BOTTOMRIGHT",0,24)
    over:SetFrameLevel(f:GetFrameLevel()+30)
    S.auras=C.newHomeAuras(over,over:GetFrameLevel())
    -- where you are and the time, above the map's own ETA (debuffs have the left)
    S.place=text(over,14,"BOTTOMRIGHT",-8,4,{.85,.9,.94}); S.place:SetJustifyH("RIGHT")
    f:SetScript("OnUpdate",function(_,dt)
        S.since=(S.since or 0)+dt
        if S.since<1/30 then return end
        local t=S.since; S.since=0
        if holder:IsShown() then pcall(S.map.live,S.map,t) end
    end)
end
-- Called after a page change, and twice a second.
function C.syncSide(page)
    local f=S.f
    if not f or InCombatLockdown() and f.IsProtected and f:IsProtected() then return end
    if page~="home" then f:Hide() return end
    f:Show()
    S.holder:Show()
    local ok,here=pcall(S.map.refresh,S.map)
    local map=ok and here and true or false
    S.holder:SetShown(map); S.mini:SetShown(not map)
    S.auras:refresh()
    local zone=C.text(GetZoneText and GetZoneText(),"")
    local sub=C.text(GetSubZoneText and GetSubZoneText(),"")
    S.place:SetText((sub~="" and sub or zone).."  "..C.text(date("%H:%M"),""))
end
C.sideState=S
