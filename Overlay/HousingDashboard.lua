--[[
    Homestead - Housing Dashboard Overlay
    Adds milestone XP progress and vendor ownership to the Endeavors tab
    of Blizzard's Housing Dashboard UI.
]]

local _, HA = ...

local initiativesFrame = nil

-------------------------------------------------------------------------------
-- Frame Discovery
-------------------------------------------------------------------------------

local function GetInitiativesFrame()
    -- Re-probe if cached frame is no longer valid
    if initiativesFrame and not initiativesFrame:GetParent() then
        initiativesFrame = nil
    end
    if initiativesFrame then return initiativesFrame end
    local dashboard = _G.HousingDashboardFrame
    if not dashboard then return nil end
    local houseInfo = dashboard.HouseInfoContent
    if not houseInfo then return nil end
    local content = houseInfo.ContentFrame
    if not content then return nil end
    initiativesFrame = content.InitiativesFrame
    return initiativesFrame
end

-------------------------------------------------------------------------------
-- FontString Creation
-------------------------------------------------------------------------------

local function CreateBarMilestoneText(progressBar)
    -- Combined milestone text centered on the progress bar
    local fs = progressBar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetPoint("CENTER", progressBar, "CENTER", 0, 0)
    fs:SetJustifyH("CENTER")
    -- Subtle embossed style matching Blizzard's "Endeavor Progress" bar text
    fs:SetTextColor(1, 1, 1)
    fs:SetShadowColor(0, 0, 0, 0.8)
    fs:SetShadowOffset(1, -1)
    return fs
end

local function CreateOwnershipText(parent)
    -- Vendor ownership line below the "Earn bonus..." text
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    local anchor = parent.NeighborhoodGroupText or parent.ProgressBar
    fs:SetPoint("TOP", anchor, "BOTTOM", 0, -4)
    fs:SetJustifyH("CENTER")
    fs:SetTextColor(0.8, 0.8, 0.8)
    return fs
end

-------------------------------------------------------------------------------
-- Update Logic
-------------------------------------------------------------------------------

local barMilestoneText = nil
local ownershipText = nil

local function HideOverlayTexts()
    if barMilestoneText then barMilestoneText:Hide() end
    if ownershipText then ownershipText:Hide() end
end

local function UpdateMilestoneDisplayImpl()
    if not HA.Addon or not HA.Addon.db then return end
    if not HA.Addon.db.profile.endeavors or not HA.Addon.db.profile.endeavors.showMilestoneXP then
        HideOverlayTexts()
        return
    end

    local frame = GetInitiativesFrame()
    if not frame or not frame.InitiativeSetFrame then return end
    if not frame.InitiativeSetFrame:IsShown() then return end

    local progress = HA.EndeavorsData and HA.EndeavorsData:GetMilestoneProgress()
    if not progress then
        HideOverlayTexts()
        return
    end

    local setFrame = frame.InitiativeSetFrame

    -- Create FontStrings on first use
    if not barMilestoneText and setFrame.ProgressBar and setFrame.ProgressBar.TextContainer then
        barMilestoneText = CreateBarMilestoneText(setFrame.ProgressBar)
    end
    if not ownershipText then
        ownershipText = CreateOwnershipText(setFrame)
    end

    -- Bar overlay: combined milestone text
    if barMilestoneText then
        if progress.allMilestonesComplete then
            barMilestoneText:SetText("All Milestones Complete!")
        else
            barMilestoneText:SetFormattedText("Next Milestone: %.0f / %d (%d needed)",
                progress.currentProgress,
                progress.nextMilestoneAmount,
                progress.remaining
            )
        end
        barMilestoneText:Show()
    end

    -- Vendor ownership line
    local activeTheme = HA.EndeavorsData and HA.EndeavorsData:GetActiveTheme()
    local themeData = activeTheme and HA.EndeavorsData.Endeavors[activeTheme]
    local vendorNPC = themeData and themeData.vendorNPC
    local vendor = vendorNPC and HA.EndeavorsData.Vendors[vendorNPC]
    if vendor and HA.VendorData and HA.VendorData.GetItemsForVendor then
        local vendorItems = HA.VendorData:GetItemsForVendor(vendor)
        -- This line derives its own counts rather than reading
        -- BadgeCalculation, so it needs its own exclusion guard. Items whose
        -- ownership the game does not report (CatalogStore:IsOwnershipUnreported)
        -- would otherwise sit in the denominator as unowned.
        -- total is counted rather than taken from #vendorItems for that
        -- reason; with nothing excluded the two are the same number.
        local total = 0
        local owned = 0
        local CS = HA.CatalogStore
        for _, item in ipairs(vendorItems) do
            local itemID = HA.VendorData:GetItemID(item)
            local isOwned, ownershipExcluded = false, false
            if itemID and HA.SourceManager and HA.SourceManager.GetItemPresentation then
                local presentation = HA.SourceManager:GetItemPresentation(itemID, {
                    context = "housingDashboard",
                    readOnlyOwnership = true,
                })
                isOwned = presentation and presentation.isOwned == true
                ownershipExcluded = presentation and presentation.isOwnershipExcluded == true
            elseif itemID and CS then
                isOwned = CS:IsOwnedFresh(itemID, true) == true
                ownershipExcluded = CS:IsOwnershipUnreported(itemID, isOwned)
            end
            if not ownershipExcluded then
                total = total + 1
                if isOwned then owned = owned + 1 end
            end
        end
        ownershipText:SetFormattedText("%s: Collected %d/%d", vendor.name, owned, total)
        ownershipText:Show()
    else
        if ownershipText then ownershipText:Hide() end
    end
end

-- the whole dashboard overlay update pass -- every caller
-- below routes through here. Workload is the literal "update"; the active theme
-- is only resolved deep inside the body, so naming it here would mean an extra
-- lookup added purely to feed this call. The body goes in by reference rather
-- than through a closure, so an update allocates nothing.
local function UpdateMilestoneDisplay()
    return HA.PerformanceTrace:Measure("dashboard_overlay_update", "update", UpdateMilestoneDisplayImpl)
end

-------------------------------------------------------------------------------
-- Hook Registration (deferred to Blizzard_HousingDashboard load)
-------------------------------------------------------------------------------

-- WoW engine event listener for real-time progress updates. Repaint on the
-- next frame so the data module has consumed this event first; a burst of
-- updates shares one repaint.
local repaintPending = false

local function RepaintNextFrame()
    repaintPending = false
    UpdateMilestoneDisplay()
end

local function OnHousingDashboardLoaded()
    local frame = GetInitiativesFrame()
    if frame and frame.InitiativeSetFrame then
        -- Script hook, not a method hook: secure hooks in a frame's own Show
        -- slot have raised errors inside Blizzard's refresh.
        frame.InitiativeSetFrame:HookScript("OnShow", UpdateMilestoneDisplay)
    end

    if HA.Events then
        HA.Events:RegisterCallback("ACTIVE_ENDEAVOR_CHANGED", UpdateMilestoneDisplay)
    end
end

if not HA.__collisionStandDown then
    local progressFrame = CreateFrame("Frame")
    progressFrame:RegisterEvent("NEIGHBORHOOD_INITIATIVE_UPDATED")
    progressFrame:SetScript("OnEvent", function()
        if repaintPending then return end
        repaintPending = true
        C_Timer.After(0, RepaintNextFrame)
    end)

    -- Deferred registration — Blizzard_HousingDashboard is demand-loaded
    if C_AddOns.IsAddOnLoaded("Blizzard_HousingDashboard") then
        OnHousingDashboardLoaded()
    else
        local eventUtil = _G and _G.EventUtil
        if eventUtil and eventUtil.ContinueOnAddOnLoaded then
            eventUtil.ContinueOnAddOnLoaded("Blizzard_HousingDashboard", OnHousingDashboardLoaded)
        end
    end
end
