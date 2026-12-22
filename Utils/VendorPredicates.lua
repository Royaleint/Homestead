--[[
    Homestead - VendorPredicates
    Pure, UI-free vendor coordinate, build-visibility, and faction predicates.

    Loaded before Data/ modules so VendorData and SourceManager do not depend
    upward on the UI layer. UI filter consumers re-export these functions for
    backwards compatibility.
]]

local _, HA = ...

local VendorPredicates = {}
HA.VendorPredicates = VendorPredicates

-------------------------------------------------------------------------------
-- Coordinate Predicates
-------------------------------------------------------------------------------

-- Check if coordinates are placeholder values (0.5, 0.5 indicates unverified location)
function VendorPredicates.AreValidCoordinates(x, y)
    if not x or not y then
        return false
    end
    -- Skip placeholder coordinates (exactly 0.5, 0.5)
    if x == 0.5 and y == 0.5 then
        return false
    end
    -- Also skip coordinates of exactly 0.50 (string comparison edge case)
    if x == 0.50 and y == 0.50 then
        return false
    end
    return true
end

-- Helper to extract coordinates from vendor data (handles both old and new formats)
-- Old format: vendor.coords = {x = 0.5, y = 0.5}
-- New format: vendor.x = 0.5, vendor.y = 0.5
function VendorPredicates.GetVendorXY(vendor)
    if not vendor then return nil, nil end
    -- New format: x, y directly on vendor
    if vendor.x and vendor.y then
        return vendor.x, vendor.y
    end
    -- Old format: coords table
    if vendor.coords then
        return vendor.coords.x, vendor.coords.y
    end
    return nil, nil
end

-- Check if a vendor has valid coordinates (static data only - legacy function)
function VendorPredicates.HasValidCoordinates(vendor)
    local x, y = VendorPredicates.GetVendorXY(vendor)
    if not x or not y then
        return false
    end
    return VendorPredicates.AreValidCoordinates(x, y)
end

-------------------------------------------------------------------------------
-- Build Visibility Predicates
-------------------------------------------------------------------------------

-- the client build that ships the vendors currently flagged
-- `unreleased`. This serves ONE batch at a time — it is a floor, not a match,
-- so raising it for a later patch would stop revealing today's rows rather than
-- adding to them. A second batch targeting a different build needs the per-row
-- target field, not a bump here. When 12.1 ships, clear the data flags.
local UNRELEASED_CONTENT_INTERFACE = 120100  -- 12.1

-- The build cannot change mid-session, so read it once.
local CLIENT_INTERFACE = select(4, GetBuildInfo())

-- Whether to show vendors flagged `unreleased` in this session. Both conditions
-- fail closed, so the rows appear only on a dev build of a client that actually
-- has the content.
--
-- Note on Foundry: F.IS_DEV_BUILD does NOT work here. The generated DevBuild TOC
-- sets a real `## Version: dev`, and Foundry's test is for a nil or unsubstituted
-- version token, so it reads a DevBuild as a release. HA.__isDevBuild comes from
-- the generated DevBuildGuard.lua, which exists only in a dev checkout.
--
-- The flag is nil in a packaged release at load. It is not tamper-proof —
-- `_G.Homestead` is public, so anything in-process can set it — but the build
-- gate keeps the reveal inert until the content has shipped anyway.
function VendorPredicates.ShouldRevealUnreleasedVendors()
    if not HA.__isDevBuild then return false end
    return type(CLIENT_INTERFACE) == "number"
        and CLIENT_INTERFACE >= UNRELEASED_CONTENT_INTERFACE
end

-- True when the vendor is retired, or not out yet and not being revealed this
-- session. Shared by the pin filter and by every list that names vendors (search,
-- item sources, closest-vendor picks), so a hidden vendor shows up nowhere.
function VendorPredicates.IsHiddenOnThisBuild(vendor)
    if not vendor then return false end
    if vendor.removed then return true end
    if vendor.unreleased and not VendorPredicates.ShouldRevealUnreleasedVendors() then
        return true
    end
    return false
end

-------------------------------------------------------------------------------
-- Faction Predicates
-------------------------------------------------------------------------------

-- The faction a vendor serves at a position on mapID: its own faction, or for a
-- Neutral vendor the faction of the zone it stands in. other asks for the vendor's other position, where a vendor
-- with an altFaction serves that faction. nil serves everyone.
local function PositionFaction(vendor, mapID, other)
    local f = vendor.faction
    if other and vendor.altFaction then f = vendor.altFaction end
    if f and f ~= "Neutral" then return f end
    if mapID then
        return HA.Constants.ZoneToFactionMap[mapID]
    end
end

VendorPredicates.PositionFaction = PositionFaction

-- Resolve effective faction for a vendor: explicit field first, then zone map fallback.
local function GetEffectiveFaction(vendor)
    return PositionFaction(vendor, vendor.mapID)
end

VendorPredicates.GetEffectiveFaction = GetEffectiveFaction

-- Check if vendor is accessible to player's faction
function VendorPredicates.CanAccessVendor(vendor)
    local faction = GetEffectiveFaction(vendor)
    if not faction then return true end
    local playerFaction = UnitFactionGroup("player")
    return faction == playerFaction
end

-- Check if vendor is opposite faction (not neutral, not player's faction)
function VendorPredicates.IsOppositeFaction(vendor)
    local faction = GetEffectiveFaction(vendor)
    if not faction then return false end
    local playerFaction = UnitFactionGroup("player")
    return faction ~= playerFaction
end

-- CanAccessVendor and IsOppositeFaction judge the one position a map pin stands
-- for. This judges the vendor as a whole: whether this character can use it at
-- any of its positions, its own and VendorData:GetOtherPosition's. When it
-- can't, it also returns the faction each position serves (the second only
-- when it differs from the first). For a vendor with one position the verdict
-- is CanAccessVendor's.
function VendorPredicates.CanUseVendor(vendor)
    local playerFaction = UnitFactionGroup("player")
    local faction = PositionFaction(vendor, vendor.mapID)
    if not faction or faction == playerFaction then return true end
    local otherMapID = HA.VendorData:GetOtherPosition(vendor)
    if not otherMapID then return false, faction end
    local other = PositionFaction(vendor, otherMapID, true)
    if not other or other == playerFaction then return true end
    return false, faction, other ~= faction and other or nil
end

-- Whether this character can use the vendor at its own position, or at its other position when other is true.
function VendorPredicates.CanUseVendorPosition(vendor, other)
    local mapID = vendor.mapID
    if other then mapID = HA.VendorData:GetOtherPosition(vendor) end
    local faction = PositionFaction(vendor, mapID, other)
    return not faction or faction == UnitFactionGroup("player")
end
