--[[
    Homestead - WelcomeFrame
    First-time user onboarding and welcome screen
]]

local _, HA = ...
local L = HA.L

local WelcomeFrame = {}
HA.WelcomeFrame = WelcomeFrame

local welcomeFrame = nil

-- Layout constants
local FRAME_WIDTH = 700
local FRAME_HEIGHT = 752
local PADDING = 25
local CONTENT_WIDTH = FRAME_WIDTH - (PADDING * 2) - 24  -- account for border insets
local SECTION_GAP = 14
local LINE_GAP = 4
local FEATURE_ICON_SIZE = 28
local FEATURE_GAP = 14

-- SavedVariable key (bumped when existing users should see the updated welcome)
local WELCOME_SEEN_VERSION_MAX = HA.Constants.WELCOME_SEEN_VERSION_MAX or 4
local SV_KEY = "hasSeenWelcomeV" .. WELCOME_SEEN_VERSION_MAX

-------------------------------------------------------------------------------
-- Helpers: all anchored relative to a previous element
-------------------------------------------------------------------------------

local function AddHeader(parent, anchor, text, gap)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    fs:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -(gap or SECTION_GAP))
    fs:SetWidth(CONTENT_WIDTH)
    fs:SetJustifyH("LEFT")
    fs:SetText("|cFFFFD100" .. text .. "|r")
    return fs
end

local function AddParagraph(parent, anchor, text, gap)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    local font, size, flags = fs:GetFont()
    fs:SetFont(font, size + 2, flags)
    fs:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -(gap or LINE_GAP))
    fs:SetWidth(CONTENT_WIDTH)
    fs:SetJustifyH("LEFT")
    fs:SetSpacing(3)
    fs:SetText(text)
    return fs
end

-- iconDef is a texture path string, or a table { atlas = "..." } for an
-- atlas-backed icon.
local function ApplyRowIcon(icon, iconDef)
    if type(iconDef) == "table" and iconDef.atlas then
        icon:SetAtlas(iconDef.atlas, false)
    else
        icon:SetTexture(iconDef)
    end
end

local function AddFeatureRow(parent, anchor, iconDef, heading, body, gap)
    local row = CreateFrame("Frame", nil, parent)
    row:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -(gap or FEATURE_GAP))
    row:SetPoint("RIGHT", parent, "RIGHT", 0, 0)

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(FEATURE_ICON_SIZE, FEATURE_ICON_SIZE)
    icon:SetPoint("TOPLEFT", 0, 0)
    ApplyRowIcon(icon, iconDef)

    local textLeft = FEATURE_ICON_SIZE + 10
    local textWidth = CONTENT_WIDTH - textLeft

    local headingFS = row:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    headingFS:SetPoint("TOPLEFT", textLeft, 0)
    headingFS:SetWidth(textWidth)
    headingFS:SetJustifyH("LEFT")
    headingFS:SetText("|cFFFFD100" .. heading .. "|r")

    local bodyFS = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    local font, size, flags = bodyFS:GetFont()
    bodyFS:SetFont(font, size + 1, flags)
    bodyFS:SetPoint("TOPLEFT", headingFS, "BOTTOMLEFT", 0, -3)
    bodyFS:SetWidth(textWidth)
    bodyFS:SetJustifyH("LEFT")
    bodyFS:SetSpacing(2)
    bodyFS:SetText(body)

    local headingHeight = headingFS:GetStringHeight()
    local bodyHeight = bodyFS:GetStringHeight()
    local totalHeight = math.max(FEATURE_ICON_SIZE, headingHeight + 3 + bodyHeight)
    row:SetHeight(totalHeight)

    return row
end

local function AddCommand(parent, anchor, command, description, gap)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    local font, size, flags = fs:GetFont()
    fs:SetFont(font, size + 2, flags)
    fs:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -(gap or LINE_GAP))
    fs:SetWidth(CONTENT_WIDTH - 10)
    fs:SetJustifyH("LEFT")
    fs:SetText("|cFF00FF00" .. command .. "|r  -  " .. description)
    return fs
end

local function AddSmallText(parent, anchor, text, gap, extraSize)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    local font, size, flags = fs:GetFont()
    fs:SetFont(font, size + 2 + (extraSize or 0), flags)
    fs:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -(gap or LINE_GAP))
    fs:SetWidth(CONTENT_WIDTH)
    fs:SetJustifyH("LEFT")
    fs:SetText(text)
    return fs
end

local function AddURLBox(parent, anchor, url, gap)
    local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    box:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -(gap or LINE_GAP))
    box:SetSize(CONTENT_WIDTH - 10, 20)
    box:SetAutoFocus(false)
    box:SetText(url)
    box:SetCursorPosition(0)
    box:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    box:SetScript("OnEditFocusLost", function(self) self:HighlightText(0, 0) end)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    return box
end

-------------------------------------------------------------------------------
-- Frame Creation
-------------------------------------------------------------------------------

local function CreateWelcomeFrame()
    if welcomeFrame then return welcomeFrame end

    local frame = CreateFrame("Frame", "HomesteadWelcomeFrame", UIParent, "BackdropTemplate")
    frame:SetSize(FRAME_WIDTH, FRAME_HEIGHT)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetFrameLevel(200)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetClampedToScreen(true)

    frame:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 32, edgeSize = 32,
        insets = { left = 11, right = 12, top = 12, bottom = 11 }
    })
    frame:SetBackdropColor(0.1, 0.1, 0.1, 0.98)

    -- Close button
    local closeBtn = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", -8, -8)
    closeBtn:SetScript("OnClick", function() WelcomeFrame:Hide() end)

    -- =========================================================================
    -- Title block: centered icon + title, tagline below
    -- =========================================================================

    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge2")
    title:SetPoint("TOP", frame, "TOP", 15, -24)
    title:SetText("|cFF00FF00Homestead|r")

    local icon = frame:CreateTexture(nil, "OVERLAY")
    icon:SetSize(48, 48)
    icon:SetPoint("RIGHT", title, "LEFT", -10, -2)
    icon:SetTexture(HA.Constants.TEXTURE_ROOT .. "HomesteadMinimap")
    if not icon:GetTexture() then
        icon:SetTexture("Interface\\ICONS\\INV_Misc_Furniture_Chair_03")
    end

    local tagline = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    tagline:SetPoint("TOP", title, "BOTTOM", -15, -12)
    tagline:SetWidth(CONTENT_WIDTH)
    tagline:SetJustifyH("CENTER")
    tagline:SetText("|cFFFFD100" .. L["Find every decor vendor on your map and see what you've collected before you buy."] .. "|r")

    -- =========================================================================
    -- Content area
    -- =========================================================================

    local content = CreateFrame("Frame", nil, frame)
    content:SetPoint("TOPLEFT", tagline, "BOTTOMLEFT", PADDING - ((FRAME_WIDTH - CONTENT_WIDTH) / 2), -10)
    content:SetPoint("BOTTOMRIGHT", -PADDING, 66)

    -- Invisible top anchor
    local topAnchor = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    topAnchor:SetPoint("TOPLEFT", 0, 0)
    topAnchor:SetText("")
    topAnchor:SetHeight(1)

    -- =====================================================================
    -- SECTION 1: What Homestead Does
    -- =====================================================================

    local sec1Header = AddHeader(content, topAnchor, L["What Homestead Does"], 2)

    local bullet1 = AddFeatureRow(content, sec1Header,
        { atlas = "housing-decor-vendor_32" },
        L["Map Pins"],
        L["Every decor vendor pinned on your world map and minimap, with badges showing how much decor you still need per zone."],
        8)

    local bullet2 = AddFeatureRow(content, bullet1,
        HA.Constants.Icons.MINIMAP,
        L["Homestead Panel"],
        L["Click the Homestead button on the world map to open the Homestead Panel listing that zone's vendors, then click any vendor to browse their wares and see what you still need. Open it in its own window with |cFF00FF00/hs panel|r."],
        FEATURE_GAP)

    -- Bullet 3: Tooltips Expanded. Custom layout to accommodate right-floated mock tooltip.
    local TOOLTIP_W = 185
    local TOOLTIP_GAP = 10  -- gap between text column and tooltip mock
    local b3TextLeft = FEATURE_ICON_SIZE + 10
    local b3TextWidth = CONTENT_WIDTH - b3TextLeft - TOOLTIP_W - TOOLTIP_GAP

    local bullet3 = CreateFrame("Frame", nil, content)
    bullet3:SetPoint("TOPLEFT", bullet2, "BOTTOMLEFT", 0, -FEATURE_GAP)
    bullet3:SetPoint("RIGHT", content, "RIGHT", 0, 0)

    local b3Icon = bullet3:CreateTexture(nil, "ARTWORK")
    b3Icon:SetSize(FEATURE_ICON_SIZE, FEATURE_ICON_SIZE)
    b3Icon:SetPoint("TOPLEFT", 0, 0)
    b3Icon:SetTexture("Interface\\FriendsFrame\\InformationIcon")

    local b3Heading = bullet3:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    b3Heading:SetPoint("TOPLEFT", b3TextLeft, 0)
    b3Heading:SetWidth(b3TextWidth)
    b3Heading:SetJustifyH("LEFT")
    b3Heading:SetText("|cFFFFD100" .. L["Tooltips Expanded"] .. "|r")

    local b3Body = bullet3:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    local b3Font, b3Size, b3Flags = b3Body:GetFont()
    b3Body:SetFont(b3Font, b3Size + 1, b3Flags)
    b3Body:SetPoint("TOPLEFT", b3Heading, "BOTTOMLEFT", 0, -3)
    b3Body:SetWidth(b3TextWidth)
    b3Body:SetJustifyH("LEFT")
    b3Body:SetSpacing(2)
    b3Body:SetText(L["All decor in the Housing Catalog gets tooltips showing where it comes from (vendor, quest, achievement, profession, or drop), what its price is, and what you need to unlock it, so you never have to leave the game to look something up."])

    local b3HeadingH = b3Heading:GetStringHeight()
    local b3BodyH = b3Body:GetStringHeight()
    local b3TextTotalH = b3HeadingH + 3 + b3BodyH
    local b3RowHeight = math.max(FEATURE_ICON_SIZE, b3TextTotalH, 110)
    bullet3:SetHeight(b3RowHeight)

    -- Tooltip screenshot: right-floated, displayed as a static texture
    local tipTex = bullet3:CreateTexture(nil, "OVERLAY")
    tipTex:SetSize(TOOLTIP_W, 110)
    tipTex:SetPoint("RIGHT", bullet3, "RIGHT", 0, 0)
    tipTex:SetPoint("TOP", bullet3, "TOP", 0, 0)
    tipTex:SetTexture(HA.Constants.TEXTURE_ROOT .. "WelcomeIcon")
    tipTex:SetTexCoord(0, 1, 0, 1)

    -- =====================================================================
    -- SECTION 2: Key Commands
    -- =====================================================================

    local sec2Header = AddHeader(content, bullet3, L["Key Commands"], SECTION_GAP)

    local browserOn = HA.Constants.IsDecorBrowserAvailable()
    local cmd1 = AddCommand(content, sec2Header, "/hs",
        browserOn and L["Open the Homestead Hub, or bind a key under Keybindings > Homestead"] or L["Open options"], 6)
    local cmd2 = AddCommand(content, cmd1, "/hs help", L["Show all commands"])
    local cmd3 = browserOn
        and AddCommand(content, cmd2, L["Minimap button"],
            L["Left-click opens the Homestead Hub, right-click opens options"])
        or AddCommand(content, cmd2, L["Right-click minimap button"], L["Open the Homestead Panel in its own window"])

    -- =====================================================================
    -- SECTION 3: Report a Problem
    -- =====================================================================

    local sec3Header = content:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    sec3Header:SetPoint("TOP", cmd3, "BOTTOM", 0, -(SECTION_GAP + 10))
    sec3Header:SetWidth(CONTENT_WIDTH)
    sec3Header:SetJustifyH("CENTER")
    sec3Header:SetText("|cFFFFD100" .. L["Report a Problem"] .. "|r")

    local sec3Body = AddParagraph(content, sec3Header,
        L["Report bugs or wrong vendor info on GitHub using the link below."],
        14)

    local issueLabel = AddSmallText(content, sec3Body,
        "|cFFFF4444" .. L["Report issues (GitHub):"] .. "|r", 14)
    local ghBox = AddURLBox(content, issueLabel,
        "https://github.com/Royaleint/Homestead/issues", 2)

    local cfLabel = AddSmallText(content, ghBox, "|cFFFF4444" .. L["CurseForge:"] .. "|r", 6)
    AddURLBox(content, cfLabel, "https://www.curseforge.com/wow/addons/homestead-wow", 2)

    -- =========================================================================
    -- Bottom bar: checkbox + button (fixed to frame bottom)
    -- =========================================================================

    local checkBtn = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
    checkBtn:SetPoint("BOTTOMLEFT", 18, 28)
    checkBtn:SetSize(24, 24)
    frame.dontShowCheck = checkBtn

    local checkLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    checkLabel:SetPoint("LEFT", checkBtn, "RIGHT", 2, 0)
    checkLabel:SetText(L["Don't show this again"])
    checkLabel:SetTextColor(0.7, 0.7, 0.7)

    local startBtn = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    startBtn:SetSize(120, 24)
    startBtn:SetPoint("BOTTOMRIGHT", -18, 28)
    startBtn:SetText(L["Let's Decorate!"])
    startBtn:SetScript("OnClick", function() WelcomeFrame:Hide() end)

    frame:Hide()
    if HA.EnableSafeEscapeClose then
        HA.EnableSafeEscapeClose(frame, function() WelcomeFrame:Hide() end)
    end

    welcomeFrame = frame
    return frame
end

-------------------------------------------------------------------------------
-- Public API
-------------------------------------------------------------------------------

function WelcomeFrame:Show()
    local frame = CreateWelcomeFrame()
    frame:Show()
    if HA.Analytics then
        HA.Analytics:Switch("WelcomeScreenSeen")
    end
end

function WelcomeFrame:Hide()
    if welcomeFrame then
        welcomeFrame:Hide()
        if HA.Addon and HA.Addon.db then
            -- Read the checkbox at close time (mirrors WhatsNewFrame's
            -- OnHide) instead of unconditionally marking it seen. Every close
            -- path (X button, Escape, "Let's Decorate!") funnels through this
            -- one Hide(), so this is the single authoritative point. An
            -- unchecked close must leave SV_KEY unset so CheckFirstRun shows
            -- the welcome again next login.
            if welcomeFrame.dontShowCheck and welcomeFrame.dontShowCheck:GetChecked() then
                HA.Addon.db.global[SV_KEY] = true
            end
            -- As of 2026-07-19, closing the
            -- Welcome screen no longer stamps lastSeenVersion. The old stamp
            -- silently consumed What's New for the version. With the
            -- stacking gate, that meant acknowledging Welcome ate the What's
            -- New popup entirely. Now What's New auto-shows on the next login
            -- after the Welcome is out of the way, exactly what the gate was
            -- designed to sequence. (WhatsNewFrame stamps lastSeenVersion
            -- itself when IT is shown; the field keeps a single owner.)
        end
        if HA.Analytics then
            HA.Analytics:IncrementCounter("WelcomeScreenClosed")
        end
    end
end

function WelcomeFrame:Toggle()
    if welcomeFrame and welcomeFrame:IsShown() then
        self:Hide()
    else
        self:Show()
    end
end

-- lets WhatsNewFrame's onboarding stacking gate ask "is Welcome
-- already up" without reaching into this module's private welcomeFrame local.
function WelcomeFrame:IsShown()
    return welcomeFrame ~= nil and welcomeFrame:IsShown()
end

local combatShowPending = false

function WelcomeFrame:CheckFirstRun()
    if HA.Addon and HA.Addon.db and not HA.Addon.db.global[SV_KEY] then
        C_Timer.After(1.5, function()
            if not (HA.Addon and HA.Addon.db and not HA.Addon.db.global[SV_KEY]) then
                return
            end
            if InCombatLockdown() then
                if combatShowPending then return end
                combatShowPending = true
                local waitFrame = CreateFrame("Frame")
                waitFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
                waitFrame:SetScript("OnEvent", function(f)
                    f:UnregisterAllEvents()
                    f:SetScript("OnEvent", nil)
                    combatShowPending = false
                    if HA.Addon and HA.Addon.db and not HA.Addon.db.global[SV_KEY] then
                        WelcomeFrame:Show()
                    end
                end)
                return
            end
            self:Show()
        end)
    end
end

-------------------------------------------------------------------------------
-- Initialize
-------------------------------------------------------------------------------

function WelcomeFrame:Initialize()
    if HA.Addon then
        C_Timer.After(2, function()
            self:CheckFirstRun()
        end)
    end
end

if HA.Addon then
    HA.Addon:RegisterModule("WelcomeFrame", WelcomeFrame)
end
