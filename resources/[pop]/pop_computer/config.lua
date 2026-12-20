Config = {}

-- ===== POP common settings (Réglages communs POP) =====
Config.Locale    = 'fr'      -- 'en' | 'fr' | 'es' | 'de' | 'ar' (missing key falls back to 'en')
Config.Debug     = false
Config.Framework = 'auto'    -- 'esx' | 'qbcore' | 'qbox' | 'standalone'
Config.Inventory = 'auto'    -- 'pop_inventory' | 'ox_inventory' | 'qs-inventory' | 'qb-inventory' | 'ps-inventory' | 'framework' | 'none'
Config.Target    = 'auto'    -- 'ox_target' | 'qb-target' | 'prompt'
Config.Notify    = 'auto'    -- 'framework' | 'ox_lib' | 'pop' | 'native'
Config.AccentColor = '#5695C8'
Config.CashItem  = 'cash'
Config.Keys = {
    Interact = { control = 38, label = 'E' },
    Cancel   = { control = 73, label = 'X' },
}
Config.CallbackRateLimit = 10

-- ===== Computer (Ordinateur) =====
Config.Model            = 'computer'  -- streamed prop (prop streamé, also used by pop_management)
Config.InteractDistance = 1.5         -- meters
Config.SpawnDistance    = 60.0        -- props appear within this distance (apparition des props)
Config.Animation        = { dict = 'anim@heists@prison_heiststation@cop_reactions', clip = 'cop_b_idle' }

-- Fixed computers (Ordinateurs fixes). jobs = nil: everyone; same format as Bridge.HasJob.
Config.Computers = {
    -- { coords = vector4(-1083.0, -245.9, 37.76, 207.0), jobs = nil },
    -- { coords = vector4(441.8, -978.9, 30.69, 180.0), jobs = { 'police' } },
}

-- Placeable computer item (Objet ordinateur posable)
Config.Placeable = {
    Enabled      = true,
    Item         = 'pop_computer',
    MaxPerPlayer = 2,
}

-- Mail
Config.Mail = {
    Domain        = 'popmail.ls',
    NotifyInGame  = true,   -- notify the recipient when the computer is closed (notifier hors ordinateur)
    RetentionDays = 30,     -- older mails are deleted on server start
}

-- Classified ads (Petites annonces)
Config.Ads = {
    Price        = 0,       -- bank cost to publish, 0 = free (coût de publication, 0 = gratuit)
    DurationDays = 7,
    MaxPerPlayer = 3,
}

-- Business directory (Annuaire des entreprises). Names stay here, not in locales.
-- job: open when at least one employee is on duty. coords: GPS button (facultatif).
Config.Directory = {
    { label = 'Los Santos Police Department', job = 'police',    phone = '911',      info = '', coords = vector3(425.1, -979.5, 30.7) },
    { label = 'Pillbox Hill Medical Center',  job = 'ambulance', phone = '912',      info = '', coords = vector3(298.6, -584.5, 43.3) },
    { label = 'Benny\'s Original Motor Works',job = 'mechanic',  phone = '555-0142', info = '', coords = vector3(-205.7, -1310.6, 31.3) },
}

-- Business management app (Appli Gestion) : shown only if this resource is started.
Config.Management = {
    Resource = 'pop_management',
    Page     = 'html/index.html?lap=0&theme=2026',
}

-- Wallpapers: files web/img/wallpapers/<id>.webp. The first one is the default.
Config.Wallpapers = { 'pop_dusk', 'pop_city', 'pop_coast', 'pop_desert', 'pop_night', 'pop_slate' }
