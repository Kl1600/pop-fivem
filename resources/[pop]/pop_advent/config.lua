Config = {}

------------------------------------------------------------------------
-- Common POP settings (do not remove) (réglages communs POP)
------------------------------------------------------------------------
Config.Locale = 'fr'      -- 'fr' | 'en' | 'es' | 'de' | 'ar' (language / langue)
Config.Debug = false
Config.Framework = 'auto' -- 'esx' | 'qbcore' | 'qbox' | 'standalone'
Config.Inventory = 'auto'
Config.Target    = 'auto'
Config.Notify    = 'auto'
Config.AccentColor = '#F57893' -- AllSide pink (used by the script's own UI without Unbbound)
Config.CashItem = 'cash'
Config.Keys = {
    Interact = { control = 38, label = 'E' },
    Cancel   = { control = 73, label = 'X' },
}
Config.CallbackRateLimit = 10

-- Unbbound (AllSide): interaction point, notifications and logs when it runs. false = POP bridge.
Config.Unbbound = true

------------------------------------------------------------------------
-- pop_advent : calendrier de l'Avent
------------------------------------------------------------------------

-- The clerk (calendar stand at the Mirror Park Christmas market).
Config.Clerk = {
    coords   = vector4(1382.48, -771.48, 67.37, 270.2), -- where the clerk stands, facing the visitors
    pedModel = 'a_f_y_hipster_02',
    scenario = 'WORLD_HUMAN_STAND_IMPATIENT',
    reach    = 1.6,   -- the E prompt is this far in front of the clerk (m)
    distance = 3.0,   -- the prompt shows within this distance of that point (m)
    serverDistance = 6.0,
}

-- "CALENDRIER DE NOËL" above the stand: height above the clerk point (m).
Config.SignHeight = 3.7

-- Map blip (nil = none). 266 = radar_fairground.
Config.Blip = nil

-- Server clock: the calendar day follows this time zone (hours from UTC). Paris = +1 in winter.
Config.UtcOffset = 1

-- Boxes of the calendar: [day of December] = reward. One box per player and per day, to open
-- on its day only (a missed day stays closed). Rewards: money = { account, amount } and/or
-- items = { { name, count } }. label = what the player is told.
Config.Month = 12
Config.Days = {
    [22] = { money = { account = 'cash', amount = 500 } },
    [23] = { money = { account = 'cash', amount = 1000 } },
    [24] = { money = { account = 'cash', amount = 2500 } },
}

-- Tests: force the calendar day (e.g. 22). nil = real date. Never leave it set in production.
Config.TestDay = nil

Config.NotifyDuration = 6000
