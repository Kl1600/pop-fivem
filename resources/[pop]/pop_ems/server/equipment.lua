-- pop_ems : équipements du véhicule de service (brancard, fauteuil, sac) et patients assis.
-- Le serveur crée et supprime les props, compte les poussées et vérifie distances et propriété.

-- kind → table de config et emplacement dans Ems.equipOf[src].
local KINDS = {
    stretcher  = { cfg = 'Stretcher', slot = 'roll' },
    wheelchair = { cfg = 'Wheelchair', slot = 'roll' },
    bag        = { cfg = 'MedBag', slot = 'bag' },
}

local function cfgOf(kind)
    local k = KINDS[kind]
    local cfg = k and Config[k.cfg]
    return type(cfg) == 'table' and cfg or nil
end

--- Modèle de la liste de config à l'index envoyé par le client, ou nil (index hors bornes).
function Ems.equipModel(kind, index)
    local cfg = cfgOf(kind)
    if not cfg or math.type(index) ~= 'integer' or type(cfg.models) ~= 'table' then return nil end
    local model = cfg.models[index]
    return type(model) == 'string' and model or nil
end

--- Enregistre un équipement créé pour `owner` (tables + statebag).
function Ems.registerEquipment(netId, kind, owner)
    Ems.equipment[netId] = { kind = kind, owner = owner }
    local slot = KINDS[kind] and KINDS[kind].slot
    if slot then
        Ems.equipOf[owner] = Ems.equipOf[owner] or {}
        Ems.equipOf[owner][slot] = netId
    end
    Ems.setEquipState(netId)
end

------------------------------------------------------------------------
-- Patients assis (brancard, fauteuil)
------------------------------------------------------------------------

--- Installe un patient sur un équipement suivi : tables, statebags, event client.
function Ems.seat(patient, netId)
    local e = Ems.equipment[netId]
    if not e or not GetPlayerName(patient) then return false end
    if Ems.seated[patient] and Ems.seated[patient] ~= netId then Ems.unseat(patient, false) end
    Ems.seated[patient] = netId
    e.patient = patient
    Ems.setEquipState(netId)
    Player(patient).state:set('popEmsSeat', netId, true)
    TriggerClientEvent('pop_ems:client:seat', patient, netId, e.kind)
    Ems.ensureLoop()
    Ems.log('%s seated on %s (%s)', patient, netId, e.kind)
    return true
end

--- Libère le siège d'un patient. sendEvent : prévient son client ; place : posé à côté de l'objet.
function Ems.unseat(patient, sendEvent, place)
    local netId = Ems.seated[patient]
    if not netId then return end
    Ems.seated[patient] = nil
    local e = Ems.equipment[netId]
    if e and e.patient == patient then
        e.patient = nil
        Ems.setEquipState(netId)
    end
    if GetPlayerName(patient) then
        Player(patient).state:set('popEmsSeat', nil, true)
        if sendEvent then TriggerClientEvent('pop_ems:client:unseat', patient, place == true) end
    end
end

--- Boucle serveur (server/calls.lua) : siège libéré sans event si l'équipement n'existe plus,
--- si le patient est parti, ou s'il s'est relevé d'un brancard (il se détache seul).
function Ems.checkSeated()
    for patient, netId in pairs(Ems.seated) do
        local obj, e = Ems.equipEntity(netId)
        if not obj then
            Ems.unseat(patient, false)
            Ems.deleteEquipment(netId) -- entité disparue : on oublie aussi l'équipement
        elseif not GetPlayerName(patient) or (e.kind == 'stretcher' and not Ems.isDead(patient)) then
            Ems.unseat(patient, false)
        end
    end
end

------------------------------------------------------------------------
-- Callbacks
------------------------------------------------------------------------

-- Vrai si src pousse ou porte déjà un équipement (autre que `except`).
local function isPushing(src, except)
    for netId, e in pairs(Ems.equipment) do
        if e.pusher == src and netId ~= except then return true end
    end
    return false
end

-- Véhicule de service valide (netId entier) : entité, sinon nil.
local function serviceVehicle(netId)
    if math.type(netId) ~= 'integer' then return nil end
    local veh = Ems.getServiceEntity(netId)
    if not veh or not Ems.isServiceVehicle(netId) then return nil end
    return veh
end

Callback.Register('pop_ems:equipTake', function(src, kind, vehicleNetId, modelIndex)
    if type(kind) ~= 'string' or not KINDS[kind] then return false, 'error' end
    local cfg = cfgOf(kind)
    if not cfg or cfg.enabled ~= true then return false, 'error' end
    local model = Ems.equipModel(kind, modelIndex)
    if not model or math.type(vehicleNetId) ~= 'integer' then return false, 'error' end
    if not Ems.isOnDuty(src) then return false, 'not_on_duty' end
    -- NOTE: sac refusé si aucun objet n'est exigé (il ne servirait à rien : bagOpen le refuse aussi).
    if kind == 'bag' and not Ems.ItemsRequired() then return false, 'error' end

    local veh = serviceVehicle(vehicleNetId)
    if not veh then return false, 'no_vehicle' end
    if not Bridge.IsNear(src, GetEntityCoords(veh), Config.Distances.vehicle) then return false, 'too_far' end

    local slot = KINDS[kind].slot
    local current = Ems.equipOf[src] and Ems.equipOf[src][slot]
    if current then
        -- Entité disparue (supprimée par un autre script) : l'emplacement est libéré.
        if Ems.equipEntity(current) then return false, 'equip_already' end
        Ems.deleteEquipment(current)
    end
    if Ems.spawning[src] then return false, 'busy' end

    local coords, heading
    if slot == 'roll' then
        coords = Ems.rearOf(veh, Config.Equipment and Config.Equipment.rear or 4.0)
        heading = GetEntityHeading(veh) + 180.0
    else
        coords = Bridge.GetCoords(src)
        heading = GetEntityHeading(GetPlayerPed(src))
    end

    Ems.spawning[src] = true
    local obj, netId = Ems.spawnObject(model, coords, heading)
    Ems.spawning[src] = nil
    if not obj then return false, 'error' end

    -- Le joueur a pu partir ou finir son service pendant la création.
    if not Ems.duty[src] or not GetPlayerName(src) then
        DeleteEntity(obj)
        return false, 'not_on_duty'
    end

    Ems.registerEquipment(netId, kind, src)
    if kind == 'bag' then Ems.prepareBag(src, netId) end
    Ems.log('%s took %s %s (net %d)', src, kind, model, netId)
    return true, netId
end)

Callback.Register('pop_ems:equipPush', function(src, netId, state)
    if math.type(netId) ~= 'integer' or type(state) ~= 'boolean' then return false, 'error' end
    if not Ems.isOnDuty(src) then return false, 'not_on_duty' end
    local obj, e = Ems.equipEntity(netId)
    if not obj then return false, 'no_equipment' end
    if e.kind == 'bodybag' then return false, 'error' end -- la housse suit son patient

    if not state then
        -- Seul celui qui pousse peut lâcher ; sinon, sans effet.
        if e.pusher == src then
            e.pusher = nil
            Ems.setEquipState(netId)
        end
        return true, false
    end

    if e.pusher == src then return true, true end
    if not Bridge.IsNear(src, GetEntityCoords(obj), Config.Distances.interact) then return false, 'too_far' end
    if e.pusher ~= nil then return false, 'equip_in_use' end
    if e.kind == 'bag' and e.owner ~= src then return false, 'equip_not_yours' end
    if isPushing(src, netId) then return false, 'busy' end

    e.pusher = src
    Ems.setEquipState(netId)
    return true, true
end)

Callback.Register('pop_ems:equipStore', function(src, netId, vehicleNetId)
    if math.type(netId) ~= 'integer' or math.type(vehicleNetId) ~= 'integer' then return false, 'error' end
    if not Ems.isOnDuty(src) then return false, 'not_on_duty' end
    local obj, e = Ems.equipEntity(netId)
    if not obj then return false, 'no_equipment' end
    if e.kind == 'bodybag' then return false, 'error' end
    if e.owner ~= src then return false, 'equip_not_yours' end
    if e.patient then return false, 'patient_busy' end

    local veh = serviceVehicle(vehicleNetId)
    if not veh then return false, 'no_vehicle' end
    local vpos = GetEntityCoords(veh)
    if #(GetEntityCoords(obj) - vpos) > Config.Distances.vehicle
        or not Bridge.IsNear(src, vpos, Config.Distances.vehicle) then
        return false, 'no_vehicle'
    end

    Ems.deleteEquipment(netId)
    return true
end)

Callback.Register('pop_ems:equipUnseat', function(src, netId)
    if math.type(netId) ~= 'integer' then return false, 'error' end
    if not Ems.isOnDuty(src) then return false, 'not_on_duty' end
    local obj, e = Ems.equipEntity(netId)
    if not obj or e.kind == 'bodybag' or e.kind == 'bag' then return false, 'no_equipment' end
    if not e.patient then return false, 'no_patient' end
    if not Bridge.IsNear(src, GetEntityCoords(obj), Config.Distances.interact) then return false, 'too_far' end
    Ems.unseat(e.patient, true, true)
    return true
end)

-- Le patient lui-même (pas de contrôle de service) : seulement s'il est assis et conscient.
Callback.Register('pop_ems:leaveSeat', function(src)
    if not Ems.seated[src] then return false, 'error' end
    if Ems.isDead(src) then return false, 'patient_dead' end
    Ems.unseat(src, true, true)
    return true
end)
