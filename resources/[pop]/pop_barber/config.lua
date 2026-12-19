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

-- ===== POP Barber =====
-- Salons (repris de pop_clothes) : point d'accueil.
Config.Shops = {
    { label = 'Barbier · Rockford Hills', coords = vec3(-814.308, -183.823, 37.568) },
    { label = 'Barbier · Davis',          coords = vec3(136.811, -1708.392, 29.291) },
    { label = 'Barbier · Vespucci',       coords = vec3(-1282.604, -1116.757, 6.990) },
    { label = 'Barbier · Sandy Shores',   coords = vec3(1931.513, 3729.671, 32.844) },
    { label = 'Barbier · Mirror Park',    coords = vec3(1212.840, -472.921, 66.208) },
    { label = 'Barbier · Hawick',         coords = vec3(-32.885, -152.319, 57.076) },
    { label = 'Barbier · Paleto Bay',     coords = vec3(-278.077, 6228.463, 31.695) },
}
Config.Blip = { sprite = 71, color = 3, scale = 0.7 }
-- Catégories : type (hair = coiffure, overlay = calque du visage), index du calque, prix, couleurs (hair / makeup / none).
Config.Categories = {
    { id = 'hair',     kind = 'hair',    price = 50, colors = 'hair' },
    { id = 'beard',    kind = 'overlay', overlay = 1,  price = 30, colors = 'hair',   opacity = true },
    { id = 'eyebrows', kind = 'overlay', overlay = 2,  price = 20, colors = 'hair',   opacity = true },
    { id = 'chest',    kind = 'overlay', overlay = 10, price = 40, colors = 'hair',   opacity = true },
    { id = 'makeup',   kind = 'overlay', overlay = 4,  price = 60, colors = 'none',   opacity = true },
    { id = 'lipstick', kind = 'overlay', overlay = 8,  price = 25, colors = 'makeup', opacity = true },
    { id = 'blush',    kind = 'overlay', overlay = 5,  price = 25, colors = 'makeup', opacity = true },
}
-- Caméra : distance et hauteur par cadrage (visage, buste, corps).
Config.Camera = {
    face  = { dist = 0.75, z = 0.65, fov = 32.0 },
    bust  = { dist = 1.2,  z = 0.45, fov = 40.0 },
    body  = { dist = 2.4,  z = 0.1,  fov = 45.0 },
}
