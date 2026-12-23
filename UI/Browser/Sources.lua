-- Sources and vendor routes share a page. The vendor card sits beside the list or covers it on narrow screens.
-- Facts.SourceKey identifies each source.
local _, HA = ...

local B = HA.DecorBrowser
local L, S, W = HA.L, B.Style, B.Widgets
local D, CG, Facts = B.Data, B.CanGet, B.Facts
local SP, K, LO = S.space, S.color, S.layout
local Vis = B.Vis

local function MapName(mapID)
    return mapID and HA.VendorFilter.GetMapName(mapID)
end

local KIND = {
    vendors = { L["Vendor"] },
    achievements = { L["Achievement"], function(d)
        return { title = d.achievementName, sub = d.category or L["Achievement"], group = d.category or L["Other"],
            achievementID = d.achievementID }
    end },
    quests = { L["Quest"], function(d)
        local where = MapName(HA.SourceManager:GetQuestMap(d.questID))
        return { title = d.questName, sub = where or L["Location unknown"], where = where, questID = d.questID,
            questIDs = d.questIDs }
    end },
    professions = { L["Profession"], function(d)
        return { title = d.recipeName, sub = d.skillTier or d.profession, group = d.profession, tier = d.skillTier,
            spellID = d.spellID,
            line = d.skillLevel and L["Requires %s"]:format(("%s (%d)"):format(d.skillTier or d.profession, d.skillLevel)) or nil }
    end },
    drops = { L["Drop"], function(d) return { sub = d.zone, drop = d } end },
    events = { L["Event"], function(d) return { title = d.event, sub = L["Holiday event"], namesKind = true } end },
    shop = { L["Shop"], function() return { sub = L["Shop"] } end },
    talebound = { L["Talebound"], function() return { sub = L["Talebound"] } end },
}
local TYPES = CG.SOURCE_KEYS
local LINK = Facts.LINK

local Page = {}
local st = { type = "achievements" }
local now, wide = nil, false
local head, list, empty, torn, asked, cs, static, staticGen, vend, vendVer, collapse, expand
local well, shown, vid, stall
local Vend, V = {}, {}
local P, colNow, slide
local colW, cover = S.nav.width, false
local PORTRAIT, DOT, FRAME = S.card.portrait, S.card.mark, S.card.frame
local FLOOR, GAP, LIFT = 2 * S.ware.size + S.ware.gap, SP.s, 20
-- The card's text and scroll frame sit INSET in from its well. The close button sits XPAD in from the well's
-- corner; the head leaves XRES for the part of it that is over the text, and the card's scroll bar starts below it.
local INSET, XSIZE, XPAD, XRES = LO.wellPad, S.card.close, S.card.closePad, S.card.reserve
local GLYPH = 14

-- Beside an open card the list narrows to names and what can be got now; under a covering card it keeps its rows.
local function Narrow()
    return vid ~= nil and not cover
end

local Live = D.EventActive

local conts = {}
local function Continent(mapID)
    local id = mapID and HA.MapPinProvider.ContinentOf(mapID)
    if id and conts[id] == nil then conts[id] = MapName(id) or false end
    return id and conts[id] or nil
end

-- Rebuilt on the next read after the source data changes.
local function Statics()
    if static and staticGen == CG.SourcesGen() then return static end
    static, staticGen = {}, CG.SourcesGen()
    for _, t in ipairs(TYPES) do
        local bucket, kind = { by = {} }, KIND[t]
        static[t] = bucket
        for itemID, d in pairs(HA.SourceManager:GetSourceTable(t) or {}) do
            local key = type(d) == "table" and type(itemID) == "number" and Facts.SourceKey(t, d, itemID)
            if key then
                local s = bucket.by[key]
                if not s then
                    s = kind[2](d)
                    s.key, s.type, s.items, s.title = key, t, {}, s.title or L["Unknown"]
                    bucket.by[key], bucket[#bucket + 1] = s, s
                end
                s.items[#s.items + 1] = itemID
            end
        end
    end
    return static
end

-- Cache wares by vendor, never by stall.
local function VendorEntry(v)
    v = HA.VendorData:GetUsableSpot(v)
    local version = D.MemoVersion()
    if vendVer ~= version then vend, vendVer = {}, version end
    local key = Facts.SourceKey("vendors", v)
    local s = vend[key]
    if not s then
        s = { key = key, type = "vendors", vendor = v, title = v.name or L["Unknown"], items = D.VendorWares(v),
            sub = HA.VendorPlaceText(v) or "" }
        vend[key] = s
    end
    return s
end

local maps
local function VendorList(home)
    local out, all = {}, D.ListedVendors()
    maps = HA.VendorFilter.GetVendorMaps(all, maps)
    for _, v in ipairs(all) do
        if not home or D.VendorHome(v) == home then
            for i, a in ipairs(maps[v.npcID]) do
                out[#out + 1] = setmetatable({
                    mapID = a.mapID, zone = a.zone, again = i > 1, spot = a.spot,
                }, { __index = VendorEntry(v) })
            end
        end
    end
    return out
end

-- A decor item's name, which may not have loaded yet.
local function DecorName(id)
    local e = CG.Entry(id)
    return D.ItemName(id, e and e.info or D.CatalogInfo(id, B.State.catalogMemo)) or L["Item %d"]:format(id)
end

-- Titles that can arrive after the list was built: a shop item's, vendor's or drop group's name.
-- A vendor row sorts by st, the name its list is ordered by.
local function Retitle(s)
    if s.type == "shop" or s.type == "talebound" then s.title = DecorName(s.items[1])
    elseif s.vendor then s.title, s.st = HA.VendorData:GetVendorName(s.vendor), HA.VendorData:GetVendorOrderName(s.vendor)
    elseif s.drop then s.title = HA.SourceManager:GetDropGroupName(s.drop) end
end

-- What starts a quest, in words: an item is used, an object is named, and a creature is named in the player's
-- language when the client has it, else by the shipped English name.
local function StartWords(g)
    if g.kind == "item" then return L["Use %s"]:format(D.ItemName(g.id) or L["Item %d"]:format(g.id)) end
    return g.kind == "object" and g.name or HA.VendorData:GetNpcName(g.id, g.name) or g.name
end

-- A list row is a stub until anything but its kind, key, item, source and height is read: the list describes only
-- the rows it draws. Its marks (selected, narrow) are its own, never read through.
local Describe = {}
local MARKS = { selected = true, narrow = true }
local LAZY = { __index = function(d, k)
    if MARKS[k] then return nil end
    local full = rawget(d, "full")
    if not full then
        full = Describe[rawget(d, "kind")](d)
        rawset(d, "full", full)
    end
    return full[k]
end }

local function Lazy(d)
    return setmetatable(d, LAZY)
end

-- One row per decor item of a quest. The giver's name is read when a row draws.
function Describe.quest(d)
    local s, q, id = d.src, d.q, d.itemID
    local e = CG.Entry(id)
    local info = e and e.info
    local giver, at = q.giver, q.at
    return {
        name = DecorName(id), quality = info and info.quality or C_Item.GetItemQualityByID(id),
        icon = D.ItemIcon(id), state = B.ItemState(id), quest = s.title, where = q.where,
        start = giver and function() return StartWords(giver) end or nil,
        onQuest = function() B.Go({ kind = "source", key = "quests", id = s.key }) end,
        onQuestTip = function(owner) B.ShowLinkTooltip(owner, LINK.quests(s)) end,
        onMap = at and function()
            HA.Waypoints:Set(at.mapID, at.x, at.y, { title = s.title })
        end or nil,
    }
end

local function QuestRows(s, data)
    local SM = HA.SourceManager
    local at = SM:GetTreasureSpot(s.questID) or SM:GetQuestStart(s.questID)
    local where = at and s.where and s.where .. " " .. HA.Waypoints:FormatCoords(at.x, at.y) or s.sub
    if s.line then where = L["%s · %s"]:format(s.line, where) end
    local q = { giver = SM:GetQuestStarter(s.questID), at = at, where = where }
    table.sort(s.pick)
    for _, id in ipairs(s.pick) do
        data[#data + 1] = Lazy({ kind = "quest", key = s.key, itemID = id, src = s, q = q })
    end
end

-- Total decor, collected and can get (counts nil until known).
local function Stats(s)
    local total = #s.items
    if cs ~= "ready" then return total end
    local v, can, got = s.vendor, 0
    if v then
        local n
        got, n = D.VendorCounts(v, asked)
        -- A holiday vendor's count is warmed on its own, so it leaves the ask for the others.
        if n ~= nil then total = n elseif D.HolidayActive(v) == nil then asked = true end
    else
        got, total = 0, 0
        for _, id in ipairs(s.items) do
            local e = CG.Entry(id)
            local own = e and e.own == "owned"
            if not HA.CatalogStore:LeftOutReason(id, nil, own) then
                total = total + 1
                if own then got = got + 1 elseif e and e.verdict == "can" then can = can + 1 end
            end
        end
    end
    return total, got, can
end

-- Whether an achievement or quest is done (nil when the game gives no answer), and whether only the account has it.
local function Done(s)
    if s.type == "achievements" then
        local r = HA.SourceManager:GetCompletionStatus(s.items[1], "achievement", s)
        return r and r.met, r and r.account
    end
    if s.type == "quests" then return HA.SourceManager:GetQuestDone(s.questID, s.questIDs) end
end

local function Words(done, acct)
    if done == nil then return nil end
    if not done then return L["Incomplete"] end
    return acct and L["%s · %s"]:format(L["Completed"], L["Account"]) or L["Completed"]
end

-- A source other than a vendor or a drop whose decor is all left out of the counts gets no row.
local function AllLeftOut(s)
    return cs == "ready" and not s.vendor and s.type ~= "drops" and s.items[1] ~= nil and Stats(s) == 0
end

-- A drop group's wares as the shared description takes them, sorted by item.
local function DropRecords(s)
    if not s.records then
        local out = {}
        for i, id in ipairs(s.items) do out[i] = { itemID = id } end
        table.sort(out, function(a, b) return a.itemID < b.itemID end)
        s.records = out
    end
    return s.records
end

-- All Vendors uses the published count. Subtract a counted ware only if every listed offer is hidden.
local function Head(t, entries)
    local w = cs == "ready" and CG.Walk()
    local p = w and w.progress.src[t]
    if not p then return L["Counting…"] end
    local total = p.total
    if t == "vendors" and B.State.hideLocked then
        local hidden = {}
        for _, s in ipairs(entries) do
            if not s.again then
                for _, id in ipairs(s.items) do
                    local e = CG.Entry(id, true)
                    -- Only the walk sets excluded. Extra wares outside it never enter this total.
                    if e and e.knownLocked and e.excluded == false and e.src.vendors then
                        hidden[id] = hidden[id] ~= false and e.knownLocked[s.vendor.npcID] or false
                    end
                end
            end
        end
        for _, hide in pairs(hidden) do if hide then total = total - 1 end end
    end
    return L["Collected: %d/%d"]:format(p.owned, total)
end

-- An expansion counts its own distinct wares, including rows hidden by Hide Collected.
local function ExpansionHead(vendors)
    if cs ~= "ready" then return L["Counting…"] end
    local seen, owned, total = {}, 0, 0
    local filter = B.State.hideLocked
    for _, s in ipairs(vendors) do
        for _, id in ipairs(s.items) do
            if not seen[id] then
                local e = CG.Entry(id)
                if not filter or not CG.Locked(id, s.vendor) then
                    seen[id], total = true, total + 1
                    if e and e.own == "owned" then owned = owned + 1 end
                end
            end
        end
    end
    return L["Collected: %d/%d"]:format(owned, total)
end

local Rows

local function Selected(s)
    return vid and s.key == vid and (stall and s.mapID == stall.mapID or not stall and not s.again) or nil
end

local function RowData(s)
    local BC, v = HA.BadgeCalculation, s.vendor
    local drops = s.type == "drops"
    local oneLine = s.type ~= "vendors" and not drops
    local state, arg, right, color
    if v or drops then
        -- Warm cold counts here; the description only peeks.
        if v then Stats(s) end
        local r = BC:DescribeRow(v and { vendor = v } or { records = DropRecords(s), kind = "drops" },
            { peek = v and (cs == "ready" or "unread") or nil, readState = CG.Checking() and "counting" or nil })
        state, arg, right, color = r.state, r.stateArg, r.countText, r.countColor
        if v and B.State.hideLocked and cs == "ready" and not r.empty then
            local n = 0
            for _, id in ipairs(s.items) do if CG.Locked(id, v) then n = n + 1 end end
            if n > 0 then
                right = r.cold and L["%d decor"]:format(r.total - n)
                    or BC.FormatCountText(r.collected, r.total - n, math.max(0, r.locked - n))
            end
        end
    else
        local total, got, can = Stats(s)
        if s.type == "events" and not Live(s.key) then state = "idle"
        elseif cs == "counting" then state = "counting"
        elseif CG.HiddenBy({ items = s.items }) == "collected" then state = "allDone"
        elseif can and can > 0 then state, arg = "some", can
        elseif s.type == "events" then state = "live" end
        right = total == 0 and L["No decor"] or got and BC.FormatCountText(got, total, 0) or L["%d decor"]:format(total)
        color = total == 0 and BC.COUNT_COLORS.words or BC.COUNT_COLORS.number
    end
    return {
        kind = "row", key = s.key, name = v and HA.VendorData:GetVendorName(v) or s.title, line2 = not oneLine and s.sub or s.where or s.line, noTile = true, state = state, arg = arg,
        iconsOf = oneLine and function() return Rows(s, true) end or nil,
        selected = Selected(s), narrow = Narrow() or nil,
        right = right, rightColor = color,
        onClick = function()
            if not v then B.Go({ kind = "source", key = s.type, id = s.key })
            elseif Selected(s) then Page:CloseCard()
            else B.Go({ kind = "vendor", id = s.key, seller = s.spot, list = { kind = now.kind, key = now.key } }) end
        end,
        onEnter = LINK[s.type] and function(self) B.ShowLinkTooltip(self, LINK[s.type](s)) end or nil,
    }
end

function Describe.row(d)
    return RowData(d.src)
end

-- Stub heights need only the line count.
local function SourceRow(s)
    local oneLine = s.type ~= "vendors" and s.type ~= "drops"
    return Lazy({ kind = "row", key = s.key, src = s, iconRow = oneLine and not (s.where or s.line),
        selected = Selected(s), narrow = Narrow() or nil })
end

-- Search vendor rows open over all vendors; warm a missing count once per draw.
function B.VendorRow(v, fill)
    cs = D.ReadState()
    if fill then asked = false end
    local d = RowData(VendorEntry(v))
    d.selected, d.narrow = nil, nil
    d.onClick = function() B.Go({ kind = "vendor", id = d.key, list = { kind = "allVendors" } }) end
    return d
end

-- Quests: expansion of the continent the quest's spot is on, then the zone the spot is in; the unlocated quests last.
-- A map with no continent above it takes the continent of the quest's turn-in. A quest whose zone row names an
-- expansion lists directly under that expansion, with no zone group, whatever map it shows.
local function QuestGroup(s)
    if not s.qo then
        local mapID = HA.SourceManager:GetQuestMap(s.questID)
        local zoneRow = HA.SourceManager:GetQuestZone(s.questID)
        local rowExp = zoneRow and zoneRow.expansion
        if rowExp and D.ExpansionRank(rowExp) then
            s.qt, s.qo = D.ExpansionLabel(rowExp), D.ExpansionRank(rowExp)
        elseif not mapID then
            s.qt, s.qo = L["Location unknown"], 2e6
        else
            local continent = HA.MapPinProvider.ContinentOf(mapID) or zoneRow and zoneRow.turnIn
            local exp = HA.Constants.ContinentToExpansion[continent]
            local zone = HA.MapPinProvider.ZoneOnlyOf(mapID)
            s.qt, s.qo, s.qg = exp and D.ExpansionLabel(exp) or L["Other"], exp and D.ExpansionRank(exp) or 1e6,
                zone and MapName(zone)
        end
    end
    return s.qt, s.qo, s.qg
end

local function TierRank(tier)
    local tiers = HA.Constants.PROFESSION_TIERS
    for i, name in ipairs(tiers) do
        if tier:sub(1, #name) == name then return i end
    end
    return #tiers + 1
end

-- Vendors group by expansion (all vendors only) and zone, a vendor with no zone last; events by whether they run;
-- achievements by Blizzard's category and subcategory, quests by expansion and zone, professions by skill tier,
-- oldest first. s.top is the plain header over s.g, the folding one.
local function Place(s, order)
    s.o, s.g, s.late, s.top, s.p = 0, nil, nil, nil, nil
    local v, t = s.vendor, s.type
    if v then
        local zone = s.zone or select(2, Facts.Place(v))
        s.e, s.g, s.late = D.VendorHome(v), zone or L["Location unknown"], zone == nil
        s.o = order and order[s.e] or 0
    elseif t == "events" then
        s.o = Live(s.key) and 0 or 1
    elseif t == "achievements" then
        local c = HA.SourceManager:GetAchievementCategoryPath(s.achievementID)
        if c then s.top, s.o, s.g, s.p = c[1], c[2], c[3], c[4] else s.top, s.o = s.group, 1e7 end
    elseif t == "quests" then
        s.top, s.o, s.g = QuestGroup(s)
    elseif t == "professions" then
        s.top, s.o = s.group, s.group == "Miscellaneous" and 1 or 0
        if s.tier then
            local tail = " " .. s.group
            s.g = s.tier:sub(-#tail) == tail and s.tier:sub(1, -#tail - 1) or s.tier
            s.p = s.tier == "Junkyard Tinkering" and #HA.Constants.PROFESSION_TIERS + 2 or TierRank(s.tier)
        end
    end
end

-- nil for equal names; otherwise names in list order (HA.CompareNames).
local function Lt(x, y)
    if x == y then return nil end
    local c = HA.CompareNames(x, y)
    if c ~= 0 then return c < 0 end
    return x < y
end

local function Before(a, b)
    if a.o ~= b.o then return a.o < b.o end
    if a.late ~= b.late then return b.late == true end
    local pa, pb = a.p or 0, b.p or 0
    local lt = Lt(a.top or "", b.top or "")
    if lt ~= nil then return lt end
    if pa ~= pb then return pa < pb end
    lt = Lt(a.g or "", b.g or "")
    if lt ~= nil then return lt end
    local c = HA.CompareNames(a.st or a.title, b.st or b.title)
    if c ~= 0 then return c < 0 end
    return tostring(a.key) < tostring(b.key)
end

local function Extent(d)
    if d.kind == "quest" then return W.QuestRowHeight() end
    if d.kind == "header" then
        return W.HeaderExtent(d, list.box:GetWidth() - (d.fold and GLYPH + SP.xs or 0)
            - (d.count and W.TextWidth("body", d.count) + SP.s or 0))
    end
    if d.kind == "foot" then
        local w = list.box:GetWidth()
        return d.text and W.TextHeight("body", d.text, w - 2 * SP.s) + W.TextHeight("body") + 3 * SP.s
            or W.FooterHeight(d, w)
    end
    return rawget(d, "iconRow") and W.IconRowHeight() or W.RowHeight()
end

local footKind = {
    frameType = "HomesteadDecorBrowserFooter",
    build = W.footerKind.build,
    init = function(f, d)
        f.link:SetShown(not d.text)
        if d.text then f.text:SetText(d.text) else W.footerKind.init(f, d) end
    end,
}

-- Clear both filters.
function B.ShowHidden()
    B.Window.hideNA:SetChecked(false)
    B.Window.hideLocked:SetChecked(false)
    if B.State.hideLocked then
        B.State.hideNA = false
        B.Save("hideNA", false)
        B.SetHideLocked(false)
    else B.SetHideNA(false) end
end
local ShowHidden = B.ShowHidden

-- Folds preserve list counts.
local folded, keys = {}, {}
local TOPS = { achievements = true, quests = true, professions = true }

-- Shop and Talebound share Catalog tiles and clicks.
local tiles, shopNote

local function ShopTile(s)
    local id = s.items[1]
    local e = CG.Entry(id)
    local info = e and e.info
    local state, arg = B.ItemState(id)
    return { itemID = id, name = s.title, quality = info and info.quality or C_Item.GetItemQualityByID(id),
        icon = D.ItemIcon(id), state = state, arg = arg, bonus = e and e.bonus,
        copies = select(2, D.IconData(id, true, B.State.catalogMemo)) }
end

-- Hidden-items line above tiles.
local function PaintShopNote(note)
    shopNote:SetShown(note ~= nil)
    shopNote:SetHeight(note and W.FooterHeight(note, math.max(shopNote:GetWidth(), 1)) or 1)
    if note then W.footerKind.init(shopNote, note) end
end

-- Keep the scroll offset for Alt+Z.
local closedAt, populated

local function ReleaseRows()
    if populated == tiles then tiles:Clear() else list:SetData({}) end
    populated = nil
end

local function BuildList(keep, zone)
    asked, cs = false, D.ReadState()
    local t = wide and "vendors" or st.type
    -- The player's seeded zone includes its child maps.
    local here = zone and Facts.Here()
    local nearby = here and here.zone == zone and here.maps or nil
    local entries, order
    if wide then
        entries = VendorList(now.kind == "vendors" and now.key or nil)
        if now.kind == "allVendors" then
            order = {}
            for i, e in ipairs(D.Expansions()) do order[e] = i end
        end
    else
        entries = Statics()[t]
    end
    local title = wide and now.kind == "vendors" and ExpansionHead(entries)
    local out, live, grid = {}, false, t == "shop" or t == "talebound"
    local hidden, seen = { kind = "foot", hidden = 0, collected = 0, faction = 0, locked = 0, onShow = ShowHidden }, {}
    for _, s in ipairs(entries) do
        Retitle(s)
        live = live or (t == "events" and Live(s.key))
        local v = s.vendor
        if t == "quests" then
            -- Each decor item is its own row, hidden on its own.
            s.pick = {}
            for _, id in ipairs(s.items) do
                local why = CG.FilteredBy(id)
                if why then
                    hidden.hidden = hidden.hidden + 1
                    hidden[why] = hidden[why] + 1
                    local f = why == "faction" and (CG.FactionLabel(id) or "")
                    if f then seen[f] = (seen[f] or 0) + 1 end
                else
                    s.pick[#s.pick + 1] = id
                end
            end
            if #s.pick > 0 then
                out[#out + 1] = s
                Place(s, order)
            end
        elseif grid or not AllLeftOut(s) then
            local why = CG.FilteredBy({ vendor = v, items = s.items })
            if why and not s.again then
                hidden.hidden = hidden.hidden + 1
                hidden[why] = hidden[why] + 1
                if why == "faction" then
                    local label = v and HA.BadgeCalculation:FactionLabel(v) or ""
                    seen[label] = (seen[label] or 0) + 1
                end
            elseif not why then
                out[#out + 1] = s
                Place(s, order)
            end
        end
    end
    hidden.parts = Facts.FactionParts(seen)
    table.sort(out, Before)
    local data, group, expansion, headAt, zoneAt, openAt, shut, topShut = {}, nil, nil, nil, nil, nil, nil, nil
    local tops = not wide and TOPS[t]
    local fold = wide or tops
    -- Plain/folding header keys.
    local function KeysOf(s)
        local tk = order and tostring(s.e) or tops and t .. "\1" .. s.top or nil
        return tk, s.g and (wide and tostring(s.e) .. "\1" .. s.g or tops and tk .. "\1" .. s.g) or nil
    end
    -- Count achievement and quest states per header.
    local have, got = {}, {}
    local function Tally(k, done)
        if k then have[k], got[k] = (have[k] or 0) + 1, (got[k] or 0) + (done and 1 or 0) end
    end
    if tops and t ~= "professions" then
        for _, s in ipairs(out) do
            local done, acct = Done(s)
            s.line = Words(done, acct)
            if done ~= nil then
                local tk, sk = KeysOf(s)
                Tally(tk, done)
                Tally(sk, done)
            end
        end
    end
    local function Count(k)
        return have[k] and L["Completed: %d/%d"]:format(got[k], have[k]) or nil
    end
    local function Near(s)
        local at = s.vendor and (s.mapID or Facts.Place(s.vendor))
        return at and (nearby and nearby[at] or HA.MapPinProvider.ZoneOf(at) == zone)
    end
    if zone and fold then
        for _, s in ipairs(out) do
            if Near(s) then
                local tk, sk = KeysOf(s)
                folded[tk or false], folded[sk or false] = nil, nil
                break
            end
        end
    end
    if t == "events" and not live then
        data[1] = { kind = "foot", text = L["No events active right now. Event decor is sold only while its event runs."] }
    end
    keys = {}
    local canShut = false
    for _, s in ipairs(out) do
        local top = order and s.e or tops and s.top
        local tk, sk = KeysOf(s)
        if top and top ~= expansion then
            expansion, group, shut = top, nil, nil
            topShut = fold and folded[tk]
            keys[tk] = true
            canShut = canShut or (fold and not topShut)
            data[#data + 1] = { kind = "header", text = order and D.ExpansionLabel(top) or top, top = true, zone = tk,
                big = (order or t == "quests") and true or nil, fold = fold or nil, folded = topShut, count = Count(tk) }
        end
        if s.g and s.g ~= group then
            group = s.g
            keys[sk] = true
            shut = fold and folded[sk]
            if not topShut then
                data[#data + 1] = { kind = "header", text = group, nested = (order or tops) and true or nil, zone = sk,
                    fold = fold or nil, folded = shut, count = Count(sk) }
                headAt = #data
                canShut = canShut or (fold and not shut)
            end
        end
        if zone and not zoneAt and Near(s) then zoneAt = headAt end
        if not (shut or topShut) and not grid then
            if t == "quests" then QuestRows(s, data) else data[#data + 1] = SourceRow(s) end
            if Selected(s) then openAt = #data end
        end
    end
    local canOpen = false
    for k in pairs(keys) do canOpen = canOpen or folded[k] ~= nil end
    local note = hidden.hidden > 0 and hidden or nil
    if note and #out > 0 and not grid then data[#data + 1] = note end
    -- Switching boxes retires the old provider.
    local nextBox = #out > 0 and (grid and tiles or list) or nil
    if populated and populated ~= nextBox then ReleaseRows() end
    populated = nextBox
    shown = grid and out or data
    list:SetShown(#out > 0 and not grid)
    tiles:SetShown(#out > 0 and grid)
    PaintShopNote(grid and #out > 0 and note or nil)
    if populated then
        empty:Hide()
        populated:SetData(shown, keep)
        if keep and closedAt then populated.box:ScrollToOffset(closedAt, true) end
    else
        local text = L["Nothing to show here."]
        empty:Set("noResults", {
            title = L["No results"], text = note and text .. " " .. W.FooterText(note) or text, onShow = note and ShowHidden,
        })
    end
    closedAt = nil
    collapse:SetShown((wide or tops) and true or false)
    expand:SetShown(collapse:IsShown())
    collapse:SetEnabled(fold and canShut and true or false)
    expand:SetEnabled(fold and canOpen and true or false)
    head:SetHeight(W.TextHeight("body") + SP.s)
    head:SetText(title or Head(t, entries))
    return zoneAt, openAt
end

-- Fold only this list's groups.
local function FoldAll(on)
    for k in pairs(keys) do folded[k] = on or nil end
    BuildList(true)
end

-- Resize rows and light the selected card without rebuilding.
local function Scroller()
    return not wide and (st.type == "shop" or st.type == "talebound") and tiles or list
end

local function Mark()
    local narrow = Narrow()
    for _, d in ipairs(shown) do
        if d.kind == "row" then d.selected, d.narrow = Selected(d.src), narrow or nil end
    end
    W.RepaintRows(list)
end

-- Fold header: nested ones (vendor zones, achievement subcategories, quest zones, profession tiers)
-- are a wood plank, top ones a rule. A Frame pools apart from rows.
local headerKind = {
    frameType = "Frame",
    build = function(f)
        f.sign = {}
        for i, atlas in ipairs(S.atlas.sign) do
            f.sign[i] = f:CreateTexture(nil, "BACKGROUND")
            f.sign[i]:SetAtlas(atlas)
        end
        f.sign[2]:SetPoint("TOPLEFT", f.sign[1], "TOPRIGHT")
        f.sign[2]:SetPoint("BOTTOMRIGHT", f.sign[3], "BOTTOMLEFT")
        f.sign[3]:SetPoint("TOPRIGHT")
        f.line = CreateFrame("Frame", nil, f)
        f.line:SetAllPoints()
        Vis.Chrome.Hairline(f.line, K.rule, 0.35)
        f.fold = f:CreateTexture(nil, "OVERLAY")
        f.fold:SetSize(GLYPH, GLYPH)
        f.text = S.Text(f, "bodyGold", "OVERLAY")
        f.count = S.Text(f, "body", "OVERLAY")
        f.count:SetPoint("RIGHT", -SP.s, 0)
        f.count:SetTextColor(unpack(K.body))
        f.count:SetWordWrap(false)
        f.text:SetJustifyH("LEFT")
        f.text:SetWordWrap(true)
        f:SetScript("OnMouseUp", function(self, button)
            if button ~= "LeftButton" then return end
            folded[self.zone] = not folded[self.zone] or nil
            BuildList(true)
        end)
    end,
    init = function(f, d)
        local x = d.nested and SP.s + SP.m or SP.s
        local h, art = Extent(d), d.zone and not d.top and C_Texture.GetAtlasInfo(S.atlas.sign[1]) or nil
        local cap = art and C_Texture.GetAtlasInfo(S.atlas.sign[3])
        f.zone = d.fold and d.zone
        f:EnableMouse(f.zone ~= nil)
        f.line:SetShown(not cap)
        for _, t in ipairs(f.sign) do t:SetShown(cap ~= nil) end
        if cap then
            f.sign[1]:SetPoint("TOPLEFT", x - SP.s, 0)
            f.sign[1]:SetSize(art.width * h / art.height, h)
            f.sign[3]:SetSize(cap.width * h / cap.height, h)
        end
        f.fold:SetShown(f.zone ~= nil)
        f.fold:SetPoint("LEFT", x, 0)
        if f.zone then f.fold:SetAtlas(d.folded and S.atlas.expand or S.atlas.collapse) end
        f.count:SetShown(d.count ~= nil)
        f.count:SetText(d.count or "")
        f.text:SetPoint("RIGHT", -(SP.s + (d.count and W.TextWidth("body", d.count) + SP.s or 0)), 0)
        f.text:SetPoint("LEFT", f.zone and x + GLYPH + SP.xs or x, 0)
        f.text:SetFontObject(S.font[d.big and "subheader" or "bodyGold"])
        f.text:SetTextColor(unpack(cap and K.body or K.gold))
        f.text:SetText(d.text)
    end,
}

-- Card text width excludes list, well and gutter.
local function BodyWidth()
    return P:GetWidth() - (cover and 0 or colW + SP.xs) - FRAME
end

local function CardWidth()
    return P:GetWidth() - (colNow > 0 and colNow + SP.xs or 0)
end

-- Reads the mode from the page's width; false while it has none, when the draw is owed.
local function Layout()
    local room = P:GetWidth()
    if room <= 0 then return false end
    colW, cover = W.Split(room)
    return true
end

-- Places the list and the card for the mode.
local function Arrange()
    local narrow = Narrow()
    colNow = narrow and colW or 0
    well:ClearAllPoints()
    well:SetPoint("TOPLEFT")
    if narrow then
        well:SetPoint("BOTTOMLEFT")
        well:SetWidth(colW)
    else
        well:SetPoint("BOTTOMRIGHT")
    end
    V.clip:ClearAllPoints()
    if narrow then V.clip:SetPoint("TOPLEFT", well, "TOPRIGHT", SP.xs, 0) else V.clip:SetPoint("TOPLEFT") end
    V.clip:SetPoint("BOTTOMRIGHT", 0, -1)
    V.clip:SetShown(vid ~= nil)
    if vid == nil then
        slide = false
        B.Window.StopSlide(V.well)
    end
end

-- Rebuild existing rows at the new width to refresh extents, retaining scroll. A box without data cannot rebuild.
local function Fit()
    local was = colNow
    Arrange()
    Mark()
    if colNow ~= was and list.box:HasDataProvider() then list.box:Rebuild(ScrollBoxConstants.RetainScrollPosition) end
end

local function Para(fs, role, text)
    fs:SetShown(text and true or false)
    if text then
        fs:SetFontObject(S.font[role])
        fs:SetText(text)
    end
end

local function Line(fs, role, text, w)
    Para(fs, role, text)
    if text then fs:SetSize(w, W.TextHeight(role, text, w)) end
end

-- Marks for left-out wares.
local LEFT_OUT = { { "promotion", L["Promotion"] }, { "unknown", L["Collection unknown"] } }

local function FilterRows(rows, vendor)
    if not B.State.hideLocked then return rows, 0 end
    local visible = {}
    for _, r in ipairs(rows) do
        if r.mark or not CG.Locked(r.itemID, vendor) then visible[#visible + 1] = r end
    end
    return visible, #rows - #visible
end

function Rows(s, cells)
    local v, rows, learned = s.vendor, {}, false
    for _, itemID in ipairs(s.items) do
        local e, fresh = CG.Entry(itemID)
        if v and fresh and e.knownLocked then learned = true end
        local info = e and e.info
        local state, arg
        if v then state, arg = B.CardState(itemID, v) else state, arg = B.ItemState(itemID) end
        rows[#rows + 1] = {
            kind = "row", name = D.ItemName(itemID, info) or L["Item %d"]:format(itemID),
            rank = state == "can" and 1 or state == "owned" and 3 or 2,
            quality = info and info.quality or C_Item.GetItemQualityByID(itemID), icon = D.ItemIcon(itemID),
            itemID = itemID, npcID = v and v.npcID, state = state, arg = arg, right = v and not cells and D.Price(itemID, v),
            onClick = function() B.Go({ kind = "item", id = itemID, seller = v }) end,
        }
    end
    if not v then table.sort(rows, function(a, b)
        if a.rank ~= b.rank then return a.rank < b.rank end
        local c = HA.CompareNames(a.name, b.name)
        if c ~= 0 then return c < 0 end
        return a.itemID < b.itemID
    end) end
    return rows, learned
end

local function Loc(s)
    local v, d = s.vendor, s.drop
    if v then return D.VendorLocation(v) end
    if d and d.coords and not (d.journalEncounterID or d.journalInstanceID) then return d.mapID, d.coords.x, d.coords.y end
end

local function Report(s)
    if not s then return end
    local v = s.vendor
    local mapID, x, y = Loc(s)
    local build, number = GetBuildInfo()
    HA.OutputWindow:Show(L["Report a Problem"], D.ReportText({
        head = not v and { L["%s: %s"]:format(KIND[s.type][1], s.title) } or {},
        vendors = { v and { npcID = v.npcID, name = v.name, zone = select(2, Facts.Place(v)), mapID = mapID, x = x, y = y } },
        build = build, buildNumber = number, version = HA.Constants.VERSION,
    }))
end

local Text = W.Text

-- Every list is the whole page: a count head over the rows, in one well.
function Page:Build(parent)
    well = W.Well(parent)
    well:SetPoint("TOPLEFT")
    well:SetPoint("BOTTOMRIGHT")
    expand = W.NewButton(well, L["Expand all"], function() FoldAll(false) end)
    expand:SetPoint("TOPRIGHT", -LO.wellPad, -LO.wellPad)
    collapse = W.NewButton(well, L["Collapse all"], function() FoldAll(true) end)
    collapse:SetPoint("TOPRIGHT", expand, "TOPLEFT", -SP.xs, 0)
    head = S.Text(well, "body", "OVERLAY")
    head:SetPoint("TOPLEFT", LO.wellPad, -LO.wellPad)
    head:SetPoint("TOPRIGHT", collapse, "TOPLEFT", -SP.s, 0)
    head:SetJustifyH("LEFT")
    head:SetWordWrap(false)
    local lh = CreateFrame("Frame", nil, well)
    lh:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -SP.xs)
    lh:SetPoint("BOTTOMRIGHT", -LO.wellPad, LO.wellPad)
    list = W.NewList(lh, {
        extent = Extent, reclaim = true,
        kinds = { row = W.rowKind, quest = W.questKind, header = headerKind, foot = footKind },
    })
    empty = W.NewEmptyState(lh)
    shopNote = CreateFrame("Frame", nil, lh)
    shopNote:SetPoint("TOPLEFT")
    shopNote:SetPoint("TOPRIGHT")
    W.footerKind.build(shopNote)
    local th = CreateFrame("Frame", nil, lh)
    th:SetPoint("TOPLEFT", shopNote, "BOTTOMLEFT", 0, -SP.xs)
    th:SetPoint("BOTTOMRIGHT")
    tiles = W.NewTileGrid(th, ShopTile)
    P = parent
    Vend:Build(parent)
end

-- A source route with no usable key keeps the type the player last had.
local function TypeOf(route)
    local key = route.key
    return key ~= "vendors" and KIND[key] and key or st.type
end

-- An expansion with no listed vendor left is gone: the router falls back to all vendors. So is a vendor the
-- data no longer has.
function Page:Has(route)
    if route.kind == "vendor" then return D.Vendor(route.id) ~= nil end
    if route.kind ~= "vendors" then return true end
    for _, e in ipairs(D.Expansions()) do
        if e == route.key then return true end
    end
    return false
end

-- A direct link opens over its vendor's expansion.
function Page:ListOf(route)
    if route.kind ~= "vendor" then return nil end
    local over = route.list or { kind = "vendors", key = D.VendorHome(D.Vendor(route.id) or {}) }
    return self:Has(over) and over or { kind = "allVendors" }
end

-- Retain list across cards.
function Page:Show(route, saved, keep)
    local card = route.kind == "vendor"
    stall = card and route.seller or nil
    local over = card and route.list or route
    -- Slide only on player-open.
    if card and not saved and (not keep or vid == nil) then slide = true end
    if card then Layout() end
    if keep then
        B.HideTooltip()
        vid = card and route.id or nil
        Fit()
    else
        local seed = route.seed
        now, wide, torn, vid = over, over.kind ~= "sources", false, card and route.id or nil
        if not wide then st.type = TypeOf(over) end
        Arrange()
        local at, openAt = BuildList(false, seed and seed.zone)
        if saved and saved.scroll then
            Scroller().box:ScrollToOffset(saved.scroll, true)
        elseif at then
            list.box:ScrollToElementDataIndex(at, ScrollBoxConstants.AlignBegin)
        elseif openAt then
            list.box:ScrollToElementDataIndex(openAt, ScrollBoxConstants.AlignCenter)
        end
    end
    if card then Vend:Show(saved and saved.card) end
end

function Page:Save()
    return {
        scroll = Scroller().box:GetDerivedScrollOffset(), card = vid and Vend:Save() or nil,
    }
end

-- Closes the open card onto its list: Escape, and clicking the selected row.
function Page:CloseCard()
    return vid ~= nil and B.CloseOver()
end

-- Rebuild on the next visit.
function Page:Closed()
    static, staticGen = nil, nil
    -- Every Sources page shares these: the first to close lets them go.
    if not populated then return end
    closedAt = populated.box:GetDerivedScrollOffset()
    shown = {}
    ReleaseRows()
end

function Page:Hide()
    torn, slide = true, false
    B.Window.StopSlide(V.well)
    B.HideTooltip()
end

function Page:Refresh(reason)
    if not (list and now) then return end
    if reason == "layout" and vid and Layout() then Arrange() end
    local was = torn
    if reason == "paint" and not torn then
        W.RepaintRows(Scroller())
    else
        torn = false
        BuildList(true)
    end
    if vid then Vend:Refresh(reason, was) end
end

-- Only the card has a control that waits for the end of combat.
function Page:SetCombat(inCombat)
    if V.report then V.report:SetEnabled(not inCombat) end
    if list then W.RepaintRows(list) end
end

-- Scroll the whole card at large text sizes.
local Draw

-- The "● N can get now" line: a dot and its words.
local function CanLine(parent)
    local f = CreateFrame("Frame", nil, parent)
    f.dot = f:CreateTexture(nil, "OVERLAY")
    f.dot:SetSize(DOT, DOT)
    Vis.Marker.Set(f.dot, S.state.some.glyph, S.state.some.color)
    f.text = Text(f)
    f.text:SetPoint("TOPLEFT", DOT + SP.xs, 0)
    f.text:SetTextColor(unpack(S.state.some.color))
    return f
end

-- Shown only for a count above 0. w, when known, is the line's width and wraps the words; otherwise they run on.
local function SetCan(f, can, w)
    f:SetShown(can > 0)
    if can <= 0 then return end
    local words = W.StateWords("some", can)
    f.text:SetText(words)
    local tw = w and w - DOT - SP.xs or f.text:GetUnboundedStringWidth() + 1
    local h = W.TextHeight("body", words, tw)
    f.text:SetSize(tw, h)
    f.dot:SetPoint("TOPLEFT", 0, -(W.TextHeight("body") - DOT) / 2)
    f:SetHeight(h)
    if w then f:SetWidth(w) end
end

local function SetFace(v)
    local face = HA.VendorData:GetPortrait(v.npcID)
    if face then SetPortraitTextureFromCreatureDisplayID(V.face, face) else V.face:SetTexture(S.tex.placeholderIcon) end
end

-- The well catches mouse/wheel; the close button stays above trim while content scrolls. The clip extends 1 px
-- below the card to keep its corners.
function Vend:Build(parent)
    local clip = CreateFrame("Frame", nil, parent)
    clip:SetClipsChildren(true)
    clip:Hide()
    local card = W.Well(clip)
    card:SetPoint("TOPLEFT")
    card:SetPoint("BOTTOMRIGHT", 0, 1)
    card:SetFrameLevel(parent:GetFrameLevel() + LIFT)
    card:EnableMouse(true)
    local sf = CreateFrame("ScrollFrame", nil, card, "ScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", INSET, -INSET)
    sf:SetPoint("BOTTOMRIGHT", -(INSET + LO.scrollBarGap), INSET)
    sf.ScrollBar:SetHideIfUnscrollable(true)
    sf.ScrollBar:ClearAllPoints()
    sf.ScrollBar:SetPoint("TOPLEFT", sf, "TOPRIGHT", 6, INSET - XPAD - XSIZE - SP.xs)
    sf.ScrollBar:SetPoint("BOTTOMLEFT", sf, "BOTTOMRIGHT", 6, -2)
    card:EnableMouseWheel(true)
    card:SetScript("OnMouseWheel", function() end)
    V.close = CreateFrame("Button", nil, card, "UIPanelCloseButtonNoScripts")
    V.close:SetPoint("TOPRIGHT", -XPAD, -XPAD)
    V.close:SetScript("OnClick", function() Page:CloseCard() end)
    parent:HookScript("OnSizeChanged", function(_, w)
        if w <= 0 or (w == V.room and not V.wait) or not Layout() then return end
        V.room = w
        if vid and not torn then
            Fit()
            if V.wait or BodyWidth() ~= V.w then Draw(W.Owed(V.wait)) end
        end
    end)
    local body = CreateFrame("Frame", nil, sf)
    sf:SetScrollChild(body)
    V.clip, V.well, V.sf, V.c, V.head = clip, card, sf, body, CreateFrame("Frame", nil, body)
    V.face = V.head:CreateTexture(nil, "ARTWORK")
    V.face:SetSize(PORTRAIT, PORTRAIT)
    V.face:SetPoint("TOPLEFT")
    V.name, V.tag, V.where = Text(V.head, "subheader"), Text(V.head, "meta"), Text(V.head)
    V.name:SetPoint("TOPLEFT", PORTRAIT + SP.m, 0)
    V.tag:SetPoint("TOPLEFT", V.name, "BOTTOMLEFT", 0, -2)
    V.tag:SetTextColor(unpack(S.state.live.color))
    V.tag:SetText(W.StateWords("live"))
    V.wp = W.WaypointButton(V.head)
    V.wp:SetPoint("LEFT", V.where, "RIGHT", SP.xs, 0)
    V.note, V.cur, V.req, V.stop = Text(body), Text(body), Text(body), Text(body)
    for _, fs in ipairs({ V.name, V.where }) do
        fs:SetWordWrap(false)
        W.Clip(fs)
    end
    V.count, V.can = Text(V.head), CanLine(V.head)
    V.hdr, V.key = Text(body), Text(body)
    V.holder = CreateFrame("Frame", nil, body)
    V.grid = W.NewGrid(V.holder, S.ware.size, S.ware.gap)
    V.empty = W.NewEmptyState(V.holder)
    V.filter = CreateFrame("Frame", nil, body)
    W.footerKind.build(V.filter)
    V.report = W.ReportLink(body, function() Report(V.s) end)
    V.stack = { V.head, V.note, V.cur, V.req, V.stop, V.hdr, V.key, V.filter, V.holder, V.report }
end

function Draw(fresh, saved, filterOnly)
    local v = stall or D.Vendor(vid)
    if not v then return end
    if P:GetWidth() <= 0 then
        V.wait = W.Owe(V.wait, fresh, saved)
        V.clip:Hide()
        return
    end
    local w = BodyWidth()
    filterOnly = filterOnly and not V.wait and V.s and V.s.vendor == v
    V.wait, V.w = nil, w
    local act = D.HolidayActive(v) and v.event or Facts.EndeavorActive(v) == true or nil
    local live = act ~= nil
    local ready = D.ReadState() == "ready"
    if not filterOnly then
        local items, left = D.VendorWares(v)
        V.s = { vendor = v, type = "vendors", title = HA.VendorData:GetVendorName(v) or L["Unknown"], items = items }
        local learned
        V.raw, learned = Rows(V.s, true)
        if learned and B.State.hideLocked then BuildList(true) end
        for _, r in ipairs(V.raw) do
            local e = CG.Entry(r.itemID)
            r.bonus, r.active, r.copies = e and e.bonus, act, select(2, D.IconData(r.itemID, true, B.State.catalogMemo))
        end
        for _, why in ipairs(left and LEFT_OUT or {}) do
            for _, r in ipairs(Rows({ vendor = v, items = left[why[1]] }, true)) do
                r.state, r.mark = nil, why[2]
                V.raw[#V.raw + 1] = r
            end
        end
    end
    local s = V.s
    local rows, hidden = FilterRows(V.raw, v)
    local n = #s.items - hidden

    -- A check under way leaves counts to the walk.
    local checking = CG.Checking()
    local got, total
    if not checking then
        got, total = D.VendorCounts(v)
        if total then total = total - hidden end
    end
    local cw, nh, bh = w - PORTRAIT - SP.m - XRES, W.TextHeight("subheader"), W.TextHeight("body")
    SetFace(v)
    V.name:SetText(s.title)
    V.name:SetSize(cw, nh)
    V.tag:SetShown(live)
    local tagH = live and W.TextHeight("meta", V.tag:GetText(), cw) or 0
    V.tag:SetSize(cw, tagH)
    local place = HA.VendorPlaceText(v) or L["Unknown"]
    local at = Facts.Place(v)
    local cont = Facts.Nearness(at, Facts.Here()) == 3 and Continent(at)
    V.where:SetText(cont and L["%s · %s"]:format(place, cont) or place)
    V.where:SetSize(math.min(V.where:GetUnboundedStringWidth() + 1, cw - V.wp:GetWidth() - SP.xs), bh)
    V.where:ClearAllPoints()
    V.where:SetPoint("TOPLEFT", live and V.tag or V.name, "BOTTOMLEFT", 0, -SP.xs)
    local mapID, mx, my = Loc(s)
    V.wp:SetShown(mapID ~= nil)
    V.wp.wp = { mapID = mapID, x = mx, y = my, title = s.title, data = { type = "vendor", npcID = v.npcID } }
    -- Counts sit beside the portrait.
    Line(V.count, "body", n > 0 and (got and L["Collected: %d/%d"]:format(got, total) or L["Counting…"]) or nil, cw)
    V.count:ClearAllPoints()
    V.count:SetPoint("TOPLEFT", V.where, "BOTTOMLEFT", 0, -SP.xs)
    if not filterOnly then SetCan(V.can, not checking and HA.BadgeCalculation:VendorCanGet(v, "all", ready or "unread") or 0, cw) end
    V.can:ClearAllPoints()
    V.can:SetPoint("TOPLEFT", n > 0 and V.count or V.where, "BOTTOMLEFT", 0, -SP.xs)
    V.head:SetSize(w, math.max(PORTRAIT, nh + (live and tagH + 2 or 0) + SP.xs + bh
        + (n > 0 and SP.xs + V.count:GetHeight() or 0) + (V.can:IsShown() and SP.xs + V.can:GetHeight() or 0)))

    Line(V.note, "body", (D.VendorNote(v)), w)
    -- Show waiting words until the currency's name arrives.
    local cur, loading = D.VendorCurrencies(v)
    if loading then
        cur = { unpack(cur) }
        cur[#cur + 1] = RETRIEVING_ITEM_INFO
    end
    Line(V.cur, "body", cur[1] and L["%s: %s"]:format(S.Colored(K.gold, L["Currency"]), W.Join(cur, L["%s, %s"])), w)
    if not filterOnly then
        local parts, unknown = {}, false
        for _, r in ipairs(D.VendorRequirements(v)) do
            parts[#parts + 1] = D.RequirementWords(r)
            unknown = unknown or r.met == nil and not r.plain
        end
        Line(V.req, "body", parts[1] and L["%s: %s"]:format(S.Colored(K.gold, L["Requires"]), W.Join(parts, L["%s; %s"]))
            .. (unknown and "\n" .. L["Can't check this requirement yet"] or ""), w)
    end
    Line(V.stop, "body", D.IsOppositeFaction(v)
        and S.Colored(K.stop, L["%s only: can't buy on this character"]:format(HA.BadgeCalculation:FactionLabel(v) or "")), w)
    Line(V.hdr, "bodyGold", L["Wares"], w)
    Line(V.key, "body", rows[1] and L["Corners: state top right, bonus top left, event bottom left, copies bottom right."]
        .. (#rows > n and " " .. L["Totals exclude promotional decor and decor with unknown collection status."] or ""), w)
    V.filter:SetShown(hidden > 0 and rows[1] ~= nil)
    if V.filter:IsShown() then
        local note = { hidden = hidden, onShow = ShowHidden }
        V.filter:SetSize(w, W.FooterHeight(note, w))
        W.footerKind.init(V.filter, note)
    end
    V.report:Fit()
    V.grid:SetShown(rows[1] ~= nil)
    V.grid:SetData(rows, not fresh, w - LO.scrollBarGap)
    if rows[1] then V.empty:Hide() else
        V.empty:Set("noResults", { title = L["No decor"],
            text = hidden > 0 and W.FooterText({ hidden = hidden }) or L["No decor is recorded here. If this source gives decor, report it below."],
            onShow = hidden > 0 and ShowHidden or nil })
    end

    local h, y = P:GetHeight() - 2 * INSET, 0
    V.c:SetWidth(w)
    for _, el in ipairs(V.stack) do
        if el == V.holder then el:SetSize(w, math.max(FLOOR, h - y - V.report:GetHeight() - GAP)) end
        if el:IsShown() then
            el:ClearAllPoints()
            el:SetPoint("TOPLEFT", 0, -y)
            y = y + el:GetHeight() + GAP
        end
    end
    V.c:SetHeight(y - GAP)
    V.sf:UpdateScrollChildRect()
    if fresh then
        V.sf:SetVerticalScroll(saved and saved.outer or 0)
        if saved and saved.scroll then V.grid.box:ScrollToOffset(saved.scroll, true) end
    end
    V.clip:Show()
    if slide then
        slide = false
        B.Window.Slide(V.well, CardWidth())
    end
end

function Vend:Show(saved)
    V.wait = nil
    Draw(true, saved)
end

function Vend:Save()
    return { scroll = V.grid.box:GetDerivedScrollOffset(), outer = V.sf:GetVerticalScroll() }
end

function Vend:Refresh(reason, wasTorn)
    if not wasTorn and reason == "hide" then return end
    if not wasTorn and reason == "paint" then
        local v = D.Vendor(vid)
        if v then SetFace(v) end
        return W.RepaintRows(V.grid)
    end
    local fresh, saved = W.Owed(V.wait)
    Draw(fresh, saved, not wasTorn and reason == "hideLocked")
end

-- Other source cards stack their wrapped lines.
local Src, A = {}, {}
local srcID, srcType, srcTorn

local function PinLine(parent, role)
    local f = CreateFrame("Frame", nil, parent)
    f.role = role
    f.text = S.Text(f, role, "OVERLAY")
    f.text:SetWordWrap(false)
    f.text:SetPoint("LEFT")
    f.wp = W.WaypointButton(f)
    f.wp:SetPoint("LEFT", f.text, "RIGHT", SP.xs, 0)
    return f
end

-- Hide empty lines; clip at the waypoint icon or page edge.
local function SetPinLine(f, text, spot, title)
    f:SetShown(text ~= nil)
    if not text then return end
    f.text:SetText(text)
    local room = A.page:GetWidth() - f.wp:GetWidth() - SP.xs
    local width = f.text:GetUnboundedStringWidth() + 1
    f.text:SetWidth(math.max(room > 0 and math.min(width, room) or width, 1))
    f:SetHeight(math.max(f.wp:GetHeight(), W.TextHeight(f.role)))
    f.wp:SetShown(spot ~= nil)
    f.wp.wp = spot and { mapID = spot.mapID, x = spot.x, y = spot.y, title = title } or nil
end

-- Cache Basic reagent { itemID, count }; retry unanswered or incomplete reads.
local kept = {}
local function Reagents(spellID)
    if kept[spellID] then return kept[spellID] end
    if not (C_TradeSkillUI and C_TradeSkillUI.GetRecipeSchematic) then return nil end
    local ok, schematic = pcall(C_TradeSkillUI.GetRecipeSchematic, spellID, false)
    if not (ok and schematic and schematic.reagentSlotSchematics) then return nil end
    local out = {}
    for _, slot in ipairs(schematic.reagentSlotSchematics) do
        -- Enum.CraftingReagentType.Basic is 1; modifying, finishing and automatic slots are not listed.
        if (slot.reagentType or 1) == 1 then
            local r = slot.reagents and slot.reagents[1]
            if not (r and r.currencyID) then
                if not (r and r.itemID) then return nil end
                out[#out + 1] = { r.itemID, slot.quantityRequired or 1 }
            end
        end
    end
    kept[spellID] = out[1] and out or nil
    return kept[spellID]
end

local function ReagentRow(r)
    local id = r[1]
    return { kind = "row", itemID = id, name = D.ItemName(id) or RETRIEVING_ITEM_INFO, icon = D.ItemIcon(id),
        quality = C_Item.GetItemQualityByID(id), right = L["%d needed"]:format(r[2]), rightColor = K.body,
        onEnter = function(self) B.ShowLinkTooltip(self, "item:" .. id) end }
end

local function WithReagents(decor, reagents)
    local rows = {}
    for i, d in ipairs(decor) do rows[i] = d end
    rows[#rows + 1] = { kind = "header", text = L["Reagents"] }
    for _, r in ipairs(reagents) do rows[#rows + 1] = ReagentRow(r) end
    return rows
end

-- Wait for reagent names or REAGENT_WAIT, then show waiting words for missing names, updated on arrival.
-- Skip nonexistent items (waiting raises); same-recipe redraws keep the timeout.
local REAGENT_WAIT = 3
local wait = {}

local function StopWait()
    if wait.load then wait.load:Cancel() end
    if wait.timer then wait.timer:Cancel() end
    wait = {}
end

-- Draws the section under the decor rows of the page's last draw, keeping the list's scroll if it had rows.
local function PlaceReagents(spellID, reagents)
    if not (A.page:IsVisible() and A.s and A.s.spellID == spellID) then return end
    A.list:SetShown(true)
    A.list:SetData(WithReagents(A.decor, reagents), A.decor[1] ~= nil)
end

-- Starts the wait for a recipe's reagents; true when they have all loaded and the section can be drawn now.
local function WaitReagents(spellID, reagents)
    local same = wait.spellID == spellID
    if wait.load then wait.load:Cancel() end
    if wait.timer and not same then wait.timer:Cancel() end
    local load = ContinuableContainer:Create()
    wait = { spellID = spellID, load = load, timer = same and wait.timer or nil, late = same and wait.late }
    for _, r in ipairs(reagents) do
        if C_Item.DoesItemExistByID(r[1]) then load:AddContinuable(Item:CreateFromItemID(r[1])) end
    end
    local drawing, ready = true, false
    load:ContinueOnLoad(function()
        if wait.load ~= load then return end
        if wait.timer then wait.timer:Cancel() end
        wait.load, wait.timer = nil, nil
        if drawing then ready = true else PlaceReagents(spellID, reagents) end
    end)
    drawing = false
    if ready or wait.late then return true end
    wait.timer = wait.timer or C_Timer.NewTimer(REAGENT_WAIT, function()
        wait.timer, wait.late = nil, true
        PlaceReagents(spellID, reagents)
    end)
    return false
end

-- The named row used by the source page and crumb.
local function Source(sourceType, key)
    local bucket = Statics()[sourceType]
    local s = bucket and bucket.by[key]
    if s then Retitle(s) end
    return s
end

function B.SourceTitle(sourceType, key)
    local s = Source(sourceType, key)
    return s and s.title or L["Unknown"]
end

function Src:Build(parent)
    A.page = parent
    A.head = CreateFrame("Frame", nil, parent)
    A.name = Text(A.head, "subheader")
    A.name:SetWordWrap(false)
    W.Clip(A.name)
    A.name:SetPoint("TOPLEFT")
    A.name:SetPoint("TOPRIGHT")
    A.sub = PinLine(A.head, "meta")
    A.sub:SetPoint("TOPLEFT", A.name, "BOTTOMLEFT", 0, -2)
    A.sub:SetPoint("TOPRIGHT", A.name, "BOTTOMRIGHT", 0, -2)
    A.start, A.dig = PinLine(parent, "body"), PinLine(parent, "body")
    A.event, A.notes, A.hdr = Text(parent), Text(parent), Text(parent)
    A.count = Text(parent)
    A.can = CanLine(parent)
    A.holder = CreateFrame("Frame", nil, parent)
    A.list = W.NewList(A.holder, {
        extent = function(d) return d.kind == "header" and W.HeaderExtent(d, A.list.box:GetWidth()) or W.RowHeight() end,
        kinds = { row = W.rowKind, header = headerKind }, reclaim = true,
    })
    A.report = W.ReportLink(parent, function() Report(A.s) end)
    A.report:SetPoint("BOTTOMLEFT")
    A.stack = { A.head, A.start, A.dig, A.event, A.notes, A.count, A.can, A.hdr }
end

local function Stack()
    local prev
    for _, el in ipairs(A.stack) do
        if el:IsShown() then
            el:ClearAllPoints()
            local to, left, right, gap = A.page, "TOPLEFT", "TOPRIGHT", 0
            if prev then to, left, right, gap = prev, "BOTTOMLEFT", "BOTTOMRIGHT", -SP.xs end
            el:SetPoint("TOPLEFT", to, left, 0, gap)
            el:SetPoint("TOPRIGHT", to, right, 0, gap)
            prev = el
        end
    end
    A.holder:ClearAllPoints()
    A.holder:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, -SP.s)
    A.holder:SetPoint("BOTTOMRIGHT", A.page, "BOTTOMRIGHT", 0, A.report:GetHeight() + SP.s)
end

local function DrawSource(keep)
    local s = Source(srcType, srcID)
    cs, A.s = D.ReadState(), s
    local kind = KIND[srcType][1]
    A.name:SetText(s.title)
    local mapID, x, y = Loc(s)
    -- Name the kind once.
    local sub = s.namesKind and s.sub or s.sub and s.sub ~= kind and L["%s · %s"]:format(kind, s.sub) or kind
    SetPinLine(A.sub, sub, mapID and { mapID = mapID, x = x, y = y }, s.title)
    A.head:SetHeight(W.TextHeight("subheader") + 2 + A.sub:GetHeight())

    local SM = HA.SourceManager
    local start, dig = s.questID and SM:GetQuestStart(s.questID), s.questID and SM:GetTreasureSpot(s.questID)
    SetPinLine(A.start, start and L["Starts in %s"]:format(MapName(start.mapID) or L["Unknown"]), start, s.title)
    SetPinLine(A.dig, dig and L["Dig site in %s"]:format(MapName(dig.mapID) or L["Unknown"]), dig, s.title)
    Para(A.event, "body", srcType == "events" and (Live(s.key) and S.Colored(K.badge, L["Active Now"]) or L["Not Active"]) or Words(Done(s)))
    Para(A.notes, "body", s.drop and HA.DropNote(s.drop))

    local rows = Rows(s)
    local total, got, can = Stats(s)
    Para(A.count, "body", total > 0 and (got and L["Collected: %d/%d"]:format(got, total) or L["Counting…"]) or nil)
    SetCan(A.can, can or 0)
    Para(A.hdr, #rows > 0 and "bodyGold" or "body",
        #rows > 0 and L["Decor from this source"] or L["No decor is recorded here. If this source gives decor, report it below."])
    A.report:Fit()
    A.decor = rows
    local reagents = srcType == "professions" and s.spellID and Reagents(s.spellID)
    if not reagents then
        StopWait()
    elseif WaitReagents(s.spellID, reagents) then
        rows = WithReagents(rows, reagents)
    end
    A.list:SetShown(rows[1] ~= nil)
    if rows[1] then A.list:SetData(rows, keep) end
    Stack()
end

function Src:Has(route)
    return Source(route.key, route.id) ~= nil
end

function Src:Show(route, saved)
    srcType, srcID, srcTorn = route.key, route.id, false
    DrawSource(false)
    if saved and saved.scroll then A.list.box:ScrollToOffset(saved.scroll, true) end
end

function Src:Save()
    return { scroll = A.list.box:GetDerivedScrollOffset() }
end

function Src:Hide()
    srcTorn = true
    StopWait()
    B.HideTooltip()
end

function Src:Refresh(reason)
    if not (A.list and srcID) then return end
    if not srcTorn and (reason == "hide" or reason == "hideLocked") then return end
    if not srcTorn and reason == "paint" then return W.RepaintRows(A.list) end
    srcTorn = false
    DrawSource(true)
end

function Src:SetCombat(inCombat)
    if A.report then A.report:SetEnabled(not inCombat) end
end

B.RegisterPage("sources", Page)
B.RegisterPage("vendors", Page)
B.RegisterPage("allVendors", Page)
B.RegisterPage("vendor", Page)
B.RegisterPage("source", Src)
