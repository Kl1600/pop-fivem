-- Tables, migrations v1 → v2 (sans perte de données) et purge de l'historique.
-- Tout se fait une fois au démarrage, dans un thread, avant Bank.Ready = true.

local TABLES = {
    [[CREATE TABLE IF NOT EXISTS `pop_bank_accounts` (
        `identifier`     VARCHAR(64) NOT NULL,
        `account_number` VARCHAR(20) NOT NULL,
        `balance`        BIGINT      NOT NULL DEFAULT 0,
        `created_at`     TIMESTAMP   NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (`identifier`),
        UNIQUE KEY `uniq_account_number` (`account_number`)
    )]],
    [[CREATE TABLE IF NOT EXISTS `pop_bank_transactions` (
        `id`         INT UNSIGNED NOT NULL AUTO_INCREMENT,
        `identifier` VARCHAR(64)  NOT NULL,
        `type`       VARCHAR(16)  NOT NULL,
        `amount`     INT UNSIGNED NOT NULL,
        `balance`    BIGINT       NOT NULL DEFAULT 0,
        `other`      VARCHAR(64)  NULL DEFAULT NULL,
        `note`       VARCHAR(64)  NULL DEFAULT NULL,
        `created_at` INT UNSIGNED NOT NULL,
        PRIMARY KEY (`id`),
        KEY `idx_identifier_time` (`identifier`, `created_at`)
    )]],
    [[CREATE TABLE IF NOT EXISTS `banking_checks` (
        `id` INT AUTO_INCREMENT PRIMARY KEY,
        `unique_check_id` VARCHAR(50) NOT NULL UNIQUE,
        `issuer_identifier` VARCHAR(50) NOT NULL,
        `account_number` VARCHAR(20) NOT NULL,
        `receiver_name` VARCHAR(100) NOT NULL,
        `issuer_company` VARCHAR(50) DEFAULT NULL,
        `amount` INT NOT NULL,
        `status` VARCHAR(20) DEFAULT 'active',
        `created_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        `deposited_at` TIMESTAMP NULL DEFAULT NULL
    )]],
    [[CREATE TABLE IF NOT EXISTS `pop_bank_migrations` (
        `name`    VARCHAR(64) NOT NULL,
        `done_at` TIMESTAMP   NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (`name`)
    )]],
}

local done = {} -- [nom de migration] = true

local function isDone(name) return done[name] == true end

local function markDone(name)
    if Bank.Sql.update('INSERT IGNORE INTO pop_bank_migrations (name) VALUES (?)', { name }) == nil then return false end
    done[name] = true
    return true
end

-- Colonnes existantes d'une table de la base courante : { [colonne] = true }.
local function columns(tableName)
    local rows = Bank.Sql.query(
        'SELECT COLUMN_NAME AS c FROM INFORMATION_SCHEMA.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ?',
        { tableName })
    if not rows then return nil end
    local out = {}
    for _, r in ipairs(rows) do out[r.c] = true end
    return out
end

-- M1 : numéros de compte de checksystem (bank_accounts) repris tels quels. bank_accounts n'est pas modifiée.
local function m1()
    local name = 'accounts_from_checksystem'
    if isDone(name) then return end
    local cols = columns('bank_accounts')
    if not cols then return end -- erreur SQL : retenté au prochain démarrage
    -- qb-banking v2 a aussi une table bank_accounts, avec d'autres colonnes : ignorée.
    if not (cols.identifier and cols.account_number) then
        Bank.Debug('migration M1: no checksystem bank_accounts table, nothing to do')
        markDone(name)
        return
    end
    local created = cols.created_at and 'created_at' or 'CURRENT_TIMESTAMP'
    local n = Bank.Sql.update(([[INSERT IGNORE INTO pop_bank_accounts (identifier, account_number, created_at)
        SELECT identifier, account_number, %s FROM bank_accounts]]):format(created))
    if n == nil then return end
    markDone(name)
    if n > 0 or Config.Debug then print(('[pop_bank] migration M1 ok (%d comptes)'):format(n)) end
end

-- M2 : colonne note (table créée par server/pop_install_all.sql sans cette colonne).
local function m2()
    local name = 'transactions_note'
    if isDone(name) then return end
    local cols = columns('pop_bank_transactions')
    if not cols then return end
    if not cols.note then
        if Bank.Sql.update('ALTER TABLE pop_bank_transactions ADD COLUMN note VARCHAR(64) NULL DEFAULT NULL AFTER other') == nil then return end
        markDone(name)
        print('[pop_bank] migration M2 ok')
        return
    end
    markDone(name)
    Bank.Debug('migration M2 ok (column already there)')
end

------------------------------------------------------------------------
-- M3 (paresseuse) : billets du coffre pop_inventory bank_company_<job> versés une fois
-- sur le compte d'entreprise. Appelée par server/company.lua au premier accès.
------------------------------------------------------------------------

local migrating = {}

function Bank.MigrateCompanyCash(job, credit)
    local name = 'company_cash:' .. job
    if isDone(name) or migrating[job] or not Bank.Started('pop_inventory') then return end
    migrating[job] = true
    local ok, err = pcall(function()
        local chestId = 'bank_company_' .. job
        local item = Config.CashItem or 'cash'
        local n = math.floor(tonumber(exports.pop_inventory:GetStaticChestItemCount(chestId, item)) or 0)
        if n <= 0 then
            markDone(name)
            return
        end
        if exports.pop_inventory:RemoveItemFromStaticChest(chestId, item, n) ~= true then return end
        if not credit(job, n) then
            exports.pop_inventory:AddItemToStaticChest(chestId, item, n)
            Bank.Error('migration M3 failed for %s, cash put back in the safe', job)
            return
        end
        markDone(name)
        Bank.AddHistory('company_' .. job, 'deposit', n, 'migration_v1', nil, 0)
        print(('[pop_bank] migration M3 ok (%s : %d)'):format(job, n))
    end)
    if not ok then Bank.Error('migration M3 error for %s: %s', job, tostring(err)) end
    migrating[job] = nil
end

------------------------------------------------------------------------
-- Démarrage
------------------------------------------------------------------------

CreateThread(function()
    for _, q in ipairs(TABLES) do
        if Bank.Sql.query(q) == nil then
            Bank.Error('cannot create the tables, pop_bank stays closed')
            return
        end
    end

    for _, r in ipairs(Bank.Sql.query('SELECT name FROM pop_bank_migrations') or {}) do done[r.name] = true end

    -- Chaque étape est protégée : une étape qui échoue est retentée au prochain démarrage.
    for _, step in ipairs({ m1, m2 }) do
        local ok, err = pcall(step)
        if not ok then Bank.Error('migration error: %s', tostring(err)) end
    end

    local days = tonumber(Config.HistoryDays) or 0
    if days > 0 then
        local n = Bank.Sql.update('DELETE FROM pop_bank_transactions WHERE created_at < ?', { os.time() - days * 86400 })
        if n and n > 0 then Bank.Debug('history purge: %d rows', n) end
    end

    Bank.ChecksystemRunning = Bank.Started('checksystem')
    if Bank.ChecksystemRunning then
        print('^1[pop_bank] checksystem is running: stop it, pop_bank 2 replaces it^7')
    end

    Bank.Ready = true
    Bank.Debug('ready (mode %s, framework %s, inventory %s)', Bank.Mode, Bridge.Framework, Bridge.Inventory)
end)
