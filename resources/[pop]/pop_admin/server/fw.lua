-- pop_admin : seul point d'accès au framework pour les fichiers serveur.
-- Les données joueur passent par Bridge.* (bridge/server.lua). Ce que le Bridge ne fournit pas
-- (groupes, jobs, téléport/gel/mort façon framework, diagnostic ESX) est isolé plus bas,
-- dans le bloc « FRAMEWORK DIRECT ».
-- luacheck: globals FW

FW = {}

local RES = GetCurrentResourceName()

local function started(name)
    return GetResourceState(name) == 'started'
end

-- Nettoie un texte libre : caractères de contrôle et < > retirés, espaces de bord retirés,
-- coupé à `max` caractères (UTF-8 sûr).
function FW.Clean(s, max)
    if type(s) ~= 'string' and type(s) ~= 'number' then return '' end
    s = tostring(s):gsub('[%c<>]', ''):gsub('^%s+', ''):gsub('%s+$', '')
    if max and (utf8.len(s) or #s) > max then
        local stop = utf8.offset(s, max + 1)
        s = stop and s:sub(1, stop - 1) or s:sub(1, max)
    end
    return s
end

-- Longueur en caractères (UTF-8), repli en octets si la chaîne est invalide.
function FW.Len(s)
    return utf8.len(s) or #s
end

-- Nom du personnage (framework) ; nil si inconnu.
function FW.Name(src)
    src = tonumber(src)
    if not src or src <= 0 then return nil end
    local ok, name = pcall(Bridge.GetName, src)
    name = FW.Clean(ok and name or nil, 80)
    return name ~= '' and name or nil
end

-- License Rockstar (identité v2 : sanctions, reports, téléportations).
function FW.License(src)
    src = tonumber(src)
    if not src or src <= 0 then return nil end
    local lic = GetPlayerIdentifierByType(tostring(src), 'license')
    if lic and lic ~= '' then return lic:lower() end
    for _, id in ipairs(GetPlayerIdentifiers(tostring(src)) or {}) do
        if id:sub(1, 8) == 'license:' or id:sub(1, 9) == 'license2:' then return id:lower() end
    end
    return nil
end

-- Nom FiveM (jamais nil).
function FW.PlayerName(src)
    local name = src and GetPlayerName(tostring(src))
    name = FW.Clean(name, 80)
    return name ~= '' and name or ('ID ' .. tostring(src))
end

-- Identifiant Discord numérique (sans préfixe) ou nil.
function FW.DiscordId(src)
    local id = GetPlayerIdentifierByType(tostring(src), 'discord')
    id = id and id:match('^discord:(%d+)$')
    return id
end

-- Tous les identifiants du joueur, en minuscules (pour les bans).
function FW.Identifiers(src)
    local out = {}
    for _, id in ipairs(GetPlayerIdentifiers(tostring(src)) or {}) do out[#out + 1] = id:lower() end
    return out
end

-- Vrai si l'ID serveur correspond à un joueur connecté.
function FW.Online(src)
    src = tonumber(src)
    return src ~= nil and src > 0 and GetPlayerName(tostring(src)) ~= nil
end

-- ID serveur du joueur connecté ayant cette license, ou nil.
function FW.FindByLicense(license)
    if not license then return nil end
    for _, p in ipairs(GetPlayers()) do
        local s = tonumber(p)
        if s and FW.License(s) == license then return s end
    end
    return nil
end

-- =============================================
-- FRAMEWORK DIRECT (isolé ici) : ce que le Bridge ne fournit pas.
--  * groupe staff du joueur (lecture / écriture) ;
--  * jobs : existence, changement, catalogue, création / grades / suppression (tables ESX) ;
--  * compte de société (esx_addonaccount, Renewed-Banking, qb-banking, qb-management) ;
--  * téléport, gel et mort par les events ESX (comportement d'origine), events pop_admin ailleurs ;
--  * diagnostic de la sauvegarde ESX (diag_save.log).
-- Branches esx / qbcore / qbox ; en standalone : valeur neutre ou false (message « non disponible »),
-- jamais d'erreur. Le SQL sur les tables ESX (users, jobs, job_grades, addon_account*) n'est lancé
-- qu'avec ESX.
-- =============================================
local FWK = Bridge.Framework
local IS_ESX = FWK == 'esx'
local IS_QB = FWK == 'qbcore'
local IS_QBX = FWK == 'qbox'

local ESXObj, QBObj
if IS_ESX then
    local ok, obj = pcall(function() return exports['es_extended']:getSharedObject() end)
    if ok then ESXObj = obj end
elseif IS_QB then
    local ok, obj = pcall(function() return exports['qb-core']:GetCoreObject() end)
    if ok then QBObj = obj end
end

-- Groupes reconnus, du plus haut au plus bas (même ordre que le rang de « setgroup »).
local GROUP_ORDER = { 'owner', 'superadmin', 'admin', 'mod' }
-- NOTE: QBCore nomme 'god' son niveau le plus haut : traité comme 'superadmin'.
local GROUP_ALIAS = { god = 'superadmin' }

-- Vrai si ce framework gère des groupes que pop_admin peut modifier.
function FW.CanSetGroup()
    return IS_ESX or IS_QB
end

--- Groupe du joueur ('user' si aucun). ESX : getGroup() ; QBCore : permission QB ;
--- Qbox et standalone (et repli QBCore) : ACE group.<groupe>.
function FW.GetGroup(src)
    src = tonumber(src)
    if not src then return 'user' end
    if IS_ESX then
        local x = ESXObj and ESXObj.GetPlayerFromId(src)
        return (x and x.getGroup and x.getGroup()) or 'user'
    end
    if IS_QB and QBObj then
        local ok, perm = pcall(QBObj.Functions.GetPermission, src)
        if ok then
            -- Ancien QBCore : chaîne ; récent : table { [groupe] = true }.
            if type(perm) == 'string' and perm ~= '' then
                return GROUP_ALIAS[perm] or perm
            elseif type(perm) == 'table' then
                if perm.god then return GROUP_ALIAS.god end
                for _, g in ipairs(GROUP_ORDER) do if perm[g] then return g end end
            end
        end
    end
    for _, g in ipairs(GROUP_ORDER) do
        if IsPlayerAceAllowed(src, 'group.' .. g) then return g end
    end
    return 'user'
end

--- Change le groupe d'un joueur connecté. Renvoie true si c'est fait (false : non géré par ce framework).
function FW.SetGroup(src, group)
    src = tonumber(src)
    if not src then return false end
    if IS_ESX then
        local x = ESXObj and ESXObj.GetPlayerFromId(src)
        if not x then return false end
        x.setGroup(group)
        -- Enregistré tout de suite en base : ESX ne sauvegarde qu'à la déconnexion
        -- ou toutes les 10 min, donc un restart juste après faisait perdre le groupe.
        MySQL.update('UPDATE `users` SET `group` = ? WHERE `identifier` = ?', { group, x.identifier })
        return true
    end
    if IS_QB and QBObj then
        local ok = pcall(function()
            if group == 'user' then
                QBObj.Functions.RemovePermission(src)
            else
                QBObj.Functions.AddPermission(src, group)
            end
        end)
        return ok
    end
    -- Qbox / standalone : groupes gérés par les ACE de server.cfg.
    return false
end

--- Téléporte un joueur (ESX : setCoords d'origine ; ailleurs : event client pop_admin).
function FW.SetCoords(src, coords)
    if IS_ESX then
        local x = ESXObj and ESXObj.GetPlayerFromId(src)
        if x then x.setCoords(coords) return end
    end
    TriggerClientEvent('pop_admin:fw:teleport', src, { x = coords.x, y = coords.y, z = coords.z })
end

--- Gèle / dégèle un joueur. state = 'freeze' | 'unfreeze'.
function FW.Freeze(src, state)
    if IS_ESX then
        TriggerClientEvent('esx:freezePlayer', src, state)
        return
    end
    TriggerClientEvent('pop_admin:fw:freeze', src, state == 'freeze')
end

--- Tue un joueur.
function FW.Kill(src)
    if IS_ESX then
        TriggerClientEvent('esx:killPlayer', src)
        return
    end
    TriggerClientEvent('pop_admin:fw:kill', src)
end

-- Jobs du framework (QBCore : Shared.Jobs ; Qbox : GetJobs), ou nil.
local function sharedJobs()
    local ok, jobs = pcall(function()
        if IS_QBX then return exports.qbx_core:GetJobs() end
        if IS_QB and QBObj then return QBObj.Shared.Jobs end
        return nil
    end)
    return ok and type(jobs) == 'table' and jobs or nil
end

--- Vrai si le job (et le grade) existe.
function FW.JobExists(name, grade)
    if type(name) ~= 'string' or name == '' then return false end
    grade = tonumber(grade) or 0
    if IS_ESX then
        return ESXObj ~= nil and ESXObj.DoesJobExist(name, grade) == true
    end
    local jobs = sharedJobs()
    local job = jobs and jobs[name]
    if type(job) ~= 'table' then return false end
    if type(job.grades) ~= 'table' then return true end
    return job.grades[grade] ~= nil or job.grades[tostring(grade)] ~= nil
end

--- Change le job d'un joueur connecté. Renvoie true si c'est fait.
function FW.SetJob(src, name, grade)
    local p = Bridge.GetPlayer(src)
    if not p then return false end
    if IS_ESX then
        p.setJob(name, grade)
        return true
    end
    if (IS_QB or IS_QBX) and p.Functions and p.Functions.SetJob then
        return (pcall(p.Functions.SetJob, name, grade))
    end
    return false
end

--- Catalogue des jobs : cb({ { name, label, grades = { { grade, label } } } }), trié par libellé.
function FW.ListJobs(cb)
    if IS_ESX then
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
                cb(jobs)
            end)
        end)
        return
    end
    local jobs = {}
    for name, j in pairs(sharedJobs() or {}) do
        if type(j) == 'table' then
            local grades = {}
            for g, gd in pairs(j.grades or {}) do
                local level = tonumber(g)
                if level then
                    grades[#grades + 1] = { grade = level, label = type(gd) == 'table' and (gd.name or gd.label) or tostring(level) }
                end
            end
            table.sort(grades, function(a, b) return a.grade < b.grade end)
            jobs[#jobs + 1] = { name = name, label = j.label or name, grades = grades }
        end
    end
    table.sort(jobs, function(a, b) return tostring(a.label) < tostring(b.label) end)
    cb(jobs)
end

--- Recharge les jobs du framework après une modification (ESX seulement).
function FW.RefreshJobs()
    if IS_ESX and ESXObj and type(ESXObj.RefreshJobs) == 'function' then pcall(ESXObj.RefreshJobs) end
end

--- Vrai si les jobs peuvent être créés / modifiés / supprimés en base (tables ESX).
function FW.JobsEditable()
    return IS_ESX
end

--- Crée un job (grades 0 « recrue » et 4 « boss ») et son compte de société. ESX seulement.
function FW.CreateJob(name, label, cb)
    if not IS_ESX then return cb(false) end
    MySQL.update('INSERT IGNORE INTO jobs (name, label) VALUES (?, ?)', { name, label }, function()
        MySQL.update("INSERT IGNORE INTO job_grades (job_name, grade, name, label, salary) VALUES (?, 0, 'recrue', ?, 100)", { name, L('grade_recruit') }, function()
            MySQL.update("INSERT IGNORE INTO job_grades (job_name, grade, name, label, salary) VALUES (?, 4, 'boss', ?, 1000)", { name, L('grade_boss') }, function()
                MySQL.update('INSERT IGNORE INTO addon_account (name, label, shared) VALUES (?, ?, 1)', { 'society_' .. name, label })
                MySQL.update('INSERT IGNORE INTO addon_account_data (account_name, money, owner) VALUES (?, 0, NULL)', { 'society_' .. name })
                if ESXObj and ESXObj.Jobs then
                    ESXObj.Jobs[name] = { label = label, grades = {
                        ['0'] = { job_name = name, grade = 0, name = 'recrue', label = L('grade_recruit'), salary = 100, skin_male = {}, skin_female = {} },
                        ['4'] = { job_name = name, grade = 4, name = 'boss', label = L('grade_boss'), salary = 1000, skin_male = {}, skin_female = {} },
                    } }
                end
                cb(true)
            end)
        end)
    end)
end

--- Ajoute ou remplace un grade. ESX seulement.
function FW.AddJobGrade(jobName, level, gname, glabel, salary, cb)
    if not IS_ESX then return cb(false) end
    MySQL.update('DELETE FROM job_grades WHERE job_name = ? AND grade = ?', { jobName, level }, function()
        MySQL.update("INSERT INTO job_grades (job_name, grade, name, label, salary, skin_male, skin_female) VALUES (?, ?, ?, ?, ?, '{}', '{}')",
            { jobName, level, gname, glabel, salary }, function()
            if ESXObj and ESXObj.Jobs and ESXObj.Jobs[jobName] then
                ESXObj.Jobs[jobName].grades = ESXObj.Jobs[jobName].grades or {}
                ESXObj.Jobs[jobName].grades[tostring(level)] = {
                    job_name = jobName, grade = level, name = gname, label = glabel,
                    salary = salary, skin_male = {}, skin_female = {},
                }
            end
            cb(true)
        end)
    end)
end

--- Ajoute de l'argent au compte de société 'society_<job>'. Renvoie true si c'est fait.
function FW.AddSocietyMoney(accountName, amount)
    if IS_ESX then
        local done = false
        TriggerEvent('esx_addonaccount:getSharedAccount', accountName, function(account)
            if account then account.addMoney(amount); done = true end
        end)
        if not done then
            MySQL.update('INSERT INTO addon_account_data (account_name, money, owner) VALUES (?, ?, NULL) ON DUPLICATE KEY UPDATE money = money + ?',
                { accountName, amount, amount })
        end
        return true
    end
    if not (IS_QB or IS_QBX) then return false end
    local society = tostring(accountName):gsub('^society_', '')
    local ok, res = pcall(function()
        if started('Renewed-Banking') then return exports['Renewed-Banking']:addAccountMoney(society, amount) end
        if started('qb-banking') then return exports['qb-banking']:AddMoney(society, amount, RES) end
        if started('qb-management') then return exports['qb-management']:AddMoney(society, amount) end
        return false
    end)
    return ok and res ~= false
end

--- Supprime un job (joueurs remis 'unemployed', grades et compte de société). ESX seulement.
function FW.DeleteJob(jobName, cb)
    if not IS_ESX then return cb(false) end
    local accountName = 'society_' .. jobName
    MySQL.update("UPDATE users SET job = 'unemployed', job_grade = 0 WHERE job = ?", { jobName }, function()
        MySQL.update('DELETE FROM job_grades WHERE job_name = ?', { jobName }, function()
            MySQL.update('DELETE FROM jobs WHERE name = ?', { jobName }, function()
                MySQL.update('DELETE FROM addon_account_data WHERE account_name = ?', { accountName })
                MySQL.update('DELETE FROM addon_account WHERE name = ?', { accountName })
                if ESXObj and ESXObj.Jobs then ESXObj.Jobs[jobName] = nil end
                for _, pid in ipairs(GetPlayers()) do
                    local xp = ESXObj and ESXObj.GetPlayerFromId(tonumber(pid))
                    if xp and xp.job and xp.job.name == jobName then
                        pcall(function() xp.setJob('unemployed', 0) end)
                    end
                end
                cb(true)
            end)
        end)
    end)
end

-- ---------------------------------------------------------------------
--  DIAGNOSTIC « Cleaning stale player entry » (ESX bloqué à la connexion), ESX seulement.
--  Si un joueur déconnecté est encore en mémoire ESX 20 s plus tard, c'est que
--  la sauvegarde ESX de fin de session échoue en boucle. On rejoue chaque étape
--  de cette sauvegarde pour trouver laquelle plante, et on l'écrit dans
--  diag_save.log (lisible depuis GitHub, outil serveur « logs »).
-- ---------------------------------------------------------------------
if IS_ESX and ESXObj then
    local ESX = ESXObj

    local function diagWrite(lines)
        local old = LoadResourceFile(RES, 'diag_save.log') or ''
        local text = old .. table.concat(lines, '\n') .. '\n\n'
        if #text > 60000 then text = text:sub(-60000) end
        SaveResourceFile(RES, 'diag_save.log', text, -1)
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
end
-- =============================================
-- FIN FRAMEWORK DIRECT
-- =============================================
