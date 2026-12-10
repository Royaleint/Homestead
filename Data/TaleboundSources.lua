-- TaleboundSources.lua — Static source data for decor sold in the Talebound game mode.
--
-- Schema:
--   [itemID] = {
--       name = "Talebound",
--       mode = "Talebound",
--       cost = { currencies = { { id = 3361, amount = number } } },  -- 3361 is Bound Silver
--   }
local _, HA = ...

HA.TaleboundSources = {
    [263490] = { name = "Talebound", mode = "Talebound", cost = { currencies = { { id = 3361, amount = 800 } } } },
    [263884] = { name = "Talebound", mode = "Talebound", cost = { currencies = { { id = 3361, amount = 1000 } } } },
    [263885] = { name = "Talebound", mode = "Talebound", cost = { currencies = { { id = 3361, amount = 800 } } } },
    [263886] = { name = "Talebound", mode = "Talebound", cost = { currencies = { { id = 3361, amount = 800 } } } },
    [269576] = { name = "Talebound", mode = "Talebound", cost = { currencies = { { id = 3361, amount = 800 } } } },
    [269638] = { name = "Talebound", mode = "Talebound", cost = { currencies = { { id = 3361, amount = 800 } } } },
    [272134] = { name = "Talebound", mode = "Talebound", cost = { currencies = { { id = 3361, amount = 200 } } } },
    [281596] = { name = "Talebound", mode = "Talebound", cost = { currencies = { { id = 3361, amount = 500 } } } },
    [287862] = { name = "Talebound", mode = "Talebound", cost = { currencies = { { id = 3361, amount = 200 } } } },
    [287900] = { name = "Talebound", mode = "Talebound", cost = { currencies = { { id = 3361, amount = 500 } } } },
    [287902] = { name = "Talebound", mode = "Talebound", cost = { currencies = { { id = 3361, amount = 200 } } } },
    [287904] = { name = "Talebound", mode = "Talebound", cost = { currencies = { { id = 3361, amount = 500 } } } },
    [287906] = { name = "Talebound", mode = "Talebound", cost = { currencies = { { id = 3361, amount = 800 } } } },
    [287908] = { name = "Talebound", mode = "Talebound", cost = { currencies = { { id = 3361, amount = 300 } } } },
    [287910] = { name = "Talebound", mode = "Talebound", cost = { currencies = { { id = 3361, amount = 300 } } } },
    [287913] = { name = "Talebound", mode = "Talebound", cost = { currencies = { { id = 3361, amount = 500 } } } },
    [287915] = { name = "Talebound", mode = "Talebound", cost = { currencies = { { id = 3361, amount = 500 } } } },
    [287917] = { name = "Talebound", mode = "Talebound", cost = { currencies = { { id = 3361, amount = 500 } } } },
    [287981] = { name = "Talebound", mode = "Talebound", cost = { currencies = { { id = 3361, amount = 200 } } } },
    [287983] = { name = "Talebound", mode = "Talebound", cost = { currencies = { { id = 3361, amount = 500 } } } },
    [288733] = { name = "Talebound", mode = "Talebound", cost = { currencies = { { id = 3361, amount = 500 } } } },
    [288740] = { name = "Talebound", mode = "Talebound", cost = { currencies = { { id = 3361, amount = 500 } } } },
    [288745] = { name = "Talebound", mode = "Talebound", cost = { currencies = { { id = 3361, amount = 500 } } } },
    [288747] = { name = "Talebound", mode = "Talebound", cost = { currencies = { { id = 3361, amount = 500 } } } },
    [288749] = { name = "Talebound", mode = "Talebound", cost = { currencies = { { id = 3361, amount = 500 } } } },
    [288751] = { name = "Talebound", mode = "Talebound", cost = { currencies = { { id = 3361, amount = 500 } } } },
}

-- Identical rows share one table after load. Rows are read-only.
if HA.InternRows then
    HA.InternRows(HA.TaleboundSources)
end
