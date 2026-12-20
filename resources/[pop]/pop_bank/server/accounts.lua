-- Compte perso : solde, crédit, débit, en ligne et hors ligne.
-- Mode 'framework' : compte bank du framework (Bridge.*Money, SQL direct hors ligne).
-- Mode 'internal' (standalone) : colonne pop_bank_accounts.balance.

Bank.Accounts = {}

local SQL_INT_ADD = 'UPDATE pop_bank_accounts SET balance = balance + ? WHERE identifier = ?'
local SQL_INT_REMOVE = 'UPDATE pop_bank_accounts SET balance = balance - ? WHERE identifier = ? AND balance >= ?'

-- SQL hors ligne du framework (requêtes v1 gardées pour ESX).
local OFFLINE = {
    esx = {
        add = "UPDATE users SET accounts = JSON_SET(accounts, '$.bank', JSON_EXTRACT(accounts, '$.bank') + ?) WHERE identifier = ?",
        remove = "UPDATE users SET accounts = JSON_SET(accounts, '$.bank', JSON_EXTRACT(accounts, '$.bank') - ?) WHERE identifier = ? AND JSON_EXTRACT(accounts, '$.bank') >= ?",
    },
    qbcore = {
        add = "UPDATE players SET money = JSON_SET(money, '$.bank', JSON_EXTRACT(money, '$.bank') + ?) WHERE citizenid = ?",
        remove = "UPDATE players SET money = JSON_SET(money, '$.bank', JSON_EXTRACT(money, '$.bank') - ?) WHERE citizenid = ? AND JSON_EXTRACT(money, '$.bank') >= ?",
    },
}
OFFLINE.qbox = OFFLINE.qbcore

local function amountOk(n)
    return math.type(n) == 'integer' and n > 0
end

------------------------------------------------------------------------
-- Compte interne (aussi utilisé par les comptes d'entreprise 'company_<job>')
------------------------------------------------------------------------

Bank.Internal = {}

function Bank.Internal.Get(owner)
    if not Bank.GetAccountNumber(owner) then return nil end -- crée la ligne au besoin
    return tonumber(Bank.Sql.scalar('SELECT balance FROM pop_bank_accounts WHERE identifier = ?', { owner }))
end

function Bank.Internal.Add(owner, amount)
    if not amountOk(amount) or not Bank.GetAccountNumber(owner) then return false end
    return Bank.Sql.update(SQL_INT_ADD, { amount, owner }) == 1
end

function Bank.Internal.Remove(owner, amount)
    if not amountOk(amount) or not Bank.GetAccountNumber(owner) then return false end
    return Bank.Sql.update(SQL_INT_REMOVE, { amount, owner, amount }) == 1
end

------------------------------------------------------------------------
-- Joueur en ligne
------------------------------------------------------------------------

function Bank.Accounts.Get(src)
    if Bank.Mode == 'internal' then
        local id = Bridge.GetIdentifier(src)
        return id and Bank.Internal.Get(id) or 0
    end
    return Bridge.GetMoney(src, 'bank')
end

function Bank.Accounts.Add(src, amount, reason)
    if not amountOk(amount) then return false end
    if Bank.Mode == 'internal' then
        local id = Bridge.GetIdentifier(src)
        return id ~= nil and Bank.Internal.Add(id, amount)
    end
    return Bridge.AddMoney(src, 'bank', amount, reason)
end

--- Débit seulement si le solde suffit.
function Bank.Accounts.Remove(src, amount, reason)
    if not amountOk(amount) then return false end
    if Bank.Mode == 'internal' then
        local id = Bridge.GetIdentifier(src)
        return id ~= nil and Bank.Internal.Remove(id, amount)
    end
    return Bridge.RemoveMoney(src, 'bank', amount, reason)
end

------------------------------------------------------------------------
-- Joueur hors ligne (§10.5). Si le joueur vient de se connecter, on passe par le framework
-- pour ne pas écraser sa sauvegarde.
------------------------------------------------------------------------

function Bank.Accounts.AddOffline(identifier, amount)
    if type(identifier) ~= 'string' or not amountOk(amount) then return false end
    if Bank.Mode == 'internal' then return Bank.Internal.Add(identifier, amount) end
    local online = Bank.FindOnline(identifier)
    if online then return Bank.Accounts.Add(online, amount, 'pop_bank') end
    local q = OFFLINE[Bridge.Framework]
    if not q then return false end
    return Bank.Sql.update(q.add, { amount, identifier }) == 1
end

function Bank.Accounts.RemoveOffline(identifier, amount)
    if type(identifier) ~= 'string' or not amountOk(amount) then return false end
    if Bank.Mode == 'internal' then return Bank.Internal.Remove(identifier, amount) end
    local online = Bank.FindOnline(identifier)
    if online then return Bank.Accounts.Remove(online, amount, 'pop_bank') end
    local q = OFFLINE[Bridge.Framework]
    if not q then return false end
    return Bank.Sql.update(q.remove, { amount, identifier, amount }) == 1
end

------------------------------------------------------------------------
-- Par identifier, en ligne ou non (virements, chèques)
------------------------------------------------------------------------

function Bank.Accounts.AddOwner(identifier, amount, reason)
    local online = Bank.Mode ~= 'internal' and Bank.FindOnline(identifier)
    if online then return Bank.Accounts.Add(online, amount, reason) end
    return Bank.Accounts.AddOffline(identifier, amount)
end

function Bank.Accounts.RemoveOwner(identifier, amount, reason)
    local online = Bank.Mode ~= 'internal' and Bank.FindOnline(identifier)
    if online then return Bank.Accounts.Remove(online, amount, reason) end
    return Bank.Accounts.RemoveOffline(identifier, amount)
end
