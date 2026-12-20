-- Browser router: pages and routes, opening and closing, coalesced refresh, events while shown, combat state
-- and the item tooltip. Delayed work checks B.Generation() first: it changes on every open and every close.
-- Page contract: Show(route, saved) gets saved only on Back. Hide tears down transient state, resets render
-- keys and keeps the route. Refresh may follow Hide without Show (UI restore) and must restore what Hide tore
-- down. Optional page hooks: Has(route) (a gone target falls back to its list home on Go, is dropped from Back,
-- and replaces the route with no history step on Refresh) and Closed() (the Browser hid, whatever page was up). The
-- header box belongs to the search page (Search.lua).
-- A route may carry list, the route it sits over (a vendor card over its list). Moving between a route and its
-- list, or between two routes over one list, on one page hides nothing and leaves the header box alone. Such a
-- page defines ListOf(route) (stored on the route as Transition runs; Resolved and GoNow's swap check run earlier
-- and read a row-supplied one) and CloseCard() (true when it closed a card). Its Show(route, saved, keep) hears
-- keep when the list is already up and must be left as it is.
local _, HA = ...

local B = HA.DecorBrowser
local L = HA.L
local Win = B.Window

BINDING_HEADER_HOMESTEAD = L["Homestead"]
-- The one binding toggles the options instead while the Browser is unavailable.
BINDING_NAME_HOMESTEAD_TOGGLE_BROWSER = HA.Constants.IsDecorBrowserAvailable()
    and L["Toggle Homestead Hub"] or L["Toggle options"]

local REFRESH_DELAY = 0.5
local DATA_EVENTS = {
    "OWNERSHIP_UPDATED", "SOURCE_CACHES_INVALIDATED", "ACTIVE_HOLIDAYS_CHANGED",
    "ACTIVE_ENDEAVOR_CHANGED", "HS_CATALOG_TRUE_WARM", "HS_CATALOG_READ_STATE",
}
B.DATA_EVENTS = DATA_EVENTS
local GAME_EVENTS = {
    "PORTRAITS_UPDATED", "COLOR_OVERRIDE_UPDATED", "COLOR_OVERRIDES_RESET",
    "ZONE_CHANGED_NEW_AREA", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED",
    "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
    "PLAYER_MONEY", "CURRENCY_DISPLAY_UPDATE", "BAG_UPDATE_DELAYED", "ACCOUNT_CHARACTER_CURRENCY_DATA_RECEIVED",
}
local TEXT_SCALE_EVENT = "TextSizeManager.OnTextScaleUpdated"

local State = {
    hideNA = false, inCombat = false, generation = 0, noPrewarm = false, catalogMemo = {},
}
B.State = State

local kindPage, kinds, frames, history = {}, {}, {}, {}
local curRoute

local function Current()
    return curRoute and kindPage[curRoute.kind]
end

local events, callbacks, textScaleOwner
local memoWipedAt
local opening = false

function B.Generation()
    return State.generation
end

local function Trace(operation, workload, fn, ...)
    return HA.PerformanceTrace:Measure(operation, workload, fn, ...)
end

-- Every saved write comes from a player action.
function B.Save(key, value)
    local s = B.Saved()
    if not s then return end
    s[key] = value
end

local function Shown()
    return Win.frame ~= nil and Win.frame:IsVisible() and not Win.closing
end
B.Shown = Shown

function B.Walk()
    return B.CanGet.Walk()
end

-- page = { Build(parent), Show(route, saved), Hide(), Refresh(reason), SetCombat(on), Save(), Has(route)? };
-- built once however many kinds it serves.
function B.RegisterPage(kind, page)
    if not kindPage[kind] then kinds[#kinds + 1] = kind end
    kindPage[kind] = page
end

-- The crumb: the page's home in the tree (its parent, then itself), never the path walked.
function B.Home(route)
    local kind, key = route.kind, route.key
    if kind == "vendor" then
        local v = B.Data.Vendor(route.id)
        return { { kind = "allVendors" }, { kind = "vendors", key = B.Data.VendorHome(v or {}) }, route }
    end
    local up = (kind == "item" or kind == "catalog" and key and key ~= "all") and { kind = "catalog", key = "all" }
        or kind == "vendors" and { kind = "allVendors" }
        or kind == "source" and { kind = "sources", key = key }
    return up and { up, route } or { route }
end

local function Gone(route)
    local page = kindPage[route.kind]
    return page and page.Has and not page:Has(route)
end

-- A route whose target is gone becomes the list it sits over, else its tree home, or Overview when that is
-- gone too.
local function Resolved(route)
    if not Gone(route) then return route end
    local home = route.list and not Gone(route.list) and route.list or B.Home(route)[1]
    return Gone(home) and { kind = "overview" } or home
end

local function SyncMemo()
    local version = B.Data.MemoVersion()
    if version ~= memoWipedAt then
        wipe(State.catalogMemo)
        memoWipedAt = version
    end
end

-- Other characters' currency amounts are asked for once per show (until the next hide), after a draw finds a
-- short part in a currency they could cover. The opening draw comes before OnShow.
local asked = false
local function AskAccount()
    if not asked and B.CanGet.NeedAccount() then
        asked = true
        HA.SourceManager:RequestOtherCharacterCurrencies()
    end
end

local function SameRoute(a, b)
    return a.kind == b.kind and a.key == b.key and a.id == b.id
end

-- The list a route sits over; a list sits over itself.
local function Over(route)
    return route.list or route
end

local function Transition(route, saved)
    local page = kindPage[route.kind]
    if not page then error("no page for the route kind " .. tostring(route.kind), 2) end
    if page.ListOf then route.list = page:ListOf(route) end
    local old = Current()
    -- A card and its list share a page: moving between them leaves the page and the header box as they are.
    local keep = old == page and not route.seed and (curRoute.list or route.list) ~= nil
        and SameRoute(Over(curRoute), Over(route))
    if old and not keep then old:Hide() end
    if old and old ~= page then frames[curRoute.kind]:Hide() end
    curRoute = route
    frames[route.kind]:Show()
    if not keep then Win.SetSearch(route.seed and route.seed.search) end
    -- The crumb bar comes and goes with the route's depth and the history, so both are set before the page
    -- measures its room.
    Win.SetBack(#history > 0)
    Win.SetCrumb(B.Home(route))
    page:Show(route, saved, keep)
    Win.SelectNav(route)
    page:SetCombat(State.inCombat)
    AskAccount()
    return keep
end

-- top: a jump to the top of a hierarchy (tree row, crumb) starts fresh, so Back shows only after going into something.
local function GoNow(route, top)
    route = Resolved(route)
    if top then wipe(history) end
    if curRoute and SameRoute(curRoute, route) then
        local page = Current()
        Win.SetBack(#history > 0)
        if route.seed then
            Win.SetSearch(route.seed.search)
            page:Show(route)
        else
            page:Refresh("route")
        end
        Win.SelectNav(route)
        return
    end
    -- Another card over the same list takes the card's place.
    local swap = curRoute and curRoute.list and route.list and SameRoute(curRoute.list, route.list)
    if curRoute and not top and not swap then
        history[#history + 1] = {
            { kind = curRoute.kind, key = curRoute.key, id = curRoute.id, list = curRoute.list }, Current():Save(),
        }
        if #history > 40 then table.remove(history, 1) end
    end
    Transition(route)
end

local function Traced(route, fn, ...)
    SyncMemo()
    Trace("browser_page_show", route.kind, fn, route, ...)
end

function B.Go(route)
    Traced(route, GoNow)
end

function B.GoTop(route)
    Traced(route, GoNow, true)
end

-- False when there was nothing to go back to.
function B.Back()
    local entry
    repeat entry = table.remove(history) until not entry or not Gone(entry[1])
    if entry then Traced(entry[1], Transition, entry[2]) else Win.SetBack(false) end
    return entry ~= nil
end

local function Replace(route)
    Transition(Resolved(route))
end

-- Closes a route that sits over a list. When the step before it is that list this is Back; otherwise the
-- list takes the route's place with no history step. False when the route sits over nothing.
function B.CloseOver()
    local over = curRoute and curRoute.list
    if not over then return false end
    local top = history[#history]
    if top and SameRoute(top[1], over) and not Gone(top[1]) then B.Back() else Traced(over, Replace) end
    return true
end

local function SetCombat(inCombat)
    State.inCombat = inCombat
    local done = {}
    for _, kind in ipairs(kinds) do
        local page = kindPage[kind]
        if not done[page] then
            done[page] = true
            page:SetCombat(inCombat)
        end
    end
end

function B.SetHideNA(on)
    State.hideNA = on
    B.Save("hideNA", on)
    local page = Current()
    if page then page:Refresh("hide") end
end

-- Pending refresh: stale (data changed: ask for a check), wallet (money, a currency or a bag changed: judge again,
-- no walk), walletPaint (account data arrived: draw again), plain (any other request), prewarm (a data change may
-- ask for the vendor-count fill; a fill-only repaint must not, or fill and repaint loop). Names have their own
-- redraw (RequestNames).
local timer
local stale, wallet, walletPaint, plain, prewarm = false, false, false, false, false

-- Item or creature names that arrived are drawn on the next frame, every arrival before it in the one redraw. A
-- names redraw sorts the page again, so a stream of arrivals redraws at most once per NAMES_GAP. The redraw is told
-- which items were named (B.NamesArrived), or false after a creature's name or more than NAMES_CAP items.
local NAMES_GAP, NAMES_CAP = 0.1, 64
local namesTimer, namesAt, namesFor
local arrived, arrivedN = {}, 0

local function ClearPending()
    if timer then timer:Cancel() end
    if namesTimer then namesTimer:Cancel() end
    timer, namesTimer, namesAt = nil, nil, nil
    arrived, arrivedN = {}, 0
    stale, wallet, walletPaint, plain, prewarm = false, false, false, false, false
end

local function Repaint(reason)
    SyncMemo()
    local at = curRoute
    if Gone(at) then
        -- The card's close uses up the step that opening it added, as every other close does.
        local top = history[#history]
        if at.list and top and SameRoute(top[1], at.list) then history[#history] = nil end
        local kept = Transition(Resolved(at))
        -- A card closed onto its list, which stayed up as it was, is redrawn by the data that removed it. Any
        -- other fall-back was drawn fresh.
        if not (at.list and kept) then return end
    end
    Current():Refresh(reason)
    AskAccount()
end

-- The item page's 3D preview: on unless the player turned it off.
function B.Model3D()
    local s = B.Saved()
    return not s or s.model3D ~= false
end

-- The Options checkbox. A browser that was never opened builds nothing; a shown one draws its page again.
function B.SetModel3D(on)
    B.Save("model3D", on)
    if Shown() and curRoute then Repaint("paint") end
end

-- A finished check draws the page again with what it found.
function B.RepaintData()
    if Shown() and curRoute then Trace("browser_refresh", "data", Repaint, "data") end
end

-- A data change asks for a check here, at most once per coalesced refresh, in combat too; pages show Counting
-- until the check publishes, except that the Catalog and Overview keep what the last finished check drew. A wallet
-- change judges the offers again and draws only if one changed.
local function RunRefresh()
    local wasStale, allowed, moved, account, other = stale, prewarm, wallet, walletPaint, plain
    timer = nil
    stale, wallet, walletPaint, plain, prewarm = false, false, false, false, false
    if not (Shown() and curRoute) then return end
    if wasStale then B.CanGet.Recheck() end
    local reason = wasStale and "data" or nil
    local changed = moved and not B.CanGet.Building() and Trace("browser_rejudge", nil, B.CanGet.Rejudge)
    reason = reason or (changed or account) and "wallet" or other and "stats"
    if not reason then return end
    State.noPrewarm = not allowed
    Trace("browser_refresh", reason, Repaint, reason)
    State.noPrewarm = false
end

-- Coalesces bursts into one refresh half a second later, if shown. fromStatsFill must not ask for another
-- fill; newData asks for a check; fromWallet is a wallet event's request, which draws only for a change.
function B.RequestRefresh(fromStatsFill, newData, fromWallet)
    if not fromStatsFill then prewarm = true end
    if not fromWallet then plain = true end
    if newData then stale = true end
    if timer then return end
    timer = C_Timer.NewTimer(REFRESH_DELAY, RunRefresh)
end

-- The kept entries take their names before the page draws, so the can-get order sorts by them.
local function RunNames()
    namesTimer = nil
    if not (Shown() and curRoute) then return end
    namesAt = GetTime()
    B.CanGet.RefreshNames()
    namesFor, arrived, arrivedN = arrived, {}, 0
    Trace("browser_refresh", "names", Repaint, "names")
    namesFor = nil
end

function B.NamesArrived()
    return namesFor
end

local function RequestNames()
    if namesTimer then return end
    namesTimer = C_Timer.NewTimer(namesAt and math.max(namesAt + NAMES_GAP - GetTime(), 0) or 0, RunNames)
end

local function BuildCallbacks()
    callbacks = {
        -- What changed is the always-on listener's to record (CanGet); this only asks for the check.
        data = function() if Shown() then B.RequestRefresh(false, true) end end,
        scan = function(record)
            if Shown() and HA.BadgeCalculation:ScanMatters(record) then
                -- A scan adds sources without SOURCE_CACHES_INVALIDATED.
                B.CanGet.ResetFactionOnly()
                B.RequestRefresh(false, true)
            end
        end,
        stats = function() if Shown() then B.RequestRefresh(true) end end,
        quests = function() if Shown() and curRoute and curRoute.kind == "overview" then B.RequestRefresh(true) end end,
        names = function()
            arrived = false
            RequestNames()
        end,
        itemName = function(itemID)
            B.Data.NameArrived()
            if arrived and not arrived[itemID] then
                arrived[itemID], arrivedN = true, arrivedN + 1
                if arrivedN > NAMES_CAP then arrived = false end
            end
            RequestNames()
        end,
    }
    textScaleOwner = {}
end

local function OnEvent(_, event, arg1, arg2)
    if not Shown() then return end
    if event == "PLAYER_REGEN_DISABLED" then
        SetCombat(true)
    elseif event == "PLAYER_REGEN_ENABLED" then
        Win.AssertPropagation()
        SetCombat(false)
        B.CanGet.Resume()
    elseif event == "UI_SCALE_CHANGED" or event == "DISPLAY_SIZE_CHANGED" then
        Win.Fit()
        Repaint("layout")
    elseif event == "ZONE_CHANGED_NEW_AREA" then
        Repaint("zone")
    elseif event == "PLAYER_MONEY" or event == "BAG_UPDATE_DELAYED" then
        wallet = true
        B.RequestRefresh(true, false, true)
    elseif event == "CURRENCY_DISPLAY_UPDATE" then
        -- A nil currencyType could be any currency.
        if B.CanGet.HasReadCurrency(arg1) then
            wallet = true
            B.RequestRefresh(true, false, true)
        end
    elseif event == "ACCOUNT_CHARACTER_CURRENCY_DATA_RECEIVED" then
        walletPaint = true
        B.CanGet.AccountData()
        B.RequestRefresh(true, false, true)
    else
        Repaint("paint")
    end
end

local function OnTextScale()
    if not Shown() then return end
    Win.OnTextScale()
    Repaint("layout")
end

local function OnShow()
    for _, name in ipairs(DATA_EVENTS) do HA.Events:RegisterCallback(name, callbacks.data) end
    HA.Events:RegisterCallback("VENDOR_SCANNED", callbacks.scan)
    HA.Events:RegisterCallback("HS_VENDOR_STATS_WARMED", callbacks.stats)
    HA.Events:RegisterCallback("NPC_NAMES_ARRIVED", callbacks.names)
    HA.Events:RegisterCallback("DECOR_QUESTS_CHANGED", callbacks.quests)
    HA.Events:RegisterCallback("ITEM_NAME_ARRIVED", callbacks.itemName)
    HA.Events:RegisterCallback("SOURCE_CACHES_INVALIDATED", B.CanGet.ResetFactionOnly)
    B.CanGet.ResetFactionOnly()
    for _, name in ipairs(GAME_EVENTS) do events:RegisterEvent(name) end
    EventRegistry:RegisterCallback(TEXT_SCALE_EVENT, OnTextScale, textScaleOwner)
    Win.AssertPropagation()
    Win.CheckTextScale()
    Win.Fit()
    if opening then return end
    -- Back from Alt+Z, with or without an OnHide before it: the generation moves so a cached page and a running
    -- check are not trusted, and the open's reads are made again before the one draw.
    SetCombat(InCombatLockdown())
    State.generation = State.generation + 1
    ClearPending()
    B.Data.WipeCatalogMemo()
    B.CanGet.AccountData()
    if not B.CanGet.Recheck() then
        Trace("browser_rejudge", nil, B.CanGet.Rejudge)
        B.CanGet.RefreshNames()
    end
    if curRoute then Trace("browser_refresh", "return", Repaint, "return") end
end

local function OnHide()
    for _, name in ipairs(DATA_EVENTS) do HA.Events:UnregisterCallback(name, callbacks.data) end
    HA.Events:UnregisterCallback("VENDOR_SCANNED", callbacks.scan)
    HA.Events:UnregisterCallback("HS_VENDOR_STATS_WARMED", callbacks.stats)
    HA.Events:UnregisterCallback("NPC_NAMES_ARRIVED", callbacks.names)
    HA.Events:UnregisterCallback("DECOR_QUESTS_CHANGED", callbacks.quests)
    HA.Events:UnregisterCallback("ITEM_NAME_ARRIVED", callbacks.itemName)
    HA.Events:UnregisterCallback("SOURCE_CACHES_INVALIDATED", B.CanGet.ResetFactionOnly)
    events:UnregisterAllEvents()
    asked = false
    EventRegistry:UnregisterCallback(TEXT_SCALE_EVENT, textScaleOwner)
    ClearPending()
    B.CanGet.CancelJob()
    for _, page in pairs(kindPage) do
        if page.Closed then page:Closed() end
    end
    Win.closing = false
    local page = Current()
    if page then page:Hide() end
    B.HideTooltip()
    State.generation = State.generation + 1
end

local function Build()
    BuildCallbacks()
    local f = Win.Build({
        OnShow = OnShow, OnHide = OnHide,
        Close = function() B:Close() end,
        Help = function() B.Go({ kind = "overview", seed = { showTip = true } }) end,
        CloseCard = function()
            local page = Current()
            return page and page.CloseCard and page:CloseCard()
        end,
        Search = B.SearchNow, Filter = B.SearchTyped, Focus = B.SearchFocus,
        HideNA = B.SetHideNA,
    })
    events = CreateFrame("Frame", nil, f)
    events:SetScript("OnEvent", OnEvent)
    local built = {}
    for _, kind in ipairs(kinds) do
        local page = kindPage[kind]
        if not built[page] then
            local frame = CreateFrame("Frame", nil, Win.host)
            frame:SetAllPoints()
            frame:Hide()
            built[page] = frame
            page:Build(frame)
        end
        frames[kind] = built[page]
    end
    local s = B.Saved()
    State.hideNA = s and s.hideNA == true or false
end

local function OpenNow()
    if not Win.frame then Build() end
    B.Facts.Here()
    SetCombat(InCombatLockdown())
    Win.hideNA:SetChecked(State.hideNA)
    Win.CheckTextScale()
    State.generation = State.generation + 1
    opening = true
    wipe(history)
    if curRoute then Current():Hide() frames[curRoute.kind]:Hide() end
    curRoute = nil
    -- A reopen during the close animation hides nothing first, so a refresh can still be pending: whatever it was
    -- for, everything is checked.
    if timer or stale then B.CanGet.MarkAll() end
    ClearPending()
    -- Copy counts are read again; the walk is checked again only for what changed while closed. With nothing to
    -- check, the wallet and the names are still read again, as a check would.
    B.Data.WipeCatalogMemo()
    B.CanGet.AccountData()
    if not B.CanGet.Recheck() then
        Trace("browser_rejudge", nil, B.CanGet.Rejudge)
        B.CanGet.RefreshNames()
    end
    B.Go({ kind = "overview" })
    Win.PlayOpen()
    opening = false
end

local function Ready()
    return HA.Addon and HA.Addon._enabled and not HA.__collisionStandDown and B.Data.IsReady()
end

function B:Open()
    if Shown() then return end
    if not Ready() then
        local msg = L["The Homestead Hub opens once Homestead has finished loading."]
        if HA.Addon and HA.Addon.Print then HA.Addon:Print(msg) else print(msg) end
        return
    end
    Trace(Win.frame and "browser_reopen" or "browser_first_open", nil, OpenNow)
end

function B:Close()
    if not Win.frame then return end
    B.HideTooltip()
    Win.PlayClose()
end

function B:Toggle()
    if Shown() then self:Close() else self:Open() end
end

local tooltip

function B.Tooltip()
    if not tooltip then
        tooltip = CreateFrame("GameTooltip", "HomesteadBrowserTooltip", UIParent, "GameTooltipTemplate")
        -- The side panel's tooltip flags: the format (Tooltips.lua DetectContext) and the managed tooltip the
        -- item post-call decorates when SetItemByID stands in for the game's item lines.
        tooltip.isHomesteadPanelTooltip = true
        tooltip.isHomesteadManagedTooltip = true
    end
    return tooltip
end

function B.HideTooltip()
    if tooltip then tooltip:Hide() end
end

function B.HideTooltipFor(owner)
    if tooltip and tooltip:IsShown() and tooltip:GetOwner() == owner then tooltip:Hide() end
end

-- The game's own tooltip for a hyperlink (achievement, quest). A nil or empty link leaves no box.
function B.ShowLinkTooltip(owner, link)
    local tip = B.Tooltip()
    tip:SetOwner(owner, "ANCHOR_RIGHT")
    if link then tip:SetHyperlink(link) end
    if tip:NumLines() == 0 then tip:Hide() else tip:Show() end
end

-- A label in gold and its value in white, as Blizzard's tooltips pair them.
local function Pair(tip, label, value)
    local gold = NORMAL_FONT_COLOR
    tip:AddDoubleLine(label, tostring(value), gold.r, gold.g, gold.b, 1, 1, 1)
end

-- Off, a tile's right-click opens the item page as its left-click does.
B.dashboardClick = true

-- The decor ID a tile's right-click opens in the Housing Dashboard, or nil when it opens the item page.
function B.DashboardID(itemID)
    if not B.dashboardClick or InCombatLockdown() or B.Data.RoomID(itemID) or PlayerIsTimerunning()
            or not C_Housing.IsHousingServiceEnabled() or not LinkUtil.IsLinkHandlerRegistered(LinkTypes.HousingDecor) then
        return nil
    end
    return B.Data.RecordID(itemID)
end

-- Opens the item in the Housing Dashboard through the game's own decor link; false when it can't.
function B.OpenInCatalog(itemID)
    local id = B.DashboardID(itemID)
    if not id then return false end
    if not HousingDashboardFrame then pcall(C_AddOns.LoadAddOn, "Blizzard_HousingDashboard") end
    if not HousingDashboardFrame then return false end
    SetItemRef("housingdecor:" .. id, "", "LeftButton")
    return true
end

-- A room plan is not decor, so the shared block skips it: its state and shared source line stand in, under the
-- same tooltip options as the block (additions off hides both; showOwned and showSource each hide their line).
local function AddRoomPlanLines(tip, itemID, npcID)
    local db = HA.Addon and HA.Addon.db and HA.Addon.db.profile.tooltip
    if db and not db.enabled then return end
    if not db or db.showOwned ~= false then
        local state, arg = B.ItemState(itemID, npcID)
        local words = state and B.Widgets.StateWords(state, arg)
        if words then
            local c = B.Style.state[state].color
            tip:AddLine(words, c[1], c[2], c[3])
        end
    end
    if not db or db.showSource ~= false then
        local primary = npcID and { source = B.Data.VendorSource(npcID) } or B.CanGet.Primary(itemID)
        tip:AddLine(HA.FormatSourceLine(primary and primary.source), 1, 1, 1, true)
    end
end

-- The game's own item lines, then the [Homestead] block as the side panel renders it (the tooltip is flagged for
-- that format; a vendor's npcID scopes the block through the owner frame). The counts and click hints are the
-- browser's own, after a room plan's state and source. tile: the click hints end the tooltip.
function B.ShowItemTooltip(owner, itemID, npcID, tile)
    local d = B.Data.TooltipData(itemID, npcID, State.catalogMemo)
    local tip = B.Tooltip()
    local gold = NORMAL_FONT_COLOR

    tip:SetOwner(owner, "ANCHOR_RIGHT")
    owner.npcID = npcID -- the block reads the vendor scope from the owner; none of an earlier hover stays
    HA.SetManagedItemTooltip(tip, itemID)
    if B.Data.RoomID(itemID) then AddRoomPlanLines(tip, itemID, npcID) end
    if d.active then tip:AddLine(L["Active Now: %s"]:format(d.active), unpack(B.Style.color.badge)) end
    -- A ware a vendor card lists outside its count says why.
    if owner.d and owner.d.mark then tip:AddLine(owner.d.mark, 1, 1, 1) end
    tip:AddLine(L["Collection"], gold.r, gold.g, gold.b)
    if d.counts then
        Pair(tip, L["Placed"], d.counts.placed)
        Pair(tip, L["In storage"], d.counts.stored)
        if d.counts.redeemable > 0 then Pair(tip, L["Not yet redeemed"], d.counts.redeemable) end
    else
        tip:AddLine(L["Counts not loaded yet"], 1, 1, 1)
    end
    if tile then
        tip:AddLine(" ")
        tip:AddLine(L["Left-click: details"], gold.r, gold.g, gold.b)
        if B.DashboardID(itemID) then
            tip:AddLine(L["Right-click: open in the Housing Dashboard"], gold.r, gold.g, gold.b)
        elseif InCombatLockdown() and not B.Data.RoomID(itemID) then
            tip:AddLine(L["Right-click: Housing Dashboard unavailable in combat"], 1, 1, 1, true)
        end
    end
    tip:Show()
end
