--[[
    Homestead - Overlay System
    Core framework for displaying collection status icons on item frames

    IMPORTANT: This is an original implementation built from scratch.
    It does not copy or derive from any other addon's overlay system.
]]

local _, HA = ...

local Overlay = {}
HA.Overlay = Overlay

-- Local references
local Constants = HA.Constants
local Events = HA.Events

-- Configuration
local OVERLAY_CONFIG = Constants.Overlay or {
    ICON_SIZE = 14,
    DEFAULT_ANCHOR = "TOPLEFT",
    OFFSET_X = 2,
    OFFSET_Y = -2,
    UPDATE_THROTTLE = 0.1,
    LEVEL_OFFSET = 10,
}

-- guards Initialize() against double registration now that it's
-- actually wired into core.lua's OnEnable — matches the isInitialized
-- pattern other modules (e.g. Modules/CatalogScanner.lua) already use.
local isInitialized = false

-- Track all created overlays
local activeOverlays = {}
-- Weak-keyed parent -> overlay mapping so Homestead never writes fields onto Blizzard frames.
local overlaysByParent = setmetatable({}, { __mode = "k" })

-- Read-only fallback for nil-opts SetHomestoneState callers (see its comment).
local EMPTY_OPTS = {}
local overlayCount = 0
local externalRefreshers = {}
local externalRefresherScopes = {}

local function GetProfileOverlaySettings()
    return HA.Addon and HA.Addon.db and HA.Addon.db.profile and HA.Addon.db.profile.overlay
end

local function GetAnchorOffsets(anchor, offsetX, offsetY)
    offsetX = offsetX or OVERLAY_CONFIG.OFFSET_X
    offsetY = offsetY or OVERLAY_CONFIG.OFFSET_Y

    if anchor == "TOPRIGHT" then
        offsetX = -offsetX
    elseif anchor == "BOTTOMLEFT" then
        offsetY = -offsetY
    elseif anchor == "BOTTOMRIGHT" then
        offsetX = -offsetX
        offsetY = -offsetY
    elseif anchor == "CENTER" then
        offsetX = 0
        offsetY = 0
    end

    return offsetX, offsetY
end

local function ApplyIconDefinition(texture, definition)
    if not texture or not definition then return end

    if type(definition) == "table" and definition.atlas and texture.SetAtlas then
        texture:SetAtlas(definition.atlas, false)
    else
        texture:SetTexture(definition)
    end
end

local function GetHomestoneColor(state)
    local colors = Constants and Constants.Colors
    if not colors then return nil end

    if state == "owned" then
        return colors.COLLECTED
    elseif state == "in_bags_unlearned" then
        return colors.IN_BAGS_UNLEARNED
    elseif state == "unowned" then
        return colors.NOT_COLLECTED
    end

    return nil
end

local homestoneBaseColor = { r = 1, g = 1, b = 1, a = 1 }

local function GetHomestoneBaseColor(state)
    local color = GetHomestoneColor(state)
    if not color then return nil end

    homestoneBaseColor.r = 0.55 + (color.r * 0.45)
    homestoneBaseColor.g = 0.55 + (color.g * 0.45)
    homestoneBaseColor.b = 0.55 + (color.b * 0.45)
    homestoneBaseColor.a = color.a or 1
    return homestoneBaseColor
end

local function PositionHomestoneTexture(parent, texture, size, anchor, offsetX, offsetY)
    if not texture then return end

    texture:ClearAllPoints()
    texture:SetPoint(anchor, parent, anchor, offsetX, offsetY)
    texture:SetSize(size, size)
end

local function PositionHomestoneGlow(base, glow, size)
    if not base or not glow then return end

    glow:ClearAllPoints()
    glow:SetPoint("CENTER", base, "CENTER", 0, 0)
    glow:SetSize(size, size)
end

-------------------------------------------------------------------------------
-- Overlay Creation
-------------------------------------------------------------------------------

-- Look up an existing overlay created for parentFrame without reading parentFrame properties.
function Overlay:GetOverlay(parentFrame)
    if not parentFrame then return nil end
    return overlaysByParent[parentFrame]
end

-- Create a new overlay frame for an item button
function Overlay:CreateOverlay(parentFrame, updateFunc)
    if not parentFrame then return nil end

    -- Check if overlay already exists
    local existingOverlay = overlaysByParent[parentFrame]
    if existingOverlay then
        return existingOverlay
    end

    overlayCount = overlayCount + 1

    -- Use unnamed frames/textures to avoid polluting the global namespace.
    -- Parenting to parentFrame without SetFrameStrata inherits the parent's strata.
    local overlay = CreateFrame("Frame", nil, parentFrame)

    -- Configure overlay for this parent
    overlay:SetParent(parentFrame)
    overlay:SetAllPoints(parentFrame)
    overlay:SetFrameLevel(parentFrame:GetFrameLevel() + OVERLAY_CONFIG.LEVEL_OFFSET)
    overlay:Show()

    -- Store update function
    overlay.updateFunc = updateFunc

    -- Store reference in weak-keyed table (never mutate parentFrame)
    overlaysByParent[parentFrame] = overlay

    -- Track active overlay
    activeOverlays[overlay] = true

    return overlay
end

-------------------------------------------------------------------------------
-- Icon Display
-------------------------------------------------------------------------------

function Overlay:EnsureHomestoneTextures(parent)
    if not parent then return nil, nil end

    if parent.HomestoneBase and parent.HomestoneGlow then
        return parent.HomestoneBase, parent.HomestoneGlow
    end

    local base = parent.HomestoneBase or parent:CreateTexture(nil, "OVERLAY")
    local glow = parent.HomestoneGlow or parent:CreateTexture(nil, "OVERLAY")

    parent.HomestoneBase = base
    parent.HomestoneGlow = glow

    return base, glow
end

function Overlay:SetHomestoneState(parent, state, opts)
    if not parent then return end

    local base, glow = self:EnsureHomestoneTextures(parent)
    if not base or not glow then return end

    if state == nil then
        self:ClearHomestoneTextures(parent)
        return
    end

    local settings = GetProfileOverlaySettings()
    -- Shared empty fallback: nil-opts callers (Containers, Merchant) sit on the
    -- hottest refresh path, and this function only ever reads opts. Never write
    -- into EMPTY_OPTS.
    opts = opts or EMPTY_OPTS

    local size = opts.size or (settings and settings.iconSize) or OVERLAY_CONFIG.ICON_SIZE
    local anchor = opts.anchor or (settings and settings.iconAnchor) or OVERLAY_CONFIG.DEFAULT_ANCHOR
    local offsetX, offsetY = GetAnchorOffsets(anchor, opts.offsetX, opts.offsetY)

    -- Reuse the per-overlay options table in place instead of
    -- allocating a new table on every call (CatalogOverlay
    -- pattern). Every field is always overwritten below, so no field can
    -- carry a stale value from a previous slot/state.
    local homestoneOptions = parent.HomestoneOptions
    if not homestoneOptions then
        homestoneOptions = {}
        parent.HomestoneOptions = homestoneOptions
    end

    -- Nothing to redo when the marker already shows this state at this size
    -- and place. The colours and artwork follow from the state alone, so the
    -- seven values below decide everything this function would set.
    if parent.HomestoneState == state
            and homestoneOptions.size == size
            and homestoneOptions.anchor == anchor
            and homestoneOptions.effOffsetX == offsetX
            and homestoneOptions.effOffsetY == offsetY
            and base:IsShown()
            and glow:IsShown() then
        homestoneOptions.offsetX = opts.offsetX
        homestoneOptions.offsetY = opts.offsetY
        return
    end

    parent.HomestoneState = state
    homestoneOptions.size = size
    homestoneOptions.anchor = anchor
    homestoneOptions.offsetX = opts.offsetX
    homestoneOptions.offsetY = opts.offsetY
    homestoneOptions.effOffsetX = offsetX
    homestoneOptions.effOffsetY = offsetY

    PositionHomestoneTexture(parent, base, size, anchor, offsetX, offsetY)
    PositionHomestoneGlow(base, glow, size * 1.12)

    local icons = Constants and Constants.Icons
    ApplyIconDefinition(base, icons and icons.HOMESTONE_BASE)
    ApplyIconDefinition(glow, icons and icons.HOMESTONE_INNERGLOW)

    local color = GetHomestoneColor(state)
    local baseColor = GetHomestoneBaseColor(state)
    if color then
        base:SetVertexColor(baseColor.r, baseColor.g, baseColor.b, baseColor.a or 1)
        glow:SetVertexColor(color.r, color.g, color.b, color.a or 1)
    else
        base:SetVertexColor(1, 1, 1, 1)
        glow:SetVertexColor(1, 1, 1, 1)
    end

    base:Show()
    glow:Show()
end

function Overlay:ClearHomestoneTextures(parent)
    if not parent then return end

    if parent.HomestoneState == nil
            and not (parent.HomestoneBase and parent.HomestoneBase:IsShown())
            and not (parent.HomestoneGlow and parent.HomestoneGlow:IsShown()) then
        return
    end

    if parent.HomestoneBase then
        parent.HomestoneBase:Hide()
        parent.HomestoneBase:SetTexture(nil)
    end
    if parent.HomestoneGlow then
        parent.HomestoneGlow:Hide()
        parent.HomestoneGlow:SetTexture(nil)
    end

    parent.HomestoneState = nil
end

-- Clear the icon on an overlay
function Overlay:ClearIcon(overlay)
    self:ClearHomestoneTextures(overlay)
end

-------------------------------------------------------------------------------
-- Update Functions
-------------------------------------------------------------------------------

-- Request update for a specific overlay type
function Overlay:RequestUpdate(updateType)
    Events:RequestUpdate(updateType)
end

-- Refresh all active overlays.
-- runExternal (default true): whether to also run the externalRefreshers pass
-- (Baganator/BetterBags/etc). The "bags" event fires on every bag
-- change and each external bag addon already refreshes itself via its own
-- hook, so the high-frequency bags path passes false to skip the redundant
-- external pass; other call sites are unaffected by the default.
-- scope: passed through to RefreshExternalOverlays (nil runs every refresher).
function Overlay:RefreshAll(runExternal, scope)
    for overlay in pairs(activeOverlays) do
        if overlay.updateFunc then
            local success, err = pcall(overlay.updateFunc, overlay)
            if not success then
                HA.Addon:Debug("Error updating overlay:", err)
            end
        end
    end

    if runExternal ~= false then
        self:RefreshExternalOverlays(scope)
    end
end

-- Refresh addon-owned external overlays (Baganator, BetterBags, etc).
-- scope names why the pass runs: "iconStyle" (icon size or anchor changed) or
-- "ownership" (an item's owned state changed). A refresher registered for one
-- scope is skipped by a pass for another; a pass with no scope runs them all.
function Overlay:RefreshExternalOverlays(scope)
    for key, refreshFunc in pairs(externalRefreshers) do
        local ownScope = externalRefresherScopes[key]
        if not scope or not ownScope or ownScope == scope then
            local success, err = pcall(refreshFunc)
            if not success then
                HA.Addon:Debug("Error refreshing external overlays:", key, err)
            end
        end
    end
end

-------------------------------------------------------------------------------
-- Frame Hooking Utilities
-------------------------------------------------------------------------------

-- Add overlay to a frame with a custom update function
function Overlay:AddToFrame(frame, updateFunc)
    if not frame then return nil end

    local overlay = self:CreateOverlay(frame, updateFunc)
    if overlay and updateFunc then
        updateFunc(overlay)
    end

    return overlay
end

-------------------------------------------------------------------------------
-- Configuration
-------------------------------------------------------------------------------

-- Update overlay configuration
function Overlay:UpdateConfig()
    local db = HA.Addon and HA.Addon.db and HA.Addon.db.profile.overlay
    if not db then return end

    -- Update icon size for all active overlays
    for overlay in pairs(activeOverlays) do
        if overlay.icon then
            overlay.icon:SetSize(db.iconSize or OVERLAY_CONFIG.ICON_SIZE,
                                  db.iconSize or OVERLAY_CONFIG.ICON_SIZE)
        end
        if overlay.HomestoneState then
            local prev = overlay.HomestoneOptions
            self:SetHomestoneState(overlay, overlay.HomestoneState, {
                size    = db.iconSize or OVERLAY_CONFIG.ICON_SIZE,
                anchor  = db.iconAnchor or OVERLAY_CONFIG.DEFAULT_ANCHOR,
                offsetX = prev and prev.offsetX,
                offsetY = prev and prev.offsetY,
            })
        end
    end

    self:RefreshExternalOverlays("iconStyle")
end

-- Set icon position for an overlay
function Overlay:SetIconPosition(overlay, anchor)
    if not overlay or not overlay.icon then return end

    anchor = anchor or OVERLAY_CONFIG.DEFAULT_ANCHOR

    overlay.icon:ClearAllPoints()

    local offsetX = OVERLAY_CONFIG.OFFSET_X
    local offsetY = OVERLAY_CONFIG.OFFSET_Y

    -- Adjust offsets based on anchor
    if anchor == "TOPRIGHT" then
        offsetX = -offsetX
    elseif anchor == "BOTTOMLEFT" then
        offsetY = -offsetY
    elseif anchor == "BOTTOMRIGHT" then
        offsetX = -offsetX
        offsetY = -offsetY
    elseif anchor == "CENTER" then
        offsetX = 0
        offsetY = 0
    end

    overlay.icon:SetPoint(anchor, overlay, anchor, offsetX, offsetY)
    if overlay.HomestoneState then
        self:SetHomestoneState(overlay, overlay.HomestoneState, { anchor = anchor })
    end
end

-- Register an external refresher for addon-owned overlays.
-- scope (optional) limits which passes run it, see RefreshExternalOverlays:
--   nil         every pass
--   "iconStyle" icon size/anchor passes, and the full pass
--   "ownership" ownership passes, and the full pass
--   "full"      only the full pass (a module that repaints itself on both
--               kinds of change through its own subscriptions)
function Overlay:RegisterExternalRefresher(key, refreshFunc, scope)
    if not key or type(refreshFunc) ~= "function" then return end
    externalRefreshers[key] = refreshFunc
    externalRefresherScopes[key] = scope
end

-- Unregister a previously registered external refresher
function Overlay:UnregisterExternalRefresher(key)
    if not key then return end
    externalRefreshers[key] = nil
    externalRefresherScopes[key] = nil
end

-------------------------------------------------------------------------------
-- Initialization
-------------------------------------------------------------------------------

-- Overlay:Initialize() had zero call sites for a while, so its
-- RegisterCallback wiring never ran — now wired from core.lua's OnEnable
-- (guarded above against double registration if OnEnable is ever re-entered).
-- Ownership rule for what gets registered HERE: per-surface refreshes belong
-- to the surface modules that already own them (Overlay/Containers.lua owns
-- "bags"; Overlay/Merchant.lua repaints its buttons from merchant events
-- and its own ownership subscription). Registering "bags" here too would run
-- a second, parallel full-pool sweep (Overlay:RefreshAll walks the SAME
-- activeOverlays that Containers' own per-surface refresh already walks via
-- its overlay updateFuncs) — pure duplicate work, traced and confirmed when
-- Initialize() was wired in. Merchant buttons carry no updateFunc; a full
-- repaint reaches them through the refresher Merchant.lua registers. Overlay:Initialize() therefore registers ONLY genuinely
-- cross-surface triggers: OWNERSHIP_UPDATED (no surface module owns "every
-- overlay, everywhere" repaint on an ownership change) and "all" (the one
-- RequestUpdate("all") requester is OWNERSHIP_UPDATED's own handler below,
-- which has no separate direct-call path — Core/core.lua's one direct
-- Overlay:RefreshAll() caller, HousingAddon:RefreshAllOverlays(), fires once
-- on PLAYER_ENTERING_WORLD, an unrelated one-time login trigger, not a
-- competing path to the same event).
function Overlay:Initialize()
    if isInitialized then return end
    isInitialized = true

    -- the "all" callback is the only path into Overlay:RefreshAll()
    -- that OWNERSHIP_UPDATED reaches (confirmed: no other RequestUpdate("all")
    -- or Fire("all") caller exists anywhere in the addon), so this is where
    -- the actual bag-overlay repaint work happens. Workload is overlayCount
    -- (the overlay-count local this file already tracks) — no new scan added to
    -- compute it.
    Events:RegisterCallback("all", function()
        HA.PerformanceTrace:Measure("bag_refresh", overlayCount, Overlay.RefreshAll, Overlay, nil, "ownership")
    end)

    -- Routed through RequestUpdate rather than calling RefreshAll directly:
    -- Events:Fire is synchronous, and a refresh can itself fire
    -- OWNERSHIP_UPDATED (e.g. IsOwnedFresh in write mode discovering new
    -- ownership mid-refresh), so a direct call would recurse inside the
    -- outer refresh. RequestUpdate defers to the next timer tick and
    -- coalesces repeat fires into one repaint via the "all" registration
    -- above — every trigger into RefreshAll here goes through exactly this
    -- one deferred, coalesced route.
    --
    -- measured separately from the "all" callback above (not
    -- nested — this handler only schedules the deferred repaint via
    -- RequestUpdate; the actual RefreshAll measurement above runs later, on
    -- its own timer pump). Workload is the update type it requests, already
    -- a literal in this line.
    Events:RegisterCallback("OWNERSHIP_UPDATED", function()
        HA.PerformanceTrace:Measure("ownership_update", "all", Events.RequestUpdate, Events, "all")
    end)

    HA.Addon:Debug("Overlay system initialized")
end
