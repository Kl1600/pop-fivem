-- pop_ems : client. État local (service), vestiaire et tenue, garage, blips des hôpitaux,
-- helpers partagés (animations, modèles, sons, portes, équipements v2, panneaux NUI, hint,
-- moniteur), option de gestion (pop_management), exports client et nettoyage.
-- Le serveur décide de tout : le client affiche et demande.

Ems = {
    onDuty = false,
    station = nil,
    busy = false, -- une requête serveur à la fois
}

local dutyHooks = {}     -- fn(state) appelées à chaque changement de service
local stationBlips = {}
local civilOutfit = nil  -- [component] = { drawable, texture }
local jobName = nil      -- cache du job (canInteract est appelé souvent par les targets)
local zonesAdded = false

local VEHICLE_HASHES = {}
for _, v in ipairs(Config.Vehicles) do VEHICLE_HASHES[joaat(v.model)] = true end
Ems.vehicleHashes = VEHICLE_HASHES

------------------------------------------------------------------------
-- Helpers partagés entre les fichiers client
------------------------------------------------------------------------

--- fn(state) à chaque prise (true) / fin (false) de service.
function Ems.OnDuty(fn)
    dutyHooks[#dutyHooks + 1] = fn
end

--- Affiche l'erreur renvoyée par le serveur (clé de locale). arg = argument de la clé
--- (secondes pour cooldown, nom de l'objet pour missing_item), 3e retour du serveur.
function Ems.NotifyError(key, arg)
    if type(key) ~= 'string' then key = 'error' end
    if arg ~= nil then
        Bridge.Notify(L(key, tostring(arg)), 'error')
    else
        Bridge.Notify(L(key), 'error')
    end
end

--- Appelle un callback serveur (dans un thread), une requête à la fois. Renvoie ok, data, extra.
function Ems.Request(name, ...)
    if Ems.busy then return false, 'busy' end
    Ems.busy = true
    local ok, data, extra = Callback.Await(name, ...)
    Ems.busy = false
    if ok == nil then return false, 'error' end
    return ok == true, data, extra
end

--- Joueur local à terre : même test que pop_death (son export s'il est lancé).
function Ems.IsLocalDead()
    if GetResourceState('pop_death') == 'started' then
        local ok, dead = pcall(function() return exports.pop_death:isDead() end)
        if ok then return dead == true end
    end
    local ped = PlayerPedId()
    return IsEntityDead(ped) or IsPedFatallyInjured(ped)
end

--- Ambulance de service (statebag popEmsService posé par le serveur) la plus proche de coords
--- (à moins de maxDist m), ou nil.
function Ems.NearestAmbulance(coords, maxDist)
    local best, bestDist = nil, maxDist
    for _, veh in ipairs(GetGamePool('CVehicle')) do
        if VEHICLE_HASHES[GetEntityModel(veh)] and Entity(veh).state.popEmsService == true then
            local d = #(coords - GetEntityCoords(veh))
            if d <= bestDist then best, bestDist = veh, d end
        end
    end
    return best
end

--- Charge un dictionnaire d'animations (au moment du geste seulement). Renvoie true si chargé.
function Ems.LoadDict(dict)
    if HasAnimDictLoaded(dict) then return true end
    RequestAnimDict(dict)
    local timeout = GetGameTimer() + 2000
    while not HasAnimDictLoaded(dict) and GetGameTimer() < timeout do Wait(10) end
    return HasAnimDictLoaded(dict)
end

--- Charge un modèle. Renvoie le hash, ou nil.
function Ems.LoadModel(model)
    local hash = type(model) == 'string' and joaat(model) or model
    if not hash or not IsModelInCdimage(hash) then return nil end
    RequestModel(hash)
    local timeout = GetGameTimer() + 2000
    while not HasModelLoaded(hash) and GetGameTimer() < timeout do Wait(10) end
    return HasModelLoaded(hash) and hash or nil
end

--- Demande le contrôle réseau d'une entité (portes, gyrophare). Renvoie true si obtenu.
function Ems.RequestControl(entity, timeoutMs)
    if not entity or not DoesEntityExist(entity) then return false end
    if NetworkHasControlOfEntity(entity) then return true end
    NetworkRequestControlOfEntity(entity)
    local timeout = GetGameTimer() + (timeoutMs or 1000)
    while not NetworkHasControlOfEntity(entity) and GetGameTimer() < timeout do
        Wait(50)
        NetworkRequestControlOfEntity(entity)
    end
    return NetworkHasControlOfEntity(entity)
end

--- Son natif de Config.Sounds.native[name], joué depuis entity (3D) ou en interface.
function Ems.PlayNativeSound(name, entity)
    local cfg = Config.Sounds
    if not cfg or not cfg.enabled or not cfg.native then return end
    local s = cfg.native[name]
    if type(s) ~= 'table' or not s[1] then return end
    if entity and DoesEntityExist(entity) then
        PlaySoundFromEntity(-1, s[1], entity, s[2], false, 0)
    else
        PlaySoundFrontend(-1, s[1], s[2], true)
    end
end

--- Portes arrière de l'ambulance (2 et 3) : ouvertes ou fermées.
function Ems.SetRearDoors(veh, open)
    if not veh or not DoesEntityExist(veh) then return end
    Ems.RequestControl(veh, 500)
    for _, door in ipairs({ 2, 3 }) do
        if open then
            SetVehicleDoorOpen(veh, door, false, false)
        else
            SetVehicleDoorShut(veh, door, false)
        end
    end
end

------------------------------------------------------------------------
-- Helpers v2 : modèles, entités réseau, équipements, NUI (panneaux, sons, hint, moniteur)
------------------------------------------------------------------------

local myServerId = nil

--- Server id du joueur local (mis en cache).
function Ems.MyId()
    if not myServerId or myServerId == 0 then myServerId = GetPlayerServerId(PlayerId()) end
    return myServerId
end

local firstModels = {} -- [liste de config] = { index, hash } | false

--- Premier modèle de la liste présent dans les fichiers du jeu : index, hash ; nil si aucun.
function Ems.FirstModel(list)
    if type(list) ~= 'table' then return nil end
    local c = firstModels[list]
    if c == nil then
        c = false
        for i, m in ipairs(list) do
            local hash = type(m) == 'string' and joaat(m) or m
            if hash and IsModelInCdimage(hash) then
                c = { i, hash }
                break
            end
        end
        firstModels[list] = c
        if not c and Config.Debug then
            print(('[pop_ems] no valid model in list: %s'):format(table.concat(list, ', ')))
        end
    end
    if not c then return nil end
    return c[1], c[2]
end

--- Config d'un équipement (stretcher, wheelchair, bag, bodybag), ou nil.
local EQUIP_CFG_KEY = { stretcher = 'Stretcher', wheelchair = 'Wheelchair', bag = 'MedBag', bodybag = 'BodyBag' }
function Ems.EquipConfig(kind)
    local key = EQUIP_CFG_KEY[kind]
    local cfg = key and Config[key]
    return type(cfg) == 'table' and cfg or nil
end

--- Fonctionnalité activée dans la config et au moins un modèle valide.
function Ems.EquipEnabled(kind)
    local cfg = Ems.EquipConfig(kind)
    return cfg ~= nil and cfg.enabled == true and Ems.FirstModel(cfg.models) ~= nil
end

--- Liste des modèles d'un équipement (pour Bridge.Target.AddModel), {} si désactivé.
function Ems.EquipModels(kind)
    local cfg = Ems.EquipConfig(kind)
    if not cfg or cfg.enabled ~= true or type(cfg.models) ~= 'table' then return {} end
    return cfg.models
end

--- Statebag popEmsEquip d'une entité réseau (lecture pour l'affichage seulement), ou nil.
function Ems.EquipState(entity)
    if not entity or entity == 0 or not DoesEntityExist(entity) then return nil end
    if not NetworkGetEntityIsNetworked(entity) then return nil end
    local s = Entity(entity).state.popEmsEquip
    return type(s) == 'table' and s or nil
end

--- Entité d'un netId si elle existe, sans attendre.
function Ems.EntityFromNet(netId)
    if math.type(netId) ~= 'integer' or not NetworkDoesEntityExistWithNetworkId(netId) then return nil end
    local e = NetworkGetEntityFromNetworkId(netId)
    if e == 0 or not DoesEntityExist(e) then return nil end
    return e
end

--- Attend qu'une entité réseau existe (timeout en ms, 3 s par défaut). Renvoie l'entité, ou nil.
function Ems.WaitEntity(netId, timeoutMs)
    if math.type(netId) ~= 'integer' then return nil end
    local timeout = GetGameTimer() + (timeoutMs or 3000)
    while not NetworkDoesEntityExistWithNetworkId(netId) and GetGameTimer() < timeout do Wait(50) end
    return Ems.EntityFromNet(netId)
end

--- Ped d'un joueur à partir de son server id, ou nil s'il n'est pas à portée.
function Ems.PedOfServerId(id)
    if math.type(id) ~= 'integer' then return nil end
    local player = GetPlayerFromServerId(id)
    if player == -1 then return nil end
    local ped = GetPlayerPed(player)
    if ped == 0 or not DoesEntityExist(ped) then return nil end
    return ped
end

-- Équipements possédés : slot 'roll' (brancard ou fauteuil) et 'bag'. Recherche par modèle et
-- statebag owner (le serveur peut créer un brancard pour moi, à la sortie d'un patient).
local SLOT_KINDS = { roll = { 'stretcher', 'wheelchair' }, bag = { 'bag' } }
local ownCache = {} -- [slot] = { t, netId, obj }

function Ems.OwnEquipment(slot)
    local kinds = SLOT_KINDS[slot]
    if not kinds then return nil end
    local now = GetGameTimer()
    local c = ownCache[slot]
    if c and now - c.t < 1000 then return c.netId, c.obj end
    local hashes = {}
    for _, kind in ipairs(kinds) do
        for _, m in ipairs(Ems.EquipModels(kind)) do hashes[type(m) == 'string' and joaat(m) or m] = true end
    end
    local me, foundNet, foundObj = Ems.MyId(), nil, nil
    if next(hashes) then
        for _, obj in ipairs(GetGamePool('CObject')) do
            if hashes[GetEntityModel(obj)] then
                local s = Ems.EquipState(obj)
                if s and s.owner == me and (s.kind == kinds[1] or s.kind == kinds[2]) then
                    foundNet, foundObj = NetworkGetNetworkIdFromEntity(obj), obj
                    break
                end
            end
        end
    end
    ownCache[slot] = { t = now, netId = foundNet, obj = foundObj }
    return foundNet, foundObj
end

--- Oublie le cache (après une sortie ou un rangement).
function Ems.ResetOwnEquipment()
    ownCache = {}
end

-- Objets exigés (pop_ems:itemsRequired, v1) : false = aucun objet testé à l'affichage.
local itemsRequired = true
CreateThread(function()
    local a, b = Callback.Await('pop_ems:itemsRequired')
    local value = a
    if a == true and type(b) == 'boolean' then value = b end -- format uniforme ok, data
    if value == false then itemsRequired = false end
end)

function Ems.ItemsRequired()
    return itemsRequired
end

--- Geste court « poser / ramasser » ; mid() est appelée à mi-geste. À appeler dans un thread.
local PICKUP = { dict = 'pickup_object', clip = 'pickup_low', ms = 1000 }
function Ems.PickupGesture(ped, mid)
    local loaded = Ems.LoadDict(PICKUP.dict)
    if loaded then
        TaskPlayAnim(ped, PICKUP.dict, PICKUP.clip, 8.0, -8.0, PICKUP.ms, 0, 0.0, false, false, false)
    end
    Wait(PICKUP.ms // 2)
    if mid then mid() end
    Wait(PICKUP.ms // 2)
    if loaded then RemoveAnimDict(PICKUP.dict) end
end

--- Son WebAudio de la NUI (rien si Config.Sounds.enabled == false).
function Ems.Sound(name)
    local s = Config.Sounds
    if not s or s.enabled == false then return end
    SendNUIMessage({ action = 'sound', data = { name = name, volume = tonumber(s.volume) or 0.3 } })
end

--- Carte moniteur : 'flat' | 'charge' | 'shock' | 'pulse' (bpm) | 'stop'.
function Ems.Monitor(mode, bpm)
    local s = Config.Sounds or {}
    SendNUIMessage({ action = 'monitor', data = {
        mode = mode, bpm = bpm, sound = s.enabled ~= false, volume = tonumber(s.volume) or 0.3,
    } })
end

local hintLabel = nil

--- Puce « [G] texte » : label = clé de locale (equip_drop, equip_release, equip_leave) ; nil = cachée.
--- only : ne cache que si la puce affichée est celle-là.
function Ems.Hint(label, only)
    if label then
        hintLabel = label
        SendNUIMessage({ action = 'hint', data = { show = true, key = Config.EquipKey or 'G', label = label } })
    elseif hintLabel and (not only or only == hintLabel) then
        hintLabel = nil
        SendNUIMessage({ action = 'hint', data = { show = false } })
    end
end

-- Panneaux avec focus (care, bag, pharmacy, radio) : un seul ouvert à la fois.
local openPanel = nil
local panelToken = 0
local panelClosed = {} -- [name] = fn() appelée à la fermeture

function Ems.OnPanelClosed(name, fn)
    panelClosed[name] = fn
end

function Ems.PanelOpen()
    return openPanel
end

--- Ferme le panneau ouvert (ou seulement `name` s'il est donné).
function Ems.ClosePanel(name, keepFocus)
    if not openPanel or (name and openPanel ~= name) then return end
    local closing = openPanel
    openPanel = nil
    panelToken = panelToken + 1
    SendNUIMessage({ action = closing, data = { show = false } })
    if not keepFocus then SetNuiFocus(false, false) end
    local fn = panelClosed[closing]
    if fn then pcall(fn) end
end

--- Ouvre un panneau avec focus (ferme les autres). Renvoie un jeton (pour Ems.WatchPanel).
function Ems.OpenPanel(name, data)
    if openPanel and openPanel ~= name then Ems.ClosePanel(nil, true) end
    data = data or {}
    data.show = true
    openPanel = name
    panelToken = panelToken + 1
    SendNUIMessage({ action = name, data = data })
    SetNuiFocus(true, true)
    return panelToken
end

--- Met à jour le contenu d'un panneau déjà ouvert (sans toucher au focus).
function Ems.UpdatePanel(name, data)
    if openPanel ~= name then return end
    data = data or {}
    data.show = true
    SendNUIMessage({ action = name, data = data })
end

--- Thread Wait(500) tant que le panneau est ouvert : keep() == false le ferme.
function Ems.WatchPanel(name, keep)
    local token = panelToken
    CreateThread(function()
        while openPanel == name and panelToken == token do
            Wait(500)
            if openPanel ~= name or panelToken ~= token then break end
            local ok, res = pcall(keep)
            if not ok or res == false then
                Ems.ClosePanel(name)
                break
            end
        end
    end)
end

-- Échap ou bouton fermer : le bridge a déjà rendu le focus.
Bridge.OnUiClose(function()
    Ems.ClosePanel(nil, true)
end)

local function isMedicJob()
    -- Standalone : ACE vérifiée par le serveur, on affiche les options.
    if Bridge.Framework == 'standalone' then return true end
    return jobName == Config.Job.name
end
Ems.IsMedicJob = isMedicJob

------------------------------------------------------------------------
-- Tenue
------------------------------------------------------------------------

local function outfitForPed(ped)
    local female = GetEntityModel(ped) == joaat('mp_f_freemode_01')
    return female and Config.Outfits.female or Config.Outfits.male
end

local function applyServiceOutfit()
    local ped = PlayerPedId()
    local outfit = outfitForPed(ped)
    civilOutfit = {}
    for comp in pairs(outfit) do
        civilOutfit[comp] = { GetPedDrawableVariation(ped, comp), GetPedTextureVariation(ped, comp) }
    end
    for comp, v in pairs(outfit) do
        SetPedComponentVariation(ped, comp, v[1], v[2], 0)
    end
end

local function restoreCivilOutfit()
    if not civilOutfit then return end
    local ped = PlayerPedId()
    for comp, v in pairs(civilOutfit) do
        SetPedComponentVariation(ped, comp, v[1], v[2], 0)
    end
    civilOutfit = nil
end

------------------------------------------------------------------------
-- Service
------------------------------------------------------------------------

local function setLocalDuty(state, stationIndex)
    if Ems.onDuty == state then return end
    Ems.onDuty = state
    Ems.station = state and stationIndex or nil
    if state then
        applyServiceOutfit()
    else
        restoreCivilOutfit()
        Ems.ClosePanel()
        Ems.Monitor('stop')
        Ems.ResetOwnEquipment()
    end
    for _, fn in ipairs(dutyHooks) do
        local ok, err = pcall(fn, state)
        if not ok and Config.Debug then print(('[pop_ems] duty hook error: %s'):format(err)) end
    end
end

local function requestDuty(stationIndex, state)
    local ok, data, list = Ems.Request('pop_ems:setDuty', stationIndex, state)
    if not ok then return Ems.NotifyError(data, list) end
    local newState = data == true
    setLocalDuty(newState, stationIndex)
    -- 3e retour : appels en cours (même format que pop_ems:client:calls) -> bipeur.
    if newState and Ems.SetCalls then Ems.SetCalls(type(list) == 'table' and list or {}) end
    Bridge.Notify(L(newState and 'duty_on' or 'duty_off'), newState and 'success' or 'info')
end

RegisterNetEvent('pop_ems:client:dutyOff', function()
    if not Ems.onDuty then return end
    setLocalDuty(false)
    Bridge.Notify(L('duty_off'), 'info')
end)

------------------------------------------------------------------------
-- Garage
------------------------------------------------------------------------

local function takeVehicle(stationIndex, vehicleIndex)
    local ok, netId, extra = Ems.Request('pop_ems:spawnVehicle', stationIndex, vehicleIndex)
    if not ok then return Ems.NotifyError(netId, extra) end
    local timeout = GetGameTimer() + 3000
    while not NetworkDoesEntityExistWithNetworkId(netId) and GetGameTimer() < timeout do Wait(50) end
    if NetworkDoesEntityExistWithNetworkId(netId) then
        local veh = NetworkGetEntityFromNetworkId(netId)
        if veh ~= 0 and DoesEntityExist(veh) then TaskWarpPedIntoVehicle(PlayerPedId(), veh, -1) end
    end
    Bridge.Notify(L('vehicle_out'), 'success')
end

local function returnVehicle()
    local ok, data, extra = Ems.Request('pop_ems:returnVehicle')
    if not ok then return Ems.NotifyError(data, extra) end
    Bridge.Notify(L('vehicle_returned'), 'success')
end

------------------------------------------------------------------------
-- Zones et blips (au chargement)
------------------------------------------------------------------------

local ZONE_SIZE = vec3(2.0, 2.0, 2.0)

local function openBossMenu()
    if GetResourceState('pop_management') ~= 'started' then return end
    local ok = pcall(function() exports.pop_management:openBossMenu(Config.Job.name) end)
    if not ok then Bridge.Notify(L('boss_menu_hint'), 'info') end
end

local function addStationZones()
    for i, station in ipairs(Config.Stations) do
        Bridge.Target.AddBoxZone(('pop_ems_locker_%d'):format(i), station.locker, ZONE_SIZE, 0.0, {
            {
                label = L('duty_on_label'), icon = 'fas fa-shirt', distance = Config.Distances.zone,
                canInteract = function() return isMedicJob() and not Ems.onDuty end,
                onSelect = function() requestDuty(i, true) end,
            },
            {
                label = L('duty_off_label'), icon = 'fas fa-shirt', distance = Config.Distances.zone,
                canInteract = function() return isMedicJob() and Ems.onDuty end,
                onSelect = function() requestDuty(i, false) end,
            },
            {
                -- Gestion : renvoie vers pop_management s'il est lancé (sinon l'option n'apparaît pas).
                label = L('target_boss'), icon = 'fas fa-briefcase', distance = Config.Distances.zone,
                canInteract = function() return isMedicJob() and GetResourceState('pop_management') == 'started' end,
                onSelect = openBossMenu,
            },
        })

        local options = {}
        for v, vehicle in ipairs(Config.Vehicles) do
            options[#options + 1] = {
                label = L('garage_take', vehicle.label), icon = 'fas fa-truck-medical', distance = Config.Distances.zone,
                canInteract = function() return isMedicJob() and Ems.onDuty end,
                onSelect = function() takeVehicle(i, v) end,
            }
        end
        options[#options + 1] = {
            label = L('garage_return'), icon = 'fas fa-square-parking', distance = Config.Distances.zone,
            canInteract = function() return isMedicJob() and Ems.onDuty end,
            onSelect = returnVehicle,
        }
        Bridge.Target.AddBoxZone(('pop_ems_garage_%d'):format(i), station.garage, ZONE_SIZE, 0.0, options)
    end
    zonesAdded = true
end

local function addStationBlips()
    if #stationBlips > 0 then return end
    local cfg = Config.Blips.station
    for _, station in ipairs(Config.Stations) do
        local blip = AddBlipForCoord(station.locker.x, station.locker.y, station.locker.z)
        SetBlipSprite(blip, cfg.sprite)
        SetBlipColour(blip, cfg.color)
        SetBlipScale(blip, cfg.scale)
        SetBlipAsShortRange(blip, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(station.label)
        EndTextCommandSetBlipName(blip)
        stationBlips[#stationBlips + 1] = blip
    end
end

Bridge.OnPlayerLoaded(function()
    jobName = Bridge.GetJob().name
    addStationBlips()
    if not zonesAdded then addStationZones() end
end)

Bridge.OnJobUpdate(function(job)
    jobName = job.name
end)

------------------------------------------------------------------------
-- Exports et nettoyage
------------------------------------------------------------------------

exports('isOnDuty', function() return Ems.onDuty end)
exports('getInjuries', function()
    if Ems.GetInjuries then return Ems.GetInjuries() end
    return { bleeding = false, limp = false }
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if Ems.onDuty then restoreCivilOutfit() end
    for _, blip in ipairs(stationBlips) do
        if DoesBlipExist(blip) then RemoveBlip(blip) end
    end
    stationBlips = {}
    SetNuiFocus(false, false)
end)
