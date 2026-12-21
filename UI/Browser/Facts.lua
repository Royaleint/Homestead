-- Static facts the browser reads: which vendors it lists, spots, the player's zone and the keys that name a source.
local _, HA = ...

local B = HA.DecorBrowser
local L = HA.L

local F = {}
B.Facts = F

-- True only for the running Endeavor, nil for other vendors.
function F.EndeavorActive(vendor)
    return HA.VendorData:IsEndeavorVendorActive(vendor)
end

-- The position the browser points this character to for a vendor, the one its waypoint uses: mapID, and the
-- client's zone and subzone names.
function F.Place(v)
    return HA.VendorFilter.GetVendorPlaceNames(v)
end

-- Keep zone depth and distance identical to other purchase recommendations.
function F.Here() return HA.VendorFilter.PlayerArea() end
function F.Nearness(mapID, where) return HA.VendorFilter.Nearness(mapID, where) end

-- The factions a faction stop names, as { { count, label } }: only those in seen (label -> count), the
-- vendor factions of the items it is about.
function F.FactionParts(seen)
    local out = {}
    for _, label in ipairs({ L["Alliance"], L["Horde"] }) do
        if seen and seen[label] then out[#out + 1] = { seen[label], label } end
    end
    return out
end

-- The same, for a sentence; nil with none seen.
function F.OtherFaction(seen)
    local p = F.FactionParts(seen)
    if p[2] then return L["%s or the %s"]:format(p[1][2], p[2][2]) end
    return p[1] and p[1][2]
end

-- A source's data type to its Sources type.
F.SOURCE_TYPE = {
    vendor = "vendors", achievement = "achievements", quest = "quests", profession = "professions",
    drop = "drops", event = "events", shop = "shop", talebound = "talebound",
}

-- The game's own hyperlink for the source types it describes, by Sources type.
F.LINK = {
    achievements = function(d) return GetAchievementLink(d.achievementID) end,
    quests = function(d) return d.questID and (GetQuestLink(d.questID) or ("quest:" .. d.questID)) end,
}

-- Row and link keys. No key means no Show button.
function F.SourceKey(sourceType, data, itemID)
    if not data then return nil end
    if sourceType == "vendors" then
        local npcID = data.npcID
        return (npcID and HA.VendorData:GetVendorAnySeason(npcID)) and npcID or nil
    elseif sourceType == "achievements" then
        return data.achievementID
    elseif sourceType == "quests" then
        return data.questID
    elseif sourceType == "professions" then
        return data.spellID
    elseif sourceType == "drops" then
        return HA.SourceManager:GetDropGroupKey(data)
            or data.mobName and data.mobName ~= "" and "reward:" .. data.mobName or nil
    elseif sourceType == "events" then
        return data.event
    elseif sourceType == "shop" or sourceType == "talebound" then
        return itemID
    end
    return nil
end
