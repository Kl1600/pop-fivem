-- pop_ems : housse mortuaire et dépôt à la morgue. La réapparition est faite par pop_death
-- (export forceRespawn), sinon par pop_ems (pop_ems:client:morgue) en secours.

local PENDING = Ems.BAG_PENDING

--- Met le patient `target` en housse (appelé par finish('bodybag'), contrôles déjà faits).
--- Renvoie true, ou false + clé d'erreur.
function Ems.bagBody(src, target, modelIndex)
    local model = type(Config.BodyBag.models) == 'table' and Config.BodyBag.models[modelIndex] or nil
    if type(model) ~= 'string' then return false, 'error' end
    local pos = Bridge.GetCoords(target)
    if not pos or Ems.bagged[target] then return false, 'patient_bagged' end

    -- Réservé pendant la création (anti double housse).
    Ems.bagged[target] = PENDING
    local obj, netId = Ems.spawnObject(model, pos, 0.0)
    if Ems.bagged[target] ~= PENDING then -- patient parti entre-temps (nettoyé par onLeave)
        if obj then DeleteEntity(obj) end
        return false, 'error'
    end
    if not obj or not GetPlayerName(target) then
        Ems.bagged[target] = nil
        if obj then DeleteEntity(obj) end
        return false, 'error'
    end

    FreezeEntityPosition(obj, false)
    Ems.equipment[netId] = { kind = 'bodybag', owner = src, patient = target }
    Ems.setEquipState(netId)
    Ems.bagged[target] = netId
    Player(target).state:set('popEmsBagged', true, true)
    TriggerClientEvent('pop_ems:client:bodybag', target, netId)
    if Ems.closeCallOf(target) then Ems.broadcastCalls(nil) end
    Ems.ensureLoop()
    Ems.log('%s bagged %s (net %d)', src, target, netId)
    return true
end

--- Retire la housse d'un patient : prop supprimé, tables et statebag remis à nil.
--- sendEvent : pop_ems:client:bodybag(false) au patient (rend le ped visible).
function Ems.unbag(patient, sendEvent)
    local netId = Ems.bagged[patient]
    if not netId then return end
    Ems.bagged[patient] = nil
    if netId ~= PENDING then
        Ems.equipment[netId] = nil
        Ems.deleteObject(netId)
    end
    if GetPlayerName(patient) then
        Player(patient).state:set('popEmsBagged', nil, true)
        if sendEvent then TriggerClientEvent('pop_ems:client:bodybag', patient, false) end
    end
end

--- Boucle serveur (server/calls.lua) : housse retirée si le patient est parti, n'est plus à terre
--- (réapparition pop_death, export revive) ou si le prop a disparu.
-- NOTE: prop disparu ajouté à la SPEC : sinon le patient resterait invisible.
function Ems.checkBagged()
    for patient, netId in pairs(Ems.bagged) do
        if netId ~= PENDING then
            local obj = NetworkGetEntityFromNetworkId(netId)
            local exists = obj and obj ~= 0 and DoesEntityExist(obj)
            if not GetPlayerName(patient) or not Ems.isDead(patient) or not exists then
                Ems.unbag(patient, true)
            end
        end
    end
end

------------------------------------------------------------------------
-- Morgue
------------------------------------------------------------------------

-- Station (hôpital) la plus proche d'une position.
local function nearestStation(pos)
    local best, bestDist = Config.Stations[1], math.huge
    for _, st in ipairs(Config.Stations) do
        local d = #(vector3(st.bed.x, st.bed.y, st.bed.z) - pos)
        if d < bestDist then best, bestDist = st, d end
    end
    return best
end

-- Corps ensaché et à terre amené par src près de la morgue : patient, netId du siège éventuel.
local function findBody(src, morguePos)
    local maxDist = Config.Distances.admit
    for p, bagNet in pairs(Ems.bagged) do
        if bagNet ~= PENDING and GetPlayerName(p) and Ems.isDead(p) then
            local t = Ems.transported[p]
            if t and t.medic == src then
                local veh = Ems.getServiceEntity(t.vehicle)
                if veh and #(GetEntityCoords(veh) - morguePos) <= maxDist then return p, nil end
            end
            local seat = Ems.seated[p]
            if seat then
                local obj, e = Ems.equipEntity(seat)
                if obj and e.pusher == src and #(GetEntityCoords(obj) - morguePos) <= maxDist then return p, seat end
            end
        end
    end
    return nil
end

Callback.Register('pop_ems:morgue', function(src, morgueIndex)
    if not Ems.isOnDuty(src) then return false, 'not_on_duty' end
    local m = math.type(morgueIndex) == 'integer' and type(Config.Morgues) == 'table' and Config.Morgues[morgueIndex] or nil
    if not m or not m.coords then return false, 'error' end
    if not Bridge.IsNear(src, m.coords, Config.Distances.zone + 1.0) then return false, 'too_far' end

    local morguePos = vector3(m.coords.x, m.coords.y, m.coords.z)
    local p, seat = findBody(src, morguePos)
    if not p then return false, 'no_body' end

    -- 1. Transport ou siège libérés sans event (le patient se détache seul), brancard supprimé.
    if Ems.transported[p] then Ems.releaseTransport(p, false) end
    if seat then
        Ems.unseat(p, false)
        Ems.deleteEquipment(seat)
    end
    -- 2. Housse supprimée.
    Ems.unbag(p, false)
    if Ems.closeCallOf(p) then Ems.broadcastCalls(nil) end

    -- 3. Réapparition par pop_death, sinon secours pop_ems au lit de l'hôpital le plus proche.
    local done = false
    if GetResourceState('pop_death') == 'started' then
        local ok, res = pcall(function() return exports.pop_death:forceRespawn(p) end)
        done = ok and res == true
    end
    if not done then
        TriggerClientEvent('pop_ems:client:morgue', p, nearestStation(morguePos).bed)
    end

    -- 4. Notifications, event local, statut.
    Bridge.Notify(p, L('morgue_you'), 'info')
    Bridge.Notify(src, L('morgue_done'), 'success')
    TriggerEvent('pop_ems:morgue', p, src, morgueIndex)
    Ems.setStatus(src, 'available')
    Ems.log('%s dropped %s at morgue %d (pop_death: %s)', src, p, morgueIndex, tostring(done))
    return true
end)

------------------------------------------------------------------------
-- Export
------------------------------------------------------------------------

exports('isBagged', function(src)
    src = math.tointeger(tonumber(src))
    return src ~= nil and Ems.bagged[src] ~= nil
end)
