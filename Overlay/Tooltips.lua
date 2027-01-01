--[[
    Homestead - Tooltip Enhancements
    Add decor collection status and source info to item tooltips

    Supports:
    - Standard item tooltips (bags, merchants, etc.) via TooltipDataProcessor
    - Housing Catalog UI tooltips via EventRegistry "HousingCatalogEntry.TooltipCreated"

    Note: WoW 10.0.2+ uses TooltipDataProcessor instead of OnTooltipSetItem
]]

local _, HA = ...
local L = HA.L or {}

-- Upvalued Lua stdlib
local ipairs = ipairs
local tonumber = tonumber
local pcall = pcall
local stringMatch = string.match

-- Local state
local isHooked = false
local isCatalogHooked = false
local merchantFrameOpen = false   -- Set by MERCHANT_SHOW, cleared by MERCHANT_CLOSED
local cachedMerchantNpcID = nil   -- Best-effort NPC ID cache for vendor-scoped requirements
local lastDebugKey = nil         -- Throttle debug logging (item+context+detailed)
local lastTooltipFrame = nil     -- Tooltip frame we most recently augmented
local lastTooltipOwner = nil     -- Owner frame of last decor tooltip (for Shift refresh)
local lastShiftState = false     -- Previous Shift key state (anti-thrash)

local function DebugEnabled()
    return HA.DevAddon and HA.Addon and HA.Addon.db and HA.Addon.db.profile.debug
end

-- Colors
local COLOR_GREEN = {r = 0, g = 1, b = 0}
local COLOR_RED = {r = 1, g = 0, b = 0}
local COLOR_YELLOW = {r = 1, g = 0.82, b = 0}
local COLOR_WHITE = {r = 1, g = 1, b = 1}
local COLOR_GRAY = {r = 0.5, g = 0.5, b = 0.5}

-------------------------------------------------------------------------------
-- Helper Functions
-------------------------------------------------------------------------------

-- A localized label followed by its value, e.g. "Source:" then the vendor name.
local function LabelLine(label, value)
    return label .. " " .. value
end

-- Extract item ID from item link
local function GetItemIDFromLink(itemLink)
    if not itemLink then return nil end
    local itemID = itemLink:match("item:(%d+)")
    return itemID and tonumber(itemID)
end

local function GetNPCIDFromGUID(guid)
    if not guid then return nil end

    -- UnitGUID can be a restricted "secret string" in some merchant contexts
    -- (for example repair mounts/anvils). Guard matching so tooltip setup
    -- degrades to an unscoped merchant context instead of hard-erroring.
    local ok, npcIDText = pcall(stringMatch, guid, "^%a+%-%d+%-%d+%-%d+%-%d+%-(%d+)")
    if not ok then
        return nil
    end

    return npcIDText and tonumber(npcIDText) or nil
end

-- Check if an item is a housing decor item.
-- delegates to CatalogStore:IsDecorItem, which is cache-first
-- (ci record, then the static DecorMapping index, then a session-only
-- warm-gated negative cache). This tooltip post-call runs on every item
-- hover in the game; a raw C_HousingCatalog probe here fired uncached every
-- time.
local function IsDecorItem(itemLink)
    if not itemLink then return false end
    if HA.CatalogStore and HA.CatalogStore.IsDecorItem then
        return HA.CatalogStore:IsDecorItem(itemLink)
    end
    return false
end

-------------------------------------------------------------------------------
-- Cost Lookup Functions
-------------------------------------------------------------------------------

-- One display string per payment option (VendorData is always available via TOC load order)
local function FormatCostOptions(cost, status)
    if HA.VendorData then
        return HA.VendorData:FormatCostOptions(cost, status)
    end
    return nil
end

-------------------------------------------------------------------------------
-- Shared Tooltip Enhancement (adds source info lines)
-------------------------------------------------------------------------------

-- "Requires <text>", the text from the one shared requirement wording.
local function SellerLine(text, seller)
    return seller and L["%s: %s"]:format(seller, text) or text
end

local function RequirementLine(req, seller)
    return SellerLine((L["Requires %s"] or "Requires %s"):format(HA.SourceManager:GetRequirementText(req)), seller)
end

-- Add requirement lines to tooltip for an item (optionally vendor-scoped)
-- Yellow=requirements, red=unmet, green=met
-- dedupSet: optional table of source types already rendered (e.g. {achievement=true})
--   requirements whose type is in dedupSet are skipped (already shown as source lines).
--   Reputation requirements are NEVER skipped by dedupSet (always additive info).
-- reputationOnly: if true, only render reputation requirements (merchant compact mode)
-- excludeReputation: if true, skip reputation requirements entirely (dashboard tooltip,
--   where AddReputationProgressToTooltip already covers reputation/renown separately)
-- Returns: set of faction names that had reputation progress rendered (for cross-path dedup),
--   or nil if no reputation progress was rendered.
local function AddRequirementsToTooltip(tooltip, itemID, npcID, dedupSet, reputationOnly, excludeReputation, sources)
    if not HA.SourceManager or not HA.SourceManager.GetRequirements then return nil end

    -- Check if requirements display is enabled
    if HA.Addon and HA.Addon.db and HA.Addon.db.profile.tooltip
            and HA.Addon.db.profile.tooltip.showRequirements == false then
        return nil
    end

    local reqs, sellers
    if sources then
        reqs, sellers = HA.SourceManager:GetDisplayRequirements(itemID, sources)
    else
        reqs = HA.SourceManager:GetRequirements(itemID, npcID)
    end
    if not reqs or #reqs == 0 then return nil end

    local renderedFactions = nil  -- tracks factions with progress lines (for cross-path dedup)

    for index, req in ipairs(reqs) do
        local seller = sellers and sellers[index]
        -- Filter: reputationOnly skips non-reputation; dedupSet skips already-rendered (except reputation).
        -- Dedup checks both broad type keys ("quest") from merchant/sourceText contexts and
        -- specific name keys ("quest:QuestName") from rendered source objects.
        local isDuped = false
        if req.type == "reputation" then
            isDuped = excludeReputation or false
        elseif dedupSet then
            isDuped = dedupSet[req.type]
                or (req.name and dedupSet[req.type .. ":" .. req.name])
        end
        if (not reputationOnly or req.type == "reputation") and not isDuped then
            local text = nil
            local isMet = nil

            if req.type == "reputation" and req.faction and req.standing then
                local displayFaction = req.faction:gsub("%.$", "")  -- strip trailing period from SavedVars
                tooltip:AddLine("  " .. RequirementLine(req, seller), COLOR_YELLOW.r, COLOR_YELLOW.g, COLOR_YELLOW.b)

                -- Progress line: "Your renown: X / Y" or "Your standing: X / Y"
                local progress = HA.SourceManager.GetRequirementProgress
                    and HA.SourceManager:GetRequirementProgress(req)
                if progress then
                    isMet = progress.met
                    if progress.isRenown then
                        text = (L["Your renown: %s / %s"] or "Your renown: %s / %s"):format(progress.currentText, progress.requiredText)
                    else
                        text = (L["Your standing: %s / %s"] or "Your standing: %s / %s"):format(progress.currentText, progress.requiredText)
                    end
                    -- Track rendered faction for cross-path dedup with AddReputationProgressToTooltip
                    renderedFactions = renderedFactions or {}
                    renderedFactions[displayFaction] = true
                end
            elseif req.type == "quest" and req.name then
                text = RequirementLine(req, seller)
            elseif req.type == "achievement" and req.name then
                text = RequirementLine(req, seller)
                -- Richmond case: completing the achievement auto-grants one copy;
                -- price only applies to buying extras. Not gated by isMet — always
                -- show the note once an achievement req is marked granted=true.
                if req.granted then
                    local note = L["Completing this grants one copy; price applies to additional copies"]
                        or "Completing this grants one copy; price applies to additional copies"
                    tooltip:AddLine("  " .. note, COLOR_YELLOW.r, COLOR_YELLOW.g, COLOR_YELLOW.b)
                end
            elseif req.type == "level" and req.level then
                text = RequirementLine(req, seller)
            elseif req.type == "professionRank" and (req.profession or req.skillLineID) and req.rank then
                text = RequirementLine(req, seller)
                isMet = HA.SourceManager:IsRequirementMet(req)
                local requiredSkillLine = HA.SourceManager.ResolveProfessionSkillLineID
                    and HA.SourceManager:ResolveProfessionSkillLineID(req)
                -- Progress line: "Your <profession>: X" (mirrors the reputation
                -- progress-line pattern above). Only rendered when we can
                -- resolve the player's current rank for this profession.
                if GetProfessions and GetProfessionInfo then
                    -- Positional slots (prof1, prof2, archaeology, fishing,
                    -- cooking) with nil gaps, so ipairs would stop early.
                    local profIndices = { GetProfessions() }
                    for i = 1, 5 do
                        local profIndex = profIndices[i]
                        if profIndex then
                            local profName, _, skillLevel, _, _, _, skillLine = GetProfessionInfo(profIndex)
                            if (requiredSkillLine and skillLine == requiredSkillLine)
                                    or (not requiredSkillLine and profName == req.profession) then
                                tooltip:AddLine("  " .. text,
                                    isMet and 0.0 or 0.8, isMet and 0.8 or 0.0, 0.0)
                                tooltip:AddLine("  " .. (L["Your %s: %s"] or "Your %s: %s"):format(profName or req.profession, tostring(skillLevel or 0)),
                                    COLOR_WHITE.r, COLOR_WHITE.g, COLOR_WHITE.b)
                                text = nil  -- lines already rendered above
                                break
                            end
                        end
                    end
                end
            elseif req.type == "promotion" then
                -- Not a met/unmet requirement — promotion items are excluded
                -- from uncollected counts whether live or expired, but
                -- the tooltip still differentiates live vs. expired so the
                -- item stays discoverable while the promo is running.
                local color = HA.SourceManager:IsPromotionExpired(req) and COLOR_GRAY or COLOR_YELLOW
                tooltip:AddLine("  " .. SellerLine(HA.SourceManager:GetRequirementText(req), seller), color.r, color.g, color.b)
            elseif req.type == "unknown" and req.text then
                text = SellerLine(HA.SourceManager:GetRequirementText(req), seller)
            end

            if text then
                if isMet == nil then
                    isMet = HA.SourceManager:IsRequirementMet(req)
                end
                if isMet == true then
                    tooltip:AddLine("  " .. text, 0.0, 0.8, 0.0)  -- Green
                elseif isMet == false then
                    tooltip:AddLine("  " .. text, 0.8, 0.0, 0.0)  -- Red
                else
                    tooltip:AddLine("  " .. text, COLOR_YELLOW.r, COLOR_YELLOW.g, COLOR_YELLOW.b)  -- Yellow (unknown)
                end
            end
        end
    end

    return renderedFactions
end

-- Query Blizzard's item tooltip data for reputation/renown requirements.
-- Uses C_TooltipInfo.GetItemByID() to read structured tooltip lines without
-- needing to scan a rendered tooltip frame (works for any tooltip type).
-- Returns a table of parsed requirement objects suitable for GetRequirementProgress().
local function GetItemReputationRequirements(itemID, existingTooltipData)
    local reqs = {}
    if not itemID then return reqs end

    local tooltipData = existingTooltipData
    if not (tooltipData and tooltipData.lines) then
        if not C_TooltipInfo or not C_TooltipInfo.GetItemByID then return reqs end
        tooltipData = C_TooltipInfo.GetItemByID(itemID)
    end
    if not tooltipData or not tooltipData.lines then return reqs end

    for _, lineData in ipairs(tooltipData.lines) do
        local text = lineData.leftText
        if text then
            -- Renown: "Requires Renown Rank 15 with the Silvermoon Court"
            -- Case-insensitive on "Rank"/"rank" to match both tooltip and catalog text.
            local level, faction = text:match("Requires Renown [Rr]ank (%d+) with the (.+)")
            if not level then
                level, faction = text:match("Requires Renown [Rr]ank (%d+) with (.+)")
            end
            if level and faction then
                faction = faction:gsub("%.$", "")  -- strip trailing period
                reqs[#reqs + 1] = { type = "reputation", faction = faction, standing = "Renown " .. level }
            else
                -- Friendship: "Requires the Socialite rank or above with the Blood Knights of Silvermoon"
                local rank, factionName = text:match("Requires the (.+) rank or above with the (.+)")
                if rank and factionName then
                    reqs[#reqs + 1] = { type = "reputation", faction = factionName, standing = rank }
                end
            end
        end
    end
    return reqs
end

-- Add progress lines for reputation/renown requirements scanned from the tooltip.
-- Shows player's current standing vs required, colored red/green.
-- renderedFactions: optional set of faction names already rendered by AddRequirementsToTooltip
--   (cross-path dedup to prevent duplicate progress lines for the same faction).
local function AddReputationProgressToTooltip(tooltip, itemReqs, renderedFactions)
    if not itemReqs or #itemReqs == 0 then return end
    if not HA.SourceManager or not HA.SourceManager.GetRequirementProgress then return end

    if HA.Addon and HA.Addon.db and HA.Addon.db.profile.tooltip
            and HA.Addon.db.profile.tooltip.showRequirements == false then
        return
    end

    for _, req in ipairs(itemReqs) do
        -- Skip factions already rendered by AddRequirementsToTooltip
        local factionName = req.faction and req.faction:gsub("%.$", "")
        if not (renderedFactions and factionName and renderedFactions[factionName]) then
            local progress = HA.SourceManager:GetRequirementProgress(req)
            if progress then
                local text
                if progress.isRenown then
                    text = (L["Your renown: %s / %s"] or "Your renown: %s / %s"):format(progress.currentText, progress.requiredText)
                else
                    text = (L["Your standing: %s / %s"] or "Your standing: %s / %s"):format(progress.currentText, progress.requiredText)
                end
                if progress.met == true then
                    tooltip:AddLine(text, 0.0, 0.8, 0.0)  -- Green
                elseif progress.met == false then
                    tooltip:AddLine(text, 0.8, 0.0, 0.0)  -- Red
                else
                    tooltip:AddLine(text, COLOR_YELLOW.r, COLOR_YELLOW.g, COLOR_YELLOW.b)
                end
            end
        end
    end
end

-------------------------------------------------------------------------------
-- sourceText Rendering
-------------------------------------------------------------------------------

-- Render Blizzard's raw sourceText with gold labels and white values.
-- sourceText uses |n line separators and |cFF...label...|r color codes around labels.
-- Currency icon hyperlinks (e.g. |Hcurrency:...|h|h) are preserved as-is so WoW renders them.
-- itemID is used to look up achievement/quest/profession completion status via our indexed DB tables.
-- Defined after AddRequirementsToTooltip to avoid forward reference (Lua 5.1).
local function NormalizeSourceTypeFromPrefix(prefixKey)
    if not prefixKey then return nil end
    local sourceType = prefixKey:match("^(%a+):")
    if not sourceType then return nil end

    return HA.SourceManager:NormalizeSourceType(sourceType:lower())
end

local function RenderSourceText(tooltip, sourceText, itemID)
    if not sourceText or sourceText == "" then return end

    -- Strip color codes and hyperlink wrappers.
    -- |H...|h[text]|h → keep just [text]  (tooltip:AddLine can't render |H hyperlinks)
    -- The display capture is non-greedy dot, not [^|]*, because currency links carry
    -- their icon INSIDE the display text (|Hcurrency:ID|h|T...|t|h) and the texture
    -- escape must survive the strip or the raw |H prefix leaks into the tooltip.
    -- |c/|r color codes stripped so we can apply our own gold/white scheme.
    -- |n separators are preserved for the split step below.
    local plain = sourceText
        :gsub("|H[^|]*|h(.-)|h", "%1")      -- |Htype:id|h[display]|h  → display text
        :gsub("|c%x%x%x%x%x%x%x%x", "")      -- strip |cFFRRGGBB
        :gsub("|cn[^:]*:", "")                 -- strip |cnNAMED_COLOR: (WoW 10.x+ named colors)
        :gsub("|r", "")                        -- strip |r

    -- Split all |n lines, then re-group into logical blocks by detecting source-type prefix changes.
    -- Blizzard sometimes separates blocks with |n|n and sometimes runs them together with |n only.
    local allLines = {}
    local pos = 1
    while true do
        local sep = plain:find("|n", pos, true)
        if sep then
            allLines[#allLines + 1] = plain:sub(pos, sep - 1)
            pos = sep + 2
        else
            allLines[#allLines + 1] = plain:sub(pos)
            break
        end
    end

    -- Group lines into blocks: start a new block whenever a source-type prefix is seen
    -- after the very first line, OR when an empty line is encountered (|n|n produces "")
    -- Also track which source types are present so we can suppress duplicate requirements.
    local blocks = {}
    local blockTypes = {}   -- [blockIdx] = "vendor"|"achievement"|"quest"|etc.
    local currentBlock = {}
    local currentType = nil
    for _, line in ipairs(allLines) do
        if line == "" then
            -- Explicit block separator (|n|n)
            if #currentBlock > 0 then
                blocks[#blocks + 1] = currentBlock
                blockTypes[#blocks] = currentType
                currentBlock = {}
                currentType = nil
            end
        else
            local prefix = line:match("^(%a+:%s*)")
            local prefixKey = prefix and prefix:match("^(%a+:)")
            local normalizedType = NormalizeSourceTypeFromPrefix(prefixKey)
            local isSourceType = normalizedType ~= nil
            if isSourceType and #currentBlock > 0 then
                -- New source type encountered mid-block — split here
                blocks[#blocks + 1] = currentBlock
                blockTypes[#blocks] = currentType
                currentBlock = {}
                currentType = nil
            end
            if isSourceType and not currentType then
                -- Record canonical source type for this block.
                currentType = normalizedType
            end
            currentBlock[#currentBlock + 1] = line
        end
    end
    if #currentBlock > 0 then
        blocks[#blocks + 1] = currentBlock
        blockTypes[#blocks] = currentType
    end

    -- Build dedupSet from block types for requirement suppression.
    -- Unlike the old all-or-nothing approach, this only suppresses specific types
    -- (e.g., achievement/quest) while still showing reputation and other requirements.
    local dedupSet = HA.SourceManager and HA.SourceManager.BuildRequirementDedupSet
        and HA.SourceManager:BuildRequirementDedupSet(blockTypes)
        or nil

    -- Resolve a vendor npcID for this item so requirements can be scoped correctly.
    -- Check scanned data first, then static DB index.
    local vendorNpcID = nil
    if itemID then
        if HA.VendorData and HA.VendorData.ScannedByItemID then
            local npcList = HA.VendorData.ScannedByItemID[itemID]
            for _, scannedNpcID in ipairs(npcList or {}) do
                if not HA.VendorData:IsVendorHiddenByNpcID(scannedNpcID) then
                    vendorNpcID = scannedNpcID
                    break
                end
            end
        end
        if not vendorNpcID and HA.VendorData and HA.VendorData.GetVendorsForItem then
            local vendors = HA.VendorData:GetVendorsForItem(itemID)
            if vendors and vendors[1] then vendorNpcID = vendors[1].npcID end
        end
    end

    -- Merge separate vendor blocks with the same vendor name.
    -- Blizzard sometimes separates each zone into its own |n|n-delimited block.
    -- This collapses them into a single block before rendering.
    local mergedBlocks = {}
    local mergedBlockTypes = {}
    for blockIdx, lines in ipairs(blocks) do
        local bType = blockTypes[blockIdx]
        local merged = false
        if bType == "vendor" and #mergedBlocks > 0 then
            local prevIdx = #mergedBlocks
            if mergedBlockTypes[prevIdx] == "vendor" then
                -- Compare vendor names (first line of each block)
                local prevName = mergedBlocks[prevIdx][1] and mergedBlocks[prevIdx][1]:match("^Vendor:%s*(.+)")
                local curName = lines[1] and lines[1]:match("^Vendor:%s*(.+)")
                if prevName and curName and prevName == curName then
                    -- Merge: skip the duplicate "Vendor:" header line, append rest
                    for i = 2, #lines do
                        mergedBlocks[prevIdx][#mergedBlocks[prevIdx] + 1] = lines[i]
                    end
                    merged = true
                end
            end
        end
        if not merged then
            mergedBlocks[#mergedBlocks + 1] = lines
            mergedBlockTypes[#mergedBlocks] = bType
        end
    end
    blocks = mergedBlocks
    blockTypes = mergedBlockTypes

    -- Consolidate duplicate "Zone:" lines within vendor blocks.
    -- Blizzard sometimes lists the same vendor with multiple zones (e.g. Mimzy Miscellanea
    -- in Stormwind, Orgrimmar, Dornogal, Silvermoon). Keep only the first zone and append
    -- a count suffix so the tooltip stays compact.
    for blockIdx, lines in ipairs(blocks) do
        if blockTypes[blockIdx] == "vendor" then
            local zoneLines = {}
            for i, line in ipairs(lines) do
                if line:match("^Zone:%s*") then
                    zoneLines[#zoneLines + 1] = i
                end
            end
            if #zoneLines > 1 then
                -- Extract first zone value for the consolidated line
                local firstLabel, firstValue = lines[zoneLines[1]]:match("^([^:]+:%s*)(.*)")
                local extra = #zoneLines - 1
                lines[zoneLines[1]] = (firstLabel or "Zone: ") .. (firstValue or "Unknown")
                    .. " (+" .. extra .. " more location" .. (extra > 1 and "s" or "") .. ")"
                -- Remove remaining zone lines in reverse order to preserve indices
                for j = #zoneLines, 2, -1 do
                    table.remove(lines, zoneLines[j])
                end
            end
        end
    end

    -- Per-block completion lookup via SourceManager
    local hasCompletionAPI = itemID and HA.SourceManager and HA.SourceManager.GetCompletionStatus

    for blockIdx, lines in ipairs(blocks) do
        -- Blank separator line between multiple source blocks
        if blockIdx > 1 then
            tooltip:AddLine(" ")
        end

        -- Resolve per-block completion color + suffix
        local blockCompletion = nil
        if hasCompletionAPI and blockTypes[blockIdx] then
            blockCompletion = HA.SourceManager:GetCompletionStatus(itemID, blockTypes[blockIdx])
        end

        for i, line in ipairs(lines) do
            -- Skip "Faction:" lines — our structured requirement rendering
            -- (AddRequirementsToTooltip) shows this with progress info instead.
            if not line:match("^Faction:%s*") then
                -- Split "Label: value" into gold label + white/completion-colored value.
                -- The label must be letter-led words only ("Vendor:", "Quest ID:",
                -- "First-Time Collection Bonus:") — a bare cost line like
                -- "1200|T...BLP:0|t" also contains a colon (the texture escape's size
                -- suffix), and splitting there injects color codes inside the escape,
                -- which un-renders the icon and leaks the raw |T path.
                local label, value = line:match("^(%a[%a%s%-']*:%s*)(.*)")
                if label and value and value ~= "" then
                    -- Apply per-block completion color to the first line of each block
                    local valueColor = (i == 1 and blockCompletion and blockCompletion.color) or "|cFFFFFFFF"
                    local valueSuffix = (i == 1 and blockCompletion and blockCompletion.suffix) or ""
                    tooltip:AddLine("  " .. "|cFFFFD700" .. label .. "|r" .. valueColor .. value .. valueSuffix .. "|r", 1, 1, 1)
                elseif label then
                    -- Label-only line
                    tooltip:AddLine("  " .. "|cFFFFD700" .. line .. "|r", COLOR_YELLOW.r, COLOR_YELLOW.g, COLOR_YELLOW.b)
                else
                    -- No colon — plain continuation line (e.g. bare cost value with icon)
                    tooltip:AddLine("  " .. line, COLOR_WHITE.r, COLOR_WHITE.g, COLOR_WHITE.b)
                end
            end
        end
    end

    -- Show requirements after all source blocks using dedupSet.
    -- Achievement/quest types are suppressed if rendered as source blocks,
    -- but reputation and other requirement types always show.
    -- Returns renderedFactions set for cross-path dedup with AddReputationProgressToTooltip.
    return AddRequirementsToTooltip(tooltip, itemID, vendorNpcID, dedupSet)
end

-------------------------------------------------------------------------------
-- Shared source line
-- The one "where to get it" line used by item tooltips, the side panel and
-- the Decor Browser.
-------------------------------------------------------------------------------

local HEARTHSTEEL_ICON = "|A:hearthsteel-icon-32x32:16:16|a"
-- Cropped to the visible art, 408x240 of the 512x256 texture; at 24 high that is 41 wide.
local TALEBOUND_LOGO = "|TInterface\\Glues\\Common\\Glues-WoW-TaleboundLogo:24:41:0:0:512:256:53:461:8:248|t"

local function WhiteName(name)
    return "|cFFFFFFFF" .. name .. "|r"
end

-- The game's name for a map in the player's language; the shipped English name when the game has none.
local function MapName(mapID, fallback)
    local VF = HA.VendorFilter
    return mapID and VF and VF.GetMapName(mapID) or fallback
end

-- A zone, subzone and second zone, in the game's language. Only a position's own map and area are looked up: a
-- drop's mapID can be an area ID, so drops are not placed here.
local function PlaceNames(mapID, zone, subzone, areaID, altMapID, altZone)
    zone, altZone = MapName(mapID, zone), MapName(altMapID, altZone)
    local area = areaID and HA.VendorFilter and HA.VendorFilter.GetAreaName(areaID)
    if area and area ~= zone then subzone = area end
    return zone, subzone, altZone
end

local function Places(data)
    return PlaceNames(data.mapID, data.zone, data.subzone, data.vendor and data.vendor.areaID, data.altMapID, data.altZone)
end

-- "Subzone, Zone"; a vendor with two positions names both zones.
local function JoinPlace(zone, subzone, altZone)
    if altZone and zone and altZone ~= zone then
        return (L["%s / %s"] or "%s / %s"):format(zone, altZone)
    end
    if subzone and zone then
        return (L["%s, %s"] or "%s, %s"):format(subzone, zone)
    end
    return zone or subzone
end

local function PlaceText(data)
    if data.vendor and data.vendor.locations then return HA.VendorPlaceText(data.vendor) end
    return JoinPlace(Places(data))
end

-- A vendor's place as every surface shows it: the text of its source line, both spots for a vendor who stands in
-- two. nil when it has none. Two positions on one map are one zone, so the row's own subzone names its spot.
function HA.VendorPlaceText(vendor, onePlace)
    if not onePlace and vendor.locations and not vendor.isMapLocation then
        local place
        for _, site in ipairs(HA.VendorData:GetLocationRows(vendor)) do
            local zone = MapName(site.mapID, site.zone)
            place = place and JoinPlace(place, nil, zone) or zone
        end
        return place
    end
    local mapID, zone = vendor.mapID, vendor.zone
    if onePlace or vendor.isMapLocation then return JoinPlace(PlaceNames(mapID, zone, vendor.subzone, vendor.areaID)) end
    local altMapID, _, _, altZone = HA.VendorData:GetOtherPosition(vendor)
    -- The copy at the second position names the zones in the same order as the vendor's own row.
    if altMapID and vendor.isAltPosition then
        mapID, zone, altMapID, altZone = altMapID, altZone, mapID, zone
    end
    return JoinPlace(PlaceNames(mapID, zone, vendor.subzone, vendor.areaID, altMapID, altZone))
end

-- A faction's localized name in its colour.
local function FactionText(faction)
    local color = faction == "Alliance" and "|cFF0078FF" or "|cFFFF0000"
    local name = (faction == "Alliance" and L["Alliance"]) or (faction == "Horde" and L["Horde"]) or faction
    return color .. name .. "|r"
end

-- A pin and a map row name the faction at their own stall. Search may use either.
function HA.AddVendorFactionLine(tooltip, vendor, general)
    local VF = HA.VendorFilter
    local faction = VF.GetEffectiveFaction(vendor)
    if not faction then return end
    if general then
        local alt = HA.VendorData:GetOtherPosition(vendor)
        if alt and VF.PositionFaction(vendor, alt, true) ~= faction then return end
    end
    local label = faction == "Alliance" and L["Alliance"] or faction == "Horde" and L["Horde"] or faction
    if VF.IsOppositeFaction(vendor) then
        tooltip:AddLine(L["%s only: can't buy on this character"]:format(label), 0.8, 0.3, 0.3)
    elseif faction == "Alliance" then
        tooltip:AddLine(L["%s only"]:format(label), 0, 0.44, 0.87)
    else
        tooltip:AddLine(L["%s only"]:format(label), 0.77, 0.12, 0.23)
    end
end

-- A vendor whose two positions serve different factions, as { zone, faction } for each position, the vendor's
-- primary row first, so a surface that lists the positions can name each one's faction. nil for any other vendor.
function HA.VendorFactionPlaces(vendor)
    local altMapID, _, _, altZone, altSubzone = HA.VendorData:GetOtherPosition(vendor)
    if not altMapID then return nil end
    local faction = HA.VendorFilter.GetEffectiveFaction(vendor)
    local alt = HA.VendorFilter.PositionFaction(vendor, altMapID, true)
    if not faction or not alt or faction == alt then return nil end
    local own = { zone = MapName(vendor.mapID, vendor.zone), faction = faction }
    local other = { zone = MapName(altMapID, altZone), faction = alt }
    -- Two positions on one map are told apart by their subzones.
    if altMapID == vendor.mapID and vendor.subzone and altSubzone then
        own.zone = (L["%s, %s"] or "%s, %s"):format(vendor.subzone, own.zone)
        other.zone = (L["%s, %s"] or "%s, %s"):format(altSubzone, other.zone)
    end
    if vendor.isAltPosition then return { other, own } end
    return { own, other }
end

-- A vendor source's name: the client's name for its vendor once known, else the shipped one.
local function VendorName(data)
    local v = data.vendor
    return v and HA.VendorData:GetVendorName(v) or data.name or data.vendorName
end

local function Name(decorateName, name)
    return decorateName and decorateName(name) or name
end

-- The red "(Not Active)" after a vendor that is listed but not selling now; the side panel's vendor rows use it too.
local function NotActiveTag()
    return " |cffff4444(" .. (L["Not Active"] or "Not Active") .. ")|r"
end
HA.NotActiveTag = NotActiveTag

-- The not-active mark for a vendor source that is listed but not selling now; "" for any other.
local function NotSellingTag(data)
    local VD = HA.VendorData
    if data.npcID and VD and not VD:IsVendorSellingNow(data.npcID) then return NotActiveTag() end
    return ""
end

-- The not-active mark for an event known to be off; "" while it runs or the calendar has not been read.
local function EventOffTag(event)
    local CD = HA.CalendarDetector
    return CD and CD:IsHolidayActive(event) == false and NotActiveTag() or ""
end

local function ShopSummary(data)
    local method = data.method or "hearthsteel"
    if method == "hearthsteel" and data.cost then
        return data.cost .. " " .. HEARTHSTEEL_ICON
    elseif method == "twitch" then
        return L["Twitch Drop"] or "Twitch Drop"
    elseif method == "charity" then
        return data.name or L["Charity Pack"] or "Charity Pack"
    elseif method == "unlisted" then
        return L["Not currently sold"] or "Not currently sold"
    end
    return data.name or L["Promotion"] or "Promotion"
end

-- A recipe's skill tier with the skill level it needs: "Battle for Azeroth Leatherworking (140)".
function HA.ProfessionTierText(data)
    local tier = data.skillTier or data.profession or L["Unknown"] or "Unknown"
    if data.skillLevel then tier = (L["%s (%s)"] or "%s (%s)"):format(tier, data.skillLevel) end
    return tier
end

-- Whether a source's quest or achievement is done, or its recipe known, as coloured words; nil for any other
-- source, or when the game cannot say.
local COMPLETION_TYPES = { achievement = true, quest = true, profession = true }
function HA.CompletionText(itemID, source)
    local c = COMPLETION_TYPES[source.type] and HA.SourceManager:GetCompletionStatus(itemID, source.type, source.data)
    return c and c.color .. c.text .. "|r"
end

-- source is a SourceManager source, { type = ..., data = ... }. decorateName,
-- optional, takes the main name of the line and returns it coloured.
function HA.FormatSourceLine(source, decorateName)
    if not source then return L["Source unknown"] or "Source unknown" end
    local data = source.data or {}
    local t = source.type or source.sourceType

    if t == "vendor" then
        local name = VendorName(data)
        if not name then return L["A vendor"] or "A vendor" end
        local place = PlaceText(data)
        if place then return (L["Vendor: %s, %s"] or "Vendor: %s, %s"):format(Name(decorateName, name), place) .. NotSellingTag(data) end
        return (L["Vendor: %s"] or "Vendor: %s"):format(Name(decorateName, name)) .. NotSellingTag(data)
    elseif t == "quest" then
        return (L["Quest: %s"] or "Quest: %s"):format(Name(decorateName, data.questName or L["Unknown"] or "Unknown"))
    elseif t == "achievement" then
        return (L["Achievement: %s"] or "Achievement: %s"):format(Name(decorateName, data.achievementName or L["Unknown"] or "Unknown"))
    elseif t == "profession" then
        return (L["Crafted: %s - %s"] or "Crafted: %s - %s"):format(Name(decorateName, HA.ProfessionTierText(data)),
            data.recipeName or data.name or L["Unknown"] or "Unknown")
    elseif t == "drop" then
        local mob = Name(decorateName, data.mobName or data.name or L["Unknown"] or "Unknown")
        if data.zone then return (L["Drops from %s (%s)"] or "Drops from %s (%s)"):format(mob, data.zone) end
        return (L["Drops from %s"] or "Drops from %s"):format(mob)
    elseif t == "event" then
        local event = data.event or data.vendorName or L["Unknown"] or "Unknown"
        local vendor = data.vendorName ~= event and data.vendorName or nil
        local place = PlaceText(data)
        local where = vendor and place and (L["%s, %s"] or "%s, %s"):format(vendor, place) or vendor or place
        local off = EventOffTag(data.event)
        if where then return (L["Event: %s - %s"] or "Event: %s - %s"):format(Name(decorateName, event), where) .. off end
        return (L["Event: %s"] or "Event: %s"):format(Name(decorateName, event)) .. off
    elseif t == "talebound" then
        local line = Name(decorateName, L["Talebound"] or "Talebound")
        local cost = data.cost and HA.VendorData and HA.VendorData:FormatCost(data.cost)
        if cost then line = (L["%s, %s"] or "%s, %s"):format(line, cost) end
        return line
    elseif t == "shop" then
        local summary = Name(decorateName, ShopSummary(data))
        if data.expires then summary = (L["%s (until %s)"] or "%s (until %s)"):format(summary, data.expires) end
        if data.method == "promo" then return (L["Promotion: %s"] or "Promotion: %s"):format(summary) end
        return (L["Shop: %s"] or "Shop: %s"):format(summary)
    end
    local label = t == "treasure" and (L["Treasure"] or "Treasure") or L["Other source"] or "Other source"
    return (L["%s: %s"] or "%s: %s"):format(label,
        Name(decorateName, data.name or data.sourceText or L["Unknown"] or "Unknown"))
end

-------------------------------------------------------------------------------
-- Per-Source-Type Renderers (extracted from AddSourceInfoToTooltip)
-- Each renderer adds the lines for one source type.
-------------------------------------------------------------------------------

local function RenderVendorSourceLines(tooltip, source, _itemID, _completion, detailed)
    if not detailed then
        tooltip:AddLine(HA.FormatSourceLine(source, WhiteName), COLOR_YELLOW.r, COLOR_YELLOW.g, COLOR_YELLOW.b)
        return
    end

    local vendorName = VendorName(source.data) or L["Unknown Vendor"] or "Unknown Vendor"
    local zone, subzone, altZone = Places(source.data)
    local zoneName = zone or L["Unknown Location"] or "Unknown Location"
    local locationText = subzone
        and (subzone .. " (" .. zoneName .. ")")
        or zoneName
    -- Two positions that serve different factions name each one's faction after its place.
    local v = source.data.vendor or source.data
    local faction = HA.VendorFilter.GetEffectiveFaction(v)
    local alt = altZone and HA.VendorFilter.PositionFaction(v, source.data.altMapID, true)
    local split = altZone and faction ~= alt
    if split and faction then
        locationText = (L["%s (%s)"] or "%s (%s)"):format(locationText, FactionText(faction))
    end

    tooltip:AddLine(LabelLine(L["Source:"] or "Source:", WhiteName(vendorName)) .. NotSellingTag(source.data),
        COLOR_YELLOW.r, COLOR_YELLOW.g, COLOR_YELLOW.b)
    tooltip:AddLine("  " .. LabelLine(L["Location:"] or "Location:", WhiteName(locationText)), COLOR_WHITE.r, COLOR_WHITE.g, COLOR_WHITE.b)

    if altZone then
        local altLocationText = source.data.altSubzone
            and (source.data.altSubzone .. " (" .. altZone .. ")")
            or altZone
        if split and alt then
            altLocationText = (L["%s (%s)"] or "%s (%s)"):format(altLocationText, FactionText(alt))
        end
        tooltip:AddLine("  " .. LabelLine(L["Location:"] or "Location:", WhiteName(altLocationText)), COLOR_WHITE.r, COLOR_WHITE.g, COLOR_WHITE.b)
    end

    local note = source.data.vendor and source.data.vendor.notes
    if note and note ~= "" then
        tooltip:AddLine("  " .. note, 1, 0.82, 0, true)
    end

    if not split and faction then
        tooltip:AddLine("  " .. LabelLine(L["Faction:"] or "Faction:", FactionText(faction)), COLOR_YELLOW.r, COLOR_YELLOW.g, COLOR_YELLOW.b)
    end

    if source.data.cost then
        local costTexts = FormatCostOptions(source.data.cost, source.data.costStatus)
        if costTexts then
            for _, costStr in ipairs(costTexts) do
                -- "Vendor Price", not "Cost": Blizzard's native item tooltip can carry a
                -- "Sell Price" (sell-back) line on the same tooltip; an unqualified "Cost"
                -- label reads as contradicting it.
                tooltip:AddLine("  " .. LabelLine(L["Vendor Price:"] or "Vendor Price:", WhiteName(costStr)), COLOR_YELLOW.r, COLOR_YELLOW.g, COLOR_YELLOW.b)
            end
        end
    end
end

local function RenderQuestSourceLines(tooltip, source, _itemID, completion, detailed)
    local questName = source.data.questName or L["Unknown Quest"] or "Unknown Quest"
    local questColor = completion and completion.color or "|cFFFFFFFF"
    local statusSuffix = completion and (completion.color .. completion.suffix .. "|r") or ""

    if not detailed then
        local line = HA.FormatSourceLine(source, function(name) return questColor .. name .. "|r" end)
        tooltip:AddLine(line .. statusSuffix, COLOR_YELLOW.r, COLOR_YELLOW.g, COLOR_YELLOW.b)
        return
    end

    tooltip:AddLine(LabelLine(L["Source:"] or "Source:", L["Quest"] or "Quest"), COLOR_YELLOW.r, COLOR_YELLOW.g, COLOR_YELLOW.b)
    tooltip:AddLine("  " .. questColor .. questName .. "|r" .. statusSuffix, 1, 1, 1)
end

local function RenderAchievementSourceLines(tooltip, source, _itemID, completion, detailed)
    local achievementName = source.data.achievementName or L["Unknown Achievement"] or "Unknown Achievement"
    local nameColor = completion and completion.color or "|cFFFFFFFF"
    local statusSuffix = completion and (completion.color .. completion.suffix .. "|r") or ""

    if not detailed then
        local line = HA.FormatSourceLine(source, function(name) return nameColor .. name .. "|r" end)
        tooltip:AddLine(line .. statusSuffix, COLOR_YELLOW.r, COLOR_YELLOW.g, COLOR_YELLOW.b)
        return
    end

    tooltip:AddLine(LabelLine(L["Source:"] or "Source:", L["Achievement"] or "Achievement"), COLOR_YELLOW.r, COLOR_YELLOW.g, COLOR_YELLOW.b)
    tooltip:AddLine("  " .. nameColor .. achievementName .. "|r" .. statusSuffix, 1, 1, 1)
end

local function RenderProfessionSourceLines(tooltip, source, _itemID, completion, detailed)
    if not detailed then
        tooltip:AddLine(HA.FormatSourceLine(source, WhiteName), COLOR_YELLOW.r, COLOR_YELLOW.g, COLOR_YELLOW.b)
        return
    end

    local professionDisplay = HA.ProfessionTierText(source.data)

    local recipeName = source.data.recipeName or L["Unknown Recipe"] or "Unknown Recipe"
    local recipeColor = completion and completion.color or "|cFF808080"
    local recipeSuffix = completion and (completion.color .. completion.suffix .. "|r") or "|cFF808080 (" .. (L["Unknown"] or "Unknown") .. ")|r"

    tooltip:AddLine(LabelLine(L["Source:"] or "Source:", WhiteName(professionDisplay)), COLOR_YELLOW.r, COLOR_YELLOW.g, COLOR_YELLOW.b)
    tooltip:AddLine("  " .. LabelLine(L["Recipe:"] or "Recipe:", recipeColor .. recipeName .. "|r" .. recipeSuffix), 1, 1, 1)
end

local function RenderEventSourceLines(tooltip, source, _itemID, _completion, detailed)
    local eventName = source.data.event or L["Unknown Event"] or "Unknown Event"

    local activeText = ""
    if HA.CalendarDetector and HA.CalendarDetector:IsHolidayActive(eventName) == true then
        activeText = " |cff00ff00(" .. (L["Active Now"] or "Active Now") .. ")|r"
    end

    -- The shared source line already carries the not-active mark.
    if not detailed then
        tooltip:AddLine(HA.FormatSourceLine(source, WhiteName) .. activeText, COLOR_YELLOW.r, COLOR_YELLOW.g, COLOR_YELLOW.b)
        return
    end

    local vendorName = source.data.vendorName or L["Holiday Vendor"] or "Holiday Vendor"
    local currency = source.data.currency

    tooltip:AddLine(LabelLine(L["Source:"] or "Source:", WhiteName(eventName)) .. activeText .. EventOffTag(eventName), COLOR_YELLOW.r, COLOR_YELLOW.g, COLOR_YELLOW.b)
    -- A name that sells nothing goes without the Vendor label.
    local who = WhiteName(vendorName)
    if not source.data.notVendor then who = LabelLine(L["Vendor:"] or "Vendor:", who) end
    tooltip:AddLine("  " .. who, COLOR_YELLOW.r, COLOR_YELLOW.g, COLOR_YELLOW.b)
    if source.data.zone then
        tooltip:AddLine("  " .. LabelLine(L["Zone:"] or "Zone:", WhiteName((Places(source.data)))), COLOR_YELLOW.r, COLOR_YELLOW.g, COLOR_YELLOW.b)
    end
    if currency then
        tooltip:AddLine("  " .. LabelLine(L["Currency:"] or "Currency:", WhiteName(currency)), COLOR_YELLOW.r, COLOR_YELLOW.g, COLOR_YELLOW.b)
    end
end

-- Keep acquisition instructions without editorial qualifications.
function HA.DropNote(drop)
    return drop.notes and (drop.notes:gsub(" Other world loot routes are unconfirmed%.$", ""))
end

local function RenderDropSourceLines(tooltip, source, _itemID, _completion, detailed)
    if not detailed then
        tooltip:AddLine(HA.FormatSourceLine(source, WhiteName), COLOR_YELLOW.r, COLOR_YELLOW.g, COLOR_YELLOW.b)
        return
    end

    local mobName = source.data.mobName or L["Unknown"] or "Unknown"
    local zone = source.data.zone or L["Unknown Location"] or "Unknown Location"
    tooltip:AddLine(LabelLine(L["Source:"] or "Source:", L["Drop"] or "Drop"), COLOR_YELLOW.r, COLOR_YELLOW.g, COLOR_YELLOW.b)
    tooltip:AddLine("  |cFFFFFFFF" .. mobName .. "|r", COLOR_YELLOW.r, COLOR_YELLOW.g, COLOR_YELLOW.b)
    tooltip:AddLine("  " .. LabelLine(L["Zone:"] or "Zone:", WhiteName(zone)), COLOR_YELLOW.r, COLOR_YELLOW.g, COLOR_YELLOW.b)
    local note = HA.DropNote(source.data)
    if note then
        tooltip:AddLine("  |cFFFFFFFF" .. note .. "|r", COLOR_YELLOW.r, COLOR_YELLOW.g, COLOR_YELLOW.b)
    end
end

local function RenderTaleboundSourceLines(tooltip, source)
    tooltip:AddLine(TALEBOUND_LOGO .. " " .. HA.FormatSourceLine(source, WhiteName), COLOR_YELLOW.r, COLOR_YELLOW.g, COLOR_YELLOW.b)
end

local function RenderShopSourceLines(tooltip, source, _itemID, _completion, detailed)
    local data = source.data
    local method = data.method or "hearthsteel"

    if not detailed then
        tooltip:AddLine(HA.FormatSourceLine(source, WhiteName), COLOR_YELLOW.r, COLOR_YELLOW.g, COLOR_YELLOW.b)
    else
        local isPromo = method == "promo"
        local sourceName = isPromo and (L["Promotion"] or "Promotion") or L["In-Game Shop"] or "In-Game Shop"
        tooltip:AddLine(LabelLine(L["Source:"] or "Source:", WhiteName(sourceName)),
            COLOR_YELLOW.r, COLOR_YELLOW.g, COLOR_YELLOW.b)
        if not isPromo and method ~= "unlisted" then
            tooltip:AddLine("  " .. LabelLine(L["Zone:"] or "Zone:", WhiteName(L["N/A"] or "N/A")), COLOR_YELLOW.r, COLOR_YELLOW.g, COLOR_YELLOW.b)
        end
        if method == "hearthsteel" and data.cost then
            tooltip:AddLine("  " .. LabelLine(L["Shop Price:"] or "Shop Price:", WhiteName(data.cost .. " " .. HEARTHSTEEL_ICON)), COLOR_YELLOW.r, COLOR_YELLOW.g, COLOR_YELLOW.b)
        end
        if method == "unlisted" then
            tooltip:AddLine("  " .. WhiteName(L["Not currently sold"] or "Not currently sold"), COLOR_YELLOW.r, COLOR_YELLOW.g, COLOR_YELLOW.b)
        elseif isPromo and data.name then
            tooltip:AddLine("  " .. (L["Promotion: %s"] or "Promotion: %s"):format(WhiteName(data.name)), COLOR_YELLOW.r, COLOR_YELLOW.g, COLOR_YELLOW.b)
        elseif data.name and not (method == "hearthsteel" and data.name == "In-Game Shop") then
            tooltip:AddLine("  " .. LabelLine(L["Pack:"] or "Pack:", WhiteName(data.name)), COLOR_YELLOW.r, COLOR_YELLOW.g, COLOR_YELLOW.b)
        end
        if data.expires then
            tooltip:AddLine("  " .. LabelLine(L["Available until:"] or "Available until:", WhiteName(data.expires)), COLOR_YELLOW.r, COLOR_YELLOW.g, COLOR_YELLOW.b)
        end
    end
    if data.notes then
        tooltip:AddLine(data.notes, 1, 0.82, 0, true)
    end
end

-- Dispatch table for per-source-type rendering
local SOURCE_RENDERERS = {
    vendor = RenderVendorSourceLines,
    quest = RenderQuestSourceLines,
    achievement = RenderAchievementSourceLines,
    profession = RenderProfessionSourceLines,
    event = RenderEventSourceLines,
    shop = RenderShopSourceLines,
    talebound = RenderTaleboundSourceLines,
    drop = RenderDropSourceLines,
}

-------------------------------------------------------------------------------
-- Context Detection
-------------------------------------------------------------------------------

-- Detect tooltip context from the tooltip's owner frame.
-- Returns "panel", "merchant", or "standard".
local function DetectContext(tooltip)
    if tooltip and tooltip.isHomesteadPanelTooltip then
        return "panel"
    end

    local owner = tooltip and tooltip.GetOwner and tooltip:GetOwner()
    if not owner then return "standard" end

    -- Panel: MapSidePanel stamps this flag on item icon frames
    if owner.isHomesteadPanelIcon then return "panel" end

    -- Merchant: only if a merchant is open on its Merchant tab AND the owner is a
    -- merchant item button (Blizzard's, or a slot Krowi's Extended Vendor UI drew).
    -- Prevents misclassifying bag/AH/chat tooltips while the vendor window is
    -- open, and Buyback tooltips, which reuse the same buttons.
    if merchantFrameOpen and MerchantFrame and MerchantFrame.selectedTab == 1 then
        local ownerName = owner.GetName and owner:GetName()
        if ownerName and ownerName:match("^MerchantItem%d+ItemButton$") then
            return "merchant"
        end
        if HA.Overlay and HA.Overlay.IsKrowiMerchantSlot and HA.Overlay.IsKrowiMerchantSlot(owner) then
            return "merchant"
        end
    end

    return "standard"
end

-- Add source information lines to a tooltip (shared between item and catalog tooltips)
-- Uses SourceManager:GetAllSources for comprehensive multi-source display.
-- context: "standard", "merchant", or "panel" (default "standard")
-- detailed: true for full sub-lines + requirements, false for compact one-liners (default true)
-- Intentional UX: tooltips are informational and always show full source context,
-- independent of any map side-panel source filter setting.
local function AddSourceInfoToTooltip(tooltip, itemID, context, detailed, presentation, selected)
    if not itemID then return false end
    if not HA.SourceManager or (not presentation and not HA.SourceManager.GetAllSources) then return false end

    -- Defaults (backward-compatible for catalog handler which passes no context/detailed)
    context = context or "standard"
    if detailed == nil then detailed = true end

    -- Merchant compact: no sources rendered (caller handles reputation-only requirements)
    if context == "merchant" and not detailed then
        return false
    end

    local sources = presentation and presentation.allSources or HA.SourceManager:GetAllSources(itemID)
    if not sources or #sources == 0 then return false end

    -- Merchant tooltips show the open merchant's supplemental sources only.
    local BC = HA.BadgeCalculation
    local seller = context ~= "merchant" and #sources > 1 and BC and BC:RecommendedSeller(itemID, sources, selected)
    local sourcesToRender
    local db = HA.Addon and HA.Addon.db and HA.Addon.db.profile.tooltip
    if db and db.showAllSources == false then
        local best = seller or presentation and presentation.bestSource
            or (HA.SourceManager.GetBestAvailableSource
                and HA.SourceManager:GetBestAvailableSource(itemID))
        sourcesToRender = best and {best} or {sources[1]}
    else
        sourcesToRender = seller and BC.SellerFirst(sources, seller) or sources
    end

    -- Merchant detailed: skip vendor/achievement/quest sources — Blizzard's merchant
    -- tooltip already shows the vendor, cost, and achievement/quest requirements.
    -- Only show supplemental sources (profession, event, drop) that add new info.
    if context == "merchant" and detailed then
        local filtered = {}
        for _, source in ipairs(sourcesToRender) do
            if source.type ~= "vendor" and source.type ~= "achievement" and source.type ~= "quest" then
                filtered[#filtered + 1] = source
            end
        end
        sourcesToRender = filtered
    end

    -- Each vendor is listed once, and two vendors who share a name are both
    -- listed. A parsed source text vendor has no NPC ID, so it is folded into
    -- any vendor of its name already listed: source text can name one NPC in
    -- several zones.
    if #sourcesToRender > 1 then
        local seenVendors = {}
        local consolidated = {}
        for _, source in ipairs(sourcesToRender) do
            local data = source.data
            if source.type == "vendor" and data and data.name then
                local key = data.npcID or data.name
                if not seenVendors[key] then
                    seenVendors[key], seenVendors[data.name], seenVendors[VendorName(data)] = true, true, true
                    consolidated[#consolidated + 1] = source
                end
            else
                consolidated[#consolidated + 1] = source
            end
        end
        sourcesToRender = consolidated
    end

    -- Render each source via dispatch table, tracking which types/sources were rendered
    local renderedAny = false
    local renderedTypes = {}
    local renderedSources = {}
    for _, source in ipairs(sourcesToRender) do
        local renderer = SOURCE_RENDERERS[source.type]
        if renderer then
            local completion = HA.SourceManager.GetCompletionStatus
                and HA.SourceManager:GetCompletionStatus(itemID, source.type, source.data)
                or nil
            renderer(tooltip, source, itemID, completion, detailed)
            renderedAny = true
            renderedTypes[#renderedTypes + 1] = source.type
            renderedSources[#renderedSources + 1] = source
        end
    end

    if not renderedAny then return false end

    -- Requirements gating by context x mode:
    -- Standard compact: no requirements (keep tooltip clean)
    -- Detailed (any context) or panel: show requirements with dedupSet
    if detailed then
        local dedupSet = HA.SourceManager.BuildRequirementDedupSet
            and HA.SourceManager:BuildRequirementDedupSet(renderedTypes, renderedSources)
            or nil

        -- In merchant context, Blizzard already shows achievement/quest/unknown
        -- requirements on the merchant tooltip — suppress ours to avoid duplication.
        if context == "merchant" then
            dedupSet = dedupSet or {}
            dedupSet["achievement"] = true
            dedupSet["quest"] = true
            dedupSet["unknown"] = true
        end

        local reqNpcID = context == "merchant" and cachedMerchantNpcID or nil
        local reqRenderedFactions = AddRequirementsToTooltip(tooltip, itemID, reqNpcID, dedupSet, nil, nil,
            context ~= "merchant" and renderedSources or nil)
        return true, reqRenderedFactions
    end

    return true
end

-------------------------------------------------------------------------------
-- Standard Item Tooltip Enhancement (bags, merchants, etc.)
-------------------------------------------------------------------------------

-- Wraps a tooltip so the blank-separator + "[Homestead]" header is inserted
-- lazily, right before the first real content line, instead of unconditionally
-- up front. Every content path below (status, source, requirements,
-- reputation progress, shift hint) only ever calls :AddLine, so intercepting
-- that one method is enough to gate content added directly by the caller or
-- deep inside a delegated helper (AddSourceInfoToTooltip's renderer dispatch,
-- AddRequirementsToTooltip, AddReputationProgressToTooltip) alike, without
-- changing any of those helpers. A tooltip that ends up with nothing gated
-- behind it never shows the header at all.
local function CreateHeaderGate(tooltip)
    local headerShown = false
    local gate = {}
    -- AddLine is a direct field (one closure per gate, not per call) since
    -- every content path funneled through this gate hits it repeatedly.
    function gate.AddLine(_, ...)
        if not headerShown then
            headerShown = true
            tooltip:AddLine(" ")
            tooltip:AddLine("|cFFFFD700[Homestead]|r")
        end
        return tooltip:AddLine(...)
    end
    return gate
end

-- The first-time collection bonus, worded as Blizzard's catalog tooltip words it.
-- Only an item the character does not own carries one, and none shows before the first catalog read.
local function AddFirstAcquisitionLine(tooltip, itemID)
    local scanner = HA.CatalogScanner
    if not (HA.CatalogStore and scanner and scanner:GetReadState() == "ready") then return end
    local state, info = HA.CatalogStore:ReadOwnershipEntry(itemID)
    local bonus = info and info.firstAcquisitionBonus or 0
    if state ~= "notOwned" or bonus <= 0 then return end
    if GameTooltip_AddNormalLine and HOUSING_DECOR_FIRST_ACQUISITION_FORMAT then
        GameTooltip_AddNormalLine(tooltip, HOUSING_DECOR_FIRST_ACQUISITION_FORMAT:format(bonus))
    else
        tooltip:AddLine(L["First-Time Collection Bonus Available"] or "First-Time Collection Bonus Available",
            NORMAL_FONT_COLOR.r, NORMAL_FONT_COLOR.g, NORMAL_FONT_COLOR.b)
    end
end

-- gate: optional header gate from the caller, shared with the reagent line
-- so both render under one [Homestead] header.
local function AddDecorInfoToTooltip(tooltip, itemLink, gate, tooltipData)
    if not itemLink then return end

    -- Check if tooltip additions are enabled
    local db = HA.Addon and HA.Addon.db and HA.Addon.db.profile.tooltip
    if db and not db.enabled then return end

    -- Check if this is a decor item
    if not IsDecorItem(itemLink) then
        return
    end

    local itemID = GetItemIDFromLink(itemLink)
    if not itemID then return end

    -- Detect context and detail level
    local context = DetectContext(tooltip)
    local detailed = (context == "panel") or IsShiftKeyDown()

    -- Track owner for Shift-to-refresh
    lastTooltipFrame = tooltip
    lastTooltipOwner = tooltip:GetOwner()

    -- Debug logging (dev mode only, throttled to avoid spam on repeated tooltip updates)
    if DebugEnabled() then
        local debugKey = itemID .. context .. tostring(detailed)
        if debugKey ~= lastDebugKey then
            lastDebugKey = debugKey
            HA.Addon:Debug(string.format("Tooltip: item=%d context=%s detailed=%s",
                itemID, context, tostring(detailed)))
        end
    end

    -- Gate the [Homestead] separator+header behind the first content line
    -- below so a fully-suppressed tooltip (source off, no reputation lines,
    -- etc.) never leaves a dangling header with nothing under it.
    local gatedTooltip = gate or CreateHeaderGate(tooltip)

    -- Resolve vendor NPC scope for availability classification
    local vendorNpcID = nil
    if context == "merchant" then
        vendorNpcID = cachedMerchantNpcID
    elseif context == "panel" and lastTooltipOwner and lastTooltipOwner.npcID then
        vendorNpcID = lastTooltipOwner.npcID
    end

    local presentation = nil
    if HA.SourceManager and HA.SourceManager.GetItemPresentation then
        presentation = HA.SourceManager:GetItemPresentation(itemID, {
            context = context,
            npcID = vendorNpcID,
            readOnlyOwnership = true,
        })
    end

    local isOwned = presentation and presentation.isOwned
    local availabilityState = detailed and presentation and presentation.availabilityState or nil

    -- No status at all when the game reports no ownership for the item.
    local unreported = presentation and presentation.ownershipState == "unknown"
    if (not db or db.showOwned ~= false) and not unreported then
        local statusLabel = L["Status:"] or "Status:"
        if availabilityState == "owned" or isOwned == true then
            gatedTooltip:AddLine(LabelLine(statusLabel, L["Collected"] or "Collected"), COLOR_GREEN.r, COLOR_GREEN.g, COLOR_GREEN.b)
        elseif vendorNpcID and availabilityState == "purchasable" then
            gatedTooltip:AddLine(LabelLine(statusLabel, L["Available"] or "Available"), COLOR_YELLOW.r, COLOR_YELLOW.g, COLOR_YELLOW.b)
        elseif vendorNpcID and availabilityState == "locked"
                or availabilityState == "blocked" and presentation and presentation.requirementLocked then
            gatedTooltip:AddLine(LabelLine(statusLabel, L["Locked"] or "Locked"), COLOR_RED.r, COLOR_RED.g, COLOR_RED.b)
        elseif availabilityState == "otherFaction" then
            gatedTooltip:AddLine(LabelLine(statusLabel, L["Opposite faction only"] or "Opposite faction only"), COLOR_RED.r, COLOR_RED.g, COLOR_RED.b)
        elseif availabilityState == "available" then
            gatedTooltip:AddLine(LabelLine(statusLabel, L["Available"] or "Available"), COLOR_YELLOW.r, COLOR_YELLOW.g, COLOR_YELLOW.b)
        elseif availabilityState == "blocked" then
            gatedTooltip:AddLine(LabelLine(statusLabel, L["Locked"] or "Locked"), COLOR_RED.r, COLOR_RED.g, COLOR_RED.b)
        elseif isOwned == false then
            gatedTooltip:AddLine(LabelLine(statusLabel, L["Not Collected"] or "Not Collected"), COLOR_RED.r, COLOR_RED.g, COLOR_RED.b)
        else
            gatedTooltip:AddLine(LabelLine(statusLabel, L["Unknown"] or "Unknown"), COLOR_GRAY.r, COLOR_GRAY.g, COLOR_GRAY.b)
        end
    end

    -- Panel format only, so a bag or merchant tooltip keeps its lines. Outside the showOwned gate on purpose:
    -- the bonus always shows when there is one, whatever the showOwned option says.
    if context == "panel" then
        AddFirstAcquisitionLine(gatedTooltip, itemID)
    end

    -- Panel-only note for a vendor this character can't use at any of its positions
    if context == "panel" and vendorNpcID then
        local scopedVendor = HA.VendorData and HA.VendorData.GetVendor
            and HA.VendorData:GetVendor(vendorNpcID)
        if scopedVendor and HA.VendorFilter and HA.VendorFilter.CanUseVendor
                and not HA.VendorFilter.CanUseVendor(scopedVendor) then
            local note = L["Vendor access: Opposite-faction vendor on this character"]
                or "Vendor access: Opposite-faction vendor on this character"
            gatedTooltip:AddLine(note, 1.0, 0.5, 0.5)
        end
    end


    -- Query item's reputation/renown requirements from Blizzard's tooltip data
    -- only when requirement display is enabled; reuse caller-provided tooltipData
    -- to avoid redundant C_TooltipInfo.GetItemByID() calls.
    local itemReqs = nil
    if not db or db.showRequirements ~= false then
        itemReqs = GetItemReputationRequirements(itemID, tooltipData)
    end

    -- Add source info (if enabled - default true)
    -- renderedFactions tracks which factions already have progress lines from
    -- AddRequirementsToTooltip, so AddReputationProgressToTooltip can skip them.
    local renderedFactions = nil
    if not db or db.showSource ~= false then
        if context == "merchant" then
            if not detailed then
                -- Merchant compact: only show reputation requirements (our value-add).
                -- Blizzard already shows cost, vendor name, basic requirements.
                renderedFactions = AddRequirementsToTooltip(gatedTooltip, itemID, cachedMerchantNpcID, nil, true)
            else
                -- Merchant detailed: show supplemental sources + all requirements.
                -- No "Source: Unknown" fallback — the vendor IS the source.
                local hasSupplemental
                hasSupplemental, renderedFactions = AddSourceInfoToTooltip(
                    gatedTooltip, itemID, context, detailed, presentation)
                -- If no supplemental sources rendered, AddSourceInfoToTooltip skipped
                -- requirements internally — show them here with merchant npcID scope.
                -- Suppress achievement/quest/unknown requirements (Blizzard shows these).
                if not hasSupplemental then
                    local merchantDedupSet = { achievement = true, quest = true, unknown = true }
                    renderedFactions = AddRequirementsToTooltip(gatedTooltip, itemID, cachedMerchantNpcID, merchantDedupSet)
                end
            end
        else
            local hasSource
            hasSource, renderedFactions = AddSourceInfoToTooltip(
                gatedTooltip, itemID, context, detailed, presentation, vendorNpcID)
            if not hasSource then
                gatedTooltip:AddLine(LabelLine(L["Source:"] or "Source:", L["Unknown"] or "Unknown"), COLOR_GRAY.r, COLOR_GRAY.g, COLOR_GRAY.b)
            end
        end
    end

    -- Add reputation/renown progress from Blizzard's native requirement lines
    AddReputationProgressToTooltip(gatedTooltip, itemReqs, renderedFactions)

    -- Show Shift hint in compact mode when detailed would reveal more content
    if not detailed and context ~= "panel" then
        local showHint = false
        if context == "standard" then
            -- Standard: detailed always adds sub-lines to sources + requirements
            showHint = true
        elseif context == "merchant" and HA.SourceManager then
            -- Merchant: only show hint if detailed would add supplemental sources
            -- or non-reputation/non-achievement/non-quest requirements
            if HA.SourceManager.GetAllSources then
                local allSources = HA.SourceManager:GetAllSources(itemID)
                for _, s in ipairs(allSources) do
                    if s.type ~= "vendor" and s.type ~= "achievement" and s.type ~= "quest" then
                        showHint = true
                        break
                    end
                end
            end
            if not showHint and HA.SourceManager.GetRequirements then
                local reqs = HA.SourceManager:GetRequirements(itemID, cachedMerchantNpcID)
                if reqs then
                    for _, req in ipairs(reqs) do
                        if req.type ~= "reputation" then
                            showHint = true
                            break
                        end
                    end
                end
            end
        end
        if showHint then
            gatedTooltip:AddLine(L["Hold Shift for details"] or "Hold Shift for details", COLOR_GRAY.r, COLOR_GRAY.g, COLOR_GRAY.b)
        end
    end
end

-------------------------------------------------------------------------------
-- Housing Catalog Tooltip Enhancement
-------------------------------------------------------------------------------

-- Handle Housing Catalog tooltips via EventRegistry
-- The catalog fires "HousingCatalogEntry.TooltipCreated" with (entryFrame, tooltip)
-- Note: EventRegistry callbacks receive (ownerID, ...) where ... are the TriggerEvent args
local function OnHousingCatalogTooltipCreated(ownerID, entryFrame, tooltip)
    -- Debug logging (verbose, dev only)
    if DebugEnabled() then
        HA.Addon:Debug("Catalog tooltip callback fired")
    end

    if not entryFrame or not tooltip then
        if DebugEnabled() then
            HA.Addon:Debug("Catalog tooltip: missing entryFrame or tooltip")
        end
        return
    end

    -- Check if tooltip additions are enabled
    local db = HA.Addon and HA.Addon.db and HA.Addon.db.profile.tooltip
    if db and not db.enabled then return end

    -- Get entry info from the catalog entry frame
    local entryInfo = entryFrame.entryInfo
    if not entryInfo then
        if DebugEnabled() then
            HA.Addon:Debug("Catalog tooltip: no entryInfo on frame")
        end
        return
    end

    local itemID = entryInfo.itemID

    if type(itemID) ~= "number" then
        if DebugEnabled() then
            HA.Addon:Debug("Catalog tooltip: no itemID found in entryInfo")
        end

        -- Room entries (and any other non-Decor entry type) share this same
        -- TooltipCreated event and never carry an itemID by design. recordID is
        -- namespaced per entry type (decorID for Decor, roomID for Room —
        -- GetCatalogEntryInfoByRecordID takes entryType alongside recordID), so
        -- this gate MUST run before the decorID-keyed CatalogStore fallback below:
        -- an unlucky roomID could otherwise collide with an unrelated DecorMapping
        -- key and render that item's full source/requirements block on a room
        -- tooltip. Return silently, exactly as before this feature existed.
        if entryInfo.entryType ~= Enum.HousingCatalogEntryType.Decor then
            return
        end

        -- Fall back to CatalogStore's decorID->itemID index. entryInfo.recordID IS
        -- the decorID on a Decor entry's HousingCatalogEntryInfo (Blizzard's own
        -- mixin and Homestead's VendorScanner.lua both read it that way); this
        -- catches entries whose itemID came back empty above but whose
        -- decorID has a known DecorMapping entry. Only reached for Decor entries —
        -- the gate above already excluded Room, so recordID here is always a decorID.
        if entryInfo.recordID and HA.CatalogStore and HA.CatalogStore.GetItemIDFromDecorID then
            itemID = HA.CatalogStore:GetItemIDFromDecorID(entryInfo.recordID)
        end

        if type(itemID) ~= "number" then
            -- No itemID means no source/requirements to query, so the anomaly line
            -- is the only Homestead detail this entry could ever show — gated by the
            -- same showSource toggle as the normal source block below, so disabling
            -- source display also suppresses this block.
            if not db or db.showSource ~= false then
                tooltip:AddLine(" ")
                tooltip:AddLine("|cFFFFD700[Homestead]|r")
                tooltip:AddLine(L["Not yet mapped by Homestead"] or "Not yet mapped by Homestead", COLOR_GRAY.r, COLOR_GRAY.g, COLOR_GRAY.b)
                tooltip:Show()
            end
            return
        end
    end

    if DebugEnabled() then
        HA.Addon:Debug("Catalog tooltip: processing itemID", itemID)
    end

    -- Gate the [Homestead] separator+header behind the first content line
    -- below so a fully-suppressed tooltip (source off, no reputation lines,
    -- etc.) never leaves a dangling header with nothing under it.
    local gatedTooltip = CreateHeaderGate(tooltip)

    -- Query item's reputation/renown requirements from Blizzard's tooltip data
    -- only when requirement display is enabled.
    local itemReqs = nil
    if not db or db.showRequirements ~= false then
        itemReqs = GetItemReputationRequirements(itemID)
    end

    -- Add source info (ownership is already shown by the catalog UI)
    -- Only show if enabled (default true)
    -- renderedFactions tracks which factions already have progress lines (cross-path dedup).
    local renderedFactions = nil
    if not db or db.showSource ~= false then
        -- Priority 1: our structured source DB (validated Homestead data renders
        -- first). Blizzard sourceText carried
        -- stale attributions that our verified tables correct, and while it took
        -- priority those corrections never reached this surface.
        local hasSource, renderedFactionsFromSources = AddSourceInfoToTooltip(gatedTooltip, itemID)
        renderedFactions = renderedFactionsFromSources
        if hasSource and DebugEnabled() then
            HA.Addon:Debug("Catalog tooltip: using Homestead source tables")
        end

        -- Priority 2: Blizzard sourceText, only for items our DB knows nothing about
        -- (still richer than nothing: cost icons, vendor/zone/category fields).
        if not hasSource and entryInfo.sourceText and entryInfo.sourceText ~= "" then
            renderedFactions = RenderSourceText(gatedTooltip, entryInfo.sourceText, itemID)
            hasSource = true
            if DebugEnabled() then
                HA.Addon:Debug("Catalog tooltip: falling back to Blizzard sourceText")
            end
        end

        -- Priority 3: no known source. AddSourceInfoToTooltip (Priority 1) and
        -- RenderSourceText (Priority 2) each already render non-reputation
        -- requirements internally when they find a source (see AddRequirementsToTooltip
        -- calls above); this item found none, but SourceManager:GetRequirements is a
        -- separate lookup from GetAllSources, so it can still carry a prerequisite
        -- (level, quest, etc.) even with no discoverable acquisition source. Reputation
        -- is excluded here — AddReputationProgressToTooltip below already covers
        -- reputation/renown progress for every item on this surface.
        if not hasSource then
            gatedTooltip:AddLine(LabelLine(L["Source:"] or "Source:", L["Unknown"] or "Unknown"), COLOR_GRAY.r, COLOR_GRAY.g, COLOR_GRAY.b)
            AddRequirementsToTooltip(gatedTooltip, itemID, nil, nil, false, true)
        end
    end

    -- Add reputation/renown progress from Blizzard's native requirement lines
    AddReputationProgressToTooltip(gatedTooltip, itemReqs, renderedFactions)

    -- Refresh tooltip to show new lines
    tooltip:Show()
end

-------------------------------------------------------------------------------
-- Managed-tooltip item rendering
-------------------------------------------------------------------------------

-- Render an item's tooltip into a Homestead-managed tooltip frame from
-- structured tooltip data, omitting Blizzard's sell-back "Sell Price" line:
-- Homestead's own surfaces show purchase price only. Blizzard-owned tooltips
-- (bags, catalog, merchant) are never stripped — this is only for frames we
-- create. Appends the [Homestead] block directly because manual AddLine
-- rendering does not fire the TooltipDataProcessor post-call.
-- Falls back to SetItemByID (full native tooltip, sell price included, and
-- the post-call appends the block) if structured data is unavailable.
function HA.SetManagedItemTooltip(tooltip, itemID)
    local data = C_TooltipInfo and C_TooltipInfo.GetItemByID
        and C_TooltipInfo.GetItemByID(itemID)
    if not (data and data.lines) then
        tooltip:SetItemByID(itemID)
        return
    end

    -- Line rendering mirrors TooltipDataHandlerMixin:AddLineDataText
    -- (Blizzard_SharedXMLGame/Tooltip/TooltipDataHandler.lua) verbatim, minus
    -- the SellPrice line type; Separator divider textures mirror
    -- TooltipDataRules.Separator (TooltipDataRules.lua).
    for _, line in ipairs(data.lines) do
        if line.type ~= Enum.TooltipDataLineType.SellPrice then
            local leftText = line.leftText
            local leftColor = line.leftColor or NORMAL_FONT_COLOR
            local wrapText = line.wrapText or false
            local rightText = line.rightText
            local leftOffset = line.leftOffset
            if rightText then
                local rightColor = line.rightColor or NORMAL_FONT_COLOR
                GameTooltip_AddColoredDoubleLine(tooltip, leftText, rightText, leftColor, rightColor, wrapText, leftOffset)
            elseif leftText then
                GameTooltip_AddColoredLine(tooltip, leftText, leftColor, wrapText, leftOffset)
            end
            if line.type == Enum.TooltipDataLineType.Separator then
                tooltip:AddTexture("Interface\\Common\\UI-TooltipDivider-Transparent", {
                    width = 200,
                    height = 10,
                    margin = { right = 2, top = -2, bottom = -2 },
                    texCoords = { left = 0, right = 1, top = 0, bottom = 1 },
                })
            end
        end
    end

    local _, link = C_Item.GetItemInfo(itemID)
    AddDecorInfoToTooltip(tooltip, link or ("item:" .. itemID), nil, data)

    -- Cold cache: the manual path has no client-side refresh when item data
    -- streams in, so re-run the owner's OnEnter once it loads (re-entry finds
    -- the data cached and does not re-register). Never fall back to
    -- SetItemByID here — that would reintroduce the sell-back line
    -- intermittently.
    if C_Item.IsItemDataCachedByID and not C_Item.IsItemDataCachedByID(itemID) then
        local owner = tooltip:GetOwner()
        Item:CreateFromItemID(itemID):ContinueOnItemLoad(function()
            if owner and tooltip:IsShown() and tooltip:GetOwner() == owner
                    and owner:IsMouseOver() then
                local onEnter = owner:GetScript("OnEnter")
                if onEnter then
                    onEnter(owner)
                end
            end
        end)
    end
    return true
end

-- Applies a Homestead-owned tooltip's settings once, at creation, and returns
-- it. opts: strata, clamped, managed (item tooltips get the [Homestead]
-- block), panel (the side panel's own item context). Each owner creates its
-- frame by literal name and passes it here.
function HA.SetupPrivateTooltip(tooltip, opts)
    if opts then
        if opts.strata then tooltip:SetFrameStrata(opts.strata) end
        if opts.clamped then tooltip:SetClampedToScreen(true) end
        if opts.managed then tooltip.isHomesteadManagedTooltip = true end
        if opts.panel then tooltip.isHomesteadPanelTooltip = true end
    end
    return tooltip
end

-------------------------------------------------------------------------------
-- Reagent line: learned, unowned decor recipes that use this item
-------------------------------------------------------------------------------

local function GetReagentUsageCount(itemLink)
    local db = HA.Addon and HA.Addon.db and HA.Addon.db.profile.tooltip
    if db and not db.enabled then return 0 end
    if not HA.ReagentIndex then return 0 end
    return HA.ReagentIndex:GetMissingDecorCount(GetItemIDFromLink(itemLink))
end

local function AddReagentUsageLine(gate, count)
    local text
    if count == 1 then
        text = L["Used in %d known recipe for decor you haven't collected"]
            or "Used in %d known recipe for decor you haven't collected"
    else
        text = L["Used in %d known recipes for decor you haven't collected"]
            or "Used in %d known recipes for decor you haven't collected"
    end
    gate:AddLine(string.format(text, count), COLOR_WHITE.r, COLOR_WHITE.g, COLOR_WHITE.b)
end

-------------------------------------------------------------------------------
-- Tooltip Hooking (Modern API - TooltipDataProcessor)
-------------------------------------------------------------------------------

local function OnTooltipSetItem(tooltip, data)
    if not data then return end

    -- Get item link from tooltip data
    local itemLink
    if data.guid then
        itemLink = C_Item.GetItemLinkByGUID(data.guid)
    end
    -- A GUID that no longer resolves (item moved or consumed) falls back to the ID.
    if not itemLink and data.id then
        -- Try to get full item link
        local _, link = C_Item.GetItemInfo(data.id)
        itemLink = link or ("item:" .. data.id)
    end

    if itemLink then
        -- A reagent line needs a header even on a non-decor item, so the
        -- gate is created here and shared; otherwise the decor block makes
        -- its own.
        local reagentCount = GetReagentUsageCount(itemLink)
        local gate = (reagentCount > 0) and CreateHeaderGate(tooltip) or nil
        AddDecorInfoToTooltip(tooltip, itemLink, gate, data)
        if reagentCount > 0 then
            AddReagentUsageLine(gate, reagentCount)
        end
    end
end

-- A tooltip owned by a map pin must never be augmented from our post-call.
-- Blizzard runs the post-call isolated, so our execution taint is cleared when
-- it returns, but the lines we add to the shared tooltip stay tainted. Map pin
-- code that reads that tooltip state later can then fail on a protected call
-- or a secret-value compare (SetPassThroughButtons when a pin is acquired,
-- ResizeLayoutMixin anchor counts, UI-widget bar widths). Blizzard's own pins
-- never put an item tooltip on GameTooltip; other addons' map pins can, and
-- that is the case this guards. The check is :GetMap(), which MapCanvas pins
-- and a few other map frames expose; Homestead's own world-map pins are plain
-- frames without it, so nothing Homestead decorates is skipped (bags, banks,
-- merchants, the side panel, our own pins). Keep this guard: Blizzard content
-- never reaching it is not evidence that it is unneeded.
local function IsBlizzardMapPinOwnedTooltip(tooltip)
    local owner = tooltip and tooltip.GetOwner and tooltip:GetOwner()
    return owner ~= nil and type(owner.GetMap) == "function"
end

local function HookTooltips()
    if isHooked then return end

    -- Use TooltipDataProcessor for modern WoW (10.0.2+)
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
            -- Only process Blizzard's shared item tooltips plus explicit Homestead-managed ones.
            if not (tooltip == GameTooltip
                    or tooltip == ItemRefTooltip
                    or tooltip == ShoppingTooltip1
                    or tooltip == ShoppingTooltip2
                    or (tooltip and tooltip.isHomesteadManagedTooltip)) then
                return
            end
            -- Never augment a Blizzard map-pin tooltip (taint vector).
            if IsBlizzardMapPinOwnedTooltip(tooltip) then
                return
            end
            OnTooltipSetItem(tooltip, data)
        end)

        isHooked = true
        if HA.Addon then
            HA.Addon:Debug("Tooltips hooked via TooltipDataProcessor")
        end
        return
    end

    -- No legacy fallback: TooltipDataProcessor is the supported path.
end

-------------------------------------------------------------------------------
-- Housing Catalog Hook via EventRegistry
-------------------------------------------------------------------------------

local function HookHousingCatalog()
    if isCatalogHooked then return end

    -- EventRegistry is the modern way to hook into Blizzard UI events
    if EventRegistry and EventRegistry.RegisterCallback then
        local success, err = pcall(function()
            EventRegistry:RegisterCallback("HousingCatalogEntry.TooltipCreated", OnHousingCatalogTooltipCreated, HA)
        end)

        if success then
            isCatalogHooked = true
            if HA.Addon then
                HA.Addon:Debug("Housing Catalog tooltips hooked via EventRegistry")
            end
        else
            if HA.Addon then
                HA.Addon:Debug("Failed to hook Housing Catalog tooltips:", err)
            end
        end
    else
        if HA.Addon then
            HA.Addon:Debug("EventRegistry not available for Housing Catalog hook")
        end
    end
end

-- Hook when Blizzard_HousingDashboard addon loads (it may load on-demand)
local function OnAddonLoaded(loadedAddonName)
    if loadedAddonName == "Blizzard_HousingDashboard" or loadedAddonName == "Blizzard_HousingTemplates" then
        if HA.Addon then
            HA.Addon:Debug("Housing addon loaded:", loadedAddonName)
        end
        HookHousingCatalog()
    end
end

-------------------------------------------------------------------------------
-- Initialization
-------------------------------------------------------------------------------

local function Initialize()
    if HA.__collisionStandDown then return end
    -- Hook standard item tooltips
    HookTooltips()

    -- Track merchant open/close for context detection (used by DetectContext)
    local merchantFrame = CreateFrame("Frame")
    merchantFrame:RegisterEvent("MERCHANT_SHOW")
    merchantFrame:RegisterEvent("MERCHANT_CLOSED")
    merchantFrame:SetScript("OnEvent", function(_, event)
        if event == "MERCHANT_SHOW" then
            merchantFrameOpen = true
            cachedMerchantNpcID = GetNPCIDFromGUID(UnitGUID("npc"))
        else
            merchantFrameOpen = false
            cachedMerchantNpcID = nil
        end
    end)

    -- Shift-to-refresh: re-fire OnEnter when Shift toggles detail level
    local modifierFrame = CreateFrame("Frame")
    modifierFrame:RegisterEvent("MODIFIER_STATE_CHANGED")
    modifierFrame:SetScript("OnEvent", function(_, _, key, state)
        -- Guard 1: only Shift keys
        if key ~= "LSHIFT" and key ~= "RSHIFT" then return end
        -- Guard 2: no actual state change (anti-thrash)
        local isDown = (state == 1)
        if isDown == lastShiftState then return end
        lastShiftState = isDown
        -- Guard 3: tooltip not visible
        if not lastTooltipFrame or not lastTooltipFrame:IsShown() then return end
        -- Guard 4: no tracked owner
        if not lastTooltipOwner then return end
        -- Guard 5: owner changed since we last rendered
        local currentOwner = lastTooltipFrame:GetOwner()
        if currentOwner ~= lastTooltipOwner then
            lastTooltipFrame = nil
            lastTooltipOwner = nil
            return
        end
        -- Guard 6: only re-fire OnEnter for Homestead-owned frames. GameTooltip is
        -- shared with Blizzard (merchant item buttons, bag slots, AH rows, ...);
        -- re-invoking a Blizzard-owned frame's OnEnter can reach SetMerchantItem and
        -- poison the shared money-frame pool (settled: never call SetMerchantItem
        -- from addon code). Blizzard-owned tooltips simply pick up the new detail
        -- level on the next natural hover.
        if not (lastTooltipFrame.isHomesteadManagedTooltip or lastTooltipOwner.isHomesteadPanelIcon) then
            return
        end
        -- Re-fire OnEnter to rebuild tooltip with new detail level
        local onEnter = lastTooltipOwner.GetScript and lastTooltipOwner:GetScript("OnEnter")
        if onEnter then
            onEnter(lastTooltipOwner)
        end
    end)

    -- Try to hook Housing Catalog if already loaded
    if C_AddOns.IsAddOnLoaded("Blizzard_HousingDashboard") or C_AddOns.IsAddOnLoaded("Blizzard_HousingTemplates") then
        if HA.Addon then
            HA.Addon:Debug("Housing addon already loaded, hooking now")
        end
        HookHousingCatalog()
    end

    -- Register for addon load events to hook Housing Catalog when it loads.
    -- Skip entirely if already hooked during initialization.
    if not isCatalogHooked then
        local addonFrame = CreateFrame("Frame")
        addonFrame:RegisterEvent("ADDON_LOADED")
        addonFrame:SetScript("OnEvent", function(self, event, loadedAddon)
            OnAddonLoaded(loadedAddon)
            if isCatalogHooked then
                self:UnregisterEvent("ADDON_LOADED")
            end
        end)
    end

    if HA.Addon then
        HA.Addon:Debug("Tooltip enhancement module initialized")
    end
end

-- Initialize when addon loads
C_Timer.After(0, Initialize)

