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
local map = { on = false, zoom = 900, x = 0.0, y = 0.0, locked = false, box = nil }
local MAP_PARTS = { 'minimap', 'minimap_mask', 'minimap_blur' }

-- Réglage du radar : GTA place le radar par rapport à la marge de sécurité de l'écran (réglage du joueur)
-- et à la largeur de l'écran. Modèle linéaire : écran = marge + o + valeur * s.
-- Les 4 nombres (ox, oy, sx, sy) se règlent en jeu avec /pop_carte_reglage (admin), enregistrés sur le serveur.
local fix = { ox = Config.MapFix.ox, oy = Config.MapFix.oy, sx = Config.MapFix.sx, sy = Config.MapFix.sy }

local function corrected(box)
    local margin = (1.0 - GetSafeZoneSize()) * 0.5
    local aspect = (16 / 9) / math.max(1.0, GetAspectRatio(false))
    local sx, sy = fix.sx * aspect, fix.sy
    return (box.x - margin - fix.ox) / sx, (box.y - margin - fix.oy) / sy, box.w / sx, box.h / sy
end

-- La carte POP utilise le radar en mode « grande carte » : il montre une large zone de la ville
-- et GTA y applique la position demandée. On repasse par le mode normal pour forcer le recalcul.
local function refreshRadar()
    SetRadarBigmapEnabled(false, false)
    Wait(0)
    SetRadarBigmapEnabled(true, false)
end

local function placeRadar(box)
    local x, y, w, h = corrected(box)
    for _, part in ipairs(MAP_PARTS) do
        SetMinimapComponentPosition(part, 'L', 'T', x, y, w, h)
    end
    SetMinimapClipType(0) -- carré, pas le masque rond du HUD
    refreshRadar()
end

local function mapShow(box, zoom)
    -- Le HUD ne touche plus au radar tant que la carte POP est affichée.
    if not map.on then
        map.on = true
        map.locked = false
        LocalPlayer.state:set('popMapOverride', true, false)
        SetBlipAlpha(GetNorthRadarBlip(), 0)
    end
    map.zoom = zoom
    map.box = box
    DisplayRadar(true)
    placeRadar(box)
end

local function mapOff()
    if not map.on then return end
    map.on = false
    map.locked = false
    UnlockMinimapPosition()
    SetRadarBigmapEnabled(false, false)
    DisplayRadar(false)
    SetBlipAlpha(GetNorthRadarBlip(), 255)
    LocalPlayer.state:set('popMapOverride', false, false)
    TriggerEvent('pop_hud:client:resetMinimap')
end

-- Réglage partagé par le serveur (fichier mapfix.json), reçu au démarrage et après chaque réglage.
RegisterNetEvent('pop_pause:client:mapFix', function(v)
    if type(v) ~= 'table' then return end
    for _, k in ipairs({ 'ox', 'oy', 'sx', 'sy' }) do
        if type(v[k]) == 'number' then fix[k] = v[k] end
    end
    if map.on and map.box then placeRadar(map.box) end
end)
CreateThread(function()
    local v = Callback.Await('pop_pause:mapFix')
    if v then TriggerEvent('pop_pause:client:mapFix', v) end
end)

-- /pop_carte_reglage : ouvre la carte et règle le radar au clavier pour qu'il remplisse le cadre.
-- Flèches : déplacer. Page préc. / suiv. : largeur. Origine / Fin : hauteur. Maj : pas fin. Entrée : enregistrer. Retour arrière : annuler.
local calibrating = false
RegisterCommand('pop_carte_reglage', function()
    if calibrating then return end
    calibrating = true
    local saved = { ox = fix.ox, oy = fix.oy, sx = fix.sx, sy = fix.sy }
    SetNuiFocusKeepInput(true) -- le jeu reçoit les touches pendant que la carte est ouverte
    CreateThread(function()
        while calibrating do
            Wait(0)
            if not map.on then calibrating = false break end
            local step = IsControlPressed(0, 21) and 0.0005 or 0.003 -- Maj
            local moved = false
            local function key(c) return IsDisabledControlJustPressed(0, c) or IsControlJustPressed(0, c) end
            if key(174) then fix.ox = fix.ox - step moved = true end          -- gauche
            if key(175) then fix.ox = fix.ox + step moved = true end          -- droite
            if key(172) then fix.oy = fix.oy - step moved = true end          -- haut
            if key(173) then fix.oy = fix.oy + step moved = true end          -- bas
            if key(10) then fix.sx = fix.sx + step moved = true end           -- page préc.
            if key(11) then fix.sx = fix.sx - step moved = true end           -- page suiv.
            if key(212) then fix.sy = fix.sy + step moved = true end          -- origine
            if key(213) then fix.sy = fix.sy - step moved = true end          -- fin
            if moved and map.box then placeRadar(map.box) end
            SetTextFont(4) SetTextScale(0.0, 0.42) SetTextColour(255, 255, 255, 255) SetTextOutline()
            BeginTextCommandDisplayText('STRING')
            AddTextComponentSubstringPlayerName(('ox %.4f  oy %.4f  sx %.4f  sy %.4f   ~y~Entrée~s~ enregistrer   ~y~Retour~s~ annuler'):format(fix.ox, fix.oy, fix.sx, fix.sy))
            EndTextCommandDisplayText(0.02, 0.94)
            if key(191) or key(201) then -- Entrée
                TriggerServerEvent('pop_pause:server:saveMapFix', fix)
                print(('[pop_pause] Config.MapFix = { ox = %.4f, oy = %.4f, sx = %.4f, sy = %.4f }'):format(fix.ox, fix.oy, fix.sx, fix.sy))
                calibrating = false
            elseif key(194) or key(177) then -- Retour arrière
                fix.ox, fix.oy, fix.sx, fix.sy = saved.ox, saved.oy, saved.sx, saved.sy
                if map.box then placeRadar(map.box) end
                calibrating = false
            end
        end
        SetNuiFocusKeepInput(false)
    end)
end, false)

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
            if not IsBigmapActive() then SetRadarBigmapEnabled(true, false) end
            SetRadarZoom(map.zoom)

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
