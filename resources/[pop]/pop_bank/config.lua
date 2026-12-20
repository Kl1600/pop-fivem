Config = {}

------------------------------------------------------------------------
-- Common POP settings (Réglages communs POP, ne pas supprimer)
------------------------------------------------------------------------
Config.Locale = 'fr'            -- fr, en, es, de, ar (missing key falls back to en)
Config.Debug = false            -- console logs (messages de diagnostic)
Config.Framework = 'auto'       -- 'esx' | 'qbcore' | 'qbox' | 'standalone'
Config.Inventory = 'auto'       -- 'pop_inventory' | 'ox_inventory' | 'qs-inventory' | 'qb-inventory' | 'ps-inventory' | 'framework' | 'none'
Config.Target    = 'auto'       -- 'ox_target' | 'qb-target' | 'prompt'
Config.Notify    = 'auto'       -- 'framework' | 'ox_lib' | 'pop' | 'native'
Config.AccentColor = '#5695C8'
Config.CashItem = 'cash'        -- cash item when pop_inventory is running (objet argent liquide)
Config.Keys = {
    Interact = { control = 38, label = 'E' },
    Cancel   = { control = 73, label = 'X' },
}
Config.CallbackRateLimit = 10   -- calls per second, per player and per callback (0 = unlimited)

------------------------------------------------------------------------
-- pop_bank
------------------------------------------------------------------------
Config.Currency = '$'
Config.NotifyDuration = 6000
Config.MaxAmount = 1000000      -- max per operation (montant max par opération)
Config.HistoryDays = 60         -- history kept (jours d'historique gardés)

-- Bank branches (agences). Labels can be renamed here. coords = counter (guichet).
Config.UseDistance = 3.0
Config.ZoneSize = vector3(1.5, 1.5, 2.0)
Config.Blip = { sprite = 108, color = 2, scale = 0.7 }
Config.Banks = {
    { id = 'usa',         label = 'Banque - Los Santos',          coords = vector3(150.2, -1040.2, 30.3),   heading = 110.0 },
    { id = 'mexico',      label = 'Banque - Mexique (provisoire)', coords = vector3(2469.0, 4071.0, 39.0),   heading = 0.0 },
    { id = 'hawick',      label = 'Fleeca - Hawick',              coords = vector3(314.2, -278.8, 54.2),    heading = 160.0 },
    { id = 'burton',      label = 'Fleeca - Burton',              coords = vector3(-350.8, -49.6, 49.0),    heading = 160.0 },
    { id = 'rockford',    label = 'Fleeca - Rockford Hills',      coords = vector3(-1213.0, -330.4, 37.8),  heading = 207.0 },
    { id = 'greatocean',  label = 'Fleeca - Great Ocean',         coords = vector3(-2962.7, 482.3, 15.7),   heading = 268.0 },
    { id = 'harmony',     label = 'Fleeca - Route 68',            coords = vector3(1175.1, 2706.4, 38.1),   heading = 0.0 },
    { id = 'paleto',      label = 'Blaine County Savings',        coords = vector3(-112.2, 6469.3, 31.6),   heading = 315.0 },
    { id = 'pacific',     label = 'Pacific Standard',             coords = vector3(241.7, 220.7, 106.3),    heading = 340.0 },
}

-- ATMs (distributeurs) : GTA props, no blip.
Config.Atm = {
    Models = { 'prop_atm_01', 'prop_atm_02', 'prop_atm_03', 'prop_fleeca_atm' },
    Distance = 2.0,
    MaxWithdraw = 5000,                     -- per operation (par retrait)
    QuickAmounts = { 100, 500, 1000, 5000 },
}

-- Transfers (virements), at a branch only.
Config.Transfer = { Min = 1, Max = 500000 }

-- Account numbers (numéros de compte) : <Prefix>-<Digits>, same format as checksystem.
Config.AccountNumber = { Prefix = 'FB', Digits = 10 }

-- Company account (compte d'entreprise) : boss only. Prefix of the society account on ESX.
Config.Company = { Prefix = 'society_' }

-- Cheques (chèques) : needs an inventory with metadata (pop_inventory, ox, qs, qb...).
Config.Cheques = {
    Enabled = true,
    PerCheckbook = 20,
    Price = 250,            -- personal checkbook, paid from the account
    CompanyPrice = 1500,    -- company checkbook, paid from the company account
}

-- Bank card (carte bancaire) : when enabled, ATMs require it.
Config.Card = { Enabled = false, Item = 'creditcard', Price = 100 }

-- Safes (coffres pop_inventory, gardés de la v1).
Config.Safe = { Slots = 50, MaxWeight = 1000.0 }
