-- Small read-only aura overlays. No secure cancellation or aura actions.
local _, C = ...
local function aura(index,filter)
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        local ok,a=pcall(C_UnitAuras.GetAuraDataByIndex,"player",index,filter)
        if ok and C.readable(a) and type(a)=="table" then return a end
        return nil
    end
    if UnitAura then
        local ok,name,icon,count,_,duration,expires=pcall(UnitAura,"player",index,filter)
        if ok and C.readable(name) and name then
            return {name=name,icon=icon,applications=count,duration=duration,expirationTime=expires}
        end
    end
end
local function update(slot,a)
    slot.frame:SetShown(a~=nil)
    slot.extra:Hide()
    if not a then return end
    slot.icon:Show()
    local ok=pcall(slot.icon.SetTexture,slot.icon,a.icon)
    if not ok then slot.icon:SetTexture("Interface/Icons/INV_Misc_QuestionMark") end
    local count=C.number(a.applications)
    slot.count:SetText(count and count>1 and tostring(count) or "")
    local duration,expires=C.number(a.duration),C.number(a.expirationTime)
    if duration and expires and duration>0 and expires>0 then
        if slot.duration~=duration or slot.expires~=expires then
            pcall(slot.cd.SetCooldown,slot.cd,expires-duration,duration)
        end
        slot.cd:Show()
    else
        if slot.cd.Clear then pcall(slot.cd.Clear,slot.cd) end
        slot.cd:Hide()
    end
    slot.duration,slot.expires=duration,expires
end
function C.newHomeAuras(parent,level)
    local overlay={groups={}}
    for _,filter in ipairs({"HELPFUL","HARMFUL"}) do
        local list={}
        overlay.groups[filter]=list
        for i=1,12 do
            local f=CreateFrame("Frame",nil,parent)
            f:SetSize(22,22)
            f:SetFrameLevel(level)
            f:SetFrameStrata("HIGH")
            local col,row=(i-1)%6,math.floor((i-1)/6)
            if filter=="HELPFUL" then
                f:SetPoint("TOPLEFT",parent,"TOPLEFT",3+col*24,-3-row*24)
            else
                f:SetPoint("BOTTOMLEFT",parent,"BOTTOMLEFT",3+col*24,3+row*24)
            end
            if filter=="HELPFUL" then C.fill(f,.17,.22,.26) else C.fill(f,.78,.13,.14) end
            local icon=f:CreateTexture(nil,"ARTWORK")
            icon:SetPoint("TOPLEFT",1,-1); icon:SetPoint("BOTTOMRIGHT",-1,1)
            icon:SetTexCoord(.07,.93,.07,.93)
            local cd=CreateFrame("Cooldown",nil,f,"CooldownFrameTemplate")
            cd:SetAllPoints(icon); cd:EnableMouse(false)
            if cd.SetDrawEdge then cd:SetDrawEdge(false) end
            if cd.SetHideCountdownNumbers then cd:SetHideCountdownNumbers(true) end
            local labels=CreateFrame("Frame",nil,f)
            labels:SetAllPoints(f); labels:SetFrameLevel(level+3)
            local count=C.label(labels,10); count:SetFont(STANDARD_TEXT_FONT,10,"OUTLINE")
            count:SetPoint("BOTTOMRIGHT",-1,1)
            local extra=C.label(labels,12); extra:SetFont(STANDARD_TEXT_FONT,12,"OUTLINE")
            extra:SetPoint("CENTER")
            f:Hide()
            list[i]={frame=f,icon=icon,count=count,cd=cd,extra=extra}
        end
    end
    -- In combat your auras can't be read by addons: then the game draws
    -- them itself, in one row at the same place.
    overlay.rows={}
    local function gameRow(filter)
        if overlay.rows[filter]==nil and C.auraRow and not InCombatLockdown() then
            local c=C.auraRow(parent,"player",filter,8,20)
            overlay.rows[filter]=c or false
            if c then
                c:ClearAllPoints()
                if filter=="HELPFUL" then c:SetPoint("TOPLEFT",parent,"TOPLEFT",4,-4)
                else c:SetPoint("BOTTOMLEFT",parent,"BOTTOMLEFT",4,4) end
                pcall(c.SetFrameStrata,c,"HIGH"); pcall(c.SetFrameLevel,c,level)
            end
        end
        return overlay.rows[filter] or nil
    end
    function overlay:refresh()
        for filter,list in pairs(self.groups) do
            local active={}
            for i=1,40 do
                local a=aura(i,filter)
                if not a then break end
                active[#active+1]=a
            end
            local row=gameRow(filter)
            if row then row:SetAlpha(#active==0 and 1 or 0) end
            for i,slot in ipairs(list) do
                update(slot,active[i])
                if i==#list and #active>#list then
                    slot.icon:Hide(); slot.cd:Hide(); slot.count:SetText("")
                    slot.extra:SetText("+"..(#active-#list+1)); slot.extra:Show()
                end
            end
        end
    end
    return overlay
end
