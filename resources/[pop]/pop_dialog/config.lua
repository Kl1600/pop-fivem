Config = {}

-- Langue : en, fr, es, de, it, pt, nl, pl, tr, ar (une clé absente retombe sur 'en').
Config.Locale = 'fr'

-- Affiche les messages de diagnostic dans la console.
Config.Debug = false

-- 'auto' détecte ce qui est lancé. Sinon, forcer :
Config.Framework = 'auto' -- 'esx' | 'qbcore' | 'qbox' | 'standalone'
Config.Inventory = 'auto' -- 'pop_inventory' | 'ox_inventory' | 'qs-inventory' | 'qb-inventory' | 'ps-inventory' | 'framework' | 'none'
Config.Target    = 'auto' -- 'ox_target' | 'qb-target' | 'prompt'
Config.Notify    = 'auto' -- 'framework' | 'ox_lib' | 'pop' | 'native'

-- Couleur d'accent du kit d'interface (web/kit). Les scripts existants gardent leurs couleurs d'origine.
Config.AccentColor = '#ffffff'

-- Avec pop_inventory, l'argent liquide est cet objet (Bridge.GetMoney/AddMoney/RemoveMoney 'cash').
Config.CashItem = 'cash'

-- Touches (numéros de contrôle GTA : https://docs.fivem.net/docs/game-references/controls/).
Config.Keys = {
    Interact = { control = 38, label = 'E' }, -- prompt natif (sans ox_target / qb-target)
    Cancel   = { control = 73, label = 'X' }, -- annuler une barre de progression
}

-- Anti-spam des callbacks : appels max par seconde, par joueur et par callback (0 = illimité).
Config.CallbackRateLimit = 10

-- ===== POP Dialog =====
-- Caméra sur le visage du PNJ pendant la conversation.
Config.Camera = { enabled = true, distance = 1.1, height = 0.62, fov = 38.0 }
-- Distance d'interaction avec un PNJ ajouté par AddPed.
Config.TalkDistance = 2.2
-- PNJ de ce serveur (facultatif, les autres scripts peuvent aussi appeler exports.pop_dialog:AddPed).
-- options : { label, event = 'client:event', serverEvent = 'server:event', args = {...}, close = true }
Config.Peds = {
    -- { id = 'concession', model = 's_m_m_autoshop_01', coords = vec4(-56.7, -1098.8, 26.4, 25.0), name = 'Marco', role = 'Vendeur · Concession',
    --   text = 'Bienvenue, qu’est-ce que tu cherches ?',
    --   options = { { label = 'Je veux acheter une voiture', event = 'pop_vehicleshop:client:open' }, { label = 'Au revoir' } } },
}
