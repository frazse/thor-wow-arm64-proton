-- Two logical displays. Keep a full-window reference independent of both
-- Blizzard roots, including when WoW changes the scale or resolution.
local _, ns = ...
local V = {}
ns.V2 = V
local full, bottom
local side, width, height, split, topPart
-- The two screens' shapes (width / height). Side by side only their sum can
-- be read from the picture; the first one that fits is taken, or what
-- /thorsplit screens was told.
local SHAPES={
    {16/9,1240/1080},      -- AYN Thor
    {2400/1504,1920/1080}, -- RedMagic tablet with a 16:9 screen below it
    {16/9,16/9},
}
function V.shape(pw,ph)
    local own=V.screens
    for _,s in ipairs(own and {own} or SHAPES) do
        if math.abs(pw-ph*(s[1]+s[2]))<=3 then return s[1] end
    end
end
function V.initialize()
    full = CreateFrame("Frame", "ThorSplitCanvas")
    full:SetAllPoints(nil)
    bottom = CreateFrame("Frame", "ThorSplitBottom", UIParent)
    bottom:EnableMouse(false)
    bottom:Hide()
    return full
end

function V.reset()
    bottom:Hide()
    width=nil
    WorldFrame:ClearAllPoints()
    WorldFrame:SetAllPoints(nil)
    UIParent:ClearAllPoints()
    UIParent:SetAllPoints(nil)
end

function V.layout()
    local pw,ph = GetPhysicalScreenSize()
    local w,h = full:GetWidth(),full:GetHeight()
    if not pw or not ph or pw<=0 or ph<=0 or not w or not h or w<=0 or h<=0 then
        return false,"waiting for canvas"
    end
    side = pw/ph > 2
    -- Match the launcher's integer dimensions, including even rounding.
    local aspect = side and V.shape(pw,ph)
    local topW = side and math.floor(ph*(aspect or 16/9)+.5) or pw
    local topH = side and ph or math.floor(pw*9/16)
    if side and not aspect or
       not side and math.abs(ph-topH-pw*1080/1240)>2 then
        return false,"waiting for a ThorSplit resolution"
    end
    topPart=topW/pw
    local ue,we,fe=UIParent:GetEffectiveScale(),WorldFrame:GetEffectiveScale(),full:GetEffectiveScale()
    if ue<=0 or we<=0 or fe<=0 then return false,"waiting for scale" end
    width,height=w*fe/ue,h*fe/ue
    split=side and width*topW/pw or height*topH/ph
    -- WorldFrame belongs to a restricted anchor family. Anchoring it to
    -- an addon frame can fail with "anchor family connection", even if
    -- the addon frame is parentless. Use screen-relative anchors (nil)
    -- for both Blizzard roots. Never connect them to our measuring canvas.
    local dx,dy=(topW/pw-1)*w*fe,(1-topH/ph)*h*fe
    WorldFrame:ClearAllPoints()
    WorldFrame:SetPoint("TOPLEFT",nil,"TOPLEFT",0,0)
    WorldFrame:SetPoint("BOTTOMRIGHT",nil,"BOTTOMRIGHT",dx/we,dy/we)
    UIParent:ClearAllPoints()
    UIParent:SetPoint("TOPLEFT",nil,"TOPLEFT",0,0)
    UIParent:SetPoint("BOTTOMRIGHT",nil,"BOTTOMRIGHT",dx/ue,dy/ue)
    -- Keep all bottom anchors within UIParent's family, extrapolating
    -- its edge to the physical second panel rather than mixing roots.
    bottom:ClearAllPoints()
    bottom:SetPoint("TOPLEFT",UIParent,side and "TOPRIGHT" or "BOTTOMLEFT",0,0)
    bottom:SetPoint("BOTTOMRIGHT",UIParent,"BOTTOMRIGHT",-dx/ue,-dy/ue)
    bottom:Show()
    return true,"split"
end
-- Whether the 3D view still ends where layout() put it. The game gives it
-- the whole window back after a film (a new character's intro).
function V.intact()
    if not width or not side then return true end
    local pw,ph=GetPhysicalScreenSize()
    local w,fe,we=full:GetWidth(),full:GetEffectiveScale(),WorldFrame:GetEffectiveScale()
    if not pw or pw<=0 or not w or w<=0 or we<=0 then return true end
    local want=w*fe/we*topPart
    return math.abs(WorldFrame:GetWidth()-want)<=2
end

-- Coordinates for the drag overlay are relative to the primary bottom-left.
function V.rect(screen)
    if not width then return end
    if side then
        if screen=="top" then return 0,split,0,height end
        return split,width,0,height
    end
    if screen=="top" then return 0,width,0,split end
    return 0,width,split-height,0
end

local anchors = {TOPLEFT=true, TOP=true, TOPRIGHT=true, LEFT=true, CENTER=true,
                 RIGHT=true, BOTTOMLEFT=true, BOTTOM=true, BOTTOMRIGHT=true}
function V.valid(point) return anchors[point] end
function V.point(entry,x,y,w,h,fw,fh)
    local p=entry.point
    if not anchors[p] then
        local a=y>2/3 and "TOP" or y<1/3 and "BOTTOM" or ""
        local b=x>2/3 and "RIGHT" or x<1/3 and "LEFT" or ""
        p=a..b
        if p=="" then p="CENTER" end
    end
    local function offset(extent,size,pos,low,high,stored)
        local range=math.max(0,extent-size)
        local base=p:find(low) and 0 or p:find(high) and range or range/2
        local d=stored or (pos*extent-size/2-base)
        return math.max(-base,math.min(range-base,d))
    end
    return p,offset(w,fw,x,"LEFT","RIGHT",entry.dx),offset(h,fh,y,"BOTTOM","TOP",entry.dy)
end

function V.position(f,entry,k,fw,fh)
    local l,r,b,t=V.rect(entry.screen)
    local p,dx,dy=V.point(entry,entry.x,entry.y,r-l,t-b,fw*k,fh*k)
    if f.SetClampedToScreen and f.IsClampedToScreen then f:SetClampedToScreen(false) end
    f:ClearAllPoints()
    f:SetPoint(p,entry.screen=="top" and UIParent or bottom,p,dx/k,dy/k)
    if not entry.point then entry.point,entry.dx,entry.dy=p,dx,dy end
end

-- Debounce external moves. Ignore writes from our own placement and cap
-- rapid repeated overrides from other layout managers.
local observed={}
function V.watch(f,name,repair)
    if observed[f] then return end
    observed[f]=true
    local queued,last=false,-10
    local function changed()
        if V.writing or queued or GetTime()-last<.2 then return end
        queued=true
        C_Timer.After(.15,function()
            queued=false
            last=GetTime()
            repair(name)
        end)
    end
    if hooksecurefunc then hooksecurefunc(f,"SetPoint",changed) end
    if f.HookScript then
        f:HookScript("OnShow",changed)
        f:HookScript("OnSizeChanged",changed)
    end
end

-- An independent hit test for hardware validation, without touching an addon.
local probe
function V.probe(say)
    if not width then say("wait for the split to activate"); return end
    if not probe then
        probe=CreateFrame("Button","ThorSplitBottomProbe",bottom,"UIPanelButtonTemplate")
        probe:SetSize(220,56)
        probe:SetPoint("CENTER",bottom,"CENTER",0,0)
        probe:SetFrameStrata("DIALOG")
        probe:SetText("Tap to test bottom screen")
        probe:SetScript("OnClick",function(self)
            self:Hide()
            say("bottom screen tap received")
        end)
        probe:Hide()
    end
    probe:SetShown(not probe:IsShown())
end
