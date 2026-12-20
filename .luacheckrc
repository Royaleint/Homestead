std = "none"
max_line_length = false

globals = {
    -- Addon globals (intentionally written)
    "Homestead",
    "HomesteadMinimapButton",
    "HomesteadMapSidePanelTooltip",
    "HomesteadVendorMapPinsTooltip",
    "HomesteadVendorMapPinsWaresTooltip",
    "HomesteadBrowserTooltip",
    "HomesteadBrowserDisplay",
    "SlashCmdList",
    "SLASH_HOMESTEAD1", "SLASH_HOMESTEAD2",
    "BINDING_HEADER_HOMESTEAD",
    "BINDING_NAME_HOMESTEAD_TOGGLE_BROWSER",
    -- SavedVariables (created by WoW, read/written by addon)
    "HomesteadDB",
}

read_globals = {
    -- Lua builtins
    "_G", "next",
    "pairs", "ipairs", "type", "select", "unpack",
    "tonumber", "tostring", "print", "format",
    "tinsert", "tremove", "wipe", "strsplit",
    "time", "date", "math", "string", "table",
    "error", "pcall", "rawget", "rawset", "setmetatable", "getmetatable",
    "issecretvalue", -- Midnight combat-secrecy probe
    "GetBuildInfo",
    "GetAchievementCategory", "GetCategoryInfo", "GetCategoryList",
    "IsPublicTestClient", -- cost-evidence environment (retail/ptr)

    -- WoW constants
    "BANK_CONTAINER",
    "MIN_CHARACTER_SEARCH", -- search letter threshold, 1 in koKR, zhCN and zhTW
    "MERCHANT_ITEMS_PER_PAGE",
    "RETRIEVING_ITEM_INFO",

    -- WoW frames/UI
    "BackdropTemplateMixin",
    "ChatFontNormal",
    "ContainerFrameCombinedBags", "ContainerFrameContainer",
    "CreateFrame", "CreateFont", "CreateVector2D",
    "DEFAULT_CHAT_FRAME",
    "CreateDataProvider",
    "CreateFromMixins",
    "CreateScrollBoxListLinearView", "CreateScrollBoxListGridView",
    "CreateColor", "CreateAnchor", "CreateAtlasMarkup", "SecondsToTime",
    "CreateFramePool", "CreateUnsecuredRegionPoolInstance",
    "EventRegistry",
    "FrameUtil", "TextSizeManager",
    "EventUtil", -- EventUtil.ContinueOnAddOnLoaded (Blizzard_SharedXML/EventUtil.lua)
    "GameFontHighlight", "GameFontHighlightSmall",
    "GameFontNormal", "GameFontNormalLarge", "GameFontNormalHuge2", "GameFontNormalSmall",
    "GameTooltip", "GameTooltip_Hide",
    "GameTooltip_AddNormalLine", "GameTooltip_SetTitle", "HOUSING_DECOR_FIRST_ACQUISITION_FORMAT",
    "HOUSING_DECOR_FIRST_ACQUISITION_AVAILABLE",
    "GameTooltip_AddColoredLine", "GameTooltip_AddColoredDoubleLine", "GameTooltip_AddHighlightLine",
    "CAMERA_TRANSITION_TYPE_IMMEDIATE", "CAMERA_MODIFICATION_TYPE_DISCARD",
    "NORMAL_FONT_COLOR", "Item", "ContinuableContainer",
    "ItemRefTooltip", "HandleModifiedItemClick", "IsModifiedClick",
    "SetItemRef", "LinkUtil", "LinkTypes", "PlayerIsTimerunning", "HousingDashboardFrame",
    "MerchantFrame", "MerchantFrameTab1", "MerchantFrameTab2",
    "MerchantNextPageButton", "MerchantPrevPageButton",
    "InterfaceOptions_AddCategory",
    "Settings", "SetPortraitTextureFromCreatureDisplayID",
    "ShoppingTooltip1", "ShoppingTooltip2",
    "ScrollBoxConstants",
    "BaseScrollBoxEvents",
    "ScrollUtil",
    "ScrollBoxListViewMixin",
    "TooltipDataProcessor",
    "UIParent",
    "MapCanvasDataProviderMixin",
    "Menu",
    "MenuUtil",
    "Mixin",
    "NineSliceUtil",
    "PixelUtil",
    "PlaySound",
    "OpenWorldMap",
    "WorldMapFrame",
    -- Templates
    "BackdropTemplate",
    "InputBoxTemplate",
    "UIPanelButtonTemplate", "UIPanelCloseButton",
    "UIPanelScrollFrameTemplate",

    -- WoW API (C_ namespaces)
    "C_AddOns",
    "C_AchievementInfo",
    "C_Calendar",
    "C_ChatInfo",
    "C_Container",
    "C_CurrencyInfo",
    "C_DateAndTime",
    "C_DateInfo",
    "C_EncounterJournal",  -- EJ-anchored drop pins
    "EJ_GetEncounterInfo",  -- drop group names
    "C_GossipInfo",
    "C_Housing",
    "C_AreaPoiInfo",
    "C_HousingCatalog",
    "C_ColorOverrides",
    "C_Item",
    "C_Map",
    "C_MerchantFrame",
    "C_MajorFactions",
    "C_QuestLog",
    "C_QuestInfoSystem",
    "C_Reputation",
    "C_SpellBook",
    "C_SuperTrack",
    "C_Texture",
    "C_TaxiMap",  -- flight point dodge candidates
    "C_Timer",
    "C_TooltipInfo",
    "C_TradeSkillUI",
    "Enum",
    "UiMapPoint",

    -- WoW API (functions)
    "GetAchievementCriteriaInfo", "GetAchievementInfo", "GetAchievementLink", "GetQuestLink",
    "GetItemCount", "GetItemInfo", "GetItemInfoInstant",
    "GetCoinTextureString",
    "GetCVarBool",  -- dungeon/delve entrance map-legend filter check
    "GetMerchantItemInfo", "GetMerchantItemLink", "GetMerchantNumItems",
    "GetLocale", "strcmputf8i",
    "GetMoney",
    "GetProfessions", "GetProfessionInfo", -- professionRank requirements
    "GetRealZoneText",
    "GetSubZoneText",
    "GetScreenWidth", "GetScreenHeight",
    "GetRealmName",
    "GetServerTime",
    "HaveQuestData",
    "GetTime",
    "strlenutf8",
    "HideUIPanel",
    "InCombatLockdown",
    "HousingModelPreviewFrame",
    "hooksecurefunc",
    "IsAddOnLoaded",
    "IsAltKeyDown", "IsControlKeyDown", "IsShiftKeyDown",
    "IsIndoors",
    "IsInGroup", "IsInRaid", "IsInInstance", "IsInGuild",
    "Lerp", "Saturate", -- Blizzard_SharedXMLBase/MathUtil.lua (zoom-growth curve)
    "OpenAllBags", "OpenBag",
    "SOUNDKIT",
    "ToggleAllBags", "ToggleBag", "ToggleWorldMap",
    "UnitFactionGroup", "UnitGUID", "UnitLevel", "UnitName",

    -- Ace3 / Libraries
    "LibStub",

    -- Optional external addons
    "Baganator",
    "KrowiEVU",
    "TomTom",
}

ignore = {"21[23]"}  -- Ace3 callback patterns

-- Vendored third-party libraries are linted in their own repos, not here. The
-- Foundry-1.0 embed is the one tracked lib in Libs/; exclude the whole
-- Libs/ tree so `luacheck .` covers only Homestead's own files.
--
-- luacheck doesn't honor .gitignore or skip dot-directories, so every other
-- gitignored tree that can hold a dev-only, non-shipped .lua fragment needs
-- an explicit exclude too, or the next dropped file re-breaks the lint gate.
exclude_files = {
    "Libs/",
    ".worktrees/",
    ".claude/reports/",
    "Home_Dev/",
}

-- Game globals the enUS locale reads for its own labels, with a literal fallback.
files["Locale/enUS.lua"] = {
    read_globals = {
        "GENERAL", "CLOSE", "MINIMAP_LABEL", "BLIZZARD_STORE", "WORLDMAP_BUTTON",
        "SHIFT_KEY_TEXT", "ALT_KEY_TEXT", "CTRL_KEY_TEXT", "HOUSING_DASHBOARD_ENDEAVOR",
        "BROWSE_NO_RESULTS", "FACTION_ALLIANCE", "FACTION_HORDE", "WORLD_MAP",
        "HOUSING_CATALOG_FILTERS_FIRST_ACQUISITION", "HOUSING_DECOR_FIRST_ACQUISITION_AVAILABLE",
        "ZONE_COLON", "LOCATION_COLON", "CRITERIA_COMPLETED", "INCOMPLETE",
        "ACCOUNT_QUEST_LABEL", "SEARCH_RESULTS_SHOW_COUNT",
    },
}
