-- Run from repository root with Lua 5.1+.
unpack=unpack or table.unpack
STANDARD_TEXT_FONT="mock"
SlashCmdList={}
local log,frames={},{}
print=function(s) log[#log+1]=s end
local function new(parent)
    local f={parent=parent,scripts={},shown=true,scale=1,w=0,h=0}
    function f:SetSize(w,h) self.w,self.h=w,h end
    function f:SetClipsChildren(v) self.clips=v end
    function f:SetHitRectInsets(...) self.insets={...} end
    function f:GetHitRectInsets() return unpack(self.insets or {0,0,0,0}) end
    function f:GetWidth() return self.w end
    function f:GetHeight() return self.h end
    function f:SetWidth(w) self.w=w end
    function f:SetStatusBarTexture(texture) self.statusTexture=texture end
    function f:SetStatusBarColor(...) self.statusColor={...} end
    function f:SetMinMaxValues(a,b) self.range={a,b} end
    function f:SetValue(v) self.value=v end
    function f:SetFormattedText(fmt,...)
        local args={...}
        for i,v in ipairs(args) do if type(v)=="table" and v.secret then args[i]=v.value end end
        self:SetText(string.format(fmt,unpack(args)))
    end
    function f:GetParent() return self.parent end
    function f:SetParent(p) self.parent=p end
    function f:GetNumPoints() return self.point and 1 or 0 end
    function f:GetPoint() return unpack(self.point or {}) end
    function f:GetFrameStrata() return self.strata or "MEDIUM" end
    function f:SetFrameStrata(v) self.strata=v end
    function f:GetFrameLevel() return self.level or 1 end
    function f:SetFrameLevel(v) self.level=v end
    function f:SetScale(s) self.scale=s end
    function f:GetScale() return self.scale end
    function f:GetEffectiveScale() return self.scale end
    function f:SetScrollChild(child) self.scrollChild=child end
    function f:SetVerticalScroll(offset) self.scrollOffset=offset end
    function f:GetStringHeight() return math.max(16,math.ceil(#(self.text or "")/math.max(1,self.w/8))*16) end
    function f:SetWordWrap() end
    function f:SetMaxLines() end
    function f:SetPoint(...) self.point={...} end
    function f:SetAllPoints(p) self.allPoints=p end
    function f:ClearAllPoints() self.point=nil end
    function f:SetShown(v) self.shown=v end
    function f:Show() self.shown=true end
    function f:Hide() self.shown=false end
    function f:IsShown() return self.shown end
    function f:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
    function f:SetScript(k,v) self.scripts[k]=v end
    function f:SetAutoFocus() end
    function f:ClearFocus() end
    function f:GetText() return self.text or "" end
    function f:SetText(s)
        assert(s==nil or type(s)=="string" or type(s)=="number",
            "SetText expects text or a number, got "..type(s))
        self.text=s
    end
    for _,k in ipairs({"EnableMouse","EnableMouseWheel","SetColorTexture","SetTextColor","SetJustifyH","SetJustifyV","SetTexture","RegisterEvent"}) do f[k]=function() end end
    function f:SetTexture(file) self.file=file; self.atlas=nil end
    function f:GetTexture() return self.file end
    function f:SetAlpha(a) self.alpha=a end
    function f:GetAlpha() return self.alpha or 1 end
    function f:SetAtlas(a) self.atlas=a; self.file=nil end
    function f:GetAtlas() return self.atlas end
    function f:EnableMouse(v) self.mouse=v end
    function f:IsMouseEnabled() return self.mouse end
    function f:SetCooldown(a,b) self.cooldownStart,self.cooldownDuration=a,b end
    function f:GetCooldownTimes() return self.cooldownStart,self.cooldownDuration end
    function f:Clear() self.cooldownStart,self.cooldownDuration=nil,nil end
    function f:SetDrawLayer(layer,sub) self.drawLayer,self.sublevel=layer,sub end
    function f:SetTexCoord(a,b,c,d)
        assert(a>=-1e-8 and b<=1+1e-8 and c>=-1e-8 and d<=1+1e-8)
        self.texCoord={a,b,c,d}
    end
    function f:SetFont(path,size,flags)
        assert(type(path)=="string" and type(size)=="number" and type(flags)=="string",
            "SetFont requires font path, height and flags")
        self.font={path,size,flags}
        return true
    end
    function f:CreateTexture() return new(self) end
    function f:CreateLine()
        local l=new(self)
        function l:SetStartPoint(...) self.start={...} end
        function l:SetEndPoint(...) self.finish={...} end
        function l:SetThickness() end
        return l
    end
    function f:SetVertexColor() end
    function f:SetColorTexture(...) self.colorTexture={...} end
    function f:CreateFontString() return new(self) end
    frames[#frames+1]=f
    return f
end
hooksecurefunc=function(obj,method,hook)
    local original=obj[method]
    obj[method]=function(...) original(...); hook(...) end
end
CreateFrame=function(_,name,parent)
    local f=new(parent)
    if name then _G[name]=f end
    return f
end
local canvas=CreateFrame("Frame","ThorSplitBottom")
canvas:SetSize(620,540)
local controller=CreateFrame("Frame","ControllerForeverMockHUD")
controller:SetPoint("TOPLEFT")
local playerX,playerY=.4,.6
local explored=1
C_MapExplorationInfo={GetExploredMapTextures=function()
    local t={{textureWidth=300,textureHeight=100,offsetX=20,offsetY=30,fileDataIDs={101,102}}}
    if explored>1 then t[2]={textureWidth=64,textureHeight=64,offsetX=350,offsetY=100,fileDataIDs={103},isDrawOnTopLayer=true} end
    return t
end}
C_Map={GetBestMapForUnit=function() return 1 end,
       GetMapArtLayers=function() return {{layerWidth=512,layerHeight=256,tileWidth=256,tileHeight=256}} end,
       GetMapArtLayerTextures=function() return {1,2} end,
       GetPlayerMapPosition=function() return {GetXY=function() return playerX,playerY end} end}
GetZoneText=function() return "Test zone" end
C_QuestLog={GetNumQuestLogEntries=function() return 10 end,
    GetInfo=function(i) return {title="Quest "..i,questID=i} end,
    GetQuestObjectives=function(i) return {{text="Objective "..i}} end}
local bagSlots={
    ["0:1"]={itemID=1,hyperlink="|h[Test item]|h",stackCount=5,quality=2,iconFileID=1001},
    ["0:2"]={itemID=2,hyperlink="|h[Test gear]|h",stackCount=1,quality=3,iconFileID=1002},
}
local held
local moves=0
local inCombat=false
CursorHasItem=function() return held~=nil end
InCombatLockdown=function() return inCombat end
ClearCursor=function() if held then bagSlots["0:1"]=held; held=nil end end
local bagCapacity=4
C_Container={GetContainerNumSlots=function(b) return b==0 and bagCapacity or 0 end,
    GetContainerItemInfo=function(b,s) return bagSlots[b..":"..s] end,
    PickupContainerItem=function(b,s)
        moves=moves+1
        local k=b..":"..s
        bagSlots[k],held=held,bagSlots[k]
    end,
    SplitContainerItem=function(b,s,n)
        moves=moves+1
        local o=bagSlots[b..":"..s]
        held={itemID=o.itemID,hyperlink=o.hyperlink,stackCount=n,quality=o.quality,iconFileID=o.iconFileID}
        o.stackCount=o.stackCount-n
    end}
C_Item={GetItemInfoInstant=function(id) return id,id==1 and "Consumable" or "Armor","Test subtype",id==2 and "INVTYPE_CHEST" or "INVTYPE_NON_EQUIP",1000+id,id==1 and 0 or 4 end}
C_TooltipInfo={GetBagItem=function(b,s) return {lines={{leftText="Item"},{leftText="Test tooltip"}}} end}
local bagsOpened=false
OpenAllBags=function() bagsOpened=true end
UnitName=function() return "Test character" end
UnitLevel=function() return 20 end
GetMoney=function() return 12345 end
C_AddOns={IsAddOnLoaded=function() return true end}
PolestarGuideFrame=CreateFrame("Frame","PolestarGuideFrame")
PolestarGuideFrame:SetPoint("TOPRIGHT")
local active=true
local step=1
local guideReads=0
local guideData={title="Westfall guide"}
local pins={
    ["nav.target"]={{map=1,x=60,y=40,icon="map:target",color={1,1,0,1}}},
    ["nav.areas"]={{c=1,hull={40,40,50,40,50,50,40,50},areaOnly=true}},
    ["quests.available"]={{map=1,x=43,y=61,icon="map:quest-available",size=14}},
    ["rares.rare"]={{map=1,x=38,y=57,icon="map:rare",size=14}},
    ["maps.inns"]={{map=2,x=45,y=62,icon="map:inn"}},
}
Polestar={
    Engine={
        GetGuide=function() return active and guideData or nil end,
        GetStepIndex=function() return step end,
        GetStepCount=function() return 2 end,
        Next=function() step=math.min(2,step+1) end,
        Prev=function() step=math.max(1,step-1) end,
        GetStepView=function(i) guideReads=guideReads+1; return {title="Test step "..i,current=1,goals={{index=1,text=i==1 and "Find the target" or string.rep("Long objective text ",35),countText="1/2",map=1,status="active"}}} end,
        GetWhileHereList=function() return {{text="Gather herbs"}} end,
    },
    Pins={GetLayer=function(name) return pins[name] end},
    Compat={WorldToMap=function(c,x,y,id) if c==id then return x,y end end,
        MapToWorld=function(id,x,y) return id,x,y end,
        ItemIcon=function(id) return id==2770 and 9981 or 9983 end},
    Nodes={Selected=function() return {1,2} end,Kinds=function() return {{name="Copper Vein",line=186,icon=2770},{name="Peacebloom",line=182,icon=2447}} end,
        SpawnsIn=function(w,p) assert(p.c==1); return {n=1,x={w.line==186 and 45 or 46},y={63}} end},
    Nav={
        GetTarget=function() return {map=1,x=60,y=40} end,
        GetRouteGeometry=function() return {legs={{kind="walk",current=true,pts={{1,40,50},{1,60,40}}}}} end,
    },
}
C_Map.GetMapInfo=function() return {name="Test map"} end
C_QuestLog.GetQuestsOnMap=function(id) return {{questID=20,x=.41,y=.59,isQuestStart=true}} end
C_AreaPoiInfo={GetAreaPOIForMap=function() return {100} end,GetAreaPOIInfo=function() return {position={GetXY=function() return .42,.56 end},atlasName="test-poi"} end}
C_VignetteInfo={GetVignettes=function() return {"rare1"} end,GetVignetteInfo=function() return {atlasName="test-vignette"} end,
    GetVignettePosition=function() return {GetXY=function() return .35,.62 end} end}
local hbdIcon=new()
hbdIcon:SetTexture(9982); hbdIcon:Hide()
local hbd={GetZoneCoordinatesFromWorldInstance=function(_,x,y,c,id) if c==id then return x,y end end}
local hbdPins={worldmapPins={[hbdIcon]={x=.38,y=.61,instanceID=1}},minimapPins={[hbdIcon]={x=.38,y=.61,instanceID=1}}}
LibStub={GetLibrary=function(_,name) if name=="HereBeDragons-2.0" then return hbd elseif name=="HereBeDragons-Pins-2.0" then return hbdPins end end}
local herbs,ore=false,true
C_Minimap={GetNumTrackingTypes=function() return 2 end,
    GetTrackingInfo=function(i) return i==1 and {name="Find Herbs",spellID=2383,active=herbs} or {name="Find Minerals",spellID=2580,active=ore} end}
local helpful={{icon=9971,applications=2,duration=30,expirationTime=50}}
local harmful={{icon=9972,applications=1,duration=10,expirationTime=20}}
C_UnitAuras={GetAuraDataByIndex=function(unit,i,filter) assert(unit=="player"); return (filter=="HELPFUL" and helpful or harmful)[i] end}

local hp,power,powerType=80,60,"ENERGY"
local manaValue,manaMax=75,200
local xp,xpMax,restedXP=400,1000,250
local questXPEnabled=true
UnitXP=function() return xp end
UnitXPMax=function() return xpMax end
GetXPExhaustion=function() return restedXP end
IsResting=function() return true end
GetMaxPlayerLevel=function() return 60 end
Polestar.QoL={On=function(key) return key=="questXPOverlay" and questXPEnabled end,
    QuestXP={total=300,count=2,left=1}}
local function secret(n) return {secret=true,value=n} end
issecretvalue=function(v) return type(v)=="table" and v.secret==true end
local playerClass="DRUID"
UnitClass=function() return playerClass,playerClass end
RAID_CLASS_COLORS={DRUID={r=1,g=.49,b=.04},PRIEST={r=1,g=1,b=1}}
UnitHealth=function() return hp end
UnitHealthMax=function() return 100 end
UnitPowerType=function() return powerType=="MANA" and 0 or powerType=="RAGE" and 1 or 3,powerType end
UnitPower=function(_,kind) return kind==0 and powerType~="MANA" and manaValue or power end
UnitPowerMax=function(_,kind) return kind==0 and powerType~="MANA" and manaMax or 100 end
GetTime=function() return 1 end
local casting=false
UnitCastingInfo=function() if casting then return "Test cast",nil,nil,0,2000 end end
local nativeParent=new()
GamepadMainActionBarFrame=CreateFrame("Frame","GamepadMainActionBarFrame",nativeParent)
local cfRedraws,cfSetNows,cfBarShows=0,0,0
local cfPaused=false
local cfPicture=CreateFrame("Frame","ControllerForeverPadDisplay",nativeParent)
cfPicture:SetPoint("TOPLEFT",nativeParent,"TOPLEFT",5,-5)
local compact,cfLayout=false,"cross"
local symbols,empty,inline,fade,name=false,false,true,true,false
local arrangement="honeycomb"
local symbolSetting="hidden"
local cluster=CreateFrame("Frame",nil,cfPicture)
cluster:SetPoint("CENTER",cfPicture,"CENTER",0,0)
local crossPositions={{-160,0},{-120,40},{-80,0},{-120,-40},{80,0},{120,40},{160,0},{120,-40}}
for i,xy in ipairs(crossPositions) do
    local f=CreateFrame("Frame","ControllerForeverPad"..i,cluster)
    f:SetSize(40,40)
    f:SetPoint("CENTER",cluster,"CENTER",xy[1],xy[2])
end
ControllerForever={PadDisplay={layout=function() return cfLayout end,setLayout=function(v) cfLayout=v end,
        setMode=function(mode) cfLayout=mode=="ff" and "cross" or "compact" end,
        arrangement=function() return arrangement end,setArrangement=function(v) arrangement=v end,
        clusterFrame=function(set) if set=="top" then return cluster end end,
        -- Deliberately bogus stale row geometry, which must not be used.
        rowRect={-9999,9999,-1,1},
        redrawSoon=function() cfRedraws=cfRedraws+1; ControllerForever.PadDisplay.placed="ready"; ControllerForever.PadDisplay.spotStamp="ready" end,
        setNow=function() cfSetNows=cfSetNows+1; if GamepadMainActionBarFrame:IsVisible() then cfPicture:Show(); cluster:Show() end end,
        showBarNow=function() assert(not inCombat); cfBarShows=cfBarShows+1; GamepadMainActionBarFrame:Show() end,
        isEnabled=function() return true end},
    RuleBar={isPaused=function() return cfPaused end,isGamepadOn=function() return true end,symbolSetting=function() return symbolSetting end,setPadStyle=function(v) symbolSetting=v end},
    RowBar={compact=function() return compact end,setCompact=function(v) compact=v end,
        compactSymbolsOn=function() return symbols end,setCompactSymbols=function(v) symbols=v end,
        compactEmptyOn=function() return empty end,setCompactEmpty=function(v) empty=v end,
        compactInline=function() return inline end,setCompactInline=function(v) inline=v end,
        compactFadeSaved=function() return fade end,setCompactFade=function(v) fade=v end,
        compactNameOn=function() return name end,setCompactName=function(v) name=v end}}
local extras={}
for i,key in ipairs({"L3","LB","SE","ST","RB","R3"}) do
    local f=CreateFrame("Button","ControllerForeverShoulder"..key,nativeParent)
    f:SetPoint("TOPLEFT",nativeParent,"TOPLEFT",i*20,0)
    f.mouse=true
    f.IsProtected=function() return true end
    f.icon=f:CreateTexture()
    f.icon:SetTexture(2000+i)
    f.cooldown=CreateFrame("Cooldown",nil,f)
    f.binding=key
    local originalEnable=f.EnableMouse
    f.EnableMouse=function(self,v)
        assert(not inCombat,"protected mouse change in combat")
        originalEnable(self,v)
    end
    -- Fail immediately if ThorCompanion tries to move a protected button.
    f.SetPoint=function() error("protected SetPoint") end
    f.SetParent=function() error("protected SetParent") end
    extras[i]=f
end
local mapParent=new()
MinimapCluster=CreateFrame("Frame","MinimapCluster",mapParent)
MinimapCluster:SetSize(192,212)
MinimapCluster:SetPoint("TOPRIGHT",mapParent,"TOPRIGHT",-8,-8)
MinimapCluster:SetScale(.85)
Minimap=CreateFrame("Frame","Minimap",MinimapCluster)
Minimap:SetSize(140,140)
Minimap:SetPoint("TOPLEFT",MinimapCluster,"TOPLEFT",20,-30)
local squareMask="Interface\\BUTTONS\\WHITE8X8"
local originalMask="mock-configured-round-mask"
Minimap.mask=originalMask
Minimap.SetMaskTexture=function(self,v) self.mask=v end
-- This game exposes no mask getter; CF's plan supplies the original.
ControllerForever.Skins={settings=function() return {} end,
    planMinimap=function() return {mask=originalMask} end,minimapState={}}
MinimapBackdrop=CreateFrame("Frame","MinimapBackdrop",Minimap)
MinimapCompassTexture=MinimapBackdrop:CreateTexture()
MinimapCompassTexture:SetAlpha(.8)
local legacyBorder=MinimapBackdrop:CreateTexture()
legacyBorder:SetTexture("Interface\\Minimap\\UI-Minimap-Border")
local realPin=MinimapBackdrop:CreateTexture()
realPin:SetTexture(123456)
MinimapBackdrop.GetRegions=function() return MinimapCompassTexture,legacyBorder,realPin end
local cfEdge=CreateFrame("Frame",nil,Minimap)
ControllerForever.Skins.minimapState.edge=cfEdge
local xpRing=CreateFrame("Frame",nil,Minimap)
ControllerForever.XPRing={ring=xpRing}
local diel=CreateFrame("Frame",nil,MinimapCluster)
MinimapCluster.DielFrame=diel
diel:SetPoint("TOP",MinimapCluster,"TOP",0,10)
Minimap.GetChildren=function() return MinimapBackdrop,cfEdge,xpRing end
local nativeZoom=2
Minimap.GetZoom=function() return nativeZoom end
Minimap.GetZoomLevels=function() return 6 end
Minimap.SetZoom=function(_,v) nativeZoom=v end
-- CF skins can make the map and chrome exceed the cluster's reported size.
-- Coordinates are in the individual frame's scaled units, not parent units.
local nativeHeader=CreateFrame("Frame",nil,MinimapCluster)
nativeHeader:SetSize(180,26)
MinimapCluster.GetCenter=function() return 500/MinimapCluster:GetScale(),400/MinimapCluster:GetScale() end
Minimap.GetEffectiveScale=function() return MinimapCluster:GetScale()*Minimap:GetScale() end
Minimap:SetScale(1.5)
Minimap.GetRect=function()
    local k=Minimap:GetEffectiveScale()
    local cx,cy=500/k,400/k
    return cx-65,cy-100,140,140
end
nativeHeader.GetEffectiveScale=function() return MinimapCluster:GetScale() end
nativeHeader.GetRect=function()
    local k=nativeHeader:GetEffectiveScale()
    return 500/k-100,400/k+90,180,26
end
MinimapCluster.GetChildren=function() return Minimap,nativeHeader,diel end
local ns={}
assert(loadfile("thorsplit/addon/ThorCompanion/Core.lua"))("ThorCompanion",ns)
local events=frames[#frames]
assert(loadfile("thorsplit/addon/ThorCompanion/Panels.lua"))("ThorCompanion",ns)
assert(loadfile("thorsplit/addon/ThorCompanion/Inventory.lua"))("ThorCompanion",ns)
assert(loadfile("thorsplit/addon/ThorCompanion/MapMarkers.lua"))("ThorCompanion",ns)
assert(loadfile("thorsplit/addon/ThorCompanion/WorldMapDock.lua"))("ThorCompanion",ns)
assert(loadfile("thorsplit/addon/ThorCompanion/Guide.lua"))("ThorCompanion",ns)
assert(loadfile("thorsplit/addon/ThorCompanion/Auras.lua"))("ThorCompanion",ns)
assert(loadfile("thorsplit/addon/ThorCompanion/MinimapDock.lua"))("ThorCompanion",ns)
assert(loadfile("thorsplit/addon/ThorCompanion/Home.lua"))("ThorCompanion",ns)
events.scripts.OnEvent(events,"ADDON_LOADED","ThorCompanion")
local function tick() events.scripts.OnUpdate(events,.5) end
local cmd=SlashCmdList.THORCOMPANION
tick()
assert(not ThorCompanionDashboard)
cmd("on")
local root=assert(ThorCompanionDashboard)
assert(root:IsVisible() and root.parent==canvas)
assert(root:GetScale()==math.min(620/600,540/520))
local function visibleText(s)
    for _,f in ipairs(frames) do
        if f:IsVisible() and type(f.text)=="string" and string.find(f.text,s,1,true) then return true end
    end
    return false
end
assert(ThorCompanionDB.page=="home" and visibleText("Health  80 / 100") and visibleText("Energy  60 / 100"))
assert(visibleText("Find the target"))
local function visibleArt(file,atlas)
    for _,f in ipairs(frames) do
        if f:IsVisible() and ((file and f.file==file) or (atlas and f.atlas==atlas)) then return f end
    end
end
assert(not visibleText("Open Guide"))
local buff=assert(visibleArt(9971)); local debuff=assert(visibleArt(9972))
assert(buff.parent.point[1]=="TOPLEFT" and debuff.parent.point[1]=="BOTTOMLEFT")
assert(visibleArt("Interface/AddOns/Polestar/Media/Map/icon-quest-available"))
assert(visibleArt("Interface/AddOns/Polestar/Media/Map/icon-rare"))
assert(visibleArt(9981) and visibleArt(9982))
assert(not visibleArt(9983))
ore=false; herbs=true; tick()
assert(not visibleArt(9981) and visibleArt(9983))
herbs=false; tick()
assert(not visibleArt(9981) and not visibleArt(9983))
ore=true; tick()
assert(visibleArt(9981))

assert(visibleArt(nil,"test-poi") and visibleArt(nil,"test-vignette") and visibleArt(nil,"QuestNormal"))
assert(not visibleArt("Interface/AddOns/Polestar/Media/Map/icon-inn"))
harmful={}; tick(); assert(not debuff:IsVisible())
for i=2,14 do helpful[i]={icon=9971,applications=1} end
local function exactText(t)
    for _,f in ipairs(frames) do if f:IsVisible() and f.text==t then return true end end
end
tick(); assert(exactText("+3"))
for i=14,2,-1 do helpful[i]=nil end
tick(); assert(not exactText("+3"))
local function zoomTap(t)
    for _,f in ipairs(frames) do
        if f:IsVisible() and f.text==t and f.parent.scripts.OnClick then f.parent.scripts.OnClick(); return end
    end
    error("no zoom control "..t)
end
zoomTap("+"); tick(); assert(math.abs(ThorCompanionDB.homeZoom-5.6)<.00001)
zoomTap("-"); tick(); assert(math.abs(ThorCompanionDB.homeZoom-4)<.00001)
-- Native experiment never changes zoom settings on the custom preview.
assert(ns.setMinimapMode("fit"))
ns.syncMinimapDock(true)
assert(ns.nativeMinimapActive() and MinimapCluster:GetParent()~=mapParent and Minimap:GetParent()==MinimapCluster)
assert(MinimapCluster:GetScale()<1 and not visibleArt(9981))
-- Visible bounds relative to cluster: map left=-97.5, right=112.5,
-- bottom=-150, top=60; 9% padding extends bottom to -168.9.
-- Header extends the upper edge to 116; fit that full height.
local slot=MinimapCluster:GetParent()
local expected=slot:GetHeight()/(116+168.9)
assert(math.abs(MinimapCluster:GetScale()-expected)<.00001)
assert(math.abs(MinimapCluster.point[5]-26.45)<.00001)
local previousFit=MinimapCluster:GetScale()
Minimap:SetScale(2)
ns.syncMinimapDock(true)
assert(MinimapCluster:GetScale()<previousFit,"changed skin geometry must refit")
Minimap:SetScale(1.5)
ns.syncMinimapDock(true)
zoomTap("+"); assert(nativeZoom==3 and math.abs(ThorCompanionDB.homeZoom-4)<.00001)
inCombat=true
assert(not ns.setMinimapMode("custom"))
ns.syncMinimapDock(false); assert(ns.nativeMinimapActive())
inCombat=false
assert(ns.setMinimapMode("custom")); assert(not ns.nativeMinimapActive())
assert(MinimapCluster:GetParent()==mapParent and MinimapCluster:GetScale()==.85 and MinimapCluster.point[1]=="TOPRIGHT")
-- New native rectangle sizes the actual renderer, not its nominal cluster.
assert(ns.setMinimapMode("native")); ns.syncMinimapDock(true)
assert(ns.nativeMinimapActive())
local dock=MinimapCluster:GetParent()
local function rectFits()
    local k=Minimap:GetEffectiveScale()/dock:GetEffectiveScale()
    assert(math.abs(Minimap:GetWidth()*k-dock:GetWidth())<.001)
    assert(math.abs(Minimap:GetHeight()*k-dock:GetHeight())<.001)
    assert(Minimap:GetWidth()>Minimap:GetHeight() and Minimap.point[2]==dock)
end
rectFits()
assert(dock.clips and ns.minimapDockStatus():find("rectangle 256x143",1,true))
-- Styling is deferred until the dock is known to work.
assert(Minimap.mask==originalMask)
MinimapBorder=MinimapCluster -- ambiguous name must never hide renderer ancestor
ns.syncMinimapDock(true)
assert(MinimapCluster:GetAlpha()==1)
MinimapBorder=nil
assert(Minimap.mask==squareMask and ns.minimapDockStatus():find("square mask",1,true))
assert(MinimapCompassTexture:GetAlpha()==0 and legacyBorder:GetAlpha()==0 and cfEdge:GetAlpha()==0 and xpRing:GetAlpha()==0)
assert(realPin:GetAlpha()==1 and realPin:IsShown())
assert(diel.point[1]=="TOP" and diel.point[2]==MinimapCluster and diel:GetAlpha()==0)
-- Reapply the rectangle when an external skin reassigns its native mask.
local newMask="mock-new-mask"
Minimap:SetMaskTexture(newMask)
MinimapCompassTexture:SetAlpha(.6)
ns.syncMinimapDock(true)
assert(Minimap.mask==squareMask and MinimapCompassTexture:GetAlpha()==0)
assert(realPin:GetAlpha()==1)
Minimap:SetScale(2); ns.syncMinimapDock(true); rectFits()
Minimap:SetScale(1.5); ns.syncMinimapDock(true); rectFits()
-- A competing skin that repeatedly resets the map's own rectangle falls back
-- rather than hammering layout every update.
for i=1,3 do
    Minimap:SetSize(140,140); ns.syncMinimapDock(true)
end
assert(ns.minimapDockStatus():find("aspect fit",1,true) and not dock.clips)
assert(Minimap.mask==newMask and MinimapCompassTexture:GetAlpha()==.6 and legacyBorder:GetAlpha()==1 and cfEdge:GetAlpha()==1 and xpRing:GetAlpha()==1)
assert(diel.point[1]=="TOP" and diel.point[2]==MinimapCluster and diel:GetAlpha()==0)
assert(ns.setMinimapMode("custom"))
assert(diel:GetAlpha()==1)
assert(Minimap:GetWidth()==140 and Minimap:GetHeight()==140 and Minimap.point[2]==MinimapCluster and Minimap.point[1]=="TOPLEFT")
assert(ns.setMinimapMode("native")); ns.syncMinimapDock(true); rectFits()
assert(ns.setMinimapMode("fit")); ns.syncMinimapDock(true)
assert(Minimap.mask==newMask and MinimapCompassTexture:GetAlpha()==.6)
assert(Minimap:GetWidth()==140 and Minimap:GetHeight()==140 and Minimap.point[2]==MinimapCluster)
assert(ns.setMinimapMode("custom"))
-- A failed decoration scan must not hide or undock the live minimap.
local oldRegions=MinimapBackdrop.GetRegions
MinimapBackdrop.GetRegions=function() error("simulated cosmetic failure") end
assert(ns.setMinimapMode("native")); ns.syncMinimapDock(true); ns.syncMinimapDock(true)
assert(ns.nativeMinimapActive() and ns.minimapDockSummary():find("plain",1,true))
assert(Minimap.mask==newMask and Minimap:IsVisible())
MinimapBackdrop.GetRegions=oldRegions
assert(ns.setMinimapMode("plain")); ns.syncMinimapDock(true); ns.syncMinimapDock(true)
assert(ns.nativeMinimapActive() and Minimap.mask==newMask and MinimapCompassTexture:GetAlpha()==.6 and diel:GetAlpha()==0)
-- A late login reanchor should get a limited retry, not permanent fallback.
MinimapCluster:ClearAllPoints(); MinimapCluster:SetPoint("TOPRIGHT",mapParent,"TOPRIGHT",5,0)
ns.syncMinimapDock(true)
assert(ns.nativeMinimapActive() and MinimapCluster:GetPoint()=="CENTER")
for i=1,3 do ns.syncMinimapDock(true) end
assert(ns.nativeMinimapActive() and MinimapCluster:GetParent()~=mapParent)
assert(ns.setMinimapMode("custom"))
Minimap.IsProtected=function() return true end
assert(ns.setMinimapMode("native")); ns.syncMinimapDock(true)
assert(not ns.nativeMinimapActive() and MinimapCluster:GetParent()==mapParent)
assert(ns.minimapDockStatus():find("protected/forbidden",1,true))
Minimap.IsProtected=nil
assert(ns.setMinimapMode("custom"))
-- A protected cluster must not be moved, but its independent ordinary map can dock.
MinimapCluster.IsProtected=function() return true end
Minimap:Hide(); Minimap:SetAlpha(0)
assert(ns.setMinimapMode("native")); ns.syncMinimapDock(true)
assert(ns.nativeMinimapActive() and MinimapCluster:GetParent()==mapParent)
assert(Minimap:GetParent()~=MinimapCluster and Minimap:IsShown() and Minimap:GetAlpha()==1)
assert(ns.minimapDockStatus():find("Native minimap docked (Minimap;",1,true))
assert(ns.setMinimapMode("custom"))
assert(Minimap:GetParent()==MinimapCluster and not Minimap:IsShown() and Minimap:GetAlpha()==0)
MinimapCluster.IsProtected=nil; Minimap:Show(); Minimap:SetAlpha(1)
-- CF opacity changes must not undock Home in either minimap mode.
ControllerForever.Skins.minimapAlpha=function(alpha)
    MinimapCluster:SetAlpha(alpha)
    Minimap:SetShown(alpha>0)
end
assert(ns.setMinimapMode("plain")); ns.syncMinimapDock(true)
local nativeHost=MinimapCluster:GetParent()
inCombat=true
ControllerForever.Skins.minimapAlpha(0)
assert(MinimapCluster:GetAlpha()==1 and Minimap:IsShown())
ns.syncMinimapDock(true)
assert(ns.nativeMinimapActive() and MinimapCluster:GetParent()==nativeHost)
inCombat=false
MinimapCluster:SetParent(mapParent); MinimapCluster:SetPoint("TOPRIGHT",mapParent,"TOPRIGHT",10,10)
ns.syncMinimapDock(true)
assert(ns.nativeMinimapActive() and MinimapCluster:GetParent()==nativeHost)
ControllerForever.Skins.minimapAlpha(.6)
assert(MinimapCluster:GetAlpha()==1)
assert(ns.setMinimapMode("custom"))
assert(MinimapCluster:GetAlpha()==.6)
MinimapCluster:SetAlpha(1)
-- OpenMap MiniMap body owns its own renderer geometry and deliberately
-- makes native terrain transparent. Dock the cluster and painted body.
local omm=CreateFrame("Frame",nil,MinimapCluster)
omm:SetSize(240,150)
omm:SetPoint("TOPLEFT",MinimapCluster,"TOPLEFT",3,-8)
omm.GetEffectiveScale=function() return MinimapCluster:GetScale() end
omm.GetScript=function(self,k) return self.scripts[k] end
local ommWheel=0
omm:SetScript("OnMouseWheel",function(_,d) ommWheel=ommWheel+d end)
MinimapCluster.GetChildren=function() return Minimap,nativeHeader,diel,omm end
Minimap:ClearAllPoints(); Minimap:SetPoint("CENTER",omm,"CENTER",0,0)
Minimap:SetAlpha(0)
assert(ns.setMinimapMode("openmap")); ns.syncMinimapDock(true); ns.syncMinimapDock(true)
assert(ns.nativeMinimapActive() and ns.minimapDockSummary()=="OpenMap MiniMap")
assert(Minimap:GetAlpha()==0 and Minimap.point[2]==omm and Minimap:GetWidth()==140 and Minimap.mask==newMask)
assert(omm.point[1]=="CENTER" and omm.point[2]==MinimapCluster:GetParent())
assert(ns.zoomNativeMinimap(1) and ommWheel==1)
local ommHost=MinimapCluster:GetParent()
inCombat=true
ControllerForever.Skins.minimapAlpha(0)
assert(MinimapCluster:GetAlpha()==1 and Minimap:IsShown() and Minimap:GetAlpha()==0)
ns.syncMinimapDock(true)
assert(ns.nativeMinimapActive() and MinimapCluster:GetParent()==ommHost)
inCombat=false
MinimapCluster:SetParent(mapParent); MinimapCluster:SetPoint("TOPRIGHT",mapParent,"TOPRIGHT",5,0)
omm:SetPoint("TOPLEFT",MinimapCluster,"TOPLEFT",3,-8)
ns.syncMinimapDock(true)
assert(ns.nativeMinimapActive() and MinimapCluster:GetParent()==ommHost and omm.point[2]==ommHost)
ControllerForever.Skins.minimapAlpha(1)
-- OMM's actual inherited OnHide hook explicitly hides the painted body.
cmd("guide"); omm:Hide()
omm:SetPoint("TOPLEFT",MinimapCluster,"TOPLEFT",4,-16)
events.scripts.OnUpdate(events,.04)
assert(omm.point[2]==ommHost and not omm:IsShown(),"repair hidden body before combat")
for i=1,8 do tick() end
assert(ns.nativeMinimapActive() and MinimapCluster:GetParent()==ommHost and not omm:IsShown())
inCombat=true
events.scripts.OnEvent(events,"PLAYER_REGEN_DISABLED")
assert(ThorCompanionDB.page=="guide" and omm:IsShown() and MinimapCluster:GetParent()==ommHost)
inCombat=false
events.scripts.OnEvent(events,"PLAYER_REGEN_ENABLED")
omm:Hide()
for i=1,8 do tick() end
assert(ns.nativeMinimapActive() and MinimapCluster:GetParent()==ommHost)
cmd("home")
assert(omm:IsShown() and MinimapCluster:GetParent()==ommHost)
assert(ns.setMinimapMode("custom"))
assert(omm.point[1]=="TOPLEFT" and omm.point[2]==MinimapCluster and Minimap:GetAlpha()==0)
-- A delayed provider after login must recover after the two fast retries.
omm:Hide()
Minimap:SetPoint("TOPLEFT",MinimapCluster,"TOPLEFT",0,0)
assert(ns.setMinimapMode("openmap"))
for i=1,9 do tick() end
assert(not ns.nativeMinimapActive())
Minimap:SetPoint("CENTER",omm,"CENTER",0,0)
for i=1,12 do tick() end
assert(ns.nativeMinimapActive() and omm:IsShown())
assert(ns.setMinimapMode("custom"))
assert(ns.setMinimapMode("native")); tick()
assert(ns.minimapDockSummary()=="OpenMap MiniMap" and Minimap.point[2]==omm)
assert(ns.setMinimapMode("custom"))
MinimapCluster.GetChildren=function() return Minimap,nativeHeader,diel end
Minimap:ClearAllPoints(); Minimap:SetPoint("TOPLEFT",MinimapCluster,"TOPLEFT",0,0)
Minimap:SetAlpha(1); omm:Hide()
tick()


local function barWithText(prefix)
    for _,f in ipairs(frames) do
        if f:IsVisible() and type(f.text)=="string" and f.text:sub(1,#prefix)==prefix
            and f.parent.statusTexture then return f.parent,f end
    end
end
local health,healthText=barWithText("Health")
local energy=barWithText("Energy")
assert(health.statusColor[1]==1 and health.statusColor[2]==.49 and health.statusColor[3]==.04)
assert(energy.statusColor[1]==.75 and energy.statusColor[2]==.58)
assert(healthText.font[3]=="OUTLINE")
local flatBars=0
for _,f in ipairs(frames) do
    if f:IsVisible() and f.statusTexture then
        assert(f.statusTexture=="Interface/Buttons/WHITE8X8")
        flatBars=flatBars+1
    end
end
assert(flatBars==5,"health, resource, mana overlay, cast and XP bars must be flat")
local manaStrip
for _,f in ipairs(frames) do
    if f.parent==energy and f.statusTexture then manaStrip=f end
end
assert(manaStrip and manaStrip:IsVisible() and manaStrip.h==4 and manaStrip.w==energy.w)
assert(manaStrip.value==75 and manaStrip.range[2]==200)
powerType="RAGE"; manaValue=120; tick()
assert(manaStrip:IsVisible() and manaStrip.value==120 and visibleText("Rage  60 / 100"))
manaValue=secret(90); tick()
assert(manaStrip:IsVisible() and manaStrip.value==manaValue)
manaValue=75; powerType="MANA"; tick()
assert(not manaStrip:IsShown())
powerType="ENERGY"; tick()
assert(manaStrip:IsShown())
assert(not visibleText("Show PS") and not visibleText("Hide"),"Home utility controls must stay hidden")
local xpBar=barWithText("Lv 20")
assert(xpBar.w==576 and xpBar.h==22 and xpBar.point[3]==-428)
assert(xpBar.value==400 and visibleText("40.0% XP"))
assert(visibleText("Rested +25.0%") and visibleText("Turn-ins +30.0%"))
local restSegment,questSegment
for _,f in ipairs(frames) do
    if f.parent==xpBar and f.colorTexture then
        if f.colorTexture[1]==.38 then restSegment=f end
        if f.colorTexture[1]==91/255 then questSegment=f end
    end
end
local function near(a,b) return math.abs(a-b)<.00001 end
assert(near(restSegment.w,576*.25) and near(questSegment.w,576*.30))
assert(restSegment.h==5 and questSegment.h==17)
assert(near(restSegment.point[4],576*.4) and near(questSegment.point[4],576*.4))
-- Polestar's selection changes without any quest rescanning in ThorCompanion.
Polestar.QoL.QuestXP.total=900
tick()
assert(near(questSegment.w,576*.6) and visibleText("level up"))
questXPEnabled=false; tick()
assert(not questSegment:IsShown() and restSegment:IsShown())
questXPEnabled=true; Polestar.QoL.QuestXP.total=0; tick()
assert(not questSegment:IsShown() and not visibleText("Turn-ins"))
local savedQoL=Polestar.QoL
Polestar.QoL=nil; tick()
assert(not questSegment:IsShown() and restSegment:IsShown())
Polestar.QoL=savedQoL
xp=secret(400); tick()
assert(visibleText("XP unavailable") and not restSegment:IsShown() and not questSegment:IsShown())
xp=400; restedXP=0; Polestar.QoL.QuestXP.total=300; tick()
assert(not restSegment:IsShown() and questSegment.h==22)
restedXP=250; tick()
assert(not visibleText("Show PS") and not visibleText("Hide"))

playerClass="PRIEST"; tick()
assert(health.statusColor[1]==1 and health.statusColor[2]==1 and health.statusColor[3]==1)
playerClass="UNKNOWN"; tick()
assert(health.statusColor[1]==.19 and health.statusColor[2]==.56 and health.statusColor[3]==.33)
C_ClassColor={GetClassColor=function(class) if class=="MAGE" then return {r=.25,g=.78,b=.92} end end}
playerClass="MAGE"; tick()
assert(health.statusColor[1]==.25 and health.statusColor[2]==.78 and health.statusColor[3]==.92)
playerClass="DRUID"; tick()

local function homeTap(t)
    for _,f in ipairs(frames) do
        if f:IsVisible() and f.text==t and f.parent.scripts.OnClick then f.parent.scripts.OnClick(); return end
    end
    error("No Home button "..t)
end
homeTap("Dock CF")
tick()
assert(not compact and cfLayout=="compact" and arrangement=="standard" and symbolSetting=="auto")
assert(cfPicture:GetParent()~=nativeParent and cfPicture:IsVisible())
local beforeRedraw=cfRedraws
cfPicture:SetAlpha(0)
assert(cfPicture:GetAlpha()==1,"docked picture must not inherit native zero alpha")
inCombat=true
events.scripts.OnEvent(events,"PLAYER_REGEN_DISABLED")
tick()
inCombat=false
GamepadMainActionBarFrame:Hide(); cfPicture:Hide(); cluster:Hide()
events.scripts.OnEvent(events,"PLAYER_REGEN_ENABLED")
tick()
assert(GamepadMainActionBarFrame:IsShown() and cfBarShows>0 and cfPicture:IsVisible() and cluster:IsShown() and cfRedraws>beforeRedraw)
-- A deliberately paused CF stays invisible rather than showing stale visuals.
cfPaused=true
cfPicture:SetAlpha(0); cfPicture:Hide()
tick(); assert(cfPicture:GetAlpha()==0 and not cfPicture:IsShown())
cfPaused=false
cmd("guide")
assert(not cfPicture:IsVisible())
inCombat=true
events.scripts.OnEvent(events,"PLAYER_REGEN_DISABLED")
tick()
assert(cfPicture:IsVisible() and cfPicture:GetAlpha()==1)
inCombat=false
events.scripts.OnEvent(events,"PLAYER_REGEN_ENABLED")
tick()
assert(not cfPicture:IsVisible())
cmd("home")
tick(); assert(cfPicture:IsVisible())
-- Mimic CF place(): synchronous correction, without any update tick.
local dockParent,dockScale=cfPicture:GetParent(),cfPicture:GetScale()
local _,_,_,dockX,dockY=cfPicture:GetPoint()
for _,locked in ipairs({false,true}) do
    inCombat=locked
    cfPicture:SetScale(.8)
    cfPicture:ClearAllPoints()
    cfPicture:SetPoint("CENTER",nativeParent,"CENTER",100,200)
    local p,relative,rp,x,y=cfPicture:GetPoint()
    assert(p=="CENTER" and relative==dockParent and rp=="CENTER" and x==dockX and y==dockY)
    assert(cfPicture:GetScale()==dockScale)
end
inCombat=false
local function mirror(file)
    for _,f in ipairs(frames) do
        if f.file==file and f.parent and not f.parent.IsProtected then return f end
    end
end
for i,f in ipairs(extras) do
    assert(f:GetAlpha()==0 and not f:IsMouseEnabled() and f:GetParent()==nativeParent)
    assert(mirror(2000+i):IsVisible())
end
-- Modifier changes and CF redraws must update the mirror without changing bindings.
inCombat=true
extras[2].icon:SetTexture(3002)
extras[2].cooldown:SetCooldown(500,5000)
extras[2]:SetAlpha(.3)
assert(extras[2]:GetAlpha()==0)
tick()
assert(mirror(3002):IsVisible() and mirror(3002).parent.parent:GetAlpha()==.3)
assert(extras[2].binding=="LB")
local mirroredCooldown
for _,f in ipairs(frames) do
    if f.parent==mirror(3002).parent and f.cooldownDuration==5 then mirroredCooldown=f end
end
assert(mirroredCooldown and mirroredCooldown.cooldownStart==.5)
extras[2].cooldown:Clear()
tick()
assert(mirroredCooldown.cooldownDuration==nil)
inCombat=false
extras[2]:SetAlpha(1)
-- Cross geometry comes from actual picture slots, not the stale rowRect.
assert(cfPicture:GetScale()>1 and cfPicture:GetScale()<1.3)
assert(ControllerForeverPad1.point[4]==-160 and ControllerForeverPad2.point[5]==40)
local homeBody=cfPicture:GetParent():GetParent():GetParent()
assert(homeBody.point[3]==-6 and homeBody.h==450)
local header
for _,f in ipairs(frames) do
    if f.parent==root and f.text=="Home" then header=f end
end
assert(header and not header:IsVisible())
powerType="MANA"; power=40; casting=true
tick()
assert(visibleText("Mana  40 / 100") and visibleText("Test cast") and not manaStrip:IsShown())
hp,power=secret(75),secret(30)
tick()
assert(visibleText("Health  75 / 100") and visibleText("Mana  30 / 100"))
hp,power=80,40
cmd("map")
assert(not cfPicture:IsVisible())
assert(not mirror(3002):IsVisible() and extras[2]:GetAlpha()==0)
assert(homeBody.point[3]==-6 and homeBody.h==450 and header:IsVisible())
cmd("home")
assert(cfPicture:IsVisible() and not header:IsVisible() and homeBody.point[3]==-6)
assert(not visibleText("Show PS") and not visibleText("Hide"))
inCombat=true
homeTap("Undock CF")
assert(cfPicture:GetParent()~=nativeParent and ThorCompanionDB.dockCF)
inCombat=false
homeTap("Undock CF")
assert(cfPicture:GetParent()==nativeParent and cfPicture.point[1]=="TOPLEFT" and cfPicture:IsVisible())
cfPicture:ClearAllPoints(); cfPicture:SetPoint("CENTER",nativeParent,"CENTER",10,20)
assert(cfPicture.point[2]==nativeParent and cfPicture.point[4]==10,"undocked anchor hook still active")
cfPicture:ClearAllPoints(); cfPicture:SetPoint("TOPLEFT",nativeParent,"TOPLEFT",5,-5)
for _,f in ipairs(extras) do assert(f:GetAlpha()==1 and f:IsMouseEnabled()) end
assert(not mirror(3002):IsVisible())
extras[2]:SetAlpha(.6)
assert(extras[2]:GetAlpha()==.6,"undocked alpha hook still active")
extras[2]:SetAlpha(1)
assert(cfLayout=="cross" and not compact and not symbols and not empty and inline and fade and not name)
assert(arrangement=="honeycomb" and symbolSetting=="hidden")
cfPicture.IsProtected=function() return true end
homeTap("Dock CF")
tick()
assert(cfPicture:GetParent()==nativeParent)
homeTap("Undock CF")
cfPicture.IsProtected=nil
cmd("cfreset compact"); assert(cfLayout=="compact" and not compact and arrangement=="standard")
cmd("cfreset cross"); assert(cfLayout=="cross")
-- Existing alpha.2 SavedVariables request the obsolete Trigger Bar.
cmd("home")
ThorCompanionDB.dockCF=true; ThorCompanionDB.cfDockVersion=2
ThorCompanionDB.cfPrevious={layout="cross"}
cfLayout="row"; compact=true
tick()
assert(cfLayout=="compact" and ThorCompanionDB.cfDockVersion==3 and cfPicture:GetParent()~=nativeParent)
homeTap("Undock CF")
assert(cfLayout=="cross" and cfPicture:GetParent()==nativeParent)
homeTap("Dock CF")
cmd("map")
assert(extras[2]:GetAlpha()==0 and not mirror(3002):IsVisible())
cmd("off")
assert(extras[2]:GetAlpha()==1 and extras[2]:IsMouseEnabled())
cmd("home")
assert(extras[2]:GetAlpha()==0 and mirror(3002):IsVisible())
homeTap("Undock CF")
cmd("map")
assert(visibleText("Test zone"))
assert(visibleText("40.0, 60.0"))
assert(not buff:IsVisible() and visibleArt(9981) and visibleArt(nil,"test-vignette"))
assert(visibleArt("Interface/AddOns/Polestar/Media/Map/icon-rare"))

local function texture(file)
    for _,f in ipairs(frames) do
        if f:IsVisible() and f.file==file then return f end
    end
end
assert(texture(101) and texture(102),"explored map tiles missing")
local edge=texture(102)
assert(math.abs(edge.texCoord[2]-44/64)<1e-8,"padded edge UV incorrect")
explored=2
events.scripts.OnEvent(events,"MAP_EXPLORATION_UPDATED")
tick()
assert(texture(103) and texture(103).sublevel==2,"exploration event failed")
assert(not PolestarGuideFrame:IsShown() and visibleText("Show PS"))
local function tap(text)
    for _,f in ipairs(frames) do
        if f:IsVisible() and f.text==text and f.parent.scripts.OnClick then f.parent.scripts.OnClick(); return end
    end
    error("button not found: "..text)
end
tap("Show PS")
assert(PolestarGuideFrame:IsShown() and visibleText("Hide PS"))
tick()
assert(PolestarGuideFrame:IsShown())
tap("Hide PS")
assert(not PolestarGuideFrame:IsShown())
cmd("worldmap custom")
cmd("guide")
assert(visibleText("2.6x Goal"),"Guide must start on Objective")
assert(visibleText("Westfall guide") and visibleText("Test step 1") and visibleText("Find the target") and visibleText("Gather herbs"))
local lines=0
for _,f in ipairs(frames) do if f:IsVisible() and f.start then lines=lines+1 end end
assert(lines==5,"route and four hull edges missing: "..lines)
-- Player movement updates the marker without rebuilding Polestar's steps.
local marker
for _,f in ipairs(frames) do
    if f:IsVisible() and f.w==9 and f.h==9 and f.point then marker=f; break end
end
assert(marker,"player marker missing")
local oldX=marker.point[4]
local reads=guideReads
playerX=.45
events.scripts.OnUpdate(events,.04)
assert(marker.point[4]~=oldX and guideReads==reads,"live marker not independent")
playerX=.4
events.scripts.OnUpdate(events,.04)
tap("Objective")
assert(visibleText("2.6x Goal"))
tap("+")
assert(visibleText("3.7x Manual"))
local art
for _,f in ipairs(frames) do
    if f:IsVisible() and f.scripts.OnMouseDown and f.scripts.OnMouseWheel then art=f; break end
end
assert(art)
local cursorX,cursorY=100,100
GetCursorPosition=function() return cursorX,cursorY end
art.scripts.OnMouseDown(art,"LeftButton")
cursorX=130;cursorY=115
art.scripts.OnUpdate(art,.1)
art.scripts.OnMouseUp(art)
assert(not art.scripts.OnUpdate)
tap("Expand")
assert(visibleText("Back") and not visibleText("Find the target"))
tap("Back")
assert(visibleText("Find the target"))
tap("Split")
assert(visibleText("Find the target"))
tap("Player")
assert(visibleText("1.0x Player"))
GetPlayerFacing=function() return 0 end
tick()
local arrowLines=0
for _,f in ipairs(frames) do if f:IsVisible() and f.start then arrowLines=arrowLines+1 end end
assert(arrowLines==13,"directional arrow not drawn: "..arrowLines)
GetPlayerFacing=nil
tap("Step >")
assert(visibleText("Test step 2"))
tap("Next")
local scrolled=false
for _,f in ipairs(frames) do
    if f:IsVisible() and f.scrollOffset and f.scrollOffset>0 then scrolled=true end
end
assert(scrolled,"long objective text not scrollable")
tap("< Step")
assert(visibleText("Test step 1"))
-- Exercise the genuine world-map singleton rather than the custom pins.
local worldParent=new()
WorldMapFrame=CreateFrame("Frame","WorldMapFrame",worldParent)
WorldMapFrame:SetSize(900,600); WorldMapFrame:SetScale(.9)
WorldMapFrame:SetPoint("TOPLEFT",worldParent,"TOPLEFT",12,-8)
WorldMapFrame:Hide()
local heldWindow,holdCalls=false,0
OpenMapAPI={HoldWindow=function(owner,on)
    assert(owner=="ThorCompanion")
    heldWindow=on; holdCalls=holdCalls+1
end}
WorldMapFrame.SetClampedToScreen=function(self,on) self.clamped=on end
WorldMapFrame.IsClampedToScreen=function(self) return self.clamped end
WorldMapFrame:SetClampedToScreen(true)
WorldMapFrame.buffer=true
WorldMapFrame.IsFrameBuffer=function(self) return self.buffer end
WorldMapFrame.SetIsFrameBuffer=function(self,on) self.buffer=on end
local nativeShow=WorldMapFrame.Show
WorldMapFrame.Show=function(self)
    assert(heldWindow,"OpenMap must release its layout before opening")
    assert(self:GetParent()==worldParent,"native initialization requires original parent")
    nativeShow(self)
    self:SetSize(800,500); self:SetScale(.6)
    self:SetPoint("TOPRIGHT",worldParent,"TOPRIGHT",0,0)
end
local sc=CreateFrame("ScrollFrame",nil,WorldMapFrame)
sc:SetSize(600,400); sc:SetPoint("TOPLEFT",WorldMapFrame,"TOPLEFT",30,-40); WorldMapFrame.ScrollContainer=sc
local blackout=CreateFrame("Frame",nil,WorldMapFrame)
WorldMapFrame.BlackoutFrame=blackout; blackout:Show()
WorldMapFrame.GetChildren=function() return sc,blackout end
WorldMapFrame.GetCenter=function() return 400,300 end
sc.GetCenter=function() return 370,285 end
sc.GetEffectiveScale=function() return WorldMapFrame:GetEffectiveScale() end
local mapId=2
local focusCalls,zoomCalls,resizeCalls,fadeRemovals=0,0,0,0
sc.OnCanvasSizeChanged=function() resizeCalls=resizeCalls+1 end
PlayerMovementFrameFader={RemoveFrame=function(f) assert(f==WorldMapFrame); fadeRemovals=fadeRemovals+1 end}
WorldMapFrame.GetMapID=function() return mapId end
WorldMapFrame.SetMapID=function(_,id) mapId=id end
WorldMapFrame.GetScaleForMinZoom=function() return .5 end
WorldMapFrame.GetScaleForMaxZoom=function() return 2 end
WorldMapFrame.InstantPanAndZoom=function(_,z,x,y,ignoreScaleRatio)
    assert(ignoreScaleRatio==true)
    focusCalls=focusCalls+1; WorldMapFrame.focus={z,x,y}
end
WorldMapFrame.ZoomIn=function() zoomCalls=zoomCalls+1 end
cmd("worldmap native")
tap("Objective")
assert(ns.nativeWorldMapActive() and mapId==1 and WorldMapFrame:GetParent()~=worldParent)
assert(visibleText("Native • Objective") and not blackout:IsShown())
assert(WorldMapFrame.focus[1]>.5 and WorldMapFrame.focus[2]>.4)
local function assertMapFit()
    local viewport=WorldMapFrame:GetParent()
    local scale=sc:GetEffectiveScale()/viewport:GetEffectiveScale()
    assert(math.abs(sc:GetWidth()*scale-viewport:GetWidth())<.01)
    assert(math.abs(sc:GetHeight()*scale-viewport:GetHeight())<.01)
    assert(sc.point[1]=="CENTER" and sc.point[2]==viewport)
end
assertMapFit()
assert(resizeCalls>0 and fadeRemovals>0 and heldWindow and not WorldMapFrame:IsClampedToScreen())
assert(not WorldMapFrame:IsFrameBuffer())
cmd("worldmap debug")
assert(visibleText("Buffer false | live"))
cmd("worldmap debug")
assert(not visibleText("Buffer false | live"))
WorldMapFrame:SetPoint("TOPLEFT",worldParent,"TOPLEFT",50,50)
WorldMapFrame:SetScale(.2); WorldMapFrame:SetSize(90,60)
sc:SetSize(70,50); sc:SetPoint("TOPRIGHT",WorldMapFrame,"TOPRIGHT",0,0)
WorldMapFrame:SetAlpha(.4)
tick()
assertMapFit()
assert(WorldMapFrame:GetAlpha()==1)
assert(WorldMapFrame:GetScale()==1 and WorldMapFrame.point[2]==WorldMapFrame:GetParent())
assert(WorldMapFrame:GetWidth()>WorldMapFrame:GetParent():GetWidth())
local oldFocus=focusCalls
tick(); assert(focusCalls==oldFocus,"native refresh must not reset touch navigation")
tap("+"); assert(zoomCalls==1)
tap("Player")
assert(visibleText("Native • Player") and WorldMapFrame.focus[2]==playerX)
tap("Expand"); assert(ns.nativeWorldMapActive()); assertMapFit()
local guideHost=WorldMapFrame:GetParent()
cmd("map")
assert(ns.nativeWorldMapActive() and WorldMapFrame:GetParent()~=guideHost and visibleText("Native world map"))
cmd("guide")
assert(ns.nativeWorldMapActive() and WorldMapFrame:GetParent()==guideHost)
inCombat=true
events.scripts.OnEvent(events,"PLAYER_REGEN_DISABLED")
assert(not ns.nativeWorldMapActive() and visibleText("Health  80 / 100") and ThorCompanionDB.page=="guide")
inCombat=false
events.scripts.OnEvent(events,"PLAYER_REGEN_ENABLED")
tick()
assert(ns.nativeWorldMapActive() and ThorCompanionDB.page=="guide")
cmd("home")
assert(WorldMapFrame:GetParent()==worldParent and WorldMapFrame:GetScale()==.9 and not WorldMapFrame:IsShown())
assert(WorldMapFrame.point[1]=="TOPLEFT" and blackout:IsShown() and mapId==2)
assert(sc:GetWidth()==600 and sc:GetHeight()==400 and sc.point[2]==WorldMapFrame)
assert(not heldWindow and holdCalls>=2 and WorldMapFrame:IsClampedToScreen() and WorldMapFrame:IsFrameBuffer())
assert(WorldMapFrame:GetWidth()==900 and WorldMapFrame:GetHeight()==600)
local stitchedCalls=0
OpenMapAPI.Showing=function() return "stitched" end
OpenMapAPI.WorldFromMap=function(id,x,y) return .2+.1*x,.3+.2*y end
OpenMapAPI.GetView=function() return .25,.4,5 end
OpenMapAPI.ShowWorld=function(u,v,z)
    assert(u>=.2 and u<=.3 and v>=.3 and v<=.5 and z>=1)
    stitchedCalls=stitchedCalls+1
    return true
end
cmd("guide")
assert(ns.nativeWorldMapActive() and visibleText("OpenMap • Player") and stitchedCalls>0)
local before=stitchedCalls
tap("+"); assert(stitchedCalls==before+1)
OpenMapAPI.Showing=function() return "pad" end
local nav=CreateFrame("Frame",nil,WorldMapFrame); WorldMapFrame.NavBar=nav
local toggle=CreateFrame("Button",nil,WorldMapFrame)
local tray=CreateFrame("Button",nil,WorldMapFrame)
local fav=CreateFrame("Frame",nil,WorldMapFrame)
OpenMapMenu=CreateFrame("Frame","OpenMapMenu",WorldMapFrame)
local rail=CreateFrame("Frame",nil,WorldMapFrame)
rail.main,rail.arrow,rail.favs={}, {}, {}
local pin=CreateFrame("Frame",nil,sc)
OpenMap={GetModule=function(_,name) assert(name=="worldmap"); return {padRoots={toggle,tray,fav,OpenMapMenu,rail}} end}
local past=focusCalls
tick()
assert(visibleText("OpenMap • Touch to pan") and not visibleText("Objective") and focusCalls==past)
assert(not nav:IsShown() and not toggle:IsShown() and not tray:IsShown() and not fav:IsShown() and not OpenMapMenu:IsShown() and not rail:IsShown())
assert(pin:IsShown())
-- Fixed-position toolbar / Quest spawns legend can be added after opening.
local toolbar=CreateFrame("Button",nil,WorldMapFrame)
toolbar.IsObjectType=function(_,kind) return kind=="Button" end
toolbar:SetPoint("TOPLEFT",WorldMapFrame,"TOPLEFT",2,-8)
local viewParent=CreateFrame("Frame",nil,WorldMapFrame)
local padCanvas=CreateFrame("Frame",nil,viewParent)
OpenMapAPI.GetPadMap=function() return padCanvas end
local legend=CreateFrame("Frame",nil,sc)
local title=legend:CreateFontString()
title:SetText("|cffffdd00Quest spawns|r")
legend.GetRegions=function() return title end
local providerPin=CreateFrame("Button",nil,padCanvas)
providerPin.IsObjectType=toolbar.IsObjectType
providerPin:SetPoint("TOPLEFT",padCanvas,"TOPLEFT")
local directPin=CreateFrame("Button",nil,sc)
directPin.IsObjectType=toolbar.IsObjectType
directPin.pinTemplate="QuestPinTemplate"
directPin:SetPoint("TOPLEFT",sc,"TOPLEFT")
WorldMapFrame.GetChildren=function() return sc,blackout,toolbar,viewParent end
sc.GetChildren=function() return pin,legend,directPin end
viewParent.GetChildren=function() return padCanvas end
padCanvas.GetChildren=function() return providerPin end
tick()
assert(not toolbar:IsShown() and not legend:IsShown())
assert(directPin:IsShown() and providerPin:IsShown())
toolbar:Show(); legend:Show()
tick()
assert(not toolbar:IsShown() and not legend:IsShown(),"redrawn chrome must stay hidden")
-- Only decorative native chrome is suppressed, not provider pins.
local border=CreateFrame("Frame",nil,WorldMapFrame)
WorldMapFrame.BorderFrame=border
local edge=new(border)
edge.IsObjectType=function(_,kind) return kind=="Texture" end
border.GetRegions=function() return edge end
-- This is OpenMap's actual camera API shape, distinct from Blizzard.
local padCalls,view=0,nil
local module={padRoots={toggle,tray,fav,OpenMapMenu,rail},
    FitZoom=function() return 5 end,
    ViewHalfExtents=function(z) return .5/z,.5/z end,
    ShowNow=function(u,v,z) padCalls=padCalls+1; view={u,v,z} end}
OpenMap.GetModule=function() return module end
cmd("guide")
assert(padCalls==0,"camera must not execute on a tab selection")
tick(); tick()
assert(padCalls==1 and not edge:IsShown() and pin:IsShown())
assert(visibleText("OpenMap • Following player"))
local start=view[1]
playerX=.45
tick(); tick()
assert(padCalls==2 and view[1]>start,"Guide must track movement")
tick(); assert(padCalls==2,"stationary player must not reset manual pan")
-- Reopen in objective mode using the hidden control's original click
-- handler, as the real default is objective on login.
for _,f in ipairs(frames) do
    if f.text=="Objective" and f.parent and f.parent.scripts.OnClick then
        f.parent.scripts.OnClick(f.parent); break
    end
end
tick(); tick()
assert(visibleText("OpenMap • Player + goal") and math.abs(view[1]-.2525)<.00001)
assert(math.abs(view[2]-.4)<.00001)
local goalX,goalY=.26,.38
assert(math.abs(view[1]-goalX)<=.5/view[3] and math.abs(view[2]-goalY)<=.5/view[3])
local oldPadCalls=padCalls
cmd("map")
assertMapFit()
assert(sc:GetWidth()==576 and sc:GetHeight()==396)
assert(not visibleText("Player position:") and not visibleText("OpenMap • Touch to pan"))
assert(edge:IsShown() and toolbar:IsShown() and legend:IsShown(),"restore native chrome on Map")
playerX=.5
tick(); tick()
assert(padCalls==oldPadCalls,"full Map must not use Guide follow")
playerX=.4
cmd("guide")
tick(); tick()
assert(padCalls>oldPadCalls and not edge:IsShown() and not toolbar:IsShown() and not legend:IsShown())
cmd("worldmap follow off")
assert(table.remove(log):find("Guide auto-follow: off",1,true))
oldPadCalls=padCalls
playerX=.5; tick(); tick()
assert(padCalls==oldPadCalls and visibleText("OpenMap • Touch to pan"))
cmd("worldmap follow on")
assert(table.remove(log):find("Guide auto-follow: on",1,true))
tick(); tick()
assert(padCalls>oldPadCalls and visibleText("OpenMap • Player + goal"))
playerX=.4
cmd("map")
assert(nav:IsShown() and toggle:IsShown() and tray:IsShown() and fav:IsShown() and OpenMapMenu:IsShown() and rail:IsShown())
cmd("guide")
assert(not nav:IsShown() and not toggle:IsShown() and pin:IsShown())
OpenMapAPI.Showing=nil
tick()
assert(visibleText("Objective"))
for i=1,5 do
    WorldMapFrame:SetPoint("TOPLEFT",worldParent,"TOPLEFT",50,50)
    tick()
end
assert(not ns.nativeWorldMapActive() and not heldWindow)
cmd("home")
WorldMapFrame.IsProtected=function() return true end
cmd("guide")
assert(not ns.nativeWorldMapActive() and WorldMapFrame:GetParent()==worldParent)
assert(visibleText("Native blocked: protected/forbidden"))
WorldMapFrame.IsProtected=nil
cmd("worldmap custom")
tap("Back")

assert(PolestarGuideFrame.point[1]=="TOPRIGHT")
cmd("off")
assert(PolestarGuideFrame:IsShown())
cmd("guide")
assert(not PolestarGuideFrame:IsShown())
cmd("quests")
assert(visibleText("Quest 1") and visibleText("1 / 2"))
for _,f in ipairs(frames) do
    if f:IsVisible() and f.text=="Next" and f.parent.scripts.OnClick then f.parent.scripts.OnClick(); break end
end
assert(visibleText("Quest 8") and visibleText("2 / 2"))
cmd("bags")
assert(visibleText("2 / 4 slots"))
local function tapSlot(key)
    for _,f in ipairs(frames) do
        if f:IsVisible() and f.slotData and f.slotData.key==key then f.scripts.OnClick(); return end
    end
    error("slot not found: "..key)
end
tapSlot("0:1")
assert(visibleText("Test item") and visibleText("Test tooltip"))
tap("Pick up")
assert(held and moves==1)
tapSlot("0:3")
assert(not held and bagSlots["0:3"].itemID==1 and moves==2)
tapSlot("0:3")
tap("Split 2")
assert(held and held.stackCount==2 and bagSlots["0:3"].stackCount==3)
tapSlot("0:4")
assert(not held and bagSlots["0:4"].stackCount==2)
tapSlot("0:3")
inCombat=true
events.scripts.OnEvent(events,"PLAYER_REGEN_DISABLED")
tick()
assert(not visibleText("Pick up") and not visibleText("Split 1"))
inCombat=false
events.scripts.OnEvent(events,"PLAYER_REGEN_ENABLED")
tick()
tap("Game / CF bags")
assert(bagsOpened)
tap("Gear 1")
assert(visibleText("Equipment  (1)") and visibleText("1 shown"))
tap("Usable 2")
assert(visibleText("Consumables  (2)") and visibleText("2 shown"))
-- Stale selections must never perform a move on a changed bag slot.
tapSlot("0:3")
local before=moves
bagSlots["0:3"].stackCount=1
tap("Pick up")
assert(moves==before and not held)
assert(visibleText("Slot changed or locked. Select again."))
-- Search is based on the displayed name, not the underlying item link.
for _,f in ipairs(frames) do
    if f:IsVisible() and f.scripts.OnTextChanged then
        f:SetText("does not exist"); f.scripts.OnTextChanged(f)
        assert(visibleText("0 shown"))
        f:SetText(""); f.scripts.OnTextChanged(f)
        break
    end
end
-- Every slot is in the continuous scroll canvas, not on separate pages.
tap("All 4")
bagCapacity=64
events.scripts.OnEvent(events,"BAG_UPDATE_DELAYED")
tick()
assert(visibleText("64 shown") and visibleText("Empty slots  (61)"))
-- Class unavailable in Instant: fall back to type names/full info.
local getInstant=C_Item.GetItemInfoInstant
bagSlots["0:6"]={itemID=3,hyperlink="|h[Herb]|h",stackCount=1,quality=1,iconFileID=1003}
bagSlots["0:7"]={itemID=4,hyperlink="|h[Quest token]|h",stackCount=1,quality=1,iconFileID=1004}
C_Item.GetItemInfoInstant=function(id)
    if id==3 then return id,"Trade Goods","Herb","INVTYPE_NON_EQUIP",1003,7,9 end
    if id==4 then return id,"Miscellaneous","","",1004 end
    return getInstant(id)
end
C_Container.GetContainerItemQuestInfo=function(b,s) if s==7 then return {isQuestItem=true} end end
events.scripts.OnEvent(events,"BAG_UPDATE_DELAYED"); tick()
assert(visibleText("Trade 1") and visibleText("Quest 1"))
tap("Trade 1"); assert(visibleText("Herbs  (1)") and visibleText("1 shown"))
tap("Quest 1"); assert(visibleText("Quest items  (1)") and visibleText("1 shown"))
tap("Junk 0"); assert(visibleText("No matching items"))
tap("All 64")
-- Kro-like class IDs override nonempty non-equipment equip types;
-- Polestar may identify even trade goods as needed by a future guide.
bagSlots["0:8"]={itemID=5,hyperlink="|h[Food]|h",stackCount=1,quality=1,iconFileID=1005}
bagSlots["0:9"]={itemID=6,hyperlink="|h[Cloth]|h",stackCount=1,quality=1,iconFileID=1006}
bagSlots["0:10"]={itemID=7,hyperlink="|h[Bound quest item]|h",stackCount=1,quality=1,iconFileID=1007}
local originalInstant=C_Item.GetItemInfoInstant
C_Item.GetItemInfoInstant=function(id)
    if id==5 then return id,"Consumable","Food","INVTYPE_NON_EQUIP",1005,0,5 end
    if id==6 then return id,"Trade Goods","Cloth","INVTYPE_NON_EQUIP",1006,7,5 end
    if id==7 then return id,"Miscellaneous","Other","INVTYPE_NON_EQUIP",1007,15,0 end
    return originalInstant(id)
end
C_Item.GetItemInfo=function(id)
    return "Item",nil,1,1,1,"Miscellaneous","Other",1,"INVTYPE_NON_EQUIP",1007,0,15,0,id==7 and 4 or 0
end
local painted={}
Polestar.API={IsItemNeeded=function(id) return id==6 end,
    PaintBagButton=function(button,b,s,link) painted[b..":"..s]=link or false end}
events.scripts.OnEvent(events,"BAG_UPDATE_DELAYED"); tick()
assert(visibleText("Gear 1") and visibleText("Usable 3") and visibleText("Quest 3"))
assert(visibleText("Food & drink  (1)") and painted["0:9"]=="|h[Cloth]|h")
tap("Quest 3"); assert(visibleText("3 shown"))
tap("All 64")
assert(not visibleText("Previous") and not visibleText("Next"))
local function slotFrame(key)
    for _,f in ipairs(frames) do
        if f:IsVisible() and f.slotData and f.slotData.key==key then return f end
    end
    error("slot not found: "..key)
end
assert(slotFrame("0:64"))
local slot=slotFrame("0:3")
local scroll=slot.parent.parent
assert(scroll.scrollChild==slot.parent)
local function swipe(f,dy)
    cursorX,cursorY=100,100
    f.scripts.OnMouseDown(f,"LeftButton")
    cursorY=100+dy
    scroll.scripts.OnUpdate(scroll,.016)
    f.scripts.OnMouseUp(f,"LeftButton")
    f.scripts.OnClick(f,"LeftButton")
end
swipe(slot,100)
assert(scroll.scrollOffset>=150 and not held)
local swipeEnd=scroll.scrollOffset
scroll.scripts.OnUpdate(scroll,.016)
assert(scroll.scrollOffset>swipeEnd,"flick did not coast")
slot.scripts.OnMouseWheel(slot,100)
assert(scroll.scrollOffset==0)
-- Reset selection before checking a tap and intentional placement.
slot.scripts.OnMouseDown(slot,"LeftButton")
slot.scripts.OnMouseUp(slot,"LeftButton")
slot.scripts.OnClick(slot,"LeftButton")
tap("Pick up")
assert(held and visibleText("Backpack  (64)"))
local destination=slotFrame("0:5")
before=moves
swipe(destination,100)
assert(scroll.scrollOffset>0 and held and moves==before,"swipe moved an item")
destination.scripts.OnMouseWheel(destination,100)
destination.scripts.OnMouseDown(destination,"LeftButton")
destination.scripts.OnMouseUp(destination,"LeftButton")
destination.scripts.OnClick(destination,"LeftButton")
assert(not held and moves==before+1 and bagSlots["0:5"].itemID==1)
cmd("character")
assert(visibleText("Test character") and visibleText("ControllerForever loaded"))
canvas:SetSize(1240,1080)
tick()
assert(root:GetScale()==math.min(1240/600,1080/520))
canvas:Hide()
tick()
assert(not root:IsShown())
canvas:Show()
tick()
assert(root:IsVisible() and ThorCompanionDB.page=="character")
cmd("off")
assert(not root:IsShown() and ThorCompanionDB.enabled==false)
assert(PolestarGuideFrame:IsShown())
active=false
cmd("guide")
assert(visibleText("No active Polestar guide") and PolestarGuideFrame:IsShown())
cmd("off")
assert(controller.point[1]=="TOPLEFT" and controller:IsShown())
assert(#log==0,table.concat(log,"\n"))
-- Verify actual tile bounds, crop coordinates and clamped pan independent of UI.
local holder=new()
local m=ns.newMap(holder,300,200)
m:update(1)
m:focus(65,40,4,true)
m:update(1)
local l,t,span=m:bounds()
assert(span==25 and l==52.5 and t==27.5)
for _,tile in pairs(m.tiles) do
    if tile:IsShown() then
        local x,y=tile.point[4],-tile.point[5]
        assert(x>=0 and y>=0 and x+tile.w<=m.art.w+1e-8 and y+tile.h<=m.art.h+1e-8)
    end
end
for _,tile in pairs(m.exploredTiles) do
    if tile:IsShown() then
        local x,y=tile.point[4],-tile.point[5]
        assert(x>=0 and y>=0 and x+tile.w<=m.art.w+1e-8 and y+tile.h<=m.art.h+1e-8)
    end
end
m:pan(9999,-9999)
l,t,span=m:bounds()
assert(l==0 and t==0)
m:reset();m:update(1)
l,t,span=m:bounds()
assert(l==0 and t==0 and span==100)
-- Shared pins stay inside the map and are bounded even with dense layers.
local dense={}
for i=1,800 do dense[i]={map=1,x=20+(i%60),y=20+(i%60),icon="map:rare"} end
local oldRare=pins["rares.rare"]
pins["rares.rare"]=dense
ns.renderMapOverlays(m,1)
assert(m.pinCount==512)
for _,pin in ipairs(m.pins) do
    if pin:IsShown() then
        local x,y=pin.point[4],-pin.point[5]
        assert(x>=pin.w/2-1e-8 and x+pin.w/2<=m.art.w+1e-8)
        assert(y>=pin.h/2-1e-8 and y+pin.h/2<=m.art.h+1e-8)
    end
end
m.compact=true
ns.renderMapOverlays(m,1)
assert(m.pinCount==192)
pins["rares.rare"]=oldRare
Polestar.Pins.IsLayerVisible=function(name) return name~="rares.rare" end
ns.renderMapOverlays(m,1)
for _,pin in ipairs(m.pins) do assert(not pin:IsShown() or pin.file~="Interface/AddOns/Polestar/Media/Map/icon-rare") end
-- Native markers still work without Polestar.
local savedPS=Polestar
Polestar=nil
ns.renderMapOverlays(m,1)
local nativeFound=false
for _,pin in ipairs(m.pins) do if pin:IsShown() and pin.atlas=="test-vignette" then nativeFound=true end end
assert(nativeFound)
Polestar=savedPS
local settings={}
Polestar.Get=function(k) return settings[k] end
m.compact=false
ore=false; herbs=true
ns.renderMapOverlays(m,1)
local function hasPin(file)
    for _,pin in ipairs(m.pins) do if pin:IsShown() and pin.file==file then return true end end
    return false
end
assert(hasPin(9983) and not hasPin(9981))
settings["nav.worldRoute"]=false
ns.renderMapOverlays(m,1)
assert(m.lineCount==4,"world route setting not respected")
settings["nav.worldRoute"]=true
ns.renderMapOverlays(m,1)
assert(m.lineCount==5,"actual route triple not drawn")
m.compact=true
settings["nav.minimapRoute"]=false
ns.renderMapOverlays(m,1)
assert(m.lineCount==4)
settings["nav.minimapRoute"]=true
ns.renderMapOverlays(m,1)
assert(m.lineCount==5)
ore=true; herbs=false
ns.renderMapOverlays(m,1)
assert(hasPin(9981) and not hasPin(9983))
-- Questie shared registry, sprite artwork, alternate HBD and native pins.
do
    m.compact=false
    local q=new(); q.UiMapID=1; q.x=61; q.y=35
    local tex=q:CreateTexture(); tex:SetTexture(9011)
    q.GetRegions=function() return tex end
    local alt=new(); alt:SetTexture(9012)
    local reg={[q]={uiMapID=1}}
    QuestieLoader={_modules={HBDPins={EnumerateRegisteredWorldMapIcons=function() return pairs(reg) end}}}
    LibStub.IterateLibraries=function() return pairs({["HereBeDragonsOther-Pins-2.0"]={
        worldmapPins={[alt]={x=.3,y=.4,instanceID=1}}}}) end
    C_Map.GetUserWaypoint=function() return {uiMapID=1,position={x=.35,y=.38}} end
    C_QuestLine={GetAvailableQuestLines=function() return {{questID=200,x=.4,y=.5},{questID=201,x=.2,y=.3,isHidden=true}} end}
    local oldOM=OpenMap
    local db={pins={list={{map=1,x=.14,y=.84,color=2}}}}
    OpenMap={GetModule=function() return {db=db} end}
    local list=ns.mapExtraPins(m,1)
    local found={}
    for _,v in ipairs(list) do
        found[v.questID or v.texture or v.atlas or "other"]=v
        if v.atlas=="Waypoint-MapPin-Tracked" then found.waypoint=true end
        if v.atlas=="Waypoint-MapPin-Untracked" then found.saved=v end
    end
    assert(found[9011].x==61 and found[9011].y==35 and found[9012])
    assert(found.waypoint and found[200] and not found[201])
    assert(found.saved and math.abs(found.saved.x-14)<.001 and found.saved.y==84)
    db.pinsHidden=true
    for _,v in ipairs(ns.mapExtraPins(m,1)) do assert(v.atlas~="Waypoint-MapPin-Untracked") end
    OpenMap=oldOM
    m.compact=true
    for _,v in ipairs(ns.mapExtraPins(m,1)) do assert(v.texture~=9011 and v.texture~=9012) end
    m.compact=false
    QuestieLoader=nil; LibStub.IterateLibraries=nil; C_QuestLine=nil; C_Map.GetUserWaypoint=nil
end
-- Legacy tracking tuple, no spell ID: use the known localized name.
C_Minimap.GetTrackingInfo=function(i) return i==1 and "Find Herbs" or "Find Minerals",0,i==1,"spell",-1 end
ns.renderMapOverlays(m,1)
assert(hasPin(9983) and not hasPin(9981))


io.write("PASS: companion lifecycle, Guide toggle, long text paging, zoom/crop/pan, directional marker, split/expand, inventory flick/filter, Home resources/cast, safe ControllerForever dock/restore, auras, zoom, shared POIs and bounded marker pools\n")
