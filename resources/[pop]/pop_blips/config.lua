Config = {}

-- Langue : 'fr', 'en', 'es', 'de' ou 'ar'.
Config.Locale = 'fr'

-- pop_blips range la carte : chaque script POP déclare ses blips avec Bridge.AddBlip(catégorie, ...),
-- pop_blips leur donne le style de leur catégorie, les classe dans la légende de la carte
-- et supprime les doublons (deux blips de même catégorie trop proches).
-- Sans pop_blips, chaque script affiche quand même ses blips avec son propre style.

-- Taille par défaut des blips.
Config.DefaultScale = 0.7

-- Blips visibles sur la minimap seulement quand on est proche (la grande carte les montre tous).
Config.ShortRange = true

-- Catégories cachées sur tout le serveur, par exemple { 'shop', 'tattoo' }.
Config.Hidden = {}

-- Catégories : style commun (sprite, couleur, taille), distance de fusion des doublons (mètres)
-- et nom dans la légende (clé de langue cat_<catégorie>).
-- keepStyle = true : le blip garde le sprite et la couleur donnés par le script (entreprises, administrations).
-- Sprites : https://docs.fivem.net/docs/game-references/blips/
Config.Categories = {
    police      = { sprite = 60,  color = 29, scale = 0.8, merge = 30 },
    hospital    = { sprite = 61,  color = 2,  scale = 0.8, merge = 40 },
    morgue      = { sprite = 61,  color = 40, merge = 20 },
    government  = { keepStyle = true, merge = 20 },
    bank        = { sprite = 108, color = 2,  merge = 20 },
    shop        = { sprite = 52,  color = 0,  merge = 15 },
    fuel        = { sprite = 361, color = 1,  scale = 0.6, merge = 45 },
    clothes     = { sprite = 73,  color = 0,  merge = 15 },
    barber      = { sprite = 71,  color = 0,  merge = 15 },
    tattoo      = { sprite = 75,  color = 0,  merge = 15 },
    garage      = { sprite = 357, color = 3,  merge = 25 },
    jobgarage   = { sprite = 357, color = 38, merge = 25 },
    impound     = { sprite = 68,  color = 47, merge = 25 },
    mechanic    = { sprite = 446, color = 3,  merge = 30 },
    vehicleshop = { sprite = 326, color = 3,  merge = 30 },
    license     = { sprite = 408, color = 3,  merge = 20 },
    jobs        = { keepStyle = true, merge = 15 },
    business    = { keepStyle = true, merge = 10 },
    other       = { keepStyle = true, merge = 0 },
}

-- Ordre des catégories dans la légende de la grande carte.
Config.Order = {
    'police', 'hospital', 'government', 'bank', 'shop', 'fuel', 'clothes', 'barber', 'tattoo',
    'garage', 'jobgarage', 'impound', 'mechanic', 'vehicleshop', 'license', 'jobs', 'business', 'morgue', 'other',
}

Config.Debug = false
