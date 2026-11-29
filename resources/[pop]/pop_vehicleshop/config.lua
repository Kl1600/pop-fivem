Config = {}

------------------------------------------------------------------------
-- Common POP settings (Réglages communs POP, ne pas supprimer)
------------------------------------------------------------------------
Config.Locale = 'fr'        -- fr, en, es, de, ar (missing key -> en)
Config.Debug = false
Config.Framework = 'auto'   -- 'esx' | 'qbcore' | 'qbox' | 'standalone'
Config.Inventory = 'auto'   -- 'pop_inventory' | 'ox_inventory' | 'qs-inventory' | 'qb-inventory' | 'ps-inventory' | 'framework' | 'none'
Config.Target    = 'auto'   -- 'ox_target' | 'qb-target' | 'prompt'
Config.Notify    = 'auto'   -- 'framework' | 'ox_lib' | 'pop' | 'native'
Config.AccentColor = '#5d90ec'
Config.CashItem = 'cash'
Config.Keys = {             -- controls used by the bridge (touches du bridge, PAS les clés de véhicule)
    Interact = { control = 38, label = 'E' },
    Cancel   = { control = 73, label = 'X' },
}
Config.CallbackRateLimit = 10

------------------------------------------------------------------------
-- pop_vehicleshop
------------------------------------------------------------------------
Config.Currency    = 'USD'       -- price format in the UI (Intl currency code)
Config.SpeedUnit   = 'kmh'       -- 'kmh' | 'mph'
Config.PlateFormat = 'POP ####'  -- # = digit, @ = letter, max 8 characters
Config.UseDistance = 5.0         -- max distance (server check) to the interaction point
Config.RegisterOwned = 'auto'    -- 'auto': also insert into owned_vehicles (ESX) / player_vehicles (QB/Qbox) if found ; false: never

Config.TestDrive = {
    Duration    = 60,     -- seconds
    MaxDistance = 500.0,  -- meters from the test spawn point
    Cooldown    = 120,    -- seconds between two test drives (server side)
}

Config.SignDuration    = 4000  -- ms: contract signing (progress + clipboard) before the purchase (signature du contrat)
Config.ReceiptDuration = 8000  -- ms: paper receipt shown after a purchase (facture affichée après l'achat)

-- Vehicle keys when pop_inventory is NOT running (server side). With pop_inventory: 'carkeys' item, automatic.
-- Default: qbx_vehiclekeys export, otherwise qb-vehiclekeys client event, otherwise nothing. Edit for your key script.
Config.GiveKeys = function(src, plate, netId)
    if GetResourceState('qbx_vehiclekeys') == 'started' then
        local ok = pcall(function()
            exports.qbx_vehiclekeys:GiveKeys(src, NetworkGetEntityFromNetworkId(netId))
        end)
        if ok then return end
    end
    if GetResourceState('qb-vehiclekeys') == 'started' then
        TriggerClientEvent('vehiclekeys:client:SetOwner', src, plate)
    end
end

-- Colors offered (GTA color indexes). Label = locale key 'color_<id>'.
Config.Colors = {
    { id = 'black',  primary = 0,   secondary = 0,   hex = '#0d1116' },
    { id = 'white',  primary = 111, secondary = 111, hex = '#f0f0f0' },
    { id = 'silver', primary = 4,   secondary = 4,   hex = '#a5a9a7' },
    { id = 'grey',   primary = 10,  secondary = 10,  hex = '#4f5459' },
    { id = 'red',    primary = 27,  secondary = 27,  hex = '#c00e1a' },
    { id = 'blue',   primary = 64,  secondary = 64,  hex = '#2354a1' },
    { id = 'green',  primary = 53,  secondary = 53,  hex = '#3a7d3f' },
    { id = 'yellow', primary = 88,  secondary = 88,  hex = '#ffcf20' },
}

-- Categories: labels shown as is, rename them freely (libellés renommables, ex. 'Berlines').
-- type = server spawn type, default 'automobile'.
Config.Categories = {
    { id = 'compacts',    label = 'Compacts' },
    { id = 'sedans',      label = 'Sedans' },
    { id = 'suvs',        label = 'SUVs' },
    { id = 'sports',      label = 'Sports' },
    { id = 'muscle',      label = 'Muscle' },
    { id = 'motorcycles', label = 'Motorcycles', type = 'bike' },
}

-- Dealerships. vehicles: { model, category, price, label? } (no label -> game name).
Config.Shops = {
    {
        id        = 'pdm',
        label     = 'Premium Deluxe Motorsport',
        blip      = { sprite = 326, color = 3, scale = 0.8 },          -- nil = no blip
        interact  = vector4(-56.79, -1098.77, 26.42, 25.0),           -- interaction point (xyz + zone heading), server distance check
        -- NPC seller (vendeur PNJ) : "See vehicles" is on him. nil = interaction zone on `interact`.
        -- Keep him within a few meters of `interact` (server distance check). Coords to check in game (à vérifier en jeu).
        seller    = { model = 'a_m_y_business_03', coords = vector4(-56.37, -1097.29, 26.42, 165.0) },
        display   = vector4(-47.5, -1097.2, 25.4, 120.0),             -- showroom preview spot
        camera    = { coords = vector3(-53.2, -1095.0, 26.9), fov = 50.0 }, -- points at display
        testDrive = vector4(-31.0, -1090.6, 26.0, 330.0),             -- test drive spawn
        delivery  = {                                                 -- purchase spawn points (first free one)
            vector4(-31.0, -1090.6, 26.0, 330.0),
            vector4(-28.6, -1085.6, 26.0, 330.0),
        },
        vehicles = {
            { model = 'blista',    category = 'compacts',    price = 15000 },
            { model = 'brioso',    category = 'compacts',    price = 18000 },
            { model = 'issi2',     category = 'compacts',    price = 14000 },
            { model = 'asea',      category = 'sedans',      price = 12000 },
            { model = 'fugitive',  category = 'sedans',      price = 24000 },
            { model = 'tailgater', category = 'sedans',      price = 30000 },
            { model = 'schafter2', category = 'sedans',      price = 45000 },
            { model = 'cavalcade', category = 'suvs',        price = 35000 },
            { model = 'granger',   category = 'suvs',        price = 38000 },
            { model = 'rocoto',    category = 'suvs',        price = 42000 },
            { model = 'baller2',   category = 'suvs',        price = 55000 },
            { model = 'buffalo',   category = 'sports',      price = 35000 },
            { model = 'sultan',    category = 'sports',      price = 40000 },
            { model = 'elegy2',    category = 'sports',      price = 95000 },
            { model = 'comet2',    category = 'sports',      price = 110000 },
            { model = 'jester',    category = 'sports',      price = 120000 },
            { model = 'dukes',     category = 'muscle',      price = 32000 },
            { model = 'sabregt',   category = 'muscle',      price = 28000 },
            { model = 'gauntlet',  category = 'muscle',      price = 38000 },
            { model = 'dominator', category = 'muscle',      price = 45000 },
            { model = 'faggio',    category = 'motorcycles', price = 3000 },
            { model = 'sanchez',   category = 'motorcycles', price = 8000 },
            { model = 'pcj',       category = 'motorcycles', price = 9000 },
            { model = 'akuma',     category = 'motorcycles', price = 22000 },
            { model = 'bati',      category = 'motorcycles', price = 25000 },
        },
    },
}
