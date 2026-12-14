--[[
    Homestead - CalendarDetector
    Detects active seasonal holidays and Timewalking weeks via C_Calendar API

    Uses CALENDAR_UPDATE_EVENT_LIST as primary reactive detection,
    with a periodic re-check as safety net for missed events.

    Holiday matching uses stable eventID from C_Calendar.GetDayEvent()
    (locale-independent) rather than title strings.

    Public API:
      CalendarDetector:IsHolidayActive(eventName)  → true/false/nil
      CalendarDetector:GetActiveHolidays()          → { [name] = true, ... }
      CalendarDetector:IsAnyEventVendorActive()     → bool
]]

local _, HA = ...

local CalendarDetector = {}
HA.CalendarDetector = CalendarDetector
CalendarDetector.enableSeasonalDetection = true

-- State
local activeHolidays = nil  -- nil = not yet scanned, {} = scanned but none active
local calendarReady = false
local refreshTimer = nil
local REFRESH_INTERVAL = 14400  -- 4 hours (safety net only)
local pendingCombatRescan = false  -- scan aborted on combat-secret values; rescan on regen
local hasOpenedCalendarThisSession = false  -- OpenCalendar is a server request; once per session, not per loading screen

-------------------------------------------------------------------------------
-- Holiday ID Mapping
-- Maps C_Calendar eventID values to our internal event names.
-- These are stable IDs from WoW's DB/Holidays table (locale-independent).
-- GetDayEvent() may return eventID as a number or a string, so lookups use tostring().
-------------------------------------------------------------------------------

local holidayIDToEvent = {
    ["327"] = "Lunar Festival",
    ["181"] = "Noblegarden",
    ["372"] = "Brewfest",
    ["423"] = "Love is in the Air",
    ["341"] = "Midsummer Fire Festival",
    ["141"] = "Feast of Winter Veil",
    ["324"] = "Hallow's End",  -- field-verified 2026-10-20
    ["404"] = "Pilgrim's Bounty",
    ["201"] = "Children's Week",
    ["398"] = "Pirates' Day",
    ["409"] = "Day of the Dead",
    -- Timewalking weeks: the Holidays table rows named "Timewalking Dungeon Event", one or more per region group.
    ["1508"] = "Classic Timewalking",
    ["1583"] = "Classic Timewalking",
    ["1584"] = "Classic Timewalking",
    ["1585"] = "Classic Timewalking",
    ["559"] = "Burning Crusade Timewalking",
    ["622"] = "Burning Crusade Timewalking",
    ["623"] = "Burning Crusade Timewalking",
    ["624"] = "Burning Crusade Timewalking",
    ["562"] = "Wrath Timewalking",
    ["616"] = "Wrath Timewalking",
    ["617"] = "Wrath Timewalking",
    ["618"] = "Wrath Timewalking",
    ["587"] = "Cataclysm Timewalking",
    ["628"] = "Cataclysm Timewalking",
    ["629"] = "Cataclysm Timewalking",
    ["630"] = "Cataclysm Timewalking",
    ["643"] = "Mists of Pandaria Timewalking",
    ["652"] = "Mists of Pandaria Timewalking",
    ["654"] = "Mists of Pandaria Timewalking",
    ["656"] = "Mists of Pandaria Timewalking",
    ["1056"] = "Warlords of Draenor Timewalking",
    ["1063"] = "Warlords of Draenor Timewalking",
    ["1065"] = "Warlords of Draenor Timewalking",
    ["1068"] = "Warlords of Draenor Timewalking",
    ["1263"] = "Legion Timewalking",
    ["1265"] = "Legion Timewalking",
    ["1267"] = "Legion Timewalking",
    ["1269"] = "Legion Timewalking",
    ["1271"] = "Legion Timewalking",
    ["1273"] = "Legion Timewalking",
    ["1275"] = "Legion Timewalking",
    ["1277"] = "Legion Timewalking",
    ["1666"] = "Battle for Azeroth Timewalking",
    ["1667"] = "Battle for Azeroth Timewalking",
    ["1668"] = "Battle for Azeroth Timewalking",
    ["1669"] = "Battle for Azeroth Timewalking",
    ["1703"] = "Shadowlands Timewalking",
    ["1704"] = "Shadowlands Timewalking",
    ["1705"] = "Shadowlands Timewalking",
    ["1706"] = "Shadowlands Timewalking",
    ["1707"] = "Shadowlands Timewalking",
    ["1708"] = "Shadowlands Timewalking",
    ["1709"] = "Shadowlands Timewalking",
    ["1710"] = "Shadowlands Timewalking",
    ["1719"] = "Dragonflight Timewalking",
    ["1720"] = "Dragonflight Timewalking",
    ["1721"] = "Dragonflight Timewalking",
    ["1722"] = "Dragonflight Timewalking",
}


-------------------------------------------------------------------------------
-- Calendar Scanning
-------------------------------------------------------------------------------

-- luacheck: globals CalendarFrame
-- CalendarFrame is nil until the load-on-demand Blizzard_Calendar addon loads.
local function IsBlizzardCalendarShown()
    return CalendarFrame ~= nil and CalendarFrame:IsShown()
end

-- Points the viewed month at today, as Blizzard's own CalendarFrame_OnShow does.
-- Never moves the view while the calendar window is open: the player may be
-- paging it. Returns true only when it actually called SetAbsMonth.
local function ViewTodaysMonth(today)
    if C_Calendar and C_Calendar.SetAbsMonth and not IsBlizzardCalendarShown() then
        C_Calendar.SetAbsMonth(today.month, today.year)
        return true
    end
    return false
end

-- The calendar filters hide their events from GetNumDayEvents/GetDayEvent:
-- "Weekly Holidays" covers the Timewalking weeks, "Holidays" the seasonal ones.
-- luacheck: globals C_CVar
local CALENDAR_FILTER_CVARS = { "calendarShowWeeklyHolidays", "calendarShowHolidays" }
local scanning = false  -- a calendar event fired while a filter is switched must not start a second scan

-- Reads today's events from the viewed month. Returns the found table, or nil
-- and a reason when the scan cannot be trusted.
local function ReadTodaysEvents(today, movedView)
    local numEvents = C_Calendar.GetNumDayEvents(0, today.monthDay)
    if not numEvents then return nil end
    -- Right after moving the view the month's events may not be loaded yet; an
    -- empty result would be recorded as "no holidays", so wait for the next
    -- CALENDAR_UPDATE_EVENT_LIST or ticker pass to confirm.
    if movedView and numEvents == 0 then return nil, "moved_unconfirmed" end

    local found = {}

    for i = 1, numEvents do
        local event = C_Calendar.GetDayEvent(0, today.monthDay, i)
        if event then
            -- In combat, Midnight can return eventID as a SECRET value; using a
            -- secret as a table key throws "cannot be indexed with secret keys"
            -- (seen in an error report on 2026-07-07). Treat the whole scan as unavailable so
            -- stale holiday state persists instead of being wrongly cleared, and
            -- signal the caller to rescan once combat ends.
            if issecretvalue and issecretvalue(event.eventID) then
                return nil, "combat_secret"
            end
            -- Match by stable eventID first (numeric field, not a protected string).
            -- calendarType and sequenceType are secret strings when tainted; comparing
            -- them directly throws and can propagate into other addons.
            -- Only read those fields for events we actually track, inside a pcall.
            -- If pcall fails (tainted), the eventID match alone is treated as active
            -- (false positive is harmless; false negative suppresses seasonal detection).
            local eventName = holidayIDToEvent[tostring(event.eventID)]
            if eventName then
                local ok, isActive = pcall(function()
                    return event.calendarType == "HOLIDAY" and event.sequenceType ~= "END"
                end)
                if not ok or isActive then
                    found[eventName] = true
                end
            end
        end
    end

    return found
end

local function ScanTodaysHolidays()
    if not C_Calendar or not C_Calendar.GetNumDayEvents or not C_Calendar.GetDayEvent then
        return nil
    end

    -- Seasonal vendor path is enabled after live verification of the downstream UI.
    if not CalendarDetector.enableSeasonalDetection then return nil end

    local today = C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime and C_DateAndTime.GetCurrentCalendarTime()
    if not today then return nil end

    -- GetNumDayEvents/GetDayEvent(0, ...) read whatever month the
    -- calendar UI is currently VIEWED at (offset 0 = viewed month), which is
    -- NOT necessarily the real current month — if the player (or another
    -- addon) paged the in-game calendar to a different month, this scan
    -- would silently read that month's events instead of today's. Before the
    -- calendar window has ever been shown the viewed month is the client
    -- default (observed 11/2004), not today. With the window closed nobody is
    -- paging it, so move the view to today and re-read. Otherwise (window
    -- open, or the move did not take) bail and keep prior state rather than
    -- risk a false "no holidays" read.
    -- month/year are plain numbers here (not the calendarType/sequenceType
    -- string fields guarded against below), so no pcall needed for this read.
    local movedView = false
    if C_Calendar.GetMonthInfo then
        local monthInfo = C_Calendar.GetMonthInfo()
        if monthInfo and (monthInfo.month ~= today.month or monthInfo.year ~= today.year) then
            movedView = ViewTodaysMonth(today)
            monthInfo = C_Calendar.GetMonthInfo()
        end
        if monthInfo and (monthInfo.month ~= today.month or monthInfo.year ~= today.year) then
            if HA.Addon then
                HA.Addon:Debug("CalendarDetector: calendar UI is viewing a different month than today, "
                    .. "skipping scan, keeping prior state")
            end
            return nil, "viewed_month_mismatch"
        end
    end

    local switched = {}
    if C_CVar and C_CVar.GetCVar and C_CVar.SetCVar then
        for _, cvar in ipairs(CALENDAR_FILTER_CVARS) do
            if C_CVar.GetCVar(cvar) == "0" then switched[#switched + 1] = cvar end
        end
    end
    if #switched == 0 then return ReadTodaysEvents(today, movedView) end

    -- A filter is off. With the calendar window open the player may be in the
    -- filter menu, so leave the setting alone and keep prior state.
    if IsBlizzardCalendarShown() then return nil, "filter_off_window_open" end
    if InCombatLockdown() then return nil, "combat_lockdown" end

    -- Switch each off filter on for the read and back off on every path. A
    -- switch that did not take would read a filtered list and clear a running
    -- holiday, so the read only happens once every filter reads on.
    scanning = true
    local ok, found, reason = pcall(function()
        for _, cvar in ipairs(switched) do C_CVar.SetCVar(cvar, "1") end
        for _, cvar in ipairs(switched) do
            if C_CVar.GetCVar(cvar) ~= "1" then return nil, "filter_switch_failed" end
        end
        return ReadTodaysEvents(today, movedView)
    end)
    local failed, failure = not ok, not ok and found or nil
    for _, cvar in ipairs(switched) do
        local restored, err = pcall(C_CVar.SetCVar, cvar, "0")
        if not restored and not failed then failed, failure = true, err end
    end
    scanning = false
    -- Runs from event and ticker callbacks: log and keep prior state rather
    -- than throw into the caller.
    if failed then
        if HA.Addon then
            HA.Addon:Debug("CalendarDetector: calendar filter switch failed:", tostring(failure))
        end
        return nil, "filter_switch_error"
    end
    return found, reason
end

local function RefreshHolidays()
    if scanning then return end
    local result, unavailableReason = ScanTodaysHolidays()
    if result == nil then
        -- Calendar data not available yet. If the scan aborted on combat-secret
        -- values, arm a one-shot rescan for PLAYER_REGEN_ENABLED — the periodic
        -- ticker is a 4-hour safety net, far too slow to recover after combat.
        if unavailableReason == "combat_secret" or unavailableReason == "combat_lockdown" then
            pendingCombatRescan = true
        end
        return
    end

    local changed = false

    if activeHolidays == nil then
        -- First scan
        changed = true
    else
        -- Compare old vs new
        for name in pairs(result) do
            if not activeHolidays[name] then changed = true; break end
        end
        if not changed then
            for name in pairs(activeHolidays) do
                if not result[name] then changed = true; break end
            end
        end
    end

    activeHolidays = result
    calendarReady = true

    if changed and HA.Events then
        HA.Events:Fire("ACTIVE_HOLIDAYS_CHANGED")
    end

    -- Debug output
    if HA.Addon and HA.Addon.db and HA.Addon.db.profile.debug then
        local names = {}
        for name in pairs(activeHolidays) do
            names[#names + 1] = name
        end
        if #names > 0 then
            HA.Addon:Debug("CalendarDetector: active holidays:", table.concat(names, ", "))
        else
            HA.Addon:Debug("CalendarDetector: no active holidays")
        end
    end
end

-------------------------------------------------------------------------------
-- Periodic Re-check (safety net)
-------------------------------------------------------------------------------

local function SchedulePeriodicCheck()
    if refreshTimer then return end
    refreshTimer = C_Timer.NewTicker(REFRESH_INTERVAL, function()
        RefreshHolidays()
    end)
end


-------------------------------------------------------------------------------
-- Public API
-------------------------------------------------------------------------------

-- Returns true if holiday is active, false if not active, nil if unknown
function CalendarDetector:IsHolidayActive(eventName)
    if not eventName then return nil end
    if activeHolidays == nil then return nil end  -- Calendar data not loaded
    return activeHolidays[eventName] == true
end

-- Returns table of active holiday names, or empty table, or nil if unknown
function CalendarDetector:GetActiveHolidays()
    return activeHolidays
end

-- Returns true if any event vendor from EventSources has an active holiday
function CalendarDetector:IsAnyEventVendorActive()
    if activeHolidays == nil then return false end
    if not HA.EventSources or not HA.EventSources.EventVendors then return false end

    for _, vendor in pairs(HA.EventSources.EventVendors) do
        if vendor.event and activeHolidays[vendor.event] then
            return true
        end
    end
    return false
end

-- Check if calendar data has been loaded
function CalendarDetector:IsReady()
    return calendarReady
end

-------------------------------------------------------------------------------
-- Initialization
-------------------------------------------------------------------------------

function CalendarDetector:Initialize()
    local eventFrame = CreateFrame("Frame")

    -- Listen for calendar data updates (primary reactive detection)
    eventFrame:RegisterEvent("CALENDAR_UPDATE_EVENT_LIST")

    -- Also listen for PEW to trigger calendar open
    eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")

    -- One-shot rescan after combat when a scan aborted on secret values
    eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")

    eventFrame:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_ENTERING_WORLD" then
            -- Request calendar data (required before GetDayEvent works).
            -- PLAYER_ENTERING_WORLD fires on every loading screen,
            -- not just initial login — OpenCalendar is a server request, so
            -- gate it to once per session (observed live: 4x "no active
            -- holidays" per login from repeated requests/scans).
            if not hasOpenedCalendarThisSession and C_Calendar and C_Calendar.OpenCalendar then
                hasOpenedCalendarThisSession = true
                local today = C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime and C_DateAndTime.GetCurrentCalendarTime()
                if today then ViewTodaysMonth(today) end
                C_Calendar.OpenCalendar()
            end
            -- Try an initial scan after a short delay (calendar may need time).
            -- Once a scan has succeeded, CALENDAR_UPDATE_EVENT_LIST and the
            -- ticker keep state current, so later loading screens skip it.
            if calendarReady then
                SchedulePeriodicCheck()
            else
                C_Timer.After(2, function()
                    if not calendarReady then RefreshHolidays() end
                    SchedulePeriodicCheck()
                end)
            end
        elseif event == "CALENDAR_UPDATE_EVENT_LIST" then
            -- Calendar data arrived or changed — scan immediately
            RefreshHolidays()
        elseif event == "PLAYER_REGEN_ENABLED" then
            if pendingCombatRescan then
                pendingCombatRescan = false
                RefreshHolidays()
            end
        end
    end)

    if HA.Addon then
        HA.Addon:Debug("CalendarDetector initialized")
    end
end
