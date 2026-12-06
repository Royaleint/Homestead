--[[
    Homestead - OutputWindow
    Reusable popup window for displaying command output
]]

local _, HA = ...

local OutputWindow = {}
HA.OutputWindow = OutputWindow

local L = HA.L or {}

-- Frame reference
local outputFrame = nil
local scrollFrame = nil
local editBox = nil
local titleText = nil

local VALID_POINTS = {
    CENTER = true, TOP = true, BOTTOM = true, LEFT = true, RIGHT = true,
    TOPLEFT = true, TOPRIGHT = true, BOTTOMLEFT = true, BOTTOMRIGHT = true,
}

local function GetProfile()
    return HA.Addon and HA.Addon.db and HA.Addon.db.profile
end

local function SaveGeometry(frame)
    local profile = GetProfile()
    if not profile then return end

    local point, _, relativePoint, x, y = frame:GetPoint()
    profile.outputWindow = {
        point = point, relativePoint = relativePoint, x = x, y = y,
        width = frame:GetWidth(), height = frame:GetHeight(),
    }
end

local function ClampDimension(value, default, minimum, maximum)
    value = tonumber(value)
    if not value or value ~= value then value = default end
    return math.max(minimum, math.min(maximum, value))
end

local function IsFiniteNumber(value)
    return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function RestoreGeometry(frame)
    local profile = GetProfile()
    local geometry = profile and profile.outputWindow
    if type(geometry) ~= "table" then geometry = {} end

    frame:SetSize(ClampDimension(geometry.width, 600, 400, 800), ClampDimension(geometry.height, 400, 300, 600))
    frame:ClearAllPoints()
    if type(geometry.point) == "string" and VALID_POINTS[geometry.point]
        and type(geometry.relativePoint) == "string" and VALID_POINTS[geometry.relativePoint]
        and IsFiniteNumber(geometry.x) and IsFiniteNumber(geometry.y) then
        local restored = pcall(frame.SetPoint, frame, geometry.point, UIParent, geometry.relativePoint, geometry.x, geometry.y)
        if restored then return end
        frame:ClearAllPoints()
    end
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
end

-------------------------------------------------------------------------------
-- Frame Creation
-------------------------------------------------------------------------------

local function CreateOutputWindow()
    if outputFrame then return outputFrame end

    -- Main frame
    local frame = CreateFrame("Frame", "HomesteadOutputWindow", UIParent, "DefaultPanelTemplate")
    frame:SetSize(600, 400)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetFrameLevel(200)
    frame:SetMovable(true)
    frame:SetResizable(true)
    frame:SetResizeBounds(400, 300, 800, 600)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:Hide()

    -- Native panel title and title-container drag target.
    titleText = frame.TitleContainer.TitleText
    titleText:SetText(L["Output"] or "Output")
    frame.TitleContainer:EnableMouse(true)
    frame.TitleContainer:RegisterForDrag("LeftButton")
    frame.TitleContainer:SetScript("OnDragStart", function() frame:StartMoving() end)
    frame.TitleContainer:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
        SaveGeometry(frame)
    end)

    -- Close button
    local closeBtn = CreateFrame("Button", nil, frame, "UIPanelCloseButtonDefaultAnchors")
    closeBtn:SetScript("OnClick", function()
        frame:Hide()
    end)

    -- Scroll frame container
    local scrollContainer = CreateFrame("Frame", nil, frame, "InsetFrameTemplate")
    scrollContainer:SetPoint("TOPLEFT", 16, -50)
    scrollContainer:SetPoint("BOTTOMRIGHT", -16, 50)
    scrollFrame = CreateFrame("ScrollFrame", nil, scrollContainer, "ScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", scrollContainer, "TOPLEFT", 6, -6)
    scrollFrame:SetPoint("BOTTOMRIGHT", scrollContainer, "BOTTOMRIGHT", -28, 6)

    -- A multi-line edit box grows to its wrapped text; only its width is set,
    -- and it follows the scroll frame as the window resizes.
    editBox = CreateFrame("EditBox", nil, scrollFrame)
    editBox:SetMultiLine(true)
    editBox:SetFontObject(ChatFontNormal)
    editBox:SetAutoFocus(false)
    editBox:EnableMouse(true)
    editBox:SetWidth(scrollFrame:GetWidth())
    editBox:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
        frame:Hide()
    end)
    scrollFrame:SetScrollChild(editBox)
    scrollFrame:SetScript("OnSizeChanged", function(_, width)
        editBox:SetWidth(width)
    end)

    -- Button container
    local buttonContainer = CreateFrame("Frame", nil, frame)
    buttonContainer:SetHeight(40)
    buttonContainer:SetPoint("BOTTOMLEFT", 16, 8)
    buttonContainer:SetPoint("BOTTOMRIGHT", -16, 8)

    -- Select All button
    local copyBtn = CreateFrame("Button", nil, buttonContainer, "UIPanelButtonTemplate")
    copyBtn:SetSize(100, 25)
    copyBtn:SetPoint("LEFT", 8, 0)
    copyBtn:SetText(L["Select All"] or "Select All")
    copyBtn:SetScript("OnClick", function()
        editBox:SetFocus()
        editBox:HighlightText()
        HA.Addon:Print(L["All text selected. Press Ctrl+C to copy to clipboard."] or "All text selected. Press Ctrl+C to copy to clipboard.")
    end)

    local closeBottomBtn = CreateFrame("Button", nil, buttonContainer, "UIPanelButtonTemplate")
    closeBottomBtn:SetSize(100, 25)
    closeBottomBtn:SetPoint("RIGHT", -8, 0)
    closeBottomBtn:SetText(L["Close"] or "Close")
    closeBottomBtn:SetScript("OnClick", function()
        frame:Hide()
    end)

    -- Resize grip
    local resizeGrip = CreateFrame("Button", nil, frame)
    resizeGrip:SetSize(16, 16)
    resizeGrip:SetPoint("BOTTOMRIGHT", -6, 6)
    resizeGrip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    resizeGrip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    resizeGrip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    resizeGrip:EnableMouse(true)
    resizeGrip:SetScript("OnMouseDown", function(self, button)
        if button == "LeftButton" then
            frame:StartSizing("BOTTOMRIGHT")
        end
    end)
    resizeGrip:SetScript("OnMouseUp", function(self, button)
        frame:StopMovingOrSizing()
        SaveGeometry(frame)
    end)

    -- ESC key handling
    frame:SetScript("OnHide", function()
        SaveGeometry(frame)
        editBox:SetText("")
        editBox:ClearFocus()
    end)

    -- Close on Escape without touching UISpecialFrames.
    if HA.EnableSafeEscapeClose then
        HA.EnableSafeEscapeClose(frame, function() OutputWindow:Hide() end)
    end

    outputFrame = frame
    return frame
end

-------------------------------------------------------------------------------
-- Public API
-------------------------------------------------------------------------------

function OutputWindow:Show(title, text)
    if not outputFrame then
        CreateOutputWindow()
    end

    -- Set title
    titleText:SetText(title or "Output")

    editBox:SetText(text or "")
    editBox:SetCursorPosition(0)
    editBox:ClearFocus()
    scrollFrame:SetVerticalScroll(0)

    RestoreGeometry(outputFrame)

    -- Show frame
    outputFrame:Show()
end

function OutputWindow:Hide()
    if outputFrame then
        outputFrame:Hide()
    end
end

function OutputWindow:IsShown()
    return outputFrame and outputFrame:IsShown()
end

-------------------------------------------------------------------------------
-- Module Registration
-------------------------------------------------------------------------------

function OutputWindow:Initialize()
    -- Pre-create frame to avoid lag on first show
    CreateOutputWindow()

    HA.Addon:Debug("OutputWindow initialized")
end

-- Register module
HA.Addon:RegisterModule("OutputWindow", OutputWindow)
