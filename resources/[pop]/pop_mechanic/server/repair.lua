-- luacheck: globals Mechanic
-- Réparation en 2 temps : startRepair (vérifie et note l'heure), finishRepair (durée minimale,
-- pièce retirée, valeur calculée puis envoyée aux clients). La santé n'est jamais lue chez le client.

local FIELD_CAPPED = { engine = true, body = true }

-- Réparations appliquées récemment : [netId:type:wheel] = GetGameTimer().
-- Évite qu'un second mécano consomme une pièce avant que les natives soient répliquées.
local recent = {}
local RECENT_MS = 5000

local function recentKey(netId, rtype, wheel)
    return ('%d:%s:%s'):format(netId, rtype, tostring(wheel))
end

local function recentlyDone(key)
    local t = recent[key]
    if t and GetGameTimer() - t < RECENT_MS then return true end
    recent[key] = nil
    return false
end

--- Valide type et roue. Renvoie wheel normalisée (nil hors pneu), ou false.
local function checkArgs(rtype, wheel)
    if type(rtype) ~= 'string' or not Mechanic.REPAIR_TYPES[rtype] or not Config.Repairs[rtype] then return false end
    if rtype == 'tyre' then
        if not Mechanic.IsInt(wheel, 0, 5) then return false end
        return true, wheel
    end
    return true, nil
end

--- Système compatible avec le véhicule (batterie : électrique ; réservoir : thermique).
local function fitsVehicle(state, rtype)
    if rtype == 'battery' then return state.electric end
    if rtype == 'tank' then return not state.electric end
    return true
end

--- Valeur après réparation (§9).
local function repairedValue(src, state, rtype)
    if FIELD_CAPPED[rtype] then
        if Mechanic.GarageAt(src) then return 1000 end
        return math.floor(math.max(state[rtype], Config.FieldRepairMax))
    end
    return 1000
end

--- Hors atelier, moteur / carrosserie déjà au plafond : il faut l'atelier.
local function needsWorkshop(src, state, rtype)
    return FIELD_CAPPED[rtype] and not Mechanic.GarageAt(src) and state[rtype] >= Config.FieldRepairMax
end

Callback.Register('pop_mechanic:startRepair', function(src, netId, rtype, wheel)
    if not Mechanic.CanWork(src) then return false, Mechanic.WorkError(src) end
    local valid
    valid, wheel = checkArgs(rtype, wheel)
    if not valid then return false, 'error' end
    local veh = Mechanic.GetVehicle(src, netId)
    if not veh then return false, 'no_vehicle' end
    if Mechanic.InVehicle(src) then return false, 'in_vehicle' end
    local prev = Mechanic.repairs[src]
    if prev and GetGameTimer() - prev.started <= prev.duration + 30000 then return false, 'busy' end

    local state = Mechanic.ReadVehicle(veh)
    if not fitsVehicle(state, rtype) then return false, 'error' end
    if not Mechanic.IsDamaged(state, rtype, wheel) or recentlyDone(recentKey(netId, rtype, wheel)) then
        return false, 'already_repaired'
    end
    if needsWorkshop(src, state, rtype) then return false, 'workshop_needed' end
    local r = Config.Repairs[rtype]
    if Config.RequireParts and not Bridge.HasItem(src, r.item, 1) then return false, 'missing_item' end

    local duration = math.max(0, math.floor(tonumber(r.duration) or 0))
    Mechanic.repairs[src] = { netId = netId, type = rtype, wheel = wheel, started = GetGameTimer(), duration = duration }
    return true, duration
end)

Callback.Register('pop_mechanic:finishRepair', function(src, netId, rtype, wheel)
    local job = Mechanic.repairs[src]
    Mechanic.repairs[src] = nil -- vidé dans tous les cas
    local now = GetGameTimer()
    for k, t in pairs(recent) do
        if now - t >= RECENT_MS then recent[k] = nil end
    end
    local valid
    valid, wheel = checkArgs(rtype, wheel)
    if not valid or not job or job.netId ~= netId or job.type ~= rtype or job.wheel ~= wheel then
        return false, 'error'
    end
    local elapsed = GetGameTimer() - job.started
    if elapsed < job.duration - 500 or elapsed > job.duration + 30000 then return false, 'error' end
    if not Mechanic.CanWork(src) then return false, Mechanic.WorkError(src) end
    local veh = Mechanic.GetVehicle(src, netId)
    if not veh then return false, 'vehicle_gone' end

    local state = Mechanic.ReadVehicle(veh)
    local key = recentKey(netId, rtype, wheel)
    if not fitsVehicle(state, rtype) then return false, 'error' end
    if not Mechanic.IsDamaged(state, rtype, wheel) or recentlyDone(key) then return false, 'already_repaired' end
    -- NOTE: revérifié ici (le véhicule a pu sortir de l'atelier) : aucune pièce consommée pour rien.
    if needsWorkshop(src, state, rtype) then return false, 'workshop_needed' end

    local r = Config.Repairs[rtype]
    if Config.RequireParts and not Bridge.RemoveItem(src, r.item, 1) then return false, 'missing_item' end

    local value = repairedValue(src, state, rtype)
    recent[key] = GetGameTimer()

    -- Propriétaire réseau (applique les natives) et mécano s'il est différent.
    local owner = NetworkGetEntityOwner(veh)
    if owner and owner > 0 then
        TriggerClientEvent('pop_mechanic:client:applyRepair', owner, netId, rtype, wheel, value)
    end
    if owner ~= src then
        TriggerClientEvent('pop_mechanic:client:applyRepair', src, netId, rtype, wheel, value)
    end

    Mechanic.Log('repair %s%s on %s by %s -> %d', rtype, wheel and (' ' .. wheel) or '', state.plate, src, value)
    return true, value
end)

Callback.Register('pop_mechanic:cancelRepair', function(src)
    Mechanic.repairs[src] = nil
    return true
end)
