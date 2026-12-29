--[[
    Homestead - MinimapPinCollect
    Minimap vendor pin collection — gathers nearby vendors into pending pins
    and hands them to the minimap overlay for placement.

    Extracted from VendorMapPins.lua to reduce file size.
    Cross-zone reach, pin caps, and warmup throttling are resolved here;
    faction/collection filtering comes from VendorFilter, coordinates from
    VendorFilter and MapPinProvider.

    External callers should use the VendorMapPins delegation wrapper
    (RefreshMinimapPins) — HA.VendorMapPins is the frozen public surface;
    this module is an implementation detail behind it.
]]

local _, HA = ...

local MinimapPinCollect = {}
HA.MinimapPinCollect = MinimapPinCollect

-- MapPinProvider / VendorFilter / minimap overlay references (loaded before
-- this file per TOC order)
local Constants = HA.Constants
local MPP = HA.MapPinProvider
local VF = HA.VendorFilter
local MinimapOverlay = HA.HomesteadMinimapOverlay
local GetContinentForZone = MPP.GetContinentForZone

-- Pin caps reduce work in dense hubs while preserving nearby visibility.
local MINIMAP_PIN_CAPS = {
    off = 80,
    auto = 60,
    on = 120,
}

local MINIMAP_WARMUP_PIN_CAP = 28

local function GetMinimapCrossZoneMode()
    local profile = HA.Addon and HA.Addon.db and HA.Addon.db.profile
    local tracer = profile and profile.vendorTracer
    local mode = tracer and tracer.minimapCrossZoneMode
    if mode == "off" or mode == "on" or mode == "auto" then
        return mode
    end
    return "auto"
end

local function GetMinimapPinCap(mode)
    return MINIMAP_PIN_CAPS[mode] or MINIMAP_PIN_CAPS.auto
end

local function ShouldIncludeSiblingZones(playerMapID, mode)
    if mode == "off" then
        return false
    end
    if mode == "on" then
        return true
    end
    if IsIndoors() then
        return false
    end
    if not HA.VendorData then
        return false
    end

    -- Auto mode disables cross-zone pins in dense maps to avoid hitching.
    local vendorsInZone = HA.VendorData:GetVendorsInMap(playerMapID)
    local vendorCount = vendorsInZone and #vendorsInZone or 0
    return vendorCount < 16
end

function MinimapPinCollect:RefreshMinimapPins()
    if not HA.VendorMapPins:IsInitialized() then return end
    -- The minimap has always only ever shown vendor pins (no
    -- provider-registry abstraction here, unlike the world map's
    -- CollectSourcePins), so gating on the "vendor" toggle covers it —
    -- "vendor toggle hides minimap vendor pins too, one mental model."
    if not HA.VendorMapPins:IsMinimapPinsEnabled() or not HA.VendorMapPins:IsMapFilterSourceEnabled("vendor") then
        HA.VendorMapPins:ClearMinimapPins()
        return
    end

    -- Hide check runs BEFORE ClearMinimapPins, not after. Every
    -- earlier attempt cleared unconditionally first, so any refresh
    -- trigger landing while already suppressed (indoors, in a player house,
    -- or HybridMinimap active) permanently wiped activePins — and since a
    -- same-mapID building exit never re-triggers a fresh collect, nothing
    -- ever rebuilt them. Leaving pin state untouched here lets
    -- Overlay:RefreshPositions's own per-frame hide check (Hide() without
    -- releasing) do the suppression. This IS the drop site (not
    -- RequestMinimapRefresh, which never drops anything itself) — the
    -- pending flag is set here, so the reconciliation backstop replays this
    -- exact refresh the moment suppression lifts instead of silently
    -- losing it.
    if MinimapOverlay and MinimapOverlay.ShouldHideMinimapPins then
        local shouldHide = MinimapOverlay:ShouldHideMinimapPins()
        if shouldHide then
            HA.VendorMapPins:MarkMinimapRefreshPending()
            return
        end
    end

    -- Clear before collecting: the early returns below must not leave the
    -- previous zone's pins up, and an open pin tooltip must close before its
    -- frame is handed to another vendor.
    HA.VendorMapPins:ClearMinimapPins()

    if not HA.VendorData then return end

    -- Get the player's current zone
    local playerMapID = C_Map.GetBestMapForUnit("player")
    if not playerMapID then return end

    -- Workload is playerMapID, already read/validated above --
    -- no new scan added to feed this call. Minimap-refresh cost was
    -- previously unmeasured; this is its peer
    -- boundary to world_map_refresh/world_map_build for the movement capture.
    HA.PerformanceTrace:Measure("minimap_refresh", playerMapID, function()
        local showElevationArrows = HA.Addon.db.profile.vendorTracer.showElevationArrows ~= false
        local crossZoneMode = GetMinimapCrossZoneMode()
        local pinCap = GetMinimapPinCap(crossZoneMode)
        local includeSiblingZones = ShouldIncludeSiblingZones(playerMapID, crossZoneMode)
        local isWarmupRefresh = HA.VendorMapPins:IsMinimapWarmupActive()
        if isWarmupRefresh then
            includeSiblingZones = false
            if pinCap > MINIMAP_WARMUP_PIN_CAP then
                pinCap = MINIMAP_WARMUP_PIN_CAP
            end
        end

        -- Collect mapIDs to check: current zone + parent zones + sibling zones in same continent
        -- This enables HandyNotes-style "nearby vendor" pins
        local mapsToCheck = {}
        local mapsToCheckSet = {}  -- For deduplication

        -- Always include current map
        mapsToCheck[#mapsToCheck + 1] = playerMapID
        mapsToCheckSet[playerMapID] = true

        -- Add parent map (covers subzone → zone case, e.g., cave → main zone)
        local mapInfo = C_Map.GetMapInfo(playerMapID)
        if mapInfo and mapInfo.parentMapID and mapInfo.parentMapID > 0 then
            if not mapsToCheckSet[mapInfo.parentMapID] then
                mapsToCheck[#mapsToCheck + 1] = mapInfo.parentMapID
                mapsToCheckSet[mapInfo.parentMapID] = true
            end
        end

        -- Always include explicit vertical siblings even when generic cross-zone
        -- discovery is disabled; elevation-pair behavior should not depend on the
        -- broader sibling-zone policy.
        local verticalSiblings = Constants.VerticalSiblings[playerMapID]
        if verticalSiblings then
            for siblingMapID in pairs(verticalSiblings) do
                if not mapsToCheckSet[siblingMapID] then
                    mapsToCheck[#mapsToCheck + 1] = siblingMapID
                    mapsToCheckSet[siblingMapID] = true
                end
            end
        end

        local continentID = GetContinentForZone(playerMapID)
        if includeSiblingZones and not Constants.InstancedNeighborhoodMaps[playerMapID] then
            if continentID and not MPP.minimapExcludedContinents[continentID] then
                local siblingZones = MPP.continentToZones[continentID]
                if siblingZones then
                    for _, zoneMapID in ipairs(siblingZones) do
                        if not mapsToCheckSet[zoneMapID] and not Constants.InstancedNeighborhoodMaps[zoneMapID] then
                            mapsToCheck[#mapsToCheck + 1] = zoneMapID
                            mapsToCheckSet[zoneMapID] = true
                        end
                    end
                end
            end
        end

        local showOpposite = VF.ShouldShowOppositeFaction()
        local addedVendors = {}  -- Prevent duplicate pins for same vendor
        local pendingPins = {}   -- Collected pins for overlay placement
        local addedCount = 0
        local capReached = false

        for _, mapID in ipairs(mapsToCheck) do
            if capReached then break end

            local vendors = HA.VendorData:GetVendorsInMap(mapID)
            if vendors then
                for _, vendor in ipairs(vendors) do
                    if addedCount >= pinCap then
                        capReached = true
                        break
                    end

                    -- Use npcID and position for deduplication (vendor tables may be different objects)
                    local spotKey = vendor.npcID and VF.SpotKey(vendor)
                    if spotKey and not addedVendors[spotKey] then
                        -- Minimap has no source filter; pass nil and let
                        -- the completion check default to "all" internally.
                        local shouldSkipVendor = VF.ShouldHideVendor(vendor)
                            or VF.ShouldHideCompletedVendorPin(vendor, nil)

                        -- Skip static/scanned map mismatches to avoid misplaced minimap pins.
                        -- Bypass for endeavor vendors (scan data may be stale from a previous
                        -- neighborhood rotation), for vendors with a second position (a scan
                        -- on one map must not hide the other), for a scan in the other
                        -- neighborhood hub (it belongs to that hub's NPC ID), and for a
                        -- vendor following a moving event (its scan is a past spot).
                        -- GetBestVendorXY handles the fallback.
                        local tracker = HA.DreamsurgeTracker
                        if not shouldSkipVendor and not (vendor.endeavor or vendor.altMapID)
                                and not vendor.locations
                                and not (tracker and vendor.npcID == tracker.NPC_ID)
                                and HA.Addon and HA.Addon.db
                                and HA.Addon.db.global.scannedVendors then
                            local scannedData = HA.Addon.db.global.scannedVendors[vendor.npcID]
                            if scannedData and scannedData.mapID and not mapsToCheckSet[scannedData.mapID]
                                    and not Constants.IsScanInOtherNeighborhoodHub(vendor.mapID, scannedData.mapID) then
                                shouldSkipVendor = true
                            end
                        end

                        if shouldSkipVendor then
                            addedVendors[spotKey] = true
                        else
                            -- Get best coordinates (scanned preferred over static)
                            local coordX, coordY, vendorMapID, coordSource = VF.GetBestVendorXY(vendor)

                            -- Only show pins for vendors with valid coordinates
                            -- Dornogal and the Ringing Deeps use separate minimap layers.
                            -- Check the resolved location: nearby-zone discovery can also supply it.
                            local onOtherLayer = (playerMapID == 2339 and vendorMapID == 2214)
                                or (playerMapID == 2214 and vendorMapID == 2339)
                            if coordSource and vendorMapID and not onOtherLayer then
                                local canAccess = HA.VendorMapPins:CanAccessVendor(vendor)
                                local isOpposite = HA.VendorMapPins:IsOppositeFaction(vendor)
                                local isPortalOnlyMinimapVendor = vendor.portal and playerMapID ~= vendor.mapID

                                -- Show vendor only when allowed by faction-access rules.
                                if not isPortalOnlyMinimapVendor
                                        and (canAccess or (isOpposite and showOpposite)) then
                                    local elevation = Constants.GetElevationDirection(playerMapID, vendorMapID)
                                    local relationship
                                    if playerMapID == vendorMapID then
                                        relationship = "same_map"
                                    elseif elevation then
                                        relationship = "vertical_sibling"
                                    else
                                        relationship = "parent_child"
                                    end

                                    local worldX, worldY, instanceID = MPP.GetNativeWorldCoordinates(
                                        vendorMapID,
                                        coordX,
                                        coordY
                                    )

                                    if worldX and worldY then
                                        addedVendors[spotKey] = true
                                        addedCount = addedCount + 1
                                        pendingPins[#pendingPins + 1] = {
                                            vendor = vendor,
                                            mapID = vendorMapID,
                                            mapX = coordX,
                                            mapY = coordY,
                                            instanceID = instanceID,
                                            worldX = worldX,
                                            worldY = worldY,
                                            relationship = relationship,
                                            floatOnEdge = elevation and true or false,
                                            elevation = showElevationArrows and elevation or nil,
                                            isOppositeFaction = isOpposite,
                                        }
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end

        -- Display-only offset for pins that would cover each other.
        MPP.AssignOverlapNudge(pendingPins, "mapX", "mapY", "mapID")

        if MinimapOverlay then
            MinimapOverlay:SetPins(pendingPins)
        end

        -- Debug output (verbose, dev only)
        if HA.DevAddon and HA.Addon.db.profile.debug then
            HA.Addon:Debug("RefreshMinimapPins: playerMapID=" .. playerMapID ..
                ", continentID=" .. (continentID or "nil") ..
                ", crossZone=" .. crossZoneMode ..
                ", warmup=" .. (isWarmupRefresh and "yes" or "no") ..
                ", includeSiblings=" .. (includeSiblingZones and "yes" or "no") ..
                ", mapsChecked=" .. #mapsToCheck ..
                ", vendorsAdded=" .. addedCount ..
                ", pinCap=" .. pinCap ..
                ", capReached=" .. (capReached and "yes" or "no"))
        end
    end)
end
