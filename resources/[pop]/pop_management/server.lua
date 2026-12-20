print('^2[LAPTOP] Chargement du script serveur...^0')

Config = Config or {}
GlobalState.style80s = (Config.Style == '80s')
Config.DeliveryTime = Config.DeliveryTime or (60 * 60 * 1000)
Config.EnableDeliverySystem = Config.EnableDeliverySystem ~= false -- Default true unless explicitly false

-- =============================================
-- CATALOGUES SERVEUR (prix de référence)
-- Les prix sont lus depuis les fichiers NUI (html/config.js, html/app.js) pour
-- ne jamais faire confiance au prix envoyé par le client.
-- =============================================
local RES = GetCurrentResourceName()
local CarCatalog, YouToolCatalog = {}, {}

do
    local carsJs = LoadResourceFile(RES, 'html/config.js') or ''
    local starts = {}
    for pos, model in carsJs:gmatch("()model:%s*'([^']+)'") do
        starts[#starts + 1] = { pos = pos, model = model:lower() }
    end
    for i, s in ipairs(starts) do
        local seg = carsJs:sub(s.pos, (starts[i + 1] and starts[i + 1].pos - 1) or #carsJs)
        local price = tonumber(seg:match('price:%s*(%d+)'))
        if price then
            CarCatalog[s.model] = { price = price, job = seg:match("job:%s*'([^']+)'") }
        end
    end

    local appJs = LoadResourceFile(RES, 'html/app.js') or ''
    local block = appJs:match('const youToolConfig%s*=%s*(%b{})') or ''
    for line in block:gmatch('[^\n]+') do
        local model = line:match("model:%s*'([^']+)'")
        local price = tonumber(line:match('price:%s*(%d+)'))
        if model and price then
            local label = line:match("label:%s*'(.-)',%s*price")
            YouToolCatalog[model] = { price = price, label = label and label:gsub("\\'", "'") or model }
        end
    end
end

-- =============================================
-- FRAMEWORK DIRECT (isolé ici) : ce que le Bridge ne fournit pas.
--  * job au format d'origine { name, label, grade, grade_name, grade_label } :
--    la règle « patron » (grade_name 'boss') est gardée telle quelle ;
--  * changement de job et existence d'un grade ;
--  * comptes de société (esx_addonaccount, Renewed-Banking, qb-banking, qb-management).
-- Tout le reste passe par Bridge.* (bridge/server.lua).
-- =============================================
local function scalarAwait(query, params)
    local p = promise.new()
    exports.oxmysql:scalar(query, params, function(v) p:resolve(v or false) end)
    return Citizen.Await(p) or nil
end

local Fw = {}

local function started(name)
    return GetResourceState(name) == 'started'
end

local ESXObj
if Bridge.Framework == 'esx' then
    local ok, obj = pcall(function() return exports['es_extended']:getSharedObject() end)
    if ok then ESXObj = obj end
end

--- Job du joueur au format d'origine, ou nil s'il n'est pas chargé.
function Fw.GetJob(src)
    local p = Bridge.GetPlayer(src)
    if not p then return nil end
    if Bridge.Framework == 'esx' then
        local j = p.job
        if not j then return nil end
        return { name = j.name, label = j.label, grade = tonumber(j.grade) or 0, grade_name = j.grade_name, grade_label = j.grade_label }
    elseif Bridge.Framework == 'qbcore' or Bridge.Framework == 'qbox' then
        local j = p.PlayerData and p.PlayerData.job
        if not j then return nil end
        local g = type(j.grade) == 'table' and j.grade or { level = j.grade }
        -- NOTE: QBCore/Qbox marquent le patron par isboss (pas de nom de grade 'boss').
        return { name = j.name, label = j.label, grade = tonumber(g.level) or 0, grade_name = j.isboss and 'boss' or tostring(g.name or ''), grade_label = g.name or '' }
    end
    local j = Bridge.GetJob(src)
    return j and { name = j.name, label = j.label, grade = j.grade, grade_name = '', grade_label = j.gradeLabel } or nil
end

--- Change le job d'un joueur connecté. Renvoie true si c'est fait.
function Fw.SetJob(src, name, grade)
    local p = Bridge.GetPlayer(src)
    if not p then return false end
    if Bridge.Framework == 'esx' then
        p.setJob(name, grade)
        return true
    end
    if Bridge.Framework == 'qbox' then
        local ok, res = pcall(function() return exports.qbx_core:SetJob(src, name, grade) end)
        if ok and res ~= false then return true end
    end
    if (Bridge.Framework == 'qbcore' or Bridge.Framework == 'qbox') and p.Functions and p.Functions.SetJob then
        p.Functions.SetJob(name, grade)
        return true
    end
    return false
end

--- Faux seulement si le framework sait que ce job (ou ce grade) n'existe pas.
function Fw.JobExists(name, grade)
    if Bridge.Framework == 'esx' then
        return not (ESXObj and ESXObj.DoesJobExist) or ESXObj.DoesJobExist(name, grade) == true
    end
    local ok, job = pcall(function()
        if Bridge.Framework == 'qbox' then return exports.qbx_core:GetJob(name) end
        if Bridge.Framework == 'qbcore' then return exports['qb-core']:GetCoreObject().Shared.Jobs[name] end
        return false
    end)
    if not ok or job == false then return true end
    if job == nil then return false end
    if grade == nil or type(job.grades) ~= 'table' then return true end
    return job.grades[grade] ~= nil or job.grades[tostring(grade)] ~= nil
end

--- Compte de société : cb(account) avec account = { money, addMoney(n), removeMoney(n) } ou nil.
--- Même forme que esx_addonaccount ('society_<job>'), pour garder la logique d'origine.
function Fw.GetSocietyAccount(accountName, cb)
    if Bridge.Framework == 'esx' then
        TriggerEvent('esx_addonaccount:getSharedAccount', accountName, cb)
        return
    end
    local society = tostring(accountName):gsub('^society_', '')
    local api
    if started('Renewed-Banking') then
        local rb = exports['Renewed-Banking']
        api = {
            get = function() return rb:getAccountMoney(society) end,
            add = function(n) return rb:addAccountMoney(society, n) end,
            remove = function(n) return rb:removeAccountMoney(society, n) end,
        }
    elseif started('qb-banking') then
        local qb = exports['qb-banking']
        api = {
            get = function() return qb:GetAccountBalance(society) end,
            add = function(n) return qb:AddMoney(society, n, RES) end,
            remove = function(n) return qb:RemoveMoney(society, n, RES) end,
        }
    elseif started('qb-management') then
        local qm = exports['qb-management']
        api = {
            get = function() return qm:GetAccount(society) end,
            add = function(n) return qm:AddMoney(society, n) end,
            remove = function(n) return qm:RemoveMoney(society, n) end,
        }
    end
    if not api then return cb(nil) end
    local ok, money = pcall(api.get)
    if not ok or tonumber(money) == nil then return cb(nil) end
    cb({
        money = tonumber(money),
        addMoney = function(n) pcall(api.add, n) end,
        removeMoney = function(n) pcall(api.remove, n) end,
    })
end

--- Petit objet joueur (mêmes méthodes que l'ancien code) construit sur le Bridge.
function Fw.Player(src)
    src = tonumber(src)
    if not src or not Bridge.GetPlayer(src) then return nil end
    return {
        source = src,
        getJob = function() return Fw.GetJob(src) or { name = 'unemployed', label = '', grade = 0, grade_name = '', grade_label = '' } end,
        getName = function() return Bridge.GetName(src) or GetPlayerName(src) or '?' end,
        getIdentifier = function() return Bridge.GetIdentifier(src) end,
        setJob = function(name, grade) return Fw.SetJob(src, name, grade) end,
    }
end

--- Joueur connecté par identifiant (identifier ESX, citizenid QB, license standalone), ou nil.
function Fw.PlayerFromIdentifier(identifier)
    if not identifier then return nil end
    for _, src in ipairs(Bridge.GetPlayers()) do
        if Bridge.GetIdentifier(src) == identifier then return Fw.Player(src) end
    end
    return nil
end

-- ---------------------------------------------
-- Tables des frameworks (employés, casiers, véhicules, comptes hors ligne).
-- ESX : requêtes d'origine (users, jobs, owned_vehicles, addon_account_data), inchangées.
-- QBCore / Qbox : players (citizenid, charinfo JSON, job JSON), player_vehicles,
--   métiers depuis QBCore.Shared.Jobs / exports.qbx_core:GetJobs(), casiers dans pop_management_lockers.
-- Standalone : listes vides, aucune requête.
-- Toutes les requêtes sont préparées (?).
-- ---------------------------------------------
local IS_ESX = Bridge.Framework == 'esx'
local IS_QB = Bridge.Framework == 'qbcore' or Bridge.Framework == 'qbox'
local QB_JOB_NAME = "JSON_UNQUOTE(JSON_EXTRACT(p.job, '$.name'))"
local QB_FULLNAME = "CONCAT(JSON_UNQUOTE(JSON_EXTRACT(charinfo, '$.firstname')), ' ', JSON_UNQUOTE(JSON_EXTRACT(charinfo, '$.lastname')))"

-- player_vehicles : présence de la table, et clé étrangère citizenid -> players (Qbox).
local QbVeh = { ready = false, fk = false, license = false, hash = false, state = false }

local function decodeJson(v)
    if type(v) == 'table' then return v end
    if type(v) ~= 'string' or v == '' then return nil end
    local ok, r = pcall(json.decode, v)
    return ok and type(r) == 'table' and r or nil
end

--- Métiers du framework QB : { [name] = { label, grades = {...} } } ou nil.
function Fw.SharedJobs()
    local ok, jobs = pcall(function()
        if Bridge.Framework == 'qbox' then return exports.qbx_core:GetJobs() end
        if Bridge.Framework == 'qbcore' then return exports['qb-core']:GetCoreObject().Shared.Jobs end
        return nil
    end)
    return ok and type(jobs) == 'table' and jobs or nil
end

-- Grade QB (les clés sont '0' sur QBCore, 0 sur Qbox).
local function qbGrade(def, grade)
    local grades = def and def.grades
    if type(grades) ~= 'table' then return nil end
    return grades[grade] or grades[tostring(grade)]
end

--- Job QB complet (format de la colonne players.job) pour name/grade, ou nil si inconnu.
local function qbJobData(name, grade)
    local jobs = Fw.SharedJobs() or {}
    local def = jobs[name]
    local g = qbGrade(def, grade)
    if not g then
        if name ~= 'unemployed' then return nil end
        def, g = def or { label = 'Civilian', defaultDuty = true }, { name = 'Freelancer', payment = 10 }
    end
    return {
        name = name,
        label = def.label or name,
        payment = tonumber(g.payment) or 0,
        type = def.type,
        onduty = def.defaultDuty ~= false,
        isboss = g.isboss == true,
        bankAuth = g.bankAuth,
        grade = { name = g.name or tostring(grade), level = grade },
    }
end

-- Ligne employé au format ESX d'origine (+ gradeLabel affiché par la NUI).
local function qbEmployeeRow(citizenid, charinfo, job, matricule, code)
    local c = decodeJson(charinfo) or {}
    local j = decodeJson(job) or {}
    local g = type(j.grade) == 'table' and j.grade or { level = j.grade }
    return {
        identifier = citizenid,
        firstname = c.firstname or '',
        lastname = c.lastname or '',
        job = j.name,
        job_grade = tonumber(g.level) or 0,
        gradeLabel = g.name,
        matricule = matricule,
        code_casier = code,
    }
end

-- Employés QB : base de données, corrigée par les joueurs connectés (job à jour en mémoire).
local function qbEmployees(jobName, limit, withLockers, cb)
    local query, params
    if withLockers then
        query = 'SELECT p.citizenid, p.charinfo, p.job, l.matricule, l.code_casier FROM players p'
            .. ' LEFT JOIN pop_management_lockers l ON l.identifier = p.citizenid AND l.job = ?'
            .. ' WHERE ' .. QB_JOB_NAME .. ' = ?'
        params = { jobName, jobName }
    else
        query = 'SELECT p.citizenid, p.charinfo, p.job FROM players p WHERE ' .. QB_JOB_NAME .. ' = ?'
        params = { jobName }
    end
    if limit then query = query .. (' LIMIT %d'):format(limit) end
    exports.oxmysql:execute(query, params, function(rows)
        local list, byId = {}, {}
        for _, r in ipairs(rows or {}) do
            local e = qbEmployeeRow(r.citizenid, r.charinfo, r.job, r.matricule, r.code_casier)
            list[#list + 1] = e
            byId[e.identifier] = e
        end
        for _, src in ipairs(Bridge.GetPlayers()) do
            local p = Bridge.GetPlayer(src)
            local pd = p and p.PlayerData
            if pd and pd.citizenid then
                local e = byId[pd.citizenid]
                local onJob = pd.job and pd.job.name == jobName
                if onJob then
                    local live = qbEmployeeRow(pd.citizenid, pd.charinfo, pd.job, e and e.matricule, e and e.code_casier)
                    if e then
                        e.job_grade, e.gradeLabel = live.job_grade, live.gradeLabel
                    elseif not limit or #list < limit then
                        list[#list + 1] = live
                    end
                elseif e then
                    e.job = nil -- a changé de job depuis la dernière sauvegarde
                end
            end
        end
        local out = {}
        for _, e in ipairs(list) do
            if e.job == jobName then out[#out + 1] = e end
        end
        cb(out)
    end)
end

--- Employés de la société (écran SecuroServ) : identifier, firstname, lastname, job, job_grade, matricule, code_casier.
function Fw.GetEmployees(jobName, cb)
    if IS_ESX then
        exports.oxmysql:execute('SELECT identifier, firstname, lastname, job, job_grade, matricule, code_casier FROM users WHERE job = ? LIMIT 50', {jobName}, cb)
    elseif IS_QB then
        qbEmployees(jobName, 50, true, cb)
    else
        cb({})
    end
end

--- Membres d'un job (écran Gouv) : identifier, firstname, lastname, job, job_grade.
function Fw.GetJobMembers(jobName, cb)
    if IS_ESX then
        exports.oxmysql:execute('SELECT identifier, firstname, lastname, job, job_grade FROM users WHERE job = ?', {jobName}, cb)
    elseif IS_QB then
        qbEmployees(jobName, nil, false, cb)
    else
        cb({})
    end
end

--- Liste des métiers { { name, label } } triée par label.
function Fw.GetJobsList(cb)
    if IS_ESX then
        exports.oxmysql:execute('SELECT name, label FROM jobs ORDER BY label ASC', {}, cb)
        return
    end
    local list = {}
    for name, def in pairs(IS_QB and Fw.SharedJobs() or {}) do
        list[#list + 1] = { name = name, label = type(def) == 'table' and def.label or name }
    end
    table.sort(list, function(a, b) return tostring(a.label) < tostring(b.label) end)
    cb(list)
end

--- Vrai si l'identifiant (hors ligne) appartient au job en base. À appeler dans un handler (await).
function Fw.IsOfflineEmployee(identifier, jobName)
    if IS_ESX then
        return scalarAwait('SELECT 1 FROM users WHERE identifier = ? AND job = ?', {identifier, jobName}) ~= nil
    elseif IS_QB then
        return scalarAwait('SELECT 1 FROM players p WHERE p.citizenid = ? AND ' .. QB_JOB_NAME .. ' = ?', {identifier, jobName}) ~= nil
    end
    return false
end

--- Crédite le compte banque d'un joueur hors ligne. cb(true|false).
function Fw.AddOfflineBank(identifier, amount, cb)
    if IS_ESX then
        -- ESX 1.16 : les comptes sont un JSON dans users.accounts
        exports.oxmysql:scalar('SELECT accounts FROM users WHERE identifier = ?', {identifier}, function(raw)
            local ok, accounts = pcall(json.decode, raw or '')
            if not ok or type(accounts) ~= 'table' then return cb(false) end
            accounts.bank = (tonumber(accounts.bank) or 0) + amount
            exports.oxmysql:update('UPDATE users SET accounts = ? WHERE identifier = ?', {json.encode(accounts), identifier}, function(affected)
                cb((tonumber(affected) or 0) > 0)
            end)
        end)
    elseif IS_QB then
        exports.oxmysql:scalar('SELECT money FROM players WHERE citizenid = ?', {identifier}, function(raw)
            local money = decodeJson(raw)
            if not money then return cb(false) end
            money.bank = (tonumber(money.bank) or 0) + amount
            exports.oxmysql:update('UPDATE players SET money = ? WHERE citizenid = ?', {json.encode(money), identifier}, function(affected)
                cb((tonumber(affected) or 0) > 0)
            end)
        end)
    else
        cb(false)
    end
end

--- Change le job d'un joueur hors ligne s'il est encore dans fromJob.
--- newJob == fromJob : changement de grade ; sinon : licenciement / mutation.
function Fw.SetJobOffline(identifier, fromJob, newJob, grade)
    if IS_ESX then
        if newJob == fromJob then
            exports.oxmysql:execute('UPDATE users SET job_grade = ? WHERE identifier = ? AND job = ?', {
                grade,
                identifier,
                fromJob
            })
        else
            exports.oxmysql:execute('UPDATE users SET job = ?, job_grade = ? WHERE identifier = ? AND job = ?', {
                newJob,
                grade,
                identifier,
                fromJob
            })
        end
        return
    end
    if not IS_QB then return end
    local data = qbJobData(newJob, grade)
    if not data then return end
    exports.oxmysql:scalar('SELECT job FROM players WHERE citizenid = ?', {identifier}, function(raw)
        local cur = decodeJson(raw)
        if not cur or cur.name ~= fromJob then return end
        exports.oxmysql:update('UPDATE players SET job = ? WHERE citizenid = ?', {json.encode(data), identifier}, function()
            -- Qbox : les métiers vivent aussi dans player_groups.
            if Bridge.Framework == 'qbox' then
                pcall(function()
                    if newJob == fromJob then
                        exports.qbx_core:AddPlayerToJob(identifier, newJob, grade)
                    else
                        exports.qbx_core:RemovePlayerFromJob(identifier, fromJob)
                    end
                end)
            end
        end)
    end)
end

--- Recherche de personnages par nom (Dynasty 8). cb({ { identifier, firstname, lastname } }).
function Fw.SearchPlayers(pattern, cb)
    if IS_ESX then
        exports.oxmysql:execute("SELECT identifier, firstname, lastname FROM users WHERE LOWER(CONCAT(firstname, ' ', lastname)) LIKE LOWER(?) LIMIT 10", {pattern}, cb)
    elseif IS_QB then
        exports.oxmysql:execute('SELECT citizenid, charinfo FROM players WHERE LOWER(' .. QB_FULLNAME .. ') LIKE LOWER(?) LIMIT 10', {pattern}, function(rows)
            local out = {}
            for _, r in ipairs(rows or {}) do
                local c = decodeJson(r.charinfo) or {}
                out[#out + 1] = { identifier = r.citizenid, firstname = c.firstname, lastname = c.lastname }
            end
            cb(out)
        end)
    else
        cb({})
    end
end

-- Casiers (pop_inventory) ------------------------------------------------

--- Enregistre matricule / code casier d'un employé du job.
function Fw.SetLocker(identifier, jobName, matricule, code)
    if IS_ESX then
        exports.oxmysql:execute('UPDATE users SET matricule = ?, code_casier = ? WHERE identifier = ? AND job = ?', {
            matricule, code, identifier, jobName
        })
    elseif IS_QB then
        local target = Fw.PlayerFromIdentifier(identifier)
        local employed
        if target then
            employed = target.getJob().name == jobName
        else
            employed = Fw.IsOfflineEmployee(identifier, jobName)
        end
        if not employed then return end
        exports.oxmysql:execute('INSERT INTO pop_management_lockers (identifier, job, matricule, code_casier) VALUES (?, ?, ?, ?)'
            .. ' ON DUPLICATE KEY UPDATE job = VALUES(job), matricule = VALUES(matricule), code_casier = VALUES(code_casier)', {
            identifier, jobName, matricule, code
        })
    end
end

--- cb(matricule|nil) : numéro de casier de l'employé pour son job actuel.
function Fw.GetLockerNumber(identifier, jobName, cb)
    if IS_ESX then
        exports.oxmysql:scalar('SELECT matricule FROM users WHERE identifier = ? AND job = ?', { identifier, jobName }, cb)
    elseif IS_QB then
        exports.oxmysql:scalar('SELECT l.matricule FROM pop_management_lockers l JOIN players p ON p.citizenid = l.identifier'
            .. ' WHERE l.identifier = ? AND l.job = ? AND ' .. QB_JOB_NAME .. ' = ?', { identifier, jobName, jobName }, cb)
    else
        cb(nil)
    end
end

--- cb(code|nil) : code du casier numéro matricule pour ce job.
function Fw.GetLockerCode(jobName, matricule, cb)
    if IS_ESX then
        exports.oxmysql:scalar('SELECT code_casier FROM users WHERE job = ? AND matricule = ?', { jobName, matricule }, cb)
    elseif IS_QB then
        exports.oxmysql:scalar('SELECT l.code_casier FROM pop_management_lockers l JOIN players p ON p.citizenid = l.identifier'
            .. ' WHERE l.job = ? AND l.matricule = ? AND ' .. QB_JOB_NAME .. ' = ? LIMIT 1', { jobName, matricule, jobName }, cb)
    else
        cb(nil)
    end
end

-- Véhicules ------------------------------------------------------------

--- Véhicules d'une société : cb({ { plate, vehicle = props JSON, stored } }).
function Fw.GetSocietyVehicles(owner, jobName, cb)
    if IS_ESX then
        -- Fallback si la colonne 'job' manque dans owned_vehicles
        exports.oxmysql:execute('SELECT plate, vehicle, `stored` FROM owned_vehicles WHERE owner = ? OR job = ?', {owner, jobName}, function(vehicles)
            if vehicles == nil then
                print('^1[LAPTOP] owned_vehicles query failed, trying fallback without job column...^0')
                exports.oxmysql:execute('SELECT plate, vehicle, `stored` FROM owned_vehicles WHERE owner = ?', {owner}, cb)
            else
                cb(vehicles)
            end
        end)
    elseif IS_QB and QbVeh.ready and not QbVeh.fk then
        local cols = QbVeh.state and 'plate, vehicle, state' or 'plate, vehicle'
        exports.oxmysql:execute('SELECT ' .. cols .. ' FROM player_vehicles WHERE citizenid = ?', {owner}, function(rows)
            local out = {}
            for _, r in ipairs(rows or {}) do
                out[#out + 1] = { plate = r.plate, vehicle = json.encode({ model = r.vehicle }), stored = tonumber(r.state) == 1 }
            end
            cb(out)
        end)
    else
        cb({})
    end
end

--- Vrai si la plaque existe déjà. À appeler dans un thread (await).
function Fw.PlateTaken(plate)
    if IS_ESX then
        return scalarAwait('SELECT 1 FROM owned_vehicles WHERE plate = ?', {plate}) ~= nil
    elseif IS_QB and QbVeh.ready then
        return scalarAwait('SELECT 1 FROM player_vehicles WHERE plate = ?', {plate}) ~= nil
    end
    return false
end

--- Enregistre un véhicule de société sorti au Port (owner = 'society_<job>').
--- Qbox (clé étrangère vers players) : le véhicule est au nom de l'employé qui l'a retiré.
function Fw.RegisterVehicle(src, owner, plate, props, society, model)
    if IS_ESX then
        exports.oxmysql:insert('INSERT INTO `owned_vehicles` (`owner`, `plate`, `vehicle`, `type`, `job`, `stored`) VALUES (?, ?, ?, ?, ?, ?)', {
            owner,
            plate,
            json.encode(props),
            'car',
            society,
            0 -- Stored 0 car le véhicule est sorti (spawned)
        }, function(id)
            if id then
                print('[POP_MANAGEMENT] Véhicule enregistré: ' .. plate .. ' pour ' .. owner)
            end
        end)
        return
    end
    if not (IS_QB and QbVeh.ready) then return end
    local citizenid = owner
    if QbVeh.fk then citizenid = Bridge.GetIdentifier(src) end
    if not citizenid then return end
    local cols, params = { 'citizenid', 'plate', 'vehicle', 'mods' }, { citizenid, plate, model, json.encode(props) }
    if QbVeh.license then
        local ok, lic = pcall(GetPlayerIdentifierByType, src, 'license')
        cols[#cols + 1], params[#params + 1] = 'license', ok and lic or nil
    end
    if QbVeh.hash then cols[#cols + 1], params[#params + 1] = 'hash', tostring(GetHashKey(model)) end
    if QbVeh.state then cols[#cols + 1], params[#params + 1] = 'state', 0 end
    local marks = {}
    for i = 1, #cols do marks[i] = '?' end
    exports.oxmysql:insert(('INSERT INTO `player_vehicles` (`%s`) VALUES (%s)'):format(table.concat(cols, '`, `'), table.concat(marks, ', ')), params, function(id)
        if id then
            print('[POP_MANAGEMENT] Véhicule enregistré: ' .. plate .. ' pour ' .. citizenid)
        end
    end)
end

-- Comptes société en SQL direct (secours esx_addonaccount) ---------------

--- cb(money|nil) lu dans addon_account_data (ESX seulement).
function Fw.SqlSocietyMoney(accountName, cb)
    if IS_ESX then
        exports.oxmysql:scalar('SELECT money FROM addon_account_data WHERE account_name = ?', {accountName}, cb)
    else
        cb(nil)
    end
end

function Fw.SqlSocietyAdd(accountName, amount)
    if IS_ESX then
        exports.oxmysql:execute('UPDATE addon_account_data SET money = money + ? WHERE account_name = ?', {amount, accountName})
    end
end

function Fw.SqlSocietyRemove(accountName, amount)
    if IS_ESX then
        exports.oxmysql:execute('UPDATE addon_account_data SET money = money - ? WHERE account_name = ?', {amount, accountName})
    end
end

--- Tables propres aux frameworks, au démarrage (oxmysql prêt).
function Fw.InitDatabase(ensureColumn)
    if IS_ESX then
        ensureColumn('users', 'matricule', 'INT DEFAULT NULL')
        ensureColumn('users', 'code_casier', 'VARCHAR(4) DEFAULT NULL')
        return
    end
    if not IS_QB then return end
    exports.oxmysql:execute([[
        CREATE TABLE IF NOT EXISTS `pop_management_lockers` (
            `identifier` VARCHAR(60) NOT NULL,
            `job` VARCHAR(50) NOT NULL,
            `matricule` INT DEFAULT NULL,
            `code_casier` VARCHAR(4) DEFAULT NULL,
            PRIMARY KEY (`identifier`),
            KEY `idx_job_matricule` (`job`, `matricule`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
    ]])
    exports.oxmysql:execute('SELECT COLUMN_NAME AS c FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ?', {'player_vehicles'}, function(rows)
        local present = {}
        for _, r in ipairs(rows or {}) do
            if r.c then present[tostring(r.c):lower()] = true end
        end
        if not (present.citizenid and present.plate and present.vehicle and present.mods) then
            print('^3[LAPTOP] player_vehicles introuvable : véhicules de société non enregistrés^0')
            return
        end
        QbVeh.license, QbVeh.hash, QbVeh.state = present.license == true, present.hash == true, present.state == true
        exports.oxmysql:scalar('SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ? AND COLUMN_NAME = ? AND REFERENCED_TABLE_NAME IS NOT NULL', {'player_vehicles', 'citizenid'}, function(n)
            QbVeh.fk = (tonumber(n) or 0) > 0
            QbVeh.ready = true
        end)
    end)
end

--- Remplace ESX.RegisterServerCallback : le handler d'origine (source, cb, ...) est gardé.
local function registerCallback(name, fn)
    Callback.Register(name, function(src, ...)
        local p = promise.new()
        fn(src, function(...) p:resolve(table.pack(...)) end, ...)
        local r = Citizen.Await(p)
        return table.unpack(r, 1, r.n)
    end)
end

local function isBossJob(job)
    return Config.DevMode or (job and job.grade_name == 'boss')
end

-- Argent liquide : Bridge (objet 'cash' avec pop_inventory, argent du framework sinon)
local function getCash(src)
    return Bridge.GetMoney(src, 'cash')
end

local function removeCash(src, amount)
    return Bridge.RemoveMoney(src, 'cash', amount)
end

local function giveCash(src, amount)
    return Bridge.AddMoney(src, 'cash', amount)
end

-- Rafraîchit l'interface laptop d'un joueur (le client redemande ses données)
local function refreshSocietyFor(src)
    if src and src ~= '' and tonumber(src) then
        TriggerClientEvent('cr-laptop:forceUpdate', src)
    end
end

-- Rafraîchit l'interface laptop de tous les employés en ligne d'un job
local function refreshSocietyJob(jobName)
    local plist = Bridge.GetPlayers()
    for i = 1, #plist, 1 do
        local target = Fw.Player(plist[i])
        if target and target.getJob().name == jobName then
            TriggerClientEvent('cr-laptop:forceUpdate', target.source)
        end
    end
end

-- Petit délai entre deux achats (argent société) par joueur
local purchaseCooldowns = {}
local PURCHASE_COOLDOWN_MS = 3000
local function purchaseOnCooldown(src)
    local now = GetGameTimer()
    if purchaseCooldowns[src] and (now - purchaseCooldowns[src]) < PURCHASE_COOLDOWN_MS then
        TriggerClientEvent('cr-laptop:notify', src, L('purchase_cooldown'))
        return true
    end
    purchaseCooldowns[src] = now
    return false
end

-- Même règle que l'affichage "isBoss" de l'app Gouv
local function isGouvBoss(job)
    if Config.DevMode then return true end
    if not job or job.name ~= 'gouv' then return false end
    local g = job.grade_name
    return g == 'boss' or g == 'adjoint' or g == 'secretaire' or g == 'maire' or g == 'president' or (tonumber(job.grade) or 0) >= 3
end

local function escapeHtml(s)
    return (tostring(s or ''):gsub('[<>]', { ['<'] = '&lt;', ['>'] = '&gt;' }))
end

-- =============================================
-- AUTO-CREATION DE LA TABLE YOUTOOL_ORDERS & THREADS
-- =============================================
CreateThread(function()
    while GetResourceState('oxmysql') ~= 'started' do
        Wait(100)
    end
    exports.oxmysql:execute([[
        CREATE TABLE IF NOT EXISTS `youtool_orders` (
            `id` INT AUTO_INCREMENT PRIMARY KEY,
            `society` VARCHAR(50) NOT NULL,
            `item_model` VARCHAR(50) NOT NULL,
            `item_label` VARCHAR(100) NOT NULL,
            `quantity` INT NOT NULL,
            `price` INT NOT NULL,
            `status` VARCHAR(20) NOT NULL DEFAULT 'pending',
            `created_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
            `delivery_time` TIMESTAMP NOT NULL
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
    ]])

    -- Colonnes ajoutées pour le système job YouTool : le commettant (client)
    -- qui doit récupérer sa commande au Port, et son nom affiché dans l'app job.
    -- On vérifie via information_schema (ADD COLUMN IF NOT EXISTS n'existe pas sur
    -- MySQL 5.7/8.0 et faisait échouer l'INSERT -> commandes non enregistrées).
    local function ensureColumn(tableName, columnName, definition)
        exports.oxmysql:execute(
            "SELECT COUNT(*) AS c FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ? AND COLUMN_NAME = ?",
            { tableName, columnName },
            function(rows)
                if rows and rows[1] and tonumber(rows[1].c) == 0 then
                    exports.oxmysql:execute(("ALTER TABLE `%s` ADD COLUMN `%s` %s"):format(tableName, columnName, definition))
                end
            end
        )
    end

    ensureColumn('youtool_orders', 'user_identifier', 'VARCHAR(50) DEFAULT NULL')
    ensureColumn('youtool_orders', 'customer_name', 'VARCHAR(100) DEFAULT NULL')
    ensureColumn('youtool_orders', 'cart_items', 'TEXT DEFAULT NULL') -- JSON des articles d'un panier (1 panier = 1 carton)
    -- Livraison physique par le livreur GoPostal (checklist + blip vers le client/PNJ bot)
    ensureColumn('youtool_orders', 'delivery_coords', 'VARCHAR(64) DEFAULT NULL') -- "x,y,z" capturé à la commande
    ensureColumn('youtool_orders', 'assigned_to', 'VARCHAR(50) DEFAULT NULL') -- identifier du livreur qui a validé/pris le colis
    ensureColumn('youtool_orders', 'is_bot', 'TINYINT(1) NOT NULL DEFAULT 0') -- commande PNJ générée automatiquement
    exports.oxmysql:execute([[
        CREATE TABLE IF NOT EXISTS `dealership_orders` (
            `id` INT NOT NULL AUTO_INCREMENT,
            `user_identifier` VARCHAR(60) DEFAULT NULL,
            `society` VARCHAR(50) DEFAULT NULL,
            `vehicle_model` VARCHAR(60) NOT NULL,
            `vehicle_color` VARCHAR(30) DEFAULT NULL,
            `ordered_at` INT NOT NULL DEFAULT 0,
            `status` VARCHAR(20) NOT NULL DEFAULT 'pending',
            `customer_name` VARCHAR(100) DEFAULT NULL,
            PRIMARY KEY (`id`),
            KEY `idx_status` (`status`),
            KEY `idx_user` (`user_identifier`)
        )
    ]], {}, function()
        ensureColumn('dealership_orders', 'customer_name', 'VARCHAR(100) DEFAULT NULL')
    end)
    -- Casiers (pop_inventory) : matricule = numéro de casier de l'employé pour son job
    -- actuel, code_casier = code à 4 chiffres demandé pour ouvrir le casier d'un collègue.
    -- ESX : colonnes sur `users`. QBCore/Qbox : table pop_management_lockers (voir Fw.InitDatabase).
    Fw.InitDatabase(ensureColumn)

    exports.oxmysql:execute([[
        CREATE TABLE IF NOT EXISTS `tab_settings` (
            `setting_key` VARCHAR(50) NOT NULL,
            `setting_value` VARCHAR(255) NOT NULL,
            PRIMARY KEY (`setting_key`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
    ]], {}, function()
        exports.oxmysql:scalar('SELECT setting_value FROM tab_settings WHERE setting_key = ?', {'tva'}, function(value)
            if value then
                GlobalState.tva = tonumber(value) or 20
                print('^2[LAPTOP] TVA chargee depuis la DB: '..GlobalState.tva..'%^0')
            else
                GlobalState.tva = 20
                exports.oxmysql:execute('INSERT INTO tab_settings (setting_key, setting_value) VALUES (?, ?)', {'tva', '20'})
                print('^2[LAPTOP] TVA initialisee a 20%^0')
            end
        end)
    end)
end)

-- Un joueur est staff YouTool s'il a le job (ESX 1.16 n'a pas de job2).
local function isYouToolStaff(player)
    if not player then return false end
    local jobName = Config.YouToolJob or 'youtool'
    local job = player.getJob()
    return job ~= nil and job.name == jobName
end

-- Notifie tous les employés du job YouTool (nouvelle commande, etc.)
local function notifyYouToolStaff(payload)
    local plist = Bridge.GetPlayers()
    for i = 1, #plist, 1 do
        local target = Fw.Player(plist[i])
        if isYouToolStaff(target) then
            TriggerClientEvent('cr-laptop:notifyLogo', target.source, payload)
        end
    end
end

local function countYouToolStaffOnline()
    local count = 0
    local plist = Bridge.GetPlayers()
    for i = 1, #plist, 1 do
        if isYouToolStaff(Fw.Player(plist[i])) then
            count = count + 1
        end
    end
    return count
end

-- Retrouve le spot bot (et son modèle de PNJ) correspondant à des coords
-- "x,y,z" déjà stockées en DB, pour spawn le bon PNJ côté client.
local function findBotSpotByCoords(x, y, z)
    for _, spot in ipairs(Config.YouToolBotSpots or {}) do
        local d = math.sqrt((spot.pos.x - x)^2 + (spot.pos.y - y)^2 + (spot.pos.z - z)^2)
        if d < 1.0 then return spot end
    end
    return nil
end

-- Periodic thread to transition pending orders to ready
CreateThread(function()
    while true do
        Wait(30000) -- Check every 30 seconds
        local success, result = pcall(function()
            -- Timer de SECOURS : si aucun employé YouTool n'a validé la commande, elle
            -- passe quand même en 'ready' après Config.YouToolDeliveryTime pour que le
            -- client puisse la récupérer au Port. (La validation, elle, est instantanée.)
            exports.oxmysql:execute("SELECT id, quantity, item_label, user_identifier FROM youtool_orders WHERE status = ? AND delivery_time <= NOW() AND is_bot = 0", {'pending'}, function(pendingOrders)
                if pendingOrders and #pendingOrders > 0 then
                    for _, order in ipairs(pendingOrders) do
                        exports.oxmysql:execute('UPDATE youtool_orders SET status = ? WHERE id = ?', {'ready', order.id}, function(rowsChanged)
                            local affected = type(rowsChanged) == 'table' and rowsChanged.affectedRows or rowsChanged
                            if affected and affected > 0 then
                                TriggerClientEvent('pop_management:shelfRefresh', -1) -- carton plus "pending"
                            end
                            if affected and affected > 0 and order.user_identifier then
                                -- Notifie le client (commettant) : commande prête au Port
                                local cust = Fw.PlayerFromIdentifier(order.user_identifier)
                                if cust then
                                    TriggerClientEvent('cr-laptop:notifyLogo', cust.source, {
                                        image = "nui://pop_management/html/gopostal.png",
                                        title = "GoPostal",
                                        message = L('yt_order_ready_port', order.quantity, order.item_label),
                                        duration = 10000
                                    })
                                    TriggerClientEvent('pop_management:client:refreshMyOrders', cust.source)
                                end
                            end
                        end)
                    end
                end
            end)
        end)
        if not success then
            print('[LAPTOP] error checking youtool orders:', result)
        end
    end
end)

-- Commandes "bot" (cas de figure 3) : toutes les Config.YouToolBotInterval ms,
-- si au moins un livreur est en ligne, génère une commande PNJ (carton sur
-- l'étagère + livraison vers un PNJ éphémère sur un des spots configurés).
-- ignoreStaffCheck = true : utilisé par la commande dev /ytbot pour tester
-- seul, sans avoir besoin d'un 2e joueur en job youtool connecté.
local function generateBotOrder(ignoreStaffCheck)
    if not (Config.YouToolBotSpots and #Config.YouToolBotSpots > 0) then
        print('[YouTool][bot] aucun spot configuré (Config.YouToolBotSpots).')
        return
    end
    if not (Config.YouToolBotCatalog and #Config.YouToolBotCatalog > 0) then
        print('[YouTool][bot] aucun article configuré (Config.YouToolBotCatalog).')
        return
    end
    if not ignoreStaffCheck and countYouToolStaffOnline() <= 0 then
        print('[YouTool][bot] aucun livreur (job youtool) en ligne, commande non générée.')
        return
    end

    local spot = Config.YouToolBotSpots[math.random(#Config.YouToolBotSpots)]
    local item = Config.YouToolBotCatalog[math.random(#Config.YouToolBotCatalog)]
    local deliverySeconds = math.floor((Config.YouToolDeliveryTime or 120000) / 1000)
    local coordsStr = ('%.2f,%.2f,%.2f'):format(spot.pos.x, spot.pos.y, spot.pos.z)

    exports.oxmysql:execute(
        'INSERT INTO youtool_orders (society, item_model, item_label, quantity, price, status, delivery_time, user_identifier, customer_name, delivery_coords, is_bot) VALUES (?, ?, ?, ?, ?, ?, DATE_ADD(NOW(), INTERVAL ? SECOND), ?, ?, ?, 1)',
        {
            'bot',
            item.model,
            item.label,
            1,
            0,
            'pending',
            deliverySeconds,
            nil,
            spot.label or L('yt_bot_customer'),
            coordsStr
        },
        function(insertId)
            print(('[YouTool][bot] commande générée id=%s item=%s spot=%s'):format(tostring(insertId), tostring(item.label), tostring(spot.label)))
            TriggerClientEvent('pop_management:shelfRefresh', -1)
            notifyYouToolStaff({
                image   = "nui://pop_management/html/gopostal.png",
                title   = L('deliveries_gopostal'),
                message = L('yt_new_bot_order', item.label),
                duration = 8000
            })
        end
    )
end

CreateThread(function()
    if not Config.YouToolBotEnabled then return end

    while true do
        Wait(Config.YouToolBotInterval or (5 * 60 * 1000))
        local ok, err = pcall(generateBotOrder, false)
        if not ok then
            print('[LAPTOP] error generating bot youtool order:', err)
        end
    end
end)

-- Commande DEV : force la génération immédiate d'une commande PNJ (sans
-- attendre l'intervalle, sans exiger un 2e joueur livreur en ligne).
RegisterCommand('ytbot', function(source)
    if source ~= 0 and not Config.DevMode then return end
    local ok, err = pcall(generateBotOrder, true)
    if not ok then
        print('[LAPTOP] /ytbot error:', err)
    end
end, false)

-- Ready orders callback for client spawning
registerCallback('pop_management:getReadyYouToolOrders', function(source, cb)
    local player = Fw.Player(source)
    if not player then return cb({}) end

    local societyName = player.getJob().name
    exports.oxmysql:execute('SELECT * FROM youtool_orders WHERE society = ? AND status = ?', {societyName, 'ready'}, function(orders)
        cb(orders or {})
    end)
end)

-- Colis EN ATTENTE pour l'étagère du Port (cartons physiques). Public (pas de
-- gate job) : tout le monde voit les cartons posés, mais seul le livreur peut
-- les prendre (vérif côté validateYouToolOrder + ox_target).
registerCallback('pop_management:getShelfColis', function(source, cb)
    exports.oxmysql:execute("SELECT id, item_label, quantity FROM youtool_orders WHERE status = 'pending' ORDER BY id ASC LIMIT 50", {}, function(rows)
        local out = {}
        for _, o in ipairs(rows or {}) do
            out[#out + 1] = { id = o.id, label = o.item_label, qty = o.quantity }
        end
        cb(out)
    end)
end)

-- Claim order event
RegisterNetEvent('pop_management:claimYouToolOrder')
AddEventHandler('pop_management:claimYouToolOrder', function(orderId)
    local _source = source
    local player = Fw.Player(_source)
    if not player then
        print(('[YouTool][claim] player nil pour src=%s'):format(tostring(_source)))
        return
    end

    -- Le retrait se fait par le CLIENT (commettant) qui a passé la commande, au Port.
    local identifier = player.getIdentifier()

    exports.oxmysql:execute('SELECT * FROM youtool_orders WHERE id = ? AND user_identifier = ? AND status = ?', {orderId, identifier, 'ready'}, function(orders)
        if not (orders and orders[1]) then
            print(('[YouTool][claim] ordre introuvable (id=%s id=%s status=ready)'):format(tostring(orderId), tostring(identifier)))
            TriggerClientEvent('cr-laptop:notify', _source, L('order_unavailable'))
            -- Re-sync le client pour qu'il retire le blip si la commande n'existe plus côté serveur
            TriggerClientEvent('pop_management:client:claimYouToolOrderSuccess', _source, orderId)
            return
        end

        local order = orders[1]
        exports.oxmysql:execute('UPDATE youtool_orders SET status = ? WHERE id = ? AND status = ?', {'delivered', orderId, 'ready'}, function(rowsChanged)
            local affected = type(rowsChanged) == 'table' and rowsChanged.affectedRows or rowsChanged
            if not (affected and affected > 0) then
                print(('[YouTool][claim] UPDATE delivered a échoué (id=%s affected=%s)'):format(tostring(orderId), tostring(affected)))
                return
            end

            -- Décoder le panier multi-articles si présent (1 panier = 1 carton)
            local boxItems
            if order.cart_items and order.cart_items ~= '' then
                local ok2, decoded = pcall(json.decode, order.cart_items)
                if ok2 and decoded then
                    boxItems = {}
                    for _, it in ipairs(decoded) do
                        table.insert(boxItems, { defId = tostring(it.model or ''), qty = math.max(1, tonumber(it.quantity) or 1) })
                    end
                end
            end
            if not boxItems then
                boxItems = { { defId = order.item_model, qty = order.quantity } }
            end

            -- L'export peut renvoyer `true` ou `false, err`. Si la fonction
            -- crash en interne on récupère nil — on traite ça comme un échec.
            -- NOTE: carton à objets de pop_inventory (pas d'équivalent dans le Bridge).
            local ok, success, err = pcall(function()
                return exports['pop_inventory']:GiveCardboardBoxWithItems(_source, boxItems, false)
            end)

            if ok and success then
                TriggerClientEvent('pop_management:shelfRefresh', -1) -- retire le carton de l'étagère
                TriggerClientEvent('cr-laptop:notify', _source, L('yt_box_taken'))
                TriggerClientEvent('pop_management:client:claimYouToolOrderSuccess', _source, orderId)
                TriggerClientEvent('pop_management:client:refreshMyOrders', _source)
            else
                local errMsg = (not ok and tostring(success))
                    or (type(err) == 'string' and err)
                    or L('inv_full_or_export')
                TriggerClientEvent('cr-laptop:notify', _source, L('pickup_error', errMsg))
                -- Revert order status back to ready
                exports.oxmysql:execute('UPDATE youtool_orders SET status = ? WHERE id = ?', {'ready', orderId})
                -- IMPORTANT: re-sync le client pour qu'il sache que la commande est de retour à 'ready'
                TriggerClientEvent('pop_management:client:refreshMyOrders', _source)
            end
        end)
    end)
end)

-- =============================================
-- APP "LIVRAISONS YOUTOOL" (réservée au job youtool)
-- =============================================

-- Liste unifiée des commandes (véhicules + colis) en attente de traitement,
-- pour l'app du job YouTool. Inclut pending (à valider) + ready (validée, en
-- attente de retrait par le client).
registerCallback('pop_management:getYouToolJobOrders', function(source, cb)
    local player = Fw.Player(source)
    if not player or not isYouToolStaff(player) then
        print(('[YouTool][jobOrders] accès refusé pour src=%s (job attendu=%s).'):format(tostring(source), tostring(Config.YouToolJob or 'youtool')))
        return cb({})
    end

    -- Les deux requêtes tournent indépendamment : si l'une échoue (table/colonne
    -- absente), l'autre renvoie quand même ses commandes. cb() est appelé une fois
    -- les deux terminées.
    local result = {}
    local remaining = 2
    local function finish()
        remaining = remaining - 1
        if remaining <= 0 then
            cb(result)
        end
    end

    exports.oxmysql:execute("SELECT id, vehicle_model, vehicle_color, customer_name, user_identifier, status, ordered_at FROM dealership_orders WHERE status IN ('pending','ready') ORDER BY ordered_at DESC LIMIT 50", {}, function(veh)
        for _, o in ipairs(veh or {}) do
            result[#result + 1] = {
                type     = 'vehicle',
                id       = o.id,
                label    = o.vehicle_model,
                qty      = 1,
                customer = o.customer_name or o.user_identifier or '?',
                status   = o.status,
                orderedAt = o.ordered_at or 0
            }
        end
        finish()
    end)

    exports.oxmysql:execute("SELECT id, item_label, quantity, customer_name, user_identifier, status, UNIX_TIMESTAMP(created_at) AS created_at FROM youtool_orders WHERE status IN ('pending','ready') ORDER BY created_at DESC LIMIT 50", {}, function(pkg)
        for _, o in ipairs(pkg or {}) do
            result[#result + 1] = {
                type     = 'package',
                id       = o.id,
                label    = o.item_label,
                qty      = o.quantity,
                customer = o.customer_name or o.user_identifier or '?',
                status   = o.status,
                orderedAt = o.created_at or 0
            }
        end
        finish()
    end)
end)

-- Validation par un employé YouTool.
--  * COLIS : le carton (avec les items dedans) arrive DIRECTEMENT dans les mains de
--    l'employé qui valide (il le livre ensuite). La commande est marquée 'delivered'.
--  * VÉHICULE : passe en 'ready' pour que le client le récupère au Port.
RegisterNetEvent('pop_management:validateYouToolOrder')
AddEventHandler('pop_management:validateYouToolOrder', function(orderType, orderId)
    local _source = source
    local player = Fw.Player(_source)
    if not player then return end
    if not isYouToolStaff(player) then
        local job = player.getJob()
        print(('[YouTool][validate] refusé src=%s job=%s (attendu=%s)'):format(
            tostring(_source),
            tostring(job and job.name),
            tostring(Config.YouToolJob or 'youtool')
        ))
        TriggerClientEvent('cr-laptop:notify', _source, L('yt_not_staff'))
        return
    end

    if orderType == 'vehicle' then
        exports.oxmysql:execute("SELECT * FROM dealership_orders WHERE id = ? AND status = 'pending'", {orderId}, function(rows)
            if not (rows and rows[1]) then
                TriggerClientEvent('cr-laptop:notify', _source, L('order_not_found_or_validated'))
                return
            end
            local order = rows[1]
            exports.oxmysql:execute("UPDATE dealership_orders SET status = 'ready' WHERE id = ?", {orderId}, function(rc)
                local affected = type(rc) == 'table' and rc.affectedRows or rc
                if not (affected and affected > 0) then return end
                if order.user_identifier then
                    local cust = Fw.PlayerFromIdentifier(order.user_identifier)
                    if cust then
                        TriggerClientEvent('cr-laptop:notifyLogo', cust.source, {
                            image = "nui://pop_management/html/46001a-12.webp",
                            title = "GoPostal",
                            message = L('vehicle_ready_port', order.vehicle_model),
                            duration = 10000
                        })
                        TriggerClientEvent('pop_management:client:refreshMyOrders', cust.source)
                    end
                end
                TriggerClientEvent('cr-laptop:notify', _source, L('vehicle_validated'))
            end)
        end)
        return
    end

    -- COLIS : carton remis à l'employé YouTool qui valide
    exports.oxmysql:execute("SELECT * FROM youtool_orders WHERE id = ? AND status = 'pending'", {orderId}, function(rows)
        if not (rows and rows[1]) then
            TriggerClientEvent('cr-laptop:notify', _source, L('order_not_found_or_validated'))
            return
        end
        local order = rows[1]

        -- Décoder le panier multi-articles si présent (1 panier = 1 carton)
        local boxItems
        if order.cart_items and order.cart_items ~= '' then
            local ok2, decoded = pcall(json.decode, order.cart_items)
            if ok2 and decoded then
                boxItems = {}
                for _, it in ipairs(decoded) do
                    table.insert(boxItems, { defId = tostring(it.model or ''), qty = math.max(1, tonumber(it.quantity) or 1) })
                end
            end
        end
        if not boxItems then
            boxItems = { { defId = order.item_model, qty = order.quantity } }
        end

        -- Verrou anti-double validation : on réserve la commande AVANT de donner le carton.
        local courierIdentifier = player.getIdentifier()
        exports.oxmysql:execute("UPDATE youtool_orders SET status = 'delivered', assigned_to = ? WHERE id = ? AND status = 'pending'", {courierIdentifier, orderId}, function(lock)
        local locked = type(lock) == 'table' and lock.affectedRows or lock
        if not (locked and locked > 0) then
            TriggerClientEvent('cr-laptop:notify', _source, L('order_not_found_or_validated'))
            return
        end

        local ok, success, err = pcall(function()
            -- doNotEquip = false -> le carton est placé dans le slot malette (briefcase)
            -- et mis directement dans les mains de l'employé par pop_inventory.
            return exports['pop_inventory']:GiveCardboardBoxWithItems(_source, boxItems, false)
        end)
        if ok and success then
            TriggerClientEvent('pop_management:shelfRefresh', -1) -- retire le carton de l'étagère
            TriggerClientEvent('cr-laptop:notify', _source, L('yt_box_collected'))

            -- Coords de livraison : celles capturées à la commande (JSON "x,y,z"), sinon
            -- l'un des spots bots configurés pour une commande PNJ.
            local dx, dy, dz
            if order.delivery_coords then
                dx, dy, dz = order.delivery_coords:match('([^,]+),([^,]+),([^,]+)')
            end
            local isBot = tonumber(order.is_bot) == 1

            if dx and dy and dz then
                local pedModel = nil
                if isBot then
                    local spot = findBotSpotByCoords(tonumber(dx), tonumber(dy), tonumber(dz))
                    pedModel = spot and spot.pedModel or nil
                end
                TriggerClientEvent('pop_management:client:startDelivery', _source, {
                    orderId  = orderId,
                    label    = order.item_label,
                    coords   = { x = tonumber(dx), y = tonumber(dy), z = tonumber(dz) },
                    isBot    = isBot,
                    pedModel = pedModel
                })
            end

            if order.user_identifier then
                local cust = Fw.PlayerFromIdentifier(order.user_identifier)
                if cust then
                    TriggerClientEvent('cr-laptop:notifyLogo', cust.source, {
                        image = "nui://pop_management/html/a68217-7.png",
                        title = "GoPostal",
                        message = L('yt_order_in_delivery', order.item_label),
                        duration = 8000
                    })
                    TriggerClientEvent('pop_management:client:refreshMyOrders', cust.source)
                end
            end
        else
            exports.oxmysql:execute("UPDATE youtool_orders SET status = 'pending', assigned_to = NULL WHERE id = ?", {orderId})
            local errMsg = (not ok and tostring(success)) or (type(err) == 'string' and err) or L('inv_full_or_export')
            TriggerClientEvent('cr-laptop:notify', _source, L('yt_box_error', errMsg))
        end
        end)
    end)
end)

-- Fin de la livraison physique (checklist étape 3) : le livreur a remis le
-- carton au client (ou au PNJ pour une commande bot). Prime livreur + notif.
RegisterServerEvent('pop_management:completeDelivery')
AddEventHandler('pop_management:completeDelivery', function(orderId)
    local _source = source
    local player = Fw.Player(_source)
    if not player or not isYouToolStaff(player) then return end

    exports.oxmysql:execute("SELECT * FROM youtool_orders WHERE id = ? AND status = 'delivered' AND assigned_to = ?", {orderId, player.getIdentifier()}, function(rows)
        local order = rows and rows[1]
        if not order then return end

        -- Le livreur doit être sur le lieu de livraison
        local dx, dy, dz = tostring(order.delivery_coords or ''):match('([^,]+),([^,]+),([^,]+)')
        if dx then
            local ped = GetPlayerPed(_source)
            if ped == 0 or #(GetEntityCoords(ped) - vector3(tonumber(dx), tonumber(dy), tonumber(dz))) > 30.0 then return end
        end

        -- Prime versée une seule fois : la commande passe en 'completed'
        exports.oxmysql:execute("UPDATE youtool_orders SET status = 'completed' WHERE id = ? AND status = 'delivered'", {orderId}, function(rc)
        local affected = type(rc) == 'table' and rc.affectedRows or rc
        if not (affected and affected > 0) then return end

        local bonus = Config.YouToolDeliveryBonus or 75
        if giveCash(_source, bonus) then
            TriggerClientEvent('cr-laptop:notify', _source, L('delivery_done_bonus', bonus))
        else
            -- Inventaire plein : on remet la commande en 'delivered' pour pouvoir réessayer
            exports.oxmysql:execute("UPDATE youtool_orders SET status = 'delivered' WHERE id = ? AND status = 'completed'", {orderId})
            TriggerClientEvent('cr-laptop:notify', _source, L('bonus_failed'))
            return
        end

        if not (tonumber(order.is_bot) == 1) and order.user_identifier then
            local cust = Fw.PlayerFromIdentifier(order.user_identifier)
            if cust then
                TriggerClientEvent('cr-laptop:notifyLogo', cust.source, {
                    image = "nui://pop_management/html/gopostal.png",
                    title = "GoPostal",
                    message = L('yt_order_handed', order.item_label),
                    duration = 8000
                })
            end
        end
        end)
    end)
end)

-- Retrait au Port (commettant) : renvoie au client ses véhicules ET colis prêts.
RegisterServerEvent('pop_management:portPickup')
AddEventHandler('pop_management:portPickup', function()
    local _source = source
    local player = Fw.Player(_source)
    if not player then return end
    local identifier = player.getIdentifier()

    exports.oxmysql:execute("SELECT id, vehicle_model, vehicle_color, status FROM dealership_orders WHERE user_identifier = ? AND status IN ('ready', 'pending')", {identifier}, function(vehAll)
        exports.oxmysql:execute("SELECT id, item_label, quantity, status FROM youtool_orders WHERE user_identifier = ? AND status IN ('ready', 'pending')", {identifier}, function(pkgAll)
            local vehReady = {}
            local pkgReady = {}
            local hasPending = false

            if vehAll then
                for _, v in ipairs(vehAll) do
                    if v.status == 'ready' then table.insert(vehReady, v) else hasPending = true end
                end
            end
            if pkgAll then
                for _, p in ipairs(pkgAll) do
                    if p.status == 'ready' then table.insert(pkgReady, p) else hasPending = true end
                end
            end

            TriggerClientEvent('pop_management:openPortMenu', _source, vehReady, pkgReady, hasPending)
        end)
    end)
end)

-- Nombre de commandes actives (pending+ready) du joueur, pour le blip "Ma commande".
registerCallback('pop_management:getMyActiveOrders', function(source, cb)
    local player = Fw.Player(source)
    if not player then return cb(0) end
    local identifier = player.getIdentifier()
    exports.oxmysql:execute([[
        SELECT
            (SELECT COUNT(*) FROM dealership_orders WHERE user_identifier = ? AND status IN ('pending','ready'))
          + (SELECT COUNT(*) FROM youtool_orders   WHERE user_identifier = ? AND status IN ('pending','ready')) AS cnt
    ]], {identifier, identifier}, function(r)
        cb((r and r[1] and r[1].cnt) or 0)
    end)
end)

local societyData = {}

-- Anti-spam cooldown pour la NUI
local playerCooldowns = {}

-- Récupérer les informations d'une société
RegisterServerEvent('cr-laptop:getSocietyData')
AddEventHandler('cr-laptop:getSocietyData', function() -- Plus de paramètre societyName
    local _source = source

    -- Prévention spam: on limite à 1 requête toutes les 2.5 secondes par joueur
    -- (le client attend jusqu'à 2 secondes max dans son while, on ne veut pas qu'il relance trop vite)
    local currentTime = GetGameTimer()
    if playerCooldowns[_source] and (currentTime - playerCooldowns[_source]) < 2500 then
        return
    end
    playerCooldowns[_source] = currentTime

    local player = Fw.Player(_source)

    if not player then return end

    -- Le serveur détermine le job actuel (toujours à jour)
    local job = player.getJob()
    local societyName = job.name

    -- Si chômeur, renvoyer des données vides
    if societyName == 'unemployed' then
        TriggerClientEvent('cr-laptop:receiveSocietyData', _source, {
            money = 0,
            employees = {},
            transactions = {},
            playerGrade = 0,
            playerGradeName = 'none',
            playerGradeLabel = L('no_grade'),
            societyLabel = L('no_company'),
            isBoss = false
        })
        return
    end

    local accountName = 'society_'..societyName

    -- Récupérer l'argent de la société avec un timeout : si esx_addonaccount n'a pas
    -- ce compte en mémoire (cas d'un job fraîchement créé), le callback peut ne jamais
    -- se déclencher → on bloque "Chargement..." pour toujours. Le timeout garantit
    -- qu'on continue le flow même sans réponse, via la requête SQL fallback.
    local accountResponded = false
    local function handleAccount(account)
        if accountResponded then return end
        accountResponded = true
        local money = 0
        if account then money = account.money end

        -- Fonction centralisée pour récupérer les données et les envoyer au client
        local function fetchAndSend(finalMoney)
            -- Optimisé: On ne récupère que les colonnes nécessaires et on limite à 50 employés pour éviter les packets trop gros
            Fw.GetEmployees(societyName, function(employees)
                exports.oxmysql:execute('SELECT * FROM society_transactions WHERE society = ? ORDER BY date DESC LIMIT 10', {'society_'..societyName}, function(transactions)

                    local orderQuery = 'SELECT * FROM dealership_orders WHERE society = ? AND status != ? ORDER BY ordered_at DESC LIMIT 20'
                    local orderParams = {societyName, 'delivered'}

                    if societyName == 'cardealer' then
                        orderQuery = 'SELECT * FROM dealership_orders WHERE status != ? ORDER BY ordered_at DESC LIMIT 50'
                        orderParams = {'delivered'}
                    end

                    exports.oxmysql:execute(orderQuery, orderParams, function(orders)
                        exports.oxmysql:execute('SELECT id, society, item_model, item_label, quantity, price, status, UNIX_TIMESTAMP(created_at) AS created_at, UNIX_TIMESTAMP(delivery_time) AS delivery_time FROM youtool_orders WHERE society = ? ORDER BY created_at DESC LIMIT 20', {societyName}, function(youtoolOrders)
                            -- Véhicules désactivés temporairement : "stored" est un mot réservé MariaDB/MySQL
                            -- récent qui plante la requête sans backticks. À réactiver en backtickant les
                            -- colonnes (`stored`) ou en renommant la colonne en DB.
                            local formattedVehicles = {}

                            local data = {
                                money = finalMoney,
                                employees = employees,
                                transactions = transactions,
                                orders = orders or {},
                                youtoolOrders = youtoolOrders or {},
                                serverTime = os.time(),
                                deliveryTime = Config.DeliveryTime,
                                youtoolDeliveryTime = Config.YouToolDeliveryTime or 120000,
                                vehicles = formattedVehicles,
                                playerGrade = job.grade,
                                playerGradeName = job.grade_name,
                                playerGradeLabel = job.grade_label,
                                societyName = societyName,
                                societyLabel = job.label,
                                isBoss = job.grade_name == 'boss',
                                useTabInventoryKeys = Config.UseTabInventoryKeys
                            }

                            TriggerClientEvent('cr-laptop:receiveSocietyData', _source, data)
                        end)
                    end)
                end)
            end)
        end

        if money == 0 then
            Fw.SqlSocietyMoney(accountName, function(sqlMoney)
                if sqlMoney then money = sqlMoney end
                fetchAndSend(money)
            end)
        else
            fetchAndSend(money)
        end
    end

    Fw.GetSocietyAccount(accountName, handleAccount)

    -- Timeout 800ms : si esx_addonaccount n'a pas rappelé (compte introuvable, resource down,
    -- etc.), on continue quand meme avec money=0 puis lookup SQL direct.
    SetTimeout(800, function()
        if not accountResponded then
            print(('[LAPTOP] esx_addonaccount timeout pour %s, fallback DB direct'):format(accountName))
            handleAccount(nil)
        end
    end)
end)

-- Déposer de l'argent dans la société
RegisterServerEvent('cr-laptop:depositMoney')
AddEventHandler('cr-laptop:depositMoney', function(societyName, amount)
    local _source = source
    local player = Fw.Player(_source)

    if not player then return end

    amount = math.floor(tonumber(amount) or 0)
    if amount <= 0 then
        TriggerClientEvent('cr-laptop:notify', _source, L('invalid_amount'))
        return
    end

    local job = player.getJob()
    if job.name ~= societyName then
        TriggerClientEvent('cr-laptop:notify', _source, L('no_auth'))
        return
    end

    if getCash(_source) >= amount and removeCash(_source, amount) then
        Fw.GetSocietyAccount('society_'..societyName, function(account)
            if not account then
                giveCash(_source, amount) -- compte société introuvable : on rend le cash
                TriggerClientEvent('cr-laptop:notify', _source, L('society_account_missing'))
                return
            end
            if account then
                account.addMoney(amount)

                -- Enregistrer la transaction
                exports.oxmysql:insert('INSERT INTO society_transactions (society, player_name, action, amount, date) VALUES (?, ?, ?, ?, NOW())', {
                    'society_'..societyName,
                    player.getName(),
                    L('tx_deposit'),
                    amount
                })

                TriggerClientEvent('cr-laptop:notify', _source, L('deposited', amount))
                refreshSocietyFor(_source)
            end
        end)
    else
        TriggerClientEvent('cr-laptop:notify', _source, L('not_enough_cash'))
    end
end)

-- Retirer de l'argent de la society
RegisterServerEvent('cr-laptop:withdrawMoney')
AddEventHandler('cr-laptop:withdrawMoney', function(societyName, amount)
    local _source = source
    local player = Fw.Player(_source)

    if not player then return end

    amount = math.floor(tonumber(amount) or 0)
    if amount <= 0 then
        TriggerClientEvent('cr-laptop:notify', _source, L('invalid_amount'))
        return
    end

    local job = player.getJob()
    if job.name ~= societyName then
        TriggerClientEvent('cr-laptop:notify', _source, L('no_auth'))
        return
    end

    if not isBossJob(job) then
        TriggerClientEvent('cr-laptop:notify', _source, L('boss_only'))
        return
    end

    Fw.GetSocietyAccount('society_'..societyName, function(account)
        if account and account.money >= amount then
            account.removeMoney(amount)
            if not giveCash(_source, amount) then
                account.addMoney(amount) -- inventaire plein : on rembourse la société
                TriggerClientEvent('cr-laptop:notify', _source, L('cash_failed'))
                return
            end

            -- Enregistrer la transaction
            exports.oxmysql:execute('INSERT INTO society_transactions (society, player_name, action, amount, date) VALUES (?, ?, ?, ?, NOW())', {
                'society_'..societyName,
                player.getName(),
                L('tx_withdraw'),
                amount
            })

            TriggerClientEvent('cr-laptop:notify', _source, L('withdrawn', amount))
            refreshSocietyFor(_source)
        else
            TriggerClientEvent('cr-laptop:notify', _source, L('society_insufficient'))
        end
    end)
end)

-- Commander un chéquier d'entreprise (SecuroServ) : débite le compte société et dépose
-- l'item checkbook_company (pop_inventory) dans le coffre bancaire de l'entreprise
-- (même coffre que "Compte de l'entreprise" dans pop_bank, id 'bank_company_<job>') —
-- le patron doit aller le récupérer à la banque, pas de livraison instantanée en main.
-- Item pré-marqué meta.company/companyLabel pour que chaque chèque écrit avec soit
-- reconnu comme émis par CETTE entreprise.
RegisterServerEvent('pop_management:orderCompanyCheckbook')
AddEventHandler('pop_management:orderCompanyCheckbook', function(societyName)
    local _source = source
    local player = Fw.Player(_source)

    if not player then return end

    local job = player.getJob()
    if job.name ~= societyName then
        TriggerClientEvent('cr-laptop:notify', _source, L('no_auth'))
        return
    end

    local isBoss = Config.DevMode or job.grade_name == 'boss'
    if not isBoss then
        TriggerClientEvent('cr-laptop:notify', _source, L('boss_only_checkbook'))
        return
    end

    local price = Config.CompanyCheckbookPrice or 1500

    Fw.GetSocietyAccount('society_'..societyName, function(account)
        if not account or account.money < price then
            TriggerClientEvent('cr-laptop:notify', _source, L('society_insufficient'))
            return
        end

        account.removeMoney(price)

        exports.oxmysql:execute('INSERT INTO society_transactions (society, player_name, action, amount, date) VALUES (?, ?, ?, ?, NOW())', {
            'society_'..societyName,
            player.getName(),
            L('tx_checkbook'),
            -price
        })

        -- NOTE: coffre bancaire d'entreprise de pop_inventory (pas d'équivalent dans le Bridge).
        local ok = GetResourceState('pop_inventory') == 'started' and select(2, pcall(function()
            return exports.pop_inventory:AddItemToStaticChest('bank_company_' .. job.name, 'checkbook_company', 1, {
                company = job.name,
                companyLabel = job.label,
            })
        end)) == true

        if not ok then
            account.addMoney(price) -- coffre entreprise plein/erreur : on rembourse la société
            TriggerClientEvent('cr-laptop:notify', _source, L('checkbook_failed'))
            return
        end

        TriggerClientEvent('cr-laptop:notify', _source, L('checkbook_ordered', price))
        refreshSocietyFor(_source)
    end)
end)

-- Verser un salaire à un employé
RegisterServerEvent('cr-laptop:paySalary')
AddEventHandler('cr-laptop:paySalary', function(societyName, targetIdentifier, amount)
    local _source = source
    local player = Fw.Player(_source)

    if not player then return end

    local job = player.getJob()
    if job.name ~= societyName then
        TriggerClientEvent('cr-laptop:notify', _source, L('no_auth'))
        return
    end
    if not isBossJob(job) then
        TriggerClientEvent('cr-laptop:notify', _source, L('boss_only'))
        return
    end

    amount = math.floor(tonumber(amount) or 0)
    if amount <= 0 or type(targetIdentifier) ~= 'string' then
        TriggerClientEvent('cr-laptop:notify', _source, L('invalid_amount'))
        return
    end

    -- La cible doit être un employé de la société
    local target = Fw.PlayerFromIdentifier(targetIdentifier)
    if target then
        if target.getJob().name ~= societyName then return end
    elseif not Fw.IsOfflineEmployee(targetIdentifier, societyName) then
        return
    end

    Fw.GetSocietyAccount('society_'..societyName, function(account)
        if not (account and account.money >= amount) then
            TriggerClientEvent('cr-laptop:notify', _source, L('society_insufficient'))
            return
        end

        -- Débit de la société UNIQUEMENT une fois le crédit de l'employé réussi
        local function finish()
            account.removeMoney(amount)

            -- Enregistrer la transaction
            exports.oxmysql:execute('INSERT INTO society_transactions (society, player_name, action, amount, date) VALUES (?, ?, ?, ?, NOW())', {
                'society_'..societyName,
                L('tx_salary_paid'),
                L('tx_salary'),
                -amount
            })

            TriggerClientEvent('cr-laptop:notify', _source, L('salary_paid', amount))
            refreshSocietyFor(_source)
        end

        local function fail()
            TriggerClientEvent('cr-laptop:notify', _source, L('transfer_failed'))
        end

        if target then
            if not Bridge.AddMoney(target.source, 'bank', amount) then return fail() end
            TriggerClientEvent('cr-laptop:notify', target.source, L('transfer_received', amount))
            finish()
        else
            -- Joueur hors ligne : compte banque en base (users.accounts ESX, players.money QB)
            Fw.AddOfflineBank(targetIdentifier, amount, function(ok)
                if ok then finish() else fail() end
            end)
        end
    end)
end)

-- Virer un employé (changer son job)
RegisterServerEvent('cr-laptop:fireEmployee')
AddEventHandler('cr-laptop:fireEmployee', function(societyName, targetIdentifier)
    local _source = source
    local player = Fw.Player(_source)

    if not player then return end

    local job = player.getJob()
    if job.name ~= societyName then
        TriggerClientEvent('cr-laptop:notify', _source, L('no_auth'))
        return
    end
    if not isBossJob(job) then
        TriggerClientEvent('cr-laptop:notify', _source, L('boss_only'))
        return
    end

    local target = Fw.PlayerFromIdentifier(targetIdentifier)

    if target then
        if target.getJob().name ~= societyName then return end
        target.setJob('unemployed', 0)
        TriggerClientEvent('cr-laptop:notify', target.source, L('you_were_fired'))
    else
        Fw.SetJobOffline(targetIdentifier, societyName, 'unemployed', 0)
    end


    TriggerClientEvent('cr-laptop:notify', _source, L('employee_fired'))

    -- Forcer la mise à jour des données pour ce joueur
    -- On ré-émet l'événement getSocietyData comme si le client l'avait demandé
    -- Hack: on ne peut pas facilement appeler l'event handler avec une source différente via TriggerEvent
    -- Donc on notifie le client de refaire une demande
    TriggerClientEvent('cr-laptop:forceUpdate', _source)
end)

-- Promouvoir/Rétrograder un employé
RegisterServerEvent('cr-laptop:setGrade')
AddEventHandler('cr-laptop:setGrade', function(societyName, targetIdentifier, newGrade)
    local _source = source
    local player = Fw.Player(_source)

    if not player then return end

    local job = player.getJob()
    if job.name ~= societyName then
        TriggerClientEvent('cr-laptop:notify', _source, L('account_unauthorized'))
        return
    end
    if not isBossJob(job) then
        TriggerClientEvent('cr-laptop:notify', _source, L('boss_only'))
        return
    end

    newGrade = math.floor(tonumber(newGrade) or -1)
    if newGrade < 0 or not Fw.JobExists(societyName, newGrade) then
        TriggerClientEvent('cr-laptop:notify', _source, L('invalid_grade'))
        return
    end

    local target = Fw.PlayerFromIdentifier(targetIdentifier)

    if target then
        if target.getJob().name ~= societyName then return end
        target.setJob(societyName, newGrade)
        TriggerClientEvent('cr-laptop:notify', target.source, L('your_grade_updated'))
    else
        Fw.SetJobOffline(targetIdentifier, societyName, societyName, newGrade)
    end

    TriggerClientEvent('cr-laptop:notify', _source, L('grade_changed'))
    TriggerClientEvent('cr-laptop:forceUpdate', _source)
end)

-- Définir le matricule (numéro de casier) et le code casier d'un employé.
-- Consommé par pop_inventory (Config.LockerRooms) via les exports plus bas.
RegisterServerEvent('cr-laptop:setEmployeeLocker')
AddEventHandler('cr-laptop:setEmployeeLocker', function(societyName, targetIdentifier, matricule, code)
    local _source = source
    local player = Fw.Player(_source)

    if not player then return end

    local job = player.getJob()
    if job.name ~= societyName then
        TriggerClientEvent('cr-laptop:notify', _source, L('account_unauthorized'))
        return
    end

    if not isBossJob(job) then
        TriggerClientEvent('cr-laptop:notify', _source, L('boss_only'))
        return
    end

    matricule = tonumber(matricule)
    code = tostring(code or ''):match('^%s*(.-)%s*$')
    if code == '' then code = nil end
    if code and not code:match('^%d%d%d%d$') then
        TriggerClientEvent('cr-laptop:notify', _source, L('locker_code_digits'))
        return
    end

    Fw.SetLocker(targetIdentifier, societyName, matricule, code)

    TriggerClientEvent('cr-laptop:notify', _source, L('locker_updated'))
    TriggerClientEvent('cr-laptop:forceUpdate', _source)
end)

-- =============================
-- EXPORTS CASIERS (pop_inventory)
-- =============================
-- getEmployeeLockerNumber(identifier, job, cb) -> cb(matricule|nil)
exports('getEmployeeLockerNumber', function(identifier, job, cb)
    Fw.GetLockerNumber(identifier, job, function(matricule)
        cb(matricule)
    end)
end)

-- checkLockerCode(job, matricule, code, cb) -> cb(true|false)
exports('checkLockerCode', function(job, matricule, code, cb)
    Fw.GetLockerCode(job, matricule, function(storedCode)
        cb(storedCode ~= nil and tostring(storedCode) == tostring(code))
    end)
end)

-- Créer la table des transactions si elle n'existe pas
-- Créer la table des transactions si elle n'existe pas
Citizen.CreateThread(function()
    Citizen.Wait(5000) -- Attendre que MySQL soit prêt
    exports.oxmysql:execute([[
        CREATE TABLE IF NOT EXISTS society_transactions (
            id INT AUTO_INCREMENT PRIMARY KEY,
            society VARCHAR(60) NOT NULL,
            player_name VARCHAR(100),
            action VARCHAR(50),
            amount INT,
            date DATETIME
        )
    ]])
    print('^2[LAPTOP] Table society_transactions créée/vérifiée^0')

    -- NOTE: table ESX ; QBCore/Qbox utilisent player_vehicles (Fw.RegisterVehicle).
    if Bridge.Framework == 'esx' then
        exports.oxmysql:execute([[
            CREATE TABLE IF NOT EXISTS `owned_vehicles` (
                `plate` varchar(12) NOT NULL,
                `owner` varchar(60) DEFAULT NULL,
                `vehicle` longtext,
                `type` varchar(20) DEFAULT 'car',
                `job` varchar(20) DEFAULT NULL,
                `stored` tinyint(1) DEFAULT 0,
                PRIMARY KEY (`plate`)
            )
        ]])
        print('^2[LAPTOP] Table owned_vehicles créée/vérifiée^0')
    end

    exports.oxmysql:execute([[
        CREATE TABLE IF NOT EXISTS `d8_chests` (
            `id` INT AUTO_INCREMENT PRIMARY KEY,
            `property_id` VARCHAR(50) NOT NULL,
            `name` VARCHAR(100),
            `x` FLOAT,
            `y` FLOAT,
            `z` FLOAT,
            `heading` FLOAT
        )
    ]])
    print('^2[LAPTOP] Table d8_chests créée/vérifiée^0')
end)

-- LOGIQUE COMMANDE VEHICULES --

RegisterServerEvent('pop_management:buyVehicle')
AddEventHandler('pop_management:buyVehicle', function(data)
    local _source = source
    local player = Fw.Player(_source)
    if not player then return end

    local job = player.getJob()

    -- Achat avec l'argent de la société : réservé au patron
    if not isBossJob(job) then
        TriggerClientEvent('cr-laptop:notify', _source, L('boss_only'))
        return
    end

    -- Prix et job cible lus dans le catalogue serveur (jamais ceux du client)
    if type(data) ~= 'table' or type(data.model) ~= 'string' then return end
    if purchaseOnCooldown(_source) then return end
    local carDef = CarCatalog[data.model:lower()]
    if not carDef then
        TriggerClientEvent('cr-laptop:notify', _source, L('vehicle_not_in_catalog'))
        return
    end
    local price = carDef.price
    data.targetJob = carDef.job
    data.color = tostring(data.color or 'black'):sub(1, 32)

    local tvaRate = GlobalState.tva or 20
    local taxAmount = math.floor(price * (tvaRate / 100))
    local finalPrice = price + taxAmount

    local accountName = Config.PaymentAccount or ('society_' .. job.name)
    if accountName == '' then accountName = 'society_' .. job.name end

    local targetSociety = job.name
    if data.targetJob then
        targetSociety = data.targetJob
    end

    local function processOrder()
        exports.oxmysql:insert('INSERT INTO dealership_orders (user_identifier, society, vehicle_model, vehicle_color, ordered_at, status, customer_name) VALUES (?, ?, ?, ?, ?, ?, ?)', {
            player.getIdentifier(),
            targetSociety, -- Utilise le job cible si défini (ex: police), sinon le job de l'acheteur (cardealer)
            data.model,
            data.color,
            os.time(),
            'pending',
            player.getName()
        }, function(insertId)
            if insertId then
                if Config.YouToolValidationRequired then
                    TriggerClientEvent('cr-laptop:notifyLogo', _source, {
                        image = "nui://pop_management/html/46001a-12.webp",
                        title = "YouTool",
                        message = L('vehicle_order_pending', data.model),
                        duration = 7000
                    })
                else
                    local waitMinutes = math.floor(Config.DeliveryTime / 60000)
                    TriggerClientEvent('cr-laptop:notifyLogo', _source, {
                        image = "nui://pop_management/html/46001a-12.webp",
                        title = "PDM",
                        message = L('vehicle_order_eta', data.model, waitMinutes),
                        duration = 7000
                    })
                end

                -- Notif au job YouTool : nouvelle commande véhicule à traiter
                notifyYouToolStaff({
                    image = "nui://pop_management/html/3b2d2b-3.png",
                    title = L('deliveries_youtool'),
                    message = L('new_vehicle_order', data.model, player.getName()),
                    duration = 8000
                })
                -- Le client voit son blip "Ma commande" au Port dès maintenant
                TriggerClientEvent('pop_management:client:refreshMyOrders', _source)

                exports.oxmysql:execute('INSERT INTO society_transactions (society, player_name, action, amount, date) VALUES (?, ?, ?, ?, NOW())', {
                    accountName,
                    player.getName(),
                    L('tx_vehicle_purchase', data.model, targetSociety, taxAmount),
                    -finalPrice
                })

                -- Credit TVA to society_gouv
                if taxAmount > 0 then
                    local accountUsName = Config.GouvUSAccount or 'society_gouv'
                    Fw.GetSocietyAccount(accountUsName, function(gouvAccount)
                        if gouvAccount then
                            gouvAccount.addMoney(taxAmount)
                        else
                            Fw.SqlSocietyAdd(accountUsName, taxAmount)
                        end
                    end)
                end

                refreshSocietyFor(_source)
            end
        end)
    end

    Fw.GetSocietyAccount(accountName, function(account)
        local currentMoney = 0
        if account then currentMoney = tonumber(account.money) or 0 end

        if account and currentMoney >= finalPrice then
            account.removeMoney(finalPrice)
            processOrder()
        else
            -- Fallback SQL direct si ESX ne trouve pas le compte
            Fw.SqlSocietyMoney(accountName, function(sqlMoney)
                if sqlMoney and tonumber(sqlMoney) >= finalPrice then
                    Fw.SqlSocietyRemove(accountName, finalPrice)
                    processOrder()
                else
                    TriggerClientEvent('cr-laptop:notify', _source, L('funds_insufficient_account', sqlMoney or 'NIL', finalPrice, accountName))
                end
            end)
        end
    end)
end)

-- Véhicules retirés au Port en attente d'enregistrement / clés (anti-injection client)
local PendingVehicleRegister = {}
local RegisteredPlates = {}
AddEventHandler('playerDropped', function()
    PendingVehicleRegister[source] = nil
    RegisteredPlates[source] = nil
    playerCooldowns[source] = nil
    purchaseCooldowns[source] = nil
end)

-- Plaque générée côté serveur (8 caractères, unique dans la table véhicules du framework)
local PLATE_CHARSET = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789'
local function generateUniquePlate()
    for _ = 1, 20 do
        local plate = ''
        for _ = 1, 8 do
            local r = math.random(1, #PLATE_CHARSET)
            plate = plate .. PLATE_CHARSET:sub(r, r)
        end
        if not Fw.PlateTaken(plate) then
            return plate
        end
    end
    return nil
end

-- Hash de modèle normalisé (signé/non signé selon la source)
local function normHash(h)
    h = tonumber(h)
    if not h then return nil end
    return math.floor(h) % 4294967296
end

RegisterServerEvent('pop_management:registerVehicle')
AddEventHandler('pop_management:registerVehicle', function(plate, model, society, vehicleProps)
    local _source = source
    local player = Fw.Player(_source)
    if not player then return end

    -- Uniquement pour un véhicule réellement retiré au Port par ce joueur
    local pending = PendingVehicleRegister[_source]
    if not pending or pending.society ~= society or type(plate) ~= 'string' or type(vehicleProps) ~= 'table' then return end

    -- Le modèle doit être celui commandé, la plaque celle générée par le serveur
    if normHash(vehicleProps.model) ~= normHash(GetHashKey(pending.model)) then
        print(('[POP_MANAGEMENT] registerVehicle refusé src=%s : modèle %s ~= %s'):format(tostring(_source), tostring(vehicleProps.model), tostring(pending.model)))
        return
    end
    local cleanPlate = plate:upper():gsub('^%s+', ''):gsub('%s+$', '')
    if not pending.plate or cleanPlate ~= pending.plate then
        print(('[POP_MANAGEMENT] registerVehicle refusé src=%s : plaque %s ~= %s'):format(tostring(_source), tostring(cleanPlate), tostring(pending.plate)))
        return
    end
    PendingVehicleRegister[_source] = nil
    plate = pending.plate
    vehicleProps.plate = plate
    RegisteredPlates[_source] = plate

    -- On définit le propriétaire : society_police, society_ambulance etc.
    local owner = 'society_' .. society

    -- INSERTION 1: table du framework (owned_vehicles ESX, player_vehicles QBCore/Qbox)
    Fw.RegisterVehicle(_source, owner, plate, vehicleProps, society, pending.model)

    -- INSERTION 2: Table persistent_vehicles (Persistence Custom - Fivem-Vehicle-Persistence)
    -- Le user a fourni le schéma : plate, owner_id, vehicle_data
    -- Seulement si pop_vehiclepersistence tourne (c'est lui qui crée la table).
    if GetResourceState('pop_vehiclepersistence') ~= 'started' then return end
    exports.oxmysql:insert('INSERT INTO persistent_vehicles (plate, owner_id, vehicle_data) VALUES (?, ?, ?)', {
        plate,
        owner, -- owner_id (ex: society_police)
        json.encode(vehicleProps)
    }, function(id)
        -- Pas forcément d'ID retourné sur MyISAM sans AI, mais on log
        print('[POP_MANAGEMENT] Véhicule enregistré dans persistent_vehicles: ' .. plate)
    end)
end)

Citizen.CreateThread(function()
    while true do
        Citizen.Wait(60000) -- Check chaque minute
        -- Timer de SECOURS véhicules : si aucun employé YouTool n'a validé, la commande
        -- passe quand même en 'ready' après Config.DeliveryTime (validation = instantané).
        if Config.EnableDeliverySystem then
            local currentTime = os.time()
            local deliverySeconds = Config.DeliveryTime / 1000
            local thresholdTime = currentTime - deliverySeconds

            exports.oxmysql:execute('SELECT id, user_identifier, vehicle_model FROM dealership_orders WHERE status = ? AND ordered_at <= ?', {'pending', thresholdTime}, function(orders)
                if orders and #orders > 0 then
                    -- Mark them as ready in ONE query to avoid queueing massive amounts of queries to Node.js
                    exports.oxmysql:update('UPDATE dealership_orders SET status = ? WHERE status = ? AND ordered_at <= ?', {'ready', 'pending', thresholdTime}, function()
                        for _, order in ipairs(orders) do
                            local player = Fw.PlayerFromIdentifier(order.user_identifier)
                            if player then
                                TriggerClientEvent('cr-laptop:notify', player.source, L('import_arrived', order.vehicle_model))
                                -- Force l'interface à se mettre à jour si le joueur est dessus
                                TriggerClientEvent('cr-laptop:forceUpdate', player.source)
                                TriggerClientEvent('pop_management:client:refreshMyOrders', player.source)
                            end
                        end
                    end)
                end
            end)
        end
    end
end)

RegisterServerEvent('pop_management:checkOrders')
AddEventHandler('pop_management:checkOrders', function()
    local _source = source
    local player = Fw.Player(_source)
    if not player then return end

    exports.oxmysql:execute('SELECT * FROM dealership_orders WHERE user_identifier = ? AND status = ?', {player.getIdentifier(), 'ready'}, function(orders)
        TriggerClientEvent('pop_management:openClaimMenu', _source, orders)
    end)
end)

RegisterServerEvent('pop_management:claimVehicle')
AddEventHandler('pop_management:claimVehicle', function(orderId)
    local _source = source
    local player = Fw.Player(_source)
    if not player then return end

    exports.oxmysql:execute('SELECT * FROM dealership_orders WHERE id = ? AND user_identifier = ?', {orderId, player.getIdentifier()}, function(result)
        if result and result[1] and result[1].status == 'ready' then
            local order = result[1]

            -- Update status (atomique : un seul retrait possible)
            exports.oxmysql:execute('UPDATE dealership_orders SET status = ? WHERE id = ? AND status = ?', {'delivered', orderId, 'ready'}, function(rc)
                local affected = type(rc) == 'table' and rc.affectedRows or rc
                if not (affected and affected > 0) then return end
                CreateThread(function()
                    local plate = generateUniquePlate()
                    if not plate then
                        exports.oxmysql:execute('UPDATE dealership_orders SET status = ? WHERE id = ? AND status = ?', {'ready', orderId, 'delivered'})
                        TriggerClientEvent('cr-laptop:notify', _source, L('plate_error'))
                        return
                    end
                    PendingVehicleRegister[_source] = { model = tostring(order.vehicle_model):lower(), society = order.society, plate = plate }
                    TriggerClientEvent('pop_management:spawnClaimedVehicle', _source, order.vehicle_model, order.vehicle_color, order.society, plate)
                    TriggerClientEvent('cr-laptop:notify', _source, L('vehicle_out'))
                end)
            end)
        else
            TriggerClientEvent('cr-laptop:notify', _source, L('order_not_ready'))
        end
    end)
end)

RegisterServerEvent('pop_management:giveVehicleKey')
AddEventHandler('pop_management:giveVehicleKey', function(plate)
    local _source = source
    if type(plate) ~= 'string' or RegisteredPlates[_source] ~= plate:upper() then return end
    RegisteredPlates[_source] = nil

    if not Config.UseTabInventoryKeys then
        TriggerClientEvent('cr-laptop:notify', _source, L('keys_not_supported', plate))
        return
    end

    local meta = {
        plate = string.upper(plate),
        description = L('key_plate_desc', string.upper(plate))
    }

    -- Objet clé via le Bridge (inventaire détecté)
    if Bridge.AddItem(_source, 'carkeys', 1, meta) then
         TriggerClientEvent('cr-laptop:notify', _source, L('keys_received', plate))
    else
        print('[ERROR] AddItem carkeys failed for ' .. tostring(_source))
    end
end)

-- Recruter un employé via ox_target
RegisterServerEvent('pop_management:recruitEmployee')
AddEventHandler('pop_management:recruitEmployee', function(targetId)
    local _source = source
    local player = Fw.Player(_source)
    local target = Fw.Player(targetId)

    if not player or not target or targetId == _source then return end

    -- Le joueur recruté doit être à proximité
    local pA, pB = GetPlayerPed(_source), GetPlayerPed(target.source)
    if pA == 0 or pB == 0 or #(GetEntityCoords(pA) - GetEntityCoords(pB)) > 10.0 then return end

    local job = player.getJob()

    -- Vérifier que le joueur qui recrute est boss
    if job.grade_name == 'boss' then
        target.setJob(job.name, 0)
        TriggerClientEvent('cr-laptop:notify', _source, L('recruited', target.getName()))
        TriggerClientEvent('cr-laptop:notify', targetId, L('you_were_recruited', job.label))
    else
        TriggerClientEvent('cr-laptop:notify', _source, L('no_auth_recruit'))
    end
end)

-- Recherche de joueurs pour suggestions (Dynasty 8)
registerCallback('pop_management:getPlayersForSuggestion', function(source, cb, search)
    local player = Fw.Player(source)
    if not player or player.getJob().name ~= 'dynasty8' then return cb({}) end
    local pattern = '%' .. tostring(search or ''):sub(1, 50) .. '%'

    Fw.SearchPlayers(pattern, function(results)
        local players = {}
        if results then
            for _, v in ipairs(results) do
                table.insert(players, {
                    identifier = v.identifier,
                    name = (v.firstname or '') .. ' ' .. (v.lastname or '')
                })
            end
        end
        cb(players)
    end)
end)

-- Attribuer un locataire (Dynasty 8)
RegisterServerEvent('pop_management:setD8Tenant')
AddEventHandler('pop_management:setD8Tenant', function(data)
    local _source = source
    local player = Fw.Player(_source)
    if not player then return end

    -- Vérifier le job
    if player.getJob().name ~= 'dynasty8' then
        return
    end

    if type(data) ~= 'table' or type(data.identifier) ~= 'string' then return end
    local target = Fw.PlayerFromIdentifier(data.identifier)
    local targetName = L('unknown')

    if target then
        targetName = target.getName()
        TriggerClientEvent('cr-laptop:notify', target.source, L('new_lease'))
    end

    TriggerClientEvent('cr-laptop:notify', _source, L('tenant_added', targetName))

    -- Ici on pourrait ajouter une insertion SQL si on avait une table pour les baux
    -- Pour l'instant on se contente de la confirmation visuelle et de la notification
end)

local ServerSectorRequests = {
    {
        id = 1,
        sector = 'economie',
        entity = 'Premium Deluxe Motorsport',
        job = 'cardealer',
        object = L('subsidy_demo_1'),
        amount = 25000,
        status = 'pending'
    },
    {
        id = 2,
        sector = 'social',
        entity = 'Dynasty 8',
        job = 'dynasty8',
        object = L('subsidy_demo_2'),
        amount = 35000,
        status = 'pending'
    },
    {
        id = 3,
        sector = 'services_publics',
        entity = 'Los Santos Police Department',
        job = 'police',
        object = L('subsidy_demo_3'),
        amount = 15000,
        status = 'pending'
    },
    {
        id = 4,
        sector = 'sante',
        entity = 'Los Santos Medical Center',
        job = 'ambulance',
        object = L('subsidy_demo_4'),
        amount = 20000,
        status = 'pending'
    },
    {
        id = 5,
        sector = 'culture',
        entity = 'Galaxy Club LS',
        job = 'cardealer',
        object = L('subsidy_demo_5'),
        amount = 10000,
        status = 'pending'
    },
    {
        id = 6,
        sector = 'justice',
        entity = L('subsidy_demo_lawfirm'),
        job = 'cardealer',
        object = L('subsidy_demo_6'),
        amount = 8000,
        status = 'pending'
    }
}

-- =============================
-- GOUV (ADMINISTRATION BC)
-- =============================
RegisterServerEvent('pop_management:requestGouvData')
AddEventHandler('pop_management:requestGouvData', function()
    local _source = source
    local player = Fw.Player(_source)
    if not player then return end

    local job = player.getJob()
    if not Config.DevMode and job.name ~= 'gouv' then return end

    local accountName = Config.GouvUSAccount or 'society_gouv'
    if job.name == 'gouv' then accountName = 'society_' .. job.name end

    Fw.GetSocietyAccount(accountName, function(account)
        local money = account and account.money or 0

        Fw.GetJobMembers(job.name, function(employees)
            employees = employees or {}

            local proceedWithVehicles = function(vehicles)
                vehicles = vehicles or {}
                Fw.GetJobsList(function(jobsList)
                    local availableJobs = {}
                    if jobsList then
                        for _, j in ipairs(jobsList) do
                            if j.name ~= 'unemployed' and j.name ~= 'gouv' then
                                table.insert(availableJobs, {
                                    name = j.name,
                                    label = j.label
                                })
                            end
                        end
                    end

                    local formattedVehicles = {}
                    for _, v in ipairs(vehicles) do
                        local vModel = L('unknown')
                        if v.vehicle then
                            local valid, props = pcall(json.decode, v.vehicle)
                            if valid and props then
                                vModel = props.model
                            end
                        end
                        table.insert(formattedVehicles, {
                            model = vModel,
                            plate = v.plate,
                            driver = (v.stored == 1 or v.stored == true) and L('veh_garage') or L('veh_out')
                        })
                    end

                    -- Check if boss by grade name or if the grade index is high (e.g. grade 3 or 4)
                    local isBoss = Config.DevMode or (job.grade_name == 'boss' or job.grade_name == 'adjoint' or job.grade_name == 'secretaire' or job.grade_name == 'maire' or job.grade_name == 'president' or job.grade >= 3)

                    local gouvData = {
                        money = money,
                        employees = employees,
                        vehicles = formattedVehicles,
                        playerGradeLabel = (Config.DevMode and L('dev_mode')) or job.grade_label,
                        isBoss = isBoss,
                        sectorRequests = ServerSectorRequests,
                        availableJobs = availableJobs,
                        tva = GlobalState.tva or 20
                    }
                    TriggerClientEvent('pop_management:receiveGouvData', _source, gouvData)
                end)
            end

            Fw.GetSocietyVehicles(accountName, job.name, proceedWithVehicles)
        end)
    end)
end)

RegisterServerEvent('pop_management:grantSubsidy')
AddEventHandler('pop_management:grantSubsidy', function(requestId)
    local _source = source
    local player = Fw.Player(_source)
    if not player then return end

    local job = player.getJob()
    if not isGouvBoss(job) then return end
    requestId = tonumber(requestId)

    local request = nil
    for _, r in ipairs(ServerSectorRequests) do
        if r.id == requestId then
            request = r
            break
        end
    end

    if not request then
        TriggerClientEvent('cr-laptop:notify', _source, L('request_not_found'))
        return
    end

    if request.status ~= 'pending' then
        TriggerClientEvent('cr-laptop:notify', _source, L('request_already_done'))
        return
    end

    local amount = request.amount
    local targetJob = request.job
    local accountGouvName = Config.GouvUSAccount or 'society_gouv'
    local accountTargetName = 'society_' .. targetJob

    local function completeTransfer()
        request.status = 'granted'

        -- Record transactions
        exports.oxmysql:execute('INSERT INTO society_transactions (society, player_name, action, amount, date) VALUES (?, ?, ?, ?, NOW())', {
            accountGouvName,
            player.getName(),
            L('tx_subsidy_granted', request.entity, request.object),
            -amount
        })

        exports.oxmysql:execute('INSERT INTO society_transactions (society, player_name, action, amount, date) VALUES (?, ?, ?, ?, NOW())', {
            accountTargetName,
            L('gov_admin_name'),
            L('tx_subsidy_received', request.object),
            amount
        })

        -- Notify players
        TriggerClientEvent('cr-laptop:notify', _source, L('subsidy_granted', amount, request.entity))

        -- Notify target job employees online
        local plist = Bridge.GetPlayers()
        for i=1, #plist, 1 do
            local target = Fw.Player(plist[i])
            if target and target.getJob().name == targetJob then
                TriggerClientEvent('cr-laptop:notifyLogo', target.source, {
                    logo = "gouv.png",
                    title = L('gov_admin_name'),
                    message = L('subsidy_received', amount),
                    duration = 10000
                })
            end
        end

        refreshSocietyJob(targetJob)
        TriggerClientEvent('cr-laptop:forceUpdate', _source)
    end

    Fw.GetSocietyAccount(accountGouvName, function(accountGouv)
        Fw.GetSocietyAccount(accountTargetName, function(accountTarget)
            if accountGouv and accountGouv.money >= amount then
                accountGouv.removeMoney(amount)
                if accountTarget then
                    accountTarget.addMoney(amount)
                else
                    Fw.SqlSocietyAdd(accountTargetName, amount)
                end
                completeTransfer()
            else
                Fw.SqlSocietyMoney(accountGouvName, function(sqlMoney)
                    if sqlMoney and tonumber(sqlMoney) >= amount then
                        Fw.SqlSocietyRemove(accountGouvName, amount)
                        Fw.SqlSocietyAdd(accountTargetName, amount)
                        completeTransfer()
                    else
                        TriggerClientEvent('cr-laptop:notify', _source, L('gov_funds_insufficient'))
                    end
                end)
            end
        end)
    end)
end)

RegisterServerEvent('pop_management:refuseSubsidy')
AddEventHandler('pop_management:refuseSubsidy', function(requestId)
    local _source = source
    local player = Fw.Player(_source)
    if not player then return end

    local job = player.getJob()
    if not isGouvBoss(job) then return end
    requestId = tonumber(requestId)

    for _, r in ipairs(ServerSectorRequests) do
        if r.id == requestId then
            if r.status == 'pending' then
                r.status = 'refused'
                TriggerClientEvent('cr-laptop:notify', _source, L('request_refused'))
                TriggerClientEvent('cr-laptop:forceUpdate', _source)
            else
                TriggerClientEvent('cr-laptop:notify', _source, L('request_already_done'))
            end
            return
        end
    end
end)

RegisterServerEvent('pop_management:createAndGrantSubsidy')
AddEventHandler('pop_management:createAndGrantSubsidy', function(data)
    local _source = source
    local player = Fw.Player(_source)
    if not player then return end

    local job = player.getJob()
    if not isGouvBoss(job) then return end

    if type(data) ~= 'table' or not data.sector or not data.entity or not data.job or not data.amount or not data.object then
        TriggerClientEvent('cr-laptop:notify', _source, L('subsidy_invalid_data'))
        return
    end

    local amount = math.floor(tonumber(data.amount) or 0)
    if amount <= 0 then
        TriggerClientEvent('cr-laptop:notify', _source, L('subsidy_invalid_amount'))
        return
    end
    if type(data.job) ~= 'string' or not Fw.JobExists(data.job, 0) then
        TriggerClientEvent('cr-laptop:notify', _source, L('subsidy_invalid_data'))
        return
    end
    data.entity = escapeHtml(data.entity):sub(1, 100)
    data.object = escapeHtml(data.object):sub(1, 100)
    data.sector = tostring(data.sector):sub(1, 50)

    local targetJob = data.job
    local accountGouvName = Config.GouvUSAccount or 'society_gouv'
    local accountTargetName = 'society_' .. targetJob

    local function completeTransfer()
        local newId = 1
        for _, r in ipairs(ServerSectorRequests) do
            if r.id >= newId then
                newId = r.id + 1
            end
        end

        table.insert(ServerSectorRequests, {
            id = newId,
            sector = data.sector,
            entity = data.entity,
            job = data.job,
            object = data.object,
            amount = amount,
            status = 'granted'
        })

        -- Record transactions
        exports.oxmysql:execute('INSERT INTO society_transactions (society, player_name, action, amount, date) VALUES (?, ?, ?, ?, NOW())', {
            accountGouvName,
            player.getName(),
            L('tx_subsidy_granted', data.entity, data.object),
            -amount
        })

        exports.oxmysql:execute('INSERT INTO society_transactions (society, player_name, action, amount, date) VALUES (?, ?, ?, ?, NOW())', {
            accountTargetName,
            L('gov_admin_name'),
            L('tx_subsidy_received', data.object),
            amount
        })

        -- Notify players
        TriggerClientEvent('cr-laptop:notify', _source, L('subsidy_granted', amount, data.entity))

        -- Notify target job employees online
        local plist = Bridge.GetPlayers()
        for i=1, #plist, 1 do
            local target = Fw.Player(plist[i])
            if target and target.getJob().name == targetJob then
                TriggerClientEvent('cr-laptop:notifyLogo', target.source, {
                    logo = "gouv.png",
                    title = L('gov_admin_name'),
                    message = L('subsidy_received', amount),
                    duration = 10000
                })
            end
        end

        refreshSocietyJob(targetJob)
        TriggerClientEvent('cr-laptop:forceUpdate', _source)
    end

    Fw.GetSocietyAccount(accountGouvName, function(accountGouv)
        Fw.GetSocietyAccount(accountTargetName, function(accountTarget)
            if accountGouv and accountGouv.money >= amount then
                accountGouv.removeMoney(amount)
                if accountTarget then
                    accountTarget.addMoney(amount)
                else
                    Fw.SqlSocietyAdd(accountTargetName, amount)
                end
                completeTransfer()
            else
                Fw.SqlSocietyMoney(accountGouvName, function(sqlMoney)
                    if sqlMoney and tonumber(sqlMoney) >= amount then
                        Fw.SqlSocietyRemove(accountGouvName, amount)
                        Fw.SqlSocietyAdd(accountTargetName, amount)
                        completeTransfer()
                    else
                        TriggerClientEvent('cr-laptop:notify', _source, L('gov_funds_insufficient'))
                    end
                end)
            end
        end)
    end)
end)

RegisterServerEvent('pop_management:changeTva')
AddEventHandler('pop_management:changeTva', function(tva)
    local _source = source
    local player = Fw.Player(_source)
    if not player then return end
    if not isGouvBoss(player.getJob()) then return end

    local newTva = tonumber(tva)
    if not newTva or newTva < 0 or newTva > 100 then
        TriggerClientEvent('cr-laptop:notify', _source, L('tva_invalid'))
        return
    end

    GlobalState.tva = newTva
    exports.oxmysql:execute('INSERT INTO tab_settings (setting_key, setting_value) VALUES (?, ?) ON DUPLICATE KEY UPDATE setting_value = ?', {'tva', tostring(newTva), tostring(newTva)})

    TriggerClientEvent('cr-laptop:notify', _source, L('tva_updated', newTva))
    Bridge.Notify(-1, L('tva_broadcast', newTva))
end)

RegisterServerEvent('pop_management:createWorkContract')
AddEventHandler('pop_management:createWorkContract', function(data)
    local _source = source
    local player = Fw.Player(_source)
    if not player then return end
    if not Config.DevMode and player.getJob().name ~= 'gouv' then return end

    local meta = {
        description = L('contract_item_desc', tostring(data and data.name or '?'), tostring(data and data.job or '?'), tostring(data and data.salary or 0)),
        type = L('contract_item_type')
    }

    if Bridge.AddItem(_source, 'paper', 1, meta) then
        TriggerClientEvent('cr-laptop:notify', _source, L('contract_printed'))
    else
        TriggerClientEvent('cr-laptop:notify', _source, L('contract_error'))
    end
end)

RegisterServerEvent('pop_management:publishGouvNews')
AddEventHandler('pop_management:publishGouvNews', function(data)
    local _source = source
    local player = Fw.Player(_source)
    if not player then return end
    if not Config.DevMode and player.getJob().name ~= 'gouv' then return end

    -- Announce to the server
    TriggerClientEvent('cr-laptop:notifyLogo', -1, {
        logo = "gouv.png",
        title = L('gov_news_title', escapeHtml(data and data.type)),
        message = escapeHtml(data and data.title) .. "<br><br>" .. escapeHtml(data and data.content),
        duration = 15000
    })
    TriggerClientEvent('cr-laptop:notify', _source, L('news_sent'))
end)

RegisterServerEvent('pop_management:scheduleCouncil')
AddEventHandler('pop_management:scheduleCouncil', function()
    local _source = source
    TriggerClientEvent('cr-laptop:notify', _source, L('council_scheduled'))
end)

RegisterServerEvent('pop_management:startCouncil')
AddEventHandler('pop_management:startCouncil', function()
    local _source = source
    TriggerClientEvent('cr-laptop:notify', _source, L('council_started'))
end)

RegisterServerEvent('pop_management:pauseCouncil')
AddEventHandler('pop_management:pauseCouncil', function()
    local _source = source
    TriggerClientEvent('cr-laptop:notify', _source, L('council_paused'))
end)

RegisterServerEvent('pop_management:endCouncil')
AddEventHandler('pop_management:endCouncil', function()
    local _source = source
    TriggerClientEvent('cr-laptop:notify', _source, L('council_ended'))
end)

-- =============================================
-- YOUTOOL B2B ORDER SYSTEM
-- =============================================
RegisterServerEvent('pop_management:buyYouToolItem')
AddEventHandler('pop_management:buyYouToolItem', function(model, label, quantity, price, coords)
    local _source = source
    local player = Fw.Player(_source)
    if not player then return end

    local job = player.getJob()
    quantity = math.floor(tonumber(quantity) or 1)
    -- Prix catalogue serveur (le prix client est ignoré)
    local def = YouToolCatalog[model]
    if not def or quantity > 100 then return end
    label = def.label
    price = def.price * quantity

    local deliveryCoords = nil
    if type(coords) == 'table' then
        local cx, cy, cz = tonumber(coords.x), tonumber(coords.y), tonumber(coords.z)
        if cx and cy and cz then
            deliveryCoords = ('%.2f,%.2f,%.2f'):format(cx, cy, cz)
        end
    end

    if quantity < 1 or price < 0 then return end

    local tvaRate = GlobalState.tva or 20
    local taxAmount = math.floor(price * (tvaRate / 100))
    local finalPrice = price + taxAmount

    local isUnemployed = (job.name == 'unemployed')
    local accountName = 'society_' .. job.name

    -- Achat avec l'argent de la société : réservé au patron
    if not isUnemployed and not isBossJob(job) then
        TriggerClientEvent('cr-laptop:notify', _source, L('boss_only'))
        return
    end
    if purchaseOnCooldown(_source) then return end

    -- Helper to finalize the purchase
    local function completeYouToolPurchase()
        local deliverySeconds = math.floor((Config.YouToolDeliveryTime or 120000) / 1000)

        exports.oxmysql:execute('INSERT INTO youtool_orders (society, item_model, item_label, quantity, price, status, delivery_time, user_identifier, customer_name, delivery_coords) VALUES (?, ?, ?, ?, ?, ?, DATE_ADD(NOW(), INTERVAL ? SECOND), ?, ?, ?)', {
            job.name,
            model,
            label,
            quantity,
            finalPrice,
            'pending',
            deliverySeconds,
            player.getIdentifier(),
            player.getName(),
            deliveryCoords
        }, function(insertId)
            print(('[YouTool][buy] colis enregistré id=%s society=%s %sx %s'):format(tostring(insertId), tostring(job.name), tostring(quantity), tostring(label)))
            -- Log transaction if not unemployed
            if not isUnemployed then
                exports.oxmysql:execute('INSERT INTO society_transactions (society, player_name, action, amount, date) VALUES (?, ?, ?, ?, NOW())', {
                    accountName,
                    player.getName(),
                    L('tx_youtool_purchase', quantity, label, taxAmount),
                    -finalPrice
                })
            end

            -- Credit TVA to society_gouv
            if taxAmount > 0 then
                local accountUsName = Config.GouvUSAccount or 'society_gouv'
                Fw.GetSocietyAccount(accountUsName, function(gouvAccount)
                    if gouvAccount then
                        gouvAccount.addMoney(taxAmount)
                    else
                        Fw.SqlSocietyAdd(accountUsName, taxAmount)
                    end
                end)
            end

            -- Notify the customer (commettant) : commande en attente de validation
            if Config.YouToolValidationRequired then
                TriggerClientEvent('cr-laptop:notifyLogo', _source, {
                    image = "nui://pop_management/html/a68217-7.png",
                    title = "YouTool",
                    message = L('yt_item_pending', quantity, label),
                    duration = 6000
                })
            else
                local deliveryMin = math.floor(deliverySeconds / 60)
                local deliveryText = deliveryMin > 0 and L('time_min', deliveryMin) or L('time_sec', deliverySeconds)
                TriggerClientEvent('cr-laptop:notifyLogo', _source, {
                    image = "nui://pop_management/html/a68217-7.png",
                    title = "YouTool B2B",
                    message = L('yt_item_registered', quantity, label, deliveryText),
                    duration = 6000
                })
            end

            -- Notif au job YouTool : nouvelle commande colis à traiter
            notifyYouToolStaff({
                image = "nui://pop_management/html/ex2s5794f1uah14nfiwu38w42ht1.png",
                title = L('deliveries_youtool'),
                message = L('new_package_order', quantity, label, player.getName()),
                duration = 8000
            })

            -- Le client voit son blip "Ma commande" au Port dès maintenant
            TriggerClientEvent('pop_management:client:refreshMyOrders', _source)

            -- Carton physique posé sur l'étagère du Port immédiatement
            TriggerClientEvent('pop_management:shelfRefresh', -1)

            -- Force NUI refresh for society members
            local plist = Bridge.GetPlayers()
            for i=1, #plist, 1 do
                local target = Fw.Player(plist[i])
                if target and target.getJob().name == job.name then
                    TriggerClientEvent('cr-laptop:forceUpdate', target.source)
                    TriggerClientEvent('pop_management:client:updateYouToolOrders', target.source)
                end
            end
        end)
    end

    if isUnemployed then
        -- Personal bank check
        if Bridge.GetMoney(_source, 'bank') >= finalPrice and Bridge.RemoveMoney(_source, 'bank', finalPrice) then
            completeYouToolPurchase()
        else
            TriggerClientEvent('cr-laptop:notify', _source, L('bank_insufficient'))
        end
    else
        -- Company account check
        Fw.GetSocietyAccount(accountName, function(account)
            local currentMoney = 0
            if account then currentMoney = tonumber(account.money) or 0 end

            if account and currentMoney >= finalPrice then
                account.removeMoney(finalPrice)
                completeYouToolPurchase()
            else
                -- Fallback SQL direct
                Fw.SqlSocietyMoney(accountName, function(sqlMoney)
                    if sqlMoney and tonumber(sqlMoney) >= finalPrice then
                        Fw.SqlSocietyRemove(accountName, finalPrice)
                        completeYouToolPurchase()
                    else
                        TriggerClientEvent('cr-laptop:notify', _source, L('company_funds_insufficient'))
                    end
                end)
            end
        end)
    end
end)

-- =============================================
-- YOUTOOL B2B — COMMANDE GROUPÉE (PANIER)
-- =============================================
-- Reçoit un tableau d'articles [{model,label,quantity,price}] et traite
-- le tout en une seule vérification de fonds + débit.
RegisterServerEvent('pop_management:buyYouToolCart')
AddEventHandler('pop_management:buyYouToolCart', function(items, coords)
    local _source = source
    local player = Fw.Player(_source)
    if not player then return end

    local deliveryCoords = nil
    if type(coords) == 'table' then
        local cx, cy, cz = tonumber(coords.x), tonumber(coords.y), tonumber(coords.z)
        if cx and cy and cz then
            deliveryCoords = ('%.2f,%.2f,%.2f'):format(cx, cy, cz)
        end
    end

    if type(items) ~= 'table' or #items == 0 then return end

    local job          = player.getJob()
    local isUnemployed = (job.name == 'unemployed')
    local accountName  = 'society_' .. job.name

    -- Achat avec l'argent de la société : réservé au patron
    if not isUnemployed and not isBossJob(job) then
        TriggerClientEvent('cr-laptop:notify', _source, L('boss_only'))
        return
    end
    if purchaseOnCooldown(_source) then return end

    -- Calcul du total global (prix déjà multiplié par quantité côté JS)
    -- Prix recalculés depuis le catalogue serveur (prix client ignoré)
    local grandTotal = 0
    local clean = {}
    for _, it in ipairs(items) do
        local def = type(it) == 'table' and YouToolCatalog[it.model]
        local qty = math.floor(tonumber(type(it) == 'table' and it.quantity) or 0)
        if not def or qty < 1 or qty > 100 or #clean >= 50 then
            TriggerClientEvent('cr-laptop:notify', _source, L('cart_invalid'))
            return
        end
        local p = def.price * qty
        clean[#clean + 1] = { model = it.model, label = def.label, quantity = qty, price = p }
        grandTotal = grandTotal + p
    end
    items = clean

    if grandTotal <= 0 then return end

    local tvaRate = GlobalState.tva or 20
    local taxAmount = math.floor(grandTotal * (tvaRate / 100))
    local finalPrice = grandTotal + taxAmount

    -- Fonction appelée après vérification et débit réussis
    -- 1 panier = 1 ligne DB = 1 carton (tous les items sérialisés dans cart_items)
    local function processCartOrder()
        local deliverySeconds = math.floor((Config.YouToolDeliveryTime or 120000) / 1000)

        -- Quantité totale (somme de toutes les lignes du panier)
        local totalQty = 0
        for _, it in ipairs(items) do
            totalQty = totalQty + math.max(1, math.floor(tonumber(it.quantity) or 1))
        end

        -- Label résumé affiché dans l'app job et les notifications
        local cartLabel = #items > 1 and L('cart_label_many', #items) or L('cart_label_one', #items)

        -- Sérialiser les articles en JSON pour le carton multi-items
        local cartJson = json.encode(items)

        -- UNE SEULE ligne en DB → UN SEUL carton à la livraison
        exports.oxmysql:execute(
            'INSERT INTO youtool_orders (society, item_model, item_label, quantity, price, status, delivery_time, user_identifier, customer_name, cart_items, delivery_coords) VALUES (?, ?, ?, ?, ?, ?, DATE_ADD(NOW(), INTERVAL ? SECOND), ?, ?, ?, ?)',
            {
                job.name,
                'cart',
                cartLabel,
                totalQty,
                finalPrice,
                'pending',
                deliverySeconds,
                player.getIdentifier(),
                player.getName(),
                cartJson,
                deliveryCoords
            },
            function(insertId)
                print(('[YouTool][Cart] panier enregistré id=%s society=%s %d article(s) total=%d$'):format(
                    tostring(insertId), tostring(job.name), #items, finalPrice
                ))

                -- Transaction société unique
                if not isUnemployed then
                    exports.oxmysql:execute(
                        'INSERT INTO society_transactions (society, player_name, action, amount, date) VALUES (?, ?, ?, ?, NOW())',
                        {
                            accountName,
                            player.getName(),
                            L('tx_cart', #items, taxAmount),
                            -finalPrice
                        }
                    )
                end

                -- Credit TVA to society_gouv
                if taxAmount > 0 then
                    local accountUsName = Config.GouvUSAccount or 'society_gouv'
                    Fw.GetSocietyAccount(accountUsName, function(gouvAccount)
                        if gouvAccount then
                            gouvAccount.addMoney(taxAmount)
                        else
                            Fw.SqlSocietyAdd(accountUsName, taxAmount)
                        end
                    end)
                end

                -- Notification client résumé
                if Config.YouToolValidationRequired then
                    TriggerClientEvent('cr-laptop:notifyLogo', _source, {
                        image   = "nui://pop_management/html/a68217-7.png",
                        title   = "GoPostal B2B",
                        message = L('cart_pending', #items),
                        duration = 7000
                    })
                else
                    local deliveryMin  = math.floor(deliverySeconds / 60)
                    local deliveryText = deliveryMin > 0 and L('time_min', deliveryMin) or L('time_sec', deliverySeconds)
                    TriggerClientEvent('cr-laptop:notifyLogo', _source, {
                        image   = "nui://pop_management/html/a68217-7.png",
                        title   = "GoPostal B2B",
                        message = L('cart_ordered', #items, deliveryText),
                        duration = 7000
                    })
                end

                -- Notif employés YouTool
                notifyYouToolStaff({
                    image   = "nui://pop_management/html/ex2s5794f1uah14nfiwu38w42ht1.png",
                    title = L('deliveries_gopostal'),
                    message = L('new_cart_order', #items, player.getName()),
                    duration = 8000
                })

                TriggerClientEvent('pop_management:client:refreshMyOrders', _source)
                TriggerClientEvent('pop_management:shelfRefresh', -1)

                local plist = Bridge.GetPlayers()
                for i = 1, #plist, 1 do
                    local target = Fw.Player(plist[i])
                    if target and target.getJob().name == job.name then
                        TriggerClientEvent('cr-laptop:forceUpdate', target.source)
                        TriggerClientEvent('pop_management:client:updateYouToolOrders', target.source)
                    end
                end
            end
        )
    end

    -- Vérification et débit du compte
    if isUnemployed then
        if Bridge.GetMoney(_source, 'bank') >= finalPrice and Bridge.RemoveMoney(_source, 'bank', finalPrice) then
            processCartOrder()
        else
            TriggerClientEvent('cr-laptop:notify', _source, L('bank_insufficient_cart', finalPrice))
        end
    else
        Fw.GetSocietyAccount(accountName, function(account)
            local currentMoney = 0
            if account then currentMoney = tonumber(account.money) or 0 end

            if account and currentMoney >= finalPrice then
                account.removeMoney(finalPrice)
                processCartOrder()
            else
                Fw.SqlSocietyMoney(accountName, function(sqlMoney)
                    if sqlMoney and tonumber(sqlMoney) >= finalPrice then
                        Fw.SqlSocietyRemove(accountName, finalPrice)
                        processCartOrder()
                    else
                        TriggerClientEvent('cr-laptop:notify', _source, L('company_insufficient_cart', finalPrice))
                    end
                end)
            end
        end)
    end
end)



-- =============================
-- DYNASTY 8 — MLO SYSTEM
-- =============================

-- Cache BDD des coffres (chargé au démarrage)
local d8ChestsCache = {}

-- Charger tous les coffres depuis la BDD au démarrage
AddEventHandler('onResourceStart', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    exports.oxmysql:execute('SELECT * FROM `d8_chests`', {}, function(rows)
        if rows then
            for _, row in ipairs(rows) do
                d8ChestsCache[tonumber(row.property_id) or row.property_id] = {
                    id          = row.id,
                    property_id = row.property_id,
                    name        = row.name,
                    x           = row.x,
                    y           = row.y,
                    z           = row.z,
                    heading     = row.heading,
                }
            end
        end
        TriggerClientEvent('pop_management:client:d8LoadChests', -1, d8ChestsCache)
        print('^2[D8] Coffres charges : ' .. #(rows or {}) .. '^0')
    end)
end)

-- (playerSpawned est un événement client : côté serveur on utilise le chargement du personnage)
Bridge.OnPlayerLoaded(function(playerId)
    TriggerClientEvent('pop_management:client:d8LoadChests', playerId, d8ChestsCache)
end)

registerCallback('pop_management:d8GetPropertyData', function(source, cb, propertyId)
    local player = Fw.Player(source)
    if not player then cb(nil) return end
    local chest = d8ChestsCache[tonumber(propertyId) or propertyId]
    cb({ chest = chest })
end)

RegisterServerEvent('pop_management:d8GenerateKey')
AddEventHandler('pop_management:d8GenerateKey', function(data)
    local _source = source
    local player = Fw.Player(_source)
    if not player then return end
    if player.getJob().name ~= 'dynasty8' or type(data) ~= 'table' then return end
    local propertyId   = tonumber(data.propertyId)
    local propertyName = tostring(data.propertyName or L('d8_property'))
    if not propertyId then return end
    local meta = { property_id = propertyId, property_name = propertyName, description = L('d8_key_desc', propertyName) }
    if Bridge.AddItem(_source, 'key_d8', 1, meta) then
        TriggerClientEvent('cr-laptop:notify', _source, L('d8_key_generated'))
    else
        print('[D8][ERROR] AddItem key_d8 failed for ' .. tostring(_source))
    end
end)

RegisterServerEvent('pop_management:d8PlaceChest')
AddEventHandler('pop_management:d8PlaceChest', function(data)
    local _source = source
    local player = Fw.Player(_source)
    if not player then return end
    if player.getJob().name ~= 'dynasty8' or type(data) ~= 'table' then return end
    local propertyId = tonumber(data.propertyId)
    local name       = tostring(data.name or L('chest')):sub(1, 64)
    local x, y, z   = tonumber(data.x), tonumber(data.y), tonumber(data.z)
    local heading    = tonumber(data.heading) or 0.0
    if not propertyId or not x or not y or not z then return end
    if d8ChestsCache[propertyId] then
        TriggerClientEvent('cr-laptop:notify', _source, L('d8_chest_exists'))
        return
    end
    exports.oxmysql:insert(
        'INSERT INTO `d8_chests` (property_id, name, x, y, z, heading) VALUES (?, ?, ?, ?, ?, ?)',
        { propertyId, name, x, y, z, heading },
        function(insertId)
            if not insertId then return end
            local chestData = { id = insertId, property_id = propertyId, name = name, x = x, y = y, z = z, heading = heading }
            d8ChestsCache[propertyId] = chestData
            TriggerClientEvent('pop_management:client:d8SpawnChest', -1, chestData)
            TriggerClientEvent('cr-laptop:notify', _source, L('d8_chest_placed'))
        end
    )
end)

RegisterServerEvent('pop_management:d8RemoveChest')
AddEventHandler('pop_management:d8RemoveChest', function(data)
    local _source = source
    local player = Fw.Player(_source)
    if not player then return end
    if player.getJob().name ~= 'dynasty8' or type(data) ~= 'table' then return end
    local propertyId = tonumber(data.propertyId)
    if not propertyId then return end
    exports.oxmysql:execute(
        'DELETE FROM `d8_chests` WHERE property_id = ?',
        { propertyId },
        function(res)
            local affected = type(res) == 'table' and res.affectedRows or res
            if affected and affected > 0 then
                d8ChestsCache[propertyId] = nil
                TriggerClientEvent('pop_management:client:d8DespawnChest', -1, propertyId)
                TriggerClientEvent('cr-laptop:notify', _source, L('d8_chest_removed'))
            end
        end
    )
end)

RegisterServerEvent('pop_management:d8OpenChest')
AddEventHandler('pop_management:d8OpenChest', function(propertyId)
    local _source = source
    local player = Fw.Player(_source)
    if not player then return end
    propertyId = tonumber(propertyId)
    if not propertyId then return end
    local isAgent = player.getJob().name == 'dynasty8'
    local function openIt()
        -- Envoyer au client l'ordre d'ouvrir le coffre (le client trigge pop_inventory:server:openStaticChest)
        TriggerClientEvent('pop_management:client:d8OpenChestUI', _source, 'd8_prop_' .. propertyId, L('d8_chest_label', propertyId))
    end
    if isAgent then openIt() return end
    local hasKey = false
    -- La clé doit correspondre à CETTE propriété (meta.property_id posé par d8GenerateKey)
    for _, item in ipairs(Bridge.GetItems(_source, 'key_d8')) do
        local meta = item.metadata or {}
        if tonumber(meta.property_id) == propertyId then hasKey = true break end
    end
    if hasKey then openIt()
    else TriggerClientEvent('cr-laptop:notify', _source, L('d8_no_key')) end
end)

-- Contrat de travail imprimé (panneau de l'entreprise) : document remis par pop_notepad.
local lastContract = {}
RegisterNetEvent('pop_management:server:printContract', function(title, text)
    local src = source
    if GetResourceState('pop_notepad') ~= 'started' then return end
    if type(title) ~= 'string' or type(text) ~= 'string' or #title > 120 or #text > 6000 then return end
    local player = Fw.Player(src)
    if not player then return end
    local job = player.getJob()
    if not job or job.grade_name ~= 'boss' then return end
    local now = os.time()
    if lastContract[src] and now - lastContract[src] < 5 then return end
    lastContract[src] = now
    exports.pop_notepad:GiveDocument(src, { title = title, text = text, mono = true })
end)

AddEventHandler('playerDropped', function() lastContract[source] = nil end)
