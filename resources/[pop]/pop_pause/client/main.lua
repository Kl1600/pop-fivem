-- POP Pause : remplace le menu pause de GTA (Échap / P) par une interface POP.
-- La carte est celle du jeu : le radar est déplacé dans le cadre de la NUI (tuile de l'accueil, ou vue Carte en grand).
-- Le menu pause de GTA ne s'affiche jamais ; seuls ses réglages graphiques / touches s'ouvrent à la demande, puis on revient ici.

local open = false
local native = false      -- un écran natif (réglages GTA) est ouvert à notre demande
local sessionStart = GetGameTimer()
local KVP = 'pop_pause_settings'
local headshot = nil

local settings = {}
for k, v in pairs(Config.Defaults) do settings[k] = v end
do
    local raw = GetResourceKvpString(KVP)
    local ok, saved = pcall(json.decode, raw or '')
    if ok and type(saved) == 'table' then
        for k in pairs(Config.Defaults) do
            if type(saved[k]) == type(Config.Defaults[k]) then settings[k] = saved[k] end
        end
    end
end

local function applySettings()
    TriggerEvent('hud:toggleui', settings.hud)
    LocalPlayer.state:set('popMapHidden', not settings.minimap, false)
    SendNUIMessage({ action = 'cinema', data = settings.cinema })
end

------------------------------------------------------------------------
-- Carte : le radar du jeu dans un cadre de la NUI
------------------------------------------------------------------------
local map = { on = false, zoom = 900, x = 0.0, y = 0.0, locked = false }
local MAP_PARTS = { 'minimap', 'minimap_mask', 'minimap_blur' }
local minimapSf = RequestScaleformMovie('minimap')

-- Valeurs à demander à GTA pour que le radar couvre exactement `box` (fractions de l'écran).
local function corrected(box)
    local f = Config.MapFix
    local kx = f.kx * (16 / 9) / math.max(1.0, GetAspectRatio(false))
    local w, h = box.w / kx, box.h / f.ky
    return box.x - f.ox, box.y + box.h - f.oy - h, w, h
end

-- GTA n'applique une nouvelle position du radar qu'après un passage par la grande carte.
-- Sans ce passage, le radar restait en bas à gauche et le cadre de la carte restait vide.
local function refreshRadar()
    SetRadarBigmapEnabled(true, false)
    Wait(0)
    SetRadarBigmapEnabled(false, false)
end

local function mapShow(box, zoom)
    -- Le HUD ne touche plus au radar tant que la carte POP est affichée.
    if not map.on then
        map.on = true
        map.locked = false
        LocalPlayer.state:set('popMapOverride', true, false)
    end
    map.zoom = zoom
    local x, y, w, h = corrected(box)
    for _, part in ipairs(MAP_PARTS) do
        SetMinimapComponentPosition(part, 'L', 'T', x, y, w, h)
    end
    SetMinimapClipType(0) -- carré, pas le masque rond du HUD
    DisplayRadar(true)
    refreshRadar()
end

local function mapOff()
    if not map.on then return end
    map.on = false
    map.locked = false
    UnlockMinimapPosition()
    DisplayRadar(false)
    LocalPlayer.state:set('popMapOverride', false, false)
    TriggerEvent('pop_hud:client:resetMinimap')
end

local function clampPos()
    local b = Config.MapBounds
    map.x = math.max(b.minX, math.min(b.maxX, map.x))
    map.y = math.max(b.minY, math.min(b.maxY, map.y))
end

------------------------------------------------------------------------
-- Ouverture / fermeture
------------------------------------------------------------------------
local function freeHeadshot()
    if headshot then UnregisterPedheadshot(headshot) headshot = nil end
end

local function close()
    if not open then return end
    open = false
    mapOff()
    freeHeadshot()
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
    if settings.blur then TriggerScreenblurFadeOut(250) end
    LocalPlayer.state:set('pauseOpen', false, false)
end

local function show()
    if open or IsNuiFocused() or IsPlayerSwitchInProgress() then return end
    open = true
    LocalPlayer.state:set('pauseOpen', true, false)
    if settings.blur then TriggerScreenblurFadeIn(250) end
    local job = Bridge.GetJob()
    local help = {}
    for i, h in ipairs(Config.Help) do help[i] = { label = h.label, key = h.key } end
    SendNUIMessage({ action = 'open', data = {
        server = Config.ServerName, id = GetPlayerServerId(PlayerId()),
        time = ('%02d:%02d'):format(GetClockHours(), GetClockMinutes()), day = GetClockDayOfWeek(),
        job = job.label ~= '' and job.label or job.name, grade = job.gradeLabel,
        store = Config.StoreUrl ~= '', discord = Config.DiscordUrl ~= '', help = help, settings = settings,
        tile = Config.MapTile,
        locale = GetLocaleTable(), rtl = Locales[Config.Locale] and Locales[Config.Locale]._rtl == true,
    } })
    SetNuiFocus(true, true)
    mapShow(Config.MapTile, Config.MapTile.zoom)
    CreateThread(function()
        local p = Callback.Await('pop_pause:profile')
        if open and p then
            p.session = math.floor((GetGameTimer() - sessionStart) / 60000)
            SendNUIMessage({ action = 'profile', data = p })
        end
    end)
    -- Photo du personnage (texture du jeu, lue par la NUI via nui-img).
    CreateThread(function()
        freeHeadshot()
        local h = RegisterPedheadshot(PlayerPedId())
        local limit = GetGameTimer() + 3000
        while not IsPedheadshotReady(h) and GetGameTimer() < limit do Wait(50) end
        if open and IsPedheadshotReady(h) and IsPedheadshotValid(h) then
            headshot = h
            SendNUIMessage({ action = 'photo', data = GetPedheadshotTxdString(h) })
        else
            UnregisterPedheadshot(h)
        end
    end)
end

-- Réglages de GTA : écran du jeu, puis retour au menu POP à sa fermeture.
local function openNative(menu)
    close()
    native = true
    ActivateFrontendMenu(joaat(menu), false, -1)
    CreateThread(function()
        Wait(150)
        while not IsPauseMenuActive() do Wait(50) end
        while IsPauseMenuActive() do Wait(100) end
        native = false
        Wait(50)
        show()
    end)
end

-- Échap et P : le menu de GTA ne s'ouvre plus, le nôtre le remplace.
CreateThread(function()
    while true do
        Wait(0)
        if not native then
            DisableControlAction(0, 199, true) -- P
            DisableControlAction(0, 200, true) -- Échap
            if IsPauseMenuActive() then SetFrontendActive(false) end
            if not open and (IsDisabledControlJustReleased(0, 200) or IsDisabledControlJustReleased(0, 199)) then show() end
        end
        if map.on then
            DisplayRadar(true)
            SetRadarZoom(map.zoom)
            -- Barres de vie / armure du radar cachées : seule la carte s'affiche dans le cadre.
            BeginScaleformMovieMethod(minimapSf, 'SETUP_HEALTH_ARMOUR')
            ScaleformMovieMethodAddParamInt(3)
            EndScaleformMovieMethod()
            if map.locked then LockMinimapPosition(map.x, map.y) end
        end
    end
end)

------------------------------------------------------------------------
-- NUI
------------------------------------------------------------------------
RegisterNUICallback('close', function(_, cb) close() cb('ok') end)
RegisterNUICallback('gtaSettings', function(_, cb) cb('ok') openNative('FE_MENU_VERSION_LANDING_MENU') end)

-- Vue affichée : la tuile carte n'existe que sur l'accueil.
RegisterNUICallback('view', function(data, cb)
    if data and data.name == 'home' then mapShow(Config.MapTile, Config.MapTile.zoom) else mapOff() end
    cb('ok')
end)

RegisterNUICallback('mapOpen', function(_, cb)
    mapShow(Config.Map, Config.Map.zoom)
    local places = {}
    for i, p in ipairs(Config.Places) do places[i] = { id = i, label = p.label } end
    cb({ places = places, waypoint = IsWaypointActive(), box = Config.Map })
end)
RegisterNUICallback('mapClose', function(_, cb)
    if open then mapShow(Config.MapTile, Config.MapTile.zoom) map.locked = false UnlockMinimapPosition() end
    cb('ok')
end)
RegisterNUICallback('mapZoom', function(data, cb)
    local d = tonumber(data and data.dir) or 0
    map.zoom = math.max(Config.Map.minZoom, math.min(Config.Map.maxZoom, map.zoom + (d > 0 and 100 or -100)))
    cb('ok')
end)
-- Déplacement en pixels d'écran ; l'échelle suit le zoom (approximation pour se repérer), bornée à la carte.
RegisterNUICallback('mapPan', function(data, cb)
    local dx, dy = tonumber(data and data.dx) or 0, tonumber(data and data.dy) or 0
    if not map.locked then
        local c = GetEntityCoords(PlayerPedId())
        map.x, map.y, map.locked = c.x, c.y, true
    end
    local k = 0.35 + map.zoom / 900
    map.x = map.x - dx * k
    map.y = map.y + dy * k
    clampPos()
    cb('ok')
end)
RegisterNUICallback('mapCenter', function(_, cb) map.locked = false UnlockMinimapPosition() cb('ok') end)
RegisterNUICallback('mapGps', function(data, cb)
    local p = Config.Places[math.floor(tonumber(data and data.id) or 0)]
    if p then
        SetNewWaypoint(p.coords.x, p.coords.y)
        map.locked, map.x, map.y = true, p.coords.x + 0.0, p.coords.y + 0.0
        clampPos()
    end
    cb({ waypoint = IsWaypointActive() })
end)
RegisterNUICallback('mapClearGps', function(_, cb) SetWaypointOff() cb({ waypoint = false }) end)

RegisterNUICallback('setting', function(data, cb)
    local key, value = data and data.key, data and data.value
    if Config.Defaults[key] ~= nil and type(value) == type(Config.Defaults[key]) then
        settings[key] = value
        SetResourceKvp(KVP, json.encode(settings))
        applySettings()
    end
    cb(settings)
end)

RegisterNUICallback('report', function(data, cb)
    CreateThread(function()
        local ok, reason = Callback.Await('pop_pause:report', data and data.text)
        cb({ ok = ok == true, msg = L(ok and 'report_sent' or (reason or 'error')) })
    end)
end)

RegisterNUICallback('quit', function(_, cb) cb('ok') TriggerServerEvent('pop_pause:quit') end)

RegisterNUICallback('link', function(data, cb)
    local url = data and data.kind == 'store' and Config.StoreUrl or data and data.kind == 'discord' and Config.DiscordUrl or ''
    cb({ url = url:match('^https://') and url or '' })
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if open then SetNuiFocus(false, false) TriggerScreenblurFadeOut(0) end
    if map.on then mapOff() end
    freeHeadshot()
end)

CreateThread(function()
    while not Bridge.IsLoaded() do Wait(500) end
    applySettings()
end)
