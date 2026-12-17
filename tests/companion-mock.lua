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
    function f:SetText(s) self.text=s end
    for _,k in ipairs({"SetFrameStrata","EnableMouse","EnableMouseWheel","SetColorTexture","SetFont","SetTextColor","SetJustifyH","SetJustifyV","SetTexture","SetTexCoord","RegisterEvent"}) do f[k]=function() end end
    function f:CreateTexture() return new(self) end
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
local ns={}
assert(loadfile("thorsplit/addon/ThorCompanion/Core.lua"))("ThorCompanion",ns)
local events=frames[#frames]
assert(loadfile("thorsplit/addon/ThorCompanion/Panels.lua"))("ThorCompanion",ns)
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
        if f:IsVisible() and f.text and f.text:find(s,1,true) then return true end
    end
    return false
end
assert(visibleText("Test zone"))
assert(visibleText("40.0, 60.0"))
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
assert(controller.point[1]=="TOPLEFT" and controller:IsShown())
assert(#log==0,table.concat(log,"\n"))
io.write("PASS: opt-in, map tiles/position, quest paging, bags, character, resizing, canvas lifecycle, ControllerForever isolation\n")
