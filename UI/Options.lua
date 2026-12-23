--[[
    Homestead - Options bootstrap
    Registers the Homestead launcher in Blizzard Settings.
]]

local _, HA = ...
local F = _G.Foundry_1_0

local function RegisterOptions()
    -- This bootstrap runs outside OnEnable, so it needs its own collision gate.
    if HA.__collisionStandDown then
        return
    end
    local Settings = F:RequireModule("Settings", 2)
    local launcher = Settings:New({
        title = HA.L["Homestead"] or "Homestead",
        buttonText = HA.L["Open Homestead Options"] or "Open Homestead Options",
        launch = function()
            HA.OptionsFrame:Open()
        end,
    })
    if launcher and HA.Addon and HA.Addon.Debug then
        HA.Addon:Debug("Native options registered")
    end
end

if HA.Addon then
    C_Timer.After(0, RegisterOptions)
else
    local initFrame = CreateFrame("Frame")
    initFrame:RegisterEvent("PLAYER_LOGIN")
    initFrame:SetScript("OnEvent", function(self)
        self:UnregisterEvent("PLAYER_LOGIN")
        RegisterOptions()
    end)
end
