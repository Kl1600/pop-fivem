-- luacheck: globals Need GetTimeWeatherState Roles Staff Sanctions Discord FW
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
    if Roles.Has(src, 'menu') then TriggerClientEvent('pop_admin:notify', src, L('no_permission'), 'error') end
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

-- Identifiant principal servant de clé de stockage (identifiant du framework, sinon license:).
local function getMainIdentifier(src)
    local fwId = Bridge.GetIdentifier(src)
    if fwId and fwId ~= '' then return fwId end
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
    if not id then notify(src, L('ident_not_found'), 'error'); return end

    local label = tostring(payload.label or ''):gsub('^%s+', ''):gsub('%s+$', '')
    label = label:sub(1, 40)
    if label == '' then label = L('char_default_label', os.date('%d/%m %H:%M')) end

    staffChars[id] = staffChars[id] or {}
    local nextId = 1
    for _, c in ipairs(staffChars[id]) do
        if tonumber(c.id) and c.id >= nextId then nextId = c.id + 1 end
    end

    staffChars[id][#staffChars[id] + 1] = {
        id      = nextId,
        label   = label,
        name    = Bridge.GetName(src),
        sex     = payload.skin.sex,
        skin    = payload.skin,
        savedAt = os.time(),
    }
    saveStaffChars()
    notify(src, L('char_saved', label), 'success')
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
    notify(src, L('char_deleted'), 'success')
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
    if r:find('banni') or r:find('banned') then return 'ban', L('drop_ban') end
    if r:find('expuls') or r:find('kick') then return 'kick', L('drop_kick') end
    if r:find('crash') then return 'crash', L('drop_crash') end
    if r:find('timed out') or r:find('timeout') or r:find('connection') then return 'timeout', L('drop_timeout') end
    if r:find('exiting') or r:find('disconnect') or r:find('quit') then return 'quit', L('drop_quit') end
    return 'other', L('drop_other')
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
    if clean == '' then clean = L('reason_default_' .. kind) end
    if kind ~= 'warn' then
        markKickBan(targetSrc, kind, authorSrc > 0 and FW.PlayerName(authorSrc) or L('console'), clean)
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
    local name = GetPlayerName(src) or L('player_n', src)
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
        if mark.kind == 'ban' then cat, catLabel = 'ban', L('drop_ban')
        elseif mark.kind == 'kick' then cat, catLabel = 'kick', L('drop_kick') end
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
        { name = L('dlog_f_player'), value = FW.PlayerName(src) },
        { name = L('dlog_f_ids'), value = Discord.Ids(src) },
        { name = L('dlog_f_reason'), value = ('%s\n%s'):format(catLabel, FW.Clean(reason, 300)) },
    }
    if by then fields[#fields + 1] = { name = L('dlog_f_staff'), value = tostring(by) } end
    Discord.Log('connections', L('dlog_leave'), fields)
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
    notify(src, L('logs_cleared'), 'success')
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

-- Changement de groupe ESX (menu admin, /setgroup, txAdmin...) : on met à jour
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
    for _, id in ipairs(Bridge.GetPlayers()) do
        id = tonumber(id)
        local ped = GetPlayerPed(id)
        local coords = ped and GetEntityCoords(ped) or vector3(0, 0, 0)
        local job = Bridge.GetJob(id) or {}
        list[#list + 1] = {
            id        = id,
            name      = Bridge.GetName(id) or FW.PlayerName(id),
            job       = job.name,
            jobLabel  = job.label,
            grade     = job.gradeLabel,
            group     = FW.GetGroup(id),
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
-- ID serveur de la cible si son personnage est chargé, sinon nil.
local function getTarget(data)
    local id = tonumber(data.target)
    if not id or not Bridge.GetPlayer(id) then return nil end
    return id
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


-- Avertissement / expulsion / ban, dans l'ordre de la SPEC v2 §3.3 :
-- permission (déjà vérifiée) → cible en ligne → hiérarchie → motif / durée → Sanctions.Add → staffLog → action → notification.
local function sanction(src, kind, data)
    local target = tonumber(data.target)
    if not FW.Online(target) then notify(src, L('player_not_found'), 'error'); return end
    if aboveMe(src, target) then notify(src, L('target_above_level'), 'error'); return end
    local reason = FW.Clean(data.reason, 120)
    if reason == '' then reason = L('reason_default_' .. kind) end
    local minutes
    if kind == 'ban' then
        minutes = tonumber(data.minutes)
        if not minutes or not banDurationAllowed(minutes) then notify(src, L('invalid_duration'), 'error'); return end
    end
    local targetName = FW.Name(target) or FW.PlayerName(target)
    local id = Sanctions.Add(target, kind, reason, minutes, src)
    local byName = src == 0 and L('console') or FW.PlayerName(src)

    if kind == 'warn' then
        staffLog(src, L('slog_warn', targetName, reason))
        Sanctions.Apply(target, 'warn', reason, id)
        notify(src, L('warn_done', targetName), 'success')
    elseif kind == 'kick' then
        staffLog(src, L('slog_kick', targetName, reason))
        markKickBan(target, 'kick', byName, reason)
        Sanctions.Apply(target, 'kick', reason, id)
        notify(src, L('kick_done', targetName), 'success')
    else
        staffLog(src, L('slog_ban', targetName, reason))
        markKickBan(target, 'ban', byName, reason)
        Sanctions.Apply(target, 'ban', reason, id)
        notify(src, L('ban_done', targetName, Sanctions.Duration(minutes)), 'success')
    end
end

-- Logs Discord des actions argent / items.
local function moneyLog(src, who, account, amount)
    Discord.Log('money', L('dlog_money'), {
        { name = L('dlog_f_staff'), value = Discord.Who(src) },
        { name = L('dlog_f_player'), value = who },
        { name = L('dlog_f_account'), value = tostring(account), inline = true },
        { name = L('dlog_f_amount'), value = ('%s%s'):format(amount > 0 and '+' or '', amount), inline = true },
    })
end

local function itemLog(src, who, item, qty)
    Discord.Log('items', L('dlog_item'), {
        { name = L('dlog_f_staff'), value = Discord.Who(src) },
        { name = L('dlog_f_player'), value = who },
        { name = L('dlog_f_item'), value = tostring(item), inline = true },
        { name = L('dlog_f_qty'), value = tostring(qty), inline = true },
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

    -- Sanctions : indépendantes du framework (license Rockstar).
    if action == 'warn' or action == 'kick' or action == 'ban' then
        sanction(src, action, data)
        return
    end

    local tid = getTarget(data)
    if not tid then return end
    local tname = Bridge.GetName(tid) or FW.PlayerName(tid)

    if action == 'goto' then
        local c = GetEntityCoords(GetPlayerPed(tid))
        SetPlayerRoutingBucket(src, GetPlayerRoutingBucket(tid))
        FW.SetCoords(src, c)
        notify(src, L('goto_done', tname), 'success')
        staffLog(src, L('slog_goto', tname))

    elseif action == 'bring' then
        local c = GetEntityCoords(GetPlayerPed(src))
        SetPlayerRoutingBucket(tid, GetPlayerRoutingBucket(src))
        FW.SetCoords(tid, c)
        notify(src, L('bring_done', tname), 'success')
        staffLog(src, L('slog_bring', tname))

    elseif action == 'freeze' then
        FW.Freeze(tid, 'freeze')
        notify(src, L('freeze_done', tname), 'success')
        staffLog(src, L('slog_freeze', tname))

    elseif action == 'unfreeze' then
        FW.Freeze(tid, 'unfreeze')
        notify(src, L('unfreeze_done', tname), 'success')
        staffLog(src, L('slog_unfreeze', tname))

    elseif action == 'heal' then
        TriggerClientEvent('pop_admin:heal', tid)
        notify(src, L('heal_done', tname), 'success')
        staffLog(src, L('slog_heal', tname))

    elseif action == 'revive' then
        TriggerClientEvent('pop_admin:revive', tid)
        notify(src, L('revive_done', tname), 'success')
        staffLog(src, L('slog_revive', tname))

    elseif action == 'kill' then
        FW.Kill(tid)
        notify(src, L('kill_done', tname), 'success')
        staffLog(src, L('slog_kill', tname))

    elseif action == 'money' then
        local account = tostring(data.account or 'money')
        local amount = math.floor(tonumber(data.amount) or 0)
        if amount == 0 then return end
        -- Comptes du menu (money / bank / black_money) → comptes du Bridge (cash / bank / black).
        local bridgeAccount = ({ money = 'cash', bank = 'bank', black_money = 'black' })[account]
        if not bridgeAccount then notify(src, L('invalid_account'), 'error'); return end
        local ok
        if amount > 0 then
            ok = Bridge.AddMoney(tid, bridgeAccount, amount, 'pop_admin')
        else
            ok = Bridge.RemoveMoney(tid, bridgeAccount, -amount, 'pop_admin')
        end
        -- Avec pop_inventory, le cash est un objet de l'inventaire (géré par le Bridge).
        if bridgeAccount == 'cash' and Bridge.Inventory == 'pop_inventory' then
            notify(src, ok and ('%s : %s%s$ (cash)'):format(tname, amount > 0 and '+' or '', amount) or L('cash_not_enough'), ok and 'success' or 'error')
            if ok then
                staffLog(src, L(amount > 0 and 'slog_cash_give' or 'slog_cash_take', math.abs(amount), tname))
                moneyLog(src, Discord.Who(tid), 'cash', amount)
            end
            return
        end
        if not ok then notify(src, L('money_failed'), 'error'); return end
        notify(src, ('%s : %s%s%s'):format(tname, amount > 0 and '+' or '', amount, account), 'success')
        staffLog(src, L(amount > 0 and 'slog_money_give' or 'slog_money_take', math.abs(amount), account, tname))
        moneyLog(src, Discord.Who(tid), account, amount)

    elseif action == 'setjob' then
        if Bridge.Framework == 'standalone' then notify(src, L('fw_unsupported'), 'error'); return end
        local job = tostring(data.job or '')
        local grade = tonumber(data.grade) or 0
        if not FW.JobExists(job, grade) then
            notify(src, L('invalid_job'), 'error'); return
        end
        if not FW.SetJob(tid, job, grade) then notify(src, L('fw_unsupported'), 'error'); return end
        notify(src, ('%s → %s (%d)'):format(tname, job, grade), 'success')
        staffLog(src, L('slog_setjob', tname, job, grade))

    elseif action == 'setgroup' then
        local group = tostring(data.group or 'user')
        -- Hiérarchie : on ne peut ni donner un groupe supérieur ou égal au sien,
        -- ni modifier quelqu'un de rang supérieur ou égal (sauf owner / console).
        local RANK = { user = 0, mod = 1, admin = 2, superadmin = 3, owner = 4 }
        if RANK[group] == nil then notify(src, L('unknown_group'), 'error'); return end
        if not FW.CanSetGroup() then notify(src, L('fw_unsupported'), 'error'); return end
        local myRank = (src == 0) and 99 or (RANK[FW.GetGroup(src)] or 0)
        -- Admins listés dans la config ou ayant tous les droits ACE : rang maximal
        if src ~= 0 and (isIdentifierListed(src) or IsPlayerAceAllowed(src, 'command')) then myRank = 4 end
        if myRank < 4 and (RANK[group] >= myRank or (RANK[FW.GetGroup(tid)] or 0) >= myRank) and tid ~= src then
            notify(src, L('group_cant_assign'), 'error'); return
        end
        if myRank < 4 and tid == src and RANK[group] > myRank then
            notify(src, L('group_cant_promote'), 'error'); return
        end
        if not FW.SetGroup(tid, group) then notify(src, L('fw_unsupported'), 'error'); return end
        TriggerClientEvent('pop_admin:setAccess', tid, IsAdmin(tid), false, Roles.PermList(tid))
        notify(src, L('group_done', tname, group), 'success')
        staffLog(src, L('slog_group', tname, group))
        Discord.Log('roles', L('dlog_group'), {
            { name = L('dlog_f_staff'), value = Discord.Who(src) },
            { name = L('dlog_f_player'), value = Discord.Who(tid) },
            { name = L('dlog_f_role'), value = group, inline = true },
        })

    elseif action == 'info' then
        local job = Bridge.GetJob(tid) or {}
        -- Cash : objet de pop_inventory s'il tourne, sinon argent liquide du framework (Bridge).
        local cash = Bridge.GetMoney(tid, 'cash')
        local bank = Bridge.GetMoney(tid, 'bank')
        notify(src, L('player_info',
            tname, tid, job.label or '?', job.gradeLabel or '?',
            cash, bank), 'info')

    elseif action == 'giveitem' then
        local item = tostring(data.item or '')
        local qty = math.floor(tonumber(data.qty) or 1)
        if item == '' or qty < 1 or qty > 1000 then return end
        local ok = Bridge.AddItem(tid, item, qty)
        if not ok then
            notify(src, L('give_failed'), 'error')
        elseif Bridge.Inventory == 'pop_inventory' then
            notify(src, L('give_done_to', qty, item, tname), 'success')
            staffLog(src, L('slog_give', qty, item, tname))
            itemLog(src, Discord.Who(tid), item, qty)
        else
            notify(src, L('give_done', qty, item), 'success')
            itemLog(src, Discord.Who(tid), item, qty)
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
    if not Bridge.GetPlayer(src) then return end
    if not Bridge.AddItem(src, item, qty) then notify(src, L('give_failed'), 'error'); return end
    notify(src, L('give_received', qty, item), 'success')
    staffLog(src, L('slog_give_self', qty, item))
    itemLog(src, L('dlog_self'), item, qty)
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
    notify(src, L('time_set', timeWeather.hour, timeWeather.minute,
        timeWeather.frozen and L('time_frozen_tag') or L('time_real_tag')), 'success')
    staffLog(src, L('slog_time', timeWeather.hour, timeWeather.minute))
end)

RegisterNetEvent('pop_admin:freezeTime', function(frozen)
    local src = source
    if not Need(src, 'world') then return end
    timeWeather.frozen = frozen == true
    broadcastTimeWeather()
    notify(src, timeWeather.frozen and L('time_frozen') or L('time_real'), 'success')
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
    notify(src, L('weather_set', weather), 'success')
    staffLog(src, L('slog_weather', weather))
end)

RegisterNetEvent('pop_admin:setBlackout', function(state)
    local src = source
    if not Need(src, 'world') then return end
    timeWeather.blackout = state == true
    broadcastTimeWeather()
    notify(src, timeWeather.blackout and L('blackout_on') or L('blackout_off'), 'success')
end)

Bridge.OnPlayerLoaded(function(playerId)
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
        notify(src, L('veh_deleted_plate', plate), 'success')
        staffLog(src, L('slog_veh_delete', plate))
        TriggerClientEvent('pop_admin:vehicleDeleted', src, plate)
    end)
end)

-- =====================================================================
--  ACTIONS VÉHICULE (options admin ox_target)
-- =====================================================================
local VEHICLE_FIX = { repair = true, clean = true, flip = true, fuel = true }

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
        notify(src, L('veh_fix_done', plate, L('vfix_' .. action)), 'success')
        staffLog(src, L('slog_vfix_' .. action, plate))

    elseif action == 'unlock' then
        SetVehicleDoorsLocked(veh, 1)
        TriggerClientEvent('vehicle_keys:client:syncLockState', -1, netId, false)
        notify(src, L('veh_unlocked', plate), 'success')
        staffLog(src, L('slog_veh_unlock', plate))

    elseif action == 'delete' then
        DeleteEntity(veh)
        if plate ~= '' then
            MySQL.update('DELETE FROM persistent_vehicles WHERE plate = ?', { plate })
        end
        notify(src, L('veh_deleted_plate', plate), 'success')
        staffLog(src, L('slog_veh_delete', plate))
    end
end)

-- =====================================================================
--  JOBS (catalogue du framework : tables ESX, Shared.Jobs qb-core, jobs Qbox ; voir server/fw.lua)
-- =====================================================================
local function sendJobs(target)
    FW.ListJobs(function(jobs)
        TriggerClientEvent('pop_admin:receiveJobs', target, jobs)
    end)
end

RegisterNetEvent('pop_admin:requestJobs', function()
    local src = source
    if not Need(src, 'menu') then return end
    sendJobs(src)
end)

local function refreshJobsAndReply(src)
    FW.RefreshJobs()
    SetTimeout(500, function() sendJobs(src) end)
end

RegisterNetEvent('pop_admin:jobSetSelf', function(jobName, grade)
    local src = source
    if not Need(src, 'jobs.manage') then return end
    if Bridge.Framework == 'standalone' then notify(src, L('fw_unsupported'), 'error'); return end
    grade = tonumber(grade) or 0
    if not FW.JobExists(jobName, grade) then
        notify(src, L('invalid_job'), 'error'); return
    end
    if FW.SetJob(src, jobName, grade) then
        notify(src, L('job_self', jobName, grade), 'success')
    end
end)

RegisterNetEvent('pop_admin:jobCreate', function(name, label)
    local src = source
    if not Need(src, 'jobs.manage') then return end
    if type(name) ~= 'string' or name == '' or type(label) ~= 'string' or label == '' then return end
    if not FW.JobsEditable() then notify(src, L('fw_unsupported'), 'error'); return end
    name = name:gsub('%s+', ''):lower()
    FW.CreateJob(name, label, function()
        notify(src, L('job_created', label), 'success')
        refreshJobsAndReply(src)
    end)
end)

RegisterNetEvent('pop_admin:jobAddGrade', function(jobName, level, gname, glabel, salary)
    local src = source
    if not Need(src, 'jobs.manage') then return end
    if type(jobName) ~= 'string' or jobName == '' then return end
    level = tonumber(level) or 0
    salary = tonumber(salary) or 0
    if type(gname) ~= 'string' or gname == '' or type(glabel) ~= 'string' or glabel == '' then return end
    if not FW.JobsEditable() then notify(src, L('fw_unsupported'), 'error'); return end
    FW.AddJobGrade(jobName, level, gname, glabel, salary, function()
        notify(src, L('grade_added', glabel, level), 'success')
        refreshJobsAndReply(src)
    end)
end)

RegisterNetEvent('pop_admin:jobSociety', function(jobName, amount)
    local src = source
    if not Need(src, 'jobs.manage') then return end
    if type(jobName) ~= 'string' or jobName == '' then return end
    amount = tonumber(amount) or 0
    if amount <= 0 then return end
    local accountName = 'society_' .. jobName
    if not FW.AddSocietyMoney(accountName, amount) then notify(src, L('fw_unsupported'), 'error'); return end
    notify(src, ('+%d$ → %s'):format(amount, accountName), 'success')
    Discord.Log('money', L('dlog_society'), {
        { name = L('dlog_f_staff'), value = Discord.Who(src) },
        { name = L('dlog_f_account'), value = accountName, inline = true },
        { name = L('dlog_f_amount'), value = ('+%s'):format(amount), inline = true },
    })
end)

RegisterNetEvent('pop_admin:jobDelete', function(jobName)
    local src = source
    if not Need(src, 'jobs.manage') then return end
    if type(jobName) ~= 'string' or jobName == '' then return end
    jobName = jobName:lower()
    if jobName == 'unemployed' then
        notify(src, L('job_unemployed_protected'), 'error'); return
    end
    if not FW.JobsEditable() then notify(src, L('fw_unsupported'), 'error'); return end
    FW.DeleteJob(jobName, function()
        notify(src, L('job_deleted', jobName), 'success')
        refreshJobsAndReply(src)
    end)
end)

-- Diagnostic de la sauvegarde ESX (diag_save.log) : server/fw.lua, bloc FRAMEWORK DIRECT.
