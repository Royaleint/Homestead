-- review-gate: code
--[[
    Homestead - CatalogStore
    Canonical per-item state store for housing decor items

    Single source of truth for item ownership, metadata, sources, and requirements.
    All writes go through this module. Read API provides cache-only and fresh paths.

    catalogItems is the canonical ownership store.
    Saved isOwned only moves false -> true, with two exceptions: ClearAll (/hs clearcache) resets every
    mark, and CheckOldMarks removes marks older versions saved that the game does not report.

    Event contract:
      _save()            — internal table merge, NEVER fires events
      SetOwned()         — _save() + OWNERSHIP_UPDATED (only if newly owned)
      SetSources()       — _save() + CATALOG_ITEM_UPDATED
      SetRequirements()  — _save() + CATALOG_ITEM_UPDATED
      Save()             — _save() + CATALOG_ITEM_UPDATED
      OWNERSHIP_UPDATED carries the items changed in that dispatch when the change names them, else nothing;
      TakeOwnershipChanges() hands a listener the items changed since the last drain and starts the next set.

    Batch mode (BeginBatch/EndBatch):
      All per-item events suppressed. EndBatch fires one of each if needed.
]]

local _, HA = ...
local excludedDecorItems = HA.Constants and HA.Constants.ExcludedDecorItems or {}

-- existing idiom for reaching Foundry from a Homestead module
-- (core.lua:14, UI/MapSidePanel.lua:18, UI/OptionsFrame.lua:11). F is never
-- nil here: Core/core.lua:14-17 errors at load if Foundry is absent, and
-- core.lua (Homestead.toc:33) loads before this file (Homestead.toc:43).
local F = _G.Foundry_1_0

local CatalogStore = {}
HA.CatalogStore = CatalogStore

-- Local references
local pairs = pairs
local time = time
local type = type
local tostring = tostring
local pcall = pcall

-- Internal state
local ci = nil              -- shorthand for db.global.catalogItems (set on Initialize)
-- decorID → itemID pairs that differ from HA.DecorMapping (saved records only;
-- the static map itself is read directly, see GetItemIDFromDecorID)
local decorOverlay = {}
local itemIDToDecor = {}    -- forward index: itemID → decorID (for byRecordID fallback probes)
local roomToItemID = {}     -- reverse index: roomRecordID -> itemID (static RoomMapping only)
local itemIDToRoom = {}     -- forward index: itemID -> roomRecordID
-- Enum.HousingCatalogEntryType.Room. A literal, like the existing `1` at the
-- decor call sites: the Enum table is not read at file scope.
local ENTRY_TYPE_ROOM = 2
local ownedCount = 0        -- cached count of owned items (raised by SetOwned, lowered by CheckOldMarks, reset by ClearAll)
-- nesting depth for BeginBatch/EndBatch, not a boolean. Two
-- independent callers can hold a batch open at once (CatalogScanner's scan
-- and ProfessionOverlay's reconcile pass, Overlay/ProfessionOverlay.lua:334-357)
-- — a plain boolean let the inner EndBatch prematurely clear batchMode and
-- fire the outer batch's suppressed events early. Suppression is active
-- whenever batchDepth > 0; the transition fire + flag-clear happens only
-- when depth returns to zero (outermost EndBatch).
local batchDepth = 0
local batchOwnershipChanged = false
local batchDataChanged = false
local negativeGeneration = 0  -- bumped on SetOwned/ClearAll to bust negative cache

-- session-only "confirmed not decor" cache for CatalogStore:IsDecorItem.
-- Positive results never need this (a positive is trustworthy at any time);
-- this only holds itemIDs a live, warm probe has confirmed are NOT decor, so
-- repeat overlay refreshes for the same non-decor bag/bank slot skip the API
-- call. Never persisted, and busted on any negativeGeneration bump (see
-- IsDecorItem) so a snapshot verdict can't outlive the catalog scan that
-- would revise it.
local identityNegativeCache = {}
local identityNegativeCacheGen = -1

-- session-only positive-identity memo for the same probe. Covers the
-- rare decor item that is in the live catalog but absent from both ci and the
-- static DecorMapping index (new-patch item before the mapping regenerates) —
-- without this it would re-probe the API on every refresh. A positive identity
-- is trustworthy at any temperature and never revoked, so no generation bust.
local identityPositiveCache = {}

-- session memo for GetHousingSubclass. An item's class/subclass is a
-- fixed property of the item record, so unlike the identity caches above this
-- one needs no generation bust — a resolved verdict is never revised.
-- One table rather than the positive/negative pair used above, because both
-- verdicts are equally permanent and there is no negative to expire: values
-- are the subclass number, or false for "resolved, not a housing item".
-- An unresolved probe (GetItemInfoInstant's documented MayReturnNothing) is
-- deliberately NOT memoized, so a malformed itemID re-probes instead of
-- freezing a non-answer for the session.
local housingSubclassCache = {}

-- Session-only: itemIDs the last trusted catalog scan found no entry for, so the game reports no
-- ownership for them. Never saved; any read that finds an entry clears its item, and ClearAll empties it.
-- These items count toward no total, so every change to the set is an ownership change for the caches.
local unreported = {}
local clearFirePending = false

-- Session-only ownership delta tracking, split between two bounded accumulators:
--   1. Per-event payload (eventSet/eventCount/eventAll): items changed in the upcoming OWNERSHIP_UPDATED
--      dispatch, consumed on every dispatch so zero-drainer sessions always receive precise event payloads
--      and never latch eventAll across dispatches.
--   2. Drain accumulator (drainSet/drainCount/drainAll): items changed since TakeOwnershipChanges() was last
--      called, capped at CHANGED_CAP and preserving unknown/all invalidations (unreported set, ClearAll, cap)
--      until drained.
local CHANGED_CAP = 256
local eventSet, eventCount, eventAll = {}, 0, false
local drainSet, drainCount, drainAll = {}, 0, false

local function NoteInto(itemID, set, count, all)
    if all then return set, count, true end
    if itemID then
        if set[itemID] then return set, count, false end
        set[itemID], count = true, count + 1
        if count <= CHANGED_CAP then return set, count, false end
    end
    return {}, 0, true
end

local function NoteChanged(itemID)
    eventSet, eventCount, eventAll = NoteInto(itemID, eventSet, eventCount, eventAll)
    drainSet, drainCount, drainAll = NoteInto(itemID, drainSet, drainCount, drainAll)
end

-- What OWNERSHIP_UPDATED carries: the changed items for this dispatch, nil when not known item by item.
-- Resets the per-event accumulator for the next dispatch.
local function ChangedItems()
    local items = not eventAll and eventCount > 0 and eventSet or nil
    eventSet, eventCount, eventAll = {}, 0, false
    return items
end

-- The items whose ownership changed since the last call, or nil when that is not known item by item (a change of
-- the unreported set, ClearAll, a long run of changes, or an update that named none). Starts the next set.
function CatalogStore:TakeOwnershipChanges()
    local items = not drainAll and drainCount > 0 and drainSet or nil
    drainSet, drainCount, drainAll = {}, 0, false
    return items
end

-------------------------------------------------------------------------------
-- Internal: Table Merge (no events, no side effects beyond storage)
-------------------------------------------------------------------------------

local function _save(itemID, fields)
    if not ci or not itemID or excludedDecorItems[itemID] then return end

    local record = ci[itemID]
    if not record then
        record = {}
        ci[itemID] = record
    end

    -- Merge fields into existing record
    for k, v in pairs(fields) do
        record[k] = v
    end

    -- Update decor index (both directions) if decorID present. The forward
    -- overlay keeps only pairs the static map does not already give; a
    -- static-agreeing save clears a stale overlay entry.
    local decorID = fields.decorID
    if decorID and decorID ~= 0 then
        itemIDToDecor[itemID] = decorID
        if HA.DecorMapping and HA.DecorMapping[decorID] == itemID then
            decorOverlay[decorID] = nil
        else
            decorOverlay[decorID] = itemID
        end
    end
end

-------------------------------------------------------------------------------
-- Write API
-------------------------------------------------------------------------------

-- Mark an item as owned.
-- Fires OWNERSHIP_UPDATED only if newly owned (not on repeated calls).
function CatalogStore:SetOwned(itemID, name, decorID)
    if not ci or not itemID or excludedDecorItems[itemID] then return end

    local record = ci[itemID]
    local wasOwned = record and record.isOwned

    local now = time()
    local fields = {
        isOwned = true,
        name = name or (record and record.name),
        lastSeen = now,
    }
    if decorID then
        fields.decorID = decorID
    end
    if not wasOwned then
        fields.firstSeen = now
    end

    _save(itemID, fields)

    -- Bump negative cache generation and owned counter on new ownership
    if not wasOwned then
        negativeGeneration = negativeGeneration + 1
        ownedCount = ownedCount + 1
    end

    -- Fire event (or defer in batch mode)
    if not wasOwned then
        NoteChanged(itemID)
        if batchDepth > 0 then
            batchOwnershipChanged = true
        elseif HA.Events then
            HA.Events:Fire("OWNERSHIP_UPDATED", ChangedItems())
        else
            ChangedItems()
        end
    end
end

-- Store parsed source data for an item. catalogItems is the single
-- owner of parsed-source data. db.global.parsedSources now stores
-- ONLY the sourceHash/lastParsed stamp SourceTextScanner's change-detection
-- needs — the full `sources` payload used to be written to BOTH tables on
-- every parse, roughly doubling the bytes for source data.
-- rawSourceText is optional and dev-only (used by a dev-addon source export
-- diagnostic) — SourceTextScanner passes it only when HA.DevAddon is loaded,
-- so it never affects a normal player's SavedVariables size.
-- A record's parsed sources and requirements feed SourceManager's merged
-- requirement lists. Its memo of those lists is wiped here, at the write, and
-- not from CATALOG_ITEM_UPDATED: inside a batch that event waits for EndBatch
-- and comes after OWNERSHIP_UPDATED, so a reader in between would get the
-- list from before the write.
-- sourcesItemID: the item whose parsed sources were written, if any. Its
-- memoized source list reads them (a vendor row's parsed price), so it goes
-- too.
local function WipeRequirementLists(sourcesItemID)
    local SourceManager = HA.SourceManager
    if SourceManager and SourceManager.InvalidateRequirementsCache then
        SourceManager:InvalidateRequirementsCache()
    end
    if sourcesItemID and SourceManager and SourceManager.InvalidateSourcesFor then
        SourceManager:InvalidateSourcesFor(sourcesItemID)
    end
end

function CatalogStore:SetSources(itemID, sources, rawSourceText)
    if not ci or not itemID or excludedDecorItems[itemID] then return end

    _save(itemID, {
        sources = sources,
        rawSourceText = rawSourceText,
    })
    WipeRequirementLists(itemID)

    if batchDepth > 0 then
        batchDataChanged = true
    elseif HA.Events then
        HA.Events:Fire("CATALOG_ITEM_UPDATED")
    end
end

-- Store requirements for an item (item-level "best-known")
function CatalogStore:SetRequirements(itemID, requirements)
    if not ci or not itemID or excludedDecorItems[itemID] then return end

    _save(itemID, {
        requirements = requirements,
    })
    WipeRequirementLists()

    if batchDepth > 0 then
        batchDataChanged = true
    elseif HA.Events then
        HA.Events:Fire("CATALOG_ITEM_UPDATED")
    end
end

-- General-purpose save (catch-all for metadata fields)
function CatalogStore:Save(itemID, fields)
    if not ci or not itemID or not fields or excludedDecorItems[itemID] then return end

    _save(itemID, fields)
    if fields.sources ~= nil or fields.requirements ~= nil then
        WipeRequirementLists(fields.sources ~= nil and itemID or nil)
    end

    if batchDepth > 0 then
        batchDataChanged = true
    elseif HA.Events then
        HA.Events:Fire("CATALOG_ITEM_UPDATED")
    end
end

-------------------------------------------------------------------------------
-- Batch Mode (suppress per-item events during catalog scan)
-------------------------------------------------------------------------------

-- reentrant. Two independent callers can hold a batch open at
-- once (CatalogScanner's scan, ProfessionOverlay's reconcile pass) — only
-- the OUTERMOST BeginBatch resets the accumulated-change flags, so a nested
-- Begin can never clobber an outer batch's already-accumulated
-- batchOwnershipChanged/batchDataChanged.
function CatalogStore:BeginBatch()
    batchDepth = batchDepth + 1
    if batchDepth == 1 then
        batchOwnershipChanged = false
        batchDataChanged = false
    end
end

-- reentrant counterpart to BeginBatch. Only the outermost
-- EndBatch (the one that brings batchDepth back to 0) fires the transition
-- events and clears the flags — an inner EndBatch just decrements and
-- returns, leaving the outer batch's suppression and accumulated flags
-- intact. An EndBatch with no matching BeginBatch (depth already 0) is a
-- caller bug: floor at 0 and warn instead of going negative, which would
-- require an extra BeginBatch just to return to a suppressing state.
function CatalogStore:EndBatch()
    if batchDepth <= 0 then
        if HA.Addon then
            HA.Addon:Debug("CatalogStore: EndBatch called with no matching BeginBatch (underflow)")
        end
        batchDepth = 0
        return
    end

    batchDepth = batchDepth - 1
    if batchDepth > 0 then
        return
    end

    if batchOwnershipChanged then
        local items = ChangedItems()
        if HA.Events then
            HA.Events:Fire("OWNERSHIP_UPDATED", items)
        end
    end
    if batchDataChanged and HA.Events then
        HA.Events:Fire("CATALOG_ITEM_UPDATED")
    end

    batchOwnershipChanged = false
    batchDataChanged = false
end

local function FireClearedUnreported()
    clearFirePending = false
    local items = ChangedItems()
    if HA.Events then
        HA.Events:Fire("OWNERSHIP_UPDATED", items)
    end
end

-- A read found an entry for this item. Reads run inside renders, so a burst of clears is announced once, on the
-- next frame, rather than mid-render.
local function ClearUnreported(itemID)
    if not unreported[itemID] then return end
    unreported[itemID] = nil
    NoteChanged(itemID)
    if batchDepth > 0 then
        batchOwnershipChanged = true
    elseif not clearFirePending then
        clearFirePending = true
        C_Timer.After(0, FireClearedUnreported)
    end
end

-------------------------------------------------------------------------------
-- Read API
-------------------------------------------------------------------------------

-- Derive ownership from a catalog entry info table.
-- This is Blizzard's exact ownership contract: GetEntryTotalOwned(entryInfo) =
-- totalNumStored + remainingRedeemable + totalNumPlaced, styled "owned" when > 0
-- (Blizzard_HousingCatalogEntry.lua). totalNumStored/totalNumPlaced are the
-- source-confirmed field names.
-- firstAcquisitionBonus is display-only (a tooltip favor line) and is 0 for both
-- owned items AND new décor that carry no favor — it is NOT an ownership signal.
-- These count fields are stale-0 cold (before storage data loads), so a cold
-- "false" is only stale. Only CheckOldMarks clears saved ownership on a false,
-- after a warm scan and only for marks from older versions. nil-safe.
function CatalogStore:ComputeOwnedFromInfo(info)
    return (info and ((info.totalNumStored or 0) + (info.remainingRedeemable or 0) + (info.totalNumPlaced or 0)) > 0) or false
end

-- Check if an item is a housing decor item.
-- Cache-first, four gates before any API call:
--   1. ci[itemID] — a record is positive identification for decor only when
--      the item's housing subclass is Decor or unresolved. ci also holds
--      room-plan records, which are never decor.
--   2. itemIDToDecor[itemID] — the static DecorMapping index (seeded at
--      Initialize, ~2490 known decor itemIDs) is a second positive gate; it
--      also covers the byItem-gap items that GetCatalogEntryInfoByItem
--      can return nil for even when owned.
--   3. identityPositiveCache[itemID] — session-only positive memo for decor
--      items found only by live probe (see declaration).
--   4. identityNegativeCache[itemID] — a session-only "confirmed not decor"
--      verdict from a prior warm probe (see below).
-- overlay refresh paths (bags/merchant) call this per-slot, per-tick;
-- non-decor bag/bank items (the majority of a bag) used to miss all caching
-- and re-fire the API every refresh. Only itemIDs unresolved by any of the
-- four gates reach the live API probe.
function CatalogStore:IsDecorItem(itemLink)
    if not itemLink then return false end

    local itemID = C_Item and C_Item.GetItemInfoInstant and C_Item.GetItemInfoInstant(itemLink)
    if not itemID then
        if C_HousingCatalog and C_HousingCatalog.GetCatalogEntryInfoByItem then
            local success, info = pcall(C_HousingCatalog.GetCatalogEntryInfoByItem, itemLink, false)
            return success and info ~= nil
        end
        return false
    end

    if excludedDecorItems[itemID] then return false end

    if ci and ci[itemID] then
        -- ci also holds room-plan records. A record identifies decor
        -- only for the Decor housing subclass; any other housing subclass is
        -- never decor. nil (not a housing item, or unresolved) keeps the
        -- existing positive answer.
        local subclassID = self:GetHousingSubclass(itemID)
        local decorSubclassID = Enum.ItemHousingSubclass and Enum.ItemHousingSubclass.Decor
        return subclassID == nil or decorSubclassID == nil or subclassID == decorSubclassID
    end

    if itemIDToDecor[itemID] then
        return true
    end

    if identityPositiveCache[itemID] then
        return true
    end

    -- A "not decor" verdict is a snapshot, not a permanent fact — bust it on
    -- any ownership generation change so it gets revalidated as the catalog
    -- scan progresses, rather than potentially outliving a scan that would
    -- have reclassified the item.
    if negativeGeneration ~= identityNegativeCacheGen then
        wipe(identityNegativeCache)
        identityNegativeCacheGen = negativeGeneration
    end

    if identityNegativeCache[itemID] then
        return false
    end

    if C_HousingCatalog and C_HousingCatalog.GetCatalogEntryInfoByItem then
        local success, info = pcall(C_HousingCatalog.GetCatalogEntryInfoByItem, itemLink, false)
        if success and info ~= nil then
            identityPositiveCache[itemID] = true
            return true
        end

        -- Negative-caching hazard: a nil/cold API result is not
        -- authoritative on its own — GetCatalogEntryInfoByItem returns nil
        -- both for genuinely non-decor items AND for cold/unloaded catalog
        -- data. Only memoize the negative verdict once the catalog is warm
        -- (CatalogScanner's dataLoaded latch); never off a cold/nil probe.
        if HA.CatalogScanner and HA.CatalogScanner.IsWarm and HA.CatalogScanner:IsWarm() then
            identityNegativeCache[itemID] = true
        end
        return false
    end

    return false
end

-- which housing subclass an item belongs to, or nil if it is not a
-- housing-class item at all. Reads classID/subClassID as the 6th and 7th
-- returns of C_Item.GetItemInfoInstant — the same call Blizzard's own
-- MerchantFrame.lua uses to classify a merchant row. It is synchronous and
-- needs no server query, so it is safe on render paths, but it is documented
-- MayReturnNothing: a malformed itemID yields no values at all, which lands
-- here as a nil classID. That is treated as "unknown, not housing" (nil), and
-- is not memoized.
--
-- Memoized because the badge recount loops call this per item per recount —
-- the same hot path the prewarm exists to defend.
function CatalogStore:GetHousingSubclass(itemID)
    if not itemID then return nil end

    local cached = housingSubclassCache[itemID]
    if cached ~= nil then
        return cached or nil
    end

    if not (C_Item and C_Item.GetItemInfoInstant) then return nil end

    local _, _, _, _, _, classID, subClassID = C_Item.GetItemInfoInstant(itemID)
    if classID == nil then
        return nil
    end

    if classID ~= Enum.ItemClass.Housing or subClassID == nil then
        housingSubclassCache[itemID] = false
        return nil
    end

    housingSubclassCache[itemID] = subClassID
    return subClassID
end

-- true when this item is a housing item whose ownership Homestead cannot read
-- from a live API. Decor resolves by itemID. A Room plan resolves only when it
-- is in the curated RoomMapping, through GetCatalogEntryInfoByRecordID(2,
-- roomRecordID). Everything else stays unknowable: Dye (a consumable, not a
-- collectible), RoomCustomization, ExteriorCustomization, ServiceItem, and any
-- unmapped Room plan. Such items are left out of ownership-derived counts
-- rather than defaulted to "not owned". This predicate is permanent; it does
-- not retire as rooms resolve.
--
-- Everything else (decor, mapped room plans, and any non-housing item) answers
-- false, so those items are counted normally.
function CatalogStore:IsOwnershipUnknowable(itemID)
    local subclassID = self:GetHousingSubclass(itemID)
    if subclassID == nil then return false end

    -- Guarded, unlike the bare Enum reads elsewhere: a nil here would make
    -- every decor item compare unequal and exclude the entire catalog, and it
    -- would do so silently rather than erroring.
    local decorSubclassID = Enum.ItemHousingSubclass and Enum.ItemHousingSubclass.Decor
    if decorSubclassID == nil then return false end

    if subclassID == decorSubclassID then return false end
    return itemIDToRoom[itemID] == nil
end

-- Raw record access (no allocation, direct table reference)
function CatalogStore:Get(itemID)
    if not ci or not itemID or excludedDecorItems[itemID] then return nil end
    return ci[itemID]
end

-- Cache-only ownership check (fast, no API calls)
function CatalogStore:IsOwned(itemID)
    if not itemID or excludedDecorItems[itemID] then return false end

    if ci then
        local record = ci[itemID]
        if record and record.isOwned then
            return true
        end
    end

    return false
end

-- Read-only catalog walk: the item entry, then the decor record, then the room
-- record, stopping at the first entry that says owned. Returns owned, entry,
-- where entry is the owned one, else the first entry any read returned.
-- GetCatalogEntryInfoByItem returns nil for some items on 12.0.1 (for example
-- itemID 244778 Sethraliss Priest's Pillow); GetCatalogEntryInfoByRecordID
-- indexes the catalog directly without item-cache data and is reliable, so the
-- record reads go through the static decor and room indexes.
-- Without wantEntry a cached owned answers true with no API call; with it the
-- walk always runs, because the caller needs the entry itself. Writes no
-- ownership; an entry it finds takes the item off the session's unreported set.
local function WalkEntries(self, itemID, wantEntry)
    local cachedOwned = self:IsOwned(itemID)
    if cachedOwned and not wantEntry then
        return true, nil
    end

    local CHC = _G.C_HousingCatalog
    if not CHC then return cachedOwned, nil end
    local entry

    if CHC.GetCatalogEntryInfoByItem then
        local ok, info = pcall(CHC.GetCatalogEntryInfoByItem, "item:" .. tostring(itemID), true)
        if ok and info then
            ClearUnreported(itemID)
            if self:ComputeOwnedFromInfo(info) then return true, info end
            entry = info
        end
    end

    if CHC.GetCatalogEntryInfoByRecordID then
        local decorID = itemIDToDecor[itemID]
        if decorID then
            local ok, info = pcall(CHC.GetCatalogEntryInfoByRecordID, 1, decorID, true)
            if ok and info then
                ClearUnreported(itemID)
                if self:ComputeOwnedFromInfo(info) then return true, info end
                entry = entry or info
            end
        end

        local roomID = itemIDToRoom[itemID]
        if roomID then
            local ok, info = pcall(CHC.GetCatalogEntryInfoByRecordID, ENTRY_TYPE_ROOM, roomID)
            if ok and info then
                ClearUnreported(itemID)
                if self:ComputeOwnedFromInfo(info) then return true, info end
                entry = entry or info
            end
        end
    end

    return cachedOwned, entry
end

-- Fresh ownership check for UI display paths
-- IsOwned() + live byItem probe + byRecordID fallback
-- Use this for VendorMapPins, Tooltips, VendorTracer — NOT for badge counts or export
-- readOnly=true: skip ALL cache writes (SetOwned / ProbeByDecorID). Use from
-- render / OnUpdate paths (e.g. the catalog overlay accessibility badge) where a
-- write would fire OWNERSHIP_UPDATED mid-render, wipe the overlay cache and thrash.
-- The scanner remains the authoritative cache writer.
function CatalogStore:IsOwnedFresh(itemID, readOnly)
    if not itemID or excludedDecorItems[itemID] then return false end

    if readOnly then
        return (WalkEntries(self, itemID, false))
    end

    -- Fast path: cache says owned
    if self:IsOwned(itemID) then
        return true
    end

    if not C_HousingCatalog then return false end
    local found = false

    -- Live byItem probe (handles post-purchase before next scan)
    if C_HousingCatalog.GetCatalogEntryInfoByItem then
        local itemLink = "item:" .. tostring(itemID)
        local success, info = pcall(C_HousingCatalog.GetCatalogEntryInfoByItem, itemLink, true)
        if success and info then
            found = true
            -- Ownership = GetEntryTotalOwned > 0 (Blizzard's contract)
            if self:ComputeOwnedFromInfo(info) then
                self:SetOwned(itemID, info.name, info.recordID)
                return true
            end
        end
    end

    -- byRecordID fallback via the static indexes (see WalkEntries for why).
    -- ProbeByDecorID / ProbeByRoomID handle the probe and SetOwned cache write together.
    local decorID = itemIDToDecor[itemID]
    if decorID then
        local info = self:ProbeByDecorID(decorID)
        if self:ComputeOwnedFromInfo(info) then
            return true
        end
        found = found or info ~= nil
    end

    local roomID = itemIDToRoom[itemID]
    if roomID then
        local info = self:ProbeByRoomID(roomID)
        if self:ComputeOwnedFromInfo(info) then
            return true
        end
        found = found or info ~= nil
    end

    if found then ClearUnreported(itemID) end
    return false
end

-- true when the game reports no ownership for this item, so it counts toward no total: a housing item
-- Homestead cannot read, or one the last trusted catalog scan found no entry for that is not owned. Ownership
-- from the cache, unless the caller passes owned = true from its own read. Lookups only; called per item.
function CatalogStore:IsOwnershipUnreported(itemID, owned)
    if not itemID then return false end
    if self:IsOwnershipUnknowable(itemID) then return true end
    return unreported[itemID] == true and not owned and self:IsOwned(itemID) ~= true
end

-- Replaces the unreported set with the items a full catalog scan found no entry for. Only the scan fills
-- it: a single empty read cannot tell a missing entry from a catalog that is not answering yet. A set that
-- changed is one ownership change, announced by the scan's EndBatch.
function CatalogStore:SetUnreported(itemIDs)
    local nextSet = {}
    for _, itemID in ipairs(itemIDs) do nextSet[itemID] = true end
    local changed = false
    for itemID in pairs(nextSet) do
        if not unreported[itemID] then changed = true break end
    end
    if not changed then
        for itemID in pairs(unreported) do
            if not nextSet[itemID] then changed = true break end
        end
    end
    if not changed then return end

    unreported = nextSet
    NoteChanged()
    if batchDepth > 0 then
        batchOwnershipChanged = true
    else
        local items = ChangedItems()
        if HA.Events then
            HA.Events:Fire("OWNERSHIP_UPDATED", items)
        end
    end
end

-- Read-only ownership state plus the catalog entry behind it, for callers that
-- need both: "owned", "notOwned" or "unknown". "unknown" is the rule every
-- surface counts by (IsOwnershipUnreported): an item Homestead cannot read, or
-- one the last trusted catalog scan found no entry for that no read finds now;
-- a nil itemID is also "unknown". Any other item without an entry is
-- "notOwned" with no entry, and a cached owned stays "owned" even without one.
-- For a cached owned item the entry may carry zero counts on a cold catalog,
-- so callers take ownership from the state, never from the entry's counts.
-- Writes no ownership; see WalkEntries for the unreported set.
function CatalogStore:ReadOwnershipEntry(itemID)
    if not itemID or excludedDecorItems[itemID] or self:IsOwnershipUnknowable(itemID) then
        return "unknown", nil
    end

    local owned, info = WalkEntries(self, itemID, true)
    if owned then return "owned", info end
    if self:IsOwnershipUnreported(itemID) then return "unknown", nil end
    return "notOwned", info
end

-- Get decorID for an item (same answer as GetDecorIDFromItemID: a saved
-- record keeps no decorID the static map already gives)
function CatalogStore:GetDecorID(itemID)
    if not ci then return nil end
    return self:GetDecorIDFromItemID(itemID)
end

-- Reverse lookup: decorID → itemID (saved overlay first, then static map)
function CatalogStore:GetItemIDFromDecorID(decorID)
    if not decorID then return nil end
    local itemID = decorOverlay[decorID]
    if itemID then return itemID end
    itemID = HA.DecorMapping and HA.DecorMapping[decorID]
    if itemID and not excludedDecorItems[itemID] then return itemID end
    return nil
end

-- Forward lookup: itemID → decorID (checks runtime record first, then static index)
function CatalogStore:GetDecorIDFromItemID(itemID)
    if not itemID or excludedDecorItems[itemID] then return nil end
    if ci then
        local record = ci[itemID]
        if record and record.decorID and record.decorID ~= 0 then
            return record.decorID
        end
    end
    return itemIDToDecor[itemID]
end

-- itemID -> roomRecordID from the static RoomMapping index. No runtime
-- overlay exists: GetCatalogEntryInfoByItem never resolves a room plan.
function CatalogStore:GetRoomIDFromItemID(itemID)
    if not itemID then return nil end
    return itemIDToRoom[itemID]
end

-- Reverse lookup: roomRecordID -> itemID, from the same static index.
function CatalogStore:GetItemIDFromRoomID(roomID)
    if not roomID then return nil end
    return roomToItemID[roomID]
end

-- Above the largest vendor's counted wares. More candidates than this in one
-- flush is a storage burst, which the full scan covers.
local ACQUIRE_READ_CAP = 100

-- The item's name from local data only: the saved record, else the client's
-- item cache.
local function KnownName(itemID)
    local record = ci and ci[itemID]
    if record and record.name then return record.name end
    local CI = _G.C_Item
    return CI and CI.GetItemNameByID and CI.GetItemNameByID(itemID)
end

-- Records what an acquisition added: the given items, plus the open vendor's
-- counted wares. Each candidate the saved record does not already hold as
-- collected is read live, and only an "owned" read is recorded. It never
-- clears, never saves fields for an item that reads not owned, and never takes
-- a record ID as a decor ID. With a vendor and the acquired item's name, the
-- given items and the wares of that name are read first, and the other wares
-- only if none of those is recorded. Over ACQUIRE_READ_CAP candidates it reads
-- nothing. One batch, so at most one OWNERSHIP_UPDATED. Returns the number
-- recorded.
function CatalogStore:RecordAcquired(itemIDs, vendor, acquiredName)
    local recorded = 0
    self:BeginBatch()
    local ok, err = pcall(function()
        local candidates, given, seen = {}, {}, {}
        local function add(itemID)
            if not itemID or seen[itemID] then return end
            seen[itemID] = true
            if not self:IsOwned(itemID) and not self:IsOwnershipUnknowable(itemID) then
                candidates[#candidates + 1] = itemID
            end
        end
        for _, itemID in ipairs(itemIDs or {}) do
            add(itemID)
            given[itemID] = true
        end
        local BC = vendor and HA.BadgeCalculation
        if BC then
            for _, itemID in ipairs(BC:GetCountedItemIDs(vendor) or {}) do add(itemID) end
        end

        if #candidates > ACQUIRE_READ_CAP then
            if HA.Addon then
                HA.Addon:Debug("CatalogStore: acquisition read skipped,", #candidates,
                    "candidates; the full scan covers them")
            end
            return
        end

        local function read(itemID)
            local state, info = self:ReadOwnershipEntry(itemID)
            if state == "owned" then
                self:SetOwned(itemID, info and info.name, nil)
                recorded = recorded + 1
            end
        end

        local rest = candidates
        if vendor and acquiredName then
            rest = {}
            for _, itemID in ipairs(candidates) do
                if given[itemID] or KnownName(itemID) == acquiredName then
                    read(itemID)
                else
                    rest[#rest + 1] = itemID
                end
            end
            if recorded > 0 then return end
        end
        for _, itemID in ipairs(rest) do read(itemID) end
    end)
    self:EndBatch()
    if not ok then
        _G.geterrorhandler()(err)
    end
    return recorded
end

-- Get item-level requirements
function CatalogStore:GetRequirements(itemID)
    if not ci or not itemID or excludedDecorItems[itemID] then return nil end
    local record = ci[itemID]
    return record and record.requirements
end

-- Count of owned items in catalogItems (cached, O(1))
function CatalogStore:GetOwnedCount()
    return ownedCount
end

-- Get owned-item source counts using SourceManager taxonomy.
-- mode:
--   "primary" (default)   -> one bucket per owned item
--   "inclusive"           -> item may count in multiple source buckets
function CatalogStore:GetOwnedItemsBySourceType(mode)
    local counts = {
        vendor = 0,
        quest = 0,
        achievement = 0,
        profession = 0,
        event = 0,
        drop = 0,
        unknown = 0,
    }
    if not ci then return counts end

    local sourceManager = HA.SourceManager
    if not sourceManager or not sourceManager.CountItemsBySourceType then
        return counts
    end

    local ownedItemSet = {}
    for itemID, record in pairs(ci) do
        if record and record.isOwned and not excludedDecorItems[itemID] then
            ownedItemSet[itemID] = true
        end
    end

    local normalizedMode = (mode == "inclusive") and "inclusive" or "primary"
    return sourceManager:CountItemsBySourceType(ownedItemSet, normalizedMode)
end

-- Get negative cache generation (for external negative cache consumers)
function CatalogStore:GetGeneration()
    return negativeGeneration
end

-- dev-only debug accessor exposing this module's runtime caches to
-- the /hs debug membudget walker. Read-only references, never mutated by
-- the caller. Persisted SavedVariables tables (catalogItems etc.) are read
-- directly from self.db.global by the caller -- this covers only the
-- in-memory-only caches layered on top of them.
function CatalogStore:GetDebugCacheTables()
    return {
        identityNegativeCache = identityNegativeCache,
        identityPositiveCache = identityPositiveCache,
        housingSubclassCache = housingSubclassCache,
    }
end

-------------------------------------------------------------------------------
-- Maintenance
-------------------------------------------------------------------------------

-- Takes the collected mark off one saved record. Names, sources, requirements
-- and decor IDs the static map lacks stay; an emptied record is removed.
local function ClearMark(itemID, record)
    local staticMapping = HA.DecorMapping
    record.isOwned = nil
    record.firstSeen = nil
    record.lastSeen = nil
    if record.decorID and staticMapping and staticMapping[record.decorID] == itemID then
        record.decorID = nil
    end
    if next(record) == nil then
        ci[itemID] = nil
    end
end

-- Older versions could save a mark for decor that was never collected. No mark
-- dated before this moment came from a version that reads ownership correctly.
local FIRST_TRUSTED_MARK = 1781666870

-- Checks each visible mark no correct version has confirmed against the game:
-- kept and dated now when the game reports it, removed when it does not. The
-- scanner calls it once a warm scan has dated everything it found, so few are
-- left. Marks dated since then are never touched.
function CatalogStore:CheckOldMarks()
    if not ci then return end
    local old = {}
    for itemID, record in pairs(ci) do
        if record.isOwned and not excludedDecorItems[itemID]
                and (type(record.lastSeen) ~= "number" or record.lastSeen < FIRST_TRUSTED_MARK) then
            old[#old + 1] = itemID
            if #old == ACQUIRE_READ_CAP then break end
        end
    end
    if #old == 0 then return end

    self:BeginBatch()
    local ok, err = pcall(function()
        for _, itemID in ipairs(old) do
            local _, info = WalkEntries(self, itemID, true)
            if self:ComputeOwnedFromInfo(info) then
                self:SetOwned(itemID, info.name, nil)
            else
                ClearMark(itemID, ci[itemID])
                ownedCount = ownedCount - 1
                negativeGeneration = negativeGeneration + 1
                NoteChanged(itemID)
                batchOwnershipChanged = true
            end
        end
    end)
    self:EndBatch()
    if not ok then
        _G.geterrorhandler()(err)
    end
end

-- Clear all ownership data, reached only from the player's /hs clearcache.
-- ClearMark keeps each record's other fields. The decor indexes need no
-- rebuild: the decor IDs it strips are exactly the static ones.
function CatalogStore:ClearAll()
    -- Clear catalogItems ownership flags (in place: ci is the saved table)
    if ci then
        for itemID, record in pairs(ci) do
            ClearMark(itemID, record)
        end
    end

    ownedCount = 0
    wipe(unreported)

    -- Bust negative cache
    negativeGeneration = negativeGeneration + 1
    NoteChanged()

    local items = ChangedItems()
    if HA.Events then
        HA.Events:Fire("OWNERSHIP_UPDATED", items)
    end
end

-- Every decor item ID in the shipped DecorMapping, once each, in ascending order. Built on first ask, dropped
-- when the indexes are rebuilt.
local decorItemIDs = nil
function CatalogStore:GetDecorItemIDs()
    if not decorItemIDs then
        decorItemIDs = {}
        local seen = {}
        for _, itemID in pairs(HA.DecorMapping or {}) do
            if not seen[itemID] and not excludedDecorItems[itemID] then
                seen[itemID] = true
                decorItemIDs[#decorItemIDs + 1] = itemID
            end
        end
        table.sort(decorItemIDs)
    end
    return decorItemIDs
end

-- Why an item counts toward no collected total, or nil when it counts: "unknown" when the game reports no
-- ownership for it (IsOwnershipUnreported), "promotion" for an unowned item with a promotion requirement (at
-- that vendor, given npcID). Ownership from the cache, unless the caller passes owned = true from its own read:
-- an owned item counts.
function CatalogStore:LeftOutReason(itemID, npcID, owned)
    if excludedDecorItems[itemID] then return "unavailable" end
    if self:IsOwnershipUnreported(itemID, owned) then return "unknown" end
    local reqs = not owned and self:IsOwned(itemID) ~= true and HA.SourceManager:GetRequirements(itemID, npcID)
    if not reqs then return nil end
    for _, req in ipairs(reqs) do
        if req.type == "promotion" then return "promotion" end
    end
end

-- Rebuild the decor indexes. itemID → decorID is seeded from the static
-- DecorMapping; the decorID → itemID direction reads the static map directly
-- and keeps only the saved pairs that differ from it in decorOverlay.
function CatalogStore:BuildDecorIndex()
    decorOverlay = {}
    itemIDToDecor = {}
    decorItemIDs = nil

    -- Seed from static mapping (generated from Blizzard web API)
    local staticMapping = HA.DecorMapping
    if staticMapping then
        for decorID, itemID in pairs(staticMapping) do
            if not excludedDecorItems[itemID] then
                itemIDToDecor[itemID] = decorID
            end
        end
    end

    -- Overlay runtime discoveries from catalogItems (may contain newer data)
    if ci then
        for itemID, record in pairs(ci) do
            local decorID = record.decorID
            if not excludedDecorItems[itemID] and decorID and decorID ~= 0 then
                if not (staticMapping and staticMapping[decorID] == itemID) then
                    decorOverlay[decorID] = itemID
                end
                itemIDToDecor[itemID] = decorID
            end
        end
    end
end

-- Rebuild roomRecordID <-> itemID indexes from the static RoomMapping.
function CatalogStore:BuildRoomIndex()
    roomToItemID = {}
    itemIDToRoom = {}
    local staticMapping = HA.RoomMapping
    if staticMapping then
        for roomID, itemID in pairs(staticMapping) do
            roomToItemID[roomID] = itemID
            itemIDToRoom[itemID] = roomID
        end
    end
end

-- Probe ownership by decorID using the safe GetCatalogEntryInfoByRecordID API.
-- Use for edge cases where we have a decorID but need ownership confirmation.
-- Returns: info table from API, or nil
function CatalogStore:ProbeByDecorID(decorID)
    if not decorID then return nil end

    local CHC = _G.C_HousingCatalog
    if not CHC or not CHC.GetCatalogEntryInfoByRecordID then return nil end

    local ok, info = pcall(CHC.GetCatalogEntryInfoByRecordID, 1, decorID, true)
    if ok and info then
        -- Cache an owned result in catalogItems if we can resolve the itemID.
        -- An unowned result writes nothing: the itemID came from this decorID.
        local itemID = self:GetItemIDFromDecorID(decorID)
        if itemID and self:ComputeOwnedFromInfo(info) then
            self:SetOwned(itemID, info.name, decorID)
        end
        return info
    end

    return nil
end

-- Room twin of ProbeByDecorID (entryType 2). Writes only on a positive
-- read, and never a decorID: a room recordID must never enter the decor
-- indexes, where it would collide with an unrelated real decorID (see
-- Overlay/Tooltips.lua's entryType gate). Never erases; saved ownership only
-- moves to owned (ClearAll and CheckOldMarks aside).
function CatalogStore:ProbeByRoomID(roomID)
    if not roomID then return nil end
    local CHC = _G.C_HousingCatalog
    if not CHC or not CHC.GetCatalogEntryInfoByRecordID then return nil end
    local ok, info = pcall(CHC.GetCatalogEntryInfoByRecordID, ENTRY_TYPE_ROOM, roomID)
    if ok and info then
        local itemID = roomToItemID[roomID]
        if itemID and self:ComputeOwnedFromInfo(info) then
            self:SetOwned(itemID, info.name, nil)
        end
        return info
    end
    return nil
end

-------------------------------------------------------------------------------
-- Migrations (sequential, schema-versioned)
-------------------------------------------------------------------------------

-- recursive deep copy for the temporary legacy-chain backup. A v5 or
-- corrupt stored version needs this snapshot before v6 removes its keys; v7
-- deletes the backup at the end of that migration chain. No recovery surface
-- remains after migration.
local function deepCopy(value)
    if type(value) ~= "table" then return value end
    local out = {}
    for k, v in pairs(value) do out[k] = deepCopy(v) end
    return out
end

-- the five keys the v6 migration destroys. The legacy-chain snapshot
-- and v6 migration share this list; v7 removes the snapshot after the chain.
local V6_DROPPED_KEYS = { "vendorVisited", "dyeRecipesKnown", "discoveredAliases",
                          "decorIDValidation", "enableRequirementScraping" }

-- snapshot ONLY the keys v6 destroys, once, before ANY migration runs.
-- Lives in RunMigrations (not in Migration_5_to_6) because the corrupt-stamp
-- repair replays the chain from 1 and a snapshot taken inside 5→6 would then
-- capture data already rewritten by 1→5. Only-if-absent so a replay never
-- overwrites a good backup with post-migration state. Undeclared on purpose:
-- Foundry's logout strip only walks declared defaults (DB.lua:255-272), so an
-- undeclared key survives logout; declaring it would get it stripped.
local function WriteV5Backup(global, fromVersion)
    if global.__v5Backup ~= nil then return end
    local keys = {}
    for _, k in ipairs(V6_DROPPED_KEYS) do
        if global[k] ~= nil then keys[k] = deepCopy(global[k]) end
    end
    global.__v5Backup = { keys = keys, fromVersion = fromVersion,
                          savedAt = time(), addonVersion = HA.Constants.VERSION }
end

local function MigrateDecorID(itemID, decorID)
    if not ci or not decorID then return end
    local record = ci[itemID]
    if record and record.decorID then return end
    if excludedDecorItems[itemID] then
        record = record or {}
        record.decorID = decorID
        ci[itemID] = record
    else
        _save(itemID, { decorID = decorID })
    end
end

-- Migration 1→2: Backfill from parsedSources
local function Migration_1_to_2(db)
    local global = db.global

    -- Backfill from parsedSources
    local parsedSources = global.parsedSources
    if parsedSources then
        for itemID, data in pairs(parsedSources) do
            if not ci[itemID] then
                ci[itemID] = {}
            end
            local record = ci[itemID]
            record.sources = record.sources or data.sources
            record.sourceHash = record.sourceHash or data.sourceHash
            record.lastParsed = record.lastParsed or data.lastParsed
            MigrateDecorID(itemID, data.recordID)
        end
    end

    -- Scan scannedVendors for additional item data
    local scannedVendors = global.scannedVendors
    if scannedVendors then
        for _, vendor in pairs(scannedVendors) do
            local items = vendor.items or vendor.decor or {}
            for _, item in ipairs(items) do
                if item.itemID then
                    if not ci[item.itemID] then
                        ci[item.itemID] = {}
                    end
                    local record = ci[item.itemID]
                    record.name = record.name or item.name
                end
            end
        end
    end

    global.schemaVersion = 2

    if HA.Addon then
        HA.Addon:Debug("CatalogStore: Migration 1→2 complete")
    end
end

-- Migration 2→3: Convert scannedVendors .decor to .items
local function Migration_2_to_3(db)
    local scannedVendors = db.global.scannedVendors
    if scannedVendors then
        local migrated = 0
        for npcID, vendor in pairs(scannedVendors) do
            if vendor.decor and not vendor.items then
                vendor.items = vendor.decor
                vendor.decor = nil
                migrated = migrated + 1
            elseif vendor.decor and vendor.items then
                -- Both exist: prefer .items (newer), remove .decor
                vendor.decor = nil
                migrated = migrated + 1
            end
        end

        if HA.Addon and migrated > 0 then
            HA.Addon:Debug("CatalogStore: Migration 2→3 migrated " .. migrated .. " vendors from .decor to .items")
        end
    end

    db.global.schemaVersion = 3

    if HA.Addon then
        HA.Addon:Debug("CatalogStore: Migration 2→3 complete")
    end
end

-- Migration 3→4: Clean up orphaned ownedDecor table
local function Migration_3_to_4(db)
    if db.global.ownedDecor then
        db.global.ownedDecor = nil
        if HA.Addon then
            HA.Addon:Debug("CatalogStore: Migration 3→4 removed orphaned ownedDecor")
        end
    end

    db.global.schemaVersion = 4

    if HA.Addon then
        HA.Addon:Debug("CatalogStore: Migration 3→4 complete")
    end
end

-- Migration 4→5: parsedSources → catalogItems single ownership
-- Moves the full parsed-source payload (sources/lastParsed/sourceHash, plus
-- recordID→decorID where still missing, same mapping Migration_1_to_2 already
-- performs) out of db.global.parsedSources and into catalogItems, then
-- rewrites parsedSources to the stamp-only shape (sourceHash + lastParsed)
-- SourceTextScanner's change-detection needs. See CatalogStore:SetSources'
-- comment for the design (catalogItems persists parsed source data).
--
-- Newer-wins when both sides have data and disagree: verified the CURRENT
-- write path (SourceTextScanner:ProcessScannedItem) writes both tables
-- atomically in one call, so real divergence is only possible from
-- pre-dual-write history — comparing lastParsed timestamps picks the
-- objectively newer payload rather than assuming a fixed write order.
--
-- Idempotent (every migration must survive a re-run untouched):
-- an entry already rewritten to the stamp-only shape has no .sources field,
-- so the migrate-in branch below is skipped entirely and the stamp is
-- rewritten to itself (a no-op value-wise).
local function Migration_4_to_5(db)
    local global = db.global
    local parsedSources = global.parsedSources
    if parsedSources then
        for itemID, data in pairs(parsedSources) do
            -- Idempotence guard: an already-migrated (stamp-only) entry has
            -- no .sources field — nothing left to move for this item.
            if data.sources then
                local record = ci[itemID]
                local recordHasSources = record and record.sources ~= nil

                local takeParsed = not recordHasSources
                if recordHasSources and record.sourceHash ~= data.sourceHash then
                    takeParsed = (data.lastParsed or 0) > (record.lastParsed or 0)
                end

                if takeParsed then
                    if not record then
                        ci[itemID] = {}
                        record = ci[itemID]
                    end
                    record.sources = data.sources
                    record.sourceHash = data.sourceHash
                    record.lastParsed = data.lastParsed
                end

                -- Preserve dev raw sourceText regardless of which side won
                -- The common dual-write-era state is
                -- EQUAL hashes, where takeParsed is false — copying raw only
                -- inside that branch destroyed the whole dev raw corpus in the
                -- common case while the stamp rewrite below deletes data.raw.
                -- Idempotence holds: the second run has no data.raw to copy.
                if data.raw and record and record.rawSourceText == nil then
                    record.rawSourceText = data.raw
                end

            end

            if data.sources or excludedDecorItems[itemID] then
                MigrateDecorID(itemID, data.recordID)
            end

            -- Rewrite to the stamp-only shape. Must mirror whichever payload
            -- actually ended up authoritative in catalogItems (ci[itemID]),
            -- NOT parsedSources' own original values unconditionally — when
            -- catalogItems won (it was newer), stamping with parsedSources'
            -- stale hash would make a future live reparse compare the fresh
            -- sourceText hash against a hash that was never authoritative,
            -- triggering a spurious reparse.
            local finalRecord = ci[itemID]
            parsedSources[itemID] = {
                sourceHash = finalRecord and finalRecord.sourceHash or data.sourceHash,
                lastParsed = finalRecord and finalRecord.lastParsed or data.lastParsed,
            }
        end
    end

    global.schemaVersion = 5

    if HA.Addon then
        HA.Addon:Debug("CatalogStore: Migration 4→5 complete")
    end
end

-- Migration 5→6: drop five dead/orphaned db.global keys —
-- vendorVisited, dyeRecipesKnown (declared, zero references repo-wide),
-- discoveredAliases (reader-only orphan, its writer is retired in this
-- migration), decorIDValidation (write-only dev report, no reader), and
-- enableRequirementScraping (already nil'd every load at core.lua:83,
-- folded into the schema here). Does NOT touch catalogItems — the `ci`
-- upvalue is bound to it before RunMigrations runs, and a table swap here
-- would strand every later read against the old table.
--
-- Idempotent (nil of nil is a no-op): a second run finds every key already
-- nil and simply re-stamps schemaVersion to 6. The pre-migration values (if
-- any existed) were already captured by WriteV5Backup at the top of
-- RunMigrations, before this or any earlier migration ran.
local function Migration_5_to_6(db)
    local global = db.global
    for _, k in ipairs(V6_DROPPED_KEYS) do
        global[k] = nil
    end

    global.schemaVersion = 6

    if HA.Addon then
        HA.Addon:Debug("CatalogStore: Migration 5→6 complete")
    end
end

-- Migration 6→7: drop per-record scan and source stamps that are either
-- obsolete or now owned by scannedVendors and parsedSources respectively.
-- Keep catalogItems in place because `ci` is already bound to that table.
local V7_DROPPED_RECORD_KEYS = { "lastScanned", "sourceHash", "lastParsed" }

local function Migration_6_to_7(db)
    local global = db.global
    for _, record in pairs(global.catalogItems or {}) do
        for _, k in ipairs(V7_DROPPED_RECORD_KEYS) do
            record[k] = nil
        end
    end
    global.__v5Backup = nil
    global.schemaVersion = 7

    if HA.Addon then
        HA.Addon:Debug("CatalogStore: Migration 6→7 complete")
    end
end

-- Migration 7→8: Toraan the Revered's NPC ID was corrected from 125346
-- to 127151. Move his saved scan to the new key so the old ID does not keep
-- showing a second vendor. When both IDs hold a record the newer scan wins; a
-- tie or a missing date keeps the record already under the new ID.
local TORAAN_OLD_ID, TORAAN_NEW_ID = 125346, 127151
local TORAAN_ITEMS = { [245422] = true, [251480] = true }

local function ListsToraanItem(rec)
    if type(rec.items) ~= "table" then return false end
    for _, it in ipairs(rec.items) do
        if type(it) == "table" and TORAAN_ITEMS[it.itemID] then return true end
    end
    return false
end

local function Migration_7_to_8(db)
    local global = db.global
    local sv = global.scannedVendors
    local old = sv and sv[TORAAN_OLD_ID]
    if type(old) == "table" and ListsToraanItem(old) then
        local cur = sv[TORAAN_NEW_ID]
        local takeOld = type(cur) ~= "table"
            or (type(old.lastScanned) == "number" and type(cur.lastScanned) == "number"
                and old.lastScanned > cur.lastScanned)
        if takeOld then
            old.npcID = TORAAN_NEW_ID
            sv[TORAAN_NEW_ID] = old
        end
        sv[TORAAN_OLD_ID] = nil
    end
    global.schemaVersion = 8

    if HA.Addon then
        HA.Addon:Debug("CatalogStore: Migration 7→8 complete")
    end
end

-- A cost-evidence witness that settles older readings: a complete listing
-- (every row complete with a quantity) that showed more than one bundle.
local function IsCompleteMultiBundleWitness(w)
    if type(w.coverage) ~= "table" or w.coverage.complete ~= true then return false end
    if type(w.bundles) ~= "table" or #w.bundles <= 1 then return false end
    if type(w.rows) ~= "table" then return false end
    for _, row in ipairs(w.rows) do
        if type(row) ~= "table" or row.complete ~= true or row.quantity == nil then return false end
    end
    return true
end

local function IsGroupedWitness(w)
    return type(w) == "table" and type(w.group) == "table" and type(w.observedAt) == "number"
end

local function SameReader(a, b)
    return a.origin == b.origin and a.context == b.context and a.environment == b.environment
end

-- Migration 8→9: trim saved data no player surface reads. Every level is
-- type-checked: this runs first in OnEnable, outside any pcall.
--   1. Unowned catalog records drop isOwned = false and a decorID the static
--      map already gives; a record left empty is removed. Owned records stay.
--   2. Player builds only: no-decor marks for vendors with no saved scan, and
--      the coordinate and locale-name lookups, are emptied. Skipped when the
--      build cannot be told.
--   3. Unresolved cost witnesses older than a newer complete multi-bundle
--      witness from the same install, character and environment are removed,
--      as a new such listing does when it is saved.
local function Migration_8_to_9(db)
    local global = db.global

    local items = global.catalogItems
    if type(items) == "table" then
        local staticMapping = HA.DecorMapping
        for itemID, record in pairs(items) do
            if type(record) == "table" and record.isOwned ~= true then
                if record.isOwned == false then
                    record.isOwned = nil
                end
                if record.decorID and staticMapping and staticMapping[record.decorID] == itemID then
                    record.decorID = nil
                end
                if next(record) == nil then
                    items[itemID] = nil
                end
            end
        end
    end

    if HA.IsDevData and not HA.IsDevData() then
        local scanned = global.scannedVendors
        if type(scanned) ~= "table" then scanned = {} end
        local noDecor = global.noDecorVendors
        if type(noDecor) == "table" then
            for npcID in pairs(noDecor) do
                if scanned[npcID] == nil then
                    noDecor[npcID] = nil
                end
            end
        else
            global.noDecorVendors = {}
        end
        for _, key in ipairs({ "coordsUpdates", "vendorNameByLocale" }) do
            if type(global[key]) == "table" then
                wipe(global[key])
            else
                global[key] = {}
            end
        end
    end

    local evidence = global.vendorCostEvidence
    if type(evidence) == "table" then
        local changedEntries = {}
        for _, byItem in pairs(evidence) do
            if type(byItem) == "table" then
                for _, entry in pairs(byItem) do
                    local unresolved = type(entry) == "table" and entry.unresolved
                    if type(unresolved) == "table" then
                        local anchors = {}
                        for _, w in pairs(unresolved) do
                            if IsGroupedWitness(w) and IsCompleteMultiBundleWitness(w) then
                                anchors[#anchors + 1] = w
                            end
                        end
                        local removed = false
                        if #anchors > 0 then
                            for claimKey, w in pairs(unresolved) do
                                if IsGroupedWitness(w) then
                                    for _, anchor in ipairs(anchors) do
                                        if w.observedAt < anchor.observedAt
                                                and SameReader(w.group, anchor.group) then
                                            unresolved[claimKey] = nil
                                            removed = true
                                            break
                                        end
                                    end
                                end
                            end
                        end
                        if removed then
                            changedEntries[#changedEntries + 1] = entry
                        end
                    end
                end
            end
        end
        local counters = global.costEvidenceCounters
        if #changedEntries > 0 and type(counters) == "table" and type(counters.mergeSerial) == "number" then
            counters.mergeSerial = counters.mergeSerial + 1
            for _, entry in ipairs(changedEntries) do
                entry.changed = counters.mergeSerial
            end
        end
    end

    global.schemaVersion = 9

    if HA.Addon then
        HA.Addon:Debug("CatalogStore: Migration 8→9 complete")
    end
end

function CatalogStore:RunMigrations()
    if not HA.Addon or not HA.Addon.db then return end
    local db = HA.Addon.db

    -- schemaVersion has no type guarantee — a hand-edited WTF or
    -- a downgrade artifact can leave it as a non-number, and `version < 2`
    -- below would throw uncaught ("attempt to compare number with <type>"),
    -- aborting RunMigrations and, with it, the whole OnEnable chain silently.
    -- Coerce and repair rather than trust the stored value; every migration
    -- here is idempotent (each guards its own already-applied state), so
    -- falling back to 1 and re-running is safe even if the corrupt value
    -- meant "already migrated."
    local storedVersion = db.global.schemaVersion
    local version = tonumber(storedVersion)
    if not version then
        version = 1
        if HA.Addon then
            HA.Addon:Debug("CatalogStore: schemaVersion was not a number ("
                .. tostring(storedVersion) .. "), repairing to 1 and re-running migrations")
        end
        db.global.schemaVersion = version
    end

    -- No-downgrade guard. A newer stamp means a newer client wrote this
    -- file; running nothing and stamping nothing keeps the file byte-intact for
    -- the client that owns it. Fail loud (precedent core.lua:267). A later change will
    -- replace this with Foundry.DB's schema seam. On a DevBuild F:RaiseDevError
    -- throws instead of returning (Foundry.lua:44-51), so this `return` is only
    -- reached on release builds; a dev build fails loud out of Initialize by
    -- design, same precedent as core.lua:264.
    if version > 9 then
        F:RaiseDevError("CatalogStore: SavedVariables schemaVersion " .. version
            .. " is newer than this build supports (9); migrations skipped.")
        return
    end
    if version < 6 then
        WriteV5Backup(db.global, version)
    end

    if version < 2 then
        Migration_1_to_2(db)
    end

    if version < 3 then
        Migration_2_to_3(db)
    end

    if version < 4 then
        Migration_3_to_4(db)
    end

    if version < 5 then
        Migration_4_to_5(db)
    end

    if version < 6 then
        Migration_5_to_6(db)
    end

    if version < 7 then
        Migration_6_to_7(db)
    end

    if version < 8 then
        Migration_7_to_8(db)
    end

    if version < 9 then
        Migration_8_to_9(db)
    end
end

function CatalogStore:Initialize()
    if not HA.Addon or not HA.Addon.db then return end

    -- Bind local reference to catalogItems table
    ci = HA.Addon.db.global.catalogItems

    self:RunMigrations()

    -- Build reverse index (seeds from DecorMapping + runtime data)
    self:BuildDecorIndex()
    self:BuildRoomIndex()

    -- Initialize owned count from full table scan (one-time at startup)
    ownedCount = 0
    local debugStartup = HA.Addon and HA.Addon.db
        and HA.Addon.db.profile and HA.Addon.db.profile.debug
    local totalItems = 0
    if ci then
        for itemID, record in pairs(ci) do
            if not excludedDecorItems[itemID] then
                totalItems = totalItems + 1
                if record.isOwned then
                    ownedCount = ownedCount + 1
                end
            end
        end
    end

    if debugStartup then
        local staticCount = 0
        if HA.DecorMapping then
            for _ in pairs(HA.DecorMapping) do staticCount = staticCount + 1 end
        end

        local indexSize = 0
        for _ in pairs(decorOverlay) do indexSize = indexSize + 1 end

        local roomIndexSize = 0
        for _ in pairs(itemIDToRoom) do roomIndexSize = roomIndexSize + 1 end

        HA.Addon:Debug("CatalogStore: Initialized with", totalItems, "items,",
            ownedCount, "owned,", indexSize, "saved decorID overrides (" .. staticCount .. " static),",
            roomIndexSize, "room mappings,",
            "schema v" .. (HA.Addon.db.global.schemaVersion or 1))
    end
end

-- whether the persistent
-- cache holds an OWNERSHIP SIGNAL worth computing badge stats from. Record
-- presence is not that signal: a cold full scan writes name-only records for
-- every item ("Checked: 1624 Owned: 0"), and the /hs clearcache
-- command clears isOwned on every record while leaving every record that
-- still holds a name or sources in place — under a mere next(ci) check both states let a prewarm confidently
-- cache "0 owned" everywhere for a player who owns plenty. ownedCount > 0 is
-- the O(1) truth the counters already maintain. The escape hatch admits the
-- one other state where a zero is CONFIRMED true rather than unknown:
-- storage answered this session AND the live total was zero (a genuine
-- zero-decor player — HasStorageResponded true, IsWarm false, since IsWarm's
-- latch needs total > 0). A decor owner mid-first-scan is the opposite shape
-- (IsWarm true, ownedCount still 0) and stays gated to the honest "..."
-- until the scan records ownership. Not "IsWarm or" — that polarity is
-- unreachable for the zero-decor player and opens exactly the wrong window.
function CatalogStore:HasPersistedData()
    if ci == nil then return false end
    if ownedCount > 0 then return true end
    local scanner = HA.CatalogScanner
    return scanner ~= nil
        and scanner.HasStorageResponded ~= nil and scanner:HasStorageResponded() == true
        and scanner.IsWarm ~= nil and not scanner:IsWarm()
end

-------------------------------------------------------------------------------
-- Module Registration
-------------------------------------------------------------------------------

if HA.Addon then
    HA.Addon:RegisterModule("CatalogStore", CatalogStore)
end
