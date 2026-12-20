-- POP Police : seul fichier serveur qui connaît les tables des frameworks (personnages, véhicules, comptes société).
-- Requêtes préparées (?), LIMIT fixé par le serveur, motifs LIKE échappés. Standalone : tout est vide / nil.
-- À appeler depuis un thread (MySQL.*.await).

Db = {}

local FW = Bridge.Framework
local ESX = FW == 'esx'
local QB = FW == 'qbcore' or FW == 'qbox'

-- Échappe % _ \ pour LIKE.
local function like(q)
    return (tostring(q or ''):gsub('[%%_\\]', '\\%0'))
end

-- Limite entière bornée, choisie par le serveur (insérée dans la requête par format %d).
local function lim(n, max)
    n = math.floor(tonumber(n) or 10)
    if n < 1 then n = 1 end
    if n > (max or 50) then n = max or 50 end
    return n
end

local function decode(s)
    if type(s) == 'table' then return s end
    if type(s) ~= 'string' or s == '' then return nil end
    local ok, v = pcall(json.decode, s)
    return ok and v or nil
end

local function qbName(charinfo)
    local c = decode(charinfo)
    if type(c) ~= 'table' then return nil end
    return ('%s %s'):format(c.firstname or '', c.lastname or '')
end

local QB_NAME = "CONCAT(JSON_UNQUOTE(JSON_EXTRACT(charinfo,'$.firstname')),' ',JSON_UNQUOTE(JSON_EXTRACT(charinfo,'$.lastname')))"

--- { { id, name, dob } } : personnages dont le nom contient q (q déjà nettoyé, 2 car. min.).
function Db.SearchCitizens(q, limit)
    if type(q) ~= 'string' or #q < 2 then return {} end
    local p = '%' .. like(q) .. '%'
    local out = {}
    if ESX then
        local rows = MySQL.query.await(('SELECT identifier, firstname, lastname, dateofbirth FROM users WHERE CONCAT(firstname, \' \', lastname) LIKE ? LIMIT %d')
            :format(lim(limit)), { p }) or {}
        for _, r in ipairs(rows) do
            out[#out + 1] = { id = r.identifier, name = ('%s %s'):format(r.firstname or '', r.lastname or ''), dob = r.dateofbirth }
        end
    elseif QB then
        local rows = MySQL.query.await(('SELECT citizenid, charinfo FROM players WHERE %s LIKE ? LIMIT %d'):format(QB_NAME, lim(limit)), { p }) or {}
        for _, r in ipairs(rows) do
            local c = decode(r.charinfo) or {}
            out[#out + 1] = { id = r.citizenid, name = qbName(c) or '', dob = c.birthdate }
        end
    end
    return out
end

--- { name, dob, sex ('m'|'f'|nil), height (nil si absent), job } ou nil.
function Db.GetCitizen(id)
    if type(id) ~= 'string' or id == '' then return nil end
    if ESX then
        local u = MySQL.single.await('SELECT firstname, lastname, dateofbirth, sex, height, job FROM users WHERE identifier = ?', { id })
        if not u then return nil end
        local sex = type(u.sex) == 'string' and u.sex:sub(1, 1):lower() or nil
        if sex ~= 'm' and sex ~= 'f' then sex = nil end
        return { name = ('%s %s'):format(u.firstname or '', u.lastname or ''), dob = u.dateofbirth, sex = sex, height = tonumber(u.height), job = u.job }
    elseif QB then
        local u = MySQL.single.await('SELECT charinfo, job FROM players WHERE citizenid = ?', { id })
        if not u then return nil end
        local c = decode(u.charinfo) or {}
        local g = tonumber(c.gender)
        local job = decode(u.job)
        return {
            name = qbName(c) or '', dob = c.birthdate,
            sex = g == 0 and 'm' or g == 1 and 'f' or nil, height = nil,
            job = type(job) == 'table' and (job.label or job.name) or nil,
        }
    end
    return nil
end

--- Nom du personnage, ou nil s'il n'existe pas.
function Db.CitizenName(id)
    if type(id) ~= 'string' or id == '' then return nil end
    if ESX then
        local u = MySQL.single.await('SELECT firstname, lastname FROM users WHERE identifier = ?', { id })
        return u and ('%s %s'):format(u.firstname or '', u.lastname or '') or nil
    elseif QB then
        local u = MySQL.single.await('SELECT charinfo FROM players WHERE citizenid = ?', { id })
        return u and qbName(u.charinfo) or nil
    end
    return nil
end

--- { { plate } } : véhicules du personnage.
function Db.VehiclesOf(id, limit)
    if type(id) ~= 'string' or id == '' then return {} end
    local rows
    if ESX then
        rows = MySQL.query.await(('SELECT plate FROM owned_vehicles WHERE owner = ? LIMIT %d'):format(lim(limit)), { id })
    elseif QB then
        rows = MySQL.query.await(('SELECT plate FROM player_vehicles WHERE citizenid = ? LIMIT %d'):format(lim(limit)), { id })
    end
    local out = {}
    for _, r in ipairs(rows or {}) do out[#out + 1] = { plate = r.plate } end
    return out
end

--- { { plate, ownerId, ownerName, model } } : plaques contenant q.
function Db.SearchPlates(q, limit)
    if type(q) ~= 'string' or #q < 2 then return {} end
    local p = '%' .. like(q) .. '%'
    local out = {}
    if ESX then
        local rows = MySQL.query.await(([[SELECT v.plate, v.owner, v.vehicle, u.firstname, u.lastname FROM owned_vehicles v
            LEFT JOIN users u ON u.identifier = v.owner WHERE v.plate LIKE ? LIMIT %d]]):format(lim(limit)), { p }) or {}
        for _, r in ipairs(rows) do
            local veh = decode(r.vehicle)
            out[#out + 1] = {
                plate = r.plate, ownerId = r.owner,
                ownerName = r.firstname and ('%s %s'):format(r.firstname, r.lastname or '') or nil,
                model = type(veh) == 'table' and veh.model ~= nil and tostring(veh.model) or nil,
            }
        end
    elseif QB then
        local rows = MySQL.query.await(([[SELECT v.plate, v.citizenid, v.vehicle, p.charinfo FROM player_vehicles v
            LEFT JOIN players p ON p.citizenid = v.citizenid WHERE v.plate LIKE ? LIMIT %d]]):format(lim(limit)), { p }) or {}
        for _, r in ipairs(rows) do
            out[#out + 1] = {
                plate = r.plate, ownerId = r.citizenid, ownerName = qbName(r.charinfo),
                model = type(r.vehicle) == 'string' and r.vehicle or nil,
            }
        end
    end
    return out
end

--- Crédite le compte société du métier. Renvoie true si un système de compte a accepté.
function Db.AddSocietyMoney(job, amount)
    amount = math.floor(tonumber(amount) or 0)
    if type(job) ~= 'string' or job == '' or amount <= 0 then return false end
    local done = false
    if ESX then
        if GetResourceState('esx_addonaccount') ~= 'started' then return false end
        pcall(function()
            TriggerEvent('esx_addonaccount:getSharedAccount', 'society_' .. job, function(acc)
                if acc then acc.addMoney(amount) done = true end
            end)
        end)
    elseif FW == 'qbcore' then
        if GetResourceState('qb-banking') == 'started' then
            local ok, res = pcall(function() return exports['qb-banking']:AddMoney(job, amount) end)
            done = ok and res ~= false
        elseif GetResourceState('qb-management') == 'started' then
            local ok, res = pcall(function() return exports['qb-management']:AddMoney(job, amount) end)
            done = ok and res ~= false
        end
    elseif FW == 'qbox' then
        if GetResourceState('Renewed-Banking') == 'started' then
            local ok, res = pcall(function() return exports['Renewed-Banking']:addAccountMoney(job, amount) end)
            done = ok and res ~= false
        end
    end
    return done
end

-- Alias demandé par la SPEC (§11.2).
Bridge.AddSocietyMoney = Db.AddSocietyMoney

-- NOTE: la SPEC (§11.1) demande d'ajouter Bridge.OnJobChange dans le gabarit puis de le recopier.
-- bridge/server.lua doit rester une copie exacte du gabarit (que ce lot ne modifie pas) : la fonction
-- est donc définie ici, sans toucher au fichier copié. À déplacer dans templates/pop_base/bridge/server.lua.
if not Bridge.OnJobChange then
    local jobHandlers = {}

    --- cb(src, job) à chaque changement de métier (job au format commun, relu par Bridge.GetJob).
    function Bridge.OnJobChange(cb)
        jobHandlers[#jobHandlers + 1] = cb
    end

    local function fire(src)
        src = tonumber(src)
        if not src then return end
        local job = Bridge.GetJob(src)
        for _, cb in ipairs(jobHandlers) do
            local ok, err = pcall(cb, src, job)
            if not ok then print(('[%s] OnJobChange: %s'):format(GetCurrentResourceName(), tostring(err))) end
        end
    end

    if ESX then
        AddEventHandler('esx:setJob', function(playerId) fire(playerId) end)
    elseif QB then
        AddEventHandler('QBCore:Server:OnJobUpdate', function(src) fire(src) end)
    end
end
