-- pop_ems : service, vestiaire, garage et nettoyage au départ d'un joueur.
--
-- Callback pop_ems:setDuty (stationIndex, state) -> ok, data, list
--   ok = false : data = clé de locale de l'erreur.
--   ok = true  : data = state (bool, nouvel état de service).
--                list = 3e retour, seulement à la prise de service (state = true) : liste des appels
--                déjà ouverts, au même format que pop_ems:client:calls (triée du plus récent au plus
--                ancien, personnalisée ; {} si aucun appel). Le client l'applique comme un
--                pop_ems:client:calls sans newId (aucun event n'est envoyé avant la réponse).
--   Les appels suivants arrivent ensuite par pop_ems:client:calls.

local spawning = {} -- [src] = true pendant la création d'un véhicule (anti double appel)

local function station(index)
    return math.type(index) == 'integer' and Config.Stations[index] or nil
end

------------------------------------------------------------------------
-- Prendre / finir le service (vestiaire)
------------------------------------------------------------------------

Callback.Register('pop_ems:setDuty', function(src, stationIndex, state)
    local st = station(stationIndex)
    if not st or type(state) ~= 'boolean' then return false, 'error' end
    if not Ems.isMedic(src) then return false, 'wrong_job' end
    if not Bridge.IsNear(src, st.locker, Config.Distances.zone + 1.0) then return false, 'too_far' end

    if state then
        Ems.duty[src] = stationIndex
        Player(src).state:set('popEmsDuty', true, true)
        Ems.setFrameworkDuty(src, true)
        Ems.setStatus(src, 'available') -- v2 : statut radio et liste des unités
        Ems.log('%s on duty (station %d)', src, stationIndex)
        -- Appels déjà ouverts renvoyés dans la réponse (le client n'est pas encore en service
        -- localement : un event envoyé avant la réponse serait ignoré).
        return true, state, Ems.callsFor(src)
    end
    Ems.endDuty(src, false)
    return true, state
end)

------------------------------------------------------------------------
-- Garage
------------------------------------------------------------------------

-- Vrai si un véhicule (autre que `ignore`) est à moins de 3 m de la place de sortie.
local function spawnBlocked(spawn, ignore)
    local pos = vector3(spawn.x, spawn.y, spawn.z)
    for _, veh in ipairs(GetAllVehicles()) do
        if veh ~= ignore and DoesEntityExist(veh) and #(GetEntityCoords(veh) - pos) < 3.0 then
            return true
        end
    end
    return false
end

Callback.Register('pop_ems:spawnVehicle', function(src, stationIndex, vehicleIndex)
    local st = station(stationIndex)
    local vehicle = math.type(vehicleIndex) == 'integer' and Config.Vehicles[vehicleIndex] or nil
    if not st or not vehicle then return false, 'error' end
    if not Ems.isOnDuty(src) then return false, 'not_on_duty' end
    if spawning[src] then return false, 'busy' end
    if not Bridge.IsNear(src, st.garage, Config.Distances.zone + 1.0) then return false, 'too_far' end

    -- L'ancien véhicule du joueur ne bloque pas sa propre place : il va être remplacé.
    local old = Ems.vehicles[src] and NetworkGetEntityFromNetworkId(Ems.vehicles[src]) or 0
    if spawnBlocked(st.spawn, old) then return false, 'spawn_blocked' end

    spawning[src] = true
    Ems.deleteVehicle(src)

    local s = st.spawn
    local veh = CreateVehicleServerSetter(joaat(vehicle.model), 'automobile', s.x, s.y, s.z, s.w)
    local timeout = GetGameTimer() + 3000
    while (not veh or veh == 0 or not DoesEntityExist(veh)) and GetGameTimer() < timeout do
        Wait(50)
    end
    spawning[src] = nil

    if not veh or veh == 0 or not DoesEntityExist(veh) then return false, 'error' end

    -- Le joueur a pu partir ou quitter le service pendant l'attente.
    if not Ems.duty[src] or not GetPlayerName(src) then
        DeleteEntity(veh)
        return false, 'not_on_duty'
    end

    SetVehicleDoorsLocked(veh, 1)
    -- Véhicule de service pop_ems (répliqué, posé par le serveur uniquement).
    Entity(veh).state:set('popEmsService', true, true)
    local netId = NetworkGetNetworkIdFromEntity(veh)
    Ems.vehicles[src] = netId
    Ems.log('%s spawned %s (net %d)', src, vehicle.model, netId)
    return true, netId
end)

Callback.Register('pop_ems:returnVehicle', function(src)
    if not Ems.isOnDuty(src) then return false, 'not_on_duty' end
    local netId = Ems.vehicles[src]
    local veh = netId and NetworkGetEntityFromNetworkId(netId) or 0
    if veh == 0 or not DoesEntityExist(veh) then
        Ems.vehicles[src] = nil
        return false, 'no_vehicle'
    end
    local pos = Bridge.GetCoords(src)
    if not pos or #(pos - GetEntityCoords(veh)) > 10.0 then return false, 'no_vehicle' end
    if Ems.patientInVehicle(netId) or Entity(veh).state.popEmsPatient ~= nil then return false, 'patient_busy' end
    Ems.deleteVehicle(src)
    return true
end)

------------------------------------------------------------------------
-- Nettoyage : départ d'un joueur (déconnexion ou retour au choix du personnage)
------------------------------------------------------------------------

local function onLeave(src)
    src = math.tointeger(tonumber(src))
    if not src then return end
    local changed = false

    -- Comme patient : appel et transport libérés.
    if Ems.closeCallOf(src) then changed = true end
    if Ems.transported[src] then Ems.releaseTransport(src, false) end
    -- v2 : siège libéré (l'équipement reste en place), housse supprimée.
    if Ems.seated[src] then Ems.unseat(src, false) end
    if Ems.bagged[src] then Ems.unbag(src, false) end

    -- Comme secouriste : service, véhicule, appels pris, action en cours.
    -- forced = true : sur un unload (joueur toujours connecté), le client reçoit dutyOff ;
    -- sur un drop, endDuty n'envoie rien (GetPlayerName nil).
    Ems.endDuty(src, true)
    if Ems.releaseCallsOf(src) then changed = true end
    Ems.actions[src] = nil
    Ems.lastAction[src] = nil
    Ems.lastBill[src] = nil
    spawning[src] = nil

    if changed then Ems.broadcastCalls(nil) end
end

Bridge.OnPlayerDropped(onLeave)
Bridge.OnPlayerUnloaded(onLeave)

-- Arrêt de la ressource : aucun véhicule fantôme.
AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for _, netId in pairs(Ems.vehicles) do
        local veh = NetworkGetEntityFromNetworkId(netId)
        if veh and veh ~= 0 and DoesEntityExist(veh) then DeleteEntity(veh) end
    end
    -- Statebags posés par pop_ems remis à zéro (le client détache lui-même son patient à l'arrêt).
    for patient in pairs(Ems.transported) do
        if GetPlayerName(patient) then Player(patient).state:set('popEmsTransport', nil, true) end
    end
    for src in pairs(Ems.duty) do
        if GetPlayerName(src) then
            Player(src).state:set('popEmsDuty', false, true)
            Player(src).state:set('popEmsStatus', nil, true)
        end
    end
    -- v2 : aucun prop fantôme (brancards, fauteuils, sacs, housses), statebags patients remis à nil.
    for netId in pairs(Ems.equipment) do Ems.deleteObject(netId) end
    for patient in pairs(Ems.seated) do
        if GetPlayerName(patient) then Player(patient).state:set('popEmsSeat', nil, true) end
    end
    for patient in pairs(Ems.bagged) do
        if GetPlayerName(patient) then Player(patient).state:set('popEmsBagged', nil, true) end
    end
end)
