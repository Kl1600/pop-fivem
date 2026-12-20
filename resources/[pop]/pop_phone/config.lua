Config = {}

-- ===== Common POP settings (réglages communs, copiés de templates/pop_base, ne pas renommer) =====
Config.Locale = 'fr'          -- en, fr, es, de, ar (a missing key falls back to 'en')
Config.Debug = false          -- console logs (journal)
Config.Framework = 'auto'     -- 'esx' | 'qbcore' | 'qbox' | 'standalone'
Config.Inventory = 'auto'     -- 'pop_inventory' | 'ox_inventory' | 'qs-inventory' | 'qb-inventory' | 'ps-inventory' | 'framework' | 'none'
Config.Target    = 'auto'     -- unused by pop_phone, kept for the common block
Config.Notify    = 'auto'     -- 'framework' | 'ox_lib' | 'pop' | 'native'
Config.AccentColor = '#5d90ec'
Config.CashItem = 'cash'
Config.Keys = {
    Interact = { control = 38, label = 'E' },
    Cancel   = { control = 73, label = 'X' },
}
Config.CallbackRateLimit = 10

-- ===== pop_phone =====
-- Item needed to use the phone (objet requis). Ignored when no item inventory is found (standalone / 'none'). false = never required.
Config.Item = 'phone'
-- Default key (touche par défaut) ; each player can change it in FiveM key bindings.
Config.OpenKey = 'F1'
-- Phone number format: # = digit (même format que POP Tab).
Config.NumberFormat = '###-####'
-- Seconds before an unanswered call becomes missed (sonnerie).
Config.RingSeconds = 25
-- pma-voice call channel = CallChannelBase + call id (far from POP Tab channels 9000+).
Config.CallChannelBase = 1000000
-- Photos kept per character (photos par personnage).
Config.MaxPhotos = 50
-- Messages, calls and transfers older than this are deleted at startup (jours).
Config.RetentionDays = 60
-- Files in web/wallpapers/ and web/sounds/ (add your own files, list them here).
Config.Wallpapers = { 'pop-1.webp', 'pop-2.webp', 'pop-3.webp', 'pop-4.webp' }
Config.Ringtones  = { 'ring-1.ogg', 'ring-2.ogg', 'ring-3.ogg' }
-- Currency symbol shown in the Bank app (symbole monétaire).
Config.Currency = '$'
-- Bank app (shown only if pop_bank is started and a framework is found).
Config.Bank = { MaxTransfer = 100000 }
-- Emergency services. Name shown = locale key service_<id>. jobs = Bridge.HasJob format.
Config.Services = {
    { id = 'police',   jobs = { 'police', 'sheriff' }, color = '#2f6fd6', icon = 'shield', blip = { sprite = 60,  color = 3 } },
    { id = 'ems',      jobs = { 'ambulance' },         color = '#d64545', icon = 'cross',  blip = { sprite = 61,  color = 1 } },
    { id = 'mechanic', jobs = { 'mechanic' },          color = '#e0a030', icon = 'wrench', blip = { sprite = 446, color = 5 } },
}
-- How long a service alert stays on the responder's map (secondes).
Config.AlertBlipSeconds = 120
-- Prop in hand (objet en main).
Config.Prop = { model = 'prop_npc_phone_02', bone = 28422, offset = vec3(0.0, 0.0, 0.0), rot = vec3(0.0, 0.0, 0.0) }
