-- pop_ems : transport à l'hôpital (sortir le patient, admission).

--- Appelé par la boucle de fermeture (server/calls.lua, toutes les 10 s) : libère le transport
--- (table interne + statebags popEmsPatient / popEmsTransport) si l'ambulance n'existe plus,
--- si le patient est parti, ou s'il n'est plus à terre.
function Ems.checkTransports()
    for patient, t in pairs(Ems.transported) do
        local veh = NetworkGetEntityFromNetworkId(t.vehicle)
        if not veh or veh == 0 or not DoesEntityExist(veh) then
            Ems.releaseTransport(patient, true)
        elseif not GetPlayerName(patient) then
            Ems.releaseTransport(patient, false)
        elseif not Ems.isDead(patient) then
            -- NOTE: pas de detach envoyé : le patient revenu à la vie (réapparition pop_death,
            -- admin...) se détache lui-même sur place ; un detach le replacerait derrière l'ambulance.
            Ems.releaseTransport(patient, false)
            Ems.log('transport of %s released (no longer down)', patient)
        end
    end
end

-- v2 : crée un brancard derrière l'ambulance et y installe le patient. Renvoie true si fait,
-- false si le comportement v1 s'applique (brancard désactivé, déjà sorti, modèle invalide).
local function unloadOnStretcher(src, veh, vehicleNetId, patient, modelIndex)
    local cfg = Config.Stretcher
    if type(cfg) ~= 'table' or cfg.enabled ~= true then return false end
    if Ems.equipOf[src] and Ems.equipOf[src].roll then return false end
    local model = Ems.equipModel('stretcher', modelIndex)
    if not model or Ems.spawning[src] then return false end

    Ems.spawning[src] = true
    local rear = Config.Equipment and Config.Equipment.rear or 4.0
    local obj, netId = Ems.spawnObject(model, Ems.rearOf(veh, rear), GetEntityHeading(veh) + 180.0)
    Ems.spawning[src] = nil
    if not obj then return false end

    -- Tout a pu changer pendant la création : secouriste, patient, transport.
    local t = Ems.transported[patient]
    if not Ems.duty[src] or not GetPlayerName(src) or not t or t.vehicle ~= vehicleNetId then
        DeleteEntity(obj)
        return false
    end

    Ems.registerEquipment(netId, 'stretcher', src)
    Ems.releaseTransport(patient, false) -- pas de detach : pop_ems:client:seat s'en charge
    Ems.seat(patient, netId)
    return true
end

Callback.Register('pop_ems:unloadPatient', function(src, vehicleNetId, modelIndex)
    if not Ems.isOnDuty(src) then return false, 'not_on_duty' end
    if math.type(vehicleNetId) ~= 'integer' then return false, 'error' end
    local veh = Ems.getServiceEntity(vehicleNetId)
    if not veh then return false, 'no_vehicle' end
    if not Bridge.IsNear(src, GetEntityCoords(veh), Config.Distances.vehicle) then return false, 'too_far' end

    local patient = Ems.patientInVehicle(vehicleNetId)
    if not patient then return false, 'no_patient' end

    if unloadOnStretcher(src, veh, vehicleNetId, patient, modelIndex) then
        Ems.log('%s unloaded %s onto a stretcher', src, patient)
        return true
    end

    -- v1 (ou repli) : le patient a pu être libéré pendant la création du brancard.
    if Ems.patientInVehicle(vehicleNetId) ~= patient then return false, 'no_patient' end
    Ems.releaseTransport(patient, true)
    Ems.log('%s unloaded %s', src, patient)
    return true
end)

Callback.Register('pop_ems:admit', function(src, stationIndex)
    if not Ems.isOnDuty(src) then return false, 'not_on_duty' end
    local station = math.type(stationIndex) == 'integer' and Config.Stations[stationIndex] or nil
    if not station then return false, 'error' end
    if not Bridge.IsNear(src, station.dropoff, Config.Distances.zone + 1.0) then return false, 'too_far' end

    -- 1. Patient transporté par CE secouriste, toujours à terre, ambulance près de l'entrée.
    local dropoff = vector3(station.dropoff.x, station.dropoff.y, station.dropoff.z)
    local patient, seat, released, bagged = nil, nil, {}, false
    for p, t in pairs(Ems.transported) do
        if t.medic == src then
            local veh = Ems.getServiceEntity(t.vehicle)
            if veh and GetPlayerName(p) and #(GetEntityCoords(veh) - dropoff) <= Config.Distances.admit then
                if not Ems.isDead(p) then
                    released[#released + 1] = p -- revenu à la vie : plus de transport
                elseif Ems.bagged[p] then
                    bagged = true -- un corps en housse va à la morgue
                else
                    patient = p
                    break
                end
            end
        end
    end
    for _, p in ipairs(released) do Ems.releaseTransport(p, false) end

    -- 2. v2 : sinon, patient assis sur un équipement poussé par src près de l'entrée.
    if not patient then
        for p, netId in pairs(Ems.seated) do
            local obj, e = Ems.equipEntity(netId)
            if obj and e.pusher == src and GetPlayerName(p)
                and #(GetEntityCoords(obj) - dropoff) <= Config.Distances.admit then
                if Ems.bagged[p] then
                    bagged = true
                else
                    patient, seat = p, netId
                    break
                end
            end
        end
    end
    if not patient then return false, bagged and 'patient_bagged' or 'no_patient' end

    if seat then
        Ems.unseat(patient, false) -- le client du patient se détache lui-même à l'admission
        Ems.deleteEquipment(seat)
    else
        Ems.releaseTransport(patient, false) -- le client du patient se détache lui-même à l'admission
    end
    TriggerClientEvent('pop_ems:client:admitted', patient, station.bed)
    if Ems.closeCallOf(patient) then Ems.broadcastCalls(nil) end
    Ems.bill(patient, src, 'admit')
    TriggerEvent('pop_ems:admitted', patient, src, stationIndex)

    Bridge.Notify(src, L('patient_admitted', station.label), 'success')
    Bridge.Notify(patient, L('admitted_you', station.label), 'info')
    Ems.setStatus(src, 'available')
    Ems.log('%s admitted %s at station %d', src, patient, stationIndex)
    return true
end)
