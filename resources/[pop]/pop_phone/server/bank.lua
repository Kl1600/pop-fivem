-- Banque : solde du compte `bank` du framework et virements vers un numéro de téléphone d'un joueur en ligne.
-- pop_phone ne garde aucun solde : pop_phone_transfers n'est qu'un historique. Retrait avant ajout, remboursement si l'ajout échoue.

Phone = Phone or {}
Phone.Bank = {}
local B = Phone.Bank
local S = PhoneShared

--- pop_phone:bank:get : solde et 20 derniers virements.
function B.Get(src)
    local u, err = Phone.Guard(src, { name = 'bankGet', rate = 2 })
    if not u then return Phone.Fail(err) end
    if not Phone.Settings.BankAllowed() then return Phone.Fail('err_unavailable') end
    local items = {}
    for _, r in ipairs(Phone.DB.Transfers(u.number)) do
        local out = r.from_number == u.number
        items[#items + 1] = { id = tonumber(r.id), peer = out and r.to_number or r.from_number, amount = tonumber(r.amount), dir = out and 'out' or 'in', at = tonumber(r.at) }
    end
    return { ok = true, balance = Bridge.GetMoney(src, 'bank') or 0, items = items }
end

--- pop_phone:bank:transfer { to, amount }
function B.Transfer(src, data)
    local u, err = Phone.Guard(src, { name = 'bankTransfer', rate = 1, window = 5, payload = data, maxBytes = 128 })
    if not u then return Phone.Fail(err) end
    if not Phone.Settings.BankAllowed() then return Phone.Fail('err_unavailable') end
    if type(data) ~= 'table' then return Phone.Fail('err_payload') end
    local amount = S.Int(data.amount, 1, Config.Bank.MaxTransfer)
    if not amount then return Phone.Fail('err_amount') end
    if not S.NumberValid(data.to) then return Phone.Fail('err_payload') end
    if data.to == u.number then return Phone.Fail('err_self') end
    local target = Phone.Numbers.SourceOf(data.to)
    if not target or target == src or not Bridge.GetPlayer(target) then return Phone.Fail('err_unreachable') end
    if not Bridge.RemoveMoney(src, 'bank', amount, 'pop_phone') then return Phone.Fail('not_enough_money') end
    if not Bridge.AddMoney(target, 'bank', amount, 'pop_phone') then
        Bridge.AddMoney(src, 'bank', amount, 'pop_phone')
        return Phone.Fail('err_db')
    end
    local now = os.time()
    local id = Phone.DB.InsertTransfer(u.number, data.to, amount, now)
    Bridge.Notify(target, L('bank_received', S.FormatMoney(amount, Config.Currency), u.number), 'success')
    if Config.Debug then print(('[pop_phone] transfer %s -> %s : %d'):format(u.number, data.to, amount)) end
    return { ok = true, balance = Bridge.GetMoney(src, 'bank') or 0, item = { id = id, peer = data.to, amount = amount, dir = 'out', at = now } }
end

Callback.Register('pop_phone:bank:get', function(src) return B.Get(src) end)
Callback.Register('pop_phone:bank:transfer', function(src, data) return B.Transfer(src, data) end)
