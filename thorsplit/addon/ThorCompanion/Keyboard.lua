-- A keyboard on the second screen, for the page's own text boxes: chat,
-- the bag search and the auction search. Letters go into the box they are
-- meant for, so a real keyboard keeps working beside it.
local _,C=...
local KEYW,KEYH,GAP=48,42,4
local LETTERS={
    {"1","2","3","4","5","6","7","8","9","0"},
    {"q","w","e","r","t","y","u","i","o","p","å"},
    {"a","s","d","f","g","h","j","k","l","ö","ä"},
    {"z","x","c","v","b","n","m",",",".","-"},
}
local SIGNS={
    {"1","2","3","4","5","6","7","8","9","0"},
    {"!","?",":",";","'","\"","(",")","/","+","="},
    {"@","#","&","%","*","_","<",">","[","]","~"},
    {"é","ü","æ","ø","ß","€","^",",",".","-"},
}
local UPPER={["å"]="Å",["ä"]="Ä",["ö"]="Ö",["é"]="É",["ü"]="Ü",["æ"]="Æ",["ø"]="Ø"}
local kb={keys={}}

-- (off by itself in window mode, where a real keyboard is at hand)
function C.keyboardOn()
    if C.db and C.db.keyboard~=nil then return C.db.keyboard end
    return not (C.windowMode and C.windowMode())
end
local function face(ch)
    if not kb.shift then return ch end
    return UPPER[ch] or (#ch==1 and ch:upper()) or ch
end
-- What is typed so far, its end always in sight.
local function drawText()
    if not kb.f or not kb.f:IsShown() then return end
    local label=kb.opts.label and kb.opts.label() or ""
    kb.label:SetText(label)
    local s=C.text(kb.box:GetText()):gsub("|","||")
    local room=560-(kb.label:GetStringWidth() or 0)
    kb.text:SetText(s.."_")
    while s~="" and (kb.text:GetStringWidth() or 0)>room do
        s=s:gsub("^[%z\1-\127\194-\244][\128-\191]*","",1)
        kb.text:SetText(s.."_")
    end
end
local function drawKeys()
    local rows=kb.signs and SIGNS or LETTERS
    for y,row in ipairs(rows) do
        for x,ch in ipairs(row) do kb.keys[y][x].label:SetText(face(ch)); kb.keys[y][x].ch=ch end
    end
    kb.shiftBg:SetColorTexture(kb.shift and .13 or .16,kb.shift and .33 or .19,kb.shift and .43 or .23,1)
    kb.signLabel:SetText(kb.signs and "abc" or "?!/")
end
local function put(s)
    local b=kb.box
    if not b:HasFocus() then b:SetCursorPosition(#(b:GetText() or "")) end
    b:Insert(s)
    if kb.shift and s~=" " then kb.shift=false; drawKeys() end
end
local function erase()
    local b=kb.box
    local s=b:GetText() or ""
    local at=b:HasFocus() and b:GetCursorPosition() or #s
    -- (a letter such as å is two bytes: back to where it starts)
    local from=at
    while from>0 and (s:byte(from) or 0)>=128 and (s:byte(from) or 0)<192 do from=from-1 end
    if from<1 then return end
    b:SetText(s:sub(1,from-1)..s:sub(at+1))
    b:SetCursorPosition(from-1)
end
function C.hideKeyboard()
    if kb.f then kb.f:Hide() end
end
function C.leaveKeyboard()
    if kb.f and kb.f:IsShown() and not kb.opts.keep then kb.box:ClearFocus(); kb.f:Hide() end
end
-- opts: word (the green key), done (what it does), label (text before what
-- is typed), close (extra on Hide), capital (starts with a capital)
-- keep (stays up when the page changes: what is typed has its own line)
function C.showKeyboard(box,opts)
    local root=C.dashboard and C.dashboard()
    if not C.keyboardOn() or not root or not root:IsVisible() then return end
    if not kb.f then kb:build(root) end
    kb.box,kb.opts=box,opts or {}
    if not kb.hooked[box] then
        kb.hooked[box]=true
        box:HookScript("OnTextChanged",function(f) if kb.box==f then drawText() end end)
    end
    local f=kb.f
    kb.signs=false
    kb.shift=kb.opts.capital and (box:GetText() or "")=="" or false
    kb.doneLabel:SetText(kb.opts.word or "Done")
    f:Show()
    drawKeys(); drawText()
end
C.keyboardLabel=drawText
function kb:build(parent)
    self.hooked={}
    self.height=36+5*(KEYH+GAP)+4
    local f=CreateFrame("Frame",nil,parent)
    f:SetSize(576,self.height); f:EnableMouse(true); f:Hide()
    C.fill(f,.045,.055,.07)
    -- (just above the tabs, over whatever the page has there: Home's buffs are
    -- on HIGH too, the cards on DIALOG)
    f:SetPoint("BOTTOMLEFT",12,66); f:SetFrameStrata("FULLSCREEN")
    f:SetScript("OnHide",function(s) if s:IsShown() then s:Hide() end end)
    self.f=f
    local field=CreateFrame("Frame",nil,f); field:SetPoint("TOPLEFT",0,0); field:SetSize(576,32)
    C.fill(field,.02,.025,.035)
    self.label=C.label(field,15,{.55,.8,.92}); self.label:SetPoint("LEFT",6,0); self.label:SetWordWrap(false)
    self.text=C.label(field,15); self.text:SetPoint("LEFT",self.label,"RIGHT",5,0); self.text:SetWordWrap(false)
    local function key(title,w,x,y,fn,onUp)
        local b,bg,l=C.button(f,title,w,KEYH,fn)
        b:SetPoint("TOPLEFT",x,-36-(y-1)*(KEYH+GAP))
        C.chrome(bg,"key")
        -- letters on the touch, not on the lift: quick typing loses none
        if not onUp then b:RegisterForClicks("LeftButtonDown") end
        return b,bg,l
    end
    for y,row in ipairs(LETTERS) do
        self.keys[y]={}
        local left=(576-(#row*KEYW+(#row-1)*GAP))/2
        for x in ipairs(row) do
            local k={}
            local _,_,l=key("",KEYW,left+(x-1)*(KEYW+GAP),y,function() put(face(k.ch)) end)
            k.label=l
            self.keys[y][x]=k
        end
    end
    local _,_
    _,self.shiftBg,_=key("Shift",84,4,5,function() kb.shift=not kb.shift; drawKeys() end)
    _,_,self.signLabel=key("?!/",56,92,5,function() kb.signs=not kb.signs; drawKeys() end)
    key("Space",172,152,5,function() put(" ") end)
    local e=key("Erase",76,328,5,function() erase(); kb.again=.45 end)
    e:SetScript("OnUpdate",function(b,dt)
        if not kb.again then return end
        if b:GetButtonState()~="PUSHED" then kb.again=nil return end
        kb.again=kb.again-dt
        if kb.again<=0 then kb.again=.07; erase() end
    end)
    local d,dbg,dl=key("Done",84,408,5,function()
        local fn=kb.opts.done
        if fn then fn() else kb.box:ClearFocus(); C.hideKeyboard() end
    end,true)
    self.doneLabel=dl
    dbg:SetColorTexture(.12,.29,.21,1)
    d:SetScript("OnEnter",function() dbg:SetColorTexture(.17,.38,.28,1) end)
    d:SetScript("OnLeave",function() dbg:SetColorTexture(.12,.29,.21,1) end)
    -- (Shift keeps its lit colour)
    key("Hide",76,496,5,function()
        local fn=kb.opts.close
        kb.box:ClearFocus(); C.hideKeyboard()
        if fn then fn() end
    end,true)
    local sb=self.shiftBg:GetParent()
    sb:SetScript("OnEnter",nil); sb:SetScript("OnLeave",nil)
end
function C.keyboardCommand(mode)
    if mode=="on" then C.db.keyboard=true elseif mode=="off" then C.db.keyboard=false; C.hideKeyboard()
    elseif mode=="auto" then C.db.keyboard=nil end
    print("|cff80d5eeThorCompanion:|r Touch keyboard: "..(C.keyboardOn() and "on" or "off")..(C.db.keyboard==nil and " (auto: on with a second screen)" or "")
        .."  -  /thorcompanion keyboard on | off | auto")
end
