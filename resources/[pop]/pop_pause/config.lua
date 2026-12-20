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
Config.AccentColor = '#5695C8'

-- Avec pop_inventory, l'argent liquide est cet objet (Bridge.GetMoney/AddMoney/RemoveMoney 'cash').
Config.CashItem = 'cash'

-- Touches (numéros de contrôle GTA : https://docs.fivem.net/docs/game-references/controls/).
Config.Keys = {
    Interact = { control = 38, label = 'E' }, -- prompt natif (sans ox_target / qb-target)
    Cancel   = { control = 73, label = 'X' }, -- annuler une barre de progression
}

-- Anti-spam des callbacks : appels max par seconde, par joueur et par callback (0 = illimité).
Config.CallbackRateLimit = 10

-- ===== POP Pause =====
-- Nom affiché en haut du menu.
Config.ServerName = 'POP Roleplay'
-- Liens ouverts dans le navigateur du joueur (laisser vide pour cacher la tuile / le bouton).
Config.StoreUrl = ''
Config.DiscordUrl = ''
-- Signalements de bug : longueur max, délai entre deux envois (secondes).
-- Webhook Discord : jamais dans le dépôt, convar serveur `set pop_pause_webhook "https://..."`.
Config.Report = { MaxLength = 600, Cooldown = 120 }
-- Réglages par défaut d'un nouveau joueur (gardés ensuite sur son PC, KVP).
Config.Defaults = { hud = true, minimap = true, cinema = false, blur = true }

-- Carte POP (dans le menu, sans le menu de GTA) : zone d'affichage à l'écran (0..1), zoom de départ et limites.
Config.Map = { x = 0.30, y = 0.15, w = 0.40, h = 0.71, zoom = 1100, minZoom = 200, maxZoom = 1400 }
-- Tuile « Carte » de l'accueil : le vrai radar s'y affiche en direct (mêmes valeurs que web/style.css, .t-map).
Config.MapTile = { x = 0.234, y = 0.178, w = 0.375, h = 0.415, zoom = 900 }
-- Réglage du radar dans le cadre de la carte (mesuré en 16:9). Se règle en jeu, sans toucher à ce fichier :
-- ouvrir la carte, taper /pop_carte_reglage (F8), ajuster aux flèches, Entrée. Le réglage est enregistré
-- sur le serveur (mapfix.json) et envoyé à tous les joueurs. Ces valeurs ne servent que s'il n'existe pas.
Config.MapFix = { ox = 0.0506, oy = -0.0377, sx = 0.937, sy = 0.933 }
-- Limites de déplacement de la carte (coordonnées du monde) : au-delà, GTA affiche « HIDDEN ».
Config.MapBounds = { minX = -3800.0, maxX = 4300.0, minY = -4000.0, maxY = 7800.0 }
-- Tuile « Aide » : touches utiles du serveur (libellé, touche).
Config.Help = {
    { label = 'Inventaire', key = 'TAB' },
    { label = 'Tablette', key = 'F2' },
    { label = 'Emotes', key = 'F5' },
    { label = 'Interagir', key = 'ALT' },
}
-- Destinations GPS proposées sur la carte (label, coordonnées). À adapter au serveur.
Config.Places = {
    { label = 'Hôpital Pillbox',          coords = vec2(298.6, -584.5) },
    { label = 'Commissariat Mission Row', coords = vec2(428.0, -981.0) },
    { label = 'Parking Legion Square',    coords = vec2(215.8, -810.1) },
    { label = 'Banque Fleeca',            coords = vec2(149.9, -1040.2) },
    { label = 'Concession',               coords = vec2(-56.7, -1098.8) },
    { label = 'Mécanicien',               coords = vec2(-205.6, -1306.0) },
    { label = 'Aéroport',                 coords = vec2(-1037.0, -2737.0) },
}
