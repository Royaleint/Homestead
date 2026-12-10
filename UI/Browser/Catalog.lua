-- Catalog: every decor item, with filters and sorts
local _, HA = ...

local B, L = HA.DecorBrowser, HA.L
local S, W, D, CG = B.Style, B.Widgets, B.Data, B.CanGet
local SP, K, LO = S.space, S.color, S.layout

-- The Catalog's own steps are traced inside the page's draw, so the performance report can tell them apart.
local function Trace(operation, workload, fn, ...)
    return HA.PerformanceTrace:Measure(operation, workload, fn, ...)
end

local KEYS = CG.SOURCE_KEYS
local KIND, KindOf = S.kind, S.KindOf
local TYPE = S.sourceLabel
local SORT = { best = L["Best to get now"], name = L["Name"], price = L["Price"] }
-- The best-sort group from the walk alone (can; other; short, unpriced, locked or event; faction; owned); drawn rows judge their words.
local function Group(e)
    if e.own ~= "notOwned" then return e.own == "owned" and 4 or 1 end
    if e.verdict == "can" then return 0 end
    if e.factionOnly then return 3 end
    local v = e.verdict
    return (e.locked or v == "short" or v == "unpriced" or v == "unlisted" and e.event) and 2 or 1
end

local Page, ui = {}, {}
local cat, walk, readGen, readVer, bareList, drawn
-- fromWalk: the tiles on screen were drawn from a published walk.
local hiddenNote, fromWalk
-- A decor item's catalog record, as the last walk or the counting records read it.
local bareInfo = {}
local shown = {}
-- The set the drawn tiles came from: what a close looks at, as a draw waiting on a fill may have moved `set` on.
local shownFrom
-- The records drawn from the walk, and the ones drawn while there is none, each kept per item with its sorted
-- orders, so going into a check and out of it again rebuilds and sorts neither. set is the one drawn now.
local sets = { walk = { byId = {}, orders = {}, keys = {} }, bare = { byId = {}, orders = {}, keys = {} } }
local set

local function NewView(sort)
    local types = {}
    for _, k in ipairs(KEYS) do types[k] = true end
    return { kind = "all", coll = true, notColl = true, canGet = false, bonus = false,
        types = types, sort = sort or "best" }
end

local function Words(c)
    local f, on = {}, {}
    if c.coll ~= c.notColl then f[1] = c.coll and L["Collected"] or L["Not Collected"]
    elseif not c.coll then f[1] = L["Neither collected nor not collected"] end
    if c.canGet then f[#f + 1] = L["Can get now"] end
    if c.bonus then f[#f + 1] = L["Collection Bonus"] end
    for _, k in ipairs(KEYS) do
        if c.types[k] then on[#on + 1] = TYPE[k] end
    end
    if #on < #KEYS then f[#f + 1] = L["Sources: %s"]:format(table.concat(on, ", ")) end
    return table.concat(f, ", ")
end

-- The records drawn while there is no walk, one per decor item for the session. Kind and name do not move with
-- ownership, so each record's info is kept from the last walk, or read once; a tile reads its copies when it draws.
local function BareEntries()
    local ids = HA.CatalogStore:GetDecorItemIDs()
    if bareList and bareList.ids == ids and #bareList == #ids then
        -- New data may bring the records not read yet.
        local fresh = bareList.version ~= D.MemoVersion()
        bareList.version = D.MemoVersion()
        for _, e in ipairs(bareList) do
            local id = e.itemID
            e.info = e.info or bareInfo[id] or CG.KeptInfo(id) or fresh and D.CatalogInfo(id, B.State.catalogMemo) or nil
            bareInfo[id] = e.info
            e.name = e.name or D.ItemName(id, e.info)
        end
        return bareList
    end
    bareList = { ids = ids, version = D.MemoVersion() }
    for i, id in ipairs(ids) do
        local info = bareInfo[id] or CG.KeptInfo(id) or D.CatalogInfo(id, B.State.catalogMemo)
        bareInfo[id] = info
        bareList[i] = { itemID = id, info = info, name = D.ItemName(id, info), src = {} }
    end
    return bareList
end

-- The lowest gold-only price at any of the item's vendors, holiday vendors in any season, so the cached value
-- holds until the records rebuild.
local function Gold(itemID)
    local low = math.huge
    for _, s in ipairs(HA.SourceManager:GetAllSources(itemID) or {}) do
        local gold = s.type == "vendor" and s.data and CG.LowGold(D.SourceCost(itemID, s.data))
        if gold then low = math.min(low, gold) end
    end
    return low
end

-- Reads over many records run a slice now and the rest a slice per frame (SLICE_MS by the precise clock or SLICE_N
-- records); when the last one ends, the page draws again. None runs in combat: the reads wait for its
-- end. Hide, closing, a new showing or the next draw drops the rest, the reads already made kept. One fill at a time.
local SLICE_MS, SLICE_N = 8, 250
local fill, Redo
-- A draw that waited on a fill had brought the records up to date: the draw that ends the wait gives the tiles their
-- data again, whichever draw that is.
local resyncPending = false
-- Where the grid was scrolled when the Browser closed, for the draw that keeps the place (Alt+Z back); and the place
-- Back restores when its draw waits for a fill, for whichever draw comes first after it.
local closedAt, placeAt

local function Step(j)
    local list, i, start = j.list, j.i, _G.GetTimePreciseSec()
    repeat
        j.step(list[i])
        i = i + 1
    until i > #list or i - j.i >= SLICE_N or (_G.GetTimePreciseSec() - start) * 1000 >= SLICE_MS
    j.i = i
    return i > #list
end

local function Tick(j)
    if fill ~= j then return end
    if B.Generation() ~= j.gen then fill = nil return end
    if InCombatLockdown() then
        j.held = true
        -- A Price draw waiting on these reads draws now, in the order the keys known give, rather than wait out the
        -- fight.
        if j.price then return Redo() end
        return
    end
    if not Trace("browser_catalog_fill", #j.list - j.i + 1, Step, j) then return C_Timer.After(0, function() Tick(j) end) end
    fill = nil
    Redo()
end

-- Runs step on each of list; true when that is done now.
local function Fill(list, step)
    local j = { list = list, i = 1, step = step, gen = B.Generation() }
    fill = j
    if InCombatLockdown() then
        j.held = true
        return false
    end
    if Step(j) then
        fill = nil
        return true
    end
    C_Timer.After(0, function() Tick(j) end)
    return false
end

-- Each item's price key, kept for the session (across closes, as a reopen would otherwise read them all again) until
-- the sources change: records built afresh take theirs from here. The keys read before the sources last changed stand
-- in while combat holds the reads.
local golds, goldsGen, oldGolds = {}, nil, {}

local function GoldOf(r)
    if r.gold then return end
    local g = golds[r.id]
    if g == nil then
        g = Gold(r.id)
        golds[r.id] = g
    end
    r.gold = g
end

local function ByName(a, b)
    if a.hasName ~= b.hasName then return a.hasName end
    local c = a.hasName and HA.CompareNames(a.name, b.name) or 0
    if c ~= 0 then return c < 0 end
    return a.id < b.id
end

-- The Price order while combat holds the reads: by the keys known, the old ones standing in and none known last.
local function KnownPrice(a, b)
    if a.done ~= b.done then return b.done end
    if a.pg ~= b.pg then return a.pg < b.pg end
    return ByName(a, b)
end

local SORTERS = {
    best = function(a, b)
        if a.g ~= b.g then return a.g < b.g end
        if a.g == 0 and a.rank ~= b.rank then return a.rank < b.rank end
        return ByName(a, b)
    end,
    name = function(a, b)
        if a.done ~= b.done then return b.done end
        return ByName(a, b)
    end,
    price = function(a, b)
        if a.done ~= b.done then return b.done end
        if a.gold ~= b.gold then return a.gold < b.gold end
        return ByName(a, b)
    end,
}

-- Each record's place in the best-first ranking of the walk drawn now.
local function SetRanks(recs)
    local rank = {}
    for i, e in ipairs(walk and CG.Rank() or {}) do rank[e.itemID] = i end
    for _, r in ipairs(recs) do r.rank = rank[r.id] or math.huge end
end

-- nil while the price keys, or the Hide answers before them, are still being read. In combat, which holds the reads
-- until it ends, the Price order is drawn by the keys known (not kept), and the fill's end draws the true one.
local function Order(sort)
    local o = set.orders[sort]
    if o then return o end
    if sort == "price" then
        if goldsGen ~= CG.SourcesGen() then
            if next(golds) then oldGolds = golds end
            golds, goldsGen = {}, CG.SourcesGen()
        end
        local need = {}
        for _, r in ipairs(set.recs) do
            r.gold = r.gold or golds[r.id]
            if not r.gold then need[#need + 1] = r end
        end
        if need[1] and (fill or not Fill(need, GoldOf)) then
            fill.price = true
            if not fill.held then return nil end
            -- Sorted once while the records are unchanged, however many draws the fight brings.
            if set.interimKeys == set.keys then return set.interim end
            o = {}
            for i, r in ipairs(set.recs) do
                r.pg = r.gold or oldGolds[r.id] or math.huge
                o[i] = r
            end
            Trace("browser_catalog_sort", sort, table.sort, o, KnownPrice)
            set.interim, set.interimKeys = o, set.keys
            return o
        end
        set.interim, set.interimKeys, oldGolds = nil, nil, {}
    end
    o = {}
    for i, r in ipairs(set.recs) do o[i] = r end
    if sort == "best" then SetRanks(o) end
    Trace("browser_catalog_sort", sort, table.sort, o, SORTERS[sort])
    set.orders[sort] = o
    return o
end

-- More moved records than this and a cached order is sorted afresh instead of mended.
local MEND_MAX = 64

-- Mends a cached order after the moved records' sort keys changed: the rest keep their order, which a pass over
-- neighbours confirms (a ranking that shifted under them fails it, and the order is then dropped to be sorted afresh),
-- and each moved record is put back where the sort puts it.
local function Mend(sort, moved)
    local o = set.orders[sort]
    if #moved > MEND_MAX then set.orders[sort] = nil return end
    local before = SORTERS[sort]
    if sort == "best" then SetRanks(set.recs) end
    local kept, n = {}, 0
    for _, r in ipairs(o) do
        if not r.moving then
            if n > 0 and before(r, kept[n]) then set.orders[sort] = nil return end
            n = n + 1
            kept[n] = r
        end
    end
    for _, r in ipairs(moved) do
        if sort == "price" then r.gold = r.gold or Gold(r.id) end
        local lo, hi = 1, n + 1
        while lo < hi do
            local mid = math.floor((lo + hi) / 2)
            if before(kept[mid], r) then lo = mid + 1 else hi = mid end
        end
        table.insert(kept, lo, r)
        n = n + 1
    end
    set.orders[sort] = kept
end

local function ReadWalk()
    walk, readGen, readVer = B.Walk(), CG.WalkGen(), D.MemoVersion()
end

-- Why Hide hides a record, if it does. With no walk, the other faction's answer already known stands. While a
-- check runs, an item with none known yet is shown: asking every item here would take one frame, and the check asks
-- each in its turn and draws again when it ends. With no check either, Sync's fill asks the items with none known
-- (asking); until it ends they are shown unless collected, and every draw looks again. The answers are kept for the
-- session.
local function Hidden(e, done, asking)
    if walk then return done and "collected" or e.factionOnly and "faction" or nil end
    local known = CG.KnownFactionOnly(e.itemID)
    if CG.Checking() then return known and "faction" or nil end
    if known == nil then
        if not asking then return CG.HiddenBy(e.itemID) end
        local kept = CG.Entry(e.itemID)
        return kept and kept.own == "owned" and "collected" or nil
    end
    local kept = CG.Entry(e.itemID)
    if kept and kept.own == "owned" then return "collected" end
    return known and "faction" or nil
end

-- Brings the drawn set's records up to the walk last read, names, filter, verdicts and wallet words now. A record whose
-- entry and name are unchanged keeps everything built from it but its tile words; one whose sort keys moved is mended
-- into the cached orders. Unless forced, nothing is done when none of those moved since the last time; returns
-- whether anything was done.
local function Sync(force, arrived)
    set = walk and sets.walk or sets.bare
    local k = set.keys
    local now = { B.State.hideNA, walk or false, D.NameGen(), CG.Renamed(), CG.VerdictGen(), CG.SourcesGen(), CG.Gen(),
        B.Generation(), D.MemoVersion() }
    -- A set drawn while Hide's answers were still being asked is never up to date.
    local same, names = set.recs ~= nil and not force and not set.asking, arrived and set.recs ~= nil and not set.asking
    for i = 1, #now do
        same = same and k[i] == now[i]
        names = names and (i == 3 or i == 4 or k[i] == now[i])
    end
    if same then return false end
    local list = walk and walk.list or BareEntries()
    local recs, byId, hide, moved = set.recs, set.byId, now[1], {}
    -- With no walk and no check, Hide needs each item's other-faction answer: those not known are asked a slice per
    -- frame, and the draws until the fill ends (its own, or any other that drops it and asks again) look again.
    local asking = false
    if hide and not walk and not CG.Checking() then
        local ask = {}
        for _, e in ipairs(list) do
            if CG.KnownFactionOnly(e.itemID) == nil then ask[#ask + 1] = e.itemID end
        end
        asking = ask[1] ~= nil and not Fill(ask, CG.AskFactionOnly)
    end
    if not recs or #recs ~= #list then
        recs = {}
        set.recs = recs
        wipe(set.orders)
    end
    -- Prices and faction names come from the sources.
    if k[6] ~= now[6] then
        for _, r in pairs(byId) do r.gold, r.fl = nil, nil end
        set.orders.price = nil
    end
    for i, e in ipairs(list) do
        local id = e.itemID
        local r = byId[id]
        if not r then
            r = { kind = "item", id = id }
            byId[id] = r
        end
        local g, done = walk and Group(e) or 1, e.own == "owned"
        if r.name ~= e.name or not r.e then
            r.moving = true
            r.name, r.hasName = e.name, e.name ~= nil
        end
        if r.g ~= g or r.done ~= done then r.moving = true end
        if r.moving then moved[#moved + 1] = r end
        -- A names redraw told which items were named keeps the description of every other record that did not move.
        local fresh = not names or r.moving or arrived[id]
        -- A counting record's info can come in after it was built.
        if r.e ~= e or r.info ~= e.info then
            r.e, r.info, r.cat, r.bonus, fresh = e, e.info, KindOf(e.info), e.bonus, true
        end
        r.g, r.done = g, done
        if fresh then r.d = nil end
        r.hid = hide and Hidden(e, done, asking) or nil
        if walk and e.info then bareInfo[id] = e.info end
        recs[i] = r
    end
    local ranked = k[2] ~= now[2] or k[5] ~= now[5]
    -- Only the order drawn now is mended; another that would need it is dropped, to be sorted if it is chosen.
    for sort in pairs(set.orders) do
        if moved[1] or ranked and sort == "best" then
            if sort == cat.sort then Mend(sort, moved) else set.orders[sort] = nil end
        end
    end
    for _, r in ipairs(moved) do r.moving = nil end
    set.keys, set.asking = now, asking or nil
    return true
end

local function SameList(a, b)
    if #a ~= #b then return false end
    for i = 1, #a do
        if a[i] ~= b[i] then return false end
    end
    return true
end

-- Collected and Not collected match owned and notOwned only; unknown ownership is in neither.
local function Passes(r, c, anyOwn, subset)
    local e = r.e
    if c.kind ~= "all" and r.cat ~= c.kind then return false end
    if not anyOwn and not ((e.own == "owned" and c.coll) or (e.own == "notOwned" and c.notColl)) then return false end
    if (c.canGet and e.verdict ~= "can") or (c.bonus and not r.bonus) then return false end
    if subset then
        for k in pairs(e.src) do
            if c.types[k] then return true end
        end
        return false
    end
    return true
end

local function Pick(order)
    local c, out, n, hc, hf, subset, seen = cat, {}, 0, 0, 0, false, {}
    for _, k in ipairs(KEYS) do
        if not c.types[k] then subset = true end
    end
    for _, r in ipairs(order) do
        if Passes(r, c, c.coll and c.notColl, subset) then
            if r.hid then
                if r.hid == "collected" then hc = hc + 1
                else
                    hf = hf + 1
                    r.fl = r.fl or CG.FactionLabel(r.id) or ""
                    seen[r.fl] = (seen[r.fl] or 0) + 1
                end
            else
                n = n + 1
                out[n] = r
            end
        end
    end
    return out, n, hc, hf, seen
end

local Apply

-- Clears the filters, keeping the kind and the sort.
local function Reset()
    local kind = cat.kind
    cat = NewView(cat.sort)
    cat.kind = kind
    Apply(false)
end

local function Name(r)
    return r.e.name or L["Item %d"]:format(r.id)
end

-- What a tile draws. Its price, source and confirmation are in the tooltip.
local function Describe(r)
    local d, e, id = r.d, r.e, r.id
    if not d then
        local active, state, arg = nil, B.ItemState(id)
        for _, o in pairs(e.canBy or {}) do active = active or o.event end
        local info = walk and CG.Rec(e)
            or select(3, HA.CatalogScanner:GetReadState()) and D.CatalogInfo(id, B.State.catalogMemo) or e.info or {}
        d = { itemID = id, name = Name(r), quality = info.quality or C_Item.GetItemQualityByID(id),
            icon = info.iconTexture or D.ItemIcon(id), active = active, bonus = r.bonus,
            copies = D.Copies(info), state = state, arg = arg }
        r.d = d
    end
    return d
end

-- Over the grid only when the collection is stale, and then just the note; one pixel otherwise.
local function PaintHead()
    local stale = select(2, D.ReadState())
    ui.head:SetShown(stale)
    ui.head:SetHeight(stale and W.TextHeight("body") + SP.s or 1)
    ui.head:SetText(stale and L["Collection not refreshed this session"] or "")
end

local function PaintLine(words)
    ui.fl:SetShown(words ~= "")
    ui.fl:SetHeight(words ~= "" and W.TextHeight("body") + SP.s or 1)
    ui.fl.text:SetText(L["Filtered: %s"]:format(words) .. " \194\183 " .. S.Colored(K.gold, L["Reset filters"]))
end

-- The hidden-items line sits between the filter line and the grid, as wide as the filter line, or one pixel when it
-- is not shown. Its text is measured at its own width once shown, as one line until it has a width (it is measured
-- again when it gets one), and never as more than two, so the grid below keeps its room.
local function PaintFixed()
    local line = ui.hidden
    line.d = hiddenNote
    line:SetShown(hiddenNote ~= nil)
    line:SetHeight(hiddenNote and W.FooterHeight(hiddenNote, line:GetWidth(), 2) or 1)
    if hiddenNote then W.footerKind.init(line, hiddenNote) end
end

local function Empty(status, n, hidden, words)
    local c, kind, d = cat, "noResults", { onReset = Reset }
    if status ~= "ready" and (words ~= "" or (status == "counting" and c.sort == "best")) then
        kind = status == "counting" and "counting" or "notReadFilters"
        if kind == "counting" and c.sort == "best" then
            kind, d.onSort = "countingSort", function() ui.sort.Set("name") Apply(false) end
        end
    elseif n > 0 or hidden then
        ui.empty:Hide()
        return false
    end
    ui.empty:Set(kind, d)
    return true
end

-- arrived: the items a names redraw was told of. A draw that waits for the price keys leaves the page as it is and
-- returns false; a fill's end draws again, unforced, keeping the place if this draw drew. atOnce: the Hide switch's
-- draw, which a check does not hold back. Returns whether it drew.
function Apply(keep, force, arrived, atOnce)
    local words, status = Words(cat), D.ReadState()
    local out, n, hc, hf, seen, synced, drew = {}, 0, 0, 0, {}, false, false
    fill = nil
    -- Not while a check rebuilds the walk the drawn tiles came from: its publish draws (as Refresh keeps them).
    Redo = function()
        if fromWalk and not walk and CG.Checking() and not atOnce then return end
        Apply(keep or drew, nil, nil, atOnce)
    end
    -- Counting with a filter on, or best first, draws its words over no tiles: the records wait for a draw that
    -- shows them.
    if status == "ready" or words == "" and not (status == "counting" and cat.sort == "best") then
        synced = Trace("browser_catalog_sync", nil, Sync, force, arrived) or resyncPending
        local order = Order(cat.sort)
        if not order then
            resyncPending = synced
            return false
        end
        out, n, hc, hf, seen = Pick(order)
    end
    local empty = Empty(status, n, hc + hf > 0, words)
    fromWalk = walk ~= nil and not empty
    hiddenNote = not empty and hc + hf > 0 and { hidden = hc + hf, collected = hc, faction = hf,
        parts = B.Facts.FactionParts(seen),
        onShow = function() B.SetHideNA(false) B.Window.hideNA:SetChecked(false) end } or nil
    PaintFixed()
    ui.grid:SetShown(not empty)
    -- The same records with nothing rebuilt under them draw the same tiles: the grid keeps them, back at the top
    -- unless the place is kept.
    if not empty and not synced and SameList(out, shown) then
        if not keep then ui.grid.box:ScrollToOffset(0, true) end
    elseif not empty then
        shown, shownFrom = out, set
        Trace("browser_catalog_grid", n, ui.grid.SetData, ui.grid, out, keep)
    end
    if closedAt and not empty then
        if keep then ui.grid.box:ScrollToOffset(closedAt, true) end
        closedAt = nil
    end
    if placeAt and not empty then
        ui.grid.box:ScrollToOffset(placeAt, true)
        placeAt = nil
    end
    PaintHead()
    PaintLine(words)
    resyncPending, drew = false, true
    return true
end

local function Changed()
    Apply(false)
end

-- What a tile's corners mean, each state with the mark it draws.
local KEY_STATES = {
    { "owned", L["Collected: it's in your collection"] },
    { "can", L["Can get now: this character can get it today"] },
    { "short", L["Not enough: this character can't pay for it yet"] },
    { "locked", L["Locked: a requirement isn't met yet"] },
    { "faction", L["Opposite faction only: this character's faction can't get it"] },
    { "event", L["Event only: available while its event runs"] },
}

local function KeyTip(owner)
    local tip, gold = B.Tooltip(), NORMAL_FONT_COLOR
    local function Line(text, glyph, c)
        local mark = glyph and B.Vis.Marker.Markup(glyph, c, 14)
        tip:AddLine(mark and mark .. " " .. text or text, 1, 1, 1, true)
    end
    local function Corner(text) tip:AddLine(text, gold.r, gold.g, gold.b) end
    tip:SetOwner(owner, "ANCHOR_BOTTOMLEFT")
    tip:SetText(L["Tile markers"], 1, 1, 1)
    Corner(L["Top right"])
    for _, s in ipairs(KEY_STATES) do
        local st = S.state[s[1]]
        Line(s[2], st.glyph, st.color)
    end
    Corner(L["Top left"])
    Line(L["Collection Bonus"], "star", K.gold)
    Corner(L["Bottom left"])
    Line(L["Its event is active now"], "clock", K.badge)
    Corner(L["Bottom right"])
    Line(L["How many you have collected, placed and stored"])
    tip:Show()
end

local function BuildToolbar(bar)
    local filters = CreateFrame("DropdownButton", nil, bar, "WowStyle1FilterDropdownTemplate")
    local sort = CreateFrame("DropdownButton", nil, bar, "WowStyle1DropdownTemplate")
    ui.sort = sort
    sort:SetPoint("RIGHT")
    sort:SetWidth(150)
    filters:SetPoint("RIGHT", sort, "LEFT", -SP.xs, 0)
    filters:SetWidth(100)
    -- Blizzard's hover-help "i", beside the controls it explains.
    local help = CreateFrame("Button", nil, bar)
    help:SetSize(26, 26)
    help:SetPoint("RIGHT", filters, "LEFT", -SP.xs, 0)
    help:SetNormalTexture([[Interface\common\help-i]])
    local glow = help:CreateTexture(nil, "HIGHLIGHT")
    glow:SetAllPoints()
    glow:SetTexture([[Interface\common\help-i]])
    glow:SetBlendMode("ADD")
    glow:SetVertexColor(1, 1, 1, 0.2)
    help:SetScript("OnEnter", KeyTip)
    help:SetScript("OnLeave", B.HideTooltip)
    filters.resizeToText = false
    filters:SetText(L["Filters"])
    filters:SetupMenu(function(_, root)
        local function Box(text, key, types)
            root:CreateCheckbox(text, function() return (types and cat.types or cat)[key] end, function()
                local t = types and cat.types or cat
                t[key] = not t[key]
                Changed()
            end)
        end
        Box(L["Collected"], "coll")
        Box(L["Not Collected"], "notColl")
        Box(L["Can get now"], "canGet")
        Box(L["Collection Bonus"], "bonus")
        root:CreateDivider()
        for _, k in ipairs(KEYS) do Box(TYPE[k], k, true) end
        root:CreateDivider()
        root:CreateButton(L["Reset filters"], Reset)
    end)
    sort:SetSelectionTranslator(function(sel) return L["Sort: %s"]:format(SORT[sel.data]) end)
    sort:SetupMenu(function(_, root)
        for _, k in ipairs({ "best", "name", "price" }) do
            root:CreateRadio(SORT[k], function() return cat.sort == k end, function()
                sort.Set(k)
                Apply(false)
            end, k)
        end
    end)
    function sort.Set(k)
        cat.sort = k
        sort:GenerateMenu()
    end
end

local function Fit()
    ui.bar:SetHeight(W.TextHeight("body") + 2 * SP.s)
end

function Page:Build(parent)
    -- The dropdowns build their menus at SetupMenu and again when shown, before Show runs, and read the view.
    cat = NewView()
    local bar = CreateFrame("Frame", nil, parent)
    ui.bar = bar
    bar:SetPoint("TOPLEFT")
    bar:SetPoint("TOPRIGHT")
    Fit()
    BuildToolbar(bar)
    local body = W.Well(parent)
    body:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -SP.xs)
    body:SetPoint("BOTTOMRIGHT")
    local head = S.Text(body, "body", "OVERLAY")
    ui.head = head
    head:SetPoint("TOPLEFT", LO.wellPad, -LO.wellPad)
    head:SetPoint("TOPRIGHT", -LO.wellPad, -LO.wellPad)
    head:SetJustifyH("LEFT")
    head:SetWordWrap(false)
    local fl = CreateFrame("Button", nil, body)
    ui.fl = fl
    fl:SetPoint("TOPLEFT", head, "BOTTOMLEFT")
    fl:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT")
    fl:SetScript("OnClick", Reset)
    fl.text = S.Text(fl, "body", "OVERLAY")
    fl.text:SetAllPoints()
    fl.text:SetJustifyH("LEFT")
    fl.text:SetWordWrap(false)
    local hidden = CreateFrame("Frame", nil, body)
    ui.hidden = hidden
    hidden:SetPoint("TOPLEFT", fl, "BOTTOMLEFT")
    hidden:SetPoint("TOPRIGHT", fl, "BOTTOMRIGHT")
    W.footerKind.build(hidden)
    -- Measured by its own size: the filter line is hidden whenever no filter is on.
    hidden:SetScript("OnSizeChanged", PaintFixed)
    local holder = CreateFrame("Frame", nil, body)
    holder:SetPoint("TOPLEFT", hidden, "BOTTOMLEFT", 0, -SP.xs)
    holder:SetPoint("BOTTOMRIGHT", -LO.wellPad, LO.wellPad)
    ui.grid = W.NewTileGrid(holder, Describe)
    ui.empty = W.NewEmptyState(holder)
end

-- A forward Show starts from the route's kind and seed, keeping only the sort; Back gives saved.
function Page:Show(route, saved)
    if saved then
        cat = saved.view
    else
        local seed = route.seed or {}
        local f = seed.filters or {}
        cat = NewView(seed.sort or cat.sort)
        cat.kind = KIND[route.key] and route.key or "all"
        if f.collected or f.notCollected then cat.coll, cat.notColl = f.collected == true, f.notCollected == true end
        cat.canGet, cat.bonus = f.canGet == true, f.bonus == true
        for k in pairs(cat.types) do cat.types[k] = f.sources == nil or f.sources[k] == true end
    end
    ui.sort.Set(cat.sort)
    drawn = true
    -- A check that started or published since the walk was last read changed it.
    if readGen ~= CG.WalkGen() or readVer ~= D.MemoVersion() then ReadWalk() end
    placeAt = nil
    local done = Apply(false)
    if saved then
        if done then ui.grid.box:ScrollToOffset(saved.scroll, true) else placeAt = saved.scroll end
    end
end

-- A forward Show builds a new view, so the one saved here is never touched again before Back gives it back.
function Page:Save()
    return { view = cat, scroll = ui.grid.box:GetDerivedScrollOffset() }
end

function Page:Hide()
    fill, placeAt = nil, nil
    B.HideTooltip()
end

-- The Browser closed: the records drawn without a walk, and the tiles' list when drawn from them, are built again when
-- next needed. The walk's records and orders stay for the reopen, and so do the catalog info read for each item
-- (bareInfo) and the price keys (golds, and the old ones standing in while a fight holds the reads), which would take a
-- frame, or a fill, to read again.
function Page:Closed()
    -- Tiles drawn from the walk stay up: a check that starts on the way back keeps them until it publishes.
    if shownFrom == sets.bare then
        shown, shownFrom = {}, nil
        closedAt = ui.grid and ui.grid.box:GetDerivedScrollOffset()
        if ui.grid then ui.grid:SetData(shown) end
    end
    if set ~= sets.walk then set = nil end
    bareList = nil
    sets.bare = { byId = {}, orders = {}, keys = {} }
end

-- Only Show, "data" and "return" read the walk. Layout and paint draw the shown tiles again; the rest bring the
-- records up to date (only what moved under them; data and names look at every name again), and may follow Hide
-- without a Show.
function Page:Refresh(reason)
    if not drawn then return end
    if reason == "layout" or reason == "paint" then
        if reason == "layout" then
            Fit()
            PaintHead()
            PaintLine(Words(cat))
            PaintFixed()
            ui.grid:SetData(shown, true)
        end
        W.RepaintRows(ui.grid)
    elseif reason ~= "zone" and reason ~= "stats" then
        if reason == "data" or reason == "return" then ReadWalk() end
        -- A check rebuilding the walk leaves the tiles drawn from the last one up, rather than Counting or the
        -- counting records in their place, until its publish draws again. The Hide switch is drawn at once.
        if fromWalk and reason ~= "hide" and CG.Checking() then return end
        local arrived = reason == "names" and B.NamesArrived() or nil
        Apply(true, reason == "data" or reason == "names" and not arrived, arrived, reason == "hide")
    end
end

-- A fill that waited for the end of combat goes on.
function Page:SetCombat(on)
    local j = fill
    if on or not (j and j.held) then return end
    j.held = nil
    C_Timer.After(0, function() Tick(j) end)
end

B.RegisterPage("catalog", Page)
