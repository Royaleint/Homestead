-- What this character owns and can get now. Ownership comes from CatalogStore's shared read, kept per memo
-- version: nothing here writes to it.
local _, HA = ...

local B = HA.DecorBrowser
local L = HA.L
local D = B.Data
local Facts = B.Facts

local CG = {}
B.CanGet = CG

local function Memo()
    return B.State and B.State.catalogMemo
end

-- "owned", "notOwned" or nil (unknown), and the catalog entry, from the shared read.
local function Own(itemID, memo)
    local state, info = D.Ownership(itemID, memo)
    return state ~= "unknown" and state or nil, info
end

local VERDICT_OF = { idle = "unlisted", faction = "faction", purchasable = "can", unobtainable = "unobtainable" }

local function Verdict(itemID, npcID, vendor, own)
    if own ~= "notOwned" then return own == "owned" and "owned" or "unknown" end
    if not (npcID and vendor) then return "unknown" end
    local state, knownUnmet = HA.BadgeCalculation:WareState(itemID, vendor, nil, true)
    return VERDICT_OF[state] or "locked", state == "locked" and knownUnmet
end

-- Whether this currency (any currency when nil) has been read since the wallet was last reset.
function CG.HasReadCurrency(currencyID)
    return HA.BadgeCalculation:WalletHasRead(currencyID)
end

-- Whether a currency moves between the account's characters, asked once per walk, and whether a reachable offer
-- is short in one: then the browser asks for the other characters' amounts.
local transferable, needAccount = {}, false
local function Transferable(id)
    local t = transferable[id]
    if t == nil then
        t = HA.SourceManager:IsCurrencyTransferable(id)
        transferable[id] = t
    end
    return t
end

-- The holder hint per short currency, kept until account data arrives or the wallet changes.
local holders = {}
local function Hint(id)
    local h = holders[id]
    if h == nil then
        h = false
        if Transferable(id) then
            -- The currency's icon names which one the amount is in.
            local name, n, icon = HA.SourceManager:GetOtherCharacterCurrency(id)
            if name then
                -- White, so it reads as information inside the red shortfall.
                local text = L["(%1$s has %2$s)"]:format(name, (icon and "|T" .. icon .. ":0|t " or "") .. n)
                h = B.Style.Colored(B.Style.color.body, text)
            end
        end
        holders[id] = h
    end
    return h
end

local entries = {}

-- Wallet text changes bump gen. Only a new judgment also bumps verdictGen for sorting.
local gen, verdictGen = 0, 0
function CG.Gen() return gen end
function CG.VerdictGen() return verdictGen end

-- Account data can change while closed. Drop the hints without judging the offers again.
function CG.AccountData()
    gen = gen + 1
    wipe(holders)
    for _, e in pairs(entries) do e.st = nil end
end

local NONE = {}

-- The wallet rule is BadgeCalculation's; a reachable offer's judgment also learns whether a short currency
-- moves between the account's characters.
local function OnShort(id)
    if not needAccount then needAccount = Transferable(id) end
end

local function PayBundle(cost, out, judging)
    return HA.BadgeCalculation:WalletPayBundle(cost, out, judging and OnShort or nil)
end

local function Pay(cost, out, judging)
    return HA.BadgeCalculation:WalletPay(cost, out, judging and OnShort or nil)
end

function CG.IsShort(cost)
    return Pay(cost) == "short"
end

-- A bundle's short parts as words and their count, the shared formatter's shape.
local function ShortParts(bundle)
    local out = {}
    if bundle then PayBundle(bundle, out) end
    local words = HA.VendorData:FormatCost(out)
    local n = (out.gold and 1 or 0) + #(out.currencies or NONE) + #(out.items or NONE)
    for _, c in ipairs(out.currencies or NONE) do
        local hint = Hint(c.id)
        if hint then return words .. " " .. hint, n end
    end
    return words, n
end

function CG.ShortWords(cost)
    if cost and cost.alternatives and cost.alternatives[1] then
        return HA.VendorData:FormatCost(cost, "legacy", ShortParts)
    end
    return (ShortParts(cost))
end

local VERDICT = { paid = "can", short = "short", unknown = "unpriced" }
local PAY = { short = "short", unpriced = "unknown" }

local walk, version, seenGen = nil, nil, 0

-- Keep changes while closed until a new check starts.
local job, walkGen = nil, 0
local CHANGED_CAP = 256
local dirty = { all = false, items = {}, n = 0 }

-- A new memo version invalidates both the published walk and unfinished checks.
local function Fresh()
    local v = D.MemoVersion()
    if v == version then return end
    version, walk, job = v, nil, nil
    dirty.all = true
    needAccount = false
    wipe(entries)
    wipe(holders)
    wipe(transferable)
    HA.BadgeCalculation:WalletReset()
    seenGen = HA.BadgeCalculation:WalletGen()
    if B.Shown() then B.RequestRefresh(false, true) end
end

function CG.NeedAccount()
    Fresh()
    return needAccount
end

local function OfferCost(itemID, npcID, vendor)
    local e = CG.Entry(itemID)
    local o = e and e.reach and e.reach[npcID]
    if o then return o.cost end
    vendor = vendor or HA.VendorData:GetVendorAnySeason(npcID)
    return vendor and HA.SourceManager:GetVendorItemCost(itemID, vendor)
end

-- One vendor's offer: requirements first, then payment.
function CG.Offer(itemID, npcID)
    if D.ReadState() ~= "ready" then return "unknown" end
    local vendor = npcID and HA.VendorData:GetVendorAnySeason(npcID)
    local verdict = Verdict(itemID, npcID, vendor, (Own(itemID, Memo())))
    if verdict ~= "can" then return verdict end
    return VERDICT[Pay(OfferCost(itemID, npcID, vendor))]
end

local PRIORITY = { can = 1, short = 2, unpriced = 3, locked = 4, unlisted = 5, faction = 6, unobtainable = 7, unknown = 8 }

local SOURCE_KEYS = { "vendors", "achievements", "quests", "professions", "drops", "events", "shop", "talebound" }
CG.SOURCE_KEYS = SOURCE_KEYS

function CG.LowGold(...) return HA.BadgeCalculation:LowGold(...) end

-- Keep the last faction answer across resets so an interrupted check never asks every item in one frame.
local factionOnly, factionWas = {}, {}
function CG.ResetFactionOnly()
    wipe(factionOnly)
end

local function FactionOnly(itemID)
    local only = factionOnly[itemID]
    if only == nil then
        only = HA.SourceManager:IsOtherFactionOnly(itemID)
        factionOnly[itemID], factionWas[itemID] = only, only
    end
    return only
end
CG.AskFactionOnly = FactionOnly

-- The answer without asking: the current one, else the last one known, else nil.
function CG.KnownFactionOnly(itemID)
    local only = factionOnly[itemID]
    if only == nil then only = factionWas[itemID] end
    return only
end

local function Consider(e, SM, npcID, vendor, cost, best)
    local verdict, knownUnmet = Verdict(e.itemID, npcID, vendor, "notOwned")
    local event = HA.VendorData:GetHolidayEvent(npcID)
    -- For a locked offer, false means an unresolved requirement and nil a purchase flag alone.
    if verdict == "unknown" or verdict == "locked" and knownUnmet == false then e.uncertain = true end
    if verdict == "can" then
        -- A source with no cost, and every event vendor, asks the resolver.
        cost = cost or SM:GetVendorItemCost(e.itemID, vendor)
        e.reach, e.canBy = e.reach or {}, e.canBy or {}
        e.reach[npcID] = { npcID = npcID, mapID = (Facts.Place(vendor)), event = event, cost = cost }
        return best
    elseif verdict == "locked" then
        e.locked = e.locked or {}
        e.locked[#e.locked + 1] = npcID
        if knownUnmet then
            e.knownLocked = e.knownLocked or {}
            e.knownLocked[npcID] = true
        end
    elseif verdict == "unlisted" and event then
        e.event, e.eventAt = event, npcID
    end
    if not best or PRIORITY[verdict] < PRIORITY[best] then return verdict end
    return best
end

-- Judges each reachable offer against the wallet; the verdict is the best of theirs and the rest's.
local function Settle(e)
    local verdict = e.rest
    if e.reach then
        wipe(e.canBy)
        for npcID, o in pairs(e.reach) do
            o.pay = Pay(o.cost, nil, true)
            -- Gold only: a gold option this wallet can pay; else, unless paid another way, the cheapest one.
            local low = CG.LowGold(o.cost, true)
            if not low and o.pay ~= "paid" then low = CG.LowGold(o.cost) end
            o.price, o.gold = low, low ~= nil
            local v = VERDICT[o.pay]
            if v == "can" then e.canBy[npcID] = o end
            if not verdict or PRIORITY[v] < PRIORITY[verdict] then verdict = v end
        end
    end
    e.verdict = verdict
end

-- Re-read known wallet keys; only a change settles entries and drops their derived verdicts.
function CG.Rejudge()
    Fresh()
    local BC = HA.BadgeCalculation
    BC:WalletReread()
    if BC:WalletGen() == seenGen then return false end
    seenGen = BC:WalletGen()
    gen, verdictGen = gen + 1, verdictGen + 1
    wipe(holders)
    for _, e in pairs(entries) do
        e.st = nil
        if e.reach then Settle(e) end
    end
    if walk then walk.ranked = nil end
    return true
end

-- The shipped item rows of each source type other than vendors, by Sources type.
local function SourceTables()
    local out = {}
    for _, key in ipairs(SOURCE_KEYS) do
        local t = key ~= "vendors" and HA.SourceManager:GetSourceTable(key)
        if t then out[key] = t end
    end
    return out
end

-- Offers are evaluated only for uncollected items; no other item reaches a vendor check.
local function Evaluate(itemID, SM, memo, tables, walking)
    local own, info = Own(itemID, memo)
    local e = { itemID = itemID, info = info, own = own, name = D.ItemName(itemID, info), src = {} }
    local bonus = info and info.firstAcquisitionBonus or 0
    e.bonus = own == "notOwned" and bonus > 0 and bonus or nil
    e.src.vendors = SM:IsVendorItem(itemID) or nil
    for key, t in pairs(tables) do
        if t[itemID] then e.src[key] = true end
    end
    e.factionOnly = FactionOnly(itemID)
    if own ~= "notOwned" then
        e.verdict = own == "owned" and "owned" or "unknown"
        return e
    end
    local best, achievement, event
    for _, s in ipairs(SM:GetAllSources(itemID) or {}) do
        if s.type == "vendor" then
            local d = s.data or {}
            best = Consider(e, SM, d.npcID, d.vendor, d.cost, best)
        elseif s.type == "achievement" and not achievement and s.data and s.data.achievementID then
            achievement = s.data.achievementID
        elseif s.type ~= "event" or not (s.data and s.data.vendorName) then
            e.other = true
        else event = s.data.event end
    end
    -- Only the general result depends on both routes. Keep the achievement page and seller counts independent.
    if achievement and not e.other then
        e.other = true
        if walking and not e.reach and not e.uncertain and not e.event and (best == "locked" or best == "faction") then
            e.rewardLocked = SM:IsRequirementMet({ type = "achievement", id = achievement }) == false
        end
    end
    -- An event's own item waits for it, as an off-season ware does.
    if event and not (best or e.other or D.EventActive(event)) then best, e.event = "unlisted", event end
    e.rest = best
    Settle(e)
    return e
end

-- Copy counts can change without ownership updates.
function CG.Rec(e) return e.own and D.CatalogInfo(e.itemID, Memo()) or e.info or NONE end

-- Kept catalog record, even before publish.
function CG.KeptInfo(itemID)
    local e = entries[itemID]
    return e and e.info
end

-- reach holds offers by NPC, canBy the paid subset. knownLocked records proven seller gates.
-- An uncertain or returning seller keeps the reward visible. Only the walk sets rewardLocked.
-- A peek never evaluates. The second return flags a new ware outside the walk.
function CG.Entry(itemID, peek)
    if D.ReadState() ~= "ready" then return nil end
    local e = entries[itemID]
    if not e and not peek then
        e = Evaluate(itemID, HA.SourceManager, Memo(), SourceTables())
        entries[itemID] = e
        return e, true
    end
    return e
end

local function Add(t, n, got)
    t.total, t.owned = t.total + n, t.owned + (got and n or 0)
end

-- True while the walk is being rebuilt or has not been built; D.ReadState shows "counting" then.
function CG.Building()
    Fresh()
    return job ~= nil or walk == nil
end

-- True while a check runs, not when there is merely no walk yet: a cold scanner still reads from the saved record.
function CG.Checking()
    return job ~= nil
end

-- The published walk; nil while one is being built or the collection cannot be read. It never builds one inline:
-- a check does that, a slice per frame.
function CG.Walk()
    if D.ReadState() ~= "ready" then return nil end
    return walk
end

-- Moves each time a name lands on a kept entry, so a page that sorted by the old names can tell.
local renamed = 0
function CG.Renamed() return renamed end

function CG.RefreshNames()
    Fresh()
    if not walk then return false end
    local arrived = false
    for itemID, e in pairs(entries) do
        if not e.name then
            e.name = D.ItemName(itemID, e.info)
            arrived = arrived or e.name ~= nil
        end
    end
    if arrived then walk.ranked, renamed = nil, renamed + 1 end
    return arrived
end


local function BestOffer(offers, where, pay)
    local best
    for _, o in pairs(offers) do
        if (not pay or o.pay == pay) and (not best or HA.BadgeCalculation.OfferBefore(o, best, where)) then best = o end
    end
    return best
end

-- "Get it" for a can-get-now entry, for where the player is now; never kept on the entry.
function CG.Best(e)
    return e.verdict == "can" and BestOffer(e.canBy, Facts.Here()) or nil
end

-- Best overall, from no zone; Rank sets e.eventPaid and e.lowGold.
local function Before(a, b)
    if a.eventPaid ~= b.eventPaid then return a.eventPaid end
    if (a.bonus ~= nil) ~= (b.bonus ~= nil) then return a.bonus ~= nil end
    if (a.lowGold ~= nil) ~= (b.lowGold ~= nil) then return a.lowGold ~= nil end
    if a.lowGold ~= b.lowGold then return a.lowGold < b.lowGold end
    if (a.name ~= nil) ~= (b.name ~= nil) then return a.name ~= nil end
    if a.name then
        local c = HA.CompareNames(a.name, b.name)
        if c ~= 0 then return c < 0 end
    end
    return a.itemID < b.itemID
end

-- The best paid offer, else the vendor the item's state names, else the first own-faction vendor.
function CG.Primary(itemID, sources)
    sources = sources or D.ItemSources(itemID)
    local e = CG.Entry(itemID)
    local best = e and CG.Best(e)
    local at = best and best.npcID or e and select(3, B.ItemState(itemID))
    local own, first
    for _, s in ipairs(sources) do
        local v = s.type == "vendor" and s.npcID and D.Vendor(s.npcID)
        if v and at and s.npcID == at then return s end
        if v then
            own = own or not D.IsOppositeFaction(v) and s or nil
            first = first or s
        end
    end
    if at then
        local v = D.Vendor(at) or {}
        local _, zone, subzone = Facts.Place(v)
        return { type = "vendor", npcID = at, name = HA.VendorData:GetVendorName(v), zone = zone, subzone = subzone, price = D.Price(itemID, v),
            source = D.VendorSource(at) }
    end
    return own or first or sources[1]
end

function CG.Rank()
    local w = CG.Walk()
    if not w then return nil end
    if w.ranked then return w.ranked end
    local out = {}
    for _, e in ipairs(w.list) do
        if e.verdict == "can" then
            e.eventPaid, e.lowGold = false, nil
            for _, o in pairs(e.canBy) do
                if o.event ~= nil then e.eventPaid = true end
                if o.gold and (not e.lowGold or o.price < e.lowGold) then e.lowGold = o.price end
            end
            out[#out + 1] = e
        end
    end
    table.sort(out, Before)
    w.ranked = out
    return out
end

-- The unmet requirement texts at the easiest of these locked vendors (fewest unmet, ties in source
-- order; a vendor with none unmet doesn't count), and that vendor.
local function Easiest(itemID, npcIDs)
    local best, at
    for _, npcID in ipairs(npcIDs or {}) do
        local unmet = {}
        for _, r in ipairs(D.Requirements(itemID, npcID)) do
            if r.met ~= true then unmet[#unmet + 1] = r.text end
        end
        if unmet[1] and not (best and #best <= #unmet) then best, at = unmet, npcID end
    end
    return best, at
end

-- Locked items and their vendors don't depend on the wallet: a re-judge keeps the answer.
local function EasiestOf(e)
    local easy = e.easy
    if not easy then
        easy = { Easiest(e.itemID, e.locked) }
        e.easy = easy
    end
    return easy[1]
end

local STEP = { short = 1, unpriced = 2, locked = 3 }

-- The Summary's rows: up to three can-get-now entries, then dimmed "not yet" rows so three slots fill
-- when enough candidates exist: short, unpriced, then locked or an off-season holiday by fewest unmet.
-- Returns { rows, notYet = { { entry, step, unmet } }, count, allCollected }.
function CG.Fill()
    local ranked = CG.Rank()
    if not ranked then return nil end
    local w = CG.Walk()
    local out = { rows = {}, notYet = {}, count = #ranked }
    out.allCollected = w.progress.total > 0 and w.progress.owned == w.progress.total
    for i = 1, math.min(3, #ranked) do out.rows[i] = ranked[i] end
    local room = 3 - #out.rows
    if room == 0 or out.allCollected then return out end
    local candidates = {}
    for _, e in ipairs(w.list) do
        local step = e.own == "notOwned" and e.name and (STEP[e.verdict] or e.verdict == "unlisted" and e.event and 3)
        if step then
            local unmet = step == 3 and EasiestOf(e)
            candidates[#candidates + 1] = { entry = e, step = step, unmet = step < 3 and 0 or unmet and #unmet or 1 }
        end
    end
    table.sort(candidates, function(a, b)
        if a.step ~= b.step then return a.step < b.step end
        if a.unmet ~= b.unmet then return a.unmet < b.unmet end
        local c = HA.CompareNames(a.entry.name, b.entry.name)
        if c ~= 0 then return c < 0 end
        return a.entry.itemID < b.entry.itemID
    end)
    for i = 1, math.min(room, #candidates) do out.notYet[i] = candidates[i] end
    return out
end

-- Only a known unmet requirement hides.
local function Locked(e, vendor)
    if not vendor and e and e.rewardLocked then return true end
    if not e or not e.knownLocked then return false end
    if vendor then return e.knownLocked[vendor.npcID] end
    if e.other or e.verdict ~= "locked" or e.factionOnly then return false end
    for _, npcID in ipairs(e.locked) do
        if not e.knownLocked[npcID] then return false end
    end
    return true
end

function CG.Locked(id, vendor) return Locked(CG.Entry(id, true), vendor) end

-- Default to the legacy collected/faction predicate.
function CG.HiddenBy(what, filter)
    local old = not filter or B.State.hideNA
    local lock = filter and B.State.hideLocked
    if not old and not lock then return end
    if type(what) == "number" then
        if old then
            local e = CG.Entry(what)
            if e and e.own == "owned" then return "collected" end
            if FactionOnly(what) then return "faction" end
        end
        return lock and CG.Locked(what) and "locked" or nil
    end
    local v, items = what.vendor, what.items
    if not v and not old then return end
    if v then
        if old and D.IsOppositeFaction(v) then return "faction" end
        items = filter and items or (old and D.VendorWares(v) or HA.BadgeCalculation:PeekCountedItemIDs(v))
            or HA.VendorData:GetMergedItemIDs(v)
    end
    local why
    for _, id in ipairs(items or NONE) do
        local e = CG.Entry(id, not old)
        local own = e and e.own == "owned"
        if v and (old or not e or not e.excluded) or not v and not HA.CatalogStore:LeftOutReason(id, nil, own) then
            if v and lock and Locked(e, v) then why = "locked"
            elseif old and own then why = why or "collected"
            else return end
        end
    end
    return why
end

function CG.FilteredBy(what) return CG.HiddenBy(what, true) end

local function FactionLabel(itemID, npcID)
    if npcID then return HA.BadgeCalculation:FactionLabel(D.Vendor(npcID) or {}) end
    for _, s in ipairs(HA.SourceManager:GetAllSources(itemID) or {}) do
        local at = s.type == "vendor" and s.data and s.data.npcID
        local v = at and D.Vendor(at)
        local label = v and D.IsOppositeFaction(v) and HA.BadgeCalculation:FactionLabel(v)
        if label then return label end
    end
end

CG.FactionLabel = FactionLabel

function CG.MissingFactions()
    local seen = {}
    for itemID, e in pairs(entries) do
        if e.own == "notOwned" and e.factionOnly then
            local label = FactionLabel(itemID) or ""
            seen[label] = (seen[label] or 0) + 1
        end
    end
    return seen
end

local function Judge(e, itemID, npcID, offer)
    offer = offer or npcID and CG.Offer(itemID, npcID) or e.verdict
    if offer == "can" then return "can" end
    if PAY[offer] then
        local o = not npcID and BestOffer(e.reach, Facts.Here(), PAY[offer])
        local words = offer == "short" and CG.ShortWords(o and o.cost or OfferCost(itemID, npcID)) or nil
        return offer, words, o and o.npcID or npcID
    end
    if npcID and offer == "faction" or not npcID and e.factionOnly then
        local label = FactionLabel(itemID, npcID)
        if label then return "faction", label end
    end
    local unmet, at = Easiest(itemID, not npcID and e.locked or offer == "locked" and { npcID })
    if unmet then return "locked", unmet[2] and L["%s and %d more"]:format(unmet[1], #unmet - 1) or unmet[1], at end
    local event = offer == "unlisted" and (npcID and HA.VendorData:GetHolidayEvent(npcID) or not npcID and e.event)
    return event and "event" or "notOwned", event or nil, event and (npcID or e.eventAt) or nil
end

-- State, reason and vendor. Without npcID, selects the best or easiest offer.
function B.ItemState(itemID, npcID)
    local phase = D.ReadState()
    if phase ~= "ready" then return phase == "counting" and "counting" or nil end
    local e = CG.Entry(itemID)
    if not e then return end
    if e.own ~= "notOwned" then return e.own == "owned" and "owned" or nil end
    if npcID then return Judge(e, itemID, npcID) end
    local st = e.st
    if st and st.zoned and st.zone ~= (Facts.Here() or NONE).zone then st = nil end
    if not st then
        st = { Judge(e, itemID) }
        -- The nearest-vendor pick of short and unpriced follows the zone: it is judged again when the zone differs.
        if st[1] == "short" or st[1] == "unpriced" then st.zoned, st.zone = true, (Facts.Here() or NONE).zone end
        e.st = st
    end
    return st[1], st[2], st[3]
end

-- A ware on a vendor's card, owned or not by the saved record, as the card's count and the map's grid read it.
local SAVED = { idle = "unlisted", promotion = "unobtainable", can = "can", short = "short", unpriced = "unpriced",
    faction = "faction" }
function B.CardState(itemID, vendor)
    local verdict = HA.BadgeCalculation:WareVerdict(itemID, vendor)
    if verdict == "owned" then return "owned" end
    if verdict == "unknown" then return nil end
    return Judge(NONE, itemID, vendor.npcID, SAVED[verdict] or "locked")
end

-- Session changes pending the next check.

function CG.Dirty() return dirty end

-- A change that cannot be named item by item: the next check is a full one, and a check under way stops.
local function MarkAll()
    dirty.all, dirty.n = true, 0
    wipe(dirty.items)
    CG.CancelJob()
end
CG.MarkAll = MarkAll

-- The changed items of an ownership update, copied now: the store hands out its own set. Nothing is kept beside
-- "all", and more than the store's cap of distinct items is "all" too. The store already hands over no items past
-- its cap, so this cap is only a second line of defence.
local function OnOwnership(items)
    if type(items) ~= "table" then return MarkAll() end
    if dirty.all then return end
    for itemID in pairs(items) do
        if not dirty.items[itemID] then
            dirty.items[itemID] = true
            dirty.n = dirty.n + 1
            if dirty.n > CHANGED_CAP then return MarkAll() end
        end
    end
end

-- Moves when the sources may have changed, so a page that kept what it read from them can tell.
local sourcesGen = 0
function CG.SourcesGen() return sourcesGen end

local function OnSources()
    sourcesGen = sourcesGen + 1
    MarkAll()
end

-- A scan that can change what the vendor lists show; with no way to tell, or if the check fails, it counts.
local function OnVendorScanned(record)
    local BC = HA.BadgeCalculation
    if not (BC and BC.ScanMatters) then return OnSources() end
    local ok, matters = pcall(BC.ScanMatters, BC, record)
    if not ok or matters then OnSources() end
end

local listening
function CG.Listen()
    if listening then return end
    listening = true
    HA.Events:RegisterCallback("OWNERSHIP_UPDATED", OnOwnership)
    HA.Events:RegisterCallback("VENDOR_SCANNED", OnVendorScanned)
    HA.Events:RegisterCallback("SOURCE_CACHES_INVALIDATED", OnSources)
    for _, name in ipairs({ "ACTIVE_HOLIDAYS_CHANGED", "ACTIVE_ENDEAVOR_CHANGED", "HS_CATALOG_TRUE_WARM",
        "HS_CATALOG_READ_STATE" }) do
        HA.Events:RegisterCallback(name, MarkAll)
    end
end

-- How much of the walk a check must redo. Reads only; a full check takes the level and day when it starts and
-- the time when it publishes.

local AGE_CAP_SECONDS = 1800
local lastFullAt, lastLevel, lastDate

local function DateKey()
    local t = C_DateAndTime.GetCurrentCalendarTime()
    return t and (t.year * 10000 + t.month * 100 + t.monthDay) or nil
end

-- "full", "items" or nil for nothing to redo.
function CG.Scope()
    if dirty.all or walk == nil or lastFullAt == nil then return "full" end
    if GetTime() - lastFullAt > AGE_CAP_SECONDS or UnitLevel("player") ~= lastLevel or DateKey() ~= lastDate then
        return "full"
    end
    if dirty.n > 0 then return "items" end
end

-------------------------------------------------------------------------------
-- The check: rebuilds the walk, or only the changed items' entries, one slice per frame while the Hub is shown and the
-- player is out of combat.
-- Nothing is published until a pass ends with nothing new heard, and a check that is stopped publishes nothing.
-------------------------------------------------------------------------------

-- A slice ends once it has run SLICE_MS by the precise clock, checked after each evaluation (one item can cost a
-- third of a millisecond or more), or at the count caps, whichever comes first. It always evaluates one, so a
-- check always ends.
local SLICE_MS, EVALS_PER_SLICE, STEPS_PER_SLICE = 8, 100, 1000

local function NewProgress()
    local progress = { known = true, total = 0, owned = 0, src = {} }
    for _, key in ipairs(SOURCE_KEYS) do progress.src[key] = { total = 0, owned = 0 } end
    return progress
end

-- Stops the check and keeps none of it: the next one starts over.
function CG.CancelJob()
    if not job then return end
    job, walk = nil, nil
    wipe(entries)
    dirty.all = true
end

local Slice

local function Trace(operation, workload, fn, ...)
    return HA.PerformanceTrace:Measure(operation, workload, fn, ...)
end

-- One frame of a check, traced as a slice. A step that throws stops its check; the shown Hub asks once for another,
-- so it is not left on Counting with nothing running, and a second throw in a row is left alone (a refresh every
-- half second would flood the handler) until a data change or a reopen asks. The game's error handler gets the
-- error from where it was raised, with its stack.
local thrown = false
local function Guarded(step, j, workload)
    local ok = _G.xpcall(function() Trace("browser_walk_slice", workload, step, j) end, _G.geterrorhandler())
    if not ok and job == j then
        CG.CancelJob()
        if not thrown and B.Shown() then
            thrown = true
            B.RequestRefresh(false, true)
        end
    end
end

-- The last list position this frame's slice may reach, kept on the check, and the most work it may do: the positions
-- it steps over plus the entries it has to evaluate (a kept entry costs a step only). Both stop at the count caps;
-- the slice walks no further than the position kept here, and stops sooner when its time is up.
local function SliceWork(j)
    if job ~= j then return 0 end
    local items, i, evals = j.items, j.cursor, 0
    local last = math.min(#items, i + STEPS_PER_SLICE - 1)
    while i <= last and evals < EVALS_PER_SLICE do
        if not entries[items[i]] then evals = evals + 1 end
        i = i + 1
    end
    j.last = i - 1
    return (i - j.cursor) + evals
end

-- A step that comes due in combat waits on its check, untraced, until Resume.
local function Due(step, j)
    if job == j and InCombatLockdown() then
        j.held = step
        return
    end
    Guarded(step, j, step == Slice and SliceWork(j) or #j.list)
end

local function NextSlice(j)
    C_Timer.After(0, function() Due(Slice, j) end)
end

-- Combat ended: the check's waiting step runs on the next frame.
function CG.Resume()
    local j = job
    local step = j and j.held
    if not step then return end
    j.held = nil
    C_Timer.After(0, function() Due(step, j) end)
end

local function Publish(j)
    if job ~= j then return end
    Fresh()
    if job ~= j then return end
    if not B.Shown() or B.Generation() ~= j.gen then return CG.CancelJob() end
    -- A change heard since the pass ended: one more pass for those items.
    if dirty.n > 0 then
        local memo = Memo()
        for itemID in pairs(dirty.items) do
            entries[itemID], memo[itemID] = nil, nil
        end
        wipe(dirty.items)
        dirty.n = 0
        j.cursor, j.list, j.progress = 1, {}, NewProgress()
        return NextSlice(j)
    end
    walk = { list = j.list, progress = j.progress }
    Trace("browser_rejudge", nil, CG.Rejudge)
    if j.scope == "items" or j.nameGen ~= D.NameGen() then CG.RefreshNames() end
    job, thrown = nil, false
    walkGen = walkGen + 1
    if j.scope == "full" then lastFullAt = GetTime() end
    local generation = j.gen
    C_Timer.After(0, function()
        if B.Shown() and B.Generation() == generation then B.RepaintData() end
    end)
end

function Slice(j)
    if job ~= j then return end
    Fresh()
    if job ~= j then return end
    if not B.Shown() or B.Generation() ~= j.gen then return CG.CancelJob() end
    local SM, memo, tables, store = HA.SourceManager, Memo(), SourceTables(), HA.CatalogStore
    local items, list, progress = j.items, j.list, j.progress
    local src = progress.src
    local i, start = j.cursor, _G.GetTimePreciseSec()
    while i <= j.last do
        local itemID = items[i]
        local e = entries[itemID]
        local evaluated = not e
        if evaluated then
            e = Evaluate(itemID, SM, memo, tables, true)
            entries[itemID] = e
        end
        list[i] = e
        local got = e.own == "owned"
        e.excluded = store:LeftOutReason(itemID, nil, got) ~= nil
        local n = e.excluded and 0 or 1
        Add(progress, n, got)
        for key in pairs(e.src) do Add(src[key], n, got) end
        i = i + 1
        if evaluated and (_G.GetTimePreciseSec() - start) * 1000 >= SLICE_MS then break end
    end
    j.cursor = i
    if i <= #items then return NextSlice(j) end
    C_Timer.After(0, function() Due(Publish, j) end)
end

-- Starts the check the scope names: the changes heard so far are taken into it, the store's own list is taken
-- once and dropped, and what was derived from them is cleared. No entry is judged until the first slice.
local function Start(scope, items)
    local changed = {}
    for itemID in pairs(dirty.items) do changed[#changed + 1] = itemID end
    dirty.all, dirty.n = false, 0
    wipe(dirty.items)
    HA.CatalogStore:TakeOwnershipChanges()
    D.InvalidateMemos()
    D.WipeCatalogMemo()
    version = D.MemoVersion()
    if scope == "full" then
        wipe(entries)
        wipe(holders)
        wipe(transferable)
        wipe(factionOnly)
        needAccount = false
        HA.BadgeCalculation:WalletReset()
        seenGen = HA.BadgeCalculation:WalletGen()
        lastLevel, lastDate = UnitLevel("player"), DateKey()
    else
        Trace("browser_rejudge", nil, CG.Rejudge)
        for _, itemID in ipairs(changed) do entries[itemID] = nil end
    end
    walk = nil
    job = { scope = scope, items = items, list = {}, progress = NewProgress(), cursor = 1, gen = B.Generation(),
        nameGen = D.NameGen() }
    NextSlice(job)
end

-- Starts a check if anything needs one and the collection can be read: "full", "items", or nil with nothing
-- touched. There is never more than one: a check running for this showing goes on, and takes in at its pass end
-- the items heard meanwhile (a change that is not item by item has already stopped it); one left from before a
-- reopen is stopped, and the next is full.
function CG.Recheck()
    if D.ReadState(true) ~= "ready" then return nil end
    Fresh()
    if job then
        if job.gen == B.Generation() then return job.scope end
        CG.CancelJob()
    end
    local scope = CG.Scope()
    if not scope then return nil end
    local items = HA.CatalogStore:GetDecorItemIDs()
    Trace("browser_recheck", scope .. ":" .. (scope == "full" and #items or dirty.n), Start, scope, items)
    return scope
end

-- Moves at each publish, so a page that cached something built from the walk can tell.
function CG.WalkGen() return walkGen end

local C = HA.Constants
if not HA.__collisionStandDown and C and C.IsDecorBrowserAvailable and C.IsDecorBrowserAvailable() then CG.Listen() end
