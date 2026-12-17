-- SavedVariables are only guaranteed available once this addon has loaded.
-- Register exactly one mode's events and slash handlers, never both.
local addon, ns = ...
local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(self, _, name)
    if name ~= addon then return end
    self:UnregisterEvent("ADDON_LOADED")
    ThorSplitDB = ThorSplitDB or {}
    if ThorSplitDB.mode == "selective" or ThorSplitDB.mode == "v2" then
        ns.StartSelective(addon, ns)
    else
        ns.StartLegacy(addon, ns)
    end
end)
