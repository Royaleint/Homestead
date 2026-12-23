-- Search and suggestions share results. Release the index when the Hub hides.
local _, HA = ...

local B, L = HA.DecorBrowser, HA.L
local S, W, D, CG, Facts = B.Style, B.Widgets, B.Data, B.CanGet, B.Facts
local LO = S.layout

local OPTIONS = { includeItemResults = true, anyFaction = true, listed = D.IsListedVendor }

local Page = {}
local host, list, empty, results, rev, suggest, closedAt
local query, active, searched, fill = "", false, false, false

local function Engine()
    local E = HA.SearchProvider
    E:Initialize()
    return E
end

local function Run()
    local E = Engine()
    results, rev, searched = E:Search(query, OPTIONS), E:GetRevision(), true
end

local function Hidden(r)
    return CG.FilteredBy(r.vendor and { vendor = r.vendor } or r.itemID)
end

local function ItemRow(r)
    local id = r.itemID
    local e = CG.Entry(id)
    local info = e and e.info
    local state, arg = B.ItemState(id)
    return { kind = "row", itemID = id, name = r.itemName, quality = info and info.quality or C_Item.GetItemQualityByID(id),
        icon = D.ItemIcon(id), state = state, arg = arg,
        line2 = HA.FormatSourceLine({ type = r.sourceType, data = HA.SearchProvider.SourceOf(r) }),
        onClick = function(button)
            if button == "RightButton" and B.OpenInCatalog(id) then return end
            B.Go({ kind = "item", id = id })
        end }
end

-- Only the first vendor per draw can refresh counts.
local function VendorRow(r)
    local d = B.VendorRow(r.vendor, fill)
    fill = false
    if r.matchType == "item" then
        local text = r.matchCount == 1 and L["%d match, %s"] or L["%d matches, %s"]
        d.right = text:format(r.matchCount, d.right)
    end
    return d
end

-- Describe visible rows on demand. Right-click opens the Housing Dashboard.
local rowKind = {
    frameType = "Button",
    build = W.BuildRow,
    init = function(f, d)
        local r = d.r
        d.d = d.d or r.vendor and VendorRow(r) or ItemRow(r)
        if r.vendor then f:RegisterForClicks("LeftButtonUp") else f:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
        f:Set(d.d)
    end,
}

local function Extent(d)
    if d.kind == "header" then return W.HeaderExtent(d, list.box:GetWidth()) end
    if d.kind == "foot" then return W.FooterHeight(d, list.box:GetWidth()) end
    return W.RowHeight()
end

-- Count hidden results in the footer.
local function Draw(keep)
    local data, group, seen = {}, nil, {}
    fill = true
    local hidden = { kind = "foot", hidden = 0, collected = 0, faction = 0, locked = 0, onShow = B.ShowHidden }
    for _, r in ipairs(results) do
        local v = r.vendor
        local why = Hidden(r)
        if why then
            hidden.hidden = hidden.hidden + 1
            hidden[why] = hidden[why] + 1
            if why == "faction" then
                local label = v and HA.BadgeCalculation:FactionLabel(v) or not v and CG.FactionLabel(r.itemID) or ""
                seen[label] = (seen[label] or 0) + 1
            end
        else
            local t = v and "vendor" or r.section or r.sourceType
            if t ~= group then
                group = t
                data[#data + 1] = { kind = "header", text = S.sourceLabel[t .. "s"] or S.sourceLabel[t] or L["Decor (search)"] }
            end
            data[#data + 1] = { kind = "row", r = r }
        end
    end
    hidden.parts = Facts.FactionParts(seen)
    local note = hidden.hidden > 0 and hidden or nil
    list:SetShown(data[1] ~= nil)
    if data[1] then
        if note then data[#data + 1] = note end
        empty:Hide()
    else
        local text = L["Nothing matches your search."]
        empty:Set("noResults", { title = L["No results"], text = note and text .. " " .. W.FooterText(note) or text,
            onShow = note and B.ShowHidden })
    end
    list:SetData(data, keep)
end

function B.SearchNow(text)
    B.Go({ kind = "search", key = text, seed = { search = text } })
end

-- A pick is a history step even over another vendor's card; the box keeps its words.
local function Pick(r, text)
    B.Go(r.vendor and { kind = "vendor", id = r.vendor.npcID, list = { kind = "allVendors" }, step = true }
        or { kind = "item", id = r.itemID })
    B.Window.SetSearch(text)
end

-- Attached on first use, so Enter and Escape are the list's from then on.
local function Attached()
    suggest = suggest or HA.SearchSuggest.Attach(B.Window.search, {
        options = OPTIONS, keep = function(r) return not Hidden(r) end, pick = Pick, showAll = B.SearchNow,
        searched = function() searched = true end,
    })
    return suggest
end

function B.RefreshSearch()
    if suggest and suggest.frame:IsShown() then suggest:Refresh() end
end

function B.SearchTyped(text)
    Attached():Typed(text)
end

function B.SearchFocus()
    Engine():PreWarm()
    if not suggest then Attached():Typed(B.Window.search:GetText()) end
end

function Page:Closed()
    if searched then
        -- Alt+Z returns via Refresh. Save the offset before replacing the provider.
        closedAt = active and list.box:GetDerivedScrollOffset() or nil
        results, rev, searched = nil, nil, false
        if list then list:SetData({}) end
        HA.SearchProvider:Invalidate()
    end
end

function Page:Build(parent)
    host = parent
end

local function BuildList()
    local well = W.Well(host)
    well:SetPoint("TOPLEFT")
    well:SetPoint("BOTTOMRIGHT")
    local holder = CreateFrame("Frame", nil, well)
    holder:SetPoint("TOPLEFT", LO.wellPad, -LO.wellPad)
    holder:SetPoint("BOTTOMRIGHT", -LO.wellPad, LO.wellPad)
    list = W.NewList(holder, {
        extent = Extent, reclaim = true, kinds = { row = rowKind, header = W.headerKind, foot = W.footerKind },
    })
    empty = W.NewEmptyState(holder)
end

-- Back restores the query and scroll position.
function Page:Show(route, saved)
    if not list then BuildList() end
    active, closedAt = true, nil
    query = saved and saved.query or route.seed.search
    if saved then B.Window.SetSearch(query) end
    Run()
    Draw(false)
    if saved then list.box:ScrollToOffset(saved.scroll, true) end
end

function Page:Save()
    return { query = query, scroll = list.box:GetDerivedScrollOffset() }
end

function Page:Hide()
    active = false
    B.HideTooltip()
end

-- Reuse results for these redraws while the index revision holds.
local SAME = { ["return"] = true, zone = true, layout = true, hide = true, hideLocked = true, stats = true, wallet = true }

function Page:Refresh(reason)
    if not results then
        if reason ~= "return" or not closedAt then return end
        active = true
        Run()
        Draw(false)
        list.box:ScrollToOffset(closedAt, true)
        closedAt = nil
        return
    end
    active = true
    if rev == Engine():GetRevision() then
        if reason == "paint" then
            W.RepaintRows(list)
            return
        elseif SAME[reason] then
            Draw(true)
            return
        end
    end
    Run()
    Draw(true)
end

-- Nothing on the list waits for the end of combat.
function Page:SetCombat() end

B.RegisterPage("search", Page)
