-- Exports publics (serveur seulement : un client ne peut pas les appeler).
-- Les montants passent par la même validation que les callbacks.

local function ownerOf(srcOrOwner)
    if type(srcOrOwner) == 'number' then return Bridge.GetIdentifier(srcOrOwner) end
    if type(srcOrOwner) == 'string' then
        if srcOrOwner:match('^%d+$') then
            local id = Bridge.GetIdentifier(tonumber(srcOrOwner))
            if id then return id end
        end
        if srcOrOwner ~= '' and #srcOrOwner <= 64 then return srcOrOwner end
    end
    return nil
end

--- Numéro de compte du joueur (créé s'il n'existe pas).
exports('GetAccountNumber', function(src)
    if not Bank.Ready then return nil end
    local id = Bridge.GetIdentifier(tonumber(src))
    return id and Bank.GetAccountNumber(id) or nil
end)

--- Solde du compte d'entreprise, nil si indisponible.
exports('GetCompanyMoney', function(job)
    if not Bank.Ready or not Bank.ValidJob(job) then return nil end
    return Bank.Company.Get(job)
end)

exports('AddCompanyMoney', function(job, amount, reason)
    if not Bank.Ready or not Bank.ValidJob(job) then return false end
    local n = Bank.ValidAmount(amount)
    if not n or not Bank.Company.Add(job, n, reason) then return false end
    Bank.AddHistory('company_' .. job, 'deposit', n, type(reason) == 'string' and reason or nil, nil, Bank.Company.Get(job) or 0)
    return true
end)

exports('RemoveCompanyMoney', function(job, amount, reason)
    if not Bank.Ready or not Bank.ValidJob(job) then return false end
    local n = Bank.ValidAmount(amount)
    if not n or not Bank.Company.Remove(job, n, reason) then return false end
    Bank.AddHistory('company_' .. job, 'withdraw', n, type(reason) == 'string' and reason or nil, nil, Bank.Company.Get(job) or 0)
    return true
end)

--- Ligne d'historique pour un autre script (salaire, facture). Ne bouge aucun argent.
exports('AddTransaction', function(srcOrOwner, txType, amount, other, note)
    if not Bank.Ready then return false end
    local owner = ownerOf(srcOrOwner)
    local n = Bank.ValidAmount(amount)
    if not owner or not n then return false end
    if not Bank.TxTypes[txType] then txType = 'other' end
    local src = type(srcOrOwner) == 'number' and srcOrOwner or nil
    return Bank.AddHistory(owner, txType, n, other, note, 0, src)
end)
