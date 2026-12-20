-- pop_ems : transport à l'hôpital. Côté secouriste : target ambulance (sortir le patient), zones
-- d'admission (en service), portes arrière et gyrophare pendant le transport. Côté patient :
-- attache / détache / admission, toujours derrière un court fondu au noir (jamais de téléportation visible).

local FADE_MS = 300

local vehicleTarget = nil
local admitZones = {}
local attachedVeh = nil  -- véhicule auquel le patient (moi) est attaché
local admitting = false
local fading = false
local lightsVeh = nil    -- ambulance dont le gyrophare a été allumé automatiquement

local VEHICLE_MODELS = {}
for i, v in ipairs(Config.Vehicles) do VEHICLE_MODELS[i] = v.model end

local function fadeOut()
    fading = true
    DoScreenFadeOut(FADE_MS)
    local timeout = GetGameTimer() + FADE_MS + 1000
    while not IsScreenFadedOut() and GetGameTimer() < timeout do Wait(10) end
end

local function fadeIn()
    DoScreenFadeIn(FADE_MS)
    fading = false
end

------------------------------------------------------------------------
-- Gyrophare pendant le transport (lumières sans le son)
------------------------------------------------------------------------

local function setLights(veh, on)
    if not DoesEntityExist(veh) then return end
    Ems.RequestControl(veh, 500)
    SetVehicleHasMutedSirens(veh, on) -- muet pendant le transport, son rendu à l'arrêt
    SetVehicleSiren(veh, on)
end

--- Gyrophare muet tant qu'un patient est dans l'ambulance. Thread actif seulement pendant le
--- transport, Wait(1000) : s'arrête quand le statebag popEmsPatient disparaît.
function Ems.StartTransportLights(veh)
    if not veh or not DoesEntityExist(veh) or lightsVeh then return end
    lightsVeh = veh
    setLights(veh, true)
    CreateThread(function()
        Wait(2000) -- délai de réplication du statebag popEmsPatient
        while lightsVeh == veh and DoesEntityExist(veh) and Entity(veh).state.popEmsPatient ~= nil do
            Wait(1000)
        end
        if DoesEntityExist(veh) then setLights(veh, false) end
        if lightsVeh == veh then lightsVeh = nil end
    end)
end

------------------------------------------------------------------------
-- Secouriste
------------------------------------------------------------------------

-- v2 : le patient sort sur un brancard (créé par le serveur derrière l'ambulance) si le brancard est
-- activé ; le client envoie l'index du premier modèle valide.
local function unloadPatient(veh)
    if not veh or not DoesEntityExist(veh) then return end
    local modelIndex = nil
    if Ems.EquipEnabled('stretcher') then modelIndex = Ems.FirstModel(Config.Stretcher.models) end
    Ems.SetRearDoors(veh, true)
    local ok, data, extra = Ems.Request('pop_ems:unloadPatient', NetworkGetNetworkIdFromEntity(veh), modelIndex)
    CreateThread(function()
        Wait(ok and 1500 or 0)
        Ems.SetRearDoors(veh, false)
    end)
    if not ok then return Ems.NotifyError(data, extra) end
    Bridge.Notify(L('patient_unloaded'), 'success')

    -- Brancard créé pour moi : posé au sol (le serveur le place à hauteur du véhicule).
    if modelIndex then
        Wait(500)
        Ems.ResetOwnEquipment()
        local _, obj = Ems.OwnEquipment('roll')
        if obj and Ems.RequestControl(obj, 1000) then
            PlaceObjectOnGroundProperly(obj)
            FreezeEntityPosition(obj, true)
        end
    end
end

local function admit(stationIndex)
    local ok, data, extra = Ems.Request('pop_ems:admit', stationIndex)
    if not ok then return Ems.NotifyError(data, extra) end
    -- Admission depuis un brancard poussé : le serveur le supprime, le thread de poussée
    -- (equipment.lua) voit l'objet disparaître et lâche côté local.
    -- Le serveur notifie patient_admitted (avec le nom de l'hôpital).
end

local function addTargets()
    if vehicleTarget then return end
    vehicleTarget = Bridge.Target.AddModel(VEHICLE_MODELS, {
        {
            label = L('target_unload'), icon = 'fas fa-person-arrow-down-to-line', distance = Config.Distances.vehicle,
            canInteract = function(veh) return veh ~= nil and Entity(veh).state.popEmsPatient ~= nil end,
            onSelect = function(veh) CreateThread(function() unloadPatient(veh) end) end,
        },
    })
    for i, station in ipairs(Config.Stations) do
        local id = ('pop_ems_admit_%d'):format(i)
        Bridge.Target.AddBoxZone(id, station.dropoff, vec3(2.0, 2.0, 2.0), 0.0, {
            {
                label = L('target_admit'), icon = 'fas fa-hospital', distance = Config.Distances.zone,
                onSelect = function() CreateThread(function() admit(i) end) end,
            },
        })
        admitZones[#admitZones + 1] = id
    end
end

local function removeTargets()
    if vehicleTarget then Bridge.Target.Remove(vehicleTarget) end
    vehicleTarget = nil
    for _, id in ipairs(admitZones) do Bridge.Target.Remove(id) end
    admitZones = {}
end

Ems.OnDuty(function(state)
    if state then
        addTargets()
    else
        removeTargets()
        lightsVeh = nil -- le thread du gyrophare s'arrête et éteint ce qu'il a allumé
    end
end)

------------------------------------------------------------------------
-- Patient
------------------------------------------------------------------------

--- Vrai si le joueur local est attaché à l'arrière d'une ambulance.
function Ems.InAmbulance()
    return attachedVeh ~= nil
end

--- Détache le joueur local s'il est dans une ambulance. place = le poser derrière le véhicule.
function Ems.DetachSelf(place)
    local ped = PlayerPedId()
    local veh = attachedVeh
    attachedVeh = nil
    if IsEntityAttached(ped) then DetachEntity(ped, true, false) end
    if place and veh and DoesEntityExist(veh) then
        local pos = GetOffsetFromEntityInWorldCoords(veh, 0.0, -4.0, 0.0)
        SetEntityCoords(ped, pos.x, pos.y, pos.z, false, false, false, false)
    end
end

-- Pendant le transport seulement : si le patient revient à la vie par un autre moyen
-- (réapparition pop_death, admin...), on le détache. Même test de mort que pop_death.
-- Wait long, thread arrêté à la descente.
local function watchTransport()
    CreateThread(function()
        while attachedVeh do
            Wait(1000)
            if not attachedVeh then break end
            if not admitting and (not DoesEntityExist(attachedVeh) or not Ems.IsLocalDead()) then
                Ems.DetachSelf(false)
            end
        end
    end)
end

-- Installé sur le brancard à l'arrière de l'ambulance (le secouriste ouvre les portes).
RegisterNetEvent('pop_ems:client:attach', function(vehicleNetId)
    if math.type(vehicleNetId) ~= 'integer' then return end
    local timeout = GetGameTimer() + 3000
    while not NetworkDoesEntityExistWithNetworkId(vehicleNetId) and GetGameTimer() < timeout do Wait(50) end
    if not NetworkDoesEntityExistWithNetworkId(vehicleNetId) then return end
    local veh = NetworkGetEntityFromNetworkId(vehicleNetId)
    if veh == 0 or not DoesEntityExist(veh) then return end

    fadeOut()
    -- Chargé depuis un brancard : le serveur a supprimé le brancard, l'ambulance prend le relais.
    if Ems.ClearSeat then Ems.ClearSeat(false) end
    local ped = PlayerPedId()
    local off = Config.PatientOffset
    local wasWatching = attachedVeh ~= nil
    AttachEntityToEntity(ped, veh, 0, off.x, off.y, off.z, 0.0, 0.0, 180.0, false, false, false, false, 2, true)
    attachedVeh = veh
    if not wasWatching then watchTransport() end
    Wait(100)
    fadeIn()
end)

RegisterNetEvent('pop_ems:client:detach', function()
    if not attachedVeh and not IsEntityAttached(PlayerPedId()) then return end
    fadeOut()
    Ems.DetachSelf(true)
    Wait(100)
    fadeIn()
end)

-- Admission (et secours de la morgue) : fondu, détache, résurrection sur le lit, santé max.
local function resurrectAt(bed)
    admitting = true
    fadeOut()

    if Ems.ClearSeat then Ems.ClearSeat(true) end
    Ems.DetachSelf(false)
    NetworkResurrectLocalPlayer(bed.x, bed.y, bed.z, bed.w, true, false)
    local ped = PlayerPedId()
    SetEntityCoordsNoOffset(ped, bed.x, bed.y, bed.z, false, false, false)
    SetEntityHeading(ped, bed.w)
    ClearPedTasksImmediately(ped)
    SetEntityHealth(ped, GetEntityMaxHealth(ped))
    ClearPedBloodDamage(ped)
    Ems.ClearInjuries()
    Ems.SyncHealth()
    -- Ped rendu visible avant le fondu retour (sortie de housse).
    if Ems.UnbagSelf and Ems.IsBagged and Ems.IsBagged() then Ems.UnbagSelf() end

    Wait(300)
    fadeIn()
    admitting = false
end

RegisterNetEvent('pop_ems:client:admitted', function(bed)
    if type(bed) ~= 'vector4' and type(bed) ~= 'table' then return end
    resurrectAt(bed)
end)

-- Secours si l'export pop_death:forceRespawn est absent : même déroulé, sans facture.
RegisterNetEvent('pop_ems:client:morgue', function(bed)
    if type(bed) ~= 'vector4' and type(bed) ~= 'table' then return end
    resurrectAt(bed)
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if attachedVeh then Ems.DetachSelf(false) end
    if admitting or fading then DoScreenFadeIn(0) end
    local veh = lightsVeh
    lightsVeh = nil
    if veh and DoesEntityExist(veh) then
        SetVehicleHasMutedSirens(veh, false)
        SetVehicleSiren(veh, false)
    end
end)
