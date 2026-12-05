--[[
    Homestead - Constants
    Defines icons, colors, text strings, and configuration defaults

    A complete housing collection, vendor, and progress tracker for WoW
]]

local ADDON_NAME, HA = ...

-- Addon namespace
HA.Constants = {}
local Constants = HA.Constants

-- Retired or unreleased decor stays excluded when old saves or live discovery contain it.
Constants.ExcludedDecorItems = {
    [253244] = true,
    [253254] = true,
    [253255] = true,
    [253256] = true,
    [253257] = true,
    [253290] = true,
    [253291] = true,
    [253292] = true,
    [253293] = true,
    [253294] = true,
    [253295] = true,
    [253296] = true,
    [253297] = true,
    [263239] = true,
    [263241] = true,
    [263242] = true,
    [263243] = true,
    [263292] = true,
    [263293] = true,
    [263294] = true,
    [263295] = true,
    [263296] = true,
    [263297] = true,
    [263298] = true,
    [263299] = true,
    [263300] = true,
    [263301] = true,
    [263302] = true,
    [263303] = true,
    [264384] = true,
    [264680] = true,
    [264681] = true,
    [264682] = true,
    [264683] = true,
    [264684] = true,
    [264685] = true,
    [264686] = true,
    [264687] = true,
    [264688] = true,
    [264689] = true,
    [264690] = true,
    [264691] = true,
    [265387] = true,
    [265388] = true,
    [265389] = true,
    [265390] = true,
    [265391] = true,
    [265392] = true,
    [265393] = true,
    [265394] = true,
    [265395] = true,
    [265396] = true,
    [265397] = true,
    [265398] = true,
    [265544] = true,
    [265545] = true,
    [265546] = true,
    [265547] = true,
    [265548] = true,
    [265549] = true,
    [265550] = true,
    [265551] = true,
    [265552] = true,
    [265553] = true,
}

-------------------------------------------------------------------------------
-- Version Info
-------------------------------------------------------------------------------
Constants.VERSION = "2.20.0"
Constants.RELEASE_DATE = "2026-12-01"   -- ISO YYYY-MM-DD. Bump alongside VERSION.
Constants.ADDON_NAME = "Homestead"
Constants.ADDON_SHORT = "HS"
Constants.WELCOME_SEEN_VERSION_MAX = 4

-- Texture path derived from the folder WoW loaded us from: "Homestead" when
-- installed from CurseForge, "Homestead_DevBuild" for the local dev build.
-- Never hardcode the addon folder name in a texture path.
Constants.TEXTURE_ROOT = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Textures\\"

-- Whether the Decor Browser is reachable by the player. To turn it on for everyone,
-- make this return true.
function Constants.IsDecorBrowserAvailable()
    return ADDON_NAME == "Homestead_DevBuild"
end

-------------------------------------------------------------------------------
-- Icon Definitions
-- These represent the various states a decor item can be in
-- Using WoW housing-style icons where available
-------------------------------------------------------------------------------
Constants.Icons = {
    -- Collection status icons (using housing/furniture style icons)
    COLLECTED = "Interface\\RaidFrame\\ReadyCheck-Ready",               -- Green checkmark
    COLLECTED_PLACED = "Interface\\ICONS\\INV_Misc_Furniture_Chair_03", -- Placed furniture
    NOT_COLLECTED = "Interface\\RaidFrame\\ReadyCheck-NotReady",        -- Red X
    HOMESTONE_BASE = { atlas = "homestone-minimap-icon" },
    HOMESTONE_INNERGLOW = { atlas = "homestone-minimap-icon-innerglow" },

    -- Source type icons (shown when not collected)
    PURCHASABLE = "Interface\\GossipFrame\\VendorGossipIcon",           -- Gold bag (vendor)
    CRAFTABLE = "Interface\\ICONS\\INV_Misc_Furniture_Anvil_01",        -- Crafting anvil
    ACHIEVEMENT_REWARD = "Interface\\AchievementFrame\\UI-Achievement-TinyShield",
    DROP_SOURCE = "Interface\\ICONS\\INV_Misc_Bone_Skull_01",
    QUEST_REWARD = "Interface\\GossipFrame\\AvailableQuestIcon",
    REPUTATION = "Interface\\ICONS\\Achievement_Reputation_01",
    TREASURE_SOURCE = "Interface\\ICONS\\INV_Misc_Treasurechest01",

    -- Special status icons
    HAS_DYE_SLOTS = "Interface\\ICONS\\INV_Inscription_Pigment_Bug01",
    WARBOUND = "Interface\\ICONS\\Spell_ChargePositive",

    -- UI icons
    -- Custom icon in Textures folder (user provides icon.png or icon.tga)
    MINIMAP = Constants.TEXTURE_ROOT .. "HomesteadMinimap",
}

-- Atlas-based icons (WoW 12.0+ housing atlases if available)
-- These will be checked and used if they exist
Constants.Atlases = {
    COLLECTED = "UI-HUD-MicroMenu-Questlog-Mouseover",  -- fallback atlas
    NOT_COLLECTED = "UI-HUD-MicroMenu-Questlog-Disabled",
}

-- Source type badge atlases for catalog overlay (confirmed in 12.0.1 spike)
Constants.SourceBadgeAtlas = {
    vendor      = "auctionhouse-icon-coin-gold",
    quest       = "QuestNormal",
    achievement = "UI-Achievement-Shield-NoPoints",
    profession  = "UI-HUD-MicroMenu-Professions-Mouseover",
    event       = "UI-HUD-Calendar-1-Up",
    drop        = "Crosshair_lootall_64",
    shop        = "hearthsteel-icon-32x32",
    talebound   = "UI-HUD-MicroMenu-GameMenu-Mouseover",
    hearthsteel = "hearthsteel-icon-32x32",
    treasure    = "VignetteLoot",
}

-------------------------------------------------------------------------------
-- Color Definitions (RGBA format)
-------------------------------------------------------------------------------
Constants.Colors = {
    -- Status colors
    COLLECTED = { r = 0.0, g = 0.8, b = 0.0, a = 1.0 },        -- Green
    COLLECTED_PLACED = { r = 0.0, g = 0.5, b = 1.0, a = 1.0 }, -- Blue
    IN_BAGS_UNLEARNED = { r = 1.0, g = 0.82, b = 0.0, a = 1.0 }, -- Yellow
    NOT_COLLECTED = { r = 0.8, g = 0.0, b = 0.0, a = 1.0 },    -- Red

    -- Source colors
    VENDOR = { r = 1.0, g = 0.82, b = 0.0, a = 1.0 },          -- Gold
    CRAFT = { r = 1.0, g = 0.5, b = 0.0, a = 1.0 },            -- Orange
    ACHIEVEMENT = { r = 1.0, g = 1.0, b = 0.0, a = 1.0 },      -- Yellow
    DROP = { r = 0.6, g = 0.6, b = 0.6, a = 1.0 },             -- Gray
    QUEST = { r = 1.0, g = 1.0, b = 0.0, a = 1.0 },            -- Yellow
    REPUTATION = { r = 0.0, g = 0.7, b = 0.0, a = 1.0 },       -- Dark Green

    -- Faction colors
    ALLIANCE = { r = 0.0, g = 0.44, b = 0.87, a = 1.0 },       -- Blue
    HORDE = { r = 0.77, g = 0.12, b = 0.23, a = 1.0 },         -- Red
    NEUTRAL = { r = 1.0, g = 0.82, b = 0.0, a = 1.0 },         -- Gold

    -- UI colors
    HIGHLIGHT = { r = 1.0, g = 1.0, b = 1.0, a = 0.3 },
    BACKGROUND = { r = 0.0, g = 0.0, b = 0.0, a = 0.8 },
}

-------------------------------------------------------------------------------
-- Text Strings (used for tooltip and UI text)
-- These can be localized later via the Locale system
-------------------------------------------------------------------------------
Constants.Text = {
    -- Collection status
    COLLECTED = "Collected",
    COLLECTED_PLACED = "Collected (Placed)",
    NOT_COLLECTED = "Not Collected",

    -- Source descriptions
    SOURCE_VENDOR = "Available from vendor",
    SOURCE_CRAFT = "Can be crafted",
    SOURCE_ACHIEVEMENT = "Achievement reward",
    SOURCE_DROP = "World drop",
    SOURCE_QUEST = "Quest reward",
    SOURCE_REPUTATION = "Reputation reward",

    -- Special status
    HAS_DYE_SLOTS = "Can be dyed",
    COLORABLE = "Colorable",
    WARBOUND = "Warbound",

    -- Tooltip headers
    TOOLTIP_HEADER = "|cFF00FF00[Housing Addon]|r",

    -- UI labels
    UI_DECOR_BROWSER = "Decor Browser",
    UI_VENDOR_TRACER = "Vendor Tracer",
    UI_COLOR_TRACKER = "Color Tracker",
    UI_EXPORT = "Export Data",
    UI_OPTIONS = "Options",
}

-------------------------------------------------------------------------------
-- Source Types
-------------------------------------------------------------------------------
Constants.SourceTypes = {
    VENDOR = "vendor",
    CRAFT = "craft",
    ACHIEVEMENT = "achievement",
    DROP = "drop",
    QUEST = "quest",
    REPUTATION = "reputation",
    EVENT = "event",
    PROMOTION = "promotion",
    UNKNOWN = "unknown",
}

-------------------------------------------------------------------------------
-- Geography Mapping
-------------------------------------------------------------------------------

-- Zones that are hard faction-locked (players of the opposite faction cannot
-- access vendors there). Used by VendorFilter as a fallback when a vendor's
-- faction field is nil or "Neutral" but the zone itself is faction-gated.
-- Values: "Alliance" or "Horde"
Constants.ZoneToFactionMap = {
    -- Warlords of Draenor — Garrisons
    [582] = "Alliance",   -- Lunarfall (Alliance Garrison, Shadowmoon Valley)
    [525] = "Horde",      -- Frostwall (Horde Garrison, Frostfire Ridge)

    -- Warlords of Draenor — Ashran faction hubs
    [622] = "Alliance",   -- Stormshield
    [624] = "Horde",      -- Warspear

    -- Battle for Azeroth — Faction capital cities
    [1161] = "Alliance",  -- Boralus
    [1165] = "Horde",     -- Dazar'alor

    -- The War Within — Housing neighborhoods (thematic, not hard-locked)
    [2352] = "Alliance",  -- Founder's Point
    [2351] = "Horde",     -- Razorwind Shores
}

-- Each housing neighborhood hub mapped to the other one. Some hub vendors use a
-- different NPC ID in each hub, and saved scans from older versions can hold one
-- ID's record at the other hub's position.
local OTHER_NEIGHBORHOOD_HUB = {
    [2352] = 2351,
    [2351] = 2352,
}

-- True when a vendor listed in one neighborhood hub has a saved scan placed in
-- the other hub. That scan position is not used for the vendor.
function Constants.IsScanInOtherNeighborhoodHub(vendorMapID, scannedMapID)
    return vendorMapID ~= nil and OTHER_NEIGHBORHOOD_HUB[vendorMapID] == scannedMapID
end

-- Housing neighborhood maps are instances: their coordinates overlap real continent space,
-- so the minimap nearby-zone scan neither offers them as siblings nor scans from inside one.
Constants.InstancedNeighborhoodMaps = {
    [2351] = true,  -- Razorwind Shores
    [2352] = true,  -- Founder's Point
}

-- Canonical zone-to-continent map consumed by VendorDatabase, BadgeCalculation,
-- and scanner inference paths.
Constants.ZoneToContinentMap = {
    [17] = 13,
    [21] = 13,
    [23] = 13,
    [24] = 13,
    [25] = 13,
    [27] = 13,
    [32] = 13,
    [36] = 13,
    [47] = 13,     -- Duskwood (parent chain 47;13)
    [48] = 13,
    [50] = 13,     -- Northern Stranglethorn
    [56] = 13,
    [57] = 12,     -- Teldrassil (parent chain 57;12)
    [62] = 12,     -- Darkshore
    [69] = 12,
    [70] = 12,
    [71] = 12,     -- Tanaris
    [77] = 12,     -- Felwood
    [80] = 12,     -- Moonglade (Lunar Festival vendor)
    [81] = 12,     -- Silithus (Chamber of Heart interior is 1473 below)
    [84] = 13,
    [85] = 12,
    [87] = 13,
    [88] = 12,
    [89] = 12,
    [90] = 13,
    [94] = 13,
    [95] = 13,
    [97] = 12,     -- Azuremyst Isle
    [102] = 101,   -- Zangarmarsh
    [107] = 101,   -- Nagrand (Outland)
    [110] = 13,
    [111] = 101,   -- Shattrath
    [114] = 113,
    [115] = 113,
    [116] = 113,
    [117] = 113,
    [118] = 113,   -- Icecrown
    [119] = 113,
    [120] = 113,
    [121] = 113,
    [125] = 113,
    [127] = 113,
    [217] = 13,
    [218] = 13,    -- Ruins of Gilneas
    [224] = 13,
    [241] = 13,
    [242] = 13,
    [369] = 13,    -- Bizmo's Brawlpub
    [371] = 424,
    [376] = 424,
    [379] = 424,
    [388] = 424,
    [390] = 424,
    [407] = 12,
    [418] = 424,
    [500] = 13,    -- Deeprun Tram
    [503] = 12,    -- Brawl'gar Arena
    [504] = 424,   -- Isle of Thunder
    [525] = 572,
    [534] = 572,   -- Tanaan Jungle
    [535] = 572,
    [539] = 572,
    [542] = 572,
    [543] = 572,
    [550] = 572,
    [554] = 424,   -- Timeless Isle
    [582] = 572,
    [588] = 572,   -- Ashran
    [590] = 572,
    [622] = 572,
    [624] = 572,
    [626] = 619,
    [627] = 619,
    [628] = 619,   -- Dalaran - The Underbelly
    [630] = 619,
    [634] = 619,
    [641] = 619,
    [646] = 619,   -- Broken Shore
    [647] = 619,
    [650] = 619,
    [652] = 619,   -- Thunder Totem (sub-zone)
    [680] = 619,
    [695] = 619,
    [702] = 619,
    [709] = 619,
    [717] = 619,
    [720] = 619,
    [726] = 619,
    [734] = 619,
    [735] = 619,   -- Hall of the Guardian interior (Mage Order Hall, child of Dalaran 627)
    [739] = 619,
    [745] = 619,   -- Trueshot Lodge
    [747] = 619,
    [750] = 619,   -- Thunder Totem
    [830] = 905,   -- Krokuun (Argus)
    [831] = 905,   -- The Vindicaar (Argus, sub-map of Krokuun)
    [862] = 875,
    [863] = 875,
    [864] = 875,
    [882] = 905,   -- Eredath (Argus)
    [885] = 905,   -- Mac'Aree (Argus)
    [895] = 876,
    [896] = 876,
    [940] = 905,   -- Mac'Aree (Argus)
    [942] = 876,
    [1161] = 876,
    [1164] = 875,  -- Zuldazar
    [1165] = 875,
    [1186] = 13,   -- Blackrock Depths
    [1460] = 876,  -- Mechagon
    [1462] = 876,
    [1473] = 12,   -- Chamber of Heart (Silithus)
    [1525] = 1550,
    [1530] = 424,  -- Shrine of Two Moons
    [1533] = 1550,
    [1536] = 1550,
    [1543] = 1550,
    [1565] = 1550,
    [1670] = 1550,
    [1699] = 1550,
    [1701] = 1550, -- Heart of the Forest (Night Fae covenant hall; client parent is Ardenweald 1565)
    [1961] = 1550, -- Korthia
    [2022] = 1978,
    [2023] = 1978,
    [2024] = 1978,
    [2025] = 1978,
    [2112] = 1978,
    [2133] = 1978,
    [2151] = 1978,
    [2200] = 1978,
    [2213] = 2274, -- City of Threads
    [2214] = 2274,
    [2215] = 2274,
    [2216] = 2274, -- City of Threads - Lower
    [2239] = 1978,
    [2248] = 2274,
    [2255] = 2274,
    [2338] = 2274, -- Smuggler's Coast
    [2339] = 2274,
    [2346] = 2274,
    [2350] = 2274, -- Arcantina
    [2351] = 12, -- Razorwind Shores
    [2352] = 13, -- Founder's Point
    [2393] = 2537, -- Murder Row (Midnight Silvermoon)
    [2395] = 2537, -- Midnight Silvermoon (zone parent)
    [2405] = 2537, -- Voidstorm (Midnight)
    [2406] = 2274, -- Liberation of Undermine (dungeon)
    [2413] = 2537, -- Harandar (Midnight)
    [2437] = 2537, -- Zul'Aman (Midnight)
    [2444] = 2537, -- Slayer's Rise (Midnight)
    [2472] = 2274, -- Tazavesh
    [2509] = 2537, -- Vaults of Atal'Utek (12.1 dungeon; UiMap parent 2512 per game data)
    [2512] = 2537, -- The Coiled Isle (12.1; continentMapID 2537 per game data)
    [2541] = 2537, -- Arcantina (parent chain 2541;2537)
    [2576] = 2537, -- The Den / Harandar sub-zone (Midnight)
    [2599] = 2537, -- Umbral Base Camp (parent chain 2599;2405;2537, parent Founder's Point)
    [2600] = 2537, -- Naigtal (Voidstorm)
    [2694] = 2537, -- Harandar (Midnight)
    [15958] = 2537, -- Voidstorm (Midnight)
}

Constants.ContinentNames = {
    [12] = "Kalimdor",
    [13] = "Eastern Kingdoms",
    [101] = "Outland",
    [113] = "Northrend",
    [424] = "Pandaria",
    [572] = "Draenor",
    [619] = "Broken Isles",
    [905] = "Argus",
    [875] = "Zandalar",
    [876] = "Kul Tiras",
    [1550] = "Shadowlands",
    [1978] = "Dragon Isles",
    [2274] = "Khaz Algar",
    [2537] = "Midnight",
}

Constants.ContinentToExpansion = {
    [12] = "Classic",               -- Kalimdor
    [13] = "Classic",               -- Eastern Kingdoms
    [101] = "The Burning Crusade",  -- Outland
    [113] = "Wrath of the Lich King", -- Northrend
    [424] = "Mists of Pandaria",    -- Pandaria
    [572] = "Warlords of Draenor",  -- Draenor
    [619] = "Legion",               -- Broken Isles
    [905] = "Legion",               -- Argus
    [875] = "Battle for Azeroth",   -- Zandalar
    [876] = "Battle for Azeroth",   -- Kul Tiras
    [1550] = "Shadowlands",         -- Shadowlands
    [1978] = "Dragonflight",        -- Dragon Isles
    [2274] = "The War Within",      -- Khaz Algar
    [2537] = "Midnight",            -- Midnight (Silvermoon / Blood Elf zones)
}

-- Expansions newest first, each with its LE_EXPANSION_ name.
Constants.EXPANSION_ORDER = {
    { "Midnight", "MIDNIGHT" }, { "The War Within", "WAR_WITHIN" }, { "Dragonflight", "DRAGONFLIGHT" },
    { "Shadowlands", "SHADOWLANDS" }, { "Battle for Azeroth", "BATTLE_FOR_AZEROTH" }, { "Legion", "LEGION" },
    { "Warlords of Draenor", "WARLORDS_OF_DRAENOR" }, { "Mists of Pandaria", "MISTS_OF_PANDARIA" },
    { "Cataclysm", "CATACLYSM" }, { "Wrath of the Lich King", "WRATH_OF_THE_LICH_KING" },
    { "The Burning Crusade", "BURNING_CRUSADE" }, { "Classic", "CLASSIC" },
}

-- Profession skill tiers, oldest first, as the start of a recipe's skill tier name.
Constants.PROFESSION_TIERS = { "Classic", "Outland", "Northrend", "Cataclysm", "Pandaria", "Draenor", "Legion",
    "Battle for Azeroth", "Shadowlands", "Dragon Isles", "Khaz Algar", "Midnight" }

-- Midnight profession shop-sign vendors: npcID -> the achievement that opens the
-- sign they sell. The achievement is shared across the account, and each vendor's
-- map pin is hidden only when no character on the account has it.
Constants.ProfessionSignVendors = {
    [243359] = 42788,   -- Melaris: Alchemizing at Midnight
    [241451] = 42792,   -- Eriden: Blacksmithing at Midnight
    [257914] = 42795,   -- Quelis: Cooking at Midnight
    [243350] = 42787,   -- Lyna: Enchanting at Midnight
    [241453] = 42798,   -- Yatheon: Engineering at Midnight
    [258507] = 42797,   -- Mowaia: Fishing at Midnight
    [256026] = 42793,   -- Irodalmin: Herbalism at Midnight
    [243555] = 42796,   -- Lelorian: Inscribing at Midnight
    [258480] = 42789,   -- Amwa'ana: Jewelcrafting at Midnight
    [243531] = 42786,   -- Zaralda: Leatherworking at Midnight
    [258540] = 42791,   -- Hawli: Mining at Midnight
    [256009] = 42790,   -- Rendron: Skinning at Midnight
    [243353] = 42794,   -- Deynna: Tailoring at Midnight
}

-- The same achievements as a set, for re-checking their verdicts when account
-- achievement data arrives.
Constants.ProfessionSignAchievements = {}
for _, achievementID in pairs(Constants.ProfessionSignVendors) do
    Constants.ProfessionSignAchievements[achievementID] = true
end

-------------------------------------------------------------------------------
-- Vertical Zone Siblings (for minimap elevation arrows)
-- Maps zones that are vertically stacked in the same physical location.
-- Key: player's mapID, Value: { [vendorMapID] = "above"|"below" }
-- "above" means the vendor is above the player; "below" means below.
-------------------------------------------------------------------------------

Constants.VerticalSiblings = {
    -- City of Threads (2213) / City of Threads - Lower (2216)
    [2213] = { [2216] = "below" },
    [2216] = { [2213] = "above" },
    -- Dalaran / Underbelly
    [627] = { [628] = "below" },
    [628] = { [627] = "above" },
}

-- zones that keep their own badge on the continent map instead of
-- rolling up to the zone below the continent. Key: vendor map, value: the
-- badge key it counts under. Undermine's zone and its dungeon map both hang off
-- The Ringing Deeps in the client, but read as a place of their own.
Constants.ContinentBadgeOverrides = {
    [2346] = 2346, -- Undermine
    [2406] = 2346, -- Liberation of Undermine (dungeon map) counts as Undermine
}

function Constants.GetElevationDirection(playerMapID, vendorMapID)
    local siblings = Constants.VerticalSiblings[playerMapID]
    return siblings and siblings[vendorMapID]
end

-------------------------------------------------------------------------------
-- Overlay Configuration
-------------------------------------------------------------------------------
Constants.Overlay = {
    -- Default icon size
    ICON_SIZE = 14,

    -- Position anchor (can be: TOPLEFT, TOPRIGHT, BOTTOMLEFT, BOTTOMRIGHT, CENTER)
    DEFAULT_ANCHOR = "TOPLEFT",

    -- Offset from anchor point. Negative values cause the icon to poke
    -- outside the corner (like Blizzard's crafting quality gem).
    -- GetAnchorOffsets in Overlay/overlay.lua mirrors signs for non-TOPLEFT
    -- anchors so this stays consistent across all four corners.
    OFFSET_X = -2,
    OFFSET_Y = 2,

    -- Update throttle (seconds between updates)
    UPDATE_THROTTLE = 0.1,

    -- Frame strata for overlays
    STRATA = "HIGH",

    -- Frame level offset from parent
    LEVEL_OFFSET = 10,
}

-------------------------------------------------------------------------------
-- Default Options
-------------------------------------------------------------------------------
Constants.Defaults = {
    profile = {
        -- General settings
        debug = false,
        useParsedSources = false,  -- Gate parsed sources in tooltip/source display
        minimap = {
            hide = false,
        },

        -- Overlay settings
        overlay = {
            enabled = true,
            showOnBags = true,
            showOnBank = true,
            showOnMerchant = true,
            showOnAuctionHouse = true,
            showOnHousingCatalog = true,
            showAccessibilityGlow = true,
            ownedItemStyle = "default",
            iconSize = 14,
            iconAnchor = "TOPLEFT",
        },

        -- Tooltip settings
        tooltip = {
            enabled = true,
            showOwned = true,
            showSource = true,
            showAllSources = true,  -- Show all sources vs primary only
            -- showQuantity removed: C_HousingCatalog.quantity returns 0 after /reload until catalog opens
            showDyeSlots = true,
            showRequirements = true,  -- Show acquisition requirements (rep, quest, etc.)
        },

        -- Vendor tracer settings
        vendorTracer = {
            showMapPins = true,
            showMinimapPins = true,
            minimapCrossZoneMode = "auto",            -- auto|off|on for nearby-zone minimap pins
            useTomTom = true,
            useNativeWaypoints = true,
            autoWaypoint = false,
            showVendorDetails = true,
            showVendorPinItemDetails = true,  -- gates the pin-tooltip enrichment (icons, cost column, vendor-only count) as a unit
            navigateModifier = "shift",  -- shift, ctrl, alt, or none
            showOppositeFaction = true,  -- Show vendors for opposite faction with faction emblem
            pinColorPreset = "default",              -- Color preset key or "custom"
            pinColorCustom = { r = 1, g = 1, b = 1 }, -- RGB for custom pin color
            pinIconSize = 10,                          -- Base icon size for world map pins (8-18)
            minimapIconSize = 12,                      -- Minimap pin size (8-24)
            showPinCounts = true,                      -- Show collected/total counts on vendor pins
            worldMapZoneBadges = false,                -- Show zone-level badges on world map instead of continent totals
            showMapSidePanel = false,                  -- Show vendor list panel on world map
            mapSidePanelSourceFilter = "all",          -- Item source filter for map side panel counts/grid
            integrateMapBorder = true,                 -- Integrate panel with map frame border (disable for custom UIs)
            sidePanelPoppedOut = false,                 -- Panel is detached from world map
            sidePanelPosition = nil,                   -- {point, x, y} saved on drag stop
            sidePanelHeight = nil,                     -- Saved detached height for /reload restore
            showEventVendors = true,                   -- Show seasonal event vendor pins when events are active
            -- showUnverifiedVendors removed: no vendors use the unverified flag
            hideCompletedVendorPins = false,            -- hide map/minimap pins for fully-collected vendors
        },

        -- per-source world-map/minimap pin visibility, exposed via
        -- Blizzard's world map filter dropdown (Homestead section). Absent
        -- key = shown (default ON) — only an explicit `false` is ever
        -- written, and toggling a source back ON removes the key rather
        -- than storing `true`, so SavedVariables only grows for players who
        -- actually turn something off. Declared as an empty table (not
        -- pre-populated per source, since the source list is read live from
        -- VendorMapPins.pinSourceProviders): Foundry.DB's applyDefaults
        -- still materializes db.profile.mapFilters as a real table for
        -- every profile via its table-default handling, it just never
        -- seeds any concrete keys into it.
        mapFilters = {},

        -- Endeavors settings
        endeavors = {
            showMilestoneXP = true,
        },

        -- Vendor scanning settings
        vendorScanning = {
            enabled = true,  -- Auto-scan merchants for housing decor data
        },

        -- Decor Browser. position is absent until the player moves the window.
        browser = {
            hideNA = false,
            tipSeen = false,
            model3D = true,  -- the item page's 3D preview
        },

        -- Version-check notifications
        versionCheck = {
            notify = true,
        },
    },
    global = {
        -- Scanned vendor data from VendorScanner
        scannedVendors = {},  -- [npcID] = { npcID, name, mapID, coords, decor, ... }
        -- Persistent no-decor vendor tracking (survives ClearScannedData)
        noDecorVendors = {},  -- [npcID] = { name, confirmedAt, itemCount, inDatabase, scanConfidence, confirmCount }
        -- Discovered initiative ID → theme mappings (high-confidence matches only)
        discoveredInitiativeThemes = {},  -- [initiativeID] = themeName
        -- NPC ID corrections detected when visiting vendors
        npcIDCorrections = {},  -- [vendorName] = { oldID, newID, correctedAt }
        -- Coordinate updates detected when visiting vendors at new locations
        coordsUpdates = {},     -- [vendorName] = { mapID, x, y, updatedAt }
        -- change-detection stamp only — the full parsed payload
        -- (sources, decorID, raw sourceText) is owned by catalogItems below.
        parsedSources = {},          -- [itemID] = { sourceHash, lastParsed }
        -- Locale-learned vendor names for cross-reference
        vendorNameByLocale = {},     -- [locale] = { [normalizedName] = {npcID, scanCount, lastSeen} }
        -- Canonical per-item store (CatalogStore)
        catalogItems = {},           -- [itemID] = { isOwned, name, decorID, sources, requirements, ... }
        schemaVersion = 1,           -- Incremented by migrations
        lastSeenVersion = "",        -- Last version player acknowledged in What's New
        suppressWhatsNewUntil = "",  -- Skip auto-popup for this specific version
    },
}

-------------------------------------------------------------------------------
-- Events to Monitor
-------------------------------------------------------------------------------
Constants.Events = {
    -- Housing events
    "HOUSING_STORAGE_UPDATED",
    "HOUSING_DECOR_PLACE_SUCCESS",
    "HOUSING_DECOR_REMOVED",

    -- Endeavour events
    "NEIGHBORHOOD_INITIATIVE_UPDATED",
    "INITIATIVE_TASK_COMPLETED",
    "INITIATIVE_COMPLETED",

    -- UI events
    "BAG_UPDATE",
    "BAG_UPDATE_DELAYED",
    "MERCHANT_SHOW",
    "MERCHANT_CLOSED",
    "AUCTION_HOUSE_SHOW",
    "AUCTION_HOUSE_CLOSED",

    -- Player events
    "PLAYER_LOGIN",
    "PLAYER_ENTERING_WORLD",
}

-------------------------------------------------------------------------------
-- Slash Commands
-------------------------------------------------------------------------------
Constants.SlashCommands = {
    PRIMARY = "/hs",
    SECONDARY = "/homestead",
}

-- Constants are attached to the addon namespace (HA)
