-- pop_ems : état partagé du serveur et helpers communs.
-- Le serveur est seul juge : job, service, distance, objets, argent et durée des actions.

Ems = {}

Ems.duty        = {}  -- [src] = stationIndex
Ems.vehicles    = {}  -- [src] = netId
Ems.calls       = {}  -- [id] = { id, patient, coords, time, status, medic, medicName }
Ems.actions     = {}  -- [src] = { target, action, started, entity }
Ems.transported = {}  -- [patient] = { vehicle = netId, medic = src }
Ems.lastAction  = {}  -- [src] = GetGameTimer() du dernier finish réussi
Ems.lastBill    = {}  -- [patient] = os.time() de la dernière facture payée (Config.BillCooldown)

-- v2
Ems.equipment = {}  -- [netId] = { kind, owner = src, pusher = src|nil, patient = src|nil, stock = id|nil }
Ems.equipOf   = {}  -- [src] = { roll = netId|nil, bag = netId|nil }   -- roll = brancard OU fauteuil
Ems.seated    = {}  -- [patient] = netId de l'équipement
Ems.bagged    = {}  -- [patient] = netId du prop de housse (Ems.BAG_PENDING pendant la création)
Ems.bagStock  = {}  -- [identifier] = { stock = { bandage = n, kit = n, defib = n }, refilled = os.time() }
Ems.status    = {}  -- [src] = 'available' | 'busy' | 'break'
Ems.spawning  = {}  -- [src] = true pendant la création d'un équipement (anti double appel)
Ems.BAG_PENDING = -1

local RES = GetCurrentResourceName()

--- Log console, seulement si Config.Debug.
function Ems.log(msg, ...)
    if Config.Debug then print(('[%s] ' .. msg):format(RES, ...)) end
end

--- Vrai si le joueur est connecté.
function Ems.isOnline(src)
    src = math.tointeger(tonumber(src))
    return src ~= nil and src > 0 and GetPlayerName(src) ~= nil
end

------------------------------------------------------------------------
-- Véhicules de service
------------------------------------------------------------------------

-- Hashes des modèles de Config.Vehicles (normalisés en non signé : GetEntityModel et joaat
-- peuvent différer de signe).
local SERVICE_MODELS = {}
for _, v in ipairs(Config.Vehicles) do
    SERVICE_MODELS[joaat(v.model) & 0xFFFFFFFF] = true
end

--- Entité d'un véhicule de service à partir d'un netId client, ou nil (existence + modèle vérifiés).
function Ems.getServiceEntity(netId)
    if math.type(netId) ~= 'integer' or netId <= 0 then return nil end
    local veh = NetworkGetEntityFromNetworkId(netId)
    if not veh or veh == 0 or not DoesEntityExist(veh) then return nil end
    if not SERVICE_MODELS[GetEntityModel(veh) & 0xFFFFFFFF] then return nil end
    return veh
end

--- Vrai si le netId a été créé par pop_ems pour un secouriste (n'importe lequel).
function Ems.isServiceVehicle(netId)
    for _, id in pairs(Ems.vehicles) do
        if id == netId then return true end
    end
    return false
end

--- Patient attaché à ce véhicule (netId), ou nil.
function Ems.patientInVehicle(netId)
    for patient, t in pairs(Ems.transported) do
        if t.vehicle == netId then return patient end
    end
    return nil
end

--- Libère le transport d'un patient : statebags remis à nil, détache côté client si demandé.
function Ems.releaseTransport(patient, sendDetach)
    local t = Ems.transported[patient]
    if not t then return end
    Ems.transported[patient] = nil
    local veh = NetworkGetEntityFromNetworkId(t.vehicle)
    if veh and veh ~= 0 and DoesEntityExist(veh) then
        Entity(veh).state:set('popEmsPatient', nil, true)
    end
    if GetPlayerName(patient) then
        Player(patient).state:set('popEmsTransport', nil, true)
        if sendDetach then TriggerClientEvent('pop_ems:client:detach', patient) end
    end
end

--- Supprime le véhicule de service d'un secouriste (le patient éventuel est détaché avant).
function Ems.deleteVehicle(src)
    local netId = Ems.vehicles[src]
    if not netId then return end
    Ems.vehicles[src] = nil
    local patient = Ems.patientInVehicle(netId)
    if patient then Ems.releaseTransport(patient, true) end
    local veh = NetworkGetEntityFromNetworkId(netId)
    if veh and veh ~= 0 and DoesEntityExist(veh) then DeleteEntity(veh) end
    Ems.log('vehicle of %s deleted', src)
end

------------------------------------------------------------------------
-- Props v2 (brancard, fauteuil, sac, housse) : créés et supprimés par le serveur uniquement
------------------------------------------------------------------------

--- Crée un objet réseau côté serveur (compatible sv_entityLockdown). Renvoie obj, netId, ou nil.
function Ems.spawnObject(model, coords, heading)
    if type(model) ~= 'string' or not coords then return nil end
    local obj = CreateObjectNoOffset(joaat(model), coords.x + 0.0, coords.y + 0.0, coords.z + 0.0, true, true, false)
    local timeout = GetGameTimer() + 3000
    while (not obj or obj == 0 or not DoesEntityExist(obj)) and GetGameTimer() < timeout do
        Wait(50)
    end
    if not obj or obj == 0 or not DoesEntityExist(obj) then
        Ems.log('spawnObject %s failed', model)
        return nil
    end
    SetEntityHeading(obj, (tonumber(heading) or 0.0) + 0.0)
    FreezeEntityPosition(obj, true)
    return obj, NetworkGetNetworkIdFromEntity(obj)
end

--- Supprime l'entité d'un netId si elle existe encore.
function Ems.deleteObject(netId)
    if math.type(netId) ~= 'integer' or netId <= 0 then return end
    local obj = NetworkGetEntityFromNetworkId(netId)
    if obj and obj ~= 0 and DoesEntityExist(obj) then DeleteEntity(obj) end
end

--- Recopie Ems.equipment[netId] dans le statebag répliqué popEmsEquip (champs publics seulement).
function Ems.setEquipState(netId)
    local e = Ems.equipment[netId]
    local obj = NetworkGetEntityFromNetworkId(netId)
    if not obj or obj == 0 or not DoesEntityExist(obj) then return end
    Entity(obj).state:set('popEmsEquip', e and {
        kind = e.kind, owner = e.owner, pusher = e.pusher, patient = e.patient,
    } or nil, true)
end

--- Entité d'un équipement suivi (kind vérifié s'il est donné) : obj, entrée ; sinon nil.
function Ems.equipEntity(netId, kind)
    if math.type(netId) ~= 'integer' or netId <= 0 then return nil end
    local e = Ems.equipment[netId]
    if not e or (kind and e.kind ~= kind) then return nil end
    local obj = NetworkGetEntityFromNetworkId(netId)
    if not obj or obj == 0 or not DoesEntityExist(obj) then return nil end
    return obj, e
end

--- Supprime un équipement : patient assis détaché et posé, entité supprimée, tables nettoyées.
function Ems.deleteEquipment(netId)
    local e = Ems.equipment[netId]
    if not e then return end
    -- La housse suit son patient (Ems.bagged) : rien à « faire descendre ».
    if e.kind ~= 'bodybag' and e.patient then Ems.unseat(e.patient, true, true) end
    Ems.equipment[netId] = nil
    Ems.deleteObject(netId)
    local slots = Ems.equipOf[e.owner]
    if slots then
        if slots.roll == netId then slots.roll = nil end
        if slots.bag == netId then slots.bag = nil end
        if not slots.roll and not slots.bag then Ems.equipOf[e.owner] = nil end
    end
    Ems.log('equipment %s (%s) deleted', netId, e.kind)
end

--- Position derrière un véhicule, calculée côté serveur avec son cap.
function Ems.rearOf(veh, dist)
    local h = math.rad(GetEntityHeading(veh))
    local fwd = vector3(-math.sin(h), math.cos(h), 0.0)
    return GetEntityCoords(veh) - fwd * (tonumber(dist) or 0.0)
end

------------------------------------------------------------------------
-- Statut radio (la diffusion Ems.broadcastUnits est dans server/radio.lua)
------------------------------------------------------------------------

Ems.STATUSES = { available = true, busy = true, ['break'] = true }

--- Change le statut d'un EMS en service : table, statebag, event local, diffusion.
function Ems.setStatus(src, status)
    if not Ems.duty[src] or not Ems.STATUSES[status] then return false end
    if Ems.status[src] ~= status then
        Ems.status[src] = status
        Player(src).state:set('popEmsStatus', status, true)
        TriggerEvent('pop_ems:statusChanged', src, status)
    end
    Ems.broadcastUnits()
    return true
end

-- Équipements et statut d'un secouriste qui part ou finit son service.
local function cleanupMedic(src)
    local slots = Ems.equipOf[src]
    if slots then
        if slots.roll then Ems.deleteEquipment(slots.roll) end
        if slots.bag then Ems.deleteEquipment(slots.bag) end
        Ems.equipOf[src] = nil
    end
    for netId, e in pairs(Ems.equipment) do
        if e.pusher == src then
            e.pusher = nil
            Ems.setEquipState(netId)
        end
    end
    Ems.spawning[src] = nil
    if Ems.status[src] then
        Ems.status[src] = nil
        if GetPlayerName(src) then Player(src).state:set('popEmsStatus', nil, true) end
        -- NOTE: statut nil = hors service, signalé aussi aux autres scripts.
        TriggerEvent('pop_ems:statusChanged', src, nil)
        Ems.broadcastUnits()
    end
end

------------------------------------------------------------------------
-- Framework direct (autorisé ici seulement par la SPEC) : service QB et argent de société.
------------------------------------------------------------------------

local function started(name)
    return GetResourceState(name) == 'started'
end

--- Service QBCore / Qbox (job.onduty). Sans effet sur ESX et standalone.
function Ems.setFrameworkDuty(src, state)
    if Bridge.Framework ~= 'qbcore' and Bridge.Framework ~= 'qbox' then return end
    pcall(function()
        local player
        if Bridge.Framework == 'qbox' then
            player = exports.qbx_core:GetPlayer(src)
        else
            player = exports['qb-core']:GetCoreObject().Functions.GetPlayer(src)
        end
        if player and player.Functions and player.Functions.SetJobDuty then
            player.Functions.SetJobDuty(state == true)
        end
    end)
end

--- Crédite la société Config.Job.name. Renvoie true si un système de société a été crédité.
function Ems.addSocietyMoney(amount)
    local society = Config.Job.name
    if Bridge.Framework == 'esx' then
        if not started('esx_addonaccount') then return false end
        local credited = false
        pcall(function()
            -- Callback synchrone dans esx_addonaccount.
            TriggerEvent('esx_addonaccount:getSharedAccount', 'society_' .. society, function(account)
                if account then
                    account.addMoney(amount)
                    credited = true
                end
            end)
        end)
        return credited
    elseif Bridge.Framework == 'qbcore' then
        if started('qb-banking') then
            local ok, res = pcall(function() return exports['qb-banking']:AddMoney(society, amount, 'pop_ems') end)
            if ok and res ~= false then return true end
        end
        if started('qb-management') then
            -- NOTE: qb-management:AddMoney ne renvoie rien ; aucune erreur = crédité.
            local ok, res = pcall(function() return exports['qb-management']:AddMoney(society, amount) end)
            if ok and res ~= false then return true end
        end
    elseif Bridge.Framework == 'qbox' then
        if started('Renewed-Banking') then
            local ok, res = pcall(function() return exports['Renewed-Banking']:addAccountMoney(society, amount) end)
            if ok and res ~= false then return true end
        end
        if started('qb-banking') then
            local ok, res = pcall(function() return exports['qb-banking']:AddMoney(society, amount, 'pop_ems') end)
            if ok and res ~= false then return true end
        end
    end
    return false
end

--- Débite la société Config.Job.name après vérification du solde (pharmacie).
--- Renvoie true (débité), false (solde insuffisant ou débit refusé) ou nil (aucun système de société).
function Ems.removeSocietyMoney(amount)
    amount = math.tointeger(tonumber(amount))
    if not amount or amount <= 0 then return nil end
    local society = Config.Job.name

    -- Solde lu par getBalance ; débit par remove seulement s'il suffit.
    local function debit(getBalance, remove)
        local ok, balance = pcall(getBalance)
        balance = ok and tonumber(balance) or nil
        if not balance then return nil end
        if balance < amount then return false end
        local ok2, res = pcall(remove)
        -- NOTE: débit en erreur après un solde suffisant : false (et non nil) pour ne pas faire
        -- payer aussi le secouriste si le compte de société a malgré tout été débité.
        return ok2 and res ~= false
    end

    if Bridge.Framework == 'esx' then
        if not started('esx_addonaccount') then return nil end
        local result = nil
        pcall(function()
            -- Callback synchrone dans esx_addonaccount.
            TriggerEvent('esx_addonaccount:getSharedAccount', 'society_' .. society, function(account)
                if not account then return end
                if (tonumber(account.money) or 0) < amount then
                    result = false
                    return
                end
                account.removeMoney(amount)
                result = true
            end)
        end)
        return result
    end

    local function qbBanking()
        if not started('qb-banking') then return nil end
        return debit(function() return exports['qb-banking']:GetAccountBalance(society) end,
            function() return exports['qb-banking']:RemoveMoney(society, amount, 'pop_ems') end)
    end

    if Bridge.Framework == 'qbcore' then
        local r = qbBanking()
        if r ~= nil then return r end
        if started('qb-management') then
            return debit(function()
                local acc = exports['qb-management']:GetAccount(society)
                return type(acc) == 'table' and (acc.balance or acc.amount) or acc
            end, function() return exports['qb-management']:RemoveMoney(society, amount) end)
        end
    elseif Bridge.Framework == 'qbox' then
        if started('Renewed-Banking') then
            local r = debit(function() return exports['Renewed-Banking']:getAccountMoney(society) end,
                function() return exports['Renewed-Banking']:removeAccountMoney(society, amount) end)
            if r ~= nil then return r end
        end
        return qbBanking()
    end
    return nil
end

------------------------------------------------------------------------
-- Job, service, état du patient
------------------------------------------------------------------------

--- Job EMS (grade minimum) ou ACE pop.ems (standalone ou serveur qui le souhaite).
function Ems.isMedic(src)
    if not Ems.isOnline(src) then return false end
    if Bridge.HasJob(src, { [Config.Job.name] = Config.Job.minGrade }) then return true end
    return IsPlayerAceAllowed(tostring(src), 'pop.ems') == true
end

--- Nombre d'EMS en service.
function Ems.dutyCount()
    local n = 0
    for _ in pairs(Ems.duty) do n = n + 1 end
    return n
end

--- Libère les appels pris par ce secouriste (repassent en attente). Renvoie true si changement.
function Ems.releaseCallsOf(src)
    local changed = false
    for _, c in pairs(Ems.calls) do
        if c.medic == src then
            c.status, c.medic, c.medicName = 'pending', nil, nil
            changed = true
        end
    end
    return changed
end

--- Ferme l'appel ouvert d'un patient. Renvoie true si un appel a été fermé.
function Ems.closeCallOf(patient)
    for id, c in pairs(Ems.calls) do
        if c.patient == patient then
            Ems.calls[id] = nil
            return true
        end
    end
    return false
end

--- Fin de service : véhicule supprimé, appels libérés, action annulée.
--- forced = true : le client est prévenu (pop_ems:client:dutyOff).
function Ems.endDuty(src, forced)
    if not Ems.duty[src] then
        Ems.deleteVehicle(src)
        cleanupMedic(src)
        return
    end
    Ems.duty[src] = nil
    Ems.actions[src] = nil
    Ems.deleteVehicle(src)
    -- v2 : équipements supprimés (patients posés au sol), poussées relâchées, statut effacé.
    cleanupMedic(src)
    -- Patients chargés par ce secouriste dans une autre ambulance : détachés.
    for patient, t in pairs(Ems.transported) do
        if t.medic == src then Ems.releaseTransport(patient, true) end
    end
    if GetPlayerName(src) then
        Player(src).state:set('popEmsDuty', false, true)
        Ems.setFrameworkDuty(src, false)
        if forced then TriggerClientEvent('pop_ems:client:dutyOff', src) end
    end
    if Ems.releaseCallsOf(src) then Ems.broadcastCalls(nil) end
    Ems.log('%s off duty%s', src, forced and ' (forced)' or '')
end

--- En service et toujours EMS. Perte du job : fin de service forcée.
function Ems.isOnDuty(src)
    if not Ems.duty[src] then return false end
    if not Ems.isMedic(src) then
        Ems.endDuty(src, true)
        return false
    end
    return true
end

--- Santé du ped lue côté serveur : health, maxHealth (nil si le ped n'existe pas).
function Ems.pedHealth(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 or not DoesEntityExist(ped) then return nil end
    local hp = tonumber(GetEntityHealth(ped)) or 0
    local ok, maxHp = pcall(GetEntityMaxHealth, ped)
    maxHp = ok and tonumber(maxHp) or 200
    if maxHp <= 100 then maxHp = 200 end
    return hp, maxHp
end

-- Seuil « à terre » de pop_death (il maintient le ped à 101 PV pendant l'écran de mort).
local DOWN_HEALTH = 101

--- Mort ou à terre, toujours confirmé par la santé du ped côté serveur.
--- Avec pop_death : son état ET santé <= 101. Sans pop_death : santé seulement.
-- NOTE: sans pop_death, le seuil est 100 (mort GTA) et non 101 : les blessures légères de
-- pop_ems bornent un joueur conscient qui saigne à 101 PV, il ne doit pas passer pour mort
-- (sinon réanimation / chargement dans l'ambulance possibles sur un joueur conscient).
function Ems.isDead(src)
    if not Ems.isOnline(src) then return false end
    local hp = Ems.pedHealth(src)
    if not hp then return false end
    if started('pop_death') then
        local ok, dead = pcall(function() return exports.pop_death:isDead(src) end)
        return ok and dead == true and hp <= DOWN_HEALTH
    end
    return hp <= 100
end

--- Vrai si un patient a besoin de soins : santé < max (serveur) ou saignement connu (statebag).
function Ems.needsCare(src)
    local st = Player(src).state.popEmsInjury
    if type(st) == 'table' and st.bleeding == true then return true end
    local hp, maxHp = Ems.pedHealth(src)
    return hp ~= nil and hp < maxHp
end

------------------------------------------------------------------------
-- Objets exigés
------------------------------------------------------------------------

-- Inventaires réels (gèrent des objets même sans framework).
local REAL_INVENTORIES = { pop_inventory = true, ox_inventory = true, ['qs-inventory'] = true, ['qb-inventory'] = true }

--- Vrai si les objets de Config.Items sont exigés et retirés. Faux avec Config.Inventory = 'none'
--- ou en standalone sans inventaire réel (l'inventaire « framework » y est vide).
function Ems.ItemsRequired()
    if Bridge.Inventory == 'none' then return false end
    if Bridge.Framework == 'standalone' then return REAL_INVENTORIES[Bridge.Inventory] == true end
    return true
end

exports('itemsRequired', function() return Ems.ItemsRequired() end)

-- Pour l'affichage client (le serveur revérifie à chaque action). Retour : true, bool.
Callback.Register('pop_ems:itemsRequired', function()
    return true, Ems.ItemsRequired()
end)

------------------------------------------------------------------------
-- Facture
------------------------------------------------------------------------

--- Facture un soin réussi au patient (banque, sinon liquide) et crédite la société ou le secouriste.
function Ems.bill(patient, medic, kind)
    local price = tonumber(Config.Prices[kind]) or 0
    if price <= 0 or Bridge.Framework == 'standalone' then return end
    -- Un patient n'est pas facturé deux fois dans Config.BillCooldown secondes.
    local last = Ems.lastBill[patient]
    if last and os.time() - last < (tonumber(Config.BillCooldown) or 0) then
        Ems.log('bill %s: %s skipped (bill cooldown)', kind, patient)
        return
    end
    price = math.floor(price)
    local paid = Bridge.RemoveMoney(patient, 'bank', price, 'pop_ems')
        or Bridge.RemoveMoney(patient, 'cash', price, 'pop_ems')
    if not paid then
        Bridge.Notify(medic, L('bill_unpaid'), 'warning')
        Ems.log('bill %s: %s could not pay %d', kind, patient, price)
        return
    end
    Ems.lastBill[patient] = os.time()
    if not Ems.addSocietyMoney(price) then
        Bridge.AddMoney(medic, 'bank', price, 'pop_ems')
    end
    Bridge.Notify(patient, L('billed_you', price), 'info')
    Bridge.Notify(medic, L('bill_paid', price), 'success')
    Ems.log('bill %s: %s paid %d (medic %s)', kind, patient, price, medic)
end

------------------------------------------------------------------------
-- Diffusion des appels
------------------------------------------------------------------------

-- Liste triée du plus récent au plus ancien, personnalisée pour `src`.
local function callsFor(src, sorted)
    local list = {}
    for i, c in ipairs(sorted) do
        list[i] = {
            id = c.id, coords = c.coords, time = c.time, status = c.status,
            medic = c.medicName, mine = c.medic == src,
        }
    end
    return list
end

local function sortedCalls()
    local sorted = {}
    for _, c in pairs(Ems.calls) do sorted[#sorted + 1] = c end
    table.sort(sorted, function(a, b)
        if a.time ~= b.time then return a.time > b.time end
        return a.id > b.id
    end)
    return sorted
end

--- Liste des appels personnalisée pour un EMS (format de pop_ems:client:calls).
function Ems.callsFor(src)
    return callsFor(src, sortedCalls())
end

--- Envoie la liste des appels à un EMS (ou à tous ceux en service si src est nil).
function Ems.sendCalls(src, newId)
    local sorted = sortedCalls()
    if src then
        TriggerClientEvent('pop_ems:client:calls', src, callsFor(src, sorted), newId)
        return
    end
    for medic in pairs(Ems.duty) do
        TriggerClientEvent('pop_ems:client:calls', medic, callsFor(medic, sorted), newId)
    end
end

--- Rediffuse les appels à tous les EMS en service.
function Ems.broadcastCalls(newId)
    Ems.sendCalls(nil, newId)
end

------------------------------------------------------------------------
-- Exports d'état
------------------------------------------------------------------------

exports('isOnDuty', function(src)
    src = tonumber(src)
    return src ~= nil and Ems.isOnDuty(math.tointeger(src) or -1) or false
end)

exports('getOnDutyCount', function()
    return Ems.dutyCount()
end)
