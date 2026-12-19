-- pop_showcase : menu F1 qui présente les interfaces POP.
-- Aucun thread permanent : tout passe par la commande, la touche et les callbacks NUI (0,00 ms au repos).

local isOpen = false
local allowedResources = {}
for _, name in ipairs(Config.Resources) do allowedResources[name] = true end

local function notify(text)
    BeginTextCommandThefeedPost('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandThefeedPostTicker(false, false)
end

-- Lit locales/<lang>.lua d'un script POP dans un environnement isolé (seule la table Locales est visible).
local function readLocale(resource, lang)
    local source = LoadResourceFile(resource, ('locales/%s.lua'):format(lang))
    if not source then return nil end
    local env = { Locales = {} }
    local chunk = load(source, ('@%s/locales/%s.lua'):format(resource, lang), 't', env)
    if not chunk then return nil end
    local ok = pcall(chunk)
    if not ok then return nil end
    return env.Locales[lang]
end

local function localeTable(resource, lang)
    local merged = {}
    for k, v in pairs(readLocale(resource, 'en') or {}) do merged[k] = v end
    if lang ~= 'en' then
        for k, v in pairs(readLocale(resource, lang) or {}) do merged[k] = v end
    end
    return merged
end

local function resourceStates()
    local states = {}
    for _, name in ipairs(Config.Resources) do
        states[name] = GetResourceState(name) == 'started'
    end
    return states
end

-- Caméra sur le vrai personnage (inventaire) : il apparaît au centre, derrière l'interface.
local pedCam = nil
local function setPedCam(on)
    if on and not pedCam then
        local ped = PlayerPedId()
        local pos = GetOffsetFromEntityInWorldCoords(ped, 0.0, 4.3, 0.15)
        local target = GetOffsetFromEntityInWorldCoords(ped, 0.0, 0.0, -0.05)
        pedCam = CreateCamWithParams('DEFAULT_SCRIPTED_CAMERA', pos.x, pos.y, pos.z, 0.0, 0.0, 0.0, 40.0, false, 0)
        PointCamAtCoord(pedCam, target.x, target.y, target.z)
        SetCamActive(pedCam, true)
        RenderScriptCams(true, true, 400, true, true)
    elseif not on and pedCam then
        RenderScriptCams(false, true, 400, true, true)
        DestroyCam(pedCam, false)
        pedCam = nil
    end
end

-- ---------------- Actions réelles des démos ----------------

-- Vraie carte du jeu dans le cadre du menu pause : on déplace la mini-carte à l'emplacement
-- indiqué par la NUI (fractions de l'écran), en rectangle. pop_hud la remet en rond à la sortie.
local mapOn = false
local mapZoom = 900
local function setMap(on, r)
    if on then
        mapOn = true
        LocalPlayer.state:set('popMapOverride', true, false)
        RemoveReplaceTexture('platform:/textures/graphics', 'radarmasksm')
        SetMinimapClipType(0)
        for _, comp in ipairs({ 'minimap', 'minimap_mask', 'minimap_blur' }) do
            SetMinimapComponentPosition(comp, 'L', 'T', r.x, r.y, r.w, r.h)
        end
        DisplayRadar(true)
        SetRadarBigmapEnabled(true, false)
        Wait(50)
        SetRadarBigmapEnabled(false, false)
        SetRadarZoom(mapZoom)
    elseif mapOn then
        mapOn = false
        LocalPlayer.state:set('popMapOverride', false, false)
        if GetResourceState('pop_hud') == 'started' then
            TriggerEvent('pop_hud:client:resetMinimap')
        else
            -- Positions d'origine de GTA
            SetMinimapClipType(0)
            SetMinimapComponentPosition('minimap', 'L', 'B', -0.0045, 0.002, 0.150, 0.188888)
            SetMinimapComponentPosition('minimap_mask', 'L', 'B', 0.020, 0.032, 0.111, 0.159)
            SetMinimapComponentPosition('minimap_blur', 'L', 'B', -0.03, 0.022, 0.266, 0.237)
            SetRadarBigmapEnabled(true, false)
            Wait(50)
            SetRadarBigmapEnabled(false, false)
        end
        -- Retour à la liste : la mini-carte reste cachée
        if isOpen and Config.HideRadar then DisplayRadar(false) end
    end
end

local function num(v, lo, hi)
    v = tonumber(v)
    if not v or v ~= v then return nil end
    if v < lo then v = lo elseif v > hi then v = hi end
    return v
end

RegisterNUICallback('map', function(data, cb)
    if type(data) == 'table' and data.on then
        local r = { x = num(data.x, 0, 1), y = num(data.y, 0, 1), w = num(data.w, 0.05, 1), h = num(data.h, 0.05, 1) }
        if r.x and r.y and r.w and r.h then CreateThread(function() setMap(true, r) end) end
    else
        CreateThread(function() setMap(false) end)
    end
    cb('ok')
end)

RegisterNUICallback('mapZoom', function(data, cb)
    local d = type(data) == 'table' and tonumber(data.delta) or 0
    mapZoom = math.max(0, math.min(1400, mapZoom + (d > 0 and -150 or 150)))
    if mapOn then SetRadarZoom(mapZoom) end
    cb('ok')
end)

-- Point GPS réel (lieux fixes du concept, pas de coordonnées libres)
local PLACES = {
    bennys  = vector2(-205.6, -1308.6),
    pillbox = vector2(298.6, -584.5),
    impound = vector2(409.1, -1623.2),
}
RegisterNUICallback('waypoint', function(data, cb)
    local p = type(data) == 'table' and PLACES[data.place]
    if p then SetNewWaypoint(p.x, p.y) elseif type(data) == 'table' and data.off then SetWaypointOff() end
    cb('ok')
end)

-- Garage : sort un vrai véhicule devant le joueur (local, visible par toi seul), et le range.
local ALLOWED_CARS = { sultanrs = true, infernus = true, baller = true, tornado = true, bati = true, schafter2 = true }
local spawned = nil
local function storeVehicle()
    if spawned and DoesEntityExist(spawned) then DeleteEntity(spawned) end
    spawned = nil
end
RegisterNUICallback('spawnVehicle', function(data, cb)
    local model = type(data) == 'table' and data.model
    if not ALLOWED_CARS[model] then return cb({ ok = false }) end
    CreateThread(function()
        storeVehicle()
        local hash = joaat(model)
        RequestModel(hash)
        local t = GetGameTimer() + 5000
        while not HasModelLoaded(hash) and GetGameTimer() < t do Wait(50) end
        if not HasModelLoaded(hash) then return end
        local ped = PlayerPedId()
        local pos = GetOffsetFromEntityInWorldCoords(ped, 0.0, 5.0, 0.0)
        spawned = CreateVehicle(hash, pos.x, pos.y, pos.z, GetEntityHeading(ped) + 90.0, false, false)
        SetVehicleOnGroundProperly(spawned)
        SetVehicleNumberPlateText(spawned, tostring(data.plate or 'POP'):sub(1, 8))
        SetModelAsNoLongerNeeded(hash)
    end)
    cb({ ok = true })
end)
-- Démo du créateur : tourner la souris fait tourner ton perso (rien d'autre ne change)
RegisterNUICallback('pedHeading', function(data, cb)
    local ped = PlayerPedId()
    SetEntityHeading(ped, GetEntityHeading(ped) + num(data.delta, -50, 50) * 0.5)
    cb('ok')
end)

-- Démo du créateur : style et code du vrai pop_charcreator, lus ici (aucune donnée du joueur)
RegisterNUICallback('ccAssets', function(_, cb)
    if GetResourceState('pop_charcreator') ~= 'started' then return cb({}) end
    cb({
        css = LoadResourceFile('pop_charcreator', 'html/style.css'),
        js = LoadResourceFile('pop_charcreator', 'html/script.js'),
    })
end)

RegisterNUICallback('storeVehicle', function(_, cb)
    storeVehicle()
    cb('ok')
end)

local function close()
    if not isOpen then return end
    isOpen = false
    setPedCam(false)
    CreateThread(function() setMap(false) end)
    storeVehicle()
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
    LocalPlayer.state:set('showcaseOpen', false, false)
    if Config.HideRadar and GetResourceState('pop_hud') ~= 'started' then DisplayRadar(true) end
end

local function open()
    isOpen = true
    SetNuiFocus(true, true)
    -- pop_hud lit ce state et garde la mini-carte cachée tant que la liste est ouverte
    if Config.HideRadar then LocalPlayer.state:set('showcaseOpen', true, false) DisplayRadar(false) end
    local female = GetEntityModel(PlayerPedId()) == GetHashKey('mp_f_freemode_01')
    SendNUIMessage({ action = 'open', lang = Config.Locale, resources = resourceStates(), female = female })
end

local function toggle()
    if isOpen then return close() end
    TriggerServerEvent('pop_showcase:server:request')
end
RegisterCommand(Config.Command, toggle, false)
RegisterCommand(Config.KeyCommand, toggle, false)
RegisterKeyMapping(Config.KeyCommand, 'Vitrine des interfaces POP', 'keyboard', Config.Key)

RegisterNetEvent('pop_showcase:client:open', function(allowed)
    if not allowed then
        notify('Vitrine POP : accès réservé aux admins.')
        return
    end
    open()
end)

-- ---------------- Callbacks NUI ----------------

-- Vraies interfaces du serveur ouvertes depuis la liste (liste blanche).
-- La liste se ferme, l'interface s'ouvre, puis la liste revient quand le joueur la ferme.
local function clothesDemo(kind)
    return {
        resource = 'pop_clothes',
        open = function() TriggerEvent('pop_clothes:client:openDemo', kind) end,
        isOpen = function() return LocalPlayer.state.popClothesDemo == true end,
    }
end

local LAUNCH = {
    clothes = clothesDemo('clothing'),
    tattoos = clothesDemo('tattoo'),
    inventory = {
        resource = 'pop_inventory',
        open = function() TriggerEvent('pop_inventory:client:openInventory') end,
        isOpen = function() local ok, v = pcall(function() return exports.pop_inventory:IsInventoryOpen() end) return ok and v == true end,
    },
}

local launching = false
local function launch(id)
    local l = LAUNCH[id]
    if launching or not isOpen or not l or GetResourceState(l.resource) ~= 'started' then return false end
    launching = true
    close()
    CreateThread(function()
        Wait(150) -- le focus NUI de la liste doit être relâché
        l.open()
        local t = GetGameTimer() + 2000
        while not l.isOpen() and GetGameTimer() < t do Wait(50) end
        if l.isOpen() then
            while l.isOpen() do Wait(250) end
            Wait(150)
        end
        launching = false
        if not isOpen then open() end
    end)
    return true
end

RegisterNUICallback('launch', function(data, cb)
    cb(launch(data and data.id) and 'ok' or 'error')
end)

-- Depuis une démo affichée dans la liste (ex. garde-robe du créateur). Local seulement.
AddEventHandler('pop_showcase:client:launch', function(id) launch(id) end)

RegisterNUICallback('close', function(_, cb)
    close()
    cb('ok')
end)

RegisterNUICallback('pedcam', function(data, cb)
    setPedCam(type(data) == 'table' and data.on == true)
    cb('ok')
end)

-- Table de langue d'un script POP, pour piloter sa NUI en démo (FR / AR en direct).
RegisterNUICallback('locale', function(data, cb)
    local resource = type(data) == 'table' and data.resource or nil
    local lang = type(data) == 'table' and data.lang or nil
    if not allowedResources[resource] or type(lang) ~= 'string' or not lang:match('^%a%a$') then
        return cb({ ok = false })
    end
    cb({ ok = true, locale = localeTable(resource, lang) })
end)

AddEventHandler('onResourceStop', function(name)
    if name == GetCurrentResourceName() then
        LocalPlayer.state:set('popMapOverride', false, false)
        if mapOn and GetResourceState('pop_hud') == 'started' then TriggerEvent('pop_hud:client:resetMinimap') end
        if spawned and DoesEntityExist(spawned) then DeleteEntity(spawned) end
    end
    if name == GetCurrentResourceName() and isOpen then
        setPedCam(false)
        SetNuiFocus(false, false)
        LocalPlayer.state:set('showcaseOpen', false, false)
        if Config.HideRadar then DisplayRadar(true) end
    end
end)
