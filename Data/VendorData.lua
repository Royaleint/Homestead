--[[
    Homestead - VendorData
    Unified vendor data access layer

    This module provides:
    - Unified access to the static vendor tables and scanned vendor data
    - Query functions for finding vendors by item, location, or name
    - Merging of scanned vendor data with the static tables

    The static authority at runtime is VendorIdentity (who a vendor is and
    where) plus VendorOffers (what they sell and what it costs), with
    EndeavorsData and EventSources alongside them. Data/VendorDatabase.lua is
    a build-time seed for the generators: it is in neither .toc and never
    loads, so nothing here may read it.
]]

local _, HA = ...
local L = HA.L or {}
local excludedDecorItems = HA.Constants and HA.Constants.ExcludedDecorItems or {}

local VendorData = {}
HA.VendorData = VendorData

-------------------------------------------------------------------------------
-- Vendor Name to NPC ID Mapping
-- Maps official vendor names (as they appear in C_HousingCatalog source data)
-- to their NPC IDs in VendorIdentity. Some vendors have multiple NPC IDs
-- due to appearing in multiple locations.
-------------------------------------------------------------------------------

VendorData.VendorNameToNPC = {
    -- Housing hub vendors (Razorwind Shores / Founder's Point)
    ["\"High Tides\" Ren"] = {231012, 255222, 255325},
    ["\"Len\" Splinthoof"] = {255228, 255326},
    ["\"Yen\" Malone"] = {255230, 255319},
    ["Argan Hammerfist"] = {255218},
    ["Balen Starfinder"] = {255216},
    ["Botanist Boh'an"] = {255301},
    ["Faarden the Builder"] = {255213},
    ["Gronthul"] = {255278},
    ["Jehzar Starfall"] = {255298},
    ["Klasa"] = {256750},
    ["Lefton Farrer"] = {255299},
    ["Lonomia"] = {240465},
    ["Shon'ja"] = {255297},
    ["The Last Architect"] = {248854, 253596},
    ["Trevor Grenner"] = {255221},
    ["Xiao Dan"] = {255203},

    -- Dornogal
    ["Auditor Balwurz"] = {223728},
    ["Second Chair Pawdo"] = {252312},

    -- Undermine
    ["Lab Assistant Laszly"] = {231408},
    ["Stacks Topskimmer"] = {251911},

    -- Valdrakken
    ["Silvrath"] = {253067},
    ["Unatos"] = {193015},

    -- Amirdrassil / Night Elf
    ["Ellandrieth"] = {207514, 216285},
    ["Mythrin'dir"] = {216284},

    -- Gilneas
    ["Marie Allen"] = {211065},
    ["Samantha Buckley"] = {216888},

    -- Suramar
    ["Jocenna"] = {120897, 252969},
    ["Sileas Duskvine"] = {253434},

    -- Val'sharah
    ["Selfira Ambergrove"] = {120899, 253387},
    ["Sylvia Hartshorn"] = {106887, 106901},

    -- Legion zones
    ["Amurra Thistledew"] = {112323},
    ["Berazus"] = {89939, 116305},
    ["Rasil Fireborne"] = {112716},
    ["Toraan the Revered"] = {127151},

    -- Stormwind / Alliance
    ["Captain Lancy Revshon"] = {45389, 49877},
    ["Lord Candren"] = {50307},
    ["Riica"] = {254603},
    ["Solelo"] = {256071},

    -- Warlords of Draenor
    ["Vindicator Nuurem"] = {85932},

    -- BfA
    ["Provisioner Fray"] = {135808},

    -- Pandaria
    ["San Redscale"] = {58414},

    -- Classic zones
    ["Jaquilina Dramet"] = {2483, 6574},
    ["Purser Boulian"] = {28038, 61911, 72111},

    -- Generic source names (not real NPCs, appear in sourceText as vendor references)
    -- ["Draenor World Vendors"] = {},  -- Placeholder
    -- ["Eastern Kingdoms World Vendors"] = {},  -- Placeholder
}

-- Reverse lookup: NPC ID to vendor name
VendorData.NPCToVendorName = {}

-------------------------------------------------------------------------------
-- Item Format Helpers
-- New format: items can be either:
--   - Plain integer: 245603 (no cost data)
--   - Table: {245603, cost = {gold = 5000000, currencies = {{id = 1220, amount = 100}}}}
-------------------------------------------------------------------------------

-- Extract itemID and cost from an item entry (handles both formats)
local function UnpackItem(item)
    if type(item) == "number" then
        return item, nil
    end
    if type(item) == "table" then
        return item.itemID or item[1], item.cost
    end
    return nil, nil
end

-- Extract the item ID from an item entry (handles both formats)
function VendorData:GetItemID(item)
    local itemID = UnpackItem(item)
    return itemID
end

-- Extract cost data from an item entry (returns nil if no cost data)
function VendorData:GetItemCost(item)
    local _, cost = UnpackItem(item)
    return cost
end

-------------------------------------------------------------------------------
-- Cost Sets
-- A normalized cost is one payment bundle: its gold, currencies and items are
-- all required together. cost.alternatives optionally lists further complete
-- bundles, each an alternative way to pay. cost.status is one of the
-- COST_STATUS values; a cost without one is legacy. purchaseQuantity is the
-- stack one payment buys, when known; nil is unknown, never one.
-------------------------------------------------------------------------------

local COST_STATUS_LEGACY = "legacy"
local COST_STATUS_VERIFIED = "verified"
local COST_STATUS_QUALIFIED = "qualified"
local COST_STATUS_UNRESOLVED = "unresolved"

-- Calls visitor(bundle, index) for the primary bundle, then each alternative.
function VendorData:ForEachCostBundle(cost, visitor)
    local _ = self
    if not cost then return end
    visitor(cost, 1)
    if cost.alternatives then
        for i, alternative in ipairs(cost.alternatives) do
            visitor(alternative, i + 1)
        end
    end
end

local function ComponentTokens(list, prefix, out)
    if not list then return end
    for _, component in ipairs(list) do
        local id = component.id or component.currencyID or component.itemID
        if id then
            out[#out + 1] = prefix .. id .. "x" .. tostring(component.amount)
        else
            out[#out + 1] = prefix .. "n:" .. tostring(component.name) .. "x" .. tostring(component.amount)
        end
    end
end

-- Order-independent semantic signature of one bundle. Display names are
-- ignored where a stable ID exists; quantity is part of the bundle.
function VendorData:CostBundleSignature(bundle)
    local _ = self
    if not bundle then return nil end
    local tokens = {}
    ComponentTokens(bundle.currencies, "c", tokens)
    ComponentTokens(bundle.items, "i", tokens)
    table.sort(tokens)
    local quantity = bundle.purchaseQuantity
    return "g" .. tostring(bundle.gold or 0) .. "|q" .. (quantity and tostring(quantity) or "?")
        .. "|" .. table.concat(tokens, ",")
end

-- Order-independent signature of a whole set, plus its bundle count.
function VendorData:CostSetSignature(cost)
    if not cost then return nil, 0 end
    local signatures = {}
    self:ForEachCostBundle(cost, function(bundle)
        signatures[#signatures + 1] = self:CostBundleSignature(bundle)
    end)
    table.sort(signatures)
    return table.concat(signatures, "||"), #signatures
end

local function IsWholeNumber(value, minimum)
    return type(value) == "number" and value >= minimum and value == math.floor(value)
end

-- Validate a primary bundle plus alternatives into a detached candidate
-- set. Returns candidate, nil or nil, reasons. Makes no authority decision
-- and never mutates its inputs.
function VendorData:BuildCostSet(primary, alternatives, metadata)
    local reasons = {}
    local function CopyBundle(bundle, label)
        if type(bundle) ~= "table" then
            reasons[#reasons + 1] = label .. ": missing bundle"
            return nil
        end
        local copy = {
            gold = bundle.gold,
            purchaseQuantity = bundle.purchaseQuantity,
        }
        if copy.gold ~= nil and not IsWholeNumber(copy.gold, 0) then
            reasons[#reasons + 1] = label .. ": invalid gold"
        end
        if not IsWholeNumber(copy.purchaseQuantity, 1) then
            reasons[#reasons + 1] = label .. ": purchase quantity unknown"
        end
        for _, field in ipairs({"currencies", "items"}) do
            if bundle[field] then
                copy[field] = {}
                for i, component in ipairs(bundle[field]) do
                    if not IsWholeNumber(component.amount, 1) or not component.id then
                        reasons[#reasons + 1] = string.format("%s: %s[%d] unresolved", label, field, i)
                    end
                    copy[field][i] = {id = component.id, amount = component.amount, name = component.name}
                end
            end
        end
        return copy
    end

    local candidate = CopyBundle(primary, "primary")
    if candidate and alternatives and #alternatives > 0 then
        candidate.alternatives = {}
        for i, alternative in ipairs(alternatives) do
            candidate.alternatives[i] = CopyBundle(alternative, "alternative " .. i)
        end
    end
    if candidate then
        local seen = {}
        self:ForEachCostBundle(candidate, function(bundle, index)
            local signature = self:CostBundleSignature(bundle)
            if seen[signature] then
                reasons[#reasons + 1] = "bundle " .. index .. ": duplicates another bundle"
            end
            seen[signature] = true
        end)
        candidate.status = metadata and metadata.status or nil
    end
    if #reasons > 0 then return nil, reasons end
    return candidate, nil
end

-- One bundle as display text plus its number of parts; nil when it has none.
local function FormatCostBundle(cost)
    local parts = {}

    -- Format gold (stored in copper) using C_CurrencyInfo.GetCoinTextureString for coin icons
    if cost.gold and cost.gold > 0 then
        if C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString then
            parts[#parts + 1] = C_CurrencyInfo.GetCoinTextureString(cost.gold)
        else
            -- Fallback if API unavailable
            local gold = math.floor(cost.gold / 10000)
            local silver = math.floor((cost.gold % 10000) / 100)
            local copper = cost.gold % 100
            local goldStr = ""
            if gold > 0 then goldStr = gold .. "g" end
            if silver > 0 then goldStr = goldStr .. (goldStr ~= "" and " " or "") .. silver .. "s" end
            if copper > 0 then goldStr = goldStr .. (goldStr ~= "" and " " or "") .. copper .. "c" end
            if goldStr ~= "" then parts[#parts + 1] = goldStr end
        end
    end

    -- Format currencies with icons
    if cost.currencies then
        for _, currency in ipairs(cost.currencies) do
            if currency.amount then
                if currency.id and C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo then
                    local info = C_CurrencyInfo.GetCurrencyInfo(currency.id)
                    if info and info.iconFileID then
                        parts[#parts + 1] = currency.amount .. " |T" .. info.iconFileID .. ":0:0|t"
                    elseif info and info.name then
                        parts[#parts + 1] = currency.amount .. " " .. info.name
                    elseif currency.name then
                        parts[#parts + 1] = currency.amount .. " " .. currency.name
                    else
                        parts[#parts + 1] = currency.amount .. " Currency " .. currency.id
                    end
                elseif currency.name then
                    parts[#parts + 1] = currency.amount .. " " .. currency.name
                end
            end
        end
    end

    -- Format item-based currencies (e.g., Spare Parts, Polished Pet Charms)
    if cost.items then
        for _, itemCost in ipairs(cost.items) do
            if itemCost.amount and itemCost.id then
                local itemName = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(itemCost.id)
                local iconID = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(itemCost.id)
                if iconID then
                    parts[#parts + 1] = itemCost.amount .. " |T" .. iconID .. ":0:0|t"
                elseif itemName then
                    parts[#parts + 1] = itemCost.amount .. " " .. itemName
                elseif itemCost.name then
                    parts[#parts + 1] = itemCost.amount .. " " .. itemCost.name
                else
                    parts[#parts + 1] = itemCost.amount .. " Item " .. itemCost.id
                end
            end
        end
    end

    if #parts == 0 then
        return nil
    end

    return table.concat(parts, " + "), #parts
end

-- Format cost as a display string with icons (e.g., "10|Tgold|t 50|Tsilver|t" or "500 |Tcurrency|t").
-- Alternative bundles join with a localized "or"; a bundle with several parts
-- is parenthesized among alternatives. status defaults to cost.status, then
-- legacy. Unresolved or missing costs have no display text.
-- formatBundle optionally replaces the per-bundle formatter: it takes a bundle
-- and returns its text and part count, as FormatCostBundle does.
function VendorData:FormatCost(cost, status, formatBundle)
    formatBundle = formatBundle or FormatCostBundle
    status = status or (cost and cost.status) or COST_STATUS_LEGACY
    if not cost or status == COST_STATUS_UNRESOLVED then return nil end

    local text
    if cost.alternatives and #cost.alternatives > 0 then
        local options = {}
        local renderable = true
        self:ForEachCostBundle(cost, function(bundle)
            local bundleText, partCount = formatBundle(bundle)
            if not bundleText then
                renderable = false
            elseif partCount > 1 then
                options[#options + 1] = "(" .. bundleText .. ")"
            else
                options[#options + 1] = bundleText
            end
        end)
        -- An option with nothing to show cannot be told apart from free.
        if not renderable then return nil end
        text = table.concat(options, " " .. (L["or"] or "or") .. " ")
    else
        text = formatBundle(cost)
    end

    return text
end

-- One view per payment option of a cost set with alternatives, primary first,
-- or nil when the cost should stay a single entry (no cost, unresolved, no
-- alternatives, or a bundle with nothing to show). Views are new tables that
-- share the component arrays and carry no alternatives.
function VendorData:SplitCostOptions(cost, status)
    if not cost or not cost.alternatives or #cost.alternatives == 0 then return nil end
    status = status or cost.status or COST_STATUS_LEGACY
    if status == COST_STATUS_UNRESOLVED then return nil end

    local views = {}
    local renderable = true
    self:ForEachCostBundle(cost, function(bundle)
        if not FormatCostBundle(bundle) then
            renderable = false
        end
        views[#views + 1] = {
            gold = bundle.gold,
            currencies = bundle.currencies,
            items = bundle.items,
            purchaseQuantity = bundle.purchaseQuantity,
        }
    end)
    if not renderable then return nil end
    return views
end

-- One display string per payment option. Empty when there is nothing to show.
-- FormatCost stays the one-string form.
function VendorData:FormatCostOptions(cost, status)
    status = status or (cost and cost.status) or COST_STATUS_LEGACY
    local views = self:SplitCostOptions(cost, status)
    if views then
        local texts = {}
        for i, view in ipairs(views) do
            texts[i] = FormatCostBundle(view)
        end
        return texts
    end
    local text = self:FormatCost(cost, status)
    if text then return { text } end
    return {}
end

-- Convert scanned item cost format to static item cost format
-- Scanned (legacy): {price = copper, currencies = {{currencyID, amount, name}}, itemCosts = {{itemID, amount, name}}}
-- Scanned (future): {cost = {gold = copper, currencies = {{id, amount}}}}
-- Static:  {gold = copper, currencies = {{id, amount, name}}}
function VendorData:NormalizeScannedCost(scannedItem)
    if not scannedItem then return nil end

    -- If already normalized (cost field present), return it directly
    if scannedItem.cost then
        return scannedItem.cost
    end

    local cost = {}
    local hasCost = false

    -- Convert price (copper) to gold field
    if scannedItem.price and scannedItem.price > 0 then
        cost.gold = scannedItem.price
        hasCost = true
    end

    -- Convert currencies array (currencyID -> id, preserve name as fallback)
    if scannedItem.currencies and #scannedItem.currencies > 0 then
        cost.currencies = {}
        for _, curr in ipairs(scannedItem.currencies) do
            table.insert(cost.currencies, {
                id = curr.currencyID,
                amount = curr.amount,
                name = curr.name,
            })
        end
        hasCost = true
    end

    -- Convert item-based currency costs (Spare Parts, Polished Pet Charms, etc.),
    -- matching GetItemCost's offer.itemCosts -> cost.items build above so
    -- FormatCost renders scanned and static item-currency costs identically.
    if scannedItem.itemCosts and #scannedItem.itemCosts > 0 then
        cost.items = {}
        for _, itemCost in ipairs(scannedItem.itemCosts) do
            table.insert(cost.items, {
                id = itemCost.id or itemCost.itemID,
                amount = itemCost.amount,
                name = itemCost.name,
            })
        end
        hasCost = true
    end

    return hasCost and cost or nil
end

local VENDOR_COST_STALE_SECONDS = 60 * 24 * 60 * 60

function VendorData:GetScannedVendorRecord(vendor)
    local db = HA.Addon and HA.Addon.db
    local scannedVendors = db and db.global and db.global.scannedVendors
    if not scannedVendors or not vendor then return nil end

    local record = vendor.npcID and scannedVendors[vendor.npcID]
    if not record and vendor.name and HA.VendorScanner then
        local correctedID = HA.VendorScanner:GetCorrectedNPCID(vendor.name)
        if correctedID then
            record = scannedVendors[correctedID]
        end
    end
    return record
end

-- Bundle signature of one scanned row, quantity included when recorded.
local function ScannedRowSignature(item, cost)
    return VendorData:CostBundleSignature(cost) .. "|s" .. tostring(item.stackCount)
end

-- The scanned cost of one item on one record. Rows of one item that carry
-- different priced bundles have no single scanned cost: the third return is
-- then "unresolved" and the cost nil, whatever the row order.
local function GetScannedItemAndCost(record, itemID)
    if not record or not itemID then return nil, nil end

    -- Fast path: O(1) indexed rows from ScannedItemsByNPC when available.
    -- When the live saved record is already indexed in ScannedItemsByNPC,
    -- an index miss means the item is absent — skip the linear record.items walk.
    local npcID = record.npcID
    local byItem = npcID and VendorData.ScannedItemsByNPC and VendorData.ScannedItemsByNPC[npcID]
    local saved = npcID and HA.Addon and HA.Addon.db and HA.Addon.db.global
        and HA.Addon.db.global.scannedVendors
        and HA.Addon.db.global.scannedVendors[npcID]
    local rows
    if byItem and saved == record then
        rows = byItem[itemID]
        if not rows then return nil, nil end
    else
        rows = npcID and VendorData:GetScannedVendorItems(npcID, itemID)
    end
    if rows then
        if #rows == 1 then
            local row = rows[1]
            return row, VendorData:NormalizeScannedCost(row)
        end
        local matchingItem, firstItem, firstCost, firstSignature
        for _, item in ipairs(rows) do
            matchingItem = matchingItem or item
            local cost = VendorData:NormalizeScannedCost(item)
            if cost then
                if not firstCost then
                    matchingItem, firstItem, firstCost = item, item, cost
                else
                    if not firstSignature then
                        firstSignature = ScannedRowSignature(firstItem, firstCost)
                    end
                    if ScannedRowSignature(item, cost) ~= firstSignature then
                        return matchingItem, nil, COST_STATUS_UNRESOLVED
                    end
                end
            end
        end
        return matchingItem, firstCost
    end

    if not record.items then return nil, nil end

    local matchingItem, firstItem, firstCost, firstSignature
    for _, item in ipairs(record.items) do
        if item.itemID == itemID then
            matchingItem = matchingItem or item
            local cost = VendorData:NormalizeScannedCost(item)
            if cost then
                if not firstCost then
                    matchingItem, firstItem, firstCost = item, item, cost
                else
                    if not firstSignature then
                        firstSignature = ScannedRowSignature(firstItem, firstCost)
                    end
                    if ScannedRowSignature(item, cost) ~= firstSignature then
                        return matchingItem, nil, COST_STATUS_UNRESOLVED
                    end
                end
            end
        end
    end
    return matchingItem, firstCost
end

-- true when two scanned rows of one item both carry a priced bundle and the
-- bundles differ.
function VendorData:ScannedRowsDisagree(rowA, rowB)
    if not rowA or not rowB then return false end
    local costA, costB = self:NormalizeScannedCost(rowA), self:NormalizeScannedCost(rowB)
    return costA ~= nil and costB ~= nil
        and ScannedRowSignature(rowA, costA) ~= ScannedRowSignature(rowB, costB)
end

-- Exactly one bundle that is gold only.
local function HasOnlyGoldCost(cost)
    return cost and cost.gold and not cost.currencies and not cost.items
        and not (cost.alternatives and #cost.alternatives > 0)
        and cost.status ~= COST_STATUS_UNRESOLVED
end

-- scanned {cost, scannedAt, status} for one vendor/item pair, exposed so
-- callers can decide whether a source-text lookup is worth doing (see
-- CanSkipSourceTextLookup below) without duplicating GetScannedItemAndCost.
-- status is "unresolved" when the rows disagree.
function VendorData:GetScannedItemCost(vendor, itemID)
    local record = self:GetScannedVendorRecord(vendor)
    local _, cost, status = GetScannedItemAndCost(record, itemID)
    return cost, record and record.lastScanned, status
end

-- shipped cost for one vendor/item pair, or nil when no shipped row
-- carries a price. Exposed like GetScannedItemCost so a caller can fetch it
-- once for both CanSkipSourceTextLookup and ResolveVendorItemCost.
function VendorData:GetStaticItemCost(vendor, itemID)
    if not vendor or not itemID then return nil end
    local npcID = vendor.npcID
    local staticItems = vendor.items
    -- O(1) lookup against VendorOffers when the vendor uses shipped offers
    -- (no custom caller-supplied items, or items matches VendorItemsMemo).
    if npcID and HA.VendorOffers and (not staticItems or #staticItems == 0
            or (self.VendorItemsMemo and staticItems == self.VendorItemsMemo[npcID])) then
        local tombstones = HA.VendorOffers.Tombstones
        if tombstones and (tombstones[itemID] or tombstones[tostring(npcID) .. ":" .. tostring(itemID)]) then
            return nil
        end
        local overrides = HA.VendorOffers.ManualOverrides and HA.VendorOffers.ManualOverrides[npcID]
        local base = HA.VendorOffers.GeneratedBase and HA.VendorOffers.GeneratedBase[npcID]
        local staged = HA.VendorOffers.StagedAdditions and HA.VendorOffers.StagedAdditions[npcID]
        local offer = (overrides and overrides[itemID])
            or (base and base[itemID])
            or (staged and staged[itemID])
        if offer then
            return self:OfferToCost(offer)
        end
        return nil
    end

    if (not staticItems or #staticItems == 0) and npcID then
        staticItems = self:GetVendorItems(npcID)
    end
    for _, item in ipairs(staticItems or {}) do
        if self:GetItemID(item) == itemID then
            local staticCost = self:GetItemCost(item)
            if staticCost then
                return staticCost
            end
        end
    end
    return nil
end

-- true when the given scanned cost/time already determines
-- ResolveVendorItemCost's outcome regardless of any source-text cost --
-- i.e. a source-text lookup for this item would be pure waste. Mirrors the
-- exact gold-only + staleness gate the sourceText-discount branch below
-- requires, so the two can never drift apart. With no scanned cost, a shipped
-- cost (staticCost) outranks source text and decides the outcome instead.
-- costState is the optional GetCostSetState result for the pair: a pair with
-- one is resolved as a whole set, which never reads source text.
function VendorData:CanSkipSourceTextLookup(scannedCost, scannedAt, staticCost, costState)
    if costState then return true end
    if not scannedCost then return staticCost ~= nil end
    if not HasOnlyGoldCost(scannedCost) then return true end
    if not scannedAt then return true end
    return (time() - scannedAt) <= VENDOR_COST_STALE_SECONDS
end

-- The moment a gold-only scanned cost stops being fresh: from the second
-- after it, a cheaper newer source-text price can win instead (the
-- sourceText-discount branch below). nil when the scan is already stale or
-- its age can never change the outcome, so a caller that keeps a resolved
-- cost knows how long it may keep it.
function VendorData:GetScannedCostStaleTime(scannedCost, scannedAt)
    if not scannedAt or not HasOnlyGoldCost(scannedCost) then return nil end
    local staleAt = scannedAt + VENDOR_COST_STALE_SECONDS
    if time() > staleAt then return nil end
    return staleAt
end

-- Resolve a vendor item's display cost for every UI surface.
-- Order: scanned, shipped (static), then catalog source text; a stale gold-only
-- scan can lose to a cheaper newer source-text price (sourceText-discount).
-- sourceText is optional {cost = normalizedCost, lastParsed = timestamp}.
-- staticCostKnown with a nil staticCostOverride means "no shipped price".
-- Returns normalized cost, provenance (scanned, sourceText-discount, static,
-- sourceText, legacy or nil) and status (legacy, verified, qualified,
-- unresolved or nil). A pair carrying alternatives or a cost status is
-- resolved as a whole set (ResolveCostSetState) before any override is read.
function VendorData:ResolveVendorItemCost(
        vendor, itemID, sourceText, scannedCostOverride, scannedCostKnown,
        staticCostOverride, staticCostKnown, scannedAtOverride)
    if not vendor or not itemID then return nil, nil end

    local costState = self:GetCostSetState(vendor, itemID)
    if costState then
        return self:ResolveCostSetState(costState)
    end

    local scannedVendor
    if not scannedCostKnown then
        scannedVendor = self:GetScannedVendorRecord(vendor)
    end
    local scannedCost = scannedCostOverride
    if not scannedCostKnown then
        local scannedStatus
        _, scannedCost, scannedStatus = GetScannedItemAndCost(scannedVendor, itemID)
        if scannedStatus == COST_STATUS_UNRESOLVED then
            return nil, "legacy", COST_STATUS_UNRESOLVED
        end
    end
    local scannedAt = scannedAtOverride or (scannedVendor and scannedVendor.lastScanned)
    local sourceCost = sourceText and sourceText.cost
    local sourceAt = sourceText and sourceText.lastParsed
    local now = time()

    if HasOnlyGoldCost(scannedCost) and HasOnlyGoldCost(sourceCost)
            and scannedAt and sourceAt and sourceAt > scannedAt
            and now - scannedAt > VENDOR_COST_STALE_SECONDS
            and sourceCost.gold < scannedCost.gold then
        return sourceCost, "sourceText-discount", COST_STATUS_LEGACY
    end

    if scannedCost then
        return scannedCost, "scanned", scannedCost.status or COST_STATUS_LEGACY
    end

    local staticCost = staticCostOverride
    if not staticCostKnown then
        staticCost = self:GetStaticItemCost(vendor, itemID)
    end
    if staticCost and staticCost.status == COST_STATUS_UNRESOLVED then
        return nil, "static", COST_STATUS_UNRESOLVED
    end
    if staticCost then
        return staticCost, "static", staticCost.status or COST_STATUS_LEGACY
    end

    if sourceCost then
        return sourceCost, "sourceText", COST_STATUS_LEGACY
    end

    return nil, nil
end

-------------------------------------------------------------------------------
-- Shared Item Merge Helpers
-------------------------------------------------------------------------------

-- Merge static/offer-backed vendor items + scanned vendor items into a deduplicated itemID set.
-- Returns:
--   itemSet                 -- {[itemID] = true}
--   orderedItemIDs (opt-in) -- {itemID1, itemID2, ...} in merge order
-- Merge order matches existing callers: static items first, scanned-only additions second.
function VendorData:GetMergedItemSet(vendor, includeOrderedIDs)
    if not vendor or not vendor.npcID then
        if includeOrderedIDs then
            return {}, {}
        end
        return {}
    end

    local itemSet = {}
    local orderedItemIDs = includeOrderedIDs and {} or nil

    local function AddItem(itemID)
        if itemID and not excludedDecorItems[itemID] and not itemSet[itemID]
                and not self:IsOfferAwaitingMerchantConfirmation(vendor.npcID, itemID) then
            itemSet[itemID] = true
            if orderedItemIDs then
                orderedItemIDs[#orderedItemIDs + 1] = itemID
            end
        end
    end

    -- Static items from explicit vendor rows or projected VendorOffers data.
    local staticItems = vendor.items
    if (not staticItems or #staticItems == 0) and vendor.npcID then
        staticItems = self:GetVendorItems(vendor.npcID)
    end
    if staticItems and #staticItems > 0 then
        for _, item in ipairs(staticItems) do
            AddItem(self:GetItemID(item))
        end
    end

    -- Scanned items from VendorScanner (including corrected NPC ID fallback)
    local db = HA.Addon and HA.Addon.db
    if db and db.global and db.global.scannedVendors then
        local scannedData = db.global.scannedVendors[vendor.npcID]
        if not scannedData and vendor.name and HA.VendorScanner then
            local correctedID = HA.VendorScanner:GetCorrectedNPCID(vendor.name)
            if correctedID then
                scannedData = db.global.scannedVendors[correctedID]
            end
        end

        local scannedItems = scannedData and scannedData.items
        if scannedItems then
            for _, item in ipairs(scannedItems) do
                AddItem(item.itemID)
            end
        end
    end

    if includeOrderedIDs then
        return itemSet, orderedItemIDs
    end
    return itemSet
end

-- Convenience wrapper: return ordered merged item IDs for a vendor.
function VendorData:GetMergedItemIDs(vendor)
    local _, orderedItemIDs = self:GetMergedItemSet(vendor, true)
    return orderedItemIDs
end

-------------------------------------------------------------------------------
-- Query Functions
-------------------------------------------------------------------------------

-- Resolve an alias NPC ID to its canonical ID.
-- Returns the canonical ID if an alias exists, nil otherwise.
-- Checks VendorIdentity and EndeavorsData aliases.
function VendorData:ResolveAlias(npcID)
    if HA.VendorIdentity and HA.VendorIdentity.Aliases then
        local id = HA.VendorIdentity.Aliases[npcID]
        if id then return id end
    end
    if HA.EndeavorsData and HA.EndeavorsData.Aliases then
        local id = HA.EndeavorsData.Aliases[npcID]
        if id then return id end
    end
    return nil
end

-- the single holiday gate. Holiday vendors (EventSources.EventVendors,
-- by npcID) are hidden unless CalendarDetector reads their holiday as exactly
-- true; unknown counts as off. Every other npcID, endeavor vendors included,
-- is never hidden here.
-- Callers check this before building a vendor; none may rely on GetVendor's nil.
function VendorData:IsHolidayVendorHidden(npcID)
    local eventVendors = npcID ~= nil and HA.EventSources and HA.EventSources.EventVendors
    local eventVendor = eventVendors and eventVendors[npcID]
    if not eventVendor then return false end
    return not (HA.CalendarDetector
        and HA.CalendarDetector:IsHolidayActive(eventVendor.event) == true)
end

local function ProjectVendorWithItems(self, vendor, npcID)
    if not vendor then return nil end

    local copy = {}
    for key, value in pairs(vendor) do
        copy[key] = value
    end
    copy.items = vendor.items or self:GetVendorItems(vendor.npcID or npcID)

    -- A vendor who follows a moving event stands where it is now.
    local tracker = HA.DreamsurgeTracker
    if tracker and (vendor.npcID or npcID) == tracker.NPC_ID then
        local mapID, x, y = tracker:GetEffectiveLocation(tracker.NPC_ID)
        if mapID then
            copy.mapID, copy.x, copy.y = mapID, x, y
        end
    end
    return copy
end

-- The row GetVendor answers with before it is copied: the row, whether GetVendor copies it, and the NPC ID
-- it was found under.
local function FindVendorRow(self, npcID)
    if HA.VendorIdentity then
        local vendor = HA.VendorIdentity:GetVendor(npcID)
        if vendor then return vendor, true, vendor.npcID or npcID end
    end
    if HA.EndeavorsData and HA.EndeavorsData.Vendors then
        local vendor = HA.EndeavorsData.Vendors[npcID]
        if vendor then return vendor, false, npcID end
    end
    -- holiday vendors, only while their holiday runs. HasVendor
    -- deliberately does not learn them (scan saving and export read it).
    local eventVendors = HA.EventSources and HA.EventSources.EventVendors
    local eventVendor = eventVendors and eventVendors[npcID]
    if eventVendor then
        if self:IsHolidayVendorHidden(npcID) then return nil end
        return eventVendor, true, npcID
    end
    -- Resolve alias and retry (cycle guard: canonicalID must differ)
    local canonicalID = self:ResolveAlias(npcID)
    if canonicalID and canonicalID ~= npcID then
        return FindVendorRow(self, canonicalID)
    end
    return nil
end

-- Get vendor info by NPC ID (resolves aliases)
function VendorData:GetVendor(npcID)
    local vendor, copied, foundID = FindVendorRow(self, npcID)
    if copied then return ProjectVendorWithItems(self, vendor, foundID) end
    return vendor
end

-- Indexed projections for a list-backed vendor, with its canonical row first.
function VendorData:GetLocationRows(vendor)
    if vendor and vendor.locations then
        return HA.VendorIdentity:GetLocationRows(vendor.npcID)
    end
end

function VendorData:GetLocationForMap(vendor, mapID)
    for _, location in ipairs(self:GetLocationRows(vendor) or {}) do
        if location.mapID == mapID then return location end
    end
end

function VendorData:IsValidLocationCoordinates(coords)
    if type(coords) ~= "table" then return false end
    local x, y = coords.x, coords.y
    return type(x) == "number" and type(y) == "number"
        and x > 0 and x <= 1 and y > 0 and y <= 1 and x ~= 0.5 and y ~= 0.5
end

-- Older records can pair a missing position with coordinates from the last
-- city. Accept their pair only close to the shipped spot on that map.
function VendorData:GetLegacyLocationCoordinates(vendor, record)
    if not record or record.mapID ~= vendor.mapID then return nil end
    local coords = record.coords
    if not coords or not self:IsValidLocationCoordinates(coords) then return nil end
    local dx, dy = coords.x - vendor.x, coords.y - vendor.y
    if dx * dx + dy * dy <= 0.02 * 0.02 then return coords end
end

function VendorData:GetScannedLocationCoordinates(vendor, record)
    if record and record.locationCoords then
        local coords = record.locationCoords[vendor.mapID]
        if self:IsValidLocationCoordinates(coords) then return coords end
        return nil
    end
    return self:GetLegacyLocationCoordinates(vendor, record)
end

function VendorData:GetPreferredLocation(vendor)
    local rows = self:GetLocationRows(vendor)
    if not rows then return vendor end
    local mapID = C_Map.GetBestMapForUnit("player")
    for _ = 1, 12 do
        if not mapID then break end
        local location = self:GetLocationForMap(vendor, mapID)
        if location and HA.VendorFilter.CanAccessVendor(location) then return location, true end
        mapID = HA.MapPinProvider and HA.MapPinProvider:GetParentMapID(mapID)
    end
    return rows[1]
end

-- A vendor by NPC ID in any season: a holiday vendor resolves while its holiday is off too, which GetVendor
-- (and every vendor list) does not. The row is the one GetUsableSpot hands this character, since every caller
-- shows the vendor once.
function VendorData:GetVendorAnySeason(npcID)
    local vendor = self:GetVendor(npcID)
    if not vendor then
        local eventVendors = HA.EventSources and HA.EventSources.EventVendors
        vendor = ProjectVendorWithItems(self, eventVendors and eventVendors[npcID], npcID)
    end
    return self:GetUsableSpot(vendor)
end

-- The holiday a holiday vendor belongs to, from its shipped row; nil for any other vendor. Scan-built vendor
-- records carry no event, so callers ask by NPC ID.
function VendorData:GetHolidayEvent(npcID)
    local eventVendors = HA.EventSources and HA.EventSources.EventVendors
    local row = eventVendors and eventVendors[npcID]
    return row and row.event
end

-- Holiday vendors selling an item, in or out of season, less those retired or not out on this build; nil when none.
local holidayItemIndex
function VendorData:GetHolidayVendorsForItem(itemID)
    if not holidayItemIndex then
        holidayItemIndex = {}
        local eventVendors = HA.EventSources and HA.EventSources.EventVendors or {}
        for npcID, v in pairs(eventVendors) do
            if not self:IsVendorHiddenByNpcID(npcID) then
                for _, entry in ipairs(v.items or self:GetVendorItems(npcID) or {}) do
                    local id = UnpackItem(entry)
                    if id then
                        local list = holidayItemIndex[id] or {}
                        list[#list + 1] = npcID
                        holidayItemIndex[id] = list
                    end
                end
            end
        end
    end
    return holidayItemIndex[itemID]
end

-- Check if vendor exists (resolves aliases)
function VendorData:HasVendor(npcID)
    if HA.VendorIdentity and HA.VendorIdentity:HasVendor(npcID) then
        return true
    end
    if HA.EndeavorsData and HA.EndeavorsData.Vendors then
        if HA.EndeavorsData.Vendors[npcID] then return true end
    end
    -- Resolve alias and retry (cycle guard: canonicalID must differ)
    local canonicalID = self:ResolveAlias(npcID)
    if canonicalID and canonicalID ~= npcID then
        return self:HasVendor(canonicalID)
    end
    return false
end

-- Display-layer endeavor filter (fail-open while active theme is unknown)
local function ShouldIncludeEndeavorVendorForDisplay(vendor)
    if not vendor or not vendor.endeavor then
        return true
    end

    if HA.EndeavorsData and HA.EndeavorsData.IsVendorActive then
        return HA.EndeavorsData:IsVendorActive(vendor)
    end

    return true
end

-- Whether an endeavor vendor's second position also reaches the item tooltip,
-- the source summary and the closest-vendor waypoint. Map pins show both either way.
local ALT_POSITION_FOR_ENDEAVOR_VENDORS = true

-- The vendor's other position as mapID, x, y, zone, subzone, areaID, or nil. A
-- primary row answers with its alt fields (which carry no area ID); the alt copy
-- (isAltPosition, which may share the primary's map) answers with the primary's.
function VendorData:GetOtherPosition(vendor)
    if not vendor or not vendor.altMapID then return nil end
    if vendor.endeavor and not ALT_POSITION_FOR_ENDEAVOR_VENDORS then return nil end
    if not vendor.isAltPosition then
        return vendor.altMapID, vendor.altX, vendor.altY, vendor.altZone or vendor.zone, vendor.altSubzone
    end
    local primary = vendor.endeavor
        and HA.EndeavorsData and HA.EndeavorsData.Vendors and HA.EndeavorsData.Vendors[vendor.npcID]
        or HA.VendorIdentity and HA.VendorIdentity:GetVendor(vendor.npcID)
        or HA.EventSources and HA.EventSources.EventVendors and HA.EventSources.EventVendors[vendor.npcID]
    if primary then
        return primary.mapID, primary.x, primary.y, primary.zone, primary.subzone, primary.areaID
    end
    return nil
end

-- The entry GetVendorsInMap returns for the vendor's second position.
local function GetSecondPositionCopy(self, vendor)
    if vendor.endeavor then
        local atAlt = HA.EndeavorsData.ByMapID[vendor.altMapID]
        for _, entry in ipairs(atAlt or {}) do
            if entry.npcID == vendor.npcID then return entry end
        end
        return nil
    end
    local eventSources = HA.EventSources
    local eventPrimary = eventSources and eventSources.EventVendors and eventSources.EventVendors[vendor.npcID]
    if eventPrimary then
        -- The row asked about may be a projected copy, so which position it stands at comes from its fields.
        local other = vendor.isAltPosition and eventPrimary or eventSources.EventVendorAltCopies[vendor.npcID]
        return ProjectVendorWithItems(self, other)
    end
    local other = vendor.isAltPosition and HA.VendorIdentity:GetVendor(vendor.npcID)
        or HA.VendorIdentity:GetAltCopy(vendor.npcID)
    return ProjectVendorWithItems(self, other)
end

-- The row a surface that shows the vendor once hands this character. A vendor whose two positions share a map
-- serves a faction at each, so it is the row at the position this character can use, and the primary row when it
-- can use both or neither. Any other vendor answers with the row given: each of its rows stands on its own map.
function VendorData:GetUsableSpot(vendor)
    local otherMapID = vendor and self:GetOtherPosition(vendor)
    if not otherMapID or otherMapID ~= vendor.mapID then return vendor end
    local CanUsePosition = HA.VendorFilter.CanUseVendorPosition
    local here, there = CanUsePosition(vendor, false), CanUsePosition(vendor, true)
    local wantOther
    if here == there then wantOther = vendor.isAltPosition else wantOther = there end
    if not wantOther then return vendor end
    return GetSecondPositionCopy(self, vendor) or vendor
end

-- Get all vendors in a specific map/zone
-- Includes active event vendors from EventSources; anySeason adds the holiday vendors whose holiday is off and the
-- Endeavor vendors whose theme is not running.
function VendorData:GetVendorsInMap(mapID, anySeason)
    local result = {}
    local addedNPCs = {}
    local tracker = HA.DreamsurgeTracker
    local trackedMapID = tracker and tracker:GetEffectiveLocation(tracker.NPC_ID)

    -- Static identity vendors
    if HA.VendorIdentity then
        local identityVendors = HA.VendorIdentity:GetVendorsByMapID(mapID)
        if identityVendors then
            for _, vendor in ipairs(identityVendors) do
                -- A vendor following a moving event is listed where it is now.
                if not (trackedMapID and trackedMapID ~= mapID and vendor.npcID == tracker.NPC_ID) then
                    local row = ProjectVendorWithItems(self, vendor)
                    if vendor.locations then row.isMapLocation = true end
                    result[#result + 1] = row
                    if vendor.npcID then
                        addedNPCs[vendor.npcID] = true
                    end
                end
            end
        end
        if trackedMapID == mapID and not addedNPCs[tracker.NPC_ID] then
            local vendor = HA.VendorIdentity:GetVendor(tracker.NPC_ID)
            if vendor then
                result[#result + 1] = ProjectVendorWithItems(self, vendor, tracker.NPC_ID)
                addedNPCs[tracker.NPC_ID] = true
            end
        end
    end

    -- Append endeavor vendors for this mapID
    if HA.EndeavorsData and HA.EndeavorsData.ByMapID then
        local endeavorVendors = HA.EndeavorsData.ByMapID[mapID]
        if endeavorVendors then
            for _, vendor in ipairs(endeavorVendors) do
                if vendor.npcID and not addedNPCs[vendor.npcID]
                        and (anySeason or ShouldIncludeEndeavorVendorForDisplay(vendor)) then
                    result[#result + 1] = vendor
                    addedNPCs[vendor.npcID] = true
                end
            end
        end

        -- Note: alt-location entries are already in ByMapID (indexed at load time
        -- with correct coordinates for each neighborhood). No runtime fallback needed.
    end

    -- Append active event vendors for this mapID
    if HA.EventSources and HA.EventSources.EventVendorsByMapID then
        local eventVendors = HA.EventSources.EventVendorsByMapID[mapID]
        if eventVendors then
            for _, vendor in ipairs(eventVendors) do
                -- Dedup: skip if already added (e.g., vendor was scanned in-game)
                if vendor.npcID and not addedNPCs[vendor.npcID] then
                    -- Only while the holiday runs (unknown = off)
                    if anySeason or not self:IsHolidayVendorHidden(vendor.npcID) then
                        result[#result + 1] = vendor
                        addedNPCs[vendor.npcID] = true
                    end
                end
            end
        end
    end

    return result
end

-- Get all vendors for a faction (includes Neutral)
function VendorData:GetVendorsForFaction(faction)
    local result = {}

    -- Static identity vendors
    local staticVendors = HA.VendorIdentity and HA.VendorIdentity.Vendors
    if staticVendors then
        for npcID, vendor in pairs(staticVendors) do
            local vendorFaction = vendor.faction or "Neutral"
            if vendorFaction == faction or vendorFaction == "Neutral" then
                table.insert(result, ProjectVendorWithItems(self, vendor, vendor.npcID or npcID))
            end
        end
    end

    -- EndeavorsData vendors
    if HA.EndeavorsData and HA.EndeavorsData.Vendors then
        for _, vendor in pairs(HA.EndeavorsData.Vendors) do
            local vendorFaction = vendor.faction or "Neutral"
            if vendorFaction == faction or vendorFaction == "Neutral" then
                table.insert(result, vendor)
            end
        end
    end

    return result
end

-- True when any shipped row for this NPC (after alias resolution) is hidden on
-- this build. Scanned vendor records carry no retired or unreleased flag, so
-- anything built from a scan has to be judged by the shipped row instead.
-- VendorFilter loads after this file, so it is looked up at call time.
local function IsShippedRowHidden(filter, id)
    local identity = HA.VendorIdentity and HA.VendorIdentity:GetVendor(id)
    local endeavor = HA.EndeavorsData and HA.EndeavorsData.Vendors and HA.EndeavorsData.Vendors[id]
    local event = HA.EventSources and HA.EventSources.EventVendors and HA.EventSources.EventVendors[id]
    return filter.IsHiddenOnThisBuild(identity) or filter.IsHiddenOnThisBuild(endeavor)
        or filter.IsHiddenOnThisBuild(event)
end

function VendorData:IsVendorHiddenByNpcID(npcID)
    local filter = HA.VendorFilter
    if not filter or not npcID then return false end
    if IsShippedRowHidden(filter, npcID) then return true end
    local canonicalID = self:ResolveAlias(npcID)
    return canonicalID ~= nil and IsShippedRowHidden(filter, canonicalID)
end

-- True for a vendor object the player must not see on this build.
local function IsHiddenVendor(vendor)
    return VendorData:IsVendorHiddenByNpcID(vendor.npcID)
end

-- Hands each vendor selling the item to visit(self, out, kind, npcID, row), in listing order, and stops at
-- the first visit that returns true. kind is "copy" (a row GetVendor copies), "row" (listed as is) or "scan"
-- (a saved scan record). seenNPCs must arrive empty.
local function EachSeller(self, itemID, seenNPCs, visit, out)
    -- Priority 1: Static offer index (curated, authoritative)
    if self.OfferByItemID and self.OfferByItemID[itemID] then
        for _, npcID in ipairs(self.OfferByItemID[itemID]) do
            if self:IsHolidayVendorHidden(npcID) then
                seenNPCs[npcID] = true  -- a gated vendor must not re-enter below
            else
                local vendor, copied, foundID = FindVendorRow(self, npcID)
                if vendor then
                    seenNPCs[npcID] = true  -- a hidden vendor must not re-enter below
                    if not IsHiddenVendor(vendor)
                            and visit(self, out, copied and "copy" or "row", foundID, vendor) then
                        return true
                    end
                end
            end
        end
    end

    -- Priority 1b: EndeavorsData
    if HA.EndeavorsData and HA.EndeavorsData.ByItemID and HA.EndeavorsData.ByItemID[itemID] then
        for _, npcID in ipairs(HA.EndeavorsData.ByItemID[itemID]) do
            if not seenNPCs[npcID] then
                local vendor = HA.EndeavorsData.Vendors[npcID]
                if vendor then
                    seenNPCs[npcID] = true
                    if not IsHiddenVendor(vendor) and visit(self, out, "row", npcID, vendor) then
                        return true
                    end
                end
            end
        end
    end

    -- Priority 2: Scanned vendor data (fallback for items not in static DB)
    if self.ScannedByItemID and self.ScannedByItemID[itemID] then
        local db = HA.Addon and HA.Addon.db
        if db and db.global and db.global.scannedVendors then
            for _, npcID in ipairs(self.ScannedByItemID[itemID]) do
                if not seenNPCs[npcID] and not self:IsHolidayVendorHidden(npcID)
                        and not self:IsVendorHiddenByNpcID(npcID) then
                    local scannedVendor = db.global.scannedVendors[npcID]
                    local listedVendor = scannedVendor and HA.VendorIdentity and HA.VendorIdentity:GetVendor(npcID)
                    if scannedVendor and not (listedVendor and HA.Constants.IsScanInOtherNeighborhoodHub(
                            listedVendor.mapID, scannedVendor.mapID)) then
                        seenNPCs[npcID] = true
                        if visit(self, out, "scan", npcID, scannedVendor) then return true end
                    end
                end
            end
        end
    end

    -- Priority 3: Active event vendors
    if HA.EventSources and HA.EventSources.EventVendors then
        for _, eventVendor in pairs(HA.EventSources.EventVendors) do
            if eventVendor.npcID and not seenNPCs[eventVendor.npcID]
                    and eventVendor.items and not self:IsHolidayVendorHidden(eventVendor.npcID)
                    and not IsHiddenVendor(eventVendor) then
                for _, eventItemID in ipairs(eventVendor.items) do
                    if eventItemID == itemID then
                        seenNPCs[eventVendor.npcID] = true
                        if visit(self, out, "row", eventVendor.npcID, eventVendor) then return true end
                        break
                    end
                end
            end
        end
    end
    return false
end

local function ScannedVendorRecord(self, npcID, scannedVendor)
    -- Resolve zone name from mapID
    local zoneName
    if scannedVendor.mapID and C_Map and C_Map.GetMapInfo then
        local mapInfo = C_Map.GetMapInfo(scannedVendor.mapID)
        if mapInfo then
            zoneName = mapInfo.name
        end
    end

    local vendorObj = {
        npcID = npcID,
        name = scannedVendor.name,
        mapID = scannedVendor.mapID,
        x = scannedVendor.coords and scannedVendor.coords.x,
        y = scannedVendor.coords and scannedVendor.coords.y,
        zone = zoneName or ("Map " .. (scannedVendor.mapID or "?")),
        faction = scannedVendor.faction,
        items = scannedVendor.items,
        _isScanned = true,
    }
    -- A scan of a vendor following a moving event holds a past spot.
    local tracker = HA.DreamsurgeTracker
    local row = tracker and npcID == tracker.NPC_ID and self:GetVendor(npcID)
    if row then
        vendorObj.mapID, vendorObj.x, vendorObj.y, vendorObj.zone =
            row.mapID, row.x, row.y, row.zone
    end
    return vendorObj
end

local function AddSeller(self, result, kind, npcID, vendor)
    if kind == "copy" then
        vendor = ProjectVendorWithItems(self, vendor, npcID)
    elseif kind == "scan" then
        vendor = ScannedVendorRecord(self, npcID, vendor)
    end
    result[#result + 1] = self:GetUsableSpot(vendor)
end

-- Get all vendors that sell a specific item
function VendorData:GetVendorsForItem(itemID)
    local result = {}
    if itemID then EachSeller(self, itemID, {}, AddSeller, result) end
    return result
end

local sellerSeen = {}
local function StopAtFirst() return true end

-- Whether GetVendorsForItem lists any vendor for the item, building no vendor records.
function VendorData:HasSellerForItem(itemID)
    if not itemID then return false end
    wipe(sellerSeen)
    return EachSeller(self, itemID, sellerSeen, StopAtFirst)
end

-- The player's map and position on it; the position is nil when it can't be read.
local function PlayerMapPosition()
    local mapID = C_Map.GetBestMapForUnit("player")
    return mapID, mapID and C_Map.GetPlayerMapPosition(mapID, "player")
end

-- Straight-line distance from the player to a position on the player's own map;
-- nil for a position on any other map.
local function DistanceOnPlayerMap(playerMapID, playerPos, mapID, x, y)
    if mapID ~= playerMapID or not (x and y) then return nil end
    local dx = x - playerPos.x
    local dy = y - playerPos.y
    return math.sqrt(dx*dx + dy*dy)
end

-- Whether the second of two positions is nearer the player, by the same rule as
-- the closest-vendor pick: only a position on the player's map has a distance,
-- and when neither does, or they tie, the first wins.
function VendorData:IsSecondPositionNearer(mapID, x, y, otherMapID, otherX, otherY)
    local playerMapID, playerPos = PlayerMapPosition()
    if not playerPos then return false end
    local other = DistanceOnPlayerMap(playerMapID, playerPos, otherMapID, otherX, otherY)
    if not other then return false end
    local first = DistanceOnPlayerMap(playerMapID, playerPos, mapID, x, y)
    return not first or other < first
end

-- Get the closest vendor that sells a specific item
function VendorData:GetClosestVendorForItem(itemID)
    local vendorList = self:GetVendorsForItem(itemID)
    if #vendorList == 0 then
        return nil
    end

    -- Only vendors this character can use, when it can use any: a vendor with a twin for the other faction is
    -- named, not its twin.
    local CanUse = HA.VendorFilter.CanUseVendor
    local first
    for _, vendor in ipairs(vendorList) do
        if CanUse(vendor) then first = vendor break end
    end
    local ownOnly = first ~= nil
    first = first or vendorList[1]
    if first.locations then first = ProjectVendorWithItems(self, self:GetPreferredLocation(first)) end

    -- Get player's current map and position
    local playerMapID, playerPos = PlayerMapPosition()

    if not playerMapID or not playerPos then
        return first
    end

    -- Nearest position across vendors. A vendor whose two positions share a map serves a faction at each, so only
    -- the position this character can use stands for it when the other is unusable; every vendor then competes on
    -- distance alone.
    local closestVendor, closestIsSecondPosition, closestDistance = nil, false, math.huge
    local ancestorVendor
    local CanUsePosition = HA.VendorFilter.CanUseVendorPosition

    for _, vendor in ipairs(vendorList) do repeat
        if ownOnly and not CanUse(vendor) then break end
        if vendor.locations then
            local location, isLocal = self:GetPreferredLocation(vendor)
            if isLocal and location.mapID ~= playerMapID then
                ancestorVendor = ancestorVendor or ProjectVendorWithItems(self, location)
                break
            end
            if location.mapID ~= vendor.mapID then
                vendor = ProjectVendorWithItems(self, location)
            end
        end
        local otherMapID, otherX, otherY = self:GetOtherPosition(vendor)
        local skipFirst, skipSecond = false, false
        if otherMapID ~= nil and otherMapID == vendor.mapID then
            local usableFirst, usableSecond = CanUsePosition(vendor, false), CanUsePosition(vendor, true)
            skipFirst, skipSecond = usableSecond and not usableFirst, usableFirst and not usableSecond
        end
        local distance = DistanceOnPlayerMap(playerMapID, playerPos, vendor.mapID, vendor.x, vendor.y)
        if not skipFirst and distance and distance < closestDistance then
            closestDistance = distance
            closestVendor = vendor
            closestIsSecondPosition = false
        end

        distance = DistanceOnPlayerMap(playerMapID, playerPos, otherMapID, otherX, otherY)
        if not skipSecond and distance and distance < closestDistance then
            closestDistance = distance
            closestVendor = vendor
            closestIsSecondPosition = true
        end
    until true end

    if closestIsSecondPosition then
        return GetSecondPositionCopy(self, closestVendor) or closestVendor
    end

    return closestVendor or ancestorVendor or first
end

-- Search vendors by name or zone
function VendorData:SearchVendors(searchText)
    if not searchText or searchText == "" then
        return {}
    end

    local lowerSearch = searchText:lower()
    local result = {}
    local addedNPCs = {}

    -- Search static identity data
    local staticVendors = HA.VendorIdentity and HA.VendorIdentity.Vendors
    if staticVendors then
        for npcID, vendor in pairs(staticVendors) do
            local matched = false
            if vendor.name and vendor.name:lower():find(lowerSearch, 1, true) then
                matched = true
            elseif vendor.zone and vendor.zone:lower():find(lowerSearch, 1, true) then
                matched = true
            elseif vendor.subzone and vendor.subzone:lower():find(lowerSearch, 1, true) then
                matched = true
            elseif vendor.notes and vendor.notes:lower():find(lowerSearch, 1, true) then
                matched = true
            end
            if not matched and vendor.locations then
                for _, site in ipairs(vendor.locations) do
                    if site.zone:lower():find(lowerSearch, 1, true) or site.subzone:lower():find(lowerSearch, 1, true) then
                        matched = true
                        break
                    end
                end
            end
            if matched then
                if not IsHiddenVendor(vendor) then
                    result[#result + 1] = ProjectVendorWithItems(self, vendor, npcID)
                end
                addedNPCs[npcID] = true
            end
        end
    end

    -- Search endeavor vendors
    if HA.EndeavorsData and HA.EndeavorsData.Vendors then
        for npcID, vendor in pairs(HA.EndeavorsData.Vendors) do
            if not addedNPCs[npcID] then
                local matched = false
                if vendor.name and vendor.name:lower():find(lowerSearch, 1, true) then
                    matched = true
                elseif vendor.zone and vendor.zone:lower():find(lowerSearch, 1, true) then
                    matched = true
                elseif vendor.subzone and vendor.subzone:lower():find(lowerSearch, 1, true) then
                    matched = true
                elseif vendor.notes and vendor.notes:lower():find(lowerSearch, 1, true) then
                    matched = true
                end
                if matched and ShouldIncludeEndeavorVendorForDisplay(vendor) then
                    if not IsHiddenVendor(vendor) then
                        result[#result + 1] = vendor
                    end
                    addedNPCs[npcID] = true
                end
            end
        end
    end

    -- Search active event vendors
    if HA.EventSources and HA.EventSources.EventVendors then
        for npcID, vendor in pairs(HA.EventSources.EventVendors) do
            if not addedNPCs[npcID] then
                if not self:IsHolidayVendorHidden(npcID) then
                    local matched = false
                    if vendor.name and vendor.name:lower():find(lowerSearch, 1, true) then
                        matched = true
                    elseif vendor.zone and vendor.zone:lower():find(lowerSearch, 1, true) then
                        matched = true
                    elseif vendor.event and vendor.event:lower():find(lowerSearch, 1, true) then
                        matched = true
                    end
                    if matched and not IsHiddenVendor(vendor) then
                        result[#result + 1] = vendor
                        addedNPCs[npcID] = true
                    end
                end
            end
        end
    end

    return result
end

-- Get all vendors (includes active event vendors; anySeason adds the holiday vendors whose holiday is off)
function VendorData:GetAllVendors(anySeason, includeLocations)
    local result = {}
    local addedNPCs = {}

    -- Static identity vendors
    local staticVendors = HA.VendorIdentity and HA.VendorIdentity:GetAllVendors()
    if staticVendors then
        for _, vendor in ipairs(staticVendors) do
            local row = ProjectVendorWithItems(self, vendor)
            result[#result + 1] = row
            if includeLocations and vendor.locations then
                row.isMapLocation = true
                local rows = self:GetLocationRows(vendor)
                for index = 2, #rows do
                    local extra = ProjectVendorWithItems(self, rows[index])
                    extra.isMapLocation = true
                    result[#result + 1] = extra
                end
            end
            if vendor.npcID then
                addedNPCs[vendor.npcID] = true
            end
        end
    end

    -- Append endeavor vendors
    if HA.EndeavorsData and HA.EndeavorsData.Vendors then
        for _, vendor in pairs(HA.EndeavorsData.Vendors) do
            if vendor.npcID and not addedNPCs[vendor.npcID] then
                result[#result + 1] = vendor
                addedNPCs[vendor.npcID] = true
            end
        end
    end

    -- Append active event vendors
    if HA.EventSources and HA.EventSources.EventVendors then
        for npcID, vendor in pairs(HA.EventSources.EventVendors) do
            if vendor.npcID and not addedNPCs[vendor.npcID] then
                if anySeason or not self:IsHolidayVendorHidden(npcID) then  -- npcID = the pairs key
                    -- A copy, as for identity rows: callers may write fields onto
                    -- what they get, and the shipped row's npcID is the gate's key.
                    result[#result + 1] = ProjectVendorWithItems(self, vendor, npcID)
                    addedNPCs[vendor.npcID] = true
                end
            end
        end
    end

    return result
end

-- Get vendor count
function VendorData:GetVendorCount()
    local count = 0
    if HA.VendorIdentity then
        count = count + HA.VendorIdentity:GetVendorCount()
    end
    if HA.EndeavorsData then
        count = count + (HA.EndeavorsData.VendorCount or 0)
    end
    return count
end

-- Get vendors by expansion
function VendorData:GetVendorsByExpansion(expansion)
    local result = {}
    local staticVendors = HA.VendorIdentity and HA.VendorIdentity:GetVendorsByExpansion(expansion)
    if staticVendors then
        for _, vendor in ipairs(staticVendors) do
            result[#result + 1] = ProjectVendorWithItems(self, vendor)
        end
    end
    if HA.EndeavorsData and HA.EndeavorsData.Vendors then
        for _, vendor in pairs(HA.EndeavorsData.Vendors) do
            if vendor.expansion == expansion then
                result[#result + 1] = vendor
            end
        end
    end
    return result
end

-------------------------------------------------------------------------------
-- Vendor Name Lookup Functions
-- For cross-referencing DecorSources data with the static vendor tables
-------------------------------------------------------------------------------

-- Get NPC IDs for a vendor name (from VendorNameToNPC mapping)
function VendorData:GetNPCsForVendorName(vendorName)
    return self.VendorNameToNPC[vendorName]
end

-- Get vendor name for an NPC ID (reverse lookup)
function VendorData:GetVendorNameForNPC(npcID)
    return self.NPCToVendorName[npcID]
end

-- Check if a vendor name is known in our mapping
function VendorData:HasVendorName(vendorName)
    return self.VendorNameToNPC[vendorName] ~= nil
end

-- Get all vendors matching a DecorSources vendor name
function VendorData:GetVendorsByDecorSourceName(vendorName)
    local npcIDs = self:GetNPCsForVendorName(vendorName)
    if not npcIDs then return {} end

    local vendors = {}
    for _, npcID in ipairs(npcIDs) do
        local vendor = self:GetVendor(npcID)
        if vendor then
            table.insert(vendors, vendor)
        end
    end
    return vendors
end

-- Build the reverse lookup table (called during initialization)
function VendorData:BuildNameIndex()
    -- Build set of NPC IDs already covered by manual entries
    local coveredNPCs = {}

    for _, npcIDs in pairs(self.VendorNameToNPC) do
        if type(npcIDs) == "table" then
            for _, id in ipairs(npcIDs) do
                coveredNPCs[id] = true
            end
        else
            coveredNPCs[npcIDs] = true
        end
    end

    -- Auto-populate VendorNameToNPC from static identity data for any vendors
    -- not already in the manual table (preserves manual multi-NPC entries)
    local staticVendors = HA.VendorIdentity and HA.VendorIdentity.Vendors
    if staticVendors then
        -- Add any vendor from the static authority not already covered
        for npcID, vendor in pairs(staticVendors) do
            if vendor.name and not coveredNPCs[npcID] then
                local existing = self.VendorNameToNPC[vendor.name]
                if existing then
                    -- Name already mapped — append this NPC ID if not present
                    if type(existing) == "table" then
                        local found = false
                        for _, id in ipairs(existing) do
                            if id == npcID then found = true; break end
                        end
                        if not found then
                            table.insert(existing, npcID)
                        end
                    else
                        if existing ~= npcID then
                            self.VendorNameToNPC[vendor.name] = {existing, npcID}
                        end
                    end
                else
                    self.VendorNameToNPC[vendor.name] = {npcID}
                end
            end
        end
    end

    -- Also populate from EndeavorsData vendors
    if HA.EndeavorsData and HA.EndeavorsData.Vendors then
        for npcID, vendor in pairs(HA.EndeavorsData.Vendors) do
            if vendor.name and not coveredNPCs[npcID] then
                local existing = self.VendorNameToNPC[vendor.name]
                if existing then
                    if type(existing) == "table" then
                        local found = false
                        for _, id in ipairs(existing) do
                            if id == npcID then found = true; break end
                        end
                        if not found then
                            table.insert(existing, npcID)
                        end
                    else
                        if existing ~= npcID then
                            self.VendorNameToNPC[vendor.name] = {existing, npcID}
                        end
                    end
                else
                    self.VendorNameToNPC[vendor.name] = {npcID}
                end
            end
        end
    end

    -- Build reverse lookup: NPC ID -> vendor name
    self.NPCToVendorName = {}
    for name, npcIDs in pairs(self.VendorNameToNPC) do
        if type(npcIDs) == "table" then
            for _, npcID in ipairs(npcIDs) do
                self.NPCToVendorName[npcID] = name
            end
        else
            self.NPCToVendorName[npcIDs] = name
        end
    end
end

-------------------------------------------------------------------------------
-- Scanned Vendor Index
-------------------------------------------------------------------------------

-- Build reverse indexes from scanned vendor data:
--   ScannedByItemID:   itemID -> {npcID, ...}
--   ScannedItemsByNPC: npcID -> {itemID -> {item, ...}}  (ordered, original scan-array order)
-- ScannedItemsByNPC's lists hold LIVE references into db.global.scannedVendors
-- item tables, not copies -- this is not a copy-on-read cache. In particular,
-- GetRequirements' requirement-normalizer (SourceManager.lua's
-- normalizeAndValidateRequirement) already rewrites unknown-type requirements'
-- .type/.faction/.standing fields in place through this same reference,
-- writing back into SavedVariables (pre-existing behavior, unchanged by this accessor) —
-- callers must not assume nothing writes back through it.
function VendorData:BuildScannedIndex()
    self.ScannedByItemID = {}
    self.ScannedItemsByNPC = {}
    self.ScannedCostState = {}

    local db = HA.Addon and HA.Addon.db
    if not db or not db.global then
        return
    end
    self:BuildCostEvidenceIndex(db.global)
    if not db.global.scannedVendors then
        return
    end

    local itemCount = 0
    for npcID, vendorRecord in pairs(db.global.scannedVendors) do
        local items = vendorRecord.items
        if items then
            local byItem = {}
            self.ScannedItemsByNPC[npcID] = byItem
            for _, item in ipairs(items) do
                local itemID = self:GetItemID(item)
                if itemID then
                    if not byItem[itemID] then
                        byItem[itemID] = {}
                        if not self:IsOfferAwaitingMerchantConfirmation(npcID, itemID) then
                            if not self.ScannedByItemID[itemID] then
                                self.ScannedByItemID[itemID] = {}
                                itemCount = itemCount + 1
                            end
                            table.insert(self.ScannedByItemID[itemID], npcID)
                        end
                    end
                    table.insert(byItem[itemID], item)
                end
            end
            -- Every record's priced rows are compared, however the scan was
            -- identified: evidence is only retained for pairs relevant when
            -- scanned, so a set shipped later must still see these rows.
            self:IndexLegacyCostRows(db.global, npcID, vendorRecord, byItem)
        end
    end

    if HA.Addon then
        HA.Addon:Debug("VendorData scanned index built:", itemCount, "unique items")
    end
end

local function ScannedCostStateFor(self, npcID, itemID)
    local byItem = self.ScannedCostState[npcID]
    if not byItem then
        byItem = {}
        self.ScannedCostState[npcID] = byItem
    end
    local state = byItem[itemID]
    if not state then
        state = {}
        byItem[itemID] = state
    end
    return state
end

-- Sidecar entries, keyed by the scanner's canonical vendor ID.
function VendorData:BuildCostEvidenceIndex(global)
    local evidence = global.vendorCostEvidence
    if not evidence then return end
    for npcID, byItem in pairs(evidence) do
        for itemID, entry in pairs(byItem) do
            ScannedCostStateFor(self, npcID, itemID).evidence = entry
        end
    end
end

-- A scanned record's rows for one item join the whole-set index when they
-- hold several distinct priced bundles, or when the shipped pair is a
-- whole-set pair (under this ID or the shipped ID a name correction
-- replaced). Rows are never grouped into an observation.
function VendorData:IndexLegacyCostRows(global, npcID, vendorRecord, byItem)
    local shippedByNPC = self.ShippedCostState and self.ShippedCostState[npcID]
    local correction = vendorRecord.name and global.npcIDCorrections
        and global.npcIDCorrections[vendorRecord.name]
    local correctedShipped = correction and correction.newID == npcID and self.ShippedCostState
        and self.ShippedCostState[correction.oldID]
    for itemID, rows in pairs(byItem) do
        local tracked = (shippedByNPC and shippedByNPC[itemID])
            or (correctedShipped and correctedShipped[itemID])
        if tracked or #rows > 1 then
            local bundles, seen, distinct = {}, {}, 0
            for _, row in ipairs(rows) do
                -- A row the scan marked incomplete is a partial read: it can
                -- neither confirm nor contradict a set. Rows saved without the
                -- field keep their legacy treatment.
                local cost = row.costComplete ~= false and self:NormalizeScannedCost(row) or nil
                if cost then
                    local signature = ScannedRowSignature(row, cost)
                    if not seen[signature] then
                        seen[signature] = true
                        distinct = distinct + 1
                        local bundle = {
                            gold = cost.gold,
                            currencies = cost.currencies,
                            items = cost.items,
                            purchaseQuantity = row.stackCount,
                        }
                        bundles[#bundles + 1] = bundle
                    end
                end
            end
            if (tracked and distinct > 0) or distinct > 1 then
                ScannedCostStateFor(self, npcID, itemID).legacyBundles = bundles
            end
        end
    end
end

-- Get all scanned items for (npcID, itemID), in original scan-array order.
-- May return more than one entry -- the same itemID can occupy more than one
-- merchant slot on one vendor (why GetRequirements' merge-all
-- contract needs a list, not a single record). Returns nil if none scanned.
--
-- Init-order invariant: returns nil for everything until VendorData:Initialize()
-- has run BuildScannedIndex() (see core.lua's init sequence). Do not add a
-- lazy build-on-nil fallback here -- that would be a new invalidation-adjacent
-- trigger, defeating this design's "zero new invalidation triggers" guarantee.
function VendorData:GetScannedVendorItems(npcID, itemID)
    local byItem = self.ScannedItemsByNPC and self.ScannedItemsByNPC[npcID]
    return byItem and byItem[itemID]
end

-------------------------------------------------------------------------------
-- Initialization
-------------------------------------------------------------------------------

function VendorData:Initialize()
    -- Build indexes in the static vendor authority.
    if HA.VendorIdentity and HA.VendorIdentity.BuildIndexes then
        HA.VendorIdentity:BuildIndexes()
    end

    self:BuildOfferIndexes()

    -- per-npcID memo for GetVendorItems. GetOffers' four input tables
    -- are static after load with no runtime writers, so this needs no
    -- invalidation hook -- see GetVendorItems for the full rationale.
    -- VendorItemsMemoCount tracks population for the insert-site
    -- eviction cap (InsertVendorItemsMemo below) -- reset here alongside the
    -- memo itself.
    self.VendorItemsMemo = {}
    self.VendorItemsMemoCount = 0

    -- Build reverse lookup for vendor names
    self:BuildNameIndex()

    -- Build scanned vendor item index
    self:BuildScannedIndex()
    self.isInitialized = true

    -- No VENDOR_SCANNED listener here: ScanPersistence:SaveVendorData already
    -- calls InvalidateVendorCaches() (which rebuilds this index) before firing
    -- VENDOR_SCANNED, so a second rebuild off that event would just redo the
    -- same work (perf cleanup, see ScanPersistence.lua's InvalidateVendorCaches
    -- call comment for the ordering guarantee).

    if HA.Addon then
        local nameCount = 0
        for _ in pairs(self.VendorNameToNPC) do
            nameCount = nameCount + 1
        end
        HA.Addon:Debug("VendorData initialized with", self:GetVendorCount(), "vendors")
        HA.Addon:Debug("  VendorNameToNPC mappings:", nameCount)
    end
end

-------------------------------------------------------------------------------
-- Offer Data
-------------------------------------------------------------------------------

local LAMP_VENDOR_NPC = 105986
local MAELSTROM_LAVA_LAMP = 257403

-- Remove these display checks and their callers when the disputed offer is confirmed.
function VendorData:IsOfferAwaitingMerchantConfirmation(npcID, itemID)
    return itemID == MAELSTROM_LAVA_LAMP and npcID == LAMP_VENDOR_NPC and HA.VendorOffers
        and HA.VendorOffers.Tombstones[npcID .. ":" .. itemID]
end

function VendorData:IsVendorSourceAwaitingMerchantConfirmation(itemID, vendorName)
    if not self:IsOfferAwaitingMerchantConfirmation(LAMP_VENDOR_NPC, itemID) then return false end
    local vendor = HA.VendorIdentity and HA.VendorIdentity.Vendors[LAMP_VENDOR_NPC]
    return vendor and vendor.name == vendorName
end

-- Get the merged offer table for an NPC from VendorOffers.
-- Returns {[itemID] = offerRecord, ...} with ManualOverrides winning over GeneratedBase,
-- StagedAdditions merging at lowest precedence (reviewed-but-unverified rows staged by the data build,
-- Data/VendorStagedAdditions.lua), and Tombstones suppressing entries.
-- Returns nil if no offer data exists for npcID.
function VendorData:GetOffers(npcID)
    if not HA.VendorOffers then return nil end
    local base       = HA.VendorOffers.GeneratedBase[npcID]
    local overrides  = HA.VendorOffers.ManualOverrides[npcID]
    local staged     = HA.VendorOffers.StagedAdditions and HA.VendorOffers.StagedAdditions[npcID]
    local tombstones = HA.VendorOffers.Tombstones
    if not base and not overrides and not staged then return nil end
    local result = {}
    if overrides then
        for itemID, offer in pairs(overrides) do
            local key = tostring(npcID) .. ":" .. tostring(itemID)
            if not tombstones[itemID] and not tombstones[key] then
                result[itemID] = offer
            end
        end
    end
    if base then
        for itemID, offer in pairs(base) do
            if not result[itemID] then
                local key = tostring(npcID) .. ":" .. tostring(itemID)
                if not tombstones[itemID] and not tombstones[key] then
                    result[itemID] = offer
                end
            end
        end
    end
    if staged then
        for itemID, offer in pairs(staged) do
            if not result[itemID] then
                local key = tostring(npcID) .. ":" .. tostring(itemID)
                if not tombstones[itemID] and not tombstones[key] then
                    result[itemID] = offer
                end
            end
        end
    end
    return next(result) and result or nil
end

-- One offer bundle (primary fields or one alternativeCosts entry) as a
-- normalized cost, or nil when it carries no price or component.
local function OfferBundleToCost(offer)
    local cost = nil

    if offer.price and offer.price > 0 then
        cost = cost or {}
        cost.gold = offer.price
    end

    if offer.currencies and #offer.currencies > 0 then
        cost = cost or {}
        cost.currencies = {}
        for _, currency in ipairs(offer.currencies) do
            cost.currencies[#cost.currencies + 1] = {
                id = currency.id,
                amount = currency.amount,
                name = currency.name,
            }
        end
    end

    if offer.namedCosts and #offer.namedCosts > 0 then
        cost = cost or {}
        cost.currencies = cost.currencies or {}
        for _, namedCost in ipairs(offer.namedCosts) do
            cost.currencies[#cost.currencies + 1] = {
                name = namedCost.name,
                amount = namedCost.amount,
            }
        end
    end

    if offer.itemCosts and #offer.itemCosts > 0 then
        cost = cost or {}
        cost.items = {}
        for _, itemCost in ipairs(offer.itemCosts) do
            cost.items[#cost.items + 1] = {
                id = itemCost.id or itemCost.itemID,
                amount = itemCost.amount,
                name = itemCost.name,
            }
        end
    end

    return cost
end

-- Every bundle of an alternative set must be positively known to buy one
-- item: the price column cannot say how many a payment buys.
local function AllQuantitiesOne(offer)
    if offer.purchaseQuantity ~= 1 then return false end
    for _, alternative in ipairs(offer.alternativeCosts) do
        if alternative.purchaseQuantity ~= 1 then return false end
    end
    return true
end

-- The cost status a shipped offer declares, or nil for an ordinary row.
-- Alternatives without positively compatible eligibility are at most
-- qualified (display-only review), otherwise unresolved.
function VendorData:GetOfferCostStatus(offer)
    local _ = self
    if not offer then return nil end
    if offer.costStatus == COST_STATUS_UNRESOLVED then
        return COST_STATUS_UNRESOLVED
    end
    if offer.alternativeCosts and #offer.alternativeCosts > 0 then
        local costSet = offer.costSet
        if not costSet or costSet.coverage ~= "complete" or not AllQuantitiesOne(offer) then
            return COST_STATUS_UNRESOLVED
        end
        if costSet.eligibility == "compatible" and offer.costStatus ~= COST_STATUS_QUALIFIED then
            return COST_STATUS_VERIFIED
        end
        if costSet.qualification == "display-only" then
            return COST_STATUS_QUALIFIED
        end
        return COST_STATUS_UNRESOLVED
    end
    if offer.costStatus == COST_STATUS_QUALIFIED or offer.costStatus == COST_STATUS_VERIFIED then
        return offer.costStatus
    end
    return nil
end

-- A VendorOffers row as one normalized cost: primary bundle, alternatives,
-- quantity and declared status. nil for a row without price or status.
function VendorData:OfferToCost(offer, status)
    if not offer then return nil end
    status = status or self:GetOfferCostStatus(offer)
    local cost = OfferBundleToCost(offer)
    if offer.alternativeCosts and #offer.alternativeCosts > 0 then
        cost = cost or {}
        cost.alternatives = {}
        for i, alternative in ipairs(offer.alternativeCosts) do
            local bundle = OfferBundleToCost(alternative) or {}
            bundle.purchaseQuantity = alternative.purchaseQuantity
            cost.alternatives[i] = bundle
        end
    end
    if cost then
        cost.purchaseQuantity = offer.purchaseQuantity
    end
    if status then
        cost = cost or {}
        cost.status = status
    end
    return cost
end

-- Convert a VendorOffers row into the legacy item shape older consumers expect.
function VendorData:OfferToLegacyItem(itemID, offer)
    if not offer then return itemID end

    local cost = self:OfferToCost(offer)
    if not cost then
        return itemID
    end

    return { itemID, cost = cost }
end

-- memoized per npcID (VendorItemsMemo, built in Initialize()). The
-- lazy `or {}` below covers standalone/partial-mock test harnesses that load
-- this file without calling Initialize(). GetOffers' four input tables
-- (GeneratedBase, ManualOverrides, StagedAdditions, Tombstones) are static
-- after addon load with no runtime writers -- no *correctness* invalidation
-- is needed; the wipes exist purely for memory (the eviction cap and
-- BadgeCalculation's end-of-pass flush, below).
-- eviction cap for VendorItemsMemo. Unlike SourceManager's
-- allSourcesCache (Cache A), which is capped by distinct ITEM count, this
-- cache's unit is VENDORS: GetAllVendors() walks a static working set of
-- ~225 vendors on every pass, and a live session adds scanned-vendor npcIDs
-- on top of that. A cap below the working set produces permanent zero
-- cross-walk reuse -- measured: 225/225/225 GetOffers rebuilds per pass at
-- cap 64, vs 0/0/0 at cap 256+. At 512 this cap is a safety valve against
-- unbounded growth, not the primary memory-relief mechanism -- that's
-- BadgeCalculation's end-of-prewarm-pass flush (below), which carries H's
-- actual memory relief. Counter lives on self (not a module-level local) so
-- it stays in step with the lazy `or {}` fallback below for standalone test
-- harnesses. Both insert sites in GetVendorItems (the empty-offers path and
-- the built-items path) route through the one helper below so the cap can't
-- be satisfied at one site and skipped at the other.
local VENDOR_ITEMS_MEMO_MAX_ENTRIES = 512

local function InsertVendorItemsMemo(self, npcID, value)
    if self.VendorItemsMemoCount >= VENDOR_ITEMS_MEMO_MAX_ENTRIES then
        self:InvalidateVendorItemsMemo()
    end
    self.VendorItemsMemo[npcID] = value
    self.VendorItemsMemoCount = self.VendorItemsMemoCount + 1
    return value
end

-- narrow wipe of VendorItemsMemo alone, mirroring
-- SourceManager:InvalidateSourcesMemo -- used by the cap above and by
-- BadgeCalculation's end-of-prewarm-pass flush.
function VendorData:InvalidateVendorItemsMemo()
    self.VendorItemsMemo = {}
    self.VendorItemsMemoCount = 0
end

function VendorData:GetVendorItems(npcID)
    -- Lua can read a table with a nil key but not write one -- a nil npcID
    -- used to fall through GetOffers to a plain `return {}`; preserve that
    -- tolerance rather than letting the memo write turn it into a hard
    -- error (existing ProjectVendorWithItems call sites already
    -- guard on `if vendor.npcID then`, treating an unstamped record as
    -- possible). Same reasoning for a not-yet-loaded HA.VendorOffers: don't
    -- memoize "offers table unavailable" as if it were "vendor has none".
    if npcID == nil or not HA.VendorOffers then return {} end

    self.VendorItemsMemo = self.VendorItemsMemo or {}
    self.VendorItemsMemoCount = self.VendorItemsMemoCount or 0
    local cached = self.VendorItemsMemo[npcID]
    if cached then return cached end

    local offers = self:GetOffers(npcID)
    if not offers then
        return InsertVendorItemsMemo(self, npcID, {})
    end

    local ordered = {}
    for itemID, offer in pairs(offers) do
        ordered[#ordered + 1] = {
            itemID = itemID,
            offer = offer,
            displayOrder = offer.displayOrder or 999999,
        }
    end
    table.sort(ordered, function(left, right)
        if left.displayOrder ~= right.displayOrder then
            return left.displayOrder < right.displayOrder
        end
        return left.itemID < right.itemID
    end)

    local items = {}
    for _, row in ipairs(ordered) do
        items[#items + 1] = self:OfferToLegacyItem(row.itemID, row.offer)
    end
    return InsertVendorItemsMemo(self, npcID, items)
end

function VendorData:GetItemsForVendor(vendorOrNPC)
    if not vendorOrNPC then return {} end

    if type(vendorOrNPC) == "number" then
        return self:GetVendorItems(vendorOrNPC)
    end

    -- Scanned vendor objects carry their own authoritative item rows; a known
    -- vendor scanned selling an item the static offers lack must not have that
    -- row shadowed by offer projection.
    if vendorOrNPC._isScanned then
        return vendorOrNPC.items or {}
    end

    local npcID = vendorOrNPC.npcID
    if npcID then
        local projectedItems = self:GetVendorItems(npcID)
        if projectedItems and #projectedItems > 0 then
            return projectedItems
        end
    end

    return vendorOrNPC.items or {}
end

function VendorData:GetOfferItemCount()
    local count = 0
    if not self.OfferByItemID then return count end
    for _ in pairs(self.OfferByItemID) do
        count = count + 1
    end
    return count
end

function VendorData:HasOfferForItem(itemID)
    return self.OfferByItemID ~= nil and self.OfferByItemID[itemID] ~= nil
end

-- For an Endeavor vendor (a record or an NPC ID, scan-built records included), whether the running theme is
-- its own: true only when the game has reported the theme; false for an unknown or unmapped theme. nil for any
-- other vendor.
function VendorData:IsEndeavorVendorActive(vendor)
    local ED = HA.EndeavorsData
    if not ED then return nil end
    local isRecord = type(vendor) == "table"
    local theme = ED:GetThemeForVendor(vendor)
    if not (theme or (isRecord and vendor.endeavor) or (ED.Vendors and ED.Vendors[isRecord and vendor.npcID or vendor])) then
        return nil
    end
    return theme ~= nil and ED:IsThemeActive(theme) == true
end

-- Whether a listed vendor (a record or an NPC ID) is selling now: false for a holiday vendor out of season and
-- for an Endeavor vendor whose theme is not running, true for every other vendor.
function VendorData:IsVendorSellingNow(vendor)
    local npcID = type(vendor) == "table" and vendor.npcID or vendor
    return not self:IsHolidayVendorHidden(npcID) and self:IsEndeavorVendorActive(vendor) ~= false
end

function VendorData:GetVendorWithItems(npcID)
    return self:GetVendor(npcID)
end

-- BuildOfferIndexes only needs "does this npcID sell this itemID
-- at all" for the reverse index — it never needed GetOffers()'s full
-- ManualOverrides > GeneratedBase > StagedAdditions precedence merge (which
-- source's offer record wins is irrelevant to itemID membership). The old
-- version ran that full merge per npcID, then discarded everything but the
-- itemID keys. It also built a "npcID:itemID" string per item for every
-- vendor. This reads the raw tables directly and still applies
-- both tombstone forms (bare itemID and "npcID:itemID"), so tombstoned
-- pairs are excluded exactly as before; only npcIDs that actually carry a
-- pair-specific tombstone pay for the string build.
function VendorData:BuildOfferIndexes()
    self.OfferByItemID = {}
    if not HA.VendorOffers then return end

    local tombstones = HA.VendorOffers.Tombstones or {}

    local pairTombstoneNPCs = {}
    for key in pairs(tombstones) do
        -- Tombstones keys are either a bare itemID (number) or a
        -- "npcID:itemID" pair-specific string; only strings can match here.
        local npcIDText = type(key) == "string" and key:match("^(%d+):%d+$")
        if npcIDText then
            pairTombstoneNPCs[tonumber(npcIDText)] = true
        end
    end
    local seenNPCs = {}
    local function addNPC(npcID)
        if seenNPCs[npcID] then return end
        seenNPCs[npcID] = true

        local itemsSeenForNPC = {}
        local checkPairTombstone = pairTombstoneNPCs[npcID]

        local function addFromSource(offers)
            if not offers then return end
            for itemID in pairs(offers) do
                if not itemsSeenForNPC[itemID] and not tombstones[itemID] then
                    -- Truthiness, not == true: a future tombstone written as
                    -- ["npc:item"] = "reason" must suppress here exactly as it
                    -- does in GetOffers, or the pair resurrects in this index.
                    local suppressed = checkPairTombstone
                        and tombstones[tostring(npcID) .. ":" .. tostring(itemID)]
                    if not suppressed then
                        itemsSeenForNPC[itemID] = true
                        self.OfferByItemID[itemID] = self.OfferByItemID[itemID] or {}
                        table.insert(self.OfferByItemID[itemID], npcID)
                    end
                end
            end
        end

        addFromSource(HA.VendorOffers.GeneratedBase and HA.VendorOffers.GeneratedBase[npcID])
        addFromSource(HA.VendorOffers.ManualOverrides and HA.VendorOffers.ManualOverrides[npcID])
        addFromSource(HA.VendorOffers.StagedAdditions and HA.VendorOffers.StagedAdditions[npcID])
    end

    for npcID in pairs(HA.VendorOffers.GeneratedBase or {}) do addNPC(npcID) end
    for npcID in pairs(HA.VendorOffers.ManualOverrides or {}) do addNPC(npcID) end
    for npcID in pairs(HA.VendorOffers.StagedAdditions or {}) do addNPC(npcID) end

    self:BuildShippedCostStateIndex()
end

local function DeclaresCostSet(offer)
    return offer and (offer.costStatus ~= nil or offer.costSet ~= nil
        or (offer.alternativeCosts ~= nil and #offer.alternativeCosts > 0))
end

-- ShippedCostState[npcID][itemID] = {cost, status, observedAt} for every
-- effective shipped pair resolved as a whole set: one declaring alternatives
-- or a cost status, or an override over an alternative-bearing generated row.
-- Such an override with no cost set of its own cannot replace or extend the
-- generated set: an override repeating its primary bundle leaves it a
-- qualified reference, any other override leaves the pair unresolved.
function VendorData:BuildShippedCostStateIndex()
    local index = {}
    self.ShippedCostState = index
    local offers = HA.VendorOffers
    if not offers then return end
    local tombstones = offers.Tombstones or {}
    local base = offers.GeneratedBase or {}
    local overrides = offers.ManualOverrides or {}
    local staged = offers.StagedAdditions or {}

    local function Note(npcID, itemID)
        if index[npcID] and index[npcID][itemID] ~= nil then return end
        if tombstones[itemID] or tombstones[tostring(npcID) .. ":" .. tostring(itemID)] then return end
        local override = overrides[npcID] and overrides[npcID][itemID]
        local generated = base[npcID] and base[npcID][itemID]
        local effective = override or generated or (staged[npcID] and staged[npcID][itemID])

        local state
        if override and not DeclaresCostSet(override) and DeclaresCostSet(generated)
                and generated.alternativeCosts and #generated.alternativeCosts > 0 then
            local overrideSignature = self:CostSetSignature(OfferBundleToCost(override) or {})
            local generatedPrimary = self:CostSetSignature(OfferBundleToCost(generated) or {})
            local status = self:GetOfferCostStatus(generated)
            if overrideSignature ~= generatedPrimary or status == COST_STATUS_UNRESOLVED then
                status = COST_STATUS_UNRESOLVED
            else
                status = COST_STATUS_QUALIFIED
            end
            state = {cost = self:OfferToCost(generated, status), status = status, reconcile = true}
            state.observedAt = generated.costSet and generated.costSet.observedAt
        elseif DeclaresCostSet(effective) then
            local status = self:GetOfferCostStatus(effective) or COST_STATUS_UNRESOLVED
            state = {cost = self:OfferToCost(effective, status), status = status}
            state.observedAt = effective.costSet and effective.costSet.observedAt
        end
        index[npcID] = index[npcID] or {}
        index[npcID][itemID] = state or false
    end

    for _, tier in ipairs({base, overrides, staged}) do
        for npcID, rows in pairs(tier) do
            for itemID, offer in pairs(rows) do
                if DeclaresCostSet(offer) then Note(npcID, itemID) end
            end
        end
    end
end

-------------------------------------------------------------------------------
-- Whole-set cost resolution
-------------------------------------------------------------------------------

-- O(1) lookup of everything that makes a pair a whole-set pair, or nil for
-- an ordinary pair. Reads the shipped index (by the vendor's npcID) and the
-- scanned/evidence index (direct ID, then the corrected-ID fallback
-- GetScannedVendorRecord uses).
function VendorData:GetCostSetState(vendor, itemID)
    if not vendor or not itemID then return nil end
    local shippedByNPC = self.ShippedCostState and vendor.npcID and self.ShippedCostState[vendor.npcID]
    local shipped = shippedByNPC and shippedByNPC[itemID] or nil

    local scannedIndex = self.ScannedCostState
    local scannedByNPC = scannedIndex and vendor.npcID and scannedIndex[vendor.npcID]
    if not scannedByNPC and scannedIndex and vendor.name and HA.VendorScanner then
        local correctedID = HA.VendorScanner:GetCorrectedNPCID(vendor.name)
        scannedByNPC = correctedID and scannedIndex[correctedID]
    end
    local scanned = scannedByNPC and scannedByNPC[itemID] or nil

    if not shipped and not scanned then return nil end
    return {shipped = shipped or nil, scanned = scanned or nil}
end

local function SignatureSet(self, cost)
    local set = {}
    self:ForEachCostBundle(cost, function(bundle)
        set[self:CostBundleSignature(bundle)] = true
    end)
    return set
end

-- Whether every bundle of a witness or legacy row set is one of the
-- effective set's bundles. Quantity compares only where both sides know it.
local function BundleIn(self, signatureSet, bundle)
    local signature = self:CostBundleSignature(bundle)
    if signatureSet[signature] then return true end
    if bundle.purchaseQuantity == nil then
        local unknown = signature:gsub("|q[^|]*|", "|q?|", 1)
        for known in pairs(signatureSet) do
            if known:gsub("|q[^|]*|", "|q?|", 1) == unknown then return true end
        end
    end
    return false
end

-- cost, provenance, status for a whole-set pair.
--   * a retained complete local snapshot newer than the shipped set replaces
--     it whole (scanned / verified);
--   * otherwise the shipped set, with its declared status;
--   * any retained witness or legacy row whose bundle is not in the
--     effective set, or several distinct bundles with no approved set, leaves
--     the pair unresolved: no hybrid, first-row or source-text fallback.
function VendorData:ResolveCostSetState(state)
    local shipped = state.shipped
    local scanned = state.scanned
    local effective, provenance, status
    if shipped then
        effective, provenance, status = shipped.cost, "static", shipped.status
    end

    local evidence = scanned and scanned.evidence
    local selected = evidence and evidence.selected
    if selected and selected.cost
            and (not shipped or not shipped.observedAt
                or (selected.observedAt and selected.observedAt > shipped.observedAt)) then
        effective, provenance, status = selected.cost, "scanned", COST_STATUS_VERIFIED
    end

    local contradicted = false
    local signatureSet = effective and SignatureSet(self, effective)
    local function Check(bundle)
        if not signatureSet or not BundleIn(self, signatureSet, bundle) then
            contradicted = true
        end
    end
    if scanned and scanned.legacyBundles then
        for _, bundle in ipairs(scanned.legacyBundles) do Check(bundle) end
        if not effective then
            provenance = "legacy"
        end
    end
    -- Only complete bundles are compared: an incomplete read can neither
    -- confirm nor contradict a set.
    if evidence and evidence.unresolved then
        for _, witness in pairs(evidence.unresolved) do
            for _, bundle in ipairs(witness.bundles or {}) do Check(bundle) end
        end
        provenance = provenance or "scanned"
    end

    if contradicted or not effective or status == COST_STATUS_UNRESOLVED then
        return nil, provenance or "static", COST_STATUS_UNRESOLVED
    end
    return effective, provenance, status or COST_STATUS_LEGACY
end

-------------------------------------------------------------------------------
-- Vendor lookups for the browser
-------------------------------------------------------------------------------

-- The currencies a vendor's wares cost, as display strings (gold included), and whether an item currency's
-- name is still loading. itemIDs are the wares to judge.
function VendorData:GetVendorCurrencies(vendor, itemIDs)
    local out, seen, pending = {}, {}, false
    local function add(icon, name)
        if name and not seen[name] then
            seen[name] = true
            out[#out + 1] = (icon and "|T" .. icon .. ":0|t " or "") .. name
        end
    end
    -- Every price option counts, so a ware also sold for gold puts Gold in the list.
    local function visit(cost)
        if (cost.gold or 0) > 0 then add(nil, L["Gold"] or "Gold") end
        for _, c in ipairs(cost.currencies or {}) do
            local info = c.id and C_CurrencyInfo.GetCurrencyInfo(c.id) or c
            add(info.iconFileID, info.name or c.name)
        end
        for _, it in ipairs(cost.items or {}) do
            local name, waiting
            if it.id then name, waiting = HA.GetItemName(it.id) end
            name = name or it.name
            if name then add(it.id and C_Item.GetItemIconByID(it.id), name)
            elseif it.id and waiting then pending = true end
        end
    end
    for _, id in ipairs(itemIDs) do
        self:ForEachCostBundle(HA.SourceManager:GetVendorItemCost(id, vendor), visit)
    end
    return out, pending
end

-- The group a vendor belongs to: "Endeavor", an expansion from Constants.EXPANSION_ORDER, "Events", or "other".
-- A holiday vendor's group is Events in any season; whether it is listed at all is decided elsewhere.
-- GetVendorGroups gives the groups in list order and GetVendorGroupLabel names one in the client's language.
local groupTokens
local function GroupTokens()
    if not groupTokens then
        groupTokens = { Endeavor = false, Events = false }
        for _, e in ipairs(HA.Constants.EXPANSION_ORDER) do groupTokens[e[1]] = e[2] end
    end
    return groupTokens
end

function VendorData:GetVendorGroup(vendor)
    if vendor.endeavor then return "Endeavor" end
    if vendor.npcID and self:GetHolidayEvent(vendor.npcID) then return "Events" end
    return GroupTokens()[vendor.expansion] ~= nil and vendor.expansion or "other"
end

-- The expansions newest first, then Endeavor, Events and the rest.
function VendorData:GetVendorGroups()
    local _ = self
    local out = {}
    for _, e in ipairs(HA.Constants.EXPANSION_ORDER) do out[#out + 1] = e[1] end
    out[#out + 1] = "Endeavor"
    out[#out + 1] = "Events"
    out[#out + 1] = "other"
    return out
end

function VendorData:GetVendorGroupLabel(key)
    local _ = self
    if key == "other" then return L["Other Vendors"] or "Other Vendors" end
    if key == "Endeavor" then return L["Endeavors"] or "Endeavors" end
    if key == "Events" then return L["Events"] or "Events" end
    local token = GroupTokens()[key]
    return token and _G["EXPANSION_NAME" .. tostring(_G["LE_EXPANSION_" .. token])] or key
end

-- A creature's name in the player's language, read from the game's tooltip data for its ID. Placeholder text,
-- an empty line and a secret value are no name. An ask that finds none waits for the client to announce that
-- tooltip data, and the name queue then asks again, three asks in all; a wait the client never answers ends after
-- NAME_WAIT_TICKS and the shipped name stays. Names are kept for the session only.
local NPC_NAME_ASKS = 3
local npcNames, npcAsks, npcWait, npcWaitEnds, npcShipped = {}, {}, {}, {}, {}

-- Names wanted, asked a few at a time and never in combat, so a long list asks the client nothing in the frame
-- that draws it. NPC_NAMES_ARRIVED is announced at most once per tick, and only when a name differs from the
-- shipped one.
local NAMES_PER_TICK, NAME_TICK, NAME_WAIT_TICKS = 10, 0.2, 25
local nameQueue, nameQueued, nameHead, nameTail, nameTicking, nameTick = {}, {}, 1, 0, false, 0
local nameListener, AskQueuedNames
-- While asks are pending, lists are ordered by the names known when the asks began, so a list keeps its order as
-- names arrive. When the last ask is answered or given up after a name arrived, NPC_NAMES_ARRIVED is announced
-- once more and lists sort by the arrived names.
local orderNames, namesMoved = {}, false

local function StartNameTicks()
    if nameTicking then return end
    nameTicking = true
    for npcID, name in pairs(npcNames) do orderNames[npcID] = name end
    C_Timer.After(NAME_TICK, AskQueuedNames)
end

local function QueueName(npcID)
    nameTail = nameTail + 1
    nameQueue[nameTail] = npcID
    StartNameTicks()
end

local function StopWaiting(npcID)
    npcWait[npcID], npcWaitEnds[npcID] = nil, nil
    if not next(npcWait) then nameListener:UnregisterEvent("TOOLTIP_DATA_UPDATE") end
end

-- An awaited tooltip update hands its creature back to the queue.
local function OnTooltipData(_, _, dataInstanceID)
    for npcID, id in pairs(npcWait) do
        if id == dataInstanceID then
            StopWaiting(npcID)
            QueueName(npcID)
        end
    end
end

local function IsName(text)
    if issecretvalue and issecretvalue(text) then return false end
    return text and text ~= "" and text ~= _G.RETRIEVING_DATA and text ~= _G.UNKNOWNOBJECT
end

local function AskNpcName(npcID)
    npcAsks[npcID] = (npcAsks[npcID] or 0) + 1
    local data = C_TooltipInfo.GetHyperlink("unit:Creature-0-0-0-0-" .. npcID .. "-0000000000")
    local line = data and data.lines and data.lines[1]
    local text = line and line.leftText
    if IsName(text) then
        npcNames[npcID] = text
        return text
    end
    if npcAsks[npcID] < NPC_NAME_ASKS and data and data.dataInstanceID then
        if not nameListener then
            nameListener = CreateFrame("Frame")
            nameListener:SetScript("OnEvent", OnTooltipData)
        end
        nameListener:RegisterEvent("TOOLTIP_DATA_UPDATE")
        npcWait[npcID], npcWaitEnds[npcID] = data.dataInstanceID, nameTick + NAME_WAIT_TICKS
        StartNameTicks()
    end
end

AskQueuedNames = function()
    nameTick = nameTick + 1
    local changed = false
    if not InCombatLockdown() then
        for _ = 1, NAMES_PER_TICK do
            local npcID = nameQueue[nameHead]
            if not npcID then break end
            nameQueue[nameHead], nameHead = nil, nameHead + 1
            if not npcNames[npcID] and not npcWait[npcID] and (npcAsks[npcID] or 0) < NPC_NAME_ASKS then
                local name = AskNpcName(npcID)
                if name and name ~= npcShipped[npcID] then changed = true end
            end
        end
    end
    for npcID, ends in pairs(npcWaitEnds) do
        if ends <= nameTick then StopWaiting(npcID) end
    end
    namesMoved = namesMoved or changed
    if nameQueue[nameHead] or next(npcWait) then
        C_Timer.After(NAME_TICK, AskQueuedNames)
    else
        nameHead, nameTail, nameTicking = 1, 0, false
        changed, namesMoved = namesMoved, false
    end
    if changed then HA.Events:Fire("NPC_NAMES_ARRIVED") end
end

-- A creature's name as the client gives it; nil until known. The first ask is made at once; shippedName, when
-- given, is the name already shown, so a client name equal to it announces nothing.
function VendorData:GetNpcName(npcID, shippedName)
    npcShipped[npcID] = npcShipped[npcID] or shippedName
    return npcNames[npcID] or not npcAsks[npcID] and AskNpcName(npcID) or nil
end

-- A vendor's name as the game client gives it, in the player's language; the shipped name until the client's is
-- known. Reading it never asks the client at once: an unknown name is queued. Search matches either name.
function VendorData:GetVendorName(vendor)
    local npcID = vendor.npcID
    local name = npcID and npcNames[npcID]
    if name then return name end
    if npcID and not npcAsks[npcID] and not nameQueued[npcID] then
        nameQueued[npcID], npcShipped[npcID] = true, npcShipped[npcID] or vendor.name
        QueueName(npcID)
    end
    return vendor.name
end

-- The name a vendor list is ordered by: the shown name, except that while names are still being asked for it is
-- the name known when the asks began, so rows do not move under the cursor as each name arrives.
function VendorData:GetVendorOrderName(vendor)
    local shown, npcID = self:GetVendorName(vendor), vendor.npcID
    if not (nameTicking and npcID) then return shown end
    return orderNames[npcID] or vendor.name
end

-- The order of vendor lists: by GetVendorOrderName in list order (HA.CompareNames), then by NPC ID so equal names keep one order.
-- Sort lists when they are built.
function VendorData:VendorNameBefore(a, b)
    local c = HA.CompareNames(self:GetVendorOrderName(a) or "", self:GetVendorOrderName(b) or "")
    if c ~= 0 then return c < 0 end
    return (a.npcID or 0) < (b.npcID or 0)
end

function VendorData:GetPortrait(npcID)
    return HA.VendorPortraits and HA.VendorPortraits[npcID]
end

-- The newer of the shipped confirmation and the player's own scan, as "YYYY-MM-DD"; nil when neither.
function VendorData:GetConfirmedDate(vendor)
    local shipped = vendor.scanConfirmed
    local record = self:GetScannedVendorRecord(vendor)
    local mine = record and record.lastScanned and date("%Y-%m-%d", record.lastScanned)
    if mine and (not shipped or mine > shipped) then return mine end
    return shipped
end

local function WorldPosition(mapID, pos)
    local continent, world = C_Map.GetWorldPosFromMapPos(mapID, pos)
    if continent and world then
        local x, y = world:GetXY()
        return continent, x, y
    end
end

-- The squared world distance between two map positions (pos and otherPos are map vectors); nil when either has
-- no world position or they lie on different continents.
function VendorData:GetWorldDistance(mapID, pos, otherMapID, otherPos)
    local continent, x, y = WorldPosition(mapID, pos)
    if not continent then return nil end
    local otherContinent, otherX, otherY = WorldPosition(otherMapID, otherPos)
    if otherContinent ~= continent then return nil end
    return (otherX - x) ^ 2 + (otherY - y) ^ 2
end

function VendorData:InvalidateScannedCaches()
    self:BuildScannedIndex()
end

function VendorData:InvalidateVendorCaches()
    holidayItemIndex = nil
    if HA.VendorIdentity and HA.VendorIdentity.InvalidateVendorCache then
        HA.VendorIdentity:InvalidateVendorCache()
    end
    self:BuildOfferIndexes()
    self:BuildScannedIndex()
end


-------------------------------------------------------------------------------
-- Module Registration
-------------------------------------------------------------------------------

-- Register with main addon when it's ready
if HA.Addon then
    HA.Addon:RegisterModule("VendorData", VendorData)
end
