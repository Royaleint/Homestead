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
local VAULT_POLL_INTERVAL = 0.2

-- Weak-keyed tables so Homestead tracks Locker frames without mutating them
-- or keeping pooled/collected frames alive.
local hookedRoots = setmetatable({}, { __mode = "k" })
local hookedButtons = setmetatable({}, { __mode = "k" })
local hookedScrollFrames = setmetatable({}, { __mode = "k" })
local hookedTabButtons = setmetatable({}, { __mode = "k" })
local trackedButtons = setmetatable({}, { __mode = "k" })
local buttonRootKind = setmetatable({}, { __mode = "k" })
local lastButtonLink = setmetatable({}, { __mode = "k" })
local seenFrames = setmetatable({}, { __mode = "k" })
local vaultWatchers = setmetatable({}, { __mode = "k" })

-- Reused scratch table (all fields overwritten synchronously per call).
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
    if not button or IsForbiddenFrame(button) then
        return
    end
    lastButtonLink[button] = nil
    if not Overlay or not Overlay.GetOverlay or not Overlay.ClearHomestoneTextures then
        return
    end
    local overlay = Overlay:GetOverlay(button)
    if overlay then
        Overlay:ClearHomestoneTextures(overlay)
    end
end

local function SyncOverlayFrameLevel(button, overlay)
    if not button or not overlay then return end
    if type(button.GetFrameLevel) ~= "function"
            or type(overlay.GetFrameLevel) ~= "function"
            or type(overlay.SetFrameLevel) ~= "function" then
        return
    end
    local targetLevel = (button:GetFrameLevel() or 0) + (OVERLAY_CONFIG.LEVEL_OFFSET or 10)
    if overlay:GetFrameLevel() ~= targetLevel then
        overlay:SetFrameLevel(targetLevel)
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

    lastButtonLink[button] = itemLink

    local itemID = C_Item and C_Item.GetItemInfoInstant and C_Item.GetItemInfoInstant(itemLink)
    if not itemID or not CatalogStore:IsDecorItem(itemLink) then
        local existing = Overlay and Overlay.GetOverlay and Overlay:GetOverlay(button)
        if existing and Overlay.ClearHomestoneTextures then
            Overlay:ClearHomestoneTextures(existing)
        end
        return
    end

    local status = SourceManager:GetInventoryItemStatus(itemID)
    if not status then
        local existing = Overlay and Overlay.GetOverlay and Overlay:GetOverlay(button)
        if existing and Overlay.ClearHomestoneTextures then
            Overlay:ClearHomestoneTextures(existing)
        end
        return
    end

    -- Lazily create the Homestead-owned child overlay only when a decor marker
    -- is actually shown. Pass no updateFunc so Overlay:RefreshAll does not
    -- duplicate RefreshLockerOverlays or run visibility checks while closed.
    local overlay = Overlay and Overlay.GetOverlay and Overlay:GetOverlay(button)
    if not overlay and Overlay and Overlay.CreateOverlay then
        overlay = Overlay:CreateOverlay(button)
    end
    if not overlay then
        return
    end

    SyncOverlayFrameLevel(button, overlay)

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

local ScanNode  -- forward declaration

local function ScanChildren(rootKind, depth, ...)
    local childCount = select("#", ...)
    for i = 1, childCount do
        local child = select(i, ...)
        if child and not IsForbiddenFrame(child) then
            if IsLockerItemButton(child) then
                HookItemButton(child, rootKind)
            else
                ScanNode(child, rootKind, depth)
            end
        end
    end
end

ScanNode = function(node, rootKind, depth)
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

    if type(node.GetChildren) == "function" then
        ScanChildren(rootKind, depth + 1, node:GetChildren())
    end
end

local function HookTabButtons(rootKind, ...)
    if rootKind ~= "bank" then return end
    local count = select("#", ...)
    for i = 1, count do
        local child = select(i, ...)
        if child and not IsForbiddenFrame(child) then
            if not hookedTabButtons[child]
                    and type(child.HasScript) == "function"
                    and child:HasScript("OnClick")
                    and type(child.HookScript) == "function" then
                hookedTabButtons[child] = true
                child:HookScript("OnClick", function()
                    ScheduleScan()
                end)
            end
        end
    end
end

local function ScanLockerRoot(rootFrame, rootKind)
    if not IsRootShown(rootFrame) then
        return
    end
    if rootKind == "bank" and rootFrame.tabSystem and not IsForbiddenFrame(rootFrame.tabSystem)
            and type(rootFrame.tabSystem.GetChildren) == "function" then
        HookTabButtons(rootKind, rootFrame.tabSystem:GetChildren())
    end
    wipe(seenFrames)
    ScanNode(rootFrame, rootKind, 0)
    wipe(seenFrames)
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

-- Locker's VaultView reuses visible cells in place when switching tabs or
-- cached characters without hiding/showing them or firing bag events. This
-- Homestead-owned child runs OnUpdate only while its parent Locker window is
-- shown (zero CPU when closed) and repaints only cells whose hyperlink changed.
local function EnsureVaultWatcher(rootFrame, rootKind)
    if vaultWatchers[rootFrame] then return end
    local watcher = CreateFrame("Frame", nil, rootFrame)
    if not watcher then return end
    vaultWatchers[rootFrame] = watcher
    local elapsedAcc = 0
    watcher:SetScript("OnUpdate", function(_, elapsed)
        elapsedAcc = elapsedAcc + (elapsed or 0)
        if elapsedAcc < VAULT_POLL_INTERVAL then return end
        elapsedAcc = 0
        if not IsRootShown(rootFrame) then return end
        for button in pairs(trackedButtons) do
            if buttonRootKind[button] == rootKind
                    and not IsForbiddenFrame(button)
                    and not IsLiveContainerButton(button) then
                if type(button.IsVisible) ~= "function" or button:IsVisible() then
                    local link = type(button.hyperlink) == "string" and button.hyperlink or nil
                    if link ~= lastButtonLink[button] then
                        UpdateLockerButton(button)
                    end
                end
            end
        end
    end)
end

local function RefreshLockerOverlays()
    if not isHooked or not IsAnyLockerVisible() then
        return
    end
    HA.PerformanceTrace:Measure("external_bag_refresh", "locker", ScanVisibleLockerFrames)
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

local function HookLockerRoot(rootFrame, rootKind)
    if not rootFrame or IsForbiddenFrame(rootFrame) then
        return false, false
    end
    local newlyHooked = false
    if not hookedRoots[rootFrame] then
        hookedRoots[rootFrame] = true
        newlyHooked = true
        if type(rootFrame.HookScript) == "function" then
            rootFrame:HookScript("OnShow", function()
                ScheduleScan()
            end)
        end
        EnsureVaultWatcher(rootFrame, rootKind)
    end
    return true, newlyHooked
end

local function HookIntegration()
    local hasBags, newBags = HookLockerRoot(_G.LockerFrame, "bags")
    local hasBank, newBank = HookLockerRoot(_G.LockerBankFrame, "bank")

    if (hasBags or hasBank) and not isHooked then
        if Events and Events.RegisterCallback then
            Events:RegisterCallback("bags", OnBagUpdate)
        end
        if Overlay and Overlay.RegisterExternalRefresher then
            Overlay:RegisterExternalRefresher("locker", RefreshLockerOverlays)
        end
        isHooked = true
        if HA.Addon then
            HA.Addon:Debug("Locker overlay integration initialized")
        end
    end

    if (newBags and IsRootShown(_G.LockerFrame)) or (newBank and IsRootShown(_G.LockerBankFrame)) then
        ScheduleScan()
    end

    return hasBags and hasBank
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
