-- POP Pause : remplace le menu pause de GTA (Échap / P) par une interface POP.
-- La carte est celle du jeu (radar agrandi au centre de notre cadre) : le menu pause de GTA ne s'affiche jamais.
-- Seuls les réglages graphiques / touches de GTA s'ouvrent dans l'écran du jeu, puis on revient ici.

local open = false
local native = false      -- un écran natif (carte, réglages GTA) est ouvert à notre demande
local sessionStart = GetGameTimer()
local KVP = 'pop_pause_settings'
local mapOff -- défini avec la carte, plus bas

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

local function gameClock()
    return ('%02d:%02d'):format(GetClockHours(), GetClockMinutes()), GetClockDayOfWeek()
end

local function close()
    if not open then return end
    open = false
    mapOff()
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
    local time, day = gameClock()
    local job = Bridge.GetJob()
    SendNUIMessage({ action = 'open', data = {
        server = Config.ServerName, id = GetPlayerServerId(PlayerId()), time = time, day = day,
        job = job.label ~= '' and job.label or job.name, grade = job.gradeLabel,
        store = Config.StoreUrl ~= '', discord = Config.DiscordUrl ~= '',
        recording = IsRecording(), settings = settings,
        locale = GetLocaleTable(), rtl = Locales[Config.Locale] and Locales[Config.Locale]._rtl == true,
    } })
    SetNuiFocus(true, true)
    CreateThread(function()
        local p = Callback.Await('pop_pause:profile')
        if open and p then
            p.session = math.floor((GetGameTimer() - sessionStart) / 60000)
            SendNUIMessage({ action = 'profile', data = p })
        end
    end)
end

-- Écran natif : on ferme le nôtre, on laisse GTA l'afficher, puis on revient au menu POP à sa fermeture.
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


-- ===== Carte POP : le radar du jeu agrandi dans le cadre de la NUI =====
local map = { on = false, zoom = Config.Map.zoom, x = 0.0, y = 0.0, locked = false }
local MAP_PARTS = { 'minimap', 'minimap_mask', 'minimap_blur' }

local function mapLayout()
    local m = Config.Map
    for _, part in ipairs(MAP_PARTS) do
        SetMinimapComponentPosition(part, 'L', 'T', m.x, m.y, m.w, m.h)
    end
    SetMinimapClipType(0)
    DisplayRadar(true)
end

local function mapOn()
    if map.on then return end
    map.on = true
    map.zoom = Config.Map.zoom
    map.locked = false
    LocalPlayer.state:set('popMapOverride', true, false)
    if settings.blur then TriggerScreenblurFadeOut(150) end
    mapLayout()
end

mapOff = function()
    if not map.on then return end
    map.on = false
    UnlockMinimapPosition()
    DisplayRadar(false)
    LocalPlayer.state:set('popMapOverride', false, false)
    TriggerEvent('pop_hud:client:resetMinimap')
    if open and settings.blur then TriggerScreenblurFadeIn(150) end
end

RegisterNUICallback('mapOpen', function(_, cb)
    mapOn()
    local places = {}
    for i, p in ipairs(Config.Places) do places[i] = { id = i, label = p.label } end
    cb({ places = places, waypoint = IsWaypointActive(), box = Config.Map })
end)
RegisterNUICallback('mapClose', function(_, cb) mapOff() cb('ok') end)
RegisterNUICallback('mapZoom', function(data, cb)
    local d = tonumber(data and data.dir) or 0
    map.zoom = math.max(Config.Map.minZoom, math.min(Config.Map.maxZoom, map.zoom + (d > 0 and 100 or -100)))
    cb('ok')
end)
-- Déplacement : en pixels d'écran ; l'échelle suit le zoom (approximation, l'outil sert à se repérer).
RegisterNUICallback('mapPan', function(data, cb)
    local dx, dy = tonumber(data and data.dx) or 0, tonumber(data and data.dy) or 0
    if not map.locked then
        local c = GetEntityCoords(PlayerPedId())
        map.x, map.y, map.locked = c.x, c.y, true
    end
    local k = 0.35 + map.zoom / 900
    map.x = map.x - dx * k
    map.y = map.y + dy * k
    cb('ok')
end)
RegisterNUICallback('mapCenter', function(_, cb) map.locked = false UnlockMinimapPosition() cb('ok') end)
RegisterNUICallback('mapGps', function(data, cb)
    local p = Config.Places[math.floor(tonumber(data and data.id) or 0)]
    if p then
        SetNewWaypoint(p.coords.x, p.coords.y)
        map.locked, map.x, map.y = true, p.coords.x + 0.0, p.coords.y + 0.0
    end
    cb({ waypoint = IsWaypointActive() })
end)
RegisterNUICallback('mapClearGps', function(_, cb) SetWaypointOff() cb({ waypoint = false }) end)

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
            SetRadarZoom(map.zoom)
            if map.locked then LockMinimapPosition(map.x, map.y) end
        end
    end
end)

RegisterNUICallback('close', function(_, cb) close() cb('ok') end)
RegisterNUICallback('gtaSettings', function(_, cb) cb('ok') openNative('FE_MENU_VERSION_LANDING_MENU') end)

RegisterNUICallback('setting', function(data, cb)
    local key, value = data and data.key, data and data.value
    if Config.Defaults[key] ~= nil and type(value) == type(Config.Defaults[key]) then
        settings[key] = value
        SetResourceKvp(KVP, json.encode(settings))
        applySettings()
    end
    cb(settings)
end)

RegisterNUICallback('clip', function(data, cb)
    local a = data and data.action
    if a == 'start' and not IsRecording() then StartRecording(1)
    elseif a == 'save' and IsRecording() then StopRecordingAndSaveClip()
    elseif a == 'cancel' and IsRecording() then StopRecordingAndDiscardClip()
    elseif a == 'editor' then
        close()
        if IsRecording() then StopRecordingAndSaveClip() end
        ActivateRockstarEditor(0)
    end
    cb({ recording = IsRecording() })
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
end)

CreateThread(function()
    while not Bridge.IsLoaded() do Wait(500) end
    applySettings()
end)
