--[[
    Homestead - Locker Overlay Integration
    Adds decor status icons to Locker bag and bank item buttons using
    weak-keyed tracking so Homestead never writes fields onto Locker frames.
]]

local _, HA = ...

local CatalogStore = HA.CatalogStore
local Constants = HA.Constants
local Events = HA.Events
local Overlay = HA.Overlay
local SourceManager = HA.SourceManager

local OVERLAY_CONFIG = Constants.Overlay or {
    ICON_SIZE = 14,
    DEFAULT_ANCHOR = "TOPLEFT",
    OFFSET_X = 2,
    OFFSET_Y = -2,
    LEVEL_OFFSET = 10,
}

local MAX_SCAN_DEPTH = 8
local SCAN_DEBOUNCE_SECONDS = 0.05

-- Weak-keyed tables so Homestead tracks Locker frames without mutating them
-- or keeping pooled/collected frames alive.
local hookedRoots = setmetatable({}, { __mode = "k" })
local hookedButtons = setmetatable({}, { __mode = "k" })
local hookedScrollFrames = setmetatable({}, { __mode = "k" })
local trackedButtons = setmetatable({}, { __mode = "k" })
local buttonRootKind = setmetatable({}, { __mode = "k" })

-- Reused scratch tables (cleared synchronously per scan / overwritten per call).
local seenFrames = {}
local homestoneOptionsScratch = {}

local isHooked = false
local scanPending = false
local waitFrame = nil

-------------------------------------------------------------------------------
-- Helpers
-------------------------------------------------------------------------------

local function IsForbiddenFrame(frame)
    return frame and type(frame.IsForbidden) == "function" and frame:IsForbidden() == true
end

local function IsBankBagID(bagID)
    if bagID == BANK_CONTAINER then
        return true
    end
    if type(bagID) ~= "number" or not Enum or not Enum.BagIndex then
        return false
    end

    local bagIndex = Enum.BagIndex
    local characterBankMain = bagIndex.Characterbanktab or bagIndex.CharacterBank
    return bagID == bagIndex.Bank
        or bagID == bagIndex.Reagentbank
        or bagID == bagIndex.BankBag_1
        or bagID == bagIndex.BankBag_2
        or bagID == bagIndex.BankBag_3
        or bagID == bagIndex.BankBag_4
        or bagID == bagIndex.BankBag_5
        or bagID == bagIndex.BankBag_6
        or bagID == bagIndex.BankBag_7
        or (characterBankMain and bagID == characterBankMain)
        or bagID == bagIndex.CharacterBankTab_1
        or bagID == bagIndex.CharacterBankTab_2
        or bagID == bagIndex.CharacterBankTab_3
        or bagID == bagIndex.CharacterBankTab_4
        or bagID == bagIndex.CharacterBankTab_5
        or bagID == bagIndex.CharacterBankTab_6
        or bagID == bagIndex.AccountBankTab_1
        or bagID == bagIndex.AccountBankTab_2
        or bagID == bagIndex.AccountBankTab_3
        or bagID == bagIndex.AccountBankTab_4
        or bagID == bagIndex.AccountBankTab_5
end

local function IsLiveContainerButton(frame)
    return type(frame.GetBagID) == "function" or type(frame.GetItemLocation) == "function"
end

local function IsLockerItemButton(frame)
    if not frame or IsForbiddenFrame(frame) then
        return false
    end
    if IsLiveContainerButton(frame) then
        return true
    end
    if type(frame.SetItemButtonTexture) == "function" then
        return true
    end
    if type(frame.GetObjectType) == "function" and frame:GetObjectType() == "ItemButton" then
        return true
    end
    return false
end

local function GetLockerButtonContextAndLink(button, rootKind)
    if IsLiveContainerButton(button) then
        local bagID = nil
        if type(button.GetBagID) == "function" then
            bagID = button:GetBagID()
        end
        if bagID == nil and type(button.GetParent) == "function" then
            local parent = button:GetParent()
            if parent and not IsForbiddenFrame(parent) and type(parent.GetID) == "function" then
                bagID = parent:GetID()
            end
        end

        local itemLink = nil
        if type(button.GetItemLocation) == "function" and C_Item and C_Item.GetItemLink then
            local itemLocation = button:GetItemLocation()
            if itemLocation and type(itemLocation.IsValid) == "function" and itemLocation:IsValid() then
                itemLink = C_Item.GetItemLink(itemLocation)
            end
        end

        if not itemLink and bagID ~= nil and type(button.GetID) == "function"
                and C_Container and C_Container.GetContainerItemLink then
            local slotIndex = button:GetID()
            if slotIndex ~= nil then
                itemLink = C_Container.GetContainerItemLink(bagID, slotIndex)
            end
        end

        local isBank
        if bagID ~= nil then
            isBank = IsBankBagID(bagID)
        else
            isBank = (rootKind == "bank")
        end
        return itemLink, isBank
    end

    local itemLink = type(button.hyperlink) == "string" and button.hyperlink or nil
    return itemLink, (rootKind == "bank")
end

local function ClearLockerButton(button)
    if not button or not Overlay or not Overlay.GetOverlay or not Overlay.ClearHomestoneTextures then
        return
    end
    local overlay = Overlay:GetOverlay(button)
    if overlay then
        Overlay:ClearHomestoneTextures(overlay)
    end
end

local function UpdateLockerButton(button)
    if not button or IsForbiddenFrame(button) then
        return
    end

    if type(button.IsVisible) == "function" and not button:IsVisible() then
        ClearLockerButton(button)
        return
    end

    if not HA.Addon or not HA.Addon.db or not HA.Addon.db.profile then
        ClearLockerButton(button)
        return
    end

    local settings = HA.Addon.db.profile.overlay
    if not settings or not settings.enabled then
        ClearLockerButton(button)
        return
    end

    if not CatalogStore or not SourceManager then
        ClearLockerButton(button)
        return
    end

    local itemLink, isBank = GetLockerButtonContextAndLink(button, buttonRootKind[button])
    local contextEnabled = isBank and settings.showOnBank or (not isBank and settings.showOnBags)
    if not contextEnabled or not itemLink then
        ClearLockerButton(button)
        return
    end

    local itemID = C_Item and C_Item.GetItemInfoInstant and C_Item.GetItemInfoInstant(itemLink)
    if not itemID or not CatalogStore:IsDecorItem(itemLink) then
        ClearLockerButton(button)
        return
    end

    local status = SourceManager:GetInventoryItemStatus(itemID)
    if not status then
        ClearLockerButton(button)
        return
    end

    local overlay = Overlay and Overlay.GetOverlay and Overlay:GetOverlay(button)
    if not overlay and Overlay and Overlay.CreateOverlay then
        overlay = Overlay:CreateOverlay(button, function()
            UpdateLockerButton(button)
        end)
    end
    if not overlay then
        return
    end

    -- Reuse the scratch table in place; both fields are always overwritten
    -- below so neither can carry a stale value from a previous item.
    homestoneOptionsScratch.size = settings.iconSize or OVERLAY_CONFIG.ICON_SIZE
    homestoneOptionsScratch.anchor = settings.iconAnchor or OVERLAY_CONFIG.DEFAULT_ANCHOR or "TOPLEFT"
    Overlay:SetHomestoneState(overlay, status, homestoneOptionsScratch)
end

-------------------------------------------------------------------------------
-- Tree Discovery & Coalesced Scanning
-------------------------------------------------------------------------------

local function IsRootShown(rootFrame)
    return rootFrame and not IsForbiddenFrame(rootFrame)
        and type(rootFrame.IsShown) == "function" and rootFrame:IsShown() == true
end

local function IsAnyLockerVisible()
    return IsRootShown(_G.LockerFrame) or IsRootShown(_G.LockerBankFrame)
end

local ScheduleScan  -- forward declaration

local function HookItemButton(button, rootKind)
    if not hookedButtons[button] then
        hookedButtons[button] = true
        trackedButtons[button] = true
        buttonRootKind[button] = rootKind

        if Overlay and Overlay.CreateOverlay then
            Overlay:CreateOverlay(button, function()
                UpdateLockerButton(button)
            end)
        end

        if type(button.HookScript) == "function" then
            button:HookScript("OnShow", function(self)
                UpdateLockerButton(self)
            end)
            button:HookScript("OnHide", function(self)
                ClearLockerButton(self)
            end)
        end
    else
        buttonRootKind[button] = rootKind
    end

    UpdateLockerButton(button)
end

local function ScanNode(node, rootKind, depth)
    if not node or depth > MAX_SCAN_DEPTH or IsForbiddenFrame(node) or seenFrames[node] then
        return
    end
    seenFrames[node] = true

    if type(node.GetScrollChild) == "function" then
        if not hookedScrollFrames[node]
                and type(node.HasScript) == "function"
                and node:HasScript("OnVerticalScroll")
                and type(node.HookScript) == "function" then
            hookedScrollFrames[node] = true
            node:HookScript("OnVerticalScroll", function()
                ScheduleScan()
            end)
        end

        local scrollChild = node:GetScrollChild()
        if scrollChild and not IsForbiddenFrame(scrollChild) then
            ScanNode(scrollChild, rootKind, depth + 1)
        end
    end

    if type(node.GetChildren) ~= "function" then
        return
    end

    local childCount = select("#", node:GetChildren())
    for i = 1, childCount do
        local child = select(i, node:GetChildren())
        if child and not IsForbiddenFrame(child) then
            if IsLockerItemButton(child) then
                HookItemButton(child, rootKind)
            else
                ScanNode(child, rootKind, depth + 1)
            end
        end
    end
end

local function ScanLockerRoot(rootFrame, rootKind)
    if not IsRootShown(rootFrame) then
        return
    end
    wipe(seenFrames)
    ScanNode(rootFrame, rootKind, 0)
end

local function ScanVisibleLockerFrames()
    if not IsAnyLockerVisible() then
        return
    end
    ScanLockerRoot(_G.LockerFrame, "bags")
    ScanLockerRoot(_G.LockerBankFrame, "bank")
end

ScheduleScan = function()
    if scanPending then
        return
    end
    scanPending = true
    C_Timer.After(SCAN_DEBOUNCE_SECONDS, function()
        scanPending = false
        ScanVisibleLockerFrames()
    end)
end

-------------------------------------------------------------------------------
-- Refresh & Event Wiring
-------------------------------------------------------------------------------

local function RefreshVisibleLockerButtons()
    for button in pairs(trackedButtons) do
        if not IsForbiddenFrame(button) then
            UpdateLockerButton(button)
        end
    end
    ScanVisibleLockerFrames()
end

local function RefreshLockerOverlays()
    if not isHooked or not IsAnyLockerVisible() then
        return
    end
    HA.PerformanceTrace:Measure("external_bag_refresh", "locker", RefreshVisibleLockerButtons)
end

local function OnBagUpdate()
    if not IsAnyLockerVisible() then
        return
    end
    ScheduleScan()
end

-------------------------------------------------------------------------------
-- Initialization
-------------------------------------------------------------------------------

local function HookLockerRoot(rootFrame)
    if not rootFrame or IsForbiddenFrame(rootFrame) then
        return false
    end
    if not hookedRoots[rootFrame] then
        hookedRoots[rootFrame] = true
        if type(rootFrame.HookScript) == "function" then
            rootFrame:HookScript("OnShow", function()
                ScheduleScan()
            end)
        end
    end
    return true
end

local function HookIntegration()
    local bagsHooked = HookLockerRoot(_G.LockerFrame)
    local bankHooked = HookLockerRoot(_G.LockerBankFrame)

    if (bagsHooked or bankHooked) and not isHooked then
        if Events and Events.RegisterCallback then
            Events:RegisterCallback("bags", OnBagUpdate)
        end
        if Overlay and Overlay.RegisterExternalRefresher then
            Overlay:RegisterExternalRefresher("locker", RefreshLockerOverlays)
        end
        isHooked = true
        if IsAnyLockerVisible() then
            ScheduleScan()
        end
        if HA.Addon then
            HA.Addon:Debug("Locker overlay integration initialized")
        end
    end

    return bagsHooked and bankHooked
end

local function Initialize()
    if HA.__collisionStandDown then return end
    if HookIntegration() then return end

    if waitFrame then
        return
    end

    waitFrame = CreateFrame("Frame")
    waitFrame:RegisterEvent("ADDON_LOADED")
    waitFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
    waitFrame:SetScript("OnEvent", function(self)
        if HookIntegration() then
            self:UnregisterAllEvents()
            waitFrame = nil
        end
    end)
end

C_Timer.After(0, Initialize)
