-- luacheck: globals Need GetTimeWeatherState Roles Staff Sanctions Discord FW
local ESX = exports['es_extended']:getSharedObject()
local resName = GetCurrentResourceName()

-- =====================================================================
--  PERMISSIONS
-- =====================================================================
-- Accès et permissions : server/roles.lua (rôles du staff, niveaux, permissions).
local function isIdentifierListed(src) return Roles.IsFull(src) end

local function IsAdmin(src)
    return Roles.Has(src, 'menu')
end

-- Vérifie une permission ; prévient l'admin si elle manque.
-- Globale : utilisée par tous les fichiers serveur (SPEC v2 §3.0).
function Need(src, perm)
    if Roles.Has(src, perm) then return true end
    if Roles.Has(src, 'menu') then TriggerClientEvent('pop_admin:notify', src, 'Permission manquante', 'error') end
    return false
end

-- Permet aux autres ressources (ex: pop_doorlock) de réutiliser le MÊME check admin.
exports('IsAdmin', function(src)
    return IsAdmin(tonumber(src))
end)

local function notify(src, message, kind)
    TriggerClientEvent('pop_admin:notify', src, message, kind or 'info')
end

-- Annonce l'action au staff dans le chat (pop_chat : « [STAFF] KL a réanimé Dano »).
local function staffLog(src, text)
    if GetResourceState('pop_chat') ~= 'started' then return end
    pcall(function() exports.pop_chat:StaffLog(src, text) end)
end

-- Bans : en base (pop_admin_sanctions), cache et contrôle à la connexion dans server/sanctions.lua.

-- =====================================================================
--  DOUBLE PERSONNAGE (STAFF) — persistés dans staff_characters.json
--  staffChars[<license>] = { { id, label, name, sex, skin, savedAt }, ... }
-- =====================================================================
local staffChars = {}

local function loadStaffChars()
    local raw = LoadResourceFile(resName, 'staff_characters.json')
    if raw and raw ~= '' then
        local ok, decoded = pcall(json.decode, raw)
        if ok and type(decoded) == 'table' then staffChars = decoded end
    end
end

local function saveStaffChars()
    SaveResourceFile(resName, 'staff_characters.json', json.encode(staffChars), -1)
end

loadStaffChars()

-- Identifiant principal (license:) servant de clé de stockage.
local function getMainIdentifier(src)
    local xPlayer = ESX.GetPlayerFromId(src)
    if xPlayer and xPlayer.getIdentifier then
        local id = xPlayer.getIdentifier()
        if id and id ~= '' then return id end
    end
    for _, id in ipairs(GetPlayerIdentifiers(src) or {}) do
        if string.sub(id, 1, 8) == 'license:' then return id end
    end
    return nil
end

-- Version légère (sans la grosse data skin) envoyée à la NUI.
local function publicCharList(list)
    local out = {}
    for _, c in ipairs(list or {}) do
        out[#out + 1] = {
            id = c.id, label = c.label, name = c.name,
            sex = c.sex, savedAt = c.savedAt,
        }
    end
    return out
end

local function sendStaffChars(src)
    local id = getMainIdentifier(src)
    local list = (id and staffChars[id]) or {}
    TriggerClientEvent('pop_admin:chars:receive', src, publicCharList(list))
end

RegisterNetEvent('pop_admin:chars:request', function()
    local src = source
    if not Need(src, 'chars') then return end
    sendStaffChars(src)
end)

RegisterNetEvent('pop_admin:chars:save', function(payload)
    local src = source
    if not Need(src, 'chars') then return end
    if type(payload) ~= 'table' or type(payload.skin) ~= 'table' then return end
    local id = getMainIdentifier(src)
    if not id then notify(src, 'Identifiant introuvable', 'error'); return end

    local xPlayer = ESX.GetPlayerFromId(src)
    local label = tostring(payload.label or ''):gsub('^%s+', ''):gsub('%s+$', '')
    label = label:sub(1, 40)
    if label == '' then label = ('Perso %s'):format(os.date('%d/%m %H:%M')) end

    staffChars[id] = staffChars[id] or {}
    local nextId = 1
    for _, c in ipairs(staffChars[id]) do
        if tonumber(c.id) and c.id >= nextId then nextId = c.id + 1 end
    end

    staffChars[id][#staffChars[id] + 1] = {
        id      = nextId,
        label   = label,
        name    = xPlayer and xPlayer.getName() or nil,
        sex     = payload.skin.sex,
        skin    = payload.skin,
        savedAt = os.time(),
    }
    saveStaffChars()
    notify(src, ('Personnage « %s » sauvegardé'):format(label), 'success')
    sendStaffChars(src)
end)

RegisterNetEvent('pop_admin:chars:delete', function(charId)
    local src = source
    if not Need(src, 'chars') then return end
    local id = getMainIdentifier(src)
    if not id or not staffChars[id] then return end
    charId = tonumber(charId)
    for i, c in ipairs(staffChars[id]) do
        if c.id == charId then
            table.remove(staffChars[id], i)
            break
        end
    end
    if #staffChars[id] == 0 then staffChars[id] = nil end
    saveStaffChars()
    notify(src, 'Personnage supprimé', 'success')
    sendStaffChars(src)
end)

RegisterNetEvent('pop_admin:chars:load', function(charId)
    local src = source
    if not Need(src, 'chars') then return end
    local id = getMainIdentifier(src)
    if not id or not staffChars[id] then return end
    charId = tonumber(charId)
    for _, c in ipairs(staffChars[id]) do
        if c.id == charId then
            TriggerClientEvent('pop_admin:chars:apply', src, c.skin, c.label)
            return
        end
    end
end)

-- =====================================================================
--  LOGS DE DÉCONNEXION (pourquoi un joueur quitte : Alt+F4, timeout, kick…)
--  Persistés dans disconnect_logs.json (plus récent en premier).
-- =====================================================================
local discoLogs = {}
local MAX_LOGS = tonumber(Config.LogsMax) or 300

-- Marqueur temporaire posé lors d'un kick/ban admin pour enrichir le log.
local recentKickBan = {}

local function loadLogs()
    local raw = LoadResourceFile(resName, 'disconnect_logs.json')
    if raw and raw ~= '' then
        local ok, decoded = pcall(json.decode, raw)
        if ok and type(decoded) == 'table' then discoLogs = decoded end
    end
end

local function saveLogs()
    SaveResourceFile(resName, 'disconnect_logs.json', json.encode(discoLogs), -1)
end

loadLogs()

-- Catégorise la raison brute renvoyée par FiveM.
-- Retourne (clé, libellé). Alt+F4 / fermeture du jeu remontent en "quit".
local function categorizeDrop(reason)
    local r = string.lower(tostring(reason or ''))
    if r:find('banni') or r:find('banned') then return 'ban', 'Banni' end
    if r:find('expuls') or r:find('kick') then return 'kick', 'Expulsé' end
    if r:find('crash') then return 'crash', 'Crash' end
    if r:find('timed out') or r:find('timeout') or r:find('connection') then return 'timeout', 'Timeout' end
    if r:find('exiting') or r:find('disconnect') or r:find('quit') then return 'quit', 'Quitté (Alt+F4 / fermeture)' end
    return 'other', 'Autre'
end

-- Appelé par les actions kick/ban pour attribuer la déconnexion à un admin.
local function markKickBan(target, kind, by, reason)
    target = tonumber(target)
    if not target then return end
    recentKickBan[target] = { kind = kind, by = by, reason = reason, at = os.time() }
end

-- Export serveur (anticheat, etc.) : enregistre ET exécute la sanction. Appel de confiance :
-- pas de contrôle de hiérarchie, durée libre >= 0 (0 = permanent). authorSrc absent ou 0 = Console.
exports('AddSanction', function(targetSrc, kind, reason, minutes, authorSrc)
    targetSrc = tonumber(targetSrc)
    if kind ~= 'warn' and kind ~= 'kick' and kind ~= 'ban' then return nil end
    if not FW.Online(targetSrc) then return nil end
    authorSrc = tonumber(authorSrc) or 0
    if authorSrc > 0 and not FW.Online(authorSrc) then authorSrc = 0 end
    if kind == 'ban' then minutes = math.max(0, math.floor(tonumber(minutes) or 0)) else minutes = nil end
    local id = Sanctions.Add(targetSrc, kind, reason, minutes, authorSrc)
    if not id then return nil end
    -- Même motif nettoyé que celui enregistré.
    local clean = FW.Clean(reason, 120)
    if clean == '' then clean = kind == 'warn' and 'Avertissement du staff' or kind == 'kick' and 'Expulsé par le staff' or 'Banni par le staff' end
    if kind ~= 'warn' then
        markKickBan(targetSrc, kind, authorSrc > 0 and FW.PlayerName(authorSrc) or 'Console', clean)
    end
    Sanctions.Apply(targetSrc, kind, clean, id)
    return id
end)

local function addLog(entry)
    table.insert(discoLogs, 1, entry)
    while #discoLogs > MAX_LOGS do
        table.remove(discoLogs, #discoLogs)
    end
    saveLogs()
end

AddEventHandler('playerDropped', function(reason)
    local src = source
    local name = GetPlayerName(src) or ('Joueur ' .. src)
    local ident = getMainIdentifier(src)

    -- Position au moment du départ (best-effort, le ped peut déjà être parti).
    local x, y, z
    local ped = GetPlayerPed(src)
    if ped and ped ~= 0 then
        local c = GetEntityCoords(ped)
        if c and (c.x ~= 0.0 or c.y ~= 0.0) then x, y, z = c.x, c.y, c.z end
    end

    local cat, catLabel = categorizeDrop(reason)
    local by

    local mark = recentKickBan[src]
    if mark then
        recentKickBan[src] = nil
        if mark.kind == 'ban' then cat, catLabel = 'ban', 'Banni'
        elseif mark.kind == 'kick' then cat, catLabel = 'kick', 'Expulsé' end
        by = mark.by
        if mark.reason and mark.reason ~= '' then reason = mark.reason end
    end

    addLog({
        time     = os.time(),
        name     = name,
        id       = src,
        ident    = ident,
        category = cat,
        catLabel = catLabel,
        reason   = tostring(reason or ''),
        by       = by,
        x = x, y = y, z = z,
    })

    -- Log Discord (jamais d'IP : ID, license et mention Discord uniquement).
    local fields = {
        { name = 'Joueur', value = FW.PlayerName(src) },
        { name = 'Identifiants', value = Discord.Ids(src) },
        { name = 'Motif', value = ('%s\n%s'):format(catLabel, FW.Clean(reason, 300)) },
    }
    if by then fields[#fields + 1] = { name = 'Staff', value = tostring(by) } end
    Discord.Log('connections', 'Déconnexion', fields)
end)

RegisterNetEvent('pop_admin:logs:request', function()
    local src = source
    if not Need(src, 'logs') then return end
    TriggerClientEvent('pop_admin:logs:receive', src, discoLogs)
end)

RegisterNetEvent('pop_admin:logs:clear', function()
    local src = source
    if not Need(src, 'logs') then return end
    discoLogs = {}
    saveLogs()
    notify(src, 'Logs de déconnexion vidés', 'success')
    TriggerClientEvent('pop_admin:logs:receive', src, discoLogs)
end)

-- =====================================================================
--  ACCÈS CLIENT
-- =====================================================================
RegisterNetEvent('pop_admin:requestAccess', function(openAfter)
    local src = source
    local admin = IsAdmin(src)
    TriggerClientEvent('pop_admin:setAccess', src, admin, openAfter == true, Roles.PermList(src))
    if admin then TriggerClientEvent('pop_admin:duty:state', src, Staff.OnDuty(src)) end
end)

-- Changement de groupe (menu admin, /setgroup ESX, txAdmin...) : on met à jour
-- l'accès du joueur tout de suite, sans qu'il ait à se reconnecter.
AddEventHandler('esx:setGroup', function(playerId)
    playerId = tonumber(playerId)
    if playerId then
        SetTimeout(200, function()
            TriggerClientEvent('pop_admin:setAccess', playerId, IsAdmin(playerId), false, Roles.PermList(playerId))
        end)
    end
end)

-- =====================================================================
--  LISTE DES JOUEURS
-- =====================================================================
RegisterNetEvent('pop_admin:requestPlayers', function()
    local src = source
    if not Need(src, 'players.view') then return end
    local list = {}
    local xPlayers = ESX.GetExtendedPlayers()
    for i = 1, #xPlayers do
        local xPlayer = xPlayers[i]
        local id = xPlayer.source
        local ped = GetPlayerPed(id)
        local coords = ped and GetEntityCoords(ped) or vector3(0, 0, 0)
        local job = xPlayer.getJob()
        list[#list + 1] = {
            id        = id,
            name      = xPlayer.getName(),
            job       = job.name,
            jobLabel  = job.label,
            grade     = job.grade_label,
            group     = xPlayer.getGroup(),
            ping      = GetPlayerPing(id),
            x = coords.x, y = coords.y, z = coords.z,
        }
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    TriggerClientEvent('pop_admin:receivePlayers', src, list)
end)

-- =====================================================================
--  ACTIONS SUR JOUEUR
-- =====================================================================
local function getTarget(data)
    local id = tonumber(data.target)
    if not id then return nil end
    return ESX.GetPlayerFromId(id)
end

-- Hiérarchie : on ne sanctionne pas un joueur de niveau supérieur ou égal (sauf console / accès total).
local function aboveMe(src, target)
    if src == 0 or Roles.IsFull(src) then return false end
    return Roles.Level(target) >= Roles.Level(src)
end

local function banDurationAllowed(minutes)
    for _, m in ipairs(Config.BanDurations or {}) do
        if m == minutes then return true end
    end
    return false
end

local DEFAULT_REASON = { warn = 'Avertissement du staff', kick = 'Expulsé par le staff', ban = 'Banni par le staff' }

-- Avertissement / expulsion / ban, dans l'ordre de la SPEC v2 §3.3 :
-- permission (déjà vérifiée) → cible en ligne → hiérarchie → motif / durée → Sanctions.Add → staffLog → action → notification.
local function sanction(src, kind, data)
    local target = tonumber(data.target)
    if not FW.Online(target) then notify(src, 'Joueur introuvable', 'error'); return end
    if aboveMe(src, target) then notify(src, 'Ce joueur est au-dessus de ton niveau', 'error'); return end
    local reason = FW.Clean(data.reason, 120)
    if reason == '' then reason = DEFAULT_REASON[kind] end
    local minutes
    if kind == 'ban' then
        minutes = tonumber(data.minutes)
        if not minutes or not banDurationAllowed(minutes) then notify(src, 'Durée invalide', 'error'); return end
    end
    local targetName = FW.Name(target) or FW.PlayerName(target)
    local id = Sanctions.Add(target, kind, reason, minutes, src)
    local byName = src == 0 and 'Console' or FW.PlayerName(src)

    if kind == 'warn' then
        staffLog(src, ('a averti %s (%s)'):format(targetName, reason))
        Sanctions.Apply(target, 'warn', reason, id)
        notify(src, ('%s a reçu un avertissement'):format(targetName), 'success')
    elseif kind == 'kick' then
        staffLog(src, ('a expulsé %s (%s)'):format(targetName, reason))
        markKickBan(target, 'kick', byName, reason)
        Sanctions.Apply(target, 'kick', reason, id)
        notify(src, ('%s expulsé'):format(targetName), 'success')
    else
        staffLog(src, ('a banni %s (%s)'):format(targetName, reason))
        markKickBan(target, 'ban', byName, reason)
        Sanctions.Apply(target, 'ban', reason, id)
        notify(src, ('%s banni (%s)'):format(targetName, Sanctions.Duration(minutes)), 'success')
    end
end

-- Logs Discord des actions argent / items.
local function moneyLog(src, who, account, amount)
    Discord.Log('money', 'Argent modifié', {
        { name = 'Staff', value = Discord.Who(src) },
        { name = 'Joueur', value = who },
        { name = 'Compte', value = tostring(account), inline = true },
        { name = 'Montant', value = ('%s%s'):format(amount > 0 and '+' or '', amount), inline = true },
    })
end

local function itemLog(src, who, item, qty)
    Discord.Log('items', 'Item donné', {
        { name = 'Staff', value = Discord.Who(src) },
        { name = 'Joueur', value = who },
        { name = 'Item', value = tostring(item), inline = true },
        { name = 'Quantité', value = tostring(qty), inline = true },
    })
end

RegisterNetEvent('pop_admin:playerAction', function(data)
    local src = source
    if not Need(src, 'menu') then return end
    if type(data) ~= 'table' then return end
    local action = data.action
    local ACTION_PERM = { ['goto'] = 'players.teleport', bring = 'players.teleport', freeze = 'players.freeze', unfreeze = 'players.freeze',
        heal = 'players.heal', revive = 'players.heal', kill = 'players.kill', kick = 'players.kick', ban = 'players.ban', warn = 'players.warn',
        money = 'players.money', setjob = 'players.job', setgroup = 'roles.assign', info = 'players.info', giveitem = 'players.items' }
    if not Need(src, ACTION_PERM[action] or 'roles.manage') then return end

    -- Sanctions : indépendantes d'ESX (license Rockstar).
    if action == 'warn' or action == 'kick' or action == 'ban' then
        sanction(src, action, data)
        return
    end

    local xAdmin = ESX.GetPlayerFromId(src)
    local xTarget = getTarget(data)

    if action == 'goto' then
        if not xTarget then return end
        local c = xTarget.getCoords(true)
        SetPlayerRoutingBucket(src, GetPlayerRoutingBucket(xTarget.source))
        xAdmin.setCoords(c)
        notify(src, ('Téléporté vers %s'):format(xTarget.getName()), 'success')
        staffLog(src, ('s\'est téléporté vers %s'):format(xTarget.getName()))

    elseif action == 'bring' then
        if not xTarget then return end
        local c = xAdmin.getCoords(true)
        SetPlayerRoutingBucket(xTarget.source, GetPlayerRoutingBucket(src))
        xTarget.setCoords(c)
        notify(src, ('%s amené à vous'):format(xTarget.getName()), 'success')
        staffLog(src, ('a amené %s'):format(xTarget.getName()))

    elseif action == 'freeze' then
        if not xTarget then return end
        xTarget.triggerEvent('esx:freezePlayer', 'freeze')
        notify(src, ('%s gelé'):format(xTarget.getName()), 'success')
        staffLog(src, ('a gelé %s'):format(xTarget.getName()))

    elseif action == 'unfreeze' then
        if not xTarget then return end
        xTarget.triggerEvent('esx:freezePlayer', 'unfreeze')
        notify(src, ('%s dégelé'):format(xTarget.getName()), 'success')
        staffLog(src, ('a dégelé %s'):format(xTarget.getName()))

    elseif action == 'heal' then
        if not xTarget then return end
        TriggerClientEvent('pop_admin:heal', xTarget.source)
        notify(src, ('%s soigné'):format(xTarget.getName()), 'success')
        staffLog(src, ('a soigné %s'):format(xTarget.getName()))

    elseif action == 'revive' then
        if not xTarget then return end
        TriggerClientEvent('pop_admin:revive', xTarget.source)
        notify(src, ('%s réanimé'):format(xTarget.getName()), 'success')
        staffLog(src, ('a réanimé %s'):format(xTarget.getName()))

    elseif action == 'kill' then
        if not xTarget then return end
        xTarget.triggerEvent('esx:killPlayer')
        notify(src, ('%s tué'):format(xTarget.getName()), 'success')
        staffLog(src, ('a tué %s'):format(xTarget.getName()))

    elseif action == 'money' then
        if not xTarget then return end
        local account = tostring(data.account or 'money')
        local amount = math.floor(tonumber(data.amount) or 0)
        if amount == 0 then return end
        -- Le cash est un objet de l'inventaire (pop_inventory), pas le compte ESX « money ».
        if account == 'money' and GetResourceState('pop_inventory') == 'started' then
            local ok
            if amount > 0 then
                ok = exports['pop_inventory']:GiveItem(xTarget.source, 'cash', amount)
            else
                ok = exports['pop_inventory']:removeItem(xTarget.source, 'cash', -amount)
            end
            notify(src, ok and ('%s : %s%s$ (cash)'):format(xTarget.getName(), amount > 0 and '+' or '', amount) or 'Pas assez de cash à retirer', ok and 'success' or 'error')
            if ok then
                staffLog(src, ('a %s %s$ en espèces à %s'):format(amount > 0 and 'donné' or 'retiré', math.abs(amount), xTarget.getName()))
                moneyLog(src, Discord.Who(xTarget.source), 'cash', amount)
            end
            return
        end
        if not xTarget.getAccount(account) then notify(src, 'Compte invalide', 'error'); return end
        if amount > 0 then
            xTarget.addAccountMoney(account, amount, 'pop_admin')
        else
            xTarget.removeAccountMoney(account, -amount, 'pop_admin')
        end
        notify(src, ('%s : %s%s%s'):format(xTarget.getName(), amount > 0 and '+' or '', amount, account), 'success')
        staffLog(src, ('a %s %s %s à %s'):format(amount > 0 and 'donné' or 'retiré', math.abs(amount), account, xTarget.getName()))
        moneyLog(src, Discord.Who(xTarget.source), account, amount)

    elseif action == 'setjob' then
        if not xTarget then return end
        local job = tostring(data.job or '')
        local grade = tonumber(data.grade) or 0
        if not ESX.DoesJobExist(job, grade) then
            notify(src, 'Job/grade invalide', 'error'); return
        end
        xTarget.setJob(job, grade)
        notify(src, ('%s → %s (%d)'):format(xTarget.getName(), job, grade), 'success')
        staffLog(src, ('a mis %s en %s (%d)'):format(xTarget.getName(), job, grade))

    elseif action == 'setgroup' then
        if not xTarget then return end
        local group = tostring(data.group or 'user')
        -- Hiérarchie : on ne peut ni donner un groupe supérieur ou égal au sien,
        -- ni modifier quelqu'un de rang supérieur ou égal (sauf owner / console).
        local RANK = { user = 0, mod = 1, admin = 2, superadmin = 3, owner = 4 }
        if RANK[group] == nil then notify(src, 'Groupe inconnu', 'error'); return end
        local myRank = (src == 0) and 99 or (RANK[xAdmin and xAdmin.getGroup() or 'user'] or 0)
        -- Admins listés dans la config ou ayant tous les droits ACE : rang maximal
        if src ~= 0 and (isIdentifierListed(src) or IsPlayerAceAllowed(src, 'command')) then myRank = 4 end
        if myRank < 4 and (RANK[group] >= myRank or (RANK[xTarget.getGroup()] or 0) >= myRank) and xTarget.source ~= src then
            notify(src, 'Vous ne pouvez pas attribuer ce groupe', 'error'); return
        end
        if myRank < 4 and xTarget.source == src and RANK[group] > myRank then
            notify(src, 'Vous ne pouvez pas vous promouvoir', 'error'); return
        end
        xTarget.setGroup(group)
        -- Enregistré tout de suite en base : ESX ne sauvegarde qu'à la déconnexion
        -- ou toutes les 10 min, donc un restart juste après faisait perdre le groupe.
        MySQL.update('UPDATE `users` SET `group` = ? WHERE `identifier` = ?', { group, xTarget.identifier })
        TriggerClientEvent('pop_admin:setAccess', xTarget.source, IsAdmin(xTarget.source), false, Roles.PermList(xTarget.source))
        notify(src, ('%s → groupe %s'):format(xTarget.getName(), group), 'success')
        staffLog(src, ('a mis %s dans le groupe %s'):format(xTarget.getName(), group))
        Discord.Log('roles', 'Groupe modifié', {
            { name = 'Staff', value = Discord.Who(src) },
            { name = 'Joueur', value = Discord.Who(xTarget.source) },
            { name = 'Rôle', value = group, inline = true },
        })

    elseif action == 'info' then
        if not xTarget then return end
        local job = xTarget.getJob and xTarget.getJob() or {}
        local bank = xTarget.getAccount('bank')
        local cash
        if GetResourceState('pop_inventory') == 'started' then
            local ok, n = pcall(function() return exports['pop_inventory']:getItemCount(xTarget.source, 'cash') end)
            cash = ok and tonumber(n) or 0
        else
            local acc = xTarget.getAccount('money')
            cash = acc and acc.money or 0
        end
        notify(src, ('%s · ID %d · %s (%s) · Espèces %d$ · Banque %d$'):format(
            xTarget.getName(), xTarget.source, job.label or '?', job.grade_label or '?',
            cash, bank and bank.money or 0), 'info')

    elseif action == 'giveitem' then
        if not xTarget then return end
        local item = tostring(data.item or '')
        local qty = math.floor(tonumber(data.qty) or 1)
        if item == '' or qty < 1 or qty > 1000 then return end
        if GetResourceState('pop_inventory') == 'started' then
            local ok = pcall(function()
                return exports['pop_inventory']:GiveItem(xTarget.source, item, qty)
            end)
            if ok then
                notify(src, ('Donné %dx %s à %s'):format(qty, item, xTarget.getName()), 'success')
                staffLog(src, ('a donné %dx %s à %s'):format(qty, item, xTarget.getName()))
                itemLog(src, Discord.Who(xTarget.source), item, qty)
            else
                notify(src, 'Échec du give (item invalide ?)', 'error')
            end
        else
            xTarget.addInventoryItem(item, qty)
            notify(src, ('Donné %dx %s'):format(qty, item), 'success')
            itemLog(src, Discord.Who(xTarget.source), item, qty)
        end
    end
end)

-- =====================================================================
--  GIVE ITEM À SOI-MÊME (menu rapide / onglet items)
-- =====================================================================
RegisterNetEvent('pop_admin:giveSelf', function(item, qty)
    local src = source
    if not Need(src, 'players.items') then return end
    item = tostring(item or '')
    qty = math.floor(tonumber(qty) or 1)
    if item == '' or qty < 1 or qty > 1000 then return end
    local xPlayer = ESX.GetPlayerFromId(src)
    if not xPlayer then return end
    if GetResourceState('pop_inventory') == 'started' then
        pcall(function() exports['pop_inventory']:GiveItem(src, item, qty) end)
    else
        xPlayer.addInventoryItem(item, qty)
    end
    notify(src, ('Reçu %dx %s'):format(qty, item), 'success')
    staffLog(src, ('s\'est donné %dx %s'):format(qty, item))
    itemLog(src, 'lui-même', item, qty)
end)

-- =====================================================================
--  TEMPS & MÉTÉO (style easytime)
-- =====================================================================
local timeWeather = {
    hour    = Config.DefaultTime.hour or 12,
    minute  = Config.DefaultTime.minute or 0,
    frozen  = Config.DefaultTime.frozen == true,
    weather = Config.DefaultWeather or 'EXTRASUNNY',
    blackout = false,
}

-- Copie de l'état temps / météo (tableau de bord).
function GetTimeWeatherState()
    return {
        hour = timeWeather.hour, minute = timeWeather.minute, frozen = timeWeather.frozen,
        weather = timeWeather.weather, blackout = timeWeather.blackout,
    }
end

local function broadcastTimeWeather()
    TriggerClientEvent('pop_admin:syncTimeWeather', -1, timeWeather)
end

RegisterNetEvent('pop_admin:requestTimeWeather', function()
    TriggerClientEvent('pop_admin:syncTimeWeather', source, timeWeather)
end)

RegisterNetEvent('pop_admin:setTime', function(hour, minute, frozen)
    local src = source
    if not Need(src, 'world') then return end
    timeWeather.hour = math.floor(tonumber(hour) or 12) % 24
    timeWeather.minute = math.floor(tonumber(minute) or 0) % 60
    if frozen ~= nil then timeWeather.frozen = frozen == true end
    broadcastTimeWeather()
    notify(src, ('Heure : %02d:%02d %s'):format(timeWeather.hour, timeWeather.minute,
        timeWeather.frozen and '(figée)' or '(réelle)'), 'success')
    staffLog(src, ('a réglé l\'heure sur %02d:%02d'):format(timeWeather.hour, timeWeather.minute))
end)

RegisterNetEvent('pop_admin:freezeTime', function(frozen)
    local src = source
    if not Need(src, 'world') then return end
    timeWeather.frozen = frozen == true
    broadcastTimeWeather()
    notify(src, timeWeather.frozen and 'Temps figé' or 'Temps réel', 'success')
end)

RegisterNetEvent('pop_admin:setWeather', function(weather)
    local src = source
    if not Need(src, 'world') then return end
    weather = tostring(weather or ''):upper()
    local valid = false
    for _, w in ipairs(Config.Weathers) do if w == weather then valid = true break end end
    if not valid then return end
    timeWeather.weather = weather
    broadcastTimeWeather()
    notify(src, ('Météo : %s'):format(weather), 'success')
    staffLog(src, ('a mis la météo %s'):format(weather))
end)

RegisterNetEvent('pop_admin:setBlackout', function(state)
    local src = source
    if not Need(src, 'world') then return end
    timeWeather.blackout = state == true
    broadcastTimeWeather()
    notify(src, timeWeather.blackout and 'Blackout activé' or 'Blackout désactivé', 'success')
end)

AddEventHandler('esx:playerLoaded', function(playerId)
    TriggerClientEvent('pop_admin:syncTimeWeather', playerId, timeWeather)
end)

-- Avance l'horloge serveur quand le temps n'est pas figé (1 min IG / ~2 s réelles).
-- Les clients avancent l'heure localement au même rythme : on ne resynchronise
-- tout le monde qu'une fois par minute réelle (au lieu de toutes les 2 s).
CreateThread(function()
    local ticks = 0
    while true do
        Wait(2000)
        if not timeWeather.frozen then
            timeWeather.minute = timeWeather.minute + 1
            if timeWeather.minute >= 60 then
                timeWeather.minute = 0
                timeWeather.hour = (timeWeather.hour + 1) % 24
            end
            ticks = ticks + 1
            if ticks >= 30 then
                ticks = 0
                broadcastTimeWeather()
            end
        end
    end
end)

-- =====================================================================
--  VÉHICULES PERSISTANTS
-- =====================================================================
RegisterNetEvent('pop_admin:requestVehicles', function()
    local src = source
    if not Need(src, 'vehicles') then return end
    MySQL.query('SELECT plate, owner_id, vehicle_data, last_seen FROM persistent_vehicles', {}, function(rows)
        local list = {}
        if type(rows) == 'table' then
            for _, row in ipairs(rows) do
                local data = row.vehicle_data and json.decode(row.vehicle_data) or nil
                if data then
                    list[#list + 1] = {
                        plate = row.plate,
                        owner = row.owner_id,
                        model = data.model,
                        x = data.x, y = data.y, z = data.z,
                        lastSeen = tonumber(row.last_seen) or 0,
                    }
                end
            end
        end
        table.sort(list, function(a, b) return (a.plate or '') < (b.plate or '') end)
        TriggerClientEvent('pop_admin:receiveVehicles', src, list)
    end)
end)

RegisterNetEvent('pop_admin:deleteVehicle', function(plate)
    local src = source
    if not Need(src, 'vehicles') then return end
    plate = string.upper(string.gsub(tostring(plate or ''), '%s+', ''))
    if plate == '' then return end
    MySQL.update('DELETE FROM persistent_vehicles WHERE plate = ?', { plate }, function()
        notify(src, ('Véhicule %s supprimé'):format(plate), 'success')
        staffLog(src, ('a supprimé le véhicule %s'):format(plate))
        TriggerClientEvent('pop_admin:vehicleDeleted', src, plate)
    end)
end)

-- =====================================================================
--  ACTIONS VÉHICULE (options admin ox_target)
-- =====================================================================
local VEHICLE_FIX = { repair = 'réparé', clean = 'nettoyé', flip = 'remis sur ses roues', fuel = 'fait le plein de' }

RegisterNetEvent('pop_admin:vehicleAction', function(action, netId)
    local src = source
    if not Need(src, 'vehicles') then return end
    netId = tonumber(netId)
    if not netId then return end
    local veh = NetworkGetEntityFromNetworkId(netId)
    if not veh or veh == 0 or not DoesEntityExist(veh) or GetEntityType(veh) ~= 2 then return end
    if #(GetEntityCoords(GetPlayerPed(src)) - GetEntityCoords(veh)) > 15.0 then return end

    local plate = string.upper(string.gsub(GetVehicleNumberPlateText(veh) or '', '%s+', ''))

    if VEHICLE_FIX[action] then
        TriggerClientEvent('pop_admin:vehicleFix', NetworkGetEntityOwner(veh), action, netId)
        notify(src, ('Véhicule %s : %s'):format(plate, action == 'fuel' and 'plein fait' or VEHICLE_FIX[action]), 'success')
        staffLog(src, ('a %s le véhicule %s'):format(VEHICLE_FIX[action], plate))

    elseif action == 'unlock' then
        SetVehicleDoorsLocked(veh, 1)
        TriggerClientEvent('vehicle_keys:client:syncLockState', -1, netId, false)
        notify(src, ('Véhicule %s déverrouillé'):format(plate), 'success')
        staffLog(src, ('a déverrouillé le véhicule %s'):format(plate))

    elseif action == 'delete' then
        DeleteEntity(veh)
        if plate ~= '' then
            MySQL.update('DELETE FROM persistent_vehicles WHERE plate = ?', { plate })
        end
        notify(src, ('Véhicule %s supprimé'):format(plate), 'success')
        staffLog(src, ('a supprimé le véhicule %s'):format(plate))
    end
end)

-- =====================================================================
--  JOBS (catalogue, lu depuis la DB)
-- =====================================================================
local function sendJobs(target)
    MySQL.query('SELECT name, label FROM jobs ORDER BY label ASC', {}, function(jobsRows)
        local jobs, byName = {}, {}
        if type(jobsRows) == 'table' then
            for _, row in ipairs(jobsRows) do
                local j = { name = row.name, label = row.label or row.name, grades = {} }
                jobs[#jobs + 1] = j
                byName[row.name] = j
            end
        end
        MySQL.query('SELECT job_name, grade, label FROM job_grades ORDER BY grade ASC', {}, function(gradeRows)
            if type(gradeRows) == 'table' then
                for _, row in ipairs(gradeRows) do
                    local owner = byName[row.job_name]
                    if owner then
                        owner.grades[#owner.grades + 1] = {
                            grade = tonumber(row.grade) or 0,
                            label = row.label or tostring(row.grade),
                        }
                    end
                end
            end
            TriggerClientEvent('pop_admin:receiveJobs', target, jobs)
        end)
    end)
end

RegisterNetEvent('pop_admin:requestJobs', function()
    local src = source
    if not Need(src, 'menu') then return end
    sendJobs(src)
end)

local function refreshJobsAndReply(src)
    if type(ESX.RefreshJobs) == 'function' then pcall(ESX.RefreshJobs) end
    SetTimeout(500, function() sendJobs(src) end)
end

RegisterNetEvent('pop_admin:jobSetSelf', function(jobName, grade)
    local src = source
    if not Need(src, 'jobs.manage') then return end
    grade = tonumber(grade) or 0
    if not ESX.DoesJobExist(jobName, grade) then
        notify(src, 'Job/grade invalide', 'error'); return
    end
    local xPlayer = ESX.GetPlayerFromId(src)
    if xPlayer then
        xPlayer.setJob(jobName, grade)
        notify(src, ('Vous êtes : %s (%d)'):format(jobName, grade), 'success')
    end
end)

RegisterNetEvent('pop_admin:jobCreate', function(name, label)
    local src = source
    if not Need(src, 'jobs.manage') then return end
    if type(name) ~= 'string' or name == '' or type(label) ~= 'string' or label == '' then return end
    name = name:gsub('%s+', ''):lower()
    MySQL.update('INSERT IGNORE INTO jobs (name, label) VALUES (?, ?)', { name, label }, function()
        MySQL.update("INSERT IGNORE INTO job_grades (job_name, grade, name, label, salary) VALUES (?, 0, 'recrue', 'Recrue', 100)", { name }, function()
            MySQL.update("INSERT IGNORE INTO job_grades (job_name, grade, name, label, salary) VALUES (?, 4, 'boss', 'Patron', 1000)", { name }, function()
                MySQL.update('INSERT IGNORE INTO addon_account (name, label, shared) VALUES (?, ?, 1)', { 'society_' .. name, label })
                MySQL.update('INSERT IGNORE INTO addon_account_data (account_name, money, owner) VALUES (?, 0, NULL)', { 'society_' .. name })
                if ESX.Jobs then
                    ESX.Jobs[name] = { label = label, grades = {
                        ['0'] = { job_name = name, grade = 0, name = 'recrue', label = 'Recrue', salary = 100, skin_male = {}, skin_female = {} },
                        ['4'] = { job_name = name, grade = 4, name = 'boss', label = 'Patron', salary = 1000, skin_male = {}, skin_female = {} },
                    } }
                end
                notify(src, ('Job créé : %s'):format(label), 'success')
                refreshJobsAndReply(src)
            end)
        end)
    end)
end)

RegisterNetEvent('pop_admin:jobAddGrade', function(jobName, level, gname, glabel, salary)
    local src = source
    if not Need(src, 'jobs.manage') then return end
    if type(jobName) ~= 'string' or jobName == '' then return end
    level = tonumber(level) or 0
    salary = tonumber(salary) or 0
    if type(gname) ~= 'string' or gname == '' or type(glabel) ~= 'string' or glabel == '' then return end
    MySQL.update('DELETE FROM job_grades WHERE job_name = ? AND grade = ?', { jobName, level }, function()
        MySQL.update("INSERT INTO job_grades (job_name, grade, name, label, salary, skin_male, skin_female) VALUES (?, ?, ?, ?, ?, '{}', '{}')",
            { jobName, level, gname, glabel, salary }, function()
            if ESX.Jobs and ESX.Jobs[jobName] then
                ESX.Jobs[jobName].grades = ESX.Jobs[jobName].grades or {}
                ESX.Jobs[jobName].grades[tostring(level)] = {
                    job_name = jobName, grade = level, name = gname, label = glabel,
                    salary = salary, skin_male = {}, skin_female = {},
                }
            end
            notify(src, ('Grade ajouté : %s (%d)'):format(glabel, level), 'success')
            refreshJobsAndReply(src)
        end)
    end)
end)

RegisterNetEvent('pop_admin:jobSociety', function(jobName, amount)
    local src = source
    if not Need(src, 'jobs.manage') then return end
    if type(jobName) ~= 'string' or jobName == '' then return end
    amount = tonumber(amount) or 0
    if amount <= 0 then return end
    local accountName = 'society_' .. jobName
    local done = false
    TriggerEvent('esx_addonaccount:getSharedAccount', accountName, function(account)
        if account then account.addMoney(amount); done = true end
    end)
    if not done then
        MySQL.update('INSERT INTO addon_account_data (account_name, money, owner) VALUES (?, ?, NULL) ON DUPLICATE KEY UPDATE money = money + ?',
            { accountName, amount, amount })
    end
    notify(src, ('+%d$ → %s'):format(amount, accountName), 'success')
    Discord.Log('money', 'Argent de société', {
        { name = 'Staff', value = Discord.Who(src) },
        { name = 'Compte', value = accountName, inline = true },
        { name = 'Montant', value = ('+%s'):format(amount), inline = true },
    })
end)

RegisterNetEvent('pop_admin:jobDelete', function(jobName)
    local src = source
    if not Need(src, 'jobs.manage') then return end
    if type(jobName) ~= 'string' or jobName == '' then return end
    jobName = jobName:lower()
    if jobName == 'unemployed' then
        notify(src, "Le job 'unemployed' ne peut pas être supprimé", 'error'); return
    end
    local accountName = 'society_' .. jobName
    MySQL.update("UPDATE users SET job = 'unemployed', job_grade = 0 WHERE job = ?", { jobName }, function()
        MySQL.update('DELETE FROM job_grades WHERE job_name = ?', { jobName }, function()
            MySQL.update('DELETE FROM jobs WHERE name = ?', { jobName }, function()
                MySQL.update('DELETE FROM addon_account_data WHERE account_name = ?', { accountName })
                MySQL.update('DELETE FROM addon_account WHERE name = ?', { accountName })
                if ESX.Jobs then ESX.Jobs[jobName] = nil end
                for _, pid in ipairs(GetPlayers()) do
                    local xp = ESX.GetPlayerFromId(tonumber(pid))
                    if xp and xp.job and xp.job.name == jobName then
                        pcall(function() xp.setJob('unemployed', 0) end)
                    end
                end
                notify(src, ('Job supprimé : %s'):format(jobName), 'success')
                refreshJobsAndReply(src)
            end)
        end)
    end)
end)

-- =====================================================================
--  DIAGNOSTIC « Cleaning stale player entry » (ESX bloqué à la connexion)
--  Si un joueur déconnecté est encore en mémoire ESX 20 s plus tard, c'est que
--  la sauvegarde ESX de fin de session échoue en boucle. On rejoue chaque étape
--  de cette sauvegarde pour trouver laquelle plante, et on l'écrit dans
--  diag_save.log (lisible depuis GitHub, outil serveur « logs »).
-- =====================================================================
local function diagWrite(lines)
    local old = LoadResourceFile(resName, 'diag_save.log') or ''
    local text = old .. table.concat(lines, '\n') .. '\n\n'
    if #text > 60000 then text = text:sub(-60000) end
    SaveResourceFile(resName, 'diag_save.log', text, -1)
end

AddEventHandler('playerDropped', function(reason)
    local src = source
    local xPlayer = ESX.GetPlayerFromId(src)
    if not xPlayer then return end
    local identifier, name = xPlayer.identifier, xPlayer.getName()
    SetTimeout(20000, function()
        local stale = ESX.GetPlayerFromIdentifier(identifier)
        if not stale then return end
        local lines = { ('[%s] Joueur encore en mémoire ESX 20 s après sa déconnexion : %s (raison : %s)'):format(os.date('%Y-%m-%d %H:%M:%S'), tostring(name), tostring(reason)) }
        local steps = {
            { 'accounts', function() return json.encode(stale.getAccounts(true)) end },
            { 'job', function() return tostring(stale.job and stale.job.name) .. ' / ' .. tostring(stale.job and stale.job.grade) end },
            { 'group', function() return tostring(stale.group) end },
            { 'coords', function() return json.encode(stale.getCoords(false, true)) end },
            { 'inventory', function() return json.encode(stale.getInventory(true)) end },
            { 'loadout', function() return json.encode(stale.getLoadout(true)) end },
            { 'metadata', function() return json.encode(stale.getMeta()) end },
            { 'pendingOps', function() return tostring(stale.getPendingAccountOperations and stale.getPendingAccountOperations()) end },
        }
        for _, step in ipairs(steps) do
            local ok, res = pcall(step[2])
            local value = tostring(res)
            if #value > 300 then value = value:sub(1, 300) .. '…' end
            lines[#lines + 1] = ('  %s : %s %s'):format(step[1], ok and 'OK' or 'ERREUR', value)
        end
        print('^1[pop_admin] DIAG sauvegarde ESX bloquée :^7\n' .. table.concat(lines, '\n'))
        diagWrite(lines)
    end)
end)

-- Test de la sauvegarde ESX (lecture seule) : 60 s après le chargement d'un joueur,
-- on prépare les mêmes données qu'ESX et on vérifie les colonnes, résultat dans diag_save.log.
AddEventHandler('esx:playerLoaded', function(playerId)
    SetTimeout(60000, function()
        local xPlayer = ESX.GetPlayerFromId(playerId)
        if not xPlayer then return end
        local okParams, params = pcall(function()
            return {
                json.encode(xPlayer.getAccounts(true)), xPlayer.job.name, xPlayer.job.grade, xPlayer.group,
                json.encode(xPlayer.getCoords(false, true)), json.encode(xPlayer.getInventory(true)),
                json.encode(xPlayer.getLoadout(true)), json.encode(xPlayer.getMeta()), xPlayer.identifier,
            }
        end)
        local line
        if not okParams then
            line = ('ERREUR en préparant la sauvegarde : %s'):format(tostring(params))
        else
            -- Lecture seule : vérifie que toutes les colonnes de la sauvegarde ESX existent
            -- et que les données se convertissent bien, sans rien réécrire.
            local ok, res = pcall(MySQL.single.await, 'SELECT `accounts`, `job`, `job_grade`, `group`, `position`, `inventory`, `loadout`, `metadata` FROM `users` WHERE `identifier` = ?', { xPlayer.identifier })
            line = ok and (res and 'colonnes OK, données convertibles' or 'joueur introuvable en base') or ('ERREUR SQL : %s'):format(tostring(res))
        end
        diagWrite({ ('[%s] Test sauvegarde ESX pour %s (groupe %s) : %s'):format(os.date('%Y-%m-%d %H:%M:%S'), xPlayer.getName(), tostring(xPlayer.group), line) })
    end)
end)
