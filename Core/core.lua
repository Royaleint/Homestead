--[[
    Homestead - Core
    Main addon initialization (SavedVariables, lifecycle, events, and commands via Foundry)

    A complete housing collection, vendor, and progress tracker for WoW
]]

local addonName, HA = ...

-- Foundry-1.0 is a hard dependency (## Dependencies: Foundry-1.0), so it is
-- guaranteed loaded before Homestead. Bind it at file load: the Lifecycle adopt
-- below needs it now, and a missing Foundry is a hard load-time error (it cannot
-- be absent given the TOC dependency line).
local F = _G.Foundry_1_0
if not F then
    error("Homestead requires Foundry-1.0. Please install or enable it.")
end

-- The main addon object: a plain table adopted onto a Foundry.Lifecycle
-- controller (replaces AceAddon-3.0's NewAddon). Lifecycle writes nothing into
-- this table; Foundry.DB backs SavedVariables (self.db, set in OnInitialize).
local Homestead = {}

-- Store reference in namespace
HA.Addon = Homestead

-- Expose globally for debugging (allows /dump Homestead commands)
-- Intentional global: addon interop, WeakAura detection, /dump access
_G.Homestead = HA -- luacheck: ignore 122

-- WagoAnalytics: silent load, graceful fallback for local dev
local WagoAnalytics = LibStub("WagoAnalytics", true)
if WagoAnalytics then
    HA.Analytics = WagoAnalytics:Register("aNDMQ86o")
end

-- Backwards compatibility alias
local HousingAddon = Homestead

-- Adopt the addon object onto a Foundry.Lifecycle controller and subscribe the
-- startup callbacks (replaces AceAddon's NewAddon + OnInitialize/OnEnable
-- dispatch). Wrapper indirection -- not direct method references -- so the
-- late-defined OnInitialize/OnEnable resolve at fire time, exactly as AceAddon's
-- deferred callbacks did (mirrors how RegisterEvents binds Events handlers):
--   addon-loaded -> OnInitialize (post-SavedVariables: Foundry.DB, migrations, slash)
--   login        -> OnEnable     (event registration + module init chain)
-- There is deliberately no OnLogout subscription: Homestead has no load-bearing
-- logout teardown (frame/event cleanup happens on session end).
--
-- F:RequireModule (not F.Lifecycle directly) fails loud with a clear diagnostic
-- if a too-old Foundry without the Lifecycle module is loaded -- the version-skew
-- window before Foundry's Lifecycle release lands -- instead of an opaque
-- nil-index. (Foundry-itself-missing is the guard above.)
local Lifecycle = F:RequireModule("Lifecycle", 1)
-- Fail loud at load if this Foundry build lacks the DB module (RequireModule
-- raises in BOTH builds).
F:RequireModule("DB", 1)
local lifecycle = Lifecycle:New(Homestead, addonName)
-- Registration order does NOT protect OnInitialize-before-OnEnable on a
-- load-on-demand path: Foundry's addon-loaded catch-up gates on the second
-- return of IsAddOnLoaded, which is false while our own files are still
-- loading, while the login catch-up fires synchronously whenever IsLoggedIn()
-- is already true (Lifecycle.lua:139-151, 255-267). Homestead is not
-- LoadOnDemand, so it always loads before PLAYER_LOGIN and the order below is
-- correct; if it ever became LoD, OnEnable would run before OnInitialize.
lifecycle:OnAddonLoaded(function() Homestead:OnInitialize() end)
lifecycle:OnLogin(function() Homestead:OnEnable() end)

-- Local references for performance
local Constants = HA.Constants
local L = HA.L or {}
local print = print
local format = string.format

-------------------------------------------------------------------------------
-- Item Names
-------------------------------------------------------------------------------

-- Items whose name was asked for: true while the load is out, "loaded" or "failed" once the client answered.
local itemNameLoads = {}

-- The one listener for the loads asked for here, started by the first ask. Each answer is recorded, then announced
-- to every surface as ITEM_NAME_ARRIVED (itemID, success); an item Homestead did not ask for, or one already
-- answered, announces nothing.
local nameFrame
local function ListenForNames()
    if nameFrame then return end
    nameFrame = CreateFrame("Frame")
    nameFrame:SetScript("OnEvent", function(_, _, itemID, success)
        if HA.ItemNameArrived(itemID, success) then HA.Events:Fire("ITEM_NAME_ARRIVED", itemID, success) end
    end)
    nameFrame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
end

-- Items asked for again after the client dropped a name it had answered. One ask per eviction: an item stays in
-- this set from its re-ask until the client gives its name again, and answering success with the name still
-- missing in that time marks it failed, so a redraw cannot ask forever.
local reasked = {}

-- An item's name from the client, or fallback; nil (and true as the second result) while a requested load is
-- still out. The load is requested once per item, and once more if the client evicts a name it had answered. The
-- second result is false once the client reported it failed.
function HA.GetItemName(itemID, fallback)
    local clientName = C_Item.GetItemNameByID(itemID)
    if clientName then reasked[itemID] = nil end
    local name = clientName or fallback
    if name then return name, false end
    local record = itemNameLoads[itemID]
    if record == "loaded" then
        if reasked[itemID] then
            itemNameLoads[itemID] = "failed"
        else
            reasked[itemID] = true
            itemNameLoads[itemID] = true
            C_Item.RequestLoadItemDataByID(itemID)
        end
    elseif record == nil then
        ListenForNames()
        itemNameLoads[itemID] = true
        C_Item.RequestLoadItemDataByID(itemID)
    end
    return nil, itemNameLoads[itemID] ~= "failed"
end

-- The client answered a load GetItemName asked for; true when it was one of ours and not yet answered.
function HA.ItemNameArrived(itemID, success)
    if itemNameLoads[itemID] ~= true then return false end
    itemNameLoads[itemID] = success == false and "failed" or "loaded"
    return true
end

-- Accented Latin letters (U+00C0 to U+017F) as their base letters: first code point, last, base.
local FOLD = {}
for _, r in ipairs({
    { 0xC0, 0xC5, "a" }, { 0xC6, 0xC6, "ae" }, { 0xC7, 0xC7, "c" }, { 0xC8, 0xCB, "e" }, { 0xCC, 0xCF, "i" },
    { 0xD0, 0xD0, "d" }, { 0xD1, 0xD1, "n" }, { 0xD2, 0xD6, "o" }, { 0xD8, 0xD8, "o" }, { 0xD9, 0xDC, "u" },
    { 0xDD, 0xDD, "y" }, { 0xDE, 0xDE, "th" }, { 0xDF, 0xDF, "ss" }, { 0xE0, 0xE5, "a" }, { 0xE6, 0xE6, "ae" },
    { 0xE7, 0xE7, "c" }, { 0xE8, 0xEB, "e" }, { 0xEC, 0xEF, "i" }, { 0xF0, 0xF0, "d" }, { 0xF1, 0xF1, "n" },
    { 0xF2, 0xF6, "o" }, { 0xF8, 0xF8, "o" }, { 0xF9, 0xFC, "u" }, { 0xFD, 0xFD, "y" }, { 0xFE, 0xFE, "th" },
    { 0xFF, 0xFF, "y" }, { 0x100, 0x105, "a" }, { 0x106, 0x10D, "c" }, { 0x10E, 0x111, "d" }, { 0x112, 0x11B, "e" },
    { 0x11C, 0x123, "g" }, { 0x124, 0x127, "h" }, { 0x128, 0x131, "i" }, { 0x132, 0x133, "ij" }, { 0x134, 0x135, "j" },
    { 0x136, 0x138, "k" }, { 0x139, 0x142, "l" }, { 0x143, 0x14B, "n" }, { 0x14C, 0x151, "o" }, { 0x152, 0x153, "oe" },
    { 0x154, 0x159, "r" }, { 0x15A, 0x161, "s" }, { 0x162, 0x167, "t" }, { 0x168, 0x173, "u" }, { 0x174, 0x175, "w" },
    { 0x176, 0x178, "y" }, { 0x179, 0x17E, "z" }, { 0x17F, 0x17F, "s" },
}) do
    for cp = r[1], r[2] do
        FOLD[string.char(0xC0 + math.floor(cp / 64), 0x80 + cp % 64)] = r[3]
    end
end

local sortKeys = {}

-- The key a shown name sorts by: lower case and folded for Latin only, with an accented Latin letter sorting as
-- its base letter (Élise with E). Other scripts keep their byte order. Kept per name, so a sort does not fold on
-- each comparison.
function HA.NameSortKey(name)
    local key = sortKeys[name]
    if not key then
        key = name:lower():gsub("[\195-\197][\128-\191]", FOLD)
        sortKeys[name] = key
    end
    return key
end

local NAME_COLLATED = { koKR = true, ruRU = true, zhCN = true, zhTW = true }

-- Negative, zero or positive for names a and b in list order. The Korean, Russian and Chinese clients order names
-- with the client's own collation, as Blizzard's lists do; every other client compares HA.NameSortKey keys.
local collated

function HA.CompareNames(a, b)
    if collated == nil then collated = NAME_COLLATED[GetLocale()] or false end
    if collated then return strcmputf8i(a, b) end
    local ka, kb = HA.NameSortKey(a), HA.NameSortKey(b)
    if ka < kb then return -1 end
    return ka > kb and 1 or 0
end

-- Forgets the client's collation, read once on the first comparison; for tests that switch locale.
function HA.ResetNameCollation() collated = nil end

-------------------------------------------------------------------------------
-- Addon Lifecycle
-------------------------------------------------------------------------------

function HousingAddon:OnInitialize()
    -- Initialize SavedVariables database
    -- name must be the real folder name (Homestead or Homestead_DevBuild): Foundry
    -- feeds it to C_AddOns.IsAddOnLoaded for the SV-availability check.
    self.db = F.DB:New({ name = addonName, sv = "HomesteadDB", defaults = Constants.Defaults, defaultProfile = true })

    -- One-time migration: pin size default was too large for native pin system.
    -- Old default was 20, runtime clamped to 18. Reset users at either value to 10
    -- once, then allow explicit user selections of 18 to persist.
    local vt = self.db.profile.vendorTracer
    if vt and not vt.pinIconSizeMigrated then
        if vt.pinIconSize and vt.pinIconSize >= 18 then
            vt.pinIconSize = 10
        end
        vt.pinIconSizeMigrated = true
    end

    -- Initialize minimap button.
    -- HA.__collisionStandDown (set by the generated DevBuildGuard.lua,
    -- which loads earlier in the TOC, so the flag is already readable here)
    -- — narrow gate on just this call: a visible minimap button would
    -- otherwise duplicate if this session's DevBuild collision copy and the
    -- live copy both create one. Nothing else in OnInitialize is gated by
    -- this; the OnEnable-level gate elsewhere already stands down the rest
    -- of the chain for the collision case.
    if not HA.__collisionStandDown then
        self:InitializeMinimapButton()
    end

    -- Register slash commands via Foundry.Commands (replaces AceConsole-3.0).
    -- F is the file-scope Foundry bind (guarded at load; see top of file).
    local cmd = F.Commands:New({
        name = "Homestead",
        slashes = { "/hs", "/homestead" },
        defaultHandler = function() self:ToggleMainWindow(true) end,
        description = L["Homestead Commands:"] or "Homestead Commands:",
        unknownMessage = function(input)
            local msg = format(L["Unknown command: %s"] or "Unknown command: %s", input)
            local hint = L["Type /hs help for a list of commands."]
                or "Type /hs help for a list of commands."
            return msg .. " " .. hint
        end,
    })

    cmd:Register({ name = "config",
        help = "Open the options panel.",
        handler = function() self:OpenOptions() end })
    cmd:Register({ name = "vendor", args = "[search]",
        help = "Search for decor vendors.",
        handler = function(rest) self:SearchVendors(rest ~= "" and rest or nil) end })
    cmd:Register({ name = "waypoint", aliases = { "wp" },
        help = "Clear the current map waypoint.",
        handler = function() self:ClearWaypoint() end })
    cmd:Register({ name = "scan",
        help = "Scan the catalog for collected decor.",
        handler = function() self:ScanCatalog() end })
    cmd:Register({ name = "vendors",
        help = "Show scanned vendor data.",
        handler = function() self:ShowScannedVendors() end })
    cmd:Register({ name = "cache",
        help = "Show ownership cache info.",
        handler = function() self:ShowCacheInfo() end })
    cmd:Register({ name = "clearcache",
        help = "Clear the ownership cache.",
        handler = function() self:ClearOwnershipCache() end })
    cmd:Register({ name = "panel",
        help = "Toggle the Homestead Panel in its own window.",
        handler = function()
            if HA.MapSidePanel then
                HA.MapSidePanel:ToggleDetached()
            end
        end })
    cmd:Register({ name = "refreshmap",
        help = "Refresh world map pins.",
        handler = function() self:RefreshMapPins() end })
    cmd:Register({ name = "clearscans",
        help = "Clear all scanned vendor data.",
        handler = function()
            if HA.VendorScanner then
                HA.VendorScanner:ClearScannedData()
            end
        end })
    cmd:Register({ name = "welcome",
        help = "Show the welcome screen.",
        handler = function()
            if HA.WelcomeFrame then
                HA.WelcomeFrame:Show()
            end
        end })
    cmd:Register({ name = "whatsnew",
        help = "Show the What's New panel.",
        handler = function()
            if HA.WhatsNewFrame then
                HA.WhatsNewFrame:Show(HA.Constants.VERSION)
            end
        end })
    cmd:Register({ name = "version", args = "[on|off]",
        help = "Show version; toggle update notifications.",
        handler = function(rest)
            if HA.VersionCheck then
                HA.VersionCheck:HandleSlash(rest)
            end
        end })
    cmd:Register({ name = "debug",
        help = "Toggle debug mode.",
        handler = function()
            self.db.profile.debug = not self.db.profile.debug
            self:Print(format(L["Debug mode: %s"] or "Debug mode: %s",
                self.db.profile.debug and (L["ON"] or "ON") or (L["OFF"] or "OFF")))
        end })
    -- The dev-only commands (memory diagnostics, geography,
    -- vertical, parsertest, validate, export) register themselves from DevBuild-only
    -- files this shipped module never references, once self.commands below
    -- exists and PLAYER_LOGIN has fired. Never registered here.

    self.commands = cmd

    self._initialized = true
    self:Debug("Homestead initialized")
end

function HousingAddon:OnEnable()
    -- DevBuild collision poison flag (set by the generated
    -- DevBuildGuard.lua when it detects the live 'Homestead' addon is also
    -- enabled). DisableAddOn only takes effect on the NEXT reload, so this
    -- session's DevBuild copy is still fully loaded and would otherwise run
    -- its whole module-init chain in parallel with the live copy. One gate
    -- here stands the whole chain down for the rest of THIS session instead
    -- of scattering the check through every module Initialize().
    if HA.__collisionStandDown then
        return
    end

    -- Guard: the login hook must not run the enable chain unless the addon-loaded
    -- hook (OnInitialize) completed. If OnInitialize errored, or the two lifecycle
    -- hooks were ever mis-ordered, self.db and module state are absent and the
    -- chain below would cascade into nil-index errors. Fail loud, don't half-enable.
    if not self._initialized then
        F:RaiseDevError("Homestead:OnEnable ran before OnInitialize completed; "
            .. "skipping the enable chain (addon not initialized).")
        return
    end

    -- Register for events
    self:RegisterEvents()

    -- Initialize CatalogStore (must be before CatalogScanner)
    if HA.CatalogStore then
        HA.CatalogStore:Initialize()
    end

    -- Initialize VendorData early so SourceManager and startup events never
    -- observe uninitialized vendor/offer/scanned indexes.
    if HA.VendorData and HA.VendorData.Initialize then
        HA.VendorData:Initialize()
    end

    -- Initialize CatalogScanner for bulk ownership scanning
    if HA.CatalogScanner then
        HA.CatalogScanner:Initialize()
    end

    -- Reverse reagent index for the reagent tooltip line
    if HA.ReagentIndex then
        HA.ReagentIndex:Initialize()
    end

    -- Initialize VendorScanner for automatic vendor discovery
    if HA.VendorScanner then
        HA.VendorScanner:Initialize()
    end

    -- Initialize SourceTextScanner for parsed source data
    if HA.SourceTextScanner then
        HA.SourceTextScanner:Initialize()
    end

    -- Initialize CalendarDetector for seasonal event detection
    if HA.CalendarDetector then
        HA.CalendarDetector:Initialize()
    end

    -- Initialize DreamsurgeTracker for Celestine of the Harvest's moving spot
    if HA.DreamsurgeTracker then
        HA.DreamsurgeTracker:Initialize()
    end

    -- Initialize EndeavorsData for active endeavor detection
    if HA.EndeavorsData and HA.EndeavorsData.Initialize then
        HA.EndeavorsData:Initialize()
    end

    -- Initialize SourceManager after source tables/scanners are available
    if HA.SourceManager and HA.SourceManager.Initialize then
        HA.SourceManager:Initialize()
    end

    -- Overlay:Initialize() had zero call sites — its
    -- Events:RegisterCallback("bags"/"merchant"/"all"/"OWNERSHIP_UPDATED")
    -- wiring never ran. Wired here, after CatalogStore/SourceManager (which
    -- its callbacks call into once fired) and before the more UI-specific
    -- modules below. Overlay:Initialize() guards its own double-registration
    -- (see Overlay/overlay.lua) if this chain is ever re-entered.
    if HA.Overlay and HA.Overlay.Initialize then
        HA.Overlay:Initialize()
    end

    -- Initialize Waypoints utility
    if HA.Waypoints then
        HA.Waypoints:Initialize()
    end

    -- Initialize VendorTracer module
    if HA.VendorTracer then
        HA.VendorTracer:Initialize()
    end

    -- Initialize MapSidePanel (before VendorMapPins, shares same hooks)
    if HA.MapSidePanel then
        HA.MapSidePanel:Initialize()
    end

    -- Initialize VendorMapPins for world map integration
    if HA.VendorMapPins then
        HA.VendorMapPins:Initialize()
    end

    -- Initialize WelcomeFrame for first-run onboarding (new installs only)
    if HA.WelcomeFrame then
        HA.WelcomeFrame:Initialize()
    end

    -- What's New trigger (version updates, skips for new installs)
    if HA.WhatsNewFrame then
        HA.WhatsNewFrame:Initialize()
    end

    -- Version-check peer broadcast
    if HA.VersionCheck then
        HA.VersionCheck:Initialize()
    end

    -- At login, before the browser's window exists: its key propagation cannot be set in combat
    if HA.DecorBrowser and Constants.IsDecorBrowserAvailable() then
        HA.DecorBrowser.Window.Prepare()
    end

    self:Debug("Homestead enabled")
    -- The decor browser opens only once the enable chain has completed.
    self._enabled = true
end

-- No OnDisable / runtime-disable path. AceAddon-3.0's manual :Enable/:Disable
-- affordance was removed with AceAddon: the addon is enabled for the
-- session, and disabling is done via the AddOns list + /reload. No logout
-- teardown is needed -- frame/event cleanup happens on session end.

-------------------------------------------------------------------------------
-- Minimap Button (LibDataBroker broker + custom HA.MinimapButton + Addon Compartment)
-------------------------------------------------------------------------------

function HousingAddon:InitializeMinimapButton()
    local LDB = LibStub("LibDataBroker-1.1", true)

    if not LDB then
        self:Debug("LibDataBroker not available")
        return
    end

    -- Create data broker object
    local dataObj = LDB:NewDataObject(addonName, {
        type = "launcher",
        text = "Homestead",
        icon = Constants.Icons.MINIMAP,
        OnClick = function(_, button)
            if button == "LeftButton" then
                self:ToggleMainWindow()
            elseif button == "RightButton" then
                if Constants.IsDecorBrowserAvailable() then
                    self:OpenOptions()
                elseif HA.MapSidePanel then
                    HA.MapSidePanel:ToggleDetached()
                end
            end
        end,
        OnTooltipShow = function(tooltip)
            tooltip:AddLine("|cFFFFD700Homestead|r")

            -- Collection progress
            if C_HousingCatalog and C_HousingCatalog.GetDecorTotalOwnedCount and C_HousingCatalog.GetDecorMaxOwnedCount then
                local owned = C_HousingCatalog.GetDecorTotalOwnedCount()
                local total = C_HousingCatalog.GetDecorMaxOwnedCount()
                if owned and total and total > 0 then
                    tooltip:AddLine(format(L["Collection: %d/%d"] or "Collection: %d/%d", owned, total), 1, 1, 1)
                end
            end

            -- Vendors in current zone
            if HA.VendorData and HA.VendorData.GetVendorsInMap then
                local mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
                if mapID then
                    local vendors = HA.VendorData:GetVendorsInMap(mapID)
                    if vendors then
                        local seen, nearby = {}, 0
                        for _, vendor in ipairs(vendors) do
                            local id = vendor.npcID
                            if not id or not seen[id] then
                                if id then seen[id] = true end
                                nearby = nearby + 1
                            end
                        end
                        tooltip:AddLine(format(L["Vendors nearby: %d"] or "Vendors nearby: %d", nearby), 1, 1, 1)
                    end
                end
            end

            -- Scanned vendors count
            if self.db and self.db.global and self.db.global.scannedVendors then
                local count = 0
                for _ in pairs(self.db.global.scannedVendors) do
                    count = count + 1
                end
                tooltip:AddLine(format(L["Vendors scanned: %d"] or "Vendors scanned: %d", count), 1, 1, 1)
            end

            tooltip:AddLine(" ")
            if Constants.IsDecorBrowserAvailable() then
                tooltip:AddLine(L["Left-Click: Toggle Homestead Hub"] or "|cFFFFFFFFLeft-Click:|r Toggle Homestead Hub")
            else
                tooltip:AddLine(L["Left-Click: Toggle options"] or "|cFFFFFFFFLeft-Click:|r Toggle options")
            end
            if Constants.IsDecorBrowserAvailable() then
                tooltip:AddLine(L["Right-Click: Open options"] or "|cFFFFFFFFRight-Click:|r Open options")
            else
                tooltip:AddLine(L["Right-Click: Toggle Homestead Panel in Own Window"] or "|cFFFFFFFFRight-Click:|r Toggle Homestead Panel in Own Window")
            end
        end,
    })

    -- Store reference
    self.LDB = dataObj

    -- Custom minimap button (replaces LibDBIcon)
    if HA.MinimapButton then
        HA.MinimapButton:Initialize(dataObj, self.db.profile.minimap)
    end

    -- Blizzard Addon Compartment (native surface; reuses the same behavior)
    local AddonCompartmentFrame = _G.AddonCompartmentFrame
    if AddonCompartmentFrame and AddonCompartmentFrame.RegisterAddon then
        AddonCompartmentFrame:RegisterAddon({
            text = "Homestead",
            icon = Constants.Icons.MINIMAP,
            -- Blizzard passes the mouse button in menuInputData.buttonName.
            func = function(_, menuInputData)
                if menuInputData and menuInputData.buttonName == "RightButton"
                    and Constants.IsDecorBrowserAvailable() then
                    self:OpenOptions()
                else
                    self:ToggleMainWindow()
                end
            end,
            funcOnEnter = function(btn)
                GameTooltip:SetOwner(btn, "ANCHOR_LEFT")
                dataObj.OnTooltipShow(GameTooltip)
                GameTooltip:Show()
            end,
            funcOnLeave = function() GameTooltip:Hide() end,
        })
    end
end

-------------------------------------------------------------------------------
-- Slash Command Helpers
-------------------------------------------------------------------------------

-- Refresh map pins manually
function HousingAddon:RefreshMapPins()
    if HA.VendorMapPins then
        HA.VendorMapPins:RefreshPins()
        self:Print(L["Map pins refreshed."] or "Map pins refreshed.")
    else
        self:Print("VendorMapPins module not available.")
    end
end

-- Scan the housing catalog for owned items
function HousingAddon:ScanCatalog()
    if HA.CatalogScanner then
        HA.CatalogScanner:ManualScan()
    else
        self:Print("CatalogScanner module not available.")
    end
end

-- Search for vendors
function HousingAddon:SearchVendors(searchText)
    if not HA.VendorData then
        self:Print("VendorData module not available.")
        return
    end

    if not searchText or searchText == "" then
        -- Show vendor count
        local count = HA.VendorData:GetVendorCount()
        self:Print(format(L["Vendor database contains %d vendors."] or "Vendor database contains %d vendors.", count))
        self:Print(L["Use /hs vendor <name or zone> to search."] or "Use /hs vendor <name or zone> to search.")
        return
    end

    local results = HA.VendorData:SearchVendors(searchText)
    if #results == 0 then
        self:Print(format(L["No vendors found matching: %s"] or "No vendors found matching: %s", searchText))
        return
    end

    self:Print(format(L["Found %d vendor(s) matching: %s"] or "Found %d vendor(s) matching: %s", #results, searchText))
    for i, vendor in ipairs(results) do
        if i <= 5 then -- Limit to 5 results in chat
            local locationStr = vendor.zone or "Unknown"
            self:Print("  " .. vendor.name .. " - " .. locationStr)
        end
    end
    if #results > 5 then
        self:Print("  " .. format(L["... and %d more."] or "... and %d more.", #results - 5))
    end
end

-- Clear current waypoint
function HousingAddon:ClearWaypoint()
    if HA.Waypoints then
        if HA.Waypoints:HasWaypoint() then
            HA.Waypoints:Clear()
            self:Print(L["Waypoint cleared."] or "Waypoint cleared.")
        else
            self:Print(L["No active waypoint."] or "No active waypoint.")
        end
    elseif HA.VendorTracer then
        HA.VendorTracer:ClearWaypoint()
        self:Print(L["Waypoint cleared."] or "Waypoint cleared.")
    else
        self:Print("Waypoint system not available.")
    end
end

-------------------------------------------------------------------------------
-- Testing/Debugging
-------------------------------------------------------------------------------

-- Show ownership cache information
function HousingAddon:ShowCacheInfo()
    local output = {}
    table.insert(output, "=== Homestead Ownership Cache ===")
    table.insert(output, "")

    -- Use CatalogStore as primary data source
    local count = HA.CatalogStore and HA.CatalogStore:GetOwnedCount() or 0
    local items = {}

    if HA.CatalogStore and self.db and self.db.global and self.db.global.catalogItems then
        for itemID, record in pairs(self.db.global.catalogItems) do
            if record.isOwned then
                local name = record.name or ("ItemID: " .. itemID)
                local lastSeen = record.lastSeen and date("%Y-%m-%d %H:%M", record.lastSeen) or "unknown"
                table.insert(items, "  " .. name .. " (ID: " .. itemID .. ") - Last seen: " .. lastSeen)
            end
        end
    else
        table.insert(output, "CatalogStore unavailable: ownership data cannot be displayed.")
    end

    if count == 0 and #items == 0 then
        table.insert(output, "No ownership cache data found.")
        self:ShowCopyableText(table.concat(output, "\n"))
        return
    end

    table.insert(output, "Total cached items: " .. count)
    table.insert(output, "")
    table.insert(output, "This cache persists across reloads as a backup for")
    table.insert(output, "ownership detection via the Housing Catalog API.")
    table.insert(output, "")

    if #items > 0 then
        table.insert(output, "Cached items:")
        table.sort(items)
        for _, item in ipairs(items) do
            table.insert(output, item)
        end
    end

    self:ShowCopyableText(table.concat(output, "\n"))
end

-- Clear the ownership cache (delegates to CatalogStore which clears both tables)
function HousingAddon:ClearOwnershipCache()
    if HA.CatalogStore then
        local count = HA.CatalogStore:GetOwnedCount()
        HA.CatalogStore:ClearAll()
        self:Print("Cleared ownership cache. Removed " .. count .. " cached items.")
        self:Print("Use /hs scan to rebuild the cache.")
    else
        self:Print("CatalogStore unavailable: cannot clear ownership cache.")
    end
end

-- MeasureAllSourcesCacheIsolatedKB, DebugMemAllSourcesReport, and
-- DebugMemBudgetReport (and the /hs debug memallsources / membudget commands
-- that drove them) moved to Core/DevMemoryDiagnostics.lua, a dev-only file
-- never listed in Homestead.toc -- memory diagnostics are dev tooling, not a
-- player-facing feature.

-- Show scanned vendor data
function HousingAddon:ShowScannedVendors()
    if not self.db or not self.db.global then
        self:Print("Homestead's saved data is not loaded yet.")
        return
    end

    local scannedVendors = self.db.global.scannedVendors
    if not scannedVendors then
        self:Print("No vendors have been scanned yet.")
        self:Print("Visit vendors to automatically scan their decor items.")
        return
    end

    local count = 0
    local totalItems = 0
    for npcID, vendorData in pairs(scannedVendors) do
        count = count + 1
        local items = vendorData.items
        local itemCount = items and #items or 0
        totalItems = totalItems + itemCount
        self:Print(string.format("  %s (NPC %d): %d decor items",
            vendorData.name or "Unknown", npcID, itemCount))
    end

    if count == 0 then
        self:Print("No vendors have been scanned yet.")
        self:Print("Visit vendors to automatically scan their decor items.")
    else
        self:Print(string.format("Total: %d vendors scanned, %d decor items found.", count, totalItems))
    end
end

-- Show text in a copyable popup window
function HousingAddon:ShowCopyableText(text)
    -- Create frame if it doesn't exist
    if not self.copyFrame then
        local frame = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
        frame:SetSize(500, 400)
        frame:SetPoint("CENTER")
        frame:SetBackdrop({
            bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
            edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
            tile = true, tileSize = 32, edgeSize = 32,
            insets = { left = 8, right = 8, top = 8, bottom = 8 }
        })
        frame:SetMovable(true)
        frame:EnableMouse(true)
        frame:RegisterForDrag("LeftButton")
        frame:SetScript("OnDragStart", frame.StartMoving)
        frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
        frame:SetFrameStrata("DIALOG")

        -- Title
        local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOP", 0, -16)
        title:SetText("Homestead - Output")

        -- Close button
        local closeBtn = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", -5, -5)

        -- Scroll frame
        local scrollFrame = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
        scrollFrame:SetPoint("TOPLEFT", 16, -40)
        scrollFrame:SetPoint("BOTTOMRIGHT", -36, 50)

        -- Edit box
        local editBox = CreateFrame("EditBox", nil, scrollFrame)
        editBox:SetMultiLine(true)
        editBox:SetFontObject(GameFontHighlight)
        editBox:SetWidth(440)
        editBox:SetAutoFocus(false)
        editBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end) -- luacheck: ignore 432
        scrollFrame:SetScrollChild(editBox)

        -- Select all button
        local selectBtn = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        selectBtn:SetSize(100, 22)
        selectBtn:SetPoint("BOTTOMLEFT", 16, 16)
        selectBtn:SetText("Select All")
        selectBtn:SetScript("OnClick", function()
            editBox:HighlightText()
            editBox:SetFocus()
        end)

        -- Copy hint
        local hint = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        hint:SetPoint("BOTTOM", 0, 20)
        hint:SetText("Press Ctrl+C to copy after selecting")

        frame.editBox = editBox
        self.copyFrame = frame
    end

    self.copyFrame.editBox:SetText(text)
    self.copyFrame:Show()
end

-------------------------------------------------------------------------------
-- Event Registration
-------------------------------------------------------------------------------

function HousingAddon:RegisterEvents()
    -- Event handling via Foundry.Events controller (replaces AceEvent-3.0).
    -- F is the file-scope Foundry bind (see top of file).
    local events = F.Events:New("Homestead.Core")
    self.events = events

    -- Register housing events. The closure binds the addon `self` and absorbs
    -- the dropped native frame `self` (Foundry handlers are `(event, ...)`).
    events:Register("PLAYER_LOGIN",          function(event, ...) self:OnPlayerLogin(...) end)
    events:Register("PLAYER_ENTERING_WORLD", function(event, ...) self:OnPlayerEnteringWorld(...) end)

    -- Register UI events for overlay updates
    events:Register("BAG_UPDATE_DELAYED",    function(event, ...) self:OnBagUpdate(...) end)
    events:Register("MERCHANT_CLOSED",       function(event, ...) self:OnMerchantClosed(...) end)

    -- MERCHANT_SHOW is intentionally NOT registered here. Under AceEvent the core
    -- "OnMerchantShow" registration was silently clobbered by VendorTracer's later
    -- registration on the same object (last-write-wins), so it never fired. The
    -- live MERCHANT_SHOW handler is VendorTracer's own controller. Not registering
    -- it here preserves that behavior exactly.

end

-------------------------------------------------------------------------------
-- Event Handlers
-------------------------------------------------------------------------------

function HousingAddon:OnPlayerLogin()
    self:Debug("Player logged in")
    -- Perform any login-specific initialization
end

function HousingAddon:OnPlayerEnteringWorld()
    self:Debug("Player entering world")

    -- Try to request housing market info refresh to initialize the API
    -- This may help with the Blizzard bug where data is stale after reload
    if C_HousingCatalog and C_HousingCatalog.RequestHousingMarketInfoRefresh then
        local success, err = pcall(function()
            C_HousingCatalog.RequestHousingMarketInfoRefresh()
        end)
        if success then
            self:Debug("Requested housing market info refresh")
        else
            self:Debug("Housing market refresh failed:", err)
        end
    end

    -- Refresh overlays when entering world
    self:RefreshAllOverlays()
end

function HousingAddon:OnBagUpdate()
    -- Throttled bag update handling
    if HA.Overlay then
        HA.Overlay:RequestUpdate("bags")
    end
end

-- Note: a core HousingAddon:OnMerchantShow handler previously existed here but
-- was dead under AceEvent (its MERCHANT_SHOW registration was clobbered by
-- VendorTracer's, last-write-wins) and had no other caller. The merchant overlay
-- still refreshes through Overlay/Merchant.lua's own standalone frame. Removed to
-- resolve the registration ambiguity (see RegisterEvents).

function HousingAddon:OnMerchantClosed()
    -- Clean up merchant overlays
end

-------------------------------------------------------------------------------
-- UI Functions (Stubs - will be implemented in UI modules)
-------------------------------------------------------------------------------

function HousingAddon:OpenOptions()
    if HA.OptionsFrame and HA.OptionsFrame.Open then
        HA.OptionsFrame:Open()
    else
        self:Print("Options are not available yet.")
    end
end

function HousingAddon:ToggleOptions()
    if HA.OptionsFrame and HA.OptionsFrame.Toggle then
        HA.OptionsFrame:Toggle()
    else
        self:Print("Options are not available yet.")
    end
end

-- The player's main entry (slash, minimap left click, addon menu): the Decor Browser
-- where it is available, otherwise the options window.
function HousingAddon:ToggleMainWindow(openOnly)
    if Constants.IsDecorBrowserAvailable() then
        self:ToggleBrowser()
    elseif openOnly then
        self:OpenOptions()
    else
        self:ToggleOptions()
    end
end

function HousingAddon:ToggleBrowser()
    if not Constants.IsDecorBrowserAvailable() then
        self:Print(L["The Homestead Hub is not available yet."] or "The Homestead Hub is not available yet.")
    elseif HA.DecorBrowser and HA.DecorBrowser.Toggle then
        HA.DecorBrowser:Toggle()
    else
        self:Print(L["The Homestead Hub is not available yet."] or "The Homestead Hub is not available yet.")
    end
end

-- ExportData and OpenVendorPanel stubs removed: not yet implemented

-------------------------------------------------------------------------------
-- Refresh Functions
-------------------------------------------------------------------------------

function HousingAddon:RefreshAllOverlays()
    if HA.Overlay then
        -- this direct RefreshAll fires on every loading screen via
        -- PLAYER_ENTERING_WORLD -- a sibling entry into the same repaint the
        -- Events "all" callback measures. Wrapped so an armed trace can't
        -- miss a plot zone-in repaint and still render the affirmative
        -- "nothing was slow" line (review warning).
        if HA.PerformanceTrace then
            HA.PerformanceTrace:Measure("bag_refresh", "entering-world", HA.Overlay.RefreshAll, HA.Overlay)
        else
            HA.Overlay:RefreshAll()
        end
    end
end

-------------------------------------------------------------------------------
-- Utility Functions
-------------------------------------------------------------------------------

function HousingAddon:Debug(...)
    if self.db and self.db.profile and self.db.profile.debug then
        self:Print("|cFF888888[Debug]|r", ...)
    end
end

function HousingAddon:Print(...)
    local args = {...}
    local parts = {}
    for i = 1, #args do
        parts[i] = tostring(args[i])
    end
    local msg = format("|cFF00FF00[Homestead]|r %s", table.concat(parts, " "))
    print(msg)
end

-- Shared combat-safe Escape close handler (matches Browser/Window.lua).
-- Avoids UISpecialFrames taint and protects SetPropagateKeyboardInput during
-- InCombatLockdown so dialogs never trigger ADDON_ACTION_BLOCKED or trap keys.
-- Note: frames first built or left with propagation disabled during combat have
-- keyboard input temporarily disabled until PLAYER_REGEN_ENABLED restores
-- propagation and keyboard handling while open.
local safeEscapeFrames = setmetatable({}, { __mode = "k" })
local safeEscapeCombatFrame

local function IsSafeEscapeInCombat()
    return InCombatLockdown and InCombatLockdown()
end

local function SetSafeEscapePropagate(f, on)
    if not IsSafeEscapeInCombat() then
        f:SetPropagateKeyboardInput(on)
    end
end

local function AssertSafeEscapePropagation(f)
    if IsSafeEscapeInCombat() then
        if f.GetPropagateKeyboardInput and not f:GetPropagateKeyboardInput() then
            f:EnableKeyboard(false)
        end
        return
    end
    f:SetPropagateKeyboardInput(true)
    f:EnableKeyboard(true)
end

function HA.EnableSafeEscapeClose(frame, onClose)
    if not frame then return end

    safeEscapeFrames[frame] = true
    if not safeEscapeCombatFrame and CreateFrame then
        safeEscapeCombatFrame = CreateFrame("Frame")
        safeEscapeCombatFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
        safeEscapeCombatFrame:SetScript("OnEvent", function()
            for f in pairs(safeEscapeFrames) do
                AssertSafeEscapePropagation(f)
            end
        end)
    end

    AssertSafeEscapePropagation(frame)
    frame:HookScript("OnShow", AssertSafeEscapePropagation)
    frame:SetScript("OnKeyDown", function(self, key)
        if key == "ESCAPE" then
            SetSafeEscapePropagate(self, false)
            if onClose then
                onClose()
            else
                self:Hide()
            end
            if C_Timer and C_Timer.After then
                C_Timer.After(0, function()
                    AssertSafeEscapePropagation(self)
                end)
            end
        else
            SetSafeEscapePropagate(self, true)
        end
    end)
end

-------------------------------------------------------------------------------
-- Public API
-------------------------------------------------------------------------------

local DecorInfoCompat = {}
local DecorInfoCompatMT = { __index = DecorInfoCompat }

function DecorInfoCompat:GetStatus()
    if self.isOwned then
        return self.numPlaced > 0 and "COLLECTED_PLACED" or "COLLECTED"
    end
    return "NOT_COLLECTED"
end

function DecorInfoCompat:GetStatusIcon()
    local sourceManager = HA.SourceManager
    return sourceManager and sourceManager.GetItemStatusIcon
        and sourceManager:GetItemStatusIcon(self.itemID) or nil
end

function DecorInfoCompat:GetStatusColor()
    local sourceManager = HA.SourceManager
    return sourceManager and sourceManager.GetItemStatusColor
        and sourceManager:GetItemStatusColor(self.itemID) or nil
end

function DecorInfoCompat:GetSourceIcon()
    local sourceManager = HA.SourceManager
    return sourceManager and sourceManager.GetSourceTypeIcon
        and sourceManager:GetSourceTypeIcon(self.sourceType) or nil
end

function DecorInfoCompat:IsValid()
    return self.itemID ~= nil
end

-- Check if a decor item is collected
function HousingAddon:IsDecorCollected(itemID)
    if HA.CatalogStore then
        return HA.CatalogStore:IsOwnedFresh(itemID)
    end
    return nil
end

-- Get decor info for an item
function HousingAddon:GetDecorInfo(itemLink)
    if not itemLink then return nil end

    local itemID = C_Item.GetItemInfoInstant(itemLink)
    if not itemID then return nil end

    local catalogStore = HA.CatalogStore
    local sourceManager = HA.SourceManager
    if not catalogStore or not catalogStore:IsDecorItem(itemLink) then
        return nil
    end

    local record = catalogStore:Get(itemID)
    local source = sourceManager and sourceManager.GetSource and sourceManager:GetSource(itemID) or nil
    local sourceType = source and sourceManager and sourceManager.NormalizeSourceType
        and sourceManager:NormalizeSourceType(source.type) or "unknown"
    local numPlaced = sourceManager and sourceManager.GetPlacedCountForItem
        and sourceManager:GetPlacedCountForItem(itemID) or 0
    local itemName = (record and record.name)
        or (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(itemID))

    local info = {
        itemID = itemID,
        itemLink = itemLink,
        name = itemName,
        isOwned = catalogStore:IsOwnedFresh(itemID),
        numPlaced = numPlaced,
        sourceType = sourceType,
    }

    return setmetatable(info, DecorInfoCompatMT)
end

-- HousingAddon:GetVendorDecor removed — it delegated to
-- HA.VendorTracer:GetVendorDecor, a method that doesn't exist anywhere in
-- VendorTracer.lua (would have errored if ever called). Zero callers of
-- this wrapper anywhere in the codebase; removing beats implementing the
-- dead API it pointed at.

-- Navigate to a vendor
function HousingAddon:NavigateToVendor(npcID)
    if HA.VendorTracer then
        return HA.VendorTracer:NavigateToVendor(npcID)
    end
end

-------------------------------------------------------------------------------
-- Module Registration Helper
-------------------------------------------------------------------------------

function HousingAddon:RegisterModule(name, module)
    HA[name] = module
    self:Debug("Module registered:", name)
end
