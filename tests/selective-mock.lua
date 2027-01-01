-- Run from repository root with Lua 5.1+; mock only the API needed for placement.
unpack=unpack or table.unpack
local mode = false
local inCombat=false
local msgs={}
print=function(m) msgs[#msgs+1]=m end
InCombatLockdown=function() return inCombat end
GetPhysicalScreenSize=function() return 1580,540 end
local function newFrame(w,h,scale,parent)
    local f={width=w,height=h,scale=scale or 1,parent=parent,points={},scripts={},shown=true}
    function f:GetObjectType() return "Frame" end
    function f:GetScale() return self.scale end
    function f:SetScale(s) self.scale=s end
    function f:GetEffectiveScale() return self.scale*(self.parent and self.parent:GetEffectiveScale() or 1) end
    function f:GetWidth() return self.width end
    function f:GetHeight() return self.height end
    function f:GetLeft() return 0 end
    function f:GetBottom() return 0 end
    function f:GetParent() return self.parent end
    function f:IsProtected() return self.protected or false end
    function f:IsForbidden() return false end
    function f:GetNumPoints() return #self.points end
    function f:GetPoint(i) return unpack(self.points[i]) end
    function f:SetPoint(...) self.points[#self.points+1]={...} end
    function f:ClearAllPoints() self.points={} end
    function f:SetAllPoints() self.points={{"ALL"}} end
    function f:SetSize(w,h) self.width=w;self.height=h end
    function f:SetFrameStrata() end
    function f:Hide() self.shown=false end
    function f:SetShown(v) self.shown=v end
    function f:IsShown() return self.shown end
    function f:RegisterEvent() end
    function f:UnregisterEvent() end
    function f:SetScript(n,fn) self.scripts[n]=fn end
    function f:CreateTexture()
        local t=newFrame(0,0)
        t.SetColorTexture=function() end
        return t
    end
    return f
end
local event, splitMarker
CreateFrame=function(_,name,parent)
    local f=newFrame(0,0,1,parent)
    event=f
    if name=="ThorSplitSelectiveMarker" then splitMarker=f end
    return f
end
UIParent=newFrame(1580,540,1)
WorldFrame=newFrame(1580,540,1)
PolestarGuideFrame=newFrame(300,200,1,UIParent)
PolestarGuideFrame:SetPoint("TOPLEFT",UIParent,"TOPLEFT",10,-20)
ProtectedFrame=newFrame(200,100,1,UIParent)
ProtectedFrame.protected=true
C_Timer={After=function(_,f) f() end}
SlashCmdList={}
ReloadUI=function() mode=true end
local ns={}
-- Simulate SavedVariables appearing only after the Lua files execute.
ThorSplitDB=nil
ns.StartLegacy=function() error("wrong mode chosen") end
assert(loadfile("thorsplit/addon/ThorSplit/Selective.lua"))("ThorSplit",ns)
assert(not SlashCmdList.THORSPLIT)
assert(loadfile("thorsplit/addon/ThorSplit/Bootstrap.lua"))("ThorSplit",ns)
local loader=event
loader.scripts.OnEvent(loader,"ADDON_LOADED","OtherAddon")
assert(not SlashCmdList.THORSPLIT)
ThorSplitDB={mode="selective"}
loader.scripts.OnEvent(loader,"ADDON_LOADED","ThorSplit")
assert(SlashCmdList.THORSPLIT)
local handler=event.scripts.OnEvent
handler(event,"PLAYER_LOGIN")
assert(WorldFrame.points[2][4]==-620)
assert(splitMarker:IsShown() and splitMarker:GetParent()==UIParent)
assert(splitMarker:GetWidth()==8 and splitMarker:GetHeight()==4)
assert(splitMarker.points[1][2]==UIParent)
WorldFrame:SetAllPoints()
handler(event,"PLAYER_ENTERING_WORLD")
assert(WorldFrame.points[2][4]==-620)
assert(#UIParent.points==0) -- root untouched
local function eq(a,b) assert(math.abs(a-b)<0.00001,tostring(a).." != "..tostring(b)) end
local l,r,b,t=ns.SelectiveBounds(1580,540,1580,540,"bottom")
eq(l,960);eq(r,1580);eq(b,0);eq(t,540)
l,r,b,t=ns.SelectiveBounds(1280,1836,1280,1836,"top")
eq(l,0);eq(r,1280);eq(b,1116);eq(t,1836)
local x,y=ns.SelectiveCenter(960,1580,0,540,0,1,300,200)
eq(x,1110);eq(y,440)
SlashCmdList.THORSPLIT("frame PolestarGuideFrame bottom 0.5 0.7 1")
local p=PolestarGuideFrame.points[1]
assert(p[1]=="CENTER" and p[2]==UIParent)
eq(p[4],1270);eq(p[5],378)
-- Oversized scale fits bottom independently; restoration restores original scale.
SlashCmdList.THORSPLIT("frame PolestarGuideFrame bottom 0.5 0.5 3")
eq(PolestarGuideFrame.scale,620/300)
SlashCmdList.THORSPLIT("profile Other")
eq(PolestarGuideFrame.scale,1)
assert(PolestarGuideFrame.points[1][1]=="TOPLEFT")
SlashCmdList.THORSPLIT("profile Default")
eq(PolestarGuideFrame.scale,620/300)
SlashCmdList.THORSPLIT("frame PolestarGuideFrame native")
assert(PolestarGuideFrame.points[1][1]=="TOPLEFT")
assert(ThorSplitDB.selective.profiles.Default.PolestarGuideFrame==nil)
SlashCmdList.THORSPLIT("frame ProtectedFrame bottom")
assert(ThorSplitDB.selective.profiles.Default.ProtectedFrame==nil)
inCombat=true
SlashCmdList.THORSPLIT("frame PolestarGuideFrame top")
assert(ThorSplitDB.selective.profiles.Default.PolestarGuideFrame==nil)
inCombat=false
SlashCmdList.THORSPLIT("frame PolestarGuideFrame top 0.5 0.5 1")
eq(PolestarGuideFrame.points[1][4],480)
SlashCmdList.THORSPLIT("off")
assert(PolestarGuideFrame.points[1][1]=="TOPLEFT")
assert(WorldFrame.points[1][1]=="ALL")
assert(not splitMarker:IsShown())
SlashCmdList.THORSPLIT("on")
eq(PolestarGuideFrame.points[1][4],480)
assert(splitMarker:IsShown())
SlashCmdList.THORSPLIT("mode legacy")
assert(ThorSplitDB.mode==nil and mode)
io.write("PASS: side/stacked geometry, root isolation, placement, fit, profiles, native restore, protected/combat refusal, on/off and legacy switch\n")

local legacyCalled=false
local classic={StartLegacy=function() legacyCalled=true end,
    StartSelective=function() error("wrong mode chosen") end}
ThorSplitDB=nil
assert(loadfile("thorsplit/addon/ThorSplit/Bootstrap.lua"))("ThorSplit",classic)
event.scripts.OnEvent(event,"ADDON_LOADED","ThorSplit")
assert(legacyCalled and ThorSplitDB)
io.write("PASS: delayed SavedVariables initialisation and exclusive mode dispatch\n")

-- V2 runs with the same mock APIs, using a separate SavedVariables namespace.
local canvas,secondary
local create=CreateFrame
CreateFrame=function(kind,name,parent)
    local f=create(kind,name,parent)
    function f:EnableMouse() end
    function f:Show() self.shown=true end
    if name=="ThorSplitCanvas" then canvas=f; f:SetSize(1580,540) end
    if name=="ThorSplitBottom" then secondary=f end
    return f
end
function UIParent:SetAllPoints(rel) self.points={{"ALL",rel}} end
-- Reproduce the client's restricted root anchor family. The old v2
-- incorrectly anchored WorldFrame to the full measuring canvas.
local rootSetPoint=WorldFrame.SetPoint
local function restrictedPoint(self,point,relative,relativePoint,x,y)
    assert(relative==nil,"SetPoint would result in anchor family connection")
    rootSetPoint(self,point,relative,relativePoint,x,y)
end
WorldFrame.SetPoint=restrictedPoint
UIParent.SetPoint=restrictedPoint
function PolestarGuideFrame:IsClampedToScreen() return self.clamp end
function PolestarGuideFrame:SetClampedToScreen(v) self.clamp=v end
PolestarGuideFrame.clamp=true
local hook
hooksecurefunc=function(f,key,cb) if f==PolestarGuideFrame then hook=cb end end
GetTime=function() return 10 end
local v={}
for _,file in ipairs({"V2","Selective","Bootstrap"}) do
    assert(loadfile("thorsplit/addon/ThorSplit/"..file..".lua"))("ThorSplit",v)
end
ThorSplitDB={mode="v2",selective={active="untouched"}}
local loadV=event
loadV.scripts.OnEvent(loadV,"ADDON_LOADED","ThorSplit")
local ev=event
local function fire(e) ev.scripts.OnEvent(ev,e) end
local cmd=SlashCmdList.THORSPLIT
fire("PLAYER_LOGIN")
assert(UIParent.points[1][2]==nil and splitMarker:GetParent()==canvas)
eq(WorldFrame.points[2][4],-620)
eq(UIParent.points[2][4],-620)
assert(secondary.points[1][2]==UIParent and secondary.points[1][3]=="TOPRIGHT")
assert(secondary.points[2][2]==UIParent)
eq(secondary.points[2][4],620)
eq(secondary.points[2][5],0)
assert(secondary:IsShown() and splitMarker:IsShown())
eq(select(2,v.V2.rect("top")),960)
-- Different effective scales must still produce the same physical seam.
UIParent:SetScale(.8)
WorldFrame:SetScale(.5)
fire("UI_SCALE_CHANGED")
eq(UIParent.points[2][4]*UIParent:GetEffectiveScale(),-620)
eq(WorldFrame.points[2][4]*WorldFrame:GetEffectiveScale(),-620)
eq(secondary.points[2][4]*secondary:GetEffectiveScale(),620)
UIParent:SetScale(1)
WorldFrame:SetScale(1)
fire("UI_SCALE_CHANGED")
cmd("pin PolestarGuideFrame bottom TOPRIGHT -10 -10 1")
local function verifyPin()
    local pt=PolestarGuideFrame.points[1]
    assert(pt[1]=="TOPRIGHT" and pt[2]==secondary and pt[3]=="TOPRIGHT")
    eq(pt[4],-10); eq(pt[5],-10)
    assert(PolestarGuideFrame.clamp==false)
end
verifyPin()
PolestarGuideFrame:SetSize(320,270)
PolestarGuideFrame:SetAllPoints()
hook()
verifyPin()
PolestarGuideFrame:SetAllPoints()
fire("PLAYER_ENTERING_WORLD")
verifyPin()
GetPhysicalScreenSize=function() return 1280,720 end
fire("DISPLAY_SIZE_CHANGED")
assert(not splitMarker:IsShown() and UIParent.points[1][2]==nil)
GetPhysicalScreenSize=function() return 1280,1836 end
canvas:SetSize(1280,1836)
fire("DISPLAY_SIZE_CHANGED")
verifyPin()
eq(select(3,v.V2.rect("bottom")),-1116)
eq(WorldFrame.points[2][5],1116)
eq(UIParent.points[2][5],1116)
assert(secondary.points[1][2]==UIParent and secondary.points[1][3]=="BOTTOMLEFT")
eq(secondary.points[2][5],-1116)
assert(secondary:IsShown() and splitMarker:IsShown())
-- A tablet with a 16:9 screen below it, and a pair given by hand.
GetPhysicalScreenSize=function() return 5074,1504 end
canvas:SetSize(5074,1504)
fire("DISPLAY_SIZE_CHANGED")
assert(secondary:IsShown()); eq(select(2,v.V2.rect("top")),2400)
GetPhysicalScreenSize=function() return 4000,1000 end
canvas:SetSize(4000,1000)
v.V2.reset(); fire("DISPLAY_SIZE_CHANGED")
assert(not secondary:IsShown(),"an unknown pair isn't split")
cmd("screens 2500x1000 1500x1000")
assert(secondary:IsShown()); eq(select(2,v.V2.rect("top")),2500)
cmd("screens auto")
cmd("frame PolestarGuideFrame native")
assert(PolestarGuideFrame.clamp)
cmd("mode selective")
assert(ThorSplitDB.mode=="selective" and ThorSplitDB.selective.active=="untouched")
assert(UIParent.points[1][2]==nil)
io.write("PASS: v2 canvas, corner pin, late addon move, transient resize, stacked, restore, rollback\n")
