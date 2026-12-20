Config = {}

------------------------------------------------------------------------
-- Common POP settings (do not remove). (Réglages communs POP.)
------------------------------------------------------------------------
Config.Locale = 'fr'          -- 'fr' | 'en' | 'es' | 'de' | 'ar'
Config.Debug = false          -- console logs (messages de diagnostic)
Config.Framework = 'auto'     -- 'auto' | 'esx' | 'qbcore' | 'qbox' | 'standalone'
Config.Inventory = 'auto'     -- 'auto' | 'pop_inventory' | 'ox_inventory' | 'qs-inventory' | 'qb-inventory' | 'ps-inventory' | 'framework' | 'none'
Config.Target    = 'auto'     -- 'auto' | 'ox_target' | 'qb-target' | 'prompt' (E key)
Config.Notify    = 'auto'     -- 'auto' | 'framework' | 'ox_lib' | 'pop' | 'native'
Config.AccentColor = '#ffffff'
Config.CashItem = 'cash'
Config.Keys = {
    Interact = { control = 38, label = 'E' }, -- native prompt (sans ox_target / qb-target)
    Cancel   = { control = 73, label = 'X' }, -- cancel a progress bar (annuler la barre)
}
Config.CallbackRateLimit = 10

------------------------------------------------------------------------
-- pop_lockpick
------------------------------------------------------------------------

-- Item used to lockpick vehicles and doors (already declared in pop_inventory/config/items_3.lua).
-- false = no item needed (standalone server without inventory). (false = aucun objet requis.)
Config.Item = 'lockpick'
Config.ItemLabel = 'Lockpick' -- shown in "You need: %s" (affiché dans « Il te faut : %s »)

-- Duration of the gesture before the mini-game, in ms. (Durée du geste avant le mini-jeu.)
Config.ProgressTime = { vehicle = 2500, hotwire = 3000, door = 2500 }

-- Mini-game levels sent to pop_skillcheck (same values as its own easy / medium / hard).
-- zone = size of the zone (degrees), speed = turns per second, rounds = hits needed.
Config.Difficulties = {
    easy   = { zone = 70, speed = 0.55, rounds = 2 },
    medium = { zone = 48, speed = 0.75, rounds = 3 },
    hard   = { zone = 30, speed = 1.0,  rounds = 4 },
}

-- Success chance drawn by the server when pop_skillcheck is not started (0.0 - 1.0).
-- (Chance de réussite tirée par le serveur si pop_skillcheck n'est pas lancé.)
Config.NoSkillcheckChance = 0.5

-- Vehicles. (Véhicules.)
Config.Vehicle = {
    Enabled = true,
    Distance = 2.5,      -- target distance (m) (distance de l'option)
    OnlyLocked = true,   -- option shown only on locked vehicles (option visible seulement si verrouillé)
    -- Difficulty by GTA vehicle class, false = cannot be lockpicked. (Difficulté par classe, false = impossible.)
    Classes = {
        [0] = 'easy',    -- Compacts
        [1] = 'easy',    -- Sedans
        [2] = 'medium',  -- SUVs
        [3] = 'medium',  -- Coupes
        [4] = 'medium',  -- Muscle
        [5] = 'medium',  -- Sports Classics
        [6] = 'hard',    -- Sports
        [7] = 'hard',    -- Super
        [8] = false,     -- Motorcycles (no doors)
        [9] = 'medium',  -- Off-road
        [10] = 'medium', -- Industrial
        [11] = 'medium', -- Utility
        [12] = 'easy',   -- Vans
        [13] = false,    -- Cycles
        [14] = false,    -- Boats
        [15] = false,    -- Helicopters
        [16] = false,    -- Planes
        [17] = 'medium', -- Service
        [18] = false,    -- Emergency
        [19] = false,    -- Military
        [20] = 'medium', -- Commercial
        [21] = false,    -- Trains
        [22] = 'hard',   -- Open wheel
    },
    -- Checked by the server (GetVehicleType). (Vérifié par le serveur.)
    BlockedTypes = { heli = true, plane = true, train = true, submarine = true, boat = true },
    -- Model names that can never be lockpicked. (Modèles jamais crochetables.)
    BlockedModels = { 'police', 'police2', 'police3', 'police4', 'policeb', 'sheriff', 'sheriff2', 'ambulance', 'firetruk' },
    BreakChance = 0.35,                        -- pick breaks on failure (le crochet casse en cas d'échec)
    AlarmChance = { fail = 0.6, success = 0.1 }, -- car alarm (alarme du véhicule)
}

-- Hotwire: start the engine without keys, from the driver seat. (Démarrage à chaud, au volant.)
Config.Hotwire = {
    Enabled = true,
    Key = 'Y',           -- default key, players can change it in Settings > Key Bindings > FiveM
                         -- (H is also the GTA headlights key) (H sert aussi aux phares dans GTA)
    Item = false,        -- item needed to hotwire, false = none (objet requis, false = aucun)
    BreakChance = 0.0,   -- only used if Item is set (seulement si Item est défini)
    -- Difficulty by class, false = impossible. Missing class = 'hard'. (Classe absente = 'hard'.)
    Classes = {
        [0] = 'medium', [1] = 'medium', [2] = 'hard', [3] = 'hard', [4] = 'medium', [5] = 'medium',
        [6] = 'hard', [7] = 'hard', [8] = 'medium', [9] = 'hard', [10] = 'hard', [11] = 'hard',
        [12] = 'medium', [13] = false, [14] = 'hard', [15] = false, [16] = false, [17] = 'hard',
        [18] = false, [19] = false, [20] = 'hard', [21] = false, [22] = 'hard',
    },
    -- A lockpicked vehicle does not start by itself until it is hotwired.
    -- (Un véhicule crocheté ne démarre pas tant qu'il n'est pas démarré à chaud.)
    BlockStolenEngine = true,
    -- Hint "[H] Hotwire" when sitting at the wheel of a vehicle without keys, engine off.
    Hint = true,
}

-- Keys resource (optional). Called on the client as exports[resource][name](arg) where arg is the
-- trimmed plate ('plate') or the vehicle handle ('vehicle'). It must return true when the player has the keys.
-- Leave resource = '' if you have no keys resource. (Ressource de clés facultative ; '' = aucune.)
Config.KeysExport = { resource = '', name = '', arg = 'plate' }

-- Does the player have the keys of this vehicle? (client) You can replace this function.
-- Default: true if hotwired by this script or if Config.KeysExport says so, false otherwise.
function Config.HasKeys(vehicle)
    local state = Entity(vehicle).state
    if state and state.popLockpickHotwired then return true end
    local k = Config.KeysExport
    if type(k) ~= 'table' or k.resource == '' or k.name == '' then return false end
    if GetResourceState(k.resource) ~= 'started' then return false end
    local arg = vehicle
    if k.arg == 'plate' then arg = (GetVehicleNumberPlateText(vehicle) or ''):gsub('^%s*(.-)%s*$', '%1') end
    local ok, res = pcall(function()
        local e = exports[k.resource]
        return e[k.name](e, arg)
    end)
    return ok and res == true
end

-- Called on the client after a successful hotwire (e.g. give temporary keys with your keys resource).
-- (Appelé côté client après un démarrage à chaud réussi.) Server side: event 'pop_lockpick:hotwired'.
function Config.OnHotwired(vehicle) end

-- pop_doorlock doors: groups with `Lockpick = true` in pop_doorlock/config.lua.
-- (Portes pop_doorlock : groupes avec `Lockpick = true` dans pop_doorlock/config.lua.)
Config.Doors = {
    Enabled = true,
    Difficulty = 'medium',
    Distance = 1.5,     -- target distance (m)
    BreakChance = 0.35,
    RelockAfter = 0,    -- seconds before the door locks again, 0 = never (relock auto, 0 = jamais)
}

-- Police alert. Uses pop_police (export createCall) if started.
-- Custom = function(src, kind, coords) end to use another dispatch instead (kind: 'vehicle' | 'hotwire' | 'door').
Config.Police = {
    Enabled = true,
    Chance = { vehicle = 0.15, hotwire = 0.1, door = 0.2 }, -- per attempt (par tentative)
    AlarmChance = 0.75,  -- when the car alarm goes off (quand l'alarme sonne)
    Level = 2,           -- pop_police level 1-3
    Custom = nil,
}

-- Anti-cheat. (Anti-triche.) The server is the only judge.
Config.Security = {
    Cooldown = 3,          -- seconds between two attempts (secondes entre deux tentatives)
    MaxPerMinute = 8,      -- attempts per minute (tentatives par minute)
    MinMsPerRound = 350,   -- minimum human time per mini-game round (temps minimum par manche)
    Tolerance = 400,       -- ms of network tolerance (tolérance réseau)
    MaxSeconds = 60,       -- an attempt expires after (une tentative expire après)
    DistanceMargin = 2.0,  -- extra meters allowed by the server (mètres en plus côté serveur)
}

-- Animations (dict, clip, flag) and the tool held in hand. (Animations et outil en main.)
Config.Anims = {
    vehicle = { dict = 'veh@break_in@0h@p_m_one@', clip = 'low_force_entry_ds', flag = 1 },
    hotwire = { dict = 'anim@amb@clubhouse@tutorial@bkr_tut_ig3@', clip = 'machinic_loop_mechandplayer', flag = 49 },
    door    = { dict = 'anim@amb@clubhouse@tutorial@bkr_tut_ig3@', clip = 'machinic_loop_mechandplayer', flag = 1 },
}
Config.Prop = { model = 'prop_tool_screwdvr01', bone = 57005, pos = vec3(0.12, 0.04, -0.02), rot = vec3(-80.0, 0.0, 0.0) }
