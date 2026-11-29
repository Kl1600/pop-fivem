-- pop_impound, serveur : adaptateurs des sources de véhicules (persistence / esx / qbcore / none).
-- SQL « framework direct » (owned_vehicles, player_vehicles, persistent_vehicles, enterprise_garage_vehicles) :
-- chaque requête est dans un pcall, une table ou une colonne absente donne une source vide.

local Impound = Impound

-- Requête protégée : renvoie le résultat, ou nil en cas d'erreur (table / colonne absente).
local function safe(fn, query, params)
    local ok, res = pcall(fn, query, params or {})
    if not ok then
        Impound.Log('sql skipped (%s): %s', query:sub(1, 48), tostring(res))
        return nil
    end
    return res
end

-- Plaque d'affichage : celle des données si elle correspond (ESX garde parfois des espaces), sinon la normalisée.
local function displayPlate(props, plate)
    local p = type(props) == 'table' and props.plate
    if type(p) == 'string' and Impound.NormPlate(p) == plate then return p end
    return plate
end
Impound.DisplayPlate = displayPlate

------------------------------------------------------------------------
-- Garage d'entreprise (pop_enterprisegarage) : jamais de ligne, jamais dans la liste
------------------------------------------------------------------------

function Impound.IsEnterprisePlate(plate)
    local n = safe(MySQL.scalar.await, 'SELECT COUNT(*) FROM enterprise_garage_vehicles WHERE plate = ?', { plate })
    return (tonumber(n) or 0) > 0
end

local function enterprisePlates()
    local set = {}
    local rows = safe(MySQL.query.await, 'SELECT plate FROM enterprise_garage_vehicles')
    for _, row in ipairs(rows or {}) do set[Impound.NormPlate(row.plate)] = true end
    return set
end

------------------------------------------------------------------------
-- Infos d'un véhicule : { ownerId, origin, model, props, lastSeen } ou nil (sans propriétaire)
------------------------------------------------------------------------

local function infoFromPersistence(plate, entModel)
    local ok, v = Impound.Persist('GetVehicle', plate)
    if ok then
        if type(v) ~= 'table' or type(v.owner) ~= 'string' then return nil end
        local data = type(v.data) == 'table' and v.data or {}
        return { ownerId = v.owner, origin = 'persistence', model = Impound.Model(data.model) or entModel,
                 props = data, lastSeen = tonumber(v.lastSeen) or 0 }
    end
    -- NOTE: export GetVehicle absent (ancienne pop_vehiclepersistence) : repli sur la ligne en base.
    local row = safe(MySQL.single.await,
        'SELECT owner_id, vehicle_data, last_seen FROM persistent_vehicles WHERE plate = ? LIMIT 1', { plate })
    if not row or type(row.owner_id) ~= 'string' or row.owner_id == '' then return nil end
    local data = Impound.DecodeJson(row.vehicle_data) or {}
    return { ownerId = row.owner_id, origin = 'persistence', model = Impound.Model(data.model) or entModel,
             props = data, lastSeen = tonumber(row.last_seen) or 0 }
end

local function infoFromEsx(plate, entModel)
    local row = safe(MySQL.single.await,
        "SELECT owner, vehicle FROM owned_vehicles WHERE REPLACE(UPPER(plate), ' ', '') = ? LIMIT 1", { plate })
    if not row or type(row.owner) ~= 'string' or row.owner == '' then return nil end
    local props = Impound.DecodeJson(row.vehicle) or {}
    return { ownerId = row.owner, origin = 'esx', model = Impound.Model(props.model) or entModel, props = props, lastSeen = 0 }
end

local function qbModel(props, row)
    return Impound.Model(props.model) or Impound.Model(row.hash)
        or (type(row.vehicle) == 'string' and Impound.Model(GetHashKey(row.vehicle))) or nil
end

local function infoFromQb(plate, entModel)
    local row = safe(MySQL.single.await,
        "SELECT citizenid, vehicle, hash, mods FROM player_vehicles WHERE REPLACE(UPPER(plate), ' ', '') = ? LIMIT 1", { plate })
    if not row or type(row.citizenid) ~= 'string' or row.citizenid == '' then return nil end
    local props = Impound.DecodeJson(row.mods) or {}
    return { ownerId = row.citizenid, origin = 'qbcore', model = qbModel(props, row) or entModel, props = props, lastSeen = 0 }
end

--- veh (facultatif) : entité, pour le modèle de repli.
function Impound.GetInfo(plate, veh)
    local entModel = veh and DoesEntityExist(veh) and Impound.Model(GetEntityModel(veh)) or nil
    local kind = Impound.Source()
    if kind == 'persistence' then
        local info = infoFromPersistence(plate, entModel)
        if info then return info end
        -- Véhicule du framework jamais suivi par la persistance : on le garde quand même (ligne + avis).
        if Bridge.Framework == 'esx' then return infoFromEsx(plate, entModel) end
        if Bridge.Framework == 'qbcore' or Bridge.Framework == 'qbox' then return infoFromQb(plate, entModel) end
        return nil
    end
    if kind == 'esx' then return infoFromEsx(plate, entModel) end
    if kind == 'qbcore' then return infoFromQb(plate, entModel) end
    return nil
end

------------------------------------------------------------------------
-- État côté framework (stored / state)
------------------------------------------------------------------------

--- impounded = true à l'enlèvement, false à la sortie.
function Impound.SetFrameworkState(origin, plate, impounded)
    if origin == 'esx' then
        safe(MySQL.update.await, "UPDATE owned_vehicles SET stored = 0 WHERE REPLACE(UPPER(plate), ' ', '') = ?", { plate })
    elseif origin == 'qbcore' then
        safe(MySQL.update.await, "UPDATE player_vehicles SET state = ? WHERE REPLACE(UPPER(plate), ' ', '') = ?",
            { impounded and 2 or 0, plate })
    end
end

------------------------------------------------------------------------
-- Liste des véhicules récupérables d'un joueur (logique unique : liste et sortie)
-- Élément interne : { plate, display, model, status, reason, days, price, id, ownerId, origin,
--                     props, impoundedAt, officer, entity }
------------------------------------------------------------------------

local function listImpounded(out, seen, ids, onlyPlate, world, now)
    if not ids[1] then return end
    local query = 'SELECT id, plate, owner_id, origin, model, props, reason, officer, officer_id, impounded_at FROM pop_impound WHERE owner_id IN (?, ?)'
    local params = { ids[1], ids[2] or ids[1] }
    if onlyPlate then
        query = query .. ' AND plate = ?'
        params[3] = onlyPlate
    end
    for _, row in ipairs(safe(MySQL.query.await, query, params) or {}) do
        local plate = Impound.NormPlate(row.plate)
        local model = Impound.Model(row.model)
        if plate ~= '' and model and not seen[plate] then
            seen[plate] = true
            local price, days = Impound.ImpoundPrice(row.impounded_at, now)
            local props = Impound.DecodeJson(row.props) or {}
            out[#out + 1] = {
                plate = plate, display = displayPlate(props, plate), model = model, status = 'impounded',
                reason = row.reason, days = days, price = price, id = row.id, ownerId = row.owner_id,
                origin = row.origin, props = props, impoundedAt = tonumber(row.impounded_at) or now,
                officer = row.officer, officerId = row.officer_id, entity = world[plate],
            }
        end
    end
end

-- Plaques ignorées : déjà listées, en fourrière, en remorquage ou au garage d'entreprise.
local function skip(plate, seen, enterprise, onlyPlate)
    return plate == '' or seen[plate] or Impound.plates[plate] or Impound.TowedBy(plate) ~= nil
        or enterprise[plate] or (onlyPlate ~= nil and plate ~= onlyPlate)
end

local function listPersistence(out, seen, pId, onlyPlate, world, now)
    local rows = safe(MySQL.query.await,
        'SELECT plate, vehicle_data, last_seen FROM persistent_vehicles WHERE owner_id = ?', { pId })
    if not rows or #rows == 0 then return end
    local enterprise = enterprisePlates()
    local lostAfter = (tonumber(Config.LostDelay) or 30) * 60
    for _, row in ipairs(rows) do
        local plate = Impound.NormPlate(row.plate)
        if not skip(plate, seen, enterprise, onlyPlate) then
            local data, lastSeen, claimed
            local ok, v = Impound.Persist('GetVehicle', plate)
            if ok then
                -- Mémoire de la persistance (plus récente) ; nil = plus suivie ou oubliée.
                if type(v) == 'table' and v.owner == pId then
                    data, lastSeen, claimed = v.data, tonumber(v.lastSeen) or 0, v.claimed == true
                end
            else
                -- NOTE: export GetVehicle absent : repli sur la ligne en base (pas d'info « détenu »).
                data, lastSeen, claimed = Impound.DecodeJson(row.vehicle_data), tonumber(row.last_seen) or 0, false
            end
            if type(data) == 'table' then
                local ent, status = world[plate], nil
                if ent then
                    if Impound.IsWrecked(ent) then status = 'destroyed' end
                elseif Impound.IsWreckData(data) then
                    status = 'destroyed'
                elseif not claimed and now - lastSeen >= lostAfter then
                    status = 'lost'
                end
                local model = Impound.Model(data.model)
                if status and model then
                    seen[plate] = true
                    out[#out + 1] = {
                        plate = plate, display = displayPlate(data, plate), model = model, status = status,
                        price = Impound.StatusPrice(status), ownerId = pId, origin = 'persistence',
                        props = data, entity = ent,
                    }
                end
            end
        end
    end
end

local FRAMEWORK_QUERIES = {
    esx = 'SELECT plate, vehicle FROM owned_vehicles WHERE owner = ? AND stored = 0',
    qbcore = 'SELECT plate, vehicle, hash, mods FROM player_vehicles WHERE citizenid = ? AND state = 0',
}

local function listFramework(out, seen, kind, fwId, onlyPlate, world)
    local rows = safe(MySQL.query.await, FRAMEWORK_QUERIES[kind], { fwId })
    if not rows or #rows == 0 then return end
    local enterprise = enterprisePlates()
    for _, row in ipairs(rows) do
        local plate = Impound.NormPlate(row.plate)
        -- Absent du monde = perdu (pas de date ni d'état d'épave côté framework).
        if not skip(plate, seen, enterprise, onlyPlate) and not world[plate] then
            local props, model
            if kind == 'esx' then
                props = Impound.DecodeJson(row.vehicle) or {}
                model = Impound.Model(props.model)
            else
                props = Impound.DecodeJson(row.mods) or {}
                model = qbModel(props, row)
            end
            if model then
                seen[plate] = true
                out[#out + 1] = {
                    plate = plate, display = displayPlate(props, plate), model = model, status = 'lost',
                    price = Impound.StatusPrice('lost'), ownerId = fwId, origin = kind, props = props,
                }
            end
        end
    end
end

--- Véhicules récupérables par src (onlyPlate : seulement cette plaque). Renvoie la liste, et world.
function Impound.ListOwned(src, onlyPlate)
    local out, seen = {}, {}
    local kind = Impound.Source()
    if kind == 'none' then return out, {} end
    local now = os.time()
    local world = Impound.WorldPlates()
    local fwId = Bridge.GetIdentifier(src)
    local pId = kind == 'persistence' and Impound.PersistId(src) or nil

    -- Deux formats d'identifiant différents (license / identifier du framework) : pas de collision.
    local ids = {}
    if pId then ids[#ids + 1] = pId end
    if fwId and fwId ~= pId then ids[#ids + 1] = fwId end
    listImpounded(out, seen, ids, onlyPlate, world, now)

    if kind == 'persistence' then
        if pId then listPersistence(out, seen, pId, onlyPlate, world, now) end
    elseif fwId and FRAMEWORK_QUERIES[kind] then
        listFramework(out, seen, kind, fwId, onlyPlate, world)
    end
    return out, world
end

--- Élément envoyé au client (affichage seulement : le prix est recalculé à la sortie).
function Impound.Public(e)
    return { plate = e.plate, model = e.model, status = e.status, reason = e.reason, days = e.days, price = e.price }
end
