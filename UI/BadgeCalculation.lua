--[[
    Homestead - BadgeCalculation
    Zone/continent badge counts and collection status calculation

    Extracted from VendorMapPins.lua to reduce file size.
    Collection caches and badge counts. Geography tables and coordinate
    projection delegated to MapPinProvider. All data flows through VendorFilter.

    External callers should use VendorMapPins delegation wrappers
    (InvalidateAllCaches, InvalidateBadgeCache, GetVendorCollectionCounts)
    to ensure dedup guards are also reset.
]]

local _, HA = ...

local BadgeCalculation = {}
HA.BadgeCalculation = BadgeCalculation

-- VendorFilter reference (loaded before this file per TOC order)
local VF = HA.VendorFilter
local Constants = HA.Constants
local excludedDecorItems = Constants.ExcludedDecorItems or {}
local MPP = HA.MapPinProvider
local L = HA.L

-------------------------------------------------------------------------------
-- Zone to Parent Map Mapping (delegated to MapPinProvider)
-------------------------------------------------------------------------------
BadgeCalculation.continentToZones = MPP.continentToZones

function BadgeCalculation.GetContinentForZone(zoneMapID)
    return MPP.GetContinentForZone(zoneMapID)
end

-- Resolve vertically-sibling zones to a canonical mapID.
-- The "above" sibling is canonical (e.g., Dalaran 627 absorbs Underbelly 628).
-- Returns input mapID unchanged if it has no siblings or is already canonical.
function BadgeCalculation.GetCanonicalZoneMapID(zoneMapID)
    if not Constants or not Constants.VerticalSiblings then
        return zoneMapID
    end
    local siblings = Constants.VerticalSiblings[zoneMapID]
    if not siblings then
        return zoneMapID
    end
    for siblingMapID, direction in pairs(siblings) do
        if direction == "above" then
            return siblingMapID
        end
    end
    return zoneMapID
end

-- A vendor recorded on a sub-zone or dungeon map is counted under the
-- zone map that sits directly below its continent, so a continent map shows one
-- badge per zone. The returned key always resolves, via GetContinentForZone, to
-- the same continent as the sibling-merged input; any other result (no parent
-- data, a chain that never reaches the continent within the bound, or an
-- ancestor missing from the continent table) returns the merged input.
-- Constants.ContinentBadgeOverrides names the zones that keep their own badge
-- and are looked up before the walk, under the same continent check.
local ZONE_ROLLUP_MAX_DEPTH = 6
BadgeCalculation.ZONE_ROLLUP_MAX_DEPTH = ZONE_ROLLUP_MAX_DEPTH
local zoneRollupCache = {}

function BadgeCalculation.GetBadgeZoneMapID(mapID)
    local cached = zoneRollupCache[mapID]
    if cached then return cached end

    local merged = BadgeCalculation.GetCanonicalZoneMapID(mapID)
    local rolled = merged
    local continent = BadgeCalculation.GetContinentForZone(merged)
    if continent then
        local override = Constants.ContinentBadgeOverrides and Constants.ContinentBadgeOverrides[merged]
        if override then
            rolled = override
        else
            local current = merged
            for _ = 1, ZONE_ROLLUP_MAX_DEPTH do
                local parent = MPP:GetParentMapID(current)
                if not parent then break end
                if parent == continent then
                    rolled = current
                    break
                end
                current = parent
            end
        end
        if BadgeCalculation.GetContinentForZone(rolled) ~= continent then
            rolled = merged
        end
    end

    zoneRollupCache[mapID] = rolled
    return rolled
end

-- Best coordinates plus the zone map this vendor is counted under: the scanned
-- map when present, the badgeMapID override (e.g. a Dalaran portal vendor's
-- accessible map) when set, rolled up per GetBadgeZoneMapID.
function BadgeCalculation.GetVendorBadgeZone(vendor)
    local coords, mapID = VF.GetBestVendorCoordinates(vendor)
    if vendor.badgeMapID then
        mapID = vendor.badgeMapID
    end
    if coords and mapID then
        mapID = BadgeCalculation.GetBadgeZoneMapID(mapID)
    end
    return coords, mapID
end

-------------------------------------------------------------------------------
-- Caches
-------------------------------------------------------------------------------

-- Cached per-vendor stats keyed by "npcID|sourceFilter".
-- hasUncollectedState stores true / false / "unknown".
local vendorStatsCache = {}

-- Cached counted-ware lists keyed like vendorStatsCache, dropped with it.
local countedWaresCache = {}
-- Each counted list's left-out wares, gone when the list is.
local leftOutOf = setmetatable({}, { __mode = "k" })

-- Bumped on every vendorStatsCache wipe/invalidation so the sliced
-- prewarm item loop (below) can detect a mid-vendor invalidation and discard
-- its in-progress accumulator instead of blending pre/post-invalidation item
-- state into one cached result.
local vendorStatsCacheGeneration = 0

-- Cached badge counts (invalidated on ownership/scan/settings changes)
-- Keyed by "continentMapID|sourceFilter" for zone badges, sourceFilter for continent badges.
local cachedZoneBadges = {}
local cachedContinentBadges = {}
-- Keyed by "viewMapID|sourceFilter|dateStamp": child-map badges for a zone view.
local cachedChildMapBadges = {}

-- Forward-declared here (ahead of InvalidateAllCaches below, which
-- calls it) — the real function body is assigned much further down, after
-- StartPrewarmPass exists for it to reference. Lua locals must be declared
-- before any reference to them, even though the call only ever happens
-- after the whole file — and this assignment — has finished loading.
local RequestVendorStatsPrewarm

local function ShouldIncludeVendorInBadgeCounts(vendor)
    if not vendor or not vendor.endeavor then
        return true
    end

    if HA.EndeavorsData and HA.EndeavorsData.IsVendorActive then
        return HA.EndeavorsData:IsVendorActive(vendor)
    end

    return true
end

-- Normalize source filter token used in cache keys and filtering checks.
local function NormalizeSourceFilter(sourceFilter)
    local SM = HA.SourceManager
    if SM and SM.NormalizeSourceFilter then
        return SM:NormalizeSourceFilter(sourceFilter)
    end

    if type(sourceFilter) ~= "string" or sourceFilter == "" then
        return "all"
    end

    local lower = sourceFilter:lower()
    if lower == "all" then
        return "all"
    end

    return lower
end

-- Availability (promotion expiry) is day-stamped at the
-- SourceManager layer, but these caches are otherwise only invalidated by
-- ownership/scan/settings EVENTS — a vendor's stats computed before midnight
-- would keep reading the stale unobtainable classification until an
-- unrelated event fired. Folding the server date into every availability-
-- derived cache key here makes them expire naturally at server midnight,
-- no timers required. Falls back to a stable placeholder if the API is
-- unavailable so caching still works (just without the day-of-month split).
local function GetAvailabilityDateStamp()
    local SM = HA.SourceManager
    if SM and SM.GetServerDateStamp then
        return SM:GetServerDateStamp() or "unknown"
    end
    return "unknown"
end

local function BuildVendorFilterCacheKey(vendor, sourceFilter)
    return tostring(vendor.npcID) .. "|" .. NormalizeSourceFilter(sourceFilter) .. "|" .. GetAvailabilityDateStamp()
end

local function ItemMatchesSourceFilter(itemID, sourceFilter)
    local normalizedFilter = NormalizeSourceFilter(sourceFilter)
    if normalizedFilter == "all" then
        return true
    end

    local SM = HA.SourceManager
    if SM and SM.ItemMatchesSourceFilter then
        -- Vendor-scoped context: all vendor inventory items are vendor-eligible.
        return SM:ItemMatchesSourceFilter(itemID, normalizedFilter, true)
    end

    return false
end

-------------------------------------------------------------------------------
-- Collection Status
-------------------------------------------------------------------------------

local EMPTY_ITEM_IDS = {}

local UNKNOWN_VENDOR_STATS = {
    hasUncollectedState = "unknown",
    collected = 0,
    purchasable = 0,
    locked = 0,
    unverified = 0,
    unobtainable = 0,
    excluded = 0,
    blockers = nil,
    total = 0,
    vendorOnly = 0,
}

-- Does the game report this item's ownership at all? Housing items outside
-- the Decor subclass (unless a mapped Room plan) and unowned items the last
-- trusted catalog scan found no entry for read as a hard false that says
-- nothing about the player (CatalogStore:IsOwnershipUnreported). Mirrors the
-- isOwned resolution below, including the cache-only no-presentation fallback.
local function IsOwnershipExcluded(itemID, presentation)
    if presentation then
        return presentation.isOwnershipExcluded == true
    end
    if HA.CatalogStore and HA.CatalogStore.IsOwnershipUnreported then
        return HA.CatalogStore:IsOwnershipUnreported(itemID) == true
    end
    return false
end

-- True when the item has no source types other than vendor-like
-- (vendor/event/shop/talebound). Approximation of "this vendor-NPC is the only path."
-- Moved here from VendorMapPins.lua so BuildVendorStats' item
-- loop can produce the "Vendor-only" count from the same population as
-- collected/total/locked, instead of a second differently-filtered pass over
-- the tooltip's hand-rolled item list. Optional `sources` lets a caller that
-- already has GetAllSources' result (e.g. AccumulateVendorItem's
-- presentation.allSources) pass them in and skip the second lookup;
-- GetAllSources is memoized regardless. src.type runs
-- through NormalizeSourceType, matching every other source.type consumer.
local function IsItemVendorOnly(itemID, sources)
    local SM = HA.SourceManager
    if not itemID or not SM then return false end
    if not sources and SM.GetAllSources then
        sources = SM:GetAllSources(itemID)
    end
    if not sources or #sources == 0 then return true end
    for _, src in ipairs(sources) do
        local normalizedType = SM.NormalizeSourceType and SM:NormalizeSourceType(src.type) or src.type
        if normalizedType ~= "vendor" and normalizedType ~= "event" and normalizedType ~= "shop"
                and normalizedType ~= "talebound" then
            return false
        end
    end
    return true
end

-- The one per-ware test for "this character may be able to get it now": ownership is known and not yet held, and
-- the shown availability is purchasable. Whether the wallet covers the price is judged afterwards.
local function IsCanGetCandidate(_, _, owned, excluded, availabilityState)
    return not excluded and not owned and availabilityState == "purchasable"
end

-- Per-vendor accumulator state, extracted out of BuildVendorStats so
-- the prewarm pass's item loop (below) can resume it across ticks instead of
-- running one vendor's whole item list in a single unbreakable call.
local function NewVendorStatsAccum()
    return {
        hasMatchingItems = false,
        total = 0,
        collected = 0,
        purchasable = 0,
        locked = 0,
        unobtainable = 0,
        excluded = 0,
        vendorOnly = 0,
        provisionalUnverified = 0,
        hasAnyVerifiableRequirements = false,
        lockedBlockerCounts = {},
        candidates = {},
    }
end

-- One item's worth of BuildVendorStats' loop body, mutating accum fields
-- instead of closure locals so it can be called once per tick when sliced.
local function AccumulateVendorItem(accum, itemID, vendor, sourceFilter)
    if excludedDecorItems[itemID] then return end
    local SM = HA.SourceManager
    local presentation = nil
    if SM and SM.GetItemPresentation then
        presentation = SM:GetItemPresentation(itemID, {
            context = "badge",
            npcID = vendor.npcID,
            sourceFilter = sourceFilter,
            isVendorContext = true,
        })
    end

    local matchesSourceFilter = presentation and presentation.matchesSourceFilter
        or (not presentation and ItemMatchesSourceFilter(itemID, sourceFilter))

    -- Badge recounts are an aggregate per-vendor-item loop —
    -- this no-presentation fallback must stay cache-only the same way
    -- the primary presentation.isOwned path is (SourceManager's
    -- "badge" context), or it reintroduces the per-item API burst.
    local isOwned = presentation and presentation.isOwned
    if not presentation then
        isOwned = HA.CatalogStore:IsOwned(itemID) == true
    end
    local leftOut = matchesSourceFilter and HA.CatalogStore:LeftOutReason(itemID, vendor.npcID, isOwned)

    -- The shared rule leaves out an unowned promotion ware and a ware whose
    -- ownership the game does not report; an owned ware still counts, except
    -- a housing kind Homestead cannot read at all.
    -- hasMatchingItems stays false for a left-out unknown ware: a
    -- housing-only vendor that claimed matching items would read "known,
    -- empty, all collected" instead of unknown.
    if leftOut == "unknown" then
        accum.excluded = accum.excluded + 1
    elseif matchesSourceFilter then
        accum.hasMatchingItems = true

        -- The requirement-level state, not the shown one: an other-faction item a requirement holds back counts locked.
        local state = presentation and (presentation.requirementState or presentation.availabilityState)
            or "purchasable"
        local isUnverified = presentation and presentation.isUnverified or false
        local hasVerifiableRequirement = presentation and presentation.hasVerifiableRequirement or false
        local blockerLabels = presentation and presentation.blockerLabels or nil
        -- Same population as total (owned + locked/purchasable below,
        -- not the unobtainable branch) so the tooltip's "Vendor-only: N" line
        -- never contradicts the collected/total numbers next to it.
        local isVendorOnlyItem = IsItemVendorOnly(itemID, presentation and presentation.allSources)

        if isOwned then
            -- Owned items always count toward collected/total, even if
            -- the underlying requirement (e.g. a promotion) is also
            -- unobtainable for other players — the player already has it.
            accum.collected = accum.collected + 1
            accum.total = accum.total + 1
            if isVendorOnlyItem then
                accum.vendorOnly = accum.vendorOnly + 1
            end
        elseif leftOut == "promotion" then
            -- Unowned promotion items
            -- (live or expired) are EXCLUDED from total
            -- so collected/total can reach completion. This must be
            -- checked before the locked/purchasable split below.
            accum.unobtainable = accum.unobtainable + 1
        else
            accum.total = accum.total + 1
            if isVendorOnlyItem then
                accum.vendorOnly = accum.vendorOnly + 1
            end

            if IsCanGetCandidate(itemID, vendor, isOwned, false, presentation and presentation.availabilityState) then
                accum.candidates[#accum.candidates + 1] = itemID
            end

            if isUnverified then
                accum.provisionalUnverified = accum.provisionalUnverified + 1
            elseif hasVerifiableRequirement then
                accum.hasAnyVerifiableRequirements = true
            end

            if state == "locked" then
                accum.locked = accum.locked + 1
                if blockerLabels then
                    for _, blockerLabel in ipairs(blockerLabels) do
                        accum.lockedBlockerCounts[blockerLabel] = (accum.lockedBlockerCounts[blockerLabel] or 0) + 1
                    end
                end
            else
                accum.purchasable = accum.purchasable + 1
            end
        end
    end
end

-- Trailing logic from BuildVendorStats: the "no matching items" early-exit
-- shape and the blocker-sort + final table build.
local function FinalizeVendorStatsAccum(accum)
    -- No matching items under this filter is a known empty result, not unknown.
    -- Unless the only things this vendor sells under the filter are
    -- items whose ownership we cannot compute — that is genuinely unknown, and
    -- reporting `false` here would render it as "you own everything on this
    -- vendor". With no excluded items the result is exactly what it was before
    -- excluded items were tracked.
    if not accum.hasMatchingItems then
        return {
            hasUncollectedState = accum.excluded > 0 and "unknown" or false,
            collected = 0,
            purchasable = 0,
            locked = 0,
            unverified = 0,
            unobtainable = 0,
            excluded = accum.excluded,
            blockers = nil,
            total = 0,
            vendorOnly = 0,
        }
    end

    -- Sort blockers by count descending, then alphabetically for stability.
    local blockers = nil
    if next(accum.lockedBlockerCounts) ~= nil then
        blockers = {}
        for label, count in pairs(accum.lockedBlockerCounts) do
            blockers[#blockers + 1] = {
                label = label,
                count = count,
            }
        end
        table.sort(blockers, function(a, b)
            if a.count ~= b.count then
                return a.count > b.count
            end
            return a.label < b.label
        end)
    end

    return {
        hasUncollectedState = (accum.purchasable + accum.locked) > 0,
        collected = accum.collected,
        purchasable = accum.purchasable,
        locked = accum.locked,
        -- Only report unverified when the vendor has at least some verifiable data.
        -- Pure no-data vendors stay optimistic with zero unverified.
        unverified = accum.hasAnyVerifiableRequirements and accum.provisionalUnverified or 0,
        unobtainable = accum.unobtainable,
        excluded = accum.excluded,
        blockers = blockers,
        total = accum.total,
        vendorOnly = accum.vendorOnly,
        candidates = accum.candidates,
    }
end

local function BuildVendorStats(vendor, sourceFilter)
    -- Keep a defensive guard here because badge hot paths read stats directly.
    if not vendor or not vendor.npcID then
        return UNKNOWN_VENDOR_STATS
    end

    -- Merge static + scanned items from shared VendorData helper, using its
    -- stable ordered array so this loop and the sliced prewarm loop below
    -- see the exact same iteration order.
    local orderedItemIDs
    if HA.VendorData and HA.VendorData.GetMergedItemSet then
        local _, ids = HA.VendorData:GetMergedItemSet(vendor, true)
        orderedItemIDs = ids
    end

    -- If we have no item data at all, status is "unknown" and counts are zero.
    if not orderedItemIDs or #orderedItemIDs == 0 then
        return UNKNOWN_VENDOR_STATS
    end

    local accum = NewVendorStatsAccum()
    for _, itemID in ipairs(orderedItemIDs) do
        AccumulateVendorItem(accum, itemID, vendor, sourceFilter)
    end

    return FinalizeVendorStatsAccum(accum)
end

-- Public vendor stats accessor with caching. All UI consumers should use
-- this instead of re-deriving counts independently.
function BadgeCalculation:GetVendorStats(vendor, sourceFilter)
    if not vendor or not vendor.npcID then
        return UNKNOWN_VENDOR_STATS
    end

    local cacheKey = BuildVendorFilterCacheKey(vendor, sourceFilter)
    local cached = vendorStatsCache[cacheKey]
    if cached then
        return cached
    end

    local stats = BuildVendorStats(vendor, sourceFilter)
    vendorStatsCache[cacheKey] = stats
    return stats
end

-- Cache-only peek, same cache-key derivation as GetVendorStats
-- above but NEVER computes on a miss. Cold-pin count text uses this so a
-- pin's frame-acquire never pays BuildVendorStats' per-item
-- GetItemPresentation loop -- the exact cost the background prewarm pass
-- already exists to move off the render path.
function BadgeCalculation:PeekVendorStats(vendor, sourceFilter)
    if not vendor or not vendor.npcID then
        return nil
    end

    local cacheKey = BuildVendorFilterCacheKey(vendor, sourceFilter)
    return vendorStatsCache[cacheKey]
end

-- Before the collection can be read: a vendor's stats from the saved record, for the Decor Browser. Kept out of
-- vendorStatsCache, which the map pins peek, so a pin keeps its placeholder. Wiped with it.
local unreadStatsCache = {}
function BadgeCalculation:UnreadVendorStats(vendor, sourceFilter)
    if not vendor or not vendor.npcID then return UNKNOWN_VENDOR_STATS end
    local key = BuildVendorFilterCacheKey(vendor, sourceFilter)
    local stats = vendorStatsCache[key] or unreadStatsCache[key]
    if not stats then
        stats = BuildVendorStats(vendor, sourceFilter)
        unreadStatsCache[key] = stats
    end
    return stats
end

-- Sorts ids in place into the vendor window's order: wares this character's scan placed first, then wares with a
-- shipped slot, then the rest as listed.
local function VendorOrder(vendor, ids)
    local VD = HA.VendorData
    if not (ids and ids[2] and vendor and vendor.npcID and VD and VD.GetOffers and VD.GetScannedVendorRecord) then
        return ids
    end
    local scanned, record = {}, VD:GetScannedVendorRecord(vendor)
    for _, row in ipairs(record and record.items or EMPTY_ITEM_IDS) do
        local id, slot = row.itemID, row.merchantSlot
        if id and slot and (not scanned[id] or slot < scanned[id]) then scanned[id] = slot end
    end
    local offers = VD:GetOffers(vendor.npcID) or EMPTY_ITEM_IDS
    local keys = {}
    for i, id in ipairs(ids) do
        local offer, group, slot = offers[id], 3, 0
        if scanned[id] then
            group, slot = 1, scanned[id]
        elseif offer and offer.merchantSlot then
            group, slot = 2, offer.merchantSlot
        end
        keys[i] = { group, slot, i, id }
    end
    table.sort(keys, function(a, b)
        if a[1] ~= b[1] then return a[1] < b[1] end
        if a[2] ~= b[2] then return a[2] < b[2] end
        return a[3] < b[3]
    end)
    for i, key in ipairs(keys) do ids[i] = key[4] end
    return ids
end

function BadgeCalculation:VendorOrder(vendor, ids)
    return VendorOrder(vendor, ids)
end

-- The wares that count toward a vendor's collected and total under the "all" filter, in the vendor's
-- order: the wares the catalog store's rule counts (CatalogStore:LeftOutReason, the pins' rule read without the
-- full item presentation). Second, the wares left out, in the same order: { promotion = unowned promotion
-- items, unknown = items whose ownership the game does not report }. Both are shared, never changed by a caller.
function BadgeCalculation:PeekCountedItemIDs(vendor)
    return countedWaresCache[BuildVendorFilterCacheKey(vendor, "all")]
end

function BadgeCalculation:GetCountedItemIDs(vendor)
    if not vendor or not vendor.npcID then
        return EMPTY_ITEM_IDS
    end

    local cacheKey = BuildVendorFilterCacheKey(vendor, "all")
    local counted = countedWaresCache[cacheKey]
    if counted then
        return counted, leftOutOf[counted]
    end

    local store = HA.CatalogStore
    local itemIDs = HA.VendorData:GetMergedItemIDs(vendor) or EMPTY_ITEM_IDS
    local left = { promotion = {}, unknown = {} }
    counted = HA.PerformanceTrace:Measure("vendor_counted_wares", #itemIDs, function()
        VendorOrder(vendor, itemIDs)
        local out = {}
        for _, itemID in ipairs(itemIDs) do
            local reason = store:LeftOutReason(itemID, vendor.npcID)
            if not reason then
                out[#out + 1] = itemID
            elseif left[reason] then
                local list = left[reason]
                list[#list + 1] = itemID
            end
        end
        return out
    end)
    countedWaresCache[cacheKey] = counted
    leftOutOf[counted] = left
    return counted, left
end

-- Local alias for internal callers (aggregate builders) that need
-- the same caching without going through the colon-method dispatch.
local function GetVendorStats(vendor, sourceFilter)
    return BadgeCalculation:GetVendorStats(vendor, sourceFilter)
end

-------------------------------------------------------------------------------
-- Drop Pin Group Stats
--
-- Mirrors BuildVendorStats/GetVendorStats for a grouped drop pin's records
-- (one or more {itemID, drop} pairs — an EJ entrance pin can group several
-- different bosses' rows). No source-filter matching is needed the way
-- vendor stats needs it: every record in a drop pin's group is already
-- drop-sourced by construction, there's no mixed-source item list to filter.
-- Same collected/locked/purchasable semantics as BuildVendorStats so the
-- pin badges read identically, and the SAME per-item presentation call
-- AddPinTooltipItemLine already uses for drop-pin tooltips (context =
-- "dropMapPin") — cache-only, per the no-live-API-on-hot-path rule.
-------------------------------------------------------------------------------

local UNKNOWN_DROP_GROUP_STATS = {
    collected = 0,
    purchasable = 0,
    locked = 0,
    unobtainable = 0,
    excluded = 0,
    total = 0,
}

-- Cached per-group stats keyed by the group's sorted itemID list + date stamp.
local dropGroupStatsCache = {}

local function BuildDropGroupCacheKey(records)
    local ids = {}
    for i, itemRecord in ipairs(records) do
        ids[i] = itemRecord.itemID
    end
    -- VendorMapPins.lua sorts group.records by itemID before this is ever
    -- called, so the join is already stable/order-independent.
    return table.concat(ids, ",") .. "|" .. GetAvailabilityDateStamp()
end

local function BuildDropGroupStats(records)
    local SM = HA.SourceManager
    local total, collected, purchasable, locked, unobtainable = 0, 0, 0, 0, 0
    local excluded = 0

    for _, itemRecord in ipairs(records) do
        local itemID = itemRecord.itemID
        local presentation = nil
        if SM and SM.GetItemPresentation then
            presentation = SM:GetItemPresentation(itemID, {
                context = "dropMapPin",
                sourceFilter = "drop",
                isVendorContext = false,
            })
        end

        local state = presentation and presentation.availabilityState or "purchasable"
        -- Cache-only fallback, matching AddPinTooltipItemLine's own
        -- no-presentation path — never a live API call on this render path.
        local isOwned = presentation and presentation.isOwned
        if not presentation and HA.CatalogStore and HA.CatalogStore.IsOwned then
            isOwned = HA.CatalogStore:IsOwned(itemID) == true
        end

        -- Same ordering as BuildVendorStats — the exclusion is tested
        -- before ownership, not after it like `unobtainable`.
        if IsOwnershipExcluded(itemID, presentation) then
            excluded = excluded + 1
        elseif isOwned then
            collected = collected + 1
            total = total + 1
        elseif state == "unobtainable" then
            unobtainable = unobtainable + 1
        else
            total = total + 1
            if state == "locked" then
                locked = locked + 1
            else
                purchasable = purchasable + 1
            end
        end
    end

    return {
        collected = collected,
        purchasable = purchasable,
        locked = locked,
        unobtainable = unobtainable,
        excluded = excluded,
        total = total,
    }
end

-- Public drop-group stats accessor with caching, mirroring GetVendorStats.
function BadgeCalculation:GetDropGroupStats(records)
    if not records or #records == 0 then
        return UNKNOWN_DROP_GROUP_STATS
    end

    local cacheKey = BuildDropGroupCacheKey(records)
    local cached = dropGroupStatsCache[cacheKey]
    if cached then
        return cached
    end

    local stats = BuildDropGroupStats(records)
    dropGroupStatsCache[cacheKey] = stats
    return stats
end

function BadgeCalculation:VendorHasUncollectedItems(vendor, sourceFilter)
    if not vendor or not vendor.npcID then return nil end

    local stats = GetVendorStats(vendor, sourceFilter)
    if stats.hasUncollectedState == "unknown" then
        return nil
    end

    return stats.hasUncollectedState == true
end

-- Backward-compatible wrapper: returns collected, total only.
function BadgeCalculation:GetVendorCollectionCounts(vendor, sourceFilter)
    if not vendor or not vendor.npcID then return 0, 0 end

    local stats = self:GetVendorStats(vendor, sourceFilter)
    return stats.collected or 0, stats.total or 0
end

-- Format count text with inline color escapes: green collected / white total / red locked.
-- Falls back to collected/total when locked == 0.
-- Shared by PinFrameFactory and MapSidePanel.
function BadgeCalculation.FormatCountText(collected, total, locked)
    local ownedText = string.format("|cFF00FF00%d|r", collected or 0)
    local totalText = string.format("|cFFFFFFFF%d|r", total or 0)

    if locked and locked > 0 then
        return ownedText .. "/" .. totalText .. "/" .. string.format("|cFFFF4040%d|r", locked)
    end

    return ownedText .. "/" .. totalText
end

-- Format the tooltip summary line: "Collected: X/Y | Locked: Z".
-- Adds the line directly to the given tooltip. Shared by all vendor/zone tooltips.
function BadgeCalculation.AddSummaryLine(tooltip, collected, total, locked)
    collected = collected or 0
    total = total or 0
    locked = locked or 0

    if total == 0 then return end

    if locked > 0 then
        tooltip:AddLine(string.format(
            "|cFF00FF00Collected|r: %d/%d | |cFFFF4040Locked|r: %d",
            collected, total, locked
        ), 1, 1, 1)
    else
        tooltip:AddLine(string.format(
            "|cFF00FF00Collected|r: %d/%d",
            collected, total
        ), 1, 1, 1)
    end
end

-------------------------------------------------------------------------------
-- Wallet
-------------------------------------------------------------------------------

-- What this character carries, each key read once until reset or re-read: gold in copper, cur[id] (false without
-- currency info), item[id] in bags and reagent bank as the merchant counts. The generation moves whenever a
-- value changes, so a consumer that cached verdicts can tell.
local wallet = { cur = {}, item = {} }
local walletGen = 0
local WALLET_NONE, WALLET_KINDS = {}, { currencies = "cur", items = "item" }

local function Have(kind, id)
    local n = wallet[kind][id]
    if n == nil then
        n = HA.SourceManager:GetWalletCount(kind, id)
        wallet[kind][id] = n
    end
    return n
end

-- Whether this currency (any currency when nil) has been read.
function BadgeCalculation:WalletHasRead(currencyID)
    if currencyID == nil then return next(wallet.cur) ~= nil end
    return wallet.cur[currencyID] ~= nil
end

function BadgeCalculation:WalletGen()
    return walletGen
end

function BadgeCalculation:WalletReset()
    walletGen = walletGen + 1
    wallet.gold = nil
    wipe(wallet.cur)
    wipe(wallet.item)
end

-- Re-reads the keys already held, in place: all of them, or only one kind ("gold", "cur" or "item"). Returns
-- whether a value changed, and then moves the generation.
function BadgeCalculation:WalletReread(kind)
    local SM = HA.SourceManager
    local changed = false
    if wallet.gold and (kind == nil or kind == "gold") then
        local gold = SM:GetWalletGold()
        changed = gold ~= wallet.gold
        wallet.gold = gold
    end
    for _, k in pairs(WALLET_KINDS) do
        if kind == nil or kind == k then
            local held = wallet[k]
            for id, old in pairs(held) do
                local n = SM:GetWalletCount(k, id)
                held[id] = n
                changed = changed or n ~= old
            end
        end
    end
    if changed then walletGen = walletGen + 1 end
    return changed
end

-- "paid" when every part is checked and covered; "short" when a checked part isn't, which outweighs the rest;
-- else "unknown": no part, or one with no id, no amount or no currency info. out gathers the short parts;
-- onShort(currencyID) is told of each short currency part.
function BadgeCalculation:WalletPayBundle(cost, out, onShort)
    local parts, short, unknown = 0, false, false
    local gold = cost.gold or 0
    if gold > 0 then
        wallet.gold = wallet.gold or HA.SourceManager:GetWalletGold()
        parts, short = 1, wallet.gold < gold
        if short and out then out.gold = gold end
    end
    for key, kind in pairs(WALLET_KINDS) do
        for _, c in ipairs(cost[key] or WALLET_NONE) do
            parts = parts + 1
            local have = c.id and c.amount and Have(kind, c.id)
            if not have then
                unknown = true
            elseif have < c.amount then
                short = true
                if onShort and kind == "cur" then onShort(c.id) end
                if out then out[key] = out[key] or {} table.insert(out[key], c) end
            end
        end
    end
    if short then return "short" end
    return (unknown or parts == 0) and "unknown" or "paid"
end

-- With alternatives: paid when any option is, short only when every option is, else unknown. The shared
-- splitter says which options exist (an unresolved cost has none). onShort is only told on the second pass,
-- when no option paid.
function BadgeCalculation:WalletPay(cost, out, onShort)
    if not cost then return "unknown" end
    if not (cost.alternatives and cost.alternatives[1]) then return self:WalletPayBundle(cost, out, onShort) end
    local views = HA.VendorData:SplitCostOptions(cost)
    if not views then return "unknown" end
    local paid, short = false, true
    for _, view in ipairs(views) do
        local verdict = self:WalletPayBundle(view)
        paid = paid or verdict == "paid"
        short = short and verdict == "short"
    end
    if paid then return "paid" end
    if onShort then
        for _, view in ipairs(views) do self:WalletPayBundle(view, nil, onShort) end
    end
    return short and "short" or "unknown"
end

local function GoldOnlyBundle(cost)
    return (cost.gold or 0) > 0 and not (cost.currencies and cost.currencies[1])
        and not (cost.items and cost.items[1])
end

-- The smallest gold-only option, or nil. With payable, only options this character can pay count (a single option always counts).
function BadgeCalculation:LowGold(cost, payable)
    if not cost then return nil end
    if not (cost.alternatives and cost.alternatives[1]) then
        return GoldOnlyBundle(cost) and cost.gold or nil
    end
    local low
    for _, v in ipairs(HA.VendorData:SplitCostOptions(cost) or WALLET_NONE) do
        if GoldOnlyBundle(v) and (not low or v.gold < low) and (not payable or self:WalletPayBundle(v) == "paid") then low = v.gold end
    end
    return low
end

-------------------------------------------------------------------------------
-- Row Description
--
-- One description of a vendor or drop row for every window: the state, its words, the counts and the count
-- text. It reads the saved ownership record only and writes nothing.
-------------------------------------------------------------------------------

-- The base colour of a row's count line: white for a count, grey for the words that stand in for one. The inline
-- escapes colour the numbers only, so both windows draw the rest of the line in this colour.
BadgeCalculation.COUNT_COLORS = { number = { 1, 1, 1 }, words = { 0.5, 0.5, 0.5 } }

BadgeCalculation.ROW_WORDS = {
    faction = L["%s only"], idle = L["Not Active"], counting = L["Counting…"],
    allDone = "", some = L["%d can get now"], live = L["Active Now"],
}

local FACTION_NAMES = { Alliance = L["Alliance"], Horde = L["Horde"] }

-- The words for a row state; "" for nil. faction takes the faction name and some takes the count.
function BadgeCalculation.StateWords(state, arg)
    local words = state and BadgeCalculation.ROW_WORDS[state]
    if not words then return "" end
    if state == "faction" or state == "some" then return words:format(arg) end
    return words
end

-- "Alliance", "Horde" or both, for a vendor this character can use at none of its positions; nil when it can
-- use one.
function BadgeCalculation:FactionLabel(vendor)
    local usable, a, b = VF.CanUseVendor(vendor)
    if usable then return nil end
    a = FACTION_NAMES[a] or a
    return b and L["%s, %s"]:format(a, FACTION_NAMES[b] or b) or a
end

-- A vendor that is not hidden by its NPC and not confirmed to sell no decor.
function BadgeCalculation:IsListedVendor(vendor)
    if not vendor then return false end
    return not HA.VendorData:IsVendorHiddenByNpcID(vendor.npcID) and not VF.IsConfirmedNoDecor(vendor)
end

-- Whether a vendor scan's record can change what the vendor lists show: any record with housing, or a vendor in
-- the shipped data.
function BadgeCalculation:ScanMatters(record)
    if type(record) ~= "table" or record.hasHousing then return true end
    return HA.VendorData:GetVendor(record.npcID) ~= nil
end

-- A listed vendor that is selling now: a holiday vendor in its season, an Endeavor vendor while its theme runs.
function BadgeCalculation:VendorOnSale(vendor)
    return self:IsListedVendor(vendor) and HA.VendorData:IsVendorSellingNow(vendor)
end

-- Why a ware cannot be had at a vendor, before ownership: "idle" when the vendor is not selling, "faction" when
-- this character can use it at no position, else the availability state itself. availabilityState is an
-- already-read value for the last step.
function BadgeCalculation:WareState(itemID, vendor, availabilityState, wantKnownUnmet)
    if not self:VendorOnSale(vendor) then return "idle" end
    if not VF.CanUseVendor(vendor) then return "faction" end
    if availabilityState then return availabilityState end
    local state, _, _, _, _, knownUnmet = HA.SourceManager:GetVendorItemAvailabilityState(itemID, vendor.npcID, true)
    if wantKnownUnmet then return state, knownUnmet end
    return state
end

-- "Get it": event, gold only, lowest gold, nearest to where (none: all alike), lowest npcID.
function BadgeCalculation.OfferBefore(o, best, where)
    if (o.event ~= nil) ~= (best.event ~= nil) then return o.event ~= nil end
    if o.gold ~= best.gold then return o.gold end
    if o.gold and o.price ~= best.price then return o.price < best.price end
    local near, far = VF.Nearness(o.mapID, where), VF.Nearness(best.mapID, where)
    if near ~= far then return near < far end
    return o.npcID < best.npcID
end

-- A chosen seller keeps its place even when blocked. For general results only compare
-- competing offers, using the same wallet, price and distance rules as the Hub.
local PAYMENT_ORDER = { paid = 1, short = 2, unknown = 3 }
function BadgeCalculation:RecommendedSeller(itemID, sources, selected)
    local first, multiple, best
    for _, source in ipairs(sources) do
        local d = source.type == "vendor" and source.data
        if d and d.npcID then
            if selected then
                if d.npcID == selected then return source end
            elseif first and first ~= d.npcID then
                multiple = true
                break
            else
                first = d.npcID
            end
        end
    end
    if not multiple then return nil end

    local where
    for _, source in ipairs(sources) do
        local d = source.data
        if source.type == "vendor" and d and d.npcID and d.vendor and self:WareState(itemID, d.vendor) == "purchasable" then
            local v = d.vendor
            local cost = d.cost or HA.SourceManager:GetVendorItemCost(itemID, v)
            local pay = self:WalletPay(cost)
            local low = self:LowGold(cost, true)
            if not low and pay ~= "paid" then low = self:LowGold(cost) end
            local o = {
                npcID = d.npcID, mapID = VF.GetUsableVendorPlace(v), source = source,
                event = HA.VendorData:GetHolidayEvent(d.npcID), price = low, gold = low ~= nil,
                rank = PAYMENT_ORDER[pay],
            }
            if best and o.rank == best.rank and where == nil then where = VF.PlayerArea() or false end
            if not best or o.rank < best.rank or o.rank == best.rank and self.OfferBefore(o, best, where) then
                best = o
            end
        end
    end
    return best and best.source
end

-- Source arrays belong to SourceManager. Keep the order of the other paths.
function BadgeCalculation.SellerFirst(sources, seller)
    if not seller or seller.type ~= "vendor" or sources[1] == seller then return sources end
    for i = 2, #sources do
        if sources[i] == seller then
            local ordered = { seller }
            for _, source in ipairs(sources) do
                if source ~= seller then ordered[#ordered + 1] = source end
            end
            return ordered
        end
    end
    return sources
end

local WARE_PAY = { paid = "can", short = "short", unknown = "unpriced" }

-- One ware at one vendor from the saved record: "unknown", "owned", "promotion", the state WareState gives, or
-- for a purchasable ware "can", "short" or "unpriced" by the wallet.
function BadgeCalculation:WareVerdict(itemID, vendor)
    local store = HA.CatalogStore
    if store:IsOwnershipUnreported(itemID) then return "unknown" end
    if store:IsOwned(itemID) == true then return "owned" end
    if store:LeftOutReason(itemID, vendor.npcID, false) == "promotion" then return "promotion" end
    local state = self:WareState(itemID, vendor)
    if not IsCanGetCandidate(itemID, vendor, false, false, state) then
        return state == "unobtainable" and "promotion" or state
    end
    local cost = HA.SourceManager:GetVendorItemCost(itemID, vendor)
    return WARE_PAY[self:WalletPay(cost)]
end

-- Per stats table: each candidate's cost, resolved once, and the paid count with the wallet generation it was
-- counted at. Kept beside the stats so a stats table is never written to.
local canGetMemo = setmetatable({}, { __mode = "k" })

-- How many of a vendor's counted wares under the filter this character can get now. nil while the stats are
-- cold under peek. Peek "unread" builds the stats from the saved record, outside the map pins' cache, and is never nil.
function BadgeCalculation:VendorCanGet(vendor, filter, peek)
    if not vendor or not vendor.npcID then return 0 end
    if not self:VendorOnSale(vendor) or not VF.CanUseVendor(vendor) then return 0 end
    filter = filter or "all"
    local stats
    if peek == "unread" then stats = self:UnreadVendorStats(vendor, filter)
    elseif peek then
        stats = self:PeekVendorStats(vendor, filter)
        if not stats then return nil end
    else
        stats = self:GetVendorStats(vendor, filter)
    end
    local candidates = stats.candidates
    if not candidates or not candidates[1] then return 0 end

    local gen = walletGen
    local memo = canGetMemo[stats]
    if memo and memo.gen == gen then return memo.can end
    if not memo then
        local SM = HA.SourceManager
        local costs = {}
        for i, itemID in ipairs(candidates) do
            costs[i] = SM:GetVendorItemCost(itemID, vendor) or false
        end
        memo = { costs = costs }
        canGetMemo[stats] = memo
    end
    local can = 0
    for i = 1, #candidates do
        if self:WalletPay(memo.costs[i] or nil) == "paid" then can = can + 1 end
    end
    memo.gen, memo.can = walletGen, can
    return can
end

-- Why a row with nothing counted says so.
local function EmptyText(filter, allTotal, leftUnknown, leftPromotion)
    if filter ~= "all" and allTotal > 0 then return L["Nothing to show here."] end
    if leftUnknown then return L["Collection unknown"] end
    if leftPromotion then return L["Promotion"] end
    return L["No decor"]
end

-- The state of a vendor row, first match wins.
local function VendorState(self, vendor, readState, known, total, collected, canGet)
    local label = self:FactionLabel(vendor)
    if label then return "faction", label end
    if not self:VendorOnSale(vendor) then return "idle" end
    if readState == "counting" then return "counting" end
    if known and total > 0 and collected == total then return "allDone" end
    if canGet > 0 then return "some", canGet end
    local VD = HA.VendorData
    local event = VD:GetHolidayEvent(vendor.npcID)
    if (event and HA.CalendarDetector and HA.CalendarDetector:IsHolidayActive(event) == true)
        or VD:IsEndeavorVendorActive(vendor) == true then
        return "live"
    end
end

local NO_OPTIONS = {}

-- One row's description. subject is { vendor = record } or { records = { { itemID = n }, ... }, kind = "drops" }.
-- options: filter (counting filter, default "all"), readState (the catalog read state, default "ready"; counts
-- are known only when ready) and peek (vendor stats from the cache only; a cold vendor reports cold = true;
-- "unread" builds them from the saved record, outside the map pins' cache, and is never cold).
-- Returns a fresh table: state, stateArg, words, collected (nil when counts are not known), total, locked,
-- canGet, empty, countText, countColor, cold.
function BadgeCalculation:DescribeRow(subject, options)
    options = options or NO_OPTIONS
    local filter = NormalizeSourceFilter(options.filter)
    local readState = options.readState or "ready"
    local peek = options.peek
    local vendor, records = subject.vendor, subject.records
    local row = { locked = 0, canGet = 0, cold = false }

    local stats, counted, left
    local known = readState == "ready"
    if vendor then
        counted, left = self:GetCountedItemIDs(vendor)
        if known and peek == "unread" then stats = self:UnreadVendorStats(vendor, filter)
        elseif known then
            if peek then stats = self:PeekVendorStats(vendor, filter) else stats = GetVendorStats(vendor, filter) end
            if not stats then row.cold, known = true, false end
        end
    elseif known then
        stats = self:GetDropGroupStats(records)
    end

    if known then
        row.collected, row.total, row.locked = stats.collected or 0, stats.total or 0, stats.locked or 0
        if vendor then row.canGet = self:VendorCanGet(vendor, filter, peek) or 0 end
    else
        row.total = vendor and #counted or #records
    end
    row.empty = row.total == 0
    row.countColor = row.empty and BadgeCalculation.COUNT_COLORS.words or BadgeCalculation.COUNT_COLORS.number

    if vendor then
        row.state, row.stateArg = VendorState(self, vendor, readState, known, row.total, row.collected, row.canGet)
    elseif readState == "counting" then
        row.state = "counting"
    elseif known and row.total > 0 and row.collected == row.total then
        row.state = "allDone"
    end
    row.words = self.StateWords(row.state, row.stateArg)

    if row.empty then
        if vendor then
            row.countText = EmptyText(filter, #counted, left and left.unknown[1],
                left and left.promotion[1])
        else
            row.countText = EmptyText("all", 0, known and stats.excluded > 0, known and stats.unobtainable > 0)
        end
    elseif not known then
        row.countText = L["%d decor"]:format(row.total)
    else
        row.countText = self.FormatCountText(row.collected, row.total, row.locked)
    end
    return row
end

-------------------------------------------------------------------------------
-- Cache Invalidation
-------------------------------------------------------------------------------

function BadgeCalculation:InvalidateBadgeCache()
    wipe(cachedZoneBadges)
    wipe(cachedContinentBadges)
    wipe(cachedChildMapBadges)
end

-- Accepted tradeoff: an ownership-update invalidation storm arriving
-- faster than one large vendor's total slice time will restart that vendor's
-- prewarm accumulator repeatedly for as long as the storm lasts. Each
-- restart is correct (the cache really was invalidated), live callers still
-- get synchronous fresh data throughout, and the slice completes once the
-- storm settles. This is a liveness delay, not a correctness bug, and is
-- intentionally not solved further.
function BadgeCalculation:InvalidateAllCaches()
    vendorStatsCacheGeneration = vendorStatsCacheGeneration + 1
    wipe(vendorStatsCache)
    wipe(unreadStatsCache)
    wipe(countedWaresCache)
    wipe(dropGroupStatsCache)
    self:InvalidateBadgeCache()
    -- This is the chokepoint every wipe path
    -- routes through (OWNERSHIP_UPDATED, VendorMapPins direct calls,
    -- MapSidePanel, OptionsModel, SOURCE_CACHES_INVALIDATED) — re-warming
    -- here covers all of them uniformly instead of one special-cased event
    -- hook. RequestVendorStatsPrewarm's own debounce (below) makes this
    -- safe to call unconditionally at this chokepoint's call frequency.
    if RequestVendorStatsPrewarm then
        RequestVendorStatsPrewarm("invalidate_all_caches")
    end
end

-- Invalidate all cached vendor stats entries for a specific NPC ID.
function BadgeCalculation:InvalidateVendorCache(npcID)
    if npcID then
        vendorStatsCacheGeneration = vendorStatsCacheGeneration + 1
        local prefix = tostring(npcID) .. "|"
        for key in pairs(vendorStatsCache) do
            if type(key) == "string" and key:sub(1, #prefix) == prefix then
                vendorStatsCache[key] = nil
            end
        end
        for key in pairs(unreadStatsCache) do
            if type(key) == "string" and key:sub(1, #prefix) == prefix then
                unreadStatsCache[key] = nil
            end
        end
        for key in pairs(countedWaresCache) do
            if key:sub(1, #prefix) == prefix then
                countedWaresCache[key] = nil
            end
        end
    end
end

-- Dev-only debug accessor exposing this module's caches to the
-- /hs debug membudget walker. Read-only references, never mutated by the
-- caller. The badge-count tables are reported together as "badge caches" by
-- the caller -- kept as separate table references here so
-- InvalidateBadgeCache's per-table wipes aren't disturbed.
function BadgeCalculation:GetDebugCacheTables()
    return {
        vendorStatsCache = vendorStatsCache,
        unreadStatsCache = unreadStatsCache,
        countedWaresCache = countedWaresCache,
        dropGroupStatsCache = dropGroupStatsCache,
        cachedZoneBadges = cachedZoneBadges,
        cachedContinentBadges = cachedContinentBadges,
        cachedChildMapBadges = cachedChildMapBadges,
        zoneRollupCache = zoneRollupCache,
    }
end

-------------------------------------------------------------------------------
-- Badge Count Computation
-------------------------------------------------------------------------------

-- Adds one countable vendor to zoneCounts[zoneMapID], creating the entry on
-- first use. Shared by the continent zone badges and the child-map badges.
-- oppositeFaction: the faction an opposite-faction spot serves, nil otherwise.
local function AddVendorToZoneCounts(zoneCounts, zoneMapID, vendor, sourceFilter, oppositeFaction)
    local entry = zoneCounts[zoneMapID]
    if not entry then
        local mapInfo = C_Map.GetMapInfo(zoneMapID)
        entry = {
            zoneName = mapInfo and mapInfo.name or "Unknown",
            vendorCount = 0,
            uncollectedCount = 0,
            unknownCount = 0,
            oppositeFactionCount = 0,
            dominantFaction = nil,  -- Will be set to "Alliance", "Horde", or nil (mixed/neutral)
            collectedItems = 0,
            totalItems = 0,
            lockedItems = 0,
            unverifiedItems = 0,
            unobtainableItems = 0,
            excludedItems = 0,
        }
        zoneCounts[zoneMapID] = entry
    end

    -- Direct stats lookup is intentional in this hot path.
    -- Vendor validity is already gated by the caller.
    local stats = GetVendorStats(vendor, sourceFilter)

    -- Gate vendor-context counters on the vendor actually
    -- contributing at least one item that passes the filter. Prevents
    -- "N vendors / 0 items" degenerate badges under non-vendor filters.
    -- For filter == "all" or "vendor" every accessible vendor contributes
    -- >= 1 item, so this is a no-op vs. prior behavior.
    if (stats.total or 0) > 0 then
        entry.vendorCount = entry.vendorCount + 1

        if oppositeFaction then
            entry.oppositeFactionCount = entry.oppositeFactionCount + 1
            -- A "Neutral" vendor in a faction zone serves that zone's faction.
            entry.dominantFaction = oppositeFaction
        end

        local hasUncollectedState = stats.hasUncollectedState
        if hasUncollectedState == true then
            entry.uncollectedCount = entry.uncollectedCount + 1
        elseif hasUncollectedState == "unknown" then
            entry.unknownCount = entry.unknownCount + 1
        end
        -- false means all collected, don't increment uncollected/unknown.

        entry.collectedItems = entry.collectedItems + (stats.collected or 0)
        entry.totalItems = entry.totalItems + (stats.total or 0)
        entry.lockedItems = entry.lockedItems + (stats.locked or 0)
        entry.unverifiedItems = entry.unverifiedItems + (stats.unverified or 0)
        entry.unobtainableItems = entry.unobtainableItems + (stats.unobtainable or 0)
        -- Tracked alongside the other exclusions,
        -- deliberately outside collectedItems/totalItems —
        -- a zone badge that summed these into its fraction
        -- would re-introduce the defect one level up.
        entry.excludedItems = entry.excludedItems + (stats.excluded or 0)
    end
end

local function NewLocationContribution(seen, vendor, mapID)
    if not vendor.locations then return true end
    local key = vendor.npcID .. ":" .. mapID
    if seen[key] then return false end
    seen[key] = true
    return true
end

function BadgeCalculation:GetZoneVendorCounts(continentMapID, sourceFilter)
    sourceFilter = NormalizeSourceFilter(sourceFilter)
    local cacheKey = tostring(continentMapID) .. "|" .. sourceFilter .. "|" .. GetAvailabilityDateStamp()
    if cachedZoneBadges[cacheKey] then return cachedZoneBadges[cacheKey] end

    local zoneCounts = {}
    if not HA.VendorData then return zoneCounts end

    local allVendors = HA.VendorData:GetAllVendors(nil, true)
    local seen = {}
    local showOpposite = VF.ShouldShowOppositeFaction()

    for _, vendor in ipairs(allVendors) do
        if ShouldIncludeVendorInBadgeCounts(vendor)
                and not VF.ShouldHideVendor(vendor) then
            -- Scanned coordinates preferred over static; badgeMapID and the
            -- sub-zone roll-up are applied inside GetVendorBadgeZone.
            local coords, zoneMapID = BadgeCalculation.GetVendorBadgeZone(vendor)

            -- Only count vendors with valid coordinates
            if coords and zoneMapID then
                local continent = BadgeCalculation.GetContinentForZone(zoneMapID)

                if continent == continentMapID then
                    local spot = HA.VendorData:GetUsableSpot(vendor)
                    local canAccess = VF.CanAccessVendor(spot)
                    local isOpposite = VF.IsOppositeFaction(spot)

                    -- Include vendor if accessible OR if opposite faction and setting enabled
                    if (canAccess or (isOpposite and showOpposite)) and NewLocationContribution(seen, vendor, zoneMapID) then
                        AddVendorToZoneCounts(zoneCounts, zoneMapID, vendor, sourceFilter,
                            isOpposite and VF.GetEffectiveFaction(spot) or nil)
                    end
                end
            end
        end
    end

    cachedZoneBadges[cacheKey] = zoneCounts
    return zoneCounts
end

-- Direct child of viewMapID on mapID's parent chain (mapID itself when it is a
-- direct child), merged with its vertical sibling when that sibling is also a
-- direct child. Nil when the chain does not pass through viewMapID within
-- ZONE_ROLLUP_MAX_DEPTH.
local function GetDirectChildOf(viewMapID, mapID)
    local current = mapID
    for _ = 1, ZONE_ROLLUP_MAX_DEPTH do
        local parent = MPP:GetParentMapID(current)
        if not parent then return nil end
        if parent == viewMapID then
            local canonical = BadgeCalculation.GetCanonicalZoneMapID(current)
            if canonical ~= current and MPP:GetParentMapID(canonical) == viewMapID then
                return canonical
            end
            return current
        end
        current = parent
    end
    return nil
end

-- Counts, per child map of viewMapID, the countable vendors a zone view does
-- not draw as pins: those on a map outside the pin set (the viewed map plus its
-- more-specific children), grouped under the direct child of the viewed map
-- that leads to them. Same inclusion rules and entry shape as
-- GetZoneVendorCounts. Cached per view; wiped with the other badge caches.
function BadgeCalculation:GetChildMapVendorCounts(viewMapID, sourceFilter)
    sourceFilter = NormalizeSourceFilter(sourceFilter)
    local cacheKey = tostring(viewMapID) .. "|" .. sourceFilter .. "|" .. GetAvailabilityDateStamp()
    local cached = cachedChildMapBadges[cacheKey]
    if cached then return cached end

    local childCounts = {}
    if not HA.VendorData then return childCounts end

    -- Only a zone map has child maps to badge; any other view type gets none,
    -- which also keeps a cosmic view from walking every vendor.
    local viewInfo = C_Map.GetMapInfo(viewMapID)
    if not (viewInfo and viewInfo.mapType == Enum.UIMapType.Zone) then return childCounts end

    local pinned = { [viewMapID] = true }
    for _, childMapID in ipairs(MPP:GetMoreSpecificChildMapIDs(viewMapID)) do
        pinned[childMapID] = true
    end

    local showOpposite = VF.ShouldShowOppositeFaction()

    local seen = {}
    for _, vendor in ipairs(HA.VendorData:GetAllVendors(nil, true)) do
        if ShouldIncludeVendorInBadgeCounts(vendor)
                and not VF.ShouldHideVendor(vendor) then
            local coords, mapID = VF.GetBestVendorCoordinates(vendor)
            -- The pin collector draws a vendor whose coordinate map or static
            -- map is in the pin set.
            if coords and mapID and not pinned[mapID] and not pinned[vendor.mapID] then
                local childMapID = GetDirectChildOf(viewMapID, vendor.badgeMapID or mapID)
                if childMapID then
                    local spot = HA.VendorData:GetUsableSpot(vendor)
                    local canAccess = VF.CanAccessVendor(spot)
                    local isOpposite = VF.IsOppositeFaction(spot)
                    if (canAccess or (isOpposite and showOpposite)) and NewLocationContribution(seen, vendor, childMapID) then
                        AddVendorToZoneCounts(childCounts, childMapID, vendor, sourceFilter,
                            isOpposite and VF.GetEffectiveFaction(spot) or nil)
                    end
                end
            end
        end
    end

    cachedChildMapBadges[cacheKey] = childCounts
    return childCounts
end

-- Adds the source continent's totals to the destination's and removes the
-- source key, so the world map carries one badge for both.
local function RollContinentCountsInto(continentCounts, srcID, destID)
    local src = continentCounts[srcID]
    if not src then return end
    if not continentCounts[destID] then
        local mapInfo = C_Map.GetMapInfo(destID)
        continentCounts[destID] = {
            continentName = mapInfo and mapInfo.name or "Unknown",
            vendorCount = 0, uncollectedCount = 0, unknownCount = 0,
            oppositeFactionCount = 0, collectedItems = 0, totalItems = 0,
            lockedItems = 0, unverifiedItems = 0, unobtainableItems = 0,
            excludedItems = 0,
        }
    end
    local dest = continentCounts[destID]
    dest.vendorCount          = dest.vendorCount          + src.vendorCount
    dest.uncollectedCount     = dest.uncollectedCount     + src.uncollectedCount
    dest.unknownCount         = dest.unknownCount         + src.unknownCount
    dest.oppositeFactionCount = dest.oppositeFactionCount + src.oppositeFactionCount
    dest.collectedItems       = dest.collectedItems       + src.collectedItems
    dest.totalItems           = dest.totalItems           + src.totalItems
    dest.lockedItems          = dest.lockedItems          + src.lockedItems
    dest.unverifiedItems      = dest.unverifiedItems      + src.unverifiedItems
    dest.unobtainableItems    = dest.unobtainableItems    + (src.unobtainableItems or 0)
    dest.excludedItems        = dest.excludedItems        + (src.excludedItems or 0)
    continentCounts[srcID] = nil
end

function BadgeCalculation:GetContinentVendorCounts(sourceFilter)
    sourceFilter = NormalizeSourceFilter(sourceFilter)
    local cacheKey = sourceFilter .. "|" .. GetAvailabilityDateStamp()
    if cachedContinentBadges[cacheKey] then return cachedContinentBadges[cacheKey] end

    local continentCounts = {}
    if not HA.VendorData then return continentCounts end

    local allVendors = HA.VendorData:GetAllVendors(nil, true)
    local seen = {}
    local showOpposite = VF.ShouldShowOppositeFaction()

    for _, vendor in ipairs(allVendors) do
        if ShouldIncludeVendorInBadgeCounts(vendor)
                and not VF.ShouldHideVendor(vendor) then
            -- Same zone the zone badges count it under (badgeMapID, roll-up).
            local coords, zoneMapID = BadgeCalculation.GetVendorBadgeZone(vendor)

            -- Only count vendors with valid coordinates
            if coords and zoneMapID then
                local continentMapID = BadgeCalculation.GetContinentForZone(zoneMapID)

                if continentMapID then
                    local spot = HA.VendorData:GetUsableSpot(vendor)
                    local canAccess = VF.CanAccessVendor(spot)
                    local isOpposite = VF.IsOppositeFaction(spot)

                    -- Include vendor if accessible OR if opposite faction and setting enabled
                    local rollup = BadgeCalculation.continentMergesInto[continentMapID]
                        or BadgeCalculation.continentZoneBadgesOnParent[continentMapID] or continentMapID
                    if (canAccess or (isOpposite and showOpposite)) and NewLocationContribution(seen, vendor, rollup) then
                        if not continentCounts[continentMapID] then
                            local mapInfo = C_Map.GetMapInfo(continentMapID)
                            continentCounts[continentMapID] = {
                                continentName = mapInfo and mapInfo.name or "Unknown",
                                vendorCount = 0,
                                uncollectedCount = 0,
                                unknownCount = 0,
                                oppositeFactionCount = 0,
                                collectedItems = 0,
                                totalItems = 0,
                                lockedItems = 0,
                                unverifiedItems = 0,
                                unobtainableItems = 0,
                                excludedItems = 0,
                            }
                        end

                        -- Direct stats lookup is intentional in this hot path.
                        -- Vendor validity is already gated above in this loop.
                        local stats = GetVendorStats(vendor, sourceFilter)

                        -- Gate vendor-context counters on filter contribution
                        -- (see GetZoneVendorCounts for rationale; same behavior at
                        -- continent scope).
                        if (stats.total or 0) > 0 then
                            continentCounts[continentMapID].vendorCount = continentCounts[continentMapID].vendorCount + 1

                            if isOpposite then
                                continentCounts[continentMapID].oppositeFactionCount = continentCounts[continentMapID].oppositeFactionCount + 1
                            end

                            local hasUncollectedState = stats.hasUncollectedState
                            if hasUncollectedState == true then
                                continentCounts[continentMapID].uncollectedCount = continentCounts[continentMapID].uncollectedCount + 1
                            elseif hasUncollectedState == "unknown" then
                                continentCounts[continentMapID].unknownCount = continentCounts[continentMapID].unknownCount + 1
                            end
                            -- false means all collected, don't increment uncollected/unknown.

                            continentCounts[continentMapID].collectedItems = continentCounts[continentMapID].collectedItems + (stats.collected or 0)
                            continentCounts[continentMapID].totalItems = continentCounts[continentMapID].totalItems + (stats.total or 0)
                            continentCounts[continentMapID].lockedItems = continentCounts[continentMapID].lockedItems + (stats.locked or 0)
                            continentCounts[continentMapID].unverifiedItems = continentCounts[continentMapID].unverifiedItems + (stats.unverified or 0)
                            continentCounts[continentMapID].unobtainableItems = continentCounts[continentMapID].unobtainableItems + (stats.unobtainable or 0)
                            continentCounts[continentMapID].excludedItems = continentCounts[continentMapID].excludedItems + (stats.excluded or 0)
                        end
                    end
                end
            end
        end
    end

    -- Roll child continent counts into their parent: Argus into Broken Isles,
    -- Quel'Thalas into Eastern Kingdoms.
    for srcID, destID in pairs(BadgeCalculation.continentMergesInto) do
        RollContinentCountsInto(continentCounts, srcID, destID)
    end
    for srcID, destID in pairs(BadgeCalculation.continentZoneBadgesOnParent) do
        RollContinentCountsInto(continentCounts, srcID, destID)
    end

    cachedContinentBadges[cacheKey] = continentCounts
    return continentCounts
end

local ZONE_LIST_SUM_FIELDS = {
    "vendorCount", "uncollectedCount", "unknownCount", "oppositeFactionCount",
    "collectedItems", "totalItems", "lockedItems", "unverifiedItems",
    "unobtainableItems", "excludedItems",
}

-- One zone-list entry for a whole continent: the sum of its zone entries, in
-- the same shape, so it totals what that continent's own panel shows.
local function SumContinentZoneCounts(continentMapID, zoneCounts)
    local mapInfo = C_Map.GetMapInfo(continentMapID)
    local entry = { zoneName = mapInfo and mapInfo.name or "Unknown", isContinent = true }
    for _, field in ipairs(ZONE_LIST_SUM_FIELDS) do
        entry[field] = 0
    end
    for _, zoneData in pairs(zoneCounts) do
        for _, field in ipairs(ZONE_LIST_SUM_FIELDS) do
            entry[field] = entry[field] + (zoneData[field] or 0)
        end
    end
    return entry
end

-- Side-panel list for a continent: its own zones plus one entry, keyed by the
-- continent's map ID, for each continent whose zone badges roll onto it
-- (Quel'Thalas under Eastern Kingdoms). A rolled-in continent with no vendors
-- under the filter has no entry. Argus (continentMergesInto) is deliberately
-- not listed: its map has not been confirmed to open as a continent view.
function BadgeCalculation:GetContinentZoneListCounts(continentMapID, sourceFilter)
    local list = {}
    for zoneMapID, zoneData in pairs(self:GetZoneVendorCounts(continentMapID, sourceFilter)) do
        list[zoneMapID] = zoneData
    end
    for srcID, destID in pairs(self.continentZoneBadgesOnParent) do
        if destID == continentMapID then
            local entry = SumContinentZoneCounts(srcID, self:GetZoneVendorCounts(srcID, sourceFilter))
            if entry.vendorCount > 0 then
                list[srcID] = entry
            end
        end
    end
    return list
end

-------------------------------------------------------------------------------
-- Map Center Helpers (delegated to MapPinProvider)
-------------------------------------------------------------------------------

BadgeCalculation.excludedContinents = MPP.excludedContinents
BadgeCalculation.continentMergesInto = MPP.continentMergesInto
BadgeCalculation.continentZoneBadgesOnParent = MPP.continentZoneBadgesOnParent
BadgeCalculation.continentZoneBadgeExclusionsOnParent = MPP.continentZoneBadgeExclusionsOnParent
BadgeCalculation.offWorldContinentPositions = MPP.offWorldContinentPositions
BadgeCalculation.manualZoneCenters = MPP.manualZoneCenters
BadgeCalculation.zoneNotes = MPP.zoneNotes

function BadgeCalculation:GetContinentCenterOnWorldMap(continentMapID)
    return MPP:GetContinentCenterOnWorldMap(continentMapID)
end

function BadgeCalculation:GetZoneCenterOnMap(zoneMapID, parentMapID)
    return MPP:GetZoneCenterOnMap(zoneMapID, parentMapID)
end

-------------------------------------------------------------------------------
-- Background Vendor-Stats Pre-Warm
--
-- GetContinentVendorCounts/GetZoneVendorCounts (below) each iterate the FULL
-- vendor DB (~220 vendors) through GetVendorStats. That accessor is cached
-- per (npcID|sourceFilter|dateStamp), but normal zone-level play only ever
-- warms the vendors in the CURRENTLY VIEWED zone — so a player's first
-- World/Continent map visit pays every OTHER vendor's cold GetVendorStats
-- (and its per-item GetItemPresentation calls underneath) synchronously, in
-- one frame. That's the diagnosed >500ms freeze. Cache wipes (UPDATE_FACTION
-- -> SOURCE_CACHES_INVALIDATED -> InvalidateAllCaches) make this recur
-- through a session, not just pay once.
--
-- Fix: proactively rebuild vendorStatsCache in the background, batched so
-- it never lands on one user-facing frame — the same idiom CatalogScanner
-- uses for its own full-catalog scan (ITEMS_PER_BATCH slice + C_Timer.After
-- between batches, Modules/CatalogScanner.lua:ScanFullCatalog). By the time
-- a player actually opens World/Continent, the cache is already warm and
-- GetContinentVendorCounts/GetZoneVendorCounts pay only cache hits. This
-- calls the exact same GetVendorStats accessor every other consumer already
-- uses — zone-level browsing (the hot normal-play path) is untouched, it
-- doesn't go anywhere near this code.
--
-- The cold-data lesson from the catalog scanner applies here, and matters MORE:
-- warming with cold ownership/requirement data wouldn't just waste API calls
-- like a cold scan does, it would CACHE wrong (understated) collected/locked
-- counts that then persist until the next invalidation. But that lesson is
-- about the SCANNER's own live C_HousingCatalog reads going out cold — badge
-- computation itself is cache-only (GetItemPresentation's
-- badge context sets cacheOnlyOwnership/skipBestSourceProbe, zero live calls).
-- So this gates on HA.CatalogStore:HasPersistedData() instead of
-- HA.CatalogScanner:IsWarm() — HasPersistedData is true as soon as the
-- persistent ownership cache is bound AND non-empty, which is all a
-- cache-only computation needs; IsWarm additionally promises a live scan
-- happened THIS session, which this pass was blocking on for no reason a
-- cold player could ever satisfy (never warm behind an
-- unlatchable gate). A fresh install (bound but empty) still fails this
-- gate on purpose — honest "..." beats a confident wrong 0/N.
-------------------------------------------------------------------------------

-- Time-boxed, not count-boxed. A fixed vendor-per-batch
-- count (the old WARMUP_VENDORS_PER_BATCH = 10) spiked to 228.91ms on its
-- own because some vendors cost far more than others
-- (per-item GetItemPresentation loops of very different sizes) -- a FIXED
-- COUNT has no relationship to how long that count actually takes. Checked
-- via GetTimePreciseSec() (never debugprofilestop -- absent from this repo)
-- inside the batch loop below.
local WARMUP_BATCH_TIME_MS = 4
local WARMUP_BATCH_DELAY = 0.02
-- While the player is in combat, batches don't run — they reschedule
-- at this interval until combat drops. Cheap poll (one timer + one C call
-- per second) versus cold requirement evaluation landing on combat frames.
local WARMUP_COMBAT_RETRY_DELAY = 1.0

local warmupInProgress = false
-- A wipe arriving mid-pass must not be
-- silently dropped by the reentrancy guard — that left vendors already
-- wiped-but-not-yet-reprocessed permanently missing from vendorStatsCache
-- until the NEXT invalidation, so a future World/Continent open paid
-- roughly half the freeze again, silently. This flag makes the guard
-- COALESCE the dropped request into "run one more full pass when the
-- current one finishes" instead of discarding it. Writes are never stale
-- (GetVendorStats recomputes live at call time) — this
-- fixes coverage, not staleness; the rerun keeps it that way by always
-- being a full pass, never a partial resume from a stale index.
local warmupPendingRerun = false

-- RequestVendorStatsPrewarm is forward-declared near vendorStatsCache above
-- (BadgeCalculation:InvalidateAllCaches, defined further up the file, calls
-- it) — assigned below, after StartPrewarmPass exists for it to reference.

-- Partitions the vendor list current-zone-first /
-- current-continent-next / everything else last, so the pass warms whatever
-- the player can actually open first. One VF.GetBestVendorCoordinates +
-- GetContinentForZone per vendor -- the same per-vendor cost
-- GetZoneVendorCounts/GetContinentVendorCounts already pay, just run once
-- here to establish order instead of the arbitrary VendorData table order.
-- Called from inside the first ProcessBatch tick only (see below) — never
-- from StartPrewarmPass's own caller frame.
local function BuildZoneFirstVendorOrder(allVendors)
    local playerMapID = C_Map.GetBestMapForUnit("player")
    local playerContinent = playerMapID and BadgeCalculation.GetContinentForZone(playerMapID)

    local zoneFirst, continentFirst, rest = {}, {}, {}
    for _, vendor in ipairs(allVendors) do
        local _, zoneMapID = VF.GetBestVendorCoordinates(vendor)
        if playerMapID and zoneMapID == playerMapID then
            zoneFirst[#zoneFirst + 1] = vendor
        elseif playerContinent and zoneMapID
                and BadgeCalculation.GetContinentForZone(zoneMapID) == playerContinent then
            continentFirst[#continentFirst + 1] = vendor
        else
            rest[#rest + 1] = vendor
        end
    end

    local ordered = {}
    for _, list in ipairs({ zoneFirst, continentFirst, rest }) do
        for _, vendor in ipairs(list) do
            ordered[#ordered + 1] = vendor
        end
    end
    return ordered
end

local function StartPrewarmPass()
    if not HA.CatalogStore or not HA.CatalogStore.HasPersistedData or not HA.CatalogStore:HasPersistedData() then
        return
    end

    if not HA.VendorData or not HA.VendorData.GetAllVendors then return end
    local allVendors = HA.VendorData:GetAllVendors()
    local totalVendors = #allVendors
    if totalVendors == 0 then return end

    warmupInProgress = true
    -- The generation this pass' warmed vendors belong to (see the aggregate
    -- gate below). Read once here, never updated mid-pass: a pass that no
    -- longer matches the live generation is a pass whose work has been wiped
    -- out from under it, and it restarts rather than catching up.
    local passGeneration = vendorStatsCacheGeneration
    local currentIndex = 1
    -- Built lazily on the FIRST batch tick below.
    local orderedVendors = nil

    -- Resumable per-vendor item slice state, so a single vendor's
    -- item list can be interrupted mid-vendor by the same time-box that
    -- already interrupts the loop between vendors. All nil when not
    -- currently mid-vendor.
    local itemCursor, itemAccum, itemOrderedIDs = nil, nil, nil
    local itemVendorNpcID, itemVendorKey, itemGeneration = nil, nil, nil

    -- After the vendor-stats loop below finishes, the SAME
    -- pass (never ahead of it) warms the badge-aggregate
    -- caches the vendor loop never touches. GetZoneVendorCounts/
    -- GetContinentVendorCounts are what the zoom-sweep capture
    -- found cold at up to 188.64ms.
    local continentList = nil
    local continentIndex = 1
    local continentTotalsWarmed = false

    local function ProcessBatch()
        -- Never run a warm-up batch during combat — whatever event
        -- triggered this pass (a verified reputation flip, a decor drop
        -- firing OWNERSHIP_UPDATED, a scan), cold requirement evaluation
        -- must not land on combat frames. Reschedule until combat drops;
        -- the player can't consume badge stats mid-fight anyway.
        if _G.InCombatLockdown() then
            C_Timer.After(WARMUP_COMBAT_RETRY_DELAY, ProcessBatch)
            return
        end

        if currentIndex <= totalVendors then
            -- The batch start index (not a vendor count) is the Measure
            -- workload — under time-boxing, how many vendors this tick will
            -- process isn't knowable before the loop runs (that's the whole
            -- point of time-boxing over count-boxing), but the starting
            -- position already known here costs nothing extra to report.
            -- Measure's callback is pcall itself (not a wrapper closure
            -- around it), so this stays the original `ok = pcall(fn)` shape.
            local batchStartIndex = currentIndex
            -- Perf: how many vendors THIS tick actually finished (finalized
            -- into vendorStatsCache, or marked UNKNOWN_VENDOR_STATS) -- not
            -- how many the loop merely stepped past (already-warm skips) or
            -- accumulated an item into mid-vendor. Gates the fire below so a
            -- tick that made zero new-completion progress (e.g. a mid-vendor
            -- time-box break, or a run of already-warmed skips) doesn't make
            -- PinFrameFactory's listener walk every rendered pin for nothing.
            local completedThisTick = 0
            -- pcall so a mid-batch error degrades to "this pass aborted" — an
            -- unguarded error would kill the timer chain with warmupInProgress
            -- stuck true, silently disabling prewarm for the rest of the
            -- session (every future trigger would coalesce into a rerun that
            -- never comes).
            local ok = HA.PerformanceTrace:Measure("badge_prewarm", batchStartIndex, pcall, function()
                if not orderedVendors then
                    -- Moved inside this Measure/pcall
                    -- boundary (previously unmeasured and unguarded) so a
                    -- slow or erroring partition shows up in the SAME
                    -- badge_prewarm record class and degrades the pass the
                    -- same way a bad vendor batch does, instead of running
                    -- outside pcall's protection. NOT split across ticks:
                    -- doing so would mean carrying zoneFirst/continentFirst/
                    -- rest accumulators plus their own cursor alongside the
                    -- vendor-loop's currentIndex across ticks — a second
                    -- parallel state machine for a step that runs exactly
                    -- ONCE per pass and costs one VF.GetBestVendorCoordinates
                    -- + GetContinentForZone call per vendor, the same
                    -- per-vendor cost the aggregate builders below already
                    -- pay unmeasured. Kept whole; still inside the boundary
                    -- so it is measured and pcall-protected either way.
                    orderedVendors = BuildZoneFirstVendorOrder(allVendors)
                end

                -- "all" — GetVendorStats'/BuildVendorStats' internal
                -- per-item presentation loop runs unconditionally regardless
                -- of sourceFilter (filtering only affects downstream
                -- aggregation, not which items get a presentation lookup) —
                -- warming "all" already populates the expensive per-item
                -- requirement-eval cache for every source-filter value, not
                -- just "all" itself. One pass covers every filter a badge
                -- consumer might later request.
                local budgetStart = _G.GetTimePreciseSec()
                while currentIndex <= totalVendors do
                    local vendor = orderedVendors[currentIndex]
                    local vendorNpcID = vendor and vendor.npcID

                    if itemVendorNpcID ~= vendorNpcID then
                        -- Moved to a different vendor slot than whatever slice state (if
                        -- any) was tracking -- rebuild the cache key once for it instead
                        -- of on every item (BuildVendorFilterCacheKey is a string concat +
                        -- a date-stamp lookup; npcID doesn't change while mid-vendor, so
                        -- paying that cost per-item was wasted work in the first draft).
                        -- This also self-cleans stale slice state left over from a vendor
                        -- a live caller warmed out from under the slicer (see below).
                        itemVendorNpcID = vendorNpcID
                        itemVendorKey = vendorNpcID and BuildVendorFilterCacheKey(vendor, "all")
                        itemCursor, itemAccum, itemOrderedIDs = nil, nil, nil
                    end

                    if not itemVendorKey or vendorStatsCache[itemVendorKey] then
                        -- Invalid vendor, or already warmed (by a live caller, or a prior
                        -- resumed slice) -- nothing to do, advance.
                        currentIndex = currentIndex + 1
                    else
                        if not itemCursor or itemGeneration ~= vendorStatsCacheGeneration then
                            -- (Re)start this vendor's item slice fresh. Also catches
                            -- mid-slice invalidation: a generation mismatch discards
                            -- whatever was accumulated and restarts from item 1, so a
                            -- partial never blends pre/post-invalidation item state.
                            local orderedItemIDs
                            if HA.VendorData and HA.VendorData.GetMergedItemSet then
                                local _, ids = HA.VendorData:GetMergedItemSet(vendor, true)
                                orderedItemIDs = ids
                            end
                            itemOrderedIDs = orderedItemIDs or {}
                            itemAccum = NewVendorStatsAccum()
                            itemCursor = 1
                            itemGeneration = vendorStatsCacheGeneration
                        end

                        if #itemOrderedIDs == 0 then
                            vendorStatsCache[itemVendorKey] = UNKNOWN_VENDOR_STATS
                            currentIndex = currentIndex + 1
                            completedThisTick = completedThisTick + 1
                        else
                            AccumulateVendorItem(itemAccum, itemOrderedIDs[itemCursor], vendor, "all")
                            itemCursor = itemCursor + 1
                            if itemCursor > #itemOrderedIDs then
                                -- Finished every item for this vendor -- finalize, cache, advance.
                                vendorStatsCache[itemVendorKey] = FinalizeVendorStatsAccum(itemAccum)
                                currentIndex = currentIndex + 1
                                completedThisTick = completedThisTick + 1
                            end
                            -- else: still mid-vendor -- currentIndex stays put, itemCursor
                            -- carries forward; the while loop's own re-entry picks up this
                            -- same vendor next iteration and re-checks the generation
                            -- guard above.
                        end
                    end
                    if (_G.GetTimePreciseSec() - budgetStart) * 1000 >= WARMUP_BATCH_TIME_MS then
                        break
                    end
                end
            end)
            if not ok then
                warmupInProgress = false
                warmupPendingRerun = false
                return
            end
            -- Batch-level fire (not per-vendor, not once per
            -- whole pass) — PinFrameFactory's listener walks currently
            -- rendered vendor pins and re-runs RefreshVendorPinCount on
            -- whichever are still flagged hsStatsPending.
            --
            -- Perf: mid-loop ticks only fire when they actually finished at
            -- least one vendor -- a tick that made zero new-completion
            -- progress has nothing new for the listener to find.
            --
            -- CRITICAL: the tick that ENDS the vendor loop
            -- (currentIndex crosses past the last vendor) must fire
            -- unconditionally, even if it completed nothing itself. A pass
            -- can end on pure skips -- e.g. the pending pin's own self-heal
            -- requests this exact pass, and inside the debounce window a
            -- live caller (a side-panel query, any GetVendorStats call)
            -- warms that same vendor first; every vendor this pass then
            -- touches is already cached, so completedThisTick stays 0 for
            -- the whole loop. HS_VENDOR_STATS_WARMED is the pending pin's
            -- only non-render wake-up, so a pass that never fires leaves its
            -- own "..." placeholder stuck forever. By loop end every
            -- vendor a live caller warmed mid-pass is warm in the cache, so
            -- the end-of-loop fire still heals every such pin -- this costs
            -- exactly one extra fire per pass, not one per tick.
            local vendorLoopEnded = currentIndex > totalVendors
            if HA.Events and (completedThisTick > 0 or vendorLoopEnded) then
                HA.Events:Fire("HS_VENDOR_STATS_WARMED")
            end
            C_Timer.After(WARMUP_BATCH_DELAY, ProcessBatch)
            return
        end

        -- Vendor-stats loop is done. Each
        -- aggregate call below is an ATOMIC batch unit — the time-box is
        -- BETWEEN calls (one call per tick), never inside one.

        -- ...which is exactly why they must not run against a cache that was
        -- wiped mid-pass. The vendor loop above never revisits vendors behind
        -- its cursor, so after a wipe every vendor it already warmed is cold
        -- again — and an aggregate re-walks ALL of them inside one atomic,
        -- un-timeboxed call, recomputing that whole cold prefix in a single
        -- frame. Skip the remaining aggregate ticks instead and let the rerun
        -- below redo the pass from a consistent cache. Re-evaluated on every
        -- post-loop tick (ProcessBatch re-enters here per tick), so this
        -- guards EACH aggregate tick, not just the first.
        local staleMidPass = warmupPendingRerun or vendorStatsCacheGeneration ~= passGeneration

        if not staleMidPass then
            if not continentList then
                continentList = {}
                for continentMapID in pairs(Constants.ContinentNames) do
                    if not MPP.excludedContinents[continentMapID] then
                        continentList[#continentList + 1] = continentMapID
                    end
                end
            end

            if not continentTotalsWarmed then
                continentTotalsWarmed = true
                local ok = HA.PerformanceTrace:Measure("badge_prewarm", "continent_totals", pcall, function()
                    BadgeCalculation:GetContinentVendorCounts("all")
                end)
                if not ok then
                    warmupInProgress = false
                    warmupPendingRerun = false
                    return
                end
                C_Timer.After(WARMUP_BATCH_DELAY, ProcessBatch)
                return
            end

            if continentIndex <= #continentList then
                local continentMapID = continentList[continentIndex]
                continentIndex = continentIndex + 1
                local ok = HA.PerformanceTrace:Measure("badge_prewarm", continentMapID, pcall, function()
                    BadgeCalculation:GetZoneVendorCounts(continentMapID, "all")
                end)
                if not ok then
                    warmupInProgress = false
                    warmupPendingRerun = false
                    return
                end
                if continentIndex <= #continentList then
                    C_Timer.After(WARMUP_BATCH_DELAY, ProcessBatch)
                    return
                end
            end
        end

        warmupInProgress = false
        -- staleMidPass reruns even when warmupPendingRerun is still false:
        -- the generation moves the instant a wipe lands, but the flag is only
        -- set a debounce interval later (and InvalidateVendorCache bumps the
        -- generation without requesting a prewarm at all). Without this the
        -- skipped aggregates would simply never be warmed by this pass.
        if staleMidPass or warmupPendingRerun then
            -- A wipe landed while this pass was running — rerun a FULL
            -- fresh pass (not a resume) so nothing processed before
            -- that wipe is left stale-cached, and nothing after it is
            -- left missing. Full pass includes re-partitioning vendors and
            -- re-warming aggregates, same as the first run.
            warmupPendingRerun = false
            StartPrewarmPass()
        else
            -- A clean, nothing-pending pass end is the one reliable
            -- point where every vendor's source/vendor-item lookups have run
            -- -- flush the two eviction-capped memos here so a session that
            -- never organically hits the 512/64 caps still gets relief.
            if HA.SourceManager and HA.SourceManager.InvalidateSourcesMemo then
                HA.SourceManager:InvalidateSourcesMemo()
            end
            if HA.VendorData and HA.VendorData.InvalidateVendorItemsMemo then
                HA.VendorData:InvalidateVendorItemsMemo()
            end
        end
    end

    -- Batch 1 must not run synchronously in
    -- the caller's frame either (it was — ~45ms of cold requirement evals
    -- injected directly into the SOURCE_CACHES_INVALIDATED dispatch frame
    -- and the login ticker's tick). Defer it exactly like batches 2+ so
    -- NO batch ever runs inline with a trigger.
    C_Timer.After(WARMUP_BATCH_DELAY, ProcessBatch)
end

local function TryStartPrewarmPass()
    if warmupInProgress then
        -- Reentrancy: coalesce into a rerun rather than dropping the
        -- request — see warmupPendingRerun above.
        warmupPendingRerun = true
        return
    end
    StartPrewarmPass()
end

-- Trigger-level cancel-and-restart debounce,
-- same discipline as HomesteadWorldMapProvider's RequestSettledRefresh —
-- a burst of calls (rapid rep ticks each invalidating, multiple wipe paths
-- firing close together) now schedules exactly ONE prewarm attempt after
-- the burst settles, instead of one attempt per call.
local WARMUP_TRIGGER_DEBOUNCE = 1.0
local warmupTriggerTimer = nil

RequestVendorStatsPrewarm = function(_reason)
    if warmupTriggerTimer then
        warmupTriggerTimer:Cancel()
    end
    warmupTriggerTimer = C_Timer.NewTimer(WARMUP_TRIGGER_DEBOUNCE, function()
        warmupTriggerTimer = nil
        TryStartPrewarmPass()
    end)
end

-- Public self-heal entry point for the deferred-fill
-- path (PinFrameFactory:RefreshVendorPinCount, on a double cache miss) —
-- thin wrapper over the same debounced trigger every other caller already
-- uses, nothing else. Safe to call from a render-path double miss because
-- RequestVendorStatsPrewarm's own 1s debounce (above) absorbs repeats.
function BadgeCalculation:RequestPrewarm(reason)
    RequestVendorStatsPrewarm(reason)
end

-- Login trigger: poll HA.CatalogStore:HasPersistedData() (a
-- cheap boolean read, not a new event registration) once a second until it
-- flips true, request the pre-warm pass (through the same debounced entry
-- point as every other trigger), then cancel — self-terminating, no leaked
-- ticker. Bounded at 60 polls (~60s) so a session where the persistent cache
-- genuinely never has anything in it doesn't poll forever.
local loginWarmupTicker = nil
local loginWarmupPolls = 0
local LOGIN_WARMUP_MAX_POLLS = 60

loginWarmupTicker = C_Timer.NewTicker(1, function()
    loginWarmupPolls = loginWarmupPolls + 1
    if HA.CatalogStore and HA.CatalogStore.HasPersistedData and HA.CatalogStore:HasPersistedData() then
        loginWarmupTicker:Cancel()
        RequestVendorStatsPrewarm("login")
    elseif loginWarmupPolls >= LOGIN_WARMUP_MAX_POLLS then
        loginWarmupTicker:Cancel()
    end
end)

-------------------------------------------------------------------------------
-- Event-Driven Cache Invalidation
-------------------------------------------------------------------------------

if HA.Events then
    HA.Events:RegisterCallback("SOURCE_CACHES_INVALIDATED", function()
        BadgeCalculation:InvalidateAllCaches()
    end)

    -- An Endeavor vendor's wares read as not selling until the running theme is known, and the stats keep
    -- the can-get candidates found at build time, so they are rebuilt when the theme changes.
    HA.Events:RegisterCallback("ACTIVE_ENDEAVOR_CHANGED", function()
        BadgeCalculation:InvalidateAllCaches()
    end)

    -- Listens for CatalogScanner's two true-warm one-shots
    -- (no existing chain reliably re-fires on that exact
    -- edge). This FILLS the gap on the cold->warm transition specifically;
    -- it does not replace SOURCE_CACHES_INVALIDATED above as the source of
    -- ongoing freshness — later ownership changes still flow through that
    -- chain's own OWNERSHIP_UPDATED-driven invalidation, same as before
    -- this latch existed. Runs the same debounced trigger every other caller uses.
    HA.Events:RegisterCallback("HS_CATALOG_TRUE_WARM", function()
        RequestVendorStatsPrewarm("true_warm_latch")
    end)
end
