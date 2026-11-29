-- pop_impound, serveur : état partagé et utilitaires (chargé en premier, voir fxmanifest).
-- Le serveur est seul juge : entités, plaques, propriétaires et prix sont toujours lus ici.

Impound = {
    plates     = {}, -- [plate] = true : plaques en fourrière (chargées depuis la base)
    busy       = {}, -- [plate] = src : verrou pendant un traitement asynchrone
    busyPlayer = {}, -- [src] = true
    pending    = {}, -- [src] = { action, vehNet, towNet, at } : geste en cours (begin -> finish)
    towing     = {}, -- [src] = { tow, veh, vehNet, towNet, plate, info } : remorquage en cours
    ready      = false,
}

local RES = GetCurrentResourceName()
local PERSIST = 'pop_vehiclepersistence'
local U32 = 4294967296

------------------------------------------------------------------------
-- Journal (Config.Debug) : actions sensibles uniquement
------------------------------------------------------------------------

function Impound.Log(msg, ...)
    if not Config.Debug then return end
    local ok, text = pcall(string.format, msg, ...)
    print(('[%s] %s'):format(RES, ok and text or msg))
end

------------------------------------------------------------------------
-- Valeurs
------------------------------------------------------------------------

--- Plaque normalisée : majuscules, sans espaces ('' si invalide).
function Impound.NormPlate(plate)
    if type(plate) ~= 'string' and type(plate) ~= 'number' then return '' end
    return (string.upper(tostring(plate)):gsub('%s+', ''))
end

--- Hash de modèle non signé (modèle % 2^32), entier, ou nil.
function Impound.Model(hash)
    hash = tonumber(hash)
    if not hash then return nil end
    return math.tointeger(math.floor(hash) % U32)
end

--- Montant formaté pour les textes (même format que le JS).
function Impound.Money(n)
    return Config.Currency .. tostring(math.floor(tonumber(n) or 0))
end

--- Copie profonde d'une table de données (JSON-compatible).
function Impound.Copy(t)
    if type(t) ~= 'table' then return {} end
    local ok, copy = pcall(function() return json.decode(json.encode(t)) end)
    return ok and type(copy) == 'table' and copy or {}
end

function Impound.DecodeJson(s)
    if type(s) == 'table' then return s end
    if type(s) ~= 'string' or s == '' then return nil end
    local ok, v = pcall(json.decode, s)
    return ok and type(v) == 'table' and v or nil
end

------------------------------------------------------------------------
-- Configuration
------------------------------------------------------------------------

local reasons = {}
for _, id in ipairs(Config.Reasons) do reasons[id] = true end

function Impound.ValidReason(id)
    return type(id) == 'string' and reasons[id] == true
end

function Impound.GetLot(id)
    if type(id) ~= 'string' then return nil end
    for _, lot in ipairs(Config.Lots) do
        if lot.id == id then return lot end
    end
    return nil
end

-- Modèles de dépanneuse : [hash non signé] = offset.
local towModels = {}
for model, offset in pairs(Config.Tow.Models) do
    local hash = type(model) == 'number' and model or GetHashKey(model)
    towModels[Impound.Model(hash)] = offset
end

function Impound.IsTowModel(entity)
    return towModels[Impound.Model(GetEntityModel(entity))] ~= nil
end

-- Durée de chaque geste (ms), pour le contrôle des 90 %.
Impound.Durations = {
    impound = Config.Impound.Duration,
    tow     = Config.Tow.LoadDuration,
    drop    = Config.Impound.DropDuration,
}

------------------------------------------------------------------------
-- Source des véhicules (lue à chaque appel, jamais en cache)
------------------------------------------------------------------------

function Impound.HasPersistence()
    return GetResourceState(PERSIST) == 'started'
end

--- 'persistence' | 'esx' | 'qbcore' | 'none'
function Impound.Source()
    local forced = Config.VehicleSource
    if forced and forced ~= 'auto' then return forced end
    if Impound.HasPersistence() then return 'persistence' end
    if Bridge.Framework == 'esx' then return 'esx' end
    if Bridge.Framework == 'qbcore' or Bridge.Framework == 'qbox' then return 'qbcore' end
    return 'none'
end

--- Appel protégé d'un export de pop_vehiclepersistence. Renvoie ok, résultat.
--- ok = false si la ressource ne tourne pas ou si l'export manque / échoue.
function Impound.Persist(fn, ...)
    if not Impound.HasPersistence() then return false end
    local args = table.pack(...)
    local ok, res = pcall(function()
        local e = exports[PERSIST]
        return e[fn](e, table.unpack(args, 1, args.n)) -- équivaut à exports.pop_vehiclepersistence:fn(...)
    end)
    if not ok then Impound.Log('persistence export %s failed: %s', fn, tostring(res)) end
    return ok, res
end

--- Identifiant propriétaire au format de pop_vehiclepersistence (license par défaut).
function Impound.PersistId(src)
    local ok, id = Impound.Persist('GetIdentifier', src)
    return ok and type(id) == 'string' and id or nil
end

--- Identifiant d'un joueur dans le format d'une origine ('persistence' ou framework).
function Impound.IdFor(origin, src)
    if not src then return nil end
    if origin == 'persistence' then return Impound.PersistId(src) end
    return Bridge.GetIdentifier(src)
end

--- Joueur en ligne dont l'identifiant (au format de origin) vaut ownerId, ou nil.
function Impound.FindOnline(origin, ownerId)
    if type(ownerId) ~= 'string' then return nil end
    for _, s in ipairs(Bridge.GetPlayers()) do
        if Impound.IdFor(origin, s) == ownerId then return tonumber(s) end
    end
    return nil
end

------------------------------------------------------------------------
-- Entités
------------------------------------------------------------------------

--- Entité véhicule valide depuis un netId client, ou nil.
function Impound.GetVehicle(netId)
    netId = tonumber(netId)
    if not netId then return nil end
    local ent = NetworkGetEntityFromNetworkId(math.floor(netId))
    if not ent or ent == 0 or not DoesEntityExist(ent) or GetEntityType(ent) ~= 2 then return nil end
    return ent
end

function Impound.PlateOf(veh)
    return Impound.NormPlate(GetVehicleNumberPlateText(veh))
end

--- Vrai si aucune place (-1 à 6) n'est occupée.
function Impound.IsEmpty(veh)
    for seat = -1, 6 do
        if GetPedInVehicleSeat(veh, seat) ~= 0 then return false end
    end
    return true
end

--- Épave : moteur <= -3900 ou carrosserie <= 0, seulement si un client possède l'entité
--- (sans propriétaire réseau, les valeurs de santé côté serveur ne sont pas fiables).
function Impound.IsWrecked(veh)
    if NetworkGetEntityOwner(veh) <= 0 then return false end
    return GetVehicleEngineHealth(veh) <= -3900.0 or GetVehicleBodyHealth(veh) <= 0.0
end

local function le(v, n)
    v = tonumber(v)
    return v ~= nil and v <= n
end

--- Données d'épave (véhicule absent du monde).
function Impound.IsWreckData(data)
    if type(data) ~= 'table' then return false end
    return le(data.engineHealth, -3900.0) or le(data.bodyHealth, 0.0) or le(data.health, 0.0)
end

function Impound.Delete(ent)
    if ent and ent ~= 0 and DoesEntityExist(ent) then DeleteEntity(ent) end
end

--- Un passage sur GetAllVehicles() : [plate] = entité (la première trouvée).
function Impound.WorldPlates()
    local out = {}
    for _, veh in ipairs(GetAllVehicles()) do
        if DoesEntityExist(veh) then
            local plate = Impound.PlateOf(veh)
            if plate ~= '' and not out[plate] then out[plate] = veh end
        end
    end
    return out
end

--- Toutes les entités qui portent la plaque.
function Impound.EntitiesWithPlate(plate)
    local out = {}
    for _, veh in ipairs(GetAllVehicles()) do
        if DoesEntityExist(veh) and Impound.PlateOf(veh) == plate then out[#out + 1] = veh end
    end
    return out
end

--- Plaque actuellement sur une dépanneuse (src du remorqueur, ou nil).
function Impound.TowedBy(plate)
    for s, t in pairs(Impound.towing) do
        if t.plate == plate then return s end
    end
    return nil
end

------------------------------------------------------------------------
-- Prix (entiers, Config.Prices uniquement)
------------------------------------------------------------------------

local function int(n) return math.max(0, math.floor(tonumber(n) or 0)) end

--- Jours pleins en fourrière et prix correspondant.
function Impound.ImpoundPrice(impoundedAt, now)
    local p = Config.Prices
    local days = math.max(0, math.floor(((now or os.time()) - (tonumber(impoundedAt) or 0)) / 86400))
    return int(p.Impound) + int(p.PerDay) * math.min(days, int(p.MaxDays)), days
end

function Impound.StatusPrice(status)
    if status == 'lost' then return int(Config.Prices.Lost) end
    if status == 'destroyed' then return int(Config.Prices.Destroyed) end
    return int(Config.Prices.Impound)
end

------------------------------------------------------------------------
-- Contrôles communs
------------------------------------------------------------------------

--- Joueur vivant, bon job, en service si demandé. Renvoie true ou false, clé.
function Impound.CheckJob(src)
    if Bridge.IsDead(src) then return false, 'error' end
    if not Bridge.HasJob(src, Config.Jobs) then return false, 'wrong_job' end
    if Config.RequireDuty then
        local job = Bridge.GetJob(src)
        if not job or not job.onDuty then return false, 'not_on_duty' end
    end
    return true
end

------------------------------------------------------------------------
-- Verrous : busy[plate] et busyPlayer[src], toujours libérés
------------------------------------------------------------------------

--- Exécute fn() sous verrou. Renvoie les résultats de fn, ou false, 'busy' / 'error'.
function Impound.WithLock(src, plate, fn)
    if (plate and Impound.busy[plate]) or (src and Impound.busyPlayer[src]) then return false, 'busy' end
    if plate then Impound.busy[plate] = src or true end
    if src then Impound.busyPlayer[src] = true end
    local res = table.pack(pcall(fn))
    if plate then Impound.busy[plate] = nil end
    if src then Impound.busyPlayer[src] = nil end
    if not res[1] then
        print(('[%s] error: %s'):format(RES, tostring(res[2])))
        return false, 'error'
    end
    return table.unpack(res, 2, res.n)
end

--- Libère tout ce qui appartient à un joueur (déconnexion, changement de personnage).
function Impound.ReleaseLocks(src)
    Impound.pending[src] = nil
    Impound.busyPlayer[src] = nil
    for plate, owner in pairs(Impound.busy) do
        if owner == src then Impound.busy[plate] = nil end
    end
end
