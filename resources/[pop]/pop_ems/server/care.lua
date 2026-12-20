-- pop_ems : soins sur un joueur. Chaque action = begin (contrôles, chrono serveur) → finish (re-contrôles, effet).
-- v2 : begin(targetId, action, entityNetId). entityNetId = véhicule (load), équipement (stretcher,
-- wheelchair) ou index du modèle de housse (bodybag) ; mémorisé dans Ems.actions[src].entity.

local ACTIONS = {
    diagnose = true, bandage = true, kit = true, revive = true, load = true,
    stretcher = true, wheelchair = true, bodybag = true,
}

-- Actions dont le 3e paramètre est obligatoire (entier).
local NEEDS_ENTITY = { load = true, stretcher = true, wheelchair = true, bodybag = true }

-- Fonctionnalité v2 activée dans la config.
local FEATURE = {
    stretcher  = function() return Config.Stretcher and Config.Stretcher.enabled == true end,
    wheelchair = function() return Config.Wheelchair and Config.Wheelchair.enabled == true end,
    bodybag    = function() return Config.BodyBag and Config.BodyBag.enabled == true end,
}

-- Objet exigé par action (clé de Config.Items) ; consumed = retiré au finish.
local ITEMS = {
    bandage = { key = 'bandage', consumed = true },
    kit     = { key = 'kit', consumed = true },
    revive  = { key = 'defib', consumed = false },
}

local PARTS = { 'head', 'torso', 'leftArm', 'rightArm', 'leftLeg', 'rightLeg' }

local function duration(action)
    return math.floor(tonumber(Config.Durations[action]) or 0)
end

-- Action périmée (abandonnée par le client) : au-delà de durée + 30 s.
local function isStale(a)
    return GetGameTimer() - a.started > duration(a.action) + 30000
end

local function itemFor(action)
    local def = ITEMS[action]
    if not def then return nil, false end
    -- Inventaire 'none' ou standalone sans inventaire réel : aucun objet exigé ni retiré.
    if not Ems.ItemsRequired() then return nil, false end
    local name = Config.Items[def.key]
    if not name then return nil, false end -- false dans la config : aucun objet exigé
    return name, def.consumed
end

local function injury(target)
    local st = Player(target).state.popEmsInjury
    return type(st) == 'table' and st or {}
end

-- Brancard ou fauteuil libre et proche du patient. Renvoie true, ou false + clé.
local function checkEquipment(kind, netId, tpos)
    local obj, e = Ems.equipEntity(netId, kind)
    if not obj then return false, 'no_equipment' end
    if e.patient then return false, 'equip_in_use' end
    if #(GetEntityCoords(obj) - tpos) > Config.Distances.interact + 1.0 then return false, 'too_far' end
    return true
end

--- Contrôles communs à begin et finish (distance, état du patient, objet, véhicule, équipement).
--- Renvoie true, ou false + clé de locale (+ argument éventuel).
local function check(src, target, action, entity)
    if FEATURE[action] and not FEATURE[action]() then return false, 'error' end

    local tpos = Bridge.GetCoords(target)
    if not tpos or not Bridge.IsNear(src, tpos, Config.Distances.interact) then return false, 'too_far' end

    local dead = Ems.isDead(target)
    local bagged = Ems.bagged[target] ~= nil
    local seated = Ems.seated[target]
    local transported = Ems.transported[target] ~= nil

    -- Un corps ensaché ne se soigne pas et ne se réanime pas : il va à la morgue.
    if bagged and (action == 'bandage' or action == 'kit' or action == 'revive') then
        return false, 'patient_bagged'
    end

    if action == 'kit' and dead then return false, 'patient_dead' end
    -- Bandage et kit : seulement si la santé (serveur) n'est pas au max ou si le patient saigne.
    if (action == 'bandage' or action == 'kit') and not Ems.needsCare(target) then
        return false, 'patient_healthy'
    end
    if (action == 'revive' or action == 'load' or action == 'stretcher' or action == 'bodybag') and not dead then
        return false, 'patient_not_dead'
    end
    if action == 'revive' and Config.Injuries.enabled and injury(target).bleeding == true then
        return false, 'patient_bleeding'
    end

    if action == 'load' then
        if transported then return false, 'patient_busy' end
        -- Au sol, ou sur un brancard (pas dans un fauteuil).
        if seated then
            local e = Ems.equipment[seated]
            if not e or e.kind ~= 'stretcher' then return false, 'patient_busy' end
        end
        local veh = Ems.getServiceEntity(entity)
        if not veh or not Ems.isServiceVehicle(entity) then return false, 'no_vehicle' end
        if not Bridge.IsNear(src, GetEntityCoords(veh), Config.Distances.vehicle) then return false, 'no_vehicle' end
        if Ems.patientInVehicle(entity) or Entity(veh).state.popEmsPatient ~= nil then
            return false, 'patient_busy'
        end
    elseif action == 'stretcher' then
        if transported or seated then return false, 'patient_busy' end
        local ok, err = checkEquipment('stretcher', entity, tpos)
        if not ok then return false, err end
    elseif action == 'wheelchair' then
        if dead then return false, 'patient_dead' end
        if transported or seated or bagged then return false, 'patient_busy' end
        local ok, err = checkEquipment('wheelchair', entity, tpos)
        if not ok then return false, err end
    elseif action == 'bodybag' then
        if bagged then return false, 'patient_bagged' end
        if transported or seated then return false, 'patient_busy' end
        if math.type(entity) ~= 'integer' or type(Config.BodyBag.models[entity]) ~= 'string' then
            return false, 'error'
        end
    end

    local item = itemFor(action)
    if item and not Bridge.HasItem(src, item, 1) then return false, 'missing_item', item end
    return true
end

-- Vrai si un autre secouriste traite déjà cette cible.
local function targetBusy(src, target)
    for medic, a in pairs(Ems.actions) do
        if medic ~= src and a.target == target then
            if isStale(a) then
                Ems.actions[medic] = nil
            else
                return true
            end
        end
    end
    return false
end

-- Secondes restantes de cooldown (0 si libre).
local function cooldownLeft(src)
    local last = Ems.lastAction[src]
    if not last then return 0 end
    local left = Config.ActionCooldown * 1000 - (GetGameTimer() - last)
    return left > 0 and math.ceil(left / 1000) or 0
end

------------------------------------------------------------------------
-- Diagnostic (lu côté serveur)
------------------------------------------------------------------------

-- after (optionnel) : état attendu juste après un soin, que le client du patient applique de
-- façon asynchrone ({ dead, hp, bleeding, limp, healed }).
local function diagnose(target, after)
    after = after or {}
    local dead = Ems.isDead(target)
    if after.dead ~= nil then dead = after.dead end
    local health = 0
    local hp, maxHp = Ems.pedHealth(target)
    if hp and after.hp then hp = math.min(after.hp, maxHp) end
    if not dead and hp then
        health = math.floor((hp - 100) / (maxHp - 100) * 100 + 0.5)
        health = math.max(0, math.min(100, health))
    end

    local inj = injury(target)
    local bleeding, limp = inj.bleeding == true, inj.limp == true
    if after.bleeding ~= nil then bleeding = after.bleeding end
    if after.limp ~= nil then limp = after.limp end
    local result = {
        dead = dead, health = health, bleeding = bleeding, limp = limp,
        bagged = Ems.bagged[target] ~= nil,
    }

    -- Zones de pop_medexam (statebag client) : nombres bornés, rien d'autre n'est renvoyé.
    if GetResourceState('pop_medexam') == 'started' then
        local med = Player(target).state.medInjuries
        if type(med) == 'table' then
            local parts = {}
            for _, p in ipairs(PARTS) do
                local v = after.healed and 100 or tonumber(med[p]) or 100
                parts[p] = math.max(0, math.min(100, math.floor(v)))
            end
            result.parts = parts
        end
    end
    return result
end

------------------------------------------------------------------------
-- Réanimation (partagée avec l'export)
------------------------------------------------------------------------

local function revive(target, medic)
    if Ems.transported[target] then Ems.releaseTransport(target, false) end -- le client se détache seul
    -- v2 : brancard libéré sans event (le patient vivant se détache seul) ; housse retirée tout de
    -- suite (export revive) plutôt qu'au prochain passage de la boucle.
    local seat = Ems.seated[target]
    if seat and Ems.equipment[seat] and Ems.equipment[seat].kind == 'stretcher' then Ems.unseat(target, false) end
    if Ems.bagged[target] then Ems.unbag(target, true) end
    TriggerClientEvent('pop_ems:client:revived', target, Config.ReviveHealth)
    if Ems.closeCallOf(target) then Ems.broadcastCalls(nil) end
    TriggerEvent('pop_ems:revived', target, medic)
end

------------------------------------------------------------------------
-- Callbacks
------------------------------------------------------------------------

Callback.Register('pop_ems:begin', function(src, targetId, action, entityNetId)
    if type(action) ~= 'string' or not ACTIONS[action] then return false, 'error' end
    if math.type(targetId) ~= 'integer' or not GetPlayerName(targetId) then return false, 'error' end
    if NEEDS_ENTITY[action] and math.type(entityNetId) ~= 'integer' then
        return false, action == 'load' and 'no_vehicle' or 'error'
    end
    if not Ems.isOnDuty(src) then return false, 'not_on_duty' end
    if targetId == src then return false, 'patient_self' end

    local current = Ems.actions[src]
    if current then
        if isStale(current) then Ems.actions[src] = nil else return false, 'busy' end
    end
    local left = cooldownLeft(src)
    if left > 0 then return false, 'cooldown', left end -- NOTE: 3e valeur = secondes pour L('cooldown', s)
    if targetBusy(src, targetId) then return false, 'patient_busy' end

    local entity = NEEDS_ENTITY[action] and entityNetId or nil
    local ok, err, arg = check(src, targetId, action, entity)
    if not ok then return false, err, arg end

    Ems.actions[src] = { target = targetId, action = action, started = GetGameTimer(), entity = entity }
    return true, duration(action)
end)

Callback.Register('pop_ems:finish', function(src, targetId, action)
    if not Ems.isOnDuty(src) then return false, 'not_on_duty' end
    local a = Ems.actions[src]
    if not a or a.target ~= targetId or a.action ~= action then return false, 'error' end

    -- Une seule tentative par begin : l'action est effacée quoi qu'il arrive.
    Ems.actions[src] = nil
    local elapsed = GetGameTimer() - a.started
    local dur = duration(action)
    if elapsed < dur - 500 or elapsed > dur + 30000 then
        Ems.log('finish %s refused for %s (elapsed %d ms)', action, src, elapsed)
        return false, 'error'
    end
    if not GetPlayerName(targetId) then return false, 'error' end
    if cooldownLeft(src) > 0 then return false, 'cooldown', cooldownLeft(src) end

    local ok, err, arg = check(src, targetId, action, a.entity)
    if not ok then return false, err, arg end

    -- Objet consommé : l'action échoue si le retrait échoue.
    local item, consumed = itemFor(action)
    if item and consumed and not Bridge.RemoveItem(src, item, 1) then return false, 'missing_item', item end

    local result
    if action == 'diagnose' then
        result = diagnose(targetId)
    elseif action == 'bandage' then
        TriggerClientEvent('pop_ems:client:treated', targetId, 'bandage')
        Ems.bill(targetId, src, 'bandage')
        local hp = Ems.pedHealth(targetId)
        result = diagnose(targetId, { hp = hp and hp + (tonumber(Config.BandageHealth) or 0), bleeding = false })
    elseif action == 'kit' then
        TriggerClientEvent('pop_ems:client:treated', targetId, 'kit')
        if GetResourceState('pop_medexam') == 'started' then
            TriggerClientEvent('pop_medexam:treated', targetId)
        end
        Ems.bill(targetId, src, 'kit')
        result = diagnose(targetId, { hp = math.huge, bleeding = false, limp = false, healed = true })
    elseif action == 'revive' then
        revive(targetId, src)
        Ems.bill(targetId, src, 'revive')
        result = diagnose(targetId, { dead = false, hp = tonumber(Config.ReviveHealth) or 150, bleeding = false, limp = false })
    elseif action == 'load' then
        -- v2 : depuis un brancard, le brancard est rangé avec le patient.
        local seat = Ems.seated[targetId]
        if seat then
            Ems.unseat(targetId, false)
            Ems.deleteEquipment(seat)
        end
        local netId = a.entity
        local veh = Ems.getServiceEntity(netId)
        Ems.transported[targetId] = { vehicle = netId, medic = src }
        Entity(veh).state:set('popEmsPatient', targetId, true)
        Player(targetId).state:set('popEmsTransport', netId, true)
        TriggerClientEvent('pop_ems:client:attach', targetId, netId)
        Ems.ensureLoop()
    elseif action == 'stretcher' or action == 'wheelchair' then
        Ems.seat(targetId, a.entity)
        result = diagnose(targetId)
    elseif action == 'bodybag' then
        local done, bagErr = Ems.bagBody(src, targetId, a.entity)
        if not done then return false, bagErr or 'error' end
    end

    Ems.lastAction[src] = GetGameTimer()
    Ems.log('%s did %s on %s', src, action, targetId)
    return true, result
end)

------------------------------------------------------------------------
-- Export : réanimation forcée (scripts serveur uniquement, ex. admin)
------------------------------------------------------------------------

exports('revive', function(src)
    src = math.tointeger(tonumber(src))
    if not src or not GetPlayerName(src) then return false end
    revive(src, nil)
    Ems.log('%s revived by export', src)
    return true
end)
