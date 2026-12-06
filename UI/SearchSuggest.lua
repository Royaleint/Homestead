--[[
    Homestead - SearchSuggest
    A list of the best matches next to a search box while the player types: a click or Enter picks a row, and
    "Show all" asks for the full results. Shared by the Decor Browser and the map side panel.

    The box keeps keyboard focus and the arrow keys move the highlight. Pressing on a row takes focus from the
    box, so focus lost with the cursor over the list leaves it up until a row is clicked, the cursor leaves the
    list, or the button is released off it.
]]

local _, HA = ...
local L = HA.L

local SearchSuggest = {}
HA.SearchSuggest = SearchSuggest

-- Every list's methods, so one wrap of a method covers every list.
local List = {}
SearchSuggest.List = List

local MAX_RESULTS = 5
local MAX_ROWS = MAX_RESULTS + 1  -- the results plus "Show all"
local MIN_WIDTH = 300
local PAD = 4       -- list edge to rows
local ROW_PAD = 4   -- row edge to its text, above and below
local INSET = 6     -- row edge to the icon and to the kind word
local GAP = 6       -- icon to name
local KIND_GAP = 8  -- name to kind word
local FONT = "UserScaledFontGameHighlight"
local DATA_EVENTS = { "GET_ITEM_INFO_RECEIVED", "COLOR_OVERRIDE_UPDATED", "COLOR_OVERRIDES_RESET" }
local SOURCE_WORD = {
    quest = "Quest", achievement = "Achievement", profession = "Profession",
    event = "Event", shop = "Shop", talebound = "Talebound", drop = "Drop",
}

local function Key(r)
    if r.vendor then return "v" .. r.vendor.npcID end
    return "i" .. r.itemID
end

local function KindWord(r)
    if r.vendor then return L["Vendor"] end
    if r.section == "vendorItem" then return L["Decor (search)"] end
    local word = SOURCE_WORD[r.sourceType]
    return word and L[word] or ""
end

-- Read on every draw and never kept, so item data arriving or a colour override shows on the next paint.
local function NameColor(r)
    if r.vendor then return 1, 1, 1 end
    local q = C_Item.GetItemQualityByID(r.itemID)
    local c = q and C_ColorOverrides.GetColorForQuality(q)
    if c then return c.r, c.g, c.b end
    return 1, 1, 1
end

local function NewRow(list)
    local row = CreateFrame("Button", nil, list.frame)
    row:RegisterForClicks("LeftButtonUp")
    row.sel = row:CreateTexture(nil, "BACKGROUND")
    row.sel:SetAllPoints()
    row.sel:SetAtlas("search-highlight")
    row.sel:Hide()
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetPoint("LEFT", INSET, 0)
    row.kind = row:CreateFontString(nil, "OVERLAY", FONT)
    row.kind:SetPoint("RIGHT", -INSET, 0)
    row.kind:SetJustifyH("RIGHT")
    row.kind:SetWordWrap(false)
    row.kind:SetTextColor(0.6, 0.6, 0.6)
    row.name = row:CreateFontString(nil, "OVERLAY", FONT)
    row.name:SetWordWrap(false)
    row:SetScript("OnEnter", function(self) list:Select(self.index) end)
    row:SetScript("OnLeave", function() list:Settle() end)
    row:SetScript("OnClick", function(self) list:Activate(self.index) end)
    return row
end

local function DrawResult(row, r, iconSize, kindCap)
    if r.vendor then
        row.icon:SetAtlas(HA.Constants.SourceBadgeAtlas.vendor)
        row.name:SetText(HA.VendorData:GetVendorName(r.vendor) or r.vendor.name)
    else
        row.icon:SetTexture(C_Item.GetItemIconByID(r.itemID))
        row.icon:SetTexCoord(0, 1, 0, 1)
        row.name:SetText(r.itemName)
    end
    row.icon:SetSize(iconSize, iconSize)
    row.icon:Show()
    row.kind:SetText(KindWord(r))
    row.kind:SetWidth(math.min(row.kind:GetUnboundedStringWidth(), kindCap))
    row.name:ClearAllPoints()
    row.name:SetPoint("LEFT", row.icon, "RIGHT", GAP, 0)
    row.name:SetPoint("RIGHT", row.kind, "LEFT", -KIND_GAP, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetTextColor(NameColor(r))
end

local function DrawShowAll(row, n)
    row.icon:Hide()
    row.kind:SetText("")
    row.kind:SetWidth(0)
    row.name:SetText(L["Show all %d results"]:format(n))
    row.name:ClearAllPoints()
    row.name:SetPoint("LEFT", INSET, 0)
    row.name:SetPoint("RIGHT", -INSET, 0)
    row.name:SetJustifyH("CENTER")
end

-- rows: the results to list, in order; n: how many results there are in all.
function List:Layout(rows, n)
    local frame, box, opts = self.frame, self.box, self.opts
    local textH = self.ruler:GetStringHeight()
    local iconSize = textH + 4
    local rowH = math.max(textH, iconSize) + 2 * ROW_PAD
    local slots = MAX_ROWS
    if opts.room then
        slots = math.min(MAX_ROWS, math.max(1, math.floor((opts.room() - 2 * PAD) / rowH)))
    end
    local shown, showAll = n, false
    if n > math.min(MAX_RESULTS, slots) then shown, showAll = math.min(MAX_RESULTS, slots - 1), true end

    local width
    if opts.above then
        width = opts.width and opts.width() or box:GetWidth()
    else
        width = opts.width and opts.width() or math.max(box:GetWidth(), MIN_WIDTH)
        frame:SetWidth(width)
    end
    local kindCap = (width - 2 * PAD - 2 * INSET - iconSize - GAP) / 2

    self.count = shown + (showAll and 1 or 0)
    self.showAll = showAll
    for i = 1, MAX_ROWS do
        local row = self.rows[i]
        if i <= self.count then
            if not row then
                row = NewRow(self)
                row.index = i
                self.rows[i] = row
            end
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", PAD, -PAD - (i - 1) * rowH)
            row:SetPoint("TOPRIGHT", -PAD, -PAD - (i - 1) * rowH)
            row:SetHeight(rowH)
            row.result = i <= shown and rows[i] or nil
            if row.result then
                DrawResult(row, row.result, iconSize, kindCap)
            else
                DrawShowAll(row, n)
            end
            row:Show()
        elseif row then
            row.result = nil
            row:Hide()
        end
    end
    frame:SetHeight(2 * PAD + self.count * rowH)
end

-- Search the box's text and show the list, or hide it below the letter count or with nothing to list.
function List:Typed(text)
    text = text or ""
    if strlenutf8(text:match("^%s*(.-)%s*$")) < (MIN_CHARACTER_SEARCH or 3) then
        self:Hide()
        return
    end
    local SP, opts = HA.SearchProvider, self.opts
    SP:Initialize()
    local results = SP:Search(text, opts.options)
    if opts.searched then opts.searched() end
    local rows, n = SP.Suggest(results, opts.keep, MAX_RESULTS)
    if n == 0 then
        self:Hide()
        return
    end
    self.text, self.results = text, results
    self:Layout(rows, n)
    self:Select(1)
    local frame = self.frame
    if not frame:IsShown() then
        frame:Show()
        for _, event in ipairs(DATA_EVENTS) do frame:RegisterEvent(event) end
    end
end

-- i wraps around the shown rows, "Show all" included.
function List:Select(i)
    local count = self.count
    if i > count then i = 1 elseif i < 1 then i = count end
    self.sel = i
    for j = 1, count do self.rows[j].sel:SetShown(j == i) end
    if self.showAll then
        local name = self.rows[count].name
        if i == count then name:SetTextColor(1, 1, 1) else name:SetTextColor(1, 0.82, 0) end
    end
end

-- Name colours only: nothing moves under the cursor.
function List:Paint()
    for i = 1, self.count do
        local r = self.rows[i].result
        if r then self.rows[i].name:SetTextColor(NameColor(r)) end
    end
end

function List:Activate(i)
    local row = self.rows[i]
    local text, results = self.text, self.results
    if row.result then
        self.opts.pick(row.result, text, results)
    else
        self.opts.showAll(text, results)
    end
    self:Hide()
end

function List:Hide()
    local frame = self.frame
    frame:Hide()
    frame:UnregisterAllEvents()
    self.sel, self.pendingHide, self.heldRefresh, self.results = nil, nil, nil, nil
    if self.timer then
        self.timer:Cancel()
        self.timer = nil
    end
end

-- Search again, keeping the highlight on the same result where it is still listed.
function List:Refresh()
    local row = self.sel and self.rows[self.sel]
    local key = row and (row.result and Key(row.result) or "all")
    self:Typed(self.box:GetText())
    if not key or not self.frame:IsShown() then return end
    for i = 1, self.count do
        local r = self.rows[i].result
        if (r and Key(r) or "all") == key then
            self:Select(i)
            return
        end
    end
end

-- The cursor left a row or the list: apply what waited for it.
function List:Settle()
    local frame = self.frame
    if not frame:IsShown() or frame:IsMouseOver() then return end
    if self.pendingHide then
        self:Hide()
    elseif self.heldRefresh then
        self.heldRefresh = nil
        self:Refresh()
    end
end

function List:NamesArrived()
    self.timer = nil
    local frame = self.frame
    if not frame:IsShown() then return end
    if frame:IsMouseOver() then
        self:Paint()
        self.heldRefresh = true
    elseif self.pendingHide then
        self:Hide()
    else
        self:Refresh()
    end
end

local function OnEvent(frame, event)
    local list = frame.list
    if event == "GET_ITEM_INFO_RECEIVED" then
        if not list.timer then list.timer = C_Timer.NewTimer(0.5, list.arrived) end
    elseif event == "GLOBAL_MOUSE_UP" then
        if not frame:IsMouseOver() then list:Hide() end
    else
        list:Paint()
    end
end

--[[
    opts:
      options          engine search options
      keep(r)          optional; a falsy return leaves the result out
      pick(r, text, results), showAll(text, results)
      escape()         optional; Escape with no list showing. Default: the box lets go of focus.
      above            the list opens upward, as wide as the box
      room()           optional; the most height the list may take
      width()          optional; default the box's width, and at least 300 when the list opens downward
      searched()       optional; runs after each search
    Enter and Escape are set here, replacing the box's own handlers and any hooks already on them.
]]
function SearchSuggest.Attach(box, opts)
    local list = setmetatable({ box = box, opts = opts, rows = {}, count = 0 }, { __index = List })
    list.arrived = function() list:NamesArrived() end

    local frame = CreateFrame("Frame", nil, box, "BackdropTemplate")
    frame.list = list
    list.frame = frame
    frame:Hide()
    frame:SetFrameStrata("DIALOG")
    frame:SetFrameLevel(box:GetFrameLevel() + 10)
    frame:EnableMouse(true)
    frame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    frame:SetBackdropColor(0.04, 0.03, 0.02, 0.97)
    frame:SetBackdropBorderColor(0.55, 0.45, 0.25)
    if opts.above then
        frame:SetPoint("BOTTOMLEFT", box, "TOPLEFT")
        frame:SetPoint("BOTTOMRIGHT", box, "TOPRIGHT")
    else
        frame:SetPoint("TOPRIGHT", box, "BOTTOMRIGHT")
    end
    frame:SetScript("OnLeave", function() list:Settle() end)
    frame:SetScript("OnHide", function() list:Hide() end)
    frame:SetScript("OnEvent", OnEvent)

    list.ruler = frame:CreateFontString(nil, "ARTWORK", FONT)
    list.ruler:SetText("Ag")
    list.ruler:Hide()

    box:SetScript("OnEnterPressed", function(self)
        if frame:IsShown() then list:Activate(list.sel) end
        self:ClearFocus()
    end)
    box:SetScript("OnEscapePressed", function(self)
        if frame:IsShown() then
            list:Hide()
        elseif opts.escape then
            opts.escape()
        else
            self:ClearFocus()
        end
    end)
    box:HookScript("OnKeyDown", function(_, key)
        if not frame:IsShown() then return end
        if key == "UP" then
            list:Select(list.sel - 1)
        elseif key == "DOWN" then
            list:Select(list.sel + 1)
        end
    end)
    -- The release of the click that gave focus must not close the list it opens.
    box:HookScript("OnEditFocusGained", function(self)
        list.pendingHide = nil
        frame:UnregisterEvent("GLOBAL_MOUSE_UP")
        list:Typed(self:GetText())
    end)
    -- Shown first: the region test may not look at visibility.
    box:HookScript("OnEditFocusLost", function()
        if frame:IsShown() and frame:IsMouseOver() then
            list.pendingHide = true
            frame:RegisterEvent("GLOBAL_MOUSE_UP")
        else
            list:Hide()
        end
    end)
    return list
end
