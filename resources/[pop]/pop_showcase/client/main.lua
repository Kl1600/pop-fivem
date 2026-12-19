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

local function close()
    if not isOpen then return end
    isOpen = false
    setPedCam(false)
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
    if Config.HideRadar then DisplayRadar(true) end
end

local function open()
    isOpen = true
    SetNuiFocus(true, true)
    if Config.HideRadar then DisplayRadar(false) end
    local female = GetEntityModel(PlayerPedId()) == `mp_f_freemode_01`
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
    if name == GetCurrentResourceName() and isOpen then
        setPedCam(false)
        SetNuiFocus(false, false)
        if Config.HideRadar then DisplayRadar(true) end
    end
end)
