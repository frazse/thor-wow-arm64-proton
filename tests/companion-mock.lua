-- Run from repository root with Lua 5.1+.
unpack=unpack or table.unpack
STANDARD_TEXT_FONT="mock"
SlashCmdList={}
local log,frames={},{}
print=function(s) log[#log+1]=s end
local function new(parent)
    local f={parent=parent,scripts={},shown=true,scale=1,w=0,h=0}
    function f:SetSize(w,h) self.w,self.h=w,h end
    function f:GetWidth() return self.w end
    function f:GetHeight() return self.h end
    function f:SetWidth(w) self.w=w end
    function f:SetScale(s) self.scale=s end
    function f:GetScale() return self.scale end
    function f:SetPoint(...) self.point={...} end
    function f:SetAllPoints(p) self.allPoints=p end
    function f:ClearAllPoints() self.point=nil end
    function f:SetShown(v) self.shown=v end
    function f:Show() self.shown=true end
    function f:Hide() self.shown=false end
    function f:IsShown() return self.shown end
    function f:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
    function f:SetScript(k,v) self.scripts[k]=v end
    function f:SetText(s)
        assert(s==nil or type(s)=="string" or type(s)=="number",
            "SetText expects text or a number, got "..type(s))
        self.text=s
    end
    for _,k in ipairs({"SetFrameStrata","EnableMouse","EnableMouseWheel","SetColorTexture","SetFont","SetTextColor","SetJustifyH","SetJustifyV","SetTexture","SetTexCoord","RegisterEvent"}) do f[k]=function() end end
    function f:CreateTexture() return new(self) end
    function f:CreateLine()
        local l=new(self)
        function l:SetStartPoint(...) self.start={...} end
        function l:SetEndPoint(...) self.finish={...} end
        function l:SetThickness() end
        return l
    end
    function f:SetVertexColor() end
    function f:CreateFontString() return new(self) end
    frames[#frames+1]=f
    return f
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
C_Map={GetBestMapForUnit=function() return 1 end,
       GetMapArtLayers=function() return {{layerWidth=512,layerHeight=256,tileWidth=256,tileHeight=256}} end,
       GetMapArtLayerTextures=function() return {1,2} end,
       GetPlayerMapPosition=function() return {GetXY=function() return .4,.6 end} end}
GetZoneText=function() return "Test zone" end
C_QuestLog={GetNumQuestLogEntries=function() return 10 end,
    GetInfo=function(i) return {title="Quest "..i,questID=i} end,
    GetQuestObjectives=function(i) return {{text="Objective "..i}} end}
C_Container={GetContainerNumSlots=function() return 1 end,
    GetContainerItemInfo=function(b) return {itemID=b+1,hyperlink="|h[Test item]|h",stackCount=1} end}
UnitName=function() return "Test character" end
UnitLevel=function() return 20 end
GetMoney=function() return 12345 end
C_AddOns={IsAddOnLoaded=function() return true end}
PolestarGuideFrame=CreateFrame("Frame","PolestarGuideFrame")
PolestarGuideFrame:SetPoint("TOPRIGHT")
local active=true
local step=1
local guideData={title="Westfall guide"}
local pins={
    ["nav.target"]={{map=1,x=60,y=40,icon="map:target",color={1,1,0,1}}},
    ["nav.areas"]={{c=1,hull={40,40,50,40,50,50,40,50},areaOnly=true}},
}
Polestar={
    Engine={
        GetGuide=function() return active and guideData or nil end,
        GetStepIndex=function() return step end,
        GetStepCount=function() return 2 end,
        Next=function() step=math.min(2,step+1) end,
        Prev=function() step=math.max(1,step-1) end,
        GetStepView=function(i) return {title="Test step "..i,current=1,goals={{index=1,text="Find the target",countText="1/2",map=1,status="active"}}} end,
        GetWhileHereList=function() return {{text="Gather herbs"}} end,
    },
    Pins={GetLayer=function(name) return pins[name] end},
    Compat={WorldToMap=function(c,x,y,id) if c==id then return x,y end end},
    Nav={
        GetTarget=function() return {map=1,x=60,y=40} end,
        GetRouteGeometry=function() return {legs={{kind="walk",current=true,pts={{c=1,wx=40,wy=50},{c=1,wx=60,wy=40}}}}} end,
    },
}
C_Map.GetMapInfo=function() return {name="Test map"} end
local ns={}
assert(loadfile("thorsplit/addon/ThorCompanion/Core.lua"))("ThorCompanion",ns)
local events=frames[#frames]
assert(loadfile("thorsplit/addon/ThorCompanion/Panels.lua"))("ThorCompanion",ns)
assert(loadfile("thorsplit/addon/ThorCompanion/Guide.lua"))("ThorCompanion",ns)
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
assert(visibleText("Test zone"))
assert(visibleText("40.0, 60.0"))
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
cmd("guide")
assert(visibleText("Guide") and visibleText("Test step 1") and visibleText("Find the target") and visibleText("Gather herbs"))
local lines=0
for _,f in ipairs(frames) do if f:IsVisible() and f.start then lines=lines+1 end end
assert(lines==5,"route and four hull edges missing: "..lines)
tap("Step >")
assert(visibleText("Test step 2"))
tap("< Step")
assert(visibleText("Test step 1"))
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
assert(visibleText("Test item"))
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
io.write("PASS: opt-in, map tiles/position, quest paging, bags, character, resizing, canvas lifecycle, ControllerForever isolation\n")
