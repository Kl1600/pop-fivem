Config = {}

------------------------------------------------------------------------
-- Common POP settings (Réglages communs POP, ne pas supprimer)
------------------------------------------------------------------------
Config.Locale = 'fr'          -- 'fr' | 'en' | 'es' | 'de' | 'ar'
Config.Debug = false
Config.Framework = 'auto'     -- 'esx' | 'qbcore' | 'qbox' | 'standalone'
Config.Inventory = 'auto'     -- 'pop_inventory' | 'ox_inventory' | 'qb-inventory' | ...
Config.Target    = 'auto'     -- 'ox_target' | 'qb-target' | 'prompt'
Config.Notify    = 'auto'     -- pop_notify if running (pop_notify s'il est lancé)
Config.AccentColor = '#ffffff'
Config.CashItem = 'cash'
Config.Keys = {
    Interact = { control = 38, label = 'E' },
    Cancel   = { control = 73, label = 'X' },
}
Config.CallbackRateLimit = 10

------------------------------------------------------------------------
-- pop_bennys
------------------------------------------------------------------------
-- Inventory resource used for item icons, labels and owned counts in the menu
-- (display only; payment always goes through the bridge and is checked server-side).
-- Optional: if it is not running, labels below are used and counts are hidden.
-- (Ressource d'inventaire pour les icônes et quantités affichées ; facultative.)
Config.ItemsResource = 'pop_inventory'

-- NUI base path of that inventory's images, and fallback icon.
Config.ItemIconBase = 'nui://pop_inventory/html/'
Config.UnknownIcon  = 'img/unknown.png'

-- Item cost per modification category (coût en objets par catégorie).
-- Each entry: { item = item name, qty = amount, label = display name, icon = 'img/x.png' }.
-- 'body' and 'extra' are charged per modified part (qty x number of parts).
-- Set a category to {} to make it free. Item names and labels can be renamed by your server.
Config.ItemCosts = {
    wheel = {
        { item = 'pneu', qty = 4, label = 'Pneu', icon = 'img/wheel.png' },
    },
    body = {
        { item = 'pieces_carrosserie', qty = 1, label = 'Pièces Carrosserie', icon = 'img/carpart.png' },
    },
    performance = {
        { item = 'pieces_moteur',       qty = 2, label = 'Pièces Moteur',       icon = 'img/motorpart.png' },
        { item = 'pieces_transmission', qty = 1, label = 'Pièces Transmission', icon = 'img/transmissionpart.png' },
        { item = 'freins',              qty = 1, label = 'Freins',              icon = 'img/brake.png' },
    },
    neon = {
        { item = 'pcb',      qty = 1, label = 'Circuit imprimé', icon = 'img/pcb.png' },
        { item = 'batterie', qty = 1, label = 'Batterie',        icon = 'img/carbattery.png' },
    },
    window = {
        { item = 'bouteille', qty = 1, label = 'Film teinté', icon = 'img/bouteille.png' },
    },
    plate = {
        { item = 'plaque', qty = 1, label = 'Plaque', icon = 'img/plaque.png' },
    },
    livery = {
        { item = 'pieces_carrosserie', qty = 1, label = 'Pièces Carrosserie', icon = 'img/carpart.png' },
    },
    extra = {
        { item = 'pieces_carrosserie', qty = 1, label = 'Pièces Carrosserie', icon = 'img/carpart.png' },
    },
}

-- Admin command to open the menu anywhere (commande admin)
Config.Command = 'bennys'

-- Benny's interaction point (point d'interaction)
Config.BennysCoords  = vector3(-211.9412, -1324.5264, 30.4547)
Config.BennysHeading = 177.6473
Config.BennysRadius  = 3.0

-- Max distance (server-side) between player and Benny's to pay; admins are exempt.
Config.PayDistance   = 30.0

-- Camera per category, offsets in the vehicle's LOCAL space:
-- { right(+)/left(-), front(+)/back(-), up(+)/down(-) }. pos = camera, look = target.
-- (Caméra par catégorie, décalages dans le repère du véhicule.)
Config.CameraFov = 50.0
Config.Cameras = {
    wheels  = { pos = {  3.0,  1.6,  0.2 }, look = {  0.0,  1.6,  0.1 } },  -- roue avant, vue basse
    body    = { pos = {  4.4,  0.0,  1.0 }, look = {  0.0,  0.0,  0.5 } },  -- profil complet
    perf    = { pos = {  0.0,  4.4,  1.3 }, look = {  0.0,  1.6,  0.6 } },  -- capot / moteur de face
    neons   = { pos = {  3.2,  2.2,  0.1 }, look = {  0.0,  0.0, -0.3 } },  -- bas de caisse
    windows = { pos = {  2.6,  0.4,  1.3 }, look = {  0.0,  0.2,  1.0 } },  -- vitres latérales
    plate   = { pos = {  0.0, -4.2,  0.8 }, look = {  0.0, -2.2,  0.5 } },  -- plaque arrière
    liveries= { pos = {  4.8,  0.0,  1.4 }, look = {  0.0,  0.0,  0.5 } },  -- profil élevé, flanc/livrée
    extras  = { pos = {  3.2, -3.2,  1.4 }, look = {  0.0,  0.0,  0.6 } },  -- 3/4 arrière, accessoires
}
