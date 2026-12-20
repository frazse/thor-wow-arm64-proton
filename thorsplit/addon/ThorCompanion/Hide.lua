-- The game's own frames that the second screen now shows: its controller
-- bar, the player frame, the XP / reputation bar, and buffs / debuffs.
-- They're only made see-through (alpha 0, kept there): nothing is moved,
-- reparented, unregistered or written onto them, so the game's own code
-- (the controller bar's buttons our binds press, Interact, the window
-- navigation) runs exactly as before.
-- /thorcompanion hide <pad|player|xp|auras|swing|pet|minimap> on|off
local _,C=...
local GROUPS={
    pad={"GamepadMainActionBarFrame"},
    player={"PlayerFrame"},
    xp={"MainStatusTrackingBarContainer","SecondaryStatusTrackingBarContainer","StatusTrackingBarManager",
        "MainMenuExpBar","ReputationWatchBar"},
    auras={"BuffFrame","DebuffFrame","TemporaryEnchantFrame"},
    -- (Home draws the swing timers: the game's own are kept see-through on
    -- every page, not only while Home is up)
    swing={"SwingTimerMainHandFrame","SwingTimerOffHandFrame","SwingTimerRangedFrame"},
    -- (the pet card shows your pet)
    pet={"PetFrame"},
    -- (the minimap: only while it isn't docked on Home, where it's shown)
    minimap={"MinimapCluster"},
}
local ORDER={"pad","player","xp","auras","swing","pet","minimap"}
local NAMES={pad="the game's controller bar",player="the player frame",xp="the XP / reputation bar",auras="buffs and debuffs",
    swing="the game's swing timers",pet="the pet frame",minimap="the minimap (while it isn't on Home)"}
-- a group that's hidden only some of the time
local WHEN={minimap=function() return not (C.nativeMinimapActive and C.nativeMinimapActive()) end}

local function settings()
    C.db.hideGame=C.db.hideGame or {}
    local h=C.db.hideGame
    for _,g in ipairs(ORDER) do if h[g]==nil then h[g]=true end end
    return h
end
-- frame -> its group; the alpha the game last asked for (given back when shown again)
local owner,gameAlpha,busy,hooked={},{},{},{}
local function wanted(f)
    local g=owner[f]
    if not (g and C.db and settings()[g]) then return false end
    return not WHEN[g] or WHEN[g]()
end
local function apply(f)
    if busy[f] then return end
    busy[f]=true
    pcall(f.SetAlpha,f,wanted(f) and 0 or (gameAlpha[f] or 1))
    busy[f]=nil
end
local function take(f,group)
    owner[f]=group
    if not hooked[f] then
        hooked[f]=true
        local ok,a=pcall(f.GetAlpha,f)
        gameAlpha[f]=ok and a or 1
        pcall(hooksecurefunc,f,"SetAlpha",function(self,a)
            if busy[self] then return end
            gameAlpha[self]=a
            if wanted(self) and a~=0 then apply(self) end
        end)
    end
    apply(f)
end
local function scan()
    if not C.db then return end
    settings()
    for group,names in pairs(GROUPS) do
        for _,name in ipairs(names) do
            local f=_G[name]
            if type(f)=="table" and f.SetAlpha and f.GetAlpha then take(f,group) end
        end
    end
end
C.hideGameFrames=scan
-- frames that load later (the controller bar, the status bars) are taken
-- up when they appear
local watch=CreateFrame("Frame")
watch:RegisterEvent("PLAYER_LOGIN")
watch:RegisterEvent("ADDON_LOADED")
watch:RegisterEvent("PLAYER_ENTERING_WORLD")
watch:SetScript("OnEvent",function() C_Timer.After(.2,scan) end)
local wait=0
watch:SetScript("OnUpdate",function(_,dt)
    wait=wait-dt
    if wait>0 then return end
    -- (often enough to catch the minimap leaving Home's dock)
    wait=.5
    scan()
end)

function C.hideCommand(arg)
    local group,state=(arg or ""):lower():match("^(%S*)%s*(%S*)$")
    local h=settings()
    if GROUPS[group] and (state=="on" or state=="off") then
        h[group]=state=="on"
        scan()
        print("|cff66ccffThorCompanion|r: "..NAMES[group]..(h[group] and " hidden" or " shown"))
        return
    end
    local parts={}
    for _,g in ipairs(ORDER) do parts[#parts+1]=g.."="..(h[g] and "hidden" or "shown") end
    print("|cff66ccffThorCompanion|r: "..table.concat(parts,"  ").."   (/thorcompanion hide <"..table.concat(ORDER,"|").."> on|off)")
end
