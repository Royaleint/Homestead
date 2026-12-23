--[[
    Homestead - DecorQuests
    Where this character stands on the decor quests that come back each day or week

    The roster (Data/DecorQuests.lua) names the quests the Summary page follows.
    This module reads the quest log and the turn-ins and answers with one row per
    quest; it saves nothing. A turn-in seen this session is kept as the time its
    reset period ends, so a window opened after a missed reset shows the new
    period even if a timer fired late.

    The treasure hunt shows Done only from a turn-in seen this session, or from
    a flag read that passed two checks: the three lowest hunt quests read as
    Recurring after they were loaded, and exactly one hunt flag is set. Anything
    else is "ask": the hunt row never reads "not done".

    Public API:
      DecorQuests:Initialize()
      DecorQuests:Rows() -> { { key, frequency, state, rewards, title, name, questID }, ... }
        state: "done" | "ready" | "progress" | "notDone" | "ask"
        questID: the quest of a quest row; nil on the treasure hunt row
      DecorQuests:ResetIn(frequency) -> seconds until the daily or weekly reset, or nil
      DecorQuests:TooltipLines(row, readyText) -> current instructions and progress on hover
    Fires DECOR_QUESTS_CHANGED when a shown state may have changed.
]]

local _, HA = ...

local DecorQuests = {}
HA.DecorQuests = DecorQuests

local PROBE_COUNT = 3
local MIN_DELAY = 60
local FALLBACK_DELAY = 3600

local frame
local ready = false
local huntIDs, huntSet, huntRewards = {}, {}, {}
local questRows = {}
local watched = {}
local signal = {}
local probe
local probeIDs, probeOK, probeWaiting = {}, {}, {}
local waiting, titleAsked = {}, {}

local function Changed()
    HA.Events:Fire("DECOR_QUESTS_CHANGED")
end

local function SortedCopy(list)
    local copy = {}
    for i = 1, #list do copy[i] = list[i] end
    table.sort(copy)
    return copy
end

local function Ensure()
    if ready then return end
    ready = true
    for questID in pairs(HA.TreasureHuntSpots or {}) do
        huntIDs[#huntIDs + 1] = questID
        huntSet[questID] = true
        watched[questID] = true
    end
    table.sort(huntIDs)
    for itemID, row in pairs(HA.QuestSources or {}) do
        if huntSet[row.questID] then huntRewards[#huntRewards + 1] = itemID end
    end
    table.sort(huntRewards)
    for _, row in ipairs(HA.DecorQuestRoster or {}) do
        if row.kind == "quest" and row.questID then
            questRows[row.questID] = row
            watched[row.questID] = true
        end
    end
end

local function RequestLoad(questID)
    waiting[questID] = true
    frame:RegisterEvent("QUEST_DATA_LOAD_RESULT")
    C_QuestLog.RequestLoadQuestByID(questID)
end

local function Classify(questID, quiet)
    if probe ~= "pending" then return end
    if C_QuestInfoSystem.GetQuestClassification(questID) ~= Enum.QuestClassification.Recurring then
        probe = "off"
        return
    end
    probeOK[questID] = true
    for _, id in ipairs(probeIDs) do
        if not probeOK[id] then return end
    end
    probe = "on"
    if not quiet then Changed() end
end

local function StartProbe()
    if #huntIDs < PROBE_COUNT or not (HaveQuestData and C_QuestInfoSystem and Enum and Enum.QuestClassification) then
        probe = "off"
        return
    end
    probe = "pending"
    for i = 1, PROBE_COUNT do probeIDs[i] = huntIDs[i] end
    for _, id in ipairs(probeIDs) do
        if probe ~= "pending" then return end
        if HaveQuestData(id) then
            Classify(id, true)
        else
            probeWaiting[id] = true
            if not waiting[id] then RequestLoad(id) end
        end
    end
end

local function Title(questID)
    local title = C_QuestLog.GetTitleForQuestID(questID)
    if type(title) == "string" and title ~= "" then return title end
    if not titleAsked[questID] then
        titleAsked[questID] = true
        if not waiting[questID] then RequestLoad(questID) end
    end
end

local function HuntFlagOne()
    local count = 0
    for _, id in ipairs(huntIDs) do
        if C_QuestLog.IsQuestFlaggedCompleted(id) then
            count = count + 1
            if count == 2 then return false end
        end
    end
    return count == 1
end

local function Live(key)
    local expires = signal[key]
    if not expires then return false end
    if GetServerTime() < expires then return true end
    signal[key] = nil
    return false
end

local function HuntState()
    if Live("treasureHunt") then return "done" end
    if probe == "on" and HuntFlagOne() then return "done" end
    for _, id in ipairs(huntIDs) do
        if C_QuestLog.IsOnQuest(id) then return "progress" end
    end
    return "ask"
end

local function QuestState(questID, key)
    if Live(key) or C_QuestLog.IsQuestFlaggedCompleted(questID) then return "done" end
    if C_QuestLog.IsOnQuest(questID) then
        return C_QuestLog.IsComplete(questID) and "ready" or "progress"
    end
    if C_QuestLog.IsQuestFlaggedCompleted(questID) == false then return "notDone" end
end

local function SecondsUntilReset(kind)
    if kind == "daily" then return C_DateAndTime.GetSecondsUntilDailyReset() end
    return C_DateAndTime.GetSecondsUntilWeeklyReset()
end

local function Arm(kind)
    C_Timer.After(math.max(SecondsUntilReset(kind) or FALLBACK_DELAY, MIN_DELAY), function()
        Changed()
        C_Timer.After(MIN_DELAY, Changed)
        Arm(kind)
    end)
end

local function OnEvent(event, questID, success)
    if event == "QUEST_DATA_LOAD_RESULT" then
        if not waiting[questID] then return end
        waiting[questID] = nil
        if probeWaiting[questID] and probe == "pending" then
            probeWaiting[questID] = nil
            if success then Classify(questID) else probe = "off" end
        end
        if next(waiting) == nil then frame:UnregisterEvent("QUEST_DATA_LOAD_RESULT") end
        if titleAsked[questID] then Changed() end
        return
    end
    if not watched[questID] then return end
    if event == "QUEST_TURNED_IN" then
        if huntSet[questID] then
            signal.treasureHunt = GetServerTime() + (SecondsUntilReset("daily") or 0)
        elseif questRows[questID] then
            local row = questRows[questID]
            signal[row.key] = GetServerTime() + (SecondsUntilReset(row.frequency) or 0)
        end
    end
    Changed()
end

function DecorQuests:Initialize()
    if frame then return end
    Ensure()
    frame = CreateFrame("Frame")
    frame:RegisterEvent("QUEST_TURNED_IN")
    frame:RegisterEvent("QUEST_ACCEPTED")
    frame:RegisterEvent("QUEST_REMOVED")
    frame:SetScript("OnEvent", function(_, event, ...) OnEvent(event, ...) end)
    Arm("daily")
    Arm("weekly")
end

function DecorQuests:ResetIn(frequency)
    return SecondsUntilReset(frequency)
end

-- A shared hunt title does not identify the quest in the log. Check membership only
-- when hovering an active hunt, including quests hidden under collapsed headers.
local function ActiveHunt()
    local active
    for _, id in ipairs(huntIDs) do
        if C_QuestLog.IsOnQuest(id) then
            if active then return nil end
            active = id
        end
    end
    return active
end

local function QuestLine(text)
    if issecretvalue and issecretvalue(text) then return nil end
    if type(text) == "string" and text:find("%S") then return text end
end

function DecorQuests:TooltipLines(row, readyText)
    local lines = {}
    if row.state ~= "progress" and row.state ~= "ready" then return lines end
    local id = row.questID
    if row.key == "treasureHunt" then
        id = ActiveHunt()
        if not id then return lines end
    elseif not id or not C_QuestLog.IsOnQuest(id) then
        return lines
    end

    -- The text APIs default to the selected quest. Never call them without a matching index.
    local index = C_QuestLog.GetLogIndexForQuestID(id)
    if index and index > 0 and C_QuestLog.GetQuestIDForLogIndex(index) == id then
        if C_QuestLog.IsComplete(id) then
            lines[1] = QuestLine(_G.GetQuestLogCompletionText and _G.GetQuestLogCompletionText(index)) or readyText
            return lines
        end
        if _G.GetQuestLogQuestText then
            local _, instructions = _G.GetQuestLogQuestText(index)
            lines[1] = QuestLine(instructions)
        end
    end

    -- Without instructions the weekly still has its own objectives. The set row has none.
    if not row.questID and not lines[1] then return lines end
    local seen = {}
    if lines[1] then seen[lines[1]] = true end
    for _, objective in ipairs(C_QuestLog.GetQuestObjectives(id) or {}) do
        local text = QuestLine(objective.text)
        if text and not seen[text] then
            lines[#lines + 1] = text
            seen[text] = true
        end
    end
    return lines
end

function DecorQuests:Rows()
    if not frame then self:Initialize() end
    Ensure()
    if probe == nil then StartProbe() end
    local rows = {}
    for _, row in ipairs(HA.DecorQuestRoster or {}) do
        local model
        if row.kind == "set" and row.set == "treasureHunt" then
            if #huntRewards > 0 then
                model = { rewards = SortedCopy(huntRewards), state = HuntState(), title = Title(huntIDs[1]) }
            end
        elseif row.kind == "quest" and row.questID and type(row.rewards) == "table" and #row.rewards > 0 then
            model = { rewards = SortedCopy(row.rewards), state = QuestState(row.questID, row.key), title = Title(row.questID),
                questID = row.questID }
        end
        if model and model.state then
            model.key, model.frequency, model.name = row.key, row.frequency, row.name
            rows[#rows + 1] = model
        end
    end
    return rows
end
