-- Fonctions communes du serveur pop_bank (chargé juste après le bridge, voir fxmanifest).
-- Table globale Bank : notifications, joueurs en ligne, numéros de compte, patron, jobs,
-- verrous, historique, logs, validation des entrées.

Bank = {}

-- 'internal' : soldes perso dans pop_bank_accounts (standalone) ; 'framework' : compte bank du framework.
Bank.Mode = Bridge.Framework == 'standalone' and 'internal' or 'framework'
Bank.Ready = false        -- true quand tables et migrations sont prêtes (server/database.lua)
Bank.Sessions = {}        -- [src] = { kind, id, coords, at }
Bank.Online = {}          -- [identifier] = src
Bank.ChecksystemRunning = GetResourceState('checksystem') == 'started'

local srcIdentifier = {}  -- [src] = identifier (nettoyage quand GetIdentifier ne répond plus)
local locks = {}          -- [src] = true pendant une opération d'argent

local function started(name)
    return GetResourceState(name) == 'started'
end
Bank.Started = started

function Bank.Debug(msg, ...)
    if Config.Debug then print(('[pop_bank] ' .. msg):format(...)) end
end

function Bank.Error(msg, ...)
    print(('^1[pop_bank] ' .. msg .. '^7'):format(...))
end

------------------------------------------------------------------------
-- SQL protégé : renvoie le résultat, ou nil (+ true) si la requête a échoué.
------------------------------------------------------------------------

local function sql(kind, query, params)
    local ok, res = pcall(MySQL[kind].await, query, params or {})
    if not ok then
        Bank.Error('SQL error (%s)', tostring(res):sub(1, 200))
        return nil, true
    end
    return res
end

Bank.Sql = {
    query  = function(q, p) return sql('query', q, p) end,
    single = function(q, p) return sql('single', q, p) end,
    scalar = function(q, p) return sql('scalar', q, p) end,
    update = function(q, p) return sql('update', q, p) end,
    insert = function(q, p) return sql('insert', q, p) end,
}

------------------------------------------------------------------------
-- Notifications et format des montants
------------------------------------------------------------------------

function Bank.Notify(src, msg, notifyType)
    Bridge.Notify(src, msg, notifyType or 'info', Config.NotifyDuration)
end

--- Montant affiché : devise + séparateur de milliers (espace fine en fr, virgule sinon).
function Bank.Money(n)
    n = math.floor(tonumber(n) or 0)
    local sep = L('date_locale') == 'fr-FR' and '\u{202F}' or ','
    local s = tostring(math.abs(n))
    local out = s:reverse():gsub('(%d%d%d)', '%1' .. sep:reverse()):reverse()
    if out:sub(1, #sep) == sep then out = out:sub(#sep + 1) end
    return (n < 0 and '-' or '') .. Config.Currency .. out
end

------------------------------------------------------------------------
-- Validation des entrées (§10.1)
------------------------------------------------------------------------

--- Entier >= 1 et <= max (Config.MaxAmount par défaut), sinon nil.
function Bank.ValidAmount(x, max)
    local n = tonumber(x)
    if not n or n ~= n or n == math.huge or n == -math.huge then return nil end
    n = math.floor(n)
    if n < 1 or n > (max or Config.MaxAmount) then return nil end
    return n
end

--- Texte nettoyé (contrôles et espaces de bord retirés), coupé à maxLen. nil si pas une chaîne.
function Bank.CleanText(s, maxLen)
    if type(s) ~= 'string' then return nil end
    s = s:gsub('[%z\1-\31\127]', ''):match('^%s*(.-)%s*$')
    local len = utf8.len(s)
    if not len then
        s = s:gsub('[\128-\255]', '') -- UTF-8 invalide : on ne garde que l'ASCII
        len = #s
    end
    if len > maxLen then s = s:sub(1, utf8.offset(s, maxLen + 1) - 1) end
    return (s:match('^(.-)%s*$'))
end

function Bank.ValidJob(job)
    return type(job) == 'string' and #job >= 1 and #job <= 50 and job:match('^[%w_%-]+$') ~= nil
end

------------------------------------------------------------------------
-- Joueurs en ligne (Bank.Online), verrous et sessions nettoyés au départ
------------------------------------------------------------------------

local function forget(src)
    local id = srcIdentifier[src]
    if id and Bank.Online[id] == src then Bank.Online[id] = nil end
    srcIdentifier[src] = nil
    Bank.Sessions[src] = nil
    locks[src] = nil
end

Bridge.OnPlayerLoaded(function(src)
    local id = Bridge.GetIdentifier(src)
    if not id then return end
    Bank.Online[id] = src
    srcIdentifier[src] = id
end)
Bridge.OnPlayerUnloaded(forget)
Bridge.OnPlayerDropped(forget)

--- Source du joueur en ligne pour cet identifier, ou nil. Recherche complète si la table n'est pas à jour.
function Bank.FindOnline(identifier)
    if type(identifier) ~= 'string' then return nil end
    local src = Bank.Online[identifier]
    if src and Bridge.GetIdentifier(src) == identifier then return src end
    Bank.Online[identifier] = nil
    for _, s in ipairs(Bridge.GetPlayers()) do
        if Bridge.GetIdentifier(s) == identifier then
            Bank.Online[identifier] = s
            srcIdentifier[s] = identifier
            return s
        end
    end
    return nil
end

function Bank.Lock(src)
    if locks[src] then return false end
    locks[src] = true
    return true
end

function Bank.Unlock(src)
    locks[src] = nil
end

------------------------------------------------------------------------
-- Numéros de compte (pop_bank_accounts)
------------------------------------------------------------------------

local function generateNumber()
    local digits = {}
    for i = 1, Config.AccountNumber.Digits do digits[i] = tostring(math.random(0, 9)) end
    return Config.AccountNumber.Prefix .. '-' .. table.concat(digits)
end

--- Numéro de compte de owner (identifier ou 'company_<job>'), créé s'il n'existe pas. nil si la base refuse.
function Bank.GetAccountNumber(owner)
    if type(owner) ~= 'string' or owner == '' then return nil end
    for _ = 1, 5 do
        local number = Bank.Sql.scalar('SELECT account_number FROM pop_bank_accounts WHERE identifier = ?', { owner })
        if number then return number end
        number = generateNumber()
        -- INSERT IGNORE : collision (numéro ou propriétaire créé en même temps) → on relit et on réessaie.
        local affected = Bank.Sql.update('INSERT IGNORE INTO pop_bank_accounts (identifier, account_number) VALUES (?, ?)', { owner, number })
        if affected == 1 then return number end
    end
    Bank.Error('cannot create an account number')
    return nil
end

--- Propriétaire d'un numéro de compte, ou nil.
function Bank.FindByAccountNumber(number)
    if type(number) ~= 'string' then return nil end
    return Bank.Sql.scalar('SELECT identifier FROM pop_bank_accounts WHERE account_number = ?', { number })
end

------------------------------------------------------------------------
-- Framework direct (pcall) : objets partagés, patron, liste des jobs
------------------------------------------------------------------------

local ESX, QBCore
local function esx()
    if ESX == nil then
        local ok, obj = pcall(function() return exports['es_extended']:getSharedObject() end)
        if ok and obj then ESX = obj else
            TriggerEvent('esx:getSharedObject', function(o) ESX = o end) -- ancien ESX
        end
        ESX = ESX or false
    end
    return ESX or nil
end
local function qbcore()
    if QBCore == nil then
        local ok, obj = pcall(function() return exports['qb-core']:GetCoreObject() end)
        QBCore = ok and obj or false
    end
    return QBCore or nil
end

--- true, { name, label } si le joueur est patron de son métier (lu côté serveur, jamais le client).
function Bank.IsBoss(src)
    local player = Bridge.GetPlayer(src)
    if not player then return false end
    local ok, boss, job = pcall(function()
        if Bridge.Framework == 'esx' then
            local j = player.job or (player.getJob and player.getJob())
            return j ~= nil and j.grade_name == 'boss', j
        elseif Bridge.Framework == 'qbcore' or Bridge.Framework == 'qbox' then
            local j = player.PlayerData and player.PlayerData.job
            return j ~= nil and j.isboss == true, j
        end
        return false, nil
    end)
    if not ok or not boss or type(job) ~= 'table' or not Bank.ValidJob(job.name) then return false end
    return true, { name = job.name, label = tostring(job.label or job.name) }
end

--- { [name] = label } des métiers du framework ({} en standalone).
function Bank.GetJobs()
    local out = {}
    pcall(function()
        local list
        if Bridge.Framework == 'esx' then
            local o = esx()
            list = o and o.GetJobs and o.GetJobs()
        elseif Bridge.Framework == 'qbcore' then
            local o = qbcore()
            list = o and o.Shared and o.Shared.Jobs
        elseif Bridge.Framework == 'qbox' then
            list = exports.qbx_core:GetJobs()
        end
        for name, job in pairs(list or {}) do
            out[name] = type(job) == 'table' and tostring(job.label or name) or tostring(name)
        end
    end)
    return out
end

local function normalizeLabel(s)
    return tostring(s or ''):lower():match('^%s*(.-)%s*$')
end

--- Métier dont le label correspond exactement (casse et espaces ignorés) au bénéficiaire d'un chèque.
function Bank.FindJobByLabel(label)
    local target = normalizeLabel(label)
    if target == '' then return nil end
    for name, jobLabel in pairs(Bank.GetJobs()) do
        if normalizeLabel(jobLabel) == target then return name, jobLabel end
    end
    return nil
end

------------------------------------------------------------------------
-- Historique, logs, disponibilités
------------------------------------------------------------------------

local TYPES = {
    deposit = true, withdraw = true, transfer_in = true, transfer_out = true,
    cheque_in = true, cheque_out = true, purchase = true, other = true,
}
Bank.TxTypes = TYPES

local function cut(s, n)
    if s == nil then return nil end
    s = tostring(s)
    if s == '' then return nil end
    return Bank.CleanText(s, n)
end

--- Écrit une ligne d'historique puis émet pop_bank:server:transaction (événement serveur local).
function Bank.AddHistory(owner, txType, amount, other, note, balance, src)
    if type(owner) ~= 'string' or owner == '' then return false end
    amount = math.floor(tonumber(amount) or 0)
    if amount <= 0 then return false end
    if not TYPES[txType] then txType = 'other' end
    other, note = cut(other, 64), cut(note, 64)
    local id = Bank.Sql.insert(
        'INSERT INTO pop_bank_transactions (identifier, type, amount, balance, other, note, created_at) VALUES (?, ?, ?, ?, ?, ?, ?)',
        { owner, txType, amount, math.floor(tonumber(balance) or 0), other, note, os.time() })
    if not id then return false end
    TriggerEvent('pop_bank:server:transaction', { owner = owner, type = txType, amount = amount, other = other, note = note, src = src })
    return true
end

--- Page d'historique : items (format §4.4), more.
function Bank.GetHistory(owner, page, perPage)
    perPage = perPage or 10
    local rows = Bank.Sql.query(
        'SELECT type, amount, other, note, created_at FROM pop_bank_transactions WHERE identifier = ? ORDER BY id DESC LIMIT ? OFFSET ?',
        { owner, perPage + 1, (page - 1) * perPage }) or {}
    local items = {}
    for i = 1, math.min(#rows, perPage) do
        local r = rows[i]
        local other = r.other
        if other == 'migration_v1' then other = L('migration_v1') end
        items[i] = { type = r.type, amount = tonumber(r.amount) or 0, other = other, note = r.note, time = tonumber(r.created_at) or 0 }
    end
    return items, #rows > perPage
end

--- Log pop_logs facultatif. fields = { [cléDeLocale] = valeur } ; src = joueur concerné.
function Bank.Log(titleKey, fields, src)
    if not started('pop_logs') then return end
    local list = {}
    for _, key in ipairs({ 'log_amount', 'log_target', 'log_note', 'log_place' }) do
        local v = fields and fields[key]
        if v ~= nil and v ~= '' then list[#list + 1] = { name = L(key), value = tostring(v), inline = true } end
    end
    pcall(function() exports.pop_logs:SendPlayer('bank', L(titleKey), src, list) end)
end

--- Coffres pop_inventory : seulement avec ESX (pop_inventory ne vérifie le propriétaire des coffres bank_* qu'avec ESX).
function Bank.SafeAvailable()
    return started('pop_inventory') and Bridge.Framework == 'esx'
end

--- Inventaire capable de porter des métadonnées (chèques, chéquiers).
function Bank.ItemsWithMeta()
    return started('pop_inventory') or Bridge.SupportsMetadata()
end

--- Chèques actifs (commande de chéquier, écriture) : config + inventaire avec métadonnées.
function Bank.ChequesEnabled()
    return Config.Cheques.Enabled == true and Bank.ItemsWithMeta()
end

--- Écriture de chèques : désactivée tant que l'ancien checksystem tourne (pas de double fenêtre).
function Bank.ChequeWriteEnabled()
    return Bank.ChequesEnabled() and not Bank.ChecksystemRunning
end

--- Espèces gérables : framework, ou objet cash de pop_inventory.
function Bank.CashAvailable()
    return Bridge.Framework ~= 'standalone' or Bridge.Inventory == 'pop_inventory'
end

------------------------------------------------------------------------
-- Enregistrement des callbacks (ordre §4 : joueur, arguments, session, verrou, métier)
-- opts = { args = fn(...) -> table | nil, err ; session = 'any' | 'bank' ; lock = bool ; ready = bool }
-- fn(ctx, a) avec ctx = { src, identifier, session } ; renvoie les valeurs du callback.
------------------------------------------------------------------------

--- Session valide (moins de 600 s, distance revérifiée, joueur vivant), sinon nil, err.
function Bank.CheckSession(src, need)
    local s = Bank.Sessions[src]
    if not s or os.time() - s.at > 600 then
        Bank.Sessions[src] = nil
        return nil, 'session_expired'
    end
    if Bridge.IsDead(src) then
        Bank.Sessions[src] = nil
        return nil, 'error'
    end
    local near
    if s.kind == 'bank' then
        near = Bridge.IsNear(src, s.coords, Config.UseDistance + 1.0)
    else
        near = Bridge.IsNear(src, s.coords, Config.Atm.Distance + 1.0)
    end
    if not near then
        Bank.Sessions[src] = nil
        return nil, 'session_expired'
    end
    if need == 'bank' and s.kind ~= 'bank' then return nil, 'not_at_bank' end
    return s
end

function Bank.Register(name, opts, fn)
    Callback.Register(name, function(src, ...)
        if opts.ready ~= false and not Bank.Ready then return false, 'busy' end
        local identifier = Bridge.GetIdentifier(src)
        if not Bridge.GetPlayer(src) or not identifier then return false, 'error' end

        local a = {}
        if opts.args then
            local res, err = opts.args(...)
            if not res then return false, err or 'error' end
            a = res
        end

        local session
        if opts.session then
            local err
            session, err = Bank.CheckSession(src, opts.session)
            if not session then return false, err end
        end

        if opts.lock and not Bank.Lock(src) then return false, 'busy' end
        local res = table.pack(pcall(fn, { src = src, identifier = identifier, session = session }, a))
        if opts.lock then Bank.Unlock(src) end
        if not res[1] then
            Bank.Error('%s failed: %s', name, tostring(res[2]))
            return false, 'error'
        end
        return table.unpack(res, 2, res.n)
    end)
end
