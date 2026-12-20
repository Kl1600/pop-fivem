-- Compte d'entreprise : système société du framework (même source que pop_tablet et pop_ems),
-- sinon compte interne 'company_<job>' de pop_bank_accounts. Adaptateur choisi une fois au démarrage.

Bank.Company = {}

local function started(name) return GetResourceState(name) == 'started' end

-- Chaque adaptateur : get(job) -> number | nil ; add(job, n, reason) -> bool ; remove(job, n, reason) -> bool.
local ADAPTERS = {}

-- ESX : esx_addonaccount répond de façon synchrone.
ADAPTERS.esx_addonaccount = {
    get = function(job)
        local money
        TriggerEvent('esx_addonaccount:getSharedAccount', Config.Company.Prefix .. job, function(account)
            if account then money = tonumber(account.money) end
        end)
        return money
    end,
    add = function(job, n)
        local ok = false
        TriggerEvent('esx_addonaccount:getSharedAccount', Config.Company.Prefix .. job, function(account)
            if account then
                account.addMoney(n)
                ok = true
            end
        end)
        return ok
    end,
    remove = function(job, n)
        local ok = false
        TriggerEvent('esx_addonaccount:getSharedAccount', Config.Company.Prefix .. job, function(account)
            -- Vérification et débit dans le même tick.
            if account and (tonumber(account.money) or 0) >= n then
                account.removeMoney(n)
                ok = true
            end
        end)
        return ok
    end,
}

ADAPTERS['qb-banking'] = {
    get = function(job) return tonumber(exports['qb-banking']:GetAccountBalance(job)) end,
    add = function(job, n, reason) return exports['qb-banking']:AddMoney(job, n, reason or 'pop_bank') ~= false end,
    remove = function(job, n, reason)
        local balance = tonumber(exports['qb-banking']:GetAccountBalance(job))
        if not balance or balance < n then return false end
        return exports['qb-banking']:RemoveMoney(job, n, reason or 'pop_bank') ~= false
    end,
}

ADAPTERS['qb-management'] = {
    get = function(job)
        local acc = exports['qb-management']:GetAccount(job)
        return tonumber(type(acc) == 'table' and (acc.balance or acc.amount) or acc)
    end,
    -- NOTE: qb-management:AddMoney ne renvoie rien selon les versions : aucune erreur = crédité.
    add = function(job, n) return exports['qb-management']:AddMoney(job, n) ~= false end,
    remove = function(job, n)
        local acc = exports['qb-management']:GetAccount(job)
        local balance = tonumber(type(acc) == 'table' and (acc.balance or acc.amount) or acc)
        if not balance or balance < n then return false end
        return exports['qb-management']:RemoveMoney(job, n) ~= false
    end,
}

ADAPTERS['Renewed-Banking'] = {
    get = function(job)
        local n = exports['Renewed-Banking']:getAccountMoney(job)
        return tonumber(n)
    end,
    add = function(job, n) return exports['Renewed-Banking']:addAccountMoney(job, n) == true end,
    remove = function(job, n)
        local balance = tonumber(exports['Renewed-Banking']:getAccountMoney(job))
        if not balance or balance < n then return false end
        return exports['Renewed-Banking']:removeAccountMoney(job, n) == true
    end,
}

ADAPTERS.internal = {
    get = function(job) return Bank.Internal.Get('company_' .. job) end,
    add = function(job, n) return Bank.Internal.Add('company_' .. job, n) end,
    remove = function(job, n) return Bank.Internal.Remove('company_' .. job, n) end,
}

local function detect()
    local fw = Bridge.Framework
    if fw == 'esx' and started('esx_addonaccount') then return 'esx_addonaccount' end
    if fw == 'qbcore' then
        if started('qb-banking') then return 'qb-banking' end
        if started('qb-management') then return 'qb-management' end
    end
    if fw == 'qbox' then
        if started('Renewed-Banking') then return 'Renewed-Banking' end
        if started('qb-banking') then return 'qb-banking' end
    end
    return 'internal'
end

Bank.Company.Source = detect()
local adapter = ADAPTERS[Bank.Company.Source]
Bank.Debug('company account source: %s', Bank.Company.Source)

local function amountOk(n) return math.type(n) == 'integer' and n > 0 end

local function rawAdd(job, n, reason)
    local ok, res = pcall(adapter.add, job, n, reason)
    if not ok then Bank.Error('company add (%s): %s', Bank.Company.Source, tostring(res)) end
    return ok and res == true
end

-- Migration M3 au premier accès (billets de l'ancien coffre bank_company_<job>).
local function touch(job)
    Bank.MigrateCompanyCash(job, function(j, n) return rawAdd(j, n, 'migration') end)
end

--- Solde de l'entreprise, ou nil si indisponible.
function Bank.Company.Get(job)
    if not Bank.ValidJob(job) then return nil end
    touch(job)
    local ok, res = pcall(adapter.get, job)
    if not ok then Bank.Error('company get (%s): %s', Bank.Company.Source, tostring(res)) end
    return ok and tonumber(res) or nil
end

function Bank.Company.Add(job, amount, reason)
    if not Bank.ValidJob(job) or not amountOk(amount) then return false end
    touch(job)
    return rawAdd(job, amount, reason)
end

--- Débit seulement si le solde suffit.
function Bank.Company.Remove(job, amount, reason)
    if not Bank.ValidJob(job) or not amountOk(amount) then return false end
    touch(job)
    local ok, res = pcall(adapter.remove, job, amount, reason)
    if not ok then Bank.Error('company remove (%s): %s', Bank.Company.Source, tostring(res)) end
    return ok and res == true
end
