--[[
    Homestead - CatalogScanner Module
    Scans known decor items to populate ownership cache

    This module scans items from the vendor database using GetCatalogEntryInfoByItem.
    This works around Blizzard API limitations where:
    - Category/subcategory enumeration doesn't expose entry data
    - CreateCatalogSearcher's own results are unusable from addon code (its Set*
      filter methods are tainted); but calling it + RunSearch() DOES force-load
      housing storage as a side effect (used below by the login-force-load path
      to warm data at login with no housing UI ever opened).

    Ownership is derived from Blizzard's GetEntryTotalOwned contract
    (totalNumStored + remainingRedeemable + totalNumPlaced > 0) via
    CatalogStore:ComputeOwnedFromInfo. A positive count records ownership; a
    zero read here never clears it; the one exception is CheckOldMarks, run
    after a warm scan. Those count fields are stale-0 cold (before storage data
    loads), which is why a scan's empty reads are trusted (the first
    read, the unreported set) only when the scan started warm.

    Strategy: Scan every item a collected count uses: vendor and scanned wares,
    crafted decor, and the quest, achievement, event and drop sources, using
    the same API that tooltips use (GetCatalogEntryInfoByItem).
]]

local _, HA = ...

local CatalogScanner = {}
HA.CatalogScanner = CatalogScanner

-- Local state
local isInitialized = false
local isScanning = false
local lastScanTime = 0
local SCAN_COOLDOWN = 5 -- Minimum seconds between scans
local pendingScanTimer = nil
local scanRequestedDuringActive = false

-- Whether per-item counts are live this session. The catalog count fields
-- (totalNumStored etc.) are stale-0 until storage data loads, so a cold scan
-- reads every owned item as not-owned. This gates trust: a scan that
-- started warm may mark the first read done and fill the unreported set, and
-- IsWarm feeds, among others, the negative identity memo, HasPersistedData's
-- and the reagent index's hatches, GetReadState and the initial-scan skip. The
-- scan's own reads never clear ownership; a warm scan that found an owned item
-- also runs CheckOldMarks, which can clear marks older versions saved. Latched on the
-- first HOUSING_STORAGE_UPDATED of the session. SetOwned needs no gate (counts
-- are only > 0 warm, so it never false-positives cold).
local dataLoaded = false

-- SEPARATE, weaker one-shot -- true as soon as storage data exists
-- at all (GetDecorMaxOwnedCount > 0), which is NOT the same claim as dataLoaded
-- above (per-item counts are live). This is a PREWARM SIGNAL only; it never
-- stands in for dataLoaded. See SetupEventScanning.
local storageResponded = false

-- Whether this session's first trustworthy collection read has finished, so
-- consumers may say an item is or is not owned. Set only by a scan that
-- started with dataLoaded already true (a scan started on storageResponded
-- alone can read stale-0 per-item counts), or by the login-forced zero-decor
-- skip once storage has answered. firstReadAttempted means the read was tried
-- and could not complete; firstReadDone takes precedence over it.
local firstReadDone = false
local firstReadAttempted = false
local FIRST_READ_TIMEOUT = 60 -- seconds after the login force-load before giving up

local function SetFirstReadDone()
    if firstReadDone then return end
    firstReadDone = true
    if HA.Events then
        HA.Events:Fire("HS_CATALOG_READ_STATE")
    end
end

local function SetFirstReadAttempted()
    if firstReadDone or firstReadAttempted then return end
    firstReadAttempted = true
    if HA.Events then
        HA.Events:Fire("HS_CATALOG_READ_STATE")
    end
end

-- one-shot login force-load state. loginForceLoadAttempted guards the
-- PLAYER_ENTERING_WORLD deferred action (PEW fires every loading screen,
-- not just initial login -- see SetupLoginForceLoad). pendingSearcher
-- holds the searcher object as GC insurance against the C++-side RunSearch()
-- side effect being collected before it completes; cleared once EITHER warm
-- flag latches (TryLatchWarmFromCounts), which covers the normal case (the
-- searcher's own RunSearch() forces the real HOUSING_STORAGE_UPDATED that
-- releases it) and a build where only dataLoaded ever latches.
local loginForceLoadAttempted = false
local loginForceLoadPendingCombat = false
-- True from the moment the login force-load's RunSearch() is issued until the
-- HOUSING_STORAGE_UPDATED it forces arrives — the only way that handler can
-- tell a login-synthesized event from a genuine one. Set solely on the
-- RunSearch-success path (every earlier return leaves it false, so a search
-- that never ran can never mark an event as forced) and consumed
-- unconditionally by the next HOUSING_STORAGE_UPDATED, so it cannot latch on.
local loginForcedStorageEventPending = false
local LOGIN_FORCE_LOAD_DELAY = 5 -- seconds; settle past loading-screen noise. Tunable after live testing.
-- Write-only by design: its only job is to hold a reference, never to be read.
local pendingSearcher = nil -- luacheck: ignore 231

-- Batching settings to prevent frame hitches
local ITEMS_PER_BATCH = 20
local BATCH_DELAY = 0.01 -- seconds between batches
local SCAN_COMBAT_RETRY_DELAY = 1.0 -- seconds between combat re-checks at a batch boundary

-------------------------------------------------------------------------------
-- Ownership Detection
-------------------------------------------------------------------------------

-- Check if an item info table indicates ownership.
-- Delegates to CatalogStore:ComputeOwnedFromInfo — Blizzard's GetEntryTotalOwned
-- contract (totalNumStored + remainingRedeemable + totalNumPlaced > 0). This is
-- the single source of truth for ownership derivation. These count fields are
-- stale-0 cold (before storage data loads); a false result only skips the
-- owned write.
local function IsOwned(info)
    if not info then return false end
    return HA.CatalogStore:ComputeOwnedFromInfo(info)
end

local function BuildScanResult(itemID, info, fallbackRecordID)
    if not itemID or not info then return nil end

    local recordID = info.recordID or fallbackRecordID
    return {
        itemID = itemID,
        name = info.name,
        isOwned = IsOwned(info),
        sourceText = info.sourceText,
        recordID = recordID,
    }
end

-------------------------------------------------------------------------------
-- Ownership Cache Management (writes go through CatalogStore)
-------------------------------------------------------------------------------

-------------------------------------------------------------------------------
-- Item Collection
-------------------------------------------------------------------------------

-- Gather every item the collected counts read from the saved record: vendor
-- wares (holiday vendors in any season), scanned vendor wares, crafted decor,
-- and the quest, achievement, event and drop sources.
local function CollectAllKnownItemIDs()
    local itemIDs = {}
    local seen = {}

    -- Collect from static vendor accessors.
    if HA.VendorData and HA.VendorData.GetAllVendors and HA.VendorData.GetItemsForVendor then
        local allVendors = HA.VendorData:GetAllVendors(true)
        for _, vendor in ipairs(allVendors) do
            local vendorItems = HA.VendorData:GetItemsForVendor(vendor)
            for _, item in ipairs(vendorItems) do
                local itemID = HA.VendorData:GetItemID(item)
                if itemID and not seen[itemID] then
                    seen[itemID] = true
                    table.insert(itemIDs, {
                        itemID = itemID,
                        name = nil,  -- Will be fetched by GetItemInfo later
                    })
                end
            end
        end
    end

    -- Collect from scanned vendors (dynamic data)
    if HA.Addon and HA.Addon.db and HA.Addon.db.global.scannedVendors then
        for npcID, vendorData in pairs(HA.Addon.db.global.scannedVendors) do
            local scannedItems = vendorData.items
            if scannedItems then
                for _, item in ipairs(scannedItems) do
                    if item.itemID and not seen[item.itemID] then
                        seen[item.itemID] = true
                        table.insert(itemIDs, {
                            itemID = item.itemID,
                            name = item.name,
                        })
                    end
                end
            end
        end
    end

    -- Collect craft-only décor itemIDs. ProfessionSources is keyed by
    -- catalog itemID and is the exact domain ShouldBadgeRecipe reads via
    -- cache-only IsOwned; it also backs GetOwnedCount / GetOwnedItemsBySourceType.
    -- Shares the `seen` table with the vendor blocks above, so any itemID a vendor
    -- already inserted is skipped here — vendor records (with vendor name) win,
    -- and the craft block adds only the genuinely net-new itemIDs.
    if HA.ProfessionSources then
        for craftItemID in pairs(HA.ProfessionSources) do
            if type(craftItemID) == "number" and not seen[craftItemID] then
                seen[craftItemID] = true
                table.insert(itemIDs, {
                    itemID = craftItemID,
                    name = nil,  -- fetched during ScanItem like vendor items
                })
            end
        end
    end

    -- Items only these tables add are read to record ownership only: their
    -- catalog text is not parsed, so they gain no requirement lines. An item a
    -- block above already added keeps that entry and its parse.
    local sourceTables = { HA.QuestSources, HA.AchievementSources, HA.EventSources, HA.DropSources }
    for i = 1, 4 do
        local sources = sourceTables[i]
        if sources then
            for sourceItemID in pairs(sources) do
                if type(sourceItemID) == "number" and not seen[sourceItemID] then
                    seen[sourceItemID] = true
                    table.insert(itemIDs, {
                        itemID = sourceItemID,
                        sourceOnly = true,
                    })
                end
            end
        end
    end

    return itemIDs
end

-------------------------------------------------------------------------------
-- Catalog Scanning
-------------------------------------------------------------------------------

-- Which read paths (item, decor, room) returned an entry for any item in the running scan.
local answered = {}

-- Scan a single item by itemID
local function ScanItem(itemID)
    if not itemID or type(itemID) ~= "number" then return nil end
    if not C_HousingCatalog then
        return nil
    end

    local byItemInfo = nil

    if C_HousingCatalog.GetCatalogEntryInfoByItem then
        local itemLink = "item:" .. tostring(itemID)
        local success, info = pcall(C_HousingCatalog.GetCatalogEntryInfoByItem, itemLink, true)

        if success and info then
            answered.item = true
            if IsOwned(info) then
                return BuildScanResult(itemID, info)
            end
            -- byItem returned info with 0 counts — save raw info and defer
            -- BuildScanResult until after RecordID/RoomID probes. Some items
            -- (e.g. 244778) return stale-0 via byItem even when owned.
            byItemInfo = info
        end
    end

    local catalogStore = HA.CatalogStore
    if catalogStore and catalogStore.GetDecorIDFromItemID and catalogStore.ProbeByDecorID then
        local decorID = catalogStore:GetDecorIDFromItemID(itemID)
        if decorID then
            local info = catalogStore:ProbeByDecorID(decorID)
            if info then
                answered.decor = true
                local result = BuildScanResult(itemID, info, decorID)
                -- ProbeByDecorID already persisted owned entries with info.name.
                if result.isOwned and info.name
                        and (not catalogStore.GetItemIDFromDecorID
                            or catalogStore:GetItemIDFromDecorID(decorID) == itemID) then
                    result._persisted = true
                end
                return result
            end
        end
    end

    -- Room plans resolve only by recordID with entryType 2.
    if catalogStore and catalogStore.GetRoomIDFromItemID and catalogStore.ProbeByRoomID then
        local roomID = catalogStore:GetRoomIDFromItemID(itemID)
        if roomID then
            local info = catalogStore:ProbeByRoomID(roomID)
            if info then
                answered.room = true
                local result = BuildScanResult(itemID, info)
                -- On a room entry info.recordID is the ROOM recordID, and
                -- ProcessBatch writes result.recordID as decorID. A room result must carry no recordID.
                result.recordID = nil
                -- Room catalog text is not parsed into sources/requirements
                -- (only ownership is resolved here).
                result.sourceText = nil
                return result
            end
        end
    end

    return byItemInfo and BuildScanResult(itemID, byItemInfo) or nil
end

-- Debounced scan request — coalesces rapid housing events into a single scan
-- Forward-declared here so ScanFullCatalog's ProcessBatch can reference it
local function RequestScan()
    if pendingScanTimer then
        pendingScanTimer:Cancel()
    end
    pendingScanTimer = C_Timer.NewTimer(1.0, function()
        pendingScanTimer = nil
        if isScanning then
            -- Scan in progress — flag for rescan when it finishes
            scanRequestedDuringActive = true
        else
            local started, cooldownRemaining = CatalogScanner:ScanFullCatalog()
            if not started and cooldownRemaining then
                -- ScanFullCatalog was blocked by SCAN_COOLDOWN (the
                -- completion-rescan case: a prior scan started <5s ago).
                -- Re-arm through RequestScan's own debounce once the
                -- remaining cooldown has elapsed instead of dropping the
                -- request silently — matches ProcessBatch's own
                -- retry-until-clear idiom below (combat lockdown), just
                -- gated on cooldown instead of combat.
                C_Timer.After(cooldownRemaining, RequestScan)
            end
        end
    end)
end

-- Perform a full scan of all known items (batched for performance)
function CatalogScanner:ScanFullCatalog(callback)
    if isScanning then
        HA.Addon:Debug("Catalog scan already in progress")
        return false
    end

    local currentTime = GetTime()
    if currentTime - lastScanTime < SCAN_COOLDOWN then
        HA.Addon:Debug("Catalog scan on cooldown")
        -- report how long until the cooldown clears so callers (see
        -- RequestScan) can reschedule instead of treating this as a silent
        -- drop of the request.
        return false, SCAN_COOLDOWN - (currentTime - lastScanTime)
    end

    if not C_HousingCatalog then
        HA.Addon:Debug("C_HousingCatalog not available")
        return
    end

    isScanning = true
    lastScanTime = currentTime
    local scanStartedWarm = dataLoaded

    -- Begin batch mode on CatalogStore to suppress per-item events
    local batchOpen = false
    local batchAborted = false
    if HA.CatalogStore then
        HA.CatalogStore:BeginBatch()
        batchOpen = true
    end

    local function AbortBatch(err)
        batchAborted = true
        isScanning = false
        scanRequestedDuringActive = false
        if batchOpen then
            batchOpen = false
            if HA.CatalogStore then
                HA.CatalogStore:EndBatch()
            end
        end
        if HA.Addon then
            HA.Addon:Debug("CatalogScanner: batch aborted:", err)
        end
        if _G.geterrorhandler then
            _G.geterrorhandler()(err)
        end
    end

    HA.Addon:Debug("Starting catalog scan (item-by-item method)...")

    -- Collect all known item IDs
    local okCollect, itemList = pcall(CollectAllKnownItemIDs)
    if not okCollect then
        AbortBatch(itemList)
        return false, nil, "error"
    end
    local totalItems = #itemList
    local currentIndex = 1
    local ownedCount = 0
    local checkedCount = 0
    local noEntry = {}
    answered.item, answered.decor, answered.room = nil, nil, nil

    HA.Addon:Debug("Found", totalItems, "unique items to scan")

    if totalItems == 0 then
        isScanning = false
        if batchOpen and HA.CatalogStore then
            batchOpen = false
            HA.CatalogStore:EndBatch()
        end
        if scanStartedWarm then
            SetFirstReadDone()
        end
        HA.Addon:Debug("No items to scan - vendor database may be empty")
        if callback then callback(0, 0) end
        return
    end

    -- Process items in batches to prevent frame hitches
    local ProcessBatch
    local function ProcessBatchBody()
        -- A login or /reload forces a full ~2,200-item pass (see
        -- RunLoginStorageForceLoad), which is ~110 batches of catalog probes and
        -- store writes; landing those on combat frames because the player
        -- reloaded mid-fight is exactly the hitch the batching exists to avoid.
        -- Pause at the batch boundary and re-check until combat drops, matching
        -- UI/BadgeCalculation.lua's warm-up ProcessBatch. Resumes rather than
        -- restarts: currentIndex is untouched, so each item is still probed
        -- once, and a scan that straddles the pause keeps the invalidation
        -- semantics it already had — anything that fires a housing event
        -- meanwhile coalesces into scanRequestedDuringActive and rescans on
        -- completion (below), which is how a mid-scan change has always been
        -- corrected.
        if _G.InCombatLockdown() then
            C_Timer.After(SCAN_COMBAT_RETRY_DELAY, ProcessBatch)
            return
        end

        local batchEnd = math.min(currentIndex + ITEMS_PER_BATCH - 1, totalItems)

        for i = currentIndex, batchEnd do
            local itemData = itemList[i]
            if itemData and itemData.itemID then
                local result = ScanItem(itemData.itemID)
                if not result then noEntry[#noEntry + 1] = itemData.itemID end
                if result then
                    checkedCount = checkedCount + 1
                    if result.isOwned then
                        ownedCount = ownedCount + 1
                    end

                    -- Write to CatalogStore, the canonical ownership store.
                    if HA.CatalogStore and not result._persisted then
                        if result.isOwned then
                            -- Full path for owned items
                            HA.CatalogStore:SetOwned(result.itemID, result.name or itemData.name, result.recordID)
                        else
                            -- Not owned by this read: save the name, and the decor
                            -- ID only when the static map does not already give
                            -- it. A zero read never clears a saved collected
                            -- item, warm or cold, because the game keeps no record
                            -- of past ownership. Only /hs clearcache resets it, and
                            -- CheckOldMarks below for marks older versions saved.
                            local decorID = result.recordID
                            if HA.CatalogStore:GetDecorIDFromItemID(result.itemID) == decorID then
                                decorID = nil
                            end
                            local name = result.name or itemData.name
                            if decorID or name then
                                HA.CatalogStore:Save(result.itemID, {
                                    decorID = decorID,
                                    name = name,
                                })
                            end
                        end
                    end

                    -- Forward sourceText to SourceTextScanner for parsing
                    if result.sourceText and not itemData.sourceOnly and HA.SourceTextScanner then
                        HA.SourceTextScanner:ProcessScannedItem(result)
                    end
                end
            end
        end

        currentIndex = batchEnd + 1

        -- Continue with next batch or finish
        if currentIndex <= totalItems then
            C_Timer.After(BATCH_DELAY, ProcessBatch)
        else
            -- Scan complete
            isScanning = false

            -- An empty read means no such entry only when storage had loaded before the pass began and one of
            -- the item's own read paths answered for other items in the same pass; otherwise that path was not
            -- answering, and the item keeps counting.
            local store = HA.CatalogStore
            if scanStartedWarm and checkedCount > 0 and store then
                local trusted = {}
                for _, itemID in ipairs(noEntry) do
                    if answered.item or (answered.decor and store:GetDecorIDFromItemID(itemID))
                            or (answered.room and store:GetRoomIDFromItemID(itemID)) then
                        trusted[#trusted + 1] = itemID
                    end
                end
                store:SetUnreported(trusted)
            end

            -- The collected items this scan found are dated now. A scan that found none proves nothing.
            if scanStartedWarm and ownedCount > 0 and store then
                store:CheckOldMarks()
            end

            -- End batch mode on CatalogStore (fires single OWNERSHIP_UPDATED + CATALOG_ITEM_UPDATED)
            if batchOpen and HA.CatalogStore then
                batchOpen = false
                HA.CatalogStore:EndBatch()
            end

            if scanStartedWarm then
                SetFirstReadDone()
            end

            HA.Addon:Debug("Catalog scan complete. Checked:", checkedCount, "Owned:", ownedCount)

            -- removed an unconditional OWNERSHIP_UPDATED fire that
            -- lived here — it checked HA.Events.TriggerEvent/.FireEvent (methods
            -- that don't exist on Events), so both `if`/`elseif` conditions were
            -- always false and it always fell through to the final branch,
            -- firing on every scan regardless of whether anything actually
            -- changed, and double-firing on real changes since EndBatch above
            -- already fires OWNERSHIP_UPDATED conditionally on
            -- batchOwnershipChanged. EndBatch is the sole owner of this fire.

            if callback then
                callback(ownedCount, checkedCount)
            end

            -- If a scan was requested while we were running, schedule another
            if scanRequestedDuringActive then
                scanRequestedDuringActive = false
                RequestScan()
            end
        end
    end

    ProcessBatch = function()
        local ok, err = pcall(ProcessBatchBody)
        if not ok then
            AbortBatch(err)
        end
    end

    -- Start the first batch
    ProcessBatch()
    if batchAborted then
        return false, nil, "error"
    end
    -- symmetric with the cooldown guard's explicit `false` above --
    -- a caller can now tell "scan started" from "blocked" without inspecting
    -- isScanning itself.
    return true
end

-------------------------------------------------------------------------------
-- Event-Based Scanning
-------------------------------------------------------------------------------

-- Shared warm-latch check. Sole caller is the HOUSING_STORAGE_UPDATED handler
-- below (an earlier draft also called this from the
-- login-force-load path off a speculative pre-check; that path was removed
-- entirely -- see RunLoginStorageForceLoad's own comment -- so this is once
-- again the single latch site). Body is copied VERBATIM
-- from the original HOUSING_STORAGE_UPDATED-only handler --
-- conditions and fire sites are pinned byte-identical by
-- its regression test; do not paraphrase.
-- Returns nothing on purpose: callers must decide on the CURRENT value of
-- dataLoaded/storageResponded, never on whether an edge flipped THIS call.
-- (a this-call-edge decision on the login path created a
-- searcher against storage that was already warm, and dangled pendingSearcher.)
local function TryLatchWarmFromCounts()
    -- captured before the latch below runs, so the edge-fire
    -- guard just below can tell whether THIS call is dataLoaded's own
    -- false->true transition (this SITE fires at most once per session).
    -- EVENT CONTRACT: across BOTH fire sites in this
    -- handler, HS_CATALOG_TRUE_WARM fires at least once and at most
    -- twice per session — a decor-owning player's first fully-loaded
    -- storage event trips both edges in one dispatch. Listeners must be
    -- idempotent/debounced (the sole current listener is a 1s
    -- cancel-and-restart debounce).
    local dataLoadedBefore = dataLoaded

    -- HOUSING_STORAGE_UPDATED is the signal that storage/ownership data
    -- has loaded for this session. Latch dataLoaded so later scans may
    -- trust their empty reads — count fields are now authoritative, not
    -- stale-0. Corroborate with GetDecorTotalOwnedCount() > 0 before
    -- latching: a bare event can fire while counts are still stale-0, which
    -- would let a scan trust zero reads that are only stale. A 0-decor
    -- character never latches.
    if (C_HousingCatalog.GetDecorTotalOwnedCount and C_HousingCatalog.GetDecorTotalOwnedCount() or 0) > 0 then
        dataLoaded = true
    end

    -- dataLoaded's own false->true edge is a true-warm signal
    -- in its own right, on top of storageResponded below — keeps the
    -- re-warm-on-true-warm requirement covered even
    -- for a session where dataLoaded latches without storageResponded
    -- ever firing (e.g. GetDecorMaxOwnedCount unavailable this build).
    if dataLoaded and not dataLoadedBefore and HA.Events then
        HA.Events:Fire("HS_CATALOG_TRUE_WARM")
    end

    -- storageResponded is a SEPARATE, weaker one-shot — proves
    -- storage data exists (Blizzard's own guard,
    -- Blizzard_HouseEditorStorageFrame.lua:9-14: GetDecorMaxOwnedCount is a
    -- static cap, non-zero the instant storage loads, ownership-independent)
    -- but NOT that per-item counts are live, so this is a PREWARM SIGNAL
    -- only — it never stands in for dataLoaded above, which alone decides
    -- when a scan's empty reads are trusted. Zero-decor players
    -- (whose dataLoaded never latches) still get this fire.
    if not storageResponded
            and (C_HousingCatalog.GetDecorMaxOwnedCount and C_HousingCatalog.GetDecorMaxOwnedCount() or 0) > 0 then
        storageResponded = true
        if HA.Events then
            HA.Events:Fire("HS_CATALOG_TRUE_WARM")
        end
    end

    -- storage has now answered -- release the GC-insurance hold (if
    -- any) on a pending login-force-load searcher object. A searcher is held
    -- on EVERY login (an earlier pre-check that used to skip it was
    -- removed), so this function's own latch here is exactly what proves the
    -- HOUSING_STORAGE_UPDATED that searcher's RunSearch() forced has now
    -- dispatched -- this IS that event's handler. Gated on EITHER flag:
    -- gating on storageResponded alone stranded the hold for the whole
    -- session on a build where GetDecorMaxOwnedCount is unavailable and only
    -- dataLoaded can latch (an older behavior that still
    -- applies). Written on current state rather than a latch edge --
    -- assigning nil over nil is a no-op, so no edge tracking is needed.
    if storageResponded or dataLoaded then
        pendingSearcher = nil
    end
end

-- Acquisition read: the items the game just reported changed, and the vendor
-- whose window was open for a purchase, read one frame later so the game's
-- counts have moved. This is not a scan; the scan events are unchanged.
local pendingAcquired = {}
local pendingVendor, pendingName = nil, nil
local acquireFlushPending = false

local function FlushAcquired()
    -- No reads in combat, as the scan pauses. The queue and the pending flag
    -- are kept, so events meanwhile join this flush.
    if _G.InCombatLockdown() then
        C_Timer.After(SCAN_COMBAT_RETRY_DELAY, FlushAcquired)
        return
    end
    acquireFlushPending = false
    local queued, vendor, name = pendingAcquired, pendingVendor, pendingName
    pendingAcquired, pendingVendor, pendingName = {}, nil, nil

    local list = {}
    for itemID in pairs(queued) do list[#list + 1] = itemID end
    if HA.CatalogStore then
        HA.CatalogStore:RecordAcquired(list, vendor, name)
    end
end

local function ScheduleAcquiredFlush()
    if acquireFlushPending then return end
    acquireFlushPending = true
    C_Timer.After(0, FlushAcquired)
end

local function QueueAcquired(itemID)
    local store = HA.CatalogStore
    if not itemID or not store or store:IsOwned(itemID) then return end
    pendingAcquired[itemID] = true
    ScheduleAcquiredFlush()
end

local function QueueVendor(vendor, name)
    pendingVendor, pendingName = vendor, name
    ScheduleAcquiredFlush()
end

local function SetupEventScanning()
    local eventFrame = CreateFrame("Frame")

    -- Register for housing-related events
    eventFrame:RegisterEvent("ADDON_LOADED")

    -- These events indicate ownership may have changed
    local housingEvents = {
        "HOUSING_STORAGE_UPDATED",
        "NEW_HOUSING_ITEM_ACQUIRED",
        "HOUSING_DECOR_PLACE_SUCCESS",
        "HOUSING_DECOR_REMOVED",
        "HOUSING_STORAGE_ENTRY_UPDATED",
    }

    for _, event in ipairs(housingEvents) do
        pcall(function()
            eventFrame:RegisterEvent(event)
        end)
    end

    eventFrame:SetScript("OnEvent", function(self, event, ...)
        if event == "ADDON_LOADED" then
            local loadedAddon = ...
            -- Check if a Blizzard housing UI addon loaded
            if loadedAddon and loadedAddon:match("^Blizzard_Housing") then
                HA.Addon:Debug("Housing addon loaded:", loadedAddon)
                -- routed through RequestScan() instead of a direct,
                -- separately-timed ScanFullCatalog() call. RequestScan's own
                -- 1.0s debounce (below) already provides the same "let the
                -- housing UI settle" delay the old outer C_Timer.After(1,...)
                -- existed for, so this isn't losing that settle time — it's
                -- just not ALSO stacking a redundant second delay on top of
                -- it. This also means a HOUSING_STORAGE_UPDATED arriving
                -- around the same moment coalesces into the SAME debounced
                -- scan instead of two separate ones.
                RequestScan()
            end
        elseif event == "HOUSING_DECOR_PLACE_SUCCESS" or event == "HOUSING_DECOR_REMOVED" then
            -- placement/removal only moves an item between
            -- totalNumStored/remainingRedeemable/totalNumPlaced -- the sum
            -- ComputeOwnedFromInfo checks for ownership never changes, and a
            -- scan writes nothing else that placement/removal could affect
            -- (isOwned, decorID, name, sourceText are all static per catalog
            -- entry). A full ~220-vendor rescan on every decor placed/removed
            -- during a decorating session is a wasted pass; skip it.
            HA.Addon:Debug(event, "fired: ownership-neutral, skipping scan")
        elseif event == "HOUSING_STORAGE_ENTRY_UPDATED" then
            -- One storage entry changed: queue the item it maps to for the
            -- acquisition read. It never requests a scan. Until the session's
            -- first full read finishes, that read covers these entries, so the
            -- login storage load reads nothing per entry.
            local entry = ...
            local store = HA.CatalogStore
            if type(entry) == "table" and store and CatalogScanner:HasFirstReadCompleted() then
                if entry.entryType == 1 then
                    QueueAcquired(store:GetItemIDFromDecorID(entry.recordID))
                elseif entry.entryType == 2 then
                    QueueAcquired(store:GetItemIDFromRoomID(entry.recordID))
                end
            end
        else
            if event == "NEW_HOUSING_ITEM_ACQUIRED" then
                -- A purchase: read the open vendor's wares. Queued before the
                -- scan request below, which stays the last timer scheduled.
                local tracer = HA.VendorTracer
                if tracer then
                    local atVendor, vendor = tracer:IsAtDecorVendor()
                    if atVendor and vendor then
                        local _, itemName = ...
                        QueueVendor(vendor, itemName)
                    end
                end
            end
            if event == "HOUSING_STORAGE_UPDATED" then
                -- latch logic lives in the shared TryLatchWarmFromCounts()
                -- (see above) -- this is its sole caller. This
                -- handler still requests a scan below, subject only to the
                -- zero-decor gate immediately after.
                TryLatchWarmFromCounts()

                -- Consumed unconditionally, and after the latch above: the flag
                -- must never outlive the one event it describes, or a later
                -- genuine event inherits the skip.
                local loginForced = loginForcedStorageEventPending
                loginForcedStorageEventPending = false

                -- The login force-load synthesizes this event on every login
                -- whether or not the account has anything to find. FORBIDS:
                -- the ~2,200-probe rescan behind that forced event when the
                -- API reports zero decor owned — every probe reads unowned and
                -- dataLoaded cannot latch off a zero total, so the pass can
                -- learn no ownership. (It would still
                -- refresh cached names/sourceText; the housing UI's own
                -- ADDON_LOADED scan and any genuine storage event both still
                -- do that.) MUST NEVER BLOCK: a real storage change. It cannot
                -- — a genuine event with no force-load in flight is not gated
                -- at all, and the first decor an account ever acquires makes
                -- the total nonzero, so its event scans like any other. Requires the accessor to exist AND answer 0;
                -- a missing accessor is no information, and no information
                -- scans.
                if loginForced and C_HousingCatalog.GetDecorTotalOwnedCount
                        and C_HousingCatalog.GetDecorTotalOwnedCount() == 0 then
                    HA.Addon:Debug(event, "fired: login-forced with zero decor owned, skipping scan")
                    -- Storage answered with a zero total: this player owns
                    -- nothing, so the read is complete. Without that answer
                    -- the zero proves nothing.
                    if storageResponded then
                        SetFirstReadDone()
                    else
                        SetFirstReadAttempted()
                    end
                    return
                end
            end

            -- HOUSING_STORAGE_UPDATED / NEW_HOUSING_ITEM_ACQUIRED coalesce
            -- into a single debounced scan -- these can carry real ownership
            -- changes (storage load, purchase/loot), unlike the
            -- placement/removal pair above.
            HA.Addon:Debug(event, "fired: requesting scan")
            RequestScan()
        end
    end)
end

-- Gives the forced storage event and the scan behind it time to land. While a
-- scan is running or queued (including a cooldown retry, which leaves
-- pendingScanTimer nil), waits again rather than giving up on a read that is
-- still under way; a combat-paused scan keeps isScanning true.
local function CheckFirstReadTimeout()
    if firstReadDone then return end
    if isScanning or pendingScanTimer ~= nil or scanRequestedDuringActive
            or GetTime() - lastScanTime < SCAN_COOLDOWN then
        C_Timer.After(FIRST_READ_TIMEOUT, CheckFirstReadTimeout)
        return
    end
    SetFirstReadAttempted()
end

-- one-shot login force-load. Runs the actual force-load attempt --
-- unconditionally calls CreateCatalogSearcher():RunSearch() to force housing
-- storage to load with no housing UI ever opened (confirmed by a searcher
-- probe), whether or not storage already looks warm (see
-- below for why no pre-check short-circuits this). Reschedules itself past
-- combat rather than firing into it, matching the established project
-- convention (UI/BadgeCalculation.lua's ProcessBatch combat-retry).
local function RunLoginStorageForceLoad()
    if _G.InCombatLockdown() then
        loginForceLoadPendingCombat = true
        return
    end

    -- Unlike the HOUSING_STORAGE_UPDATED handler, this path runs off an
    -- unconditional login timer, so the namespace's existence is not implied
    -- by an event having fired -- guard it before anything below dereferences it.
    if not C_HousingCatalog then
        HA.Addon:Debug("Login storage force-load skipped: C_HousingCatalog unavailable")
        SetFirstReadAttempted()
        return
    end

    -- No pre-check short-circuit: an earlier
    -- draft skipped the searcher here whenever GetDecorTotalOwnedCount/
    -- GetDecorMaxOwnedCount already read nonzero, treating that as proof
    -- storage was fully warm. Live testing proved that's false -- those
    -- aggregate counters can read nonzero while GetCatalogEntryInfoByItem is
    -- still stale-0 (a warm /reload reproduced this: Owned read 995 right
    -- after a cold login, then 0 on the very next reload), and confirmed
    -- HOUSING_STORAGE_UPDATED never fires on its own on a warm reload -- so
    -- the short-circuit's "parity rescan" ran with untrustworthy per-item
    -- data and, because dataLoaded was already (wrongly) latched, erased
    -- real ownership. A follow-up patch (skipErasure) suppressed the erasure
    -- on that one call site but left five other dataLoaded readers exposed
    -- to the same premature latch -- the next ordinary housing event
    -- (NEW_HOUSING_ITEM_ACQUIRED etc.) reproduced the wipe through the
    -- unmodified live path.
    --
    -- Verified instead (live, 2026-08-09): calling CreateCatalogSearcher():
    -- RunSearch() when the aggregate counters already read warm is safe (no
    -- error) and DOES force a real HOUSING_STORAGE_UPDATED to fire, which
    -- then correctly reports the true owned count. So the searcher is now
    -- created unconditionally every time -- dataLoaded/storageResponded are
    -- latched ONLY by the real event handler (SetupEventScanning), exactly
    -- as it always was, so the warm trust only ever comes from a genuine
    -- engine signal.
    if type(C_HousingCatalog.CreateCatalogSearcher) ~= "function" then
        HA.Addon:Debug("Login storage force-load skipped: CreateCatalogSearcher unavailable")
        SetFirstReadAttempted()
        return
    end

    -- No Set* filter calls on the searcher -- RunSearch() unconfigured is the
    -- safe/untainted call (every Set* method carries
    -- SecretArguments="AllowedWhenUntainted"; RunSearch() carries none).
    local createOk, searcher = pcall(C_HousingCatalog.CreateCatalogSearcher)
    if not createOk or not searcher then
        HA.Addon:Debug("Login storage force-load: CreateCatalogSearcher failed:", searcher)
        SetFirstReadAttempted()
        return
    end

    local runOk, runErr = pcall(searcher.RunSearch, searcher)
    if not runOk then
        HA.Addon:Debug("Login storage force-load: RunSearch failed:", runErr)
        SetFirstReadAttempted()
        return
    end

    -- GC insurance against the C++-side effect being collected before it
    -- completes. Cleared inside TryLatchWarmFromCounts once either flag
    -- latches (the HOUSING_STORAGE_UPDATED this RunSearch() call triggers) --
    -- no separate timeout timer needed.
    pendingSearcher = searcher

    -- The search is away; the HOUSING_STORAGE_UPDATED it forces is this
    -- session's login-synthesized one. Set last, so none of the failure exits
    -- above can attribute a genuine event to a search that never ran.
    loginForcedStorageEventPending = true

    C_Timer.After(FIRST_READ_TIMEOUT, CheckFirstReadTimeout)
end

-- Registers a SEPARATE frame from SetupEventScanning's -- that frame's
-- OnEvent treats every non-ADDON_LOADED event as "housing event, request a
-- scan" (see above), so adding PLAYER_ENTERING_WORLD/PLAYER_REGEN_ENABLED to
-- it would wrongly fire RequestScan() on every ordinary loading screen, not
-- just initial login. Shape copied from CalendarDetector:Initialize (own
-- frame, session-scoped one-shot guard for PEW firing every loading screen).
local function SetupLoginForceLoad()
    local frame = CreateFrame("Frame")
    frame:RegisterEvent("PLAYER_ENTERING_WORLD")
    frame:RegisterEvent("PLAYER_REGEN_ENABLED")
    frame:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_ENTERING_WORLD" then
            if loginForceLoadAttempted then return end
            loginForceLoadAttempted = true
            C_Timer.After(LOGIN_FORCE_LOAD_DELAY, RunLoginStorageForceLoad)
        elseif event == "PLAYER_REGEN_ENABLED" then
            if loginForceLoadPendingCombat then
                loginForceLoadPendingCombat = false
                RunLoginStorageForceLoad()
            end
        end
    end)
end

-------------------------------------------------------------------------------
-- Initialization
-------------------------------------------------------------------------------

-- Whether storage/ownership data has loaded for this session (see the
-- dataLoaded warm-gate above). Exposed so other modules can gate their own
-- session-only negative-caching decisions on the same single source of
-- truth CatalogScanner already tracks, instead of re-deriving warmness.
function CatalogScanner:IsWarm()
    return dataLoaded
end

-- whether storage answered AT ALL this session —
-- the weak half of the two-flag split, exposed for consumers that need to
-- distinguish "storage answered and the live total is zero" (a zero-decor
-- player's CONFIRMED-true zero) from "storage never answered" (unknown).
-- It never stands in for IsWarm/dataLoaded above.
function CatalogScanner:HasStorageResponded()
    return storageResponded
end

-- Whether this session's first trustworthy collection read has finished.
-- Until it has, nothing may say an item is owned or not owned.
function CatalogScanner:HasFirstReadCompleted()
    return firstReadDone
end

-- Whether the first read was tried and could not finish. A later completed
-- read does not clear it, so check HasFirstReadCompleted first.
function CatalogScanner:HasFirstReadAttempted()
    return firstReadAttempted
end

-- What a display may say about the collection: state, stale, countsLive.
-- state is "ready" (ownership can be drawn), "notRead" (the read finished or
-- gave up with nothing trustworthy) or "counting" (wait). Until this
-- session's read lands, last session's saved ownership is enough to draw.
-- stale: drawing from that saved ownership because the read was tried and
-- could not finish. countsLive: catalog placed, stored and redeemable counts
-- are this session's; they read 0 until the first read lands.
function CatalogScanner:GetReadState()
    local done = self:HasFirstReadCompleted()
    local state
    if done then
        -- "IsWarm or" is safe here, though HasPersistedData warns against it:
        -- the first read latches only once a warm-started scan has recorded
        -- ownership, so the mid-scan zero is past.
        state = (self:IsWarm() or HA.CatalogStore:HasPersistedData()) and "ready" or "notRead"
    elseif HA.CatalogStore:HasPersistedData() then
        state = "ready"
    else
        state = self:HasFirstReadAttempted() and "notRead" or "counting"
    end
    local ready = state == "ready"
    return state, ready and not done and self:HasFirstReadAttempted(), ready and done
end

function CatalogScanner:Initialize()
    if isInitialized then return end

    -- Set up event-based scanning
    SetupEventScanning()

    -- set up the one-shot login force-load (searcher side effect)
    SetupLoginForceLoad()

    -- Do an initial scan after a delay
    C_Timer.After(3, function()
        if C_HousingCatalog and C_HousingCatalog.GetCatalogEntryInfoByItem then
            -- don't scan cold — before dataLoaded latches, count fields
            -- read stale-0, so this would burn ~2,200 API calls for zero learned
            -- data (observed live: "Checked: 1624 Owned: 0"); the existing
            -- HOUSING_STORAGE_UPDATED handler below already re-requests a full
            -- scan the moment it latches, so skipping here loses no coverage.
            -- Zero-decor accounts never latch dataLoaded and so never
            -- get an initial scan either, but that's a no-op regardless — the
            -- cache stays empty because nothing was ever going to be found.
            if not CatalogScanner:IsWarm() then
                HA.Addon:Debug("Initial catalog scan skipped: not warm yet; "
                    .. "HOUSING_STORAGE_UPDATED will trigger the real scan once data loads")
                return
            end
            HA.Addon:Debug("Attempting initial catalog scan...")
            CatalogScanner:ScanFullCatalog()
        end
    end)

    isInitialized = true
    HA.Addon:Debug("CatalogScanner initialized (item-by-item method)")
end

-------------------------------------------------------------------------------
-- Manual Commands
-------------------------------------------------------------------------------

-- Manual scan command
function CatalogScanner:ManualScan()
    local L = HA.L or {}
    local started, cooldownRemaining, reason = self:ScanFullCatalog(function(owned, checked)
        HA.Addon:Print("Catalog scan complete.")
        HA.Addon:Print("  Decor checked:", checked)
        HA.Addon:Print("  Decor collected:", owned)

        -- Show API total for comparison
        if C_HousingCatalog and C_HousingCatalog.GetDecorTotalOwnedCount then
            local apiTotal = C_HousingCatalog.GetDecorTotalOwnedCount()
            HA.Addon:Print("  Game reports total collected:", apiTotal)
            if owned < apiTotal then
                HA.Addon:Print("  Note: You have collected decor that is not in Homestead's vendor data.")
                HA.Addon:Print("  These may be from quests, achievements, or drops.")
            end
        end

        if checked == 0 then
            HA.Addon:Print("  Warning: No items found in vendor database.")
            HA.Addon:Print("  Visit vendors to scan their inventory.")
        end
    end)
    if started == false then
        if cooldownRemaining then
            HA.Addon:Print(L["Catalog scan is on cooldown. Try again in a few seconds."] or "Catalog scan is on cooldown. Try again in a few seconds.")
        elseif reason ~= "error" then
            HA.Addon:Print(L["A catalog scan is already in progress."] or "A catalog scan is already in progress.")
        end
    end
end

-- Debug scan to show raw API data for sample items
function CatalogScanner:DebugScan()
    if not C_HousingCatalog then
        HA.Addon:Debug("C_HousingCatalog not available")
        return
    end

    HA.Addon:Debug("=== Debug Catalog Scan ===")

    -- Show API totals
    local totalOwned = C_HousingCatalog.GetDecorTotalOwnedCount and C_HousingCatalog.GetDecorTotalOwnedCount() or "N/A"
    local maxOwned = C_HousingCatalog.GetDecorMaxOwnedCount and C_HousingCatalog.GetDecorMaxOwnedCount() or "N/A"
    HA.Addon:Debug("API Total Owned:", totalOwned)
    HA.Addon:Debug("API Max Owned:", maxOwned)

    -- Show known item count
    local itemList = CollectAllKnownItemIDs()
    HA.Addon:Debug("Known items in database:", #itemList)

    -- Show cache size
    local cacheSize = HA.CatalogStore and HA.CatalogStore:GetOwnedCount() or 0
    HA.Addon:Debug("Items in ownership cache:", cacheSize)

    -- Test a few items
    HA.Addon:Debug("--- Sample Item Checks ---")
    local sampleCount = 0
    for _, itemData in ipairs(itemList) do
        if sampleCount >= 5 then break end
        if itemData.itemID then
            local itemLink = "item:" .. itemData.itemID
            local info = C_HousingCatalog.GetCatalogEntryInfoByItem(itemLink, true)
            if info then
                sampleCount = sampleCount + 1
                local owned = IsOwned(info) and "YES" or "NO"
                HA.Addon:Debug(string.format("  %d: %s - Owned: %s (stored:%d placed:%d)",
                    itemData.itemID,
                    info.name or "Unknown",
                    owned,
                    info.totalNumStored or 0,
                    info.totalNumPlaced or 0
                ))
            end
        end
    end

    if sampleCount == 0 then
        HA.Addon:Debug("  No items could be checked. Visit vendors to populate database.")
    end
end

-- Get current scan stats
function CatalogScanner:GetStats()
    local itemList = CollectAllKnownItemIDs()
    local cacheSize = HA.CatalogStore and HA.CatalogStore:GetOwnedCount() or 0

    local apiTotal = 0
    if C_HousingCatalog and C_HousingCatalog.GetDecorTotalOwnedCount then
        apiTotal = C_HousingCatalog.GetDecorTotalOwnedCount()
    end

    return {
        knownItems = #itemList,
        cachedOwned = cacheSize,
        apiTotalOwned = apiTotal,
        isScanning = isScanning,
    }
end

-------------------------------------------------------------------------------
-- Module Registration
-------------------------------------------------------------------------------

-- Register with main addon when it's ready
if HA.Addon then
    HA.Addon:RegisterModule("CatalogScanner", CatalogScanner)
end
