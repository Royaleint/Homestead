-- Overview page: what can be had now (left) and the daily and weekly decor quests (right), the zone's best vendor
-- and the first-use tip.
local _, HA = ...

local B = HA.DecorBrowser
local L = HA.L
local S = B.Style
local W = B.Widgets
local D = B.Data
local CG = B.CanGet
local Facts = B.Facts
local K, SP, R, LO = S.color, S.space, S.row, S.layout

local TILE, MEASURE_W, COL_W, GAP, MARK = 48, 600, 290, SP.l, 16
local DOT = " \194\183 "

local NAMES = { treasureHunt = L["Decor Treasure Hunt"], [97381] = L["A Curated Gift"] }
local LINES = {
    treasureHunt = { L["%d of %d hunt decor still to find"], L["All %d hunt decor collected"] },
    [97381] = { L["%d of %d gift decor not collected"], L["All %d gift decor collected"] },
}
local TAG = { daily = L["Daily"], weekly = L["Weekly"] }
local DONE = { daily = L["Done today"], weekly = L["Done this week"] }
local WORD = {
    notDone = { L["Not done"], K.can, "dot" },
    ready = { L["Ready to turn in"], K.can },
    progress = { L["In progress"], K.body },
    ask = { L["Ask The Last Architect"], K.body },
}
local QLEDE = L["Your decor quests and where you stand."]

local Page = {}
local scroll, main, title, lede, qtitle, qlede, note, tip, zone, empty, seeAll, strip, cards
local rows, qrows, bars = {}, {}, {}
local at, tipForced, fill, filledFor
-- The rows picked from one walk and one settling of its verdicts, in their places: { e, c (a "not yet" pick) }.
local picked, pickedWalk, pickedGen = {}
-- What the fill drew, living and dying with it: { btn, more (the zone buttons shown), rows, total, who }.
local last

local function Text(parent, role, text, wrap)
    local fs = S.Text(parent, role, "OVERLAY")
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(wrap == true)
    fs:SetText(text or "")
    return fs
end

local function CloseTip()
    tipForced = false
    local saved = B.Saved()
    if saved and not saved.tipSeen then B.Save("tipSeen", true) end
end

local function Open(itemID)
    if itemID then B.Go({ kind = "item", id = itemID }) end
end

-- A frame at x, y in the page; without a width it spans to the page's right edge.
local function Put(f, x, y, w, h)
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", main, "TOPLEFT", x, -y)
    if w then f:SetWidth(w) else f:SetPoint("TOPRIGHT", main, "TOPRIGHT", 0, -y) end
    f:SetHeight(h)
    f:Show()
end

-- The vendor a row names and its place, as the shared source line reads them.
local function VendorWords(p)
    local data = p and p.source and p.source.data or {}
    local v = data.vendor
    local name = v and HA.VendorData:GetVendorName(v) or data.name or data.vendorName
    if not name then return L["A vendor"], "" end
    if data.npcID and not HA.VendorData:IsVendorSellingNow(data.npcID) then name = name .. HA.NotActiveTag() end
    return name, v and HA.VendorPlaceText(v) or ""
end

-- The vendor, place and price of the vendor "Get it" names, or the state's vendor.
local function RowData(e)
    local p = CG.Primary(e.itemID)
    local v = p and p.npcID and D.Vendor(p.npcID)
    local vendor, place = VendorWords(p)
    return { itemID = e.itemID, vendor = vendor, place = place, price = D.Price(e.itemID, v), e = e }, p, v
end

local function CanData(e)
    local d, p, v = RowData(e)
    d.npcID = p.npcID
    local mapID, x, y
    if v then mapID, x, y = D.VendorLocation(v) end
    if mapID then d.wp = { mapID = mapID, x = x, y = y, title = HA.VendorData:GetVendorName(v) } end
    return d
end

local function NextData(c)
    local state, arg = B.ItemState(c.entry.itemID)
    local d = RowData(c.entry)
    d.place, d.color, d.dim = W.StateWords(state, arg), S.state[state].color, true
    return d
end

-- A can-get row: the item, two lines of name, the vendor with its waypoint, then the place (or a next step's
-- reason) with the price at the right. Every row is as tall as the waypoint button makes its vendor line.
local function SetRow(r, d, w)
    local e = d.e
    r.itemID, r.npcID = d.itemID, d.npcID
    local cr, cg, cb = W.QualityRGB(e and D.IconData(e.itemID, true, B.State.catalogMemo))
    W.SetTile(r.tile, { icon = e and D.ItemIcon(e.itemID), itemID = e and e.itemID }, cr, cg, cb)
    -- A reading row is the tile's frame with no icon in it.
    if not e then r.tile.icon:SetTexture(nil) end
    r.name:SetText(e and (e.name or L["Item %d"]:format(e.itemID)) or d.name or "")
    r.name:SetTextColor(cr, cg, cb)
    r.vendor:SetText(d.vendor or "")
    r.place:SetText(d.place or "")
    r.place:SetTextColor(unpack(d.color or K.body))
    r.price:SetText(d.price or "")
    r.price:SetHeight(W.TextHeight("subheader"))
    r:SetAlpha(d.dim and 0.6 or 1)
    r.wp.wp = d.wp
    r.wp:SetShown(d.wp ~= nil)

    local x0, wpH = TILE + 2 * SP.m, r.wp:GetHeight()
    local y = R.pad + 2 * W.TextHeight("subheader") + R.gap
    r.vendor:ClearAllPoints()
    r.vendor:SetPoint("LEFT", r, "TOPLEFT", x0, -(y + wpH / 2))
    r.vendor:SetWidth(math.min(r.vendor:GetUnboundedStringWidth(), w - x0 - SP.m - (d.wp and wpH + SP.xs or 0)))
    r.wp:ClearAllPoints()
    r.wp:SetPoint("LEFT", r.vendor, "RIGHT", SP.xs, 0)
    y = y + wpH + R.gap
    r.price:ClearAllPoints()
    r.price:SetPoint("TOPRIGHT", r, "TOPRIGHT", -SP.m, -y)
    r.place:ClearAllPoints()
    r.place:SetPoint("TOPLEFT", r, "TOPLEFT", x0, -y)
    r.place:SetPoint("TOPRIGHT", r.price, "TOPLEFT", -SP.s, 0)
end

local function BuildRow(parent)
    local r = CreateFrame("Button", nil, parent)
    r:RegisterForClicks("LeftButtonUp")
    local bg = r:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(unpack(K.card))
    local hover = r:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(unpack(K.hoverRow))
    r.tile = W.NewTile(r, TILE)
    r.tile.icon:SetPoint("LEFT", SP.m, 0)
    r.name, r.vendor, r.place, r.price = Text(r, "subheader", nil, true), Text(r, "body"), Text(r, "body"), Text(r, "subheader")
    r.name:SetMaxLines(2)
    r.name:SetJustifyV("TOP")
    r.name:SetPoint("TOPLEFT", r, "TOPLEFT", TILE + 2 * SP.m, -R.pad)
    r.name:SetPoint("TOPRIGHT", r, "TOPRIGHT", -SP.m, -R.pad)
    r.price:SetJustifyH("RIGHT")
    r.price:SetTextColor(unpack(K.money))
    r.wp = W.WaypointButton(r)
    r:SetScript("OnClick", function() if not W.Linked(r.itemID) then Open(r.itemID) end end)
    r:SetScript("OnEnter", function() if r.itemID then B.ShowItemTooltip(r, r.itemID, r.npcID) end end)
    r:SetScript("OnLeave", B.HideTooltip)
    return r
end

local function Kind(m)
    return CreateAtlasMarkup("Recurringavailablequesticon", MARK, MARK) .. " " .. TAG[m.frequency]
end

local function ShowQuest(r)
    local m, tt = r.model, B.Tooltip()
    local function Add(text) tt:AddLine(text, 1, 1, 1, true) end
    tt:SetOwner(r, "ANCHOR_RIGHT")
    Add(m.title or NAMES[m.key])
    Add(Kind(m))
    Add(L["From The Last Architect"])
    local left = HA.DecorQuests:ResetIn(m.frequency)
    if left then Add(L["Resets in %s"]:format(SecondsToTime(left))) end
    if m.questID and (m.state == "progress" or m.state == "ready") then
        for _, o in ipairs(C_QuestLog.GetQuestObjectives(m.questID) or {}) do
            if o.text and o.text ~= "" then Add(o.text) end
        end
    end
    tt:Show()
end

-- A quest row: the name, the tag with the state word, then the reward line. A state word that does not fit
-- beside the tag takes its own line. Returns the row's height.
local function SetQuest(r, m, ready, w)
    local memo = B.State.catalogMemo
    local id, missing = m.rewards[1], 0
    if ready then
        for _, itemID in ipairs(m.rewards) do
            if D.Ownership(itemID, memo) ~= "owned" then
                missing = missing + 1
                if missing == 1 then id = itemID end
            end
        end
    end
    r.itemID, r.model = id, m
    W.SetTile(r.tile, { icon = D.ItemIcon(id), itemID = id }, W.QualityRGB(D.IconData(id, true, memo)))
    r.name:SetText(m.title or NAMES[m.key])
    r.name:SetTextColor(unpack(K.body))

    local word, color, glyph
    if m.state == "done" then
        word, color, glyph = DONE[m.frequency], K.body, "check"
    else
        word, color, glyph = unpack(WORD[m.state])
    end
    local mark = glyph and B.Vis.Marker.Markup(glyph, color, R.check)
    r.state:SetText(mark and (mark .. " " .. word) or word)
    r.state:SetTextColor(unpack(color))
    r:SetAlpha(m.state == "done" and R.dim or 1)
    r.tag:SetText(Kind(m))

    local lines = LINES[m.key]
    if not ready then
        r.sub:SetText(W.StateWords("counting"))
    elseif missing > 0 then
        r.sub:SetText(lines[1]:format(missing, #m.rewards))
    else
        r.sub:SetText(lines[2]:format(#m.rewards))
    end

    local room = w - (TILE + 3 * SP.m)
    local stack = r.tag:GetUnboundedStringWidth() + SP.s + r.state:GetUnboundedStringWidth() > room
    r.name:SetWidth(room)
    r.sub:SetWidth(room)
    local subH = W.TextHeight("body", r.sub:GetText(), room)
    r.state:ClearAllPoints()
    r.sub:ClearAllPoints()
    if stack then
        r.state:SetPoint("TOPLEFT", r.tag, "BOTTOMLEFT", 0, -R.gap)
        r.sub:SetPoint("TOPLEFT", r.state, "BOTTOMLEFT", 0, -R.gap)
    else
        r.state:SetPoint("LEFT", r.tag, "RIGHT", SP.s, 0)
        r.sub:SetPoint("TOPLEFT", r.tag, "BOTTOMLEFT", 0, -R.gap)
    end
    local body = W.TextHeight("body")
    local h = 2 * R.pad + W.TextHeight("subheader") + 2 * R.gap + math.max(body, MARK) + subH
    return math.max(h + (stack and R.gap + body or 0), TILE + 2 * R.pad)
end

local function BuildQuestRow(parent)
    local r = CreateFrame("Button", nil, parent)
    r:RegisterForClicks("LeftButtonUp")
    local bg = r:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(unpack(K.card))
    local hover = r:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(unpack(K.hoverRow))
    r.tile = W.NewTile(r, TILE)
    r.tile.icon:SetPoint("LEFT", SP.m, 0)
    r.name, r.tag, r.state, r.sub = Text(r, "subheader"), Text(r, "meta"), Text(r, "body"), Text(r, "body", nil, true)
    r.name:SetPoint("TOPLEFT", r, "TOPLEFT", TILE + 2 * SP.m, -R.pad)
    r.tag:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -R.gap)
    local function Click() if not W.Linked(r.itemID) then Open(r.itemID) end end
    r:SetScript("OnClick", Click)
    r:SetScript("OnEnter", ShowQuest)
    r:SetScript("OnLeave", B.HideTooltip)
    -- The tile hovers for its item and clicks as the row.
    local hit = CreateFrame("Button", nil, r)
    r.hit = hit
    hit:SetAllPoints(r.tile.icon)
    hit:SetScript("OnClick", Click)
    hit:SetScript("OnEnter", function(self) B.ShowItemTooltip(self, r.itemID) end)
    hit:SetScript("OnLeave", B.HideTooltip)
    return r
end

-- A progress bar on the Endeavor bar's fill, drained of its own colour so each takes its tint. The collection's
-- bar also wears the Endeavor bar's frame, which overhangs it as it does in the Dashboard.
local function NewTrack(b, framed)
    local track = CreateFrame("StatusBar", nil, b)
    local art = C_Texture.GetAtlasInfo(S.atlas.fill) ~= nil
    track:SetStatusBarTexture(art and S.atlas.fill or S.tex.bar)
    track:GetStatusBarTexture():SetDesaturated(true)
    local back = track:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(unpack(K.barTrack))
    if framed and art and C_Texture.GetAtlasInfo(S.atlas.fillFrame) then
        local frame = track:CreateTexture(nil, "BACKGROUND", nil, 1)
        frame:SetAtlas(S.atlas.fillFrame)
        frame:SetPoint("TOPLEFT", -5, 5)
        frame:SetPoint("BOTTOMRIGHT", 8, -5)
    end
    return track
end

local function NewCard(parent)
    local b = CreateFrame("Button", nil, parent)
    b:RegisterForClicks("LeftButtonUp")
    local hover = b:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(unpack(K.hoverRow))
    b:SetScript("OnClick", function(self) B.Go(self.route) end)
    return b
end

-- The whole collection: its name over the wide bar with its count inside.
local function BuildOverall(parent)
    local b = NewCard(parent)
    b.label = Text(b, "subheader")
    b.label:SetJustifyH("CENTER")
    b.label:SetPoint("TOP", 0, -SP.xs)
    b.track = NewTrack(b, true)
    b.track:SetPoint("BOTTOMLEFT", SP.s, SP.s)
    b.track:SetPoint("BOTTOMRIGHT", -SP.s, SP.s)
    b.track:SetHeight(S.bar.big)
    b.count = Text(b.track, "body")
    b.count:SetJustifyH("CENTER")
    b.count:SetPoint("CENTER")
    return b
end

-- A source type: its icon in the Dashboard's round well, its name and share, and a slim bar with the count under it.
local function BuildSource(parent)
    local b = NewCard(parent)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(S.bar.icon, S.bar.icon)
    if C_Texture.GetAtlasInfo(S.atlas.iconWell) then
        b.well = b:CreateTexture(nil, "BACKGROUND", nil, 1)
        b.well:SetAtlas(S.atlas.iconWell)
        b.well:SetPoint("CENTER", b.icon)
    end
    if C_Texture.GetAtlasInfo(S.atlas.iconRing) then
        b.ring = b:CreateTexture(nil, "OVERLAY")
        b.ring:SetAtlas(S.atlas.iconRing)
        b.ring:SetPoint("CENTER", b.icon)
    end
    b.pct = Text(b, "body") -- stays empty; it only anchors the label's right edge
    b.pct:SetJustifyH("RIGHT")
    b.label = Text(b, "bodyGold")
    b.label:SetPoint("RIGHT", b.pct, "LEFT", -SP.xs, 0)
    b.track = NewTrack(b)
    b.track:SetHeight(S.bar.track)
    b.count = Text(b, "meta")
    return b
end

local function BuildBlocks(parent)
    -- The best vendor here and the rest of this zone's, at the right of the title.
    zone = {}
    zone.btn = W.NewButton(parent, L["Show vendor"], function(self)
        local key = Facts.SourceKey("vendors", { npcID = self.npcID })
        if key then B.Go({ kind = "vendor", id = key }) end
    end)
    zone.more = W.NewButton(parent, L["More vendors here"], function(self)
        B.Go({ kind = "allVendors", seed = { zone = self.zone } })
    end)
    zone.btn:SetPoint("RIGHT", zone.more, "LEFT", -SP.s, 0)
    tip = W.Pane(parent)
    tip.text = Text(tip, "body", L["Can get now means this character can get it today: the right faction, no requirement left to meet, and enough gold or currency to pay. Gold-only and cheaper items come first. Use See all for the full list."], true)
    tip.text:SetPoint("TOPLEFT", SP.m, -SP.s)
    tip.text:SetPoint("TOPRIGHT", -(SP.xl + SP.s), -SP.s)
    local close = CreateFrame("Button", nil, tip, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)
    close:SetScript("OnClick", function() CloseTip() Page.Draw() end)
    empty = W.NewEmptyState(parent)
    note = Text(parent, "body", "", true)
    seeAll = W.NewButton(parent, "", function()
        CloseTip()
        B.Go({ kind = "catalog", key = "all", seed = { filters = { canGet = true }, sort = "best" } })
    end)
    for i = 1, 3 do rows[i] = BuildRow(parent) end
end

function Page:Build(parent)
    scroll = CreateFrame("ScrollFrame", nil, parent, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT")
    scroll:SetPoint("BOTTOMRIGHT", -LO.scrollBarGap, 0)
    scroll.ScrollBar:SetHideIfUnscrollable(true)
    scroll.ScrollBar:ClearAllPoints()
    scroll.ScrollBar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 3, -2)
    scroll.ScrollBar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 3, 2)
    main = CreateFrame("Frame", nil, scroll)
    scroll:SetScrollChild(main)
    -- The rows that fit follow the height, and the strip under the page changes it.
    scroll:HookScript("OnSizeChanged", function(_, w, h)
        if (math.abs(w - main:GetWidth()) > 0.5 or math.abs(h - (scroll.drawnH or 0)) > 0.5) and scroll:IsVisible() then
            Page.Draw()
        end
    end)
    title = S.Text(main, "header", "OVERLAY")
    title:SetJustifyH("LEFT")
    title:SetText(L["What can I get now?"])
    lede = Text(main, "body", L["Decor this character can buy or earn today, best first."], true)
    qtitle = S.Text(main, "header", "OVERLAY")
    qtitle:SetJustifyH("LEFT")
    qtitle:SetText(L["Decor quests"])
    qlede = Text(main, "body", QLEDE, true)
    BuildBlocks(main)
    -- The cards run the whole window's width under the tree and this page, in their own scroll when too tall.
    local area = B.Window.area
    strip = CreateFrame("ScrollFrame", nil, parent, "ScrollFrameTemplate")
    strip:SetPoint("BOTTOMLEFT", area, "BOTTOMLEFT", LO.pagePad, LO.pagePad)
    strip:SetPoint("BOTTOMRIGHT", area, "BOTTOMRIGHT", -LO.pagePad, LO.pagePad)
    strip.ScrollBar:SetHideIfUnscrollable(true)
    strip.ScrollBar:ClearAllPoints()
    strip.ScrollBar:SetPoint("TOPRIGHT", 0, -2)
    strip.ScrollBar:SetPoint("BOTTOMRIGHT", 0, 2)
    cards = CreateFrame("Frame", nil, strip)
    strip:SetScrollChild(cards)
    area:HookScript("OnSizeChanged", function()
        if strip:IsVisible() then Page.Draw() end
    end)
end

-- The buttons for the vendor here who sells the most this character can get now; none with no such vendor.
local function DrawZone(vendors, mapID)
    local best, most, ready = nil, 0, D.ReadState() == "ready"
    for _, v in ipairs(vendors) do
        local n = ready and HA.BadgeCalculation:VendorCanGet(v, "all", true) or 0
        if n > most then best, most = v, n end
    end
    if not best then return end
    zone.btn.npcID, zone.more.zone = best.npcID, mapID
    zone.btn:SetShown(Facts.SourceKey("vendors", best) ~= nil)
    zone.btn:Fit()
    zone.more:Show()
end

-- The overall card, then one per source type: { label, owned, total, route, icon, colour }. Counts are nil until
-- the walk is ready.
local function BarGroups(walk)
    local p = walk and walk.progress
    local out = { { L["Your Collection Status"], p and p.owned, p and p.total, { kind = "catalog", key = "all" } } }
    for _, key in ipairs(CG.SOURCE_KEYS) do
        local c = p and p.src[key]
        out[#out + 1] = { S.sourceLabel[key], c and c.owned, c and c.total,
            key == "vendors" and { kind = "allVendors" } or { kind = "sources", key = key },
            HA.Constants.SourceBadgeAtlas[key:gsub("s$", "")], K.source[key] }
    end
    return out
end

local function SetCount(b, bar, tint, countFormat)
    local ready = bar[2] ~= nil
    b.label:SetText(bar[1])
    b.count:SetText(ready and countFormat:format(bar[2], bar[3]) or W.StateWords("counting"))
    b.track:SetStatusBarColor(unpack(tint))
    b.track:SetMinMaxValues(0, math.max(bar[3] or 1, 1))
    b.track:SetValue(bar[2] or 0)
    b.route = bar[4]
end

local function Place(b, x, y, w, h)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", cards, "TOPLEFT", x, -y)
    b:SetSize(w, h)
    b:Show()
end

-- The size of the icon well or ring as Blizzard draws it round its 44-wide reward icon, scaled to ours.
local function Ring(atlas)
    local info = C_Texture.GetAtlasInfo(atlas)
    local scale = (S.bar.icon + 2 * SP.xs) / 44
    return info and info.width * scale or 0, info and info.height * scale or 0
end

-- The collection's bar heads the strip, centred and as wide as a page column. The source types follow in even,
-- centred lines of cards at their own width, as many to a line as fit and spread evenly over as few lines as
-- that allows. Returns the height they take.
local function DrawBars(w)
    local walk = CG.Walk()
    local list = {}
    for i, bar in ipairs(BarGroups(walk)) do
        if i == 1 or not (walk and bar[3] == 0) then list[#list + 1] = bar end
    end
    bars[1] = bars[1] or BuildOverall(cards)
    for i = 2, #list do bars[i] = bars[i] or BuildSource(cards) end

    local all = bars[1]
    SetCount(all, list[1], K.gold, "%d/%d")
    local overallW, overallH = math.min(w, MEASURE_W), W.TextHeight("subheader") + S.bar.big + SP.xs + 2 * SP.s
    Place(all, (w - overallW) / 2, 0, overallW, overallH)

    local wellW, wellH = Ring(S.atlas.iconWell)
    local ringW, ringH = Ring(S.atlas.iconRing)
    local slot = math.max(S.bar.icon, wellW, wellH, ringW, ringH)
    local textH = W.TextHeight("body") + S.bar.track + W.TextHeight("meta") + 2 * S.bar.gap
    local cardH = math.max(slot, textH) + 2 * SP.xs
    local k = #list - 1
    local n = math.max(1, math.min(k, math.floor((w + SP.s) / (S.bar.card + SP.s))))
    local lines = math.max(1, math.ceil(k / n))
    n = math.max(1, math.ceil(k / lines))
    local cw = math.min(S.bar.card, (w - (n - 1) * SP.s) / n)
    local top = overallH + SP.m
    for i = 2, #list do
        local b, bar = bars[i], list[i]
        local col, line = (i - 2) % n, math.floor((i - 2) / n)
        local inLine = math.min(n, k - line * n)
        local x0 = (w - inLine * cw - (inLine - 1) * SP.s) / 2
        Place(b, x0 + col * (cw + SP.s), top + line * (cardH + SP.s), cw, cardH)
        SetCount(b, bar, bar[6] or K.barFill, L["Collected: %d/%d"])
        if b.well then b.well:SetSize(wellW, wellH) end
        if b.ring then b.ring:SetSize(ringW, ringH) end
        b.icon:SetAtlas(bar[5])
        b.icon:SetPoint("LEFT", SP.xs + (slot - S.bar.icon) / 2, 0)
        local textX = SP.xs + slot + SP.s
        local textTop = (cardH - textH) / 2
        b.pct:SetPoint("TOPRIGHT", -SP.xs, -textTop)
        b.label:SetPoint("TOPLEFT", textX, -textTop)
        local trackY = -(textTop + W.TextHeight("body") + S.bar.gap)
        b.track:SetPoint("TOPLEFT", textX, trackY)
        b.track:SetPoint("TOPRIGHT", -SP.xs, trackY)
        b.count:SetPoint("TOPLEFT", b.track, "BOTTOMLEFT", 0, -S.bar.gap)
    end
    return top + lines * cardH + (lines - 1) * SP.s
end

-- The strip takes the cards' height, up to half the page area; past that the cards scroll, narrowed for the bar.
local function DrawStrip()
    local w = B.Window.area:GetWidth() - 2 * LO.pagePad
    local cap = (B.Window.area:GetHeight() - 2 * LO.pagePad) / 2
    local h = DrawBars(w)
    if h > cap then
        w = w - LO.scrollBarGap
        h = DrawBars(w)
    end
    cards:SetSize(w, h)
    strip:SetHeight(math.min(h, cap))
    if strip:GetParent():IsShown() then B.Window.SetStrip(math.min(h, cap)) end
end

local function DrawEmpty(kind, d, button, y, w)
    empty:Set(kind, d)
    local h = W.TextHeight("subheader") + SP.xs + W.TextHeight("body", empty.text:GetText(), w)
    h = button and h + W.TextHeight("body") + 2 * SP.s or h
    Put(empty, 0, y, w, h)
    return y + h + SP.s
end

function Page.Draw()
    if not main then return end
    if scroll:GetWidth() > 0 then main:SetWidth(scroll:GetWidth()) end
    for _, f in ipairs({ tip, zone.btn, zone.more, empty, seeAll, note, rows[1], rows[2], rows[3] }) do f:Hide() end
    for _, f in ipairs(qrows) do f:Hide() end
    for _, f in ipairs(bars) do f:Hide() end
    DrawStrip()
    local ranked = CG.Rank()
    -- With nothing ranked (a check under way, or one stopped before the next starts) the last ranked draw stays,
    -- until a publish ranks again or the collection reads as not read.
    if ranked ~= filledFor and (ranked or D.ReadState(true) == "notRead") then
        fill, filledFor, last = ranked and CG.Fill(), ranked, nil
    end
    local kept = fill and not ranked
    if fill and not kept then last = { total = CG.Walk().progress.total } end
    local state = fill and "ready" or D.ReadState()
    local pageW = main:GetWidth() > 0 and main:GetWidth() or 2 * COL_W + GAP
    local colW = (pageW - GAP) / 2
    local rightX = colW + GAP
    if kept then
        zone.btn:SetShown(last.btn)
        zone.more:SetShown(last.more)
    elseif fill then
        DrawZone(D.NearYou())
        last.btn, last.more = zone.btn:IsShown(), zone.more:IsShown()
    end
    -- The left column's header: its title, the vendor buttons on a line of two buttons' height even when hidden
    -- so the rows never move with the zone, the lede, and See all on a line of its own.
    local titleH = W.TextHeight("header")
    Put(title, 0, 0, colW, titleH)
    zone.more:Fit()
    zone.more:SetWidth(math.min(zone.more:GetWidth(), colW))
    local btnH, y = zone.more:GetHeight(), titleH + SP.xs
    local moreX, moreY = 0, y
    zone.btn:ClearAllPoints()
    zone.more:ClearAllPoints()
    if zone.btn:IsShown() then
        zone.btn:Fit()
        zone.btn:SetWidth(math.min(zone.btn:GetWidth(), colW))
        zone.btn:SetPoint("TOPLEFT", main, "TOPLEFT", 0, -y)
        moreX = zone.btn:GetWidth() + SP.s
        -- Side by side if both fit, else More vendors here on the line below.
        if moreX + zone.more:GetWidth() > colW then moreX, moreY = 0, y + btnH + SP.s end
    end
    zone.more:SetPoint("TOPLEFT", main, "TOPLEFT", moreX, -moreY)
    y = y + 2 * btnH + SP.s + SP.xs
    local ledeText = L["Decor this character can buy or earn today, best first."]
    if select(2, D.ReadState()) then ledeText = ledeText .. DOT .. L["Collection not refreshed this session"] end
    lede:SetText(ledeText)
    local ledeH = W.TextHeight("body", ledeText, colW)
    Put(lede, 0, y, colW, ledeH)
    y = y + ledeH + SP.xs
    local seeText = L["See all you can get now (%d)"]
    seeAll:SetText(seeText:format(9999))
    seeAll:Fit()
    local seeW = seeAll:GetWidth()
    seeAll:SetText(seeText:format(fill and fill.count or 0))
    seeAll:Fit()
    seeAll:SetWidth(math.min(math.max(seeW, seeAll:GetWidth()), colW))
    seeAll:ClearAllPoints()
    seeAll:SetPoint("TOPLEFT", main, "TOPLEFT", 0, -y)
    seeAll:SetShown(fill ~= nil and fill.count > 0)
    y = y + seeAll:GetHeight()
    -- The quest column's header sits level with the left one's.
    Put(qtitle, rightX, 0, colW, titleH)
    local qledeH = W.TextHeight("body", QLEDE, colW)
    Put(qlede, rightX, titleH + SP.m, colW, qledeH)
    at = math.max(y, titleH + SP.m + qledeH) + SP.s
    local saved = B.Saved()
    if tipForced or (saved and not saved.tipSeen) then
        local tipH = W.TextHeight("body", tip.text:GetText(), pageW - (SP.m + SP.xl + SP.s)) + 2 * SP.s
        Put(tip, 0, at, nil, tipH)
        at = at + tipH + SP.s
    end
    local top = at
    local list = {}
    if fill then
        if not kept then
            -- A name only breaks ties, or lets a "not yet" row in: the rows already picked keep their places and
            -- the new picks take the free ones.
            if pickedWalk ~= CG.Walk() or pickedGen ~= CG.VerdictGen() then
                picked, pickedWalk, pickedGen = {}, CG.Walk(), CG.VerdictGen()
            end
            local taken = {}
            for _, p in ipairs(picked) do taken[p.e] = true end
            for _, e in ipairs(fill.rows) do
                if #picked < 3 and not taken[e] then picked[#picked + 1] = { e = e } end
            end
            for _, c in ipairs(fill.notYet) do
                if #picked < 3 and not taken[c.entry] then picked[#picked + 1] = { e = c.entry, c = c } end
            end
            for i, p in ipairs(picked) do list[i] = p.c and NextData(p.c) or CanData(p.e) end
            last.rows = list
            if fill.count == 0 then last.who = Facts.OtherFaction(CG.MissingFactions()) end
        end
        list = last.rows
        if fill.allCollected then
            at = DrawEmpty("nothingMissing", { arg = last.total }, false, at, colW)
        elseif fill.count == 0 then
            local who = last.who
            at = DrawEmpty("nothingNow", { arg = who, text = not who
                    and L["Everything you're missing needs a reputation, achievement or quest first, or is sold only during an event."] or nil,
                onMissing = function() B.Go({ kind = "catalog", key = "all", seed = { filters = { notCollected = true } } }) end },
                true, at, colW)
        end
    elseif state == "notRead" then
        at = DrawEmpty("notRead", nil, false, at, colW)
    else
        -- Reading: three rows shaped as the ready ones, the first saying so.
        for i = 1, 3 do list[i] = { name = i == 1 and L["Reading your collection"] or "" } end
    end
    -- Each column shows only the rows that fit above the strip: the page never scrolls for them.
    local height = 2 * R.pad + 2 * R.gap + 2 * W.TextHeight("subheader") + rows[1].wp:GetHeight() + W.TextHeight("subheader")
    scroll.drawnH = scroll:GetHeight()
    local fit = math.floor((scroll.drawnH + SP.s - at) / (height + SP.s))
    for i = 1, math.min(#list, fit) do
        SetRow(rows[i], list[i], colW)
        Put(rows[i], 0, at, colW, height)
        at = at + height + SP.s
    end

    -- The quest column: its rows, then the all-done or empty line when it fits, which drops first.
    local quests, allDone = {}, true
    for _, m in ipairs(HA.DecorQuests and HA.DecorQuests:Rows() or {}) do
        if NAMES[m.key] and LINES[m.key] then
            quests[#quests + 1] = m
            allDone = allDone and m.state == "done"
        end
    end
    local atQ, n = top, 0
    for i, m in ipairs(quests) do
        qrows[i] = qrows[i] or BuildQuestRow(main)
        local h = SetQuest(qrows[i], m, state == "ready", colW)
        if atQ + h > scroll.drawnH then break end
        Put(qrows[i], rightX, atQ, colW, h)
        atQ, n = atQ + h + SP.s, i
    end
    local line = (#quests == 0 and L["No decor quests to show right now."])
        or (allDone and n == #quests and L["All of today's decor quests are done. New ones at the next reset."])
    if line then
        local noteH = W.TextHeight("body", line, colW)
        if atQ + noteH <= scroll.drawnH then
            note:SetText(line)
            Put(note, rightX, atQ, colW, noteH)
            atQ = atQ + noteH + SP.s
        end
    end
    main:SetHeight(math.max(math.max(at, atQ) - SP.s, 1))
end

function Page:Show(route)
    if route.seed and route.seed.showTip then tipForced = true end
    Page.Draw()
end

function Page:Save() end

function Page:Hide()
    B.Window.SetStrip(nil)
    for _, r in ipairs(rows) do B.HideTooltipFor(r) end
    for _, r in ipairs(qrows) do B.HideTooltipFor(r) B.HideTooltipFor(r.hit) end
end

Page.Refresh = Page.Draw

function Page:SetCombat() end

B.RegisterPage("overview", Page)
