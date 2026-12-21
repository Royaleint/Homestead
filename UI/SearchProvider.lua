--[[
    Homestead - SearchProvider
    Search index and query engine for vendor/item discovery

    Builds a lightweight index of vendor metadata + item IDs, resolves item names
    at query time via HA.GetItemName (then the housing catalog's name where the
    client has none), so a name that loads later reaches the consumers that
    listen for it. Batched pre-warming populates WoW's item cache
    on first search focus.

    Consumers: MapSidePanel (search bar UI + result rendering), the Decor Browser's
    result page. Each result carries nameMatch (the text is in its own name or number),
    and a decor item a vendor sells is one "vendorItem" row naming a single vendor.
]]

local _, HA = ...
local L = HA.L

local SearchProvider = {}
HA.SearchProvider = SearchProvider

local searchIndex = nil
local catalogMissState = {}  -- itemID -> catalog read state when a live catalog read found no name
local readState = false      -- the catalog read state, read once per Search
local preWarmed = false
local indexRevision = 0
local initialized = false
local VD  -- VendorData reference, set in Initialize
local NON_VENDOR_SOURCE_DESCRIPTORS = {
    { tableKey = "QuestSources", type = "quest", nameField = "questName" },
    { tableKey = "AchievementSources", type = "achievement", nameField = "achievementName", extraField = "category" },
    { tableKey = "ProfessionSources", type = "profession", nameField = "recipeName", extraField = "profession" },
    { tableKey = "EventSources", type = "event", nameField = "vendorName" },
    { tableKey = "DropSources", type = "drop", nameField = "mobName", extraField = "zone" },
    { tableKey = "ShopSources", type = "shop", nameField = "name" },
    { tableKey = "TaleboundSources", type = "talebound", nameField = "mode" },
}

local function ForEachNonVendorSourceItem(callback)
    if type(callback) ~= "function" then return end
    local excluded = HA.Constants and HA.Constants.ExcludedDecorItems or {}

    for _, descriptor in ipairs(NON_VENDOR_SOURCE_DESCRIPTORS) do
        local sourceTable = HA[descriptor.tableKey]
        if sourceTable then
            for itemID, data in pairs(sourceTable) do
                if type(itemID) == "number" and not excluded[itemID] then
                    callback(itemID, descriptor.type, descriptor.nameField, data, descriptor.extraField)
                end
            end
        end
    end
end

-------------------------------------------------------------------------------
-- Lifecycle
-------------------------------------------------------------------------------

function SearchProvider:Initialize()
    if initialized then return end
    initialized = true

    VD = HA.VendorData

    if HA.Events then
        HA.Events:RegisterCallback("VENDOR_SCANNED", function()
            SearchProvider:Invalidate()
        end)
        HA.Events:RegisterCallback("ACTIVE_HOLIDAYS_CHANGED", function()
            SearchProvider:Invalidate()
        end)
    end
end

function SearchProvider:Invalidate()
    searchIndex = nil
    wipe(catalogMissState)
    indexRevision = indexRevision + 1
end

function SearchProvider:GetRevision()
    return indexRevision
end

-- dev-only debug accessor for the /hs debug membudget walker.
-- Returns nil if the index hasn't been built yet (lazy -- first search or
-- side-panel open) so the caller can report "not measurable" instead of a
-- misleading 0 KB for an index that just hasn't warmed.
function SearchProvider:GetDebugIndex()
    return searchIndex
end

-------------------------------------------------------------------------------
-- Pre-Warm (batched fire-and-forget GetItemInfo)
-------------------------------------------------------------------------------

function SearchProvider:PreWarm()
    if preWarmed or not VD then return end
    preWarmed = true

    local seen = {}
    local allItems = {}
    local function AddItemID(itemID)
        if itemID and not seen[itemID] then
            seen[itemID] = true
            allItems[#allItems + 1] = itemID
        end
    end

    local allVendors = VD:GetAllVendors(true)
    for _, vendor in ipairs(allVendors) do
        local itemIDs = VD:GetMergedItemIDs(vendor)
        if itemIDs then
            for _, itemID in ipairs(itemIDs) do
                AddItemID(itemID)
            end
        end
    end

    ForEachNonVendorSourceItem(function(itemID)
        AddItemID(itemID)
    end)

    -- Batch: 100 items per tick to avoid frame hitch.
    -- C_Item.RequestLoadItemDataByID is the modern cache-warm API; the
    -- deprecated global GetItemInfo also did this as a side effect.
    local idx = 1
    local function ProcessBatch()
        local batchEnd = math.min(idx + 99, #allItems)
        for i = idx, batchEnd do
            C_Item.RequestLoadItemDataByID(allItems[i])
        end
        idx = batchEnd + 1
        if idx <= #allItems then
            C_Timer.After(0.01, ProcessBatch)
        end
    end
    ProcessBatch()
end

-------------------------------------------------------------------------------
-- Index (built lazily on first Search)
-------------------------------------------------------------------------------

-- Adds a field to match text on its own line, so a query never matches across two fields. A field already
-- contained in one line adds nothing.
local function AddLine(text, line)
    if not line or line == "" then return text end
    line = line:lower()
    if text == "" then return line end
    if text:find(line, 1, true) then return text end
    return text .. "\n" .. line
end

local function BuildIndex()
    if searchIndex or not VD then return end
    searchIndex = { vendorItems = {}, sourceItems = {}, listed = {} }

    -- Vendor → items mapping (names resolved at query time)
    local allVendors = VD:GetAllVendors(true)
    local VF = HA.VendorFilter
    for _, vendor in ipairs(allVendors) do
        if vendor.npcID and not VF.IsHiddenOnThisBuild(vendor) then
            local itemIDs = VD:GetMergedItemIDs(vendor)
            local items = {}
            if itemIDs then
                for _, itemID in ipairs(itemIDs) do
                    if itemID then
                        items[#items + 1] = { itemID = itemID, name = nil, nameLower = nil }
                    end
                end
            end
            -- Both positions' shipped zone and subzone, the vendor's note, then the client's names for them.
            local otherMapID, _, _, otherZone, otherSubzone = VD:GetOtherPosition(vendor)
            local places = AddLine(AddLine(AddLine("", vendor.zone), vendor.subzone), vendor.notes)
            places = AddLine(AddLine(places, otherZone), otherSubzone)
            places = AddLine(places, vendor.mapID and VF.GetMapName(vendor.mapID))
            places = AddLine(places, vendor.areaID and VF.GetAreaName(vendor.areaID))
            places = AddLine(places, otherMapID and VF.GetMapName(otherMapID))
            for _, site in ipairs(vendor.locations or {}) do
                places = AddLine(AddLine(places, site.zone), site.subzone)
                places = AddLine(places, VF.GetMapName(site.mapID))
            end
            searchIndex.vendorItems[vendor.npcID] = {
                vendor = vendor,
                nameLower = (vendor.name or ""):lower(),
                placesLower = places,
                items = items,
            }
        end
    end

    -- Item-first index for non-vendor sources (names resolved lazily at query time)
    local SM = HA.SourceManager
    ForEachNonVendorSourceItem(function(itemID, sourceType, nameField, data, extraField)
        local entry = searchIndex.sourceItems[itemID]
        if not entry then
            entry = {
                itemName = nil,
                itemNameLower = nil,
                sources = {},
            }
            searchIndex.sourceItems[itemID] = entry
        end

        local searchText = (data[nameField] or ""):lower()
        if sourceType == "event" and data.event then
            local eventText = data.event:lower()
            if eventText ~= "" and not searchText:find(eventText, 1, true) then
                searchText = searchText ~= ""
                    and (searchText .. " " .. eventText)
                    or eventText
            end
        end
        if extraField then
            searchText = AddLine(searchText, data[extraField])
        elseif sourceType == "event" then
            searchText = AddLine(searchText, L["Holiday event"])
        elseif sourceType == "quest" and data.questID then
            -- The quest giver's shipped English name, and the client's name for the quest's map.
            local starter = SM:GetQuestStarter(data.questID)
            searchText = AddLine(searchText, starter and starter.name)
            local mapID = SM:GetQuestMap(data.questID)
            searchText = AddLine(searchText, mapID and VF.GetMapName(mapID))
        end

        entry.sources[#entry.sources + 1] = {
            type = sourceType,
            searchText = searchText,
            data = data,
        }
    end)
end

-- The housing catalog's name for an item the client supplies no name for, as the Browser list shows it: the name
-- CatalogStore already holds, then, when live is set, one catalog read. A found name is final. A live miss is
-- asked again only after the catalog read state changes or the index is invalidated, so a keystroke costs no
-- catalog read per unresolved item.
local catalogNames = {}

local function CatalogItemName(itemID, live)
    local name = catalogNames[itemID]
    if name then return name end
    local record = HA.CatalogStore:Get(itemID)
    name = record and record.name
    if not name or name == "" then
        if not live or catalogMissState[itemID] == readState then return nil end
        local _, info = HA.CatalogStore:ReadOwnershipEntry(itemID)
        name = info and info.name
        if not name or name == "" then
            catalogMissState[itemID] = readState
            return nil
        end
    end
    catalogNames[itemID] = name
    return name
end

-- The client's item name, else the catalog's. Only items of the non-vendor sources may cost a live catalog read.
local function ResolveItemName(itemID, live)
    return HA.GetItemName(itemID) or CatalogItemName(itemID, live)
end

local function ResolveIndexedItemName(itemID, entry)
    if not entry then return nil, nil end
    if entry.itemNameLower then
        return entry.itemName, entry.itemNameLower
    end

    local itemName = ResolveItemName(itemID, true)
    if itemName then
        entry.itemName = itemName
        entry.itemNameLower = itemName:lower()
        return itemName, entry.itemNameLower
    end

    return nil, nil
end

-- The vendors the item's own source list names, kept for the life of the index.
local function ListedSellers(itemID)
    local set = searchIndex.listed[itemID]
    if not set then
        set = VD:ListedSellerIDs(itemID)
        searchIndex.listed[itemID] = set
    end
    return set
end

-- Whether the text is in the item's own name, or is its item or decor number.
local function IsNameMatch(itemID, itemNameLower, query, queryNum, decorItemID)
    if queryNum and (itemID == queryNum or itemID == decorItemID) then return true end
    return itemNameLower ~= nil and itemNameLower:find(query, 1, true) ~= nil
end

-------------------------------------------------------------------------------
-- Search
-- Matching ignores source filter; consumers apply panelSourceFilter for display.
-------------------------------------------------------------------------------

function SearchProvider:Search(query, options)
    BuildIndex()
    if not searchIndex then return {} end
    readState = HA.CatalogScanner and HA.CatalogScanner:GetReadState() or false

    query = query:match("^%s*(.-)%s*$"):lower()
    local queryNum = tonumber(query)
    local decorItemID = queryNum and HA.CatalogStore:GetItemIDFromDecorID(queryNum)
    local includeItemResults = type(options) == "table" and options.includeItemResults == true

    -- Respect faction filter setting; options.anyFaction lists other-faction vendors whatever it says
    local VF = HA.VendorFilter
    local showOpposite = not VF or VF.ShouldShowOppositeFaction()
    local anyFaction = type(options) == "table" and options.anyFaction == true
    local listed = type(options) == "table" and options.listed

    -- When the faction skip below runs, every vendor that passes it is one this character can use.
    local skipsOpposite = not showOpposite and not anyFaction
    local excluded = HA.Constants and HA.Constants.ExcludedDecorItems or {}
    -- Decor a vendor sells: the vendor chosen for each item, that vendor's rank, and the item's name.
    local sold, soldRank, soldName
    if includeItemResults then sold, soldRank, soldName = {}, {}, {} end

    local results = {}
    for npcID, entry in pairs(searchIndex.vendorItems) do repeat
        -- Apply the caller's visibility rule to the vendor and its wares before choosing a seller.
        if listed and not listed(entry.vendor) then break end
        if skipsOpposite and not VF.CanUseVendor(entry.vendor) then break end

        local matchCount = 0
        local matchType = nil
        local matchedItems = nil  -- set of matched itemIDs (item-level matches only)
        local rank = nil          -- worked out on the vendor's first seller candidate

        -- The client's name for the vendor too, once the client has given it.
        if not entry.clientLower then
            local name = VD:GetVendorName(entry.vendor)
            entry.clientLower = name ~= entry.vendor.name and name and name:lower() or nil
        end

        -- Vendor / zone / subzone name match
        local nameHit = entry.nameLower:find(query, 1, true) ~= nil
            or entry.clientLower ~= nil and entry.clientLower:find(query, 1, true) ~= nil
        local vendorMatched = nameHit or entry.placesLower:find(query, 1, true) ~= nil
        if vendorMatched then
            matchType = "vendor"
            matchCount = #entry.items
        end

        -- Decor rows need every vendor's wares walked; otherwise only a vendor not matched above is.
        if sold or not vendorMatched then
            for _, item in ipairs(entry.items) do
                local byNumber = queryNum ~= nil and (item.itemID == queryNum or npcID == queryNum
                    or decorItemID ~= nil and item.itemID == decorItemID)
                -- Resolve name lazily (may have been nil at index time)
                if not item.nameLower and (sold or not byNumber) then
                    local name = ResolveItemName(item.itemID)
                    if name then
                        item.name = name
                        item.nameLower = name:lower()
                    end
                end
                -- The item's own name or number. An NPC ID match is the vendor's, not the item's.
                local own = queryNum ~= nil and (item.itemID == queryNum
                        or decorItemID ~= nil and item.itemID == decorItemID)
                    or item.nameLower ~= nil and item.nameLower:find(query, 1, true) ~= nil

                if not vendorMatched and (own or queryNum ~= nil and npcID == queryNum) then
                    matchCount = matchCount + 1
                    if not matchedItems then matchedItems = {} end
                    matchedItems[item.itemID] = true
                end

                -- A vendor the item's own source list names may be the one its decor row shows.
                if sold and own and not excluded[item.itemID] and ListedSellers(item.itemID)[npcID] then
                    if not rank then
                        rank = ((skipsOpposite or VF.CanUseVendor(entry.vendor)) and 0 or 2)
                            + (VD:IsVendorSellingNow(entry.vendor) and 0 or 1)
                    end
                    local itemID = item.itemID
                    local chosen = sold[itemID]
                    if not chosen or rank < soldRank[itemID]
                            or rank == soldRank[itemID] and VD:VendorNameBefore(entry.vendor, chosen) then
                        sold[itemID], soldRank[itemID] = entry.vendor, rank
                    end
                    soldName[itemID] = soldName[itemID] or item.name
                end
            end
            if not vendorMatched and matchCount > 0 then matchType = "item" end
        end

        if matchType then
            results[#results + 1] = {
                resultType = "vendor",
                vendor = VD:GetUsableSpot(entry.vendor),
                matchCount = matchCount,
                matchType = matchType,
                matchedItems = matchedItems,  -- nil for vendor matches (all items relevant)
                nameMatch = nameHit or queryNum ~= nil and npcID == queryNum,
            }
        end
    until true end

    -- Matches on the vendor's own name or number first, then vendor-text matches, then alphabetical
    table.sort(results, function(a, b)
        if a.nameMatch ~= b.nameMatch then return a.nameMatch end
        if a.matchType ~= b.matchType then return a.matchType == "vendor" end
        return VD:VendorNameBefore(a.vendor, b.vendor)
    end)

    if not includeItemResults then
        return results
    end

    local itemResults = {}
    local emittedItems = {}
    local vendorCoveredItems = {}

    for _, result in ipairs(results) do
        if result.matchType == "vendor" then
            local vendorItemIDs = VD and VD:GetMergedItemIDs(result.vendor)
            if vendorItemIDs then
                for _, vendorItemID in ipairs(vendorItemIDs) do
                    vendorCoveredItems[vendorItemID] = true
                end
            end
        elseif result.matchedItems then
            for vendorItemID in pairs(result.matchedItems) do
                vendorCoveredItems[vendorItemID] = true
            end
        end
    end

    -- Decor a vendor sells is one row naming the vendor chosen above, whatever other sources the item has.
    for itemID, vendor in pairs(sold) do
        local itemName = soldName[itemID]
        if itemName then
            local entry = searchIndex.vendorItems[vendor.npcID]
            local spot = VD:GetUsableSpot(vendor)
            if entry.sourceSpot ~= spot then
                entry.source, entry.sourceSpot = HA.SourceManager:BuildVendorSource(nil, spot), spot
            end
            itemResults[#itemResults + 1] = {
                resultType = "item",
                itemID = itemID,
                itemName = itemName,
                sourceType = "vendor",
                section = "vendorItem",
                sourceData = entry.source,
                matchType = "item",
                nameMatch = true,
            }
            emittedItems[itemID] = true
        end
    end

    for itemID, entry in pairs(searchIndex.sourceItems) do
        if not vendorCoveredItems[itemID] and not emittedItems[itemID] then
            local itemName, itemNameLower = ResolveIndexedItemName(itemID, entry)
            local matched = false

            if queryNum and itemName
                    and (itemID == queryNum or (decorItemID and itemID == decorItemID)) then
                local primarySource = entry.sources[1]
                itemResults[#itemResults + 1] = {
                    resultType = "item",
                    itemID = itemID,
                    itemName = itemName,
                    sourceType = primarySource.type,
                    sourceData = primarySource.data,
                    matchType = "item",
                    nameMatch = IsNameMatch(itemID, itemNameLower, query, queryNum, decorItemID),
                }
                emittedItems[itemID] = true
                matched = true
            end

            if not matched then
                for _, source in ipairs(entry.sources) do
                    if source.searchText ~= "" and source.searchText:find(query, 1, true) then
                        if itemName then
                            itemResults[#itemResults + 1] = {
                                resultType = "item",
                                itemID = itemID,
                                itemName = itemName,
                                sourceType = source.type,
                                sourceData = source.data,
                                matchType = "source",
                                nameMatch = IsNameMatch(itemID, itemNameLower, query, queryNum, decorItemID),
                            }
                            emittedItems[itemID] = true
                            matched = true
                        end
                        break
                    end
                end
            end

            if not matched and itemNameLower and itemNameLower:find(query, 1, true) then
                local primarySource = entry.sources[1]
                itemResults[#itemResults + 1] = {
                    resultType = "item",
                    itemID = itemID,
                    itemName = itemName,
                    sourceType = primarySource.type,
                    sourceData = primarySource.data,
                    matchType = "item",
                    nameMatch = true,
                }
                emittedItems[itemID] = true
            end
        end
    end

    -- Group item-first results by section (decor a vendor sells, then Profession / Quest /
    -- Achievement / Event / Shop / Drop) so the panel can emit section headers on section
    -- transitions. Name matches first, then alphabetical within each group.
    local SOURCE_TYPE_ORDER = {
        vendorItem = 0, profession = 1, quest = 2, achievement = 3, event = 4, shop = 5, talebound = 6, drop = 7,
    }
    table.sort(itemResults, function(a, b)
        local ao = SOURCE_TYPE_ORDER[a.section or a.sourceType] or 99
        local bo = SOURCE_TYPE_ORDER[b.section or b.sourceType] or 99
        if ao ~= bo then return ao < bo end
        if a.nameMatch ~= b.nameMatch then return a.nameMatch end
        local an, bn = a.itemName or "", b.itemName or ""
        local c = HA.CompareNames(an, bn)
        if c ~= 0 then return c < 0 end
        if an ~= bn then return an < bn end
        return a.itemID < b.itemID
    end)

    for _, itemResult in ipairs(itemResults) do
        results[#results + 1] = itemResult
    end

    return results
end

-- A decor result is a general recommendation. Resolve it as the row draws, so a wallet
-- or location change need not rebuild the index. Keep its matched source as fallback.
function SearchProvider.SourceOf(r)
    if r.section == "vendorItem" then
        local npcID = r.sourceData.npcID
        local sources = HA.SourceManager:GetAllSources(r.itemID)
        local seller = HA.BadgeCalculation and HA.BadgeCalculation:RecommendedSeller(r.itemID, sources)
        if seller then return seller.data end
        for _, source in ipairs(sources) do
            if source.type == "vendor" and source.data and source.data.npcID == npcID then
                return source.data
            end
        end
    end
    return r.sourceData
end

-- Whether a row with this name, kind (0 vendor, 1 decor) and ID goes before the picked entry: names in list order
-- (HA.CompareNames), then a vendor before decor, then the lower ID.
local function Tier1Before(name, kind, id, entry)
    local c = HA.CompareNames(name, entry.name)
    if c ~= 0 then return c < 0 end
    if kind ~= entry.kind then return kind < entry.kind end
    return id < entry.id
end

-- The first max kept results in the order a suggestion list shows them, and how many were kept. Results that
-- matched on their own name or number come first, A to Z across vendors and decor (a vendor before decor of the
-- same name); the rest follow in the order given. keep(result), when given, drops results.
function SearchProvider.Suggest(results, keep, max)
    local n, picked, rest = 0, {}, {}
    for _, r in ipairs(results) do
        if not keep or keep(r) then
            n = n + 1
            if r.nameMatch then
                local name, kind, id
                if r.vendor then
                    name, kind, id = HA.VendorData:GetVendorOrderName(r.vendor) or "", 0, r.vendor.npcID
                else
                    name, kind, id = r.itemName or "", 1, r.itemID
                end
                local count = #picked
                if count < max or Tier1Before(name, kind, id, picked[count]) then
                    local i = math.min(count + 1, max)
                    while i > 1 and Tier1Before(name, kind, id, picked[i - 1]) do
                        picked[i] = picked[i - 1]
                        i = i - 1
                    end
                    picked[i] = { r = r, name = name, kind = kind, id = id }
                end
            elseif #rest < max then
                rest[#rest + 1] = r
            end
        end
    end

    local rows = {}
    for i, entry in ipairs(picked) do rows[i] = entry.r end
    for _, r in ipairs(rest) do
        if #rows >= max then break end
        rows[#rows + 1] = r
    end
    return rows, n
end
