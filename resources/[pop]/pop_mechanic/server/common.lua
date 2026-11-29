-- luacheck: globals Mechanic
-- Fonctions communes du serveur : droits, cooldowns, lecture du véhicule, garages, société.
-- Le serveur est seul juge : rien de ce qui vient du client n'est cru sans vérification.

Mechanic = {
    duty      = {}, -- [src] = garageIndex | true
    quotes    = {}, -- [quoteId] = { id, mechanic, netId, plate, lines = { [lineId] = line }, list, expires, billed }
    invoices  = {}, -- [invoiceId] = { id, quoteId, mechanic, target, plate, lines, total, expires }
    repairs   = {}, -- [src] = { netId, type, wheel, started, duration }
    cooldowns = {}, -- [src] = { [action] = os.time() }
}

local RES = GetCurrentResourceName()

-- Types de réparation acceptés (liste blanche).
Mechanic.REPAIR_TYPES = { engine = true, body = true, tyre = true, tank = true, battery = true }

-- Hash des modèles électriques, normalisés en non signé (GetHashKey / GetEntityModel peuvent différer de signe).
local function u32(h) return (tonumber(h) or 0) & 0xFFFFFFFF end
local ELECTRIC = {}
for _, name in ipairs(Config.ElectricModels or {}) do ELECTRIC[u32(GetHashKey(name))] = true end

--- Log console (Config.Debug) des actions sensibles.
function Mechanic.Log(fmt, ...)
    if Config.Debug then print(('[%s] ' .. fmt):format(RES, ...)) end
end

--- Entier compris entre lo et hi (bornes incluses).
function Mechanic.IsInt(v, lo, hi)
    return math.type(v) == 'integer' and v >= lo and v <= hi
end

------------------------------------------------------------------------
-- Droits
------------------------------------------------------------------------

function Mechanic.IsMechanic(src)
    return Bridge.HasJob(src, Config.Job) or IsPlayerAceAllowed(src, 'pop.mechanic')
end

--- En service : sans le job, le service est retiré (changement de job détecté au prochain appel).
-- NOTE: le bridge serveur n'a pas d'event « changement de job » : on vérifie le job à chaque accès.
function Mechanic.OnDuty(src)
    if not Config.Duty then return Mechanic.IsMechanic(src) end
    if Mechanic.duty[src] == nil then return false end
    if not Mechanic.IsMechanic(src) then
        Mechanic.duty[src] = nil
        Mechanic.repairs[src] = nil
        TriggerClientEvent('pop_mechanic:client:setDuty', src, false)
        return false
    end
    return true
end

function Mechanic.CanWork(src)
    return Mechanic.IsMechanic(src) and Mechanic.OnDuty(src) and not Bridge.IsDead(src)
end

--- Clé de locale expliquant pourquoi CanWork a échoué.
function Mechanic.WorkError(src)
    if not Mechanic.IsMechanic(src) then return 'wrong_job' end
    if not Mechanic.OnDuty(src) then return 'not_on_duty' end
    -- NOTE: mort ou à terre : pas de clé dédiée dans le SPEC, message générique.
    return 'error'
end

--- true si autorisé (et note l'heure), sinon false + secondes restantes.
function Mechanic.Cooldown(src, action, seconds)
    local now = os.time()
    local list = Mechanic.cooldowns[src]
    if not list then
        list = {}
        Mechanic.cooldowns[src] = list
    end
    local last = list[action]
    if last and now - last < seconds then
        return false, seconds - (now - last)
    end
    list[action] = now
    return true
end

------------------------------------------------------------------------
-- Véhicule (natives serveur OneSync)
------------------------------------------------------------------------

--- Entité du véhicule si netId est valide et le véhicule à portée du joueur (positions serveur), sinon nil.
function Mechanic.GetVehicle(src, netId)
    if math.type(netId) ~= 'integer' or netId <= 0 then return nil end
    local veh = NetworkGetEntityFromNetworkId(netId)
    if not veh or veh == 0 or not DoesEntityExist(veh) or GetEntityType(veh) ~= 2 then return nil end
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil end
    if #(GetEntityCoords(ped) - GetEntityCoords(veh)) > Config.Distance.vehicle then return nil end
    return veh
end

--- Vrai si le joueur est assis dans un véhicule.
function Mechanic.InVehicle(src)
    local ped = GetPlayerPed(src)
    return ped ~= 0 and GetVehiclePedIsIn(ped, false) ~= 0
end

local function clamp(v)
    v = tonumber(v) or 0
    if v ~= v then v = 0 end
    return math.max(0, math.min(1000, v))
end

--- État réel du véhicule, lu côté serveur.
function Mechanic.ReadVehicle(veh)
    local tyres = {}
    for i = 0, 5 do
        if IsVehicleTyreBurst(veh, i, false) then tyres[#tyres + 1] = i end
    end
    local plate = GetVehicleNumberPlateText(veh) or ''
    return {
        engine = clamp(GetVehicleEngineHealth(veh)),
        body = clamp(GetVehicleBodyHealth(veh)),
        tank = clamp(GetVehiclePetrolTankHealth(veh)),
        tyres = tyres,
        electric = ELECTRIC[u32(GetEntityModel(veh))] == true,
        bike = GetVehicleType(veh) == 'bike',
        plate = plate:match('^%s*(.-)%s*$'),
    }
end

function Mechanic.Status(value)
    if value >= Config.Thresholds.repair then return 'ok' end
    if value < Config.Thresholds.critical then return 'critical' end
    return 'worn'
end

--- Vrai si le système (ou la roue) a besoin d'une réparation.
function Mechanic.IsDamaged(state, rtype, wheel)
    if rtype == 'tyre' then
        for _, i in ipairs(state.tyres) do
            if i == wheel then return true end
        end
        return false
    end
    local value = (rtype == 'battery') and state.tank or state[rtype]
    return value ~= nil and value < Config.Thresholds.repair
end

------------------------------------------------------------------------
-- Garages
------------------------------------------------------------------------

--- Index du garage (atelier) où se trouve le joueur, sinon nil.
function Mechanic.GarageAt(src)
    local pos = Bridge.GetCoords(src)
    if not pos then return nil end
    for i, g in ipairs(Config.Garages) do
        if #(pos - g.center) <= g.radius then return i end
    end
    return nil
end

------------------------------------------------------------------------
-- Devis
------------------------------------------------------------------------

--- Supprime les devis expirés.
function Mechanic.PurgeQuotes()
    local now = os.time()
    for id, q in pairs(Mechanic.quotes) do
        if q.expires <= now then Mechanic.quotes[id] = nil end
    end
end

--- Devis actif du mécano (un seul), ou nil.
function Mechanic.QuoteOf(src)
    for _, q in pairs(Mechanic.quotes) do
        if q.mechanic == src and q.expires > os.time() then return q end
    end
    return nil
end

------------------------------------------------------------------------
-- Société
------------------------------------------------------------------------

local function firstJob()
    for k, v in pairs(Config.Job) do
        if type(k) == 'string' then return k end
        if type(v) == 'string' then return v end
    end
    return 'mechanic'
end

-- Hors bridge : comptes société non couverts par Bridge (à remonter au Chef 1)
function Mechanic.DepositSociety(amount)
    amount = math.floor(tonumber(amount) or 0)
    if amount <= 0 then return true end
    local job = firstJob()
    local ok = false

    local function started(name) return GetResourceState(name) == 'started' end

    if Bridge.Framework == 'esx' and started('esx_addonaccount') then
        pcall(function()
            TriggerEvent('esx_addonaccount:getSharedAccount', Config.Billing.societyAccount, function(acc)
                if acc then
                    acc.addMoney(amount)
                    ok = true
                end
            end)
        end)
    end
    if not ok and started('Renewed-Banking') then
        local s, res = pcall(function() return exports['Renewed-Banking']:addAccountMoney(job, amount) end)
        ok = s and res ~= false
    end
    if not ok and started('qb-banking') then
        local s, res = pcall(function() return exports['qb-banking']:AddMoney(job, amount, 'pop_mechanic') end)
        ok = s and res ~= false
    end
    if not ok and started('qb-management') then
        local s, res = pcall(function() return exports['qb-management']:AddMoney(job, amount) end)
        ok = s and res ~= false
    end
    Mechanic.Log('society deposit %d -> %s', amount, ok and 'ok' or 'failed')
    return ok
end
