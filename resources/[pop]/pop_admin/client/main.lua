-- État partagé entre les fichiers client de la ressource.
Admin = {
    open      = false,
    view      = Config.DefaultView or 'quick',
    minimized = false,
    isAdmin   = false,
    spec      = { active = false, target = nil, spectating = nil },
    noclip    = false,
    godmode   = false,
    invisible = false,
    shownames = false,
    perms     = {},
    style     = GetResourceKvpString('pop_admin_style') or Config.MenuStyle or 'list',
    rolesOpen = false,
    panelOpen = false,                    -- panneau Grand (#panel) affiché : souris dans la NUI
    duty      = Config.DutyDefault ~= false, -- « en service » (état serveur, reçu par pop_admin:duty:state)
}

-- Mise à jour de l'état « en service » depuis les autres fichiers client.
function AdminSetDuty(state)
    Admin.duty = state == true
end

local function send(action, data)
    data = data or {}
    data.action = action
    SendNUIMessage(data)
end
AdminSend = send

local navThreadRunning = false
local inputFocused = false
local ignoreNavUntil = 0

-- Touches bloquées tant que le menu est affiché (flèches, entrée, retour, téléphone,
-- pause, roue d'armes, radio). Les déplacements restent libres.
local NAV_BLOCK = {
    172, 173, 174, 175, 176, 177, 191, 194, 201, 202,
    27, 199, 200,
    14, 15, 16, 17, 37, 99, 100,
    81, 82, 83, 84, 85, 241, 242, 261, 262,
}
local HOLD_CONTROL = { up = 172, down = 173, left = 174, right = 175 }
local SOUNDS = { up = 'NAV_UP_DOWN', down = 'NAV_UP_DOWN', left = 'NAV_LEFT_RIGHT', right = 'NAV_LEFT_RIGHT', enter = 'SELECT', back = 'BACK' }

local function readNavKey()
    if IsDisabledControlJustPressed(0, 172) then return 'up' end
    if IsDisabledControlJustPressed(0, 173) then return 'down' end
    if IsDisabledControlJustPressed(0, 174) then return 'left' end
    if IsDisabledControlJustPressed(0, 175) then return 'right' end
    if IsDisabledControlJustPressed(0, 191) or IsDisabledControlJustPressed(0, 201) then return 'enter' end
    if IsDisabledControlJustPressed(0, 177) or IsDisabledControlJustPressed(0, 202) then return 'back' end
    return nil
end

-- Menu clavier façon GTA : pas de curseur, le joueur peut bouger.
-- La NUI ne prend le focus clavier que pendant une saisie de texte.
function AdminRefreshFocus()
    local visible = Admin.open and not Admin.spec.active
    -- Grand affichage, gestion des rôles ou panneau : souris et clavier dans la NUI, pas de navigation Lua.
    if visible and (Admin.style == 'big' or Admin.rolesOpen or Admin.panelOpen) then
        SetNuiFocus(true, true)
        SetNuiFocusKeepInput(false)
        return
    end
    if visible and inputFocused then
        SetNuiFocus(true, false)
        SetNuiFocusKeepInput(false)
    else
        SetNuiFocus(false, false)
        SetNuiFocusKeepInput(false)
    end
    if visible and not navThreadRunning then
        navThreadRunning = true
        CreateThread(function()
            local held, nextRepeat = nil, 0
            while Admin.open and not Admin.spec.active and Admin.style ~= 'big' and not Admin.rolesOpen and not Admin.panelOpen do
                if inputFocused then
                    DisableAllControlActions(0)
                else
                    for i = 1, #NAV_BLOCK do
                        DisableControlAction(0, NAV_BLOCK[i], true)
                    end
                    local now = GetGameTimer()
                    local key = readNavKey()
                    if key then
                        held = HOLD_CONTROL[key] and key or nil
                        nextRepeat = now + 380
                    elseif held then
                        if IsDisabledControlPressed(0, HOLD_CONTROL[held]) then
                            if now >= nextRepeat then
                                key = held
                                nextRepeat = now + 75
                            end
                        else
                            held = nil
                        end
                    end
                    if key and now >= ignoreNavUntil then
                        send('nav', { key = key })
                        PlaySoundFrontend(-1, SOUNDS[key], 'HUD_FRONTEND_DEFAULT_SOUNDSET', true)
                    end
                end
                Wait(0)
            end
            navThreadRunning = false
        end)
    end
end

-- duration (ms, facultatif) : notifications longues (réponse du staff à un report).
function AdminNotify(msg, kind, duration)
    local payload = { title = L('notify_title'), message = tostring(msg or ''), duration = type(duration) == 'number' and duration or 3500 }
    if kind == 'success' then
        payload.icon = 'fas fa-check'; payload.badge = 'OK'; payload.badgeColor = '#4ad07a'
    elseif kind == 'error' then
        payload.icon = 'fas fa-triangle-exclamation'; payload.badge = L('badge_error'); payload.badgeColor = '#ef5b6a'
    else
        payload.icon = 'fas fa-circle-info'
    end
    if GetResourceState('pop_notify') == 'started' then
        pcall(function() exports['pop_notify']:ShowNotify(payload) end)
    else
        -- Notification du framework (ou GTA en standalone) via le Bridge.
        Bridge.Notify(tostring(msg or ''), kind)
    end
end

-- sound (facultatif) : alerte sonore ponctuelle (Staff.Alert côté serveur).
RegisterNetEvent('pop_admin:notify', function(msg, kind, sound)
    AdminNotify(msg, kind)
    if sound then PlaySoundFrontend(-1, 'Text_Arrive_Tone', 'Phone_SoundSet_Default', true) end
end)

-- =====================================================================
--  ACCÈS
-- =====================================================================
local openMenu
local localeSent = false

-- Utilisé par pop_chat pour cacher le chat quand le menu admin est ouvert.
exports('IsMenuOpen', function()
    return Admin.open == true and not Admin.minimized
end)

RegisterNetEvent('pop_admin:setAccess', function(allowed, openAfter, perms)
    Admin.isAdmin = allowed == true
    Admin.perms = type(perms) == 'table' and perms or {}
    send('perms', { perms = Admin.perms })
    if openAfter then
        if Admin.isAdmin then openMenu() else AdminNotify(L('access_denied'), 'error') end
    end
end)

CreateThread(function()
    while not Bridge.IsLoaded() do Wait(500) end
    Wait(1500)
    TriggerServerEvent('pop_admin:requestAccess')
    TriggerServerEvent('pop_admin:requestTimeWeather')
end)

-- =====================================================================
--  OUVERTURE / FERMETURE
-- =====================================================================
openMenu = function()
    if not Admin.isAdmin then
        -- Le groupe a pu changer depuis la connexion : on redemande au serveur.
        TriggerServerEvent('pop_admin:requestAccess', true)
        return
    end
    Admin.open = true
    Admin.minimized = false
    if not localeSent then
        -- Secours si la page a chargé avant le callback 'pop:ready' : la langue part avec la première ouverture.
        localeSent = true
        send('pop:locale', { locale = GetLocaleTable() })
    end
    send('config', {
        keys = { open = Config.OpenKey, spec = Config.SpecKey, noclip = Config.NoclipKey },
        weathers = Config.Weathers,
        pedModels = Config.PedModels,
        quickVehicles = Config.QuickVehicles,
        dashRefresh = Config.DashboardRefresh or 10,
        banDurations = Config.BanDurations or { 0, 60, 1440, 10080, 43200 },
        reportMaxLength = Config.Reports and Config.Reports.MaxLength or 250,
    })
    send('perms', { perms = Admin.perms })
    send('open', { view = Admin.view, style = Admin.style })
    send('selfState', {
        noclip = Admin.noclip, godmode = Admin.godmode,
        invisible = Admin.invisible, spec = Admin.spec.active,
        shownames = Admin.shownames,
    })
    AdminRefreshFocus()
    TriggerServerEvent('pop_admin:requestPlayers')
    TriggerServerEvent('pop_admin:requestJobs')
    TriggerServerEvent('pop_admin:requestTimeWeather')
end

function AdminClose()
    Admin.open = false
    Admin.rolesOpen = false
    Admin.panelOpen = false
    Admin.minimized = false
    inputFocused = false
    send('close')
    AdminRefreshFocus()
end

local function toggleMenu()
    if Admin.spec.active then
        AdminStopSpec()
        return
    end
    if Admin.open and not Admin.minimized then
        AdminClose()
    else
        openMenu()
    end
end

RegisterCommand('pop_admin_open', toggleMenu, false)
RegisterKeyMapping('pop_admin_open', L('key_open'), 'keyboard', Config.OpenKey or 'F6')

RegisterCommand('pop_admin_noclip', function()
    if not Admin.isAdmin or not Admin.perms.noclip then return end
    AdminToggleNoclip()
    if Admin.open and not Admin.minimized then
        send('selfState', {
            noclip = Admin.noclip, godmode = Admin.godmode,
            invisible = Admin.invisible, spec = Admin.spec.active,
            shownames = Admin.shownames,
        })
    end
end, false)
RegisterKeyMapping('pop_admin_noclip', L('key_noclip'), 'keyboard', Config.NoclipKey or 'F7')

-- =====================================================================
--  CALLBACKS NUI GÉNÉRAUX
-- =====================================================================
-- Langue de la NUI : html/i18n.js la demande au chargement par le callback 'pop:ready',
-- fourni par bridge/client.lua (même table GetLocaleTable()).

-- Sécurité Échap : si la NUI a caché le menu, le Lua arrête de bloquer les touches.
RegisterNUICallback('menuHidden', function(_, cb)
    if Admin.open and not Admin.spec.active then
        Admin.open = false
        Admin.panelOpen = false
        inputFocused = false
        AdminRefreshFocus()
    end
    cb({})
end)

-- Panneaux Grand (#panel : tableau de bord, reports, sanctions, téléportations), toujours à la souris.
RegisterNUICallback('panelOpen', function(data, cb)
    Admin.panelOpen = type(data) == 'table' and data.open == true
    AdminRefreshFocus()
    cb({})
end)

RegisterNUICallback('close', function(_, cb)
    AdminClose(); cb({})
end)

-- Affichage du menu : 'list' (liste GTA au clavier) ou 'big' (grand panneau à la souris), gardé sur ce PC.
RegisterNUICallback('setStyle', function(data, cb)
    if data and (data.style == 'list' or data.style == 'big') then
        Admin.style = data.style
        SetResourceKvp('pop_admin_style', data.style)
        AdminRefreshFocus()
    end
    cb({ style = Admin.style })
end)

-- Gestion des rôles (toujours à la souris).
RegisterNUICallback('rolesOpen', function(data, cb)
    Admin.rolesOpen = data and data.open == true
    AdminRefreshFocus()
    if Admin.rolesOpen then TriggerServerEvent('pop_admin:roles:request') end
    cb({})
end)
RegisterNUICallback('rolesData', function(_, cb) TriggerServerEvent('pop_admin:roles:request') cb({}) end)
RegisterNUICallback('rolesSave', function(data, cb) TriggerServerEvent('pop_admin:roles:save', data) cb({}) end)
RegisterNUICallback('rolesDelete', function(data, cb) TriggerServerEvent('pop_admin:roles:delete', data and data.id) cb({}) end)
RegisterNUICallback('rolesMembers', function(data, cb) TriggerServerEvent('pop_admin:roles:members', data and data.id) cb({}) end)
RegisterNUICallback('rolesAssign', function(data, cb)
    TriggerServerEvent('pop_admin:roles:assign', data and data.target, data and data.role, data and data.ident)
    cb({})
end)
RegisterNetEvent('pop_admin:roles:data', function(d) send('roles', { data = d }) end)
RegisterNetEvent('pop_admin:roles:members', function(rid, list) send('roleMembers', { id = rid, list = list }) end)

RegisterNUICallback('inputFocus', function(data, cb)
    inputFocused = data.focus == true
    if not inputFocused then ignoreNavUntil = GetGameTimer() + 250 end
    AdminRefreshFocus()
    cb({})
end)

RegisterNUICallback('requestPlayers', function(_, cb)
    TriggerServerEvent('pop_admin:requestPlayers'); cb({})
end)

RegisterNUICallback('requestVehicles', function(_, cb)
    TriggerServerEvent('pop_admin:requestVehicles'); cb({})
end)

RegisterNUICallback('requestJobs', function(_, cb)
    TriggerServerEvent('pop_admin:requestJobs'); cb({})
end)

-- =====================================================================
--  LOGS DE DÉCONNEXION
-- =====================================================================
RegisterNUICallback('requestLogs', function(_, cb)
    TriggerServerEvent('pop_admin:logs:request'); cb({})
end)

RegisterNUICallback('clearLogs', function(_, cb)
    TriggerServerEvent('pop_admin:logs:clear'); cb({})
end)

RegisterNUICallback('logGoto', function(data, cb)
    if data and data.x then
        SetEntityCoords(PlayerPedId(), data.x + 0.0, data.y + 0.0, data.z + 0.0, false, false, false, true)
        AdminNotify(L('tp_disconnect_point'), 'success')
    end
    cb({})
end)

RegisterNetEvent('pop_admin:logs:receive', function(list)
    AdminSend('logs', { list = list or {} })
end)

-- =====================================================================
--  SOINS / RÉANIMATION (déclenchés serveur sur la cible)
-- =====================================================================
-- Godmode : l'invincibilité GTA ne bloque pas la vie retirée par la faim / la soif (esx_basicneeds)
-- ni un changement de ped (skin). Tant qu'il est actif : invincible, vie au max, faim et soif pleines.
local godmodeRunning = false
function AdminStartGodmode()
    if godmodeRunning then return end
    godmodeRunning = true
    CreateThread(function()
        local tick = 0
        while Admin.godmode do
            local ped = PlayerPedId()
            SetEntityInvincible(ped, true)
            SetPlayerInvincible(PlayerId(), true)
            local maxHealth = GetEntityMaxHealth(ped)
            if GetEntityHealth(ped) < maxHealth then SetEntityHealth(ped, maxHealth) end
            tick = tick + 1
            if tick % 10 == 1 then -- toutes les ~5 s
                TriggerEvent('esx_status:set', 'hunger', 1000000)
                TriggerEvent('esx_status:set', 'thirst', 1000000)
            end
            Wait(500)
        end
        SetEntityInvincible(PlayerPedId(), false)
        SetPlayerInvincible(PlayerId(), false)
        godmodeRunning = false
    end)
end

RegisterNetEvent('pop_admin:heal', function()
    local ped = PlayerPedId()
    SetEntityHealth(ped, GetEntityMaxHealth(ped))
    SetPedArmour(ped, 100)
    ClearPedBloodDamage(ped)
end)

RegisterNetEvent('pop_admin:revive', function()
    local ped = PlayerPedId()
    -- Script de mort détecté (ESX, qb-core ou Qbox) : il remet aussi son propre état « mort » à zéro.
    if GetResourceState('esx_ambulancejob') == 'started' then
        TriggerEvent('esx_ambulancejob:revive')
    elseif GetResourceState('qb-ambulancejob') == 'started' then
        TriggerEvent('hospital:client:Revive')
    elseif GetResourceState('qbx_medical') == 'started' then
        TriggerEvent('qbx_medical:client:playerRevived')
    end
    local coords = GetEntityCoords(ped)
    NetworkResurrectLocalPlayer(coords.x, coords.y, coords.z, GetEntityHeading(ped), true, false)
    SetEntityHealth(ped, GetEntityMaxHealth(ped))
    ClearPedBloodDamage(ped)
end)

-- Téléport, gel et mort hors ESX (ESX garde ses events d'origine : voir server/fw.lua).
RegisterNetEvent('pop_admin:fw:teleport', function(c)
    if type(c) ~= 'table' or not tonumber(c.x) then return end
    local ped = PlayerPedId()
    local x, y, z = c.x + 0.0, c.y + 0.0, c.z + 0.0
    RequestCollisionAtCoord(x, y, z)
    SetEntityCoords(ped, x, y, z, false, false, false, false)
end)

RegisterNetEvent('pop_admin:fw:freeze', function(state)
    local ped = PlayerPedId()
    SetEntityCollision(ped, not state, not state)
    FreezeEntityPosition(ped, state == true)
    SetPlayerInvincible(PlayerId(), state == true)
end)

RegisterNetEvent('pop_admin:fw:kill', function()
    SetEntityHealth(PlayerPedId(), 0)
end)

-- =====================================================================
--  ACTIONS PERSONNELLES (menu rapide)
-- =====================================================================
RegisterNUICallback('quickAction', function(data, cb)
    local id = data.id
    if id == 'noclip' then
        AdminToggleNoclip()
    elseif id == 'godmode' then
        Admin.godmode = not Admin.godmode
        SetEntityInvincible(PlayerPedId(), Admin.godmode)
        SetPlayerInvincible(PlayerId(), Admin.godmode)
        if Admin.godmode then AdminStartGodmode() end
        AdminNotify(Admin.godmode and L('godmode_on') or L('godmode_off'), 'success')
    elseif id == 'invisible' then
        Admin.invisible = not Admin.invisible
        SetEntityVisible(PlayerPedId(), not Admin.invisible, false)
        AdminNotify(Admin.invisible and L('invisible_on') or L('invisible_off'), 'success')
    elseif id == 'heal' then
        TriggerEvent('pop_admin:heal')
        AdminNotify(L('healed_self'), 'success')
    elseif id == 'revive' then
        TriggerEvent('pop_admin:revive')
        AdminNotify(L('revived_self'), 'success')
    elseif id == 'fix' then
        local veh = GetVehiclePedIsIn(PlayerPedId(), false)
        if veh ~= 0 then
            SetVehicleFixed(veh); SetVehicleDeformationFixed(veh)
            SetVehicleEngineHealth(veh, 1000.0); SetVehiclePetrolTankHealth(veh, 1000.0)
            AdminNotify(L('veh_repaired'), 'success')
        else
            AdminNotify(L('not_in_vehicle'), 'error')
        end
    elseif id == 'tpm' then
        AdminTeleportToWaypoint()
    elseif id == 'cleararea' then
        local c = GetEntityCoords(PlayerPedId())
        ClearAreaOfVehicles(c.x, c.y, c.z, 50.0, false, false, false, false, false)
        AdminNotify(L('area_cleared'), 'success')
    elseif id == 'copycoords' then
        local ped = PlayerPedId()
        local c = GetEntityCoords(ped)
        local str = ('vector4(%.2f, %.2f, %.2f, %.2f)'):format(c.x, c.y, c.z, GetEntityHeading(ped))
        print('[pop_admin] ' .. str)
        send('copyText', { text = str, label = L('coords_copied') })
    elseif id == 'spec' then
        AdminToggleSpec()
    elseif id == 'shownames' then
        AdminToggleNames()
    elseif id == 'vehspeed' then
        AdminSetVehicleSpeed(tonumber(data.kmh) or 0)
    elseif id == 'spawnveh' then
        AdminSpawnVehicle(data.model)
    elseif id == 'dv' then
        local veh = GetVehiclePedIsIn(PlayerPedId(), false)
        if veh ~= 0 then DeleteEntity(veh); AdminNotify(L('veh_deleted'), 'success') end
    end
    send('selfState', {
        noclip = Admin.noclip, godmode = Admin.godmode,
        invisible = Admin.invisible, spec = Admin.spec.active,
        shownames = Admin.shownames,
    })
    cb({ noclip = Admin.noclip, godmode = Admin.godmode, invisible = Admin.invisible, shownames = Admin.shownames })
end)

-- =====================================================================
--  TELEPORTS / VEHICULES PERSO
-- =====================================================================
function AdminTeleportToWaypoint()
    local blip = GetFirstBlipInfoId(8)
    if not DoesBlipExist(blip) then
        AdminNotify(L('no_waypoint'), 'error'); return
    end
    local coords = GetBlipInfoIdCoord(blip)
    local ped = PlayerPedId()
    local found, z = false, 0.0
    for height = 950, 0, -25 do
        SetEntityCoordsNoOffset(ped, coords.x, coords.y, height + 0.0, false, false, false)
        Wait(60)
        found, z = GetGroundZFor_3dCoord(coords.x, coords.y, height + 0.0, false)
        if found then
            SetEntityCoordsNoOffset(ped, coords.x, coords.y, z + 1.0, false, false, false)
            break
        end
    end
    AdminNotify(L('tp_waypoint'), 'success')
end

function AdminSpawnVehicle(model)
    model = tostring(model or 'adder')
    local hash = GetHashKey(model)
    if not IsModelInCdimage(hash) or not IsModelAVehicle(hash) then
        AdminNotify(L('invalid_model', model), 'error'); return
    end
    RequestModel(hash)
    local t = GetGameTimer()
    while not HasModelLoaded(hash) do
        Wait(0)
        if GetGameTimer() - t > 5000 then AdminNotify(L('load_failed'), 'error'); return end
    end
    local ped = PlayerPedId()
    local coords = GetEntityCoords(ped)
    local veh = CreateVehicle(hash, coords.x, coords.y, coords.z, GetEntityHeading(ped), true, false)
    SetVehicleOnGroundProperly(veh)
    SetPedIntoVehicle(ped, veh, -1)
    SetVehicleNumberPlateText(veh, 'ADMIN')
    SetModelAsNoLongerNeeded(hash)
    AdminNotify(L('veh_spawned', model), 'success')
end

RegisterNUICallback('persona', function(data, cb)
    -- Personnages admin : aller à une position sauvegardée / incarner un modèle.
    if data.do_ == 'save' then
        local c = GetEntityCoords(PlayerPedId())
        cb({ x = c.x, y = c.y, z = c.z, h = GetEntityHeading(PlayerPedId()) })
        return
    elseif data.do_ == 'goto' and data.x then
        SetEntityCoords(PlayerPedId(), data.x + 0.0, data.y + 0.0, data.z + 0.0, false, false, false, true)
        if data.h then SetEntityHeading(PlayerPedId(), data.h + 0.0) end
        AdminNotify(L('tp_done', tostring(data.label or '')), 'success')
    elseif data.do_ == 'model' and data.model then
        local hash = GetHashKey(data.model)
        RequestModel(hash)
        local t = GetGameTimer()
        while not HasModelLoaded(hash) and GetGameTimer() - t < 5000 do Wait(0) end
        if HasModelLoaded(hash) then
            SetPlayerModel(PlayerId(), hash)
            SetModelAsNoLongerNeeded(hash)
            AdminNotify(L('model_applied', tostring(data.label or data.model)), 'success')
        else
            AdminNotify(L('model_not_found'), 'error')
        end
    end
    cb({})
end)

-- =====================================================================
--  MAPZONES (réutilise l'éditeur de la ressource MapZones)
-- =====================================================================
RegisterNUICallback('openMapZones', function(_, cb)
    AdminClose()
    if GetResourceState('MapZones') == 'started' then
        ExecuteCommand('mapzones')
    else
        AdminNotify(L('res_missing', 'MapZones'), 'error')
    end
    cb({})
end)

-- =====================================================================
--  DOORBUILDER (réutilise l'éditeur de la ressource pop_doorlock)
-- =====================================================================
RegisterNUICallback('openDoorbuilder', function(_, cb)
    AdminClose()
    if GetResourceState('pop_doorlock') == 'started' then
        -- le serveur revérifie les droits admin avant d'ouvrir
        TriggerServerEvent('pop_doorlock:builder:request')
    else
        AdminNotify(L('res_missing', 'pop_doorlock'), 'error')
    end
    cb({})
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    SetNuiFocus(false, false)
    if Admin.noclip then AdminToggleNoclip() end
    if Admin.spec.spectating then NetworkSetInSpectatorMode(false, PlayerPedId()) end
end)
