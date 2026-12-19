-- POP Police : actions de terrain, côté serveur. Le serveur est seul juge : métier, distance,
-- montants (Config.Fines), durée de prison, travaux, objets.

local ESX = exports['es_extended']:getSharedObject()

local LAW = {}
for _, j in ipairs(Config.LawJobs) do LAW[j] = true end
local FINES = {}
for _, f in ipairs(Config.Fines) do FINES[f.id] = f end

local jailed = {}      -- [src] = { id = identifier, seconds, reason, officer, lastTask }
local objects = {}     -- [netId] = { owner = src, kind }
local objectCount = {} -- [src] = n
local lastAct = {}     -- [src] = GetGameTimer() anti-spam

local function notify(src, msg, kind)
    TriggerClientEvent('pop_police:act:notify', src, msg, kind or 'info')
end

local function isLaw(src)
    local x = ESX.GetPlayerFromId(src)
    return x and x.job and LAW[x.job.name] == true, x
end

local function near(a, b, dist)
    local pa, pb = GetPlayerPed(a), GetPlayerPed(b)
    if pa == 0 or pb == 0 then return false end
    return #(GetEntityCoords(pa) - GetEntityCoords(pb)) <= (dist or Config.ActionDistance)
end

-- Vérifie l'agent, la cible et la distance ; renvoie (officer xPlayer, target xPlayer) ou nil.
local function check(src, target)
    target = tonumber(target)
    if not target or target == src or not GetPlayerName(target) then return nil end
    local now = GetGameTimer()
    if lastAct[src] and now - lastAct[src] < 800 then return nil end
    lastAct[src] = now
    local ok, officer = isLaw(src)
    if not ok then return nil end
    if not near(src, target) then notify(src, 'La personne est trop loin.', 'error') return nil end
    local xTarget = ESX.GetPlayerFromId(target)
    if not xTarget then return nil end
    return officer, xTarget, target
end

local function fullName(x)
    local first, last = x.get and x.get('firstName'), x.get and x.get('lastName')
    if first and last then return first .. ' ' .. last end
    return x.getName and x.getName() or GetPlayerName(x.source)
end

------------------------------------------------------------------------
-- Base de données
------------------------------------------------------------------------


------------------------------------------------------------------------
-- Identité
------------------------------------------------------------------------
RegisterNetEvent('pop_police:act:identity', function(target)
    local src = source
    local officer, x = check(src, target)
    if not officer then return end
    local row = MySQL.single.await('SELECT firstname, lastname, dateofbirth, sex, height FROM users WHERE identifier = ?', { x.identifier }) or {}
    local fines = MySQL.scalar.await('SELECT COUNT(*) FROM pop_police_fines WHERE identifier = ? AND paid = 0', { x.identifier }) or 0
    TriggerClientEvent('pop_police:act:identityResult', src, {
        name = (row.firstname and row.lastname) and (row.firstname .. ' ' .. row.lastname) or fullName(x),
        dob = row.dateofbirth, sex = row.sex, height = row.height,
        job = x.job and x.job.label or nil, unpaid = fines, id = x.source,
    })
end)

------------------------------------------------------------------------
-- Amendes
------------------------------------------------------------------------
RegisterNetEvent('pop_police:act:fineOpen', function(target)
    local src = source
    local officer, x, tid = check(src, target)
    if not officer then return end
    TriggerClientEvent('pop_police:act:fineForm', src, { target = tid, name = fullName(x), fines = Config.Fines, max = Config.FineMaxLines })
end)

RegisterNetEvent('pop_police:act:fine', function(target, ids, note)
    local src = source
    local officer, x = check(src, target)
    if not officer or type(ids) ~= 'table' then return end
    local total, lines, seen = 0, {}, {}
    for _, id in ipairs(ids) do
        local f = type(id) == 'string' and FINES[id]
        if f and not seen[id] then
            seen[id] = true
            total = total + f.amount
            lines[#lines + 1] = f.label
        end
        if #lines >= Config.FineMaxLines then break end
    end
    if total <= 0 then return end
    note = type(note) == 'string' and note:sub(1, 200) or nil

    local paid = false
    local bank = x.getAccount and x.getAccount('bank')
    if bank and bank.money >= total then
        x.removeAccountMoney('bank', total, 'Amende police')
        paid = true
        TriggerEvent('esx_addonaccount:getSharedAccount', Config.FineSociety, function(acc)
            if acc then acc.addMoney(total) end
        end)
    end
    MySQL.insert('INSERT INTO pop_police_fines (identifier, name, officer, offenses, amount, paid, note) VALUES (?, ?, ?, ?, ?, ?, ?)',
        { x.identifier, fullName(x), fullName(officer), json.encode(lines), total, paid and 1 or 0, note })

    notify(src, ('Amende de %d $ %s.'):format(total, paid and 'payée' or 'enregistrée (solde insuffisant, elle reste due)'), 'success')
    TriggerClientEvent('pop_police:act:fineReceived', x.source, { total = total, lines = lines, paid = paid, officer = fullName(officer) })
end)

------------------------------------------------------------------------
-- Éthylotest
------------------------------------------------------------------------
RegisterNetEvent('pop_police:act:breath', function(target)
    local src = source
    local officer, x, tid = check(src, target)
    if not officer then return end
    local rate = tonumber(Player(tid).state.alcohol) or 0.0
    rate = math.max(0.0, math.min(rate, 4.0))
    TriggerClientEvent('pop_police:act:breathResult', src, { name = fullName(x), rate = rate, limit = Config.Breathalyzer.limit })
    notify(tid, 'Un agent te fait souffler dans un éthylotest.', 'info')
end)

------------------------------------------------------------------------
-- Prison
------------------------------------------------------------------------
local function saveJail(src)
    local j = jailed[src]
    if not j then return end
    if j.seconds > 0 then
        MySQL.update('INSERT INTO pop_police_jail (identifier, seconds, reason, officer) VALUES (?, ?, ?, ?) ON DUPLICATE KEY UPDATE seconds = VALUES(seconds)',
            { j.id, j.seconds, j.reason, j.officer })
    else
        MySQL.update('DELETE FROM pop_police_jail WHERE identifier = ?', { j.id })
    end
end

local function startJail(src, identifier, seconds, reason, officerName)
    jailed[src] = { id = identifier, seconds = seconds, reason = reason, officer = officerName, lastTask = 0 }
    Player(src).state:set('jailed', true, true)
    saveJail(src)
    TriggerClientEvent('pop_police:jail:start', src, { seconds = seconds, reason = reason, officer = officerName })
end

local function release(src)
    local j = jailed[src]
    if not j then return end
    j.seconds = 0
    saveJail(src)
    jailed[src] = nil
    Player(src).state:set('jailed', false, true)
    TriggerClientEvent('pop_police:jail:release', src)
end

RegisterNetEvent('pop_police:act:jail', function(target, minutes, reason)
    local src = source
    local officer, x, tid = check(src, target)
    if not officer then return end
    minutes = math.floor(tonumber(minutes) or 0)
    if minutes < 1 or minutes > Config.Jail.maxMinutes then notify(src, 'Durée invalide.', 'error') return end
    if jailed[tid] then notify(src, 'Cette personne est déjà en prison.', 'error') return end
    reason = type(reason) == 'string' and reason:sub(1, 200) or ''
    startJail(tid, x.identifier, minutes * 60, reason, fullName(officer))
    notify(src, ('%s est envoyé(e) en prison pour %d min.'):format(fullName(x), minutes), 'success')
end)

-- Travaux : le serveur vérifie la position et le délai, puis retire le temps prévu.
RegisterNetEvent('pop_police:jail:task', function(index)
    local src = source
    local j = jailed[src]
    local t = Config.Jail.tasks[tonumber(index) or 0]
    if not j or not t then return end
    local now = os.time()
    if now - (j.lastTask or 0) < Config.Jail.taskCooldown then return end
    local ped = GetPlayerPed(src)
    if ped == 0 or #(GetEntityCoords(ped) - t.coords) > 4.0 then return end
    j.lastTask = now
    j.seconds = math.max(0, j.seconds - t.seconds)
    TriggerClientEvent('pop_police:jail:update', src, j.seconds)
    if j.seconds <= 0 then release(src) else saveJail(src) end
end)

-- Le temps ne passe que pour les joueurs connectés.
CreateThread(function()
    local tick = 0
    while true do
        Wait(10000)
        tick = tick + 1
        for src, j in pairs(jailed) do
            if GetPlayerName(src) then
                j.seconds = j.seconds - 10
                if j.seconds <= 0 then
                    release(src)
                else
                    TriggerClientEvent('pop_police:jail:update', src, j.seconds)
                    if tick % 6 == 0 then saveJail(src) end
                end
            else
                jailed[src] = nil
            end
        end
    end
end)

-- Reprise de la peine à la connexion.
AddEventHandler('esx:playerLoaded', function(src, xPlayer)
    if not xPlayer then return end
    local row = MySQL.single.await('SELECT seconds, reason, officer FROM pop_police_jail WHERE identifier = ?', { xPlayer.identifier })
    if row and row.seconds > 0 then
        SetTimeout(4000, function() startJail(src, xPlayer.identifier, row.seconds, row.reason, row.officer) end)
    end
end)

AddEventHandler('playerDropped', function()
    local src = source
    if jailed[src] then saveJail(src) jailed[src] = nil end
    lastAct[src] = nil
    for netId, o in pairs(objects) do
        if o.owner == src then
            local ent = NetworkGetEntityFromNetworkId(netId)
            if ent ~= 0 and DoesEntityExist(ent) then DeleteEntity(ent) end
            objects[netId] = nil
        end
    end
    objectCount[src] = nil
end)

-- Admin : libérer quelqu'un (/unjail ID). Droit ACE pop.admin.
RegisterCommand('unjail', function(src, args)
    if src ~= 0 and not IsPlayerAceAllowed(src, 'pop.admin') then return end
    local id = tonumber(args[1])
    if id and jailed[id] then release(id) end
end, false)

------------------------------------------------------------------------
-- Objets (cônes, barrières, herses)
------------------------------------------------------------------------
local OBJ = {}
for _, o in ipairs(Config.Objects) do OBJ[o.id] = o end

RegisterNetEvent('pop_police:obj:place', function(kind, coords, heading)
    local src = source
    local o = OBJ[kind]
    if not o or not isLaw(src) or type(coords) ~= 'vector3' and type(coords) ~= 'table' then return end
    coords = vector3(tonumber(coords.x) or 0, tonumber(coords.y) or 0, tonumber(coords.z) or 0)
    local ped = GetPlayerPed(src)
    if ped == 0 or #(GetEntityCoords(ped) - coords) > 5.0 then return end
    if (objectCount[src] or 0) >= Config.ObjectsMax then notify(src, 'Tu as déjà posé trop d’objets.', 'error') return end
    local ent = CreateObjectNoOffset(GetHashKey(o.model), coords.x, coords.y, coords.z, true, true, false)
    local timeout = GetGameTimer() + 2000
    while not DoesEntityExist(ent) and GetGameTimer() < timeout do Wait(0) end
    if not DoesEntityExist(ent) then return end
    SetEntityHeading(ent, (tonumber(heading) or 0.0) + 0.0)
    FreezeEntityPosition(ent, true)
    local netId = NetworkGetNetworkIdFromEntity(ent)
    Entity(ent).state:set('popPoliceObject', kind, true)
    objects[netId] = { owner = src, kind = kind }
    objectCount[src] = (objectCount[src] or 0) + 1
end)

RegisterNetEvent('pop_police:obj:remove', function(netId)
    local src = source
    netId = tonumber(netId)
    local o = netId and objects[netId]
    if not o or not isLaw(src) then return end
    local ent = NetworkGetEntityFromNetworkId(netId)
    if ent == 0 or not DoesEntityExist(ent) then objects[netId] = nil return end
    local ped = GetPlayerPed(src)
    if #(GetEntityCoords(ped) - GetEntityCoords(ent)) > 4.0 then return end
    DeleteEntity(ent)
    objects[netId] = nil
    objectCount[o.owner] = math.max(0, (objectCount[o.owner] or 1) - 1)
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for src in pairs(jailed) do saveJail(src) end
    for netId in pairs(objects) do
        local ent = NetworkGetEntityFromNetworkId(netId)
        if ent ~= 0 and DoesEntityExist(ent) then DeleteEntity(ent) end
    end
end)

------------------------------------------------------------------------
-- Base de données (en fin de fichier : startJail doit exister)
------------------------------------------------------------------------
MySQL.ready(function()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS pop_police_jail (
        identifier VARCHAR(64) NOT NULL PRIMARY KEY,
        seconds INT NOT NULL,
        reason VARCHAR(200) NULL,
        officer VARCHAR(100) NULL,
        updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
    )]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS pop_police_fines (
        id INT AUTO_INCREMENT PRIMARY KEY,
        identifier VARCHAR(64) NOT NULL,
        name VARCHAR(100) NULL,
        officer VARCHAR(100) NULL,
        offenses TEXT NULL,
        amount INT NOT NULL,
        paid TINYINT(1) NOT NULL DEFAULT 0,
        note VARCHAR(200) NULL,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        INDEX (identifier)
    )]])
    -- Redémarrage de la ressource : on reprend les peines des joueurs déjà connectés.
    for _, x in pairs(ESX.GetExtendedPlayers()) do
        local row = MySQL.single.await('SELECT seconds, reason, officer FROM pop_police_jail WHERE identifier = ?', { x.identifier })
        if row and row.seconds > 0 then startJail(x.source, x.identifier, row.seconds, row.reason, row.officer) end
    end
end)
