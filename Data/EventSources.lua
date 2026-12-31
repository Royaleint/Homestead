--[[
    Homestead - Event Sources
    Created: 2026-02-17
    Total entries: 71

    Maps itemID to seasonal/holiday event vendor source information.
    These items are only obtainable during their respective holiday events.

    Also defines EventVendors — vendor objects matching VendorDatabase schema,
    used by VendorData to inject event vendor pins when holidays are active.
]]

local _, HA = ...

-------------------------------------------------------------------------------
-- Event Definitions
-------------------------------------------------------------------------------

-- Each event has metadata used for display.
-- Holiday detection (eventID matching) is handled by CalendarDetector.
local EventDefinitions = {
    ["Noblegarden"] = {},
    ["Brewfest"] = {},
    ["Hallow's End"] = {},
    ["Feast of Winter Veil"] = {},
    ["Classic Timewalking"] = {},
    ["Burning Crusade Timewalking"] = {},
    ["Wrath Timewalking"] = {},
    ["Cataclysm Timewalking"] = {},
    ["Mists of Pandaria Timewalking"] = {},
    ["Battle for Azeroth Timewalking"] = {},
    ["Shadowlands Timewalking"] = {},
    ["Dragonflight Timewalking"] = {},
}

-------------------------------------------------------------------------------
-- Item-to-Event Source Mapping
-------------------------------------------------------------------------------

HA.EventSources = {
    -- Noblegarden — Vendor: Noblegarden Merchant/Vendor (various NPCs per race zone)
    -- Currency: Noblegarden Chocolate (itemID 44791)
    [250794] = {event = "Noblegarden", vendorName = "Noblegarden Merchant", zone = "Starting Zones", currency = "Noblegarden Chocolate", currencyItemID = 44791},
    [250795] = {event = "Noblegarden", vendorName = "Noblegarden Merchant", zone = "Starting Zones", currency = "Noblegarden Chocolate", currencyItemID = 44791},
    [250796] = {event = "Noblegarden", vendorName = "Noblegarden Merchant", zone = "Starting Zones", currency = "Noblegarden Chocolate", currencyItemID = 44791},

    -- Hallow's End — Vendors: Echo [273402], Jack [273403], Cordula Wolfgang [273472], Spew Gutsout [273470] (EventVendors below)
    [282192] = {event = "Hallow's End", vendorName = "Hallow's End Vendor", zone = "Tirisfal Glades / Elwynn Forest / Founder's Point / Razorwind Shores"},
    [282194] = {event = "Hallow's End", vendorName = "Hallow's End Vendor", zone = "Tirisfal Glades / Elwynn Forest / Founder's Point / Razorwind Shores"},
    [282196] = {event = "Hallow's End", vendorName = "Hallow's End Vendor", zone = "Tirisfal Glades / Elwynn Forest / Founder's Point / Razorwind Shores"},
    [282198] = {event = "Hallow's End", vendorName = "Hallow's End Vendor", zone = "Tirisfal Glades / Elwynn Forest / Founder's Point / Razorwind Shores"},
    [282200] = {event = "Hallow's End", vendorName = "Hallow's End Vendor", zone = "Tirisfal Glades / Elwynn Forest / Founder's Point / Razorwind Shores"},
    [282202] = {event = "Hallow's End", vendorName = "Hallow's End Vendor", zone = "Tirisfal Glades / Elwynn Forest / Founder's Point / Razorwind Shores"},
    [282204] = {event = "Hallow's End", vendorName = "Hallow's End Vendor", zone = "Tirisfal Glades / Elwynn Forest / Founder's Point / Razorwind Shores"},
    [282206] = {event = "Hallow's End", vendorName = "Hallow's End Vendor", zone = "Tirisfal Glades / Elwynn Forest / Founder's Point / Razorwind Shores"},
    [282208] = {event = "Hallow's End", vendorName = "Hallow's End Vendor", zone = "Tirisfal Glades / Elwynn Forest / Founder's Point / Razorwind Shores"},
    [282213] = {event = "Hallow's End", vendorName = "Hallow's End Vendor", zone = "Tirisfal Glades / Elwynn Forest / Founder's Point / Razorwind Shores"},
    [282289] = {event = "Hallow's End", vendorName = "Hallow's End Vendor", zone = "Tirisfal Glades / Elwynn Forest / Founder's Point / Razorwind Shores"},
    [280337] = {event = "Brewfest", vendorName = "Fizz Alechux / Kay Stouthammer", zone = "Razorwind Shores / Founder's Point", currency = "Brewfest Prize Token", currencyItemID = 37829, notes = "Also sold by Dizzy Alechux and Fay Stouthammer at the Brewfest camps outside Orgrimmar and Ironforge."},
    [280339] = {event = "Brewfest", vendorName = "Fizz Alechux / Kay Stouthammer", zone = "Razorwind Shores / Founder's Point", currency = "Brewfest Prize Token", currencyItemID = 37829, notes = "Also sold by Dizzy Alechux and Fay Stouthammer at the Brewfest camps outside Orgrimmar and Ironforge."},
    [280341] = {event = "Brewfest", vendorName = "Fizz Alechux / Kay Stouthammer", zone = "Razorwind Shores / Founder's Point", currency = "Brewfest Prize Token", currencyItemID = 37829, notes = "Also sold by Dizzy Alechux and Fay Stouthammer at the Brewfest camps outside Orgrimmar and Ironforge."},
    [280343] = {event = "Brewfest", vendorName = "Fizz Alechux / Kay Stouthammer", zone = "Razorwind Shores / Founder's Point", currency = "Brewfest Prize Token", currencyItemID = 37829, notes = "Also sold by Dizzy Alechux and Fay Stouthammer at the Brewfest camps outside Orgrimmar and Ironforge."},
    -- Feast of Winter Veil — Vendors: Burlee Jinglepocket [277593], Roz Copperpinch [277592], T.J. Jinglepocket [277026], Max Copperpinch [277030] (EventVendors below)
    [265635] = {event = "Feast of Winter Veil", vendorName = "Burlee Jinglepocket / Roz Copperpinch / T.J. Jinglepocket / Max Copperpinch", zone = "Founder's Point / Razorwind Shores / Ironforge / Orgrimmar", currency = "Enchanted Snowflake", currencyItemID = 264162},
    [265637] = {event = "Feast of Winter Veil", vendorName = "Burlee Jinglepocket / Roz Copperpinch / T.J. Jinglepocket / Max Copperpinch", zone = "Founder's Point / Razorwind Shores / Ironforge / Orgrimmar", currency = "Enchanted Snowflake", currencyItemID = 264162},
    [288000] = {event = "Feast of Winter Veil", vendorName = "Burlee Jinglepocket / Roz Copperpinch / T.J. Jinglepocket / Max Copperpinch", zone = "Founder's Point / Razorwind Shores / Ironforge / Orgrimmar", currency = "Enchanted Snowflake", currencyItemID = 264162},
    [288007] = {event = "Feast of Winter Veil", vendorName = "Burlee Jinglepocket / Roz Copperpinch / T.J. Jinglepocket / Max Copperpinch", zone = "Founder's Point / Razorwind Shores / Ironforge / Orgrimmar", currency = "Enchanted Snowflake", currencyItemID = 264162},
    [288010] = {event = "Feast of Winter Veil", vendorName = "Burlee Jinglepocket / Roz Copperpinch / T.J. Jinglepocket / Max Copperpinch", zone = "Founder's Point / Razorwind Shores / Ironforge / Orgrimmar", currency = "Enchanted Snowflake", currencyItemID = 264162},
    [288012] = {event = "Feast of Winter Veil", vendorName = "Burlee Jinglepocket / Roz Copperpinch / T.J. Jinglepocket / Max Copperpinch", zone = "Founder's Point / Razorwind Shores / Ironforge / Orgrimmar", currency = "Enchanted Snowflake", currencyItemID = 264162},
    [288017] = {event = "Feast of Winter Veil", vendorName = "Burlee Jinglepocket / Roz Copperpinch / T.J. Jinglepocket / Max Copperpinch", zone = "Founder's Point / Razorwind Shores / Ironforge / Orgrimmar", currency = "Enchanted Snowflake", currencyItemID = 264162},
    [288042] = {event = "Feast of Winter Veil", vendorName = "Burlee Jinglepocket / Roz Copperpinch / T.J. Jinglepocket / Max Copperpinch", zone = "Founder's Point / Razorwind Shores / Ironforge / Orgrimmar", currency = "Enchanted Snowflake", currencyItemID = 264162},
    [288044] = {event = "Feast of Winter Veil", vendorName = "Burlee Jinglepocket / Roz Copperpinch / T.J. Jinglepocket / Max Copperpinch", zone = "Founder's Point / Razorwind Shores / Ironforge / Orgrimmar", currency = "Enchanted Snowflake", currencyItemID = 264162},
    [288046] = {event = "Feast of Winter Veil", vendorName = "Burlee Jinglepocket / Roz Copperpinch / T.J. Jinglepocket / Max Copperpinch", zone = "Founder's Point / Razorwind Shores / Ironforge / Orgrimmar", currency = "Enchanted Snowflake", currencyItemID = 264162},
    [288048] = {event = "Feast of Winter Veil", vendorName = "Burlee Jinglepocket / Roz Copperpinch / T.J. Jinglepocket / Max Copperpinch", zone = "Founder's Point / Razorwind Shores / Ironforge / Orgrimmar", currency = "Enchanted Snowflake", currencyItemID = 264162},
    [288050] = {event = "Feast of Winter Veil", vendorName = "Burlee Jinglepocket / Roz Copperpinch / T.J. Jinglepocket / Max Copperpinch", zone = "Founder's Point / Razorwind Shores / Ironforge / Orgrimmar", currency = "Enchanted Snowflake", currencyItemID = 264162},
    [288055] = {event = "Feast of Winter Veil", vendorName = "Burlee Jinglepocket / Roz Copperpinch / T.J. Jinglepocket / Max Copperpinch", zone = "Founder's Point / Razorwind Shores / Ironforge / Orgrimmar", currency = "Enchanted Snowflake", currencyItemID = 264162},
    [288057] = {event = "Feast of Winter Veil", vendorName = "Burlee Jinglepocket / Roz Copperpinch / T.J. Jinglepocket / Max Copperpinch", zone = "Founder's Point / Razorwind Shores / Ironforge / Orgrimmar", currency = "Enchanted Snowflake", currencyItemID = 264162},
    [288059] = {event = "Feast of Winter Veil", vendorName = "Burlee Jinglepocket / Roz Copperpinch / T.J. Jinglepocket / Max Copperpinch", zone = "Founder's Point / Razorwind Shores / Ironforge / Orgrimmar", currency = "Enchanted Snowflake", currencyItemID = 264162},
    [288063] = {event = "Feast of Winter Veil", vendorName = "Burlee Jinglepocket / Roz Copperpinch / T.J. Jinglepocket / Max Copperpinch", zone = "Founder's Point / Razorwind Shores / Ironforge / Orgrimmar", currency = "Enchanted Snowflake", currencyItemID = 264162},
    -- Greatfeather Pepe is no vendor. The catalog names the creature as the source, in Ironforge and Orgrimmar.
    [288769] = {event = "Feast of Winter Veil", vendorName = "Greatfeather Pepe", notVendor = true, zone = "Ironforge / Orgrimmar"},
    -- Classic Timewalking, Bobadormu [234555] (EventVendors below)
    [287649] = {event = "Classic Timewalking", vendorName = "Bobadormu", zone = "Stormwind City / Orgrimmar", currency = "Timewarped Badge"},
    [287652] = {event = "Classic Timewalking", vendorName = "Bobadormu", zone = "Stormwind City / Orgrimmar", currency = "Timewarped Badge"},
    [287662] = {event = "Classic Timewalking", vendorName = "Bobadormu", zone = "Stormwind City / Orgrimmar", currency = "Timewarped Badge"},
    [287665] = {event = "Classic Timewalking", vendorName = "Bobadormu", zone = "Stormwind City / Orgrimmar", currency = "Timewarped Badge"},
    -- Burning Crusade Timewalking, Cupri [98685] (EventVendors below)
    [287672] = {event = "Burning Crusade Timewalking", vendorName = "Cupri", zone = "Shattrath City", currency = "Timewarped Badge"},
    [287674] = {event = "Burning Crusade Timewalking", vendorName = "Cupri", zone = "Shattrath City", currency = "Timewarped Badge"},
    [287676] = {event = "Burning Crusade Timewalking", vendorName = "Cupri", zone = "Shattrath City", currency = "Timewarped Badge"},
    [287679] = {event = "Burning Crusade Timewalking", vendorName = "Cupri", zone = "Shattrath City", currency = "Timewarped Badge"},
    -- Wrath Timewalking, Auzin [98690] (EventVendors below)
    [287656] = {event = "Wrath Timewalking", vendorName = "Auzin", zone = "Dalaran", currency = "Timewarped Badge"},
    [287667] = {event = "Wrath Timewalking", vendorName = "Auzin", zone = "Dalaran", currency = "Timewarped Badge"},
    [287669] = {event = "Wrath Timewalking", vendorName = "Auzin", zone = "Dalaran", currency = "Timewarped Badge"},
    [287681] = {event = "Wrath Timewalking", vendorName = "Auzin", zone = "Dalaran", currency = "Timewarped Badge"},
    -- Cataclysm Timewalking, Kiatke [101759] (EventVendors below)
    [287688] = {event = "Cataclysm Timewalking", vendorName = "Kiatke", zone = "Stormwind City / Orgrimmar", currency = "Timewarped Badge"},
    [287690] = {event = "Cataclysm Timewalking", vendorName = "Kiatke", zone = "Stormwind City / Orgrimmar", currency = "Timewarped Badge"},
    [287699] = {event = "Cataclysm Timewalking", vendorName = "Kiatke", zone = "Stormwind City / Orgrimmar", currency = "Timewarped Badge"},
    [287701] = {event = "Cataclysm Timewalking", vendorName = "Kiatke", zone = "Stormwind City / Orgrimmar", currency = "Timewarped Badge"},
    -- Mists of Pandaria Timewalking, Mistweaver Xia [118828] (EventVendors below)
    [287705] = {event = "Mists of Pandaria Timewalking", vendorName = "Mistweaver Xia", zone = "Timeless Isle", currency = "Timewarped Badge"},
    [287707] = {event = "Mists of Pandaria Timewalking", vendorName = "Mistweaver Xia", zone = "Timeless Isle", currency = "Timewarped Badge"},
    [287709] = {event = "Mists of Pandaria Timewalking", vendorName = "Mistweaver Xia", zone = "Timeless Isle", currency = "Timewarped Badge"},
    [287711] = {event = "Mists of Pandaria Timewalking", vendorName = "Mistweaver Xia", zone = "Timeless Isle", currency = "Timewarped Badge"},
    -- Battle for Azeroth Timewalking, Churbro [239840] (EventVendors below)
    [287720] = {event = "Battle for Azeroth Timewalking", vendorName = "Churbro", zone = "Boralus / Dazar'alor", currency = "Timewarped Badge"},
    [287734] = {event = "Battle for Azeroth Timewalking", vendorName = "Churbro", zone = "Boralus / Dazar'alor", currency = "Timewarped Badge"},
    [287736] = {event = "Battle for Azeroth Timewalking", vendorName = "Churbro", zone = "Boralus / Dazar'alor", currency = "Timewarped Badge"},
    [287739] = {event = "Battle for Azeroth Timewalking", vendorName = "Churbro", zone = "Boralus / Dazar'alor", currency = "Timewarped Badge"},
    -- Shadowlands Timewalking, Collector Ta'steld [252687] (EventVendors below)
    [287741] = {event = "Shadowlands Timewalking", vendorName = "Collector Ta'steld", zone = "Oribos", currency = "Timewarped Badge"},
    [287743] = {event = "Shadowlands Timewalking", vendorName = "Collector Ta'steld", zone = "Oribos", currency = "Timewarped Badge"},
    [287745] = {event = "Shadowlands Timewalking", vendorName = "Collector Ta'steld", zone = "Oribos", currency = "Timewarped Badge"},
    [287747] = {event = "Shadowlands Timewalking", vendorName = "Collector Ta'steld", zone = "Oribos", currency = "Timewarped Badge"},
    -- Dragonflight Timewalking, Xydan [255019] (EventVendors below)
    [287722] = {event = "Dragonflight Timewalking", vendorName = "Xydan", zone = "Valdrakken", currency = "Timewarped Badge"},
    [287724] = {event = "Dragonflight Timewalking", vendorName = "Xydan", zone = "Valdrakken", currency = "Timewarped Badge"},
    [287726] = {event = "Dragonflight Timewalking", vendorName = "Xydan", zone = "Valdrakken", currency = "Timewarped Badge"},
    [287728] = {event = "Dragonflight Timewalking", vendorName = "Xydan", zone = "Valdrakken", currency = "Timewarped Badge"},
    [287730] = {event = "Dragonflight Timewalking", vendorName = "Xydan", zone = "Valdrakken", currency = "Timewarped Badge"},
    [287732] = {event = "Dragonflight Timewalking", vendorName = "Xydan", zone = "Valdrakken", currency = "Timewarped Badge"},
    [287749] = {event = "Dragonflight Timewalking", vendorName = "Xydan", zone = "Valdrakken", currency = "Timewarped Badge"},
    [287751] = {event = "Dragonflight Timewalking", vendorName = "Xydan", zone = "Valdrakken", currency = "Timewarped Badge"},
}

-- Attach event definitions for CalendarDetector cross-reference
HA.EventSources.EventDefinitions = EventDefinitions

-------------------------------------------------------------------------------
-- Event Vendors (vendor-centric, matching VendorDatabase schema)
-- Injected into VendorData when their holiday is active.
-- Noblegarden omitted: multi-location vendors with no single canonical NPC ID.
-- An entry whose wares are in VendorOffers carries no items key.
-------------------------------------------------------------------------------

HA.EventSources.EventVendors = {
    [273402] = { npcID = 273402, name = "Echo", mapID = 18, zone = "Tirisfal Glades", subzone = "Ruins of Lordaeron",
        x = 0.6232, y = 0.6674, faction = "Horde", event = "Hallow's End", _isEventVendor = true, scanConfirmed = "2026-10-19" },
    [273403] = { npcID = 273403, name = "Jack", mapID = 37, zone = "Elwynn Forest", subzone = "Stormwind Gate",
        x = 0.3197, y = 0.5029, faction = "Alliance", event = "Hallow's End", _isEventVendor = true, scanConfirmed = "2026-10-19" },
    [273472] = { npcID = 273472, name = "Cordula Wolfgang", mapID = 2352, zone = "Founder's Point",
        x = 0.5431, y = 0.327, event = "Hallow's End", _isEventVendor = true, scanConfirmed = "2026-10-19" },
    [273470] = { npcID = 273470, name = "Spew Gutsout", mapID = 2351, zone = "Razorwind Shores",
        x = 0.5241, y = 0.5441, event = "Hallow's End", _isEventVendor = true, scanConfirmed = "2026-10-19" },
    [271372] = { npcID = 271372, name = "Fizz Alechux", mapID = 2351, zone = "Razorwind Shores",
        x = 0.524, y = 0.544, event = "Brewfest", _isEventVendor = true },
    [271603] = { npcID = 271603, name = "Kay Stouthammer", mapID = 2352, zone = "Founder's Point",
        x = 0.543, y = 0.327, event = "Brewfest", _isEventVendor = true },
    [277593] = { npcID = 277593, name = "Burlee Jinglepocket", mapID = 2352, zone = "Founder's Point",
        x = 0.543, y = 0.327, event = "Feast of Winter Veil", _isEventVendor = true, scanConfirmed = "2026-12-31" },
    [277592] = { npcID = 277592, name = "Roz Copperpinch", mapID = 2351, zone = "Razorwind Shores",
        x = 0.524, y = 0.544, event = "Feast of Winter Veil", _isEventVendor = true, scanConfirmed = "2026-12-31" },
    [277026] = { npcID = 277026, name = "T.J. Jinglepocket", mapID = 87, zone = "Ironforge",
        x = 0.3354, y = 0.6683, faction = "Alliance", event = "Feast of Winter Veil", _isEventVendor = true, scanConfirmed = "2026-12-31" },
    [277030] = { npcID = 277030, name = "Max Copperpinch", mapID = 85, zone = "Orgrimmar", subzone = "Valley of Strength",
        x = 0.5265, y = 0.7761, faction = "Horde", event = "Feast of Winter Veil", _isEventVendor = true, scanConfirmed = "2026-12-31" },
    [234555] = { npcID = 234555, name = "Bobadormu", mapID = 84, zone = "Stormwind City",
        x = 0.560, y = 0.190, faction = "Alliance", altMapID = 85, altX = 0.528, altY = 0.830, altZone = "Orgrimmar",
        altFaction = "Horde", event = "Classic Timewalking", _isEventVendor = true },
    [101759] = { npcID = 101759, name = "Kiatke", mapID = 84, zone = "Stormwind City",
        x = 0.766, y = 0.166, faction = "Alliance", altMapID = 85, altX = 0.520, altY = 0.416, altZone = "Orgrimmar",
        altFaction = "Horde", event = "Cataclysm Timewalking", _isEventVendor = true },
    [239840] = { npcID = 239840, name = "Churbro", mapID = 1161, zone = "Boralus",
        x = 0.709, y = 0.172, faction = "Alliance", altMapID = 1165, altX = 0.460, altY = 0.949, altZone = "Dazar'alor",
        altFaction = "Horde", event = "Battle for Azeroth Timewalking", _isEventVendor = true },
    [98685] = { npcID = 98685, name = "Cupri", mapID = 111, zone = "Shattrath City",
        x = 0.546, y = 0.396, event = "Burning Crusade Timewalking", _isEventVendor = true },
    [98690] = { npcID = 98690, name = "Auzin", mapID = 125, zone = "Dalaran",
        x = 0.510, y = 0.476, event = "Wrath Timewalking", _isEventVendor = true },
    [118828] = { npcID = 118828, name = "Mistweaver Xia", mapID = 554, zone = "Timeless Isle",
        x = 0.430, y = 0.556, event = "Mists of Pandaria Timewalking", _isEventVendor = true },
    [252687] = { npcID = 252687, name = "Collector Ta'steld", mapID = 1670, zone = "Oribos",
        x = 0.5624, y = 0.6413, event = "Shadowlands Timewalking", _isEventVendor = true },
    [255019] = { npcID = 255019, name = "Xydan", mapID = 2112, zone = "Valdrakken",
        x = 0.814, y = 0.473, event = "Dragonflight Timewalking", _isEventVendor = true },
}

-- MapID index for EventVendors (mirrors VendorDatabase.ByMapID pattern)
HA.EventSources.EventVendorsByMapID = {}
-- A row with a second position (altMapID, which may be its own map) also gets a copy
-- standing there, indexed on the alt map; the primary row stays the one every
-- npcID lookup returns. The copy keeps the alt fields and is marked isAltPosition,
-- as on a VendorIdentity alt copy.
HA.EventSources.EventVendorAltCopies = {}
for npcID, vendor in pairs(HA.EventSources.EventVendors) do
    local mapID = vendor.mapID
    if mapID then
        if not HA.EventSources.EventVendorsByMapID[mapID] then
            HA.EventSources.EventVendorsByMapID[mapID] = {}
        end
        table.insert(HA.EventSources.EventVendorsByMapID[mapID], vendor)
    end
    local altMapID = vendor.altMapID
    if altMapID then
        local copy = {}
        for key, value in pairs(vendor) do copy[key] = value end
        copy.mapID, copy.x, copy.y = altMapID, vendor.altX, vendor.altY
        copy.zone, copy.subzone = vendor.altZone, vendor.altSubzone
        if vendor.altFaction then copy.faction, copy.altFaction = vendor.altFaction, vendor.faction end
        copy.areaID, copy.portal, copy.badgeMapID = nil, nil, nil
        copy.isAltPosition = true
        HA.EventSources.EventVendorAltCopies[npcID] = copy
        if not HA.EventSources.EventVendorsByMapID[altMapID] then
            HA.EventSources.EventVendorsByMapID[altMapID] = {}
        end
        table.insert(HA.EventSources.EventVendorsByMapID[altMapID], copy)
    end
end

-- Identical item rows share one table after load (number keys only; the named
-- tables above are not rows).
if HA.InternRows then
    HA.InternRows(HA.EventSources)
end
