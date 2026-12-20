Config = {}

------------------------------------------------------------------------
-- Common POP settings (Réglages communs POP, ne pas supprimer)
------------------------------------------------------------------------
Config.Locale = 'fr'            -- fr, en, es, de, ar (missing key falls back to en)
Config.Debug = false
Config.Framework = 'auto'       -- 'esx' | 'qbcore' | 'qbox' | 'standalone'
Config.Inventory = 'auto'       -- read by bridge/server.lua only
Config.CashItem = 'cash'
Config.CallbackRateLimit = 10

------------------------------------------------------------------------
-- pop_logs
-- Webhooks are NEVER written here. In server.cfg (use "set", never "setr" or "sets") :
--   set pop_logs_webhook_default "https://discord.com/api/webhooks/..."
--   set pop_logs_webhook_bank    "https://discord.com/api/webhooks/..."
------------------------------------------------------------------------
Config.Username = 'POP Logs'    -- name shown by Discord (nom affiché)
Config.ServerName = 'POP'       -- embed footer (pied de l'embed)

-- Category colours (couleurs). Any other category uses 'default'.
Config.Categories = {
    default    = 0x5695C8,
    connect    = 0x3BA55C,
    disconnect = 0x99AAB5,
    death      = 0x2B2D31,
    chat       = 0x5695C8,
    bank       = 0xE0B94F,
    license    = 0x5695C8,
    police     = 0x3B5BDB,
    admin      = 0xE5484D,
    inventory  = 0x8E7CC3,
}

-- Automatic logs (logs automatiques).
Config.Auto = { connect = true, disconnect = true, death = true, chat = true }

-- Identifiers shown in player logs. 'ip' is possible but off by default (privacy).
Config.Identifiers = { 'license', 'discord', 'fivem' }
Config.ShowJob = true

-- Queue (file d'attente).
Config.Queue = {
    Interval = 1000,     -- ms minimum between two messages on the same webhook
    MaxSize = 500,       -- logs kept per webhook ; beyond, the oldest are dropped
    Retries = 3,         -- network or 5xx errors before dropping a message
}
