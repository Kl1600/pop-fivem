-- Callbacks NUI : chaque appel relaie le callback serveur du même nom (pop_bank:<nom>),
-- puis répond { ok = true, ... } ou { ok = false, error = 'cle' } (et notifie l'erreur).
-- 'close' est enregistré par le bridge : voir Bridge.OnUiClose dans client/main.lua.

local function int(x)
    local n = tonumber(x)
    if not n or n ~= n or n == math.huge or n == -math.huge then return 0 end
    return math.floor(n)
end

local function str(x)
    return type(x) == 'string' and x or ''
end

-- Appelle pop_bank:<name>(...) ; onOk(result) construit la réponse NUI en cas de succès.
local function relay(name, cb, onOk, ...)
    Callback.Trigger('pop_bank:' .. name, function(ok, result, args)
        if ok ~= true then
            local err = type(result) == 'string' and result or 'error'
            Bank.NotifyError(err, args)
            return cb({ ok = false, error = err, message = L(err, table.unpack(type(args) == 'table' and args or {})) })
        end
        cb(onOk(result))
    end, ...)
end

-- Réponse avec un nouvel état : aussi poussé par { action = 'state' }.
local function withState(state)
    if type(state) == 'table' and Bank.ui == 'bank' then
        SendNUIMessage({ action = 'state', state = state })
    end
    return { ok = true, state = state }
end

RegisterNUICallback('deposit', function(data, cb)
    relay('deposit', cb, withState, int(data and data.amount))
end)

RegisterNUICallback('withdraw', function(data, cb)
    relay('withdraw', cb, withState, int(data and data.amount))
end)

RegisterNUICallback('transfer', function(data, cb)
    data = data or {}
    relay('transfer', cb, withState, str(data.target), int(data.amount), str(data.note))
end)

RegisterNUICallback('history', function(data, cb)
    data = data or {}
    local scope = data.scope == 'company' and 'company' or 'personal'
    relay('history', cb, function(res)
        SendNUIMessage({ action = 'history', scope = scope, page = res.page, items = res.items, more = res.more })
        return { ok = true, scope = scope, items = res.items, page = res.page, more = res.more }
    end, scope, int(data.page))
end)

RegisterNUICallback('companyDeposit', function(data, cb)
    relay('companyDeposit', cb, withState, int(data and data.amount))
end)

RegisterNUICallback('companyWithdraw', function(data, cb)
    relay('companyWithdraw', cb, withState, int(data and data.amount))
end)

RegisterNUICallback('getChecks', function(_, cb)
    relay('getChecks', cb, function(res)
        SendNUIMessage({ action = 'checks', checks = res.checks })
        return { ok = true, checks = res.checks }
    end)
end)

RegisterNUICallback('depositCheque', function(data, cb)
    relay('depositCheque', cb, withState, str(data and data.checkId))
end)

RegisterNUICallback('orderCard', function(_, cb)
    relay('orderCard', cb, withState)
end)

RegisterNUICallback('orderCheckbook', function(data, cb)
    relay('orderCheckbook', cb, withState, data ~= nil and data.company == true)
end)

------------------------------------------------------------------------
-- NUI chèque
------------------------------------------------------------------------

RegisterNUICallback('writeCheque', function(data, cb)
    data = data or {}
    relay('writeCheque', cb, function(res)
        Bank.Close()
        Bridge.Notify(L('cheque_created', Bank.Money(res and res.amount)), 'success')
        return { ok = true }
    end, str(data.ref), str(data.payee), int(data.amount), str(data.memo))
end)

RegisterNUICallback('chequeCancel', function(_, cb)
    Bank.Close()
    cb({ ok = true })
end)
