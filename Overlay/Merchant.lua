--[[
    Homestead - Merchant Overlays
    Overlays for vendor/merchant frames
]]

local _, HA = ...

local Overlay = HA.Overlay
local Events = HA.Events
local CatalogStore = HA.CatalogStore
local SourceManager = HA.SourceManager

-- Upvalued Lua stdlib
local pairs = pairs

-- Local state
local isHooked = false
local merchantButtons = {}
local overlayUpdatePending = false
local UpdateAllMerchantOverlays  -- forward declaration (used in HookMerchantFrame before definition)

-- Debounced scheduler — ensures only one pending timer at a time.
-- the guard must be an explicit boolean set BEFORE scheduling —
-- C_Timer.After returns nothing, so the old `pendingOverlayTimer =
-- C_Timer.After(...)` left the guard permanently nil and every call
-- scheduled its own timer; coalescing never actually engaged.
local function ScheduleOverlayUpdate()
    if overlayUpdatePending then return end
    overlayUpdatePending = true
    C_Timer.After(0.1, function()
        overlayUpdatePending = false
        UpdateAllMerchantOverlays()
    end)
end

-------------------------------------------------------------------------------
-- Merchant Item Update Function
-------------------------------------------------------------------------------

-- Paint (or clear) the marker on a merchant item button for the vendor's
-- real merchant index. A nil index means an empty slot and clears the marker.
-- Shared by Blizzard's MerchantItem buttons and third-party vendor frames.
local function UpdateMerchantButton(button, index)
    if not button then return end

    local overlay = button.HousingAddonOverlay
    if not index then
        if overlay then
            Overlay:ClearIcon(overlay)
        end
        return
    end

    if not overlay then
        overlay = Overlay:AddToFrame(button)
    end

    if not overlay then return end

    if not HA.Addon or not HA.Addon.db or not HA.Addon.db.profile then
        Overlay:ClearIcon(overlay)
        return
    end

    local settings = HA.Addon.db.profile.overlay
    if not settings or not settings.enabled or not settings.showOnMerchant then
        Overlay:ClearIcon(overlay)
        return
    end

    -- Get item link from merchant
    local itemLink = GetMerchantItemLink(index)
    if not itemLink then
        Overlay:ClearIcon(overlay)
        return
    end

    local itemID = C_Item.GetItemInfoInstant(itemLink)
    if not itemID or not CatalogStore or not SourceManager or not CatalogStore:IsDecorItem(itemLink) then
        Overlay:ClearIcon(overlay)
        return
    end

    local status = SourceManager:GetMerchantItemStatus(itemID)
    if status then
        Overlay:SetHomestoneState(overlay, status)
        if overlay.icon then
            overlay.icon:Hide()
            overlay.icon:SetTexture(nil)
        end
    else
        Overlay:ClearIcon(overlay)
    end
end

-- Real merchant index for the slot at position `slot` on the current page.
-- Fails closed: Buyback reuses these buttons, so anything but the Merchant tab
-- (or a missing or closed frame) gives nil and the caller clears the marker.
local function GetMerchantIndexForSlot(slot, itemsPerPage)
    if not MerchantFrame or not MerchantFrame:IsShown() or MerchantFrame.selectedTab ~= 1 then return nil end
    local page = MerchantFrame.page
    if page then
        return slot + ((page - 1) * itemsPerPage)
    end
    return slot
end

-- Let other vendor frames paint through the same decor/status logic.
Overlay.Merchant = {
    UpdateButton = UpdateMerchantButton,
}

-------------------------------------------------------------------------------
-- Merchant Frame Hooking
-------------------------------------------------------------------------------

local function HookMerchantFrame()
    if isHooked then return end

    -- Get merchant items per page (typically 10)
    local itemsPerPage = MERCHANT_ITEMS_PER_PAGE or 10

    for i = 1, itemsPerPage do
        local buttonName = "MerchantItem" .. i .. "ItemButton"
        local button = _G[buttonName]

        if button and not button.HousingAddonHooked then
            merchantButtons[i] = button

            -- No update function on the overlay: this module repaints its own
            -- buttons (merchant events, page and tab hooks, and the gated
            -- OWNERSHIP_UPDATED subscription below), so the shared ownership
            -- repaint has nothing to add here. The full repaint a settings
            -- change asks for reaches them through the refresher registered
            -- in Initialize.
            Overlay:AddToFrame(button)
            UpdateMerchantButton(button, GetMerchantIndexForSlot(i, itemsPerPage))

            button.HousingAddonHooked = true -- luacheck: ignore 122
        end
    end

    -- Hook page navigation buttons
    local nextButton = MerchantNextPageButton
    if nextButton and not nextButton.HousingAddonPageHooked then
        nextButton:HookScript("OnClick", function()
            ScheduleOverlayUpdate()
        end)
        nextButton.HousingAddonPageHooked = true -- luacheck: ignore 122
    end

    local prevButton = MerchantPrevPageButton
    if prevButton and not prevButton.HousingAddonPageHooked then
        prevButton:HookScript("OnClick", function()
            ScheduleOverlayUpdate()
        end)
        prevButton.HousingAddonPageHooked = true -- luacheck: ignore 122
    end

    -- Hook tab switching
    local tab1 = MerchantFrameTab1
    if tab1 and not tab1.HousingAddonTabHooked then
        tab1:HookScript("OnClick", function()
            UpdateAllMerchantOverlays()
        end)
        tab1.HousingAddonTabHooked = true -- luacheck: ignore 122
    end

    local tab2 = MerchantFrameTab2
    if tab2 and not tab2.HousingAddonTabHooked then
        tab2:HookScript("OnClick", function()
            UpdateAllMerchantOverlays()
        end)
        tab2.HousingAddonTabHooked = true -- luacheck: ignore 122
    end

    -- Hook mouse wheel scrolling
    local merchantFrame = MerchantFrame
    if merchantFrame and not merchantFrame.HousingAddonScrollHooked then
        merchantFrame:HookScript("OnMouseWheel", function()
            ScheduleOverlayUpdate()
        end)
        merchantFrame.HousingAddonScrollHooked = true -- luacheck: ignore 122
    end

    isHooked = true
    HA.Addon:Debug("Merchant frame hooked")
end

-------------------------------------------------------------------------------
-- Update Functions
-------------------------------------------------------------------------------

UpdateAllMerchantOverlays = function()
    local itemsPerPage = MERCHANT_ITEMS_PER_PAGE or 10

    for i = 1, itemsPerPage do
        local button = merchantButtons[i]
        if button then
            UpdateMerchantButton(button, GetMerchantIndexForSlot(i, itemsPerPage))
        end
    end
end

-------------------------------------------------------------------------------
-- Event Handlers
-------------------------------------------------------------------------------

local function OnMerchantShow()
    HookMerchantFrame()
    C_Timer.After(0.1, UpdateAllMerchantOverlays)
end

local function OnMerchantClosed()
    -- Clean up overlays
    for _, button in pairs(merchantButtons) do
        if button and button.HousingAddonOverlay then
            Overlay:ClearIcon(button.HousingAddonOverlay)
        end
    end
end

local function OnMerchantUpdate()
    -- Route through the same 0.1s debounce page and scroll clicks
    -- use. MERCHANT_UPDATE can fire in bursts (e.g. repeated stack-count
    -- updates); calling UpdateAllMerchantOverlays() directly bypassed that
    -- coalescing entirely.
    ScheduleOverlayUpdate()
end

-------------------------------------------------------------------------------
-- Initialization
-------------------------------------------------------------------------------

local function Initialize()
    if HA.__collisionStandDown then return end
    -- Register callbacks
    Events:RegisterCallback("OWNERSHIP_UPDATED", function()
        if MerchantFrame and MerchantFrame:IsShown() then
            ScheduleOverlayUpdate()
        end
    end)

    -- A full repaint (an overlay setting switched on or off) repaints the
    -- merchant buttons at once. Scoped "full": the ownership pass is covered
    -- by the subscription above, and an icon size or anchor change restyles
    -- every overlay, these included, in Overlay:UpdateConfig itself.
    Overlay:RegisterExternalRefresher("merchantButtons", UpdateAllMerchantOverlays, "full")

    -- Register for merchant events
    local frame = CreateFrame("Frame")
    frame:RegisterEvent("MERCHANT_SHOW")
    frame:RegisterEvent("MERCHANT_CLOSED")
    frame:RegisterEvent("MERCHANT_UPDATE")
    frame:SetScript("OnEvent", function(_, event)
        if event == "MERCHANT_SHOW" then
            OnMerchantShow()
        elseif event == "MERCHANT_CLOSED" then
            OnMerchantClosed()
        elseif event == "MERCHANT_UPDATE" then
            OnMerchantUpdate()
        end
    end)

    HA.Addon:Debug("Merchant overlay module initialized")
end

-- Initialize when addon loads
if HA.Addon then
    C_Timer.After(0, Initialize)
else
    local initFrame = CreateFrame("Frame")
    initFrame:RegisterEvent("PLAYER_LOGIN")
    initFrame:SetScript("OnEvent", Initialize)
end
