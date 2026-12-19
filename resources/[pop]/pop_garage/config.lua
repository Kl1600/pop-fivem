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

-- ===== POP Garage =====
-- Garages publics : point d'accueil (à pied), places de sortie (vec4), rayon pour ranger un véhicule.
Config.Garages = {
    { id = 'legion',  label = 'Parking Legion Square', point = vec3(215.8, -810.1, 30.7), radius = 25.0,
      spawns = { vec4(229.7, -800.1, 30.6, 157.0), vec4(232.1, -795.0, 30.6, 157.0), vec4(234.4, -789.9, 30.6, 157.0) } },
    { id = 'pillbox', label = 'Parking Pillbox', point = vec3(275.8, -345.4, 45.2), radius = 25.0,
      spawns = { vec4(266.2, -332.3, 44.9, 250.0), vec4(268.2, -326.6, 44.9, 250.0) } },
    { id = 'airport', label = 'Parking Aéroport', point = vec3(-796.2, -2023.6, 9.2), radius = 30.0,
      spawns = { vec4(-779.8, -2040.2, 8.9, 315.0), vec4(-783.2, -2037.0, 8.9, 315.0) } },
}
-- Blip des garages (false pour les cacher).
Config.Blip = { sprite = 357, color = 3, scale = 0.7 }
-- Véhicule sorti mais introuvable (détruit, disparu) : on peut le récupérer contre ce prix. 0 = gratuit, false = interdit.
Config.ReturnFee = 250
-- Événement client déclenché quand un véhicule est sorti (clés). Exemple : 'vehiclekeys:client:SetOwner'. Vide = rien.
Config.KeysEvent = ''
-- Touche pour ranger le véhicule (en conduisant, dans la zone du garage).
Config.StoreKey = { control = 38, label = 'E' }
