--[[
    Homestead - Waypoints Utility
    Unified waypoint system supporting both native WoW waypoints and TomTom

    This utility provides a consistent API for waypoint management regardless
    of which waypoint system the player prefers to use.
]]

local _, HA = ...

local Waypoints = {}
HA.Waypoints = Waypoints

-------------------------------------------------------------------------------
-- Configuration
-------------------------------------------------------------------------------

-- Default options
local defaults = {
    useTomTom = true,       -- Use TomTom if available
    useNative = true,       -- Use native WoW waypoints
    announceWaypoint = true, -- Print waypoint info to chat
    autoRemoveOnArrival = true, -- Remove waypoint when player arrives
    arrivalDistance = 0.01, -- Distance threshold for arrival (1% of map = ~10 yards)
}

-- Current waypoint state
local currentWaypoint = nil
local tomtomWaypoint = nil
local arrivalCheckTimer = nil
local StopArrivalCheck  -- forward declaration (used in StartArrivalCheck before definition)

local function PlayWaypointSound(soundKitKey)
    local soundKit = _G.SOUNDKIT
    local playSound = _G.PlaySound
    local soundID = soundKit and soundKit[soundKitKey]
    if playSound and soundID then
        playSound(soundID)
    end
end

local function GetDisplayableMapForPlayer()
    local MPP = HA.MapPinProvider
    if MPP and MPP.GetDisplayableMapForPlayer then
        return MPP:GetDisplayableMapForPlayer()
    end

    return C_Map.GetBestMapForUnit("player")
end

local function GetPlayerPositionForWaypoint()
    if not currentWaypoint then
        return nil, nil
    end

    local playerMapID = C_Map.GetBestMapForUnit("player")
    if playerMapID == currentWaypoint.mapID then
        return playerMapID, C_Map.GetPlayerMapPosition(playerMapID, "player")
    end

    local displayableMapID = GetDisplayableMapForPlayer()
    if displayableMapID == currentWaypoint.mapID then
        return displayableMapID, C_Map.GetPlayerMapPosition(displayableMapID, "player")
    end

    return nil, nil
end

local function ShowWaypointFailure(reason)
    if reason ~= "invalid_map" and reason ~= "invalid_point" then
        return
    end

    local message = _G.MAP_PIN_INVALID_MAP or "Cannot set a waypoint on this map."
    local errorFrame = _G.UIErrorsFrame
    local redFontColor = _G.RED_FONT_COLOR
    if errorFrame and redFontColor then
        errorFrame:AddMessage(message, redFontColor:GetRGBA())
    elseif HA.Addon then
        HA.Addon:Print(message)
    end
end

-------------------------------------------------------------------------------
-- TomTom Integration
-------------------------------------------------------------------------------

function Waypoints:IsTomTomAvailable()
    return TomTom and TomTom.AddWaypoint and TomTom.RemoveWaypoint and true or false
end

local function AddTomTomWaypoint(mapID, x, y, options)
    if not Waypoints:IsTomTomAvailable() then
        return nil
    end

    local opts = {
        title = options.title or "Waypoint",
        persistent = options.persistent or false,
        minimap = options.minimap ~= false,
        world = options.world ~= false,
        from = "Homestead",
    }

    -- TomTom expects coordinates in 0-1 format
    return TomTom:AddWaypoint(mapID, x, y, opts)
end

local function RemoveTomTomWaypoint(uid)
    if uid and Waypoints:IsTomTomAvailable() then
        TomTom:RemoveWaypoint(uid)
    end
end

-------------------------------------------------------------------------------
-- Native Waypoint System
-------------------------------------------------------------------------------

-- Set native WoW waypoint using the supertracking system
local function SetNativeWaypoint(mapID, x, y, options)
    if C_Map and C_Map.CanSetUserWaypointOnMap and not C_Map.CanSetUserWaypointOnMap(mapID) then
        return false, "invalid_map"
    end

    local mapPoint = UiMapPoint.CreateFromCoordinates(mapID, x, y)
    if not mapPoint then
        return false, "invalid_point"
    end

    -- Clear existing user waypoint only after the replacement is known valid.
    if C_Map.HasUserWaypoint and C_Map.HasUserWaypoint() then
        C_Map.ClearUserWaypoint()
    end

    C_Map.SetUserWaypoint(mapPoint)

    -- Enable supertracking
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
        C_SuperTrack.SetSuperTrackedUserWaypoint(true)
    end
    PlayWaypointSound("UI_MAP_WAYPOINT_SUPER_TRACK_ON")

    return true, nil
end

local function ClearNativeWaypoint(playFeedback)
    local clearedWaypoint = false
    if C_Map.HasUserWaypoint and C_Map.HasUserWaypoint() then
        C_Map.ClearUserWaypoint()
        clearedWaypoint = true
    end
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
        C_SuperTrack.SetSuperTrackedUserWaypoint(false)
    end
    if clearedWaypoint and playFeedback ~= false then
        PlayWaypointSound("UI_MAP_WAYPOINT_REMOVE")
    end
end

-------------------------------------------------------------------------------
-- Arrival Detection
-------------------------------------------------------------------------------

-- Check if player has arrived at waypoint
local function CheckArrival()
    if not currentWaypoint then
        return false
    end

    local playerMapID, playerPos = GetPlayerPositionForWaypoint()
    if not playerMapID then
        return false
    end

    if not playerPos then
        return false
    end

    local dx = playerPos.x - currentWaypoint.x
    local dy = playerPos.y - currentWaypoint.y
    local distance = math.sqrt(dx*dx + dy*dy)

    -- defaults.arrivalDistance is the only source: the profile key was never
    -- written by anything (its dead UpdateConfig mirror is gone too).
    return distance <= defaults.arrivalDistance
end

local function StartArrivalCheck()
    if arrivalCheckTimer then
        return -- Already checking
    end

    local checkInterval = 1.0 -- Check every second

    arrivalCheckTimer = C_Timer.NewTicker(checkInterval, function()
        if CheckArrival() then
            Waypoints:Arrive()
        elseif not currentWaypoint then
            -- Waypoint was cleared externally
            StopArrivalCheck()
        end
    end)
end

StopArrivalCheck = function()
    if arrivalCheckTimer then
        arrivalCheckTimer:Cancel()
        arrivalCheckTimer = nil
    end
end

-------------------------------------------------------------------------------
-- External Waypoint Change Detection
-------------------------------------------------------------------------------

-- this module never observed external waypoint changes — if the
-- player (or another addon) sets, moves, or clears the native waypoint, we'd
-- keep believing we still own it, and could later call Clear() on arrival
-- and wipe out whatever the player is now using the pin for.
local function IsNativeWaypointOurs()
    if not currentWaypoint then return true end  -- nothing of ours to compare against

    local point = _G.C_Map and _G.C_Map.GetUserWaypoint and _G.C_Map.GetUserWaypoint()
    if not point or not point.position then
        return false  -- no native waypoint at all right now; ours is gone
    end
    if point.uiMapID ~= currentWaypoint.mapID then
        return false
    end

    local dx = point.position.x - currentWaypoint.x
    local dy = point.position.y - currentWaypoint.y
    -- Tight tolerance: coordinates round-trip through the native waypoint
    -- API in the same 0-1 units we set them in, so any real difference here
    -- is a different point, not float noise.
    return (dx * dx + dy * dy) <= 0.0001 * 0.0001
end

local function OnUserWaypointUpdated()
    if not currentWaypoint then return end
    if IsNativeWaypointOurs() then return end

    -- The native waypoint no longer matches what we set — drop OUR claim
    -- only (internal bookkeeping + stop the arrival ticker). Never call
    -- ClearNativeWaypoint/RemoveTomTomWaypoint here: that would erase
    -- whatever the player (or another addon) just set, and
    -- ClearNativeWaypoint also toggles off C_SuperTrack, which would cancel
    -- the player's own super-tracked waypoint/quest.
    currentWaypoint = nil
    StopArrivalCheck()

    if HA.Addon then
        HA.Addon:Debug("Waypoints: native waypoint changed externally, releasing our claim")
    end
end

-------------------------------------------------------------------------------
-- Public API
-------------------------------------------------------------------------------

-- Set a waypoint
-- @param mapID: The map ID for the waypoint
-- @param x: X coordinate (0-1)
-- @param y: Y coordinate (0-1)
-- @param options: Optional table with title, persistent, etc.
function Waypoints:Set(mapID, x, y, options)
    options = options or {}

    -- Get user preferences
    local useTomTom = defaults.useTomTom
    local useNative = defaults.useNative
    if HA.Addon and HA.Addon.db and HA.Addon.db.profile and HA.Addon.db.profile.vendorTracer then
        local vendorTracer = HA.Addon.db.profile.vendorTracer
        if vendorTracer.useTomTom ~= nil then
            useTomTom = vendorTracer.useTomTom
        end
        if vendorTracer.useNativeWaypoints ~= nil then
            useNative = vendorTracer.useNativeWaypoints
        end
    end

    local success = false
    local nativeFailureReason = nil
    local previousTomTomWaypoint = tomtomWaypoint
    local replacementTomTomWaypoint = nil

    -- Set TomTom waypoint if preferred
    if useTomTom and self:IsTomTomAvailable() then
        replacementTomTomWaypoint = AddTomTomWaypoint(mapID, x, y, options)
        if replacementTomTomWaypoint then
            success = true
        end
    end

    -- Set native waypoint
    if useNative then
        local nativeSuccess, failureReason = SetNativeWaypoint(mapID, x, y, options)
        if nativeSuccess then
            success = true
        else
            nativeFailureReason = failureReason
        end
    end

    if success then
        if previousTomTomWaypoint and previousTomTomWaypoint ~= replacementTomTomWaypoint then
            RemoveTomTomWaypoint(previousTomTomWaypoint)
        end
        tomtomWaypoint = replacementTomTomWaypoint

        -- Store current waypoint info
        currentWaypoint = {
            mapID = mapID,
            x = x,
            y = y,
            title = options.title,
            data = options.data,
        }

        -- Self-normalize against the native API's round-trip:
        -- SetUserWaypoint may quantize coordinates, and USER_WAYPOINT_UPDATED
        -- fires for our own set — comparing our RAW values against the
        -- quantized readback could mismatch and silently drop our claim
        -- milliseconds after every Set. Store what the API actually holds so
        -- IsNativeWaypointOurs compares like with like; the tolerance then
        -- only ever absorbs float noise. (Events dispatch after the current
        -- execution finishes, so this store always lands before the handler.)
        local livePoint = _G.C_Map and _G.C_Map.GetUserWaypoint and _G.C_Map.GetUserWaypoint()
        if livePoint and livePoint.position and livePoint.uiMapID == mapID then
            currentWaypoint.x = livePoint.position.x
            currentWaypoint.y = livePoint.position.y
        end

        -- Start arrival checking if enabled
        if defaults.autoRemoveOnArrival then
            StartArrivalCheck()
        end

        -- Announce waypoint
        if HA.Addon and defaults.announceWaypoint then
            local mapInfo = C_Map.GetMapInfo(mapID)
            local zoneName = mapInfo and mapInfo.name or "Unknown"
            local coordStr = string.format("%.1f, %.1f", x * 100, y * 100)

            HA.Addon:Print("Waypoint set to:", options.title or "Destination")
            HA.Addon:Print("  " .. zoneName .. " (" .. coordStr .. ")")
        end
    elseif useNative and nativeFailureReason then
        ShowWaypointFailure(nativeFailureReason)
    end

    if not success then
        return false, nativeFailureReason
    end
    return true
end

-- The player reached the current waypoint (walked up, or opened the tracked
-- vendor's shop). name overrides the waypoint title in the chat line.
function Waypoints:Arrive(name)
    local title = name or (currentWaypoint and currentWaypoint.title) or "destination"

    if defaults.autoRemoveOnArrival then
        self:Clear()
    end

    if HA.Addon and defaults.announceWaypoint then
        HA.Addon:Print("Arrived at", title)
    end
end

-- Clear current waypoint
function Waypoints:Clear(playFeedback)
    -- Remove TomTom waypoint
    if tomtomWaypoint then
        RemoveTomTomWaypoint(tomtomWaypoint)
        tomtomWaypoint = nil
    end

    -- Clear native waypoint
    ClearNativeWaypoint(playFeedback)

    -- Clear state
    currentWaypoint = nil

    -- Stop arrival checking
    StopArrivalCheck()
end

-- Get current waypoint info
function Waypoints:GetCurrent()
    return currentWaypoint
end

-- Check if a waypoint is set
function Waypoints:HasWaypoint()
    return currentWaypoint ~= nil
end

-- Get distance to current waypoint (returns nil if not on same map)
function Waypoints:GetDistanceToCurrent()
    if not currentWaypoint then
        return nil
    end

    local playerMapID, playerPos = GetPlayerPositionForWaypoint()
    if not playerMapID then
        return nil, "different_map"
    end

    if not playerPos then
        return nil, "no_position"
    end

    local dx = playerPos.x - currentWaypoint.x
    local dy = playerPos.y - currentWaypoint.y
    return math.sqrt(dx*dx + dy*dy)
end

-- Set waypoint to a vendor
function Waypoints:SetToVendor(vendor)
    if not vendor or not vendor.mapID then
        return false
    end

    local mapID, x, y = HA.VendorFilter.GetVendorWaypoint(vendor)
    if not x or not y then
        return false
    end

    return self:Set(mapID, x, y, {
        title = HA.VendorData:GetVendorName(vendor) or "Vendor",
        data = {
            type = "vendor",
            npcID = vendor.npcID,
            vendor = vendor,
        },
    })
end

-------------------------------------------------------------------------------
-- Utility Functions
-------------------------------------------------------------------------------

-- Format coordinates for display
function Waypoints:FormatCoords(x, y, precision)
    precision = precision or 1
    local format = "%." .. precision .. "f, %." .. precision .. "f"
    return string.format(format, x * 100, y * 100)
end

-- Get map name by ID
function Waypoints:GetMapName(mapID)
    local mapInfo = C_Map.GetMapInfo(mapID)
    return mapInfo and mapInfo.name or "Unknown"
end

-- Convert coordinates between formats
function Waypoints:NormalizeCoords(x, y)
    -- If coordinates are > 1, assume they're in 0-100 format
    if x > 1 or y > 1 then
        return x / 100, y / 100
    end
    return x, y
end

-------------------------------------------------------------------------------
-- Configuration Sync
-------------------------------------------------------------------------------

function Waypoints:UpdateConfig()
    if not HA.Addon or not HA.Addon.db or not HA.Addon.db.profile then
        return
    end

    local profile = HA.Addon.db.profile
    local vendorTracer = profile.vendorTracer

    if vendorTracer then
        if vendorTracer.useTomTom ~= nil then
            defaults.useTomTom = vendorTracer.useTomTom
        end
        if vendorTracer.useNativeWaypoints ~= nil then
            defaults.useNative = vendorTracer.useNativeWaypoints
        end
    end

    -- announceWaypoint/autoRemoveOnArrival/arrivalDistance used to
    -- read profile.* keys that nothing in the codebase ever writes (no
    -- options UI, no other caller) — hard-coded to defaults.* in practice.
    -- Removed rather than wired to new options (not asked for here).
end
-------------------------------------------------------------------------------
-- Initialization
-------------------------------------------------------------------------------

function Waypoints:Initialize()
    self:UpdateConfig()

    -- Observe external native-waypoint changes (see
    -- OnUserWaypointUpdated above).
    local watcherFrame = CreateFrame("Frame")
    watcherFrame:RegisterEvent("USER_WAYPOINT_UPDATED")
    watcherFrame:SetScript("OnEvent", OnUserWaypointUpdated)

    if HA.Addon then
        HA.Addon:Debug("Waypoints utility initialized")
        if self:IsTomTomAvailable() then
            HA.Addon:Debug("TomTom detected and available")
        end
    end
end

-------------------------------------------------------------------------------
-- Module Registration
-------------------------------------------------------------------------------

if HA.Addon then
    HA.Addon:RegisterModule("Waypoints", Waypoints)
end

