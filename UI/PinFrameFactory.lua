--[[
    Homestead - PinFrameFactory
    Frame creation and color management for vendor map pins

    Extracted from VendorMapPins.lua to reduce file size.
    Creates vendor pins, badge pins, and minimap pin frames.
    Color/size helpers used by Options.lua for preview swatches.
]]

local _, HA = ...

local PinFrameFactory = {}
HA.PinFrameFactory = PinFrameFactory

-------------------------------------------------------------------------------
-- Pin Color Presets
-------------------------------------------------------------------------------

local PIN_COLOR_PRESETS = {
    default   = { 1.0, 1.0, 1.0 },   -- Natural atlas gold (no tint)
    green     = { 0.2, 1.0, 0.2 },   -- Bright Green
    blue      = { 0.3, 0.6, 1.0 },   -- Ice Blue
    lightblue = { 0.6, 0.85, 1.0 },  -- Light Blue
    purple    = { 0.7, 0.3, 1.0 },   -- Purple
    pink      = { 1.0, 0.4, 0.7 },   -- Pink
    red       = { 1.0, 0.2, 0.2 },   -- Red
    cyan      = { 0.2, 1.0, 1.0 },   -- Cyan
    white     = { 1.0, 1.0, 1.0 },   -- White (desaturated icon, no tint)
    yellow    = { 1.0, 0.9, 0.3 },   -- Yellow
}

-- Alpha applied when vertex-tinting a desaturated vendor pin atlas.
-- Exposed as a module-level constant so the Options preview widget can match
-- the in-game render exactly (single source of truth for the tint alpha).
PinFrameFactory.DESAT_ALPHA = 0.95

-- Default minimap icon size (HandyNotes standard)
local MINIMAP_ICON_SIZE = 12

-------------------------------------------------------------------------------
-- Pin Color & Size Helpers
-------------------------------------------------------------------------------

function PinFrameFactory:GetPinColor()
    local db = HA.Addon and HA.Addon.db
    if not db then return 1, 1, 1 end
    local preset = db.profile.vendorTracer.pinColorPreset or "default"
    if preset == "custom" then
        local c = db.profile.vendorTracer.pinColorCustom
        return c and c.r or 1, c and c.g or 1, c and c.b or 1
    end
    local colors = PIN_COLOR_PRESETS[preset]
    if colors then return colors[1], colors[2], colors[3] end
    return 1, 1, 1
end

function PinFrameFactory:GetPinIconSize()
    local db = HA.Addon and HA.Addon.db
    if not db then return 10 end
    local size = db.profile.vendorTracer.pinIconSize or 10
    return math.max(8, math.min(18, size))
end

function PinFrameFactory:GetMinimapIconSize()
    local db = HA.Addon and HA.Addon.db
    if not db then return MINIMAP_ICON_SIZE end
    return db.profile.vendorTracer.minimapIconSize or MINIMAP_ICON_SIZE
end

function PinFrameFactory:IsCustomPinColor()
    local db = HA.Addon and HA.Addon.db
    if not db then return false end
    local preset = db.profile.vendorTracer.pinColorPreset or "default"
    return preset ~= "default"
end

-------------------------------------------------------------------------------
-- Frame Creation Helpers
-------------------------------------------------------------------------------

local function GetWorldPinVisualSizes(baseSize)
    -- The world-map wrapper uses a counter-scale tied to effective scale,
    -- which can reduce apparent size at high resolutions. Compensate by
    -- sizing the frame and icon relative to the UIParent effective scale
    -- so the slider value matches perceived on-screen size.
    local uiScale = UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale() or 1
    local scaleCompensation = (uiScale > 0) and (1 / uiScale) or 1
    local adjustedSize = math.floor((baseSize * scaleCompensation) + 0.5)
    local iconSize = math.floor((adjustedSize * 1.15) + 0.5)
    return adjustedSize, 0, iconSize
end

local function GetVendorCountTextMetrics(baseSize)
    local uiScale = UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale() or 1
    local scaleCompensation = (uiScale > 0) and (1 / uiScale) or 1
    local adjusted = baseSize * scaleCompensation
    local fontSize = math.max(8, math.floor(adjusted * 0.50))
    local offset = math.max(2, math.floor(adjusted * 0.18))
    return fontSize, offset
end

local function GetBadgeCountTextMetrics(baseSize)
    local uiScale = UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale() or 1
    local scaleCompensation = (uiScale > 0) and (1 / uiScale) or 1
    local adjusted = baseSize * scaleCompensation
    local fontSize = math.max(8, math.floor(adjusted * 0.46))
    local offset = math.max(1, math.floor(adjusted * 0.12))
    return fontSize, offset
end

-------------------------------------------------------------------------------
-- Vendor Pin Frame (zone-level individual vendor pins)
-------------------------------------------------------------------------------

function PinFrameFactory:CreateVendorPinFrame(vendor, isOppositeFaction, sourceFilterOverride)
    local frame = CreateFrame("Frame", nil, UIParent)
    frame.hsPinKind = "vendor"
    frame:EnableMouse(true)

    -- Housing icon. Size, tint and the faction emblem are style, set by
    -- ApplyWorldPinStyle below and again every time the frame is handed out.
    -- profession-shop vendors get a distinct pin treatment.
    -- No confirmed compact (32px map-pin-sized) "profession sign" atlas was
    -- found in the local Blizzard UI source checkout (Blizzard_Professions
    -- atlases are all large-panel textures, not pin icons) — shipping an
    -- unverified atlas string risks a silently blank icon. Default: reuse
    -- the housing-vendor atlas with a gold/amber tint (guaranteed to render).
    -- CANDIDATE ATLASES for the live-testing visual pass (UNVERIFIED — none
    -- confirmed to exist; probe in-game first with e.g.
    -- /run print(C_Texture.GetAtlasInfo("professions-icon-crafting") ~= nil)
    -- for each candidate before wiring one in):
    --   "professions-icon-crafting"
    --   "poi-traveldeliveries-icon"
    --   "worldquest-icon-profession"
    frame.icon = frame:CreateTexture(nil, "ARTWORK")
    frame.icon:SetPoint("CENTER")
    frame.icon:SetAtlas("housing-decor-vendor_32", false)

    -- Store vendor data and status
    frame.vendor = vendor
    frame.isOppositeFaction = isOppositeFaction

    self:ApplyWorldPinStyle(frame)
    self:RefreshVendorPinCount(frame, vendor, nil, sourceFilterOverride)

    -- Tooltip/click handlers (delegate to VendorMapPins at runtime)
    frame:SetScript("OnEnter", function(self) -- luacheck: ignore 432
        if HA.VendorMapPins then
            HA.VendorMapPins:ShowVendorTooltip(self, self.vendor)
        end
    end)
    frame:SetScript("OnLeave", function(self) -- luacheck: ignore 432
        if HA.VendorMapPins then
            HA.VendorMapPins:OnPinLeave()
        end
    end)
    frame:SetScript("OnMouseUp", function(self, button) -- luacheck: ignore 432
        if button == "LeftButton" and HA.VendorMapPins then
            HA.VendorMapPins:SetWaypointToVendor(self.vendor)
        end
    end)

    return frame
end

-------------------------------------------------------------------------------
-- Source-typed pin factory
--
-- Dispatch entry for the pin source provider registry. Returns a frame for a
-- pin record of the given source type. The "vendor" path delegates to
-- CreateVendorPinFrame and the "drop" path to CreateDropPinFrame.
-- Future source types (profession, quest, achievement, shop) plug in here
-- without modifying the registry iterator in VendorMapPins.
-------------------------------------------------------------------------------

function PinFrameFactory:CreateSourcePinFrame(sourceType, record)
    if not record then return nil end

    if sourceType == "vendor" then
        return self:CreateVendorPinFrame(record.vendor, record.isOppositeFaction)
    elseif sourceType == "drop" then
        return self:CreateDropPinFrame(record)
    end

    -- Other source types (profession, quest, achievement, shop) are reserved
    -- registry slots awaiting their own implementations.
    return nil
end

-------------------------------------------------------------------------------
-- Drop Pin Frame
--
-- Visually distinct from vendor pins so filter = "Drop" reads at a glance.
-- Same base size as vendor pins for consistency. Click does nothing (no
-- waypoint target for a mob drop); hover surfaces mob/zone/notes via
-- VendorMapPins:ShowDropPinTooltip.
-------------------------------------------------------------------------------

function PinFrameFactory:CreateDropPinFrame(record)
    local frame = CreateFrame("Frame", nil, UIParent)
    frame.hsPinKind = "drop"
    frame:EnableMouse(true)

    -- Homestead decor-drop art: housing vendor bag with a dungeon skull.
    frame.icon = frame:CreateTexture(nil, "ARTWORK")
    frame.icon:SetPoint("CENTER")
    frame.icon:SetTexture(HA.Constants.TEXTURE_ROOT .. "HomesteadDropIcon_32")

    frame.record = record
    self:ApplyWorldPinStyle(frame)

    frame:SetScript("OnEnter", function(self) -- luacheck: ignore 432
        if HA.VendorMapPins then
            HA.VendorMapPins:ShowDropPinTooltip(self, self.record)
        end
    end)
    frame:SetScript("OnLeave", function() -- luacheck: ignore 432
        if HA.VendorMapPins then
            HA.VendorMapPins:OnPinLeave()
        end
    end)

    self:RefreshDropPinCount(frame, record)

    return frame
end

-- Refreshes vendor count text on an existing vendor pin frame.
-- Used by frame pooling so reused frames always show current collection
-- counts. `reason` (optional, defaults to "cold_pin_render") is only used to
-- label a self-heal BadgeCalculation:RequestPrewarm call on a double cache
-- miss — the HS_VENDOR_STATS_WARMED listener below passes "fill_double_miss"
-- so the two call sites are distinguishable in a report.
function PinFrameFactory:RefreshVendorPinCount(frame, vendor, reason, sourceFilterOverride)
    if not frame then return end

    local showCounts = HA.Addon and HA.Addon.db and HA.Addon.db.profile.vendorTracer.showPinCounts ~= false
    if not showCounts then
        if frame.count then
            frame.count:Hide()
        end
        -- reset on every acquire path (this function runs on
        -- every AcquireVendorFrame call) so a recycled frame never carries a
        -- stale pending flag from whatever it last showed.
        frame.hsStatsPending = false
        return
    end

    -- respect the active source filter so pin counts match the
    -- side-panel filter, unless a caller (e.g. HybridMinimap) passes an explicit
    -- override. Defensive fallback to "all" if MapSidePanel isn't loaded yet.
    local sourceFilter = sourceFilterOverride
    if not sourceFilter then
        sourceFilter = "all"
        if HA.MapSidePanel and HA.MapSidePanel.GetSourceFilter then
            sourceFilter = HA.MapSidePanel:GetSourceFilter() or "all"
        end
    end

    -- Whether this frame was ALREADY a double miss before this call — used
    -- below to skip repainting an unchanged "..." placeholder.
    local wasPending = frame.hsStatsPending

    -- two-tier peek. The prewarm only
    -- ever warms "all"-filter cache keys (BadgeCalculation's vendor-stats
    -- batch always calls GetVendorStats(vendor, "all")), but a render can be
    -- under any active filter — peeking ONLY the active filter's key against
    -- an "all"-only-warmed cache meant a non-"all" filter's placeholder
    -- never healed (permanent divergence, not just a slow fill). A later
    -- correction: an "all" hit does NOT mean per-item presentations
    -- are cached — GetItemPresentation/GetAllSources are not memoized, so
    -- BuildVendorStats still allocates fresh presentation tables per item
    -- synchronously here. What "all" being warm buys is the requirement-met
    -- and ownership caches underneath (the genuinely expensive part, per
    -- profiling) — still far cheaper than a fully cold compute, but not free;
    -- its real cost under a non-"all" filter is unmeasured.
    local stats
    if vendor and HA.VendorMapPins and HA.VendorMapPins.PeekVendorStats then
        stats = HA.VendorMapPins:PeekVendorStats(vendor, sourceFilter)
        if not stats and sourceFilter ~= "all"
                and HA.VendorMapPins:PeekVendorStats(vendor, "all")
                and HA.VendorMapPins.GetVendorStats then
            stats = HA.VendorMapPins:GetVendorStats(vendor, sourceFilter)
        end
    end

    if stats then
        frame.hsStatsPending = false
    else
        -- Double miss: neither the active filter nor "all" is warm yet.
        frame.hsStatsPending = true
        -- Self-heal instead of waiting on whatever unrelated trigger last
        -- fired the prewarm — covers the prewarm-never-ran case and
        -- server-midnight cache-key rollover. RequestPrewarm's own 1s
        -- debounce (BadgeCalculation.lua) makes this safe to call from
        -- every double-miss acquire-path render.
        -- NOT called when reason == "fill_double_miss" (the
        -- HS_VENDOR_STATS_WARMED listener below): that event only fires
        -- mid-pass, so this call could only ever schedule a redundant
        -- rerun, never start a healing pass (per review).
        if reason ~= "fill_double_miss" and HA.BadgeCalculation and HA.BadgeCalculation.RequestPrewarm then
            HA.BadgeCalculation:RequestPrewarm(reason or "cold_pin_render")
        end
    end

    if stats and (stats.total or 0) <= 0 then
        if frame.count then
            frame.count:Hide()
        end
        return
    end

    local baseSize = frame:GetWidth() or self:GetPinIconSize()
    local fontSize = GetVendorCountTextMetrics(baseSize)

    if not stats and wasPending and frame.count and frame.count:IsShown()
            and frame.hsCountFontSize == fontSize then
        -- Still a double miss and the frame already shows the "..."
        -- placeholder from last time at this size — nothing changed, skip
        -- repainting identical text. Main call site: the
        -- HS_VENDOR_STATS_WARMED listener re-firing for frames later in the
        -- pass than whatever batch just warmed. The size check is for a
        -- frame restyled while pending: its placeholder is redrawn once at
        -- the new size.
        return
    end

    if not frame.count then
        frame.count = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal", 2)
        frame.count:SetDrawLayer("OVERLAY", 7)
        frame.count:SetShadowColor(0, 0, 0, 0)
        frame.count:SetShadowOffset(0, 0)
    end

    frame.count:ClearAllPoints()
    frame.count:SetPoint("TOP", frame, "BOTTOM", 0, -2)
    local fontPath = frame.count:GetFont()
    frame.count:SetFont(fontPath, fontSize, "OUTLINE")
    frame.hsCountFontSize = fontSize

    if stats then
        local BC = HA.BadgeCalculation
        frame.count:SetText(BC and BC.FormatCountText(stats.collected, stats.total, stats.locked) or "")
    else
        -- Placeholder: no color coding until the real stats land. This
        -- frame stays flagged hsStatsPending until the warmed-event
        -- listener below re-runs this call with a cache hit.
        frame.count:SetText("...")
    end
    -- Use white as base color; inline escapes handle segment coloring.
    frame.count:SetTextColor(1, 1, 1)
    frame.count:Show()
end

-- refreshes the collected/total counter on a drop pin frame, mirroring
-- RefreshVendorPinCount so the two pin families read identically. `record` is
-- the sourcePins entry (record.records is the pin's grouped {itemID, drop}
-- list — one entry for a legacy/enc pin, several for a multi-boss ent pin).
-- Used both at frame creation and by frame pooling so reused frames always
-- show current counts.
function PinFrameFactory:RefreshDropPinCount(frame, record)
    if not frame then return end

    local showCounts = HA.Addon and HA.Addon.db and HA.Addon.db.profile.vendorTracer.showPinCounts ~= false
    if not showCounts then
        if frame.count then
            frame.count:Hide()
        end
        return
    end

    local BC = HA.BadgeCalculation
    local stats = BC and record and record.records and BC:GetDropGroupStats(record.records)
    if not stats or (stats.total or 0) <= 0 then
        if frame.count then
            frame.count:Hide()
        end
        return
    end

    local baseSize = frame:GetWidth() or self:GetPinIconSize()
    local fontSize = GetVendorCountTextMetrics(baseSize)

    if not frame.count then
        frame.count = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal", 2)
        frame.count:SetDrawLayer("OVERLAY", 7)
        frame.count:SetShadowColor(0, 0, 0, 0)
        frame.count:SetShadowOffset(0, 0)
    end

    frame.count:ClearAllPoints()
    frame.count:SetPoint("TOP", frame, "BOTTOM", 0, -2)
    local fontPath = frame.count:GetFont()
    frame.count:SetFont(fontPath, fontSize, "OUTLINE")
    frame.count:SetText(BC.FormatCountText(stats.collected, stats.total, stats.locked))
    frame.count:SetTextColor(1, 1, 1)
    frame.count:Show()
end

-------------------------------------------------------------------------------
-- Badge Pin Frame (continent/world-level zone summary pins)
-------------------------------------------------------------------------------

-- single source of truth for the count-driven badge visuals (icon
-- tint, count text/color). Called both by CreateBadgePinFrame below (fresh
-- frame) and by HomesteadWorldMapProvider.lua's AcquireBadgeFrame after every
-- pool acquire (reused frame) — the world-map badge pool key deliberately
-- drops the raw vendor/uncollected/opposite-faction counts (they used to
-- mint a permanent pool bucket per distinct combination), so two badges
-- sharing a pool key can still have different counts and therefore a
-- different isOppositeFactionOnly verdict. A reused frame's PREVIOUS
-- tint/color must be explicitly reset here, not just re-applied when a
-- condition matches, or a frame last shown desaturated/red would stay that
-- way forever once recycled into a bucket that no longer produces that
-- state. Mirrors RefreshVendorPinCount's role for vendor pins.
function PinFrameFactory:RefreshBadgePinVisuals(frame, badgeData)
    if not frame or not badgeData then return end

    local isOppositeFactionOnly = badgeData.oppositeFactionCount and badgeData.oppositeFactionCount > 0
        and badgeData.oppositeFactionCount == badgeData.vendorCount

    local br, bg, bb = self:GetPinColor()
    local isCustomColor = self:IsCustomPinColor()

    if frame.icon then
        if isOppositeFactionOnly then
            frame.icon:SetDesaturated(true)
            frame.icon:SetVertexColor(0.6, 0.6, 0.6, 0.9)
        elseif isCustomColor then
            frame.icon:SetDesaturated(true)
            frame.icon:SetVertexColor(br, bg, bb, PinFrameFactory.DESAT_ALPHA)
        else
            frame.icon:SetDesaturated(false)
            frame.icon:SetVertexColor(1, 1, 1, 1)
        end
    end

    if frame.count then
        frame.count:SetText(tostring(badgeData.vendorCount or 0))
        if isOppositeFactionOnly then
            local factionColor = badgeData.dominantFaction == "Alliance" and {0.2, 0.4, 0.8} or {0.8, 0.2, 0.2}
            frame.count:SetTextColor(factionColor[1], factionColor[2], factionColor[3])
        elseif (badgeData.uncollectedCount or 0) == 0 then
            frame.count:SetTextColor(0.2, 1, 0.2)
        elseif badgeData.uncollectedCount < badgeData.vendorCount then
            frame.count:SetTextColor(1, 1, 1)
        else
            frame.count:SetTextColor(1, 0.2, 0.2)
        end
    end
end

-- The faction crest a badge carries: "Alliance" or "Horde" when every vendor
-- the badge counts is one the player's faction cannot use, nil otherwise. A
-- badge that mixes usable and opposite-faction vendors carries no crest.
function PinFrameFactory:GetBadgeCrestFaction(badgeData)
    local opposite = badgeData and badgeData.oppositeFactionCount or 0
    if opposite <= 0 or opposite < (badgeData.vendorCount or 0) then
        return nil
    end
    local faction = badgeData.dominantFaction
    if faction ~= "Alliance" and faction ~= "Horde" then
        faction = UnitFactionGroup("player") == "Alliance" and "Horde" or "Alliance"
    end
    return faction
end

function PinFrameFactory:CreateBadgePinFrame(badgeData)
    local frame = CreateFrame("Frame", nil, UIParent)
    frame.hsPinKind = "badge"
    frame:EnableMouse(true)

    -- Housing icon (size is style — ApplyWorldPinStyle; tint is count-driven
    -- — RefreshBadgePinVisuals)
    frame.icon = frame:CreateTexture(nil, "ARTWORK")
    frame.icon:SetPoint("CENTER")
    frame.icon:SetAtlas("housing-decor-vendor_32", false)

    -- Count text (font size is style — ApplyWorldPinStyle; text + color are
    -- count-driven — RefreshBadgePinVisuals). The faction emblem, shown only
    -- on a badge whose vendors are all opposite-faction, is also style.
    frame.count = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal", 2)
    frame.count:SetPoint("TOP", frame, "BOTTOM", 0, -2)
    frame.count:SetShadowColor(0, 0, 0, 0)
    frame.count:SetShadowOffset(0, 0)

    -- Store badge data
    frame.badgeData = badgeData

    self:ApplyWorldPinStyle(frame)
    self:RefreshBadgePinVisuals(frame, badgeData)

    -- Tooltip/click handlers
    frame:SetScript("OnEnter", function(self) -- luacheck: ignore 432
        if HA.VendorMapPins then
            HA.VendorMapPins:ShowZoneBadgeTooltip(self, self.badgeData)
        end
    end)
    frame:SetScript("OnLeave", function(self) -- luacheck: ignore 432
        if HA.VendorMapPins then
            HA.VendorMapPins:HidePinTooltip()
        end
    end)
    frame:SetScript("OnMouseUp", function(self, button) -- luacheck: ignore 432
        if button == "LeftButton" and self.badgeData and self.badgeData.mapID then
            WorldMapFrame:SetMapID(self.badgeData.mapID)
        end
    end)

    return frame
end

-------------------------------------------------------------------------------
-- Portal Badge Pin Frame (Order Hall entrance markers)
-------------------------------------------------------------------------------

-- Legion Order Hall class atlas icons (legionmission-landingbutton-<class>-up)
local PORTAL_CLASS_ATLAS = {
    PALADIN     = "legionmission-landingbutton-paladin-up",
    SHAMAN      = "legionmission-landingbutton-shaman-up",
    WARRIOR     = "legionmission-landingbutton-warrior-up",
    PRIEST      = "legionmission-landingbutton-priest-up",
    DEMONHUNTER = "legionmission-landingbutton-demonhunter-up",
    MONK        = "legionmission-landingbutton-monk-up",
    MAGE        = "legionmission-landingbutton-mage-up",
    ROGUE       = "legionmission-landingbutton-rogue-up",
    HUNTER      = "legionmission-landingbutton-hunter-up",
    WARLOCK     = "legionmission-landingbutton-warlock-up",
}

-- Which of the two ways a portal pin is built: "atlas" (the class has its own
-- art, which fills the pin) or "ring" (a tinted ring around the vendor icon).
-- The world map pools portal frames by this; the class itself is style.
function PinFrameFactory:GetPortalPinShape(portalData)
    local vendor = portalData and portalData.vendor
    if vendor and vendor.class and PORTAL_CLASS_ATLAS[vendor.class] then
        return "atlas"
    end
    return "ring"
end

-- Creates a portal badge pin for an Order Hall entrance.
-- portalData: { vendor = <vendor table> }
-- Pin is placed at vendor.portal.{mapID,x,y}; click navigates to vendor.mapID.
-- Sizes, the class art and the class tint are style, set by
-- ApplyWorldPinStyle below and again every time the frame is handed out.
function PinFrameFactory:CreatePortalBadgePinFrame(portalData)
    local frame = CreateFrame("Frame", nil, UIParent)
    frame.hsPinKind = "portal"
    frame:EnableMouse(true)

    -- Dark circular background
    local bg = frame:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetAtlas("auctionhouse-itemicon-border-white", false)
    bg:SetVertexColor(0.08, 0.04, 0.15, 1.0)

    if self:GetPortalPinShape(portalData) == "atlas" then
        -- Class icon fills the pin — the atlas includes its own border and emblem
        frame.icon = frame:CreateTexture(nil, "ARTWORK")
        frame.icon:SetPoint("CENTER")
    else
        -- Fallback: tinted ring + housing icon (Warlock and future classes)
        frame.ring = frame:CreateTexture(nil, "BORDER")
        frame.ring:SetAllPoints()
        frame.ring:SetAtlas("auctionhouse-itemicon-border-artifact", false)

        frame.icon = frame:CreateTexture(nil, "ARTWORK")
        frame.icon:SetPoint("CENTER")
        frame.icon:SetAtlas("housing-decor-vendor_32", false)
        frame.icon:SetDesaturated(true)
    end

    -- Pulsing outer glow ring (class-colored, extends beyond pin edges)
    local glowFrame = CreateFrame("Frame", nil, frame)
    glowFrame:SetPoint("CENTER")
    frame.glowTex = glowFrame:CreateTexture(nil, "BACKGROUND")
    frame.glowTex:SetAllPoints()
    frame.glowTex:SetAtlas("auctionhouse-itemicon-border-artifact", false)
    local ag = glowFrame:CreateAnimationGroup()
    ag:SetLooping("BOUNCE")
    local anim = ag:CreateAnimation("ALPHA")
    anim:SetFromAlpha(0.1)
    anim:SetToAlpha(0.7)
    anim:SetDuration(1.2)
    ag:Play()
    frame.glowFrame = glowFrame
    frame.glowAnim = ag

    frame.portalData = portalData
    self:ApplyWorldPinStyle(frame)

    frame:SetScript("OnMouseUp", function(self, button) -- luacheck: ignore 432
        if button == "LeftButton" then
            local v = self.portalData and self.portalData.vendor
            if v and v.mapID then
                WorldMapFrame:SetMapID(v.mapID)
            end
        end
    end)

    frame:SetScript("OnEnter", function(self) -- luacheck: ignore 432
        local v = self.portalData and self.portalData.vendor
        if HA.VendorMapPins and v then
            HA.VendorMapPins:ShowPortalTooltip(self, v)
        end
    end)

    frame:SetScript("OnLeave", function() -- luacheck: ignore 432
        if HA.VendorMapPins then
            HA.VendorMapPins:HidePinTooltip()
        end
    end)

    return frame
end

-------------------------------------------------------------------------------
-- World Map Pin Style
-------------------------------------------------------------------------------

local FACTION_EMBLEM_ATLAS = {
    Alliance = "QuestPortraitIcon-Alliance-small",
    Horde = "QuestPortraitIcon-Horde-small",
}

-- Shows the faction emblem for `faction` at the frame's top-left corner, or
-- hides it when there is none to show. The texture is made the first time a
-- frame needs it and kept, so a reused frame can gain or lose its emblem.
local function SetFactionEmblem(frame, faction, inset)
    local atlas = faction and FACTION_EMBLEM_ATLAS[faction]
    local emblem = frame.factionEmblem
    if not atlas then
        if emblem then
            emblem:Hide()
        end
        return
    end

    if not emblem then
        emblem = frame:CreateTexture(nil, "ARTWORK", nil, 2)
        emblem:SetSize(12, 12)
        frame.factionEmblem = emblem
    end
    emblem:ClearAllPoints()
    emblem:SetPoint("TOPLEFT", frame, "TOPLEFT", -inset, inset)
    emblem:SetAtlas(atlas, false)
    emblem:Show()
end

local function ApplyVendorPinStyle(self, frame, baseSize, iconSize)
    local vendor = frame.vendor
    local isOppositeFaction = frame.isOppositeFaction

    frame:SetSize(baseSize, baseSize)
    frame.icon:SetSize(iconSize, iconSize)

    if isOppositeFaction then
        frame.icon:SetDesaturated(true)
        frame.icon:SetVertexColor(0.6, 0.6, 0.6, 0.9)
    elseif self:IsCustomPinColor() then
        local br, bg, bb = self:GetPinColor()
        frame.icon:SetDesaturated(true)
        frame.icon:SetVertexColor(br, bg, bb, PinFrameFactory.DESAT_ALPHA)
    elseif vendor and vendor.vendorType == "professionShop" then
        frame.icon:SetDesaturated(true)
        frame.icon:SetVertexColor(1.0, 0.82, 0.0, 1.0)
    else
        frame.icon:SetDesaturated(false)
        frame.icon:SetVertexColor(1, 1, 1, 1)
    end

    -- Faction emblem for opposite faction vendors
    local effectiveFaction
    if isOppositeFaction then
        effectiveFaction = HA.VendorFilter and HA.VendorFilter.GetEffectiveFaction
            and HA.VendorFilter.GetEffectiveFaction(vendor)
            or (vendor and vendor.faction)
    end
    SetFactionEmblem(frame, effectiveFaction, 3)
end

local function ApplyBadgePinStyle(self, frame, baseSize, iconSize)
    frame:SetSize(baseSize, baseSize)
    frame.icon:SetSize(iconSize, iconSize)

    local fontSize = GetBadgeCountTextMetrics(baseSize)
    local fontPath = frame.count:GetFont()
    frame.count:SetFont(fontPath, fontSize, "OUTLINE")

    SetFactionEmblem(frame, self:GetBadgeCrestFaction(frame.badgeData), 2)
end

local function ApplyPortalPinStyle(frame, adjustedSize, iconSize)
    local vendor = frame.portalData and frame.portalData.vendor
    local classColor = vendor and vendor.class and _G.C_ClassColor
        and _G.C_ClassColor.GetClassColor(vendor.class)
    local cr = classColor and classColor.r or 0.7
    local cg = classColor and classColor.g or 0.3
    local cb = classColor and classColor.b or 1.0

    frame:SetSize(adjustedSize, adjustedSize)

    if frame.ring then
        frame.ring:SetVertexColor(cr, cg, cb)
        frame.icon:SetSize(iconSize * 0.65, iconSize * 0.65)
        frame.icon:SetVertexColor(cr, cg, cb, 1.0)
    else
        frame.icon:SetSize(iconSize, iconSize)
        local classAtlas = vendor and vendor.class and PORTAL_CLASS_ATLAS[vendor.class]
        if classAtlas then
            frame.icon:SetAtlas(classAtlas, false)
        end
    end

    frame.glowFrame:SetSize(adjustedSize * 2.2, adjustedSize * 2.2)
    frame.glowTex:SetVertexColor(cr, cg, cb)
end

-- Mutate-in-place restyle for a world-map pin frame (vendor, badge, drop or
-- portal; also the vendor frames the HybridMinimap provider draws): size,
-- icon tint, faction emblem, class art and tint. Reads what the frame shows
-- from the frame itself (frame.vendor / isOppositeFaction / badgeData /
-- portalData), so the caller sets those first. Called when a frame is built,
-- every time one is handed out of a pool, and on the pins on screen when a
-- style setting or the UI scale changes, so no frame carries stale style.
-- Count text is separate: Refresh*PinCount / RefreshBadgePinVisuals.
function PinFrameFactory:ApplyWorldPinStyle(frame)
    local baseSize = self:GetPinIconSize()
    local adjustedSize, _, iconSize = GetWorldPinVisualSizes(baseSize)

    local kind = frame.hsPinKind
    if kind == "vendor" then
        ApplyVendorPinStyle(self, frame, baseSize, iconSize)
    elseif kind == "badge" then
        ApplyBadgePinStyle(self, frame, baseSize, iconSize)
    elseif kind == "portal" then
        ApplyPortalPinStyle(frame, adjustedSize, iconSize)
    elseif kind == "drop" then
        frame:SetSize(baseSize, baseSize)
        frame.icon:SetSize(iconSize, iconSize)
    end
end

-------------------------------------------------------------------------------
-- Minimap Pin Frame
-------------------------------------------------------------------------------

function PinFrameFactory:CreateMinimapPinFrame(vendor, isOppositeFaction, elevation)
    local frame = CreateFrame("Frame", nil, UIParent)

    frame:EnableMouse(true)
    frame:SetFrameStrata("BACKGROUND")
    frame:SetFrameLevel(1)

    -- Housing icon
    frame.icon = frame:CreateTexture(nil, "ARTWORK")
    frame.icon:SetPoint("CENTER")
    frame.icon:SetAtlas("housing-decor-vendor_32", false)

    -- Elevation arrow shell for cross-floor vendors. Size, anchor/texcoord
    -- (direction), and tint are all style, applied by ApplyMinimapPinStyle
    -- whenever the frame is handed out for use.
    if elevation then
        frame.elevation = elevation
        local arrow = frame:CreateTexture(nil, "OVERLAY")
        arrow:SetAtlas("Rotating-MinimapGuideArrow")
        arrow:SetDesaturated(true)
        frame.elevationArrow = arrow
    end

    -- Store vendor data
    frame.vendor = vendor
    frame.isOppositeFaction = isOppositeFaction

    -- Simple tooltip on hover
    frame:SetScript("OnEnter", function(self) -- luacheck: ignore 432
        if HA.VendorMapPins then
            HA.VendorMapPins:ShowMinimapTooltip(
                self,
                self.vendor,
                self.isOppositeFaction,
                self.elevation
            )
        end
    end)
    frame:SetScript("OnLeave", function(self) -- luacheck: ignore 432
        if HA.VendorMapPins then
            HA.VendorMapPins:HidePinTooltip()
        end
    end)

    return frame
end

-- Mutate-in-place restyle: size, icon tint, and (if the frame has an
-- elevation arrow shell) arrow size/anchor/texcoord/tint. Called every time
-- a minimap pin frame is handed out for use — fresh construct or pool hit —
-- so a reused frame never carries stale style from before a settings change.
function PinFrameFactory:ApplyMinimapPinStyle(frame, isOppositeFaction, elevationDirection)
    local mmSize = self:GetMinimapIconSize()
    frame:SetSize(mmSize, mmSize)
    frame.icon:SetSize(mmSize, mmSize)

    local br, bg, bb = self:GetPinColor()
    local isCustomColor = self:IsCustomPinColor()

    if isOppositeFaction then
        frame.icon:SetDesaturated(true)
        frame.icon:SetVertexColor(0.6, 0.6, 0.6, 0.9)
    elseif isCustomColor then
        frame.icon:SetDesaturated(true)
        frame.icon:SetVertexColor(br, bg, bb, PinFrameFactory.DESAT_ALPHA)
    else
        frame.icon:SetDesaturated(false)
        frame.icon:SetVertexColor(1, 1, 1, 1)
    end

    local arrow = frame.elevationArrow
    if arrow then
        local arrowDim = math.max(math.floor(mmSize * 1.75), 20)
        arrow:SetSize(arrowDim, arrowDim)
        if isCustomColor then
            arrow:SetVertexColor(br, bg, bb, 1.0)
        else
            arrow:SetVertexColor(1, 0.82, 0, 1.0)
        end
        if elevationDirection == "above" then
            arrow:SetTexCoord(0, 1, 0, 1)
            arrow:SetPoint("CENTER", frame, "TOP", 0, 3)
        else
            arrow:SetTexCoord(0, 1, 1, 0)
            arrow:SetPoint("CENTER", frame, "BOTTOM", 0, -3)
        end
    end
end

-------------------------------------------------------------------------------
-- Deferred Count Fill
--
-- BadgeCalculation's prewarm fires HS_VENDOR_STATS_WARMED once per
-- completed vendor-stats batch (not once per whole pass) -- this listener
-- re-runs RefreshVendorPinCount on every currently-rendered vendor pin still
-- flagged hsStatsPending, so a cold pin's "..." placeholder flips to its
-- real count as soon as that vendor's batch lands, not only when the entire
-- pass finishes. GetActiveVendorFrames() always mirrors whatever vendor pins
-- are currently rendered (wiped in RemoveAllData, repopulated in
-- RenderEntries) -- no per-pin subscription needed, and nothing to
-- unregister later (HA.Events:UnregisterCallbacks has no per-callback form).
-------------------------------------------------------------------------------

-- The HybridMinimap provider renders the same vendor pin frames.
local function RefreshPendingVendorCounts(Provider, sourceFilterOverride)
    if not Provider or not Provider.GetActiveVendorFrames then
        return
    end

    for _, frame in ipairs(Provider:GetActiveVendorFrames()) do
        if frame.hsStatsPending then
            PinFrameFactory:RefreshVendorPinCount(frame, frame.vendor, "fill_double_miss", sourceFilterOverride)
        end
    end
end

if HA.Events then
    HA.Events:RegisterCallback("HS_VENDOR_STATS_WARMED", function()
        RefreshPendingVendorCounts(HA.HomesteadWorldMapProvider)
        RefreshPendingVendorCounts(HA.HybridMinimapProvider, "all")
    end)
end
