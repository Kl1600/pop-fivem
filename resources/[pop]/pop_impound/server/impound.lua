-- pop_impound, serveur : gestes begin / finish, déchargement (untow), enlèvement (Impound.TakeVehicle),
-- export ImpoundVehicle, avis au propriétaire, déconnexions et arrêt.

local Impound = Impound
local pending, towing = Impound.pending, Impound.towing
local RES = GetCurrentResourceName()

local ACTIONS = { impound = true, tow = true, drop = true }
local TOWABLE = { automobile = true, bike = true, quadbike = true, amphibious_automobile = true }
local PENDING_TTL = 60000 -- ms

local function notify(src, key, kind, ...)
    Bridge.Notify(src, L(key, ...), kind)
end

local function toVec3(c)
    return vector3(c.x + 0.0, c.y + 0.0, c.z + 0.0)
end

-- Lot dont la zone de dépôt est la plus proche de pos.
local function nearestDropLot(pos)
    local best, bestDist
    for _, lot in ipairs(Config.Lots) do
        if lot.drop and lot.drop.coords then
            local d = #(pos - toVec3(lot.drop.coords))
            if not bestDist or d < bestDist then best, bestDist = lot, d end
        end
    end
    return best, bestDist
end

------------------------------------------------------------------------
-- Fin d'un remorquage : remise sous suivi de la persistance (Restore)
------------------------------------------------------------------------

--- claimer : joueur qui détient l'entité (nil s'il est parti). pos / heading : position à enregistrer.
function Impound.EndTow(src, claimer, pos, heading)
    local t = towing[src]
    if not t then return end
    towing[src] = nil
    local info = t.info
    if not (info and info.origin == 'persistence' and info.ownerId) then return end
    local data = Impound.Copy(info.props)
    if DoesEntityExist(t.veh) then
        pos = pos or GetEntityCoords(t.veh)
        heading = heading or GetEntityHeading(t.veh)
    end
    if pos then data.x, data.y, data.z = pos.x, pos.y, pos.z end
    if heading then data.heading = heading end
    -- Persistance redémarrée entre-temps : Restore échoue (pcall), le véhicule reste dans le monde sans suivi.
    Impound.Persist('Restore', t.plate, info.ownerId, data, claimer)
end

------------------------------------------------------------------------
-- Contrôles d'une action (refaits en entier par finish)
------------------------------------------------------------------------

local function checkDrop(src, veh, plate)
    local t = towing[src]
    if not t or t.veh ~= veh or not DoesEntityExist(t.tow) or GetEntityAttachedTo(veh) ~= t.tow then
        return false, 'not_towing'
    end
    local towPos = GetEntityCoords(t.tow)
    local lot = nearestDropLot(towPos)
    if not lot then return false, 'drop_too_far' end
    local center, radius = toVec3(lot.drop.coords), tonumber(lot.drop.radius) or 8.0
    if #(towPos - center) > radius or not Bridge.IsNear(src, center, radius + 5.0) then
        return false, 'drop_too_far'
    end
    if not Impound.IsEmpty(veh) then return false, 'vehicle_occupied' end
    return true, nil, { veh = veh, tow = t.tow, plate = plate, lot = lot }
end

local function checkTow(src, veh, plate, towNet)
    local cur = towing[src]
    if cur then
        if DoesEntityExist(cur.veh) and DoesEntityExist(cur.tow) and GetEntityAttachedTo(cur.veh) == cur.tow then
            return false, 'already_towing'
        end
        Impound.EndTow(src, src) -- remorquage fantôme (entité disparue ou attache ratée)
    end
    local tow = Impound.GetVehicle(towNet)
    if not tow or not Impound.IsTowModel(tow) then return false, 'no_tow_truck' end
    if tow == veh then return false, 'cannot_tow' end
    if #(GetEntityCoords(tow) - GetEntityCoords(veh)) > Config.Tow.MaxDistance then return false, 'no_tow_truck' end
    if GetPedInVehicleSeat(tow, -1) ~= 0 then return false, 'vehicle_occupied' end
    -- NOTE: une dépanneuse ne porte qu'un véhicule à la fois (non précisé par le SPEC, choix le plus sûr).
    for s, t in pairs(towing) do
        if s ~= src and t.tow == tow then return false, 'busy' end
    end
    local ok, vtype = pcall(GetVehicleType, veh)
    if not ok or not TOWABLE[vtype] then return false, 'cannot_tow' end
    return true, nil, { veh = veh, tow = tow, plate = plate }
end

--- Renvoie true, nil, ctx ou false, clé.
local function checkAction(src, action, vehNet, towNet)
    local okJob, err = Impound.CheckJob(src)
    if not okJob then return false, err end
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false, 'error' end
    -- NOTE: joueur dans un véhicule : pas de clé dédiée dans le SPEC, on renvoie 'error'.
    if GetVehiclePedIsIn(ped, false) ~= 0 then return false, 'error' end

    local veh = Impound.GetVehicle(vehNet)
    if not veh then return false, 'error' end
    local plate = Impound.PlateOf(veh)
    if plate == '' then return false, 'error' end

    if action == 'drop' then return checkDrop(src, veh, plate) end

    if not Bridge.IsNear(src, GetEntityCoords(veh), Config.Impound.Distance) then return false, 'too_far' end
    if not Impound.IsEmpty(veh) then return false, 'vehicle_occupied' end
    -- NOTE: véhicule attaché, déjà remorqué ou dépanneuse : 'cannot_tow' aussi pour l'enlèvement sur place.
    if GetEntityAttachedTo(veh) ~= 0 or Impound.TowedBy(plate) or Impound.IsTowModel(veh) then
        return false, 'cannot_tow'
    end
    if action == 'impound' then return true, nil, { veh = veh, plate = plate } end
    return checkTow(src, veh, plate, towNet)
end

------------------------------------------------------------------------
-- Enlèvement (fonction unique : finish 'impound' / 'drop' et export ImpoundVehicle)
-- opts = { reward = bool, tow = entrée de towing, towSrc = remorqueur }
------------------------------------------------------------------------

function Impound.TakeVehicle(veh, reasonId, officerSrc, opts)
    opts = opts or {}
    local plate = Impound.PlateOf(veh)
    local pos = GetEntityCoords(veh) -- lu avant la suppression, pour l'avis
    local vehNet = NetworkGetNetworkIdFromEntity(veh)
    local tow = opts.tow and opts.tow.veh == veh and opts.tow or nil
    local info
    if tow then info = tow.info else info = Impound.GetInfo(plate, veh) end

    local function endTow()
        if not tow then return end
        towing[opts.towSrc] = nil
        TriggerClientEvent('pop_impound:client:forceDetach', opts.towSrc, vehNet)
    end

    -- Copie en trop d'un véhicule déjà en fourrière.
    if Impound.plates[plate] then
        Impound.Delete(veh)
        endTow()
        return false, 'already_impounded'
    end

    -- Sans propriétaire ou véhicule de garage d'entreprise : simple suppression.
    if not info or not info.ownerId or Impound.IsEnterprisePlate(plate) then
        Impound.Persist('Forget', plate)
        Impound.Delete(veh)
        endTow()
        if officerSrc then notify(officerSrc, 'removed', 'success') end
        Impound.Log('removed %s (no owner) by %s', plate, tostring(officerSrc))
        TriggerEvent('pop_impound:server:impounded', plate, nil, reasonId, officerSrc)
        return true
    end

    local model = info.model or Impound.Model(GetEntityModel(veh))
    local officer = officerSrc and Bridge.GetName(officerSrc) or nil
    if type(officer) == 'string' then officer = officer:sub(1, 100) else officer = nil end
    -- Prime : versée à la SORTIE (release), seulement si le propriétaire paie. On garde ici l'agent qui y a droit :
    -- véhicule avec propriétaire, jamais le sien, jamais via l'export.
    local officerId = nil
    if officerSrc and opts.reward then
        officerId = Impound.IdFor(info.origin, officerSrc)
        if officerId == info.ownerId then officerId = nil end
    end
    local ok, id = pcall(MySQL.insert.await,
        'INSERT INTO pop_impound (plate, owner_id, origin, model, props, reason, officer, officer_id, impounded_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
        { plate, info.ownerId, info.origin, model, json.encode(info.props or {}), reasonId, officer, officerId, os.time() })
    if not ok or not id then
        Impound.Log('insert failed for %s: %s', plate, tostring(id))
        return false, 'error'
    end

    Impound.plates[plate] = true
    if info.origin == 'persistence' then
        Impound.Persist('Forget', plate)
    else
        Impound.SetFrameworkState(info.origin, plate, true)
    end
    Impound.Delete(veh)
    endTow()

    -- Avis papier au propriétaire connecté.
    local ownerSrc = Impound.FindOnline(info.origin, info.ownerId)
    if ownerSrc then
        TriggerClientEvent('pop_impound:client:notice', ownerSrc, {
            plate = Impound.DisplayPlate(info.props, plate), model = model, reason = reasonId,
            coords = { x = pos.x, y = pos.y, z = pos.z },
            price = math.floor(tonumber(Config.Prices.Impound) or 0),
            perDay = math.floor(tonumber(Config.Prices.PerDay) or 0),
        })
    end

    if officerSrc then notify(officerSrc, 'impounded', 'success', Impound.DisplayPlate(info.props, plate)) end
    Impound.Log('impounded %s (owner %s, %s, reason %s) by %s', plate, info.ownerId, info.origin, reasonId, tostring(officerSrc))
    TriggerEvent('pop_impound:server:impounded', plate, info.ownerId, reasonId, officerSrc)
    return true
end

------------------------------------------------------------------------
-- Callbacks
------------------------------------------------------------------------

Callback.Register('pop_impound:begin', function(src, action, vehNetId, towNetId)
    if not Bridge.GetPlayer(src) then return false, 'error' end
    if not Impound.ready then return false, 'busy' end
    if type(action) ~= 'string' or not ACTIONS[action] or type(vehNetId) ~= 'number' then return false, 'error' end
    if action == 'tow' and type(towNetId) ~= 'number' then return false, 'no_tow_truck' end
    if Impound.busyPlayer[src] then return false, 'busy' end
    local ok, err = checkAction(src, action, vehNetId, towNetId)
    if not ok then return false, err end
    pending[src] = { action = action, vehNet = vehNetId, towNet = action == 'tow' and towNetId or nil, at = GetGameTimer() }
    return true
end)

Callback.Register('pop_impound:finish', function(src, reasonId)
    local p = pending[src]
    pending[src] = nil
    if not p or not Bridge.GetPlayer(src) then return false, 'error' end
    local elapsed = GetGameTimer() - p.at
    if elapsed > PENDING_TTL or elapsed < (Impound.Durations[p.action] or 0) * 0.9 then return false, 'error' end
    if p.action ~= 'tow' and not Impound.ValidReason(reasonId) then return false, 'invalid_reason' end

    local ok, err, ctx = checkAction(src, p.action, p.vehNet, p.towNet)
    if not ok then return false, err end

    return Impound.WithLock(src, ctx.plate, function()
        if p.action == 'tow' then
            local info = Impound.GetInfo(ctx.plate, ctx.veh)
            -- Contrôles refaits après l'attente SQL.
            if not DoesEntityExist(ctx.veh) or towing[src] or Impound.TowedBy(ctx.plate) then return false, 'cannot_tow' end
            -- La boucle spatiale de la persistance ne doit pas faire disparaître le véhicule sur le plateau.
            -- keepRow : la ligne reste en base, le véhicule n'est pas perdu si le serveur s'arrête pendant le remorquage.
            if info and info.origin == 'persistence' then Impound.Persist('Forget', ctx.plate, true, true) end
            towing[src] = { tow = ctx.tow, veh = ctx.veh, vehNet = p.vehNet, towNet = p.towNet, plate = ctx.plate, info = info }
            Impound.Log('%s loaded %s on tow truck', src, ctx.plate)
            return true
        elseif p.action == 'impound' then
            return Impound.TakeVehicle(ctx.veh, reasonId, src, { reward = true })
        end
        return Impound.TakeVehicle(ctx.veh, reasonId, src, { reward = true, tow = towing[src], towSrc = src })
    end)
end)

Callback.Register('pop_impound:untow', function(src)
    if not Bridge.GetPlayer(src) then return false, 'error' end
    local t = towing[src]
    if not t then return false, 'not_towing' end
    if Impound.busyPlayer[src] or Impound.busy[t.plate] then return false, 'busy' end
    if DoesEntityExist(t.tow) then
        if not Bridge.IsNear(src, GetEntityCoords(t.tow), Config.Tow.MaxDistance) then return false, 'too_far' end
        -- Position enregistrée : 8 m derrière la dépanneuse, là où le client pose le véhicule.
        local pos, heading = GetEntityCoords(t.tow), GetEntityHeading(t.tow)
        local r = math.rad(heading)
        Impound.EndTow(src, src, vector3(pos.x + 8.0 * math.sin(r), pos.y - 8.0 * math.cos(r), pos.z), heading)
    else
        Impound.EndTow(src, src)
    end
    Impound.Log('%s unloaded %s', src, t.plate)
    return true
end)

------------------------------------------------------------------------
-- Export serveur (pop_police, etc.) : pas de job, pas de geste, pas de prime. À appeler dans un thread.
------------------------------------------------------------------------

exports('ImpoundVehicle', function(vehNetId, reasonId, officerSrc)
    if not Impound.ready then return false, 'busy' end
    officerSrc = tonumber(officerSrc)
    if officerSrc and not GetPlayerName(officerSrc) then officerSrc = nil end
    local veh = Impound.GetVehicle(vehNetId)
    if not veh then return false, 'error' end
    if not Impound.ValidReason(reasonId) then return false, 'invalid_reason' end
    if not Impound.IsEmpty(veh) then return false, 'vehicle_occupied' end
    local plate = Impound.PlateOf(veh)
    if plate == '' then return false, 'error' end
    local towSrc = Impound.TowedBy(plate)
    return Impound.WithLock(nil, plate, function()
        return Impound.TakeVehicle(veh, reasonId, officerSrc, {
            reward = false, tow = towSrc and towing[towSrc] or nil, towSrc = towSrc,
        })
    end)
end)

------------------------------------------------------------------------
-- Déconnexion, changement de personnage, arrêt
------------------------------------------------------------------------

local function onLeave(src)
    src = tonumber(src)
    if not src then return end
    Impound.ReleaseLocks(src)
    if towing[src] then Impound.EndTow(src, nil) end
end

Bridge.OnPlayerDropped(onLeave)
Bridge.OnPlayerUnloaded(onLeave)

AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    for s in pairs(towing) do Impound.EndTow(s, nil) end
end)
