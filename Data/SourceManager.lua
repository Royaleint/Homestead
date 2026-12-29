-- review-gate: code
--[[
    Homestead - SourceManager
    Unified source lookup for housing decor items

    Fixed priority order used by GetSource():
    1. Vendor (most actionable - player can go buy it)
    2. Quest (specific acquisition path)
    3. Achievement (specific goal to work toward)
    4. Profession (craftable)
    5. Event (seasonal holiday vendor - time-gated)
    6. Shop (in-game shop)
    7. Talebound (Talebound game mode store)
    8. Drop (RNG-based)

    For availability-aware selection (requirements met "right now"):
        local source = HA.SourceManager:GetBestAvailableSource(itemID)

    Usage:
        local source = HA.SourceManager:GetSource(itemID)
        if source then
            print(source.type)  -- "vendor", "quest", "achievement", "profession", "event", "shop", "talebound", "drop"
            print(source.data)  -- Source-specific data table
        end
]]

local _, HA = ...
local L = HA.L or {}
local excludedDecorItems = HA.Constants and HA.Constants.ExcludedDecorItems or {}

-- Create SourceManager module
local SourceManager = {}
HA.SourceManager = SourceManager

-- Source provider registry (internal).
-- Each provider: { getSource = fn(itemID), getSources = fn(itemID) }
-- Provider closures are allocated once at registration time; result tables
-- ({type, data}) are allocated per call — acceptable for tooltip-frequency paths.
local sourceProviders = {}  -- name → provider table
local providerOrder = {}    -- ordered list of provider names (rebuilt on registration)
local providersRegistered = false
local sourceManagerInitialized = false
local SOURCE_TYPE_ORDER = { "vendor", "quest", "achievement", "profession", "event", "shop", "talebound", "drop" }
local EMPTY_SOURCES = {}

-- Cache for completion status checks used by tooltip rendering.
-- Keys are source-scoped ("achievement:12345", "quest:98765", "profession:54321").
local completionCache = {}
local completionInvalidationFrame = nil

-- shared requirement met/unmet cache. Keys are requirement-identity
-- scoped (type + id/threshold, see BuildRequirementCacheKey below) so every
-- IsRequirementMet consumer (badge recounts, tooltips, the map side panel,
-- vendor availability) benefits from one evaluation instead of re-running
-- live rep/achievement/quest/profession API calls per item, per hover/expand.
-- Wiped in InvalidateAllSourceCaches alongside completionCache.
local requirementMetCache = {}

-- Stands in the cache for a verdict of nil ("cannot determine"), which a Lua
-- table cannot hold. Without it every such requirement re-ran its live API
-- probes on each lookup. It is cleared with the rest of the cache, and the
-- verify-then-skip gates compare against requirementEvalBaseline, which
-- records a nil verdict as nil, so a verdict that becomes readable still
-- counts as a change and wipes this entry.
local UNKNOWN_VERDICT = {}

-- GetRequirements memo: requirementsCache[itemID][npcID or NO_VENDOR] is the
-- merged list, or NO_REQUIREMENTS when the item has none. The list is shared
-- by every caller and must be treated as read-only. Its inputs are the scanned
-- vendor rows, the catalog record's requirements and parsed sources, and the
-- static prerequisite table, so it is wiped when a vendor scan is saved, when
-- a catalog record's sources or requirements are written (CatalogStore does
-- that at the write), and with every broad source-cache invalidation.
local requirementsCache = {}
local requirementsCacheCount = 0
local REQUIREMENTS_CACHE_MAX_ENTRIES = 4096
local NO_REQUIREMENTS = {}
local NO_VENDOR = 0

-- Argument to InvalidateAllSourceCaches: wipe the verdict caches, keep the
-- GetAllSources memo.
local VERDICTS_ONLY = true

-- True if any listed quest reads true, false if none does but one can be read, otherwise nil.
-- questIDs may be a list or a faction map and takes precedence over questID.
local function AnyQuest(questID, questIDs, read)
    if not read then return nil end
    if not questIDs then return questID and read(questID) end
    local result
    for _, id in pairs(questIDs) do
        local value = read(id)
        if value then return true end
        if value == false then result = false end
    end
    return result
end

-- The same quests give the same key in any order.
local function QuestKey(questID, questIDs)
    if not questIDs then return questID and tostring(questID) end
    local ids = {}
    for _, id in pairs(questIDs) do ids[#ids + 1] = id end
    table.sort(ids)
    return ids[1] and table.concat(ids, ",")
end

-- verdict baseline for the "profSourceAvail:" cache entries below —
-- the profession-source-availability judgment (PlayerHasProfession +
-- PlayerMeetsSkillLevel, the latter reading C_TradeSkillUI, a different data
-- source than professionRank's GetProfessionInfo-based fingerprint/eval).
-- Not part of requirementEvalBaseline (below) because these entries never go
-- through IsRequirementMet — same shape and same "never wiped by
-- invalidation" discipline, mirrored deliberately so TRAIT_CONFIG_UPDATED/
-- NEW_RECIPE_LEARNED/SKILL_LINES_CHANGED's verify-then-skip gate can check
-- both data classes it protects, not just the professionRank one.
local professionAvailBaseline = {}

-- whether real C_TradeSkillUI profession data has loaded THIS
-- SESSION. Verified live (Leatherworking, skillLineID 165, 2026-09-12):
-- before the trade skill window is opened even once, GetProfessionInfoBySkillLineID
-- returns a HOLLOW record (skillLevel=0, sourceCounter=0, maxSkillLevel=0) for
-- a profession the character has genuinely trained (skill 173, tier cap 75) —
-- not the untrained-tier zero a never-trained profession reports (a real, meaningful
-- zero), an entirely unloaded one. After the window opens once, the same
-- call returns real data, and keeps returning it even after the window
-- closes again. C_TradeSkillUI.IsTradeSkillReady() tracks the window's own
-- open/closed UI state, NOT whether this data has loaded — it read false in
-- both the pre-load AND the post-load-window-closed live tests, so it
-- cannot tell those two states apart (this is why gating on IsTradeSkillReady()
-- was rejected: PlayerMeetsSkillLevel's callers below need "has
-- this loaded yet," which only TRADE_SKILL_SHOW answers). Flips true at most
-- once per session and never resets — see the TRADE_SKILL_SHOW handler in
-- HookCompletionCacheInvalidation, further down this file.
local professionDataLoaded = false

-- GetAllSources memoization. Keyed on itemID ONLY -- unlike
-- requirementMetCache/completionCache, this result is context-free (it's the
-- raw provider fan-out for an item, not a completion/requirement judgment
-- that varies by who's asking), so itemID is a fully sufficient key. All 6
-- call sites repo-wide (SourceManager.lua:422/1423/2501, MapSidePanel.lua,
-- Tooltips.lua x2) were verified read-only over the returned array -- caching
-- and sharing the same table object across every caller is safe. Wiped in
-- InvalidateAllSourceCaches when called without VERDICTS_ONLY (login, a
-- faction choice, a holiday starting or ending, and the
-- developer-tool data clears through ScanPersistence's RefreshMapPins) and in
-- the narrower InvalidateSourcesMemo (vendor scans that change decor or cost
-- evidence, the entry cap and the end of a badge prewarm pass).
--
-- A catalog record's parsed sources are read inside GetAllSources below (the
-- parsed rows when useParsedSources is on, and a vendor row's parsed price
-- either way) and written by a separate path, CatalogStore's source writes.
-- Those drop the written item's entry at the write (InvalidateSourcesFor).
local allSourcesCache = {}

-- eviction cap for allSourcesCache. Left unbounded, a long play
-- session (or the forced full-corpus warm in MeasureAllSourcesCacheIsolatedKB
-- below) grows this memo without bound -- its per-entry cost was measured.
-- sourcesMemoCount tracks population without re-walking the table on every
-- insert (insert only ever happens on a miss, so counter == population
-- exactly); GetSourcesMemoEntryCount below stays an independent O(n)
-- cross-check, not derived from this counter. Calibration:
-- the largest single vendor's merged item set in the static vendor DB is 84
-- items, far below this cap, so a single coherent prewarm pass over one
-- vendor never thrashes it.
local SOURCES_MEMO_MAX_ENTRIES = 512
local sourcesMemoCount = 0

-- A memoized vendor row carries a resolved cost, and one input of that cost
-- is the clock: a scanned gold price loses to a cheaper newer source-text
-- price once the scan is old enough. sourcesMemoStaleAt is the earliest such
-- moment among the rows in the memo (nil when none can change by age); past
-- it the memo is rebuilt on the next read. costStaleAtByRow holds each built
-- vendor row's own moment, so a list's limit is read from its rows and no
-- lookup made from inside another can drop or take over it.
local sourcesMemoStaleAt = nil
local costStaleAtByRow = setmetatable({}, { __mode = "k" })

-------------------------------------------------------------------------------
-- Provider Registry
-------------------------------------------------------------------------------

-- Register a source provider. Provider table must have:
--   getSource(itemID)  → {type, data} or nil  (single best result)
--   getSources(itemID) → {{type, data}, ...}   (all results)
-- Provider closures are created once at registration; result tables are per-call.
function SourceManager:RegisterProvider(name, provider)
    sourceProviders[name] = provider
    -- Rebuild ordered list from SOURCE_TYPE_ORDER
    -- to maintain priority sequence. Only includes registered types.
    providerOrder = {}
    for _, stype in ipairs(SOURCE_TYPE_ORDER) do
        if sourceProviders[stype] then
            providerOrder[#providerOrder + 1] = stype
        end
    end
end

-- Register the 8 built-in source types as providers.
-- Called once from Initialize(). Each closure captures its data source
-- reference at call time — no per-lookup allocation.
local function RegisterDefaultProviders()
    if providersRegistered then return end
    providersRegistered = true

    SourceManager:RegisterProvider("vendor", {
        getSource = function(itemID)
            local vendorData = SourceManager:GetVendorSource(itemID)
            if vendorData then
                return {type = "vendor", data = vendorData}
            end
        end,
        getSources = function(itemID)
            return SourceManager:GetVendorSources(itemID)
        end,
    })

    SourceManager:RegisterProvider("quest", {
        getSource = function(itemID)
            if HA.QuestSources and HA.QuestSources[itemID] then
                return {type = "quest", data = HA.QuestSources[itemID]}
            end
        end,
        getSources = function(itemID)
            if HA.QuestSources and HA.QuestSources[itemID] then
                return {{type = "quest", data = HA.QuestSources[itemID]}}
            end
            return EMPTY_SOURCES
        end,
    })

    SourceManager:RegisterProvider("achievement", {
        getSource = function(itemID)
            if HA.AchievementSources and HA.AchievementSources[itemID] then
                return {type = "achievement", data = HA.AchievementSources[itemID]}
            end
        end,
        getSources = function(itemID)
            if HA.AchievementSources and HA.AchievementSources[itemID] then
                return {{type = "achievement", data = HA.AchievementSources[itemID]}}
            end
            return EMPTY_SOURCES
        end,
    })

    SourceManager:RegisterProvider("profession", {
        getSource = function(itemID)
            if HA.ProfessionSources and HA.ProfessionSources[itemID] then
                return {type = "profession", data = HA.ProfessionSources[itemID]}
            end
        end,
        getSources = function(itemID)
            if HA.ProfessionSources and HA.ProfessionSources[itemID] then
                return {{type = "profession", data = HA.ProfessionSources[itemID]}}
            end
            return EMPTY_SOURCES
        end,
    })

    SourceManager:RegisterProvider("event", {
        getSource = function(itemID)
            if HA.EventSources and HA.EventSources[itemID] then
                return {type = "event", data = HA.EventSources[itemID]}
            end
        end,
        getSources = function(itemID)
            if HA.EventSources and HA.EventSources[itemID] then
                return {{type = "event", data = HA.EventSources[itemID]}}
            end
            return EMPTY_SOURCES
        end,
    })

    SourceManager:RegisterProvider("drop", {
        getSource = function(itemID)
            if HA.DropSources and HA.DropSources[itemID] then
                return {type = "drop", data = HA.DropSources[itemID]}
            end
        end,
        getSources = function(itemID)
            if HA.DropSources and HA.DropSources[itemID] then
                return {{type = "drop", data = HA.DropSources[itemID]}}
            end
            return EMPTY_SOURCES
        end,
    })

    SourceManager:RegisterProvider("shop", {
        getSource = function(itemID)
            if HA.ShopSources and HA.ShopSources[itemID] then
                return {type = "shop", data = HA.ShopSources[itemID]}
            end
        end,
        getSources = function(itemID)
            if HA.ShopSources and HA.ShopSources[itemID] then
                return {{type = "shop", data = HA.ShopSources[itemID]}}
            end
            return EMPTY_SOURCES
        end,
    })

    SourceManager:RegisterProvider("talebound", {
        getSource = function(itemID)
            if HA.TaleboundSources and HA.TaleboundSources[itemID] then
                return {type = "talebound", data = HA.TaleboundSources[itemID]}
            end
        end,
        getSources = function(itemID)
            if HA.TaleboundSources and HA.TaleboundSources[itemID] then
                return {{type = "talebound", data = HA.TaleboundSources[itemID]}}
            end
            return EMPTY_SOURCES
        end,
    })
end

local function EnsureProvidersRegistered()
    if not providersRegistered then
        RegisterDefaultProviders()
    end
end

-------------------------------------------------------------------------------
-- Source Lookup
-------------------------------------------------------------------------------

-- Get the primary source for an item.
-- Primary source policy: first provider with a singular result wins.
-- This intentionally does NOT derive the result from GetAllSources()[1].
-- Vendor primary selection remains proximity-based via GetClosestVendorForItem().
-- Walks registered providers in priority order (SOURCE_TYPE_ORDER).
-- Returns: {type = "vendor|quest|achievement|profession|event|shop|talebound|drop", data = {...}} or nil
function SourceManager:GetSource(itemID)
    if excludedDecorItems[itemID] then return nil end
    if not itemID then return nil end
    EnsureProvidersRegistered()

    -- Walk registered providers in priority order
    for _, name in ipairs(providerOrder) do
        local provider = sourceProviders[name]
        if provider and provider.getSource then
            local source = provider.getSource(itemID)
            if source then return source end
        end
    end

    -- Fallback: Parsed sourceText (runtime discovery, gated by profile setting).
    -- Not a registered provider — requires profile gating and dedup logic.
    if HA.Addon and HA.Addon.db and HA.Addon.db.profile.useParsedSources then
        local parsedSource = self:GetParsedSource(itemID)
        if parsedSource then
            return parsedSource
        end
    end

    return nil
end

local PROFESSION_NAME_TO_SKILLLINE_ID = {
    Alchemy = 171,
    Blacksmithing = 164,
    Cooking = 185,
    Enchanting = 333,
    Engineering = 202,
    Fishing = 356,
    Herbalism = 182,
    Inscription = 773,
    Jewelcrafting = 755,
    Leatherworking = 165,
    Mining = 186,
    Skinning = 393,
    Tailoring = 197,
}

local SECONDARY_PROFESSION_SKILL_LINES = {
    [185] = true, -- Cooking
    [356] = true, -- Fishing
}

local activeHolidayInvalidationRegistered = false

local function ResolveProfessionSkillLineID(sourceData)
    if type(sourceData) ~= "table" then return nil end
    if sourceData.skillLineID then return sourceData.skillLineID end

    local professionName = sourceData.profession
    if not professionName or professionName == "Miscellaneous" then
        return nil
    end

    return PROFESSION_NAME_TO_SKILLLINE_ID[professionName]
end

-- Expose locale-neutral profession skillLineID resolution for Tooltip and UI callers.
function SourceManager:ResolveProfessionSkillLineID(sourceData)
    return ResolveProfessionSkillLineID(sourceData)
end

-- Check whether the player has the profession required by a source row.
-- Prefers locale-neutral skillLineID and falls back to a small canonical mapping
-- for existing profession source records that only store English names.
-- Returns true if the profession is available to the player, false otherwise.
function SourceManager:PlayerHasProfession(sourceData)
    local skillLineID = ResolveProfessionSkillLineID(sourceData)
    if not skillLineID then return nil end
    if SECONDARY_PROFESSION_SKILL_LINES[skillLineID] then return true end

    local getProfessions = _G and _G.GetProfessions
    local getProfessionInfo = _G and _G.GetProfessionInfo
    if not getProfessions or not getProfessionInfo then return nil end

    local prof1, prof2 = getProfessions()

    if prof1 then
        local _, _, _, _, _, _, skillLine = getProfessionInfo(prof1)
        if skillLine == skillLineID then return true end
    end

    if prof2 then
        local _, _, _, _, _, _, skillLine = getProfessionInfo(prof2)
        if skillLine == skillLineID then return true end
    end

    return false
end

-- Check whether the player meets the expansion-tier skill level for a recipe.
-- Uses C_TradeSkillUI to query expansion-specific skill levels.
-- NOT window-independent, despite earlier belief -- verified live
-- (Leatherworking, skillLineID 165, 2026-09-12) that these reads come back
-- hollow (skillLevel=0) until the trade skill window has been opened at
-- least once THIS SESSION (TRADE_SKILL_SHOW), and stay real after it closes
-- again. Callers gate on professionDataLoaded (Data/SourceManager.lua, near
-- professionAvailBaseline) precisely because this function cannot self-report
-- which state it's in.
-- Returns true if met, false if not, nil if can't determine.
function SourceManager:PlayerMeetsSkillLevel(sourceData)
    if type(sourceData) ~= "table" then return nil end
    local requiredTierID = sourceData.tierSkillLineID
    local requiredTier = sourceData.skillTier
    local requiredLevel = sourceData.skillLevel
    if (not requiredTierID and not requiredTier) or not requiredLevel then return nil end

    local tradeSkillUI = _G and _G.C_TradeSkillUI
    if not tradeSkillUI or not tradeSkillUI.GetAllProfessionTradeSkillLines
            or not tradeSkillUI.GetProfessionInfoBySkillLineID then
        return nil
    end

    local skillLines = tradeSkillUI.GetAllProfessionTradeSkillLines()
    if not skillLines then return nil end

    for _, skillLineID in ipairs(skillLines) do
        local info = tradeSkillUI.GetProfessionInfoBySkillLineID(skillLineID)
        if info then
            if requiredTierID then
                if skillLineID == requiredTierID then
                    return (info.skillLevel or 0) >= requiredLevel
                end
            elseif info.professionName == requiredTier then
                return (info.skillLevel or 0) >= requiredLevel
            end
        end
    end

    -- Tier not found in player's skill lines — haven't trained this expansion tier
    return false
end

-- Check whether a specific source is currently available to this character.
-- Returns:
--   true  = available now
--   false = known blocked (requirements unmet / event inactive / etc.)
--   nil   = unknown (insufficient data)
-- A second return of true says a selling vendor is held back by its requirements.
function SourceManager:IsSourceAvailableNow(itemID, source)
    if not itemID or not source or not source.type then return nil end

    local sourceType = source.type
    local data = source.data or {}

    -- Vendor requirements are the most precise because we can vendor-scope lookup.
    if sourceType == "vendor" then
        local vendorNPCID = data.npcID
        if vendorNPCID then
            if HA.VendorData and not HA.VendorData:IsVendorSellingNow(vendorNPCID) then
                return false
            end
            -- A requirement that cannot be checked holds the source back as an unmet one does,
            -- the same rule the vendor-scoped state applies.
            local reqs = self:GetRequirements(itemID, vendorNPCID)
            if reqs then
                for _, req in ipairs(reqs) do
                    if self:IsRequirementMet(req) ~= true then
                        return false, true
                    end
                end
            end
        end
        return true
    end

    -- Event sources are unavailable when the event is known inactive. An event vendor's ware is available only while
    -- that vendor is selling, so it is not available before the calendar has said the event is on. A vendor with no
    -- holiday row falls to the calendar check, so it cannot read available all year.
    if sourceType == "event" then
        if data.npcID and HA.VendorData and HA.VendorData:GetHolidayEvent(data.npcID) then
            return HA.VendorData:IsVendorSellingNow(data.npcID)
        end
        if HA.CalendarDetector and data.event then
            local isActive = HA.CalendarDetector:IsHolidayActive(data.event)
            if isActive == false then
                return false
            end
        end
        return true
    end

    -- Quest sources are always "available" — they represent the acquisition
    -- path itself, not a gatekeeper.
    if sourceType == "quest" then
        return true
    end

    -- Achievement sources: check whether the achievement is actually completed.
    -- Incomplete achievements mean the item isn't obtainable right now → blocked.
    -- The tooltip still shows the achievement name so the player knows the path.
    -- route through the requirementMetCache (same "achievement"
    -- cache key IsRequirementMet already uses) instead of a live
    -- GetAchievementInfo call on every per-item availability probe.
    -- An achievement the game cannot report as done counts as not done.
    if sourceType == "achievement" then
        return data.achievementID ~= nil
            and self:IsRequirementMet({ type = "achievement", id = data.achievementID }) == true
    end

    -- Profession sources: check whether the player has the required profession
    -- AND meets the expansion-tier skill level requirement.
    -- Uses C_TradeSkillUI.GetAllProfessionTradeSkillLines + GetProfessionInfoBySkillLineID
    -- to query expansion-specific skill levels.
    -- NOT available before the trade skill window has opened once
    -- this session (see PlayerMeetsSkillLevel's comment above) -- the
    -- professionDataLoaded gate below on the baseline write exists because
    -- of this, not despite it.
    -- Secondary professions and miscellaneous recipes remain available to everyone.
    -- cache the per-source result in the same requirementMetCache table
    -- (distinct "profSourceAvail:" key namespace, so it can't collide with
    -- "professionRank:" requirement-cache keys) and share its invalidation
    -- lifecycle (InvalidateAllSourceCaches wipes the whole table).
    if sourceType == "profession" then
        local skillLineID = ResolveProfessionSkillLineID(data)
        local cacheKey = skillLineID and ("profSourceAvail:" .. tostring(skillLineID)
            .. ":" .. tostring(data.skillTier) .. ":" .. tostring(data.skillLevel))
        if cacheKey and requirementMetCache[cacheKey] ~= nil then
            return requirementMetCache[cacheKey]
        end

        local available = true
        local hasProf = self:PlayerHasProfession(data)
        if hasProf == false then
            available = false
        elseif hasProf == true and professionDataLoaded then
            local meetsLevel = self:PlayerMeetsSkillLevel(data)
            if meetsLevel == false then
                available = false
            end
        end

        if cacheKey then
            requirementMetCache[cacheKey] = available

            -- refresh the verify-then-skip baseline on every live
            -- evaluation, same discipline as IsRequirementMet/
            -- requirementEvalBaseline below — never touched on the cache-hit
            -- return above, only when this branch actually re-evaluated.
            -- but only while professionDataLoaded is true (see its
            -- declaration above) — before that, PlayerMeetsSkillLevel's
            -- C_TradeSkillUI read is hollow and `available` here is not a
            -- trustworthy verdict to anchor a baseline on. Leaving the
            -- baseline unwritten pre-load means CountChangedProfessionAvailability
            -- below simply has nothing to compare yet; the TRADE_SKILL_SHOW
            -- handler's one-time InvalidateAllSourceCaches (also below) is
            -- what corrects requirementMetCache's own hollow-derived entry
            -- once real data arrives.
            if professionDataLoaded then
                local baseline = professionAvailBaseline[cacheKey]
                if baseline then
                    baseline.data = data
                    baseline.available = available
                else
                    professionAvailBaseline[cacheKey] = { data = data, available = available }
                end
            end
        end
        return available
    end

    -- Drop and unknown types: treat as available unless explicitly blocked.
    return true
end

-- Walks an item's sources when no vendor scopes it. Returns the first source open now, the first open
-- source that offers the item now, and whether a selling vendor's requirements held one back. A done
-- achievement is open, but has already given what it gives.
local function ScanSources(self, itemID, sources)
    local best, held
    for _, source in ipairs(sources) do
        local available, locked = self:IsSourceAvailableNow(itemID, source)
        if available ~= false then
            best = best or source
            if source.type ~= "achievement" then return best, source, held end
        elseif locked then
            held = true
        end
    end
    return best, nil, held
end

-- The item's state from that walk: "available", "notOwned" (only a done achievement is open), "blocked"
-- or "unknown" (no source).
local function SourceState(self, itemID, best, offered)
    if offered then return "available" end
    if best then return "notOwned" end
    if self:GetSource(itemID) then return "blocked" end
    return "unknown"
end

-- Get the highest-priority source that appears available "right now".
-- Evaluates the full GetAllSources() result set, including multi-vendor rows,
-- and returns the first source not known to be blocked.
-- Falls back to nil if every known source is blocked.
-- Single-source tooltip policy: "best available" — returns the first source not
-- known to be blocked, not the first in priority order. This is the contract
-- used by showAllSources=false in AddSourceInfoToTooltip().
function SourceManager:GetBestAvailableSource(itemID)
    if not itemID then return nil end

    local sources = self:GetAllSources(itemID)
    if #sources == 0 then return nil end

    for _, source in ipairs(sources) do
        local available = self:IsSourceAvailableNow(itemID, source)
        if available ~= false then
            return source
        end
    end

    return nil
end

-- The name a static source row is known by, per source type.
local function GetSourceDisplayName(sourceType, data)
    if not data then return nil end
    if sourceType == "quest" then return data.questName end
    if sourceType == "achievement" then return data.achievementName end
    if sourceType == "profession" then return data.profession end
    if sourceType == "drop" then return data.mobName end
    if sourceType == "event" then return data.event end
    return data.name
end

local function IsUnconfirmedParsedVendor(itemID, source)
    local VD = HA.VendorData
    return source.sourceType == "vendor" and VD and VD.IsVendorSourceAwaitingMerchantConfirmation
        and VD:IsVendorSourceAwaitingMerchantConfirmation(itemID, source.name)
end

-- Get all sources for an item (for items with multiple acquisition methods).
-- Walks registered providers via getSources(), then appends parsed sources.
-- Unlike GetSource(), this returns every vendor location emitted by GetVendorSources().
-- Returns: array of {type = "...", data = {...}}
function SourceManager:GetAllSources(itemID)
    if excludedDecorItems[itemID] then return {} end
    if not itemID then return {} end
    local cached = allSourcesCache[itemID]
    if cached then
        if not sourcesMemoStaleAt or time() <= sourcesMemoStaleAt then
            return cached
        end
        self:InvalidateSourcesMemo()
    end
    EnsureProvidersRegistered()

    local sources = {}

    -- Walk registered providers in priority order
    for _, name in ipairs(providerOrder) do
        local provider = sourceProviders[name]
        if provider and provider.getSources then
            local providerSources = provider.getSources(itemID)
            for _, source in ipairs(providerSources) do
                sources[#sources + 1] = source
            end
        end
    end

    -- Parsed sources fallback (gated, with composite dedup against static sources)
    if HA.Addon and HA.Addon.db and HA.Addon.db.profile.useParsedSources then
        if HA.SourceTextScanner then
            local parsed = HA.SourceTextScanner:GetParsedSource(itemID)
            if parsed and parsed.sources then
                -- Composite dedupe: sourceType + name + zone. A static row with
                -- no zone (quest, achievement, profession) matches any zone.
                local seen = {}
                for _, existing in ipairs(sources) do
                    local data = existing.data
                    local prefix = (existing.type or "") .. "|" .. (GetSourceDisplayName(existing.type, data) or "") .. "|"
                    seen[prefix .. (data and data.zone or "*")] = true
                    if data and data.altZone then
                        seen[prefix .. data.altZone] = true
                    end
                    if existing.type == "profession" and data and data.skillTier then
                        seen["profession|" .. data.skillTier .. "|*"] = true
                        if data.skillLevel then
                            seen["profession|" .. data.skillTier .. " (" .. tostring(data.skillLevel) .. ")|*"] = true
                        end
                    end
                end
                for _, s in ipairs(parsed.sources) do
                    local prefix = (s.sourceType or "") .. "|" .. (s.name or "") .. "|"
                    local key = prefix .. (s.zone or "")
                    local strippedPrefix = s.sourceType == "profession" and s.name
                        and ("profession|" .. (s.name:gsub("%s*%(%d+%)$", "")) .. "|")
                        or nil
                    if not seen[key] and not seen[prefix .. "*"]
                            and not (strippedPrefix and seen[strippedPrefix .. "*"])
                            and not IsUnconfirmedParsedVendor(itemID, s) then
                        seen[key] = true
                        sources[#sources + 1] = { type = s.sourceType, data = s, _isParsed = true }
                    end
                end
            end
        end
    end

    -- wholesale wipe-then-insert on cap overflow -- the entry the
    -- live caller below is about to receive survives the wipe, since
    -- InvalidateSourcesMemo resets the counter too and this insert lands as
    -- entry 1 of the new generation.
    if sourcesMemoCount >= SOURCES_MEMO_MAX_ENTRIES then
        self:InvalidateSourcesMemo()
    end
    allSourcesCache[itemID] = sources
    sourcesMemoCount = sourcesMemoCount + 1
    for i = 1, #sources do
        local staleAt = costStaleAtByRow[sources[i].data]
        if staleAt and (not sourcesMemoStaleAt or staleAt < sourcesMemoStaleAt) then
            sourcesMemoStaleAt = staleAt
        end
    end
    return sources
end

local function GetPlacedCount(itemID)
    if not itemID then return 0 end
    if C_HousingCatalog and C_HousingCatalog.GetCatalogEntryInfoByItem then
        local itemLink = "item:" .. tostring(itemID)
        local success, info = pcall(C_HousingCatalog.GetCatalogEntryInfoByItem, itemLink, true)
        if success and info then
            return info.totalNumPlaced or 0
        end
    end
    return 0
end

function SourceManager:GetPlacedCountForItem(itemID)
    return GetPlacedCount(itemID)
end

-- Passed as parsedSource by GetVendorSources: the parsed source of one item,
-- fetched the first time a vendor's cost needs it and at most once for the
-- item, whether or not there is one. Most costs are decided without it.
local lazyParsedSource = { itemID = nil, fetched = false, value = nil }

-- parsedSource, when given, is a pre-fetched HA.SourceTextScanner:GetParsedSource(itemID)
-- result (the same table for every vendor of one item, so a caller
-- looping vendors can fetch it once instead of once per vendor), or
-- lazyParsedSource.
local function GetParsedVendorCost(itemID, vendor, parsedSource)
    if not itemID or not vendor or not HA.SourceTextScanner then return nil end
    local parsed
    if parsedSource == lazyParsedSource and lazyParsedSource.itemID == itemID then
        if not lazyParsedSource.fetched then
            lazyParsedSource.fetched = true
            lazyParsedSource.value = HA.SourceTextScanner:GetParsedSource(itemID)
        end
        parsed = lazyParsedSource.value
    else
        if parsedSource == lazyParsedSource then parsedSource = nil end
        parsed = parsedSource or HA.SourceTextScanner:GetParsedSource(itemID)
    end
    if not parsed or not parsed.sources or not parsed.lastParsed then return nil end

    for _, source in ipairs(parsed.sources) do
        if source.sourceType == "vendor" and source.cost
                and source.name == vendor.name then
            return {
                cost = source.cost,
                lastParsed = parsed.lastParsed,
            }
        end
    end
    return nil
end

-- parsedSource: optional pre-fetched parsed-source table (see GetParsedVendorCost).
function SourceManager:GetVendorItemCost(
        itemID, vendor, scannedCost, scannedCostKnown, staticCost, staticCostKnown, scannedAt, parsedSource)
    if not HA.VendorData or not HA.VendorData.ResolveVendorItemCost then
        return nil, nil
    end

    -- A whole-set pair (alternatives, a shipped cost status or retained cost
    -- evidence) is decided by its set state, never by a precomputed scanned
    -- or static cost and never by source text. O(1) index read.
    local costState = HA.VendorData.GetCostSetState and HA.VendorData:GetCostSetState(vendor, itemID)
    if costState then
        return HA.VendorData:ResolveCostSetState(costState)
    end

    if not scannedCostKnown then
        local scannedStatus
        scannedCost, scannedAt, scannedStatus = HA.VendorData:GetScannedItemCost(vendor, itemID)
        if scannedStatus == "unresolved" then
            return nil, "legacy", scannedStatus
        end
        scannedCostKnown = true
    end

    -- a shipped cost outranks source text, so fetch it before deciding
    -- on the source-text lookup. A scanned cost outranks both; skip the fetch
    -- when one exists.
    if not staticCostKnown and not scannedCost then
        staticCost = HA.VendorData:GetStaticItemCost(vendor, itemID)
        staticCostKnown = true
    end

    -- Until when this answer holds if nothing but the clock changes (nil: age
    -- cannot change it). Read before the cost is resolved: if the scan goes
    -- stale between the two, the caller gets a moment already past and asks
    -- again, rather than keeping the older price with no limit.
    local staleAt = HA.VendorData.GetScannedCostStaleTime
        and HA.VendorData:GetScannedCostStaleTime(scannedCost, scannedAt) or nil

    -- the source-text lookup only ever changes the outcome when a
    -- stale, gold-only scanned cost might lose to a cheaper newer source-text
    -- price (ResolveVendorItemCost's sourceText-discount branch) or when there
    -- is neither a scanned nor a shipped cost. Skip it whenever one already wins.
    local sourceText = nil
    if not HA.VendorData:CanSkipSourceTextLookup(scannedCost, scannedAt, staticCost) then
        sourceText = GetParsedVendorCost(itemID, vendor, parsedSource)
    end

    local cost, provenance, status = HA.VendorData:ResolveVendorItemCost(
        vendor, itemID, sourceText, scannedCost,
        scannedCostKnown, staticCost, staticCostKnown, scannedAt)
    return cost, provenance, status, staleAt
end

-- parsedSource: optional pre-fetched parsed-source table, threaded through to
-- GetVendorItemCost (see GetVendorSources, which hoists this per item).
local function BuildVendorSourceData(itemID, vendor, parsedSource)
    if not vendor then return nil end

    local cost, costStatus, staleAt = nil, nil, nil
    if itemID and HA.SourceManager.GetVendorItemCost then
        local _
        cost, _, costStatus, staleAt = HA.SourceManager:GetVendorItemCost(
            itemID, vendor, nil, nil, nil, nil, nil, parsedSource)
    end

    local altMapID, altZone, altSubzone
    if HA.VendorData and HA.VendorData.GetOtherPosition then
        local otherMapID, _, _, otherZone, otherSubzone = HA.VendorData:GetOtherPosition(vendor)
        altMapID, altZone, altSubzone = otherMapID, otherZone, otherSubzone
    end

    local row = {
        vendor = vendor,
        npcID = vendor.npcID,
        name = vendor.name,
        vendorName = vendor.name,
        zone = vendor.zone,
        subzone = vendor.subzone,
        mapID = vendor.mapID,
        altMapID = altMapID,
        altZone = altZone,
        altSubzone = altSubzone,
        faction = vendor.faction,
        altFaction = vendor.altFaction,
        coords = vendor.coords or (vendor.x and vendor.y and {x = vendor.x, y = vendor.y}),
        cost = cost,
        costStatus = costStatus,
    }
    if staleAt then
        costStaleAtByRow[row] = staleAt
    end
    return row
end

-- The vendor source record for a vendor; itemID is optional and only prices the item.
function SourceManager:BuildVendorSource(itemID, vendor, parsedSource)
    return BuildVendorSourceData(itemID, vendor, parsedSource)
end

-- Helper: Get vendor source from VendorData
function SourceManager:GetVendorSource(itemID)
    if not HA.VendorData or not HA.VendorData.GetClosestVendorForItem then
        return nil
    end

    local vendor = HA.VendorData:GetClosestVendorForItem(itemID)
    return BuildVendorSourceData(itemID, vendor)
end

-- Get ALL vendor sources for an item (not just the closest).
-- Holiday vendors are listed all year: one out of season follows the vendors selling now, and
-- IsSourceAvailableNow reads it as not available.
-- Returns array of {type = "vendor", data = {...}} entries.
function SourceManager:GetVendorSources(itemID)
    local VD = HA.VendorData
    if not itemID or not VD or not VD.GetVendorsForItem then
        return EMPTY_SOURCES
    end

    local vendors = VD:GetVendorsForItem(itemID) or EMPTY_SOURCES
    local holiday = VD:GetHolidayVendorsForItem(itemID)
    if #vendors == 0 and not holiday then
        return EMPTY_SOURCES
    end

    -- The parsed source is the same for every vendor of the item, and most
    -- costs never read it: fetch it on first need, once for the item.
    local parsedSource = lazyParsedSource
    parsedSource.itemID = itemID
    parsedSource.fetched = false
    parsedSource.value = nil

    local sources, listed = {}, {}
    local function Add(vendor)
        local vendorData = BuildVendorSourceData(itemID, vendor, parsedSource)
        if vendorData then
            sources[#sources + 1] = { type = "vendor", data = vendorData }
        end
    end
    -- The vendors this character can use come first, so the first vendor named is never a twin for the other
    -- faction while its own is listed.
    local CanUse = HA.VendorPredicates.CanUseVendor
    for pass = 1, 2 do
        for _, vendor in ipairs(vendors) do
            if CanUse(vendor) == (pass == 1) then
                listed[vendor.npcID] = true
                Add(vendor)
            end
        end
    end
    -- VendorData:ListedSellerIDs repeats this tail; change both together.
    for _, npcID in ipairs(holiday or EMPTY_SOURCES) do
        if not listed[npcID] and VD:IsHolidayVendorHidden(npcID) then
            listed[npcID] = true
            Add(VD:GetVendorAnySeason(npcID))
        end
    end

    parsedSource.itemID = nil
    parsedSource.value = nil

    return sources
end

-- True when every source of the item is a vendor this character can use at none of its positions; false for an
-- item with no source.
function SourceManager:IsOtherFactionOnly(itemID)
    local sources = self:GetAllSources(itemID)
    if not sources[1] then return false end
    local CanUse = HA.VendorPredicates.CanUseVendor
    for _, source in ipairs(sources) do
        local vendor = source.type == "vendor" and source.data and source.data.vendor
        if not vendor or CanUse(vendor) then return false end
    end
    return true
end

-- Helper: Get best parsed source for an item (from SourceTextScanner)
function SourceManager:GetParsedSource(itemID)
    if excludedDecorItems[itemID] then return nil end
    if not HA.SourceTextScanner then return nil end
    local parsed = HA.SourceTextScanner:GetParsedSource(itemID)
    if not parsed or not parsed.sources or #parsed.sources == 0 then return nil end

    local priorityOrder = { vendor = 1, quest = 2, achievement = 3, profession = 4, event = 5, drop = 6 }
    local best, bestP = nil, 999
    for _, s in ipairs(parsed.sources) do
        local p = priorityOrder[s.sourceType] or 6
        if p < bestP and not IsUnconfirmedParsedVendor(itemID, s) then bestP = p; best = s end
    end
    if best then
        return { type = best.sourceType, data = best, _isParsed = true }
    end
    return nil
end

-------------------------------------------------------------------------------
-- Requirements Lookup
-------------------------------------------------------------------------------

-- Try to convert a raw-text requirement into a structured reputation requirement.
-- Handles two formats from Blizzard's Housing Catalog requirement text:
--   Renown:     "Requires Renown Rank 15 with the Silvermoon Court."
--   Friendship: "Requires the Socialite rank or above with the Blood Knights of Silvermoon"
-- Returns structured {type="reputation", faction=..., standing=...} or nil.
local function parseRawRequirementText(text)
    if not text then return nil end

    -- Renown: "Requires Renown Rank 15 with the Silvermoon Court."
    -- (trailing period optional, "Rank"/"rank" case-insensitive)
    local renownLevel, renownFaction = text:match("^Requires Renown [Rr]ank (%d+) with the (.+)$")
    if not renownLevel then
        renownLevel, renownFaction = text:match("^Requires Renown [Rr]ank (%d+) with (.+)$")
    end
    if renownLevel and renownFaction then
        renownFaction = renownFaction:gsub("%.$", "")  -- strip trailing period
        return { type = "reputation", faction = renownFaction, standing = "Renown " .. renownLevel }
    end

    -- Friendship: "Requires the Socialite rank or above with the Blood Knights of Silvermoon"
    local rank, faction = text:match("^Requires the (.+) rank or above with the (.+)$")
    if rank and faction then
        return { type = "reputation", faction = faction, standing = rank }
    end

    return nil
end

-- Normalize a requirement and check whether it has enough data to be actionable.
-- Returns the requirement to use, or nil when it is not actionable. An
-- unknown-type requirement with parseable text comes back as a structured
-- reputation requirement in a new table (every input field copied, type,
-- faction and standing set, text cleared); the input, which may be a shipped
-- row or saved data, is never written.
local function normalizeAndValidateRequirement(req)
    if not req or not req.type then return nil end
    if req.type == "reputation" and req.faction then return req end
    if req.type == "achievement" and (req.id or req.name) then return req end
    if req.type == "quest" and (req.id or req.ids or req.name) then return req end
    if req.type == "level" and req.level then return req end
    if req.type == "promotion" and req.name then return req end
    if req.type == "professionRank" and (req.profession or req.skillLineID) and req.rank then return req end
    if req.type == "unknown" and req.text then
        -- Try to parse raw text into structured reputation data
        local parsed = parseRawRequirementText(req.text)
        if parsed then
            local upgraded = {}
            for k, v in pairs(req) do upgraded[k] = v end
            upgraded.type = parsed.type
            upgraded.faction = parsed.faction
            upgraded.standing = parsed.standing
            upgraded.text = nil
            return upgraded
        end
        return req
    end
    return nil
end

local GetFactionIDByName
-- Forward-declared so GetRequirements can avoid memoizing unresolved reputation merges while empty.
local factionNameToID = nil

-- Name-only key for reputation requirements, used as a fallback dedupe key when a
-- confirmed row carries factionID but its faction name is absent from LEGACY_FACTION_NAME_TO_ID
-- and C_MajorFactions.
local function getRequirementNameKey(req)
    if req.type == "reputation" then
        return "reputation:" .. ((req.faction or ""):gsub("%.$", ""))
    end
    return nil
end

-- Deduplication key for a requirement. Higher-priority source's version wins
-- (first-seen kept; later duplicates with the same key are discarded).
local function getRequirementDedupeKey(req)
    if req.type == "reputation" then
        local factionID = req.factionID or GetFactionIDByName(req.faction)
        if factionID then
            return "reputation:id:" .. tostring(factionID)
        end
        -- Catalog text can end the faction name with a full stop; the same faction must still match.
        return "reputation:" .. ((req.faction or ""):gsub("%.$", ""))
    elseif req.type == "achievement" then
        return "achievement:" .. tostring(req.id or req.name or "")
    elseif req.type == "quest" then
        return "quest:" .. (QuestKey(req.id, req.ids) or tostring(req.name or ""))
    elseif req.type == "level" then
        return "level"
    elseif req.type == "promotion" then
        return "promotion:" .. (req.name or "")
    elseif req.type == "professionRank" then
        return "professionRank:" .. tostring(ResolveProfessionSkillLineID(req) or req.profession or "")
    elseif req.type == "unknown" then
        return "unknown:" .. (req.text or "")
    end
    return nil -- unrecognized type: no dedup (always added)
end

-- Get acquisition requirements for an item, optionally scoped to a vendor.
-- Collects from prerequisite sources (higher priority wins on duplicates):
--   1. Blizzard-confirmed vendor prerequisites: PrerequisiteSources[offerKey] / PrerequisiteSources[itemID]
--   2. Vendor-specific: scannedVendors[npcID].items[i].requirements (tooltip scraping)
--   3. Item-level: CatalogStore:GetRequirements(itemID)
--   4. Parsed sourceText: CatalogStore:Get(itemID).sources[].faction/standing
-- Note: AchievementSources and QuestSources are acquisition paths (the item IS
-- the reward), not vendor prerequisites — they render as peer sources via
-- GetAllSources(), not as "Requires:" lines.
-- Deduplicates by type + identifying key (faction ID with name fallback, achievement ID, quest ID).
-- NOT gated by useParsedSources — requirements are always surfaced.
-- Returns: array of requirement tables, or nil if none found. The array is
-- memoized and shared between callers: read it, never change it.
-- Friendship sub-faction rank order (Midnight Silvermoon Court + Pandaria Tillers).
-- Used by GetRequirements (standing upgrade), EvaluateRequirementMetLive,
-- GetRequirementProgress, and Tooltips.lua.
local FRIENDSHIP_RANK_ORDER = {
    -- Midnight: Silvermoon Court sub-factions
    ["Interloper"] = 1, ["Guest"] = 2, ["Socialite"] = 3,
    ["Trendsetter"] = 4, ["Host"] = 5, ["Luminary"] = 6,
    -- Mists of Pandaria: The Tillers friendships
    ["Stranger"] = 1, ["Acquaintance"] = 2, ["Buddy"] = 3,
    ["Friend"] = 4, ["Good Friend"] = 5, ["Best Friend"] = 6,
}
SourceManager.FRIENDSHIP_RANK_ORDER = FRIENDSHIP_RANK_ORDER

function SourceManager:GetRequirements(itemID, npcID)
    if not itemID then return nil end

    local vendorKey = npcID or NO_VENDOR
    local byVendor = requirementsCache[itemID]
    local cached = byVendor and byVendor[vendorKey]
    if cached then
        if cached == NO_REQUIREMENTS then return nil end
        return cached
    end

    local merged = {}
    local seen = {}
    local hasUnresolvedReputation = false

    local function addReq(req)
        req = normalizeAndValidateRequirement(req)
        if not req then return end
        local key = getRequirementDedupeKey(req)
        local altKey = getRequirementNameKey(req)
        if altKey == key then
            if req.type == "reputation" then
                hasUnresolvedReputation = true
            end
            altKey = nil
        end
        if key or altKey then
            local existingIdx = (key and seen[key]) or (altKey and seen[altKey])
            if existingIdx then
                if key then seen[key] = existingIdx end
                if altKey then seen[altKey] = existingIdx end
                -- Backfill locale-neutral IDs from lower-priority rows (e.g. PrerequisiteSources)
                -- when a higher-priority source lacked them.
                -- Shallow-copy so shipped or saved tables are never mutated in place.
                local kept = merged[existingIdx]
                local upgradeFriendship = kept and req.type == "reputation"
                    and not FRIENDSHIP_RANK_ORDER[kept.standing]
                    and FRIENDSHIP_RANK_ORDER[req.standing]
                if kept and req.type == "reputation"
                        and ((req.factionID and not kept.factionID)
                            or (req.renownLevel and not kept.renownLevel)
                            or upgradeFriendship) then
                    local enriched = {}
                    for k, v in pairs(kept) do enriched[k] = v end
                    if req.factionID and not enriched.factionID then
                        enriched.factionID = req.factionID
                    end
                    if upgradeFriendship then
                        enriched.standing = req.standing
                    end
                    -- Only backfill renownLevel when kept has no conflicting renown standing text;
                    -- otherwise EvaluateRequirementMetLive and GetRequirementProgress would disagree.
                    if req.renownLevel and not enriched.renownLevel then
                        local keptRenown = enriched.standing and tonumber(enriched.standing:match("^[Rr]enown%s+(%d+)$"))
                        if not enriched.standing or keptRenown == req.renownLevel then
                            enriched.renownLevel = req.renownLevel
                        end
                    end
                    merged[existingIdx] = enriched
                end
                if kept and req.type == "reputation" and not upgradeFriendship
                        and kept.standing and req.standing and kept.standing ~= req.standing and HA.Addon then
                    HA.Addon:Debug(("SourceManager: requirement standing mismatch for item %d (%s): kept %q, ignored %q")
                        :format(itemID, tostring(kept.faction or kept.factionID), tostring(kept.standing),
                            tostring(req.standing)))
                end
                return
            end
            table.insert(merged, req)
            local idx = #merged
            if key then seen[key] = idx end
            if altKey then seen[altKey] = idx end
            return
        end
        table.insert(merged, req)
    end

    local function addReqs(reqs)
        if not reqs then return end
        -- Safety: if source returned a single requirement object instead of
        -- an array, wrap it. A single object has a .type field directly.
        if reqs.type then
            addReq(reqs)
            return
        end
        for _, req in ipairs(reqs) do
            addReq(req)
        end
    end

    -- Priority 1: Blizzard-confirmed vendor prerequisites — offerKey (npcID:itemID) takes precedence
    -- over bare itemID, so a vendor-specific entry overrides a global one for the same item.
    if HA.PrerequisiteSources then
        local offerKey = npcID and (tostring(npcID) .. ":" .. tostring(itemID)) or nil
        if offerKey and HA.PrerequisiteSources[offerKey] then
            addReqs(HA.PrerequisiteSources[offerKey])
        elseif HA.PrerequisiteSources[itemID] then
            addReqs(HA.PrerequisiteSources[itemID])
        end
    end

    -- Priority 2: Vendor-specific requirements from scanned data
    if npcID and HA.VendorData and HA.VendorData.GetScannedVendorItems then
        local items = HA.VendorData:GetScannedVendorItems(npcID, itemID)
        if items then
            for _, item in ipairs(items) do
                addReqs(item.requirements)
            end
        end
    end

    -- Priority 3: Item-level from CatalogStore
    if HA.CatalogStore then
        addReqs(HA.CatalogStore:GetRequirements(itemID))
    end

    -- Priority 4: Faction/standing from parsed sourceText (no vendor visit needed)
    -- catalogItems is the single owner of parsed sources now
    -- (CatalogStore:SetSources) — read record.sources directly instead of
    -- db.global.parsedSources, which stores only a change-detection stamp.
    -- Same data, same shape; only the storage location moved.
    if HA.CatalogStore and HA.CatalogStore.Get then
        local record = HA.CatalogStore:Get(itemID)
        if record and record.sources then
            for _, source in ipairs(record.sources) do
                if source.faction and source.standing then
                    addReq({
                        type = "reputation",
                        faction = source.faction,
                        standing = source.standing,
                    })
                end
            end
        end
    end

    -- AchievementSources and QuestSources are acquisition paths (the item IS the
    -- reward), not vendor prerequisites. They are rendered as peer sources via
    -- GetAllSources(), not as "Requires:" lines. Vendor prerequisites are covered
    -- by PrerequisiteSources (priority 1) which is generated from the Blizzard web API.

    local result = #merged > 0 and merged or nil
    if hasUnresolvedReputation and not factionNameToID
            and C_MajorFactions and C_MajorFactions.GetMajorFactionIDs then
        return result
    end
    if requirementsCacheCount >= REQUIREMENTS_CACHE_MAX_ENTRIES then
        self:InvalidateRequirementsCache()
        byVendor = nil
    end
    if not byVendor then
        byVendor = {}
        requirementsCache[itemID] = byVendor
    end
    byVendor[vendorKey] = result or NO_REQUIREMENTS
    requirementsCacheCount = requirementsCacheCount + 1
    return result
end

-- Presentation only. A bare item prerequisite may be overridden on one offer.
-- Keep it item-wide only when every seller still has it at the same level or rank.
local function DisplayKey(req)
    local key = getRequirementDedupeKey(req)
    if not key then return req end
    return key .. ":" .. tostring(req.standing or req.rank or req.level or "")
end

function SourceManager:GetDisplayRequirements(itemID, sources)
    local base = self:GetRequirements(itemID) or NO_REQUIREMENTS
    local shared, seen, sellers = {}, {}, {}
    for _, req in ipairs(base) do shared[DisplayKey(req)] = true end
    for _, source in ipairs(sources) do
        local d = source.type == "vendor" and source.data
        if d and d.npcID and not seen[d.npcID] then
            seen[d.npcID] = true
            local reqs = self:GetRequirements(itemID, d.npcID) or NO_REQUIREMENTS
            sellers[#sellers + 1] = { data = d, reqs = reqs }
            if next(shared) then
                local here = {}
                for _, req in ipairs(reqs) do here[DisplayKey(req)] = true end
                for key in pairs(shared) do
                    if not here[key] then shared[key] = nil end
                end
            end
        end
    end
    if not sellers[1] then return base end
    local rows, labels = {}, {}
    for _, req in ipairs(base) do
        if shared[DisplayKey(req)] then rows[#rows + 1] = req end
    end
    for _, seller in ipairs(sellers) do
        local d = seller.data
        local name
        for _, req in ipairs(seller.reqs) do
            if not shared[DisplayKey(req)] then
                name = name or d.vendor and HA.VendorData:GetVendorName(d.vendor) or d.name or d.vendorName or L["Unknown Vendor"]
                rows[#rows + 1] = req
                labels[#rows] = name
            end
        end
    end
    return rows, labels
end

-- Wipe the GetRequirements memo (see requirementsCache above).
function SourceManager:InvalidateRequirementsCache()
    requirementsCache = {}
    requirementsCacheCount = 0
end

-- FRIENDSHIP_RANK_ORDER is defined above SourceManager:GetRequirements.

-- static factionID table for ordinary (Hated->Exalted) reputation
-- factions that PrerequisiteSources' reputation requirements name but do not
-- carry a factionID for. These IDs are Blizzard-permanent, so there is
-- nothing here to invalidate or rebuild.
--
-- Deliberately excludes any faction whose ID isn't confirmed: a wrong ID
-- here would misattribute a DIFFERENT faction's standing rather than fail
-- closed, so an unconfirmed name is left OUT on purpose and resolves
-- through the miss-log below instead of silently.
local LEGACY_FACTION_NAME_TO_ID = {
    ["Ironforge"] = 47,
    ["Stormwind"] = 72,
    ["Gilneas"] = 1134,
    ["Wildhammer Clan"] = 1174,
    ["Highmountain Tribe"] = 1828,
    ["Arakkoa Outcasts"] = 1515,
    ["Order of the Cloud Serpent"] = 1271,
    ["Proudmoore Admiralty"] = 2160,
    ["Zandalari Empire"] = 2103,
    ["Talanji's Expedition"] = 2156,
    ["The Honorbound"] = 2157,
    ["Steamwheedle Cartel"] = 2677,
    ["Bilgewater Cartel"] = 1133,
    ["Council of Exarchs"] = 1731,
    ["Storm's Wake"] = 2162,
    ["The Nightfallen"] = 1859,
    ["Dreamweavers"] = 1883,
    ["Tranquillien"] = 922,
    ["Laughing Skull Orcs"] = 1708,
    ["The Lorewalkers"] = 1345,
    ["Rustbolt Resistance"] = 2391,
    ["Darkfuse Solutions"] = 2669,
    ["Venture Company"] = 2671,
    ["Blackwater Cartel"] = 2675,
    ["Sha'tari Defense"] = 1710,
    ["Slayer's Duellum"] = 2770,
    ["Tina Mudclaw"] = 1280,
    ["Ella"] = 1275,
    ["Farmer Fung"] = 1283,
    ["Jogu the Drunk"] = 1273,
    ["Dragonscale Expedition"] = 2507,
    ["Valdrakken Accord"] = 2510,
    ["Magisters"] = 2711,
    ["Blood Knights"] = 2712,
    ["Farstriders"] = 2713,
    ["Shades of the Row"] = 2714,
}

-- Lazy-built cache: faction name → factionID, for Mainline's renown-tracked
-- major factions only (populated on first use). A couple of major-faction
-- PrerequisiteSources entries have no factionID of their own either, so
-- this cache is still the only resolution path for those. Unlike
-- LEGACY_FACTION_NAME_TO_ID above, this table's keys come from a live,
-- locale-translated API call, which is the same pattern the comment
-- (below) forbids for new code — pre-existing, not introduced with the static table.
-- (Declared above GetRequirements so both functions share the same upvalue.)

-- names already logged as an unresolved miss this session, so a
-- requirement re-evaluated every UPDATE_FACTION (baseline verify-then-skip,
-- see RunFactionVerifyThenInvalidate below) logs once instead of per fire.
local loggedFactionMisses = {}

-- Build faction name→ID cache from Mainline major factions.
GetFactionIDByName = function(name)
    if not name then return nil end

    local map = factionNameToID
    if not map then
        map = {}
        if C_MajorFactions and C_MajorFactions.GetMajorFactionIDs then
            for _, factionID in ipairs(C_MajorFactions.GetMajorFactionIDs()) do
                local data = C_MajorFactions.GetMajorFactionData(factionID)
                if data and data.name then
                    map[data.name] = factionID
                end
            end
        end
        if next(map) then
            factionNameToID = map
        end
    end

    -- Normalize: strip trailing period (SavedVariables may have "Silvermoon Court."
    -- from in-place mutation of scanned requirement text).
    local cleaned = name:gsub("%.$", "")

    -- static table checked first — its keys are locale-neutral,
    -- unlike factionNameToID's (see that table's comment above), so it
    -- resolves deterministically regardless of client language.
    local id = LEGACY_FACTION_NAME_TO_ID[cleaned] or map[cleaned]
    if id then return id end

    -- Fallback: strip " of <Location>" suffix and retry.
    -- Blizzard vendor tooltips append location context to faction names
    -- (e.g., "Blood Knights of Silvermoon" → API name "Blood Knights").
    local baseName = cleaned:match("^(.+) of .+$")
    if baseName then
        id = LEGACY_FACTION_NAME_TO_ID[baseName] or map[baseName]
        if id then return id end
    end

    -- make an unresolved name observable instead of a silent nil —
    -- a miss here means every reputation-gated item for this faction renders
    -- as locked regardless of the player's actual standing. One-shot per
    -- name: this runs on the same UPDATE_FACTION-driven re-evaluation path
    -- as every other reputation requirement (CountChangedRequirementVerdicts
    -- below), so an unresolvable name would otherwise log every fire.
    if HA.Addon and not loggedFactionMisses[cleaned] then
        loggedFactionMisses[cleaned] = true
        HA.Addon:Debug(("SourceManager: faction cache miss for %q"):format(cleaned))
    end

    return nil
end

-- locale-neutral identity resolution for an achievement-type
-- requirement. req.id when present (the availability path always populates
-- it); otherwise resolve the name through HA.AchievementSources. Both sides
-- of that name comparison are Homestead's own English data
-- (PrerequisiteSources' req.name vs AchievementSources' achievementName), so
-- it is locale-neutral by construction — a live GetAchievementInfo name is
-- locale-translated and must NEVER enter this resolution (an earlier draft
-- compared one against our English data, which
-- silently missed every name-only requirement on non-English clients). Same
-- prefer-the-locale-neutral-identity discipline as
-- ResolveProfessionSkillLineID / PlayerHasProfession above. A name absent
-- from AchievementSources resolves nil — such a requirement also evaluates
-- nil live (see the achievement branch below), so its verdict can never
-- flip and callers may safely skip it.
local function ResolveAchievementID(req)
    if req.id then return req.id end
    if req.name and HA.AchievementSources then
        for _, src in pairs(HA.AchievementSources) do
            if src.achievementName == req.name then
                return src.achievementID
            end
        end
    end
    return nil
end

-- Live evaluation of a single requirement — unchanged logic, renamed from
-- the old IsRequirementMet so the cache wrapper below can sit in
-- front of it without touching any of this branch logic.
-- Returns: true (met), false (unmet), nil (cannot determine)
function SourceManager:EvaluateRequirementMetLive(req)
    if not req or not req.type then return nil end

    if req.type == "reputation" then
        -- Integer fast-path: when factionID is pre-populated, skip name→ID resolution
        -- and the standing string-parse entirely. Uses C_MajorFactions.GetMajorFactionData
        -- (returns current renownLevel for the player) — called at runtime only.
        if type(req.factionID) == "number" and C_MajorFactions and C_MajorFactions.GetMajorFactionData then
            local factionData = C_MajorFactions.GetMajorFactionData(req.factionID)
            if factionData and type(req.renownLevel) == "number" then
                return (factionData.renownLevel or 0) >= req.renownLevel
            end
        end

        if req.faction and req.standing then
            -- prefer the pre-resolved ID when the data has one (same
            -- precedent as BuildRequirementCacheKey's req.factionID or
            -- req.faction below) rather than re-deriving it from the name.
            local factionID = req.factionID or GetFactionIDByName(req.faction)
            if not factionID then return nil end

            -- Check for renown-style standing (e.g., "Renown 12")
            local renownLevel = req.standing:match("^[Rr]enown%s+(%d+)$")
            if renownLevel then
                renownLevel = tonumber(renownLevel)
                if C_MajorFactions and C_MajorFactions.GetMajorFactionData then
                    local majorData = C_MajorFactions.GetMajorFactionData(factionID)
                    if majorData and majorData.renownLevel then
                        return majorData.renownLevel >= renownLevel
                    end
                end
                return nil  -- Cannot determine renown
            end

            -- Friendship sub-faction standings (Midnight: Silvermoon Court sub-factions).
            -- C_GossipInfo.GetFriendshipReputation returns the localized rank NAME in .reaction,
            -- whereas C_GossipInfo.GetFriendshipReputationRanks returns the locale-neutral numeric .currentLevel.
            if FRIENDSHIP_RANK_ORDER[req.standing] then
                if C_GossipInfo and C_GossipInfo.GetFriendshipReputation then
                    local info = C_GossipInfo.GetFriendshipReputation(factionID)
                    if info and info.friendshipFactionID and info.friendshipFactionID > 0 then
                        local rankInfo = C_GossipInfo.GetFriendshipReputationRanks
                            and C_GossipInfo.GetFriendshipReputationRanks(info.friendshipFactionID or factionID)
                        local currentRank = (rankInfo and type(rankInfo.currentLevel) == "number" and rankInfo.currentLevel)
                            or FRIENDSHIP_RANK_ORDER[info.reaction]
                        local requiredRank = FRIENDSHIP_RANK_ORDER[req.standing]
                        if currentRank and requiredRank then
                            return currentRank >= requiredRank
                        end
                    end
                end
                return nil
            end

            -- Traditional reputation standing (Hated → Exalted)
            if C_Reputation and C_Reputation.GetFactionDataByID then
                local factionData = C_Reputation.GetFactionDataByID(factionID)
                if factionData then
                    local standingOrder = {
                        ["Hated"] = 1, ["Hostile"] = 2, ["Unfriendly"] = 3, ["Neutral"] = 4,
                        ["Friendly"] = 5, ["Honored"] = 6, ["Revered"] = 7, ["Exalted"] = 8,
                    }
                    local requiredLevel = standingOrder[req.standing]
                    local currentLevel = factionData.reaction
                    if requiredLevel and currentLevel then
                        return currentLevel >= requiredLevel
                    end
                end
            end
        end
        return nil  -- Cannot determine

    elseif req.type == "level" then
        if req.level and UnitLevel then
            return UnitLevel("player") >= req.level
        end
        return nil

    elseif req.type == "achievement" then
        local achID = ResolveAchievementID(req)
        if achID and GetAchievementInfo then
            local _, _, _, completed = GetAchievementInfo(achID)
            return completed
        end
        return nil

    elseif req.type == "quest" then
        local met = AnyQuest(req.id, req.ids, C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted)
        if not met and req.orActive and AnyQuest(req.id, req.ids, C_QuestLog and C_QuestLog.IsOnQuest) then
            return true
        end
        return met

    elseif req.type == "professionRank" then
        if (not req.profession and not req.skillLineID) or not req.rank then return nil end
        local requiredSkillLine = ResolveProfessionSkillLineID(req)
        if GetProfessions and GetProfessionInfo then
            -- GetProfessions() returns FIVE fixed positional slots (primary1,
            -- primary2, archaeology, fishing, cooking) with nil for an empty slot —
            -- archaeology is empty on virtually every character, so packing the
            -- returns into a table and ipairs()-ing it silently dropped fishing and
            -- cooking (ipairs stops at the first nil hole). Same bug class
            -- already fixed in BuildProfessionFingerprint (below) — visit all five
            -- slots positionally instead.
            local prof1, prof2, archaeology, fishing, cooking = GetProfessions()
            local slots = { prof1, prof2, archaeology, fishing, cooking }
            for i = 1, 5 do
                local profIndex = slots[i]
                if profIndex then
                    local name, _, skillLevel, _, _, _, skillLine = GetProfessionInfo(profIndex)
                    if (requiredSkillLine and skillLine == requiredSkillLine)
                            or (not requiredSkillLine and name == req.profession) then
                        return (skillLevel or 0) >= req.rank
                    end
                end
            end
        end
        return nil  -- Player doesn't have this profession, or API unavailable

    elseif req.type == "promotion" then
        -- Not a per-player fact: reflects whether the promotion is still live.
        -- EvaluateRequirementAvailability does NOT consult this for counting
        -- purposes (promotion items are unobtainable-for-counts
        -- whether live or expired). This exists for generic callers/tooltips
        -- that want live-vs-expired as a met/unmet signal.
        return not self:IsPromotionExpired(req)
    end

    return nil  -- Unknown requirement type
end

-- requirement identity for the shared met/unmet cache. Narrow by
-- design — includes exactly the fields that participate in that req type's
-- met/unmet decision, so two rows with different thresholds (e.g. different
-- required renown levels for the same faction) never collide on one key.
-- "promotion" is intentionally excluded: it already has its own day-stamped
-- cache (promotionExpiredCache / IsPromotionExpired) with its own freshness
-- rule, and must stay on that layer, not this one. Unknown types and
-- requirements missing an identity field return nil (never cached).
local function BuildRequirementCacheKey(req)
    local reqType = req.type

    if reqType == "reputation" then
        local factionKey = req.factionID or req.faction
        local thresholdKey = req.renownLevel or req.standing
        if factionKey == nil or thresholdKey == nil then return nil end
        return "reputation:" .. tostring(factionKey) .. ":" .. tostring(thresholdKey)
    -- "level" is deliberately NOT cached: no registered
    -- invalidation event fires on a pure level-up, so a cached false would
    -- stick until an unrelated rep/quest/skill event — and UnitLevel("player")
    -- is a trivial C call, cheaper live than the key build + lookup.
    elseif reqType == "achievement" then
        local achievementKey = req.id or req.name
        if achievementKey == nil then return nil end
        return "achievement:" .. tostring(achievementKey)
    elseif reqType == "quest" then
        local questKey = QuestKey(req.id, req.ids)
        return questKey and "quest:" .. questKey .. (req.orActive and ":active" or "")
    elseif reqType == "professionRank" then
        local profKey = ResolveProfessionSkillLineID(req) or req.profession
        if profKey == nil or req.rank == nil then return nil end
        return "professionRank:" .. tostring(profKey) .. ":" .. tostring(req.rank)
    end

    return nil
end

-- verdict baseline for the verify-then-skip invalidation gate.
-- Maps cacheKey → {req, met}, recording the requirement table and the verdict
-- from the LAST live evaluation — including met == nil, which is recorded
-- here as nil even though requirementMetCache holds it as UNKNOWN_VERDICT (a
-- nil→determinate transition must still read as a change). Deliberately NEVER wiped by invalidation: it records what
-- consumers last actually saw, which is exactly the baseline a trigger event
-- must be compared against. Bounded by the number of distinct requirements
-- ever evaluated (same population requirementMetCache reaches when warm).
-- The stored req table is safe to re-evaluate later: the cache key encodes
-- every field the evaluation consumes for that type (BuildRequirementCacheKey
-- above), so two reqs sharing a key evaluate identically.
local requirementEvalBaseline = {}

-- Check if a specific requirement is met by the player.
-- cache-first wrapper around EvaluateRequirementMetLive. A nil
-- ("cannot determine") result is cached as UNKNOWN_VERDICT, so an unresolved
-- requirement is probed once per cache generation, like any other.
-- Returns: true (met), false (unmet), nil (cannot determine)
function SourceManager:IsRequirementMet(req)
    if not req or not req.type then return nil end

    local cacheKey = BuildRequirementCacheKey(req)
    if cacheKey then
        local cached = requirementMetCache[cacheKey]
        if cached ~= nil then
            if cached == UNKNOWN_VERDICT then return nil end
            return cached
        end
    end

    local met = self:EvaluateRequirementMetLive(req)

    if cacheKey then
        if met == nil then
            requirementMetCache[cacheKey] = UNKNOWN_VERDICT
        else
            requirementMetCache[cacheKey] = met
        end
        -- refresh the verify baseline on every live evaluation.
        local baseline = requirementEvalBaseline[cacheKey]
        if baseline then
            baseline.req = req
            baseline.met = met
        else
            requirementEvalBaseline[cacheKey] = { req = req, met = met }
        end
    end

    return met
end

-- Get detailed reputation progress for a requirement.
-- Returns: {met = bool|nil, currentText = string, requiredText = string,
--           isRenown = bool, factionName = string} or nil
function SourceManager:GetRequirementProgress(req)
    if not req or req.type ~= "reputation" then return nil end
    if not req.faction or not req.standing then return nil end

    -- prefer the pre-resolved ID, same precedent as
    -- EvaluateRequirementMetLive's reputation branch above.
    local factionID = req.factionID or GetFactionIDByName(req.faction)
    if not factionID then return nil end

    -- Renown-style standing (e.g., "Renown 12")
    local renownLevel = req.standing:match("^[Rr]enown%s+(%d+)$")
    if renownLevel then
        renownLevel = tonumber(renownLevel)
        if C_MajorFactions and C_MajorFactions.GetMajorFactionData then
            local majorData = C_MajorFactions.GetMajorFactionData(factionID)
            if majorData and majorData.renownLevel then
                return {
                    met = majorData.renownLevel >= renownLevel,
                    currentText = tostring(majorData.renownLevel),
                    requiredText = tostring(renownLevel),
                    isRenown = true,
                    factionName = req.faction,
                }
            end
        end
        return nil
    end

    -- Friendship sub-faction standings (Midnight: Silvermoon Court sub-factions).
    -- Uses C_GossipInfo.GetFriendshipReputationRanks for locale-neutral comparison
    -- and keeps info.reaction as the localized display text.
    if FRIENDSHIP_RANK_ORDER[req.standing] then
        if C_GossipInfo and C_GossipInfo.GetFriendshipReputation then
            local info = C_GossipInfo.GetFriendshipReputation(factionID)
            if info and info.friendshipFactionID and info.friendshipFactionID > 0 then
                local rankInfo = C_GossipInfo.GetFriendshipReputationRanks
                    and C_GossipInfo.GetFriendshipReputationRanks(info.friendshipFactionID or factionID)
                local currentRank = (rankInfo and type(rankInfo.currentLevel) == "number" and rankInfo.currentLevel)
                    or FRIENDSHIP_RANK_ORDER[info.reaction]
                local requiredRank = FRIENDSHIP_RANK_ORDER[req.standing]
                if currentRank and requiredRank then
                    return {
                        met = currentRank >= requiredRank,
                        currentText = info.reaction or "Unknown",
                        requiredText = req.standing,
                        isRenown = false,
                        factionName = req.faction,
                    }
                end
            end
        end
        return nil
    end

    -- Traditional reputation standing
    local standingNames = {
        [1] = "Hated", [2] = "Hostile", [3] = "Unfriendly", [4] = "Neutral",
        [5] = "Friendly", [6] = "Honored", [7] = "Revered", [8] = "Exalted",
    }
    local standingOrder = {
        ["Hated"] = 1, ["Hostile"] = 2, ["Unfriendly"] = 3, ["Neutral"] = 4,
        ["Friendly"] = 5, ["Honored"] = 6, ["Revered"] = 7, ["Exalted"] = 8,
    }

    if C_Reputation and C_Reputation.GetFactionDataByID then
        local factionData = C_Reputation.GetFactionDataByID(factionID)
        if factionData then
            local requiredLevel = standingOrder[req.standing]
            local currentLevel = factionData.reaction
            if requiredLevel and currentLevel then
                return {
                    met = currentLevel >= requiredLevel,
                    currentText = standingNames[currentLevel] or ("Rank " .. currentLevel),
                    requiredText = req.standing,
                    isRenown = false,
                    factionName = req.faction,
                }
            end
        end
    end

    return nil
end

-------------------------------------------------------------------------------
-- Availability Classification
-------------------------------------------------------------------------------

-- Translated text for one requirement. Shared by pin tallies, the side panel
-- and the Decor Browser.
function SourceManager:GetRequirementText(req)
    if not req then return nil end
    local t = req.type

    if t == "reputation" then
        local standing = req.standing or L["Required"] or "Required"
        -- Scanned factions can end in a period.
        local faction = (req.faction or L["Unknown faction"] or "Unknown faction"):gsub("%.$", "")
        -- Renown reads as the game's own vendor line does: "Renown Rank 18 with The Singularity".
        local rank = tonumber(standing:match("^Renown%s+(%d+)$"))
        if rank then
            return (L["Renown Rank %d with %s"] or "Renown Rank %d with %s"):format(rank, faction)
        end
        return (L["%s with %s"] or "%s with %s"):format(standing, faction)
    elseif t == "achievement" then
        return (L["Achievement: %s"] or "Achievement: %s"):format(req.name or L["Unknown"] or "Unknown")
    elseif t == "quest" then
        return (L["Quest: %s"] or "Quest: %s"):format(req.name or L["Unknown"] or "Unknown")
    elseif t == "level" and req.level then
        return (L["Level %s"] or "Level %s"):format(tostring(req.level))
    elseif t == "promotion" then
        if self:IsPromotionExpired(req) then return L["No longer obtainable"] or "No longer obtainable" end
        local name = req.name or L["Unknown Promotion"] or "Unknown Promotion"
        if req.endsAt then return (L["Promotion reward: %s, through %s"] or "Promotion reward: %s, through %s"):format(name, req.endsAt) end
        return (L["Promotion reward: %s"] or "Promotion reward: %s"):format(name)
    elseif t == "professionRank" then
        if req.profession and req.rank then
            return (L["Profession: %s rank %s"] or "Profession: %s rank %s"):format(tostring(req.profession), tostring(req.rank))
        end
        return L["Profession rank requirement"] or "Profession rank requirement"
    elseif t == "profession" then
        if req.profession then
            return (L["Profession: %s"] or "Profession: %s"):format(tostring(req.profession))
        end
        return L["Profession requirement"] or "Profession requirement"
    end

    return req.text or L["Other requirement"] or "Other requirement"
end

-------------------------------------------------------------------------------
-- Server-date helpers
--
-- Availability windows (promotion expiry) are compared against SERVER time,
-- never the local clock — matches CalendarDetector.lua's ScanTodaysHolidays
-- precedent (same C_DateAndTime API, same nil-guard shape).
-------------------------------------------------------------------------------

-- Memoized server-date stamp. This is called from BadgeCalculation's cache-key
-- construction on EVERY GetVendorStats call (including cache hits), so it must
-- not allocate on every call — a fresh calendar table + string.format per call
-- would land an unconditional allocation in the hottest stats path
-- Recompute is throttled off GetTime() (a cheap
-- monotonic read), NOT off the calendar API itself (that would be circular).
-- A stamp lagging an actual midnight rollover by up to ~60s is fine — the
-- day-stamped caches simply roll on the next recompute after that; no timers.
local serverDateStampCache = nil
local serverDateStampCacheTime = nil
local SERVER_DATE_STAMP_THROTTLE = 60  -- seconds

-- Returns "YYYY-MM-DD" for the current SERVER date, or nil if unavailable
-- (e.g. very early in load, or a future client removes the API).
-- Public so other modules (BadgeCalculation's cache keys) can day-stamp their
-- own availability-derived caches without duplicating the C_DateAndTime call.
function SourceManager:GetServerDateStamp()
    local now = GetTime and GetTime() or nil
    if now and serverDateStampCacheTime
            and (now - serverDateStampCacheTime) < SERVER_DATE_STAMP_THROTTLE then
        return serverDateStampCache
    end

    local today = C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime and C_DateAndTime.GetCurrentCalendarTime()
    local stamp = nil
    if today and today.year and today.month and today.monthDay then
        stamp = string.format("%04d-%02d-%02d", today.year, today.month, today.monthDay)
    end

    -- Cache the result (including nil, e.g. during a loading screen) so a
    -- transient unavailability doesn't force a recompute every call within
    -- the throttle window. Only advance serverDateStampCacheTime when we
    -- actually had a GetTime() reading to throttle against.
    serverDateStampCache = stamp
    if now then
        serverDateStampCacheTime = now
    end
    return stamp
end

-- Day-stamped cache: promotion name -> { dateStamp = "...", expired = bool }.
-- Rebuilt whenever the server date rolls over (key mismatch), so expiry takes
-- effect on the next evaluation after midnight without a timer.
local promotionExpiredCache = {}

-- Is this promotion requirement no longer obtainable?
-- True when endsAt has passed (string date compare works for zero-padded
-- YYYY-MM-DD) or the data explicitly marks available = false.
-- A promotion with no endsAt and available ~= false is treated as live.
function SourceManager:IsPromotionExpired(req)
    if not req or req.type ~= "promotion" then return false end
    if req.available == false then return true end
    if not req.endsAt then return false end

    local dateStamp = self:GetServerDateStamp()
    local cacheKey = (req.name or "") .. "|" .. req.endsAt
    local cached = promotionExpiredCache[cacheKey]
    if cached and cached.dateStamp == dateStamp then
        return cached.expired
    end

    local expired = dateStamp ~= nil and dateStamp > req.endsAt
    promotionExpiredCache[cacheKey] = { dateStamp = dateStamp, expired = expired }
    return expired
end

-- Append a blocker label to a list, deduplicating by string equality.
local function AppendUniqueBlockerLabel(labels, label)
    if not label then return labels end

    labels = labels or {}
    for _, existing in ipairs(labels) do
        if existing == label then
            return labels
        end
    end

    labels[#labels + 1] = label
    return labels
end

-- Classify an item's availability based on its requirements.
-- Returns: state, isUnverified, hasVerifiableRequirement, blockerLabels
--   state: "purchasable" or "locked"
--   isUnverified: true when all requirements are unknown type
--   hasVerifiableRequirement: true when at least one req has a known type
--   blockerLabels: array of human-readable strings (only when locked), or nil
local function EvaluateRequirementAvailability(reqs)
    if not reqs or #reqs == 0 then
        return "purchasable", false, false, nil
    end

    -- Promotion items are "unobtainable" for counting purposes whether the
    -- promotion is currently live or has expired:
    -- the addon cannot know which players participated in a live promo, so
    -- uncollected counts stay uniform; the tooltip is what differentiates
    -- live vs expired via Tooltips.lua's separate IsPromotionExpired check.
    -- This must be checked BEFORE the met/blocked loop below so an
    -- unowned promotion item never reads as "locked" (locked implies
    -- satisfiable later; a promotion never is, once gated).
    for _, req in ipairs(reqs) do
        if req.type == "promotion" then
            return "unobtainable", false, true, nil
        end
    end

    local hasVerifiableRequirement = false
    local blockerLabels, knownUnmet = nil, false
    for _, req in ipairs(reqs) do
        if req.type ~= "unknown" then
            hasVerifiableRequirement = true
        end

        local met = SourceManager:IsRequirementMet(req)
        if met ~= true then
            knownUnmet = knownUnmet or met == false
            blockerLabels = AppendUniqueBlockerLabel(blockerLabels, SourceManager:GetRequirementText(req))
        end
    end

    if blockerLabels then
        return "locked", false, hasVerifiableRequirement, blockerLabels, knownUnmet
    end

    return "purchasable", not hasVerifiableRequirement, hasVerifiableRequirement, nil
end

local function GetScannedVendorItem(itemID, npcID)
    if not itemID or not npcID then return nil end
    if not HA.VendorData or not HA.VendorData.GetScannedVendorItems then return nil end
    local items = HA.VendorData:GetScannedVendorItems(npcID, itemID)
    return items and items[1] or nil
end

-- Vendor-scoped availability: classifies an item in a specific vendor context.
-- skipOwnershipProbe: set by GetItemPresentation's aggregate/cache-only
-- contexts (badge/sidePanel/inventory) when they've already resolved
-- ownership as false via the cache moments earlier — skips the redundant
-- fresh probe below rather than re-checking a result already known (this was
-- the second of the "1-2 probes per item" per badge recount).
-- Standalone callers (tooltips, map pin hover, single-item panel lookups)
-- omit the arg and keep the duplicate ownership guard, since they call this
-- directly without a prior ownership check.
-- Returns: state, isUnverified, hasVerifiableRequirement, blockerLabels, requirementState
-- state is the answer a player is shown. requirementState is the same read before the faction rule, what the
-- requirements and the vendor make of the item: the badge counts read it, so an item only the other faction can get
-- still counts as locked while a requirement holds it back, whatever it is called on screen.
function SourceManager:GetVendorItemAvailabilityState(itemID, npcID, skipOwnershipProbe)
    if not itemID then return "unknown", false, false, nil end

    if not skipOwnershipProbe and HA.CatalogStore and HA.CatalogStore:IsOwnedFresh(itemID) then
        return "owned", false, false, nil
    end

    if not npcID then
        return "unknown", false, false, nil
    end

    local reqs = self:GetRequirements(itemID, npcID)
    local state, isUnverified, hasVerifiableRequirement, blockerLabels, knownUnmet = EvaluateRequirementAvailability(reqs)
    if state == "purchasable" then
        local scannedItem = GetScannedVendorItem(itemID, npcID)
        if scannedItem and scannedItem.isPurchasable == false then
            state, isUnverified, hasVerifiableRequirement, blockerLabels = "locked", false, false, { (L["Purchase gated"] or "Purchase gated") }
        elseif HA.VendorData and not HA.VendorData:IsVendorSellingNow(npcID) then
            -- A vendor that is listed but not selling now offers nothing to buy, so its ware never reads available.
            state = "notSelling"
        end
    end

    -- An item only the other faction can get reads so at each of its vendors, as it does with no vendor, whatever
    -- else holds it back. A promotion that can no longer be earned still wins, as it does with no vendor.
    if state ~= "unobtainable" and self:IsOtherFactionOnly(itemID) then
        return "otherFaction", isUnverified, hasVerifiableRequirement, blockerLabels, state, knownUnmet
    end

    return state, isUnverified, hasVerifiableRequirement, blockerLabels, state, knownUnmet
end

-- Generic availability: uses vendor scope when npcID is given, otherwise
-- falls back to source-level availability checks.
-- Returns: state, isUnverified, hasVerifiableRequirement, blockerLabels
function SourceManager:GetItemAvailabilityState(itemID, npcID)
    if not itemID then return "unknown", false, false, nil end

    if npcID then
        return self:GetVendorItemAvailabilityState(itemID, npcID)
    end

    if HA.CatalogStore and HA.CatalogStore:IsOwnedFresh(itemID) then
        return "owned", false, false, nil
    end

    -- the no-npcID (catalog) path never derived gated states
    -- because it doesn't call GetRequirements/EvaluateRequirementAvailability.
    -- PrerequisiteSources is itemID-keyed, so a promotion requirement can be
    -- consulted here without a vendor context — an expired promo must not
    -- glow "available" in the catalog while tooltips say otherwise.
    if HA.PrerequisiteSources and HA.PrerequisiteSources[itemID] then
        for _, req in ipairs(HA.PrerequisiteSources[itemID]) do
            if req.type == "promotion" then
                return "unobtainable", false, true, nil
            end
        end
    end

    if self:IsOtherFactionOnly(itemID) then
        return "otherFaction", false, false, nil
    end

    local best, offered = ScanSources(self, itemID, self:GetAllSources(itemID))
    return SourceState(self, itemID, best, offered), false, false, nil
end

-- Return a normalized presentation payload for UI and overlay consumers.
-- This does not determine ownership itself; ownership remains delegated to
-- CatalogStore:IsOwnedFresh(). Catalog render paths pass readOnly=true so they
-- do not write ownership state or fire events while Blizzard recycles frames.
function SourceManager:GetItemPresentation(itemID, options)
    if not itemID then return nil end

    if type(options) == "string" then
        options = { context = options }
    elseif type(options) ~= "table" then
        options = {}
    end

    local context = options.context or "standard"
    local npcID = options.npcID or options.vendorNpcID
    local sourceFilter = options.sourceFilter
    local isVendorContext = options.isVendorContext
    local readOnlyOwnership = options.readOnlyOwnership == true or context == "catalog"

    -- aggregate-render contexts (inventory-slot render, vendor
    -- badge recounts, the map side-panel item grid/search results) already
    -- know the itemID is a real, listed item — they don't need a fresh probe
    -- to *discover* ownership, cache-only IsOwned() is correct and sufficient.
    -- These contexts iterate every item on a vendor/bag in one pass, so a
    -- fresh byItem/byRecordID probe here is what caused the per-item Housing
    -- Catalog API bursts (bags, badge and map renders).
    -- This change adds "vendorMapPin" to the cache-only set, superseding the earlier
    -- "hover stays fresh" call for this context specifically — the new
    -- requirement cache above removes most of the per-hover cost, cache-only
    -- ownership removes the rest, and ownership still self-heals via the
    -- existing OWNERSHIP_UPDATED repaint (same as every other overlay/panel
    -- surface).
    -- "dropMapPin" (drop-pin tooltips and badge counters) belongs in
    -- the same set for the same reason: a grouped entrance pin hovers up to
    -- 9 items per pass and the badge builder walks the whole drop corpus
    -- after a cache flush — fresh per-item probes here are the same
    -- burst class all over again.
    local cacheOnlyOwnership = context == "inventory" or context == "badge"
        or context == "sidePanel" or context == "vendorMapPin"
        or context == "dropMapPin"
    local catalogStore = HA.CatalogStore
    local isOwned = false
    if cacheOnlyOwnership then
        if catalogStore and catalogStore.IsOwned then
            isOwned = catalogStore:IsOwned(itemID) == true
        end
    elseif catalogStore and catalogStore.IsOwnedFresh then
        isOwned = catalogStore:IsOwnedFresh(itemID, readOnlyOwnership) == true
    end

    -- resolved alongside ownership because it is the answer to the same
    -- question: whether isOwned means anything for this item. Decor resolves by
    -- itemID, and a mapped Room plan resolves through the curated RoomMapping;
    -- every other housing subclass (Dye, RoomCustomization,
    -- ExteriorCustomization, ServiceItem, unmapped Room plans) still returns
    -- IsOwned's hard `false` for reasons that have nothing to do with the
    -- player. Counting surfaces must leave these items out entirely rather than
    -- read that false as "not owned"; isOwned itself is left untouched so the
    -- display paths that already nil-check it are unaffected.
    -- Items the last trusted catalog scan found no entry for are left out the same way, unless owned.
    local isOwnershipExcluded = false
    if catalogStore and catalogStore.IsOwnershipUnreported then
        isOwnershipExcluded = catalogStore:IsOwnershipUnreported(itemID, isOwned) == true
    end
    local ownershipState = isOwned and "owned" or isOwnershipExcluded and "unknown" or "unowned"

    local availabilityState, requirementState
    local isUnverified = false
    local hasVerifiableRequirement = false
    local blockerLabels = nil

    local allSources = self:GetAllSources(itemID) or EMPTY_SOURCES
    local bestSource, offeredSource, requirementHeld = nil, nil, nil
    -- Aggregate-only contexts verified never to read bestSource, displaySource,
    -- primarySource, sourceType, or sourceBadgeAtlas off the returned presentation:
    -- badge recounts (BadgeCalculation), vendor/drop map-pin tooltips
    -- (VendorPinTooltips), inventory status, and housingDashboard.
    -- "sidePanel", "catalog", "merchant", and "standard" are explicitly excluded
    -- because they read displaySource/sourceBadgeAtlas.
    local isAggregateOnlyContext = context == "badge" or context == "vendorMapPin"
        or context == "dropMapPin" or context == "inventory"
        or context == "housingDashboard"
    local skipBestSourceProbe = (npcID ~= nil
        and (context == "badge" or context == "vendorMapPin"))
        or (isOwned and isAggregateOnlyContext)
    if not skipBestSourceProbe then
        bestSource, offeredSource, requirementHeld = ScanSources(self, itemID, allSources)
    end

    -- consult item-keyed PrerequisiteSources for a promotion
    -- requirement before falling back to source-based availability, so the
    -- non-vendor (catalog) path can't glow "available" on an unobtainable
    -- promo item. Mirrors GetItemAvailabilityState's no-npcID branch.
    local hasPromotionRequirement = false
    if not isOwned and not npcID and HA.PrerequisiteSources and HA.PrerequisiteSources[itemID] then
        for _, req in ipairs(HA.PrerequisiteSources[itemID]) do
            if req.type == "promotion" then
                hasPromotionRequirement = true
                break
            end
        end
    end

    if isOwned then
        availabilityState = "owned"
    elseif npcID then
        -- isOwned above is already resolved false for this itemID in EVERY
        -- context (cache-only in aggregate contexts, IsOwnedFresh otherwise —
        -- the same probe the guard would repeat), so the internal ownership
        -- guard is redundant on the presentation path unconditionally. The
        -- guard stays for standalone 2-arg callers (tooltips, fallbacks).
        availabilityState, isUnverified, hasVerifiableRequirement, blockerLabels, requirementState =
            self:GetVendorItemAvailabilityState(itemID, npcID, true)
    elseif hasPromotionRequirement then
        availabilityState = "unobtainable"
        hasVerifiableRequirement = true
    elseif self:IsOtherFactionOnly(itemID) then
        availabilityState = "otherFaction"
    else
        availabilityState = SourceState(self, itemID, bestSource, offeredSource)
    end
    local displaySources = allSources
    local normalizedFilter = self:NormalizeSourceFilter(sourceFilter)
    if normalizedFilter ~= "all" then
        displaySources = {}
        for _, source in ipairs(allSources) do
            local normalizedType = self:NormalizeSourceType(source.type) or source.type
            if normalizedType == normalizedFilter then
                displaySources[#displaySources + 1] = source
            end
        end
    end

    local needsDisplaySource = options.preferredSourceType ~= nil
        or options.preferredSourceData ~= nil
        or not isAggregateOnlyContext

    local primarySource, displaySource, sourceType = nil, nil, nil
    local sourceBadgeAtlas, primarySourceBadgeAtlas = nil, nil
    if needsDisplaySource then
        primarySource = self:GetSource(itemID)
        local preferredSource = nil
        local desiredType = options.preferredSourceType
        if desiredType then
            desiredType = self:NormalizeSourceType(desiredType) or desiredType
        end

        if options.preferredSourceData then
            for _, source in ipairs(displaySources) do
                if source.data == options.preferredSourceData then
                    preferredSource = source
                    break
                end
            end
        end

        if not preferredSource and desiredType then
            for _, source in ipairs(displaySources) do
                local normalizedType = self:NormalizeSourceType(source.type) or source.type
                if normalizedType == desiredType then
                    preferredSource = source
                    break
                end
            end
        end

        if normalizedFilter ~= "all" then
            displaySource = preferredSource or displaySources[1]
        else
            displaySource = preferredSource or bestSource or primarySource or displaySources[1]
        end
        sourceType = displaySource and self:NormalizeSourceType(displaySource.type) or nil
        local primarySourceType = primarySource and self:NormalizeSourceType(primarySource.type) or nil
        local sourceBadgeAtlases = HA.Constants and HA.Constants.SourceBadgeAtlas or nil
        sourceBadgeAtlas = sourceType and sourceBadgeAtlases and sourceBadgeAtlases[sourceType] or nil
        primarySourceBadgeAtlas = primarySourceType and sourceBadgeAtlases
            and sourceBadgeAtlases[primarySourceType] or nil
    end

    -- A reward whose achievement is done but which is not collected has a state of its own with no glow colour, so
    -- the catalog does not fall back to the available glow for it.
    local catalogGlowState = nil
    if availabilityState == "owned" then
        catalogGlowState = "owned"
    elseif availabilityState == "notOwned" then
        catalogGlowState = "notCollected"
    elseif availabilityState == "available" or availabilityState == "purchasable" then
        catalogGlowState = "available"
    elseif availabilityState == "blocked" or availabilityState == "locked" or availabilityState == "otherFaction" then
        catalogGlowState = "blocked"
    elseif availabilityState == "unobtainable" then
        catalogGlowState = "unobtainable"
    end

    local merchantStatus = nil
    if context == "merchant" then
        merchantStatus = isOwned and "owned" or "unowned"
    end

    local inventoryStatus = nil
    if context == "inventory" then
        inventoryStatus = isOwned and "owned" or "in_bags_unlearned"
    end

    return {
        itemID = itemID,
        context = context,
        isOwned = isOwned,
        ownershipState = ownershipState,
        isOwnershipExcluded = isOwnershipExcluded,
        availabilityState = availabilityState,
        requirementState = requirementState or availabilityState,
        -- Blocked with a selling vendor held back by its requirements: worded "Locked".
        requirementLocked = availabilityState == "blocked" and requirementHeld == true,
        isUnverified = isUnverified,
        hasVerifiableRequirement = hasVerifiableRequirement,
        blockerLabels = blockerLabels,
        primarySource = primarySource,
        bestSource = bestSource,
        displaySource = displaySource,
        allSources = allSources,
        displaySources = displaySources,
        sourceType = sourceType,
        sourceBadgeAtlas = sourceBadgeAtlas,
        primarySourceBadgeAtlas = primarySourceBadgeAtlas,
        sourceIcon = sourceType and self:GetSourceTypeIcon(sourceType) or nil,
        catalogGlowState = catalogGlowState,
        merchantStatus = merchantStatus,
        inventoryStatus = inventoryStatus,
        matchesSourceFilter = normalizedFilter == "all"
            or self:ItemMatchesSourceFilter(itemID, normalizedFilter, isVendorContext),
    }
end

-------------------------------------------------------------------------------
-- Source Type Checkers
-------------------------------------------------------------------------------

-- Canonical source taxonomy used by filtering and reporting.
local CANONICAL_SOURCE_TYPES = {
    vendor = true,
    quest = true,
    achievement = true,
    profession = true,
    event = true,
    shop = true,
    talebound = true,
    drop = true,
    treasure = true,
}
local SOURCE_TYPE_ALIASES = {
    craft = "profession", -- Legacy constant alias
}
local SOURCE_TYPE_ICONS = {
    vendor = HA.Constants.Icons.PURCHASABLE,
    profession = HA.Constants.Icons.CRAFTABLE,
    achievement = HA.Constants.Icons.ACHIEVEMENT_REWARD,
    drop = HA.Constants.Icons.DROP_SOURCE,
    quest = HA.Constants.Icons.QUEST_REWARD,
    event = HA.Constants.Icons.PURCHASABLE,
    shop = HA.Constants.Icons.PURCHASABLE,
    talebound = HA.Constants.Icons.PURCHASABLE,
    reputation = HA.Constants.Icons.REPUTATION,
    treasure = HA.Constants.Icons.TREASURE_SOURCE,
}

local function ForEachItemID(itemIDs, callback)
    if type(itemIDs) ~= "table" or type(callback) ~= "function" then
        return
    end

    -- Array-style input: {1001, 1002, ...}
    if itemIDs[1] ~= nil then
        for _, itemID in ipairs(itemIDs) do
            callback(itemID)
        end
        return
    end

    -- Set-style input: {[1001] = true, [1002] = true}
    for itemID, included in pairs(itemIDs) do
        if included then
            callback(itemID)
        end
    end
end

-- Normalize source type to canonical values used by SourceManager.
-- Accepts legacy aliases (e.g. "craft" -> "profession").
-- Returns canonical source type or nil if unsupported.
function SourceManager:NormalizeSourceType(sourceType)
    if type(sourceType) ~= "string" then return nil end

    local normalized = sourceType:lower()
    normalized = SOURCE_TYPE_ALIASES[normalized] or normalized

    if CANONICAL_SOURCE_TYPES[normalized] then
        return normalized
    end
    return nil
end

-- Normalize source filter tokens used by UI/cache consumers.
-- Returns:
--   "all" for nil/empty/"all"
--   canonical source type for known values (including aliases)
--   lowercase token for unknown values (forward compatibility)
function SourceManager:NormalizeSourceFilter(sourceFilter)
    if type(sourceFilter) ~= "string" or sourceFilter == "" then
        return "all"
    end

    local lower = sourceFilter:lower()
    if lower == "all" then
        return "all"
    end

    local normalized = self:NormalizeSourceType(lower)
    if normalized then
        return normalized
    end

    return lower
end

-- Return canonical source type list in stable priority order.
function SourceManager:GetCanonicalSourceTypes()
    local copy = {}
    for i, sourceType in ipairs(SOURCE_TYPE_ORDER) do
        copy[i] = sourceType
    end
    return copy
end

-- Return registered provider types in stable priority order.
function SourceManager:GetRegisteredSourceTypes()
    EnsureProvidersRegistered()

    local copy = {}
    for i, sourceType in ipairs(providerOrder) do
        copy[i] = sourceType
    end
    return copy
end

function SourceManager:GetSourceTypeIcon(sourceType)
    local icons = HA.Constants and HA.Constants.Icons
    if not icons then return nil end

    local normalizedType = self:NormalizeSourceType(sourceType) or sourceType
    return SOURCE_TYPE_ICONS[normalizedType] or icons.NOT_COLLECTED
end

-- Get status icon for a decor item without constructing a heavyweight wrapper.
-- Preserves the owned / placed / unowned icon behavior used by overlays.
function SourceManager:GetItemStatusIcon(itemID)
    if not itemID then return nil end

    local icons = HA.Constants and HA.Constants.Icons
    local catalogStore = HA.CatalogStore
    if not icons or not catalogStore then return nil end

    if catalogStore:IsOwnedFresh(itemID) then
        if GetPlacedCount(itemID) > 0 then
            return icons.COLLECTED_PLACED
        end
        return icons.COLLECTED
    end

    local source = self:GetSource(itemID)
    if source then
        return self:GetSourceTypeIcon(source.type)
    end

    return icons.NOT_COLLECTED
end

-- Get status color for a decor item without constructing a heavyweight wrapper.
-- Preserves the owned / placed / unowned color behavior used by overlays.
function SourceManager:GetItemStatusColor(itemID)
    if not itemID then return nil end

    local colors = HA.Constants and HA.Constants.Colors
    local catalogStore = HA.CatalogStore
    if not colors or not catalogStore then return nil end

    if catalogStore:IsOwnedFresh(itemID) then
        if GetPlacedCount(itemID) > 0 then
            return colors.COLLECTED_PLACED
        end
        return colors.COLLECTED
    end

    return colors.NOT_COLLECTED
end

-- Inventory render paths already know the slot contains this item.
-- If the catalog does not report ownership, the item is present but unlearned.
function SourceManager:GetInventoryItemStatus(itemID)
    if not itemID then return nil end
    local catalogStore = HA.CatalogStore
    local isOwned = catalogStore and catalogStore.IsOwned
        and catalogStore:IsOwned(itemID) == true
    return isOwned and "owned" or "in_bags_unlearned"
end

-- Merchant render paths only need ownership status; read-only IsOwnedFresh
-- preserves cold-cache probing without mid-render OWNERSHIP_UPDATED writes.
function SourceManager:GetMerchantItemStatus(itemID)
    if not itemID then return nil end
    local catalogStore = HA.CatalogStore
    local isOwned = catalogStore and catalogStore.IsOwnedFresh
        and catalogStore:IsOwnedFresh(itemID, true) == true
    return isOwned and "owned" or "unowned"
end

-- Return primary source type for an item, normalized to canonical taxonomy.
function SourceManager:GetPrimarySourceType(itemID)
    local source = self:GetSource(itemID)
    if not source or not source.type then return nil end
    return self:NormalizeSourceType(source.type)
end

-- Return per-item source classification flags.
-- isVendorContext=true marks vendor filter as implicit true for vendor-scoped lists
-- (e.g. map panel rows built from a known vendor's inventory).
function SourceManager:GetItemSourceTypes(itemID, isVendorContext)
    local flags = {
        vendor = false,
        quest = false,
        achievement = false,
        profession = false,
        event = false,
        shop = false,
        talebound = false,
        drop = false,
    }
    if not itemID then
        return flags
    end

    flags.vendor = (isVendorContext == true) or self:IsVendorItem(itemID)
    flags.quest = self:IsQuestItem(itemID)
    flags.achievement = self:IsAchievementItem(itemID)
    flags.profession = self:IsProfessionItem(itemID)
    flags.event = self:IsEventItem(itemID)
    flags.shop = self:IsShopItem(itemID)
    flags.talebound = self:IsTaleboundItem(itemID)
    flags.drop = self:IsDropItem(itemID)

    return flags
end

-- Inclusive item filter predicate.
-- filterType:
--   "all" or nil -> always true
--   canonical source type -> true when item has that source
--   alias type (e.g. "craft") -> normalized then evaluated
-- isVendorContext=true treats vendor type as implicit true.
function SourceManager:ItemMatchesSourceFilter(itemID, filterType, isVendorContext)
    if filterType == nil then return true end
    if type(filterType) == "string" and filterType:lower() == "all" then return true end
    if not itemID then return false end

    local normalizedType = self:NormalizeSourceType(filterType)
    if not normalizedType then return false end

    if normalizedType == "vendor" and isVendorContext == true then
        return true
    end

    if normalizedType == "vendor" then
        return self:IsVendorItem(itemID)
    elseif normalizedType == "quest" then
        return self:IsQuestItem(itemID)
    elseif normalizedType == "achievement" then
        return self:IsAchievementItem(itemID)
    elseif normalizedType == "profession" then
        return self:IsProfessionItem(itemID)
    elseif normalizedType == "event" then
        return self:IsEventItem(itemID)
    elseif normalizedType == "shop" then
        return self:IsShopItem(itemID)
    elseif normalizedType == "talebound" then
        return self:IsTaleboundItem(itemID)
    elseif normalizedType == "drop" then
        return self:IsDropItem(itemID)
    end

    return false
end

-- Count items by source type.
-- itemIDs can be either:
--   array form: {1001, 1002, ...}
--   set form: {[1001] = true, [1002] = true}
-- mode:
--   "inclusive" (default): item increments every matching source bucket
--   "primary": item increments only its primary source bucket (GetSource priority)
-- Returns:
--   { vendor=0, quest=0, achievement=0, profession=0, event=0, drop=0, unknown=0 }
function SourceManager:CountItemsBySourceType(itemIDs, mode, isVendorContext)
    local normalizedMode = (mode == "primary") and "primary" or "inclusive"
    local counts = {
        vendor = 0,
        quest = 0,
        achievement = 0,
        profession = 0,
        event = 0,
        shop = 0,
        talebound = 0,
        drop = 0,
        unknown = 0,
    }
    local seen = {}

    ForEachItemID(itemIDs, function(itemID)
        if not itemID or seen[itemID] then return end
        seen[itemID] = true

        if normalizedMode == "primary" then
            local primaryType = self:GetPrimarySourceType(itemID)
            if primaryType and counts[primaryType] ~= nil then
                counts[primaryType] = counts[primaryType] + 1
            else
                counts.unknown = counts.unknown + 1
            end
            return
        end

        local matched = false
        local flags = self:GetItemSourceTypes(itemID, isVendorContext)
        for _, sourceType in ipairs(SOURCE_TYPE_ORDER) do
            if flags[sourceType] then
                counts[sourceType] = counts[sourceType] + 1
                matched = true
            end
        end
        if not matched then
            counts.unknown = counts.unknown + 1
        end
    end)

    return counts
end

-------------------------------------------------------------------------------
-- Completion Status / Source Cache Helpers
-------------------------------------------------------------------------------

local function CopyCompletionStatus(status)
    if not status then return nil end
    return {
        color = status.color,
        text = status.text,
        suffix = status.suffix,
        met = status.met,
        account = status.account,
    }
end

-- A completion status: its colour, its words in the client's language, the same words as a " (words)" suffix, and
-- met. account marks an achievement earned on another character only.
local function Completion(color, words, met, account)
    return { color = color, text = words, suffix = " (" .. words .. ")", met = met, account = account }
end

local function ResolveCompletionSource(itemID, sourceType, sourceData)
    local normalizedType = sourceType and SourceManager:NormalizeSourceType(sourceType) or nil
    if normalizedType then
        -- When sourceData is nil but type is known, resolve data from source tables.
        -- Supports callers that know the type but not the data (e.g., catalog sourceText blocks).
        if not sourceData and itemID then
            if normalizedType == "achievement" and HA.AchievementSources then
                sourceData = HA.AchievementSources[itemID]
            elseif normalizedType == "quest" and HA.QuestSources then
                sourceData = HA.QuestSources[itemID]
            elseif normalizedType == "profession" and HA.ProfessionSources then
                sourceData = HA.ProfessionSources[itemID]
            end
        end
        return normalizedType, sourceData
    end
    if not itemID then
        return nil, nil
    end

    -- Keep legacy priority used by tooltips when sourceType isn't explicit.
    if HA.AchievementSources and HA.AchievementSources[itemID] then
        return "achievement", HA.AchievementSources[itemID]
    end
    if HA.QuestSources and HA.QuestSources[itemID] then
        return "quest", HA.QuestSources[itemID]
    end
    if HA.ProfessionSources and HA.ProfessionSources[itemID] then
        return "profession", HA.ProfessionSources[itemID]
    end

    return nil, nil
end

-- Whether any listed quest is done, and whether only the account has it.
function SourceManager:GetQuestDone(questID, questIDs)
    local quests = C_QuestLog
    if not (QuestKey(questID, questIDs) and quests and quests.IsQuestFlaggedCompleted) then return nil end
    if AnyQuest(questID, questIDs, quests.IsQuestFlaggedCompleted) then return true end
    if AnyQuest(questID, questIDs, quests.IsQuestFlaggedCompletedOnAccount) then return true, true end
    return false
end

-- Returns completion state for source types that can be checked at runtime.
-- Response shape:
--   { color = "|cFF......", text = words, suffix = " (words)", met = true|false|nil, account = true|nil } or nil.
function SourceManager:GetCompletionStatus(itemID, sourceType, sourceData)
    local resolvedType, resolvedData = ResolveCompletionSource(itemID, sourceType, sourceData)
    if not resolvedType then return nil end

    if resolvedType == "achievement" then
        local achievementID = resolvedData and resolvedData.achievementID
        if not achievementID or not GetAchievementInfo then return nil end

        local cacheKey = "achievement:" .. achievementID
        if completionCache[cacheKey] then
            return CopyCompletionStatus(completionCache[cacheKey])
        end

        -- wasEarnedByMe is the 13th return value from GetAchievementInfo.
        local id, _, _, completed, _, _, _, _, _, _, _, _, wasEarnedByMe = GetAchievementInfo(achievementID)
        if not id then
            return nil
        end

        local result
        if wasEarnedByMe then
            result = Completion("|cFF00FF00", L["This Character"] or "This Character", true)
        elseif completed then
            -- account is load-bearing: the ACHIEVEMENT_EARNED handler's
            -- completionCache staleness check reads it to detect an
            -- Account -> This Character promotion.
            result = Completion("|cFF66FF66", L["Account"] or "Account", true, true)
        else
            result = Completion("|cFFFF0000", L["Incomplete"] or "Incomplete", false)
        end

        completionCache[cacheKey] = result
        return CopyCompletionStatus(result)
    end

    if resolvedType == "quest" then
        if not resolvedData or not C_QuestLog or not C_QuestLog.IsQuestFlaggedCompleted then return nil end
        local questKey = QuestKey(resolvedData.questID, resolvedData.questIDs)
        if not questKey then return nil end

        local cacheKey = "quest:" .. questKey
        if completionCache[cacheKey] then
            return CopyCompletionStatus(completionCache[cacheKey])
        end

        local completed = AnyQuest(resolvedData.questID, resolvedData.questIDs, C_QuestLog.IsQuestFlaggedCompleted)
        local result = completed
            and Completion("|cFF00FF00", L["Completed"] or "Completed", true)
            or Completion("|cFFFF0000", L["Incomplete"] or "Incomplete", false)

        completionCache[cacheKey] = result
        return CopyCompletionStatus(result)
    end

    if resolvedType == "profession" then
        -- Check if the player has this profession before querying recipe status.
        local hasProf = self:PlayerHasProfession(resolvedData)
        if hasProf == false then
            return Completion("|cFFFF0000", L["Not Your Profession"] or "Not Your Profession", false)
        end

        -- Check expansion-tier skill level (e.g., Midnight Leatherworking 50).
        -- Before the profession window has opened this session the client
        -- reads every skill as 0, so no skill verdict is given until then.
        if professionDataLoaded and self:PlayerMeetsSkillLevel(resolvedData) == false then
            return Completion("|cFFFF0000", L["Skill Too Low"] or "Skill Too Low", false)
        end

        -- A profession block was recognized but we can't resolve recipe state
        -- (no ProfessionSources row for this item, or the row lacks a spellID).
        -- Return a definite "(Unknown)" rather than nil so every profession décor
        -- renders a consistent suffix — never a bare line with no status.
        local spellID = resolvedData and resolvedData.spellID
        if not spellID then
            return Completion("|cFF808080", L["Unknown"] or "Unknown", nil)
        end

        local tradeSkillUI = _G and _G.C_TradeSkillUI
        if not tradeSkillUI or not tradeSkillUI.GetRecipeInfo then
            -- API unavailable until profession systems are ready/opened.
            return Completion("|cFF808080", L["Unknown"] or "Unknown", nil)
        end

        local recipeInfo = tradeSkillUI.GetRecipeInfo(spellID)
        if not recipeInfo then
            return Completion("|cFF808080", L["Unknown"] or "Unknown", nil)
        end

        -- Report only what we KNOW: whether the recipe is learned. NOT "Can Craft
        -- Now" — recipeInfo.craftable is recipe/context state (station-dependent),
        -- not material availability, and no API exposes whether the player has the
        -- reagents. A learned recipe reads "(Recipe Known)" regardless of craftable.
        local result
        if recipeInfo.learned then
            result = Completion("|cFF00FF00", L["Recipe Known"] or "Recipe Known", true)
        else
            result = Completion("|cFFFF0000", L["Recipe Unknown"] or "Recipe Unknown", false)
        end

        return CopyCompletionStatus(result)
    end

    return nil
end

-- Build a set of source types that should suppress requirement duplication in tooltips.
-- Build a dedup set to suppress requirement lines that duplicate rendered sources.
-- sourceTypes: array of type strings (broad suppression, used by sourceText path)
-- renderedSources (optional): array of source objects from GetAllSources(). When
--   provided, builds specific keys ("quest:QuestName") instead of broad type keys,
--   so only the exact rendered quest/achievement is suppressed as a requirement.
function SourceManager:BuildRequirementDedupSet(sourceTypes, renderedSources)
    local dedup = {}
    if type(sourceTypes) ~= "table" then
        return dedup
    end

    if renderedSources then
        -- Specific dedup: suppress only the exact quest/achievement that was rendered
        for _, source in ipairs(renderedSources) do
            if source.type == "quest" and source.data and source.data.questName then
                dedup["quest:" .. source.data.questName] = true
            elseif source.type == "achievement" and source.data and source.data.achievementName then
                dedup["achievement:" .. source.data.achievementName] = true
            end
        end
    else
        -- Broad dedup: suppress all quest/achievement requirements (sourceText path)
        for _, sourceType in pairs(sourceTypes) do
            local normalized = self:NormalizeSourceType(sourceType)
            if normalized == "achievement" or normalized == "quest" then
                dedup[normalized] = true
            end
        end
    end

    return dedup
end

function SourceManager:InvalidateCompletionCache()
    completionCache = {}
end

-- wipe the requirement met/unmet cache. Separate accessor mirrors
-- InvalidateCompletionCache's shape; called from InvalidateAllSourceCaches
-- below, same as completionCache.
function SourceManager:InvalidateRequirementMetCache()
    requirementMetCache = {}
end

-- narrow, broadcast-free
-- wipe of ONLY the GetAllSources memo (named to be unconfusable with the
-- broad InvalidateAllSourceCaches below) -- no
-- completion/requirement/faction
-- wipes, no SearchProvider:Invalidate, no SOURCE_CACHES_INVALIDATED fire.
-- InvalidateAllSourceCaches below is a global rep/quest/achievement/holiday
-- invalidation with a full-UI-repaint broadcast attached; calling it per
-- vendor scan (an earlier draft) cost a global cache wipe + full
-- prewarm restart on every first-visit merchant, reversing the verify-then-skip
-- discipline against exactly that kind of over-invalidation. Vendor-scan
-- source discovery only ever ADDS to allSourcesCache's stale entries, so
-- wiping that one table is sufficient and cheap.
function SourceManager:InvalidateSourcesMemo()
    allSourcesCache = {}
    sourcesMemoCount = 0
    sourcesMemoStaleAt = nil
end

-- Drop one item's memoized source list: its catalog record's parsed sources
-- were written. The other items' lists do not read that record.
function SourceManager:InvalidateSourcesFor(itemID)
    if allSourcesCache[itemID] then
        allSourcesCache[itemID] = nil
        sourcesMemoCount = sourcesMemoCount - 1
    end
end

-- dev-only diagnostic accessor for allSourcesCache's live population,
-- feeding /hs debug memallsources. Read-only snapshot, never mutates the memo.
function SourceManager:GetSourcesMemoEntryCount()
    local count = 0
    for _ in pairs(allSourcesCache) do
        count = count + 1
    end
    return count
end

-- dev-only debug accessor exposing this module's other memoization
-- caches (allSourcesCache already has GetSourcesMemoEntryCount above, and
-- feeds /hs debug memallsources' wipe-delta measurement directly -- it isn't
-- repeated here) to the /hs debug membudget walker. Read-only references,
-- never mutated by the caller.
function SourceManager:GetDebugCacheTables()
    return {
        completionCache = completionCache,
        requirementMetCache = requirementMetCache,
    }
end

-- Central invalidation entrypoint for source-related caches.
-- Future source/filter caches should be added here so callers have one API.
-- Fires SOURCE_CACHES_INVALIDATED so UI modules can repaint without
-- duplicating WoW event registrations.
--
-- keepSourcesMemo (VERDICTS_ONLY): keep the GetAllSources memo. For a change
-- in what the character has done (a reputation, quest, achievement or
-- profession verdict): that changes whether a requirement is met, never which
-- sources an item has. The memo's own inputs are the character's faction, the
-- holiday state, scanned vendor data, the quest source rows, where a moving
-- vendor stands and the age of a scanned price; each of those wipes it
-- through a call without the flag, through InvalidateSourcesMemo (the moving
-- vendor's tracker calls it when the vendor moves) or through
-- sourcesMemoStaleAt.
function SourceManager:InvalidateAllSourceCaches(keepSourcesMemo)
    self:InvalidateCompletionCache()
    self:InvalidateRequirementMetCache()
    self:InvalidateRequirementsCache()
    if not keepSourcesMemo then
        -- Compose the narrow accessor rather than inlining its wipe: one cache,
        -- one wipe site — if the memo accessor ever grows a
        -- generation counter or debug hook, the broad path must not skip it.
        self:InvalidateSourcesMemo()
    end
    factionNameToID = nil

    -- invalidate the search index directly, before firing the broadcast
    -- below. SearchProvider also listens to ACTIVE_HOLIDAYS_CHANGED on its own
    -- (HA.Events registration order between modules is init-order dependent),
    -- so a holiday flip could fire SOURCE_CACHES_INVALIDATED — and the UI
    -- repaints it triggers — before the search index invalidated itself.
    -- Calling it here removes the ordering dependency entirely.
    if HA.SearchProvider and HA.SearchProvider.Invalidate then
        HA.SearchProvider:Invalidate()
    end

    if HA.Events then
        HA.Events:Fire("SOURCE_CACHES_INVALIDATED")
    end
end

-- last-seen profession fingerprint for the SKILL_LINES_CHANGED gate
-- below. Seeded EAGERLY at HookCompletionCacheInvalidation install
-- time (superseding the original lazy-init design) — lazy init meant the
-- FIRST SKILL_LINES_CHANGED after /reload always invalidated regardless of
-- fingerprint, which is exactly the cold profession-window-open case this
-- gate exists to suppress (live re-test: no suppression line, slight cold
-- freeze remained). Eager seeding still fails open automatically: if the
-- profession API is absent at install time, BuildProfessionFingerprint
-- returns nil, the seed is nil, and the first (and every subsequent) fire
-- invalidates exactly as before — nothing about the fail-open behavior
-- changed, only WHEN the baseline is captured.
local lastProfessionFingerprint = nil

-- Cheap, WINDOW-INDEPENDENT snapshot of exactly what profession requirement
-- evaluation reads: GetProfessions() + per-profession GetProfessionInfo's
-- skillLine (stable, locale-neutral identity — see PlayerHasProfession),
-- skillLevel, and maxSkillLevel (what EvaluateRequirementMetLive's
-- professionRank branch and PlayerHasProfession's skillLine match consume).
-- Deliberately does NOT touch C_TradeSkillUI (PlayerMeetsSkillLevel's
-- source) — those reads differ while the profession window is open vs
-- closed, which is the same trap that makes SKILL_LINES_CHANGED noisy to
-- begin with; including them would make the open/close transition itself
-- look like a change and defeat the gate entirely.
--
-- KNOWN GAP: PlayerMeetsSkillLevel's C_TradeSkillUI-derived expansion-tier/
-- knowledge-point progress is out of scope for this fingerprint by design
-- (see above) — closed via a separate TRAIT_CONFIG_UPDATED
-- invalidation trigger (filtered to Enum.TraitConfigType.Profession) below,
-- not by extending this fingerprint.
local function BuildProfessionFingerprint()
    local getProfessions = _G and _G.GetProfessions
    local getProfessionInfo = _G and _G.GetProfessionInfo
    if not getProfessions or not getProfessionInfo then
        return nil
    end

    -- GetProfessions() returns FIVE fixed positional
    -- slots (primary1, primary2, archaeology, fishing, cooking) with nil for
    -- an empty slot — archaeology is empty on virtually every character, so
    -- packing the returns into a table and ipairs()-ing it silently dropped
    -- fishing and cooking (ipairs stops at the first nil hole). Capture all
    -- five positionally instead so every slot — including a nil one — is
    -- actually visited.
    local parts = {}
    local prof1, prof2, archaeology, fishing, cooking = getProfessions()
    local slots = { prof1, prof2, archaeology, fishing, cooking }
    for i = 1, 5 do
        local profIndex = slots[i]
        if profIndex then
            local _, _, skillLevel, maxSkillLevel, _, _, skillLine = getProfessionInfo(profIndex)
            parts[#parts + 1] = tostring(skillLine) .. ":" .. tostring(skillLevel) .. ":" .. tostring(maxSkillLevel)
        else
            parts[#parts + 1] = "none"
        end
    end

    return table.concat(parts, "|")
end

-- verify-then-skip for UPDATE_FACTION, generalized to also
-- cover professionRank (used by TRAIT_CONFIG_UPDATED/NEW_RECIPE_LEARNED/
-- SKILL_LINES_CHANGED's changed-fingerprint path below). The event is a proxy
-- for "some requirement verdict may have flipped" — but the enormous majority
-- of fires cross no threshold. Instead of treating every fire as a change,
-- re-evaluate exactly the requirement verdicts consumers have actually seen
-- (requirementEvalBaseline) and invalidate only when one genuinely flipped.
-- Every re-evaluation here is a call the old unconditional wipe forced
-- consumers to repeat anyway; the baseline is bounded by the distinct
-- requirements in the data. Nil-safe on both sides: a formerly-undeterminable
-- verdict becoming determinate (or vice versa) counts as a change — consumers
-- cached counts built on the old answer.
-- Note: this widens UPDATE_FACTION's own re-verify scope — a rep-tick
-- fire now also re-checks any professionRank baselines that exist, not just
-- reputation ones (they share this table). Bounded cost (few entries, ≤6
-- cheap C calls each) and fail-open (worst case one extra invalidate, never
-- a missed one) — accepted, not a behavior-preserving rename.
-- MAJOR_FACTION_RENOWN_LEVEL_CHANGED: renown is already
-- type="reputation" (parseRawRequirementText / structured PrerequisiteSources
-- entries both produce that type), so it needed no separate branch or type
-- here — it reuses this counter as-is via RunFactionVerifyThenInvalidate.
-- Deliberately does NOT include "achievement": ACHIEVEMENT_EARNED tells us
-- exactly which single achievement changed, so its own event-handler branch
-- runs a scoped scan re-evaluating ONLY the baselines that resolve to that
-- achievement, instead of widening this shared counter — an
-- earlier draft added achievement here, which charged
-- a full achievement-corpus re-evaluation (158 GetAchievementInfo calls,
-- measured) to EVERY UPDATE_FACTION/profession fire for zero information,
-- since none of those events can ever flip an achievement verdict.
-- Returns: changedCount, checkedCount
local function CountChangedRequirementVerdicts()
    local changed, checked = 0, 0
    for _, baseline in pairs(requirementEvalBaseline) do
        local req = baseline.req
        if req and (req.type == "reputation" or req.type == "professionRank") then
            checked = checked + 1
            local live = SourceManager:EvaluateRequirementMetLive(req)
            if live ~= baseline.met then
                changed = changed + 1
                baseline.met = live
            end
        end
    end
    return changed, checked
end

-- verify-then-skip for the "profSourceAvail:" cache (professionAvailBaseline
-- above) -- the C_TradeSkillUI-derived expansion-tier skill data professionRank's
-- fingerprint deliberately excludes (BuildProfessionFingerprint's KNOWN GAP comment,
-- above). Re-runs exactly the PlayerHasProfession/PlayerMeetsSkillLevel judgment
-- IsSourceAvailableNow already made, against the same stored sourceData, and
-- compares to the last-seen availability. Mirrors CountChangedRequirementVerdicts'
-- shape and discipline on a different cache/baseline pair.
-- short-circuits before professionDataLoaded flips true. Every
-- baseline entry is now only ever written post-load (IsSourceAvailableNow's
-- capture side carries the matching guard), so this is belt-and-suspenders
-- rather than the load-bearing part of the fix — pre-load the table is
-- simply empty — but it documents the invariant and skips the (empty) walk.
-- Returns: changedCount, checkedCount
local function CountChangedProfessionAvailability()
    if not professionDataLoaded then
        return 0, 0
    end

    local changed, checked = 0, 0
    for _, baseline in pairs(professionAvailBaseline) do
        local data = baseline.data
        if data then
            checked = checked + 1
            local available = true
            local hasProf = SourceManager:PlayerHasProfession(data)
            if hasProf == false then
                available = false
            elseif hasProf == true then
                local meetsLevel = SourceManager:PlayerMeetsSkillLevel(data)
                if meetsLevel == false then
                    available = false
                end
            end
            if available ~= baseline.available then
                changed = changed + 1
                baseline.available = available
            end
        end
    end
    return changed, checked
end

-- shared decision point for both UPDATE_FACTION arrival paths
-- (direct out-of-combat fire, and the deferred combat-exit fire). Resets
-- factionNameToID unconditionally BEFORE verifying: the map is built once
-- from C_MajorFactions.GetMajorFactionIDs() and misses never rebuild it, so
-- skipping the reset could strand a faction unlocked mid-session; the reset
-- costs one lazy enumeration on next lookup. Only then compare verdicts.
-- this does NOT touch LEGACY_FACTION_NAME_TO_ID — that table is
-- static (Blizzard-permanent IDs, not a live API scrape), so it has nothing
-- to go stale and is deliberately never wiped here.
-- also the shared decision point for MAJOR_FACTION_RENOWN_LEVEL_CHANGED
-- (renown requirements are already type="reputation", so no separate path
-- was needed). ACHIEVEMENT_EARNED does NOT use this — it re-evaluates only
-- the baselines resolving to its own achievement (see its event-handler
-- branch), since widening this counter's type filter to achievements was
-- tried and rejected (see CountChangedRequirementVerdicts' comment above).
-- eventName defaults to
-- "UPDATE_FACTION" so the original call site's debug text is unchanged;
-- other callers pass their own event name so a manual-testing capture attributes the
-- suppress/invalidate line correctly.
local function RunFactionVerifyThenInvalidate(eventName)
    eventName = eventName or "UPDATE_FACTION"
    factionNameToID = nil

    local changed, checked = CountChangedRequirementVerdicts()
    if changed == 0 then
        if HA.Addon then
            -- this counts reputation AND professionRank baselines
            -- (CountChangedRequirementVerdicts was generalized) — say
            -- "requirement", not "reputation", so a manual-testing capture doesn't
            -- misread a professionRank flip as a reputation one.
            HA.Addon:Debug(("SourceManager: %s suppressed (0/%d requirement verdicts changed)")
                :format(eventName, checked))
        end
        return
    end

    if HA.Addon then
        HA.Addon:Debug(("SourceManager: %s invalidating (%d/%d requirement verdicts changed)")
            :format(eventName, changed, checked))
    end
    SourceManager:InvalidateAllSourceCaches(VERDICTS_ONLY)
end

-- combined verify-then-skip gate for TRAIT_CONFIG_UPDATED,
-- NEW_RECIPE_LEARNED, and SKILL_LINES_CHANGED's changed-fingerprint path.
-- Sums both count functions above (professionRank requirement verdicts +
-- profession-source availability verdicts) so a wipe+broadcast only fires
-- when something in either data class actually flipped.
-- the profession-availability half used to re-verify regardless of
-- whether C_TradeSkillUI's data had ever loaded this session — a baseline
-- seeded from a pre-load hollow read, compared against a post-load real
-- read (or vice versa), looked like a flipped verdict on every load
-- transition and forced a spurious InvalidateAllSourceCaches. Both
-- CountChangedProfessionAvailability and IsSourceAvailableNow's baseline
-- capture now gate on professionDataLoaded (declared above,
-- TRADE_SKILL_SHOW-driven) instead of window-open state, so the hollow/real
-- boundary can no longer register as a change here; the TRADE_SKILL_SHOW
-- handler below does its own one-time invalidate to correct anything cached
-- from before the load. Debug-logs both professionDataLoaded and the
-- window's current open/closed state so manual testing can tell all three
-- states (never loaded, loaded-window-open, loaded-window-closed) apart.
local function RunProfessionVerifyThenInvalidate()
    local reqChanged, reqChecked = CountChangedRequirementVerdicts()
    local availChanged, availChecked = CountChangedProfessionAvailability()
    local changed = reqChanged + availChanged
    local tradeSkillUI = _G and _G.C_TradeSkillUI
    local windowOpen = tradeSkillUI and tradeSkillUI.IsTradeSkillReady and tradeSkillUI.IsTradeSkillReady()

    if changed == 0 then
        if HA.Addon then
            HA.Addon:Debug(("SourceManager: profession invalidation suppressed (0/%d requirement, 0/%d availability verdicts changed; profession data loaded=%s, trade skill window open=%s)")
                :format(reqChecked, availChecked, tostring(professionDataLoaded), tostring(windowOpen)))
        end
        return
    end

    if HA.Addon then
        HA.Addon:Debug(("SourceManager: profession invalidation (%d/%d requirement, %d/%d availability verdicts changed; profession data loaded=%s, trade skill window open=%s)")
            :format(reqChanged, reqChecked, availChanged, availChecked, tostring(professionDataLoaded), tostring(windowOpen)))
    end
    SourceManager:InvalidateAllSourceCaches(VERDICTS_ONLY)
end

local function HookCompletionCacheInvalidation()
    if completionInvalidationFrame then return end

    -- seed the baseline fingerprint HERE, at install time, rather
    -- than waiting for the first SKILL_LINES_CHANGED fire — see the
    -- lastProfessionFingerprint comment above for why lazy init left the
    -- cold profession-window-open case (the one this gate exists for)
    -- unprotected. If the profession API isn't available yet, this seeds
    -- nil, which is exactly the fail-open state the gate already handles.
    lastProfessionFingerprint = BuildProfessionFingerprint()

    -- Combat-deferral state for UPDATE_FACTION. Timewalking dungeons (and
    -- any content with per-kill rep gains) fire UPDATE_FACTION on nearly
    -- every mob kill. Deferring to combat exit is safe: the player can't
    -- visit vendors, open the housing catalog, or interact with map panels
    -- while fighting, so stale requirement-met results are invisible until
    -- combat ends. The deferred fire now runs the verify pass
    -- rather than invalidating unconditionally — in rep-per-kill content
    -- (Timewalking, delves) combat drops after nearly every pull, and an
    -- unconditional combat-exit wipe just relocated the per-kill freeze.
    local pendingFactionInvalidation = false

    local combatDeferralFrame = CreateFrame("Frame")
    combatDeferralFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
    combatDeferralFrame:SetScript("OnEvent", function()
        if pendingFactionInvalidation then
            pendingFactionInvalidation = false
            RunFactionVerifyThenInvalidate()
        end
    end)

    -- one-time per-session flip of professionDataLoaded (declared
    -- above). TRADE_SKILL_SHOW is the trade skill/profession window's
    -- SynchronousEvent open notification (confirmed still live on Mainline
    -- via Blizzard_ProfessionsBook) — the only reliable signal that
    -- C_TradeSkillUI's profession data has actually loaded, since
    -- IsTradeSkillReady() can't distinguish never-loaded from
    -- loaded-then-closed (see professionDataLoaded's comment). No-ops on
    -- every fire after the first.
    local tradeSkillLoadFrame = CreateFrame("Frame")
    tradeSkillLoadFrame:RegisterEvent("TRADE_SKILL_SHOW")
    tradeSkillLoadFrame:SetScript("OnEvent", function()
        if professionDataLoaded then return end
        professionDataLoaded = true

        -- Critical: any profSourceAvail
        -- requirementMetCache entry or badge computed before this point was
        -- derived from the pre-load hollow read and may be wrong. Nothing
        -- else re-verifies it on its own now that the verify-gate baseline
        -- capture/compare is gated shut pre-load (above) -- this one-time
        -- full wipe, run exactly once per session at the load transition,
        -- is what corrects it and repaints anything that cached the wrong
        -- answer.
        SourceManager:InvalidateAllSourceCaches(VERDICTS_ONLY)
        if HA.Addon then
            HA.Addon:Debug("SourceManager: profession data loaded this session, invalidating stale profession-derived caches")
        end
    end)

    -- Quest IDs from
    -- QuestSources feed completionCache "quest:ID" entries via
    -- ResolveCompletionSource, so they are always relevant. But quest IDs
    -- can ALSO enter the caches from caller-supplied sourceData and from
    -- CatalogStore/scanned requirements (raw SavedVariables content), so a
    -- static set alone cannot prove a quest irrelevant. The gate below
    -- therefore also probes the caches themselves — provenance-independent:
    -- if a quest key was never cached anywhere, nothing stale exists and
    -- the next read evaluates live.
    local trackedQuestIDs = {}
    if HA.QuestSources then
        for _, entry in pairs(HA.QuestSources) do
            if entry.questID then
                trackedQuestIDs[entry.questID] = true
            end
            for _, questID in pairs(entry.questIDs or {}) do
                trackedQuestIDs[questID] = true
            end
        end
    end

    -- Rows with several ids or orActive don't use the plain "quest:ID" cache key, so track their quests here.
    local activeQuestIDs = {}
    for _, reqs in pairs(HA.PrerequisiteSources or {}) do
        for _, req in ipairs(reqs) do
            if req.type == "quest" and (req.ids or req.orActive) then
                for _, questID in ipairs(req.ids or { req.id }) do
                    trackedQuestIDs[questID] = true
                    if req.orActive then activeQuestIDs[questID] = true end
                end
            end
        end
    end

    completionInvalidationFrame = CreateFrame("Frame")
    completionInvalidationFrame:RegisterEvent("ACHIEVEMENT_EARNED")
    completionInvalidationFrame:RegisterEvent("RECEIVED_ACHIEVEMENT_LIST")
    completionInvalidationFrame:RegisterEvent("QUEST_TURNED_IN")
    completionInvalidationFrame:RegisterEvent("QUEST_ACCEPTED")
    completionInvalidationFrame:RegisterEvent("QUEST_REMOVED")
    completionInvalidationFrame:RegisterEvent("PLAYER_LOGIN")
    completionInvalidationFrame:RegisterEvent("NEUTRAL_FACTION_SELECT_RESULT")
    completionInvalidationFrame:RegisterEvent("NEW_RECIPE_LEARNED")
    completionInvalidationFrame:RegisterEvent("SKILL_LINES_CHANGED")
    completionInvalidationFrame:RegisterEvent("UPDATE_FACTION")
    completionInvalidationFrame:RegisterEvent("MAJOR_FACTION_RENOWN_LEVEL_CHANGED")
    completionInvalidationFrame:RegisterEvent("TRAIT_CONFIG_UPDATED")
    completionInvalidationFrame:SetScript("OnEvent", function(_, event, ...)
        if (event == "PLAYER_LOGIN" or event == "NEUTRAL_FACTION_SELECT_RESULT")
            and HA.RefreshFactionQuestSources then
            HA.RefreshFactionQuestSources()
        end
        -- SKILL_LINES_CHANGED fires spuriously on profession-
        -- window open (confirmed via live testing) — every other registered event
        -- stays unconditional, only this one is fingerprint-gated.
        if event == "SKILL_LINES_CHANGED" then
            local fingerprint = BuildProfessionFingerprint()
            local unchanged = lastProfessionFingerprint ~= nil and fingerprint ~= nil
                and fingerprint == lastProfessionFingerprint

            -- Discriminator: log every SKILL_LINES_CHANGED arrival
            -- with its verdict, debug-gated. If a cold profession-window
            -- open freezes again with NO "arrived" line at all, this event
            -- isn't firing on that client — the gate is irrelevant to that
            -- freeze and something else is the cause.
            if HA.Addon then
                -- "changed" no longer means "invalidating" — it now
                -- means "handing off to the verify-then-skip gate below",
                -- which logs its own suppressed/invalidating verdict
                -- immediately after. Say so, not "invalidating", so a manual-testing
                -- capture doesn't read two contradictory adjacent lines.
                HA.Addon:Debug("SourceManager: SKILL_LINES_CHANGED arrived: "
                    .. (unchanged and "suppressed (no profession change detected)"
                        or "fingerprint changed, verifying"))
            end

            if unchanged then
                return
            end
            -- the fingerprint baseline must track the new state
            -- regardless of what happens next (same discipline
            -- requirementEvalBaseline already follows) — update it before
            -- deciding whether to invalidate, not as a side effect of
            -- invalidating.
            lastProfessionFingerprint = fingerprint

            if fingerprint == nil then
                -- The fail-open guarantee is preserved: a nil fingerprint
                -- means the profession API itself is unavailable, not that
                -- nothing changed — there's no reliable signal to gate on,
                -- so invalidate directly rather than route through
                -- verify-then-skip below (which would find nothing baselined
                -- and silently suppress forever, quietly reversing the
                -- documented fail-open contract this event has always had).
                SourceManager:InvalidateAllSourceCaches(VERDICTS_ONLY)
                return
            end

            -- A genuinely changed fingerprint (the common gathering-skill-up
            -- case) no longer falls through to an unconditional wipe; it's
            -- re-verified the same way a rep tick already is,
            -- and only invalidates if a professionRank requirement or
            -- profession-source availability verdict actually flipped.
            RunProfessionVerifyThenInvalidate()
            return
        elseif event == "TRAIT_CONFIG_UPDATED" then
            -- closes the knowledge-point coverage gap the
            -- BuildProfessionFingerprint comment above documents —
            -- TRAIT_CONFIG_UPDATED is window-independent and fires on
            -- knowledge-point commits, but it ALSO fires for combat talent
            -- specs, which we must NOT treat as a reason to wipe every
            -- requirement/completion cache. Filter to
            -- Enum.TraitConfigType.Profession (2). pcall-guarded because
            -- GetConfigInfo's payload shape isn't guaranteed stable across
            -- API versions; a nil/failed read means we can't confirm this
            -- is a profession config, so we do NOT invalidate — fail closed
            -- on the FILTER (skip), which is the safe direction here since
            -- skipping an invalidation just defers to the next real trigger,
            -- whereas invalidating on unconfirmed combat-talent noise is
            -- exactly the wasted-work class already fixed once.
            local configID = ...
            local CT = _G.C_Traits
            local isProfessionConfig = false
            if CT and CT.GetConfigInfo then
                local ok, configInfo = pcall(CT.GetConfigInfo, configID)
                isProfessionConfig = ok and configInfo and configInfo.type == Enum.TraitConfigType.Profession
            end
            if not isProfessionConfig then
                return
            end
            -- was an unconditional invalidate below this filter —
            -- now verify-then-skip, same as SKILL_LINES_CHANGED's changed
            -- path above. The filter above already rejects non-profession
            -- trait configs (combat talent specs); this only decides whether
            -- a confirmed profession-config commit actually flipped a
            -- cached verdict.
            RunProfessionVerifyThenInvalidate()
            return
        elseif event == "NEW_RECIPE_LEARNED" then
            -- was unconditional (no gate at all) — route through the
            -- same combined verify-then-skip gate. No type filter needed,
            -- this event is already profession-specific.
            RunProfessionVerifyThenInvalidate()
            return
        elseif event == "UPDATE_FACTION" then
            if _G.InCombatLockdown() then
                pendingFactionInvalidation = true
                return
            end
            -- verify-then-skip owns the whole decision (including
            -- the invalidation call and discriminator logging) — never fall
            -- through to the unconditional invalidate below.
            RunFactionVerifyThenInvalidate()
            return
        elseif event == "ACHIEVEMENT_EARNED" then
            -- was unconditional (no gate at all). Payload is
            -- (achievementID, alreadyEarned). Two leaks to close, both
            -- scoped to THIS achievement (an earlier
            -- draft widened the shared CountChangedRequirementVerdicts
            -- counter to cover achievements, which charged a full
            -- achievement-corpus re-evaluation to EVERY UPDATE_FACTION/
            -- profession fire for zero information -- achievement work must
            -- only ever run from THIS branch):
            --
            -- 1. GetCompletionStatus caches achievement completion into
            --    completionCache["achievement:"..id] (ALWAYS numeric-id-
            --    keyed -- its cache key is built from resolvedData.achievementID
            --    directly, never a name) via a direct GetAchievementInfo
            --    call that never touches IsRequirementMet, so that entry has
            --    no requirementEvalBaseline counterpart. Stale means either
            --    met == false (was incomplete), or the cached status is
            --    account (earned by another character) -- earning it on
            --    THIS character always promotes that to "This Character",
            --    a label change the met boolean alone can't distinguish. The
            --    flag is compared, never the translated words.
            --
            -- 2. requirementEvalBaseline entries: the availability path
            --    (line ~398) baselines with req.id populated; Data/
            --    PrerequisiteSources.lua's achievement requirements
            --    (consumed via Tooltips.lua's prerequisite display) mostly
            --    carry an id now; a row without one is matched by name.
            --    Which baseline belongs to the earned achievement is decided by
            --    ResolveAchievementID -- the SAME locale-neutral resolution
            --    EvaluateRequirementMetLive performs (id direct, or name
            --    resolved through the addon's own AchievementSources data).
            --    An earlier draft instead built a lookup key from
            --    GetAchievementInfo's returned NAME -- but that return is
            --    locale-translated while req.name is Homestead's hardcoded
            --    English, so on any non-English client the keys never
            --    matched and every name-only requirement went stale again.
            --    No live API name may ever enter a comparison here.
            --
            -- Cost: one pass over requirementEvalBaseline with a cheap type
            -- check per entry; only achievement-type entries do real work
            -- (a resolve -- O(AchievementSources) for name-only entries --
            -- plus, on an ID match, one live re-eval). Accepted because
            -- ACHIEVEMENT_EARNED fires a handful of times per session and
            -- this scan is unreachable from UPDATE_FACTION/profession
            -- events. Name-only entries missing from AchievementSources
            -- resolve nil and are skipped -- exact, not lossy: they also
            -- evaluate nil live, so their verdict can never flip.
            local achievementID = ...
            if type(achievementID) ~= "number" then
                if HA.Addon then
                    HA.Addon:Debug("SourceManager: ACHIEVEMENT_EARNED invalidating (fail-open, non-number payload "
                        .. tostring(achievementID) .. ")")
                end
                SourceManager:InvalidateAllSourceCaches(VERDICTS_ONLY)
                return
            end

            local idKey = "achievement:" .. achievementID
            local cachedCompletion = completionCache[idKey]
            if cachedCompletion and (cachedCompletion.met == false or cachedCompletion.account) then
                if HA.Addon then
                    HA.Addon:Debug("SourceManager: ACHIEVEMENT_EARNED invalidating (achievement "
                        .. achievementID .. " completion cache was stale)")
                end
                SourceManager:InvalidateAllSourceCaches(VERDICTS_ONLY)
                return
            end

            local anyBaselineChecked, anyBaselineFlipped = false, false

            for _, baseline in pairs(requirementEvalBaseline) do
                local req = baseline.req
                if req and req.type == "achievement"
                    and ResolveAchievementID(req) == achievementID then
                    anyBaselineChecked = true
                    local live = SourceManager:EvaluateRequirementMetLive(req)
                    if live ~= baseline.met then anyBaselineFlipped = true end
                    -- Write-back on every match, flip or not: without it the
                    -- baseline stays stale and every later fire for this
                    -- achievement re-invalidates (pinned by the third-fire
                    -- suppress tests).
                    baseline.met = live
                end
            end

            if anyBaselineFlipped then
                if HA.Addon then
                    HA.Addon:Debug("SourceManager: ACHIEVEMENT_EARNED invalidating (achievement "
                        .. achievementID .. " requirement verdict changed)")
                end
                SourceManager:InvalidateAllSourceCaches(VERDICTS_ONLY)
                return
            end

            if anyBaselineChecked then
                if HA.Addon then
                    HA.Addon:Debug("SourceManager: ACHIEVEMENT_EARNED suppressed (achievement "
                        .. achievementID .. " requirement verdict unchanged)")
                end
                return
            end

            if HA.Addon then
                HA.Addon:Debug("SourceManager: ACHIEVEMENT_EARNED suppressed (achievement "
                    .. achievementID .. " not tracked, no cached state)")
            end
            return
        elseif event == "RECEIVED_ACHIEVEMENT_LIST" then
            -- Account achievement data can arrive after the first read, which would
            -- leave a sign vendor's verdict wrong until the next event. Re-check only
            -- those verdicts and invalidate only if one changed.
            local signAchievements = HA.Constants and HA.Constants.ProfessionSignAchievements
            if not signAchievements then return end
            local anyFlipped = false
            for _, baseline in pairs(requirementEvalBaseline) do
                local req = baseline.req
                if req and req.type == "achievement" then
                    local achID = ResolveAchievementID(req)
                    if achID and signAchievements[achID] then
                        local live = SourceManager:EvaluateRequirementMetLive(req)
                        if live ~= baseline.met then anyFlipped = true end
                        baseline.met = live
                    end
                end
            end
            if anyFlipped then
                SourceManager:InvalidateAllSourceCaches(VERDICTS_ONLY)
            end
            return
        elseif event == "MAJOR_FACTION_RENOWN_LEVEL_CHANGED" then
            -- was unconditional (no gate at all). Renown requirements
            -- are already normalized to type="reputation" (parseRawRequirementText
            -- and the hardcoded PrerequisiteSources form both produce that
            -- type), so every renown-derived cache entry has a baseline
            -- counterpart by construction -- no completionCache probe needed
            -- here the way ACHIEVEMENT_EARNED above needs one.
            RunFactionVerifyThenInvalidate("MAJOR_FACTION_RENOWN_LEVEL_CHANGED")
            return
        elseif event == "QUEST_ACCEPTED" or event == "QUEST_REMOVED" then
            local questID = ...
            if not activeQuestIDs[questID] then return end
        elseif event == "QUEST_TURNED_IN" then
            local questID = ...
            -- Fail open on an unexpected payload shape: invalidating is
            -- current behavior; skipping wrongly is the only dangerous
            -- direction. Payload verified as (questID, xpReward,
            -- moneyReward) — stable since 6.0.2.
            if type(questID) == "number" then
                local questKey = "quest:" .. questID
                local relevant = trackedQuestIDs[questID]
                    or requirementMetCache[questKey] ~= nil
                    or requirementEvalBaseline[questKey] ~= nil
                    or completionCache[questKey] ~= nil
                if not relevant then
                    if HA.Addon then
                        HA.Addon:Debug("SourceManager: QUEST_TURNED_IN suppressed (quest "
                            .. questID .. " not tracked, no cached state)")
                    end
                    return
                end
                if HA.Addon then
                    HA.Addon:Debug("SourceManager: QUEST_TURNED_IN invalidating (quest "
                        .. questID .. " tracked or cached)")
                end
            elseif HA.Addon then
                -- Keep the discriminator log complete: an invalidation from
                -- this branch must be explainable from a debug capture.
                HA.Addon:Debug("SourceManager: QUEST_TURNED_IN invalidating (fail-open, non-number payload "
                    .. tostring(questID) .. ")")
            end
        end

        -- Login and a faction choice change which vendors the character can
        -- use and which quest row applies, so the source lists go too. A quest
        -- event changes verdicts only.
        if event == "PLAYER_LOGIN" or event == "NEUTRAL_FACTION_SELECT_RESULT" then
            SourceManager:InvalidateAllSourceCaches()
        else
            SourceManager:InvalidateAllSourceCaches(VERDICTS_ONLY)
        end
    end)

    if HA.Events and not activeHolidayInvalidationRegistered then
        -- A holiday starting or ending changes which vendors are listed.
        HA.Events:RegisterCallback("ACTIVE_HOLIDAYS_CHANGED", function()
            SourceManager:InvalidateAllSourceCaches()
        end)
        -- A scan changes what GetRequirements merges. The scan save also
        -- wipes the memo itself before it announces the scan, so a listener
        -- that runs ahead of this one never reads a stale list. (A catalog
        -- record write wipes it in CatalogStore, at the write.)
        HA.Events:RegisterCallback("VENDOR_SCANNED", function()
            SourceManager:InvalidateRequirementsCache()
        end)
        activeHolidayInvalidationRegistered = true
    end
end

-- The one vendor-item rule: some listed vendor sells the item, and a holiday vendor's item counts in any season.
function SourceManager:IsVendorItem(itemID)
    local VD = HA.VendorData
    if not (itemID and VD and VD.HasSellerForItem) then return false end
    return VD:GetHolidayVendorsForItem(itemID) ~= nil or VD:HasSellerForItem(itemID)
end

function SourceManager:IsQuestItem(itemID)
    return HA.QuestSources and HA.QuestSources[itemID] ~= nil
end

function SourceManager:IsAchievementItem(itemID)
    return HA.AchievementSources and HA.AchievementSources[itemID] ~= nil
end

function SourceManager:IsProfessionItem(itemID)
    return HA.ProfessionSources and HA.ProfessionSources[itemID] ~= nil
end

function SourceManager:IsEventItem(itemID)
    return HA.EventSources and HA.EventSources[itemID] ~= nil
end

function SourceManager:IsShopItem(itemID)
    return HA.ShopSources and HA.ShopSources[itemID] ~= nil
end

function SourceManager:IsTaleboundItem(itemID)
    return HA.TaleboundSources and HA.TaleboundSources[itemID] ~= nil
end

function SourceManager:IsDropItem(itemID)
    return HA.DropSources and HA.DropSources[itemID] ~= nil
end

-------------------------------------------------------------------------------
-- Statistics
-------------------------------------------------------------------------------

function SourceManager:GetStats()
    local stats = {
        quests = 0,
        achievements = 0,
        professions = 0,
        events = 0,
        drops = 0,
        vendors = 0,
    }

    if HA.QuestSources then
        for _ in pairs(HA.QuestSources) do
            stats.quests = stats.quests + 1
        end
    end

    if HA.AchievementSources then
        for _ in pairs(HA.AchievementSources) do
            stats.achievements = stats.achievements + 1
        end
    end

    if HA.ProfessionSources then
        for _ in pairs(HA.ProfessionSources) do
            stats.professions = stats.professions + 1
        end
    end

    if HA.EventSources then
        for k in pairs(HA.EventSources) do
            if type(k) == "number" then  -- Skip EventDefinitions key
                stats.events = stats.events + 1
            end
        end
    end

    if HA.DropSources then
        for _ in pairs(HA.DropSources) do
            stats.drops = stats.drops + 1
        end
    end

    if HA.VendorData and HA.VendorData.GetOfferItemCount then
        stats.vendors = HA.VendorData:GetOfferItemCount()
    end

    stats.total = stats.quests + stats.achievements + stats.professions + stats.events + stats.drops + stats.vendors

    return stats
end

-------------------------------------------------------------------------------
-- Debug Commands
-------------------------------------------------------------------------------

function SourceManager:DebugItem(itemID)
    if not HA.Addon then return end

    HA.Addon:Debug("=== Source Debug for itemID:", itemID, "===")

    local source = self:GetSource(itemID)
    if source then
        HA.Addon:Debug("Primary source:", source.type)
        if source.type == "vendor" then
            HA.Addon:Debug("  Vendor:", source.data.name)
            HA.Addon:Debug("  Zone:", source.data.zone)
            local costStr = source.data.cost and HA.VendorData
                and HA.VendorData:FormatCost(source.data.cost, source.data.costStatus)
            if costStr then HA.Addon:Debug("  Cost:", costStr) end
        elseif source.type == "quest" then
            HA.Addon:Debug("  Quest:", source.data.questName)
            HA.Addon:Debug("  Quest ID:", source.data.questID)
        elseif source.type == "achievement" then
            HA.Addon:Debug("  Achievement:", source.data.achievementName)
            HA.Addon:Debug("  Achievement ID:", source.data.achievementID)
        elseif source.type == "profession" then
            HA.Addon:Debug("  Profession:", source.data.profession)
            HA.Addon:Debug("  Recipe:", source.data.recipeName)
        elseif source.type == "event" then
            HA.Addon:Debug("  Event:", source.data.event)
            HA.Addon:Debug("  Vendor:", source.data.vendorName)
            HA.Addon:Debug("  Zone:", source.data.zone)
            HA.Addon:Debug("  Currency:", source.data.currency)
        elseif source.type == "drop" then
            HA.Addon:Debug("  Mob:", source.data.mobName)
            HA.Addon:Debug("  Zone:", source.data.zone)
            if source.data.notes then
                HA.Addon:Debug("  Notes:", source.data.notes)
            end
        end
    else
        HA.Addon:Debug("No source found for this item")
    end

    -- Show all sources
    local allSources = self:GetAllSources(itemID)
    if #allSources > 1 then
        HA.Addon:Debug("All sources:", #allSources)
        for i, src in ipairs(allSources) do
            HA.Addon:Debug("  ", i, "-", src.type)
        end
    end
end

-------------------------------------------------------------------------------
-- Source tables, achievement categories and wallet reads
-------------------------------------------------------------------------------

local SOURCE_TABLES = {
    achievements = "AchievementSources", quests = "QuestSources", professions = "ProfessionSources",
    drops = "DropSources", events = "EventSources", shop = "ShopSources",
    talebound = "TaleboundSources",
}

-- The shipped item rows of one source kind (achievements, quests, professions, drops, events, shop or talebound).
function SourceManager:GetSourceTable(kind)
    local name = SOURCE_TABLES[kind]
    return name and HA[name] or nil
end

-- Drops group by boss encounter: every drop of one Encounter Journal encounter is one source, whichever mob its row
-- names. A drop with no encounter groups by its mob and zone. nil when the row names neither.
function SourceManager:GetDropGroupKey(drop)
    local _ = self
    if drop.journalEncounterID then return drop.journalEncounterID end
    return (drop.mobName and drop.zone) and (drop.mobName .. "|" .. drop.zone) or nil
end

-- A drop group's name: the encounter's name from the client's Encounter Journal, in the client's language and kept
-- for the session. The read needs no journal selection and no journal window. Until the client gives a name, the
-- shipped mob name of the encounter's lowest item ID; "Unknown" when there is none.
local encounterNames, encounterMobs = {}, nil
function SourceManager:GetDropGroupName(drop)
    local _ = self
    local id = drop.journalEncounterID
    if not id then return drop.mobName or (L["Unknown"] or "Unknown") end
    local name = encounterNames[id]
    if not name and EJ_GetEncounterInfo then
        name = EJ_GetEncounterInfo(id)
        if (issecretvalue and issecretvalue(name)) or name == "" then name = nil end
        encounterNames[id] = name
    end
    if name then return name end
    if not encounterMobs then
        encounterMobs = {}
        local low = {}
        for itemID, d in pairs(HA.DropSources or {}) do
            local e = type(d) == "table" and type(itemID) == "number" and d.journalEncounterID
            if e and d.mobName and not (low[e] and low[e] < itemID) then low[e], encounterMobs[e] = itemID, d.mobName end
        end
    end
    return encounterMobs[id] or drop.mobName or L["Unknown"] or "Unknown"
end

-- Where a decor quest starts, as { mapID, x, y }; nil when its start spot is not recorded. A zone is never a start.
function SourceManager:GetQuestStart(questID)
    local row = HA.QuestFacts and HA.QuestFacts[questID]
    return row and row.start or nil
end

-- Who or what starts a quest, as { id, kind = "object" or "item" (a creature has none), name = English name (not for
-- an item) }; the quest may have no recorded start spot.
function SourceManager:GetQuestStarter(questID)
    local row = HA.QuestFacts and HA.QuestFacts[questID]
    return row and row.starter or nil
end

-- A quest's zone with no position, for grouping only: { mapID = zone map, turnIn = continent map, expansion = expansion
-- key }, each part optional. It never feeds a waypoint or a pin.
function SourceManager:GetQuestZone(questID)
    local row = HA.QuestFacts and HA.QuestFacts[questID]
    return row and row.zone or nil
end

-- The dig site of a Decor Treasure Hunt quest, as { mapID, x, y }.
function SourceManager:GetTreasureSpot(questID)
    return HA.TreasureHuntSpots and HA.TreasureHuntSpots[questID]
end

-- The map a quest is grouped under: where it starts or its dig site, else its recorded zone; nil when unknown.
function SourceManager:GetQuestMap(questID)
    local at = self:GetTreasureSpot(questID) or self:GetQuestStart(questID)
    if at and at.mapID then return at.mapID end
    local zone = self:GetQuestZone(questID)
    return zone and zone.mapID
end

-- Blizzard's achievement tree, read once per category.
local categoryTree, categoryPos = {}, nil

local function CategoryPos(id)
    if not categoryPos then
        categoryPos = {}
        for i, c in ipairs(GetCategoryList() or {}) do categoryPos[c] = i end
        if next(categoryPos) == nil then categoryPos = nil end
    end
    return categoryPos and categoryPos[id] or 1e6 + id
end

-- An achievement's category as { top title, top position, subcategory title, subcategory position }, the last
-- two nil when the category has no parent; nil when the client has no such category.
function SourceManager:GetAchievementCategoryPath(achievementID)
    local cat = GetAchievementCategory(achievementID)
    local c = cat and categoryTree[cat]
    if c or not cat then return c end
    local topName, parent = GetCategoryInfo(cat)
    if not topName then return nil end
    local topID, subID, subName = cat, nil, nil
    while parent and parent > 0 do
        local name, up = GetCategoryInfo(parent)
        if not name then break end
        topID, topName, subID, subName, parent = parent, name, topID, topName, up
    end
    c = { topName, CategoryPos(topID), subName, subID and CategoryPos(subID) }
    if categoryPos then categoryTree[cat] = c end
    return c
end

-- What this character carries, read from the game on each call: gold in copper, then the amount of a currency
-- (false without currency info) or of an item in bags and reagent bank as a merchant counts them.
function SourceManager:GetWalletGold()
    return GetMoney()
end

-- kind is "cur" (a currency) or "item".
function SourceManager:GetWalletCount(kind, id)
    if kind == "cur" then
        local info = C_CurrencyInfo.GetCurrencyInfo(id)
        return info and info.quantity or false
    end
    return C_Item.GetItemCount(id, false, false, true)
end

-- Whether a currency moves between the account's characters.
function SourceManager:IsCurrencyTransferable(currencyID)
    return C_CurrencyInfo.IsAccountTransferableCurrency(currencyID) and true or false
end

function SourceManager:RequestOtherCharacterCurrencies()
    C_CurrencyInfo.RequestCurrencyDataForAccountCharacters()
end

-- Another character's biggest holding of a currency, from account data already received: its name (the full
-- name when two results share one), amount and the currency's icon. Nothing when the data is not ready or no
-- one else holds any.
function SourceManager:GetOtherCharacterCurrency(currencyID)
    if not C_CurrencyInfo.IsAccountCharacterCurrencyDataReady() then return nil end
    local rows = C_CurrencyInfo.FetchCurrencyDataFromAccountCharacters(currencyID) or {}
    local me, best = UnitGUID("player"), nil
    for _, r in ipairs(rows) do
        if r.characterGUID ~= me and r.quantity > 0 and (not best or r.quantity > best.quantity) then best = r end
    end
    if not best then return nil end
    local info = C_CurrencyInfo.GetCurrencyInfo(currencyID)
    local icon = info and info.iconFileID
    for _, r in ipairs(rows) do
        if r ~= best and r.characterName == best.characterName then
            return best.fullCharacterName, best.quantity, icon
        end
    end
    return best.characterName, best.quantity, icon
end

-------------------------------------------------------------------------------
-- Initialization
-------------------------------------------------------------------------------

function SourceManager:Initialize()
    if sourceManagerInitialized then return end
    sourceManagerInitialized = true

    if HA.RefreshFactionQuestSources then HA.RefreshFactionQuestSources() end
    EnsureProvidersRegistered()
    HookCompletionCacheInvalidation()

    local stats = self:GetStats()

    if HA.Addon then
        HA.Addon:Debug("SourceManager initialized (" .. #providerOrder .. " providers)")
        HA.Addon:Debug("  Quest sources:", stats.quests)
        HA.Addon:Debug("  Achievement sources:", stats.achievements)
        HA.Addon:Debug("  Profession sources:", stats.professions)
        HA.Addon:Debug("  Event sources:", stats.events)
        HA.Addon:Debug("  Drop sources:", stats.drops)
    end
end

-------------------------------------------------------------------------------
-- Module Registration
-------------------------------------------------------------------------------

if HA.Addon then
    HA.Addon:RegisterModule("SourceManager", SourceManager)
end

